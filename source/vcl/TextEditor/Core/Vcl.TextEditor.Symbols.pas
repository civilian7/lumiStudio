{ TextEditor.SCSymbols — 넣을 만한 문자(이모지·기호)의 사전.

  주의: <b>목록은 <c>Symbols.json</c> 에 있다.</b> 코드에 박아 두면 글자 하나를 더하거나 검색어를
  고칠 때마다 <b>패키지를 다시 빌드</b>해야 하고, 그 표를 사람이 훑어보기도 어렵다. 강조 정의
  (<c>Highlighters\*.json</c>)를 파일로 두는 것과 같은 까닭이다 — 자료는 자료 파일에 둔다.

  주의: <b>이 유닛은 화면을 모른다.</b> 목록과 찾기만 준다 — 고르는 창(TextEditor.SCSymbolDialog)도,
  자동 완성도, 앱의 메뉴도 모두 여기서 같은 목록을 읽는다. 목록을 두 벌로 두면 「창에는 있는데
  자동 완성에는 없는」 문자가 반드시 생긴다.

  주의: <b>파일을 못 찾아도 죽지 않는다.</b> 목록이 비면 창이 빈 채로 뜰 뿐이고 편집은 그대로 된다.
  다만 <see cref="SCSymbolDataFile"/> 로 어디를 봤는지 물어볼 수 있게 해 두었다 — 「왜 비었나」를
  코드를 뒤지지 않고 알 수 있어야 한다.

  주의: <b>최근 쓴 것을 스스로 저장하지 않는다.</b> 컴포넌트가 특정 앱의 설정 저장소를 알면 그 앱
  바깥에서는 쓸 수 없다(TextEditor.SCMarkdownSource 와 같은 원칙). 앱이 RecentText 를 읽어다
  제 설정에 넣고, 다음에 띄울 때 돌려준다. }
unit Vcl.TextEditor.Symbols;

{$I Vcl.TextEditor.Defines.inc}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  /// <summary>목록에 담긴 문자 하나.</summary>
  TSymbolItem = record
    /// <summary>실제로 문서에 넣을 글자. 대리쌍·변형 선택자·ZWJ 조합이라 <b>Length 가 1이 아닐 수 있다</b>.</summary>
    Text: string;
    /// <summary>화면에 보일 이름(짧게).</summary>
    Name: string;
    /// <summary>찾을 때 쓰는 낱말들(공백으로 나뉜 소문자). 이름에 없는 말을 여기에 담는다.</summary>
    Keys: string;
    /// <summary>갈래 번호 — <see cref="SCSymbolGroupNames"/> 의 자리.</summary>
    Group: Integer;
  end;

  TSymbolItems = TArray<TSymbolItem>;

  /// <summary>이어진 코드포인트 구간(양끝 포함).</summary>
  TCodeRange = record
    First: Integer;
    Last: Integer;
  end;

  TCodeRanges = TArray<TCodeRange>;

/// <summary>사전 파일의 경로. 비우면 다음에 읽을 때 <b>기본 자리에서 다시 찾는다</b>.</summary>
/// <remarks>
///   기본은 ①<c>&lt;exe&gt;\Symbols\Symbols.json</c> ②<c>&lt;exe&gt;\Symbols.json</c> 순으로 찾는다.
///   주의: 읽기로 물으면 <b>실제로 읽은(또는 찾다 실패한) 경로</b>가 나온다 — 목록이 비었을 때
///   어디를 봤는지 알 수 있어야 한다.
/// </remarks>
function  SCSymbolDataFile: string;

procedure SCSymbolSetDataFile(const AValue: string);

/// <summary>갈래 이름들. 순서가 곧 갈래 번호다.</summary>
function SCSymbolGroupNames: TArray<string>;

/// <summary>담긴 문자 전부(갈래 순서대로).</summary>
function SCSymbolAll: TSymbolItems;

/// <summary>검색어와 갈래로 걸러낸 것.</summary>
/// <param name="AFilter">공백으로 나눈 낱말 <b>전부</b>가 이름·검색어·글자 어딘가에 있어야 걸린다.
///   순서는 보지 않으므로 「빨강 하트」와 「하트 빨강」이 같다. 비우면 거르지 않는다.</param>
/// <param name="AGroup">갈래 번호. 음수면 모든 갈래.</param>
function SCSymbolMatch(const AFilter: string; AGroup: Integer = -1): TSymbolItems;

/// <summary>글자로 목록에서 찾는다.</summary>
/// <returns>목록에 없으면 False(그때 <paramref name="AItem"/> 은 비어 있다).</returns>
function SCSymbolFind(const AText: string; out AItem: TSymbolItem): Boolean;

const
  /// <summary>이모지를 그릴 때 쓰는 글꼴. 윈도우에 늘 있는 것이라 없을 걱정은 하지 않는다.</summary>
  SC_EMOJI_FONT = 'Segoe UI Emoji';

/// <summary>이 글자를 <b>이모지 글꼴로 직접</b> 그려야 하는가.</summary>
/// <remarks>
///   주의: <b>대체 글꼴에 맡기면 깨지는 경우가 있다.</b> 키캡(<c>1️⃣</c> = <c>1</c> + FE0F + <b>U+20E3</b>)
///   이 대표다 — 바탕 숫자 <c>1</c> 은 코드 글꼴에 <b>있으므로</b> 대체가 일어나지 않고, 둘러싸는
///   키캡 부호(U+20E3)만 다른 글꼴로 가서 <b>「숫자 + 네모」</b>로 갈라진다(사용자 신고 2026-09-10).
///   한 벌로 그리려면 <b>덩이 전체</b>를 이모지 글꼴에 줘야 한다.
///   <para>주의: 변형 선택자(FE0F)도 같은 이유다: <c>⚠</c> 는 코드 글꼴에 있어 대체가 안 일어나고,
///   그림으로 그리라는 표시만 무시된다.</para>
/// </remarks>
function SCSymbolNeedsEmojiFont(const AText: string): Boolean;

/// <summary>모노스페이스 격자에서 <b>두 칸</b>을 차지하는 코드포인트 구간들.</summary>
/// <remarks>
///   주의: 한글·한자 같은 전각과 이모지가 함께 들어 있다. <c>Vcl.TextEditor.Utils.IsWideChar</c> 가
///   이것으로 조회표를 짓는다 — 폭 계산이 한 곳에서 나와야 그리기·캐럿·히트테스트가 어긋나지 않는다.
/// </remarks>
function SCSymbolWideRanges: TCodeRanges;

/// <summary>이 글자를 방금 썼다고 알린다 — 최근 목록의 맨 앞으로 온다.</summary>
/// <remarks>목록에 없는 글자는 무시한다.</remarks>
procedure SCSymbolTouch(const AText: string);

/// <summary>최근 쓴 순서대로(가장 최근이 앞).</summary>
function SCSymbolRecent: TSymbolItems;

/// <summary>최근 목록을 <b>한 문자열로</b> 꺼내고 되돌린다 — 앱이 제 설정에 저장하는 통로.</summary>
/// <remarks>모양은 정하지 않은 것으로 다룬다. 사람이 읽거나 손으로 고칠 것이 아니다.</remarks>
function SCSymbolRecentText: string;

procedure SCSymbolSetRecentText(const AValue: string);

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

{ 사전 파일을 찾는다 — 강조 정의(SCFindHighlighterFile)와 같은 차례를 따른다. }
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

function SCSymbolDataFile: string;
begin
  EnsureData;

  Result := GFile;
end;

procedure SCSymbolSetDataFile(const AValue: string);
begin
  GFile := AValue;
  GReady := False;
end;

function SCSymbolGroupNames: TArray<string>;
begin
  EnsureData;

  Result := GGroups;
end;

function SCSymbolAll: TSymbolItems;
begin
  EnsureData;

  Result := GItems;
end;

function SCSymbolWideRanges: TCodeRanges;
begin
  EnsureData;

  Result := GWide;
end;

function SCSymbolNeedsEmojiFont(const AText: string): Boolean;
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

function SCSymbolMatch(const AFilter: string; AGroup: Integer = -1): TSymbolItems;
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

function SCSymbolFind(const AText: string; out AItem: TSymbolItem): Boolean;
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

procedure SCSymbolTouch(const AText: string);
begin
  EnsureData;

  var LItem := Default(TSymbolItem);

  if not SCSymbolFind(AText, LItem) then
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

function SCSymbolRecent: TSymbolItems;
begin
  EnsureData;

  Result := nil;

  for var LText in GRecent do
  begin
    var LItem := Default(TSymbolItem);

    { 사전에서 빠진 글자는 내지 않는다 — 옛 설정에 남아 있을 수 있다. }
    if SCSymbolFind(LText, LItem) then
    begin
      Result := Result + [LItem];
    end;
  end;
end;

function SCSymbolRecentText: string;
begin
  Result := string.Join(RECENT_SEP, GRecent);
end;

procedure SCSymbolSetRecentText(const AValue: string);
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
