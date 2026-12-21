/// <summary>
///   코드로 컨트롤을 짓는 이어 쓰기 API — <see cref="TUI"/> 로 시작해 <see cref="TFluent{T}"/> 로 잇는다.
/// </summary>
/// <remarks>
///   <code>
///   FBtnOk := TUI.Add&lt;TButton&gt;(LFooter, 'btnOk')
///     .Text(SRes(@SOk))
///     .Bounds(0, 0, 96, 28)
///     .OnClick(procedure(Sender: TObject) begin ModalResult := mrOk; end);
///   </code>
///   <para>모든 <c>TControl</c> 에 있는 멤버만 둔다. 타입에만 있는 프로퍼티는 <c>Apply</c> 안에서 원래 이름으로 쓴다 —
///   여기서 이름을 다시 지으면 프로퍼티가 늘 때마다 두 곳을 고쳐야 한다.</para>
///   <para>주의: 제네릭 메서드는 implementation 의 지역 심볼을 쓰지 못한다(E2506). 그래서 실제 일은
///   <see cref="TFluentCore"/> 가 하고 제네릭 쪽은 넘기기만 한다.</para>
/// </remarks>
unit Vcl.Fluent;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Vcl.WinControls,
  Vcl.ControlEvents;
{$ENDREGION}

type
  /// <summary>
  ///   컨트롤 하나를 이어 쓰며 설정한다. 레코드라 해제할 것이 없다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>var X := TUI.Add&lt;TButton&gt;(…)…</c> 는 컨트롤이 아니라 <b>이 레코드</b>를 받는다 —
  ///   타입을 적거나(<c>var X: TButton := …</c>) 필드에 대입하거나 <c>.Control</c> 로 끝낸다.
  ///   타입이 정해진 자리에는 <c>Implicit</c> 가 컨트롤로 바꿔 준다.
  /// </remarks>
  TFluent<T: TControl> = record
  private
    FControl: T;
  public
    /// <summary>컨트롤 이름(UIA AutomationId). 같은 주인 아래 겹치면 예외.</summary>
    function Name(const AValue: string): TFluent<T>;
    /// <summary>표시 글자. SC 컨트롤은 제자리(<c>Caption</c>·<c>Text</c>)를 컨트롤이 정하고, VCL 컨트롤은 <c>Text</c>.</summary>
    /// <remarks>주의: 글자를 받지 않는 SC 컨트롤이면 예외다 — 조용히 비어 있지 않게.</remarks>
    function Text(const AValue: string): TFluent<T>;
    /// <summary>풍선 도움말. <c>ShowHint</c> 도 켠다.</summary>
    function Hint(const AValue: string): TFluent<T>;
    /// <summary>정렬 방식. 같은 정렬의 형제끼리는 <b>부른 순서대로</b> 가장자리에서 안쪽으로 쌓인다.</summary>
    /// <remarks>
    ///   주의: VCL 은 같은 정렬끼리 지금 위치로 순서를 정하는데, 갓 만든 컨트롤은 (0, 0) 에 있어 맨 앞으로 끼어든다.
    ///   그래서 정렬하기 전에 기존 형제 너머로 옮겨 둔다 — <c>alTop</c> 은 아래로, <c>alLeft</c> 는 오른쪽으로,
    ///   <c>alBottom</c> 은 위로, <c>alRight</c> 는 왼쪽으로.
    /// </remarks>
    function Align(AValue: TAlign): TFluent<T>;
    /// <summary>위치와 크기 — 96DPI 논리값을 이 컨트롤의 DPI 로 키운다.</summary>
    /// <remarks>주의: <c>Parent</c> 가 정해진 뒤에 부른다. 없으면 96DPI 로 계산된다.</remarks>
    function Bounds(AX, AY, AW, AH: Integer): TFluent<T>;
    /// <summary>크기만 — 96DPI 논리값. 위치는 그대로 둔다.</summary>
    function Size(AW, AH: Integer): TFluent<T>;
    /// <summary>바깥 여백 — 96DPI 논리값. <c>AlignWithMargins</c> 도 켠다.</summary>
    function Margins(ALeft, ATop, ARight, ABottom: Integer): TFluent<T>;
    /// <summary>켜짐.</summary>
    function Enabled(AValue: Boolean): TFluent<T>;
    /// <summary>보임.</summary>
    function Visible(AValue: Boolean): TFluent<T>;

    /// <summary>클릭 람다 — 어댑터의 주인은 이 컨트롤이라 컨트롤과 함께 풀린다.</summary>
    /// <remarks>주의: 슬롯을 차지한다. 두 번 걸면 나중 것만 남고 <c>.dfm</c> 처리기도 밀려난다.</remarks>
    function OnClick(const AProc: TNotifyProc): TFluent<T>; overload;
    /// <summary>클릭 처리기(메서드).</summary>
    function OnClick(const AEvent: TNotifyEvent): TFluent<T>; overload;
    /// <summary>더블클릭 람다. <see cref="OnClick"/> 과 같은 규칙.</summary>
    function OnDblClick(const AProc: TNotifyProc): TFluent<T>; overload;
    /// <summary>더블클릭 처리기(메서드).</summary>
    function OnDblClick(const AEvent: TNotifyEvent): TFluent<T>; overload;

    /// <summary>나머지 전부 — 타입이 살아 있는 컨트롤을 람다에 넘긴다.</summary>
    function Apply(const AProc: TProc<T>): TFluent<T>;

    /// <summary>자식을 지어 <b>자식</b>을 돌려준다.</summary>
    /// <remarks>주의: 이 컨트롤이 <c>TWinControl</c> 이 아니면 <c>EInvalidCast</c>.</remarks>
    function Add<C: TControl>(const AName: string = ''): TFluent<C>; overload;
    /// <summary>자식을 지어 설정 람다에 넘기고 <b>이 컨트롤</b>을 돌려준다 — 형제를 이어 단다.</summary>
    /// <remarks>
    ///   람다는 컨트롤 자체를 받는다(레코드를 받는 콜백은 언어가 선언을 막는다 — E2086).
    ///   안에서 이어 쓰려면 <c>TUI.Wrap(C)</c>.
    /// </remarks>
    function Add<C: TControl>(const AConfigure: TProc<C>): TFluent<T>; overload;
    /// <summary>이름을 주고 자식을 지어 설정한다. 위 판과 같다.</summary>
    function Add<C: TControl>(const AName: string; const AConfigure: TProc<C>): TFluent<T>; overload;

    /// <summary>타입이 정해진 자리에서 컨트롤로 바뀐다.</summary>
    class operator Implicit(const AValue: TFluent<T>): T;
    /// <summary>감싼 컨트롤.</summary>
    property Control: T read FControl;
  end;

  /// <summary>이어 쓰기의 진입점.</summary>
  TUI = record
    /// <summary>만들어 <c>AParent</c> 에 얹고 감싼다. 주인도 <c>AParent</c> 다(<c>AddControl</c> 과 같다).</summary>
    /// <param name="AParent">부모이자 주인.</param>
    /// <param name="AName">컨트롤 이름. 비우면 무명.</param>
    class function Add<T: TControl>(AParent: TWinControl; const AName: string = ''): TFluent<T>; static;
    /// <summary>이미 있는 컨트롤을 감싼다. 타입 인자는 추론된다.</summary>
    class function Wrap<T: TControl>(AControl: T): TFluent<T>; static;
  end;

  /// <summary>내부용 — <see cref="TFluent{T}"/> 가 부른다. 직접 쓰지 않는다.</summary>
  TFluentCore = record
    class function CreateChild(AClass: TControlClass; AParent: TWinControl; const AName: string): TControl; static;
    class function AsParent(AControl: TControl): TWinControl; static;
    class procedure SetText(AControl: TControl; const AValue: string); static;
    class procedure SetHint(AControl: TControl; const AValue: string); static;
    class procedure SetAlign(AControl: TControl; AValue: TAlign); static;
    class procedure SetBounds(AControl: TControl; AX, AY, AW, AH: Integer); static;
    class procedure SetSize(AControl: TControl; AW, AH: Integer); static;
    class procedure SetMargins(AControl: TControl; ALeft, ATop, ARight, ABottom: Integer); static;
    class procedure SetOnClick(AControl: TControl; const AEvent: TNotifyEvent); static;
    class procedure SetOnDblClick(AControl: TControl; const AEvent: TNotifyEvent); static;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.Rtti,
  Vcl.Controls;
{$ENDREGION}

type
  { TControl 의 protected Text·OnClick·OnDblClick 에 닿는다. }
  TFluentControlAccess = class(TControl);

{$REGION 'TFluentCore'}

{ 96DPI 논리값을 컨트롤의 DPI 로. }
function ScaleFor(AControl: TControl; AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, AControl.CurrentPPI, 96);
end;

class function TFluentCore.CreateChild(AClass: TControlClass; AParent: TWinControl;
  const AName: string): TControl;
begin
  Result := AClass.Create(AParent);
  try
    if AName <> '' then
    begin
      { 이름 충돌은 화면에 붙기 전에 드러나는 편이 낫다 — Parent 보다 먼저 건다. }
      Result.Name := AName;
    end;

    Result.Parent := AParent;
    { 주의: VCL 이 이름을 캡션에 베껴 넣는다 — 이름과 같은 캡션만 지운다. }
    SCApplyDisplayText(Result, '');
  except
    Result.Free;
    raise;
  end;
end;

class function TFluentCore.AsParent(AControl: TControl): TWinControl;
begin
  Result := AControl as TWinControl;
end;

class procedure TFluentCore.SetText(AControl: TControl; const AValue: string);
begin
  if (AControl is TCustomControl) or (AControl is TGraphicControl) then
  begin
    SCApplyDisplayText(AControl, AValue);
    Exit;
  end;

  TFluentControlAccess(AControl).Text := AValue;
end;

class procedure TFluentCore.SetHint(AControl: TControl; const AValue: string);
begin
  AControl.Hint := AValue;
  AControl.ShowHint := AValue <> '';
end;

class procedure TFluentCore.SetAlign(AControl: TControl; AValue: TAlign);
begin
  var LParent := AControl.Parent;
  if Assigned(LParent) and (AControl.Align <> AValue) then
  begin
    { 같은 정렬의 형제 너머로 — 부모의 크기 밖이면 어느 형제보다도 뒤(안쪽)다. }
    case AValue of
      alTop:
        AControl.Top := LParent.ClientHeight + AControl.Height;
      alBottom:
        AControl.Top := -AControl.Height - LParent.ClientHeight;
      alLeft:
        AControl.Left := LParent.ClientWidth + AControl.Width;
      alRight:
        AControl.Left := -AControl.Width - LParent.ClientWidth;
    end;
  end;

  AControl.Align := AValue;
end;

class procedure TFluentCore.SetBounds(AControl: TControl; AX, AY, AW, AH: Integer);
begin
  AControl.SetBounds(ScaleFor(AControl, AX), ScaleFor(AControl, AY), ScaleFor(AControl, AW),
    ScaleFor(AControl, AH));
end;

class procedure TFluentCore.SetSize(AControl: TControl; AW, AH: Integer);
begin
  AControl.SetBounds(AControl.Left, AControl.Top, ScaleFor(AControl, AW), ScaleFor(AControl, AH));
end;

class procedure TFluentCore.SetMargins(AControl: TControl; ALeft, ATop, ARight, ABottom: Integer);
begin
  AControl.Margins.SetBounds(ScaleFor(AControl, ALeft), ScaleFor(AControl, ATop), ScaleFor(AControl, ARight),
    ScaleFor(AControl, ABottom));
  AControl.AlignWithMargins := True;
end;

{ 가장 아래 클래스가 선언한 그 이름의 TNotifyEvent 프로퍼티에 건다. 찾았으면 True.
  주의: SC 컨트롤 여럿(TButton·TLabel·체크 컨트롤 …)이 OnClick·OnDblClick 을 <자기 필드>로 다시 선언한다 —
    TControl 의 필드에 걸면 컴파일도 되고 예외도 없는데 눌러도 아무 일이 없다. }
function SetDeclaredEvent(AControl: TControl; const AName: string; const AEvent: TNotifyEvent): Boolean;
begin
  var LContext := TRttiContext.Create;
  var LProp := LContext.GetType(AControl.ClassType).GetProperty(AName);
  Result := Assigned(LProp) and LProp.IsWritable and (LProp.PropertyType.Handle = TypeInfo(TNotifyEvent));
  if Result then
  begin
    LProp.SetValue(AControl, TValue.From<TNotifyEvent>(AEvent));
  end;
end;

class procedure TFluentCore.SetOnClick(AControl: TControl; const AEvent: TNotifyEvent);
begin
  if not SetDeclaredEvent(AControl, 'OnClick', AEvent) then
  begin
    TFluentControlAccess(AControl).OnClick := AEvent;
  end;
end;

class procedure TFluentCore.SetOnDblClick(AControl: TControl; const AEvent: TNotifyEvent);
begin
  if not SetDeclaredEvent(AControl, 'OnDblClick', AEvent) then
  begin
    TFluentControlAccess(AControl).OnDblClick := AEvent;
  end;
end;

{$ENDREGION}

{$REGION 'TFluent<T>'}

function TFluent<T>.Name(const AValue: string): TFluent<T>;
begin
  FControl.Name := AValue;
  Result := Self;
end;

function TFluent<T>.Text(const AValue: string): TFluent<T>;
begin
  TFluentCore.SetText(FControl, AValue);
  Result := Self;
end;

function TFluent<T>.Hint(const AValue: string): TFluent<T>;
begin
  TFluentCore.SetHint(FControl, AValue);
  Result := Self;
end;

function TFluent<T>.Align(AValue: TAlign): TFluent<T>;
begin
  TFluentCore.SetAlign(FControl, AValue);
  Result := Self;
end;

function TFluent<T>.Bounds(AX, AY, AW, AH: Integer): TFluent<T>;
begin
  TFluentCore.SetBounds(FControl, AX, AY, AW, AH);
  Result := Self;
end;

function TFluent<T>.Size(AW, AH: Integer): TFluent<T>;
begin
  TFluentCore.SetSize(FControl, AW, AH);
  Result := Self;
end;

function TFluent<T>.Margins(ALeft, ATop, ARight, ABottom: Integer): TFluent<T>;
begin
  TFluentCore.SetMargins(FControl, ALeft, ATop, ARight, ABottom);
  Result := Self;
end;

function TFluent<T>.Enabled(AValue: Boolean): TFluent<T>;
begin
  FControl.Enabled := AValue;
  Result := Self;
end;

function TFluent<T>.Visible(AValue: Boolean): TFluent<T>;
begin
  FControl.Visible := AValue;
  Result := Self;
end;

function TFluent<T>.OnClick(const AProc: TNotifyProc): TFluent<T>;
begin
  TFluentCore.SetOnClick(FControl, SCEvent(FControl, AProc));
  Result := Self;
end;

function TFluent<T>.OnClick(const AEvent: TNotifyEvent): TFluent<T>;
begin
  TFluentCore.SetOnClick(FControl, AEvent);
  Result := Self;
end;

function TFluent<T>.OnDblClick(const AProc: TNotifyProc): TFluent<T>;
begin
  TFluentCore.SetOnDblClick(FControl, SCEvent(FControl, AProc));
  Result := Self;
end;

function TFluent<T>.OnDblClick(const AEvent: TNotifyEvent): TFluent<T>;
begin
  TFluentCore.SetOnDblClick(FControl, AEvent);
  Result := Self;
end;

function TFluent<T>.Apply(const AProc: TProc<T>): TFluent<T>;
begin
  AProc(FControl);
  Result := Self;
end;

function TFluent<T>.Add<C>(const AName: string): TFluent<C>;
begin
  { what TUI.Add<C> does, written out: called from here, a generic method of a generic record, the compiler read its
    TWinControl argument as TControl (docs\compiler-backlog.md) }
  Result.FControl := C(TFluentCore.CreateChild(TControlClass(C), TFluentCore.AsParent(FControl), AName));
end;

function TFluent<T>.Add<C>(const AConfigure: TProc<C>): TFluent<T>;
begin
  Result := Add<C>('', AConfigure);
end;

function TFluent<T>.Add<C>(const AName: string; const AConfigure: TProc<C>): TFluent<T>;
begin
  var LChild: C := C(TFluentCore.CreateChild(TControlClass(C), TFluentCore.AsParent(FControl), AName));
  if Assigned(AConfigure) then
  begin
    AConfigure(LChild);
  end;

  Result := Self;
end;

class operator TFluent<T>.Implicit(const AValue: TFluent<T>): T;
begin
  Result := AValue.FControl;
end;

{$ENDREGION}

{$REGION 'TUI'}

class function TUI.Add<T>(AParent: TWinControl; const AName: string): TFluent<T>;
begin
  Result.FControl := T(TFluentCore.CreateChild(TControlClass(T), AParent, AName));
end;

class function TUI.Wrap<T>(AControl: T): TFluent<T>;
begin
  Result.FControl := AControl;
end;

{$ENDREGION}

end.
