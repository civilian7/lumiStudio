unit WindowErrorTests;

{ An exception out of a form's message handler while the tests run: the test's error, not a window that waits for
  somebody (run it with lumi tests --hidden). What a test does itself with such an exception stays as it was. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, LumiTests, Vcl.Forms, Vcl.Timers;
{$ENDREGION}

type
  [Tests]
  TWindowErrorTests = class
  strict private
    FForm: TForm;
    FSeen: string;
    FTicks: Integer;
    procedure OpenInner(ASender: TObject);
    procedure CloseAtThird(ASender: TObject);
    function TimerOn(AForm: TForm; AOnTimer: TNotifyEvent): TTimer;
    procedure Break_(ASender: TObject);
    procedure Listen(ASender: TObject; E: Exception);
    { a modal form whose timer raises; the notes of the test, taken back }
    function ErrorOfModal: string;
  public
    [Setup]
    procedure Prepare;
    [TearDown]
    procedure Clean;
    [Test]
    procedure ModalEndsAndTells;
    [Test]
    procedure ModalInModal;
    [Test]
    procedure OnExceptionIsAsked;
    [Test]
    procedure TheNextModalRuns;
  end;

implementation

procedure TWindowErrorTests.Prepare;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(100, 100, 300, 200);
end;

procedure TWindowErrorTests.Clean;
begin
  Application.OnException := nil;
  FreeAndNil(FForm);
end;

procedure TWindowErrorTests.Break_(ASender: TObject);
begin
  (ASender as TTimer).Enabled := False;
  raise EInvalidOperation.Create('from the timer');
end;

procedure TWindowErrorTests.Listen(ASender: TObject; E: Exception);
begin
  FSeen := E.Message;
  FForm.ModalResult := mrYes;
end;

function TWindowErrorTests.TimerOn(AForm: TForm; AOnTimer: TNotifyEvent): TTimer;
begin
  Result := TTimer.Create(AForm);
  Result.Interval := 20;
  Result.OnTimer := AOnTimer;
  Result.Enabled := True;
end;

procedure TWindowErrorTests.OpenInner(ASender: TObject);
begin
  (ASender as TTimer).Enabled := False;
  FSeen := ErrorOfModal;
end;

procedure TWindowErrorTests.CloseAtThird(ASender: TObject);
begin
  Inc(FTicks);
  if FTicks = 3 then
    FForm.ModalResult := mrOk;
end;

function TWindowErrorTests.ErrorOfModal: string;
begin
  TimerOn(FForm, Break_);
  var Mark := TTestNotes.Mark;
  FForm.ShowModal;
  Result := '';
  var Failures := TTestNotes.Failures;
  if Length(Failures) > Mark then
    Result := Failures[Mark].Text + ' in ' + Failures[Mark].UnitName;
  TTestNotes.Return(Mark);
end;

procedure TWindowErrorTests.ModalEndsAndTells;
begin
  Check.Equal('EInvalidOperation: from the timer in WindowErrorTests', ErrorOfModal);
end;

procedure TWindowErrorTests.ModalInModal;
begin
  { the outer one's loop ends as well: nobody would close it }
  var Outer := autofree TForm.CreateNew(nil);
  TimerOn(Outer, OpenInner);
  Outer.ShowModal;
  Check.Contains('from the timer', FSeen);
end;

procedure TWindowErrorTests.OnExceptionIsAsked;
begin
  Application.OnException := Listen;
  Check.Equal('', ErrorOfModal);
  Check.Equal('from the timer', FSeen);
  Check.Equal(mrYes, FForm.ModalResult);
end;

procedure TWindowErrorTests.TheNextModalRuns;
begin
  { an earlier test's error does not end this one's form }
  TimerOn(FForm, CloseAtThird);
  Check.Equal(mrOk, FForm.ShowModal);
  Check.Equal(3, FTicks);
end;

initialization
  RegisterTests([TWindowErrorTests]);
end.
