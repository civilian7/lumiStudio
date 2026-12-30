unit Setup.Common;

{
  Inno Setup
  Copyright (C) 1997-2026 Jordan Russell
  Portions by Martijn Laan
  For conditions of distribution and use, see LICENSE-InnoSetup.txt.

  Altered for lumi: of PathFunc.pas, Shared.CommonFunc.pas and SetupLdrAndSetup.InstFunc.pas what lumi's Setup needs,
  for 64-bit Windows 10 and later only (no WOW64 views and redirection), with hashing and reading of files added.
}

interface

{$REGION 'uses'}
uses
  Winapi.Windows, System.SysUtils, System.Classes;
{$ENDREGION}

const
  { winnt.h's DELETE, which is a routine's name in Pascal }
  DeleteAccess = $00010000;

type
  { what Setup tells the user: the text is a sentence of its own }
  ESetupError = class(Exception);

  THashBytes = array[0..31] of Byte;

{ ---- paths ---- }

function AddBackslash(const APath: string): string;
function RemoveBackslash(const APath: string): string;
{ two paths name the same file as Windows compares names (upper case by its table, no locale) }
function PathSame(const APath, AOther: string): Boolean;
function PathStartsWith(const APath, AStart: string): Boolean;
{ the path as a key: two that name the same file are the same }
function UpperPath(const APath: string): string;
{ the absolute path, '..' and '/' resolved }
function PathExpand(const APath: string): string;
function PathDir(const APath: string): string;
{ \\?\ in front, for a file whose path may be longer than 260 characters; LongPath('') = '' }
function LongPath(const APath: string): string;
{ without \\?\ }
function NormalPath(const APath: string): string;

{ ---- files ---- }

function FileThere(const AFileName: string): Boolean;
function DirThere(const ADir: string): Boolean;
function FileOrDirThere(const APath: string): Boolean;
function IsDirEmpty(const ADir: string): Boolean;
{ APath\is-XXXXXXXXXX + AExtension, not there yet }
function UniqueName(const APath, AExtension: string): string;
{ a new folder for the program's own files: elevated, only administrators may write into it }
function CreateTempDir(const AExtension: string): string;
function TempDir: string;
{ ADir with all in it; links are removed, not followed }
function DeleteTree(const ADir: string): Boolean;
{ the bytes of a file, ReadShared: others may have it open }
function ReadFileBytes(const AFileName: string): TBytes;
procedure WriteFileBytes(const AFileName: string; const ABytes: TBytes);
function HashOfFile(const AFileName: string; out AHash: THashBytes): Boolean;

{ ---- numbers ---- }

{ SHA-256 by Windows (bcrypt) }
function Sha256(const AData; ASize: NativeInt): THashBytes;
function SameHash(const AHash, AOther: THashBytes): Boolean;
function HashToHex(const AHash: THashBytes): string;
function HexToHash(const AText: string): THashBytes;
function BytesToHex(const ABytes: TBytes): string;
function HexToBytes(const AText: string): TBytes;
procedure RandomBytes(out ABuffer; ASize: Cardinal);
function RandomName(ALength: Integer): string;
function Crc32Of(const ABuffer; ASize: Cardinal): Integer;

{ ---- the command line ---- }

{ the program's parameters as Windows' programs read them: only quotes, no backslash rules }
function SetupParams: TArray<string>;
{ the parameters from the first one on, as they were written }
function CommandTail: string;
{ /NAME=value }
function SplitParam(const AParam: string; out AName, AValue: string): Boolean;
function QuotedParam(const AParam: string): string;

{ ---- the system ---- }

function SystemDir: string;
function ShellFolder(ACsidl: Integer): string;
function IsAdmin: Boolean;
function CurrentUserSid: string;
{ the file belongs to the administrators or to Windows }
function OwnedByAdmins(const AFileName: string): Boolean;
{ a routine of a DLL of System32, loaded when it is first asked for }
function SystemRoutine(const ADll, AName: string): Pointer;

{ ---- the registry (64-bit) ---- }

function RootName(ARoot: HKEY): string;
{ HKCU, HKLM, HKCR, HKU; 0 not one }
function RootOf(const AName: string): HKEY;
function RegReadText(ARoot: HKEY; const AKey, AName: string; out AValue: string): Boolean;
function RegReadRaw(ARoot: HKEY; const AKey, AName: string; out AType: DWORD; out AData: TBytes): Boolean;
function RegWriteRaw(ARoot: HKEY; const AKey, AName: string; AType: DWORD; const AData: TBytes): Longint;
function RegValueNames(ARoot: HKEY; const AKey: string): TArray<string>;
function RegKeyThere(ARoot: HKEY; const AKey: string): Boolean;
function InList(const AName: string; const AList: TArray<string>): Boolean;
function RegDeleteTreeOf(ARoot: HKEY; const AKey: string): Longint;
{ ERROR_DIR_NOT_EMPTY when it has values or keys }
function RegDeleteKeyIfEmpty(ARoot: HKEY; const AKey: string): Longint;
function RegDeleteValueOf(ARoot: HKEY; const AKey, AName: string): Longint;
function TextData(const AText: string): TBytes;
function DwordData(AValue: DWORD): TBytes;

implementation

{$REGION 'uses'}
uses
  System.Math, Winapi.ShlObj;
{$ENDREGION}

const
  bcrypt = 'bcrypt.dll';

{ ---- paths ---- }

function AddBackslash(const APath: string): string;
begin
  Result := if (APath = '') or APath.EndsWith('\') then APath else APath + '\';
end;

function RemoveBackslash(const APath: string): string;
begin
  Result := APath;
  while Result.EndsWith('\') and not ((Length(Result) = 3) and (Result[2] = ':')) do
    SetLength(Result, Length(Result) - 1);
end;

{ AIgnoreCase: 1 or 0; a BOOL's True is -1 here, which it refuses }
function CompareStringOrdinal(AFirst: PWideChar; AFirstLength: Integer; ASecond: PWideChar; ASecondLength: Integer;
  AIgnoreCase: Integer): Integer; stdcall; external kernel32;

function PathSame(const APath, AOther: string): Boolean;
begin
  Result := CompareStringOrdinal(PChar(APath), Length(APath), PChar(AOther), Length(AOther), 1) = 2;
end;

function PathStartsWith(const APath, AStart: string): Boolean;
begin
  Result := (Length(APath) >= Length(AStart)) and PathSame(Copy(APath, 1, Length(AStart)), AStart);
end;

function UpperPath(const APath: string): string;
begin
  Result := NormalPath(APath);
  UniqueString(Result);
  CharUpperBuff(PChar(Result), Length(Result));
end;

function PathExpand(const APath: string): string;
begin
  var Needed := GetFullPathName(PChar(APath), 0, nil, nil);
  if Needed = 0 then
    raise ESetupError.CreateFmt('GetFullPathName(%s): %s', [APath, SysErrorMessage(GetLastError)]);
  SetLength(Result, Needed);
  SetLength(Result, GetFullPathName(PChar(APath), Needed, PChar(Result), nil));
end;

function PathDir(const APath: string): string;
begin
  Result := RemoveBackslash(ExtractFilePath(APath));
end;

function LongPath(const APath: string): string;
begin
  if (APath = '') or APath.StartsWith('\\?\') then
    Result := APath
  else if APath.StartsWith('\\') then
    Result := '\\?\UNC\' + Copy(APath, 3, MaxInt)
  else
    Result := '\\?\' + APath;
end;

function NormalPath(const APath: string): string;
begin
  if APath.StartsWith('\\?\UNC\') then
    Result := '\\' + Copy(APath, 9, MaxInt)
  else if APath.StartsWith('\\?\') then
    Result := Copy(APath, 5, MaxInt)
  else
    Result := APath;
end;

{ ---- files ---- }

function FileThere(const AFileName: string): Boolean;
begin
  var Attributes := GetFileAttributes(PChar(LongPath(AFileName)));
  Result := (Attributes <> INVALID_FILE_ATTRIBUTES) and (Attributes and FILE_ATTRIBUTE_DIRECTORY = 0);
end;

function DirThere(const ADir: string): Boolean;
begin
  var Attributes := GetFileAttributes(PChar(LongPath(RemoveBackslash(ADir))));
  Result := (Attributes <> INVALID_FILE_ATTRIBUTES) and (Attributes and FILE_ATTRIBUTE_DIRECTORY <> 0);
end;

function FileOrDirThere(const APath: string): Boolean;
begin
  Result := GetFileAttributes(PChar(LongPath(RemoveBackslash(APath)))) <> INVALID_FILE_ATTRIBUTES;
end;

function IsDirEmpty(const ADir: string): Boolean;
var
  Found: TWin32FindData;
begin
  Result := True;
  var Handle := FindFirstFile(PChar(LongPath(AddBackslash(ADir)) + '*'), Found);
  if Handle = INVALID_HANDLE_VALUE then
    Exit(False);
  try
    repeat
      var Name: string := Found.cFileName;
      if (Name <> '.') and (Name <> '..') then
        Exit(False);
    until not FindNextFile(Handle, Found);
    Result := GetLastError = ERROR_NO_MORE_FILES;
  finally
    Winapi.Windows.FindClose(Handle);
  end;
end;

function UniqueName(const APath, AExtension: string): string;
begin
  { fifty names there already: the file system says of every name that it is there }
  for var I := 1 to 50 do
  begin
    Result := AddBackslash(APath) + 'is-' + RandomName(10) + AExtension;
    if not FileOrDirThere(Result) then
      Exit;
  end;
  raise ESetupError.CreateFmt('No free name in %s', [APath]);
end;

function GetTempPath2(ASize: DWORD; ABuffer: PWideChar): DWORD;
type
  TRoutine = function(ASize: DWORD; ABuffer: PWideChar): DWORD; stdcall;
begin
  { GetTempPath2 (Windows 11, updated 10): SYSTEM has a folder of its own }
  var Routine := GetProcAddress(GetModuleHandle(kernel32), 'GetTempPath2W');
  Result := if Routine <> nil then TRoutine(Routine)(ASize, ABuffer) else GetTempPathW(ASize, ABuffer);
end;

function TempDir: string;
var
  Buffer: array[0..MAX_PATH] of Char;
begin
  var Size := GetTempPath2(Length(Buffer), Buffer);
  if (Size = 0) or (Size >= Length(Buffer)) then
    raise ESetupError.Create('GetTempPath: ' + SysErrorMessage(GetLastError));
  Result := AddBackslash(PathExpand(Buffer));
  { a folder per logon session is deleted by Windows now and then, and wanted by all }
  if not DirThere(Result) then
    CreateDirectory(PChar(RemoveBackslash(Result)), nil);
end;

function ConvertStringSecurityDescriptorToSecurityDescriptorW(AText: PWideChar; ARevision: DWORD; out ADescriptor: Pointer;
  ASize: PDWORD): BOOL; stdcall; external advapi32;

function CreateTempDir(const AExtension: string): string;
begin
  { P: nothing inherited. An elevated Setup runs what it unpacks here: the user's own programs, not elevated, may read
    it and not change it }
  var Elevated := IsAdmin;
  var Rights := 'D:PAI(A;OICI;' + (if Elevated then 'FRFX' else 'FA') + ';;;' + CurrentUserSid + ')' +
    '(A;OICI;FA;;;BA)(A;OICI;FA;;;SY)';
  var Attributes := Default(TSecurityAttributes);
  Attributes.nLength := SizeOf(Attributes);
  var Descriptor: Pointer;
  if not ConvertStringSecurityDescriptorToSecurityDescriptorW(PChar(Rights), 1, Descriptor, nil) then
    RaiseLastOSError;
  try
    Attributes.lpSecurityDescriptor := Descriptor;
    Result := UniqueName(TempDir, AExtension);
    if not CreateDirectory(PChar(Result), @Attributes) then
      raise ESetupError.CreateFmt('%s: %s', [Result, SysErrorMessage(GetLastError)]);
  finally
    LocalFree(HLOCAL(Descriptor));
  end;
end;

function DeleteTree(const ADir: string): Boolean;
var
  Found: TWin32FindData;
begin
  Result := True;
  var Handle := FindFirstFile(PChar(LongPath(AddBackslash(ADir)) + '*'), Found);
  if Handle <> INVALID_HANDLE_VALUE then
  try
    repeat
      var Name: string := Found.cFileName;
      if (Name = '.') or (Name = '..') then
        Continue;
      var Path := AddBackslash(ADir) + Name;
      if Found.dwFileAttributes and FILE_ATTRIBUTE_READONLY <> 0 then
        SetFileAttributes(PChar(LongPath(Path)), Found.dwFileAttributes and not FILE_ATTRIBUTE_READONLY);
      if Found.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY = 0 then
        Result := Winapi.Windows.DeleteFile(PChar(LongPath(Path))) and Result
      else if Found.dwFileAttributes and FILE_ATTRIBUTE_REPARSE_POINT <> 0 then
        Result := RemoveDirectory(PChar(LongPath(Path))) and Result
      else
        Result := DeleteTree(Path) and Result;
    until not FindNextFile(Handle, Found);
  finally
    Winapi.Windows.FindClose(Handle);
  end;
  Result := RemoveDirectory(PChar(LongPath(RemoveBackslash(ADir)))) and Result;
end;

function ReadFileBytes(const AFileName: string): TBytes;
begin
  var Stream := autofree TFileStream.Create(LongPath(AFileName), fmOpenRead or fmShareDenyNone);
  SetLength(Result, Stream.Size);
  if Length(Result) > 0 then
    Stream.ReadBuffer(Result[0], Length(Result));
end;

procedure WriteFileBytes(const AFileName: string; const ABytes: TBytes);
begin
  var Stream := autofree TFileStream.Create(LongPath(AFileName), fmCreate);
  if Length(ABytes) > 0 then
    Stream.WriteBuffer(ABytes[0], Length(ABytes));
end;

{ ---- numbers ---- }

const
  { BCryptHash's pseudo handle: SHA-256, no object to open and close (Windows 10) }
  Sha256Algorithm = $00000041;

function SystemRoutine(const ADll, AName: string): Pointer;
begin
  var Module := GetModuleHandle(PChar(ADll));
  if Module = 0 then
    Module := LoadLibraryEx(PChar(ADll), 0, LOAD_LIBRARY_SEARCH_SYSTEM32);
  if Module = 0 then
    raise ESetupError.CreateFmt('%s: %s', [ADll, SysErrorMessage(GetLastError)]);
  Result := GetProcAddress(Module, PChar(AName));
  if Result = nil then
    raise ESetupError.CreateFmt('%s: %s not found', [ADll, AName]);
end;

type
  TBCryptHash = function(AAlgorithm: THandle; ASecret: Pointer; ASecretSize: ULONG; AInput: Pointer; AInputSize: ULONG;
    AOutput: Pointer; AOutputSize: ULONG): Integer; stdcall;
  TBCryptGenRandom = function(AAlgorithm: THandle; ABuffer: Pointer; ASize, AFlags: ULONG): Integer; stdcall;

var
  HashRoutine: TBCryptHash;
  RandomRoutine: TBCryptGenRandom;

function Sha256(const AData; ASize: NativeInt): THashBytes;
begin
  if (ASize < 0) or (ASize > High(ULONG)) then
    raise ESetupError.Create('Sha256: size');
  if not Assigned(HashRoutine) then
    HashRoutine := TBCryptHash(SystemRoutine(bcrypt, 'BCryptHash'));
  var Status := HashRoutine(Sha256Algorithm, nil, 0, @AData, ULONG(ASize), @Result, SizeOf(Result));
  if Status <> 0 then
    raise ESetupError.CreateFmt('BCryptHash: $%.8x', [Status]);
end;

function HashOfFile(const AFileName: string; out AHash: THashBytes): Boolean;
begin
  try
    var Bytes := ReadFileBytes(AFileName);
    AHash := Sha256(Pointer(Bytes)^, Length(Bytes));
    Result := True;
  except
    Result := False;
  end;
end;

function SameHash(const AHash, AOther: THashBytes): Boolean;
begin
  Result := CompareMem(@AHash, @AOther, SizeOf(AHash));
end;

function BytesToHex(const ABytes: TBytes): string;
const
  Digits: array[0..15] of Char = '0123456789abcdef';
begin
  SetLength(Result, Length(ABytes) * 2);
  for var I := 0 to High(ABytes) do
  begin
    Result[I * 2 + 1] := Digits[ABytes[I] shr 4];
    Result[I * 2 + 2] := Digits[ABytes[I] and 15];
  end;
end;

function HexToBytes(const AText: string): TBytes;
begin
  if Odd(Length(AText)) then
    raise ESetupError.Create('hex: odd length');
  SetLength(Result, Length(AText) div 2);
  for var I := 0 to High(Result) do
    Result[I] := StrToInt('$' + AText[I * 2 + 1] + AText[I * 2 + 2]);
end;

function HashToHex(const AHash: THashBytes): string;
begin
  var Bytes: TBytes;
  SetLength(Bytes, SizeOf(AHash));
  Move(AHash, Bytes[0], SizeOf(AHash));
  Result := BytesToHex(Bytes);
end;

function HexToHash(const AText: string): THashBytes;
begin
  var Bytes := HexToBytes(AText);
  if Length(Bytes) <> SizeOf(Result) then
    raise ESetupError.Create('SHA-256: length');
  Move(Bytes[0], Result, SizeOf(Result));
end;

procedure RandomBytes(out ABuffer; ASize: Cardinal);
const
  UseSystemPreferredRng = 2;
begin
  if not Assigned(RandomRoutine) then
    RandomRoutine := TBCryptGenRandom(SystemRoutine(bcrypt, 'BCryptGenRandom'));
  var Status := RandomRoutine(0, @ABuffer, ASize, UseSystemPreferredRng);
  if Status <> 0 then
    raise ESetupError.CreateFmt('BCryptGenRandom: $%.8x', [Status]);
end;

function RandomName(ALength: Integer): string;
const
  Letters: array[0..31] of Char = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
var
  Bytes: array[0..63] of Byte;
begin
  ALength := Min(ALength, Length(Bytes));
  RandomBytes(Bytes, SizeOf(Bytes));
  SetLength(Result, ALength);
  for var I := 1 to ALength do
    Result[I] := Letters[Bytes[I - 1] and 31];
end;

var
  CrcTable: array[Byte] of Cardinal;

function Crc32Of(const ABuffer; ASize: Cardinal): Integer;
begin
  if CrcTable[1] = 0 then
    for var I := 0 to 255 do
    begin
      var Value := Cardinal(I);
      for var J := 0 to 7 do
        Value := if Odd(Value) then (Value shr 1) xor $EDB88320 else Value shr 1;
      CrcTable[I] := Value;
    end;
  var Crc: Cardinal := $FFFFFFFF;
  var P := PByte(@ABuffer);
  for var I := 1 to Int64(ASize) do
  begin
    Crc := CrcTable[Byte(Crc) xor P^] xor (Crc shr 8);
    Inc(P);
  end;
  Result := Integer(not Crc);
end;

{ ---- the command line ---- }

function TakeParam(var P: PChar): string;
begin
  Result := '';
  var InQuotes := False;
  while (P^ <> #0) and ((P^ > ' ') or InQuotes) do
  begin
    if P^ = '"' then
      InQuotes := not InQuotes
    else
      Result := Result + P^;
    Inc(P);
  end;
  while (P^ <> #0) and (P^ <= ' ') do
    Inc(P);
end;

function CommandTail: string;
begin
  var P: PChar := GetCommandLine;
  TakeParam(P);
  Result := P;
end;

function SetupParams: TArray<string>;
begin
  Result := nil;
  var P: PChar := GetCommandLine;
  TakeParam(P);
  while P^ <> #0 do
    Result := Result + [TakeParam(P)];
end;

function SplitParam(const AParam: string; out AName, AValue: string): Boolean;
begin
  AName := '';
  AValue := '';
  Result := (Length(AParam) > 1) and (AParam[1] = '/');
  if not Result then
    Exit;
  var Equal := Pos('=', AParam);
  if Equal = 0 then
    AName := UpperCase(Copy(AParam, 2, MaxInt))
  else
  begin
    AName := UpperCase(Copy(AParam, 2, Equal - 2));
    AValue := Copy(AParam, Equal + 1, MaxInt);
  end;
end;

function QuotedParam(const AParam: string): string;
begin
  Result := '"' + AParam + '"';
end;

{ ---- the system ---- }

function SystemDir: string;
var
  Buffer: array[0..MAX_PATH] of Char;
begin
  SetString(Result, Buffer, GetSystemDirectory(Buffer, Length(Buffer)));
end;

function ShellFolder(ACsidl: Integer): string;
var
  Buffer: array[0..MAX_PATH] of Char;
begin
  FillChar(Buffer, SizeOf(Buffer), 0);
  if SHGetFolderPath(0, ACsidl, 0, 0, Buffer) = S_OK then
    Result := Buffer
  else
    Result := '';
end;

function CheckTokenMembership(AToken: THandle; ASid: Pointer; var AIsMember: BOOL): BOOL; stdcall; external advapi32;
function CreateWellKnownSid(AType: Integer; ADomain, ASid: Pointer; var ASize: DWORD): BOOL; stdcall; external advapi32;
function ConvertSidToStringSidW(ASid: Pointer; out AText: PWideChar): BOOL; stdcall; external advapi32;

function IsAdmin: Boolean;
const
  WinBuiltinAdministratorsSid = 26;
var
  Sid: array[0..67] of Byte;
begin
  var Size := DWORD(SizeOf(Sid));
  var IsMember: BOOL := False;
  Result := CreateWellKnownSid(WinBuiltinAdministratorsSid, nil, @Sid, Size) and CheckTokenMembership(0, @Sid, IsMember) and
    IsMember;
end;

function CurrentUserSid: string;
var
  { a SID_AND_ATTRIBUTES, the SID behind it }
  Buffer: array[0..63] of UInt64;
begin
  { owner rights, should the token not be read }
  Result := 'OW';
  var Token: THandle;
  if not OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, Token) then
    Exit;
  try
    var Size: DWORD;
    var Text: PWideChar;
    if GetTokenInformation(Token, TokenUser, @Buffer, SizeOf(Buffer), Size) and
      ConvertSidToStringSidW(PPointer(@Buffer)^, Text) then
    begin
      Result := Text;
      LocalFree(HLOCAL(Text));
    end;
  finally
    CloseHandle(Token);
  end;
end;

function OwnedByAdmins(const AFileName: string): Boolean;
var
  Buffer: array[0..127] of UInt64;
begin
  Result := False;
  var Needed: DWORD;
  if not GetFileSecurity(PChar(LongPath(AFileName)), OWNER_SECURITY_INFORMATION, @Buffer, SizeOf(Buffer), Needed) then
    Exit;
  var Owner: Pointer := nil;
  var Defaulted: BOOL;
  if not GetSecurityDescriptorOwner(@Buffer, Owner, Defaulted) or (Owner = nil) then
    Exit;
  var Text: PWideChar;
  if ConvertSidToStringSidW(Owner, Text) then
  begin
    Result := (string(Text) = 'S-1-5-32-544') or (string(Text) = 'S-1-5-18');
    LocalFree(HLOCAL(Text));
  end;
end;

{ ---- the registry ---- }

function RootName(ARoot: HKEY): string;
begin
  case Cardinal(ARoot) of
    Cardinal(HKEY_CLASSES_ROOT): Result := 'HKCR';
    Cardinal(HKEY_CURRENT_USER): Result := 'HKCU';
    Cardinal(HKEY_LOCAL_MACHINE): Result := 'HKLM';
    Cardinal(HKEY_USERS): Result := 'HKU';
  else
    Result := Format('$%x', [Cardinal(ARoot)]);
  end;
end;

function RootOf(const AName: string): HKEY;
begin
  if SameText(AName, 'HKCU') then
    Result := HKEY_CURRENT_USER
  else if SameText(AName, 'HKLM') then
    Result := HKEY_LOCAL_MACHINE
  else if SameText(AName, 'HKCR') then
    Result := HKEY_CLASSES_ROOT
  else if SameText(AName, 'HKU') then
    Result := HKEY_USERS
  else
    Result := 0;
end;

function RegReadRaw(ARoot: HKEY; const AKey, AName: string; out AType: DWORD; out AData: TBytes): Boolean;
begin
  AData := nil;
  AType := 0;
  Result := False;
  var Key: HKEY;
  if RegOpenKeyEx(ARoot, PChar(AKey), 0, KEY_QUERY_VALUE, Key) <> ERROR_SUCCESS then
    Exit;
  try
    var Size: DWORD := 0;
    if RegQueryValueEx(Key, PChar(AName), nil, @AType, nil, @Size) <> ERROR_SUCCESS then
      Exit;
    SetLength(AData, Size);
    Result := (Size = 0) or (RegQueryValueEx(Key, PChar(AName), nil, @AType, @AData[0], @Size) = ERROR_SUCCESS);
    SetLength(AData, Size);
  finally
    RegCloseKey(Key);
  end;
end;

function RegReadText(ARoot: HKEY; const AKey, AName: string; out AValue: string): Boolean;
begin
  AValue := '';
  var Kind: DWORD;
  var Data: TBytes;
  Result := RegReadRaw(ARoot, AKey, AName, Kind, Data) and (Kind in [REG_SZ, REG_EXPAND_SZ]);
  if not Result or (Length(Data) < 2) then
    Exit;
  SetString(AValue, PChar(@Data[0]), Length(Data) div 2);
  var Terminator := Pos(#0, AValue);
  if Terminator > 0 then
    SetLength(AValue, Terminator - 1);
end;

function RegWriteRaw(ARoot: HKEY; const AKey, AName: string; AType: DWORD; const AData: TBytes): Longint;
begin
  var Key: HKEY;
  Result := RegCreateKeyEx(ARoot, PChar(AKey), 0, nil, 0, KEY_SET_VALUE, nil, Key, nil);
  if Result <> ERROR_SUCCESS then
    Exit;
  Result := RegSetValueEx(Key, PChar(AName), 0, AType, Pointer(AData), Length(AData));
  RegCloseKey(Key);
end;

function RegValueNames(ARoot: HKEY; const AKey: string): TArray<string>;
var
  Name: array[0..16383] of Char;
begin
  Result := nil;
  var Key: HKEY;
  if RegOpenKeyEx(ARoot, PChar(AKey), 0, KEY_QUERY_VALUE, Key) <> ERROR_SUCCESS then
    Exit;
  var Size: DWORD := Length(Name);
  while RegEnumValue(Key, Length(Result), Name, Size, nil, nil, nil, nil) = ERROR_SUCCESS do
  begin
    Result := Result + [string(PChar(@Name[0]))];
    Size := Length(Name);
  end;
  RegCloseKey(Key);
end;

function RegKeyThere(ARoot: HKEY; const AKey: string): Boolean;
begin
  var Key: HKEY;
  Result := RegOpenKeyEx(ARoot, PChar(AKey), 0, KEY_QUERY_VALUE, Key) = ERROR_SUCCESS;
  if Result then
    RegCloseKey(Key);
end;

function InList(const AName: string; const AList: TArray<string>): Boolean;
begin
  Result := False;
  for var Item in AList do
    if SameText(Item, AName) then
      Exit(True);
end;

function RegDeleteTreeOf(ARoot: HKEY; const AKey: string): Longint;
var
  Name: array[0..255] of Char;
begin
  { never a root itself }
  if AKey = '' then
    Exit(ERROR_INVALID_PARAMETER);
  var Key: HKEY;
  if RegOpenKeyEx(ARoot, PChar(AKey), 0, KEY_ENUMERATE_SUB_KEYS, Key) = ERROR_SUCCESS then
  try
    var Index: DWORD := 0;
    while True do
    begin
      var Size: DWORD := Length(Name);
      if RegEnumKeyEx(Key, Index, Name, Size, nil, nil, nil, nil) <> ERROR_SUCCESS then
        Break;
      if RegDeleteTreeOf(Key, Name) <> ERROR_SUCCESS then
        Inc(Index);
    end;
  finally
    RegCloseKey(Key);
  end;
  Result := RegDeleteKey(ARoot, PChar(AKey));
end;

function RegDeleteKeyIfEmpty(ARoot: HKEY; const AKey: string): Longint;
begin
  if AKey = '' then
    Exit(ERROR_INVALID_PARAMETER);
  var Key: HKEY;
  Result := RegOpenKeyEx(ARoot, PChar(AKey), 0, KEY_QUERY_VALUE, Key);
  if Result <> ERROR_SUCCESS then
    Exit;
  var SubKeys, Values: DWORD;
  Result := RegQueryInfoKey(Key, nil, nil, nil, @SubKeys, nil, nil, @Values, nil, nil, nil, nil);
  RegCloseKey(Key);
  if Result <> ERROR_SUCCESS then
    Exit;
  Result := if SubKeys + Values = 0 then RegDeleteKey(ARoot, PChar(AKey)) else ERROR_DIR_NOT_EMPTY;
end;

function RegDeleteValueOf(ARoot: HKEY; const AKey, AName: string): Longint;
begin
  var Key: HKEY;
  Result := RegOpenKeyEx(ARoot, PChar(AKey), 0, KEY_SET_VALUE, Key);
  if Result <> ERROR_SUCCESS then
    Exit;
  Result := RegDeleteValue(Key, PChar(AName));
  RegCloseKey(Key);
end;

function TextData(const AText: string): TBytes;
begin
  SetLength(Result, (Length(AText) + 1) * SizeOf(Char));
  Move(PChar(AText)^, Result[0], Length(Result));
end;

function DwordData(AValue: DWORD): TBytes;
begin
  SetLength(Result, SizeOf(AValue));
  Move(AValue, Result[0], SizeOf(AValue));
end;

end.
