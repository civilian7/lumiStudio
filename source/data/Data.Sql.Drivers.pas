/// <summary>
///   The drivers TDatabase can open, by name. A driver's unit registers itself in its initialization, so a unit in
///   uses (or a package loaded) is all a new one takes: nothing of the platform is changed for it.
/// </summary>
unit Data.Sql.Drivers;

interface

type
  /// <summary>
  ///   The name of a driver: 'PostgreSQL', or a constant such as <c>dbPostgreSQL</c>. A text and not an enumeration,
  ///   since any unit may add one: <c>case</c> takes it, <c>in [..]</c> and <c>Ord</c> do not.
  ///   <see cref="DatabaseDrivers"/> lists the ones there are.
  /// </summary>
  TDatabaseDriver = type string;

const
  dbSQLite = 'SQLite';
  dbPostgreSQL = 'PostgreSQL';
  dbMySQL = 'MySQL';
  dbOracle = 'Oracle';
  dbSQLServer = 'SQLServer';
  dbODBC = 'ODBC';

type
  /// <summary>
  ///   What TDatabase has to know of a driver. Registered by the driver's unit beside its provider factory:
  ///   <c>RegisterDatabaseDriver(TDatabaseDriverInfo.Make('Firebird', 'Firebird', 'firebird', 'firebird', 3050))</c>.
  /// </summary>
  TDatabaseDriverInfo = record
    /// <summary>What TDatabase.Driver holds and a form file has. An identifier: its constant is db + Name.</summary>
    Name: string;
    /// <summary>The name shown to a person: 'SQL Server'.</summary>
    DisplayName: string;
    /// <summary>The name of its provider factory (TDatabaseManager.RegisterFactory), and the scheme of its
    /// URIs.</summary>
    Dialect: string;
    /// <summary>What <c>databaseId=".."</c> of a mapper calls it.</summary>
    DatabaseId: string;
    /// <summary>The port a new connection is given; 0: none.</summary>
    DefaultPort: Integer;
    /// <summary>The factory takes no password of its own: TDatabase puts it in the URI.</summary>
    HasPasswordInUri: Boolean;
    /// <summary>TDatabase.ClientName has to be in the URI, because the server takes it at the login only.</summary>
    TakesNameAtLogin: Boolean;
    class function Make(const AName, ADisplayName, ADialect, ADatabaseId: string; ADefaultPort: Integer = 0;
      AHasPasswordInUri: Boolean = False; ATakesNameAtLogin: Boolean = False): TDatabaseDriverInfo; static;
  end;

/// <summary>
///   Adds a driver, or replaces the one of that name. Warning: no lock, so call it from the initialization of the
///   driver's unit only, and <see cref="UnregisterDatabaseDriver"/> from its finalization.
/// </summary>
procedure RegisterDatabaseDriver(const AInfo: TDatabaseDriverInfo);
/// <summary>Takes a driver off; a name that is not registered is ignored.</summary>
procedure UnregisterDatabaseDriver(const AName: string);
/// <summary>The registered drivers, in the order they were registered.</summary>
function DatabaseDrivers: TArray<TDatabaseDriverInfo>;
/// <summary>Finds a driver by its name, in any case. False: none of that name, AInfo is empty.</summary>
function FindDatabaseDriver(const AName: string; out AInfo: TDatabaseDriverInfo): Boolean;
/// <summary>Finds a driver by its dialect, in any case. False: none, AInfo is empty.</summary>
function FindDriverOfDialect(const ADialect: string; out AInfo: TDatabaseDriverInfo): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

var
  Drivers: TArray<TDatabaseDriverInfo>;

class function TDatabaseDriverInfo.Make(const AName, ADisplayName, ADialect, ADatabaseId: string; ADefaultPort: Integer;
  AHasPasswordInUri, ATakesNameAtLogin: Boolean): TDatabaseDriverInfo;
begin
  Result.Name := AName;
  Result.DisplayName := ADisplayName;
  Result.Dialect := ADialect;
  Result.DatabaseId := ADatabaseId;
  Result.DefaultPort := ADefaultPort;
  Result.HasPasswordInUri := AHasPasswordInUri;
  Result.TakesNameAtLogin := ATakesNameAtLogin;
end;

procedure RegisterDatabaseDriver(const AInfo: TDatabaseDriverInfo);
begin
  var Info := AInfo;
  { literals live in the package of the driver, which may be unloaded while a TDatabase still holds the name }
  UniqueString(Info.Name);
  UniqueString(Info.DisplayName);
  UniqueString(Info.Dialect);
  UniqueString(Info.DatabaseId);

  for var I := 0 to High(Drivers) do
    if SameText(Drivers[I].Name, Info.Name) then
    begin
      Drivers[I] := Info;
      Exit;
    end;
  Drivers := Drivers + [Info];
end;

procedure UnregisterDatabaseDriver(const AName: string);
begin
  for var I := 0 to High(Drivers) do
    if SameText(Drivers[I].Name, AName) then
    begin
      Delete(Drivers, I, 1);
      Exit;
    end;
end;

function DatabaseDrivers: TArray<TDatabaseDriverInfo>;
begin
  Result := Copy(Drivers);
end;

function FindDatabaseDriver(const AName: string; out AInfo: TDatabaseDriverInfo): Boolean;
begin
  for var Info in Drivers do
    if SameText(Info.Name, AName) then
    begin
      AInfo := Info;
      Exit(True);
    end;
  AInfo := Default(TDatabaseDriverInfo);
  Result := False;
end;

function FindDriverOfDialect(const ADialect: string; out AInfo: TDatabaseDriverInfo): Boolean;
begin
  for var Info in Drivers do
    if SameText(Info.Dialect, ADialect) then
    begin
      AInfo := Info;
      Exit(True);
    end;
  AInfo := Default(TDatabaseDriverInfo);
  Result := False;
end;

{ Driver = dbPostgreSQL of a form file: how it was written while the property was an enumeration }
function IdentToDriver(const AIdent: string; var AText: string): Boolean;
begin
  var Info: TDatabaseDriverInfo;
  Result := AIdent.StartsWith('db', True) and FindDatabaseDriver(AIdent.Substring(2), Info);
  if Result then
    AText := Info.Name;
end;

initialization
  RegisterStringConsts(TypeInfo(TDatabaseDriver), IdentToDriver);

finalization
  UnregisterStringConsts(TypeInfo(TDatabaseDriver));

end.
