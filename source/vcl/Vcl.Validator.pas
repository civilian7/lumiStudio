unit Vcl.Validator;

// TValidator — 폼 입력을 저장 시점에 일괄 검증.
//   · 선언 규칙: 컨트롤이 IValidatable 로 스스로 판정한다(TCustomForm.ValidateInputs 가 모은다).
//   · 앱 규칙: Add 로 (조건, 메시지, 컨트롤) 룰을 누적하고 Execute 로 평가한다.
// 실패한 칸 전부에 오류 테두리(IErrorState)를 세우고, 첫 실패 칸을 화면에 드러내
// (숨은 탭 펼치기·스크롤) 포커스와 D2D 말풍선(TBalloonTip)을 준다.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Types,
  Vcl.WinControls,
  Vcl.BalloonTip,
  Vcl.Controls;           { IErrorState — 오류 표시가 가능한 컨트롤 판정 }
{$ENDREGION}

type
  /// <summary>입력 통과 여부를 판정하는 함수와 실패 시 표시할 사유, 대상 컨트롤, 포커스 이동 여부를 담는다.</summary>
  TValidationRule = record
    Cond: TFunc<Boolean>;
    Msg: string;
    Ctrl: TWinControl;
    MoveFocus: Boolean;
    /// <summary>있으면 <c>Msg</c> 대신 부른다 — 이름 붙은 규칙의 사유는 판정할 때 정해진다.</summary>
    MsgOf: TFunc<string>;
    /// <summary>규칙이 함께 보는 다른 칸(<c>SameAs</c>·<c>After</c>…). 해제되면 규칙을 걷는다.</summary>
    Ref: TWinControl;
  end;

  /// <summary>선언 규칙에 걸린 칸 하나 — <see cref="CollectInputFailures"/> 의 결과 항목.</summary>
  TValidationFailure = record
    /// <summary>실패한 컨트롤.</summary>
    Control: TWinControl;
    /// <summary>사용자에게 보일 사유(항목 이름 포함).</summary>
    Msg: string;
  end;

  TValidator = class;

  /// <summary>코드 검증 — 실패면 False 와 함께 <paramref name="AError"/> 에 사유(항목 이름 없이)를 채운다.</summary>
  TFieldCheck = reference to function(out AError: string): Boolean;

  /// <summary>
  ///   한 칸에 붙이는 규칙 — <c>Validator.Field(eEnd).Required.After(eStart)</c> 처럼 잇는다.
  /// </summary>
  /// <remarks>
  ///   한 번 선언하면(<c>FormCreate</c>) <c>Execute</c> 가 끝나도 남는다 — 저장할 때마다 다시 더하지 않는다.
  ///   <para>숨긴·막힌 칸의 규칙은 건너뛴다. <c>Required</c>·<c>RequiredIf</c> 말고는 빈 칸을 통과시킨다.</para>
  ///   <para>값은 칸의 published 속성으로 읽는다: <c>DateTime</c> → <c>Checked</c> → <c>Text</c> → <c>ItemIndex</c>.</para>
  /// </remarks>
  TFieldRules = record
  private
    FValidator: TValidator;
    FControl: TWinControl;
    function Add(const ACond: TFunc<Boolean>; const AMsgOf: TFunc<string>; ARef: TWinControl): TFieldRules;
  public
    /// <summary>비어 있으면 실패. 체크 상자는 체크돼야, 목록은 하나를 골라야 통과.</summary>
    function Required(const AMessage: string = ''): TFieldRules;
    /// <summary>이름 붙은 규칙(<c>System.ValidationRules</c> — <c>email</c>·<c>bizno</c>·<c>integer:1..100</c> …).</summary>
    function Rule(const ARule: string): TFieldRules;
    /// <summary>값이 <paramref name="AOther"/> 와 같아야 한다(비밀번호 확인).</summary>
    function SameAs(AOther: TWinControl; const AMessage: string = ''): TFieldRules;
    /// <summary>값이 <paramref name="AOther"/> 보다 커야(날짜면 뒤여야) 한다. 둘 다 숫자·날짜로 읽힐 때만 본다.</summary>
    function After(AOther: TWinControl; AAllowEqual: Boolean = False; const AMessage: string = ''): TFieldRules;
    /// <summary><paramref name="AOther"/> 의 값이 <paramref name="AValue"/> 이면 필수.</summary>
    function RequiredIf(AOther: TWinControl; const AValue: string; const AMessage: string = ''): TFieldRules;
    /// <summary>앱 조건. 판정은 검증할 때마다 한다.</summary>
    function Check(const ACondition: TFunc<Boolean>; const AMessage: string): TFieldRules; overload;
    /// <summary>
    ///   코드 검증 — 사유를 판정하면서 정한다(「재고가 3개 남았습니다」). 사유 앞에 항목 이름이 붙는다.
    ///   빈 칸도 부른다.
    /// </summary>
    function Check(const ACheck: TFieldCheck): TFieldRules; overload;
  end;

  /// <summary>폼 입력 검증기. Add 로 룰을 누적하고 Execute 로 일괄 평가한다.</summary>
  /// <remarks>
  ///   주의: <c>Execute</c> 는 <b>실패한 칸 전부</b>에 오류 테두리를 세우고 <b>첫 칸</b>에만 포커스·말풍선을
  ///   준다 — 첫 칸만 표시하면 그 칸을 고치고 다시 저장을 눌러야 둘째 칸이 드러난다.
  ///   <para>주의: 지난 회차에 표시한 칸은 <b>규칙 목록과 무관하게</b> 전부 지운다. 규칙을 상황에 따라
  ///   다르게 더하는 폼에서 빨간 테두리가 영원히 남지 않게 하려는 것이다.</para>
  ///   <para>주의: 실패한 칸이 숨은 탭·스크롤 밖에 있으면 <see cref="EnsureControlVisible"/> 로 드러낸 뒤
  ///   포커스를 준다 — 안 보이는 칸에 말풍선만 뜨지 않게 한다.</para>
  ///   <para>선언 규칙(<c>Required</c>·<c>Pattern</c>·<c>OnValidate</c>)은 <c>TCustomForm.ValidateInputs</c>
  ///   가 모아 <see cref="AddFront"/> 로 앞에 세운다 — 앱 규칙보다 먼저 평가된다.</para>
  /// </remarks>
  TValidator = class
  strict private
    class constructor Create;
  private
    FBalloon: TBalloonTip;
    FFrontCount: Integer;
    { 지난 Execute 가 오류를 세운 컨트롤 — 다음 회차에 규칙 목록과 무관하게 지운다. }
    FMarked: TList<TWinControl>;
    { FMarked 의 컨트롤이 해제되면 목록에서 빼는 통지 수신자(검증기는 TComponent 가 아니다). }
    FNotifier: TComponent;
    FRules: TList<TValidationRule>;
    { Field 로 선언한 규칙 — Execute 가 끝나도 남는다. }
    FStanding: TList<TValidationRule>;

    procedure AddRule(const ACond: TFunc<Boolean>; const AMessage: string; AControl: TWinControl;
      AMoveFocus: Boolean; AFront: Boolean);
    procedure AddStanding(AControl: TWinControl; const ACond: TFunc<Boolean>; const AMsgOf: TFunc<string>;
      ARef: TWinControl);
    function  ActiveRules(AScope: TWinControl): TArray<TValidationRule>;
    procedure ClearMarks;
    function  FindFailures(const ARules: TArray<TValidationRule>): TList<Integer>;
    procedure PresentFirst(const ARule: TValidationRule);
    procedure Present(AControl: TWinControl; const AMessage: string);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>단순 조건 룰. 조건은 Add 호출 시점에 캡처되어 Execute 시 평가됩니다.</summary>
    /// <remarks>주의: 값을 <b>지금</b> 잡습니다. 규칙을 미리 등록해 두고 나중에 실행하려면 람다 판을 쓰십시오.</remarks>
    procedure Add(const ACondition: Boolean; const AMessage: string; AControl: TWinControl = nil;
      AMoveFocus: Boolean = True); overload;
    /// <summary>람다 조건 룰. 조건은 Execute 시점에 평가됩니다(지연).</summary>
    procedure Add(const ACondition: TFunc<Boolean>; const AMessage: string; AControl: TWinControl = nil;
      AMoveFocus: Boolean = True); overload;
    /// <summary>이미 판정이 끝난 실패를 <b>앞에</b> 세웁니다. 선언 규칙(탭 순서)이 앱 규칙보다 먼저 보이게.</summary>
    /// <param name="AMessage">사용자에게 보일 사유.</param>
    /// <param name="AControl">실패한 칸.</param>
    procedure AddFront(const AMessage: string; AControl: TWinControl);
    /// <summary>누적된 룰을 모두 제거합니다(Execute 가 끝에 자동 호출). <see cref="Field"/> 규칙은 남습니다.</summary>
    procedure Clear;
    /// <summary>칸에 규칙을 붙입니다 — <c>Field(eEnd).Required.After(eStart)</c>. 한 번 선언하면 남습니다.</summary>
    function  Field(AControl: TWinControl): TFieldRules;
    /// <summary><see cref="Field"/> 로 붙인 규칙을 모두 걷습니다.</summary>
    procedure ClearFields;
    /// <summary>
    ///   추가 순서대로 평가. 실패한 칸 전부에 오류 표시를 세우고 첫 실패 칸을 드러내 포커스·말풍선을
    ///   준 뒤 False. 전부 통과하면 True. 호출 후 룰은 자동으로 비워집니다.
    /// </summary>
    function  Execute: Boolean; overload;
    /// <summary><see cref="Field"/> 규칙은 <paramref name="AScope"/> 안의 칸 것만 봅니다(폼 안 대화상자 하나만 검증할 때).</summary>
    function  Execute(AScope: TWinControl): Boolean; overload;
    /// <summary>화면에 아무것도 하지 않고 판정만. 룰은 남습니다 — 저장 단추 활성화 같은 데 씁니다.</summary>
    function  IsValid: Boolean;

    /// <summary>
    ///   모든 검증 말풍선의 기본 스타일(전역). 한 번 지정하면 이후 모든 Execute 에 적용됩니다.
    ///   기본값은 DefaultBalloonStyle 입니다.
    /// </summary>
    class var BalloonStyle: TBalloonStyle;
  end;

/// <summary>
///   컨트롤이 화면에 보이도록 조상들을 연다 — 비활성 페이지는 활성화하고, 스크롤 상자는 그 칸이
///   보이는 자리로 스크롤한다.
/// </summary>
/// <remarks>
///   포커스를 주기 전에 부른다. <c>CanFocus</c> 는 조상 페이지가 숨어 있으면 False 라, 이것 없이는
///   비활성 탭의 칸에 포커스가 가지 않고 말풍선만 그 좌표에 뜬다.
/// </remarks>
/// <param name="AControl">드러낼 컨트롤.</param>
procedure EnsureControlVisible(AControl: TControl);

/// <summary>
///   <paramref name="ARoot"/> 아래의 입력 컨트롤을 탭 순서로 훑어 <c>IValidatable</c> 규칙을 평가하고,
///   실패를 <paramref name="AValidator"/> 앞에 세운 뒤 <c>Execute</c> 한다.
/// </summary>
/// <remarks>
///   저장 단추의 검증이 한 줄이 된다 — 규칙은 컨트롤(<c>Required</c>·<c>MinLength</c>·<c>Pattern</c>·
///   <c>OnValidate</c>)에 선언해 둔다. 폼 전체는 <c>TCustomForm.ValidateInputs</c>, 페이지·패널 하나만
///   보려면 그 컨트롤을 <paramref name="ARoot"/> 로 준다.
///   <para>숨긴(<c>Visible = False</c>)·비활성 컨트롤은 건너뛴다. 비활성 <b>탭</b> 안의 컨트롤은
///   검사한다 — 실패하면 그 탭을 펼쳐 보인다.</para>
///   <para>앱이 <paramref name="AValidator"/> 에 미리 <c>Add</c> 한 규칙은 선언 규칙 뒤에 평가된다.</para>
/// </remarks>
/// <param name="ARoot">훑기 시작할 컨테이너.</param>
/// <param name="AValidator">실패를 세우고 보여 줄 검증기.</param>
/// <returns>전부 통과면 True.</returns>
function ValidateInputsIn(ARoot: TWinControl; AValidator: TValidator): Boolean;

/// <summary>
///   <paramref name="ARoot"/> 아래의 <c>IValidatable</c> 컨트롤을 탭 순서로 판정만 해서 실패 목록을 돌려준다.
///   화면에는 아무것도 하지 않는다.
/// </summary>
/// <remarks>
///   「모으기」와 「보여주기」를 가른 것이다. 말풍선 대신 안내 막대에 목록을 띄우거나, 저장 단추를
///   실패가 없을 때만 켜고 싶은 앱은 이것을 쓴다. <see cref="ValidateInputsIn"/> 도 이것으로 모은다.
/// </remarks>
/// <param name="ARoot">훑기 시작할 컨테이너.</param>
/// <returns>탭 순서의 실패 목록. 없으면 빈 배열.</returns>
function CollectInputFailures(ARoot: TWinControl): TArray<TValidationFailure>;

/// <summary><paramref name="ARoot"/> 아래에서 읽지 못한 입력(정수 칸의 1234.5)이 남은 첫 칸. 없으면 nil.</summary>
/// <remarks>
///   그런 칸의 값은 화면에 보이는 것이 아니라 앞서 맞았던 것이다. 필수·규칙 검사와 달리 언제나 잘못이다.
///   <para>숨긴·비활성·읽기 전용 칸은 고칠 수 없으므로 건너뛰고, 다른 탭에 있는 칸은 본다. MDI 자식 폼은 저마다 따로다.</para>
/// </remarks>
/// <param name="ARoot">훑기 시작할 컨테이너.</param>
/// <param name="AReason">사용자에게 보일 까닭(항목 이름 포함).</param>
/// <returns>고쳐야 할 첫 칸.</returns>
function FindUnreadInput(ARoot: TWinControl; out AReason: string): TWinControl;

/// <summary>읽지 못한 입력이 남았으면 그 칸을 드러내 포커스와 까닭을 보인다.</summary>
/// <param name="ARoot">훑기 시작할 컨테이너.</param>
/// <returns>남은 것이 없으면 True.</returns>
function CheckInputsRead(ARoot: TWinControl): Boolean;

/// <summary>
///   치던 칸을 확정하고 <paramref name="ARoot"/> 아래에 읽지 못한 입력이 없는지 본다 — 저장하기 전의 한 줄.
///   폼 전체는 <c>TCustomForm.FinishInputs</c>.
/// </summary>
/// <param name="ARoot">패널·프레임·폼.</param>
/// <returns>저장해도 되면 True. False 면 그 칸에 포커스와 까닭이 가 있다.</returns>
function FinishInputsIn(ARoot: TWinControl): Boolean;

/// <summary>입력을 받아들이는 결과인가 — 확인·예·모두·모두 예·계속.</summary>
/// <param name="AResult"><c>ModalResult</c>.</param>
/// <returns>받아들이는 결과면 True.</returns>
function AcceptsInput(AResult: Integer): Boolean;
/// <summary>입력을 버리는 결과인가 — 취소·닫기·아니요·모두 아니요·중단·무시. 이런 단추는 무엇으로도 막지 않는다.</summary>
/// <param name="AResult"><c>ModalResult</c>.</param>
/// <returns>버리는 결과면 True.</returns>
function RefusesInput(AResult: Integer): Boolean;

implementation

{$REGION 'uses'}
uses
  System.TypInfo,
  System.Decimals,
  Vcl.WinForms,
    { nothing of it is used }
  System.Hangul,
  System.Lang,
  Vcl.Labels,
  System.ValidationRules,
  Vcl.MessageDialog;
{$ENDREGION}

procedure EnsureControlVisible(AControl: TControl);
begin
  if not Assigned(AControl) then
  begin
    Exit;
  end;

  { 바깥에서 안으로 — 부모가 먼저 열려야 자식의 좌표가 뜻을 가진다. }
  var LChain := TList<TControl>.Create;
  try
    var LCur := AControl;
    while Assigned(LCur) do
    begin
      LChain.Insert(0, LCur);
      LCur := LCur.Parent;
    end;

    for var I := 0 to LChain.Count - 2 do
    begin
      var LParent := LChain[I];
      var LChild := LChain[I + 1];

      { SC 컨테이너(페이지 컨트롤·스크롤 상자)는 인터페이스로 묻는다 — 구체 클래스를 알면
        이 유닛이 Widgets 패키지에 묶인다. }
      var LHost: IRevealHost;
      if Supports(LParent, IRevealHost, LHost) then
      begin
        LHost.RevealChild(LChild);
      end
      ;
    end;
  finally
    LChain.Free;
  end;
end;

{ 숨긴·비활성 조상이 있으면 검사 대상이 아니다. 단, 페이지(탭)는 비활성이어도 그 안의 칸은 검사한다 —
  사용자가 안 본 탭의 빈 필수 칸이야말로 저장 시점에 잡아야 하는 것이다. }
function InputReachable(AControl: TControl): Boolean;
begin
  Result := False;

  var LCur := AControl;
  while Assigned(LCur) do
  begin
    if not LCur.Enabled then
    begin
      Exit;
    end;

    { 페이지(탭) 판정도 클래스가 아니라 「부모가 드러낼 수 있는 컨테이너인가」로 한다. }
    var LIsSheet := 
      (Assigned(LCur.Parent) and Supports(LCur.Parent, IRevealHost));
    if not LCur.Visible and not LIsSheet then
    begin
      Exit;
    end;

    LCur := LCur.Parent;
  end;

  Result := True;
end;

function CollectInputFailures(ARoot: TWinControl): TArray<TValidationFailure>;
begin
  Result := nil;

  if not Assigned(ARoot) then
  begin
    Exit;
  end;

  var LFailures := TList<TValidationFailure>.Create;
  { 주의: LAll 은 TList 로 남는다 — VCL 의 TWinControl.GetTabOrderList(List: TList) 가 받는다. }
  var LAll := TList.Create;
  try
    ARoot.GetTabOrderList(LAll);

    for var I := 0 to LAll.Count - 1 do
    begin
      var LCtrl := TWinControl(LAll[I]);
      var LTarget: IValidatable;
      if not Supports(LCtrl, IValidatable, LTarget) or not InputReachable(LCtrl) then
      begin
        Continue;
      end;

      var LError: string;
      if not LTarget.ValidateInput(LError) then
      begin
        var LFailure: TValidationFailure;
        LFailure.Control := LCtrl;
        LFailure.Msg := LError;
        LFailures.Add(LFailure);
      end;
    end;

    Result := LFailures.ToArray;
  finally
    LAll.Free;
    LFailures.Free;
  end;
end;

function ValidateInputsIn(ARoot: TWinControl; AValidator: TValidator): Boolean;
begin
  if not Assigned(ARoot) or not Assigned(AValidator) then
  begin
    Exit(True);
  end;

  for var LFailure in CollectInputFailures(ARoot) do
  begin
    AValidator.AddFront(LFailure.Msg, LFailure.Control);
  end;

  Result := AValidator.Execute(ARoot);
end;

type
  { 표시한 컨트롤이 해제되면 검증기의 목록에서 뺀다. }
  TValidatorNotifier = class(TComponent)
  public
    FMarked: TList<TWinControl>;
    FStanding: TList<TValidationRule>;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  end;

procedure TValidatorNotifier.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and Assigned(FMarked) then
  begin
    FMarked.Remove(TWinControl(AComponent));
  end;

  { 주의: Field 규칙의 람다가 그 칸을 쥐고 있다 — 동적으로 만들고 지우는 칸이면 남은 규칙이 해제된 객체를 읽는다. }
  if (AOperation = opRemove) and Assigned(FStanding) then
  begin
    for var I := FStanding.Count - 1 downto 0 do
    begin
      if (FStanding[I].Ctrl = AComponent) or (FStanding[I].Ref = AComponent) then
      begin
        FStanding.Delete(I);
      end;
    end;
  end;
end;

{$REGION '칸의 값'}
function InputDisplayName(AControl: TWinControl): string;
begin
  Result := TLabel.CaptionFor(AControl);
  if Result = '' then
  begin
    Result := AControl.Name;
  end;
end;

function InputWithName(AControl: TWinControl; const AMessage: string): string;
begin
  var LName := InputDisplayName(AControl);
  if LName = '' then
  begin
    Result := AMessage;
  end
  else
  begin
    Result := LName + ': ' + AMessage;
  end;
end;

function InputIsDate(AControl: TControl): Boolean;
begin
  Result := IsPublishedProp(AControl, 'DateTime');
end;

function InputText(AControl: TControl): string;
begin
  if InputIsDate(AControl) then
  begin
    Result := FloatToStr(GetFloatProp(AControl, 'DateTime'));
  end
  else
  if IsPublishedProp(AControl, 'Checked') then
  begin
    Result := BoolToStr(GetOrdProp(AControl, 'Checked') <> 0, True);
  end
  else
  if IsPublishedProp(AControl, 'Text') then
  begin
    Result := GetStrProp(AControl, 'Text');
  end
  else
  if IsPublishedProp(AControl, 'ItemIndex') then
  begin
    Result := IntToStr(GetOrdProp(AControl, 'ItemIndex'));
  end
  else
  begin
    Result := '';
  end;
end;

function InputEmpty(AControl: TControl): Boolean;
begin
  if InputIsDate(AControl) then
  begin
    Result := GetFloatProp(AControl, 'DateTime') = 0;
  end
  else
  if IsPublishedProp(AControl, 'Checked') then
  begin
    Result := GetOrdProp(AControl, 'Checked') = 0;
  end
  else
  if IsPublishedProp(AControl, 'Text') then
  begin
    Result := Trim(GetStrProp(AControl, 'Text')) = '';
  end
  else
  if IsPublishedProp(AControl, 'ItemIndex') then
  begin
    Result := GetOrdProp(AControl, 'ItemIndex') < 0;
  end
  else
  begin
    Result := False;
  end;
end;

function InputNumber(AControl: TControl; out AValue: Double): Boolean;
begin
  if InputIsDate(AControl) then
  begin
    AValue := GetFloatProp(AControl, 'DateTime');
    Exit(AValue <> 0);
  end;

  var LNumber: TDecimal;
  Result := TDecimal.TryParse(InputText(AControl), LNumber, FormatSettings);
  AValue := if Result then LNumber.ToDouble else 0;
end;
{$ENDREGION}

{$REGION 'TValidator'}

class constructor TValidator.Create;
begin
  BalloonStyle := DefaultBalloonStyle;
end;

constructor TValidator.Create;
begin
  inherited Create;

  FRules := TList<TValidationRule>.Create;
  FStanding := TList<TValidationRule>.Create;
  FMarked := TList<TWinControl>.Create;
  FNotifier := TValidatorNotifier.Create(nil);
  TValidatorNotifier(FNotifier).FMarked := FMarked;
  TValidatorNotifier(FNotifier).FStanding := FStanding;
end;

destructor TValidator.Destroy;
begin
  FRules.Free;
  // 통지를 먼저 끊는다 — 남은 표시 컨트롤의 FreeNotification 목록에서 빠진다.
  FNotifier.Free;
  FStanding.Free;
  FMarked.Free;
  FBalloon.Free;

  inherited;
end;

procedure TValidator.AddRule(const ACond: TFunc<Boolean>; const AMessage: string; AControl: TWinControl;
  AMoveFocus: Boolean; AFront: Boolean);
var
  LRule: TValidationRule;
begin
  LRule.Cond      := ACond;
  LRule.Msg       := AMessage;
  LRule.Ctrl      := AControl;
  LRule.MoveFocus := AMoveFocus;
  LRule.MsgOf     := nil;
  LRule.Ref       := nil;

  if AFront then
  begin
    FRules.Insert(FFrontCount, LRule);
    Inc(FFrontCount);
  end
  else
  begin
    FRules.Add(LRule);
  end;
end;

procedure TValidator.Add(const ACondition: Boolean; const AMessage: string; AControl: TWinControl;
  AMoveFocus: Boolean);
var
  LValue: Boolean;
begin
  // 호출 시점 값을 캡처해 람다로 래핑 — 클로저 캡처용 var 블록 필수
  LValue := ACondition;
  AddRule(
    function: Boolean
    begin
      Result := LValue;
    end,
    AMessage, AControl, AMoveFocus, False);
end;

procedure TValidator.Add(const ACondition: TFunc<Boolean>; const AMessage: string; AControl: TWinControl;
  AMoveFocus: Boolean);
begin
  AddRule(ACondition, AMessage, AControl, AMoveFocus, False);
end;

procedure TValidator.AddFront(const AMessage: string; AControl: TWinControl);
begin
  AddRule(
    function: Boolean
    begin
      Result := False;
    end,
    AMessage, AControl, True, True);
end;

procedure TValidator.Clear;
begin
  FRules.Clear;
  FFrontCount := 0;
end;

procedure TValidator.AddStanding(AControl: TWinControl; const ACond: TFunc<Boolean>; const AMsgOf: TFunc<string>;
  ARef: TWinControl);
var
  LCtrl: TWinControl;
  LCond: TFunc<Boolean>;
  LRule: TValidationRule;
begin
  LCtrl := AControl;
  LCond := ACond;
  { 숨긴·막힌 칸은 선언 규칙처럼 건너뛴다 — 지금 쓸 수 없는 칸으로 저장을 막지 않는다. }
  LRule.Cond :=
    function: Boolean
    begin
      Result := not InputReachable(LCtrl) or LCond();
    end;
  LRule.Msg := '';
  LRule.MsgOf := AMsgOf;
  LRule.Ctrl := AControl;
  LRule.Ref := ARef;
  LRule.MoveFocus := True;
  FStanding.Add(LRule);
  AControl.FreeNotification(FNotifier);
  if Assigned(ARef) then
  begin
    ARef.FreeNotification(FNotifier);
  end;
end;

function TValidator.Field(AControl: TWinControl): TFieldRules;
begin
  Assert(Assigned(AControl));
  Result.FValidator := Self;
  Result.FControl := AControl;
end;

procedure TValidator.ClearFields;
begin
  FStanding.Clear;
end;

{ 평가 순서: 선언 규칙(앞) → Field 규칙 → Add 규칙. }
function TValidator.ActiveRules(AScope: TWinControl): TArray<TValidationRule>;
begin
  var LList := TList<TValidationRule>.Create;
  try
    for var I := 0 to FFrontCount - 1 do
    begin
      LList.Add(FRules[I]);
    end;

    for var LRule in FStanding do
    begin
      if not Assigned(AScope) or (LRule.Ctrl = AScope) or AScope.ContainsControl(LRule.Ctrl) then
      begin
        LList.Add(LRule);
      end;
    end;

    for var I := FFrontCount to FRules.Count - 1 do
    begin
      LList.Add(FRules[I]);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function RuleMessage(const ARule: TValidationRule): string;
begin
  if Assigned(ARule.MsgOf) then
  begin
    Result := ARule.MsgOf();
  end
  else
  begin
    Result := ARule.Msg;
  end;
end;

{ 검증 대상 컨트롤이 오류 상태를 표시할 수 있으면(에디터 계열) 사유를 세우거나 지운다.
  주의: 말풍선은 한 번 뜨고 사라져서, 다른 칸을 보다 돌아오면 어느 칸이 문제였는지 알 수 없다 —
  테두리에 상태가 남아야 한다. }
procedure SetControlError(AControl: TWinControl; const AMessage: string);
begin
  { 주의: 클래스가 아니라 <b>인터페이스</b>로 판정한다. 그래야 메모처럼
    TCustomEdit 계보 밖의 입력 컨트롤도 검증에 걸렸을 때 표시가 난다. }
  var LTarget: IErrorState;
  if Supports(AControl, IErrorState, LTarget) then
  begin
    LTarget.SetErrorText(AMessage);
  end;
end;

procedure TValidator.ClearMarks;
begin
  for var LCtrl in FMarked do
  begin
    SetControlError(LCtrl, '');
  end;

  FMarked.Clear;
end;

function TValidator.FindFailures(const ARules: TArray<TValidationRule>): TList<Integer>;
begin
  Result := TList<Integer>.Create;

  for var I := 0 to High(ARules) do
  begin
    var LCond := ARules[I].Cond;

    if not Assigned(LCond) or not LCond() then
    begin
      Result.Add(I);
    end;
  end;
end;

function TValidator.IsValid: Boolean;
begin
  var LFailures := FindFailures(ActiveRules(nil));
  try
    Result := LFailures.Count = 0;
  finally
    LFailures.Free;
  end;
end;

procedure TValidator.Present(AControl: TWinControl; const AMessage: string);
begin
  var LRule := Default(TValidationRule);
  LRule.Ctrl := AControl;
  LRule.Msg := AMessage;
  LRule.MoveFocus := True;
  PresentFirst(LRule);
end;

function FindUnreadInput(ARoot: TWinControl; out AReason: string): TWinControl;

  { 숨긴 것은 고칠 수 없다. 펼치지 않은 페이지는 숨긴 것이 아니다 — 탭이 있으면 연다. }
  function Reachable(AChild: TControl): Boolean;
  begin
    Result := AChild.Enabled and not AChild.KeepsTab;
    if Result and IsPublishedProp(AChild, 'TabVisible') and Supports(AChild.Parent, IRevealHost) then
    begin
      Result := GetOrdProp(AChild, 'TabVisible') <> 0;
    end
    else
    begin
      Result := Result and AChild.Visible;
    end;
  end;

  function FindIn(AParent: TWinControl; out AText: string): TWinControl;
  begin
    Result := nil;
    var I := 0;
    { 확정하며 부른 앱의 코드가 칸을 없앨 수 있다 }
    while I < AParent.ControlCount do
    begin
      var LChild := AParent.Controls[I];
      Inc(I);
      if (LChild is TWinControl) and Reachable(LChild) then
      begin
        Result := FindIn(TWinControl(LChild), AText);
        if not Assigned(Result) and
          (TWinControl(LChild).InputUnread(AText) or TWinControl(LChild).ValueRefused(AText)) then
        begin
          Result := TWinControl(LChild);
          AText := InputWithName(Result, AText);
        end;

        if Assigned(Result) then
        begin
          Exit;
        end;
      end;
    end;
  end;

begin
  AReason := '';
  Result := if Assigned(ARoot) then FindIn(ARoot, AReason) else nil;
end;

var
  { 까닭을 보이기만 한다. 폼의 것을 쓰면 앱이 더해 둔 규칙이 함께 비워진다 }
  GUnreadTeller: TValidator;

function AcceptsInput(AResult: Integer): Boolean;
begin
  Result := AResult in [mrOk, mrYes, mrAll, mrYesToAll, mrContinue];
end;

function RefusesInput(AResult: Integer): Boolean;
begin
  Result := AResult in [mrCancel, mrClose, mrNo, mrNoToAll, mrAbort, mrIgnore];
end;

function CheckInputsRead(ARoot: TWinControl): Boolean;
begin
  var LReason: string;
  var LControl := FindUnreadInput(ARoot, LReason);
  Result := not Assigned(LControl);
  if Result then
  begin
    Exit;
  end;

  if not Assigned(GUnreadTeller) then
  begin
    GUnreadTeller := TValidator.Create;
  end;

  GUnreadTeller.Present(LControl, LReason);
end;

function FinishInputsIn(ARoot: TWinControl): Boolean;
begin
  Result := True;
  if not Assigned(ARoot) then
  begin
    Exit;
  end;

  var LForm := GetParentForm(ARoot);
  if Assigned(LForm) and ARoot.HoldsControl(LForm.ActiveControl) then
  begin
    try
      if not LForm.FinishFocusedEdit then
      begin
        Exit(False);
      end;
    except
      { 필드가 받지 않은 값이면 아래에서 그 칸과 까닭을 보인다. 다른 오류는 그대로 알린다 }
      var LReason: string;
      if not Assigned(FindUnreadInput(ARoot, LReason)) then
      begin
        raise;
      end;
    end;
  end;

  Result := CheckInputsRead(ARoot);
end;

{ 포커스가 AControl 안의 다른 컨트롤에 있다 }
function HoldsFocus(AControl: TWinControl): Boolean;
begin
  var LForm := GetParentForm(AControl);
  Result := Assigned(LForm) and (LForm.ActiveControl <> AControl) and AControl.HoldsControl(LForm.ActiveControl);
end;

procedure TValidator.PresentFirst(const ARule: TValidationRule);
begin
  if Assigned(ARule.Ctrl) then
  begin
    { 숨은 탭·스크롤 밖이면 먼저 드러낸다 — 그래야 CanFocus 가 참이 되고 말풍선 좌표가 맞는다. }
    EnsureControlVisible(ARule.Ctrl);
  end;

  if Assigned(ARule.Ctrl) and ARule.Ctrl.HandleAllocated then
  begin
    // 컨트롤 하단 중앙에 말풍선 표시(핸들 없는 컨트롤은 좌표 산출 불가 → 아래 다이얼로그 폴백)
    var LTopLeft := ARule.Ctrl.ClientToScreen(Point(0, 0));
    var LRect := Rect(
      LTopLeft.X,
      LTopLeft.Y,
      LTopLeft.X + ARule.Ctrl.Width,
      LTopLeft.Y + ARule.Ctrl.Height);

    if FBalloon = nil then
    begin
      FBalloon := TBalloonTip.Create;
    end;

    // 전역 BalloonStyle 을 말풍선에 적용한 뒤 표시
    FBalloon.Style := BalloonStyle;
    FBalloon.Show(LRect, RuleMessage(ARule));

    { 안에서 고치는 중이면(그리드의 셀 편집기) 그대로 둔다 — 떠나게 하면 거부된 값을 또 넣으려 한다 }
    if ARule.MoveFocus and ARule.Ctrl.CanFocus and not HoldsFocus(ARule.Ctrl) then
    begin
      ARule.Ctrl.SetFocus;
    end;
  end
  else
  begin
    // 컨트롤 없이 경고 메시지 다이얼로그 표시
    TMessageDialog.Warning(RuleMessage(ARule));
  end;
end;

function TValidator.Execute: Boolean;
begin
  Result := Execute(nil);
end;

function TValidator.Execute(AScope: TWinControl): Boolean;
begin
  { 주의: 지난 회차의 오류 표시를 <b>규칙 목록과 무관하게</b> 전부 지운다. 이번 규칙의 컨트롤만 지우면
    상황에 따라 규칙을 다르게 더하는 폼에서 고쳐진 칸에 빨간 테두리가 남는다. }
  ClearMarks;

  { 주의: 규칙은 무슨 일이 있어도 이 회차에 비운다 — 조건 람다가 예외를 내면(StrToInt 등) 규칙이 남아 다음 저장에 쌓여,
    고친 칸이 앞 회차의 실패로 계속 걸렸다. }
  var LFailures: TList<Integer> := nil;
  try
    var LRules := ActiveRules(AScope);
    LFailures := FindFailures(LRules);
    if LFailures.Count = 0 then
    begin
      Result := True;

      Exit;
    end;

    { 실패한 칸 전부에 사유를 남긴다 — 첫 칸을 고치고 다시 눌러야 둘째 칸이 드러나면 답답하다.
      같은 칸에 규칙이 여럿이면 먼저 걸린 사유가 남는다. }
    for var I := 0 to LFailures.Count - 1 do
    begin
      var LRule := LRules[LFailures[I]];
      if Assigned(LRule.Ctrl) and not FMarked.Contains(LRule.Ctrl) then
      begin
        SetControlError(LRule.Ctrl, RuleMessage(LRule));
        { 주의: 회차를 넘어 쥐므로 해제를 통지받는다 — 동적 상세 행의 편집기처럼 그 사이 해제되면 다음 회차 ClearMarks 가
          해제된 객체를 건드려 AV 가 났다. }
        FMarked.Add(LRule.Ctrl);
        LRule.Ctrl.FreeNotification(FNotifier);
      end;
    end;

    PresentFirst(LRules[LFailures[0]]);
    Result := False;
  finally
    LFailures.Free;
    Clear;
  end;
end;

{$ENDREGION}

{$REGION 'TFieldRules'}
function TFieldRules.Add(const ACond: TFunc<Boolean>; const AMsgOf: TFunc<string>; ARef: TWinControl): TFieldRules;
begin
  FValidator.AddStanding(FControl, ACond, AMsgOf, ARef);
  Result := Self;
end;

function TFieldRules.Required(const AMessage: string): TFieldRules;
var
  LCtrl: TWinControl;
  LMsg: string;
begin
  LCtrl := FControl;
  LMsg := AMessage;
  Result := Add(
    function: Boolean
    begin
      Result := not InputEmpty(LCtrl);
    end,
    function: string
    begin
      if LMsg <> '' then
      begin
        Result := LMsg;
      end
      else
      begin
        Result := InputWithName(LCtrl, SLangDef('input.required', '필수 입력 항목입니다.'));
      end;
    end, nil);
end;

function TFieldRules.Rule(const ARule: string): TFieldRules;
var
  LCtrl: TWinControl;
  LRule: string;
  LError: string;
begin
  LCtrl := FControl;
  LRule := ARule;
  LError := '';
  { 주의: 두 람다가 LError 를 함께 쥔다 — 판정이 사유를 남기고 표시가 그것을 읽는다. }
  Result := Add(
    function: Boolean
    begin
      Result := TValidationRules.Check(LRule, InputText(LCtrl), LError);
    end,
    function: string
    begin
      Result := InputWithName(LCtrl, LError);
    end, nil);
end;

function TFieldRules.SameAs(AOther: TWinControl; const AMessage: string): TFieldRules;
var
  LCtrl, LOther: TWinControl;
  LMsg: string;
begin
  LCtrl := FControl;
  LOther := AOther;
  LMsg := AMessage;
  Result := Add(
    function: Boolean
    begin
      Result := InputEmpty(LCtrl) or (InputText(LCtrl) = InputText(LOther));
    end,
    function: string
    begin
      if LMsg <> '' then
      begin
        Result := LMsg;
      end
      else
      begin
        Result := InputWithName(LCtrl, JosaFix(SLangDef('input.rule.same', '%s와(과) 같지 않습니다.',
          [InputDisplayName(LOther)])));
      end;
    end, AOther);
end;

function TFieldRules.After(AOther: TWinControl; AAllowEqual: Boolean; const AMessage: string): TFieldRules;
var
  LCtrl, LOther: TWinControl;
  LEqual: Boolean;
  LMsg: string;
begin
  LCtrl := FControl;
  LOther := AOther;
  LEqual := AAllowEqual;
  LMsg := AMessage;
  Result := Add(
    function: Boolean
    begin
      var LMine, LTheirs: Double;
      if not InputNumber(LCtrl, LMine) or not InputNumber(LOther, LTheirs) then
      begin
        Exit(True);
      end;

      Result := (LMine > LTheirs) or (LEqual and (LMine = LTheirs));
    end,
    function: string
    begin
      if LMsg <> '' then
      begin
        Result := LMsg;
      end
      else
      if InputIsDate(LCtrl) then
      begin
        Result := InputWithName(LCtrl, JosaFix(SLangDef('input.rule.after', '%s보다 뒤여야 합니다.',
          [InputDisplayName(LOther)])));
      end
      else
      begin
        Result := InputWithName(LCtrl, JosaFix(SLangDef('input.rule.greater', '%s보다 커야 합니다.',
          [InputDisplayName(LOther)])));
      end;
    end, AOther);
end;

function TFieldRules.RequiredIf(AOther: TWinControl; const AValue: string; const AMessage: string): TFieldRules;
var
  LCtrl, LOther: TWinControl;
  LValue, LMsg: string;
begin
  LCtrl := FControl;
  LOther := AOther;
  LValue := AValue;
  LMsg := AMessage;
  Result := Add(
    function: Boolean
    begin
      Result := not SameText(InputText(LOther), LValue) or not InputEmpty(LCtrl);
    end,
    function: string
    begin
      if LMsg <> '' then
      begin
        Result := LMsg;
      end
      else
      begin
        Result := InputWithName(LCtrl, SLangDef('input.required', '필수 입력 항목입니다.'));
      end;
    end, AOther);
end;

function TFieldRules.Check(const ACheck: TFieldCheck): TFieldRules;
var
  LCtrl: TWinControl;
  LCheck: TFieldCheck;
  LError: string;
begin
  LCtrl := FControl;
  LCheck := ACheck;
  LError := '';
  { 주의: 두 람다가 LError 를 함께 쥔다 — 판정이 사유를 남기고 표시가 그것을 읽는다. }
  Result := Add(
    function: Boolean
    begin
      LError := '';
      Result := LCheck(LError);
    end,
    function: string
    begin
      Result := InputWithName(LCtrl, LError);
    end, nil);
end;

function TFieldRules.Check(const ACondition: TFunc<Boolean>; const AMessage: string): TFieldRules;
var
  LMsg: string;
begin
  LMsg := AMessage;
  Result := Add(ACondition,
    function: string
    begin
      Result := LMsg;
    end, nil);
end;
{$ENDREGION}

initialization

finalization
  FreeAndNil(GUnreadTeller);

end.
