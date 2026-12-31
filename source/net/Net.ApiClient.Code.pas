/// <summary>
///   lumi-api request as Pascal code — one function that uses <c>Net.RestClient</c> and <c>Net.HttpRequest</c>.
/// </summary>
/// <remarks>
///   <para>Warning: secret values are not written into the code. Secret variables and authentication values become
///   the function's parameters.</para>
/// </remarks>
unit Net.ApiClient.Code;

interface

uses
  System.SysUtils,
  Net.ApiClient.Model,
  Net.ApiClient.Env,
  Net.ApiClient.Runner;

/// <summary>A copy of the request (<c>ApiSnapshot</c>) as a Pascal function.</summary>
function ApiToPascal(const AItem: TApiItem; const AContext: TApiContext): string;

/// <summary>Pascal string expression — line breaks are <c>#13#10</c>, and long text is split per line and
/// joined.</summary>
function ApiPascalString(const AText: string; const AIndent: string = ''): string;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.Json;

const
  { a string literal longer than this is hard to read, and one of more than 255 characters is refused by Delphi }
  MAX_LITERAL = 90;

function LiteralOf(const ALine: string): string;
begin
  Result := '''' + ALine.Replace('''', '''''') + '''';
end;

function ApiPascalString(const AText: string; const AIndent: string): string;
begin
  var LParts := autofree TList<string>.Create;
  var LLines := AText.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
  for var I := 0 to High(LLines) do
  begin
    var LLine := LLines[I];
    var LIsLast := I = High(LLines);
    while Length(LLine) > MAX_LITERAL do
    begin
      { not between the two halves of a character }
      var LCut := if (LLine[MAX_LITERAL] >= #$D800) and (LLine[MAX_LITERAL] <= #$DBFF) then MAX_LITERAL - 1 else MAX_LITERAL;
      LParts.Add(LiteralOf(Copy(LLine, 1, LCut)));
      Delete(LLine, 1, LCut);
    end;

    if (LLine <> '') or not LIsLast or (LParts.Count = 0) then
    begin
      LParts.Add((if (LLine <> '') or LIsLast then LiteralOf(LLine) else '') + (if LIsLast then '' else '#13#10'));
    end;
  end;

  Result := string.Join(' +' + sLineBreak + AIndent, LParts.ToArray);
end;

{ a name for a parameter: AToken from "token", AApiKey from "api-key" }
function ParameterName(const AName: string): string;
begin
  Result := '';
  var LUpper := True;
  for var LChar in AName do
  begin
    if CharInSet(LChar, ['0'..'9', 'A'..'Z', 'a'..'z']) then
    begin
      Result := Result + (if LUpper then UpCase(LChar) else LChar);
      LUpper := False;
    end
    else
    begin
      LUpper := True;
    end;
  end;

  Result := 'A' + (if Result = '' then 'Value' else Result);
end;

function ApiToPascal(const AItem: TApiItem; const AContext: TApiContext): string;
var
  LParameters: TList<string>;

  function Parameter(const AName: string): string;
  begin
    Result := ParameterName(AName);
    if not LParameters.Contains(Result) then
    begin
      LParameters.Add(Result);
    end;
  end;

  { a value as an expression: the variables put in, a secret one left as a parameter }
  function Expression(const AText: string; const AIndent: string = ''; AEncode: Boolean = False): string;
  begin
    var LParts := autofree TList<string>.Create;
    var LPlain := '';
    var LFrom := 1;

    while LFrom <= Length(AText) do
    begin
      var LStart := Pos('{{', AText, LFrom);
      var LEnd := if LStart > 0 then Pos('}}', AText, LStart + 2) else 0;
      if LEnd = 0 then
      begin
        LPlain := LPlain + Copy(AText, LFrom, MaxInt);
        Break;
      end;

      LPlain := LPlain + Copy(AText, LFrom, LStart - LFrom);
      var LName := Trim(Copy(AText, LStart + 2, LEnd - LStart - 2));
      var LVariable: TApiVariable;
      var LIsKnown := AContext.Find(LName, LVariable);
      LVariable.Value := AContext.Expand(LVariable.Value);
      var LHidesOne := False;
      for var LSecret in AContext.Secrets do
      begin
        LHidesOne := LHidesOne or LVariable.Value.Contains(LSecret);
      end;

      if LIsKnown and not LVariable.Secret and not LHidesOne then
      begin
        LPlain := LPlain + LVariable.Value;
      end
      else
      begin
        if LPlain <> '' then
        begin
          LParts.Add(ApiPascalString(if AEncode then ApiUrlEncode(LPlain) else LPlain, AIndent));
          LPlain := '';
        end;

        LParts.Add(if AEncode then 'TNetEncoding.URL.EncodeForm(' + Parameter(LName) + ')' else Parameter(LName));
      end;

      LFrom := LEnd + 2;
    end;

    if (LPlain <> '') or (LParts.Count = 0) then
    begin
      LParts.Add(ApiPascalString(if AEncode then ApiUrlEncode(LPlain) else LPlain, AIndent));
    end;

    Result := string.Join(' + ', LParts.ToArray);
  end;

  { the value of an authentication: what is written there as it is becomes a parameter }
  function Secret(const AText, AName: string): string;
  begin
    Result := if ApiIsLiteral(AText) or AText.StartsWith('env:', True) or (AText = '') then Parameter(AName)
      else Expression(AText);
  end;

begin
  var LNamesGiven := autofree TList<string>.Create;
  LParameters := LNamesGiven;
  var LCalls := autofree TList<string>.Create;
  var LUnits := autofree TList<string>.Create;
  LUnits.Add('Net.HttpRequest');
  const INDENT = '      ';

  var LUrl := Expression(Trim(AItem.Url), INDENT);
  var LIsFirst := not AItem.Url.Contains('?');
  for var LPair in AItem.Query do
  begin
    if LPair.Enabled then
    begin
      LUrl := LUrl + ' + ' + sLineBreak + INDENT + LiteralOf((if LIsFirst then '?' else '&') +
        ApiUrlEncode(AContext.Expand(LPair.Name)) + '=') + ' + ' + Expression(LPair.Value, INDENT, True);
      LIsFirst := False;
    end;
  end;

  if (AItem.Auth.Kind = aakApiKey) and AItem.Auth.KeyInQuery then
  begin
    LUrl := LUrl + ' + ' + LiteralOf((if LIsFirst then '?' else '&') + ApiUrlEncode(AItem.Auth.KeyName) + '=') +
      ' + TNetEncoding.URL.EncodeForm(' + Secret(AItem.Auth.Token, 'apiKey') + ')';
  end;

  var LHasType := False;
  for var LPair in AItem.Headers do
  begin
    if not LPair.Enabled or (LPair.Name = '') then
    begin
      Continue;
    end;

    LHasType := LHasType or SameText(LPair.Name, 'Content-Type');
    var LValue := if ApiIsSecretHeader(LPair.Name) then Secret(LPair.Value, LPair.Name) else Expression(LPair.Value);
    LCalls.Add('.Header(' + LiteralOf(LPair.Name) + ', ' + LValue + ')');
  end;

  case AItem.Auth.Kind of
    aakBearer:
      LCalls.Add('.Bearer(' + Secret(AItem.Auth.Token, 'token') + ')');
    aakBasic:
      LCalls.Add('.BasicAuth(' + Expression(AItem.Auth.Username) + ', ' + Secret(AItem.Auth.Password, 'password') + ')');
    aakOAuth2Password, aakOAuth2Client:
      { the token is the caller's: getting one is Net.OAuth's work }
      LCalls.Add('.Bearer(' + Parameter('accessToken') + ')');
    aakApiKey:
      if not AItem.Auth.KeyInQuery then
      begin
        LCalls.Add('.Header(' + LiteralOf(AItem.Auth.KeyName) + ', ' + Secret(AItem.Auth.Token, 'apiKey') + ')');
      end;
  end;

  var LBefore := '';
  case AItem.Body.Kind of
    abkJson:
      LCalls.Add('.Json(' + Expression(AItem.Body.Text, INDENT) + ')');
    abkRaw:
    begin
      if not LHasType and (AItem.Body.ContentType <> '') then
      begin
        LCalls.Add('.ContentType(' + LiteralOf(AItem.Body.ContentType) + ')');
      end;

      LCalls.Add('.Body(' + Expression(AItem.Body.Text, INDENT) + ')');
    end;

    abkForm:
    begin
      var LForm := '';
      for var LField in AItem.Body.Fields do
      begin
        if LField.Enabled then
        begin
          LForm := LForm + (if LForm = '' then '' else ' +' + sLineBreak + INDENT) +
            LiteralOf((if LForm = '' then '' else '&') + ApiUrlEncode(AContext.Expand(LField.Name)) + '=') + ' + ' +
            Expression(LField.Value, INDENT, True);
        end;
      end;

      if not LHasType then
      begin
        LCalls.Add('.ContentType(''application/x-www-form-urlencoded'')');
      end;

      LCalls.Add('.Body(' + (if LForm = '' then '''''' else LForm) + ')');
    end;

    abkBinary:
    begin
      LUnits.Add('System.IOUtils');
      if not LHasType then
      begin
        LCalls.Add('.ContentType(' + LiteralOf(if AItem.Body.ContentType <> '' then AItem.Body.ContentType
          else 'application/octet-stream') + ')');
      end;

      LCalls.Add('.BodyBytes(TFile.ReadAllBytes(' + Expression(AItem.Body.FileName) + '))');
    end;

    abkGraphQL:
    begin
      LUnits.Add('System.Json');
      LBefore := '  var Body := TJsonObject.Create;' + sLineBreak + '  try' + sLineBreak +
        '    Body.S[''query''] := ' + Expression(AItem.Body.Text, INDENT) + ';' + sLineBreak;
      if Trim(AItem.Body.Variables) <> '' then
      begin
        LBefore := LBefore + '    Body.O[''variables''] := TJsonObject.Parse(' + Expression(AItem.Body.Variables, INDENT) +
          ') as TJsonObject;' + sLineBreak;
      end;

      LCalls.Add('.Json(Body.ToJSON)');
    end;

    abkMultipart:
    begin
      LUnits.Add('System.Classes');
      LUnits.Add('Net.Http.Multipart');
      LBefore := '  var Parts := TMultipartStream.Create;' + sLineBreak + '  try' + sLineBreak;
      for var LField in AItem.Body.Fields do
      begin
        if not LField.Enabled then
        begin
          Continue;
        end;

        if LField.IsFile then
        begin
          LUnits.Add('System.IOUtils');
          LBefore := LBefore + '    Parts.AddBytes(' + LiteralOf(LField.Name) + ', ' +
            LiteralOf(ExtractFileName(LField.Value.Replace('/', '\'))) + ', '''',' + sLineBreak + INDENT +
            'TFile.ReadAllBytes(' + Expression(LField.Value) + '));' + sLineBreak;
        end
        else
        begin
          LBefore := LBefore + '    Parts.AddField(' + LiteralOf(LField.Name) + ', ' + Expression(LField.Value) + ');' +
            sLineBreak;
        end;
      end;

      LBefore := LBefore + '    var Body := TBytesStream.Create;' + sLineBreak + '    try' + sLineBreak +
        '      Body.CopyFrom(Parts, 0);' + sLineBreak;
      LCalls.Add('.ContentType(Parts.ContentType)');
      LCalls.Add('.BodyBytes(Copy(Body.Bytes, 0, Body.Size))');
    end;
  end;

  LCalls.Add('.Send;');
  var LPad := if AItem.Body.Kind = abkMultipart then '      ' else if AItem.Body.Kind = abkGraphQL then '    ' else '  ';
  var LCall := LPad + 'Result := THttpRequest.New(' + LiteralOf(ApiNormalizeMethod(AItem.Method)) + ', ' + LUrl + ')';
  for var LLine in LCalls do
  begin
    LCall := LCall + sLineBreak + LPad + '  ' + LLine;
  end;

  if LCall.Contains('TNetEncoding.') then
  begin
    LUnits.Add('System.NetEncoding');
  end;

  var LAfter := '';
  if AItem.Body.Kind = abkGraphQL then
  begin
    LAfter := sLineBreak + '  finally' + sLineBreak + '    Body.Free;' + sLineBreak + '  end;';
  end;

  if AItem.Body.Kind = abkMultipart then
  begin
    LAfter := sLineBreak + '    finally' + sLineBreak + '      Body.Free;' + sLineBreak + '    end;' + sLineBreak +
      '  finally' + sLineBreak + '    Parts.Free;' + sLineBreak + '  end;';
  end;

  var LNames := '';
  for var LUnit in LUnits do
  begin
    if not (', ' + LNames + ',').Contains(', ' + LUnit + ',') then
    begin
      LNames := LNames + (if LNames = '' then '' else ', ') + LUnit;
    end;
  end;

  var LHead := 'function SendRequest';
  if LParameters.Count > 0 then
  begin
    LHead := LHead + '(const ' + string.Join(', ', LParameters.ToArray) + ': string)';
  end;

  Result := '// uses ' + LNames + ';' + sLineBreak + sLineBreak + LHead + ': IHttpReply;' + sLineBreak + 'begin' +
    sLineBreak + LBefore + LCall + LAfter + sLineBreak + 'end;' + sLineBreak;
end;

end.
