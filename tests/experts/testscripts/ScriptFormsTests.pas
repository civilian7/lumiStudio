unit ScriptFormsTests;

{ LumiTestScripts: the forms of a project and the components a script reaches on them. The project is tests\testing\scripts'
  kind, made in a folder of the test. }

interface

uses
  LumiTests;

type
  [Tests]
  TScriptFormsTests = class
  strict private
    FFolder: string;
    procedure Write(const AName, AText: string);
    function Parts(const AName: string): string;
  public
    [Setup]
    procedure MakeProject;
    [TearDown]
    procedure RemoveProject;
    [Test]
    procedure FormsOfEveryFolderWithoutDataModules;
    [Test]
    procedure TheBasesComponentsComeFirst;
    [Test]
    procedure InsideAFrameIsNotTheForms;
    [Test]
    procedure AScriptIsMadeForAFormOfAnotherFolder;
  end;

implementation

uses
  System.SysUtils, System.IOUtils, LumiTestScripts, LumiAdd;

procedure TScriptFormsTests.Write(const AName, AText: string);
begin
  var FileName := TPath.Combine(FFolder, AName);
  ForceDirectories(ExtractFileDir(FileName));
  TFile.WriteAllText(FileName, AText, TEncoding.UTF8);
end;

procedure TScriptFormsTests.MakeProject;
begin
  FFolder := TPath.Combine(TPath.GetTempPath, 'lumi-scripts-' + TGUID.NewGuid.ToString);
  Write('tests\AppTests.lumiproj', '{ "main": "AppTests.fpr", "paths": [".", "..\\app"] }');
  Write('tests\AppTests.fpr', 'program AppTests; uses LumiTests; begin RunTests; end.');
  Write('app\BaseUnit.pas', 'unit BaseUnit; interface type TBaseForm = class(TForm) end; implementation end.');
  Write('app\BaseUnit.form', 'format 1'#10#10'form BaseForm: TBaseForm {'#10'  pnlTop: TPanel {'#10'  }'#10'}'#10);
  Write('app\OrderUnit.pas', 'unit OrderUnit; interface uses BaseUnit; type TOrderForm = class(TBaseForm) end; implementation end.');
  Write('app\OrderUnit.form', 'format 1'#10#10'form OrderForm: TOrderForm extends TBaseForm {'#10'  inherited pnlTop {'#10 +
    '    btnSave: TButton {'#10'    }'#10'  }'#10'  Lines: TLinesFrame {'#10'    inherited edtLine {'#10'    }'#10'  }'#10'}'#10);
  Write('app\DataUnit.pas', 'unit DataUnit; interface type TShopData = class(TDataModule) end; implementation end.');
  Write('app\DataUnit.form', 'format 1'#10#10'form ShopData: TShopData {'#10'}'#10);
end;

procedure TScriptFormsTests.RemoveProject;
begin
  TDirectory.Delete(FFolder, True);
end;

function TScriptFormsTests.Parts(const AName: string): string;
begin
  Result := '';
  for var Part in ScriptParts(TPath.Combine(FFolder, AName)) do
    Result := Result + Part.Name + ':' + Part.TypeName + ' ';
end;

procedure TScriptFormsTests.FormsOfEveryFolderWithoutDataModules;
begin
  var Names := '';
  for var Form in ScriptForms(TPath.Combine(FFolder, 'tests')) do
    Names := Names + Form.TypeName + ' ';
  Check.Equal('TBaseForm TOrderForm ', Names);
end;

procedure TScriptFormsTests.TheBasesComponentsComeFirst;
begin
  Check.IsTrue(Parts('app\OrderUnit.form').StartsWith('pnlTop:TPanel btnSave:TButton '));
end;

procedure TScriptFormsTests.InsideAFrameIsNotTheForms;
begin
  Check.Equal('pnlTop:TPanel btnSave:TButton Lines:TLinesFrame ', Parts('app\OrderUnit.form'));
end;

procedure TScriptFormsTests.AScriptIsMadeForAFormOfAnotherFolder;
begin
  var Tests := TPath.Combine(FFolder, 'tests');
  var Files := AddToProject(Tests, 'testscript', 'OrderForm', '', Tests, False);
  Check.Equal(TPath.Combine(Tests, 'OrderForm.test.js'), Files[0]);
  Check.Contains('useForm(''TOrderForm'')', TFile.ReadAllText(Files[0]));
  Check.Equal(1, Length(ProjectTestScripts(Tests)));
  Check.Equal('OrderForm', ScriptTestClass(Files[0]));
end;

initialization
  RegisterTests([TScriptFormsTests]);
end.
