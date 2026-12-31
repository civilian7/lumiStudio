{ Who a file is from. A place every user may write to (a folder of %PROGRAMDATA%) says nothing about who put a file
  there: any user can make a folder of an application that has none yet. TOwnedFile holds the file and the folders above
  it open, so that what was asked about is what is read: nobody renames, replaces or changes them until it is freed.
  On Linux nothing holds a file: there the files and folders, and AAbove itself, have to be such that nobody but root and
  this process' user may write to them (AAbove may be one like /tmp). }
unit System.FileOwner;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
{$IFDEF MSWINDOWS}
  Win32.Foundation,
{$ENDIF}
  System.Classes;
{$ENDREGION}

type
  TOwnedFile = class
  strict private
    FHandles: TArray<{$IFDEF MSWINDOWS}HANDLE{$ELSE}THandle{$ENDIF}>;
    FProblem: string;
    procedure Hold(const APath: string; AFolder: Boolean);
  public
    { AFileName and its folders below AAbove (not AAbove itself) }
    constructor Create(const AFileName, AAbove: string);
    destructor Destroy; override;
    { '' when all of them are an administrator's, the system's or this user's own; else what is not, for a log }
    property Problem: string read FProblem;
  end;

{ the owner (as 'S-1-5-...') is Administrators, SYSTEM, TrustedInstaller or the user this process runs as; on Linux the
  owner is the number of a user, and it is root's or this process' }
function IsTrustedOwner(const ASid: string): Boolean;

implementation

{$REGION 'uses'}
uses
{$IFDEF MSWINDOWS}
  Win32.Security,
  Win32.Security.Authorization,
  Win32.Storage.FileSystem,
  Win32.System.Threading;
{$ELSE}
  BaseUnix,
  Syscall,
  System.Internal.LinuxIo;
{$ENDIF}
{$ENDREGION}

{$IFNDEF MSWINDOWS}
{$I System.FileOwner.Linux.inc}
{$ELSE}

const
  SID_ADMINISTRATORS = 'S-1-5-32-544';
  SID_SYSTEM = 'S-1-5-18';
  SID_TRUSTED_INSTALLER = 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464';

type
  PTokenUserData = ^TOKEN_USER;

function SidText(ASid: PSID): string;
begin
  Result := '';
  var Text: PWideChar := nil;
  if not ConvertSidToStringSidW(ASid, Text) then
    Exit;
  Result := Text;
  LocalFree(HLOCAL(Text));
end;

function CurrentUserSid: string;
begin
  Result := '';
  var Token: HANDLE;
  if not OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, Token) then
    Exit;
  try
    var Size: Cardinal := 0;
    GetTokenInformation(Token, TokenUser, nil, 0, Size);
    if Size = 0 then
      Exit;
    var Data: TBytes;
    SetLength(Data, Size);
    if GetTokenInformation(Token, TokenUser, @Data[0], Size, Size) then
      Result := SidText(PTokenUserData(@Data[0])^.User.Sid);
  finally
    CloseHandle(Token);
  end;
end;

function IsTrustedOwner(const ASid: string): Boolean;
begin
  Result := (ASid <> '') and ((ASid = SID_ADMINISTRATORS) or (ASid = SID_SYSTEM) or (ASid = SID_TRUSTED_INSTALLER) or
    (ASid = CurrentUserSid));
end;

constructor TOwnedFile.Create(const AFileName, AAbove: string);
begin
  inherited Create;
  var Name := ExpandFileName(AFileName);
  var Above := IncludeTrailingPathDelimiter(ExpandFileName(AAbove));
  { the folders from the outside in, then the file }
  var At := Length(Above) + 1;
  if SameText(Copy(Name, 1, Length(Above)), Above) then
    while (FProblem = '') and (At <= Length(Name)) do
    begin
      if Name[At] = '\' then
        Hold(Copy(Name, 1, At - 1), True);
      Inc(At);
    end;
  if FProblem = '' then
    Hold(Name, False);
end;

destructor TOwnedFile.Destroy;
begin
  for var I := High(FHandles) downto 0 do
    CloseHandle(FHandles[I]);
  inherited;
end;

procedure TOwnedFile.Hold(const APath: string; AFolder: Boolean);
begin
  { read access, not READ_CONTROL alone: without it Windows does not hold others to the sharing. A folder may get other
    files meanwhile, but neither is renamed or deleted, and the file is not written }
  var Share := if AFolder then FILE_SHARE_READ or FILE_SHARE_WRITE else FILE_SHARE_READ;
  var Handle := CreateFileW(PWideChar(APath), FILE_GENERIC_READ, Share, nil, OPEN_EXISTING,
    FILE_FLAG_BACKUP_SEMANTICS or FILE_FLAG_OPEN_REPARSE_POINT, 0);
  if Handle = INVALID_HANDLE_VALUE then
  begin
    FProblem := APath + ': ' + SysErrorMessage(GetLastError);
    Exit;
  end;
  FHandles := FHandles + [Handle];
  var Info: BY_HANDLE_FILE_INFORMATION;
  if not GetFileInformationByHandle(Handle, Info) then
  begin
    FProblem := APath + ': ' + SysErrorMessage(GetLastError);
    Exit;
  end;
  if (Info.dwFileAttributes and Cardinal(FILE_ATTRIBUTE_REPARSE_POINT)) <> 0 then
  begin
    FProblem := APath + ': a link to somewhere else';
    Exit;
  end;
  var Owner: PSID := nil;
  var Descriptor: PSECURITY_DESCRIPTOR := nil;
  var Error := GetSecurityInfo(Handle, SE_FILE_OBJECT, OWNER_SECURITY_INFORMATION, @Owner, nil, nil, nil, @Descriptor);
  if Cardinal(Error) <> 0 then
  begin
    FProblem := APath + ': ' + SysErrorMessage(Cardinal(Error));
    Exit;
  end;
  try
    var Sid := SidText(Owner);
    if not IsTrustedOwner(Sid) then
      FProblem := APath + ': owned by ' + Sid + ', not by an administrator';
  finally
    LocalFree(HLOCAL(Descriptor));
  end;
end;

{$ENDIF}
end.
