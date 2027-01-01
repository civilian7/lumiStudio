/// <summary>
///   The way to a Firebird server over its own network protocol: no client library is needed. 2.5 and later, with the
///   logins Srp, Srp256, Srp384, Srp512 and Legacy_Auth and the encryption of 3.0 and later.
/// </summary>
unit Data.Sql.Firebird.Wire;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Firebird.Link;
{$ENDREGION}

resourcestring
  SFirebirdConnectFailed = 'Firebird 서버 %s(포트 %d)에 연결할 수 없습니다: %s';
  SFirebirdLost = 'Firebird 서버와 연결이 끊어졌습니다: %s';
  SFirebirdClosed = '서버가 연결을 닫았습니다';
  SFirebirdNoEncryption = '서버와 암호화된 연결을 맺을 수 없어 연결하지 않았습니다. Params 에 encryption=required 가 있습니다';
  SFirebirdLoginPlugin = '서버가 요구하는 로그인 방식 %s 을(를) 지원하지 않습니다';
  SFirebirdProtocol = 'Firebird 서버의 응답을 이해할 수 없습니다(%d)';

/// <summary>A link that talks to the server itself. Its <c>Attach</c> wants a name with a server: <c>host/port:database</c>.</summary>
/// <param name="ARequireEncryption">Refuses a server that does not encrypt, before anything of the password is sent. Without
///   it the connection is encrypted when the server can.</param>
function NewDirectLink(ARequireEncryption: Boolean = False): IFirebirdLink;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.Generics.Collections,
  System.Crypt,
  System.Lang,
  Data.Sql.Firebird.Types,
  Data.Sql.Firebird.Socket,
  Data.Sql.Firebird.Crypto,
  Data.Sql.Firebird.Errors;
{$ENDREGION}

const
  ConnectTimeoutMs = 15000;
  CloseTimeoutMs = 5000;

  { operations of the protocol }
  opConnect = 1;
  opAccept = 3;
  opReject = 4;
  opResponse = 9;
  opAttach = 19;
  opCreate = 20;
  opDetach = 21;
  opTransaction = 29;
  opCommit = 30;
  opRollback = 31;
  opGetSegment = 36;
  opPutSegment = 37;
  opCloseBlob = 39;
  opInfoDatabase = 40;
  opInfoBlob = 43;
  opOpenBlob = 56;
  opCreateBlob = 57;
  opAllocate = 62;
  opExecute = 63;
  opFetch = 65;
  opFetchResponse = 66;
  opFreeStatement = 67;
  opPrepare = 68;
  opInfoSql = 70;
  opDummy = 71;
  opExecute2 = 76;
  opSqlResponse = 78;
  opCancel = 91;
  opContAuth = 92;
  opAcceptData = 94;
  opCrypt = 96;
  opCondAccept = 98;

  closeCursor = 1;
  dropStatement = 2;
  rowEnd = 100;
  segmentEnd = 2;

  gdsStreamEnd = 335544374;
  gdsRejected = 335544421;
  gdsConnectFailed = 335544721;
  gdsReadFailed = 335544726;
  gdsWriteFailed = 335544727;

  { in the order we like them }
  LoginPlugins = 'Srp256,Srp,Srp512,Srp384,Legacy_Auth';

type
  TResponse = record
    Value: UInt32;
    BlobHigh, BlobLow: UInt32;
    Data: TBytes;
  end;

  TRow = record
    Data: TBytes;
    Nulls: TArray<SmallInt>;
  end;

  TWireStatement = class
  public
    { what a row looks like, and a message rows are read into when nobody waits for them }
    Blr: TBytes;
    Spare: TFirebirdMessage;
    BatchRows: Integer;
    HasCursor: Boolean;
    AtEnd: Boolean;
    { rows that came while something else was asked }
    Rows: TQueue<TRow>;
    { an error that came so }
    Failure: EFirebirdError;
    constructor Create;
    destructor Destroy; override;
    procedure Reset;
  end;

  TWireBlob = class
  public
    Data: TBytes;
    Position: Integer;
    AtEnd: Boolean;
  end;

  TDirectLink = class(TInterfacedObject, IFirebirdLink)
  private
    FSocket: TFirebirdSocket;
    FIsLost: Boolean;
    FRequireEncryption: Boolean;
    FProtocol: Integer;
    FDatabase: UInt32;
    FOut: TBytes;
    FOutCount: Integer;
    { answers nobody waits for; they come before the next one }
    FOwed: Integer;
    { the statement whose rows are still coming }
    FFetching: TWireStatement;
    FStatements: TObjectDictionary<UInt32, TWireStatement>;
    FBlobs: TObjectDictionary<UInt32, TWireBlob>;

    FUser: string;
    FPassword: string;
    FSrp: TFirebirdSrp;
    FKey: TBytes;
    FServerKeys: TBytes;

    { what is sent is gathered, and goes with Flush }
    procedure Start(AOperation: Integer);
    procedure Put(AValue: UInt32);
    procedure PutRaw(AData: PByte; ACount: Integer);
    procedure PutBytes(const AData: TBytes);
    procedure PutText(const AText: string);
    procedure PutValues(AMessage: TFirebirdMessage);
    procedure Flush;

    procedure Receive(ATarget: PByte; ACount: Integer);
    function Get: UInt32;
    function GetBytes: TBytes;
    function GetText: string;
    procedure GetValues(AMessage: TFirebirdMessage);
    function GetOperation: Integer;
    function GetResponse: TResponse;
    function ReadError: EFirebirdError;
    procedure Unexpected(AOperation: Integer);
    procedure Settle;
    function Answer: TResponse;
    procedure FinishBatch;
    function ReadRow(AStatement: TWireStatement; AOut: TFirebirdMessage): Boolean;

    procedure SendAuth(const AData: TBytes; const APlugin: string);
    procedure ReplyAuth(const AData: TBytes; const APlugin: string);
    procedure ReadAuth;
    procedure Login(const AFile: string);
    procedure Encrypt;
    function Information(AOperation: Integer; AObject: UInt32; const AItems: TBytes; ASize: Integer): TBytes;
    function StatementOf(AHandle: UInt32): TWireStatement;
  public
    constructor Create(ARequireEncryption: Boolean);
    destructor Destroy; override;
    procedure Attach(const AName: string; const ADpb: TBytes; ACreate: Boolean);
    procedure Detach;
    function DatabaseInfo(const AItems: TBytes): TBytes;
    procedure Cancel(AKind: Integer);
    function StartTransaction(const ATpb: TBytes): UInt32;
    procedure EndTransaction(ATransaction: UInt32; ACommit: Boolean);
    function NewStatement: UInt32;
    procedure Prepare(ATransaction, AStatement: UInt32; const ASql: TBytes; ASqlDialect: Integer);
    function StatementInfo(AStatement: UInt32; const AItems: TBytes): TBytes;
    procedure Execute(ATransaction, AStatement: UInt32; AIn, AOut: TFirebirdMessage);
    function Fetch(AStatement: UInt32; AOut: TFirebirdMessage): Boolean;
    procedure Drop(AStatement: UInt32);
    function CreateBlob(ATransaction: UInt32; out AId: Int64): UInt32;
    function OpenBlob(ATransaction: UInt32; AId: Int64): UInt32;
    function BlobLength(ABlob: UInt32): Int64;
    function ReadBlob(ABlob: UInt32; ATarget: PByte; ASize: Integer): Integer;
    procedure WriteBlob(ABlob: UInt32; ASource: PByte; ASize: Integer);
    procedure CloseBlob(ABlob: UInt32);
  end;

function NewDirectLink(ARequireEncryption: Boolean): IFirebirdLink;
begin
  Result := TDirectLink.Create(ARequireEncryption);
end;

{$REGION 'helpers'}
{$IFNDEF MSWINDOWS}
function GetCurrentProcessId: Integer; cdecl; external 'c' name 'getpid';
{$ENDIF}

function Utf8(const AText: string): TBytes;
begin
  Result := TEncoding.UTF8.GetBytes(AText);
end;

{ a text of the server: in UTF-8, or in the character set of a PC when it is older }
function TextOf(const ABytes: TBytes): string;
begin
  Result := TEncoding.UTF8.GetString(ABytes);
  if Pos(#$FFFD, Result) > 0 then
    Result := TEncoding.ANSI.GetString(ABytes);
end;

{ one item of a parameter block; its length is a byte }
function Item(ATag: Byte; const AData: TBytes): TBytes;
begin
  var Data := Copy(AData, 0, 255);
  Result := TBytes.Create(ATag, Byte(Length(Data))) + Data;
end;

{ a name as the server keeps it: in capitals, but in quotes as it is }
function LoginName(const AName: string): string;
begin
  Result := if (Length(AName) > 2) and AName.StartsWith('"') and AName.EndsWith('"') then
    Copy(AName, 2, Length(AName) - 2).Replace('""', '"') else AName.ToUpper;
end;

{ the layout of a message in the server's language }
function LayoutOf(AMessage: TFirebirdMessage): TBytes;
begin
  if (AMessage = nil) or (AMessage.Vars = nil) then
    Exit(nil);
  var Count := 2 * Length(AMessage.Vars);
  Result := TBytes.Create(5, 2, 4, 0, Byte(Count), Byte(Count shr 8));
  for var Each in AMessage.Vars do
  begin
    var Scale := Byte(Each.Scale);
    var Size: TBytes := [Byte(Each.Length), Byte(Each.Length shr 8)];
    var Charset: TBytes := [Byte(Each.SubType), Byte(Each.SubType shr 8)];
    Result := Result + case Each.SqlType of
      fbText: TBytes.Create(15) + Charset + Size;
      fbVarying: TBytes.Create(38) + Charset + Size;
      fbShort: TBytes.Create(7, Scale);
      fbLong: TBytes.Create(8, Scale);
      fbInt64: TBytes.Create(16, Scale);
      fbInt128: TBytes.Create(26, Scale);
      fbFloat: TBytes.Create(10);
      fbDouble: TBytes.Create(27);
      fbDecFloat16: TBytes.Create(24);
      fbDecFloat34: TBytes.Create(25);
      fbDate: TBytes.Create(12);
      fbTime: TBytes.Create(13);
      fbTimestamp: TBytes.Create(35);
      fbTimeZone: TBytes.Create(28);
      fbTimestampZone: TBytes.Create(29);
      fbTimeZoneEx: TBytes.Create(30);
      fbTimestampZoneEx: TBytes.Create(31);
      fbBlob, fbArray, fbQuad: TBytes.Create(9, 0);
      fbBoolean: TBytes.Create(23);
      else
        { NULL without a type }
        TBytes.Create(14, 0, 0);
    { and whether it is NULL }
    Result := Result + TBytes.Create(7, 0);
  end;
  Result := Result + TBytes.Create(255, 76);
end;

{ the numbers of a value: how many, and of how many bytes in the message. On the wire each has 4 bytes, or 8 or 16 }
procedure NumbersOf(ASqlType: Integer; out ACount, ASize: Integer);
begin
  ACount := 1;
  ASize := 4;
  case ASqlType of
    fbShort: ASize := 2;
    fbInt64, fbDouble, fbDecFloat16: ASize := 8;
    fbInt128, fbDecFloat34: ASize := 16;
    fbTimestamp, fbBlob, fbArray, fbQuad: ACount := 2;
  end;
end;

procedure Reverse(ASource, ATarget: PByte; ACount: Integer); inline;
begin
  for var I := 0 to ACount - 1 do
    ATarget[I] := ASource[ACount - 1 - I];
end;

constructor TWireStatement.Create;
begin
  inherited Create;
  Rows := TQueue<TRow>.Create;
end;

destructor TWireStatement.Destroy;
begin
  Reset;
  Spare.Free;
  Rows.Free;
  inherited;
end;

procedure TWireStatement.Reset;
begin
  Rows.Clear;
  FreeAndNil(Failure);
  AtEnd := False;
end;
{$ENDREGION}

{$REGION 'sending'}
constructor TDirectLink.Create(ARequireEncryption: Boolean);
begin
  inherited Create;
  FRequireEncryption := ARequireEncryption;
  FStatements := TObjectDictionary<UInt32, TWireStatement>.Create([doOwnsValues]);
  FBlobs := TObjectDictionary<UInt32, TWireBlob>.Create([doOwnsValues]);
  SetLength(FOut, 1024);
end;

destructor TDirectLink.Destroy;
begin
  FSocket.Free;
  FSrp.Free;
  FStatements.Free;
  FBlobs.Free;
  inherited;
end;

{ begins a request. Rows that are still coming are read first: the answers keep the order of the questions }
procedure TDirectLink.Start(AOperation: Integer);
begin
  if (FSocket = nil) or FIsLost then
    raise EFirebirdError.Create(gdsReadFailed, '08003', SRes(@SFirebirdLost, [SRes(@SFirebirdClosed)]));
  if FFetching <> nil then
    FinishBatch;
  FOutCount := 0;
  Put(UInt32(AOperation));
end;

procedure TDirectLink.PutRaw(AData: PByte; ACount: Integer);
begin
  var Padded := (ACount + 3) and not 3;
  if FOutCount + Padded > Length(FOut) then
    SetLength(FOut, 2 * (FOutCount + Padded));
  if ACount > 0 then
    Move(AData^, FOut[FOutCount], ACount);
  for var I := ACount to Padded - 1 do
    FOut[FOutCount + I] := 0;
  Inc(FOutCount, Padded);
end;

procedure TDirectLink.Put(AValue: UInt32);
var
  Bytes: array[0..3] of Byte;
begin
  Reverse(@AValue, @Bytes, 4);
  PutRaw(@Bytes, 4);
end;

procedure TDirectLink.PutBytes(const AData: TBytes);
begin
  Put(Length(AData));
  PutRaw(PByte(AData), Length(AData));
end;

procedure TDirectLink.PutText(const AText: string);
begin
  PutBytes(Utf8(AText));
end;

procedure TDirectLink.PutValues(AMessage: TFirebirdMessage);
var
  Wire: array[0..15] of Byte;
begin
  if FProtocol >= 13 then
  begin
    { a bit for each NULL, whose value is left out }
    var Bits: TBytes;
    SetLength(Bits, (Length(AMessage.Vars) + 7) div 8);
    FillChar(Bits[0], Length(Bits), 0);
    for var I := 0 to High(AMessage.Vars) do
      if AMessage.Nulls[I] < 0 then
        Bits[I div 8] := Bits[I div 8] or (1 shl (I mod 8));
    PutRaw(PByte(Bits), Length(Bits));
  end;

  for var I := 0 to High(AMessage.Vars) do
  begin
    var IsNull := AMessage.Nulls[I] < 0;
    if IsNull and (FProtocol >= 13) then
      Continue;
    var Each := AMessage.Vars[I];
    var Source := AMessage.At(I);
    case Each.SqlType of
      fbText: PutRaw(Source, Each.Length);
      fbVarying:
      begin
        var Count := if IsNull then 0 else PWord(Source)^;
        Put(Count);
        PutRaw(Source + 2, Count);
      end;
      fbBoolean: PutRaw(Source, 1);
      fbNull: ;
      fbTimeZone, fbTimeZoneEx, fbTimestampZone, fbTimestampZoneEx:
      begin
        { one or two numbers of 4 bytes, then one or two of 2 }
        var Longs := if (Each.SqlType = fbTimeZone) or (Each.SqlType = fbTimeZoneEx) then 1 else 2;
        for var J := 0 to Longs - 1 do
          Put(PUInt32(Source + 4 * J)^);
        Put(PWord(Source + 4 * Longs)^);
        if (Each.SqlType = fbTimeZoneEx) or (Each.SqlType = fbTimestampZoneEx) then
          Put(UInt32(Integer(PSmallInt(Source + 4 * Longs + 2)^)));
      end;
    else
      var Count, Size: Integer;
      NumbersOf(Each.SqlType, Count, Size);
      for var J := 0 to Count - 1 do
        if Size = 2 then
          Put(UInt32(Integer(PSmallInt(Source)^)))
        else
        begin
          Reverse(Source + Size * J, @Wire, Size);
          PutRaw(@Wire, Size);
        end;
    end;
    if FProtocol < 13 then
      Put(if IsNull then $FFFFFFFF else 0);
  end;
end;

procedure TDirectLink.Flush;
begin
  try
    FSocket.Send(FOut, FOutCount);
  except
    on E: EFirebirdSocketError do
    begin
      FIsLost := True;
      raise EFirebirdError.Create(gdsWriteFailed, '08006', SRes(@SFirebirdLost, [E.Message]));
    end;
  end;
end;
{$ENDREGION}

{$REGION 'receiving'}
procedure TDirectLink.Receive(ATarget: PByte; ACount: Integer);
begin
  try
    FSocket.Read(ATarget, ACount);
  except
    on E: EFirebirdSocketError do
    begin
      FIsLost := True;
      raise EFirebirdError.Create(gdsReadFailed, '08006',
        SRes(@SFirebirdLost, [if E.Message = '' then SRes(@SFirebirdClosed) else E.Message]));
    end;
  end;
end;

function TDirectLink.Get: UInt32;
var
  Bytes: array[0..3] of Byte;
begin
  Receive(@Bytes, 4);
  Result := (UInt32(Bytes[0]) shl 24) or (UInt32(Bytes[1]) shl 16) or (UInt32(Bytes[2]) shl 8) or Bytes[3];
end;

function TDirectLink.GetBytes: TBytes;
const
  { nothing the driver asks for is near it: a server that says more talks nonsense }
  Limit = 64 * 1024 * 1024;
var
  Filler: UInt32;
begin
  var Count := Get;
  if Count > Limit then
    Unexpected(Integer(Count));
  Result := nil;
  SetLength(Result, Count);
  Receive(PByte(Result), Count);
  Receive(@Filler, (4 - Count and 3) and 3);
end;

function TDirectLink.GetText: string;
begin
  Result := TextOf(GetBytes);
end;

procedure TDirectLink.Unexpected(AOperation: Integer);
begin
  { what follows cannot be told from garbage }
  FIsLost := True;
  raise EFirebirdError.Create(gdsReadFailed, '08P01', SRes(@SFirebirdProtocol, [AOperation]));
end;

procedure TDirectLink.GetValues(AMessage: TFirebirdMessage);
var
  Wire: array[0..15] of Byte;
  Bits: array[0..8191] of Byte;
  Filler: UInt32;
begin
  if FProtocol >= 13 then
    Receive(@Bits, (Length(AMessage.Vars) + 31) div 32 * 4);

  for var I := 0 to High(AMessage.Vars) do
  begin
    if FProtocol >= 13 then
    begin
      AMessage.Nulls[I] := if (Bits[I div 8] shr (I mod 8)) and 1 <> 0 then -1 else 0;
      if AMessage.Nulls[I] < 0 then
        Continue;
    end;
    var Each: ^TFirebirdVar := @AMessage.Vars[I];
    var Target := AMessage.At(I);
    case Each.SqlType of
      fbText:
      begin
        Receive(Target, Each.Length);
        Receive(@Filler, (4 - Each.Length and 3) and 3);
      end;
      fbVarying:
      begin
        var Count := Get;
        if Count > UInt32(Each.Length) then
          Unexpected(Integer(Count));
        PWord(Target)^ := Count;
        Receive(Target + 2, Count);
        Receive(@Filler, (4 - Count and 3) and 3);
      end;
      fbBoolean:
      begin
        Receive(@Wire, 4);
        Target^ := Wire[0];
      end;
      fbNull: ;
      fbTimeZone, fbTimeZoneEx, fbTimestampZone, fbTimestampZoneEx:
      begin
        var Longs := if (Each.SqlType = fbTimeZone) or (Each.SqlType = fbTimeZoneEx) then 1 else 2;
        for var J := 0 to Longs - 1 do
          PUInt32(Target + 4 * J)^ := Get;
        PWord(Target + 4 * Longs)^ := Word(Get and $FFFF);
        if (Each.SqlType = fbTimeZoneEx) or (Each.SqlType = fbTimestampZoneEx) then
          PWord(Target + 4 * Longs + 2)^ := Word(Get and $FFFF);
      end;
    else
      var Count, Size: Integer;
      NumbersOf(Each.SqlType, Count, Size);
      for var J := 0 to Count - 1 do
        if Size = 2 then
          PWord(Target)^ := Word(Get and $FFFF)
        else
        begin
          Receive(@Wire, Size);
          Reverse(@Wire, Target + Size * J, Size);
        end;
    end;
    if FProtocol < 13 then
      AMessage.Nulls[I] := if Get <> 0 then -1 else 0;
  end;
end;

function TDirectLink.GetOperation: Integer;
begin
  repeat
    Result := Integer(Get);
  until Result <> opDummy;
end;

{ the status of an answer: nil when it is good. The caller frees or raises it }
function TDirectLink.ReadError: EFirebirdError;
const
  argEnd = 0;
  argGds = 1;
  argText = 2;
  argInterpreted = 5;
  argWarning = 18;
  argSqlState = 19;
begin
  var First := 0;
  var Code := 0;
  var Arguments: TArray<string> := nil;
  var Text := '';
  var State := '';
  var Found := '';
  var IsWarning := False;

  var AddLine: TProc<string> :=
    procedure(ALine: string)
    begin
      if ALine.Trim <> '' then
        Text := Text + (if Text = '' then '' else sLineBreak) + ALine.Trim;
    end;
  var EndOne: TProc :=
    procedure
    begin
      if Code = 0 then
        Exit;
      AddLine(FirebirdErrorText(Code, Arguments));
      { the first state that says something }
      var Own := FirebirdSqlState(Code);
      if (Found = '') or ((Found = 'HY000') or (Found = '42000')) and (Own <> 'HY000') and (Own <> '42000') then
        Found := Own;
      Code := 0;
      Arguments := nil;
    end;

  while True do
  begin
    var Kind := Get;
    case Kind of
      argEnd: Break;
      argGds:
      begin
        var Next := Integer(Get);
        if (Next = 0) or IsWarning then
          Continue;
        EndOne();
        Code := Next;
        if First = 0 then
          First := Next;
      end;
      argText, argInterpreted, argSqlState:
      begin
        var Value := GetText;
        if IsWarning then
          Continue;
        if Kind = argSqlState then
          State := Value
        else
        if Kind = argInterpreted then
        begin
          EndOne();
          AddLine(Value);
        end
        else
          Arguments := Arguments + [Value];
      end;
      argWarning:
      begin
        Get;
        IsWarning := True;
      end;
    else
      var Value := Integer(Get);
      if not IsWarning then
        Arguments := Arguments + [IntToStr(Value)];
    end;
  end;
  EndOne();
  Result := if First = 0 then nil else EFirebirdError.Create(First, if State <> '' then State else Found, Text);
end;

{ what follows the operation code of a response }
function TDirectLink.GetResponse: TResponse;
begin
  Result.Value := Get;
  Result.BlobHigh := Get;
  Result.BlobLow := Get;
  Result.Data := GetBytes;
  var Error := ReadError;
  if Error <> nil then
    raise Error;
end;

{ reads the answers nobody waited for }
procedure TDirectLink.Settle;
begin
  while FOwed > 0 do
  begin
    Dec(FOwed);
    var Operation := GetOperation;
    if Operation <> opResponse then
      Unexpected(Operation);
    Get;
    Get;
    Get;
    GetBytes;
    ReadError.Free;
  end;
end;

{ sends what was gathered and waits for the answer }
function TDirectLink.Answer: TResponse;
begin
  Flush;
  Settle;
  var Operation := GetOperation;
  if Operation <> opResponse then
    Unexpected(Operation);
  Result := GetResponse;
end;

{ one row of the batch that is coming. False: the batch has ended; AtEnd tells whether the rows have too }
function TDirectLink.ReadRow(AStatement: TWireStatement; AOut: TFirebirdMessage): Boolean;
begin
  Settle;
  var Operation := GetOperation;
  if Operation = opResponse then
  begin
    FFetching := nil;
    AStatement.AtEnd := True;
    GetResponse;
    Exit(False);
  end;
  if Operation <> opFetchResponse then
    Unexpected(Operation);
  var Status := Get;
  Result := Get <> 0;
  if Result then
    GetValues(AOut)
  else
  begin
    FFetching := nil;
    AStatement.AtEnd := Status = rowEnd;
  end;
end;

{ puts the rows that are still coming aside }
procedure TDirectLink.FinishBatch;
begin
  var Statement := FFetching;
  try
    while ReadRow(Statement, Statement.Spare) do
    begin
      var Row: TRow;
      Row.Data := Copy(Statement.Spare.Data);
      Row.Nulls := Copy(Statement.Spare.Nulls);
      Statement.Rows.Enqueue(Row);
    end;
  except
    on E: EFirebirdError do
    begin
      if FIsLost then
        raise;
      { it belongs to the statement whose rows these are }
      Statement.Failure := EFirebirdError.Create(E.GdsCode, E.SqlState, E.Message);
    end;
  end;
end;
{$ENDREGION}

{$REGION 'login'}
function HashOfPlugin(const APlugin: string; out AAlgo: THashAlgo): Boolean;
begin
  Result := True;
  case APlugin of
    'Srp': AAlgo := haSHA1;
    'Srp256': AAlgo := haSHA256;
    'Srp384': AAlgo := haSHA384;
    'Srp512': AAlgo := haSHA512;
  else
    Result := False;
  end;
end;

procedure TDirectLink.SendAuth(const AData: TBytes; const APlugin: string);
begin
  Start(opContAuth);
  PutBytes(AData);
  PutText(APlugin);
  PutText(LoginPlugins);
  PutBytes(nil);
  Flush;
end;

{ our part of the login with the plugin the server chose }
procedure TDirectLink.ReplyAuth(const AData: TBytes; const APlugin: string);
var
  Algo: THashAlgo;
  Proof: string;
begin
  if APlugin = 'Legacy_Auth' then
  begin
    { it leaves no key to encrypt with }
    if FRequireEncryption then
      raise EFirebirdError.Create(gdsRejected, '08004', SRes(@SFirebirdNoEncryption));
    SendAuth(Utf8(FirebirdLegacyHash(FPassword)), APlugin);
    Exit;
  end;
  if not HashOfPlugin(APlugin, Algo) then
    raise EFirebirdError.Create(gdsRejected, '28000', SRes(@SFirebirdLoginPlugin, [APlugin]));
  if AData = nil then
  begin
    SendAuth(Utf8(FSrp.PublicText), APlugin);
    Exit;
  end;

  { the salt and the server's number, each after its length }
  var SaltSize := Integer(FirebirdInteger(AData, 0, 2)) and $FFFF;
  var NumberSize := Integer(FirebirdInteger(AData, 2 + SaltSize, 2)) and $FFFF;
  if (4 + SaltSize + NumberSize > Length(AData)) or not FSrp.Prove(FUser, FPassword, Copy(AData, 2, SaltSize),
    TEncoding.ASCII.GetString(AData, 4 + SaltSize, NumberSize), Algo, FKey, Proof) then
    Unexpected(opContAuth);
  SendAuth(Utf8(Proof), APlugin);
end;

{ the rest of an opContAuth of the server, and the answer }
procedure TDirectLink.ReadAuth;
begin
  var Data := GetBytes;
  var Plugin := GetText;
  GetBytes;
  var Keys := GetBytes;
  if Keys <> nil then
    FServerKeys := Keys;
  ReplyAuth(Data, Plugin);
end;

procedure TDirectLink.Encrypt;
const
  tagPlugins = 1;
  tagPluginData = 3;
begin
  var Names := '';
  var Wide, Narrow: TBytes;
  var Position := 0;
  while Position + 1 < Length(FServerKeys) do
  begin
    var Value := Copy(FServerKeys, Position + 2, FServerKeys[Position + 1]);
    case FServerKeys[Position] of
      tagPlugins: Names := TextOf(Value).Replace(',', ' ');
      tagPluginData:
      begin
        { the name, a zero, what it begins with }
        var Zero := 0;
        while (Zero < Length(Value)) and (Value[Zero] <> 0) do
          Inc(Zero);
        var Nonce := Copy(Value, Zero + 1, 16);
        case TEncoding.ASCII.GetString(Value, 0, Zero) of
          'ChaCha64': if Length(Nonce) = 8 then Wide := Nonce;
          'ChaCha': if Length(Nonce) = 16 then Narrow := Nonce;
        end;
      end;
    end;
    Inc(Position, 2 + FServerKeys[Position + 1]);
  end;

  var Offered := Names.Split([' ']);
  var Chosen := '';
  for var Each in Offered do
    if (Chosen = '') and ((Each = 'ChaCha64') and (Wide <> nil) or (Each = 'ChaCha') and (Narrow <> nil) or (Each = 'Arc4')) then
      Chosen := Each;
  if (FKey = nil) or (Chosen = '') then
  begin
    if FRequireEncryption then
      raise EFirebirdError.Create(gdsRejected, '08004', SRes(@SFirebirdNoEncryption));
    Exit;
  end;

  Start(opCrypt);
  PutText(Chosen);
  PutText('Symmetric');
  Flush;
  { the answer is encrypted already }
  case Chosen of
    'ChaCha64': FSocket.Encrypt(TFirebirdChaCha.Create(FKey, Wide), TFirebirdChaCha.Create(FKey, Wide));
    'ChaCha': FSocket.Encrypt(TFirebirdChaCha.Create(FKey, Narrow), TFirebirdChaCha.Create(FKey, Narrow));
  else
    FSocket.Encrypt(TFirebirdArc4.Create(FKey), TFirebirdArc4.Create(FKey));
  end;
  var Operation := GetOperation;
  if Operation <> opResponse then
    Unexpected(Operation);
  GetResponse;
end;

procedure TDirectLink.Login(const AFile: string);
const
  { what a server of a version speaks; from 11 on with the highest bit }
  Protocols: array[0..6] of UInt32 = (10, $800C, $800D, $800F, $8010, $8011, $8012);
  Generic = 1;
  { an answer to every request, at once }
  PlainType = 3;
  cnctUser = 1;
  cnctHost = 4;
  cnctVerification = 6;
  cnctData = 7;
  cnctPlugin = 8;
  cnctLogin = 9;
  cnctPlugins = 10;
  cnctCrypt = 11;
  { more than any login takes }
  MaxSteps = 12;
begin
  FSrp := TFirebirdSrp.Create;
  var Id := Item(cnctLogin, Utf8(FUser)) + Item(cnctPlugin, Utf8('Srp256')) + Item(cnctPlugins, Utf8(LoginPlugins));
  var Number := Utf8(FSrp.PublicText);
  for var I := 0 to (Length(Number) - 1) div 254 do
    Id := Id + Item(cnctData, TBytes.Create(Byte(I)) + Copy(Number, 254 * I, 254));
  { what MON$ATTACHMENTS lists }
  {$IFDEF MSWINDOWS}
  var UserName := GetEnvironmentVariable('USERNAME');
  var HostName := GetEnvironmentVariable('COMPUTERNAME');
  {$ELSE}
  var UserName := GetEnvironmentVariable('USER');
  var HostName := GetEnvironmentVariable('HOSTNAME');
  {$ENDIF}
  Id := Id + Item(cnctCrypt, [if FRequireEncryption then 2 else 1, 0, 0, 0]) + Item(cnctUser, Utf8(UserName)) +
    Item(cnctHost, Utf8(HostName)) + Item(cnctVerification, nil);

  Start(opConnect);
  Put(opAttach);
  Put(3);
  Put(Generic);
  PutText(AFile);
  Put(Length(Protocols));
  PutBytes(Id);
  for var I := 0 to High(Protocols) do
  begin
    Put(if Protocols[I] > $7FFF then Protocols[I] or $FFFF0000 else Protocols[I]);
    Put(Generic);
    Put(0);
    Put(PlainType);
    Put(2 * (I + 1));
  end;
  Flush;

  var Operation := GetOperation;
  case Operation of
    opResponse: GetResponse;
    opReject: raise EFirebirdError.Create(gdsRejected, '08004', FirebirdErrorText(gdsRejected, nil));
  end;
  if (Operation <> opAccept) and (Operation <> opAcceptData) and (Operation <> opCondAccept) then
    Unexpected(Operation);
  FProtocol := Get and $7FFF;
  Get;
  Get;
  var Data, Plugin: TBytes;
  var IsDone := False;
  if Operation <> opAccept then
  begin
    Data := GetBytes;
    Plugin := GetBytes;
    IsDone := Get <> 0;
    FServerKeys := GetBytes;
  end;
  if (Operation <> opCondAccept) and not IsDone then
  begin
    { a server without encryption: the login comes when the database is opened }
    if FRequireEncryption then
      raise EFirebirdError.Create(gdsRejected, '08004', SRes(@SFirebirdNoEncryption));
    Exit;
  end;

  if not IsDone then
    ReplyAuth(Data, TextOf(Plugin));
  var Steps := 0;
  while not IsDone do
  begin
    Inc(Steps);
    Operation := GetOperation;
    if (Operation = opContAuth) and (Steps < MaxSteps) then
      ReadAuth
    else
    if Operation = opResponse then
    begin
      var Response := GetResponse;
      if Response.Data <> nil then
        FServerKeys := Response.Data;
      IsDone := True;
    end
    else
      Unexpected(Operation);
  end;
  Encrypt;
end;

{ the block in its second version, which has room for the public number: lengths take four bytes }
function WithLogin(const ADpb: TBytes; const APublic: string): TBytes;
const
  dpbVersion2 = 2;
  dpbAuthData = 84;
  dpbAuthPlugins = 85;
  dpbAuthPlugin = 86;

  function Long(ATag: Byte; const AData: TBytes): TBytes;
  begin
    Result := TBytes.Create(ATag, Byte(Length(AData)), Byte(Length(AData) shr 8), 0, 0) + AData;
  end;

begin
  Result := [dpbVersion2];
  var Position := 1;
  while Position + 1 < Length(ADpb) do
  begin
    Result := Result + Long(ADpb[Position], Copy(ADpb, Position + 2, ADpb[Position + 1]));
    Inc(Position, 2 + ADpb[Position + 1]);
  end;
  Result := Result + Long(dpbAuthData, Utf8(APublic)) + Long(dpbAuthPlugins, Utf8(LoginPlugins)) + Long(dpbAuthPlugin, Utf8('Srp256'));
end;

procedure TDirectLink.Attach(const AName: string; const ADpb: TBytes; ACreate: Boolean);
const
  dpbUser = 28;
  dpbPassword = 29;
  dpbPasswordHash = 30;
  dpbProcessId = 71;
  dpbProcessName = 74;
  MaxSteps = 12;
begin
  { host:database, host/port:database; an IPv6 address stands in brackets }
  var Start_ := if AName.StartsWith('[') then Pos(']', AName) else 1;
  var Colon := Pos(':', AName, Start_);
  var Host := Copy(AName, 1, Colon - 1);
  var Port := FirebirdDefaultPort;
  var Slash := Pos('/', Host);
  if Slash > 0 then
  begin
    Port := StrToIntDef(Copy(Host, Slash + 1, MaxInt), Port);
    Host := Copy(Host, 1, Slash - 1);
  end;
  var FileName := Copy(AName, Colon + 1, MaxInt);

  { the login is for us; the rest goes to the server }
  var Dpb := Copy(ADpb, 0, 1);
  var HasName := False;
  var Position := 1;
  while Position + 1 < Length(ADpb) do
  begin
    var Size := ADpb[Position + 1];
    case ADpb[Position] of
      dpbUser: FUser := LoginName(TextOf(Copy(ADpb, Position + 2, Size)));
      dpbPassword: FPassword := TextOf(Copy(ADpb, Position + 2, Size));
    else
      HasName := HasName or (ADpb[Position] = dpbProcessName);
      Dpb := Dpb + Copy(ADpb, Position, 2 + Size);
    end;
    Inc(Position, 2 + Size);
  end;
  var Process := UInt32(GetCurrentProcessId);
  Dpb := Dpb + Item(dpbUser, Utf8(FUser)) +
    Item(dpbProcessId, [Byte(Process), Byte(Process shr 8), Byte(Process shr 16), Byte(Process shr 24)]);
  if not HasName then
    Dpb := Dpb + Item(dpbProcessName, Utf8(Copy(ExtractFileName(ParamStr(0)), 1, 60)));

  FreeAndNil(FSocket);
  FreeAndNil(FSrp);
  FIsLost := False;
  FOwed := 0;
  FFetching := nil;
  FKey := nil;
  FServerKeys := nil;
  try
    FSocket := TFirebirdSocket.Create(Host, Port, ConnectTimeoutMs);
  except
    on E: EFirebirdSocketError do
      raise EFirebirdError.Create(gdsConnectFailed, '08001', SRes(@SFirebirdConnectFailed, [Host, Port, E.Message]));
  end;

  try
    try
      Login(FileName);
      { the plain login of 2.5: the hash in place of the password }
      if FProtocol < 13 then
        Dpb := Dpb + Item(dpbPasswordHash, Utf8(FirebirdLegacyHash(FPassword)))
      else
      if FKey = nil then
        Dpb := WithLogin(Dpb, FSrp.PublicText);
      { a server may have much to do before it has a database open }
      FSocket.SetReadLimit(0);
      Start(if ACreate then opCreate else opAttach);
      Put(0);
      PutText(FileName);
      PutBytes(Dpb);
      Flush;
      var Steps := 0;
      while True do
      begin
        var Operation := GetOperation;
        if Operation = opResponse then
          Break;
        Inc(Steps);
        if (Operation <> opContAuth) or (Steps > MaxSteps) then
          Unexpected(Operation);
        ReadAuth;
      end;
      FDatabase := GetResponse.Value;
    except
      { a server that refused us has nothing more to hear }
      FIsLost := True;
      FSocket.Cut;
      raise;
    end;
  finally
    FPassword := '';
    FreeAndNil(FSrp);
  end;
end;
{$ENDREGION}

{$REGION 'the database and transactions'}
procedure TDirectLink.Detach;
begin
  if (FSocket = nil) or FIsLost then
    Exit;
  try
    FSocket.SetReadLimit(CloseTimeoutMs);
    Start(opDetach);
    Put(FDatabase);
    Answer;
  finally
    { the object stays: another thread may just be about to cancel }
    FIsLost := True;
    FSocket.Cut;
  end;
end;

function TDirectLink.Information(AOperation: Integer; AObject: UInt32; const AItems: TBytes; ASize: Integer): TBytes;
begin
  Start(AOperation);
  Put(AObject);
  Put(0);
  PutBytes(AItems);
  Put(ASize);
  { zeros behind it, as the buffer of the client library has }
  Result := Answer.Data;
  SetLength(Result, Length(Result) + 16);
end;

function TDirectLink.DatabaseInfo(const AItems: TBytes): TBytes;
begin
  Result := Information(opInfoDatabase, FDatabase, AItems, 1024);
end;

procedure TDirectLink.Cancel(AKind: Integer);
var
  Wire: TBytes;
begin
  if (FSocket = nil) or FIsLost then
    Exit;
  if AKind = fbCancelAbort then
  begin
    FSocket.Cut;
    Exit;
  end;
  { 2.0 and older cannot }
  if FProtocol < 12 then
    Exit;
  { there is no answer. Not with Start: this may be another thread }
  Wire := TBytes.Create(0, 0, 0, opCancel, 0, 0, 0, Byte(AKind));
  try
    FSocket.Send(Wire, Length(Wire));
  except
    on E: EFirebirdSocketError do
      raise EFirebirdError.Create(gdsWriteFailed, '08006', SRes(@SFirebirdLost, [E.Message]));
  end;
end;

function TDirectLink.StartTransaction(const ATpb: TBytes): UInt32;
begin
  Start(opTransaction);
  Put(FDatabase);
  PutBytes(ATpb);
  Result := Answer.Value;
end;

procedure TDirectLink.EndTransaction(ATransaction: UInt32; ACommit: Boolean);
begin
  Start(if ACommit then opCommit else opRollback);
  Put(ATransaction);
  Answer;
end;
{$ENDREGION}

{$REGION 'statements'}
function TDirectLink.StatementOf(AHandle: UInt32): TWireStatement;
begin
  if not FStatements.TryGetValue(AHandle, Result) then
  begin
    Result := TWireStatement.Create;
    FStatements.Add(AHandle, Result);
  end;
end;

function TDirectLink.NewStatement: UInt32;
begin
  Start(opAllocate);
  Put(FDatabase);
  Result := Answer.Value;
  { a number the server uses again }
  FStatements.Remove(Result);
end;

procedure TDirectLink.Prepare(ATransaction, AStatement: UInt32; const ASql: TBytes; ASqlDialect: Integer);
begin
  Start(opPrepare);
  Put(ATransaction);
  Put(AStatement);
  Put(ASqlDialect);
  PutBytes(ASql);
  PutBytes(nil);
  Put(0);
  Answer;
end;

function TDirectLink.StatementInfo(AStatement: UInt32; const AItems: TBytes): TBytes;
begin
  Result := Information(opInfoSql, AStatement, AItems, High(Word));
end;

procedure TDirectLink.Execute(ATransaction, AStatement: UInt32; AIn, AOut: TFirebirdMessage);
begin
  var Statement := StatementOf(AStatement);
  if Statement.HasCursor then
  begin
    { it is run again }
    Start(opFreeStatement);
    Put(AStatement);
    Put(closeCursor);
    Flush;
    Inc(FOwed);
    Statement.HasCursor := False;
  end;

  Start(if AOut = nil then opExecute else opExecute2);
  Statement.Reset;
  Put(AStatement);
  Put(ATransaction);
  PutBytes(LayoutOf(AIn));
  Put(0);
  var HasValues := (AIn <> nil) and (AIn.Vars <> nil);
  Put(Ord(HasValues));
  if HasValues then
    PutValues(AIn);
  if AOut <> nil then
  begin
    PutBytes(LayoutOf(AOut));
    Put(0);
  end;
  { no time limit of the server's: the driver has its own; no scrolling }
  if FProtocol >= 16 then
    Put(0);
  if FProtocol >= 18 then
    Put(0);
  if AOut = nil then
  begin
    Answer;
    Exit;
  end;

  Flush;
  Settle;
  var HasRow := False;
  var Operation := GetOperation;
  if Operation = opSqlResponse then
  begin
    HasRow := Get <> 0;
    if HasRow then
      GetValues(AOut);
    Operation := GetOperation;
  end;
  if Operation <> opResponse then
    Unexpected(Operation);
  GetResponse;
  if not HasRow then
    raise EFirebirdError.Create(gdsStreamEnd, '02000', FirebirdErrorText(gdsStreamEnd, nil));
end;

function TDirectLink.Fetch(AStatement: UInt32; AOut: TFirebirdMessage): Boolean;
const
  BatchBytes = 256 * 1024;
  MaxRows = 1000;
begin
  var Statement := StatementOf(AStatement);
  while True do
  begin
    if Statement.Rows.Count > 0 then
    begin
      var Row := Statement.Rows.Dequeue;
      Move(Row.Data[0], AOut.Data[0], Length(Row.Data));
      for var I := 0 to High(Row.Nulls) do
        AOut.Nulls[I] := Row.Nulls[I];
      Exit(True);
    end;
    if Statement.Failure <> nil then
    begin
      var Failure := Statement.Failure;
      Statement.Failure := nil;
      raise Failure;
    end;
    if Statement.AtEnd then
      Exit(False);
    if FFetching = Statement then
    begin
      if ReadRow(Statement, AOut) then
        Exit(True);
      Continue;
    end;

    if Statement.Spare = nil then
    begin
      Statement.Spare := TFirebirdMessage.Create;
      Statement.Spare.Vars := Copy(AOut.Vars);
      Statement.Spare.Arrange;
      Statement.Blr := LayoutOf(AOut);
      Statement.BatchRows := BatchBytes div Length(AOut.Data);
      if Statement.BatchRows > MaxRows then
        Statement.BatchRows := MaxRows
      else
      if Statement.BatchRows < 1 then
        Statement.BatchRows := 1;
    end;
    Start(opFetch);
    Put(AStatement);
    PutBytes(Statement.Blr);
    Put(0);
    Put(Statement.BatchRows);
    Flush;
    Statement.HasCursor := True;
    FFetching := Statement;
  end;
end;

procedure TDirectLink.Drop(AStatement: UInt32);
begin
  if (FSocket = nil) or FIsLost then
    Exit;
  Start(opFreeStatement);
  Put(AStatement);
  Put(dropStatement);
  Flush;
  Inc(FOwed);
  FStatements.Remove(AStatement);
end;
{$ENDREGION}

{$REGION 'blobs'}
{ a blob id lies in memory as two numbers, the high one first }
function TDirectLink.CreateBlob(ATransaction: UInt32; out AId: Int64): UInt32;
begin
  Start(opCreateBlob);
  PutBytes(nil);
  Put(ATransaction);
  Put(0);
  Put(0);
  var Response := Answer;
  AId := Int64((UInt64(Response.BlobLow) shl 32) or Response.BlobHigh);
  Result := Response.Value;
end;

function TDirectLink.OpenBlob(ATransaction: UInt32; AId: Int64): UInt32;
begin
  Start(opOpenBlob);
  PutBytes(nil);
  Put(ATransaction);
  Put(UInt32(AId and $FFFFFFFF));
  Put(UInt32((UInt64(AId) shr 32) and $FFFFFFFF));
  Result := Answer.Value;
  FBlobs.AddOrSetValue(Result, TWireBlob.Create);
end;

function TDirectLink.BlobLength(ABlob: UInt32): Int64;
const
  TotalLength = 6;
begin
  var Info := Information(opInfoBlob, ABlob, [TotalLength], 32);
  Result := if Info[0] = TotalLength then FirebirdInteger(Info, 3, FirebirdInteger(Info, 1, 2)) else 0;
end;

function TDirectLink.ReadBlob(ABlob: UInt32; ATarget: PByte; ASize: Integer): Integer;
begin
  var Blob: TWireBlob;
  if not FBlobs.TryGetValue(ABlob, Blob) or (ASize <= 0) then
    Exit(0);
  while Blob.Position = Length(Blob.Data) do
  begin
    if Blob.AtEnd then
      Exit(0);
    Start(opGetSegment);
    Put(ABlob);
    { 2.5 closes the connection when it is asked for more }
    Put(if FProtocol < 13 then 32000 else 65500);
    PutBytes(nil);
    var Response := Answer;
    Blob.AtEnd := Response.Value = segmentEnd;
    { segments, each after its length: closed up }
    var Source := 0;
    var Target := 0;
    while Source + 2 <= Length(Response.Data) do
    begin
      var Count := Response.Data[Source] + 256 * Response.Data[Source + 1];
      Inc(Source, 2);
      if Source + Count > Length(Response.Data) then
        Unexpected(opGetSegment);
      if Count > 0 then
        Move(Response.Data[Source], Response.Data[Target], Count);
      Inc(Source, Count);
      Inc(Target, Count);
    end;
    SetLength(Response.Data, Target);
    Blob.Data := Response.Data;
    Blob.Position := 0;
  end;
  Result := Length(Blob.Data) - Blob.Position;
  if Result > ASize then
    Result := ASize;
  Move(Blob.Data[Blob.Position], ATarget^, Result);
  Inc(Blob.Position, Result);
end;

procedure TDirectLink.WriteBlob(ABlob: UInt32; ASource: PByte; ASize: Integer);
const
  Piece = 32768;
  { how many pieces go before an answer is read: their answers fit in any buffer }
  Ahead = 16;
begin
  while ASize > 0 do
  begin
    var Sent := 0;
    while (ASize > 0) and (Sent < Ahead) do
    begin
      var Count := if ASize > Piece then Piece else ASize;
      Start(opPutSegment);
      Put(ABlob);
      Put(Count);
      Put(Count);
      PutRaw(ASource, Count);
      Flush;
      Inc(ASource, Count);
      Dec(ASize, Count);
      Inc(Sent);
    end;
    Settle;
    { the first error is the one to tell, but every answer has to be read }
    var Failure: EFirebirdError := nil;
    for var I := 1 to Sent do
    begin
      var Operation := GetOperation;
      if Operation <> opResponse then
        Unexpected(Operation);
      Get;
      Get;
      Get;
      GetBytes;
      var Error := ReadError;
      if Failure = nil then
        Failure := Error
      else
        Error.Free;
    end;
    if Failure <> nil then
      raise Failure;
  end;
end;

procedure TDirectLink.CloseBlob(ABlob: UInt32);
begin
  { a blob that was written is good only when the server says so }
  var IsRead := FBlobs.ContainsKey(ABlob);
  FBlobs.Remove(ABlob);
  Start(opCloseBlob);
  Put(ABlob);
  if IsRead then
  begin
    Flush;
    Inc(FOwed);
  end
  else
    Answer;
end;
{$ENDREGION}

var
  WireTexts: array[0..5] of TResStringItem;

initialization
  WireTexts[0].Res := @SFirebirdConnectFailed; WireTexts[0].Name := 'SFirebirdConnectFailed';
  WireTexts[1].Res := @SFirebirdLost; WireTexts[1].Name := 'SFirebirdLost';
  WireTexts[2].Res := @SFirebirdClosed; WireTexts[2].Name := 'SFirebirdClosed';
  WireTexts[3].Res := @SFirebirdNoEncryption; WireTexts[3].Name := 'SFirebirdNoEncryption';
  WireTexts[4].Res := @SFirebirdLoginPlugin; WireTexts[4].Name := 'SFirebirdLoginPlugin';
  WireTexts[5].Res := @SFirebirdProtocol; WireTexts[5].Name := 'SFirebirdProtocol';
  RegisterLangStrings('Data.Sql.Firebird.Wire', WireTexts);

finalization
  UnregisterLangStrings(WireTexts);

end.
