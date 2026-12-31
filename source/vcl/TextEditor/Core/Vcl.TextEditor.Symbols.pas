{ TextEditor.SCSymbols: dictionary of characters worth inserting (emoji, symbols).

  Warning: the list is in <c>Symbols.json</c>. Hard-coding it would mean rebuilding the package each
  time a character is added or a search word fixed, and the table would be hard for a person to look over. The
  reason is the same as for keeping the highlight definitions (<c>Highlighters\*.json</c>) in files: data goes in
  data files.

  Warning: this unit knows no screen. It gives only the list and the search: the picking window
  (TextEditor.SCSymbolDialog), auto completion and the app's menus all read the same list from here. With two
  copies of the list there are bound to be characters that are "in the window but not in completion".

  Warning: it does not die if the file is not found. With an empty list the window just opens empty and
  editing works as before. But <see cref="SymbolDataFile"/> can be asked where it looked: one must be able to know
  "why is it empty" without digging through the code.

  Warning: it does not save the recently used ones itself. A component that knew a particular app's settings
  store could not be used outside that app (the same principle as TextEditor.SCMarkdownSource). The app reads
  RecentText, puts it into its own settings and gives it back on the next launch. }
unit Vcl.TextEditor.Symbols;

{$I Vcl.TextEditor.Defines.inc}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  /// <summary>One character in the list.</summary>
  TSymbolItem = record
    /// <summary>The characters actually inserted into the document. Surrogate pairs, variation selectors and ZWJ
///   combinations mean Length may not be 1.</summary>
    Text: string;
    /// <summary>Name shown on screen (short).</summary>
    Name: string;
    /// <summary>Words used when searching (lowercase, separated by spaces). Put words not in the name here.</summary>
    Keys: string;
    /// <summary>Category number: the position in <see cref="SymbolGroupNames"/>.</summary>
    Group: Integer;
  end;

  TSymbolItems = TArray<TSymbolItem>;

  /// <summary>A contiguous code point range (both ends included).</summary>
  TCodeRange = record
    First: Integer;
    Last: Integer;
  end;

  TCodeRanges = TArray<TCodeRange>;

/// <summary>Path of the dictionary file. If empty, the next read searches the default places again.</summary>
/// <remarks>
///   By default it looks in the order (1) <c>&lt;exe&gt;\Symbols\Symbols.json</c>, (2)
///   <c>&lt;exe&gt;\Symbols.json</c>.
///   Warning: reading it gives the path actually read (or looked for and failed): when the list is empty
///   one must be able to know where it looked.
/// </remarks>
function  SymbolDataFile: string;

procedure SymbolSetDataFile(const AValue: string);

/// <summary>Category names. The order is the category number.</summary>
function SymbolGroupNames: TArray<string>;

/// <summary>All characters held (in category order).</summary>
function SymbolAll: TSymbolItems;

/// <summary>Those filtered by search text and category.</summary>
/// <param name="AFilter">All the space-separated words must be somewhere in the name, search words or
///   character to match. Order is ignored, so "빨강 하트" and "하트 빨강" are the same. If empty, no
///   filtering.</param>
/// <param name="AGroup">Category number. Negative means all categories.</param>
function SymbolMatch(const AFilter: string; AGroup: Integer = -1): TSymbolItems;

/// <summary>Looks a character up in the list.</summary>
/// <returns>False if it is not in the list (<paramref name="AItem"/> is then empty).</returns>
function SymbolFind(const AText: string; out AItem: TSymbolItem): Boolean;

const
  /// <summary>Font used to draw emoji. It is always present on Windows, so there is no worry of it missing.</summary>
  EMOJI_FONT = 'Segoe UI Emoji';

/// <summary>Whether this character must be drawn directly with the emoji font.</summary>
/// <remarks>
///   Warning: leaving it to font fallback breaks some cases. Keycaps (<c>1️⃣</c> = <c>1</c> + FE0F +
///   U+20E3) are the typical one: the base digit <c>1</c> is in the code font, so no fallback happens,
///   and only the enclosing keycap mark (U+20E3) goes to another font, splitting into "digit + box". To
///   draw them as one, the whole cluster must be given to the emoji font.
///   <para>Warning: the variation selector (FE0F) is the same: <c>⚠</c> is in the code font, so no fallback happens,
///   and only the mark saying to draw it as a picture is ignored.</para>
/// </remarks>
function SymbolNeedsEmojiFont(const AText: string): Boolean;

/// <summary>Code point ranges that take two cells in the monospace grid.</summary>
/// <remarks>
///   Warning: full-width characters such as Hangul and Han characters and emoji are all in it.
///   <c>Vcl.TextEditor.Utils.IsWideChar</c> builds its lookup table from this: width calculation must come from
///   one place so that drawing, caret and hit test do not drift.
/// </remarks>
function SymbolWideRanges: TCodeRanges;

/// <summary>Reports that this character was just used: it comes to the front of the recent list.</summary>
/// <remarks>A character not in the list is ignored.</remarks>
procedure SymbolTouch(const AText: string);

/// <summary>In recently used order (most recent first).</summary>
function SymbolRecent: TSymbolItems;

/// <summary>Takes out and puts back the recent list as one string: the path by which the app saves it in its
///   own settings.</summary>
/// <remarks>Treat the format as unspecified. It is not for people to read or edit by hand.</remarks>
function SymbolRecentText: string;

procedure SymbolSetRecentText(const AValue: string);

implementation

{$REGION 'uses'}
uses
  System.StrUtils,
  System.IOUtils,
  System.Json,          { 프로젝트 표준 JSON — RTL 판은 한글을 \uXXXX 로 부풀린다 }
  System.JsonHelpers;   { TJsonHelper — TryParseObj·PathArr·SafeStr 은 여기 있다(System.Json 이 아니다) }
{$ENDREGION}

const
  /// <summary>최근 목록에 남길 개수. 한 줄에 스물 안팎이 들어가니 두 줄이 차면 넉넉하다.</summary>
  RECENT_MAX = 40;

  /// <summary>최근 목록을 한 문자열로 이을 때 쓰는 구분자.
  ///   주의: 담긴 글자에 <b>절대 나오지 않는 것</b>이라야 한다 — 탭은 목록에 없고 앞으로도 넣지 않는다.</summary>
  RECENT_SEP = #9;

  DATA_NAME = 'Symbols.json';

var
  GItems: TSymbolItems;
  GGroups: TArray<string>;
  GWide: TCodeRanges;
  GReady: Boolean = False;
  GFile: string = '';

  { 최근 목록은 <b>글자만</b> 담는다. 항목 통째로 담으면 데이터를 고칠 때 옛 사본이 남는다. }
  GRecent: TArray<string>;

{ 사전 파일을 찾는다 — 강조 정의(FindHighlighterFile)와 같은 차례를 따른다. }
function LocateDataFile: string;

  function Probe(const APath: string): string;
  begin
    Result := '';

    if (APath <> '') and TFile.Exists(APath) then
    begin
      Result := APath;
    end;
  end;

begin
  var LExeDir := ExtractFilePath(ParamStr(0));

  Result := Probe(TPath.Combine(TPath.Combine(LExeDir, 'Symbols'), DATA_NAME));

  if Result = '' then
  begin
    Result := Probe(TPath.Combine(LExeDir, DATA_NAME));
  end;

  { 소스 트리에서 곧바로 돌릴 때의 자리 — 배포 전 시험에서만 쓰인다. }
  if Result = '' then
  begin
    Result := Probe(TPath.Combine(LExeDir, '..\..\Symbols\' + DATA_NAME));
  end;

  if Result = '' then
  begin
    { 못 찾았어도 <b>어디를 봤는지</b>는 남긴다 — 빈 목록의 까닭을 물을 수 있어야 한다. }
    Result := TPath.Combine(TPath.Combine(LExeDir, 'Symbols'), DATA_NAME);
  end;
end;

{ '2E80-303E' 나 '2705' 를 구간으로 읽는다. 읽을 수 없는 줄은 조용히 버린다 — 자료 파일은
  손으로 고치는 것이라 오타가 하나 있다고 전체가 무너지면 안 된다. }
function ParseRange(const AText: string; out ARange: TCodeRange): Boolean;
begin
  ARange := Default(TCodeRange);

  var LText := AText.Trim;

  if LText = '' then
  begin
    Exit(False);
  end;

  var LParts := LText.Split(['-']);

  if not TryStrToInt('$' + LParts[0].Trim, ARange.First) then
  begin
    Exit(False);
  end;

  ARange.Last := ARange.First;

  if Length(LParts) > 1 then
  begin
    if not TryStrToInt('$' + LParts[1].Trim, ARange.Last) then
    begin
      Exit(False);
    end;
  end;

  Result := ARange.Last >= ARange.First;
end;

procedure LoadData;
begin
  GItems := nil;
  GGroups := nil;
  GWide := nil;

  if GFile = '' then
  begin
    GFile := LocateDataFile;
  end;

  if not TFile.Exists(GFile) then
  begin
    Exit;
  end;

  { 주의: <c>TryParseObj</c> 는 실패하면 <b>nil</b> 을 준다 — 바깥에서 온 파일이라 실패가 정상 경로다
    (손으로 고치다 쉼표 하나를 빠뜨릴 수 있다). 예외를 위로 올리면 창을 여는 순간 오류 창이 뜬다. }
  var LRoot := TJsonHelper.TryParseObj(TFile.ReadAllText(GFile, TEncoding.UTF8));

  if LRoot = nil then
  begin
    Exit;
  end;

  try
    var LWide := LRoot.PathArr('wideRanges');

    if LWide <> nil then
    begin
      for var I := 0 to LWide.Count - 1 do
      begin
        var LRange := Default(TCodeRange);

        if ParseRange(LWide.S[I], LRange) then
        begin
          GWide := GWide + [LRange];
        end;
      end;
    end;

    var LGroups := LRoot.PathArr('groups');

    if LGroups = nil then
    begin
      Exit;
    end;

    for var G := 0 to LGroups.Count - 1 do
    begin
      var LGroup := LGroups.O[G];

      if LGroup = nil then
      begin
        Continue;
      end;

      GGroups := GGroups + [LGroup.Str('name', '')];

      var LList := LGroup.PathArr('items');

      if LList = nil then
      begin
        Continue;
      end;

      for var I := 0 to LList.Count - 1 do
      begin
        var LObj := LList.O[I];

        if LObj = nil then
        begin
          Continue;
        end;

        var LItem := Default(TSymbolItem);

        LItem.Text := LObj.Str('text', '');
        LItem.Name := LObj.Str('name', '');
        LItem.Keys := LObj.Str('keys', '').ToLowerInvariant;
        LItem.Group := High(GGroups);

        { 글자가 없는 줄은 넣을 것이 없다. }
        if LItem.Text <> '' then
        begin
          GItems := GItems + [LItem];
        end;
      end;
    end;
  finally
    LRoot.Free;
  end;
end;

procedure EnsureData;
begin
  if GReady then
  begin
    Exit;
  end;

  GReady := True;

  try
    LoadData;
  except
    { 사전을 못 읽는 것이 편집을 막을 이유는 없다 — 빈 목록으로 간다. }
    on E: Exception do
    begin
      GItems := nil;
      GGroups := nil;
    end;
  end;
end;

function SymbolDataFile: string;
begin
  EnsureData;

  Result := GFile;
end;

procedure SymbolSetDataFile(const AValue: string);
begin
  GFile := AValue;
  GReady := False;
end;

function SymbolGroupNames: TArray<string>;
begin
  EnsureData;

  Result := GGroups;
end;

function SymbolAll: TSymbolItems;
begin
  EnsureData;

  Result := GItems;
end;

function SymbolWideRanges: TCodeRanges;
begin
  EnsureData;

  Result := GWide;
end;

function SymbolNeedsEmojiFont(const AText: string): Boolean;
begin
  Result := False;

  for var LI := 1 to Length(AText) do
  begin
    var LCode := Ord(AText[LI]);

    { 변형 선택자(그림으로 그려라) · 키캡 부호 · 살색 조절자 앞머리 · ZWJ 조합 }
    if (LCode = $FE0F) or (LCode = $20E3) or (LCode = $200D) then
    begin
      Exit(True);
    end;

    { 보충면 앞머리(대리쌍) — 이모지가 모여 있는 면이다. 여기에 오는 글자는 코드 글꼴에
      없으므로 대체가 제대로 일어나지만, 이모지 글꼴로 바로 주는 편이 확실하고 빠르다. }
    if (LCode >= $D800) and (LCode <= $DBFF) then
    begin
      Exit(True);
    end;
  end;
end;

function SymbolMatch(const AFilter: string; AGroup: Integer = -1): TSymbolItems;
begin
  EnsureData;

  Result := nil;

  var LWords := AFilter.Trim.ToLowerInvariant.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);

  for var LItem in GItems do
  begin
    if (AGroup >= 0) and (LItem.Group <> AGroup) then
    begin
      Continue;
    end;

    { 이름·검색어·글자를 <b>한 자리에 이어</b> 놓고 본다 — 어느 칸에 적혔든 같은 낱말이면 걸려야 한다. }
    var LHay := LItem.Name.ToLowerInvariant + ' ' + LItem.Keys + ' ' + LItem.Text;
    var LOk := True;

    for var LWord in LWords do
    begin
      if not LHay.Contains(LWord) then
      begin
        LOk := False;
        Break;
      end;
    end;

    if LOk then
    begin
      Result := Result + [LItem];
    end;
  end;
end;

function SymbolFind(const AText: string; out AItem: TSymbolItem): Boolean;
begin
  EnsureData;

  AItem := Default(TSymbolItem);

  for var LItem in GItems do
  begin
    if LItem.Text = AText then
    begin
      AItem := LItem;

      Exit(True);
    end;
  end;

  Result := False;
end;

procedure SymbolTouch(const AText: string);
begin
  EnsureData;

  var LItem := Default(TSymbolItem);

  if not SymbolFind(AText, LItem) then
  begin
    Exit;
  end;

  var LNew: TArray<string> := [AText];

  for var LOld in GRecent do
  begin
    if (LOld <> AText) and (Length(LNew) < RECENT_MAX) then
    begin
      LNew := LNew + [LOld];
    end;
  end;

  GRecent := LNew;
end;

function SymbolRecent: TSymbolItems;
begin
  EnsureData;

  Result := nil;

  for var LText in GRecent do
  begin
    var LItem := Default(TSymbolItem);

    { 사전에서 빠진 글자는 내지 않는다 — 옛 설정에 남아 있을 수 있다. }
    if SymbolFind(LText, LItem) then
    begin
      Result := Result + [LItem];
    end;
  end;
end;

function SymbolRecentText: string;
begin
  Result := string.Join(RECENT_SEP, GRecent);
end;

procedure SymbolSetRecentText(const AValue: string);
begin
  GRecent := nil;

  if AValue = '' then
  begin
    Exit;
  end;

  for var LText in AValue.Split([RECENT_SEP], TStringSplitOptions.ExcludeEmpty) do
  begin
    if Length(GRecent) < RECENT_MAX then
    begin
      GRecent := GRecent + [LText];
    end;
  end;
end;

end.
