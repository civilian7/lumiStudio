unit FileAssocTests;

{ TFileAssoc (System.FileAssoc). Another app's choice by the user (UserChoice) cannot be made here - Windows signs it - so
  what follows from it is tested on StateOf, and real losses to another app's registration in the registry. }

interface

{$REGION 'uses'}
uses
  Winapi.ShlObj,
  System.SysUtils,
  System.Win.Registry,
  System.FileAssoc,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TFileAssocTests = class(TTestCase)
  private
    FSpec: TFileAssocSpec;
    FOther: string;
    FOtherExe: string;
    procedure DropKey(const AKey: string);
    function HasValue(const AKey, AName: string): Boolean;
    function ReadDefault(const AKey: string): string;
    procedure Write(const AKey, AName, AValue: string);
    procedure RegisterOther;
    procedure OtherTakesType;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure StateFromWhatIsSeen;
    procedure NothingThere;
    procedure RegisterAndUnregister;
    procedure OtherAppWins;
    procedure OwnRemovedThoughOtherWins;
    procedure AutoFileOfExplorer;
    procedure OthersOpenWithStays;
    procedure MovedProgram;
    procedure ApplyTurnsOnAgain;
    procedure ReplacedAppComesBack;
    procedure ReplacedAppThatIsGone;
  end;

implementation

const
  Classes = 'Software\Classes\';
  FileExts = 'Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\';

procedure TFileAssocTests.DropKey(const AKey: string);
begin
  var Reg := TRegistry.Create(KEY_ALL_ACCESS);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.KeyExists(AKey) then
      Reg.DeleteKey(AKey);
  finally
    Reg.Free;
  end;
end;

function TFileAssocTests.HasValue(const AKey, AName: string): Boolean;
begin
  var Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    Result := Reg.OpenKeyReadOnly(AKey) and Reg.ValueExists(AName);
  finally
    Reg.Free;
  end;
end;

function TFileAssocTests.ReadDefault(const AKey: string): string;
begin
  var Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    Result := if Reg.OpenKeyReadOnly(AKey) then Reg.ReadString('') else '';
  finally
    Reg.Free;
  end;
end;

procedure TFileAssocTests.Write(const AKey, AName, AValue: string);
begin
  var Reg := TRegistry.Create(KEY_ALL_ACCESS);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    Chk.IsTrue(Reg.OpenKey(AKey, True), AKey);
    Reg.WriteString(AName, AValue);
  finally
    Reg.Free;
  end;
end;

procedure TFileAssocTests.SetUp;
begin
  var Id := TGUID.NewGuid.ToString.Replace('{', '').Replace('}', '').Replace('-', '').Substring(0, 12).ToLower;
  FSpec := TFileAssocSpec.Make('.lumitest' + Id, 'LumiTest.File' + Id + '.1', 'Lumi test file');
  FOther := 'lumitest' + Id + '_auto_file';
  FOtherExe := IncludeTrailingPathDelimiter(GetEnvironmentVariable('SystemRoot')) + 'System32\notepad.exe';
end;

procedure TFileAssocTests.TearDown;
begin
  TFileAssoc.Unregister(FSpec);
  DropKey(Classes + FSpec.Extension);
  DropKey(Classes + FSpec.ProgId);
  DropKey(Classes + FOther);
  DropKey(FileExts + FSpec.Extension);
end;

procedure TFileAssocTests.RegisterOther;
begin
  Write(Classes + FOther + '\shell\open\command', '', '"' + FOtherExe + '" "%1"');
end;

{ another app's installer takes the type and tells the shell, which keeps what it read before }
procedure TFileAssocTests.OtherTakesType;
begin
  RegisterOther;
  Write(Classes + FSpec.Extension, '', FOther);
  SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nil, nil);
end;

procedure TFileAssocTests.StateFromWhatIsSeen;
begin
  Chk.IsTrue(TFileAssoc.StateOf(False, '', 'C:\a\app.exe') = fasNone, 'nothing');
  Chk.IsTrue(TFileAssoc.StateOf(False, 'C:\b\other.exe', 'C:\a\app.exe') = fasNone, 'another app, ours not registered');
  Chk.IsTrue(TFileAssoc.StateOf(True, 'C:\b\other.exe', 'C:\a\app.exe') = fasOverridden, 'another app wins');
  Chk.IsTrue(TFileAssoc.StateOf(True, 'C:\b\app.exe', 'C:\a\app.exe') = fasOverridden, 'a copy elsewhere wins');
  Chk.IsTrue(TFileAssoc.StateOf(True, '', 'C:\a\app.exe') = fasOverridden, 'registered, but no program known (a store app)');
  Chk.IsTrue(TFileAssoc.StateOf(True, 'c:\A\App.exe', 'C:\a\app.exe') = fasThisExe, 'this one');
  Chk.IsTrue(TFileAssoc.StateOf(False, 'C:\a\app.exe', 'C:\a\app.exe') = fasThisExe, 'this one, chosen by its .exe');
end;

procedure TFileAssocTests.NothingThere;
begin
  Chk.AreEqual('', TFileAssoc.CurrentExe(FSpec.Extension));
  Chk.AreEqual('', TFileAssoc.CurrentProgId(FSpec.Extension));
  Chk.IsTrue(TFileAssoc.State(FSpec) = fasNone);
  Chk.IsFalse(TFileAssoc.IsRegistered(FSpec));
  Chk.IsTrue(TFileAssoc.Apply(FSpec, False), 'off already');
end;

procedure TFileAssocTests.RegisterAndUnregister;
begin
  TFileAssoc.Register(FSpec);
  Chk.IsTrue(TFileAssoc.State(FSpec) = fasThisExe, 'opens here');
  Chk.IsTrue(TFileAssoc.IsRegistered(FSpec));
  Chk.IsTrue(SameText(ParamStr(0), TFileAssoc.CurrentExe(FSpec.Extension)), TFileAssoc.CurrentExe(FSpec.Extension));
  Chk.AreEqual(FSpec.ProgId, TFileAssoc.CurrentProgId(FSpec.Extension));
  Chk.IsTrue(HasValue(Classes + FSpec.Extension + '\OpenWithProgids', FSpec.ProgId), 'in the Open with list');

  TFileAssoc.Unregister(FSpec);
  Chk.IsTrue(TFileAssoc.State(FSpec) = fasNone, 'gone');
  var Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    Chk.IsFalse(Reg.KeyExists(Classes + FSpec.Extension), 'the extension''s key');
    Chk.IsFalse(Reg.KeyExists(Classes + FSpec.ProgId), 'the ProgID''s key');
    Chk.IsFalse(HasValue(Classes + 'Applications\' + ExtractFileName(ParamStr(0)) + '\SupportedTypes', FSpec.Extension),
      'the program''s types');
  finally
    Reg.Free;
  end;
end;

procedure TFileAssocTests.OtherAppWins;
begin
  TFileAssoc.Register(FSpec);
  OtherTakesType;
  { Windows opens it with the other app, or asks (ours is in the Open with list too) }
  Chk.IsFalse(SameText(ParamStr(0), TFileAssoc.CurrentExe(FSpec.Extension)), 'not here');
  Chk.IsTrue(TFileAssoc.State(FSpec) = fasOverridden);
  Chk.IsFalse(TFileAssoc.IsRegistered(FSpec), 'registered is what really opens');
end;

procedure TFileAssocTests.OwnRemovedThoughOtherWins;
begin
  TFileAssoc.Register(FSpec);
  OtherTakesType;
  Chk.IsTrue(TFileAssoc.Apply(FSpec, False));
  Chk.IsTrue(TFileAssoc.State(FSpec) = fasNone, 'ours gone');
  Chk.IsFalse(HasValue(Classes + FSpec.Extension + '\OpenWithProgids', FSpec.ProgId), 'out of the Open with list');
  Chk.AreEqual('', ReadDefault(Classes + FSpec.ProgId + '\shell\open\command'), 'our ProgID');
  Chk.AreEqual(FOther, ReadDefault(Classes + FSpec.Extension), 'the other app''s stays');
  Chk.IsTrue(SameText(FOtherExe, TFileAssoc.CurrentExe(FSpec.Extension)), 'and still opens it');
end;

{ what Explorer leaves of an Open with choice (FileExts, xxx_auto_file) without a UserChoice: Windows 11 then asks which app,
  whatever is registered. The state says what Windows does, and turning it off removes ours only }
procedure TFileAssocTests.AutoFileOfExplorer;
begin
  RegisterOther;
  Write(FileExts + FSpec.Extension + '\OpenWithProgids', FOther, '');
  TFileAssoc.Register(FSpec);
  var Opens := TFileAssoc.CurrentExe(FSpec.Extension);
  Chk.AreEqual(SameText(Opens, ParamStr(0)), TFileAssoc.State(FSpec) = fasThisExe, Opens);
  Chk.IsTrue(TFileAssoc.State(FSpec) <> fasNone, 'ours is seen');
  Chk.IsTrue(TFileAssoc.Apply(FSpec, False));
  Chk.IsTrue(TFileAssoc.State(FSpec) = fasNone, 'ours gone');
  Chk.IsTrue(HasValue(FileExts + FSpec.Extension + '\OpenWithProgids', FOther), 'Explorer''s stays');
end;

procedure TFileAssocTests.OthersOpenWithStays;
begin
  Write(Classes + FSpec.Extension + '\OpenWithProgids', FOther, '');
  TFileAssoc.Register(FSpec);
  TFileAssoc.Unregister(FSpec);
  Chk.IsTrue(HasValue(Classes + FSpec.Extension + '\OpenWithProgids', FOther), 'another app''s entry');
  Chk.IsFalse(HasValue(Classes + FSpec.Extension + '\OpenWithProgids', FSpec.ProgId), 'ours');
end;

procedure TFileAssocTests.ReplacedAppComesBack;
begin
  OtherTakesType;
  TFileAssoc.Register(FSpec);
  { again, as Tools > Options may: what was noted first stays }
  TFileAssoc.Register(FSpec);
  Chk.AreEqual(FSpec.ProgId, ReadDefault(Classes + FSpec.Extension));
  TFileAssoc.Unregister(FSpec);
  Chk.AreEqual(FOther, ReadDefault(Classes + FSpec.Extension), 'the app it replaced');
  Chk.IsTrue(SameText(FOtherExe, TFileAssoc.CurrentExe(FSpec.Extension)), 'opens it again');
end;

procedure TFileAssocTests.ReplacedAppThatIsGone;
begin
  OtherTakesType;
  TFileAssoc.Register(FSpec);
  DropKey(Classes + FOther);
  TFileAssoc.Unregister(FSpec);
  Chk.AreEqual('', ReadDefault(Classes + FSpec.Extension), 'not an app that is gone');
end;

procedure TFileAssocTests.MovedProgram;
begin
  { registered by a copy in another folder: not this program's }
  TFileAssoc.Register(FSpec);
  Write(Classes + FSpec.ProgId + '\shell\open\command', '', '"' + FOtherExe + '" "%1"');
  Chk.IsTrue(TFileAssoc.State(FSpec) = fasNone);
  Chk.IsTrue(TFileAssoc.Apply(FSpec, True), 'turned on here');
  Chk.IsTrue(TFileAssoc.State(FSpec) = fasThisExe);
end;

procedure TFileAssocTests.ApplyTurnsOnAgain;
begin
  { another app took the type: turning it on again takes it back }
  TFileAssoc.Register(FSpec);
  OtherTakesType;
  Chk.IsTrue(TFileAssoc.Apply(FSpec, True));
  Chk.IsTrue(TFileAssoc.State(FSpec) = fasThisExe);
end;

initialization
  RegisterTest(TFileAssocTests);
end.
