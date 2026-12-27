unit Net.HttpCompress;

{ The content codings a program may choose from and add to: gzip and deflate by Net.Http.Coding (nothing beside the
  program), br and zstd by lumicompress.dll when it is there. The HTTP server and client do not ask this registry: they
  speak gzip and deflate themselves. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.SyncObjs,

  System.Compress;
{$ENDREGION}

const
  /// <summary>압축 출력 청크 크기</summary>
  COMPRESS_BUF_SIZE = 32768;

type
  /// <summary>인코더가 읽을 다음 조각을 준다. 바이트는 다음 호출까지만 있으면 된다. 더 없으면 거짓이거나 0 바이트.</summary>
  TContentChunkFunc = reference to function(const AData: PPointer; const ACount: PNativeInt): Boolean;

  /// <summary><see cref="IHttpContentDecoder.Finish"/> 의 결과.</summary>
  TContentDecodeResult = (
    cdrOk,          // 풀었다(빈 본문 포함)
    cdrCorrupt,     // 깨졌거나 잘린 입력 — 풀 수 없다
    cdrTooLarge     // 입력은 멀쩡할 수 있으나 해제 출력이 상한(SetMaxOutput)을 넘었다
  );

  /// <summary>
  ///   콘텐츠 인코더 인스턴스 (전송 1건당 1개)
  /// </summary>
  /// <remarks>
  ///   Read 는 압축된 청크를 차례로 반환하는 소스이며,
  ///   인터페이스 참조가 해제될 때 내부 압축 상태가 정리됨
  /// </remarks>
  IHttpContentEncoder = interface
    ['{B0A7E1C2-3D4E-4F50-9A1B-2C3D4E5F6071}']
    /// <summary>압축된 다음 데이터 블록을 반환, 더 없으면 False</summary>
    function Read(const AData: PPointer; const ACount: PNativeInt): Boolean;
  end;

  /// <summary>
  ///   콘텐츠 디코더 인스턴스 (응답 1건당 1개)
  /// </summary>
  IHttpContentDecoder = interface
    ['{7A3E5C19-2B84-4D6F-9E01-C45B8A7D3F26}']
    /// <summary>
    ///   압축 데이터 한 조각을 받는다. 해제된 출력은 이 호출이나 <see cref="Finish"/> 에서
    ///   콜백으로 전달된다(구현에 따라 다르다). 정리는 인터페이스 참조가 해제될 때 수행됨
    /// </summary>
    procedure Decode(const AData: Pointer; const ACount: NativeInt; const AOnData: TProc<Pointer, NativeInt>);
    /// <summary>본문이 끝났음을 알리고 남은 출력을 모두 콜백으로 전달한다.</summary>
    /// <param name="AOnData">해제된 출력을 받을 콜백.</param>
    /// <returns>
    ///   <c>cdrOk</c>=풀었다. <c>cdrCorrupt</c>=본문이 깨졌거나 잘려서 풀지 못했다.
    ///   <c>cdrTooLarge</c>=해제 출력이 <see cref="SetMaxOutput"/> 상한을 넘었다(압축 폭탄).
    /// </returns>
    /// <remarks>
    ///   주의: 본문 끝에서 반드시 불러야 한다. 부르지 않으면 조각으로 나뉘어 온 본문이
    ///   <b>아무 오류 없이 빈 본문</b>이 된다(3.8MB gzip 응답이 200 + 0바이트).
    ///   주의: 상한 초과와 손상을 가르는 까닭: 서버는 앞의 것을 413, 뒤의 것을 400 으로 답해야
    ///   한다. 둘을 한데 묶으면 상한에 걸린 정상 요청이 「깨진 본문」으로 거절된다.
    /// </remarks>
    function  Finish(const AOnData: TProc<Pointer, NativeInt>): TContentDecodeResult;
    /// <summary>해제 출력 상한(바이트). 0=무제한(코덱 기본 1GB 안전상한). 압축 폭탄 방어.</summary>
    /// <param name="AMaxOutput">최대 해제 출력 바이트. 0=코덱 기본 상한</param>
    procedure SetMaxOutput(const AMaxOutput: Int64);
  end;

  /// <summary>
  ///   HTTP 콘텐츠 코덱 (content-coding 1종 = br / zstd / gzip / deflate ...)
  /// </summary>
  /// <remarks>
  ///   새 코덱을 THttpContentCodecs.RegisterCodec 로 등록하면
  ///   코어 변경 없이 압축 방식을 추가할 수 있음
  /// </remarks>
  IHttpContentCodec = interface
    ['{D2C9031E-5F60-4172-BC3D-4E5F60718293}']
    /// <summary>압축 해제 디코더를 생성, 실패 시 nil</summary>
    function CreateDecoder: IHttpContentDecoder;

    /// <summary>평문 청크 소스를 받아 압축 인코더를 생성, 실패 시 nil</summary>
    function CreateEncoder(const ASource: TContentChunkFunc): IHttpContentEncoder;

    /// <summary>content-coding 토큰 ('br', 'zstd', 'gzip', 'deflate' 등)</summary>
    function Encoding: string;
  end;

  /// <summary>
  ///   콘텐츠 코덱 레지스트리 (전역)
  /// </summary>
  THttpContentCodecs = class
  strict private
    class var FCodecs: TList<IHttpContentCodec>;
    class var FLock: TCriticalSection;

    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>Content-Encoding 토큰으로 코덱을 조회(디코딩용), 없으면 nil</summary>
    class function Find(const AEncoding: string): IHttpContentCodec; static;

    /// <summary>
    ///   클라이언트가 보낼 Accept-Encoding 값. 등록된 코덱 토큰을 등록 순서(선호 순)로 잇는다.
    /// </summary>
    /// <returns>예: <c>'br, zstd, gzip, deflate'</c>. 등록된 코덱이 없으면 <c>'identity'</c>.</returns>
    /// <remarks>
    ///   주의: <b>풀 수 있는 것만 알린다.</b> 코덱이 없는데 <c>gzip</c> 을 알리면 서버가 압축해
    ///   보내고, 받는 쪽은 그것을 풀지 못한 채 압축된 바이트를 본문으로 넘긴다.
    ///   <para>주의: 코덱이 없을 때 헤더를 비우지 않고 <c>identity</c> 를 준다 — 헤더가 <b>없으면</b>
    ///   RFC 9110 상 「아무 인코딩이나 받는다」는 뜻이 되어 같은 사고가 난다.</para>
    /// </remarks>
    class function AcceptEncoding: string; static;

    /// <summary>
    ///   Accept-Encoding 헤더를 q-value 기준으로 해석하여 최선의 등록 코덱을 선택,
    ///   수용 가능한 것이 없으면 nil
    /// </summary>
    class function Negotiate(const AAcceptEncoding: string): IHttpContentCodec; static;

    /// <summary>코덱 등록 (동일 Encoding 이 이미 있으면 교체)</summary>
    class procedure RegisterCodec(const ACodec: IHttpContentCodec); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Net.Types,
  Net.Http.Coding;
{$ENDREGION}

{$REGION 'TContentCodec (br, zstd 는 lumicompress.dll, gzip, deflate 는 Net.Http.Coding)'}

type
  /// <summary>인코더(원샷). 평문 청크를 모두 모아 1회 압축 후 청크로 방출.</summary>
  TContentEncoder = class(TInterfacedObject, IHttpContentEncoder)
  private
    FSource: TContentChunkFunc;
    FCompress: TFunc<TBytes, TBytes>;
    FOut: TBytes;
    FPos: Integer;
    FCollected: Boolean;
    procedure Collect;
  public
    constructor Create(const ASource: TContentChunkFunc; const ACompress: TFunc<TBytes, TBytes>);

    function Read(const AData: PPointer; const ACount: PNativeInt): Boolean;
  end;

  /// <summary>lumicompress 기반 디코더(원샷). 입력을 누적하고, 본문 끝(Finish)에서 1회 해제 방출.</summary>
  TWholeDecoder = class(TInterfacedObject, IHttpContentDecoder)
  private
    FAlgo: TCompressAlgo;
    FBuf: TBytes;
    FFinished: Boolean;
    FLen: NativeInt;
    FMaxOutput: Int64;   // 해제 출력 상한(0=코덱 기본 1GB 안전상한)
  public
    constructor Create(const AAlgo: TCompressAlgo);

    procedure Decode(const AData: Pointer; const ACount: NativeInt; const AOnData: TProc<Pointer, NativeInt>);
    function  Finish(const AOnData: TProc<Pointer, NativeInt>): TContentDecodeResult;
    procedure SetMaxOutput(const AMaxOutput: Int64);
  end;

  /// <summary>gzip, deflate 디코더. 온 만큼 풀어 넘긴다.</summary>
  TPieceDecoder = class(TInterfacedObject, IHttpContentDecoder)
  strict private
    const
      { when no limit was set }
      DefaultMaxOutput = Int64(1024) * 1024 * 1024;
    var
      FDecoder: TContentDecoder;
      FEncoding: string;
      FMaxOutput: Int64;
      FFinished: Boolean;
  public
    constructor Create(const AEncoding: string);
    destructor Destroy; override;

    procedure Decode(const AData: Pointer; const ACount: NativeInt; const AOnData: TProc<Pointer, NativeInt>);
    function  Finish(const AOnData: TProc<Pointer, NativeInt>): TContentDecodeResult;
    procedure SetMaxOutput(const AMaxOutput: Int64);
  end;

  /// <summary>gzip 이나 deflate 의 코덱.</summary>
  TPlainCodec = class(TInterfacedObject, IHttpContentCodec)
  strict private
    FEncoding: string;
  public
    constructor Create(const AEncoding: string);

    function CreateDecoder: IHttpContentDecoder;
    function CreateEncoder(const ASource: TContentChunkFunc): IHttpContentEncoder;
    function Encoding: string;
  end;

  /// <summary>lumicompress 기반 코덱. DLL/코덱 미가용 시 인코더/디코더 생성이 nil.</summary>
  TContentCodec = class(TInterfacedObject, IHttpContentCodec)
  private
    FAlgo: TCompressAlgo;
    FEncoding: string;
    FLevel: Integer;
  public
    constructor Create(const AEncoding: string; const AAlgo: TCompressAlgo; const ALevel: Integer = 0);

    function CreateDecoder: IHttpContentDecoder;
    function CreateEncoder(const ASource: TContentChunkFunc): IHttpContentEncoder;
    function Encoding: string;
  end;

constructor TContentEncoder.Create(const ASource: TContentChunkFunc; const ACompress: TFunc<TBytes, TBytes>);
begin
  inherited Create;

  FSource := ASource;
  FCompress := ACompress;
end;

procedure TContentEncoder.Collect;
var
  LStream: TBytesStream;
  LInput: TBytes;
  LData: Pointer;
  LSize: NativeInt;
begin
  FCollected := True;

  // 청크 누적 — TBytesStream 의 capacity-doubling 으로 O(n²) SetLength 누적 제거.
  LStream := TBytesStream.Create;
  try
    while True do
    begin
      LData := nil;
      LSize := 0;
      if not Assigned(FSource) or not FSource(@LData, @LSize) or (LData = nil) or (LSize <= 0) then
        Break;
      LStream.WriteBuffer(LData^, LSize);
    end;

    // TBytesStream.Bytes 는 capacity 까지 포함하므로 정확 size 만큼 슬라이스.
    SetLength(LInput, LStream.Size);
    if (LStream.Size > 0) then
      Move(LStream.Bytes[0], LInput[0], LStream.Size);
  finally
    LStream.Free;
  end;

  FOut := FCompress(LInput);
  FPos := 0;
end;

function TContentEncoder.Read(const AData: PPointer; const ACount: PNativeInt): Boolean;
var
  LChunk: Integer;
begin
  if not FCollected then
    Collect;

  if (FPos >= Length(FOut)) then
  begin
    AData^ := nil;
    ACount^ := 0;
    Exit(False);
  end;

  LChunk := Length(FOut) - FPos;
  if (LChunk > COMPRESS_BUF_SIZE) then
    LChunk := COMPRESS_BUF_SIZE;

  AData^ := @FOut[FPos];
  ACount^ := LChunk;
  Inc(FPos, LChunk);
  Result := True;
end;

constructor TWholeDecoder.Create(const AAlgo: TCompressAlgo);
begin
  inherited Create;

  FAlgo := AAlgo;
end;

procedure TWholeDecoder.Decode(const AData: Pointer; const ACount: NativeInt; const AOnData: TProc<Pointer, NativeInt>);
begin
  if FFinished or (ACount <= 0) then
  begin
    Exit;
  end;

  // 주의: 여기서는 풀지 않는다. 조각이 쌓일 때마다 풀어 보면 마지막 조각이 시도 크기에
  //   못 미칠 때 끝내 풀리지 않아 200 + 빈 본문이 되고, 도중에 잘린 입력이 "성공"으로 풀리면
  //   나머지를 버리고 잘린 본문을 내보낼 수도 있다. 원샷 해제라 끝(Finish)에서 한 번 푼다.
  if FLen + ACount > Length(FBuf) then
  begin
    var LCap := Length(FBuf) * 2;
    if LCap < FLen + ACount then
    begin
      LCap := FLen + ACount;
    end;

    SetLength(FBuf, LCap);
  end;

  Move(AData^, FBuf[FLen], ACount);
  Inc(FLen, ACount);
end;

function TWholeDecoder.Finish(const AOnData: TProc<Pointer, NativeInt>): TContentDecodeResult;
begin
  if FFinished then
  begin
    Exit(cdrOk);
  end;

  FFinished := True;
  if FLen = 0 then
  begin
    Exit(cdrOk);
  end;

  SetLength(FBuf, FLen);
  var LOut: TBytes;
  try
    LOut := TCompress.DecompressRaw(FBuf, FAlgo, FMaxOutput);
  except
    // 호출자가 파싱 실패로 올린다 — 상한 초과(413)와 손상(400)을 예외 타입으로 가른다.
    //   하위 클래스(ECompressLimitError)를 먼저 잡아야 한다.
    on E: ECompressLimitError do
    begin
      FBuf := nil;
      Exit(cdrTooLarge);
    end;
    on E: ECompressError do
    begin
      FBuf := nil;
      Exit(cdrCorrupt);
    end;
  end;

  FBuf := nil;
  // 결과가 비어 있는 것은 실패가 아니다 — 실패는 예외로 온다. 빈 본문을 압축해 보낸 경우다.
  if (Length(LOut) > 0) and Assigned(AOnData) then
  begin
    AOnData(@LOut[0], Length(LOut));
  end;

  Result := cdrOk;
end;

procedure TWholeDecoder.SetMaxOutput(const AMaxOutput: Int64);
begin
  FMaxOutput := AMaxOutput;
end;

constructor TContentCodec.Create(const AEncoding: string; const AAlgo: TCompressAlgo; const ALevel: Integer);
begin
  inherited Create;

  FEncoding := AEncoding;
  FAlgo := AAlgo;
  FLevel := ALevel;
end;

function TContentCodec.Encoding: string;
begin
  Result := FEncoding;
end;

function TContentCodec.CreateEncoder(const ASource: TContentChunkFunc): IHttpContentEncoder;
begin
  if not TCompress.Available(FAlgo) then
    Exit(nil);

  var LAlgo := FAlgo;
  var LLevel := FLevel;
  Result := TContentEncoder.Create(ASource,
    function(APlain: TBytes): TBytes
    begin
      Result := TCompress.CompressRaw(APlain, LAlgo, LLevel);
    end);
end;

function TContentCodec.CreateDecoder: IHttpContentDecoder;
begin
  if not TCompress.Available(FAlgo) then
    Exit(nil);

  Result := TWholeDecoder.Create(FAlgo);
end;

constructor TPieceDecoder.Create(const AEncoding: string);
begin
  inherited Create;
  FEncoding := AEncoding;
end;

destructor TPieceDecoder.Destroy;
begin
  FDecoder.Free;
  inherited;
end;

procedure TPieceDecoder.SetMaxOutput(const AMaxOutput: Int64);
begin
  FMaxOutput := AMaxOutput;
end;

procedure TPieceDecoder.Decode(const AData: Pointer; const ACount: NativeInt; const AOnData: TProc<Pointer, NativeInt>);
var
  Data: PByte;
  Count: Integer;
begin
  if FFinished or (ACount <= 0) then
    Exit;

  { made at the first piece: the limit is set after Create }
  if FDecoder = nil then
    FDecoder := TContentDecoder.Create(FEncoding, if FMaxOutput > 0 then FMaxOutput else DefaultMaxOutput);
  if FDecoder.Failed then
    Exit;

  FDecoder.Put(AData, Integer(ACount));
  while FDecoder.Next(Data, Count) do
    if Assigned(AOnData) then
      AOnData(Data, Count);
end;

function TPieceDecoder.Finish(const AOnData: TProc<Pointer, NativeInt>): TContentDecodeResult;
begin
  Result := cdrOk;
  if FFinished then
    Exit;

  FFinished := True;
  { nothing came: an empty body }
  if FDecoder = nil then
    Exit;
  if FDecoder.Failed or not FDecoder.Finish then
    Result := if FDecoder.Error.Kind = nfTooLarge then cdrTooLarge else cdrCorrupt;
end;

constructor TPlainCodec.Create(const AEncoding: string);
begin
  inherited Create;
  FEncoding := AEncoding;
end;

function TPlainCodec.Encoding: string;
begin
  Result := FEncoding;
end;

function TPlainCodec.CreateEncoder(const ASource: TContentChunkFunc): IHttpContentEncoder;
begin
  var LEncoding := FEncoding;
  Result := TContentEncoder.Create(ASource,
    function(APlain: TBytes): TBytes
    begin
      Result := EncodeContent(APlain, LEncoding);
    end);
end;

function TPlainCodec.CreateDecoder: IHttpContentDecoder;
begin
  Result := TPieceDecoder.Create(FEncoding);
end;

{$ENDREGION}

{$REGION 'THttpContentCodecs'}

class constructor THttpContentCodecs.Create;
begin
  FCodecs := TList<IHttpContentCodec>.Create;
  FLock := TCriticalSection.Create;

  // br, zstd 는 lumicompress.dll 이 있을 때에만 등록한다.
  // 동률 q-value 시 먼저 등록된 코덱이 우선 → br > zstd > gzip > deflate.
  if TCompress.Available(caBrotli) then
    RegisterCodec(TContentCodec.Create('br', caBrotli));

  if TCompress.Available(caZstd) then
    RegisterCodec(TContentCodec.Create('zstd', caZstd));

  RegisterCodec(TPlainCodec.Create('gzip'));
  RegisterCodec(TPlainCodec.Create('deflate'));
end;

class destructor THttpContentCodecs.Destroy;
begin
  FreeAndNil(FCodecs);
  FreeAndNil(FLock);
end;

class procedure THttpContentCodecs.RegisterCodec(const ACodec: IHttpContentCodec);
begin
  if (ACodec = nil) then
    Exit;

  FLock.Enter;
  try
    // 동일 Encoding 이 있으면 교체
    for var I := 0 to FCodecs.Count - 1 do
    begin
      if SameText(FCodecs[I].Encoding, ACodec.Encoding) then
      begin
        FCodecs[I] := ACodec;
        Exit;
      end;
    end;

    FCodecs.Add(ACodec);
  finally
    FLock.Leave;
  end;
end;

class function THttpContentCodecs.Negotiate(const AAcceptEncoding: string): IHttpContentCodec;
var
  LPart, LName, LParam: string;
  LSemi: TArray<string>;
  LQ, LStarQ, LBestQ: Double;
  LStarSeen: Boolean;
  LQMap: TDictionary<string, Double>;
  LCodec: IHttpContentCodec;
begin
  Result := nil;
  if (Trim(AAcceptEncoding) = '') then
    Exit;

  LQMap := TDictionary<string, Double>.Create;
  try
    LStarSeen := False;
    LStarQ := 0;

    // Accept-Encoding 파싱: "br;q=1.0, gzip;q=0.8, *;q=0.1"
    for LPart in AAcceptEncoding.Split([',']) do
    begin
      LSemi := LPart.Split([';']);
      if (Length(LSemi) = 0) then Continue;

      LName := LSemi[0].Trim.ToLower;
      if (LName = '') then Continue;

      LQ := 1.0;
      for var I := 1 to High(LSemi) do
      begin
        LParam := LSemi[I].Trim.ToLower;
        if LParam.StartsWith('q=') then
          LQ := StrToFloatDef(LParam.Substring(2), 1.0, TFormatSettings.Invariant);
      end;

      if (LName = '*') then
      begin
        LStarSeen := True;
        LStarQ := LQ;
      end
      else
        LQMap.AddOrSetValue(LName, LQ);
    end;

    LBestQ := 0;

    FLock.Enter;
    try
      for LCodec in FCodecs do
      begin
        if not LQMap.TryGetValue(LCodec.Encoding.ToLower, LQ) then
        begin
          if LStarSeen then
            LQ := LStarQ
          else
            LQ := 0; // 명시되지 않고 와일드카드도 없으면 수용 불가
        end;

        if (LQ > 0) and (LQ > LBestQ) then
        begin
          LBestQ := LQ;
          Result := LCodec;
        end;
      end;
    finally
      FLock.Leave;
    end;
  finally
    LQMap.Free;
  end;
end;

class function THttpContentCodecs.Find(const AEncoding: string): IHttpContentCodec;
var
  LCodec: IHttpContentCodec;
begin
  Result := nil;
  if (Trim(AEncoding) = '') then
    Exit;

  FLock.Enter;
  try
    for LCodec in FCodecs do
    begin
      if SameText(LCodec.Encoding, AEncoding) then
        Exit(LCodec);
    end;
  finally
    FLock.Leave;
  end;
end;

class function THttpContentCodecs.AcceptEncoding: string;
begin
  var LBuilder := TStringBuilder.Create;
  try
    FLock.Enter;
    try
      for var LCodec in FCodecs do
      begin
        if LBuilder.Length > 0 then
        begin
          LBuilder.Append(', ');
        end;

        LBuilder.Append(LCodec.Encoding);
      end;
    finally
      FLock.Leave;
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;

  if Result = '' then
  begin
    Result := 'identity';
  end;
end;

{$ENDREGION}

end.
