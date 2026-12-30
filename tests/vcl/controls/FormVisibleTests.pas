{ A form's Visible (Delphi's): False until the form is shown, True shows it, False hides it - and a form file's word. }
unit FormVisibleTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.TypInfo,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.Panel,
  Vcl.FormFile,
  Vcl.FormFile.Design,
  Vcl.FormFile.Surface,
  Vcl.Forms;
{$ENDREGION}

type
  TCountingForm = class(TForm)
  private
    FShows, FHides: Integer;
    FVisibleInCreate: Boolean;
    procedure CreatedHere(ASender: TObject);
    procedure ShownHere(ASender: TObject);
    procedure HiddenHere(ASender: TObject);
  public
    constructor CreateNew(AOwner: TComponent; Dummy: Integer = 0); override;
    constructor Create(AOwner: TComponent); override;
    function OnScreen: Boolean;
  end;

  { its form file says Visible = true }
  TVisibleForm = class(TCountingForm)
  end;

  TFormVisibleTests = class(TTestCase)
  private
    FForm: TCountingForm;
    procedure EndModal;
    procedure OwnedGoes(AIsActive: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure New_IsHidden;
    procedure Default_IsFalse;
    procedure HandleAlone_DoesNotShow;
    procedure SetTrue_ShowsOnce;
    procedure SetFalse_Hides;
    procedure Hide_And_Show_AreRead;
    procedure Close_IsRead;
    procedure Modal_IsVisibleWhileItRuns;
    procedure InAPanel_HasNoWindowOfItsOwn;
    procedure InAPanel_FalseHides;
    procedure HiddenBeforeItsParent_StaysHidden;
    procedure FirstFocus_BeforeItIsShown;
    procedure OwnerMinimized_StaysVisible;
    procedure FormFile_True_ShowsAtTheEnd;
    procedure MainForm_WaitsForRun;
    procedure Designed_IsAValue;
    procedure ActiveClosed_ActivatesItsOwner;
    procedure InactiveClosed_LeavesTheActiveOne;
  end;

implementation

const
  VisibleText = 'format 1' + sLineBreak + 'form VisibleForm: TVisibleForm {' + sLineBreak + '  Visible = true' + sLineBreak + '}';

{ ---- TCountingForm ---- }

constructor TCountingForm.CreateNew(AOwner: TComponent; Dummy: Integer);
begin
  inherited;
  SetBounds(0, 0, 200, 120);
  OnShow := ShownHere;
  OnHide := HiddenHere;
end;

constructor TCountingForm.Create(AOwner: TComponent);
begin
  inherited;
  SetBounds(0, 0, 200, 120);
  OnCreate := CreatedHere;
  OnShow := ShownHere;
  OnHide := HiddenHere;
end;

procedure TCountingForm.CreatedHere(ASender: TObject);
begin
  FVisibleInCreate := OnScreen;
end;

procedure TCountingForm.ShownHere(ASender: TObject);
begin
  Inc(FShows);
end;

procedure TCountingForm.HiddenHere(ASender: TObject);
begin
  Inc(FHides);
end;

function TCountingForm.OnScreen: Boolean;
begin
  Result := HandleAllocated and IsWindowVisible(Handle);
end;

{ ---- TFormVisibleTests ---- }

procedure TFormVisibleTests.SetUp;
begin
  FForm := TCountingForm.CreateNew(nil);
end;

procedure TFormVisibleTests.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TFormVisibleTests.New_IsHidden;
begin
  Chk.IsFalse(FForm.Visible);
  Chk.IsFalse(FForm.Showing);
end;

procedure TFormVisibleTests.Default_IsFalse;
begin
  Chk.AreEqual(0, GetPropInfo(TForm, 'Visible')^.Default);
end;

procedure TFormVisibleTests.HandleAlone_DoesNotShow;
begin
  FForm.HandleNeeded;
  Chk.IsFalse(FForm.Visible);
  Chk.IsFalse(FForm.OnScreen);
end;

procedure TFormVisibleTests.SetTrue_ShowsOnce;
begin
  FForm.Visible := True;
  Chk.IsTrue(FForm.OnScreen, 'on the screen');
  Chk.IsTrue(FForm.Visible);
  FForm.Visible := True;
  Chk.AreEqual(1, FForm.FShows, 'OnShow');
end;

procedure TFormVisibleTests.SetFalse_Hides;
begin
  FForm.Show;
  FForm.Visible := False;
  Chk.IsFalse(FForm.OnScreen, 'off the screen');
  Chk.IsFalse(FForm.Visible);
  FForm.Visible := False;
  FForm.Hide;
  Chk.AreEqual(1, FForm.FHides, 'OnHide');
  FForm.Visible := True;
  Chk.IsTrue(FForm.OnScreen, 'again');
end;

procedure TFormVisibleTests.Hide_And_Show_AreRead;
begin
  FForm.Show;
  Chk.IsTrue(FForm.Visible);
  FForm.Hide;
  Chk.IsFalse(FForm.Visible);
end;

procedure TFormVisibleTests.Close_IsRead;
begin
  FForm.Show;
  FForm.Close;
  Application.ProcessMessages;
  Chk.IsFalse(FForm.Visible);
  FForm.Visible := True;
  Chk.IsTrue(FForm.OnScreen);
end;

procedure TFormVisibleTests.EndModal;
begin
  FForm.Tag := Ord(FForm.Visible);
  FForm.ModalResult := mrOk;
end;

procedure TFormVisibleTests.Modal_IsVisibleWhileItRuns;
begin
  TThread.ForceQueue(nil, EndModal);
  Chk.AreEqual(mrOk, FForm.ShowModal);
  Chk.AreEqual(1, FForm.Tag, 'while modal');
  Chk.IsFalse(FForm.Visible, 'after');
  Chk.AreEqual(1, FForm.FShows, 'OnShow');
  Chk.AreEqual(1, FForm.FHides, 'OnHide');
end;

function CountVisible(AWindow: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  if IsWindowVisible(AWindow) then
    Inc(PInteger(AParam)^);
  Result := True;
end;

function WindowsShown: Integer;
begin
  Result := 0;
  EnumThreadWindows(GetCurrentThreadId, @CountVisible, LPARAM(@Result));
end;

procedure TFormVisibleTests.InAPanel_HasNoWindowOfItsOwn;
begin
  FForm.Show;
  var Holder := TPanel.Create(FForm);
  Holder.Parent := FForm;
  var Before := WindowsShown;
  var Inner := TCountingForm.CreateNew(nil);
  try
    Inner.Parent := Holder;
    Inner.Show;
    Chk.AreEqual(Before, WindowsShown, 'no second window');
    Chk.IsTrue(Inner.Visible);
    Inner.Visible := True;
    Chk.AreEqual(1, Inner.FShows, 'OnShow');
  finally
    Inner.Free;
  end;
end;

procedure TFormVisibleTests.InAPanel_FalseHides;
begin
  FForm.Show;
  var Inner := TCountingForm.CreateNew(nil);
  try
    Inner.Parent := FForm;
    Inner.Visible := True;
    Chk.AreEqual(1, Inner.FShows, 'OnShow');
    Inner.Hide;
    Chk.IsFalse(Inner.Visible);
    Chk.AreEqual(1, Inner.FHides, 'OnHide');
    Chk.IsTrue(FForm.Visible, 'the form around it stays');
  finally
    Inner.Free;
  end;
end;

procedure TFormVisibleTests.HiddenBeforeItsParent_StaysHidden;
begin
  var Inner := TCountingForm.CreateNew(nil);
  try
    Inner.Visible := False;
    Inner.Parent := FForm;
    Chk.IsFalse(Inner.Visible);
  finally
    Inner.Free;
  end;
end;

procedure TFormVisibleTests.FirstFocus_BeforeItIsShown;
begin
  var First := TEdit.Create(FForm);
  First.Parent := FForm;
  var Second := TEdit.Create(FForm);
  Second.Parent := FForm;
  Chk.IsTrue(Second.CanFocus, 'CanFocus');
  Second.SetFocus;
  FForm.Visible := True;
  Chk.IsTrue(FForm.ActiveControl = Second, 'the one asked for');
end;

{ Windows hides an owned window with its minimized owner; the form is still a visible one }
procedure TFormVisibleTests.OwnerMinimized_StaysVisible;
begin
  FForm.Show;
  var Owned := TCountingForm.CreateNew(nil);
  try
    Owned.HandleNeeded;
    SetWindowLongPtr(Owned.Handle, GWLP_HWNDPARENT, FForm.Handle);
    Owned.Show;
    ShowWindow(FForm.Handle, SW_SHOWMINNOACTIVE);
    Chk.IsFalse(Owned.OnScreen, 'gone with its owner');
    Chk.IsTrue(Owned.Visible, 'visible all the same');
    ShowWindow(FForm.Handle, SW_SHOWNOACTIVATE);
    Chk.IsTrue(Owned.OnScreen, 'back with it');
    ShowWindow(FForm.Handle, SW_SHOWMINNOACTIVE);
    Owned.Visible := False;
    ShowWindow(FForm.Handle, SW_SHOWNOACTIVATE);
    Chk.IsFalse(Owned.OnScreen, 'hidden meanwhile: stays away');
    Chk.IsFalse(Owned.Visible);
  finally
    Owned.Free;
  end;
end;

procedure TFormVisibleTests.FormFile_True_ShowsAtTheEnd;
begin
  var Shown := TVisibleForm.Create(nil);
  try
    Chk.IsFalse(Shown.FVisibleInCreate, 'not yet in OnCreate');
    Chk.IsTrue(Shown.OnScreen, 'shown once made');
    Chk.IsTrue(Shown.Visible);
    Chk.AreEqual(1, Shown.FShows, 'OnShow');
  finally
    Shown.Free;
  end;
end;

procedure TFormVisibleTests.MainForm_WaitsForRun;
begin
  if Assigned(Application.MainForm) then
    Exit;
  var Main: TVisibleForm;
  Application.CreateForm(TVisibleForm, Main);
  try
    Chk.IsFalse(Main.OnScreen);
    Chk.IsFalse(Main.Visible);
  finally
    Main.Free;
    Application.SetMainForm(nil);
  end;
end;

{ in a designer: kept as said, written only when it is not the default, and nothing is shown }
procedure TFormVisibleTests.Designed_IsAValue;
begin
  var Surface := TFormSurface.Create(nil);
  try
    var Designed := TDesignedForm.Create(Surface, VisibleText, 'visible.form', []);
    try
      Chk.IsFalse(Surface.HandleAllocated and IsWindowVisible(Surface.Handle), 'not shown');
      Chk.IsTrue(Pos('Visible = true', Designed.Save) > 0, 'kept');
    finally
      Designed.Free;
    end;
  finally
    Surface.Free;
  end;
  { a designed form on the screen: its controls are showing, whatever its Visible says }
  Surface := TFormSurface.Create(nil);
  try
    FForm.Show;
    Surface.Parent := FForm;
    var Button := TEdit.Create(Surface);
    Button.Parent := Surface;
    var Designed := TDesignedForm.Create(Surface, VisibleText.Replace('  Visible = true' + sLineBreak, ''), 'plain.form', []);
    try
      Chk.AreEqual(0, Pos('Visible', Designed.Save.Replace('VisibleForm', '')), 'nothing written for the default');
      Chk.IsTrue(Button.Showing, 'its control');
    finally
      Designed.Free;
    end;
  finally
    Surface.Free;
  end;
end;

{ a window over FForm closed, then one hidden, while another window of the program stands by }
procedure TFormVisibleTests.OwnedGoes(AIsActive: Boolean);
begin
  FForm.Show;
  var Other := autofree TForm.CreateNew(nil);
  Other.SetBounds(0, 0, 200, 100);
  Other.Show;
  for var Hidden := False to True do
  begin
    var Owned := autofree TForm.CreateNew(nil);
    Owned.PopupMode := pmExplicit;
    Owned.PopupParent := FForm;
    Owned.SetBounds(0, 0, 200, 100);
    Owned.Show;
    var Active := if AIsActive then Owned.Handle else Other.Handle;
    SetActiveWindow(Active);
    Chk.IsTrue(GetActiveWindow = Active, 'active before');
    if Hidden then
      Owned.Hide
    else
      SendMessage(Owned.Handle, WM_CLOSE, 0, 0);
    Chk.IsFalse(IsWindowVisible(Owned.Handle), 'gone');
    var Expected := if AIsActive then FForm.Handle else Other.Handle;
    Chk.IsTrue(GetActiveWindow = Expected, if Hidden then 'active after Hide' else 'active after Close');
  end;
end;

procedure TFormVisibleTests.ActiveClosed_ActivatesItsOwner;
begin
  OwnedGoes(True);
end;

procedure TFormVisibleTests.InactiveClosed_LeavesTheActiveOne;
begin
  OwnedGoes(False);
end;

initialization
  RegisterFormText(TVisibleForm, VisibleText, 'visible.form');
  RegisterTest(TFormVisibleTests);

end.
