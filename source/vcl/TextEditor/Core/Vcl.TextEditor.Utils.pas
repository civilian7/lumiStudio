{$WARN WIDECHAR_REDUCED OFF} // CharInSet is slow in loops
{$WARN IMPLICIT_STRING_CAST OFF}
unit Vcl.TextEditor.Utils;

{$I Vcl.TextEditor.Defines.inc}

interface

uses
  Winapi.ActiveX, Winapi.Windows, System.Classes, System.SysUtils, System.UITypes, Vcl.Graphics, Vcl.TextEditor.Types;

function AutoCursor(const ACursor: TCursor = crHourGlass): IAutoCursor;
function CaseNone(const AChar: Char): Char; inline;
function CaseStringNone(const AString: string): string; inline;
function CaseUpper(const AChar: Char): Char; inline;
function CharInString(const AChar: Char; const AString: string): Boolean; inline;
function ColorToHex(const AColor: TColor): string; inline;
function ConvertTabs(const ALine: string; ATabWidth: Integer; var AHasTabs: Boolean; const AColumns: Boolean): string;
function DeleteWhitespace(const AValue: string): string;
function FormatForClipboard(const AText: string): UTF8String;
function GetBOFPosition: TTextEditorTextPosition; inline;
function GetHTMLClipboardFormat: Cardinal;
function GetPosition(const AChar, ALine: Integer): TTextEditorTextPosition; inline;
function GetViewPosition(const AColumn: Integer; const ARow: Integer): TTextEditorViewPosition; inline;
function IsAnsiUnicodeChar(const AChar: Char): Boolean; inline;
function IsCombiningCharacter(const AChar: PChar): Boolean; inline;
function IsRightToLeftCharacter(const AChar: Char; const AAllowEmptySpace: Boolean = True): Boolean; inline;
{ Whether this character takes two cells in the monospace grid (full-width, emoji). See the implementation comment.
  Warning: not inline: the body reads a lookup table of the implementation section, so it cannot be inlined
    (E2441). Instead, all it does is one array index, which is cheaper than the old inlined thirty conditionals. }
function IsWideChar(const AChar: Char): Boolean;
/// <summary>
///   Number of code units of the one character cluster starting at <paramref name="AIndex"/> (1-based).
/// </summary>
/// <remarks>
///   Warning: when drawing on a cell grid, cut in this unit. Drawing code unit by code unit splits surrogate
///   pairs in half, so supplementary-plane emoji draw nothing (😀🚀), and variation selectors come off so
///   <c>⚠️</c> appears as a black-and-white triangle.
///   <para>What is kept in a cluster: surrogate pairs, variation selectors (FE0E/FE0F), keycap (20E3), combining
///   marks (0300~036F), the next character joined by ZWJ (200D), skin tone modifiers (1F3FB~1F3FF).</para>
///   <para>Warning: these are not the full grapheme cluster rules: the editor's caret and selection move by
///   code unit, and changing that too would be a much bigger job. Here only drawing is matched.</para>
/// </remarks>
{ the text before AAt, in the line that starts at ALineStart, ends with AText; blanks between them do not count.
  False for an empty AText }
function FollowsText(const ALineStart, AAt: PChar; const AText: string): Boolean;
function GlyphClusterLength(const AText: string; const AIndex: Integer): Integer;
function IsSamePosition(const APosition1, APosition2: TTextEditorTextPosition): Boolean; inline;
/// <summary>Returns the work area of the monitor (excluding the taskbar) that contains the given screen
///   coordinate. Used to keep popups and hint windows on screen. <c>Screen.DesktopWidth/DesktopHeight</c> is the size
///   of the whole desktop of all monitors, so on multiple monitors it clamps to odd places and does not avoid the
///   taskbar area either.</summary>
/// <param name="APoint">Reference screen coordinate.</param>
/// <returns>Work area rectangle of that monitor. The primary monitor's work area if no monitor is found.</returns>
function WorkAreaForPoint(const APoint: TPoint): TRect;
function MessageDialog(const AMessage: string; const ADlgType: TMsgDlgType; const AButtons: TMsgDlgButtons; const ADefaultButton: TMsgDlgBtn): Integer;
function MiddleColor(const AColor1, AColor2: TColor): TColor; inline;
function TitleCase(const AValue: string): string;
function ToggleCase(const AValue: string): string;
function Trim(const AText: string): string;
function TrimLeft(const AText: string): string;
function TrimRight(const AText: string): string;
procedure ClearList(var AList: TList);
procedure FreeList(var AList: TList);

implementation

uses
  System.Character, System.Generics.Collections, Vcl.WinControls, Vcl.WinForms, Vcl.TextEditor.Consts,
  // [SC] IsWideChar 의 조회표는 Symbols.json 의 wideRanges 로 짓는다 — 그 유닛은 이 유닛을
  //   쓰지 않으므로 순환이 되지 않는다.
  Vcl.TextEditor.Symbols
{$IFDEF ALPHASKINS}
  , sDialogs
{$ELSE}
  , Vcl.Dialogs
{$ENDIF};

const
  TEXT_EDITOR_UTF8_BOM: array [0 .. 2] of Byte = ($EF, $BB, $BF);

var
  { IsWideChar 의 조회표 — BMP 전체(64K). 자세한 것은 그 함수의 주석 참조. }
  GWide: array [Word] of Boolean;
  GWideReady: Boolean = False;

{ 사전이 없을 때 쓰는 최소한의 전각 범위.
  주의: <b>비워 두면 안 된다.</b> 사전 파일이 빠진 배포본에서 <b>한글이 한 칸으로 세어져</b>
    글자가 겹치고 캐럿이 어긋난다 — 이모지가 안 맞는 것과 견줄 수 없는 고장이다.
    이모지 범위는 여기 두지 않는다: 없으면 이모지만 어긋나고, 그건 사전을 넣으면 낫는다. }
const
  WIDE_FALLBACK: array [0 .. 9] of TCodeRange = (
    (First: $2E80; Last: $303E),   // CJK 부수·강희 부수·한중일 기호/구두점
    (First: $3041; Last: $33FF),   // 가나·한글 호환 자모·한중일 기호
    (First: $3400; Last: $4DBF),   // CJK 통합 한자 확장 A
    (First: $4E00; Last: $9FFF),   // CJK 통합 한자
    (First: $A000; Last: $A4CF),   // 이/Yi 음절
    (First: $AC00; Last: $D7A3),   // 한글 음절(완성형)
    (First: $F900; Last: $FAFF),   // CJK 호환 한자
    (First: $FE30; Last: $FE4F),   // CJK 호환 형태
    (First: $FF00; Last: $FF60),   // 전각 ASCII 변형
    (First: $FFE0; Last: $FFE6)    // 전각 기호(￦ ￥ ￡)
  );

procedure BuildWideTable;

  procedure Mark(const ARange: TCodeRange);
  begin
    var LFrom := ARange.First;
    var LTo := ARange.Last;

    if LFrom < 0 then
    begin
      LFrom := 0;
    end;

    { 보충면은 대리쌍이라 여기 오지 않는다 — BMP 밖은 그냥 버린다. }
    if LTo > $FFFF then
    begin
      LTo := $FFFF;
    end;

    for var LCode := LFrom to LTo do
    begin
      GWide[LCode] := True;
    end;
  end;

begin
  GWideReady := True;

  FillChar(GWide, SizeOf(GWide), 0);

  var LRanges := SymbolWideRanges;

  if Length(LRanges) = 0 then
  begin
    for var LI := Low(WIDE_FALLBACK) to High(WIDE_FALLBACK) do
    begin
      Mark(WIDE_FALLBACK[LI]);
    end;

    Exit;
  end;

  for var LRange in LRanges do
  begin
    Mark(LRange);
  end;
end;

type
  TCursorPair = record
    NewCursor : TCursor;
    OriginalCursor: TCursor;
    procedure Initialize(const AOriginalCursor, ANewCursor: TCursor);
  end;

  TAutoCursor = class(TInterfacedObject, IAutoCursor)
  private
    FCursorStack: TList<TCursorPair>;
    function AddCursorToStack(const ACursor: TCursor): Integer;
    procedure EndCursor(const AResetToFirst: Boolean); overload;
  public
    constructor Create(const ACursor: TCursor);
    destructor Destroy; override;
    procedure BeginCursor(const ACursor: TCursor);
    procedure EndCursor; overload;
  end;

var
  CF_HTML: TClipFormat = 0;

function FollowsText(const ALineStart, AAt: PChar; const AText: string): Boolean;
begin
  if AText = '' then
    Exit(False);
  var LEnd := AAt;
  while (LEnd > ALineStart) and CharInSet((LEnd - 1)^, [' ', #9]) do
    Dec(LEnd);
  Result := (LEnd - ALineStart >= Length(AText)) and (StrLComp(LEnd - Length(AText), PChar(AText), Length(AText)) = 0);
end;

function AutoCursor(const ACursor: TCursor = crHourGlass): IAutoCursor;
begin
  Result := TAutoCursor.Create(aCursor);
end;

function ToggleCase(const AValue: string): string;
var
  LValue: string;
begin
  Result := UpperCase(AValue);

  LValue := LowerCase(AValue);

  for var LIndex := 1 to AValue.Length do
  if Result[LIndex] = AValue[LIndex] then
    Result[LIndex] := LValue[LIndex];
end;

function TitleCase(const AValue: string): string;
var
  LIndex, LLength: Integer;
  LChar: string;
begin
  Result := '';

  LIndex := 1;
  LLength := AValue.Length;

  SetLength(Result, LLength);

  while LIndex <= LLength do
  begin
    LChar := AValue[LIndex];

    if LIndex > 1 then
    begin
      if AValue[LIndex - 1] = ' ' then
      begin
        LChar := UpperCase(LChar);
      end
      else
      begin
        LChar := LowerCase(LChar);
      end;
    end
    else
    begin
      LChar := UpperCase(LChar);
    end;

    Result[LIndex] := LChar[1];

    Inc(LIndex);
  end;
end;

function Trim(const AText: string): string;
var
  LLength, LIndex: Integer;
begin
  LLength := AText.Length - 1;
  LIndex := 0;

  if (LLength = -1) or (AText.Chars[LIndex] > ' ') and (AText.Chars[LLength] > ' ') then
    Exit(AText);

  while (LIndex <= LLength) and (AText.Chars[LIndex] <= ' ') do
  if AText.Chars[LIndex] = TControlCharacters.Substitute then
    Break
  else
    Inc(LIndex);

  if LIndex > LLength then
    Exit('');

  while AText.Chars[LLength] <= ' ' do
  if AText.Chars[LLength] = TControlCharacters.Substitute then
    Break
  else
    Dec(LLength);

  Result := AText.SubString(LIndex, LLength - LIndex + 1);
end;

function TrimLeft(const AText: string): string;
var
  LLength, LIndex: Integer;
begin
  LLength := AText.Length - 1;
  LIndex := 0;

  while (LIndex <= LLength) and (AText.Chars[LIndex] <= ' ') do
  if AText.Chars[LIndex] = TControlCharacters.Substitute then
    Break
  else
    Inc(LIndex);

  if LIndex > 0 then
    Result := AText.SubString(LIndex)
  else
    Result := AText;
end;

function TrimRight(const AText: string): string;
var
  LIndex: Integer;
begin
  LIndex := AText.Length - 1;

  if (LIndex >= 0) and (AText.Chars[LIndex] > ' ') then
    Result := AText
  else
  begin
    while (LIndex >= 0) and (AText.Chars[LIndex] <= ' ') do
    if AText.Chars[LIndex] = TControlCharacters.Substitute then
      Break
    else
      Dec(LIndex);

    Result := AText.SubString(0, LIndex + 1);
  end;
end;

function CaseNone(const AChar: Char): Char;
begin
  Result := AChar;
end;

function CaseStringNone(const AString: string): string;
begin
  Result := AString;
end;

function CaseUpper(const AChar: Char): Char;
begin
  Result := AChar;

  case AChar of
    'a'..'z':
      Result := Char(Word(AChar) and $FFDF);
    { Turkish special characters }
    'ç', 'Ç':
      Result := 'C';
    'ı', 'İ':
      Result := 'I';
    'ş', 'Ş':
      Result := 'S';
    'ğ', 'Ğ':
      Result := 'G';
  end;
end;

function CharInString(const AChar: Char; const AString: string): Boolean;
var
  LLength: Integer;
begin
  Result := False;

  LLength := AString.Length;

  if LLength = 0 then
    Exit;

  for var LIndex := 1 to LLength do
  if AChar = AString[LIndex] then
    Exit(True);
end;

function ColorToHex(const AColor: TColor): string;
var
  LRGB: Integer;
begin
  LRGB := ColorToRGB(AColor);

  Result := '#' + IntToHex(GetRValue(LRGB), 2) + IntToHex(GetGValue(LRGB), 2) + IntToHex(GetBValue(LRGB), 2);
end;

function ConvertTabs(const ALine: string; ATabWidth: Integer; var AHasTabs: Boolean; const AColumns: Boolean): string;
var
  LPosition: Integer;
  LCount: Integer;
begin
  Result := ALine;

  AHasTabs := False;

  LPosition := 1;

  while True do
  begin
    LPosition := Pos(TControlCharacters.Tab, Result, LPosition);

    if LPosition = 0 then
      Break;

    AHasTabs := True;

    Delete(Result, LPosition, Length(TControlCharacters.Tab));

    LCount := ATabWidth;

    { 주의: <b>탭 앞의 칸 수는 <c>LPosition - 1</c> 이다</b>(사용자 신고 2026-09-16: 「문서내에
      탭문자가 있는 경우 해당 행의 캐럿 위치를 잘못 계산」). 예전 식은
      <c>(LPosition - ATabWidth - 1) mod ATabWidth</c> 로 탭 폭을 한 번 더 빼, 줄 앞 네 칸 안의
      탭에서 피제수가 <b>음수</b>가 됐다 — 델파이의 <c>mod</c> 는 피제수 부호를 따르므로
      <c>-3 mod 4 = -3</c> 이고, 그 결과 <c>a#9b</c> 의 탭이 3칸이 아니라 <b>7칸</b>으로 펴졌다.
      주의: 그리기(<c>GetTokenWidth</c>)와 캐럿 칸 변환(<c>TextToViewPosition</c>)은 이미 맞는 식을
        쓰고, 캐럿 <b>픽셀</b>만 이 펼친 문자열(<c>ExpandedStrings</c>)로 재어서 탭이 든 줄에서
        캐럿만 어긋났다. 줄 맨 앞의 들여쓰기 탭은 <c>-4 mod 4 = 0</c> 이라 우연히 맞아 드러나지
        않았다.
      주의: <c>LPosition</c> 은 <b>이미 편 문자열</b>에서의 자리다 — 앞의 탭이 벌써 탭 자리까지
        펴졌으므로 그대로 칸 수로 쓰면 된다. }
    if AColumns then
      LCount := ATabWidth - (LPosition - 1) mod ATabWidth;

    Insert(StringOfChar(TCharacters.Space, LCount), Result, LPosition);

    Inc(LPosition, LCount);
  end;
end;

function IsAnsiUnicodeChar(const AChar: Char): Boolean;
begin
  case AChar of
    '™', '€', 'ƒ', '„', '†', '‡', 'ˆ', '‰', 'Š', '‹', 'Œ', 'Ž', '‘', '’', '“', '”', '•', '–', '—', '˜', 'š', '›', 'œ',
    'ž', 'Ÿ':
    Result := True;
  else
    Result := False;
  end;
end;

function IsCombiningCharacter(const AChar: PChar): Boolean;
begin
  Result := AChar^.GetUnicodeCategory in [TUnicodeCategory.ucCombiningMark, TUnicodeCategory.ucEnclosingMark,
    TUnicodeCategory.ucNonSpacingMark];
end;

function WorkAreaForPoint(const APoint: TPoint): TRect;
begin
  var LMonitor := Screen.MonitorFromPoint(APoint, mdNearest);
  if Assigned(LMonitor) then
    Result := LMonitor.WorkareaRect
  else
    Result := Screen.WorkAreaRect;
end;

function IsWideChar(const AChar: Char): Boolean;
begin
  { 주의: <b>모노스페이스 격자에서 2열을 차지하는가.</b> 한글·한자·가나 같은 전각과 이모지가
    여기에 해당한다. 폭 계산이 이 함수 하나에서 나오므로, 여기가 틀리면 <b>그리기·캐럿·
    히트테스트가 한꺼번에</b> 어긋난다(글자가 겹쳐 보이거나 캐럿이 글자 가운데에 선다).

    주의: <b>범위는 <c>Symbols.json</c> 의 <c>wideRanges</c> 에 있다</b> — 코드에 조건문으로
      늘어놓으면 글자 하나를 더할 때마다 패키지를 다시 빌드해야 하고, 무엇이 들었는지
      읽어 보기도 어렵다.
    주의: <b>조회표를 한 번 짓고 그 뒤로는 배열 색인 한 번이다.</b> 이 함수는 <u>글자마다</u>
      불린다 — 페인트 한 번에 수천 번이라 여기서 구간을 훑으면 안 된다. 64KB 를 쓰는 대신
      조건문 스무 개를 없앤 셈이라 예전보다 오히려 빠르다.
    주의: <b>보충면(U+1F600 등)은 여기에 오지 않는다</b> — UTF-16 대리쌍이라 코드유닛이 둘이고,
      셀 셈이 유닛 단위라 저절로 2열이 된다.
    주의: 남는 어긋남: ZWJ 로 이은 것(👨‍💻)과 키캡(#️⃣)은 유닛 수가 그려지는 폭보다 많아 뒤에
      빈 자리가 생긴다. 겹쳐 보이는 것보다는 낫다고 보고 여기까지만 한다. }
  if not GWideReady then
  begin
    BuildWideTable;
  end;

  Result := GWide[Ord(AChar)];
end;

function GlyphClusterLength(const AText: string; const AIndex: Integer): Integer;

  { AAt 에서 시작하는 <b>바탕 글자</b> 하나의 길이 — 대리쌍이면 2, 아니면 1. }
  function BaseLen(const AAt: Integer): Integer;
  begin
    Result := 0;

    if (AAt < 1) or (AAt > AText.Length) then
    begin
      Exit;
    end;

    Result := 1;

    if (Ord(AText[AAt]) >= $D800) and (Ord(AText[AAt]) <= $DBFF) and (AAt < AText.Length) and
      (Ord(AText[AAt + 1]) >= $DC00) and (Ord(AText[AAt + 1]) <= $DFFF) then
    begin
      Result := 2;
    end;
  end;

  { 뒤에 붙어 <b>앞 글자를 꾸미는</b> 것인가(스스로 서지 못하는 것). }
  function IsExtender(const AAt: Integer): Boolean;
  begin
    Result := False;

    if (AAt < 1) or (AAt > AText.Length) then
    begin
      Exit;
    end;

    var LCode := Ord(AText[AAt]);

    { 변형 선택자·키캡·결합 기호 }
    if (LCode = $FE0E) or (LCode = $FE0F) or (LCode = $20E3) or
      ((LCode >= $0300) and (LCode <= $036F)) then
    begin
      Exit(True);
    end;

    { 살색 조절자 U+1F3FB~U+1F3FF — 대리쌍 D83C DFFB..DFFF }
    if (LCode = $D83C) and (AAt < AText.Length) then
    begin
      var LLow := Ord(AText[AAt + 1]);

      Result := (LLow >= $DFFB) and (LLow <= $DFFF);
    end;
  end;

begin
  Result := BaseLen(AIndex);

  if Result = 0 then
  begin
    Exit;
  end;

  var LAt := AIndex + Result;

  while LAt <= AText.Length do
  begin
    if IsExtender(LAt) then
    begin
      var LExt := 1;

      { 살색 조절자는 대리쌍이라 둘을 함께 먹는다. }
      if Ord(AText[LAt]) = $D83C then
      begin
        LExt := 2;
      end;

      Inc(Result, LExt);
      Inc(LAt, LExt);

      Continue;
    end;

    { ZWJ 는 <b>뒤에 오는 글자까지</b> 한 덩이로 묶는다(👨‍💻). }
    if Ord(AText[LAt]) = $200D then
    begin
      var LNext := BaseLen(LAt + 1);

      if LNext = 0 then
      begin
        Break;
      end;

      Inc(Result, 1 + LNext);
      Inc(LAt, 1 + LNext);

      Continue;
    end;

    Break;
  end;
end;
function MiddleColor(const AColor1, AColor2: TColor): TColor;
var
  LRed, LGreen, LBlue: Byte;
begin
  LRed := (GetRValue(AColor1) + GetRValue(AColor2)) shr 1;
  LGreen := (GetGValue(AColor1) + GetGValue(AColor2)) shr 1;
  LBlue := (GetBValue(AColor1) + GetBValue(AColor2)) shr 1;

  Result := RGB(LRed, LGreen, LBlue);
end;

procedure FreeList(var AList: TList);
begin
  ClearList(AList);

  if Assigned(AList) then
  begin
    AList.Free;
    AList := nil;
  end;
end;

procedure ClearList(var AList: TList);
begin
  if not Assigned(AList) then
    Exit;

  for var LIndex := AList.Count - 1 downto 0 do
  if Assigned(AList[LIndex]) then
  begin
    TObject(AList[LIndex]).Free;
    AList[LIndex] := nil;
  end;

  AList.Clear;
end;

function DeleteWhitespace(const AValue: string): string;
var
  LIndex2: Integer;
begin
  SetLength(Result, AValue.Length);

  LIndex2 := 0;

  for var LIndex := 1 to AValue.Length do
  if not AValue[LIndex].IsWhiteSpace then
  begin
    Inc(LIndex2);
    Result[LIndex2] := AValue[LIndex];
  end;

  SetLength(Result, LIndex2);
end;

function MessageDialog(const AMessage: string; const ADlgType: TMsgDlgType; const AButtons: TMsgDlgButtons;
  const ADefaultButton: TMsgDlgBtn): Integer;
begin
{$IFDEF ALPHASKINS}
  with sCreateMessageDialog(AMessage, ADlgType, AButtons, ADefaultButton) do
{$ELSE}
  with CreateMessageDialog(AMessage, ADlgType, AButtons, ADefaultButton) do
{$ENDIF}
  try
    HelpContext := 0;
    HelpFile := '';
    Position := poMainFormCenter;
    Result := ShowModal;
  finally
    Free;
  end;
end;

{ 주의: <b>GDI 글자 재기(<c>TextWidth</c>·<c>TextHeight</c>)와 <c>ResizeBitmap</c> 을 지웠다</b>
  (2026-09-15). 앞의 둘은 <c>TCanvas</c> 의 <c>GetTextExtentPoint32</c> 였는데 재는 일은
  <c>TD2DCanvas</c>(DirectWrite)로 옮겼고, <c>ResizeBitmap</c> 은 글리프 비트맵을 DPI 로
  늘리던 것인데 그 비트맵이 사라졌다(<c>TextEditor.Glyph</c> 머리말). 셋 다 부르는 곳이
  하나도 남지 않았다. }

function GetBOFPosition: TTextEditorTextPosition;
begin
  Result.Char := 1;
  Result.Line := 0;
end;

function GetPosition(const AChar, ALine: Integer): TTextEditorTextPosition;
begin
  Result.Char := AChar;
  Result.Line := ALine;
end;

function GetViewPosition(const AColumn: Integer; const ARow: Integer): TTextEditorViewPosition;
begin
  Result.Column := AColumn;
  Result.Row := ARow;
end;

function IsRightToLeftCharacter(const AChar: Char; const AAllowEmptySpace: Boolean = True): Boolean;
begin
  { Hebrew: 1424-1535, Arabic: 1536-1791, Arabic Supplement: 1872–1919 }
  case Ord(AChar) of
    9, 32:
      Result := AAllowEmptySpace;
    1424..1791, 1872..1919:
      Result := True;
  else
    Result := False;
  end;
end;

function IsSamePosition(const APosition1, APosition2: TTextEditorTextPosition): Boolean;
begin
  Result := (APosition1.Line = APosition2.Line) and (APosition1.Char = APosition2.Char);
end;

function GetHTMLClipboardFormat: Cardinal;
begin
  if CF_HTML = 0 then
    CF_HTML := RegisterClipboardFormat('HTML Format');

  Result := CF_HTML;
end;

{ https://docs.microsoft.com/en-us/troubleshoot/developer/visualstudio/cpp/general/add-html-code-clipboard }
function FormatForClipboard(const AText: string): UTF8String;
const
  Version = 'Version:1.0';
  StartHTML = 'StartHTML:';
  EndHTML = 'EndHTML:';
  StartFragment = 'StartFragment:';
  EndFragment = 'EndFragment:';
  DocType = '<!DOCTYPE>';
  HTMLBegin = '<html><body><!--StartFragment-->';
  HTMLEnd = '<!--EndFragment--></body></html>';
  DescriptionLength = Length(Version) + Length(StartHTML) + Length(EndHTML) + Length(StartFragment) + Length(EndFragment) + 40;
var
  LStartHTML, LStartFragment, LEndFragment, LEndHTML: Integer;
begin
  Result := AText;

  LStartHTML := DescriptionLength;
  LStartFragment := LStartHTML + Length(DocType) + Length(HTMLBegin);
  LEndFragment := LStartFragment + Length(Result);
  LEndHTML := LEndFragment + Length(HTMLEnd);

  Result := Version + sLineBreak +
    Format('%s%.8d', [StartHTML, LStartHTML]) + sLineBreak +
    Format('%s%.8d', [EndHTML, LEndHTML]) + sLineBreak +
    Format('%s%.8d', [StartFragment, LStartFragment]) + sLineBreak +
    Format('%s%.8d', [EndFragment, LEndFragment]) + sLineBreak +
    DocType + HTMLBegin + Result + HTMLEnd;
end;

{ TAutoCursor }

function TAutoCursor.AddCursorToStack(const ACursor: TCursor): Integer;
var
  LCursorPair: TCursorPair;
begin
  LCursorPair.Initialize(Screen.Cursor, ACursor);

  Result := FCursorStack.Add(LCursorPair);
end;

procedure TAutoCursor.BeginCursor(const ACursor: TCursor);
var
  LIndex: Integer;
begin
  LIndex := AddCursorToStack(ACursor);

  Screen.Cursor := FCursorStack[LIndex].NewCursor;
end;

constructor TAutoCursor.Create(const ACursor: TCursor);
begin
  inherited Create;

  FCursorStack := TList<TCursorPair>.Create;

  BeginCursor(ACursor);
end;

destructor TAutoCursor.Destroy;
begin
  EndCursor(True);

  FCursorStack.Free;

  inherited;
end;

procedure TAutoCursor.EndCursor;
begin
  EndCursor(False);
end;

procedure TAutoCursor.EndCursor(const AResetToFirst: Boolean);
var
  LLastIndex: Integer;
begin
  if FCursorStack.Count >= 1 then
  begin
    if AResetToFirst then
    begin
      Screen.Cursor := FCursorStack[0].OriginalCursor;
      FCursorStack.Clear;
    end
    else
    begin
      LLastIndex := FCursorStack.Count - 1;

      Screen.Cursor := FCursorStack[LLastIndex].OriginalCursor;
      FCursorStack.Delete(LLastIndex);
    end;
  end;
end;

{ TCursorPair }

procedure TCursorPair.Initialize(const AOriginalCursor, ANewCursor: TCursor);
begin
  OriginalCursor := AOriginalCursor;
  NewCursor := ANewCursor;
end;

end.
