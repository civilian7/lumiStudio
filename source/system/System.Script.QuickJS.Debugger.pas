/// <summary>
///   QuickJS 소스 수준 디버거 — 브레이크포인트 · 스텝 · 정지 지점의 지역 변수.
/// </summary>
/// <remarks>
///   <para><b>동작 방식은 소스 계측이다.</b> 네이티브가 각 줄 앞에 <c>__dbg(줄번호);</c> 를
///   끼워 넣은 소스를 돌려주고(<see cref="Instrument"/>), 그 <c>__dbg</c> 가 브레이크포인트와
///   스텝 모드를 보고 필요할 때 이 유닛의 콜백을 부른다.</para>
///
///   <para>주의: <b>정지는 콜백이 리턴하지 않는 동안 유지된다.</b> 콜백은 JS 스레드에서
///   <b>동기로</b> 불리므로, 그 안에서 메시지를 돌리지 않으면 UI 가 얼어붙는다. 그리고
///   리턴하는 순간 스크립트가 재개된다 — 즉 "계속/스텝" 은 <b>콜백 안에서 모드를 정한 뒤
///   리턴</b>하는 것으로 표현한다(<see cref="Resume"/>·<see cref="StepInto"/> …).</para>
///
///   <para>주의: <see cref="StepOver"/>·<see cref="StepOut"/> 은 <b>정지 중에</b> 불러야 한다 —
///   네이티브가 호출 시점의 콜스택 깊이를 기준으로 잡기 때문이다. 정지 밖에서 부르면
///   엉뚱한 깊이가 기준이 된다.</para>
///
///   <para>주의: 상태가 <b>DLL 전역</b>이다(브레이크포인트 표·스텝 모드·현재 파일명). 한 프로세스에서
///   두 디버거를 동시에 돌릴 수 없다 — <see cref="Attach"/> 가 이미 붙은 인스턴스가 있으면
///   예외를 던진다.</para>
/// </remarks>
unit System.Script.QuickJS.Debugger;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Script.QuickJS.Api,
  System.Script.QuickJS.Classes;
{$ENDREGION}

type
  /// <summary>디버거 실행 모드.</summary>
  TQJSStepMode = (
    /// <summary>브레이크포인트를 만날 때까지 계속 실행.</summary>
    qsmRun,
    /// <summary>다음 줄까지 — 호출한 함수 안으로는 들어가지 않는다.</summary>
    qsmStepOver,
    /// <summary>다음 줄까지 — 호출한 함수 안으로 들어간다.</summary>
    qsmStepInto,
    /// <summary>현재 함수를 빠져나올 때까지.</summary>
    qsmStepOut
  );

  /// <summary>디버거를 붙일 수 없는 소스를 만났을 때.</summary>
  EQJSDebugError = class(Exception);

  TQJSDebugger = class;

  /// <summary>스크립트가 멈췄을 때 발생합니다.</summary>
  /// <param name="ASender">멈춘 디버거.</param>
  /// <param name="ALine">멈춘 줄 번호(1-based).</param>
  /// <param name="AFileName">계측할 때 지정한 파일 이름.</param>
  /// <remarks>
  ///   주의: 이 핸들러가 <b>리턴하면 스크립트가 재개된다</b>. 사용자가 다음 동작을 고를 때까지
  ///   여기서 기다려야 하며, 기다리는 동안 메시지를 돌려야 UI 가 산다.
  ///   핸들러 안에서 <c>Resume</c>/<c>StepXxx</c>/<c>Abort</c> 로 다음 동작을 정한다.
  /// </remarks>
  TQJSPauseEvent = procedure(ASender: TQJSDebugger; ALine: Integer;
    const AFileName: string) of object;

  /// <summary>QuickJS 컨텍스트에 붙는 소스 수준 디버거.</summary>
  TQJSDebugger = class
  strict private
    class var FAttached: TQJSDebugger;
  private
    FAbortRequested: Boolean;
    FContext: IQuickJSContext;
    FCurrentFile: string;
    FCurrentLine: Integer;
    FPaused: Boolean;

    FOnPause: TQJSPauseEvent;
    function DoBreak(ALine: Integer; const AFileName: string): Integer;
  public
    /// <summary>디버거를 만들고 컨텍스트에 <c>__dbg</c> 를 설치합니다.</summary>
    /// <param name="AContext">디버깅할 컨텍스트. 살아 있는 동안 참조를 유지합니다.</param>
    /// <exception cref="EQJSDebugError">이미 다른 디버거가 붙어 있는 경우.</exception>
    constructor Create(const AContext: IQuickJSContext);
    destructor Destroy; override;

    /// <summary>소스에 계측을 넣을 수 있는지 봅니다.</summary>
    /// <param name="ASource">검사할 스크립트 원문.</param>
    /// <param name="AReason">넣을 수 없을 때 사람이 읽을 사유.</param>
    /// <returns>계측해도 안전하면 True.</returns>
    /// <remarks>
    ///   주의: 지금은 언제나 True 다 — 남겨 둔 것은 <b>자리</b>다. 계측기가 알아보지
    ///   못하는 구문이 다시 나오면 여기서 막는다(호출부는 이미 이 관문을 지난다).
    ///
    ///   <c>/* */</c> 블록 주석도 통과한다 — 네이티브 계측기가 <c>in_block_comment</c> 를 추적해
    ///   주석 안쪽에 <c>__dbg(n);</c> 을 넣지 않는다. <c>QuickJSDebugSmoke</c> 가 블록 주석 스크립트로 확인한다.
    /// </remarks>
    class function CanInstrument(const ASource: string; out AReason: string): Boolean; static;

    /// <summary>소스에 줄 단위 계측을 넣어 돌려줍니다.</summary>
    /// <param name="ASource">원본 스크립트.</param>
    /// <param name="AFileName">정지 알림에 실릴 이름.</param>
    /// <returns>계측된 소스. 줄 번호는 원본과 같습니다.</returns>
    /// <exception cref="EQJSDebugError">계측할 수 없는 소스인 경우.</exception>
    function Instrument(const ASource, AFileName: string): string;

    /// <summary>브레이크포인트를 켜거나 끕니다.</summary>
    /// <param name="ALine">줄 번호(1-based).</param>
    /// <param name="AEnabled">True 면 설정, False 면 해제.</param>
    /// <remarks>주의: 네이티브 표는 최대 256개이고 <b>파일 구분이 없다</b>(줄 번호만 본다).</remarks>
    procedure SetBreakpoint(ALine: Integer; AEnabled: Boolean);

    /// <summary>모든 브레이크포인트를 지웁니다.</summary>
    procedure ClearBreakpoints;

    /// <summary>정지 중에 호출 — 브레이크포인트를 만날 때까지 계속 실행합니다.</summary>
    procedure Resume;

    /// <summary>정지 중에 호출 — 다음 줄까지 실행합니다(함수 안으로 들어가지 않음).</summary>
    procedure StepOver;

    /// <summary>정지 중에 호출 — 다음 줄까지 실행합니다(함수 안으로 들어감).</summary>
    procedure StepInto;

    /// <summary>정지 중에 호출 — 현재 함수를 빠져나올 때까지 실행합니다.</summary>
    procedure StepOut;

    /// <summary>정지 중에 호출 — 스크립트 실행을 예외로 중단시킵니다.</summary>
    procedure AbortScript;

    /// <summary>정지 지점 함수의 인자·지역 변수를 JSON 으로 돌려줍니다.</summary>
    /// <returns>JSON 객체 문자열. 스크립트 프레임이 없으면 전역 스코프.</returns>
    /// <remarks>주의: 정지 중(<see cref="OnPause"/> 안)에만 뜻이 있습니다.</remarks>
    function Locals: string;

    /// <summary>정지 지점의 <b>스코프에서</b> 식을 평가합니다.</summary>
    /// <param name="AExpr">평가할 식.</param>
    /// <param name="AText">결과 텍스트 또는 오류 메시지.</param>
    /// <returns>평가에 성공했으면 True.</returns>
    /// <remarks>
    ///   주의: 정지 중에만 뜻이 있습니다. 멈춰 있지 않으면 False 를 돌려줍니다.
    ///
    ///   주의: <b>전역 스코프가 아니라 정지한 프레임의 스코프</b>에서 평가됩니다
    ///   (<c>QJS_DebugEval</c>). 전역으로 평가하면 사용자가 지금 보고 있는 지역 변수가
    ///   <c>not defined</c> 로 나옵니다.
    ///
    ///   주의: <b>식은 실행됩니다</b> — 부작용이 있는 식(<c>i++</c>·함수 호출)을 넣으면
    ///   디버깅 중인 스크립트의 상태가 실제로 바뀝니다.
    /// </remarks>
    function Eval(const AExpr: string; out AText: string): Boolean;

    /// <summary>지금 스크립트가 멈춰 있는지.</summary>
    property Paused: Boolean read FPaused;

    /// <summary>멈춘 줄 번호(1-based). 멈춰 있지 않으면 0.</summary>
    property CurrentLine: Integer read FCurrentLine;

    /// <summary>멈춘 파일 이름.</summary>
    property CurrentFile: string read FCurrentFile;

    /// <summary>스크립트가 멈출 때 발생합니다.</summary>
    property OnPause: TQJSPauseEvent read FOnPause write FOnPause;
  end;

implementation

{$REGION 'uses'}
uses
  System.AnsiStrings,
  System.Json,
  System.JsonHelpers,
  System.Lang;
{$ENDREGION}

resourcestring
  SDebuggerAlreadyAttached = 'QuickJS 디버거가 이미 다른 컨텍스트에 붙어 있습니다 — 상태가 DLL 전역이라 동시에 둘을 쓸 수 없습니다.';
  SDebuggerNoContext = '디버거에 컨텍스트가 없습니다.';

{ 네이티브가 부르는 브레이크 콜백. AUserData 로 인스턴스를 되받는다.
  주의: stdcall 전역 함수여야 한다 — 메서드 포인터는 ABI 가 다르다. }
function DebugBreakThunk(ALine: Integer; AFileName: PAnsiChar; AUserData: Pointer): Integer; stdcall;
begin
  Result := 0;
  if AUserData = nil then
  begin
    Exit;
  end;

  Result := TQJSDebugger(AUserData).DoBreak(ALine, string(System.AnsiStrings.StrPas(AFileName)));
end;

{ TQJSDebugger }

constructor TQJSDebugger.Create(const AContext: IQuickJSContext);
begin
  inherited Create;

  if FAttached <> nil then
  begin
    raise EQJSDebugError.Create(SRes(@SDebuggerAlreadyAttached));
  end;

  if AContext = nil then
  begin
    raise EQJSDebugError.Create(SRes(@SDebuggerNoContext));
  end;

  FContext := AContext;
  QJS_DebugInstall(FContext.GetHandle);
  QJS_DebugSetCallback(DebugBreakThunk, Self);
  QJS_DebugClearBreakpoints;
  QJS_DebugSetStepMode(Ord(qsmRun));
  FAttached := Self;
end;

destructor TQJSDebugger.Destroy;
begin
  if FAttached = Self then
  begin
    { 주의: 콜백을 먼저 끊는다 — 남겨 두면 해제된 인스턴스로 되돌아온다. }
    QJS_DebugSetCallback(nil, nil);
    QJS_DebugClearBreakpoints;
    QJS_DebugSetStepMode(Ord(qsmRun));
    FAttached := nil;
  end;

  FContext := nil;
  inherited Destroy;
end;

procedure TQJSDebugger.AbortScript;
begin
  FAbortRequested := True;
end;

class function TQJSDebugger.CanInstrument(const ASource: string; out AReason: string): Boolean;
begin
  AReason := '';
  Result := True;
end;

procedure TQJSDebugger.ClearBreakpoints;
begin
  QJS_DebugClearBreakpoints;
end;

function TQJSDebugger.DoBreak(ALine: Integer; const AFileName: string): Integer;
begin
  FAbortRequested := False;
  FCurrentLine := ALine;
  FCurrentFile := AFileName;
  FPaused := True;
  try
    { 주의: 핸들러가 리턴하면 스크립트가 재개된다. 다음 동작(Resume/StepXxx)은 핸들러가
      네이티브 스텝 모드로 남겨 두고, 여기서는 중단 여부만 돌려준다. }
    if Assigned(FOnPause) then
    begin
      FOnPause(Self, ALine, AFileName);
    end;
  finally
    FPaused := False;
    FCurrentLine := 0;
  end;

  if FAbortRequested then
  begin
    Result := 1;
  end
  else
  begin
    Result := 0;
  end;
end;

function TQJSDebugger.Instrument(const ASource, AFileName: string): string;
begin
  var LReason := '';
  if not CanInstrument(ASource, LReason) then
  begin
    raise EQJSDebugError.Create(LReason);
  end;

  var LSrc := UTF8Encode(ASource);
  var LFile := UTF8Encode(AFileName);
  var LOut := QJS_DebugInstrument(PAnsiChar(LSrc), PAnsiChar(LFile));
  if LOut = nil then
  begin
    Exit(ASource);
  end;

  try
    Result := UTF8ToString(RawByteString(LOut));
  finally
    QJS_DebugFreeString(LOut);
  end;
end;

function TQJSDebugger.Eval(const AExpr: string; out AText: string): Boolean;
begin
  Result := False;
  AText := '';

  if (FContext = nil) or not FPaused then
  begin
    AText := '멈춰 있을 때만 평가할 수 있습니다.';

    Exit;
  end;

  var LOut := QJS_DebugEval(FContext.GetHandle, PAnsiChar(UTF8Encode(AExpr)));
  if LOut = nil then
  begin
    AText := '평가에 실패했습니다.';

    Exit;
  end;

  var LJson: string;
  try
    LJson := UTF8ToString(RawByteString(LOut));
  finally
    QJS_DebugFreeString(LOut);
  end;

  // 네이티브는 ok(불리언) 과 text(문자열) 두 키를 가진 JSON 객체를 준다.
  // 주의: 중괄호 주석에 그 JSON 을 그대로 적지 말 것 — 안의 닫는 중괄호가 주석을 먼저 끝낸다.
  var LValue := TJsonHelper.TryParseObj(LJson);
  if LValue = nil then
  begin
    LValue.Free;
    AText := LJson;

    Exit;
  end;

  try
    Result := LValue.Bool('ok');
    AText := LValue.Str('text');
  finally
    LValue.Free;
  end;
end;

function TQJSDebugger.Locals: string;
begin
  Result := '{}';
  if FContext = nil then
  begin
    Exit;
  end;

  var LOut := QJS_DebugGetLocals(FContext.GetHandle);
  if LOut = nil then
  begin
    Exit;
  end;

  try
    Result := UTF8ToString(RawByteString(LOut));
  finally
    QJS_DebugFreeString(LOut);
  end;
end;

procedure TQJSDebugger.Resume;
begin
  QJS_DebugSetStepMode(Ord(qsmRun));
end;

procedure TQJSDebugger.SetBreakpoint(ALine: Integer; AEnabled: Boolean);
begin
  if AEnabled then
  begin
    QJS_DebugSetBreakpoint(ALine, 1);
  end
  else
  begin
    QJS_DebugSetBreakpoint(ALine, 0);
  end;
end;

procedure TQJSDebugger.StepInto;
begin
  QJS_DebugSetStepMode(Ord(qsmStepInto));
end;

procedure TQJSDebugger.StepOut;
begin
  QJS_DebugSetStepMode(Ord(qsmStepOut));
end;

procedure TQJSDebugger.StepOver;
begin
  QJS_DebugSetStepMode(Ord(qsmStepOver));
end;

end.
