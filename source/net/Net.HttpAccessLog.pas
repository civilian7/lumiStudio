{******************************************************************************}
{                                                                              }
{       HTTP access log: Apache Combined Log Format + daily file rotation          }
{                                                                              }
{******************************************************************************}
unit Net.HttpAccessLog;

(*
  Writer of the HTTP access log to a separate file.

    %h %l %u %t "%r" %>s %b "%{Referer}i" "%{User-Agent}i"

  e.g.
    127.0.0.1 - - [27/May/2026:09:30:45 +0900] "GET / HTTP/1.1" 200 1234 "-" "curl/8.0"

  Features:
    - Daily rotation (yyyymmdd-access.log)
    - Thread safe (write lock)
    - Asynchronous flush (flush per line, operational safety first)
    - Body size actually sent (THttpContext.OnDone)

  Usage:
    var Log := THttpAccessLog.Create('C:\logs');
    Server.Router.Use(Log.Middleware);   // first: requests answered by later middleware are logged too
    ...
    Server.Free;
    Log.Free;                            // outlives the server
*)

interface

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.SyncObjs,
  System.DateUtils,

  System.TimerQueue,

  Net.Http.Exchange;
{$ENDREGION}

type
  /// <summary>Access log line callback (for an additional sink independent of the file sink).</summary>
  TAccessLogProc = reference to procedure(const ALine: string);

  /// <summary>Apache Combined Log access logger.</summary>
  THttpAccessLog = class
  strict private
    FLock: TCriticalSection;
    FLogDir: string;
    FCurDay: TDateTime;     // Rotation key (yyyymmdd midnight)
    FCurPath: string;       // Path of the currently active log file
    FStream: TFileStream;
    FExtraSinks: TArray<TAccessLogProc>;
    FMaxFileSize: Int64;    // 0=disabled, >0=rotate with sequence numbers .1/.2/... when exceeded
    // Warning: pushing each line to disk (FlushFileBuffers) makes every request do a synchronous disk write inside
    //   the lock, and all IO threads queue up. Collect in memory and write at once by size or interval.
    FPending: TMemoryStream;
    FFlushTimer: PTimer;
    procedure EnsureStream(const ANow: TDateTime);
    procedure RotateBySize;
    procedure WriteLine(const ALine: string);
    procedure FlushLocked;
    procedure OnFlushTimer;
    function  FormatTimeApache(const ANow: TDateTime): string;
  public
    /// <summary>Creates the access logger. File output is disabled if ALogDir is empty (callback sinks only).</summary>
    constructor Create(const ALogDir: string = '');
    destructor  Destroy; override;

    /// <summary>Registers an additional sink callback (several allowed).</summary>
    procedure Subscribe(const AProc: TAccessLogProc);

    /// <summary>Attaches to the server as middleware.</summary>
    /// <remarks>Writes one line with the status code actually sent, after the response has been sent completely.</remarks>
    function  Middleware: THttpHandler;

    /// <summary>Writes the collected lines to the file. Called automatically every second and every 64KB.</summary>
    procedure Flush;

    /// <summary>Maximum size per file (bytes). When exceeded, rotates to yyyymmdd-access.log.1, .2 ...
    ///   0 (default)=disabled (daily rotation only).</summary>
    property MaxFileSize: Int64 read FMaxFileSize write FMaxFileSize;
  end;

implementation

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

function THttpAccessLog.Middleware: THttpHandler;
begin
  Result :=
    procedure(AContext: THttpContext)
    begin
      // 주의: 다 나간 뒤에 적는다 — 그때의 상태와 크기가 실제로 나간 것이다(뒤의 필터가 304 로 바꿀 수 있다).
      AContext.OnDone(
        procedure(AAnswered: THttpContext; const AEnd: THttpEnd)
        begin
          var LRequest := AAnswered.Request;
          var LBytes := if AEnd.BodyBytes > 0 then IntToStr(AEnd.BodyBytes) else '-';
          var LRef := LRequest.Header('Referer');
          var LUa := LRequest.Header('User-Agent');

          // 주의: 따옴표 안 값의 '"'·'\'·제어 문자를 이스케이프한다 — 안 하면 User-Agent 하나로 가짜 필드·줄을 꾸민다.
          WriteLine(Format('%s - - %s "%s" %d %s "%s" "%s"',
            [LRequest.Peer.HostText, FormatTimeApache(Now),
             EscapeLogField(LRequest.Method + ' ' + LRequest.Target + ' ' + LRequest.Version), AEnd.Status, LBytes,
             EscapeLogField(if LRef = '' then '-' else LRef), EscapeLogField(if LUa = '' then '-' else LUa)]));
        end);
    end;
end;

end.
