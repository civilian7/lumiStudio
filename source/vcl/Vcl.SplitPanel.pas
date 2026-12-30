/// <summary>
///   Split panel control. Splits the area between optional header and footer strips in two in the root direction, and
///   adjusts the Percent-based split position with a built-in TSplitter (thin HotZone bar).
/// </summary>
/// <remarks>
/// The header and footer are drawn directly by the parent Paint without windowed children (avoiding WS_CLIPCHILDREN
/// child clipping, the Vcl.ContentPanel pattern). The split area consists of pane0 (TPanel) | bar (TSplitter) | pane1
/// (TPanel), and when dragging the bar changes pane0's size, RootPercent is recomputed and OnSplitChanged fires.
/// Scope: root two-way split plus re-splitting each side in the opposite direction (at most 2×2 = 4 panes).
/// When subdivided, FPane0/FPane1 become region containers of a sub-splitter + 2 sub-panes rather than leaves.
/// </remarks>
unit Vcl.SplitPanel;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.PropertyTypes,
  Vcl.Container,
  Vcl.Panel,
  Vcl.Splitter,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Root split direction.</summary>
  TSplitOrientation = (
    spoHorizontal,  // left | right (vertical bar)
    spoVertical     // top / bottom (horizontal bar)
  );

  /// <summary>Conversion helper between TSplitOrientation and strings.</summary>
  TSplitOrientationHelper = record helper for TSplitOrientation
    /// <summary>Converts the enum value to a lower case identifier string ('horizontal'/'vertical').</summary>
    /// <returns>Direction string.</returns>
    function ToString: string;
    /// <summary>Parses a string into the enum value (case-insensitive). Unrecognized values are
/// spoHorizontal.</summary>
    /// <param name="AValue">String to parse ('horizontal'/'vertical').</param>
    /// <returns>Corresponding TSplitOrientation (default spoHorizontal).</returns>
    class function FromString(const AValue: string): TSplitOrientation; static;
  end;

  // forward declaration so that sub-objects can reference the owning panel
  TSplitPanel = class;

  /// <summary>Header strip group property. Values are delegated to the owning panel's F fields and private
/// setters.</summary>
  TSplitHeader = class(TProperty)
  private
    FPanel: TSplitPanel;
    function  GetCaption: string;
    function  GetCaptionKey: string;
    function  GetHeight: Integer;
    function  GetShow: Boolean;
    procedure SetCaption(const AValue: string);
    procedure SetCaptionKey(const AValue: string);
    procedure SetHeight(const AValue: Integer);
    procedure SetShow(const AValue: Boolean);
  public
    /// <summary>Creates with the owning panel.</summary>
    /// <param name="APanel">Split panel owning this header group.</param>
    constructor Create(APanel: TSplitPanel); reintroduce;
  published
    /// <summary>Whether the header strip is shown (default False).</summary>
    property Show: Boolean read GetShow write SetShow default False;
    /// <summary>Header strip height (96DPI logical px). The default is the common standard of panel title headers
/// (Vcl.Controls).</summary>
    property Height: Integer read GetHeight write SetHeight default PANEL_HEADER_HEIGHT;
    /// <summary>Header caption text. Overwritten on language change if CaptionKey is set.</summary>
    property Caption: string read GetCaption write SetCaption;
    /// <summary>Multilingual key of the header caption (SLangDef). If set, the caption is replaced by the localized
/// string.</summary>
    property CaptionKey: string read GetCaptionKey write SetCaptionKey;
  end;

  /// <summary>Footer strip group property. Values are delegated to the owning panel's F fields and private
/// setters.</summary>
  TSplitFooter = class(TProperty)
  private
    FPanel: TSplitPanel;
    function  GetCaption: string;
    function  GetCaptionKey: string;
    function  GetHeight: Integer;
    function  GetShow: Boolean;
    procedure SetCaption(const AValue: string);
    procedure SetCaptionKey(const AValue: string);
    procedure SetHeight(const AValue: Integer);
    procedure SetShow(const AValue: Boolean);
  public
    /// <summary>Creates with the owning panel.</summary>
    /// <param name="APanel">Split panel owning this footer group.</param>
    constructor Create(APanel: TSplitPanel); reintroduce;
  published
    /// <summary>Whether the footer strip is shown (default False).</summary>
    property Show: Boolean read GetShow write SetShow default False;
    /// <summary>Footer strip height (96DPI logical px, default 24).</summary>
    property Height: Integer read GetHeight write SetHeight default 24;
    /// <summary>Footer caption text. Overwritten on language change if CaptionKey is set.</summary>
    property Caption: string read GetCaption write SetCaption;
    /// <summary>Multilingual key of the footer caption (SLangDef). If set, the caption is replaced by the localized
/// string.</summary>
    property CaptionKey: string read GetCaptionKey write SetCaptionKey;
  end;

  /// <summary>
  ///   Container with optional header/footer and a root two-way split (built-in TSplitter). Supports theme,
  ///   language and UIA.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TSplitPanel = class(TCustomContainer)
  private
    { Size in the split direction of the first pane as last seen: only a change in it counts as a user drag (Pane0Resized). }
    FLastPane0Size: Integer;
    FBar: TSplitter;
    FBarHotZone: Integer;
    FFirstPercent: Integer;
    FFooter: TSplitFooter;
    FFooterCaption: string;
    FFooterCaptionKey: string;
    FFooterHeight: Integer;
    FHeader: TSplitHeader;
    FHeaderCaption: string;
    FHeaderCaptionKey: string;
    FHeaderHeight: Integer;
    FMinPaneSize: Integer;
    FOrientation: TSplitOrientation;
    FPane0: TPanel;
    FPane0a: TPanel;
    FPane0b: TPanel;
    FPane1: TPanel;
    FPane1a: TPanel;
    FPane1b: TPanel;
    FRootPercent: Integer;
    FSecondPercent: Integer;
    FShowFooter: Boolean;
    FShowHeader: Boolean;
    FSubBar0: TSplitter;
    FSubBar1: TSplitter;
    FSubdivideFirst: Boolean;
    FSubdivideSecond: Boolean;
    FSyncingLayout: Boolean;

    FOnSplitChanged: TNotifyEvent;

    /// <summary>Footer strip height (px) scaled to the current DPI. 0 if ShowFooter=False.</summary>
    function  EffectiveFooterHeight: Integer;
    /// <summary>Header strip height (px) scaled to the current DPI. 0 if ShowHeader=False.</summary>
    function  EffectiveHeaderHeight: Integer;
    /// <summary>Creates dynamically the sub-splitter + 2 sub-panes in the given side region if not there yet (Parent
/// first).</summary>
    /// <param name="ARegion">Side region container holding the sub controls (FPane0/FPane1).</param>
    /// <param name="ABar">Field receiving the created sub-splitter (created anew if nil).</param>
    /// <param name="APaneA">Field receiving the created first sub-pane (LinkedControl of the sub-bar).</param>
    /// <param name="APaneB">Field receiving the created second sub-pane (alClient).</param>
    /// <param name="AResize">OnResize handler of the first sub-pane (drag → recompute Percent).</param>
    procedure EnsureSub(ARegion: TPanel; var ABar: TSplitter; var APaneA: TPanel; var APaneB: TPanel; AResize: TNotifyEvent);
    /// <summary>Frees the side region's sub-splitter + 2 sub-panes with FreeAndNil (bar first).</summary>
    procedure FreeSub(var ABar: TSplitter; var APaneA: TPanel; var APaneB: TPanel);
    function  GetPane(AIndex: Integer): TPanel;
    function  GetPaneCount: Integer;
    /// <summary>Length (px) of the split axis (horizontal = ClientWidth, vertical = height without
/// header/footer).</summary>
    function  GetSplitAreaSize: Integer;
    /// <summary>
    ///   Common layout helper splitting one container in two by direction (AKind) and ratio (APercent). Reused by
    ///   both the root (Self) and sub (FPane0/FPane1). Sets Align/Kind/MinSize/MaxSize/size as APaneA (leading) |
    ///   ABar | APaneB (alClient).
    /// </summary>
    /// <param name="AContainer">Container to lay out (Self = root, side region = sub).</param>
    /// <param name="ABar">Splitter between the two panes.</param>
    /// <param name="APaneA">Leading pane (alLeft/alTop, sized by APercent).</param>
    /// <param name="APaneB">Remaining pane (alClient).</param>
    /// <param name="AKind">Split direction (spoHorizontal = left|right, spoVertical = top/bottom).</param>
    /// <param name="APercent">Share of the container taken by APaneA (%).</param>
    procedure LaySplit(AContainer: TWinControl; ABar: TSplitter; APaneA: TControl; APaneB: TControl; AKind: TSplitOrientation; APercent: Integer);
    /// <summary>Rearranges panes and bars according to Orientation, RootPercent, MinPaneSize and BarHotZone (sub too
/// when subdivided).</summary>
    procedure LayoutPanes;
    /// <summary>Detects a pane0 size change (bar drag), recomputes RootPercent and fires OnSplitChanged.</summary>
    procedure Pane0Resized(ASender: TObject);
    /// <summary>Detects a size change of the first side sub-pane (sub-bar drag) and recomputes FirstPercent.</summary>
    procedure Pane0aResized(ASender: TObject);
    /// <summary>Detects a size change of the second side sub-pane (sub-bar drag) and recomputes
/// SecondPercent.</summary>
    procedure Pane1aResized(ASender: TObject);
    procedure PaintFooter(AD2D: TD2DCanvas);
    procedure PaintHeader(AD2D: TD2DCanvas);
    /// <summary>Sub-pane size → recomputes the sub split ratio (APercent, 5~95) of the given side (guards
/// FSyncingLayout and destroying).</summary>
    procedure RecalcSubPercent(AContainer: TPanel; APaneA: TPanel; var APercent: Integer);
    procedure SetBarHotZone(AValue: Integer);
    procedure SetFirstPercent(AValue: Integer);
    procedure SetFooterCaption(const AValue: string);
    procedure SetFooterCaptionKey(const AValue: string);
    procedure SetFooterHeight(AValue: Integer);
    procedure SetHeaderCaption(const AValue: string);
    procedure SetHeaderCaptionKey(const AValue: string);
    procedure SetHeaderHeight(AValue: Integer);
    procedure SetMinPaneSize(AValue: Integer);
    procedure SetOrientation(AValue: TSplitOrientation);
    procedure SetRootPercent(AValue: Integer);
    procedure SetSecondPercent(AValue: Integer);
    procedure SetShowFooter(AValue: Boolean);
    procedure SetShowHeader(AValue: Boolean);
    procedure SetSubdivideFirst(AValue: Boolean);
    procedure SetSubdivideSecond(AValue: Boolean);
    /// <summary>Returns the direction opposite the root (the sub split direction).</summary>
    function  SubKind: TSplitOrientation;
    /// <summary>Reapplies captions with SLangDef where *CaptionKey is set.</summary>
    procedure UpdateCaptionsFromKeys;
  protected
    procedure AdjustClientRect(var Rect: TRect); override;
    procedure ApplyLanguage; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>Virtual dispatcher called when a bar drag changes RootPercent. Fires OnSplitChanged.</summary>
    procedure DoSplitChanged; virtual;
    /// <summary>Draws the container background and border, then puts the header/footer strips on top.</summary>
    procedure DrawContainerFrame(AD2D: TD2DCanvas); override;
    procedure CreateWnd; override;
    procedure Loaded; override;
    procedure Resize; override;
    procedure ThemeChanged; override;

    { IAccessibleControl: only the header/footer strips are exposed as child elements. The rest (role (urGroup),
      read-only etc.) uses the TCustomContainer default implementation. }
    function  UIAName: string; override;
    function  UIAElements: TUIAElements; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Indexes leaf panes 0-based, first side first then second side. A subdivided side expands into 2 leaves
    ///   (a/b). Neither split = 2, one split = 3, both split = 4.
    ///   Returns nil if the index is out of range.
    /// </summary>
    /// <param name="AIndex">Leaf pane index (0-based, less than PaneCount).</param>
    /// <returns>The leaf pane container (TPanel). Place user controls on this pane.</returns>
    property Panes[AIndex: Integer]: TPanel read GetPane;
    /// <summary>Number of leaf panes. An unsplit side counts 1, a split side 2, summed (2~4).</summary>
    property PaneCount: Integer read GetPaneCount;
  published
    /// <summary>Root split direction (default spoHorizontal). Changing it rearranges panes and bars.</summary>
    property Orientation: TSplitOrientation read FOrientation write SetOrientation default spoHorizontal;
    /// <summary>
    ///   Root split ratio (%): the share of the split area taken by the first pane. Clamped to 5~95, default 50. On
    ///   container resize this ratio, not px, is kept for proportional layout.
    /// </summary>
    property RootPercent: Integer read FRootPercent write SetRootPercent default 50;
    /// <summary>Minimum size of each pane (96DPI logical px, default 40). Applied as the bar drag limit.</summary>
    property MinPaneSize: Integer read FMinPaneSize write SetMinPaneSize default 40;
    /// <summary>
    ///   Whether the first side (FPane0) is split in two in the direction opposite the root (default False). Setting
    ///   True creates the sub-splitter + 2 sub-panes inside FPane0, False frees them (user controls inside are freed
    ///   too; expected behavior). When split, FPane0 itself is a container, not a leaf.
    /// </summary>
    property SubdivideFirst: Boolean read FSubdivideFirst write SetSubdivideFirst default False;
    /// <summary>
    ///   Whether the second side (FPane1) is split in two in the direction opposite the root (default False). The
    ///   behavior mirrors SubdivideFirst.
    /// </summary>
    property SubdivideSecond: Boolean read FSubdivideSecond write SetSubdivideSecond default False;
    /// <summary>First side sub split ratio (%): share of the first sub-pane. Clamped to 5~95, default 50.</summary>
    property FirstPercent: Integer read FFirstPercent write SetFirstPercent default 50;
    /// <summary>Second side sub split ratio (%): share of the first sub-pane of the second side. Clamped to 5~95,
/// default 50.</summary>
    property SecondPercent: Integer read FSecondPercent write SetSecondPercent default 50;
    /// <summary>HotZone of the split bar (96DPI logical px, default 8). Makes a thin visual bar with a wide hit
/// area.</summary>
    property BarHotZone: Integer read FBarHotZone write SetBarHotZone default 8;
    /// <summary>Header strip group (visibility, height, caption, multilingual key). Values are delegated to internal
/// fields and setters.</summary>
    property Header: TSplitHeader read FHeader;
    /// <summary>Footer strip group (visibility, height, caption, multilingual key). Values are delegated to internal
/// fields and setters.</summary>
    property Footer: TSplitFooter read FFooter;

    /// <summary>Occurs when a bar drag changes RootPercent.</summary>
    property OnSplitChanged: TNotifyEvent read FOnSplitChanged write FOnSplitChanged;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

{ 96DPI 기준 논리 상수 }
const
  CPadH = 12;  // 헤더/푸터 캡션 좌측 패딩(96DPI 논리)

{$REGION 'TSplitOrientationHelper'}

function TSplitOrientationHelper.ToString: string;
begin
  case Self of
    spoVertical:
      Result := 'vertical';
  else
    Result := 'horizontal';
  end;
end;

class function TSplitOrientationHelper.FromString(const AValue: string): TSplitOrientation;
begin
  if SameText(AValue, 'vertical') then
  begin
    Result := spoVertical;
  end
  else
  begin
    Result := spoHorizontal;
  end;
end;

{$ENDREGION}

{$REGION 'TSplitHeader'}

constructor TSplitHeader.Create(APanel: TSplitPanel);
begin
  inherited Create(APanel);
  FPanel := APanel;
end;

function TSplitHeader.GetCaption: string;
begin
  Result := FPanel.FHeaderCaption;
end;

function TSplitHeader.GetCaptionKey: string;
begin
  Result := FPanel.FHeaderCaptionKey;
end;

function TSplitHeader.GetHeight: Integer;
begin
  Result := FPanel.FHeaderHeight;
end;

function TSplitHeader.GetShow: Boolean;
begin
  Result := FPanel.FShowHeader;
end;

procedure TSplitHeader.SetCaption(const AValue: string);
begin
  FPanel.SetHeaderCaption(AValue);
end;

procedure TSplitHeader.SetCaptionKey(const AValue: string);
begin
  FPanel.SetHeaderCaptionKey(AValue);
end;

procedure TSplitHeader.SetHeight(const AValue: Integer);
begin
  FPanel.SetHeaderHeight(AValue);
end;

procedure TSplitHeader.SetShow(const AValue: Boolean);
begin
  FPanel.SetShowHeader(AValue);
end;

{$ENDREGION}

{$REGION 'TSplitFooter'}

constructor TSplitFooter.Create(APanel: TSplitPanel);
begin
  inherited Create(APanel);
  FPanel := APanel;
end;

function TSplitFooter.GetCaption: string;
begin
  Result := FPanel.FFooterCaption;
end;

function TSplitFooter.GetCaptionKey: string;
begin
  Result := FPanel.FFooterCaptionKey;
end;

function TSplitFooter.GetHeight: Integer;
begin
  Result := FPanel.FFooterHeight;
end;

function TSplitFooter.GetShow: Boolean;
begin
  Result := FPanel.FShowFooter;
end;

procedure TSplitFooter.SetCaption(const AValue: string);
begin
  FPanel.SetFooterCaption(AValue);
end;

procedure TSplitFooter.SetCaptionKey(const AValue: string);
begin
  FPanel.SetFooterCaptionKey(AValue);
end;

procedure TSplitFooter.SetHeight(const AValue: Integer);
begin
  FPanel.SetFooterHeight(AValue);
end;

procedure TSplitFooter.SetShow(const AValue: Boolean);
begin
  FPanel.SetShowFooter(AValue);
end;

{$ENDREGION}

{$REGION 'TSplitPanel'}

constructor TSplitPanel.Create(AOwner: TComponent);
begin
  inherited;

  { csAcceptsControls 는 TCustomContainer 가 이미 넣는다 — 여기서는 불투명 렌더만 추가 }
  ControlStyle := ControlStyle + [csOpaque];

  FOrientation := spoHorizontal;
  FRootPercent := 50;
  FMinPaneSize := 40;
  FBarHotZone := 8;
  FShowHeader := False;
  FHeaderHeight := PANEL_HEADER_HEIGHT;   // 패널 제목 헤더 공용 표준(Vcl.Controls)
  FShowFooter := False;
  FFooterHeight := 24;
  FSubdivideFirst := False;
  FSubdivideSecond := False;
  FFirstPercent := 50;
  FSecondPercent := 50;

  { 평면 헤더/푸터 프로퍼티를 OI 에서 그룹핑하는 위임 서브객체. 값은 위 F필드/사설 세터에 위임한다. }
  FHeader := TSplitHeader.Create(Self);
  FFooter := TSplitFooter.Create(Self);

  Width := 320;
  Height := 240;

  { pane0 — Parent 를 가장 먼저 지정(윈도우 핸들 확보 순서 규약) }
  FPane0 := TPanel.Create(Self);
  FPane0.Parent := Self;
  FPane0.UseThemeColor := False;   // 배경은 splitpanel.pane.bg 토큰으로 직접 스탬핑
  FPane0.Color := Theme('splitpanel.pane.bg');
  FPane0.OnResize := Pane0Resized;

  { 분할 바 — LinkedControl 은 컴파운드 내부라 sibling 자동감지 대신 명시 설정 }
  FBar := TSplitter.Create(Self);
  FBar.Parent := Self;
  FBar.Grip.Style := sgsLine;
  FBar.HotZone := FBarHotZone;
  FBar.LinkedControl := FPane0;

  { pane1 — 나머지 영역(alClient) }
  FPane1 := TPanel.Create(Self);
  FPane1.Parent := Self;
  FPane1.UseThemeColor := False;
  FPane1.Color := Theme('splitpanel.pane.bg');

  LayoutPanes;
end;

destructor TSplitPanel.Destroy;
begin
  { 위임 서브객체는 컴포넌트 Owner 가 아니므로 수동 해제한다 }
  FreeAndNil(FHeader);
  FreeAndNil(FFooter);

  inherited;
end;

procedure TSplitPanel.AdjustClientRect(var Rect: TRect);
begin
  inherited AdjustClientRect(Rect);

  { 상단 헤더 / 하단 푸터 스트립 예약 → 남은 영역만 pane/바 배치에 쓰인다 }
  Inc(Rect.Top, EffectiveHeaderHeight);
  Dec(Rect.Bottom, EffectiveFooterHeight);
end;

procedure TSplitPanel.ApplyLanguage;
begin
  inherited;

  UpdateCaptionsFromKeys;
  Invalidate;
end;

procedure TSplitPanel.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  { 논리값(MinPaneSize/BarHotZone/Header/Footer)은 그대로 두고 새 PPI 기준으로 재배치만 수행한다 }
  LayoutPanes;
  Invalidate;
end;

procedure TSplitPanel.DoSplitChanged;
begin
  if Assigned(FOnSplitChanged) then
  begin
    FOnSplitChanged(Self);
  end;
end;

function TSplitPanel.EffectiveFooterHeight: Integer;
begin
  if FShowFooter then
  begin
    Result := MulDiv(FFooterHeight, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

function TSplitPanel.EffectiveHeaderHeight: Integer;
begin
  if FShowHeader then
  begin
    Result := MulDiv(FHeaderHeight, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

procedure TSplitPanel.EnsureSub(ARegion: TPanel; var ABar: TSplitter; var APaneA: TPanel;
  var APaneB: TPanel; AResize: TNotifyEvent);
begin
  { 이미 생성돼 있으면(중복 토글) 재생성하지 않는다 }
  if Assigned(ABar) then
  begin
    Exit;
  end;

  { 첫 sub-pane — Parent 를 가장 먼저 지정(윈도우 핸들 확보 순서 규약) }
  APaneA := TPanel.Create(Self);
  APaneA.Parent := ARegion;
  APaneA.UseThemeColor := False;
  APaneA.Color := Theme('splitpanel.pane.bg');
  APaneA.OnResize := AResize;

  { sub-splitter — 컴파운드 내부라 LinkedControl 을 명시 설정, HotZone 은 루트 바와 동일 }
  ABar := TSplitter.Create(Self);
  ABar.Parent := ARegion;
  ABar.Grip.Style := sgsLine;
  ABar.HotZone := FBarHotZone;
  ABar.LinkedControl := APaneA;

  { 둘째 sub-pane — 나머지 영역(alClient) }
  APaneB := TPanel.Create(Self);
  APaneB.Parent := ARegion;
  APaneB.UseThemeColor := False;
  APaneB.Color := Theme('splitpanel.pane.bg');
end;

procedure TSplitPanel.FreeSub(var ABar: TSplitter; var APaneA: TPanel; var APaneB: TPanel);

  { 주의: 하위 판에 넣은 컨트롤을 합쳐지는 판으로 옮긴 뒤 하위 판을 푼다 — 그대로 풀면 TWinControl.Destroy 가 자식까지
    해제해, 폼 필드로 쥐고 있던 컨트롤이 사라지고 그 필드를 읽으면 AV 가 난다. }
  procedure MoveChildren(APane: TPanel);
  begin
    if (APane = nil) or (APane.Parent = nil) then
    begin
      Exit;
    end;

    while APane.ControlCount > 0 do
    begin
      APane.Controls[0].Parent := APane.Parent;
    end;
  end;

begin
  MoveChildren(APaneA);
  MoveChildren(APaneB);

  { 바를 먼저 해제해 LinkedControl(APaneA) 참조를 끊은 뒤 pane 을 해제한다 }
  FreeAndNil(ABar);
  if Assigned(APaneA) then
  begin
    APaneA.OnResize := nil;
  end;
  FreeAndNil(APaneA);
  FreeAndNil(APaneB);
end;

function TSplitPanel.GetPane(AIndex: Integer): TPanel;
begin
  Result := nil;
  if AIndex < 0 then
  begin
    Exit;
  end;

  { 첫 side leaf 개수(분할이면 2, 아니면 1) }
  var LFirstCount := 1;
  if FSubdivideFirst then
  begin
    LFirstCount := 2;
  end;

  { 첫 side 범위 }
  if AIndex < LFirstCount then
  begin
    if FSubdivideFirst then
    begin
      if AIndex = 0 then
      begin
        Result := FPane0a;
      end
      else
      begin
        Result := FPane0b;
      end;
    end
    else
    begin
      Result := FPane0;
    end;

    Exit;
  end;

  { 둘째 side 범위 }
  var LSecondIndex := AIndex - LFirstCount;
  if FSubdivideSecond then
  begin
    if LSecondIndex = 0 then
    begin
      Result := FPane1a;
    end
    else
    if LSecondIndex = 1 then
    begin
      Result := FPane1b;
    end;
  end
  else
  begin
    if LSecondIndex = 0 then
    begin
      Result := FPane1;
    end;
  end;
end;

function TSplitPanel.GetPaneCount: Integer;
begin
  Result := 0;

  if FSubdivideFirst then
  begin
    Inc(Result, 2);
  end
  else
  begin
    Inc(Result);
  end;

  if FSubdivideSecond then
  begin
    Inc(Result, 2);
  end
  else
  begin
    Inc(Result);
  end;
end;

function TSplitPanel.GetSplitAreaSize: Integer;
begin
  if FOrientation = spoHorizontal then
  begin
    Result := ClientWidth;
  end
  else
  begin
    Result := ClientHeight - EffectiveHeaderHeight - EffectiveFooterHeight;
  end;
end;

procedure TSplitPanel.LaySplit(AContainer: TWinControl; ABar: TSplitter; APaneA: TControl;
  APaneB: TControl; AKind: TSplitOrientation; APercent: Integer);
begin
  if (AContainer = nil) or (ABar = nil) or (APaneA = nil) or (APaneB = nil) then
  begin
    Exit;
  end;

  { 분할 축 길이 — 루트(Self)는 헤더/푸터를 제외한 GetSplitAreaSize, sub 는 region 컨테이너 클라이언트 크기 }
  var LArea: Integer;
  if AContainer = Self then
  begin
    LArea := GetSplitAreaSize;
  end
  else
  if AKind = spoHorizontal then
  begin
    LArea := AContainer.ClientWidth;
  end
  else
  begin
    LArea := AContainer.ClientHeight;
  end;

  var LBarThick := MulDiv(FBarHotZone, CurrentPPI, 96);
  if LBarThick < 1 then
  begin
    LBarThick := 1;
  end;

  var LMinDev := MulDiv(FMinPaneSize, CurrentPPI, 96);
  if LMinDev < 1 then
  begin
    LMinDev := 1;
  end;

  { 방향별 Align/Kind — paneA(선두) | 바 | paneB(alClient) }
  if AKind = spoHorizontal then
  begin
    APaneA.Align := alLeft;
    ABar.Kind := skVertical;
    ABar.Align := alLeft;
    ABar.Width := LBarThick;
    APaneB.Align := alClient;
  end
  else
  begin
    APaneA.Align := alTop;
    ABar.Kind := skHorizontal;
    ABar.Align := alTop;
    ABar.Height := LBarThick;
    APaneB.Align := alClient;
  end;

  { 바 드래그 한계 — paneA 는 [MinPaneSize, 영역-바-MinPaneSize] 로 제한 }
  var LMaxPaneA := LArea - LBarThick - LMinDev;
  if LMaxPaneA < LMinDev then
  begin
    LMaxPaneA := LMinDev;
  end;

  ABar.MinSize := LMinDev;
  ABar.MaxSize := LMaxPaneA;

  { APercent → paneA 물리 크기(비례 유지, MinPaneSize 클램프) }
  var LPaneASize := Round(LArea * APercent / 100);
  if LPaneASize < LMinDev then
  begin
    LPaneASize := LMinDev;
  end;

  if LPaneASize > LMaxPaneA then
  begin
    LPaneASize := LMaxPaneA;
  end;

  if AKind = spoHorizontal then
  begin
    APaneA.Width := LPaneASize;
  end
  else
  begin
    APaneA.Height := LPaneASize;
  end;

  { 주의: VCL 은 같은 Align 을 가진 형제를 <b>z-order 가 아니라 현재 Left/Top 값 순서</b>로 줄 세운다
    (Vcl.WinControls 의 InsertBefore). paneA 와 바가 같은 좌표에서 출발하면 순서가 뒤집혀 바가
    paneA 앞(즉 컨테이너 맨 왼쪽/맨 위)에 붙을 수 있고, 한번 뒤집히면 그 좌표가 다음 정렬의
    입력이 되어 계속 잘못된 자리에 남는다.

    실제 좌표는 어차피 Realign 이 다시 계산하므로, 여기서는 "paneA 다음에 바" 라는 <b>상대
    순서만</b> 좌표로 못박아 주면 된다. }
  if AKind = spoHorizontal then
  begin
    APaneA.Left := 0;
    ABar.Left := APaneA.Left + LPaneASize;
  end
  else
  begin
    APaneA.Top := 0;
    ABar.Top := APaneA.Top + LPaneASize;
  end;

  AContainer.Realign;
end;

procedure TSplitPanel.LayoutPanes;
begin
  if (FPane0 = nil) or (FBar = nil) or (FPane1 = nil) then
  begin
    Exit;
  end;

  { 주의: 핸들이 없으면 아무것도 하지 않는다.

    분할 비율은 ClientWidth/ClientHeight 를 기준으로 계산하는데, VCL 의 GetClientRect 는
    <b>Handle 을 읽어 핸들 생성을 강제</b>한다. 생성자처럼 아직 Parent 가 없는 시점에 이걸
    타면 "has no parent window"(EInvalidOperation) 로 죽는다.

    핸들이 생기는 시점(CreateWnd)과 스트리밍이 끝나는 시점(Loaded), 크기가 바뀌는 시점
    (Resize)에 다시 부르므로 여기서 건너뛰어도 배치가 누락되지 않는다. }
  if not HandleAllocated then
  begin
    Exit;
  end;

  { 이 블록에서 pane 크기를 프로그램적으로 바꾸므로, *Resized 의 드래그 감지 오탐을 막는다 }
  FSyncingLayout := True;
  try
    { 루트 2분할(Task A 와 동일) — FPane0 region | 바 | FPane1 region }
    LaySplit(Self, FBar, FPane0, FPane1, FOrientation, FRootPercent);

    { 각 side 가 subdivide 면 그 region 안에서 반대 방향으로 2분할 }
    if FSubdivideFirst and Assigned(FSubBar0) then
    begin
      LaySplit(FPane0, FSubBar0, FPane0a, FPane0b, SubKind, FFirstPercent);
    end;

    if FSubdivideSecond and Assigned(FSubBar1) then
    begin
      LaySplit(FPane1, FSubBar1, FPane1a, FPane1b, SubKind, FSecondPercent);
    end;
  finally
    FSyncingLayout := False;
  end;

  // 지금 배치가 기준이다 — 이 뒤로 분할 방향 크기가 바뀐 알림만 사용자의 끌기로 본다.
  if FPane0 <> nil then
  begin
    if FOrientation = spoHorizontal then
    begin
      FLastPane0Size := FPane0.Width;
    end
    else
    begin
      FLastPane0Size := FPane0.Height;
    end;
  end;
end;

procedure TSplitPanel.Pane0Resized(ASender: TObject);
begin
  { 프로그램적 배치(LayoutPanes) 중이거나, 로딩/파괴 중이면 사용자 드래그가 아니므로 무시 }
  if FSyncingLayout then
  begin
    Exit;
  end;

  if csLoading in ComponentState then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if FPane0 = nil then
  begin
    Exit;
  end;

  var LArea := GetSplitAreaSize;
  if LArea <= 0 then
  begin
    Exit;
  end;

  var LPane0Size: Integer;
  if FOrientation = spoHorizontal then
  begin
    LPane0Size := FPane0.Width;
  end
  else
  begin
    LPane0Size := FPane0.Height;
  end;

  { 주의: 판의 <b>분할 방향 크기</b>가 그대로면 분할선을 끈 것이 아니다 — 최대화처럼 폭과 높이가 함께 바뀌면 VCL 이 정렬을
    먼저 해 판의 높이만 바뀐 알림이 오는데, 그때 옛 폭을 새 전체 크기로 나누면 비율이 틀어지고 거짓 OnSplitChanged 가 났다. }
  if LPane0Size = FLastPane0Size then
  begin
    Exit;
  end;

  FLastPane0Size := LPane0Size;

  var LPercent := Round(LPane0Size / LArea * 100);
  if LPercent < 5 then
  begin
    LPercent := 5;
  end;

  if LPercent > 95 then
  begin
    LPercent := 95;
  end;

  if LPercent <> FRootPercent then
  begin
    FRootPercent := LPercent;
    DoSplitChanged;
  end;
end;

procedure TSplitPanel.Pane0aResized(ASender: TObject);
begin
  { 안쪽 분할선을 끌어도 바깥과 같이 알린다 — 레이아웃을 저장하려고 OnSplitChanged 를 구독한 앱이 변경을 놓쳤다. }
  var LOld := FFirstPercent;
  RecalcSubPercent(FPane0, FPane0a, FFirstPercent);
  if FFirstPercent <> LOld then
  begin
    DoSplitChanged;
  end;
end;

procedure TSplitPanel.Pane1aResized(ASender: TObject);
begin
  var LOld := FSecondPercent;
  RecalcSubPercent(FPane1, FPane1a, FSecondPercent);
  if FSecondPercent <> LOld then
  begin
    DoSplitChanged;
  end;
end;

procedure TSplitPanel.DrawContainerFrame(AD2D: TD2DCanvas);
begin
  { 베이스가 배경 + 테두리(Border/BorderEdges)를 그린다. }
  inherited DrawContainerFrame(AD2D);

  { 중앙 분할 영역은 windowed 자식(pane/바)이 덮으므로(WS_CLIPCHILDREN) 부모 렌더는
    헤더/푸터 스트립에만 표시된다 — 따라서 그 스트립만 얹는다(Vcl.ContentPanel 패턴). }
  if FShowHeader then
  begin
    PaintHeader(AD2D);
  end;

  if FShowFooter then
  begin
    PaintFooter(AD2D);
  end;
end;

procedure TSplitPanel.PaintFooter(AD2D: TD2DCanvas);
begin
  var LH := EffectiveFooterHeight;
  if LH <= 0 then
  begin
    Exit;
  end;

  var LTop := ClientHeight - LH;
  var LRect := Rect(0, LTop, ClientWidth, ClientHeight);

  { ::footer 오버레이 — 미지정 시 기존 splitpanel.footer.bg/fg 폴백 그대로(회귀 0). }
  var LFooterStyle := ResolvedPartStyle('footer', ssNormal);

  var LFooterBg: TColor;
  ResolveStyleColor(LFooterStyle.Bg, Theme('splitpanel.footer.bg'), LFooterBg);
  AD2D.FillRect(LRect, LFooterBg);

  if FFooterCaption <> '' then
  begin
    var LPad := MulDiv(CPadH, CurrentPPI, 96);
    AD2D.SetFont(Font.Name, Font.Size);
    var LFooterFg: TColor;
    ResolveStyleColor(LFooterStyle.Fg, Theme('splitpanel.footer.fg'), LFooterFg);
    AD2D.DrawTextRect(LRect, FFooterCaption, taLeftJustify, LFooterFg, 1.0, LPad);
  end;

  { 상단 divider — ::separator 오버레이 }
  var LFooterDivider: TColor;
  ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('splitpanel.divider'), LFooterDivider);
  AD2D.DrawHLine(0, ClientWidth, LTop, LFooterDivider);
end;

procedure TSplitPanel.PaintHeader(AD2D: TD2DCanvas);
begin
  var LH := EffectiveHeaderHeight;
  if LH <= 0 then
  begin
    Exit;
  end;

  var LRect := Rect(0, 0, ClientWidth, LH);

  { ::header 오버레이 — 미지정 시 기존 splitpanel.header.bg/fg 폴백 그대로(회귀 0). }
  var LHeaderStyle := ResolvedPartStyle('header', ssNormal);

  var LHeaderBg: TColor;
  ResolveStyleColor(LHeaderStyle.Bg, Theme('splitpanel.header.bg'), LHeaderBg);
  AD2D.FillRect(LRect, LHeaderBg);

  if FHeaderCaption <> '' then
  begin
    var LPad := MulDiv(CPadH, CurrentPPI, 96);
    AD2D.SetFont(Font.Name, Font.Size, True);
    { DrawTextRect 는 세로 중앙(PARAGRAPH_ALIGNMENT_CENTER) 정렬 — 전체 스트립 rect 전달로 중앙 배치 }
    var LHeaderFg: TColor;
    ResolveStyleColor(LHeaderStyle.Fg, Theme('splitpanel.header.fg'), LHeaderFg);
    AD2D.DrawTextRect(LRect, FHeaderCaption, taLeftJustify, LHeaderFg, 1.0, LPad);
  end;

  { 하단 divider — ::separator 오버레이 }
  var LHeaderDivider: TColor;
  ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('splitpanel.divider'), LHeaderDivider);
  AD2D.DrawHLine(0, ClientWidth, LH - 1, LHeaderDivider);
end;

procedure TSplitPanel.CreateWnd;
begin
  inherited;

  { 핸들이 생겼으니 이제 ClientWidth 를 읽어도 안전하다 — 생성자에서 미룬 배치를 여기서 한다. }
  LayoutPanes;
end;

procedure TSplitPanel.Loaded;
begin
  inherited;

  { .dfm 에서 읽어 온 Orientation/RootPercent 등을 최종 크기에 반영한다. }
  LayoutPanes;
end;

procedure TSplitPanel.Resize;
begin
  inherited;

  LayoutPanes;
end;

procedure TSplitPanel.RecalcSubPercent(AContainer: TPanel; APaneA: TPanel; var APercent: Integer);
begin
  { 프로그램적 배치(LayoutPanes) 중이거나 로딩/파괴 중이면 사용자 드래그가 아니므로 무시 }
  if FSyncingLayout then
  begin
    Exit;
  end;

  if csLoading in ComponentState then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if (AContainer = nil) or (APaneA = nil) then
  begin
    Exit;
  end;

  var LKind := SubKind;

  var LArea: Integer;
  if LKind = spoHorizontal then
  begin
    LArea := AContainer.ClientWidth;
  end
  else
  begin
    LArea := AContainer.ClientHeight;
  end;

  if LArea <= 0 then
  begin
    Exit;
  end;

  var LPaneASize: Integer;
  if LKind = spoHorizontal then
  begin
    LPaneASize := APaneA.Width;
  end
  else
  begin
    LPaneASize := APaneA.Height;
  end;

  var LPercent := Round(LPaneASize / LArea * 100);
  if LPercent < 5 then
  begin
    LPercent := 5;
  end;

  if LPercent > 95 then
  begin
    LPercent := 95;
  end;

  APercent := LPercent;
end;

procedure TSplitPanel.SetBarHotZone(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FBarHotZone <> AValue then
  begin
    FBarHotZone := AValue;
    if Assigned(FBar) then
    begin
      FBar.HotZone := FBarHotZone;
    end;

    LayoutPanes;
  end;
end;

procedure TSplitPanel.SetFirstPercent(AValue: Integer);
begin
  if AValue < 5 then
  begin
    AValue := 5;
  end;

  if AValue > 95 then
  begin
    AValue := 95;
  end;

  if FFirstPercent <> AValue then
  begin
    FFirstPercent := AValue;
    LayoutPanes;
  end;
end;

procedure TSplitPanel.SetFooterCaption(const AValue: string);
begin
  if FFooterCaption <> AValue then
  begin
    FFooterCaption := AValue;
    Invalidate;
  end;
end;

procedure TSplitPanel.SetFooterCaptionKey(const AValue: string);
begin
  if FFooterCaptionKey <> AValue then
  begin
    FFooterCaptionKey := AValue;
    if FFooterCaptionKey <> '' then
    begin
      FFooterCaption := SLangDef(FFooterCaptionKey, FFooterCaption);
    end;

    Invalidate;
  end;
end;

procedure TSplitPanel.SetFooterHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FFooterHeight <> AValue then
  begin
    FFooterHeight := AValue;
    LayoutPanes;
    Invalidate;
  end;
end;

procedure TSplitPanel.SetHeaderCaption(const AValue: string);
begin
  if FHeaderCaption <> AValue then
  begin
    FHeaderCaption := AValue;
    Invalidate;
  end;
end;

procedure TSplitPanel.SetHeaderCaptionKey(const AValue: string);
begin
  if FHeaderCaptionKey <> AValue then
  begin
    FHeaderCaptionKey := AValue;
    if FHeaderCaptionKey <> '' then
    begin
      FHeaderCaption := SLangDef(FHeaderCaptionKey, FHeaderCaption);
    end;

    Invalidate;
  end;
end;

procedure TSplitPanel.SetHeaderHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHeaderHeight <> AValue then
  begin
    FHeaderHeight := AValue;
    LayoutPanes;
    Invalidate;
  end;
end;

procedure TSplitPanel.SetMinPaneSize(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FMinPaneSize <> AValue then
  begin
    FMinPaneSize := AValue;
    LayoutPanes;
  end;
end;

procedure TSplitPanel.SetOrientation(AValue: TSplitOrientation);
begin
  if FOrientation <> AValue then
  begin
    FOrientation := AValue;
    LayoutPanes;
    Invalidate;
  end;
end;

procedure TSplitPanel.SetRootPercent(AValue: Integer);
begin
  if AValue < 5 then
  begin
    AValue := 5;
  end;

  if AValue > 95 then
  begin
    AValue := 95;
  end;

  if FRootPercent <> AValue then
  begin
    FRootPercent := AValue;
    LayoutPanes;
  end;
end;

procedure TSplitPanel.SetSecondPercent(AValue: Integer);
begin
  if AValue < 5 then
  begin
    AValue := 5;
  end;

  if AValue > 95 then
  begin
    AValue := 95;
  end;

  if FSecondPercent <> AValue then
  begin
    FSecondPercent := AValue;
    LayoutPanes;
  end;
end;

procedure TSplitPanel.SetShowFooter(AValue: Boolean);
begin
  if FShowFooter <> AValue then
  begin
    FShowFooter := AValue;
    LayoutPanes;
    Invalidate;
  end;
end;

procedure TSplitPanel.SetShowHeader(AValue: Boolean);
begin
  if FShowHeader <> AValue then
  begin
    FShowHeader := AValue;
    LayoutPanes;
    Invalidate;
  end;
end;

procedure TSplitPanel.SetSubdivideFirst(AValue: Boolean);
begin
  if FSubdivideFirst <> AValue then
  begin
    FSubdivideFirst := AValue;
    if FSubdivideFirst then
    begin
      EnsureSub(FPane0, FSubBar0, FPane0a, FPane0b, Pane0aResized);
    end
    else
    begin
      FreeSub(FSubBar0, FPane0a, FPane0b);
    end;

    LayoutPanes;
    Invalidate;
  end;
end;

procedure TSplitPanel.SetSubdivideSecond(AValue: Boolean);
begin
  if FSubdivideSecond <> AValue then
  begin
    FSubdivideSecond := AValue;
    if FSubdivideSecond then
    begin
      EnsureSub(FPane1, FSubBar1, FPane1a, FPane1b, Pane1aResized);
    end
    else
    begin
      FreeSub(FSubBar1, FPane1a, FPane1b);
    end;

    LayoutPanes;
    Invalidate;
  end;
end;

function TSplitPanel.SubKind: TSplitOrientation;
begin
  { 루트의 반대 방향 — 수평 분할이면 sub 는 수직, 수직이면 sub 는 수평 }
  if FOrientation = spoHorizontal then
  begin
    Result := spoVertical;
  end
  else
  begin
    Result := spoHorizontal;
  end;
end;

procedure TSplitPanel.ThemeChanged;
begin
  { pane 배경은 splitpanel.pane.bg 토큰을 직접 추종(UseThemeColor=False 라 패널 자체는 갱신 안 함) }
  if Assigned(FPane0) then
  begin
    FPane0.Color := Theme('splitpanel.pane.bg');
  end;

  if Assigned(FPane1) then
  begin
    FPane1.Color := Theme('splitpanel.pane.bg');
  end;

  { sub-pane 도 동일 토큰을 추종 }
  if Assigned(FPane0a) then
  begin
    FPane0a.Color := Theme('splitpanel.pane.bg');
  end;

  if Assigned(FPane0b) then
  begin
    FPane0b.Color := Theme('splitpanel.pane.bg');
  end;

  if Assigned(FPane1a) then
  begin
    FPane1a.Color := Theme('splitpanel.pane.bg');
  end;

  if Assigned(FPane1b) then
  begin
    FPane1b.Color := Theme('splitpanel.pane.bg');
  end;

  inherited;
end;

procedure TSplitPanel.UpdateCaptionsFromKeys;
begin
  if FHeaderCaptionKey <> '' then
  begin
    FHeaderCaption := SLangDef(FHeaderCaptionKey, FHeaderCaption);
  end;

  if FFooterCaptionKey <> '' then
  begin
    FFooterCaption := SLangDef(FFooterCaptionKey, FFooterCaption);
  end;
end;

function TSplitPanel.UIAElements: TUIAElements;
begin
  { 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 헤더(있으면)·pane0·pane1 을
    값복사 스냅샷으로 노출한다 — 헤더는 HWND 없는 페인트 스트립이라 OS 가 스스로 발견하지
    못하므로 여기서 요소로 내보내는 것이 핵심이다. pane 내부의 사용자 컨트롤 접근성은
    TPanel 자체(HWND 프로바이더)에 위임된다. }
  Result := nil;

  // 노출 대상은 부모가 그리는(비-windowed) 헤더/푸터 스트립뿐이다. pane0/pane1/바는 자체 HWND UIA
  // 프로바이더를 가진 windowed 자식이라 UIA 가 네이티브 트리에서 이미 찾는다 — 여기서 다시 emit 하면
  // 트리에 중복 노출되므로 넣지 않는다.
  var LCount := 0;
  if FShowHeader and (EffectiveHeaderHeight > 0) then
  begin
    Inc(LCount);
  end;

  if FShowFooter and (EffectiveFooterHeight > 0) then
  begin
    Inc(LCount);
  end;

  if LCount = 0 then
  begin
    Exit;
  end;

  SetLength(Result, LCount);
  var LIdx := 0;

  if FShowHeader and (EffectiveHeaderHeight > 0) then
  begin
    var LHeader := Default(TUIAElement);
    LHeader.Id := 0;
    LHeader.Role := urText;
    LHeader.Name := FHeaderCaption;
    LHeader.Enabled := True;
    LHeader.Level := -1;
    LHeader.ParentId := -1;

    var LTopLeft := ClientToScreen(Point(0, 0));
    var LBotRight := ClientToScreen(Point(ClientWidth, EffectiveHeaderHeight));
    LHeader.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

    Result[LIdx] := LHeader;
    Inc(LIdx);
  end;

  if FShowFooter and (EffectiveFooterHeight > 0) then
  begin
    var LFooter := Default(TUIAElement);
    LFooter.Id := 1;
    LFooter.Role := urText;
    LFooter.Name := FFooterCaption;
    LFooter.Enabled := True;
    LFooter.Level := -1;
    LFooter.ParentId := -1;

    var LFTop := ClientToScreen(Point(0, ClientHeight - EffectiveFooterHeight));
    var LFBot := ClientToScreen(Point(ClientWidth, ClientHeight));
    LFooter.Bounds := TRect.Create(LFTop.X, LFTop.Y, LFBot.X, LFBot.Y);

    Result[LIdx] := LFooter;
  end;
end;

function TSplitPanel.UIAName: string;
begin
  Result := FHeaderCaption;
  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

{$ENDREGION}

end.
