unit Net.Http.Coding;

{ Content-Encoding: choosing one, making it of a body in memory, and undoing it (gzip, deflate) piece by piece with a
  limit on what comes out. The caller pulls the output
  in portions of a fixed size, so a small input that unfolds to gigabytes is stopped at the limit, not after it. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.ZLib,
  Net.Types;
{$ENDREGION}

type
  /// <summary>압축된 본문을 조각마다 푼다. Put 으로 넣고 Next 가 거짓일 때까지 꺼낸다.</summary>
  TContentDecoder = class
  strict private const
    PortionBytes = 16 * 1024;
  strict private
    FStream: z_stream;
    FOpen: Boolean;
    FGzip: Boolean;
    { a member has ended; for gzip another may follow }
    FEnded: Boolean;
    FStarted: Boolean;
    FMaxBytes: Int64;
    FTotal: Int64;
    FPortion: TBytes;
    FError: TNetError;
    procedure Fail(AKind: TNetFailure; const AText: string; ACode: Integer);
  public
    /// <summary>풀 줄 아는 인코딩인가: gzip, x-gzip, deflate(zlib 포장).</summary>
    class function Supports(const ACoding: string): Boolean; static;
    /// <summary>AMaxBytes 는 풀린 크기의 상한이다. 0 은 없음.</summary>
    constructor Create(const ACoding: string; AMaxBytes: Int64);
    destructor Destroy; override;
    /// <summary>입력을 준다. Next 가 거짓을 줄 때까지 그 바이트가 살아 있어야 한다.</summary>
    procedure Put(AData: PByte; ACount: Integer);
    /// <summary>풀린 바이트를 꺼낸다. 다음 Next 까지만 유효하다. 더 없거나 실패했으면 거짓.</summary>
    function Next(out AData: PByte; out ACount: Integer): Boolean;
    /// <summary>본문이 끝났을 때 부른다. 압축 데이터가 온전히 끝났으면(또는 본문이 비었으면) 참.</summary>
    function Finish: Boolean;
    function Failed: Boolean;
    property Error: TNetError read FError;
  end;

/// <summary>Accept-Encoding 에서 우리가 만들 수 있는 것을 고른다: gzip, 아니면 deflate. 받지 않는다고 했거나(q=0) 헤더가 없으면
///   빈 글이다.</summary>
function ChooseContentCoding(const AAcceptEncoding: string): string;
/// <summary>본문 전체를 압축한다. 부호화는 gzip 이나 deflate(zlib 포장).</summary>
function EncodeContent(const AData: TBytes; const ACoding: string): TBytes;

implementation

{$REGION 'uses'}
uses
  Net.Text,
  Net.Http.Headers;
{$ENDREGION}

{ RFC 9110 12.4.2: "q" is 0 to 1 with up to three digits; only whether it is zero matters here }
function IsRefused(const AItem: string): Boolean;
var
  Weight: string;
begin
  if not TryGetParameter(AItem, 'q', Weight) then
    Exit(False);
  Result := True;
  for var Letter in Weight do
    if not (Letter in ['0', '.']) then
      Exit(False);
end;

function ChooseContentCoding(const AAcceptEncoding: string): string;
begin
  Result := '';
  if AAcceptEncoding = '' then
    Exit;

  { 0 not mentioned, 1 welcome, -1 refused }
  var Gzip := 0;
  var Deflate := 0;
  var Others := 0;
  for var Item in AAcceptEncoding.Split([',']) do
  begin
    var Mark := if IsRefused(Item) then -1 else 1;
    var Coding := HeaderMainValue(Item);
    if SameAsciiText(Coding, 'gzip') or SameAsciiText(Coding, 'x-gzip') then
      Gzip := Mark
    else if SameAsciiText(Coding, 'deflate') then
      Deflate := Mark
    else if Coding = '*' then
      Others := Mark;
  end;

  if (Gzip = 1) or ((Gzip = 0) and (Others = 1)) then
    Result := 'gzip'
  else if (Deflate = 1) or ((Deflate = 0) and (Others = 1)) then
    Result := 'deflate';
end;

function EncodeContent(const AData: TBytes; const ACoding: string): TBytes;
const
  Level = 5;
  MemoryLevel = 8;
var
  Stream: z_stream;
begin
  FillChar(Stream, SizeOf(Stream), 0);
  if deflateInit2(Stream, Level, Z_DEFLATED, if SameAsciiText(ACoding, 'deflate') then 15 else 31, MemoryLevel,
    Z_DEFAULT_STRATEGY) <> Z_OK then
    raise ENetError.Create('HTTP: zlib did not start');
  try
    { enough for text at once; grown when it is not }
    SetLength(Result, Length(AData) div 2 + 128);
    Stream.next_in := Pointer(AData);
    Stream.avail_in := Cardinal(Length(AData));
    while True do
    begin
      Stream.next_out := @Result[Stream.total_out];
      Stream.avail_out := Cardinal(Length(Result)) - Cardinal(Stream.total_out);
      var Answer := deflate(Stream, Z_FINISH);
      if Answer = Z_STREAM_END then
        Break;
      if (Answer <> Z_OK) and (Answer <> Z_BUF_ERROR) then
        raise ENetError.CreateFmt('HTTP: compressing failed (%d)', [Answer]);
      SetLength(Result, Length(Result) * 2);
    end;
    SetLength(Result, Stream.total_out);
  finally
    deflateEnd(Stream);
  end;
end;

class function TContentDecoder.Supports(const ACoding: string): Boolean;
begin
  Result := SameAsciiText(ACoding, 'gzip') or SameAsciiText(ACoding, 'x-gzip') or SameAsciiText(ACoding, 'deflate');
end;

constructor TContentDecoder.Create(const ACoding: string; AMaxBytes: Int64);
begin
  inherited Create;
  if not Supports(ACoding) then
    raise ENetError.CreateFmt('HTTP: the content coding "%s" is not known', [ACoding]);

  FGzip := not SameAsciiText(ACoding, 'deflate');
  FMaxBytes := AMaxBytes;
  FError := TNetError.None;
  { 15: the largest window; 16 more asks zlib for the gzip wrapping instead of its own }
  if inflateInit2(FStream, if FGzip then 31 else 15) <> Z_OK then
    raise ENetError.Create('HTTP: zlib did not start');
  FOpen := True;
  SetLength(FPortion, PortionBytes);
end;

destructor TContentDecoder.Destroy;
begin
  if FOpen then
    inflateEnd(FStream);
  inherited;
end;

procedure TContentDecoder.Fail(AKind: TNetFailure; const AText: string; ACode: Integer);
begin
  FError := TNetError.Make(AKind, 'HTTP: ' + AText, ACode);
end;

procedure TContentDecoder.Put(AData: PByte; ACount: Integer);
begin
  if ACount <= 0 then
    Exit;
  FStarted := True;
  FStream.next_in := Pointer(AData);
  FStream.avail_in := Cardinal(ACount);
end;

function TContentDecoder.Next(out AData: PByte; out ACount: Integer): Boolean;
begin
  AData := nil;
  ACount := 0;
  Result := False;
  while FError.Ok do
  begin
    if FEnded then
    begin
      if FStream.avail_in = 0 then
        Exit;
      { RFC 1952 2.2: a gzip file is a series of members }
      if not FGzip or (inflateReset(FStream) <> Z_OK) then
      begin
        Fail(nfProtocol, 'something follows the compressed body', 0);
        Exit;
      end;
      FEnded := False;
    end;

    FStream.next_out := Pointer(FPortion);
    FStream.avail_out := PortionBytes;
    var Answer := inflate(FStream, Z_NO_FLUSH);
    { "nothing to do" is what inflate says when the input is used up }
    if (Answer <> Z_OK) and (Answer <> Z_STREAM_END) and (Answer <> Z_BUF_ERROR) then
    begin
      Fail(nfProtocol, 'the compressed body is damaged', Answer);
      Exit;
    end;

    FEnded := Answer = Z_STREAM_END;
    ACount := PortionBytes - Integer(FStream.avail_out);
    Inc(FTotal, ACount);
    if (FMaxBytes > 0) and (FTotal > FMaxBytes) then
    begin
      ACount := 0;
      Fail(nfTooLarge, 'the body is over its limit once it is decompressed', 0);
      Exit;
    end;
    if ACount > 0 then
    begin
      AData := @FPortion[0];
      Exit(True);
    end;
    if not FEnded then
      Exit;
  end;
end;

function TContentDecoder.Finish: Boolean;
begin
  Result := FError.Ok and (FEnded or not FStarted);
  if FError.Ok and not Result then
    Fail(nfProtocol, 'the compressed body is cut off', 0);
end;

function TContentDecoder.Failed: Boolean;
begin
  Result := not FError.Ok;
end;

end.
