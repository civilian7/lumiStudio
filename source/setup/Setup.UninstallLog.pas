unit Setup.UninstallLog;

{
  Inno Setup
  Copyright (C) 1997-2026 Jordan Russell
  Portions by Martijn Laan
  For conditions of distribution and use, see LICENSE-InnoSetup.txt.

  Altered for lumi: Setup.UninstallLog.pas. The file (unins000.dat) stays Inno Setup's, byte for byte in its format, so
  that lumi's Setup goes on with an installation Inno Setup made, and the other way round. Changed: 64-bit logs only;
  a record that is there already is not added again; no DLL registration, fonts, GAC and [Code] (nothing lumi's Setup
  makes; what an Inno-made log has of them is told in the log and left); files are deleted under their names alone. New:
  records of lumi's own (utUserDefined), an entry of PATH and a file type (Setup.Extras). }

interface

{$REGION 'uses'}
uses
  Winapi.Windows, System.SysUtils, System.Generics.Collections;
{$ENDREGION}

const
  HighestSupportedHeaderVersion = 1055;

  utUserDefined          = $01;
  utStartInstall         = $10;
  utEndInstall           = $11;
  utCompiledCode         = $20;
  utRun                  = $80;
  utDeleteDirOrFiles     = $81;
  utDeleteFile           = $82;
  utDeleteGroupOrItem    = $83;
  utIniDeleteEntry       = $84;
  utIniDeleteSection     = $85;
  utRegDeleteEntireKey   = $86;
  utRegClearValue        = $87;
  utRegDeleteKeyIfEmpty  = $88;
  utRegDeleteValue       = $89;
  utDecrementSharedCount = $8A;
  utRefreshFileAssoc     = $8B;
  utMutexCheck           = $8C;

  utRun_NoWait = 1;
  utRun_WaitUntilIdle = 2;
  utRun_ShellExec = 4;
  utRun_RunMinimized = 8;
  utRun_RunMaximized = 16;
  utRun_SkipIfDoesntExist = 32;
  utRun_RunHidden = 64;
  utRun_Is64Bit = 256;
  utDeleteFile_ExistedBeforeInstall = 1;
  utDeleteFile_IsFont = 4;
  utDeleteFile_SharedFile = 8;
  utDeleteFile_RegisteredServer = 16;
  utDeleteFile_CallChangeNotify = 32;
  utDeleteFile_RegisteredTypeLib = 64;
  utDeleteFile_RemoveReadOnly = 256;
  utDeleteFile_Is64Bit = 2048;
  utDeleteFile_GacInstalled = 4096;
  utDeleteDirOrFiles_IsDir = 2;
  utDeleteDirOrFiles_DeleteFiles = 4;
  utDeleteDirOrFiles_DeleteSubdirsAlso = 8;
  utDeleteDirOrFiles_CallChangeNotify = 16;
  utDeleteDirOrFiles_Is64Bit = 32;
  utIniDeleteSection_OnlyIfEmpty = 1;
  utReg_KeyHandleMask = $80FFFFFF;
  utReg_64BitKey = $01000000;

  { the header's flags }
  ufAdminInstalled = $01;
  ufDontCheckRecCRCs = $02;
  ufChangesEnvironment = $10;
  ufWin64 = $20;
  ufAdminInstallMode = $80;

type
  TUninstallRec = record
    Typ: Word;
    ExtraData: UInt32;
    { the strings, as they are in the file }
    Data: TBytes;
    function Texts: TArray<string>;
  end;

  TUninstallLog = class
  strict private
    FRecords: TList<TUninstallRec>;
    FKeys: TDictionary<string, Boolean>;
    { the files' paths, in upper case }
    FFiles: TDictionary<string, Boolean>;
    procedure Append(const ARecord: TUninstallRec);
    procedure RunEntry(const ARecord: TUninstallRec; var ADone: Boolean);
    function DeleteLoggedFile(const AFileName: string; AFlags: UInt32): Boolean;
    function DeleteLoggedDir(const ADir: string; ALater: Boolean): Boolean;
    procedure DeleteDirOrFiles(const APath: string; AFlags: UInt32);
    function UndoRecord(const ARecord: TUninstallRec): Boolean;
  private
    FLaterDirs: TArray<string>;
  public
    AppId, AppName: string;
    Version: Integer;
    Flags: UInt32;
    constructor Create;
    destructor Destroy; override;
    procedure Add(ATyp: Word; const AData: array of string; AExtraData: UInt32);
    procedure AddReg(ATyp: Word; ARoot: HKEY; const AData: array of string);
    { AFileName is among the files the log deletes }
    function HasFile(const AFileName: string): Boolean;
    { the files the log deletes }
    function LoggedFiles: TArray<string>;
    { AFileName is a 64-bit log of AAppId }
    class function IsLogOf(const AFileName, AAppId: string): Boolean; static;
    { raises ESetupError when it is damaged }
    procedure Load(const AFileName: string);
    procedure Save(const AFileName: string);
    { all undone, from the last to the first; ABeforeDirs: the log's own files deleted, then the folders that were not
      empty are tried again. False: something is left }
    function PerformUninstall(const ABeforeDirs: TProc; const AProgress: TProc<Integer, Integer>): Boolean;
    property Records: TList<TUninstallRec> read FRecords;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math, System.Character, Setup.Common, Setup.Log, Setup.Shell, Setup.Extras, Setup.Texts;
{$ENDREGION}

type
  TLogHeader = packed record
    Id: array[0..63] of AnsiChar;
    AppId: array[0..127] of AnsiChar;
    AppName: array[0..127] of AnsiChar;
    Version, RecordCount: Integer;
    EndOffset: UInt32;
    Flags: UInt32;
    Reserved: array[0..26] of Integer;
    Crc: Integer;
  end;
  TBlockHeader = packed record
    Size, NotSize: Cardinal;
    Crc: Integer;
  end;
  TRecordHeader = packed record
    Typ: Word;
    ExtraData: UInt32;
    DataSize: Cardinal;
  end;

const
  LogId: array[0..63] of AnsiChar = 'Inno Setup Uninstall Log (b) 64-bit';
  BlockSize = 4096;

function WritePrivateProfileStringW(ASection, AKey, AValue, AFileName: PWideChar): BOOL; stdcall; external kernel32;
function GetPrivateProfileSectionW(ASection, ABuffer: PWideChar; ASize: DWORD; AFileName: PWideChar): DWORD; stdcall;
  external kernel32;

{ ---- strings ---- }

{ #1 and UTF-8 when it is not all ASCII, cut to fit }
procedure WriteHeaderText(var ATarget: array of AnsiChar; const AText: string);
begin
  FillChar(ATarget, Length(ATarget), 0);
  var IsAscii := True;
  for var Letter in AText do
    IsAscii := IsAscii and (Ord(Letter) <= 126);
  var Text := AText;
  var Bytes := TEncoding.UTF8.GetBytes(Text);
  var Room := Length(ATarget) - 1 - Ord(not IsAscii);
  while Length(Bytes) > Room do
  begin
    SetLength(Text, Length(Text) - 1);
    if (Text <> '') and Text[Length(Text)].IsHighSurrogate then
      SetLength(Text, Length(Text) - 1);
    Bytes := TEncoding.UTF8.GetBytes(Text);
  end;
  if not IsAscii then
    ATarget[0] := #1;
  if Length(Bytes) > 0 then
    Move(Bytes[0], ATarget[Ord(not IsAscii)], Length(Bytes));
end;

function ReadHeaderText(const ASource: array of AnsiChar): string;
begin
  var Start := Ord(ASource[0] = #1);
  var Bytes: TBytes := nil;
  for var I := Start to High(ASource) do
  begin
    if ASource[I] = #0 then
      Break;
    Bytes := Bytes + [Ord(ASource[I])];
  end;
  Result := if Start = 1 then TEncoding.UTF8.GetString(Bytes) else TEncoding.Default.GetString(Bytes);
end;

function EncodeTexts(const AData: array of string): TBytes;
begin
  Result := nil;
  var Size := 1;
  for var Text in AData do
    Inc(Size, 5 + Length(Text) * 2);
  SetLength(Result, Size);
  var At := 0;
  for var Text in AData do
  begin
    var Bytes := Length(Text) * 2;
    Result[At] := $FE;
    PInteger(@Result[At + 1])^ := -Bytes;
    if Bytes > 0 then
      Move(PChar(Text)^, Result[At + 5], Bytes);
    Inc(At, 5 + Bytes);
  end;
  Result[At] := $FF;
end;

function TUninstallRec.Texts: TArray<string>;
begin
  Result := nil;
  var At := 0;
  while At < Length(Data) do
  begin
    var Size: Integer := Data[At];
    Inc(At);
    if Size = $FF then
      Break;
    if Size = $FD then
    begin
      if At + 2 > Length(Data) then
        Break;
      Size := PWord(@Data[At])^;
      Inc(At, 2);
    end
    else if Size = $FE then
    begin
      if At + 4 > Length(Data) then
        Break;
      Size := PInteger(@Data[At])^;
      Inc(At, 4);
    end;
    var Text := '';
    if Abs(Int64(Size)) > Length(Data) - At then
      Break;
    if Size < 0 then
    begin
      Size := -Size;
      SetString(Text, PChar(@Data[At]), Size div 2);
    end
    else if Size > 0 then
      Text := TEncoding.Default.GetString(Data, At, Size);
    Inc(At, Size);
    Result := Result + [Text];
  end;
end;

{ ---- the list ---- }

constructor TUninstallLog.Create;
begin
  FRecords := TList<TUninstallRec>.Create;
  FKeys := TDictionary<string, Boolean>.Create;
  FFiles := TDictionary<string, Boolean>.Create;
end;

destructor TUninstallLog.Destroy;
begin
  FFiles.Free;
  FKeys.Free;
  FRecords.Free;
  inherited;
end;

{ all of a record, to find one that is there already }
function KeyOf(const ARecord: TUninstallRec): string;
begin
  Result := Format('%x %x ', [ARecord.Typ, ARecord.ExtraData]);
  for var Text in ARecord.Texts do
    Result := Result + Text + #0;
end;

procedure TUninstallLog.Append(const ARecord: TUninstallRec);
begin
  FRecords.Add(ARecord);
  FKeys.AddOrSetValue(KeyOf(ARecord), True);
  if ARecord.Typ <> utDeleteFile then
    Exit;
  var Texts := ARecord.Texts;
  if Length(Texts) > 0 then
    FFiles.AddOrSetValue(UpperPath(Texts[0]), True);
end;

procedure TUninstallLog.Add(ATyp: Word; const AData: array of string; AExtraData: UInt32);
begin
  var Item: TUninstallRec;
  Item.Typ := ATyp;
  Item.ExtraData := AExtraData;
  Item.Data := EncodeTexts(AData);
  if not FKeys.ContainsKey(KeyOf(Item)) then
    Append(Item);
end;

procedure TUninstallLog.AddReg(ATyp: Word; ARoot: HKEY; const AData: array of string);
begin
  Add(ATyp, AData, (UInt32(ARoot) and utReg_KeyHandleMask) or utReg_64BitKey);
end;

function TUninstallLog.HasFile(const AFileName: string): Boolean;
begin
  Result := FFiles.ContainsKey(UpperPath(AFileName));
end;

function TUninstallLog.LoggedFiles: TArray<string>;
begin
  SetLength(Result, FRecords.Count);
  var Count := 0;
  for var Item in FRecords do
    if Item.Typ = utDeleteFile then
    begin
      var Texts := Item.Texts;
      if Length(Texts) = 0 then
        Continue;
      Result[Count] := NormalPath(Texts[0]);
      Inc(Count);
    end;
  SetLength(Result, Count);
end;

{ ---- the file ---- }

function ReadHeader(const ABytes: TBytes; out AHeader: TLogHeader): Boolean;
begin
  Result := Length(ABytes) >= SizeOf(AHeader);
  if not Result then
    Exit;
  Move(ABytes[0], AHeader, SizeOf(AHeader));
  Result := (AHeader.Crc = Crc32Of(AHeader, SizeOf(AHeader) - SizeOf(AHeader.Crc))) and
    CompareMem(@AHeader.Id, @LogId, SizeOf(LogId));
end;

class function TUninstallLog.IsLogOf(const AFileName, AAppId: string): Boolean;
begin
  var Header: TLogHeader;
  try
    Result := ReadHeader(ReadFileBytes(AFileName), Header) and (Header.Version <= HighestSupportedHeaderVersion) and
      SameText(ReadHeaderText(Header.AppId), Copy(AAppId, 1, 127));
  except
    Result := False;
  end;
end;

procedure TUninstallLog.Load(const AFileName: string);

  procedure Corrupt;
  begin
    raise ESetupError.CreateFmt(SetupText(txLogDamaged), [AFileName]);
  end;

begin
  FRecords.Clear;
  FKeys.Clear;
  FFiles.Clear;
  var Bytes := ReadFileBytes(AFileName);
  var Header: TLogHeader;
  if not ReadHeader(Bytes, Header) or (Header.Version > HighestSupportedHeaderVersion) or (Header.EndOffset > Length(Bytes)) or
    (Header.RecordCount < 0) then
    Corrupt;
  AppId := ReadHeaderText(Header.AppId);
  AppName := ReadHeaderText(Header.AppName);
  Flags := Header.Flags;
  Version := Header.Version;
  { the blocks' contents one after the other }
  var Text: TBytes;
  SetLength(Text, Header.EndOffset);
  var TextSize := 0;
  var At: Int64 := SizeOf(Header);
  while At < Header.EndOffset do
  begin
    var Block: TBlockHeader;
    if At + SizeOf(Block) > Header.EndOffset then
      Corrupt;
    Move(Bytes[At], Block, SizeOf(Block));
    Inc(At, SizeOf(Block));
    if (Block.Size <> not Block.NotSize) or (Block.Size > BlockSize) or (At + Block.Size > Header.EndOffset) then
      Corrupt;
    if (Block.Size > 0) then
    begin
      if (Flags and ufDontCheckRecCRCs = 0) and (Block.Crc <> Crc32Of(Bytes[At], Block.Size)) then
        Corrupt;
      Move(Bytes[At], Text[TextSize], Block.Size);
    end;
    Inc(At, Block.Size);
    Inc(TextSize, Block.Size);
  end;
  At := 0;
  if Int64(Header.RecordCount) * SizeOf(TRecordHeader) > TextSize then
    Corrupt;
  for var I := 0 to Header.RecordCount - 1 do
  begin
    var Head: TRecordHeader;
    if At + SizeOf(Head) > TextSize then
      Corrupt;
    Move(Text[At], Head, SizeOf(Head));
    Inc(At, SizeOf(Head));
    if At + Head.DataSize > TextSize then
      Corrupt;
    var Item: TUninstallRec;
    Item.Typ := Head.Typ;
    Item.ExtraData := Head.ExtraData;
    Item.Data := Copy(Text, At, Head.DataSize);
    Append(Item);
    Inc(At, Head.DataSize);
  end;
end;

procedure TUninstallLog.Save(const AFileName: string);
begin
  var Size := 0;
  for var Item in FRecords do
    Inc(Size, SizeOf(TRecordHeader) + Length(Item.Data));
  var Text: TBytes;
  SetLength(Text, Size);
  var At := 0;
  for var Item in FRecords do
  begin
    var Head: TRecordHeader;
    Head.Typ := Item.Typ;
    Head.ExtraData := Item.ExtraData;
    Head.DataSize := Length(Item.Data);
    Move(Head, Text[At], SizeOf(Head));
    Inc(At, SizeOf(Head));
    if Length(Item.Data) > 0 then
      Move(Item.Data[0], Text[At], Length(Item.Data));
    Inc(At, Length(Item.Data));
  end;
  var Bytes: TBytes;
  SetLength(Bytes, SizeOf(TLogHeader) + Size + (Size div BlockSize + 1) * SizeOf(TBlockHeader));
  var Target := SizeOf(TLogHeader);
  At := 0;
  while At < Size do
  begin
    var Block: TBlockHeader;
    Block.Size := Min(BlockSize, Size - At);
    Block.NotSize := not Block.Size;
    Block.Crc := Crc32Of(Text[At], Block.Size);
    Move(Block, Bytes[Target], SizeOf(Block));
    Move(Text[At], Bytes[Target + SizeOf(Block)], Block.Size);
    Inc(Target, SizeOf(Block) + Block.Size);
    Inc(At, Block.Size);
  end;
  SetLength(Bytes, Target);
  var Header := Default(TLogHeader);
  Move(LogId, Header.Id, SizeOf(LogId));
  WriteHeaderText(Header.AppId, AppId);
  WriteHeaderText(Header.AppName, AppName);
  Header.Version := Max(Version, HighestSupportedHeaderVersion);
  Header.RecordCount := FRecords.Count;
  Header.EndOffset := Target;
  Header.Flags := Flags;
  Header.Crc := Crc32Of(Header, SizeOf(Header) - SizeOf(Header.Crc));
  Move(Header, Bytes[0], SizeOf(Header));
  WriteFileBytes(AFileName, Bytes);
end;

{ ---- undoing ---- }

procedure TUninstallLog.RunEntry(const ARecord: TUninstallRec; var ADone: Boolean);
begin
  var Texts := ARecord.Texts;
  SetLength(Texts, Max(Length(Texts), 5));
  var FileName := NormalPath(Texts[0]);
  var Show := SW_SHOWNORMAL;
  if ARecord.ExtraData and utRun_RunMinimized <> 0 then
    Show := SW_SHOWMINNOACTIVE
  else if ARecord.ExtraData and utRun_RunMaximized <> 0 then
    Show := SW_SHOWMAXIMIZED
  else if ARecord.ExtraData and utRun_RunHidden <> 0 then
    Show := SW_HIDE;
  LogFmt('Running: %s %s', [FileName, Texts[1]]);
  if ARecord.ExtraData and utRun_ShellExec <> 0 then
  begin
    ADone := StartAsUser(FileName, Texts[1], NormalPath(Texts[2]));
    Exit;
  end;
  if (ARecord.ExtraData and utRun_SkipIfDoesntExist <> 0) and not FileThere(FileName) then
    Exit;
  var ExitCode: DWORD;
  ADone := RunProgram(FileName, Texts[1], NormalPath(Texts[2]), ARecord.ExtraData and (utRun_NoWait or utRun_WaitUntilIdle) = 0,
    Show, ExitCode);
  LogFmt(if ADone then 'It answered %d.' else 'Not started (%d).', [ExitCode]);
end;

function TUninstallLog.DeleteLoggedFile(const AFileName: string; AFlags: UInt32): Boolean;
begin
  Result := True;
  if SameText(ExtractFileExt(AFileName), '.lnk') then
    UnpinShellLink(AFileName);
  if not FileThere(AFileName) then
    Exit;
  LogFmt('Deleting file: %s', [AFileName]);
  var Attributes := GetFileAttributes(PChar(LongPath(AFileName)));
  if (AFlags and utDeleteFile_RemoveReadOnly <> 0) and (Attributes and FILE_ATTRIBUTE_READONLY <> 0) then
    SetFileAttributes(PChar(LongPath(AFileName)), Attributes and not FILE_ATTRIBUTE_READONLY);
  if not Winapi.Windows.DeleteFile(PChar(LongPath(AFileName))) then
  begin
    LogFmt('Not deleted: %s', [SysErrorMessage(GetLastError)]);
    Exit(False);
  end;
  if AFlags and utDeleteFile_CallChangeNotify <> 0 then
    NotifyShell(AFileName, True, False);
end;

function TUninstallLog.DeleteLoggedDir(const ADir: string; ALater: Boolean): Boolean;
begin
  Result := True;
  if not DirThere(ADir) then
    Exit;
  var Attributes := GetFileAttributes(PChar(LongPath(RemoveBackslash(ADir))));
  if (Attributes and FILE_ATTRIBUTE_READONLY <> 0) and IsDirEmpty(ADir) then
    SetFileAttributes(PChar(LongPath(RemoveBackslash(ADir))), Attributes and not FILE_ATTRIBUTE_READONLY);
  Result := RemoveDirectory(PChar(LongPath(RemoveBackslash(ADir))));
  if Result then
    LogFmt('Deleted folder: %s', [ADir])
  else if ALater then
    FLaterDirs := FLaterDirs + [ADir]
  else
    LogFmt('Folder stays: %s (%s)', [ADir, SysErrorMessage(GetLastError)]);
end;

{ APath a folder, or a file with wildcards in its name; as DelTree of Setup.InstFunc.pas: links are removed, not
  followed }
procedure TUninstallLog.DeleteDirOrFiles(const APath: string; AFlags: UInt32);
var
  Found: TWin32FindData;
begin
  var IsDir := AFlags and utDeleteDirOrFiles_IsDir <> 0;
  var Folder := if IsDir then RemoveBackslash(APath) else PathDir(APath);
  if AFlags and (utDeleteDirOrFiles_DeleteFiles or utDeleteDirOrFiles_DeleteSubdirsAlso) <> 0 then
  begin
    var Attributes := GetFileAttributes(PChar(LongPath(Folder)));
    if (Attributes <> INVALID_FILE_ATTRIBUTES) and (Attributes and FILE_ATTRIBUTE_REPARSE_POINT = 0) then
    begin
      var Mask := if IsDir then '*' else ExtractFileName(APath);
      var Handle := FindFirstFile(PChar(LongPath(AddBackslash(Folder) + Mask)), Found);
      if Handle <> INVALID_HANDLE_VALUE then
      begin
        repeat
          var Name: string := Found.cFileName;
          if (Name = '.') or (Name = '..') then
            Continue;
          if Found.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY = 0 then
          begin
            if AFlags and utDeleteDirOrFiles_DeleteFiles <> 0 then
              DeleteLoggedFile(AddBackslash(Folder) + Name, utDeleteFile_RemoveReadOnly);
          end
          else if AFlags and utDeleteDirOrFiles_DeleteSubdirsAlso <> 0 then
            DeleteTree(AddBackslash(Folder) + Name);
        until not FindNextFile(Handle, Found);
        Winapi.Windows.FindClose(Handle);
      end;
    end;
  end;
  if IsDir and DeleteLoggedDir(Folder, True) and (AFlags and utDeleteDirOrFiles_CallChangeNotify <> 0) then
    NotifyShell(Folder, True, True);
end;

function TUninstallLog.UndoRecord(const ARecord: TUninstallRec): Boolean;
begin
  Result := True;
  var Texts := ARecord.Texts;
  SetLength(Texts, Max(Length(Texts), 5));
  var Root := HKEY(NativeUInt(Integer(ARecord.ExtraData and utReg_KeyHandleMask)));
  case ARecord.Typ of
    utUserDefined:
      if not UndoExtra(Texts) then
      begin
        LogFmt('Not known: %s', [Texts[0]]);
        Result := False;
      end;
    utDeleteDirOrFiles:
      if Texts[0] <> '' then
        DeleteDirOrFiles(NormalPath(Texts[0]), ARecord.ExtraData);
    utDeleteFile:
      begin
        if ARecord.ExtraData and (utDeleteFile_RegisteredServer or utDeleteFile_RegisteredTypeLib or utDeleteFile_IsFont or
          utDeleteFile_GacInstalled) <> 0 then
          LogFmt('Registered by Inno Setup, not taken back: %s', [Texts[0]]);
        { one that other programs count on too stays, as its count is not lowered here }
        if ARecord.ExtraData and utDeleteFile_SharedFile <> 0 then
          LogFmt('Shared file stays: %s', [Texts[0]])
        else if Texts[0] <> '' then
          Result := DeleteLoggedFile(NormalPath(Texts[0]), ARecord.ExtraData);
      end;
    utIniDeleteEntry:
      WritePrivateProfileStringW(PChar(Texts[1]), PChar(Texts[2]), nil, PChar(NormalPath(Texts[0])));
    utIniDeleteSection:
      begin
        var Buffer: array[0..15] of Char;
        if (ARecord.ExtraData and utIniDeleteSection_OnlyIfEmpty = 0) or
          (GetPrivateProfileSectionW(PChar(Texts[1]), Buffer, Length(Buffer), PChar(NormalPath(Texts[0]))) = 0) then
          WritePrivateProfileStringW(PChar(Texts[1]), nil, nil, PChar(NormalPath(Texts[0])));
      end;
    utRegDeleteEntireKey:
      begin
        LogFmt('Deleting key: %s\%s', [RootName(Root), Texts[0]]);
        Result := RegDeleteTreeOf(Root, Texts[0]) in [ERROR_SUCCESS, ERROR_FILE_NOT_FOUND, ERROR_PATH_NOT_FOUND];
      end;
    utRegClearValue:
      if RegKeyThere(Root, Texts[0]) then
        Result := RegWriteRaw(Root, Texts[0], Texts[1], REG_SZ, TextData('')) = ERROR_SUCCESS;
    utRegDeleteKeyIfEmpty:
      Result := RegDeleteKeyIfEmpty(Root, Texts[0]) in [ERROR_SUCCESS, ERROR_FILE_NOT_FOUND, ERROR_PATH_NOT_FOUND,
        ERROR_DIR_NOT_EMPTY];
    utRegDeleteValue:
      begin
        LogFmt('Deleting value: %s\%s\%s', [RootName(Root), Texts[0], Texts[1]]);
        Result := RegDeleteValueOf(Root, Texts[0], Texts[1]) in [ERROR_SUCCESS, ERROR_FILE_NOT_FOUND, ERROR_PATH_NOT_FOUND];
      end;
    utCompiledCode:
      Log('[Code] of an installer Inno Setup made: not run.');
    utDecrementSharedCount:
      LogFmt('Shared count not lowered: %s', [Texts[0]]);
    { utStartInstall, utEndInstall, utRun (done before), utRefreshFileAssoc, utMutexCheck, utDeleteGroupOrItem }
  end;
end;

function TUninstallLog.PerformUninstall(const ABeforeDirs: TProc; const AProgress: TProc<Integer, Integer>): Boolean;
begin
  Result := True;
  SetCurrentDirectory(PChar(SystemDir));
  FLaterDirs := nil;
  { the programs to run first: all files are still there }
  var Ran: TArray<string> := nil;
  for var I := FRecords.Count - 1 downto 0 do
    if FRecords[I].Typ = utRun then
    begin
      var Texts := FRecords[I].Texts;
      SetLength(Texts, Max(Length(Texts), 4));
      var Again := False;
      for var Id in Ran do
        Again := Again or ((Texts[3] <> '') and (Id = Texts[3]));
      if Again then
        Continue;
      Ran := Ran + [Texts[3]];
      var Done := True;
      RunEntry(FRecords[I], Done);
      Result := Result and Done;
    end;
  var RefreshTypes := False;
  for var I := FRecords.Count - 1 downto 0 do
  begin
    try
      Result := UndoRecord(FRecords[I]) and Result;
    except
      on E: Exception do
      begin
        Log(E.Message);
        Result := False;
      end;
    end;
    RefreshTypes := RefreshTypes or (FRecords[I].Typ = utRefreshFileAssoc);
    if Assigned(AProgress) then
      AProgress(FRecords.Count - I, FRecords.Count);
  end;
  if RefreshTypes then
    RefreshFileTypes;
  if Flags and ufChangesEnvironment <> 0 then
    RefreshEnvironment;
  if Assigned(ABeforeDirs) then
    ABeforeDirs();
  for var Dir in FLaterDirs do
    DeleteLoggedDir(Dir, False);
end;

end.
