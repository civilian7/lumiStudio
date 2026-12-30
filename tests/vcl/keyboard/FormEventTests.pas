{ The events of a form in the order a program ported from Delphi counts on: OnShow before the others, OnClose and OnHide
  however it ends, OnResize when its window has another size. And a line chosen with a key in a list is a click. The order
  was measured with the same program built by Delphi 13. }
unit FormEventTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinForms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.Buttons,
  Vcl.ListBox,
  Vcl.ComboBox,
  Vcl.Timers,
  Vcl.Forms;
{$ENDREGION}

type
  TFormEventTests = class(TKeyTestCase)
  private
    FTold: string;
    FAction: TCloseAction;
    FDialog: TForm;
    FFirst: TEdit;
    FTimer: TTimer;
    FTicks: Integer;
    FResult: Integer;
    procedure Tell(const AWhat: string);
    procedure Shown(Sender: TObject);
    procedure Hidden(Sender: TObject);
    procedure Activated(Sender: TObject);
    procedure Entered(Sender: TObject);
    procedure Resized(Sender: TObject);
    procedure Clicked(Sender: TObject);
    procedure Asked(Sender: TObject; var CanClose: Boolean);
    procedure Closed(Sender: TObject; var Action: TCloseAction);
    procedure EndIt(Sender: TObject);
    procedure MakeDialog;
    function RunDialog(AResult: Integer): Integer;
  protected
    procedure TearDown; override;
  published
    procedure Show_ComesFirst;
    procedure Modal_ButtonAsksOnClose;
    procedure Modal_CloseAsksOnce;
    procedure Modal_CaNoneKeepsIt;
    procedure Close_Hides;
    procedure Resize_OncePerSize;
    procedure SetFocus_KeepsTheField;
    procedure List_KeyIsAClick;
    procedure Combo_KeysAreClicks;
    procedure Combo_EndWithNothingChosen;
  end;

implementation

procedure TFormEventTests.Tell(const AWhat: string);
begin
  FTold := FTold + AWhat + ' ';
end;

procedure TFormEventTests.Shown(Sender: TObject);
begin
  Tell('show');
end;

procedure TFormEventTests.Hidden(Sender: TObject);
begin
  Tell('hide');
end;

procedure TFormEventTests.Activated(Sender: TObject);
begin
  Tell('activate');
end;

procedure TFormEventTests.Entered(Sender: TObject);
begin
  Tell('enter');
end;

procedure TFormEventTests.Resized(Sender: TObject);
begin
  Tell('resize');
end;

procedure TFormEventTests.Clicked(Sender: TObject);
begin
  Tell('click');
end;

procedure TFormEventTests.Asked(Sender: TObject; var CanClose: Boolean);
begin
  Tell('query');
end;

procedure TFormEventTests.Closed(Sender: TObject; var Action: TCloseAction);
begin
  Tell('close');
  Action := FAction;
end;

procedure TFormEventTests.MakeDialog;
begin
  FAction := caHide;
  FDialog := TForm.CreateNew(nil);
  FDialog.SetBounds(0, 0, 300, 200);
  FFirst := TEdit.Create(FDialog);
  FFirst.Parent := FDialog;
  FFirst.OnEnter := Entered;
  FDialog.OnShow := Shown;
  FDialog.OnHide := Hidden;
  FDialog.OnCloseQuery := Asked;
  FDialog.OnClose := Closed;
end;

procedure TFormEventTests.TearDown;
begin
  FreeAndNil(FTimer);
  FreeAndNil(FDialog);
  inherited TearDown;
end;

{ the first time as asked, then for certain: the loop ends whatever is tested }
procedure TFormEventTests.EndIt(Sender: TObject);
begin
  Inc(FTicks);
  if FTicks > 1 then
    FAction := caHide;
  if FResult = 0 then
    FDialog.Close
  else
    FDialog.ModalResult := FResult;
end;

function TFormEventTests.RunDialog(AResult: Integer): Integer;
begin
  FTold := '';
  FTicks := 0;
  FResult := AResult;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 100;
  FTimer.OnTimer := EndIt;
  FTimer.Enabled := True;
  Result := FDialog.ShowModal;
  FTimer.Enabled := False;
end;

procedure TFormEventTests.Show_ComesFirst;
begin
  MakeDialog;
  FDialog.OnActivate := Activated;
  FDialog.OnResize := Resized;
  FDialog.Show;
  Chk.IsTrue(FTold.StartsWith('show enter '), FTold);
  SetActiveWindow(FDialog.Handle);
  Pump;
  Chk.IsTrue(Pos('activate', FTold) > 0, FTold);
end;

procedure TFormEventTests.Modal_ButtonAsksOnClose;
begin
  MakeDialog;
  Chk.AreEqual(Integer(mrOk), RunDialog(mrOk));
  Chk.AreEqual('show enter query close hide ', FTold);
end;

procedure TFormEventTests.Modal_CloseAsksOnce;
begin
  MakeDialog;
  Chk.AreEqual(Integer(mrCancel), RunDialog(0));
  Chk.AreEqual('show enter query close hide ', FTold);
end;

procedure TFormEventTests.Modal_CaNoneKeepsIt;
begin
  MakeDialog;
  FAction := caNone;
  Chk.AreEqual(Integer(mrOk), RunDialog(mrOk));
  Chk.AreEqual('show enter query close query close hide ', FTold);
end;

procedure TFormEventTests.Close_Hides;
begin
  MakeDialog;
  FDialog.Show;
  FTold := '';
  FDialog.Close;
  Pump;
  Chk.AreEqual('query close hide ', FTold);
  FTold := '';
  FDialog.Show;
  FDialog.Hide;
  Chk.AreEqual('show hide ', FTold, 'and once by Hide');
end;

procedure TFormEventTests.Resize_OncePerSize;
begin
  MakeDialog;
  FFirst.OnEnter := nil;
  FDialog.OnResize := Resized;
  FDialog.Show;
  Pump;
  Chk.AreEqual('show resize ', FTold);
  FTold := '';
  FDialog.Width := FDialog.Width + 50;
  Pump;
  Chk.AreEqual('resize ', FTold, 'set in code');
  FTold := '';
  var Place: TRect;
  GetWindowRect(FDialog.Handle, Place);
  SetWindowPos(FDialog.Handle, 0, 0, 0, Place.Width + 40, Place.Height + 30, SWP_NOMOVE or SWP_NOZORDER or SWP_NOACTIVATE);
  Pump;
  Chk.AreEqual('resize ', FTold, 'an edge dragged');
  FTold := '';
  FDialog.Left := FDialog.Left + 10;
  Pump;
  Chk.AreEqual('', FTold, 'only moved');
end;

procedure TFormEventTests.SetFocus_KeepsTheField;
begin
  MakeDialog;
  FDialog.Show;
  FFirst.SetFocus;
  var Other := TEdit.Create(Form);
  Place(Other, 0);
  Form.Show;
  Other.SetFocus;
  Pump;
  FTold := '';
  FDialog.SetFocus;
  Pump;
  Chk.IsTrue(FDialog.ActiveControl = FFirst, 'the field keeps the focus');
  Chk.IsTrue(GetActiveWindow = FDialog.Handle, 'its window has the keys');
  Chk.IsTrue(Form.ActiveControl = Other, 'and the other one its own');
end;

procedure TFormEventTests.List_KeyIsAClick;
begin
  var List := TListBox.Create(Form);
  for var I := 1 to 4 do
    List.Add('line ' + IntToStr(I));
  List.Parent := Form;
  List.SetBounds(10, 10, 150, 120);
  List.OnClick := Clicked;
  Form.Show;
  List.SetFocus;
  List.SelectedIndex := 0;
  Pump;
  Chk.AreEqual('', FTold, 'not by code');
  Press(VK_DOWN);
  Chk.AreEqual('click ', FTold, 'Down');
  Press(VK_END);
  Chk.AreEqual('click click ', FTold, 'End');
  Press(VK_DOWN);
  Chk.AreEqual('click click ', FTold, 'no line below');
end;

procedure TFormEventTests.Combo_KeysAreClicks;
begin
  var Combo := TComboBox.Create(Form);
  Combo.Style := cbsDropDownList;
  for var I := 1 to 20 do
    Combo.Items.Add('line ' + IntToStr(I));
  Place(Combo, 0);
  Combo.OnClick := Clicked;
  Form.Show;
  Combo.SetFocus;
  Pump;
  Combo.ItemIndex := 0;
  Chk.AreEqual('', FTold, 'not by code');
  Press(VK_DOWN);
  Chk.AreEqual('click ', FTold, 'Down');
  Press(VK_END);
  Chk.AreEqual(19, Combo.ItemIndex, 'End');
  Press(VK_PRIOR);
  Chk.AreEqual(19 - (Combo.DropDownCount - 1), Combo.ItemIndex, 'PageUp');
  Press(VK_HOME);
  Chk.AreEqual(0, Combo.ItemIndex, 'Home');
  Press(VK_NEXT);
  Chk.AreEqual(Combo.DropDownCount - 1, Combo.ItemIndex, 'PageDown');
  Chk.AreEqual('click click click click click ', FTold);
  Press(VK_HOME);
  FTold := '';
  Press(VK_HOME);
  Chk.AreEqual('', FTold, 'the first line already');
end;

procedure TFormEventTests.Combo_EndWithNothingChosen;
begin
  var Combo := TComboBox.Create(Form);
  Combo.Style := cbsDropDownList;
  Combo.Items.Add('one');
  Combo.Items.Add('two');
  Combo.Items.Add('three');
  Combo.ItemIndex := -1;
  Place(Combo, 0);
  Form.Show;
  Combo.SetFocus;
  Pump;
  Press(VK_END);
  Chk.AreEqual(2, Combo.ItemIndex);
end;

initialization
  RegisterTest(TFormEventTests);

end.
