/// <summary>
///   Goes between curl commands and lumi-api requests — copies a prepared request as curl, and pastes a curl
///   command to import it as a request.
/// </summary>
/// <remarks>
///   <para>Export uses bash quoting (<c>'...'</c>) — it is the most common form in documents and issues and runs
///   as is in Git Bash and WSL.</para>
///   <para>Import accepts bash (<c>\</c>), cmd (<c>^</c>) and PowerShell (<c>`</c>) line continuation and both
///   single and double quotes.
///   <c>-F</c> becomes multipart, <c>-d @file</c> becomes a file body. Unknown options are skipped (<c>-s</c>,
///   <c>-k</c>, <c>-L</c>,
///   <c>--compressed</c> etc.).</para>
/// </remarks>
unit Net.ApiClient.Curl;

interface

uses
  System.SysUtils,
  Net.ApiClient.Model,
  Net.ApiClient.Runner;

/// <summary>A prepared request as a curl command (bash quoting, continued per line with <c>\</c>).</summary>
/// <param name="AIncludeTrace">If False, leaves out the automatically added <c>traceparent</c>.</param>
function ApiToCurl(const APrepared: TApiPrepared; AIncludeTrace: Boolean = False): string;

/// <summary>A curl command as a request. <c>EApiCurl</c> if there is no URL. The caller frees the returned
/// item.</summary>
function ApiFromCurl(const ACommand: string): TApiItem;

type
  /// <summary>Could not read the curl command.</summary>
  EApiCurl = class(Exception);

implementation

uses
  System.Lang,
  System.Classes,
  System.NetEncoding,
  System.Generics.Collections;

resourcestring
  SApiCurlNoUrl = 'curl 명령에서 URL 을 찾지 못했습니다.';
  SApiCurlNotCurl = 'curl 명령이 아닙니다.';

var
  GResStrings: array[0..1] of TResStringItem;

{$REGION 'export'}
function BashQuote(const AValue: string): string;
begin
  Result := '''' + AValue.Replace('''', '''\''''') + '''';
end;

function ApiToCurl(const APrepared: TApiPrepared; AIncludeTrace: Boolean): string;
begin
  var LParts := TList<string>.Create;
  try
    var LHead := 'curl';
    if APrepared.Method <> 'GET' then
    begin
      LHead := LHead + ' -X ' + APrepared.Method;
    end;

    LParts.Add(LHead + ' ' + BashQuote(APrepared.Url));
    for var LPair in APrepared.Headers do
    begin
      if not AIncludeTrace and SameText(LPair.Name, 'traceparent') then
      begin
        Continue;
      end;

      LParts.Add('-H ' + BashQuote(LPair.Name + ': ' + LPair.Value));
    end;

    for var LPart in APrepared.Parts do
    begin
      if LPart.IsFile then
      begin
        LParts.Add('-F ' + BashQuote(LPart.Name + '=@' + LPart.Value));
      end
      else
      begin
        { a value that begins with @ or < is a file's name to -F }
        LParts.Add('--form-string ' + BashQuote(LPart.Name + '=' + LPart.Value));
      end;
    end;

    if APrepared.BodyFile <> '' then
    begin
      LParts.Add('--data-binary ' + BashQuote('@' + APrepared.BodyFile));
    end;

    if Length(APrepared.Body) > 0 then
    begin
      LParts.Add('--data-raw ' + BashQuote(TEncoding.UTF8.GetString(APrepared.Body)));
    end;

    Result := string.Join(' \' + sLineBreak + '  ', LParts.ToArray);
  finally
    LParts.Free;
  end;
end;
{$ENDREGION}

{$REGION 'import'}
/// <summary>셸처럼 낱말로 쪼갠다 — 따옴표·줄 잇기·이스케이프.</summary>
function Tokenize(const ACommand: string): TArray<string>;
begin
  var LTokens := TList<string>.Create;
  var LBuf := TStringBuilder.Create;
  try
    var LHave := False;
    var I := 1;
    var N := Length(ACommand);
    while I <= N do
    begin
      var C := ACommand[I];

      // 줄 잇기: \·^·` 바로 뒤가 줄바꿈이면 둘 다 버린다.
      if CharInSet(C, ['\', '^', '`']) and (I < N) and CharInSet(ACommand[I + 1], [#13, #10]) then
      begin
        Inc(I);
        while (I <= N) and CharInSet(ACommand[I], [#13, #10]) do
        begin
          Inc(I);
        end;

        Continue;
      end;

      if CharInSet(C, [' ', #9, #13, #10]) then
      begin
        if LHave then
        begin
          LTokens.Add(LBuf.ToString);
          LBuf.Clear;
          LHave := False;
        end;

        Inc(I);
        Continue;
      end;

      LHave := True;
      if C = '''' then
      begin
        Inc(I);
        while (I <= N) and (ACommand[I] <> '''') do
        begin
          LBuf.Append(ACommand[I]);
          Inc(I);
        end;

        Inc(I);
        Continue;
      end;

      if C = '"' then
      begin
        Inc(I);
        while (I <= N) and (ACommand[I] <> '"') do
        begin
          if (ACommand[I] = '\') and (I < N) and CharInSet(ACommand[I + 1], ['"', '\', '$', '`']) then
          begin
            Inc(I);
          end;

          LBuf.Append(ACommand[I]);
          Inc(I);
        end;

        Inc(I);
        Continue;
      end;

      if (C = '\') and (I < N) then
      begin
        Inc(I);
        LBuf.Append(ACommand[I]);
        Inc(I);
        Continue;
      end;

      LBuf.Append(C);
      Inc(I);
    end;

    if LHave then
    begin
      LTokens.Add(LBuf.ToString);
    end;

    Result := LTokens.ToArray;
  finally
    LBuf.Free;
    LTokens.Free;
  end;
end;

function LooksJson(const AText: string): Boolean;
begin
  var LText := Trim(AText);
  Result := LText.StartsWith('{') or LText.StartsWith('[');
end;

procedure SplitQuery(const AItem: TApiItem; const AUrl: string);
begin
  var LPos := Pos('?', AUrl);
  if LPos = 0 then
  begin
    AItem.Url := AUrl;
    Exit;
  end;

  AItem.Url := Copy(AUrl, 1, LPos - 1);
  for var LPart in Copy(AUrl, LPos + 1, MaxInt).Split(['&']) do
  begin
    if LPart = '' then
    begin
      Continue;
    end;

    var LEq := Pos('=', LPart);
    if LEq = 0 then
    begin
      AItem.Query := AItem.Query + [TApiKeyValue.Create(TNetEncoding.URL.Decode(LPart), '')];
    end
    else
    begin
      AItem.Query := AItem.Query + [TApiKeyValue.Create(TNetEncoding.URL.Decode(Copy(LPart, 1, LEq - 1)),
        TNetEncoding.URL.Decode(Copy(LPart, LEq + 1, MaxInt)))];
    end;
  end;
end;

function ApiFromCurl(const ACommand: string): TApiItem;
begin
  var LTokens := Tokenize(ACommand);
  if (Length(LTokens) = 0) or not SameText(ExtractFileName(LTokens[0]).Replace('.exe', ''), 'curl') then
  begin
    raise EApiCurl.Create(SRes(@SApiCurlNotCurl));
  end;

  var LMethod := '';
  var LUrl := '';
  var LData: TArray<string> := nil;
  var LFields: TApiKeyValues := nil;
  var LFile := '';
  var LGet := False;
  var LHead := False;
  Result := TApiItem.Create(nil);
  try
    var I := 1;
    while I < Length(LTokens) do
    begin
      var T := LTokens[I];
      var LNext := '';
      if I + 1 < Length(LTokens) then
      begin
        LNext := LTokens[I + 1];
      end;

      if (T = '-X') or (T = '--request') then
      begin
        LMethod := LNext;
        Inc(I, 2);
        Continue;
      end;

      if (T = '-H') or (T = '--header') then
      begin
        var LColon := Pos(':', LNext);
        if LColon > 0 then
        begin
          Result.Headers := Result.Headers + [TApiKeyValue.Create(Trim(Copy(LNext, 1, LColon - 1)),
            Trim(Copy(LNext, LColon + 1, MaxInt)))];
        end;

        Inc(I, 2);
        Continue;
      end;

      if (T = '-d') or (T = '--data') or (T = '--data-raw') or (T = '--data-binary') or (T = '--data-ascii') or
        (T = '--json') then
      begin
        if LNext.StartsWith('@') and (T <> '--data-raw') and (LNext <> '@-') then
        begin
          LFile := Copy(LNext, 2, MaxInt);
        end
        else
        begin
          LData := LData + [LNext];
        end;

        if T = '--json' then
        begin
          Result.Headers := Result.Headers + [TApiKeyValue.Create('Content-Type', 'application/json')];
        end;

        Inc(I, 2);
        Continue;
      end;

      if (T = '-F') or (T = '--form') or (T = '--form-string') then
      begin
        var LEq := Pos('=', LNext);
        if LEq > 0 then
        begin
          var LField := TApiKeyValue.Create(Copy(LNext, 1, LEq - 1), Copy(LNext, LEq + 1, MaxInt));
          if (T <> '--form-string') and LField.Value.StartsWith('@') then
          begin
            LField.IsFile := True;
            { ";type=..." and ";filename=..." after the path are left out }
            LField.Value := Copy(LField.Value, 2, MaxInt).Split([';'])[0].Trim(['"']);
          end;

          LFields := LFields + [LField];
        end;

        Inc(I, 2);
        Continue;
      end;

      if T = '--data-urlencode' then
      begin
        var LEq := Pos('=', LNext);
        if LEq > 0 then
        begin
          LData := LData + [Copy(LNext, 1, LEq) + TNetEncoding.URL.EncodeForm(Copy(LNext, LEq + 1, MaxInt))];
        end
        else
        begin
          LData := LData + [TNetEncoding.URL.EncodeForm(LNext)];
        end;

        Inc(I, 2);
        Continue;
      end;

      if (T = '-u') or (T = '--user') then
      begin
        var LColon := Pos(':', LNext);
        Result.Auth.Kind := aakBasic;
        if LColon > 0 then
        begin
          Result.Auth.Username := Copy(LNext, 1, LColon - 1);
          Result.Auth.Password := Copy(LNext, LColon + 1, MaxInt);
        end
        else
        begin
          Result.Auth.Username := LNext;
        end;

        Inc(I, 2);
        Continue;
      end;

      if (T = '-A') or (T = '--user-agent') or (T = '-b') or (T = '--cookie') or (T = '-e') or (T = '--referer') then
      begin
        var LName := 'User-Agent';
        if (T = '-b') or (T = '--cookie') then
        begin
          LName := 'Cookie';
        end;

        if (T = '-e') or (T = '--referer') then
        begin
          LName := 'Referer';
        end;

        Result.Headers := Result.Headers + [TApiKeyValue.Create(LName, LNext)];
        Inc(I, 2);
        Continue;
      end;

      if T = '--url' then
      begin
        LUrl := LNext;
        Inc(I, 2);
        Continue;
      end;

      if (T = '-G') or (T = '--get') then
      begin
        LGet := True;
        Inc(I);
        Continue;
      end;

      if (T = '-I') or (T = '--head') then
      begin
        LHead := True;
        Inc(I);
        Continue;
      end;

      // 값을 받는 다른 옵션은 그 값까지 건너뛴다.
      if (T = '-o') or (T = '--output') or (T = '-m') or (T = '--max-time') or (T = '--connect-timeout') or
        (T = '-x') or (T = '--proxy') or (T = '-w') or (T = '--write-out') or (T = '--cacert') or (T = '-E') or
        (T = '--cert') or (T = '--key') then
      begin
        Inc(I, 2);
        Continue;
      end;

      if T.StartsWith('-') then
      begin
        Inc(I);
        Continue;
      end;

      if LUrl = '' then
      begin
        LUrl := T;
      end;

      Inc(I);
    end;

    if LUrl = '' then
    begin
      raise EApiCurl.Create(SRes(@SApiCurlNoUrl));
    end;

    var LBody := string.Join('&', LData);
    if LGet and (LBody <> '') then
    begin
      if LUrl.Contains('?') then
      begin
        LUrl := LUrl + '&' + LBody;
      end
      else
      begin
        LUrl := LUrl + '?' + LBody;
      end;

      LBody := '';
    end;

    SplitQuery(Result, LUrl);

    if LMethod = '' then
    begin
      if LHead then
      begin
        LMethod := 'HEAD';
      end
      else
      begin
        if (LBody <> '') or (LFile <> '') or (Length(LFields) > 0) then
        begin
          LMethod := 'POST';
        end
        else
        begin
          LMethod := 'GET';
        end;
      end;
    end;

    Result.Method := ApiNormalizeMethod(LMethod);

    if Length(LFields) > 0 then
    begin
      Result.Body.Kind := abkMultipart;
      Result.Body.Fields := LFields;
    end;

    if LFile <> '' then
    begin
      Result.Body.Kind := abkBinary;
      Result.Body.FileName := LFile;
    end;

    if (LBody <> '') and (Result.Body.Kind = abkNone) then
    begin
      var LType := '';
      for var LPair in Result.Headers do
      begin
        if SameText(LPair.Name, 'Content-Type') then
        begin
          LType := LowerCase(LPair.Value);
        end;
      end;

      if LType.Contains('json') or ((LType = '') and LooksJson(LBody)) then
      begin
        Result.Body.Kind := abkJson;
      end
      else
      begin
        Result.Body.Kind := abkRaw;
        if LType = '' then
        begin
          // curl -d 의 기본 Content-Type 이다.
          Result.Body.ContentType := 'application/x-www-form-urlencoded';
        end;
      end;

      Result.Body.Text := LBody;
    end;

    var LPath := Result.Url;
    var LSlash := Pos('//', LPath);
    if LSlash > 0 then
    begin
      LPath := Copy(LPath, LSlash + 2, MaxInt);
      var LFirst := Pos('/', LPath);
      if LFirst > 0 then
      begin
        LPath := Copy(LPath, LFirst, MaxInt);
      end
      else
      begin
        LPath := '/';
      end;
    end;

    Result.Name := Result.Method + ' ' + LPath;
  except
    Result.Free;
    raise;
  end;
end;
{$ENDREGION}

initialization
  GResStrings[0].Res := @SApiCurlNoUrl; GResStrings[0].Name := 'SApiCurlNoUrl';
  GResStrings[1].Res := @SApiCurlNotCurl; GResStrings[1].Name := 'SApiCurlNotCurl';
  RegisterLangStrings('Net.ApiClient.Curl', GResStrings);

finalization
  UnregisterLangStrings(GResStrings);

end.
