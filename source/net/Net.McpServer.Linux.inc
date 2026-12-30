{ Standard input and output of the MCP server on Linux: the calls RunStdio makes on Windows, over the descriptors 0, 1
  and 2. }

const
  STD_INPUT_HANDLE = 0;
  STD_OUTPUT_HANDLE = 1;
  STD_ERROR_HANDLE = 2;
  INVALID_HANDLE_VALUE = THandle(-1);
  F_DUPFD_CLOEXEC = 1030;

{ INVALID_HANDLE_VALUE: the program was started without it. (0 is a descriptor here, and "none" on Windows) }
function GetStdHandle(ADescriptor: Integer): THandle;
begin
  Result := if fpFcntl(ADescriptor, F_GETFD) < 0 then INVALID_HANDLE_VALUE else ADescriptor;
end;

function ReadFile(AFile: THandle; ABuffer: Pointer; ASize: DWORD; ARead: PDWORD; AOverlapped: Pointer): Boolean;
begin
  var Count: TSsize;
  repeat
    Count := fpRead(AFile, ABuffer, ASize);
  until (Count >= 0) or (fpgeterrno <> ESysEINTR);
  Result := Count >= 0;
  ARead^ := if Result then DWORD(Count) else 0;
end;

{ a pipe nobody reads any more is a False here and not the signal that ends the program }
function WriteFile(AFile: THandle; ABuffer: Pointer; ASize: DWORD; AWritten: PDWORD; AOverlapped: Pointer): Boolean;
begin
  var Count := WriteQuietly(AFile, ABuffer, ASize);
  Result := Count >= 0;
  AWritten^ := if Result then DWORD(Count) else 0;
end;

{ standard output under a number of its own, closed in the programs started; 1 is standard error from then on }
function AsideOutput: THandle;
begin
  Flush(Output);
  Result := fpFcntl(STD_OUTPUT_HANDLE, F_DUPFD_CLOEXEC, 3);
  if Result < 0 then
    raise EMcpError.CreateFmt('standard output: %s', [SysErrorMessage(fpgeterrno)]);
  if fpDup2(STD_ERROR_HANDLE, STD_OUTPUT_HANDLE) < 0 then
  begin
    { no standard error: what is written goes nowhere }
    var Nowhere := fpOpen('/dev/null', O_WRONLY);
    fpDup2(Nowhere, STD_OUTPUT_HANDLE);
    fpClose(Nowhere);
  end;
end;

procedure RestoreOutput(AAside: THandle);
begin
  fpDup2(AAside, STD_OUTPUT_HANDLE);
  fpClose(AAside);
end;
