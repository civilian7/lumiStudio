{ TextEditor.SCSymbolDialog — 이모지·기호를 골라 넣는 창.

  마크다운 문서에는 이모지가 흔히 들어가는데(특히 AI 가 쓴 글), 넣을 방법이 <b>윈도우 이모지
  판(Win+.)</b>밖에 없다. 그것은 한국어로 찾을 수 없고 화살표·괘선 같은 <b>문장 기호</b>는 아예
  담고 있지 않다. 이 창은 그 둘을 한자리에 <b>갈래별로</b> 모아 둔다.
  주의: 찾는 칸은 걷어냈다(LumiMD 사용자 지시 2026-09-23 — 삽입 창에서 효용이 낮다). 사전의
  찾을 말(<c>SymbolMatch</c>)은 다른 쓰임을 위해 남아 있다.

  주의: <b>격자를 새로 그린다.</b> <c>TSwatchGrid</c> 는 색 배열 전용이고 스크롤이 없다. 여기는
  646개를 담아야 하므로 스크롤·거르기·글자 그리기가 필요하다 — 다만 칸 계산(CellRect/IndexAt)과
  <b>호버 자리와 키보드 자리를 따로 두는</b> 짜임은 그것을 그대로 따랐다.

  주의: <b>고르는 일만 한다.</b> 넣는 것은 부른 쪽이 한다 — 편집기에 넣을지, 위지윅에 넣을지,
  다른 칸에 넣을지는 이 창이 알 바가 아니다. }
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
  /// <summary>거른 문자들을 격자로 늘어놓고 하나를 고르게 하는 컨트롤.</summary>
  TSymbolGrid = class(TCustomControl)
  strict private
    FItems: TSymbolItems;
    /// <summary>키보드·선택 자리. 호버와 <b>따로</b> 둔다 — 하나로 합치면 마우스가 지나가기만 해도
    ///   선택이 바뀌어, 아래 설명 줄이 손도 대지 않은 것을 가리킨다.</summary>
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
    /// <summary>가리킨 칸의 이름·찾을 말을 말풍선으로 세운다.</summary>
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
    /// <summary>화살표를 격자가 받는다.</summary>
    /// <remarks>주의: 없으면 VCL 이 화살표를 <b>포커스 이동</b>(대화상자 키)으로 먹어 <c>KeyDown</c> 까지
    ///   오지 않는다. 예전에는 찾는 칸에서 폼이 화살표를 넘겨 줘 가려져 있다가, 칸을 걷고
    ///   격자가 직접 포커스를 받으면서 드러났다(사용자 신고 2026-09-23).</remarks>
    function  WantKeyDlgCode: Word; override;
    /// <summary>Enter 를 격자가 받는다 — 담기다.</summary>
    /// <remarks>주의: 없으면 VCL 이 Enter 를 <b>대화상자 키</b>로 돌려 폼의 기본 단추를 눌러 창이
    ///   닫힌다(사용자 신고 2026-09-23). <c>DLGC_WANTALLKEYS</c> 로 풀면 Esc 까지 먹어 창을 닫을
    ///   수 없게 되므로 Enter 하나만 청한다.</remarks>
    procedure CMWantSpecialKey(var AMsg: TCMWantSpecialKey); message CM_WANTSPECIALKEY;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>칸 하나의 바깥 사각형(클라이언트 좌표, 스크롤 반영).</summary>
    function  CellRect(AIndex: Integer): TRect;
    /// <summary>그 자리에 놓인 칸의 번호. 없으면 -1.</summary>
    function  IndexAt(AX, AY: Integer): Integer;
    /// <summary>고른 칸이 화면 안에 들어오도록 스크롤한다.</summary>
    procedure EnsureVisible;
    /// <summary>보여 줄 것을 갈아 끼운다. 자리는 맨 앞으로 돌아간다.</summary>
    procedure SetItems(const AValue: TSymbolItems);
    /// <summary>세로 스크롤을 다룰 때 필요한 값 — 창이 스크롤바에 실어 준다.</summary>
    function  ContentHeight: Integer;

    property Count: Integer read GetRows;
    property ItemIndex: Integer read FIndex write SetIndex;
    /// <summary>고른 항목. 고른 것이 없으면 빈 레코드.</summary>
    property Selected: TSymbolItem read GetSelected;
    property ScrollY: Integer read FScrollY write SetScrollY;

    /// <summary>고른 자리가 바뀔 때.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>확정할 때(더블클릭·Enter).</summary>
    property OnChoose: TNotifyEvent read FOnChoose write FOnChoose;

  public
    function AutomationKind: TAutomationKind; override;
  end;

  /// <summary>이모지·기호를 골라 넣는 대화상자.</summary>
  TSymbolDialog = class(TReadyDialog)
  private
    FGroups: TListBox;
    FGrid: TSymbolGrid;
    FBar: TScrollBar;
    { 담은 것 — 푸터 왼쪽의 편집 칸. 「무엇을 골랐는지」가 눈에 보여야 여러 개를 담을 마음이 든다.
      주의: <b>손으로 고칠 수 있다</b>(사용자 지시 2026-09-23 — 「하나 빼기」 단추 대신 칸에서 직접 지운다).
      그래서 넣을 글은 이 칸의 <b>글자 그대로</b>다. }
    FBasket: TEdit;
    FFooter: TDialogFooter;

    { 주의: <b>담아 두었다 한꺼번에 넣는다.</b> 이모지는 <c>✅ ⚠️ 📌</c> 처럼 여러 개를 잇달아
      넣는 일이 잦은데, 하나 고를 때마다 창이 닫히면 <b>같은 창을 서너 번 다시 열어야</b> 한다
      (사용자 지시 2026-09-10). 더블클릭(또는 Enter)은 <b>담기</b>이고, 확인이 <b>한꺼번에 넘긴다</b>.
      주의: 그래도 아무것도 담지 않고 확인을 누르면 가리키는 것 하나가 들어간다.
      주의: 이 배열은 <b>최근 목록</b>을 올리는 데만 쓴다 — 넣을 글은 칸이 정한다. }
    FPicked: TArray<string>;
    FText: string;
    /// <summary>스크롤바와 격자가 서로를 밀어 되돌리는 것을 막는다.</summary>
    FSyncing: Boolean;
    /// <summary>다시 채우는 도중에 갈래 선택을 바꾸면 <c>OnSelect</c> 로 다시 들어온다 — 한 번만 돌게 막는다.</summary>
    FFilling: Boolean;

    procedure BuildContent;
    procedure Refill;
    procedure RefillCore;
    procedure SyncBar;
    /// <summary>담은 것 칸을 푸터 왼쪽, 단추 앞까지 앉힌다(푸터는 단추만 앉힌다).</summary>
    procedure LayoutFooter;

    procedure DoGroupSelect(ASender: TObject; AIndex: Integer);
    procedure DoGridChange(ASender: TObject);
    procedure DoGridChoose(ASender: TObject);
    procedure DoBarChange(ASender: TObject);
    { 담은 것을 하나 더한다(같은 글자를 거듭 담는 것도 허용 — 「✅✅」 를 적고 싶을 수 있다). }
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
    /// <summary>창을 띄워 문자를 고르게 합니다 — <b>여러 개를 담을 수 있습니다</b>.</summary>
    /// <param name="AText">담은 글자를 이어 붙인 것. 취소하면 손대지 않습니다.</param>
    /// <returns>확인을 눌렀으면 True.</returns>
    /// <remarks>
    ///   주의: 고른 글자는 <see cref="SymbolTouch"/> 로 최근 목록 맨 앞에 온다. 그 목록을
    ///   <b>저장하는 것은 부른 쪽의 몫</b>이다(<see cref="SymbolRecentText"/>).
    /// </remarks>
    class function Execute(out AText: string): Boolean; static;
  end;

/// <summary>이모지·기호를 하나 고른다 — <see cref="TSymbolDialog.Execute"/> 의 짧은 이름.</summary>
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
