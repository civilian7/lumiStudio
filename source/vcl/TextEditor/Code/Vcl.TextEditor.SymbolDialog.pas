{ TextEditor.SCSymbolDialog: a window for picking and inserting emoji and symbols.

  Markdown documents often contain emoji (especially text written by AI), and the only way to insert them is the
  Windows emoji panel (Win+.). That cannot be searched in Korean and does not contain punctuation
  symbols such as arrows and box-drawing lines at all. This window gathers both in one place by category.
  Warning: the search box was removed (of little use in an insert window). The dictionary's search words
  (<c>SymbolMatch</c>) remain for other uses.

  Warning: a new grid is drawn. <c>TSwatchGrid</c> is for color arrays only and has no scrolling. Here 646
  items must be held, so scrolling, filtering and text drawing are needed; but the cell calculation
  (CellRect/IndexAt) and the structure that keeps the hover position and the keyboard position apart follow
  it as is.

  Warning: it only picks. The caller does the inserting: whether into an editor, a WYSIWYG view or another
  box is not this window's business. }
unit Vcl.TextEditor.SymbolDialog;

{$I Vcl.TextEditor.Defines.inc}

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.Edit,
  Vcl.Buttons,
  Vcl.ListBox,
  Vcl.RangeControls,
  Vcl.DialogFooter,
  Vcl.TextEditor.Symbols;
{$ENDREGION}

type
  /// <summary>A control that lays out the filtered characters in a grid and lets one be picked.</summary>
  TSymbolGrid = class(TCustomControl)
  strict private
    FItems: TSymbolItems;
    /// <summary>Keyboard and selection position. Kept apart from hover: merged into one, merely passing the mouse
    ///   over would change the selection, and the description line below would point to something never
    ///   touched.</summary>
    FIndex: Integer;
    FHoverIndex: Integer;
    FScrollY: Integer;
    FCellSize: Integer;

    FOnChange: TNotifyEvent;
    FOnChoose: TNotifyEvent;

    function  GetCols: Integer;
    function  GetRows: Integer;
    function  GetSelected: TSymbolItem;
    function  MaxScroll: Integer;
    procedure SetIndex(AValue: Integer);
    procedure SetScrollY(AValue: Integer);
    /// <summary>Shows the name and search words of the pointed cell in a tooltip.</summary>
    procedure UpdateHoverHint;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure DblClick; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    /// <summary>The grid receives the arrow keys.</summary>
    /// <remarks>Warning: without this the VCL consumes the arrows as focus movement (dialog keys) and they
    ///   do not reach <c>KeyDown</c>.</remarks>
    function  WantKeyDlgCode: Word; override;
    /// <summary>The grid receives Enter, which adds to the collection.</summary>
    /// <remarks>Warning: without this the VCL treats Enter as a dialog key, pressing the form's default
    ///   button and closing the window. Solving it with <c>DLGC_WANTALLKEYS</c> would swallow Esc too and make the
    ///   window impossible to close, so only Enter is requested.</remarks>
    procedure CMWantSpecialKey(var AMsg: TCMWantSpecialKey); message CM_WANTSPECIALKEY;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Outer rectangle of one cell (client coordinates, scroll applied).</summary>
    function  CellRect(AIndex: Integer): TRect;
    /// <summary>Index of the cell at that position. -1 if there is none.</summary>
    function  IndexAt(AX, AY: Integer): Integer;
    /// <summary>Scrolls so that the picked cell is on screen.</summary>
    procedure EnsureVisible;
    /// <summary>Swaps what is shown. The position goes back to the start.</summary>
    procedure SetItems(const AValue: TSymbolItems);
    /// <summary>Values needed to handle vertical scrolling: the window puts them on the scroll bar.</summary>
    function  ContentHeight: Integer;

    property Count: Integer read GetRows;
    property ItemIndex: Integer read FIndex write SetIndex;
    /// <summary>The picked item. An empty record if nothing is picked.</summary>
    property Selected: TSymbolItem read GetSelected;
    property ScrollY: Integer read FScrollY write SetScrollY;

    /// <summary>When the picked position changes.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>When confirming (double-click, Enter).</summary>
    property OnChoose: TNotifyEvent read FOnChoose write FOnChoose;

  public
    function AutomationKind: TAutomationKind; override;
  end;

  /// <summary>A dialog for picking and inserting emoji and symbols.</summary>
  TSymbolDialog = class(TReadyDialog)
  private
    FGroups: TListBox;
    FGrid: TSymbolGrid;
    FBar: TScrollBar;
    { The collection: the edit box at the left of the footer. "What has been picked" must be visible for one to want to
      collect several.
      Warning: it can be edited by hand (items are deleted directly in the box instead of a "remove one"
      button). So the text to insert is the text of this box as is. }
    FBasket: TEdit;
    FFooter: TDialogFooter;

    { Warning: items are collected and inserted all at once. Emoji like <c>✅ ⚠️ 📌</c> are often inserted several
      in a row, and if the window closed after each pick, the same window would have to be reopened three or
      four times. Double-click (or Enter) collects, and OK hands them over at once.
      Warning: still, pressing OK with nothing collected inserts the one pointed at.
      Warning: this array is used only to update the recent list: the box decides the text to insert. }
    FPicked: TArray<string>;
    FText: string;
    /// <summary>Keeps the scroll bar and the grid from pushing each other back.</summary>
    FSyncing: Boolean;
    /// <summary>Changing the category selection while refilling re-enters through <c>OnSelect</c>: blocked so that it
    ///   runs only once.</summary>
    FFilling: Boolean;

    procedure BuildContent;
    procedure Refill;
    procedure RefillCore;
    procedure SyncBar;
    /// <summary>Places the collection box from the left of the footer up to the buttons (the footer places only the
    ///   buttons).</summary>
    procedure LayoutFooter;

    procedure DoGroupSelect(ASender: TObject; AIndex: Integer);
    procedure DoGridChange(ASender: TObject);
    procedure DoGridChoose(ASender: TObject);
    procedure DoBarChange(ASender: TObject);
    { Adds one more to the collection (adding the same character again is allowed: one may want to write "✅✅"). }
    procedure PickCurrent;
    procedure DoBasketChange(ASender: TObject);
    procedure DoFooterClick(AButton: TDialogButton);
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
    procedure DoShow; override;
    procedure DoStartUp; override;
    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
    procedure Resize; override;
  public
    /// <summary>Shows the window for picking characters: several can be collected.</summary>
    /// <param name="AText">The collected characters joined. Not touched on cancel.</param>
    /// <returns>True if OK was pressed.</returns>
    /// <remarks>
    ///   Warning: picked characters come to the front of the recent list through <see cref="SymbolTouch"/>.
    ///   Saving that list is the caller's job (<see cref="SymbolRecentText"/>).
    /// </remarks>
    class function Execute(out AText: string): Boolean; static;
  end;

/// <summary>Picks one emoji or symbol: a short name for <see cref="TSymbolDialog.Execute"/>.</summary>
function PickSymbol(out AText: string): Boolean;

resourcestring
  STextEditorSymbolDialogCaption = '기호 넣기';
  STextEditorSymbolDialogBasketPlaceholder = '두 번 누르거나 Enter 로 담습니다';
  STextEditorSymbolDialogAllTabFormat = '전체 (%d)';
  STextEditorSymbolDialogRecentTab = '최근 쓴 것';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Vcl.WinForms,       { Application.CancelHint - 칸을 옮길 때 말풍선을 새로 띄운다 }
  Vcl.Graphics,
  Vcl.HintWindow,    { HintText - 제목 + 설명 두 줄 }
  Vcl.Themes,
  System.Lang;
{$ENDREGION}

const
  { 96DPI 기준 배치값 }
  { 주의: 창 크기·분류 폭·칸 높이는 LumiMD 의 다른 고르는 창(코드 조각·클립아트)과 <b>같은 값</b>이다
    — 나란히 쓰이는 창들이라 열 때마다 크기가 튀거나 왼쪽 폭이 달라지면 안 된다. }
  CDlgW = 760;
  CDlgH = 540;
  CPad = 14;
  CGap = 8;
  CCell = 38;
  CListW = 150;
  CBarW = 14;
  CRowH = 30;

  { 주의: 글자 크기는 pt 다 — DPI 를 곱하지 않는다(Vcl.Controls 의 ZoomFactor 설명 참조). }
  CGlyphPt = 17.0;

  { 갈래 목록의 앞 두 줄 — 데이터의 갈래가 아니라 <b>보는 방식</b>이다. }
  { 주의: 「전체」가 맨 위다 — 다른 고르는 창과 같은 자리. }
  LIST_ALL = 0;
  LIST_RECENT = 1;
  LIST_FIRST_GROUP = 2;

{$REGION 'TSymbolGrid'}

constructor TSymbolGrid.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];
  FIndex := -1;
  FHoverIndex := -1;
  FCellSize := CCell;
  TabStop := True;
end;

procedure TSymbolGrid.CreateParams(var Params: TCreateParams);
begin
  inherited;

  Params.Style := Params.Style or WS_TABSTOP;
end;

function TSymbolGrid.GetCols: Integer;
begin
  Result := Max(1, (ClientWidth - Sc(4)) div Sc(FCellSize));
end;

function TSymbolGrid.GetRows: Integer;
begin
  Result := (Length(FItems) + GetCols - 1) div GetCols;
end;

function TSymbolGrid.ContentHeight: Integer;
begin
  Result := GetRows * Sc(FCellSize) + Sc(4);
end;

function TSymbolGrid.MaxScroll: Integer;
begin
  Result := Max(0, ContentHeight - ClientHeight);
end;

function TSymbolGrid.CellRect(AIndex: Integer): TRect;
begin
  var LCols := GetCols;
  var LSize := Sc(FCellSize);
  var LCol := AIndex mod LCols;
  var LRow := AIndex div LCols;
  var LX := Sc(2) + LCol * LSize;
  var LY := Sc(2) + LRow * LSize - FScrollY;

  Result := Rect(LX, LY, LX + LSize, LY + LSize);
end;

function TSymbolGrid.IndexAt(AX, AY: Integer): Integer;
begin
  var LCols := GetCols;
  var LSize := Sc(FCellSize);
  var LCol := (AX - Sc(2)) div LSize;
  var LRow := (AY - Sc(2) + FScrollY) div LSize;

  if (LCol < 0) or (LCol >= LCols) or (LRow < 0) or (AX < Sc(2)) then
  begin
    Exit(-1);
  end;

  Result := LRow * LCols + LCol;

  if (Result < 0) or (Result > High(FItems)) then
  begin
    Result := -1;
  end;
end;

function TSymbolGrid.GetSelected: TSymbolItem;
begin
  if (FIndex >= 0) and (FIndex <= High(FItems)) then
  begin
    Exit(FItems[FIndex]);
  end;

  Result := Default(TSymbolItem);
end;

procedure TSymbolGrid.SetItems(const AValue: TSymbolItems);
begin
  FItems := AValue;
  FHoverIndex := -1;
  FScrollY := 0;
  FIndex := -1;

  { 첫 칸을 골라 둔다 — 걸러낸 뒤 곧바로 Enter 를 치는 것이 가장 흔한 쓰임이다. }
  if Length(FItems) > 0 then
  begin
    FIndex := 0;
  end;

  Invalidate;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TSymbolGrid.SetIndex(AValue: Integer);
begin
  if Length(FItems) = 0 then
  begin
    AValue := -1;
  end
  else
  begin
    AValue := EnsureRange(AValue, 0, High(FItems));
  end;

  if FIndex = AValue then
  begin
    Exit;
  end;

  FIndex := AValue;
  EnsureVisible;
  Invalidate;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TSymbolGrid.SetScrollY(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 0, MaxScroll);

  if FScrollY = AValue then
  begin
    Exit;
  end;

  FScrollY := AValue;
  Invalidate;
end;

procedure TSymbolGrid.EnsureVisible;
begin
  if FIndex < 0 then
  begin
    Exit;
  end;

  { 주의: 스크롤을 뺀 <b>내용 좌표</b>로 잰다 — 화면 좌표로 재면 이미 스크롤이 섞여 있어
    한 번 더 빼는 셈이 된다. }
  var LSize := Sc(FCellSize);
  var LTop := Sc(2) + (FIndex div GetCols) * LSize;

  if LTop < FScrollY then
  begin
    ScrollY := LTop;
  end
  else
  if LTop + LSize > FScrollY + ClientHeight then
  begin
    ScrollY := LTop + LSize - ClientHeight;
  end;
end;

procedure TSymbolGrid.Resize;
begin
  inherited;

  { 폭이 바뀌면 열 수가 바뀌어 고른 칸의 줄이 달라진다 — 스크롤도 함께 맞춘다. }
  ScrollY := FScrollY;
  EnsureVisible;
  Invalidate;
end;

function TSymbolGrid.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TSymbolGrid.CMWantSpecialKey(var AMsg: TCMWantSpecialKey);
begin
  inherited;

  if AMsg.CharCode = VK_RETURN then
  begin
    AMsg.Result := 1;
  end;
end;

procedure TSymbolGrid.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    UpdateHoverHint;
    Invalidate;
  end;
end;

procedure TSymbolGrid.DblClick;
begin
  inherited;

  if (FIndex >= 0) and Assigned(FOnChoose) then
  begin
    FOnChoose(Self);
  end;
end;

function TSymbolGrid.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  ScrollY := FScrollY - (AWheelDelta div WHEEL_DELTA) * Sc(FCellSize);

  Result := True;
end;

procedure TSymbolGrid.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  if Length(FItems) = 0 then
  begin
    Exit;
  end;

  var LCols := GetCols;
  var LPage := Max(1, ClientHeight div Sc(FCellSize)) * LCols;
  var LNew := Max(0, FIndex);

  case Key of
    VK_LEFT:   Dec(LNew);
    VK_RIGHT:  Inc(LNew);
    VK_UP:     Dec(LNew, LCols);
    VK_DOWN:   Inc(LNew, LCols);
    VK_PRIOR:  Dec(LNew, LPage);
    VK_NEXT:   Inc(LNew, LPage);
    VK_HOME:   LNew := 0;
    VK_END:    LNew := High(FItems);
    VK_RETURN:
      begin
        Key := 0;

        if Assigned(FOnChoose) then
        begin
          FOnChoose(Self);
        end;

        Exit;
      end;
  else
    Exit;
  end;

  Key := 0;
  ItemIndex := EnsureRange(LNew, 0, High(FItems));
end;

procedure TSymbolGrid.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  var LIndex := IndexAt(AX, AY);

  if LIndex >= 0 then
  begin
    ItemIndex := LIndex;
  end;
end;

procedure TSymbolGrid.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LIndex := IndexAt(AX, AY);

  if LIndex <> FHoverIndex then
  begin
    FHoverIndex := LIndex;
    UpdateHoverHint;
    Invalidate;
  end;
end;

procedure TSymbolGrid.UpdateHoverHint;
begin
  { 주의: <b>아래 설명 줄만으로는 모자란다.</b> 그 줄은 <b>고른 것</b>을 가리키는데(FIndex),
    눈은 <b>가리킨 것</b>을 보고 있다(FHoverIndex) — 격자를 훑는 동안 손은 아직 아무것도
    고르지 않았으므로, 훑어보는 내내 설명 줄은 딴 글자를 말하고 있다.
    주의: 그래서 <b>가리킨 칸</b>의 이름과 찾을 말을 말풍선으로 낸다(사용자 지시 2026-09-13).
    주의: <c>HintText</c> 로 <b>제목 + 설명</b> 두 줄을 만든다 — 이 저장소의 다른 힌트와
      같은 모양이라야 같은 물건으로 읽힌다. }
  var LHint := '';

  if (FHoverIndex >= 0) and (FHoverIndex <= High(FItems)) then
  begin
    var LItem := FItems[FHoverIndex];

    { 주의: 찾을 말이 없으면 제목만 낸다 — 빈 설명 줄이 붙은 말풍선은 뭔가 빠진 것처럼 보인다. }
    LHint := HintText(LItem.Text + '   ' + LItem.Name, LItem.Keys.Trim);
  end;

  if Hint <> LHint then
  begin
    Hint := LHint;

    { 주의: 힌트를 <b>지금</b> 새로 띄우게 한다. 칸 사이를 옮겨 다닐 때 창이 이미 떠 있으면
      VCL 은 글만 바뀐 것을 알아채지 못하고 옛 글을 계속 보인다(TTabSet 과 같은 자리). }
    Application.CancelHint;
  end;

  { 주의: <c>ShowHint</c> 는 건드리지 않는다 — 여기서 끄면 <c>ParentShowHint</c> 연결이 끊겨
    그 뒤로 부모 설정을 따라가지 않는다. 힌트가 비면 VCL 이 알아서 안 띄운다. }
end;

procedure TSymbolGrid.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(Theme('control.bg'));

  { 주의: <b>글꼴을 하나만 준다.</b> 이모지와 괘선은 서로 다른 글꼴에 들어 있지만, DirectWrite 가
    없는 글자를 <b>스스로 대체 글꼴에서</b> 찾아 온다(Segoe UI Emoji 등). 글자마다 글꼴을
    갈아 끼우려 들면 오히려 대체가 끊겨 네모가 뜬다. }
  D2D.SetFont('Segoe UI', CGlyphPt * ZoomFactor);

  for var I := 0 to High(FItems) do
  begin
    var LCell := CellRect(I);

    { 화면 밖은 건너뛴다 — 646개를 다 그리면 스크롤이 눈에 띄게 끊긴다. }
    if (LCell.Bottom < 0) or (LCell.Top > ClientHeight) then
    begin
      Continue;
    end;

    if I = FIndex then
    begin
      D2D.FillRoundRect(LCell, Sc(4), Theme('accent'), 0.25);
      D2D.DrawRoundRectOutline(LCell, Sc(4), Theme('accent'), 1.0, 1.5);
    end
    else
    if I = FHoverIndex then
    begin
      D2D.FillRoundRect(LCell, Sc(4), Theme('accent'), 0.10);
    end;

    var LText := FItems[I].Text;

    { 키캡·변형 선택자가 붙은 것은 <b>이모지 글꼴로 직접</b> 그려야 갈라지지 않는다
      (SymbolNeedsEmojiFont 주석 참조). 재는 것도 같은 글꼴이라야 가운데가 맞는다. }
    if SymbolNeedsEmojiFont(LText) then
    begin
      D2D.SetFont(EMOJI_FONT, CGlyphPt * ZoomFactor);
    end
    else
    begin
      D2D.SetFont('Segoe UI', CGlyphPt * ZoomFactor);
    end;

    var LX := LCell.Left + (LCell.Width - D2D.TextWidth(LText)) div 2;
    var LY := LCell.Top + (LCell.Height - D2D.TextHeight(LText)) div 2;

    D2D.DrawText(LText, LX, LY, Theme('text'));
  end;
end;

{$ENDREGION}

{$REGION 'TSymbolDialog'}

procedure TSymbolDialog.InitializeNewForm;
begin
  inherited;

  Caption := SRes(@STextEditorSymbolDialogCaption);
end;

procedure TSymbolDialog.CreateControls;
begin
  { 주의: <b><c>InitializeNewForm</c> 에서 짓지 않는다.</b> 거기서는 PPI 가 아직 96 인데, 짓는 도중
    <c>ClientWidth</c> 대입이 창 핸들을 만들면 VCL 이 PPI 를 모니터 값으로 올리며 <b>자식만</b>
    키우고 창 크기는 건너뛴다(폼에 <c>sfWidth</c> 가 서 있으면 .dfm 용 <c>FClientWidth</c>=0 을
    기준으로 삼는다). 그래서 125% 에서 격자·스크롤바가 창 밖으로 나가 <b>오른쪽이 잘렸다</b>
    (실측 신고 2026-09-17, 프로브: 자식 오른쪽 끝 783 / 창 ClientWidth 648).
    여기서는 배율이 이미 확정돼 <c>Sc()</c> 로 준 창 크기와 자식이 같은 배율이다. }
  inherited;

  BuildContent;
end;

procedure TSymbolDialog.BuildContent;
begin
  { 주의: <b>창 크기를 내용에서 거꾸로 내지 않는다</b>(LumiMD 사용자 지시 2026-09-23: 「창 크기를
    통일하고, 좌측 사이드바의 선택방법도 통일」). 코드 조각·클립아트 창과 나란히 쓰이는데
    이 창만 640 폭으로 떠서, 이어 열면 창이 튀었다. 이제 크기를 먼저 정하고 안을 <b>정렬</b>로
    채운다 — 격자가 남는 자리를 먹는다.
    주의: <b>푸터를 먼저 세운다</b> — alBottom 이 자리를 잡은 뒤라야 본문(alClient)이 남은 자리를
    차지한다(C:\works\CLAUDE.md). }
  FFooter := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  FFooter.Parent := Self;
  { 주의: 단추 글자는 표준(확인·취소) 그대로 둔다(LumiMD 사용자 지시 2026-09-23 — 창마다 이름을
    짓지 않는다). }
  FFooter.OnClick := DoFooterClick;

  { 주의: <b>담은 것은 푸터 왼쪽에 둔다</b>(같은 날 지시). 본문 아래 따로 한 줄을 두면 격자가
    그만큼 낮아지고, 「고른 것 → 확인」이 한 줄에 서지 않는다.
    주의: 푸터는 단추만 앉히므로 자리는 <see cref="LayoutFooter"/> 가 잡는다. }
  FBasket := FFooter.AddControl<TEdit>('edtBasket', '', 0, 0, 200, CRowH);
  FBasket.Placeholder := SRes(@STextEditorSymbolDialogBasketPlaceholder);
  FBasket.ShowClearButton := True;
  FBasket.OnChange := DoBasketChange;

  var LBody := AddControl<TPanel>('pnlBody', '', alClient);
  LBody.Padding.SetBounds(Sc(CPad), Sc(CPad), Sc(CPad), Sc(CPad));

  { 주의: <b>찾는 칸도, 설명 줄도 두지 않는다</b>(LumiMD 사용자 지시 2026-09-23). 갈래를 누르고
    격자를 훑는다. 가리킨 글자의 이름·찾을 말은 격자의 <b>말풍선</b>이 보여 준다. }

  { ── 가운데: 분류 목록 · 격자 · 스크롤바 ──
    주의: 분류 목록은 코드 조각·클립아트 창과 같은 폭·같은 모양이다 — 맨 위가 「전체」, 한 번
    누르면 거른다. }
  FGroups := LBody.AddControl<TListBox>('lstGroups', '', alLeft);
  FGroups.Width := Sc(CListW);
  FGroups.AlignWithMargins := True;
  FGroups.Margins.SetBounds(0, 0, Sc(CGap), 0);
  FGroups.OnSelect := DoGroupSelect;

  FGroups.Add(SRes(@STextEditorSymbolDialogAllTabFormat, [Length(SymbolAll)]));
  FGroups.Add(SRes(@STextEditorSymbolDialogRecentTab));

  var LNames := SymbolGroupNames;
  var LCounts: TArray<Integer>;

  SetLength(LCounts, Length(LNames));

  for var LItem in SymbolAll do
  begin
    if (LItem.Group >= 0) and (LItem.Group < Length(LCounts)) then
    begin
      Inc(LCounts[LItem.Group]);
    end;
  end;

  for var I := 0 to High(LNames) do
  begin
    FGroups.Add(Format('%s (%d)', [LNames[I], LCounts[I]]));
  end;

  { 주의: <b>격자와 스크롤바를 테두리 있는 판 하나에 담는다</b>(사용자 지적 2026-09-23 — 왼쪽 목록은
    테두리가 있는데 격자만 없어 경계가 흐렸다). 격자에 직접 그리면 스크롤바가 테두리 <b>밖</b>에
    남는다. 판의 테두리 두께만큼 자식이 안으로 들어간다(<c>TBorderedControl.AdjustClientRect</c>). }
  var LGridBox := LBody.AddControl<TPanel>('pnlGrid', '', alClient);
  LGridBox.Border.Visible := True;

  FBar := LGridBox.AddControl<TScrollBar>('sbSymbols', '', alRight);
  FBar.Kind := sbVertical;
  FBar.Width := Sc(CBarW);
  FBar.OnChange := DoBarChange;

  FGrid := LGridBox.AddControl<TSymbolGrid>('grdSymbols', '', alClient);
  FGrid.OnChange := DoGridChange;
  FGrid.OnChoose := DoGridChoose;

  Width := Sc(CDlgW);
  Height := Sc(CDlgH);
end;

procedure TSymbolDialog.LayoutFooter;
begin
  if not Assigned(FFooter) or not Assigned(FBasket) then
  begin
    Exit;
  end;

  { 단추 가운데 가장 왼쪽 것 앞까지 쓴다. }
  var LRight := FFooter.ClientWidth;

  for var I := 0 to FFooter.ControlCount - 1 do
  begin
    var LCtl := FFooter.Controls[I];

    if (LCtl is TButton) and LCtl.Visible then
    begin
      LRight := Min(LRight, LCtl.Left);
    end;
  end;

  var LLeft := Sc(CPad);
  var LHeight := Sc(CRowH);

  FBasket.SetBounds(LLeft, (FFooter.ClientHeight - LHeight) div 2,
    Max(Sc(80), LRight - Sc(CGap * 2) - LLeft), LHeight);
end;

procedure TSymbolDialog.Resize;
begin
  inherited;

  { 격자 높이가 바뀌면 한 화면 분량도 바뀐다 — 스크롤바를 다시 맞춘다. }
  if Assigned(FGrid) and Assigned(FBar) then
  begin
    SyncBar;
  end;

  LayoutFooter;
end;

procedure TSymbolDialog.Refill;
begin
  if FFilling then
  begin
    Exit;
  end;

  FFilling := True;
  try
    RefillCore;
  finally
    FFilling := False;
  end;
end;

procedure TSymbolDialog.RefillCore;
begin
  var LGroup := -1;

  if FGroups.SelectedIndex = LIST_RECENT then
  begin
    FGrid.SetItems(SymbolRecent);
    SyncBar;

    Exit;
  end
  else
  if FGroups.SelectedIndex >= LIST_FIRST_GROUP then
  begin
    LGroup := FGroups.SelectedIndex - LIST_FIRST_GROUP;
  end;

  FGrid.SetItems(SymbolMatch('', LGroup));
  SyncBar;
end;

procedure TSymbolDialog.SyncBar;
begin
  FSyncing := True;
  try
    FBar.Min := 0;
    FBar.Max := Max(FGrid.ContentHeight, FGrid.ClientHeight);
    FBar.PageSize := FGrid.ClientHeight;
    FBar.SmallChange := MulDiv(CCell, CurrentPPI, 96);
    FBar.Position := FGrid.ScrollY;
  finally
    FSyncing := False;
  end;
end;

procedure TSymbolDialog.DoGroupSelect(ASender: TObject; AIndex: Integer);
begin
  Refill;
end;

procedure TSymbolDialog.DoGridChange(ASender: TObject);
begin
  if not FSyncing then
  begin
    SyncBar;
  end;
end;

procedure TSymbolDialog.DoGridChoose(ASender: TObject);
begin
  { 주의: <b>두 번 누르는 것은 「담기」이지 「끝내기」가 아니다.</b> 예전에는 여기서 창을 닫았는데,
    이모지는 여러 개를 잇달아 넣는 일이 잦아 그때마다 창을 다시 열어야 했다(사용자 지시). }
  PickCurrent;
end;

procedure TSymbolDialog.PickCurrent;
begin
  var LItem := FGrid.Selected;

  if LItem.Text = '' then
  begin
    Exit;
  end;

  FPicked := FPicked + [LItem.Text];

  { 주의: 칸 끝에 붙인다 — 사용자가 칸에서 지우거나 고친 것은 그대로 둔다. }
  FBasket.Text := FBasket.Text + LItem.Text;

  { 주의: <b>손으로 부른다</b> — <c>TEdit.Text</c> 세터는 <c>OnChange</c> 를 쏘지 않는다(사람이 친
    것만 쏜다). 기대고 있으면 담았는데도 확인이 꺼진 채로 남는다(사용자 신고 2026-09-23). }
  DoBasketChange(FBasket);
end;

procedure TSymbolDialog.DoBarChange(ASender: TObject);
begin
  if FSyncing then
  begin
    Exit;
  end;

  FGrid.ScrollY := FBar.Position;
end;

procedure TSymbolDialog.DoBasketChange(ASender: TObject);
begin
  { 주의: <b>담은 것이 있을 때만 확인을 켠다</b>(LumiMD 사용자 지시 2026-09-23). 예전에는 빈 채로
    눌러도 격자가 가리키는 글자를 대신 넣었는데, 격자에는 늘 무언가가 가리켜져 있어서
    「고르지 않았는데 들어간다」가 됐다. }
  FFooter.BtnOK.Enabled := FBasket.Text <> '';
end;

procedure TSymbolDialog.DoFooterClick(AButton: TDialogButton);
begin
  if AButton <> dbOK then
  begin
    ModalResult := mrCancel;

    Exit;
  end;

  { 주의: 확인은 담은 것이 있을 때만 켜진다(<see cref="DoBasketChange"/>) — 여기는 그 뒷받침이다. }
  if FBasket.Text = '' then
  begin
    Exit;
  end;

  FText := FBasket.Text;
  ModalResult := mrOk;
end;

procedure TSymbolDialog.DoShow;
begin
  inherited;

  FGroups.SelectedIndex := LIST_RECENT;

  { 최근이 비어 있으면 볼 것이 없다 — 처음 쓰는 사람이 빈 화면을 만나지 않게 한다. }
  if Length(SymbolRecent) = 0 then
  begin
    FGroups.SelectedIndex := LIST_FIRST_GROUP;
  end;

  Refill;
  LayoutFooter;
  DoBasketChange(Self);

  { 뜨자마자 화살표로 고를 수 있게 격자에 포커스를 준다. }
  if FGrid.CanFocus then
  begin
    FGrid.SetFocus;
  end;
end;

procedure TSymbolDialog.DoStartUp;
begin
  inherited;

  { 주의: 다 뜬 뒤 한 번 더 앉힌다 — 단추 자리는 배치가 끝나야 확정된다. }
  LayoutFooter;
end;

procedure TSymbolDialog.CMDialogKey(var AMsg: TCMDialogKey);
begin
  { Enter 는 「지금 가리키는 글자 담기」다 — 기본 단추로 새어 나가지 않게 단추들보다 먼저 받는다.
    주의: 담은 것 칸에서 누른 Enter 만은 확인이다 — 거기서 고치던 사람은 끝내려는 것이다. }
  if (AMsg.CharCode = VK_RETURN) and (GetKeyState(VK_SHIFT) >= 0) and (GetKeyState(VK_CONTROL) >= 0) and
    not FBasket.Focused then
  begin
    AMsg.Result := 1;
    DoGridChoose(Self);

    Exit;
  end;

  inherited;
end;

class function TSymbolDialog.Execute(out AText: string): Boolean;
begin
  AText := '';

  var LDlg := TSymbolDialog.CreateNew(nil);
  try
    Result := LDlg.ShowModal = mrOk;

    if Result then
    begin
      AText := LDlg.FText;

      { 주의: <b>담은 것을 <u>거꾸로</u> 훑는다.</b> Touch 는 맨 앞으로 끌어올리므로, 앞에서부터
        부르면 <b>먼저 고른 것이 맨 앞</b>에 남아 순서가 뒤집힌다. }
      for var LI := High(LDlg.FPicked) downto 0 do
      begin
        { 칸에서 지운 것은 최근 목록에 올리지 않는다. }
        if AText.Contains(LDlg.FPicked[LI]) then
        begin
          SymbolTouch(LDlg.FPicked[LI]);
        end;
      end;
    end;
  finally
    LDlg.Free;
  end;
end;

{$ENDREGION}

function PickSymbol(out AText: string): Boolean;
begin
  Result := TSymbolDialog.Execute(AText);
end;

function TSymbolGrid.AutomationKind: TAutomationKind;
begin
  Result := akDataGrid;
end;

var
  SymbolDialogResStrings: array[0..3] of TResStringItem;

initialization
  SymbolDialogResStrings[0].Res := @STextEditorSymbolDialogCaption; SymbolDialogResStrings[0].Name := 'STextEditorSymbolDialogCaption';
  SymbolDialogResStrings[1].Res := @STextEditorSymbolDialogBasketPlaceholder; SymbolDialogResStrings[1].Name := 'STextEditorSymbolDialogBasketPlaceholder';
  SymbolDialogResStrings[2].Res := @STextEditorSymbolDialogAllTabFormat; SymbolDialogResStrings[2].Name := 'STextEditorSymbolDialogAllTabFormat';
  SymbolDialogResStrings[3].Res := @STextEditorSymbolDialogRecentTab; SymbolDialogResStrings[3].Name := 'STextEditorSymbolDialogRecentTab';
  RegisterLangStrings('Vcl.TextEditor.SymbolDialog', SymbolDialogResStrings);

finalization
  UnregisterLangStrings(SymbolDialogResStrings);

end.
