{******************************************************************************}
{                                                                              }
{       HTTP 액세스 로그 — Apache Combined Log Format + 일별 파일 회전          }
{                                                                              }
{******************************************************************************}
unit Net.HttpAccessLog;

(*
  HTTP access log 별도 파일 출력기.

    %h %l %u %t "%r" %>s %b "%{Referer}i" "%{User-Agent}i"

  e.g.
    127.0.0.1 - - [27/May/2026:09:30:45 +0900] "GET / HTTP/1.1" 200 1234 "-" "curl/8.0"

  특징:
    - 일별 회전(yyyymmdd-access.log)
    - 스레드 안전(쓰기 락)
    - 비동기 flush(라인마다 flush — 운영 안전 우선)
    - 응답 본문 크기 추적(BeforeSend 필터)

  사용:
    var Log := THttpAccessLog.Create('C:\logs');
    Server.Use(Log.Middleware);
    ...
    Log.Free;
*)

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.SyncObjs,
  System.DateUtils,

  System.TimerQueue,

  Net.HttpServer.Base,
  Net.HttpServer;
{$ENDREGION}

type
  /// <summary>액세스 로그 라인 콜백(파일 sink 와 무관한 추가 sink 용).</summary>
  TAccessLogProc = reference to procedure(const ALine: string);

  /// <summary>Apache Combined Log 액세스 로거.</summary>
  THttpAccessLog = class
  strict private
    FLock: TCriticalSection;
    FLogDir: string;
    FCurDay: TDateTime;     // 회전 키(yyyymmdd 자정)
    FCurPath: string;       // 현재 활성 로그 파일 경로
    FStream: TFileStream;
    FExtraSinks: TArray<TAccessLogProc>;
    FMaxFileSize: Int64;    // 0=비활성, >0=초과 시 .1/.2/... 순번 회전
    // 주의: 줄마다 디스크로 밀어 넣으면(FlushFileBuffers) 요청마다 동기 디스크 쓰기가 잠금 안에서
    //   일어나 모든 IO 스레드가 줄을 선다. 메모리에 모았다가 크기·주기로 한 번에 쓴다.
    FPending: TMemoryStream;
    FFlushTimer: PTimer;
    procedure EnsureStream(const ANow: TDateTime);
    procedure RotateBySize;
    procedure WriteLine(const ALine: string);
    procedure FlushLocked;
    procedure OnFlushTimer;
    function  FormatTimeApache(const ANow: TDateTime): string;
  public
    /// <summary>액세스 로거 생성. ALogDir 가 비면 파일 출력 비활성(콜백 sink만).</summary>
    constructor Create(const ALogDir: string = '');
    destructor  Destroy; override;

    /// <summary>추가 sink 콜백 등록(다중 가능).</summary>
    procedure Subscribe(const AProc: TAccessLogProc);

    /// <summary>미들웨어 형태로 서버에 부착.</summary>
    /// <remarks>응답을 다 보낸 뒤 실제로 나간 상태 코드로 한 줄을 남긴다.</remarks>
    function  Middleware: THttpRouterProc;

    /// <summary>모아 둔 줄을 파일에 쓴다. 1초마다·64KB 마다 저절로 불린다.</summary>
    procedure Flush;

    /// <summary>파일당 최대 크기(byte). 초과 시 yyyymmdd-access.log.1, .2 ... 로 회전.
    ///   0(기본)=비활성(일별 회전만 사용).</summary>
    property MaxFileSize: Int64 read FMaxFileSize write FMaxFileSize;
  end;

implementation

uses
  Net.HttpMiddleware;

/// <summary>로그의 따옴표 필드 값을 이스케이프한다(Apache 와 같은 \" \\ \xHH).</summary>
function EscapeLogField(const AValue: string): string;
begin
  var LSb := TStringBuilder.Create;
  try
    for var C in AValue do
    begin
      if (C = '"') or (C = '\') then
        LSb.Append('\').Append(C)
      else
      if (C < #32) or (C = #127) then
        LSb.Append('\x').Append(IntToHex(Ord(C), 2))
      else
        LSb.Append(C);
    end;
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

{ THttpAccessLog }

constructor THttpAccessLog.Create(const ALogDir: string);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FPending := TMemoryStream.Create;
  FLogDir := ALogDir;
  if (FLogDir <> '') then
    ForceDirectories(FLogDir);
  FFlushTimer := TTimerQueue.New(1000, OnFlushTimer);
end;

destructor THttpAccessLog.Destroy;
begin
  if (FFlushTimer <> nil) then
  begin
    TTimerQueue.Remove(FFlushTimer);
    FFlushTimer := nil;
  end;

  FLock.Enter;
  try
    FlushLocked;
    FreeAndNil(FPending);
    FreeAndNil(FStream);
  finally
    FLock.Leave;
  end;
  FreeAndNil(FLock);
  inherited;
end;

procedure THttpAccessLog.Subscribe(const AProc: TAccessLogProc);
begin
  FLock.Enter;
  try
    SetLength(FExtraSinks, Length(FExtraSinks) + 1);
    FExtraSinks[High(FExtraSinks)] := AProc;
  finally
    FLock.Leave;
  end;
end;

procedure THttpAccessLog.EnsureStream(const ANow: TDateTime);
var
  LDay: TDateTime;
begin
  if (FLogDir = '') then Exit;
  LDay := Trunc(ANow);
  if (FStream <> nil) and SameDate(LDay, FCurDay) then Exit;

  FreeAndNil(FStream);
  FCurDay := LDay;
  FCurPath := TPath.Combine(FLogDir, FormatDateTime('yyyymmdd', LDay) + '-access.log');
  if TFile.Exists(FCurPath) then
    FStream := TFileStream.Create(FCurPath, fmOpenWrite or fmShareDenyNone)
  else
    FStream := TFileStream.Create(FCurPath, fmCreate or fmShareDenyNone);
  FStream.Seek(0, soEnd);
end;

procedure THttpAccessLog.RotateBySize;
var
  LSeq: Integer;
  LDest: string;
begin
  if (FStream = nil) or (FCurPath = '') then Exit;
  // 다음 순번 찾기: <path>.1 부터 빈 자리까지
  LSeq := 1;
  while TFile.Exists(FCurPath + '.' + IntToStr(LSeq)) do Inc(LSeq);
  LDest := FCurPath + '.' + IntToStr(LSeq);

  FreeAndNil(FStream);
  try
    TFile.Move(FCurPath, LDest);
  except
    // 회전 실패는 무시(동시 액세스 등) — 다음 시도에서.
  end;
  { 주의: 옮기지 못했으면(다른 프로그램이 파일을 열고 있다) <b>이어 쓴다</b> — fmCreate 는 그 파일을 비운다. }
  if TFile.Exists(FCurPath) then
  begin
    FStream := TFileStream.Create(FCurPath, fmOpenWrite or fmShareDenyNone);
    FStream.Seek(0, soEnd);
  end
  else
  begin
    FStream := TFileStream.Create(FCurPath, fmCreate or fmShareDenyNone);
  end;
end;

procedure THttpAccessLog.FlushLocked;
begin
  if (FPending = nil) or (FPending.Size = 0) then Exit;

  EnsureStream(Now);
  if (FStream <> nil) then
  begin
    FStream.WriteBuffer(FPending.Memory^, FPending.Size);
    // 크기 초과 회전(쓴 직후 검사).
    if (FMaxFileSize > 0) and (FStream.Size >= FMaxFileSize) then
      RotateBySize;
  end;

  FPending.Clear;
end;

procedure THttpAccessLog.Flush;
begin
  FLock.Enter;
  try
    FlushLocked;
  finally
    FLock.Leave;
  end;
end;

procedure THttpAccessLog.OnFlushTimer;
begin
  try
    Flush;
  except
    // 디스크 오류는 다음 주기에 다시 시도한다
  end;
end;

procedure THttpAccessLog.WriteLine(const ALine: string);
const
  FLUSH_THRESHOLD = 64 * 1024;
var
  LBytes: TBytes;
  LNow: TDateTime;
  LSinks: TArray<TAccessLogProc>;
begin
  LNow := Now;
  FLock.Enter;
  try
    if (FLogDir <> '') then
    begin
      // 주의: 날이 바뀌면 모아 둔 줄은 어제 파일로 먼저 쓴다.
      if (FStream <> nil) and not SameDate(Trunc(LNow), FCurDay) then
        FlushLocked;

      LBytes := TEncoding.UTF8.GetBytes(ALine + #10);
      FPending.WriteBuffer(LBytes[0], Length(LBytes));
      if (FPending.Size >= FLUSH_THRESHOLD) then
        FlushLocked;
    end;
    LSinks := FExtraSinks;
  finally
    FLock.Leave;
  end;

  for var LSink in LSinks do
    if Assigned(LSink) then
    try LSink(ALine); except end;
end;

function THttpAccessLog.FormatTimeApache(const ANow: TDateTime): string;
const
  CMonths: array[1..12] of string = ('Jan','Feb','Mar','Apr','May','Jun',
    'Jul','Aug','Sep','Oct','Nov','Dec');
var
  Y, M, D, H, N, S, Ms: Word;
  TzMin, AbsMin: Integer;
  TzSign: Char;
begin
  DecodeDate(ANow, Y, M, D);
  DecodeTime(ANow, H, N, S, Ms);
  // UTC offset
  TzMin := Round((ANow - TTimeZone.Local.ToUniversalTime(ANow)) * 1440);
  if (TzMin < 0) then begin TzSign := '-'; AbsMin := -TzMin; end
  else begin TzSign := '+'; AbsMin := TzMin; end;
  Result := Format('[%.2d/%s/%.4d:%.2d:%.2d:%.2d %s%.2d%.2d]',
    [D, CMonths[M], Y, H, N, S, TzSign, AbsMin div 60, AbsMin mod 60]);
end;

function THttpAccessLog.Middleware: THttpRouterProc;
begin
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LSelf: THttpAccessLog;
    begin
      LSelf := Self;
      AHandled := False;

      if not ((AResponse as TObject) is THttpResponse) then Exit;

      // 주의: 요청 값은 지금 떠 둔다 — 응답이 끝날 때쯤에는 연결이 다음 요청으로 넘어갔을 수 있다.
      var LIp := THttpMiddleware.ClientAddr(ARequest);
      if (LIp = '') then LIp := '-';
      var LReq := Format('%s %s %s',
        [ARequest.Method, ARequest.RawPathAndParams, ARequest.Version]);
      var LRef := ARequest.Header['Referer'];
      if (LRef = '') then LRef := '-';
      var LUa := ARequest.Header['User-Agent'];
      if (LUa = '') then LUa := '-';

      // 주의: before-send 가 아니라 보낸 뒤에 적는다 — before-send 는 뒤 필터가 304 로 바꾸기 전에
      //   불릴 수 있어 실제와 다른 상태를 남긴다.
      THttpResponse(AResponse as TObject).AddAfterSend(
        procedure(AResp: IHttpResponse; ASuccess: Boolean)
        begin
          var LSize := THttpResponse(AResp as TObject).SentBodySize;
          var LBytes: string := '-';
          if (LSize > 0) then
            LBytes := IntToStr(LSize);

          // 주의: 따옴표 안 값의 '"'·'\'·제어 문자를 이스케이프한다 — 안 하면 User-Agent 하나로 가짜 필드·줄을 꾸민다.
          LSelf.WriteLine(Format('%s - - %s "%s" %d %s "%s" "%s"',
            [LIp, LSelf.FormatTimeApache(Now), EscapeLogField(LReq),
             AResp.StatusCode, LBytes, EscapeLogField(LRef), EscapeLogField(LUa)]));
        end);
    end;
end;

end.
