unit Vcl.OleControl;

{ TOleControl: an ActiveX control (an .ocx's class) on a form, Delphi's TOleControl in this platform's windowless
  structure. The controls here have no window of their own - the form's one window carries them all - so the ActiveX
  control gets a window the control makes: a child of the form's window (the site window) that is put over the
  control's place and follows it (its size, its place, what hides it: an invisible ancestor, a scroll box's edge).
  A native child window is over what the form draws: a menu or a drop-down opened over the control is behind it.

  The host side is the OLE container's: the control's site (IOleClientSite, IOleInPlaceSite, IOleControlSite, the
  frame, the ambient properties), its events (the connection point of its default source interface, one IDispatch
  that gives each call to OnEvent), the properties it keeps (IPersistStreamInit's data, as text in the form file),
  and the dispatch the properties and methods are called through. The typed wrapper of a type library (the importer's
  unit: Component > Import Component) is a class of this one: its properties and methods through DefaultInterface, its
  events as OnEvent's calls by name.

  In the designer the control is not made (an ActiveX control run in the IDE's process, its code and its crashes with
  it): a placeholder with the class's name stands for it. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Win.ComObj,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.ActiveX,
  Vcl.WinControls,
  Vcl.Base.Forms,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

type
  EOleControlError = class(Exception);

  TOleDispParams = record
    rgvarg: PVarData;
    rgdispidNamedArgs: PInteger;
    cArgs: Cardinal;
    cNamedArgs: Cardinal;
  end;
  POleDispParams = ^TOleDispParams;

  { an event of the control: its dispatch id, its name when the type information gives one, its arguments in the
    order of the event's declaration (the OLE order, last first, undone) }
  TOleControlEvent = procedure(ASender: TObject; ADispId: Integer; const AName: string;
    const AArguments: TArray<OleVariant>; var AResult: OleVariant) of object;

  TOleControl = class;

  { the control's container-side: the site the control is given (IOleClientSite and the interfaces the in-place
    activation and the control's own calls ask of it) }
  TOleSite = class(TInterfacedObject, IOleClientSite, IOleInPlaceSite, IOleControlSite, IOleInPlaceFrame, IDispatch)
  private
    [weak] FOwner: TOleControl;
  public
    constructor Create(AOwner: TOleControl);
    procedure Detach;
    { IOleClientSite }
    function SaveObject: HRESULT; stdcall;
    function GetMoniker(dwAssign: Cardinal; dwWhichMoniker: Cardinal; out ppmk: IMoniker): HRESULT; stdcall;
    function GetContainer(out ppContainer: IOleContainer): HRESULT; stdcall;
    function ShowObject: HRESULT; stdcall;
    function OnShowWindow(fShow: BOOL): HRESULT; stdcall;
    function RequestNewObjectLayout: HRESULT; stdcall;
    { IOleWindow (the site's and the frame's) }
    function GetWindow(out phwnd: HWND): HRESULT; stdcall;
    function ContextSensitiveHelp(fEnterMode: BOOL): HRESULT; stdcall;
    { IOleInPlaceSite }
    function CanInPlaceActivate: HRESULT; stdcall;
    function OnInPlaceActivate: HRESULT; stdcall;
    function OnUIActivate: HRESULT; stdcall;
    function GetWindowContext(out ppFrame: IOleInPlaceFrame; out ppDoc: IOleInPlaceUIWindow; out lprcPosRect: TRect;
      out lprcClipRect: TRect; var lpFrameInfo: OLEINPLACEFRAMEINFO): HRESULT; stdcall;
    function Scroll(scrollExtant: TSize): HRESULT; stdcall;
    function OnUIDeactivate(fUndoable: BOOL): HRESULT; stdcall;
    function OnInPlaceDeactivate: HRESULT; stdcall;
    function DiscardUndoState: HRESULT; stdcall;
    function DeactivateAndUndo: HRESULT; stdcall;
    function OnPosRectChange(constref lprcPosRect: TRect): HRESULT; stdcall;
    { IOleControlSite }
    function OnControlInfoChanged: HRESULT; stdcall;
    function LockInPlaceActive(fLock: BOOL): HRESULT; stdcall;
    function GetExtendedControl(out ppDisp: IDispatch): HRESULT; stdcall;
    function TransformCoords(var pPtlHimetric: POINTL; var pPtfContainer: POINTF; dwFlags: Cardinal): HRESULT; stdcall;
    function TranslateAccelerator(constref pMsg: MSG; grfModifiers: KEYMODIFIERS): HRESULT; stdcall;
    function OnFocus(fGotFocus: BOOL): HRESULT; stdcall;
    function ShowPropertyFrame: HRESULT; stdcall;
    { IOleInPlaceUIWindow and IOleInPlaceFrame: nothing of the frame is offered (no menus, no toolbars, no borders) }
    function GetBorder(out lprectBorder: TRect): HRESULT; stdcall;
    function RequestBorderSpace(constref pborderwidths: TRect): HRESULT; stdcall;
    function SetBorderSpace(constref pborderwidths: TRect): HRESULT; stdcall;
    function SetActiveObject(pActiveObject: IOleInPlaceActiveObject; pszObjName: PWSTR): HRESULT; stdcall;
    function InsertMenus(hmenuShared: HMENU; var lpMenuWidths: OLEMENUGROUPWIDTHS): HRESULT; stdcall;
    function SetMenu(hmenuShared: HMENU; holemenu: NativeInt; hwndActiveObject: HWND): HRESULT; stdcall;
    function RemoveMenus(hmenuShared: HMENU): HRESULT; stdcall;
    function SetStatusText(pszStatusText: PWSTR): HRESULT; stdcall;
    function EnableModeless(fEnable: BOOL): HRESULT; stdcall;
    function FrameTranslateAccelerator(constref lpmsg: MSG; wID: Word): HRESULT; stdcall;
    function IOleInPlaceFrame.TranslateAccelerator = FrameTranslateAccelerator;
    { IDispatch: the ambient properties }
    function GetTypeInfoCount(out Count: Integer): HResult; stdcall;
    function GetTypeInfo(Index, LocaleID: Integer; out TypeInfo): HResult; stdcall;
    function GetIDsOfNames(const IID: TGUID; Names: Pointer; NameCount, LocaleID: Integer; DispIDs: Pointer): HResult; stdcall;
    function Invoke(DispID: Integer; const IID: TGUID; LocaleID: Integer; Flags: Word; var Params;
      VarResult, ExcepInfo, ArgErr: Pointer): HResult; stdcall;
  end;

  { the control's events: one IDispatch for the control's default source interface; every call goes to the owner }
  TOleEventSink = class(TInterfacedObject, IDispatch)
  private
    [weak] FOwner: TOleControl;
    FEventId: TGUID;
  public
    constructor Create(AOwner: TOleControl; const AEventId: TGUID);
    procedure Detach;
    function QueryInterface(constref IID: TGUID; out Obj): HResult; stdcall;
    function GetTypeInfoCount(out Count: Integer): HResult; stdcall;
    function GetTypeInfo(Index, LocaleID: Integer; out TypeInfo): HResult; stdcall;
    function GetIDsOfNames(const IID: TGUID; Names: Pointer; NameCount, LocaleID: Integer; DispIDs: Pointer): HResult; stdcall;
    function Invoke(DispID: Integer; const IID: TGUID; LocaleID: Integer; Flags: Word; var Params;
      VarResult, ExcepInfo, ArgErr: Pointer): HResult; stdcall;
  end;

  /// <summary>Puts an ActiveX control (.ocx) on a form. Write its class ID or ProgID in <c>ClassId</c>.</summary>
  TOleControl = class(TCustomControl)
  private
    FClassId: string;
    FOleData: string;
    FOleObject: IOleObject;
    FInPlace: IOleInPlaceObject;
    FUnknown: IUnknown;
    FDispatch: IDispatch;
    FSite: TOleSite;
    FSiteIntf: IOleClientSite;
    FSink: TOleEventSink;
    FSinkIntf: IDispatch;
    FConnection: Cardinal;
    FEventId: TGUID;
    FSiteWindow: HWND;
    FActiveObject: IOleInPlaceActiveObject;
    FEvents: TApplicationEvents;
    FActive: Boolean;
    FLastRect: TRect;
    FLastShown: Boolean;
    FOnEvent: TOleControlEvent;
    FEventNames: TStringList;
    procedure SetClassId(const AValue: string);
    procedure SetOleData(const AValue: string);
    function GetActive: Boolean;
    function SiteParent: HWND;
    procedure MakeSiteWindow;
    procedure FreeSiteWindow;
    procedure ConnectEvents;
    procedure DisconnectEvents;
    procedure LoadEventNames;
    function SavedData(const AUnknown: IUnknown; const AOld: string): string;
    procedure LoadData(const AUnknown: IUnknown; const AData: string);
    function GetOleData: string;
    procedure AppMessage(var AMessage: MSG; var AHandled: Boolean);
    function InsideSite(AWindow: HWND): Boolean;
    function FocusInside: Boolean;
    procedure SiteRectChange(const ANewRect: TRect);
    procedure SyncSiteWindow;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure Loaded; override;
    { the focus: the control is in-place UI active and its own window has the keyboard; leaving it gives the
      keyboard back to the form's window }
    procedure DoEnter; override;
    procedure DoExit; override;
    { the control's event, by dispatch id (AName: from the type information, '' if it has none) }
    procedure DoEvent(ADispId: Integer; const AArguments: TArray<OleVariant>; var AResult: OleVariant); virtual;
    { the control is made (its interface asked for by a typed wrapper's DefaultInterface) }
    procedure ControlCreated; virtual;
    property OleObject: IOleObject read FOleObject;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { the control made and put on the form (a run-time operation: the designer shows a placeholder); False: it could
      not be made (not registered, or a 32-bit control in a 64-bit program) - ErrorText says why }
    function CreateControl: Boolean;
    procedure DestroyControl;
    { the object the control is, and its automation interface }
    property Unknown: IUnknown read FUnknown;
    property Dispatch: IDispatch read FDispatch;
    { a property or a method by name, through the dispatch }
    function GetOleProperty(const AName: string): OleVariant;
    procedure SetOleProperty(const AName: string; const AValue: OleVariant);
    function CallMethod(const AName: string; const AArguments: array of OleVariant): OleVariant;
    { the name of a dispatch id of the control's event interface ('' none) }
    function EventName(ADispId: Integer): string;
    property Active: Boolean read GetActive;
    function ClassDescription: string;
    { the control's property pages (its own dialog: ISpecifyPropertyPages); a control not made yet is made for it,
      from OleData, and its properties kept in OleData after. False: it has no pages }
    function EditProperties(AOwner: HWND = 0): Boolean;
  published
    { the control's class: its id in braces, or its ProgID }
    property ClassId: string read FClassId write SetClassId;
    { the properties the control keeps (IPersistStreamInit's data), as hexadecimal text: the control's own
      settings, saved with the form }
    property OleData: string read GetOleData write SetOleData;
    property OnEvent: TOleControlEvent read FOnEvent write FOnEvent;
    property Align;
    property Anchors;
    property Enabled;
    property Visible;
    property TabOrder;
    property TabStop;

  public
    function AutomationKind: TAutomationKind; override;
  end;

{ a class id from a braced GUID or a ProgID; the empty id for text that is neither }
function OleClassIdOf(const AText: string): TGUID;

{ an event's argument the control passed by reference (a var parameter of the event): the value written where the
  control reads it back; an argument by value takes it as its own }
procedure OleSetByRef(var AArgument: OleVariant; const AValue: OleVariant);

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Base.Controls;
{$ENDREGION}

const
  SiteWindowClass = 'LumiOleSite';
  OLEIVERB_UIACTIVATE = -4;
  OLEIVERB_INPLACEACTIVATE = -5;
  OLEIVERB_HIDE = -3;
  GUIDKIND_DEFAULT_SOURCE = 1;
  DISPID_AMBIENT_BACKCOLOR = -701;
  DISPID_AMBIENT_DISPLAYNAME = -203;
  DISPID_AMBIENT_FORECOLOR = -704;
  DISPID_AMBIENT_LOCALEID = -705;
  DISPID_AMBIENT_MESSAGEREFLECT = -706;
  DISPID_AMBIENT_USERMODE = -709;
  DISPID_AMBIENT_UIDEAD = -710;
  DISPID_AMBIENT_SUPPORTSMNEMONICS = -714;

var
  SiteClassRegistered: Boolean;

function SiteWindowProc(AWindow: HWND; AMessage: UINT; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  Result := DefWindowProcW(AWindow, AMessage, AWParam, ALParam);
end;

function OleClassIdOf(const AText: string): TGUID;
begin
  Result := Default(TGUID);
  var Text := Trim(AText);
  if Text = '' then
    Exit;
  try
    if Text.StartsWith('{') then
      Result := StringToGUID(Text)
    else
      Result := ProgIDToClassID(Text);
  except
    Result := Default(TGUID);
  end;
end;

procedure OleSetByRef(var AArgument: OleVariant; const AValue: OleVariant);
begin
  var Data := TVarData(AArgument);
  if (Data.VType and varByRef) = 0 then
  begin
    AArgument := AValue;
    Exit;
  end;
  case Data.VType and varTypeMask of
    varBoolean: PWordBool(Data.VPointer)^ := Boolean(AValue);
    varSmallint: PSmallInt(Data.VPointer)^ := AValue;
    varWord: PWord(Data.VPointer)^ := AValue;
    varByte: PByte(Data.VPointer)^ := AValue;
    varInteger: PInteger(Data.VPointer)^ := AValue;
    varLongWord: PCardinal(Data.VPointer)^ := AValue;
    varInt64: PInt64(Data.VPointer)^ := AValue;
    varSingle: PSingle(Data.VPointer)^ := AValue;
    varDouble: PDouble(Data.VPointer)^ := AValue;
    varOleStr:
      begin
        SysFreeString(PWideChar(Data.VPointer^));
        PPWideChar(Data.VPointer)^ := SysAllocString(PWideChar(WideString(AValue)));
      end;
    varVariant:
      { a handler that left the argument alone has the reference itself back: nothing to write }
      if (TVarData(AValue).VType and varByRef) = 0 then
        PVariant(Data.VPointer)^ := AValue;
    varDispatch: IDispatch(PPointer(Data.VPointer)^) := IDispatch(AValue);

  end;
end;

function IsNullGuid(const AGuid: TGUID): Boolean;
begin
  Result := IsEqualGUID(AGuid, Default(TGUID));
end;

{ pixels to HIMETRIC (0.01 mm) at the display's pixel density }
function PixelsToHimetric(APixels, ADpi: Integer): Integer;
begin
  Result := MulDiv(APixels, 2540, Max(1, ADpi));
end;

function HexOf(const ABytes: TBytes): string;
begin
  Result := '';
  for var Value in ABytes do
    Result := Result + IntToHex(Value, 2);
end;

function BytesOfHex(const AText: string): TBytes;
begin
  var Text := Trim(AText);
  SetLength(Result, Length(Text) div 2);
  for var I := 0 to High(Result) do
    Result[I] := StrToIntDef('$' + Copy(Text, I * 2 + 1, 2), 0);
end;

{$REGION 'TOleSite'}

constructor TOleSite.Create(AOwner: TOleControl);
begin
  inherited Create;
  FOwner := AOwner;
end;

procedure TOleSite.Detach;
begin
  FOwner := nil;
end;

function TOleSite.SaveObject: HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.GetMoniker(dwAssign: Cardinal; dwWhichMoniker: Cardinal; out ppmk: IMoniker): HRESULT;
begin
  ppmk := nil;
  Result := E_NOTIMPL;
end;

function TOleSite.GetContainer(out ppContainer: IOleContainer): HRESULT;
begin
  ppContainer := nil;
  Result := E_NOINTERFACE;
end;

function TOleSite.ShowObject: HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.OnShowWindow(fShow: BOOL): HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.RequestNewObjectLayout: HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TOleSite.GetWindow(out phwnd: HWND): HRESULT;
begin
  phwnd := 0;
  if FOwner = nil then
    Exit(E_FAIL);
  phwnd := FOwner.FSiteWindow;
  Result := if phwnd <> 0 then S_OK else E_FAIL;
end;

function TOleSite.ContextSensitiveHelp(fEnterMode: BOOL): HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.CanInPlaceActivate: HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.OnInPlaceActivate: HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.OnUIActivate: HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.GetWindowContext(out ppFrame: IOleInPlaceFrame; out ppDoc: IOleInPlaceUIWindow; out lprcPosRect: TRect;
  out lprcClipRect: TRect; var lpFrameInfo: OLEINPLACEFRAMEINFO): HRESULT;
begin
  ppFrame := Self;
  ppDoc := nil;
  lprcPosRect := Rect(0, 0, 0, 0);
  if FOwner <> nil then
    Winapi.Windows.GetClientRect(FOwner.FSiteWindow, lprcPosRect);
  lprcClipRect := lprcPosRect;
  lpFrameInfo.cb := SizeOf(lpFrameInfo);
  lpFrameInfo.fMDIApp := False;
  lpFrameInfo.hwndFrame := if FOwner <> nil then FOwner.FSiteWindow else 0;
  lpFrameInfo.haccel := 0;
  lpFrameInfo.cAccelEntries := 0;
  Result := S_OK;
end;

function TOleSite.Scroll(scrollExtant: TSize): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TOleSite.OnUIDeactivate(fUndoable: BOOL): HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.OnInPlaceDeactivate: HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.DiscardUndoState: HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.DeactivateAndUndo: HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.OnPosRectChange(constref lprcPosRect: TRect): HRESULT;
begin
  { the control asks for another size: the form's layout is the form's, not the control's }
  Result := S_OK;
end;

function TOleSite.OnControlInfoChanged: HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.LockInPlaceActive(fLock: BOOL): HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.GetExtendedControl(out ppDisp: IDispatch): HRESULT;
begin
  ppDisp := nil;
  Result := E_NOTIMPL;
end;

function TOleSite.TransformCoords(var pPtlHimetric: POINTL; var pPtfContainer: POINTF; dwFlags: Cardinal): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TOleSite.TranslateAccelerator(constref pMsg: MSG; grfModifiers: KEYMODIFIERS): HRESULT;
begin
  { S_FALSE: the container does not take the key }
  Result := S_FALSE;
end;

function TOleSite.OnFocus(fGotFocus: BOOL): HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.ShowPropertyFrame: HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TOleSite.GetBorder(out lprectBorder: TRect): HRESULT;
begin
  lprectBorder := Rect(0, 0, 0, 0);
  Result := INPLACE_E_NOTOOLSPACE;
end;

function TOleSite.RequestBorderSpace(constref pborderwidths: TRect): HRESULT;
begin
  Result := INPLACE_E_NOTOOLSPACE;
end;

function TOleSite.SetBorderSpace(constref pborderwidths: TRect): HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.SetActiveObject(pActiveObject: IOleInPlaceActiveObject; pszObjName: PWSTR): HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.InsertMenus(hmenuShared: HMENU; var lpMenuWidths: OLEMENUGROUPWIDTHS): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TOleSite.SetMenu(hmenuShared: HMENU; holemenu: NativeInt; hwndActiveObject: HWND): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TOleSite.RemoveMenus(hmenuShared: HMENU): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TOleSite.SetStatusText(pszStatusText: PWSTR): HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.EnableModeless(fEnable: BOOL): HRESULT;
begin
  Result := S_OK;
end;

function TOleSite.FrameTranslateAccelerator(constref lpmsg: MSG; wID: Word): HRESULT;
begin
  Result := S_FALSE;
end;

function TOleSite.GetTypeInfoCount(out Count: Integer): HResult;
begin
  Count := 0;
  Result := S_OK;
end;

function TOleSite.GetTypeInfo(Index, LocaleID: Integer; out TypeInfo): HResult;
begin
  Pointer(TypeInfo) := nil;
  Result := E_NOTIMPL;
end;

function TOleSite.GetIDsOfNames(const IID: TGUID; Names: Pointer; NameCount, LocaleID: Integer; DispIDs: Pointer): HResult;
begin
  Result := DISP_E_UNKNOWNNAME;
end;

function TOleSite.Invoke(DispID: Integer; const IID: TGUID; LocaleID: Integer; Flags: Word; var Params;
  VarResult, ExcepInfo, ArgErr: Pointer): HResult;
begin
  if VarResult = nil then
    Exit(E_INVALIDARG);
  var Value := PVarData(VarResult);
  Result := S_OK;
  case DispID of
    DISPID_AMBIENT_USERMODE:
      begin
        Value^.VType := varBoolean;
        Value^.VBoolean := not (csDesigning in FOwner.ComponentState);
      end;
    DISPID_AMBIENT_UIDEAD, DISPID_AMBIENT_MESSAGEREFLECT, DISPID_AMBIENT_SUPPORTSMNEMONICS:
      begin
        Value^.VType := varBoolean;
        Value^.VBoolean := False;
      end;
    DISPID_AMBIENT_LOCALEID:
      begin
        Value^.VType := varInteger;
        Value^.VInteger := Integer(GetUserDefaultLCID);
      end;
    DISPID_AMBIENT_DISPLAYNAME:
      begin
        Value^.VType := varOleStr;
        Value^.VOleStr := SysAllocString(PWideChar(WideString(FOwner.Name)));
      end;
    DISPID_AMBIENT_BACKCOLOR, DISPID_AMBIENT_FORECOLOR:
      begin
        Value^.VType := varInteger;
        Value^.VInteger := if DispID = DISPID_AMBIENT_BACKCOLOR then Integer(GetSysColor(COLOR_WINDOW))
          else Integer(GetSysColor(COLOR_WINDOWTEXT));
      end;
  else
    Result := DISP_E_MEMBERNOTFOUND;
  end;
end;

{$ENDREGION}

{$REGION 'TOleEventSink'}

constructor TOleEventSink.Create(AOwner: TOleControl; const AEventId: TGUID);
begin
  inherited Create;
  FOwner := AOwner;
  FEventId := AEventId;
end;

procedure TOleEventSink.Detach;
begin
  FOwner := nil;
end;

function TOleEventSink.QueryInterface(constref IID: TGUID; out Obj): HResult;
begin
  { the control asks the sink for the event interface it advertised: the dispatch answers for it }
  if IsEqualGUID(IID, FEventId) or IsEqualGUID(IID, IDispatch) or IsEqualGUID(IID, IUnknown) then
  begin
    Pointer(Obj) := nil;
    IDispatch(Obj) := Self;
    Result := S_OK;
  end
  else
  begin
    Pointer(Obj) := nil;
    Result := E_NOINTERFACE;
  end;
end;

function TOleEventSink.GetTypeInfoCount(out Count: Integer): HResult;
begin
  Count := 0;
  Result := S_OK;
end;

function TOleEventSink.GetTypeInfo(Index, LocaleID: Integer; out TypeInfo): HResult;
begin
  Pointer(TypeInfo) := nil;
  Result := E_NOTIMPL;
end;

function TOleEventSink.GetIDsOfNames(const IID: TGUID; Names: Pointer; NameCount, LocaleID: Integer; DispIDs: Pointer): HResult;
begin
  Result := E_NOTIMPL;
end;

function TOleEventSink.Invoke(DispID: Integer; const IID: TGUID; LocaleID: Integer; Flags: Word; var Params;
  VarResult, ExcepInfo, ArgErr: Pointer): HResult;
begin
  if FOwner = nil then
    Exit(S_OK);
  var Arguments: TArray<OleVariant> := nil;
  var Given := POleDispParams(@Params);
  { the arguments come last first: read back in the order the event is declared }
  if Assigned(Given) and (Given^.cArgs > 0) then
  begin
    SetLength(Arguments, Given^.cArgs);
    for var I := 0 to Integer(Given^.cArgs) - 1 do
    begin
      var Source := PVarData(PByte(Given^.rgvarg) + SizeOf(TVarData) * (Integer(Given^.cArgs) - 1 - I));
      { by reference: the reference itself is kept (OleSetByRef writes through it); the value is read through it }
      if (Source^.VType and varByRef) <> 0 then
        TVarData(Arguments[I]) := Source^
      else
        Arguments[I] := PVariant(Source)^;
    end;
  end;
  var Answer: OleVariant := Unassigned;
  try
    FOwner.DoEvent(DispID, Arguments, Answer);
  except
    { an exception must not cross into the control's code }
  end;
  if Assigned(VarResult) and not VarIsEmpty(Answer) then
    PVariant(VarResult)^ := Answer;
  Result := S_OK;
end;

{$ENDREGION}

{$REGION 'TOleControl'}

constructor TOleControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 100;
  Height := 100;
  TabStop := True;
  FEventNames := TStringList.Create;
end;

destructor TOleControl.Destroy;
begin
  DestroyControl;
  FreeAndNil(FEventNames);
  inherited Destroy;
end;

function TOleControl.GetActive: Boolean;
begin
  Result := FActive;
end;

function TOleControl.ClassDescription: string;
begin
  Result := FClassId;
  var Id := OleClassIdOf(FClassId);
  if IsNullGuid(Id) then
    Exit;
  Result := ClassIDToProgID(Id);
  if Result = '' then
    Result := FClassId;
end;

procedure TOleControl.SetClassId(const AValue: string);
begin
  if FClassId = AValue then
    Exit;
  var Running := FActive;
  DestroyControl;
  FClassId := AValue;
  FOleData := '';
  if Running and not (csLoading in ComponentState) then
    CreateControl;
  Invalidate;
end;

procedure TOleControl.SetOleData(const AValue: string);
begin
  FOleData := AValue;
end;

procedure TOleControl.Loaded;
begin
  inherited;
  { the form is loaded: the control is made as the form shows (not in the designer) }
  if not (csDesigning in ComponentState) and (FClassId <> '') then
    CreateControl;
end;

function TOleControl.SiteParent: HWND;
begin
  Result := 0;
  var Window := WindowControl;
  if Assigned(Window) then
    Result := Window.Handle;
end;

procedure TOleControl.MakeSiteWindow;
begin
  if FSiteWindow <> 0 then
    Exit;
  var Parent := SiteParent;
  if Parent = 0 then
    Exit;
  if not SiteClassRegistered then
  begin
    var WindowClass := Default(TWndClassExW);
    WindowClass.cbSize := SizeOf(WindowClass);
    WindowClass.lpfnWndProc := @SiteWindowProc;
    WindowClass.hInstance := ProgramInstance;
    WindowClass.lpszClassName := SiteWindowClass;
    WindowClass.hCursor := LoadCursor(0, IDC_ARROW);
    RegisterClassExW(WindowClass);
    SiteClassRegistered := True;
  end;
  FSiteWindow := CreateWindowExW(0, SiteWindowClass, nil, WS_CHILD or WS_CLIPCHILDREN or WS_CLIPSIBLINGS or WS_TABSTOP,
    0, 0, Max(1, Width), Max(1, Height), Parent, 0, ProgramInstance, nil);
  FLastRect := Rect(-1, -1, -1, -1);
  FLastShown := False;
end;

procedure TOleControl.FreeSiteWindow;
begin
  if FSiteWindow <> 0 then
  begin
    DestroyWindow(FSiteWindow);
    FSiteWindow := 0;
  end;
end;

{ the control's place in the form's window: its pixels, clipped by every ancestor's edge, hidden when it is not
  showing }
procedure TOleControl.SyncSiteWindow;
begin
  if FSiteWindow = 0 then
    Exit;
  var Shown := Showing and Visible;
  var Place: TRect;
  var Parent := SiteParent;
  if Shown and (Parent <> 0) then
  begin
    var Origin := ClientToScreen(Point(0, 0));
    var Corner := ClientToScreen(Point(Round(Width), Round(Height)));
    Place := Rect(Origin.X, Origin.Y, Corner.X, Corner.Y);
    var Top := Point(Place.Left, Place.Top);
    var Bottom := Point(Place.Right, Place.Bottom);
    Winapi.Windows.ScreenToClient(Parent, Top);
    Winapi.Windows.ScreenToClient(Parent, Bottom);
    Place := Rect(Top.X, Top.Y, Bottom.X, Bottom.Y);
  end
  else
    Place := Rect(0, 0, 0, 0);

  if Shown <> FLastShown then
  begin
    ShowWindow(FSiteWindow, if Shown then SW_SHOWNOACTIVATE else SW_HIDE);
    FLastShown := Shown;
  end;
  if Shown and not EqualRect(Place, FLastRect) then
  begin
    SetWindowPos(FSiteWindow, HWND_TOP, Place.Left, Place.Top, Max(1, Place.Right - Place.Left),
      Max(1, Place.Bottom - Place.Top), SWP_NOACTIVATE);
    FLastRect := Place;
    SiteRectChange(Rect(0, 0, Place.Right - Place.Left, Place.Bottom - Place.Top));
  end;
end;

procedure TOleControl.SiteRectChange(const ANewRect: TRect);
begin
  if Assigned(FInPlace) then
    FInPlace.SetObjectRects(ANewRect, ANewRect);
end;

procedure TOleControl.Resize;
begin
  inherited;
  SyncSiteWindow;
end;

{ the form draws after every change that moves a control: the site window follows then }
procedure TOleControl.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  if csDesigning in ComponentState then
  begin
    D2D.Clear(ParentBgColor);
    D2D.SetFont(Font.Name, Font.Size);
    D2D.DrawTextRect(ClientRect, 'ActiveX' + sLineBreak + ClassDescription, taCenter, Theme('text.secondary'));
    Exit;
  end;
  SyncSiteWindow;
  { under the control's window: the control's own place painted with the form's colour (what shows before it) }
  D2D.Clear(ParentBgColor);
end;

function TOleControl.CreateControl: Boolean;
begin
  Result := FActive;
  if FActive or (FClassId = '') or (csDesigning in ComponentState) then
    Exit;
  var Id := OleClassIdOf(FClassId);
  if IsNullGuid(Id) then
    Exit;
  MakeSiteWindow;
  if FSiteWindow = 0 then
    Exit;
  try
    OleCheck(CoCreateInstance(Id, nil, CLSCTX_INPROC_SERVER, IUnknown, FUnknown));
    FDispatch := nil;
    FUnknown.QueryInterface(IDispatch, FDispatch);
    OleCheck(FUnknown.QueryInterface(IOleObject, FOleObject));
    FSite := TOleSite.Create(Self);
    FSiteIntf := FSite;
    OleCheck(FOleObject.SetClientSite(FSiteIntf));
    { the control's own data, else new }
    LoadData(FUnknown, FOleData);
    var Dpi := GetDpiForWindow(FSiteWindow);
    if Dpi = 0 then
      Dpi := 96;
    var Extent := Size(PixelsToHimetric(Round(Width), Dpi), PixelsToHimetric(Round(Height), Dpi));
    FOleObject.SetExtent(DVASPECT_CONTENT, Extent);
    SyncSiteWindow;
    var Client: TRect;
    Winapi.Windows.GetClientRect(FSiteWindow, Client);
    var NoMessage := Default(MSG);
    ShowWindow(FSiteWindow, SW_SHOWNOACTIVATE);
    FLastShown := True;
    OleCheck(FOleObject.DoVerb(OLEIVERB_INPLACEACTIVATE, NoMessage, FSiteIntf, 0, FSiteWindow, Client));
    FUnknown.QueryInterface(IOleInPlaceObject, FInPlace);
    FUnknown.QueryInterface(IOleInPlaceActiveObject, FActiveObject);
    FEvents := TApplicationEvents.Create(Self);
    FEvents.OnMessage := AppMessage;
    FActive := True;
    ConnectEvents;
    LoadEventNames;
    ControlCreated;
    SyncSiteWindow;
    Result := True;
  except
    DestroyControl;
    raise;
  end;
end;

function TOleControl.InsideSite(AWindow: HWND): Boolean;
begin
  Result := (FSiteWindow <> 0) and (AWindow <> 0) and ((AWindow = FSiteWindow) or IsChild(FSiteWindow, AWindow));
end;

function TOleControl.FocusInside: Boolean;
begin
  Result := InsideSite(GetFocus);
end;

{ every message of the application's loop: the keys and the mouse of the control's windows. The control sees a key
  first (its accelerators, its own Tab); the one it leaves is Tab, which moves the form's focus on. A press in
  the control's window makes it the form's focused control. }
procedure TOleControl.AppMessage(var AMessage: MSG; var AHandled: Boolean);
begin
  if not FActive or not InsideSite(AMessage.hwnd) then
    Exit;
  case AMessage.message of
    WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN:
      if not Focused then
        SetFocus;
    WM_KEYDOWN, WM_KEYUP, WM_CHAR, WM_SYSKEYDOWN, WM_SYSKEYUP, WM_SYSCHAR:
      begin
        if Assigned(FActiveObject) and (FActiveObject.TranslateAccelerator(@AMessage) = S_OK) then
        begin
          AHandled := True;
          Exit;
        end;
        if (AMessage.message = WM_KEYDOWN) and (AMessage.wParam = VK_TAB) and
          (GetKeyState(VK_CONTROL) >= 0) and (GetKeyState(VK_MENU) >= 0) then
        begin
          var Window := WindowControl;
          if Assigned(Window) then
            Window.FocusNext(GetKeyState(VK_SHIFT) < 0);
          AHandled := True;
        end;
      end;
  end;
end;

procedure TOleControl.DoEnter;
begin
  inherited;
  if not FActive then
    Exit;
  var NoMessage := Default(MSG);
  var Client: TRect;
  Winapi.Windows.GetClientRect(FSiteWindow, Client);
  FOleObject.DoVerb(OLEIVERB_UIACTIVATE, NoMessage, FSiteIntf, 0, FSiteWindow, Client);
  if not FocusInside then
  begin
    var Inner := GetWindow(FSiteWindow, GW_CHILD);
    Winapi.Windows.SetFocus(if Inner <> 0 then Inner else FSiteWindow);
  end;
end;

procedure TOleControl.DoExit;
begin
  if FActive and FocusInside then
  begin
    if Assigned(FInPlace) then
      FInPlace.UIDeactivate;
    { the keyboard goes back to the form's window: the next focused control reads it there }
    var Window := WindowControl;
    if Assigned(Window) and (Window.Handle <> 0) then
      Winapi.Windows.SetFocus(Window.Handle);
  end;
  inherited;
end;

function TOleControl.EditProperties(AOwner: HWND): Boolean;
begin
  Result := False;
  var Target: IUnknown := FUnknown;
  var Temporary := not FActive;
  if Temporary then
  begin
    var Id := OleClassIdOf(FClassId);
    if IsNullGuid(Id) then
      Exit;
    OleCheck(CoCreateInstance(Id, nil, CLSCTX_INPROC_SERVER, IUnknown, Target));
    LoadData(Target, FOleData);
  end;
  var Pages: ISpecifyPropertyPages;
  if Failed(Target.QueryInterface(ISpecifyPropertyPages, Pages)) then
    Exit;
  var List: CAUUID;
  if Failed(Pages.GetPages(List)) then
    Exit;
  try
    if List.cElems = 0 then
      Exit;
    var Owner := AOwner;
    if Owner = 0 then
      Owner := SiteParent;
    var Caption := WideString(ClassDescription);
    OleCheck(OleCreatePropertyFrame(Owner, 0, 0, PWideChar(Caption), 1, Target, List.cElems, List.pElems^,
      LOCALE_USER_DEFAULT, 0, nil));
    Result := True;
  finally
    CoTaskMemFree(List.pElems);
  end;
  if Temporary then
    FOleData := SavedData(Target, FOleData);
end;

procedure TOleControl.ControlCreated;
begin
end;

{ the control's persisted data read back into it (AData empty: a new one) }
procedure TOleControl.LoadData(const AUnknown: IUnknown; const AData: string);
begin
  var Persist: IPersistStreamInit;
  if Failed(AUnknown.QueryInterface(IPersistStreamInit, Persist)) then
    Exit;
  var Data := BytesOfHex(AData);
  if Length(Data) = 0 then
  begin
    Persist.InitNew;
    Exit;
  end;
  var Memory := GlobalAlloc(GMEM_MOVEABLE, Length(Data));
  Move(Data[0], GlobalLock(Memory)^, Length(Data));
  GlobalUnlock(Memory);
  var Stream: IStream;
  OleCheck(CreateStreamOnHGlobal(Memory, True, Stream));
  OleCheck(Persist.Load(Stream));
end;

function TOleControl.GetOleData: string;
begin
  Result := FOleData;
  if FActive then
    Result := SavedData(FUnknown, FOleData);
end;

{ the properties the control keeps, as the text of its persisted data (AOld when it keeps none) }
function TOleControl.SavedData(const AUnknown: IUnknown; const AOld: string): string;
begin
  Result := AOld;
  var Persist: IPersistStreamInit;
  if Failed(AUnknown.QueryInterface(IPersistStreamInit, Persist)) then
    Exit;
  var Stream: IStream;
  if Failed(CreateStreamOnHGlobal(0, False, Stream)) then
    Exit;
  var Memory: HGLOBAL;
  GetHGlobalFromStream(Stream, Memory);
  if Succeeded(Persist.Save(Stream, True)) then
  begin
    var Size := GlobalSize(Memory);
    var Bytes: TBytes;
    SetLength(Bytes, Size);
    if Size > 0 then
      Move(GlobalLock(Memory)^, Bytes[0], Size);
    GlobalUnlock(Memory);
    Result := HexOf(Bytes);
  end;
  Stream := nil;
  GlobalFree(Memory);
end;

procedure TOleControl.DestroyControl;
begin
  if FActive then
    FOleData := SavedData(FUnknown, FOleData);
  DisconnectEvents;
  FActive := False;
  FreeAndNil(FEvents);
  FActiveObject := nil;
  if Assigned(FInPlace) then
  begin
    FInPlace.InPlaceDeactivate;
    FInPlace := nil;
  end;
  if Assigned(FOleObject) then
  begin
    FOleObject.Close(OLECLOSE_NOSAVE);
    FOleObject.SetClientSite(nil);
    FOleObject := nil;
  end;
  FDispatch := nil;
  FUnknown := nil;
  if Assigned(FSite) then
  begin
    FSite.Detach;
    FSite := nil;
  end;
  FSiteIntf := nil;
  FreeSiteWindow;
end;

procedure TOleControl.ConnectEvents;
begin
  FConnection := 0;
  var Info: IProvideClassInfo2;
  if Failed(FUnknown.QueryInterface(IProvideClassInfo2, Info)) then
    Exit;
  if Failed(Info.GetGUID(GUIDKIND_DEFAULT_SOURCE, FEventId)) then
    Exit;
  FSink := TOleEventSink.Create(Self, FEventId);
  FSinkIntf := FSink;
  InterfaceConnect(FUnknown, FEventId, FSinkIntf, FConnection);
end;

procedure TOleControl.DisconnectEvents;
begin
  if (FConnection <> 0) and Assigned(FUnknown) then
    InterfaceDisconnect(FUnknown, FEventId, FConnection);
  FConnection := 0;
  if Assigned(FSink) then
  begin
    FSink.Detach;
    FSink := nil;
  end;
  FSinkIntf := nil;
end;

{ the names of the events: the default source interface's functions, by dispatch id, from the type information }
procedure TOleControl.LoadEventNames;
begin
  FEventNames.Clear;
  var Info: IProvideClassInfo;
  var ClassInfo: ITypeInfo;
  if Failed(FUnknown.QueryInterface(IProvideClassInfo, Info)) or Failed(Info.GetClassInfo(ClassInfo)) then
    Exit;
  var Attributes: PTypeAttr;
  if Failed(ClassInfo.GetTypeAttr(@Attributes)) then
    Exit;
  try
    for var I := 0 to Attributes^.cImplTypes - 1 do
    begin
      var Flags: Integer;
      ClassInfo.GetImplTypeFlags(I, Flags);
      if (Flags and IMPLTYPEFLAG_FSOURCE <> 0) and (Flags and IMPLTYPEFLAG_FDEFAULT <> 0) then
      begin
        var RefType: HREFTYPE;
        var EventInfo: ITypeInfo;
        if Succeeded(ClassInfo.GetRefTypeOfImplType(I, RefType)) and Succeeded(ClassInfo.GetRefTypeInfo(RefType, EventInfo)) then
        begin
          var EventAttributes: PTypeAttr;
          if Succeeded(EventInfo.GetTypeAttr(@EventAttributes)) then
          try
            for var J := 0 to EventAttributes^.cFuncs - 1 do
            begin
              var Func: PFuncDesc;
              if Succeeded(EventInfo.GetFuncDesc(J, @Func)) then
              try
                var Name: WideString;
                var Count: Cardinal;
                var Names: array[0..0] of WideString;
                if Succeeded(EventInfo.GetNames(Func^.memid, @Names[0], 1, Count)) and (Count > 0) then
                  FEventNames.Values[IntToStr(Func^.memid)] := string(Names[0]);
              finally
                EventInfo.ReleaseFuncDesc(Func^);
              end;
            end;
          finally
            EventInfo.ReleaseTypeAttr(EventAttributes^);
          end;
        end;
      end;
    end;
  finally
    ClassInfo.ReleaseTypeAttr(Attributes^);
  end;
end;

function TOleControl.EventName(ADispId: Integer): string;
begin
  Result := FEventNames.Values[IntToStr(ADispId)];
end;

procedure TOleControl.DoEvent(ADispId: Integer; const AArguments: TArray<OleVariant>; var AResult: OleVariant);
begin
  if Assigned(FOnEvent) then
    FOnEvent(Self, ADispId, EventName(ADispId), AArguments, AResult);
end;

{ a call through the dispatch: the member by name, its arguments in the call's order }
function InvokeByName(const ADispatch: IDispatch; const AName: string; AFlags: Word;
  const AArguments: array of OleVariant): OleVariant;
var
  Name: PWideChar;
  DispId: Integer;
  Arguments: array of TVarData;
  Params: TOleDispParams;
  PutId: Integer;
  ExceptionInfo: EXCEPINFO;
  ErrorArgument: Cardinal;
begin
  Name := PWideChar(WideString(AName));
  OleCheck(ADispatch.GetIDsOfNames(GUID_NULL, @Name, 1, LOCALE_USER_DEFAULT, @DispId));
  SetLength(Arguments, Length(AArguments));
  { the arguments last first }
  for var I := 0 to High(AArguments) do
    Arguments[High(AArguments) - I] := TVarData(AArguments[I]);
  Params.rgvarg := if Length(Arguments) > 0 then @Arguments[0] else nil;
  Params.cArgs := Length(Arguments);
  Params.rgdispidNamedArgs := nil;
  Params.cNamedArgs := 0;
  PutId := -3;
  if AFlags = DISPATCH_PROPERTYPUT then
  begin
    Params.rgdispidNamedArgs := @PutId;
    Params.cNamedArgs := 1;
  end;
  Result := Unassigned;
  FillChar(ExceptionInfo, SizeOf(ExceptionInfo), 0);
  ErrorArgument := 0;
  var Status := ADispatch.Invoke(DispId, GUID_NULL, LOCALE_USER_DEFAULT, AFlags, Params, @Result, @ExceptionInfo, @ErrorArgument);
  if Status <> DISP_E_EXCEPTION then
  begin
    OleCheck(Status);
    Exit;
  end;
  { the control's own words }
  if Assigned(ExceptionInfo.pfnDeferredFillIn) then
    ExceptionInfo.pfnDeferredFillIn(@ExceptionInfo);
  var Said: string := ExceptionInfo.bstrDescription;
  var Source: string := ExceptionInfo.bstrSource;
  var HelpFile: string := ExceptionInfo.bstrHelpFile;
  SysFreeString(ExceptionInfo.bstrDescription);
  SysFreeString(ExceptionInfo.bstrSource);
  SysFreeString(ExceptionInfo.bstrHelpFile);
  var Code := if ExceptionInfo.scode <> 0 then HRESULT(ExceptionInfo.scode) else DISP_E_EXCEPTION;
  raise EOleException.Create(Said, Code, Source, HelpFile, ExceptionInfo.dwHelpContext);
end;

function TOleControl.GetOleProperty(const AName: string): OleVariant;
begin
  if FDispatch = nil then
    raise EOleControlError.Create('The control is not made: ' + AName);
  Result := InvokeByName(FDispatch, AName, DISPATCH_PROPERTYGET, []);
end;

procedure TOleControl.SetOleProperty(const AName: string; const AValue: OleVariant);
begin
  if FDispatch = nil then
    raise EOleControlError.Create('The control is not made: ' + AName);
  InvokeByName(FDispatch, AName, DISPATCH_PROPERTYPUT, [AValue]);
end;

function TOleControl.CallMethod(const AName: string; const AArguments: array of OleVariant): OleVariant;
begin
  if FDispatch = nil then
    raise EOleControlError.Create('The control is not made: ' + AName);
  Result := InvokeByName(FDispatch, AName, DISPATCH_METHOD, AArguments);
end;

{$ENDREGION}

function TOleControl.AutomationKind: TAutomationKind;
begin
  Result := akPane;
end;

end.
