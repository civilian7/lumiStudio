unit System.Log;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.SyncObjs;
{$ENDREGION}

type
  /// <summary>로그의 심각도를 추적부터 치명적 오류까지 낮은 순서로 정의합니다.</summary>
  TLogLevel = (
    llTrace,
    llDebug,
    llInfo,
    llWarning,
    llError,
    llFatal
  );
  /// <summary>여러 로그 레벨을 하나의 집합으로 묶습니다.</summary>
  TLogLevels = set of TLogLevel;

  /// <summary>로그 레벨을 출력용 문자열로 변환하는 기능을 제공합니다.</summary>
  TLogLevelHelper = record helper for TLogLevel
  public
    /// <summary>로그 레벨의 대문자 표기를 반환합니다. llWarning은 WARN으로 표기합니다.</summary>
    function ToString: string;
  end;

  /// <summary>로그 한 건의 시각, 레벨, 분류 태그, 메시지를 담습니다.</summary>
  TLogEntry = record
    Timestamp: TDateTime;
    Level: TLogLevel;
    Tag: string;
    Text: string;
    /// <summary>
    ///   메시지 외 상세 정보(주로 JSON). 비어 있으면 없음. 파일에는 메시지 뒤에 <c> | </c> 로 한 줄에 붙이고,
    ///   로그 뷰어는 상세 창에 들여쓰기해 표시한다.
    /// </summary>
    Detail: string;
    /// <summary>
    ///   상세의 형식 — <c>json</c>·<c>xml</c>·<c>html</c>·<c>sql</c>·<c>yaml</c>·<c>text</c>·<c>binary</c>(base64). 비면 받는 쪽이
    ///   내용으로 판단한다. 로그 뷰어는 이 값으로 상세 창의 뷰어(문법 강조·헥스)를 고른다.
    /// </summary>
    DetailType: string;
    /// <summary>
    ///   어디서 온 로그인지(프로그램, 파일 이름). 로그를 남길 때는 비어 있고, 여러 곳의 로그를 모으는 쪽(로그 뷰어
    ///   앱)이 채웁니다. 로그 뷰어의 출처 열이 보여 줍니다. 파일에는 쓰지 않습니다.
    /// </summary>
    Source: string;
  end;

  TLogEntryEvent = procedure(const AEntry: TLogEntry) of object;

  /// <summary>로그 줄을 받아 어딘가(파일·IPC·UDP 등)로 내보내는 출력 핸들러.</summary>
  /// <remarks>
  ///   <para>주의: <b>세 메서드 모두 여러 스레드에서 동시에 불린다.</b> <c>TLog</c> 은 잠금을 쥐지 않은 채
  ///   로그를 남긴 스레드에서 바로 부른다 — 직렬화가 필요하면 핸들러가 제 잠금을 가진다. 그래야 느린 출력
  ///   하나가 다른 출력과 로그를 남기는 스레드 전체를 붙잡지 않는다.</para>
  ///   <para>주의: <b><c>Write</c> 안에서 <c>TLog</c> 로 기록하지 않는다</b> — 같은 핸들러로 다시 들어온다.</para>
  /// </remarks>
  ILogHandler = interface
    ['{553A82F5-1F9D-4898-BFE8-6EACA82CD34A}']
    /// <summary>쥐고 있는 자원(파일 핸들·소켓)을 닫습니다. 닫은 뒤 <c>Write</c> 가 오면 다시 열어도 됩니다.</summary>
    procedure Close;
    /// <summary>아직 내보내지 않은 것을 끝까지 내보냅니다.</summary>
    procedure Flush;
    /// <summary>로그 한 건을 내보냅니다.</summary>
    /// <param name="AEntry">로그 항목.</param>
    procedure Write(const AEntry: TLogEntry);
  end;

  /// <summary>로그를 <c>yyyymmdd.log</c> 파일에 한 줄씩 붙여 쓰는 핸들러.</summary>
  /// <remarks>
  ///   <para>주의: <b>줄마다 곧바로 OS 에 넘긴다.</b> 모아 쓰면 프로세스가 죽을 때 마지막 줄들이 사라지는데,
  ///   그 줄들이 가장 필요한 줄이다. 디스크까지 강제로 내리는 것은 <c>Flush</c> 를 부를 때뿐이다.</para>
  ///   <para>줄을 만들고 UTF-8 로 바꾸는 일은 잠금 밖에서 하고, 잠금 안에서는 쓰기 한 번만 한다.</para>
  ///   <para>파일은 붙여 쓰기 전용으로 연다 — 여러 프로세스가 같은 파일에 써도 줄이 서로를 덮지 않는다.</para>
  /// </remarks>
  TLogFileHandler = class(TInterfacedObject, ILogHandler)
  private
    FCurrentDate: TDate;
    FFailedDate: TDate;     { 이 날짜의 파일은 열지 못했다 — 줄마다 다시 열어 보지 않는다 }
    FHandle: THandle;
    FHasDir: Boolean;       { FLogDir <> '' 의 사본. 잠금 없이 읽어 폴더가 없을 때 줄을 만들지 않는다 }
    FLock: TCriticalSection;
    FLogDir: string;
    FPurgeRunning: Integer; { 보관파일 정리 스레드 중복 방지 (interlocked 0/1) }
    FRetentionDays: Integer;

    class function BuildLine(const AEntry: TLogEntry): string; static;
    class function PurgeDir(const ADir: string; ADays: Integer): Integer; static;

    procedure CloseLocked;
    function  GetCurrentFileName: string;
    function  GetLogDir: string;
    procedure OpenLocked(ADate: TDate);
    procedure SetLogDir(const AValue: string);
    procedure StartPurgeLocked;
  public
    /// <summary>파일 핸들러를 만듭니다.</summary>
    /// <param name="ALogDir">로그 폴더. 비어 있으면 쓰지 않습니다.</param>
    /// <param name="ARetentionDays">보관 일수. 0이면 지우지 않습니다.</param>
    constructor Create(const ALogDir: string = ''; ARetentionDays: Integer = 0);
    destructor Destroy; override;

    /// <summary>파일을 닫습니다. 다음 줄이 오면 다시 엽니다.</summary>
    procedure Close;
    /// <summary>OS 가 쥐고 있는 내용을 디스크까지 내립니다.</summary>
    procedure Flush;
    /// <summary>RetentionDays보다 오래된 로그 파일을 삭제합니다.</summary>
    /// <returns>삭제된 파일 수</returns>
    function PurgeOldLogs: Integer;
    /// <summary>로그 한 건을 파일에 한 줄로 씁니다.</summary>
    /// <param name="AEntry">로그 항목.</param>
    procedure Write(const AEntry: TLogEntry);

    /// <summary>현재 로그 파일의 전체 경로. 아직 연 적이 없으면 빈 문자열.</summary>
    property CurrentFileName: string read GetCurrentFileName;
    /// <summary>로그 폴더. 바꾸면 열려 있던 파일을 닫습니다.</summary>
    property LogDir: string read GetLogDir write SetLogDir;
    /// <summary>보관 일수. 날짜가 바뀌어 새 파일을 열 때 이보다 오래된 파일을 지웁니다. 0이면 지우지 않습니다.</summary>
    property RetentionDays: Integer read FRetentionDays write FRetentionDays;
  end;

  /// <summary>
  ///   중앙 집중식 로그 매니저 (싱글톤).
  ///   어느 스레드에서든 안전하게 호출 가능합니다.
  ///   로그를 발생시키는 곳에서는 이 유닛만 참조하면 됩니다.
  /// </summary>
  /// <remarks>
  ///   <para>매니저는 스스로 아무 데도 쓰지 않는다 — 레벨로 거르고, 붙어 있는 핸들러(<c>AddHandler</c>)와
  ///   구독자(<c>Subscribe</c>)에게 넘기는 것이 전부다. 파일 저장도 내장 핸들러(<c>TLogFileHandler</c>) 하나이고,
  ///   <c>LogDir</c>·<c>FileEnabled</c>·<c>RetentionDays</c> 는 그 핸들러로 가는 통로다.</para>
  /// </remarks>
  TLog = class
  strict private
    class var FInstance: TLog;

    class constructor Create;
    class destructor Destroy;
  private type
    { 진행 중 디스패치 1건의 식별 정보 — Seq 는 배리어 비교용 단조 순번, ThreadId 는 대기 시
      '자기 스레드' 항목을 제외해 재진입(콜백 내 Unsubscribe) 자기-대기 데드락을 막기 위한 식별자. }
    TLogDispatch = record
      Seq: Int64;
      ThreadId: TThreadID;
    end;
    { 뗀 핸들러 — Barrier 이하 순번의 디스패치가 모두 끝날 때까지 참조를 쥐고 있는다. }
    TLogRetired = record
      Barrier: Int64;
      Handler: ILogHandler;
    end;
  private
    FActiveDispatch: TList<TLogDispatch>;   { 진행 중 디스패치 목록(FLock 보호) — Unsubscribe/Destroy 배리어용 }
    FDispatchSeq: Int64;     { 디스패치마다 부여하는 단조 증가 순번(FLock 보호) }
    FFileEnabled: Boolean;
    FFileHandler: TLogFileHandler;
    FFileHandlerRef: ILogHandler;         { FFileHandler 를 살려 두는 참조 }
    FHandlers: TArray<ILogHandler>;
    FRetired: TArray<TLogRetired>;          { 뗐지만 아직 불리는 중일 수 있는 핸들러(FLock 보호) }
    FSubscribers: TArray<TLogEntryEvent>;
    FHasTargets: Boolean;    { 핸들러나 구독자가 하나라도 있는가. 잠금 없이 읽어 빈 호출을 일찍 끝낸다 }
    FLevel: TLogLevel;
    FLock: TCriticalSection;

    procedure CloseHandlers;
    procedure Deliver(const AEntry: TLogEntry; AToHandlers: Boolean);
    function  GetCurrentFileName: string;
    function  GetLogDir: string;
    function  GetRetentionDays: Integer;
    function  HasDispatchAtOrBelow(ABarrier: Int64): Boolean;
    procedure RemoveActiveDispatch(ASeq: Int64);
    procedure ReleaseRetiredLocked(var AFreed: TArray<ILogHandler>);
    procedure SetFileEnabled(AValue: Boolean);
    procedure SetLogDir(const AValue: string);
    procedure SetRetentionDays(AValue: Integer);
    procedure WaitDispatchBelow(ABarrier: Int64);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>출력 핸들러를 붙입니다. 이미 붙어 있으면 아무 일도 하지 않습니다.</summary>
    /// <param name="AHandler">붙일 핸들러. 매니저가 참조를 쥐고 있는 동안 살아 있습니다.</param>
    procedure AddHandler(const AHandler: ILogHandler);

    /// <summary>
    ///   구독자에게 클리어 알림을 보냅니다.
    /// </summary>
    procedure Clear;

    // 레벨별 단축 메서드
    /// <summary>메시지와 선택 태그를 llDebug 레벨로 기록합니다.</summary>
    procedure Debug(const AText: string; const ATag: string = '');
    /// <summary>메시지와 선택 태그를 llError 레벨로 기록합니다.</summary>
    procedure Error(const AText: string; const ATag: string = '');
    /// <summary>메시지와 선택 태그를 llFatal 레벨로 기록합니다.</summary>
    procedure Fatal(const AText: string; const ATag: string = '');

    /// <summary>붙어 있는 모든 핸들러의 <c>Flush</c> 를 부릅니다 — 파일 핸들러는 디스크까지 내립니다.</summary>
    procedure Flush;

    /// <summary>메시지와 선택 태그를 llInfo 레벨로 기록합니다.</summary>
    procedure Info(const AText: string; const ATag: string = '');

    /// <summary>
    ///   로그를 기록합니다. 어느 스레드에서든 안전합니다.
    /// </summary>
    /// <param name="AText">
    ///   로그 메시지
    /// </param>
    /// <param name="ALevel">
    ///   로그 레벨
    /// </param>
    /// <param name="ATag">
    ///   분류 태그 (선택)
    /// </param>
    procedure Log(const AText: string; ALevel: TLogLevel = llInfo; const ATag: string = ''); overload;
    /// <summary>메시지와 상세 정보(주로 JSON)를 함께 남긴다.</summary>
    /// <param name="AText">한 줄 메시지.</param>
    /// <param name="ADetail">상세 정보 — JSON 이면 로그 뷰어가 들여쓰기해 보인다. 여러 줄이어도 된다.</param>
    /// <param name="ADetailType">상세 형식(<see cref="TLogEntry.DetailType"/>). 비면 받는 쪽이 판단한다.</param>
    /// <param name="ALevel">레벨.</param>
    /// <param name="ATag">분류 태그.</param>
    /// <remarks>주의: 상세는 받는 쪽이 있을 때만 만들어 넘긴다 — 큰 JSON 을 만들기 전에 <c>Enabled(레벨)</c> 로 먼저 본다.</remarks>
    procedure LogDetail(const AText, ADetail: string; ALevel: TLogLevel = llInfo; const ATag: string = '';
      const ADetailType: string = '');
    /// <summary>메시지와 바이너리 상세를 함께 남긴다 — base64 로 실어(<c>DetailType = 'binary'</c>) 로그 뷰어가 헥스로 보인다.</summary>
    /// <param name="AText">한 줄 메시지.</param>
    /// <param name="ABytes">상세 바이트.</param>
    /// <param name="ALevel">레벨.</param>
    /// <param name="ATag">분류 태그.</param>
    procedure LogBytes(const AText: string; const ABytes: TBytes; ALevel: TLogLevel = llInfo; const ATag: string = '');
    /// <summary>그 레벨의 로그를 받는 쪽이 있는가 — 큰 상세(JSON)를 만들기 전에 본다.</summary>
    function  Enabled(ALevel: TLogLevel): Boolean;

    /// <summary>
    ///   서식 문자열로 로그를 기록합니다.
    /// </summary>
    procedure Log(const AFmt: string; const AArgs: array of const; ALevel: TLogLevel = llInfo; const ATag: string = ''); overload;

    /// <summary>
    ///   RetentionDays보다 오래된 로그 파일을 삭제합니다.
    /// </summary>
    /// <returns>
    ///   삭제된 파일 수
    /// </returns>
    function PurgeOldLogs: Integer;

    /// <summary>출력 핸들러를 뗍니다. 돌아온 뒤에는 그 핸들러가 더 불리지 않습니다.</summary>
    /// <remarks>핸들러를 닫지는 않습니다 — 닫을지는 뗀 쪽이 정합니다.</remarks>
    /// <param name="AHandler">뗄 핸들러.</param>
    procedure RemoveHandler(const AHandler: ILogHandler);

    /// <summary>
    ///   로그 이벤트를 구독합니다.
    /// </summary>
    /// <param name="AHandler">
    ///   로그 항목 수신 핸들러
    /// </param>
    procedure Subscribe(AHandler: TLogEntryEvent);

    /// <summary>메시지와 선택 태그를 llTrace 레벨로 기록합니다.</summary>
    procedure Trace(const AText: string; const ATag: string = '');

    /// <summary>
    ///   로그 이벤트 구독을 해제합니다.
    /// </summary>
    /// <param name="AHandler">
    ///   해제할 핸들러
    /// </param>
    procedure Unsubscribe(AHandler: TLogEntryEvent);

    /// <summary>메시지와 선택 태그를 llWarning 레벨로 기록합니다.</summary>
    procedure Warn(const AText: string; const ATag: string = '');

    /// <summary>클래스 생성자가 만든 공유 로그 매니저를 반환합니다.</summary>
    class property Instance: TLog read FInstance;

    /// <summary>
    ///   현재 로그 파일의 전체 경로를 반환합니다.
    /// </summary>
    property CurrentFileName: string read GetCurrentFileName;

    /// <summary>
    ///   파일 저장 활성화 여부 — 내장 파일 핸들러를 붙이거나 뗍니다.
    /// </summary>
    property FileEnabled: Boolean read FFileEnabled write SetFileEnabled;

    /// <summary>
    ///   이 레벨 이상만 기록합니다. 기본값: llTrace (전부 기록)
    /// </summary>
    property Level: TLogLevel read FLevel write FLevel;

    /// <summary>
    ///   로그 파일이 저장되는 디렉토리 경로.
    ///   설정 시 파일 저장이 자동 활성화됩니다.
    ///   파일명은 yyyymmdd.log 형태로 일 단위 자동 생성됩니다.
    /// </summary>
    property LogDir: string read GetLogDir write SetLogDir;

    /// <summary>
    ///   로그 보관 일수. 이 기간보다 오래된 로그 파일은 PurgeOldLogs 호출 시 삭제됩니다.
    ///   0이면 자동 삭제하지 않습니다. 기본값: 0.
    /// </summary>
    property RetentionDays: Integer read GetRetentionDays write SetRetentionDays;
  end;

const
  AllLogLevels: TLogLevels = [llTrace, llDebug, llInfo, llWarning, llError, llFatal];

/// <summary>
///   최소 출력 레벨. 이 레벨 이상만 OutputDebugString으로 출력됩니다.
/// </summary>
var
  ODSLevel: TLogLevel = llDebug;

/// <summary>
///   로그 레벨 지정 OutputDebugString. ODSLevel 미만이면 무시됩니다.
/// </summary>
procedure ODS(ALevel: TLogLevel; const AFmt: string; const AArgs: array of const); overload;

resourcestring
  SLogSubscriberException = '[Log] 구독자 %d 이(가) 예외를 냈습니다: %s: %s';
  SLogHandlerException = '[Log] 핸들러 %d 이(가) 예외를 냈습니다: %s: %s';

implementation

{$REGION 'uses'}
uses
  System.Internal.OsApi,
  System.DateUtils,
  System.IOUtils,
  System.NetEncoding,
  System.Types,
  System.Utils,
  System.Lang;
{$ENDREGION}

const
  { what OsOpenAppend returns for a file it could not open }
  INVALID_HANDLE = THandle(-1);

{$REGION 'Standalone'}
procedure ODS(ALevel: TLogLevel; const AFmt: string; const AArgs: array of const);
begin
  {$IFDEF DEBUG}
  if ALevel >= ODSLevel then
    OsDebugOutput(ALevel.ToString + Format(AFmt, AArgs));
  {$ENDIF}
end;

/// AValue 를 ACount 자리 십진수로 P 에 쓰고(앞을 0 으로 채운다) 그 다음 자리를 돌려준다.
function PutDigits(P: PChar; AValue: Cardinal; ACount: Integer): PChar;
begin
  for var I := ACount - 1 downto 0 do
  begin
    P[I] := Char(Ord('0') + AValue mod 10);
    AValue := AValue div 10;
  end;
  Result := P + ACount;
end;

{$ENDREGION}

{$REGION 'TLogLevelHelper'}
function TLogLevelHelper.ToString: string;
begin
  case Self of
    llTrace:
      Result := 'TRACE';
    llDebug:
      Result := 'DEBUG';
    llInfo:
      Result := 'INFO';
    llWarning:
      Result := 'WARN';
    llError:
      Result := 'ERROR';
    llFatal:
      Result := 'FATAL';
  end;
end;
{$ENDREGION}

{$REGION 'TLogFileHandler'}
constructor TLogFileHandler.Create(const ALogDir: string; ARetentionDays: Integer);
begin
  inherited Create;

  FLock := TCriticalSection.Create;
  FHandle := INVALID_HANDLE;
  FLogDir := ALogDir;
  FHasDir := ALogDir <> '';
  FRetentionDays := ARetentionDays;
end;

destructor TLogFileHandler.Destroy;
begin
  CloseLocked;
  FLock.Free;

  inherited;
end;

class function TLogFileHandler.BuildLine(const AEntry: TLogEntry): string;
const
  // 다섯 칸에 왼쪽 맞춤 — 줄의 꼴은 「[yyyy-mm-dd hh:nn:ss.zzz] LEVEL [태그] 내용」이다.
  LEVEL_TEXT: array[TLogLevel] of string = ('TRACE', 'DEBUG', 'INFO ', 'WARN ', 'ERROR', 'FATAL');
  PREFIX_LEN = 35;   // '[' + 23 + '] ' + 5 + ' [' … '] '
var
  LYear, LMonth, LDay, LHour, LMin, LSec, LMSec: Word;
begin
  var LTagLen := Length(AEntry.Tag);
  var LTextLen := Length(AEntry.Text);
  // 상세는 메시지 뒤에 「 | 」 로 붙인다 — 파일은 한 건 한 줄이라 줄바꿈은 공백으로 편다.
  var LDetail := '';
  if AEntry.Detail <> '' then
  begin
    LDetail := ' | ';
    if AEntry.DetailType <> '' then
    begin
      LDetail := LDetail + '[' + AEntry.DetailType + '] ';
    end;

    LDetail := LDetail + AEntry.Detail.Replace(#13#10, ' ').Replace(#10, ' ').Replace(#13, ' ');
  end;

  var LDetailLen := Length(LDetail);
  SetLength(Result, PREFIX_LEN + LTagLen + LTextLen + LDetailLen + 2);

  DecodeDate(AEntry.Timestamp, LYear, LMonth, LDay);
  DecodeTime(AEntry.Timestamp, LHour, LMin, LSec, LMSec);

  var P := PChar(Pointer(Result));
  P^ := '[';
  P := PutDigits(P + 1, LYear, 4);
  P^ := '-';
  P := PutDigits(P + 1, LMonth, 2);
  P^ := '-';
  P := PutDigits(P + 1, LDay, 2);
  P^ := ' ';
  P := PutDigits(P + 1, LHour, 2);
  P^ := ':';
  P := PutDigits(P + 1, LMin, 2);
  P^ := ':';
  P := PutDigits(P + 1, LSec, 2);
  P^ := '.';
  P := PutDigits(P + 1, LMSec, 3);
  P[0] := ']';
  P[1] := ' ';
  Inc(P, 2);

  Move(Pointer(LEVEL_TEXT[AEntry.Level])^, P^, 5 * SizeOf(Char));
  Inc(P, 5);
  P[0] := ' ';
  P[1] := '[';
  Inc(P, 2);

  if LTagLen > 0 then
  begin
    Move(Pointer(AEntry.Tag)^, P^, LTagLen * SizeOf(Char));
    Inc(P, LTagLen);
  end;
  P[0] := ']';
  P[1] := ' ';
  Inc(P, 2);

  if LTextLen > 0 then
  begin
    Move(Pointer(AEntry.Text)^, P^, LTextLen * SizeOf(Char));
    Inc(P, LTextLen);
  end;

  if LDetailLen > 0 then
  begin
    Move(Pointer(LDetail)^, P^, LDetailLen * SizeOf(Char));
    Inc(P, LDetailLen);
  end;

  P[0] := #13;
  P[1] := #10;
end;

procedure TLogFileHandler.Close;
begin
  FLock.Enter;
  try
    CloseLocked;
    // 다음 줄이 오면 다시 열도록 날짜를 비운다.
    FCurrentDate := 0;
  finally
    FLock.Leave;
  end;
end;

procedure TLogFileHandler.CloseLocked;
begin
  if FHandle <> INVALID_HANDLE then
  begin
    FileClose(FHandle);
    FHandle := INVALID_HANDLE;
  end;
end;

procedure TLogFileHandler.Flush;
begin
  FLock.Enter;
  try
    if FHandle <> INVALID_HANDLE then
      OsFlushHandle(FHandle);
  finally
    FLock.Leave;
  end;
end;

function TLogFileHandler.GetCurrentFileName: string;
begin
  FLock.Enter;
  try
    if (FLogDir <> '') and (FCurrentDate > 0) then
      Result := TPath.Combine(FLogDir, FormatDateTime('yyyymmdd', FCurrentDate) + '.log')
    else
      Result := '';
  finally
    FLock.Leave;
  end;
end;

function TLogFileHandler.GetLogDir: string;
begin
  FLock.Enter;
  try
    Result := FLogDir;
  finally
    FLock.Leave;
  end;
end;

procedure TLogFileHandler.OpenLocked(ADate: TDate);
const
  UTF8_BOM: array[0..2] of Byte = ($EF, $BB, $BF);
begin
  CloseLocked;
  FCurrentDate := ADate;

  var LFileName := TPath.Combine(FLogDir, FormatDateTime('yyyymmdd', ADate) + '.log');
  var LEmpty := False;
  try
    if not TDirectory.Exists(FLogDir) then
      TDirectory.CreateDirectory(FLogDir);

    // 주의: 「붙여 쓰기」로 연다(OsOpenAppend). 그러면 OS 가 쓰기마다 파일 끝을 찾아 붙이므로,
    //   같은 파일에 쓰는 다른 프로세스와 줄이 겹치지 않는다(위치를 제 손에 든 핸들은 서로를 덮어쓴다).
    //   읽기·쓰기 공유를 허용한다 — 앱이 도는 동안에도 다른 프로세스가 오늘 로그를 읽을 수 있어야 한다.
    FHandle := OsOpenAppend(LFileName, LEmpty);
  except
    FHandle := INVALID_HANDLE;
  end;

  if FHandle = INVALID_HANDLE then
  begin
    FFailedDate := ADate;
  end
  else
  begin
    FFailedDate := 0;

    if LEmpty then
      FileWrite(FHandle, UTF8_BOM, SizeOf(UTF8_BOM));
  end;

  StartPurgeLocked;
end;

class function TLogFileHandler.PurgeDir(const ADir: string; ADays: Integer): Integer;
begin
  Result := 0;
  if (ADays <= 0) or (ADir = '') or not TDirectory.Exists(ADir) then
    Exit;

  var LCutoff := DateOf(Now) - ADays;

  // 주의: 로거 자신이라 여기서는 로그를 남길 수 없다(재진입). 목록을 못 읽으면 이번 정리를 건너뛴다.
  var LFiles: TStringDynArray;
  try
    LFiles := TDirectory.GetFiles(ADir, '*.log');
  except
    Exit;
  end;

  for var LFile in LFiles do
  begin
    // yyyymmdd 꼴만 우리 파일이다 — 다른 이름의 .log 는 건드리지 않는다.
    var LBase := TPath.GetFileNameWithoutExtension(LFile);
    if Length(LBase) <> 8 then
      Continue;

    var LYear, LMonth, LDay: Integer;
    var LDate: TDateTime;
    if not (TryStrToInt(Copy(LBase, 1, 4), LYear) and TryStrToInt(Copy(LBase, 5, 2), LMonth) and
      TryStrToInt(Copy(LBase, 7, 2), LDay) and TryEncodeDate(LYear, LMonth, LDay, LDate)) then
      Continue;

    if LDate < LCutoff then
    begin
      try
        TFile.Delete(LFile);
        Inc(Result);
      except
        // 지우지 못한 파일(다른 프로세스가 열어 둠)은 다음 정리 때 다시 본다.
      end;
    end;
  end;
end;

function TLogFileHandler.PurgeOldLogs: Integer;
begin
  Result := PurgeDir(LogDir, FRetentionDays);
end;

procedure TLogFileHandler.SetLogDir(const AValue: string);
begin
  FLock.Enter;
  try
    if FLogDir = AValue then
      Exit;

    CloseLocked;
    FLogDir := AValue;
    FHasDir := AValue <> '';
    FCurrentDate := 0;
    FFailedDate := 0;
  finally
    FLock.Leave;
  end;
end;

procedure TLogFileHandler.StartPurgeLocked;
begin
  // 날짜가 넘어갈 때마다 오므로 동시에 하나만 돈다 — 그러지 않으면 정리 스레드가 쌓인다.
  if (FRetentionDays <= 0) or (TInterlocked.CompareExchange(FPurgeRunning, 1, 0) <> 0) then
    Exit;

  var LDir := FLogDir;
  var LDays := FRetentionDays;
  // 정리가 도는 동안 핸들러가 사라지지 않게 참조를 쥔다.
  var LKeep: ILogHandler := Self;
  try
    TThread.CreateAnonymousThread(
      procedure
      begin
        try
          PurgeDir(LDir, LDays);
        finally
          TInterlocked.Exchange(FPurgeRunning, 0);
          LKeep := nil;
        end;
      end).Start;
  except
    TInterlocked.Exchange(FPurgeRunning, 0);
  end;
end;

procedure TLogFileHandler.Write(const AEntry: TLogEntry);
var
  LStack: array[0..1535] of Byte;
  LHeap: TBytes;
begin
  if not FHasDir then
    Exit;

  // 줄을 만들고 UTF-8 로 바꾸는 일은 잠금 밖에서 한다 — 잠금 안에는 쓰기 한 번만 남긴다.
  var LLine := BuildLine(AEntry);
  var LMax := Length(LLine) * 3;
  var LBuf: PByte;
  if LMax <= SizeOf(LStack) then
    LBuf := @LStack[0]
  else
  begin
    SetLength(LHeap, LMax);
    LBuf := @LHeap[0];
  end;

  var LBytes := Integer(UnicodeToUtf8Buffer(PAnsiChar(LBuf), LMax, PUnicodeChar(LLine), Length(LLine)));
  if LBytes <= 0 then
    Exit;

  var LDate: TDate := Trunc(AEntry.Timestamp);

  FLock.Enter;
  try
    if FLogDir = '' then
      Exit;

    if FHandle = INVALID_HANDLE then
    begin
      if FFailedDate = LDate then
        Exit;
      OpenLocked(LDate);
    end
    else
    // 주의: 날짜는 앞으로만 넘긴다. 자정 무렵에는 어제 시각을 든 줄이 오늘 줄 뒤에 도착하는데,
    //   그때마다 파일을 되돌려 열면 두 파일을 번갈아 여닫게 된다. 늦은 줄은 열려 있는 파일에 쓴다.
    if LDate > FCurrentDate then
      OpenLocked(LDate);

    if FHandle <> INVALID_HANDLE then
    begin
      // 쓰기 실패는 삼킨다 — 로그가 앱을 죽이면 안 된다.
      FileWrite(FHandle, LBuf^, LBytes);
    end;
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

{$REGION 'TLog'}
class constructor TLog.Create;
begin
  { kept to the end on purpose (the class destructor's note): it and all it holds are no leak }
  BeginExpectedMemoryLeaks;
  try
    FInstance := TLog.Create;
  finally
    EndExpectedMemoryLeaks;
  end;
end;

class destructor TLog.Destroy;
begin
  { 싱글톤을 의도적으로 해제하지 않는다 — finalization 시점에 워커 스레드가
    TLog.Log 안에서 FLock 을 잡고 있거나 대기 중이면, FLock.Free 가
    use-after-free/힙 손상을 일으킨다. 핸들러만 닫고 객체와 FLock 은
    프로세스 종료 시 OS 가 회수하게 둔다. FInstance 는 nil 로 만들지 않으므로
    종료 후 ODS/Instance 호출도 계속 안전하다. }
  if Assigned(FInstance) then
  begin
    FInstance.CloseHandlers;
  end;
end;

constructor TLog.Create;
begin
  inherited;

  FLock := TCriticalSection.Create;
  FActiveDispatch := TList<TLogDispatch>.Create;
  FFileHandler := TLogFileHandler.Create;
  FFileHandlerRef := FFileHandler;
  FLevel := llTrace;
  FFileEnabled := False;
end;

destructor TLog.Destroy;
begin
  var LHandlers: TArray<ILogHandler>;
  var LBarrier: Int64;
  FLock.Enter;
  try
    { 목록을 락 안에서 떼어 낸다 — 이후 Log() 는 받는 쪽이 없어 디스패치하지 않으므로(새 순번도 안 생김),
      이 시점의 마지막 순번 이하만 드레인하면 충분하다. }
    LHandlers := FHandlers;
    FHandlers := nil;
    FSubscribers := nil;
    FHasTargets := False;
    LBarrier := FDispatchSeq;
  finally
    FLock.Leave;
  end;

  { in-flight 디스패치(락 밖 invoke + finally 의 FLock 접근)가 끝난 뒤에 해제 —
    FLock.Free 가 진행 중 Log() 와 겹치는 것을 차단한다. }
  WaitDispatchBelow(LBarrier);

  for var I := 0 to High(LHandlers) do
  begin
    try
      LHandlers[I].Close;
    except
      // 닫다가 난 예외가 소멸을 막지 않게 한다.
    end;
  end;

  FFileHandlerRef := nil;
  FLock.Free;
  FActiveDispatch.Free;

  inherited;
end;

procedure TLog.AddHandler(const AHandler: ILogHandler);
begin
  if AHandler = nil then
    Exit;

  FLock.Enter;
  try
    for var I := 0 to High(FHandlers) do
    begin
      if FHandlers[I] = AHandler then
        Exit;
    end;

    FHandlers := FHandlers + [AHandler];
    FHasTargets := True;
  finally
    FLock.Leave;
  end;
end;

procedure TLog.Clear;
begin
  var LEntry: TLogEntry;
  LEntry.Timestamp := Now;
  LEntry.Level := llInfo;
  LEntry.Tag := '';
  LEntry.Text := '__CLEAR__';

  // 화면을 비우라는 알림이라 구독자에게만 간다 — 파일 같은 출력에는 남기지 않는다.
  Deliver(LEntry, False);
end;

procedure TLog.CloseHandlers;
begin
  var LHandlers: TArray<ILogHandler>;
  FLock.Enter;
  try
    LHandlers := FHandlers;
  finally
    FLock.Leave;
  end;

  for var I := 0 to High(LHandlers) do
  begin
    try
      LHandlers[I].Close;
    except
      // 종료 길이다 — 한 핸들러가 던져도 나머지는 닫는다.
    end;
  end;
end;

procedure TLog.Debug(const AText: string; const ATag: string);
begin
  Log(AText, llDebug, ATag);
end;

procedure TLog.Deliver(const AEntry: TLogEntry; AToHandlers: Boolean);
const
  STACK_TARGETS = 8;
type
  PPointerList = ^TPointerList;
  TPointerList = array[0..MaxInt div SizeOf(Pointer) - 1] of Pointer;
  PEventList = ^TEventList;
  TEventList = array[0..MaxInt div SizeOf(TLogEntryEvent) - 1] of TLogEntryEvent;
var
  LHandlerStack: array[0..STACK_TARGETS - 1] of Pointer;
  LHandlerHeap: TArray<Pointer>;
  LHandlers: PPointerList;
  LHandlerCount: Integer;
  LSubStack: array[0..STACK_TARGETS - 1] of TLogEntryEvent;
  LSubHeap: TArray<TLogEntryEvent>;
  LSubs: PEventList;
  LSubCount: Integer;
  LMySeq: Int64;
begin
  // 주의: 받는 쪽 목록을 <b>참조 카운트 없이</b> 제 스택으로 베낀다. 공유 배열이나 인터페이스의 참조 카운트를
  //   올리고 내리면, 여러 스레드가 같은 캐시 줄을 두고 다퉈 잠금보다 그것이 더 비싸진다.
  //   참조 없이 써도 되는 까닭: 뗀 핸들러는 이 디스패치(순번)가 끝날 때까지 FRetired 가 쥐고 있고,
  //   구독자는 Unsubscribe 가 같은 순번을 기다린 뒤에야 돌아간다.
  LHandlerCount := 0;
  LHandlers := @LHandlerStack;
  LSubs := @LSubStack;

  FLock.Enter;
  try
    if AToHandlers then
      LHandlerCount := Length(FHandlers);
    LSubCount := Length(FSubscribers);
    if (LHandlerCount = 0) and (LSubCount = 0) then
      Exit;

    if LHandlerCount > STACK_TARGETS then
    begin
      SetLength(LHandlerHeap, LHandlerCount);
      LHandlers := Pointer(LHandlerHeap);
    end;
    for var I := 0 to LHandlerCount - 1 do
      LHandlers[I] := Pointer(FHandlers[I]);

    if LSubCount > STACK_TARGETS then
    begin
      SetLength(LSubHeap, LSubCount);
      LSubs := Pointer(LSubHeap);
    end;
    for var I := 0 to LSubCount - 1 do
      LSubs[I] := FSubscribers[I];

    // 스냅샷과 같은 락 구간에서 순번·스레드ID 를 부여·활성 목록에 등록 — Unsubscribe/RemoveHandler/Destroy 가
    // 이 디스패치(배리어 이하)의 종료를 기다릴 수 있게 한다(받는 쪽 소유 객체가 콜백 중 해제되는 teardown UAF 방지).
    Inc(FDispatchSeq);
    LMySeq := FDispatchSeq;
    var LDispatch: TLogDispatch;
    LDispatch.Seq := LMySeq;
    LDispatch.ThreadId := System.GetCurrentThreadId;
    FActiveDispatch.Add(LDispatch);
  finally
    FLock.Leave;
  end;

  // 받는 쪽은 Lock 밖에서 부른다 — 받는 쪽 내부의 Lock 과 데드락 방지, 그리고 느린 출력 하나가 전부를 세우지 않게.
  try
    // 주의: 받는 쪽마다 따로 감싼다. 감싸지 않으면 둘이 함께 깨진다 —
    //   ① 예외가 로그 한 줄 남기려던 업무 코드로 올라간다. 부르는 쪽은 로깅이
    //      실패를 던질 수 있다고 생각하지 않으므로 엉뚱한 자리에서 터진다.
    //   ② 던진 것 「뒤」의 받는 쪽들이 통째로 건너뛰어진다. 파일·UI 는
    //      멀쩡한데 감사 기록만 조용히 비는 식이 된다.
    // 주의: 여기서 TLog 로 기록할 수 없다 — 그 길이 다시 이 디스패치로 들어온다.
    //   그래서 ODS(OutputDebugString, DEBUG 전용)로만 남기고 삼킨다.
    // 핸들러(파일 등)가 구독자(화면)보다 먼저다 — 구독자가 오래 걸려도 줄은 이미 남아 있다.
    for var I := 0 to LHandlerCount - 1 do
    begin
      try
        ILogHandler(LHandlers[I]).Write(AEntry);
      except
        on E: Exception do
        begin
          ODS(llError, SLogHandlerException, [I, E.ClassName, E.Message]);
        end;
      end;
    end;

    for var I := 0 to LSubCount - 1 do
    begin
      try
        LSubs[I](AEntry);
      except
        on E: Exception do
        begin
          ODS(llError, SLogSubscriberException,
            [I, E.ClassName, E.Message]);
        end;
      end;
    end;
  finally
    RemoveActiveDispatch(LMySeq);
  end;
end;

procedure TLog.Error(const AText: string; const ATag: string);
begin
  Log(AText, llError, ATag);
end;

procedure TLog.Fatal(const AText: string; const ATag: string);
begin
  Log(AText, llFatal, ATag);
end;

procedure TLog.Flush;
begin
  var LHandlers: TArray<ILogHandler>;
  FLock.Enter;
  try
    LHandlers := FHandlers;
  finally
    FLock.Leave;
  end;

  for var I := 0 to High(LHandlers) do
  begin
    try
      LHandlers[I].Flush;
    except
      on E: Exception do
      begin
        ODS(llError, SLogHandlerException, [I, E.ClassName, E.Message]);
      end;
    end;
  end;
end;

function TLog.GetCurrentFileName: string;
begin
  Result := FFileHandler.CurrentFileName;
end;

function TLog.GetLogDir: string;
begin
  Result := FFileHandler.LogDir;
end;

function TLog.GetRetentionDays: Integer;
begin
  Result := FFileHandler.RetentionDays;
end;

procedure TLog.Info(const AText: string; const ATag: string);
begin
  Log(AText, llInfo, ATag);
end;

procedure TLog.Log(const AText: string; ALevel: TLogLevel; const ATag: string);
begin
  // 받는 쪽이 없으면 시각도 읽지 않는다. 잠금 없이 읽으므로 막 붙은 핸들러는 한 줄쯤 놓칠 수 있다.
  if (ALevel < FLevel) or not FHasTargets then
    Exit;

  var LEntry: TLogEntry;
  LEntry.Timestamp := Now;
  LEntry.Level := ALevel;
  LEntry.Tag := ATag;
  LEntry.Text := AText;

  Deliver(LEntry, True);
end;

function TLog.Enabled(ALevel: TLogLevel): Boolean;
begin
  Result := (ALevel >= FLevel) and FHasTargets;
end;

procedure TLog.LogBytes(const AText: string; const ABytes: TBytes; ALevel: TLogLevel; const ATag: string);
begin
  // 받는 쪽이 없으면 인코딩하지 않는다.
  if (ALevel < FLevel) or not FHasTargets then
    Exit;

  var LEncoding := TBase64Encoding.Create(0);   // 0 = 줄바꿈 없이
  try
    LogDetail(AText, LEncoding.EncodeBytesToString(ABytes), ALevel, ATag, 'binary');
  finally
    LEncoding.Free;
  end;
end;

procedure TLog.LogDetail(const AText, ADetail: string; ALevel: TLogLevel; const ATag, ADetailType: string);
begin
  if (ALevel < FLevel) or not FHasTargets then
    Exit;

  var LEntry: TLogEntry;
  LEntry.Timestamp := Now;
  LEntry.Level := ALevel;
  LEntry.Tag := ATag;
  LEntry.Text := AText;
  LEntry.Detail := ADetail;
  LEntry.DetailType := ADetailType;

  Deliver(LEntry, True);
end;

procedure TLog.Log(const AFmt: string; const AArgs: array of const; ALevel: TLogLevel; const ATag: string);
begin
  // 버려질 줄은 서식화하지 않는다.
  if (ALevel < FLevel) or not FHasTargets then
    Exit;

  Log(Format(AFmt, AArgs), ALevel, ATag);
end;

function TLog.PurgeOldLogs: Integer;
begin
  Result := FFileHandler.PurgeOldLogs;
end;

procedure TLog.RemoveHandler(const AHandler: ILogHandler);
begin
  var LBarrier: Int64;
  FLock.Enter;
  try
    LBarrier := FDispatchSeq;

    var LNext: TArray<ILogHandler>;
    for var I := 0 to High(FHandlers) do
    begin
      if FHandlers[I] <> AHandler then
        LNext := LNext + [FHandlers[I]]
      else
      begin
        // 진행 중인 디스패치는 참조 없이 이 핸들러를 부른다 — 그것들이 끝날 때까지 여기서 쥐고 있는다.
        var LRetired: TLogRetired;
        LRetired.Barrier := LBarrier;
        LRetired.Handler := FHandlers[I];
        FRetired := FRetired + [LRetired];
      end;
    end;
    FHandlers := LNext;
    FHasTargets := (FHandlers <> nil) or (FSubscribers <> nil);
  finally
    FLock.Leave;
  end;

  // 떼기 전에 스냅샷된 디스패치가 이 핸들러를 아직 부르는 중일 수 있다 — 끝나기를 기다린다(Unsubscribe 와 같다).
  WaitDispatchBelow(LBarrier);

  var LFreed: TArray<ILogHandler>;
  FLock.Enter;
  try
    ReleaseRetiredLocked(LFreed);
  finally
    FLock.Leave;
  end;
end;

procedure TLog.SetFileEnabled(AValue: Boolean);
begin
  FLock.Enter;
  try
    if FFileEnabled = AValue then
      Exit;

    FFileEnabled := AValue;
  finally
    FLock.Leave;
  end;

  if AValue then
  begin
    AddHandler(FFileHandlerRef);
  end
  else
  begin
    RemoveHandler(FFileHandlerRef);
    FFileHandler.Close;
  end;
end;

procedure TLog.SetLogDir(const AValue: string);
begin
  FFileHandler.LogDir := AValue;

  if AValue <> '' then
    FileEnabled := True;
end;

procedure TLog.SetRetentionDays(AValue: Integer);
begin
  FFileHandler.RetentionDays := AValue;
end;

procedure TLog.Subscribe(AHandler: TLogEntryEvent);
begin
  if not Assigned(AHandler) then
    Exit;

  FLock.Enter;
  try
    for var I := 0 to High(FSubscribers) do
    begin
      if (TMethod(FSubscribers[I]).Code = TMethod(AHandler).Code) and
        (TMethod(FSubscribers[I]).Data = TMethod(AHandler).Data) then
        Exit;
    end;

    FSubscribers := FSubscribers + [AHandler];
    FHasTargets := True;
  finally
    FLock.Leave;
  end;
end;

procedure TLog.Trace(const AText: string; const ATag: string);
begin
  Log(AText, llTrace, ATag);
end;

procedure TLog.Unsubscribe(AHandler: TLogEntryEvent);
begin
  var LBarrier: Int64;
  FLock.Enter;
  try
    var LNext: TArray<TLogEntryEvent>;
    for var I := 0 to High(FSubscribers) do
    begin
      if (TMethod(FSubscribers[I]).Code <> TMethod(AHandler).Code) or
        (TMethod(FSubscribers[I]).Data <> TMethod(AHandler).Data) then
        LNext := LNext + [FSubscribers[I]];
    end;
    FSubscribers := LNext;
    FHasTargets := (FHandlers <> nil) or (FSubscribers <> nil);
    { 제거와 같은 락 구간에서 배리어를 확정 — 이후 시작되는 디스패치는 이 핸들러를 스냅샷에
      포함하지 않으므로(이미 제거됨), 배리어 이하 디스패치만 기다리면 충분하다. }
    LBarrier := FDispatchSeq;
  finally
    FLock.Leave;
  end;

  { quiescence 보장: 제거 이전에 스냅샷된 디스패치(락 밖 invoke)가 다른 스레드에서 이 핸들러를
    아직 호출 중일 수 있다. 배리어 이하 디스패치가 끝날 때까지 대기해, 반환 후 호출자가 핸들러
    소유 객체(폼 등)를 안전하게 해제할 수 있게 한다 — 구독자 소멸자 teardown UAF 의 근본 차단.
    전역 카운터가 아니라 시퀀스 배리어라, 다중 스레드 지속 로깅 중에도 새 디스패치(배리어 초과)에
    막히지 않고 확실히 드레인된다. }
  WaitDispatchBelow(LBarrier);
end;

function TLog.HasDispatchAtOrBelow(ABarrier: Int64): Boolean;
begin
  { 배리어 이하 순번의 '타 스레드' 디스패치가 아직 활성인지(FLock 보호). 자기 스레드 항목은 제외 —
    콜백 안에서의 Unsubscribe(재진입) 시 자기 자신을 기다리는 데드락 방지. }
  Result := False;
  var LSelf := System.GetCurrentThreadId;
  FLock.Enter;
  try
    for var LItem in FActiveDispatch do
    begin
      if (LItem.ThreadId <> LSelf) and (LItem.Seq <= ABarrier) then
      begin
        Result := True;
        Break;
      end;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TLog.RemoveActiveDispatch(ASeq: Int64);
begin
  { 자기 디스패치 순번을 활성 목록에서 제거(FLock 보호) — Deliver 의 finally 에서 호출. }
  // 주의: 풀려난 핸들러는 락을 놓은 뒤에 놓는다 — 마지막 참조면 여기서 소멸자가 돌고, 그것을 락 안에서 돌리면
  //   소멸자가 TLog 를 건드릴 때 얽힌다.
  var LFreed: TArray<ILogHandler>;
  FLock.Enter;
  try
    for var LIndex := FActiveDispatch.Count - 1 downto 0 do
    begin
      if FActiveDispatch[LIndex].Seq = ASeq then
      begin
        FActiveDispatch.Delete(LIndex);
        Break;
      end;
    end;

    if FRetired <> nil then
      ReleaseRetiredLocked(LFreed);
  finally
    FLock.Leave;
  end;
end;

procedure TLog.ReleaseRetiredLocked(var AFreed: TArray<ILogHandler>);
begin
  // 뗀 핸들러 가운데, 그것을 부르고 있을 수 있는 디스패치(배리어 이하 순번)가 하나도 남지 않은 것을 풀어 준다.
  if FRetired = nil then
    Exit;

  var LOldest: Int64 := High(Int64);
  for var LItem in FActiveDispatch do
  begin
    if LItem.Seq < LOldest then
      LOldest := LItem.Seq;
  end;

  var LKeep: TArray<TLogRetired>;
  for var I := 0 to High(FRetired) do
  begin
    if FRetired[I].Barrier < LOldest then
      AFreed := AFreed + [FRetired[I].Handler]
    else
      LKeep := LKeep + [FRetired[I]];
  end;
  FRetired := LKeep;
end;

procedure TLog.WaitDispatchBelow(ABarrier: Int64);
begin
  { 배리어 이하 in-flight 디스패치가 모두 끝날 때까지 폴링(상한 2초). 통상 0회 대기.
    자기 스레드 항목은 HasDispatchAtOrBelow 가 제외하므로, 콜백 안에서의 Unsubscribe(재진입)도
    자기 자신을 기다리지 않는다. 상한 초과 시 대기 없이 돌아간다 — 느린 구독자가
    종료를 무한 블로킹하지 않게. }
  var LDeadline := GetTickCount64 + 2000;
  while HasDispatchAtOrBelow(ABarrier) do
  begin
    if GetTickCount64 >= LDeadline then
    begin
      Break;
    end;

    Sleep(1);
  end;
end;

procedure TLog.Warn(const AText: string; const ATag: string);
begin
  Log(AText, llWarning, ATag);
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
procedure WriteExitNoteToLog(const AText: string);
begin
  { the file only: who subscribed to the log (a window) is gone }
  if not Assigned(TLog.Instance) or not Assigned(TLog.Instance.FFileHandler) or not TLog.Instance.FFileEnabled then
    Exit;

  var LEntry: TLogEntry := Default(TLogEntry);
  LEntry.Timestamp := Now;
  LEntry.Level := llWarning;
  LEntry.Tag := 'Exit';
  LEntry.Text := AText;
  TLog.Instance.FFileHandler.Write(LEntry);
  TLog.Instance.FFileHandler.Close;
end;

var
  LogResStrings: array[0..1] of TResStringItem;

initialization
  LogResStrings[0].Res := @SLogSubscriberException; LogResStrings[0].Name := 'SLogSubscriberException';
  LogResStrings[1].Res := @SLogHandlerException; LogResStrings[1].Name := 'SLogHandlerException';
  RegisterLangStrings('System.Log', LogResStrings);
  { it stays set: the note comes when units are being finalized, and TLog.Instance is never freed }
  ExitNoteProc := WriteExitNoteToLog;

finalization
  UnregisterLangStrings(LogResStrings);

end.
