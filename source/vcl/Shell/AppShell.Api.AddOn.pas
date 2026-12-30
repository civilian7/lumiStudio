/// <summary>
///   Add-on entry point: an add-on BPL only announces its <c>IAddOn</c> class with <c>TAddOns.Register</c>.
/// </summary>
/// <remarks>
///   <para>Shape of an add-on unit:</para>
///   <code>initialization
///     TAddOns.Register(THelloAddOn);
///   finalization
///     TAddOns.Unregister(THelloAddOn);</code>
///   <para>The shell's add-on manager (<c>TAddOnManager</c>) loads the BPL, finds the module's classes, creates them
///   and calls <c>Initialize</c>. When unloading, the order is: close the module's screens → <c>Finalize</c> →
///   <c>Revoke</c> the add-on's contributions in reverse order → remove notifications → discard pending work →
///   release the owned root → unregister → drop the instance → leftover check → unload.</para>
///   <para>Warning: in <c>initialization</c> only register. At that time the shell is not ready to receive the
///   add-on.</para>
/// </remarks>
unit AppShell.Api.AddOn;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  AppShell.Api,
  AppShell.Api.Packages;
{$ENDREGION}

type
  /// <summary>Context the shell hands to an add-on.</summary>
  IAddOnContext = interface
    ['{D8C5E634-5387-40BC-9617-FE5FDF37437B}']
    /// <summary>Root of the shell services.</summary>
    function  Services: IShellServices;
    /// <summary>ID of this add-on (the manifest's <c>id</c>).</summary>
    function  AddOnId: string;
    /// <summary>
    ///   Owner of the components the add-on creates. The shell frees it when unloading the add-on: the add-on does not
    ///   need to release what it hung here.
    /// </summary>
    function  Owner: TComponent;
    /// <summary>Queues work to run at main thread idle. When the add-on is unloaded, what has not run yet is
/// discarded.</summary>
    procedure Queue(const AProc: TProc);
    /// <summary>Logs with the add-on name attached.</summary>
    procedure Log(const AText: string);
    /// <summary>Settings section name of this add-on (<c>addon.&lt;id&gt;</c>).</summary>
    function  SettingsSection: string;
  end;

  /// <summary>One add-on.</summary>
  IAddOn = interface
    ['{2B63AA86-F8A8-4D21-915A-E383566BF79C}']
    /// <summary>Add-on ID: must equal the manifest's <c>id</c>.</summary>
    function  Id: string;
    /// <summary>
    ///   Puts contributions into the shell. The shell calls it inside this add-on's context (<c>TAddOnScope</c>), so
    ///   everything put in is attached to this add-on. If it raises an exception, only this add-on is isolated.
    /// </summary>
    procedure Initialize(const ACtx: IAddOnContext);
    /// <summary>Right before unloading: release what the add-on holds separately. The shell removes the
/// contributions.</summary>
    procedure Finalize;
  end;

  /// <summary>Base of add-on classes: the shell creates them from just the class reference through a virtual
/// constructor.</summary>
  TAddOn = class(TInterfacedObject, IAddOn)
  public
    /// <summary>Constructor the shell calls. Do not touch shell services here (do it in <c>Initialize</c>).</summary>
    constructor Create; virtual;
    /// <summary>Add-on ID.</summary>
    function  Id: string; virtual; abstract;
    /// <summary>Puts in contributions. Does nothing by default.</summary>
    procedure Initialize(const ACtx: IAddOnContext); virtual;
    /// <summary>Releases what is held. Does nothing by default.</summary>
    procedure Finalize; virtual;
  end;

  /// <summary>Add-on class reference.</summary>
  TAddOnClass = class of TAddOn;

  /// <summary>
  ///   What the add-on manager asks the host windows when unloading an add-on: the workspace (including floating
  ///   windows) implements it and attaches it with <c>IAddOnServices2.AddHostLink</c>.
  /// </summary>
  IAddOnHostLink = interface
    ['{0C8F0B7D-5B0A-4E0F-9D5C-6F27B1E5A3C4}']
    /// <summary>
    ///   Closes the screens that module provided in all hosts (going through <c>CanClose</c> and state saving).
    /// </summary>
    /// <param name="AModule">Module handle of the BPL to unload.</param>
    /// <param name="AAddOnId">Add-on ID to unload.</param>
    /// <returns>True if all were closed. False if any refused to close: the manager does not unload.</returns>
    function  CloseModuleScreens(AModule: HMODULE; const AAddOnId: string): Boolean;
    /// <summary>Roots to pass to the leftover check (host windows). The manager already includes the shell form.</summary>
    function  HostRoots: TArray<TComponent>;
  end;

  /// <summary>
  ///   Version that adds turning on and off, loading and unloading on request, and receiving server-deployed add-ons to
  ///   the add-on list and state.
  /// </summary>
  /// <remarks>
  ///   Warning: main thread only. Loading and unloading finish on the spot (not asynchronous).
  /// </remarks>
  IAddOnServices2 = interface(IAddOnServices)
    ['{3E1A7C52-9F4B-4D8E-A6C1-0B5D27E9F318}']
    /// <summary>Whether it is on (the value kept in settings. A newly seen add-on is on).</summary>
    function  IsEnabled(const AId: string): Boolean;
    /// <summary>Turns it on or off and records it in settings: turning on loads, turning off unloads.</summary>
    /// <returns>True if the requested state was reached (turning off returns True even if it could not unload, since
    /// it is left out on the next run).</returns>
    function  SetEnabled(const AId: string; AEnabled: Boolean): Boolean;
    /// <summary>Loads. True if already loaded. False if off or if it fails the check (the reason is in
/// <c>Info.Message</c>).</summary>
    function  Load(const AId: string): Boolean;
    /// <summary>Unloads. True if not loaded. False if a screen refused to close or leftovers remain.</summary>
    function  Unload(const AId: string): Boolean;
    /// <summary>Unloads and loads again (reads the new BPL in the folder).</summary>
    function  Reload(const AId: string): Boolean;
    /// <summary>
    ///   Adds the add-on folder sent down by the server (package type <c>addon</c>) to the list and loads it. Called by
    ///   the package manager.
    /// </summary>
    /// <param name="AFolder">Folder with <c>manifest.json</c> and the entry BPL (the installed version
    /// folder).</param>
    /// <param name="AVerifiedKeyId">
    ///   Key ID whose signature envelope and file hashes the package manager verified. If empty, it is considered
    ///   unsigned and rejected.
    /// </param>
    /// <param name="AId">Add-on ID that was read.</param>
    /// <returns>True if loaded.</returns>
    function  AddDelivered(const AFolder, AVerifiedKeyId: string; out AId: string): Boolean;
    /// <summary>Unloads a server-deployed add-on and removes it from the list (before deleting the package).</summary>
    function  RemoveDelivered(const AId: string): Boolean;
    /// <summary>Attaches a host window link: asked for closing screens and leftover roots when unloading.</summary>
    function  AddHostLink(const ALink: IAddOnHostLink): Integer;
    /// <summary>Removes the link of that number.</summary>
    procedure RemoveHostLink(AIndex: Integer);
  end;

  /// <summary>One registration: a class and the module that contains the class.</summary>
  TAddOnRegistration = record
    /// <summary>Add-on class.</summary>
    AddOnClass: TAddOnClass;
    /// <summary>The module (BPL or exe) that contains the class.</summary>
    Module: HMODULE;
  end;

  /// <summary>
  ///   Registry of add-on classes. A module is attached to each registration, so the manager picks and creates only
  ///   the add-ons of the BPL just loaded.
  /// </summary>
  /// <remarks>
  ///   Warning: the storage is a single global of this unit: it is in the appshell package, so there is one per process
  ///   (not a generic class var). When a module is unloaded, its registrations drop out by themselves.
  /// </remarks>
  TAddOns = record
  public
    /// <summary>Registers an add-on class. Does nothing if it is already there.</summary>
    class procedure Register(AClass: TAddOnClass); static;
    /// <summary>Unregisters. Does nothing if not there.</summary>
    class procedure Unregister(AClass: TAddOnClass); static;
    /// <summary>All registrations (in registration order).</summary>
    class function  Registrations: TArray<TAddOnRegistration>; static;
    /// <summary>Add-on classes in that module (in registration order).</summary>
    class function  FindByModule(AModule: HMODULE): TArray<TAddOnClass>; static;
    /// <summary>Number of registrations.</summary>
    class function  Count: Integer; static;
    /// <summary>Removes all registrations of that module and returns how many (called automatically when the module is
/// unloaded).</summary>
    class function  PurgeModule(AModule: HMODULE): Integer; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections;
{$ENDREGION}

var
  GAddOns: TList<TAddOnRegistration> = nil;

procedure AddOnsModuleUnload(AInstance: THandle);
begin
  TAddOns.PurgeModule(HMODULE(AInstance));
end;

{$REGION 'TAddOn'}

constructor TAddOn.Create;
begin
  inherited Create;
end;

procedure TAddOn.Initialize(const ACtx: IAddOnContext);
begin
  // 기본 확장은 넣는 것이 없다.
end;

procedure TAddOn.Finalize;
begin
  // 기본 확장은 붙든 것이 없다.
end;

{$ENDREGION}

{$REGION 'TAddOns'}

class procedure TAddOns.Register(AClass: TAddOnClass);
var
  LReg: TAddOnRegistration;
begin
  if (GAddOns = nil) or (AClass = nil) then
  begin
    Exit;
  end;

  for var LItem in GAddOns do
  begin
    if LItem.AddOnClass = AClass then
    begin
      Exit;
    end;
  end;

  LReg.AddOnClass := AClass;
  LReg.Module := FindClassHInstance(AClass);
  GAddOns.Add(LReg);
end;

class procedure TAddOns.Unregister(AClass: TAddOnClass);
begin
  if GAddOns = nil then
  begin
    Exit;
  end;

  for var I := GAddOns.Count - 1 downto 0 do
  begin
    if GAddOns[I].AddOnClass = AClass then
    begin
      GAddOns.Delete(I);
    end;
  end;
end;

class function TAddOns.Registrations: TArray<TAddOnRegistration>;
begin
  Result := nil;
  if GAddOns <> nil then
  begin
    Result := GAddOns.ToArray;
  end;
end;

class function TAddOns.FindByModule(AModule: HMODULE): TArray<TAddOnClass>;
begin
  Result := nil;
  if GAddOns = nil then
  begin
    Exit;
  end;

  for var LItem in GAddOns do
  begin
    if LItem.Module = AModule then
    begin
      Result := Result + [LItem.AddOnClass];
    end;
  end;
end;

class function TAddOns.Count: Integer;
begin
  Result := 0;
  if GAddOns <> nil then
  begin
    Result := GAddOns.Count;
  end;
end;

class function TAddOns.PurgeModule(AModule: HMODULE): Integer;
begin
  Result := 0;
  if (GAddOns = nil) or (AModule = 0) then
  begin
    Exit;
  end;

  for var I := GAddOns.Count - 1 downto 0 do
  begin
    if GAddOns[I].Module = AModule then
    begin
      GAddOns.Delete(I);
      Inc(Result);
    end;
  end;
end;

{$ENDREGION}

initialization
  GAddOns := TList<TAddOnRegistration>.Create;
  AddModuleUnloadProc(AddOnsModuleUnload);

finalization
  RemoveModuleUnloadProc(AddOnsModuleUnload);
  FreeAndNil(GAddOns);

end.
