unit Setup.Log;

{
  Inno Setup
  Copyright (C) 1997-2025 Jordan Russell
  Portions by Martijn Laan
  For conditions of distribution and use, see LICENSE-InnoSetup.txt.

  Altered for lumi: Setup.LoggingFunc.pas's log file (/LOG, /LOG=file), written as UTF-8, by more threads than one.
}

interface

procedure StartLogging(const AFileName: string);
{ a file of its own in the temporary folder: 'Setup Log 2026-12-30 #001.txt' }
procedure StartLoggingToTemp(const APrefix: string);
procedure Log(const AText: string);
procedure LogFmt(const AText: string; const AArgs: array of const);
procedure StopLogging;
function LogFileName: string;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, System.SysUtils, Setup.Common;
{$ENDREGION}

var
  Lock: TRTLCriticalSection;
  Handle: THandle = INVALID_HANDLE_VALUE;
  Name: string;

procedure WriteLine(const ALine: string);
begin
  var Bytes := TEncoding.UTF8.GetBytes(ALine + #13#10);
  var Written: DWORD;
  WriteFile(Handle, Bytes[0], Length(Bytes), Written, nil);
end;

function OpenLog(const AFileName: string; ADisposition: DWORD): Boolean;
begin
  Handle := CreateFile(PChar(AFileName), GENERIC_WRITE, FILE_SHARE_READ, nil, ADisposition, FILE_ATTRIBUTE_NORMAL, 0);
  Result := Handle <> INVALID_HANDLE_VALUE;
  if not Result then
    Exit;
  Name := AFileName;
  var Written: DWORD;
  var Mark: array[0..2] of Byte := [$EF, $BB, $BF];
  WriteFile(Handle, Mark, SizeOf(Mark), Written, nil);
end;

procedure StartLogging(const AFileName: string);
begin
  StopLogging;
  if not OpenLog(PathExpand(AFileName), CREATE_ALWAYS) then
    raise ESetupError.CreateFmt('%s: %s', [AFileName, SysErrorMessage(GetLastError)]);
end;

procedure StartLoggingToTemp(const APrefix: string);
begin
  StopLogging;
  var Day := FormatDateTime('yyyy-mm-dd', Now);
  for var I := 1 to 999 do
    if OpenLog(Format('%s%s Log %s #%.3d.txt', [TempDir, APrefix, Day, I]), CREATE_NEW) then
      Exit;
end;

procedure Log(const AText: string);
begin
  if Handle = INVALID_HANDLE_VALUE then
    Exit;
  EnterCriticalSection(Lock);
  try
    { the lines after the first are indented as far as its text }
    WriteLine(FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now) + '   ' +
      AText.Replace(#13#10, #10, [rfReplaceAll]).Replace(#10, #13#10 + StringOfChar(' ', 26), [rfReplaceAll]));
  finally
    LeaveCriticalSection(Lock);
  end;
end;

procedure LogFmt(const AText: string; const AArgs: array of const);
begin
  if Handle <> INVALID_HANDLE_VALUE then
    Log(Format(AText, AArgs));
end;

procedure StopLogging;
begin
  if Handle <> INVALID_HANDLE_VALUE then
    CloseHandle(Handle);
  Handle := INVALID_HANDLE_VALUE;
end;

function LogFileName: string;
begin
  Result := Name;
end;

initialization
  InitializeCriticalSection(Lock);
finalization
  StopLogging;
end.
