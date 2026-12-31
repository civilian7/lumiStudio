/// <summary>Stand-in PostgreSQL, MySQL and SQL Server for the tests of transactions: they keep what is saved and what
/// an open transaction holds, and treat a statement that fails as the real server does.</summary>
/// <remarks>What a statement does is told by a word in it: "broken" fails, "deadlock" fails as a deadlock victim,
/// "endsitself" commits what the transaction holds and fails after it, "untyped" cannot be described before it runs,
/// "leavesopen" leaves a transaction of its own open, "lockwait" as a lock waited for too long, "conversion" as a failed conversion, "die" closes the connection. An
/// insert, an update and a create are kept as text. MySQL and SQL Server: "select lost 3" gives three rows and no end: the
/// connection is closed. SQL Server's session keeps its options, which "print session" shows in
/// what was seen; the mark in a packet's head that renews the session is obeyed.</remarks>
unit TransactionServers;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils,
  System.Math,
  System.Classes,
  System.SyncObjs;
{$ENDREGION}

type
  TSocketHandle = NativeUInt;

  TTransactionServer = class;

  { one accepted connection: Serve returns when the client is gone. The server ends it, waits for it and frees it. }
  TServerSession = class(TThread)
  protected
    FServer: TTransactionServer;
    FSocket: TSocketHandle;
    { what the open transaction holds }
    FPending: TArray<string>;
    FInTransaction: Boolean;
    { the answer being made has no end: it is sent as far as it goes, and the connection is closed }
    FLost: Boolean;
    function ReadBytes(ACount: Integer): TBytes;
    procedure SendBytes(const ABytes: TBytes);
    procedure Execute; override;
    procedure Serve; virtual; abstract;
    procedure Change(const ASql: string);
    procedure SaveAll;
  public
    constructor Create(AServer: TTransactionServer; ASocket: TSocketHandle);
  end;

  TServerSessionClass = class of TServerSession;

  TTransactionServer = class(TThread)
  private
    FListener: TSocketHandle;
    FLock: TCriticalSection;
    FPort: Integer;
    FSessionClass: TServerSessionClass;
    { made by the accepting thread alone }
    FSessions: TArray<TServerSession>;
    FSaved: TArray<string>;
    FSeen: TArray<string>;
  protected
    procedure Execute; override;
  public
    { the questions a client has sent and waited for since Forget }
    Trips: Integer;
    { the next request waits this long (ms) for its answer }
    Stall: Integer;
    { MySQL: innodb_rollback_on_timeout }
    RollbackOnTimeout: Boolean;
    { SQL Server: XACT_ABORT ON, every error ends the transaction }
    AbortsOnError: Boolean;
    { SQL Server: ON stays ON in the question for the types, whatever the text around it says }
    AbortsAnyway: Boolean;
    { what becomes of a question to the dictionary: refused, or cut, a row and then the error, or lost, a row and the
      connection is closed; "" for the usual answer }
    Dictionary: string;
    { whether the dictionary has the tables of TdsCatalog (SQL Server) or PostgresCatalog, and this one's table pictures is there }
    HasCatalog: Boolean;
    { MySQL: the columns of the primary key of the tables pictures_, as another connection has made it; '': k }
    KeyColumns: string;
    { PostgreSQL: the names in the dictionary }
    Tables, Columns: TArray<string>;
    { rows of one text for a question with a part in it: "part|first,second"; nothing after the | is no row }
    Answers: TArray<string>;
    { SQL Server: how the requests with a statement came since Forget: b = a text, p = by a procedure (sp_prepexec) }
    Ways: string;
    { PostgreSQL: a table that is not there }
    Missing: string;
    constructor Create(ASessionClass: TServerSessionClass);
    destructor Destroy; override;
    procedure Save(const AChange: string);
    procedure See(const ASql: string);
    { a request has come }
    procedure Trip;
    { what is saved, with a comma between, since Forget }
    function Saved: string;
    { how many statements with this part came since Forget }
    function Count(const APart: string): Integer;
    { the statements that came since Forget }
    function Seen: string;
    procedure Forget;
    { the rows of Answers for this question }
    function Answer(const ASql: string; out ARows: TArray<string>): Boolean;
    property Port: Integer read FPort;
  end;

  TPostgresSession = class(TServerSession)
  private
    FFailed: Boolean;
    { the first parameter of the statement being run }
    FBound: string;
    { what SET and CREATE TEMP have left }
    FLeft: string;
    { the savepoints, and how many changes there were at each }
    FSavepoints: TArray<string>;
    FMarks: TArray<Integer>;
    { the place of the newest savepoint a statement names, or -1 }
    function SavepointIn(const AText: string): Integer;
    { the answer to one statement, without the ready message }
    function Answer(const ASql: string): TBytes;
  protected
    procedure Serve; override;
  end;

  TMySqlSession = class(TServerSession)
  private
    { what SET and CREATE TEMPORARY have left, and the database }
    FLeft: string;
    FDatabase: string;
    { the packet "OK", with the server's state: 2 autocommit, 1 inside a transaction }
    { the statement went well; ACount: the rows it has changed }
    function Accepted(ACount: Byte = 0): TBytes;
    { an error's packet, or the packet "OK" }
    function Run(const ASql: string): TBytes;
  protected
    procedure Serve; override;
  end;

  TSqlServerSession = class(TServerSession)
  private
    FImplicit: Boolean;
    FDoomed: Boolean;
    { @@TRANCOUNT is 2 }
    FNested: Boolean;
    { SET in this session: XACT_ABORT, the isolation level, the language }
    FAborts: Boolean;
    FIsolation: string;
    FLanguage: string;
    { the tables #... made in it }
    FTemporary: TArray<string>;
    { SET NOCOUNT ON }
    FCountsHidden: Boolean;
    { the driver has asked for TDS 7.1, as the old one "SQL Server" does }
    FOlder: Boolean;
    { sends an answer, in the form the driver knows }
    procedure Reply(const ATokens: TBytes);
    { waits like WAITFOR, until the driver says stop (its answer: stopped) or for three seconds }
    function Wait: TBytes;
    { whether the driver says stop }
    function IsStopped: Boolean;
    { sends rows until the driver says stop, or for six seconds }
    procedure Flood(const ASql: string);
    { XACT_ABORT as it is now, of the session or of the server }
    function Aborts: Boolean;
    { as after the login, except for the isolation level; what the driver is told }
    function Renew: TBytes;
    { ends the transaction; what the driver is told of it }
    function Finish(AKind: Byte): TBytes;
    { a request to the transaction manager: this is how the driver begins, commits and rolls back }
    function Manage(const AMessage: TBytes): TBytes;
    function Run(const ASql: string): TBytes;
    { runs a statement that has "select @@rowcount" behind it }
    function RunCounted(const ASql: string; AIsProcedure: Boolean): TBytes;
  protected
    procedure Serve; override;
  end;

implementation

{$REGION 'sockets'}
type
  TSocketAddress = packed record
    Family: Word;
    Port: Word;
    Address: Cardinal;
    Zero: array[0..7] of Byte;
  end;

  TSocketStartup = record
    Data: array[0..511] of Byte;
  end;

const
  Winsock = 'ws2_32.dll';
  InvalidSocket = TSocketHandle(not NativeUInt(0));
  { 127.0.0.1 in network byte order }
  LoopbackAddress = $0100007F;

{$IFDEF MSWINDOWS}
function WSAStartup(AVersion: Word; var AData: TSocketStartup): Integer; stdcall; external Winsock;
function socket(AFamily, AKind, AProtocol: Integer): TSocketHandle; stdcall; external Winsock;
function bind(ASocket: TSocketHandle; var AAddress: TSocketAddress; ALength: Integer): Integer; stdcall; external Winsock;
function listen(ASocket: TSocketHandle; ABacklog: Integer): Integer; stdcall; external Winsock;
function accept(ASocket: TSocketHandle; AAddress: Pointer; ALength: Pointer): TSocketHandle; stdcall; external Winsock;
function getsockname(ASocket: TSocketHandle; var AAddress: TSocketAddress; var ALength: Integer): Integer; stdcall; external Winsock;
function recv(ASocket: TSocketHandle; ABuffer: Pointer; ALength, AFlags: Integer): Integer; stdcall; external Winsock;
function send(ASocket: TSocketHandle; ABuffer: Pointer; ALength, AFlags: Integer): Integer; stdcall; external Winsock;
function closesocket(ASocket: TSocketHandle): Integer; stdcall; external Winsock;
function shutdown(ASocket: TSocketHandle; AHow: Integer): Integer; stdcall; external Winsock;
function ntohs(AValue: Word): Word; stdcall; external Winsock;
function ioctlsocket(ASocket: TSocketHandle; ACommand: Integer; var AValue: Cardinal): Integer; stdcall; external Winsock;
{$ELSE}
{ tests/common, which the build names (-Fi) }
{$I ServerSocket.Linux.inc}
{$ENDIF}
{$ENDREGION}

{$REGION 'TServerSession'}
constructor TServerSession.Create(AServer: TTransactionServer; ASocket: TSocketHandle);
begin
  FServer := AServer;
  FSocket := ASocket;
  inherited Create(False);
end;

function TServerSession.ReadBytes(ACount: Integer): TBytes;
begin
  SetLength(Result, ACount);
  var Position := 0;
  while Position < ACount do
  begin
    var Received := recv(FSocket, @Result[Position], ACount - Position, 0);
    if Received <= 0 then
      Exit(nil);
    Inc(Position, Received);
  end;
end;

procedure TServerSession.SendBytes(const ABytes: TBytes);
begin
  if Length(ABytes) > 0 then
    send(FSocket, @ABytes[0], Length(ABytes), 0);
end;

procedure TServerSession.Execute;
begin
  try
    Serve;
  finally
    { the client sees the end; the number stays taken until the server closes it, so nobody shuts down another's }
    shutdown(FSocket, 2);
  end;
end;

procedure TServerSession.Change(const ASql: string);
begin
  if FInTransaction then
    FPending := FPending + [ASql.Trim]
  else
    FServer.Save(ASql.Trim);
end;

procedure TServerSession.SaveAll;
begin
  for var Text in FPending do
    FServer.Save(Text);
  FPending := nil;
  FInTransaction := False;
end;
{$ENDREGION}

{$REGION 'TTransactionServer'}
constructor TTransactionServer.Create(ASessionClass: TServerSessionClass);
var
  Address: TSocketAddress;
begin
  FSessionClass := ASessionClass;
  FLock := TCriticalSection.Create;
  FListener := socket(2, 1, 6);
  if FListener = InvalidSocket then
    raise Exception.Create('socket failed');

  Address := Default(TSocketAddress);
  Address.Family := 2;
  Address.Address := LoopbackAddress;
  var Size: Integer := SizeOf(Address);
  if (bind(FListener, Address, Size) <> 0) or (listen(FListener, 16) <> 0) or
    (getsockname(FListener, Address, Size) <> 0) then
    raise Exception.Create('The stand-in server could not listen');

  FPort := ntohs(Address.Port);
  inherited Create(False);
end;

destructor TTransactionServer.Destroy;
begin
  Terminate;
  closesocket(FListener);
  { no session is made after the accepting thread has ended }
  WaitFor;
  for var Session in FSessions do
  begin
    shutdown(Session.FSocket, 2);
    Session.WaitFor;
    closesocket(Session.FSocket);
    Session.Free;
  end;
  inherited;
  FLock.Free;
end;

procedure TTransactionServer.Execute;
begin
  while not Terminated do
  begin
    var Client := accept(FListener, nil, nil);
    if Client = InvalidSocket then
      Break;
    FSessions := FSessions + [FSessionClass.Create(Self, Client)];
  end;
end;

procedure TTransactionServer.Save(const AChange: string);
begin
  FLock.Enter;
  try
    FSaved := FSaved + [AChange];
  finally
    FLock.Leave;
  end;
end;

procedure TTransactionServer.Trip;
begin
  AtomicIncrement(Trips);
  var Delay := AtomicExchange(Stall, 0);
  if Delay > 0 then
    Sleep(Delay);
end;

procedure TTransactionServer.See(const ASql: string);
begin
  FLock.Enter;
  try
    FSeen := FSeen + [ASql];
  finally
    FLock.Leave;
  end;
end;

function TTransactionServer.Saved: string;
begin
  FLock.Enter;
  try
    Result := string.Join(', ', FSaved);
  finally
    FLock.Leave;
  end;
end;

function TTransactionServer.Seen: string;
begin
  FLock.Enter;
  try
    Result := string.Join(' | ', FSeen);
  finally
    FLock.Leave;
  end;
end;

function TTransactionServer.Count(const APart: string): Integer;
begin
  Result := 0;
  FLock.Enter;
  try
    for var Text in FSeen do
      if Text.ToUpper.Contains(APart.ToUpper) then
        Inc(Result);
  finally
    FLock.Leave;
  end;
end;

function TTransactionServer.Answer(const ASql: string; out ARows: TArray<string>): Boolean;
begin
  ARows := nil;
  Result := False;
  for var Known in Answers do
  begin
    var Bar := Known.IndexOf('|');
    if not ASql.Contains(Known.Substring(0, Bar)) then
      Continue;
    if Bar < Known.Length - 1 then
      ARows := Known.Substring(Bar + 1).Split([',']);
    Exit(True);
  end;
end;

procedure TTransactionServer.Forget;
begin
  FLock.Enter;
  try
    FSaved := nil;
    FSeen := nil;
    Ways := '';
    Trips := 0;
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

function ChangesData(const ASql: string): Boolean;
begin
  var Text := ASql.ToLower;
  Result := Text.StartsWith('insert') or Text.StartsWith('update') or Text.StartsWith('create') or
    Text.StartsWith('delete');
end;

{ how many rows a statement of the tests changes: "update touching 3"; one when it does not say so }
function RowsTouched(const ASql: string): Integer;
const
  Word = 'touching ';
begin
  var Place := ASql.IndexOf(Word);
  Result := if Place >= 0 then StrToInt(ASql.Substring(Place + Word.Length, 1)) else Ord(ChangesData(ASql));
end;

{$REGION 'TPostgresSession'}
function BigEndian32(AValue: Cardinal): TBytes;
begin
  Result := [Byte(AValue shr 24), Byte(AValue shr 16), Byte(AValue shr 8), Byte(AValue)];
end;

{ one PostgreSQL message: type, length (itself included), body }
function PostgresMessage(AKind: AnsiChar; const ABody: TBytes): TBytes;
begin
  Result := [Byte(AKind)] + BigEndian32(Length(ABody) + 4) + ABody;
end;

function PostgresText(AKind: AnsiChar; const AText: string): TBytes;
begin
  Result := PostgresMessage(AKind, TEncoding.UTF8.GetBytes(AText) + [0]);
end;

function PostgresError(const ASqlState, AMessage: string): TBytes;
begin
  Result := PostgresText('E', 'SERROR'#0'VERROR'#0'C' + ASqlState + #0'M' + AMessage + #0);
end;

function TPostgresSession.SavepointIn(const AText: string): Integer;
begin
  Result := High(FSavepoints);
  while (Result >= 0) and not AText.EndsWith(' ' + FSavepoints[Result]) do
    Dec(Result);
end;

{ a table's row of one binary column, larger than what a query keeps by itself }
function PostgresPhoto: TBytes;
const
  PhotoSize = 6 * 1024 * 1024;
begin
  var Column: TBytes := TEncoding.UTF8.GetBytes('photo'#0) + BigEndian32(0) + [0, 0] + BigEndian32(17) + [$FF, $FF] +
    BigEndian32($FFFFFFFF) + [0, 0];
  var Digits: TBytes;
  SetLength(Digits, PhotoSize * 2 + 2);
  FillChar(Digits[0], Length(Digits), Ord('5'));
  Digits[0] := Ord('\');
  Digits[1] := Ord('x');
  Result := PostgresMessage('T', [0, 1] + Column) +
    PostgresMessage('D', [0, 1] + BigEndian32(Length(Digits)) + Digits) + PostgresText('C', 'SELECT 1');
end;

{ rows of one text column }
function PostgresNames(const ANames: TArray<string>): TBytes;
begin
  var Column: TBytes := TEncoding.UTF8.GetBytes('name'#0) + BigEndian32(0) + [0, 0] + BigEndian32(25) + [$FF, $FF] +
    BigEndian32($FFFFFFFF) + [0, 0];
  Result := PostgresMessage('T', [0, 1] + Column);
  for var Name in ANames do
  begin
    var Text := TEncoding.UTF8.GetBytes(Name);
    Result := Result + PostgresMessage('D', [0, 1] + BigEndian32(Length(Text)) + Text);
  end;
  Result := Result + PostgresText('C', 'SELECT ' + IntToStr(Length(ANames)));
end;

const
  NullText = #1;

{ rows of as many text columns as ATypes has; one of the type 17 is of bytes }
function PostgresRows(const ATypes: TArray<Byte>; const ARows: TArray<TArray<string>>; const AFirst: string = 'c0'): TBytes;
begin
  Result := [0, Length(ATypes)];
  for var I := 0 to High(ATypes) do
    Result := Result + TEncoding.UTF8.GetBytes((if I = 0 then AFirst else if I = 1 then '_rowid_' else 'c' + IntToStr(I)) + #0) + BigEndian32(0) + [0, 0] +
      BigEndian32(ATypes[I]) + [$FF, $FF] + BigEndian32($FFFFFFFF) + [0, 0];
  Result := PostgresMessage('T', Result);
  for var Row in ARows do
  begin
    var Body: TBytes := [0, Length(Row)];
    for var Value in Row do
      if Value = NullText then
        Body := Body + BigEndian32($FFFFFFFF)
      else
        Body := Body + BigEndian32(Length(TEncoding.UTF8.GetBytes(Value))) + TEncoding.UTF8.GetBytes(Value);
    Result := Result + PostgresMessage('D', Body);
  end;
  Result := Result + PostgresText('C', 'SELECT ' + IntToStr(Length(ARows)));
end;

{ The table pictures: its row (0,1), the row (0,3) whose photo is null, and one of a partition, which has no place in the table
  itself. nil: a question of something else. }
function PostgresPictures(const ASql: string): TBytes;
begin
  Result := nil;
  if not ASql.Contains('pictures') then
    Exit;
  if ASql.StartsWith('select photo') then
    Exit(PostgresRows([17, 27], [['\x010203', '(0,1)'], ['\x0405', NullText]], if ASql.StartsWith('select photo z') then 'z' else 'c0'));
  var Rows: TArray<TArray<string>> := nil;
  { three bytes, or a part of them: SELECT substring("photo" FROM 1 FOR 100), .., the length only when there is one. Of the row
    (0,4) the part is empty. Before version 14 the start and the length together must not be more than an integer holds, and
    version 12 asks for as much memory as a compressed value would need up to there: no more than 1 GB. The column words is a text }
  var Types: TArray<Byte> := nil;
  var Values: TArray<string> := nil;
  if ASql.Contains('substring(') then
  begin
    var Words := ASql.Substring(0, ASql.IndexOf(')')).Split([' ']);
    var Count := if Length(Words) > 4 then Words[5].ToInteger else 3;
    if (Length(Words) > 4) and (Int64(Words[3].ToInteger) + Count > MaxInt) then
      Exit(PostgresError('22011', 'negative substring length not allowed'));
    if (Length(Words) > 4) and (Int64(Words[3].ToInteger) + Count > 1073741800) then
      Exit(PostgresError('XX000', 'invalid memory alloc request size 1073741824'));
    var First := Min(Words[3].ToInteger, 4) - 1;
    Types := [17];
    Values := [if ASql.Contains('''(0,4)''') then '\x' else '\x' + '010203'.Substring(First * 2, Min(Count, 3) * 2)];
    if ASql.Contains('"words"') then
    begin
      Types := [25];
      Values := ['abc'.Substring(First, Min(Count, 3))];
    end;
  end;
  if ASql.Contains('octet_length') then
  begin
    Types := Types + [23];
    Values := Values + ['3'];
  end;
  if ASql.Contains('ONLY') and (ASql.Contains('''(0,1)''') or ASql.Contains('''(0,4)''')) then
    Rows := [Values]
  else
  if ASql.Contains('''(0,3)''') then
  begin
    for var I := 0 to High(Values) do
      Values[I] := NullText;
    Rows := [Values];
  end;
  Result := PostgresRows(Types, Rows);
end;

{ What the dictionary tells of a table, by its name (the parameter). First the relation: kind, persistence, options, the text of a
  view, whether it hangs on another. Then the columns: name, type, not null, default or expression, the kind of the expression and
  of the identity, start, step, least, greatest and cycle of the identity, collation, whether the default is a serial's. }
function PostgresCatalog(const ASql, ATable: string): TBytes;
const
  N = NullText;
begin
  var Rows: TArray<TArray<string>> := nil;
  if ASql.Contains('pg_get_partkeydef') then
    Rows := [['RANGE (made)']]
  else
  if ASql.Contains('pg_get_constraintdef') then
  begin
    if ATable = 'goods "x"' then
      Rows := [['"goods ""x""_pkey"', 'PRIMARY KEY ("n""o")']];
  end
  else
  if ASql.Contains('pg_get_viewdef') then
    case ATable of
      'goods "x"': Rows := [['r', 'p', N, N, 'f']];
      'parted': Rows := [['p', 'p', N, N, 'f']];
      'part1': Rows := [['r', 'p', N, N, 't']];
      'far': Rows := [['f', 'p', N, N, 'f']];
      'fast': Rows := [['r', 'u', 'fillfactor=70', N, 'f']];
      'seen': Rows := [['v', 'p', 'security_barrier=true', ' SELECT 1 AS a;', 'f']];
      'kept': Rows := [['m', 'p', N, ' SELECT 2 AS a;', 'f']];
    end
  else
  if ASql.Contains('format_type') then
  begin
    if ATable = 'goods "x"' then
      Rows := [
        ['n"o', 'bigint', 't', N, '', 'a', '100', '5', '1', '9223372036854775807', 'NO', N, 'f'],
        ['price', 'numeric(12,3)', 't', '0.5', '', '', N, N, N, N, N, N, 'f'],
        ['tags', 'text[]', 'f', '''{}''::text[]', '', '', N, N, N, N, N, N, 'f'],
        ['kind', '"my kind"', 'f', N, '', '', N, N, N, N, N, N, 'f'],
        ['twice', 'numeric', 'f', '(price * (2)::numeric)', 's', '', N, N, N, N, N, N, 'f'],
        ['later', 'numeric', 'f', '(price * (3)::numeric)', 'v', '', N, N, N, N, N, N, 'f'],
        ['old', 'integer', 't', 'nextval(''x_old_seq''::regclass)', '', '', N, N, N, N, N, N, 't'],
        ['word', 'character varying(20)', 'f', N, '', '', N, N, N, N, N, 'pg_catalog."C"', 'f'],
        ['turn', 'smallint', 't', N, '', 'd', '1', '1', '1', '9', 'YES', N, 'f']]
    else
      Rows := [['made', 'date', 't', N, '', '', N, N, N, N, N, N, 'f']];
  end
  else
  { the questions of before }
  if ASql.Contains('is_identity, generation_expression') then
    Rows := [['n"o', 'bigint', N, 'NO', N, 'YES', N], ['price', 'numeric', N, 'NO', '0.5', 'NO', N], ['tags', 'ARRAY', N, 'YES', N, 'NO', N]]
  else
    Exit(PostgresRows([25], nil));
  var Types: TArray<Byte>;
  SetLength(Types, if Rows = nil then 1 else Length(Rows[0]));
  for var I := 0 to High(Types) do
    Types[I] := 25;
  Result := PostgresRows(Types, Rows);
end;

{ a question to the dictionary }
function AsksDictionary(const ASql: string): Boolean;
begin
  Result := False;
  for var Part in ['INFORMATION_SCHEMA.', 'PG_CLASS', 'PG_CONSTRAINT', 'PG_NAMESPACE', 'PG_DATABASE', 'PG_SETTINGS', '@@CHARACTER',
    '@@COLLATION', '@@MAX_', 'SYS.', 'SP_TABLES', 'SP_COLUMNS', 'SP_PKEYS', 'SP_STATISTICS', 'SP_FKEYS', 'DB_NAME()'] do
    Result := Result or ASql.ToUpper.Contains(Part);
end;

const
  DictionaryError = 'the dictionary cannot be read';

function TPostgresSession.Answer(const ASql: string): TBytes;
begin
  FServer.See(ASql);
  var Text := ASql.ToUpper;
  if (FServer.Dictionary <> '') and AsksDictionary(ASql) then
  begin
    FFailed := FInTransaction;
    Result := PostgresError('42501', DictionaryError);
    if FServer.Dictionary = 'cut' then
    begin
      { without its last message, "SELECT 1" }
      var Row := PostgresNames(['first']);
      SetLength(Row, Length(Row) - 14);
      Result := Row + Result;
    end;
    Exit;
  end;
  var Answered: TArray<string>;
  if FServer.Answer(ASql, Answered) then
    Exit(PostgresNames(Answered));
  if FServer.HasCatalog then
  begin
    if Text.Contains('PG_CLASS') or Text.Contains('INFORMATION_SCHEMA') then
      Exit(PostgresCatalog(ASql, FBound));
    Result := PostgresPictures(ASql);
    if Result <> nil then
      Exit;
  end;
  var Tag := 'SET';
  if Text.StartsWith('ROLLBACK TO') then
  begin
    if not FInTransaction then
      Exit(PostgresError('25P01', 'ROLLBACK TO SAVEPOINT can only be used in transaction blocks'));
    var Place := SavepointIn(Text);
    if Place < 0 then
      Exit(PostgresError('3B001', 'savepoint does not exist'));
    FFailed := False;
    SetLength(FPending, FMarks[Place]);
    SetLength(FSavepoints, Place + 1);
    SetLength(FMarks, Place + 1);
    Tag := 'ROLLBACK';
  end
  else
  if (Text = 'ROLLBACK') or ((Text = 'COMMIT') and FFailed) then
  begin
    { a COMMIT of a failed transaction is a rollback, and no error }
    FPending := nil;
    FInTransaction := False;
    FFailed := False;
    Tag := 'ROLLBACK';
  end
  else
  if FFailed then
    Exit(PostgresError('25P02', 'current transaction is aborted, commands ignored until end of transaction block'))
  else
  if Text = 'COMMIT' then
  begin
    SaveAll;
    Tag := 'COMMIT';
  end
  else
  if Text.StartsWith('BEGIN') or (Text = 'START TRANSACTION') then
  begin
    FInTransaction := True;
    FSavepoints := nil;
    FMarks := nil;
    Tag := 'BEGIN';
  end
  else
  if Text.StartsWith('SAVEPOINT') then
  begin
    if not FInTransaction then
      Exit(PostgresError('25P01', 'SAVEPOINT can only be used in transaction blocks'));
    FSavepoints := FSavepoints + [Text.Substring(10)];
    FMarks := FMarks + [Length(FPending)];
    Tag := 'SAVEPOINT';
  end
  else
  if Text.StartsWith('RELEASE') then
  begin
    var Place := SavepointIn(Text);
    if Place < 0 then
    begin
      FFailed := FInTransaction;
      Exit(PostgresError('3B001', 'savepoint does not exist'));
    end;
    SetLength(FSavepoints, Place);
    SetLength(FMarks, Place);
    Tag := 'RELEASE';
  end
  else
  if Text.Contains('LOWER(CAST(C.RELNAME') and (FServer.Tables <> nil) then
  begin
    { under COLLATE "C" lower() knows A to Z only }
    var Alike: TArray<string> := nil;
    for var Known in FServer.Tables do
      if LowerCase(Known) = FBound then
        Alike := Alike + [Known];
    Exit(PostgresNames(Alike));
  end
  else
  if Text.StartsWith('SELECT COUNT(*)') and (Text.Contains('PG_TABLE_IS_VISIBLE') or Text.Contains('N.NSPNAME = ')) and
    (FServer.Tables <> nil) then
  begin
    var Count := 0;
    for var Known in FServer.Tables do
    begin
      { shop.goods: in the schema shop }
      var Point := Known.IndexOf('.');
      if ASql.Contains('c.relname = ''' + Known.Substring(Point + 1) + '''') and
        (if Point < 0 then not Text.Contains('N.NSPNAME = ') else ASql.Contains('n.nspname = ''' + Known.Substring(0, Point) + '''')) then
        Inc(Count);
    end;
    Exit(PostgresNames([IntToStr(Count)]));
  end
  else
  if Text.StartsWith('SELECT * FROM "') and Text.EndsWith('WHERE 1 = 0') then
    Exit(PostgresRows([25], nil, 'name'))
  else
  if Text.Contains('AS TYPE') and Text.Contains('FROM PG_CLASS C') and (FServer.Tables <> nil) then
    Exit(PostgresNames(FServer.Tables))
  else
  if Text.Contains('FROM PG_ATTRIBUTE') and (FServer.Columns <> nil) then
    Exit(PostgresNames(FServer.Columns))
  else
  if Text = 'DISCARD ALL' then
  begin
    if FInTransaction then
      Exit(PostgresError('25001', 'DISCARD ALL cannot run inside a transaction block'));
    FLeft := '';
    Tag := 'DISCARD ALL';
  end
  else
  if Text.StartsWith('SET ') or Text.StartsWith('CREATE TEMP') then
    FLeft := FLeft + ASql + '; '
  else
  if Text = 'PRINT SESSION' then
    FServer.See('(session: ' + FLeft + ')')
  else
  if (FServer.Missing <> '') and Text.Contains('"' + FServer.Missing.ToUpper + '"') then
  begin
    FFailed := FInTransaction;
    Exit(PostgresError('42P01', 'relation "' + FServer.Missing + '" does not exist'));
  end
  else
  if Text.Contains('CTID') then
  begin
    FFailed := FInTransaction;
    Exit(PostgresError('42703', 'column "ctid" does not exist'));
  end
  else
  if Text.StartsWith('SELECT PHOTO') then
    Exit(PostgresPhoto)
  else
  if Text.Contains('BROKEN') then
  begin
    FFailed := FInTransaction;
    Exit(PostgresError('22P02', 'invalid input syntax for type integer: "broken"'));
  end
  else
  if Text.Contains('TOUCHING ') and (Text.StartsWith('SELECT ') or Text.StartsWith('WITH ') or Text.StartsWith('SHOW ') or
    Text.StartsWith('CREATE TABLE ')) then
  begin
    { as the server does: the tag of a table made of a query is that of the query; that one gives no rows }
    Tag := 'SELECT ' + IntToStr(RowsTouched(ASql));
    if Text.StartsWith('SHOW ') then
      Tag := 'SHOW'
    else
    if Text.StartsWith('WITH ') and Text.Contains(') INSERT ') then
      Tag := 'INSERT 0 ' + IntToStr(RowsTouched(ASql));
    if not Text.StartsWith('CREATE ') and not Text.Contains(' INTO MADE') then
    begin
      Result := PostgresNames(['first']);
      SetLength(Result, Length(Result) - 14);
      Exit(Result + PostgresText('C', Tag));
    end;
  end
  else
  if ChangesData(ASql) then
  begin
    Change(ASql);
    Tag := 'UPDATE ' + IntToStr(RowsTouched(ASql));
    if ASql.Contains('touching ') and Text.Contains('RETURNING') then
    begin
      { rows, and the count in the last message in place of "SELECT 1" }
      Result := PostgresNames(['first']);
      SetLength(Result, Length(Result) - 14);
      Exit(Result + PostgresText('C', Tag));
    end;
  end;
  Result := PostgresText('C', Tag);
end;

procedure TPostgresSession.Serve;
begin
  { the startup: a request for encryption (80877103, 80877104: the first two bytes are 04 D2) is answered "no" }
  while True do
  begin
    var Head := ReadBytes(4);
    if Head = nil then
      Exit;
    var Body := ReadBytes(((Integer(Head[2]) shl 8) or Head[3]) - 4);
    if Body = nil then
      Exit;
    if (Length(Body) = 4) and (Body[0] = $04) and (Body[1] = $D2) then
      SendBytes([Ord('N')])
    else
      Break;
  end;

  SendBytes(
    PostgresMessage('R', BigEndian32(0)) +
    PostgresText('S', 'server_version'#0'18.0') +
    PostgresText('S', 'client_encoding'#0'UTF8') +
    PostgresMessage('K', BigEndian32(1) + BigEndian32(2)) +
    PostgresMessage('Z', [Ord('I')]));

  var Statement := '';
  { what came since the last Sync: P parsed, D described, E run }
  var Steps := '';
  while True do
  begin
    var Header := ReadBytes(5);
    if Header = nil then
      Exit;
    var Size := ((Integer(Header[2]) shl 16) or (Integer(Header[3]) shl 8) or Header[4]) - 4;
    var Body := ReadBytes(Size);
    if (Size > 0) and (Body = nil) then
      Exit;

    if Header[0] in [Ord('Q'), Ord('S')] then
      FServer.Trip;
    var Reply: TBytes := nil;
    case AnsiChar(Header[0]) of
      'X':
        Exit;
      'Q':
        begin
          var Command := TEncoding.UTF8.GetString(Body, 0, Size - 1);
          if Command.Contains('die') then
            Exit;
          { the statements of one text run up to the first that fails }
          for var Part in Command.Split([';']) do
          begin
            if Part.Trim = '' then
              Continue;
            var PartReply := Answer(Part.Trim);
            Reply := Reply + PartReply;
            if PartReply[0] = Ord('E') then
              Break;
          end;
          SendBytes(Reply + PostgresMessage('Z', [Ord(if FFailed then 'E' else if FInTransaction then 'T' else 'I')]));
        end;
      { a statement with parameters: parsed, bound, described and run at once, answered at the Sync }
      'P':
        begin
          var Finish := 1;
          while Body[Finish] <> 0 do
            Inc(Finish);
          Statement := TEncoding.UTF8.GetString(Body, 1, Finish - 1);
          Steps := 'P';
        end;
      { the names of the portal and the statement, the formats, and the values with their lengths }
      'B':
        begin
          FBound := '';
          var Place := 0;
          for var I := 1 to 2 do
          begin
            while Body[Place] <> 0 do
              Inc(Place);
            Inc(Place);
          end;
          Inc(Place, 2 + 2 * ((Integer(Body[Place]) shl 8) or Body[Place + 1]));
          var Bound := (Integer(Body[Place]) shl 8) or Body[Place + 1];
          Inc(Place, 2);
          if (Bound > 0) and (Body[Place] <> $FF) then
            FBound := TEncoding.UTF8.GetString(Body, Place + 4, (Integer(Body[Place + 2]) shl 8) or Body[Place + 3]);
        end;
      'D', 'E':
        Steps := Steps + string(AnsiChar(Header[0]));
      'S':
        begin
          if Statement.Contains('die') then
            Exit;
          if Steps.Contains('E') then
            Reply := Answer(Statement)
          else
          { only asked about: every parameter is a whole number }
          if Steps.Contains('P') then
          begin
            FServer.See('(asked)');
            if FFailed then
              Reply := PostgresError('25P02', 'current transaction is aborted, commands ignored until end of transaction block')
            else
            if Statement.Contains('untyped') then
            begin
              FFailed := FInTransaction;
              Reply := PostgresError('42P08', 'could not determine data type of parameter $1');
            end
            else
              Reply := PostgresMessage('1', nil);
          end
          else
          begin
            Reply := [0, Statement.CountChar('$')];
            for var I := 1 to Statement.CountChar('$') do
              Reply := Reply + BigEndian32(23);
            Reply := PostgresMessage('t', Reply) + PostgresMessage('n', nil);
          end;
          Steps := '';
          if Reply[0] in [Ord('C'), Ord('T')] then
            Reply := PostgresMessage('1', nil) + PostgresMessage('2', nil) + PostgresMessage('n', nil) + Reply;
          SendBytes(Reply + PostgresMessage('Z', [Ord(if FFailed then 'E' else if FInTransaction then 'T' else 'I')]));
        end;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TMySqlSession'}
{ one MySQL packet: 3-byte length, sequence number, body }
function MySqlPacket(ASequence: Byte; const ABody: TBytes): TBytes;
begin
  Result := [Byte(Length(ABody)), Byte(Length(ABody) shr 8), Byte(Length(ABody) shr 16), ASequence] + ABody;
end;

function MySqlText(const AText: string): TBytes;
begin
  var Bytes := TEncoding.UTF8.GetBytes(AText);
  Result := [Byte(Length(Bytes))] + Bytes;
end;

function MySqlBytes(const ABytes: TBytes): TBytes;
begin
  Result := [Byte(Length(ABytes))] + ABytes;
end;

function MySqlNumber(ANumber: Byte): TBytes;
begin
  Result := [ANumber, 0, 0, 0, 0, 0, 0, 0];
end;

{ the character set 63 is that of bytes, 45 is utf8mb4 }
function MySqlColumn(const AName: string; AType: Byte; ACharacters: Byte = 63): TBytes;
begin
  Result := MySqlText('def') + MySqlText('') + MySqlText('') + MySqlText('') + MySqlText(AName) + MySqlText('') +
    [$0C, ACharacters, 0, 32, 0, 0, 0, AType, 0, 0, 0, 0, 0];
end;

function MySqlError(ACode: Integer; const ASqlState, AMessage: string): TBytes;
begin
  Result := MySqlPacket(1, [$FF, Byte(ACode), Byte(ACode shr 8), Ord('#')] + TEncoding.UTF8.GetBytes(ASqlState + AMessage));
end;

{ the error in place of a row }
function MySqlSpilling(ASequence: Byte): TBytes;
begin
  Result := MySqlError(1114, 'HY000', 'The temporary table is full');
  Result[3] := ASequence;
end;

type
  { the answer to a prepared statement }
  TMySqlAnswer = record
    Columns: TArray<TBytes>;
    Rows: TArray<TBytes>;
    { ACount columns, as the answer to the preparation and to the execution have them }
    function Head(ASequence: Integer): TBytes;
    function Whole: TBytes;
  end;

function TMySqlAnswer.Head(ASequence: Integer): TBytes;
begin
  Result := nil;
  for var I := 0 to High(Columns) do
    Result := Result + MySqlPacket(ASequence + I, Columns[I]);
  Result := Result + MySqlPacket(ASequence + Length(Columns), [$FE, 0, 0, 2, 0]);
end;

function TMySqlAnswer.Whole: TBytes;
begin
  Result := MySqlPacket(1, [Length(Columns)]) + Head(2);
  var Sequence := 3 + Length(Columns);
  for var Row in Rows do
  begin
    Result := Result + MySqlPacket(Sequence, [0, 0] + Row);
    Inc(Sequence);
  end;
  Result := Result + MySqlPacket(Sequence, [$FE, 0, 0, 2, 0]);
end;

{ the rows of Answers }
function MySqlListed(AServer: TTransactionServer; const ASql: string; out AAnswer: TMySqlAnswer): Boolean;
begin
  AAnswer := Default(TMySqlAnswer);
  var Names: TArray<string>;
  Result := AServer.Answer(ASql, Names);
  AAnswer.Columns := [MySqlColumn('name', 253, 45)];
  for var Name in Names do
    AAnswer.Rows := AAnswer.Rows + [MySqlText(Name)];
end;

{ The tables pictures_<type of the key k> with the BLOB photo. The keys of the text and of the bytes are A, A#0B and one with
  a backslash and quotes; binary(4) has 5C 22 5C 00; of the numbers it is 5 and 6. A part of a BLOB comes as a varbinary when
  no more than 65,535 bytes are asked for, as the real servers do; that of a table with a mediumint is empty.
  False: a question of something else. }
function MySqlPictures(const ASql, AKeyColumns: string; out AAnswer: TMySqlAnswer): Boolean;
const
  Letters = 45;
begin
  AAnswer := Default(TMySqlAnswer);
  Result := ASql.Contains('pictures_');
  if not Result then
    Exit;

  var Kind := ASql.Substring(ASql.IndexOf('pictures_') + 9).Split([' ', '`', ''''])[0];
  if ASql.Contains('information_schema') then
  begin
    AAnswer.Columns := [MySqlColumn('column_name', 253, Letters)];
    var KeyNames := (if AKeyColumns = '' then 'k' else AKeyColumns).Split([',']);
    if ASql.Contains('UNION') then
    begin
      AAnswer.Columns := AAnswer.Columns + [MySqlColumn('data_type', 253, Letters), MySqlColumn('column', 253, Letters)];
      AAnswer.Rows := [MySqlText('k') + MySqlText(Kind) + MySqlText('column'), MySqlText('part') + MySqlText('varchar') + MySqlText('column'),
        MySqlText('photo') + MySqlText('longblob') + MySqlText('column')];
      for var Name in KeyNames do
        AAnswer.Rows := AAnswer.Rows + [MySqlText(Name) + MySqlText('') + MySqlText('key')];
      Exit;
    end;
    var Row := MySqlText('k');
    if ASql.Contains('data_type') then
    begin
      AAnswer.Columns := AAnswer.Columns + [MySqlColumn('data_type', 253, Letters)];
      Row := Row + MySqlText(Kind);
    end;
    AAnswer.Rows := [Row];
    Exit;
  end;

  var IsNumber := Kind.EndsWith('int');
  var Keys: TArray<TBytes> := [[$41], [$41, 0, $42], [$61, $5C, $62, $27, $63]];
  if Kind = 'binary' then
    Keys := [[$5C, $22, $5C, 0]];
  if IsNumber then
    Keys := [[5], [6]];

  { the condition: a text in quotes, with escapes; bytes in hexadecimal digits; or a number }
  var IsRead := ASql.Contains(' WHERE ');
  var Wanted: TBytes := nil;
  if IsRead then
  begin
    var Text := ASql.Substring(ASql.LastIndexOf(' = ') + 3);
    if Text.StartsWith('''') then
      Wanted := TEncoding.UTF8.GetBytes(Text.Substring(1, Text.Length - 2).Replace('\\', '\').Replace('''''', ''''))
    else
    if Text.StartsWith('_utf8mb4 0x') then
      for var I := 0 to (Text.Length - 11) div 2 - 1 do
        Wanted := Wanted + [Byte(StrToInt('$' + Text.Substring(11 + I * 2, 2)))]
    else
      Wanted := TEncoding.UTF8.GetBytes(Text);
    { a text compared with a number is the number it begins with }
    if IsNumber then
    begin
      if Wanted <> nil then
        SetLength(Wanted, 1);
      Wanted[0] := Byte(Wanted[0] - Ord('0'));
    end;
  end;

  { SELECT SUBSTRING(`photo`, 1, 100), .. }
  var Start: Int64 := 1;
  var Count := MaxInt;
  var AsksPart := ASql.Contains('SUBSTRING(');
  { a longtext }
  var IsText := ASql.Contains('`words`');
  if AsksPart then
  begin
    var Numbers := ASql.Substring(0, ASql.IndexOf(')')).Split([', ']);
    Start := Numbers[1].ToInt64;
    Count := Numbers[2].ToInteger;
  end;
  var AsksSize := ASql.Contains('LENGTH(');
  AAnswer.Columns := [];
  if AsksPart or not AsksSize then
    AAnswer.Columns := [MySqlColumn(if ASql.Contains('photo z') then 'z' else 'photo', if Count > 65535 then 252 else 253, if IsText then Letters else 63)];
  if AsksSize then
    AAnswer.Columns := AAnswer.Columns + [MySqlColumn('size', 8)];
  var AsksCharset := ASql.Contains('CHARSET(');
  if AsksCharset then
    AAnswer.Columns := AAnswer.Columns + [MySqlColumn('charset', 253, Letters)];
  var HasKey := not IsRead and ASql.Contains('`k`');
  if HasKey then
    AAnswer.Columns := AAnswer.Columns +
      [MySqlColumn('_rowid_', if IsNumber then 8 else if Kind = 'binary' then 254 else 253, if Kind.Contains('char') then Letters else 63)];

  for var I := 0 to High(Keys) do
  begin
    if IsRead and (TEncoding.ANSI.GetString(Keys[I]) <> TEncoding.ANSI.GetString(Wanted)) then
      Continue;
    var Photo: TBytes;
    SetLength(Photo, 3 + I);
    for var J := 0 to High(Photo) do
      Photo[J] := I + 1 + J;
    if IsText then
      Photo := TEncoding.UTF8.GetBytes('abc');
    var Row: TBytes := nil;
    if AsksPart or not AsksSize then
      Row := MySqlBytes(if AsksPart and (Kind = 'mediumint') or (Start > Length(Photo)) then nil else Copy(Photo, Start - 1, Count));
    if AsksSize then
      Row := Row + MySqlNumber(Length(Photo));
    if AsksCharset then
      Row := Row + MySqlText(if IsText then 'utf8mb4' else 'binary');
    if HasKey then
      Row := Row + (if IsNumber then MySqlNumber(Keys[I][0]) else MySqlBytes(Keys[I]));
    AAnswer.Rows := AAnswer.Rows + [Row];
  end;
end;

function TMySqlSession.Accepted(ACount: Byte): TBytes;
begin
  Result := MySqlPacket(1, [0, ACount, 0, if FInTransaction then 3 else 2, 0, 0, 0]);
end;

{ What a procedure answers that selects first: one row, marked as not the last answer, and then that of the CALL itself with the
  count of its last statement ("call shows, touching 4"), or the error of the statement behind the select ("call spoils"). }
function MySqlProcedure(const ASql: string): TBytes;
begin
  Result := MySqlPacket(1, [1]) + MySqlPacket(2, MySqlColumn('answer', 8)) + MySqlPacket(3, [$FE, 0, 0, $0A, 0]) +
    MySqlPacket(4, [0, 0] + MySqlNumber(1)) + MySqlPacket(5, [$FE, 0, 0, $0A, 0]);
  var Last := if ASql.StartsWith('call spoils') then MySqlSpilling(6) else MySqlPacket(6, [0, RowsTouched(ASql), 0, 2, 0, 0, 0]);
  Result := Result + Last;
end;

{ one row of two text columns, without the end }
function MySqlNames: TBytes;
begin
  Result := MySqlPacket(1, [2]) + MySqlPacket(2, MySqlColumn('name', 253)) + MySqlPacket(3, MySqlColumn('type', 253)) +
    MySqlPacket(4, [$FE, 0, 0, 2, 0]) + MySqlPacket(5, MySqlText('first') + MySqlText('table'));
end;

function TMySqlSession.Run(const ASql: string): TBytes;
begin
  FServer.See(ASql);
  if (FServer.Dictionary <> '') and AsksDictionary(ASql) then
  begin
    Result := MySqlError(1142, '42000', DictionaryError);
    if FServer.Dictionary = 'cut' then
    begin
      Result[3] := 6;
      Result := MySqlNames + Result;
    end;
    if FServer.Dictionary = 'lost' then
    begin
      FLost := True;
      Result := MySqlNames;
    end;
    Exit;
  end;
  { rows, and then the connection is closed, or an error comes in place of a row }
  if ASql.StartsWith('select lost ') or ASql.StartsWith('select spilling ') then
  begin
    FLost := ASql.StartsWith('select lost ');
    var Count := ASql.Trim.Split([' '])[2].ToInteger;
    Result := MySqlPacket(1, [1]) + MySqlPacket(2, MySqlColumn('answer', 253)) + MySqlPacket(3, [$FE, 0, 0, 2, 0]);
    for var I := 1 to Count do
      Result := Result + MySqlPacket(3 + I, MySqlText('1'));
    if not FLost then
      Result := Result + MySqlSpilling(4 + Count);
    Exit;
  end;
  var Text := ASql.ToUpper;
  if Text = 'START TRANSACTION' then
  begin
    SaveAll;
    FInTransaction := True;
  end
  else
  if Text = 'COMMIT' then
    SaveAll
  else
  if Text = 'ROLLBACK' then
  begin
    FPending := nil;
    FInTransaction := False;
  end
  else
  begin
    { a statement about tables commits before it runs, and if it then fails too }
    if Text.StartsWith('CREATE') then
      SaveAll;
    if Text.Contains('DEADLOCK') then
    begin
      FPending := nil;
      FInTransaction := False;
      Exit(MySqlError(1213, '40001', 'Deadlock found when trying to get lock; try restarting transaction'));
    end;
    if Text.Contains('LOCKWAIT') then
    begin
      if FServer.RollbackOnTimeout then
      begin
        FPending := nil;
        FInTransaction := False;
      end;
      Exit(MySqlError(1205, 'HY000', 'Lock wait timeout exceeded; try restarting transaction'));
    end;
    if Text.Contains('BROKEN') then
      Exit(MySqlError(1366, 'HY000', 'Incorrect integer value: ''broken'''));
    if Text.StartsWith('SET ') or Text.StartsWith('CREATE TEMP') then
      FLeft := FLeft + ASql + '; '
    else
    if Text.StartsWith('USE ') then
      FDatabase := ASql.Substring(4)
    else
    if Text = 'PRINT SESSION' then
      FServer.See('(session: ' + FLeft + 'in ' + FDatabase + ')');
    if ChangesData(ASql) then
      Change(ASql);
    Exit(Accepted(RowsTouched(ASql)));
  end;
  Result := Accepted;
end;

procedure TMySqlSession.Serve;
const
  CapabilitiesLow = $A209;
  CapabilitiesHigh = $000B;
begin
  { the greeting (HandshakeV10) }
  SendBytes(MySqlPacket(0,
    [10] + TEncoding.ASCII.GetBytes('8.4.0-standin'#0) + [1, 0, 0, 0] + [1, 2, 3, 4, 5, 6, 7, 8, 0] +
    [CapabilitiesLow and $FF, CapabilitiesLow shr 8] + [45, 2, 0] +
    [CapabilitiesHigh and $FF, CapabilitiesHigh shr 8] + [21, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] +
    [9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 0] + TEncoding.ASCII.GetBytes('mysql_native_password'#0)));

  var LoggedIn := False;
  var Statement := '';
  while True do
  begin
    var Header := ReadBytes(4);
    if Header = nil then
      Exit;
    var Size := Integer(Header[0]) or (Integer(Header[1]) shl 8) or (Integer(Header[2]) shl 16);
    var Body := ReadBytes(Size);
    if Body = nil then
      Exit;

    if not LoggedIn then
    begin
      LoggedIn := True;
      FDatabase := 'standin';
      SendBytes(MySqlPacket(Header[3] + 1, [0, 0, 0, 2, 0, 0, 0]));
      Continue;
    end;

    if not (Body[0] in [$01, $19]) then
      FServer.Trip;
    case Body[0] of
      { COM_INIT_DB }
      $02:
        begin
          FDatabase := TEncoding.UTF8.GetString(Body, 1, Size - 1);
          SendBytes(Accepted);
        end;
      { COM_RESET_CONNECTION: the database stays }
      $1F:
        begin
          FServer.See('(reset)');
          FLeft := '';
          FPending := nil;
          FInTransaction := False;
          SendBytes(Accepted);
        end;
      { COM_QUIT }
      $01:
        Exit;
      { COM_STMT_CLOSE: no answer }
      $19:
        Continue;
      { COM_QUERY }
      $03:
        begin
          var Command := TEncoding.UTF8.GetString(Body, 1, Size - 1);
          if Command.Contains('die') then
            Exit;
          SendBytes(Run(Command));
          if FLost then
            Exit;
        end;
      { COM_STMT_PREPARE }
      $16:
        begin
          Statement := TEncoding.UTF8.GetString(Body, 1, Size - 1);
          if Statement.Contains('die') then
            Exit;
          { the driver asks for the version this way when it connects and goes on without it, unless Answers has one }
          var Listed: TArray<string>;
          if Statement.Contains('VERSION()') and not FServer.Answer(Statement, Listed) then
          begin
            SendBytes(MySqlError(1295, 'HY000', 'not here'));
            Continue;
          end;

          var Pictures: TMySqlAnswer;
          if MySqlListed(FServer, Statement, Pictures) or MySqlPictures(Statement, FServer.KeyColumns, Pictures) then
          begin
            SendBytes(MySqlPacket(1, [0, 1, 0, 0, 0, Length(Pictures.Columns), 0, 0, 0, 0, 0, 0]) + Pictures.Head(2));
            Continue;
          end;

          var Parameters := Statement.CountChar('?');
          var Columns := if Statement.Contains('@@') or Statement.StartsWith('select lost ') or Statement.StartsWith('select spilling ') then 1 else 0;
          var Sequence := 1;
          var Reply := MySqlPacket(1, [0, 1, 0, 0, 0, Columns, 0, Parameters, 0, 0, 0, 0]);
          for var I := 1 to Parameters do
            Reply := Reply + MySqlPacket(Sequence + I, MySqlColumn('?', 253));
          Inc(Sequence, Parameters);
          if Parameters > 0 then
          begin
            Inc(Sequence);
            Reply := Reply + MySqlPacket(Sequence, [$FE, 0, 0, 2, 0]);
          end;
          if Columns > 0 then
            Reply := Reply + MySqlPacket(Sequence + 1, MySqlColumn('answer', 8)) +
              MySqlPacket(Sequence + 2, [$FE, 0, 0, 2, 0]);
          SendBytes(Reply);
        end;
      { COM_STMT_EXECUTE }
      $17:
        begin
        var Pictures: TMySqlAnswer;
        if MySqlListed(FServer, Statement, Pictures) or MySqlPictures(Statement, FServer.KeyColumns, Pictures) then
        begin
          FServer.See(Statement);
          SendBytes(Pictures.Whole);
        end
        else
        if Statement.Contains('@@') and (FServer.Dictionary = '') then
        begin
          FServer.See(Statement);
          SendBytes(MySqlPacket(1, [1]) + MySqlPacket(2, MySqlColumn('answer', 8)) +
            MySqlPacket(3, [$FE, 0, 0, 2, 0]) +
            MySqlPacket(4, [0, 0, Ord(FServer.RollbackOnTimeout), 0, 0, 0, 0, 0, 0, 0]) +
            MySqlPacket(5, [$FE, 0, 0, if FInTransaction then 3 else 2, 0]));
        end
        else
        if Statement.StartsWith('select lost ') or Statement.StartsWith('select spilling ') then
        begin
          FServer.See(Statement);
          var Count := Statement.Trim.Split([' '])[2].ToInteger;
          var Reply := MySqlPacket(1, [1]) + MySqlPacket(2, MySqlColumn('answer', 8)) + MySqlPacket(3, [$FE, 0, 0, 2, 0]);
          for var I := 1 to Count do
            Reply := Reply + MySqlPacket(3 + I, [0, 0, 1, 0, 0, 0, 0, 0, 0, 0]);
          if Statement.StartsWith('select lost ') then
          begin
            SendBytes(Reply);
            Exit;
          end;
          SendBytes(Reply + MySqlSpilling(4 + Count));
        end
        else
        { a prepared statement's rows have another form than the ones Run gives }
        if (FServer.Dictionary <> '') and AsksDictionary(Statement) then
          SendBytes(MySqlError(1142, '42000', DictionaryError))
        else
        if Statement.StartsWith('call shows') or Statement.StartsWith('call spoils') then
        begin
          FServer.See(Statement);
          SendBytes(MySqlProcedure(Statement));
        end
        else
          SendBytes(Run(Statement));
        end;
    else
      SendBytes(Accepted);
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TSqlServerSession'}
{ one TDS packet of a server's answer (type 4), marked as the last of its message, or not }
function TdsAnswer(const ABody: TBytes; ALast: Boolean = True): TBytes;
begin
  var Size := Length(ABody) + 8;
  Result := [4, Ord(ALast), Size shr 8, Size and $FF, 0, 0, 1, 0] + ABody;
end;

{ the token "done": ACount rows when it is not negative }
function TdsDone(ACount: Integer = -1): TBytes;
begin
  if ACount < 0 then
    Result := [$FD, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  else
    Result := [$FD, $10, 0, $C1, 0, ACount, 0, 0, 0, 0, 0, 0, 0];
end;

function TdsError(ANumber: Integer; AClass: Byte; const AMessage: string): TBytes;
begin
  var Text := TEncoding.Unicode.GetBytes(AMessage);
  var Body: TBytes := [Byte(ANumber), Byte(ANumber shr 8), 0, 0, 1, AClass, Length(AMessage), 0];
  Body := Body + Text + [0, 0, 1, 0, 0, 0];
  Result := [$AA, Length(Body) and $FF, Length(Body) shr 8] + Body + [$FD, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
end;

{ a message that is no error, as of PRINT }
function TdsTold(const AMessage: string): TBytes;
begin
  var Text := TEncoding.Unicode.GetBytes(AMessage);
  var Body: TBytes := [0, 0, 0, 0, 1, 0, Length(AMessage), 0];
  Body := Body + Text + [0, 0, 1, 0, 0, 0];
  Result := [$AB, Length(Body) and $FF, Length(Body) shr 8] + Body;
end;

{ the driver is told when a transaction begins (8), is committed (9) or rolled back (10) }
function TdsTransaction(AKind: Byte): TBytes;
begin
  if AKind = 8 then
    Result := [$E3, 11, 0, 8, 8, 1, 0, 0, 0, 0, 0, 0, 0, 0]
  else
    Result := [$E3, 11, 0, AKind, 0, 8, 1, 0, 0, 0, 0, 0, 0, 0];
end;

{ an answer of TDS 7.4 in the form of 7.1: shorter numbers, and no word about transactions }
function InOlderForm(const ATokens: TBytes): TBytes;
begin
  Result := nil;
  { the types of the columns }
  var Columns: TBytes := nil;
  var Place := 0;
  while Place < Length(ATokens) do
  begin
    case ATokens[Place] of
      { the end of a procedure's answer: what it returns }
      $79:
        begin
          Result := Result + Copy(ATokens, Place, 5);
          Inc(Place, 5);
        end;
      { done, in a procedure, of a procedure: the count has four bytes }
      $FD, $FE, $FF:
        begin
          Result := Result + Copy(ATokens, Place, 9);
          Inc(Place, 13);
        end;
      { an error, a message: the line has two bytes }
      $AA, $AB:
        begin
          var Size := ATokens[Place + 1] or (Integer(ATokens[Place + 2]) shl 8);
          Result := Result + [ATokens[Place], Byte(Size - 2), Byte((Size - 2) shr 8)] + Copy(ATokens, Place + 3, Size - 2);
          Inc(Place, Size + 3);
        end;
      $E3:
        begin
          var Size := ATokens[Place + 1] or (Integer(ATokens[Place + 2]) shl 8);
          if not (ATokens[Place + 3] in [8, 9, 10]) then
            Result := Result + Copy(ATokens, Place, Size + 3);
          Inc(Place, Size + 3);
        end;
      { columns: small integers ($26), bytes ($A5) and texts ($E7), whose user type has two bytes; the rows follow }
      $81:
        begin
          Columns := nil;
          Result := Result + Copy(ATokens, Place, 3);
          var Left := ATokens[Place + 1];
          Inc(Place, 3);
          while Left > 0 do
          begin
            var Kind := ATokens[Place + 6];
            Columns := Columns + [Kind];
            { user type, flags, type, its size (a text's has a collation), the length of the name }
            var Size := case Kind of $E7: 15; $A5: 10; else 9;
            Inc(Size, 2 * ATokens[Place + Size - 1]);
            Result := Result + Copy(ATokens, Place + 2, Size - 2);
            Inc(Place, Size);
            Dec(Left);
          end;
        end;
      $D1:
        begin
          var Size := 1;
          for var Kind in Columns do
            { null has the length $FFFF and no bytes }
            if (Kind in [$A5, $E7]) and (ATokens[Place + Size] = $FF) and (ATokens[Place + Size + 1] = $FF) then
              Inc(Size, 2)
            else
            if Kind in [$A5, $E7] then
              Inc(Size, 2 + (ATokens[Place + Size] or (Integer(ATokens[Place + Size + 1]) shl 8)))
            else
              Inc(Size, 1 + ATokens[Place + Size]);
          if Place + Size > Length(ATokens) then
            raise Exception.Create('A row of the stand-in is longer than its answer');
          Result := Result + Copy(ATokens, Place, Size);
          Inc(Place, Size);
        end;
    else
      raise Exception.CreateFmt('A token the stand-in does not know: %x', [ATokens[Place]]);
    end;
  end;
end;

{ rows of text columns, without the end }
function TdsRow(const AValues: TArray<string>): TBytes;
begin
  Result := [$81, Length(AValues), 0];
  for var Value in AValues do
    Result := Result + [0, 0, 0, 0, 1, 0, $E7, 128, 0, 9, 4, $D0, 0, $34, 1, Ord('c'), 0];
  Result := Result + [$D1];
  for var Value in AValues do
    Result := Result + [Length(Value) * 2, 0] + TEncoding.Unicode.GetBytes(Value);
end;

{ rows of as many text columns as the first has }
function TdsRows(const ARows: TArray<TArray<string>>): TBytes;
begin
  Result := nil;
  for var Row in ARows do
  begin
    var Whole := TdsRow(Row);
    if Result <> nil then
      Delete(Whole, 0, 3 + Length(Row) * 17);
    Result := Result + Whole;
  end;
  if ARows = nil then
  begin
    { the columns come without a row as well }
    var Names: TArray<string>;
    SetLength(Names, 20);
    Result := Copy(TdsRow(Names), 0, 3 + Length(Names) * 17);
  end;
  Result := Result + TdsDone(Length(ARows));
end;

{ What the dictionary tells of the tables my_table: dbo's has no primary key, but a unique index of two columns; the key of
  sales' one is a column that is not unique in dbo's. dbo has a table myXtable too, which fits the name as a pattern. The table
  twice is in two other schemas, and a value of the table broken is no number. The one with the number 10 has the name
  it]s [odd, in the schema my]own. nil: a question of something else. }
function TdsCatalog(const AAsked: string): TBytes;

  function Column(const ASchema, ATable, AName: string): TArray<string>;
  begin
    Result := ['standin', ASchema, ATable, AName, '4', 'int', '10', '4', '0', '10', if ATable = 'broken' then 'many' else '0',
      '', '', '4', '', '', '1', 'NO', '56'];
  end;

  function Statistic(const ASchema, AIndex, AColumn: string): TArray<string>;
  begin
    Result := ['standin', ASchema, 'my_table', '0', 'my_table', AIndex, '3', '1', AColumn, 'A', '', '', ''];
  end;

begin
  Result := nil;
  var Rows: TArray<TArray<string>> := nil;
  var Everywhere := not AAsked.Contains('dbo');
  var IsMine := AAsked.Contains('my_table');
  if AAsked.Contains('sys.all_objects') then
  begin
    if AAsked.Contains('odd') then
      Rows := [['10', 'my]own', 'it]s [odd', '1', '0']]
    else
    if AAsked.Contains('[sales].[my_table]') then
      Rows := [['7', 'sales', 'my_table', '1', '0']]
    else
    if AAsked.Contains('[dbo].[myXtable]') then
      Rows := [['6', 'dbo', 'myXtable', '1', '0']]
    else
    if AAsked.Contains('[dbo].[my_table]') then
      Rows := [['5', 'dbo', 'my_table', '1', '0']]
    else
    if IsMine then
      Rows := [['7', 'sales', 'my_table', '0', '0'], ['5', 'dbo', 'my_table', '1', '0']]
    else
    if AAsked.Contains('broken') then
      Rows := [['8', 'sys', 'broken', '0', '1'], ['9', 'dbo', 'broken', '0', '0']]
    else
    if AAsked.Contains('twice') then
      Rows := [['7', 'sales', 'twice', '0', '0'], ['8', 'stock', 'twice', '0', '0']];
  end
  else
  if AAsked.Contains('sys.sql_modules') then
    Rows := nil
  else
  { name, type, length, precision, scale, nullable, identity, default; the expression, its PERSISTED, the start and the step of
    the identity, the schema of a type of the database's own }
  if AAsked.Contains('FROM sys.columns') then
    Rows := [
      ['n] ame', 'varchar', '20', '0', '0', '0', '0', '', '', '0', '', '', '', 'Korean_Wansung_CS_AS'],
      ['bytes', 'varbinary', '8', '0', '0', '0', '0', '', '', '0', '', '', '', ''],
      ['letters', 'nvarchar', '40', '0', '0', '1', '0', '(''-'')', '', '0', '', '', '', ''],
      ['number', 'bigint', '8', '19', '0', '0', '1', '', '', '0', '100', '5', '', ''],
      ['price', 'decimal', '9', '18', '4', '0', '0', '', '', '0', '', '', '', ''],
      ['twice', 'numeric', '9', '19', '4', '1', '0', '', '([price]*(2))', '1', '', '', '', ''],
      ['kind', 'my]kind', '4', '10', '0', '0', '0', '', '', '0', '', '', 'my]own', 'Korean_Wansung_CS_AS']]
  else
  if AAsked.Contains('is_primary_key = 1') and AAsked.Contains('object_id = 10 ') then
    Rows := [['n] ame', 'PK_Odd ''n] ', 'NONCLUSTERED', '0'], ['bytes', 'PK_Odd ''n] ', 'NONCLUSTERED', '1']]
  else
  if AAsked.Contains('sys.index_columns') then
  begin
    if AAsked.Contains('object_id = 5 ') then
      Rows := [['ux_place', '1', '0', 'shelf'], ['ux_place', '1', '0', 'box'], ['ux_some', '1', '1', 'name']];
  end
  else
  if AAsked.Contains('sys.indexes') then
    Rows := [['ux_some']]
  else
  if AAsked.Contains('sp_statistics') then
  begin
    Rows := [Statistic('dbo', 'ux_place', 'shelf'), Statistic('dbo', 'ux_place', 'box'), Statistic('dbo', 'ux_some', 'name')];
    if Everywhere then
      Rows := Rows + [Statistic('sales', 'ux_code', 'code')];
  end
  else
  if AAsked.Contains('sp_pkeys') then
  begin
    if Everywhere and IsMine then
      Rows := [['standin', 'sales', 'my_table', 'name', '1', 'PK_sales']];
  end
  else
  if AAsked.Contains('sp_columns') then
  begin
    if AAsked.Contains('myXtable') then
      Rows := [Column('dbo', 'myXtable', 'other')]
    else
    if IsMine then
      Rows := [Column('dbo', 'my_table', 'name'), Column('dbo', 'my_table', 'shelf'), Column('dbo', 'my_table', 'box'),
        Column('dbo', 'myXtable', 'other'), Column('sales', 'my_table', 'code')]
    else
      Rows := [Column('dbo', 'broken', 'name')];
  end
  else
  if AAsked.Contains('sp_tables') then
    Rows := [['standin', 'dbo', 'my_table', 'TABLE', ''], ['standin', 'dbo', 'myXtable', 'TABLE', ''],
      ['standin', 'sales', 'my_table', 'TABLE', ''], ['standin', 'sys', 'columns', 'VIEW', '']]
  else
  if AAsked.Contains('sp_fkeys') then
  begin
    Rows := [['standin', 'dbo', 'shelves', 'id', 'standin', 'dbo', 'my_table', 'shelf', '1', '3', '0', 'FK', 'PK', '7']];
    if Everywhere then
    begin
      var Other: TArray<string> := ['standin', 'sales', 'codes', 'id', 'standin', 'sales', 'my_table', 'code', '1', '3', '3', 'FK',
        'PK', '7'];
      Rows := Rows + [Other];
    end;
  end
  else
    Exit;
  Result := TdsRows(Rows);
end;

procedure TSqlServerSession.Reply(const ATokens: TBytes);
begin
  SendBytes(TdsAnswer(if FOlder then InOlderForm(ATokens) else ATokens, not FLost));
end;

{ one row of one bigint column }
function TdsNamedNumber(const AName: string; ANumber: Byte): TBytes;
begin
  Result := [$81, 1, 0, 0, 0, 0, 0, 1, 0, $26, 8, Byte(Length(AName))] + TEncoding.Unicode.GetBytes(AName) +
    [$D1, 8, ANumber, 0, 0, 0, 0, 0, 0, 0];
end;

{ one column of small integers and as many rows }
function TdsNumbers(ACount: Integer): TBytes;
begin
  Result := [$81, 1, 0, 0, 0, 0, 0, 1, 0, $26, 2, 0];
  var Start := Length(Result);
  SetLength(Result, Start + ACount * 4);
  for var I := 0 to ACount - 1 do
  begin
    Result[Start + I * 4] := $D1;
    Result[Start + I * 4 + 1] := 2;
    Result[Start + I * 4 + 2] := 1;
    Result[Start + I * 4 + 3] := 0;
  end;
end;

{ Two rows of the table pictures with a BLOB. %%physloc%% is a binary(8): it comes as bytes, and the driver makes
  hexadecimal digits without 0x of them. The second one has no letter among its digits: taken for a number it is
  another value, and here that number finds the other row. }
function TdsPictures(const ASql: string): TBytes;
const
  Places: array[0..1] of TBytes = ([$D0, $23, 0, 0, 1, 0, 0, 0], [$20, $23, 0, 0, 1, 0, 0, 0]);
  Keys: array[0..1] of string = ('= 0xD023000001000000', '= 0x2023000001000000');
  Photos: array[0..1] of TBytes = ([1, 2, 3], [4, 5, 6, 7, 8]);

  { a varbinary column with a name }
  function Column(const AName: string; ASize: Byte): TBytes;
  begin
    Result := [0, 0, 0, 0, 1, 0, $A5, ASize, 0, Byte(Length(AName))] + TEncoding.Unicode.GetBytes(AName);
  end;

  function Value(const ABytes: TBytes): TBytes;
  begin
    Result := [Byte(Length(ABytes)), 0] + ABytes;
  end;

begin
  if not ASql.Contains('WHERE') then
  begin
    var Placed := ASql.Contains('_rowid_');
    Result := [$81, if Placed then 2 else 1, 0] + Column(if ASql.Contains('photo z') then 'z' else 'photo', 100);
    if Placed then
      Result := Result + Column('_rowid_', 8);
    for var I := 0 to 1 do
    begin
      Result := Result + [$D1] + Value(Photos[I]);
      if Placed then
        Result := Result + Value(Places[I]);
    end;
    Exit(Result + TdsDone(2));
  end;

  var Found := -1;
  for var I := 0 to 1 do
    if ASql.EndsWith(Keys[I]) then
      Found := I;
  if ASql.EndsWith('= 2023000001000000') then
    Found := 0;

  { a row whose BLOB is null by now, and one of whose BLOB no part comes }
  var IsNull := ASql.EndsWith('= 0x3030000001000000');
  var IsCut := ASql.EndsWith('= 0x3031000001000000');
  if IsCut then
    Found := 0;
  var HasRow := (Found >= 0) or IsNull;
  var AsksPart := ASql.Contains('SUBSTRING(');
  var AsksSize := ASql.Contains('DATALENGTH');
  Result := [$81, Ord(AsksPart) + Ord(AsksSize), 0];
  var Row: TBytes := [$D1];
  if AsksPart then
  begin
    { SELECT SUBSTRING([photo], 1, 100), .. }
    var IsText := ASql.Contains('[words]');
    { an nvarchar(50), with its collation }
    if IsText then
      Result := Result + [0, 0, 0, 0, 1, 0, $E7, 100, 0, 9, 4, 208, 0, 52, 0]
    else
      Result := Result + Column('', 100);
    var Numbers := ASql.Substring(0, ASql.IndexOf(')')).Split([', ']);
    if IsNull then
      Row := Row + [$FF, $FF]
    else
    if HasRow then
      Row := Row + Value(if IsText then TEncoding.Unicode.GetBytes('ab') else if IsCut or (Numbers[1].ToInt64 > 100) then nil else
        Copy(Photos[Found], Numbers[1].ToInteger - 1, Numbers[2].ToInteger));
  end;
  if AsksSize then
  begin
    Result := Result + [0, 0, 0, 0, 1, 0, $26, 4, 0];
    if IsNull then
      Row := Row + [0]
    else
    if HasRow then
      Row := Row + [4, Byte(Length(Photos[Found])), 0, 0, 0];
  end;
  if HasRow then
    Result := Result + Row;
  Result := Result + TdsDone(Ord(HasRow));
end;

function TSqlServerSession.IsStopped: Boolean;
const
  { FIONREAD: how many bytes have come }
  AskWaiting = $4004667F;
begin
  var Waiting: Cardinal := 0;
  Result := (ioctlsocket(FSocket, AskWaiting, Waiting) = 0) and (Waiting >= 8);
  if Result then
  begin
    ReadBytes(8);
    FServer.See('(stopped)');
  end;
end;

const
  { the end of an answer that was stopped }
  TdsStopped: TBytes = [$FD, $22, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

function TSqlServerSession.Wait: TBytes;
begin
  for var I := 1 to 60 do
  begin
    Sleep(50);
    if IsStopped then
      Exit(TdsStopped);
  end;
  Result := TdsDone;
end;

procedure TSqlServerSession.Flood(const ASql: string);
const
  RowsAtOnce = 1000;
begin
  FServer.See(ASql);
  var Rows := TdsNumbers(RowsAtOnce);
  if FOlder then
    Rows := InOlderForm(Rows);
  SendBytes(TdsAnswer(Rows, False));
  Rows := Copy(Rows, Length(Rows) - RowsAtOnce * 4, RowsAtOnce * 4);
  var Finish := GetTickCount64 + 6000;
  while GetTickCount64 < Finish do
  begin
    if IsStopped then
    begin
      Reply(TdsStopped);
      Exit;
    end;
    SendBytes(TdsAnswer(Rows, False));
    { crowded: more than the client can read, which never waits for a row then }
    if not ASql.Contains('crowded') then
      Sleep(1);
  end;
  FServer.See('(all sent)');
  Reply([$FD, $10, 0, $C1, 0, 1, 0, 0, 0, 0, 0, 0, 0]);
end;

function TSqlServerSession.Aborts: Boolean;
begin
  Result := FAborts or FServer.AbortsOnError;
end;

function TSqlServerSession.Renew: TBytes;
begin
  FServer.See('(renewed)');
  Result := Finish(10);
  FImplicit := False;
  FAborts := False;
  FLanguage := '';
  FTemporary := nil;
  FCountsHidden := False;
  { ENVCHANGE 18: the reset is done }
  Result := Result + [$E3, 3, 0, 18, 0, 0];
end;

function TSqlServerSession.Finish(AKind: Byte): TBytes;
begin
  Result := if FInTransaction then TdsTransaction(AKind) else nil;
  FPending := nil;
  FInTransaction := False;
  FDoomed := False;
  FNested := False;
end;

function TSqlServerSession.Manage(const AMessage: TBytes): TBytes;
begin
  { the headers (their length first), the kind of request, its data }
  var Start := AMessage[0];
  case AMessage[Start] of
    5:
      begin
        FServer.See('(begin)');
        if FInTransaction then
          Exit(TdsDone);
        FInTransaction := True;
        Result := TdsTransaction(8) + TdsDone;
      end;
    7:
      begin
        FServer.See('(commit)');
        if FDoomed then
          Exit(TdsError(3930, 16, 'The current transaction cannot be committed'));
        if not FInTransaction then
          Exit(TdsError(3902, 16, 'The COMMIT TRANSACTION request has no corresponding BEGIN TRANSACTION.'));
        var Changes := FPending;
        Result := Finish(9) + TdsDone;
        for var Kept in Changes do
          FServer.Save(Kept);
      end;
    8:
      begin
        FServer.See('(rollback)');
        if not FInTransaction then
          Exit(TdsError(3903, 16, 'The ROLLBACK TRANSACTION request has no corresponding BEGIN TRANSACTION.'));
        Result := Finish(10) + TdsDone;
      end;
  else
    FServer.See('(request ' + IntToStr(AMessage[Start]) + ')');
    Result := TdsDone;
  end;
end;

function TSqlServerSession.Run(const ASql: string): TBytes;
begin
  FServer.See(ASql);
  Result := nil;
  var Text := ASql.ToUpper;
  if Text.Contains('IMPLICIT_TRANSACTIONS') then
  begin
    FImplicit := Text.Contains('IMPLICIT_TRANSACTIONS ON');
    Exit(TdsDone);
  end;

  var Mark := Pos('#', Text);
  if Mark > 0 then
  begin
    var Table := Text.Substring(Mark - 1).Split([' ', '('])[0];
    if Text.StartsWith('CREATE TABLE') or Text.Contains(' INTO #') and Text.StartsWith('SELECT') then
      FTemporary := FTemporary + [Table]
    else
    if not MatchStr(Table, FTemporary) then
      Exit(TdsError(208, 16, 'Invalid object name ''' + Table + '''.'));
    Exit(TdsDone(1));
  end;

  if Text.StartsWith('WAITFOR') then
    Exit(Wait);
  if Text.StartsWith('PRINT SESSION') then
  begin
    FServer.See(Format('(session: %s, xact_abort %s, language "%s", trancount %d)',
      [if FIsolation = '' then 'read committed' else FIsolation, if FAborts then 'on' else 'off', FLanguage, Ord(FInTransaction)]));
    Exit(TdsDone);
  end;
  if Text.StartsWith('SET ') then
  begin
    if Text.Contains('ISOLATION LEVEL ') then
      FIsolation := ASql.Substring(Text.IndexOf('LEVEL ') + 6).ToLower
    else
    if Text.Contains('XACT_ABORT') then
      FAborts := Text.Contains('ON')
    else
    if Text.Contains('LANGUAGE') then
      FLanguage := ASql.Substring('set language '.Length)
    else
    if Text.Contains('NOCOUNT') then
      FCountsHidden := Text.Contains(' ON');
    Exit(TdsDone);
  end;
  if Text.StartsWith('SELECT XACT_STATE') then
  begin
    { one column, a small integer that may be null, and its row }
    var State := if FDoomed then -1 else if FInTransaction then 1 else 0;
    Exit([$81, 1, 0, 0, 0, 0, 0, 1, 0, $26, 2, 0, $D1, 2, Byte(State), Byte(State shr 8)] + TdsDone(1));
  end;
  if Text.StartsWith('BEGIN TRAN') then
  begin
    FInTransaction := True;
    Exit(TdsTransaction(8) + TdsDone);
  end;
  if Text.StartsWith('ROLLBACK TRANSACTION ') then
  begin
    { back to the savepoint: this stand-in has one, at the first change }
    if not FInTransaction then
      Exit(TdsError(3903, 16, 'The ROLLBACK TRANSACTION request has no corresponding BEGIN TRANSACTION.'));
    SetLength(FPending, 1);
    Exit(TdsDone);
  end;
  if Text.Contains('ROLLBACK') then
  begin
    if not FInTransaction and not Text.StartsWith('IF @@TRANCOUNT') then
      Exit(TdsError(3903, 16, 'The ROLLBACK TRANSACTION request has no corresponding BEGIN TRANSACTION.'));
    Result := Finish(10);
    Exit(Result + TdsDone);
  end;
  if Text.Contains('LEAVESOPEN') then
  begin
    { a procedure with a BEGIN too many }
    FNested := FInTransaction;
    FInTransaction := True;
    Exit(TdsError(266, 16, 'Transaction count after EXECUTE indicates a mismatching number of BEGIN and COMMIT statements.'));
  end;
  if Text.Contains('ENDSITSELF') then
  begin
    { a procedure with a COMMIT of its own, and an error after it }
    var Held := FPending;
    Result := Finish(9);
    for var Kept in Held do
      FServer.Save(Kept);
    Exit(Result + TdsError(2627, 14, 'Violation of PRIMARY KEY constraint.'));
  end;
  if Text.Contains('PICTURES') then
    Exit(TdsPictures(ASql));
  if Text.Contains('PHYSLOC') then
  begin
    if Aborts then
      Result := Finish(10);
    Exit(Result + TdsError(207, 16, 'Invalid column name ''%%physloc%%''.'));
  end;
  if Text.Contains('COMMIT') then
  begin
    if not FInTransaction then
      Exit(TdsError(3902, 16, 'The COMMIT TRANSACTION request has no corresponding BEGIN TRANSACTION.'));
    if FNested and not Text.Contains('WHILE') then
    begin
      FNested := False;
      Exit(TdsDone);
    end;
    var Changes := FPending;
    Result := Finish(9);
    for var Kept in Changes do
      FServer.Save(Kept);
    Exit(Result + TdsDone);
  end;

  var Parts := ASql.Split([';']);
  for var I := 0 to High(Parts) do
  begin
    var Statement := Parts[I].Trim;
    { "select rows 3" gives rows; "select dividing 3" gives them, fails in the next one, and the server goes on }
    if Statement.StartsWith('select rows ') then
    begin
      var Ended: TBytes := [$FD, 1, 0, $C1, 0, 0, 0, 0, 0, 0, 0, 0, 0];
      Result := Result + TdsNumbers(Statement.Substring('select rows '.Length).ToInteger) + Ended;
      Continue;
    end;
    if Statement.StartsWith('select lost ') then
    begin
      FLost := True;
      Exit(Result + TdsNumbers(Statement.Substring('select lost '.Length).ToInteger));
    end;
    if Statement.StartsWith('select dividing ') then
    begin
      Result := Result + TdsNumbers(Statement.Substring('select dividing '.Length).ToInteger) +
        TdsError(8134, 16, 'Divide by zero error encountered.');
      if I = High(Parts) then
        Exit;
      Result[Length(Result) - 12] := 3;
      Continue;
    end;
    { a statement that fails, and the server goes on with the next one }
    if Statement.Contains('refused') then
    begin
      if Statement.Contains('told') then
        Result := Result + TdsTold('told before');
      Result := Result + TdsError(2627, 14, 'Violation of PRIMARY KEY constraint.');
      if I = High(Parts) then
        Exit;
      { more is to come }
      Result[Length(Result) - 12] := 3;
      Continue;
    end;
    if FImplicit and not FInTransaction and ChangesData(Statement) then
    begin
      FInTransaction := True;
      Result := Result + TdsTransaction(8);
    end;
    if Statement.Contains('doomed') then
    begin
      FDoomed := True;
      Exit(Result + TdsError(3930, 16, 'The current transaction cannot be committed'));
    end;
    if Statement.Contains('conversion') or Statement.Contains('deadlock') or
      (Aborts and Statement.Contains('broken')) then
    begin
      Result := Result + Finish(10);
      if Statement.Contains('deadlock') then
        Exit(Result + TdsError(1205, 13, 'Transaction was deadlocked and has been chosen as the deadlock victim.'));
      Exit(Result + TdsError(245, 16, 'Conversion failed when converting the varchar value ''abc'' to data type int.'));
    end;
    if Statement.Contains('broken') then
      Exit(Result + TdsError(2627, 14, 'Violation of PRIMARY KEY constraint.'));
    if ChangesData(Statement) then
    begin
      Change(Statement);
      var Done: TBytes := [$FD, $11, 0, $C3, 0, 1, 0, 0, 0, 0, 0, 0, 0];
      if FCountsHidden then
        Done[1] := 1;
      if FCountsHidden or Statement.Contains('nothing') then
        Done[5] := 0;
      Result := Result + Done;
    end;
  end;
  if (Length(Result) > 13) and (Result[Length(Result) - 13] = $FD) then
    Result[Length(Result) - 12] := Result[Length(Result) - 12] and not 1
  else
    Result := Result + TdsDone;
end;

{ The tables say what happens: "nothing" has no such row, "logged" has a trigger that changes rows of its own - none for the
  row deleted, one when there was none. "exec quiet" is a procedure with SET NOCOUNT ON that ends with a SET, "exec loud" one
  without either. }
function TSqlServerSession.RunCounted(const ASql: string; AIsProcedure: Boolean): TBytes;
begin
  var Text := ASql.ToLower;
  var Found := not Text.Contains('nothing');
  var Told: TArray<Integer> := nil;
  var Counted := Ord(Found);
  if Text.StartsWith('exec ') then
  begin
    FServer.See(ASql);
    Change(ASql);
    if Text.Contains('quiet') then
      Counted := 0
    else
      Told := [Ord(Found)];
    Result := nil;
  end
  else
  begin
    Result := Run(ASql);
    if Text.Contains('conversion') or Text.Contains('doomed') or Text.Contains('deadlock') then
      Exit;
    { the end of the answer tells whether the statement has failed }
    if (Length(Result) >= 13) and (Result[Length(Result) - 12] and 2 <> 0) then
    begin
      { the server goes on with the question }
      if Aborts then
        Exit;
      Result[Length(Result) - 12] := 3;
      Counted := 0;
    end
    else
    begin
      Result := nil;
      if Text.Contains('logged') then
        Told := [Ord(not Found)];
      if Text.Contains('talks') then
        { a trigger with a SELECT }
        Result := [$81, 1, 0, 0, 0, 0, 0, 1, 0, $26, 2, 0, $D1, 2, 7, 0, $FF, $11, 0, $C1, 0, 1, 0, 0, 0, 0, 0, 0, 0];
      Told := Told + [Ord(Found)];
    end;
  end;

  if not FCountsHidden then
    for var Rows in Told do
      Result := Result + [if AIsProcedure then $FF else $FD, $11, 0, $C3, 0, Rows, 0, 0, 0, 0, 0, 0, 0]
  else
  { without a count: a text is told that the statement is done, a procedure is not }
  if not AIsProcedure then
    for var Rows in Told do
      Result := Result + [$FD, 1, 0, $C3, 0, 0, 0, 0, 0, 0, 0, 0, 0];

  Result := Result + [$81, 1, 0, 0, 0, 0, 0, 1, 0, $26, 2, 0, $D1, 2, Counted, 0];
  if AIsProcedure then
    Result := Result + [$FF, $11, 0, $C1, 0, 1, 0, 0, 0, 0, 0, 0, 0, $79, 0, 0, 0, 0, $FE, 0, 0, $E0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  else
    Result := Result + TdsDone(1);
end;

{ the text of the statement in a message: from its first word on, wherever it starts }
function StatementIn(const AMessage: TBytes; AOffset: Integer): string;
const
  Starts: array[0..15] of string = ('waitfor', 'truncate', 'print ', 'set ', 'exec ', 'begin tran', 'set implicit', 'select', 'insert', 'update', 'delete', 'create', 'if @@trancount', 'commit',
    'rollback', 'save transaction');
begin
  Result := '';
  var Text := TEncoding.Unicode.GetString(AMessage, AOffset, (Length(AMessage) - AOffset) and not 1);
  var First := -1;
  for var Start in Starts do
  begin
    var Place := Text.ToLower.IndexOf(Start);
    if (Place >= 0) and ((First < 0) or (Place < First)) then
      First := Place;
  end;
  if First < 0 then
    Exit;
  var Last := First;
  while (Last < Length(Text)) and (Text[Last + 1] >= ' ') and (Text[Last + 1] < #127) do
    Inc(Last);
  Result := Text.Substring(First, Last - First);
end;

procedure TSqlServerSession.Serve;
begin
  while True do
  begin
    { one message: packets up to the one marked last }
    var Message: TBytes := nil;
    var Header: TBytes;
    { RESETCONNECTION in the first packet of the message }
    var Renewed: TBytes := nil;
    repeat
      Header := ReadBytes(8);
      if Header = nil then
        Exit;
      var Size := ((Integer(Header[2]) shl 8) or Header[3]) - 8;
      var Body := ReadBytes(Size);
      if (Size > 0) and (Body = nil) then
        Exit;
      if (Message = nil) and ((Header[1] and 8) <> 0) then
        Renewed := Renew;
      Message := Message + Body;
    until (Header[1] and 1) <> 0;
    FServer.Trip;

    case Header[0] of
      { the pre-login: version 15.0.2000, encryption not supported (2), no instance, no thread id, no MARS }
      $12:
        SendBytes(TdsAnswer([0, 0, 26, 0, 6, 1, 0, 32, 0, 1, 2, 0, 33, 0, 1, 3, 0, 34, 0, 0, 4, 0, 34, 0, 1, $FF,
          15, 0, 7, 208, 0, 0, 2, 0, 0]));
      { the login: acknowledged (TDS 7.4, "Microsoft SQL Server" 15.0.2000), the packet size, done }
      $10:
        begin
          { the version it has asked for, the other way round }
          FOlder := Message[7] = $71;
          var Acknowledge: TBytes := [$AD, 50, 0, 1, Message[7], Message[6], Message[5], Message[4], 20];
          var ServerVersion: TBytes := [15, 0, 7, 208];
          var PacketSize: TBytes := [$E3, 19, 0, 4, 4];
          var OldSizeLength: TBytes := [4];
          SendBytes(TdsAnswer(
            Acknowledge + TEncoding.Unicode.GetBytes('Microsoft SQL Server') + ServerVersion +
            PacketSize + TEncoding.Unicode.GetBytes('4096') + OldSizeLength + TEncoding.Unicode.GetBytes('4096') +
            (if FOlder then InOlderForm(TdsDone) else TdsDone)));
        end;
    else
      if Header[0] = 14 then
      begin
        Reply(Renewed + Manage(Message));
        Continue;
      end;
      var Statement := StatementIn(Message, 0);
      if Statement = '' then
        Statement := StatementIn(Message, 1);
      { the driver asks for a statement's columns before it runs it: none }
      var Whole := TEncoding.Unicode.GetString(Message, 0, Length(Message) and not 1) +
        TEncoding.Unicode.GetString(Message, 1, (Length(Message) - 1) and not 1);
      if (FServer.Dictionary <> '') and AsksDictionary(Whole) then
      begin
        FServer.See('(dictionary)');
        var Refusal := TdsError(229, 14, DictionaryError);
        if (FServer.Dictionary = 'cut') and not FOlder then
          Refusal := TdsRow(['standin', 'dbo', 'first', 'TABLE', '']) + Refusal;
        if FServer.Dictionary = 'lost' then
        begin
          FLost := True;
          Refusal := TdsRow(['standin', 'dbo', 'first', 'TABLE', '']);
        end;
        Reply(Renewed + Refusal);
        if FLost then
          Exit;
        Continue;
      end;
      var Answered: TArray<string>;
      if FServer.Answer(Whole, Answered) then
      begin
        FServer.See(Whole);
        var Rows: TArray<TArray<string>> := nil;
        for var Name in Answered do
          Rows := Rows + [TArray<string>.Create(Name)];
        Reply(Renewed + TdsRows(Rows));
        Continue;
      end;
      if Whole.Contains('lumi_new_identity') then
      begin
        FServer.See(Whole);
        FServer.Ways := FServer.Ways + (if Header[0] = 1 then 'b' else 'p');
        { the INSERT alone fails, and the question after it is answered all the same }
        if Whole.Contains('broken') then
          Reply(Renewed + TdsError(2627, 14, 'Violation of PRIMARY KEY constraint') + TdsNamedNumber('lumi_new_identity', 41) + TdsDone(1))
        else
        { a trigger SELECTs something of its own }
        if Whole.Contains('watched') then
          Reply(Renewed + TdsNamedNumber('audited', 99) + [$FD, 17, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0] + TdsNamedNumber('lumi_new_identity', 42) + TdsDone(1))
        else
          Reply(Renewed + TdsNamedNumber('lumi_new_identity', 42) + TdsDone(1));
        Continue;
      end;
      if FServer.HasCatalog then
      begin
        var Told := TdsCatalog(Whole);
        if Told <> nil then
        begin
          FServer.See('(catalog)');
          Reply(Renewed + Told);
          Continue;
        end;
      end;
      if Whole.Contains('undeclared') then
      begin
        { the types of the parameters: this stand-in never knows them }
        FServer.See('(types asked)');
        var Refusal := TdsError(11501, 16, 'The type for parameter cannot be deduced.');
        { a SET in the text of sp_executesql holds for that text, the procedure it calls included, and no longer }
        var OffInside := Whole.ToLower.Contains('exec sp_executesql n''set xact_abort off; exec sp_describe') and
          not FServer.AbortsAnyway;
        if Aborts and not OffInside and Whole.Contains('untyped') then
          Refusal := Finish(10) + Refusal;
        Reply(Renewed + Refusal);
        Continue;
      end;
      if Whole.Contains('sp_describe') then
      begin
        FServer.See('(columns asked)');
        Reply(Renewed + TdsDone);
        Continue;
      end;
      if Statement.Contains('die') then
        Exit;
      if Statement.StartsWith('select endless') then
      begin
        Flood(Statement);
        Continue;
      end;
      if Statement = '' then
      begin
        FServer.See('(message ' + IntToStr(Header[0]) + ')');
        Reply(Renewed + TdsDone);
      end
      else
      if Header[0] = 1 then
      begin
        FServer.Ways := FServer.Ways + 'b';
        Reply(Renewed + (if Whole.Contains('select @@rowcount') then RunCounted(Statement, False) else Run(Statement)));
        if FLost then
          Exit;
      end
      else
      begin
        { a prepared statement is run as a procedure is: what it SETs and the tables #... it makes end with it }
        FServer.Ways := FServer.Ways + 'p';
        var Aborted := FAborts;
        var Isolated := FIsolation;
        var Spoken := FLanguage;
        var Made := FTemporary;
        var Told := if Whole.Contains('select @@rowcount') then RunCounted(Statement, True) else Run(Statement);
        FAborts := Aborted;
        FIsolation := Isolated;
        FLanguage := Spoken;
        FTemporary := Made;
        Reply(Renewed + Told);
        if FLost then
          Exit;
      end;
    end;
  end;
end;
{$ENDREGION}

var
  Startup: TSocketStartup;

initialization
{$IFDEF MSWINDOWS}
  WSAStartup($0202, Startup);
{$ENDIF}

end.
