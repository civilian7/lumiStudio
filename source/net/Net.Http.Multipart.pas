unit Net.Http.Multipart;

{ multipart/form-data (RFC 7578, RFC 2046). The reader takes bytes in pieces of any size and answers with events; it
  neither collects a part's data nor writes a file: where a part goes is its user's business. The writer is a stream
  whose size is known before it is read. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Net.Types,
  Net.Http.Headers;
{$ENDREGION}

type
  /// <summary>Head of one part.</summary>
  TMultipartPart = record
    Name: string;
    /// <summary>The sender's file name: last segment only, control characters as '_'. Do not use it in a disk path.</summary>
    FileName: string;
    ContentType: string;
    /// <summary>A part with a file name or Content-Type is a file, even if the name is empty text (a file field with no
/// selection).</summary>
    IsFile: Boolean;
    Headers: THttpHeaders;
  end;

  TMultipartEventKind = (mePartBegin, meData, mePartEnd, meEnd, meFailed);

  /// <summary>One event of the reader. The data bytes are usable only until the next Feed and while the buffer put in is
/// alive.</summary>
  TMultipartEvent = record
    Kind: TMultipartEventKind;
    Data: PByte;
    Count: Integer;
    /// <summary>For mePartBegin, the index in Parts.</summary>
    PartNo: Integer;
  end;

  /// <summary>Limits. 0 is none.</summary>
  TMultipartLimits = record
    MaxParts: Integer;
    MaxPartHeadBytes: Integer;
    MaxPartBytes: Int64;
    /// <summary>1,024 parts, 64 KiB part head, no part size limit (the body limit already applies).</summary>
    class function Standard: TMultipartLimits; static;
  end;

  /// <summary>Takes a multipart body in pieces and turns it into events. Used by one thread at a time.</summary>
  TMultipartReader = class
  strict private type
    TStage = (msPreamble, msAfterBoundary, msClosing, msPadding, msLineFeed, msHead, msData, msDone, msFailed);
  strict private
    FLimits: TMultipartLimits;
    FStage: TStage;
    { CR LF "--" boundary }
    FDelimiter: TBytes;
    FMatched: Integer;
    FHead: TBytes;
    FHeadUsed: Integer;
    FPartCount: Integer;
    FPartBytes: Int64;
    FEvents: TArray<TMultipartEvent>;
    FEventCount: Integer;
    FParts: TArray<TMultipartPart>;
    FPartsUsed: Integer;
    FError: TNetError;
    procedure Fail(AKind: TNetFailure; const AText: string);
    procedure AddEvent(AKind: TMultipartEventKind; AData: PByte = nil; ACount: Integer = 0; APartNo: Integer = -1);
    procedure AddData(AData: PByte; ACount: Integer);
    function ScanData(AData: PByte; ACount: Integer): Integer;
    procedure TakeAfterBoundary(AValue: Byte);
    procedure TakeHeadByte(AValue: Byte);
    procedure FinishHead;
    function GetEvent(APosition: Integer): TMultipartEvent;
    function GetPart(APosition: Integer): TMultipartPart;
  public
    /// <summary>For a bad boundary the first Feed gives a failure event (not an exception).</summary>
    constructor Create(const ABoundary: string); overload;
    constructor Create(const ABoundary: string; const ALimits: TMultipartLimits); overload;
    /// <summary>Puts in bytes. The event list is replaced with the one for this call.</summary>
    procedure Feed(AData: PByte; ACount: Integer);
    /// <summary>Whether the closing boundary has been seen.</summary>
    function Complete: Boolean;
    function Failed: Boolean;
    property Error: TNetError read FError;
    property EventCount: Integer read FEventCount;
    property Events[APosition: Integer]: TMultipartEvent read GetEvent;
    /// <summary>Head of a part that started in this Feed.</summary>
    property Parts[APosition: Integer]: TMultipartPart read GetPart;
  end;

  /// <summary>A stream that builds a multipart body. Read after adding all parts. The size is known in advance and it can
/// be rewound to the start.</summary>
  TMultipartStream = class(TStream)
  strict private type
    TPiece = record
      Bytes: TBytes;
      Source: TStream;
      SourceStart: Int64;
      Size: Int64;
      Owned: Boolean;
    end;
  strict private
    FBoundary: string;
    FPieces: TArray<TPiece>;
    FSize: Int64;
    FPosition: Int64;
    FPieceNo: Integer;
    FPieceOffset: Int64;
    FClosed: Boolean;
    procedure AddPiece(const ABytes: TBytes; ASource: TStream; ASize: Int64; AOwned: Boolean);
    procedure AddPartHead(const AName, AFileName, AContentType: string; AIsFile: Boolean);
    procedure CheckOpen;
    procedure Close;
  protected
    function GetSize: Int64; override;
  public
    /// <summary>Makes a random boundary if none is given. An invalid boundary raises.</summary>
    constructor Create(const ABoundary: string = '');
    destructor Destroy; override;
    procedure AddField(const AName, AValue: string);
    procedure AddBytes(const AName, AFileName, AContentType: string; const AData: TBytes);
    /// <summary>Adds from the current position to the end of the stream as a file part. With AOwned it is freed
/// together.</summary>
    procedure AddStream(const AName, AFileName, AContentType: string; ASource: TStream; AOwned: Boolean);
    function Read(var ABuffer; ACount: LongInt): LongInt; override;
    function Write(const ABuffer; ACount: LongInt): LongInt; override;
    /// <summary>You can only query size and position or rewind to the start.</summary>
    function Seek(const AOffset: Int64; AOrigin: TSeekOrigin): Int64; override;
    /// <summary>The value for the Content-Type header.</summary>
    function ContentType: string;
    property Boundary: string read FBoundary;
  end;

/// <summary>Whether it is a usable boundary: 1 to 70 printable ASCII characters, not ending with a space.</summary>
function IsMultipartBoundary(const AText: string): Boolean;
/// <summary>Extracts the boundary if Content-Type is multipart/form-data.</summary>
function TryGetMultipartBoundary(const AContentType: string; out ABoundary: string): Boolean;

implementation

{$REGION 'uses'}
uses
  Net.Text;
{$ENDREGION}

const
  CarriageReturn = 13;
  LineFeed = 10;

function IsMultipartBoundary(const AText: string): Boolean;
begin
  Result := (Length(AText) >= 1) and (Length(AText) <= 70) and (AText[Length(AText)] <> ' ');
  for var Letter in AText do
    if (Letter < ' ') or (Letter > '~') then
      Exit(False);
end;

function TryGetMultipartBoundary(const AContentType: string; out ABoundary: string): Boolean;
begin
  ABoundary := '';
  Result := SameAsciiText(HeaderMainValue(AContentType), 'multipart/form-data')
    and TryGetParameter(AContentType, 'boundary', ABoundary) and IsMultipartBoundary(ABoundary);
end;

{ TMultipartLimits }

class function TMultipartLimits.Standard: TMultipartLimits;
begin
  Result.MaxParts := 1024;
  Result.MaxPartHeadBytes := 64 * 1024;
  Result.MaxPartBytes := 0;
end;

{ TMultipartReader }

constructor TMultipartReader.Create(const ABoundary: string);
begin
  Create(ABoundary, TMultipartLimits.Standard);
end;

constructor TMultipartReader.Create(const ABoundary: string; const ALimits: TMultipartLimits);
begin
  inherited Create;
  FLimits := ALimits;
  FError := TNetError.None;
  if not IsMultipartBoundary(ABoundary) then
  begin
    FError := TNetError.Make(nfProtocol, 'multipart: the boundary is not valid');
    Exit;
  end;

  FDelimiter := TextToUtf8(#13#10'--' + ABoundary);
  { the first boundary may stand at the very beginning, as if a line had ended there }
  FMatched := 2;
end;

procedure TMultipartReader.AddEvent(AKind: TMultipartEventKind; AData: PByte; ACount: Integer; APartNo: Integer);
begin
  if FEventCount = Length(FEvents) then
    SetLength(FEvents, FEventCount * 2 + 8);
  FEvents[FEventCount].Kind := AKind;
  FEvents[FEventCount].Data := AData;
  FEvents[FEventCount].Count := ACount;
  FEvents[FEventCount].PartNo := APartNo;
  Inc(FEventCount);
end;

procedure TMultipartReader.Fail(AKind: TNetFailure; const AText: string);
begin
  FError := TNetError.Make(AKind, 'multipart: ' + AText);
  FStage := msFailed;
  AddEvent(meFailed);
end;

procedure TMultipartReader.AddData(AData: PByte; ACount: Integer);
begin
  if (ACount = 0) or (FStage <> msData) then
    Exit;

  Inc(FPartBytes, ACount);
  if (FLimits.MaxPartBytes > 0) and (FPartBytes > FLimits.MaxPartBytes) then
    Fail(nfTooLarge, 'a part is over its limit')
  else
    AddEvent(meData, AData, ACount);
end;

{ Looks for the delimiter in the preamble or in a part's data; answers how many bytes it used. CR stands nowhere in
  the delimiter but first, so a match that breaks off can only begin again at the very byte that broke it, and the
  bytes held back from earlier pieces are always the beginning of the delimiter itself. }
function TMultipartReader.ScanData(AData: PByte; ACount: Integer): Integer;
begin
  { how much of the match lies in earlier pieces }
  var Held := FMatched;
  var RunStart := 0;
  var Position := 0;
  while Position < ACount do
  begin
    if AData[Position] = FDelimiter[FMatched] then
    begin
      Inc(FMatched);
      Inc(Position);
      if FMatched < Length(FDelimiter) then
        Continue;

      { the run ends where the delimiter begins }
      if Held = 0 then
        AddData(AData + RunStart, Position - Length(FDelimiter) - RunStart);
      if FStage = msFailed then
        Exit(ACount);
      if FStage = msData then
        AddEvent(mePartEnd);
      FMatched := 0;
      FStage := msAfterBoundary;
      Exit(Position);
    end;

    if Held > 0 then
    begin
      { what was held back is data after all; its bytes are those of the delimiter }
      AddData(@FDelimiter[0], Held);
      if FStage = msFailed then
        Exit(ACount);
      Held := 0;
      RunStart := 0;
    end;
    if FMatched > 0 then
      FMatched := 0
    else
    begin
      { no match running: straight to the next CR }
      Inc(Position);
      var Skipped := IndexByte(AData[Position], ACount - Position, CarriageReturn);
      if Skipped < 0 then
        Position := ACount
      else
        Inc(Position, Skipped);
    end;
  end;

  if Held = 0 then
    AddData(AData + RunStart, ACount - FMatched - RunStart);
  Result := ACount;
end;

procedure TMultipartReader.TakeAfterBoundary(AValue: Byte);
begin
  case FStage of
    msAfterBoundary, msPadding:
      if AValue = CarriageReturn then
        FStage := msLineFeed
      else if (AValue = 32) or (AValue = 9) then
        FStage := msPadding
      else if (AValue = Ord('-')) and (FStage = msAfterBoundary) then
        FStage := msClosing
      else
        Fail(nfProtocol, 'something follows a boundary');
    msClosing:
      if AValue = Ord('-') then
      begin
        FStage := msDone;
        AddEvent(meEnd);
      end
      else
        Fail(nfProtocol, 'something follows a boundary');
    msLineFeed:
      if AValue <> LineFeed then
        Fail(nfProtocol, 'a line ends with a bare CR')
      else if (FLimits.MaxParts > 0) and (FPartCount >= FLimits.MaxParts) then
        Fail(nfTooLarge, 'too many parts')
      else
      begin
        Inc(FPartCount);
        FHeadUsed := 0;
        FPartBytes := 0;
        FStage := msHead;
      end;
  else
    { the other stages do not come here }
  end;
end;

procedure TMultipartReader.TakeHeadByte(AValue: Byte);
begin
  var AfterReturn := (FHeadUsed > 0) and (FHead[FHeadUsed - 1] = CarriageReturn);
  if AfterReturn <> (AValue = LineFeed) then
  begin
    Fail(nfProtocol, 'a bare CR or LF in the head of a part');
    Exit;
  end;
  if (FLimits.MaxPartHeadBytes > 0) and (FHeadUsed >= FLimits.MaxPartHeadBytes) then
  begin
    Fail(nfTooLarge, 'the head of a part is over its limit');
    Exit;
  end;

  if FHeadUsed = Length(FHead) then
    SetLength(FHead, FHeadUsed * 2 + 256);
  FHead[FHeadUsed] := AValue;
  Inc(FHeadUsed);

  { an empty line: CR LF alone, or right after another line's end }
  if AfterReturn and ((FHeadUsed = 2) or ((FHeadUsed >= 4) and (FHead[FHeadUsed - 3] = LineFeed))) then
    FinishHead;
end;

{ the last segment of whatever path a client sent, without control characters }
function CleanFileName(const AText: string): string;
begin
  var Start := Length(AText);
  while (Start > 0) and (AText[Start] <> '/') and (AText[Start] <> '\') do
    Dec(Start);
  Result := Copy(AText, Start + 1, MaxInt);
  for var I := 1 to Length(Result) do
    if (Result[I] < ' ') or (Result[I] = #127) then
      Result[I] := '_';
  if (Result = '.') or (Result = '..') then
    Result := '';
end;

procedure TMultipartReader.FinishHead;
var
  Part: TMultipartPart;
  Extended, Decoded: string;
begin
  { forms carry names in UTF-8 as they are (RFC 7578 5.1) }
  Part := Default(TMultipartPart);
  Part.Headers := ParseHeaderBlock(Utf8ToText(PByte(Pointer(FHead)), FHeadUsed));
  var Disposition := Part.Headers['Content-Disposition'];
  if Disposition = '' then
  begin
    Fail(nfProtocol, 'a part without Content-Disposition');
    Exit;
  end;

  TryGetParameter(Disposition, 'name', Part.Name, bsQuoteOnly);
  Part.IsFile := TryGetParameter(Disposition, 'filename', Part.FileName, bsQuoteOnly)
    or Part.Headers.Has('Content-Type');
  if TryGetParameter(Disposition, 'filename*', Extended) then
  begin
    { one that cannot be read gives no name, but it still says that this is a file }
    Part.IsFile := True;
    if TryDecodeExtendedValue(Extended, Decoded) then
      Part.FileName := Decoded;
  end;
  Part.FileName := CleanFileName(Part.FileName);
  Part.ContentType := Part.Headers['Content-Type'];

  if FPartsUsed = Length(FParts) then
    SetLength(FParts, FPartsUsed * 2 + 4);
  FParts[FPartsUsed] := Part;
  AddEvent(mePartBegin, nil, 0, FPartsUsed);
  Inc(FPartsUsed);
  FStage := msData;
  FMatched := 0;
end;

procedure TMultipartReader.Feed(AData: PByte; ACount: Integer);
begin
  FEventCount := 0;
  for var I := 0 to FPartsUsed - 1 do
    FParts[I] := Default(TMultipartPart);
  FPartsUsed := 0;

  { a bad boundary is told here once, not by an exception in the constructor }
  if (FStage <> msFailed) and not FError.Ok then
  begin
    FStage := msFailed;
    AddEvent(meFailed);
  end;

  var Position := 0;
  while Position < ACount do
    case FStage of
      msPreamble, msData:
        Inc(Position, ScanData(AData + Position, ACount - Position));
      msHead:
        begin
          TakeHeadByte(AData[Position]);
          Inc(Position);
        end;
      msDone, msFailed:
        Exit;
    else
      TakeAfterBoundary(AData[Position]);
      Inc(Position);
    end;
end;

function TMultipartReader.Complete: Boolean;
begin
  Result := FStage = msDone;
end;

function TMultipartReader.Failed: Boolean;
begin
  Result := not FError.Ok;
end;

function TMultipartReader.GetEvent(APosition: Integer): TMultipartEvent;
begin
  if (APosition < 0) or (APosition >= FEventCount) then
    raise ERangeError.CreateFmt('no event %d of %d', [APosition, FEventCount]);
  Result := FEvents[APosition];
end;

function TMultipartReader.GetPart(APosition: Integer): TMultipartPart;
begin
  if (APosition < 0) or (APosition >= FPartsUsed) then
    raise ERangeError.CreateFmt('no part %d of %d', [APosition, FPartsUsed]);
  Result := FParts[APosition];
end;

{ TMultipartStream }

function RandomBoundary: string;
var
  First, Second: TGUID;
begin
  { 244 random bits: no need to look whether the data holds it }
  CreateGUID(First);
  CreateGUID(Second);
  Result := 'lumi-';
  for var Letter in GUIDToString(First) + GUIDToString(Second) do
    if (Letter <> '{') and (Letter <> #125) and (Letter <> '-') then
      Result := Result + Letter;
end;

constructor TMultipartStream.Create(const ABoundary: string);
begin
  inherited Create;
  FBoundary := ABoundary;
  if FBoundary = '' then
    FBoundary := RandomBoundary
  else if not IsMultipartBoundary(FBoundary) then
    raise ENetError.Create('multipart: the boundary is not valid');
end;

destructor TMultipartStream.Destroy;
begin
  for var I := 0 to High(FPieces) do
    if FPieces[I].Owned then
      FPieces[I].Source.Free;
  inherited;
end;

procedure TMultipartStream.AddPiece(const ABytes: TBytes; ASource: TStream; ASize: Int64; AOwned: Boolean);
begin
  SetLength(FPieces, Length(FPieces) + 1);
  FPieces[High(FPieces)].Bytes := ABytes;
  FPieces[High(FPieces)].Source := ASource;
  if ASource <> nil then
    FPieces[High(FPieces)].SourceStart := ASource.Position;
  FPieces[High(FPieces)].Size := ASize;
  FPieces[High(FPieces)].Owned := AOwned;
  Inc(FSize, ASize);
end;

procedure TMultipartStream.CheckOpen;
begin
  if FClosed then
    raise ENetError.Create('multipart: parts cannot be added once the body is being read');
end;

function Quoted(const AText: string): string;
begin
  Result := '"' + StringReplace(StringReplace(AText, '\', '\' + '\', [rfReplaceAll]), '"', '\"', [rfReplaceAll]) + '"';
end;

procedure TMultipartStream.AddPartHead(const AName, AFileName, AContentType: string; AIsFile: Boolean);
begin
  if not IsLineSafe(AName) or not IsLineSafe(AContentType) then
    raise ENetError.Create('multipart: CR, LF or NUL in a name or a content type');

  var Head := '--' + FBoundary + #13#10'Content-Disposition: form-data; name=' + Quoted(AName);
  if AIsFile then
  begin
    { a file name comes from a disk, not from the program: what cannot be sent is replaced, as the reader does }
    var FileName := AFileName;
    for var I := 1 to Length(FileName) do
      if (FileName[I] < ' ') or (FileName[I] = #127) then
        FileName[I] := '_';
    Head := Head + '; filename=' + Quoted(FileName) + #13#10'Content-Type: '
      + (if AContentType = '' then 'application/octet-stream' else AContentType);
  end;
  var Encoded := TextToUtf8(Head + #13#10#13#10);
  AddPiece(Encoded, nil, Length(Encoded), False);
end;

procedure TMultipartStream.AddField(const AName, AValue: string);
begin
  CheckOpen;
  AddPartHead(AName, '', '', False);
  var Encoded := TextToUtf8(AValue + #13#10);
  AddPiece(Encoded, nil, Length(Encoded), False);
end;

procedure TMultipartStream.AddBytes(const AName, AFileName, AContentType: string; const AData: TBytes);
begin
  CheckOpen;
  AddPartHead(AName, AFileName, AContentType, True);
  AddPiece(AData, nil, Length(AData), False);
  AddPiece([CarriageReturn, LineFeed], nil, 2, False);
end;

procedure TMultipartStream.AddStream(const AName, AFileName, AContentType: string; ASource: TStream; AOwned: Boolean);
begin
  CheckOpen;
  AddPartHead(AName, AFileName, AContentType, True);
  AddPiece([], ASource, ASource.Size - ASource.Position, AOwned);
  AddPiece([CarriageReturn, LineFeed], nil, 2, False);
end;

procedure TMultipartStream.Close;
begin
  if FClosed then
    Exit;
  var Encoded := TextToUtf8('--' + FBoundary + '--'#13#10);
  AddPiece(Encoded, nil, Length(Encoded), False);
  FClosed := True;
end;

function TMultipartStream.GetSize: Int64;
begin
  Close;
  Result := FSize;
end;

function TMultipartStream.Read(var ABuffer; ACount: LongInt): LongInt;
begin
  Close;
  Result := 0;
  var Target := PByte(@ABuffer);
  while (Result < ACount) and (FPieceNo < Length(FPieces)) do
  begin
    var Left := FPieces[FPieceNo].Size - FPieceOffset;
    if Left = 0 then
    begin
      Inc(FPieceNo);
      FPieceOffset := 0;
      Continue;
    end;

    var Portion := ACount - Result;
    if Portion > Left then
      Portion := Integer(Left);
    if FPieces[FPieceNo].Source = nil then
      Move(FPieces[FPieceNo].Bytes[FPieceOffset], Target[Result], Portion)
    else
    begin
      if FPieceOffset = 0 then
        FPieces[FPieceNo].Source.Position := FPieces[FPieceNo].SourceStart;
      Portion := FPieces[FPieceNo].Source.Read(Target[Result], Portion);
      { the length has been promised already }
      if Portion <= 0 then
        raise ENetError.Create('multipart: a source stream is shorter than it was');
    end;
    Inc(Result, Portion);
    Inc(FPieceOffset, Portion);
    Inc(FPosition, Portion);
  end;
end;

function TMultipartStream.Write(const ABuffer; ACount: LongInt): LongInt;
begin
  Result := 0;
  raise ENetError.Create('multipart: the body can only be read');
end;

function TMultipartStream.Seek(const AOffset: Int64; AOrigin: TSeekOrigin): Int64;
begin
  case AOrigin of
    soBeginning: Result := AOffset;
    soCurrent: Result := FPosition + AOffset;
  else
    Result := GetSize + AOffset;
  end;
  if Result = FPosition then
    Exit;
  if Result <> 0 then
    raise ENetError.Create('multipart: the body can only be rewound to its beginning');

  FPosition := 0;
  FPieceNo := 0;
  FPieceOffset := 0;
end;

function TMultipartStream.ContentType: string;
begin
  Result := 'multipart/form-data; boundary=' + (if IsToken(FBoundary) then FBoundary else Quoted(FBoundary));
end;

end.
