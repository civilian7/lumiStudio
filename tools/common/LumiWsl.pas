unit LumiWsl;

{ Programs for Linux, run on this Windows PC in WSL (Windows Subsystem for Linux). A Linux program is started as
  WslExe with WslArguments: it has wsl.exe's input, output and exit code, and ends when wsl.exe is ended. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

{ The full name of Windows' wsl.exe; the file need not be there. }
function WslExe: string;

{ The names of this user's Linux distributions, the default one first; nil when there is none or no WSL. Those Docker Desktop
  keeps for itself are left out. No distribution is started. }
function WslDistributions: TArray<string>;

{ The distribution to use when AWanted is asked for: AWanted, else the one the environment variable LUMI_WSL names, else the
  first of WslDistributions, each when it is installed; '' when there is none. }
function WslDistribution(const AWanted: string): string;

{ The name the Windows file AFile (a full path with a drive) has in ADistribution: '/mnt/e/shop/Shop' for 'E:\shop\Shop'. The
  first call for a distribution starts it, which may take seconds. EWsl when it does not start or AFile has no drive. }
function WslPath(const ADistribution, AFile: string): string;

{ The arguments of wsl.exe that start AProgram, a full Windows path, with AArguments in the Windows folder AFolder.
  AEnvironment: NAME=VALUE, the only variables of Windows it gets. The arguments reach it as they are, no shell reads them:
  a file named in them needs WslPath. EWsl as WslPath. }
function WslArguments(const ADistribution, AFolder, AProgram: string; const AArguments: TArray<string>;
  const AEnvironment: TArray<string> = nil): TArray<string>;

type
  { a distribution that does not start, a file it cannot see }
  EWsl = class(Exception);

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, LumiRun;
{$ENDREGION}

const
  WslKey = 'Software\Microsoft\Windows\CurrentVersion\Lxss';
  { how long a distribution may take to start }
  StartLimit = 60000;

var
  { NAME=/mnt/ of the distributions asked, where their drives are }
  Mounts: TArray<string>;

function WslExe: string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('SystemRoot')) + 'System32\wsl.exe';
end;

function ReadValue(const AKey, AName: string): string;
begin
  var Buffer: array[0..511] of WideChar;
  var Size: DWORD := SizeOf(Buffer);
  Result := '';
  if RegGetValueW(HKEY_CURRENT_USER, PWideChar(AKey), PWideChar(AName), RRF_RT_REG_SZ, nil, @Buffer, @Size) = ERROR_SUCCESS then
    Result := string(PWideChar(@Buffer));
end;

function WslDistributions: TArray<string>;
begin
  Result := nil;
  if not FileExists(WslExe) then
    Exit;
  var Key: HKEY := 0;
  if RegOpenKeyExW(HKEY_CURRENT_USER, WslKey, 0, KEY_READ, Key) <> ERROR_SUCCESS then
    Exit;
  try
    var Default_ := ReadValue(WslKey, 'DefaultDistribution');
    var Index: DWORD := 0;
    var Id: array[0..255] of WideChar;
    var Size: DWORD := Length(Id);
    while RegEnumKeyExW(Key, Index, @Id, Size, nil, nil, nil, nil) = ERROR_SUCCESS do
    begin
      var Name := ReadValue(WslKey + '\' + string(PWideChar(@Id)), 'DistributionName');
      if (Name <> '') and not Name.StartsWith('docker-desktop') then
        if SameText(string(PWideChar(@Id)), Default_) then
          Result := [Name] + Result
        else
          Result := Result + [Name];
      Inc(Index);
      Size := Length(Id);
    end;
  finally
    RegCloseKey(Key);
  end;
end;

function WslDistribution(const AWanted: string): string;
begin
  Result := '';
  var Names := WslDistributions;
  for var Asked in [AWanted, GetEnvironmentVariable('LUMI_WSL')] do
    for var Name in Names do
      if SameText(Name, Asked) then
        Exit(Name);
  if Names <> nil then
    Result := Names[0];
end;

{ where ADistribution has the drives of Windows: '/mnt/', or what its wsl.conf says }
function MountFolder(const ADistribution: string): string;
begin
  for var Mount in Mounts do
    if Mount.StartsWith(ADistribution + '=') then
      Exit(Mount.Substring(Length(ADistribution) + 1));
  var Drive := Copy(WslExe, 1, 1);
  var Output: RawByteString;
  var IsStopped := False;
  var Code := RunCapture(WslExe, ['-d', ADistribution, '--exec', 'wslpath', '-a', '-u', Drive + ':\'], '', True, nil, Output,
    StartLimit, @IsStopped);
  { '/mnt/c/'; the messages of wsl.exe itself are UTF-16 }
  var Said := Trim(UTF8ToString(Output));
  if Pos(#0, string(Output)) > 0 then
  begin
    var Wide: UnicodeString;
    SetLength(Wide, Length(Output) div 2);
    Move(Pointer(Output)^, Pointer(Wide)^, Length(Wide) * 2);
    Said := Trim(Wide);
  end;
  if IsStopped then
    raise EWsl.CreateFmt('the Linux distribution %s does not answer', [ADistribution]);
  if (Code <> 0) or not Said.StartsWith('/') then
    raise EWsl.CreateFmt('the Linux distribution %s does not start: %s', [ADistribution, Said]);
  while Said.EndsWith('/') do
    Said := Said.Substring(0, Length(Said) - 1);
  Result := Said.Substring(0, Length(Said) - 1);
  Mounts := Mounts + [ADistribution + '=' + Result];
end;

function WslPath(const ADistribution, AFile: string): string;
begin
  if (Length(AFile) < 3) or (AFile[2] <> ':') then
    raise EWsl.CreateFmt('%s is on no drive of this PC: a Linux distribution cannot see it', [AFile]);
  Result := MountFolder(ADistribution) + LowerCase(AFile[1]) + AFile.Substring(2).Replace('\', '/');
end;

function WslArguments(const ADistribution, AFolder, AProgram: string; const AArguments: TArray<string>;
  const AEnvironment: TArray<string>): TArray<string>;
begin
  Result := ['-d', ADistribution, '--cd', WslPath(ADistribution, ExcludeTrailingPathDelimiter(ExpandFileName(AFolder))),
    '--exec'];
  if AEnvironment <> nil then
    Result := Result + ['/usr/bin/env'] + AEnvironment;
  Result := Result + [WslPath(ADistribution, ExpandFileName(AProgram))] + AArguments;
end;

end.
