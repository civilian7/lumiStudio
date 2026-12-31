/// <summary>
///   Field container of an input form. The form file only says what there is (label text, input controls, order);
///   where and how big to place them is decided by <see cref="TFieldPanel"/>.
/// </summary>
/// <remarks>
///   <para>A field (<see cref="TFieldBox"/>) is one label and one or more controls, a section
///   (<see cref="TFieldHeading"/>) is one title line. Margins, line spacing and input height are in one place,
///   <see cref="FieldMetrics"/>.</para>
///   <para>Warning: layout collects the changes and happens once - hiding and showing dozens of fields happens once
///   right before the window is drawn (or right before the form is shown). If code must read positions right after
///   changing them, call <see cref="TFieldPanel.UpdateLayout"/>. Nothing is moved during painting (repainting would
///   never end).</para>
/// </remarks>
unit Vcl.FieldPanel;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Container,
  Vcl.ScrollControl,
  Vcl.Labels,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.FormFile;
{$ENDREGION}

type
  /// <summary>Width of a field.</summary>
  TFieldSize = (
    /// <summary>Width of one column (half a line with two columns).</summary>
    fsHalf,
    /// <summary>A whole line.</summary>
    fsFull,
    /// <summary>Takes the place of one column but the input is short (<c>FieldMetrics.ShortWidth</c>) - postal code,
/// quantity.</summary>
    fsShort
  );

  /// <summary>Common sizes of field layout. All are 96 DPI logical values.</summary>
  /// <remarks>
  ///   Modify the one global <see cref="FieldMetrics"/> at app startup. Changing values also lays out the panels
  ///   already shown again.
  /// </remarks>
  TFieldMetrics = class
  private
    FButtonHeight: Integer;
    FColumnGap: Integer;
    FControlGap: Integer;
    FGroupGap: Integer;
    FInputHeight: Integer;
    FLabelGap: Integer;
    FMinInputWidth: Integer;
    FPadding: Integer;
    FRowPitch: Integer;
    FShortWidth: Integer;
    FRevision: Integer;
    FShowRequiredMark: Boolean;
    procedure Changed;
    procedure SetMetric(var AField: Integer; AValue: Integer);
    procedure SetShowRequiredMark(AValue: Boolean);
    procedure SetButtonHeight(AValue: Integer);
    procedure SetColumnGap(AValue: Integer);
    procedure SetControlGap(AValue: Integer);
    procedure SetGroupGap(AValue: Integer);
    procedure SetInputHeight(AValue: Integer);
    procedure SetLabelGap(AValue: Integer);
    procedure SetMinInputWidth(AValue: Integer);
    procedure SetPadding(AValue: Integer);
    procedure SetRowPitch(AValue: Integer);
    procedure SetShortWidth(AValue: Integer);
  public
    constructor Create;
    /// <summary>Margin around the panel (16).</summary>
    property Padding: Integer read FPadding write SetPadding;
    /// <summary>From the top of one line to the top of the next (32).</summary>
    property RowPitch: Integer read FRowPitch write SetRowPitch;
    /// <summary>Input height (24). A button in the same field as an input also has this height.</summary>
    property InputHeight: Integer read FInputHeight write SetInputHeight;
    /// <summary>Button height of a field with only buttons (28).</summary>
    property ButtonHeight: Integer read FButtonHeight write SetButtonHeight;
    /// <summary>Extra gap above a section title (12).</summary>
    property GroupGap: Integer read FGroupGap write SetGroupGap;
    /// <summary>Between columns (24).</summary>
    property ColumnGap: Integer read FColumnGap write SetColumnGap;
    /// <summary>Between label and input (8).</summary>
    property LabelGap: Integer read FLabelGap write SetLabelGap;
    /// <summary>Between controls within one field (8).</summary>
    property ControlGap: Integer read FControlGap write SetControlGap;
    /// <summary>Input width of an <c>fsShort</c> field (96).</summary>
    property ShortWidth: Integer read FShortWidth write SetShortWidth;
    /// <summary>Minimum width of a field without the label (120). When narrower than this the panel changes to one
/// column.</summary>
    property MinInputWidth: Integer read FMinInputWidth write SetMinInputWidth;
    /// <summary>
    ///   Shows an asterisk next to the label of a required field (<c>Required</c>) (default True). When off the
    ///   asterisk space is removed too and only the input's border color remains - some people cannot tell by color
    ///   alone. Screen readers are told it is required either way.
    /// </summary>
    property ShowRequiredMark: Boolean read FShowRequiredMark write SetShowRequiredMark;
    /// <summary>Increases every time a value changes.</summary>
    property Revision: Integer read FRevision;
  end;

  TFieldPanel = class;

  /// <summary>The field's label. The field creates and owns it, and it does not appear in the form file.</summary>
  TFieldLabel = class(TCustomLabel)
  public
    { a click on it is the field's: the designer selects the field }
    function HitTestVisible: Boolean; override;
  end;

  /// <summary>A field of a <c>TFieldPanel</c>: <c>Caption</c> is its label, the controls inside share its width, <c>Size</c> says how wide the field is.</summary>
  /// <remarks>
  /// Field: one label and one or more controls.
  ///
  ///   Inputs share the remaining width equally; buttons, <c>TLabel</c> and check boxes take the width of their own
  ///   text. Hiding it hides the label too and pulls up what is below. If all controls inside are hidden, the field
  ///   counts as hidden.
  ///
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TFieldBox = class(TCustomContainer, IDesignCells, IDesignLayout, IUIALabelHost)
  private
    FBefore: Vcl.WinControls.TControl;
    FFillHeight: Boolean;
    FLabel: TFieldLabel;
    FLineCount: Integer;
    FNewRow: Boolean;
    FReserveText: string;
    FSize: TFieldSize;

    function  GetPanel: TFieldPanel;
    procedure LayoutWanted;
    procedure SetBefore(AValue: Vcl.WinControls.TControl);
    procedure SetFillHeight(AValue: Boolean);
    procedure SetLineCount(AValue: Integer);
    procedure SetNewRow(AValue: Boolean);
    procedure SetReserveText(const AValue: string);
    procedure SetSize(AValue: TFieldSize);

    { IDesignCells }
    procedure DesignPlaceChild(AChild: Vcl.Base.Controls.TControl; AX, AY: Integer);
    { IDesignLayout }
    function DesignAccepts(AClass: TClass): Boolean;
    function DesignSizeEdges(AControl: Vcl.Base.Controls.TControl): TAnchors;
  protected
    procedure CaptionChanged; override;
    procedure ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure LayoutChildren; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    function  PaintedBgColor: TColor; override;
    function  UIAName: string; override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>Whether this field appears on screen - False if hidden or all controls inside are hidden.</summary>
    function IsShown: Boolean;
    { IUIALabelHost }
    function UIALabelOf(AControl: Vcl.Base.Controls.TControl): string;
    /// <summary>The panel containing this field (nil if none).</summary>
    property Panel: TFieldPanel read GetPanel;
    /// <summary>The label the field created.</summary>
    property CaptionLabel: TFieldLabel read FLabel;
  published
    /// <summary>Label text. The <c>&amp;</c> key goes to the field's first input. If empty the label space is left blank
/// to keep the line aligned.</summary>
    property Caption;
    /// <summary>Width of the field (default <c>fsHalf</c>).</summary>
    property Size: TFieldSize read FSize write SetSize default fsHalf;
    /// <summary>Starts on a new line even if there is room next to the preceding field.</summary>
    property NewRow: Boolean read FNewRow write SetNewRow default False;
    /// <summary>Sets the height of a memo or table in rows. 0 means the control's default (memo 3 rows, list or table
/// 6 rows).</summary>
    property LineCount: Integer read FLineCount write SetLineCount default 0;
    /// <summary>
    ///   Width to reserve for text that changes at run time (the field's last <c>TLabel</c>), given as a sample text -
    ///   <c>"남음 0,000개"</c>. The preceding input width does not shift when the text changes, and it widens only
    ///   when longer than the sample.
    /// </summary>
    property ReserveText: string read FReserveText write SetReserveText;
    /// <summary>Takes the remaining height of the panel (when the panel's height is decided by the outside, not by the
/// content).</summary>
    property FillHeight: Boolean read FFillHeight write SetFillHeight default False;
    /// <summary>
    ///   Places it right before this field (or section) instead of in the written order. Used when an inherited form
    ///   inserts between the fields of the base form.
    /// </summary>
    property Before: Vcl.WinControls.TControl read FBefore write SetBefore;
    property Enabled;
    property Hint;
    property Visible;
  end;

  /// <summary>A section title in a <c>TFieldPanel</c>: <c>Caption</c>. Hidden by itself when all its fields are.</summary>
  [ComponentPlatforms(pfidWindows)]
  TFieldHeading = class(TCustomLabel, IDesignLayout)
  private
    FBefore: Vcl.WinControls.TControl;
    procedure SetBefore(AValue: Vcl.WinControls.TControl);
    { IDesignLayout }
    function DesignAccepts(AClass: TClass): Boolean;
    function DesignSizeEdges(AControl: Vcl.Base.Controls.TControl): TAnchors;
  protected
    procedure DoPaint; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>Title. If empty only the gap is kept.</summary>
    property Caption;
    property Visible;
    /// <summary>Same as <see cref="TFieldBox.Before"/>.</summary>
    property Before: Vcl.WinControls.TControl read FBefore write SetBefore;
  end;

  { a control in its field, as the arrangement works it out }
  TPlacedControl = record
    Control: Vcl.WinControls.TControl;
    Left, Top, Width, Height: Integer;
    Baseline: Integer;
    { takes a share of the width; may grow with the field }
    Shares, Tall: Boolean;
  end;

  { a field or a heading in the panel }
  TPlacedItem = record
    Item: Vcl.WinControls.TControl;
    Heading: Boolean;
    Row, Column, Span: Integer;
    Left, Top, Width, Height: Integer;
    LabelTop, LabelHeight, LabelBaseline: Integer;
    Controls: TArray<TPlacedControl>;
  end;

  { a row; Fills: how many of its fields take the height that is left (0 or 1 matter) }
  TPlacedRow = record
    Top, Height, Baseline: Integer;
    GapAbove: Integer;
    Fills: Boolean;
  end;

  /// <summary>An input form laid out by itself: put <c>TFieldBox</c> and <c>TFieldHeading</c> in it, without positions; <c>ColumnCount</c> and <c>LabelWidth</c> shape it.</summary>
  [ComponentPlatforms(pfidWindows)]
  TFieldPanel = class(TScrollControl, IDesignCells, IDesignLayout, IFormFileLayout, IAccessibleControl)
  private
    FArranging: Boolean;
    FColumnCount: Integer;
    FContentSignature: UInt64;
    { the sizes the arrangement was made for (what it changes itself) }
    FSizeSignature: UInt64;
    FFitForm: Boolean;
    { what the panel may be high at most in the fitted form, 0 without a limit }
    FFitHeight: Integer;
    { the height the form was given, without what the user added }
    FFormHeight: Integer;
    FFitted: Boolean;
    FLabelGroup: string;
    FLabelWidth: Integer;
    FLayoutCount: Integer;
    FLayoutWanted: Boolean;
    FNeededHeight: Integer;
    FOwnLabelWidth: Integer;
    FShownColumns: Integer;
    FShownLabelWidth: Integer;

    procedure SetColumnCount(AValue: Integer);
    procedure SetFitForm(AValue: Boolean);
    procedure SetLabelGroup(const AValue: string);
    procedure SetLabelWidth(AValue: Integer);

    procedure Arrange;
    procedure CheckContent;
    function  Signature: UInt64;
    function  SizeSignature: UInt64;
    function  MeasureLabels: Integer;
    function  LabelWidthWanted: Integer;
    function  Items: TArray<Vcl.WinControls.TControl>;
    function  ShownItems: TArray<TPlacedItem>;
    function  InputLineHeight: Integer;
    procedure MeasureField(var AItem: TPlacedItem; AInputLeft, AInputWidth, AInputsTogether: Integer);
    procedure FitFormTo(AHeight: Integer);
    function  RoomInForm(AForm: Vcl.WinForms.TCustomWinForm): Integer;
    procedure MoveInOrder(AItem, ANext: Vcl.WinControls.TControl);
    function  ItemAt(AX, AY: Integer): Vcl.WinControls.TControl;

    { IDesignCells }
    procedure DesignPlaceChild(AChild: Vcl.Base.Controls.TControl; AX, AY: Integer);
    { IDesignLayout }
    function DesignAccepts(AClass: TClass): Boolean;
    function DesignSizeEdges(AControl: Vcl.Base.Controls.TControl): TAnchors;
    { IFormFileLayout }
    function LayoutDecides(AComponent: TComponent; const AProperty: string): Boolean;
  protected
    procedure ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl); override;
    procedure DoAfterCreateWnd; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure FocusedInside(ATarget: Vcl.Base.Controls.TControl); override;
    procedure LayoutChildren; override;
    function  PaintedBgColor: TColor; override;
    function  ScrollStripBgColor: TColor; override;
    procedure Scrolled; override;
    procedure SetAutoSize(AValue: Boolean); override;
    function  SettleLayout: Boolean; override;

    // IAccessibleControl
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
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Performs the deferred layout now. Needed only to read positions right after changing them in
/// code.</summary>
    procedure UpdateLayout;
    /// <summary>Whether the content decides the panel height (<see cref="AutoSize"/> and not an alignment that sets the
/// height).</summary>
    function HeightFollows: Boolean;
    /// <summary>Height the content needs (at the last layout).</summary>
    property NeededHeight: Integer read FNeededHeight;
    /// <summary>Label width in use now.</summary>
    property ShownLabelWidth: Integer read FShownLabelWidth;
    /// <summary>Number of columns laid out now - 1, unlike <see cref="ColumnCount"/>, if the width is not enough.</summary>
    property ShownColumns: Integer read FShownColumns;
    /// <summary>Number of layouts so far (for tests and diagnostics).</summary>
    property LayoutCount: Integer read FLayoutCount;
  published
    property Align;
    property AlignWithMargins;
    /// <summary>The height follows the content (default). With <c>alClient</c>, <c>alLeft</c> or <c>alRight</c> the
/// outside decides the height.</summary>
    property AutoSize default True;
    /// <summary>Number of columns (default 2). Becomes one column by itself when fields get too narrow.</summary>
    property ColumnCount: Integer read FColumnCount write SetColumnCount default 2;
    property Enabled;
    /// <summary>The form's height follows the content too (default False).</summary>
    /// <remarks>
    ///   The height of things aligned with it, such as a button bar, is kept; when it would grow past the work area it
    ///   stops there and the panel scrolls. In a resizable form, the amount the user enlarged or shrank it is kept
    ///   even when the content changes.
    /// </remarks>
    property FitForm: Boolean read FFitForm write SetFitForm default False;
    /// <summary>Panels with the same name in the same form match their label width.</summary>
    property LabelGroup: string read FLabelGroup write SetLabelGroup;
    /// <summary>Label width. 0 (default) fits the longest label among the visible fields.</summary>
    property LabelWidth: Integer read FLabelWidth write SetLabelWidth default 0;
    property Margins;
    property Visible;
  end;

/// <summary>Common sizes of field layout. Modify once at app startup: <c>FieldMetrics.RowPitch := 30</c>.</summary>
function FieldMetrics: TFieldMetrics;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.TypInfo,
  Vcl.Buttons,
  Vcl.ButtonEdit,
  Vcl.CheckControls,
  Vcl.DateTimePicker,
  Vcl.WinXCtrls,
  Vcl.StyleBridge,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

const
  { an input in a field is never narrower; one with a list or a calendar has its button beside some 80 for the text }
  LEAST_SHARE = 64;
  LEAST_DROP_SHARE = 104;
  { What a label leaves empty beside its text (Vcl.Labels). The text stands at the edge, so the label reaches out }
  LABEL_PAD = 4;
  { a control this high or lower is a line of input; a higher one keeps its height }
  LINE_CONTROL_HEIGHT = 40;
  MEMO_LINES = 3;
  LIST_LINES = 6;

type
  TScreenControl = Vcl.WinControls.TControl;
  TBaseControl = Vcl.Base.Controls.TControl;
  TBaseAccess = class(TBaseControl);
  TWindowAccess = class(Vcl.Base.Controls.TWinControl);
  TSurfaceAccess = class(TCustomWinControl);
  TLabelAccess = class(TCustomLabel);

var
  Metrics: TFieldMetrics;
  { every panel there is: told when the metrics change }
  Panels: TList;

function FieldMetrics: TFieldMetrics;
begin
  Result := Metrics;
end;

{$REGION 'measures of a control'}

procedure Mix(var AHash: UInt64; AValue: UInt64);
begin
  {$PUSH}{$Q-}{$R-}
  AHash := (AHash xor AValue) * UInt64($100000001B3);
  AHash := AHash xor (AHash shr 29);
  {$POP}
end;

procedure MixText(var AHash: UInt64; const AText: string);
begin
  Mix(AHash, Length(AText));
  for var Character in AText do
    Mix(AHash, Ord(Character));
end;

function IsRequired(AControl: TBaseControl): Boolean;
begin
  var Info := GetPropInfo(AControl, 'Required');
  Result := Assigned(Info) and (Info^.PropType^.Kind = tkBool) and (GetOrdProp(AControl, Info) <> 0);
end;

{ its own caption tells what it is: as wide as that }
function HasOwnCaption(AControl: TBaseControl): Boolean;
begin
  Result := (AControl is TButtonControl) or (AControl is TCustomSpeedButton) or (AControl is TCustomLabel);
end;

function WrapsText(AControl: TBaseControl): Boolean;
begin
  Result := (AControl is TCustomLabel) and TLabelAccess(AControl).WordWrap;
end;

{ a share of the width that is left; the others are as wide as what they show }
function SharesWidth(AControl: TBaseControl): Boolean;
begin
  Result := WrapsText(AControl) or not (HasOwnCaption(AControl) or (AControl is TSwitch) or (AControl is TGraphicControl));
end;

function LeastShare(AControl: TBaseControl): Integer;
begin
  Result := if (AControl is TDropdownEdit) or (AControl is TDateTimePicker) then LEAST_DROP_SHARE else LEAST_SHARE;
end;

function OwnWidth(AControl: TScreenControl): Integer;
begin
  if AControl is TCustomButton then
    Result := TCustomButton(AControl).PreferredWidth
  else if AControl is TCustomSpeedButton then
    Result := TCustomSpeedButton(AControl).PreferredWidth
  else if AControl is TCustomCheckBox then
    Result := TCustomCheckBox(AControl).PreferredWidth
  else if AControl is TRadioButton then
    Result := TRadioButton(AControl).PreferredWidth
  else if AControl is TCustomLabel then
  begin
    var Shown := TLabelAccess(AControl);
    Result := D2DMeasureTextWidth(Shown.Font, Shown.MeasureCaption, Shown.CurrentPPI) + Shown.AutoSizePadWidth - 2 * LABEL_PAD;
  end
  else
    Result := AControl.Width;
end;

{ the line of text a control's font makes: its height, and where the baseline is in a line AHeight high }
procedure TextLineOf(AControl: TBaseControl; AHeight: Integer; out ALineHeight, ABaseline: Integer);
begin
  ALineHeight := 0;
  ABaseline := -1;
  if not (AControl is TCustomWinControl) then
    Exit;

  var Shown := TSurfaceAccess(AControl);
  var Measured, Baseline: Single;
  var Canvas := MeasureBegin(96);
  try
    Canvas.SetFont(Shown.Font.Name, Shown.Font.Size, TFontStyle.fsBold in Shown.Font.Style, TFontStyle.fsItalic in Shown.Font.Style);
    Canvas.MeasureTextLine(Measured, Baseline);
  finally
    MeasureEnd;
  end;
  if Measured <= 0 then
    Exit;

  ALineHeight := Ceil(Measured);
  { the line in the middle, where the control draws it: the inputs round it up to whole pixels }
  ABaseline := Round(if HasOwnCaption(AControl) then (AHeight - Measured) / 2 + Baseline else
    (AHeight - ALineHeight) div 2 + Baseline);
end;

{ its own, for the last label in its field at least that of the field's ReserveText }
function WidthInField(AControl: TScreenControl): Integer;
begin
  Result := OwnWidth(AControl);
  if not (AControl is TCustomLabel) or not (AControl.Parent is TFieldBox) or (TFieldBox(AControl.Parent).ReserveText = '') then
    Exit;

  var Box := TFieldBox(AControl.Parent);
  for var I := Box.ControlCount - 1 downto 0 do
    if (Box.Controls[I] is TCustomLabel) and (Box.Controls[I] <> Box.CaptionLabel) and Box.Controls[I].OwnVisible then
    begin
      if Box.Controls[I] = AControl then
      begin
        var Shown := TLabelAccess(AControl);
        Result := Max(Result, D2DMeasureTextWidth(Shown.Font, Box.ReserveText, Shown.CurrentPPI) + Shown.AutoSizePadWidth -
          2 * LABEL_PAD);
      end;
      Exit;
    end;
end;

function LinesOf(AControl: TScreenControl; ACount: Integer): Integer;
begin
  var Lines: ILineSized;
  if Supports(AControl, ILineSized, Lines) then
    Exit(Lines.HeightForLines(if ACount > 0 then ACount else Lines.UsualLines));
  { one that has no lines: as high as that many rows of fields }
  if ACount > 0 then
    Exit(ACount * Metrics.RowPitch - (Metrics.RowPitch - Metrics.InputHeight));
  Result := AControl.Height;
end;

{$ENDREGION}

{$REGION 'TFieldMetrics'}

constructor TFieldMetrics.Create;
begin
  inherited;

  FPadding := 16;
  FRowPitch := 32;
  FInputHeight := 24;
  FButtonHeight := 28;
  FGroupGap := 12;
  FColumnGap := 24;
  FLabelGap := 8;
  FControlGap := 8;
  FShortWidth := 96;
  FMinInputWidth := 120;
  FShowRequiredMark := True;
end;

procedure TFieldMetrics.SetMetric(var AField: Integer; AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;
  if AField = AValue then
    Exit;

  AField := AValue;
  Changed;
end;

procedure TFieldMetrics.SetShowRequiredMark(AValue: Boolean);
begin
  if FShowRequiredMark <> AValue then
  begin
    FShowRequiredMark := AValue;
    Changed;
  end;
end;

procedure TFieldMetrics.Changed;
begin
  { the panels on screen see another revision before they are painted }
  Inc(FRevision);
  if Assigned(Panels) then
    for var I := 0 to Panels.Count - 1 do
      TFieldPanel(Panels[I]).Invalidate;
end;

procedure TFieldMetrics.SetButtonHeight(AValue: Integer);
begin
  SetMetric(FButtonHeight, AValue);
end;

procedure TFieldMetrics.SetColumnGap(AValue: Integer);
begin
  SetMetric(FColumnGap, AValue);
end;

procedure TFieldMetrics.SetControlGap(AValue: Integer);
begin
  SetMetric(FControlGap, AValue);
end;

procedure TFieldMetrics.SetGroupGap(AValue: Integer);
begin
  SetMetric(FGroupGap, AValue);
end;

procedure TFieldMetrics.SetInputHeight(AValue: Integer);
begin
  SetMetric(FInputHeight, AValue);
end;

procedure TFieldMetrics.SetLabelGap(AValue: Integer);
begin
  SetMetric(FLabelGap, AValue);
end;

procedure TFieldMetrics.SetMinInputWidth(AValue: Integer);
begin
  SetMetric(FMinInputWidth, AValue);
end;

procedure TFieldMetrics.SetPadding(AValue: Integer);
begin
  SetMetric(FPadding, AValue);
end;

procedure TFieldMetrics.SetRowPitch(AValue: Integer);
begin
  SetMetric(FRowPitch, AValue);
end;

procedure TFieldMetrics.SetShortWidth(AValue: Integer);
begin
  SetMetric(FShortWidth, AValue);
end;

{$ENDREGION}

{$REGION 'TFieldLabel'}

function TFieldLabel.HitTestVisible: Boolean;
begin
  Result := False;
end;

{$ENDREGION}

{$REGION 'TFieldBox'}

constructor TFieldBox.Create(AOwner: TComponent);
begin
  inherited;

  FLabel := TFieldLabel.Create(Self);
  FLabel.SetSubComponent(True);
  FLabel.AutoSize := False;
  FLabel.RequiredPosition := rpRightTop;
  FLabel.Parent := Self;

  Width := 240;
  Height := 24;
end;

function TFieldBox.GetPanel: TFieldPanel;
begin
  Result := if Parent is TFieldPanel then TFieldPanel(Parent) else nil;
end;

procedure TFieldBox.LayoutWanted;
begin
  var Holder := Panel;
  if Assigned(Holder) then
    Holder.LayoutChildren;
  Invalidate;
end;

{ the panel places what is in it too }
procedure TFieldBox.LayoutChildren;
begin
  var Holder := Panel;
  if Assigned(Holder) then
    Holder.LayoutChildren;
end;

procedure TFieldBox.ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl);
begin
  inherited;

  { a control that changed its size itself (its text, the density). In a designer it is being dragged }
  if (AChild <> FLabel) and not (csDesigning in ComponentState) then
    LayoutChildren;
end;

procedure TFieldBox.CaptionChanged;
begin
  inherited;

  if Assigned(FLabel) then
    FLabel.Caption := Caption;
  LayoutWanted;
end;

procedure TFieldBox.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { what is under it shows }
end;

{ nothing is painted: what is under it shows }
function TFieldBox.PaintedBgColor: TColor;
begin
  Result := ParentBgColor;
end;

procedure TFieldBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FBefore) then
    FBefore := nil;
end;

procedure TFieldBox.SetBefore(AValue: Vcl.WinControls.TControl);
begin
  if (FBefore = AValue) or (AValue = Self) then
    Exit;

  if Assigned(FBefore) then
    FBefore.RemoveFreeNotification(Self);
  FBefore := AValue;
  if Assigned(FBefore) then
    FBefore.FreeNotification(Self);
  LayoutWanted;
end;

procedure TFieldBox.SetFillHeight(AValue: Boolean);
begin
  if FFillHeight <> AValue then
  begin
    FFillHeight := AValue;
    LayoutWanted;
  end;
end;

procedure TFieldBox.SetLineCount(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FLineCount <> AValue then
  begin
    FLineCount := AValue;
    LayoutWanted;
  end;
end;

procedure TFieldBox.SetNewRow(AValue: Boolean);
begin
  if FNewRow <> AValue then
  begin
    FNewRow := AValue;
    LayoutWanted;
  end;
end;

procedure TFieldBox.SetReserveText(const AValue: string);
begin
  if FReserveText <> AValue then
  begin
    FReserveText := AValue;
    LayoutWanted;
  end;
end;

procedure TFieldBox.SetSize(AValue: TFieldSize);
begin
  if FSize <> AValue then
  begin
    FSize := AValue;
    LayoutWanted;
  end;
end;

function TFieldBox.IsShown: Boolean;
begin
  if not OwnVisible then
    Exit(False);

  var Holds := False;
  for var I := 0 to ControlCount - 1 do
    if Controls[I] <> FLabel then
    begin
      Holds := True;
      if Controls[I].OwnVisible then
        Exit(True);
    end;
  { an empty one (being designed) is there }
  Result := not Holds;
end;

function TFieldBox.UIAName: string;
begin
  Result := UIACaptionName(Caption);
end;

{ The first input is called what the label says. A further one the same with what tells it apart: its hint, the text
  shown while it is empty, else its number. One with a caption of its own says that. }
function TFieldBox.UIALabelOf(AControl: Vcl.Base.Controls.TControl): string;

  function TextOf(const AProperty: string): string;
  begin
    var Info := GetPropInfo(AControl, AProperty);
    Result := if Assigned(Info) and (Info^.PropType^.Kind in [tkUString, tkAString, tkLString, tkWString]) then
      string(GetStrProp(AControl, Info)).Trim else '';
  end;

begin
  Result := '';
  if (Caption = '') or (AControl = FLabel) or HasOwnCaption(AControl) then
    Exit;

  var Place := 0;
  for var I := 0 to ControlCount - 1 do
  begin
    if (Controls[I] <> FLabel) and Controls[I].OwnVisible and not HasOwnCaption(Controls[I]) then
      Inc(Place);
    if Controls[I] = AControl then
      Break;
  end;

  Result := UIACaptionName(Caption).TrimRight([':', '*', ' ']);
  if Place <= 1 then
    Exit;

  var Apart := TextOf('Hint');
  if Apart = '' then
    Apart := TextOf('TextHint');
  if Apart = '' then
    Apart := Place.ToString;
  Result := Result + ' ' + Apart;
end;

{ X tells where among the field's controls it goes }
procedure TFieldBox.DesignPlaceChild(AChild: Vcl.Base.Controls.TControl; AX, AY: Integer);
begin
  if AChild.Parent <> Self then
    Exit;

  if (AX >= 0) and (AY >= 0) then
  begin
    var Next: TScreenControl := nil;
    for var I := 0 to ControlCount - 1 do
      if (Controls[I] <> FLabel) and (Controls[I] <> AChild) and (AX < Controls[I].Left + Controls[I].Width div 2) then
      begin
        Next := Controls[I];
        Break;
      end;
    if Assigned(Panel) then
      Panel.MoveInOrder(AChild, Next);
  end;
  LayoutWanted;
end;

function TFieldBox.DesignAccepts(AClass: TClass): Boolean;
begin
  Result := not (AClass.InheritsFrom(TFieldBox) or AClass.InheritsFrom(TFieldHeading) or AClass.InheritsFrom(TFieldPanel));
end;

{ nothing in a field has a size to drag; its own is the panel's }
function TFieldBox.DesignSizeEdges(AControl: Vcl.Base.Controls.TControl): TAnchors;
begin
  Result := if (AControl = Self) and not Assigned(Panel) then [akLeft, akTop, akRight, akBottom] else [];
end;

{$ENDREGION}

{$REGION 'TFieldHeading'}

constructor TFieldHeading.Create(AOwner: TComponent);
begin
  inherited;

  AutoSize := False;
  Width := 240;
  Height := 24;
end;

procedure TFieldHeading.DoPaint;
const
  GAP = 8;
begin
  if (Caption = '') or not BeginD2DPaint then
    Exit;

  var LStyle := ResolvedStyle(if Enabled then ssNormal else ssDisabled);
  var LColor: TColor;
  if Enabled then
    KeepTextReadable(LStyle, ParentBgColor);
  ResolveStyleColor(LStyle.Fg, Theme(if Enabled then 'text' else 'text.secondary'), LColor);
  D2D.SetFont(PickStr(LStyle.FontName, Font.Name), PickInt(LStyle.FontSize, Font.Size), True, False);
  var LWidth := D2D.TextWidth(Caption);
  D2D.DrawTextRect(Rect(0, 0, Width, Height), Caption, taLeftJustify, LColor, 1.0, 0);

  { a thin line to the end of the row }
  var LLine: TColor;
  if (LWidth + GAP < Width) and ResolveStyleColor(LStyle.BorderColor, Theme('border'), LLine) then
    D2D.DrawHLine(LWidth + GAP, Width, Height div 2 + 1, LLine, 0.6, 1.0);
  D2D.EndDraw;
end;

procedure TFieldHeading.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FBefore) then
    FBefore := nil;
end;

procedure TFieldHeading.SetBefore(AValue: Vcl.WinControls.TControl);
begin
  if (FBefore = AValue) or (AValue = Self) then
    Exit;

  if Assigned(FBefore) then
    FBefore.RemoveFreeNotification(Self);
  FBefore := AValue;
  if Assigned(FBefore) then
    FBefore.FreeNotification(Self);
  if Assigned(Parent) then
    Parent.Realign;
  Invalidate;
end;

function TFieldHeading.DesignAccepts(AClass: TClass): Boolean;
begin
  Result := False;
end;

function TFieldHeading.DesignSizeEdges(AControl: Vcl.Base.Controls.TControl): TAnchors;
begin
  Result := if Parent is TFieldPanel then [] else [akLeft, akTop, akRight, akBottom];
end;

{$ENDREGION}

{$REGION 'TFieldPanel'}

constructor TFieldPanel.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csAcceptsControls];
  TabStop := False;
  FColumnCount := 2;
  FShownColumns := 2;
  FLayoutWanted := True;
  ScrollBarWindowed := True;
  ScrollBarVisible := sbvVertical;
  inherited SetAutoSize(True);
  Width := 480;
  Height := 105;

  FollowLayout(True);
  if not Assigned(Panels) then
    Panels := TList.Create;
  Panels.Add(Self);
end;

destructor TFieldPanel.Destroy;
begin
  FollowLayout(False);
  if Assigned(Panels) then
    Panels.Remove(Self);

  inherited;
end;

function TFieldPanel.HeightFollows: Boolean;
begin
  Result := AutoSize and (Align in [alNone, alTop, alBottom]);

  { empty in the designer: it stays as large as it was put, for the first field to be dropped on it }
  if Result and (csDesigning in ComponentState) and (ControlCount = 0) then
    Result := False;
end;

procedure TFieldPanel.SetAutoSize(AValue: Boolean);
begin
  inherited;

  LayoutChildren;
end;

procedure TFieldPanel.SetColumnCount(AValue: Integer);
begin
  AValue := Max(1, AValue);
  if FColumnCount <> AValue then
  begin
    FColumnCount := AValue;
    LayoutChildren;
    Invalidate;
  end;
end;

procedure TFieldPanel.SetFitForm(AValue: Boolean);
begin
  if FFitForm <> AValue then
  begin
    FFitForm := AValue;
    FFitted := False;
    LayoutChildren;
    Invalidate;
  end;
end;

procedure TFieldPanel.SetLabelGroup(const AValue: string);
begin
  if FLabelGroup <> AValue then
  begin
    FLabelGroup := AValue;
    LayoutChildren;
    Invalidate;
  end;
end;

procedure TFieldPanel.SetLabelWidth(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FLabelWidth <> AValue then
  begin
    FLabelWidth := AValue;
    LayoutChildren;
    Invalidate;
  end;
end;

{ only noted: laid out once, before the window is painted or shown (SettleLayout) }
procedure TFieldPanel.LayoutChildren;
begin
  if not FArranging then
    FLayoutWanted := True;
end;

procedure TFieldPanel.ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl);
begin
  inherited;

  if not FArranging and not (csDesigning in ComponentState) and not (AChild is TScrollStrip) then
    FLayoutWanted := True;
end;

procedure TFieldPanel.DoAfterCreateWnd;
begin
  inherited;

  { the scroll range is known from here on }
  LayoutChildren;
end;

procedure TFieldPanel.Scrolled;
begin
  if FArranging then
    Exit;

  FLayoutWanted := True;
  UpdateLayout;
end;

procedure TFieldPanel.UpdateLayout;
begin
  { with everything else that waits on the form: a panel of the same LabelGroup, one the form's height depends on }
  var Outermost: TBaseControl := Self;
  while Assigned(Outermost.Parent) do
    Outermost := Outermost.Parent;
  if Outermost is Vcl.Base.Controls.TWinControl then
    TWindowAccess(Outermost).SettleLayouts;
end;

function TFieldPanel.SettleLayout: Boolean;
begin
  Result := False;
  var Form := Vcl.Base.Controls.TWinControl(GetParentForm(Self, False));
  if Assigned(Form) and Assigned(Form.Designer) and Form.Designer.Dragging then
    Exit;
  if FArranging or (ComponentState * [csLoading, csReading, csDestroying] <> []) or not Assigned(Parent) then
    Exit;

  CheckContent;
  if LabelWidthWanted <> FShownLabelWidth then
    FLayoutWanted := True;
  if not FLayoutWanted then
    Exit;

  FArranging := True;
  try
    FLayoutWanted := False;
    Arrange;
    Inc(FLayoutCount);
    FSizeSignature := SizeSignature;
  finally
    FArranging := False;
  end;
  Result := True;
end;

{ What the arrangement depends on and nobody tells the panel about: the texts, fonts and marks of the controls in the
  fields, the metrics, the density, the style sheets. }
function TFieldPanel.Signature: UInt64;
begin
  Result := UInt64($CBF29CE484222325);
  Mix(Result, Metrics.Revision);
  Mix(Result, AuthoredStyleGeneration);
  Mix(Result, InputLineHeight);
  Mix(Result, Width);

  for var I := 0 to ControlCount - 1 do
  begin
    var Item := Controls[I];
    if Item is TScrollStrip then
      Continue;
    Mix(Result, NativeUInt(Item));
    Mix(Result, Ord(Item.OwnVisible));
    if Item is TFieldHeading then
    begin
      MixText(Result, Item.Caption);
      MixText(Result, TSurfaceAccess(Item).Font.Name);
      Mix(Result, UInt64(Int64(TSurfaceAccess(Item).Font.Size)));
      Continue;
    end;
    if not (Item is TFieldBox) then
      Continue;

    var Box := TFieldBox(Item);
    MixText(Result, Box.Caption);
    MixText(Result, Box.FReserveText);
    for var J := 0 to Box.ControlCount - 1 do
    begin
      var Inner := Box.Controls[J];
      { the panel's own work: whether it is shown and enabled follows from the others }
      if Inner = Box.FLabel then
      begin
        MixText(Result, Box.FLabel.Font.Name);
        Mix(Result, UInt64(Int64(Box.FLabel.Font.Size)));
        Continue;
      end;
      Mix(Result, NativeUInt(Inner));
      Mix(Result, Ord(Inner.OwnVisible) or (Ord(Inner.Enabled) shl 1));
      if Inner is TCustomWinControl then
      begin
        var InnerFont := TSurfaceAccess(Inner).Font;
        MixText(Result, InnerFont.Name);
        Mix(Result, UInt64(Int64(InnerFont.Size)) xor (UInt64(Byte(InnerFont.Style)) shl 40));
      end;
      if HasOwnCaption(Inner) then
        MixText(Result, Inner.Caption)
      else
        Mix(Result, Ord(IsRequired(Inner)));
    end;
  end;
end;

function TFieldPanel.SizeSignature: UInt64;
begin
  Result := 0;
  if not HeightFollows then
    Mix(Result, Height);
  if not FFitForm then
    Exit;

  var Form := GetParentForm(Self, False);
  if Assigned(Form) then
  begin
    Mix(Result, RoomInForm(Form));
    Mix(Result, Round(TBaseControl(Form).Height));
    { and what is beside the panel, up to the form }
    var Child: TBaseControl := Self;
    while (Child <> TBaseControl(Form)) and Assigned(Child.Parent) do
    begin
      for var I := 0 to Child.Parent.ChildCount - 1 do
      begin
        var Beside := Child.Parent.Children[I];
        if (Beside <> Child) and (Beside.Align <> alNone) and Beside.OwnVisible then
        begin
          Mix(Result, Ord(Beside.Align));
          if Beside.Align in [alTop, alBottom] then
            Mix(Result, Round(Beside.Height));
        end;
      end;
      Child := Child.Parent;
    end;
  end;
end;

procedure TFieldPanel.CheckContent;
begin
  var Content := Signature;
  if (Content = FContentSignature) and not FLayoutWanted then
  begin
    FLayoutWanted := SizeSignature <> FSizeSignature;
    Exit;
  end;

  FContentSignature := Content;
  FLayoutWanted := True;
  FOwnLabelWidth := MeasureLabels;
end;

{ the longest label of the fields that are shown }
function TFieldPanel.MeasureLabels: Integer;
begin
  Result := 0;
  for var Item in Items do
  begin
    if not (Item is TFieldBox) or not TFieldBox(Item).IsShown then
      Continue;

    var Box := TFieldBox(Item);
    var Needed := False;
    for var I := 0 to Box.ControlCount - 1 do
      if (Box.Controls[I] <> Box.FLabel) and Box.Controls[I].OwnVisible and IsRequired(Box.Controls[I]) then
        Needed := True;
    Box.FLabel.Required := Needed and Metrics.ShowRequiredMark;
    if Box.Caption <> '' then
      Result := Max(Result, OwnWidth(Box.FLabel));
  end;
end;

{ its own, or the widest of the panels of its group on this form }
function TFieldPanel.LabelWidthWanted: Integer;

  function OfGroup(AControl: TBaseControl): Integer;
  begin
    Result := 0;
    for var I := 0 to AControl.ChildCount - 1 do
    begin
      var Child := AControl.Children[I];
      if (Child is TFieldPanel) and SameText(TFieldPanel(Child).FLabelGroup, FLabelGroup) then
      begin
        var Other := TFieldPanel(Child);
        if Other <> Self then
          Other.CheckContent;
        Result := Max(Result, if Other.FLabelWidth > 0 then Other.FLabelWidth else Other.FOwnLabelWidth);
      end
      else if not (Child is TFieldBox) then
        Result := Max(Result, OfGroup(Child));
    end;
  end;

begin
  if FLabelWidth > 0 then
    Exit(FLabelWidth);

  Result := FOwnLabelWidth;
  if FLabelGroup <> '' then
  begin
    var Form := GetParentForm(Self, False);
    if Assigned(Form) then
      Result := Max(Result, OfGroup(Form));
  end;
end;

{ The fields and headings in their order: as they were made (the base form's first), one with Before right in front of
  that one. The order is made the children's too: Tab, a screen reader and the designer follow it. }
function TFieldPanel.Items: TArray<Vcl.WinControls.TControl>;

  function BeforeOf(AItem: TScreenControl): TScreenControl;
  begin
    Result := if AItem is TFieldBox then TFieldBox(AItem).FBefore else TFieldHeading(AItem).FBefore;
    if Assigned(Result) and (Result.Parent <> Self) then
      Result := nil;
  end;

begin
  Result := nil;
  for var I := 0 to ControlCount - 1 do
    if (Controls[I] is TFieldBox) or (Controls[I] is TFieldHeading) then
      Result := Result + [Controls[I]];

  for var I := 0 to High(Result) do
  begin
    var Item := Result[I];
    var Next := BeforeOf(Item);
    if not Assigned(Next) then
      Continue;

    { those that go before the same one keep their order: right in front of it, or of another of them that stands there }
    var From := TArray.IndexOf<TScreenControl>(Result, Item);
    var Target := TArray.IndexOf<TScreenControl>(Result, Next);
    if (Target < 0) or (From = Target - 1) then
      Continue;
    var InFront := From < Target;
    if InFront then
      for var J := From + 1 to Target - 1 do
        if BeforeOf(Result[J]) <> Next then
          InFront := False;
    if InFront then
      Continue;
    Delete(Result, From, 1);
    if From < Target then
      Dec(Target);
    Insert([Item], Result, Target);
  end;

  var Place := 0;
  for var Item in Result do
  begin
    while (Place < ControlCount) and not ((Controls[Place] is TFieldBox) or (Controls[Place] is TFieldHeading)) do
      Inc(Place);
    if (Place < ControlCount) and (Controls[Place] <> Item) then
      MoveChild(Item, Place);
    Inc(Place);
  end;
end;

function TFieldPanel.InputLineHeight: Integer;
begin
  { the metrics are the compact density's; a roomier one adds what its controls are higher by }
  var Explicitly: Boolean;
  var Density := ResolveDensity(Self, Explicitly);
  Result := Metrics.InputHeight + Max(0, ControlHeightFor(DensityToSize(Density), 96) - ControlHeightFor(csSmall, 96));
end;

function TFieldPanel.ShownItems: TArray<TPlacedItem>;
begin
  Result := nil;
  { a heading waits for a field that is shown }
  var Waiting: TScreenControl := nil;
  for var Item in Items do
  begin
    if Item is TFieldHeading then
    begin
      Waiting := if Item.OwnVisible then Item else nil;
      Continue;
    end;
    if not TFieldBox(Item).IsShown then
      Continue;

    if Assigned(Waiting) then
    begin
      var Heading := Default(TPlacedItem);
      Heading.Item := Waiting;
      Heading.Heading := True;
      Result := Result + [Heading];
      Waiting := nil;
    end;
    var Placed := Default(TPlacedItem);
    Placed.Item := Item;
    Result := Result + [Placed];
  end;

  { while it is designed a heading with nothing under it is there to be put to use }
  if Assigned(Waiting) and (csDesigning in ComponentState) then
  begin
    var Heading := Default(TPlacedItem);
    Heading.Item := Waiting;
    Heading.Heading := True;
    Result := Result + [Heading];
  end;
end;

{ The widths and heights of a field's controls, their baselines from the field's top. AInputsTogether: what the inputs
  take together at most }
procedure TFieldPanel.MeasureField(var AItem: TPlacedItem; AInputLeft, AInputWidth, AInputsTogether: Integer);
begin
  var Box := TFieldBox(AItem.Item);
  AItem.Controls := nil;
  var Sharing := 0;
  var Taken := 0;
  var HasInput := False;
  for var I := 0 to Box.ControlCount - 1 do
  begin
    var Inner := Box.Controls[I];
    if (Inner = Box.FLabel) or not Inner.OwnVisible then
      Continue;

    var Placed := Default(TPlacedControl);
    Placed.Control := Inner;
    Placed.Shares := SharesWidth(Inner);
    if Placed.Shares then
    begin
      Inc(Sharing);
      HasInput := HasInput or not WrapsText(Inner);
    end
    else
    begin
      Placed.Width := Min(WidthInField(Inner), AInputWidth);
      Inc(Taken, Placed.Width);
    end;
    AItem.Controls := AItem.Controls + [Placed];
  end;

  { The widths: what is left is shared alike, the odd pixels to the first ones. One that would get less than its least
    gets that and the others share the rest - unless there is not enough for all of them }
  var Left := AInputWidth - Taken - Metrics.ControlGap * Max(0, Length(AItem.Controls) - 1);
  var Least := 0;
  for var Placed in AItem.Controls do
    if Placed.Shares then
      Inc(Least, LeastShare(Placed.Control));
  if Box.Size = fsHalf then
    Left := Min(Left, Max(Least, AInputsTogether - Metrics.ControlGap * Max(0, Sharing - 1)));
  var Short := Least <= Left;
  while Short and (Sharing > 0) do
  begin
    Short := False;
    for var I := 0 to High(AItem.Controls) do
      if AItem.Controls[I].Shares and (AItem.Controls[I].Width = 0) and
        (LeastShare(AItem.Controls[I].Control) > Left div Sharing) then
      begin
        AItem.Controls[I].Width := LeastShare(AItem.Controls[I].Control);
        Dec(Left, AItem.Controls[I].Width);
        Dec(Sharing);
        Short := True;
        Break;
      end;
  end;
  var Share := if Sharing > 0 then Left div Sharing else 0;
  var Odd := if Sharing > 0 then Max(0, Left mod Sharing) else 0;
  if Box.Size = fsShort then
  begin
    if Share >= Metrics.ShortWidth then
      Odd := 0;
    Share := Min(Share, Metrics.ShortWidth);
  end;
  Share := Max(Share, LEAST_SHARE);

  var LineHeight := InputLineHeight;
  var Across := AInputLeft;
  for var I := 0 to High(AItem.Controls) do
  begin
    var Inner := AItem.Controls[I].Control;
    if AItem.Controls[I].Shares and (AItem.Controls[I].Width = 0) then
    begin
      AItem.Controls[I].Width := Share + (if Odd > 0 then 1 else 0);
      if Odd > 0 then
        Dec(Odd);
    end;
    AItem.Controls[I].Left := Across;
    Inc(Across, AItem.Controls[I].Width + Metrics.ControlGap);

    var Lines: ILineSized;
    if Supports(Inner, ILineSized, Lines) or ((Inner.Height > LINE_CONTROL_HEIGHT) and not HasOwnCaption(Inner)) then
    begin
      AItem.Controls[I].Tall := True;
      AItem.Controls[I].Height := LinesOf(Inner, Box.LineCount);
      AItem.Controls[I].Baseline := Round(Inner.TextBaseline);
      Continue;
    end;

    if WrapsText(Inner) then
    begin
      { its height follows its width by itself }
      Inner.SetBounds(Inner.Left, Inner.Top, AItem.Controls[I].Width + 2 * LABEL_PAD, if Inner.Caption = '' then LineHeight else Inner.Height);
      AItem.Controls[I].Height := Inner.Height;
      AItem.Controls[I].Baseline := Round(Inner.TextBaseline);
      Continue;
    end
    else if (Inner is TCustomLabel) and TLabelAccess(Inner).AutoSize then
      AItem.Controls[I].Height := Inner.Height
    else if (Inner is TCustomButton) and not HasInput then
      AItem.Controls[I].Height := Max(Metrics.ButtonHeight, LineHeight)
    else
      AItem.Controls[I].Height := LineHeight;

    var TextHeight, Baseline: Integer;
    TextLineOf(Inner, AItem.Controls[I].Height, TextHeight, Baseline);
    { a larger font needs a higher line }
    if (TextHeight + 6 > AItem.Controls[I].Height) and not (Inner is TCustomLabel) then
    begin
      AItem.Controls[I].Height := TextHeight + 6;
      TextLineOf(Inner, AItem.Controls[I].Height, TextHeight, Baseline);
    end;
    AItem.Controls[I].Baseline := Baseline;
  end;

  var LabelLine, LabelBaseline: Integer;
  TextLineOf(Box.FLabel, LineHeight, LabelLine, LabelBaseline);
  AItem.LabelHeight := Max(LineHeight, LabelLine);
  AItem.LabelBaseline := LabelBaseline;
end;

procedure TFieldPanel.Arrange;

  function LeastWidth(ABox: TFieldBox): Integer;
  begin
    var Inputs := 0;
    for var I := 0 to ABox.ControlCount - 1 do
      if (ABox.Controls[I] <> ABox.FLabel) and ABox.Controls[I].OwnVisible and SharesWidth(ABox.Controls[I]) then
        Inc(Inputs);

    Result := -Metrics.ControlGap;
    for var I := 0 to ABox.ControlCount - 1 do
    begin
      var Inner := ABox.Controls[I];
      if (Inner = ABox.FLabel) or not Inner.OwnVisible then
        Continue;
      { short ones beside each other are not made shorter still }
      var Least := if not SharesWidth(Inner) then WidthInField(Inner)
        else if (ABox.Size = fsShort) and (Inputs > 1) then Max(LeastShare(Inner), Metrics.ShortWidth)
        else LeastShare(Inner);
      Inc(Result, Metrics.ControlGap + Least);
    end;
  end;

begin
  var Placed := ShownItems;
  var Labels := LabelWidthWanted;
  var LineHeight := InputLineHeight;
  var RowGap := Max(0, Metrics.RowPitch - Metrics.InputHeight);
  { the scroll bar lies in the margin }
  var Inside := Max(1, Width - 2 * Metrics.Padding);

  { as many columns as asked for while the fields keep their least width, else one }
  var Columns := FColumnCount;
  var ColumnWidth := (Inside - (Columns - 1) * Metrics.ColumnGap) div Columns;
  var Room := ColumnWidth - (if Labels > 0 then Labels + Metrics.LabelGap else 0);
  if (Columns > 1) and (Room < Metrics.MinInputWidth) then
  begin
    Columns := 1;
    ColumnWidth := Inside;
  end;
  FShownColumns := Columns;
  FShownLabelWidth := Labels;

  { a label longer than a narrow panel can give is cut, the input keeps its least width }
  var LabelRoom := if Labels = 0 then 0 else Max(0, Min(Labels, ColumnWidth - Metrics.LabelGap - Metrics.MinInputWidth));
  var InputLeft := if LabelRoom > 0 then LabelRoom + Metrics.LabelGap else 0;

  { which row and column }
  var Rows: TArray<TPlacedRow> := nil;
  var Column := Columns;
  for var I := 0 to High(Placed) do
  begin
    var Heading := Placed[I].Heading;
    { a field whose controls do not fit into a column takes the row }
    Placed[I].Span := if Heading or (TFieldBox(Placed[I].Item).Size = fsFull) or
      ((Columns > 1) and (LeastWidth(TFieldBox(Placed[I].Item)) > Room)) then Columns else 1;
    if Heading or (Column + Placed[I].Span > Columns) or TFieldBox(Placed[I].Item).NewRow then
    begin
      Rows := Rows + [Default(TPlacedRow)];
      Column := 0;
    end;
    Placed[I].Row := High(Rows);
    Placed[I].Column := Column;
    Placed[I].Left := Metrics.Padding + Column * (ColumnWidth + Metrics.ColumnGap);
    Placed[I].Width := if Placed[I].Span = Columns then Inside else ColumnWidth;
    Inc(Column, Placed[I].Span);
    if Heading then
    begin
      Column := Columns;
      Rows[High(Rows)].GapAbove := if High(Rows) = 0 then 0 else Metrics.GroupGap;
    end;
  end;

  { the heights, the text of a row on one baseline }
  for var I := 0 to High(Placed) do
  begin
    var Row := Placed[I].Row;
    if Placed[I].Heading then
    begin
      Placed[I].Height := if Placed[I].Item.Caption = '' then 0 else LineHeight;
      Rows[Row].Height := Placed[I].Height;
      Continue;
    end;
    { one that took the row only for want of room: its inputs end with the column's, what follows them stands right behind }
    var Together := if (Placed[I].Span > 1) and (TFieldBox(Placed[I].Item).Size <> fsFull) then ColumnWidth else Inside;
    MeasureField(Placed[I], InputLeft, Placed[I].Width - InputLeft, Together - InputLeft);
    Rows[Row].Baseline := Max(Rows[Row].Baseline, Placed[I].LabelBaseline);
    for var Inner in Placed[I].Controls do
      Rows[Row].Baseline := Max(Rows[Row].Baseline, Inner.Baseline);
    Rows[Row].Fills := Rows[Row].Fills or TFieldBox(Placed[I].Item).FillHeight;
  end;
  for var I := 0 to High(Placed) do
  begin
    if Placed[I].Heading then
      Continue;
    var Row := Placed[I].Row;
    Placed[I].LabelTop := if Placed[I].LabelBaseline < 0 then 0 else Rows[Row].Baseline - Placed[I].LabelBaseline;
    var Bottom := if TFieldBox(Placed[I].Item).Caption = '' then LineHeight else Placed[I].LabelTop + Placed[I].LabelHeight;
    for var J := 0 to High(Placed[I].Controls) do
    begin
      { one without a line of text (a list, a picture) begins at the top }
      Placed[I].Controls[J].Top := if Placed[I].Controls[J].Baseline < 0 then 0 else
        Rows[Row].Baseline - Placed[I].Controls[J].Baseline;
      Bottom := Max(Bottom, Placed[I].Controls[J].Top + Placed[I].Controls[J].Height);
    end;
    Placed[I].Height := Bottom;
    Rows[Row].Height := Max(Rows[Row].Height, Bottom);
  end;

  { the rows down; a heading without a caption is only its gap }
  var Down := Metrics.Padding;
  var Filling := 0;
  for var I := 0 to High(Rows) do
  begin
    Inc(Down, Rows[I].GapAbove);
    Rows[I].Top := Down;
    if Rows[I].Height > 0 then
      Inc(Down, Rows[I].Height + RowGap);
    if Rows[I].Fills then
      Inc(Filling);
  end;
  if Length(Rows) > 0 then
    Dec(Down, RowGap);
  FNeededHeight := Down + Metrics.Padding;

  if FFitForm then
    FitFormTo(FNeededHeight);
  if HeightFollows then
  begin
    var Wanted := FNeededHeight;
    { the form stopped at the work area: the panel ends where the form does and scrolls }
    if FFitForm and (FFitHeight > 0) then
      Wanted := Min(Wanted, FFitHeight);
    if Height <> Wanted then
      SetBounds(Left, Top, Width, Wanted);
  end;

  { the height that is left, to the fields that ask for it }
  var Rest := Height - FNeededHeight;
  if (Rest > 0) and (Filling > 0) then
  begin
    var Moved := 0;
    for var I := 0 to High(Rows) do
    begin
      Inc(Rows[I].Top, Moved);
      if not Rows[I].Fills then
        Continue;
      var More := Rest div Filling;
      Dec(Rest, More);
      Dec(Filling);
      Inc(Moved, More);
      Inc(Rows[I].Height, More);
      for var J := 0 to High(Placed) do
        if (Placed[J].Row = I) and not Placed[J].Heading and TFieldBox(Placed[J].Item).FillHeight then
        begin
          Placed[J].Height := Rows[I].Height;
          for var K := 0 to High(Placed[J].Controls) do
            if Placed[J].Controls[K].Tall then
              Placed[J].Controls[K].Height := Rows[I].Height - Placed[J].Controls[K].Top;
        end;
    end;
  end;

  SetContentSize(ClientWidth, Max(ClientHeight, FNeededHeight));
  var Scroll := ScrollTop;

  { into place, each control once }
  for var I := 0 to ControlCount - 1 do
  begin
    var Item := Controls[I];
    if not (Item is TFieldBox) and not (Item is TFieldHeading) then
      Continue;
    var Shown := False;
    for var J := 0 to High(Placed) do
      Shown := Shown or (Placed[J].Item = Item);
    if not Shown then
    begin
      Item.SetBounds(Metrics.Padding, 0, 0, 0);
      if Item is TFieldBox then
        TFieldBox(Item).FLabel.Visible := False;
    end;
  end;
  for var I := 0 to High(Placed) do
  begin
    var Top := Rows[Placed[I].Row].Top - Scroll;
    Placed[I].Item.SetBounds(Placed[I].Left, Top, Placed[I].Width, Placed[I].Height);
    if Placed[I].Heading then
      Continue;

    var Box := TFieldBox(Placed[I].Item);
    var Target: TScreenControl := nil;
    var AnyEnabled := Length(Placed[I].Controls) = 0;
    for var Inner in Placed[I].Controls do
    begin
      var Reach := if Inner.Control is TCustomLabel then LABEL_PAD else 0;
      Inner.Control.SetBounds(Inner.Left - Reach, Inner.Top, Inner.Width + 2 * Reach, Inner.Height);
      AnyEnabled := AnyEnabled or Inner.Control.Enabled;
      if not Assigned(Target) and not (Inner.Control is TCustomLabel) and Inner.Control.TabStop then
        Target := Inner.Control;
    end;
    Box.FLabel.SetBounds(-LABEL_PAD, Placed[I].LabelTop, LabelRoom + 2 * LABEL_PAD, Placed[I].LabelHeight);
    Box.FLabel.FocusControl := Target;
    Box.FLabel.Enabled := AnyEnabled;
    Box.FLabel.Visible := (Box.Caption <> '') and (LabelRoom > 0);
  end;
  UpdateScrollStrips;
end;

{ how high the form's client area can become on its screen }
function TFieldPanel.RoomInForm(AForm: Vcl.WinForms.TCustomWinForm): Integer;
begin
  var Scale := AForm.Scale;
  var Handle: HWND := 0;
  if AForm.OwnsWindow then
    Handle := Vcl.Base.Controls.TWinControl(AForm).Handle;
  var Area := if Handle <> 0 then Screen.MonitorFromWindow(Handle).WorkareaRect else Screen.WorkAreaRect;
  { its frame: before there is a window, a caption's }
  var Frame := GetSystemMetrics(SM_CYCAPTION) + 2 * (GetSystemMetrics(SM_CYFRAME) + GetSystemMetrics(SM_CXPADDEDBORDER));
  if Handle <> 0 then
  begin
    var Window, Client: TRect;
    if GetWindowRect(Handle, Window) and Winapi.Windows.GetClientRect(Handle, Client) then
      Frame := Window.Height - Client.Height;
  end;
  Result := Floor((Area.Height - Frame) / Scale);
end;

{ The form as high as the panel needs, AHeight, with everything else that is aligned in it. Up from the panel: at each
  container the heights of what is aligned above and below are added. Where something else takes what is left there
  (alClient beside this one, or this one is not aligned), that keeps its height: only the change is passed on.
  FFitHeight: what the panel may take, 0 without a limit. }
procedure TFieldPanel.FitFormTo(AHeight: Integer);

  { what AParent has to be for AChild to be AWanted high; AByChange: from the present height }
  function HeightOf(AParent, AChild: TBaseControl; AWanted: Single; var AByChange: Boolean): Single;
  begin
    var Sum: Single := 0;
    var Others := False;
    for var I := 0 to AParent.ChildCount - 1 do
    begin
      var Child := AParent.Children[I];
      if (Child = AChild) or not Child.OwnVisible then
        Continue;
      if Child.Align in [alTop, alBottom] then
        Sum := Sum + Child.Height + Child.AlignMargins.Top + Child.AlignMargins.Bottom
      else if Child.Align in [alClient, alLeft, alRight] then
        Others := True;
    end;
    if (AChild.Align = alNone) or ((AChild.Align in [alTop, alBottom]) and Others) then
    begin
      AByChange := True;
      Exit(AParent.Height + AWanted - AChild.Height);
    end;
    Result := AParent.Height - TBaseAccess(AParent).AlignRect.Height + Sum + AWanted + AChild.AlignMargins.Top +
      AChild.AlignMargins.Bottom;
  end;

begin
  FFitHeight := 0;
  var Form := GetParentForm(Self, False);
  if not Assigned(Form) or not Self.OwnVisible then
    Exit;
  var Base: TBaseControl := Form;
  if Form.OwnsWindow then
  begin
    var Handle := Vcl.Base.Controls.TWinControl(Form).Handle;
    if (Handle <> 0) and (IsZoomed(Handle) or IsIconic(Handle)) then
      Exit;
  end;

  var ByChange := False;
  var Wanted: Single := AHeight;
  var Child: TBaseControl := Self;
  while Child <> Base do
  begin
    Wanted := HeightOf(Child.Parent, Child, Wanted, ByChange);
    Child := Child.Parent;
  end;

  { the form file's height is of the content it was saved with }
  if ByChange and not FFitted then
    Wanted := Base.Height;
  { What the user made it higher or lower by stays (once it shows: before, the size is on its way - a title bar comes, the
    window is made). A pixel is the rounding between the window and the form }
  var Shows := if Form.OwnsWindow then IsWindowVisible(Vcl.Base.Controls.TWinControl(Form).Handle) else Form.Visible;
  var Added: Single := 0;
  if not ByChange and FFitted and Shows and (Abs(Base.Height - FFormHeight) > 1.5) then
    Added := Base.Height - FFormHeight;

  var Room := RoomInForm(Form);
  var NewHeight := Max(1, Min(Round(Wanted + Added), Room));
  if Abs(Base.Height - NewHeight) >= 1 then
    Base.SetBounds(Base.Left, Base.Top, Base.Width, NewHeight);
  FFormHeight := Min(Round(Wanted), Room);
  FFitted := True;
  { lower than the content (the screen's end, the user): the panel ends where the form does, and scrolls }
  var Short := Wanted - Base.Height;
  if Short > 1 then
    FFitHeight := Max(InputLineHeight + 2 * Metrics.Padding, AHeight - Ceil(Short));

  { grown past the end of the screen: up }
  if Form.OwnsWindow and (Vcl.Base.Controls.TWinControl(Form).Handle <> 0) and
    IsWindowVisible(Vcl.Base.Controls.TWinControl(Form).Handle) then
  begin
    var Handle := Vcl.Base.Controls.TWinControl(Form).Handle;
    var Window: TRect;
    var Area := Screen.MonitorFromWindow(Handle).WorkareaRect;
    if GetWindowRect(Handle, Window) and (Window.Bottom > Area.Bottom) and (Window.Top > Area.Top) and
      (Window.Left < Area.Right) and (Window.Right > Area.Left) then
      SetWindowPos(Handle, 0, Window.Left, Max(Area.Top, Area.Bottom - Window.Height), 0, 0,
        SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  end;
end;

procedure TFieldPanel.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { what is under it shows; the scroll bar when the form could not grow any more }
  PaintScrollBars(D2D);
end;

function TFieldPanel.PaintedBgColor: TColor;
begin
  Result := ParentBgColor;
end;

function TFieldPanel.ScrollStripBgColor: TColor;
begin
  Result := ParentBgColor;
end;

procedure TFieldPanel.FocusedInside(ATarget: Vcl.Base.Controls.TControl);
begin
  inherited;

  { a press leaves the field under the mouse }
  if PressedByMouse(ATarget) then
    Exit;

  { Tab into a field that is scrolled out }
  RevealInside(ATarget);
end;

{$ENDREGION}

{$REGION 'TFieldPanel in a designer'}

{ AItem in front of ANext (nil: last) among the children of its container, and in the form's list of components: that is
  the order the form file is written in. In front of a field of the base form: Before says so. }
procedure TFieldPanel.MoveInOrder(AItem, ANext: Vcl.WinControls.TControl);

  function Inherits(AComponent: TComponent): Boolean;
  begin
    var Form := GetParentForm(Self, False);
    Result := Assigned(Form) and Assigned(Vcl.Base.Controls.TWinControl(Form).Designer) and
      Vcl.Base.Controls.TWinControl(Form).Designer.IsInheritedComponent(AComponent);
  end;

begin
  var Holder := AItem.Parent;
  var Place := Holder.ControlCount - 1;
  var Previous: TScreenControl := nil;
  for var I := 0 to Holder.ControlCount - 1 do
  begin
    var Other := Holder.Controls[I];
    if Other = ANext then
    begin
      Place := I;
      Break;
    end;
    if (Other <> AItem) and (Other.Owner = AItem.Owner) then
      Previous := Other;
  end;
  for var I := 0 to Place - 1 do
    if Holder.Controls[I] = AItem then
    begin
      { it leaves a place below }
      if Assigned(ANext) then
        Dec(Place);
      Break;
    end;
  TBaseAccess(Holder).MoveChild(AItem, Place);

  if AItem is TFieldBox then
    TFieldBox(AItem).Before := if Inherits(ANext) or (Assigned(ANext) and Inherits(AItem)) then ANext else nil
  else if AItem is TFieldHeading then
    TFieldHeading(AItem).Before := if Inherits(ANext) or (Assigned(ANext) and Inherits(AItem)) then ANext else nil;

  if not Assigned(AItem.Owner) or Inherits(AItem) then
    Exit;
  var Beside := if Assigned(ANext) and not Inherits(ANext) and (ANext.Owner = AItem.Owner) then ANext else Previous;
  if not Assigned(Beside) then
    Exit;
  var From := AItem.ComponentIndex;
  var Target := Beside.ComponentIndex;
  if Beside = Previous then
    Inc(Target);
  if From < Target then
    Dec(Target);
  AItem.ComponentIndex := Target;
end;

{ the field or heading that comes after a place on the panel }
function TFieldPanel.ItemAt(AX, AY: Integer): Vcl.WinControls.TControl;
begin
  Result := nil;
  for var I := 0 to ControlCount - 1 do
  begin
    var Item := Controls[I];
    if not ((Item is TFieldBox) or (Item is TFieldHeading)) or (Item.Height = 0) and (Item.Width = 0) then
      Continue;
    { a field with a whole row: above its middle; else left of its middle }
    var Above := AY < Item.Top;
    if not Above and (AY < Item.Top + Item.Height) then
      Above := if Item.Width >= Width - 2 * Metrics.Padding then AY < Item.Top + Item.Height div 2 else
        AX < Item.Left + Item.Width div 2;
    if Above then
      Exit(Item);
  end;
end;

{ A field or a heading goes where it was put. A control put on the panel itself gets a field. }
procedure TFieldPanel.DesignPlaceChild(AChild: Vcl.Base.Controls.TControl; AX, AY: Integer);
begin
  if AChild.Parent <> Self then
    Exit;

  var Item: TScreenControl := AChild;
  if not (AChild is TFieldBox) and not (AChild is TFieldHeading) then
  begin
    var Owner := if Assigned(AChild.Owner) then AChild.Owner else GetParentForm(Self, False);
    var Number := 1;
    while Assigned(Owner.FindComponent('FieldBox' + Number.ToString)) do
      Inc(Number);
    var Box := TFieldBox.Create(Owner);
    Box.Name := 'FieldBox' + Number.ToString;
    Box.Caption := Box.Name;
    Box.Parent := Self;
    AChild.Parent := Box;
    Item := Box;
  end;

  if (AX >= 0) and (AY >= 0) then
  begin
    { its own place does not count: it was dragged there }
    var Next: TScreenControl := nil;
    Item.SetBounds(0, 0, 0, 0);
    Next := ItemAt(AX, AY);
    MoveInOrder(Item, Next);
  end;
  LayoutChildren;
  Invalidate;
end;

function TFieldPanel.DesignAccepts(AClass: TClass): Boolean;
begin
  Result := not AClass.InheritsFrom(TFieldPanel);
end;

{ its own: what neither its Align nor its content decides. In it, nothing }
function TFieldPanel.DesignSizeEdges(AControl: Vcl.Base.Controls.TControl): TAnchors;
begin
  if AControl <> Self then
    Exit([]);

  Result := case Align of
    alTop: [akBottom];
    alBottom: [akTop];
    alLeft: [akRight];
    alRight: [akLeft];
    alClient: [];
  else
    [akLeft, akTop, akRight, akBottom];
  if HeightFollows then
    Result := Result - [akTop, akBottom];
end;

{ the form file does not say what the panel works out }
function TFieldPanel.LayoutDecides(AComponent: TComponent; const AProperty: string): Boolean;
begin
  if AComponent = Self then
    Exit(HeightFollows and SameText(AProperty, 'Height'));

  Result := False;
  if FFitForm and SameText(AProperty, 'Height') and (AComponent = GetParentForm(Self, False)) then
  begin
    { something beside the panel takes what is left: the height says how much }
    if (Parent <> AComponent) or (Align = alNone) then
      Exit;
    Result := True;
    if Align <> alClient then
      for var I := 0 to Parent.ControlCount - 1 do
        if (Parent.Controls[I] <> Self) and (Parent.Controls[I].Align in [alClient, alLeft, alRight]) then
          Exit(False);
  end;
end;

{$ENDREGION}

{$REGION 'TFieldPanel for a screen reader'}

function TFieldPanel.UIARole: TUIARole;
begin
  Result := urPane;
end;

function TFieldPanel.UIAName: string;
begin
  Result := Hint;
end;

function TFieldPanel.UIAValue: string;
begin
  Result := '';
end;

function TFieldPanel.UIAPatterns: TUIAPatterns;
begin
  Result := [upScroll];
end;

function TFieldPanel.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TFieldPanel.UIAInvoke;
begin
end;

function TFieldPanel.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TFieldPanel.UIAToggle;
begin
end;

function TFieldPanel.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TFieldPanel.UIASetValue(const AValue: string);
begin
end;

function TFieldPanel.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TFieldPanel.UIAElementInvoke(const AId: Integer);
begin
end;

procedure TFieldPanel.UIAElementSelect(const AId: Integer);
begin
end;

procedure TFieldPanel.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
end;

function TFieldPanel.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TFieldPanel.UIASelectSelf;
begin
end;

procedure TFieldPanel.UIAElementToggle(const AId: Integer);
begin
end;

function TFieldPanel.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TFieldPanel.UIARangeSetValue(const AValue: Double);
begin
end;

function TFieldPanel.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TFieldPanel.UIAExpandSelf(const AExpand: Boolean);
begin
end;

{$ENDREGION}

initialization
  Metrics := TFieldMetrics.Create;
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TFieldPanel, TFieldBox, TFieldHeading]);
  { 이 안의 컨트롤에는 폼 파일이 자리를 적지 않는다: 빌드가 알리고, 디자이너는 쓰지 않는다. }
  RegisterFormLayoutClass(TFieldPanel);
  RegisterFormLayoutClass(TFieldBox);

finalization
  FreeAndNil(Panels);
  FreeAndNil(Metrics);

end.
