{ TIPEdit: what keys, pasting and leaving do to the four parts. Keys are posted to the form and go the way a person's do.
  The clipboard is the person's own and is not touched: PasteText and ClipboardText are what stands on either side of it. }
unit IPEditTests;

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
  Vcl.EditMenu,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.IPEdit,
  Vcl.UIAProvider;
{$ENDREGION}

type
  { what a test may look at from inside }
  TOpenEdit = class(TIPEdit)
  public
    function Copied: string;
    procedure Paste(const AText: string);
    function Shortened: TEditMenuCommands;
    function XOf(APos: Integer): Integer;
  end;

  TIPEditTests = class(TKeyTestCase)
  private
    FEdit: TOpenEdit;
    FOther: TEdit;
    procedure Ctrl(AKey: Word);
    { AText put in by code, the caret at APos }
    procedure Start(const AText: string; APos: Integer);
    { the text: the caret is |, a selection is in [] }
    function  State: string;
    { typed into an empty box: '<' is Backspace }
    function  Typed(const AText: string): string;
    procedure SetTextTo(const AText: string);
  protected
    procedure SetUp; override;
  published
    procedure Typing_Dots;
    procedure Typing_ThreeDigitsGoOn;
    procedure Typing_WhatCannotGrowGoesOn;
    procedure Typing_HabitualDot;
    procedure Typing_SpaceAndComma;
    procedure Typing_DotSkipsAFilledPart;
    procedure Typing_DotInAnEmptyPart;
    procedure Typing_LeadingZeros;
    procedure Typing_OverASelection;
    procedure Typing_OtherLetters;
    procedure Typing_AFourthDigit;
    procedure Typing_FullWidth;
    procedure Over_StaysAndIsShown;
    procedure Over_HoldsTheFocus;
    procedure Keys_ArrowsCrossTheDots;
    procedure Keys_BackspaceCrossesTheDots;
    procedure Keys_DeleteCrossesTheDots;
    procedure Keys_CtrlDeletesAPart;
    procedure Keys_HomeEndAndCtrlArrows;
    procedure Keys_TabIsForTheWholeBox;
    procedure Keys_LastPartWithAutoTab;
    procedure Keys_SelectAllAndDelete;
    procedure Keys_Undo;
    procedure Keys_Escape;
    procedure Paste_WholeAddress;
    procedure Paste_OnePart;
    procedure Paste_WhatIsNone;
    procedure Copy_IsTheWholeAddress;
    procedure Value_EmptyIsNotZero;
    procedure Value_Partial;
    procedure Value_AddressAndOctets;
    procedure Value_FromCode;
    procedure Value_FormFile;
    procedure Value_PartialHoldsOk;
    procedure Value_Required;
    procedure Value_Changes;
    procedure ReadOnly_KeepsItsValue;
    procedure Mouse_FindsThePart;
    procedure Uia_Value;
    procedure Message_SetText;
  end;

implementation

function TOpenEdit.Copied: string;
begin
  Result := ClipboardText;
end;

procedure TOpenEdit.Paste(const AText: string);
begin
  PasteText(AText);
end;

function TOpenEdit.Shortened: TEditMenuCommands;
begin
  Result := EditMenuCommands * [emcCopy, emcCut, emcUndo, emcDelete];
end;

function TOpenEdit.XOf(APos: Integer): Integer;
begin
  Result := OffsetToPoint(APos).X;
end;

procedure TIPEditTests.SetUp;
begin
  inherited;
  FEdit := TOpenEdit.Create(Form);
  Place(FEdit, 0);
  FOther := TEdit.Create(Form);
  Place(FOther, 1);
  Form.Show;
  FEdit.SetFocus;
  Pump;
  FEdit.OnChange := CountChange;
  Changes := 0;
end;

procedure TIPEditTests.Ctrl(AKey: Word);
begin
  HoldKey(VK_CONTROL, True);
  Press(AKey);
  HoldKey(VK_CONTROL, False);
end;

procedure TIPEditTests.Start(const AText: string; APos: Integer);
begin
  FEdit.Text := AText;
  FEdit.SelStart := APos;
end;

function TIPEditTests.State: string;
begin
  Result := FEdit.Text;
  if FEdit.SelLength > 0 then
  begin
    Insert(']', Result, FEdit.SelStart + FEdit.SelLength + 1);
    Insert('[', Result, FEdit.SelStart + 1);
  end
  else
    Insert('|', Result, FEdit.SelStart + 1);
end;

function TIPEditTests.Typed(const AText: string): string;
begin
  FEdit.Text := '';
  for var Letter in AText do
    if Letter = '<' then
      Press(VK_BACK)
    else
      Say(Letter);
  Result := State;
end;

procedure TIPEditTests.SetTextTo(const AText: string);
begin
  FEdit.Text := AText;
end;

procedure TIPEditTests.Typing_Dots;
begin
  Chk.AreEqual('1.|..', Typed('1.'));
  Chk.AreEqual('10.0.0.1|', Typed('10.0.0.1'));
  Chk.IsTrue(FEdit.IsComplete);
  Chk.AreEqual('10.0.0.1|', Typed('10.0.0.1.'), 'no part after the last');
end;

procedure TIPEditTests.Typing_ThreeDigitsGoOn;
begin
  Chk.AreEqual('192.|..', Typed('192'));
  Chk.AreEqual('192.168.100.200|', Typed('192168100200'));
end;

procedure TIPEditTests.Typing_WhatCannotGrowGoesOn;
begin
  Chk.AreEqual('26.|..', Typed('26'));
  Chk.AreEqual('25|...', Typed('25'));
  Chk.AreEqual('255.|..', Typed('255'));
  Chk.AreEqual('0|...', Typed('0'));
  Chk.AreEqual('99.99.99.99|', Typed('99999999'));
end;

procedure TIPEditTests.Typing_HabitualDot;
begin
  Chk.AreEqual('192.168.100.200|', Typed('192.168.100.200'));
  Start('192.168.0.1', 0);
  FEdit.SelLength := 3;
  Say('172.');
  Chk.AreEqual('172.[168].0.1', State, 'the dot after 172 does not go on once more');
  Say('.');
  Chk.AreEqual('172.168.[0].1', State);
end;

procedure TIPEditTests.Typing_SpaceAndComma;
begin
  Chk.AreEqual('10.1.2.3|', Typed('10 1 2 3'));
  Chk.AreEqual('10.1.2.3|', Typed('10,1,2,3'));
end;

procedure TIPEditTests.Typing_DotSkipsAFilledPart;
begin
  FEdit.Text := '192.168.0.1';
  FEdit.SelectAll;
  Say('...');
  Chk.AreEqual('192.168.0.[1]', State);
  Say('20');
  Chk.AreEqual('192.168.0.20|', State, 'the last part changed without the mouse');
end;

procedure TIPEditTests.Typing_DotInAnEmptyPart;
begin
  Chk.AreEqual('|', Typed('.'));
  Chk.AreEqual('1.|..', Typed('1...'));
end;

procedure TIPEditTests.Typing_LeadingZeros;
begin
  Chk.AreEqual('10.1.2.3|', Typed('010001002003'));
  Chk.AreEqual('10.1.2.3|', Typed('0100010020034'), 'its three digits were typed');
  Chk.AreEqual('0.0.0.0|', Typed('000.000.000.000'));
  Typed('192.168.0.100');
  Press(VK_BACK);
  Say('5');
  Chk.AreEqual('192.168.0.105|', State);
  Typed('1.2.3.04');
  Press(VK_TAB);
  Chk.AreEqual('1.2.3.4', FEdit.Text);
end;

procedure TIPEditTests.Typing_OverASelection;
begin
  FEdit.Text := '192.168.0.1';
  FEdit.SelectAll;
  Say('5');
  Chk.AreEqual('5|...', State);
  Start('192.168.0.1', 1);
  FEdit.SelLength := 5;
  Say('7');
  Chk.AreEqual('17|.8.0.1', State, 'the dot between the parts stays');
  Start('192.168.0.1', 3);
  FEdit.SelLength := 1;
  Say('7');
  Chk.AreEqual('192.168.0.1', FEdit.Text, 'only a dot was selected');
end;

procedure TIPEditTests.Typing_OtherLetters;
begin
  Chk.AreEqual('1|...', Typed('1a-x'));
end;

procedure TIPEditTests.Typing_AFourthDigit;
begin
  Start('192.168.0.1', 3);
  Say('5');
  Chk.AreEqual('192|.168.0.1', State);
  Chk.AreEqual(0, Changes - 1, 'only what the code put in');
end;

procedure TIPEditTests.Typing_FullWidth;
begin
  FEdit.InsertText(#$FF11);
  FEdit.InsertText(#$FF0E);
  FEdit.InsertText(#$FF12);
  Chk.AreEqual('1.2|..', State);
end;

procedure TIPEditTests.Over_StaysAndIsShown;
begin
  Chk.AreEqual('256|...', Typed('256'));
  Chk.AreNotEqual('', FEdit.ErrorText);
  Say('.');
  Chk.AreEqual('256|...', State, 'not on to the next part');
  Press(VK_BACK);
  Chk.AreEqual('25|...', State);
  Chk.AreEqual('', FEdit.ErrorText);
  Typed('1.2.3.260');
  Chk.AreEqual('1.2.3.260', FEdit.Text, 'the last part too');
  Chk.IsFalse(FEdit.IsComplete);
  var Address: Cardinal;
  Chk.IsFalse(FEdit.TryGetAddress(Address));
end;

procedure TIPEditTests.Over_HoldsTheFocus;
begin
  Typed('1.256');
  Press(VK_TAB);
  Chk.IsTrue(FEdit.Focused);
  Chk.AreEqual('1.[256]..', State);
  Say('25');
  Press(VK_TAB);
  Chk.IsTrue(FOther.Focused, 'a half address may be left');
  Chk.AreNotEqual('', FEdit.ErrorText, 'and is shown');
end;

procedure TIPEditTests.Keys_ArrowsCrossTheDots;
begin
  Start('10.20.30.40', 2);
  Press(VK_RIGHT);
  Chk.AreEqual('10.|20.30.40', State);
  Press(VK_LEFT);
  Press(VK_LEFT);
  Chk.AreEqual('1|0.20.30.40', State);
end;

procedure TIPEditTests.Keys_BackspaceCrossesTheDots;
begin
  Start('10.20.30.40', 3);
  Press(VK_BACK);
  Chk.AreEqual('1|.20.30.40', State);
  Chk.AreEqual('|', Typed('1.2<<<'));
  Chk.AreEqual('19|...', Typed('192<'), 'after going on by itself');
  Start('10...', 4);
  Press(VK_BACK);
  Chk.AreEqual('10.|..', State, 'over an empty part only the caret moves');
end;

procedure TIPEditTests.Keys_DeleteCrossesTheDots;
begin
  Start('10.20.30.40', 2);
  Press(VK_DELETE);
  Chk.AreEqual('10.|0.30.40', State);
  Start('10..30.40', 2);
  Press(VK_DELETE);
  Chk.AreEqual('10.|.30.40', State);
  Start('10.20.30.40', 11);
  Press(VK_DELETE);
  Chk.AreEqual('10.20.30.40|', State);
end;

procedure TIPEditTests.Keys_CtrlDeletesAPart;
begin
  Start('10.20.30.40', 4);
  Ctrl(VK_DELETE);
  Chk.AreEqual('10.2|.30.40', State);
  Ctrl(VK_BACK);
  Chk.AreEqual('10.|.30.40', State);
  Ctrl(VK_BACK);
  Chk.AreEqual('|..30.40', State);
end;

procedure TIPEditTests.Keys_HomeEndAndCtrlArrows;
begin
  Start('10.20.30.40', 4);
  Press(VK_END);
  Chk.AreEqual('10.20.30.40|', State);
  Press(VK_HOME);
  Chk.AreEqual('|10.20.30.40', State);
  Ctrl(VK_RIGHT);
  Chk.AreEqual('10.20.30.40|', State);
  Ctrl(VK_LEFT);
  Chk.AreEqual('|10.20.30.40', State);
end;

procedure TIPEditTests.Keys_TabIsForTheWholeBox;
begin
  FEdit.Text := '10.20.30.40';
  Press(VK_TAB);
  Chk.IsTrue(FOther.Focused);
  HoldKey(VK_SHIFT, True);
  Press(VK_TAB);
  HoldKey(VK_SHIFT, False);
  Chk.IsTrue(FEdit.Focused);
  Chk.AreEqual('[10.20.30.40]', State);
end;

procedure TIPEditTests.Keys_LastPartWithAutoTab;
begin
  FEdit.AutoTab := True;
  Typed('192168100');
  Chk.IsTrue(FEdit.Focused);
  Say('200');
  Chk.IsTrue(FOther.Focused);
  Chk.AreEqual('192.168.100.200', FEdit.Text);
end;

procedure TIPEditTests.Keys_SelectAllAndDelete;
begin
  FEdit.Text := '10.20.30.40';
  Ctrl(Ord('A'));
  Chk.AreEqual('[10.20.30.40]', State);
  Press(VK_DELETE);
  Chk.AreEqual('|', State);
  Chk.IsTrue(FEdit.IsEmpty);
end;

procedure TIPEditTests.Keys_Undo;
begin
  Typed('10.20');
  Ctrl(Ord('Z'));
  Chk.AreEqual('10...', FEdit.Text);
  Ctrl(Ord('Z'));
  Chk.AreEqual('', FEdit.Text);
  Ctrl(Ord('Y'));
  Chk.AreEqual('10...', FEdit.Text);
  FEdit.Text := '10.20.30.40';
  FEdit.SelectAll;
  Press(VK_DELETE);
  Ctrl(Ord('Z'));
  Chk.AreEqual('[10.20.30.40]', State);
  Typed('256');
  Ctrl(Ord('Z'));
  Chk.AreEqual('', FEdit.ErrorText, 'the error goes with the number');
end;

procedure TIPEditTests.Keys_Escape;
begin
  FEdit.Text := '10.20.30.40';
  FEdit.SelectAll;
  Say('7');
  Chk.IsTrue(FEdit.TakeBackEdit);
  Chk.AreEqual('10.20.30.40', FEdit.Text);
end;

procedure TIPEditTests.Paste_WholeAddress;
begin
  Start('1.2.3.4', 3);
  FEdit.Paste(' 192.168.0.10'#13#10);
  Chk.AreEqual('192.168.0.10|', State, 'the whole box, wherever the caret was');
  FEdit.Paste('010.001.002.003');
  Chk.AreEqual('10.1.2.3', FEdit.Text);
  Ctrl(Ord('Z'));
  Chk.AreEqual('192.168.0.10', FEdit.Text);
end;

procedure TIPEditTests.Paste_OnePart;
begin
  Start('10.20.30.40', 3);
  FEdit.SelLength := 2;
  FEdit.Paste('168');
  Chk.AreEqual('10.168|.30.40', State);
  FEdit.Paste('5');
  Chk.AreEqual('10.168.30.40', FEdit.Text, 'no fourth digit');
  FEdit.Text := '';
  FEdit.Paste('77');
  Chk.AreEqual('77|...', State);
end;

procedure TIPEditTests.Paste_WhatIsNone;
begin
  for var Text in TArray<string>.Create('1.2.3', '1.2.3.4.5', '1.2.3.256', '1.2..4', '1.2.3.4/24', '1.2.3.4:80', '-1.2.3.4',
    '::1', 'localhost', '999', '1234', '1.2.3.0004', '1 2 3 4', '') do
  begin
    FEdit.Text := '9.8.7.6';
    Changes := 0;
    FEdit.Paste(Text);
    Chk.AreEqual('9.8.7.6', FEdit.Text, Text);
    Chk.AreEqual(0, Changes, Text);
  end;
end;

procedure TIPEditTests.Copy_IsTheWholeAddress;
begin
  FEdit.Text := '10.20.30.40';
  FEdit.SelectAll;
  Chk.AreEqual('10.20.30.40', FEdit.Copied);
  FEdit.SelStart := 0;
  Chk.IsTrue(FEdit.Shortened = [emcCopy, emcCut], 'the menu copies without a selection');
  FEdit.ReadOnly := True;
  Chk.IsTrue(FEdit.Shortened = [emcCopy]);
end;

procedure TIPEditTests.Value_EmptyIsNotZero;
begin
  Chk.IsTrue(FEdit.IsEmpty);
  Chk.IsFalse(FEdit.IsComplete);
  Chk.AreEqual('', FEdit.Text);
  Typed('0.0.0.0');
  Chk.IsFalse(FEdit.IsEmpty);
  Chk.IsTrue(FEdit.IsComplete);
  Chk.IsTrue(FEdit.Address = 0);
end;

procedure TIPEditTests.Value_Partial;
begin
  Typed('192.168');
  Chk.AreEqual('192.168..', FEdit.Text);
  Chk.IsFalse(FEdit.IsEmpty);
  Chk.IsFalse(FEdit.IsComplete);
  var Address: Cardinal := 5;
  Chk.IsFalse(FEdit.TryGetAddress(Address));
  Chk.IsTrue(Address = 0);
  try
    Address := FEdit.Address;
    Fail('half an address has no value');
  except
    on EConvertError do;
  end;
  var Reason: string;
  Chk.IsFalse(FEdit.ValidateInput(Reason));
  Chk.IsTrue(FEdit.InputUnread(Reason));
end;

procedure TIPEditTests.Value_AddressAndOctets;
begin
  FEdit.Address := $C0A80001;
  Chk.AreEqual('192.168.0.1', FEdit.Text);
  Chk.IsTrue(FEdit.Address = $C0A80001);
  FEdit.Address := $FFFFFFFF;
  Chk.AreEqual('255.255.255.255', FEdit.Text);
  Chk.IsTrue(FEdit.Address = $FFFFFFFF);
  FEdit.Text := '';
  FEdit.Octets[1] := 168;
  Chk.AreEqual('.168..', FEdit.Text);
  Chk.AreEqual(168, FEdit.Octets[1]);
  try
    FEdit.Octets[0] := FEdit.Octets[2];
    Fail('an empty part has no value');
  except
    on EConvertError do;
  end;
  try
    FEdit.Octets[4] := 1;
    Fail('four parts');
  except
    on ERangeError do;
  end;
end;

procedure TIPEditTests.Value_FromCode;
begin
  FEdit.Text := ' 010.1.2.3 ';
  Chk.AreEqual('10.1.2.3', FEdit.Text);
  for var Text in TArray<string>.Create('1.2.3', 'x', '1.2.3.256', '1.2.3.4.5') do
  begin
    try
      SetTextTo(Text);
      Fail(Text);
    except
      on EConvertError do;
    end;
    Chk.AreEqual('10.1.2.3', FEdit.Text, 'the text stays');
  end;
  FEdit.Text := '10.1..';
  Chk.AreEqual('10.1..', FEdit.Text, 'what Text gave can be put back');
end;

procedure TIPEditTests.Value_FormFile;
begin
  FEdit.OnChange := nil;
  FEdit.Text := '10.1.2.3';
  var Stream := autofree TMemoryStream.Create;
  Stream.WriteComponent(FEdit);
  Stream.Position := 0;
  var Again := autofree TIPEdit.Create(nil);
  Stream.ReadComponent(Again);
  Chk.AreEqual('10.1.2.3', Again.Text);
  Chk.IsTrue(Again.IsComplete);
end;

procedure TIPEditTests.Value_PartialHoldsOk;
begin
  Typed('192.168');
  Press(VK_RETURN);
  Chk.AreEqual(0, Oks, 'a half address is not accepted');
  Chk.IsTrue(FEdit.Focused);
  Chk.AreNotEqual('', FEdit.ErrorText);
  Typed('192.168.0.1');
  Chk.AreEqual('', FEdit.ErrorText);
  Press(VK_RETURN);
  Chk.AreEqual(1, Oks);
end;

procedure TIPEditTests.Value_Required;
begin
  var Reason: string;
  Chk.IsTrue(FEdit.ValidateInput(Reason), 'may be empty');
  FEdit.Required := True;
  Chk.IsFalse(FEdit.ValidateInput(Reason));
  FEdit.Text := '0.0.0.0';
  Chk.IsTrue(FEdit.ValidateInput(Reason));
end;

procedure TIPEditTests.Value_Changes;
begin
  Say('192.');
  Chk.AreEqual(3, Changes, 'one for each digit, none for the dot');
  Press(VK_TAB);
  Chk.AreEqual(3, Changes, 'none for leaving');
  FEdit.Text := '192...';
  Chk.AreEqual(3, Changes, 'the same text');
  FEdit.Address := 1;
  Chk.AreEqual(4, Changes);
end;

procedure TIPEditTests.ReadOnly_KeepsItsValue;
begin
  FEdit.Text := '10.20.30.40';
  FEdit.ReadOnly := True;
  FEdit.SelectAll;
  Say('5');
  Press(VK_DELETE);
  Press(VK_BACK);
  Ctrl(VK_DELETE);
  FEdit.Paste('1.2.3.4');
  Chk.AreEqual('10.20.30.40', FEdit.Text);
end;

procedure TIPEditTests.Mouse_FindsThePart;
begin
  FEdit.Text := '1.20.3.4';
  var Middle := FEdit.Top + FEdit.Height div 2;
  for var Position := 0 to Length(FEdit.Text) do
  begin
    var Place := MakeLong(FEdit.Left + FEdit.XOf(Position), Middle);
    SendMessage(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Place);
    SendMessage(Form.Handle, WM_LBUTTONUP, 0, Place);
    Chk.AreEqual(Position, FEdit.SelStart);
  end;
  SendMessage(Form.Handle, WM_LBUTTONDBLCLK, MK_LBUTTON, MakeLong(FEdit.Left + FEdit.XOf(3), Middle));
  Chk.AreEqual('1.[20].3.4', State);
  Chk.AreEqual('20', FEdit.Copied);
end;

procedure TIPEditTests.Uia_Value;
begin
  var Access: IAccessibleControl;
  Chk.IsTrue(Supports(FEdit, IAccessibleControl, Access));
  Access.UIASetValue('10.1.2.3');
  Chk.AreEqual('10.1.2.3', Access.UIAValue);
  Access.UIASetValue('nonsense');
  Chk.AreEqual('10.1.2.3', Access.UIAValue);
  FEdit.ReadOnly := True;
  Access.UIASetValue('1.1.1.1');
  Chk.AreEqual('10.1.2.3', Access.UIAValue);
end;

procedure TIPEditTests.Message_SetText;
begin
  SendMessage(FEdit.Handle, WM_SETTEXT, 0, LPARAM(PChar('10.1.2.3')));
  Chk.AreEqual('10.1.2.3', FEdit.Text);
  SendMessage(FEdit.Handle, WM_SETTEXT, 0, LPARAM(PChar('nonsense')));
  Chk.AreEqual('10.1.2.3', FEdit.Text);
end;

initialization
  RegisterTest(TIPEditTests);

end.
