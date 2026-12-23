/// <summary>
///   이벤트에 람다를 거는 어댑터 <see cref="MapEvent"/> 와 공용 이벤트 타입.
/// </summary>
/// <remarks>
///   컨트롤의 이벤트는 <c>of object</c> 하나뿐이다 — 디자이너는 그것을 더블클릭해 붙이고,
///   코드는 <see cref="MapEvent"/> 로 람다를 메서드 포인터로 바꿔 같은 자리에 건다:
///   <c>LLabel.OnClick := MapEvent(LLabel, procedure(Sender: TObject) begin ... end);</c>
///   VCL·서드파티 이벤트에도 똑같이 쓴다.
///
///   <para>주의: 컨트롤에 <c>OnXxxProc</c> 같은 람다판 이벤트를 따로 두지 않는다 — 쏘는 경로가 둘이 되면
///   한쪽 경로(키보드·UIA 등)에서 람다가 빠지는 결함이 생긴다. 여기 없는 이벤트 타입은 그 컨트롤의 유닛에
///   같은 인자의 <c>reference to</c> 타입과 <c>MapEvent</c> 오버로드를 하나 더한다. 인자가 같은 타입이
///   이미 있으면(유닛이 달라도) 새로 짓지 않고 그것을 쓴다 — 람다 인자가 같은 오버로드가 둘 보이면
///   호출이 모호해져 컴파일되지 않는다.</para>
/// </remarks>
unit Vcl.ControlEvents;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Direct2D;
{$ENDREGION}

type
  /// <summary>익명 메서드 형태의 알림 핸들러. <c>TNotifyEvent</c> 와 같은 인자를 받는다.</summary>
  TNotifyProc = reference to procedure(ASender: TObject);

  /// <summary>
  ///   키 입력 핸들러(익명 메서드). <c>AHandled</c> 를 True 로 두면 컨트롤의 기본 처리를 막는다.
  /// </summary>
  /// <param name="ASender">키를 받은 컨트롤.</param>
  /// <param name="AShift">동시에 눌린 보조키.</param>
  /// <param name="AHandled">처리했으면 True 로 설정(기본 False).</param>
  TKeyProc = reference to procedure(ASender: TObject; AShift: TShiftState;
    var AHandled: Boolean);

  /// <summary>
  ///   컨트롤 렌더 훅. <c>ADefaultDraw</c> 를 False 로 두면 컨트롤의 기본 렌더를 생략한다
  ///   (사전 훅에서만 의미가 있다).
  /// </summary>
  /// <param name="ASender">그리는 컨트롤.</param>
  /// <param name="AD2D">그릴 캔버스. 이미 BeginDraw 된 상태다.</param>
  /// <param name="ADefaultDraw">False 로 두면 기본 렌더 생략(기본 True).</param>
  TPaintEvent = procedure(ASender: TObject; AD2D: TD2DCanvas;
    var ADefaultDraw: Boolean) of object;

  /// <summary>키 조합 하나에 대한 등록 항목.</summary>
  TKeyBinding = record
    /// <summary>가상 키 코드(VK_*).</summary>
    Key: Word;
    /// <summary>필요한 보조키 조합. 빈 집합이면 보조키 없이 눌렀을 때만 일치한다.</summary>
    Shift: TShiftState;
    /// <summary>실행할 핸들러.</summary>
    Proc: TKeyProc;
  end;

  /// <summary>
  ///   키 조합 → 핸들러 등록 목록. 컨트롤이 하나 들고 있으면
  ///   <c>AddKeyEvent</c> 체이닝과 디스패치를 여기서 처리한다(리뷰 30-36).
  /// </summary>
  TKeyBindings = class
  private
    FItems: TArray<TKeyBinding>;
  public
    /// <summary>
    ///   키 조합에 핸들러를 등록한다. 같은 조합을 다시 등록하면 <b>덮어쓴다</b>.
    ///   체이닝을 위해 자기 자신을 반환한다.
    /// </summary>
    /// <param name="AKey">가상 키 코드(VK_*).</param>
    /// <param name="AProc">실행할 핸들러. nil 이면 등록을 해제한다.</param>
    /// <param name="AShift">필요한 보조키 조합. 기본은 없음.</param>
    /// <returns>체이닝용 자기 자신.</returns>
    function Add(AKey: Word; AProc: TKeyProc;
      AShift: TShiftState = []): TKeyBindings;
    /// <summary>등록을 모두 지운다.</summary>
    procedure Clear;
    /// <summary>
    ///   키 입력을 등록된 핸들러에 전달한다. 일치하는 것이 있으면 호출하고 결과를 돌려준다.
    /// </summary>
    /// <param name="ASender">키를 받은 컨트롤.</param>
    /// <param name="AKey">가상 키 코드.</param>
    /// <param name="AShift">보조키 상태.</param>
    /// <returns>핸들러가 처리했으면 True — 호출자는 기본 처리를 건너뛴다.</returns>
    function HandleKey(ASender: TObject; AKey: Word; AShift: TShiftState): Boolean;
    /// <summary>등록 개수.</summary>
    function Count: Integer;
  end;

  /// <summary><c>TKeyEvent</c>(OnKeyDown·OnKeyUp) 와 같은 인자의 익명 메서드.</summary>
  TKeyEventProc = reference to procedure(Sender: TObject; var Key: Word; Shift: TShiftState);
  /// <summary><c>TKeyPressEvent</c>(OnKeyPress) 와 같은 인자의 익명 메서드.</summary>
  TKeyPressProc = reference to procedure(Sender: TObject; var Key: Char);
  /// <summary><c>TMouseEvent</c>(OnMouseDown·OnMouseUp) 와 같은 인자의 익명 메서드.</summary>
  TMouseProc = reference to procedure(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
  /// <summary><c>TMouseMoveEvent</c>(OnMouseMove) 와 같은 인자의 익명 메서드.</summary>
  TMouseMoveProc = reference to procedure(Sender: TObject; Shift: TShiftState; X, Y: Integer);

  /// <summary>
  ///   보낸 이와 번호 하나를 넘기는 이벤트 — 목록의 항목 선택·탭 전환처럼 「몇 번째」만 알리는 자리.
  /// </summary>
  /// <remarks>
  ///   인자가 같은 컨트롤별 이벤트 타입(<c>TListBoxItemEvent</c>·<c>TPageTabChangeEvent</c> 등)에 그대로
  ///   대입된다 — 메서드 포인터는 인자가 같으면 타입 이름이 달라도 호환된다.
  /// </remarks>
  TIndexEvent = procedure(Sender: TObject; AIndex: Integer) of object;
  /// <summary><see cref="TIndexEvent"/> 와 같은 인자의 익명 메서드.</summary>
  TIndexProc = reference to procedure(Sender: TObject; AIndex: Integer);

  /// <summary>
  ///   D2D 캔버스에 그리는 이벤트 — 패널·페인트박스·스크롤박스의 <c>OnPaint</c> 꼴.
  /// </summary>
  /// <remarks>
  ///   인자가 같은 컨트롤별 그리기 이벤트(<c>TPanelPaintEvent</c>·<c>TPaintBoxPaintEvent</c>·
  ///   <c>TScrollBoxPaintEvent</c>)에 그대로 대입된다.
  /// </remarks>
  TD2DPaintEvent = procedure(Sender: TObject; AD2D: TD2DCanvas) of object;
  /// <summary><see cref="TD2DPaintEvent"/> 와 같은 인자의 익명 메서드.</summary>
  TD2DPaintProc = reference to procedure(Sender: TObject; AD2D: TD2DCanvas);

/// <summary>람다를 <c>TNotifyEvent</c> 로 바꾼다 — 핸들러 메서드를 따로 선언하지 않고 이벤트에 건다.</summary>
/// <param name="AOwner">람다를 쥔 어댑터의 주인. 주인이 해제될 때 람다도 풀린다 — 보통 이벤트를 가진 컨트롤 자신이나 폼.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
/// <exception cref="EArgumentNilException">AOwner 가 nil 이면 — 람다를 풀 주인이 없어 샌다.</exception>
/// <remarks>
///   <para>주의: 대입할 때마다 어댑터가 하나씩 주인 아래 생긴다 — 만들 때 한 번 거는 자리에 쓴다. 같은 이벤트에
///   계속 바꿔 걸어야 하면 람다 안에서 상태를 보고 갈라 탄다.</para>
///   <para>주의: 람다가 주인보다 먼저 해제되는 지역 객체를 붙잡으면 해제된 메모리를 읽는다 — 붙잡는 것은 주인과
///   수명이 같거나 긴 것만.</para>
///   <para>주의: 컬렉션 항목(메뉴 항목·툴바 항목·상태바 패널)은 컴포넌트가 아니라 주인이 될 수 없다 — 그 항목을
///   가진 컨트롤이나 폼을 주인으로 준다.</para>
/// </remarks>
/// <example>
///   <code>
///   LOk.OnClick := MapEvent(LOk, procedure(Sender: TObject) begin ModalResult := mrOk; end);
///   LEdit.OnKeyDown := MapEvent(LEdit,
///     procedure(Sender: TObject; var Key: Word; Shift: TShiftState)
///     begin
///       if Key = VK_RETURN then Search;
///     end);
///   </code>
/// </example>
function MapEvent(AOwner: TComponent; const AProc: TNotifyProc): TNotifyEvent; overload;
/// <summary>람다를 <c>TKeyEvent</c>(OnKeyDown·OnKeyUp) 로 바꾼다. 수명 규칙은 TNotifyEvent 판과 같다.</summary>
/// <param name="AOwner">어댑터의 주인.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TKeyEventProc): TKeyEvent; overload;
/// <summary>람다를 <c>TKeyPressEvent</c>(OnKeyPress) 로 바꾼다.</summary>
/// <param name="AOwner">어댑터의 주인.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TKeyPressProc): TKeyPressEvent; overload;
/// <summary>람다를 <c>TMouseEvent</c>(OnMouseDown·OnMouseUp) 로 바꾼다.</summary>
/// <param name="AOwner">어댑터의 주인.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TMouseProc): TMouseEvent; overload;
/// <summary>람다를 <c>TMouseMoveEvent</c>(OnMouseMove) 로 바꾼다.</summary>
/// <param name="AOwner">어댑터의 주인.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TMouseMoveProc): TMouseMoveEvent; overload;
/// <summary>람다를 <see cref="TIndexEvent"/>(목록 선택·탭 전환 등) 로 바꾼다.</summary>
/// <param name="AOwner">어댑터의 주인.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TIndexProc): TIndexEvent; overload;
/// <summary>람다를 <see cref="TD2DPaintEvent"/>(패널·페인트박스의 그리기) 로 바꾼다.</summary>
/// <param name="AOwner">어댑터의 주인.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TD2DPaintProc): TD2DPaintEvent; overload;

/// <summary>
///   <see cref="MapEvent"/> 어댑터의 주인을 검사한다 — 다른 유닛이 자기 이벤트 타입의 <c>MapEvent</c> 오버로드를
///   지을 때 같은 규칙을 따르게 하는 공용 관문.
/// </summary>
/// <param name="AOwner">어댑터의 주인.</param>
/// <exception cref="EArgumentNilException">AOwner 가 nil 이면.</exception>
procedure MapEventCheckOwner(AOwner: TComponent);

implementation

type
  { 람다 하나를 쥐고 이벤트 메서드로 내놓는 어댑터. 주인의 소유 목록에 들어가 주인과 함께 해제된다.
    주의: 람다는 평범한 필드에 둔다 — BPL 확장 잔여물 검사(SCPlugin.BplCheck)가 컴포넌트 필드의 익명 메서드는 보지만
    레코드·배열 안은 보지 못한다. }
  TEventAdapter = class(TComponent)
  public
    NotifyProc: TNotifyProc;
    KeyProc: TKeyEventProc;
    KeyPressProc: TKeyPressProc;
    MouseProc: TMouseProc;
    MouseMoveProc: TMouseMoveProc;
    IndexProc: TIndexProc;
    PaintProc: TD2DPaintProc;
    procedure Notify(Sender: TObject);
    procedure Key(Sender: TObject; var AKey: Word; Shift: TShiftState);
    procedure KeyPress(Sender: TObject; var AKey: Char);
    procedure Mouse(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure MouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure Index(Sender: TObject; AIndex: Integer);
    procedure Paint(Sender: TObject; AD2D: TD2DCanvas);
  end;

{$REGION 'TEventAdapter'}

{ 주의: 부르는 동안 지역 변수로 붙잡는다 — 람다가 주인을 해제해 어댑터가 함께 사라져도 도는 클로저는 산다. }

procedure TEventAdapter.Notify(Sender: TObject);
begin
  var LProc := NotifyProc;
  LProc(Sender);
end;

procedure TEventAdapter.Key(Sender: TObject; var AKey: Word; Shift: TShiftState);
begin
  var LProc := KeyProc;
  LProc(Sender, AKey, Shift);
end;

procedure TEventAdapter.KeyPress(Sender: TObject; var AKey: Char);
begin
  var LProc := KeyPressProc;
  LProc(Sender, AKey);
end;

procedure TEventAdapter.Mouse(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  var LProc := MouseProc;
  LProc(Sender, Button, Shift, X, Y);
end;

procedure TEventAdapter.MouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
begin
  var LProc := MouseMoveProc;
  LProc(Sender, Shift, X, Y);
end;

procedure TEventAdapter.Index(Sender: TObject; AIndex: Integer);
begin
  var LProc := IndexProc;
  LProc(Sender, AIndex);
end;

procedure TEventAdapter.Paint(Sender: TObject; AD2D: TD2DCanvas);
begin
  var LProc := PaintProc;
  LProc(Sender, AD2D);
end;

{$ENDREGION}

procedure MapEventCheckOwner(AOwner: TComponent);
begin
  if not Assigned(AOwner) then
  begin
    raise EArgumentNilException.Create('MapEvent: AOwner');
  end;
end;

function NewAdapter(AOwner: TComponent): TEventAdapter;
begin
  MapEventCheckOwner(AOwner);
  Result := TEventAdapter.Create(AOwner);
end;

function MapEvent(AOwner: TComponent; const AProc: TNotifyProc): TNotifyEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    var LAdapter := NewAdapter(AOwner);
    LAdapter.NotifyProc := AProc;
    Result := LAdapter.Notify;
  end;
end;

function MapEvent(AOwner: TComponent; const AProc: TKeyEventProc): TKeyEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    var LAdapter := NewAdapter(AOwner);
    LAdapter.KeyProc := AProc;
    Result := LAdapter.Key;
  end;
end;

function MapEvent(AOwner: TComponent; const AProc: TKeyPressProc): TKeyPressEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    var LAdapter := NewAdapter(AOwner);
    LAdapter.KeyPressProc := AProc;
    Result := LAdapter.KeyPress;
  end;
end;

function MapEvent(AOwner: TComponent; const AProc: TMouseProc): TMouseEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    var LAdapter := NewAdapter(AOwner);
    LAdapter.MouseProc := AProc;
    Result := LAdapter.Mouse;
  end;
end;

function MapEvent(AOwner: TComponent; const AProc: TMouseMoveProc): TMouseMoveEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    var LAdapter := NewAdapter(AOwner);
    LAdapter.MouseMoveProc := AProc;
    Result := LAdapter.MouseMove;
  end;
end;

function MapEvent(AOwner: TComponent; const AProc: TIndexProc): TIndexEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    var LAdapter := NewAdapter(AOwner);
    LAdapter.IndexProc := AProc;
    Result := LAdapter.Index;
  end;
end;

function MapEvent(AOwner: TComponent; const AProc: TD2DPaintProc): TD2DPaintEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    var LAdapter := NewAdapter(AOwner);
    LAdapter.PaintProc := AProc;
    Result := LAdapter.Paint;
  end;
end;

{$REGION 'TKeyBindings'}

function TKeyBindings.Add(AKey: Word; AProc: TKeyProc;
  AShift: TShiftState): TKeyBindings;
begin
  Result := Self;

  { 같은 조합이 이미 있으면 교체한다 — 두 번 등록했을 때 어느 쪽이 도는지 모호해지지 않게. }
  for var I := 0 to High(FItems) do
  begin
    if (FItems[I].Key = AKey) and (FItems[I].Shift = AShift) then
    begin
      // nil 은 해제다 — 빈 항목을 남기면 Count 가 「묶인 키가 있다」고 답한다.
      if System.Assigned(AProc) then
      begin
        FItems[I].Proc := AProc;
      end
      else
      begin
        Delete(FItems, I, 1);
      end;

      Exit;
    end;
  end;

  if not System.Assigned(AProc) then
  begin
    Exit;   // 없는 항목을 nil 로 해제하려는 호출 — 추가할 것이 없다
  end;

  SetLength(FItems, Length(FItems) + 1);
  FItems[High(FItems)].Key := AKey;
  FItems[High(FItems)].Shift := AShift;
  FItems[High(FItems)].Proc := AProc;
end;

procedure TKeyBindings.Clear;
begin
  FItems := [];
end;

function TKeyBindings.Count: Integer;
begin
  Result := Length(FItems);
end;

function TKeyBindings.HandleKey(ASender: TObject; AKey: Word;
  AShift: TShiftState): Boolean;
begin
  Result := False;

  for var I := 0 to High(FItems) do
  begin
    { 보조키는 <b>정확히 일치</b>해야 한다. 부분 일치를 허용하면 Ctrl+Home 이 Home 등록에도
      걸려 두 핸들러가 겹친다. }
    if (FItems[I].Key = AKey) and (FItems[I].Shift = AShift) and
       System.Assigned(FItems[I].Proc) then
    begin
      { 주의: 지역 변수로 붙잡고 부른다 — 처리기가 Clear·같은 키 Add 를 부르면 배열이 마지막 참조를 놓아, 아직 도는
        클로저와 그것이 붙잡은 값이 해제됐다. }
      var LProc := FItems[I].Proc;
      LProc(ASender, AShift, Result);
      Exit;
    end;
  end;
end;

{$ENDREGION}

end.
