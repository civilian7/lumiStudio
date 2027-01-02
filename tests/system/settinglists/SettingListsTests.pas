unit SettingListsTests;

{ System.Settings: a published TCollection or TStrings is saved and read as one value. They were left out of the file
  without a word, and the list was empty at the next start. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.AppInfo,
  System.FileOwner,
  System.ObjectJson,
  System.Settings,
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ELSE}
  PosixNames,
{$ENDIF}
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  THostItem = class(TCollectionItem)
  private
    FHostName: string;
    FPort: Integer;
    FPassword: string;
  published
    property HostName: string read FHostName write FHostName;
    property Port: Integer read FPort write FPort default 80;
    [Secret]
    property Password: string read FPassword write FPassword;
  end;

  TPanelSettings = class(TPersistent)
  private
    FRecent: TStrings;
    procedure SetRecent(AValue: TStrings);
  public
    constructor Create;
    destructor Destroy; override;
  published
    property Recent: TStrings read FRecent write SetRecent;
  end;

  [Persistent('settings')]
  THostSettings = class(TPersistent)
  private
    FHosts: TOwnedCollection;
    FPanel: TPanelSettings;
    FTitle: string;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const AName: string; APort: Integer);
    function Names: string;
  published
    { without a setter: the list is filled }
    property Hosts: TOwnedCollection read FHosts;
    property Panel: TPanelSettings read FPanel;
    property Title: string read FTitle write FTitle;
  end;

  TSettingListsTests = class(TTestCase)
  private
    FFolder: string;
    FPaths: TAppPaths;
    procedure Restart(const AProc: TProc<THostSettings, TSettingsStore>; AWithDefaults: Boolean = False);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ObjectAndBack;
    procedure KeptOverRestart;
    procedure EmptiedListStaysEmpty;
    procedure DefaultsAreNotWritten;
    procedure SecretsOfItemsAreNotInTheFile;
    procedure Overrides;
    procedure WrongValueIsTold;
    procedure ConfigKeepsLists;
    procedure Config_TwoCopies_KeepEachOthersValues;
    procedure Config_TwoCopies_SavedLater;
    procedure Config_DamagedMeanwhile_KeepsWhatItHas;
    procedure Config_ValueAndGroup_IsRaised;
    procedure Settings_TwoCopies_KeepEachOthersValues;
    procedure MachineFile_OfWhom;
    procedure MachineFile_HeldWhileRead;
    procedure MachineFile_NotThroughALink;
  end;

implementation

{$IFNDEF MSWINDOWS}
uses
  BaseUnix;
{$ENDIF}

constructor TPanelSettings.Create;
begin
  inherited Create;
  FRecent := TStringList.Create;
end;

destructor TPanelSettings.Destroy;
begin
  FRecent.Free;
  inherited;
end;

procedure TPanelSettings.SetRecent(AValue: TStrings);
begin
  FRecent.Assign(AValue);
end;

constructor THostSettings.Create;
begin
  inherited Create;
  FHosts := TOwnedCollection.Create(Self, THostItem);
  FPanel := TPanelSettings.Create;
end;

destructor THostSettings.Destroy;
begin
  FPanel.Free;
  FHosts.Free;
  inherited;
end;

procedure THostSettings.Add(const AName: string; APort: Integer);
begin
  var Item := FHosts.Add as THostItem;
  Item.HostName := AName;
  Item.Port := APort;
end;

function THostSettings.Names: string;
begin
  Result := '';
  for var I := 0 to FHosts.Count - 1 do
    Result := Result + $'{THostItem(FHosts.Items[I]).HostName}:{THostItem(FHosts.Items[I]).Port};';
end;

procedure TSettingListsTests.SetUp;
begin
  FFolder := TPath.Combine(ExtractFilePath(ParamStr(0)), 'settinglists');
  if TDirectory.Exists(FFolder) then
    TDirectory.Delete(FFolder, True);
  SetEnvironmentVariable('LUMI_APP_ROOT', PChar(FFolder));
  FPaths := TAppPaths.Create('LumiTest', 'SettingLists');
end;

procedure TSettingListsTests.TearDown;
begin
  FreeAndNil(FPaths);
  SetEnvironmentVariable('LUMI_APP_ROOT', nil);
  if TDirectory.Exists(FFolder) then
    TDirectory.Delete(FFolder, True);
end;

{ the program started again: a new object, read from the file }
procedure TSettingListsTests.Restart(const AProc: TProc<THostSettings, TSettingsStore>; AWithDefaults: Boolean);
begin
  var Settings := autofree THostSettings.Create;
  if AWithDefaults then
    Settings.Add('default', 1);
  var Store := autofree TSettingsStore.Create(Settings, FPaths, nil, 'LISTTEST');
  Store.Reload;
  AProc(Settings, Store);
end;

procedure TSettingListsTests.ObjectAndBack;
begin
  var Source := autofree THostSettings.Create;
  Source.Add('한글 "서버"', 8080);
  Source.Add('b', 80);
  Source.Panel.Recent.Add('one');
  Source.Panel.Recent.Add('');
  var Target := autofree THostSettings.Create;
  Target.Add('goes', 1);
  Chk.IsTrue(JsonToObject(ObjectToJson(Source), Target), ObjectToJson(Source));
  Chk.AreEqual(Source.Names, Target.Names);
  Chk.AreEqual(2, Target.Panel.Recent.Count);
  Chk.AreEqual('one', Target.Panel.Recent[0]);
end;

procedure TSettingListsTests.KeptOverRestart;
begin
  Restart(procedure(ASettings: THostSettings; AStore: TSettingsStore)
    begin
      ASettings.Add('a', 1);
      ASettings.Add('b', 80);
      ASettings.Panel.Recent.Add('file.txt');
      AStore.Save;
    end);
  Restart(procedure(ASettings: THostSettings; AStore: TSettingsStore)
    begin
      Chk.AreEqual('a:1;b:80;', ASettings.Names);
      Chk.AreEqual(1, ASettings.Panel.Recent.Count);
      Chk.AreEqual(0, AStore.Problems.Count, AStore.Problems.Text);
      { read again into the same object: replaced, not added to }
      AStore.Reload;
      Chk.AreEqual('a:1;b:80;', ASettings.Names);
      ASettings.Hosts.Delete(0);
      AStore.Save;
    end);
  Restart(procedure(ASettings: THostSettings; AStore: TSettingsStore)
    begin
      Chk.AreEqual('b:80;', ASettings.Names);
    end);
end;

procedure TSettingListsTests.EmptiedListStaysEmpty;
begin
  Restart(procedure(ASettings: THostSettings; AStore: TSettingsStore)
    begin
      Chk.AreEqual('default:1;', ASettings.Names);
      ASettings.Hosts.Clear;
      AStore.Save;
    end, True);
  Restart(procedure(ASettings: THostSettings; AStore: TSettingsStore)
    begin
      Chk.AreEqual('', ASettings.Names, 'the default does not come back');
    end, True);
end;

procedure TSettingListsTests.DefaultsAreNotWritten;
begin
  Restart(procedure(ASettings: THostSettings; AStore: TSettingsStore)
    begin
      ASettings.Title := 'x';
      AStore.Save;
      Chk.IsFalse(TFile.ReadAllText(AStore.FileName).Contains('Hosts'), 'only what differs');
    end, True);
end;

procedure TSettingListsTests.SecretsOfItemsAreNotInTheFile;
begin
  Restart(procedure(ASettings: THostSettings; AStore: TSettingsStore)
    begin
      ASettings.Add('a', 1);
      THostItem(ASettings.Hosts.Items[0]).Password := 'open sesame';
      AStore.Save;
      Chk.IsFalse(TFile.ReadAllText(AStore.FileName).Contains('sesame'), 'the password is not in the file');
      Chk.IsFalse(ObjectToJson(ASettings).Contains('sesame'), 'nor in ObjectToJson');
    end);
end;

procedure TSettingListsTests.Overrides;
begin
  SetEnvironmentVariable('LISTTEST_HOSTS', '[{"HostName":"env","Port":5}]');
  SetEnvironmentVariable('LISTTEST_TITLE', '[not a list]');
  try
    Restart(procedure(ASettings: THostSettings; AStore: TSettingsStore)
      begin
        Chk.AreEqual('env:5;', ASettings.Names, AStore.Problems.Text);
        Chk.AreEqual('[not a list]', ASettings.Title);
        AStore.Save;
        Chk.IsFalse(TFile.ReadAllText(AStore.FileName).Contains('env'), 'an override is not saved');
      end);
  finally
    SetEnvironmentVariable('LISTTEST_HOSTS', nil);
    SetEnvironmentVariable('LISTTEST_TITLE', nil);
  end;
end;

procedure TSettingListsTests.WrongValueIsTold;
begin
  Restart(procedure(ASettings: THostSettings; AStore: TSettingsStore)
    begin
      ASettings.Title := 'x';
      AStore.Save;
      TFile.WriteAllText(AStore.FileName, '{"Hosts": 7, "Title": "kept"}');
    end);
  Restart(procedure(ASettings: THostSettings; AStore: TSettingsStore)
    begin
      Chk.IsTrue(AStore.Problems.Text.Contains('Hosts'), AStore.Problems.Text);
      Chk.AreEqual('kept', ASettings.Title);
      Chk.AreEqual('default:1;', ASettings.Names, 'the list as it was');
    end, True);
end;

{ two running copies of an application: each has read the file, and both write }
procedure TSettingListsTests.Config_TwoCopies_KeepEachOthersValues;
begin
  var FileName := TPath.Combine(FFolder, 'two.json');
  TDirectory.CreateDirectory(FFolder);
  var First := autofree TAppConfig.Create(FileName);
  var Second := autofree TAppConfig.Create(FileName);
  First.WriteInteger('x1', 1);
  Second.WriteInteger('x2', 2);
  First.WriteInteger('x3', 3);
  Second.WriteInteger('x1', 9);
  First.Delete('x2');
  { the same length, one right after the other }
  for var I := 1 to 20 do
  begin
    First.WriteInteger('a', 10 + I);
    Second.WriteInteger('b', 10 + I);
  end;
  var Read := autofree TAppConfig.Create(FileName);
  Chk.AreEqual('9 0 3 30 30', $'{Read.ReadInteger('x1', 0)} {Read.ReadInteger('x2', 0)} {Read.ReadInteger('x3', 0)} ' +
    $'{Read.ReadInteger('a', 0)} {Read.ReadInteger('b', 0)}');
  Chk.AreEqual(9, First.ReadInteger('x1', 0), 'the other''s value came in with the write');
end;

{ AutoSave off: only what was changed here goes over what the other wrote }
procedure TSettingListsTests.Config_TwoCopies_SavedLater;
begin
  var FileName := TPath.Combine(FFolder, 'two.json');
  TDirectory.CreateDirectory(FFolder);
  var First := autofree TAppConfig.Create(FileName);
  First.WriteInteger('same', 1);
  First.WriteInteger('mine', 1);
  First.WriteInteger('gone', 1);
  var Second := autofree TAppConfig.Create(FileName);
  Second.AutoSave := False;
  Second.WriteInteger('mine', 2);
  Second.Delete('gone');
  First.WriteInteger('same', 5);
  First.WriteInteger('more', 6);
  Second.Save;
  var Read := autofree TAppConfig.Create(FileName);
  Chk.AreEqual('5 2 0 6', $'{Read.ReadInteger('same', 0)} {Read.ReadInteger('mine', 0)} {Read.ReadInteger('gone', 0)} ' +
    $'{Read.ReadInteger('more', 0)}');
end;

procedure TSettingListsTests.Config_DamagedMeanwhile_KeepsWhatItHas;
begin
  var FileName := TPath.Combine(FFolder, 'two.json');
  TDirectory.CreateDirectory(FFolder);
  var Config := autofree TAppConfig.Create(FileName);
  Config.WriteInteger('a', 1);
  TFile.WriteAllText(FileName, '{ "a": 1, "b');
  Config.WriteInteger('c', 3);
  Chk.IsTrue(FileExists(FileName + '.bad'), 'the damaged file is kept');
  DeleteFile(PChar(FileName));
  Config.WriteInteger('d', 4);
  var Read := autofree TAppConfig.Create(FileName);
  Chk.AreEqual('1 3 4', $'{Read.ReadInteger('a', 0)} {Read.ReadInteger('c', 0)} {Read.ReadInteger('d', 0)}');
end;

{ JSON has one place for a name: as a value and as a group, one of the two was gone at the next start }
procedure TSettingListsTests.Config_ValueAndGroup_IsRaised;
begin
  var FileName := TPath.Combine(FFolder, 'two.json');
  TDirectory.CreateDirectory(FFolder);
  var Config := autofree TAppConfig.Create(FileName);
  Config.WriteString('a', 'plain');
  Config.WriteString('g.b', 'in');
  for var Name in TArray<string>(['a.b', 'A.b.c', 'g']) do
  begin
    var Raised := '';
    try
      Config.WriteString(Name, 'x');
    except
      on E: EArgumentException do
        Raised := E.Message;
    end;
    Chk.IsTrue(Raised <> '', Name);
  end;
  Chk.AreEqual('plain in', Config.ReadString('a', '') + ' ' + Config.ReadString('g.b', ''));
  { an object's group takes the place of a value of that name, as it does of the group }
  var Source := autofree THostSettings.Create;
  Source.Title := 't';
  Config.WriteObject('a', Source);
  Chk.AreEqual('t', Config.ReadString('a.Title', ''));
end;

{ an unchanged setting is no reason to write over what the other copy saved }
procedure TSettingListsTests.Settings_TwoCopies_KeepEachOthersValues;
begin
  Restart(procedure(AFirst: THostSettings; AFirstStore: TSettingsStore)
    begin
      AFirst.Title := 'start';
      AFirstStore.Save;
      Restart(procedure(ASecond: THostSettings; ASecondStore: TSettingsStore)
        begin
          ASecond.Title := 'second';
          ASecondStore.Save;
          AFirst.Add('a', 1);
          AFirstStore.Save;
          Chk.AreEqual('second', AFirst.Title, 'it came in with the save');
          ASecond.Title := 'third';
          ASecondStore.Save;
          Chk.AreEqual('a:1;', ASecond.Names);
        end);
    end);
  Restart(procedure(ASettings: THostSettings; AStore: TSettingsStore)
    begin
      Chk.AreEqual('third a:1;', ASettings.Title + ' ' + ASettings.Names);
    end);
end;

procedure TSettingListsTests.ConfigKeepsLists;
begin
  var Source := autofree THostSettings.Create;
  Source.Add('a', 1);
  var FileName := TPath.Combine(FFolder, 'config.json');
  begin
    var Config := autofree TAppConfig.Create(FileName);
    Config.WriteObject('Main', Source);
    Config.Save;
  end;
  var Config := autofree TAppConfig.Create(FileName);
  var Target := autofree THostSettings.Create;
  Chk.IsTrue(Config.ReadObject('Main', Target));
  Chk.AreEqual('a:1;', Target.Names);
end;

{$IFDEF MSWINDOWS}
procedure TSettingListsTests.MachineFile_OfWhom;
begin
  Chk.IsTrue(IsTrustedOwner('S-1-5-32-544'), 'administrators');
  Chk.IsTrue(IsTrustedOwner('S-1-5-18'), 'the system');
  Chk.IsFalse(IsTrustedOwner('S-1-5-32-545'), 'the group of all users');
  Chk.IsFalse(IsTrustedOwner('S-1-5-21-1111111111-2222222222-3333333333-1001'), 'another user');
  Chk.IsFalse(IsTrustedOwner(''), 'not known');
  var Root := System.SysUtils.GetEnvironmentVariable('SystemRoot');
  var Shipped := TOwnedFile.Create(TPath.Combine(Root, 'System32\drivers\etc\hosts'), Root);
  try
    Chk.AreEqual('', Shipped.Problem, 'a file of Windows');
  finally
    Shipped.Free;
  end;
end;

procedure TSettingListsTests.MachineFile_HeldWhileRead;
begin
  var Folder := TPath.Combine(TPath.GetTempPath, 'lumi-owner-' + IntToStr(GetCurrentProcessId));
  TDirectory.CreateDirectory(TPath.Combine(Folder, 'Company'));
  try
    var FileName := TPath.Combine(Folder, 'Company\settings.json');
    TFile.WriteAllText(FileName, '{}');
    var Owned := TOwnedFile.Create(FileName, Folder);
    try
      Chk.AreEqual('', Owned.Problem, 'this user''s own');
      Chk.AreEqual('{}', TFile.ReadAllText(FileName), 'can be read');
      Chk.IsFalse(RenameFile(TPath.Combine(Folder, 'Company'), TPath.Combine(Folder, 'Other')), 'the folder stays');
      Chk.IsFalse(DeleteFile(FileName), 'the file stays');
      var Handle := CreateFile(PChar(FileName), GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, 0, 0);
      Chk.IsTrue(Handle = INVALID_HANDLE_VALUE, 'and is not written');
    finally
      Owned.Free;
    end;
    Chk.IsTrue(DeleteFile(FileName), 'let go');
  finally
    TDirectory.Delete(Folder, True);
  end;
end;

procedure TSettingListsTests.MachineFile_NotThroughALink;
begin
  { "Documents and Settings" of every Windows: a link to C:\Users }
  var Drive := ExtractFileDrive(System.SysUtils.GetEnvironmentVariable('SystemRoot')) + '\';
  var Owned := TOwnedFile.Create(Drive + 'Documents and Settings\desktop.ini', Drive);
  try
    Chk.IsTrue(Owned.Problem <> '');
  finally
    Owned.Free;
  end;
end;
{$ELSE}
procedure TSettingListsTests.MachineFile_OfWhom;
begin
  Chk.IsTrue(IsTrustedOwner('0'), 'root');
  Chk.IsFalse(IsTrustedOwner('65534'), 'nobody');
  Chk.IsFalse(IsTrustedOwner(''), 'not known');
  var Shipped := TOwnedFile.Create('/etc/hosts', '/etc');
  try
    Chk.AreEqual('', Shipped.Problem, 'a file of the system');
  finally
    Shipped.Free;
  end;
end;

{ nothing holds a file here: what others may write to is not taken }
procedure TSettingListsTests.MachineFile_HeldWhileRead;
begin
  var Folder := TPath.Combine(TPath.GetTempPath, 'lumi-owner-' + IntToStr(GetCurrentProcessId));
  TDirectory.CreateDirectory(TPath.Combine(Folder, 'Company'));
  try
    var FileName := TPath.Combine(Folder, 'Company/settings.json');
    TFile.WriteAllText(FileName, '{}');
    for var Mode in [&644, &666] do
    begin
      fpChmod(PAnsiChar(UTF8Encode(FileName)), Mode);
      var Owned := TOwnedFile.Create(FileName, Folder);
      try
        Chk.IsTrue((Owned.Problem = '') = (Mode = &644), Owned.Problem);
      finally
        Owned.Free;
      end;
    end;
  finally
    TDirectory.Delete(Folder, True);
  end;
end;

procedure TSettingListsTests.MachineFile_NotThroughALink;
begin
  { a link to run on every system with systemd }
  var Owned := TOwnedFile.Create('/var/run/utmp', '/var');
  try
    Chk.IsTrue(Owned.Problem <> '');
  finally
    Owned.Free;
  end;
end;
{$ENDIF}

initialization
  RegisterTest(TSettingListsTests);

end.
