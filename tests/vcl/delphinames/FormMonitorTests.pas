/// <summary>TForm.Monitor: the monitor a form is on, with and without a window of its own.</summary>
unit FormMonitorTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.Types,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Forms;
{$ENDREGION}

type
  TFormMonitorTests = class(TTestCase)
  published
    procedure WithoutAWindow;
    procedure WithAWindow;
    procedure MdiChild;
  end;

implementation

procedure TFormMonitorTests.WithoutAWindow;
begin
  var Form := TForm.CreateNew(nil);
  try
    Chk.IsTrue(Form.Monitor = Screen.PrimaryMonitor, 'not placed: the primary one');
    Chk.IsFalse(Form.HandleAllocated, 'asking makes no window');
    for var I := 0 to Screen.MonitorCount - 1 do
    begin
      var Place := Screen.Monitors[I].BoundsRect;
      Form.SetBounds(Place.Left + 100, Place.Top + 100, 200, 100);
      Chk.IsTrue(Form.Monitor = Screen.Monitors[I], 'placed on ' + IntToStr(I));
    end;
    Form.SetBounds(-30000, -30000, 200, 100);
    Chk.IsNotNull(Form.Monitor, 'outside: the nearest');
  finally
    Form.Free;
  end;
end;

procedure TFormMonitorTests.WithAWindow;
begin
  var Form := TForm.CreateNew(nil);
  try
    Form.SetBounds(100, 100, 200, 100);
    Form.HandleNeeded;
    for var I := 0 to Screen.MonitorCount - 1 do
    begin
      var Place := Screen.Monitors[I].BoundsRect;
      SetWindowPos(Form.Handle, 0, Place.Left + 100, Place.Top + 100, 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
      Chk.IsTrue(Form.Monitor = Screen.Monitors[I], 'on ' + IntToStr(I));
      Chk.IsTrue(Form.Monitor.WorkareaRect.Width > 0, 'its work area');
    end;
  finally
    Form.Free;
  end;
end;

procedure TFormMonitorTests.MdiChild;
begin
  var Main := TForm.CreateNew(nil);
  var Before := Vcl.WinForms.Application.MainForm;
  try
    Main.FormStyle := fsMDIForm;
    Main.SetBounds(50, 50, 600, 400);
    Application.SetMainForm(Main);
    Main.Show;
    var Child := TForm.CreateNew(Main);
    Child.FormStyle := fsMDIChild;
    Child.SetBounds(20, 20, 200, 150);
    Chk.IsTrue(Child.Monitor = Main.Monitor, 'the main form''s');
    Chk.IsTrue(Child.Monitor <> nil, 'one');
  finally
    Application.SetMainForm(Before);
    Main.Free;
  end;
end;

initialization
  RegisterTest(TFormMonitorTests);

end.
