unit Server.Admin.Files;

{ The files a change of the server touches: the folder of the services, prepared beside the one that runs and put in its
  place, and the configurations of before. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Json;
{$ENDREGION}

type
  { the services folder with the one to come and the one of before beside it }
  TServicesFolder = record
  strict private
    FCurrent: string;
    function GetNext: string;
    function GetPrevious: string;
    { the one before Previous while a change is made: a change that is taken back must not cost it }
    function Older: string;
    procedure PutOlderBack;
  public
    constructor Create(const AFolder: string);
    { the folder to come: the files of ASource, with the permissions and the label of the one that runs }
    procedure Prepare(const ASource: string);
    { what a change leaves behind when it is over }
    procedure DropRest;
    { the server must not run: its files are in use. A folder kept busy by somebody (a virus scanner) is tried again }
    procedure PutNextInPlace;
    { undoes PutNextInPlace }
    procedure PutPreviousBack;
    { a change broken off between its two renames left no folder }
    procedure Repair;
    property Current: string read FCurrent;
    property Next: string read GetNext;
    property Previous: string read GetPrevious;
  end;

  { config\history\<time>.json: the configurations that were replaced; config\changes.jsonl: who changed what }
  THistory = record
  strict private
    FFolder: string;
    function FileOf(const AStamp: string): string;
    function ChangesFile: string;
  public
    constructor Create(const AConfigFile: string);
    { keeps the text; the name it can be asked for by }
    function Keep(const AText: string): string;
    function TextOf(const AStamp: string): string;
    { whether the configuration of AStamp is still kept }
    function Has(const AStamp: string): Boolean;
    procedure AddChange(AEntry: TJsonObject);
    { the newest first; at most ACount }
    procedure ReadChanges(AEntries: TJsonArray; ACount: Integer);
  end;

{ writes the file under another name first: a reader sees the old text or the new one }
procedure ReplaceText(const AFileName, AText: string);

{ the paths that differ: databases.main.maxPool, services.orders }
function ChangedPaths(ABefore, AAfter: TJsonObject): TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.IOUtils,
  Winapi.Windows,
  Winapi.AclAPI,
  Server.Inspection;
{$ENDREGION}

const
  HistoryKept = 20;
  RenameTries = 25;

procedure CheckCode(ACode: Cardinal; const AFolder: string);
begin
  if ACode <> ERROR_SUCCESS then
    raise EOSError.CreateFmt('the permissions of %s cannot be carried over: %s', [AFolder, SysErrorMessage(ACode)]);
end;

{ who may write into the folder decides what runs next: the new one must not be more open than the old. The label is a
  part of its own and is not inherited from above }
procedure CopyAccess(const ASource, ATarget: string);
begin
  var List, Labels: PACL;
  var Descriptor: PSECURITY_DESCRIPTOR;
  CheckCode(GetNamedSecurityInfo(PChar(ASource), SE_FILE_OBJECT, DACL_SECURITY_INFORMATION or
    LABEL_SECURITY_INFORMATION, nil, nil, @List, @Labels, @Descriptor), ASource);
  try
    { one that takes nothing from the folder above must not begin to }
    var Control: Word := 0;
    var Revision: Cardinal := 0;
    Win32Check(GetSecurityDescriptorControl(Descriptor, Control, Revision));
    var Parts: Cardinal := DACL_SECURITY_INFORMATION or (if Control and SE_DACL_PROTECTED <> 0 then
      PROTECTED_DACL_SECURITY_INFORMATION else UNPROTECTED_DACL_SECURITY_INFORMATION);
    CheckCode(SetNamedSecurityInfo(PChar(ATarget), SE_FILE_OBJECT, Parts, nil, nil, List, nil), ATarget);
    if (Labels <> nil) and (Labels^.AceCount > 0) then
      CheckCode(SetNamedSecurityInfo(PChar(ATarget), SE_FILE_OBJECT, LABEL_SECURITY_INFORMATION, nil, nil, nil, Labels),
        ATarget);
  finally
    LocalFree(HLOCAL(Descriptor));
  end;
end;

procedure RenameFolder(const AFrom, ATo: string);
begin
  for var I := 1 to RenameTries do
  begin
    if MoveFile(PChar(AFrom), PChar(ATo)) then
      Exit;
    if I = RenameTries then
      raise EInOutError.CreateFmt('%s cannot be renamed: %s', [AFrom, SysErrorMessage(GetLastError)]);
    Sleep(200);
  end;
end;

procedure DropFolder(const AFolder: string);
begin
  if DirectoryExists(AFolder) then
    TDirectory.Delete(AFolder, True);
end;

{ with what is in the folders below }
procedure CopyFiles(const ASource, ATarget: string);
begin
  for var FileName in TDirectory.GetFiles(ASource) do
    TFile.Copy(FileName, TPath.Combine(ATarget, ExtractFileName(FileName)));
  for var Folder in TDirectory.GetDirectories(ASource) do
  begin
    var Target := TPath.Combine(ATarget, ExtractFileName(ExcludeTrailingPathDelimiter(Folder)));
    TDirectory.CreateDirectory(Target);
    CopyFiles(Folder, Target);
  end;
end;

procedure ReplaceText(const AFileName, AText: string);
begin
  var Temporary := AFileName + '.new';
  TFile.WriteAllBytes(Temporary, TEncoding.UTF8.GetBytes(AText));
  if not MoveFileEx(PChar(Temporary), PChar(AFileName), MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
  begin
    var Code := GetLastError;
    System.SysUtils.DeleteFile(Temporary);
    raise EInOutError.CreateFmt('%s cannot be written: %s', [AFileName, SysErrorMessage(Code)]);
  end;
end;

{ TServicesFolder }

constructor TServicesFolder.Create(const AFolder: string);
begin
  FCurrent := ExcludeTrailingPathDelimiter(AFolder);
end;

function TServicesFolder.GetNext: string;
begin
  Result := FCurrent + NextFolder;
end;

function TServicesFolder.GetPrevious: string;
begin
  Result := FCurrent + PreviousFolder;
end;

function TServicesFolder.Older: string;
begin
  Result := Previous + '.old';
end;

procedure TServicesFolder.Repair;
begin
  if not DirectoryExists(FCurrent) and DirectoryExists(Previous) then
    RenameFolder(Previous, FCurrent);
end;

procedure TServicesFolder.Prepare(const ASource: string);
begin
  DropFolder(Next);
  ForceDirectories(FCurrent);
  if not CreateDir(Next) then
    raise EInOutError.CreateFmt('%s cannot be made: %s', [Next, SysErrorMessage(GetLastError)]);
  { before the files: they take theirs from the folder }
  CopyAccess(FCurrent, Next);
  CopyFiles(ASource, Next);
end;

procedure TServicesFolder.DropRest;
begin
  DropFolder(Next);
  DropFolder(Older);
end;

procedure TServicesFolder.PutOlderBack;
begin
  if DirectoryExists(Older) then
    RenameFolder(Older, Previous);
end;

procedure TServicesFolder.PutNextInPlace;
begin
  DropFolder(Older);
  if DirectoryExists(Previous) then
    RenameFolder(Previous, Older);
  try
    RenameFolder(FCurrent, Previous);
    try
      RenameFolder(Next, FCurrent);
    except
      RenameFolder(Previous, FCurrent);
      raise;
    end;
  except
    PutOlderBack;
    raise;
  end;
end;

procedure TServicesFolder.PutPreviousBack;
begin
  RenameFolder(FCurrent, Next);
  RenameFolder(Previous, FCurrent);
  PutOlderBack;
end;

{ THistory }

constructor THistory.Create(const AConfigFile: string);
begin
  FFolder := ExtractFilePath(AConfigFile);
end;

function THistory.FileOf(const AStamp: string): string;
begin
  Result := FFolder + 'history\' + AStamp + '.json';
end;

function THistory.ChangesFile: string;
begin
  Result := FFolder + 'changes.jsonl';
end;

function THistory.Keep(const AText: string): string;
begin
  ForceDirectories(FFolder + 'history');
  repeat
    Result := FormatDateTime('yyyymmdd-hhnnss-zzz', Now);
    if not FileExists(FileOf(Result)) then
      Break;
    Sleep(1);
  until False;
  TFile.WriteAllBytes(FileOf(Result), TEncoding.UTF8.GetBytes(AText));

  { their names are their times }
  var Files := autofree TStringList.Create;
  for var FileName in TDirectory.GetFiles(FFolder + 'history', '*.json') do
    Files.Add(FileName);
  Files.Sort;
  for var I := 0 to Files.Count - HistoryKept - 1 do
    System.SysUtils.DeleteFile(Files[I]);
end;

function THistory.Has(const AStamp: string): Boolean;
begin
  Result := (AStamp <> '') and (AStamp = ExtractFileName(AStamp)) and FileExists(FileOf(AStamp));
end;

function THistory.TextOf(const AStamp: string): string;
begin
  if not Has(AStamp) then
    raise EArgumentException.CreateFmt('there is no configuration of "%s": see lumiserverctl history', [AStamp]);
  Result := TFile.ReadAllText(FileOf(AStamp), TEncoding.UTF8);
end;

procedure THistory.AddChange(AEntry: TJsonObject);
begin
  TFile.AppendAllText(ChangesFile, AEntry.ToJSON + sLineBreak, TEncoding.UTF8);
end;

procedure THistory.ReadChanges(AEntries: TJsonArray; ACount: Integer);
begin
  if not FileExists(ChangesFile) then
    Exit;
  var Lines := autofree TStringList.Create;
  Lines.Text := TFile.ReadAllText(ChangesFile, TEncoding.UTF8);
  for var I := Lines.Count - 1 downto 0 do
  begin
    if AEntries.Count >= ACount then
      Exit;
    try
      var Entry := autofree TJsonBaseObject.Parse(Lines[I]);
      if Entry is TJsonObject then
        AEntries.AddObject.Assign(TJsonObject(Entry));
    except
      { a line a person has been at }
      on EJsonParserException do
        Continue;
    end;
  end;
end;

procedure AddChangedPaths(const APath: string; ABefore, AAfter: TJsonObject; var APaths: TArray<string>);
begin
  for var I := 0 to ABefore.Count - 1 do
    if not AAfter.Contains(ABefore.Names[I]) then
      APaths := APaths + [APath + ABefore.Names[I]];

  for var I := 0 to AAfter.Count - 1 do
  begin
    var Key := AAfter.Names[I];
    if not ABefore.Contains(Key) then
      APaths := APaths + [APath + Key]
    else if (AAfter.Types[Key] = jdtObject) and (ABefore.Types[Key] = jdtObject) and not AAfter.IsNull(Key) and
      not ABefore.IsNull(Key) then
      AddChangedPaths(APath + Key + '.', ABefore.O[Key], AAfter.O[Key], APaths)
    else if ABefore.Types[Key] <> AAfter.Types[Key] then
      APaths := APaths + [APath + Key]
    else if AAfter.Types[Key] = jdtArray then
    begin
      if ABefore.A[Key].ToJSON <> AAfter.A[Key].ToJSON then
        APaths := APaths + [APath + Key];
    end
    else if ABefore.S[Key] <> AAfter.S[Key] then
      APaths := APaths + [APath + Key];
  end;
end;

function ChangedPaths(ABefore, AAfter: TJsonObject): TArray<string>;
begin
  Result := nil;
  AddChangedPaths('', ABefore, AAfter, Result);
end;

end.
