/// <summary>
///   lumi-api response assertions and value extraction — applies conditions written in a table, without scripts,
///   to the response.
/// </summary>
/// <remarks>
///   <para>JSON path: <c>data.items[0].id</c>. A leading <c>$.</c> may be present or not, and a name containing a
///   dot is written as <c>['a.b']</c>. A trailing <c>.length()</c> is the length of an array, object or
///   text.</para>
/// </remarks>
unit Net.ApiClient.Checks;

interface

uses
  System.SysUtils,
  System.Json,
  Net.ApiClient.Model,
  Net.ApiClient.Env,
  Net.ApiClient.Runner;

type
  /// <summary>Result of one assertion line.</summary>
  TApiCheckResult = record
    Check: TApiCheck;
    Passed: Boolean;
    /// <summary>Value that was in the response (empty text if none).</summary>
    Actual: string;
  end;

  TApiCheckResults = TArray<TApiCheckResult>;

  /// <summary>Result of one value extraction line.</summary>
  TApiCaptureResult = record
    Capture: TApiCapture;
    Found: Boolean;
    Value: string;
  end;

  TApiCaptureResults = TArray<TApiCaptureResult>;

/// <summary>Takes out the value at a path from JSON text as text. Objects and arrays are single-line JSON. False
/// if absent or not JSON.</summary>
function ApiJsonValue(const AText, APath: string; out AValue: string): Boolean;

/// <summary>Runs all enabled assertions. Variables in expected values are resolved before comparing.</summary>
function ApiCheckResponse(const AResponse: TApiResponse; const AChecks: TApiChecks;
  const AContext: TApiContext): TApiCheckResults;

/// <summary>Runs all enabled extractions and stores them into <c>AContext.Session</c>.</summary>
function ApiCaptureValues(const AResponse: TApiResponse; const ACaptures: TApiCaptures;
  const AContext: TApiContext): TApiCaptureResults;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.RegularExpressions;

{ the names and indexes of a path, one each; an index begins with '#'. False: not a path }
function SplitPath(const APath: string; const ASteps: TList<string>; out AWantsLength: Boolean): Boolean;
const
  LENGTH_CALL = '.length()';
begin
  var LPath := Trim(APath);
  AWantsLength := ('.' + LPath).EndsWith(LENGTH_CALL);
  if AWantsLength then
  begin
    LPath := Copy('.' + LPath, 1, Length(LPath) + 1 - Length(LENGTH_CALL)).TrimLeft(['.']);
  end;

  if LPath.StartsWith('$') then
  begin
    Delete(LPath, 1, 1);
  end;

  var I := 1;
  while I <= Length(LPath) do
  begin
    if LPath[I] = '.' then
    begin
      Inc(I);
      Continue;
    end;

    if LPath[I] <> '[' then
    begin
      var LEnd := I;
      while (LEnd <= Length(LPath)) and not CharInSet(LPath[LEnd], ['.', '[']) do
      begin
        Inc(LEnd);
      end;

      ASteps.Add(Copy(LPath, I, LEnd - I));
      I := LEnd;
      Continue;
    end;

    if (I < Length(LPath)) and CharInSet(LPath[I + 1], ['''', '"']) then
    begin
      var LClose := Pos(LPath[I + 1] + ']', LPath, I + 2);
      if LClose = 0 then
      begin
        Exit(False);
      end;

      ASteps.Add(Copy(LPath, I + 2, LClose - I - 2));
      I := LClose + 2;
      Continue;
    end;

    var LClose := Pos(']', LPath, I);
    var LIndex: Integer;
    if (LClose = 0) or not TryStrToInt(Trim(Copy(LPath, I + 1, LClose - I - 1)), LIndex) or (LIndex < 0) then
    begin
      Exit(False);
    end;

    ASteps.Add('#' + IntToStr(LIndex));
    I := LClose + 1;
  end;

  Result := True;
end;

function ApiJsonValue(const AText, APath: string; out AValue: string): Boolean;
begin
  AValue := '';
  Result := False;
  var LSteps := autofree TList<string>.Create;
  var LWantsLength: Boolean;
  if (Trim(AText) = '') or not SplitPath(APath, LSteps, LWantsLength) then
  begin
    Exit;
  end;

  var LRoot: TJsonBaseObject := nil;
  try
    LRoot := TJsonBaseObject.Parse(AText);
  except
    on E: EJsonException do
    begin
      Exit;
    end;
  end;

  try
    { LNode is the object or array reached; a scalar ends the way }
    var LNode := LRoot;
    var LIsScalar := False;
    var LIsText := False;
    for var LStep in LSteps do
    begin
      if LIsScalar then
      begin
        Exit;
      end;

      var LValue: TJsonDataValueHelper;
      if LStep.StartsWith('#') and (LNode is TJsonArray) then
      begin
        var LIndex := StrToInt(Copy(LStep, 2, MaxInt));
        if LIndex >= TJsonArray(LNode).Count then
        begin
          Exit;
        end;

        LValue := TJsonArray(LNode).Values[LIndex];
      end
      else
      begin
        if not (LNode is TJsonObject) or not TJsonObject(LNode).Contains(LStep) then
        begin
          Exit;
        end;

        LValue := TJsonObject(LNode).Values[LStep];
      end;

      case LValue.Typ of
        jdtObject:
          LNode := LValue.ObjectValue;
        jdtArray:
          LNode := LValue.ArrayValue;
      else
        LIsScalar := True;
        LIsText := LValue.Typ = jdtString;
        AValue := if LValue.Typ = jdtBool then BoolToStr(LValue.BoolValue, True).ToLower else LValue.Value;
      end;

      { a null: this parser keeps it as an object that is not there }
      if not LIsScalar and (LNode = nil) then
      begin
        LIsScalar := True;
        AValue := 'null';
      end;
    end;

    Result := True;
    if LWantsLength then
    begin
      if LIsScalar then
      begin
        Result := LIsText;
        AValue := if LIsText then IntToStr(Length(AValue)) else '';
      end
      else
      begin
        AValue := IntToStr(if LNode is TJsonArray then TJsonArray(LNode).Count else TJsonObject(LNode).Count);
      end;
    end
    else
    begin
      if not LIsScalar then
      begin
        AValue := LNode.ToJSON(True);
      end;
    end;
  finally
    LRoot.Free;
  end;
end;

function AsNumber(const AText: string; out ANumber: Double): Boolean;
begin
  Result := TryStrToFloat(Trim(AText), ANumber, TFormatSettings.Invariant);
end;

function Compare(const AActual: string; AIsThere: Boolean; const ACheck: TApiCheck; const AExpected: string): Boolean;
begin
  case ACheck.Test of
    actExists:
      Exit(AIsThere);
    actMissing:
      Exit(not AIsThere);
  end;

  if not AIsThere then
  begin
    Exit(ACheck.Test = actNotEqual);
  end;

  var LActual, LExpected: Double;
  var LNumbers := AsNumber(AActual, LActual) and AsNumber(AExpected, LExpected);
  Result := False;
  case ACheck.Test of
    actEqual, actNotEqual:
    begin
      { "2xx": any status of that hundred }
      if (ACheck.Subject = acsStatus) and (Length(AExpected) = 3) and AExpected.EndsWith('xx', True) then
      begin
        Result := Copy(AActual, 1, 1) = Copy(AExpected, 1, 1);
      end
      else
      begin
        Result := if LNumbers then LActual = LExpected else AActual = AExpected;
      end;

      if ACheck.Test = actNotEqual then
      begin
        Result := not Result;
      end;
    end;

    actAtMost:
      Result := LNumbers and (LActual <= LExpected);
    actAtLeast:
      Result := LNumbers and (LActual >= LExpected);
    actContains:
      Result := AActual.Contains(AExpected);
    actMatches:
      try
        Result := TRegEx.IsMatch(AActual, AExpected);
      except
        { not a regular expression: nothing matches it }
        on E: Exception do
        begin
          Result := False;
        end;
      end;
  end;
end;

function HasHeader(const AResponse: TApiResponse; const AName: string): Boolean;
begin
  for var LPair in AResponse.Headers do
  begin
    if SameText(LPair.Name, Trim(AName)) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function ApiCheckResponse(const AResponse: TApiResponse; const AChecks: TApiChecks;
  const AContext: TApiContext): TApiCheckResults;
begin
  Result := nil;
  var LText := AResponse.BodyText;
  for var LCheck in AChecks do
  begin
    if not LCheck.Enabled then
    begin
      Continue;
    end;

    var LResult: TApiCheckResult;
    LResult.Check := LCheck;
    LResult.Check.Path := AContext.Expand(LCheck.Path);
    LResult.Check.Value := AContext.Expand(LCheck.Value);
    LResult.Actual := '';
    var LIsThere := AResponse.Error = '';
    if LIsThere then
    begin
      case LCheck.Subject of
        acsStatus:
          LResult.Actual := IntToStr(AResponse.StatusCode);
        acsTime:
          LResult.Actual := IntToStr(AResponse.ElapsedMs);
        acsHeader:
        begin
          LIsThere := HasHeader(AResponse, LResult.Check.Path);
          LResult.Actual := AResponse.Header(Trim(LResult.Check.Path));
        end;

        acsJson:
          LIsThere := ApiJsonValue(LText, LResult.Check.Path, LResult.Actual);
        acsBody:
        begin
          LIsThere := LText <> '';
          LResult.Actual := LText;
        end;
      end;
    end;

    { a request that got no answer passes nothing, not even "missing" }
    LResult.Passed := (AResponse.Error = '') and Compare(LResult.Actual, LIsThere, LResult.Check, LResult.Check.Value);
    if LCheck.Subject = acsBody then
    begin
      LResult.Actual := Copy(LResult.Actual, 1, 200);
    end;

    Result := Result + [LResult];
  end;
end;

function CookieValue(const AResponse: TApiResponse; const AName: string; out AValue: string): Boolean;
begin
  for var LPair in AResponse.Headers do
  begin
    if SameText(LPair.Name, 'Set-Cookie') then
    begin
      var LCookie := LPair.Value.Split([';'])[0];
      var LEqual := Pos('=', LCookie);
      if (LEqual > 0) and (Trim(Copy(LCookie, 1, LEqual - 1)) = Trim(AName)) then
      begin
        AValue := Trim(Copy(LCookie, LEqual + 1, MaxInt));
        Exit(True);
      end;
    end;
  end;

  AValue := '';
  Result := False;
end;

function MatchValue(const AText, APattern: string; out AValue: string): Boolean;
begin
  AValue := '';
  Result := False;
  try
    var LMatch := TRegEx.Match(AText, APattern);
    Result := LMatch.Success;
    if Result then
    begin
      AValue := if LMatch.Groups.Count > 1 then LMatch.Groups[1].Value else LMatch.Value;
    end;
  except
    { not a regular expression }
    on E: Exception do
    begin
      Result := False;
    end;
  end;
end;

function ApiCaptureValues(const AResponse: TApiResponse; const ACaptures: TApiCaptures;
  const AContext: TApiContext): TApiCaptureResults;
begin
  Result := nil;
  for var LCapture in ACaptures do
  begin
    if not LCapture.Enabled or (Trim(LCapture.Name) = '') then
    begin
      Continue;
    end;

    var LResult: TApiCaptureResult;
    LResult.Capture := LCapture;
    LResult.Value := '';
    LResult.Found := False;
    if AResponse.Error = '' then
    begin
      var LPath := AContext.Expand(LCapture.Path);
      case LCapture.Source of
        acpJson:
          LResult.Found := ApiJsonValue(AResponse.BodyText, LPath, LResult.Value);
        acpHeader:
        begin
          LResult.Found := HasHeader(AResponse, LPath);
          LResult.Value := AResponse.Header(Trim(LPath));
        end;

        acpCookie:
          LResult.Found := CookieValue(AResponse, LPath, LResult.Value);
        acpBody:
          LResult.Found := MatchValue(AResponse.BodyText, LPath, LResult.Value);
      end;
    end;

    if LResult.Found and Assigned(AContext.Session) then
    begin
      AContext.Session.Put(Trim(LCapture.Name), LResult.Value, LCapture.Secret);
      if LCapture.Secret then
      begin
        { hidden in this answer's own line of the history too }
        AResponse.Secrets := AResponse.Secrets + [LResult.Value];
      end;
    end;

    Result := Result + [LResult];
  end;
end;

end.
