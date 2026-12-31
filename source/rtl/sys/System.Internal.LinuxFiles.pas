{
    The platform's addition to the run time library (not an FPC unit).

    Copying a file and reading the environment on Linux.
 **********************************************************************}
unit System.Internal.LinuxFiles;

{ What Windows does in one call and Linux does not have: CopyFile. For System.IOUtils and System.Internal.OsApi, which
  is below System.SysUtils: only System's types here, an error is the system's number (errno). }

{$mode unleashed}

interface

const
  { for open: a program that is started does not inherit the file }
  O_CLOEXEC = $80000;

/// Copies the content, the permissions and the time of the last change. With AOverwrite an existing file is written
/// over (it keeps its owner and permissions, as with cp), else it is an error. A copy that fails leaves nothing.
function LinuxCopyFile(const ASource, ATarget: RawByteString; AOverwrite: Boolean; out AError: Integer): Boolean;
/// Makes ATarget a link to the same place as the link ASource (the text of the link, also when nothing is there).
function LinuxCopyLink(const ASource, ATarget: RawByteString; out AError: Integer): Boolean;
/// The variable as it is now (also one set by setenv since the start, which fpGetEnv does not see); nil when there is none.
function LinuxGetEnv(AName: PAnsiChar): PAnsiChar; cdecl; external 'c' name 'getenv';

implementation

uses
  BaseUnix, UnixType;

type
  TTwoTimes = array[0..1] of TTimeSpec;

function futimens(AHandle: cint; const ATimes: TTwoTimes): cint; cdecl; external 'c' name 'futimens';

function OpenAgain(const APath: RawByteString; AFlags: cint; AMode: TMode = 0): cint;
begin
  repeat
    Result := fpOpen(PAnsiChar(APath), AFlags or O_CLOEXEC, AMode);
  until (Result <> -1) or (fpgeterrno <> ESysEINTR);
end;

function CopyContent(ASource, ATarget: cint): Boolean;
const
  BlockSize = 256 * 1024;
var
  Block: Pointer;
  Got, Put, Written: TSsize;
begin
  Result := False;
  GetMem(Block, BlockSize);
  try
    while True do
    begin
      repeat
        Got := fpRead(ASource, Block, BlockSize);
      until (Got <> -1) or (fpgeterrno <> ESysEINTR);
      if Got = 0 then
        Exit(True);
      if Got < 0 then
        Exit;
      Put := 0;
      while Put < Got do
      begin
        repeat
          Written := fpWrite(ATarget, PAnsiChar(Block) + Put, Got - Put);
        until (Written <> -1) or (fpgeterrno <> ESysEINTR);
        if Written < 0 then
          Exit;
        Inc(Put, Written);
      end;
    end;
  finally
    FreeMem(Block);
  end;
end;

function LinuxCopyFile(const ASource, ATarget: RawByteString; AOverwrite: Boolean; out AError: Integer): Boolean;
var
  Source, Target, Flags: cint;
  Info, TargetInfo: Stat;
  Times: TTwoTimes;
begin
  Result := False;
  AError := 0;
  Source := OpenAgain(ASource, O_RDONLY);
  if Source = -1 then
  begin
    AError := fpgeterrno;
    Exit;
  end;
  if (fpFStat(Source, Info) <> 0) or fpS_ISDIR(Info.st_mode) then
  begin
    AError := ESysEISDIR;
    fpClose(Source);
    Exit;
  end;
  { opened without emptying it: it may be the source under another name }
  Flags := O_WRONLY or O_CREAT;
  if not AOverwrite then
    Flags := Flags or O_EXCL;
  Target := OpenAgain(ATarget, Flags, Info.st_mode and &777);
  if Target = -1 then
  begin
    AError := fpgeterrno;
    fpClose(Source);
    Exit;
  end;
  if fpFStat(Target, TargetInfo) <> 0 then
    AError := fpgeterrno
  else if (TargetInfo.st_dev = Info.st_dev) and (TargetInfo.st_ino = Info.st_ino) then
  begin
    AError := ESysEINVAL;
    fpClose(Target);
    fpClose(Source);
    Exit;
  end;
  if (AError = 0) and fpS_ISREG(TargetInfo.st_mode) and (fpFTruncate(Target, 0) <> 0) then
    AError := fpgeterrno;
  if (AError = 0) and not CopyContent(Source, Target) then
    AError := fpgeterrno;
  if AError = 0 then
  begin
    Times[0].tv_sec := Info.st_atime;
    Times[0].tv_nsec := Info.st_atime_nsec;
    Times[1].tv_sec := Info.st_mtime;
    Times[1].tv_nsec := Info.st_mtime_nsec;
    { a file system may have no times to set: the copy is whole }
    futimens(Target, Times);
  end;
  { a full disk of the network can be said only now }
  if (fpClose(Target) <> 0) and (AError = 0) then
    AError := fpgeterrno;
  fpClose(Source);
  Result := AError = 0;
  if not Result and fpS_ISREG(TargetInfo.st_mode) then
    fpUnlink(PAnsiChar(ATarget));
end;

function LinuxCopyLink(const ASource, ATarget: RawByteString; out AError: Integer): Boolean;
var
  Text: array[0..4096] of AnsiChar;
  Count: TSsize;
begin
  AError := 0;
  Count := fpReadLink(PAnsiChar(ASource), @Text[0], High(Text));
  if Count >= 0 then
  begin
    Text[Count] := #0;
    if fpSymlink(@Text[0], PAnsiChar(ATarget)) = 0 then
      Exit(True);
  end;
  AError := fpgeterrno;
  Result := False;
end;

end.
