/// <summary>
///   테마 지원 패널 컨트롤. TPanel 대체용.
/// </summary>
unit Vcl.Panel;

interface

{$REGION 'uses'}
uses
  Vcl.Style,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.Controls,
  Vcl.Container,
  Vcl.Direct2D,
  Vcl.UITypes;
{$ENDREGION}

{ 주의: 가장자리 열거는 Vcl.Controls 에 하나만 있다. 여기에 <b>같은 멤버를 가진 별개의 enum</b> 을
  두면 소비 유닛의 uses 순서에 따라 beTop 이 서로 다른 타입으로 해석돼 E2010 이 난다.
  타입 별칭 + 멤버 상수 재노출로, 어느 경로로 들어와도 같은 타입이 된다. }
const
  beTop    = Vcl.Controls.beTop;
  beBottom = Vcl.Controls.beBottom;
  beLeft   = Vcl.Controls.beLeft;
  beRight  = Vcl.Controls.beRight;

type
  TPanelBorderEdge = Vcl.Controls.TBorderEdge;
  TPanelBorderEdges = Vcl.Controls.TBorderEdges;

  /// <summary>
  ///   테마를 지원하는 경량 패널 컨트롤
  /// </summary>
  /// <summary>패널 위에 앱이 직접 그리는 이벤트.</summary>
  /// <remarks>
  ///   코드로 람다를 걸 때는 <c>MapEvent</c>(<c>Vcl.ControlEvents.TD2DPaintProc</c>)로 감싸 <c>OnPaint</c> 에 건다.
  /// </remarks>
  TPanelPaintEvent = procedure(ASender: TObject; AD2D: TD2DCanvas) of object;

  /// <summary>패널 캡션을 어디에 그릴지.</summary>
  TPanelCaptionLayout = (
    /// 상단 띠(제목). 자식 컨트롤과 겹치지 않는다.
    pclTop,
    /// 클라이언트 영역 한가운데. 자식이 있으면 그 위에 겹친다.
    pclCenter,
    /// 하단 띠. 델파이 <c>VerticalAlignment = taAlignBottom</c> 대응.
    pclBottom
  );

  /// <summary>
  ///   TCustomContainer 를 상속하는 테마 패널.
  ///   테두리(ShowBorder/BorderColor/BorderEdges/CornerRadius)는 base 에서 관리.
  ///   Caption/CaptionAlignment/UseThemeColor/OnPaint 는 패널 고유 기능으로 유지.
  ///   BorderEdges 프로퍼티는 TPanelBorderEdges 타입으로 재노출(하위 호환).
  /// </summary>
  TCustomPanel = class(TCustomContainer)
  private
    FCaptionAlignment: TAlignment;
    FCaptionLayout: TPanelCaptionLayout;
    FUseThemeColor: Boolean;
    FShowCaption: Boolean;
    { 델파이 호환 — 값만 보관한다(선언부 주석 참조) }
    FFullRepaint: Boolean;
    FLocked: Boolean;
    FDockManager: IDockManager;
    FOnAlignInsertBefore: TAlignInsertBeforeEvent;
    FOnAlignPosition: TAlignPositionEvent;

    FOnPaint: TPanelPaintEvent;

    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure SetCaptionAlignment(AValue: TAlignment);
    procedure SetCaptionLayout(AValue: TPanelCaptionLayout);
    procedure SetUseThemeColor(AValue: Boolean);
    procedure SetShowCaption(AValue: Boolean);
    function  GetVerticalAlignment: TVerticalAlignment;
    procedure SetVerticalAlignment(AValue: TVerticalAlignment);
    function  GetPanelColor: TColor;
    procedure SetPanelColor(AValue: TColor);
    function  IsParentColorStored: Boolean;
    function  IsColorStored: Boolean;
    function  IsDoubleBufferedStored: Boolean;
  private
    { 델파이의 두 겹 베벨 }
    FBevelOuter: TBevelCut;
    FBevelInner: TBevelCut;
    function  GetBevelOuter: TBevelCut;
    procedure SetBevelOuter(AValue: TBevelCut);
    procedure SetBevelInner(AValue: TBevelCut);
    function  IsBevelOuterStored: Boolean;
    /// <summary>들어간 면의 그늘 — 사각형의 위와 왼쪽에 어두운 선.</summary>
    procedure ShadeEdges(const ARect: TRect);
  strict protected
    procedure DrawBorder(AState: TControlStyleState = ssNormal); override;
    procedure AdjustClientRect(var Rect: TRect); override;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
    { 부모 색을 따르라고 정하면 테마 색은 놓는다 — 켜진 채면 다음 테마 변경이 부모 색을 덮는다 }
    procedure SetParentColor(AValue: Boolean); override;
    function ColorGoesOverStyle: Boolean; override;
    function  ColorIsOwn: Boolean; override;

    // IAccessibleControl — Caption 을 UIA Name 으로 노출(base TCustomContainer override).
    function UIAName: string; override;

    { ---- 델파이 TPanel 의 이름들 — 옮긴 코드가 <c>property X;</c> 로 다시 공개한다 ---- }
    /// <summary>캡션의 가로 정렬 — <see cref="CaptionAlignment"/> 의 델파이 이름.</summary>
    property Alignment: TAlignment read FCaptionAlignment write SetCaptionAlignment stored False;
    /// <summary>
    ///   캡션의 세로 자리 — <see cref="CaptionLayout"/> 의 델파이 이름. <c>taAlignTop</c> 은 상단 띠,
    ///   <c>taVerticalCenter</c> 는 한가운데, <c>taAlignBottom</c> 은 하단 띠.
    /// </summary>
    property VerticalAlignment: TVerticalAlignment read GetVerticalAlignment write SetVerticalAlignment stored False;
    /// <summary>False 면 캡션을 그리지 않는다(델파이 <c>ShowCaption</c>). 기본 True.</summary>
    property ShowCaption: Boolean read FShowCaption write SetShowCaption default True;
    /// <summary>
    ///   바깥 베벨 — <c>Border</c> 를 켜고 끈다. <c>bvNone</c>(기본, 델파이는 <c>bvRaised</c>)은 테두리 없음, <c>bvRaised</c> 는
    ///   테두리, <c>bvLowered</c> 는 위·왼쪽이 어두운 테두리, <c>bvSpace</c> 는 선 없이 자리만.
    /// </summary>
    /// <remarks>
    ///   <c>BorderStyle</c> 도 같은 테두리를 켜고 끄므로 둘 다 정하면 나중 것이 이긴다. 색과 모서리는 <c>Border</c> 와
    ///   스타일시트의 것이다.
    /// </remarks>
    property BevelOuter: TBevelCut read GetBevelOuter write SetBevelOuter stored IsBevelOuterStored default bvNone;
    /// <summary>
    ///   안쪽 베벨 — 바깥 테두리에서 <c>BorderWidth</c> 만큼 안에 한 줄 더. 기본 <c>bvNone</c>. 자식은 그 안에 놓인다.
    /// </summary>
    property BevelInner: TBevelCut read FBevelInner write SetBevelInner default bvNone;
    /// <summary>값만 보관한다 — 패널은 늘 통째로 다시 그린다(Direct2D).</summary>
    property FullRepaint: Boolean read FFullRepaint write FFullRepaint default True;
    /// <summary>값만 보관한다 — 델파이에서는 OLE 제자리 활성화 때 툴바 자리를 내주지 않는다는 표시다(플랫폼에 그 개념이 없다).</summary>
    property Locked: Boolean read FLocked write FLocked default False;
    /// <summary>값만 보관한다 — 플랫폼의 도킹은 <c>Vcl.Dock.*</c> 가 하고, 델파이식 도크 매니저는 부르지 않는다.</summary>
    property DockManager: IDockManager read FDockManager write FDockManager;
    /// <summary>값만 보관한다 — 자식 배치는 플랫폼이 하고(<c>Align</c>·<c>Anchors</c>), 이 이벤트들은 부르지 않는다.</summary>
    property OnAlignInsertBefore: TAlignInsertBeforeEvent read FOnAlignInsertBefore write FOnAlignInsertBefore;
    property OnAlignPosition: TAlignPositionEvent read FOnAlignPosition write FOnAlignPosition;
    { BorderStyle 은 TBorderedControl 의 것(Border.Visible) }
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>패널 위에 직접 그립니다(배경 뒤, 자식 앞). 디자이너에서 지정할 수 있습니다.</summary>
    /// <remarks>
    ///   주의: public 에 있어 <b>문서와 어긋나 있었습니다</b> — 디자이너에 나오지도,
    ///   <c>.dfm</c> 으로 흐르지도 않았습니다. 컴파일은 통과하고 코드로 걸면
    ///   동작하므로, 폼에 올려 지정할 때가 되어서야 "저장이 안 된다"로 드러납니다.
    /// </remarks>
    property OnPaint: TPanelPaintEvent read FOnPaint write FOnPaint;
    /// <summary>
    ///   패널 캡션. 설정하면 패널 내부에 텍스트를 표시합니다.
    /// </summary>
    property Caption;
    /// <summary>
    ///   캡션 정렬 (기본 taLeftJustify)
    /// </summary>
    property CaptionAlignment: TAlignment read FCaptionAlignment write SetCaptionAlignment default taLeftJustify;
    /// <summary>
    ///   캡션을 <b>상단 띠</b>에 그릴지(<c>pclTop</c>, 기본), 클라이언트 영역 한가운데
    ///   그릴지(<c>pclCenter</c>).
    /// </summary>
    /// <remarks>
    ///   주의: 기본은 상단이다. 클라이언트 <b>전체</b>에 수직 중앙 정렬로 그리면 패널에
    ///   자식 컨트롤이 있을 때 캡션이 그 위에 겹쳐 찍혀 <b>글자가 두 벌로 보인다</b>.
    ///   패널의 캡션은 제목이므로 상단이 맞다. 가운데가 필요하면 <c>pclCenter</c>.
    /// </remarks>
    property CaptionLayout: TPanelCaptionLayout read FCaptionLayout write SetCaptionLayout default pclTop;
    /// <summary>
    ///   True이면 SCTheme의 BG 색상을 자동 적용합니다.
    /// </summary>
    property UseThemeColor: Boolean read FUseThemeColor write SetUseThemeColor default True;
    /// <summary>
    ///   개별 가장자리 테두리 표시. TPanelBorderEdges 타입으로 재노출(하위 호환).
    ///   내부적으로 base TCustomContainer.BorderEdges(TBorderEdges)에 위임.
    /// </summary>
    { BorderEdges 는 TBorderedControl 이 published 로 제공한다. }

    property Align;
    property AlignWithMargins;
    property Anchors;
    { 주의: <c>AutoSize</c> 는 <b>이미 동작한다</b> — <c>TWinControl.CanAutoSize</c> 가 자식들의
      실제 범위(<c>GetControlExtents</c>)에 맞춰 크기를 줄인다. published 가 아니면
      <c>.dfm</c> 에 <c>AutoSize = True</c> 를 적은 폼이 <b>기동하는 순간</b>
      <c>EReadError: Property AutoSize does not exist</c> 로 죽는다 — VCL 패널에서 SC 패널로
      옮긴 자리에서 되풀이되는 함정이다. }
    property AutoSize;
    property BiDiMode;
    /// <summary>테두리와 자식 사이의 안쪽 여백(px). <c>Padding</c> 과 함께 쓰인다.</summary>
    property BorderWidth;
    /// <summary>배경색. <see cref="UseThemeColor"/> 가 켜져 있으면 테마가 정하므로 <c>.dfm</c> 에 쓰지 않는다.</summary>
    /// <remarks>색을 정하면 <see cref="UseThemeColor"/> 가 꺼진다 — 켜진 채면 다음 테마 변경이 그 색을 덮는다.</remarks>
    property Color: TColor read GetPanelColor write SetPanelColor stored IsColorStored;
    property Constraints;
    property DockSite;
    /// <summary>
    ///   더블 버퍼. 기본 False(D2D 가 스스로 버퍼링한다) — 켰을 때만 <c>.dfm</c> 에 쓴다.
    /// </summary>
    property DoubleBuffered stored IsDoubleBufferedStored;
    property DragCursor;
    property DragKind;
    property DragMode;
    property Enabled;
    property Font;
    property Height;
    property Margins;
    property Padding;
    property ParentBiDiMode;
    /// <summary>
    ///   부모의 색을 쓰고, 그 색이 바뀌면 따라간다. 기본 False — 패널은 테마 색으로 태어난다. 켜면
    ///   <see cref="UseThemeColor"/> 가 꺼지고, <c>Color</c> 를 정하면 이것이 꺼진다.
    /// </summary>
    property ParentColor stored IsParentColorStored default False;
    property PopupMenu;
    property TabOrder;
    property TabStop;
    { 주의: VCL 기본값 그대로 <c>False</c> 다 — 도킹을 쓰는 패널이 <b>생성자에서</b> True 로
      세운다. 여기서 `default True` 로 재공개하면 <c>.dfm</c> 이 그 값을 저장하지 않게 되어
      실제 필드는 False 로 남고 도크 매니저가 만들어지지 않는다(그 함정으로 한 번 죽었다). }
    property UseDockManager;
    property Visible;
    property Width;

    property OnCanResize;
    property OnClick;
    property OnConstrainedResize;
    property OnDblClick;
    property OnDockDrop;
    property OnDockOver;
    property OnDragDrop;
    property OnDragOver;
    property OnEndDock;
    property OnEndDrag;
    property OnGetSiteInfo;
    property OnMouseDown;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseWheel;
    property OnMouseWheelDown;
    property OnMouseWheelUp;
    property OnResize;
    property OnStartDock;
    property OnStartDrag;
    property OnUnDock;
  end;

  [ComponentPlatforms(pfidWindows)]
  TPanel = class(TCustomPanel)
  published
    property BevelInner;
    property BevelOuter;
    property ShowCaption;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

{$REGION 'TPanel'}

function TCustomPanel.ColorGoesOverStyle: Boolean;
begin
  Result := True;
end;

constructor TCustomPanel.Create(AOwner: TComponent);
begin
  inherited;

  { base(TCustomContainer)가 csAcceptsControls 를 이미 추가하므로
    여기서는 패널 고유 스타일만 추가 }
  ControlStyle := ControlStyle + [csCaptureMouse, csOpaque];
  FCaptionAlignment := taLeftJustify;
  FCaptionLayout := pclTop;
  FFullRepaint := True;
  FShowCaption := True;
  FBevelOuter := bvRaised;
  FBevelInner := bvNone;
  FUseThemeColor := True;
  GiveColor(Theme('bg'));
  Width := 185;
  Height := 41;
end;

function TCustomPanel.GetBevelOuter: TBevelCut;
begin
  { 테두리는 다른 이름으로도 꺼진다: Border.Visible, BorderStyle }
  Result := if Border.Visible then FBevelOuter else bvNone;
end;

procedure TCustomPanel.SetBevelOuter(AValue: TBevelCut);
begin
  if BevelOuter = AValue then
  begin
    Exit;
  end;

  if AValue <> bvNone then
  begin
    FBevelOuter := AValue;
  end;
  Border.Visible := AValue <> bvNone;
  Invalidate;
end;

function TCustomPanel.IsBevelOuterStored: Boolean;
begin
  { bvNone 과 bvRaised 는 Border.Visible 로 적힌다 }
  Result := Border.Visible and (FBevelOuter <> bvRaised);
end;

procedure TCustomPanel.SetBevelInner(AValue: TBevelCut);
begin
  if FBevelInner <> AValue then
  begin
    FBevelInner := AValue;
    Realign;
    Invalidate;
  end;
end;

procedure TCustomPanel.AdjustClientRect(var Rect: TRect);
begin
  inherited;

  if FBevelInner <> bvNone then
  begin
    Rect.Inflate(-1, -1);
  end;
end;

procedure TCustomPanel.ShadeEdges(const ARect: TRect);
begin
  var LShade := Theme('text.secondary');
  D2D.FillRect(System.Types.Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + 1), LShade);
  D2D.FillRect(System.Types.Rect(ARect.Left, ARect.Top + 1, ARect.Left + 1, ARect.Bottom), LShade);
end;

procedure TCustomPanel.DrawBorder(AState: TControlStyleState);
begin
  if not Border.Visible or (FBevelOuter <> bvSpace) then
  begin
    inherited;
  end;

  if Border.Visible and (FBevelOuter = bvLowered) and (Border.Shape <> bscRounded) then
  begin
    ShadeEdges(ClientRect);
  end;

  if FBevelInner in [bvLowered, bvRaised] then
  begin
    var LInner := ClientRect;
    var LInset := BorderThickness + BorderWidth;
    LInner.Inflate(-LInset, -LInset);
    if (LInner.Width > 2) and (LInner.Height > 2) then
    begin
      D2D.DrawRect(LInner, if Border.Color <> clNone then Border.Color else Theme('border'));
      if FBevelInner = bvLowered then
      begin
        ShadeEdges(LInner);
      end;
    end;
  end;
end;

procedure TCustomPanel.CreateParams(var Params: TCreateParams);
begin
  inherited;

  { 자식 컨트롤 영역을 패널 페인트에서 제외 — D2D 패널 재페인트가 자식(메모/에디트 등)
    위를 덮어 자식이 제 스스로 다시 그릴 때까지 빈 화면으로 보이는 문제 방지.
    (예: 예외 다이얼로그 콜스택 메모가 호버 재페인트 후 안 보이고 긁어야 보이던 증상) }
  Params.Style := Params.Style or WS_CLIPCHILDREN;
end;

procedure TCustomPanel.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 배경 + 테두리 — base DrawContainerFrame 이 스타일시트 인식하여 처리 }
  DrawContainerFrame(D2D);

  { 캡션 텍스트 }
  if FShowCaption and (Caption <> '') then
  begin
    var LStyle := ResolvedStyle(ssNormal);

    { 폰트 — 스타일 지정 시 오버라이드, 미지정이면 기존 패널 폰트(굵게) 유지 }
    if (LStyle.FontName <> '') or (LStyle.FontSize >= 0) or LStyle.FontStyleSet then
    begin
      var LFontStyle := Font.Style;
      if LStyle.FontStyleSet then
      begin
        LFontStyle := LStyle.FontStyle;
      end;

      D2D.SetFont(
        PickStr(LStyle.FontName, Font.Name),
        PickInt(LStyle.FontSize, Font.Size),
        fsBold in LFontStyle,
        fsItalic in LFontStyle);
    end
    else
    begin
      D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style);
    end;

    { 패널의 Color 는 정했는데 글자색은 정하지 않은 자리 }
    KeepTextReadable(LStyle, PaintedBgColor);

    { 캡션 색 — transparent 면 미출력 }
    var LCaptionColor: TColor;
    if ResolveStyleColor(LStyle.Fg, Theme('text'), LCaptionColor) then
    begin
      { 캡션 X nudge — 96DPI 논리값 4를 현재 PPI 로 스케일 }
      var LPad := Padding.Left + MulDiv(4, CurrentPPI, 96);

      { 주의: DrawTextRect 는 준 사각형에 <b>수직 중앙</b>으로 그린다. ClientRect 를 통째로
        넘기면 캡션이 패널 한가운데에 찍혀 자식 컨트롤 위에 겹친다 — 글자가 두 벌로
        보이던 원인이다. 상단 띠(텍스트 높이 + 위아래 여백)로 좁혀 넘긴다. }
      var LTextRect := ClientRect;
      if FCaptionLayout in [pclTop, pclBottom] then
      begin
        var LBandPad := MulDiv(4, CurrentPPI, 96);
        var LBandH := D2D.TextHeight(Caption) + LBandPad * 2;

        if FCaptionLayout = pclTop then
        begin
          LTextRect.Bottom := LTextRect.Top + LBandH;
        end
        else
        begin
          LTextRect.Top := LTextRect.Bottom - LBandH;
        end;
      end;

      D2D.DrawTextRect(LTextRect, Caption, FCaptionAlignment, LCaptionColor, 1.0, LPad);
    end;
  end;

  if Assigned(FOnPaint) then
  begin
    FOnPaint(Self, D2D);
  end;
end;

procedure TCustomPanel.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

procedure TCustomPanel.SetShowCaption(AValue: Boolean);
begin
  if FShowCaption <> AValue then
  begin
    FShowCaption := AValue;
    if Caption <> '' then
    begin
      Invalidate;
    end;
  end;
end;

function TCustomPanel.GetVerticalAlignment: TVerticalAlignment;
begin
  case FCaptionLayout of
    pclCenter: Result := taVerticalCenter;
    pclBottom: Result := taAlignBottom;
  else
    Result := taAlignTop;
  end;
end;

procedure TCustomPanel.SetVerticalAlignment(AValue: TVerticalAlignment);
begin
  case AValue of
    taVerticalCenter: SetCaptionLayout(pclCenter);
    taAlignBottom: SetCaptionLayout(pclBottom);
  else
    SetCaptionLayout(pclTop);
  end;
end;

procedure TCustomPanel.SetCaptionLayout(AValue: TPanelCaptionLayout);
begin
  if FCaptionLayout <> AValue then
  begin
    FCaptionLayout := AValue;
    if Caption <> '' then
    begin
      Invalidate;
    end;
  end;
end;

procedure TCustomPanel.SetCaptionAlignment(AValue: TAlignment);
begin
  if FCaptionAlignment <> AValue then
  begin
    FCaptionAlignment := AValue;
    if Caption <> '' then
    begin
      Invalidate;
    end;
  end;
end;

function TCustomPanel.GetPanelColor: TColor;
begin
  Result := inherited Color;
end;

procedure TCustomPanel.SetPanelColor(AValue: TColor);
begin
  if AValue = clDefault then
  begin
    { 되돌린다 }
    FUseThemeColor := True;
    GiveColor(Theme('bg'));
    Exit;
  end;

  FUseThemeColor := False;
  inherited Color := AValue;
end;

function TCustomPanel.ColorIsOwn: Boolean;
begin
  { 테마가 채워 둔 바탕은 정한 것이 아니다 }
  Result := not ParentColor and (PlainColor <> Theme('bg')) and (PlainColor <> clNone) and (PlainColor <> clDefault);
end;

function TCustomPanel.IsColorStored: Boolean;
begin
  Result := not FUseThemeColor and not ParentColor;
end;

function TCustomPanel.IsParentColorStored: Boolean;
begin
  Result := not FUseThemeColor;
end;

procedure TCustomPanel.SetParentColor(AValue: Boolean);
begin
  if AValue then
  begin
    FUseThemeColor := False;
  end;

  inherited;
end;

function TCustomPanel.IsDoubleBufferedStored: Boolean;
begin
  Result := DoubleBuffered;
end;

procedure TCustomPanel.SetUseThemeColor(AValue: Boolean);
begin
  if FUseThemeColor <> AValue then
  begin
    FUseThemeColor := AValue;
    if FUseThemeColor then
    begin
      ThemeChanged;
    end;
  end;
end;

procedure TCustomPanel.ThemeChanged;
begin
  if FUseThemeColor then
  begin
    { Border.Color 는 스탬핑하지 않는다 — clNone 유지 시 base DrawBorder 의
      Theme('border') 폴백이 테마 추종을 보장하고, 사용자 지정 색도 보존된다 }
    GiveColor(Theme('bg'));
  end;

  inherited;
end;

function TCustomPanel.UIAName: string;
begin
  Result := UIACaptionName(Caption);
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

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TPanel]);

end.
