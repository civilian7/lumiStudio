/// <summary>
///   Toolbar button — a control that, placed on a <c>TToolBar</c>, is taken by the toolbar as a host item and laid
///   out in one row (Delphi's <c>TToolButton</c>). It has a name, is dropped from the palette, and its inspector,
///   events, copy and undo are the same as other controls. Push button, check, drop-down, separator and divider are
///   chosen with the single <c>Kind</c>. Other controls such as edit boxes and combos can also simply be placed on
///   the toolbar.
/// </summary>
unit Vcl.ToolButton;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Bar,
  Vcl.BarBase,
  Vcl.ButtonRender,
  Vcl.ButtonTypes,
  Vcl.ImgList,
  Vcl.Buttons,
  Vcl.Style,
  Vcl.Svg,
  Vcl.Themes;
{$ENDREGION}

type
  /// <summary>
  ///   Button kind: a button that runs <c>OnClick</c> when clicked, a check that stays pressed, a drop-down that
  ///   opens a menu with the right arrow, a blank gap separator, a vertical line separator.
  /// </summary>
  TToolButtonKind = (tbkButton, tbkCheck, tbkDropDown, tbkSeparator, tbkDivider);

  /// <summary>A button of a tool bar: <c>Kind</c> picks push button, check, drop-down (with <c>DropdownMenu</c>) or separator.</summary>
  [ComponentPlatforms(pfidWindows)]
  TToolButton = class(TSpeedButton)
  private
    FAutoFit: Boolean;
    FDropdownMenu: TPopupMenu;
    FKind: TToolButtonKind;
    FLastX: Integer;

    procedure CMBarImages(var AMsg: TMessage); message CM_SCBAR_IMAGES;
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure DrawGlyph(const AContent: TRect; AFg: TColor);
    function  DropWidth: Integer;
    { between the picture and the caption, 96 to the inch: Spacing, and what this button's own gap has more }
    function  CaptionGap: Integer;
    { Margin holds the content at the left edge; without it the middle }
    function  ContentAlignment: TAlignment;
    function  GetToolIcon: string;
    procedure SetAutoFit(AValue: Boolean);
    procedure SetDropdownMenu(AValue: TPopupMenu);
    procedure SetKind(AValue: TToolButtonKind);
    procedure SetToolIcon(const AValue: string);
    procedure ShowDropdown;
  protected
    function  CaptionPadding: Integer; override;
    procedure DoClick; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    function  ImageSource: TImageList; override;
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure PictureChanged; override;
    procedure SetParent(AParent: TWinControl); override;
    function  TakesActionImages: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Sets the width again according to the caption, icon and kind (only when <c>AutoFit</c>).</summary>
    procedure FitWidth;
  published
    /// <summary>Fits the width when the caption or icon changes. Turn off to set the width yourself.</summary>
    property AutoFit: Boolean read FAutoFit write SetAutoFit default True;
    /// <summary>Menu to open when the drop-down arrow is clicked.</summary>
    property DropdownMenu: TPopupMenu read FDropdownMenu write SetDropdownMenu;
    /// <summary>SVG registry name of the icon — changing it fits the width again. If empty, the picture of
    ///   <c>ImageIndex</c> is drawn from <c>Images</c>, and if there is none, from the bar's <c>Images</c>. If there
    ///   is none either, <c>Glyph</c>.</summary>
    property IconName: string read GetToolIcon write SetToolIcon;
    property Kind: TToolButtonKind read FKind write SetKind default tbkButton;
  end;

implementation

const
  CDropWidth = 14;     { 드롭다운 화살표 칸(96DPI 논리 px) }
  CSeparatorWidth = 8;
  CDividerWidth = 9;
  { DrawSegmentContent 는 그림과 캡션 사이를 6 띄우고 캡션 좌우를 4 씩 비운다 — PreferredWidth 가 세는 것(4)보다
    이만큼 더 있어야 캡션이 말줄임되지 않는다 }
  CPictureCaptionRoom = 6;
  { 그림과 캡션 사이 — DrawSegmentContent 와 같다 }
  CPictureGap = 6;
  CGlyphMargin = 3;

{ TToolButton }

constructor TToolButton.Create(AOwner: TComponent);
begin
  inherited;

  FAutoFit := True;
  FKind := tbkButton;
  Width := 28;
  Height := 24;
end;

{ its content is drawn in the middle: the padding is in the margins PreferredWidth counts, and CPictureCaptionRoom }
function TToolButton.CaptionPadding: Integer;
begin
  Result := 0;
end;

function TToolButton.DropWidth: Integer;
begin
  Result := Sc(CDropWidth);
end;

function TToolButton.CaptionGap: Integer;
begin
  Result := (if Spacing < 0 then SPEED_SPACING_DEFAULT else Spacing) + CPictureGap - SPEED_SPACING_DEFAULT;
end;

function TToolButton.ContentAlignment: TAlignment;
begin
  Result := if Margin < 0 then taCenter else taLeftJustify;
end;

procedure TToolButton.FitWidth;
begin
  if not FAutoFit or (ComponentState * [csLoading, csDestroying] <> []) then
    Exit;

  var LWidth: Integer;
  case FKind of
    tbkSeparator:
      LWidth := Sc(CSeparatorWidth);
    tbkDivider:
      LWidth := Sc(CDividerWidth);
  else
    if Caption = '' then
    begin
      LWidth := Height;   { 아이콘만: 정사각 }
      if ShowsGlyph then
        LWidth := Max(LWidth, GlyphPicture.Width + Sc(CGlyphMargin) * 2);
    end
    else
    begin
      LWidth := PreferredWidth;
      if (IconName <> '') or ShowsGlyph or ((ImageSource <> nil) and ImageSource.IsValidIndex(ImageIndex)) then
        Inc(LWidth, Sc(CPictureCaptionRoom));
    end;
    if FKind = tbkDropDown then
      Inc(LWidth, DropWidth);
  end;

  if Width <> LWidth then
    Width := LWidth;
end;

function TToolButton.ImageSource: TImageList;
begin
  Result := Images;
  if (Result = nil) and (Parent is TCustomBar) then
    Result := TCustomBar(Parent).Images;
end;

{ 델파이처럼 툴바의 단추는 액션 목록의 Images 를 쓰지 않는다 — 번호만 액션에서 오고 그림은 바의 목록에서 나온다 }
function TToolButton.TakesActionImages: Boolean;
begin
  Result := False;
end;

procedure TToolButton.PictureChanged;
begin
  inherited;
  FitWidth;
end;

procedure TToolButton.CMBarImages(var AMsg: TMessage);
begin
  if (Images = nil) and (ImageIndex >= 0) then
    PictureChanged;
end;

procedure TToolButton.SetParent(AParent: TWinControl);
begin
  inherited;
  { another bar, another list }
  if (Images = nil) and (ImageIndex >= 0) then
    PictureChanged;
end;

{ Glyph 는 제 크기 그대로, 다른 그림과 같은 자리에: 혼자면 가운데, 캡션이 있으면 그 왼쪽 }
procedure TToolButton.DrawGlyph(const AContent: TRect; AFg: TColor);
begin
  var LPicture := GlyphPicture;
  var LGap := if Caption <> '' then Sc(CaptionGap) else 0;
  var LCaptionWidth := if Caption <> '' then D2D.TextWidth(Caption) else 0;
  LGap := Max(0, Min(LGap, AContent.Width - LPicture.Width - LCaptionWidth));
  var LLeft := Max(AContent.Left, AContent.Left + (AContent.Width - LPicture.Width - LGap - LCaptionWidth) div 2);
  if ContentAlignment = taLeftJustify then
    LLeft := AContent.Left;
  DrawSpeedImage(3, nil, LLeft, AContent.Top + (AContent.Height - LPicture.Height) div 2, 0, AFg);
  if Caption <> '' then
    D2D.DrawTextRect(Rect(LLeft + LPicture.Width + LGap, AContent.Top, AContent.Right, AContent.Bottom), Caption,
      taLeftJustify, AFg, 1.0, 0);
end;

procedure TToolButton.CMTextChanged(var AMsg: TMessage);
begin
  inherited;
  FitWidth;
end;

procedure TToolButton.Loaded;
begin
  inherited;
  FitWidth;
end;

function TToolButton.GetToolIcon: string;
begin
  Result := inherited IconName;
end;

procedure TToolButton.SetToolIcon(const AValue: string);
begin
  inherited IconName := AValue;
  FitWidth;
end;

procedure TToolButton.SetAutoFit(AValue: Boolean);
begin
  if FAutoFit = AValue then
    Exit;
  FAutoFit := AValue;
  FitWidth;
end;

procedure TToolButton.SetKind(AValue: TToolButtonKind);
begin
  if FKind = AValue then
    Exit;
  FKind := AValue;
  FitWidth;
  Invalidate;
end;

procedure TToolButton.SetDropdownMenu(AValue: TPopupMenu);
begin
  if FDropdownMenu = AValue then
    Exit;
  if Assigned(FDropdownMenu) then
    FDropdownMenu.RemoveFreeNotification(Self);
  FDropdownMenu := AValue;
  if Assigned(FDropdownMenu) then
    FDropdownMenu.FreeNotification(Self);
end;

procedure TToolButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  { 메뉴가 먼저 해제되면 참조를 끊는다 }
  if (AOperation = opRemove) and (AComponent = FDropdownMenu) then
    FDropdownMenu := nil;
end;

procedure TToolButton.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FLastX := AX;
  inherited;
end;

procedure TToolButton.ShowDropdown;
begin
  var LPoint := ClientToScreen(Point(0, Height));
  FDropdownMenu.Popup(LPoint.X, LPoint.Y);
end;

procedure TToolButton.DoClick;
begin
  if FKind in [tbkSeparator, tbkDivider] then
    Exit;

  { 드롭다운의 화살표 칸: 메뉴를 연다(본체는 OnClick) }
  if (FKind = tbkDropDown) and Assigned(FDropdownMenu) and (FLastX >= Width - DropWidth) then
  begin
    FLastX := 0;
    ShowDropdown;
    Exit;
  end;
  FLastX := 0;

  if FKind = tbkCheck then
    Down := not Down;

  inherited;
end;

procedure TToolButton.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 바와 같은 바탕 — 평소에는 바가 비치고, 올리거나 누르면 툴바 항목과 같은 색이 깔린다 }
  var LBarBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('tab.bar'), LBarBg);
  D2D.Clear(LBarBg);

  if FKind = tbkDivider then
  begin
    D2D.DrawVLine(Width div 2, Sc(4), Height - Sc(4), Theme('text.secondary'), 0.8);
    Exit;
  end;

  var LState: TBarItemStates := [];
  if not Enabled then
    Include(LState, bisDisabled);
  if Hot then
    Include(LState, bisHot);
  if (FKind = tbkCheck) and Down then
    Include(LState, bisChecked)
  else if Pressed then
    Include(LState, bisPressed);

  var LBg, LFg: TColor;
  var LOpacity: Single;
  BarSegmentColors(LState, LBg, LFg, LOpacity);

  if FKind = tbkSeparator then
  begin
    { 실행 중에는 빈 간격, 디자인 중에는 자리가 보이게 옅은 판 }
    if csDesigning in ComponentState then
      D2D.FillRoundRect(Rect(Width div 2 - 1, Sc(2), Width div 2 + 1, Height - Sc(2)), 1, LFg, 0.25);
    Exit;
  end;

  if LBg <> clNone then
    D2D.FillRoundRect(Rect(0, 0, Width, Height), Sc(3), LBg, LOpacity);

  var LContent := Rect(0, 0, Width, Height);
  if FKind = tbkDropDown then
    LContent.Right := Width - DropWidth;

  if Margin >= 0 then
  begin
    LContent.Left := Min(LContent.Right, EdgeMargin(0));
    { a picture alone would be put in the middle of what is left }
    if Caption = '' then
      LContent.Right := Min(LContent.Right, LContent.Left + Sc(IconSize));
  end;

  var LListIcon: TSvgIcon := nil;
  if IconName = '' then
    LListIcon := ItemIcon(ImageSource, ImageIndex, '');

  var LDisplay := bdIconText;
  if Caption = '' then
    LDisplay := bdIcon
  else if (IconName = '') and (LListIcon = nil) then
    LDisplay := bdText;

  if ShowsGlyph then
    DrawGlyph(LContent, LFg)
  else
    DrawSegmentContent(D2D, LContent, Caption, IconName, LDisplay, IconSize, LFg, CurrentPPI,
      ContentAlignment, not (bisDisabled in LState), LListIcon, CaptionGap, True);

  if FKind = tbkDropDown then
    DrawDropChevron(D2D, Rect(Width - DropWidth, 0, Width, Height), LFg, CurrentPPI);
end;

initialization
  { 폼 파일에서 클래스 이름으로 찾도록 등록한다 }
  RegisterClass(TToolButton);

end.
