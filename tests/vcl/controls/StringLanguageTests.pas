unit StringLanguageTests;

{ A multi-line string of a Pascal source holds another language: named by the comment before it, or known by the look
  of its first line. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.StrUtils,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Base.Controls,
  Vcl.Forms,
  Vcl.TextEditor.Types,
  Vcl.TextEditor.KeyCommands,
  Vcl.TextEditor.Utils,
  Vcl.TextEditor.CodeEditor;
{$ENDREGION}

type
  TStringLanguageTests = class(TTestCase)
  private
    FForm: TForm;
    FEditor: TCodeEditor;
    { what AWord on line ALine (from 1) is colored as }
    function ColoredAs(ALine: Integer; const AWord: string): string;
    function Look(const AOpening, AText: string): string;
    procedure Known(const ATag: string; const AFirstLines: TArray<string>);
    procedure Show(const ALines: TArray<string>);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Tag_NamesTheLanguage;
    procedure Sql_KnownByItsFirstWord;
    procedure Sql_TwoWayParameters;
    procedure Sentences_AreNotSql;
    procedure Languages_KnownByTheirLook;
    procedure OtherTexts_StayPlain;
    procedure Comments_AreSkipped;
    procedure Text_TurnsItOff;
    procedure OtherLanguages;
    procedure EndsAtTheClosingQuotes;
    procedure QuotesInsideDoNotEndIt;
    procedure FiveQuotes;
    procedure Edits_AreFollowed;
    procedure Names_AreNotTheProgram_s;
    procedure CommentToggle_IsPascals;
    procedure InsertedLines_EndAsTheDocument_s;
  end;

implementation

{ the definitions of this checkout }
function Definitions: string;
begin
  var Folder := ExtractFileDir(ParamStr(0));
  repeat
    Result := Folder + '\source\vcl\TextEditor\Highlighters';
    if DirectoryExists(Result) then
      Exit;
    var Above := ExtractFileDir(Folder);
    if Above = Folder then
      raise Exception.Create('no definitions above ' + ParamStr(0));
    Folder := Above;
  until False;
end;

procedure TStringLanguageTests.SetUp;
begin
  HighlighterDir := Definitions;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 640, 480);
  FEditor := TCodeEditor.Create(FForm);
  FEditor.Parent := FForm;
  FEditor.Align := alClient;
  FEditor.SetLanguage('Object Pascal');
  FForm.HandleNeeded;
  FEditor.HandleNeeded;
end;

procedure TStringLanguageTests.TearDown;
begin
  FForm.Free;
  HighlighterDir := '';
end;

procedure TStringLanguageTests.Show(const ALines: TArray<string>);
begin
  FEditor.Text := string.Join(sLineBreak, ALines);
end;

function TStringLanguageTests.ColoredAs(ALine: Integer; const AWord: string): string;
begin
  var Position: TTextEditorTextPosition;
  Position.Line := ALine - 1;
  Position.Char := Pos(AWord, FEditor.Lines[ALine - 1]);
  if Position.Char = 0 then
    Exit('no ' + AWord);
  { the token at the word: the attribute of a run of one type is that of its first token }
  if ALine = 1 then
    FEditor.Highlighter.ResetRange
  else
    FEditor.Highlighter.SetRange(FEditor.Lines.Ranges[ALine - 2]);
  FEditor.Highlighter.SetLine(FEditor.Lines[ALine - 1]);
  Result := 'none';
  while not FEditor.Highlighter.EndOfLine and (FEditor.Highlighter.TokenPosition < Position.Char) do
  begin
    Result := FEditor.Highlighter.TokenAttribute.Element;
    FEditor.Highlighter.Next;
  end;
end;

procedure TStringLanguageTests.Tag_NamesTheLanguage;
begin
  Show(['begin', '  S := {sql} ''''''', '    CREATE TABLE goods (name VARCHAR(20))', '    '''''';', '  if A then Exit;', 'end;']);
  Chk.AreEqual('ReservedWord', ColoredAs(3, 'CREATE'));
  Chk.AreEqual('ReservedWord', ColoredAs(3, 'TABLE'));
  Chk.AreEqual('String', ColoredAs(4, ''''''''));
  Chk.AreEqual('ReservedWord', ColoredAs(5, 'then'));
  Show(['S := { SQL }''''''', '  DROP TABLE goods', '  '''''';']);
  Chk.AreEqual('ReservedWord', ColoredAs(2, 'DROP'));
end;

procedure TStringLanguageTests.Sql_KnownByItsFirstWord;
begin
  for var First in ['SELECT *', 'select *', 'INSERT INTO goods', 'UPDATE goods', 'delete from goods', 'WITH a AS'] do
  begin
    Show(['S := ''''''', '', '    ' + First, '    FROM goods WHERE name = ''x''', '    '''''';']);
    Chk.AreEqual('ReservedWord', ColoredAs(3, First.Split([' '])[0]), First);
    Chk.AreEqual('ReservedWord', ColoredAs(4, 'WHERE'), First);
    Chk.AreEqual('String', ColoredAs(4, 'x'), First);
    Chk.AreEqual('Editor', ColoredAs(4, 'goods'), First);
  end;
end;

procedure TStringLanguageTests.Sql_TwoWayParameters;
begin
  Show(['S := ''''''', '  SELECT * FROM goods WHERE 1 = 1', '  /*%if city != null */', '  AND city = /* city:String */''Seoul''',
    '  /*%end*/', '  ORDER BY /*$ column */name', '  /* note */ UNION SELECT /* count */10', '  '''''';']);
  Chk.AreEqual('Directive', ColoredAs(3, '%if'));
  Chk.AreEqual('Directive', ColoredAs(4, 'city:'));
  Chk.AreEqual('String', ColoredAs(4, 'Seoul'));
  Chk.AreEqual('Directive', ColoredAs(5, '%end'));
  Chk.AreEqual('Directive', ColoredAs(6, 'column'));
  Chk.AreEqual('Editor', ColoredAs(6, 'name'));
  { an ordinary comment stays one }
  Chk.AreEqual('Comment', ColoredAs(7, 'note'));
  Chk.AreEqual('ReservedWord', ColoredAs(7, 'SELECT'));
  Chk.AreEqual('Directive', ColoredAs(7, 'count'));
end;

procedure TStringLanguageTests.Sentences_AreNotSql;
begin
  for var First in ['Update the list, then select a row', 'With regards', 'Selected rows', 'insert a coin', 'a SELECT is here'] do
  begin
    Show(['S := ''''''', '    ' + First, '    select from where', '    '''''';', 'if A then']);
    Chk.AreEqual('String', ColoredAs(2, First.Split([' '])[0]), First);
    Chk.AreEqual('String', ColoredAs(3, 'where'), First);
    Chk.AreEqual('ReservedWord', ColoredAs(5, 'then'), First);
  end;
end;

{ the kinds of the tokens of AText as the text of a string opened by AOpening }
function TStringLanguageTests.Look(const AOpening, AText: string): string;
begin
  Show(['S := ' + AOpening, '    ' + AText, '    '''''';']);
  Result := '';
  var Last := '';
  FEditor.Highlighter.SetRange(FEditor.Lines.Ranges[0]);
  FEditor.Highlighter.SetLine(FEditor.Lines[1]);
  while not FEditor.Highlighter.EndOfLine do
  begin
    var Element := FEditor.Highlighter.TokenAttribute.Element;
    if Element <> Last then
      Result := Result + IfThen(Result <> '', ' ') + Element;
    Last := Element;
    FEditor.Highlighter.Next;
  end;
end;

procedure TStringLanguageTests.Known(const ATag: string; const AFirstLines: TArray<string>);
begin
  for var First in AFirstLines do
  begin
    var Expected := Look('{' + ATag + '} ''''''', First);
    Chk.AreEqual(Expected, Look('''''''', First), First);
    Chk.IsTrue(Expected <> 'String', ATag + ': ' + First);
  end;
end;

procedure TStringLanguageTests.Languages_KnownByTheirLook;
begin
  { as the comment that names it colors it }
  Known('sql', ['CREATE TABLE a (', 'create or replace view v as', 'CREATE UNIQUE INDEX i ON a (b)', 'ALTER TABLE a',
    'drop index i', 'MERGE INTO a', 'TRUNCATE TABLE a']);
  Known('json', ['{', '{}', '{"a": 1}', '{ "a": [', '[', '[1, 2]', '[{"a": 1}]', '["a"]', '[true]']);
  Known('html', ['<!DOCTYPE html>', '<div class="a">', '<p>One', '<br/>', '<TABLE>']);
  Known('xml', ['<?xml version="1.0"?>', '<Order id="1">', '<goods>', '<name>a</name>', '<empty />']);
  Known('js', ['(function (g) {', '(function(){', 'function f(a, b) {', 'const a = 1;', 'let {a} = b;', '(a, b) => a + b',
    'import a from "b";', 'class A extends B {', 'document.title = 1;', '"use strict";']);
  Known('css', ['body{font-family:"a";margin:0}', ':root{--a:1px}', '.card, .box {', '.card,', '#top {', '@media print {',
    'Button {', 'Edit:hover { color: red }', 'table td {', '* {']);
end;

procedure TStringLanguageTests.OtherTexts_StayPlain;
begin
  for var First in [
    'Hello {name}, welcome', 'Total {count:N0}', '{name} is here', '{0} of {1}', '[Section]', '[1] a note',
    '<name> is required', 'a < b', 'Create a table of goods', 'create a new order', 'drop the file',
    'Merge the lists', 'CREATED TABLE', 'function Foo(A: Integer): string;', 'function Foo: string;',
    'procedure Foo;', 'var A: Integer;', 'var X := 1;', 'type', 'unit A;', 'begin', 'import the file',
    'let us go', 'class is a word', 'format 1', 'object Form1: TForm', 'query {', 'server {',
    '...more', '.NET supports {0}', '# Title', '* item', 'name,', 'a@b.com',
    'Button', '<none>, or a name'] do
    Chk.AreEqual('String', Look('''''''', First), First);
  { the first line with text decides }
  Chk.AreEqual('String', Look('''''''', 'words' + sLineBreak + '    {"a": 1}'));
end;

procedure TStringLanguageTests.Comments_AreSkipped;
begin
  for var Sample in [['/* goods */', 'SELECT 1', 'SELECT', 'ReservedWord'], ['-- goods', 'CREATE TABLE a (', 'TABLE', 'ReservedWord'],
    ['/* bg */', '.card { color: red }', 'color', ''], ['// a', 'const a = "b";', 'const', 'ReservedWord'],
    ['<!-- a -->', '<div class="b">', 'class', ''], ['/* a */', 'words only', 'only', 'String'], ['-- a', 'words', 'words', 'String']] do
  begin
    Show(['S := ''''''', '', '    ' + Sample[0], '', '    ' + Sample[1], '    '''''';', 'if A then']);
    Chk.AreEqual('Comment', ColoredAs(3, Copy(Sample[0], 1, 2)), Sample[0]);
    var Got := ColoredAs(5, Sample[2]);
    if Sample[3] <> '' then
      Chk.AreEqual(Sample[3], Got, Sample[1])
    else
      Chk.IsTrue((Got <> 'String') and (Got <> 'Editor') and (Got <> 'none'), Sample[1] + ': ' + Got);
    Chk.AreEqual('String', ColoredAs(6, ''''''''), Sample[1]);
    Chk.AreEqual('ReservedWord', ColoredAs(7, 'then'), Sample[1]);
  end;
  { over several lines, and with the statement after it }
  Show(['S := ''''''', '  /* goods', '     SELECT of the day */', '  SELECT 1', '  '''''';', 'if A then']);
  Chk.AreEqual('Comment', ColoredAs(3, 'SELECT'));
  Chk.AreEqual('ReservedWord', ColoredAs(4, 'SELECT'));
  Chk.AreEqual('ReservedWord', ColoredAs(6, 'then'));
  Show(['S := ''''''', '  /* goods */ SELECT 1', '  FROM a', '  '''''';']);
  Chk.AreEqual('Comment', ColoredAs(2, 'goods'));
  Chk.AreEqual('ReservedWord', ColoredAs(2, 'SELECT'));
  Chk.AreEqual('ReservedWord', ColoredAs(3, 'FROM'));
  { left open, it ends with the string }
  Show(['S := ''''''', '  /* open', '  SELECT 1', '  '''''';', 'if A then']);
  Chk.AreEqual('Comment', ColoredAs(3, 'SELECT'));
  Chk.AreEqual('String', ColoredAs(4, ''''''''));
  Chk.AreEqual('ReservedWord', ColoredAs(5, 'then'));
end;

procedure TStringLanguageTests.Text_TurnsItOff;
begin
  Show(['S := {text} ''''''', '    SELECT the color', '    '''''';']);
  Chk.AreEqual('String', ColoredAs(2, 'SELECT'));
  { another comment names nothing }
  Show(['S := {the goods} ''''''', '    SELECT 1', '    '''''';']);
  Chk.AreEqual('ReservedWord', ColoredAs(2, 'SELECT'));
end;

procedure TStringLanguageTests.OtherLanguages;
begin
  for var Sample in [['json', '{ "a": true }', 'true'], ['xml', '<!-- a -->', 'a '],
    ['html', '<b class="x">y</b>', 'class'], ['css', '/* note */', 'note'], ['js', 'function f() { return 1 }', 'return']] do
  begin
    Show(['S := {' + Sample[0] + '} ''''''', '    ' + Sample[1], '    '''''';', 'if A then']);
    var Got := ColoredAs(2, Sample[2]);
    Chk.IsTrue((Got <> 'String') and (Got <> 'Editor') and (Got <> 'none'), Sample[0] + ': ' + Got);
    Chk.AreEqual('String', ColoredAs(3, ''''''''), Sample[0]);
    Chk.AreEqual('ReservedWord', ColoredAs(4, 'then'), Sample[0]);
  end;
end;

procedure TStringLanguageTests.EndsAtTheClosingQuotes;
begin
  { a comment or a quote the SQL leaves open does not take the program with it }
  for var Open in ['/* open', 'WHERE a = ''open', '"open', '-- it''''s'] do
  begin
    Show(['S := ''''''', '  SELECT 1', '  ' + Open, '  '''''';', 'if A then']);
    Chk.AreEqual('String', ColoredAs(4, ''''''''), Open);
    Chk.AreEqual('ReservedWord', ColoredAs(5, 'then'), Open);
  end;
end;

procedure TStringLanguageTests.QuotesInsideDoNotEndIt;
begin
  Show(['S := ''''''', '  SELECT '''''' a'' FROM goods', '  WHERE 1 = 1', '  '''''';', 'if A then']);
  Chk.AreEqual('ReservedWord', ColoredAs(3, 'WHERE'));
  Chk.AreEqual('ReservedWord', ColoredAs(5, 'then'));
end;

procedure TStringLanguageTests.FiveQuotes;
begin
  Show(['S := ''''''''''', '  SELECT 1', '  '''''' FROM', '  '''''''''';', 'if A then']);
  Chk.AreEqual('ReservedWord', ColoredAs(2, 'SELECT'));
  Chk.AreEqual('ReservedWord', ColoredAs(5, 'then'));
end;

procedure TStringLanguageTests.Edits_AreFollowed;
begin
  Show(['S := ''''''', '  SELECT 1', '  FROM goods', '  '''''';', 'if A then']);
  Chk.AreEqual('ReservedWord', ColoredAs(3, 'FROM'));
  FEditor.Lines[1] := '  words';
  FEditor.RescanHighlighterRanges;
  Chk.AreEqual('String', ColoredAs(3, 'FROM'));
  FEditor.Lines[0] := 'S := {sql} ''''''';
  FEditor.RescanHighlighterRanges;
  Chk.AreEqual('ReservedWord', ColoredAs(3, 'FROM'));
  Chk.AreEqual('ReservedWord', ColoredAs(5, 'then'));
end;

procedure TStringLanguageTests.Names_AreNotTheProgram_s;
begin
  Show(['S := ''''''', '  SELECT goods', '  '''''';', 'goods := 1;']);
  FEditor.Highlighter.SetRange(FEditor.Lines.Ranges[0]);
  FEditor.Highlighter.SetLine(FEditor.Lines[1]);
  while not FEditor.Highlighter.EndOfLine do
  begin
    Chk.IsTrue(FEditor.Highlighter.TokenType = ttString, IntToStr(FEditor.Highlighter.TokenPosition));
    FEditor.Highlighter.Next;
  end;
end;

{ the -- of a string's SQL was one of Pascal's comment marks: // became -- instead of going }
procedure TStringLanguageTests.CommentToggle_IsPascals;
begin
  Show(['unit A;', 'S := ''''''', '  SELECT 1 -- one', '  '''''';', 'end.']);
  for var Expected in ['//unit A;', 'unit A;'] do
  begin
    FEditor.TextPosition := GetPosition(1, 0);
    FEditor.ExecuteCommand(TKeyCommands.LineComment, #0, nil);
    Chk.AreEqual(Expected, FEditor.Lines[0]);
  end;
end;

procedure TStringLanguageTests.InsertedLines_EndAsTheDocument_s;
begin
  FEditor.Text := 'one'#10'two'#10'three';
  FEditor.TextBetween[GetPosition(1, 1), GetPosition(4, 1)] := 'a'#13#10'b'#13#10'c';
  Chk.AreEqual('one'#10'a'#10'b'#10'c'#10'three', FEditor.Text, 'into LF');
  FEditor.DoUndo;
  Chk.AreEqual('one'#10'two'#10'three', FEditor.Text, 'and back');
  FEditor.Text := 'one'#13#10'two'#13#10'three';
  FEditor.TextBetween[GetPosition(1, 1), GetPosition(4, 1)] := 'a'#10'b';
  Chk.AreEqual('one'#13#10'a'#13#10'b'#13#10'three', FEditor.Text, 'into CRLF');
end;

initialization
  RegisterTest(TStringLanguageTests);

end.
