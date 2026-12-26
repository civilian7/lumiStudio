/// <summary>Stand-in PostgreSQL, MySQL and SQL Server for the tests of transactions: they keep what is saved and what
/// an open transaction holds, and treat a statement that fails as the real server does.</summary>
/// <remarks>What a statement does is told by a word in it: "broken" fails, "deadlock" fails as a deadlock victim,
/// "endsitself" commits what the transaction holds and fails after it, "untyped" cannot be described before it runs,
/// "leavesopen" leaves a transaction of its own open, "lockwait" as a lock waited for too long, "conversion" as a failed conversion, "die" closes the connection. An
/// insert, an update and a create are kept as text. SQL Server's session keeps its options, which "print session" shows in
/// what was seen; the mark in a packet's head that renews the session is obeyed.</remarks>
unit TransactionServers;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils,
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
    { PostgreSQL: the names in the dictionary }
    Tables, Columns: TArray<string>;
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
    function Accepted: TBytes;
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
    { XACT_ABORT as it is now, of the session or of the server }
    function Aborts: Boolean;
    { as after the login, except for the isolation level; what the driver is told }
    function Renew: TBytes;
    { ends the transaction; what the driver is told of it }
    function Finish(AKind: Byte): TBytes;
    { a request to the transaction manager: this is how the driver begins, commits and rolls back }
    function Manage(const AMessage: TBytes): TBytes;
    function Run(const ASql: string): TBytes;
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

function TPostgresSession.Answer(const ASql: string): TBytes;
begin
  FServer.See(ASql);
  var Text := ASql.ToUpper;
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
  if ChangesData(ASql) then
  begin
    Change(ASql);
    Tag := 'UPDATE 1';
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

function MySqlColumn(const AName: string; AType: Byte): TBytes;
begin
  Result := MySqlText('def') + MySqlText('') + MySqlText('') + MySqlText('') + MySqlText(AName) + MySqlText('') +
    [$0C, 63, 0, 32, 0, 0, 0, AType, 0, 0, 0, 0, 0];
end;

function MySqlError(ACode: Integer; const ASqlState, AMessage: string): TBytes;
begin
  Result := MySqlPacket(1, [$FF, Byte(ACode), Byte(ACode shr 8), Ord('#')] + TEncoding.UTF8.GetBytes(ASqlState + AMessage));
end;

function TMySqlSession.Accepted: TBytes;
begin
  Result := MySqlPacket(1, [0, 0, 0, if FInTransaction then 3 else 2, 0, 0, 0]);
end;

function TMySqlSession.Run(const ASql: string): TBytes;
begin
  FServer.See(ASql);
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
        end;
      { COM_STMT_PREPARE }
      $16:
        begin
          Statement := TEncoding.UTF8.GetString(Body, 1, Size - 1);
          if Statement.Contains('die') then
            Exit;
          { the driver asks for the version this way when it connects and goes on without it }
          if Statement.Contains('VERSION()') then
          begin
            SendBytes(MySqlError(1295, 'HY000', 'not here'));
            Continue;
          end;

          var Parameters := Statement.CountChar('?');
          var Columns := if Statement.Contains('@@') then 1 else 0;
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
        if Statement.Contains('@@') then
        begin
          FServer.See(Statement);
          SendBytes(MySqlPacket(1, [1]) + MySqlPacket(2, MySqlColumn('answer', 8)) +
            MySqlPacket(3, [$FE, 0, 0, 2, 0]) +
            MySqlPacket(4, [0, 0, Ord(FServer.RollbackOnTimeout), 0, 0, 0, 0, 0, 0, 0]) +
            MySqlPacket(5, [$FE, 0, 0, if FInTransaction then 3 else 2, 0]));
        end
        else
          SendBytes(Run(Statement));
    else
      SendBytes(Accepted);
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TSqlServerSession'}
{ one TDS packet of a server's answer (type 4), marked as the last of its message }
function TdsAnswer(const ABody: TBytes): TBytes;
begin
  var Size := Length(ABody) + 8;
  Result := [4, 1, Size shr 8, Size and $FF, 0, 0, 1, 0] + ABody;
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
  var Place := 0;
  while Place < Length(ATokens) do
  begin
    case ATokens[Place] of
      { done: the count has four bytes }
      $FD:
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
      { one column of XACT_STATE: its user type has two bytes; the row follows }
      $81:
        begin
          Result := Result + Copy(ATokens, Place, 3) + Copy(ATokens, Place + 5, 6);
          Inc(Place, 11);
        end;
      $D1:
        begin
          Result := Result + Copy(ATokens, Place, 4);
          Inc(Place, 4);
        end;
    else
      raise Exception.CreateFmt('A token the stand-in does not know: %x', [ATokens[Place]]);
    end;
  end;
end;

procedure TSqlServerSession.Reply(const ATokens: TBytes);
begin
  SendBytes(TdsAnswer(if FOlder then InOlderForm(ATokens) else ATokens));
end;

function TSqlServerSession.Wait: TBytes;
const
  { FIONREAD: how many bytes have come }
  AskWaiting = $4004667F;
begin
  for var I := 1 to 60 do
  begin
    Sleep(50);
    var Waiting: Cardinal := 0;
    if (ioctlsocket(FSocket, AskWaiting, Waiting) = 0) and (Waiting >= 8) then
    begin
      ReadBytes(8);
      FServer.See('(stopped)');
      Exit([$FD, $22, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    end;
  end;
  Result := TdsDone;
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
      if Statement = '' then
      begin
        FServer.See('(message ' + IntToStr(Header[0]) + ')');
        Reply(Renewed + TdsDone);
      end
      else
      if Header[0] = 1 then
      begin
        FServer.Ways := FServer.Ways + 'b';
        Reply(Renewed + Run(Statement));
      end
      else
      begin
        { a prepared statement is run as a procedure is: what it SETs and the tables #... it makes end with it }
        FServer.Ways := FServer.Ways + 'p';
        var Aborted := FAborts;
        var Isolated := FIsolation;
        var Spoken := FLanguage;
        var Made := FTemporary;
        var Told := Run(Statement);
        FAborts := Aborted;
        FIsolation := Isolated;
        FLanguage := Spoken;
        FTemporary := Made;
        Reply(Renewed + Told);
      end;
    end;
  end;
end;
{$ENDREGION}

var
  Startup: TSocketStartup;

initialization
  WSAStartup($0202, Startup);

end.
