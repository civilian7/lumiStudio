/// <summary>
///   The way to a Firebird server through its client library: <c>fbclient.dll</c>, on Linux <c>libfbclient.so.2</c>. The
///   library is loaded at the first connection; 2.5 and later are known to work.
/// </summary>
unit Data.Sql.Firebird.Client;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Firebird.Link;
{$ENDREGION}

resourcestring
  SFirebirdClientMissing = 'Firebird 클라이언트 라이브러리(%s)를 찾을 수 없습니다. 프로그램 폴더에 두거나 Params 의 client 에 경로를 적으세요. 찾아본 곳: %s';
  SFirebirdClientUnfit = 'Firebird 클라이언트 라이브러리가 아니거나 너무 오래된 버전입니다(%s 가 없습니다): %s';

/// <summary>A link that goes through the client library.</summary>
/// <param name="ALibrary">
///   The path of the library. Empty: the one beside the program, else that of the Firebird installed on this PC, else the
///   one the system finds.
/// </param>
/// <exception cref="EFirebirdError">When there is no library, or it is not Firebird's.</exception>
function NewClientLink(const ALibrary: string): IFirebirdLink;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  System.Win.Registry,
  {$ENDIF}
  System.SyncObjs,
  System.Generics.Collections,
  System.Lang,
  Data.Sql.Firebird.Types;
{$ENDREGION}

type
  { ISC_STATUS is as wide as a pointer }
  TStatus = array[0..19] of NativeInt;
  PStatus = ^TStatus;
  PHandle32 = ^UInt32;

  { XSQLVAR and XSQLDA of ibase.h; the names in it are cut at 31 bytes and are not used }
  TXSqlVar = record
    SqlType, SqlScale, SqlSubType, SqlLen: SmallInt;
    SqlData: Pointer;
    SqlInd: PSmallInt;
    NameLength: SmallInt;
    Name: array[0..31] of AnsiChar;
    RelationLength: SmallInt;
    Relation: array[0..31] of AnsiChar;
    OwnerLength: SmallInt;
    Owner: array[0..31] of AnsiChar;
    AliasLength: SmallInt;
    Alias: array[0..31] of AnsiChar;
  end;
  PXSqlVar = ^TXSqlVar;

  TXSqlDa = record
    Version: SmallInt;
    Id: array[0..7] of AnsiChar;
    ByteCount: Integer;
    Allocated, Used: SmallInt;
    First: TXSqlVar;
  end;
  PXSqlDa = ^TXSqlDa;

  { the functions of the library that are used }
  TClientLibrary = class
  public
    Path: string;
    Attach: function(AStatus: PStatus; ANameLength: SmallInt; AName: PByte; ADb: PHandle32; ADpbLength: SmallInt; ADpb: PByte): NativeInt; cdecl;
    CreateDb: function(AStatus: PStatus; ANameLength: Word; AName: PByte; ADb: PHandle32; ADpbLength: SmallInt; ADpb: PByte; AType: Word): NativeInt; cdecl;
    Detach: function(AStatus: PStatus; ADb: PHandle32): NativeInt; cdecl;
    DatabaseInfo: function(AStatus: PStatus; ADb: PHandle32; AItemLength: SmallInt; AItems: PByte; ALength: SmallInt; ABuffer: PByte): NativeInt; cdecl;
    Start: function(AStatus: PStatus; ATr: PHandle32; ACount: SmallInt; AVector: Pointer): NativeInt; cdecl;
    Commit: function(AStatus: PStatus; ATr: PHandle32): NativeInt; cdecl;
    Rollback: function(AStatus: PStatus; ATr: PHandle32): NativeInt; cdecl;
    Allocate: function(AStatus: PStatus; ADb, AStmt: PHandle32): NativeInt; cdecl;
    Prepare: function(AStatus: PStatus; ATr, AStmt: PHandle32; ALength: Word; ASql: PByte; ADialect: Word; ADa: PXSqlDa): NativeInt; cdecl;
    StatementInfo: function(AStatus: PStatus; AStmt: PHandle32; AItemLength: SmallInt; AItems: PByte; ALength: SmallInt; ABuffer: PByte): NativeInt; cdecl;
    Execute2: function(AStatus: PStatus; ATr, AStmt: PHandle32; ADaVersion: Word; AIn, AOut: PXSqlDa): NativeInt; cdecl;
    Fetch: function(AStatus: PStatus; AStmt: PHandle32; ADaVersion: Word; ADa: PXSqlDa): NativeInt; cdecl;
    FreeStatement: function(AStatus: PStatus; AStmt: PHandle32; AOption: Word): NativeInt; cdecl;
    CreateBlob: function(AStatus: PStatus; ADb, ATr, ABlob: PHandle32; AId: PInt64; ABpbLength: SmallInt; ABpb: PByte): NativeInt; cdecl;
    OpenBlob: function(AStatus: PStatus; ADb, ATr, ABlob: PHandle32; AId: PInt64; ABpbLength: Word; ABpb: PByte): NativeInt; cdecl;
    BlobInfo: function(AStatus: PStatus; ABlob: PHandle32; AItemLength: SmallInt; AItems: PByte; ALength: SmallInt; ABuffer: PByte): NativeInt; cdecl;
    GetSegment: function(AStatus: PStatus; ABlob: PHandle32; AGot: PWord; ALength: Word; ABuffer: PByte): NativeInt; cdecl;
    PutSegment: function(AStatus: PStatus; ABlob: PHandle32; ALength: Word; ABuffer: PByte): NativeInt; cdecl;
    CloseBlob: function(AStatus: PStatus; ABlob: PHandle32): NativeInt; cdecl;
    Cancel: function(AStatus: PStatus; ADb: PHandle32; AOption: Word): NativeInt; cdecl;
    Interpret: function(ABuffer: PAnsiChar; ALength: UInt32; AVector: Pointer): Integer; cdecl;
    SqlState: procedure(AState: PAnsiChar; AStatus: PStatus); cdecl;
    constructor Create(const APath: string; AModule: HMODULE);
  end;

  TClientLink = class(TInterfacedObject, IFirebirdLink)
  private
    FLibrary: TClientLibrary;
    FDatabase: UInt32;
    procedure Check(AResult: NativeInt; const AStatus: TStatus);
    function Described(AMessage: TFirebirdMessage): PXSqlDa;
  public
    constructor Create(ALibrary: TClientLibrary);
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

const
  LibraryName = {$IFDEF MSWINDOWS}'fbclient.dll'{$ELSE}'libfbclient.so.2'{$ENDIF};
  { the version of XSQLDA, and of its use }
  DaVersion = 1;
  DropStatement = 2;
  { isc_segment: a piece of a segment, the rest follows; isc_segstr_eof: the end of the blob }
  gdsSegment = 335544366;
  gdsBlobEnd = 335544367;
  EndOfRows = 100;

{$REGION 'the library'}
{$IFNDEF MSWINDOWS}
const
  RTLD_NOW = 2;

function dlopen(AName: PAnsiChar; AFlags: Integer): Pointer; cdecl; external 'c';
function dlsym(AHandle: Pointer; AName: PAnsiChar): Pointer; cdecl; external 'c';
{$ENDIF}

function EntryOf(AModule: HMODULE; const AName: string): Pointer;
begin
  {$IFDEF MSWINDOWS}
  Result := Winapi.Windows.GetProcAddress(AModule, PAnsiChar(AnsiString(AName)));
  {$ELSE}
  Result := dlsym(Pointer(AModule), PAnsiChar(AnsiString(AName)));
  {$ENDIF}
end;

constructor TClientLibrary.Create(const APath: string; AModule: HMODULE);

  function Entry(const AName: string): Pointer;
  begin
    Result := EntryOf(AModule, AName);
    if Result = nil then
      raise EFirebirdError.Create(0, '', SRes(@SFirebirdClientUnfit, [AName, APath]));
  end;

begin
  inherited Create;
  Path := APath;
  @Attach := Entry('isc_attach_database');
  @CreateDb := Entry('isc_create_database');
  @Detach := Entry('isc_detach_database');
  @DatabaseInfo := Entry('isc_database_info');
  @Start := Entry('isc_start_multiple');
  @Commit := Entry('isc_commit_transaction');
  @Rollback := Entry('isc_rollback_transaction');
  @Allocate := Entry('isc_dsql_allocate_statement');
  @Prepare := Entry('isc_dsql_prepare');
  @StatementInfo := Entry('isc_dsql_sql_info');
  @Execute2 := Entry('isc_dsql_execute2');
  @Fetch := Entry('isc_dsql_fetch');
  @FreeStatement := Entry('isc_dsql_free_statement');
  @CreateBlob := Entry('isc_create_blob2');
  @OpenBlob := Entry('isc_open_blob2');
  @BlobInfo := Entry('isc_blob_info');
  @GetSegment := Entry('isc_get_segment');
  @PutSegment := Entry('isc_put_segment');
  @CloseBlob := Entry('isc_close_blob');
  @Cancel := Entry('fb_cancel_operation');
  @Interpret := Entry('fb_interpret');
  @SqlState := Entry('fb_sqlstate');
end;

var
  Lock: TCriticalSection;
  { by the path that was asked for }
  Libraries: TObjectDictionary<string, TClientLibrary>;

function Load(const APath: string): HMODULE;
begin
  {$IFDEF MSWINDOWS}
  { a full path: what the library itself needs is looked for beside it. A bare name: System32 and the program's folder
    only, never the current folder }
  Result := if ExtractFilePath(APath) <> '' then LoadLibraryEx(PChar(APath), 0, LOAD_WITH_ALTERED_SEARCH_PATH)
    else LoadLibraryEx(PChar(APath), 0, LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
  {$ELSE}
  Result := HMODULE(dlopen(PAnsiChar(UTF8Encode(APath)), RTLD_NOW));
  {$ENDIF}
end;

{ where to look when no path is given, the first one first }
function Places: TArray<string>;
begin
  Result := [ExtractFilePath(ParamStr(0)) + LibraryName];
  {$IFDEF MSWINDOWS}
  var Registry := TRegistry.Create(KEY_READ or KEY_WOW64_64KEY);
  try
    Registry.RootKey := HKEY_LOCAL_MACHINE;
    if Registry.OpenKeyReadOnly('SOFTWARE\Firebird Project\Firebird Server\Instances') and
      Registry.ValueExists('DefaultInstance') then
    begin
      var Folder := IncludeTrailingPathDelimiter(Registry.ReadString('DefaultInstance'));
      { 3.0 and later, then 2.5 }
      Result := Result + [Folder + LibraryName, Folder + 'bin\' + LibraryName];
    end;
  finally
    Registry.Free;
  end;
  Result := Result + [LibraryName];
  {$ELSE}
  Result := Result + [LibraryName, 'libfbclient.so', '/opt/firebird/lib/' + LibraryName];
  {$ENDIF}
end;

function LibraryAt(const AAsked: string): TClientLibrary;
begin
  Lock.Enter;
  try
    if Libraries.TryGetValue(AAsked, Result) then
      Exit;

    var Candidates := if AAsked <> '' then TArray<string>.Create(AAsked) else Places;
    for var Candidate in Candidates do
    begin
      if (ExtractFilePath(Candidate) <> '') and not FileExists(Candidate) then
        Continue;
      var Module := Load(Candidate);
      if Module = 0 then
        Continue;
      { never unloaded: the library has threads of its own that must not lose their code }
      Result := TClientLibrary.Create(Candidate, Module);
      Libraries.Add(AAsked, Result);
      Exit;
    end;
    raise EFirebirdError.Create(0, '', SRes(@SFirebirdClientMissing, [LibraryName, string.Join(', ', Candidates)]));
  finally
    Lock.Leave;
  end;
end;

function NewClientLink(const ALibrary: string): IFirebirdLink;
begin
  Result := TClientLink.Create(LibraryAt(ALibrary));
end;
{$ENDREGION}

{$REGION 'TClientLink'}
constructor TClientLink.Create(ALibrary: TClientLibrary);
begin
  inherited Create;
  FLibrary := ALibrary;
end;

{ a message comes in the character set of the session, or of the PC when there is no session yet }
function MessageText(const ABytes: TBytes): string;
begin
  Result := TEncoding.UTF8.GetString(ABytes);
  if Pos(#$FFFD, Result) > 0 then
    Result := TEncoding.ANSI.GetString(ABytes);
end;

procedure TClientLink.Check(AResult: NativeInt; const AStatus: TStatus);
var
  Buffer: array[0..2047] of AnsiChar;
  State: array[0..7] of AnsiChar;
begin
  { AResult is the second word of the status: 0 too when there is only a warning }
  if (AStatus[0] <> 1) or (AStatus[1] = 0) then
    Exit;

  var Text := '';
  var Vector: Pointer := @AStatus;
  while True do
  begin
    var Count := FLibrary.Interpret(@Buffer[0], SizeOf(Buffer), @Vector);
    if Count <= 0 then
      Break;
    var Bytes: TBytes;
    SetLength(Bytes, Count);
    Move(Buffer[0], Bytes[0], Count);
    Text := Text + (if Text = '' then '' else sLineBreak) + MessageText(Bytes).Trim;
  end;

  FillChar(State, SizeOf(State), 0);
  FLibrary.SqlState(@State[0], @AStatus);
  raise EFirebirdError.Create(Integer(AStatus[1]), string(AnsiString(PAnsiChar(@State[0]))), Text);
end;

procedure TClientLink.Attach(const AName: string; const ADpb: TBytes; ACreate: Boolean);
var
  Status: TStatus;
begin
  FillChar(Status, SizeOf(Status), 0);
  var Name := TEncoding.UTF8.GetBytes(AName);
  var Handle: UInt32 := 0;
  if ACreate then
    Check(FLibrary.CreateDb(@Status, Length(Name), PByte(Name), @Handle, Length(ADpb), PByte(ADpb), 0), Status)
  else
    Check(FLibrary.Attach(@Status, Length(Name), PByte(Name), @Handle, Length(ADpb), PByte(ADpb)), Status);
  FDatabase := Handle;
end;

procedure TClientLink.Detach;
var
  Status: TStatus;
begin
  if FDatabase = 0 then
    Exit;
  FillChar(Status, SizeOf(Status), 0);
  var Handle := FDatabase;
  FDatabase := 0;
  Check(FLibrary.Detach(@Status, @Handle), Status);
end;

function TClientLink.DatabaseInfo(const AItems: TBytes): TBytes;
var
  Status: TStatus;
begin
  FillChar(Status, SizeOf(Status), 0);
  SetLength(Result, 1024);
  Check(FLibrary.DatabaseInfo(@Status, @FDatabase, Length(AItems), PByte(AItems), Length(Result), PByte(Result)), Status);
end;

procedure TClientLink.Cancel(AKind: Integer);
var
  Status: TStatus;
begin
  if FDatabase = 0 then
    Exit;
  FillChar(Status, SizeOf(Status), 0);
  Check(FLibrary.Cancel(@Status, @FDatabase, AKind), Status);
end;

function TClientLink.StartTransaction(const ATpb: TBytes): UInt32;
type
  { ISC_TEB }
  TBlock = record
    Database: PHandle32;
    Length: Integer;
    Options: PByte;
  end;
var
  Status: TStatus;
  Block: TBlock;
begin
  FillChar(Status, SizeOf(Status), 0);
  Block.Database := @FDatabase;
  Block.Length := Length(ATpb);
  Block.Options := PByte(ATpb);
  Result := 0;
  Check(FLibrary.Start(@Status, @Result, 1, @Block), Status);
end;

procedure TClientLink.EndTransaction(ATransaction: UInt32; ACommit: Boolean);
var
  Status: TStatus;
begin
  FillChar(Status, SizeOf(Status), 0);
  if ACommit then
    Check(FLibrary.Commit(@Status, @ATransaction), Status)
  else
    Check(FLibrary.Rollback(@Status, @ATransaction), Status);
end;

function TClientLink.NewStatement: UInt32;
var
  Status: TStatus;
begin
  FillChar(Status, SizeOf(Status), 0);
  Result := 0;
  Check(FLibrary.Allocate(@Status, @FDatabase, @Result), Status);
end;

procedure TClientLink.Prepare(ATransaction, AStatement: UInt32; const ASql: TBytes; ASqlDialect: Integer);
var
  Status: TStatus;
begin
  FillChar(Status, SizeOf(Status), 0);
  { the length 0: the text ends with #0, and may be longer than the 64 KB a Word tells }
  var Text := ASql + [0];
  Check(FLibrary.Prepare(@Status, @ATransaction, @AStatement, 0, PByte(Text), ASqlDialect, nil), Status);
end;

function TClientLink.StatementInfo(AStatement: UInt32; const AItems: TBytes): TBytes;
var
  Status: TStatus;
begin
  FillChar(Status, SizeOf(Status), 0);
  SetLength(Result, High(SmallInt));
  Check(FLibrary.StatementInfo(@Status, @AStatement, Length(AItems), PByte(AItems), Length(Result), PByte(Result)), Status);
end;

function TClientLink.Described(AMessage: TFirebirdMessage): PXSqlDa;
begin
  if AMessage = nil then
    Exit(nil);
  if AMessage.Native = nil then
  begin
    var Count := Length(AMessage.Vars);
    SetLength(AMessage.Native, SizeOf(TXSqlDa) + Count * SizeOf(TXSqlVar));
    Result := PXSqlDa(PByte(AMessage.Native));
    Result.Version := DaVersion;
    Result.Allocated := Count;
    Result.Used := Count;
    var Each: PXSqlVar := @Result.First;
    for var I := 0 to Count - 1 do
    begin
      { the lowest bit: it may be NULL }
      Each.SqlType := SmallInt(AMessage.Vars[I].SqlType or 1);
      Each.SqlScale := AMessage.Vars[I].Scale;
      Each.SqlSubType := SmallInt(AMessage.Vars[I].SubType);
      Each.SqlLen := AMessage.Vars[I].Length;
      Each.SqlData := AMessage.At(I);
      Each.SqlInd := @AMessage.Nulls[I];
      Inc(Each);
    end;
  end;
  Result := PXSqlDa(PByte(AMessage.Native));
end;

procedure TClientLink.Execute(ATransaction, AStatement: UInt32; AIn, AOut: TFirebirdMessage);
var
  Status: TStatus;
begin
  FillChar(Status, SizeOf(Status), 0);
  Check(FLibrary.Execute2(@Status, @ATransaction, @AStatement, DaVersion, Described(AIn), Described(AOut)), Status);
end;

function TClientLink.Fetch(AStatement: UInt32; AOut: TFirebirdMessage): Boolean;
var
  Status: TStatus;
begin
  Status[0] := 0;
  Status[1] := 0;
  var Answer := FLibrary.Fetch(@Status, @AStatement, DaVersion, Described(AOut));
  if Answer = EndOfRows then
    Exit(False);
  if Answer <> 0 then
    Check(Answer, Status);
  Result := True;
end;

procedure TClientLink.Drop(AStatement: UInt32);
var
  Status: TStatus;
begin
  FillChar(Status, SizeOf(Status), 0);
  Check(FLibrary.FreeStatement(@Status, @AStatement, DropStatement), Status);
end;

function TClientLink.CreateBlob(ATransaction: UInt32; out AId: Int64): UInt32;
var
  Status: TStatus;
begin
  FillChar(Status, SizeOf(Status), 0);
  Result := 0;
  AId := 0;
  Check(FLibrary.CreateBlob(@Status, @FDatabase, @ATransaction, @Result, @AId, 0, nil), Status);
end;

function TClientLink.OpenBlob(ATransaction: UInt32; AId: Int64): UInt32;
var
  Status: TStatus;
begin
  FillChar(Status, SizeOf(Status), 0);
  Result := 0;
  Check(FLibrary.OpenBlob(@Status, @FDatabase, @ATransaction, @Result, @AId, 0, nil), Status);
end;

function TClientLink.BlobLength(ABlob: UInt32): Int64;
const
  TotalLength = 6;
var
  Status: TStatus;
begin
  FillChar(Status, SizeOf(Status), 0);
  var Items := TBytes.Create(TotalLength);
  var Answer: TBytes;
  SetLength(Answer, 32);
  Check(FLibrary.BlobInfo(@Status, @ABlob, 1, PByte(Items), Length(Answer), PByte(Answer)), Status);
  Result := if Answer[0] = TotalLength then FirebirdInteger(Answer, 3, FirebirdInteger(Answer, 1, 2)) else 0;
end;

function TClientLink.ReadBlob(ABlob: UInt32; ATarget: PByte; ASize: Integer): Integer;
var
  Status: TStatus;
  Got: Word;
begin
  if ASize > High(Word) then
    ASize := High(Word);
  { an empty segment is not the end }
  while True do
  begin
    FillChar(Status, SizeOf(Status), 0);
    Got := 0;
    var Answer := FLibrary.GetSegment(@Status, @ABlob, @Got, ASize, ATarget);
    if Answer = gdsBlobEnd then
      Exit(0);
    if (Answer <> 0) and (Answer <> gdsSegment) then
      Check(Answer, Status);
    if Got > 0 then
      Exit(Got);
  end;
end;

procedure TClientLink.WriteBlob(ABlob: UInt32; ASource: PByte; ASize: Integer);
const
  Piece = 32768;
var
  Status: TStatus;
begin
  while ASize > 0 do
  begin
    FillChar(Status, SizeOf(Status), 0);
    var Count := if ASize > Piece then Piece else ASize;
    Check(FLibrary.PutSegment(@Status, @ABlob, Count, ASource), Status);
    Inc(ASource, Count);
    Dec(ASize, Count);
  end;
end;

procedure TClientLink.CloseBlob(ABlob: UInt32);
var
  Status: TStatus;
begin
  FillChar(Status, SizeOf(Status), 0);
  Check(FLibrary.CloseBlob(@Status, @ABlob), Status);
end;
{$ENDREGION}

var
  ClientTexts: array[0..1] of TResStringItem;

initialization
  Lock := TCriticalSection.Create;
  Libraries := TObjectDictionary<string, TClientLibrary>.Create([doOwnsValues]);
  ClientTexts[0].Res := @SFirebirdClientMissing; ClientTexts[0].Name := 'SFirebirdClientMissing';
  ClientTexts[1].Res := @SFirebirdClientUnfit; ClientTexts[1].Name := 'SFirebirdClientUnfit';
  RegisterLangStrings('Data.Sql.Firebird.Client', ClientTexts);

finalization
  UnregisterLangStrings(ClientTexts);
  Libraries.Free;
  Lock.Free;

end.
