/// <summary>
///   Collection of general-purpose utility functions
/// </summary>
unit System.Utils;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Json;
{$ENDREGION}

/// <summary>Conditional selection. No type restriction.</summary>
/// <remarks>
///   <para><c>System.Math.IfThen</c> takes only Integer/Int64/Double, and <c>System.StrUtils.IfThen</c> only
///   string. They cannot be used for objects, interfaces, enumerations, sets or records, so a generic covers them all
///   at once.</para>
///
///   <para>Call it with the unit name, as <c>System.Utils.IfThen(...)</c>: if <c>System.Math</c> or
///   <c>System.StrUtils</c> is also in <c>uses</c>, the reader cannot tell which overload is called.</para>
///
///   <para>Warning: both arguments are evaluated. It is a function, so there is no short-circuit evaluation. Do not
///   use it where one side guards the other; write an <c>if</c> statement instead: it compiles, and an out-of-range
///   access happens at run time. Avoid expressions with side effects (function calls, possible exceptions) for the
///   same reason. It is safe where both sides are things such as literals, fields or locals that can always be
///   evaluated without side effects.</para>
///   <code>
///   // Wrong: FList.List[AIndex] is evaluated even if AIndex is out of range
///   Result := System.Utils.IfThen&lt;TObject&gt;(AIndex &lt; FList.Count, FList.List[AIndex], nil);
///
///   // Right
///   if AIndex &lt; FList.Count then
///   begin
///     Result := FList.List[AIndex];
///   end
///   else
///   begin
///     Result := nil;
///   end;
///   </code>
///
///   <para>Delphi does not allow global generic functions (E2530, in both 12 and 13), so it is a class method of a
///   record. Two call forms are provided:</para>
///   <code>
///   System.Utils.IfThen.Get(ACond, 10, 20);            // type inference
///   System.Utils.IfThen.Get&lt;Integer&gt;(ACond, 10, 20);   // type given on the method
///   System.Utils.IfThen&lt;Integer&gt;.Get(ACond, 10, 20);   // given on the type
///   </code>
/// </remarks>
type
  /// <summary>Conditional selection (type-inferred form). Warning: both arguments are evaluated; see the remarks
/// below.</summary>
  IfThen = record
    /// <summary>ATrue if the condition is true, otherwise AFalse. Warning: both sides are evaluated.</summary>
    /// <param name="ACondition">Selection condition</param>
    /// <param name="ATrue">Value when the condition is true</param>
    /// <param name="AFalse">Value when the condition is false</param>
    /// <returns>The selected value</returns>
    class function Get<T>(ACondition: Boolean; const ATrue: T; const AFalse: T): T; overload; static; inline;
  end;

  /// <summary>Conditional selection (explicit type form). Used as <c>System.Utils.IfThen&lt;Integer&gt;.Get(...)</c>.
  ///   Behaves like <see cref="IfThen"/>. Warning: both arguments are evaluated.</summary>
  IfThen<T> = record
    /// <summary>ATrue if the condition is true, otherwise AFalse. Warning: both sides are evaluated.</summary>
    /// <param name="ACondition">Selection condition</param>
    /// <param name="ATrue">Value when the condition is true</param>
    /// <param name="AFalse">Value when the condition is false</param>
    /// <returns>The selected value</returns>
    class function Get(ACondition: Boolean; const ATrue: T; const AFalse: T): T; static; inline;
  end;

/// <summary>Accumulates high-resolution wheel deltas and turns them into the number of notches to move.</summary>
/// <param name="ARem">Remainder that has not yet filled a notch. Keep one per control as a field.</param>
/// <param name="AWheelDelta">The delta that arrived this time.</param>
/// <returns>Number of notches to move this time (may be 0).</returns>
/// <remarks>
///   Warning: a precision touchpad sends deltas smaller than 120. Doing <c>div WHEEL_DELTA</c> on them as they are
///   gives 0 and nothing happens: the list does not budge however the fingers move. Accumulate the remaining delta
///   and move when a notch is filled.
///   Warning: when the direction changes, discard what was accumulated: otherwise, when switching from rolling up to
///     down, the earlier leftover swallows the first notch.
///   Warning: why it is here: the same code was in four places, the drop-down, value list, hex view and terminal.
///     <c>FBCore</c> is the lowest place that both <c>FBControls</c> and <c>FBSerial</c> use, so it is here (the
///     serial package cannot be made to depend on the control library).
/// </remarks>
/// <example>
///   <code>
///   FScrollTop := FScrollTop - WheelNotches(FWheelRem, AWheelDelta) * RowHeightPx;
///   </code>
/// </example>
function WheelNotches(var ARem: Integer; AWheelDelta: Integer): Integer;

/// <summary>
///   Automatic lifetime wrapper for TJsonObject. Simplifies one-off JSON building such as for PostWebMessage.
/// </summary>
/// <param name="AProc">
///   Anonymous method that fills the fields of the JsonObject
/// </param>
/// <returns>
///   JSON string
/// </returns>
function BuildJson(AProc: TProc<TJsonObject>): string;

/// <summary>
///   Automatic lifetime wrapper for TStringBuilder.
///   Shortens the pattern `LSB := TStringBuilder.Create; try ... Result := LSB.ToString; finally LSB.Free; end`
///   to one line.
/// </summary>
/// <param name="AProc">
///   Anonymous method that adds content to the StringBuilder
/// </param>
/// <returns>
///   The final string
/// </returns>
function BuildString(AProc: TProc<System.SysUtils.TStringBuilder>): string;

/// <summary>
///   Detects the file type from the magic bytes of a byte array.
/// </summary>
/// <param name="AData">
///   Byte array
/// </param>
/// <returns>
///   Type string (PNG, JPEG, GIF, BMP, PDF, ZIP, SQLite) or an empty string
/// </returns>
function DetectFileType(const AData: TBytes): string;

/// <summary>String comparison in constant time apart from leaking the length. Used to check secret values.</summary>
/// <param name="A">Received value (key, token, signature).</param>
/// <param name="B">Expected value.</param>
/// <returns>True if equal.</returns>
/// <remarks>
///   <para>Warning: a plain <c>=</c> comparison returns as soon as a leading character differs: by measuring the
///   response time a key can be found one character at a time (timing attack). Always use this to check API keys,
///   session tokens and HMAC signatures.</para>
///
///   <para>Warning: the length leaks. Different lengths give False at once: this cannot be avoided in a string
///   comparison, and in practice key lengths are usually published specifications, so it is not a problem.</para>
///
///   <para>Warning: why it is here: <c>Net.OAuthServer</c>, <c>Net.HttpAuth</c> and <c>SCRest.Admin</c> each had
///   the same function inside their own <c>implementation</c>. When a third user appeared it was raised to a public
///   helper: with several copies of a security primitive, it happens that only one of them gets fixed.</para>
/// </remarks>
function ConstTimeEqual(const A, B: string): Boolean;

/// <summary>
///   Escaping for a JS string literal. Safe when wrapped in single quotes.
/// </summary>
function EscapeJS(const AText: string): string;

/// <summary>
///   Positional string format. Replaces {{0}}, {{1}} and so on with the arguments.
///   All arguments are converted to strings regardless of type.
/// </summary>
/// <param name="AFmt">
///   Format string ({{0}}, {{1}}, ...)
/// </param>
/// <param name="AArgs">
///   Replacement arguments (strings, integers, floating-point numbers and so on)
/// </param>
function FormatEx(const AFmt: string; const AArgs: array of const): string;

/// <summary>
///   Converts a byte size into a human-readable form.
/// </summary>
/// <returns>
///   '1.2 KB', '3.4 MB', '512 bytes'
/// </returns>
function FormatHumanBytes(ABytes: Int64): string;

/// <summary>
///   Converts a number into a human-readable form.
/// </summary>
/// <param name="AValue">
///   Number to convert
/// </param>
/// <param name="ASuffix">
///   Unit suffix (e.g. 'rows', 'bytes'). Omitted if an empty string.
/// </param>
/// <returns>
///   '1,234 rows', '45.3K rows', '1.5M rows'
/// </returns>
function FormatHumanNumber(AValue: Int64; const ASuffix: string = ''): string;

/// <summary>
///   Returns the version information of the EXE file.
/// </summary>
/// <returns>
///   String in 'Major.Minor.Patch.Build' format
/// </returns>
function GetAppVersion: string;

/// <summary>
///   Returns whether a DetectFileType result is an image type.
/// </summary>
function IsImageType(const AType: string): Boolean;

/// <summary>
///   Determines whether a byte array is text (UTF-8/ASCII).
/// </summary>
function IsTextData(const AData: TBytes): Boolean;

/// <summary>
///   Converts to a JS string literal (wrapped including single quotes).
///   e.g. JsQuote('hello') = '''hello''' → 'hello' in JS.
///   A helper to reduce concatenation mistakes when assembling scripts.
/// </summary>
function JsQuote(const AText: string): string; inline;

/// <summary>
///   One line sent to the debugger (OutputDebugString on Windows). Does nothing in a release build.
/// </summary>
/// <param name="AMsg">
///   Debug message
/// </param>
procedure ODS(const AMsg: string); overload;

/// <summary>
///   The Format version of <see cref="ODS"/>.
/// </summary>
/// <param name="AFmt">
///   Format string
/// </param>
/// <param name="AArgs">
///   Format arguments
/// </param>
procedure ODS(const AFmt: string; const AArgs: array of const); overload;

/// <summary>
///   Converts SQL text to HTML. Keywords are shown in bold.
/// </summary>
/// <param name="ASQL">
///   Original SQL text
/// </param>
/// <returns>
///   HTML string with the &lt;html&gt; prefix
/// </returns>
function SqlToHtml(const ASQL: string): string;

/// <summary>
///   Returns the caption with the accelerator markup removed.
///   A Korean-style `(&X)` block is removed entirely (including the preceding space); for an English `&X` only the
///   `&` is removed. Used when reusing a menu item string as a toolbar button label.
/// </summary>
function StripCaptionAccelerator(const AText: string): string;

/// <summary>
///   Extracts the accelerator character from a caption and returns it in upper case.
///   Recognizes the Korean-style `(&X)` or English-style `&X` pattern.
///   `&&` is a literal `&`, so it is ignored.
/// </summary>
/// <param name="AText">Caption string (e.g. '파일(&F)', `&File`)</param>
/// <returns>Accelerator character (upper case). `#0` if there is none.</returns>
function GetCaptionAccelerator(const AText: string): Char;

/// <summary>
///   Returns the caption for displaying in a menu. Removes only the `&` mark and keeps the mnemonic letter and
///   parentheses.
///   Korean: '파일(&F)' → '파일(F)'. English: `&File` → `File`.
///   `&&` is converted to a literal `&`.
/// </summary>
/// <param name="AText">Original caption</param>
/// <param name="AMnemonicPos">1-based position of the character to underline in the result string. -1 if none.</param>
/// <param name="AMnemonicLen">Number of characters to underline (currently always 1 or 0).</param>
/// <returns>Caption string for display</returns>
function StripAccelKeepMnemonic(const AText: string; out AMnemonicPos: Integer; out AMnemonicLen: Integer): string;

/// <summary>
///   Returns the directory path where the executable is located (including the trailing delimiter).
/// </summary>
function AppPath: string;

/// <summary>
///   Returns the executable file name (without extension).
/// </summary>
function AppName: string;

implementation

{$REGION 'uses'}
uses
  System.Character,
  System.Internal.OsApi,
  System.ImageFiles,
  System.Log;
{$ENDREGION}

function WheelNotches(var ARem: Integer; AWheelDelta: Integer): Integer;
const
  { one notch of a mouse wheel (Windows' WHEEL_DELTA) }
  WHEEL_DELTA = 120;
begin
  if (ARem <> 0) and ((ARem > 0) <> (AWheelDelta > 0)) then
  begin
    ARem := 0;
  end;

  Inc(ARem, AWheelDelta);

  Result := ARem div WHEEL_DELTA;
  Dec(ARem, Result * WHEEL_DELTA);
end;


class function IfThen.Get<T>(ACondition: Boolean; const ATrue: T; const AFalse: T): T;
begin
  { 두 인자는 호출 시점에 이미 평가돼 들어온다 — 여기서 고를 뿐이다. 가드 용도로 쓰면
    안 되는 이유가 이것이며, 선언부 remarks 에 적어 두었다. }
  if ACondition then
  begin
    Result := ATrue;
  end
  else
  begin
    Result := AFalse;
  end;
end;

class function IfThen<T>.Get(ACondition: Boolean; const ATrue: T; const AFalse: T): T;
begin
  if ACondition then
  begin
    Result := ATrue;
  end
  else
  begin
    Result := AFalse;
  end;
end;

{$REGION 'Private helpers'}
{ '[Tag] 나머지...' 패턴에서 Tag 와 본문 분리. 없으면 Tag 빈 문자열.
  기존 252+ 호출이 `ODS('[Something] ...')` 포맷을 이미 따르고 있어 자동 카테고리 연동. }
procedure ExtractTag(const AFullMsg: string; out ATag, ABody: string);
begin
  ATag := '';
  ABody := AFullMsg;
  if (Length(AFullMsg) < 3) or (AFullMsg[1] <> '[') then
    Exit;

  var LClose := Pos(']', AFullMsg);
  if LClose < 3 then
    Exit;

  ATag := Copy(AFullMsg, 2, LClose - 2);
  ABody := Trim(Copy(AFullMsg, LClose + 1, MaxInt));
end;

function VRecToStr(const AValue: TVarRec): string;
begin
  case AValue.VType of
    vtInteger:
      Result := IntToStr(AValue.VInteger);
    vtBoolean:
      Result := BoolToStr(AValue.VBoolean, True);
    vtChar:
      Result := string(AValue.VChar);
    vtWideChar:
      Result := AValue.VWideChar;
    vtString:
      Result := string(AValue.VString^);
    vtAnsiString:
      Result := string(AnsiString(AValue.VAnsiString));
    vtWideString:
      Result := string(WideString(AValue.VWideString));
    vtUnicodeString:
      Result := string(AValue.VUnicodeString);
    vtExtended:
      Result := FloatToStr(AValue.VExtended^);
    vtCurrency:
      Result := CurrToStr(AValue.VCurrency^);
    vtInt64:
      Result := IntToStr(AValue.VInt64^);
    vtPointer:
      if AValue.VPointer = nil then
        Result := ''
      else
        Result := IntToHex(NativeUInt(AValue.VPointer));
    vtObject:
      if AValue.VObject = nil then
        Result := ''
      else
        Result := AValue.VObject.ClassName;
    vtVariant:
      Result := string(AValue.VVariant^);
  else
    Result := '';
  end;
end;
{$ENDREGION}

{$REGION 'Standalone'}

function BuildJson(AProc: TProc<TJsonObject>): string;
begin
  var LObj := TJsonObject.Create;
  try
    if Assigned(AProc) then
      AProc(LObj);

    Result := LObj.ToJSON;
  finally
    LObj.Free;
  end;
end;

function BuildString(AProc: TProc<System.SysUtils.TStringBuilder>): string;
begin
  var LSB := System.SysUtils.TStringBuilder.Create;
  try
    if Assigned(AProc) then
      AProc(LSB);

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function DetectFileType(const AData: TBytes): string;
begin
  Result := '';
  if Length(AData) < 4 then
    Exit;

  case ImageFileKindOf(AData) of
    ikPng: Exit('PNG');
    ikJpeg: Exit('JPEG');
    ikGif: Exit('GIF');
    ikBmp: Exit('BMP');
  end;

  { PDF }
  if (AData[0] = $25) and (AData[1] = $50) and (AData[2] = $44) and (AData[3] = $46) then
    Exit('PDF');

  { ZIP/XLSX/DOCX }
  if (AData[0] = $50) and (AData[1] = $4B) and (AData[2] = $03) and (AData[3] = $04) then
    Exit('ZIP');

  { SQLite }
  if (Length(AData) >= 6) and (AData[0] = $53) and (AData[1] = $51) and
     (AData[2] = $4C) and (AData[3] = $69) and (AData[4] = $74) and (AData[5] = $65) then
    Exit('SQLite');
end;

function ConstTimeEqual(const A, B: string): Boolean;
begin
  // 주의: <b>길이가 다르면 즉시 False</b> — 길이는 어차피 새어 나가고, 여기서 맞추려 해도
  //   문자열 비교로는 감출 수 없다.
  if Length(A) <> Length(B) then
  begin
    Exit(False);
  end;

  // 주의: <b>일치해도 끝까지 돈다.</b> 중간에 <c>Exit</c> 하면 상수 시간이 아니다 —
  //   그것이 이 함수를 만든 이유 전부다.
  var LDiff := 0;
  for var I := Low(A) to High(A) do
  begin
    LDiff := LDiff or (Ord(A[I]) xor Ord(B[I]));
  end;

  Result := LDiff = 0;
end;

function EscapeJS(const AText: string): string;
begin
  var LSB := TStringBuilder.Create(Length(AText) + 16);
  try
    for var I := 1 to Length(AText) do
    begin
      case AText[I] of
        '\':
          LSB.Append('\\');
        '''':
          LSB.Append('\''');
        '"':
          LSB.Append('\"');
        '<':
          LSB.Append('\x3C');
        '>':
          LSB.Append('\x3E');
        #10:
          LSB.Append('\n');
        #13: ; { skip CR }
        #9:
          LSB.Append('\t');
        #0:
          LSB.Append('\0');
      else
        LSB.Append(AText[I]);
      end;
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function FormatEx(const AFmt: string; const AArgs: array of const): string;
begin
  // 주의: 한 번 훑으며 바꾼다 — 자리표시자마다 Replace 를 돌리면 앞서 넣은 인자 값 안의 자리표시자 모양 글까지
  //   다시 치환되어, 사용자 입력이 다른 인자를 끌어들였다.
  var LSB := TStringBuilder.Create(Length(AFmt) + 16);
  try
    var I := 1;
    var LLen := Length(AFmt);
    while I <= LLen do
    begin
      if (I < LLen) and (AFmt[I] = '{') and (AFmt[I + 1] = '{') then
      begin
        var J := I + 2;
        var LIndex := 0;
        var LDigits := 0;
        while (J <= LLen) and (AFmt[J] >= '0') and (AFmt[J] <= '9') and (LDigits < 9) do
        begin
          LIndex := LIndex * 10 + (Ord(AFmt[J]) - Ord('0'));
          Inc(LDigits);
          Inc(J);
        end;

        if (LDigits > 0) and (J < LLen) and (AFmt[J] = '}') and (AFmt[J + 1] = '}') and (LIndex <= High(AArgs)) then
        begin
          LSB.Append(VRecToStr(AArgs[LIndex]));
          I := J + 2;
          Continue;
        end;
      end;

      LSB.Append(AFmt[I]);
      Inc(I);
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function FormatHumanBytes(ABytes: Int64): string;
begin
  if ABytes >= 1073741824 then
    Result := FormatFloat('#,##0.0', ABytes / 1073741824) + ' GB'
  else
  if ABytes >= 1048576 then
    Result := FormatFloat('#,##0.0', ABytes / 1048576) + ' MB'
  else
  if ABytes >= 1024 then
    Result := FormatFloat('#,##0.0', ABytes / 1024) + ' KB'
  else
    Result := IntToStr(ABytes) + ' bytes';
end;

function FormatHumanNumber(AValue: Int64; const ASuffix: string): string;
begin
  if AValue >= 1000000000 then
    Result := FormatFloat('#,##0.0', AValue / 1000000000) + 'G'
  else
  if AValue >= 1000000 then
    Result := FormatFloat('#,##0.0', AValue / 1000000) + 'M'
  else
  if AValue >= 1000 then
    Result := FormatFloat('#,##0.0', AValue / 1000) + 'K'
  else
    Result := FormatFloat('#,##0', AValue);

  if ASuffix <> '' then
    Result := Result + ' ' + ASuffix;
end;

function GetAppVersion: string;
begin
  var LMajor, LMinor, LRelease, LBuild: Word;
  if OsFileVersion(ParamStr(0), LMajor, LMinor, LRelease, LBuild) then
    Result := Format('%d.%d.%d.%d', [LMajor, LMinor, LRelease, LBuild])
  else
    Result := '0.0.0.0';
end;

function IsImageType(const AType: string): Boolean;
begin
  Result := (AType = 'PNG') or (AType = 'JPEG') or (AType = 'GIF') or (AType = 'BMP');
end;

function IsTextData(const AData: TBytes): Boolean;
begin
  var LLen := Length(AData);
  if LLen = 0 then
    Exit(False);

  { UTF-8 BOM }
  if (LLen >= 3) and (AData[0] = $EF) and (AData[1] = $BB) and (AData[2] = $BF) then
    Exit(True);

  { 최대 4KB 샘플링: 제어문자(0x00~0x08, 0x0E~0x1F except TAB/LF/CR) 비율 검사 }
  var LSample := LLen;
  if LSample > 4096 then
    LSample := 4096;

  var LNonText := 0;
  for var I := 0 to LSample - 1 do
  begin
    var LB := AData[I];
    if (LB < 32) and (LB <> 9) and (LB <> 10) and (LB <> 13) then
      Inc(LNonText);
  end;

  Result := LNonText = 0;
end;

function JsQuote(const AText: string): string;
begin
  Result := '''' + EscapeJS(AText) + '''';
end;

procedure ODS(const AMsg: string);
begin
  { ODS 는 개발용 추적 — 릴리즈에서는 전체 no-op. 디버거 출력뿐 아니라
    TLog.Debug 라우팅·ExtractTag 파싱까지 통째로 DEBUG 가드해 릴리즈 오버헤드를 0 으로. }
  {$IFDEF DEBUG}
  OsDebugOutput(AMsg);
  var LTag, LBody: string;
  ExtractTag(AMsg, LTag, LBody);
  try
    if TLog.Instance <> nil then
      TLog.Instance.Debug(LBody, LTag);
  except
    { 로그 기록 실패는 무시 — 진단용이므로 원본 흐름 방해 금지 }
  end;
  {$ENDIF}
end;

procedure ODS(const AFmt: string; const AArgs: array of const);
begin
  { 릴리즈에선 Format 비용도 들이지 않도록 호출 자체를 가드 }
  {$IFDEF DEBUG}
  ODS(Format(AFmt, AArgs));
  {$ENDIF}
end;

function SqlToHtml(const ASQL: string): string;
const
  CKeywords: array[0..29] of string = (
    'SELECT', 'FROM', 'WHERE', 'AND', 'OR', 'NOT',
    'INSERT', 'INTO', 'VALUES', 'UPDATE', 'SET', 'DELETE',
    'CREATE', 'ALTER', 'DROP', 'TABLE', 'INDEX', 'VIEW',
    'JOIN', 'LEFT', 'RIGHT', 'INNER', 'OUTER', 'ON',
    'ORDER', 'BY', 'GROUP', 'HAVING', 'LIMIT', 'AS');
begin
  { O(n²) 문자열 concat → TStringBuilder (대용량 SQL 성능) }
  var LSB := TStringBuilder.Create(Length(ASQL) + 32);
  try
    LSB.Append('<html>');

    var LPos := 1;
    var LLen := Length(ASQL);
    while LPos <= LLen do
    begin
      var LCh := ASQL[LPos];

      if LCh = #13 then
      begin
        Inc(LPos);
        Continue;
      end;

      if LCh = #10 then
      begin
        LSB.Append('<br>');
        Inc(LPos);
        Continue;
      end;

      if CharInSet(LCh, ['A'..'Z', 'a'..'z', '_']) then
      begin
        var LStart := LPos;
        while (LPos <= LLen) and CharInSet(ASQL[LPos], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
          Inc(LPos);

        var LWord := Copy(ASQL, LStart, LPos - LStart);

        var LIsKW := False;
        for var I := 0 to High(CKeywords) do
        begin
          if SameText(LWord, CKeywords[I]) then
          begin
            LIsKW := True;
            Break;
          end;
        end;

        if LIsKW then
          LSB.Append('<b>').Append(LWord.ToUpper).Append('</b>')
        else
          LSB.Append(LWord);
      end
      else
      begin
        { 주의: 나머지 글자는 HTML 로 이스케이프한다 — SQL 의 문자열 리터럴·비교 연산자(<, >, &)가 그대로 나가면
          태그로 읽혀 글이 사라지거나 리터럴 안의 마크업이 실행된다. }
        case LCh of
          '<':
            LSB.Append('&lt;');
          '>':
            LSB.Append('&gt;');
          '&':
            LSB.Append('&amp;');
          '"':
            LSB.Append('&quot;');
        else
          LSB.Append(LCh);
        end;
        Inc(LPos);
      end;
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function StripCaptionAccelerator(const AText: string): string;
begin
  if AText = '' then
    Exit('');

  { 1단계: 한글 스타일 `(&X)` 블록 통째로 제거 — 앞 공백도 함께 }
  SetLength(Result, Length(AText));
  var LLen := 0;
  var I := 1;
  while I <= Length(AText) do
  begin
    { ' (&X)' 또는 '(&X)' 패턴 — 5/4글자 통째로 skip }
    if (I + 3 <= Length(AText)) and
       (AText[I] = '(') and (AText[I + 1] = '&') and (AText[I + 3] = ')') then
    begin
      { 앞 공백 1개 제거 (있으면) }
      if (LLen > 0) and (Result[LLen] = ' ') then
        Dec(LLen);

      Inc(I, 4);
      Continue;
    end;

    Inc(LLen);
    Result[LLen] := AText[I];
    Inc(I);
  end;
  SetLength(Result, LLen);

  { 2단계: 영문 스타일 `&X` — `&` 만 제거 (`&&` 는 리터럴 `&` 로 보존) }
  if Pos('&', Result) > 0 then
    Result := Result.Replace('&&', #1, [rfReplaceAll])
                   .Replace('&', '', [rfReplaceAll])
                   .Replace(#1, '&', [rfReplaceAll]);
end;

function GetCaptionAccelerator(const AText: string): Char;
var
  I: Integer;
begin
  Result := #0;

  if AText = '' then
  begin
    Exit;
  end;

  { 한글 스타일: `(&X)` — `(` + `&` + 문자 + `)` }
  I := 1;
  while I <= Length(AText) - 3 do
  begin
    if (AText[I] = '(') and (AText[I + 1] = '&') and (AText[I + 3] = ')') then
    begin
      Result := UpCase(AText[I + 2]);
      Exit;
    end;

    Inc(I);
  end;

  { 영문 스타일: `&X` — `&&` 는 리터럴이므로 skip }
  I := 1;
  while I <= Length(AText) do
  begin
    if AText[I] = '&' then
    begin
      if (I + 1 <= Length(AText)) and (AText[I + 1] = '&') then
      begin
        { `&&` — 리터럴 & 이므로 2글자 건너뜀 }
        Inc(I, 2);
      end
      else
      if I + 1 <= Length(AText) then
      begin
        Result := UpCase(AText[I + 1]);
        Exit;
      end
      else
      begin
        Inc(I);
      end;
    end
    else
    begin
      Inc(I);
    end;
  end;
end;

function StripAccelKeepMnemonic(const AText: string; out AMnemonicPos: Integer; out AMnemonicLen: Integer): string;
var
  I: Integer;
  LFoundPos: Integer;
  LHasKoreanBlock: Boolean;
begin
  AMnemonicPos := -1;
  AMnemonicLen := 0;

  if AText = '' then
  begin
    Result := '';
    Exit;
  end;

  { I-2: GetCaptionAccelerator 와 우선순위 통일 — 한글 `(&X)` 블록이 있으면 영문
    `&Y` 마커는 mnemonic 위치 기록에서 무시한다. 둘 다 없거나 한글만/영문만인
    기존 단일-마커 캡션의 동작은 변경 없음. }
  LHasKoreanBlock := False;
  for var J := 1 to Length(AText) - 3 do
  begin
    if (AText[J] = '(') and (AText[J + 1] = '&') and (AText[J + 3] = ')') then
    begin
      LHasKoreanBlock := True;
      Break;
    end;
  end;

  var LSB := TStringBuilder.Create(Length(AText));
  try
    LFoundPos := -1;
    I := 1;
    while I <= Length(AText) do
    begin
      { 한글 스타일: `(&X)` — `&` 만 제거, 나머지 보존 }
      if (I + 3 <= Length(AText)) and (AText[I] = '(') and (AText[I + 1] = '&') and (AText[I + 3] = ')') then
      begin
        { `(` }
        LSB.Append('(');
        { `X` — mnemonic 위치 기록 (1-based, 현재 SB 길이 + 1) }
        if LFoundPos < 0 then
          LFoundPos := LSB.Length + 1;
        LSB.Append(AText[I + 2]);
        { `)` }
        LSB.Append(')');
        Inc(I, 4);
      end
      else
      if AText[I] = '&' then
      begin
        if (I + 1 <= Length(AText)) and (AText[I + 1] = '&') then
        begin
          { `&&` → 리터럴 `&` }
          LSB.Append('&');
          Inc(I, 2);
        end
        else
        if I + 1 <= Length(AText) then
        begin
          { 영문 스타일: `&X` — `&` 제거, `X` 보존.
            한글 `(&X)` 블록이 있으면 위치는 기록하지 않음(한글 우선). }
          if (LFoundPos < 0) and (not LHasKoreanBlock) then
            LFoundPos := LSB.Length + 1;
          LSB.Append(AText[I + 1]);
          Inc(I, 2);
        end
        else
        begin
          { 문자열 끝 `&` — 그냥 복사 }
          LSB.Append('&');
          Inc(I);
        end;
      end
      else
      begin
        LSB.Append(AText[I]);
        Inc(I);
      end;
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;

  if LFoundPos >= 1 then
  begin
    AMnemonicPos := LFoundPos;
    AMnemonicLen := 1;
  end;
end;

{$ENDREGION}

function AppPath: string;
begin
  Result := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
end;

function AppName: string;
begin
  Result := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
end;

end.
