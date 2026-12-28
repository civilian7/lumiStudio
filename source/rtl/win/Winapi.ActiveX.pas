unit Winapi.ActiveX;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ Delphi's Winapi.ActiveX: the generated Win32.* units passed on (tools\win32gen); Delphi's names and
  parameter forms come from Win32.Delphi. COM, OLE, structured storage, VARIANT and SAFEARRAY. }

interface

uses
  Winapi.Windows,
  Types,
  export Win32.System.Com,
  export Win32.System.Com.StructuredStorage,
  export Win32.System.Ole,
  export Win32.System.Variant,
  export Win32.Delphi;

type
  TPointF = Types.TPointF;
  { Delphi's: a registered clipboard format (FORMATETC.cfFormat) }
  TClipFormat = Word;
  { Delphi's: an enumeration of a type library (its imported unit's enumerations are this, their values constants) }
  TOleEnum = type Cardinal;
  { Delphi's: the int and unsigned int of a type library (imported units, property pages) }
  SYSINT = Integer;
  SYSUINT = Cardinal;
  PSYSINT = ^SYSINT;
  PSYSUINT = ^SYSUINT;
  { Delphi's: the types of the OLE automation library (stdole) that imported units name }
  OLE_COLOR = DWORD;
  TOleColor = OLE_COLOR;
  OLE_XPOS_PIXELS = Longint;
  OLE_YPOS_PIXELS = Longint;
  OLE_XSIZE_PIXELS = Longint;
  OLE_YSIZE_PIXELS = Longint;
  OLE_XPOS_HIMETRIC = Longint;
  OLE_YPOS_HIMETRIC = Longint;
  OLE_XSIZE_HIMETRIC = Longint;
  OLE_YSIZE_HIMETRIC = Longint;
  OLE_XPOS_CONTAINER = Single;
  OLE_YPOS_CONTAINER = Single;
  OLE_XSIZE_CONTAINER = Single;
  OLE_YSIZE_CONTAINER = Single;
  OLE_TRISTATE = SmallInt;
  OLE_OPTEXCLUSIVE = WordBool;
  OLE_CANCELBOOL = WordBool;
  OLE_ENABLEDEFAULTBOOL = WordBool;
  PPointF = Types.PPointF;
  { Delphi's name of the SDK's VARIANT record (VARIANT_ in Win32.*: VARIANT would hide System.Variant) }
  TVariantArg = VARIANT_;
  PVariantArg = PVARIANT_;
  { Delphi's names of a COM (UTF-16) string }
  POleStr = PWideChar;
  LPOLESTR = PWideChar;
  PPOleStr = ^POleStr;
  { Delphi's: an automation string as its characters (SysAllocString's), not a WideString }
  TBStr = POleStr;
  PBStr = ^TBStr;
  { Delphi's names of a GUID used as an interface or class id, and the arrays COM passes by pointer }
  TIID = TGUID;
  TCLSID = TGUID;
  { a type description's handle (ITypeInfo.GetRefTypeOfImplType) }
  HRefType = Cardinal;
  { Delphi's: a property's id in a property set (PROPSPEC.propid, IPropertyStorage) }
  PROPID = Cardinal;
  TPropID = PROPID;
  PPropID = ^TPropID;
  TDispID = Longint;
  PDispID = ^TDispID;
  TDispIDList = array[0..65535] of TDispID;
  PDispIDList = ^TDispIDList;
  TMultiQIArray = array[0..65535] of TMultiQI;
  PMultiQIArray = ^TMultiQIArray;
  { Delphi's name of CAUUID (ISpecifyPropertyPages.GetPages) }
  TCAGUID = CAUUID;
  PCAGUID = ^TCAGUID;

const
  { the base interfaces' ids as constants (Delphi's Winapi.Ole2 has them; System.Win.ComObj uses them) }
  IID_IUnknown: TGUID = '{00000000-0000-0000-C000-000000000046}';
  IID_IDispatch: TGUID = '{00020400-0000-0000-C000-000000000046}';

  { the SDK's macro, which the metadata does not have }
  CLSCTX_INPROC = CLSCTX_INPROC_SERVER or CLSCTX_INPROC_HANDLER;

{ Delphi's untyped forms (the index and the value by reference) }
function SafeArrayPutElement(psa: PSafeArray; const rgIndices; const pv): HResult; overload; stdcall;
  external 'oleaut32.dll' name 'SafeArrayPutElement';
function SafeArrayGetElement(psa: PSafeArray; const rgIndices; out pv): HResult; overload; stdcall;
  external 'oleaut32.dll' name 'SafeArrayGetElement';

type
  { Delphi's declaration (Longint key state and effect; the metadata's has MODIFIERKEYS_FLAGS, POINTL and
    DROPEFFECT) - the same interface and layout }
  IDropTarget = interface(IUnknown)
    ['{00000122-0000-0000-C000-000000000046}']
    function DragEnter(const dataObj: IDataObject; grfKeyState: Longint; pt: TPoint; var dwEffect: Longint): HResult; stdcall;
    function DragOver(grfKeyState: Longint; pt: TPoint; var dwEffect: Longint): HResult; stdcall;
    function DragLeave: HResult; stdcall;
    function Drop(const dataObj: IDataObject; grfKeyState: Longint; pt: TPoint; var dwEffect: Longint): HResult; stdcall;
  end;

function RegisterDragDrop(wnd: HWND; dropTarget: IDropTarget): HResult; stdcall; external 'ole32.dll' name 'RegisterDragDrop';
{ Delphi's form (the effects are Longint, as IDropSource's and IDropTarget's); the SDK's is Win32.System.Ole's }
function DoDragDrop(const dataObj: IDataObject; const dropSource: IDropSource; dwOKEffects: Longint;
  var dwEffect: Longint): HResult; stdcall; overload; external 'ole32.dll' name 'DoDragDrop';

{ Delphi's form: the objects and the pages by their address (@Control, List.pElems); the SDK's is Win32.System.Ole's }
function OleCreatePropertyFrame(hwndOwner: HWND; x, y: Integer; lpszCaption: POleStr; cObjects: Integer; pObjects: Pointer;
  cPages: Integer; pPageCLSIDs: Pointer; lcid: LCID; dwReserved: Longint; pvReserved: Pointer): HResult; stdcall; overload;
  external 'oleaut32.dll' name 'OleCreatePropertyFrame';

implementation

end.
