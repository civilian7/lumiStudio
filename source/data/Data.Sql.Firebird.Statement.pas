/// <summary>
///   A session with a Firebird server and the statements run in it: what a statement needs and gives, values to and from
///   their text, blobs, the time limit. It knows nothing of the way to the server (<c>IFirebirdLink</c>).
/// </summary>
unit Data.Sql.Firebird.Statement;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  Data.Sql.Provider,
  Data.Sql.QueryResult,
  Data.Sql.Firebird.Types,
  Data.Sql.Firebird.Link;
{$ENDREGION}

resourcestring
  SFirebirdTimeout = '제한 시간(%d ms) 안에 끝나지 않아 문장을 중단했습니다';
  SFirebirdParamCount = '문장에는 파라미터가 %d 개인데 값은 %d 개입니다';
  SFirebirdParamTooLong = '파라미터 %s 의 값이 %d 바이트로 너무 깁니다. BLOB 이 아닌 자리에는 %d 바이트까지 보낼 수 있습니다';
  SFirebirdParamCharset = '파라미터 %s 의 글에 문자 집합 %s 로 적을 수 없는 문자가 있습니다. 저장하면 그 문자가 ? 로 바뀝니다';
  SFirebirdComparedDecimals = '파라미터 %s 의 값 %s 를 %s 와 견주는데, 서버가 그 자릿수로 반올림해 다른 값과 견주게 됩니다. 값을 먼저 반올림하거나 cast(:%0:s as numeric(18,%3:d)) 로 적으세요';
  SFirebirdNoCharset = '모르는 문자 집합입니다: %s';
  SFirebirdArrayParam = '파라미터 %s 는 배열이라 값을 보낼 수 없습니다';
  SFirebirdTransactionSql = '이 문장은 트랜잭션을 여닫습니다. BeginTransaction, Commit, Rollback 을 쓰세요';

type
  /// <summary>Ends a statement that runs longer than the limit: first the server is asked, and when it does not answer
  ///   either, the connection is dropped.</summary>
  TFirebirdWatch = class(TThread)
  private const
    { how long the server may take to end the statement }
    GraceMs = 5000;
  private
    FLink: IFirebirdLink;
    FLock: TCriticalSection;
    FWake: TEvent;
    FLimit: Cardinal;
    { 0: nothing runs }
    FDeadline: UInt64;
    FAsked: Boolean;
    FDropped: Boolean;
  protected
    procedure Execute; override;
    procedure TerminatedSet; override;
  public
    constructor Create(const ALink: IFirebirdLink; ALimit: Cardinal);
    destructor Destroy; override;
    procedure Enter;
    /// <summary>True: the statement was asked to end.</summary>
    function Leave: Boolean;
  end;

  /// <summary>One attachment, and what its statements share.</summary>
  TFirebirdSession = class
  private
    FLink: IFirebirdLink;
    FText: TEncoding;
    FPlain: TEncoding;
    FOwnsText: Boolean;
    FTextName: string;
    FPlainName: string;
    FTextId: Integer;
    FCharBytes: Integer;
    FSqlDialect: Integer;
    FMajor: Integer;
    FMinor: Integer;
    FVersion: string;
    FBroken: Boolean;
    FWatch: TFirebirdWatch;
    FTimeoutMs: Integer;
    FInterrupted: Boolean;
    { a cancel may have reached the server after its statement had ended }
    FCancelLeft: Boolean;
    procedure ReadServer;
  public
    constructor Create(const ALink: IFirebirdLink; const AParams: TFirebirdConnectionParams; ACreate: Boolean;
      const ACreateDpb: TBytes);
    destructor Destroy; override;

    { around every call that waits for the server }
    procedure Enter;
    procedure Leave;
    /// <summary>Notes what an error means for the session, and says it in our words where the server's do not tell.</summary>
    procedure Note(AError: EFirebirdError);
    /// <summary>Forgets an interrupt that came when nothing ran. To be called where a statement begins.</summary>
    procedure Renew;
    procedure Interrupt;
    procedure SetTimeout(AMilliseconds: Integer);

    function StartTransaction(const ATpb: TBytes): UInt32;
    procedure EndTransaction(ATransaction: UInt32; ACommit: Boolean);

    /// <summary>The bytes of a text in the character set of a column; an exception when it cannot be written in it.</summary>
    function Encode(const AText, AParam: string; ACharset: Integer): TBytes;
    function Decode(ABytes: PByte; ACount, ACharset: Integer): string;
    /// <summary>The bytes of a blob, or a piece of it. ACount below 0: to its end.</summary>
    function ReadBlob(ATransaction: UInt32; AId: Int64; AOffset, ACount: Int64): TBytes;
    function BlobLength(ATransaction: UInt32; AId: Int64): Int64;
    function WriteBlob(ATransaction: UInt32; const ABytes: TBytes): Int64;

    property Link: IFirebirdLink read FLink;
    /// <summary>The bytes one character of the session's character set may take.</summary>
    property CharBytes: Integer read FCharBytes;
    property SqlDialect: Integer read FSqlDialect;
    property Major: Integer read FMajor;
    property Minor: Integer read FMinor;
    property Version: string read FVersion;
    property Broken: Boolean read FBroken;
  end;

  /// <summary>A prepared statement: runs once or many times, gives its rows one by one.</summary>
  /// <example>
  ///   <code>
  ///     var Statement := autofree TFirebirdStatement.Create(Session, Transaction, 'select id, name from people');
  ///     Statement.Execute(nil);
  ///     while Statement.Next do
  ///       Writeln(Statement.Text(1));
  ///   </code>
  /// </example>
  TFirebirdStatement = class
  private
    FSession: TFirebirdSession;
    FTransaction: UInt32;
    FHandle: UInt32;
    FSql: string;
    FKind: Integer;
    { as the server describes them }
    FColumns: TArray<TFirebirdVar>;
    FParams: TArray<TFirebirdVar>;
    FRow: TFirebirdMessage;
    { a row that came with the execution itself }
    FHasRow: Boolean;
    FAtEnd: Boolean;
    procedure Describe;
    function Bound(const AValues: TArray<TParamValue>): TFirebirdMessage;
    procedure Bind(const AParam: TFirebirdVar; const AValue: TParamValue; AIsCompared: Boolean; var AVar: TFirebirdVar;
      out ABytes: TBytes; out AIsNull: Boolean);
    function IsRow: Boolean;
  public
    constructor Create(ASession: TFirebirdSession; ATransaction: UInt32; const ASql: string);
    destructor Destroy; override;
    procedure Execute(const AValues: TArray<TParamValue>);
    /// <summary>Goes to the next row, at first to the first one. False: there is none.</summary>
    function Next: Boolean;
    function IsNull(AColumn: Integer): Boolean;
    /// <summary>The value as text: numbers with a point, dates as <c>yyyy-mm-dd hh:nn:ss</c>. Not for a binary column.</summary>
    function Text(AColumn: Integer): string;
    /// <summary>The bytes of a column of the character set OCTETS.</summary>
    function Bytes(AColumn: Integer): TBytes;
    function BlobId(AColumn: Integer): Int64;
    /// <summary>How many rows the execution inserted, changed and deleted.</summary>
    function Affected: Int64;
    property Kind: Integer read FKind;
    property Columns: TArray<TFirebirdVar> read FColumns;
    property Params: TArray<TFirebirdVar> read FParams;
    property Transaction: UInt32 read FTransaction;
  end;

/// <summary>The type of a column in SQL, such as <c>NUMERIC(18,2)</c>.</summary>
function FirebirdTypeName(const AVar: TFirebirdVar; ACharBytes: Integer): string;
/// <summary>A result column of a described one, with its decimals.</summary>
function FirebirdResultColumn(const AVar: TFirebirdVar; ACharBytes: Integer): TResultColumn;

implementation

{$REGION 'uses'}
uses
  System.StrUtils,
  System.DateUtils,
  System.Lang,
  Data.Sql.Numbers,
  Data.Sql.NumberParams;
{$ENDREGION}

const
  MaxTextBytes = 32765;

{$REGION 'TFirebirdWatch'}
constructor TFirebirdWatch.Create(const ALink: IFirebirdLink; ALimit: Cardinal);
begin
  FLink := ALink;
  FLimit := ALimit;
  FLock := TCriticalSection.Create;
  FWake := TEvent.Create(nil, True, False, '');
  inherited Create(False);
end;

destructor TFirebirdWatch.Destroy;
begin
  inherited;
  FWake.Free;
  FLock.Free;
end;

procedure TFirebirdWatch.TerminatedSet;
begin
  FWake.SetEvent;
end;

procedure TFirebirdWatch.Enter;
begin
  FLock.Enter;
  FDeadline := GetTickCount64 + FLimit;
  FAsked := False;
  FLock.Leave;
end;

function TFirebirdWatch.Leave: Boolean;
begin
  FLock.Enter;
  FDeadline := 0;
  Result := FAsked;
  FLock.Leave;
end;

procedure TFirebirdWatch.Execute;
begin
  { how late the limit may be noticed }
  var Pace := FLimit div 10;
  if Pace < 20 then
    Pace := 20
  else
  if Pace > 1000 then
    Pace := 1000;

  while not Terminated and (FWake.WaitFor(Pace) = wrTimeout) do
  begin
    FLock.Enter;
    try
      if (FDeadline = 0) or (GetTickCount64 < FDeadline) then
        Continue;
      var Kind := if FAsked then fbCancelAbort else fbCancelRaise;
      FDropped := FAsked;
      FDeadline := if FAsked then 0 else GetTickCount64 + GraceMs;
      FAsked := True;
      try
        FLink.Cancel(Kind);
      except
        { it has ended meanwhile, or the connection is gone }
      end;
    finally
      FLock.Leave;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TFirebirdSession'}
{ one item of a parameter block }
function Item(ATag: Byte; const ABytes: TBytes): TBytes;
begin
  Result := TBytes.Create(ATag, Byte(Length(ABytes))) + ABytes;
end;

constructor TFirebirdSession.Create(const ALink: IFirebirdLink; const AParams: TFirebirdConnectionParams; ACreate: Boolean;
  const ACreateDpb: TBytes);
const
  dpbVersion = 1;
  dpbUserName = 28;
  dpbPassword = 29;
  dpbCharset = 48;
  dpbRole = 60;
  dpbSqlDialect = 63;
  dpbProcessName = 74;
  dpbUtf8 = 77;
begin
  inherited Create;
  FLink := ALink;
  FSqlDialect := 3;

  FTextName := if AParams.Charset = '' then 'UTF8' else AParams.Charset;
  if AParams.Charset = 'NONE' then
  begin
    FText := TEncoding.ANSI;
    FPlain := FText;
    FPlainName := 'ANSI';
    FCharBytes := 1;
  end
  else
  begin
    var Page := FirebirdCodePage(FTextName);
    if Page = 0 then
      raise EFirebirdError.Create(0, '', SRes(@SFirebirdNoCharset, [FTextName]));
    if Page = 65001 then
      FText := TEncoding.UTF8
    else
    begin
      FText := TEncoding.GetEncoding(Page);
      FOwnsText := True;
    end;
    FPlain := if AParams.Charset = '' then TEncoding.ANSI else FText;
    FPlainName := if AParams.Charset = '' then 'ANSI' else FTextName;
    FCharBytes := case Page of
      65001: if FTextName = 'UNICODE_FSS' then 3 else 4;
      54936: 4;
      932, 936, 949, 950: 2;
      20932: 3;
      else 1;
  end;

  var Dpb := TBytes.Create(dpbVersion) + Item(dpbUtf8, nil) + Item(dpbCharset, TEncoding.UTF8.GetBytes(FTextName)) +
    Item(dpbSqlDialect, [3]);
  if AParams.User <> '' then
    Dpb := Dpb + Item(dpbUserName, TEncoding.UTF8.GetBytes(AParams.User));
  if AParams.Password <> '' then
    Dpb := Dpb + Item(dpbPassword, TEncoding.UTF8.GetBytes(AParams.Password));
  if AParams.Role <> '' then
    Dpb := Dpb + Item(dpbRole, TEncoding.UTF8.GetBytes(AParams.Role));
  if AParams.ApplicationName <> '' then
    Dpb := Dpb + Item(dpbProcessName, TEncoding.UTF8.GetBytes(Copy(AParams.ApplicationName, 1, 60)));
  FLink.Attach(AParams.AttachName, Dpb + ACreateDpb, ACreate);
  ReadServer;
end;

destructor TFirebirdSession.Destroy;
begin
  FWatch.Free;
  if FLink <> nil then
    try
      FLink.Detach;
    except
      { a connection that is gone cannot be closed; there is nothing left to do for it }
    end;
  if FOwnsText then
    FText.Free;
  inherited;
end;

procedure TFirebirdSession.ReadServer;
const
  infoEnd = 1;
  infoDialect = 62;
  infoCharset = 101;
  infoVersion = 103;
begin
  var Answer := FLink.DatabaseInfo([infoDialect, infoCharset, infoVersion]);
  var Position := 0;
  while (Position + 3 <= Length(Answer)) and (Answer[Position] in [infoDialect, infoCharset, infoVersion]) do
  begin
    var Size := Integer(FirebirdInteger(Answer, Position + 1, 2));
    var Start := Position + 3;
    case Answer[Position] of
      infoDialect: FSqlDialect := FirebirdInteger(Answer, Start, Size);
      infoCharset: FTextId := FirebirdInteger(Answer, Start, Size);
      infoVersion:
        { a count, then texts that begin with their length. The first is the engine's: WI-V5.0.5.1816 Firebird 5.0 }
        if (Size > 2) and (Start + 2 + Answer[Start + 1] <= Length(Answer)) then
          FVersion := TEncoding.ASCII.GetString(Answer, Start + 2, Answer[Start + 1]);
    end;
    Position := Start + Size;
  end;

  var Numbers := Copy(FVersion, Pos('-', FVersion) + 2, MaxInt).Split(['.', ' ']);
  if Length(Numbers) > 1 then
  begin
    FMajor := StrToIntDef(Numbers[0], 0);
    FMinor := StrToIntDef(Numbers[1], 0);
  end;
end;

procedure TFirebirdSession.Enter;
begin
  if FInterrupted then
  begin
    FInterrupted := False;
    raise EFirebirdError.Create(gdsCancelled, 'HY008', 'operation was cancelled');
  end;
  if FWatch <> nil then
    FWatch.Enter;
end;

procedure TFirebirdSession.Leave;
begin
  if (FWatch <> nil) and FWatch.Leave then
    FCancelLeft := True;
end;

procedure TFirebirdSession.Renew;
begin
  FInterrupted := False;
  if not FCancelLeft then
    Exit;
  FCancelLeft := False;
  try
    { turning it off forgets a cancel that waits }
    FLink.Cancel(fbCancelDisable);
    FLink.Cancel(fbCancelEnable);
  except
    on E: EFirebirdError do
      Note(E);
  end;
end;

procedure TFirebirdSession.Interrupt;
begin
  FInterrupted := True;
  FCancelLeft := True;
  try
    FLink.Cancel(fbCancelRaise);
  except
    { nothing runs at the server: the next call of the statement sees the flag }
  end;
end;

procedure TFirebirdSession.SetTimeout(AMilliseconds: Integer);
begin
  FreeAndNil(FWatch);
  FTimeoutMs := AMilliseconds;
  if AMilliseconds > 0 then
    FWatch := TFirebirdWatch.Create(FLink, AMilliseconds);
end;

procedure TFirebirdSession.Note(AError: EFirebirdError);
const
  { network errors, a server that went down, a session an administrator ended }
  Gone: array[0..11] of Integer = (335544721, 335544722, 335544723, 335544724, 335544725, 335544726, 335544727, 335544648,
    335544741, 335544856, 335544528, 335544421);
begin
  for var Each in Gone do
    FBroken := FBroken or (AError.GdsCode = Each);
  if AError.GdsCode = gdsCancelled then
    FInterrupted := False;
  if (FWatch <> nil) and FWatch.FAsked then
  begin
    if FWatch.FDropped then
      FBroken := True;
    if FBroken or (AError.GdsCode = gdsCancelled) then
      AError.Message := SRes(@SFirebirdTimeout, [FTimeoutMs]);
  end;
end;

function TFirebirdSession.StartTransaction(const ATpb: TBytes): UInt32;
begin
  Enter;
  try
    try
      Result := FLink.StartTransaction(ATpb);
    except
      on E: EFirebirdError do
      begin
        Note(E);
        raise;
      end;
    end;
  finally
    Leave;
  end;
end;

procedure TFirebirdSession.EndTransaction(ATransaction: UInt32; ACommit: Boolean);
begin
  { an interrupt is for the statement; the transaction still has to end }
  FInterrupted := False;
  Enter;
  try
    try
      FLink.EndTransaction(ATransaction, ACommit);
    except
      on E: EFirebirdError do
      begin
        Note(E);
        raise;
      end;
    end;
  finally
    Leave;
  end;
end;

function TFirebirdSession.Encode(const AText, AParam: string; ACharset: Integer): TBytes;
begin
  var Encoding := if ACharset = fbCharsetNone then FPlain else FText;
  Result := Encoding.GetBytes(AText);
  if (Encoding <> TEncoding.UTF8) and (Encoding.GetString(Result) <> AText) then
    raise EFirebirdError.Create(0, '', SRes(@SFirebirdParamCharset, [AParam,
      if ACharset = fbCharsetNone then FPlainName else FTextName]));
end;

function TFirebirdSession.Decode(ABytes: PByte; ACount, ACharset: Integer): string;
begin
  if ACount <= 0 then
    Exit('');
  { most texts are ASCII, which every character set reads the same }
  SetLength(Result, ACount);
  for var I := 0 to ACount - 1 do
  begin
    if ABytes[I] >= $80 then
    begin
      var Buffer: TBytes;
      SetLength(Buffer, ACount);
      Move(ABytes^, Buffer[0], ACount);
      Exit((if ACharset = fbCharsetNone then FPlain else FText).GetString(Buffer));
    end;
    Result[I + 1] := Char(ABytes[I]);
  end;
end;

function TFirebirdSession.BlobLength(ATransaction: UInt32; AId: Int64): Int64;
begin
  Enter;
  try
    try
      var Blob := FLink.OpenBlob(ATransaction, AId);
      try
        Result := FLink.BlobLength(Blob);
      finally
        FLink.CloseBlob(Blob);
      end;
    except
      on E: EFirebirdError do
      begin
        Note(E);
        raise;
      end;
    end;
  finally
    Leave;
  end;
end;

function TFirebirdSession.ReadBlob(ATransaction: UInt32; AId: Int64; AOffset, ACount: Int64): TBytes;
const
  Piece = 65535;
var
  Buffer: TBytes;
begin
  Result := nil;
  { the empty blob }
  if AId = 0 then
    Exit;
  Enter;
  try
    try
      var Blob := FLink.OpenBlob(ATransaction, AId);
      try
        var Total := FLink.BlobLength(Blob);
        var Wanted := Total - AOffset;
        if (ACount >= 0) and (Wanted > ACount) then
          Wanted := ACount;
        if Wanted <= 0 then
          Exit;
        SetLength(Result, Wanted);
        SetLength(Buffer, Piece);

        { a blob made of segments cannot be entered in the middle: what comes before is read past }
        var Position: Int64 := 0;
        var Filled: Int64 := 0;
        while Filled < Wanted do
        begin
          var Got := FLink.ReadBlob(Blob, PByte(Buffer), Piece);
          if Got = 0 then
            Break;
          { each piece has the whole limit }
          Leave;
          Enter;
          var From: Int64 := if AOffset > Position then AOffset - Position else 0;
          var Count := Got - From;
          if Count > Wanted - Filled then
            Count := Wanted - Filled;
          if Count > 0 then
          begin
            Move(Buffer[From], Result[Filled], Count);
            Inc(Filled, Count);
          end;
          Inc(Position, Got);
        end;
        SetLength(Result, Filled);
      finally
        FLink.CloseBlob(Blob);
      end;
    except
      on E: EFirebirdError do
      begin
        Note(E);
        raise;
      end;
    end;
  finally
    Leave;
  end;
end;

function TFirebirdSession.WriteBlob(ATransaction: UInt32; const ABytes: TBytes): Int64;
const
  Piece = 1024 * 1024;
begin
  Enter;
  try
    try
      var Blob := FLink.CreateBlob(ATransaction, Result);
      var Position := 0;
      while Position < Length(ABytes) do
      begin
        var Count := if Length(ABytes) - Position > Piece then Piece else Length(ABytes) - Position;
        FLink.WriteBlob(Blob, @ABytes[Position], Count);
        Inc(Position, Count);
        Leave;
        Enter;
      end;
      FLink.CloseBlob(Blob);
    except
      on E: EFirebirdError do
      begin
        Note(E);
        raise;
      end;
    end;
  finally
    Leave;
  end;
end;
{$ENDREGION}

{$REGION 'types'}
{ the most digits a number of this type can have }
function DigitsOf(ASqlType: Integer): Integer;
begin
  Result := case ASqlType of
    fbShort: 4;
    fbLong: 9;
    fbInt64: 18;
    fbInt128: 38;
    fbDecFloat16: 16;
    fbDecFloat34: 34;
    else 0;
end;

{ whole numbers, and NUMERIC and DECIMAL, which are whole numbers with a scale }
function IsExact(ASqlType: Integer): Boolean;
begin
  Result := (ASqlType = fbShort) or (ASqlType = fbLong) or (ASqlType = fbInt64) or (ASqlType = fbInt128);
end;

function FirebirdTypeName(const AVar: TFirebirdVar; ACharBytes: Integer): string;
begin
  if IsExact(AVar.SqlType) and ((AVar.Scale < 0) or (AVar.SqlType = fbInt128)) then
    Exit(Format('NUMERIC(%d,%d)', [DigitsOf(AVar.SqlType), -AVar.Scale]));

  case AVar.SqlType of
    fbText, fbVarying:
      begin
        var Name := if AVar.SqlType = fbText then 'CHAR' else 'VARCHAR';
        if AVar.Charset = fbCharsetOctets then
          Exit((if AVar.SqlType = fbText then 'BINARY' else 'VARBINARY') + '(' + IntToStr(AVar.Length) + ')');
        Result := Format('%s(%d)', [Name, AVar.Length div (if AVar.Charset = fbCharsetNone then 1 else ACharBytes)]);
      end;
    fbShort: Result := 'SMALLINT';
    fbLong: Result := 'INTEGER';
    fbInt64: Result := 'BIGINT';
    fbFloat: Result := 'FLOAT';
    fbDouble: Result := 'DOUBLE PRECISION';
    fbDecFloat16: Result := 'DECFLOAT(16)';
    fbDecFloat34: Result := 'DECFLOAT(34)';
    fbTimestamp: Result := 'TIMESTAMP';
    fbTime: Result := 'TIME';
    fbDate: Result := 'DATE';
    fbTimestampZone, fbTimestampZoneEx: Result := 'TIMESTAMP WITH TIME ZONE';
    fbTimeZone, fbTimeZoneEx: Result := 'TIME WITH TIME ZONE';
    fbBoolean: Result := 'BOOLEAN';
    fbBlob: Result := if AVar.SubType = 1 then 'TEXT' else 'BLOB';
    fbArray: Result := 'ARRAY';
  else
    Result := '';
  end;
end;

function FirebirdResultColumn(const AVar: TFirebirdVar; ACharBytes: Integer): TResultColumn;
begin
  Result := Default(TResultColumn);
  Result.Name := AVar.Name;
  Result.DeclType := FirebirdTypeName(AVar, ACharBytes);
  if Result.DeclType.StartsWith('NUMERIC') then
  begin
    Result.HasDecimals := True;
    Result.Decimals := -AVar.Scale;
  end;
  if Result.DeclType.StartsWith('NUMERIC') or Result.DeclType.StartsWith('DECFLOAT') then
    Result.Precision := DigitsOf(AVar.SqlType);
end;

{ -12345 with the scale -2: -123.45 }
function ScaledText(AValue: Int64; AScale: Integer): string;
begin
  Result := IntToStr(AValue);
  if AScale >= 0 then
    Exit;
  var IsNegative := AValue < 0;
  if IsNegative then
    Delete(Result, 1, 1);
  if Length(Result) <= -AScale then
    Result := StringOfChar('0', 1 - AScale - Length(Result)) + Result;
  Insert('.', Result, Length(Result) + AScale + 1);
  if IsNegative then
    Result := '-' + Result;
end;

{ days since 17 November 1858 }
function DateText(ADays: Integer): string;
begin
  { the calendar of the server: Gregorian all the way back, so the arithmetic holds before 1899 too }
  var Day := ADays + 2400001 - 1721119;
  var Century := (4 * Day - 1) div 146097;
  Day := 4 * Day - 1 - 146097 * Century;
  var Rest := Day div 4;
  Day := (4 * Rest + 3) div 1461;
  Rest := 4 * Rest + 3 - 1461 * Day;
  Rest := (Rest + 4) div 4;
  var Month := (5 * Rest - 3) div 153;
  Rest := 5 * Rest - 3 - 153 * Month;
  var DayOfMonth := (Rest + 5) div 5;
  var Year := 100 * Century + Day;
  if Month < 10 then
    Inc(Month, 3)
  else
  begin
    Dec(Month, 9);
    Inc(Year);
  end;
  Result := Format('%.4d-%.2d-%.2d', [Year, Month, DayOfMonth]);
end;

{ ten thousandths of a second since midnight }
function TimeText(ATime: UInt32): string;
begin
  var Seconds := ATime div 10000;
  Result := Format('%.2d:%.2d:%.2d', [Seconds div 3600, Seconds div 60 mod 60, Seconds mod 60]);
  var Part := ATime mod 10000;
  if Part = 0 then
    Exit;
  Result := Result + (if Part mod 10 = 0 then Format('.%.3d', [Part div 10]) else Format('.%.4d', [Part]));
end;

{ the shortest text that reads back as the same value }
function SingleText(AValue: Single): string;
begin
  for var Digits := 6 to 9 do
  begin
    Result := FloatToStrF(Double(AValue), ffGeneral, Digits, 0, TFormatSettings.Invariant);
    var Back: Double;
    if TryStrToFloat(Result, Back, TFormatSettings.Invariant) and (Single(Back) = AValue) then
      Exit;
  end;
end;
{$ENDREGION}

{$REGION 'TFirebirdStatement'}
constructor TFirebirdStatement.Create(ASession: TFirebirdSession; ATransaction: UInt32; const ASql: string);
begin
  inherited Create;
  FSession := ASession;
  FTransaction := ATransaction;
  FSql := ASql;
  { SQL is in the character set of the session }
  var Sql := FSession.Encode(ASql, 'SQL', -1);
  FSession.Enter;
  try
    try
      FHandle := FSession.Link.NewStatement;
      FSession.Link.Prepare(ATransaction, FHandle, Sql, FSession.SqlDialect);
      Describe;
    except
      on E: EFirebirdError do
      begin
        FSession.Note(E);
        raise;
      end;
    end;
  finally
    FSession.Leave;
  end;

  if FKind in [fbStartTransaction, fbCommit, fbRollback] then
    raise EFirebirdError.Create(0, '', SRes(@SFirebirdTransactionSql));

  FRow := TFirebirdMessage.Create;
  FRow.Vars := Copy(FColumns);
  { types without a Pascal one of their own come as text the server makes: every digit is kept }
  for var I := 0 to High(FRow.Vars) do
    case FRow.Vars[I].SqlType of
      fbInt128, fbDecFloat16, fbDecFloat34, fbTimestampZone, fbTimestampZoneEx, fbTimeZone, fbTimeZoneEx:
        begin
          FRow.Vars[I].SqlType := fbVarying;
          FRow.Vars[I].SubType := FSession.FTextId;
          FRow.Vars[I].Scale := 0;
          FRow.Vars[I].Length := 80 * FSession.CharBytes;
        end;
      fbNull:
        begin
          FRow.Vars[I].SqlType := fbVarying;
          FRow.Vars[I].Length := 1;
        end;
    end;
  FRow.Arrange;
end;

destructor TFirebirdStatement.Destroy;
begin
  FRow.Free;
  if (FHandle <> 0) and not FSession.Broken then
    try
      FSession.Link.Drop(FHandle);
    except
      { the statement goes with the connection }
    end;
  inherited;
end;

procedure TFirebirdStatement.Describe;
const
  infoEnd = 1;
  infoTruncated = 2;
  infoSelect = 4;
  infoBind = 5;
  infoDescribeVars = 7;
  infoDescribeEnd = 8;
  infoIndex = 9;
  infoType = 11;
  infoSubType = 12;
  infoScale = 13;
  infoLength = 14;
  infoAlias = 19;
  infoStart = 20;
  infoStatementType = 21;
  Wanted: array[0..8] of Byte = (infoDescribeVars, infoIndex, infoType, infoSubType, infoScale, infoLength, infoAlias,
    infoDescribeEnd, infoEnd);

  { reads one of the lists; an answer that is cut is continued where it ended }
  procedure ReadList(AList: Byte; var AVars: TArray<TFirebirdVar>; AKind: Boolean);
  begin
    var Done := 0;
    while True do
    begin
      var Items: TBytes := nil;
      if AKind and (Done = 0) then
        Items := [infoStatementType];
      Items := Items + [infoStart, 2, Byte(Done + 1), Byte((Done + 1) shr 8), AList];
      for var I := 0 to High(Wanted) - 1 do
        Items := Items + [Wanted[I]];
      var Answer := FSession.Link.StatementInfo(FHandle, Items);

      var IsCut := False;
      var Position := 0;
      var Each := Default(TFirebirdVar);
      while Position < Length(Answer) do
      begin
        var Tag := Answer[Position];
        Inc(Position);
        case Tag of
          infoEnd: Break;
          infoTruncated:
            begin
              IsCut := True;
              Break;
            end;
          infoSelect, infoBind: Continue;
          infoDescribeEnd:
            begin
              AVars := AVars + [Each];
              Each := Default(TFirebirdVar);
              Inc(Done);
              Continue;
            end;
        end;
        var Size := Integer(FirebirdInteger(Answer, Position, 2));
        Inc(Position, 2);
        var Value := if Size <= 4 then Integer(FirebirdInteger(Answer, Position, Size)) else 0;
        case Tag of
          infoStatementType: FKind := Value;
          infoType: Each.SqlType := Value and not 1;
          infoSubType: Each.SubType := Value;
          infoScale: Each.Scale := Value;
          infoLength: Each.Length := Value;
          infoAlias: Each.Name := FSession.Decode(@Answer[Position], Size, -1);
        end;
        Inc(Position, Size);
      end;
      if not IsCut then
        Break;
    end;
  end;

begin
  ReadList(infoSelect, FColumns, True);
  ReadList(infoBind, FParams, False);
end;

procedure TFirebirdStatement.Bind(const AParam: TFirebirdVar; const AValue: TParamValue; AIsCompared: Boolean;
  var AVar: TFirebirdVar; out ABytes: TBytes; out AIsNull: Boolean);

  { the server rounds a number to the decimals of its place without a word: 1.5 is 2 for an INTEGER, and a row with 1.01
    is found when 1.005 is looked for in a NUMERIC(9,2) }
  procedure CheckDecimals;
  begin
    var Number: TDecimalNumber;
    if not IsExact(AParam.SqlType) or not TryNumberOf(AValue, Number) or not HasFraction(Number) then
      Exit;
    if AParam.Scale = 0 then
      raise EFirebirdError.Create(0, '', FractionRefusal(AValue.Name, Number, FirebirdTypeName(AParam, 1)));

    var Decimals := Length(Number.Text.TrimRight(['0'])) - Pos('.', Number.Text);
    if AIsCompared and AValue.IsDecimal and (Decimals > -AParam.Scale) then
      raise EFirebirdError.Create(0, '', SRes(@SFirebirdComparedDecimals, [AValue.Name, Number.Text,
        FirebirdTypeName(AParam, 1), Decimals]));
  end;

  function MomentText: string;
  begin
    var Year, Month, Day, Hour, Minute, Second, MilliSecond: Word;
    DecodeDateTime(AValue.DateValue, Year, Month, Day, Hour, Minute, Second, MilliSecond);
    var Date := Format('%.4d-%.2d-%.2d', [Year, Month, Day]);
    var Time := Format('%.2d:%.2d:%.2d', [Hour, Minute, Second]) +
      (if MilliSecond > 0 then Format('.%.3d', [MilliSecond]) else '');
    Result := case AParam.SqlType of
      fbDate: Date;
      fbTime, fbTimeZone: Time;
      else Date + ' ' + Time;
  end;

begin
  ABytes := nil;
  AIsNull := (AValue.Kind = pkNull) or ((AValue.Kind = pkBlob) and (AValue.BlobData = nil));
  AVar.SqlType := fbVarying;
  AVar.SubType := fbCharsetNone;
  AVar.Scale := 0;
  AVar.Length := 1;

  { ? is null }
  if AParam.SqlType = fbNull then
  begin
    AVar.SqlType := fbNull;
    AVar.Length := 0;
    Exit;
  end;
  if AIsNull then
    Exit;
  if AParam.SqlType = fbArray then
    raise EFirebirdError.Create(0, '', SRes(@SFirebirdArrayParam, [AValue.Name]));

  { the text of the value; its bytes when it is a blob }
  var Text := AValue.Value;
  case AValue.Kind of
    pkInteger: Text := if AParam.SqlType = fbBoolean then BoolToStr(AValue.IntValue <> 0, True) else IntToStr(AValue.IntValue);
    pkBoolean: Text := if AParam.SqlType = fbBoolean then BoolToStr(AValue.IntValue <> 0, True) else IntToStr(AValue.IntValue);
    pkFloat:
      begin
        CheckDecimals;
        Text := AValue.NumberText;
      end;
    pkDateTime: Text := MomentText;
  end;

  var IsText := AParam.IsText or (AParam.SqlType = fbBlob);
  if AValue.Kind = pkBlob then
    ABytes := AValue.BlobData
  else
  if AParam.IsBinary then
    ABytes := TEncoding.UTF8.GetBytes(Text)
  else
    ABytes := FSession.Encode(Text, AValue.Name, if IsText then AParam.Charset else -1);

  if AParam.SqlType = fbBlob then
  begin
    var Id := FSession.WriteBlob(FTransaction, ABytes);
    AVar.SqlType := fbBlob;
    AVar.SubType := AParam.SubType;
    { the server turns the text into the character set of the column }
    AVar.Scale := AParam.Scale;
    AVar.Length := SizeOf(Id);
    SetLength(ABytes, SizeOf(Id));
    Move(Id, ABytes[0], SizeOf(Id));
    Exit;
  end;

  if Length(ABytes) > MaxTextBytes then
    raise EFirebirdError.Create(0, '', SRes(@SFirebirdParamTooLong, [AValue.Name, Length(ABytes), MaxTextBytes]));
  if AParam.IsText then
    AVar.SubType := if AParam.Charset in [fbCharsetNone, fbCharsetOctets] then AParam.Charset else FSession.FTextId;
  AVar.Length := Length(ABytes);
  if AVar.Length = 0 then
    AVar.Length := 1;
end;

function TFirebirdStatement.Bound(const AValues: TArray<TParamValue>): TFirebirdMessage;
begin
  if Length(AValues) <> Length(FParams) then
    raise EFirebirdError.Create(0, '', SRes(@SFirebirdParamCount, [Length(FParams), Length(AValues)]));
  if FParams = nil then
    Exit(nil);

  Result := TFirebirdMessage.Create;
  try
    var Contents: TArray<TBytes>;
    var Missing: TArray<Boolean>;
    SetLength(Contents, Length(FParams));
    SetLength(Missing, Length(FParams));
    SetLength(Result.Vars, Length(FParams));
    var HasDecimals := False;
    for var I := 0 to High(FParams) do
      HasDecimals := HasDecimals or ((AValues[I].Kind = pkFloat) and AValues[I].IsDecimal and (FParams[I].Scale < 0));
    var NumberUses := Default(TNumberUses);
    if HasDecimals then
      NumberUses := ScanNumberUses(FSql, ndSqlServer, Length(FParams));
    for var I := 0 to High(FParams) do
      Bind(FParams[I], AValues[I], (I < Length(NumberUses.Places)) and NumberUses.Places[I].Found and NumberUses.Places[I].Compare, Result.Vars[I], Contents[I], Missing[I]);

    Result.Arrange;
    for var I := 0 to High(FParams) do
    begin
      if Missing[I] then
      begin
        Result.Nulls[I] := -1;
        Continue;
      end;
      var Target := Result.At(I);
      if Result.Vars[I].SqlType = fbVarying then
      begin
        PWord(Target)^ := Length(Contents[I]);
        Inc(Target, 2);
      end;
      if Contents[I] <> nil then
        Move(Contents[I][0], Target^, Length(Contents[I]));
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TFirebirdStatement.IsRow: Boolean;
begin
  Result := FKind in [fbSelect, fbSelectForUpdate];
end;

procedure TFirebirdStatement.Execute(const AValues: TArray<TParamValue>);
begin
  var Values := autofree Bound(AValues);
  { a procedure and INSERT ... RETURNING give their one row with the execution }
  var IsSingle := (FColumns <> nil) and not IsRow;
  FAtEnd := FColumns = nil;
  FHasRow := False;
  FSession.Enter;
  try
    try
      FSession.Link.Execute(FTransaction, FHandle, Values, if IsSingle then FRow else nil);
    except
      on E: EFirebirdError do
      begin
        { a procedure that gives no row: isc_stream_eof }
        if IsSingle and (E.GdsCode = 335544374) then
        begin
          FAtEnd := True;
          Exit;
        end;
        FSession.Note(E);
        raise;
      end;
    end;
  finally
    FSession.Leave;
  end;
  FHasRow := IsSingle;
end;

function TFirebirdStatement.Next: Boolean;
begin
  if FHasRow then
  begin
    FHasRow := False;
    FAtEnd := True;
    Exit(True);
  end;
  if FAtEnd then
    Exit(False);

  FSession.Enter;
  try
    try
      Result := FSession.Link.Fetch(FHandle, FRow);
      FAtEnd := not Result;
    except
      on E: EFirebirdError do
      begin
        FAtEnd := True;
        FSession.Note(E);
        raise;
      end;
    end;
  finally
    FSession.Leave;
  end;
end;

function TFirebirdStatement.IsNull(AColumn: Integer): Boolean;
begin
  Result := (FRow.Nulls[AColumn] < 0) or (FColumns[AColumn].SqlType = fbNull);
end;

function TFirebirdStatement.Bytes(AColumn: Integer): TBytes;
begin
  var Source := FRow.At(AColumn);
  var Count := FRow.Vars[AColumn].Length;
  if FRow.Vars[AColumn].SqlType = fbVarying then
  begin
    Count := PWord(Source)^;
    Inc(Source, 2);
  end;
  SetLength(Result, Count);
  if Count > 0 then
    Move(Source^, Result[0], Count);
end;

function TFirebirdStatement.BlobId(AColumn: Integer): Int64;
begin
  Result := PInt64(FRow.At(AColumn))^;
end;

function TFirebirdStatement.Text(AColumn: Integer): string;
begin
  var Source := FRow.At(AColumn);
  var Column := FRow.Vars[AColumn];
  case Column.SqlType of
    fbVarying:
      Result := FSession.Decode(Source + 2, PWord(Source)^, Column.Charset);
    fbText:
      begin
        Result := FSession.Decode(Source, Column.Length, Column.Charset);
        { the server fills up bytes, of which a character may take several: back to the declared length }
        var Characters := Column.Length div (if Column.Charset = fbCharsetNone then 1 else FSession.CharBytes);
        var Count := Length(Result);
        while (Count > Characters) and (Result[Count] = ' ') do
          Dec(Count);
        SetLength(Result, Count);
      end;
    fbShort: Result := ScaledText(PSmallInt(Source)^, Column.Scale);
    fbLong: Result := ScaledText(PInteger(Source)^, Column.Scale);
    fbInt64: Result := ScaledText(PInt64(Source)^, Column.Scale);
    fbFloat: Result := SingleText(PSingle(Source)^);
    fbDouble: Result := ShortestDoubleText(PDouble(Source)^);
    fbDate: Result := DateText(PInteger(Source)^);
    fbTime: Result := TimeText(PCardinal(Source)^);
    fbTimestamp: Result := DateText(PInteger(Source)^) + ' ' + TimeText(PCardinal(Source + 4)^);
    fbBoolean: Result := if Source^ <> 0 then 'true' else 'false';
    fbArray: Result := '(ARRAY)';
  else
    Result := '';
  end;
end;

function TFirebirdStatement.Affected: Int64;
const
  infoRecords = 23;
  infoEnd = 1;
  { isc_info_req_ insert, update, delete }
  Changes = [14, 15, 16];
begin
  Result := 0;
  if FKind in [fbDdl, fbSelectForUpdate] then
    Exit;
  FSession.Enter;
  try
    try
      var Answer := FSession.Link.StatementInfo(FHandle, [infoRecords]);
      if Answer[0] <> infoRecords then
        Exit;
      var Position := 3;
      while (Position + 3 < Length(Answer)) and (Answer[Position] <> infoEnd) do
      begin
        var Size := Integer(FirebirdInteger(Answer, Position + 1, 2));
        if Answer[Position] in Changes then
          Inc(Result, FirebirdInteger(Answer, Position + 3, Size));
        Inc(Position, 3 + Size);
      end;
    except
      on E: EFirebirdError do
      begin
        FSession.Note(E);
        raise;
      end;
    end;
  finally
    FSession.Leave;
  end;
end;
{$ENDREGION}

var
  StatementTexts: array[0..7] of TResStringItem;

initialization
  StatementTexts[0].Res := @SFirebirdTimeout; StatementTexts[0].Name := 'SFirebirdTimeout';
  StatementTexts[1].Res := @SFirebirdParamCount; StatementTexts[1].Name := 'SFirebirdParamCount';
  StatementTexts[2].Res := @SFirebirdParamTooLong; StatementTexts[2].Name := 'SFirebirdParamTooLong';
  StatementTexts[3].Res := @SFirebirdParamCharset; StatementTexts[3].Name := 'SFirebirdParamCharset';
  StatementTexts[4].Res := @SFirebirdNoCharset; StatementTexts[4].Name := 'SFirebirdNoCharset';
  StatementTexts[5].Res := @SFirebirdArrayParam; StatementTexts[5].Name := 'SFirebirdArrayParam';
  StatementTexts[6].Res := @SFirebirdTransactionSql; StatementTexts[6].Name := 'SFirebirdTransactionSql';
  StatementTexts[7].Res := @SFirebirdComparedDecimals; StatementTexts[7].Name := 'SFirebirdComparedDecimals';
  RegisterLangStrings('Data.Sql.Firebird.Statement', StatementTexts);

finalization
  UnregisterLangStrings(StatementTexts);

end.
