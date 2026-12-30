unit IdeProgramDriver;

{ A running program looked at and driven from outside, for the open API's app.* commands (IdeAgentApi): its windows, a
  window's controls (UI Automation: what a screen reader sees; in a lumi program a control's id is its name in the .form
  file), a control pressed or given a text, a window's picture. Neither the mouse nor the keyboard is used and no window
  comes to the front.

  What goes through UI Automation waits for the program: called on a thread of its own, never on the UI thread. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Json;
{$ENDREGION}

type
  TProgramWindow = record
    Handle: NativeUInt;
    Title, WindowClass: string;
    { False: a dialog of the program is open over it }
    IsEnabled: Boolean;
    Left, Top, Width, Height: Integer;
  end;

  { the control an action is for: its Reference (the "ref" ListControls gave), or its id or name as they are, case ignored;
    ControlType '' any }
  TWantedControl = record
    Reference, Name, ControlType: string;
  end;

{ the program's windows on this desktop that are shown, the front one first }
function ProgramWindows(AProcessId: Cardinal): TArray<TProgramWindow>;
{ it has not taken a message for some seconds }
function IsWindowHung(AWindow: NativeUInt): Boolean;
{ asks each window of the program to close, as its close button does }
procedure CloseProgramWindows(AProcessId: Cardinal);

(* the window's controls as {"controls": [{ref, id, name, type, value, checked, enabled, focused, visible, bounds, depth}],
  "more": Boolean}: no more than ALimit; AContains: only those with it in the id, the name or the value *)
function ListControls(AWindow: NativeUInt; const AContains: string; ALimit: Integer): TJsonObject;
{ presses the control: what was done - invoke, select, toggle, expand, collapse or mouse (a click sent to its window) }
function PressControl(AWindow: NativeUInt; const AWanted: TWantedControl): string;
{ gives the control a text in place of what it has: the text it has then }
function SetControlText(AWindow: NativeUInt; const AWanted: TWantedControl; const AText: string): string;

{ the window as it is, covered or not, as a PNG file }
procedure CaptureWindow(AWindow: NativeUInt; const AFileName: string; out AWidth, AHeight: Integer);

implementation

{$REGION 'uses'}
uses
  System.Classes, System.Types, System.IOUtils, Win32.Foundation, Win32.Graphics.Gdi, Win32.Storage.Xps, Win32.System.Com,
  Win32.System.Ole, Win32.UI.Accessibility, Win32.UI.WindowsAndMessaging, Vcl.Direct2D;
{$ENDREGION}

const
  AutomationClass: TGUID = '{E22AD333-B25F-460C-83D0-0581107395C9}';
  { a program that does not answer }
  AnswerTimeout = 5000;
  { a grid of thousands of rows: looked through this far }
  MaxVisited = 5000;
  WholeWindow = 2;   { PW_RENDERFULLCONTENT: what Direct2D draws too }
  LeftButtonDown = $0201;
  LeftButtonUp = $0202;
  CloseMessage = $0010;

  { from UIA_ButtonControlTypeId on }
  TypeNames: array[0..40] of string = ('button', 'calendar', 'checkbox', 'combobox', 'edit', 'hyperlink', 'image', 'listitem',
    'list', 'menu', 'menubar', 'menuitem', 'progressbar', 'radiobutton', 'scrollbar', 'slider', 'spinner', 'statusbar', 'tab',
    'tabitem', 'text', 'toolbar', 'tooltip', 'tree', 'treeitem', 'custom', 'group', 'thumb', 'datagrid', 'dataitem', 'document',
    'splitbutton', 'window', 'pane', 'header', 'headeritem', 'table', 'titlebar', 'separator', 'semanticzoom', 'appbar');

type
  { called for each control, a parent before its children; False ends the walk }
  TVisitControl = reference to function(const AElement: IUIAutomationElement; ADepth: Integer): Boolean;

  { UI Automation for as long as it is asked, on the calling thread }
  TAutomationClient = class
  private
    FAutomation: IUIAutomation;
    FWalker: IUIAutomationTreeWalker;
    FRoot: IUIAutomationElement;
    FWindow: NativeUInt;
    FVisited: Integer;
    FMustUninitialize: Boolean;
    function VisitBelow(const AParent: IUIAutomationElement; ADepth: Integer; const AVisit: TVisitControl): Boolean;
  public
    constructor Create(AWindow: NativeUInt);
    destructor Destroy; override;
    procedure Visit(const AVisit: TVisitControl);
    function Reference(const AElement: IUIAutomationElement): string;
    function Find(const AWanted: TWantedControl): IUIAutomationElement;
    procedure ClickInWindow(const AElement: IUIAutomationElement);
  end;

{ ---- windows ---- }

type
  TWindowSearch = record
    ProcessId: Cardinal;
    Found: TArray<NativeUInt>;
  end;
  PWindowSearch = ^TWindowSearch;

function CollectWindow(AWindow: HWND; AData: LPARAM): BOOL; stdcall;
begin
  Result := True;
  var Search := PWindowSearch(AData);
  var ProcessId: Cardinal := 0;
  GetWindowThreadProcessId(AWindow, @ProcessId);
  if (ProcessId = Search.ProcessId) and IsWindowVisible(AWindow) then
    Search.Found := Search.Found + [NativeUInt(AWindow)];
end;

function ProgramWindows(AProcessId: Cardinal): TArray<TProgramWindow>;
begin
  Result := nil;
  var Search: TWindowSearch;
  Search.ProcessId := AProcessId;
  Search.Found := nil;
  EnumWindows(@CollectWindow, LPARAM(@Search));
  for var Handle in Search.Found do
  begin
    var Bounds: TRect;
    if not GetWindowRect(HWND(Handle), Bounds) or (Bounds.Width <= 0) or (Bounds.Height <= 0) then
      Continue;
    var Window: TProgramWindow;
    Window.Handle := Handle;
    Window.IsEnabled := IsWindowEnabled(HWND(Handle));
    Window.Left := Bounds.Left;
    Window.Top := Bounds.Top;
    Window.Width := Bounds.Width;
    Window.Height := Bounds.Height;
    var Buffer: array[0..511] of WideChar;
    { the title Windows keeps: asked of the program itself, a hung one would not answer }
    Window.Title := if InternalGetWindowText(HWND(Handle), @Buffer[0], Length(Buffer)) > 0 then string(PWideChar(@Buffer[0])) else '';
    Window.WindowClass := if GetClassNameW(HWND(Handle), @Buffer[0], Length(Buffer)) > 0 then string(PWideChar(@Buffer[0])) else '';
    Result := Result + [Window];
  end;
end;

function IsWindowHung(AWindow: NativeUInt): Boolean;
begin
  Result := IsHungAppWindow(HWND(AWindow));
end;

procedure CloseProgramWindows(AProcessId: Cardinal);
begin
  for var Window in ProgramWindows(AProcessId) do
    PostMessageW(HWND(Window.Handle), CloseMessage, 0, 0);
end;

{ ---- UI Automation ---- }

procedure Check(AResult: HRESULT; const AWhat: string);
begin
  if AResult < 0 then
    raise Exception.CreateFmt('%s: $%.8x', [AWhat, Cardinal(AResult)]);
end;

{ a text UI Automation gave, freed }
function TakeText(AText: BSTR): string;
begin
  Result := string(PWideChar(AText));
  SysFreeString(AText);
end;

function IdOf(const AElement: IUIAutomationElement): string;
begin
  var Text: BSTR := nil;
  AElement.get_CurrentAutomationId(Text);
  Result := TakeText(Text);
end;

function NameOf(const AElement: IUIAutomationElement): string;
begin
  var Text: BSTR := nil;
  AElement.get_CurrentName(Text);
  Result := TakeText(Text);
end;

function TypeOf_(const AElement: IUIAutomationElement): string;
begin
  var Kind: UIA_CONTROLTYPE_ID := 0;
  AElement.get_CurrentControlType(Kind);
  var Index := Integer(Kind) - Integer(UIA_ButtonControlTypeId);
  Result := if (Index >= 0) and (Index <= High(TypeNames)) then TypeNames[Index] else 'custom';
end;

function IsPassword(const AElement: IUIAutomationElement): Boolean;
begin
  var Holds: BOOL := False;
  AElement.get_CurrentIsPassword(Holds);
  Result := Holds;
end;

function ValuePatternOf(const AElement: IUIAutomationElement): IUIAutomationValuePattern;
begin
  Result := nil;
  if AElement.GetCurrentPatternAs(UIA_ValuePatternId, IUIAutomationValuePattern, Result) < 0 then
    Result := nil;
end;

function TogglePatternOf(const AElement: IUIAutomationElement): IUIAutomationTogglePattern;
begin
  Result := nil;
  if AElement.GetCurrentPatternAs(UIA_TogglePatternId, IUIAutomationTogglePattern, Result) < 0 then
    Result := nil;
end;

function SelectionPatternOf(const AElement: IUIAutomationElement): IUIAutomationSelectionItemPattern;
begin
  Result := nil;
  if AElement.GetCurrentPatternAs(UIA_SelectionItemPatternId, IUIAutomationSelectionItemPattern, Result) < 0 then
    Result := nil;
end;

function ValueOf(const APattern: IUIAutomationValuePattern): string;
begin
  var Text: BSTR := nil;
  APattern.get_CurrentValue(Text);
  Result := TakeText(Text);
end;

constructor TAutomationClient.Create(AWindow: NativeUInt);
begin
  inherited Create;
  FWindow := AWindow;
  FMustUninitialize := CoInitializeEx(nil, COINIT_MULTITHREADED) >= 0;
  Check(CoCreateInstance(AutomationClass, nil, CLSCTX_INPROC_SERVER, IUIAutomation, FAutomation), 'UI Automation');
  var Timed: IUIAutomation2;
  if Supports(FAutomation, IUIAutomation2, Timed) then
  begin
    Timed.put_AutoSetFocus(False);
    Timed.put_ConnectionTimeout(AnswerTimeout);
    Timed.put_TransactionTimeout(AnswerTimeout);
  end;
  Check(FAutomation.get_ControlViewWalker(FWalker), 'UI Automation');
  Check(FAutomation.ElementFromHandle(HWND(AWindow), FRoot), 'the window does not answer');
end;

destructor TAutomationClient.Destroy;
begin
  FRoot := nil;
  FWalker := nil;
  FAutomation := nil;
  if FMustUninitialize then
    CoUninitialize;
  inherited;
end;

function TAutomationClient.VisitBelow(const AParent: IUIAutomationElement; ADepth: Integer; const AVisit: TVisitControl): Boolean;
begin
  Result := True;
  var Child: IUIAutomationElement := nil;
  if FWalker.GetFirstChildElement(AParent, Child) < 0 then
    Exit;
  while Assigned(Child) do
  begin
    Inc(FVisited);
    if (FVisited > MaxVisited) or not AVisit(Child, ADepth) or not VisitBelow(Child, ADepth + 1, AVisit) then
      Exit(False);
    var Next: IUIAutomationElement := nil;
    if FWalker.GetNextSiblingElement(Child, Next) < 0 then
      Exit;
    Child := Next;
  end;
end;

procedure TAutomationClient.Visit(const AVisit: TVisitControl);
begin
  FVisited := 0;
  VisitBelow(FRoot, 0, AVisit);
end;

{ the element's runtime id: the same one as long as it is there, whatever comes before it }
function TAutomationClient.Reference(const AElement: IUIAutomationElement): string;
begin
  Result := '';
  var Numbers: PSAFEARRAY := nil;
  if (AElement.GetRuntimeId(@Numbers) < 0) or (Numbers = nil) then
    Exit;
  try
    var Native: PInteger := nil;
    var Count := 0;
    if FAutomation.IntSafeArrayToNativeArray(Numbers, @Native, Count) < 0 then
      Exit;
    try
      for var I := 0 to Count - 1 do
        Result := Result + (if I > 0 then '.' else '') + IntToStr(PInteger(PByte(Native) + I * SizeOf(Integer))^);
    finally
      CoTaskMemFree(Native);
    end;
  finally
    SafeArrayDestroy(Numbers^);
  end;
end;

function TAutomationClient.Find(const AWanted: TWantedControl): IUIAutomationElement;
begin
  var Found: IUIAutomationElement := nil;
  var Others: TArray<string> := nil;
  var Client := Self;
  { by its id first: a caption may be the same as another control's name }
  for var IsById in [True, False] do
  begin
    if Assigned(Found) or (not IsById and (AWanted.Reference <> '')) then
      Break;
    Visit(function(const AElement: IUIAutomationElement; ADepth: Integer): Boolean
      begin
        Result := True;
        var IsWanted := if AWanted.Reference <> '' then Client.Reference(AElement) = AWanted.Reference
          else SameText(if IsById then IdOf(AElement) else NameOf(AElement), AWanted.Name);
        if not IsWanted or ((AWanted.ControlType <> '') and not SameText(TypeOf_(AElement), AWanted.ControlType)) then
          Exit;
        if Found = nil then
          Found := AElement;
        Others := Others + [Client.Reference(AElement) + ' (' + TypeOf_(AElement) + ')'];
        Result := AWanted.Reference = '';
      end);
  end;
  if Found = nil then
    raise Exception.Create('no control ' + (if AWanted.Reference <> '' then AWanted.Reference else AWanted.Name) +
      ' in the window: app.controls lists them');
  if Length(Others) > 1 then
    raise Exception.Create(AWanted.Name + ' is the name of ' + IntToStr(Length(Others)) + ' controls, say which with ref: ' +
      string.Join(', ', Others));
  Result := Found;
end;

{ a control without a pattern to press it by: a click sent to the window it is in }
procedure TAutomationClient.ClickInWindow(const AElement: IUIAutomationElement);
begin
  var Bounds := Default(TRect);
  AElement.get_CurrentBoundingRectangle(Bounds);
  if (Bounds.Width <= 0) or (Bounds.Height <= 0) then
    raise Exception.Create('the control is not on the screen: it cannot be clicked');
  var Point := Bounds.CenterPoint;
  { the innermost window there, without asking which one is on top on the screen }
  var Target := HWND(FWindow);
  while True do
  begin
    var Local := Point;
    ScreenToClient(Target, Local);
    var Inner := ChildWindowFromPointEx(Target, Local, CWP_SKIPINVISIBLE or CWP_SKIPDISABLED or CWP_SKIPTRANSPARENT);
    if (Inner = 0) or (Inner = Target) then
      Break;
    Target := Inner;
  end;
  ScreenToClient(Target, Point);
  var Place := LPARAM((Cardinal(Point.Y and $FFFF) shl 16) or Cardinal(Point.X and $FFFF));
  PostMessageW(Target, LeftButtonDown, 1, Place);
  PostMessageW(Target, LeftButtonUp, 0, Place);
end;

function ListControls(AWindow: NativeUInt; const AContains: string; ALimit: Integer): TJsonObject;
begin
  var Client := autofree TAutomationClient.Create(AWindow);
  var Controls := TJsonArray.Create;
  Result := JsonObjectOf(['controls', Controls]);
  var HasMore := False;
  try
    Client.Visit(function(const AElement: IUIAutomationElement; ADepth: Integer): Boolean
      begin
        Result := True;
        var Id := IdOf(AElement);
        var Name := NameOf(AElement);
        var Kind := TypeOf_(AElement);
        var Value := '';
        var ValuePattern := ValuePatternOf(AElement);
        if Assigned(ValuePattern) then
          Value := if IsPassword(AElement) then '***' else ValueOf(ValuePattern);
        if (AContains <> '') and not (Id + #10 + Name + #10 + Value).ToLower.Contains(AContains.ToLower) then
          Exit;
        if Controls.Count >= ALimit then
        begin
          HasMore := True;
          Exit(False);
        end;

        var Item := JsonObjectOf(['ref', Client.Reference(AElement), 'id', Id, 'name', Name, 'type', Kind, 'depth', ADepth]);
        Controls.Add(Item);
        if Assigned(ValuePattern) then
          Item.S['value'] := Value;
        var Toggle := TogglePatternOf(AElement);
        if Assigned(Toggle) then
        begin
          var State: ToggleState := 0;
          Toggle.get_CurrentToggleState(State);
          Item.B['checked'] := State = 1;
        end
        else if Kind = 'radiobutton' then
        begin
          var Selection := SelectionPatternOf(AElement);
          var IsSelected: BOOL := False;
          if Assigned(Selection) then
            Selection.get_CurrentIsSelected(IsSelected);
          Item.B['checked'] := IsSelected;
        end;
        var Holds: BOOL := False;
        AElement.get_CurrentIsEnabled(Holds);
        Item.B['enabled'] := Holds;
        Holds := False;
        AElement.get_CurrentHasKeyboardFocus(Holds);
        if Holds then
          Item.B['focused'] := True;
        Holds := False;
        AElement.get_CurrentIsOffscreen(Holds);
        Item.B['visible'] := not Holds;
        var Bounds := Default(TRect);
        AElement.get_CurrentBoundingRectangle(Bounds);
        Item.O['bounds'] := JsonObjectOf(['left', Bounds.Left, 'top', Bounds.Top, 'width', Bounds.Width, 'height', Bounds.Height]);
      end);
    Result.B['more'] := HasMore or (Client.FVisited > MaxVisited);
  except
    Result.Free;
    raise;
  end;
end;

function PressControl(AWindow: NativeUInt; const AWanted: TWantedControl): string;
begin
  var Client := autofree TAutomationClient.Create(AWindow);
  var Element := Client.Find(AWanted);
  var IsEnabled: BOOL := False;
  Element.get_CurrentIsEnabled(IsEnabled);
  if not IsEnabled then
    raise Exception.Create('the control is disabled');

  var Invoke: IUIAutomationInvokePattern := nil;
  if (Element.GetCurrentPatternAs(UIA_InvokePatternId, IUIAutomationInvokePattern, Invoke) >= 0) and Assigned(Invoke) then
  begin
    Check(Invoke.Invoke, 'the control was not pressed');
    Exit('invoke');
  end;
  var Selection := SelectionPatternOf(Element);
  if Assigned(Selection) then
  begin
    Check(Selection.Select, 'the control was not selected');
    Exit('select');
  end;
  var Toggle := TogglePatternOf(Element);
  if Assigned(Toggle) then
  begin
    Check(Toggle.Toggle, 'the control was not switched');
    Exit('toggle');
  end;
  var Expand: IUIAutomationExpandCollapsePattern := nil;
  if (Element.GetCurrentPatternAs(UIA_ExpandCollapsePatternId, IUIAutomationExpandCollapsePattern, Expand) >= 0) and Assigned(Expand) then
  begin
    var State: ExpandCollapseState := 0;
    Expand.get_CurrentExpandCollapseState(State);
    var IsClosed := State = ExpandCollapseState_Collapsed;
    Check(if IsClosed then Expand.Expand else Expand.Collapse, 'the control was not opened');
    Exit(if IsClosed then 'expand' else 'collapse');
  end;
  Client.ClickInWindow(Element);
  Result := 'mouse';
end;

function SetControlText(AWindow: NativeUInt; const AWanted: TWantedControl; const AText: string): string;
begin
  var Client := autofree TAutomationClient.Create(AWindow);
  var Element := Client.Find(AWanted);
  var Pattern := ValuePatternOf(Element);
  if Pattern = nil then
    raise Exception.Create('the control (' + TypeOf_(Element) + ') takes no text');
  var IsReadOnly: BOOL := False;
  Pattern.get_CurrentIsReadOnly(IsReadOnly);
  var IsEnabled: BOOL := False;
  Element.get_CurrentIsEnabled(IsEnabled);
  if IsReadOnly or not IsEnabled then
    raise Exception.Create('the control is ' + (if IsEnabled then 'read only' else 'disabled'));
  var Text := SysAllocStringLen(PWideChar(AText), Length(AText));
  try
    Check(Pattern.SetValue(Text), 'the text was not taken');
  finally
    SysFreeString(Text);
  end;
  { a lumi program takes it on its own thread, a moment later }
  for var I := 1 to 20 do
  begin
    Result := ValueOf(Pattern);
    if Result = AText then
      Break;
    Sleep(25);
  end;
  if IsPassword(Element) then
    Result := '***';
end;

{ ---- the picture ---- }

procedure CaptureWindow(AWindow: NativeUInt; const AFileName: string; out AWidth, AHeight: Integer);
begin
  var Bounds: TRect;
  if not GetWindowRect(HWND(AWindow), Bounds) or (Bounds.Width <= 0) or (Bounds.Height <= 0) then
    raise Exception.Create('no such window');
  if IsIconic(HWND(AWindow)) then
    raise Exception.Create('the window is minimized: it has no picture');
  AWidth := Bounds.Width;
  AHeight := Bounds.Height;

  var Info := Default(BITMAPINFO);
  Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
  Info.bmiHeader.biWidth := AWidth;
  Info.bmiHeader.biHeight := -AHeight;
  Info.bmiHeader.biPlanes := 1;
  Info.bmiHeader.biBitCount := 32;
  var Pixels: TArray<Cardinal>;
  SetLength(Pixels, AWidth * AHeight);
  var Screen := GetDC(0);
  var Memory := CreateCompatibleDC(Screen);
  var Bits: Pointer := nil;
  var Bitmap := CreateDIBSection(Screen, Info, DIB_RGB_COLORS, Bits, 0, 0);
  ReleaseDC(0, Screen);
  try
    if (Bitmap = 0) or (Bits = nil) then
      raise Exception.Create('no picture of that size');
    var Before := SelectObject(Memory, HGDIOBJ(Bitmap));
    try
      if not PrintWindow(HWND(AWindow), Memory, PRINT_WINDOW_FLAGS(WholeWindow)) then
        raise Exception.Create('the window was not drawn');
      GdiFlush;
      Move(Bits^, Pixels[0], Length(Pixels) * SizeOf(Cardinal));
    finally
      SelectObject(Memory, Before);
    end;
  finally
    if Bitmap <> 0 then
      DeleteObject(HGDIOBJ(Bitmap));
    DeleteDC(Memory);
  end;
  { GDI leaves the alpha empty }
  for var I := 0 to High(Pixels) do
    Pixels[I] := Pixels[I] or $FF000000;
  var Bytes := EncodeBufferToPng(Pixels, AWidth, AHeight);
  if Bytes = nil then
    raise Exception.Create('the picture was not written');
  TFile.WriteAllBytes(AFileName, Bytes);
end;

end.
