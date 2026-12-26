/// <summary>The check boxes and radio buttons of a converted project (DelphiCheckBox, DelphiDBCheckBox): OnClick at every
/// change of the value, as Delphi 13 does it, and once at a press.</summary>
unit CheckBoxTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Data.DB,
  Data.JsonDataSet,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Vcl.CheckControls,
  Vcl.DataControls,
  Vcl.ActnList,
  DelphiCheckBox,
  DelphiDBCheckBox;
{$ENDREGION}

type
  TOwnBox = class(TDelphiCheckBox)
  protected
    procedure Toggle; override;
  public
    IsOwnState: Boolean;
    procedure SetQuietly(AValue: Boolean);
  end;

  TOwnRow = class(TDelphiDBCheckBox)
  public
    procedure Toggle; override;
  end;

  TCheckBoxTests = class(TTestCase)
  private
    FForm: TForm;
    { what came, in order: a name, the state at that time }
    FSaid: string;
    FCash, FCard, FBill: TDelphiRadioButton;
    FIsAgain: Boolean;
    procedure Clicked(Sender: TObject);
    procedure ClickedAgain(Sender: TObject);
    procedure Executed(Sender: TObject);
    function MakeBox: TOwnBox;
    procedure MakeRadios;
    procedure Press(AControl: TWinControl);
    procedure PressSpace(AControl: TWinControl);
    procedure Said(const AExpected, AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Checked_ClicksWhenItChanges;
    procedure Checked_ClicksWithoutAWindow;
    procedure Checked_ClicksWhileDisabledOrHidden;
    procedure State_ClicksForGrayed;
    procedure ClicksDisabled_IsQuiet;
    procedure Press_ClicksOnce;
    procedure OwnToggle_ClicksOnce;
    procedure OnClick_MayChangeItAgain;
    procedure Action_ChangesItQuietly;
    procedure Action_IsExecutedByTheBox;
    procedure Radio_ClicksWhenItGoesOn;
    procedure Radio_PressClicksOnce;
    procedure Radio_OnClickMayChooseAnother;
    procedure Radio_TurnsOffTheActionsOfTheOthers;
    procedure Reading_IsQuiet;
    procedure DbBox_RecordIsQuietCodeIsNot;
    procedure PlatformBox_StaysQuietInCode;
  end;

implementation

procedure TOwnBox.Toggle;
begin
  if IsOwnState then
    State := cbGrayed
  else
    inherited;
end;

procedure TOwnBox.SetQuietly(AValue: Boolean);
begin
  ClicksDisabled := True;
  Checked := AValue;
  ClicksDisabled := False;
end;

procedure TOwnRow.Toggle;
begin
  inherited;
end;

{ TCheckBoxTests }

procedure TCheckBoxTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FSaid := '';
  FIsAgain := False;
  FCash := nil;
end;

procedure TCheckBoxTests.TearDown;
begin
  FForm.Free;
end;

procedure TCheckBoxTests.Clicked(Sender: TObject);
begin
  FSaid := FSaid + ' ' + TComponent(Sender).Name;
  if Sender is TCustomCheckBox then
    FSaid := FSaid + IntToStr(Ord(TCustomCheckBox(Sender).State))
  else
    FSaid := FSaid + IntToStr(Ord(FCash.Checked)) + IntToStr(Ord(FCard.Checked)) + IntToStr(Ord(FBill.Checked));
end;

procedure TCheckBoxTests.ClickedAgain(Sender: TObject);
begin
  Clicked(Sender);
  if not FIsAgain then
  begin
    FIsAgain := True;
    if Sender = FCash then
      FCard.Checked := True
    else
      TCustomCheckBox(Sender).Checked := False;
  end;
  FSaid := FSaid + '<';
end;

procedure TCheckBoxTests.Executed(Sender: TObject);
begin
  FSaid := FSaid + ' executed';
end;

function TCheckBoxTests.MakeBox: TOwnBox;
begin
  Result := TOwnBox.Create(FForm);
  Result.Name := 'Box';
  Result.SetBounds(10, 10, 120, 24);
  Result.Parent := FForm;
  Result.OnClick := Clicked;
end;

procedure TCheckBoxTests.MakeRadios;

  function Make(const AName: string; ATop: Integer): TDelphiRadioButton;
  begin
    Result := TDelphiRadioButton.Create(FForm);
    Result.Name := AName;
    Result.SetBounds(10, ATop, 120, 24);
    Result.Parent := FForm;
    Result.OnClick := Clicked;
  end;

begin
  FCash := Make('Cash', 10);
  FCard := Make('Card', 40);
  FBill := Make('Bill', 70);
end;

{ to the window, which the form's controls share: it finds the control at the point }
procedure TCheckBoxTests.Press(AControl: TWinControl);
begin
  FForm.Show;
  var Spot := FForm.ScreenToClient(AControl.ClientToScreen(Point(8, 8)));
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(Spot.X, Spot.Y));
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, MakeLParam(Spot.X, Spot.Y));
end;

procedure TCheckBoxTests.PressSpace(AControl: TWinControl);
begin
  SendMessage(AControl.Handle, WM_KEYDOWN, VK_SPACE, 0);
  SendMessage(AControl.Handle, WM_KEYUP, VK_SPACE, 0);
end;

procedure TCheckBoxTests.Said(const AExpected, AWhat: string);
begin
  Chk.AreEqual(AExpected, Trim(FSaid), AWhat);
  FSaid := '';
end;

procedure TCheckBoxTests.Checked_ClicksWhenItChanges;
begin
  var Box := MakeBox;
  FForm.HandleNeeded;
  Box.Checked := True;
  Said('Box1', 'on');
  Box.Checked := True;
  Said('', 'the same again');
  Box.Checked := False;
  Said('Box0', 'off');
  Box.Click;
  Said('Box0', 'Click changes nothing and tells');
end;

procedure TCheckBoxTests.Checked_ClicksWithoutAWindow;
begin
  var Box := MakeBox;
  Box.Parent := nil;
  Box.Checked := True;
  Said('Box1', 'no parent');
end;

procedure TCheckBoxTests.Checked_ClicksWhileDisabledOrHidden;
begin
  var Box := MakeBox;
  Box.Enabled := False;
  Box.Checked := True;
  Said('Box1', 'disabled');
  Press(Box);
  Box.UIAToggle;
  Said('', 'but not by a press');
  Box.Enabled := True;
  Box.Visible := False;
  Box.Checked := False;
  Said('Box0', 'hidden');
end;

procedure TCheckBoxTests.State_ClicksForGrayed;
begin
  var Box := MakeBox;
  Box.State := cbGrayed;
  Said('Box2', 'grayed without AllowGrayed');
  Box.Checked := False;
  Said('Box0', 'Checked was False before, State was not');
  Box.AllowGrayed := True;
  Box.UIAToggle;
  Box.UIAToggle;
  Box.UIAToggle;
  Said('Box2 Box1 Box0', 'three presses');
end;

procedure TCheckBoxTests.ClicksDisabled_IsQuiet;
begin
  var Box := MakeBox;
  Box.SetQuietly(True);
  Said('', 'ClicksDisabled');
  Chk.IsTrue(Box.Checked, 'it is changed');
end;

procedure TCheckBoxTests.Press_ClicksOnce;
begin
  var Box := MakeBox;
  Press(Box);
  Said('Box1', 'the mouse');
  PressSpace(Box);
  Said('Box0', 'the space bar');
  Box.UIAToggle;
  Said('Box1', 'a screen reader');
  Box.Toggle;
  Said('Box0', 'Toggle');
end;

procedure TCheckBoxTests.OwnToggle_ClicksOnce;
begin
  var Box := MakeBox;
  Box.IsOwnState := True;
  Press(Box);
  Said('Box2', 'the mouse');
  Press(Box);
  Said('', 'nothing changed');
  Box.Checked := False;
  FSaid := '';
  Box.Toggle;
  Said('Box2', 'called');
end;

procedure TCheckBoxTests.OnClick_MayChangeItAgain;
begin
  var Box := MakeBox;
  Box.OnClick := ClickedAgain;
  Box.Checked := True;
  Said('Box1 Box0<<', 'one in the other');
  FIsAgain := False;
  Press(Box);
  Said('Box1 Box0<<', 'at a press as well');
end;

procedure TCheckBoxTests.Action_ChangesItQuietly;
begin
  var Box := MakeBox;
  var Action := TAction.Create(FForm);
  Action.OnExecute := Executed;
  Box.Action := Action;
  Action.Checked := True;
  Said('', 'no OnClick, no OnExecute');
  Chk.IsTrue(Box.Checked, 'it follows');
  Action.Checked := False;
  Said('', 'off');
  Chk.IsFalse(Box.Checked, 'it follows');
  Box.Checked := True;
  Said('Box1', 'its own OnClick comes before the action');
end;

procedure TCheckBoxTests.Action_IsExecutedByTheBox;
begin
  var Box := MakeBox;
  Box.OnClick := nil;
  var Action := TAction.Create(FForm);
  Action.OnExecute := Executed;
  Action.AutoCheck := True;
  Box.Action := Action;
  Box.Checked := True;
  Said('executed', 'from code');
  Chk.IsTrue(Box.Checked and Action.Checked, 'both');
  Press(Box);
  Said('executed', 'from the mouse');
  Chk.IsFalse(Box.Checked or Action.Checked, 'neither');
end;

procedure TCheckBoxTests.Radio_ClicksWhenItGoesOn;
begin
  MakeRadios;
  FCash.Checked := True;
  Said('Cash100', 'the first');
  FCard.Checked := True;
  Said('Card010', 'the other is off by then and says nothing');
  FCard.Checked := True;
  Said('', 'the same again');
  FCard.Checked := False;
  Said('', 'off');
end;

procedure TCheckBoxTests.Radio_PressClicksOnce;
begin
  MakeRadios;
  Press(FCard);
  Said('Card010', 'the mouse');
  Press(FCard);
  Said('', 'it is on already');
  FBill.UIASelectSelf;
  Said('Bill001', 'a screen reader');
  SendMessage(FBill.Handle, WM_KEYDOWN, VK_UP, 0);
  Said('Card010', 'an arrow key');
end;

procedure TCheckBoxTests.Radio_OnClickMayChooseAnother;
begin
  MakeRadios;
  FCash.OnClick := ClickedAgain;
  FCash.Checked := True;
  Said('Cash100 Card010<', 'one in the other');
  Chk.IsTrue(FCard.Checked and not FCash.Checked, 'the last one stays');
end;

procedure TCheckBoxTests.Radio_TurnsOffTheActionsOfTheOthers;
begin
  MakeRadios;
  var First := TAction.Create(FForm);
  First.AutoCheck := True;
  First.OnExecute := Executed;
  FCash.OnClick := nil;
  FCash.Action := First;
  FCash.Checked := True;
  Said('executed', 'the action');
  FCard.Checked := True;
  Said('Card010', 'another');
  Chk.IsFalse(First.Checked, 'the action goes off with its button');
  Press(FCash);
  Said('executed', 'back');
  Chk.IsTrue(FCash.Checked and First.Checked, 'and stays on');
end;

procedure TCheckBoxTests.Reading_IsQuiet;
begin
  var Box := MakeBox;
  var Kept := TMemoryStream.Create;
  try
    Box.SetQuietly(True);
    Kept.WriteComponent(Box);
    Box.SetQuietly(False);
    Kept.Position := 0;
    { as a form that inherits: the handler is there when the value comes }
    Kept.ReadComponent(Box);
  finally
    Kept.Free;
  end;
  Chk.IsTrue(Box.Checked, 'read');
  Said('', 'no OnClick');
  Box.Checked := False;
  Said('Box0', 'afterwards');
end;

procedure TCheckBoxTests.DbBox_RecordIsQuietCodeIsNot;
begin
  var Rows := TJsonDataSet.Create(FForm);
  Rows.AttachJson('[{"IsPaid":false},{"IsPaid":true},{"IsPaid":false}]');
  Rows.Open;
  var Source := TDataSource.Create(FForm);
  Source.DataSet := Rows;
  var Box := TOwnRow.Create(FForm);
  Box.Name := 'Row';
  Box.SetBounds(10, 10, 120, 24);
  Box.Parent := FForm;
  Box.OnClick := Clicked;
  Box.DataField := 'IsPaid';
  Box.DataSource := Source;
  Rows.Next;
  Chk.IsTrue(Box.Checked, 'the second');
  Rows.Next;
  Chk.IsFalse(Box.Checked, 'the third');
  Rows.Edit;
  Rows.FieldByName('IsPaid').AsBoolean := True;
  Rows.Cancel;
  Said('', 'a record, a field, Cancel');

  Press(Box);
  Said('Row1', 'the mouse');
  Rows.Post;
  Chk.IsTrue(Rows.FieldByName('IsPaid').AsBoolean, 'stored');
  Said('', 'Post');
  Box.Toggle;
  Said('Row0', 'Toggle');
  Rows.Cancel;
  FSaid := '';
  Box.Checked := False;
  Said('Row0', 'code');
  Chk.IsTrue(Rows.State = dsBrowse, 'which does not edit the record');
end;

procedure TCheckBoxTests.PlatformBox_StaysQuietInCode;
begin
  var Box := TCheckBox.Create(FForm);
  Box.Parent := FForm;
  Box.OnClick := Clicked;
  Box.Checked := True;
  Said('', 'lumi''s own');
end;

initialization
  RegisterTest(TCheckBoxTests);

end.
