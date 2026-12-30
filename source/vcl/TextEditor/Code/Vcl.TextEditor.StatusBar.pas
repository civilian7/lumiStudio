unit Vcl.TextEditor.StatusBar;

{$I Vcl.TextEditor.Defines.inc}

// TextEditor.SCStatusBar: an editor status bar attached to TCodeEditor.
//
// Bound to an editor with the Editor property, it receives OnCaretChanged, OnChange and OnCommandProcessed (calling
// the existing handlers on) and updates; state that changes outside editor events (such as macro recording started by
// an action) is covered by a low-frequency timer.
// Panels of predefined kinds (Kind) read their values from the editor themselves; the app fills spkText/spkCustom.
//
// Warning: dimensions (panel width, margins, icons) are 96DPI logical values: scale them with Sc() where used.

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.ExtCtrls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.TextEditor.Types,
  Vcl.TextEditor.KeyCommands,
  Vcl.TextEditor.MacroRecorder,
  Vcl.TextEditor.CodeEditor;
{$ENDREGION}

resourcestring
  SSCEditorStatusCaret = '줄 %d, 열 %d';
  SSCEditorStatusSelection = '선택 %d';
  SSCEditorStatusInsert = '삽입';
  SSCEditorStatusOverwrite = '덮어쓰기';
  SSCEditorStatusModified = '수정됨';
  SSCEditorStatusMacro = '매크로';
  SSCEditorStatusMacroRecording = '기록 중';
  SSCEditorStatusMacroPlaying = '재생 중';
  SSCEditorStatusMacroPaused = '일시 정지';

type
  /// <summary>Panel kind. Predefined items show the editor state by themselves.</summary>
  TEditorStatusPanelKind = (
    spkCaret,
    spkSelection,
    spkInsertMode,
    spkModified,
    spkMacro,
    spkZoom,
    spkLanguage,
    spkLineEnding,
    spkEncoding,
    spkText,
    spkCustom
  );

  TEditorStatusBar = class;

  /// <summary>One panel of the status bar.</summary>
  TEditorStatusPanel = class(TCollectionItem)
  strict private
    FAlignment: TAlignment;
    FHint: string;
    FIconName: string;
    FKind: TEditorStatusPanelKind;
    FSpring: Boolean;
    FText: string;
    FWidth: Integer;

    procedure SetAlignment(const AValue: TAlignment);
    procedure SetIconName(const AValue: string);
    procedure SetKind(const AValue: TEditorStatusPanelKind);
    procedure SetSpring(const AValue: Boolean);
    procedure SetText(const AValue: string);
    procedure SetWidth(const AValue: Integer);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Text alignment inside the panel.</summary>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary>Tooltip shown when the mouse is over the panel. If empty, none is shown.</summary>
    property Hint: string read FHint write FHint;
    /// <summary>SVG registry icon name to draw left of the text. If empty, only the text is drawn.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Panel kind (an item that reads its value from the editor, or text filled by the app).</summary>
    property Kind: TEditorStatusPanelKind read FKind write SetKind default spkText;
    /// <summary>If True it absorbs the leftover width (usually set on only one panel).</summary>
    property Spring: Boolean read FSpring write SetSpring default False;
    /// <summary>Text shown in spkText/spkCustom panels.</summary>
    property Text: string read FText write SetText;
    /// <summary>Fixed width (96DPI logical value). 0 fits the text.</summary>
    /// <remarks>
    ///   Warning: a panel that grows and shrinks with each value change pushes its neighbors too: a fixed width
    ///   fitted to the longest possible value is recommended so that it is always read in the same place.
    /// </remarks>
    property Width: Integer read FWidth write SetWidth default 80;
  end;

  /// <summary>The panel collection.</summary>
  TEditorStatusPanels = class(TOwnedCollection)
  strict private
    function  GetItem(AIndex: Integer): TEditorStatusPanel;
    procedure SetItem(AIndex: Integer; const AValue: TEditorStatusPanel);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Adds one empty panel.</summary>
    function  Add: TEditorStatusPanel;
    /// <summary>Adds a panel with the given kind, width and alignment.</summary>
    /// <param name="AKind">Panel kind.</param>
    /// <param name="AWidth">Fixed width (96DPI logical value). 0 fits the text.</param>
    /// <param name="AAlignment">Text alignment.</param>
    /// <returns>The added panel.</returns>
    function  AddPanel(AKind: TEditorStatusPanelKind; AWidth: Integer;
      AAlignment: TAlignment = taLeftJustify): TEditorStatusPanel;

    property Items[AIndex: Integer]: TEditorStatusPanel read GetItem write SetItem; default;
  end;

  /// <summary>For drawing one panel yourself.</summary>
  TDrawPanelEvent = procedure(ASender: TEditorStatusBar; APanel: TEditorStatusPanel; AD2D: TD2DCanvas;
    const ARect: TRect; var ADefaultDraw: Boolean) of object;
  /// <summary>For changing the text shown in a panel.</summary>
  TGetPanelTextEvent = procedure(ASender: TEditorStatusBar; APanel: TEditorStatusPanel;
    var AText: string) of object;
  /// <summary>A panel was clicked. Setting AHandled to True suppresses the built-in action (macro, zoom).</summary>
  TPanelClickEvent = procedure(ASender: TEditorStatusBar; APanel: TEditorStatusPanel;
    AButton: TMouseButton; var AHandled: Boolean) of object;

  /// <summary>An editor status bar attached to TCodeEditor.</summary>
  /// <remarks>
  ///   It reports to UIA as a status bar (urStatusBar). The value is one line joining the text of the visible
  ///   panels with <c>' | '</c>, and each panel also appears as an element (<c>urText</c>).
  ///   <para>Element bounds come from <see cref="PanelRects"/>: the same calculation as drawing and click hit
  ///   testing, so the three never disagree.</para>
  ///   <para>A panel with an empty value (such as the selection panel when there is no selection) is hidden:
  ///   clearing only the text would leave the icon and an empty panel, read as "something should be here but
  ///   is missing".</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TEditorStatusBar = class(TCustomControl, IAccessibleControl)
  strict private
    FEditor: TCodeEditor;
    FEncoding: string;
    FHintPanel: TEditorStatusPanel;
    FLanguage: string;
    FLastSnapshot: string;
    FLineEnding: string;
    { Warning: a canvas for measuring only: outside drawing (click, UIA, hint) panel widths must be measured with the
      same font too. If measuring and drawing use different things, the panels drift from the text. No BeginDraw. }
    FMeasureCanvas: TD2DCanvas;
    FOrigOnCaretChanged: TTextEditorCaretChangedEvent;
    FOrigOnChange: TNotifyEvent;
    FOrigOnCommandProcessed: TTextEditorProcessCommandEvent;
    FPanels: TEditorStatusPanels;
    FSeparatorColor: TColor;
    FTimer: TTimer;

    FOnDrawPanel: TDrawPanelEvent;
    FOnGetPanelText: TGetPanelTextEvent;
    FOnPanelClick: TPanelClickEvent;
    function  ComputeSnapshot: string;
    procedure HandleCaretChanged(const ASender: TObject; const X, Y, AOffset: Integer);
    procedure HandleChange(ASender: TObject);
    procedure HandleCommandProcessed(const ASender: TObject; var ACommand: TTextEditorCommand; const AChar: Char;
      const AData: Pointer);
    procedure HandleTimer(ASender: TObject);
    procedure HookEditor;
    function  IsPanelShown(APanel: TEditorStatusPanel): Boolean;
    function  MeasureText(const AText: string): Integer;
    function  PanelAtX(const AX: Integer): TEditorStatusPanel;
    /// <summary>Per-panel rectangles in client coordinates. Indices match <c>Panels</c>, and a hidden panel has width
    ///   0.</summary>
    /// <remarks>
    ///   Warning: width calculation lives in this one place only: if drawing, clicking and UIA measured
    ///   separately, the click position would drift from the drawn one while the build still passes.
    /// </remarks>
    function  PanelRects: TArray<TRect>;
    function  PanelText(APanel: TEditorStatusPanel): string;
    function  PanelWidth(APanel: TEditorStatusPanel): Integer;
    procedure SetEditor(const AValue: TCodeEditor);
    procedure SetEncoding(const AValue: string);
    procedure SetLanguage(const AValue: string);
    procedure SetLineEnding(const AValue: string);
    procedure SetPanels(const AValue: TEditorStatusPanels);
    function  IsPanelsStored: Boolean;
    procedure ReadNoPanels(AReader: TReader);
    procedure WriteNoPanels(AWriter: TWriter);
    procedure SetSeparatorColor(const AValue: TColor);
    procedure UnhookEditor;
  protected
    { IAccessibleControl: status bar. The grounds are in the class remarks. }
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

    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    /// <summary>Marks in the <c>.dfm</c> (<c>NoPanels</c>) the state where all panels were removed.</summary>
    /// <remarks>
    ///   Warning: the constructor creates the default panels, and if unchanged they are not written to the
    ///   <c>.dfm</c>. An empty collection removes nothing when read, so unless the cleared state is noted
    ///   separately, the default panels come back on reopening.
    /// </remarks>
    procedure DefineProperties(AFiler: TFiler); override;
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseMove(AShift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Gives the focus only when it can be given: if it cannot be received, silently moves on.</summary>
    procedure SetFocus; override;
    /// <summary>Reads the editor state again and repaints only when what is shown has changed.</summary>
    procedure UpdateStatus;
    /// <summary>Adds the default panels that the constructor puts in (empty, macro, language, encoding, line ending,
    ///   caret, selection, insert, modified, zoom).</summary>
    /// <param name="APanels">The list to add to.</param>
    class procedure AddDefaultPanels(APanels: TEditorStatusPanels); static;
  published
    /// <summary>The editor to bind. Once bound, it receives the editor's caret, change and command events and updates
    ///   itself.</summary>
    /// <remarks>Warning: this bar intercepts the editor's <c>OnCaretChanged</c>, <c>OnChange</c> and
    ///   <c>OnCommandProcessed</c> and calls the existing handlers on: if the app assigns those three again
    ///   after binding, the updates of this bar are cut off.</remarks>
    property Editor: TCodeEditor read FEditor write SetEditor;
    /// <summary>Encoding text shown in the spkEncoding panel (the app sets it when reading the document).</summary>
    property Encoding: string read FEncoding write SetEncoding;
    /// <summary>Language name shown in the spkLanguage panel.</summary>
    property Language: string read FLanguage write SetLanguage;
    /// <summary>Line ending text shown in the spkLineEnding panel (CRLF/LF/CR).</summary>
    property LineEnding: string read FLineEnding write SetLineEnding;
    /// <summary>Panel definitions.</summary>
    property Panels: TEditorStatusPanels read FPanels write SetPanels stored IsPanelsStored;
    /// <summary>Color of the separators between panels. clNone uses the theme (statusbar.border).</summary>
    property SeparatorColor: TColor read FSeparatorColor write SetSeparatorColor default clNone;

    property Align default alBottom;
    property Anchors;
    property Font;
    property ParentFont;
    property ParentShowHint default False;
    property PopupMenu;
    property ShowHint default True;
    property Visible;

    /// <summary>Draws a panel yourself. Setting ADefaultDraw to False suppresses the default drawing.</summary>
    property OnDrawPanel: TDrawPanelEvent read FOnDrawPanel write FOnDrawPanel;
    /// <summary>Changes the text shown in a panel.</summary>
    property OnGetPanelText: TGetPanelTextEvent read FOnGetPanelText write FOnGetPanelText;
    /// <summary>A panel was clicked. The macro and zoom panels do their built-in action unless AHandled is
    ///   set.</summary>
    property OnPanelClick: TPanelClickEvent read FOnPanelClick write FOnPanelClick;
  end;

implementation

{$REGION 'uses'}
uses
  System.TypInfo,
  System.UITypes,
  Vcl.WinForms,
  Vcl.Style,
  Vcl.Svg,
  Vcl.Themes,
  System.Lang;
{$ENDREGION}

const
  // 96DPI 논리값.
  PANEL_PADDING = 6;
  ICON_SIZE = 14;
  ICON_GAP = 4;
  DEFAULT_HEIGHT = 24;

{$REGION 'TEditorStatusPanel'}
constructor TEditorStatusPanel.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FAlignment := taLeftJustify;
  FKind := spkText;
  FWidth := 80;
end;

procedure TEditorStatusPanel.Assign(ASource: TPersistent);
begin
  if not (ASource is TEditorStatusPanel) then
  begin
    inherited Assign(ASource);

    Exit;
  end;

  var LSource := TEditorStatusPanel(ASource);
  FAlignment := LSource.FAlignment;
  FHint := LSource.FHint;
  FIconName := LSource.FIconName;
  FKind := LSource.FKind;
  FSpring := LSource.FSpring;
  FText := LSource.FText;
  FWidth := LSource.FWidth;
  Changed(False);
end;

function TEditorStatusPanel.GetDisplayName: string;
begin
  Result := GetEnumName(TypeInfo(TEditorStatusPanelKind), Ord(FKind));
end;

procedure TEditorStatusPanel.SetAlignment(const AValue: TAlignment);
begin
  if FAlignment <> AValue then
  begin
    FAlignment := AValue;
    Changed(False);
  end;
end;

procedure TEditorStatusPanel.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TEditorStatusPanel.SetKind(const AValue: TEditorStatusPanelKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Changed(False);
  end;
end;

procedure TEditorStatusPanel.SetSpring(const AValue: Boolean);
begin
  if FSpring <> AValue then
  begin
    FSpring := AValue;
    Changed(False);
  end;
end;

procedure TEditorStatusPanel.SetText(const AValue: string);
begin
  if FText <> AValue then
  begin
    FText := AValue;
    Changed(False);
  end;
end;

procedure TEditorStatusPanel.SetWidth(const AValue: Integer);
begin
  if FWidth <> AValue then
  begin
    FWidth := AValue;
    Changed(False);
  end;
end;
{$ENDREGION}

{$REGION 'TEditorStatusPanels'}
function TEditorStatusPanels.Add: TEditorStatusPanel;
begin
  Result := TEditorStatusPanel(inherited Add);
end;

function TEditorStatusPanels.AddPanel(AKind: TEditorStatusPanelKind; AWidth: Integer;
  AAlignment: TAlignment): TEditorStatusPanel;
begin
  Result := Add;
  Result.Kind := AKind;
  Result.Width := AWidth;
  Result.Alignment := AAlignment;
end;

function TEditorStatusPanels.GetItem(AIndex: Integer): TEditorStatusPanel;
begin
  Result := TEditorStatusPanel(inherited Items[AIndex]);
end;

procedure TEditorStatusPanels.SetItem(AIndex: Integer; const AValue: TEditorStatusPanel);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TEditorStatusPanels.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  if Owner is TEditorStatusBar then
  begin
    TEditorStatusBar(Owner).Invalidate;
  end;
end;
{$ENDREGION}

{$REGION 'TEditorStatusBar'}
constructor TEditorStatusBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  ControlStyle := ControlStyle + [csOpaque];
  Align := alBottom;
  Height := DEFAULT_HEIGHT;
  ShowHint := True;
  FSeparatorColor := clNone;

  FMeasureCanvas := TD2DCanvas.Create;

  FPanels := TEditorStatusPanels.Create(Self, TEditorStatusPanel);
  AddDefaultPanels(FPanels);

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 300;
  FTimer.OnTimer := HandleTimer;
end;

class procedure TEditorStatusBar.AddDefaultPanels(APanels: TEditorStatusPanels);
begin
  // 기본 구성 — 왼쪽은 남는 폭을 먹는 빈 칸, 상태는 오른쪽에 모인다.
  APanels.AddPanel(spkText, 0).Spring := True;
  APanels.AddPanel(spkMacro, 90);
  APanels.AddPanel(spkLanguage, 90);
  APanels.AddPanel(spkEncoding, 90);
  APanels.AddPanel(spkLineEnding, 60);
  APanels.AddPanel(spkCaret, 120);
  APanels.AddPanel(spkSelection, 90);
  APanels.AddPanel(spkInsertMode, 80, taCenter);
  APanels.AddPanel(spkModified, 70);
  APanels.AddPanel(spkZoom, 60, taCenter);
end;

function TEditorStatusBar.IsPanelsStored: Boolean;
begin
  { 기본 구성을 따로 만들어 견준다 — 하나라도 다르면 쓴다. }
  var LDefault := TEditorStatusPanels.Create(nil, TEditorStatusPanel);
  try
    AddDefaultPanels(LDefault);
    if FPanels.Count <> LDefault.Count then
    begin
      Exit(True);
    end;

    for var I := 0 to FPanels.Count - 1 do
    begin
      var A := FPanels[I];
      var B := LDefault[I];
      if (A.Alignment <> B.Alignment) or (A.Hint <> B.Hint) or (A.IconName <> B.IconName)
        or (A.Kind <> B.Kind) or (A.Spring <> B.Spring) or (A.Text <> B.Text) or (A.Width <> B.Width) then
      begin
        Exit(True);
      end;
    end;

    Result := False;
  finally
    LDefault.Free;
  end;
end;

procedure TEditorStatusBar.DefineProperties(AFiler: TFiler);
begin
  inherited;

  AFiler.DefineProperty('NoPanels', ReadNoPanels, WriteNoPanels, FPanels.Count = 0);
end;

procedure TEditorStatusBar.ReadNoPanels(AReader: TReader);
begin
  if AReader.ReadBoolean then
  begin
    FPanels.Clear;
  end;
end;

procedure TEditorStatusBar.WriteNoPanels(AWriter: TWriter);
begin
  AWriter.WriteBoolean(True);
end;

destructor TEditorStatusBar.Destroy;
begin
  UnhookEditor;
  FreeAndNil(FPanels);
  FreeAndNil(FMeasureCanvas);

  inherited Destroy;
end;

procedure TEditorStatusBar.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  FHintPanel := nil;
end;

function TEditorStatusBar.ComputeSnapshot: string;
begin
  // 보일 글자를 모두 이어 붙여 「바뀌었나」만 가린다.
  var LBuilder := TStringBuilder.Create;
  try
    for var I := 0 to FPanels.Count - 1 do
    begin
      LBuilder.Append(PanelText(FPanels[I])).Append(#1);
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

procedure TEditorStatusBar.CreateParams(var AParams: TCreateParams);
begin
  inherited CreateParams(AParams);

  // 자식 컨트롤 자리를 부모가 다시 칠하지 않게 — 캐럿이 움직일 때마다 깜빡였다.
  AParams.Style := AParams.Style or WS_CLIPCHILDREN;
end;

procedure TEditorStatusBar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 색 — 스타일 시트(StyleClass) > 프로퍼티 > 테마 순. 다른 띠 위에 얹을 때(편집기 아래 보기 탭 줄 등)
    시트로 그 띠의 바탕·선 색을 받아 한 줄로 보이게 한다. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBg := PlainColor;
  var LFg := Font.Color;
  var LLine := FSeparatorColor;

  if UseTheme then
  begin
    LBg := PickColor(LStyle.Bg, Theme('statusbar.bg'));
    LFg := PickColor(LStyle.Fg, Theme('statusbar.fg'));
  end;

  if LLine = clNone then
  begin
    LLine := PickColor(LStyle.BorderColor, Theme('statusbar.border'));
  end;

  ACanvas.FillRect(ClientRect, LBg);
  ACanvas.DrawHLine(0, ClientWidth, 0, LLine);
  ACanvas.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);

  var LRects := PanelRects;
  var LLastShown := -1;

  for var I := 0 to High(LRects) do
  begin
    if LRects[I].Width > 0 then
    begin
      LLastShown := I;
    end;
  end;

  for var I := 0 to High(LRects) do
  begin
    var LRect := LRects[I];
    if LRect.Width <= 0 then
    begin
      Continue;
    end;

    var LPanel := FPanels[I];
    var LDefaultDraw := True;

    if Assigned(FOnDrawPanel) then
    begin
      FOnDrawPanel(Self, LPanel, ACanvas, LRect, LDefaultDraw);
    end;

    if LDefaultDraw then
    begin
      var LColor := LFg;

      // 기록 중인 매크로는 놓치면 안 되는 상태다 — 녹음 표시처럼 붉게 그린다.
      if (LPanel.Kind = spkMacro) and Assigned(FEditor) and (FEditor.MacroState = msRecording) then
      begin
        LColor := Theme('status.danger');
      end;

      var LTextRect := LRect;
      Inc(LTextRect.Left, Sc(PANEL_PADDING));
      Dec(LTextRect.Right, Sc(PANEL_PADDING));

      if LPanel.IconName <> '' then
      begin
        var LIcon := Sc(ICON_SIZE);
        SvgIcons.Draw(LPanel.IconName, ACanvas, LTextRect.Left, LRect.Top + (LRect.Height - LIcon) div 2, LIcon,
          LColor);
        Inc(LTextRect.Left, LIcon + Sc(ICON_GAP));
      end;

      var LText := PanelText(LPanel);
      if (LText <> '') and (LTextRect.Right > LTextRect.Left) then
      begin
        ACanvas.DrawTextRect(LTextRect, LText, LPanel.Alignment, LColor, 1.0, 0, True);
      end;
    end;

    if I < LLastShown then
    begin
      ACanvas.DrawVLine(LRect.Right - 1, Sc(4), ClientHeight - Sc(4), LLine);
    end;
  end;
end;

procedure TEditorStatusBar.HandleCaretChanged(const ASender: TObject; const X, Y, AOffset: Integer);
begin
  if Assigned(FOrigOnCaretChanged) then
  begin
    FOrigOnCaretChanged(ASender, X, Y, AOffset);
  end;

  UpdateStatus;
end;

procedure TEditorStatusBar.HandleChange(ASender: TObject);
begin
  if Assigned(FOrigOnChange) then
  begin
    FOrigOnChange(ASender);
  end;

  UpdateStatus;
end;

procedure TEditorStatusBar.HandleCommandProcessed(const ASender: TObject; var ACommand: TTextEditorCommand;
  const AChar: Char; const AData: Pointer);
begin
  if Assigned(FOrigOnCommandProcessed) then
  begin
    FOrigOnCommandProcessed(ASender, ACommand, AChar, AData);
  end;

  // 캐럿이 움직이지 않는 상태 변화(삽입/덮어쓰기 전환 등)도 곧바로 보이게.
  UpdateStatus;
end;

procedure TEditorStatusBar.HandleTimer(ASender: TObject);
begin
  // 편집기 사건 밖에서 바뀌는 상태(액션으로 시작한 매크로 기록 등)를 보강한다. 바뀐 때만 다시 그리므로 유휴 비용은 거의 없다.
  UpdateStatus;
end;

procedure TEditorStatusBar.HookEditor;
begin
  if not Assigned(FEditor) then
  begin
    Exit;
  end;

  FOrigOnCaretChanged := FEditor.OnCaretChanged;
  FOrigOnChange := FEditor.OnChange;
  FOrigOnCommandProcessed := FEditor.OnCommandProcessed;
  FEditor.OnCaretChanged := HandleCaretChanged;
  FEditor.OnChange := HandleChange;
  FEditor.OnCommandProcessed := HandleCommandProcessed;

  if not (csDesigning in ComponentState) then
  begin
    FTimer.Enabled := True;
  end;
end;

function TEditorStatusBar.IsPanelShown(APanel: TEditorStatusPanel): Boolean;
begin
  Result := APanel.Spring or (APanel.IconName <> '') or (PanelText(APanel) <> '');
end;

function TEditorStatusBar.MeasureText(const AText: string): Integer;
begin
  FMeasureCanvas.PPI := CurrentPPI;
  FMeasureCanvas.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  Result := FMeasureCanvas.TextWidth(AText);
end;

procedure TEditorStatusBar.MouseMove(AShift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(AShift, X, Y);

  // 칸마다 다른 풍선 도움말 — 칸이 바뀔 때만 바꾸고 떠 있는 것을 거둔다.
  var LPanel := PanelAtX(X);
  if LPanel = FHintPanel then
  begin
    Exit;
  end;

  FHintPanel := LPanel;

  if Assigned(LPanel) then
  begin
    Hint := LPanel.Hint;
  end
  else
  begin
    Hint := '';
  end;

  Application.CancelHint;
end;

procedure TEditorStatusBar.MouseUp(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(AButton, AShift, X, Y);

  var LPanel := PanelAtX(X);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  var LHandled := False;
  if Assigned(FOnPanelClick) then
  begin
    FOnPanelClick(Self, LPanel, AButton, LHandled);
  end;

  if LHandled or not Assigned(FEditor) then
  begin
    Exit;
  end;

  // 내장 동작 — 매크로: 왼쪽 단추로 기록 시작/중지, 오른쪽 단추로 재생. 확대: 왼쪽 확대·오른쪽 축소·가운데 100%.
  case LPanel.Kind of
    spkMacro:
      begin
        if AButton = mbLeft then
        begin
          FEditor.MacroRecordToggle;
        end
        else
        if AButton = mbRight then
        begin
          FEditor.MacroPlay;
        end;
      end;
    spkZoom:
      begin
        if AButton = mbLeft then
        begin
          FEditor.ZoomIn;
        end
        else
        if AButton = mbRight then
        begin
          FEditor.ZoomOut;
        end
        else
        if AButton = mbMiddle then
        begin
          FEditor.ZoomReset;
        end;
      end;
  end;

  UpdateStatus;
end;

procedure TEditorStatusBar.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);

  if (Operation = opRemove) and (AComponent = FEditor) then
  begin
    // 편집기가 해제되는 중 — 처리기를 되돌리지 않고 참조만 놓는다.
    FEditor := nil;
    FOrigOnCaretChanged := nil;
    FOrigOnChange := nil;
    FOrigOnCommandProcessed := nil;
    FTimer.Enabled := False;
  end;
end;

function TEditorStatusBar.PanelAtX(const AX: Integer): TEditorStatusPanel;
begin
  Result := nil;

  var LRects := PanelRects;
  for var I := 0 to High(LRects) do
  begin
    if (LRects[I].Width > 0) and (AX >= LRects[I].Left) and (AX < LRects[I].Right) then
    begin
      Exit(FPanels[I]);
    end;
  end;
end;

function TEditorStatusBar.PanelRects: TArray<TRect>;
begin
  Result := nil;
  if FPanels.Count = 0 then
  begin
    Exit;
  end;

  // 1차 — 고정·자동 폭을 빼고 남는 폭과 spring 개수를 센다.
  var LRemaining := ClientWidth;
  var LSpringCount := 0;

  for var I := 0 to FPanels.Count - 1 do
  begin
    var LPanel := FPanels[I];
    if LPanel.Spring then
    begin
      Inc(LSpringCount);
    end
    else
    begin
      Dec(LRemaining, PanelWidth(LPanel));
    end;
  end;

  if LRemaining < 0 then
  begin
    LRemaining := 0;
  end;

  // 2차 — 왼쪽부터 놓는다.
  SetLength(Result, FPanels.Count);
  var LX := 0;

  for var I := 0 to FPanels.Count - 1 do
  begin
    var LPanel := FPanels[I];
    var LWidth := 0;

    if LPanel.Spring then
    begin
      if LSpringCount > 0 then
      begin
        LWidth := LRemaining div LSpringCount;
      end;
    end
    else
    begin
      LWidth := PanelWidth(LPanel);
    end;

    Result[I] := Rect(LX, 1, LX + LWidth, ClientHeight);
    Inc(LX, LWidth);
  end;
end;

function TEditorStatusBar.PanelText(APanel: TEditorStatusPanel): string;
begin
  Result := '';

  case APanel.Kind of
    spkText,
    spkCustom:
      begin
        Result := APanel.Text;
      end;
    spkLanguage:
      begin
        Result := FLanguage;
      end;
    spkEncoding:
      begin
        Result := FEncoding;
      end;
    spkLineEnding:
      begin
        Result := FLineEnding;
      end;
  end;

  if Assigned(FEditor) then
  begin
    case APanel.Kind of
      spkCaret:
        begin
          var LPos := FEditor.GetCursorPosition;
          Result := Format(SSCEditorStatusCaret, [LPos.Line, LPos.Column]);
        end;
      spkSelection:
        begin
          if FEditor.SelectionAvailable then
          begin
            Result := Format(SSCEditorStatusSelection, [FEditor.SelectionLength]);
          end;
        end;
      spkInsertMode:
        begin
          if FEditor.OvertypeMode = omOverwrite then
          begin
            Result := SSCEditorStatusOverwrite;
          end
          else
          begin
            Result := SSCEditorStatusInsert;
          end;
        end;
      spkModified:
        begin
          if FEditor.Modified then
          begin
            Result := SSCEditorStatusModified;
          end;
        end;
      spkZoom:
        begin
          var LZoom := FEditor.ZoomPercentage;
          if LZoom <= 0 then
          begin
            LZoom := 100;
          end;

          Result := Format('%d%%', [LZoom]);
        end;
      spkMacro:
        begin
          // 주의: 쉬고 있을 때도 「매크로」를 보인다 — 이 칸이 매크로 기능의 들머리라 비우면 찾을 수 없다.
          case FEditor.MacroState of
            msRecording:
              begin
                Result := SSCEditorStatusMacroRecording;
              end;
            msPlaying:
              begin
                Result := SSCEditorStatusMacroPlaying;
              end;
            msPaused:
              begin
                Result := SSCEditorStatusMacroPaused;
              end;
          else
            begin
              Result := SSCEditorStatusMacro;
            end;
          end;
        end;
    end;
  end;

  if Assigned(FOnGetPanelText) then
  begin
    FOnGetPanelText(Self, APanel, Result);
  end;
end;

function TEditorStatusBar.PanelWidth(APanel: TEditorStatusPanel): Integer;
begin
  if not IsPanelShown(APanel) then
  begin
    Exit(0);
  end;

  if APanel.Width > 0 then
  begin
    Exit(Sc(APanel.Width));
  end;

  Result := MeasureText(PanelText(APanel)) + Sc(PANEL_PADDING) * 2;

  if APanel.IconName <> '' then
  begin
    Inc(Result, Sc(ICON_SIZE) + Sc(ICON_GAP));
  end;
end;

procedure TEditorStatusBar.SetEditor(const AValue: TCodeEditor);
begin
  if FEditor = AValue then
  begin
    Exit;
  end;

  if Assigned(FEditor) then
  begin
    UnhookEditor;
    FEditor.RemoveFreeNotification(Self);
  end;

  FEditor := AValue;

  if Assigned(FEditor) then
  begin
    FEditor.FreeNotification(Self);
    HookEditor;
  end;

  UpdateStatus;
  Invalidate;
end;

procedure TEditorStatusBar.SetEncoding(const AValue: string);
begin
  if FEncoding <> AValue then
  begin
    FEncoding := AValue;
    UpdateStatus;
  end;
end;

procedure TEditorStatusBar.SetFocus;
begin
  if not CanTakeFocus(Self) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

procedure TEditorStatusBar.SetLanguage(const AValue: string);
begin
  if FLanguage <> AValue then
  begin
    FLanguage := AValue;
    UpdateStatus;
  end;
end;

procedure TEditorStatusBar.SetLineEnding(const AValue: string);
begin
  if FLineEnding <> AValue then
  begin
    FLineEnding := AValue;
    UpdateStatus;
  end;
end;

procedure TEditorStatusBar.SetPanels(const AValue: TEditorStatusPanels);
begin
  FPanels.Assign(AValue);
end;

procedure TEditorStatusBar.SetSeparatorColor(const AValue: TColor);
begin
  if FSeparatorColor <> AValue then
  begin
    FSeparatorColor := AValue;
    Invalidate;
  end;
end;

procedure TEditorStatusBar.UnhookEditor;
begin
  if not Assigned(FEditor) then
  begin
    Exit;
  end;

  FTimer.Enabled := False;
  FEditor.OnCaretChanged := FOrigOnCaretChanged;
  FEditor.OnChange := FOrigOnChange;
  FEditor.OnCommandProcessed := FOrigOnCommandProcessed;
  FOrigOnCaretChanged := nil;
  FOrigOnChange := nil;
  FOrigOnCommandProcessed := nil;
end;

procedure TEditorStatusBar.UpdateStatus;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LSnapshot := ComputeSnapshot;
  if LSnapshot <> FLastSnapshot then
  begin
    FLastSnapshot := LSnapshot;
    Invalidate;
  end;
end;

function TEditorStatusBar.UIARole: TUIARole;
begin
  Result := urStatusBar;
end;

function TEditorStatusBar.UIAName: string;
begin
  Result := Name;
end;

function TEditorStatusBar.UIAValue: string;
begin
  Result := '';

  for var I := 0 to FPanels.Count - 1 do
  begin
    var LText := PanelText(FPanels[I]);
    if LText = '' then
    begin
      Continue;
    end;

    if Result <> '' then
    begin
      Result := Result + ' | ';
    end;

    Result := Result + LText;
  end;
end;

function TEditorStatusBar.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TEditorStatusBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TEditorStatusBar.UIAInvoke;
begin
  // Invoke 패턴을 내지 않는다.
end;

function TEditorStatusBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TEditorStatusBar.UIAToggle;
begin
  // Toggle 패턴을 내지 않는다.
end;

function TEditorStatusBar.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TEditorStatusBar.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — 값은 편집기 상태에서 온다.
end;

function TEditorStatusBar.UIAElements: TUIAElements;
begin
  Result := nil;

  var LRects := PanelRects;
  for var I := 0 to High(LRects) do
  begin
    if LRects[I].Width <= 0 then
    begin
      Continue;
    end;

    var LTopLeft := ClientToScreen(LRects[I].TopLeft);
    var LBottomRight := ClientToScreen(LRects[I].BottomRight);
    var LElement := Default(TUIAElement);

    LElement.Id := I;   // Panels 인덱스 — Invoke 가 클릭과 같은 칸을 가리킨다
    LElement.ParentId := -1;
    LElement.Role := urText;
    LElement.Name := PanelText(FPanels[I]);
    LElement.Value := LElement.Name;
    LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBottomRight.X, LBottomRight.Y);
    LElement.Enabled := Enabled;
    LElement.Level := 0;

    // 처리기가 없으면 눌러도 아무 일이 없다 — 죽은 패턴을 광고하지 않는다.
    if Assigned(FOnPanelClick) then
    begin
      LElement.Patterns := [upInvoke];
    end;

    Result := Result + [LElement];
  end;
end;

procedure TEditorStatusBar.UIAElementInvoke(const AId: Integer);
begin
  if (AId < 0) or (AId >= FPanels.Count) or not Assigned(FOnPanelClick) then
  begin
    Exit;
  end;

  var LHandled := False;
  FOnPanelClick(Self, FPanels[AId], mbLeft, LHandled);
end;

procedure TEditorStatusBar.UIAElementSelect(const AId: Integer);
begin
  // 칸에 선택 상태가 없다.
end;

procedure TEditorStatusBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 펼침 개념이 없다.
end;

function TEditorStatusBar.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TEditorStatusBar.UIASelectSelf;
begin
  // 선택 항목형 컨트롤이 아니다.
end;

procedure TEditorStatusBar.UIAElementToggle(const AId: Integer);
begin
  // 켜고 끌 요소가 없다.
end;

function TEditorStatusBar.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TEditorStatusBar.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴을 내지 않는다.
end;

function TEditorStatusBar.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TEditorStatusBar.UIAExpandSelf(const AExpand: Boolean);
begin
  // 펼침 개념이 없다.
end;
{$ENDREGION}

var
  StatusBarResStrings: array[0..8] of TResStringItem;

initialization
  StatusBarResStrings[0].Res := @SSCEditorStatusCaret; StatusBarResStrings[0].Name := 'SSCEditorStatusCaret';
  StatusBarResStrings[1].Res := @SSCEditorStatusSelection; StatusBarResStrings[1].Name := 'SSCEditorStatusSelection';
  StatusBarResStrings[2].Res := @SSCEditorStatusInsert; StatusBarResStrings[2].Name := 'SSCEditorStatusInsert';
  StatusBarResStrings[3].Res := @SSCEditorStatusOverwrite; StatusBarResStrings[3].Name := 'SSCEditorStatusOverwrite';
  StatusBarResStrings[4].Res := @SSCEditorStatusModified; StatusBarResStrings[4].Name := 'SSCEditorStatusModified';
  StatusBarResStrings[5].Res := @SSCEditorStatusMacro; StatusBarResStrings[5].Name := 'SSCEditorStatusMacro';
  StatusBarResStrings[6].Res := @SSCEditorStatusMacroRecording; StatusBarResStrings[6].Name := 'SSCEditorStatusMacroRecording';
  StatusBarResStrings[7].Res := @SSCEditorStatusMacroPlaying; StatusBarResStrings[7].Name := 'SSCEditorStatusMacroPlaying';
  StatusBarResStrings[8].Res := @SSCEditorStatusMacroPaused; StatusBarResStrings[8].Name := 'SSCEditorStatusMacroPaused';
  RegisterLangStrings('Vcl.TextEditor.StatusBar', StatusBarResStrings);

finalization
  UnregisterLangStrings(StatusBarResStrings);

end.
