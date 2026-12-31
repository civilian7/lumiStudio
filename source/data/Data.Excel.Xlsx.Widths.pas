/// <summary>
///   The unit of Excel column width — the digit width of the workbook's default font, and the calculation that
///   converts between the file's width and 96 DPI pixels with it.
/// </summary>
/// <remarks>
///   <para>The file's width is a character count, so the default font must be known to get pixels (ECMA-376
///   18.3.1.13). The default font is the first font of styles, as Excel does. Even if the xf of the Normal style
///   points to another font, Excel measures with the first font.</para>
///   <para>No screen is needed. Measured with GDI on a memory DC; if it cannot be measured, estimated from the
///   size. A font measured once is not measured again.</para>
/// </remarks>
unit Data.Excel.Xlsx.Widths;

interface

{$REGION 'uses'}
uses
  Data.Excel.Xlsx.Book;
{$ENDREGION}

type
  /// <summary>One font — only what determines the digit width among a font of styles.</summary>
  TXlsxFont = record
    Name: string;
    /// <summary>Points.</summary>
    Size: Double;
    Bold: Boolean;
    Italic: Boolean;
    /// <summary>Font family (1 roman, 2 swiss, 3 fixed width…). Selects a substitute when there is no font of that
/// name. 0 is unknown.</summary>
    Family: Integer;
    CharSet: Integer;
    class function Create(const AName: string; ASize: Double; ABold: Boolean = False; AItalic: Boolean = False): TXlsxFont; static;
  end;

/// <summary>The default font of the workbook. For a theme font, picks the one matching the screen language as
/// Excel does.</summary>
function XlsxDefaultFont(ABook: TXlsxBook): TXlsxFont;
/// <summary>
///   Name of the theme font (AScheme is minor or major). The one set for the screen language's script, otherwise
///   the East Asian font — the order confirmed in Korean Excel.
///   If neither exists it is an empty string, and then Excel uses the name written in styles.
/// </summary>
function XlsxThemeFontName(ABook: TXlsxBook; const AScheme: string): string;
/// <summary>The digit width Excel uses as the unit of column width (96 DPI pixels).</summary>
function XlsxDigitWidth(const AFont: TXlsxFont): Integer;
/// <summary>The file's width to pixels.</summary>
function XlsxWidthToPixels(AWidth: Double; ADigitWidth: Integer): Integer;
/// <summary>Pixels to the file's width. Reading it back gives the same pixels.</summary>
function XlsxPixelsToWidth(APixels, ADigitWidth: Integer): Double;
/// <summary>Pixels of a column with no width written. ACharacters is baseColWidth (default 8).</summary>
function XlsxDefaultColumnPixels(ADigitWidth: Integer; ACharacters: Integer = 8): Integer;
/// <summary>The height Excel gives a row of one line in this font (96 DPI pixels); 0 when the font is not on this
/// computer. Bold and italic do not change it. A row without a height of its own is as tall as the tallest of its
/// fonts, whatever height the file has written for it.</summary>
function XlsxRowPixels(const AFont: TXlsxFont): Integer;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  Winapi.Windows,
  Data.Excel.Xlsx.Xml;
{$ENDREGION}

type
  TMeasuredFont = record
    Key: string;
    DigitWidth: Integer;
  end;

var
  { SRWLOCK 은 0 이 처음 상태라 초기화 구역이 필요 없다 }
  MeasuredLock: SRWLOCK;
  MeasuredFonts: TArray<TMeasuredFont>;

class function TXlsxFont.Create(const AName: string; ASize: Double; ABold, AItalic: Boolean): TXlsxFont;
begin
  Result := Default(TXlsxFont);
  Result.Name := AName;
  Result.Size := ASize;
  Result.Bold := ABold;
  Result.Italic := AItalic;
end;

function ReadRelatedPart(ABook: TXlsxBook; const AKind: string; out AData: TBytes): Boolean;
begin
  var Relations := autofree ABook.ReadRels(ABook.WorkbookPart);
  for var Item in Relations.Values do
    if Item.Value.EndsWith('/' + AKind) then
      Exit(ABook.TryReadPart(Item.Key, AData));
  Result := False;
end;

function XlsxThemeFontName(ABook: TXlsxBook; const AScheme: string): string;
begin
  Result := '';
  var Language := GetUserDefaultUILanguage;
  var Script := '';
  case Language and $3FF of
    LANG_KOREAN: Script := 'Hang';
    LANG_JAPANESE: Script := 'Jpan';
    LANG_CHINESE:
      Script := if (Language = $0404) or (Language = $0C04) or (Language = $1404) then 'Hant' else 'Hans';
  end;
  if Script = '' then
    Exit;

  var Data: TBytes;
  if not ReadRelatedPart(ABook, 'theme', Data) then
  begin
    { 테마가 없는 파일에는 엑셀이 제 기본 테마를 쓴다 }
    if Script = 'Hang' then
      Result := '맑은 고딕';
    Exit;
  end;

  var Xml := autofree TXmlReader.Create(Data);
  var IsInside := False;
  while Xml.Next <> xtEof do
    if Xml.NameIs(AScheme + 'Font') then
    begin
      if Xml.Token = xtEnd then
        Break;
      IsInside := Xml.Token = xtStart;
    end
    else if IsInside and (Xml.Token = xtStart) then
      if Xml.NameIs('ea') then
        Result := Xml.Attr('typeface')
      else if Xml.NameIs('font') and (Xml.Attr('script') = Script) and (Xml.Attr('typeface') <> '') then
        Exit(Xml.Attr('typeface'));
end;

function XlsxDefaultFont(ABook: TXlsxBook): TXlsxFont;
begin
  Result := TXlsxFont.Create(if GetUserDefaultUILanguage and $3FF = LANG_KOREAN then '맑은 고딕' else 'Calibri', 11);
  var Data: TBytes;
  if not ReadRelatedPart(ABook, 'styles', Data) then
    Exit;

  var Xml := autofree TXmlReader.Create(Data);
  var IsInside := False;
  var Scheme := '';
  while Xml.Next <> xtEof do
  begin
    if Xml.Token = xtEnd then
    begin
      if Xml.NameIs('font') or Xml.NameIs('fonts') then
        Break;
      Continue;
    end;
    if Xml.Token <> xtStart then
      Continue;

    if Xml.NameIs('font') then
      IsInside := True
    else if IsInside then
    begin
      var Value := Xml.Attr('val');
      if Xml.NameIs('name') then
        Result.Name := Value
      else if Xml.NameIs('sz') then
        Result.Size := StrToFloatDef(Value, 11, TFormatSettings.Invariant)
      else if Xml.NameIs('b') then
        Result.Bold := (Value <> '0') and not SameText(Value, 'false')
      else if Xml.NameIs('i') then
        Result.Italic := (Value <> '0') and not SameText(Value, 'false')
      else if Xml.NameIs('family') then
        Result.Family := StrToIntDef(Value, 0)
      else if Xml.NameIs('charset') then
        Result.CharSet := StrToIntDef(Value, 0)
      else if Xml.NameIs('scheme') then
        Scheme := Value;
    end;
  end;

  if (Scheme = 'minor') or (Scheme = 'major') then
  begin
    var Themed := XlsxThemeFontName(ABook, Scheme);
    if Themed <> '' then
      Result.Name := Themed;
  end;
end;

{ 재지 못할 때의 어림 }
function EstimatedDigitWidth(const AFont: TXlsxFont): Integer;
begin
  var AtEleven := if AFont.Name.StartsWith('맑은') or AFont.Name.StartsWith('Malgun') then 8 else 7;
  Result := Max(Round(AtEleven * AFont.Size / 11), 4);
end;

function NoteFont(AFont: PLOGFONTW; AMetrics: Pointer; AKind: DWORD; AFound: LPARAM): Integer; stdcall;
begin
  PBoolean(AFound)^ := True;
  Result := 0;
end;

function HasFont(AContext: HDC; const AName: string): Boolean;
begin
  Result := False;
  if (AName = '') or (Length(AName) >= LF_FACESIZE) then
    Exit;
  var Wanted := Default(LOGFONTW);
  Wanted.lfCharSet := DEFAULT_CHARSET;
  Move(PChar(AName)^, Wanted.lfFaceName, Length(AName) * SizeOf(Char));
  EnumFontFamiliesExW(AContext, @Wanted, @NoteFont, LPARAM(@Result), 0);
end;

function MeasureDigitWidth(const AFont: TXlsxFont): Integer;
const
  { Office 가 제 안에 두고 쓰는 새 기본 글꼴이라 윈도우에는 대개 없다. 숫자는 2048 분의 1094 이다 }
  AptosDigit = 1094;
begin
  Result := 0;
  var Context := CreateCompatibleDC(0);
  if Context = 0 then
    Exit;
  try
    { Aptos Narrow 는 숫자 너비가 Calibri 와 같다 }
    var Name := if SameText(AFont.Name, 'Aptos Narrow') then 'Calibri' else AFont.Name;
    var IsThere := HasFont(Context, Name);
    var PixelSize := Floor(AFont.Size * 96 / 72 + 0.5);
    if not IsThere and SameText(Name, 'Aptos') then
      Exit(Round(AptosDigit * PixelSize / 2048));

    { 있는 글꼴은 이름으로만 고른다. 파일에 문자 집합이 없으면 0(ANSI)이라, 그대로 넘기면 한글만 든 글꼴이 다른 것으로 바뀐다.
      없는 글꼴은 엑셀처럼 파일의 문자 집합과 계열로 대신할 것을 찾는다 }
    var CharSet := if IsThere then DEFAULT_CHARSET else AFont.CharSet and $FF;
    var Font := CreateFont(-PixelSize, 0, 0, 0, if AFont.Bold then FW_BOLD else FW_NORMAL, Ord(AFont.Italic), 0, 0,
      CharSet, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, DEFAULT_QUALITY, (AFont.Family and $F) shl 4, PChar(Name));
    if Font = 0 then
      Exit;
    var Before := SelectObject(Context, Font);
    try
      { 규격에는 가장 넓은 숫자라 적혔지만 엑셀은 열 숫자의 평균을 올린 값을 쓴다. 숫자 너비가 저마다 다른
        Georgia, Constantia, Candara, Impact 에서 갈린다 }
      var Total := 0;
      for var Digit := '0' to '9' do
      begin
        var Extent: TSize;
        if not GetTextExtentPoint32(Context, PChar(string(Digit)), 1, Extent) then
          Exit;
        Inc(Total, Extent.cx);
      end;
      Result := (Total + 9) div 10;
    finally
      SelectObject(Context, Before);
      DeleteObject(Font);
    end;
  finally
    DeleteDC(Context);
  end;
end;

function XlsxRowPixels(const AFont: TXlsxFont): Integer;
const
  { the fonts Office keeps to itself: the part below the base line, of their size }
  AptosDescent = 0.275;
begin
  Result := 0;
  var Context := CreateCompatibleDC(0);
  if Context = 0 then
    Exit;
  try
    var PixelSize := Floor(AFont.Size * 96 / 72 + 0.5);
    if not HasFont(Context, AFont.Name) then
    begin
      if SameText(AFont.Name, 'Aptos') or SameText(AFont.Name, 'Aptos Narrow') then
        Result := PixelSize + Round(PixelSize * AptosDescent) + 1;
      Exit;
    end;

    var Font := CreateFont(-PixelSize, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
      DEFAULT_QUALITY, 0, PChar(AFont.Name));
    if Font = 0 then
      Exit;
    var Before := SelectObject(Context, Font);
    try
      { found by measuring 28 fonts in nine sizes in Excel 16: the size and the part below the base line; what rises
        above the size counts twice, as if the row were kept even around the text }
      var Metrics: TEXTMETRICW;
      if GetTextMetricsW(Context, @Metrics) then
        Result := PixelSize + Metrics.tmDescent + 1 +
          2 * Max(Max(0, Metrics.tmAscent - PixelSize), Ord(Metrics.tmExternalLeading > 2));
    finally
      SelectObject(Context, Before);
      DeleteObject(Font);
    end;
  finally
    DeleteDC(Context);
  end;
end;

function XlsxDigitWidth(const AFont: TXlsxFont): Integer;
begin
  { 이어 붙인 글자라 다른 패키지의 상수를 쥐지 않는다 }
  var Key := AFont.Name + '|' + IntToStr(Round(AFont.Size * 100)) + '|' +
    IntToStr(Ord(AFont.Bold) + Ord(AFont.Italic) * 2 + (AFont.Family and $F) shl 2 + (AFont.CharSet and $FF) shl 8);
  AcquireSRWLockExclusive(MeasuredLock);
  try
    for var Known in MeasuredFonts do
      if Known.Key = Key then
        Exit(Known.DigitWidth);
    Result := MeasureDigitWidth(AFont);
    if Result <= 0 then
      Exit(EstimatedDigitWidth(AFont));
    var Measured: TMeasuredFont;
    Measured.Key := Key;
    Measured.DigitWidth := Result;
    MeasuredFonts := MeasuredFonts + [Measured];
  finally
    ReleaseSRWLockExclusive(MeasuredLock);
  end;
end;

function XlsxWidthToPixels(AWidth: Double; ADigitWidth: Integer): Integer;
begin
  Result := Trunc((256 * AWidth + 128 div ADigitWidth) / 256 * ADigitWidth);
end;

function XlsxPixelsToWidth(APixels, ADigitWidth: Integer): Double;
begin
  Result := (APixels * 256 div ADigitWidth) / 256;
end;

function XlsxDefaultColumnPixels(ADigitWidth, ACharacters: Integer): Integer;
begin
  { 양쪽 여백은 숫자 너비의 4 분의 1 씩에 칸 줄 하나 — 숫자가 5~8 픽셀이면 규격이 말하는 5 가 된다 }
  var Padding := (ADigitWidth + 3) div 4 * 2 + 1;
  Result := (ACharacters * ADigitWidth + Padding + 7) div 8 * 8;
end;

end.
