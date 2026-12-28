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
  System.ObjectJson,
  System.Settings,
  Winapi.Windows,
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
  end;

implementation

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

initialization
  RegisterTest(TSettingListsTests);

end.
