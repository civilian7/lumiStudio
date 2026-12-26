unit Vcl.Automation;

{ UI Automation (UIA) for the windowless controls: screen readers, test and
  RPA tools see every control of a form as an element, by its component name
  (AutomationId = the name in the .form file), its kind and its caption, and
  can press buttons (Invoke) and set and read edits (Value).

  Windows 10+ UIA only: no MSAA (IAccessible) bridge - UIA serves MSAA clients
  itself.

  The form's window answers WM_GETOBJECT with the root element; each control
  gets an element when a client first reaches it (TControl.AutomationProvider).
  What an element reports comes from the control's Automation* methods, so a
  new component describes itself by overriding them.

  Threads: UIA calls arrive on UIA's own threads. Reads hold UILock (the
  control cannot go away meanwhile) and call no UIA function while holding it;
  actions (Invoke, SetValue, SetFocus) are queued to the UI thread. Once a
  control is destroyed its element answers ElementGone. }

interface

uses
  Win32.UI.Accessibility, Vcl.Base.Controls;

type
  { the fragment interface of the Win32 binding, under a name the unit above (which has its own copy of the COM
    interfaces, Vcl.UIAutomation) can use }
  TAutomationFragment = IRawElementProviderFragment;

  { What a control that has no Automation* methods says about itself - the layer above (Vcl.UIAProvider: the
    IAccessibleControl of the controls) installs one; Vcl.Automation sits below the window layer and cannot know it.
    A control it does not know: Applies is False and the control's own Automation* answers. }
  TAutomationBridge = class
  public
    function Applies(AControl: TControl): Boolean; virtual; abstract;
    { UIA_*ControlTypeId }
    function ControlType(AControl: TControl): Integer; virtual; abstract;
    function Name(AControl: TControl): string; virtual; abstract;
    function Enabled(AControl: TControl): Boolean; virtual; abstract;
    function CanInvoke(AControl: TControl): Boolean; virtual; abstract;
    procedure Invoke(AControl: TControl); virtual; abstract;
    function HasValue(AControl: TControl; out AValue: string): Boolean; virtual; abstract;
    function ReadOnly(AControl: TControl): Boolean; virtual; abstract;
    procedure SetValue(AControl: TControl; const AValue: string); virtual; abstract;
    function CanToggle(AControl: TControl): Boolean; virtual; abstract;
    { 0 off, 1 on, 2 indeterminate }
    function ToggleState(AControl: TControl): Integer; virtual; abstract;
    procedure Toggle(AControl: TControl); virtual; abstract;
    { A control with inner elements (tree nodes, list items, cells) or the patterns of a container (selection,
      expand and collapse, scroll, range, grid): the provider that serves them, made on first use. It is the
      layer above's own object; the element hands over the patterns and the first and last child. }
    function WantsHosted(AControl: TControl): Boolean; virtual; abstract;
    function CreateHosted(AControl: TControl): IInterface; virtual; abstract;
    procedure ReleaseHosted(const AHosted: IInterface); virtual; abstract;
    function HostedPattern(const AHosted: IInterface; APatternId: Integer; out APattern: IUnknown): Boolean;
      virtual; abstract;
    function HostedChild(const AHosted: IInterface; AFirst: Boolean): IRawElementProviderFragment; virtual; abstract;
  end;

var
  AutomationBridge: TAutomationBridge;
  { diagnostics: WM_GETOBJECT seen, root elements handed out, the last lParam }
  AutomationRequests, AutomationRootsServed, AutomationFocusCalls: Integer;
  AutomationLastObjectId: NativeInt;

{ Before the UI thread leaves its COM apartment: UIA drops every element. }
procedure AutomationShutdown;

{ The element of a control as a fragment (what the inner elements of a hosted control name as their parent);
  nil for no control. Takes UILock itself. }
function AutomationFragment(AControl: TControl): IRawElementProviderFragment;

{ The element of a control's first visible child control; nil when it has none. The inner elements of a hosted control
  come before its child controls (the tabs, then the page), so this is what follows the last of them. }
function AutomationFirstChild(AControl: TControl): IRawElementProviderFragment;

implementation

uses
  SysUtils, Classes, System.TypInfo, Types, Win32.Foundation, Win32.System.Com, Win32.System.Ole, Win32.System.Variant,
  Win32.Graphics.Gdi, Win32.UI.WindowsAndMessaging, Vcl.Base.Forms;

const
  UIA_E_ELEMENTNOTENABLED = HRESULT($80040200);
  ElementGone = HRESULT($80040201);   { UIA_E_ELEMENTNOTAVAILABLE }
  FrameworkName = 'Lumi';

type
  TElement = class;

  { the element object behind a control's AutomationProvider }
  IElement = interface
    ['{6B1E0F2A-3C4D-4E5F-9A8B-7C6D5E4F3A21}']
    function Element: TElement;
  end;

  TElement = class(TInterfacedObject, IElement, IRawElementProviderSimple, IRawElementProviderFragment)
  protected
    FControl: TControl;   // nil once the control is gone; read and cleared under UILock
    FId: Integer;
    FHosted: IInterface;  // the bridge's provider of the inner elements and container patterns (made on first use)
    function Alive(out AControl: TControl): Boolean;
    { the first or last of the control's inner elements, nil without any; called outside UILock }
    function HostedEdge(AFirst: Boolean): IRawElementProviderFragment;
  public
    constructor Create(AControl: TControl);
    function Element: TElement;
    { IRawElementProviderSimple }
    function get_ProviderOptions(out pRetVal: ProviderOptions): HRESULT; stdcall;
    function GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
    function GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: VARIANT_): HRESULT; stdcall;
    function get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall; virtual;
    { IRawElementProviderFragment }
    function Navigate(aDirection: NavigateDirection; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    function GetRuntimeId(pRetVal: PPSAFEARRAY): HRESULT; stdcall; virtual;
    function get_BoundingRectangle(out pRetVal: UiaRect): HRESULT; stdcall;
    function GetEmbeddedFragmentRoots(pRetVal: PPSAFEARRAY): HRESULT; stdcall;
    function SetFocus: HRESULT; stdcall;
    function get_FragmentRoot(out pRetVal: IRawElementProviderFragmentRoot): HRESULT; stdcall;
  end;

  { The form: the window's element, hit testing and focus. }
  TRootElement = class(TElement, IRawElementProviderFragmentRoot)
  public
    { the window's own provider: UIA merges it with this element }
    function get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall; override;
    { a fragment root takes the window's runtime id }
    function GetRuntimeId(pRetVal: PPSAFEARRAY): HRESULT; stdcall; override;
    function ElementProviderFromPoint(x: Double; y: Double; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
    function GetFocus(out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
  end;

  TInvokePattern = class(TInterfacedObject, IInvokeProvider)
    FElement: TElement;
    FKeep: IInterface;
    constructor Create(AElement: TElement);
    function Invoke: HRESULT; stdcall;
  end;

  TTogglePattern = class(TInterfacedObject, IToggleProvider)
    FElement: TElement;
    FKeep: IInterface;
    constructor Create(AElement: TElement);
    function Toggle: HRESULT; stdcall;
    function get_ToggleState(out pRetVal: ToggleState): HRESULT; stdcall;
  end;

  TValuePattern = class(TInterfacedObject, IValueProvider)
    FElement: TElement;
    FKeep: IInterface;
    constructor Create(AElement: TElement);
    function SetValue(aVal: PWSTR): HRESULT; stdcall;
    function get_Value(out pRetVal: BSTR): HRESULT; stdcall;
    function get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
  end;

var
  GNextId: Integer;

{ ---- VARIANT, by its x64 layout: vt at 0, the value at 8 ---- }

procedure VarClear(out V: VARIANT_);
begin
  FillChar(V, SizeOf(V), 0);
end;

procedure VarStr(out V: VARIANT_; const S: string);
begin
  VarClear(V);
  PWord(@V)^ := Word(VT_BSTR);
  PPointer(PByte(@V) + 8)^ := SysAllocString(PWideChar(UnicodeString(S)));
end;

procedure VarInt(out V: VARIANT_; I: Integer);
begin
  VarClear(V);
  PWord(@V)^ := Word(VT_I4);
  PInteger(PByte(@V) + 8)^ := I;
end;

procedure VarBool(out V: VARIANT_; B: Boolean);
begin
  VarClear(V);
  PWord(@V)^ := Word(VT_BOOL);
  if B then PSmallInt(PByte(@V) + 8)^ := -1 else PSmallInt(PByte(@V) + 8)^ := 0;
end;

{ ---- elements ---- }

function TopWindow(AControl: TControl): TWinControl;
begin
  while Assigned(AControl.Parent) do
    AControl := AControl.Parent;
  if AControl is TWinControl then Result := TWinControl(AControl) else Result := nil;
end;

{ The element of a control, made on first use. Caller holds UILock. }
function ElementOf(AControl: TControl): TElement;
begin
  var IsWindow := (AControl is TWinControl) and not Assigned(AControl.Parent);
  { a drop-down shown inside a window one time and in a window of its own the next: another kind of element }
  if Assigned(AControl.AutomationProvider) then
  begin
    var Known := (AControl.AutomationProvider as IElement).Element;
    if (Known is TRootElement) <> IsWindow then
    begin
      Known.FControl := nil;
      AControl.AutomationProvider := nil;
    end;
  end;
  if not Assigned(AControl.AutomationProvider) then
  begin
    if IsWindow then
      AControl.AutomationProvider := TRootElement.Create(AControl) as IRawElementProviderSimple
    else
      AControl.AutomationProvider := TElement.Create(AControl) as IRawElementProviderSimple;
  end;
  Result := (AControl.AutomationProvider as IElement).Element;
end;

function Fragment(AControl: TControl): IRawElementProviderFragment;
begin
  if Assigned(AControl) then
    Result := ElementOf(AControl) as IRawElementProviderFragment
  else
    Result := nil;
end;

function AutomationFragment(AControl: TControl): IRawElementProviderFragment;
begin
  UILock;
  try
    Result := Fragment(AControl);
  finally
    UIUnlock;
  end;
end;

{ What is under AParent in the tree: its child controls, then what is shown over them inside its window (a drop-down's
  list, a menu, a dialog - TWinControl.AddOverlay). A hint or a drag mark, which the mouse goes through, is not. }
function TreeChildCount(AParent: TControl): Integer;
begin
  Result := AParent.ChildCount;
  if AParent is TWinControl then
    Inc(Result, TWinControl(AParent).OverlayCount);
end;

{ the child at AIndex when a client may see it, else nil }
function TreeChild(AParent: TControl; AIndex: Integer): TControl;
begin
  var OverlayIndex := AIndex - AParent.ChildCount;
  if OverlayIndex < 0 then
    Result := AParent.Children[AIndex]
  else
  begin
    Result := TWinControl(AParent).OverlayItem(OverlayIndex);
    if not Result.OverlayHitTest then
      Exit(nil);
  end;
  if not Result.Visible then
    Result := nil;
end;

function VisibleChild(AParent: TControl; AFirst: Boolean): TControl;
begin
  Result := nil;
  if AFirst then
  begin
    for var I := 0 to TreeChildCount(AParent) - 1 do
    begin
      Result := TreeChild(AParent, I);
      if Assigned(Result) then
        Exit;
    end;
  end
  else
    for var I := TreeChildCount(AParent) - 1 downto 0 do
    begin
      Result := TreeChild(AParent, I);
      if Assigned(Result) then
        Exit;
    end;
end;

function AutomationFirstChild(AControl: TControl): IRawElementProviderFragment;
begin
  UILock;
  try
    Result := Fragment(VisibleChild(AControl, True));
  finally
    UIUnlock;
  end;
end;

function ControlTypeOf(AKind: TAutomationKind): Integer;
begin
  case AKind of
    akPane: Result := UIA_PaneControlTypeId;
    akText: Result := UIA_TextControlTypeId;
    akButton: Result := UIA_ButtonControlTypeId;
    akEdit: Result := UIA_EditControlTypeId;
    akDataGrid: Result := UIA_DataGridControlTypeId;
    akWindow: Result := UIA_WindowControlTypeId;
    akTitleBar: Result := UIA_TitleBarControlTypeId;
    akImage: Result := UIA_ImageControlTypeId;
    akGroup: Result := UIA_GroupControlTypeId;
    akList: Result := UIA_ListControlTypeId;
    akDocument: Result := UIA_DocumentControlTypeId;
    akScrollBar: Result := UIA_ScrollBarControlTypeId;
    akSeparator, akDecoration: Result := UIA_SeparatorControlTypeId;
  else
    Result := UIA_CustomControlTypeId;
  end;
end;

{ ---- what a control says about itself: its Automation* methods, or the IAccessibleControl the SC controls
  implement (role, name, value, patterns) - the control types an older control has no Automation* for ---- }

function Bridged(AControl: TControl): Boolean;
begin
  Result := Assigned(AutomationBridge) and AutomationBridge.Applies(AControl);
end;

function ElementControlType(AControl: TControl): Integer;
begin
  if (AControl.AutomationKind = akCustom) and Bridged(AControl) then
    Result := AutomationBridge.ControlType(AControl)
  else
    Result := ControlTypeOf(AControl.AutomationKind);
end;

function ElementName(AControl: TControl): string;
begin
  Result := AControl.AutomationName;
  if (Result = '') and Bridged(AControl) then
    Result := AutomationBridge.Name(AControl);
  // a picture has no caption: its hint says what it shows
  if (Result = '') and (AControl.AutomationKind = akImage) then
    Result := AControl.Hint;
end;

function ElementEnabled(AControl: TControl): Boolean;
begin
  Result := not Bridged(AControl) or AutomationBridge.Enabled(AControl);
end;

function ElementCanInvoke(AControl: TControl): Boolean;
begin
  Result := AControl.AutomationCanInvoke or (Bridged(AControl) and AutomationBridge.CanInvoke(AControl));
end;

procedure ElementInvoke(AControl: TControl);
begin
  if AControl.AutomationCanInvoke then
    AControl.AutomationInvoke
  else if Bridged(AControl) then
    AutomationBridge.Invoke(AControl);
end;

function ElementValue(AControl: TControl; out AValue: string): Boolean;
begin
  Result := AControl.AutomationValue(AValue);
  if not Result and Bridged(AControl) then
    Result := AutomationBridge.HasValue(AControl, AValue);
end;

function ElementReadOnly(AControl: TControl): Boolean;
var
  Dummy: string;
begin
  if AControl.AutomationValue(Dummy) then
    Result := AControl.AutomationReadOnly
  else if Bridged(AControl) then
    Result := AutomationBridge.ReadOnly(AControl)
  else
    Result := True;
end;

procedure ElementSetValue(AControl: TControl; const AValue: string);
var
  Dummy: string;
begin
  if AControl.AutomationValue(Dummy) then
    AControl.SetAutomationValue(AValue)
  else if Bridged(AControl) then
    AutomationBridge.SetValue(AControl, AValue);
end;

constructor TElement.Create(AControl: TControl);
begin
  inherited Create;
  FControl := AControl;
  FId := AtomicIncrement(GNextId);
end;

function TElement.Element: TElement;
begin
  Result := Self;
end;

function TElement.Alive(out AControl: TControl): Boolean;
begin
  AControl := FControl;
  Result := Assigned(AControl);
end;

function TElement.get_ProviderOptions(out pRetVal: ProviderOptions): HRESULT; stdcall;
begin
  { calls arrive on the UI thread (its COM apartment), as with WPF and WinForms }
  pRetVal := ProviderOptions(Cardinal(ProviderOptions_ServerSideProvider) or Cardinal(ProviderOptions_UseComThreading));
  Result := S_OK;
end;

function TElement.GetPatternProvider(patternId: UIA_PATTERN_ID; out pRetVal: IUnknown): HRESULT; stdcall;
var
  C: TControl;
  V: string;
  Hosted: IInterface;
begin
  Hosted := nil;
  Pointer(pRetVal) := nil;
  UILock;
  try
    if not Alive(C) then
      Exit(ElementGone);
    if (patternId = UIA_InvokePatternId) and ElementCanInvoke(C) then
      pRetVal := TInvokePattern.Create(Self) as IInvokeProvider
    else if (patternId = UIA_ValuePatternId) and ElementValue(C, V) then
      pRetVal := TValuePattern.Create(Self) as IValueProvider
    else if (patternId = UIA_TogglePatternId) and Bridged(C) and AutomationBridge.CanToggle(C) then
      pRetVal := TTogglePattern.Create(Self) as IToggleProvider
    else if Bridged(C) and AutomationBridge.WantsHosted(C) then
    begin
      if FHosted = nil then
        FHosted := AutomationBridge.CreateHosted(C);
      Hosted := FHosted;
    end;
  finally
    UIUnlock;
  end;
  { the container patterns come from the hosted provider, outside the lock: it may ask the UI thread }
  if (Hosted <> nil) and not AutomationBridge.HostedPattern(Hosted, patternId, pRetVal) then
    Pointer(pRetVal) := nil;
  Result := S_OK;
end;

{ The id a client finds the control by: its name; a control made in code has none, so its class and its place among
  the same class's siblings (Button_2): stable while the layout is. }
function ElementId(AControl: TControl): string;
var
  I, Place: Integer;
  Parent: TControl;
begin
  Result := AControl.Name;
  if Result <> '' then
    Exit;
  Result := string(AControl.ClassName);
  if (Result <> '') and (Result[1] = 'T') then
    Delete(Result, 1, 1);
  Parent := AControl.Parent;
  if Parent = nil then
    Exit;
  Place := 0;
  for I := 0 to Parent.ChildCount - 1 do
  begin
    if Parent.Children[I] = AControl then
      Break;
    if Parent.Children[I].ClassType = AControl.ClassType then
      Inc(Place);
  end;
  Result := Result + '_' + IntToStr(Place + 1);
end;

function TElement.GetPropertyValue(propertyId: UIA_PROPERTY_ID; out pRetVal: VARIANT_): HRESULT; stdcall;
var
  C: TControl;
begin
  VarClear(pRetVal);
  UILock;
  try
    if not Alive(C) then
      Exit(ElementGone);
    case propertyId of
      UIA_ControlTypePropertyId: VarInt(pRetVal, ElementControlType(C));
      UIA_NamePropertyId: if ElementName(C) <> '' then VarStr(pRetVal, ElementName(C));
      UIA_AutomationIdPropertyId: VarStr(pRetVal, ElementId(C));
      UIA_ClassNamePropertyId: VarStr(pRetVal, string(C.ClassName));
      UIA_FrameworkIdPropertyId: VarStr(pRetVal, FrameworkName);
      UIA_HelpTextPropertyId: if C.Hint <> '' then VarStr(pRetVal, C.Hint);
      UIA_IsEnabledPropertyId: VarBool(pRetVal, C.Enabled and ElementEnabled(C));
      UIA_IsKeyboardFocusablePropertyId: VarBool(pRetVal, C.TabStop and C.CanFocus);
      UIA_HasKeyboardFocusPropertyId: VarBool(pRetVal, C.Focused);
      UIA_IsControlElementPropertyId: VarBool(pRetVal, C.AutomationKind <> akDecoration);
      UIA_IsContentElementPropertyId: VarBool(pRetVal, C.AutomationKind <> akDecoration);
      UIA_IsOffscreenPropertyId: VarBool(pRetVal, not C.Visible);
      UIA_IsRequiredForFormPropertyId:
        { an input's Required; a label's only asks for the mark to be drawn }
        if ElementControlType(C) <> UIA_TextControlTypeId then
        begin
          var Info := GetPropInfo(C, 'Required');
          VarBool(pRetVal, Assigned(Info) and (Info^.PropType^.Kind = tkBool) and (GetOrdProp(C, Info) <> 0));
        end;
    end;
  finally
    UIUnlock;
  end;
  Result := S_OK;
end;

function TElement.get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
begin
  Pointer(pRetVal) := nil;
  Result := S_OK;
end;

function TElement.HostedEdge(AFirst: Boolean): IRawElementProviderFragment;
var
  C: TControl;
begin
  Result := nil;
  var Hosted: IInterface := nil;
  UILock;
  try
    if Alive(C) and Bridged(C) and AutomationBridge.WantsHosted(C) then
    begin
      if FHosted = nil then
        FHosted := AutomationBridge.CreateHosted(C);
      Hosted := FHosted;
    end;
  finally
    UIUnlock;
  end;
  { outside the lock: the inner elements ask the UI thread }
  if Hosted <> nil then
    Result := AutomationBridge.HostedChild(Hosted, AFirst);
end;

{ The children of an element: the control's inner elements (tabs, list items, cells), then its visible child controls. }
function TElement.Navigate(aDirection: NavigateDirection; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;

  function Sibling(C: TControl; AStep: Integer): TControl;
  var
    P: TControl;
    I: Integer;
  begin
    Result := nil;
    P := C.Parent;
    if not Assigned(P) then
      Exit;
    I := 0;
    if (P is TWinControl) and TWinControl(P).IsOverlay(C) then
    begin
      I := P.ChildCount;
      while (I < TreeChildCount(P)) and (TWinControl(P).OverlayItem(I - P.ChildCount) <> C) do Inc(I);
    end
    else
      while (I < P.ChildCount) and (P.Children[I] <> C) do Inc(I);
    Inc(I, AStep);
    while (I >= 0) and (I < TreeChildCount(P)) do
    begin
      Result := TreeChild(P, I);
      if Assigned(Result) then Exit;
      Inc(I, AStep);
    end;
  end;

var
  C, T: TControl;
begin
  Pointer(pRetVal) := nil;
  if aDirection = NavigateDirection_FirstChild then
  begin
    pRetVal := HostedEdge(True);
    if Assigned(pRetVal) then
      Exit(S_OK);
  end;
  { the element whose inner elements come before this place: the control itself, or this one's parent }
  var Before: IElement := nil;
  UILock;
  try
    if not Alive(C) then
      Exit(ElementGone);
    T := nil;
    case aDirection of
      NavigateDirection_Parent: T := C.Parent;
      NavigateDirection_NextSibling: T := Sibling(C, 1);
      NavigateDirection_PreviousSibling: T := Sibling(C, -1);
      NavigateDirection_FirstChild: T := VisibleChild(C, True);
      NavigateDirection_LastChild: T := VisibleChild(C, False);
    end;
    pRetVal := Fragment(T);
    if T = nil then
      case aDirection of
        NavigateDirection_LastChild: Before := Self;
        NavigateDirection_PreviousSibling: if Assigned(C.Parent) then Before := Fragment(C.Parent) as IElement;
      end;
  finally
    UIUnlock;
  end;
  if Before <> nil then
    pRetVal := Before.Element.HostedEdge(False);
  Result := S_OK;
end;

function TElement.GetRuntimeId(pRetVal: PPSAFEARRAY): HRESULT; stdcall;
var
  A: PSAFEARRAY;
  I, V: Integer;
begin
  pRetVal^ := nil;
  A := SafeArrayCreateVector(VT_I4, 0, 2);
  if A = nil then
    Exit(E_OUTOFMEMORY);
  I := 0; V := UiaAppendRuntimeId;
  SafeArrayPutElement(A^, @I, @V);
  I := 1; V := FId;
  SafeArrayPutElement(A^, @I, @V);
  pRetVal^ := A;
  Result := S_OK;
end;

function TElement.get_BoundingRectangle(out pRetVal: UiaRect): HRESULT; stdcall;
var
  C: TControl;
  W: TWinControl;
  X, Y, S: Single;
  P: TPoint;
  H: HWND;
begin
  FillChar(pRetVal, SizeOf(pRetVal), 0);
  UILock;
  try
    if not Alive(C) then
      Exit(ElementGone);
    W := TopWindow(C);
    if not Assigned(W) or (W.Handle = 0) then
      Exit(S_OK);
    C.WindowOrigin(X, Y);
    S := W.Scale;
    H := W.Handle;
    pRetVal.width := C.Width * S;
    pRetVal.height := C.Height * S;
  finally
    UIUnlock;
  end;
  P := Point(0, 0);
  ClientToScreen(H, P);
  pRetVal.left := P.X + X * S;
  pRetVal.top := P.Y + Y * S;
  Result := S_OK;
end;

function TElement.GetEmbeddedFragmentRoots(pRetVal: PPSAFEARRAY): HRESULT; stdcall;
begin
  pRetVal^ := nil;
  Result := S_OK;
end;

function TElement.SetFocus: HRESULT; stdcall;
var
  Keep: IInterface;
  E: TElement;
begin
  AtomicIncrement(AutomationFocusCalls);
  Keep := Self as IRawElementProviderSimple;
  E := Self;
  Queue(procedure
    begin
      UILock;
      try
        if Assigned(E.FControl) and E.FControl.TabStop and E.FControl.CanFocus then
          E.FControl.SetFocus;
      finally
        UIUnlock;
      end;
      Keep := nil;
    end);
  Result := S_OK;
end;

function TElement.get_FragmentRoot(out pRetVal: IRawElementProviderFragmentRoot): HRESULT; stdcall;
var
  C: TControl;
  W: TWinControl;
begin
  Pointer(pRetVal) := nil;
  UILock;
  try
    if not Alive(C) then
      Exit(ElementGone);
    W := TopWindow(C);
    if Assigned(W) then
      pRetVal := ElementOf(W) as IRawElementProviderFragmentRoot;
  finally
    UIUnlock;
  end;
  Result := S_OK;
end;

{ ---- the form ---- }

function TRootElement.get_HostRawElementProvider(out pRetVal: IRawElementProviderSimple): HRESULT; stdcall;
var
  C: TControl;
  H: HWND;
begin
  Pointer(pRetVal) := nil;
  UILock;
  try
    if not Alive(C) then
      Exit(ElementGone);
    H := TWinControl(C).Handle;
  finally
    UIUnlock;
  end;
  Result := UiaHostProviderFromHwnd(H, pRetVal);
end;

function TRootElement.GetRuntimeId(pRetVal: PPSAFEARRAY): HRESULT; stdcall;
begin
  pRetVal^ := nil;
  Result := S_OK;
end;

function TRootElement.ElementProviderFromPoint(x: Double; y: Double; out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
var
  C: TControl;
  W: TWinControl;
  P: TPoint;
  H: HWND;
  S: Single;
begin
  Pointer(pRetVal) := nil;
  UILock;
  try
    if not Alive(C) then
      Exit(ElementGone);
    W := TWinControl(C);
    H := W.Handle;
    S := W.Scale;
  finally
    UIUnlock;
  end;
  P := Point(Round(x), Round(y));
  ScreenToClient(H, P);
  UILock;
  try
    if not Alive(C) then
      Exit(ElementGone);
    pRetVal := Fragment(C.ControlAt(P.X / S, P.Y / S));
  finally
    UIUnlock;
  end;
  Result := S_OK;
end;

function TRootElement.GetFocus(out pRetVal: IRawElementProviderFragment): HRESULT; stdcall;
var
  C: TControl;
begin
  Pointer(pRetVal) := nil;
  UILock;
  try
    if not Alive(C) then
      Exit(ElementGone);
    pRetVal := Fragment(TWinControl(C).FocusedControl);
  finally
    UIUnlock;
  end;
  Result := S_OK;
end;

{ ---- patterns ---- }

constructor TInvokePattern.Create(AElement: TElement);
begin
  inherited Create;
  FElement := AElement;
  FKeep := AElement as IRawElementProviderSimple;
end;

function TInvokePattern.Invoke: HRESULT; stdcall;
var
  C: TControl;
  E: TElement;
  Keep: IInterface;
begin
  UILock;
  try
    if not FElement.Alive(C) then
      Exit(ElementGone);
    if not C.Enabled then
      Exit(UIA_E_ELEMENTNOTENABLED);
  finally
    UIUnlock;
  end;
  { asynchronous, as UIA expects: the client is not blocked by the handler }
  E := FElement;
  Keep := FKeep;
  Queue(procedure
    begin
      if Assigned(E.FControl) and E.FControl.Enabled then
      begin
        if UiaClientsAreListening then
          UiaRaiseAutomationEvent(Keep as IRawElementProviderSimple, UIA_Invoke_InvokedEventId);
        ElementInvoke(E.FControl);
      end;
      Keep := nil;
    end);
  Result := S_OK;
end;

constructor TValuePattern.Create(AElement: TElement);
begin
  inherited Create;
  FElement := AElement;
  FKeep := AElement as IRawElementProviderSimple;
end;

constructor TTogglePattern.Create(AElement: TElement);
begin
  inherited Create;
  FElement := AElement;
  FKeep := AElement as IRawElementProviderSimple;
end;

function TTogglePattern.Toggle: HRESULT; stdcall;
var
  C: TControl;
  E: TElement;
  Keep: IInterface;
begin
  UILock;
  try
    if not FElement.Alive(C) then
      Exit(ElementGone);
    if not C.Enabled then
      Exit(UIA_E_ELEMENTNOTENABLED);
  finally
    UIUnlock;
  end;
  E := FElement;
  Keep := FKeep;
  Queue(procedure
    begin
      if Assigned(E.FControl) and E.FControl.Enabled and Bridged(E.FControl) then
        AutomationBridge.Toggle(E.FControl);
      Keep := nil;
    end);
  Result := S_OK;
end;

function TTogglePattern.get_ToggleState(out pRetVal: ToggleState): HRESULT; stdcall;
var
  C: TControl;
begin
  pRetVal := ToggleState_Off;
  UILock;
  try
    if not FElement.Alive(C) then
      Exit(ElementGone);
    if Bridged(C) then
      pRetVal := ToggleState(AutomationBridge.ToggleState(C));
  finally
    UIUnlock;
  end;
  Result := S_OK;
end;

function TValuePattern.SetValue(aVal: PWSTR): HRESULT; stdcall;
var
  C: TControl;
  E: TElement;
  Keep: IInterface;
  S: string;
begin
  UILock;
  try
    if not FElement.Alive(C) then
      Exit(ElementGone);
    if not C.Enabled then
      Exit(UIA_E_ELEMENTNOTENABLED);
    if ElementReadOnly(C) then
      Exit(E_ACCESSDENIED);
  finally
    UIUnlock;
  end;
  S := string(UnicodeString(aVal));
  E := FElement;
  Keep := FKeep;
  Queue(procedure
    begin
      if Assigned(E.FControl) then
        ElementSetValue(E.FControl, S);
      Keep := nil;
    end);
  Result := S_OK;
end;

function TValuePattern.get_Value(out pRetVal: BSTR): HRESULT; stdcall;
var
  C: TControl;
  V: string;
begin
  Pointer(pRetVal) := nil;
  UILock;
  try
    if not FElement.Alive(C) then
      Exit(ElementGone);
    ElementValue(C, V);
  finally
    UIUnlock;
  end;
  pRetVal := SysAllocString(PWideChar(UnicodeString(V)));
  Result := S_OK;
end;

function TValuePattern.get_IsReadOnly(out pRetVal: BOOL): HRESULT; stdcall;
var
  C: TControl;
begin
  UILock;
  try
    if not FElement.Alive(C) then
      Exit(ElementGone);
    pRetVal := ElementReadOnly(C);
  finally
    UIUnlock;
  end;
  Result := S_OK;
end;

procedure AutomationShutdown;
begin
  AutomationGetObject := nil;
  AutomationNotify := nil;
  UiaDisconnectAllProviders;
end;

{ ---- hooks ---- }

function AnswerGetObject(AWindow: TWinControl; AWParam: WPARAM; ALParam: LPARAM; out AResult: LRESULT): Boolean;
var
  Root: IRawElementProviderSimple;
begin
  AResult := 0;
  AtomicIncrement(AutomationRequests);
  AutomationLastObjectId := ALParam;
  Result := Int32(ALParam) = Int32(UiaRootObjectId);
  if not Result then
    Exit;
  UILock;
  try
    Root := ElementOf(AWindow) as IRawElementProviderSimple;
  finally
    UIUnlock;
  end;
  AResult := UiaReturnRawElementProvider(AWindow.Handle, AWParam, ALParam, Root);
  AtomicIncrement(AutomationRootsServed);
end;

procedure Notify(AControl: TControl; AWhat: Integer);
var
  P: IRawElementProviderSimple;
  E: TElement;
  Old, New: VARIANT_;
  V: string;
begin
  case AWhat of
    anGone:
      begin
        { the caller (TControl.Destroy) holds UILock: cut the link now, tell UIA later }
        if not Assigned(AControl.AutomationProvider) then
          Exit;
        P := AControl.AutomationProvider as IRawElementProviderSimple;
        E := (P as IElement).Element;
        E.FControl := nil;
        if (E.FHosted <> nil) and Assigned(AutomationBridge) then
          AutomationBridge.ReleaseHosted(E.FHosted);
        E.FHosted := nil;
        if GetCurrentThreadId = MainThreadID then
          UiaDisconnectProvider(P)
        else
          try
            Queue(procedure begin UiaDisconnectProvider(P); P := nil; end);
          except
            { no window left to run it on: the process is ending }
          end;
      end;
    anFocus:
      if UiaClientsAreListening then
      begin
        UILock;
        try
          P := ElementOf(AControl) as IRawElementProviderSimple;
        finally
          UIUnlock;
        end;
        UiaRaiseAutomationEvent(P, UIA_AutomationFocusChangedEventId);
      end;
    anValue:
      if UiaClientsAreListening and Assigned(AControl.AutomationProvider) then
      begin
        P := AControl.AutomationProvider as IRawElementProviderSimple;
        ElementValue(AControl, V);
        VarClear(Old);
        VarStr(New, V);
        UiaRaiseAutomationPropertyChangedEvent(P, UIA_ValueValuePropertyId, Old, New);
        SysFreeString(PPointer(PByte(@New) + 8)^);
      end;
  end;
end;

initialization
  AutomationGetObject := AnswerGetObject;
  AutomationNotify := Notify;

finalization
  AutomationGetObject := nil;
  AutomationNotify := nil;

end.
