{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.HttpParser;

interface

uses
  System.SysUtils,
  System.Classes,
  System.Math,

  Net.HttpUtils,
  Net.HttpCompress;

type
  /// <summary>HTTP 파서의 진행 상태.</summary>
  THttpParseState = (psIdle, psHeader, psBodyData, psChunkSize, psChunkData, psChunkEnd, psTrailer, psDone,
    psBodyUntilClose);

  TOnHeaderData = procedure(const ADataPtr: Pointer; const ADataSize: Integer) of object;
  TOnGetHeaderValue = function(const AHeaderName: string; out AHeaderValue: string): Boolean of object;
  TOnHeaderCount = function(const AHeaderName: string): Integer of object;   // 헤더 등장 횟수(중복 검출)
  TOnBodyBegin = procedure of object;
  TOnBodyData = procedure(const ADataPtr: Pointer; const ADataSize: Integer) of object;
  TOnBodyEnd = procedure of object;
  TOnParseBegin = procedure of object;
  TOnParseSuccess = procedure of object;
  TOnParseFailed = procedure(const ACode: Integer; const AError: string) of object;

  /// <summary>HTTP/1.1 요청·응답 파서. 수신 버퍼를 조각씩 받아 헤더·본문을 콜백으로 넘긴다.</summary>
  THttpParser = class
  private
    FMaxHeaderSize: Int64;
    FMaxHeaderCount: Integer;
    FMaxBodyDataSize: Int64;
    FOnHeaderData: TOnHeaderData;
    FOnGetHeaderValue: TOnGetHeaderValue;
    FOnHeaderCount: TOnHeaderCount;
    FOnBodyBegin: TOnBodyBegin;
    FOnBodyData: TOnBodyData;
    FOnBodyEnd: TOnBodyEnd;
    FOnParseBegin: TOnParseBegin;
    FOnParseSuccess: TOnParseSuccess;
    FOnParseFailed: TOnParseFailed;

    FContentLength: Int64;
    FTransferEncoding, FContentEncoding: string;
    FIsChunked: Boolean;
    FFailed: Boolean;   // 파스 실패(치명) → 이후 입력을 모두 소비하고 무시(무한 재파싱 방지)

    FParsedBodySize: Int64;
    FParseState: THttpParseState;
    // 줄 끝 상태(헤더·트레일러·청크 끝 공용): 0=줄 안, 1=CR 직후, 2=CRLF 직후(줄 머리), 3=CRLF 뒤 CR
    FEolState: Integer;
    FChunkLineCR: Boolean;   // chunk-size 줄에서 CR 을 보고 LF 를 기다리는 중(버퍼 경계를 넘을 수 있다)
    FIsResponse: Boolean;
    FNoBody: Boolean;
    FInterim: Boolean;
    FRejectCode: Integer;
    FRejectText: string;
    FHeaderStream, FChunkSizeStream: TMemoryStream;
    FChunkSize, FChunkLeftSize: Integer;
    FTrailerSize: Integer;   // psTrailer 누적 바이트 추적(상한 초과 시 거부)

    // 동적 압축 해제 (플러그인 코덱 기반, Content-Encoding 으로 선택)
    FDecoder: IHttpContentDecoder;
    FDecodeCb: TProc<Pointer, NativeInt>;   // 디코더 출력 콜백(1회 생성, 청크마다 재할당 회피)

    procedure _OnHeaderData(const ADataPtr: Pointer; const ADataSize: Integer);
    function _OnGetHeaderValue(const AHeaderName: string; out AHeaderValue: string): Boolean;
    function _OnHeaderCount(const AHeaderName: string): Integer;
    procedure _OnBodyBegin;
    procedure _OnBodyData(const ADataPtr: Pointer; const ADataSize: Integer);
    procedure _OnBodyEnd;
    procedure _OnParseBegin;
    procedure _OnParseSuccess;
    procedure _OnParseFailed(const ACode: Integer; const AError: string);

    /// <summary>본문이 <see cref="MaxBodyDataSize"/> 를 넘었다 — 역할에 맞는 코드로 실패시킨다.</summary>
    /// <remarks>
    ///   주의: 요청(서버)이면 <c>413 Content Too Large</c>(RFC 9110 §15.5.14) — 400 이면 클라이언트는
    ///   무엇이 잘못됐는지 모른다. 응답(클라이언트)은 상대에게 보낼 상태가 아니라 내부 실패
    ///   코드이므로 종전대로 400 이다.
    /// </remarks>
    procedure _OnBodyTooLarge;

    /// <summary>헤더 이름과 콜론 사이에 공백이 낀 줄이 있는가.</summary>
    /// <param name="ARawHeader">요청줄을 포함한 헤더 블록 원문.</param>
    /// <returns>한 줄이라도 <c>이름SP:</c> 꼴이면 True.</returns>
    /// <remarks>
    ///   주의: RFC 9112 §5.1 은 이 요청을 <b>400 으로 거절하라고 강제한다(MUST)</b>.
    ///   까다로움이 아니라 <b>파서마다 해석이 갈리는 것으로 유명한 자리</b>라서다 —
    ///   어떤 구현은 <c>X-Foo </c> 를 이름으로 받아들이고 어떤 구현은 <c>X-Foo</c> 로
    ///   정규화한다. 프록시와 원 서버가 갈리면 그 틈이 곧 요청 스머글링·캐시 오염의
    ///   통로다. 우리 서버는 <b>프록시 뒤</b>에 사는 것을 전제하므로 더더욱 거절해야 한다.
    ///   주의: <b>이어붙임 줄(obs-fold)은 건너뛴다</b> — SP/HTAB 로 시작하는 줄은 헤더 이름이
    ///   아니라 앞 줄의 연속이라, 검사하면 멀쩡한 요청을 거절한다.
    /// </remarks>
    function  _HasSpaceBeforeColon(const ARawHeader: string): Boolean;
    /// <summary>요청줄 다음 줄 가운데 SP·HTAB 로 시작하는(obs-fold) 줄이 있는가.</summary>
    class function _HasObsFold(const ARawHeader: string): Boolean; static;
    /// <summary>요청 헤더 블록의 구조를 본다 — 요청줄 모양·버전, 콜론 없는 헤더 줄, 헤더 개수.</summary>
    /// <param name="AData">요청줄을 포함한 헤더 블록 바이트.</param>
    /// <param name="ASize">바이트 수.</param>
    /// <param name="AError">거절 사유.</param>
    /// <returns>통과면 0, 아니면 응답할 상태 코드(400·431·505).</returns>
    /// <remarks>
    ///   주의: 문자열로 풀지 않고 바이트를 그대로 훑는다 — 요청마다 도는 자리라 줄 배열·부분 문자열을
    ///   만들면 keep-alive 처리량이 눈에 띄게 준다. 보는 것은 모두 ASCII(SP·CR LF·':'·tchar·버전)라
    ///   UTF-8 로 푼 문자열에서 보던 것과 결과가 같다.
    /// </remarks>
    function  _CheckRequestStructure(const AData: Pointer; const ASize: Integer; out AError: string): Integer;

    procedure _Reset;
    procedure SetMaxBodyDataSize(const AValue: Int64);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>수신 버퍼를 HTTP 메시지로 파싱하며 해당 콜백을 호출한다.</summary>
    procedure Decode(var ABuf: Pointer; var ALen: Integer);

    /// <summary>연결이 닫혔을 때 「닫힘으로 끝나는 본문」을 마무리한다.</summary>
    /// <returns>
    ///   닫힘 대기 중인 응답을 성공으로 끝냈으면 True. 그런 응답이 없었거나(다른 상태에서
    ///   끊김) 마무리 중 실패했으면 False — 이때 호출측은 평소의 끊김 처리를 한다.
    /// </returns>
    /// <remarks>
    ///   주의: <see cref="IsResponse"/> 일 때만 이 상태에 들어간다. 요청은 길이가 없으면 본문이
    ///   없는 것이지 닫힐 때까지 읽는 것이 아니다(RFC 9112 §6.3 7번 대 8번).
    /// </remarks>
    function  FinishOnClose: Boolean;

    /// <summary>본문 콜백(시작·조각·끝) 안에서 이 메시지를 거절한다.</summary>
    /// <param name="ACode">OnParseFailed 로 넘길 상태 코드(보통 400).</param>
    /// <param name="AError">OnParseFailed 로 넘길 사유.</param>
    /// <remarks>
    ///   주의: 콜백 안에서 예외를 던지지 않고 표시만 한다 — 압축 해제 중이면 그 콜백은
    ///   디코더를 거쳐 불리므로 예외가 디코더를 가로질러 풀린다. 파서가 콜백에서 돌아온
    ///   뒤 표시를 보고 실패로 끝낸다.
    /// </remarks>
    procedure Reject(const ACode: Integer; const AError: string);

    /// <summary>헤더 블록 상한(바이트). 0 이하면 제한 없음.</summary>
    property MaxHeaderSize: Int64 read FMaxHeaderSize write FMaxHeaderSize;
    /// <summary>요청 헤더 줄 수 상한. 넘으면 431. 0 이하면 제한 없음. 응답 파싱에는 쓰지 않는다.</summary>
    property MaxHeaderCount: Integer read FMaxHeaderCount write FMaxHeaderCount;

    /// <summary>메시지 사이(다음 메시지의 첫 바이트를 아직 받지 않은 상태)인가.</summary>
    function IsIdle: Boolean;
    /// <summary>본문 상한(바이트, 압축 해제 후 포함). 0 이하면 제한 없음.</summary>
    /// <remarks>본문 시작 콜백(OnBodyBegin) 안에서 바꾸면 그 메시지부터 적용된다(압축 해제 상한 포함).</remarks>
    property MaxBodyDataSize: Int64 read FMaxBodyDataSize write SetMaxBodyDataSize;
    /// <summary>파싱이 실패로 끝났는가 — 그 뒤의 입력은 모두 버린다.</summary>
    property Failed: Boolean read FFailed;

    /// <summary>응답을 파싱하는가(클라이언트). 길이 없는 본문을 닫힘까지 읽는 것은 응답뿐이다.</summary>
    property IsResponse: Boolean read FIsResponse write FIsResponse;

    /// <summary>
    ///   이 메시지에 본문이 없다 — OnHeaderData 안에서 세운다(HEAD 의 응답, 1xx/204/304).
    ///   Content-Length 가 있어도 본문을 기다리지 않는다(RFC 9112 §6.3 1번). 메시지마다 초기화된다.
    /// </summary>
    property NoBody: Boolean read FNoBody write FNoBody;

    /// <summary>
    ///   이 메시지는 중간 응답(1xx, 101 제외)이다 — OnHeaderData 안에서 세운다. 성공 콜백 없이
    ///   버리고 같은 파싱 안에서 다음 헤더를 읽는다. 메시지마다 초기화된다.
    /// </summary>
    property Interim: Boolean read FInterim write FInterim;

    /// <summary>헤더 원문 데이터가 들어올 때 호출된다.</summary>
    property OnHeaderData: TOnHeaderData read FOnHeaderData write FOnHeaderData;
    /// <summary>헤더 값을 이름으로 조회하는 콜백. 찾으면 True.</summary>
    property OnGetHeaderValue: TOnGetHeaderValue read FOnGetHeaderValue write FOnGetHeaderValue;
    /// <summary>헤더 이름의 등장 횟수를 돌려주는 콜백.</summary>
    property OnHeaderCount: TOnHeaderCount read FOnHeaderCount write FOnHeaderCount;
    /// <summary>본문 수신이 시작될 때 호출된다.</summary>
    property OnBodyBegin: TOnBodyBegin read FOnBodyBegin write FOnBodyBegin;
    /// <summary>본문 데이터 조각이 들어올 때 호출된다.</summary>
    property OnBodyData: TOnBodyData read FOnBodyData write FOnBodyData;
    /// <summary>본문 수신이 끝날 때 호출된다.</summary>
    property OnBodyEnd: TOnBodyEnd read FOnBodyEnd write FOnBodyEnd;
    /// <summary>메시지 파싱이 시작될 때 호출된다.</summary>
    property OnParseBegin: TOnParseBegin read FOnParseBegin write FOnParseBegin;
    /// <summary>메시지 파싱이 성공으로 끝날 때 호출된다.</summary>
    property OnParseSuccess: TOnParseSuccess read FOnParseSuccess write FOnParseSuccess;
    /// <summary>메시지 파싱이 실패할 때 호출된다. ACode 는 상태 코드, AError 는 사유.</summary>
    property OnParseFailed: TOnParseFailed read FOnParseFailed write FOnParseFailed;
  end;

/// <summary>Content-Length 값을 RFC 9110 §8.6 의 <c>1*DIGIT</c> 로만 읽는다.</summary>
/// <returns>숫자만으로 된 값이고 Int64 에 들어가면 True.</returns>
/// <remarks>주의: StrToInt64 는 <c>$10</c>·<c>0x10</c>·<c>+5</c> 까지 받아 앞단 프록시와 본문 경계가 갈린다(요청 스머글링).</remarks>
function TryParseContentLength(const AValue: string; out ALength: Int64): Boolean;

/// <summary>chunk-size 줄(CRLF 제외)을 RFC 9112 §7.1 대로 읽는다 — <c>1*HEXDIG</c> 뒤에 선택적 chunk-ext.</summary>
/// <returns>크기가 16진 숫자만이고 Integer 에 들어가며, 확장이 제어 문자를 담지 않으면 True.</returns>
/// <remarks>주의: 확장(<c>;name=value</c>)은 해석하지 않고 형식만 본다. <c>$</c>·<c>0x</c>·부호·앞 공백은 거부한다 —
///   StrToInt 로 읽으면 앞단 프록시와 청크 경계가 갈린다(요청 스머글링).</remarks>
function TryParseChunkSize(const ALine: string; out ASize: Integer): Boolean;

implementation

function TryParseContentLength(const AValue: string; out ALength: Int64): Boolean;
var
  LDigit: Int64;
begin
  ALength := -1;
  if (AValue = '') then
  begin
    Exit(False);
  end;

  var LValue: Int64 := 0;
  for var C in AValue do
  begin
    if (C < '0') or (C > '9') then
    begin
      Exit(False);
    end;

    LDigit := Ord(C) - Ord('0');
    if (LValue > (High(Int64) - LDigit) div 10) then
    begin
      Exit(False);
    end;

    LValue := LValue * 10 + LDigit;
  end;

  ALength := LValue;
  Result := True;
end;

function TryParseChunkSize(const ALine: string; out ASize: Integer): Boolean;
var
  I, LDigit: Integer;
  LValue: Int64;
  C: Char;
begin
  ASize := -1;
  Result := False;
  LValue := 0;
  I := 1;
  while (I <= Length(ALine)) do
  begin
    C := ALine[I];
    case C of
      '0'..'9': LDigit := Ord(C) - Ord('0');
      'a'..'f': LDigit := Ord(C) - Ord('a') + 10;
      'A'..'F': LDigit := Ord(C) - Ord('A') + 10;
    else
      Break;
    end;

    LValue := LValue * 16 + LDigit;
    if (LValue > MaxInt) then
    begin
      Exit;
    end;

    Inc(I);
  end;

  // 숫자가 하나도 없으면(빈 줄·'$'·부호·앞 공백) 거부
  if (I = 1) then
  begin
    Exit;
  end;

  if (I <= Length(ALine)) then
  begin
    // 숫자 뒤에는 BWS 와 ';' 로 시작하는 확장만 올 수 있다
    while (I <= Length(ALine)) and ((ALine[I] = ' ') or (ALine[I] = #9)) do
    begin
      Inc(I);
    end;

    if (I > Length(ALine)) or (ALine[I] <> ';') then
    begin
      Exit;
    end;

    for var J := I to Length(ALine) do
    begin
      C := ALine[J];
      if ((C < ' ') and (C <> #9)) or (C = #127) then
      begin
        Exit;
      end;
    end;
  end;

  ASize := Integer(LValue);
  Result := True;
end;

const
  MAX_CHUNK_SIZE_LINE = 64;   // chunk-size 라인(+extension) 최대 길이
  MAX_TRAILER_BYTES   = 8192; // 마지막 chunk 이후 trailer 누적 바이트 상한

{ THttpParser }

constructor THttpParser.Create;
begin
  FHeaderStream := TMemoryStream.Create;
  FChunkSizeStream := TMemoryStream.Create;   // 1회 생성·재사용(Clear) → 응답마다 재할당/누수 회피
  FParseState := psIdle;

  // 디코더 출력 콜백을 1회 생성(압축 본문 청크마다 클로저 재할당 방지)
  FDecodeCb :=
    procedure(AData: Pointer; ACount: NativeInt)
    begin
      if Assigned(FOnBodyData) then
        FOnBodyData(AData, Integer(ACount));
    end;
end;

destructor THttpParser.Destroy;
begin
  FreeAndNil(FHeaderStream);
  FreeAndNil(FChunkSizeStream);

  inherited;
end;

procedure THttpParser.Decode(var ABuf: Pointer; var ALen: Integer);
var
  LPtr, LPtrEnd: PByte;
  LChunkSize: Integer;
  LLineStr, LContentLength: string;
begin
  {
  HTTP/1.1 200 OK
  Content-Type: application/json;charset=utf-8
  Content-Encoding: gzip
  Transfer-Encoding: chunked
  }
  {
  HTTP/1.1 200 OK
  Content-Type: text/plain
  Transfer-Encoding: chunked

  7\r\n
  Chunk 1\r\n
  6\r\n
  Chunk 2\r\n
  0\r\n
  \r\n
  }

  try
    // 치명적 파스 실패 후에는 남은/후속 입력을 모두 소비하고 무시한다.
    // (실패 경로가 ABuf/ALen 을 갱신하지 않고 Exit 하면 호출측 'while ALen>0' 가 같은 버퍼를
    //  무한 재파싱 → CPU 스핀 + 연결 미종료. 여기서 ALen:=0 으로 드라이버 루프를 끝낸다.)
    if FFailed then
    begin
      ABuf := PByte(ABuf) + ALen;
      ALen := 0;
      Exit;
    end;

    if (FParseState = psIdle) then
    begin
      FParseState := psHeader;
      _OnParseBegin;
    end;

    // 여기서 서버가 전송한 응답 데이터를 파싱
    LPtr := ABuf;
    LPtrEnd := LPtr + ALen;

    // 루프로 패킷 뭉침(sticky packet)을 처리, 재귀 호출보다 자원 절약
    while (LPtr < LPtrEnd) and (FParseState <> psDone) do
    begin
      case FParseState of
        psHeader:
          begin
            // \r\n\r\n 종료(또는 버퍼 끝)까지 스캔만 한 뒤 누적분을 한 번에 기록하여
            // 바이트당 TMemoryStream.Write 가상 호출을 제거
            var LScan: PByte := LPtr;
            var LHdrDone: Boolean := False;
            var LBadEol: Boolean := False;
            while (LScan < LPtrEnd) do
            begin
              // 주의: 줄 끝은 CRLF 하나만 받는다. bare LF 를 줄 끝으로 받으면 앞단(프록시)과
              //   줄 경계가 갈려 <c>X: a\nContent-Length: 5</c> 처럼 다른 헤더 값 뒤에 숨긴
              //   프레이밍 헤더가 한쪽에서만 보인다 — 요청 스머글링. curl·브라우저는 늘 CRLF 다.
              case LScan^ of
                13{\r}:
                  if (FEolState = 0) or (FEolState = 2) then
                    Inc(FEolState)
                  else
                    LBadEol := True;
                10{\n}:
                  if (FEolState = 1) or (FEolState = 3) then
                    Inc(FEolState)
                  else
                    LBadEol := True;
              else
                if (FEolState = 1) or (FEolState = 3) then
                  LBadEol := True
                else
                  FEolState := 0;
              end;

              if LBadEol then
              begin
                Break;
              end;

              Inc(LScan);

              // 빈 줄(헤더 종료): CRLFCRLF
              if (FEolState = 4) then
              begin
                LHdrDone := True;
                Break;
              end;
            end;

            if LBadEol then
            begin
              _OnParseFailed(400, 'Bare CR or LF in header.');
              Exit;
            end;

            var LRun: NativeInt := LScan - LPtr;

            // Header 크기 초과
            if (FMaxHeaderSize > 0) and (FHeaderStream.Size + LRun > FMaxHeaderSize) then
            begin
              // 요청(서버)은 431 Request Header Fields Too Large(RFC 6585 §5) — 400 이면 클라이언트는
              // 무엇을 줄여야 하는지 모른다. 응답(클라이언트)은 내부 실패 코드라 종전대로 400.
              if FIsResponse then
              begin
                _OnParseFailed(400, 'Request header too large.');
              end
              else
              begin
                _OnParseFailed(431, 'Request header too large.');
              end;

              Exit;
            end;

            // 누적분을 한 번에 기록
            FHeaderStream.Write(LPtr^, LRun);
            LPtr := LScan;

            // HTTP 헤더 수신 완료(\r\n\r\n 이 HTTP 헤더 종료 표시)
            if LHdrDone then
            begin
              FEolState := 0;
              FNoBody := False;
              FInterim := False;

              // 주의: 요청 줄·헤더 줄의 모양은 헤더 콜백 <b>전에</b> 본다 — 콜백이 깨진 요청 줄을 풀다
              //   예외로 연결을 끊으면 상대는 상태 코드 없이 닫힘만 본다.
              if not FIsResponse then
              begin
                var LStructError: string;
                var LStructCode := _CheckRequestStructure(FHeaderStream.Memory, FHeaderStream.Size, LStructError);
                if (LStructCode <> 0) then
                begin
                  _OnParseFailed(LStructCode, LStructError);
                  Exit;
                end;
              end;

              // Header 디코드 콜백 호출
              _OnHeaderData(FHeaderStream.Memory, FHeaderStream.Size);

              // 중간 응답(100 Continue 등)은 버리고 이어지는 최종 응답의 헤더를 읽는다.
              if FInterim then
              begin
                FHeaderStream.Clear;
                Continue;
              end;

              // 주의: 헤더 블록 원문을 한 번만 뽑아 아래 구조 검사들이 공유한다.
              var LRawHeader: string;
              LRawHeader := THttpUtils.HeaderBytesToString(FHeaderStream.Memory, FHeaderStream.Size);

              // 주의: 헤더 콜백 안에서 요청을 거절할 수 있다(경로 정규화 실패 등). 본문 콜백과 달리
              //   본문이 없는 요청은 그 뒤 검사할 자리가 없으므로 여기서 본다.
              if (not FIsResponse) and (FRejectCode <> 0) then
              begin
                _OnParseFailed(FRejectCode, FRejectText);
                Exit;
              end;

              var LFirstLine := LRawHeader;
              var LFirstEoL := LRawHeader.IndexOf(#13#10);
              if (LFirstEoL < 0) then
                LFirstEoL := LRawHeader.IndexOf(#10);
              if (LFirstEoL > 0) then
                LFirstLine := LRawHeader.Substring(0, LFirstEoL);

              // 헤더 이름과 콜론 사이의 공백 거부 — RFC 9112 §5.1 MUST(_HasSpaceBeforeColon 주석)
              if _HasSpaceBeforeColon(LRawHeader) then
              begin
                _OnParseFailed(400, 'Whitespace before header colon.');
                Exit;
              end;

              // 주의: obs-fold(SP·HTAB 로 시작하는 이어붙임 줄)는 서버가 400 으로 거절하거나 펼쳐야 한다(RFC 9112 §5.2).
              //   펼치지 않고 지나가면 앞단과 헤더 값이 갈린다 — 요청은 거절한다. 응답은 THttpHeader.Decode 가 펼친다.
              if (not FIsResponse) and _HasObsFold(LRawHeader) then
              begin
                _OnParseFailed(400, 'Obsolete line folding in header.');
                Exit;
              end;

              // 주의: Host 헤더가 둘 이상이면 거부한다. 규격은 HTTP/1.1 에 대해 MUST 지만
              //   버전을 가리지 않고 막는다 — 둘인 것이 정당한 경우가 없고, 프록시가 첫
              //   번째로 라우팅하는데 원 서버가 두 번째를 보면 그 불일치 자체가 공격
              //   표면이다(RFC 9112 §3.2).
              if (_OnHeaderCount(HEADER_HOST) > 1) then
              begin
                _OnParseFailed(400, 'Duplicate Host header.');
                Exit;
              end;

              // 주의: HTTP/1.1 요청에 Host 가 없으면 거부 — RFC 9112 §3.2 MUST.
              //   HTTP/1.0 은 Host 가 선택이라 그대로 둔다.
              if LFirstLine.EndsWith(' HTTP/1.1', True)
                and (_OnHeaderCount(HEADER_HOST) = 0) then
              begin
                _OnParseFailed(400, 'Missing Host header.');
                Exit;
              end;

              // 데이터 본문 길이
              _OnGetHeaderValue(HEADER_CONTENT_LENGTH, LContentLength);

              // 데이터의 인코딩 방식
              // 인코딩 방식은 한 가지뿐: chunked
              // Header 에 Transfer-Encoding 이 없으면 데이터는 연속적이며, 청크 인코딩을 사용하지 않음
              // 이론적으로 Transfer-Encoding 과 Content-Length 는 둘 중 하나만 존재해야 함
              _OnGetHeaderValue(HEADER_TRANSFER_ENCODING, FTransferEncoding);

              // 데이터의 압축 방식
              // 가능한 값: gzip deflate br 중 하나
              // br: Brotli 압축 알고리즘, Brotli 는 일반적으로 gzip 과 deflate 보다 효율적
              _OnGetHeaderValue(HEADER_CONTENT_ENCODING, FContentEncoding);

              if not TryParseContentLength(Trim(LContentLength), FContentLength) then
              begin
                FContentLength := -1;
              end;
              FIsChunked := SameText(FTransferEncoding, 'chunked');

              // 중복 Content-Length 거부(서로 다른 값이면 프록시/서버 프레이밍 불일치 → 스머글링).
              // 콤마-리스트 형태("10, 20")는 숫자만이 아니라 -1 이 되어 아래 Invalid CL 에서 걸린다. RFC 7230 §3.3.2
              if (_OnHeaderCount(HEADER_CONTENT_LENGTH) > 1) then
              begin
                _OnParseFailed(400, 'Duplicate Content-Length.');
                Exit;
              end;

              // Transfer-Encoding 은 정확히 'chunked' 하나만 허용. 다중 TE 헤더 또는 최종 인코딩이
              // chunked 가 아닌 경우("chunked, gzip"/"x-chunked"/"identity") 거부 — TE-not-chunked 스머글링.
              if (FTransferEncoding <> '')
                and ((not FIsChunked) or (_OnHeaderCount(HEADER_TRANSFER_ENCODING) > 1)) then
              begin
                _OnParseFailed(400, 'Invalid Transfer-Encoding.');
                Exit;
              end;

              // HTTP/1.0 + Transfer-Encoding 은 RFC 7230 §A.2 위반.
              // HTTP/1.0 프록시/서버는 TE 를 알 수 없으므로 다운스트림이 CL 만 보고 본문 프레이밍을
              // 다르게 해석 가능 — 스머글링 위험. 거부.
              if (FTransferEncoding <> '') and LFirstLine.EndsWith(' HTTP/1.0', True) then
              begin
                _OnParseFailed(400, 'HTTP/1.0 with Transfer-Encoding not allowed.');
                Exit;
              end;

              // 요청 스머글링(CL.TE/TE.CL) 방어: Content-Length 와 Transfer-Encoding 이 함께 오면 거부.
              // (프록시/서버가 프레이밍 경계를 다르게 해석하는 것을 차단 — RFC 7230 §3.3.3)
              if FIsChunked and (LContentLength <> '') then
              begin
                _OnParseFailed(400, 'Both Content-Length and Transfer-Encoding present.');
                Exit;
              end;

              // 비-chunked 인데 Content-Length 가 1*DIGIT 가 아니면 거부(애매한 본문 경계 → 스머글링 방지)
              if (not FIsChunked) and (LContentLength <> '') and (FContentLength < 0) then
              begin
                _OnParseFailed(400, 'Invalid Content-Length.');
                Exit;
              end;

              // 주의: 요청은 본문 시작 콜백 <b>뒤에</b> 본다(아래) — 그 콜백이 이 요청만의 상한을 정할 수 있다.
              if FIsResponse and (not FNoBody) and (FMaxBodyDataSize > 0) and (FContentLength > FMaxBodyDataSize) then
              begin
                _OnBodyTooLarge;
                Exit;
              end;

              // ContentLength 가 0 보다 크거나 Chunked 인코딩이면 body 데이터를 더 수신해야 함
              // 주의: NoBody(HEAD 의 응답·1xx/204/304)는 Content-Length 가 있어도 본문이 없다 —
              //   기다리면 오지 않는 바이트를 타임아웃까지 기다린다.
              // 주의: 길이도 chunked 도 없는 <b>응답</b>은 연결이 닫힐 때까지가 본문이다(HTTP/1.0 식).
              //   요청은 그렇지 않다 — 요청에 이것을 적용하면 GET 이 닫힐 때까지 멈춘다.
              if FNoBody then
              begin
                FParseState := psDone;
                Break;
              end
              else
              if (FContentLength > 0) or FIsChunked then
              begin
                FParsedBodySize := 0;

                if FIsChunked then
                begin
                  FParseState := psChunkSize;
                  FChunkSizeStream.Clear;   // 재사용(생성자에서 1회 생성)
                  FChunkLineCR := False;
                end else
                  FParseState := psBodyData;

                _OnBodyBegin();

                // 콜백이 정한(또는 그대로 둔) 상한으로 Content-Length 를 본다 — 본문 바이트를 받기 전이다.
                if (not FIsResponse) and (FMaxBodyDataSize > 0) and (FContentLength > FMaxBodyDataSize) then
                begin
                  _OnBodyTooLarge;
                  Exit;
                end;
              end
              else
              if FIsResponse and (LContentLength = '') then
              begin
                FParsedBodySize := 0;
                FParseState := psBodyUntilClose;
                _OnBodyBegin();
              end else
              begin
                FParseState := psDone;
                Break;
              end;
            end;
          end;

        // Chunked 인코딩이 아닌 Post 데이터(ContentLength 가 있음)
        psBodyData:
          begin
            LChunkSize := Min((FContentLength - FParsedBodySize), LPtrEnd - LPtr);
            if (FMaxBodyDataSize > 0) and (FParsedBodySize + LChunkSize > FMaxBodyDataSize) then
            begin
              _OnBodyTooLarge;
              Exit;
            end;

            _OnBodyData(LPtr, LChunkSize);

            Inc(FParsedBodySize, LChunkSize);
            Inc(LPtr, LChunkSize);

            if (FParsedBodySize >= FContentLength) then
            begin
              FParseState := psDone;
              _OnBodyEnd();
              Break;
            end;
          end;

        // 길이도 chunked 도 없는 응답: 닫힐 때까지 전부 본문(끝맺음은 FinishOnClose)
        psBodyUntilClose:
          begin
            LChunkSize := LPtrEnd - LPtr;
            if (FMaxBodyDataSize > 0) and (FParsedBodySize + LChunkSize > FMaxBodyDataSize) then
            begin
              _OnBodyTooLarge;
              Exit;
            end;

            _OnBodyData(LPtr, LChunkSize);

            Inc(FParsedBodySize, LChunkSize);
            Inc(LPtr, LChunkSize);
          end;

        // Chunked 인코딩: 청크 크기 줄 — CR 또는 LF 까지 한 번에 스캔 후 일괄 write
        // 주의: 줄 끝은 CRLF 만 받는다(헤더와 같은 이유). CR 과 LF 가 버퍼 경계에서 갈릴 수 있어
        //   CR 을 본 사실을 FChunkLineCR 로 넘긴다.
        psChunkSize:
          begin
            if not FChunkLineCR then
            begin
              var LScan: PByte := LPtr;
              while (LScan < LPtrEnd) and (LScan^ <> 13) and (LScan^ <> 10) do
              begin
                Inc(LScan);
              end;

              if (LScan > LPtr) then
              begin
                FChunkSizeStream.Write(LPtr^, LScan - LPtr);
                if (FChunkSizeStream.Size > MAX_CHUNK_SIZE_LINE) then
                begin
                  _OnParseFailed(400, 'Chunk size line too large.');
                  Exit;
                end;
              end;

              LPtr := LScan;
              if (LPtr = LPtrEnd) then
              begin
                Continue;
              end;

              if (LPtr^ = 10) then
              begin
                _OnParseFailed(400, 'Bare LF in chunk size line.');
                Exit;
              end;

              FChunkLineCR := True;
              Inc(LPtr);
              Continue;
            end;

            FChunkLineCR := False;
            if (LPtr^ <> 10) then
            begin
              _OnParseFailed(400, 'Bare CR in chunk size line.');
              Exit;
            end;

            Inc(LPtr);

            SetString(LLineStr, MarshaledAString(FChunkSizeStream.Memory), FChunkSizeStream.Size);
            FParseState := psChunkData;
            // 16진 chunk-size 파싱(확장은 형식만 보고 버린다). 빈/비16진/오버플로는 거부 — 잘못된 값을
            // 마지막 청크로 오인해 본문을 조기 종료/스머글링하는 것을 차단
            if not TryParseChunkSize(LLineStr, FChunkSize) then
            begin
              _OnParseFailed(400, 'Invalid chunk size.');
              Exit;
            end;

            FChunkLeftSize := FChunkSize;
            // last-chunk(0\r\n) 이면 RFC 7230 §4.1 에 따라 chunk-data/CRLF 없이 곧장
            // trailer-part 로 진입. 줄 머리(CRLF 직후)에서 시작하므로 곧장 CRLF 가 오면 끝이다.
            if (FChunkSize = 0) then
            begin
              FParseState := psTrailer;
              FChunkSizeStream.Clear;
              FEolState := 2;
              FTrailerSize := 0;
            end;
          end;

        // Chunked 인코딩: 청크 데이터
        psChunkData:
          begin
            if (FChunkLeftSize > 0) then
            begin
              LChunkSize := Min(FChunkLeftSize, LPtrEnd - LPtr);
              if (FMaxBodyDataSize > 0) and (FParsedBodySize + LChunkSize > FMaxBodyDataSize) then
              begin
                _OnBodyTooLarge;
                Exit;
              end;

              _OnBodyData(LPtr, LChunkSize);

              Inc(FParsedBodySize, LChunkSize);
              Dec(FChunkLeftSize, LChunkSize);
              Inc(LPtr, LChunkSize);
            end;

            if (FChunkLeftSize <= 0) then
            begin
              FParseState := psChunkEnd;
              FEolState := 0;
            end;
          end;

        // Chunked 인코딩: 청크 데이터 바로 뒤의 CRLF
        // 주의: 정확히 CRLF 여야 한다. LF 가 나올 때까지 아무 바이트나 삼키면 선언한 크기보다
        //   긴 청크의 초과분이 조용히 사라진다 — 앞단과 경계가 갈리는 자리다.
        psChunkEnd:
          begin
            if (FEolState = 0) and (LPtr^ = 13) then
            begin
              FEolState := 1;
            end
            else
            if (FEolState = 1) and (LPtr^ = 10) then
            begin
              FEolState := 0;
              FParseState := psChunkSize;
              FChunkSizeStream.Clear;
              FChunkLineCR := False;
            end
            else
            begin
              _OnParseFailed(400, 'Invalid chunk terminator.');
              Exit;
            end;

            Inc(LPtr);
          end;

        // RFC 7230 §4.1.2 trailer-part 소비: 빈 줄(CRLF)까지의 모든 바이트를 단순 드롭
        // (트레일러 헤더 파싱은 미지원). 줄 끝 규칙은 헤더와 같다. 누적 상한 초과 시 파서 실패.
        psTrailer:
          begin
            Inc(FTrailerSize);
            if (FTrailerSize > MAX_TRAILER_BYTES) then
            begin
              _OnParseFailed(400, 'Trailer section exceeds limit.');
              Exit;
            end;

            var LBadEol := False;
            case LPtr^ of
              13{\r}:
                if (FEolState = 0) or (FEolState = 2) then
                  Inc(FEolState)
                else
                  LBadEol := True;
              10{\n}:
                if (FEolState = 1) or (FEolState = 3) then
                  Inc(FEolState)
                else
                  LBadEol := True;
            else
              if (FEolState = 1) or (FEolState = 3) then
                LBadEol := True
              else
                FEolState := 0;
            end;

            if LBadEol then
            begin
              _OnParseFailed(400, 'Bare CR or LF in trailer.');
              Exit;
            end;

            Inc(LPtr);

            if (FEolState = 4) then
            begin
              FEolState := 0;
              FParseState := psDone;
              _OnBodyEnd();
              Break;
            end;
          end;
      end;
    end;

    // 응답 데이터 수신 완료
    if (FParseState = psDone) then
    begin
      _Reset;
      _OnParseSuccess();
    end;

    ABuf := LPtr;
    ALen := LPtrEnd - LPtr;
  except
    on e: Exception do
    begin
      // _OnParseFailed 는 Abort(EAbort) 로 여기 도달. EAbort 가 아니면 치명 예외 → 실패 처리.
      if not (e is EAbort) then
      begin
        FFailed := True;
        if Assigned(FOnParseFailed) then
          FOnParseFailed(500, e.Message);   // 서버 콜백 직접 호출(_OnParseFailed 의 재-Abort 회피)
      end;

      // 실패 시 남은 입력을 전부 소비해 호출측 'while ALen>0' 무한 재파싱을 끊는다.
      // (실패 경로는 위 ABuf/ALen 갱신을 건너뛰므로 여기서 원래 길이만큼 소비)
      ABuf := PByte(ABuf) + ALen;
      ALen := 0;
    end;
  end;
end;

procedure THttpParser._OnBodyBegin;
var
  LCodec: IHttpContentCodec;
begin
  FDecoder := nil;

  // Content-Encoding(gzip deflate br ...) 에 해당하는 코덱을 레지스트리에서 조회하여 디코더 생성
  // 등록된 코덱이 없으면(예: 미지원 br) 압축 해제 없이 그대로 전달
  if (FContentEncoding <> '') then
  begin
    LCodec := THttpContentCodecs.Find(FContentEncoding);
    if (LCodec <> nil) then
    begin
      FDecoder := LCodec.CreateDecoder;
      if (FDecoder = nil) then
      begin
        _OnParseFailed(400, 'decoder init failed');
        Exit;
      end;

      // 해제 후 본문 상한을 디코더에 전달(압축 폭탄 방어). wire(압축) 크기 캡과 별개로
      // 해제 출력이 MaxBodyDataSize 를 넘으면 디코더가 방출하지 않음.
      if (FMaxBodyDataSize > 0) then
        FDecoder.SetMaxOutput(FMaxBodyDataSize);
    end;
  end;

  if Assigned(FOnBodyBegin) then
    FOnBodyBegin();

  // 주의: 본문 시작 콜백의 거절은 <b>본문 바이트를 기다리지 않고</b> 여기서 끝낸다. 다음 본문 조각에서야
  //   보면 Expect: 100-continue 로 본문을 미루고 있는 상대에게는 그 조각이 오지 않는다.
  if (FRejectCode <> 0) then
  begin
    _OnParseFailed(FRejectCode, FRejectText);
  end;
end;

procedure THttpParser._OnBodyData(const ADataPtr: Pointer;
  const ADataSize: Integer);
begin
  // 데이터가 압축되어 있으면 코덱 디코더로 압축 해제하여 전달
  if (FDecoder <> nil) then
    FDecoder.Decode(ADataPtr, ADataSize, FDecodeCb)   // 사전 생성 콜백(청크마다 alloc 없음)
  else if Assigned(FOnBodyData) then
    FOnBodyData(ADataPtr, ADataSize);

  if (FRejectCode <> 0) then
  begin
    _OnParseFailed(FRejectCode, FRejectText);
  end;
end;

procedure THttpParser._OnBodyTooLarge;
begin
  if FIsResponse then
  begin
    _OnParseFailed(400, 'Post data too large.');
  end
  else
  begin
    _OnParseFailed(413, 'Payload too large.');
  end;
end;

procedure THttpParser._OnBodyEnd;
begin
  if (FDecoder <> nil) then
  begin
    // 주의: 본문 끝을 디코더에 알린다 — 원샷 디코더는 여기서야 푼다. 풀지 못하면 빈 본문을
    //   성공으로 넘기지 않고 파싱 실패로 올린다(조용한 200 + 0바이트를 막는다).
    var LResult := FDecoder.Finish(FDecodeCb);
    // 디코더 참조 해제 -> 정리는 디코더 소멸자에서 수행
    FDecoder := nil;
    case LResult of
      cdrTooLarge:
        begin
          // 해제한 본문이 MaxBodyDataSize 를 넘었다 — 압축 전 본문 초과와 같은 코드(요청 413)
          _OnBodyTooLarge;
        end;

      cdrCorrupt:
        begin
          _OnParseFailed(400, 'Content-Encoding decode failed.');
        end;
    end;
  end;

  if Assigned(FOnBodyEnd) then
    FOnBodyEnd();

  if (FRejectCode <> 0) then
  begin
    _OnParseFailed(FRejectCode, FRejectText);
  end;
end;

function THttpParser.FinishOnClose: Boolean;
begin
  if FFailed or (FParseState <> psBodyUntilClose) then
  begin
    Exit(False);
  end;

  try
    FParseState := psDone;
    _OnBodyEnd;
    _Reset;
    _OnParseSuccess;
    Result := True;
  except
    // _OnParseFailed(Abort) 는 이미 OnParseFailed 로 알렸다 — 실패로만 돌려준다.
    on E: EAbort do
    begin
      Result := False;
    end;
  end;
end;

procedure THttpParser.SetMaxBodyDataSize(const AValue: Int64);
begin
  FMaxBodyDataSize := AValue;

  // 본문을 받는 중이면(OnBodyBegin 안) 이미 만든 디코더의 해제 상한도 따라간다. 0 은 코덱의 안전 상한이다.
  if (FDecoder <> nil) and (FParseState <> psIdle) then
  begin
    if (AValue > 0) then
      FDecoder.SetMaxOutput(AValue)
    else
      FDecoder.SetMaxOutput(0);
  end;
end;

procedure THttpParser.Reject(const ACode: Integer; const AError: string);
begin
  if (FRejectCode = 0) then
  begin
    FRejectCode := ACode;
    FRejectText := AError;
  end;
end;

function THttpParser._OnGetHeaderValue(const AHeaderName: string;
  out AHeaderValue: string): Boolean;
begin
  if Assigned(FOnGetHeaderValue) then
    Result := FOnGetHeaderValue(AHeaderName, AHeaderValue)
  else
  begin
    AHeaderValue := '';
    Result := False;
  end;
end;

function THttpParser._OnHeaderCount(const AHeaderName: string): Integer;
begin
  // 콜백 미지정이면 0(검사 비활성). 중복 헤더 검출용.
  if Assigned(FOnHeaderCount) then
    Result := FOnHeaderCount(AHeaderName)
  else
    Result := 0;
end;

procedure THttpParser._OnHeaderData(const ADataPtr: Pointer;
  const ADataSize: Integer);
begin
  if Assigned(FOnHeaderData) then
    FOnHeaderData(ADataPtr, ADataSize);
end;

procedure THttpParser._OnParseBegin;
begin
  if Assigned(FOnParseBegin) then
    FOnParseBegin();
end;

procedure THttpParser._OnParseFailed(const ACode: Integer;
  const AError: string);
begin
  FFailed := True;   // 이후 입력은 모두 소비/무시(무한 재파싱 방지)

  if Assigned(FOnParseFailed) then
    FOnParseFailed(ACode, AError);

  Abort;
end;

function THttpParser._HasSpaceBeforeColon(const ARawHeader: string): Boolean;
begin
  Result := False;

  // 첫 줄은 요청줄이라 콜론 규칙이 적용되지 않는다("GET http://a/b HTTP/1.1" 에도 콜론이 있다).
  var LStart := ARawHeader.IndexOf(#10) + 1;
  if LStart <= 0 then
  begin
    Exit;
  end;

  while LStart < ARawHeader.Length do
  begin
    var LStop := ARawHeader.IndexOf(#10, LStart);
    if LStop < 0 then
    begin
      LStop := ARawHeader.Length;
    end;

    var LLineEnd := LStop;
    if (LLineEnd > LStart) and (ARawHeader.Chars[LLineEnd - 1] = #13) then
    begin
      Dec(LLineEnd);
    end;

    // 빈 줄이면 헤더 블록의 끝이다.
    if LLineEnd <= LStart then
    begin
      Exit;
    end;

    var LFirst := ARawHeader.Chars[LStart];

    // obs-fold(이어붙임 줄)는 헤더 이름이 아니다 — 검사 대상에서 뺀다(선언부 주석).
    if (LFirst <> ' ') and (LFirst <> #9) then
    begin
      var LColon := ARawHeader.IndexOf(':', LStart);
      if (LColon >= LStart) and (LColon < LLineEnd) and (LColon > LStart) then
      begin
        var LPrev := ARawHeader.Chars[LColon - 1];
        if (LPrev = ' ') or (LPrev = #9) then
        begin
          Exit(True);
        end;
      end;
    end;

    LStart := LStop + 1;
  end;
end;

class function THttpParser._HasObsFold(const ARawHeader: string): Boolean;
begin
  Result := False;
  var LStart := ARawHeader.IndexOf(#10) + 1;
  if (LStart <= 0) then
  begin
    Exit;
  end;

  while (LStart < ARawHeader.Length) do
  begin
    var LFirst := ARawHeader.Chars[LStart];
    // 빈 줄이면 헤더 블록의 끝이다.
    if (LFirst = #13) or (LFirst = #10) then
    begin
      Exit;
    end;

    if (LFirst = ' ') or (LFirst = #9) then
    begin
      Exit(True);
    end;

    var LStop := ARawHeader.IndexOf(#10, LStart);
    if (LStop < 0) then
    begin
      Exit;
    end;

    LStart := LStop + 1;
  end;
end;

function THttpParser.IsIdle: Boolean;
begin
  Result := (FParseState = psIdle) and not FFailed;
end;

function THttpParser._CheckRequestStructure(const AData: Pointer; const ASize: Integer; out AError: string): Integer;
const
  TCHARS: set of AnsiChar = ['A'..'Z', 'a'..'z', '0'..'9', '!', '#', '$', '%', '&', '''', '*',
    '+', '-', '.', '^', '_', '`', '|', '~'];
var
  P: PByte;
  LEnd: Integer;
  LLineEnd: Integer;
  LSp1: Integer;
  LSp2: Integer;
  LCount: Integer;
  LPos: Integer;
  LVerLen: Integer;
  LVer: PByte;
begin
  AError := '';
  Result := 0;
  P := PByte(AData);
  if (P = nil) or (ASize <= 0) then
  begin
    AError := 'Empty request.';
    Exit(400);
  end;

  // 줄은 CRLF 로만 가른다(홀로 선 LF 는 줄 안의 글자로 본다).
  LEnd := ASize;
  LLineEnd := 0;
  while (LLineEnd < LEnd) and not ((P[LLineEnd] = 13) and (LLineEnd + 1 < LEnd) and (P[LLineEnd + 1] = 10)) do
  begin
    Inc(LLineEnd);
  end;

  // 요청줄: method SP request-target SP HTTP-version (RFC 9112 §3) — SP 는 정확히 둘
  LSp1 := -1;
  LSp2 := -1;
  for var I := 0 to LLineEnd - 1 do
  begin
    if (P[I] = 32) then
    begin
      if (LSp1 < 0) then
      begin
        LSp1 := I;
      end
      else if (LSp2 < 0) then
      begin
        LSp2 := I;
      end
      else
      begin
        AError := 'Malformed request line.';
        Exit(400);
      end;
    end;
  end;

  if (LSp2 < 0) or (LSp1 = 0) or (LSp2 = LSp1 + 1) then
  begin
    AError := 'Malformed request line.';
    Exit(400);
  end;

  for var I := 0 to LSp1 - 1 do
  begin
    // tchar(RFC 9110 §5.6.2)
    if (P[I] >= $80) or not (AnsiChar(P[I]) in TCHARS) then
    begin
      AError := 'Invalid request method.';
      Exit(400);
    end;
  end;

  LVer := @P[LSp2 + 1];
  LVerLen := LLineEnd - LSp2 - 1;
  if not ((LVerLen = 8) and CompareMem(LVer, PAnsiChar('HTTP/1.'), 7) and (LVer[7] in [Ord('0'), Ord('1')])) then
  begin
    if (LVerLen = 8) and CompareMem(LVer, PAnsiChar('HTTP/'), 5)
      and (LVer[5] in [Ord('0')..Ord('9')]) and (LVer[6] = Ord('.'))
      and (LVer[7] in [Ord('0')..Ord('9')]) then
    begin
      AError := 'HTTP version not supported.';
      Exit(505);
    end;

    AError := 'Invalid HTTP version.';
    Exit(400);
  end;

  // 헤더 줄: 빈 줄은 건너뛰고, 이름 없는 줄·콜론 없는 줄은 앞단과 다르게 읽힐 수 있어 거절한다.
  LCount := 0;
  LPos := LLineEnd + 2;
  while (LPos < LEnd) do
  begin
    var LStart := LPos;
    var LColon := -1;
    while (LPos < LEnd) and not ((P[LPos] = 13) and (LPos + 1 < LEnd) and (P[LPos + 1] = 10)) do
    begin
      if (LColon < 0) and (P[LPos] = Ord(':')) then
      begin
        LColon := LPos;
      end;

      Inc(LPos);
    end;

    if (LPos > LStart) then
    begin
      Inc(LCount);
      if (FMaxHeaderCount > 0) and (LCount > FMaxHeaderCount) then
      begin
        AError := 'Too many request header fields.';
        Exit(431);
      end;

      if (LColon <= LStart) then
      begin
        AError := 'Malformed header line.';
        Exit(400);
      end;
    end;

    Inc(LPos, 2);
  end;
end;

procedure THttpParser._OnParseSuccess;
begin
  if Assigned(FOnParseSuccess) then
    FOnParseSuccess();
end;

procedure THttpParser._Reset;
begin
  FParseState := psIdle;
  FHeaderStream.Clear;
  FEolState := 0;
  FChunkLineCR := False;
  FNoBody := False;
  FInterim := False;
  FRejectCode := 0;
  FRejectText := '';
  FParsedBodySize := 0;
  FFailed := False;
end;

end.
