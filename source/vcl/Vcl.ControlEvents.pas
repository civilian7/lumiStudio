/// <summary>
///   The adapter <see cref="MapEvent"/>, which wires a lambda to an event, and shared event types.
/// </summary>
/// <remarks>
///   A control's event is only <c>of object</c>: the designer attaches it by double-clicking, and code turns a
///   lambda into a method pointer with <see cref="MapEvent"/> and wires it to the same place:
///   <c>LLabel.OnClick := MapEvent(LLabel, procedure(Sender: TObject) begin ... end);</c>
///   It is used the same way for VCL and third-party events.
///
///   <para>Warning: controls do not keep separate lambda events such as <c>OnXxxProc</c>: with two firing paths, a
///   defect arises where the lambda is missing on one path (keyboard, UIA and so on). For an event type not here,
///   add in that control's unit a <c>reference to</c> type with the same arguments and one <c>MapEvent</c> overload.
///   If a type with the same arguments already exists (even in another unit), use it instead of making a new one: if
///   two overloads with the same lambda arguments are visible, the call is ambiguous and does not compile.</para>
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
  /// <summary>Notification handler as an anonymous method. Takes the same argument as <c>TNotifyEvent</c>.</summary>
  TNotifyProc = reference to procedure(ASender: TObject);

  /// <summary>
  ///   Key input handler (anonymous method). Setting <c>AHandled</c> to True blocks the control's default handling.
  /// </summary>
  /// <param name="ASender">Control that received the key.</param>
  /// <param name="AShift">Modifier keys pressed at the same time.</param>
  /// <param name="AHandled">Set to True if handled (False by default).</param>
  TKeyProc = reference to procedure(ASender: TObject; AShift: TShiftState;
    var AHandled: Boolean);

  /// <summary>
  ///   Control render hook. Setting <c>ADefaultDraw</c> to False skips the control's default render
  ///   (meaningful only in the pre-hook).
  /// </summary>
  /// <param name="ASender">Control being drawn.</param>
  /// <param name="AD2D">Canvas to draw on. BeginDraw has already been called.</param>
  /// <param name="ADefaultDraw">Set to False to skip the default render (True by default).</param>
  TPaintEvent = procedure(ASender: TObject; AD2D: TD2DCanvas;
    var ADefaultDraw: Boolean) of object;

  /// <summary>Registration entry for one key combination.</summary>
  TKeyBinding = record
    /// <summary>Virtual key code (VK_*).</summary>
    Key: Word;
    /// <summary>Required modifier combination. An empty set matches only when pressed without modifiers.</summary>
    Shift: TShiftState;
    /// <summary>Handler to run.</summary>
    Proc: TKeyProc;
  end;

  /// <summary>
  ///   List of key combination → handler registrations. A control holds one and handles <c>AddKeyEvent</c> chaining
  ///   and dispatch here.
  /// </summary>
  TKeyBindings = class
  private
    FItems: TArray<TKeyBinding>;
  public
    /// <summary>
    ///   Registers a handler for a key combination. Registering the same combination again overwrites it.
    ///   Returns itself for chaining.
    /// </summary>
    /// <param name="AKey">Virtual key code (VK_*).</param>
    /// <param name="AProc">Handler to run. nil removes the registration.</param>
    /// <param name="AShift">Required modifier combination. None by default.</param>
    /// <returns>Itself, for chaining.</returns>
    function Add(AKey: Word; AProc: TKeyProc;
      AShift: TShiftState = []): TKeyBindings;
    /// <summary>Removes all registrations.</summary>
    procedure Clear;
    /// <summary>
    ///   Passes a key input to the registered handler. If one matches, it is called and the result returned.
    /// </summary>
    /// <param name="ASender">Control that received the key.</param>
    /// <param name="AKey">Virtual key code.</param>
    /// <param name="AShift">Modifier state.</param>
    /// <returns>True if the handler handled it: the caller skips default handling.</returns>
    function HandleKey(ASender: TObject; AKey: Word; AShift: TShiftState): Boolean;
    /// <summary>Number of registrations.</summary>
    function Count: Integer;
  end;

  /// <summary>Anonymous method with the same arguments as <c>TKeyEvent</c> (OnKeyDown, OnKeyUp).</summary>
  TKeyEventProc = reference to procedure(Sender: TObject; var Key: Word; Shift: TShiftState);
  /// <summary>Anonymous method with the same arguments as <c>TKeyPressEvent</c> (OnKeyPress).</summary>
  TKeyPressProc = reference to procedure(Sender: TObject; var Key: Char);
  /// <summary>Anonymous method with the same arguments as <c>TMouseEvent</c> (OnMouseDown, OnMouseUp).</summary>
  TMouseProc = reference to procedure(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
  /// <summary>Anonymous method with the same arguments as <c>TMouseMoveEvent</c> (OnMouseMove).</summary>
  TMouseMoveProc = reference to procedure(Sender: TObject; Shift: TShiftState; X, Y: Integer);

  /// <summary>
  ///   Event passing the sender and one number: for places that report only "which one", such as item selection in a
  ///   list or tab switching.
  /// </summary>
  /// <remarks>
  ///   It can be assigned directly to per-control event types with the same arguments (<c>TListBoxItemEvent</c>,
  ///   <c>TPageTabChangeEvent</c> and so on): method pointers are compatible when the arguments match, even if the
  ///   type names differ.
  /// </remarks>
  TIndexEvent = procedure(Sender: TObject; AIndex: Integer) of object;
  /// <summary>Anonymous method with the same arguments as <see cref="TIndexEvent"/>.</summary>
  TIndexProc = reference to procedure(Sender: TObject; AIndex: Integer);

  /// <summary>
  ///   Event that draws on a D2D canvas: the shape of <c>OnPaint</c> of panels, paint boxes and scroll boxes.
  /// </summary>
  /// <remarks>
  ///   It can be assigned directly to per-control paint events with the same arguments (<c>TPanelPaintEvent</c>,
  ///   <c>TPaintBoxPaintEvent</c>, <c>TScrollBoxPaintEvent</c>).
  /// </remarks>
  TD2DPaintEvent = procedure(Sender: TObject; AD2D: TD2DCanvas) of object;
  /// <summary>Anonymous method with the same arguments as <see cref="TD2DPaintEvent"/>.</summary>
  TD2DPaintProc = reference to procedure(Sender: TObject; AD2D: TD2DCanvas);

/// <summary>Turns a lambda into a <c>TNotifyEvent</c>: wires it to an event without declaring a separate handler
/// method.</summary>
/// <param name="AOwner">Owner of the adapter holding the lambda. The lambda is released when the owner is freed:
///   usually the control that has the event, or the form.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
/// <exception cref="EArgumentNilException">If AOwner is nil: with no owner to release the lambda it leaks.
/// </exception>
/// <remarks>
///   <para>Warning: each assignment creates one adapter under the owner: use it where it is wired once at creation.
///   If the same event must be rewired repeatedly, check state inside the lambda and branch.</para>
///   <para>Warning: if the lambda captures a local object freed before the owner, freed memory is read: capture only
///   things whose lifetime equals or exceeds the owner's.</para>
///   <para>Warning: collection items (menu items, toolbar items, status bar panels) are not components and cannot be
///   owners: give the control or form that holds the item as owner.</para>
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
/// <summary>Turns a lambda into a <c>TKeyEvent</c> (OnKeyDown, OnKeyUp). The lifetime rules are the same as the
/// TNotifyEvent version.</summary>
/// <param name="AOwner">Owner of the adapter.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TKeyEventProc): TKeyEvent; overload;
/// <summary>Turns a lambda into a <c>TKeyPressEvent</c> (OnKeyPress).</summary>
/// <param name="AOwner">Owner of the adapter.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TKeyPressProc): TKeyPressEvent; overload;
/// <summary>Turns a lambda into a <c>TMouseEvent</c> (OnMouseDown, OnMouseUp).</summary>
/// <param name="AOwner">Owner of the adapter.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TMouseProc): TMouseEvent; overload;
/// <summary>Turns a lambda into a <c>TMouseMoveEvent</c> (OnMouseMove).</summary>
/// <param name="AOwner">Owner of the adapter.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TMouseMoveProc): TMouseMoveEvent; overload;
/// <summary>Turns a lambda into a <see cref="TIndexEvent"/> (list selection, tab switching and so on).</summary>
/// <param name="AOwner">Owner of the adapter.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TIndexProc): TIndexEvent; overload;
/// <summary>Turns a lambda into a <see cref="TD2DPaintEvent"/> (drawing of panels and paint boxes).</summary>
/// <param name="AOwner">Owner of the adapter.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TD2DPaintProc): TD2DPaintEvent; overload;

/// <summary>
///   Checks the owner of a <see cref="MapEvent"/> adapter: the shared gate by which other units, when making a
///   <c>MapEvent</c> overload for their own event type, follow the same rule.
/// </summary>
/// <param name="AOwner">Owner of the adapter.</param>
/// <exception cref="EArgumentNilException">If AOwner is nil.</exception>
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
