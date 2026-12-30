/// <summary>Stand-in database servers for the tests of number parameters: they speak just enough of the MySQL,
/// PostgreSQL and SQL Server protocols to let a driver log in and run a statement with parameters, answer it with a
/// scripted column and row, and keep the bytes the driver sent.</summary>
unit StandInServers;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs;
{$ENDREGION}

type
  TSocketHandle = NativeUInt;

  { what one execution of a statement carried: a type and a text for each parameter }
  TSentParameters = record
    Types: TArray<Integer>;
    Texts: TArray<string>;
  end;

  { how a server takes the parameters of the statements that contain a text }
  TStatementRule = record
    Part: string;
    { the type it infers for each parameter (PostgreSQL's OID, SQL Server's system type id); 0 = it cannot tell }
    Inferred: TArray<Integer>;
    { PostgreSQL: whether it refuses the parameter when it is told to be numeric }
    RefusesNumeric: TArray<Boolean>;
    { PostgreSQL: whether it refuses the statement for the types in it }
    Refused: Boolean;
    { ... and the state it tells }
    State: string;
  end;

  TStandInServer = class;

  { one accepted connection: Serve returns when the client is gone }
  TStandInSession = class(TThread)
  protected
    FServer: TStandInServer;
    FSocket: TSocketHandle;
    function ReadExactly(ABuffer: Pointer; ACount: Integer): Boolean;
    { ACount bytes; empty when the client is gone }
    function ReadBytes(ACount: Integer): TBytes;
    procedure SendBytes(const ABytes: TBytes);
    procedure Execute; override;
    procedure Serve; virtual; abstract;
  public
    constructor Create(AServer: TStandInServer; ASocket: TSocketHandle);
  end;

  TStandInSessionClass = class of TStandInSession;

  TStandInServer = class(TThread)
  private
    FListener: TSocketHandle;
    FLock: TCriticalSection;
    FMessages: TArray<TBytes>;
    FPort: Integer;
    FSessionClass: TStandInSessionClass;
    FSessions: TArray<TStandInSession>;
    FSent: TSentParameters;
    FRules: TArray<TStatementRule>;
    FEvents: string;
  protected
    procedure Execute; override;
  public
    { the type of the one result column: as the prepared statement tells it, and as its execution does (MySQL's
      MYSQL_TYPE_*, PostgreSQL's OID - the second only) }
    PreparedType: Integer;
    ExecutedType: Integer;
    { the result columns the prepared statement tells of (MySQL): 1, or 0 for a statement that returns nothing }
    ColumnCount: Integer;
    { the table the result column belongs to, '' = an expression; and the decimals of its numeric(12, n), -1 = a numeric
      without a size }
    ColumnTable: string;
    ColumnDecimals: Integer;
    { of PostgreSQL: n of a numeric(12, -n), with ColumnDecimals 0 }
    ColumnRounded: Integer;
    { the digits of the column, 12 }
    ColumnPrecision: Integer;
    { the value of the one row, in the bytes of the protocol; none = no row }
    Row: TBytes;
    constructor Create(ASessionClass: TStandInSessionClass);
    destructor Destroy; override;
    { keeps a message the client sent }
    procedure Keep(const AMessage: TBytes);
    procedure KeepParameters(const ASent: TSentParameters);
    { whether these bytes are somewhere in what was sent }
    function WasSent(const ABytes: TBytes): Boolean;
    procedure Forget;
    { from now on statements with this part have these types; the last rule that fits counts }
    procedure Rule(const APart: string; const AInferred: TArray<Integer>; const ARefusesNumeric: TArray<Boolean> = nil);
    { and those with this one are refused (PostgreSQL) }
    procedure RefuseStatement(const APart: string; const AState: string = '42804');
    function FindRule(const ASql: string; out ARule: TStatementRule): Boolean;
    { what the client asked for since Forget, a letter for each: p = prepare, d = describe, x = execute, s = savepoint,
      r = release, b = back to the savepoint }
    procedure Note(AEvent: Char);
    function Events: string;
    function Sent: TSentParameters;
    { what MySQL calls the length of a DECIMAL: its digits, the point and the sign }
    function MySqlLength: Integer;
    property Port: Integer read FPort;
  end;

  TMySqlSession = class(TStandInSession)
  protected
    procedure Serve; override;
  end;

  TPostgresSession = class(TStandInSession)
  protected
    procedure Serve; override;
  end;

  TSqlServerSession = class(TStandInSession)
  protected
    procedure Serve; override;
  end;

{ a text as MySQL sends it in a row: its length, then its bytes }
function MySqlText(const AText: string): TBytes;
function DoubleBytes(const AValue: Double): TBytes;
function Int64Bytes(AValue: Int64): TBytes;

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
{$ELSE}
{ tests/common, which the build names (-Fi) }
{$I ServerSocket.Linux.inc}
{$ENDIF}
{$ENDREGION}

function MySqlText(const AText: string): TBytes;
begin
  var Bytes := TEncoding.UTF8.GetBytes(AText);
  Result := [Byte(Length(Bytes))] + Bytes;
end;

function DoubleBytes(const AValue: Double): TBytes;
begin
  SetLength(Result, SizeOf(AValue));
  Move(AValue, Result[0], SizeOf(AValue));
end;

function Int64Bytes(AValue: Int64): TBytes;
begin
  SetLength(Result, SizeOf(AValue));
  Move(AValue, Result[0], SizeOf(AValue));
end;

{$REGION 'TStandInSession'}
constructor TStandInSession.Create(AServer: TStandInServer; ASocket: TSocketHandle);
begin
  FServer := AServer;
  FSocket := ASocket;
  inherited Create(False);
end;

function TStandInSession.ReadExactly(ABuffer: Pointer; ACount: Integer): Boolean;
begin
  var Position := 0;
  while Position < ACount do
  begin
    var Received := recv(FSocket, PByte(ABuffer) + Position, ACount - Position, 0);
    if Received <= 0 then
      Exit(False);
    Inc(Position, Received);
  end;
  Result := True;
end;

function TStandInSession.ReadBytes(ACount: Integer): TBytes;
begin
  SetLength(Result, ACount);
  if (ACount > 0) and not ReadExactly(@Result[0], ACount) then
    Result := nil;
end;

procedure TStandInSession.SendBytes(const ABytes: TBytes);
begin
  if Length(ABytes) > 0 then
    send(FSocket, @ABytes[0], Length(ABytes), 0);
end;

procedure TStandInSession.Execute;
begin
  try
    Serve;
  finally
    { the client sees the end; the number stays taken until the server closes it, so nobody shuts down another's }
    shutdown(FSocket, 2);
  end;
end;
{$ENDREGION}

{$REGION 'TStandInServer'}
constructor TStandInServer.Create(ASessionClass: TStandInSessionClass);
var
  Address: TSocketAddress;
begin
  FSessionClass := ASessionClass;
  FLock := TCriticalSection.Create;
  ColumnCount := 1;
  ColumnDecimals := -1;
  ColumnPrecision := 12;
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

destructor TStandInServer.Destroy;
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

procedure TStandInServer.Execute;
begin
  while not Terminated do
  begin
    var Client := accept(FListener, nil, nil);
    if Client = InvalidSocket then
      Break;
    FSessions := FSessions + [FSessionClass.Create(Self, Client)];
  end;
end;

procedure TStandInServer.Keep(const AMessage: TBytes);
begin
  FLock.Enter;
  try
    FMessages := FMessages + [AMessage];
  finally
    FLock.Leave;
  end;
end;

procedure TStandInServer.KeepParameters(const ASent: TSentParameters);
begin
  FLock.Enter;
  try
    FSent := ASent;
  finally
    FLock.Leave;
  end;
end;

function TStandInServer.MySqlLength: Integer;
begin
  Result := ColumnPrecision + 1 + (if ColumnDecimals <> 0 then 1 else 0);
end;

function TStandInServer.Sent: TSentParameters;
begin
  FLock.Enter;
  try
    Result := FSent;
  finally
    FLock.Leave;
  end;
end;

procedure TStandInServer.Forget;
begin
  FLock.Enter;
  try
    FMessages := nil;
    FEvents := '';
    FSent := Default(TSentParameters);
  finally
    FLock.Leave;
  end;
end;

procedure TStandInServer.Rule(const APart: string; const AInferred: TArray<Integer>;
  const ARefusesNumeric: TArray<Boolean>);
begin
  var Added := Default(TStatementRule);
  Added.Part := APart;
  Added.Inferred := AInferred;
  Added.RefusesNumeric := ARefusesNumeric;
  SetLength(Added.RefusesNumeric, Length(AInferred));
  FLock.Enter;
  try
    FRules := FRules + [Added];
  finally
    FLock.Leave;
  end;
end;

procedure TStandInServer.RefuseStatement(const APart, AState: string);
begin
  var Added := Default(TStatementRule);
  Added.Part := APart;
  Added.Refused := True;
  Added.State := AState;
  FLock.Enter;
  try
    FRules := FRules + [Added];
  finally
    FLock.Leave;
  end;
end;

function TStandInServer.FindRule(const ASql: string; out ARule: TStatementRule): Boolean;
begin
  Result := False;
  FLock.Enter;
  try
    for var I := High(FRules) downto 0 do
      if ASql.Contains(FRules[I].Part) then
      begin
        ARule := FRules[I];
        Exit(True);
      end;
  finally
    FLock.Leave;
  end;
end;

procedure TStandInServer.Note(AEvent: Char);
begin
  FLock.Enter;
  try
    FEvents := FEvents + AEvent;
  finally
    FLock.Leave;
  end;
end;

function TStandInServer.Events: string;
begin
  FLock.Enter;
  try
    Result := FEvents;
  finally
    FLock.Leave;
  end;
end;

function TStandInServer.WasSent(const ABytes: TBytes): Boolean;
begin
  Result := False;
  FLock.Enter;
  try
    for var Message in FMessages do
      for var I := 0 to Length(Message) - Length(ABytes) do
        if CompareMem(@Message[I], @ABytes[0], Length(ABytes)) then
          Exit(True);
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

{$REGION 'TMySqlSession'}
{ one MySQL packet: 3-byte length, sequence number, body }
function MySqlPacket(ASequence: Byte; const ABody: TBytes): TBytes;
begin
  Result := [Byte(Length(ABody)), Byte(Length(ABody) shr 8), Byte(Length(ABody) shr 16), ASequence] + ABody;
end;

{ the definition of a column (or of a parameter): its name and type }
function MySqlColumn(const AName: string; AType: Byte; const ATable: string = ''; ADecimals: Byte = 4;
  ALength: Byte = 32): TBytes;
begin
  Result := MySqlText('def') + MySqlText('') + MySqlText(ATable) + MySqlText(ATable) + MySqlText(AName) +
    MySqlText(if ATable <> '' then AName else '') + [$0C, 63, 0, ALength, 0, 0, 0, AType, 0, 0, ADecimals, 0, 0];
end;

{ what an execution carried: the command, the statement, the null map, the types and the values }
function ReadExecution(const ABody: TBytes; AParamCount: Integer): TSentParameters;
begin
  Result := Default(TSentParameters);
  if AParamCount = 0 then
    Exit;

  var NullMap := 10;
  var Position := NullMap + (AParamCount + 7) div 8;
  if ABody[Position] <> 1 then
    Exit;
  Inc(Position);

  SetLength(Result.Types, AParamCount);
  SetLength(Result.Texts, AParamCount);
  for var I := 0 to AParamCount - 1 do
    Result.Types[I] := ABody[Position + I * 2];
  Inc(Position, AParamCount * 2);

  for var I := 0 to AParamCount - 1 do
  begin
    if (ABody[NullMap + I div 8] and (1 shl (I mod 8))) <> 0 then
    begin
      Result.Texts[I] := '(null)';
      Continue;
    end;

    if Result.Types[I] = 5 then
    begin
      var Number: Double;
      Move(ABody[Position], Number, SizeOf(Number));
      Result.Texts[I] := FloatToStrF(Number, ffGeneral, 17, 0, TFormatSettings.Invariant);
      Inc(Position, SizeOf(Number));
    end
    else
    begin
      Result.Texts[I] := TEncoding.UTF8.GetString(ABody, Position + 1, ABody[Position]);
      Inc(Position, 1 + ABody[Position]);
    end;
  end;
end;

procedure TMySqlSession.Serve;
const
  { CLIENT_LONG_PASSWORD, CONNECT_WITH_DB, PROTOCOL_41, TRANSACTIONS, SECURE_CONNECTION; MULTI_STATEMENTS,
    MULTI_RESULTS, PLUGIN_AUTH }
  CapabilitiesLow = $A209;
  CapabilitiesHigh = $000B;
begin
  var OkBody: TBytes := [0, 0, 0, 2, 0, 0, 0];
  var EndBody: TBytes := [$FE, 0, 0, 2, 0];

  { the greeting (HandshakeV10) }
  SendBytes(MySqlPacket(0,
    [10] + TEncoding.ASCII.GetBytes('8.4.0-standin'#0) + [1, 0, 0, 0] + [1, 2, 3, 4, 5, 6, 7, 8, 0] +
    [CapabilitiesLow and $FF, CapabilitiesLow shr 8] + [45, 2, 0] +
    [CapabilitiesHigh and $FF, CapabilitiesHigh shr 8] + [21, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] +
    [9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 0] + TEncoding.ASCII.GetBytes('mysql_native_password'#0)));

  var LoggedIn := False;
  var ParamCount := 0;
  var Limited := False;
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
      { the login: whatever it says, OK }
      LoggedIn := True;
      SendBytes(MySqlPacket(Header[3] + 1, OkBody));
      Continue;
    end;

    var Sequence: Byte := 1;
    var Answer: TBytes := nil;
    case Body[0] of
      { COM_QUIT }
      $01:
        Exit;
      { COM_STMT_CLOSE: no answer }
      $19:
        Continue;
      { COM_STMT_PREPARE }
      $16:
        begin
          var Statement := TEncoding.UTF8.GetString(Body, 1, Size - 1);
          { the driver asks for the version this way when it connects and goes on without it }
          if Statement.Contains('VERSION()') then
          begin
            SendBytes(MySqlPacket(1, [$FF, $0F, $05, Ord('#')] + TEncoding.ASCII.GetBytes('HY000not here')));
            Continue;
          end;

          ParamCount := Statement.CountChar('?');
          Limited := Statement.Contains('limit ?');
          Answer := MySqlPacket(Sequence, [0, 1, 0, 0, 0, FServer.ColumnCount, 0, ParamCount, 0, 0, 0, 0]);
          for var I := 1 to ParamCount do
          begin
            Inc(Sequence);
            Answer := Answer + MySqlPacket(Sequence, MySqlColumn('?', 253));
          end;
          if ParamCount > 0 then
          begin
            Inc(Sequence);
            Answer := Answer + MySqlPacket(Sequence, EndBody);
          end;
          if FServer.ColumnCount > 0 then
          begin
            Inc(Sequence);
            Answer := Answer + MySqlPacket(Sequence, MySqlColumn('answer', FServer.PreparedType, FServer.ColumnTable, if FServer.ColumnDecimals < 0 then 4 else FServer.ColumnDecimals, FServer.MySqlLength));
            Inc(Sequence);
            Answer := Answer + MySqlPacket(Sequence, EndBody);
          end;
          SendBytes(Answer);
        end;
      { COM_STMT_EXECUTE }
      $17:
        begin
          FServer.Keep(Body);
          var Execution := ReadExecution(Body, ParamCount);
          FServer.KeepParameters(Execution);
          { as MySQL 8.4 does: a DECIMAL or a DOUBLE is no argument for LIMIT, a text is }
          var LimitType := if Limited and (ParamCount > 0) then Execution.Types[ParamCount - 1] else 0;
          if (LimitType = 246) or (LimitType = 5) then
          begin
            SendBytes(MySqlPacket(1, [$FF, $BA, $04, Ord('#')] +
              TEncoding.ASCII.GetBytes('HY000Incorrect arguments to mysqld_stmt_execute')));
            Continue;
          end;
          if FServer.ColumnCount = 0 then
          begin
            SendBytes(MySqlPacket(1, OkBody));
            Continue;
          end;

          Answer := MySqlPacket(1, [1]) + MySqlPacket(2, MySqlColumn('answer', FServer.ExecutedType, FServer.ColumnTable, if FServer.ColumnDecimals < 0 then 4 else FServer.ColumnDecimals, FServer.MySqlLength)) +
            MySqlPacket(3, EndBody);
          Sequence := 4;
          if Length(FServer.Row) > 0 then
          begin
            { a binary row: 0, the null map (two bits kept free), the value }
            Answer := Answer + MySqlPacket(Sequence, [0, 0] + FServer.Row);
            Inc(Sequence);
          end;
          SendBytes(Answer + MySqlPacket(Sequence, EndBody));
        end;
    else
      SendBytes(MySqlPacket(1, OkBody));
    end;
  end;
end;
{$ENDREGION}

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
    PostgresMessage('S', TEncoding.ASCII.GetBytes('server_version'#0'18.0'#0)) +
    PostgresMessage('S', TEncoding.ASCII.GetBytes('client_encoding'#0'UTF8'#0)) +
    PostgresMessage('K', BigEndian32(1) + BigEndian32(2)) +
    PostgresMessage('Z', [Ord('I')]));

  { the transaction: I none, T in one, E failed }
  var State: Char := 'I';
  var Types: TArray<Integer> := nil;
  { until Sync the answers are collected; after an error everything up to it is skipped }
  var Answer: TBytes := nil;
  var Failed := False;
  var Fail :=
    procedure(const ASqlState, AMessage: string)
    begin
      Answer := Answer + PostgresMessage('E', TEncoding.ASCII.GetBytes('SERROR'#0'VERROR'#0'C' + ASqlState + #0'M' +
        AMessage + #0#0));
      Failed := True;
      if State = 'T' then
        State := 'E';
    end;

  while True do
  begin
    var Header := ReadBytes(5);
    if Header = nil then
      Exit;
    var Size := ((Integer(Header[2]) shl 16) or (Integer(Header[3]) shl 8) or Header[4]) - 4;
    var Body := ReadBytes(Size);
    if (Size > 0) and (Body = nil) then
      Exit;

    var Kind := AnsiChar(Header[0]);
    if Failed and (Kind <> 'S') and (Kind <> 'X') then
      Continue;
    case Kind of
      'X':
        Exit;
      'Q':
        begin
          var Command := TEncoding.UTF8.GetString(Body, 0, Size - 1).ToUpper;
          if Command.StartsWith('BEGIN') then
            State := 'T'
          else
          if Command.StartsWith('COMMIT') or (Command = 'ROLLBACK') then
            State := 'I'
          else
          if Command.StartsWith('SAVEPOINT') then
            FServer.Note('s')
          else
          if Command.StartsWith('RELEASE') then
            FServer.Note('r')
          else
          if Command.StartsWith('ROLLBACK TO') then
          begin
            FServer.Note('b');
            State := 'T';
          end;
          SendBytes(PostgresMessage('C', TEncoding.ASCII.GetBytes('SET'#0)) + PostgresMessage('Z', [Ord(State)]));
        end;
      { Parse: a name (always none), the statement, the types told }
      'P':
        begin
          FServer.Keep(Body);
          FServer.Note('p');
          var Finish := 1;
          while Body[Finish] <> 0 do
            Inc(Finish);
          var Statement := TEncoding.UTF8.GetString(Body, 1, Finish - 1);
          SetLength(Types, (Integer(Body[Finish + 1]) shl 8) or Body[Finish + 2]);
          for var I := 0 to High(Types) do
            Types[I] := (Integer(Body[Finish + 5 + I * 4]) shl 8) or Body[Finish + 6 + I * 4];

          if State = 'E' then
          begin
            Fail('25P02', 'current transaction is aborted, commands ignored until end of transaction block');
            Continue;
          end;
          var Rule: TStatementRule;
          var Known := FServer.FindRule(Statement, Rule);
          if Known and Rule.Refused then
            Fail(Rule.State, 'column is of type integer but expression is of type money');
          for var I := 0 to High(Types) do
          begin
            if Failed then
              Break;
            if Types[I] <> 0 then
            begin
              if Known and (I <= High(Rule.RefusesNumeric)) and Rule.RefusesNumeric[I] then
                Fail('42883', 'operator does not exist: numeric');
            end
            else
            if Known and (I <= High(Rule.Inferred)) then
            begin
              Types[I] := Rule.Inferred[I];
              if Types[I] = 0 then
                Fail('42725', 'operator is not unique: unknown + unknown');
            end
            else
              Types[I] := 25;
          end;
          if not Failed then
            Answer := Answer + PostgresMessage('1', nil);
        end;
      { Bind: no names, the formats of the parameters, the parameters }
      'B':
        begin
          FServer.Keep(Body);
          var Position := 2;
          Inc(Position, 2 + 2 * ((Integer(Body[Position]) shl 8) or Body[Position + 1]) + 2);
          var Bound := Default(TSentParameters);
          Bound.Types := Copy(Types);
          SetLength(Bound.Texts, Length(Types));
          for var I := 0 to High(Types) do
          begin
            if Body[Position] = $FF then
            begin
              Bound.Texts[I] := '(null)';
              Inc(Position, 4);
              Continue;
            end;
            var TextSize := (Integer(Body[Position + 2]) shl 8) or Body[Position + 3];
            Bound.Texts[I] := TEncoding.UTF8.GetString(Body, Position + 4, TextSize);
            Inc(Position, 4 + TextSize);
            { as PostgreSQL does: 5.0 is no text of an integer either }
            if not Failed and Bound.Texts[I].Contains('.') and ((Types[I] = 23) or (Types[I] = 20)) then
              Fail('22P02', Format('invalid input syntax for type %s: "%s"',
                [if Types[I] = 23 then 'integer' else 'bigint', Bound.Texts[I]]));
          end;
          if not Failed then
          begin
            FServer.KeepParameters(Bound);
            Answer := Answer + PostgresMessage('2', nil);
          end;
        end;
      { Describe: of the statement (its parameters come first) or of the portal }
      'D':
        begin
          if Body[0] = Ord('S') then
          begin
            FServer.Note('d');
            var Parameters: TBytes := [0, Length(Types)];
            for var Number in Types do
              Parameters := Parameters + BigEndian32(Number);
            Answer := Answer + PostgresMessage('t', Parameters);
          end;
          { numeric(12, 2) has the modifier (12 shl 16 or 2) + 4 }
          var Modifier := if FServer.ColumnDecimals < 0 then Integer(-1) else (FServer.ColumnPrecision shl 16) + ((FServer.ColumnDecimals - FServer.ColumnRounded) and $7FF) + 4;
          Answer := Answer + PostgresMessage('T', [0, 1] + TEncoding.ASCII.GetBytes('answer'#0) +
            BigEndian32(if FServer.ColumnTable <> '' then 16384 else 0) + [0, 1] + BigEndian32(FServer.ExecutedType) +
            [$FF, $FF] + BigEndian32(Cardinal(Modifier)) + [0, 0]);
        end;
      'E':
        begin
          FServer.Note('x');
          if Length(FServer.Row) > 0 then
            Answer := Answer + PostgresMessage('D', [0, 1] + BigEndian32(Length(FServer.Row)) + FServer.Row);
          Answer := Answer + PostgresMessage('C', TEncoding.ASCII.GetBytes('SELECT 1'#0));
        end;
      'S':
        begin
          SendBytes(Answer + PostgresMessage('Z', [Ord(State)]));
          Answer := nil;
          Failed := False;
        end;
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

{ the answer to sp_describe_undeclared_parameters: 24 columns, a row for each parameter }
function TdsParameters(const ATypes: TArray<Integer>): TBytes;
const
  { i = a number, n = a name, b = a yes or no }
  Columns: array[0..23] of record Name: string; Kind: Char; end = (
    (Name: 'parameter_ordinal'; Kind: 'i'), (Name: 'name'; Kind: 'n'), (Name: 'suggested_system_type_id'; Kind: 'i'),
    (Name: 'suggested_system_type_name'; Kind: 'n'), (Name: 'suggested_max_length'; Kind: 's'),
    (Name: 'suggested_precision'; Kind: 't'), (Name: 'suggested_scale'; Kind: 't'), (Name: 'suggested_user_type_id'; Kind: 'i'),
    (Name: 'suggested_user_type_database'; Kind: 'n'), (Name: 'suggested_user_type_schema'; Kind: 'n'),
    (Name: 'suggested_user_type_name'; Kind: 'n'), (Name: 'suggested_assembly_qualified_type_name'; Kind: 'n'),
    (Name: 'suggested_xml_collection_id'; Kind: 'i'), (Name: 'suggested_xml_collection_database'; Kind: 'n'),
    (Name: 'suggested_xml_collection_schema'; Kind: 'n'), (Name: 'suggested_xml_collection_name'; Kind: 'n'),
    (Name: 'suggested_is_xml_document'; Kind: 'b'), (Name: 'suggested_is_case_sensitive'; Kind: 'b'),
    (Name: 'suggested_is_fixed_length_clr_type'; Kind: 'b'), (Name: 'suggested_is_input'; Kind: 'b'),
    (Name: 'suggested_is_output'; Kind: 'b'), (Name: 'formal_parameter_name'; Kind: 'n'),
    (Name: 'suggested_tds_type_id'; Kind: 'i'), (Name: 'suggested_tds_length'; Kind: 'i'));

  function TypeName(AType: Integer): string;
  begin
    case AType of
      56: Result := 'int';
      104: Result := 'bit';
      127: Result := 'bigint';
      106: Result := 'decimal(12,2)';
      62: Result := 'float';
    else
      Result := 'nvarchar(40)';
    end;
  end;

  { the type SQL Server's protocol knows it by }
  function WireType(AType: Integer): Integer;
  begin
    case AType of
      56, 127: Result := $26;
      104: Result := $68;
      106: Result := $6A;
      62: Result := $6D;
    else
      Result := $E7;
    end;
  end;

  function SizeOfType(AType: Integer): Integer;
  begin
    case AType of
      56: Result := 4;
      104: Result := 1;
      127, 62: Result := 8;
      106: Result := 9;
    else
      Result := 80;
    end;
  end;

begin
  Result := [$81, Length(Columns), 0];
  for var Column in Columns do
  begin
    var Definition: TBytes := [0, 0, 0, 0, 9, 0];
    case Column.Kind of
      'i': Definition := Definition + [$26, 4];
      's': Definition := Definition + [$26, 2];
      't': Definition := Definition + [$26, 1];
      'b': Definition := Definition + [$68, 1];
    else
      Definition := Definition + [$E7, 0, 2, 9, 4, $D0, 0, $34];
    end;
    Result := Result + Definition + [Length(Column.Name)] + TEncoding.Unicode.GetBytes(Column.Name);
  end;

  for var I := 0 to High(ATypes) do
  begin
    Result := Result + [$D1];
    for var K := 0 to High(Columns) do
    begin
      var Number := 0;
      case K of
        0: Number := I + 1;
        2: Number := ATypes[I];
        4: Number := SizeOfType(ATypes[I]);
        5: Number := if ATypes[I] = 106 then 12 else 0;
        6: Number := if ATypes[I] = 106 then 2 else 0;
        19: Number := 1;
        22: Number := WireType(ATypes[I]);
        23: Number := SizeOfType(ATypes[I]);
      end;
      case Columns[K].Kind of
        'i': Result := Result + [4, Number and $FF, Number shr 8, 0, 0];
        's': Result := Result + [2, Number and $FF, Number shr 8];
        't', 'b': Result := Result + [1, Number];
      else
        var Text := '';
        if K = 1 then
          Text := '@P' + IntToStr(I + 1);
        if K = 3 then
          Text := TypeName(ATypes[I]);
        if Text = '' then
          Result := Result + [$FF, $FF]
        else
          Result := Result + [Length(Text) * 2, 0] + TEncoding.Unicode.GetBytes(Text);
      end;
    end;
  end;
  { done in the procedure, its status, the procedure done }
  Result := Result + [$FF, $11, 0, $C1, 0, Length(ATypes), 0, 0, 0, 0, 0, 0, 0] + [$79, 0, 0, 0, 0] +
    [$FE, 0, 0, $E0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
end;

procedure TSqlServerSession.Serve;
begin
  { the token "done": status 0, no command, no rows }
  var Done: TBytes := [$FD, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  while True do
  begin
    { one message: packets up to the one marked last }
    var Message: TBytes := nil;
    var Header: TBytes;
    repeat
      Header := ReadBytes(8);
      if Header = nil then
        Exit;
      var Size := ((Integer(Header[2]) shl 8) or Header[3]) - 8;
      var Body := ReadBytes(Size);
      if (Size > 0) and (Body = nil) then
        Exit;
      Message := Message + Body;
    until (Header[1] and 1) <> 0;

    case Header[0] of
      { the pre-login: version 15.0.2000, encryption not supported (2), no instance, no thread id, no MARS }
      $12:
        SendBytes(TdsAnswer([0, 0, 26, 0, 6, 1, 0, 32, 0, 1, 2, 0, 33, 0, 1, 3, 0, 34, 0, 0, 4, 0, 34, 0, 1, $FF,
          15, 0, 7, 208, 0, 0, 2, 0, 0]));
      { the login: acknowledged (TDS 7.4, "Microsoft SQL Server" 15.0.2000), the packet size, done }
      $10:
        begin
          var Acknowledge: TBytes := [$AD, 50, 0, 1, $74, 0, 0, 4, 20];
          var ServerVersion: TBytes := [15, 0, 7, 208];
          var PacketSize: TBytes := [$E3, 19, 0, 4, 4];
          var OldSizeLength: TBytes := [4];
          SendBytes(TdsAnswer(
            Acknowledge + TEncoding.Unicode.GetBytes('Microsoft SQL Server') + ServerVersion +
            PacketSize + TEncoding.Unicode.GetBytes('4096') + OldSizeLength + TEncoding.Unicode.GetBytes('4096') +
            Done));
        end;
    else
      FServer.Keep(Message);
      { an odd number of bytes may stand before the text: only what is the same either way is looked for }
      var Statement := TEncoding.Unicode.GetString(Message, 0, Length(Message) and not 1);
      var Shifted := TEncoding.Unicode.GetString(Message, 1, (Length(Message) - 1) and not 1);
      if Statement.Contains('undeclared_parameters') or Shifted.Contains('undeclared_parameters') then
      begin
        FServer.Note('d');
        var Rule: TStatementRule;
        if (FServer.FindRule(Statement, Rule) or FServer.FindRule(Shifted, Rule)) and (Rule.Inferred[0] <> 0) then
        begin
          SendBytes(TdsAnswer(TdsParameters(Rule.Inferred)));
          Continue;
        end;
      end;
      if FServer.ExecutedType = 106 then
      begin
        { one column, numeric(12, n), and one row: 9 bytes, the sign and the digits. An expression is read-only (flags 0x20). }
        var Name := 'answer';
        SendBytes(TdsAnswer([$81, 1, 0, 0, 0, 0, 0, if FServer.ColumnTable <> '' then $09 else $21, 0, $6A, 9, FServer.ColumnPrecision,
          FServer.ColumnDecimals, Length(Name)] + TEncoding.Unicode.GetBytes(Name) + [$D1, 9, 1, 100, 0, 0, 0, 0, 0, 0, 0] +
          [$FD, $10, 0, $C1, 0, 1, 0, 0, 0, 0, 0, 0, 0]));
        Continue;
      end;
      SendBytes(TdsAnswer(Done));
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
