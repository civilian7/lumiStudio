unit Vcl.AxCtrls;

{ A form as an ActiveX control: a library (.ocx) whose form other programs put in theirs - Excel, Access, .NET's
  Windows Forms, Delphi, an application of this platform (Vcl.OleControl.TOleControl). The form is an ordinary one,
  made in the designer; what the others see of it is marked:

    type
      TOrderForm = class(TForm)
      public
        [OleMember(1)] procedure Load(const ACustomer: string);
        [OleMember(2)] property Total: Currency read GetTotal;
        [OleEvent(1)] procedure Accepted(ANumber: Integer);
      end;

    procedure TOrderForm.Accepted(ANumber: Integer);
    begin
      FireOleEvent(Self, 1, [ANumber]);
    end;

    initialization
      RegisterActiveForm(TOrderForm, '(the class''s GUID, in braces)', 'Orders');

  Only what is marked can be called from outside. The numbers are the dispatch ids: a program built with the control
  keeps them, so a number, once given out, keeps its member. The type library is made of the marked members
  (WriteOleTypeLibrary): there is no .ridl file to keep in step with the form. Its GUID and those of the interfaces
  come from the class's own.

  The control runs in the container's process and message loop: Application.Run is not called. A container of 64 bits
  only: a library of this platform is a 64-bit one.

  Delphi's TActiveForm is another structure (an ancestor and a generated _TLB unit): its sources are not taken as they
  are. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Win.ComServ,
  Winapi.ActiveX,
  Vcl.Base.Forms;
{$ENDREGION}

type
  { a method or a property the container may use, with its dispatch id (1 and up) }
  OleMemberAttribute = class(TCustomAttribute)
  private
    FDispId: Integer;
  public
    constructor Create(ADispId: Integer);
    property DispId: Integer read FDispId;
  end;

  { an event of the control: a method of the form whose parameters are the event's. Its body calls FireOleEvent }
  OleEventAttribute = class(TCustomAttribute)
  private
    FDispId: Integer;
  public
    constructor Create(ADispId: Integer);
    property DispId: Integer read FDispId;
  end;

  EActiveForm = class(Exception);

{ AFormClass is an ActiveX control of this library: AClassId its GUID (as text, in braces), AName its name in the program id
  (<library>.<name>; '' the class's without the T). Raises EActiveForm for a member no container can use }
procedure RegisterActiveForm(AFormClass: TFormClass; const AClassId, ADescription: string; const AName: string = '');

{ the type library's name (the file's, unless given) and version }
procedure DescribeOleLibrary(const AName, ADescription: string; AMajor: Word = 1; AMinor: Word = 0);

{ the containers' handlers of the event ADispId are called. Nothing when the form is not in a container }
procedure FireOleEvent(AForm: TForm; ADispId: Integer; const AArguments: array of OleVariant);

{ the type library as a file: registering the library writes it beside the library, by this }
procedure WriteOleTypeLibrary(const AFileName: string);

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.TypInfo,
  System.Rtti,
  System.Win.ComObj,
  System.Win.Registry,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Base.Controls,
  Vcl.FormFile,
  Vcl.FormFile.Check;
{$ENDREGION}

const
  ContentsStream = 'Contents';
  { recomposes on a new size, cannot be linked to, active while it shows, wants its site first }
  ControlStatus = OLEMISC_RECOMPOSEONRESIZE or OLEMISC_CANTLINKINSIDE or OLEMISC_INSIDEOUT or
    OLEMISC_ACTIVATEWHENVISIBLE or OLEMISC_SETCLIENTSITEFIRST;
  ControlCategory = '{40FC6ED4-2438-11CF-A3DB-080036F12502}';
  StdOleLibrary: TGUID = '{00020430-0000-0000-C000-000000000046}';
  { how often the actions' state is asked for, there being no idle time of our own }
  UpdateInterval = 200;
  FDispatchable = $1000;
  FCanCreate = 2;

type
  TOleMemberKind = (omMethod, omProperty, omEvent);

  { one marked member: what the dispatch and the type library need of it }
  TOleMember = record
    DispId: Integer;
    Name: string;
    Kind: TOleMemberKind;
    Method: TRttiMethod;
    Prop: TRttiProperty;
    ParamNames: TArray<string>;
    ParamTypes: TArray<PTypeInfo>;
    ResultType: PTypeInfo;
    CanRead: Boolean;
    CanWrite: Boolean;
  end;

  { a registered form class }
  TActiveFormKind = class
  public
    FormClass: TFormClass;
    ClassId: TGUID;
    MembersId: TGUID;
    EventsId: TGUID;
    Name: string;
    Description: string;
    Context: TRttiContext;
    Members: TArray<TOleMember>;
    Events: TArray<TOleMember>;
    procedure ReadMembers;
    function Find(ADispId: Integer; AWrite: Boolean; out AMember: TOleMember): Boolean;
  end;

  TActiveFormFactory = class(TComObjectFactory)
  private
    FKind: TActiveFormKind;
  public
    function CreateComObject(const Controller: IUnknown): TComObject; override;
    procedure UpdateRegistry(ARegister: Boolean); override;
  end;

  TActiveFormObject = class;

  { where a container's event handlers are attached }
  TEventPoint = class(TInterfacedObject, IConnectionPoint)
  private
    FOwner: TActiveFormObject;
    FSinks: TDictionary<Cardinal, IDispatch>;
    FLastCookie: Cardinal;
  public
    constructor Create(AOwner: TActiveFormObject);
    destructor Destroy; override;
    procedure Detach;
    procedure Fire(ADispId: Integer; const AArguments: array of OleVariant);
    function GetConnectionInterface(out pIID: TGUID): HRESULT; stdcall;
    function GetConnectionPointContainer(out ppCPC: IConnectionPointContainer): HRESULT; stdcall;
    function Advise(pUnkSink: IUnknown; out pdwCookie: Cardinal): HRESULT; stdcall;
    function Unadvise(dwCookie: Cardinal): HRESULT; stdcall;
    function EnumConnections(out ppEnum: IEnumConnections): HRESULT; stdcall;
  end;

  { the one event point, as an enumeration }
  TEventPointEnum = class(TInterfacedObject, IEnumConnectionPoints)
  private
    FPoint: IConnectionPoint;
    FDone: Boolean;
  public
    constructor Create(const APoint: IConnectionPoint; ADone: Boolean);
    function Next(cConnections: Longint; out ppCP; pcFetched: PLongint): HRESULT; stdcall;
    function Skip(cConnections: Longint): HRESULT; stdcall;
    function Reset: HRESULT; stdcall;
    function Clone(out ppEnum: IEnumConnectionPoints): HRESULT; stdcall;
  end;

  { the control: the container's side of one form }
  TActiveFormObject = class(TComObject, IDispatch, IOleObject, IOleControl, IOleWindow, IOleInPlaceObject,
    IOleInPlaceActiveObject, IViewObject, IViewObject2, IPersist, IPersistStreamInit, IPersistStorage, IPersistPropertyBag,
    IConnectionPointContainer, IProvideClassInfo, IProvideClassInfo2)
  private
    FKind: TActiveFormKind;
    FForm: TForm;
    { the form's window, once it has one: Handle would make it }
    FWindow: HWND;
    FSite: IOleClientSite;
    FInPlaceSite: IOleInPlaceSite;
    FFrame: IOleInPlaceFrame;
    FDocument: IOleInPlaceUIWindow;
    FPoint: TEventPoint;
    FPointIntf: IConnectionPoint;
    FAdvise: IOleAdviseHolder;
    FViewSink: IAdviseSink;
    FViewAspects: Cardinal;
    FViewFlags: Cardinal;
    { in HIMETRIC (0.01 mm), as the containers count }
    FExtent: TSize;
    FFrozenEvents: Integer;
    FDirty: Boolean;
    FActive: Boolean;
    FUIActive: Boolean;
    function Activate(AWithUI: Boolean; AParent: HWND; const APlace: TRect): HRESULT;
    procedure ActivateUI;
    procedure Deactivate;
    procedure Place(const APlace: TRect);
    function ValuesText: string;
    procedure SetValuesText(const AText: string);
    function ReadValues(const AStream: IStream): HRESULT;
    function WriteValues(const AStream: IStream): HRESULT;
  public
    destructor Destroy; override;
    procedure MakeForm(AKind: TActiveFormKind);
    function ObjQueryInterface(constref IID: TGUID; out Obj): HRESULT; override; stdcall;
    { IDispatch }
    function GetTypeInfoCount(out Count: Longint): HRESULT; stdcall;
    function GetTypeInfo(Index, LocaleID: Longint; out TypeInfo): HRESULT; stdcall;
    function GetIDsOfNames(const IID: TGUID; Names: Pointer; NameCount, LocaleID: Longint; DispIDs: Pointer): HRESULT; stdcall;
    function Invoke(DispID: Longint; const IID: TGUID; LocaleID: Longint; Flags: Word; var Params;
      VarResult, ExcepInfo, ArgErr: Pointer): HRESULT; stdcall;
    { IOleObject }
    function SetClientSite(pClientSite: IOleClientSite): HRESULT; stdcall;
    function GetClientSite(out ppClientSite: IOleClientSite): HRESULT; stdcall;
    function SetHostNames(szContainerApp: PWSTR; szContainerObj: PWSTR): HRESULT; stdcall;
    function Close(dwSaveOption: Cardinal): HRESULT; stdcall;
    function SetMoniker(dwWhichMoniker: Cardinal; pmk: IMoniker): HRESULT; stdcall;
    function GetMoniker(dwAssign: Cardinal; dwWhichMoniker: Cardinal; out ppmk: IMoniker): HRESULT; stdcall;
    function InitFromData(pDataObject: IDataObject; fCreation: BOOL; dwReserved: Cardinal): HRESULT; stdcall;
    function GetClipboardData(dwReserved: Cardinal; out ppDataObject: IDataObject): HRESULT; stdcall;
    function DoVerb(iVerb: Integer; constref lpmsg: MSG; pActiveSite: IOleClientSite; lindex: Integer; hwndParent: HWND;
      constref lprcPosRect: TRect): HRESULT; stdcall;
    function EnumVerbs(out ppEnumOleVerb: IEnumOLEVERB): HRESULT; stdcall;
    function UpdateObject: HRESULT; stdcall;
    function IOleObject.Update = UpdateObject;
    function IsUpToDate: HRESULT; stdcall;
    function GetUserClassID(out pClsid: TGUID): HRESULT; stdcall;
    function GetUserType(dwFormOfType: Cardinal; out pszUserType: PWSTR): HRESULT; stdcall;
    function SetExtent(dwDrawAspect: DVASPECT; constref psizel: TSize): HRESULT; stdcall;
    function GetObjectExtent(dwDrawAspect: DVASPECT; out psizel: TSize): HRESULT; stdcall;
    function IOleObject.GetExtent = GetObjectExtent;
    function Advise(pAdvSink: IAdviseSink; out pdwConnection: Cardinal): HRESULT; stdcall;
    function Unadvise(dwConnection: Cardinal): HRESULT; stdcall;
    function EnumAdvise(out ppenumAdvise: IEnumSTATDATA): HRESULT; stdcall;
    function GetMiscStatus(dwAspect: DVASPECT; out pdwStatus: OLEMISC): HRESULT; stdcall;
    function SetColorScheme(pLogpal: PLOGPALETTE): HRESULT; stdcall;
    { IOleControl }
    function GetControlInfo(var pCI: CONTROLINFO): HRESULT; stdcall;
    function OnMnemonic(constref pMsg: MSG): HRESULT; stdcall;
    function OnAmbientPropertyChange(dispID: Integer): HRESULT; stdcall;
    function FreezeEvents(bFreeze: BOOL): HRESULT; stdcall;
    { IOleWindow, IOleInPlaceObject, IOleInPlaceActiveObject }
    function GetWindow(out phwnd: HWND): HRESULT; stdcall;
    function ContextSensitiveHelp(fEnterMode: BOOL): HRESULT; stdcall;
    function InPlaceDeactivate: HRESULT; stdcall;
    function UIDeactivate: HRESULT; stdcall;
    function SetObjectRects(constref lprcPosRect: TRect; constref lprcClipRect: TRect): HRESULT; stdcall;
    function ReactivateAndUndo: HRESULT; stdcall;
    function TranslateKey(lpmsg: PMSG): HRESULT; stdcall;
    function IOleInPlaceActiveObject.TranslateAccelerator = TranslateKey;
    function OnFrameWindowActivate(fActivate: BOOL): HRESULT; stdcall;
    function OnDocWindowActivate(fActivate: BOOL): HRESULT; stdcall;
    function ResizeBorder(constref prcBorder: TRect; pUIWindow: IOleInPlaceUIWindow; fFrameWindow: BOOL): HRESULT; stdcall;
    function EnableModeless(fEnable: BOOL): HRESULT; stdcall;
    { IViewObject2 }
    function Draw(dwDrawAspect: DVASPECT; lindex: Integer; pvAspect: Pointer; ptd: PDVTARGETDEVICE; hdcTargetDev: HDC;
      hdcDraw: HDC; lprcBounds: PRECTL; lprcWBounds: PRECTL; pfnContinue: NativeInt; dwContinue: NativeUInt): HRESULT; stdcall;
    function GetColorSet(dwDrawAspect: DVASPECT; lindex: Integer; pvAspect: Pointer; ptd: PDVTARGETDEVICE; hicTargetDev: HDC;
      ppColorSet: PPLOGPALETTE): HRESULT; stdcall;
    function Freeze(dwDrawAspect: DVASPECT; lindex: Integer; pvAspect: Pointer; out pdwFreeze: Cardinal): HRESULT; stdcall;
    function Unfreeze(dwFreeze: Cardinal): HRESULT; stdcall;
    function SetViewAdvise(aspects: DVASPECT; aAdvf: Cardinal; pAdvSink: IAdviseSink): HRESULT; stdcall;
    function IViewObject.SetAdvise = SetViewAdvise;
    function IViewObject2.SetAdvise = SetViewAdvise;
    function GetViewAdvise(pAspects: PCardinal; pAdvf: PCardinal; out ppAdvSink: IAdviseSink): HRESULT; stdcall;
    function IViewObject.GetAdvise = GetViewAdvise;
    function IViewObject2.GetAdvise = GetViewAdvise;
    function GetViewExtent(dwDrawAspect: DVASPECT; lindex: Integer; ptd: PDVTARGETDEVICE; out lpsizel: TSize): HRESULT; stdcall;
    function IViewObject2.GetExtent = GetViewExtent;
    { IPersistStreamInit, IPersistStorage, IPersistPropertyBag }
    function GetClassID(out pClassID: TGUID): HRESULT; stdcall;
    function IsDirty: HRESULT; stdcall;
    function InitNew: HRESULT; stdcall;
    function LoadStream(pStm: IStream): HRESULT; stdcall;
    function IPersistStreamInit.Load = LoadStream;
    function SaveStream(pStm: IStream; fClearDirty: BOOL): HRESULT; stdcall;
    function IPersistStreamInit.Save = SaveStream;
    function GetSizeMax(out pCbSize: UInt64): HRESULT; stdcall;
    function InitNewStorage(pStg: IStorage): HRESULT; stdcall;
    function IPersistStorage.InitNew = InitNewStorage;
    function LoadStorage(pStg: IStorage): HRESULT; stdcall;
    function IPersistStorage.Load = LoadStorage;
    function SaveStorage(pStgSave: IStorage; fSameAsLoad: BOOL): HRESULT; stdcall;
    function IPersistStorage.Save = SaveStorage;
    function SaveCompleted(pStgNew: IStorage): HRESULT; stdcall;
    function HandsOffStorage: HRESULT; stdcall;
    function LoadBag(const pPropBag: IPropertyBag; const pErrorLog: IErrorLog): HRESULT; stdcall;
    function IPersistPropertyBag.Load = LoadBag;
    function SaveBag(const pPropBag: IPropertyBag; fClearDirty: BOOL; fSaveAllProperties: BOOL): HRESULT; stdcall;
    function IPersistPropertyBag.Save = SaveBag;
    { IConnectionPointContainer }
    function EnumConnectionPoints(out ppEnum: IEnumConnectionPoints): HRESULT; stdcall;
    function FindConnectionPoint(constref riid: TGUID; out ppCP: IConnectionPoint): HRESULT; stdcall;
    { IProvideClassInfo2 }
    function GetClassInfo(out ppTI: ITypeInfo): HRESULT; stdcall;
    function GetGUID(dwGuidKind: Cardinal; out pGUID: TGUID): HRESULT; stdcall;
  end;

var
  Kinds: TObjectList<TActiveFormKind> = nil;
  Objects: TList<TActiveFormObject> = nil;
  LibraryName: string = '';
  LibraryDescription: string = '';
  LibraryMajor: Word = 1;
  LibraryMinor: Word = 0;
  { of the marked members, made when it is first asked for }
  MemoryLibrary: ITypeLib = nil;
  UpdateTimer: UINT_PTR = 0;

{$REGION 'values'}

{ the automation type of a parameter, a property or a result; VT_EMPTY: a container cannot give or take it }
function VarTypeOf(AType: PTypeInfo): TVarType;
begin
  if AType = nil then
    Exit(varEmpty);
  if AType = TypeInfo(TDateTime) then
    Exit(varDate);
  if AType = TypeInfo(Currency) then
    Exit(varCurrency);
  if (AType = TypeInfo(Boolean)) or (AType = TypeInfo(WordBool)) or (AType = TypeInfo(LongBool)) or
    (AType = TypeInfo(ByteBool)) then
    Exit(varBoolean);
  case AType^.Kind of
    tkInteger, tkEnumeration:
      Result := varInteger;
    tkInt64:
      Result := varInt64;
    tkFloat:
      Result := if GetTypeData(AType)^.FloatType = ftSingle then varSingle else varDouble;
    tkAString, tkUString, tkWString, tkSString, tkLString:
      Result := varOleStr;
    tkVariant:
      Result := varVariant;
  else
    Result := varEmpty;
  end;
end;

function ValueOf(const AValue: OleVariant; AType: PTypeInfo): TValue;
begin
  { an argument by reference: what it refers to }
  var Plain: OleVariant := VarAsType(AValue, VarType(AValue) and varTypeMask);
  case VarTypeOf(AType) of
    varVariant:
      begin
        var Whole: Variant := Plain;
        Result := TValue.From(AType, @Whole);
      end;
    varBoolean:
      Result := TValue.FromOrdinal(AType, Ord(Boolean(Plain)));
    varInteger, varInt64:
      Result := TValue.FromOrdinal(AType, Int64(Plain));
    varDate:
      begin
        var Moment: TDateTime := Plain;
        Result := TValue.From(AType, @Moment);
      end;
    varCurrency:
      begin
        var Amount: Currency := Plain;
        Result := TValue.From(AType, @Amount);
      end;
    varSingle:
      begin
        var Short: Single := Plain;
        Result := TValue.From(AType, @Short);
      end;
    varDouble:
      begin
        var Long: Double := Plain;
        Result := TValue.From(AType, @Long);
      end;
  else
    Result := string(Plain);
  end;
end;

function VariantOf(const AValue: TValue; AType: PTypeInfo): OleVariant;
begin
  case VarTypeOf(AType) of
    varEmpty:
      Result := Unassigned;
    varVariant:
      Result := AValue.AsVariant;
    varBoolean:
      Result := AValue.AsOrdinal <> 0;
    varInteger:
      Result := Integer(AValue.AsOrdinal);
    varInt64:
      Result := AValue.AsOrdinal;
    varDate:
      Result := TDateTime(PDateTime(AValue.GetReferenceToRawData)^);
    varCurrency:
      Result := PCurrency(AValue.GetReferenceToRawData)^;
    varSingle:
      Result := PSingle(AValue.GetReferenceToRawData)^;
    varDouble:
      Result := Double(AValue.AsExtended);
  else
    Result := WideString(AValue.AsString);
  end;
end;

{ a GUID of another's: the same for the same two, in every build }
function DerivedId(const AId: TGUID; const APurpose: string): TGUID;
const
  Prime = QWord(1099511628211);
begin
  var Halves: array[0..1] of QWord;
  Halves[0] := QWord($CBF29CE484222325);
  Halves[1] := QWord($84222325CBF29CE4);
  var Bytes := TEncoding.UTF8.GetBytes(GUIDToString(AId) + LowerCase(APurpose));
  {$push}{$Q-}{$R-}
  for var I := 0 to High(Bytes) do
  begin
    Halves[0] := (Halves[0] xor Bytes[I]) * Prime;
    Halves[1] := (Halves[1] xor Bytes[High(Bytes) - I] xor (Halves[0] shr 32)) * Prime;
  end;
  {$pop}
  Move(Halves, Result, SizeOf(Result));
  { a version 8 GUID (made by a rule of one's own), of the usual variant }
  Result.D3 := (Result.D3 and $0FFF) or $8000;
  Result.D4[0] := (Result.D4[0] and $3F) or $80;
end;

{$ENDREGION}

{$REGION 'attributes and registration'}

constructor OleMemberAttribute.Create(ADispId: Integer);
begin
  inherited Create;
  FDispId := ADispId;
end;

constructor OleEventAttribute.Create(ADispId: Integer);
begin
  inherited Create;
  FDispId := ADispId;
end;

procedure TActiveFormKind.ReadMembers;

  procedure Add(var AList: TArray<TOleMember>; const AMember: TOleMember);
  begin
    var Where := FormClass.ClassName + '.' + AMember.Name + ': ';
    if AMember.DispId < 1 then
      raise EActiveForm.Create(Where + 'the number of an OleMember or OleEvent is 1 or more');
    for var Other in AList do
      if Other.DispId = AMember.DispId then
        raise EActiveForm.CreateFmt('%s%s has the number %d too', [Where, Other.Name, AMember.DispId])
      else if SameText(Other.Name, AMember.Name) then
        raise EActiveForm.Create(Where + 'the name is there twice (a container has no overloaded methods)');
    for var I := 0 to High(AMember.ParamTypes) do
      if VarTypeOf(AMember.ParamTypes[I]) = varEmpty then
        raise EActiveForm.CreateFmt('%sno container can give the parameter %s', [Where, AMember.ParamNames[I]]);
    if Assigned(AMember.ResultType) and (VarTypeOf(AMember.ResultType) = varEmpty) then
      raise EActiveForm.CreateFmt('%sno container can take a value of %s', [Where, string(AMember.ResultType^.Name)]);
    AList := AList + [AMember];
  end;

begin
  Context := TRttiContext.Create;
  var Kind := Context.GetType(FormClass);
  for var Method in Kind.GetMethods do
    for var Attribute in Method.GetAttributes do
    begin
      if not ((Attribute is OleMemberAttribute) or (Attribute is OleEventAttribute)) then
        Continue;
      var Member := Default(TOleMember);
      Member.Name := Method.Name;
      Member.Method := Method;
      for var Param in Method.GetParameters do
      begin
        if (pfVar in Param.Flags) or (pfOut in Param.Flags) then
          raise EActiveForm.CreateFmt('%s.%s: the parameter %s cannot be a var or an out', [FormClass.ClassName, Method.Name,
            Param.Name]);
        Member.ParamNames := Member.ParamNames + [Param.Name];
        Member.ParamTypes := Member.ParamTypes + [if Assigned(Param.ParamType) then Param.ParamType.Handle else nil];
      end;
      if Assigned(Method.ReturnType) then
        Member.ResultType := Method.ReturnType.Handle;
      if Attribute is OleEventAttribute then
      begin
        Member.Kind := omEvent;
        Member.DispId := OleEventAttribute(Attribute).DispId;
        Member.ResultType := nil;
        Add(Events, Member);
      end
      else
      begin
        Member.Kind := omMethod;
        Member.DispId := OleMemberAttribute(Attribute).DispId;
        Add(Members, Member);
      end;
    end;
  for var Prop in Kind.GetProperties do
    for var Attribute in Prop.GetAttributes do
      if Attribute is OleMemberAttribute then
      begin
        var Member := Default(TOleMember);
        Member.Name := Prop.Name;
        Member.Kind := omProperty;
        Member.Prop := Prop;
        Member.DispId := OleMemberAttribute(Attribute).DispId;
        Member.ResultType := Prop.PropertyType.Handle;
        Member.CanRead := Prop.IsReadable;
        Member.CanWrite := Prop.IsWritable;
        Add(Members, Member);
      end;
end;

function TActiveFormKind.Find(ADispId: Integer; AWrite: Boolean; out AMember: TOleMember): Boolean;
begin
  Result := False;
  for var Member in Members do
    if (Member.DispId = ADispId) and (not AWrite or (Member.Kind = omProperty)) then
    begin
      AMember := Member;
      Exit(True);
    end;
end;

procedure DescribeOleLibrary(const AName, ADescription: string; AMajor, AMinor: Word);
begin
  LibraryName := AName;
  LibraryDescription := ADescription;
  LibraryMajor := AMajor;
  LibraryMinor := AMinor;
  ComServer.SetServerName(AName);
  MemoryLibrary := nil;
end;

procedure RegisterActiveForm(AFormClass: TFormClass; const AClassId, ADescription, AName: string);
begin
  var Kind := TActiveFormKind.Create;
  try
    Kind.FormClass := AFormClass;
    Kind.ClassId := StringToGUID(AClassId);
    Kind.MembersId := DerivedId(Kind.ClassId, 'members');
    Kind.EventsId := DerivedId(Kind.ClassId, 'events');
    Kind.Description := ADescription;
    Kind.Name := AName;
    if Kind.Name = '' then
      Kind.Name := if UpperCase(Copy(AFormClass.ClassName, 1, 1)) = 'T' then Copy(AFormClass.ClassName, 2, MaxInt)
        else AFormClass.ClassName;
    Kind.ReadMembers;
  except
    Kind.Free;
    raise;
  end;
  Kinds.Add(Kind);
  { the forms' file("...") values are beside the library, not beside the container's program }
  if FormFileBaseDir = '' then
    FormFileBaseDir := ExtractFilePath(ComServer.ServerFileName);
  MemoryLibrary := nil;
  TActiveFormFactory.Create(ComServer, TActiveFormObject, Kind.ClassId, Kind.Name, ADescription, ciMultiInstance,
    tmApartment).FKind := Kind;
end;

{$ENDREGION}

{$REGION 'type library'}

function MakeTypeLibrary(const AFileName: string): ICreateTypeLib2;

  procedure AddMembers(const AInfo: ICreateTypeInfo; const AMembers: TArray<TOleMember>);
  begin
    var Index := 0;

    var AddOne := procedure(const AMember: TOleMember; AInvoke: INVOKEKIND)
      begin
        var Func := Default(FUNCDESC);
        Func.memid := AMember.DispId;
        Func.funckind := FUNC_DISPATCH;
        Func.invkind := AInvoke;
        Func.callconv := CC_STDCALL;
        var Types := AMember.ParamTypes;
        if AInvoke = INVOKE_PROPERTYPUT then
          Types := [AMember.ResultType];
        var Params: TArray<ELEMDESC> := nil;
        SetLength(Params, Length(Types));
        for var I := 0 to High(Types) do
        begin
          Params[I].tdesc.vt := VARENUM(VarTypeOf(Types[I]));
          Params[I].paramdesc.wParamFlags := PARAMFLAG_FIN;
        end;
        Func.cParams := Length(Params);
        if Length(Params) > 0 then
          Func.lprgelemdescParam := @Params[0];
        Func.elemdescFunc.tdesc.vt := if Assigned(AMember.ResultType) and (AInvoke <> INVOKE_PROPERTYPUT) then
          VARENUM(VarTypeOf(AMember.ResultType)) else VT_VOID;
        OleCheck(AInfo.AddFuncDesc(Index, Func));
        { the name, then the parameters'. The value a property is given has none }
        var Texts: TArray<string> := [AMember.Name] + AMember.ParamNames;
        var Names: TArray<PWideChar> := nil;
        for var Text in Texts do
          Names := Names + [PWideChar(Text)];
        OleCheck(AInfo.SetFuncAndParamNames(Index, @Names[0], Length(Names)));
        Inc(Index);
      end;

    for var Member in AMembers do
      if Member.Kind <> omProperty then
        AddOne(Member, INVOKE_FUNC)
      else
      begin
        if Member.CanRead then
          AddOne(Member, INVOKE_PROPERTYGET);
        if Member.CanWrite then
          AddOne(Member, INVOKE_PROPERTYPUT);
      end;
  end;

begin
  if Kinds.Count = 0 then
    raise EActiveForm.Create('no form of the library is registered (RegisterActiveForm)');
  OleCheck(CreateTypeLib2(SYS_WIN64, PWideChar(AFileName), Result));
  var Name := if LibraryName <> '' then LibraryName else ComServer.ServerName;
  OleCheck(Result.SetName(PWideChar(Name)));
  OleCheck(Result.SetGuid(DerivedId(Kinds[0].ClassId, 'library')));
  OleCheck(Result.SetVersion(LibraryMajor, LibraryMinor));
  OleCheck(Result.SetLcid(0));
  if LibraryDescription <> '' then
    OleCheck(Result.SetDocString(PWideChar(LibraryDescription)));

  { IDispatch, what both interfaces are }
  var StdOle: ITypeLib;
  OleCheck(LoadRegTypeLib(StdOleLibrary, 2, 0, 0, StdOle));
  var Dispatch: ITypeInfo;
  OleCheck(StdOle.GetTypeInfoOfGuid(IDispatch, Dispatch));

  for var Kind in Kinds do
  begin
    var Interfaces: array[0..1] of ICreateTypeInfo;
    for var I := 0 to 1 do
    begin
      var InterfaceName := if I = 0 then 'I' + Kind.Name else 'I' + Kind.Name + 'Events';
      OleCheck(Result.CreateTypeInfo(PWideChar(InterfaceName), TKIND_DISPATCH, Interfaces[I]));
      OleCheck(Interfaces[I].SetGuid(if I = 0 then Kind.MembersId else Kind.EventsId));
      OleCheck(Interfaces[I].SetTypeFlags(FDispatchable));
      var Parent: Cardinal := 0;
      OleCheck(Interfaces[I].AddRefTypeInfo(Dispatch, @Parent));
      OleCheck(Interfaces[I].AddImplType(0, Parent));
      AddMembers(Interfaces[I], if I = 0 then Kind.Members else Kind.Events);
      OleCheck(Interfaces[I].LayOut);
    end;

    var ControlClass: ICreateTypeInfo;
    OleCheck(Result.CreateTypeInfo(PWideChar(Kind.Name), TKIND_COCLASS, ControlClass));
    OleCheck(ControlClass.SetGuid(Kind.ClassId));
    OleCheck(ControlClass.SetTypeFlags(Cardinal(TYPEFLAG_FCONTROL) or FCanCreate));
    if Kind.Description <> '' then
      OleCheck(ControlClass.SetDocString(PWideChar(Kind.Description)));
    for var I := 0 to 1 do
    begin
      var Reference: Cardinal := 0;
      OleCheck(ControlClass.AddRefTypeInfo(Interfaces[I] as ITypeInfo, @Reference));
      OleCheck(ControlClass.AddImplType(I, Reference));
      OleCheck(ControlClass.SetImplTypeFlags(I, if I = 0 then IMPLTYPEFLAG_FDEFAULT
        else IMPLTYPEFLAG_FDEFAULT or IMPLTYPEFLAG_FSOURCE));
    end;
    OleCheck(ControlClass.LayOut);
  end;
end;

function TypeLibrary: ITypeLib;
begin
  if not Assigned(MemoryLibrary) then
    MemoryLibrary := MakeTypeLibrary('') as ITypeLib;
  Result := MemoryLibrary;
end;

procedure WriteOleTypeLibrary(const AFileName: string);
begin
  OleCheck(MakeTypeLibrary(AFileName).SaveAllChanges);
end;

type
  TTypeLibraryWriter = class
    { registering: the library as a file beside the program's }
    procedure Needed(ASender: TObject);
  end;

var
  Writer: TTypeLibraryWriter = nil;

procedure TTypeLibraryWriter.Needed(ASender: TObject);
begin
  if Kinds.Count = 0 then
    Exit;
  var FileName := ChangeFileExt(ComServer.ServerFileName, '.tlb');
  var Written: ITypeLib := nil;
  { the one of an earlier registration keeps its file open }
  ComServer.SetTypeLib(nil, '');
  WriteOleTypeLibrary(FileName);
  OleCheck(LoadTypeLib(PWideChar(FileName), Written));
  ComServer.SetTypeLib(Written, FileName);
end;

{$ENDREGION}

{$REGION 'TActiveFormFactory'}

function TActiveFormFactory.CreateComObject(const Controller: IUnknown): TComObject;
begin
  if Assigned(Controller) then
    raise EOleSysError.Create('', CLASS_E_NOAGGREGATION, 0);
  Result := TActiveFormObject.CreateFromFactory(Self, nil);
  try
    TActiveFormObject(Result).MakeForm(FKind);
  except
    Result.Free;
    raise;
  end;
end;

procedure TActiveFormFactory.UpdateRegistry(ARegister: Boolean);
begin
  var Key := 'CLSID\' + GUIDToString(ClassID);
  if not ARegister then
  begin
    { what is below the key first, as the inherited one deletes the key }
    for var Below in ['Control', 'MiscStatus\1', 'MiscStatus', 'TypeLib', 'Version', 'Programmable',
      'Implemented Categories\' + ControlCategory, 'Implemented Categories'] do
      DeleteRegKey(Key + '\' + Below);
    inherited UpdateRegistry(False);
    { the library's number is enough: its file may be gone. One that is not there is none to take out }
    var LibraryId := DerivedId(Kinds[0].ClassId, 'library');
    UnRegisterTypeLib(LibraryId, LibraryMajor, LibraryMinor, 0, SYS_WIN64);
    Exit;
  end;

  inherited UpdateRegistry(True);
  CreateRegKey(Key + '\Control', '', '');
  CreateRegKey(Key + '\Programmable', '', '');
  CreateRegKey(Key + '\MiscStatus', '', '0');
  CreateRegKey(Key + '\MiscStatus\1', '', IntToStr(Cardinal(ControlStatus)));
  CreateRegKey(Key + '\TypeLib', '', GUIDToString(DerivedId(Kinds[0].ClassId, 'library')));
  CreateRegKey(Key + '\Version', '', Format('%d.%d', [LibraryMajor, LibraryMinor]));
  CreateRegKey(Key + '\Implemented Categories\' + ControlCategory, '', '');
end;

{$ENDREGION}

{$REGION 'events'}

constructor TEventPoint.Create(AOwner: TActiveFormObject);
begin
  inherited Create;
  FOwner := AOwner;
  FSinks := TDictionary<Cardinal, IDispatch>.Create;
end;

destructor TEventPoint.Destroy;
begin
  FSinks.Free;
  inherited Destroy;
end;

procedure TEventPoint.Detach;
begin
  FOwner := nil;
  FSinks.Clear;
end;

procedure TEventPoint.Fire(ADispId: Integer; const AArguments: array of OleVariant);
begin
  if FSinks.Count = 0 then
    Exit;
  { the last argument first, as a dispatch call has them }
  var Values: TArray<OleVariant> := nil;
  for var I := High(AArguments) downto 0 do
    Values := Values + [AArguments[I]];
  var Params := Default(DISPPARAMS);
  Params.cArgs := Length(Values);
  if Length(Values) > 0 then
    Params.rgvarg := PVARIANT_(@Values[0]);
  { a handler may attach or detach one }
  for var Sink in FSinks.Values.ToArray do
    Sink.Invoke(ADispId, GUID_NULL, GetUserDefaultLCID, DISPATCH_METHOD, Params, nil, nil, nil);
end;

function TEventPoint.GetConnectionInterface(out pIID: TGUID): HRESULT;
begin
  if not Assigned(FOwner) then
    Exit(E_UNEXPECTED);
  pIID := FOwner.FKind.EventsId;
  Result := S_OK;
end;

function TEventPoint.GetConnectionPointContainer(out ppCPC: IConnectionPointContainer): HRESULT;
begin
  if not Assigned(FOwner) then
    Exit(E_UNEXPECTED);
  ppCPC := FOwner;
  Result := S_OK;
end;

function TEventPoint.Advise(pUnkSink: IUnknown; out pdwCookie: Cardinal): HRESULT;
begin
  pdwCookie := 0;
  if not Assigned(FOwner) then
    Exit(E_UNEXPECTED);
  if not Assigned(pUnkSink) then
    Exit(E_POINTER);
  var Sink: IDispatch := nil;
  if Failed(pUnkSink.QueryInterface(FOwner.FKind.EventsId, Sink)) and Failed(pUnkSink.QueryInterface(IDispatch, Sink)) then
    Exit(CONNECT_E_CANNOTCONNECT);
  Inc(FLastCookie);
  FSinks.Add(FLastCookie, Sink);
  pdwCookie := FLastCookie;
  Result := S_OK;
end;

function TEventPoint.Unadvise(dwCookie: Cardinal): HRESULT;
begin
  if not FSinks.ContainsKey(dwCookie) then
    Exit(CONNECT_E_NOCONNECTION);
  FSinks.Remove(dwCookie);
  Result := S_OK;
end;

function TEventPoint.EnumConnections(out ppEnum: IEnumConnections): HRESULT;
begin
  ppEnum := nil;
  Result := E_NOTIMPL;
end;

constructor TEventPointEnum.Create(const APoint: IConnectionPoint; ADone: Boolean);
begin
  inherited Create;
  FPoint := APoint;
  FDone := ADone;
end;

function TEventPointEnum.Next(cConnections: Longint; out ppCP; pcFetched: PLongint): HRESULT;
begin
  Pointer(ppCP) := nil;
  var Count := 0;
  if (cConnections > 0) and not FDone then
  begin
    IConnectionPoint(ppCP) := FPoint;
    FDone := True;
    Count := 1;
  end;
  if Assigned(pcFetched) then
    pcFetched^ := Count;
  Result := if Count = cConnections then S_OK else S_FALSE;
end;

function TEventPointEnum.Skip(cConnections: Longint): HRESULT;
begin
  Result := if (cConnections = 0) or ((cConnections = 1) and not FDone) then S_OK else S_FALSE;
  if cConnections > 0 then
    FDone := True;
end;

function TEventPointEnum.Reset: HRESULT;
begin
  FDone := False;
  Result := S_OK;
end;

function TEventPointEnum.Clone(out ppEnum: IEnumConnectionPoints): HRESULT;
begin
  ppEnum := TEventPointEnum.Create(FPoint, FDone);
  Result := S_OK;
end;

procedure FireOleEvent(AForm: TForm; ADispId: Integer; const AArguments: array of OleVariant);
begin
  for var Item in Objects do
    if Item.FForm = AForm then
    begin
      if Item.FFrozenEvents = 0 then
      begin
        { kept while its handlers run: one may let the control go }
        var Kept: IConnectionPoint := Item.FPointIntf;
        TEventPoint(Item.FPoint).Fire(ADispId, AArguments);
        Kept := nil;
      end;
      Exit;
    end;
end;

{$ENDREGION}

{$REGION 'TActiveFormObject: the form'}

{ the actions' state, asked for as an application does when it has nothing else to do }
procedure UpdateOnTimer(AWindow: HWND; AMessage: UINT; AId: UINT_PTR; ATime: DWORD); stdcall;
begin
  try
    if Assigned(ActionIdleHook) then
      ActionIdleHook();
    CheckSynchronize;
  except
    on E: Exception do
      Application.HandleException(E);
  end;
end;

function HimetricOf(APixels: Integer): Integer;
begin
  Result := MulDiv(APixels, 2540, GetDpiForSystem);
end;

function PixelsOf(AHimetric: Integer): Integer;
begin
  Result := MulDiv(AHimetric, GetDpiForSystem, 2540);
end;

procedure TActiveFormObject.MakeForm(AKind: TActiveFormKind);
begin
  FKind := AKind;
  FPoint := TEventPoint.Create(Self);
  FPointIntf := FPoint;
  Objects.Add(Self);
  FForm := AKind.FormClass.Create(nil);
  FExtent.cx := HimetricOf(Round(FForm.Width));
  FExtent.cy := HimetricOf(Round(FForm.Height));
  if UpdateTimer = 0 then
    UpdateTimer := SetTimer(0, 0, UpdateInterval, @UpdateOnTimer);
end;

destructor TActiveFormObject.Destroy;
begin
  if Assigned(FPoint) then
    FPoint.Detach;
  if Assigned(Objects) then
    Objects.Remove(Self);
  FActive := False;
  FreeAndNil(FForm);
  if Assigned(Objects) and (Objects.Count = 0) and (UpdateTimer <> 0) then
  begin
    KillTimer(0, UpdateTimer);
    UpdateTimer := 0;
  end;
  inherited Destroy;
end;

function TActiveFormObject.ObjQueryInterface(constref IID: TGUID; out Obj): HRESULT;
begin
  { the interface of the type library: a dispatch interface, so the dispatch itself }
  if Assigned(FKind) and IsEqualGUID(IID, FKind.MembersId) then
    Exit(inherited ObjQueryInterface(IDispatch, Obj));
  Result := inherited ObjQueryInterface(IID, Obj);
end;

procedure TActiveFormObject.Place(const APlace: TRect);
begin
  if FWindow <> 0 then
    SetWindowPos(FWindow, 0, APlace.Left, APlace.Top, APlace.Right - APlace.Left, APlace.Bottom - APlace.Top,
      SWP_NOZORDER or SWP_NOACTIVATE)
  else
    FForm.SetBounds(APlace.Left, APlace.Top, APlace.Right - APlace.Left, APlace.Bottom - APlace.Top);
end;

function TActiveFormObject.Activate(AWithUI: Boolean; AParent: HWND; const APlace: TRect): HRESULT;
begin
  if not Assigned(FSite) then
    Exit(E_UNEXPECTED);
  if not FActive then
  begin
    var InPlace: IOleInPlaceSite := nil;
    if Failed(FSite.QueryInterface(IOleInPlaceSite, InPlace)) then
      Exit(E_FAIL);
    if InPlace.CanInPlaceActivate <> S_OK then
      Exit(E_FAIL);
    var Parent: HWND := 0;
    if Failed(InPlace.GetWindow(Parent)) or (Parent = 0) then
      Parent := AParent;
    if Parent = 0 then
      Exit(E_FAIL);
    OleCheck(InPlace.OnInPlaceActivate);
    FInPlaceSite := InPlace;

    var FrameInfo := Default(OLEINPLACEFRAMEINFO);
    FrameInfo.cb := SizeOf(FrameInfo);
    var Room := APlace;
    var Clip := APlace;
    if Failed(InPlace.GetWindowContext(FFrame, FDocument, Room, Clip, FrameInfo)) then
      Room := APlace;

    if FWindow <> 0 then
      SetParent(FWindow, Parent)
    else
    begin
      FForm.EmbedIn(Parent);
      Place(Room);
    end;
    FForm.Show;
    FWindow := FForm.Handle;
    Place(Room);
    FActive := True;
    FSite.ShowObject;
  end;
  if AWithUI then
    ActivateUI;
  Result := S_OK;
end;

procedure TActiveFormObject.ActivateUI;
begin
  if FUIActive or not FActive then
    Exit;
  FUIActive := True;
  if Assigned(FInPlaceSite) then
    FInPlaceSite.OnUIActivate;
  if Assigned(FFrame) then
    FFrame.SetActiveObject(Self, nil);
  if Assigned(FDocument) then
    FDocument.SetActiveObject(Self, nil);
  if not IsChild(FForm.Handle, GetFocus) and (GetFocus <> FForm.Handle) then
    Winapi.Windows.SetFocus(FForm.Handle);
end;

procedure TActiveFormObject.Deactivate;
begin
  UIDeactivate;
  if not FActive then
    Exit;
  FActive := False;
  FForm.Hide;
  if Assigned(FInPlaceSite) then
    FInPlaceSite.OnInPlaceDeactivate;
  FInPlaceSite := nil;
  FFrame := nil;
  FDocument := nil;
end;

{$ENDREGION}

{$REGION 'TActiveFormObject: IDispatch'}

function TActiveFormObject.GetTypeInfoCount(out Count: Longint): HRESULT;
begin
  Count := 1;
  Result := S_OK;
end;

function TActiveFormObject.GetTypeInfo(Index, LocaleID: Longint; out TypeInfo): HRESULT;
begin
  Pointer(TypeInfo) := nil;
  if Index <> 0 then
    Exit(DISP_E_BADINDEX);
  try
    Result := TypeLibrary.GetTypeInfoOfGuid(FKind.MembersId, ITypeInfo(TypeInfo));
  except
    Result := E_FAIL;
  end;
end;

function TActiveFormObject.GetIDsOfNames(const IID: TGUID; Names: Pointer; NameCount, LocaleID: Longint;
  DispIDs: Pointer): HRESULT;
begin
  Result := DISP_E_UNKNOWNNAME;
  var Ids := PInteger(DispIDs);
  for var I := 0 to NameCount - 1 do
    Ids[I] := DISPID_UNKNOWN;
  var Wanted := string(PPWideChar(Names)^);
  for var Member in FKind.Members do
    if SameText(Member.Name, Wanted) then
    begin
      Ids[0] := Member.DispId;
      { arguments by name are not taken }
      Exit(if NameCount = 1 then S_OK else DISP_E_UNKNOWNNAME);
    end;
end;

function TActiveFormObject.Invoke(DispID: Longint; const IID: TGUID; LocaleID: Longint; Flags: Word; var Params;
  VarResult, ExcepInfo, ArgErr: Pointer): HRESULT;
begin
  var Given := PDISPPARAMS(@Params);
  var Writes := (Flags and (DISPATCH_PROPERTYPUT or DISPATCH_PROPERTYPUTREF)) <> 0;
  var Member: TOleMember;
  if not FKind.Find(DispID, Writes, Member) then
    Exit(DISP_E_MEMBERNOTFOUND);
  if Writes and not Member.CanWrite or not Writes and (Member.Kind = omProperty) and not Member.CanRead then
    Exit(DISP_E_MEMBERNOTFOUND);
  var Expected := if Writes then 1 else Length(Member.ParamTypes);
  if Integer(Given^.cArgs) <> Expected then
    Exit(DISP_E_BADPARAMCOUNT);
  if not Writes and (Given^.cNamedArgs > 0) then
    Exit(DISP_E_NONAMEDARGS);

  { the call may let the control go }
  var Kept: IUnknown := Self as IUnknown;
  var Values: TArray<TValue> := nil;
  { the arguments, the last one first }
  for var I := 0 to Expected - 1 do
    try
      var Source := POleVariant(PByte(Given^.rgvarg) + (Expected - 1 - I) * SizeOf(OleVariant));
      Values := Values + [ValueOf(Source^, if Writes then Member.ResultType else Member.ParamTypes[I])];
    except
      if Assigned(ArgErr) then
        PCardinal(ArgErr)^ := Expected - 1 - I;
      Exit(DISP_E_TYPEMISMATCH);
    end;

  Result := S_OK;
  try
    var Answer: OleVariant := Unassigned;
    if Writes then
    begin
      Member.Prop.SetValue(FForm, Values[0]);
      FDirty := True;
    end
    else if Member.Kind = omProperty then
      Answer := VariantOf(Member.Prop.GetValue(FForm), Member.ResultType)
    else
      Answer := VariantOf(Member.Method.Invoke(FForm, Values), Member.ResultType);
    if Assigned(VarResult) then
      POleVariant(VarResult)^ := Answer;
  except
    on E: Exception do
    begin
      { told to the caller, which raises an error of its own from it }
      if Assigned(ExcepInfo) then
      begin
        var Info := PEXCEPINFO(ExcepInfo);
        FillChar(Info^, SizeOf(Info^), 0);
        Info^.bstrSource := SysAllocString(PWideChar(Factory.ProgID));
        Info^.bstrDescription := SysAllocString(PWideChar(E.Message));
        Info^.scode := E_FAIL;
      end;
      Result := DISP_E_EXCEPTION;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TActiveFormObject: IOleObject, IOleControl'}

function TActiveFormObject.SetClientSite(pClientSite: IOleClientSite): HRESULT;
begin
  if not Assigned(pClientSite) then
    Deactivate;
  FSite := pClientSite;
  Result := S_OK;
end;

function TActiveFormObject.GetClientSite(out ppClientSite: IOleClientSite): HRESULT;
begin
  ppClientSite := FSite;
  Result := S_OK;
end;

function TActiveFormObject.SetHostNames(szContainerApp: PWSTR; szContainerObj: PWSTR): HRESULT;
begin
  Result := S_OK;
end;

function TActiveFormObject.Close(dwSaveOption: Cardinal): HRESULT;
begin
  if (dwSaveOption <> Cardinal(OLECLOSE_NOSAVE)) and FDirty and Assigned(FSite) then
    FSite.SaveObject;
  Deactivate;
  if Assigned(FAdvise) then
    FAdvise.SendOnClose;
  Result := S_OK;
end;

function TActiveFormObject.SetMoniker(dwWhichMoniker: Cardinal; pmk: IMoniker): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TActiveFormObject.GetMoniker(dwAssign: Cardinal; dwWhichMoniker: Cardinal; out ppmk: IMoniker): HRESULT;
begin
  ppmk := nil;
  Result := E_NOTIMPL;
end;

function TActiveFormObject.InitFromData(pDataObject: IDataObject; fCreation: BOOL; dwReserved: Cardinal): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TActiveFormObject.GetClipboardData(dwReserved: Cardinal; out ppDataObject: IDataObject): HRESULT;
begin
  ppDataObject := nil;
  Result := E_NOTIMPL;
end;

function TActiveFormObject.DoVerb(iVerb: Integer; constref lpmsg: MSG; pActiveSite: IOleClientSite; lindex: Integer;
  hwndParent: HWND; constref lprcPosRect: TRect): HRESULT;
begin
  try
    var Room := Rect(0, 0, PixelsOf(FExtent.cx), PixelsOf(FExtent.cy));
    if @lprcPosRect <> nil then
      Room := lprcPosRect;
    case iVerb of
      Integer(OLEIVERB_PRIMARY), Integer(OLEIVERB_UIACTIVATE):
        Result := Activate(True, hwndParent, Room);
      Integer(OLEIVERB_SHOW), Integer(OLEIVERB_INPLACEACTIVATE):
        Result := Activate(False, hwndParent, Room);
      Integer(OLEIVERB_HIDE):
        begin
          Deactivate;
          Result := S_OK;
        end;
    else
      Result := if iVerb > 0 then OLEOBJ_S_INVALIDVERB else E_NOTIMPL;
    end;
  except
    on E: Exception do
      Result := E_FAIL;
  end;
end;

function TActiveFormObject.EnumVerbs(out ppEnumOleVerb: IEnumOLEVERB): HRESULT;
begin
  Result := OleRegEnumVerbs(FKind.ClassId, ppEnumOleVerb);
end;

function TActiveFormObject.UpdateObject: HRESULT;
begin
  Result := S_OK;
end;

function TActiveFormObject.IsUpToDate: HRESULT;
begin
  Result := S_OK;
end;

function TActiveFormObject.GetUserClassID(out pClsid: TGUID): HRESULT;
begin
  pClsid := FKind.ClassId;
  Result := S_OK;
end;

function TActiveFormObject.GetUserType(dwFormOfType: Cardinal; out pszUserType: PWSTR): HRESULT;
begin
  var Text := if FKind.Description <> '' then FKind.Description else FKind.Name;
  var Size := (Length(Text) + 1) * SizeOf(WideChar);
  pszUserType := CoTaskMemAlloc(Size);
  if pszUserType = nil then
    Exit(E_OUTOFMEMORY);
  Move(PWideChar(Text)^, pszUserType^, Size);
  Result := S_OK;
end;

function TActiveFormObject.SetExtent(dwDrawAspect: DVASPECT; constref psizel: TSize): HRESULT;
begin
  if dwDrawAspect <> DVASPECT_CONTENT then
    Exit(DV_E_DVASPECT);
  FExtent := psizel;
  { the window itself follows SetObjectRects; before there is one, the form has the size it will have }
  if not FActive then
    FForm.SetBounds(FForm.Left, FForm.Top, PixelsOf(psizel.cx), PixelsOf(psizel.cy));
  Result := S_OK;
end;

function TActiveFormObject.GetObjectExtent(dwDrawAspect: DVASPECT; out psizel: TSize): HRESULT;
begin
  psizel := FExtent;
  Result := if dwDrawAspect = DVASPECT_CONTENT then S_OK else DV_E_DVASPECT;
end;

function TActiveFormObject.Advise(pAdvSink: IAdviseSink; out pdwConnection: Cardinal): HRESULT;
begin
  pdwConnection := 0;
  Result := S_OK;
  if not Assigned(FAdvise) then
    Result := CreateOleAdviseHolder(FAdvise);
  if Succeeded(Result) then
    Result := FAdvise.Advise(pAdvSink, pdwConnection);
end;

function TActiveFormObject.Unadvise(dwConnection: Cardinal): HRESULT;
begin
  Result := if Assigned(FAdvise) then FAdvise.Unadvise(dwConnection) else OLE_E_NOCONNECTION;
end;

function TActiveFormObject.EnumAdvise(out ppenumAdvise: IEnumSTATDATA): HRESULT;
begin
  ppenumAdvise := nil;
  Result := if Assigned(FAdvise) then FAdvise.EnumAdvise(ppenumAdvise) else S_OK;
end;

function TActiveFormObject.GetMiscStatus(dwAspect: DVASPECT; out pdwStatus: OLEMISC): HRESULT;
begin
  pdwStatus := if dwAspect = DVASPECT_CONTENT then ControlStatus else OLEMISC(0);
  Result := S_OK;
end;

function TActiveFormObject.SetColorScheme(pLogpal: PLOGPALETTE): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TActiveFormObject.GetControlInfo(var pCI: CONTROLINFO): HRESULT;
begin
  pCI.hAccel := 0;
  pCI.cAccel := 0;
  pCI.dwFlags := 0;
  Result := S_OK;
end;

function TActiveFormObject.OnMnemonic(constref pMsg: MSG): HRESULT;
begin
  Result := S_OK;
end;

function TActiveFormObject.OnAmbientPropertyChange(dispID: Integer): HRESULT;
begin
  Result := S_OK;
end;

function TActiveFormObject.FreezeEvents(bFreeze: BOOL): HRESULT;
begin
  if bFreeze then
    Inc(FFrozenEvents)
  else if FFrozenEvents > 0 then
    Dec(FFrozenEvents);
  Result := S_OK;
end;

{$ENDREGION}

{$REGION 'TActiveFormObject: in place'}

function TActiveFormObject.GetWindow(out phwnd: HWND): HRESULT;
begin
  phwnd := FWindow;
  Result := if phwnd <> 0 then S_OK else E_FAIL;
end;

function TActiveFormObject.ContextSensitiveHelp(fEnterMode: BOOL): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TActiveFormObject.InPlaceDeactivate: HRESULT;
begin
  Deactivate;
  Result := S_OK;
end;

function TActiveFormObject.UIDeactivate: HRESULT;
begin
  Result := S_OK;
  if not FUIActive then
    Exit;
  FUIActive := False;
  if Assigned(FFrame) then
    FFrame.SetActiveObject(nil, nil);
  if Assigned(FDocument) then
    FDocument.SetActiveObject(nil, nil);
  if Assigned(FInPlaceSite) then
    FInPlaceSite.OnUIDeactivate(False);
end;

function TActiveFormObject.SetObjectRects(constref lprcPosRect: TRect; constref lprcClipRect: TRect): HRESULT;
begin
  if FActive then
    Place(lprcPosRect);
  Result := S_OK;
end;

function TActiveFormObject.ReactivateAndUndo: HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TActiveFormObject.TranslateKey(lpmsg: PMSG): HRESULT;
begin
  Result := S_FALSE;
  if (lpmsg = nil) or not FActive or (lpmsg^.message <> WM_KEYDOWN) then
    Exit;
  if (lpmsg^.hwnd <> FForm.Handle) and not IsChild(FForm.Handle, lpmsg^.hwnd) then
    Exit;
  case lpmsg^.wParam of
    VK_TAB:
      { on to the container from the form's last control (Shift+Tab: from its first) }
      if (GetKeyState(VK_CONTROL) < 0) or FForm.IsAtTabEnd(GetKeyState(VK_SHIFT) < 0) then
        Exit;
    { the keys containers take for themselves }
    VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN, VK_HOME, VK_END, VK_PRIOR, VK_NEXT, VK_DELETE, VK_RETURN, VK_ESCAPE:
      ;
  else
    Exit;
  end;
  TranslateMessage(lpmsg^);
  DispatchMessageW(lpmsg^);
  Result := S_OK;
end;

function TActiveFormObject.OnFrameWindowActivate(fActivate: BOOL): HRESULT;
begin
  Result := S_OK;
end;

function TActiveFormObject.OnDocWindowActivate(fActivate: BOOL): HRESULT;
begin
  Result := S_OK;
end;

function TActiveFormObject.ResizeBorder(constref prcBorder: TRect; pUIWindow: IOleInPlaceUIWindow;
  fFrameWindow: BOOL): HRESULT;
begin
  Result := S_OK;
end;

function TActiveFormObject.EnableModeless(fEnable: BOOL): HRESULT;
begin
  Result := S_OK;
end;

{$ENDREGION}

{$REGION 'TActiveFormObject: IViewObject2'}

function TActiveFormObject.Draw(dwDrawAspect: DVASPECT; lindex: Integer; pvAspect: Pointer; ptd: PDVTARGETDEVICE;
  hdcTargetDev: HDC; hdcDraw: HDC; lprcBounds: PRECTL; lprcWBounds: PRECTL; pfnContinue: NativeInt;
  dwContinue: NativeUInt): HRESULT;
begin
  if dwDrawAspect <> DVASPECT_CONTENT then
    Exit(DV_E_DVASPECT);
  if lprcBounds = nil then
    Exit(E_INVALIDARG);
  Result := S_OK;
  var Room := PRect(lprcBounds)^;
  if FActive then
  begin
    { the form as it paints itself, on a bitmap and from there at the size asked for }
    var Client: TRect;
    GetClientRect(FForm.Handle, Client);
    var Screen := GetDC(0);
    var Memory := CreateCompatibleDC(Screen);
    var Bitmap := CreateCompatibleBitmap(Screen, Client.Right, Client.Bottom);
    var Before := SelectObject(Memory, Bitmap);
    try
      FForm.PaintControlTo(FForm, Memory, 0, 0);
      SetStretchBltMode(hdcDraw, HALFTONE);
      SetBrushOrgEx(hdcDraw, 0, 0, nil);
      StretchBlt(hdcDraw, Room.Left, Room.Top, Room.Right - Room.Left, Room.Bottom - Room.Top, Memory, 0, 0,
        Client.Right, Client.Bottom, SRCCOPY);
      Exit;
    finally
      SelectObject(Memory, Before);
      DeleteObject(Bitmap);
      DeleteDC(Memory);
      ReleaseDC(0, Screen);
    end;
  end;
  { not shown yet: its place with its name }
  Rectangle(hdcDraw, Room.Left, Room.Top, Room.Right, Room.Bottom);
  SetBkMode(hdcDraw, TRANSPARENT);
  DrawTextW(hdcDraw, PWideChar(FKind.Name), Length(FKind.Name), Room, DT_CENTER or DT_VCENTER or DT_SINGLELINE);
end;

function TActiveFormObject.GetColorSet(dwDrawAspect: DVASPECT; lindex: Integer; pvAspect: Pointer; ptd: PDVTARGETDEVICE;
  hicTargetDev: HDC; ppColorSet: PPLOGPALETTE): HRESULT;
begin
  if Assigned(ppColorSet) then
    ppColorSet^ := nil;
  Result := S_FALSE;
end;

function TActiveFormObject.Freeze(dwDrawAspect: DVASPECT; lindex: Integer; pvAspect: Pointer; out pdwFreeze: Cardinal): HRESULT;
begin
  pdwFreeze := 0;
  Result := E_NOTIMPL;
end;

function TActiveFormObject.Unfreeze(dwFreeze: Cardinal): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TActiveFormObject.SetViewAdvise(aspects: DVASPECT; aAdvf: Cardinal; pAdvSink: IAdviseSink): HRESULT;
begin
  FViewSink := pAdvSink;
  FViewAspects := Cardinal(aspects);
  FViewFlags := aAdvf;
  Result := S_OK;
end;

function TActiveFormObject.GetViewAdvise(pAspects: PCardinal; pAdvf: PCardinal; out ppAdvSink: IAdviseSink): HRESULT;
begin
  if Assigned(pAspects) then
    pAspects^ := FViewAspects;
  if Assigned(pAdvf) then
    pAdvf^ := FViewFlags;
  ppAdvSink := FViewSink;
  Result := S_OK;
end;

function TActiveFormObject.GetViewExtent(dwDrawAspect: DVASPECT; lindex: Integer; ptd: PDVTARGETDEVICE;
  out lpsizel: TSize): HRESULT;
begin
  Result := GetObjectExtent(dwDrawAspect, lpsizel);
end;

{$ENDREGION}

{$REGION 'TActiveFormObject: what the container keeps'}

function TActiveFormObject.GetClassID(out pClassID: TGUID): HRESULT;
begin
  pClassID := FKind.ClassId;
  Result := S_OK;
end;

function TActiveFormObject.IsDirty: HRESULT;
begin
  Result := if FDirty then S_OK else S_FALSE;
end;

function TActiveFormObject.InitNew: HRESULT;
begin
  FDirty := False;
  Result := S_OK;
end;

{ the marked properties that can be read and written, a line each: name=value, the same in every country's settings }
function TActiveFormObject.ValuesText: string;
begin
  Result := '';
  for var Member in FKind.Members do
  begin
    if (Member.Kind <> omProperty) or not Member.CanRead or not Member.CanWrite then
      Continue;
    var Value := VariantOf(Member.Prop.GetValue(FForm), Member.ResultType);
    var Text := case VarTypeOf(Member.ResultType) of
      varDate, varDouble, varSingle: FloatToStr(Double(Value), TFormatSettings.Invariant);
      varCurrency: CurrToStr(Currency(Value), TFormatSettings.Invariant);
      varBoolean: if Boolean(Value) then '1' else '0';
      else VarToStr(Value);
    Result := Result + Member.Name + '=' + Text.Replace('\', '\\').Replace(#13, '\r').Replace(#10, '\n') + #10;
  end;
end;

function Unescaped(const AText: string): string;
begin
  Result := '';
  var At := 1;
  while At <= Length(AText) do
  begin
    var Letter := AText[At];
    if (Letter = '\') and (At < Length(AText)) then
    begin
      Inc(At);
      Letter := case AText[At] of
        'r': #13;
        'n': #10;
        else AText[At];
    end;
    Result := Result + Letter;
    Inc(At);
  end;
end;

procedure TActiveFormObject.SetValuesText(const AText: string);
begin
  for var Line in AText.Split([#10]) do
  begin
    var At := Pos('=', Line);
    if At < 2 then
      Continue;
    var Name := Copy(Line, 1, At - 1);
    var Text := Unescaped(Copy(Line, At + 1, MaxInt));
    for var Member in FKind.Members do
      { a property that is gone, or is another type now, keeps what the form gives it }
      if (Member.Kind = omProperty) and Member.CanWrite and SameText(Member.Name, Name) then
        try
          var Value: OleVariant := Text;
          case VarTypeOf(Member.ResultType) of
            varDate, varDouble, varSingle:
              Value := StrToFloat(Text, TFormatSettings.Invariant);
            varCurrency:
              Value := StrToCurr(Text, TFormatSettings.Invariant);
            varBoolean:
              Value := Text = '1';
            varInteger, varInt64:
              Value := StrToInt64(Text);
          end;
          Member.Prop.SetValue(FForm, ValueOf(Value, Member.ResultType));
        except
          on E: EConvertError do
            Continue;
        end;
  end;
end;

function TActiveFormObject.WriteValues(const AStream: IStream): HRESULT;
begin
  try
    var Bytes := TEncoding.UTF8.GetBytes(ValuesText);
    var Size: Integer := Length(Bytes);
    Result := AStream.Write(@Size, SizeOf(Size), nil);
    if Succeeded(Result) and (Size > 0) then
      Result := AStream.Write(@Bytes[0], Size, nil);
  except
    Result := E_FAIL;
  end;
end;

function TActiveFormObject.ReadValues(const AStream: IStream): HRESULT;
const
  Limit = 64 * 1024 * 1024;
begin
  try
    var Size: Integer := 0;
    var Got: Cardinal := 0;
    Result := AStream.Read(@Size, SizeOf(Size), @Got);
    if Failed(Result) or (Got <> SizeOf(Size)) or (Size < 0) or (Size > Limit) then
      Exit(E_FAIL);
    var Bytes: TBytes := nil;
    SetLength(Bytes, Size);
    if Size > 0 then
    begin
      Result := AStream.Read(@Bytes[0], Size, @Got);
      if Failed(Result) or (Integer(Got) <> Size) then
        Exit(E_FAIL);
    end;
    SetValuesText(TEncoding.UTF8.GetString(Bytes));
    FDirty := False;
    Result := S_OK;
  except
    Result := E_FAIL;
  end;
end;

function TActiveFormObject.LoadStream(pStm: IStream): HRESULT;
begin
  Result := if Assigned(pStm) then ReadValues(pStm) else E_POINTER;
end;

function TActiveFormObject.SaveStream(pStm: IStream; fClearDirty: BOOL): HRESULT;
begin
  Result := if Assigned(pStm) then WriteValues(pStm) else E_POINTER;
  if Succeeded(Result) and fClearDirty then
    FDirty := False;
end;

function TActiveFormObject.GetSizeMax(out pCbSize: UInt64): HRESULT;
begin
  pCbSize := SizeOf(Integer) + Length(TEncoding.UTF8.GetBytes(ValuesText));
  Result := S_OK;
end;

function TActiveFormObject.InitNewStorage(pStg: IStorage): HRESULT;
begin
  Result := InitNew;
end;

function TActiveFormObject.LoadStorage(pStg: IStorage): HRESULT;
begin
  if not Assigned(pStg) then
    Exit(E_POINTER);
  var Stream: IStream := nil;
  Result := pStg.OpenStream(PWideChar(ContentsStream), nil, STGM_READ or STGM_SHARE_EXCLUSIVE, 0, Stream);
  if Succeeded(Result) then
    Result := ReadValues(Stream);
end;

function TActiveFormObject.SaveStorage(pStgSave: IStorage; fSameAsLoad: BOOL): HRESULT;
begin
  if not Assigned(pStgSave) then
    Exit(E_POINTER);
  var Stream: IStream := nil;
  Result := pStgSave.CreateStream(PWideChar(ContentsStream), STGM_CREATE or STGM_WRITE or STGM_SHARE_EXCLUSIVE, 0, 0, Stream);
  if Succeeded(Result) then
    Result := WriteValues(Stream);
end;

function TActiveFormObject.SaveCompleted(pStgNew: IStorage): HRESULT;
begin
  FDirty := False;
  Result := S_OK;
end;

function TActiveFormObject.HandsOffStorage: HRESULT;
begin
  { no storage is kept }
  Result := S_OK;
end;

function TActiveFormObject.LoadBag(const pPropBag: IPropertyBag; const pErrorLog: IErrorLog): HRESULT;
begin
  if not Assigned(pPropBag) then
    Exit(E_POINTER);
  for var Member in FKind.Members do
  begin
    if (Member.Kind <> omProperty) or not Member.CanWrite then
      Continue;
    var Value: OleVariant := Unassigned;
    if Succeeded(pPropBag.Read(PWideChar(Member.Name), Value, pErrorLog)) and not VarIsEmpty(Value) then
      try
        Member.Prop.SetValue(FForm, ValueOf(Value, Member.ResultType));
      except
        { a value of another type: the form's own stays }
      end;
  end;
  FDirty := False;
  Result := S_OK;
end;

function TActiveFormObject.SaveBag(const pPropBag: IPropertyBag; fClearDirty: BOOL; fSaveAllProperties: BOOL): HRESULT;
begin
  if not Assigned(pPropBag) then
    Exit(E_POINTER);
  Result := S_OK;
  try
    for var Member in FKind.Members do
      if (Member.Kind = omProperty) and Member.CanRead and Member.CanWrite and Succeeded(Result) then
        Result := pPropBag.Write(PWideChar(Member.Name), VariantOf(Member.Prop.GetValue(FForm), Member.ResultType));
  except
    Result := E_FAIL;
  end;
  if Succeeded(Result) and fClearDirty then
    FDirty := False;
end;

{$ENDREGION}

{$REGION 'TActiveFormObject: events and class'}

function TActiveFormObject.EnumConnectionPoints(out ppEnum: IEnumConnectionPoints): HRESULT;
begin
  ppEnum := TEventPointEnum.Create(FPointIntf, False);
  Result := S_OK;
end;

function TActiveFormObject.FindConnectionPoint(constref riid: TGUID; out ppCP: IConnectionPoint): HRESULT;
begin
  ppCP := nil;
  if not IsEqualGUID(riid, FKind.EventsId) then
    Exit(CONNECT_E_NOCONNECTION);
  ppCP := FPointIntf;
  Result := S_OK;
end;

function TActiveFormObject.GetClassInfo(out ppTI: ITypeInfo): HRESULT;
begin
  ppTI := nil;
  try
    Result := TypeLibrary.GetTypeInfoOfGuid(FKind.ClassId, ppTI);
  except
    Result := E_FAIL;
  end;
end;

function TActiveFormObject.GetGUID(dwGuidKind: Cardinal; out pGUID: TGUID): HRESULT;
const
  GUIDKIND_DEFAULT_SOURCE_DISP_IID = 1;
begin
  pGUID := GUID_NULL;
  if dwGuidKind <> GUIDKIND_DEFAULT_SOURCE_DISP_IID then
    Exit(E_INVALIDARG);
  pGUID := FKind.EventsId;
  Result := S_OK;
end;

{$ENDREGION}

{$REGION 'form check'}

{ lumi build has the library check its own forms (lumidesign packagecheck): DllInstall with formcheck:<report> }
function CheckForms(const ACommandLine: string; out AResult: HRESULT): Boolean;
const
  Command = 'formcheck:';
begin
  Result := ACommandLine.StartsWith(Command);
  if not Result then
    Exit;
  try
    AResult := if WriteFormCheck(Copy(ACommandLine, Length(Command) + 1, MaxInt)) then S_OK else S_FALSE;
  except
    AResult := E_FAIL;
  end;
end;

{$ENDREGION}

initialization
  InstallCommandHook := @CheckForms;
  Kinds := TObjectList<TActiveFormKind>.Create(True);
  Objects := TList<TActiveFormObject>.Create;
  Writer := TTypeLibraryWriter.Create;
  ComServer.OnTypeLibNeeded := Writer.Needed;

finalization
  if UpdateTimer <> 0 then
    KillTimer(0, UpdateTimer);
  MemoryLibrary := nil;
  if Assigned(ComServer) then
    ComServer.OnTypeLibNeeded := nil;
  InstallCommandHook := nil;
  FreeAndNil(Writer);
  FreeAndNil(Objects);
  FreeAndNil(Kinds);

end.
