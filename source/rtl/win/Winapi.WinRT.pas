unit Winapi.WinRT;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ The part of Delphi's Winapi.WinRT that the platform uses:
  HSTRING, IInspectable and the activation and string functions of combase. }

interface

{ enumerations of Windows: 4 bytes, as it writes them into "out" parameters }
{$MINENUMSIZE 4}

uses
  Winapi.Windows;

type
  HSTRING = type THandle;
  PHSTRING = ^HSTRING;
  TrustLevel = (BaseTrust, PartialTrust, FullTrust);

  IInspectable = interface(IUnknown)
    ['{AF86E2E0-B12D-4C6A-9C5A-D7AA65101E90}']
    function GetIids(out iidCount: Cardinal; out iids: PGUID): HRESULT; stdcall;
    function GetRuntimeClassName(out className: HSTRING): HRESULT; stdcall;
    function GetTrustLevel(out trust: TrustLevel): HRESULT; stdcall;
  end;
  PIInspectable = ^IInspectable;

  IActivationFactory = interface(IInspectable)
    ['{00000035-0000-0000-C000-000000000046}']
    function ActivateInstance(out instance: IInspectable): HRESULT; stdcall;
  end;

  RO_INIT_TYPE = (RO_INIT_SINGLETHREADED = 0, RO_INIT_MULTITHREADED = 1);

function WindowsCreateString(sourceString: PWideChar; length: UINT32; out Str: HSTRING): HRESULT; stdcall;
  external 'combase.dll' name 'WindowsCreateString';
function WindowsDeleteString(Str: HSTRING): HRESULT; stdcall; external 'combase.dll' name 'WindowsDeleteString';
function WindowsGetStringRawBuffer(str: HSTRING; len: PCardinal): PWideChar; stdcall;
  external 'combase.dll' name 'WindowsGetStringRawBuffer';
function RoInitialize(InitType: RO_INIT_TYPE): HRESULT; stdcall; external 'combase.dll' name 'RoInitialize';
procedure RoUninitialize; stdcall; external 'combase.dll' name 'RoUninitialize';
function RoActivateInstance(activatableClassId: HSTRING; out instance: IInspectable): HRESULT; stdcall;
  external 'combase.dll' name 'RoActivateInstance';
function RoGetActivationFactory(activatableClassId: HSTRING; const iid: TGUID; out factory): HRESULT; stdcall;
  external 'combase.dll' name 'RoGetActivationFactory';

implementation

end.
