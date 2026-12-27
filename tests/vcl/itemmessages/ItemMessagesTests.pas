/// <summary>The messages of Win32's combo and list boxes, sent to one and to ours.</summary>
unit ItemMessagesTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Base.Forms,
  Vcl.Forms,
  Vcl.ComboBox,
  Vcl.ListBox,
  Vcl.Graphics;
{$ENDREGION}

type
  { both boxes, asked the same: the answer, the items, the chosen one and the text }
  TPairTests = class(TTestCase)
  protected
    FHost: TForm;
    FNative: HWND;
    FOurs: HWND;
    procedure SetUp; override;
    procedure TearDown; override;
    procedure MakeNative(const AClass: string; AStyle: Cardinal);
    function State(AWindow: HWND): string; virtual; abstract;
    procedure Same(const AName: string; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; AWithAnswer: Boolean = True);
    procedure SameText(const AName: string; AMsg: Cardinal; AWParam: WPARAM; const AText: string);
  end;

  TComboMessageTests = class(TPairTests)
  private
    FCombo: TComboBox;
    FEvents: Integer;
    procedure Counted(ASender: TObject);
    procedure MakePair(AStyle: TComboStyle; ASorted: Boolean = False);
    procedure CommonMessages;
  protected
    procedure SetUp; override;
    function State(AWindow: HWND): string; override;
  published
    procedure Empty_NothingIsChosen;
    procedure DropDown_AnswersAsWin32;
    procedure DropDownList_AnswersAsWin32;
    procedure Sorted_AnswersAsWin32;
    procedure EditSelection_AsWin32;
    procedure ItemText_FillsNoMoreThanItsLength;
    procedure Ansi_IsTranslated;
    procedure Messages_AreTheProperties;
    procedure Messages_RaiseNoEvent;
    procedure ItemData_LeavesTheItemsValue;
    procedure SameNames_ChosenByNumber;
    procedure ShowDropDown_OpensAndCloses;
    procedure DerivedClass_ComesFirst;
  end;

  TListMessageTests = class(TPairTests)
  private
    FList: TListBox;
    FEvents: Integer;
    procedure Counted(ASender: TObject; AIndex: Integer);
    procedure MakePair(AMultiSelect: Boolean; ASorted: Boolean = False);
    procedure CommonMessages;
    procedure GetVirtualItem(ASender: TObject; AIndex: Integer; AItem: TListItem);
  protected
    procedure SetUp; override;
    function State(AWindow: HWND): string; override;
  published
    procedure Empty_NothingIsChosen;
    procedure Single_AnswersAsWin32;
    procedure Multiple_AnswersAsWin32;
    procedure Sorted_AnswersAsWin32;
    procedure Places_AsWin32;
    procedure ItemText_FillsNoMoreThanItsLength;
    procedure Messages_AreTheProperties;
    procedure Messages_RaiseNoEvent;
    procedure VirtualList_KeepsItsItems;
    procedure HorizontalExtent_ScrollsTheText;
    procedure HorizontalExtent_MovesTheCheckBox;
  end;

implementation

{$REGION 'TPairTests'}
procedure TPairTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-20000, 0, 500, 300);
end;

procedure TPairTests.TearDown;
begin
  if FNative <> 0 then
    DestroyWindow(FNative);
  FNative := 0;
  FreeAndNil(FHost);
end;

procedure TPairTests.MakeNative(const AClass: string; AStyle: Cardinal);
begin
  if FNative <> 0 then
    DestroyWindow(FNative);
  FNative := CreateWindowExW(0, PChar(AClass), nil, WS_POPUP or WS_VSCROLL or AStyle, 0, 0, 150, 200, 0, 0, HInstance, nil);
  Chk.IsTrue(FNative <> 0, 'Win32''s own');
end;

procedure TPairTests.Same(const AName: string; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; AWithAnswer: Boolean);

  function Send(AWindow: HWND): string;
  begin
    var Answer := Integer(SendMessage(AWindow, AMsg, AWParam, ALParam));
    Result := State(AWindow);
    if AWithAnswer then
      Result := IntToStr(Answer) + ' ' + Result;
  end;

begin
  var Expected := Send(FNative);
  Chk.AreEqual(Expected, Send(FOurs), AName);
end;

procedure TPairTests.SameText(const AName: string; AMsg: Cardinal; AWParam: WPARAM; const AText: string);
begin
  Same(AName + ' "' + AText + '" ' + IntToStr(NativeInt(AWParam)), AMsg, AWParam, LPARAM(PChar(AText)));
end;
{$ENDREGION}

{$REGION 'TComboMessageTests'}
type
  { a ported combo with a message method of its own }
  TOwnCombo = class(TComboBox)
  public
    Seen: Integer;
    procedure CBAddString(var AMessage: TMessage); message CB_ADDSTRING;
  end;

procedure TOwnCombo.CBAddString(var AMessage: TMessage);
begin
  Inc(Seen);
  inherited;
end;

procedure TComboMessageTests.SetUp;
begin
  inherited;
  FCombo := TComboBox.Create(FHost);
  FCombo.Parent := FHost;
  FCombo.SetBounds(10, 10, 150, 26);
  FOurs := FCombo.Handle;
  FEvents := 0;
end;

procedure TComboMessageTests.Counted(ASender: TObject);
begin
  Inc(FEvents);
end;

procedure TComboMessageTests.MakePair(AStyle: TComboStyle; ASorted: Boolean);
begin
  var Style: Cardinal := if AStyle = csDropDown then CBS_DROPDOWN else CBS_DROPDOWNLIST;
  if ASorted then
    Style := Style or CBS_SORT;
  MakeNative('COMBOBOX', Style);
  FCombo.Style := AStyle;
  FCombo.Sorted := ASorted;
  FCombo.Items.Clear;
  FCombo.Text := '';
end;

{ ours by its properties, so that the messages are not checked by themselves }
function TComboMessageTests.State(AWindow: HWND): string;
begin
  var Lines := autofree TStringList.Create;
  var Chosen: Integer;
  var Text: string;
  var Buffer: array[0..255] of Char;
  if AWindow = FNative then
  begin
    for var I := 0 to SendMessage(FNative, CB_GETCOUNT, 0, 0) - 1 do
    begin
      SendMessage(FNative, CB_GETLBTEXT, I, LPARAM(@Buffer));
      Lines.Add(string(PChar(@Buffer[0])));
    end;
    Chosen := SendMessage(FNative, CB_GETCURSEL, 0, 0);
    GetWindowText(FNative, Buffer, Length(Buffer));
    Text := string(PChar(@Buffer[0]));
  end
  else
  begin
    Lines.Assign(FCombo.Items);
    Chosen := FCombo.ItemIndex;
    Text := FCombo.Text;
  end;
  Result := Format('%s = %d "%s"', [Lines.CommaText, Chosen, Text]);
end;

{ the "List index (0) out of bounds" of a ported combo: it was told that item 0 is chosen }
procedure TComboMessageTests.Empty_NothingIsChosen;
begin
  Chk.AreEqual(CB_ERR, Integer(SendMessage(FCombo.Handle, CB_GETCURSEL, 0, 0)));
  Chk.AreEqual(CB_ERR, Integer(FCombo.Perform(CB_GETCURSEL, 0, 0)), 'Perform');
  for var Style in TArray<TComboStyle>.Create(csDropDown, csDropDownList) do
  begin
    MakePair(Style);
    Same('CB_GETCURSEL', CB_GETCURSEL, 0, 0);
    Same('CB_GETCOUNT', CB_GETCOUNT, 0, 0);
    Same('CB_SETCURSEL', CB_SETCURSEL, 0, 0);
    Same('CB_GETLBTEXTLEN', CB_GETLBTEXTLEN, 0, 0);
    Same('CB_GETITEMDATA', CB_GETITEMDATA, 0, 0);
    Same('CB_DELETESTRING', CB_DELETESTRING, 0, 0);
    SameText('CB_FINDSTRING', CB_FINDSTRING, WPARAM(-1), 'a');
    Same('CB_GETDROPPEDSTATE', CB_GETDROPPEDSTATE, 0, 0);
  end;
end;

procedure TComboMessageTests.CommonMessages;
begin
  for var Text in TArray<string>.Create('Beta', 'alpha', 'Alphabet', 'beta', 'Écu', '가나') do
    SameText('CB_ADDSTRING', CB_ADDSTRING, 0, Text);
  for var Start in TArray<Integer>.Create(-1, 0, 1, 2, 3, 6, 7, 99) do
  begin
    for var Text in TArray<string>.Create('al', 'BETA', 'éc', '가', 'zz', '') do
    begin
      SameText('CB_FINDSTRING', CB_FINDSTRING, WPARAM(Start), Text);
      SameText('CB_FINDSTRINGEXACT', CB_FINDSTRINGEXACT, WPARAM(Start), Text);
    end;
  end;
  for var Index in TArray<Integer>.Create(1, 99, -5, -1, 2) do
    Same('CB_SETCURSEL ' + IntToStr(Index), CB_SETCURSEL, WPARAM(Index), 0);
  SameText('CB_INSERTSTRING, before the chosen one', CB_INSERTSTRING, 0, 'zero');
  SameText('CB_INSERTSTRING, beyond', CB_INSERTSTRING, 99, 'no');
  SameText('CB_INSERTSTRING, at the end', CB_INSERTSTRING, WPARAM(-1), 'last');
  SameText('CB_INSERTSTRING, no such place', CB_INSERTSTRING, WPARAM(-3), 'no');
  Same('CB_DELETESTRING, before the chosen one', CB_DELETESTRING, 0, 0);
  Same('CB_DELETESTRING, beyond', CB_DELETESTRING, 99, 0);
  Same('CB_DELETESTRING -1', CB_DELETESTRING, WPARAM(-1), 0);
  Same('CB_DELETESTRING, the chosen one', CB_DELETESTRING, 2, 0);
  for var Index in TArray<Integer>.Create(0, 3, 99, -1) do
    Same('CB_GETLBTEXTLEN ' + IntToStr(Index), CB_GETLBTEXTLEN, WPARAM(Index), 0);
  SameText('CB_SELECTSTRING', CB_SELECTSTRING, WPARAM(-1), 'alp');
  SameText('CB_SELECTSTRING, none', CB_SELECTSTRING, WPARAM(-1), 'zz');
  SameText('CB_SELECTSTRING, empty', CB_SELECTSTRING, WPARAM(-1), '');
  Same('CB_SETITEMDATA', CB_SETITEMDATA, 1, 77);
  Same('CB_GETITEMDATA', CB_GETITEMDATA, 1, 0);
  Same('CB_SETITEMDATA, beyond', CB_SETITEMDATA, 99, 1);
  Same('CB_SETITEMDATA, all', CB_SETITEMDATA, WPARAM(-1), 5);
  for var Index in TArray<Integer>.Create(0, 1, 99, -1) do
    Same('CB_GETITEMDATA ' + IntToStr(Index), CB_GETITEMDATA, WPARAM(Index), 0);
  Same('CB_SETDROPPEDWIDTH', CB_SETDROPPEDWIDTH, 300, 0);
  Same('CB_GETDROPPEDWIDTH', CB_GETDROPPEDWIDTH, 0, 0);
  Same('CB_SETDROPPEDWIDTH, narrower', CB_SETDROPPEDWIDTH, 50, 0);
  Same('CB_GETDROPPEDWIDTH, narrower', CB_GETDROPPEDWIDTH, 0, 0);
  Same('CB_SETITEMHEIGHT', CB_SETITEMHEIGHT, 0, 30);
  Same('CB_GETITEMHEIGHT', CB_GETITEMHEIGHT, 0, 0);
  Same('CB_SETITEMHEIGHT 0', CB_SETITEMHEIGHT, 0, 0);
  Same('CB_SETITEMHEIGHT, the field', CB_SETITEMHEIGHT, WPARAM(-1), 40);
  Same('CB_GETITEMHEIGHT, the field', CB_GETITEMHEIGHT, WPARAM(-1), 0);
  var Native: TRect;
  GetWindowRect(FNative, Native);
  Chk.AreEqual(Native.Height, FCombo.Height, 'the control is as high as Win32''s');
  Same('CB_SETMINVISIBLE', CB_SETMINVISIBLE, 5, 0);
  Same('CB_GETMINVISIBLE', CB_GETMINVISIBLE, 0, 0);
  Same('CB_GETEXTENDEDUI', CB_GETEXTENDEDUI, 0, 0);
  Same('CB_GETHORIZONTALEXTENT', CB_GETHORIZONTALEXTENT, 0, 0);
  Same('CB_RESETCONTENT', CB_RESETCONTENT, 0, 0, False);
end;

procedure TComboMessageTests.DropDown_AnswersAsWin32;
begin
  MakePair(csDropDown);
  CommonMessages;
end;

procedure TComboMessageTests.DropDownList_AnswersAsWin32;
begin
  MakePair(csDropDownList);
  CommonMessages;
end;

procedure TComboMessageTests.Sorted_AnswersAsWin32;
begin
  MakePair(csDropDownList, True);
  for var Text in TArray<string>.Create('b', 'a', 'c') do
    SameText('CB_ADDSTRING', CB_ADDSTRING, 0, Text);
  Same('CB_SETCURSEL', CB_SETCURSEL, 1, 0);
  SameText('CB_ADDSTRING, before the chosen one', CB_ADDSTRING, 0, 'aa');
  SameText('CB_INSERTSTRING, where it is told', CB_INSERTSTRING, 0, 'z');
end;

procedure TComboMessageTests.EditSelection_AsWin32;

  procedure Places(const AName: string; ALParam: LPARAM);
  begin
    Same(AName, CB_SETEDITSEL, 0, ALParam);
    Same('CB_GETEDITSEL after ' + AName, CB_GETEDITSEL, 0, 0);
  end;

begin
  for var Style in TArray<TComboStyle>.Create(csDropDown, csDropDownList) do
  begin
    MakePair(Style);
    SameText('CB_ADDSTRING', CB_ADDSTRING, 0, 'Hello');
    Same('CB_SETCURSEL', CB_SETCURSEL, 0, 0);
    Places('1..3', MakeLong(1, 3));
    Places('0..-1', MakeLong(0, $FFFF));
    Places('-1', MakeLong($FFFF, 0));
    Places('-1..-1', MakeLong($FFFF, $FFFF));
    Places('2..99', MakeLong(2, 99));
    Same('CB_LIMITTEXT', CB_LIMITTEXT, 7, 0);
  end;
  MakePair(csDropDown);
  FCombo.Text := 'Hello';
  FCombo.SelStart := 1;
  FCombo.SelLength := 3;
  var First: Cardinal := 99;
  var Last: Cardinal := 99;
  SendMessage(FOurs, CB_GETEDITSEL, WPARAM(@First), LPARAM(@Last));
  Chk.AreEqual(1, Integer(First));
  Chk.AreEqual(4, Integer(Last));
  Chk.AreEqual(7, FCombo.MaxLength, 'CB_LIMITTEXT is MaxLength');
end;

{ CB_GETLBTEXT is not told the size of the buffer: what CB_GETLBTEXTLEN said, and the #0 }
procedure TComboMessageTests.ItemText_FillsNoMoreThanItsLength;
begin
  FCombo.Items.Add('가나다');
  FCombo.Items.Add('');
  var Buffer: array[0..7] of Char;
  for var I := 0 to High(Buffer) do
    Buffer[I] := '#';
  Chk.AreEqual(3, Integer(SendMessage(FOurs, CB_GETLBTEXT, 0, LPARAM(@Buffer))));
  Chk.AreEqual('가나다'#0'####', string.Create(Buffer));
  Chk.AreEqual(0, Integer(SendMessage(FOurs, CB_GETLBTEXT, 1, LPARAM(@Buffer))));
  Chk.AreEqual(#0'나다'#0'####', string.Create(Buffer));
  Chk.AreEqual(CB_ERR, Integer(SendMessage(FOurs, CB_FINDSTRINGEXACT, WPARAM(-1), LPARAM(PChar('')))),
    'an empty text is found nowhere, as in Win32');
  Chk.AreEqual(CB_ERR, Integer(SendMessage(FOurs, CB_GETLBTEXT, 2, LPARAM(@Buffer))));
  Chk.AreEqual(CB_ERR, Integer(SendMessage(FOurs, CB_GETLBTEXT, 0, 0)), 'no buffer');
  Chk.AreEqual(CB_ERR, Integer(SendMessage(FOurs, CB_ADDSTRING, 0, 0)), 'no text');
end;

{ the message window is a Unicode one: Windows translates what SendMessageA sends }
procedure TComboMessageTests.Ansi_IsTranslated;
begin
  Chk.IsTrue(IsWindowUnicode(FOurs));
  Chk.AreEqual(0, Integer(SendMessageA(FOurs, CB_ADDSTRING, 0, LPARAM(PAnsiChar('Hello')))));
  Chk.AreEqual('Hello', FCombo.Items[0]);
  Chk.AreEqual(0, Integer(SendMessageA(FOurs, CB_FINDSTRINGEXACT, WPARAM(-1), LPARAM(PAnsiChar('hello')))));
  var Buffer: array[0..15] of AnsiChar;
  FillChar(Buffer, SizeOf(Buffer), Ord('#'));
  Chk.AreEqual(5, Integer(SendMessageA(FOurs, CB_GETLBTEXT, 0, LPARAM(@Buffer))));
  Chk.AreEqual('Hello', string(AnsiString(PAnsiChar(@Buffer[0]))));
  Chk.IsTrue(Buffer[6] = '#', 'nothing after it');
end;

procedure TComboMessageTests.Messages_AreTheProperties;
begin
  FCombo.Style := csDropDown;
  SendMessage(FOurs, CB_SETDROPPEDWIDTH, 320, 0);
  Chk.AreEqual(320, FCombo.DropdownWidth);
  FCombo.DropdownWidth := 0;
  Chk.AreEqual(FCombo.Width, Integer(SendMessage(FOurs, CB_GETDROPPEDWIDTH, 0, 0)), 'the control''s own');
  SendMessage(FOurs, CB_SETITEMHEIGHT, 0, MulDiv(28, FCombo.CurrentPPI, 96));
  Chk.AreEqual(28, FCombo.DropDownItemHeight);
  FCombo.DropDownItemHeight := 0;
  Chk.IsTrue(SendMessage(FOurs, CB_GETITEMHEIGHT, 0, 0) > 0, 'the list''s usual line');
  SendMessage(FOurs, CB_SETMINVISIBLE, 11, 0);
  Chk.AreEqual(11, FCombo.DropDownCount);
  FCombo.Items.Add('one');
  FCombo.Items.Add('two');
  FCombo.ItemIndex := 1;
  Chk.AreEqual(1, Integer(SendMessage(FOurs, CB_GETCURSEL, 0, 0)));
  FCombo.Text := 'typed';
  Chk.AreEqual(CB_ERR, Integer(SendMessage(FOurs, CB_GETCURSEL, 0, 0)), 'not an item');
  FCombo.Items.Objects[0] := Self;
  Chk.IsTrue(SendMessage(FOurs, CB_GETITEMDATA, 0, 0) = LRESULT(Pointer(Self)), 'Objects[]');

  var Place := Rect(0, 0, 0, 0);
  Chk.IsTrue(SendMessage(FOurs, CB_GETDROPPEDCONTROLRECT, 0, LPARAM(@Place)) <> 0);
  Chk.AreEqual(FCombo.Width, Place.Width);
  Chk.IsTrue(Place.Height > FCombo.Height, 'the control and its list');
end;

procedure TComboMessageTests.Messages_RaiseNoEvent;
begin
  FCombo.OnChange := Counted;
  FCombo.OnClick := Counted;
  SendMessage(FOurs, CB_ADDSTRING, 0, LPARAM(PChar('one')));
  SendMessage(FOurs, CB_ADDSTRING, 0, LPARAM(PChar('two')));
  SendMessage(FOurs, CB_SETCURSEL, 1, 0);
  SendMessage(FOurs, CB_SELECTSTRING, WPARAM(-1), LPARAM(PChar('one')));
  SendMessage(FOurs, CB_DELETESTRING, 0, 0);
  SendMessage(FOurs, CB_RESETCONTENT, 0, 0);
  Chk.AreEqual(0, FEvents);
end;

procedure TComboMessageTests.ItemData_LeavesTheItemsValue;
begin
  FCombo.AddItem('Seoul', '02');
  Chk.AreEqual(0, Integer(SendMessage(FOurs, CB_GETITEMDATA, 0, 0)), 'not the combo''s own object');
  SendMessage(FOurs, CB_SETITEMDATA, 0, 1234);
  Chk.AreEqual(1234, Integer(SendMessage(FOurs, CB_GETITEMDATA, 0, 0)));
  Chk.AreEqual('02', FCombo.Item[0].Value);
end;

procedure TComboMessageTests.SameNames_ChosenByNumber;
begin
  for var I := 1 to 3 do
    FCombo.Items.Add('Kim');
  SendMessage(FOurs, CB_SETCURSEL, 1, 0);
  Chk.AreEqual(1, FCombo.ItemIndex);
  SendMessage(FOurs, CB_INSERTSTRING, 0, LPARAM(PChar('Lee')));
  Chk.AreEqual(2, FCombo.ItemIndex, 'the same one, a place further');
  SendMessage(FOurs, CB_DELETESTRING, 0, 0);
  Chk.AreEqual(1, FCombo.ItemIndex);
  SendMessage(FOurs, CB_DELETESTRING, 1, 0);
  Chk.AreEqual(-1, FCombo.ItemIndex, 'gone, not the next of that name');
end;

procedure TComboMessageTests.ShowDropDown_OpensAndCloses;

  procedure Settle;
  begin
    for var I := 1 to 20 do
    begin
      Application.ProcessMessages;
      Sleep(5);
    end;
  end;

begin
  FCombo.Items.CommaText := 'one,two,three';
  FHost.Show;
  FCombo.OnCloseUp := Counted;

  { closed before it could open }
  Chk.AreEqual(1, Integer(SendMessage(FOurs, CB_SHOWDROPDOWN, 1, 0)));
  Chk.AreEqual(1, Integer(SendMessage(FOurs, CB_GETDROPPEDSTATE, 0, 0)), 'on its way');
  SendMessage(FOurs, CB_SHOWDROPDOWN, 0, 0);
  Chk.AreEqual(0, Integer(SendMessage(FOurs, CB_GETDROPPEDSTATE, 0, 0)));
  Settle;
  Chk.AreEqual(0, FEvents, 'it never opened');

  { asked twice, opened once; the item chosen meanwhile is the list's line }
  SendMessage(FOurs, CB_SHOWDROPDOWN, 1, 0);
  SendMessage(FOurs, CB_SHOWDROPDOWN, 1, 0);
  var Opened := 0;
  Vcl.Base.Forms.Queue(procedure
    begin
      Opened := SendMessage(FOurs, CB_GETDROPPEDSTATE, 0, 0);
      SendMessage(FOurs, CB_SETCURSEL, 2, 0);
      { F4 takes the list's line }
      SendMessage(FOurs, WM_KEYDOWN, VK_F4, 0);
    end);
  Settle;
  Chk.AreEqual(1, Opened, 'the list was open');
  Chk.AreEqual(1, FEvents, 'and closed');
  Chk.AreEqual(2, FCombo.ItemIndex);
  Chk.AreEqual(0, Integer(SendMessage(FOurs, CB_GETDROPPEDSTATE, 0, 0)));
end;

procedure TComboMessageTests.DerivedClass_ComesFirst;
begin
  var Own := TOwnCombo.Create(FHost);
  Own.Parent := FHost;
  Chk.AreEqual(0, Integer(SendMessage(Own.Handle, CB_ADDSTRING, 0, LPARAM(PChar('one')))), 'inherited answers');
  Chk.AreEqual(1, Own.Seen, 'its message method ran');
  Chk.AreEqual(1, Own.Items.Count);
end;
{$ENDREGION}

{$REGION 'TListMessageTests'}
const
  LINE_HEIGHT = 20;

procedure TListMessageTests.SetUp;
begin
  inherited;
  FList := TListBox.Create(FHost);
  FList.Parent := FHost;
  { as large inside as Win32's: ten lines }
  FList.SetBounds(10, 10, 150, 200);
  FList.ItemHeight := LINE_HEIGHT;
  FOurs := FList.Handle;
  FEvents := 0;
end;

procedure TListMessageTests.Counted(ASender: TObject; AIndex: Integer);
begin
  Inc(FEvents);
end;

procedure TListMessageTests.MakePair(AMultiSelect, ASorted: Boolean);
begin
  var Style: Cardinal := LBS_NOINTEGRALHEIGHT;
  if AMultiSelect then
    Style := Style or LBS_EXTENDEDSEL;
  if ASorted then
    Style := Style or LBS_SORT;
  MakeNative('LISTBOX', Style);
  SendMessage(FNative, LB_SETITEMHEIGHT, 0, LINE_HEIGHT);
  FList.MultiSelect := AMultiSelect;
  FList.Sorted := ASorted;
  FList.Clear;
end;

function TListMessageTests.State(AWindow: HWND): string;
begin
  var Lines := autofree TStringList.Create;
  var Chosen := '';
  if AWindow = FNative then
  begin
    var Buffer: array[0..255] of Char;
    for var I := 0 to SendMessage(FNative, LB_GETCOUNT, 0, 0) - 1 do
    begin
      SendMessage(FNative, LB_GETTEXT, I, LPARAM(@Buffer));
      Lines.Add(string(PChar(@Buffer[0])));
      if SendMessage(FNative, LB_GETSEL, I, 0) > 0 then
        Chosen := Chosen + IntToStr(I) + ' ';
    end;
  end
  else
  begin
    Lines.Assign(FList.Strings);
    for var I := 0 to Lines.Count - 1 do
      if FList.Selected[I] then
        Chosen := Chosen + IntToStr(I) + ' ';
  end;
  Result := Format('%s = %s', [Lines.CommaText, Chosen]);
end;

procedure TListMessageTests.Empty_NothingIsChosen;
begin
  Chk.AreEqual(LB_ERR, Integer(SendMessage(FList.Handle, LB_GETCURSEL, 0, 0)));
  MakePair(False);
  Same('LB_GETCURSEL', LB_GETCURSEL, 0, 0);
  Same('LB_GETCOUNT', LB_GETCOUNT, 0, 0);
  Same('LB_SETCURSEL', LB_SETCURSEL, 0, 0);
  Same('LB_GETTEXTLEN', LB_GETTEXTLEN, 0, 0);
  Same('LB_GETITEMDATA', LB_GETITEMDATA, 0, 0);
  Same('LB_DELETESTRING', LB_DELETESTRING, 0, 0);
  Same('LB_GETSEL', LB_GETSEL, 0, 0);
  Same('LB_GETTOPINDEX', LB_GETTOPINDEX, 0, 0);
  Same('LB_GETCARETINDEX', LB_GETCARETINDEX, 0, 0);
  Same('LB_GETANCHORINDEX', LB_GETANCHORINDEX, 0, 0);
  Same('LB_ITEMFROMPOINT', LB_ITEMFROMPOINT, 0, MakeLong(5, 5));
  Same('LB_GETSELCOUNT', LB_GETSELCOUNT, 0, 0);
end;

procedure TListMessageTests.CommonMessages;
begin
  for var Text in TArray<string>.Create('Beta', 'alpha', 'Alphabet', 'beta', 'Écu', '가나') do
    SameText('LB_ADDSTRING', LB_ADDSTRING, 0, Text);
  for var Start in TArray<Integer>.Create(-1, 0, 2, 5, 6, 99) do
  begin
    for var Text in TArray<string>.Create('al', 'BETA', 'éc', '가', 'zz', '') do
    begin
      SameText('LB_FINDSTRING', LB_FINDSTRING, WPARAM(Start), Text);
      SameText('LB_FINDSTRINGEXACT', LB_FINDSTRINGEXACT, WPARAM(Start), Text);
    end;
  end;
  SameText('LB_INSERTSTRING, beyond', LB_INSERTSTRING, 99, 'no');
  SameText('LB_INSERTSTRING, at the end', LB_INSERTSTRING, WPARAM(-1), 'last');
  for var Index in TArray<Integer>.Create(0, 3, 99, -1) do
  begin
    Same('LB_GETTEXTLEN ' + IntToStr(Index), LB_GETTEXTLEN, WPARAM(Index), 0);
    Same('LB_GETSEL ' + IntToStr(Index), LB_GETSEL, WPARAM(Index), 0);
  end;
  Same('LB_SETITEMDATA', LB_SETITEMDATA, 1, 77);
  Same('LB_GETITEMDATA', LB_GETITEMDATA, 1, 0);
  Same('LB_SETITEMDATA, beyond', LB_SETITEMDATA, 99, 1);
  Same('LB_GETITEMDATA, beyond', LB_GETITEMDATA, 99, 0);
  Same('LB_GETITEMHEIGHT', LB_GETITEMHEIGHT, 0, 0);
  Same('LB_SETITEMHEIGHT 0', LB_SETITEMHEIGHT, 0, 0);
  Same('LB_SETCOUNT, not a virtual one', LB_SETCOUNT, 5, 0);
  Same('LB_SETHORIZONTALEXTENT', LB_SETHORIZONTALEXTENT, 400, 0);
  Same('LB_GETHORIZONTALEXTENT', LB_GETHORIZONTALEXTENT, 0, 0);
  Same('LB_SETHORIZONTALEXTENT 0', LB_SETHORIZONTALEXTENT, 0, 0);
end;

procedure TListMessageTests.Single_AnswersAsWin32;
begin
  MakePair(False);
  CommonMessages;
  for var Index in TArray<Integer>.Create(1, 99, -5, -1, 2) do
  begin
    Same('LB_SETCURSEL ' + IntToStr(Index), LB_SETCURSEL, WPARAM(Index), 0);
    Same('LB_GETCURSEL', LB_GETCURSEL, 0, 0);
  end;
  SameText('LB_INSERTSTRING, before the chosen one', LB_INSERTSTRING, 0, 'zero');
  Same('LB_GETCURSEL', LB_GETCURSEL, 0, 0);
  Same('LB_DELETESTRING, before the chosen one', LB_DELETESTRING, 0, 0);
  Same('LB_DELETESTRING, after the chosen one', LB_DELETESTRING, 4, 0);
  Same('LB_DELETESTRING, beyond', LB_DELETESTRING, 99, 0);
  Same('LB_DELETESTRING, the chosen one', LB_DELETESTRING, 2, 0);
  Same('LB_GETCURSEL', LB_GETCURSEL, 0, 0);
  SameText('LB_SELECTSTRING', LB_SELECTSTRING, WPARAM(-1), 'alp');
  SameText('LB_SELECTSTRING, none', LB_SELECTSTRING, WPARAM(-1), 'zz');
  Same('LB_SETSEL', LB_SETSEL, 1, 0);
  Same('LB_SELITEMRANGE', LB_SELITEMRANGE, 1, MakeLong(0, 2));
  Same('LB_SELITEMRANGEEX', LB_SELITEMRANGEEX, 0, 2);
  Same('LB_GETSELCOUNT', LB_GETSELCOUNT, 0, 0);
  Same('LB_SETCARETINDEX', LB_SETCARETINDEX, 0, 0);
  Same('LB_RESETCONTENT', LB_RESETCONTENT, 0, 0);
end;

procedure TListMessageTests.Multiple_AnswersAsWin32;

  procedure SameChosen(ASize: Integer);

    function Chosen(AWindow: HWND): string;
    begin
      var Indices: array[0..15] of Integer;
      for var I := 0 to High(Indices) do
        Indices[I] := 777;
      Result := IntToStr(SendMessage(AWindow, LB_GETSELITEMS, ASize, LPARAM(@Indices))) + ':';
      for var I := 0 to High(Indices) do
        Result := Result + ' ' + IntToStr(Indices[I]);
    end;

  begin
    var Expected := Chosen(FNative);
    Chk.AreEqual(Expected, Chosen(FOurs), 'LB_GETSELITEMS ' + IntToStr(ASize));
  end;

begin
  MakePair(True);
  CommonMessages;
  Same('LB_SETCURSEL', LB_SETCURSEL, 1, 0);
  SameText('LB_SELECTSTRING', LB_SELECTSTRING, WPARAM(-1), 'alp');
  Same('LB_SETSEL 1', LB_SETSEL, 1, 1);
  Same('LB_SETSEL 3', LB_SETSEL, 1, 3);
  Same('LB_GETCARETINDEX', LB_GETCARETINDEX, 0, 0);
  Same('LB_GETANCHORINDEX', LB_GETANCHORINDEX, 0, 0);
  SameChosen(16);
  SameChosen(1);
  SameChosen(0);
  Same('LB_SETSEL, off', LB_SETSEL, 0, 1);
  Same('LB_GETCARETINDEX, off', LB_GETCARETINDEX, 0, 0);
  Same('LB_SETSEL, beyond', LB_SETSEL, 1, 99);
  Same('LB_SETSEL, all', LB_SETSEL, 1, -1);
  Same('LB_GETSELCOUNT', LB_GETSELCOUNT, 0, 0);
  Same('LB_SETSEL, none', LB_SETSEL, 0, -1);
  Same('LB_SELITEMRANGE', LB_SELITEMRANGE, 1, MakeLong(1, 3));
  Same('LB_SELITEMRANGE, beyond', LB_SELITEMRANGE, 1, MakeLong(5, 99));
  Same('LB_SELITEMRANGE, off', LB_SELITEMRANGE, 0, MakeLong(2, 2));
  Same('LB_SELITEMRANGEEX', LB_SELITEMRANGEEX, 0, 2);
  Same('LB_SELITEMRANGEEX, off', LB_SELITEMRANGEEX, 1, 0);
  Same('LB_SETCARETINDEX', LB_SETCARETINDEX, 4, 0);
  Same('LB_GETCARETINDEX', LB_GETCARETINDEX, 0, 0);
  Same('LB_SETCARETINDEX, beyond', LB_SETCARETINDEX, 99, 0);
  Same('LB_SETANCHORINDEX', LB_SETANCHORINDEX, 2, 0);
  Same('LB_GETANCHORINDEX', LB_GETANCHORINDEX, 0, 0);
  Same('LB_DELETESTRING', LB_DELETESTRING, 2, 0);
end;

procedure TListMessageTests.Sorted_AnswersAsWin32;
begin
  MakePair(False, True);
  for var Text in TArray<string>.Create('b', 'a', 'c') do
    SameText('LB_ADDSTRING', LB_ADDSTRING, 0, Text);
  Same('LB_SETCURSEL', LB_SETCURSEL, 1, 0);
  SameText('LB_ADDSTRING, before the chosen one', LB_ADDSTRING, 0, 'aa');
  SameText('LB_INSERTSTRING, where it is told', LB_INSERTSTRING, 0, 'z');
end;

procedure TListMessageTests.Places_AsWin32;

  procedure SameRect(AIndex: Integer);

    function RectOf(AWindow: HWND): string;
    begin
      var Place := Rect(9, 9, 9, 9);
      Result := IntToStr(SendMessage(AWindow, LB_GETITEMRECT, WPARAM(AIndex), LPARAM(@Place)));
      { not Right: Win32's rows end at the scroll bar, ours go under it }
      Result := Result + Format(': %d %d %d', [Place.Left, Place.Top, Place.Bottom]);
    end;

  begin
    var Expected := RectOf(FNative);
    Chk.AreEqual(Expected, RectOf(FOurs), 'LB_GETITEMRECT ' + IntToStr(AIndex));
  end;

  procedure SamePlaces;
  begin
    for var Index in TArray<Integer>.Create(0, 1, 4, 9, 12, 29, 30) do
      SameRect(Index);
    for var Y in TArray<Integer>.Create(0, 19, 20, 199, -5) do
      for var X in TArray<Integer>.Create(5, 100, 400, -1) do
        Same(Format('LB_ITEMFROMPOINT %d,%d', [X, Y]), LB_ITEMFROMPOINT, 0, MakeLong(Word(X), Word(Y)));
  end;

begin
  MakePair(False);
  for var I := 0 to 2 do
    SameText('LB_ADDSTRING', LB_ADDSTRING, 0, 'item ' + IntToStr(I));
  SamePlaces;
  for var I := 3 to 29 do
    SameText('LB_ADDSTRING', LB_ADDSTRING, 0, 'item ' + IntToStr(I));
  SamePlaces;
  for var Top in TArray<Integer>.Create(4, 99, -1, 29) do
  begin
    Same('LB_SETTOPINDEX ' + IntToStr(Top), LB_SETTOPINDEX, WPARAM(Top), 0);
    Same('LB_GETTOPINDEX', LB_GETTOPINDEX, 0, 0);
    SamePlaces;
  end;
  { below the list: the last row that is seen (Win32 says the one that would begin at the edge) }
  Chk.AreEqual(MakeLong(29, 1), Integer(SendMessage(FOurs, LB_ITEMFROMPOINT, 0, MakeLong(5, 500))));
end;

procedure TListMessageTests.ItemText_FillsNoMoreThanItsLength;
begin
  FList.Items.Add('가나다');
  var Buffer: array[0..7] of Char;
  for var I := 0 to High(Buffer) do
    Buffer[I] := '#';
  Chk.AreEqual(3, Integer(SendMessage(FOurs, LB_GETTEXT, 0, LPARAM(@Buffer))));
  Chk.AreEqual('가나다'#0'####', string.Create(Buffer));
  Chk.AreEqual(LB_ERR, Integer(SendMessage(FOurs, LB_GETTEXT, 1, LPARAM(@Buffer))));
  Chk.AreEqual(LB_ERR, Integer(SendMessage(FOurs, LB_GETTEXT, 0, 0)), 'no buffer');
end;

procedure TListMessageTests.Messages_AreTheProperties;
begin
  SendMessage(FOurs, LB_SETITEMHEIGHT, 0, 31);
  Chk.AreEqual(31, FList.ItemHeight);
  SendMessage(FOurs, LB_SETHORIZONTALEXTENT, 333, 0);
  Chk.AreEqual(333, FList.ScrollWidth);
  FList.ScrollWidth := 444;
  Chk.AreEqual(444, Integer(SendMessage(FOurs, LB_GETHORIZONTALEXTENT, 0, 0)));
  FList.Items.Add('one').Data := Self;
  Chk.IsTrue(SendMessage(FOurs, LB_GETITEMDATA, 0, 0) = LRESULT(Pointer(Self)), 'Objects[]');

  { Delphi's Items: the chosen item stays the chosen one }
  FList.Items.Add('two');
  FList.Items.Add('three');
  FList.SelectedIndex := 1;
  FList.Strings.Insert(0, 'zero');
  Chk.AreEqual(2, FList.SelectedIndex);
  FList.Strings.Delete(0);
  Chk.AreEqual(1, FList.SelectedIndex);
  FList.Strings.Delete(1);
  Chk.AreEqual(-1, FList.SelectedIndex, 'not the next one');
end;

procedure TListMessageTests.Messages_RaiseNoEvent;
begin
  FList.OnSelect := Counted;
  SendMessage(FOurs, LB_ADDSTRING, 0, LPARAM(PChar('one')));
  SendMessage(FOurs, LB_ADDSTRING, 0, LPARAM(PChar('two')));
  SendMessage(FOurs, LB_SETCURSEL, 1, 0);
  SendMessage(FOurs, LB_SELECTSTRING, WPARAM(-1), LPARAM(PChar('one')));
  SendMessage(FOurs, LB_DELETESTRING, 0, 0);
  FList.MultiSelect := True;
  SendMessage(FOurs, LB_SETSEL, 1, 0);
  Chk.AreEqual(0, FEvents);
end;

procedure TListMessageTests.GetVirtualItem(ASender: TObject; AIndex: Integer; AItem: TListItem);
begin
  AItem.Caption := 'row ' + IntToStr(AIndex);
end;

procedure TListMessageTests.VirtualList_KeepsItsItems;
begin
  FList.OnGetItem := GetVirtualItem;
  Chk.AreEqual(LB_OKAY, Integer(SendMessage(FOurs, LB_SETCOUNT, 1000, 0)));
  Chk.AreEqual(1000, FList.VirtualCount);
  Chk.AreEqual(1000, Integer(SendMessage(FOurs, LB_GETCOUNT, 0, 0)));
  Chk.AreEqual(7, Integer(SendMessage(FOurs, LB_GETTEXTLEN, 998, 0)));
  Chk.AreEqual(500, Integer(SendMessage(FOurs, LB_FINDSTRINGEXACT, WPARAM(-1), LPARAM(PChar('ROW 500')))));
  Chk.AreEqual(LB_ERR, Integer(SendMessage(FOurs, LB_ADDSTRING, 0, LPARAM(PChar('one')))));
  Chk.AreEqual(LB_ERR, Integer(SendMessage(FOurs, LB_INSERTSTRING, 0, LPARAM(PChar('one')))));
  Chk.AreEqual(LB_ERR, Integer(SendMessage(FOurs, LB_DELETESTRING, 0, 0)));
  Chk.AreEqual(LB_ERR, Integer(SendMessage(FOurs, LB_SETITEMDATA, 0, 1)));
end;

type
  { a list drawn on a bitmap, scrolled }
  TDrawnList = class(TListBox)
  public
    { the columns something dark is in, of row 0; Right -1: none }
    function Ink: TRect;
    procedure Press(AX, AY: Integer);
    property ScrollLeft;
    property ContentWidth;
  end;

function TDrawnList.Ink: TRect;
begin
  var Picture := autofree TBitmap.Create;
  Picture.PixelFormat := pf32bit;
  Picture.SetSize(Width, Height);
  PaintTo(Picture.Canvas.Handle, 0, 0);
  Result := Rect(MaxInt, 0, -1, 0);
  for var Y := 2 to ItemHeight - 3 do
    for var X := 2 to Width - 3 do
    begin
      var Dot := ColorToRGB(Picture.Canvas.Pixels[X, Y]);
      if GetRValue(Dot) + GetGValue(Dot) + GetBValue(Dot) < 300 then
      begin
        if X < Result.Left then
          Result.Left := X;
        if X > Result.Right then
          Result.Right := X;
      end;
    end;
end;

procedure TDrawnList.Press(AX, AY: Integer);
begin
  MouseDown(mbLeft, [], AX, AY);
  MouseUp(mbLeft, [], AX, AY);
end;

procedure TListMessageTests.HorizontalExtent_ScrollsTheText;
begin
  var Drawn := TDrawnList.Create(FHost);
  Drawn.Parent := FHost;
  Drawn.SetBounds(200, 10, 150, 100);
  Drawn.UseTheme := False;
  Drawn.Color := clWhite;
  { cut short with an ellipsis: it is wider than the list }
  Drawn.Items.Add(StringOfChar('W', 40));
  Drawn.ScrollLeft := 100;
  Chk.AreEqual(0, Drawn.ScrollLeft, 'nothing to scroll to');
  FHost.Show;
  var Before := Drawn.Ink;
  Chk.IsTrue(Before.Right > 0, 'the text is drawn');

  SendMessage(Drawn.Handle, LB_SETHORIZONTALEXTENT, 1000, 0);
  Drawn.Ink;
  Chk.AreEqual(1000, Drawn.ContentWidth);
  Drawn.ScrollLeft := 60;
  Chk.AreEqual(60, Drawn.ScrollLeft);
  Chk.IsTrue(Drawn.Ink.Left < Before.Left, 'the text begins to the left of the list');
  { past the whole text }
  Drawn.ScrollLeft := 850;
  Chk.IsTrue(Drawn.Ink.Right < 0, 'nothing of it is left');
  SendMessage(Drawn.Handle, LB_SETHORIZONTALEXTENT, 0, 0);
  Chk.AreEqual(Before.Left, Drawn.Ink.Left, 'as before');
end;

procedure TListMessageTests.HorizontalExtent_MovesTheCheckBox;
begin
  var Drawn := TDrawnList.Create(FHost);
  Drawn.Parent := FHost;
  Drawn.SetBounds(200, 10, 150, 100);
  Drawn.ShowCheckBoxes := True;
  Drawn.Items.Add('one');
  FHost.Show;
  Drawn.Press(10, 10);
  Chk.IsTrue(Drawn.Items[0].Checked);
  Drawn.ScrollWidth := 500;
  Drawn.Ink;
  Drawn.ScrollLeft := 100;
  Drawn.Press(10, 10);
  Chk.IsTrue(Drawn.Items[0].Checked, 'the box is not there');
  Chk.AreEqual(0, Drawn.SelectedIndex, 'the item is');
end;
{$ENDREGION}

initialization
  RegisterTests([TComboMessageTests, TListMessageTests]);

end.
