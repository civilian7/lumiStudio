unit DelphiFormsTests;

{ The parameter forms of Delphi's Winapi.ActiveX and Winapi.ShlObj where they are not the SDK's: classes and calls as
  Delphi code has them (the classes compile with dcc64 too, 2026-12-28). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants,
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.ShlObj,
  Win32.Globalization,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TDelphiFormsTests = class(TTestCase)
  published
    { IEnumMoniker.Next(1, Moniker, @Fetched) had pointers to the elements (2026-12-28) }
    procedure Enumerators_ImplementedAsInDelphi;
    procedure Monikers_OfWindows;
    procedure Strings_OfWindows;
    procedure Folders_OfWindows;
    { the values were the VARIANT record, not an OleVariant }
    procedure PropertyBag_ImplementedAsInDelphi;
    procedure PropertyBag_OfWindows;
    procedure PropertyFrame_PagesByTheirAddress;
  end;

implementation

type
  { one Next and Skip for each form, a Clone for each interface }
  TEnumerators = class(TInterfacedObject, IEnumMoniker, IEnumString, IEnumUnknown, IEnumSTATDATA, IEnumSTATSTG,
    IEnumOLEVERB, IEnumConnections, IEnumConnectionPoints, IEnumOleDocumentViews, IEnumVariant, IEnumGUID,
    IEnumSTATPROPSTG, IEnumSTATPROPSETSTG, IEnumIDList, IEnumFullIDList, IEnumShellItems, IEnumExplorerCommand)
  public
    function Next(celt: Longint; out elt; pceltFetched: PLongint): HResult; overload; stdcall;
    function Next(celt: Longint; out View: IOleDocumentView; var Fetched: Longint): HResult; overload; stdcall;
    function Next(celt: ULONG; var Element: OleVariant; out Fetched: ULONG): HResult; overload; stdcall;
    function Next(celt: ULONG; out Element: TGUID; out Fetched: ULONG): HResult; overload; stdcall;
    function Next(celt: ULONG; out elt; pceltFetched: PULONG): HResult; overload; stdcall;
    function NextID(celt: ULONG; out Element: PItemIDList; var Fetched: ULONG): HResult; stdcall;
    function NextFullID(celt: ULONG; out Element: PItemIDList; out Fetched: ULONG): HResult; stdcall;
    function NextItem(celt: ULONG; out elt; pceltFetched: PLongint): HResult; stdcall;
    function Next(celt: ULONG; out Command: IExplorerCommand; var Fetched: ULONG): HResult; overload; stdcall;
    function IEnumIDList.Next = NextID;
    function IEnumFullIDList.Next = NextFullID;
    function IEnumShellItems.Next = NextItem;
    function Skip(celt: Longint): HResult; overload; stdcall;
    function Skip(celt: ULONG): HResult; overload; stdcall;
    function Reset: HResult; stdcall;
    function Clone(out Enum: IEnumMoniker): HResult; overload; stdcall;
    function Clone(out Enum: IEnumString): HResult; overload; stdcall;
    function Clone(out Enum: IEnumUnknown): HResult; overload; stdcall;
    function Clone(out Enum: IEnumSTATDATA): HResult; overload; stdcall;
    function Clone(out Enum: IEnumSTATSTG): HResult; overload; stdcall;
    function Clone(out Enum: IEnumOLEVERB): HResult; overload; stdcall;
    function Clone(out Enum: IEnumConnections): HResult; overload; stdcall;
    function Clone(out Enum: IEnumConnectionPoints): HResult; overload; stdcall;
    function Clone(out Enum: IEnumOleDocumentViews): HResult; overload; stdcall;
    function Clone(out Enum: IEnumVariant): HResult; overload; stdcall;
    function Clone(out Enum: IEnumGUID): HResult; overload; stdcall;
    function Clone(out Enum: IEnumSTATPROPSTG): HResult; overload; stdcall;
    function Clone(out Enum: IEnumSTATPROPSETSTG): HResult; overload; stdcall;
    function Clone(out Enum: IEnumIDList): HResult; overload; stdcall;
    function Clone(out Enum: IEnumFullIDList): HResult; overload; stdcall;
    function Clone(out Enum: IEnumShellItems): HResult; overload; stdcall;
    function Clone(out Enum: IEnumExplorerCommand): HResult; overload; stdcall;
  end;

  { a bag of one value, and what is loaded from and saved to it }
  TBag = class(TInterfacedObject, IPropertyBag, IErrorLog)
  private
    FValue: OleVariant;
    FErrors: Integer;
  public
    function Read(pszPropName: POleStr; var pvar: OleVariant; const pErrorLog: IErrorLog): HResult; stdcall;
    function Write(pszPropName: POleStr; const pvar: OleVariant): HResult; stdcall;
    function AddError(pszPropName: POleStr; pExcepInfo: PExcepInfo): HResult; stdcall;
  end;

  TPersistent = class(TInterfacedObject, IPersist, IPersistPropertyBag)
  private
    FCount: OleVariant;
  public
    function GetClassID(out classID: TCLSID): HResult; stdcall;
    function InitNew: HResult; stdcall;
    function Load(const pPropBag: IPropertyBag; const pErrorLog: IErrorLog): HResult; stdcall;
    function Save(const pPropBag: IPropertyBag; fClearDirty: BOOL; fSaveAllProperties: BOOL): HResult; stdcall;
  end;

{ TEnumerators }

function TEnumerators.Next(celt: Longint; out elt; pceltFetched: PLongint): HResult;
begin
  Longint(elt) := celt;
  if pceltFetched <> nil then
    pceltFetched^ := 1;
  Result := S_OK;
end;

function TEnumerators.Next(celt: Longint; out View: IOleDocumentView; var Fetched: Longint): HResult;
begin
  Fetched := 2;
  Result := S_FALSE;
end;

function TEnumerators.Next(celt: ULONG; var Element: OleVariant; out Fetched: ULONG): HResult;
begin
  Element := 'three';
  Fetched := 3;
  Result := S_OK;
end;

function TEnumerators.Next(celt: ULONG; out Element: TGUID; out Fetched: ULONG): HResult;
begin
  Element := IUnknown;
  Fetched := 4;
  Result := S_OK;
end;

function TEnumerators.Next(celt: ULONG; out elt; pceltFetched: PULONG): HResult;
begin
  if pceltFetched <> nil then
    pceltFetched^ := 5;
  Result := S_FALSE;
end;

function TEnumerators.NextID(celt: ULONG; out Element: PItemIDList; var Fetched: ULONG): HResult;
begin
  Element := nil;
  Fetched := 6;
  Result := S_FALSE;
end;

function TEnumerators.NextFullID(celt: ULONG; out Element: PItemIDList; out Fetched: ULONG): HResult;
begin
  Element := nil;
  Fetched := 7;
  Result := S_FALSE;
end;

function TEnumerators.NextItem(celt: ULONG; out elt; pceltFetched: PLongint): HResult;
begin
  if pceltFetched <> nil then
    pceltFetched^ := 8;
  Result := S_FALSE;
end;

function TEnumerators.Next(celt: ULONG; out Command: IExplorerCommand; var Fetched: ULONG): HResult;
begin
  Fetched := 9;
  Result := S_FALSE;
end;

function TEnumerators.Skip(celt: Longint): HResult;
begin
  Result := S_OK;
end;

function TEnumerators.Skip(celt: ULONG): HResult;
begin
  Result := S_FALSE;
end;

function TEnumerators.Reset: HResult;
begin
  Result := S_OK;
end;

function TEnumerators.Clone(out Enum: IEnumMoniker): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumString): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumUnknown): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumSTATDATA): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumSTATSTG): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumOLEVERB): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumConnections): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumConnectionPoints): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumOleDocumentViews): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumVariant): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumGUID): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumSTATPROPSTG): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumSTATPROPSETSTG): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumIDList): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumFullIDList): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumShellItems): HResult;
begin
  Result := E_NOTIMPL;
end;

function TEnumerators.Clone(out Enum: IEnumExplorerCommand): HResult;
begin
  Result := E_NOTIMPL;
end;

{ TBag }

function TBag.Read(pszPropName: POleStr; var pvar: OleVariant; const pErrorLog: IErrorLog): HResult;
begin
  if VarIsEmpty(FValue) then
  begin
    if pErrorLog <> nil then
      pErrorLog.AddError(pszPropName, nil);
    Exit(E_INVALIDARG);
  end;
  pvar := FValue;
  Result := S_OK;
end;

function TBag.Write(pszPropName: POleStr; const pvar: OleVariant): HResult;
begin
  FValue := pvar;
  Result := S_OK;
end;

function TBag.AddError(pszPropName: POleStr; pExcepInfo: PExcepInfo): HResult;
begin
  Inc(FErrors);
  Result := S_OK;
end;

{ TPersistent }

function TPersistent.GetClassID(out classID: TCLSID): HResult;
begin
  Result := E_NOTIMPL;
end;

function TPersistent.InitNew: HResult;
begin
  Result := S_OK;
end;

function TPersistent.Load(const pPropBag: IPropertyBag; const pErrorLog: IErrorLog): HResult;
begin
  Result := pPropBag.Read('Count', FCount, pErrorLog);
end;

function TPersistent.Save(const pPropBag: IPropertyBag; fClearDirty: BOOL; fSaveAllProperties: BOOL): HResult;
begin
  Result := pPropBag.Write('Count', FCount);
end;

{ TDelphiFormsTests }

procedure TDelphiFormsTests.Enumerators_ImplementedAsInDelphi;
begin
  var All := TEnumerators.Create;
  var Holder: IUnknown := All;

  var Count: Longint := 0;
  var Got: Longint := 0;
  Chk.IsTrue((Holder as IEnumMoniker).Next(7, Got, @Count) = S_OK, 'IEnumMoniker');
  Chk.AreEqual(7, Got, 'its element');
  Chk.AreEqual(1, Count, 'its count');
  Chk.IsTrue((Holder as IEnumString).Next(8, Got, nil) = S_OK, 'without a count');
  Chk.AreEqual(8, Got, 'the element');

  var View: IOleDocumentView := nil;
  (Holder as IEnumOleDocumentViews).Next(1, View, Count);
  Chk.AreEqual(2, Count, 'IEnumOleDocumentViews');

  var Fetched: ULONG := 0;
  var Value: OleVariant;
  Chk.IsTrue((Holder as IEnumVariant).Next(1, Value, Fetched) = S_OK, 'IEnumVariant');
  Chk.AreEqual('three', string(Value), 'its value');
  Chk.AreEqual(3, Integer(Fetched), 'its count');

  var Id: TGUID;
  (Holder as IEnumGUID).Next(1, Id, Fetched);
  Chk.IsTrue(IsEqualGUID(Id, IUnknown), 'IEnumGUID');

  var Props: TStatPropStg;
  (Holder as IEnumSTATPROPSTG).Next(1, Props, @Fetched);
  Chk.AreEqual(5, Integer(Fetched), 'IEnumSTATPROPSTG');

  var List: PItemIDList := nil;
  (Holder as IEnumIDList).Next(1, List, Fetched);
  Chk.AreEqual(6, Integer(Fetched), 'IEnumIDList');
  (Holder as IEnumFullIDList).Next(1, List, Fetched);
  Chk.AreEqual(7, Integer(Fetched), 'IEnumFullIDList');

  var Item: IShellItem := nil;
  (Holder as IEnumShellItems).Next(1, Item, @Count);
  Chk.AreEqual(8, Count, 'IEnumShellItems');
  var Command: IExplorerCommand := nil;
  (Holder as IEnumExplorerCommand).Next(1, Command, Fetched);
  Chk.AreEqual(9, Integer(Fetched), 'IEnumExplorerCommand');
end;

procedure TDelphiFormsTests.Monikers_OfWindows;
begin
  { two item monikers in one: its enumerator gives them back }
  var First: IMoniker;
  var Second: IMoniker;
  var Both: IMoniker;
  Chk.IsTrue(CreateItemMoniker('!', 'one', First) = S_OK, 'one');
  Chk.IsTrue(CreateItemMoniker('!', 'two', Second) = S_OK, 'two');
  Chk.IsTrue(CreateGenericComposite(First, Second, Both) = S_OK, 'both');

  var Walker: IEnumMoniker;
  Chk.IsTrue(Both.Enum(True, Walker) = S_OK, 'Enum');
  var Count := 0;
  var Fetched: Longint := 0;
  var Moniker: IMoniker;
  while Walker.Next(1, Moniker, @Fetched) = S_OK do
  begin
    Chk.AreEqual(1, Fetched, 'one at a time');
    Chk.IsTrue(Moniker.IsEqual(if Count = 0 then First else Second) = S_OK, 'the moniker');
    Inc(Count);
  end;
  Chk.AreEqual(2, Count, 'monikers');
end;

procedure TDelphiFormsTests.Strings_OfWindows;
begin
  { the spelling checker's languages }
  var Factory: ISpellCheckerFactory;
  Chk.IsTrue(CoCreateInstance(StringToGUID('{7AB36653-1796-484B-BDFA-E74F1DB7C1DC}'), nil, CLSCTX_INPROC_SERVER, ISpellCheckerFactory, Factory) = S_OK,
    'the checker');
  var Walker: IEnumString;
  Chk.IsTrue(Factory.get_SupportedLanguages(Walker) = S_OK, 'get_SupportedLanguages');
  var Name: POleStr := nil;
  var Fetched: Longint := 0;
  Chk.IsTrue(Walker.Next(1, Name, @Fetched) = S_OK, 'Next');
  Chk.AreEqual(1, Fetched, 'one');
  Chk.IsTrue(string(Name) <> '', 'a language');
  CoTaskMemFree(Name);
  Chk.IsTrue(Walker.Reset = S_OK, 'Reset');
  Chk.IsTrue(Walker.Next(1, Name, nil) = S_OK, 'without a count');
  CoTaskMemFree(Name);
end;

procedure TDelphiFormsTests.Folders_OfWindows;
begin
  var Desktop: IShellFolder;
  Chk.IsTrue(SHGetDesktopFolder(Desktop) = S_OK, 'SHGetDesktopFolder');
  var Walker: IEnumIDList;
  Chk.IsTrue(Desktop.EnumObjects(0, SHCONTF_FOLDERS, Walker) = S_OK, 'EnumObjects');
  var Item: PItemIDList := nil;
  var Fetched: ULONG := 0;
  Chk.IsTrue(Walker.Next(1, Item, Fetched) = S_OK, 'Next');
  Chk.AreEqual(1, Integer(Fetched), 'one');
  Chk.IsTrue(Item <> nil, 'an item');
  CoTaskMemFree(Item);
end;

procedure TDelphiFormsTests.PropertyBag_ImplementedAsInDelphi;
begin
  var Bag := TBag.Create;
  var Kept: IPropertyBag := Bag;
  var Persistent := TPersistent.Create;
  var Holder: IPersistPropertyBag := Persistent;

  Chk.IsTrue(Holder.Load(Kept, Bag) = E_INVALIDARG, 'nothing there');
  Chk.AreEqual(1, Bag.FErrors, 'it is said');
  Persistent.FCount := 42;
  Chk.IsTrue(Holder.Save(Kept, True, True) = S_OK, 'Save');
  Persistent.FCount := Unassigned;
  Chk.IsTrue(Holder.Load(Kept, nil) = S_OK, 'Load');
  Chk.AreEqual(42, Integer(Persistent.FCount), 'the value');
end;

function PSCreateMemoryPropertyStore(const riid: TGUID; out ppv): HResult; stdcall;
  external 'propsys.dll' name 'PSCreateMemoryPropertyStore';

procedure TDelphiFormsTests.PropertyBag_OfWindows;
begin
  var Bag: IPropertyBag;
  Chk.IsTrue(PSCreateMemoryPropertyStore(IPropertyBag, Bag) = S_OK, 'a bag');
  var Written: OleVariant := 'a text';
  Chk.IsTrue(Bag.Write('Name', Written) = S_OK, 'Write');
  Chk.IsTrue(Bag.Write('Size', 7) = S_OK, 'Write, a number');
  var Value: OleVariant := Unassigned;
  Chk.IsTrue(Bag.Read('Name', Value, nil) = S_OK, 'Read');
  Chk.AreEqual('a text', string(Value), 'the text');
  Value := Unassigned;
  Chk.IsTrue(Bag.Read('Size', Value, nil) = S_OK, 'Read, a number');
  Chk.AreEqual(7, Integer(Value), 'the number');
end;

procedure TDelphiFormsTests.PropertyFrame_PagesByTheirAddress;
begin
  var Target: IUnknown := TBag.Create;
  var Pages: TCAGUID;
  Pages.cElems := 0;
  Pages.pElems := nil;
  var Page: TGUID := IUnknown;
  { Delphi's calls and the SDK's compile: not run (they would show a window) }
  if Pages.cElems > 0 then
  begin
    OleCreatePropertyFrame(0, 0, 0, 'lumi', 1, @Target, Pages.cElems, Pages.pElems, 0, 0, nil);
    OleCreatePropertyFrame(0, 0, 0, 'lumi', 1, @Target, 1, @Page, 0, 0, nil);
    OleCreatePropertyFrame(0, 0, 0, 'lumi', 1, Target, 1, Page, 0, 0, nil);
  end;
  Chk.AreEqual(16, SizeOf(tagCAUUID), 'tagCAUUID');
end;

initialization
  RegisterTest(TDelphiFormsTests);

end.
