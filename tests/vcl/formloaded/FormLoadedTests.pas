{ Constructor, Loaded, OnCreate and OnShow of a form, a form derived from it, a frame and a data module, against what the
  same classes did in Delphi 13 (2026-12-28): the file is read inside the inherited constructor, the root is told Loaded
  first, then each component, a child before its parent, a frame before what is on it. }
unit FormLoadedTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.Base.ExtCtrls,
  Vcl.FormFile,
  Vcl.Panel,
  Vcl.Frame,
  Vcl.LayoutForm,
  Vcl.Forms;
{$ENDREGION}

type
  TProbe = class(TPanel)
  protected
    procedure Loaded; override;
  end;

  TPart = class(TComponent)
  protected
    procedure Loaded; override;
  end;

  TPieceFrame = class(Vcl.Frame.TFrame)
  published
    FA: TProbe;
    FB: TProbe;
    FP: TPart;
  protected
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TBaseForm = class(TForm)
  published
    A: TProbe;
    B: TProbe;
    C: TProbe;
    D: TPart;
    Fr: TPieceFrame;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
  protected
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TDerForm = class(TBaseForm)
  published
    E: TProbe;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  { Delphi's own TDataModule, as converted code has it (its uses names System.Classes) }
  TOrderModule = class(System.Classes.TDataModule)
  published
    P: TPart;
    Q: TPart;
    procedure DataCreate(Sender: TObject);
  protected
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  { the one File > New > Data Module makes }
  TPlatformModule = class(Vcl.Base.ExtCtrls.TDataModule)
  published
    P: TPart;
    procedure DataCreate(Sender: TObject);
  protected
    procedure Loaded; override;
  end;

  { without a file }
  TCodeModule = class(Vcl.Base.ExtCtrls.TDataModule);

  TWrongForm = class(TForm)
  published
    X: TProbe;
  protected
    procedure Loaded; override;
  end;

  TFormLoadedTests = class(TTestCase)
  protected
    procedure SetUp; override;
  published
    procedure Form_IsReadInItsConstructor;
    procedure DerivedForm_IsToldOnce;
    procedure Frame_MadeInCode;
    procedure DataModule_OfDelphi;
    procedure DataModule_OfThePlatform;
    procedure CreateNew_ReadsNoFile;
    procedure CreateForm_SetsTheVariableFirst;
    procedure LayoutForm_CanBeTheMainForm;
    procedure WrongFile_IsNotToldLoaded;
    procedure Components_AreTheApplicationsOnly;
    procedure Commands_KeepTheirShortcuts;
  end;

implementation

{$REGION 'uses'}
uses
  System.UITypes,
  Vcl.Base.Forms,
  Vcl.ShortCuts,
  Vcl.ActionList;
{$ENDREGION}

var
  Steps: string;
  MadeForm: TBaseForm;
  WasSet: Boolean;

{ "name.what", "*" while it is loading; "+n": n of its components still are }
procedure Say(AComponent: TComponent; const AWhat: string);
begin
  var Count := 0;
  for var I := 0 to AComponent.ComponentCount - 1 do
    if csLoading in AComponent.Components[I].ComponentState then
      Inc(Count);
  Steps := Steps + (if Steps = '' then '' else ' ') + AComponent.Name + '.' + AWhat +
    (if csLoading in AComponent.ComponentState then '*' else '') + (if Count > 0 then '+' + Count.ToString else '');
end;

procedure TProbe.Loaded;
begin
  inherited;
  Say(Self, 'Loaded');
end;

procedure TPart.Loaded;
begin
  inherited;
  Say(Self, 'Loaded');
end;

constructor TPieceFrame.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Say(Self, if Assigned(FA) and Assigned(FB) and Assigned(FP) then 'made' else 'empty');
end;

procedure TPieceFrame.Loaded;
begin
  inherited;
  Say(Self, 'Loaded');
end;

constructor TBaseForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Say(Self, if Assigned(A) and Assigned(Fr) then 'made' else 'empty');
end;

procedure TBaseForm.Loaded;
begin
  inherited;
  Say(Self, 'Loaded');
end;

procedure TBaseForm.FormCreate(Sender: TObject);
begin
  WasSet := MadeForm = Self;
  Say(Self, 'OnCreate');
end;

procedure TBaseForm.FormShow(Sender: TObject);
begin
  Say(Self, 'OnShow');
end;

constructor TDerForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Say(Self, if Assigned(E) then 'derived' else 'empty');
  Caption := 'set in code';
end;

constructor TOrderModule.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Say(Self, if Assigned(Q) then 'made' else 'empty');
end;

procedure TOrderModule.Loaded;
begin
  inherited;
  Say(Self, 'Loaded');
end;

procedure TOrderModule.DataCreate(Sender: TObject);
begin
  Say(Self, 'OnCreate');
end;

procedure TPlatformModule.Loaded;
begin
  inherited;
  Say(Self, 'Loaded');
end;

procedure TPlatformModule.DataCreate(Sender: TObject);
begin
  Say(Self, 'OnCreate');
end;

procedure TWrongForm.Loaded;
begin
  inherited;
  Say(Self, 'Loaded');
end;

procedure TFormLoadedTests.SetUp;
begin
  Steps := '';
end;

const
  FormSteps = 'BaseForm.Loaded+5 B.Loaded A.Loaded C.Loaded Fr.Loaded+3 FB.Loaded FA.Loaded FP.Loaded D.Loaded ' +
    'BaseForm.made BaseForm.OnCreate';

procedure TFormLoadedTests.Form_IsReadInItsConstructor;
begin
  var Form := TBaseForm.Create(nil);
  try
    Chk.AreEqual('PieceFrame.made*+3 ' + FormSteps, Steps);
    Steps := '';
    Form.Show;
    Chk.AreEqual('BaseForm.OnShow', Steps);
  finally
    Form.Free;
  end;
end;

procedure TFormLoadedTests.DerivedForm_IsToldOnce;
begin
  var Form := TDerForm.Create(nil);
  try
    Chk.AreEqual('PieceFrame.made*+3 DerForm.Loaded+6 B.Loaded A.Loaded C.Loaded Fr.Loaded+3 FB.Loaded FA.Loaded ' +
      'FP.Loaded D.Loaded E.Loaded DerForm.made DerForm.derived DerForm.OnCreate', Steps);
    Chk.AreEqual('set in code', Form.Caption, 'the constructor''s own lines come after the file');
  finally
    Form.Free;
  end;
end;

procedure TFormLoadedTests.Frame_MadeInCode;
begin
  var Frame := TPieceFrame.Create(nil);
  try
    Chk.AreEqual('PieceFrame.Loaded+3 FB.Loaded FA.Loaded FP.Loaded PieceFrame.made', Steps);
  finally
    Frame.Free;
  end;
end;

procedure TFormLoadedTests.DataModule_OfDelphi;
begin
  var Module := TOrderModule.Create(nil);
  try
    Chk.AreEqual('OrderModule.Loaded+2 P.Loaded Q.Loaded OrderModule.made OrderModule.OnCreate', Steps);
    Chk.AreEqual(90, Module.Width, 'a .dfm has the designer''s size');
  finally
    Module.Free;
  end;
end;

procedure TFormLoadedTests.DataModule_OfThePlatform;
begin
  var Module := TPlatformModule.Create(nil);
  try
    Chk.AreEqual('PlatformModule.Loaded+1 P.Loaded PlatformModule.OnCreate', Steps);
    Chk.AreEqual(100, Module.Width, 'the file''s');
    Chk.AreEqual(240, Module.Height, 'its own');
  finally
    Module.Free;
  end;

  var Code := TCodeModule.Create(nil);
  try
    Chk.AreEqual(320, Code.Width, 'no file is needed');
  finally
    Code.Free;
  end;
end;

procedure TFormLoadedTests.CreateNew_ReadsNoFile;
begin
  var Form := TBaseForm.CreateNew(nil);
  try
    Chk.AreEqual('', Steps);
    Chk.IsTrue(Form.A = nil, 'nothing on it');
  finally
    Form.Free;
  end;
end;

procedure TFormLoadedTests.CreateForm_SetsTheVariableFirst;
begin
  MadeForm := nil;
  Application.CreateForm(TBaseForm, MadeForm);
  try
    Chk.IsTrue(WasSet, 'OnCreate may use the form''s variable');
  finally
    FreeAndNil(MadeForm);
  end;
end;

procedure TFormLoadedTests.LayoutForm_CanBeTheMainForm;
begin
  var Application := Vcl.Base.Forms.Application;
  var Kept := Application.MainForm;
  var Window: TLayoutForm := nil;
  Application.SetMainForm(nil);
  try
    Application.CreateForm(TLayoutForm, Window);
    CheckTrue(Application.MainForm = Window, 'the first form made is the main form');
  finally
    Window.Free;
    Application.SetMainForm(Kept);
  end;
end;

procedure TFormLoadedTests.WrongFile_IsNotToldLoaded;
begin
  Chk.WillRaise(
    procedure
    begin
      TWrongForm.Create(nil);
    end, EFormFileError);
  Chk.AreEqual('', Steps);
end;

{ code from Delphi goes through a form's Components }
procedure TFormLoadedTests.Components_AreTheApplicationsOnly;
begin
  var Plain := autofree TForm.CreateNew(nil);
  Chk.AreEqual(0, Plain.ComponentCount, 'a form');
  Plain.Commands.Add('test.one', 'Ctrl+Alt+F9', '', procedure begin end);
  Chk.AreEqual(0, Plain.ComponentCount, 'with a command');

  { A to D and the frame }
  var Read := autofree TBaseForm.Create(nil);
  Chk.AreEqual(5, Read.ComponentCount, 'from a file');
end;

procedure TFormLoadedTests.Commands_KeepTheirShortcuts;
begin
  var Form := autofree TForm.CreateNew(nil);
  var Other := autofree TForm.CreateNew(nil);
  var Ran := 0;
  Form.Commands.Add('test.one', 'Ctrl+Alt+F9', '', procedure begin Inc(Ran); end);
  Chk.IsTrue(ActionShortCut(Form, TextToShortCut('Ctrl+Alt+F9')));
  Chk.AreEqual(1, Ran);
  Chk.IsFalse(ActionShortCut(Form, TextToShortCut('Ctrl+Alt+F8')), 'another key');
  Chk.IsFalse(ActionShortCut(Other, TextToShortCut('Ctrl+Alt+F9')), 'another form');
end;

initialization
  RegisterFormClasses([TProbe, TPart, TPieceFrame]);
  RegisterFormText(TPieceFrame, '''
    format 1
    form PieceFrame: TPieceFrame {
      FA: TProbe {
        FB: TProbe {
        }
      }
      FP: TPart {
      }
    }
    ''', 'PieceFrame.form');
  RegisterFormText(TBaseForm, '''
    format 1
    form BaseForm: TBaseForm {
      OnCreate = FormCreate
      OnShow = FormShow
      A: TProbe {
        B: TProbe {
        }
      }
      C: TProbe {
      }
      Fr: TPieceFrame {
      }
      D: TPart {
      }
    }
    ''', 'BaseForm.form');
  RegisterFormText(TDerForm, '''
    format 1
    form DerForm: TDerForm extends TBaseForm {
      Caption = "der"
      inherited A {
        E: TProbe {
        }
      }
    }
    ''', 'DerForm.form');
  RegisterFormText(TOrderModule, '''
    format 1
    form OrderModule: TOrderModule {
      Height = 100
      Width = 90
      OnCreate = DataCreate
      P: TPart {
      }
      Q: TPart {
      }
    }
    ''', 'OrderModule.form');
  RegisterFormText(TPlatformModule, '''
    format 1
    form PlatformModule: TPlatformModule {
      Width = 100
      OnCreate = DataCreate
      P: TPart {
      }
    }
    ''', 'PlatformModule.form');
  RegisterFormText(TWrongForm, '''
    format 1
    form WrongForm: TWrongForm {
      X: TProbe {
        NoSuchProperty = 1
      }
    }
    ''', 'WrongForm.form');
  RegisterTest(TFormLoadedTests);

end.
