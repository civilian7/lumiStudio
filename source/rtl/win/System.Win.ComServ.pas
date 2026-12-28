{
    This file is part of the Free Pascal run time library.
    Copyright (c) 2006 by Florian Klaempfl
    member of the Free Pascal development team.

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}
unit System.Win.ComServ;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ Delphi's System.Win.ComServ: the COM server a library is (ComServer) and the routines it exports. From the Free Pascal
  unit; changed: a library no object of which lives can be unloaded, a failure of the registration removes what was
  written and is told as what it is, and DllInstall registers for the user alone (regsvr32 /n /i:user), which needs no
  administrator.

    library Orders;
    uses System.Win.ComServ, OrdersObject;
    exports DllGetClassObject, DllCanUnloadNow, DllRegisterServer, DllUnregisterServer, DllInstall;
    begin
    end. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.ActiveX,
  System.Win.ComObj;
{$ENDREGION}

type
  TStartMode = (smStandalone, smAutomation, smRegServer, smUnregServer);
  TLastReleaseEvent = procedure(var Shutdown: Boolean) of object;

  TComServer = class(TComServerObject)
  private
    FObjectCount: Integer;
    FFactoryCount: Integer;
    FTypeLib: ITypeLib;
    FTypeLibFile: string;
    FServerName: string;
    FServerFileName: string;
    FHelpFileName: string;
    FIsInprocServer: Boolean;
    FStartMode: TStartMode;
    FOnLastRelease: TLastReleaseEvent;
    FOnTypeLibNeeded: TNotifyEvent;
    procedure FreeFactory(AFactory: TComObjectFactory);
    procedure RegisterFactory(AFactory: TComObjectFactory);
    procedure UnregisterFactory(AFactory: TComObjectFactory);
    procedure RegisterFactoryObject(AFactory: TComObjectFactory);
    procedure LastReleased;
    procedure UnregisterTypeLib;
  protected
    function CountObject(Created: Boolean): Integer; override;
    function CountFactory(Created: Boolean): Integer; override;
    function GetHelpFileName: string; override;
    function GetServerFileName: string; override;
    function GetServerKey: string; override;
    function GetServerName: string; override;
    function GetStartSuspended: Boolean; override;
    function GetTypeLib: ITypeLib; override;
    procedure SetHelpFileName(const Value: string); override;
  public
    constructor Create;
    destructor Destroy; override;
    { no object of the library lives, and nobody holds it (LockServer) }
    function CanUnloadNow: Boolean;
    { a program's classes, ready to be made by others (Run of a program that is a server) }
    procedure RegisterClassObjects;
    { the type library and the classes in the registry. One that fails takes out what it wrote and raises }
    procedure RegisterServer;
    procedure UnRegisterServer;
    procedure SetServerName(const AName: string);
    { a type library that is not in the program's own file }
    procedure SetTypeLib(const ATypeLib: ITypeLib; const AFileName: string);
    property IsInprocServer: Boolean read FIsInprocServer write FIsInprocServer;
    property ObjectCount: Integer read FObjectCount;
    property StartMode: TStartMode read FStartMode;
    property OnLastRelease: TLastReleaseEvent read FOnLastRelease write FOnLastRelease;
    { before the server is registered: the one who makes the type library gives it (SetTypeLib) }
    property OnTypeLibNeeded: TNotifyEvent read FOnTypeLibNeeded write FOnTypeLibNeeded;
  end;

var
  { DllInstall with a command line it does not know: what a unit of the library makes of it (False: nothing) }
  InstallCommandHook: function(const ACommandLine: string; out AResult: HRESULT): Boolean = nil;
  ComServer: TComServer = nil;

function DllGetClassObject(constref AClassId, AInterfaceId: TGUID; out AObject): HRESULT; stdcall;
function DllCanUnloadNow: HRESULT; stdcall;
function DllRegisterServer: HRESULT; stdcall;
function DllUnregisterServer: HRESULT; stdcall;
{ regsvr32 /n /i:user <file>: for this user alone (with /u: taken out again) }
function DllInstall(AInstall: BOOL; ACommandLine: PWideChar): HRESULT; stdcall;

implementation

const
  SELFREG_E_TYPELIB = HRESULT($80040200);
  SELFREG_E_CLASS = HRESULT($80040201);

procedure OaEnablePerUserTLibRegistration; stdcall; external 'oleaut32.dll' name 'OaEnablePerUserTLibRegistration';
function OverridePredefinedKey(AKey, ANewKey: HKEY): Longint; stdcall; external 'advapi32.dll' name 'RegOverridePredefKey';

function ModuleFileName: string;
begin
  var Buffer: array[0..32767] of WideChar;
  SetString(Result, PWideChar(@Buffer), GetModuleFileNameW(HInstance, Buffer, Length(Buffer)));
end;

{$REGION 'exports'}

function DllGetClassObject(constref AClassId, AInterfaceId: TGUID; out AObject): HRESULT;
begin
  Pointer(AObject) := nil;
  try
    var Factory := ComClassManager.GetFactoryFromClassID(AClassId);
    if not Assigned(Factory) then
      Result := CLASS_E_CLASSNOTAVAILABLE
    else if Factory.GetInterface(AInterfaceId, AObject) then
      Result := S_OK
    else
      Result := E_NOINTERFACE;
  except
    Result := E_UNEXPECTED;
  end;
end;

function DllCanUnloadNow: HRESULT;
begin
  Result := if not Assigned(ComServer) or ComServer.CanUnloadNow then S_OK else S_FALSE;
end;

{ what a registration raised, as its caller reads it: the system's own code (access denied) where there is one }
function FailureOf(AError: Exception): HRESULT;
begin
  if AError is EOleSysError then
    Result := EOleSysError(AError).ErrorCode
  else if (AError is EOSError) and (EOSError(AError).ErrorCode <> 0) then
    Result := HRESULT(Cardinal(EOSError(AError).ErrorCode and $FFFF) or $80070000)
  else
    Result := SELFREG_E_CLASS;
  if Succeeded(Result) then
    Result := SELFREG_E_CLASS;
end;

function DllRegisterServer: HRESULT;
begin
  try
    ComServer.RegisterServer;
    Result := S_OK;
  except
    on E: Exception do
      Result := FailureOf(E);
  end;
end;

function DllUnregisterServer: HRESULT;
begin
  try
    ComServer.UnRegisterServer;
    Result := S_OK;
  except
    on E: Exception do
      Result := FailureOf(E);
  end;
end;

function DllInstall(AInstall: BOOL; ACommandLine: PWideChar): HRESULT;
begin
  var UserKey: HKEY := 0;
  if SameText(string(ACommandLine).Trim, 'user') then
  begin
    { the classes' key is this user's own from here on }
    var Error := RegCreateKeyExW(HKEY_CURRENT_USER, 'Software\Classes', 0, nil, 0, KEY_ALL_ACCESS, nil, UserKey, nil);
    if Error = 0 then
      Error := OverridePredefinedKey(HKEY_CLASSES_ROOT, UserKey);
    if UserKey <> 0 then
      RegCloseKey(UserKey);
    if Error <> 0 then
      Exit(HRESULT(Cardinal(Error and $FFFF) or $80070000));
    OaEnablePerUserTLibRegistration;
  end
  else if string(ACommandLine).Trim <> '' then
  begin
    if not (AInstall and Assigned(InstallCommandHook) and InstallCommandHook(string(ACommandLine), Result)) then
      Result := E_INVALIDARG;
    Exit;
  end;
  try
    Result := if AInstall then DllRegisterServer else DllUnregisterServer;
  finally
    if UserKey <> 0 then
      OverridePredefinedKey(HKEY_CLASSES_ROOT, 0);
  end;
end;

{$ENDREGION}

{$REGION 'TComServer'}

constructor TComServer.Create;
const
  Switches: TSysCharSet = ['/', '-'];
begin
  inherited Create;
  FIsInprocServer := ModuleIsLib;
  FServerFileName := ModuleFileName;
  FTypeLibFile := FServerFileName;
  { a type library in the file (a resource); none: SetTypeLib gives one, or there is none }
  if Failed(LoadTypeLib(PWideChar(FServerFileName), FTypeLib)) then
    FTypeLib := nil;

  if FIsInprocServer then
    Exit;
  if FindCmdLineSwitch('automation', Switches, True) or FindCmdLineSwitch('embedding', Switches, True) then
    FStartMode := smAutomation
  else if FindCmdLineSwitch('regserver', Switches, True) then
    FStartMode := smRegServer
  else if FindCmdLineSwitch('unregserver', Switches, True) then
    FStartMode := smUnregServer;
end;

destructor TComServer.Destroy;
begin
  ComClassManager.ForEachFactory(Self, @FreeFactory, True);
  FTypeLib := nil;
  inherited Destroy;
end;

procedure TComServer.FreeFactory(AFactory: TComObjectFactory);
begin
  AFactory.Free;
end;

function TComServer.CountObject(Created: Boolean): Integer;
begin
  if Created then
    Exit(InterlockedIncrement(FObjectCount));
  Result := InterlockedDecrement(FObjectCount);
  if (Result = 0) and not FIsInprocServer then
    LastReleased;
end;

procedure TComServer.LastReleased;
begin
  var Shutdown := FStartMode = smAutomation;
  if Assigned(FOnLastRelease) then
    FOnLastRelease(Shutdown);
  if Shutdown then
    PostThreadMessageW(MainThreadID, WM_QUIT, 0, 0);
end;

function TComServer.CountFactory(Created: Boolean): Integer;
begin
  Result := if Created then InterlockedIncrement(FFactoryCount) else InterlockedDecrement(FFactoryCount);
end;

function TComServer.CanUnloadNow: Boolean;
begin
  Result := (FObjectCount = 0) and (FFactoryCount = 0);
end;

function TComServer.GetHelpFileName: string;
begin
  Result := FHelpFileName;
end;

procedure TComServer.SetHelpFileName(const Value: string);
begin
  FHelpFileName := Value;
end;

function TComServer.GetServerFileName: string;
begin
  Result := FServerFileName;
end;

function TComServer.GetServerKey: string;
begin
  Result := if FIsInprocServer then 'InprocServer32' else 'LocalServer32';
end;

procedure TComServer.SetServerName(const AName: string);
begin
  FServerName := AName;
end;

function TComServer.GetServerName: string;
begin
  Result := FServerName;
  if Result <> '' then
    Exit;
  if Assigned(FTypeLib) then
  begin
    var Name: WideString := '';
    if Succeeded(FTypeLib.GetDocumentation(-1, PBSTR(@Name), nil, nil, nil)) then
      Result := Name;
  end;
  if Result = '' then
    Result := ChangeFileExt(ExtractFileName(FServerFileName), '');
end;

function TComServer.GetStartSuspended: Boolean;
begin
  Result := False;
end;

function TComServer.GetTypeLib: ITypeLib;
begin
  Result := FTypeLib;
end;

procedure TComServer.SetTypeLib(const ATypeLib: ITypeLib; const AFileName: string);
begin
  FTypeLib := ATypeLib;
  FTypeLibFile := AFileName;
end;

procedure TComServer.RegisterFactoryObject(AFactory: TComObjectFactory);
begin
  AFactory.RegisterClassObject;
end;

procedure TComServer.RegisterClassObjects;
begin
  ComClassManager.ForEachFactory(Self, @RegisterFactoryObject);
end;

procedure TComServer.RegisterFactory(AFactory: TComObjectFactory);
begin
  if AFactory.Instancing <> ciInternal then
    AFactory.UpdateRegistry(True);
end;

procedure TComServer.UnregisterFactory(AFactory: TComObjectFactory);
begin
  if AFactory.Instancing <> ciInternal then
    AFactory.UpdateRegistry(False);
end;

procedure TComServer.RegisterServer;
begin
  if Assigned(FOnTypeLibNeeded) then
    FOnTypeLibNeeded(Self);
  try
    if Assigned(FTypeLib) then
      OleCheck(RegisterTypeLib(FTypeLib, PWideChar(FTypeLibFile), nil));
    ComClassManager.ForEachFactory(Self, @RegisterFactory);
  except
    { half a registration is worse than none }
    try
      UnRegisterServer;
    except
      { the first failure is the one told }
    end;
    raise;
  end;
end;

procedure TComServer.UnregisterTypeLib;
begin
  var Attributes: PTLibAttr := nil;
  if not Assigned(FTypeLib) or Failed(FTypeLib.GetLibAttr(@Attributes)) then
    Exit;
  try
    { one that is not there is none to take out }
    Winapi.ActiveX.UnRegisterTypeLib(Attributes^.guid, Attributes^.wMajorVerNum, Attributes^.wMinorVerNum, Attributes^.lcid,
      Attributes^.syskind);
  finally
    FTypeLib.ReleaseTLibAttr(Attributes^);
  end;
end;

procedure TComServer.UnRegisterServer;
begin
  UnregisterTypeLib;
  ComClassManager.ForEachFactory(Self, @UnregisterFactory);
end;

{$ENDREGION}

initialization
  ComServer := TComServer.Create;

finalization
  FreeAndNil(ComServer);

end.
