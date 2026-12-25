unit Vcl.Ribbon.Theme;

{ 리본의 색 — 리본과 백스테이지가 칠하는 모든 색을 'ribbon.*' 토큰으로 묶은 곳이다.

  테마 파일(JSON)이나 SetThemeColor 가 'ribbon.*' 키를 정하면 그 색을 쓴다. 정하지 않았으면
  이 유닛의 표가 정한 밝은/어두운 테마 기본색을, 그것도 없으면 공용 토큰('bg', 'accent' 등)을 따른다.
  그래서 테마를 만드는 쪽은 아무것도 하지 않아도 리본이 테마를 따라가고, 리본만 다르게 칠하고 싶을 때
  이 키들을 덮어쓰면 된다.

  주의: 공용 토큰 표(Vcl.Themes)에 넣지 않고 따로 둔 까닭 — 리본을 쓰지 않는 프로그램의 토큰 목록을
  늘리지 않고, 리본의 색 이름과 기본값을 리본과 함께 고칠 수 있게 하려는 것이다. }

interface

uses
  {$REGION 'System'}
  System.UITypes;
  {$ENDREGION}

type
  /// <summary>리본이 칠하는 색의 종류. 각각이 'ribbon.*' 토큰 하나다.</summary>
  TRibbonColor = (
    /// <summary>탭 줄과 본문 판 둘레의 바탕.</summary>
    rcBackground,
    /// <summary>그룹이 놓이는 둥근 판.</summary>
    rcCard,
    /// <summary>판의 테두리.</summary>
    rcCardBorder,
    /// <summary>펼친 판(접힌 그룹·갤러리)의 테두리.</summary>
    rcPanelBorder,
    /// <summary>그룹과 항목 사이의 구분선, 갤러리 칸의 테두리.</summary>
    rcSeparator,
    /// <summary>탭 글자.</summary>
    rcTabText,
    /// <summary>활성 탭과 마우스가 올라간 탭의 글자.</summary>
    rcTabActiveText,
    /// <summary>마우스가 올라간 탭의 바탕.</summary>
    rcTabHover,
    /// <summary>활성 탭의 밑줄, 색을 정하지 않은 컨텍스트 탭의 색.</summary>
    rcTabActiveLine,
    /// <summary>키보드 포커스 표시.</summary>
    rcFocus,
    /// <summary>항목의 글자와 그림.</summary>
    rcItemText,
    /// <summary>쓸 수 없는 항목의 글자와 그림.</summary>
    rcItemDisabledText,
    /// <summary>마우스가 올라간 항목, 켜진 토글의 바탕.</summary>
    rcItemHover,
    /// <summary>눌린 항목의 바탕과 강조 테두리.</summary>
    rcItemAccent,
    /// <summary>작은 화살표·대화상자 런처·접는 꺾쇠 같은 보조 그림.</summary>
    rcGlyph,
    /// <summary>그룹 이름.</summary>
    rcGroupCaption,
    /// <summary>갤러리 틀과 펼친 갤러리 판의 바탕.</summary>
    rcGallery,
    /// <summary>갤러리 칸의 바탕.</summary>
    rcGalleryCell,
    /// <summary>키팁 배지의 바탕.</summary>
    rcKeyTip,
    /// <summary>키팁 배지의 테두리.</summary>
    rcKeyTipBorder,
    /// <summary>키팁 배지의 글자.</summary>
    rcKeyTipText,
    /// <summary>백스테이지의 내용 쪽 바탕.</summary>
    rcBackstage,
    /// <summary>백스테이지 왼쪽 메뉴 열의 바탕.</summary>
    rcBackstageMenu,
    /// <summary>백스테이지의 구분선.</summary>
    rcBackstageSeparator,
    /// <summary>백스테이지의 글자와 그림.</summary>
    rcBackstageText,
    /// <summary>백스테이지에서 고른 항목의 표시.</summary>
    rcBackstageSelection
  );

/// <summary>지금 테마에서 리본의 그 색.</summary>
function RibbonColor(AColor: TRibbonColor): TColor;

/// <summary>그 색의 토큰 이름('ribbon.card.bg' 같은 것) — 테마 파일과 SetThemeColor 에 쓰는 키다.</summary>
function RibbonColorKey(AColor: TRibbonColor): string;

/// <summary>리본의 토큰 이름 전부.</summary>
function RibbonColorKeys: TArray<string>;

implementation

uses
  {$REGION 'Vcl'}
  Vcl.Themes;
  {$ENDREGION}

type
  TRibbonColorEntry = record
    Key: string;
    { 따르는 공용 토큰 }
    Fallback: string;
    { 테마별 기본색(#RRGGBB). 비어 있으면 Fallback 을 따른다. }
    Dark: string;
    Light: string;
  end;

const
  { 주의: 어두운 테마에서 판은 둘레보다 <b>밝다</b>(Word 가 그렇다). 공용 토큰만으로는 'bg' 가 'bg.secondary' 보다
    어두워 반대로 나오므로 어두운 쪽만 기본색을 따로 둔다. 밝은 테마는 공용 토큰 그대로가 Word 와 같다. }
  CRibbonColors: array[TRibbonColor] of TRibbonColorEntry = (
    (Key: 'ribbon.bg';               Fallback: 'bg.secondary';   Dark: '#1F1F1F'; Light: ''),
    (Key: 'ribbon.card.bg';          Fallback: 'bg';             Dark: '#2B2B2B'; Light: ''),
    (Key: 'ribbon.card.border';      Fallback: 'border.subtle';  Dark: '#3A3A3A'; Light: ''),
    (Key: 'ribbon.panel.border';     Fallback: 'border';         Dark: '';        Light: ''),
    (Key: 'ribbon.separator';        Fallback: 'border.subtle';  Dark: '#404040'; Light: ''),
    (Key: 'ribbon.tab.fg';           Fallback: 'text.secondary'; Dark: '';        Light: ''),
    (Key: 'ribbon.tab.active.fg';    Fallback: 'text';           Dark: '';        Light: ''),
    (Key: 'ribbon.tab.hover.bg';     Fallback: 'accent.subtle';  Dark: '#333333'; Light: ''),
    (Key: 'ribbon.tab.active.line';  Fallback: 'accent';         Dark: '';        Light: ''),
    (Key: 'ribbon.focus';            Fallback: 'accent';         Dark: '';        Light: ''),
    (Key: 'ribbon.item.fg';          Fallback: 'text';           Dark: '';        Light: ''),
    (Key: 'ribbon.item.disabled.fg'; Fallback: 'text.disabled';  Dark: '';        Light: ''),
    (Key: 'ribbon.item.hover.bg';    Fallback: 'accent.subtle';  Dark: '#3D3D3D'; Light: ''),
    (Key: 'ribbon.item.accent';      Fallback: 'accent';         Dark: '';        Light: ''),
    (Key: 'ribbon.glyph';            Fallback: 'text.secondary'; Dark: '';        Light: ''),
    (Key: 'ribbon.group.caption.fg'; Fallback: 'text.secondary'; Dark: '';        Light: ''),
    (Key: 'ribbon.gallery.bg';       Fallback: 'control.bg';     Dark: '';        Light: ''),
    (Key: 'ribbon.gallery.cell.bg';  Fallback: 'bg';             Dark: '';        Light: ''),
    (Key: 'ribbon.keytip.bg';        Fallback: 'tooltip.bg';     Dark: '';        Light: ''),
    (Key: 'ribbon.keytip.border';    Fallback: 'tooltip.border'; Dark: '';        Light: ''),
    (Key: 'ribbon.keytip.fg';        Fallback: 'tooltip.fg';     Dark: '';        Light: ''),
    (Key: 'ribbon.backstage.bg';        Fallback: 'bg';            Dark: ''; Light: ''),
    (Key: 'ribbon.backstage.menu.bg';   Fallback: 'bg.secondary';  Dark: ''; Light: ''),
    (Key: 'ribbon.backstage.separator'; Fallback: 'border.subtle'; Dark: ''; Light: ''),
    (Key: 'ribbon.backstage.fg';        Fallback: 'text';          Dark: ''; Light: ''),
    (Key: 'ribbon.backstage.selection'; Fallback: 'accent';        Dark: ''; Light: '')
  );

  { '테마가 정하지 않았다'를 알아보는 값 — 실제 색으로는 나오지 않는다 }
  CNotDefined = TColor($7FFFFFFF);

function RibbonColor(AColor: TRibbonColor): TColor;
begin
  var LEntry := CRibbonColors[AColor];

  { 1) 테마가 리본 토큰을 직접 정했으면 그것 }
  Result := ThemeColorOr(LEntry.Key, CNotDefined);

  if Result <> CNotDefined then
  begin
    Exit;
  end;

  { 2) 키팁은 리본 밖에도 선다(제목 표시줄에 올린 빠른 실행 단추의 배지) — 테마가 공용 'keytip.*' 을 정했으면
       둘이 같은 색이 되게 그것을 따른다 }
  var LShared := '';

  case AColor of
    rcKeyTip:       LShared := 'keytip.bg';
    rcKeyTipBorder: LShared := 'keytip.border';
    rcKeyTipText:   LShared := 'keytip.fg';
  end;

  if LShared <> '' then
  begin
    Result := ThemeColorOr(LShared, CNotDefined);

    if Result <> CNotDefined then
    begin
      Exit;
    end;
  end;

  { 3) 이 유닛이 정한 테마별 기본색 }
  var LHex := LEntry.Light;

  if IsDarkTheme then
  begin
    LHex := LEntry.Dark;
  end;

  if LHex <> '' then
  begin
    Exit(WebHexToTColor(LHex));
  end;

  { 4) 공용 토큰 }
  Result := Theme(LEntry.Fallback);
end;

function RibbonColorKey(AColor: TRibbonColor): string;
begin
  Result := CRibbonColors[AColor].Key;
end;

function RibbonColorKeys: TArray<string>;
begin
  SetLength(Result, Length(CRibbonColors));

  for var LColor := Low(TRibbonColor) to High(TRibbonColor) do
  begin
    Result[Ord(LColor)] := CRibbonColors[LColor].Key;
  end;
end;

end.
