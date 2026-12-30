unit Net.Http.Wire;

{ HTTP/1.1 messages on the wire (RFC 9112). The reader is pure: bytes in, a list of events out. It parses the headers
  itself, once, and decides from them alone where a message ends, so nobody above can disagree with it about that -
  the disagreement is what request smuggling lives on. It never collects a body.

  Every check happens at a byte position of the stream and not at the end of a piece, which is why the same bytes give
  the same events however they are cut. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Types,
  Net.Text,
  Net.Http.Headers;
{$ENDREGION}

type
  /// <summary>Reading direction: a server reads requests, a client reads responses.</summary>
  TWireSide = (wsRequests, wsResponses);

  /// <summary>Kind of failure: syntax, limit, unknown transfer coding, unsupported version.</summary>
  TWireFailureKind = (wfNone, wfSyntax, wfLimit, wfCoding, wfVersion);

  /// <summary>Parse failure. StatusCode is the code to answer the peer when reading a request, and 0 when reading a
/// response.</summary>
  TWireFailure = record
    Kind: TWireFailureKind;
    StatusCode: Integer;
    Text: string;
    /// <summary>Converts to the failure value of the connection layer.</summary>
    function ToNetError: TNetError;
  end;

  /// <summary>Limits. 0 is none.</summary>
  TWireLimits = record
    /// <summary>From the start line to the blank line.</summary>
    MaxHeadBytes: Integer;
    MaxHeaderLines: Integer;
    MaxBodyBytes: Int64;
    /// <summary>Chunk size line (excluding CRLF).</summary>
    MaxChunkLineBytes: Integer;
    /// <summary>All trailer lines (including line ends, excluding the last blank line).</summary>
    MaxTrailerBytes: Integer;
    /// <summary>64 KiB head, 100 lines, 64 MiB body, 64 chunk line, 8 KiB trailer.</summary>
    class function Standard: TWireLimits; static;
  end;

  /// <summary>How the end of the body is determined.</summary>
  TWireBody = (wbNone, wbSized, wbChunked, wbUntilClose);

  /// <summary>A parsed head. It is a value, so it may be taken out.</summary>
  TWireHead = record
    /// <summary>Request: method and request-target (as received).</summary>
    Method: string;
    Target: string;
    /// <summary>Response: status code and phrase.</summary>
    StatusCode: Integer;
    Reason: string;
    /// <summary>The x of HTTP/1.x.</summary>
    MinorVersion: Integer;
    Headers: THttpHeaders;
    Body: TWireBody;
    /// <summary>The length for wbSized, 0 for the rest.</summary>
    ContentLength: Int64;
    /// <summary>Whether the peer said the connection may be used again after this message.</summary>
    KeepAlive: Boolean;
    /// <summary>Whether Connection and Upgrade together ask for an upgrade (response: 101).</summary>
    Upgrade: Boolean;
    /// <summary>Whether the request is waiting for 100 Continue.</summary>
    ExpectsContinue: Boolean;
    /// <summary>Interim response (1xx except 101): there is no end event, and the next head is awaited.</summary>
    Interim: Boolean;
    /// <summary>The bytes as received (start line through blank line). Only when KeepRawHead is on.</summary>
    Raw: TBytes;
  end;

  TWireEventKind = (weHead, weBody, weEnd, weFailed);

  /// <summary>One event. The bytes of a body piece are usable only until the next Feed or Resume and while the buffer put
/// in is alive.</summary>
  TWireEvent = record
    Kind: TWireEventKind;
    Count: Integer;
    Data: PByte;
    /// <summary>For weHead, the index in Heads.</summary>
    HeadNo: Integer;
  end;

  /// <summary>Answer on being told of a close: it was between messages / a body lasting until close has ended / the
/// message was truncated.</summary>
  TWireClose = (wcIdle, wcCompleted, wcCut);

  /// <summary>Reads a stream of requests or responses. One per connection, one thread at a time. Feed, Resume and Closed
  /// fill the event list anew, and the user reads it after they return.
  ///   Paused: it stops when the message of an upgrade or CONNECT ends, and before the body if PauseBeforeBody is on.
  ///   A pause is always the last event, and this object holds the remaining bytes. Continue with Resume or take them
  ///   with TakeRest.</summary>
  TWireReader = class
  strict private type
    TStage = (wtIdle, wtHead, wtSized, wtUntilClose, wtChunkLine, wtChunkLineEnd, wtChunkData, wtChunkReturn,
      wtChunkFeed, wtTrailer, wtFailed, wtTunnel);
    TTrailerSpot = (tsLineStart, tsName, tsValue, tsLineFeed, tsLastFeed);
    TEmptyLine = (elNone, elReturn, elSkipped);
    TFraming = record
      HostCount: Integer;
      LengthCount: Integer;
      LengthText: string;
      LengthsDiffer: Boolean;
      CodingCount: Integer;
      CodingText: string;
      Close: Boolean;
      KeepAlive: Boolean;
      UpgradeToken: Boolean;
      UpgradeField: Boolean;
      Expect: Boolean;
    end;
  strict private
    FSide: TWireSide;
    FLimits: TWireLimits;
    FKeepRawHead: Boolean;
    FPauseBeforeBody: Boolean;
    FNoBodyAnswer: Boolean;
    FConnectAnswer: Boolean;

    FStage: TStage;
    FPaused: Boolean;
    FRest: TBytes;
    { what the body events of the last Resume point into }
    FReplayed: TBytes;
    FEmptyLine: TEmptyLine;

    { a head, or a chunk line, that did not arrive in one piece }
    FHold: TBytes;
    FHeld: Integer;
    FScanned: Integer;
    FLineStart: Integer;
    { ends of the lines of the head being read: the offset of each CR }
    FLineEnds: TArray<Integer>;
    FLineCount: Integer;
    FNames: TArray<string>;

    FLeft: Int64;
    FBodyBytes: Int64;
    FTrailerSpot: TTrailerSpot;
    FTrailerBytes: Integer;
    FTrailerLines: Integer;
    FTunnelAtEnd: Boolean;
    { the body is only counted off: no events of its bytes, no limit }
    FSkipping: Boolean;
    { failed only because of the limit: where SkipBody goes on. wtIdle: nowhere }
    FSkipStage: TStage;

    FEvents: TArray<TWireEvent>;
    FEventCount: Integer;
    FHeads: TArray<TWireHead>;
    FHeadCount: Integer;
    FFailure: TWireFailure;

    procedure StartEvents;
    procedure AddEvent(AKind: TWireEventKind; AData: PByte; ACount, AHeadNo: Integer);
    procedure Fail(AKind: TWireFailureKind; AStatusCode: Integer; const AText: string);
    procedure Run(AData: PByte; ACount: Integer);
    function SkipEmptyLine(AData: PByte; ACount: Integer): Integer;
    function TakeHead(AData: PByte; ACount: Integer): Integer;
    function ScanHead(AData: PByte; ACount: Integer): Integer;
    procedure FinishHead(AData: PByte; ACount: Integer);
    function NameText(APlace: Integer; AData: PByte; ACount: Integer): string;
    function ReadRequestLine(ALine: PByte; ACount: Integer; var AHead: TWireHead): Boolean;
    function ReadStatusLine(ALine: PByte; ACount: Integer; var AHead: TWireHead): Boolean;
    function ReadFields(AData: PByte; var AHead: TWireHead; var AFraming: TFraming): Boolean;
    procedure NoteField(const AField: TNameValue; var AFraming: TFraming);
    function FrameRequest(var AHead: TWireHead; const AFraming: TFraming): Boolean;
    function FrameResponse(var AHead: TWireHead; const AFraming: TFraming): Boolean;
    procedure EnterBody(const AHead: TWireHead);
    procedure EndMessage;
    function TakeBody(AData: PByte; ACount: Integer): Integer;
    function TakeChunkLine(AData: PByte; ACount: Integer): Integer;
    procedure FinishChunkLine;
    procedure TakeTrailerByte(AValue: Byte);
    function BodyFits(AMore: Int64): Boolean;
    function GetEvent(APosition: Integer): TWireEvent;
    function GetHead(APosition: Integer): TWireHead;
  public
    constructor Create(ASide: TWireSide; const ALimits: TWireLimits);
    /// <summary>Puts in bytes. While paused they are only held.</summary>
    procedure Feed(AData: PByte; ACount: Integer); overload;
    procedure Feed(const ABytes: TBytes); overload;
    /// <summary>Releases the pause and reads the held bytes. A server that did not accept an upgrade calls this too.</summary>
    procedure Resume;
    /// <summary>Takes the bytes held while paused (they belong to the protocol after the upgrade). Nothing is read after
/// that.</summary>
    function TakeRest: TBytes;
    /// <summary>Rejects this message: like a failure, all remaining input is discarded. No event is raised.</summary>
    procedure Abandon;
    /// <summary>Reads and discards the rest of the body being read, without limit. A paused body or one that failed by
    /// exceeding a limit (CanSkip) continues here too. The end arrives as weEnd, and after it comes the next message.
    /// After a failure it must be called before the next Feed.</summary>
    procedure SkipBody;
    /// <summary>It has not failed, or the body merely exceeded a limit, so it still knows where the next message
/// starts.</summary>
    function CanSkip: Boolean;
    /// <summary>Tells that the peer has closed.</summary>
    function Closed: TWireClose;
    /// <summary>When reading responses, the method of the request the next response answers (HEAD and CONNECT have no
/// body).</summary>
    procedure ExpectAnswerTo(const AMethod: string);
    /// <summary>Whether not a single byte has been received since the end of the last message.</summary>
    function Idle: Boolean;
    function Failed: Boolean;
    property Paused: Boolean read FPaused;
    /// <summary>The body is being discarded by SkipBody.</summary>
    property Skipping: Boolean read FSkipping;
    property Failure: TWireFailure read FFailure;
    property EventCount: Integer read FEventCount;
    property Events[APosition: Integer]: TWireEvent read GetEvent;
    property Heads[APosition: Integer]: TWireHead read GetHead;
    property KeepRawHead: Boolean read FKeepRawHead write FKeepRawHead;
    /// <summary>Stops at the head of a message with a body. MaxBodyBytes is compared at Resume, so it can be changed in
/// between.</summary>
    property PauseBeforeBody: Boolean read FPauseBeforeBody write FPauseBeforeBody;
    property MaxBodyBytes: Int64 read FLimits.MaxBodyBytes write FLimits.MaxBodyBytes;
  end;

/// <summary>Builds a request head. Characters that cannot be sent (a name is a token; CR, LF, NUL forbidden in values)
/// are rejected with ENetError.</summary>
function BuildRequestHead(const AMethod, ATarget: string; const AHeaders: THttpHeaders): TBytes;
/// <summary>Builds a response head. If the phrase is empty, the standard phrase is used. No length or transfer coding is
/// written for 1xx and 204.</summary>
function BuildResponseHead(AStatusCode: Integer; const AReason: string; const AHeaders: THttpHeaders): TBytes;
/// <summary>One chunk. An empty array for empty data (since an empty chunk means the end).</summary>
function BuildChunk(AData: PByte; ACount: Integer): TBytes;
/// <summary>End of the chunk sequence.</summary>
function BuildLastChunk: TBytes;

implementation

const
  Tab = 9;
  LineFeed = 10;
  CarriageReturn = 13;
  Blank = 32;

  { how many header names, and of what length at most, a reader keeps for the next head }
  KeptNames = 24;
  KeptNameBytes = 32;

{ TWireFailure }

function TWireFailure.ToNetError: TNetError;
begin
  if Kind = wfNone then
    Result := TNetError.None
  else
    Result := TNetError.Make(if Kind = wfLimit then nfTooLarge else nfProtocol, Text, StatusCode);
end;

{ TWireLimits }

class function TWireLimits.Standard: TWireLimits;
begin
  Result.MaxHeadBytes := 64 * 1024;
  Result.MaxHeaderLines := 100;
  Result.MaxBodyBytes := 64 * 1024 * 1024;
  Result.MaxChunkLineBytes := 64;
  Result.MaxTrailerBytes := 8192;
end;

function SameBytes(AData: PByte; const AText: string): Boolean;
begin
  for var I := 1 to Length(AText) do
    if AData[I - 1] <> Ord(AText[I]) then
      Exit(False);
  Result := True;
end;

{ A client repeats the names of its headers in the same order with every request, so the string of the last head is
  used again when it fits. The cache belongs to the reader: strings shared by all connections would have their
  reference counts fought over by all threads. }
function TWireReader.NameText(APlace: Integer; AData: PByte; ACount: Integer): string;
begin
  if (APlace < Length(FNames)) and (Length(FNames[APlace]) = ACount) and SameBytes(AData, FNames[APlace]) then
    Exit(FNames[APlace]);

  Result := Latin1ToText(AData, ACount);
  if (APlace < KeptNames) and (ACount <= KeptNameBytes) then
  begin
    if Length(FNames) = 0 then
      SetLength(FNames, KeptNames);
    FNames[APlace] := Result;
  end;
end;

{ TWireReader: events }

constructor TWireReader.Create(ASide: TWireSide; const ALimits: TWireLimits);
begin
  inherited Create;
  FSide := ASide;
  FLimits := ALimits;
end;

procedure TWireReader.StartEvents;
begin
  FEventCount := 0;
  for var I := 0 to FHeadCount - 1 do
    FHeads[I] := Default(TWireHead);
  FHeadCount := 0;
  { one burst of tiny chunks must not keep its list for the life of the connection }
  if Length(FEvents) > 256 then
    FEvents := nil;
  if Length(FHeads) > 16 then
    FHeads := nil;
end;

procedure TWireReader.AddEvent(AKind: TWireEventKind; AData: PByte; ACount, AHeadNo: Integer);
begin
  if FEventCount = Length(FEvents) then
    SetLength(FEvents, FEventCount * 2 + 4);
  FEvents[FEventCount].Kind := AKind;
  FEvents[FEventCount].Data := AData;
  FEvents[FEventCount].Count := ACount;
  FEvents[FEventCount].HeadNo := AHeadNo;
  Inc(FEventCount);
end;

function TWireReader.GetEvent(APosition: Integer): TWireEvent;
begin
  if (APosition < 0) or (APosition >= FEventCount) then
    raise ERangeError.CreateFmt('no event %d of %d', [APosition, FEventCount]);
  Result := FEvents[APosition];
end;

function TWireReader.GetHead(APosition: Integer): TWireHead;
begin
  if (APosition < 0) or (APosition >= FHeadCount) then
    raise ERangeError.CreateFmt('no head %d of %d', [APosition, FHeadCount]);
  Result := FHeads[APosition];
end;

procedure TWireReader.Fail(AKind: TWireFailureKind; AStatusCode: Integer; const AText: string);
begin
  FFailure.Kind := AKind;
  FFailure.Text := AText;
  if FSide = wsRequests then
    FFailure.StatusCode := AStatusCode;
  FStage := wtFailed;
  FHold := nil;
  FHeld := 0;
  FRest := nil;
  AddEvent(weFailed, nil, 0, -1);
end;

{ TWireReader: what its user calls }

procedure TWireReader.Feed(AData: PByte; ACount: Integer);
begin
  StartEvents;
  FReplayed := nil;
  if (ACount <= 0) or (FStage = wtFailed) then
    Exit;

  if FPaused then
  begin
    var Used := Length(FRest);
    SetLength(FRest, Used + ACount);
    Move(AData^, FRest[Used], ACount);
  end
  else
    Run(AData, ACount);
end;

procedure TWireReader.Feed(const ABytes: TBytes);
begin
  Feed(PByte(Pointer(ABytes)), Length(ABytes));
end;

procedure TWireReader.Resume;
begin
  StartEvents;
  if not FPaused then
    Exit;

  FPaused := False;
  FReplayed := FRest;
  FRest := nil;
  if FStage = wtTunnel then
    FStage := wtIdle
  else if (FStage = wtSized) and not BodyFits(FLeft) then
  begin
    Fail(wfLimit, 413, 'the body is over its limit');
    FSkipStage := wtSized;
    FRest := FReplayed;
    Exit;
  end;
  if FReplayed <> nil then
    Run(@FReplayed[0], Length(FReplayed));
end;

function TWireReader.TakeRest: TBytes;
begin
  Result := FRest;
  Abandon;
end;

procedure TWireReader.Abandon;
begin
  FRest := nil;
  FHold := nil;
  FHeld := 0;
  FPaused := False;
  FStage := wtFailed;
  FSkipStage := wtIdle;
end;

function TWireReader.CanSkip: Boolean;
begin
  Result := (FStage <> wtFailed) or (FSkipStage <> wtIdle);
end;

procedure TWireReader.SkipBody;
begin
  StartEvents;
  if not CanSkip then
    Exit;

  if FStage = wtFailed then
  begin
    FStage := FSkipStage;
    FSkipStage := wtIdle;
    FFailure := Default(TWireFailure);
  end
  else if not (FStage in [wtSized, wtUntilClose, wtChunkLine, wtChunkLineEnd, wtChunkData, wtChunkReturn, wtChunkFeed,
    wtTrailer]) then
    Exit;
  FSkipping := True;
  FPaused := False;
  FReplayed := FRest;
  FRest := nil;
  if FReplayed <> nil then
    Run(@FReplayed[0], Length(FReplayed));
end;

function TWireReader.Closed: TWireClose;
begin
  StartEvents;
  if FStage = wtUntilClose then
  begin
    { a pause before the body has to be over first: what is held is a part of it }
    if FPaused then
      Exit(wcCut);
    AddEvent(weEnd, nil, 0, -1);
    FStage := wtIdle;
    Exit(wcCompleted);
  end;

  if ((FStage = wtIdle) and Idle) or ((FStage = wtTunnel) and (FRest = nil)) then
    Result := wcIdle
  else
    Result := wcCut;
end;

procedure TWireReader.ExpectAnswerTo(const AMethod: string);
begin
  { methods are case-sensitive }
  FNoBodyAnswer := AMethod = 'HEAD';
  FConnectAnswer := AMethod = 'CONNECT';
end;

function TWireReader.Idle: Boolean;
begin
  Result := (FStage = wtIdle) and (FEmptyLine = elNone);
end;

function TWireReader.Failed: Boolean;
begin
  Result := FFailure.Kind <> wfNone;
end;

{ TWireReader: the loop }

procedure TWireReader.Run(AData: PByte; ACount: Integer);
begin
  var Position := 0;
  while Position < ACount do
  begin
    if FPaused then
    begin
      SetLength(FRest, ACount - Position);
      Move(AData[Position], FRest[0], ACount - Position);
      Exit;
    end;

    var Data := AData + Position;
    var Count := ACount - Position;
    case FStage of
      wtIdle:
        begin
          var Skipped := SkipEmptyLine(Data, Count);
          Inc(Position, Skipped);
          if Skipped = 0 then
          begin
            FHeld := 0;
            FScanned := 0;
            FLineStart := 0;
            FLineCount := 0;
            FStage := wtHead;
          end;
        end;
      wtHead:
        Inc(Position, TakeHead(Data, Count));
      wtSized, wtUntilClose, wtChunkData:
        Inc(Position, TakeBody(Data, Count));
      wtChunkLine:
        Inc(Position, TakeChunkLine(Data, Count));
      wtChunkLineEnd:
        begin
          Inc(Position);
          if Data^ = LineFeed then
            FinishChunkLine
          else
            Fail(wfSyntax, 400, 'a chunk size line ends with a bare CR');
        end;
      wtChunkReturn:
        begin
          Inc(Position);
          if Data^ = CarriageReturn then
            FStage := wtChunkFeed
          else
            Fail(wfSyntax, 400, 'a chunk is longer than its size');
        end;
      wtChunkFeed:
        begin
          Inc(Position);
          FHeld := 0;
          if Data^ = LineFeed then
            FStage := wtChunkLine
          else
            Fail(wfSyntax, 400, 'the data of a chunk ends with a bare CR');
        end;
      wtTrailer:
        begin
          Inc(Position);
          TakeTrailerByte(Data^);
        end;
    else
      { failed or abandoned: the rest of the input means nothing, unless its body can be skipped }
      if FSkipStage <> wtIdle then
      begin
        SetLength(FRest, Count);
        Move(Data^, FRest[0], Count);
      end;
      Exit;
    end;
  end;
end;

{ RFC 9112 2.2: a server ignores one empty line before a request. Answers how many bytes belonged to it; 0 means that
  the head begins here. A second empty line is left to the head, where an empty first line is an error. }
function TWireReader.SkipEmptyLine(AData: PByte; ACount: Integer): Integer;
begin
  Result := 0;
  if FSide = wsResponses then
    Exit;

  case FEmptyLine of
    elNone:
      if AData^ = CarriageReturn then
      begin
        FEmptyLine := elReturn;
        Result := 1;
      end;
    elReturn:
      begin
        Result := 1;
        if AData^ = LineFeed then
          FEmptyLine := elSkipped
        else
          Fail(wfSyntax, 400, 'a bare CR before the request line');
      end;
  else
    { one has been skipped: whatever comes now is the head }
  end;
end;

{ TWireReader: the head }

function TWireReader.TakeHead(AData: PByte; ACount: Integer): Integer;
begin
  { the usual case: the whole head lies in one piece and nothing is copied }
  if FHeld = 0 then
  begin
    var Size := ScanHead(AData, ACount);
    if FStage = wtFailed then
      Exit(ACount);
    if Size > 0 then
    begin
      FinishHead(AData, Size);
      Exit(Size);
    end;
  end;

  { never more than one byte beyond the limit: that byte is what breaks it }
  var Portion := ACount;
  if (FLimits.MaxHeadBytes > 0) and (Portion > FLimits.MaxHeadBytes + 1 - FHeld) then
    Portion := FLimits.MaxHeadBytes + 1 - FHeld;
  if FHeld + Portion > Length(FHold) then
    SetLength(FHold, (FHeld + Portion) * 2);
  Move(AData^, FHold[FHeld], Portion);
  var Before := FHeld;
  Inc(FHeld, Portion);

  var Size := ScanHead(@FHold[0], FHeld);
  if FStage = wtFailed then
    Exit(ACount);
  if Size = 0 then
    Exit(Portion);
  FinishHead(@FHold[0], Size);
  Result := Size - Before;
end;

{ How many bytes from here on are surely neither control characters nor DEL, eight looked at together. The test may
  stop early at a harmless byte (a borrow from the byte below it), never late. }
{$PUSH}{$Q-}{$R-}
function PlainBytes(AData: PByte; ACount: Integer): Integer;
const
  Ones = UInt64($0101010101010101);
  HighBits = UInt64($8080808080808080);
begin
  Result := 0;
  while Result + 8 <= ACount do
  begin
    var Eight: UInt64 := PUInt64(AData + Result)^;
    var Deleted: UInt64 := Eight xor (Ones * 127);
    if (((Eight - Ones * Blank) and not Eight) or ((Deleted - Ones) and not Deleted)) and HighBits <> 0 then
      Exit;
    Inc(Result, 8);
  end;
end;
{$POP}

{ Goes on from FScanned. Answers the size of the head if its empty line has come, 0 if not yet. }
function TWireReader.ScanHead(AData: PByte; ACount: Integer): Integer;
begin
  Result := 0;
  var Stop := ACount;
  if (FLimits.MaxHeadBytes > 0) and (Stop > FLimits.MaxHeadBytes) then
    Stop := FLimits.MaxHeadBytes;

  var Position := FScanned;
  while Position < Stop do
  begin
    Inc(Position, PlainBytes(AData + Position, Stop - Position));
    if Position >= Stop then
      Break;
    var Value := AData[Position];
    if ((Value >= Blank) and (Value <> 127)) or (Value = Tab) then
    begin
      Inc(Position);
      Continue;
    end;

    if Value = CarriageReturn then
    begin
      { whether a line feed follows is seen at the next byte, which may be in the next piece }
      if Position + 1 >= Stop then
        Break;
      if AData[Position + 1] <> LineFeed then
      begin
        Fail(wfSyntax, 400, 'a bare CR in the head');
        Exit;
      end;

      var LineSize := Position - FLineStart;
      if LineSize = 0 then
      begin
        if FLineCount = 0 then
          Fail(wfSyntax, 400, 'an empty line where a message should begin')
        else
          Result := Position + 2;
        Exit;
      end;
      { the first line is not a header }
      if (FLimits.MaxHeaderLines > 0) and (FLineCount > FLimits.MaxHeaderLines) then
      begin
        Fail(wfLimit, 431, 'too many header lines');
        Exit;
      end;
      if FLineCount = Length(FLineEnds) then
        SetLength(FLineEnds, FLineCount * 2 + 24);
      FLineEnds[FLineCount] := Position;
      Inc(FLineCount);
      Inc(Position, 2);
      FLineStart := Position;
      Continue;
    end;

    if Value = LineFeed then
    begin
      Fail(wfSyntax, 400, 'a bare LF in the head');
      Exit;
    end;
    { RFC 9110 5.5 lets a recipient refuse control characters; a response may keep all but the NUL }
    if (Value = 0) or (FSide = wsRequests) then
    begin
      Fail(wfSyntax, 400, 'a control character in the head');
      Exit;
    end;
    Inc(Position);
  end;
  FScanned := Position;

  if ACount > Stop then
    Fail(wfLimit, 431, 'the head is over its limit');
end;

function TWireReader.ReadRequestLine(ALine: PByte; ACount: Integer; var AHead: TWireHead): Boolean;
begin
  Result := False;
  var Position := 0;
  while (Position < ACount) and IsTokenByte(ALine[Position]) do
    Inc(Position);
  if (Position = 0) or (Position >= ACount) or (ALine[Position] <> Blank) then
  begin
    Fail(wfSyntax, 400, 'the request line does not begin with a method');
    Exit;
  end;
  AHead.Method := NameText(0, ALine, Position);

  Inc(Position);
  var Start := Position;
  while (Position < ACount) and (ALine[Position] > Blank) and (ALine[Position] < 127) do
    Inc(Position);
  { what is left has to be exactly " HTTP/d.d" }
  if (Position = Start) or (ACount - Position <> 9) or (ALine[Position] <> Blank) then
  begin
    Fail(wfSyntax, 400, 'the request line is not "method target version"');
    Exit;
  end;
  AHead.Target := Latin1ToText(ALine + Start, Position - Start);

  var Version := ALine + Position + 1;
  if not SameBytes(Version, 'HTTP/') or (Version[5] < Ord('0')) or (Version[5] > Ord('9')) or (Version[6] <> Ord('.'))
    or (Version[7] < Ord('0')) or (Version[7] > Ord('9')) then
  begin
    Fail(wfSyntax, 400, 'the request line does not end with an HTTP version');
    Exit;
  end;
  if (Version[5] <> Ord('1')) or (Version[7] > Ord('1')) then
  begin
    Fail(wfVersion, 505, 'only HTTP/1.0 and HTTP/1.1 are supported');
    Exit;
  end;
  AHead.MinorVersion := Version[7] - Ord('0');
  Result := True;
end;

function TWireReader.ReadStatusLine(ALine: PByte; ACount: Integer; var AHead: TWireHead): Boolean;
begin
  Result := False;
  { "HTTP/1.1 200" and then the end (the space before an empty reason is often left out) or a space }
  if (ACount < 12) or not SameBytes(ALine, 'HTTP/') or (ALine[8] <> Blank) or ((ACount > 12) and (ALine[12] <> Blank)) then
  begin
    Fail(wfSyntax, 0, 'the response does not begin with a status line');
    Exit;
  end;
  if (ALine[5] <> Ord('1')) or (ALine[6] <> Ord('.')) or ((ALine[7] <> Ord('0')) and (ALine[7] <> Ord('1'))) then
  begin
    Fail(wfVersion, 0, 'the response is neither HTTP/1.0 nor HTTP/1.1');
    Exit;
  end;
  AHead.MinorVersion := ALine[7] - Ord('0');

  for var I := 9 to 11 do
  begin
    if (ALine[I] < Ord('0')) or (ALine[I] > Ord('9')) then
    begin
      Fail(wfSyntax, 0, 'the status code is not three digits');
      Exit;
    end;
    AHead.StatusCode := AHead.StatusCode * 10 + ALine[I] - Ord('0');
  end;
  if AHead.StatusCode < 100 then
  begin
    Fail(wfSyntax, 0, 'the status code is below 100');
    Exit;
  end;
  if ACount > 13 then
    AHead.Reason := Latin1ToText(ALine + 13, ACount - 13);
  Result := True;
end;

{ remembers what decides the framing; the whole block is judged afterwards }
procedure TWireReader.NoteField(const AField: TNameValue; var AFraming: TFraming);
begin
  case Length(AField.Name) of
    4:
      if SameAsciiText(AField.Name, 'Host') then
        Inc(AFraming.HostCount);
    6:
      if SameAsciiText(AField.Name, 'Expect') and SameAsciiText(AField.Value, '100-continue') then
        AFraming.Expect := True;
    7:
      if SameAsciiText(AField.Name, 'Upgrade') and (AField.Value <> '') then
        AFraming.UpgradeField := True;
    10:
      if SameAsciiText(AField.Name, 'Connection') then
      begin
        AFraming.Close := AFraming.Close or HasListToken(AField.Value, 'close');
        AFraming.KeepAlive := AFraming.KeepAlive or HasListToken(AField.Value, 'keep-alive');
        AFraming.UpgradeToken := AFraming.UpgradeToken or HasListToken(AField.Value, 'upgrade');
      end;
    14:
      if SameAsciiText(AField.Name, 'Content-Length') then
      begin
        AFraming.LengthsDiffer := AFraming.LengthsDiffer
          or ((AFraming.LengthCount > 0) and (AFraming.LengthText <> AField.Value));
        AFraming.LengthText := AField.Value;
        Inc(AFraming.LengthCount);
      end;
    17:
      if SameAsciiText(AField.Name, 'Transfer-Encoding') then
      begin
        AFraming.CodingText := AField.Value;
        Inc(AFraming.CodingCount);
      end;
  end;
end;

function TWireReader.ReadFields(AData: PByte; var AHead: TWireHead; var AFraming: TFraming): Boolean;
var
  Fields: TArray<TNameValue>;
begin
  Result := False;
  Fields := nil;
  SetLength(Fields, FLineCount - 1);
  var Used := 0;
  for var I := 1 to FLineCount - 1 do
  begin
    var Line := AData + FLineEnds[I - 1] + 2;
    var Count := FLineEnds[I] - FLineEnds[I - 1] - 2;

    var Colon := 0;
    var Folded := (Line[0] = Blank) or (Line[0] = Tab);
    if Folded then
    begin
      { obs-fold: a request with one is refused (RFC 9112 5.2), a response may still have it }
      if (FSide = wsRequests) or (Used = 0) then
      begin
        Fail(wfSyntax, 400, 'a folded header line');
        Exit;
      end;
      Colon := -1;
    end
    else
    begin
      while (Colon < Count) and IsTokenByte(Line[Colon]) do
        Inc(Colon);
      { a space before the colon ends up here too }
      if (Colon = 0) or (Colon >= Count) or (Line[Colon] <> Ord(':')) then
      begin
        Fail(wfSyntax, 400, 'a header line is not "name: value"');
        Exit;
      end;
    end;

    var First := Colon + 1;
    var Stop := Count;
    while (First < Stop) and ((Line[First] = Blank) or (Line[First] = Tab)) do
      Inc(First);
    while (Stop > First) and ((Line[Stop - 1] = Blank) or (Line[Stop - 1] = Tab)) do
      Dec(Stop);

    if Folded then
      Fields[Used - 1].Value := TrimBlanks(Fields[Used - 1].Value + ' ' + Latin1ToText(Line + First, Stop - First))
    else
    begin
      Fields[Used].Name := NameText(I, Line, Colon);
      Fields[Used].Value := Latin1ToText(Line + First, Stop - First);
      Inc(Used);
    end;
  end;
  { setting the length copies the array even when nothing changes }
  if Used < Length(Fields) then
    SetLength(Fields, Used);

  { only now: a folded line changes the value before it }
  for var I := 0 to Used - 1 do
    NoteField(Fields[I], AFraming);
  AHead.Headers := THttpHeaders.Wrap(Fields);
  Result := True;
end;

{ RFC 9110 7.2: uri-host with an optional port; anything that could end a host for somebody else is refused }
function IsHostValue(const AText: string): Boolean;
begin
  for var Letter in AText do
    case Letter of
      'A'..'Z', 'a'..'z', '0'..'9', '-', '.', '_', '~', ':', '[', ']', '%', '!', '$', '&', '''', '(', ')', '*', '+',
      ',', ';', '=': ;
    else
      Exit(False);
    end;
  Result := True;
end;

function TWireReader.FrameRequest(var AHead: TWireHead; const AFraming: TFraming): Boolean;
begin
  Result := False;
  if (AFraming.HostCount > 1) or ((AFraming.HostCount = 0) and (AHead.MinorVersion = 1)) then
  begin
    Fail(wfSyntax, 400, 'a request needs exactly one Host');
    Exit;
  end;
  if (AFraming.HostCount = 1) and not IsHostValue(AHead.Headers['Host']) then
  begin
    Fail(wfSyntax, 400, 'the value of Host is not a host');
    Exit;
  end;

  if AFraming.CodingCount > 0 then
  begin
    if AFraming.LengthCount > 0 then
    begin
      Fail(wfSyntax, 400, 'Content-Length and Transfer-Encoding together');
      Exit;
    end;
    if (AFraming.CodingCount > 1) or (AHead.MinorVersion = 0) or not SameAsciiText(AFraming.CodingText, 'chunked') then
    begin
      Fail(wfCoding, 400, 'the only transfer coding is one "chunked", in HTTP/1.1');
      Exit;
    end;
    AHead.Body := wbChunked;
  end
  else if AFraming.LengthCount > 0 then
  begin
    if (AFraming.LengthCount > 1) or not TryParseContentLength(AFraming.LengthText, AHead.ContentLength) then
    begin
      Fail(wfSyntax, 400, 'Content-Length has to be one decimal number');
      Exit;
    end;
    if AHead.ContentLength > 0 then
      AHead.Body := wbSized;
  end;

  AHead.KeepAlive := not AFraming.Close and ((AHead.MinorVersion = 1) or AFraming.KeepAlive);
  { RFC 9110 7.8: Upgrade in an HTTP/1.0 request is ignored; so is the expectation (10.1.1) }
  AHead.Upgrade := AFraming.UpgradeField and AFraming.UpgradeToken and (AHead.MinorVersion = 1);
  AHead.ExpectsContinue := AFraming.Expect and (AHead.MinorVersion = 1);
  FTunnelAtEnd := AHead.Upgrade or (AHead.Method = 'CONNECT');
  Result := True;
end;

function TWireReader.FrameResponse(var AHead: TWireHead; const AFraming: TFraming): Boolean;
begin
  AHead.KeepAlive := not AFraming.Close and ((AHead.MinorVersion = 1) or AFraming.KeepAlive);
  AHead.Upgrade := AHead.StatusCode = 101;
  AHead.Interim := (AHead.StatusCode < 200) and not AHead.Upgrade;
  FTunnelAtEnd := AHead.Upgrade or (FConnectAnswer and (AHead.StatusCode div 100 = 2));

  { these end at their head whatever length they state (RFC 9112 6.3, 1 and 2) }
  if (AHead.StatusCode < 200) or (AHead.StatusCode = 204) or (AHead.StatusCode = 304) or FNoBodyAnswer
    or FTunnelAtEnd then
    Exit(True);

  Result := False;
  if AFraming.CodingCount > 0 then
  begin
    if (AFraming.CodingCount > 1) or (AHead.MinorVersion = 0) or not SameAsciiText(AFraming.CodingText, 'chunked') then
    begin
      Fail(wfCoding, 0, 'the only transfer coding is one "chunked", in HTTP/1.1');
      Exit;
    end;
    AHead.Body := wbChunked;
    { 6.1: chunked wins over a length, but whoever sends both is not to be trusted with a second message }
    if AFraming.LengthCount > 0 then
      AHead.KeepAlive := False;
  end
  else if AFraming.LengthCount > 0 then
  begin
    if AFraming.LengthsDiffer or not TryParseContentLength(AFraming.LengthText, AHead.ContentLength) then
    begin
      Fail(wfSyntax, 0, 'Content-Length has to be one decimal number');
      Exit;
    end;
    if AHead.ContentLength > 0 then
      AHead.Body := wbSized;
  end
  else
  begin
    AHead.Body := wbUntilClose;
    AHead.KeepAlive := False;
  end;
  Result := True;
end;

procedure TWireReader.FinishHead(AData: PByte; ACount: Integer);
var
  Framing: TFraming;
begin
  if FHeadCount = Length(FHeads) then
    SetLength(FHeads, FHeadCount * 2 + 1);
  { FHeads has only cleared records behind FHeadCount; one that fails half way is cleared again }
  Framing := Default(TFraming);
  var Good: Boolean;
  if FSide = wsRequests then
    Good := ReadRequestLine(AData, FLineEnds[0], FHeads[FHeadCount])
      and ReadFields(AData, FHeads[FHeadCount], Framing) and FrameRequest(FHeads[FHeadCount], Framing)
  else
    Good := ReadStatusLine(AData, FLineEnds[0], FHeads[FHeadCount])
      and ReadFields(AData, FHeads[FHeadCount], Framing) and FrameResponse(FHeads[FHeadCount], Framing);

  if Good and (FHeads[FHeadCount].Body = wbSized) and not FPauseBeforeBody then
  begin
    FBodyBytes := 0;
    if not BodyFits(FHeads[FHeadCount].ContentLength) then
    begin
      Fail(wfLimit, 413, 'the body is over its limit');
      Good := False;
    end;
  end;
  if not Good then
  begin
    FHeads[FHeadCount] := Default(TWireHead);
    Exit;
  end;

  if FKeepRawHead then
  begin
    SetLength(FHeads[FHeadCount].Raw, ACount);
    Move(AData^, FHeads[FHeadCount].Raw[0], ACount);
  end;
  { a long head was an exception; its buffer does not stay with the connection }
  if Length(FHold) > 8192 then
    FHold := nil;
  FHeld := 0;
  Inc(FHeadCount);
  AddEvent(weHead, nil, 0, FHeadCount - 1);
  EnterBody(FHeads[FHeadCount - 1]);
end;

{ TWireReader: the body }

procedure TWireReader.EnterBody(const AHead: TWireHead);
begin
  FBodyBytes := 0;
  FEmptyLine := elNone;
  if AHead.Interim then
  begin
    FStage := wtIdle;
    Exit;
  end;

  case AHead.Body of
    wbNone:
      begin
        EndMessage;
        Exit;
      end;
    wbSized:
      begin
        FLeft := AHead.ContentLength;
        FStage := wtSized;
      end;
    wbChunked:
      FStage := wtChunkLine;
    wbUntilClose:
      FStage := wtUntilClose;
  end;
  FPaused := FPauseBeforeBody;
end;

procedure TWireReader.EndMessage;
begin
  AddEvent(weEnd, nil, 0, -1);
  FStage := wtIdle;
  FSkipping := False;
  { whose bytes come next is for the user to say }
  if FTunnelAtEnd then
  begin
    FTunnelAtEnd := False;
    FStage := wtTunnel;
    FPaused := True;
  end;
end;

function TWireReader.BodyFits(AMore: Int64): Boolean;
begin
  { subtracted, not added: the sum could overflow }
  Result := FSkipping or (FLimits.MaxBodyBytes <= 0) or (AMore <= FLimits.MaxBodyBytes - FBodyBytes);
end;

function TWireReader.TakeBody(AData: PByte; ACount: Integer): Integer;
begin
  Result := ACount;
  if FStage = wtUntilClose then
  begin
    if BodyFits(ACount) then
    begin
      Inc(FBodyBytes, ACount);
      AddEvent(weBody, AData, ACount, -1);
      Exit;
    end;
    { what still fits is given first, so that the events do not depend on how the input was cut }
    var Fitting := Integer(FLimits.MaxBodyBytes - FBodyBytes);
    if Fitting > 0 then
      AddEvent(weBody, AData, Fitting, -1);
    Fail(wfLimit, 413, 'the body is over its limit');
    Exit;
  end;

  if Result > FLeft then
    Result := Integer(FLeft);
  if not FSkipping then
    AddEvent(weBody, AData, Result, -1);
  Dec(FLeft, Result);
  if FLeft > 0 then
    Exit;
  if FStage = wtSized then
    EndMessage
  else
    FStage := wtChunkReturn;
end;

function TWireReader.TakeChunkLine(AData: PByte; ACount: Integer): Integer;
begin
  Result := 0;
  while Result < ACount do
  begin
    var Value := AData[Result];
    Inc(Result);
    if Value = CarriageReturn then
    begin
      FStage := wtChunkLineEnd;
      Exit;
    end;
    if Value = LineFeed then
    begin
      Fail(wfSyntax, 400, 'a chunk size line ends with a bare LF');
      Exit;
    end;
    if (FLimits.MaxChunkLineBytes > 0) and (FHeld >= FLimits.MaxChunkLineBytes) then
    begin
      Fail(wfSyntax, 400, 'a chunk size line is too long');
      Exit;
    end;
    if FHeld = Length(FHold) then
      SetLength(FHold, FHeld * 2 + 64);
    FHold[FHeld] := Value;
    Inc(FHeld);
  end;
end;

procedure TWireReader.FinishChunkLine;
var
  Size: Integer;
begin
  if not TryParseChunkSize(PByte(Pointer(FHold)), FHeld, Size) then
  begin
    Fail(wfSyntax, 400, 'a chunk size line is not a hexadecimal number');
    Exit;
  end;
  FHeld := 0;
  if Size = 0 then
  begin
    FStage := wtTrailer;
    FTrailerSpot := tsLineStart;
    FTrailerBytes := 0;
    FTrailerLines := 0;
    Exit;
  end;
  if not BodyFits(Size) then
  begin
    Fail(wfLimit, 413, 'the chunks are over the limit of a body');
    if FSide = wsRequests then
    begin
      FSkipStage := wtChunkData;
      FLeft := Size;
    end;
    Exit;
  end;
  Inc(FBodyBytes, Size);
  FLeft := Size;
  FStage := wtChunkData;
end;

{ Trailers are dropped, but not unread: lines that could not be headers are refused, so nothing can hide there. }
procedure TWireReader.TakeTrailerByte(AValue: Byte);
begin
  if FTrailerSpot = tsLastFeed then
  begin
    if AValue = LineFeed then
      EndMessage
    else
      Fail(wfSyntax, 400, 'a bare CR after the last chunk');
    Exit;
  end;
  if (FTrailerSpot = tsLineStart) and (AValue = CarriageReturn) then
  begin
    FTrailerSpot := tsLastFeed;
    Exit;
  end;

  Inc(FTrailerBytes);
  if (FLimits.MaxTrailerBytes > 0) and (FTrailerBytes > FLimits.MaxTrailerBytes) then
  begin
    Fail(wfSyntax, 400, 'the trailers are too long');
    Exit;
  end;

  case FTrailerSpot of
    tsLineStart:
      if IsTokenByte(AValue) then
        FTrailerSpot := tsName
      else if (FSide = wsResponses) and (FTrailerLines > 0) and ((AValue = Blank) or (AValue = Tab)) then
        FTrailerSpot := tsValue
      else
        Fail(wfSyntax, 400, 'a trailer line is not "name: value"');
    tsName:
      if AValue = Ord(':') then
        FTrailerSpot := tsValue
      else if not IsTokenByte(AValue) then
        Fail(wfSyntax, 400, 'a trailer line is not "name: value"');
    tsValue:
      if AValue = CarriageReturn then
        FTrailerSpot := tsLineFeed
      else if (AValue = LineFeed) or (AValue = 0) or ((FSide = wsRequests) and (AValue < Blank) and (AValue <> Tab)) then
        Fail(wfSyntax, 400, 'a control character in a trailer');
    tsLineFeed:
      if AValue = LineFeed then
      begin
        Inc(FTrailerLines);
        FTrailerSpot := tsLineStart;
      end
      else
        Fail(wfSyntax, 400, 'a bare CR in a trailer');
  else
    { the end of the trailers was handled above }
  end;
end;

{ writing }

type
  { fills bytes that were counted before; a value within Latin-1 goes out as it would come in, any other as UTF-8 }
  THeadWriter = record
    Bytes: TBytes;
    Used: Integer;
    procedure Put(const AText: string);
  end;

procedure THeadWriter.Put(const AText: string);
begin
  var Wide := False;
  for var Letter in AText do
    if Ord(Letter) > 255 then
    begin
      Wide := True;
      Break;
    end;

  { never cut to a byte: U+010A would become a line feed }
  var Needed := if Wide then Length(AText) * 3 else Length(AText);
  if Used + Needed > Length(Bytes) then
    SetLength(Bytes, (Used + Needed) * 2);
  if Wide then
  begin
    var Position := 1;
    while Position <= Length(AText) do
      Inc(Used, PutUtf8(NextCodePoint(AText, Position), @Bytes[Used]));
    Exit;
  end;
  for var I := 1 to Length(AText) do
    Bytes[Used + I - 1] := Byte(Ord(AText[I]));
  Inc(Used, Length(AText));
end;

procedure PutFields(var AWriter: THeadWriter; const AHeaders: THttpHeaders; ALeaveOutFraming: Boolean);
begin
  if AHeaders.Has('Content-Length') and AHeaders.Has('Transfer-Encoding') then
    raise ENetError.Create('HTTP: Content-Length and Transfer-Encoding cannot be sent together');

  for var I := 0 to AHeaders.Count - 1 do
  begin
    var Field := AHeaders.Items[I];
    if not IsToken(Field.Name) then
      raise ENetError.Create('HTTP: a header name is not a token');
    if not IsLineSafe(Field.Value) then
      raise ENetError.CreateFmt('HTTP: CR, LF or NUL in the value of %s', [Field.Name]);
    if ALeaveOutFraming and (SameAsciiText(Field.Name, 'Content-Length')
      or SameAsciiText(Field.Name, 'Transfer-Encoding')) then
      Continue;
    AWriter.Put(Field.Name);
    AWriter.Put(': ');
    AWriter.Put(Field.Value);
    AWriter.Put(#13#10);
  end;
  AWriter.Put(#13#10);
  SetLength(AWriter.Bytes, AWriter.Used);
end;

function BuildRequestHead(const AMethod, ATarget: string; const AHeaders: THttpHeaders): TBytes;
var
  Writer: THeadWriter;
begin
  if not IsToken(AMethod) then
    raise ENetError.Create('HTTP: the method is not a token');
  if ATarget = '' then
    raise ENetError.Create('HTTP: the request target is empty');
  for var Letter in ATarget do
    if (Letter <= ' ') or (Letter > '~') then
      raise ENetError.Create('HTTP: the request target has a character that must be percent-encoded');

  Writer.Bytes := nil;
  Writer.Used := 0;
  SetLength(Writer.Bytes, 512);
  Writer.Put(AMethod);
  Writer.Put(' ');
  Writer.Put(ATarget);
  Writer.Put(' HTTP/1.1'#13#10);
  PutFields(Writer, AHeaders, False);
  Result := Writer.Bytes;
end;

function BuildResponseHead(AStatusCode: Integer; const AReason: string; const AHeaders: THttpHeaders): TBytes;
var
  Writer: THeadWriter;
begin
  if (AStatusCode < 100) or (AStatusCode > 999) then
    raise ENetError.Create('HTTP: a status code has three digits');
  if not IsLineSafe(AReason) then
    raise ENetError.Create('HTTP: CR, LF or NUL in the reason');

  Writer.Bytes := nil;
  Writer.Used := 0;
  SetLength(Writer.Bytes, 512);
  Writer.Put('HTTP/1.1 ');
  Writer.Put(IntToStr(AStatusCode));
  Writer.Put(' ');
  Writer.Put(if AReason = '' then StatusPhrase(AStatusCode) else AReason);
  Writer.Put(#13#10);
  { RFC 9112 6.1, RFC 9110 8.6: these have no body and may not state one }
  PutFields(Writer, AHeaders, (AStatusCode < 200) or (AStatusCode = 204));
  Result := Writer.Bytes;
end;

function BuildChunk(AData: PByte; ACount: Integer): TBytes;
var
  Digits: array[0..7] of Byte;
begin
  Result := nil;
  if ACount <= 0 then
    Exit;

  var DigitCount := 0;
  var Rest := ACount;
  while Rest > 0 do
  begin
    var Digit := Rest and 15;
    Digits[DigitCount] := Byte(if Digit < 10 then Ord('0') + Digit else Ord('A') + Digit - 10);
    Inc(DigitCount);
    Rest := Rest shr 4;
  end;

  SetLength(Result, DigitCount + 4 + ACount);
  for var I := 0 to DigitCount - 1 do
    Result[I] := Digits[DigitCount - 1 - I];
  Result[DigitCount] := CarriageReturn;
  Result[DigitCount + 1] := LineFeed;
  Move(AData^, Result[DigitCount + 2], ACount);
  Result[High(Result) - 1] := CarriageReturn;
  Result[High(Result)] := LineFeed;
end;

function BuildLastChunk: TBytes;
begin
  Result := [Ord('0'), CarriageReturn, LineFeed, CarriageReturn, LineFeed];
end;

end.
