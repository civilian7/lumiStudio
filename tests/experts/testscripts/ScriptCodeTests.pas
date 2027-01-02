unit ScriptCodeTests;

{ IdeScriptCode: tests, form and names read from a script's text. }

interface

uses
  LumiTests, IdeScriptCode;

type
  [Tests]
  TScriptCodeTests = class
  strict private
    FWords: TScriptWords;
    { the names at the end of ABefore, joined; '+' at the end: other words may go with them }
    function NamesAt(const ABefore: string; const AAfter: string = ''): string;
  public
    [Setup]
    procedure MakeWords;
    [TearDown]
    procedure FreeWords;
    [Test]
    procedure TestsAreFoundWithTheirLines;
    [Test]
    procedure CommentedTestsAreNotThere;
    [Test]
    procedure ACommentMarkInATextIsText;
    [Test]
    procedure TheTestALineIsIn;
    [Test]
    procedure TheForm;
    [Test]
    procedure ComponentsStandBesideTheGlobals;
    [Test]
    procedure MembersAfterADot;
    [Test]
    procedure MembersOfAnObjectProperty;
    [Test]
    procedure TheWindowOfAnAnswer;
    [Test]
    procedure TextsHaveTheirOwnNames;
    [Test]
    procedure NothingInATextOrAComment;
  end;

implementation

uses
  System.SysUtils, System.Classes, Vcl.Forms, Vcl.Edit, Vcl.Buttons;

const
  Head = 'useForm(''TOrderForm'');'#10;

procedure TScriptCodeTests.MakeWords;
begin
  FWords := TScriptWords.Create;
  FWords.FormClasses := ['TOrderForm', 'TCustomerDialog'];
  FWords.PartsOf := function(const AFormClass: string): TArray<TScriptNamed>
    begin
      Result := nil;
      var Names := if AFormClass = 'TOrderForm' then 'edtQty:TEdit,btnAdd:TButton' else if AFormClass = 'TCustomerDialog' then 'edtName:TEdit' else '';
      for var Each in Names.Split([',']) do
        if Each <> '' then
        begin
          var Part: TScriptNamed;
          Part.Name := Each.Split([':'])[0];
          Part.TypeName := Each.Split([':'])[1];
          Result := Result + [Part];
        end;
    end;
end;

procedure TScriptCodeTests.FreeWords;
begin
  FWords.Free;
end;

function TScriptCodeTests.NamesAt(const ABefore, AAfter: string): string;
begin
  var Words: TArray<TScriptWord>;
  var IsAll := FWords.At(ABefore + AAfter, ABefore, Words);
  Result := '';
  for var Each in Words do
    Result := Result + (if Result = '' then '' else ' ') + Each.Name;
  if not IsAll then
    Result := Result + '+';
end;

procedure TScriptCodeTests.TestsAreFoundWithTheirLines;
begin
  var Places := ScriptTestPlaces('useForm(''TA'');'#13#10#13#10'test(''one, two'', () => {'#13#10'});'#13#10'test ( "it\''s" );'#13#10'contest(''no'');'#13#10'a.test(''no'');');
  Check.Equal(2, Length(Places));
  Check.Equal('one, two', Places[0].Name);
  Check.Equal(3, Places[0].Line);
  Check.Equal('it''s', Places[1].Name);
  Check.Equal(5, Places[1].Line);
end;

procedure TScriptCodeTests.CommentedTestsAreNotThere;
begin
  var Places := ScriptTestPlaces('// test(''a'')'#10'/* test(''b'')'#10'test(''c'') */'#10'test(''d'')');
  Check.Equal(1, Length(Places));
  Check.Equal('d', Places[0].Name);
  Check.Equal(4, Places[0].Line);
end;

procedure TScriptCodeTests.ACommentMarkInATextIsText;
begin
  var Places := ScriptTestPlaces('test(''http://a'', () => {});'#10'test(''b /* c'');'#10'test(''d'');');
  Check.Equal(3, Length(Places));
  Check.Equal('http://a', Places[0].Name);
  Check.Equal('d', Places[2].Name);
end;

procedure TScriptCodeTests.TheTestALineIsIn;
begin
  var Text := Head + 'test(''a'', () => {'#10'  x();'#10'});'#10'test(''b'');';
  Check.Equal('', ScriptTestAt(Text, 1));
  Check.Equal('a', ScriptTestAt(Text, 2));
  Check.Equal('a', ScriptTestAt(Text, 4));
  Check.Equal('b', ScriptTestAt(Text, 5));
end;

procedure TScriptCodeTests.TheForm;
begin
  Check.Equal('TOrderForm', ScriptFormClass(Head));
  Check.Equal('', ScriptFormClass('// useForm(''TOrderForm'')'));
end;

procedure TScriptCodeTests.ComponentsStandBesideTheGlobals;
begin
  var Names := NamesAt(Head + 'test(''a'', () => {'#10'  ');
  Check.Contains('Check', Names);
  Check.Contains('edtQty btnAdd+', Names);
  { the form may stand below the cursor }
  Check.Contains('edtQty', NamesAt('', #10 + Head));
end;

procedure TScriptCodeTests.MembersAfterADot;
begin
  Check.Equal('Answer AnswerFile', NamesAt(Head + 'Modal.'));
  Check.Contains('Equal', NamesAt(Head + 'Check.Eq'));
  var Button := ' ' + NamesAt(Head + 'btnAdd.') + ' ';
  Check.Contains(' Caption ', Button);
  Check.Contains(' click ', Button);
  Check.Contains(' OnClick ', Button);
  Check.IsFalse(Button.Contains(' destroyComponents '));
  Check.Contains(' Text ', ' ' + NamesAt(Head + 'Check.Equal(''3'', edtQty.Te') + ' ');
  { not known: the text's words }
  Check.Equal('+', NamesAt(Head + 'other.'));
end;

procedure TScriptCodeTests.MembersOfAnObjectProperty;
begin
  Check.Contains('Size', NamesAt(Head + 'edtQty.Font.'));
  Check.Equal('+', NamesAt(Head + 'edtQty.Nothing.'));
end;

procedure TScriptCodeTests.TheWindowOfAnAnswer;
begin
  var Before := Head + 'Modal.Answer(''TCustomerDialog'', dialog => {'#10'  ';
  Check.IsTrue(NamesAt(Before + 'dialog.').StartsWith('edtName '));
  Check.Contains('Text', NamesAt(Before + 'dialog.edtName.'));
  Check.Contains('Caption', NamesAt(Before.Replace('dialog =>', '(dialog) =>') + 'dialog.'));
end;

procedure TScriptCodeTests.TextsHaveTheirOwnNames;
begin
  Check.Equal('TOrderForm TCustomerDialog', NamesAt('useForm('''));
  Check.Equal('TOrderForm TCustomerDialog', NamesAt(Head + 'Modal.Answer(''TCu'));
  Check.Contains('yes', NamesAt(Head + 'Modal.Answer(''Delete?'', '''));
end;

procedure TScriptCodeTests.NothingInATextOrAComment;
begin
  Check.Equal('', NamesAt(Head + 'Check.Equal(''edt'));
  Check.Equal('', NamesAt(Head + 'x(); // edtQty.'));
end;

initialization
  RegisterClasses([TForm, TEdit, TButton]);
  RegisterTests([TScriptCodeTests]);
end.
