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
///   <para>모든 <c>TControl</c> 에 있는 멤버만 둔다. 타입에만 있는 프로퍼티는 <c>Apply</c> 안에서 원래 이름으로 쓰거나
///   <c>Prop('Kind', 'bkOk')</c> 처럼 이름으로 쓴다. <c>Apply</c> 는 틀린 이름을 컴파일러가 잡고, 이름으로 쓰면 실행할 때 예외가 난다.</para>
///   <para>화면에 보이지 않는 컴포넌트(타이머·데이터셋 …)는 <see cref="TUI.New"/> 로 시작한다. 이미 있는 컴포넌트는
///   <see cref="TComponentAccess"/> 의 <c>SetProperty</c>·<c>GetProperty</c>·<c>SetEvent</c> 를 바로 쓴다.</para>
///   <para>이벤트에 람다를 그대로 대입하는 것(<c>Button1.OnClick := procedure(Sender: TObject) begin … end;</c>)은 람다가
///   <c>Self</c> 밖의 것을 붙잡지 않을 때 된다. 지역 변수를 붙잡는 람다는 여기의 <c>On…</c>·<c>SetEvent</c> 나
///   <c>MapEvent</c> 로 건다 — 컴포넌트가 람다를 쥐고 있다가 함께 푼다.</para>
///   <para>주의: 제네릭 메서드는 implementation 의 지역 심볼을 쓰지 못한다(E2506). 그래서 실제 일은
///   <see cref="TFluentCore"/> 가 하고 제네릭 쪽은 넘기기만 한다.</para>
/// </remarks>
unit Vcl.Fluent;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Rtti,
  System.Json,
  Vcl.WinControls,
  Vcl.ControlEvents,
  Vcl.Forms;
{$ENDREGION}

type
  /// <summary>어떤 이벤트든 받는 람다. 인자는 순서대로 들어온다(첫째가 <c>Sender</c>).</summary>
  /// <remarks><c>var</c> 인자는 <c>AArgs[I]</c> 에 새 값을 넣으면 이벤트를 부른 쪽에 돌아간다.</remarks>
  TEventArgsProc = reference to procedure(const AArgs: TArray<TValue>);

  /// <summary>모든 컴포넌트의 프로퍼티와 이벤트를 이름으로 다룬다. 이 유닛을 uses 에 넣으면 쓸 수 있다.</summary>
  /// <remarks>
  ///   이름은 점으로 이어 안쪽까지 간다(<c>Font.Size</c>). 대소문자는 가리지 않는다. 없는 이름, 맞지 않는 값, 읽기 전용은
  ///   <c>EPropertyError</c> — 조용히 지나가지 않는다.
  ///   <para>이름은 실행할 때 확인된다. 이름을 미리 아는 자리에서는 <c>Button1.Caption := …</c> 가 낫다.</para>
  /// </remarks>
  TComponentAccess = class helper for TComponent
  public
    /// <summary>프로퍼티에 값을 넣는다.</summary>
    /// <param name="AName">프로퍼티 이름. <c>Font.Size</c> 처럼 이을 수 있다.</param>
    /// <param name="AValue">
    ///   값. 열거형은 이름(<c>'alTop'</c>), 집합은 <c>'[akLeft,akTop]'</c>, 색은 <c>'clRed'</c> 같은 글로도 된다. 목록(<c>TStrings</c>)에
    ///   글을 주면 줄마다 한 항목이다. 정수를 글로, 글을 정수로 바꾸지는 않는다.
    /// </param>
    /// <returns>자기 자신 — 이어서 부른다.</returns>
    /// <exception cref="EPropertyError">이름이 없거나, 값이 맞지 않거나, 읽기 전용일 때.</exception>
    /// <example>
    ///   <code>
    ///   Edit1.SetProperty('Text', '서울').SetProperty('Font.Size', 11).SetProperty('Align', 'alTop');
    ///   </code>
    /// </example>
    function SetProperty(const AName: string; const AValue: TValue): TComponent; overload;
    /// <summary>타입을 적어 넣는다: <c>SetProperty&lt;TAlign&gt;('Align', alTop)</c>.</summary>
    function SetProperty<V>(const AName: string; const AValue: V): TComponent; overload;
    /// <summary>이름과 값을 번갈아 적어 한꺼번에 넣는다: <c>SetProperties(['Caption', '확인', 'Width', 96])</c>.</summary>
    function SetProperties(const APairs: array of const): TComponent; overload;
    /// <summary>JSON 객체로 한꺼번에 넣는다. 하나라도 틀리면 아무것도 바꾸지 않는다.</summary>
    /// <param name="AJson">
    ///   이름과 값의 JSON 객체. 안쪽 객체는 객체로 적거나 이름을 점으로 잇는다. 집합과 목록은 배열, 컬렉션(<c>Columns</c>)은
    ///   객체의 배열 — 있던 항목을 지우고 새로 채운다.
    /// </param>
    /// <returns>자기 자신 — 이어서 부른다.</returns>
    /// <exception cref="EPropertyError">이름이 없거나, 값이 맞지 않거나, 읽기 전용일 때.</exception>
    /// <exception cref="EArgumentException">JSON 객체가 아닐 때.</exception>
    /// <remarks>주의: 컬렉션 항목의 안쪽은 넣으면서 확인한다. 거기서 틀리면 앞의 것은 이미 바뀌어 있다. 이벤트는 넣을 수 없다.</remarks>
    /// <example>
    ///   <code>
    ///   Edit1.SetProperties('{"Text": "서울", "Align": "alTop", "Font": {"Size": 12, "Style": ["fsBold"]}}');
    ///   </code>
    /// </example>
    function SetProperties(const AJson: string): TComponent; overload;
    /// <summary>읽어 둔 JSON 객체로 한꺼번에 넣는다. 객체는 부른 쪽이 해제한다.</summary>
    function SetProperties(AJson: TJsonObject): TComponent; overload;
    /// <summary>프로퍼티의 값.</summary>
    /// <exception cref="EPropertyError">그런 이름이 없을 때.</exception>
    function GetProperty(const AName: string): TValue; overload;
    /// <summary>타입을 적어 읽는다: <c>GetProperty&lt;Integer&gt;('Width')</c>.</summary>
    /// <exception cref="EPropertyError">그런 이름이 없거나 타입이 맞지 않을 때.</exception>
    function GetProperty<V>(const AName: string): V; overload;
    /// <summary>published 프로퍼티를 모두 JSON 으로 읽는다. 결과를 <c>SetProperties</c> 에 주면 같은 상태가 된다.</summary>
    /// <returns>
    ///   이름과 값의 JSON 객체. 글꼴 같은 안쪽 객체는 객체로, 집합과 목록은 배열로, 컬렉션은 객체의 배열로. <c>Name</c>, 이벤트,
    ///   다른 컴포넌트를 가리키는 것, 읽기 전용, 레코드는 빠진다. 부모나 스타일에서 물려받은 값(<c>ParentShowHint</c> 가 켜진
    ///   컨트롤의 <c>ShowHint</c>)도 폼 파일처럼 빠진다 — 이름을 적으면 읽힌다.
    /// </returns>
    /// <example>
    ///   <code>
    ///   Button2.SetProperties(Button1.GetProperties);
    ///   </code>
    /// </example>
    function GetProperties: string; overload;
    /// <summary>적은 것만 읽는다: <c>GetProperties(['Text', 'Font.Size'])</c>. 읽기 전용도 된다.</summary>
    /// <exception cref="EPropertyError">그런 이름이 없거나 JSON 으로 적을 수 없는 값(이벤트, 컴포넌트)일 때.</exception>
    function GetProperties(const ANames: array of string): string; overload;
    /// <summary>published 프로퍼티를 모두 <c>AInto</c> 에 더한다. 객체는 부른 쪽의 것이다.</summary>
    function GetProperties(AInto: TJsonObject): TComponent; overload;
    /// <summary>그런 이름의 프로퍼티가 있는지.</summary>
    function HasProperty(const AName: string): Boolean;
    /// <summary>이름으로 이벤트에 람다를 건다. 지역 변수를 붙잡아도 되고, 람다는 이 컴포넌트와 함께 풀린다.</summary>
    /// <param name="AName">이벤트 이름(<c>'OnClick'</c>).</param>
    /// <param name="AProc">부를 람다. 인자가 이벤트와 같아야 한다. <see cref="TEventArgsProc"/> 는 모든 이벤트에 맞는다.</param>
    /// <returns>자기 자신 — 이어서 부른다.</returns>
    /// <exception cref="EPropertyError">그런 이벤트가 없거나 람다의 인자가 다를 때.</exception>
    /// <remarks>주의: 걸려 있던 처리기를 바꾼다. 계속 바꿔 걸 자리에는 쓰지 않는다(건 람다는 컴포넌트가 풀릴 때까지 남는다).</remarks>
    function SetEvent(const AName: string; const AProc: TNotifyProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TKeyEventProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TKeyPressProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TMouseProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TMouseMoveProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TIndexProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TD2DPaintProc): TComponent; overload;
    function SetEvent(const AName: string; const AProc: TEventArgsProc): TComponent; overload;
    /// <summary>이벤트를 비운다.</summary>
    function ClearEvent(const AName: string): TComponent;
  end;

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

    /// <summary>키를 누를 때.</summary>
    function OnKeyDown(const AProc: TKeyEventProc): TFluent<T>;
    /// <summary>키를 뗄 때.</summary>
    function OnKeyUp(const AProc: TKeyEventProc): TFluent<T>;
    /// <summary>글자가 들어올 때.</summary>
    function OnKeyPress(const AProc: TKeyPressProc): TFluent<T>;
    /// <summary>마우스 버튼을 누를 때.</summary>
    function OnMouseDown(const AProc: TMouseProc): TFluent<T>;
    /// <summary>마우스 버튼을 뗄 때.</summary>
    function OnMouseUp(const AProc: TMouseProc): TFluent<T>;
    /// <summary>마우스가 움직일 때.</summary>
    function OnMouseMove(const AProc: TMouseMoveProc): TFluent<T>;
    /// <summary>포커스를 받을 때.</summary>
    function OnEnter(const AProc: TNotifyProc): TFluent<T>;
    /// <summary>포커스를 잃을 때.</summary>
    function OnExit(const AProc: TNotifyProc): TFluent<T>;
    /// <summary>값이 바뀔 때. <c>OnChange</c> 가 없는 컨트롤이면 예외.</summary>
    function OnChange(const AProc: TNotifyProc): TFluent<T>;

    /// <summary>프로퍼티에 이름으로 값을 넣는다. <see cref="TComponentAccess.SetProperty"/> 참조.</summary>
    function Prop(const AName: string; const AValue: TValue): TFluent<T>; overload;
    /// <summary>타입을 적어 넣는다 — 열거형·집합·레코드 값: <c>Prop&lt;TAlign&gt;('Align', alTop)</c>.</summary>
    function Prop<V>(const AName: string; const AValue: V): TFluent<T>; overload;
    /// <summary>이름과 값을 번갈아 적어 한꺼번에: <c>Props(['Caption', '확인', 'Width', 96])</c>.</summary>
    function Props(const APairs: array of const): TFluent<T>; overload;
    /// <summary>JSON 객체로 한꺼번에: <c>Props('{"Width": 96}')</c>. <see cref="TComponentAccess.SetProperties"/> 참조.</summary>
    function Props(const AJson: string): TFluent<T>; overload;
    /// <summary>이름으로 이벤트에 람다를 건다. <see cref="TComponentAccess.SetEvent"/> 참조.</summary>
    function &On(const AName: string; const AProc: TNotifyProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TKeyEventProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TKeyPressProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TMouseProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TMouseMoveProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TIndexProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TD2DPaintProc): TFluent<T>; overload;
    function &On(const AName: string; const AProc: TEventArgsProc): TFluent<T>; overload;
    /// <summary>변수에 담아 두고 계속 잇는다.</summary>
    function Keep(out AVariable: T): TFluent<T>;

    /// <summary>나머지 전부 — 타입이 살아 있는 컨트롤을 람다에 넘긴다.</summary>
    function Apply(const AProc: TProc<T>): TFluent<T>;

    /// <summary>자식을 지어 <b>자식</b>을 돌려준다.</summary>
    /// <remarks>주의: 이 컨트롤이 <c>TWinControl</c> 이 아니면 <c>EInvalidCast</c>.</remarks>
    function Add<C: TControl>(const AName: string = ''): TFluent<C>; overload;
    /// <summary>자식을 지어 설정 람다에 넘기고 <b>이 컨트롤</b>을 돌려준다 — 형제를 이어 단다.</summary>
    /// <remarks>
    ///   람다는 컨트롤 자체를 받는다(레코드를 받는 콜백은 언어가 선언을 막는다 — E2086).
    ///   안에서 이어 쓰려면 <c>TUI.Wrap&lt;TButton&gt;(C)</c>.
    /// </remarks>
    function Add<C: TControl>(const AConfigure: TProc<C>): TFluent<T>; overload;
    /// <summary>이름을 주고 자식을 지어 설정한다. 위 판과 같다.</summary>
    function Add<C: TControl>(const AName: string; const AConfigure: TProc<C>): TFluent<T>; overload;

    /// <summary>타입이 정해진 자리에서 컨트롤로 바뀐다.</summary>
    class operator Implicit(const AValue: TFluent<T>): T;
    /// <summary>감싼 컨트롤.</summary>
    property Control: T read FControl;
  end;

  /// <summary>화면에 보이지 않는 컴포넌트를 이어 쓰며 설정한다. <see cref="TUI.New"/> 로 시작한다.</summary>
  TFluentPart<T: TComponent> = record
  private
    FPart: T;
  public
    /// <summary>컴포넌트 이름.</summary>
    function Name(const AValue: string): TFluentPart<T>;
    /// <summary>프로퍼티에 이름으로 값을 넣는다. <see cref="TComponentAccess.SetProperty"/> 참조.</summary>
    function Prop(const AName: string; const AValue: TValue): TFluentPart<T>; overload;
    /// <summary>타입을 적어 넣는다 — 열거형·집합·레코드 값: <c>Prop&lt;TAlign&gt;('Align', alTop)</c>.</summary>
    function Prop<V>(const AName: string; const AValue: V): TFluentPart<T>; overload;
    /// <summary>이름과 값을 번갈아 적어 한꺼번에: <c>Props(['Caption', '확인', 'Width', 96])</c>.</summary>
    function Props(const APairs: array of const): TFluentPart<T>; overload;
    /// <summary>JSON 객체로 한꺼번에: <c>Props('{"Width": 96}')</c>. <see cref="TComponentAccess.SetProperties"/> 참조.</summary>
    function Props(const AJson: string): TFluentPart<T>; overload;
    /// <summary>이름으로 이벤트에 람다를 건다. <see cref="TComponentAccess.SetEvent"/> 참조.</summary>
    function &On(const AName: string; const AProc: TNotifyProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TKeyEventProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TKeyPressProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TMouseProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TMouseMoveProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TIndexProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TD2DPaintProc): TFluentPart<T>; overload;
    function &On(const AName: string; const AProc: TEventArgsProc): TFluentPart<T>; overload;
    /// <summary>변수에 담아 두고 계속 잇는다.</summary>
    function Keep(out AVariable: T): TFluentPart<T>;
    /// <summary>타입이 살아 있는 컴포넌트를 람다에 넘긴다.</summary>
    function Apply(const AProc: TProc<T>): TFluentPart<T>;
    /// <summary>타입이 정해진 자리에서 컴포넌트로 바뀐다.</summary>
    class operator Implicit(const AValue: TFluentPart<T>): T;
    /// <summary>감싼 컴포넌트.</summary>
    property Part: T read FPart;
  end;

  /// <summary>이어 쓰기의 진입점.</summary>
  TUI = record
    /// <summary>만들어 <c>AParent</c> 에 얹고 감싼다. 주인도 <c>AParent</c> 다(<c>AddControl</c> 과 같다).</summary>
    /// <param name="AParent">부모이자 주인.</param>
    /// <param name="AName">컨트롤 이름. 비우면 무명.</param>
    class function Add<T: TControl>(AParent: TWinControl; const AName: string = ''): TFluent<T>; static;
    /// <summary>화면에 보이지 않는 컴포넌트를 만들어 감싼다: <c>TUI.New&lt;TTimer&gt;(Self).Prop('Interval', 500)</c>.</summary>
    /// <param name="AOwner">주인.</param>
    /// <param name="AName">컴포넌트 이름. 비우면 무명.</param>
    class function New<T: TComponent>(AOwner: TComponent; const AName: string = ''): TFluentPart<T>; static;
    /// <summary>폼 파일 없이 폼을 만든다. 보이게 하는 것은 <c>Show</c>·<c>ShowModal</c>.</summary>
    /// <param name="ACaption">제목.</param>
    /// <param name="AWidth">안쪽 너비 — 96DPI 논리값.</param>
    /// <param name="AHeight">안쪽 높이 — 96DPI 논리값.</param>
    /// <param name="AOwner">주인. nil 이면 부른 쪽이 해제한다.</param>
    class function Form(const ACaption: string; AWidth, AHeight: Integer; AOwner: TComponent = nil): TFluent<TForm>; static;
    /// <summary>폼 파일 없이 앱의 주 폼을 만든다. 처음 만든 폼이 주 폼이 된다. 이어서 <c>Application.Run</c>.</summary>
    class function MainForm(const ACaption: string; AWidth, AHeight: Integer): TFluent<TForm>; static;
    /// <summary>이미 있는 컨트롤을 감싼다: <c>TUI.Wrap&lt;TButton&gt;(Button1)</c>.</summary>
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
    class procedure SetFormSize(AForm: TForm; const ACaption: string; AWidth, AHeight: Integer); static;
    class procedure WrongType(AComponent: TComponent; const AName: string); static;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.TypInfo,
  System.Lang,
  Vcl.Graphics,
  Vcl.Controls;
{$ENDREGION}

type
  { TControl 의 protected Text·OnClick·OnDblClick 에 닿는다. }
  TFluentControlAccess = class(TControl);

{ 96DPI 논리값을 컨트롤의 DPI 로. }
function ScaleFor(AControl: TControl; AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, AControl.CurrentPPI, 96);
end;

{$REGION 'properties and events by name'}

type
  { a lambda behind any event: a piece of code made for the event's signature }
  TArgsAdapter = class(TComponent)
  public
    Proc: TEventArgsProc;
    Code: TMethodImplementation;
    Running: Integer;
    destructor Destroy; override;
    procedure Call(const AArgs: TArray<TValue>);
  end;

var
  { of adapters freed while their code was on the stack }
  LateCode: TArray<TMethodImplementation>;

destructor TArgsAdapter.Destroy;
begin
  if Running > 0 then
    LateCode := LateCode + [Code]
  else
    Code.Free;
  inherited;
end;

procedure TArgsAdapter.Call(const AArgs: TArray<TValue>);
begin
  var LProc := Proc;
  LProc(AArgs);
end;

procedure Refuse(const AText, AName: string);
begin
  raise EPropertyError.CreateFmt(AText, [AName]);
end;

{ the object that has the last name of the path, and that property; nil when there is none and AMust is off }
function FindProperty(AObject: TObject; const APath: string; AMust: Boolean; out AHolder: TObject): TRttiProperty;
begin
  Result := nil;
  AHolder := AObject;
  var LContext := TRttiContext.Create;
  var LNames := APath.Split(['.']);
  for var I := 0 to High(LNames) do
  begin
    Result := LContext.GetType(AHolder.ClassType).GetProperty(LNames[I]);
    if Result = nil then
    begin
      if AMust then
        Refuse(SLangDef('fluent.noproperty', '없는 프로퍼티입니다: %s'), AHolder.ClassName + '.' + LNames[I]);
      Exit;
    end;
    if I < High(LNames) then
    begin
      var LNext: TObject := nil;
      if Result.IsReadable and (Result.PropertyType.TypeKind = tkClass) then
        LNext := Result.GetValue(AHolder).AsObject;
      if LNext = nil then
      begin
        if AMust then
          Refuse(SLangDef('fluent.noobject', '안에 객체가 없는 프로퍼티입니다: %s'), AHolder.ClassName + '.' + LNames[I]);
        Exit(nil);
      end;
      AHolder := LNext;
    end;
  end;
end;

{ AValue as AType takes it; False when it does not fit }
function Fitting(const AValue: TValue; AType: PTypeInfo; out AFit: TValue): Boolean;
begin
  if AValue.TypeInfo = AType then
  begin
    AFit := AValue;
    Exit(True);
  end;
  if AValue.Kind in [tkUString, tkLString, tkAString, tkSString, tkWString] then
  begin
    var LText := AValue.AsString;
    case AType^.Kind of
      tkEnumeration, tkBool:
        begin
          var LOrdinal := GetEnumValue(AType, LText);
          Result := LOrdinal >= 0;
          if Result then
            AFit := TValue.FromOrdinal(AType, LOrdinal);
          Exit;
        end;
      tkSet:
        try
          var LSet := StringToSet(AType, LText);
          TValue.Make(@LSet, AType, AFit);
          Exit(True);
        except
          on EPropertyError do
            Exit(False);
        end;
      tkInteger:
        begin
          var LColor: TColor;
          Result := (AType = TypeInfo(TColor)) and TryStringToColor(LText, LColor);
          if Result then
            AFit := TValue.FromOrdinal(AType, LColor)
          else
          begin
            { crHandPoint and the like }
            var LFind := FindIdentToInt(AType);
            var LNumber: LongInt;
            Result := Assigned(LFind) and LFind(LText, LNumber);
            if Result then
              AFit := TValue.FromOrdinal(AType, LNumber);
          end;
          Exit;
        end;
      tkInt64, tkQWord, tkFloat:
        Exit(False);
      tkChar, tkWChar:
        begin
          Result := Length(LText) = 1;
          if Result then
            AFit := TValue.FromOrdinal(AType, Ord(LText[1]));
          Exit;
        end;
    end;
  end;
  { a number that is no whole one, or too large, does not become an Integer }
  if (AType^.Kind = tkInteger) and (AValue.Kind in [tkInteger, tkInt64, tkQWord]) then
  begin
    var LData := GetTypeData(AType);
    var LWide := AValue.AsInt64;
    Result := if LData^.OrdType = otULong then (LWide >= 0) and (LWide <= High(Cardinal))
      else (LWide >= LData^.MinValue) and (LWide <= LData^.MaxValue);
    if Result then
      AFit := TValue.FromOrdinal(AType, LWide);
    Exit;
  end;
  Result := (AType^.Kind <> tkInteger) and (AType^.Kind <> tkEnumeration) and AValue.TryCast(AType, AFit);
end;

{ ACheckOnly: refuses what does not fit and changes nothing }
procedure PutProperty(AObject: TObject; const AName: string; const AValue: TValue; ACheckOnly: Boolean = False);
begin
  var LHolder: TObject;
  var LProp := FindProperty(AObject, AName, True, LHolder);
  if (LProp.PropertyType.TypeKind = tkClass) and (AValue.Kind in [tkUString, tkLString, tkAString, tkSString, tkWString]) then
  begin
    var LList := LProp.GetValue(LHolder).AsObject;
    if LList is TStrings then
    begin
      if ACheckOnly then
        Exit;
      TStrings(LList).Text := AValue.AsString;
      Exit;
    end;
    { a list of items that takes a list of texts (TListBox.Items) }
    if LList is TCollection then
    begin
      var LTexts := autofree TStringList.Create;
      LTexts.Text := AValue.AsString;
      if ACheckOnly then
        Exit;
      try
        TCollection(LList).Assign(LTexts);
        Exit;
      except
        on EConvertError do
          { it does not: refused below };
      end;
    end;
  end;
  if not LProp.IsWritable then
    Refuse(SLangDef('fluent.readonly', '읽기 전용 프로퍼티입니다: %s'), LHolder.ClassName + '.' + LProp.Name);
  var LFit: TValue;
  if not Fitting(AValue, LProp.PropertyType.Handle, LFit) then
    Refuse(SLangDef('fluent.wrongvalue', '값이 프로퍼티의 타입에 맞지 않습니다: %s'), LHolder.ClassName + '.' + LProp.Name + ' (' +
      LProp.PropertyType.Name + ') = ' + AValue.ToString);
  if not ACheckOnly then
    LProp.SetValue(LHolder, LFit);
end;

procedure PutJson(AObject: TObject; AJson: TJsonObject; ACheckOnly: Boolean); forward;

procedure NoJson;
begin
  raise EArgumentException.Create(SLangDef('fluent.nojson', 'JSON 객체여야 합니다'));
end;

{ a set (["akLeft", "akTop"]), a list of texts, the items of a collection }
procedure PutArray(AObject: TObject; const AName: string; AJson: TJsonArray; ACheckOnly: Boolean);
begin
  var LHolder: TObject;
  var LProp := FindProperty(AObject, AName, True, LHolder);
  var LAreTexts := True;
  var LAreObjects := AJson.Count > 0;
  for var I := 0 to AJson.Count - 1 do
  begin
    LAreTexts := LAreTexts and (AJson.Types[I] = jdtString);
    LAreObjects := LAreObjects and (AJson.Types[I] = jdtObject);
  end;
  var LList: TObject := nil;
  if LProp.IsReadable and (LProp.PropertyType.TypeKind = tkClass) then
    LList := LProp.GetValue(LHolder).AsObject;

  if (LList is TCollection) and (LAreObjects or (AJson.Count = 0)) then
  begin
    if ACheckOnly then
      Exit;
    var LItems := TCollection(LList);
    LItems.BeginUpdate;
    try
      LItems.Clear;
      for var I := 0 to AJson.Count - 1 do
        PutJson(LItems.Add, AJson.O[I], False);
    finally
      LItems.EndUpdate;
    end;
    Exit;
  end;

  if LAreTexts and ((LProp.PropertyType.TypeKind = tkSet) or (LList is TStrings) or (LList is TCollection)) then
  begin
    var LText := '';
    for var I := 0 to AJson.Count - 1 do
      if LProp.PropertyType.TypeKind = tkSet then
        LText := LText + (if I = 0 then '' else ',') + AJson.S[I]
      else
        LText := LText + AJson.S[I] + sLineBreak;
    if LProp.PropertyType.TypeKind = tkSet then
      LText := '[' + LText + ']';
    PutProperty(AObject, AName, LText, ACheckOnly);
    Exit;
  end;
  Refuse(SLangDef('fluent.wrongvalue', '값이 프로퍼티의 타입에 맞지 않습니다: %s'), LHolder.ClassName + '.' + LProp.Name + ' (' +
    LProp.PropertyType.Name + ') = ' + AJson.ToJSON(True));
end;

procedure PutJson(AObject: TObject; AJson: TJsonObject; ACheckOnly: Boolean);
begin
  for var I := 0 to AJson.Count - 1 do
  begin
    var LName := AJson.Names[I];
    var LItem := AJson.Items[I];
    case LItem^.Typ of
      jdtObject:
        begin
          var LHolder: TObject;
          var LProp := FindProperty(AObject, LName, True, LHolder);
          var LInner: TObject := nil;
          if LProp.IsReadable and (LProp.PropertyType.TypeKind = tkClass) then
            LInner := LProp.GetValue(LHolder).AsObject;
          if LInner = nil then
            Refuse(SLangDef('fluent.noobject', '안에 객체가 없는 프로퍼티입니다: %s'), LHolder.ClassName + '.' + LProp.Name);
          PutJson(LInner, LItem^.ObjectValue, ACheckOnly);
        end;
      jdtArray: PutArray(AObject, LName, LItem^.ArrayValue, ACheckOnly);
      jdtString: PutProperty(AObject, LName, LItem^.Value, ACheckOnly);
      jdtInt: PutProperty(AObject, LName, LItem^.IntValue, ACheckOnly);
      jdtLong: PutProperty(AObject, LName, LItem^.LongValue, ACheckOnly);
      jdtULong: PutProperty(AObject, LName, LItem^.ULongValue, ACheckOnly);
      jdtFloat: PutProperty(AObject, LName, LItem^.FloatValue, ACheckOnly);
      jdtBool: PutProperty(AObject, LName, LItem^.BoolValue, ACheckOnly);
    else
      Refuse(SLangDef('fluent.wrongvalue', '값이 프로퍼티의 타입에 맞지 않습니다: %s'), AObject.ClassName + '.' + LName + ' = null');
    end;
  end;
end;

function TakeProperty(AObject: TObject; const AName: string): TValue;
begin
  var LHolder: TObject;
  var LProp := FindProperty(AObject, AName, True, LHolder);
  if not LProp.IsReadable then
    Refuse(SLangDef('fluent.writeonly', '읽을 수 없는 프로퍼티입니다: %s'), LHolder.ClassName + '.' + LProp.Name);
  Result := LProp.GetValue(LHolder);
end;

procedure PutProperties(AObject: TObject; const APairs: array of const);
begin
  if Odd(Length(APairs)) then
    raise EArgumentException.Create(SLangDef('fluent.pairs', '이름과 값을 짝으로 적어야 합니다'));
  var I := 0;
  while I < High(APairs) do
  begin
    PutProperty(AObject, TValue.FromVarRec(APairs[I]).AsString, TValue.FromVarRec(APairs[I + 1]));
    Inc(I, 2);
  end;
end;

{ ---- to JSON: what PutJson takes back ---- }

procedure TakeJson(AObject: TObject; AInto: TJsonObject; const ASkip: string); forward;

{ False: JSON has no way to write it, or PutJson none to take it back }
function TakeInto(AHolder: TObject; AProp: TRttiProperty; const AKey: string; AInto: TJsonObject): Boolean;
begin
  Result := True;
  var LType := AProp.PropertyType.Handle;
  var LValue := AProp.GetValue(AHolder);
  case LType^.Kind of
    tkUString, tkLString, tkAString, tkSString, tkWString, tkChar, tkWChar:
      AInto.S[AKey] := LValue.ToString;
    tkBool:
      AInto.B[AKey] := LValue.AsOrdinal <> 0;
    tkEnumeration:
      if LType = TypeInfo(Boolean) then
        AInto.B[AKey] := LValue.AsBoolean
      else
        AInto.S[AKey] := GetEnumName(LType, LValue.AsOrdinal);
    tkInteger:
      begin
        var LText: string;
        var LNumber := LValue.AsOrdinal;
        var LFind := FindIntToIdent(LType);
        if (LType = TypeInfo(TColor)) and ColorToIdent(LNumber, LText) then
          AInto.S[AKey] := LText
        else if (LType <> TypeInfo(TColor)) and Assigned(LFind) and LFind(LNumber, LText) then
          AInto.S[AKey] := LText
        else
          AInto.L[AKey] := LNumber;
      end;
    tkInt64:
      AInto.L[AKey] := LValue.AsInt64;
    tkQWord:
      AInto.U[AKey] := LValue.AsUInt64;
    tkFloat:
      AInto.F[AKey] := LValue.AsExtended;
    tkSet:
      begin
        var LList := AInto.A[AKey];
        var LText := SetToString(LType, LValue.GetReferenceToRawData, False);
        if LText <> '' then
          for var LOne in LText.Split([',']) do
            LList.Add(LOne);
      end;
    tkClass:
      begin
        var LInner := LValue.AsObject;
        if LInner is TStrings then
        begin
          var LList := AInto.A[AKey];
          for var I := 0 to TStrings(LInner).Count - 1 do
            LList.Add(TStrings(LInner)[I]);
        end
        else if LInner is TCollection then
        begin
          var LList := AInto.A[AKey];
          for var I := 0 to TCollection(LInner).Count - 1 do
            TakeJson(TCollection(LInner).Items[I], LList.AddObject, '');
        end
        else if (LInner is TPersistent) and not (LInner is TComponent) then
          TakeJson(LInner, AInto.O[AKey], '')
        else
          Result := False;
      end;
  else
    Result := False;
  end;
end;

procedure TakeJson(AObject: TObject; AInto: TJsonObject; const ASkip: string);
begin
  var LContext := TRttiContext.Create;
  for var LProp in LContext.GetType(AObject.ClassType).GetProperties do
  begin
    if (LProp.Visibility <> mvPublished) or not LProp.IsReadable or AInto.Contains(LProp.Name) or SameText(LProp.Name, ASkip) then
      Continue;
    { ShowHint while ParentShowHint is on, a colour from the style: what a form file leaves out too. Setting it would
      make it the control's own }
    var LInfo := GetPropInfo(AObject, LProp.Name);
    if (LInfo <> nil) and not IsStoredProp(AObject, LInfo) then
      Continue;
    { a read-only one is of use only for what is inside it }
    if LProp.IsWritable or (LProp.PropertyType.TypeKind = tkClass) then
      TakeInto(AObject, LProp, LProp.Name, AInto);
  end;
end;

{ the event called AName }
function FindEvent(AObject: TObject; const AName: string; out AHolder: TObject): TRttiProperty;
begin
  Result := FindProperty(AObject, AName, True, AHolder);
  if (Result.PropertyType.TypeKind <> tkMethod) or not Result.IsWritable then
    Refuse(SLangDef('fluent.noevent', '이벤트가 아닙니다: %s'), AHolder.ClassName + '.' + Result.Name);
end;

procedure PutMethod(AHolder: TObject; AProp: TRttiProperty; const AMethod: TMethod);
begin
  var LMethod := AMethod;
  var LValue: TValue;
  TValue.Make(@LMethod, AProp.PropertyType.Handle, LValue);
  AProp.SetValue(AHolder, LValue);
end;

{ the same parameters, whatever the types of the events are called }
function SameSignature(AOne, ATwo: TRttiType): Boolean;
begin
  if AOne.Handle = ATwo.Handle then
    Exit(True);
  var LOne := TRttiInvokableType(AOne).GetParameters;
  var LTwo := TRttiInvokableType(ATwo).GetParameters;
  Result := (Length(LOne) = Length(LTwo)) and (TRttiInvokableType(AOne).ReturnType = nil) and
    (TRttiInvokableType(ATwo).ReturnType = nil);
  for var I := 0 to High(LOne) do
    Result := Result and Assigned(LOne[I].ParamType) and Assigned(LTwo[I].ParamType) and
      (LOne[I].ParamType.Handle = LTwo[I].ParamType.Handle) and
      (LOne[I].Flags * [pfVar, pfOut] = LTwo[I].Flags * [pfVar, pfOut]);
end;

{ AType: what MapEvent made AMethod of }
procedure CheckEvent(AObject: TObject; const AName: string; AType: PTypeInfo);
begin
  var LHolder: TObject;
  var LProp := FindEvent(AObject, AName, LHolder);
  var LContext := TRttiContext.Create;
  if not SameSignature(LProp.PropertyType, LContext.GetType(AType)) then
    Refuse(SLangDef('fluent.wronglambda', '람다의 인자가 이벤트와 다릅니다: %s'), LHolder.ClassName + '.' + LProp.Name + ' (' +
      LProp.PropertyType.Name + ')');
end;

procedure PutEvent(AObject: TObject; const AName: string; const AMethod: TMethod);
begin
  var LHolder: TObject;
  var LProp := FindEvent(AObject, AName, LHolder);
  PutMethod(LHolder, LProp, AMethod);
end;

{ AAdapter: a parameter, so that the code made here keeps it }
function CodeFor(AAdapter: TArgsAdapter; AType: TRttiInvokableType): TMethodImplementation;
begin
  Result := AType.CreateImplementation(nil,
    procedure(AUserData: Pointer; const AArgs: TArray<TValue>; out AResult: TValue)
    begin
      { the first is the method's own Self }
      var LArgs := Copy(AArgs, 1, MaxInt);
      Inc(AAdapter.Running);
      try
        AAdapter.Call(LArgs);
      finally
        Dec(AAdapter.Running);
      end;
      for var I := 0 to High(LArgs) do
        AArgs[I + 1] := LArgs[I];
    end);
end;

{$ENDREGION}

{$REGION 'TComponentAccess'}

function TComponentAccess.SetProperty(const AName: string; const AValue: TValue): TComponent;
begin
  PutProperty(Self, AName, AValue);
  Result := Self;
end;

function TComponentAccess.SetProperty<V>(const AName: string; const AValue: V): TComponent;
begin
  Result := SetProperty(AName, TValue.From<V>(AValue));
end;

function TComponentAccess.SetProperties(const APairs: array of const): TComponent;
begin
  PutProperties(Self, APairs);
  Result := Self;
end;

function TComponentAccess.SetProperties(AJson: TJsonObject): TComponent;
begin
  if AJson = nil then
    NoJson;
  PutJson(Self, AJson, True);
  PutJson(Self, AJson, False);
  Result := Self;
end;

function TComponentAccess.SetProperties(const AJson: string): TComponent;
begin
  var LParsed: TJsonBaseObject := nil;
  try
    try
      LParsed := TJsonBaseObject.Parse(AJson);
    except
      on EJsonParserException do
        NoJson;
    end;
    if not (LParsed is TJsonObject) then
      NoJson;
    Result := SetProperties(TJsonObject(LParsed));
  finally
    LParsed.Free;
  end;
end;

function TComponentAccess.GetProperty(const AName: string): TValue;
begin
  Result := TakeProperty(Self, AName);
end;

function TComponentAccess.GetProperty<V>(const AName: string): V;
begin
  if not GetProperty(AName).TryAsType<V>(Result) then
    TFluentCore.WrongType(Self, AName);
end;

function TComponentAccess.GetProperties(AInto: TJsonObject): TComponent;
begin
  TakeJson(Self, AInto, 'Name');
  Result := Self;
end;

function TComponentAccess.GetProperties: string;
begin
  var LJson := autofree TJsonObject.Create;
  GetProperties(LJson);
  Result := LJson.ToJSON(True);
end;

function TComponentAccess.GetProperties(const ANames: array of string): string;
begin
  var LJson := autofree TJsonObject.Create;
  for var I := 0 to High(ANames) do
  begin
    var LHolder: TObject;
    var LProp := FindProperty(Self, ANames[I], True, LHolder);
    if not LProp.IsReadable then
      Refuse(SLangDef('fluent.writeonly', '읽을 수 없는 프로퍼티입니다: %s'), LHolder.ClassName + '.' + LProp.Name);
    if not TakeInto(LHolder, LProp, ANames[I], LJson) then
      Refuse(SLangDef('fluent.notjson', 'JSON 으로 적을 수 없는 프로퍼티입니다: %s'), LHolder.ClassName + '.' + LProp.Name);
  end;
  Result := LJson.ToJSON(True);
end;

function TComponentAccess.HasProperty(const AName: string): Boolean;
begin
  var LHolder: TObject;
  Result := Assigned(FindProperty(Self, AName, False, LHolder));
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TNotifyProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TNotifyEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TKeyEventProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TKeyEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TKeyPressProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TKeyPressEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TMouseProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TMouseEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TMouseMoveProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TMouseMoveEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TIndexProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TIndexEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TD2DPaintProc): TComponent;
begin
  CheckEvent(Self, AName, TypeInfo(TD2DPaintEvent));
  var LEvent := MapEvent(Self, AProc);
  PutEvent(Self, AName, TMethod(LEvent));
  Result := Self;
end;

function TComponentAccess.SetEvent(const AName: string; const AProc: TEventArgsProc): TComponent;
begin
  Result := Self;
  if not Assigned(AProc) then
    Exit(ClearEvent(AName));
  var LHolder: TObject;
  var LProp := FindEvent(Self, AName, LHolder);
  var LAdapter := TArgsAdapter.Create(Self);
  try
    LAdapter.Proc := AProc;
    LAdapter.Code := CodeFor(LAdapter, TRttiInvokableType(LProp.PropertyType));
  except
    LAdapter.Free;
    raise;
  end;
  var LMethod: TMethod;
  LMethod.Code := LAdapter.Code.CodeAddress;
  LMethod.Data := LAdapter;
  PutMethod(LHolder, LProp, LMethod);
end;

function TComponentAccess.ClearEvent(const AName: string): TComponent;
begin
  PutEvent(Self, AName, Default(TMethod));
  Result := Self;
end;

{$ENDREGION}

{$REGION 'TFluentCore'}

class procedure TFluentCore.WrongType(AComponent: TComponent; const AName: string);
begin
  Refuse(SLangDef('fluent.wrongread', '프로퍼티를 그 타입으로 읽을 수 없습니다: %s'), AComponent.ClassName + '.' + AName);
end;

class procedure TFluentCore.SetFormSize(AForm: TForm; const ACaption: string; AWidth, AHeight: Integer);
begin
  AForm.Caption := ACaption;
  AForm.ClientWidth := ScaleFor(AForm, AWidth);
  AForm.ClientHeight := ScaleFor(AForm, AHeight);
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
    ApplyDisplayText(Result, '');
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
    ApplyDisplayText(AControl, AValue);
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
  TFluentCore.SetOnClick(FControl, MapEvent(FControl, AProc));
  Result := Self;
end;

function TFluent<T>.OnClick(const AEvent: TNotifyEvent): TFluent<T>;
begin
  TFluentCore.SetOnClick(FControl, AEvent);
  Result := Self;
end;

function TFluent<T>.OnDblClick(const AProc: TNotifyProc): TFluent<T>;
begin
  TFluentCore.SetOnDblClick(FControl, MapEvent(FControl, AProc));
  Result := Self;
end;

function TFluent<T>.OnDblClick(const AEvent: TNotifyEvent): TFluent<T>;
begin
  TFluentCore.SetOnDblClick(FControl, AEvent);
  Result := Self;
end;

function TFluent<T>.Prop(const AName: string; const AValue: TValue): TFluent<T>;
begin
  FControl.SetProperty(AName, AValue);
  Result := Self;
end;

function TFluent<T>.Prop<V>(const AName: string; const AValue: V): TFluent<T>;
begin
  FControl.SetProperty(AName, TValue.From<V>(AValue));
  Result := Self;
end;

function TFluent<T>.Props(const APairs: array of const): TFluent<T>;
begin
  FControl.SetProperties(APairs);
  Result := Self;
end;

function TFluent<T>.Props(const AJson: string): TFluent<T>;
begin
  FControl.SetProperties(AJson);
  Result := Self;
end;

function TFluent<T>.Keep(out AVariable: T): TFluent<T>;
begin
  AVariable := FControl;
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TNotifyProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TKeyEventProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TKeyPressProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TMouseProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TMouseMoveProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TIndexProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TD2DPaintProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.&On(const AName: string; const AProc: TEventArgsProc): TFluent<T>;
begin
  FControl.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluent<T>.OnKeyDown(const AProc: TKeyEventProc): TFluent<T>;
begin
  FControl.SetEvent('OnKeyDown', AProc);
  Result := Self;
end;

function TFluent<T>.OnKeyUp(const AProc: TKeyEventProc): TFluent<T>;
begin
  FControl.SetEvent('OnKeyUp', AProc);
  Result := Self;
end;

function TFluent<T>.OnKeyPress(const AProc: TKeyPressProc): TFluent<T>;
begin
  FControl.SetEvent('OnKeyPress', AProc);
  Result := Self;
end;

function TFluent<T>.OnMouseDown(const AProc: TMouseProc): TFluent<T>;
begin
  FControl.SetEvent('OnMouseDown', AProc);
  Result := Self;
end;

function TFluent<T>.OnMouseUp(const AProc: TMouseProc): TFluent<T>;
begin
  FControl.SetEvent('OnMouseUp', AProc);
  Result := Self;
end;

function TFluent<T>.OnMouseMove(const AProc: TMouseMoveProc): TFluent<T>;
begin
  FControl.SetEvent('OnMouseMove', AProc);
  Result := Self;
end;

function TFluent<T>.OnEnter(const AProc: TNotifyProc): TFluent<T>;
begin
  FControl.SetEvent('OnEnter', AProc);
  Result := Self;
end;

function TFluent<T>.OnExit(const AProc: TNotifyProc): TFluent<T>;
begin
  FControl.SetEvent('OnExit', AProc);
  Result := Self;
end;

function TFluent<T>.OnChange(const AProc: TNotifyProc): TFluent<T>;
begin
  FControl.SetEvent('OnChange', AProc);
  Result := Self;
end;

function TFluent<T>.Apply(const AProc: TProc<T>): TFluent<T>;
begin
  AProc(FControl);
  Result := Self;
end;

function TFluent<T>.Add<C>(const AName: string): TFluent<C>;
begin
  Result := TUI.Add<C>(TFluentCore.AsParent(FControl), AName);
end;

function TFluent<T>.Add<C>(const AConfigure: TProc<C>): TFluent<T>;
begin
  AConfigure(TUI.Add<C>(TFluentCore.AsParent(FControl)).Control);
  Result := Self;
end;

function TFluent<T>.Add<C>(const AName: string; const AConfigure: TProc<C>): TFluent<T>;
begin
  AConfigure(TUI.Add<C>(TFluentCore.AsParent(FControl), AName).Control);
  Result := Self;
end;

class operator TFluent<T>.Implicit(const AValue: TFluent<T>): T;
begin
  Result := AValue.FControl;
end;

{$ENDREGION}

{$REGION 'TFluentPart<T>'}

function TFluentPart<T>.Name(const AValue: string): TFluentPart<T>;
begin
  FPart.Name := AValue;
  Result := Self;
end;

function TFluentPart<T>.Prop(const AName: string; const AValue: TValue): TFluentPart<T>;
begin
  FPart.SetProperty(AName, AValue);
  Result := Self;
end;

function TFluentPart<T>.Prop<V>(const AName: string; const AValue: V): TFluentPart<T>;
begin
  FPart.SetProperty(AName, TValue.From<V>(AValue));
  Result := Self;
end;

function TFluentPart<T>.Props(const APairs: array of const): TFluentPart<T>;
begin
  FPart.SetProperties(APairs);
  Result := Self;
end;

function TFluentPart<T>.Props(const AJson: string): TFluentPart<T>;
begin
  FPart.SetProperties(AJson);
  Result := Self;
end;

function TFluentPart<T>.Keep(out AVariable: T): TFluentPart<T>;
begin
  AVariable := FPart;
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TNotifyProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TKeyEventProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TKeyPressProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TMouseProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TMouseMoveProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TIndexProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TD2DPaintProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.&On(const AName: string; const AProc: TEventArgsProc): TFluentPart<T>;
begin
  FPart.SetEvent(AName, AProc);
  Result := Self;
end;

function TFluentPart<T>.Apply(const AProc: TProc<T>): TFluentPart<T>;
begin
  AProc(FPart);
  Result := Self;
end;

class operator TFluentPart<T>.Implicit(const AValue: TFluentPart<T>): T;
begin
  Result := AValue.FPart;
end;

{$ENDREGION}

{$REGION 'TUI'}

class function TUI.New<T>(AOwner: TComponent; const AName: string): TFluentPart<T>;
begin
  Result.FPart := T(TComponentClass(T).Create(AOwner));
  if AName <> '' then
    Result.FPart.Name := AName;
end;

class function TUI.Form(const ACaption: string; AWidth, AHeight: Integer; AOwner: TComponent): TFluent<TForm>;
begin
  Result.FControl := TForm.CreateNew(AOwner);
  TFluentCore.SetFormSize(Result.FControl, ACaption, AWidth, AHeight);
end;

class function TUI.MainForm(const ACaption: string; AWidth, AHeight: Integer): TFluent<TForm>;
begin
  var LForm: TForm;
  Application.CreateForm(TForm, LForm);
  Result.FControl := LForm;
  TFluentCore.SetFormSize(LForm, ACaption, AWidth, AHeight);
end;

class function TUI.Add<T>(AParent: TWinControl; const AName: string): TFluent<T>;
begin
  Result.FControl := T(TFluentCore.CreateChild(TControlClass(T), AParent, AName));
end;

class function TUI.Wrap<T>(AControl: T): TFluent<T>;
begin
  Result.FControl := AControl;
end;

{$ENDREGION}

initialization

finalization
  for var I := 0 to High(LateCode) do
    LateCode[I].Free;

end.
