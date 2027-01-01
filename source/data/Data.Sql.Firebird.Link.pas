/// <summary>
///   What the Firebird driver asks of the way to the server, whatever that way is: attach, transactions, statements, blobs.
///   <c>Data.Sql.Firebird.Wire</c> talks to the server itself, <c>Data.Sql.Firebird.Client</c> goes through the client library.
/// </summary>
unit Data.Sql.Firebird.Link;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  { types of a column or parameter, without the bit that says it may be NULL }
  fbText = 452;
  fbVarying = 448;
  fbShort = 500;
  fbLong = 496;
  fbInt64 = 580;
  fbInt128 = 32752;
  fbFloat = 482;
  fbDouble = 480;
  fbDecFloat16 = 32760;
  fbDecFloat34 = 32762;
  fbTimestamp = 510;
  fbTime = 560;
  fbDate = 570;
  fbTimestampZone = 32754;
  fbTimestampZoneEx = 32748;
  fbTimeZone = 32756;
  fbTimeZoneEx = 32750;
  fbBlob = 520;
  fbArray = 540;
  fbQuad = 550;
  fbBoolean = 32764;
  fbNull = 32766;

  { character sets with a meaning of their own }
  fbCharsetNone = 0;
  fbCharsetOctets = 1;

  { kinds of statements }
  fbSelect = 1;
  fbInsert = 2;
  fbUpdate = 3;
  fbDelete = 4;
  fbDdl = 5;
  fbExecProcedure = 8;
  fbStartTransaction = 9;
  fbCommit = 10;
  fbRollback = 11;
  fbSelectForUpdate = 12;

  { what Cancel does }
  fbCancelDisable = 1;
  fbCancelEnable = 2;
  { ends the running statement }
  fbCancelRaise = 3;
  { drops the connection without asking the server }
  fbCancelAbort = 4;

  { error codes the driver looks for }
  gdsCancelled = 335544794;
  gdsNothingToCancel = 335544933;

type
  /// <summary>One column or parameter: what the server describes, or what the driver sends or asks for.</summary>
  TFirebirdVar = record
    SqlType: Integer;
    /// <summary>Of text: the character set in the low byte. Of a blob: 1 is text.</summary>
    SubType: Integer;
    /// <summary>The decimals as a negative number. Of a blob: its character set.</summary>
    Scale: Integer;
    /// <summary>In bytes.</summary>
    Length: Integer;
    Name: string;
    /// <summary>Where its value begins in <c>TFirebirdMessage.Data</c>.</summary>
    Offset: Integer;
    function Charset: Integer;
    function IsText: Boolean;
    /// <summary>Whether the value is bytes: a blob that is no text, or text of the character set OCTETS.</summary>
    function IsBinary: Boolean;
  end;

  /// <summary>The values of one row or of the parameters of a statement, in the layout of the client library: a VARCHAR
  ///   begins with its length in two bytes, numbers are little-endian.</summary>
  TFirebirdMessage = class
  public
    Vars: TArray<TFirebirdVar>;
    Data: TBytes;
    /// <summary>-1 where the value is NULL.</summary>
    Nulls: TArray<SmallInt>;
    /// <summary>What the link keeps for it.</summary>
    Native: TBytes;
    /// <summary>Gives each value its place and makes <c>Data</c>. The vars must not change afterwards.</summary>
    procedure Arrange;
    function At(AIndex: Integer): PByte; inline;
  end;

  /// <summary>A way to a Firebird server. Every call raises <c>EFirebirdError</c> when it fails.</summary>
  /// <remarks>One thread at a time; only <c>Cancel</c> may come from another.</remarks>
  IFirebirdLink = interface
    ['{5C0D3E5B-6F0A-4B53-9C39-7C6F0B8E2A41}']
    procedure Attach(const AName: string; const ADpb: TBytes; ACreate: Boolean);
    procedure Detach;
    function DatabaseInfo(const AItems: TBytes): TBytes;
    procedure Cancel(AKind: Integer);

    function StartTransaction(const ATpb: TBytes): UInt32;
    procedure EndTransaction(ATransaction: UInt32; ACommit: Boolean);

    function NewStatement: UInt32;
    procedure Prepare(ATransaction, AStatement: UInt32; const ASql: TBytes; ASqlDialect: Integer);
    function StatementInfo(AStatement: UInt32; const AItems: TBytes): TBytes;
    /// <summary>Runs a prepared statement. With <c>AOut</c> its one row is put there.</summary>
    procedure Execute(ATransaction, AStatement: UInt32; AIn, AOut: TFirebirdMessage);
    /// <summary>The next row. False: there is none.</summary>
    function Fetch(AStatement: UInt32; AOut: TFirebirdMessage): Boolean;
    procedure Drop(AStatement: UInt32);

    function CreateBlob(ATransaction: UInt32; out AId: Int64): UInt32;
    function OpenBlob(ATransaction: UInt32; AId: Int64): UInt32;
    function BlobLength(ABlob: UInt32): Int64;
    /// <summary>Reads at most ASize bytes (65535 at once). 0: the end.</summary>
    function ReadBlob(ABlob: UInt32; ATarget: PByte; ASize: Integer): Integer;
    procedure WriteBlob(ABlob: UInt32; ASource: PByte; ASize: Integer);
    procedure CloseBlob(ABlob: UInt32);
  end;

/// <summary>A little-endian signed number of 1 to 8 bytes, as the information blocks hold them.</summary>
function FirebirdInteger(const AData: TBytes; AOffset, ACount: Integer): Int64;

implementation

function TFirebirdVar.Charset: Integer;
begin
  Result := if SqlType = fbBlob then Scale and $FF else SubType and $FF;
end;

function TFirebirdVar.IsText: Boolean;
begin
  Result := (SqlType = fbText) or (SqlType = fbVarying);
end;

function TFirebirdVar.IsBinary: Boolean;
begin
  Result := if SqlType = fbBlob then SubType <> 1 else IsText and (Charset = fbCharsetOctets);
end;

procedure TFirebirdMessage.Arrange;
begin
  var Size := 0;
  for var I := 0 to High(Vars) do
  begin
    Vars[I].Offset := Size;
    var Bytes := Vars[I].Length + (if Vars[I].SqlType = fbVarying then 2 else 0);
    Size := (Size + Bytes + 7) and not 7;
  end;
  SetLength(Data, Size + 8);
  SetLength(Nulls, Length(Vars));
  Native := nil;
end;

function TFirebirdMessage.At(AIndex: Integer): PByte;
begin
  Result := @Data[Vars[AIndex].Offset];
end;

function FirebirdInteger(const AData: TBytes; AOffset, ACount: Integer): Int64;
begin
  Result := 0;
  if (ACount <= 0) or (AOffset + ACount > Length(AData)) then
    Exit;
  for var I := ACount - 1 downto 0 do
    Result := (Result shl 8) or AData[AOffset + I];
  if (ACount < 8) and (AData[AOffset + ACount - 1] >= $80) then
    Result := Result - (Int64(1) shl (8 * ACount));
end;

end.
