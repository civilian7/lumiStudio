/// <summary>
///   What a Firebird connection address says, and the error of the Firebird driver.
/// </summary>
unit Data.Sql.Firebird.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  FirebirdDefaultPort = 3050;

type
  /// <summary>An error of the Firebird server, or of the way to it.</summary>
  EFirebirdError = class(Exception)
  private
    FGdsCode: Integer;
    FSqlState: string;
  public
    constructor Create(AGdsCode: Integer; const ASqlState, AMessage: string);
    /// <summary>The first code of the status vector, such as 335544665 (a key that exists already). 0: none.</summary>
    /// <remarks>Unlike the SQLCODE of the InterBase components, which is one number for many errors.</remarks>
    property GdsCode: Integer read FGdsCode;
    /// <summary>The five characters of SQLSTATE; '' when the client library tells none.</summary>
    property SqlState: string read FSqlState;
  end;

  /// <summary>The parts of <c>firebird://user:password@host:port/database?name=value</c>.</summary>
  /// <remarks>
  ///   With a host the driver talks to the server itself, unless <c>client</c> is given. Without one the client library
  ///   opens the file (embedded) or finds the server of this PC. The database is a path as the server sees it, or an alias.
  /// </remarks>
  TFirebirdConnectionParams = record
    Host: string;
    Port: Integer;
    User: string;
    Password: string;
    Database: string;
    /// <summary><c>role</c>: the SQL role of the session.</summary>
    Role: string;
    /// <summary><c>charset</c>: the character set of the session, UTF8 when it is not given. It is also how text of a
    ///   column with the character set NONE is read and written; without it such text is taken as this PC's ANSI.</summary>
    Charset: string;
    /// <summary><c>client</c>: the path of a client library to go through; <c>library</c>: the one that is found. Empty:
    ///   no library when there is a host.</summary>
    ClientLibrary: string;
    /// <summary><c>encryption=required</c>: refuses a server that does not encrypt the connection. Only without a client
    ///   library.</summary>
    RequireEncryption: Boolean;
    /// <summary><c>isolation=snapshot</c>; read committed otherwise.</summary>
    Snapshot: Boolean;
    /// <summary><c>locktimeout</c>: how many seconds a statement waits for a row another transaction holds. 0: until that
    ///   transaction ends; negative: not at all.</summary>
    LockTimeout: Integer;
    /// <summary><c>application_name</c>: the name the server lists for the program (MON$REMOTE_PROCESS).</summary>
    ApplicationName: string;
    /// <summary>What a link attaches to: <c>host/port:database</c>.</summary>
    function AttachName: string;
  end;

/// <summary>Reads a <c>firebird://</c> address. False: it is none, or names no database.</summary>
function ParseFirebirdURI(const AURI: string; out AParams: TFirebirdConnectionParams): Boolean;
/// <summary>The address to show: without the password and the options.</summary>
function BuildFirebirdURI(const AParams: TFirebirdConnectionParams): string;
/// <summary>The code page of a Firebird character set: 65001 for UTF8. 0: not known.</summary>
function FirebirdCodePage(const ACharset: string): Integer;

implementation

{$REGION 'uses'}
uses
  System.StrUtils;
{$ENDREGION}

constructor EFirebirdError.Create(AGdsCode: Integer; const ASqlState, AMessage: string);
begin
  inherited Create(AMessage);
  FGdsCode := AGdsCode;
  FSqlState := ASqlState;
end;

function TFirebirdConnectionParams.AttachName: string;
begin
  if Host = '' then
    Exit(Database);
  Result := if (Port > 0) and (Port <> FirebirdDefaultPort) then Host + '/' + IntToStr(Port) + ':' + Database
    else Host + ':' + Database;
end;

{ %XX in UTF-8 }
function Decoded(const AText: string): string;
begin
  if Pos('%', AText) = 0 then
    Exit(AText);
  var Source := TEncoding.UTF8.GetBytes(AText);
  var Bytes: TBytes;
  SetLength(Bytes, Length(Source));
  var Count := 0;
  var Position := 0;
  while Position < Length(Source) do
  begin
    var Value := -1;
    if (Source[Position] = Ord('%')) and (Position + 2 < Length(Source)) then
      Value := StrToIntDef('$' + Char(Source[Position + 1]) + Char(Source[Position + 2]), -1);
    if Value >= 0 then
    begin
      Bytes[Count] := Byte(Value);
      Inc(Position, 3);
    end
    else
    begin
      Bytes[Count] := Source[Position];
      Inc(Position);
    end;
    Inc(Count);
  end;
  Result := TEncoding.UTF8.GetString(Bytes, 0, Count);
end;

function Encoded(const AText: string): string;
begin
  Result := '';
  for var Each in TEncoding.UTF8.GetBytes(AText) do
    Result := Result + (if AnsiChar(Each) in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~', '/', ':'] then string(Char(Each))
      else '%' + IntToHex(Each, 2));
end;

function ParseFirebirdURI(const AURI: string; out AParams: TFirebirdConnectionParams): Boolean;
const
  Scheme = 'firebird://';
begin
  AParams := Default(TFirebirdConnectionParams);
  AParams.Port := FirebirdDefaultPort;
  if not AURI.StartsWith(Scheme, True) then
    Exit(False);

  var Rest := Copy(AURI, Length(Scheme) + 1, MaxInt);
  var Options := '';
  var Mark := Pos('?', Rest);
  if Mark > 0 then
  begin
    Options := Copy(Rest, Mark + 1, MaxInt);
    Rest := Copy(Rest, 1, Mark - 1);
  end;

  var Slash := Pos('/', Rest);
  if Slash = 0 then
    Exit(False);
  var Server := Copy(Rest, 1, Slash - 1);
  AParams.Database := Decoded(Copy(Rest, Slash + 1, MaxInt));

  { the last @: a password written as it is may have one }
  var At := Server.LastIndexOf('@');
  if At >= 0 then
  begin
    var Login := Server.Substring(0, At);
    Server := Server.Substring(At + 1);
    var Colon := Pos(':', Login);
    if Colon > 0 then
    begin
      AParams.Password := Decoded(Copy(Login, Colon + 1, MaxInt));
      Login := Copy(Login, 1, Colon - 1);
    end;
    AParams.User := Decoded(Login);
  end;

  { [::1]:3050 }
  var PortAt := Server.LastIndexOf(':');
  if (PortAt >= 0) and (PortAt > Server.LastIndexOf(']')) then
  begin
    AParams.Port := StrToIntDef(Server.Substring(PortAt + 1), FirebirdDefaultPort);
    Server := Server.Substring(0, PortAt);
  end;
  AParams.Host := Decoded(Server);

  for var Option in Options.Split(['&']) do
  begin
    var Equal := Pos('=', Option);
    if Equal = 0 then
      Continue;
    var Value := Decoded(Copy(Option, Equal + 1, MaxInt).Replace('+', ' '));
    case LowerCase(Decoded(Copy(Option, 1, Equal - 1))) of
      'role': AParams.Role := Value;
      'charset': AParams.Charset := UpperCase(Value.Trim);
      'client': AParams.ClientLibrary := Value;
      'encryption': AParams.RequireEncryption := SameText(Value.Trim, 'required');
      'isolation': AParams.Snapshot := SameText(Value.Trim, 'snapshot');
      'locktimeout': AParams.LockTimeout := StrToIntDef(Value.Trim, 0);
      'application_name': AParams.ApplicationName := Value;
    end;
  end;
  Result := AParams.Database <> '';
end;

function BuildFirebirdURI(const AParams: TFirebirdConnectionParams): string;
begin
  Result := 'firebird://';
  if AParams.User <> '' then
    Result := Result + Encoded(AParams.User) + '@';
  if AParams.Host <> '' then
    Result := Result + AParams.Host + ':' + IntToStr(AParams.Port);
  Result := Result + '/' + Encoded(AParams.Database);
end;

function FirebirdCodePage(const ACharset: string): Integer;
begin
  case ACharset of
    'UTF8', 'UNICODE_FSS': Exit(65001);
    'ASCII': Exit(20127);
    'SJIS_0208': Exit(932);
    'GBK', 'GB_2312': Exit(936);
    'GB18030': Exit(54936);
    'KSC_5601': Exit(949);
    'BIG_5': Exit(950);
    'EUCJ_0208': Exit(20932);
    'KOI8R': Exit(20866);
    'KOI8U': Exit(21866);
    'TIS620': Exit(874);
    'ISO8859_1': Exit(28591);
  end;
  if ACharset.StartsWith('WIN') and TryStrToInt(Copy(ACharset, 4, 4), Result) then
    Exit;
  if ACharset.StartsWith('DOS') and TryStrToInt(Copy(ACharset, 4, 3), Result) then
    Exit;
  if ACharset.StartsWith('ISO8859_') and TryStrToInt(Copy(ACharset, 9, 2), Result) then
    Exit(28590 + Result);
  Result := 0;
end;

end.
