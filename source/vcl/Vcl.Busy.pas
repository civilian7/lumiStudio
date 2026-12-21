/// <summary>
///   오래 걸리는 작업을 워커 스레드에서 실행하면서, 화면에는 스피너 오버레이 창을 띄우는 헬퍼.
/// </summary>
/// <remarks>
/// <para>무거운 작업을 메인 스레드에서 돌리면 메시지 루프가 멈춰 화면이 얼어붙고 스피너도
/// 함께 정지한다(스피너는 WM_TIMER 로 돈다). 이 헬퍼는 작업을 워커 스레드에 맡기고,
/// 메인 스레드는 오버레이의 모달 루프를 돌려 <b>메시지 처리를 계속</b>한다 — 그래서 화면이
/// 다시 그려지고 스피너가 돈다. 작업이 끝나면 워커가 <c>TThread.Queue</c> 로 오버레이를
/// 닫으므로, 호출하는 쪽 코드는 동기 호출처럼 이어 쓸 수 있다.</para>
///
/// <para>오버레이가 떠 있는 동안 다른 창은 모달 규칙에 따라 입력을 받지 않는다 —
/// 사용자가 작업 중인 화면을 건드려 상태가 어긋나는 일을 막는다.</para>
///
/// <para>사용 예 — 가장 단순한 형태:</para>
/// <example>
/// <code>
/// TBusy.Run('불러오는 중...',
///   procedure
///   begin
///     LData := HeavyLoad;   // 워커 스레드 — UI 직접 접근 금지
///   end);
/// </code>
/// </example>
///
/// <para>진행률과 취소가 필요하면:</para>
/// <example>
/// <code>
/// var LOptions := TBusyOptions.Create('처리 중...');
/// LOptions.Cancelable := True;
///
/// if TBusy.Run(LOptions,
///      procedure(const ACtx: IBusyContext)
///      begin
///        for var I := 0 to 99 do
///        begin
///          if ACtx.Cancelled then
///          begin
///            Break;
///          end;
///
///          Step(I);
///          ACtx.SetProgress(I + 1);
///        end;
///      end) = brCancelled then
/// begin
///   ShowMessage('취소했습니다');
/// end;
/// </code>
/// </example>
///
/// <para>주의: <b>취소는 협조적이다</b> — 취소 버튼은 깃발만 세운다. 작업이 <c>Cancelled</c> 를
/// 주기적으로 확인하고 스스로 빠져나와야 오버레이가 닫힌다. 확인하지 않는 작업은
/// 끝날 때까지 계속 돈다.</para>
///
/// <para>주의: <b>워커에서 UI 를 직접 건드리면 안 된다</b> — VCL 은 스레드 안전하지 않다.
/// 화면 갱신이 필요하면 <see cref="IBusyContext"/> 의 메서드를 쓰거나
/// <c>TThread.Queue</c> 로 메인 스레드에 위임한다.</para>
/// </remarks>
unit Vcl.Busy;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  Vcl.WinForms,
  Vcl.WinXCtrls;
{$ENDREGION}

type
  /// <summary>
  ///   워커 작업에서 진행률·메시지 갱신 및 취소 여부 확인에 사용하는 컨텍스트.
  ///   모든 멤버는 워커 스레드에서 호출해도 안전합니다(화면 갱신은 내부적으로
  ///   메인 스레드로 위임합니다).
  /// </summary>
  IBusyContext = interface
    ['{4B8F1C0A-2E6D-4A91-9C3B-7E5D2F1A8B40}']
    /// <summary>사용자가 취소를 눌렀는지 여부(협조적 취소 — 작업이 주기적으로 확인해야 합니다).</summary>
    function Cancelled: Boolean;
    /// <summary>오버레이 메시지를 갱신합니다.</summary>
    /// <param name="AText">새 메시지.</param>
    procedure SetMessage(const AText: string);
    /// <summary>진행률(0~100)을 설정해 진행바를 표시합니다. 음수를 주면 진행바를 숨기고 스피너만 남깁니다.</summary>
    /// <param name="APercent">진행률(0~100), 또는 음수(미확정).</param>
    procedure SetProgress(APercent: Integer);
  end;

  /// <summary>인자 없는 워커 작업.</summary>
  TBusyProc = reference to procedure;

  /// <summary>컨텍스트(진행률·취소)를 받는 워커 작업.</summary>
  TBusyCtxProc = reference to procedure(const ACtx: IBusyContext);

  /// <summary>작업이 어떻게 끝났는지.</summary>
  TBusyResult = (
    /// <summary>작업이 끝까지 실행됐습니다.</summary>
    brDone,
    /// <summary>사용자가 취소를 눌렀고 작업이 그에 응해 빠져나왔습니다.</summary>
    brCancelled
  );

  /// <summary>
  ///   오버레이 표시 방식. <see cref="Create"/> 로 기본값을 얻은 뒤 필요한 것만 바꿉니다.
  /// </summary>
  TBusyOptions = record
    /// <summary>오버레이에 표시할 메시지.</summary>
    Message: string;
    /// <summary>스피너 모양. 기본 sskArc.</summary>
    Kind: TSpinnerKind;
    /// <summary>True 면 취소 버튼을 표시합니다. 기본 False.</summary>
    Cancelable: Boolean;
    /// <summary>
    ///   이 시간(밀리초) 안에 작업이 끝나면 오버레이를 <b>아예 띄우지 않습니다</b>. 기본 250.
    /// </summary>
    /// <remarks>
    ///   금방 끝나는 작업에 창이 번쩍이는 것을 막는다. 0 을 주면 즉시 표시한다.
    /// </remarks>
    DelayMs: Integer;
    /// <summary>중앙 정렬 기준 폼. nil 이면 활성 폼, 그것도 없으면 메인 폼을 씁니다.</summary>
    Owner: TWinForm;

    /// <summary>기본값이 채워진 옵션을 만듭니다.</summary>
    /// <param name="AMessage">오버레이에 표시할 메시지.</param>
    class function Create(const AMessage: string): TBusyOptions; static;
  end;

  /// <summary>
  ///   오래 걸리는 작업 실행 헬퍼. 작업은 워커 스레드에서, 스피너는 메인 스레드에서 돕니다.
  /// </summary>
  TBusy = class
  public
    /// <summary>
    ///   AWork 를 워커 스레드에서 실행하고, 끝날 때까지 스피너 오버레이를 표시합니다.
    ///   호출한 스레드는 작업이 끝나면 반환됩니다.
    /// </summary>
    /// <param name="AMessage">오버레이에 표시할 메시지.</param>
    /// <param name="AWork">워커 스레드에서 실행할 작업(UI 직접 접근 금지).</param>
    /// <param name="AOwner">중앙 정렬 기준 폼(생략 시 활성 폼 → 메인 폼).</param>
    /// <returns>취소 버튼이 없는 오버로드이므로 항상 brDone.</returns>
    /// <exception cref="Exception">
    ///   AWork 에서 발생한 예외는 오버레이가 닫힌 뒤 <b>호출한 스레드에서 그대로 다시 발생</b>합니다.
    /// </exception>
    class function Run(const AMessage: string; const AWork: TBusyProc;
      AOwner: TWinForm = nil): TBusyResult; overload; static;

    /// <summary>
    ///   진행률·취소를 지원하는 오버로드. ACtx 로 SetProgress/SetMessage/Cancelled 를 씁니다.
    /// </summary>
    /// <param name="AOptions">오버레이 표시 방식.</param>
    /// <param name="AWork">컨텍스트를 받는 워커 작업(UI 직접 접근 금지).</param>
    /// <returns>사용자가 취소를 눌렀으면 brCancelled, 아니면 brDone.</returns>
    /// <exception cref="Exception">
    ///   AWork 에서 발생한 예외는 오버레이가 닫힌 뒤 <b>호출한 스레드에서 그대로 다시 발생</b>합니다.
    /// </exception>
    class function Run(const AOptions: TBusyOptions;
      const AWork: TBusyCtxProc): TBusyResult; overload; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Threading,
  System.SyncObjs,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  System.Async,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.Forms,
  Vcl.Labels,
  System.Lang,
  Vcl.RangeControls,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

const
  { 작업이 끝났음을 오버레이에게 알리는 우리 메시지 — 워커가 <c>PostMessage</c> 로 보낸다.
    주의: <c>WM_APP</c> 대역이라 시스템·VCL 과 부딪치지 않는다. }
  SC_BUSY_DONE = WM_APP + 731;

type
  /// <summary>작업이 끝났음을 알리는 신호 — 워커와 <c>Run</c> 이 함께 쥔다.</summary>
  /// <remarks>
  ///   주의: 참조 카운트로 산다 — <c>Run</c> 이 먼저 빠져나가도(앱 종료로 모달이 끊긴 경우) 워커가
  ///   해제된 이벤트를 건드리지 않는다.
  /// </remarks>
  IBusyDoneSignal = interface
    ['{6B0E8B9C-3E52-4D1B-9F0A-2C7D5E41A8B3}']
    function  Handle: THandle;
    procedure Signal;
  end;

  TBusyDoneSignal = class(TInterfacedObject, IBusyDoneSignal)
  private
    FEvent: TEvent;
  public
    constructor Create;
    destructor Destroy; override;

    function  Handle: THandle;
    procedure Signal;
  end;

  /// <summary>스피너 + 메시지 + (선택)진행바/취소 버튼을 담은 모달 오버레이 폼.</summary>
  /// <remarks>
  ///   주의: 디자이너 폼이 아니라 <c>CreateNew</c> 로 코드에서 구성한다 — 크기가 취소 버튼
  ///   유무와 DPI 에 따라 달라져 .dfm 으로 고정할 수 없다. 그래서 이 유닛에는 .dfm 이 없다.
  /// </remarks>
  TBusyOverlay = class(TWinForm)
  private
    FCancelable: Boolean;
    FCancelBtn: TButton;
    FDelayTimer: TTimer;
    FLabel: TLabel;
    FPPI: Integer;
    FProgress: TProgressBar;
    FShowLeft: Integer;
    FShowTop: Integer;
    FSpinner: TSpinner;

    FOnCancel: TProc;

    procedure DoCancelClick(ASender: TObject);
    procedure DoDelayElapsed(ASender: TObject);
    /// <summary>96DPI 기준 논리값을 이 오버레이의 실제 DPI 로 스케일한다.</summary>
    function  Sc(AValue: Integer): Integer;
    /// <summary>작업이 끝났다는 <b>메시지</b>를 받는다 — 워커가 <c>PostMessage</c> 로 보낸다.</summary>
    /// <remarks>
    ///   주의: <b>왜 <c>TThread.Queue</c> 만으로는 안 되는가</b>.
    ///   큐에 넣은 것은 메인 스레드가 <c>CheckSynchronize</c> 를 불러야 돌고, VCL 은 그것을
    ///   <c>TApplication.Idle</c> 에서 부른다. 그런데 <c>ShowModal</c> 의 모달 루프는
    ///   <b>처리할 메시지가 끊이지 않으면 <c>Idle</c> 에 도달하지 못한다</b> — 그러면
    ///   <c>CloseOverlay</c> 가 <b>영원히 실행되지 않고</b> 모달 루프가 100% CPU 로 돈다.
    ///   <para>실측: 워커는 644ms 에 정상으로 끝났는데 <c>TBusy.Run</c> 이 돌아오지 않았고,
    ///   메인 스레드가 52초를 태우고 있었다. 메인 창은 그 뒤에 보여질 예정이라 <b>앱이 아예
    ///   뜨지 않았다</b>.</para>
    ///   <para>주의: <b>보낸 메시지는 그 루프가 반드시 처리한다</b> — 루프가 하는 일이 그것이다.
    ///   그래서 이 길은 <c>Idle</c> 에 기대지 않는다.</para>
    /// </remarks>
    procedure WmBusyDone(var AMessage: TMessage); message SC_BUSY_DONE;
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
  public
    constructor CreateOverlay(AOwner: TWinForm; const AOptions: TBusyOptions);

    procedure CloseOverlay;

    /// <summary>포커스를 줄 수 있을 때만 준다 — 받을 수 없는 상태면 조용히 넘어갑니다.</summary>
    /// <remarks>
    ///   주의: VCL <c>SetFocus</c> 는 숨김·비활성 상태에서 <c>EInvalidOperation</c> 을 던진다.
    ///   포커스는 편의 동작이라 실패가 예외일 이유가 없다.
    /// </remarks>
    procedure SetFocus; override;
    procedure SetMessageText(const AText: string);
    procedure SetProgressValue(APercent: Integer);
    /// <summary>지연 시간이 지나면 화면에 나타나도록 예약한다. 지연이 0 이면 즉시 배치.</summary>
    procedure ScheduleReveal(ADelayMs: Integer);

    property OnCancel: TProc read FOnCancel write FOnCancel;
  end;

  /// <summary>IBusyContext 구현. 워커 스레드의 갱신을 Queue 로 메인에 위임한다.</summary>
  TBusyContext = class(TInterfacedObject, IBusyContext)
  private
    FCancelFlag: Integer;
    FOverlay: TBusyOverlay;
  public
    constructor Create(AOverlay: TBusyOverlay);

    procedure Cancel;
    function  Cancelled: Boolean;
    /// <summary>오버레이 연결을 끊는다 — 이후 갱신 호출은 아무 일도 하지 않는다.</summary>
    procedure Detach;
    procedure SetMessage(const AText: string);
    procedure SetProgress(APercent: Integer);
  end;

const
  { 아래는 모두 96DPI 기준 논리값 — 쓰는 자리에서 Sc() 로 스케일한다. }
  COVERLAY_W = 260;
  COVERLAY_PAD = 16;
  CSPINNER_SIZE = 40;
  CLABEL_H = 34;
  CPROGRESS_H = 8;
  CCANCEL_W = 88;
  CCANCEL_H = 28;
  CGAP = 10;

  { 오버레이가 나타나기 전에 숨어 있을 화면 밖 좌표. }
  COFFSCREEN_X = -32000;

{$REGION 'TBusyDoneSignal'}

constructor TBusyDoneSignal.Create;
begin
  inherited Create;

  FEvent := TEvent.Create(nil, True, False, '');
end;

destructor TBusyDoneSignal.Destroy;
begin
  FreeAndNil(FEvent);

  inherited;
end;

function TBusyDoneSignal.Handle: THandle;
begin
  Result := FEvent.Handle;
end;

procedure TBusyDoneSignal.Signal;
begin
  FEvent.SetEvent;
end;

{$ENDREGION}

/// <summary>작업이 끝나기를 최대 <c>ATimeoutMs</c> 동안 <b>모달 없이</b> 기다린다.</summary>
/// <remarks>
///   주의: <b>왜 모달 전에 기다리는가</b>. <c>ShowModal</c> 은 들어가는 순간
///   <c>DisableTaskWindows</c> 로 메인 창을 비활성화하고, 포커스를 쥔 창이 비활성화되면 Windows 가
///   포커스를 거둬 간다. 오버레이를 화면 밖에 숨기거나 활성화를 막아도 소용없다 — 그래서
///   0.1초 만에 끝나는 쿼리도 편집기가 포커스를 잃었다 되찾으며 한 번 더 그려진다.
///   지연 안에 끝나는 일이면 <b>모달에 아예 들어가지 않는다</b>.
///   <para>주의: 기다리는 동안 <b>키보드·마우스 입력은 꺼내지 않는다</b> — 큐에 남겨 두면 끝난 뒤 그대로
///   처리된다. 꺼내면 작업 도중에 같은 명령을 또 누르는 재진입이 생긴다. 그리기·타이머·게시
///   메시지만 처리해 화면이 굳지 않게 한다.</para>
///   <para>주의: 오버레이 창(<c>AOverlayWnd</c>)으로 온 메시지는 버린다 — 완료 알림(SC_BUSY_DONE)은
///   신호를 세운 <b>뒤에</b> 게시되므로, 그것을 봤다면 이미 끝난 것이다.</para>
/// </remarks>
function WaitDoneWithoutModal(const ASignal: IBusyDoneSignal; const AOverlayWnd: HWND;
  const ATimeoutMs: Integer): Boolean;
type
  TMsgRange = record
    First: UINT;
    Last: UINT;
  end;
const
  // 입력(키보드·마우스·비클라이언트 마우스)을 뺀 나머지 대역.
  NON_INPUT: array[0..3] of TMsgRange = (
    (First: 0; Last: WM_NCMOUSEMOVE - 1),
    (First: WM_NCXBUTTONDBLCLK + 1; Last: WM_KEYFIRST - 1),
    (First: WM_KEYLAST + 1; Last: WM_MOUSEFIRST - 1),
    (First: WM_MOUSELAST + 1; Last: $FFFFFFFF)
  );
begin
  var LHandle := ASignal.Handle;
  var LDeadline := GetTickCount64 + UInt64(ATimeoutMs);

  while True do
  begin
    if WaitForSingleObject(LHandle, 0) = WAIT_OBJECT_0 then
    begin
      Exit(True);
    end;

    var LNow := GetTickCount64;

    if LNow >= LDeadline then
    begin
      Exit(False);
    end;

    var LWait := MsgWaitForMultipleObjects(1, @LHandle, False, DWORD(LDeadline - LNow),
      QS_PAINT or QS_TIMER or QS_POSTMESSAGE or QS_SENDMESSAGE);

    if LWait = WAIT_OBJECT_0 then
    begin
      Exit(True);
    end;

    for var LRange in NON_INPUT do
    begin
      var LMsg: TMsg;

      while PeekMessage(LMsg, 0, LRange.First, LRange.Last, PM_REMOVE) do
      begin
        { 주의: 종료 요청은 삼키지 않는다 — 되돌려 넣고 모달 쪽(Application.Terminated 검사)에 맡긴다. }
        if LMsg.message = WM_QUIT then
        begin
          PostQuitMessage(Integer(LMsg.wParam));

          Exit(False);
        end;

        if LMsg.hwnd = AOverlayWnd then
        begin
          Continue;
        end;

        TranslateMessage(LMsg);
        DispatchMessage(LMsg);
      end;
    end;
  end;
end;

{$REGION 'TBusyOptions'}

class function TBusyOptions.Create(const AMessage: string): TBusyOptions;
begin
  Result.Message := AMessage;
  Result.Kind := sskArc;
  Result.Cancelable := False;
  Result.DelayMs := 250;
  Result.Owner := nil;
end;

{$ENDREGION}

{$REGION 'TBusyOverlay'}

constructor TBusyOverlay.CreateOverlay(AOwner: TWinForm; const AOptions: TBusyOptions);
begin
  inherited CreateNew(AOwner);

  { 주의: DPI 를 소유 폼에서 물려받는다 — CreateNew 로 만든 폼은 VCL 자동 스케일이 걸리지
    않으므로(디자인 PPI 기준이 없다) 여기서부터 직접 곱해 나간다. }
  FPPI := 96;
  if AOwner <> nil then
  begin
    FPPI := AOwner.CurrentPPI;
  end;

  BorderStyle := bsNone;
  Position := poDesigned;
  Color := Theme('bg.card');
  KeyPreview := True;   { ESC 취소 — 포커스가 취소 버튼에 있어도 폼이 먼저 본다 }

  { 주의: 메시지·진행률이 자주 바뀌면 라벨이 배경→글자 두 단계로 그려져 깜빡인다.
    라벨은 윈도우 없는 그래픽 컨트롤이라 이 폼이 대신 그려 주기 때문이다. }
  DoubleBuffered := True;

  FCancelable := AOptions.Cancelable;
  { 주의: 글꼴은 pt 로 준다 — 96DPI 에서 12px 이 곧 9pt 다. Height 를 FPPI 로 미리
    픽셀 환산하면 안 된다 — 캔버스가 자기 배율로 pt→px 를 하므로 여기서 또 곱하면
    두 배가 된다. 크기는 한 곳에서만 올린다. }
  Font.Size := 9;

  var LContentW := COVERLAY_W - COVERLAY_PAD * 2;

  { 위에서 아래로 쌓으며 높이를 누적한다 — 취소 버튼 유무에 따라 창 높이가 달라진다. }
  var LY := COVERLAY_PAD;

  ClientWidth := Sc(COVERLAY_W);

  FSpinner := TSpinner.Create(Self);
  FSpinner.Parent := Self;                       // Parent 를 가장 먼저(핸들 확보)
  FSpinner.Kind := AOptions.Kind;
  FSpinner.StrokeWidth := 3;
  FSpinner.SetBounds(Sc((COVERLAY_W - CSPINNER_SIZE) div 2), Sc(LY),
    Sc(CSPINNER_SIZE), Sc(CSPINNER_SIZE));
  FSpinner.Visible := True;                      // CM_VISIBLECHANGED 가 프레임 타이머를 켠다

  Inc(LY, CSPINNER_SIZE + CGAP);

  FLabel := TLabel.Create(Self);
  FLabel.Parent := Self;
  FLabel.Alignment := taCenter;
  FLabel.WordWrap := True;
  FLabel.SetBounds(Sc(COVERLAY_PAD), Sc(LY), Sc(LContentW), Sc(CLABEL_H));
  FLabel.Caption := AOptions.Message;

  Inc(LY, CLABEL_H + CGAP);

  { 진행바 — 기본 숨김. SetProgressValue 로 0 이상을 주면 나타난다. }
  FProgress := TProgressBar.Create(Self);
  FProgress.Parent := Self;
  FProgress.SetBounds(Sc(COVERLAY_PAD), Sc(LY), Sc(LContentW), Sc(CPROGRESS_H));
  FProgress.Max := 100;
  FProgress.Position := 0;
  FProgress.Visible := False;

  Inc(LY, CPROGRESS_H + CGAP);

  if AOptions.Cancelable then
  begin
    FCancelBtn := TButton.Create(Self);
    FCancelBtn.Parent := Self;
    FCancelBtn.SetBounds(Sc((COVERLAY_W - CCANCEL_W) div 2), Sc(LY),
      Sc(CCANCEL_W), Sc(CCANCEL_H));
    FCancelBtn.Caption := SLangDef('busy.cancel', '취소');
    FCancelBtn.OnClick := DoCancelClick;

    Inc(LY, CCANCEL_H + CGAP);
  end
  else
  begin
    Inc(LY, COVERLAY_PAD - CGAP);
  end;

  ClientHeight := Sc(LY);

  { 나타날 자리를 미리 잡아 둔다 — 실제 이동은 지연 시간이 지난 뒤 ScheduleReveal 이 한다. }
  if AOwner <> nil then
  begin
    FShowLeft := AOwner.Left + (AOwner.Width - Width) div 2;
    FShowTop := AOwner.Top + (AOwner.Height - Height) div 2;
  end
  else
  begin
    FShowLeft := (Screen.Width - Width) div 2;
    FShowTop := (Screen.Height - Height) div 2;
  end;
end;

procedure TBusyOverlay.CloseOverlay;
begin
  ModalResult := mrOk;
end;

procedure TBusyOverlay.WmBusyDone(var AMessage: TMessage);
begin
  CloseOverlay;
end;

procedure TBusyOverlay.SetFocus;
begin
  if not SCCanTakeFocus(Self) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

procedure TBusyOverlay.CreateParams(var AParams: TCreateParams);
begin
  inherited;

  AParams.Style := WS_POPUP or WS_BORDER;
  AParams.WindowClass.Style := AParams.WindowClass.Style or CS_DROPSHADOW;

  { 취소할 수 없는 작업이면 활성 창을 넘겨받지 않는다 — 조작할 것이 없는데 포커스를
    빼앗으면 뒤 폼의 제목 표시줄이 비활성 모양으로 다시 그려진다.
    주의: 취소 가능한 경우에는 ESC·Tab 을 받아야 하므로 정상적으로 활성화한다. }
  if not FCancelable then
  begin
    AParams.ExStyle := AParams.ExStyle or WS_EX_NOACTIVATE;
  end;
end;

procedure TBusyOverlay.DoCancelClick(ASender: TObject);
begin
  { 두 번 눌러도 의미가 없다 — 깃발은 이미 섰고 이제 작업이 응하기를 기다릴 뿐이다. }
  if Assigned(FCancelBtn) then
  begin
    FCancelBtn.Enabled := False;
  end;

  SetMessageText(SLangDef('busy.cancelling', '취소하는 중...'));

  if Assigned(FOnCancel) then
  begin
    FOnCancel();
  end;
end;

procedure TBusyOverlay.DoDelayElapsed(ASender: TObject);
begin
  FDelayTimer.Enabled := False;

  SetBounds(FShowLeft, FShowTop, Width, Height);
end;

procedure TBusyOverlay.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  { ESC 로도 취소한다 — 취소를 지원하는 작업일 때만. 지원하지 않으면 ESC 를 무시한다:
    창만 닫히고 작업은 계속 도는데 사용자는 끝난 줄로 안다. }
  if (AKey = VK_ESCAPE) and Assigned(FCancelBtn) and FCancelBtn.Enabled then
  begin
    AKey := 0;   { 소비 — 기본 처리로 넘어가 모달이 닫히면 안 된다 }
    DoCancelClick(FCancelBtn);

    Exit;
  end;

  inherited;
end;

function TBusyOverlay.Sc(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, FPPI, 96);
end;

procedure TBusyOverlay.ScheduleReveal(ADelayMs: Integer);
begin
  if ADelayMs <= 0 then
  begin
    SetBounds(FShowLeft, FShowTop, Width, Height);

    Exit;
  end;

  { 주의: 화면 밖에 두었다가 제자리로 옮긴다. 모달 루프는 그대로 돌아야 하므로(그래야 작업
    완료 통지를 받는다) 창을 늦게 <b>만드는</b> 방식은 쓸 수 없다 — 위치로 숨긴다. }
  SetBounds(COFFSCREEN_X, FShowTop, Width, Height);

  FDelayTimer := TTimer.Create(Self);
  FDelayTimer.Interval := ADelayMs;
  FDelayTimer.OnTimer := DoDelayElapsed;
  FDelayTimer.Enabled := True;
end;

procedure TBusyOverlay.SetMessageText(const AText: string);
begin
  { 주의: 같은 값이면 손대지 않는다 — 워커가 빠른 주기로 같은 문자열을 밀어 넣는 일이 흔한데,
    그때마다 다시 그리면 깜빡임만 생긴다. }
  if Assigned(FLabel) and (FLabel.Caption <> AText) then
  begin
    FLabel.Caption := AText;
  end;
end;

procedure TBusyOverlay.SetProgressValue(APercent: Integer);
begin
  if not Assigned(FProgress) then
  begin
    Exit;
  end;

  if APercent < 0 then
  begin
    FProgress.Visible := False;

    Exit;
  end;

  if not FProgress.Visible then
  begin
    FProgress.Visible := True;
  end;

  var LValue := Min(100, APercent);
  if FProgress.Position <> LValue then
  begin
    FProgress.Position := LValue;
  end;
end;

{$ENDREGION}

{$REGION 'TBusyContext'}

constructor TBusyContext.Create(AOverlay: TBusyOverlay);
begin
  inherited Create;

  FOverlay := AOverlay;
  FCancelFlag := 0;
end;

procedure TBusyContext.Cancel;
begin
  TInterlocked.Exchange(FCancelFlag, 1);
end;

function TBusyContext.Cancelled: Boolean;
begin
  Result := TInterlocked.CompareExchange(FCancelFlag, 0, 0) <> 0;
end;

procedure TBusyContext.Detach;
begin
  FOverlay := nil;
end;

procedure TBusyContext.SetMessage(const AText: string);
var
  LText: string;
  LKeepAlive: IBusyContext;
begin
  LText := AText;

  { 주의: Queue 한 코드가 실행될 때까지 자신을 살려 둔다 — 워커가 먼저 끝나 마지막 인터페이스
    참조가 사라지면 아래 클로저가 죽은 객체를 건드린다. }
  LKeepAlive := Self;

  TThread.Queue(nil,
    procedure
    begin
      { 주의: FOverlay 를 <b>지금</b>(메인 스레드에서) 읽는 것이 핵심이다. 워커에서 미리 복사해
        두면 그 사이 오버레이가 해제돼도 알 수 없어 죽은 포인터를 쓰게 된다.
        Detach 도 메인 스레드에서 부르므로 여기서는 항상 최신 값을 본다. }
      if Assigned(LKeepAlive) and Assigned(FOverlay) then
      begin
        FOverlay.SetMessageText(LText);
      end;
    end);
end;

procedure TBusyContext.SetProgress(APercent: Integer);
var
  LPercent: Integer;
  LKeepAlive: IBusyContext;
begin
  LPercent := APercent;
  LKeepAlive := Self;

  TThread.Queue(nil,
    procedure
    begin
      if Assigned(LKeepAlive) and Assigned(FOverlay) then
      begin
        FOverlay.SetProgressValue(LPercent);
      end;
    end);
end;

{$ENDREGION}

{$REGION 'TBusy'}

class function TBusy.Run(const AMessage: string; const AWork: TBusyProc;
  AOwner: TWinForm): TBusyResult;
var
  LWork: TBusyProc;
begin
  LWork := AWork;

  var LOptions := TBusyOptions.Create(AMessage);
  LOptions.Owner := AOwner;

  Result := Run(LOptions,
    procedure(const ACtx: IBusyContext)
    begin
      LWork();
    end);
end;

class function TBusy.Run(const AOptions: TBusyOptions;
  const AWork: TBusyCtxProc): TBusyResult;
var
  LCtx: IBusyContext;
  LCtxObj: TBusyContext;
  LDone: IBusyDoneSignal;
  LError: TObject;
  LOverlay: TBusyOverlay;
  LOverlayAlive: IAliveToken;
  LWork: TBusyCtxProc;
begin
  var LOwner := AOptions.Owner;
  if LOwner = nil then
  begin
    // 대화상자와 같은 곳에서 고른다(SCDialogOwner) — 덮개가 물음과 다른 창에 서면 사용자는 엉뚱한 창이 굳은 것으로 본다.
    var LHost := SCDialogOwner;
    if LHost is TWinForm then
    begin
      LOwner := TWinForm(LHost);
    end;
  end;

  if LOwner = nil then
  begin
    LOwner := Application.MainForm;
  end;

  { 주의: <b>덮을 창이 없으면 모달을 띄우지 않고 <u>그 자리에서</u> 돌린다.</b>
    오버레이는 「이 창이 지금 바쁘다」를 보여 주는 물건이다 — 보여 줄 창이 아직 없으면
    덮을 것도 없고, 그런데도 <c>ShowModal</c> 을 부르면 <b>아직 보여지지 않은 메인 창이
    영영 보여지지 못한다</b>. 기동 중에 이 길로 들어온 앱은 <b>창 없이 100% CPU 로 도는</b>
    상태가 된다(사용자에게는 「앱이 안 보인다」).
    주의: <b>일은 반드시 한다</b> — 건너뛰면 부르는 쪽의 뒷일이 무너진다. 메인 스레드에서 도는
      동안 화면이 굳지만, 창이 없으니 굳을 화면도 없다.
    주의: 취소는 할 수 없다 — 누를 단추가 없으므로 <c>brDone</c> 으로만 끝난다.
    주의: <b><c>Visible</c> 속성을 믿지 않는다 — <c>IsWindowVisible</c> 로 묻는다.</b> VCL 의
      그 속성은 「보여 줄 뜻이 있는가」이고 <b>실제로 화면에 있는가</b>가 아니다. 기동 중
      메인 폼은 그 속성이 True 인데도 창이 아직 없어서, 속성으로 걸면 이 관문이
      <b>걸리지 않는다</b>. }
  if (LOwner = nil) or not LOwner.HandleAllocated or not IsWindowVisible(LOwner.Handle) then
  begin
    AWork(TBusyContext.Create(nil));

    Exit(brDone);
  end;

  LError := nil;
  LDone := TBusyDoneSignal.Create;
  LWork := AWork;
  LOverlay := TBusyOverlay.CreateOverlay(LOwner, AOptions);
  LOverlayAlive := TAsync.NewAliveToken;
  LCtxObj := TBusyContext.Create(LOverlay);
  LCtx := LCtxObj;   { 인터페이스 참조 — 작업이 끝날 때까지 생존 }
  try
    LOverlay.OnCancel :=
      procedure
      begin
        LCtxObj.Cancel;
      end;

    { 주의: <b>창 핸들을 <u>여기서</u> 잡는다.</b> <c>Handle</c> 을 읽는 것이 곧 창을 <b>만드는</b>
      일이라, 워커에서 처음 읽으면 창이 워커 스레드에 붙어 메시지가 엉뚱한 큐로 간다. }
    var LWnd := LOverlay.Handle;

    TTask.Run(
      procedure
      begin
        try
          LWork(LCtx);
        except
          { 워커에서 터진 예외를 잡아 두었다가 호출자에게 넘긴다 — 그냥 두면 조용히 사라진다. }
          LError := TObject(AcquireExceptionObject);
        end;

        { 주의: 완료 알림 메시지보다 <b>먼저</b> 세운다 — WaitDoneWithoutModal 이 그 순서에 기댄다. }
        LDone.Signal;

        { 주의: <b>메시지로 알린다 — <c>TThread.Queue</c> 에 기대지 않는다.</b>
          큐에 넣은 것은 메인 스레드가 <c>CheckSynchronize</c> 를 불러야 돌고, VCL 은 그것을
          <c>TApplication.Idle</c> 에서 부른다. 그런데 <c>ShowModal</c> 의 모달 루프는
          <b>처리할 메시지가 끊이지 않으면 <c>Idle</c> 에 도달하지 못한다</b> — 그러면 이
          오버레이가 <b>영원히 닫히지 않고</b> 루프가 100% CPU 로 돈다(메인 창이 아직
          보여지기 전이면 <b>앱이 아예 뜨지 않는다</b>).
          주의: 보낸 메시지는 그 루프가 <b>반드시</b> 처리한다 — 루프가 하는 일이 그것이다.
          주의: <c>Queue</c> 도 함께 남긴다: 창이 어떤 까닭으로 사라졌을 때의 두 번째 끈이다. }
        PostMessage(LWnd, SC_BUSY_DONE, 0, 0);

        { 주의: <b>이 끈은 대개 오버레이가 <u>해제된 뒤에</u> 실행된다</b> — 메시지 쪽이 먼저 모달을
          닫으면 <c>Run</c> 이 곧장 <c>LOverlay.Free</c> 까지 가고, 큐는 그 다음 유휴 시점에야
          돈다. 표식 없이 <c>CloseOverlay</c> 를 부르면 해제된 폼의 <c>FModalResult</c> 에
          4바이트를 써서 <b>힙을 조용히 망가뜨린다</b>(그 블록을 다음 오버레이가 받으면
          <c>NewInstance</c> 에서 EInvalidPointer). 익명 메서드 큐는 지울 수 없으므로
          「실행돼도 아무것도 만지지 않게」 한다. }
        TThread.Queue(nil,
          procedure
          begin
            if LOverlayAlive.Alive then
            begin
              LOverlay.CloseOverlay;
            end;
          end);
      end);

    { 지연 안에 끝나면 모달 없이 돌아간다 — 메인 창을 비활성화하지 않으므로 포커스가 그대로 남는다. }
    if (AOptions.DelayMs <= 0) or not WaitDoneWithoutModal(LDone, LWnd, AOptions.DelayMs) then
    begin
      LOverlay.ScheduleReveal(0);
      LOverlay.ShowModal;
    end;

    { 주의: <b>모달이 일보다 먼저 풀릴 수 있다</b> — 앱 종료(WM_QUIT)나 Alt+F4 는 워커를 기다리지 않는다.
      그대로 돌아가면 아래 finally 가 컨텍스트와 오버레이를 해제하는데 워커는 아직 그것을 쓰고 있다.
      취소를 알리고 끝날 때까지 기다린다 — <c>Run</c> 은 「돌아왔으면 일이 끝났다」가 계약이다.
      주의: 기다리는 동안 <c>CheckSynchronize</c> 를 돌린다. 워커가 <c>Synchronize</c> 로 메인 스레드를
        부르고 있으면 그냥 기다리는 쪽과 서로 멈춘다. }
    if WaitForSingleObject(LDone.Handle, 0) <> WAIT_OBJECT_0 then
    begin
      LCtxObj.Cancel;
      while WaitForSingleObject(LDone.Handle, 20) <> WAIT_OBJECT_0 do
      begin
        CheckSynchronize;
      end;
    end;

    if LCtxObj.Cancelled then
    begin
      Result := brCancelled;
    end
    else
    begin
      Result := brDone;
    end;
  finally
    { 주의: 해제 순서가 중요하다 — 먼저 연결을 끊어야, 큐에 남아 있던 갱신 호출이
      해제된 오버레이를 건드리지 않는다. }
    LCtxObj.Detach;
    LCtx := nil;
    LOverlayAlive.Alive := False;
    LOverlay.Free;
  end;

  { 워커에서 발생한 예외를 호출한 스레드에서 다시 발생시킨다. }
  if LError <> nil then
  begin
    raise LError as Exception;
  end;
end;

{$ENDREGION}

end.
