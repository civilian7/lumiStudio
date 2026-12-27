{ What a person can find out about the keys: those of the field, in the status bar, and the letters after & that the
  build checks. }
unit KeyHintTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.Base.Controls,
  Vcl.FieldKeys,
  Vcl.FormFile,
  Vcl.FormFile.Check,
  Vcl.ShortCuts,
  Vcl.Buttons,
  Vcl.ButtonEdit,
  Vcl.ComboBox,
  Vcl.PageControl,
  Vcl.DateTimePicker,
  Vcl.Edit,
  Vcl.Labels,
  Vcl.StatusBar,
  Vcl.Forms;
{$ENDREGION}

type
  TKeyHintTests = class(TKeyTestCase)
  private
    procedure AddKey(AShortCut: TShortCut; const ACaption: string);
    function Codes(const ABody: string): string;
  protected
    procedure TearDown; override;
  published
    procedure Hints_OfTheProgramAndTheField;
    procedure Hints_TheOneThatRuns;
    procedure Hints_NotForAButton;
    procedure StatusBar_FollowsTheFocus;
    procedure StatusBar_AMessageFirst;
    procedure StatusBar_OffAsBefore;
    procedure Letters_Twice;
    procedure Letters_OnTwoPages;
    procedure Letters_LabelLeadsNowhere;
    procedure Letters_AnAmpersandIsNoLetter;
    procedure Letters_OfTheBaseForm;
    procedure Letters_OfTheMenuBar;
  end;

implementation

type
  { the forms the letters are checked in }
  TLetterForm = class(TForm)
  end;

  TLaterForm = class(TLetterForm)
  end;

  TPanelAccess = class(TStatusPanel);

procedure TKeyHintTests.TearDown;
begin
  Application.FieldKeys.Clear;
  inherited;
end;

procedure TKeyHintTests.AddKey(AShortCut: TShortCut; const ACaption: string);
begin
  Application.FieldKeys.Add(AShortCut, ACaption,
    procedure(AField: TControl; var AHandled: Boolean)
    begin
    end);
end;

procedure TKeyHintTests.Hints_OfTheProgramAndTheField;
begin
  AddKey(ShortCut(VK_F2, []), 'Customer');
  var Combo := TComboBox.Create(Form);
  Place(Combo, 0);
  var Hints := FieldKeyHints(Combo);
  Chk.AreEqual(2, Length(Hints));
  Chk.AreEqual('Customer', Hints[0].Caption);
  Chk.AreEqual(Integer(ShortCut(VK_F4, [])), Integer(Hints[1].ShortCut));
  Chk.IsTrue(FieldKeyHintText(Combo).StartsWith('F2 Customer   F4 '));
  var Field := TButtonEdit.Create(Form);
  Place(Field, 1);
  Field.Buttons.Add('search', bpRight).Hint := 'Find';
  Chk.AreEqual('F2 Customer   F4 Find', FieldKeyHintText(Field));
end;

procedure TKeyHintTests.Hints_TheOneThatRuns;
begin
  AddKey(ShortCut(VK_F4, []), 'Mine');
  var Combo := TComboBox.Create(Form);
  Place(Combo, 0);
  Chk.AreEqual('F4 Mine', FieldKeyHintText(Combo), 'the program''s comes before the list');
end;

procedure TKeyHintTests.Hints_NotForAButton;
begin
  AddKey(ShortCut(VK_F2, []), 'Customer');
  Chk.AreEqual('', FieldKeyHintText(Ok));
  Chk.AreEqual('', FieldKeyHintText(nil));
end;

procedure TKeyHintTests.StatusBar_FollowsTheFocus;
begin
  AddKey(ShortCut(VK_F2, []), 'Customer');
  var Bar := TStatusBar.Create(Form);
  Bar.Parent := Form;
  Bar.IdleText := 'idle';
  Bar.ShowFieldKeys := True;
  var Panel := Bar.Panels.Add('message');
  Panel.Kind := spkMessage;
  var Edit := TEdit.Create(Form);
  Place(Edit, 0);
  Form.Show;
  Edit.SetFocus;
  Chk.AreEqual('F2 Customer', TPanelAccess(Panel).DisplayText);
  Ok.SetFocus;
  Chk.AreEqual('idle', TPanelAccess(Panel).DisplayText);
end;

procedure TKeyHintTests.StatusBar_AMessageFirst;
begin
  AddKey(ShortCut(VK_F2, []), 'Customer');
  var Bar := TStatusBar.Create(Form);
  Bar.Parent := Form;
  Bar.ShowFieldKeys := True;
  var Panel := Bar.Panels.Add('message');
  Panel.Kind := spkMessage;
  var Edit := TEdit.Create(Form);
  Place(Edit, 0);
  Form.Show;
  Edit.SetFocus;
  Panel.Text := 'saved';
  Chk.AreEqual('saved', TPanelAccess(Panel).DisplayText);
end;

procedure TKeyHintTests.StatusBar_OffAsBefore;
begin
  AddKey(ShortCut(VK_F2, []), 'Customer');
  var Bar := TStatusBar.Create(Form);
  Bar.Parent := Form;
  Bar.IdleText := 'idle';
  var Panel := Bar.Panels.Add('message');
  Panel.Kind := spkMessage;
  var Edit := TEdit.Create(Form);
  Place(Edit, 0);
  Form.Show;
  Edit.SetFocus;
  Chk.AreEqual('idle', TPanelAccess(Panel).DisplayText);
end;

{ ---- the letters after & ---- }

function TKeyHintTests.Codes(const ABody: string): string;
begin
  Result := '';
  for var Diagnostic in CheckFormLetters(TLetterForm, 'format 1 form LetterForm: TLetterForm {'#10 + ABody + #10'}',
    'Letter.form') do
    Result := Result + Diagnostic.Code + (if Diagnostic.Warning then 'w' else 'e') + IntToStr(Diagnostic.Line) + ';';
end;

procedure TKeyHintTests.Letters_Twice;
begin
  Chk.AreEqual('LUMI1023w3;', Codes('A: TButton { Caption = "&Save" }'#10'B: TButton { Caption = "&send" }'));
  Chk.AreEqual('', Codes('A: TButton { Caption = "&Save" }'#10'B: TButton { Caption = "S&end" }'));
  Chk.AreEqual('', Codes('A: TButton { Caption = "&Save" }'#10'B: TButton { Caption = "&Send" Visible = False }'));
end;

procedure TKeyHintTests.Letters_OnTwoPages;
begin
  Chk.AreEqual('', Codes('P: TPageControl {'#10'S1: TPageTabSheet { A: TButton { Caption = "&Save" } }'#10 +
    'S2: TPageTabSheet { B: TButton { Caption = "&Send" } }'#10'}'));
  Chk.AreEqual('LUMI1023w5;', Codes('P: TPageControl {'#10'S1: TPageTabSheet { A: TButton { Caption = "&Save" } }'#10'}'#10 +
    'B: TButton { Caption = "&Send" }'), 'the button is seen with every page');
end;

procedure TKeyHintTests.Letters_LabelLeadsNowhere;
begin
  Chk.AreEqual('LUMI1024w2;', Codes('L: TLabel { Caption = "&Name" }'));
  Chk.AreEqual('', Codes('L: TLabel { Caption = "&Name" FocusControl = E }'#10'E: TEdit { }'));
end;

procedure TKeyHintTests.Letters_AnAmpersandIsNoLetter;
begin
  Chk.AreEqual('', Codes('L: TLabel { Caption = "R&&D" }'#10'M: TLabel { Caption = "R&D" ShowAccelChar = False }'));
end;

procedure TKeyHintTests.Letters_OfTheBaseForm;
begin
  RegisterFormText(TLetterForm, 'format 1 form LetterForm: TLetterForm {'#10'A: TButton { Caption = "&Save" }'#10'}',
    'Letter.form');
  var Found := CheckFormLetters(TLaterForm, 'format 1 form LaterForm: TLaterForm extends TLetterForm {'#10 +
    'B: TButton { Caption = "&Send" }'#10'}', 'Later.form');
  Chk.AreEqual(1, Length(Found));
  Chk.AreEqual('Alt+S belongs to both A and B', Found[0].Message);
  Found := CheckFormLetters(TLaterForm, 'format 1 form LaterForm: TLaterForm extends TLetterForm {'#10 +
    'inherited A { Caption = "S&ave" }'#10'B: TButton { Caption = "&Send" }'#10'}', 'Later.form');
  Chk.AreEqual(0, Length(Found), 'changed here');
end;

procedure TKeyHintTests.Letters_OfTheMenuBar;
begin
  Chk.AreEqual('LUMI1023w4;', Codes('M: TMenuBar { Items = ['#10'{ Caption = "&File" Items = [ { Caption = "&Open" } ] } ] }'#10 +
    'B: TButton { Caption = "&Find" }'#10'C: TButton { Caption = "&Open" }'), 'only what is along the bar');
end;

initialization
  RegisterClasses([TLabel, TButton, TEdit, TPageControl, TPageTabSheet]);
  RegisterTest(TKeyHintTests);

end.
