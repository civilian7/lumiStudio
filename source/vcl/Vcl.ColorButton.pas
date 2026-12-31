/// <summary>
///   Color selection button. Shows the current color swatch and a drop-down arrow, and picks a color from a theme
///   palette popup when clicked.
/// </summary>
unit Vcl.ColorButton;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Buttons,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

const
  /// <summary>
  ///   Message that triggers the asynchronous palette opening of UIA Invoke. ShowPalette does not return until the
  ///   popup closes because of its own modal message loop (TPopupControl.ShowAt), so calling it directly from a UIA
  ///   pattern method (RunMain → TThread.Synchronize) hangs the UIA client thread. It delegates to the main thread
  ///   with PostMessage and returns at once.
  ///   Same purpose as CM_SCUIA_EXPAND (WM_APP+219) of Vcl.Bar.pas, but it belongs to another class, so a separate
  ///   offset is used to avoid confusion.
  /// </summary>
  CM_SCUIA_INVOKE = WM_APP + 222;

type
  /// <summary>Event called when a color is picked from the palette (or previewed).</summary>
  TColorSelectEvent = procedure(ASender: TObject; AColor: TColor) of object;
  /// <summary>Anonymous method with the same arguments as <see cref="TColorSelectEvent"/>: attach with
/// <see cref="MapEvent"/>.</summary>
  TColorSelectProc = reference to procedure(ASender: TObject; AColor: TColor);

  /// <summary>
  ///   Shape of the color swatches in the popup.
  /// </summary>
  TColorSwatchShape = (
    /// <summary>Rounded square (default, the existing rendering).</summary>
    cssRounded,
    /// <summary>Square-cornered.</summary>
    cssSquare,
    /// <summary>Circle.</summary>
    cssCircle
  );

  /// <summary>
  ///   Palette that lays out color samples in a grid. Put it in a drop-down or use it on its own.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TColorPalette = class(TCustomControl, IAccessibleControl)
  private
    FColors: TArray<TColor>;
    FCols: Integer;
    FHoverIndex: Integer;
    { Warning: the keyboard position is kept apart from hover: it must not move when the mouse passes, and it is right
      for the mark to disappear when focus is lost. }
    FKeyIndex: Integer;
    FSelected: TColor;
    FSwatchShape: TColorSwatchShape;
    /// <summary>Current color represented by the RGB sliders</summary>
    FCurrent: TColor;
    /// <summary>Index of the channel being dragged (-1=none, 0=R, 1=G, 2=B)</summary>
    FDragChannel: Integer;
    /// <summary>Whether the mouse is over the copy button</summary>
    FCopyHover: Boolean;
    /// <summary>Briefly indicates that something was just copied (check icon)</summary>
    FCopied: Boolean;

    FOnPick: TColorSelectEvent;
    FOnPreview: TColorSelectEvent;

    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure DrawSwatch(const ARect: TRect; AColor: TColor);
    procedure DrawSwatchOutline(const ARect: TRect; AColor: TColor; AAlpha, AWidth: Single);
    function  IndexAt(AX, AY: Integer): Integer;
    procedure SetSwatchShape(AValue: TColorSwatchShape);
    procedure RecalcSize;
    function  SwatchRect(AIndex: Integer): TRect;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    /// <summary>Moves the keyboard position and makes that cell visible.</summary>
    /// <param name="AIndex">Cell to place it on. Clamped if out of range.</param>
    procedure SetKeyIndex(AIndex: Integer);

    /// <summary>Y coordinate where the slider area below the swatch grid starts</summary>
    function  SliderAreaTop: Integer;
    /// <summary>Returns the track area rectangle of channel c (0=R,1=G,2=B).</summary>
    function  SliderTrackRect(AChannel: Integer): TRect;
    /// <summary>
    ///   Returns which channel slider (AX, AY) is inside.
    ///   -1 if it is not in the slider area.
    /// </summary>
    function  ChannelAt(AX, AY: Integer): Integer;
    /// <summary>Converts an X coordinate on the track into a 0..255 channel value.</summary>
    function  ChannelValueFromX(AX, ATrackLeft, ATrackRight: Integer): Integer;
    /// <summary>Returns the color of FCurrent with channel c replaced by AValue.</summary>
    function  SetChannel(AChannel, AValue: Integer): TColor;
    /// <summary>Internal setter of the Selected property</summary>
    procedure SetSelected(AValue: TColor);

    /// <summary>Row where the preview swatch, value and copy button are placed.</summary>
    function  PreviewRowRect: TRect;
    /// <summary>Copy button rectangle (right end of the preview row).</summary>
    function  CopyButtonRect: TRect;
    /// <summary>The value string shown on screen and the string that goes to the clipboard.</summary>
    /// <remarks>Warning: the drawing side and the copying side must look at the same function: what is seen differing
    ///   from what is pasted is a defect in itself.</remarks>
    function  CurrentHex: string;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
  protected
    /// <summary>Measures the cell sizes again when the scale changes, only when it stands alone without a parent (once
/// in a popup, the popup holds the size).</summary>
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>Arrows move between color cells and Enter/Space selects.</summary>
    /// <remarks>
    ///   Warning: it is a control for picking colors but could not be picked by keyboard. Being a grid layout,
    ///   ←/→ move one cell and ↑/↓ move one row (<c>FCols</c>): the same rule as the positions seen.
    ///   <para>Arrows only move and Enter/Space selects: if the color were committed on every move, browsing could
    ///   not be told from choosing.</para>
    /// </remarks>
    /// <param name="AKey">Virtual key code pressed. Set to 0 if handled.</param>
    /// <param name="AShift">Modifier key state.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    { Event dispatcher: calls the method pointer version first, then the anonymous one (Vcl.ControlEvents
  convention). }
    procedure DoPick(AColor: TColor); virtual;
    procedure DoPreview(AColor: TColor); virtual;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   Sets the list of colors to show.
    /// </summary>
    procedure SetColors(const AColors: TArray<TColor>);

    /// <summary>Copies the current color to the clipboard as <c>#RRGGBB</c> and leaves a confirmation mark
/// briefly.</summary>
    /// <remarks>The popup is not closed: it must be possible to keep choosing colors after copying the value.
    /// </remarks>
    procedure CopyCurrentColor;

    // IAccessibleControl: UIA color palette (urList + swatch urListItem). Item Invoke/Select = choose color.
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIASelectionKey: NativeInt; override;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  published
    /// <summary>
    ///   The currently selected color (for highlighting). Setting it also syncs the initial values of the RGB
    ///   sliders.
    /// </summary>
    property Selected: TColor read FSelected write SetSelected default clNone;
    /// <summary>Swatch shape (rounded square, square, circle).</summary>
    property SwatchShape: TColorSwatchShape read FSwatchShape write SetSwatchShape default cssRounded;
    /// <summary>
    ///   Occurs when a color is selected (committed).
    /// </summary>
    property OnPick: TColorSelectEvent read FOnPick write FOnPick;
    /// <summary>
    ///   Live preview event while dragging the RGB sliders. It does not close the popup.
    /// </summary>
    property OnPreview: TColorSelectEvent read FOnPreview write FOnPreview;
  end;

  /// <summary>Format of the text shown beside the swatch.</summary>
  TColorTextMode = (
    /// <summary>The name for a known color, otherwise hex (default).</summary>
    ctmAuto,
    /// <summary>Always <c>#RRGGBB</c>.</summary>
    ctmHex,
    /// <summary>Always the color name. Unknown colors fall back to hex.</summary>
    ctmName
  );

  /// <summary>Color notation format to copy to the clipboard.</summary>
  TColorCopyFormat = (
    /// <summary>Web notation <c>#RRGGBB</c>.</summary>
    ccfWeb,
    /// <summary>Delphi notation: <c>clRed</c> for a known color, otherwise <c>$00BBGGRR</c>.</summary>
    ccfDelphi
  );

  /// <summary>
  ///   Button that shows the current color and opens a palette to choose a color when pressed.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TColorButton = class(TButtonControl, IAccessibleControl)
  public
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.KeyHints"/>.</summary>
    procedure KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc); override;
    /// <summary>True: the chosen color is the value. The color table is opened with Space.</summary>
    function TakesEntry: Boolean; override;
  private
    FAliveFlag: PBoolean;   // Stack alive flag for detecting destruction of the object during the ShowPalette modal loop (nil = outside loop)
    FColor: TColor;
    FShowText: Boolean;
    FSwatchShape: TColorSwatchShape;
    FTextMode: TColorTextMode;
    { Previous value for the UIA value change notification: the baseline for not sending the same value again. }
    FUIAValueLast: string;

    FOnChange: TNotifyEvent;
    procedure CMSCUIAInvoke(var AMsg: TMessage); message CM_SCUIA_INVOKE;
    function  GetColorText: string;
    procedure SetColor(AValue: TColor);
    procedure SetShowText(AValue: Boolean);
    procedure SetSwatchShape(AValue: TColorSwatchShape);
    procedure SetTextMode(AValue: TColorTextMode);
    procedure ShowPalette;
  protected
    procedure DoClick; override;
    /// <summary>F4 and Alt+↓ are the same as pressing it: it opens like a combo.</summary>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Does not accept text to show.</summary>
    /// <param name="AValue">Not used.</param>
    /// <returns>Always False: <c>AddControl</c> reports it with <c>EControlError</c>.</returns>
    /// <remarks>
    ///   Warning: the text this button draws comes from the current color (<see cref="TextMode"/>).
    ///   The ancestor <c>TButtonControl.SetDisplayText</c>, however, writes to the hidden <c>TControl.Caption</c> and
    ///   returns True, so without the override the text passed by <c>AddControl</c> would be reported as a success
    ///   while reaching nowhere.
    ///   Give the color with <c>Color</c>; pass <c>''</c> to <c>AddControl</c>.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    // IAccessibleControl: color swatch button (Value = current color hex, Invoke = palette popup).
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    /// <summary>
    ///   Copies the current color to the clipboard.
    /// </summary>
    /// <param name="AFormat">Web (<c>#RRGGBB</c>) or Delphi (<c>clRed</c>/<c>$00BBGGRR</c>).</param>
    /// <remarks>
    ///   Warning: the <c>$00BBGGRR</c> of Delphi notation has the reverse byte order of the web (BGR).
    ///   That is why both formats are offered: giving only one would produce a color with red and blue swapped when
    ///   pasted on the other side.
    /// </remarks>
    procedure CopyToClipboard(AFormat: TColorCopyFormat = ccfWeb);

    /// <summary>Text shown according to the current <see cref="TextMode"/>.</summary>
    property ColorText: string read GetColorText;
  published
    /// <summary>
    ///   Standard action to link. Color selection itself is done by this control, and the action only handles
    ///   enabled/execute: a color button has no place for an action caption.
    /// </summary>
    property Action;
    /// <summary>
    ///   Selected color
    /// </summary>
    property Color: TColor read FColor write SetColor default clRed;
    /// <summary>
    ///   If True, color text is shown beside the swatch (default True).
    ///   <see cref="TextMode"/> decides the format.
    /// </summary>
    property ShowText: Boolean read FShowText write SetShowText default True;
    /// <summary>
    ///   Color swatch shape of the button and popup palette (rounded square, square, circle). It is passed on as it
    ///   is when the popup opens, so the button and palette shapes are always the same.
    /// </summary>
    property SwatchShape: TColorSwatchShape read FSwatchShape write SetSwatchShape default cssRounded;
    /// <summary>
    ///   Text format (default <c>ctmAuto</c>: the name for a known color, otherwise hex).
    /// </summary>
    /// <remarks>
    ///   Warning: the default is <c>ctmAuto</c>, so a known color shows by name (for example <c>#FF0000</c> →
    ///   <c>Red</c>). To always show hex, set <c>ctmHex</c>.
    /// </remarks>
    property TextMode: TColorTextMode read FTextMode write SetTextMode default ctmAuto;

    /// <summary>
    ///   Occurs when the color changes
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

/// <summary>Turns a lambda into a <see cref="TColorSelectEvent"/> (<c>OnPick</c>, <c>OnPreview</c>).</summary>
/// <param name="AOwner">Owner of the adapter holding the lambda, usually the palette itself. The lambda is released
///   when the owner is freed.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TColorSelectProc): TColorSelectEvent; overload;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.Clipbrd,
  Vcl.ButtonRender,
  Vcl.ControlEvents,         { MapEventCheckOwner }
  Vcl.Style,
  Vcl.Svg,
  Vcl.UIAutomation,   { UIA_ValueValuePropertyId }
  Vcl.PopupControl;
{$ENDREGION}

const
  CSwatch = 18;
  CSwatchGap = 4;
  CSwatchRadius = 3;
  CPalettePad = 8;
  CPaletteCols = 8;

  { RGB 슬라이더 레이아웃 상수 }
  CSliderGap = 10;       // 스와치 그리드와 슬라이더 섹션 사이 여백
  CSliderRowH = 14;      // 채널 슬라이더 행 높이 (트랙 + 레이블 포함)
  CSliderTrackH = 10;    // 트랙 자체 높이
  CSliderRowGap = 8;     // 채널 행 사이 간격
  CSliderLabelW = 12;    // 'R'/'G'/'B' 레이블 너비
  CSliderValueW = 26;    // 오른쪽 숫자 너비
  CPreviewH = 20;        // 미리보기 스와치 + 헥스 텍스트 행 높이
  CPreviewGap = 8;       // 슬라이더 마지막 행과 미리보기 사이 여백
  CPreviewSwW = 28;      // 미리보기 스와치 너비
  CSliderKnobR = 5;      // 노브 반지름
  CCopyBtnW = 20;        // 값 복사 버튼 너비(미리보기 줄 오른쪽 끝)
  CCopyIconSize = 14;    // 복사/체크 아이콘 한 변
  CCopyTimerId = 11;     // 복사 확인 표시를 되돌리는 타이머
  CCopyFeedbackMs = 1200; // 확인 표시를 유지하는 시간

function DefaultPalette: TArray<TColor>;
begin
  Result := [
    RGB($00, $00, $00), RGB($43, $43, $43), RGB($66, $66, $66), RGB($99, $99, $99),
    RGB($B7, $B7, $B7), RGB($CC, $CC, $CC), RGB($EF, $EF, $EF), RGB($FF, $FF, $FF),
    RGB($98, $00, $00), RGB($FF, $00, $00), RGB($FF, $99, $00), RGB($FF, $FF, $00),
    RGB($00, $FF, $00), RGB($00, $FF, $FF), RGB($4A, $86, $E8), RGB($00, $00, $FF),
    RGB($99, $00, $FF), RGB($FF, $00, $FF), RGB($E6, $B8, $AF), RGB($F4, $CC, $CC),
    RGB($FC, $E5, $CD), RGB($FF, $F2, $CC), RGB($D9, $EA, $D3), RGB($D0, $E0, $E3),
    RGB($C9, $DA, $F8), RGB($CF, $E2, $F3), RGB($D9, $D2, $E9), RGB($EA, $D1, $DC),
    RGB($CC, $00, $00), RGB($E6, $91, $38), RGB($F1, $C2, $32), RGB($6A, $A8, $4F),
    RGB($45, $81, $8E), RGB($3D, $85, $C6), RGB($67, $4E, $A7), RGB($A6, $4D, $79),
    RGB($85, $20, $0C), RGB($B4, $5F, $06), RGB($BF, $90, $00), RGB($38, $76, $1D)
  ];
end;

type
  { 람다 하나를 쥐고 TColorSelectEvent 로 내놓는 어댑터 — Vcl.ControlEvents.MapEvent 와 같은 짜임(주인과 함께 해제). }
  TColorSelectAdapter = class(TComponent)
  public
    Proc: TColorSelectProc;
    procedure Invoke(ASender: TObject; AColor: TColor);
  end;

procedure TColorSelectAdapter.Invoke(ASender: TObject; AColor: TColor);
begin
  // 주의: 지역 변수로 붙잡고 부른다 — 람다가 주인을 해제해도 도는 클로저는 산다.
  var LProc := Proc;
  LProc(ASender, AColor);
end;

function MapEvent(AOwner: TComponent; const AProc: TColorSelectProc): TColorSelectEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TColorSelectAdapter.Create(AOwner);
    LAdapter.Proc := AProc;
    Result := LAdapter.Invoke;
  end;
end;

{$REGION 'TColorPalette'}

procedure TColorPalette.DoPick(AColor: TColor);
begin
  if Assigned(FOnPick) then
  begin
    FOnPick(Self, AColor);
  end;
end;

procedure TColorPalette.DoPreview(AColor: TColor);
begin
  if Assigned(FOnPreview) then
  begin
    FOnPreview(Self, AColor);
  end;
end;

constructor TColorPalette.Create(AOwner: TComponent);
begin
  inherited;

  { 색을 고르는 컨트롤이다 — 키보드로 닿을 수 있어야 한다. }
  TabStop := True;

  FCols := CPaletteCols;
  FHoverIndex := -1;
  FKeyIndex := -1;
  FSelected := clNone;
  FCurrent := clBlack;
  FDragChannel := -1;
  FColors := DefaultPalette;
  RecalcSize;
end;

procedure TColorPalette.SetSelected(AValue: TColor);
begin
  FSelected := AValue;
  if AValue <> clNone then
    FCurrent := ColorToRGB(AValue);

  Invalidate;
end;

procedure TColorPalette.SetColors(const AColors: TArray<TColor>);
begin
  FColors := AColors;
  RecalcSize;
  Invalidate;
end;

function TColorPalette.SliderAreaTop: Integer;
begin
  var LRows := (Length(FColors) + FCols - 1) div FCols;
  if LRows < 1 then
    LRows := 1;

  Result := Sc(CPalettePad) + LRows * Sc(CSwatch) + (LRows - 1) * Sc(CSwatchGap) + Sc(CSliderGap);
end;

procedure TColorPalette.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  // 주의: VCL 의 비례 확대는 항목마다 Sc() 로 올린 그리기 치수와 반올림이 갈린다 — 홀로 있을 때는 치수 식으로 다시 잰다.
  //   팝업에 alClient 로 담긴 뒤에는 크기를 팝업이 정하므로 건드리지 않는다.
  if Parent = nil then
  begin
    RecalcSize;
  end;
end;

procedure TColorPalette.RecalcSize;
begin
  { 주의: 팔레트 치수 상수는 전부 96DPI 논리값이다 — 크기·그리기·히트 판정(SwatchRect·SliderTrackRect·
    ChannelAt)이 같은 Sc() 로 올려야 보이는 자리와 눌리는 자리가 맞는다. }
  var LRows := (Length(FColors) + FCols - 1) div FCols;
  if LRows < 1 then
    LRows := 1;

  Width := Sc(CPalettePad) * 2 + FCols * Sc(CSwatch) + (FCols - 1) * Sc(CSwatchGap);

  { 스와치 그리드 + 슬라이더 섹션 3행 + 미리보기 행 }
  var LSwatchH := Sc(CPalettePad) + LRows * Sc(CSwatch) + (LRows - 1) * Sc(CSwatchGap);
  var LSliderH := Sc(CSliderGap)
    + 3 * Sc(CSliderRowH) + 2 * Sc(CSliderRowGap)
    + Sc(CPreviewGap) + Sc(CPreviewH)
    + Sc(CPalettePad);

  Height := LSwatchH + LSliderH;
end;

function TColorPalette.PreviewRowRect: TRect;
begin
  var LTop := SliderAreaTop + 3 * Sc(CSliderRowH) + 2 * Sc(CSliderRowGap) + Sc(CPreviewGap);
  Result := Rect(Sc(CPalettePad), LTop, Width - Sc(CPalettePad), LTop + Sc(CPreviewH));
end;

function TColorPalette.CopyButtonRect: TRect;
begin
  Result := PreviewRowRect;
  Result.Left := Result.Right - Sc(CCopyBtnW);
end;

function TColorPalette.CurrentHex: string;
begin
  var LRGB := ColorToRGB(FCurrent);
  Result := Format('#%.2X%.2X%.2X',
    [Integer(GetRValue(LRGB)), Integer(GetGValue(LRGB)), Integer(GetBValue(LRGB))]);
end;

procedure TColorPalette.CopyCurrentColor;
begin
  Clipboard.AsText := CurrentHex;

  { 눌렀는데 아무 일도 일어나지 않는 것처럼 보이면 사용자는 다시 누른다.
    잠깐 체크 표시로 바꿔 "됐다"를 알린다. }
  FCopied := True;
  Invalidate;

  if HandleAllocated then
  begin
    SetTimer(Handle, CCopyTimerId, CCopyFeedbackMs, nil);
  end;
end;

procedure TColorPalette.WMTimer(var AMsg: TWMTimer);
begin
  if AMsg.TimerID <> CCopyTimerId then
  begin
    inherited;

    Exit;
  end;

  KillTimer(Handle, CCopyTimerId);
  FCopied := False;
  Invalidate;
end;

function TColorPalette.SliderTrackRect(AChannel: Integer): TRect;
begin
  var LTop := SliderAreaTop + AChannel * (Sc(CSliderRowH) + Sc(CSliderRowGap))
    + (Sc(CSliderRowH) - Sc(CSliderTrackH)) div 2;
  var LLeft := Sc(CPalettePad) + Sc(CSliderLabelW) + Sc(4);
  var LRight := Width - Sc(CPalettePad) - Sc(CSliderValueW) - Sc(4);
  Result := Rect(LLeft, LTop, LRight, LTop + Sc(CSliderTrackH));
end;

function TColorPalette.ChannelAt(AX, AY: Integer): Integer;
begin
  Result := -1;
  for var C := 0 to 2 do
  begin
    var LRow := Rect(
      Sc(CPalettePad),
      SliderAreaTop + C * (Sc(CSliderRowH) + Sc(CSliderRowGap)),
      Width - Sc(CPalettePad),
      SliderAreaTop + C * (Sc(CSliderRowH) + Sc(CSliderRowGap)) + Sc(CSliderRowH)
    );
    if LRow.Contains(Point(AX, AY)) then
    begin
      Exit(C);
    end;
  end;
end;

function TColorPalette.ChannelValueFromX(AX, ATrackLeft, ATrackRight: Integer): Integer;
begin
  if ATrackRight <= ATrackLeft then
  begin
    Exit(0);
  end;

  var LVal := MulDiv(AX - ATrackLeft, 255, ATrackRight - ATrackLeft);
  if LVal < 0 then
    LVal := 0;

  if LVal > 255 then
    LVal := 255;

  Result := LVal;
end;

function TColorPalette.SetChannel(AChannel, AValue: Integer): TColor;
var
  LRGB: COLORREF;
  LR: Byte;
  LG: Byte;
  LB: Byte;
begin
  LRGB := ColorToRGB(FCurrent);
  LR := GetRValue(LRGB);
  LG := GetGValue(LRGB);
  LB := GetBValue(LRGB);
  case AChannel of
    0: LR := Byte(AValue);
    1: LG := Byte(AValue);
    2: LB := Byte(AValue);
  end;
  Result := RGB(LR, LG, LB);
end;

procedure TColorPalette.SetSwatchShape(AValue: TColorSwatchShape);
begin
  if FSwatchShape = AValue then
  begin
    Exit;
  end;

  FSwatchShape := AValue;
  Invalidate;
end;

{ 주의: 스와치 채움·테두리는 여기 두 함수가 단일 출처다. 그리드·미리보기·버튼이 각자
  FillRoundRect(..., 3, ...) 를 부르고 있어 모양 프로퍼티를 넣으려면 다섯 군데를 고쳐야 했다. }
procedure TColorPalette.DrawSwatch(const ARect: TRect; AColor: TColor);
begin
  case FSwatchShape of
    cssSquare:
      begin
        D2D.FillRect(ARect, AColor);
      end;

    cssCircle:
      begin
        D2D.FillEllipse(ARect, AColor);
      end;

    else  // cssRounded
      begin
        D2D.FillRoundRect(ARect, Sc(CSwatchRadius), AColor);
      end;
  end;
end;

procedure TColorPalette.DrawSwatchOutline(const ARect: TRect; AColor: TColor; AAlpha, AWidth: Single);
begin
  case FSwatchShape of
    cssSquare:
      begin
        D2D.DrawRect(ARect, AColor, AAlpha, AWidth);
      end;

    cssCircle:
      begin
        D2D.DrawEllipse(ARect, AColor, AAlpha, AWidth);
      end;

    else  // cssRounded
      begin
        D2D.DrawRoundRectOutline(ARect, Sc(CSwatchRadius), AColor, AAlpha, AWidth);
      end;
  end;
end;

function TColorPalette.SwatchRect(AIndex: Integer): TRect;
begin
  var LCol := AIndex mod FCols;
  var LRow := AIndex div FCols;
  var LX := Sc(CPalettePad) + LCol * (Sc(CSwatch) + Sc(CSwatchGap));
  var LY := Sc(CPalettePad) + LRow * (Sc(CSwatch) + Sc(CSwatchGap));
  Result := Rect(LX, LY, LX + Sc(CSwatch), LY + Sc(CSwatch));
end;

function TColorPalette.IndexAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to Length(FColors) - 1 do
  begin
    if SwatchRect(I).Contains(Point(AX, AY)) then
    begin
      Exit(I);
    end;
  end;
end;

procedure TColorPalette.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FCopyHover then
  begin
    FCopyHover := False;
    Invalidate;
  end;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TColorPalette.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton = mbLeft then
  begin
    { 값 복사 — 팝업을 닫지 않는다(색을 계속 고를 수 있어야 한다). }
    if System.Types.PtInRect(CopyButtonRect, Point(AX, AY)) then
    begin
      CopyCurrentColor;

      Exit;
    end;

    { 슬라이더 영역 우선 확인 }
    var LCh := ChannelAt(AX, AY);
    if LCh >= 0 then
    begin
      FDragChannel := LCh;
      var LTrack := SliderTrackRect(LCh);
      var LVal := ChannelValueFromX(AX, LTrack.Left, LTrack.Right);
      FCurrent := SetChannel(LCh, LVal);
      Invalidate;
      DoPreview(FCurrent);

      Exit;
    end;

    { 스와치 영역 }
    var LIdx := IndexAt(AX, AY);
    if LIdx >= 0 then
    begin
      DoPick(FColors[LIdx]);
    end;
  end;
end;

procedure TColorPalette.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FDragChannel >= 0 then
  begin
    var LTrack := SliderTrackRect(FDragChannel);
    var LVal := ChannelValueFromX(AX, LTrack.Left, LTrack.Right);
    FCurrent := SetChannel(FDragChannel, LVal);
    Invalidate;
    DoPreview(FCurrent);

    Exit;
  end;

  var LCopyHover := System.Types.PtInRect(CopyButtonRect, Point(AX, AY));
  if LCopyHover <> FCopyHover then
  begin
    FCopyHover := LCopyHover;
    Invalidate;
  end;

  var LIdx := IndexAt(AX, AY);
  if LIdx <> FHoverIndex then
  begin
    FHoverIndex := LIdx;
    ChangeHotPart(LIdx);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TColorPalette.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  FDragChannel := -1;
end;

procedure TColorPalette.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 컨테이너 box — 스타일 Bg/BorderColor 지정 시 교체(미지정이면 기존 = 회귀 0).
    스와치/슬라이더 콘텐츠는 데이터이므로 스타일 미적용. }
  var LStyle := ResolvedStyle(ssNormal);

  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, Theme('bg'), LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  var LBorderCol: TColor;
  if ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderCol) then
  begin
    D2D.DrawRoundRectOutline(ClientRect, ControlRadius(LStyle.Radius, FCurrentPPI), LBorderCol, 0.8);
  end;

  { ── 스와치 그리드 ── }
  for var I := 0 to Length(FColors) - 1 do
  begin
    var LRect := SwatchRect(I);
    DrawSwatch(LRect, FColors[I]);

    if FColors[I] = FSelected then
      DrawSwatchOutline(LRect, Theme('accent'), 1.0, 2.0)
    else
    begin
      { hover 테두리는 진행률만큼 짙어진다 — 색과 불투명도를 함께 옮긴다. }
      var LHoverT := PartHoverAlpha(I);
      DrawSwatchOutline(LRect, BlendPartColor(Theme('border'), Theme('text'), LHoverT),
        0.5 + 0.5 * LHoverT, 1.0);
    end;

    { 주의: 키보드 자리는 선택·호버와 <b>따로</b> 그린다 — 지금 입력이 어디로 가는지는
      무엇이 골라져 있는지와 다른 뜻이다. 포커스를 잃으면 사라진다. }
    if Focused and (FKeyIndex = I) then
    begin
      D2D.DrawFocusRect(LRect, Theme('accent'));
    end;
  end;

  { ── RGB 슬라이더 섹션 ── }
  var LAreaTop := SliderAreaTop;

  { 구분선 }
  D2D.DrawHLine(Sc(CPalettePad), Width - Sc(CPalettePad), LAreaTop - Sc(CSliderGap) div 2, Theme('border'));

  { FCurrent 채널 분해 }
  var LRGB := ColorToRGB(FCurrent);
  var LRVal := Integer(GetRValue(LRGB));
  var LGVal := Integer(GetGValue(LRGB));
  var LBVal := Integer(GetBValue(LRGB));

  var LChannelValues: array[0..2] of Integer;
  LChannelValues[0] := LRVal;
  LChannelValues[1] := LGVal;
  LChannelValues[2] := LBVal;

  var LChannelLabels: array[0..2] of string;
  LChannelLabels[0] := 'R';
  LChannelLabels[1] := 'G';
  LChannelLabels[2] := 'B';

  for var C := 0 to 2 do
  begin
    var LTrack := SliderTrackRect(C);
    var LRowTop := LAreaTop + C * (Sc(CSliderRowH) + Sc(CSliderRowGap));
    var LLabelY := LRowTop + (Sc(CSliderRowH) - Sc(12)) div 2;

    { 채널 레이블 ('R'/'G'/'B') }
    D2D.DrawTextRect(
      Rect(Sc(CPalettePad), LLabelY, Sc(CPalettePad) + Sc(CSliderLabelW), LLabelY + Sc(14)),
      LChannelLabels[C], taCenter, Theme('text'), 1.0, 0);

    { 그라디언트 트랙 — 1px 단위 수직 스트립 }
    var LTrackW := LTrack.Right - LTrack.Left;
    for var X := 0 to LTrackW - 1 do
    begin
      var LCV := MulDiv(X, 255, LTrackW - 1);
      var LStripColor: TColor;
      case C of
        0: LStripColor := RGB(LCV, LGVal, LBVal);
        1: LStripColor := RGB(LRVal, LCV, LBVal);
        2: LStripColor := RGB(LRVal, LGVal, LCV);
      else
        LStripColor := clBlack;
      end;
      D2D.FillRect(Rect(LTrack.Left + X, LTrack.Top,
        LTrack.Left + X + 1, LTrack.Bottom), LStripColor);
    end;

    { 트랙 테두리 }
    D2D.DrawRect(LTrack, Theme('border'), 0.8);

    { 노브 — <b>테두리만</b> 그려 아래 그라디언트가 비쳐 보이게 한다. 원을 채우면 정작
      그 위치의 색이 가려진다.
      어떤 색 위에서도 보이도록 흰 바깥 링 + 어두운 안쪽 링을 겹쳐 대비를 만든다. }
    var LKnobX := LTrack.Left + MulDiv(LChannelValues[C], LTrackW - 1, 255);
    var LKnobCY := LTrack.Top + Sc(CSliderTrackH) div 2;
    var LKnobR := MulDiv(CSliderKnobR, CurrentPPI, 96);

    D2D.DrawEllipse(Rect(LKnobX - LKnobR, LKnobCY - LKnobR,
      LKnobX + LKnobR, LKnobCY + LKnobR), clWhite, 1.0, 2.0);
    D2D.DrawEllipse(Rect(LKnobX - LKnobR + 1, LKnobCY - LKnobR + 1,
      LKnobX + LKnobR - 1, LKnobCY + LKnobR - 1), TColor($00303030), 0.9, 1.0);

    { 오른쪽 숫자값 }
    var LValStr := IntToStr(LChannelValues[C]);
    var LValX := LTrack.Right + Sc(4);
    D2D.DrawTextRect(
      Rect(LValX, LLabelY, LValX + Sc(CSliderValueW), LLabelY + Sc(14)),
      LValStr, taLeftJustify, Theme('text'), 1.0, 0);
  end;

  { ── 미리보기 스와치 + 헥스 텍스트 + 복사 버튼 ── }
  var LPreviewRow := PreviewRowRect;
  var LPreviewTop := LPreviewRow.Top;
  { 주의: 원형 스와치는 정사각 사각형에 그려야 원이 된다. 미리보기는 가로로 긴
    28x16 이라 그대로 FillEllipse 를 태우면 타원이 나온다(버튼 쪽 Paint 는 이미
    같은 이유로 폭을 줄여 두었는데 여기만 빠져 있었다). }
  var LSwatchH := Sc(16);
  var LSwatchW := Sc(CPreviewSwW);
  if FSwatchShape = cssCircle then
  begin
    LSwatchW := LSwatchH;
  end;

  var LSwatchTop := LPreviewTop + (Sc(CPreviewH) - LSwatchH) div 2;
  var LSwatchRect := Rect(
    Sc(CPalettePad),
    LSwatchTop,
    Sc(CPalettePad) + LSwatchW,
    LSwatchTop + LSwatchH);
  DrawSwatch(LSwatchRect, FCurrent);
  DrawSwatchOutline(LSwatchRect, Theme('border'), 0.8, 1.0);

  var LCopyRect := CopyButtonRect;

  D2D.DrawTextRect(
    Rect(LSwatchRect.Right + Sc(6), LPreviewTop, LCopyRect.Left - Sc(4), LPreviewRow.Bottom),
    CurrentHex, taLeftJustify, Theme('text'));

  { 값 복사 버튼 — 마우스를 올렸을 때만 배경을 깔아 평소에는 조용히 있게 한다. }
  if FCopyHover then
  begin
    D2D.FillRoundRect(LCopyRect, MulDiv(CSwatchRadius, CurrentPPI, 96), Theme('button.hover'));
  end;

  { 방금 복사했으면 체크로 바꿔 알린다. }
  var LCopyIcon := 'edit-copy';
  var LCopyColor := Theme('text.secondary');
  if FCopied then
  begin
    LCopyIcon := 'check';
    LCopyColor := Theme('status.success');
  end
  else
  if FCopyHover then
  begin
    LCopyColor := Theme('text');
  end;

  var LCopyIconSize := MulDiv(CCopyIconSize, CurrentPPI, 96);
  SvgIcons.Draw(LCopyIcon, D2D,
    (LCopyRect.Left + LCopyRect.Right - LCopyIconSize) div 2,
    (LCopyRect.Top + LCopyRect.Bottom - LCopyIconSize) div 2,
    LCopyIconSize, LCopyColor);
end;

function TColorPalette.UIARole: TUIARole;
begin
  Result := urList;
end;

function TColorPalette.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TColorPalette.UIAValue: string;
begin
  Result := '';
end;

function TColorPalette.UIASelectionKey: NativeInt;
begin
  { 고른 색 자체가 키다(TColor 는 Integer). }
  Result := FSelected;
end;

function TColorPalette.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TColorPalette.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TColorPalette.UIAInvoke;
begin
  // 팔레트 루트는 Invoke 대상 아님(no-op).
end;

function TColorPalette.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TColorPalette.UIAToggle;
begin
  // no-op.
end;

function TColorPalette.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TColorPalette.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TColorPalette.UIAElements: TUIAElements;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 색 스와치 그리드를 값복사 스냅샷으로 반환한다.
  SetLength(Result, Length(FColors));
  for var I := 0 to Length(FColors) - 1 do
  begin
    var LRgb := ColorToRGB(FColors[I]);
    var LTopLeft := ClientToScreen(SwatchRect(I).TopLeft);
    var LBotRight := ClientToScreen(SwatchRect(I).BottomRight);

    var LElement := Default(TUIAElement);
    LElement.Id := I;
    LElement.Role := urListItem;
    LElement.Name := Format('#%.2X%.2X%.2X', [GetRValue(LRgb), GetGValue(LRgb), GetBValue(LRgb)]);
    LElement.Value := '';
    LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
    LElement.Patterns := [upSelectionItem, upInvoke];
    LElement.Row := -1;
    LElement.Col := -1;
    LElement.Selected := (FColors[I] = FSelected);
    LElement.Checked := False;
    LElement.Enabled := True;
    LElement.Level := -1;
    LElement.ParentId := -1;

    Result[I] := LElement;
  end;
end;

procedure TColorPalette.UIAElementInvoke(const AId: Integer);
begin
  // 항목 활성화 = 색 선택(스와치 클릭과 동일 경로).
  if (AId >= 0) and (AId < Length(FColors)) then
  begin
    DoPick(FColors[AId]);
  end;
end;

procedure TColorPalette.UIAElementSelect(const AId: Integer);
begin
  // 항목 선택 = 색 선택.
  UIAElementInvoke(AId);
end;

procedure TColorPalette.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 스와치 항목은 확장/축소 개념 없음(no-op).
end;

function TColorPalette.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TColorPalette.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TColorPalette.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 항목 없음(no-op).
end;

function TColorPalette.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TColorPalette.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TColorPalette.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TColorPalette.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TColorButton'}

{ 알려진 VCL 색이면 'clRed' 같은 식별자를, 아니면 빈 문자열을 돌려준다. }
function KnownColorIdent(AColor: TColor): string;
begin
  Result := ColorToString(AColor);

  // ColorToString 은 미지의 색이면 '$00BBGGRR' 를 돌려준다 — 이름이 아니다.
  if Result.StartsWith('$') then
  begin
    Result := '';
  end;
end;

{ 사람이 읽는 색 이름. 'clRed' → 'Red'. 알려지지 않은 색이면 빈 문자열. }
function ColorDisplayName(AColor: TColor): string;
begin
  Result := KnownColorIdent(AColor);
  if Result.StartsWith('cl') then
  begin
    Result := Result.Substring(2);
  end;
end;

{ 웹 표기 #RRGGBB. }
function ColorWebHex(AColor: TColor): string;
begin
  var LRGB := ColorToRGB(AColor);
  Result := Format('#%.2X%.2X%.2X', [GetRValue(LRGB), GetGValue(LRGB), GetBValue(LRGB)]);
end;

procedure TColorButton.KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc);
begin
  AAdd(VK_F4, SLangDef('fieldkey.colors', '색상표'));
end;

function TColorButton.TakesEntry: Boolean;
begin
  Result := True;
end;

function TColorButton.GetColorText: string;
begin
  case FTextMode of
    ctmHex:
      Result := ColorWebHex(FColor);

    ctmName:
      begin
        Result := ColorDisplayName(FColor);
        // 이름을 모르면 헥스로 대체한다 — 빈 칸을 보여 주는 것보다 낫다.
        if Result = '' then
        begin
          Result := ColorWebHex(FColor);
        end;
      end;
  else
    begin
      Result := ColorDisplayName(FColor);
      if Result = '' then
      begin
        Result := ColorWebHex(FColor);
      end;
    end;
  end;
end;

procedure TColorButton.SetTextMode(AValue: TColorTextMode);
begin
  if FTextMode <> AValue then
  begin
    FTextMode := AValue;
    Invalidate;
  end;
end;

procedure TColorButton.CopyToClipboard(AFormat: TColorCopyFormat);
begin
  var LText: string;

  if AFormat = ccfDelphi then
  begin
    // ColorToString 이 알려진 색은 식별자, 그 외는 $00BBGGRR 를 준다 — 둘 다 Delphi 표기다.
    LText := ColorToString(FColor);
  end
  else
  begin
    LText := ColorWebHex(FColor);
  end;

  Clipboard.AsText := LText;
end;

constructor TColorButton.Create(AOwner: TComponent);
begin
  inherited;

  FColor := clRed;
  FShowText := True;
  FTextMode := ctmAuto;
  Width := 120;
  Height := 28;
end;

destructor TColorButton.Destroy;
begin
  { ShowPalette 모달 루프(ShowAt) 도중 소비자가 OnChange 에서 이 버튼을 담은 아이템을
    제거해 본체가 파괴되면, 스택의 생존 플래그를 꺼서 DoClick 복귀 후 freed Self
    (FOnClick 등) 를 만지지 않도록 한다. Vcl.ButtonEdit 의 TDropdownEdit 패턴과 동일. }
  if FAliveFlag <> nil then
  begin
    FAliveFlag^ := False;
  end;

  inherited;
end;

procedure TColorButton.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Invalidate;
    { 주의: 색을 고르면 값이 바뀌지만 포커스는 단추에 그대로다. }
    var LUIANew := UIAValue;
    NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LUIANew);
    FUIAValueLast := LUIANew;
    if Assigned(FOnChange) then
      FOnChange(Self);
  end;
end;

procedure TColorButton.SetSwatchShape(AValue: TColorSwatchShape);
begin
  if FSwatchShape = AValue then
  begin
    Exit;
  end;

  FSwatchShape := AValue;
  Invalidate;
end;

procedure TColorButton.SetShowText(AValue: Boolean);
begin
  if FShowText <> AValue then
  begin
    FShowText := AValue;
    Invalidate;
  end;
end;

procedure TColorButton.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if ((AKey = VK_F4) and (AShift * [ssShift, ssCtrl, ssAlt] = [])) or
    ((AKey = VK_DOWN) and (AShift * [ssShift, ssCtrl, ssAlt] = [ssAlt])) then
  begin
    AKey := 0;
    DoClick;
  end;
end;

procedure TColorButton.DoClick;
begin
  { 마우스 클릭 + Space/Enter 모두 베이스(TButtonControl)가 DoClick 으로 통일 디스패치.
    ShowPalette 는 자체 모달 루프(ShowAt)를 돈다. 그 도중 OnPick → SetColor → OnChange 로
    소비자가 이 버튼을 담은 아이템을 제거하면 본체(Self)가 파괴될 수 있으므로, 복귀 후
    inherited(FOnClick 발화)가 freed Self 를 만지지 않도록 스택 생존 플래그로 보호한다.
    재진입(중첩 호출) 대비 이전 플래그를 저장/복원한다. }
  var LPrevFlag := FAliveFlag;
  var LAlive := True;
  FAliveFlag := @LAlive;
  try
    ShowPalette;
  finally
    if LAlive then
    begin
      FAliveFlag := LPrevFlag;
    end;
  end;

  if LAlive then
  begin
    inherited;
  end;
end;

procedure TColorButton.ShowPalette;
var
  LPalette: TColorPalette;
  LPopup: TPopupControl;
begin
  LPalette := TColorPalette.Create(nil);
  try
    LPalette.Selected := FColor;
    LPalette.SwatchShape := FSwatchShape;

    // 주의: 팝업을 만들기 <b>전에</b> 팔레트를 이 단추의 배율로 맞춘다 — 안 맞추면 팝업의 오른쪽·아래가
    //   잘린다. 부모 없이 만든 팔레트는 96DPI 크기로 재어지고, 팝업은 그 크기로 만들어진 뒤 띄울 때
    //   모니터 배율로 바뀌는데 — 팔레트는 새 배율로 크게 그리고 창 크기는 따라오지 않는다. 먼저 맞춰 두면
    //   팝업이 처음부터 그 배율·크기로 서고, 띄울 때의 맞추기는 같은 배율이라 아무것도 하지 않는다.
    LPalette.ScaleForPPI(CurrentPPI);

    LPopup := TPopupControl.CreatePopup(LPalette);
    try
      LPalette.OnPick := MapEvent(LPalette,
        procedure(ASender: TObject; AColor: TColor)
        begin
          Color := AColor;
          LPopup.ClosePopup;
        end);

      LPalette.OnPreview := MapEvent(LPalette,
        procedure(ASender: TObject; AColor: TColor)
        begin
          { 팝업을 닫지 않고 색만 반영 (라이브 미리보기) }
          Color := AColor;
        end);

      var LPt := ClientToScreen(Point(0, Height + Sc(2)));
      LPopup.AnchorHeight := Height + 2 * Sc(2);
      LPopup.Opener := Self;   { 이 컨트롤의 창 안에 띄운다 }
      LPopup.OnTake :=
        procedure
        begin
          if (LPalette.FKeyIndex >= 0) and (LPalette.FKeyIndex <= High(LPalette.FColors)) then
          begin
            LPalette.DoPick(LPalette.FColors[LPalette.FKeyIndex]);
          end;
        end;
      LPopup.ShowAt(LPt.X, LPt.Y);
    finally
      { 팝업 해제 전에 콘텐츠를 분리한다. 분리하지 않고 LPopup.Free 를 호출하면
        외부 클릭으로 폼이 파괴될 때 자식 컨트롤(D2D 핸들 보유)의 해제 순서가
        꼬여 AV 가 발생한다. Vcl.Bar/Vcl.Grid 의 팝업 사용 패턴과 동일. }
      LPalette.Parent := nil;
      LPalette.OnPick := nil;
      LPalette.OnPreview := nil;
      LPopup.Free;
    end;
  finally
    LPalette.Free;
  end;
end;

function TColorButton.SetDisplayText(const AValue: string): Boolean;
begin
  // 그리는 글자는 현재 색에서 나온다 — 조상처럼 받은 척하지 않는다.
  Result := False;
end;

procedure TColorButton.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다. }
  D2D.Clear(ParentBgColor);

  { 상태 산정 — 비활성 > 호버 > 포커스 > 일반 }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if Hot then
  begin
    LState := ssHover;
  end
  else
  if Focused then
  begin
    LState := ssFocus;
  end;

  var LStyle := ResolvedStyle(LState);

  { backdrop — 둥근 모서리 바깥(미지정이면 Theme('bg') = 회귀 0) }
  D2D.Clear(Theme('bg'));

  var LBg := Theme('button.bg');
  if Hot then
    LBg := Theme('button.hover');

  { box 배경/테두리 — 스타일 지정 시 교체(미지정이면 기존 색). radius 스타일 적용. }
  var LRadius := PickInt(LStyle.Radius, 5);
  var LBoxBg: TColor;
  if ResolveStyleColor(LStyle.Bg, LBg, LBoxBg) then
  begin
    D2D.FillRoundRect(ClientRect, LRadius, LBoxBg);
  end;

  var LBorderCol: TColor;
  if ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderCol) then
  begin
    D2D.DrawRoundRectOutline(ClientRect, LRadius, LBorderCol, 0.6);
  end;

  { 색 스와치 — 선택된 색 데이터이므로 스타일 미적용 }
  { 원형일 때는 가로로 긴 22x16 이 타원이 되어 어색하다 — 정사각으로 잡는다.
    아래 텍스트 X 가 LSwatch.Right 기준이라 폭이 줄면 글자도 따라 붙는다. }
  { 주의: 스와치 치수·여백은 96DPI 논리값이다 — 고배율에서 스와치만 작게 남지 않게 올린다. }
  var LSwatchW := Sc(22);
  if FSwatchShape = cssCircle then
  begin
    LSwatchW := Sc(16);
  end;

  var LSwatchSide := Sc(16);
  var LSwatch := Rect(Sc(8), (Height - LSwatchSide) div 2, Sc(8) + LSwatchW, (Height - LSwatchSide) div 2 + LSwatchSide);

  case FSwatchShape of
    cssSquare:
      begin
        D2D.FillRect(LSwatch, FColor);
        D2D.DrawRect(LSwatch, Theme('border'), 0.8);
      end;

    cssCircle:
      begin
        D2D.FillEllipse(LSwatch, FColor);
        D2D.DrawEllipse(LSwatch, Theme('border'), 0.8);
      end;

    else  // cssRounded
      begin
        D2D.FillRoundRect(LSwatch, Sc(3), FColor);
        D2D.DrawRoundRectOutline(LSwatch, Sc(3), Theme('border'), 0.8);
      end;
  end;

  { 헥스 텍스트 — 폰트/색 스타일 적용(미지정 시 기존 유지) }
  if FShowText then
  begin
    var LTextX := LSwatch.Right + Sc(8);
    var LHex := GetColorText;

    StyleApplyFont(LStyle);

    var LTextDraw: Boolean;
    var LTextCol := StyleTextColor(LStyle, Theme('button.fg'), LTextDraw);
    if LTextDraw then
    begin
      D2D.DrawTextRect(Rect(LTextX, 0, Width - Sc(24), Height), LHex, taLeftJustify, LTextCol);
    end;
  end;

  { 드롭다운 화살표 }
  DrawDropChevron(D2D, ClientRect, Theme('text.secondary'), FCurrentPPI);

  { 포커스 — 배경이 회색(button.bg)이라 accent 테두리가 묻히지 않는다 }
  if Focused then
    { 포커스 링은 외곽 테두리보다 1px(논리) 크게 — 겹쳐 보이지 않게 한다 }
    D2D.DrawRoundRectOutline(ClientRect,
      ControlRadius(-1, FCurrentPPI) + MulDiv(1, FCurrentPPI, 96), Theme('accent'), 1.5);
end;

function TColorButton.UIARole: TUIARole;
begin
  Result := urButton;
end;

function TColorButton.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TColorButton.UIAValue: string;
begin
  { 주의: 화면에 보이는 텍스트와 <b>같은 값</b>을 준다(TextMode 반영).
    사용자가 'Red' 를 보고 있는데 스크린 리더가 '#FF0000' 을 읽으면 같은 화면을 다르게
    설명하게 된다. }
  Result := GetColorText;
end;

function TColorButton.UIAPatterns: TUIAPatterns;
begin
  // UIAValue 가 현재 색상 hex 를 반환하므로 upValue 도 광고(읽기전용, UIAReadOnly=True).
  Result := [upInvoke, upValue];
end;

function TColorButton.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TColorButton.UIAInvoke;
begin
  // ShowPalette(DoClick 경유)는 자체 모달 루프(ShowAt)로 팝업이 닫힐 때까지 반환하지
  // 않는다. UIA 패턴 메서드는 RunMain(TThread.Synchronize) 컨텍스트에서 호출되므로
  // 직접 호출하면 UIA 클라이언트 스레드가 hang 된다. Vcl.Bar 툴바/메뉴바와 동일하게
  // PostMessage 로 메인 스레드에 지연 위임하고 즉시 반환한다.
  if Enabled and HandleAllocated then
  begin
    PostMessage(Handle, CM_SCUIA_INVOKE, 0, 0);
  end;
end;

procedure TColorButton.CMSCUIAInvoke(var AMsg: TMessage);
begin
  // UIAInvoke 가 PostMessage 로 위임한 지연 클릭(메인 스레드에서 실행).
  // ShowPalette 의 모달 루프는 메인 스레드 소유이므로 UIA 호출 스레드와 무관하다.
  if Enabled then
  begin
    DoClick;
  end;
end;

function TColorButton.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TColorButton.UIAToggle;
begin
  // Toggle 패턴 미지원(Invoke 로 노출) — 무동작.
end;

function TColorButton.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TColorButton.UIASetValue(const AValue: string);
begin
  // upValue 는 읽기전용(UIAReadOnly=True)으로 광고 — 값 변경은 팔레트(Invoke)로만 가능, 무동작.
end;

function TColorButton.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TColorButton.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TColorButton.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TColorButton.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TColorButton.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TColorButton.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TColorButton.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TColorButton.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TColorButton.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TColorButton.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TColorButton.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TColorPalette (키보드)'}
procedure TColorPalette.SetKeyIndex(AIndex: Integer);
begin
  if Length(FColors) = 0 then
  begin
    Exit;
  end;

  { 끝에서 순환하지 않는다 — 되감기면 지금 어디인지 놓친다. }
  var LNew := AIndex;
  if LNew < 0 then
  begin
    LNew := 0;
  end;

  if LNew > High(FColors) then
  begin
    LNew := High(FColors);
  end;

  if FKeyIndex = LNew then
  begin
    Exit;
  end;

  FKeyIndex := LNew;
  Invalidate;
end;

procedure TColorPalette.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if Length(FColors) = 0 then
  begin
    inherited KeyDown(AKey, AShift);
    Exit;
  end;

  { 아직 아무 데도 앉지 않았으면 첫 칸부터 — 키보드로 처음 들어왔을 때 기준이 필요하다. }
  var LCur := FKeyIndex;
  if LCur < 0 then
  begin
    LCur := 0;
  end;

  case AKey of
    VK_LEFT:
    begin
      SetKeyIndex(LCur - 1);
      AKey := 0;
    end;

    VK_RIGHT:
    begin
      SetKeyIndex(LCur + 1);
      AKey := 0;
    end;

    VK_UP:
    begin
      SetKeyIndex(LCur - FCols);
      AKey := 0;
    end;

    VK_DOWN:
    begin
      SetKeyIndex(LCur + FCols);
      AKey := 0;
    end;

    VK_HOME:
    begin
      SetKeyIndex(0);
      AKey := 0;
    end;

    VK_END:
    begin
      SetKeyIndex(High(FColors));
      AKey := 0;
    end;

    VK_RETURN, VK_SPACE:
    begin
      if (FKeyIndex >= 0) and (FKeyIndex <= High(FColors)) then
      begin
        { 마우스로 고른 것과 같은 경로를 탄다. }
        DoPick(FColors[FKeyIndex]);
      end;

      AKey := 0;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TColorPalette.DoEnter;
begin
  inherited DoEnter;

  Invalidate;
end;

procedure TColorPalette.DoExit;
begin
  { 포커스가 없는데 표시가 남아 있으면 지금 어디에 입력이 가는지 잘못 알려 준다. }
  FKeyIndex := -1;
  Invalidate;

  inherited DoExit;
end;

procedure TColorPalette.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  AMessage.Result := AMessage.Result or DLGC_WANTARROWS;
end;
{$ENDREGION}

end.
