unit Vcl.Ribbon.Theme;

{ Ribbon colors: the place where all colors painted by the ribbon and backstage are grouped as 'ribbon.*' tokens.

  If the theme file (JSON) or SetThemeColor sets a 'ribbon.*' key, that color is used. Otherwise the default color
  of the light/dark theme set by the table in this unit, and failing that the common token ('bg', 'accent' etc.).
  So a theme author need do nothing for the ribbon to follow the theme, and overrides these keys only to paint the
  ribbon differently.

  Warning: why it is kept apart from the common token table (Vcl.Themes): so as not to enlarge the token list of
  programs that do not use the ribbon, and to let the ribbon's color names and defaults be edited with it. }

interface

uses
  {$REGION 'System'}
  System.UITypes;
  {$ENDREGION}

type
  /// <summary>Kinds of colors the ribbon paints. Each is one 'ribbon.*' token.</summary>
  TRibbonColor = (
    /// <summary>Background around the tab row and the body panel.</summary>
    rcBackground,
    /// <summary>The rounded panel holding a group.</summary>
    rcCard,
    /// <summary>Border of the panel.</summary>
    rcCardBorder,
    /// <summary>Border of an expanded panel (collapsed group, gallery).</summary>
    rcPanelBorder,
    /// <summary>Separator between groups and items, border of gallery cells.</summary>
    rcSeparator,
    /// <summary>Tab text.</summary>
    rcTabText,
    /// <summary>Text of the active tab and the hovered tab.</summary>
    rcTabActiveText,
    /// <summary>Background of the hovered tab.</summary>
    rcTabHover,
    /// <summary>Underline of the active tab, and color of a contextual tab with no color set.</summary>
    rcTabActiveLine,
    /// <summary>Keyboard focus indicator.</summary>
    rcFocus,
    /// <summary>Text and icons of items.</summary>
    rcItemText,
    /// <summary>Text and icons of disabled items.</summary>
    rcItemDisabledText,
    /// <summary>Background of a hovered item and of an on toggle.</summary>
    rcItemHover,
    /// <summary>Background and accent border of a pressed item.</summary>
    rcItemAccent,
    /// <summary>Auxiliary graphics such as small arrows, dialog launchers and collapse chevrons.</summary>
    rcGlyph,
    /// <summary>Group names.</summary>
    rcGroupCaption,
    /// <summary>Background of the gallery frame and the expanded gallery panel.</summary>
    rcGallery,
    /// <summary>Background of gallery cells.</summary>
    rcGalleryCell,
    /// <summary>Background of the KeyTip badge.</summary>
    rcKeyTip,
    /// <summary>Border of the KeyTip badge.</summary>
    rcKeyTipBorder,
    /// <summary>Text of the KeyTip badge.</summary>
    rcKeyTipText,
    /// <summary>Background of the backstage content side.</summary>
    rcBackstage,
    /// <summary>Background of the backstage left menu column.</summary>
    rcBackstageMenu,
    /// <summary>Backstage separator lines.</summary>
    rcBackstageSeparator,
    /// <summary>Backstage text and icons.</summary>
    rcBackstageText,
    /// <summary>Marker of the item selected in the backstage.</summary>
    rcBackstageSelection
  );

/// <summary>That color of the ribbon in the current theme.</summary>
function RibbonColor(AColor: TRibbonColor): TColor;

/// <summary>Token name of the color (such as 'ribbon.card.bg'): the key used in theme files and
/// SetThemeColor.</summary>
function RibbonColorKey(AColor: TRibbonColor): string;

/// <summary>All token names of the ribbon.</summary>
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
