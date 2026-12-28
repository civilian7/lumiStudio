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
  /// <summary>파트 하나의 머리.</summary>
  TMultipartPart = record
    Name: string;
    /// <summary>보낸 쪽의 파일 이름: 마지막 조각만, 제어 문자는 '_'. 디스크 경로에 쓰지 않는다.</summary>
    FileName: string;
    ContentType: string;
    /// <summary>파일 이름이나 Content-Type 이 있는 파트는 파일이다. 이름이 빈 글이어도(고르지 않은 파일 칸) 그렇다.</summary>
    IsFile: Boolean;
    Headers: THttpHeaders;
  end;

  TMultipartEventKind = (mePartBegin, meData, mePartEnd, meEnd, meFailed);

  /// <summary>읽는 쪽의 사건 하나. 데이터의 바이트는 다음 Feed 까지, 그리고 넣은 버퍼가 살아 있는 동안만 쓴다.</summary>
  TMultipartEvent = record
    Kind: TMultipartEventKind;
    Data: PByte;
    Count: Integer;
    /// <summary>mePartBegin 이면 Parts 의 자리.</summary>
    PartNo: Integer;
  end;

  /// <summary>한도. 0 은 없음.</summary>
  TMultipartLimits = record
    MaxParts: Integer;
    MaxPartHeadBytes: Integer;
    MaxPartBytes: Int64;
    /// <summary>파트 1,024개, 파트 머리 64 KiB, 파트 크기는 없음(본문 한도가 이미 건다).</summary>
    class function Standard: TMultipartLimits; static;
  end;

  /// <summary>multipart 본문을 조각으로 받아 사건으로 바꾼다. 한 번에 한 스레드만 쓴다.</summary>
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
    /// <summary>잘못된 경계면 첫 Feed 가 실패 사건을 낸다(예외가 아니다).</summary>
    constructor Create(const ABoundary: string); overload;
    constructor Create(const ABoundary: string; const ALimits: TMultipartLimits); overload;
    /// <summary>바이트를 넣는다. 사건 목록은 이 호출의 것으로 바뀐다.</summary>
    procedure Feed(AData: PByte; ACount: Integer);
    /// <summary>닫는 경계를 봤는가.</summary>
    function Complete: Boolean;
    function Failed: Boolean;
    property Error: TNetError read FError;
    property EventCount: Integer read FEventCount;
    property Events[APosition: Integer]: TMultipartEvent read GetEvent;
    /// <summary>이번 Feed 에서 시작한 파트의 머리.</summary>
    property Parts[APosition: Integer]: TMultipartPart read GetPart;
  end;

  /// <summary>multipart 본문을 만드는 스트림. 파트를 모두 더한 뒤 읽는다. 크기를 미리 알고, 처음으로 되감을 수 있다.</summary>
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
    /// <summary>경계를 주지 않으면 임의로 만든다. 잘못된 경계는 예외다.</summary>
    constructor Create(const ABoundary: string = '');
    destructor Destroy; override;
    procedure AddField(const AName, AValue: string);
    procedure AddBytes(const AName, AFileName, AContentType: string; const AData: TBytes);
    /// <summary>스트림의 지금 자리부터 끝까지를 파일 파트로 더한다. AOwned 면 함께 해제한다.</summary>
    procedure AddStream(const AName, AFileName, AContentType: string; ASource: TStream; AOwned: Boolean);
    function Read(var ABuffer; ACount: LongInt): LongInt; override;
    function Write(const ABuffer; ACount: LongInt): LongInt; override;
    /// <summary>크기와 자리를 묻거나 처음으로 되감을 수만 있다.</summary>
    function Seek(const AOffset: Int64; AOrigin: TSeekOrigin): Int64; override;
    /// <summary>Content-Type 헤더에 쓸 값.</summary>
    function ContentType: string;
    property Boundary: string read FBoundary;
  end;

/// <summary>쓸 수 있는 경계인가: 인쇄되는 ASCII 1~70자, 공백으로 끝나지 않는다.</summary>
function IsMultipartBoundary(const AText: string): Boolean;
/// <summary>Content-Type 이 multipart/form-data 면 그 경계를 꺼낸다.</summary>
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
