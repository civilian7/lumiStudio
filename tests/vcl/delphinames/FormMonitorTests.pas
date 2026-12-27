/// <summary>TForm.Monitor: the monitor a form is on, with and without a window of its own.</summary>
unit FormMonitorTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.TypInfo,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinForms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.Buttons,
  Vcl.Edit,
  Vcl.Base.StdCtrls,
  Vcl.FormFile,
  Vcl.FormFile.Design;
{$ENDREGION}

type
  TFormMonitorTests = class(TTestCase)
  private
    procedure CheckOwnPlace(const Area: TRect);
  published
    procedure WithoutAWindow;
    procedure WithAWindow;
    procedure MdiChild;
    procedure DefaultMonitor_OpensOnTheMainForms;
    procedure DefaultMonitor_LeavesAPlaceOfItsOwn;
    procedure FormFile_HasTheThree;
    procedure BorderWidth_IsAroundTheAlignedChildren;
    procedure BorderWidth_LeavesTheCaptionBarAtTheEdge;
    procedure ShowHint_IsWhatTheChildrenFollow;
    procedure ShowHint_AfterAnErrorFollowsAgain;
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

{ on every monitor there is: the main form there, another form opened }
procedure TFormMonitorTests.DefaultMonitor_OpensOnTheMainForms;
begin
  { an unattended form that Windows places stands outside the screens }
  var WasUnattended := Application.Unattended;
  Application.Unattended := False;
  var Before := Vcl.WinForms.Application.MainForm;
  var Main := TForm.CreateNew(nil);
  try
    Main.ShowActivated := False;
    Application.SetMainForm(Main);
    for var I := 0 to Screen.MonitorCount - 1 do
    begin
      var Area := Screen.Monitors[I].WorkareaRect;
      Main.SetBounds(Area.Left + 40, Area.Top + 40, 300, 200);
      Main.Show;
      SetWindowPos(Main.Handle, 0, Area.Left + 40, Area.Top + 40, 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
      for var Position in [poDefaultPosOnly, poScreenCenter] do
      begin
        var Form := TForm.CreateNew(nil);
        try
          Form.Width := 200;
          Form.Height := 100;
          Form.Position := Position;
          Form.DefaultMonitor := dmMainForm;
          Form.ShowActivated := False;
          Form.Show;
          Chk.IsTrue(Form.Monitor = Screen.Monitors[I], Format('monitor %d at %d, position %d, main at %d, the form at %d %d', [I, Area.Left, Ord(Position),
            Main.Monitor.Left, Form.Monitor.Left, Form.Left]));
          var Place: TRect;
          GetWindowRect(Form.Handle, Place);
          if Position = poScreenCenter then
            Chk.IsTrue(Abs((Place.Left + Place.Right) - (Area.Left + Area.Right)) <= 2, Format('in its middle: %d-%d of %d-%d', [Place.Left, Place.Right,
              Area.Left, Area.Right]));
        finally
          Form.Free;
        end;
      end;
      Main.Hide;
    end;
  finally
    Application.Unattended := WasUnattended;
    Application.SetMainForm(Before);
    Main.Free;
  end;
end;

procedure TFormMonitorTests.DefaultMonitor_LeavesAPlaceOfItsOwn;
begin
  var WasUnattended := Application.Unattended;
  Application.Unattended := False;
  try
    for var I := 0 to Screen.MonitorCount - 1 do
      CheckOwnPlace(Screen.Monitors[I].WorkareaRect);
  finally
    Application.Unattended := WasUnattended;
  end;
end;

procedure TFormMonitorTests.CheckOwnPlace(const Area: TRect);
begin
  var Form := TForm.CreateNew(nil);
  try
    Form.DefaultMonitor := dmPrimary;
    Form.ShowActivated := False;
    Form.Position := poDesigned;
    Form.SetBounds(Area.Left + 60, Area.Top + 50, 200, 100);
    Form.Show;
    var Place: TRect;
    GetWindowRect(Form.Handle, Place);
    Chk.AreEqual(Area.Left + 60, Place.Left, 'given');
    Chk.AreEqual(Area.Top + 50, Place.Top);
  finally
    Form.Free;
  end;

  { moved between the window's making and its showing }
  Form := TForm.CreateNew(nil);
  try
    Form.DefaultMonitor := dmPrimary;
    Form.ShowActivated := False;
    Form.Position := poDefaultPosOnly;
    Form.Width := 200;
    Form.HandleNeeded;
    SetWindowPos(Form.Handle, 0, Area.Left + 70, Area.Top + 70, 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
    Form.Show;
    var Place: TRect;
    GetWindowRect(Form.Handle, Place);
    Chk.AreEqual(Area.Left + 70, Place.Left, 'moved');
  finally
    Form.Free;
  end;
end;

type
  TBorderedTestForm = class(TForm)
  end;

procedure TFormMonitorTests.FormFile_HasTheThree;
begin
  var Form := TBorderedTestForm.CreateNew(nil);
  try
    var Saved := SaveFormFile(Form);
    for var Name in ['ShowHint', 'BorderWidth', 'DefaultMonitor'] do
      Chk.IsFalse(Saved.Contains(Name), 'the usual is not written: ' + Saved);

    LoadFormText(Form, 'format 1' + #10 + 'form Form: TBorderedTestForm {' + #10 + 'ShowHint = true' + #10 +
      'BorderWidth = 7' + #10 + 'DefaultMonitor = dmPrimary' + #10 + '}', 'bordered.form');
    Chk.IsTrue(Form.ShowHint);
    Chk.AreEqual(7, Form.BorderWidth);
    Chk.IsTrue(Form.DefaultMonitor = dmPrimary);
    Saved := SaveFormFile(Form);
    for var Line in ['ShowHint = true', 'BorderWidth = 7', 'DefaultMonitor = dmPrimary'] do
      Chk.IsTrue(Saved.Contains(Line), Line + ': ' + Saved);
  finally
    Form.Free;
  end;
end;

procedure TFormMonitorTests.BorderWidth_IsAroundTheAlignedChildren;
begin
  var Form := TForm.CreateNew(nil);
  try
    Form.SetBounds(0, 0, 400, 300);
    var Top := TPanel.Create(Form);
    Top.Parent := Form;
    Top.Height := 30;
    Top.Align := alTop;
    var Rest := TPanel.Create(Form);
    Rest.Parent := Form;
    Rest.Align := alClient;
    var Free := TPanel.Create(Form);
    Free.Parent := Form;
    Free.SetBounds(3, 4, 20, 20);

    Form.BorderWidth := 10;
    Chk.IsTrue(Top.BoundsRect = Rect(10, 10, 390, 40), 'the top one');
    Chk.IsTrue(Rest.BoundsRect = Rect(10, 40, 390, 290), 'the rest');
    Chk.IsTrue(Free.BoundsRect = Rect(3, 4, 23, 24), 'one not aligned');

    Form.BorderWidth := -5;
    Chk.AreEqual(0, Form.BorderWidth);
    Chk.IsTrue(Top.BoundsRect = Rect(0, 0, 400, 30), 'none');
  finally
    Form.Free;
  end;
end;

procedure TFormMonitorTests.BorderWidth_LeavesTheCaptionBarAtTheEdge;
begin
  var Form := TFramelessForm.CreateNew(nil);
  try
    Form.SetBounds(0, 0, 400, 300);
    var Rest := TPanel.Create(Form);
    Rest.Parent := Form;
    Rest.Align := alClient;
    var Bar := Form.CaptionBar.BoundsRect;
    var Before := Rest.BoundsRect;

    Form.BorderWidth := 10;
    Chk.IsTrue(Form.CaptionBar.BoundsRect = Bar, 'the bar stays');
    Chk.AreEqual(Before.Top + 10, Rest.Top, 'below it');
    Chk.AreEqual(Before.Left + 10, Rest.Left);
    Chk.AreEqual(Before.Bottom - 10, Rest.BoundsRect.Bottom);
  finally
    Form.Free;
  end;
end;

procedure TFormMonitorTests.ShowHint_IsWhatTheChildrenFollow;
begin
  var Form := TForm.CreateNew(nil);
  try
    var Panel := TPanel.Create(Form);
    Panel.Parent := Form;
    var Button := TButton.Create(Form);
    Button.Parent := Panel;
    var Picture := TImage.Create(Form);
    Picture.Parent := Panel;
    Chk.IsFalse(Button.ShowHint or Picture.ShowHint, 'off at first');

    Form.ShowHint := True;
    Chk.IsTrue(Button.ShowHint and Picture.ShowHint, 'the form''s, through the panel');
    Chk.IsFalse(IsStoredProp(Button, 'ShowHint') or IsStoredProp(Picture, 'ShowHint'), 'nothing of their own');

    Button.ShowHint := False;
    Chk.IsFalse(Button.ParentShowHint or Button.ShowHint, 'its own now');
    Button.ParentShowHint := True;
    Chk.IsTrue(Button.ShowHint, 'following again');
    Button.ParentShowHint := False;
    Form.ShowHint := False;
    Chk.IsTrue(Button.ShowHint, 'what it was following stays');
  finally
    Form.Free;
  end;
end;

procedure TFormMonitorTests.ShowHint_AfterAnErrorFollowsAgain;
begin
  var Form := TForm.CreateNew(nil);
  try
    var Edit := TEdit.Create(Form);
    Edit.Parent := Form;
    Edit.ErrorText := 'wrong';
    Chk.IsTrue(Edit.ShowHint);
    Edit.ErrorText := '';
    Chk.IsTrue(Edit.ParentShowHint and not Edit.ShowHint);
  finally
    Form.Free;
  end;
end;

initialization
  RegisterTest(TFormMonitorTests);

end.
