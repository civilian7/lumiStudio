{ What a form's unit reaches when it uses the forms and not Vcl.Controls: the members of every control (Controls,
  ClientToScreen, Repaint) are a helper's, which Vcl.WinForms has to pass on. That this unit compiles is most of the test. }
unit FormMembersTests;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  fpcunit,
  testregistry,
  OwnDesktop,
  Vcl.Forms,
  Vcl.Panel;
{$ENDREGION}

type
  TPlainForm = class(TForm)
  public
    function PanelsIn: Integer;
    function OriginThereAndBack: TPoint;
    procedure DrawAgain;
  end;

  TFormMembersTests = class(TTestCase)
  published
    procedure ControlMembers_AreAFormsWithoutVclControls;
    procedure OwnMembers_ComeBeforeTheHelpers;
  end;

implementation

function TPlainForm.PanelsIn: Integer;
begin
  Result := 0;
  for var I := 0 to ControlCount - 1 do
    if Controls[I] is TPanel then
      Inc(Result);
end;

function TPlainForm.OriginThereAndBack: TPoint;
begin
  Result := ScreenToClient(ClientToScreen(Point(0, 0)));
end;

procedure TPlainForm.DrawAgain;
begin
  Realign;
  Refresh;
  Repaint;
  Update;
end;

procedure TFormMembersTests.ControlMembers_AreAFormsWithoutVclControls;
begin
  var Form := TPlainForm.CreateNew(nil);
  try
    TPanel.Create(Form).Parent := Form;
    TPanel.Create(Form).Parent := Form;
    AssertEquals('the panels on the form', 2, Form.PanelsIn);
    AssertEquals('x there and back', 0, Form.OriginThereAndBack.X);
    AssertEquals('y there and back', 0, Form.OriginThereAndBack.Y);
    Form.DrawAgain;
  finally
    Form.Free;
  end;
end;

procedure TFormMembersTests.OwnMembers_ComeBeforeTheHelpers;
begin
  var Form := TPlainForm.CreateNew(nil);
  try
    Form.ShowHint := True;
    AssertTrue('ShowHint is kept', Form.ShowHint);
    Form.SetBounds(30, 40, 300, 200);
    AssertEquals('Left', 30, Form.Left);
    AssertEquals('Top', 40, Form.Top);
    AssertEquals('Width', 300, Form.Width);
  finally
    Form.Free;
  end;
end;

initialization
  RegisterTest(TFormMembersTests);

end.
