{ An edit combo typed into: Enter takes the line that is left, or the one that is meant; other text stays as typed. }
unit ComboKeyTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.ComboBox,
  Vcl.Edit,
  Vcl.Timers,
  Vcl.Buttons,
  Vcl.Forms;
{$ENDREGION}

type
  TComboKeyTests = class(TKeyTestCase)
  private
    FCombo: TComboBox;
    FSeen: string;
    FTimer: TTimer;
    FTyped: string;
    FKey: Word;
    FSent: Integer;
    FListSeen: Boolean;
    procedure UseCombo;
    { a key at a time from a timer: the list that opens runs a loop of its own }
    procedure NextKey(Sender: TObject);
    procedure TypeAndEnter(const AText: string; AKey: Word = VK_RETURN);
    procedure Changed(Sender: TObject);
  published
    procedure OneLeft_EnterTakesIt;
    procedure Exact_EnterTakesItAmongMore;
    procedure Several_StaysAsTyped;
    procedure NotInTheList_StaysAsTyped;
    procedure OneLeft_EscKeepsTheText;
    procedure OneTurnedOff_StaysAsTyped;
  end;

implementation

procedure TComboKeyTests.UseCombo;
begin
  FSeen := '';
  FCombo := TComboBox.Create(Form);
  FCombo.Style := cbsDropDown;
  FCombo.Items.Add('Kim');
  FCombo.Items.Add('Kimchi');
  FCombo.Items.Add('Lee');
  Place(FCombo, 0);
  Form.Show;
  FCombo.SetFocus;
  FCombo.OnChange := Changed;
  Pump;
end;

procedure TComboKeyTests.Changed(Sender: TObject);
begin
  FSeen := FSeen + FCombo.Text + ';';
end;

procedure TComboKeyTests.TypeAndEnter(const AText: string; AKey: Word);
begin
  FTyped := AText;
  FKey := AKey;
  FSent := 0;
  FListSeen := False;
  FTimer := TTimer.Create(Form);
  FTimer.Interval := 30;
  FTimer.OnTimer := NextKey;
  FTimer.Enabled := True;
  while FTimer.Enabled do
  begin
    Pump;
    Sleep(5);
  end;
  Chk.IsTrue(FSent < 100, 'the list closed by the key');
end;

procedure TComboKeyTests.NextKey(Sender: TObject);
begin
  Inc(FSent);
  if FSent <= Length(FTyped) then
    PostMessage(Form.Handle, WM_CHAR, Ord(FTyped[FSent]), 1)
  else if FSent = Length(FTyped) + 1 then
  begin
    FListSeen := FCombo.DroppedDown;
    PostMessage(Form.Handle, WM_KEYDOWN, FKey, 1);
  end
  else if not FCombo.DroppedDown or (FSent >= 100) then
  begin
    FTimer.Enabled := False;
    FCombo.DroppedDown := False;
  end;
end;

procedure TComboKeyTests.OneLeft_EnterTakesIt;
begin
  UseCombo;
  TypeAndEnter('le');
  Chk.IsTrue(FListSeen, 'the list was open');
  Chk.AreEqual('Lee', FCombo.Text);
  Chk.AreEqual('l;le;Lee;', FSeen);
  Chk.AreEqual(2, FCombo.ItemIndex);
  Chk.AreEqual(0, Oks);
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks, 'the list closed: the default button');
end;

procedure TComboKeyTests.Exact_EnterTakesItAmongMore;
begin
  UseCombo;
  TypeAndEnter('kim');
  Chk.AreEqual('Kim', FCombo.Text);
  Chk.AreEqual(0, FCombo.ItemIndex);
end;

procedure TComboKeyTests.Several_StaysAsTyped;
begin
  UseCombo;
  TypeAndEnter('ki');
  Chk.AreEqual('ki', FCombo.Text);
end;

procedure TComboKeyTests.NotInTheList_StaysAsTyped;
begin
  UseCombo;
  TypeAndEnter('lex');
  Chk.AreEqual('lex', FCombo.Text);
end;

procedure TComboKeyTests.OneLeft_EscKeepsTheText;
begin
  UseCombo;
  TypeAndEnter('le', VK_ESCAPE);
  Chk.AreEqual('le', FCombo.Text);
  Chk.AreEqual(0, Cancels);
end;

procedure TComboKeyTests.OneTurnedOff_StaysAsTyped;
begin
  UseCombo;
  FCombo.Items.Delete(2);
  FCombo.AddItem('Lee', 'L');
  FCombo.ItemEnabled[2] := False;
  TypeAndEnter('le');
  Chk.AreEqual('le', FCombo.Text);
end;

initialization
  RegisterTest(TComboKeyTests);

end.
