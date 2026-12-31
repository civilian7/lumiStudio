unit Vcl.Validator;

// TValidator — validates form input all at once at save time.
//   · Declared rules: a control judges itself with IValidatable (TCustomForm.ValidateInputs collects them).
//   · App rules: Add accumulates (condition, message, control) rules and Execute evaluates them.
// It raises an error border (IErrorState) on every failed box, reveals the first failed box on screen
// (opening hidden tabs, scrolling) and gives it focus and a D2D balloon (TBalloonTip).

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Types,
  Vcl.WinControls,
  Vcl.BalloonTip,
  Vcl.Controls;           { IErrorState — judges whether a control can show an error }
{$ENDREGION}

type
  /// <summary>Holds a function that judges whether input passes, the reason to show on failure, the target control and
/// whether to move focus.</summary>
  TValidationRule = record
    Cond: TFunc<Boolean>;
    Msg: string;
    Ctrl: TWinControl;
    MoveFocus: Boolean;
    /// <summary>If present, called instead of <c>Msg</c> — the reason of a named rule is decided at judgment
/// time.</summary>
    MsgOf: TFunc<string>;
    /// <summary>Another box the rule also looks at (<c>SameAs</c>, <c>After</c>…). The rule is removed when it is
/// freed.</summary>
    Ref: TWinControl;
  end;

  /// <summary>One box caught by a declared rule — a result item of <see cref="CollectInputFailures"/>.</summary>
  TValidationFailure = record
    /// <summary>Failed control.</summary>
    Control: TWinControl;
    /// <summary>Reason to show the user (including the item name).</summary>
    Msg: string;
  end;

  TValidator = class;

  /// <summary>Code validation — on failure returns False and fills <paramref name="AError"/> with the reason (without
/// the item name).</summary>
  TFieldCheck = reference to function(out AError: string): Boolean;

  /// <summary>
  ///   Rules attached to one box — chained like <c>Validator.Field(eEnd).Required.After(eStart)</c>.
  /// </summary>
  /// <remarks>
  ///   Declared once (<c>FormCreate</c>), they remain after <c>Execute</c> ends — not added again on every save.
  ///   <para>Rules of hidden or blocked boxes are skipped. Except for <c>Required</c> and <c>RequiredIf</c>, an
  ///   empty box passes.</para>
  ///   <para>The value is read with the box's published properties: <c>DateTime</c> → <c>Checked</c> → <c>Text</c>
  ///   → <c>ItemIndex</c>.</para>
  /// </remarks>
  TFieldRules = record
  private
    FValidator: TValidator;
    FControl: TWinControl;
    function Add(const ACond: TFunc<Boolean>; const AMsgOf: TFunc<string>; ARef: TWinControl): TFieldRules;
  public
    /// <summary>Fails if empty. A check box must be checked, and a list must have one picked, to pass.</summary>
    function Required(const AMessage: string = ''): TFieldRules;
    /// <summary>A named rule (<c>System.ValidationRules</c> — <c>email</c>, <c>bizno</c>, <c>integer:1..100</c>
/// …).</summary>
    function Rule(const ARule: string): TFieldRules;
    /// <summary>The value must equal that of <paramref name="AOther"/> (password confirmation).</summary>
    function SameAs(AOther: TWinControl; const AMessage: string = ''): TFieldRules;
    /// <summary>The value must be greater than (for a date, later than) that of <paramref name="AOther"/>. Checked only
/// when both read as numbers or dates.</summary>
    function After(AOther: TWinControl; AAllowEqual: Boolean = False; const AMessage: string = ''): TFieldRules;
    /// <summary>Required if the value of <paramref name="AOther"/> is <paramref name="AValue"/>.</summary>
    function RequiredIf(AOther: TWinControl; const AValue: string; const AMessage: string = ''): TFieldRules;
    /// <summary>App condition. Judged every time validation runs.</summary>
    function Check(const ACondition: TFunc<Boolean>; const AMessage: string): TFieldRules; overload;
    /// <summary>
    ///   Code validation — the reason is decided while judging ('재고가 3개 남았습니다', 3 items left in stock). The
    ///   item name is put before the reason. Called for empty boxes too.
    /// </summary>
    function Check(const ACheck: TFieldCheck): TFieldRules; overload;
  end;

  /// <summary>Form input validator. Add accumulates rules and Execute evaluates them all at once.</summary>
  /// <remarks>
  ///   Warning: <c>Execute</c> raises an error border on every failed box and gives focus and a balloon only to the
  ///   first — marking only the first box would mean the second one shows only after fixing it and pressing save
  ///   again.
  ///   <para>Warning: all boxes marked in the previous run are cleared, regardless of the rule list. This is so
  ///   that red borders do not stay forever in forms that add rules differently depending on the situation.</para>
  ///   <para>Warning: if a failed box is on a hidden tab or outside the scroll area, it is revealed with
  ///   <see cref="EnsureControlVisible"/> before giving focus — so that a balloon does not appear alone for an
  ///   invisible box.</para>
  ///   <para>Declared rules (<c>Required</c>, <c>Pattern</c>, <c>OnValidate</c>) are collected by
  ///   <c>TCustomForm.ValidateInputs</c> and put in front with <see cref="AddFront"/> — evaluated before app
  ///   rules.</para>
  /// </remarks>
  TValidator = class
  strict private
    class constructor Create;
  private
    FBalloon: TBalloonTip;
    FFrontCount: Integer;
    { Controls the previous Execute raised an error on — cleared in the next run regardless of the rule list. }
    FMarked: TList<TWinControl>;
    { Notification receiver that removes a control of FMarked from the list when freed (the validator is not a
  TComponent). }
    FNotifier: TComponent;
    FRules: TList<TValidationRule>;
    { Rules declared with Field — they remain after Execute ends. }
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

    /// <summary>Simple condition rule. The condition is captured when Add is called and evaluated at Execute.</summary>
    /// <remarks>Warning: the value is taken now. To register rules in advance and run them later, use the lambda
    ///   version.</remarks>
    procedure Add(const ACondition: Boolean; const AMessage: string; AControl: TWinControl = nil;
      AMoveFocus: Boolean = True); overload;
    /// <summary>Lambda condition rule. The condition is evaluated at Execute time (deferred).</summary>
    procedure Add(const ACondition: TFunc<Boolean>; const AMessage: string; AControl: TWinControl = nil;
      AMoveFocus: Boolean = True); overload;
    /// <summary>Puts an already judged failure in front. So that declared rules (tab order) show before app
/// rules.</summary>
    /// <param name="AMessage">Reason to show the user.</param>
    /// <param name="AControl">Failed box.</param>
    procedure AddFront(const AMessage: string; AControl: TWinControl);
    /// <summary>Removes all accumulated rules (Execute calls it automatically at the end). <see cref="Field"/> rules
/// remain.</summary>
    procedure Clear;
    /// <summary>Attaches rules to a box — <c>Field(eEnd).Required.After(eStart)</c>. Declared once, they
/// remain.</summary>
    function  Field(AControl: TWinControl): TFieldRules;
    /// <summary>Removes all rules attached with <see cref="Field"/>.</summary>
    procedure ClearFields;
    /// <summary>
    ///   Evaluates in the order added. Raises error marks on all failed boxes, reveals the first failed box, gives
    ///   it focus and a balloon, and returns False. True if all pass. The rules are cleared automatically after the
    ///   call.
    /// </summary>
    function  Execute: Boolean; overload;
    /// <summary><see cref="Field"/> rules look only at boxes inside <paramref name="AScope"/> (when validating just one
/// dialog inside a form).</summary>
    function  Execute(AScope: TWinControl): Boolean; overload;
    /// <summary>Only judges, doing nothing on screen. The rules remain — used for things like enabling the save
/// button.</summary>
    function  IsValid: Boolean;

    /// <summary>
    ///   Default style of all validation balloons (global). Once set it applies to every later Execute.
    ///   The default is DefaultBalloonStyle.
    /// </summary>
    class var BalloonStyle: TBalloonStyle;
  end;

/// <summary>
///   Opens the ancestors so that the control is visible on screen — activates inactive pages and scrolls scroll
///   boxes to where the box is visible.
/// </summary>
/// <remarks>
///   Call before giving focus. <c>CanFocus</c> is False if an ancestor page is hidden, so without this a box on an
///   inactive tab does not receive focus and only the balloon appears at those coordinates.
/// </remarks>
/// <param name="AControl">Control to reveal.</param>
procedure EnsureControlVisible(AControl: TControl);

/// <summary>
///   Walks the input controls under <paramref name="ARoot"/> in tab order, evaluates <c>IValidatable</c> rules,
///   puts the failures in front of <paramref name="AValidator"/>, then does <c>Execute</c>.
/// </summary>
/// <remarks>
///   The validation of a save button becomes one line — rules are declared on the controls (<c>Required</c>,
///   <c>MinLength</c>, <c>Pattern</c>, <c>OnValidate</c>). The whole form is <c>TCustomForm.ValidateInputs</c>; to
///   look at just one page or panel, give that control as <paramref name="ARoot"/>.
///   <para>Hidden (<c>Visible = False</c>) and disabled controls are skipped. Controls inside an inactive tab are
///   checked — on failure that tab is opened and shown.</para>
///   <para>Rules the app added to <paramref name="AValidator"/> beforehand with <c>Add</c> are evaluated after the
///   declared rules.</para>
/// </remarks>
/// <param name="ARoot">Container to start walking.</param>
/// <param name="AValidator">Validator to put the failures in and show them.</param>
/// <returns>True if all pass.</returns>
function ValidateInputsIn(ARoot: TWinControl; AValidator: TValidator): Boolean;

/// <summary>
///   Only judges the <c>IValidatable</c> controls under <paramref name="ARoot"/> in tab order and returns the list
///   of failures. Does nothing on screen.
/// </summary>
/// <remarks>
///   This separates "collecting" from "showing". An app that wants to show the list in an information bar instead
///   of a balloon, or to enable the save button only when there are no failures, uses this.
///   <see cref="ValidateInputsIn"/> collects with it too.
/// </remarks>
/// <param name="ARoot">Container to start walking.</param>
/// <returns>List of failures in tab order. An empty array if none.</returns>
function CollectInputFailures(ARoot: TWinControl): TArray<TValidationFailure>;

/// <summary>The first box under <paramref name="ARoot"/> still holding input that could not be read (1234.5 in an
/// integer box). nil if none.</summary>
/// <remarks>
///   The value of such a box is not what is visible on screen but what was right before. Unlike the required and
///   rule checks, it is always wrong.
///   <para>Hidden, disabled and read-only boxes cannot be fixed, so they are skipped, while boxes on other tabs are
///   looked at. Each MDI child form is separate.</para>
/// </remarks>
/// <param name="ARoot">Container to start walking.</param>
/// <param name="AReason">Reason to show the user (including the item name).</param>
/// <returns>First box to fix.</returns>
function FindUnreadInput(ARoot: TWinControl; out AReason: string): TWinControl;

/// <summary>If input that could not be read remains, reveals that box and shows focus and the reason.</summary>
/// <param name="ARoot">Container to start walking.</param>
/// <returns>True if nothing remains.</returns>
function CheckInputsRead(ARoot: TWinControl): Boolean;

/// <summary>
///   Commits the box being typed in and checks that there is no unread input under <paramref name="ARoot"/> — the
///   one line before saving. For the whole form, <c>TCustomForm.FinishInputs</c>.
/// </summary>
/// <param name="ARoot">Panel, frame or form.</param>
/// <returns>True if it is fine to save. If False, focus and the reason are at that box.</returns>
function FinishInputsIn(ARoot: TWinControl): Boolean;

/// <summary>Whether it is a result that accepts the input — OK, Yes, All, Yes to All, Continue.</summary>
/// <param name="AResult"><c>ModalResult</c>.</param>
/// <returns>True if it is an accepting result.</returns>
function AcceptsInput(AResult: Integer): Boolean;
/// <summary>Whether it is a result that discards the input — Cancel, Close, No, No to All, Abort, Ignore. Such
/// buttons are never blocked by anything.</summary>
/// <param name="AResult"><c>ModalResult</c>.</param>
/// <returns>True if it is a discarding result.</returns>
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
