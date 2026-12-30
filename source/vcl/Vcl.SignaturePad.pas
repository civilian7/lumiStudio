/// <summary>
///   Signature pad. Takes a signature by mouse or pen and keeps it as stroke-based vectors.
///   Provides save and restore (<see cref="TSignaturePad.SaveToStream"/>) and image export
///   (<see cref="TSignaturePad.SaveToSvg"/>, <see cref="TSignaturePad.SaveToBitmap"/>).
/// </summary>
unit Vcl.SignaturePad;

interface

{$REGION 'uses'}
uses
  Vcl.ActionTargets,
  Vcl.EditTarget,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Math,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Graphics,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>One point of a stroke. Coordinates are 96DPI logical pixels.</summary>
  /// <remarks>
  ///   Warning: stored in logical coordinates, not physical pixels, so the signature reproduces exactly when
  ///   restored on a screen of different DPI or exported at another size.
  /// </remarks>
  TInkPoint = record
    X: Single;
    Y: Single;
    /// <summary>Line thickness at this point (logical px). Thinner when faster.</summary>
    Width: Single;
  end;

  /// <summary>One stroke: points drawn continuously with the pen down.</summary>
  TInkStroke = TArray<TInkPoint>;

  /// <summary>
  ///   Pad taking a signature by mouse or pen.
  /// </summary>
  /// <remarks>
  ///   Strokes are held as vectors, so redrawing at another size produces no jaggies and saved data is small (12
  ///   bytes per point). Windows delivers the pen as mouse input, so it works without setup; pen pressure is
  ///   not applied, however, and the thickness changes with drawing speed instead for an ink-like look
  ///   (<see cref="VariableWidth"/>).
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TSignaturePad = class(TCustomControl, IAccessibleControl, IUndoTarget, IContentTarget)
  private
    { 96DPI logical reference values: scaled by CurrentPPI when used. }
    const CGuideMarginLogical = 16;
    const CGuideBottomLogical = 28;
    const CMinSegmentLogical  = 1.2;
    { Narrower than this is hard to write by hand: below it, direct drawing is blocked and only the zoom button remains. }
    const CMinSignWLogical    = 240;
    const CMinSignHLogical    = 90;
    function  IsPenWidthStored: Boolean;
  private
    FStrokes: TArray<TInkStroke>;
    FCurrent: TInkStroke;
    FDrawing: Boolean;
    FLastX: Single;
    FLastY: Single;
    FLastWidth: Single;
    { Logical size of the original cell in which the strokes were drawn. 0 means 'same as the current cell'. }
    FSourceW: Single;
    FSourceH: Single;

    FGuideText: string;
    FPenColor: TColor;
    FPenWidth: Single;
    FReadOnly: Boolean;
    FAutoReadOnlyWhenSmall: Boolean;
    FShowExpandButton: Boolean;
    FShowGuideLine: Boolean;
    FVariableWidth: Boolean;
    FHoverExpand: Boolean;

    FOnChange: TNotifyEvent;
    FOnStrokeBegin: TNotifyEvent;
    FOnStrokeEnd: TNotifyEvent;

    function  GuideLineY: Integer;
    /// <summary>Logical size of the original cell where strokes were drawn (the current cell if unspecified).</summary>
    procedure SourceSize(out AW, AH: Single);
    /// <summary>Scale and margin fitting the original cell into the current one (keeping aspect ratio).</summary>
    procedure InkTransform(out AScale, AOffsetX, AOffsetY: Single);
    /// <summary>Fixes the strokes into current cell coordinates as seen (once, before drawing more).</summary>
    procedure RebakeToCurrent;
    /// <summary>Zoom button rectangle. Empty rectangle if off.</summary>
    function  ExpandButtonRect: TRect;
    procedure SetShowExpandButton(AValue: Boolean);
    /// <summary>Sets thickness from the distance between two points (thinner when faster).</summary>
    function  WidthForSpeed(ADistance: Single): Single;
    /// <summary>Draws one stroke on the current canvas.</summary>
    procedure DrawStroke(const AStroke: TInkStroke; AColor: TColor; AScale, AOffsetX, AOffsetY: Single);
    procedure SetGuideText(const AValue: string);
    procedure SetPenColor(AValue: TColor);
    procedure SetPenWidth(AValue: Single);
    procedure SetShowGuideLine(AValue: Boolean);
    procedure DoChange;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    // IAccessibleControl: it is picture input, so instead of a value the name tells "signed / not signed".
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

    /// <summary>Erases all of the signature.</summary>
    procedure Clear;
    /// <summary>Whether a content command can be done (IContentTarget).</summary>
    function  CanContent(ACommand: TContentCommand): Boolean;
    /// <summary>Performs a content command (IContentTarget).</summary>
    procedure ExecuteContent(ACommand: TContentCommand);
    /// <summary>Undoes the last stroke (same as Ctrl+Z).</summary>
    procedure Undo;
    /// <summary>True: the stroke history is not exposed, so it is always kept alive. With no stroke to erase, undo does
/// nothing (IUndoTarget).</summary>
    function  CanUndo: Boolean;
    /// <summary>False: there is no redo (IUndoTarget).</summary>
    function  CanRedo: Boolean;
    /// <summary>Erases the last stroke (IUndoTarget).</summary>
    procedure EditUndo;
    /// <summary>Does nothing (IUndoTarget).</summary>
    procedure EditRedo;
    /// <summary>
    ///   Shows a large window to take the signature, and on OK brings the result into this pad.
    /// </summary>
    /// <returns>True if OK was pressed. On cancel this pad is unchanged.</returns>
    function  EditInPopup: Boolean;

    /// <summary>
    ///   Whether the current cell is too narrow to sign by hand (the value used for <c>AutoReadOnlyWhenSmall</c>).
    /// </summary>
    function  IsTooSmallToSign: Boolean;

    /// <summary>True if there is no stroke.</summary>
    function  IsEmpty: Boolean;
    /// <summary>Number of strokes drawn so far.</summary>
    function  StrokeCount: Integer;

    /// <summary>
    ///   Saves the strokes as vectors. Restored as is regardless of screen size or DPI.
    /// </summary>
    /// <param name="AStream">Stream to write to. Writing continues from the current position.</param>
    procedure SaveToStream(AStream: TStream);
    /// <summary>
    ///   Restores a signature saved with <see cref="SaveToStream"/>. Existing strokes are erased.
    /// </summary>
    /// <param name="AStream">Stream to read.</param>
    /// <exception cref="EReadError">Raised if the format does not match or the version differs.</exception>
    procedure LoadFromStream(AStream: TStream);

    /// <summary>
    ///   Exports as SVG. Being vectors, it prints smoothly at any size.
    /// </summary>
    /// <param name="AFileName">File path to write.</param>
    procedure SaveToSvg(const AFileName: string);

    /// <summary>
    ///   Draws into a bitmap (white background, signature in <see cref="PenColor"/>).
    /// </summary>
    /// <param name="ABitmap">Bitmap to draw into. This method sets its size.</param>
    /// <param name="AWidth">Horizontal pixels to export. The control's logical width if 0.</param>
    /// <param name="AHeight">Vertical pixels to export. The control's logical height if 0.</param>
    /// <remarks>
    ///   Warning: drawn 4 times larger then shrunk (supersampling): GDI does not smooth lines, so drawing directly
    ///   makes jaggies stand out. For true vectors use <see cref="SaveToSvg"/>.
    /// </remarks>
    procedure SaveToBitmap(ABitmap: TBitmap; AWidth: Integer = 0; AHeight: Integer = 0);

    /// <summary>Stroke list (read-only snapshot). Used when the host saves it itself.</summary>
    function  Strokes: TArray<TInkStroke>;
  published
    /// <summary>
    ///   Guide text. Shown dimmed in the middle only when the signature is empty.
    /// </summary>
    property GuideText: string read FGuideText write SetGuideText;

    /// <summary>
    ///   Whether to show a zoom button at the top right. Default True.
    /// </summary>
    /// <remarks>
    ///   It is the way to take a signature in a large window when the pad is small (<see cref="EditInPopup"/>).
    ///   Warning: putting the button in the top right corner is intentional: a signature uses the middle and
    ///   bottom, so avoiding those spots prevents mis-presses while drawing. Not opening by double-click is for the
    ///   same reason (it overlaps with drawing a stroke).
    /// </remarks>
    property ShowExpandButton: Boolean read FShowExpandButton write SetShowExpandButton default True;

    /// <summary>Whether to show the signature line (a horizontal line at the bottom). Default True.</summary>
    property ShowGuideLine: Boolean read FShowGuideLine write SetShowGuideLine default True;

    /// <summary>Ink color. With <c>clNone</c> (default), the theme's <c>text</c>.</summary>
    property PenColor: TColor read FPenColor write SetPenColor default clNone;

    /// <summary>Base line thickness (96DPI logical px). Default 2.</summary>
    property PenWidth: Single read FPenWidth write SetPenWidth stored IsPenWidthStored;

    /// <summary>
    ///   Whether thickness varies with speed. Default True: fast strokes get thinner and look like ink.
    /// </summary>
    /// <remarks>
    ///   If off, drawn evenly at <see cref="PenWidth"/>. Even with a pressure pen, this control uses speed instead of
    ///   pressure: a choice so that mouse and pen give the same look.
    /// </remarks>
    property VariableWidth: Boolean read FVariableWidth write FVariableWidth default True;

    /// <summary>If True, nothing new can be drawn (view only). Default False.</summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;

    /// <summary>
    ///   Whether, when the cell is narrow, to block direct drawing and leave only the zoom button. Default
    ///   True.
    /// </summary>
    /// <remarks>
    ///   Warning: a signature taken in a narrow cell does not look like one's own writing: the hand has no room to
    ///   move and letters get mangled. Better to send it to a large window from the start.
    ///   The threshold is 240×90 (96DPI logical), and narrower than that the guide text also changes to '확대해서 서명하세요'
    ///   (enlarge to sign). To take it directly even in a narrow cell, set this to False.
    /// </remarks>
    property AutoReadOnlyWhenSmall: Boolean read FAutoReadOnlyWhenSmall
      write FAutoReadOnlyWhenSmall default True;

    /// <summary>Occurs when a stroke is added or erased.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>Occurs when a stroke starts (pen down).</summary>
    property OnStrokeBegin: TNotifyEvent read FOnStrokeBegin write FOnStrokeBegin;
    /// <summary>Occurs when a stroke ends (pen up).</summary>
    property OnStrokeEnd: TNotifyEvent read FOnStrokeEnd write FOnStrokeEnd;

    property Align;
    property Anchors;
    property Enabled;
    property TabOrder;
    property TabStop;
    property Visible;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.SignatureDialog,   { 확대 단추가 여는 큰 서명 창 — 구현부 참조라 순환이 되지 않는다 }
  Vcl.Style;
{$ENDREGION}

const
  { 저장 형식 — 맨 앞 4바이트로 형식을, 그다음 1바이트로 판을 적는다. }
  SIGN_MAGIC: array [0 .. 3] of AnsiChar = ('S', 'C', 'S', 'G');
  SIGN_VERSION = 1;

{$REGION 'TSignaturePad'}

function TSignaturePad.IsPenWidthStored: Boolean;
begin
  Result := Abs(FPenWidth - 2) > 1E-6;
end;

constructor TSignaturePad.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];

  FPenColor := clNone;
  FPenWidth := 2.0;
  FAutoReadOnlyWhenSmall := True;
  FShowExpandButton := True;
  FShowGuideLine := True;
  FVariableWidth := True;
  FReadOnly := False;
  FLastWidth := 2.0;

  TabStop := True;
  Width := 320;
  Height := 140;
end;

procedure TSignaturePad.Clear;
begin
  if Length(FStrokes) = 0 then
  begin
    Exit;
  end;

  FStrokes := nil;
  FCurrent := nil;
  FDrawing := False;

  { 원본 칸 기억도 함께 지운다 — 남겨 두면 새로 그린 서명이 옛 배율로 보인다. }
  FSourceW := 0;
  FSourceH := 0;

  Invalidate;
  DoChange;
end;

procedure TSignaturePad.Undo;
begin
  if Length(FStrokes) = 0 then
  begin
    Exit;
  end;

  SetLength(FStrokes, Length(FStrokes) - 1);
  Invalidate;
  DoChange;
end;

function TSignaturePad.IsEmpty: Boolean;
begin
  Result := Length(FStrokes) = 0;
end;

function TSignaturePad.StrokeCount: Integer;
begin
  Result := Length(FStrokes);
end;

function TSignaturePad.Strokes: TArray<TInkStroke>;
begin
  { 얕은 복사면 충분하다 — 동적 배열은 값 의미라 호출자가 원소를 바꿔도 원본이 안 바뀐다. }
  Result := Copy(FStrokes);
end;

procedure TSignaturePad.DoChange;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

function TSignaturePad.GuideLineY: Integer;
begin
  Result := ClientHeight - MulDiv(CGuideBottomLogical, CurrentPPI, 96);
end;

procedure TSignaturePad.SourceSize(out AW, AH: Single);
begin
  AW := FSourceW;
  AH := FSourceH;

  { 원본을 모르면 지금 칸이 곧 원본이다(여기서 그린 서명). }
  if (AW <= 0) or (AH <= 0) then
  begin
    var LScale := CurrentPPI / 96;
    AW := ClientWidth / LScale;
    AH := ClientHeight / LScale;
  end;
end;

procedure TSignaturePad.InkTransform(out AScale, AOffsetX, AOffsetY: Single);
begin
  AScale := 1.0;
  AOffsetX := 0.0;
  AOffsetY := 0.0;

  var LSrcW: Single;
  var LSrcH: Single;
  SourceSize(LSrcW, LSrcH);

  var LPpi := CurrentPPI / 96;
  var LW := ClientWidth / LPpi;
  var LH := ClientHeight / LPpi;

  if (LSrcW <= 0) or (LSrcH <= 0) or (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  { 주의: 가로세로 중 <b>작은</b> 배율을 쓴다 — 큰 쪽에 맞추면 서명이 칸 밖으로 잘린다.
    남는 쪽은 가운데로 밀어 넣어 치우치지 않게 한다. }
  AScale := Min(LW / LSrcW, LH / LSrcH);
  AOffsetX := (LW - LSrcW * AScale) / 2;
  AOffsetY := (LH - LSrcH * AScale) / 2;
end;

procedure TSignaturePad.RebakeToCurrent;
begin
  var LScale: Single;
  var LOfsX: Single;
  var LOfsY: Single;
  InkTransform(LScale, LOfsX, LOfsY);

  { 보이는 그대로가 이미 지금 칸 좌표면 할 일이 없다. }
  if SameValue(LScale, 1.0) and SameValue(LOfsX, 0.0) and SameValue(LOfsY, 0.0) then
  begin
    FSourceW := 0;
    FSourceH := 0;

    Exit;
  end;

  { 주의: 이어 그리기 전에 <b>보이는 좌표로 굳힌다</b> — 안 굳히면 새 획만 원본 배율을 타지 않아
    먼저 그린 획과 크기가 어긋난다. 굵기도 함께 줄여야 선이 따로 놀지 않는다. }
  for var I := 0 to High(FStrokes) do
  begin
    for var J := 0 to High(FStrokes[I]) do
    begin
      FStrokes[I][J].X := FStrokes[I][J].X * LScale + LOfsX;
      FStrokes[I][J].Y := FStrokes[I][J].Y * LScale + LOfsY;
      FStrokes[I][J].Width := FStrokes[I][J].Width * LScale;
    end;
  end;

  FSourceW := 0;
  FSourceH := 0;
end;

function TSignaturePad.IsTooSmallToSign: Boolean;
begin
  var LScale := CurrentPPI / 96;
  Result := (ClientWidth / LScale < CMinSignWLogical) or
    (ClientHeight / LScale < CMinSignHLogical);
end;

function TSignaturePad.ExpandButtonRect: TRect;
begin
  Result := TRect.Empty;
  if not FShowExpandButton then
  begin
    Exit;
  end;

  var LSize := MulDiv(18, CurrentPPI, 96);
  var LPad := MulDiv(4, CurrentPPI, 96);

  { 오른쪽 위 구석 — 서명이 쓰는 가운데·아래를 비켜난 자리다. }
  Result := Rect(ClientWidth - LPad - LSize, LPad, ClientWidth - LPad, LPad + LSize);
end;

procedure TSignaturePad.SetShowExpandButton(AValue: Boolean);
begin
  if FShowExpandButton = AValue then
  begin
    Exit;
  end;

  FShowExpandButton := AValue;
  Invalidate;
end;

function TSignaturePad.EditInPopup: Boolean;
begin
  Result := TSignatureDialog.Execute(Self);
end;

function TSignaturePad.WidthForSpeed(ADistance: Single): Single;
begin
  if not FVariableWidth then
  begin
    Exit(FPenWidth);
  end;

  { 빠를수록(=한 번에 멀리 갈수록) 얇게. 30 논리 px 을 넘으면 더 얇아지지 않는다 —
    끝없이 얇아지면 빠른 획이 사라져 버린다. }
  var LT := EnsureRange(ADistance / 30.0, 0.0, 1.0);
  var LTarget := FPenWidth * (1.0 - 0.55 * LT);

  { 주의: 한 점에서 다음 점으로 굵기를 <b>천천히</b> 옮긴다 — 곧바로 바꾸면 획이 마디마디
    끊어져 보인다. }
  Result := FLastWidth + (LTarget - FLastWidth) * 0.35;

  if Result < 0.4 then
  begin
    Result := 0.4;
  end;
end;

procedure TSignaturePad.DrawStroke(const AStroke: TInkStroke; AColor: TColor;
  AScale, AOffsetX, AOffsetY: Single);
begin
  if Length(AStroke) = 0 then
  begin
    Exit;
  end;

  { 라운드 캡·조인 — 잉크는 마디가 각지면 안 된다. }
  var LStroke := SolidStroke;
  LStroke.StartCap := csRound;
  LStroke.EndCap := csRound;
  LStroke.LineJoin := ljRound;

  { 점 하나뿐인 획(톡 찍은 점)은 아주 짧은 선으로 그린다 — 라운드 캡이 동그라미가 된다. }
  if Length(AStroke) = 1 then
  begin
    var LX := Round(AStroke[0].X * AScale + AOffsetX);
    var LY := Round(AStroke[0].Y * AScale + AOffsetY);
    D2D.DrawLineEx(LX, LY, LX, LY, AColor, LStroke, 1.0, AStroke[0].Width * AScale);
    Exit;
  end;

  for var I := 1 to High(AStroke) do
  begin
    D2D.DrawLineEx(
      Round(AStroke[I - 1].X * AScale + AOffsetX), Round(AStroke[I - 1].Y * AScale + AOffsetY),
      Round(AStroke[I].X * AScale + AOffsetX), Round(AStroke[I].Y * AScale + AOffsetY),
      AColor, LStroke, 1.0, AStroke[I].Width * AScale);
  end;
end;

procedure TSignaturePad.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  { 배경 — 입력 칸이므로 bg.input 을 기본으로 쓴다. }
  var LBgCol: TColor;
  ResolveStyleColor(LStyle.Bg, Theme('bg.input'), LBgCol);
  D2D.Clear(LBgCol);

  var LBorder: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('input.border'), LBorder);

  { 주의: 보일 때는 원본 칸을 지금 칸에 <b>맞춰 넣는다</b> — 큰 창에서 받은 서명을 작은 패드에
    그대로 그리면 칸을 넘어 잘린다. 여기서 그리기만 바꾸고 담긴 좌표는 손대지 않는다. }
  var LFit: Single;
  var LOfsX: Single;
  var LOfsY: Single;
  InkTransform(LFit, LOfsX, LOfsY);

  var LPpi := CurrentPPI / 96;
  var LScale := LPpi * LFit;

  { 서명선 + 안내 문구 — 서명 위에 겹치지 않도록 <b>먼저</b> 그린다. }
  if FShowGuideLine then
  begin
    var LMargin := MulDiv(CGuideMarginLogical, CurrentPPI, 96);
    var LY := GuideLineY;
    D2D.DrawLine(LMargin, LY, ClientWidth - LMargin, LY, LBorder, 0.7, 1.0);
  end;

  if IsEmpty then
  begin
    { 좁아서 직접 못 받는 칸이면 그렇게 알린다 — '여기에 서명하세요' 라고 해 놓고
      눌러도 안 되면 고장으로 읽힌다. }
    var LGuide := FGuideText;
    if FAutoReadOnlyWhenSmall and IsTooSmallToSign then
    begin
      LGuide := SLangDef('signaturepad.expandtosign', '확대 버튼을 눌러 서명하세요');
    end;

    if LGuide <> '' then
    begin
      D2D.SetFont(Font.Name, Font.Size);
      D2D.DrawTextRect(Rect(0, 0, ClientWidth, GuideLineY), LGuide,
        taCenter, Theme('text.secondary'), 0.75);
    end;
  end;

  var LInk: TColor;
  ResolveStyleColor(LStyle.Fg, Theme('text'), LInk);
  if FPenColor <> clNone then
  begin
    LInk := FPenColor;
  end;

  for var I := 0 to High(FStrokes) do
  begin
    DrawStroke(FStrokes[I], LInk, LScale, LOfsX * LPpi, LOfsY * LPpi);
  end;

  { 그리는 중인 획도 함께 — 손을 떼기 전에도 보여야 한다. }
  DrawStroke(FCurrent, LInk, LScale, LOfsX * LPpi, LOfsY * LPpi);

  { 확대 단추 — 서명 위에 얹되 구석이라 가려지지 않는다. }
  var LBtn := ExpandButtonRect;
  if not LBtn.IsEmpty then
  begin
    if FHoverExpand then
    begin
      D2D.FillRoundRect(LBtn, MulDiv(3, CurrentPPI, 96), Theme('button.hover'));
    end;

    D2D.DrawRoundRectOutline(LBtn, MulDiv(3, CurrentPPI, 96), LBorder, 0.8);

    { 바깥으로 뻗는 화살표 둘(확대) — 24px 아이콘을 넣기엔 작아 선으로 그린다. }
    var LIn := MulDiv(5, CurrentPPI, 96);
    var LArrow := Theme('text.secondary');
    D2D.DrawLine(LBtn.Left + LIn, LBtn.Bottom - LIn, LBtn.Right - LIn, LBtn.Top + LIn, LArrow, 1.0, 1.5);
    D2D.DrawLine(LBtn.Right - LIn, LBtn.Top + LIn, LBtn.Right - LIn * 2, LBtn.Top + LIn, LArrow, 1.0, 1.5);
    D2D.DrawLine(LBtn.Right - LIn, LBtn.Top + LIn, LBtn.Right - LIn, LBtn.Top + LIn * 2, LArrow, 1.0, 1.5);
    D2D.DrawLine(LBtn.Left + LIn, LBtn.Bottom - LIn, LBtn.Left + LIn * 2, LBtn.Bottom - LIn, LArrow, 1.0, 1.5);
    D2D.DrawLine(LBtn.Left + LIn, LBtn.Bottom - LIn, LBtn.Left + LIn, LBtn.Bottom - LIn * 2, LArrow, 1.0, 1.5);
  end;

  { 주의: 포커스를 받으면 테두리를 강조색으로 바꾼다 — LBorder 만으로는 늘 같은 색이라
    탭이 서 있는지 화면으로 알 수 없다. 서명 칸은 <b>지금 여기에
    쓰면 된다</b>는 것이 보여야 하는 자리다. }
  if Focused and Enabled then
  begin
    D2D.DrawRect(ClientRect, Theme('border.focus'), 1.0, Sc(1.5));
  end
  else
  begin
    D2D.DrawRect(ClientRect, LBorder, 0.8);
  end;
end;

procedure TSignaturePad.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton <> mbLeft) or (not Enabled) then
  begin
    Exit;
  end;

  { 주의: 단추 판정이 그리기보다 <b>먼저</b>다 — 아래 코드는 여기가 잉크 칸이라고 가정한다.
    ReadOnly 여도 단추는 살아 있다(보기 전용이어도 크게 보고 싶을 수 있다). }
  if PtInRect(ExpandButtonRect, Point(AX, AY)) then
  begin
    EditInPopup;

    Exit;
  end;

  { 보기 전용이거나 칸이 좁으면 여기서 멈춘다 — 단추만 살리고 그리기는 막는다. }
  if FReadOnly or (FAutoReadOnlyWhenSmall and IsTooSmallToSign) then
  begin
    Exit;
  end;

  { 주의: 이어 그리기 전에 보이는 좌표로 굳힌다 — 큰 창에서 받아 온 서명 위에 덧그릴 때
    새 획만 배율을 타지 않아 크기가 어긋나는 것을 막는다. }
  RebakeToCurrent;

  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  var LScale := CurrentPPI / 96;
  FDrawing := True;
  FLastX := AX / LScale;
  FLastY := AY / LScale;
  FLastWidth := FPenWidth;

  FCurrent := nil;
  SetLength(FCurrent, 1);
  FCurrent[0].X := FLastX;
  FCurrent[0].Y := FLastY;
  FCurrent[0].Width := FPenWidth;

  MouseCapture := True;
  Invalidate;

  if Assigned(FOnStrokeBegin) then
  begin
    FOnStrokeBegin(Self);
  end;
end;

procedure TSignaturePad.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { 단추 호버 — 눌리는 곳이라는 것이 보여야 한다. 그리는 중에는 판정하지 않는다. }
  if not FDrawing then
  begin
    var LNewHover := PtInRect(ExpandButtonRect, Point(AX, AY));
    if LNewHover <> FHoverExpand then
    begin
      FHoverExpand := LNewHover;
      Invalidate;
    end;
  end;

  if not FDrawing then
  begin
    Exit;
  end;

  var LScale := CurrentPPI / 96;
  var LX := AX / LScale;
  var LY := AY / LScale;

  var LDist := Sqrt(Sqr(LX - FLastX) + Sqr(LY - FLastY));

  { 주의: 너무 촘촘한 점은 버린다 — 마우스는 1px 단위로 쏟아지는데 그대로 담으면 점이
    수천 개가 되고, 저장본만 커질 뿐 모양은 같다. }
  if LDist < CMinSegmentLogical then
  begin
    Exit;
  end;

  FLastWidth := WidthForSpeed(LDist);

  var LIndex := Length(FCurrent);
  SetLength(FCurrent, LIndex + 1);
  FCurrent[LIndex].X := LX;
  FCurrent[LIndex].Y := LY;
  FCurrent[LIndex].Width := FLastWidth;

  FLastX := LX;
  FLastY := LY;

  Invalidate;
end;

procedure TSignaturePad.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if not FDrawing then
  begin
    Exit;
  end;

  FDrawing := False;
  MouseCapture := False;

  { 점이 하나뿐이어도 획으로 남긴다 — 마침표·점 찍기가 서명의 일부일 수 있다. }
  if Length(FCurrent) > 0 then
  begin
    SetLength(FStrokes, Length(FStrokes) + 1);
    FStrokes[High(FStrokes)] := FCurrent;
  end;

  FCurrent := nil;
  Invalidate;

  if Assigned(FOnStrokeEnd) then
  begin
    FOnStrokeEnd(Self);
  end;

  DoChange;
end;

procedure TSignaturePad.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if FReadOnly then
  begin
    Exit;
  end;

  { Ctrl+Z 로 마지막 획 취소 — 서명은 다시 그리기가 잦다. }
  if (AKey = Ord('Z')) and (ssCtrl in AShift) then
  begin
    Undo;
    AKey := 0;

    Exit;
  end;

  if AKey = VK_DELETE then
  begin
    Clear;
    AKey := 0;
  end;
end;

procedure TSignaturePad.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverExpand then
  begin
    FHoverExpand := False;
    Invalidate;
  end;
end;

procedure TSignaturePad.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  AMsg.Result := DLGC_WANTCHARS;
end;

procedure TSignaturePad.SetGuideText(const AValue: string);
begin
  if FGuideText = AValue then
  begin
    Exit;
  end;

  FGuideText := AValue;
  Invalidate;
end;

procedure TSignaturePad.SetPenColor(AValue: TColor);
begin
  if FPenColor = AValue then
  begin
    Exit;
  end;

  FPenColor := AValue;
  Invalidate;
end;

procedure TSignaturePad.SetPenWidth(AValue: Single);
begin
  if AValue < 0.5 then
  begin
    AValue := 0.5;
  end;

  if SameValue(FPenWidth, AValue) then
  begin
    Exit;
  end;

  FPenWidth := AValue;
  Invalidate;
end;

procedure TSignaturePad.SetShowGuideLine(AValue: Boolean);
begin
  if FShowGuideLine = AValue then
  begin
    Exit;
  end;

  FShowGuideLine := AValue;
  Invalidate;
end;

procedure TSignaturePad.SaveToStream(AStream: TStream);
begin
  AStream.WriteBuffer(SIGN_MAGIC, SizeOf(SIGN_MAGIC));

  var LVer: Byte := SIGN_VERSION;
  AStream.WriteBuffer(LVer, SizeOf(LVer));

  { 그릴 당시의 논리 크기 — 되살릴 때 이 크기를 기준으로 지금 칸에 맞춰 넣는다. }
  var LSrcW: Single;
  var LSrcH: Single;
  SourceSize(LSrcW, LSrcH);

  var LW: Int32 := Round(LSrcW);
  var LH: Int32 := Round(LSrcH);
  AStream.WriteBuffer(LW, SizeOf(LW));
  AStream.WriteBuffer(LH, SizeOf(LH));

  var LCount: Int32 := Length(FStrokes);
  AStream.WriteBuffer(LCount, SizeOf(LCount));

  for var I := 0 to High(FStrokes) do
  begin
    var LPts: Int32 := Length(FStrokes[I]);
    AStream.WriteBuffer(LPts, SizeOf(LPts));

    if LPts > 0 then
    begin
      AStream.WriteBuffer(FStrokes[I][0], LPts * SizeOf(TInkPoint));
    end;
  end;
end;

procedure TSignaturePad.LoadFromStream(AStream: TStream);
begin
  var LMagic: array [0 .. 3] of AnsiChar;
  AStream.ReadBuffer(LMagic, SizeOf(LMagic));

  if LMagic <> SIGN_MAGIC then
  begin
    raise EReadError.Create('서명 형식이 아닙니다(헤더 불일치).');
  end;

  var LVer: Byte := 0;
  AStream.ReadBuffer(LVer, SizeOf(LVer));

  if LVer > SIGN_VERSION then
  begin
    raise EReadError.CreateFmt('더 높은 버전(%d)의 서명입니다. 이 컨트롤은 %d 까지 읽습니다.',
      [LVer, SIGN_VERSION]);
  end;

  var LW: Int32 := 0;
  var LH: Int32 := 0;
  AStream.ReadBuffer(LW, SizeOf(LW));
  AStream.ReadBuffer(LH, SizeOf(LH));

  var LCount: Int32 := 0;
  AStream.ReadBuffer(LCount, SizeOf(LCount));

  { 주의: 개수를 그대로 믿지 않는다. 깨진 BLOB 의 「획 20억 개」를 믿으면 그만큼 메모리를 잡으려 한다.
    남은 바이트로 담을 수 있는 수를 넘으면 손상된 것이다(획마다 점 수 4바이트가 최소). }
  if (LCount < 0) or (Int64(LCount) * SizeOf(Int32) > AStream.Size - AStream.Position) then
  begin
    raise EReadError.Create('서명 데이터가 손상됐습니다(획 수가 음수).');
  end;

  var LNew: TArray<TInkStroke>;
  SetLength(LNew, LCount);

  for var I := 0 to LCount - 1 do
  begin
    var LPts: Int32 := 0;
    AStream.ReadBuffer(LPts, SizeOf(LPts));

    if (LPts < 0) or (Int64(LPts) * SizeOf(TInkPoint) > AStream.Size - AStream.Position) then
    begin
      raise EReadError.Create('서명 데이터가 손상됐습니다(점 수가 음수).');
    end;

    SetLength(LNew[I], LPts);
    if LPts > 0 then
    begin
      AStream.ReadBuffer(LNew[I][0], LPts * SizeOf(TInkPoint));
    end;
  end;

  { 주의: 다 읽은 뒤에 갈아 끼운다 — 도중에 예외가 나도 화면의 서명이 반쯤 남지 않는다. }
  FStrokes := LNew;
  FCurrent := nil;
  FDrawing := False;

  { 주의: 원본 칸 크기를 함께 기억한다 — 이것이 있어야 보일 때 지금 칸에 맞춰 넣을 수 있다.
    저장본이 크기를 안 남겼으면(0) 지금 칸과 같다고 본다. }
  FSourceW := LW;
  FSourceH := LH;

  Invalidate;
  DoChange;
end;

procedure TSignaturePad.SaveToSvg(const AFileName: string);
begin
  { 주의: 담긴 좌표가 곧 원본 칸 좌표다 — viewBox 를 지금 칸 크기로 잡으면 큰 창에서 받은
    서명이 잘린다. }
  var LSrcW: Single;
  var LSrcH: Single;
  SourceSize(LSrcW, LSrcH);

  var LW := Round(LSrcW);
  var LH := Round(LSrcH);

  var LInk := FPenColor;
  if LInk = clNone then
  begin
    LInk := Theme('text');
  end;

  var LHex := Format('#%.2x%.2x%.2x',
    [GetRValue(ColorToRGB(LInk)), GetGValue(ColorToRGB(LInk)), GetBValue(ColorToRGB(LInk))]);

  var LSb := TStringBuilder.Create;
  try
    LSb.AppendFormat('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" ' +
      'viewBox="0 0 %d %d">'#10, [LW, LH, LW, LH]);

    for var I := 0 to High(FStrokes) do
    begin
      var LStroke := FStrokes[I];
      if Length(LStroke) = 0 then
      begin
        Continue;
      end;

      { 주의: 점마다 굵기가 다르므로 획 하나를 <b>선분마다</b> 쓴다. polyline 하나로 묶으면
        굵기 변화가 사라져 화면과 다른 그림이 된다. }
      for var J := 1 to High(LStroke) do
      begin
        { 주의: 소수점은 <b>반드시</b> '.' 이어야 한다 — 로캘이 ','를 쓰면 SVG 가 깨진다.
          TStringBuilder.AppendFormat 에는 FormatSettings 오버로드가 없어 Format 으로 만든다. }
        LSb.Append(Format('<line x1="%.2f" y1="%.2f" x2="%.2f" y2="%.2f" ' +
          'stroke="%s" stroke-width="%.2f" stroke-linecap="round"/>'#10,
          [LStroke[J - 1].X, LStroke[J - 1].Y, LStroke[J].X, LStroke[J].Y, LHex, LStroke[J].Width],
          TFormatSettings.Invariant));
      end;

      if Length(LStroke) = 1 then
      begin
        LSb.Append(Format('<circle cx="%.2f" cy="%.2f" r="%.2f" fill="%s"/>'#10,
          [LStroke[0].X, LStroke[0].Y, LStroke[0].Width / 2, LHex], TFormatSettings.Invariant));
      end;
    end;

    LSb.AppendLine('</svg>');

    var LFile := TStringList.Create;
    try
      LFile.Text := LSb.ToString;
      LFile.SaveToFile(AFileName, TEncoding.UTF8);
    finally
      LFile.Free;
    end;
  finally
    LSb.Free;
  end;
end;

procedure TSignaturePad.SaveToBitmap(ABitmap: TBitmap; AWidth, AHeight: Integer);
begin
  if not Assigned(ABitmap) then
  begin
    Exit;
  end;

  { 원본 칸이 좌표의 기준이다(SaveToSvg 와 같은 이유). }
  var LSrcW: Single;
  var LSrcH: Single;
  SourceSize(LSrcW, LSrcH);

  var LLogicalW := Round(LSrcW);
  var LLogicalH := Round(LSrcH);

  if AWidth <= 0 then
  begin
    AWidth := LLogicalW;
  end;

  if AHeight <= 0 then
  begin
    AHeight := LLogicalH;
  end;

  if (AWidth <= 0) or (AHeight <= 0) or (LLogicalW <= 0) or (LLogicalH <= 0) then
  begin
    Exit;
  end;

  var LInk := FPenColor;
  if LInk = clNone then
  begin
    LInk := Theme('text');
  end;

  ABitmap.PixelFormat := pf32bit;
  ABitmap.SetSize(AWidth, AHeight);

  { 논리 좌표 → 출력 비트맵 좌표. 가로·세로 배율이 다르면 서명이 늘어난다. }
  var LSX := AWidth / LLogicalW;
  var LSY := AHeight / LLogicalH;

  { 주의: 출력 비트맵의 DC 에 D2D 로 곧장 그린다 — 안티에일리어싱이 기본이라
    4배로 그린 뒤 HALFTONE 으로 줄일 필요가 없다. }
  var LCanvas := TD2DCanvas.Create;
  LCanvas.PPI := CurrentPPI;   { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다 }
  try
    if not LCanvas.BeginDraw(ABitmap.Canvas.Handle, Rect(0, 0, AWidth, AHeight)) then
    begin
      Exit;
    end;

    try
      LCanvas.Clear(clWhite);

      for var I := 0 to High(FStrokes) do
      begin
        var LStroke := FStrokes[I];

        for var J := 1 to High(LStroke) do
        begin
          LCanvas.DrawLine(
            Round(LStroke[J - 1].X * LSX), Round(LStroke[J - 1].Y * LSY),
            Round(LStroke[J].X * LSX), Round(LStroke[J].Y * LSY),
            LInk, 1.0, Max(1, LStroke[J].Width * LSX));
        end;

        { 선분이 없는 획(점 하나)은 동그라미로. }
        if Length(LStroke) = 1 then
        begin
          LCanvas.FillCircle(
            Round(LStroke[0].X * LSX), Round(LStroke[0].Y * LSY),
            Max(1, Round(LStroke[0].Width * LSX / 2)), LInk);
        end;
      end;
    finally
      LCanvas.EndDraw;
    end;
  finally
    LCanvas.Free;
  end;
end;

{$REGION 'IAccessibleControl'}

function TSignaturePad.UIARole: TUIARole;
begin
  Result := urImage;
end;

function TSignaturePad.UIAName: string;
begin
  Result := FGuideText;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TSignaturePad.UIAValue: string;
begin
  { 그림이라 읽을 값이 없다 — 서명이 들어왔는지만 알린다. }
  if IsEmpty then
  begin
    Result := SLangDef('signaturepad.empty', '서명 없음');
  end
  else
  begin
    Result := Format(SLangDef('signaturepad.filled', '서명 있음 (획 %d)'), [StrokeCount]);
  end;
end;

function TSignaturePad.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TSignaturePad.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TSignaturePad.UIAInvoke;
begin
end;

function TSignaturePad.UIAToggleState: TUIAToggle;
begin
  Result := utIndeterminate;
end;

procedure TSignaturePad.UIAToggle;
begin
end;

function TSignaturePad.UIAReadOnly: Boolean;
begin
  Result := FReadOnly;
end;

procedure TSignaturePad.UIASetValue(const AValue: string);
begin
end;

function TSignaturePad.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TSignaturePad.UIAElementInvoke(const AId: Integer);
begin
end;

procedure TSignaturePad.UIAElementSelect(const AId: Integer);
begin
end;

procedure TSignaturePad.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
end;

function TSignaturePad.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TSignaturePad.UIASelectSelf;
begin
end;

procedure TSignaturePad.UIAElementToggle(const AId: Integer);
begin
end;

function TSignaturePad.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TSignaturePad.UIARangeSetValue(const AValue: Double);
begin
end;

function TSignaturePad.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TSignaturePad.UIAExpandSelf(const AExpand: Boolean);
begin
end;

{$ENDREGION}

{$ENDREGION}

{$REGION 'TSignaturePad (IUndoTarget)'}
function TSignaturePad.CanUndo: Boolean;
begin
  Result := True;
end;

function TSignaturePad.CanRedo: Boolean;
begin
  Result := False;
end;

procedure TSignaturePad.EditUndo;
begin
  Undo;
end;

procedure TSignaturePad.EditRedo;
begin
end;
{$ENDREGION}

{$REGION 'TSignaturePad (IContentTarget)'}
function TSignaturePad.CanContent(ACommand: TContentCommand): Boolean;
begin
  Result := (ACommand = ccClear) and (True);
end;

procedure TSignaturePad.ExecuteContent(ACommand: TContentCommand);
begin
  if ACommand = ccClear then
  begin
    Clear;
  end;
end;
{$ENDREGION}

end.
