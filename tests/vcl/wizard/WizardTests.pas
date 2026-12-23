/// <summary>TWizard: steps that go away, a form file, Enter, and steps left out (2026-12-23).</summary>
unit WizardTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Color,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.FormFile,
  Vcl.FormFile.Design,
  Vcl.Wizard;
{$ENDREGION}

type
  { what a screen reader hears of the wizard }
  TOpenWizard = class(TWizard)
  public
    function Spoken: string;
  end;

  { Enter as the window hands it to a form }
  TKeyForm = class(TForm)
  published
    Steps: TWizard;
    Page1: TWizardPage;
    Page2: TWizardPage;
    Page3: TWizardPage;
    Page4: TWizardPage;
    Page5: TWizardPage;
  public
    function Press(AKey: Word): Boolean;
  end;

  { the color a control on it takes for its own background }
  TOpenChild = class(TCustomControl)
  public
    function Behind: TColor;
  end;

  TWizardTests = class(TTestCase)
  strict private
    FForm: TKeyForm;
    FWizard: TOpenWizard;
    FFinished: Integer;
    procedure Finish(ASender: TObject);
    procedure CheckOnlyActiveShown(const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure FormFreed_AtTheLastStep;
    procedure FormFreed_InTheMiddleOfASlide;
    procedure EarlierStepFreed_KeepsTheActiveOne;
    procedure ActiveStepFreed_ShowsTheNext;
    procedure LastActiveStepFreed_ShowsTheOneBefore;
    procedure AllStepsFreed_StartsAgain;
    procedure BackDuringASlide_ShowsOnlyTheActiveStep;
    procedure FormFile_KeepsStepsAndTheActiveOne;
    procedure DefaultButton_IsTheOneShown;
    procedure Enter_GoesOnAndFinishes;
    procedure HiddenStep_IsNotCounted;
    procedure ChildrenStandOnThePaintedColor;
  end;

implementation

function TOpenWizard.Spoken: string;
begin
  Result := UIAValue;
end;

function TOpenChild.Behind: TColor;
begin
  Result := ParentBgColor;
end;

function TKeyForm.Press(AKey: Word): Boolean;
begin
  Result := DialogKey(AKey);
end;

procedure TWizardTests.SetUp;
begin
  inherited;
  FFinished := 0;
  FForm := TKeyForm.CreateNew(nil);
  FForm.ClientWidth := 700;
  FForm.ClientHeight := 500;
  FWizard := TOpenWizard.Create(FForm);
  FWizard.Name := 'Steps';
  FWizard.Parent := FForm;
  FWizard.Transition := wtNone;
  FWizard.OnFinish := Finish;
  for var I := 1 to 5 do
    FWizard.AddPage('Step ' + IntToStr(I)).Name := 'Page' + IntToStr(I);
  FForm.HandleNeeded;
  FWizard.HandleNeeded;
end;

procedure TWizardTests.ChildrenStandOnThePaintedColor;
begin
  { a color of its own that nothing paints: what a child must not take }
  FWizard.Color := clFuchsia;
  FWizard.Pages[0].Color := clFuchsia;
  var OnPage := TOpenChild.Create(FForm);
  OnPage.Parent := FWizard.Pages[0];
  Chk.IsTrue(OnPage.Behind <> clFuchsia, 'on a page');
  var OnWizard := TOpenChild.Create(FForm);
  OnWizard.Parent := FWizard;
  Chk.IsTrue(OnWizard.Behind <> clFuchsia, 'on the wizard');
end;

procedure TWizardTests.TearDown;
begin
  FreeAndNil(FForm);
  inherited;
end;

procedure TWizardTests.Finish(ASender: TObject);
begin
  Inc(FFinished);
end;

procedure TWizardTests.CheckOnlyActiveShown(const AWhat: string);
begin
  for var I := 0 to FWizard.PageCount - 1 do
    Chk.IsTrue(FWizard.Pages[I].Visible = (I = FWizard.ActiveIndex), AWhat + ': ' + FWizard.Pages[I].Title);
end;

procedure TWizardTests.FormFreed_AtTheLastStep;
begin
  FWizard.ActiveIndex := 4;
  FreeAndNil(FForm);
  Chk.IsTrue(FForm = nil, 'freed without an exception');
end;

procedure TWizardTests.FormFreed_InTheMiddleOfASlide;
begin
  FWizard.Transition := wtSlide;
  FWizard.GoNext;
  FWizard.GoNext;
  FreeAndNil(FForm);
  { a slide's end that comes late has nothing to touch }
  Sleep(300);
  Application.ProcessMessages;
  Chk.IsTrue(FForm = nil, 'freed without an exception');
end;

procedure TWizardTests.EarlierStepFreed_KeepsTheActiveOne;
begin
  FWizard.ActiveIndex := 3;
  var Active := FWizard.ActivePage;
  FWizard.Pages[0].Free;
  Chk.IsTrue(FWizard.ActivePage = Active, 'the same step');
  Chk.AreEqual(2, FWizard.ActiveIndex);
  CheckOnlyActiveShown('after');
end;

procedure TWizardTests.ActiveStepFreed_ShowsTheNext;
begin
  FWizard.ActiveIndex := 1;
  FWizard.Pages[2].PageVisible := False;
  FWizard.ActivePage.Free;
  Chk.AreEqual('Step 4', FWizard.ActivePage.Title);
  CheckOnlyActiveShown('after');
end;

procedure TWizardTests.LastActiveStepFreed_ShowsTheOneBefore;
begin
  FWizard.ActiveIndex := 4;
  FWizard.ActivePage.Free;
  Chk.AreEqual('Step 4', FWizard.ActivePage.Title);
  CheckOnlyActiveShown('after');
  Chk.IsTrue(FWizard.BtnFinish.Visible, 'the last step now');
end;

procedure TWizardTests.AllStepsFreed_StartsAgain;
begin
  while FWizard.PageCount > 0 do
    FWizard.Pages[0].Free;
  Chk.AreEqual(-1, FWizard.ActiveIndex);
  FWizard.AddPage('Again');
  Chk.AreEqual(0, FWizard.ActiveIndex);
  CheckOnlyActiveShown('after');
end;

procedure TWizardTests.BackDuringASlide_ShowsOnlyTheActiveStep;
begin
  FForm.Show;
  FWizard.Transition := wtSlide;
  FWizard.TransitionMs := 100;
  FWizard.GoNext;
  FWizard.GoBack;
  var Deadline := GetTickCount64 + 600;
  while GetTickCount64 < Deadline do
  begin
    Application.ProcessMessages;
    Sleep(5);
  end;
  Chk.AreEqual(0, FWizard.ActiveIndex);
  CheckOnlyActiveShown('after');
end;

procedure TWizardTests.FormFile_KeepsStepsAndTheActiveOne;
begin
  { the active step is named before the steps are there }
  var Text := 'format 1'#10'form Root : TKeyForm {'#10'  Steps: TWizard {'#10'    ActiveIndex = 3'#10;
  for var I := 1 to 5 do
    Text := Text + Format('    Page%d: TWizardPage {'#10'      Title = "Step %d"'#10'%s    }'#10, [I, I,
      if I = 2 then '      PageVisible = false'#10 else '']);
  Text := Text + '  }'#10'}'#10;

  var Read := TKeyForm.CreateNew(nil);
  try
    LoadFormText(Read, Text, 'wizard.form');
    Chk.IsTrue(Read.FindComponent('Steps') is TWizard, Text);
    var Wizard := Read.FindComponent('Steps') as TWizard;
    Chk.AreEqual(5, Wizard.PageCount);
    Chk.AreEqual(3, Wizard.ActiveIndex);
    for var I := 0 to 4 do
    begin
      Chk.AreEqual('Step ' + IntToStr(I + 1), Wizard.Pages[I].Title);
      Chk.IsTrue(Wizard.Pages[I].Visible = (I = 3), 'only the fourth is shown');
    end;
    Chk.IsFalse(Wizard.Pages[1].PageVisible, 'the second stays left out');
  finally
    Read.Free;
  end;
end;

procedure TWizardTests.DefaultButton_IsTheOneShown;
begin
  Chk.IsTrue(FWizard.BtnNext.Visible and FWizard.BtnNext.Default, 'Next');
  Chk.IsFalse(FWizard.BtnFinish.Default, 'not Finish');
  FWizard.ActiveIndex := 4;
  Chk.IsTrue(FWizard.BtnFinish.Visible and FWizard.BtnFinish.Default, 'Finish');
  Chk.IsFalse(FWizard.BtnNext.Default, 'not Next');
end;

procedure TWizardTests.Enter_GoesOnAndFinishes;
begin
  FForm.Show;
  for var I := 1 to 5 do
    Chk.IsTrue(FForm.Press(VK_RETURN), 'taken');
  Chk.AreEqual(4, FWizard.ActiveIndex);
  Chk.AreEqual(1, FFinished);
end;

procedure TWizardTests.HiddenStep_IsNotCounted;
begin
  Chk.AreEqual('1 / 5', FWizard.Spoken);
  FWizard.Pages[1].PageVisible := False;
  FWizard.GoNext;
  Chk.AreEqual(2, FWizard.ActiveIndex);
  Chk.AreEqual('2 / 4', FWizard.Spoken);
end;

initialization
  RegisterFormClasses([TWizard, TWizardPage]);
  RegisterTest(TWizardTests);

end.
