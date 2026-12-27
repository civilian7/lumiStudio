/// <summary>
///   카드 뷰 — 한 레코드를 <b>카드 한 장</b>으로 보이고 카드를 격자에 흘려 놓는다.
/// </summary>
/// <remarks>
///   표(행·열)로 보면 컬럼이 많아 가로로 길어지는 데이터를, 카드 안에 <b>이름: 값</b>을
///   세로로 쌓아 보이는 자리다(DevExpress 의 Card View 에 해당).
///   <para>주의: <see cref="TGrid"/> 에 얹지 않고 별도 컨트롤로 둔 이유 — 그리드는 "행 하나가
///   한 줄"이라는 전제 위에 배치·병합·고정 컬럼·편집기가 전부 얹혀 있다. 카드는 그 전제를
///   깨므로, 같은 컨트롤 안에서 두 배치를 겸하게 하면 그리드 쪽이 위태로워진다.</para>
///   <para>주의: 데이터는 <b>이벤트로</b> 받는다(가상) — 카드 수만큼 객체를 만들지 않는다.</para>
/// </remarks>
unit Vcl.CardView;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,   { VK_* · DLGC_WANTARROWS }
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Canvas,        { TCanvasBase — IPrintable.PrintPage 의 캔버스 }
  Vcl.Direct2D,
  Vcl.Printers,         { IPrintable — 인쇄 계약 }
  Vcl.ScrollControl,
  Vcl.UIAProvider,
  Vcl.Color;   { IAccessibleControl — 접근성 계약 }
{$ENDREGION}

type
  /// <summary>카드 한 장의 값을 채우는 이벤트.</summary>
  /// <param name="ASender">카드 뷰.</param>
  /// <param name="ACardIndex">채울 카드 번호(0 기준).</param>
  /// <param name="AFieldIndex"><see cref="TCardView.Fields"/> 의 줄 번호.</param>
  /// <param name="AValue">그 줄에 보일 값.</param>
  TCardGetValueEvent = procedure(ASender: TObject; ACardIndex, AFieldIndex: Integer;
    var AValue: string) of object;

  /// <summary>카드 관련 이벤트.</summary>
  TCardEvent = procedure(ASender: TObject; ACardIndex: Integer) of object;

  /// <summary><see cref="TCardGetValueEvent"/> 와 같은 인자의 익명 메서드 — <see cref="MapEvent"/> 로 감싸 <c>OnGetValue</c> 에 건다.</summary>
  /// <remarks>
  ///   가상 모드에서는 이 콜백을 앱이 반드시 코드로 건다 — 폼에 메서드를 따로 만들지 않아도 된다.
  /// </remarks>
  TCardGetValueProc = reference to procedure(ASender: TObject; ACardIndex, AFieldIndex: Integer;
    var AValue: string);

  /// <summary>카드 뷰 컨트롤.</summary>
  /// <remarks>
  ///   주의: <b>접근성</b>: 카드 한 장이 목록 항목 하나다(<c>urList</c> + <c>urListItem</c>).
  ///   낭독기에 읽히는 이름은 <b>제목 줄</b>이고, 없으면 첫 줄의 「이름: 값」이다 —
  ///   화면에서 크게 보이는 것과 같은 글이어야 「세 번째 카드」를 말로 가리킬 수 있다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TCardView = class(TScrollControl, IPrintable, IAccessibleControl)
  private
    FCardCount: Integer;
    FCardHeight: Integer;
    FCardWidth: Integer;
    FFields: TStringList;
    FGap: Integer;
    FPrintCols: Integer;      // PreparePrint 가 잰 값 — PrintPage 가 그대로 쓴다
    FPrintRows: Integer;
    FSelectedIndex: Integer;
    FTitleField: Integer;

    FOnCardClick: TCardEvent;
    FOnSelectionChanged: TNotifyEvent;
    FOnGetValue: TCardGetValueEvent;
    procedure FieldsChanged(ASender: TObject);
    procedure SetCardCount(AValue: Integer);
    procedure SetCardHeight(AValue: Integer);
    procedure SetCardWidth(AValue: Integer);
    procedure SetFields(AValue: TStringList);
    procedure SetGap(AValue: Integer);
    procedure SetSelectedIndex(AValue: Integer);
    procedure SetTitleField(AValue: Integer);
  protected
    /// <summary>한 줄에 들어가는 카드 수(최소 1).</summary>
    function  CardsPerRow: Integer;
    /// <summary>그 카드가 차지하는 사각형(클라이언트 좌표).</summary>
    function  CardRect(AIndex: Integer): TRect;
    /// <summary>그 자리의 카드 번호(없으면 -1).</summary>
    function  CardAt(AX, AY: Integer): Integer;
    /// <summary>값 하나를 이벤트에 묻는다.</summary>
    function  ValueOf(ACardIndex, AFieldIndex: Integer): string;
    /// <summary>낭독기·툴팁이 카드를 가리킬 때 쓰는 이름(제목 줄, 없으면 첫 줄).</summary>
    function  CardCaption(AIndex: Integer): string;
    /// <summary>카드 수·크기에 맞춰 콘텐츠 크기를 다시 잡는다.</summary>
    procedure UpdateContentSize;

    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>화살표로 카드 사이를 옮기고 Enter/Space 로 고른다.</summary>
    /// <remarks>
    ///   주의: <b><c>TabStop</c> 을 켰으면 키를 처리해야 한다</b> — 그러지 않으면
    ///   Tab 으로 들어와 포커스만 잡히고 화살표가 먹지 않아, 들어온 뒤 <b>나갈 수밖에</b>
    ///   없다. 포커스를 받겠다고 선언한 컨트롤은 키에 응답해야 한다.
    ///   <para>격자 배치이므로 ←/→ 는 한 칸, ↑/↓ 는 <see cref="CardsPerRow"/> 만큼 옮긴다 —
    ///   눈에 보이는 자리와 같은 규칙이다.</para>
    /// </remarks>
    /// <param name="AKey">눌린 가상 키 코드. 처리했으면 0 으로 지운다.</param>
    /// <param name="AShift">보조 키 상태.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>핸들이 생기면 콘텐츠 크기를 잰다 — 핸들 없이 미뤄 둔 계산을 여기서 한다.</summary>
    procedure CreateWnd; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { IPrintable — 카드를 종이 폭에 맞춰 격자로 앉힌다. }
    /// <summary>
    ///   주어진 지면에 맞춰 인쇄 배치를 계산하고 총 페이지 수를 돌려줍니다(<c>IPrintable</c>).
    /// </summary>
    /// <param name="APage">지면 정보.</param>
    /// <returns>총 페이지 수. 카드가 없거나 한 장도 못 들어가면 0.</returns>
    /// <remarks>주의: 한 줄에 몇 장이 들어가는지는 <b>종이 폭</b>으로 다시 셉니다 — 화면의
    ///   줄바꿈을 그대로 옮기면 종이 밖으로 나갑니다.</remarks>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    /// <summary>계산된 배치로 한 페이지를 캔버스에 그립니다(<c>IPrintable</c>).</summary>
    /// <param name="ACanvas">그릴 캔버스.</param>
    /// <param name="APage">그릴 페이지 정보.</param>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

    { IAccessibleControl — 카드 목록(Selection FragmentRoot + 카드 프래그먼트). }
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
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  published
    /// <summary>보여 줄 카드 수. 값은 <see cref="OnGetValue"/> 가 공급합니다.</summary>
    property CardCount: Integer read FCardCount write SetCardCount default 0;
    /// <summary>카드 높이(96DPI 논리값). 기본 120.</summary>
    property CardHeight: Integer read FCardHeight write SetCardHeight default 120;
    /// <summary>카드 폭(96DPI 논리값). 기본 200.</summary>
    property CardWidth: Integer read FCardWidth write SetCardWidth default 200;
    /// <summary>
    ///   카드 안에 세로로 쌓을 <b>줄 이름</b>들. 한 줄에 하나씩 적습니다.
    /// </summary>
    /// <remarks>값은 <see cref="OnGetValue"/> 가 줄 번호로 답합니다.</remarks>
    property Fields: TStringList read FFields write SetFields;
    /// <summary>카드 사이 간격(96DPI 논리값). 기본 8.</summary>
    property Gap: Integer read FGap write SetGap default 8;
    /// <summary>고른 카드 번호(-1 = 없음).</summary>
    property SelectedIndex: Integer read FSelectedIndex write SetSelectedIndex default -1;
    /// <summary>
    ///   카드 <b>제목</b>으로 쓸 줄 번호. 그 줄은 이름 없이 크게 나오고 나머지 줄에서 빠집니다.
    ///   <c>-1</c>(기본)이면 제목 없이 모든 줄을 이름과 함께 보입니다.
    /// </summary>
    property TitleField: Integer read FTitleField write SetTitleField default -1;

    /// <summary>카드를 눌렀을 때 발생합니다.</summary>
    property OnCardClick: TCardEvent read FOnCardClick write FOnCardClick;
    /// <summary>사용자가 키보드나 마우스로 고른 카드를 바꿨을 때 발생합니다(코드의 SelectedIndex 대입에는 나지 않습니다).</summary>
    property OnSelectionChanged: TNotifyEvent read FOnSelectionChanged write FOnSelectionChanged;
    /// <summary>카드의 한 줄에 보일 값을 공급합니다.</summary>
    property OnGetValue: TCardGetValueEvent read FOnGetValue write FOnGetValue;

    property Align;
    property Anchors;
    property Color;
    property Font;
    property Height;
    property TabOrder;
    property TabStop default True;
    property Visible;
    property Width;
  end;

/// <summary>람다를 <see cref="TCardGetValueEvent"/>(<c>OnGetValue</c>) 로 바꾼다.</summary>
/// <param name="AOwner">람다를 쥔 어댑터의 주인 — 보통 카드 뷰 자신. 주인이 해제될 때 람다도 풀린다.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TCardGetValueProc): TCardGetValueEvent; overload;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Vcl.Controls,
  Vcl.Style,
  Vcl.Themes,
  Vcl.ControlEvents;
{$ENDREGION}

type
  { 람다 하나를 쥐고 TCardGetValueEvent 로 내놓는 어댑터 — Vcl.ControlEvents.MapEvent 와 같은 짜임(주인과 함께 해제). }
  TCardGetValueAdapter = class(TComponent)
  public
    Proc: TCardGetValueProc;
    procedure Invoke(ASender: TObject; ACardIndex, AFieldIndex: Integer; var AValue: string);
  end;

procedure TCardGetValueAdapter.Invoke(ASender: TObject; ACardIndex, AFieldIndex: Integer; var AValue: string);
begin
  // 주의: 지역 변수로 붙잡고 부른다 — 람다가 주인을 해제해도 도는 클로저는 산다.
  var LProc := Proc;
  LProc(ASender, ACardIndex, AFieldIndex, AValue);
end;

function MapEvent(AOwner: TComponent; const AProc: TCardGetValueProc): TCardGetValueEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TCardGetValueAdapter.Create(AOwner);
    LAdapter.Proc := AProc;
    Result := LAdapter.Invoke;
  end;
end;

constructor TCardView.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];

  FFields := TStringList.Create;
  FFields.OnChange := FieldsChanged;

  FCardWidth := 200;
  FCardHeight := 120;
  FGap := 8;
  FSelectedIndex := -1;
  FTitleField := -1;

  ScrollBarVisible := sbvVertical;
  TabStop := True;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 420;
  Height := 300;
end;

destructor TCardView.Destroy;
begin
  inherited;

  { 주의: inherited 이후 — 소멸 중 Paint 경로가 목록을 만질 수 있다(KI-1 패턴). }
  FreeAndNil(FFields);
end;

function TCardView.CardsPerRow: Integer;
begin
  var LW := MulDiv(FCardWidth, CurrentPPI, 96);
  var LGap := MulDiv(FGap, CurrentPPI, 96);

  if LW + LGap <= 0 then
  begin
    Exit(1);
  end;

  Result := Max(1, (ClientWidth - LGap) div (LW + LGap));
end;

function TCardView.CardRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FCardCount) then
  begin
    Exit;
  end;

  var LW := MulDiv(FCardWidth, CurrentPPI, 96);
  var LH := MulDiv(FCardHeight, CurrentPPI, 96);
  var LGap := MulDiv(FGap, CurrentPPI, 96);
  var LPerRow := CardsPerRow;

  var LCol := AIndex mod LPerRow;
  var LRow := AIndex div LPerRow;

  var LX := LGap + LCol * (LW + LGap);
  var LY := LGap + LRow * (LH + LGap) - ScrollTop;

  Result := Rect(LX, LY, LX + LW, LY + LH);
end;

function TCardView.CardAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to FCardCount - 1 do
  begin
    var LR := CardRect(I);

    { 화면 아래로 넘어갔으면 더 볼 것이 없다 — 카드는 위에서 아래로 순서대로 놓인다. }
    if LR.Top > Height then
    begin
      Exit;
    end;

    if PtInRect(LR, Point(AX, AY)) then
    begin
      Exit(I);
    end;
  end;
end;

function TCardView.ValueOf(ACardIndex, AFieldIndex: Integer): string;
begin
  Result := '';
  if Assigned(FOnGetValue) then
  begin
    FOnGetValue(Self, ACardIndex, AFieldIndex, Result);
  end;
end;

procedure TCardView.UpdateContentSize;
begin
  { 주의: 핸들이 없으면 재지 않는다 — ClientWidth 가 핸들을 강제로 만들어, 부모가 아직 없으면
    「has no parent window」 로 터진다. 코드로 만든 카드 뷰에 부모를 붙이기 전에 CardCount 를
    넣거나 데이터 소스를 이으면 그 길을 탄다. 핸들이 생길 때 CreateWnd 가 다시 잰다. }
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LH := MulDiv(FCardHeight, CurrentPPI, 96);
  var LGap := MulDiv(FGap, CurrentPPI, 96);
  var LPerRow := CardsPerRow;
  var LRows := (FCardCount + LPerRow - 1) div LPerRow;

  SetContentSize(ClientWidth, LGap + LRows * (LH + LGap));
end;

procedure TCardView.FieldsChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TCardView.SetCardCount(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FCardCount = AValue then
  begin
    Exit;
  end;

  FCardCount := AValue;

  if FSelectedIndex >= FCardCount then
  begin
    FSelectedIndex := -1;
  end;

  UpdateContentSize;
  Invalidate;
end;

procedure TCardView.SetCardHeight(AValue: Integer);
begin
  if AValue < 24 then
  begin
    AValue := 24;
  end;

  if FCardHeight <> AValue then
  begin
    FCardHeight := AValue;
    UpdateContentSize;
    Invalidate;
  end;
end;

procedure TCardView.SetCardWidth(AValue: Integer);
begin
  if AValue < 40 then
  begin
    AValue := 40;
  end;

  if FCardWidth <> AValue then
  begin
    FCardWidth := AValue;
    UpdateContentSize;
    Invalidate;
  end;
end;

procedure TCardView.SetFields(AValue: TStringList);
begin
  FFields.Assign(AValue);
end;

procedure TCardView.SetGap(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FGap <> AValue then
  begin
    FGap := AValue;
    UpdateContentSize;
    Invalidate;
  end;
end;

procedure TCardView.SetSelectedIndex(AValue: Integer);
begin
  if (AValue < -1) or (AValue >= FCardCount) then
  begin
    AValue := -1;
  end;

  if FSelectedIndex <> AValue then
  begin
    FSelectedIndex := AValue;
    Invalidate;
  end;
end;

procedure TCardView.SetTitleField(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if FTitleField <> AValue then
  begin
    FTitleField := AValue;
    Invalidate;
  end;
end;

function TCardView.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  FPrintCols := 0;
  FPrintRows := 0;

  if (FCardCount <= 0) or (FCardWidth <= 0) or (FCardHeight <= 0) then
  begin
    Exit(0);
  end;

  { 종이 폭·높이로 다시 센다 — 화면 배치를 그대로 옮기면 종이 밖으로 나간다. }
  FPrintCols := Trunc((APage.ContentRect.Width + FGap) / (FCardWidth + FGap));
  FPrintRows := Trunc((APage.ContentRect.Height + FGap) / (FCardHeight + FGap));

  if (FPrintCols <= 0) or (FPrintRows <= 0) then
  begin
    Exit(0);
  end;

  var LPerPage := FPrintCols * FPrintRows;
  Result := (FCardCount + LPerPage - 1) div LPerPage;
end;

procedure TCardView.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
const
  PRINT_FONT_PT = 9;
  PRINT_TITLE_PT = 11;
  PRINT_PAD = 6;
  PRINT_LINE_H = 15;
begin
  if (FPrintCols <= 0) or (FPrintRows <= 0) then
  begin
    Exit;
  end;

  var LPerPage := FPrintCols * FPrintRows;
  var LFirst := (APage.PageIndex - 1) * LPerPage;

  for var I := 0 to LPerPage - 1 do
  begin
    var LIndex := LFirst + I;
    if LIndex >= FCardCount then
    begin
      Break;
    end;

    var LCol := I mod FPrintCols;
    var LRow := I div FPrintCols;

    var LLeft := APage.ContentRect.Left + LCol * (FCardWidth + FGap);
    var LTop := APage.ContentRect.Top + LRow * (FCardHeight + FGap);
    var LRect := TRectF.Create(LLeft, LTop, LLeft + FCardWidth, LTop + FCardHeight);

    ACanvas.StrokeRect(LRect, TColorArgb.FromColor(clGray), 0.5);

    var LY := LTop + PRINT_PAD;

    { 제목 줄은 큰 글씨로 먼저 — 화면과 같은 규칙이라야 종이에서 헷갈리지 않는다. }
    if (FTitleField >= 0) and (FTitleField < FFields.Count) then
    begin
      ACanvas.SetFont(Font.Name, PRINT_TITLE_PT, True);
      ACanvas.DrawText(ValueOf(LIndex, FTitleField), LLeft + PRINT_PAD, LY,
        TColorArgb.FromColor(clBlack));
      LY := LY + PRINT_LINE_H + 2;
    end;

    ACanvas.SetFont(Font.Name, PRINT_FONT_PT);
    for var F := 0 to FFields.Count - 1 do
    begin
      if F = FTitleField then
      begin
        Continue;                     { 제목으로 이미 찍었다 }
      end;

      if LY + PRINT_LINE_H > LTop + FCardHeight then
      begin
        Break;                        { 카드 밖으로 넘치면 자른다 }
      end;

      ACanvas.DrawText(Format('%s: %s', [FFields[F], ValueOf(LIndex, F)]),
        LLeft + PRINT_PAD, LY, TColorArgb.FromColor(clBlack));
      LY := LY + PRINT_LINE_H;
    end;
  end;
end;

procedure TCardView.CreateWnd;
begin
  inherited;

  UpdateContentSize;
end;

procedure TCardView.Resize;
begin
  inherited;

  { 폭이 바뀌면 한 줄에 들어가는 카드 수가 달라진다 — 높이를 다시 잰다. }
  UpdateContentSize;
end;

procedure TCardView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if FCardCount > 0 then
  begin
    var LNew := FSelectedIndex;

    case AKey of
      VK_LEFT:  LNew := FSelectedIndex - 1;
      VK_RIGHT: LNew := FSelectedIndex + 1;
      VK_UP:    LNew := FSelectedIndex - CardsPerRow;
      VK_DOWN:  LNew := FSelectedIndex + CardsPerRow;
      VK_HOME:  LNew := 0;
      VK_END:   LNew := FCardCount - 1;
    end;

    if LNew <> FSelectedIndex then
    begin
      { 아직 아무것도 고르지 않았으면 첫 카드부터 — 그래야 키보드로 처음 들어왔을 때
        움직일 자리가 생긴다. }
      if FSelectedIndex < 0 then
      begin
        LNew := 0;
      end;

      { 끝에서 순환하지 않는다(트리·칸반과 같은 규칙). }
      if (LNew >= 0) and (LNew < FCardCount) then
      begin
        SelectedIndex := LNew;

        { 주의: 키로 옮긴 카드가 보이게 굴린다 — 그러지 않으면 선택이 화면 밖으로 내려가 어디 있는지 모른다. }
        var LRect := CardRect(LNew);
        if LRect.Top < 0 then
        begin
          ScrollTop := ScrollTop + LRect.Top - MulDiv(FGap, CurrentPPI, 96);
        end
        else
        if LRect.Bottom > ClientHeight then
        begin
          ScrollTop := ScrollTop + (LRect.Bottom - ClientHeight) + MulDiv(FGap, CurrentPPI, 96);
        end;

        if Assigned(FOnSelectionChanged) then
        begin
          FOnSelectionChanged(Self);
        end;
      end;

      AKey := 0;
      Exit;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TCardView.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  { 없으면 화살표가 KeyDown 에 닿지 않는다 — 대화상자 관리자가 먼저 가로챈다. }
  AMessage.Result := AMessage.Result or DLGC_WANTARROWS;
end;

procedure TCardView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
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

  var LIndex := CardAt(AX, AY);
  if LIndex < 0 then
  begin
    Exit;
  end;

  var LChanged := FSelectedIndex <> LIndex;
  SelectedIndex := LIndex;

  if LChanged and Assigned(FOnSelectionChanged) then
  begin
    FOnSelectionChanged(Self);
  end;

  if Assigned(FOnCardClick) then
  begin
    FOnCardClick(Self, LIndex);
  end;
end;

procedure TCardView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.SetFont(Font.Name, Font.Size);

  var LBg := PlainColor;
  if (LBg = clNone) or (LBg = clDefault) then
  begin
    { 시트(background-color)가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로 }
    ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  end;

  D2D.FillRect(ClientRect, LBg);

  var LPad := MulDiv(8, CurrentPPI, 96);
  var LLineH := Round(D2D.TextHeight('Ag') * 1.25);
  if LLineH <= 0 then
  begin
    LLineH := MulDiv(16, CurrentPPI, 96);
  end;

  { 화면에 걸친 첫 줄부터 그린다 — 0번부터 세면 아래로 내려갈수록 지나간 카드 수만큼 헛돈다. }
  var LRowPitch := MulDiv(FCardHeight, CurrentPPI, 96) + MulDiv(FGap, CurrentPPI, 96);
  var LFirst := 0;
  if LRowPitch > 0 then
  begin
    LFirst := System.Math.Max(0, (ScrollTop div LRowPitch) - 1) * CardsPerRow;
  end;

  for var I := LFirst to FCardCount - 1 do
  begin
    var LR := CardRect(I);

    { 화면 위로 지나간 카드는 건너뛰고, 아래로 넘어가면 멈춘다. }
    if LR.Bottom < 0 then
    begin
      Continue;
    end;

    if LR.Top > Height then
    begin
      Break;
    end;

    { 반경·포커스 inset 도 CardRect 와 같은 배율로 올린다. }
    var LRadius := MulDiv(6, CurrentPPI, 96);
    D2D.FillRoundRect(LR, LRadius, Theme('bg.card'));

    var LBorder := Theme('border');
    var LBorderAlpha: Single := 1.0;
    if I = FSelectedIndex then
    begin
      LBorder := Theme('accent');

      { 주의: 포커스가 없으면 선택 테두리를 죽인다(Windows 표준) — 그대로 진하면 키보드가
        지금 어디로 가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다. }
      if not Focused then
      begin
        LBorderAlpha := 0.45;
      end;
    end;

    D2D.DrawRoundRectOutline(LR, LRadius, LBorder, LBorderAlpha, 1);

    { 키보드 커서 — 화살표가 옮기는 카드를 점선으로 두른다. Focused 일 때만. }
    if Focused and (I = FSelectedIndex) then
    begin
      var LInset := MulDiv(2, CurrentPPI, 96);
      D2D.DrawFocusRect(Rect(LR.Left + LInset, LR.Top + LInset, LR.Right - LInset, LR.Bottom - LInset),
        Theme('text'), 0.55);
    end;

    var LY := LR.Top + LPad;

    { 제목 줄 — 이름 없이 크게. }
    if (FTitleField >= 0) and (FTitleField < FFields.Count) then
    begin
      D2D.DrawTextRect(Rect(LR.Left + LPad, LY, LR.Right - LPad, LY + LLineH),
        ValueOf(I, FTitleField), taLeftJustify, Theme('text'), 1.0, 0, True);

      Inc(LY, LLineH);
      D2D.DrawHLine(LR.Left + LPad, LR.Right - LPad, LY, Theme('border.subtle'), 0.6);
      Inc(LY, LPad div 2);
    end;

    { 나머지 줄 — "이름: 값". 카드 밖으로 넘치면 그만 그린다. }
    for var F := 0 to FFields.Count - 1 do
    begin
      if F = FTitleField then
      begin
        Continue;
      end;

      if LY + LLineH > LR.Bottom - LPad then
      begin
        Break;
      end;

      var LNameW := (LR.Width - LPad * 2) div 3;

      D2D.DrawTextRect(Rect(LR.Left + LPad, LY, LR.Left + LPad + LNameW, LY + LLineH),
        FFields[F], taLeftJustify, Theme('text.secondary'), 1.0, 0, True);

      D2D.DrawTextRect(Rect(LR.Left + LPad + LNameW, LY, LR.Right - LPad, LY + LLineH),
        ValueOf(I, F), taLeftJustify, Theme('text'), 1.0, 0, True);

      Inc(LY, LLineH);
    end;
  end;

  PaintScrollBars(D2D);
end;

{$REGION 'IAccessibleControl'}

{ 주의: 카드 <b>한 장이 목록 항목 하나</b>다. 안의 「이름: 값」 줄까지 요소로 내지는 않는다 —
  낭독기가 카드 하나를 읽을 때 줄을 다 읽어 주는 편이 낫고, 줄을 따로 요소로 내면
  화살표 이동이 카드가 아니라 줄 단위가 되어 <b>키보드 조작과 어긋난다</b>. }

function TCardView.UIARole: TUIARole;
begin
  Result := urList;
end;

function TCardView.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCardView.UIAValue: string;
begin
  // 목록 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TCardView.UIAPatterns: TUIAPatterns;
begin
  { 주의: <b>줄 수 있는 것만 광고한다.</b> 광고는 약속이라, 없는 패턴을 적으면 클라이언트가
    「있다」고 믿고 요청했다가 실패한다(check-uia-patterns.py 가 그것을 막는다). }
  Result := [upSelection, upScroll];
end;

function TCardView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCardView.UIAInvoke;
begin
  // 목록 루트는 Invoke 대상이 아니다.
end;

function TCardView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCardView.UIAToggle;
begin
  // no-op.
end;

function TCardView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCardView.UIASetValue(const AValue: string);
begin
  // no-op.
end;

{ 카드의 읽을 이름 — 제목 줄이 있으면 그 값, 없으면 첫 줄의 「이름: 값」. }
function TCardView.CardCaption(AIndex: Integer): string;
begin
  if (FTitleField >= 0) and (FTitleField < FFields.Count) then
  begin
    Result := ValueOf(AIndex, FTitleField);
    if Result <> '' then
    begin
      Exit;
    end;
  end;

  if FFields.Count > 0 then
  begin
    Result := FFields[0] + ': ' + ValueOf(AIndex, 0);
    Exit;
  end;

  Result := '';
end;

function TCardView.UIAElements: TUIAElements;
begin
  Result := nil;
  if FCardCount = 0 then
  begin
    Exit;
  end;

  { 주의: 카드가 적으면 <b>전부</b> 낸다 — 화면 밖을 빼면 「세 번째 카드를 고르라」가
    스크롤 위치에 따라 갈리고 선택 통지도 반쪽이 된다. 많으면 보이는 것만 낸다
    (전체 순회는 값을 이벤트로 묻는 구조라 특히 비싸다). }
  var LFirst := 0;
  var LLast := FCardCount - 1;
  if not UIAEmitAll(FCardCount) then
  begin
    var LPerRow := CardsPerRow;
    var LH := MulDiv(FCardHeight + FGap, CurrentPPI, 96);
    if LH <= 0 then
    begin
      LH := 1;
    end;

    LFirst := (ScrollTop div LH) * LPerRow;
    LLast := LFirst + ((ClientHeight div LH) + 2) * LPerRow;
    if LFirst < 0 then
    begin
      LFirst := 0;
    end;

    if LLast > FCardCount - 1 then
    begin
      LLast := FCardCount - 1;
    end;
  end;

  for var I := LFirst to LLast do
  begin
    var LRect := CardRect(I);
    var LTopLeft := ClientToScreen(LRect.TopLeft);
    var LBotRight := ClientToScreen(LRect.BottomRight);

    var LElement := Default(TUIAElement);
    LElement.Id := I;
    LElement.Role := urListItem;
    LElement.Name := CardCaption(I);
    LElement.Value := '';
    LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
    LElement.Patterns := [upSelectionItem, upInvoke];
    LElement.Row := -1;
    LElement.Col := -1;
    LElement.Selected := I = FSelectedIndex;
    LElement.Enabled := True;
    LElement.Level := -1;
    LElement.ParentId := -1;

    Result := Result + [LElement];
  end;
end;

procedure TCardView.UIAElementInvoke(const AId: Integer);
begin
  if (AId < 0) or (AId >= FCardCount) then
  begin
    Exit;
  end;

  SetSelectedIndex(AId);
  if Assigned(FOnCardClick) then
  begin
    FOnCardClick(Self, AId);
  end;
end;

procedure TCardView.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FCardCount) then
  begin
    Exit;
  end;

  SetSelectedIndex(AId);
end;

procedure TCardView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 카드는 펼침이 없다.
end;

function TCardView.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCardView.UIASelectSelf;
begin
  // no-op.
end;

procedure TCardView.UIAElementToggle(const AId: Integer);
begin
  // 카드는 체크 상태가 없다.
end;

function TCardView.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCardView.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TCardView.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCardView.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
