{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Console log: one output of the System.Log (TLog) hub                         }
{                                                                              }
{******************************************************************************}
unit Net.Logger;

{
  Design overview
  ===============
  The log hub is unified into the single TLog singleton of the existing System.Log.
    - Level filter       : TLog.Instance.Level (only this level and above is recorded)
    - File sink (builtin): TLog.Instance.LogDir := 'logs' (yyyymmdd.log)
    - Extra sinks (N)    : fan out with TLog.Instance.Subscribe(handler)
  This unit only adds the console sink (TConsoleLogSink, colored by level). Register it with Subscribe.
  To turn on both at once, SetupLogging alone makes console and file work together.
  Diagnostics of the network layer do not come here by themselves: the server reports via OnFault, OnRefused and
  OnHandshakeFailed, the client via the response's Failure, so write what should be kept to TLog at that place.

  The "add a console logger and a file logger and both work" pattern:
    TLog.Instance.LogDir := 'logs';            // file sink ON (builtin)
    TLog.Instance.Subscribe(GSink.OnLog);      // console sink ON
    // the same single log line fans out to both file and console, and the level is filtered together by TLog.Level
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
  ///   Console output log sink. Register it as a TLog subscriber (TLogEntryEvent) to use it.
  ///   E.g.) TLog.Instance.Subscribe(GConsoleSink.OnLog);
  ///   TLog may call subscribers outside its lock (several IO threads at once), so calls are serialized internally
  ///   (prevents console output/color races).
  /// </summary>
  TConsoleLogSink = class
  strict private
    FLock: TCriticalSection;
    FMinLevel: TLogLevel;
    FUseColor: Boolean;
  public
    constructor Create(const AMinLevel: TLogLevel = llTrace; const AUseColor: Boolean = True);
    destructor Destroy; override;

    /// <summary>TLogEntryEvent signature. Passed to TLog.Instance.Subscribe.</summary>
    /// <param name="AEntry">Log entry TLog notifies</param>
    procedure OnLog(const AEntry: TLogEntry);

    /// <summary>Levels below this are not printed to the console (a per-sink filter separate from TLog.Level).</summary>
    property MinLevel: TLogLevel read FMinLevel write FMinLevel;
    /// <summary>Whether colors by level are used</summary>
    property UseColor: Boolean read FUseColor write FUseColor;
  end;

/// <summary>
///   Configures console/file logging at once (all joining the TLog hub).
/// </summary>
/// <param name="ALogDir">If not empty, enables the TLog file sink (yyyymmdd.log)</param>
/// <param name="AConsole">Whether to add the console sink</param>
/// <param name="AMinLevel">TLog.Level (only this level and above is recorded)</param>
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
