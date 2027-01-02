unit ModalTests;

{ Testing.Modal: modal windows answered before they open, and what a test hears that did not answer them (run it with
  lumi tests --hidden). }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.UITypes, Vcl.Forms, LumiTests, Testing.Modal, DeskUnit, CustomerUnit;
{$ENDREGION}

type
  [Tests]
  TModalTests = class
  strict private
    FForm: TDeskForm;
    { what the test says when AAction fails it; '' it does not. The failure is taken back }
    function FailureOf(const AAction: TProc): string;
  public
    [Setup]
    procedure Prepare;
    [TearDown]
    procedure Clean;
    [Test]
    [TestData(mrYes, 'deleted')]
    [TestData(mrNo, 'kept')]
    procedure MessageBox(AAnswer: Integer; const AState: string);
    [Test]
    procedure FormIsFilledIn;
    [Test]
    procedure WindowOverWindow;
    [Test]
    procedure AnswersInAnyOrder;
    [Test]
    procedure FilesAreChosen;
    [Test]
    procedure NobodyAnswers;
    [Test]
    procedure NoSuchButton;
    [Test]
    procedure RefusesToClose;
    [Test]
    procedure CheckInAnAnswer;
    [Test]
    procedure InlineGoesWithTheFailure;
  end;

implementation

procedure TModalTests.Prepare;
begin
  FForm := TDeskForm.Create(nil);
  FForm.Show;
end;

procedure TModalTests.Clean;
begin
  FreeAndNil(FForm);
end;

function TModalTests.FailureOf(const AAction: TProc): string;
begin
  Result := '';
  Modal.Watch;
  var Mark := TTestNotes.Mark;
  try
    AAction();
  except
    on ECheckFailed do;
  end;
  var Failures := TTestNotes.Failures;
  if Length(Failures) > Mark then
    Result := Failures[Mark].UnitName + ' ' + Failures[Mark].Text;
  TTestNotes.Return(Mark);
end;

procedure TModalTests.MessageBox(AAnswer: Integer; const AState: string);
begin
  Modal.Answer('Delete the order?', AAnswer);
  FForm.btnDelete.Click;
  Check.Equal(AState, FForm.lblState.Caption);
end;

procedure TModalTests.FormIsFilledIn;
begin
  Modal.Answer<TCustomerDialog>(procedure(ADialog: TCustomerDialog)
    begin
      ADialog.edtName.Text := 'Kim';
      ADialog.btnOk.Click;
    end);
  FForm.btnCustomer.Click;
  Check.Equal('Kim', FForm.lblState.Caption);
end;

procedure TModalTests.WindowOverWindow;
begin
  Modal.Answer<TCustomerDialog>(procedure(ADialog: TCustomerDialog)
    begin
      ADialog.edtName.Text := 'Kim';
      ADialog.btnCancel.Click;
    end);
  Modal.Answer('Discard Kim?', mrYes);
  FForm.btnCustomer.Click;
  Check.Equal('cancelled', FForm.lblState.Caption);
end;

procedure TModalTests.AnswersInAnyOrder;
begin
  Modal.Answer('Try again?', mrCancel);
  Modal.Answer('Delete the order?', mrYes);
  FForm.btnDelete.Click;
  Check.Equal('deleted', FForm.lblState.Caption);
  FForm.btnBox.Click;
  Check.Equal('given up', FForm.lblState.Caption);
end;

procedure TModalTests.FilesAreChosen;
begin
  Modal.AnswerFile(['C:\orders\1.csv']);
  FForm.btnOpen.Click;
  Check.Equal('C:\orders\1.csv of 1', FForm.lblState.Caption);
end;

procedure TModalTests.NobodyAnswers;
begin
  Check.Equal('ModalTests a window nobody answers: TTaskDialog "' + Application.Title + '": Delete the order? (no, yes)',
    FailureOf(() => FForm.btnDelete.Click));
  Check.Equal('', FForm.lblState.Caption);
  Check.Equal('ModalTests a window nobody answers: a file dialog', FailureOf(() => FForm.btnOpen.Click));
  Check.Equal(0, Application.ModalLevel);
  Check.IsTrue(FForm.Enabled);
end;

procedure TModalTests.NoSuchButton;
begin
  Modal.Answer('Delete the order?', mrRetry);
  Check.Contains('no button "retry": TTaskDialog', FailureOf(() => FForm.btnDelete.Click));
  Modal.Answer('Try again?', mrYes);
  Check.Equal('ModalTests no button "yes": MessageBox "Desk": Try again? (retry, cancel)', FailureOf(() => FForm.btnBox.Click));
end;

procedure TModalTests.RefusesToClose;
begin
  { OnCloseQuery refuses OK without a name }
  Modal.Answer('TCustomerDialog', mrOk);
  Check.Contains('still open 5 s after its answer: TCustomerDialog "Customer"', FailureOf(() => FForm.btnCustomer.Click));
end;

procedure TModalTests.CheckInAnAnswer;
begin
  Modal.Answer<TCustomerDialog>(procedure(ADialog: TCustomerDialog)
    begin
      Check.Equal('Kim', ADialog.edtName.Text);
    end);
  Check.Contains('ModalTests', FailureOf(() => FForm.btnCustomer.Click));
  Check.Equal(0, Application.ModalLevel);
end;

procedure TModalTests.InlineGoesWithTheFailure;
begin
  Check.Contains('a window nobody answers: TInlineDialog', FailureOf(() => FForm.btnInline.Click));
  Check.IsFalse(FForm.dlgPart.IsOpen);
  Check.IsTrue(FForm.btnDelete.Enabled);
end;

initialization
  RegisterTests([TModalTests]);
end.
