{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       콘솔 로그 — System.Log(TLog) 허브의 출력 하나                         }
{                                                                              }
{******************************************************************************}
unit Net.Logger;

{
  설계 개요
  =========
  로그 허브는 기존 System.Log 의 TLog 싱글톤 하나로 단일화한다.
    - 레벨 필터        : TLog.Instance.Level (이 레벨 이상만 기록)
    - 파일 sink(내장)  : TLog.Instance.LogDir := 'logs' (yyyymmdd.log)
    - 추가 sink(N개)   : TLog.Instance.Subscribe(handler) 로 fan-out
  이 유닛은 콘솔 sink(TConsoleLogSink, 레벨별 색상)만 더한다. Subscribe 로 등록한다.
  한 번에 켜려면 SetupLogging 하나면 콘솔과 파일이 함께 동작한다.
  네트워크 층의 진단은 여기로 저절로 오지 않는다: 서버는 OnFault·OnRefused·OnHandshakeFailed, 클라이언트는 응답의
  Failure 로 알리므로, 남길 것은 그 자리에서 TLog 에 적는다.

  "콘솔로거, 파일로거를 추가하면 둘 다 동작" 패턴:
    TLog.Instance.LogDir := 'logs';            // 파일 sink ON(내장)
    TLog.Instance.Subscribe(GSink.OnLog);      // 콘솔 sink ON
    // 같은 한 줄 로그가 파일과 콘솔 양쪽으로 fan-out, 레벨은 TLog.Level 로 일괄 필터
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,

  System.Log;
{$ENDREGION}

type
  /// <summary>
  ///   콘솔 출력 로그 sink. TLog 의 구독자(TLogEntryEvent)로 등록해 사용한다.
  ///   예) TLog.Instance.Subscribe(GConsoleSink.OnLog);
  ///   TLog 는 구독자를 락 밖에서(여러 IO 스레드 동시) 호출할 수 있으므로
  ///   내부에서 직렬화한다(콘솔 출력/색상 경합 방지).
  /// </summary>
  TConsoleLogSink = class
  strict private
    FLock: TCriticalSection;
    FMinLevel: TLogLevel;
    FUseColor: Boolean;
  public
    constructor Create(const AMinLevel: TLogLevel = llTrace; const AUseColor: Boolean = True);
    destructor Destroy; override;

    /// <summary>TLogEntryEvent 시그니처. TLog.Instance.Subscribe 에 전달한다.</summary>
    /// <param name="AEntry">TLog 가 통지하는 로그 항목</param>
    procedure OnLog(const AEntry: TLogEntry);

    /// <summary>이 레벨 미만은 콘솔에 출력하지 않는다(TLog.Level 과 별개의 sink 단위 필터).</summary>
    property MinLevel: TLogLevel read FMinLevel write FMinLevel;
    /// <summary>레벨별 색상 사용 여부</summary>
    property UseColor: Boolean read FUseColor write FUseColor;
  end;

/// <summary>
///   콘솔/파일 로그를 한 번에 구성한다(전부 TLog 허브로 합류).
/// </summary>
/// <param name="ALogDir">비어있지 않으면 TLog 파일 sink 활성(yyyymmdd.log)</param>
/// <param name="AConsole">콘솔 sink 추가 여부</param>
/// <param name="AMinLevel">TLog.Level(이 레벨 이상만 기록)</param>
procedure SetupLogging(const ALogDir: string = '';
  const AConsole: Boolean = True;
  const AMinLevel: TLogLevel = llInfo);

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}Winapi.Windows{$ELSE}BaseUnix{$ENDIF};
{$ENDREGION}

{$IFDEF LINUX}
function isatty(ADescriptor: cint): cint; cdecl; external 'c';
{$ENDIF}

const
{$IFDEF LINUX}
  { of a terminal (ECMA-48), the same as below }
  CLevelColor: array[TLogLevel] of string = (#27'[90m', #27'[96m', '', #27'[93m', #27'[91m', #27'[95m');
{$ELSE}
  // 레벨별 콘솔 텍스트 색상(SetConsoleTextAttribute 용 wAttributes)
  CLevelColor: array[TLogLevel] of Word = (
    FOREGROUND_INTENSITY,                                          // llTrace  : 진회색
    FOREGROUND_BLUE or FOREGROUND_GREEN or FOREGROUND_INTENSITY,   // llDebug  : 밝은 청록
    FOREGROUND_RED or FOREGROUND_GREEN or FOREGROUND_BLUE,         // llInfo   : 기본 흰색
    FOREGROUND_RED or FOREGROUND_GREEN or FOREGROUND_INTENSITY,    // llWarning: 노랑
    FOREGROUND_RED or FOREGROUND_INTENSITY,                        // llError  : 밝은 빨강
    FOREGROUND_RED or FOREGROUND_BLUE or FOREGROUND_INTENSITY      // llFatal  : 자홍
  );
{$ENDIF}

var
  GConsoleSink: TConsoleLogSink = nil;

{$REGION 'Standalone'}
procedure SetupLogging(const ALogDir: string; const AConsole: Boolean; const AMinLevel: TLogLevel);
begin
  TLog.Instance.Level := AMinLevel;

  if (ALogDir <> '') then
    TLog.Instance.LogDir := ALogDir;   // 내장 파일 sink ON

  if AConsole and (GConsoleSink = nil) then
  begin
    GConsoleSink := TConsoleLogSink.Create(llTrace, True);
    TLog.Instance.Subscribe(GConsoleSink.OnLog);
  end;
end;
{$ENDREGION}

{$REGION 'TConsoleLogSink'}
constructor TConsoleLogSink.Create(const AMinLevel: TLogLevel; const AUseColor: Boolean);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FMinLevel := AMinLevel;
  FUseColor := AUseColor;
end;

destructor TConsoleLogSink.Destroy;
begin
  FLock.Free;
  inherited Destroy;
end;

procedure TConsoleLogSink.OnLog(const AEntry: TLogEntry);
begin
  if (AEntry.Level < FMinLevel) then
    Exit;

  // TLog.Clear 가 구독자에게 보내는 클리어 알림은 콘솔에서 무시
  if SameText(AEntry.Text, '__CLEAR__') then
    Exit;

  var LLine := Format('[%s] %-5s [%s] %s', [
    FormatDateTime('hh:nn:ss.zzz', AEntry.Timestamp),
    AEntry.Level.ToString,
    AEntry.Tag,
    AEntry.Text]);

  FLock.Enter;
  try
{$IFDEF LINUX}
    { no colours into a file, a pipe or the journal. Each line at once: in a service nobody else empties the buffer }
    if FUseColor and (CLevelColor[AEntry.Level] <> '') and (isatty(1) = 1) then
      LLine := CLevelColor[AEntry.Level] + LLine + #27'[0m';
    Writeln(LLine);
    Flush(Output);
{$ELSE}
    var LStd := GetStdHandle(STD_OUTPUT_HANDLE);
    var LBufInfo: TConsoleScreenBufferInfo;
    // 실제 콘솔이면 True. 파이프/파일로 리다이렉트되면 실패 → 색상·WriteConsoleW 생략.
    var LIsConsole := GetConsoleScreenBufferInfo(LStd, LBufInfo);

    if FUseColor and LIsConsole then
      SetConsoleTextAttribute(LStd, CLevelColor[AEntry.Level]);
    try
      // WriteConsoleW 는 UTF-16 을 콘솔로 직접 출력 → 콘솔 코드페이지와 무관하게 한글 정상.
      // 리다이렉트 환경에서는 실패하므로 표준 Writeln 으로 폴백한다.
      var LOut := LLine + sLineBreak;
      var LWritten: Cardinal := 0;
      if not (LIsConsole and WriteConsoleW(LStd, PChar(LOut), Length(LOut), LWritten, nil)) then
        Writeln(LLine);
    finally
      if FUseColor and LIsConsole then
        SetConsoleTextAttribute(LStd, LBufInfo.wAttributes);   // 원래 색 복원
    end;
{$ENDIF}
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

initialization

finalization
  if (GConsoleSink <> nil) then
  begin
    if (TLog.Instance <> nil) then
      TLog.Instance.Unsubscribe(GConsoleSink.OnLog);

    FreeAndNil(GConsoleSink);
  end;

end.
