unit IdeRefactor;

{ the refactorings (Delphi's Refactor menu): rename, declare, extract method / constant / resource string / interface / superclass, introduce and inline variables, change parameters, move, pull up and push down, safe delete, clean uses, complete case, remove with, their preview - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.TextEditor.CodeEditor,
  Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe,
  IdeTypes;
{$ENDREGION}

type
  TIdeRefactor = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    procedure CleanUsesCommand;
    { Delphi's Complete Case: the case statement at the caret over an enumerated value gets a branch for each value
      it does not have yet (before its else, or its end) }
    function CompleteCase(AEditor: TCodeEditor): Boolean;
    { Delphi's Remove With: the "with X do" at the caret goes, X. written before each of its type's members in the
      statement it covered (a class or record of this unit or the project; one subject) }
    function RemoveWith(AEditor: TCodeEditor): Boolean;
    procedure FindUnitCommand;
    { Delphi's Rename (Shift+Ctrl+E): the places of the name at APosition across the project's units - a
      global one (type, routine, variable, constant) wherever it is not a member; a member of a class in the
      class, in TClass.Name, after a chain that is the class or a descendant, bare in their methods.
      AOldName the name; AFormHandler: a method some form names as an event handler }
    function RenameSpots(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; out AOldName: string;
      out AFormHandler: Boolean): TArray<TRenameSpot>;
    { the same for what a unit or a type declares only: nothing when the name is a routine's own }
    function DeclaredSpots(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; out AOldName: string;
      out AFormHandler: Boolean): TArray<TRenameSpot>;
    { the classes that declare the method AMethod at one of ASpots }
    function DeclaringClasses(const ASpots: TArray<TRenameSpot>; const AMethod: string): TArray<string>;
    { the project's form files, open in a designer or not, that name AMethod as an event handler and whose class has it
      from one of AClasses }
    function HandlerForms(const AClasses: TArray<string>; const AMethod: string): TArray<string>;
    { what the project's forms have to follow when AOldName, declared at one of ASpots, is renamed: a class the forms are
      of, extend or hold (a frame), or a form class's component }
    function FormRename(const ASpots: TArray<TRenameSpot>; const AOldName, ANewName: string): TFormRename;
    { the parameters in the first routine heading among ASpots, on one line without its comments }
    function HeadingParams(const ASpots: TArray<TRenameSpot>): string;
    { the places of the parameter or local at APosition (a parameter's in both headings of its routine too) }
    function LocalSpots(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; out AOldName: string): TArray<TRenameSpot>;
    { ANewName where the local at APosition holds: '' when free, else what has it }
    function LocalConflict(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; const ANewName: string): string;
    { what ANewName already is where the name at APosition would take it ('' free): a member of its class, an ancestor
      or a descendant, a name of the units it is in, a local or a member that would hide it at one of ASpots }
    function RenameConflict(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; const ASpots: TArray<TRenameSpot>;
      const AOldName, ANewName: string): string;
    procedure RenameCommand;
    { Delphi's Declare Variable (Shift+Ctrl+V), in the dialect's way: "Name := ..." on the caret's line becomes
      an inline "var Name := ..." (its type inferred); otherwise "var Name: AType;" above the line. True when done }
    function DeclareVariable(AEditor: TCodeEditor; const AName, AType: string): Boolean;
    { Delphi's Declare Field (Shift+Ctrl+D): "Name: AType;" in the private part of the class whose method the
      caret is in (a private part made when there is none). True when done }
    function DeclareField(AEditor: TCodeEditor; const AName, AType: string): Boolean;
    { Delphi's Extract Method: the selected lines into a new routine above the one they are in (a method of
      its class, declared in its private part), called where they were; the routine's parameters and locals
      they use become parameters (var when they are assigned). One undo step }
    function ExtractMethod(AEditor: TCodeEditor; const AName: string): Boolean;
    procedure ExtractMethodCommand;
    function ExtractResourceString(AEditor: TCodeEditor; const AName: string;
      const ASection: string = 'resourcestring'): Boolean;
    { Delphi's Extract Constant: the selection (one line) or the string literal at the caret, as a constant in the
      implementation's const section }
    procedure ExtractConstantCommand;
    { Delphi's Encapsulate Field: the field at the caret (FName: T) gets a property Name: T read FName write FName
      in its class's public section (made at the class's end when it has none) }
    function EncapsulateField(AEditor: TCodeEditor): Boolean;
    { Delphi's Rename Unit: AUnitFile (and its .form) renamed on disk, its unit line, and the name in every
      project file's uses clauses and Name. qualifiers; an open page follows it. The new file, '' when not done }
    function RenameUnit(const AUnitFile, ANewName: string): string;
    { Delphi's Convert to Format: the selected concatenation ('a' + X + 'b') as Format('a%sb', [X]) }
    function ConvertToFormat(AEditor: TCodeEditor): Boolean;
    { Delphi's Const Parameters: the routine at the caret, its declaration and body header both, gets const on its
      value parameters of a managed type (string, Variant, a dynamic array, an interface I...) }
    function ConstParameters(AEditor: TCodeEditor): Boolean;
    procedure ExtractResourceStringCommand;
    { Introduce Variable: the selected expression into "var Name := ..." on the line above, the name in its place }
    function IntroduceVariable(AEditor: TCodeEditor; const AName: string): Boolean;
    { Inline Variable: a variable set once ("var X := ..."): its uses take the expression (in brackets when an
      operator is beside them), its line goes }
    function InlineVariable(AEditor: TCodeEditor): Boolean;
    { Safe Delete: the routine at the caret, its declaration and its body, when nothing else in the project
      uses it (else the uses are told, nothing goes) }
    function SafeDelete(AEditor: TCodeEditor): Boolean;
    { Introduce Field: the selected expression set into a new private field of the method's class on the line
      above ("FName := ..."), the field in its place; its type from the expression }
    function IntroduceField(AEditor: TCodeEditor; const AName: string): Boolean;
    { Extract Interface: the class's public methods into IName (a GUID of its own) above it; the class implements it }
    function ExtractInterface(AEditor: TCodeEditor; const AName: string): Boolean;
    { Pull Members Up / Push Members Down: the method at the caret (its declaration line) into the ancestor (the one
      subclass) in this unit, the same visibility; its body's heading named for that class }
    function MoveMember(AEditor: TCodeEditor; AUp: Boolean): Boolean;
    { Extract Superclass: a new class between the class and its ancestor; the class's public methods (not the
      overrides) go up into it }
    function ExtractSuperclass(AEditor: TCodeEditor; const AName: string): Boolean;
    { Change Parameters: the routine at the caret gets ANewParams ("A: Integer; B: string = ''"; empty: none) in
      its declaration and body; each call's arguments follow the parameters by name, a new one takes its default.
      The changes of every file are shown before one is written; not done (and told) for an overloaded one }
    function ChangeParams(AEditor: TCodeEditor; const ANewParams: string): Boolean;
    procedure ChangeParamsCommand;
    { Move: the global routine at the caret into ATargetFile (declared in its interface, its body before the
      unit's end); this unit uses the target when it still calls it; other units that call it are told }
    function MoveRoutine(AEditor: TCodeEditor; const ATargetFile: string): Boolean;
    procedure MoveRoutineCommand;
    procedure DeclareCommand(AField: Boolean);
    { Sync Edit turned on or off in AEditor (APascal: names the same in any case); False: nothing there to edit }
    function SyncEdit(AEditor: TCodeEditor; APascal: Boolean): Boolean;
    { Delphi's refactoring preview: the changed lines shown, OK keeps the change, Cancel takes it back }
    function ConfirmRefactoring(AEditor: TCodeEditor; const ABefore: string): Boolean;
    { what a refactoring's command needs at the caret (a selection, a string, a class, a routine's name): False when it
      is not there, and why is told }
    function CanStart(const AId, ATitle: string): Boolean;
    { a refactoring that did nothing says so, when it has not told why itself }
    procedure Settle(ADone: Boolean; const AId: string);
    { a name asked for: False (and told) when it cannot be one }
    function GoodName(const AName: string): Boolean;
  public
    { a preview through the open API: only the editor's text is changed (the API puts it back), no other file }
    EditorOnly: Boolean;
  private
    FTitle: string;
    FTold: Boolean;
    procedure Tell(const AText: string);
    function DoIntroduceField(AEditor: TCodeEditor; const AName: string): Boolean;
    function DoExtractSuperclass(AEditor: TCodeEditor; const AName: string): Boolean;
    function MoveMemberAt(AEditor: TCodeEditor; AUp, AChecked: Boolean): Boolean;
    { the changes of some files shown, False: Cancel }
    function ConfirmFiles(AEditor: TCodeEditor; const AFiles, ATexts: TArray<string>): Boolean;
  end;


{ Delphi's name for a string's resource: Str and the text's words (StrText when it has none in A..Z) }
function ResourceNameOf(const ALiteral: string): string;
{ declarations at the end of the implementation's ASection (resourcestring, const) when it has one before ALimit
  (a line, from 0), else in a new one after the implementation's uses clause; False: no implementation before it }
function AddImplementationDeclarations(var ALines: TArray<string>; const ASection: string;
  const ADeclarations: TArray<string>; ALimit: Integer): Boolean;
{ resourcestring declarations where Project > Languages finds them: in the unit's interface (another unit cannot name
  an implementation's). A file with no interface (a program) has them as AddImplementationDeclarations puts them }
function AddResourceStrings(var ALines: TArray<string>; const ADeclarations: TArray<string>; ALimit: Integer): Boolean;
{ a form file's class ('' without one) }
function FormClassInText(const AText: string): string;
{ AText, ARename's unit, declares AName as what ARename is of }
function DeclaresRenamed(const ARename: TFormRename; const AText, AName: string): Boolean;
{ a form file's text with ARename followed in it }
function RenamedInForm(const ARename: TFormRename; const AText: string): string;
{ a form file's text with the event handler AOld named ANew }
function HandlerRenamedInForm(const AText, AOld, ANew: string): string;

implementation

{$REGION 'uses'}
uses
  System.Math, System.UITypes, System.RegularExpressions, Vcl.ListBox, Vcl.Edit, Vcl.Labels, Insight.Lexer, Insight.Scopes, Insight.Outline, Insight.Interfaces, System.Lang,
  Vcl.InputDialog, Vcl.Base.Dialogs, IdeCodeInsight, IdeShell, IdeStrings, IdeMenus;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeRefactorShell = class helper for TIdeRefactor
    function Shell: TIdeShell; inline;
  end;

function TIdeRefactorShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

{ "Name = AMethod" on a line of a form file }
function HandlerPattern(const AMethod: string): string;
begin
  Result := '(?im)^([ \t]*[\w.]+[ \t]*=[ \t]*)' + TRegEx.Escape(AMethod) + '(?=[ \t]*\r?$)';
end;

function FormClassInText(const AText: string): string;
begin
  var Heading := TRegEx.Match(AText, '(?im)^[ \t]*form[ \t]+\w+[ \t]*:[ \t]*(\w+)');
  Result := if Heading.Success then Heading.Groups[1].Value else '';
end;

function DeclaresRenamed(const ARename: TFormRename; const AText, AName: string): Boolean;
begin
  var Name := TRegEx.Escape(AName);
  Result := TRegEx.IsMatch(AText, if ARename.Kind = frClass then '(?i)\b' + Name + '[ \t]*=[ \t]*class\b' else
    '(?im)^[ \t]*(?:\w+[ \t]*,[ \t]*)*' + Name + '[ \t]*[,:]');
end;

function RenamedInForm(const ARename: TFormRename; const AText: string): string;
begin
  if ARename.Kind = frNothing then
    Exit(AText);
  var Name := TRegEx.Escape(ARename.OldName);
  if ARename.Kind = frClass then
  begin
    { form Form1: TOld extends TOld, Frame1: TOld }
    Result := TRegEx.Replace(AText, '(?im)^([ \t]*(?:form[ \t]+)?\w+[ \t]*:[ \t]*)' + Name + '\b', '$1' + ARename.NewName);
    Exit(TRegEx.Replace(Result, '(?im)^([ \t]*form[ \t]+\w+[ \t]*:[ \t]*\w+[ \t]+extends[ \t]+)' + Name + '\b', '$1' + ARename.NewName));
  end;
  { a component: its own block and what refers to it, where the names are its class's - not in a frame that has one of
    that name too }
  var Lines := AText.Split([#10]);
  var Owners: TArray<string> := [];
  for var Index := 0 to High(Lines) do
  begin
    var Trimmed := Trim(Lines[Index]);
    if Trimmed.StartsWith('}') and (Length(Owners) > 0) then
      SetLength(Owners, Length(Owners) - 1);
    if (Length(Owners) > 0) and IsListed(Owners[High(Owners)], ARename.Classes) then
    begin
      Lines[Index] := TRegEx.Replace(Lines[Index], '(?i)^([ \t]*)' + Name + '(?=[ \t]*:)', '$1' + ARename.NewName);
      Lines[Index] := TRegEx.Replace(Lines[Index], '(?i)^([ \t]*[\w.]+[ \t]*=[ \t]*)' + Name + '(?=[ \t]*\r?$)', '$1' + ARename.NewName);
    end;
    if not Trimmed.EndsWith('{') then
      Continue;
    var Owner := if Length(Owners) > 0 then Owners[High(Owners)] else '';
    var Block := TRegEx.Match(Trimmed, '(?i)^(form[ \t]+)?\w+[ \t]*:[ \t]*(\w+)');
    if Block.Success and ((Length(Owners) = 0) or IsListed(Block.Groups[2].Value, ARename.FormClasses)) then
      Owner := Block.Groups[2].Value;
    Owners := Owners + [Owner];
  end;
  Result := string.Join(#10, Lines);
end;

function HandlerRenamedInForm(const AText, AOld, ANew: string): string;
begin
  Result := TRegEx.Replace(AText, HandlerPattern(AOld), '$1' + ANew);
end;

{ the token of the bracket that closes the one at AOpen, -1 }
function ClosingBracket(const ATokens: TArray<TToken>; AOpen: Integer): Integer;
begin
  var Depth := 0;
  for var Index := AOpen to High(ATokens) do
    if ATokens[Index].IsWord('(') or ATokens[Index].IsWord('[') then
      Inc(Depth)
    else if ATokens[Index].IsWord(')') or ATokens[Index].IsWord(']') then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(Index);
    end;
  Result := -1;
end;

{ the name at token AIndex is a routine heading's: after procedure, function ... and the names of its class }
function IsHeadingName(const ATokens: TArray<TToken>; AIndex: Integer): Boolean;
begin
  var At := AIndex - 1;
  while (At > 1) and ATokens[At].IsWord('.') do
  begin
    Dec(At);
    { TList<T>.Add }
    if ATokens[At].IsWord('>') then
    begin
      var Depth := 0;
      repeat
        if ATokens[At].IsWord('>') then
          Inc(Depth)
        else if ATokens[At].IsWord('<') then
          Dec(Depth);
        Dec(At);
      until (At <= 0) or (Depth = 0);
    end;
    Dec(At);
  end;
  Result := (At >= 0) and (ATokens[At].IsWord('procedure') or ATokens[At].IsWord('function') or ATokens[At].IsWord('constructor') or
    ATokens[At].IsWord('destructor') or ATokens[At].IsWord('operator'));
end;

{ a line that is a comment - not a directive: an $IFDEF belongs to more than what is under it }
function IsCommentLine(const ALine: string): Boolean;
begin
  var Code := Trim(ALine);
  Result := Code.StartsWith('//') or (Code.StartsWith('{') and not Code.StartsWith('{$'));
end;

{ may a line go above ALine0 to take what is at AColumn: the line starts a statement of its own (not the one of a "then"
  or a "do", nor the rest of one from above), and the place is not reached under a condition or again and again }
function CanGoAbove(const ALines: TArray<string>; ALine0, AColumn: Integer): Boolean;
begin
  Result := False;
  var Tokens := Tokenize(string.Join(#10, ALines));
  { the line's first token }
  var First := 0;
  while (First < High(Tokens)) and (Tokens[First].Line < ALine0 + 1) do
    Inc(First);
  if (First = 0) or (Tokens[First].Line <> ALine0 + 1) or Tokens[First].IsWord('while') or Tokens[First].IsWord('until') then
    Exit;

  var Before := First - 1;
  while (Before > 0) and (Tokens[Before].Kind = tkDirective) do
    Dec(Before);
  var Starts := False;
  for var Word in [';', 'begin', 'try', 'repeat', 'except', 'finally', 'initialization', 'finalization'] do
    Starts := Starts or Tokens[Before].IsWord(Word);
  if not Starts then
    Exit;

  var IsDeclared := Tokens[First].IsWord('var') or Tokens[First].IsWord('const');
  var At := First;
  while (At < High(Tokens)) and (Tokens[At].Line = ALine0 + 1) and (Tokens[At].Column < AColumn) do
  begin
    for var Word in [';', 'then', 'else', 'do', 'of', 'begin', 'procedure', 'function'] do
      if Tokens[At].IsWord(Word) then
        Exit;
    { a case's label }
    if Tokens[At].IsWord(':') and not IsDeclared then
      Exit;
    Inc(At);
  end;
  Result := True;
end;

constructor TIdeRefactor.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

procedure TIdeRefactor.Tell(const AText: string);
begin
  FTold := True;
  Shell.Log(AText);
end;

procedure TIdeRefactor.Settle(ADone: Boolean; const AId: string);
begin
  if not ADone and not FTold then
    Tell(SRes(@SRefactorNotHere, [FTitle]));
end;

function TIdeRefactor.GoodName(const AName: string): Boolean;
begin
  Result := IsValidIdent(AName);
  if not Result then
    Tell(SRes(@SRefactorBadName, [AName]));
end;

function TIdeRefactor.CanStart(const AId, ATitle: string): Boolean;
begin
  Result := True;
  FTold := False;
  FTitle := ATitle;
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;

  var Missing: PResStringRec := nil;
  var Start, Stop: Integer;
  if (AId = 'refactor.extractMethod') or (AId = 'refactor.introduceVariable') or (AId = 'refactor.introduceField') or
    (AId = 'refactor.convertToFormat') or ((AId = 'refactor.syncEdit') and not Editor.SyncEdit.Visible) then
  begin
    if not Editor.SelectionAvailable then
      Missing := @SRefactorNeedsSelection;
  end
  else if (AId = 'refactor.extractConstant') or (AId = 'refactor.extractResourceString') then
  begin
    if not ((AId = 'refactor.extractConstant') and Editor.SelectionAvailable) and
      (Shell.StringLiteralAt(Editor, Start, Stop) = '') then
      Missing := @SRefactorNeedsLiteral;
  end
  else if (AId = 'refactor.extractInterface') or (AId = 'refactor.extractSuperclass') then
  begin
    var Outline := ParseOutline(Editor.Text);
    try
      if Shell.ClassAtCaret(Editor, Outline) = nil then
        Missing := @SRefactorNeedsClass;
    finally
      Outline.Free;
    end;
  end
  else if (AId = 'refactor.changeParams') or (AId = 'refactor.move') or (AId = 'refactor.safeDelete') then
  begin
    var DeclFile: string;
    var DeclLine, DeclColumn: Integer;
    var Node: TOutlineNode;
    if not Shell.CodeInsight.DeclarationAt(Editor, Editor.TextPosition, DeclFile, DeclLine, DeclColumn, Node) or (Node = nil) or
      not (Node.Kind in [okRoutine, okMethod]) then
      Missing := @SRefactorNeedsRoutine;
  end
  else if (AId = 'refactor.rename') or (AId = 'refactor.declareVariable') or (AId = 'refactor.declareField') or
    (AId = 'refactor.inlineVariable') or (AId = 'refactor.findUnit') then
  begin
    if not IsValidIdent(Editor.WordAtTextPosition(Editor.TextPosition)) then
      Missing := @SRefactorNeedsName;
  end;

  Result := Missing = nil;
  if not Result then
    Tell(SRes(Missing, [ATitle]));
end;

function TIdeRefactor.ConfirmFiles(AEditor: TCodeEditor; const AFiles, ATexts: TArray<string>): Boolean;
begin
  Result := True;
  if Assigned(Vcl.Base.Forms.Application) and Vcl.Base.Forms.Application.Unattended then
    Exit;
  var Dialog := Shell.ModalDialog(SRes(@SRefactorPreview), dsLarge);
  try
    var Changes := TListBox.Create(Dialog);
    Changes.Parent := Dialog;
    TCodeRows.Create(Dialog, Shell, AEditor, crChange).Attach(Changes);
    for var Index := 0 to High(AFiles) do
    begin
      var Changed := Shell.ChangedLines(Shell.UnitText(AFiles[Index]), ATexts[Index]);
      if Changed = nil then
        Continue;
      Changes.Items.Add(ExtractFileName(AFiles[Index]));
      for var Line in Changed do
        Changes.Items.Add(Line);
    end;
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    Result := Dialog.ShowModal = mrOk;
  finally
    Dialog.Free;
  end;
end;

function TIdeRefactor.ConfirmRefactoring(AEditor: TCodeEditor; const ABefore: string): Boolean;
begin
  Result := True;
  { unattended (a test, a script through the open API): no dialog }
  if Assigned(Vcl.Base.Forms.Application) and Vcl.Base.Forms.Application.Unattended then
    Exit;
  var Dialog := Shell.ModalDialog(SRes(@SRefactorPreview), dsLarge);
  try
    var Changes := TListBox.Create(Dialog);
    Changes.Parent := Dialog;
    TCodeRows.Create(Dialog, Shell, AEditor, crChange).Attach(Changes);
    for var Line in Shell.ChangedLines(ABefore, AEditor.Text) do
      Changes.Items.Add(Line);
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    Result := Dialog.ShowModal = mrOk;
  finally
    Dialog.Free;
  end;
  if not Result then
    ReplaceEditorText(AEditor, ABefore);
end;

{ the token that ends the statement starting at AStart: its ";", or what closes the block or the "if" it is in }
function StatementEnd(const ATokens: TArray<TToken>; AStart: Integer): Integer;
begin
  Result := AStart;
  var Blocks := 0;
  var Conditions := 0;
  while Result < High(ATokens) do
  begin
    var Token := ATokens[Result];
    if Token.IsWord('begin') or Token.IsWord('try') or Token.IsWord('repeat') or Token.IsWord('asm') or Token.IsWord('(') or
      Token.IsWord('[') or ChoiceHasEnd(ATokens, Result) then
      Inc(Blocks)
    else if Token.IsWord('end') or Token.IsWord('until') or Token.IsWord(')') or Token.IsWord(']') then
    begin
      Dec(Blocks);
      if Blocks < 0 then
        Exit;
    end
    else if Blocks = 0 then
    begin
      if Token.IsWord(';') then
        Exit;
      if Token.IsWord('if') then
        Inc(Conditions)
      else if Token.IsWord('else') then
      begin
        { the "if" the with is in goes on }
        if Conditions = 0 then
          Exit;
        Dec(Conditions);
      end;
    end;
    Inc(Result);
  end;
end;

{ the names ATypeName has, its ancestors' too, into AMembers; False: one of them is not known }
function MembersOfType(AShell: TIdeShell; const AOwn: TOutline; const ATypeName: string; AMembers: TStrings): Boolean;
const
  ObjectMembers = 'Create,Free,Destroy,DisposeOf,ClassName,ClassNameIs,ClassType,ClassParent,ClassInfo,InstanceSize,InheritsFrom,' +
    'NewInstance,FreeInstance,InitInstance,CleanupInstance,AfterConstruction,BeforeDestruction,Dispatch,DefaultHandler,' +
    'MethodAddress,MethodName,FieldAddress,GetInterface,UnitName,UnitScope,Equals,GetHashCode,ToString,SafeCallException';
begin
  if ATypeName = '' then
    Exit(False);
  var TypeName := ATypeName;
  var From := AOwn;
  for var Step := 1 to 30 do
  begin
    if SameText(TypeName, 'TObject') then
    begin
      for var Name in ObjectMembers.Split([',']) do
        AMembers.Add(Name);
      Exit(True);
    end;
    var FoundIn: TOutline;
    var Found := AShell.CodeInsight.FindTypeDeep(TypeName, [From], FoundIn);
    if (Found = nil) or not (Found.Kind in [okClass, okRecord]) then
      Exit(False);
    for var Index := 0 to Found.Count - 1 do
      { another unit's private ones are not seen }
      if (Found[Index].Kind in [okField, okMethod, okProperty, okConst]) and
        ((FoundIn = AOwn) or not (Found[Index].Visibility in [vPrivate, vStrictPrivate])) then
        AMembers.Add(Found[Index].Name);
    if Found.Kind = okRecord then
      Exit(True);
    var Open := Pos('(', Found.Detail);
    TypeName := if Open > 0 then Trim(Copy(Found.Detail, Open + 1, MaxInt).Split([',', ')'])[0]) else 'TObject';
    From := FoundIn;
  end;
  Result := False;
end;

function TIdeRefactor.RemoveWith(AEditor: TCodeEditor): Boolean;
begin
  Result := False;
  if AEditor = nil then
    Exit;
  var Text := AEditor.Text;
  var Tokens := Tokenize(Text);
  { the innermost with around the caret }
  var CaretLine := AEditor.TextPosition.Line + 1;
  var WithAt := -1;
  var First := 0;
  var Last := 0;
  for var Index := 0 to High(Tokens) do
  begin
    if not Tokens[Index].IsWord('with') or (Tokens[Index].Line > CaretLine) or IsWithBracket(Tokens, Index + 1) then
      Continue;
    var Start := Index + 1;
    while (Start < High(Tokens)) and not Tokens[Start].IsWord('do') and not Tokens[Start].IsWord(';') do
      Inc(Start);
    var Stop := StatementEnd(Tokens, Start + 1);
    if Tokens[Stop].Line < CaretLine then
      Continue;
    WithAt := Index;
    First := Start + 1;
    Last := Stop;
  end;
  if WithAt < 0 then
    Exit;

  { one name before the "do", its type and all it has known; else what a name in the statement means is not }
  var Members := TStringList.Create;
  try
    Members.CaseSensitive := False;
    Members.Sorted := True;
    Members.Duplicates := dupIgnore;
    var Subject := Tokens[WithAt + 1].Text;
    var Context := Shell.ContextOf(AEditor);
    var Unsure := (First <> WithAt + 3) or not Tokens[First - 1].IsWord('do') or (Tokens[WithAt + 1].Kind <> tkIdentifier) or
      (Length(Context.Known) = 0) or
      not MembersOfType(Shell, Context.Known[0], Shell.TypeNameIn(Context, Subject, Tokens[WithAt].Line), Members);
    for var Index := First to Last do
      { a with in it, the name set to another in it, an expression in a string }
      Unsure := Unsure or Tokens[Index].IsWord('with') or (Tokens[Index].IsWord(Subject) and Tokens[Index + 1].IsWord(':=')) or
        ((Tokens[Index].Kind = tkString) and Tokens[Index].Text.StartsWith('$') and Tokens[Index].Text.Contains('{'));
    if Unsure then
    begin
      Tell(SRes(@SRemoveWithUnsure));
      Exit;
    end;

    { each member's name gets the subject before it - not one a declaration in the statement hides }
    var Outline := ParseOutline(Text);
    try
      var Scopes := NameScopes(Tokens, Outline);
      for var Index := Last - 1 downto First do
      begin
        var Token := Tokens[Index];
        if (Token.Kind <> tkIdentifier) or (Members.IndexOf(Token.Text) < 0) or Tokens[Index - 1].IsWord('.') or
          Tokens[Index - 1].IsWord('inherited') then
          Continue;
        var Scope := ScopeAt(Scopes, Tokens, Index);
        if (Scope >= 0) and (Scopes[Scope].NameAt > WithAt) then
          Continue;
        Insert(Subject + '.', Text, Token.Offset + 1);
      end;
    finally
      Outline.Free;
    end;

    { "with X do" out, its line too when nothing else is on it }
    var From := Tokens[WithAt].Offset + 1;
    var Till := Tokens[First - 1].Offset + 1 + Length('do');
    while (Till <= Length(Text)) and CharInSet(Text[Till], [' ', #9]) do
      Inc(Till);
    var LineStart := From;
    while (LineStart > 1) and CharInSet(Text[LineStart - 1], [' ', #9]) do
      Dec(LineStart);
    if ((LineStart = 1) or CharInSet(Text[LineStart - 1], [#10, #13])) and (Till <= Length(Text)) and
      CharInSet(Text[Till], [#10, #13]) then
    begin
      From := LineStart;
      if Copy(Text, Till, 2) = #13#10 then
        Inc(Till);
      Inc(Till);
    end;
    Delete(Text, From, Till - From);
  finally
    Members.Free;
  end;
  ReplaceEditorText(AEditor, Text);
  Result := True;
end;

function TIdeRefactor.CompleteCase(AEditor: TCodeEditor): Boolean;
begin
  Result := False;
  if AEditor = nil then
    Exit;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  { the case line: the caret's, or the nearest above it }
  var CaseLine := -1;
  var Selector := '';
  for var Index := Min(AEditor.TextPosition.Line, High(Lines)) downto 0 do
  begin
    var Code := Trim(Lines[Index]);
    if LowerCase(Code).StartsWith('case ') and LowerCase(Code).EndsWith(' of') then
    begin
      CaseLine := Index;
      Selector := Trim(Copy(Code, 6, Length(Code) - 8));
      Break;
    end;
  end;
  if (CaseLine < 0) or not IsValidIdent(Selector) then
    Exit;
  { the selector's type: its declaration (Name: Type) in the text, the nearest above the case first }
  var TypeName := '';
  for var Index := CaseLine downto 0 do
  begin
    var Code := Lines[Index];
    var At := Pos(LowerCase(Selector), LowerCase(Code));
    while At > 0 do
    begin
      var Before := if At > 1 then Code[At - 1] else ' ';
      var Rest := TrimLeft(Copy(Code, At + Length(Selector), MaxInt));
      if not CharInSet(Before, ['A'..'Z', 'a'..'z', '0'..'9', '_']) and Rest.StartsWith(':') and not Rest.StartsWith(':=') then
      begin
        Rest := TrimLeft(Copy(Rest, 2, MaxInt));
        var Stop := 1;
        while (Stop <= Length(Rest)) and CharInSet(Rest[Stop], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do
          Inc(Stop);
        TypeName := Copy(Rest, 1, Stop - 1);
        Break;
      end;
      At := Pos(LowerCase(Selector), LowerCase(Code), At + 1);
    end;
    if TypeName <> '' then
      Break;
  end;
  if TypeName = '' then
    Exit;
  { the enumeration: this unit's or a project unit's }
  var Values: TArray<string> := nil;
  for var Known in Shell.CodeInsight.KnownOutlines(AEditor) do
  begin
    var Found := Known.FindType(TypeName);
    if Assigned(Found) and (Found.Kind = okEnum) then
    begin
      for var Child := 0 to Found.Count - 1 do
        Values := Values + [Found[Child].Name];
      Break;
    end;
  end;
  if Length(Values) = 0 then
    Exit;
  { the case's own end (nested begin/case/try/record ends counted), its else, the values it has }
  var Depth := 0;
  var EndLine := -1;
  var ElseLine := -1;
  var Present := TStringList.Create;
  try
    Present.CaseSensitive := False;
    var BranchIndent := '';
    for var Index := CaseLine + 1 to High(Lines) do
    begin
      var Code := LowerCase(Trim(Lines[Index]));
      if (Depth = 0) and ((Code = 'end;') or (Code = 'end')) then
      begin
        EndLine := Index;
        Break;
      end;
      if (Depth = 0) and (Code = 'else') then
        ElseLine := Index;
      if (Depth = 0) and (ElseLine < 0) and (Pos(':', Code) > 0) and not Code.StartsWith('begin') then
      begin
        if BranchIndent = '' then
          BranchIndent := Copy(Lines[Index], 1, Length(Lines[Index]) - Length(TrimLeft(Lines[Index])));
        for var Label_ in Copy(Trim(Lines[Index]), 1, Pos(':', Trim(Lines[Index])) - 1).Split([',']) do
          Present.Add(Trim(Label_));
      end;
      for var Word in Code.Split([' ', ';', '(', ')']) do
        if (Word = 'begin') or (Word = 'case') or (Word = 'try') or (Word = 'record') then
          Inc(Depth)
        else if Word = 'end' then
          Dec(Depth);
    end;
    if EndLine < 0 then
      Exit;
    if BranchIndent = '' then
      BranchIndent := Copy(Lines[CaseLine], 1, Length(Lines[CaseLine]) - Length(TrimLeft(Lines[CaseLine]))) + '  ';
    var Missing: TArray<string> := nil;
    for var Value in Values do
      if Present.IndexOf(Value) < 0 then
        Missing := Missing + [BranchIndent + Value + ': ;'];
    if Length(Missing) = 0 then
      Exit;
    Insert(Missing, Lines, if ElseLine >= 0 then ElseLine else EndLine);
  finally
    Present.Free;
  end;
  ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
  Result := True;
end;

procedure TIdeRefactor.CleanUsesCommand;
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  var Unused := Shell.CodeInsight.UnusedUnits(Editor);
  if Length(Unused) = 0 then
  begin
    Tell(DialogCaption(SRes(@SCmdRefactorCleanUses)) + ': 0');
    Exit;
  end;
  { Delphi's: the ones to take out, each with a box (all checked) }
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdRefactorCleanUses)), dsMedium);
  try
    var Boxes := TListBox.Create(Dialog);
    Boxes.Parent := Dialog;
    Boxes.ShowCheckBoxes := True;
    for var Name in Unused do
      Boxes.Items.Add(Name).Checked := True;
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;
    var Chosen: TArray<string> := nil;
    for var Index := 0 to High(Unused) do
      if Boxes.Items[Index].Checked then
        Chosen := Chosen + [Unused[Index]];
    Shell.RemoveUsesUnits(Editor, Chosen);
  finally
    Dialog.Free;
  end;
end;

{ the last line of the routine's or field's declaration that starts on AFirst (its parameters may go over lines) }
function DeclarationEnd(const ALines: TArray<string>; AFirst: Integer): Integer;
begin
  var Depth := 0;
  for var Index := AFirst to Min(AFirst + 60, High(ALines)) do
    for var Token in Tokenize(ALines[Index]) do
      if Token.IsWord('(') or Token.IsWord('[') then
        Inc(Depth)
      else if Token.IsWord(')') or Token.IsWord(']') then
        Dec(Depth)
      else if Token.IsWord(';') and (Depth = 0) then
        Exit(Index);
  Result := AFirst;
end;

{ the members of AClass (fields, methods, properties) the bodies of its method AMethod name, itself left out }
function MembersUsedBy(AOutline: TOutline; AClass: TOutlineNode; const ALines: TArray<string>; const AMethod: string): TArray<string>;
begin
  Result := nil;
  for var Index := 0 to AOutline.Root.Count - 1 do
  begin
    var Body := AOutline.Root[Index];
    if (Body.Kind <> okRoutine) or not SameText(Body.Name, AClass.Name + '.' + AMethod) then
      Continue;
    { its parameters and variables hide the members of their name }
    var HeadingEnd := DeclarationEnd(ALines, Body.Line - 1);
    var Hidden := ' ';
    for var Token in Tokenize(string.Join(#10, Copy(ALines, Body.Line - 1, HeadingEnd - Body.Line + 2))) do
      if Token.Kind = tkIdentifier then
        Hidden := Hidden + LowerCase(Token.Text) + ' ';
    var Tokens := Tokenize(string.Join(#10, Copy(ALines, HeadingEnd + 1, Body.EndLine - HeadingEnd - 1)));
    for var At := 0 to High(Tokens) - 1 do
      if (Tokens[At].Kind = tkIdentifier) and ((Tokens[At + 1].Text = ':') or ((At > 0) and Tokens[At - 1].IsWord('var'))) then
        Hidden := Hidden + LowerCase(Tokens[At].Text) + ' ';

    for var At := 0 to High(Tokens) do
    begin
      if Tokens[At].Kind <> tkIdentifier then
        Continue;
      var OfSelf := (At > 1) and (Tokens[At - 1].Text = '.') and Tokens[At - 2].IsWord('Self');
      if not OfSelf and (((At > 0) and (Tokens[At - 1].Text = '.')) or Hidden.Contains(' ' + LowerCase(Tokens[At].Text) + ' ')) then
        Continue;
      if SameText(Tokens[At].Text, AMethod) then
        Continue;
      for var Child := 0 to AClass.Count - 1 do
        if (AClass[Child].Kind in [okField, okMethod, okProperty]) and SameText(AClass[Child].Name, Tokens[At].Text) then
        begin
          var Listed := False;
          for var Known in Result do
            if SameText(Known, Tokens[At].Text) then
              Listed := True;
          if not Listed then
            Result := Result + [AClass[Child].Name];
          Break;
        end;
    end;
  end;
end;

{ how many methods of AClass have this name (overloads) }
function MethodsNamed(AClass: TOutlineNode; const AName: string): Integer;
begin
  Result := 0;
  for var Index := 0 to AClass.Count - 1 do
    if (AClass[Index].Kind = okMethod) and SameText(AClass[Index].Name, AName) then
      Inc(Result);
end;

{ ANode's name is declared more than once in its class or its unit: which of them a place means is not known }
function IsOverloaded(AOutline: TOutline; ANode: TOutlineNode): Boolean;
begin
  if (ANode.Kind = okMethod) and Assigned(ANode.Parent) then
    Exit(MethodsNamed(ANode.Parent, ANode.Name) > 1);
  var Declared := 0;
  var Bodies := 0;
  for var Index := 0 to AOutline.Root.Count - 1 do
  begin
    var Node := AOutline.Root[Index];
    if (Node.Kind <> okRoutine) or not SameText(Node.Name, ANode.Name) then
      Continue;
    if (AOutline.UnitKind = 'unit') and not Node.InImplementation then
      Inc(Declared)
    else if Node.EndLine > Node.Line then
      Inc(Bodies);
  end;
  Result := (Declared > 1) or (Bodies > 1);
end;

type
  { the tokens a "with X do" covers, and the type X has }
  TWithScope = record
    First, Last: Integer;
    TypeName: string;
  end;

{ the with statements of ATokens (AContext's text) }
function WithScopes(AShell: TIdeShell; const AContext: TCodeContext; const ATokens: TArray<TToken>): TArray<TWithScope>;
begin
  Result := nil;
  for var Index := 0 to High(ATokens) do
  begin
    if not ATokens[Index].IsWord('with') or IsWithBracket(ATokens, Index + 1) then
      Continue;
    { its subjects: X, Y.Z do }
    var Subjects: TArray<string> := [''];
    var At := Index + 1;
    var Depth := 0;
    while (At < High(ATokens)) and not ATokens[At].IsWord('do') do
    begin
      if ATokens[At].IsWord('(') or ATokens[At].IsWord('[') then
        Inc(Depth)
      else if ATokens[At].IsWord(')') or ATokens[At].IsWord(']') then
        Dec(Depth);
      if ATokens[At].IsWord(',') and (Depth = 0) then
        Subjects := Subjects + ['']
      else
        Subjects[High(Subjects)] := Subjects[High(Subjects)] + ATokens[At].Text;
      Inc(At);
    end;

    { its statement: to the ";" (or the end of the block it is in), over the blocks inside }
    var Scope: TWithScope;
    Scope.First := At + 1;
    var Blocks := 0;
    Inc(At);
    while At < High(ATokens) do
    begin
      if ATokens[At].IsWord('begin') or ChoiceHasEnd(ATokens, At) or TryHasEnd(ATokens, At) or ATokens[At].IsWord('repeat') then
        Inc(Blocks)
      else if ATokens[At].IsWord('end') or ATokens[At].IsWord('until') then
        Dec(Blocks);
      if (Blocks < 0) or ((Blocks = 0) and ATokens[At].IsWord(';')) then
        Break;
      Inc(At);
    end;
    Scope.Last := At;
    for var Subject in Subjects do
    begin
      Scope.TypeName := AShell.ValueTypeIn(AContext, Subject, ATokens[Index].Line);
      if Scope.TypeName <> '' then
        Result := Result + [Scope];
    end;
  end;
end;

type
  { a file's tokens and its routines' names }
  TScopedText = record
    Tokens: TArray<TToken>;
    Scopes: TArray<TNameScope>;
    { the scope of the name at a place, -1; Taken: one that holds there named AName }
    function At(ALine, AColumn: Integer): Integer;
    function Taken(AIndex: Integer; const AName: string): Integer;
  end;

function ScopedText(const AContext: TCodeContext): TScopedText;
begin
  Result.Tokens := Tokenize(string.Join(#10, AContext.Lines));
  Result.Scopes := NameScopes(Result.Tokens, AContext.Known[0]);
end;

function TScopedText.At(ALine, AColumn: Integer): Integer;
begin
  Result := ScopeAt(Scopes, Tokens, TokenIndexAt(Tokens, ALine, AColumn));
end;

function TScopedText.Taken(AIndex: Integer; const AName: string): Integer;
begin
  Result := -1;
  for var Index := 0 to High(Scopes) do
    if (Scopes[Index].First <= AIndex) and (AIndex <= Scopes[Index].Last) and SameText(Scopes[Index].Name, AName) then
      Result := Index;
end;

{ the file AEditor shows (its tab's) }
function FileOfEditor(AShell: TIdeShell; AEditor: TCodeEditor): string;
begin
  Result := '';
  for var Index := 0 to AShell.Tabs.PageCount - 1 do
    if (AShell.Tabs.Pages[Index].ControlCount > 0) and (AShell.Tabs.Pages[Index].Controls[0] = AEditor) then
      Exit(AShell.Tabs.Pages[Index].Hint);
end;

{ a "with" around token AIndex has a member named AName: the bare name is that one }
function IsWithMember(AShell: TIdeShell; const AContext: TCodeContext; const AWiths: TArray<TWithScope>; AIndex: Integer;
  const AName: string): Boolean;
begin
  Result := False;
  for var Scope in AWiths do
    if (Scope.First <= AIndex) and (AIndex <= Scope.Last) and Assigned(AShell.MemberOfIn(AContext, Scope.TypeName, AName)) then
      Exit(True);
end;

{ the dotted name before the dot before token AIndex: "System.Math" of System.Math.Max }
function QualifierBefore(const ATokens: TArray<TToken>; AIndex: Integer): string;
begin
  Result := '';
  var At := AIndex - 2;
  while (At >= 0) and ATokens[At + 1].IsWord('.') do
  begin
    { "Order?.Total" }
    if (At > 0) and ATokens[At].IsWord('?') then
      Dec(At);
    if ATokens[At].Kind <> tkIdentifier then
      Break;
    Result := ATokens[At].Text + (if Result = '' then '' else '.' + Result);
    Dec(At, 2);
  end;
end;

{ the bare name at AToken is a member's: declared in the type around it, or of the class whose method it is in }
function IsMemberThere(AShell: TIdeShell; const AContext: TCodeContext; const AToken: TToken; const AName: string): Boolean;
begin
  Result := False;
  for var TypeNode in AContext.Known[0].Types do
    if (TypeNode.Line <= AToken.Line) and (AToken.Line <= TypeNode.EndLine) then
      for var Index := 0 to TypeNode.Count - 1 do
        if (TypeNode.Kind in [okClass, okRecord, okInterface]) and (TypeNode[Index].Line = AToken.Line) and
          (TypeNode[Index].Column = AToken.Column) then
          Exit(True);
  for var Index := 0 to AContext.Known[0].Root.Count - 1 do
  begin
    var Body := AContext.Known[0].Root[Index];
    if (Body.Kind = okRoutine) and (Pos('.', Body.Name) > 0) and (Body.Line <= AToken.Line) and (AToken.Line <= Body.EndLine) and
      Assigned(AShell.MemberOfIn(AContext, Copy(Body.Name, 1, LastDelimiter('.', Body.Name) - 1), AName)) then
      Exit(True);
  end;
end;

function TIdeRefactor.LocalSpots(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; out AOldName: string): TArray<TRenameSpot>;
begin
  Result := nil;
  AOldName := '';
  var FileName := FileOfEditor(Shell, AEditor);
  if FileName = '' then
    Exit;
  var Context := Shell.ContextOfFile(FileName);
  var Text := ScopedText(Context);
  var Declared := Text.At(APosition.Line + 1, APosition.Char);
  if Declared < 0 then
    Exit;
  AOldName := Text.Tokens[Text.Scopes[Declared].NameAt].Text;
  var Withs := WithScopes(Shell, Context, Text.Tokens);
  for var Index := 0 to High(Text.Tokens) do
  begin
    var Token := Text.Tokens[Index];
    if (Token.Kind <> tkIdentifier) or not SameText(Token.Text, AOldName) then
      Continue;
    var Scope := ScopeAt(Text.Scopes, Text.Tokens, Index);
    if (Scope < 0) or not SameScope(Text.Scopes[Scope], Text.Scopes[Declared]) or
      ((Text.Scopes[Scope].NameAt <> Index) and IsWithMember(Shell, Context, Withs, Index, AOldName)) then
      Continue;
    var Spot: TRenameSpot;
    Spot.FileName := FileName;
    Spot.Line := Token.Line;
    Spot.Column := Token.Column;
    Spot.Text := Trim(Context.Lines[Token.Line - 1]);
    Result := Result + [Spot];
  end;
end;

function TIdeRefactor.LocalConflict(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; const ANewName: string): string;
begin
  Result := '';
  var FileName := FileOfEditor(Shell, AEditor);
  var Text := ScopedText(Shell.ContextOfFile(FileName));
  var Declared := Text.At(APosition.Line + 1, APosition.Char);
  if Declared < 0 then
    Exit;
  var Told := function(AToken: Integer): string
    begin
      Result := Format('%s(%d) %s', [ExtractFileName(FileName), Text.Tokens[AToken].Line, Text.Tokens[AToken].Text]);
    end;
  for var Index := 0 to High(Text.Scopes) do
  begin
    var Own := Text.Scopes[Index];
    if not SameScope(Own, Text.Scopes[Declared]) then
      Continue;
    { declared in the same block }
    for var Other in Text.Scopes do
      if SameText(Other.Name, ANewName) and (Other.Last = Own.Last) then
        Exit(Told(Other.NameAt));
    for var At := Own.First to Own.Last do
    begin
      { where the old name is used the new one is another's; where the new one is used it would become this }
      if SameText(Text.Tokens[At].Text, Own.Name) and (ScopeAt(Text.Scopes, Text.Tokens, At) = Index) then
      begin
        var Hiding := Text.Taken(At, ANewName);
        if (Hiding >= 0) and (Text.Scopes[Hiding].First > Own.First) then
          Exit(Told(Text.Scopes[Hiding].NameAt));
      end
      else if Text.Tokens[At].IsWord(ANewName) and not Text.Tokens[At - 1].IsWord('.') and not IsArgumentName(Text.Tokens, At) and
        not IsMemberName(Text.Tokens, At) then
      begin
        var Used := ScopeAt(Text.Scopes, Text.Tokens, At);
        if (Used < 0) or (Text.Scopes[Used].First < Own.First) then
          Exit(Told(At));
      end;
    end;
  end;
end;

function TIdeRefactor.RenameSpots(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; out AOldName: string;
  out AFormHandler: Boolean): TArray<TRenameSpot>;
begin
  AFormHandler := False;
  Result := LocalSpots(AEditor, APosition, AOldName);
  if Result = nil then
    Result := DeclaredSpots(AEditor, APosition, AOldName, AFormHandler);
end;

function TIdeRefactor.DeclaredSpots(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; out AOldName: string;
  out AFormHandler: Boolean): TArray<TRenameSpot>;
begin
  Result := nil;
  AOldName := '';
  AFormHandler := False;
  var DeclFile: string;
  var DeclLine, DeclColumn: Integer;
  var Node: TOutlineNode;
  if not Shell.CodeInsight.DeclarationAt(AEditor, APosition, DeclFile, DeclLine, DeclColumn, Node) or (Node = nil) then
    Exit;
  AOldName := Node.Name;
  if Pos('.', AOldName) > 0 then
    AOldName := Copy(AOldName, LastDelimiter('.', AOldName) + 1, MaxInt);
  { a member of a class (record, interface), or a global name }
  var Owner: TOutlineNode := nil;
  if (Node.Kind in [okField, okMethod, okProperty, okConst]) and Assigned(Node.Parent) and
    (Node.Parent.Kind in [okClass, okRecord, okInterface]) then
    Owner := Node.Parent;
  var DeclUnit := Shell.CodeInsight.Outlines.Outline(DeclFile, Shell.UnitText(DeclFile)).UnitName;
  { an interface's method or property and the classes' implementing it are one name: renamed together, from
    either side (the interfaces the class implements, the classes implementing the interface, and so on) }
  var Owners: TArray<TOutlineNode> := nil;
  if Assigned(Owner) then
    Owners := [Owner];
  if Assigned(Owner) and (Node.Kind in [okMethod, okProperty]) then
  begin
    var Known := Shell.ContextOfFile(DeclFile).Known;
    var Find: TTypeFinder := function(const AName: string; out ALines: TArray<string>): TOutlineNode
      begin
        ALines := nil;
        Result := nil;
        for var Outline in Known do
          if Result = nil then
            Result := Outline.FindType(AName);
      end;
    var Implements := function(AClass, AInterface: TOutlineNode): Boolean
      begin
        Result := False;
        for var Named in ClassInterfaces(AClass, Find) do
        begin
          var NamedLines: TArray<string>;
          var Current := Find(Named, NamedLines);
          { the named interface or one it descends from }
          for var Depth := 1 to 16 do
          begin
            if Current = nil then
              Break;
            if Current = AInterface then
              Exit(True);
            var Bases := TypeBases(Current.Detail);
            Current := if Length(Bases) > 0 then Find(Bases[0], NamedLines) else nil;
          end;
        end;
      end;
    var Changed := True;
    while Changed do
    begin
      Changed := False;
      for var Outline in Known do
        for var Candidate in Outline.Types do
        begin
          if not (Candidate.Kind in [okClass, okInterface]) or ((Candidate.Find(AOldName, okMethod) = nil) and
            (Candidate.Find(AOldName, okProperty) = nil)) then
            Continue;
          var Related := False;
          var Already := False;
          for var Existing in Owners do
          begin
            if Existing = Candidate then
              Already := True;
            if ((Candidate.Kind = okInterface) and (Existing.Kind = okClass) and Implements(Existing, Candidate)) or
              ((Candidate.Kind = okClass) and (Existing.Kind = okInterface) and Implements(Candidate, Existing)) then
              Related := True;
          end;
          if Related and not Already then
          begin
            Owners := Owners + [Candidate];
            Changed := True;
          end;
        end;
    end;
  end;
  { a routine declared in an interface section or not: its unit's own then }
  var IsPrivate := (Owner = nil) and (Node.Kind = okRoutine) and Node.InImplementation;
  var OwnedBy := function(const AContext: TCodeContext; const ATypeName: string): Boolean
    begin
      Result := False;
      for var Each in Owners do
        if IsTypeOrDescendant(AContext, ATypeName, Each.Name) then
          Exit(True);
    end;
  if Assigned(Owner) and (Node.Kind = okMethod) then
    AFormHandler := HandlerForms([Owner.Name], AOldName) <> nil;
  for var FileName in Shell.SearchFiles('*.pas;*.fpr;*.dpr', Shell.FFolder) do
  begin
    var Context := Shell.ContextOfFile(FileName);
    var Own := Context.Known[0];
    var Tokens := Tokenize(string.Join(#10, Context.Lines));
    var InOwnedDeclaration := function(AOutline: TOutline; ALine: Integer): Boolean
      begin
        Result := False;
        for var TypeNode in AOutline.Types do
          if (TypeNode.Line <= ALine) and (ALine <= TypeNode.EndLine) and OwnedBy(Context, TypeNode.Name) then
            Exit(True);
      end;
    { a global name in another unit: one that uses its unit and has none of its own by that name }
    var InSight := True;
    if (Owner = nil) and not SameText(ExpandFileName(FileName), ExpandFileName(DeclFile)) then
    begin
      InSight := False;
      { "SysUtils" is System.SysUtils }
      for var Used in Own.UsedUnits do
        if SameText(Used, DeclUnit) or LowerCase(DeclUnit).EndsWith('.' + LowerCase(Used)) then
          InSight := not IsPrivate and (Own.FindType(AOldName) = nil);
      for var RootIndex := 0 to Own.Root.Count - 1 do
        if (Own.Root[RootIndex].Kind <> okUses) and SameText(Own.Root[RootIndex].Name, AOldName) then
          InSight := False;
    end;
    { looked for at the first bare use }
    var Scopes: TArray<TWithScope> := nil;
    var Locals: TArray<TNameScope> := nil;
    var ScopesKnown := False;
    for var Index := 0 to High(Tokens) do
    begin
      var Token := Tokens[Index];
      if (Token.Kind <> tkIdentifier) or not SameText(Token.Text, AOldName) then
        Continue;
      var AfterDot := (Index > 0) and Tokens[Index - 1].IsWord('.');
      var Before := if (Index > 1) and AfterDot then Tokens[Index - 2] else Default(TToken);
      if not AfterDot and not ScopesKnown then
      begin
        Scopes := WithScopes(Shell, Context, Tokens);
        Locals := NameScopes(Tokens, Own);
        ScopesKnown := True;
      end;
      { a member set or tested in brackets: "X with (Name := 1)", "X is TFoo (Name: 1)" }
      var OfBracket := Shell.MemberQualifierIn(Context, Tokens, Index);
      if OfBracket <> '' then
      begin
        if Assigned(Owner) and OwnedBy(Context, Shell.ChainTypeIn(Context, OfBracket, Token.Line)) then
        begin
          var Member: TRenameSpot;
          Member.FileName := FileName;
          Member.Line := Token.Line;
          Member.Column := Token.Column;
          Member.Text := Trim(Context.Lines[Token.Line - 1]);
          Result := Result + [Member];
        end;
        Continue;
      end;
      { a routine's own name hides it; a named argument is a parameter }
      if not AfterDot and ((ScopeAt(Locals, Tokens, Index) >= 0) or IsArgumentName(Tokens, Index)) then
        Continue;
      var Take := False;
      if Owner = nil then
        { a global name: bare (and not a member there), or after its unit's name }
        Take := if AfterDot then (InSight or not IsPrivate) and SameText(QualifierBefore(Tokens, Index), DeclUnit)
          else InSight and not IsMemberThere(Shell, Context, Token, AOldName) and
            not IsWithMember(Shell, Context, Scopes, Index, AOldName)
      else if SameText(ExpandFileName(FileName), ExpandFileName(DeclFile)) and (Token.Line >= Owner.Line) and
        (Token.Line <= Owner.EndLine) then
        { in the class's declaration }
        Take := True
      else if not AfterDot and InOwnedDeclaration(Own, Token.Line) then
        { in the declaration of a descendant (its override), or of an interface or class it goes with }
        Take := True
      else if AfterDot and (Before.Kind = tkIdentifier) and OwnedBy(Context, Before.Text) and
        (Index > 2) and not Tokens[Index - 3].IsWord('.') then
        { TClass.Name (a method's heading, a class member's use) }
        Take := True
      else if AfterDot then
      begin
        { X.Name: X's type is the class or a descendant }
        var LineText := Context.Lines[Token.Line - 1];
        var Chain := ChainBefore(LineText, Token.Column - 1);
        Take := OwnedBy(Context, Shell.ChainTypeIn(Context, Chain, Token.Line));
      end
      else
      begin
        { bare, inside a "with" over one }
        for var Scope in Scopes do
          if (Scope.First <= Index) and (Index <= Scope.Last) and OwnedBy(Context, Scope.TypeName) then
            Take := True;
        { bare, inside a method of the class or a descendant }
        for var Routine := 0 to Own.Root.Count - 1 do
        begin
          var Body := Own.Root[Routine];
          if (Body.Kind = okRoutine) and (Body.Line <= Token.Line) and (Body.EndLine >= Token.Line) and (Pos('.', Body.Name) > 0) and
            OwnedBy(Context, Copy(Body.Name, 1, LastDelimiter('.', Body.Name) - 1)) then
            Take := True;
        end;
      end;
      if not Take then
        Continue;
      var Spot: TRenameSpot;
      Spot.FileName := FileName;
      Spot.Line := Token.Line;
      Spot.Column := Token.Column;
      Spot.Text := Trim(Context.Lines[Token.Line - 1]);
      Result := Result + [Spot];
    end;
  end;
end;

function TIdeRefactor.DeclaringClasses(const ASpots: TArray<TRenameSpot>; const AMethod: string): TArray<string>;
begin
  Result := nil;
  for var Spot in ASpots do
    for var TypeNode in Shell.CodeInsight.Outlines.Outline(Spot.FileName, Shell.UnitText(Spot.FileName)).Types do
      if (TypeNode.Kind = okClass) and (TypeNode.Line <= Spot.Line) and (Spot.Line <= TypeNode.EndLine) then
        for var Index := 0 to TypeNode.Count - 1 do
          if (TypeNode[Index].Kind = okMethod) and (TypeNode[Index].Line = Spot.Line) and SameText(TypeNode[Index].Name, AMethod) and
            not IsListed(TypeNode.Name, Result) then
            Result := Result + [TypeNode.Name];
end;

function TIdeRefactor.HandlerForms(const AClasses: TArray<string>; const AMethod: string): TArray<string>;
begin
  Result := nil;
  if AClasses = nil then
    Exit;
  var Files := Shell.SearchFiles('*.form', Shell.FFolder);
  for var Open in Shell.FormDesigner.Designs do
    if not IsListed(ExpandFileName(Open.FileName), Files) then
      Files := Files + [ExpandFileName(Open.FileName)];

  for var FileName in Files do
  begin
    var FormClass := '';
    var IsNamed := False;
    var IsOpen := False;
    for var Open in Shell.FormDesigner.Designs do
      if SameText(ExpandFileName(Open.FileName), ExpandFileName(FileName)) then
      begin
        IsOpen := True;
        FormClass := Open.Designed.FormClassName;
        for var Index := 0 to Open.Designed.Events.Count - 1 do
          IsNamed := IsNamed or SameText(Open.Designed.Events.ValueFromIndex[Index], AMethod);
      end;
    if not IsOpen then
    begin
      var Text := Shell.UnitText(FileName);
      IsNamed := TRegEx.IsMatch(Text, HandlerPattern(AMethod));
      FormClass := FormClassInText(Text);
    end;
    if not IsNamed or (FormClass = '') then
      Continue;
    { the class has it from one of them, not a method of its own }
    var Method := Shell.MemberOfIn(Shell.ContextOfFile(ChangeFileExt(FileName, '.pas')), FormClass, AMethod);
    if Assigned(Method) and Assigned(Method.Parent) and IsListed(Method.Parent.Name, AClasses) then
      Result := Result + [FileName];
  end;
end;

function TIdeRefactor.FormRename(const ASpots: TArray<TRenameSpot>; const AOldName, ANewName: string): TFormRename;
begin
  Result := Default(TFormRename);
  Result.OldName := AOldName;
  Result.NewName := ANewName;
  var Owner := '';
  for var Spot in ASpots do
    for var TypeNode in Shell.CodeInsight.Outlines.Outline(Spot.FileName, Shell.UnitText(Spot.FileName)).Types do
    begin
      if TypeNode.Kind <> okClass then
        Continue;
      if (TypeNode.Line = Spot.Line) and SameText(TypeNode.Name, AOldName) then
      begin
        Result.Kind := frClass;
        Result.UnitFile := Spot.FileName;
      end;
      for var Index := 0 to TypeNode.Count - 1 do
        if (TypeNode[Index].Kind = okField) and (TypeNode[Index].Line = Spot.Line) and SameText(TypeNode[Index].Name, AOldName) then
        begin
          Result.Kind := frComponent;
          Result.UnitFile := Spot.FileName;
          Owner := TypeNode.Name;
        end;
    end;
  if Result.Kind = frNothing then
    Exit;

  Result.Files := Shell.SearchFiles('*.form', Shell.FFolder);
  for var Open in Shell.FormDesigner.Designs do
    if not IsListed(ExpandFileName(Open.FileName), Result.Files) then
      Result.Files := Result.Files + [ExpandFileName(Open.FileName)];
  if Result.Kind = frClass then
    Exit;
  for var FileName in Result.Files do
  begin
    var FormClass := FormClassInText(Shell.FormFileText(FileName));
    if FormClass = '' then
      Continue;
    Result.FormClasses := Result.FormClasses + [FormClass];
    if IsTypeOrDescendant(Shell.ContextOfFile(ChangeFileExt(FileName, '.pas')), FormClass, Owner) then
      Result.Classes := Result.Classes + [FormClass];
  end;
end;

function TIdeRefactor.HeadingParams(const ASpots: TArray<TRenameSpot>): string;
begin
  Result := '';
  for var Spot in ASpots do
  begin
    var Text := Shell.UnitText(Spot.FileName);
    var Tokens := Tokenize(Text);
    var At := TokenIndexAt(Tokens, Spot.Line, Spot.Column);
    if (At < 0) or not IsHeadingName(Tokens, At) then
      Continue;
    var Close := if Tokens[At + 1].IsWord('(') then ClosingBracket(Tokens, At + 1) else -1;
    { what is between two of its words - spaces, a line's end, a comment - as one space }
    for var Index := At + 2 to Close - 1 do
    begin
      if (Index > At + 2) and (Tokens[Index].Offset > Tokens[Index - 1].Offset + Length(Tokens[Index - 1].Text)) then
        Result := Result + ' ';
      Result := Result + Tokens[Index].Text;
    end;
    Exit;
  end;
end;

function TIdeRefactor.RenameConflict(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition;
  const ASpots: TArray<TRenameSpot>; const AOldName, ANewName: string): string;
begin
  Result := '';
  { only its case changes }
  if SameText(AOldName, ANewName) then
    Exit;
  var LocalName: string;
  if LocalSpots(AEditor, APosition, LocalName) <> nil then
    Exit(LocalConflict(AEditor, APosition, ANewName));
  var DeclFile: string;
  var DeclLine, DeclColumn: Integer;
  var Node: TOutlineNode;
  if not Shell.CodeInsight.DeclarationAt(AEditor, APosition, DeclFile, DeclLine, DeclColumn, Node) or (Node = nil) then
    Exit;

  var IsMember := (Node.Kind in [okField, okMethod, okProperty, okConst]) and Assigned(Node.Parent) and
    (Node.Parent.Kind in [okClass, okRecord, okInterface]);
  if IsMember then
  begin
    { in the class or an ancestor, then in a descendant }
    var Context := Shell.ContextOfFile(DeclFile);
    var Taken := Shell.MemberOfIn(Context, Node.Parent.Name, ANewName);
    if Assigned(Taken) then
      Exit(Taken.Parent.Name + '.' + Taken.Name);
    for var Outline in Context.Known do
      for var Candidate in Outline.Types do
        if (Candidate.Kind in [okClass, okInterface]) and IsTypeOrDescendant(Context, Candidate.Name, Node.Parent.Name) then
          for var Index := 0 to Candidate.Count - 1 do
            if SameText(Candidate[Index].Name, ANewName) then
              Exit(Candidate.Name + '.' + Candidate[Index].Name);
  end;

  var Context: TCodeContext;
  var ContextText: TScopedText;
  var ContextFile := '';
  for var Spot in ASpots do
  begin
    if not SameText(ContextFile, Spot.FileName) then
    begin
      ContextFile := Spot.FileName;
      Context := Shell.ContextOfFile(Spot.FileName);
      ContextText := ScopedText(Context);
      { a global one: the names of each unit that has it }
      if not IsMember then
      begin
        var Declared := Context.Known[0].FindType(ANewName);
        for var Index := 0 to Context.Known[0].Root.Count - 1 do
          if (Declared = nil) and (Context.Known[0].Root[Index].Kind <> okUses) and
            SameText(Context.Known[0].Root[Index].Name, ANewName) then
            Declared := Context.Known[0].Root[Index];
        if Assigned(Declared) then
          Exit(Format('%s(%d) %s', [ExtractFileName(Spot.FileName), Declared.Line, Declared.Name]));
      end;
    end;
    { after a dot nothing hides it }
    var LineText := Context.Lines[Spot.Line - 1];
    if Copy(LineText, 1, Spot.Column - 1).TrimRight.EndsWith('.') then
      Continue;
    var Hidden := ContextText.Taken(TokenIndexAt(ContextText.Tokens, Spot.Line, Spot.Column), ANewName);
    if Hidden >= 0 then
    begin
      var Local := ContextText.Tokens[ContextText.Scopes[Hidden].NameAt];
      Exit(Format('%s(%d) %s', [ExtractFileName(Spot.FileName), Local.Line, Local.Text]));
    end;
    for var Index := 0 to Context.Known[0].Root.Count - 1 do
    begin
      var Body := Context.Known[0].Root[Index];
      if (Body.Kind <> okRoutine) or (Body.Line >= Spot.Line) or (Body.EndLine < Spot.Line) then
        Continue;
      if not IsMember and (Pos('.', Body.Name) > 0) then
      begin
        var Hiding := Shell.MemberOfIn(Context, Copy(Body.Name, 1, LastDelimiter('.', Body.Name) - 1), ANewName);
        if Assigned(Hiding) then
          Exit(Hiding.Parent.Name + '.' + Hiding.Name);
      end;
    end;
  end;
end;

function TIdeRefactor.SyncEdit(AEditor: TCodeEditor; APascal: Boolean): Boolean;
begin
  var Ending := AEditor.SyncEdit.Visible;
  AEditor.SyncEdit.SetOption(seCaseSensitive, not APascal);
  { a word selected in a routine: edited in that routine only }
  if not Ending and APascal then
  begin
    var Outline := ParseOutline(AEditor.Text);
    try
      var Line := AEditor.SelectionStartPosition.Line + 1;
      for var Index := 0 to Outline.Root.Count - 1 do
      begin
        var Body := Outline.Root[Index];
        if (Body.Kind = okRoutine) and (Body.Line <= Line) and (Line <= Body.EndLine) then
          AEditor.SyncEdit.LimitWord(GetPosition(1, Body.Line - 1), GetPosition(AEditor.Lines[Body.EndLine - 1].Length + 1, Body.EndLine - 1));
      end;
    finally
      Outline.Free;
    end;
  end;
  AEditor.SyncEdit.Visible := not Ending;
  Result := Ending or AEditor.SyncEdit.Visible;
end;

procedure TIdeRefactor.RenameCommand;
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  var OldName: string;
  var FormHandler: Boolean;
  var Spots := RenameSpots(Editor, Editor.TextPosition, OldName, FormHandler);
  if Length(Spots) = 0 then
  begin
    Tell(SRes(@SDeclarationNotFound));
    Exit;
  end;
  if Vcl.Base.Forms.Application.Unattended then
    Exit;
  { the new name over the places it changes (Delphi's refactoring preview) }
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdRefactorRename)), dsMedium);
  try
    var NameLabel := TLabel.Create(Dialog);
    NameLabel.Parent := Dialog;
    NameLabel.Caption := SRes(@SRenameNewName);
    var NewName := TEdit.Create(Dialog);
    NewName.Parent := Dialog;
    NewName.Text := OldName;
    { a box per place: one left out keeps the old name }
    var List := TListBox.Create(Dialog);
    List.Parent := Dialog;
    List.ShowCheckBoxes := True;
    TCodeRows.Create(Dialog, Shell, Editor, crPlace).Attach(List);
    for var Spot in Spots do
      List.Items.Add(Format('%s(%d): %s', [ExtractFileName(Spot.FileName), Spot.Line, Spot.Text]));
    for var SpotIndex := 0 to List.Items.Count - 1 do
      List.Items[SpotIndex].Checked := True;
    Dialog.ActiveControl := NewName;
    NewName.SelectAll;
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    var Wanted: string;
    { a name taken already: asked, No goes back to the dialog }
    repeat
      if Dialog.ShowModal <> mrOk then
        Exit;
      Wanted := Trim(NewName.Text);
      if (Wanted = OldName) or not GoodName(Wanted) then
        Exit;
      var Conflict := RenameConflict(Editor, Editor.TextPosition, Spots, OldName, Wanted);
      if (Conflict = '') or (ShowMessageBox(SRes(@SRenameConflict, [Wanted, Conflict]), mkWarning, [mbnYes, mbnNo]) = IDYES) then
        Break;
    until False;
    var Chosen: TArray<TRenameSpot> := nil;
    for var SpotIndex := 0 to High(Spots) do
      if (SpotIndex >= List.Items.Count) or List.Items[SpotIndex].Checked then
        Chosen := Chosen + [Spots[SpotIndex]];
    var Changed := Shell.ApplyRename(Chosen, OldName, Wanted, FormHandler);
    Shell.Log(SRes(@SRenamed, [OldName, Wanted, Changed]));
  finally
    Dialog.Free;
  end;
end;

function TIdeRefactor.DeclareVariable(AEditor: TCodeEditor; const AName, AType: string): Boolean;
begin
  Result := False;
  var Caret := AEditor.TextPosition;
  if (Caret.Line >= AEditor.Lines.Count) or not IsValidIdent(AName) then
    Exit;
  var LineText := AEditor.Lines[Caret.Line];
  var Code := TrimLeft(LineText);
  var Indent := Copy(LineText, 1, Length(LineText) - Length(Code));
  if SameText(Copy(Code, 1, Length(AName)), AName) and Trim(Copy(Code, Length(AName) + 1, MaxInt)).StartsWith(':=') then
  begin
    { an inline var where it is first set }
    InsertText(AEditor, GetPosition(Length(Indent) + 1, Caret.Line), 'var ');
    AEditor.TextPosition := GetPosition(Caret.Char + 4, Caret.Line);
    Exit(True);
  end;
  if AType = '' then
    Exit;
  InsertLines(AEditor, Caret.Line, [Indent + 'var ' + AName + ': ' + AType + ';']);
  AEditor.TextPosition := GetPosition(Caret.Char, Caret.Line + 1);
  Result := True;
end;

function TIdeRefactor.DeclareField(AEditor: TCodeEditor; const AName, AType: string): Boolean;
begin
  Result := False;
  if not IsValidIdent(AName) or (AType = '') then
    Exit;
  var Caret := AEditor.TextPosition;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var Outline := ParseOutline(string.Join(#10, Lines));
  try
    { the class of the method around the caret }
    var ClassName := '';
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Body := Outline.Root[Index];
      if (Body.Kind = okRoutine) and (Body.Line <= Caret.Line + 1) and (Body.EndLine >= Caret.Line + 1) and (Pos('.', Body.Name) > 0) then
        ClassName := Copy(Body.Name, 1, LastDelimiter('.', Body.Name) - 1);
    end;
    var ClassNode := if ClassName <> '' then Outline.FindType(ClassName) else nil;
    if (ClassNode = nil) or (ClassNode.Kind <> okClass) or Assigned(ClassNode.Find(AName, okField)) then
      Exit;
    var ClassLine := ClassNode.Line - 1;
    var ClassIndent := Copy(Lines[ClassLine], 1, Length(Lines[ClassLine]) - Length(TrimLeft(Lines[ClassLine])));
    var Field := ClassIndent + '  ' + AName + ': ' + AType + ';';
    { after the class's private line, else a private part right after the class's line }
    var PrivateLine := -1;
    for var LineIndex := ClassLine + 1 to Min(ClassNode.EndLine - 1, High(Lines)) do
      if SameText(Trim(Lines[LineIndex]), 'private') then
      begin
        PrivateLine := LineIndex;
        Break;
      end;
    var Inserted := 1;
    if PrivateLine >= 0 then
      InsertLines(AEditor, PrivateLine + 1, [Field])
    else
    begin
      InsertLines(AEditor, ClassLine + 1, [ClassIndent + 'private', Field]);
      Inserted := 2;
    end;
    AEditor.TextPosition := GetPosition(Caret.Char, Caret.Line + Inserted);
    Result := True;
  finally
    Outline.Free;
  end;
end;

function TIdeRefactor.ExtractMethod(AEditor: TCodeEditor; const AName: string): Boolean;
begin
  Result := False;
  if (AEditor = nil) or not AEditor.SelectionAvailable or not IsValidIdent(AName) then
    Exit;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  { whole lines: from the selection's first to its last (one ending at a line's start leaves that line) }
  var First := AEditor.SelectionStartPosition.Line;
  var Last := AEditor.SelectionEndPosition.Line;
  if (Last > First) and (AEditor.SelectionEndPosition.Char <= 1) then
    Dec(Last);
  if (First < 0) or (Last >= Length(Lines)) then
    Exit;
  var Outline := ParseOutline(string.Join(#10, Lines));
  try
    { the routine the lines are in }
    var Routine: TOutlineNode := nil;
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Body := Outline.Root[Index];
      if (Body.Kind = okRoutine) and (Body.Line <= First + 1) and (Body.EndLine >= Last + 1) then
        Routine := Body;
    end;
    if Routine = nil then
      Exit;
    { its parameters, its var part and the inline vars before the lines: name -> type }
    var Known := TStringList.Create;
    try
      Known.CaseSensitive := False;
      var Head := '';
      for var LineIndex := Routine.Line - 1 to First - 1 do
        Head := Head + Lines[LineIndex] + #10;
      var Tokens := Tokenize(Head);
      var Position := 0;
      { the header's parameter list }
      while (Position < High(Tokens)) and not ((Tokens[Position].Kind = tkSymbol) and ((Tokens[Position].Text = '(') or (Tokens[Position].Text = ';'))) do
        Inc(Position);
      var Names: TArray<string> := nil;
      if (Position < High(Tokens)) and (Tokens[Position].Text = '(') then
      begin
        Inc(Position);
        while (Position < High(Tokens)) and (Tokens[Position].Text <> ')') do
        begin
          var Token := Tokens[Position];
          if Token.IsWord('const') or Token.IsWord('var') or Token.IsWord('out') or Token.IsWord('constref') then
          else if Token.Kind = tkIdentifier then
            Names := Names + [Token.Text]
          else if Token.Text = ':' then
          begin
            var TypeText := '';
            Inc(Position);
            while (Position < High(Tokens)) and (Tokens[Position].Text <> ';') and (Tokens[Position].Text <> ')') and (Tokens[Position].Text <> '=') do
            begin
              TypeText := TypeText + (if TypeText = '' then '' else ' ') + Tokens[Position].Text;
              Inc(Position);
            end;
            for var Name in Names do
              Known.Values[Name] := TypeText;
            Names := nil;
            Continue;
          end;
          Inc(Position);
        end;
      end;
      { the var part up to begin, then the inline vars }
      var InVar := False;
      var InBody := False;
      Names := nil;
      while Position < High(Tokens) do
      begin
        var Token := Tokens[Position];
        if Token.IsWord('begin') then
        begin
          InBody := True;
          InVar := False;
        end
        else if not InBody and Token.IsWord('var') then
          InVar := True
        else if not InBody and (Token.IsWord('const') or Token.IsWord('type') or Token.IsWord('procedure') or Token.IsWord('function')) then
          InVar := False
        else if InVar and (Token.Kind = tkIdentifier) then
          Names := Names + [Token.Text]
        else if InVar and (Token.Text = ':') then
        begin
          var TypeText := '';
          Inc(Position);
          while (Position < High(Tokens)) and (Tokens[Position].Text <> ';') and (Tokens[Position].Text <> '=') do
          begin
            TypeText := TypeText + (if TypeText = '' then '' else ' ') + Tokens[Position].Text;
            Inc(Position);
          end;
          for var Name in Names do
            Known.Values[Name] := TypeText;
          Names := nil;
          Continue;
        end
        else if InBody and Token.IsWord('var') and (Position + 1 < High(Tokens)) and (Tokens[Position + 1].Kind = tkIdentifier) then
        begin
          var Name := Tokens[Position + 1].Text;
          var TypeText := '';
          if (Position + 2 < High(Tokens)) and (Tokens[Position + 2].Text = ':') then
          begin
            var Stop := Position + 3;
            while (Stop < High(Tokens)) and (Tokens[Stop].Text <> ';') and (Tokens[Stop].Text <> ':=') do
            begin
              TypeText := TypeText + (if TypeText = '' then '' else ' ') + Tokens[Stop].Text;
              Inc(Stop);
            end;
          end
          else
            TypeText := Shell.GuessType(AEditor, Name, Routine.Line - 1 + Tokens[Position].Line - 1);
          if TypeText <> '' then
            Known.Values[Name] := TypeText;
        end;
        Inc(Position);
      end;
      { what the lines use of them, and what they assign; Exit and Result stay where they mean the routine }
      var Selected := '';
      for var LineIndex := First to Last do
        Selected := Selected + Lines[LineIndex] + #10;
      var Used := Tokenize(Selected);
      var Parameters := TStringList.Create;
      var Assigned_ := TStringList.Create;
      try
        Parameters.CaseSensitive := False;
        for var Index := 0 to High(Used) do
        begin
          var Token := Used[Index];
          if Token.IsWord('Exit') or Token.IsWord('Result') then
          begin
            Tell(SRes(@SExtractMethodExit));
            Exit;
          end;
          if (Token.Kind <> tkIdentifier) or (Known.IndexOfName(Token.Text) < 0) then
            Continue;
          { a field or method of something (X.Name) is not the local }
          if (Index > 0) and (Used[Index - 1].Text = '.') then
            Continue;
          if Parameters.IndexOf(Known.Names[Known.IndexOfName(Token.Text)]) < 0 then
            Parameters.Add(Known.Names[Known.IndexOfName(Token.Text)]);
          if (Index < High(Used)) and (Used[Index + 1].Text = ':=') then
            Assigned_.Add(LowerCase(Token.Text));
        end;
        var Declared := '';
        var Arguments := '';
        for var Name in Parameters do
        begin
          var Mode := if Assigned_.IndexOf(LowerCase(Name)) >= 0 then 'var ' else '';
          Declared := Declared + (if Declared = '' then '' else '; ') + Mode + Name + ': ' + Known.Values[Name];
          Arguments := Arguments + (if Arguments = '' then '' else ', ') + Name;
        end;
        if Declared <> '' then
          Declared := '(' + Declared + ')';
        if Arguments <> '' then
          Arguments := '(' + Arguments + ')';
        { the lines in the new routine: indented two, as Delphi lays a routine out }
        var Indent := MaxInt;
        for var LineIndex := First to Last do
          if Trim(Lines[LineIndex]) <> '' then
            Indent := Min(Indent, Length(Lines[LineIndex]) - Length(TrimLeft(Lines[LineIndex])));
        if Indent = MaxInt then
          Indent := 0;
        var CallIndent := Copy(Lines[First], 1, Length(Lines[First]) - Length(TrimLeft(Lines[First])));
        var ClassName := if Pos('.', Routine.Name) > 0 then Copy(Routine.Name, 1, LastDelimiter('.', Routine.Name) - 1) else '';
        var NewRoutine: TArray<string> := ['procedure ' + (if ClassName <> '' then ClassName + '.' else '') + AName + Declared + ';', 'begin'];
        for var LineIndex := First to Last do
          NewRoutine := NewRoutine + [if Trim(Lines[LineIndex]) = '' then '' else '  ' + Copy(Lines[LineIndex], Indent + 1, MaxInt)];
        NewRoutine := NewRoutine + ['end;', ''];
        { the text: the call in place of the lines, the routine above the one they were in, the declaration }
        var Result_: TArray<string> := nil;
        var HeaderLine := Routine.Line - 1;
        { a comment right above the routine stays with it }
        while (HeaderLine > 0) and (Trim(Lines[HeaderLine - 1]).StartsWith('{') or Trim(Lines[HeaderLine - 1]).StartsWith('//')) do
          Dec(HeaderLine);
        for var LineIndex := 0 to High(Lines) do
        begin
          if LineIndex = HeaderLine then
            Result_ := Result_ + NewRoutine;
          if LineIndex = First then
            Result_ := Result_ + [CallIndent + AName + Arguments + ';']
          else if (LineIndex > First) and (LineIndex <= Last) then
            Continue
          else
            Result_ := Result_ + [Lines[LineIndex]];
        end;
        if ClassName <> '' then
        begin
          var ClassNode := Outline.FindType(ClassName);
          if (ClassNode = nil) or (ClassNode.Kind <> okClass) then
            Exit;
          var ClassLine := ClassNode.Line - 1;
          var ClassIndent := Copy(Lines[ClassLine], 1, Length(Lines[ClassLine]) - Length(TrimLeft(Lines[ClassLine])));
          var Declaration := ClassIndent + '  procedure ' + AName + Declared + ';';
          { after the class's private line (its fields first), else a private part right after the class's line }
          var InsertAt := -1;
          for var LineIndex := ClassLine + 1 to Min(ClassNode.EndLine - 1, High(Lines)) do
            if SameText(Trim(Lines[LineIndex]), 'private') then
            begin
              InsertAt := LineIndex + 1;
              { past the fields: a method comes after them }
              while (InsertAt < ClassNode.EndLine - 1) and (Pos(':', Lines[InsertAt]) > 0) and
                not Trim(Lines[InsertAt]).StartsWith('procedure') and not Trim(Lines[InsertAt]).StartsWith('function') and
                not SameText(Trim(Lines[InsertAt]), 'protected') and not SameText(Trim(Lines[InsertAt]), 'public') do
                Inc(InsertAt);
              Break;
            end;
          var Added: TArray<string> := [Declaration];
          if InsertAt < 0 then
          begin
            InsertAt := ClassLine + 1;
            Added := [ClassIndent + 'private', Declaration];
          end;
          { the declaration is above everything else that moved }
          Insert(Added, Result_, InsertAt);
        end;
        ReplaceEditorText(AEditor, string.Join(sLineBreak, Result_));
        { the caret on the call }
        var CallLine := 0;
        for var LineIndex := 0 to High(Result_) do
          if Result_[LineIndex] = CallIndent + AName + Arguments + ';' then
            CallLine := LineIndex;
        AEditor.TextPosition := GetPosition(Length(CallIndent) + 1, CallLine);
        Result := True;
      finally
        Assigned_.Free;
        Parameters.Free;
      end;
    finally
      Known.Free;
    end;
  finally
    Outline.Free;
  end;
end;

function TIdeRefactor.ExtractResourceString(AEditor: TCodeEditor; const AName: string; const ASection: string): Boolean;
begin
  Result := False;
  var Start, Stop: Integer;
  var Literal := '';
  { a constant: the selection on one line first (a number, an expression) }
  if (ASection = 'const') and AEditor.SelectionAvailable and
    (AEditor.SelectionStartPosition.Line = AEditor.SelectionEndPosition.Line) then
  begin
    var Selected := AEditor.Text.Replace(#13#10, #10).Split([#10])[AEditor.SelectionStartPosition.Line];
    Start := AEditor.SelectionStartPosition.Char;
    Stop := AEditor.SelectionEndPosition.Char - 1;
    Literal := Trim(Copy(Selected, Start, Stop - Start + 1));
    AEditor.TextPosition := AEditor.SelectionStartPosition;
  end
  else
    Literal := Shell.StringLiteralAt(AEditor, Start, Stop);
  if (Literal = '') or not IsValidIdent(AName) then
    Exit;
  var CaretLine := AEditor.TextPosition.Line;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var Line := Lines[CaretLine];
  Lines[CaretLine] := Copy(Line, 1, Start - 1) + AName + Copy(Line, Stop + 1, MaxInt);
  var Declaration: TArray<string> := ['  ' + AName + ' = ' + Literal + ';'];
  var Placed := if SameText(ASection, 'resourcestring') then AddResourceStrings(Lines, Declaration, CaretLine)
    else AddImplementationDeclarations(Lines, ASection, Declaration, CaretLine);
  if not Placed then
    Exit;
  ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
  Result := True;
end;

function TIdeRefactor.ConstParameters(AEditor: TCodeEditor): Boolean;
begin
  Result := False;
  if AEditor = nil then
    Exit;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  { the routine's name: on the caret's line, or the nearest header above it }
  var Name := '';
  for var Index := AEditor.TextPosition.Line downto 0 do
  begin
    var Code := LowerCase(Trim(Lines[Index]));
    if Code.StartsWith('procedure ') or Code.StartsWith('function ') or Code.StartsWith('constructor ') or
      Code.StartsWith('class procedure ') or Code.StartsWith('class function ') then
    begin
      { the word before the parameter list: Name, or TClass.Name }
      var Head := Trim(Lines[Index]);
      if Pos('(', Head) > 0 then
        Head := Copy(Head, 1, Pos('(', Head) - 1);
      Head := Trim(Head.TrimRight([';', ':']));
      Name := Copy(Head, Head.LastIndexOfAny([' ', '.']) + 2, MaxInt);
      Break;
    end;
  end;
  if Name = '' then
    Exit;
  { every one-line header of that name: the declaration and the body }
  for var Index := 0 to High(Lines) do
  begin
    var Code := Trim(Lines[Index]);
    var Lower := LowerCase(Code);
    if not (Lower.StartsWith('procedure ') or Lower.StartsWith('function ') or Lower.StartsWith('constructor ') or
      Lower.StartsWith('class ')) then
      Continue;
    var Named := Lower.Contains(' ' + LowerCase(Name) + '(') or Lower.Contains('.' + LowerCase(Name) + '(');
    if not Named then
      Continue;
    var Changed := ConstParameterList(Lines[Index]);
    if Changed <> '' then
    begin
      Lines[Index] := Changed;
      Result := True;
    end;
  end;
  if Result then
    ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
end;

function TIdeRefactor.ConvertToFormat(AEditor: TCodeEditor): Boolean;
begin
  Result := False;
  if (AEditor = nil) or not AEditor.SelectionAvailable then
    Exit;
  var Start := AEditor.SelectionStartPosition;
  var Stop := AEditor.SelectionEndPosition;
  if Start.Line <> Stop.Line then
    Exit;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var Line := Lines[Start.Line];
  var Converted := FormatOfConcatenation(Copy(Line, Start.Char, Stop.Char - Start.Char));
  if Converted = '' then
    Exit;
  Lines[Start.Line] := Copy(Line, 1, Start.Char - 1) + Converted + Copy(Line, Stop.Char, MaxInt);
  ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
  AEditor.TextPosition := GetPosition(Start.Char, Start.Line);
  Result := True;
end;

function TIdeRefactor.RenameUnit(const AUnitFile, ANewName: string): string;
begin
  Result := '';
  var OldName := ChangeFileExt(ExtractFileName(AUnitFile), '');
  var NewFile := ExtractFilePath(AUnitFile) + ANewName + ExtractFileExt(AUnitFile);
  if not IsValidIdent(ANewName, True) or SameText(OldName, ANewName) or FileExists(NewFile) or
    not FileExists(AUnitFile) then
    Exit;
  { the files first - the unit, its form: when one cannot be, nothing is changed }
  var OldForm := ChangeFileExt(AUnitFile, '.form');
  var NewForm := ChangeFileExt(NewFile, '.form');
  if not RenameFile(AUnitFile, NewFile) then
  begin
    Tell(SRes(@SRenameUnitFailed, [ExtractFileName(AUnitFile), SysErrorMessage(GetLastError)]));
    Exit;
  end;
  if FileExists(OldForm) and not RenameFile(OldForm, NewForm) then
  begin
    var Reason := SysErrorMessage(GetLastError);
    RenameFile(NewFile, AUnitFile);
    Tell(SRes(@SRenameUnitFailed, [ExtractFileName(OldForm), Reason]));
    Exit;
  end;
  for var Open in Shell.FormDesigner.Designs do
    if SameText(Open.FileName, OldForm) then
      Open.FileName := NewForm;
  { its page follows it }
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
    if SameText(Shell.Tabs.Pages[Index].Hint, AUnitFile) then
      Shell.SetPageFile(Shell.Tabs.Pages[Index], NewFile);

  { then every source with the name (an open one through its editor): the whole project's when the unit is in its folder
    (the program and the other source folders are there), else those below the unit's own }
  var Folder := ExtractFilePath(ExpandFileName(NewFile));
  if Shell.FFolder <> '' then
  begin
    var Project := IncludeTrailingPathDelimiter(ExpandFileName(Shell.FFolder));
    if LowerCase(Folder).StartsWith(LowerCase(Project)) then
      Folder := Project;
  end;
  var Sources := Shell.SearchFiles('*.pas;*.fpr;*.fpk;*.dpr;*.dpk', ExcludeTrailingPathDelimiter(Folder));
  { an out or lib folder is not searched: the unit itself may lie in one }
  if not IsListed(ExpandFileName(NewFile), Sources) then
    Sources := Sources + [ExpandFileName(NewFile)];
  for var Source in Sources do
  begin
    var Before := Shell.UnitText(Source);
    var After := RenameUnitInText(Before, OldName, ANewName);
    if After = Before then
      Continue;
    Shell.SetUnitText(Source, After, True);
    { its editor's text is the file's now }
    var Editor := Shell.EditorForFile(Source);
    if Assigned(Editor) and SameText(ExpandFileName(Source), ExpandFileName(NewFile)) then
      Editor.Modified := False;
  end;
  if Shell.FFolder <> '' then
    Shell.OpenFolder(Shell.FFolder);
  Result := NewFile;
end;

function TIdeRefactor.EncapsulateField(AEditor: TCodeEditor): Boolean;
begin
  Result := False;
  if AEditor = nil then
    Exit;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var FieldLine := AEditor.TextPosition.Line;
  if (FieldLine < 0) or (FieldLine > High(Lines)) then
    Exit;
  { the field: Name: Type; (one name) }
  var Code := Trim(Lines[FieldLine]);
  var Colon := Pos(':', Code);
  if (Colon < 2) or not Code.EndsWith(';') then
    Exit;
  var FieldName := Trim(Copy(Code, 1, Colon - 1));
  var FieldType := Trim(Copy(Code, Colon + 1, Length(Code) - Colon - 1));
  if not IsValidIdent(FieldName) or (FieldType = '') then
    Exit;
  var PropertyName := if (Length(FieldName) > 1) and CharInSet(FieldName[1], ['F', 'f']) then Copy(FieldName, 2, MaxInt)
    else FieldName + 'Value';
  { its class: the "= class" line above, the class's end below (the first "end;" at the class's indent) }
  var ClassLine := -1;
  for var Index := FieldLine downto 0 do
    if LowerCase(Lines[Index]).Contains('= class') then
    begin
      ClassLine := Index;
      Break;
    end;
  if ClassLine < 0 then
    Exit;
  var ClassIndent := Length(Lines[ClassLine]) - Length(TrimLeft(Lines[ClassLine]));
  var EndLine := -1;
  for var Index := FieldLine + 1 to High(Lines) do
    if (Trim(Lines[Index]) = 'end;') and (Length(Lines[Index]) - Length(TrimLeft(Lines[Index])) = ClassIndent) then
    begin
      EndLine := Index;
      Break;
    end;
  if EndLine < 0 then
    Exit;
  var Indent := StringOfChar(' ', ClassIndent + 2);
  var Declaration := Indent + 'property ' + PropertyName + ': ' + FieldType + ' read ' + FieldName + ' write ' +
    FieldName + ';';
  { the end of the public section, else a new one before the class's end }
  var PublicLine := -1;
  for var Index := ClassLine + 1 to EndLine - 1 do
    if SameText(Trim(Lines[Index]), 'public') then
      PublicLine := Index;
  if PublicLine >= 0 then
  begin
    var At := PublicLine + 1;
    while (At < EndLine) and not (',private,protected,public,published,strict private,strict protected,'.Contains(
      ',' + LowerCase(Trim(Lines[At])) + ',') and (Trim(Lines[At]) <> '')) do
      Inc(At);
    Insert([Declaration], Lines, At);
  end
  else
    Insert([StringOfChar(' ', ClassIndent) + 'public', Declaration], Lines, EndLine);
  ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
  Result := True;
end;

procedure TIdeRefactor.ExtractConstantCommand;
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  var Start, Stop: Integer;
  var Text := if Editor.SelectionAvailable then Editor.SelectedText else Shell.StringLiteralAt(Editor, Start, Stop);
  { the text's words as the name (a number: Value) }
  var Name := '';
  for var Word in Text.Trim(['''']).Split([' ', '.', ',', ':', '!', '?', '-', '''']) do
    if (Word <> '') and CharInSet(Word[1], ['A'..'Z', 'a'..'z']) and (Length(Name) < 32) then
    begin
      var Clean := '';
      for var Ch in Word do
        if CharInSet(Ch, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
          Clean := Clean + Ch;
      if Clean <> '' then
        Name := Name + UpperCase(Clean[1]) + Copy(Clean, 2, MaxInt);
    end;
  if Name = '' then
    Name := 'Value';
  if InputQuery(DialogCaption(SRes(@SCmdRefactorExtractConstant)), SRes(@SPromptConstantName), Name) and GoodName(Trim(Name)) then
    Settle(ExtractResourceString(Editor, Trim(Name), 'const'), '');
end;

function ResourceNameOf(const ALiteral: string): string;
begin
  Result := 'Str';
  for var Word in Copy(ALiteral, 2, Length(ALiteral) - 2).Split([' ', '.', ',', ':', '!', '?', '-', '''']) do
    if (Word <> '') and CharInSet(Word[1], ['A'..'Z', 'a'..'z']) and (Length(Result) < 32) then
    begin
      var Clean := '';
      for var Ch in Word do
        if CharInSet(Ch, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
          Clean := Clean + Ch;
      if Clean <> '' then
        Result := Result + UpperCase(Clean[1]) + Copy(Clean, 2, MaxInt);
    end;
  if Result = 'Str' then
    Result := 'StrText';
end;

{ at the end of ASection after the line APart (interface, implementation) and its uses clause, or in a new one there }
function AddDeclarations(var ALines: TArray<string>; const APart, ASection: string;
  const ADeclarations: TArray<string>; ALimit: Integer): Boolean;
begin
  { the part's line, and a section of that kind right after it }
  var Head := -1;
  for var Index := 0 to High(ALines) do
    if SameText(Trim(ALines[Index]), APart) then
    begin
      Head := Index;
      Break;
    end;
  if (Head < 0) or (Head >= ALimit) then
    Exit(False);

  { after its uses clause (and the end of the region or condition it is in) when it has one }
  var Tokens := Tokenize(string.Join(#10, ALines));
  var After := Head + 1;
  for var Index := 0 to High(Tokens) do
    if (Tokens[Index].Line = Head + 1) and Tokens[Index].IsWord(APart) then
    begin
      var At := Index + 1;
      while Tokens[At].Kind = tkDirective do
        Inc(At);
      if Tokens[At].IsWord('uses') then
      begin
        while (At < High(Tokens)) and not Tokens[At].IsWord(';') do
          Inc(At);
        After := Tokens[At].Line;
        while (After < Length(ALines)) and LowerCase(Trim(ALines[After])).StartsWith('{$end') do
          Inc(After);
      end;
      Break;
    end;

  var Section := -1;
  for var Index := After to ALimit - 1 do
    if SameText(Trim(ALines[Index]), ASection) then
    begin
      Section := Index;
      Break;
    end
    else if (Trim(ALines[Index]) <> '') and not ALines[Index].StartsWith('  ') then
      Break;

  if Section >= 0 then
  begin
    { at the end of the section }
    var At := Section + 1;
    while (At < Length(ALines)) and ALines[At].StartsWith('  ') and (Trim(ALines[At]) <> '') do
      Inc(At);
    Insert(ADeclarations, ALines, At);
  end
  else
    Insert(['', ASection] + ADeclarations, ALines, After);
  Result := True;
end;

function AddImplementationDeclarations(var ALines: TArray<string>; const ASection: string;
  const ADeclarations: TArray<string>; ALimit: Integer): Boolean;
begin
  Result := AddDeclarations(ALines, 'implementation', ASection, ADeclarations, ALimit);
end;

function AddResourceStrings(var ALines: TArray<string>; const ADeclarations: TArray<string>; ALimit: Integer): Boolean;
begin
  var Implementation_ := -1;
  for var Index := 0 to High(ALines) do
    if SameText(Trim(ALines[Index]), 'implementation') then
    begin
      Implementation_ := Index;
      Break;
    end;
  if (Implementation_ >= 0) and (Implementation_ < ALimit) and
    AddDeclarations(ALines, 'interface', 'resourcestring', ADeclarations, Implementation_) then
  begin
    { the blank line before "implementation" stays }
    for var Index := 1 to High(ALines) do
      if SameText(Trim(ALines[Index]), 'implementation') then
      begin
        if Trim(ALines[Index - 1]) <> '' then
          Insert([''], ALines, Index);
        Break;
      end;
    Exit(True);
  end;
  Result := AddImplementationDeclarations(ALines, 'resourcestring', ADeclarations, ALimit);
end;

procedure TIdeRefactor.ExtractResourceStringCommand;
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  var Start, Stop: Integer;
  var Literal := Shell.StringLiteralAt(Editor, Start, Stop);
  if Literal = '' then
    Exit;
  var Name := ResourceNameOf(Literal);
  if InputQuery(DialogCaption(SRes(@SCmdRefactorExtractResourceString)), SRes(@SPromptResourceName), Name) and GoodName(Trim(Name)) then
    Settle(ExtractResourceString(Editor, Trim(Name)), '');
end;

function TIdeRefactor.IntroduceVariable(AEditor: TCodeEditor; const AName: string): Boolean;
begin
  Result := False;
  if (AEditor = nil) or not AEditor.SelectionAvailable or not IsValidIdent(AName) then
    Exit;
  var Start := AEditor.SelectionStartPosition;
  var Stop := AEditor.SelectionEndPosition;
  if Start.Line <> Stop.Line then
    Exit;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var Line := Lines[Start.Line];
  var Expression := Trim(Copy(Line, Start.Char, Stop.Char - Start.Char));
  if Expression = '' then
    Exit;
  if not CanGoAbove(Lines, Start.Line, Start.Char) then
  begin
    Tell(SRes(@SIntroduceNoPlace));
    Exit;
  end;
  var Indent := Copy(Line, 1, Length(Line) - Length(TrimLeft(Line)));
  Lines[Start.Line] := Copy(Line, 1, Start.Char - 1) + AName + Copy(Line, Stop.Char, MaxInt);
  Insert([Indent + 'var ' + AName + ' := ' + Expression + ';'], Lines, Start.Line);
  ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
  AEditor.TextPosition := GetPosition(Start.Char, Start.Line + 1);
  Result := True;
end;

function TIdeRefactor.InlineVariable(AEditor: TCodeEditor): Boolean;
begin
  Result := False;
  if AEditor = nil then
    Exit;
  var Caret := AEditor.TextPosition;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var Name := AEditor.WordAtTextPosition(Caret);
  if not IsValidIdent(Name) then
    Exit;
  var Outline := ParseOutline(string.Join(#10, Lines));
  try
    var Routine: TOutlineNode := nil;
    for var Index := 0 to Outline.Root.Count - 1 do
      if (Outline.Root[Index].Kind = okRoutine) and (Outline.Root[Index].Line <= Caret.Line + 1) and
        (Outline.Root[Index].EndLine >= Caret.Line + 1) then
        Routine := Outline.Root[Index];
    if Routine = nil then
      Exit;
    { its "var Name := expression;" line, and no other assignment }
    var Declaration := -1;
    var Expression := '';
    for var LineIndex := Routine.Line - 1 to Min(Routine.EndLine - 1, High(Lines)) do
    begin
      var Words := Tokenize(Lines[LineIndex]);
      if (Length(Words) > 4) and Words[0].IsWord('var') and Words[1].IsWord(Name) and Words[2].IsWord(':=') then
      begin
        { one that goes on to the next line, or has another statement after it, is not taken }
        var Stop := High(Words) - 1;
        for var At := 3 to Stop - 1 do
          if Words[At].IsWord(';') then
            Exit;
        if not Words[Stop].IsWord(';') then
          Exit;
        Declaration := LineIndex;
        { its comment is not the expression's }
        Expression := Trim(Copy(Lines[LineIndex], Words[3].Offset + 1, Words[Stop].Offset - Words[3].Offset));
      end;
    end;
    if (Declaration < 0) or (Expression = '') then
      Exit;
    var Body := '';
    for var LineIndex := Declaration + 1 to Min(Routine.EndLine - 1, High(Lines)) do
      Body := Body + Lines[LineIndex] + #10;
    var Tokens := Tokenize(Body);
    var Complex := Length(Tokenize(Expression)) > 2;
    { replaced from the last use back, so the earlier columns hold }
    for var Index := High(Tokens) downto 0 do
    begin
      var Token := Tokens[Index];
      if (Token.Kind <> tkIdentifier) or not SameText(Token.Text, Name) or ((Index > 0) and (Tokens[Index - 1].Text = '.')) then
        Continue;
      if (Index < High(Tokens)) and (Tokens[Index + 1].Text = ':=') then
        { set again: not a constant expression }
        Exit;
      var Beside := False;
      for var Near in [Index - 1, Index + 1] do
        if (Near >= 0) and (Near <= High(Tokens)) then
        begin
          var Other := Tokens[Near];
          if ((Other.Kind = tkSymbol) and (Pos(Other.Text, '(),;[]:=') = 0)) or Other.IsWord('and') or Other.IsWord('or') or
            Other.IsWord('xor') or Other.IsWord('div') or Other.IsWord('mod') or Other.IsWord('shl') or Other.IsWord('shr') or
            Other.IsWord('in') or Other.IsWord('not') or Other.IsWord('is') or Other.IsWord('as') then
            Beside := True;
        end;
      var Text := if Complex and Beside then '(' + Expression + ')' else Expression;
      var LineIndex := Declaration + Token.Line;
      var LineText := Lines[LineIndex];
      Lines[LineIndex] := Copy(LineText, 1, Token.Column - 1) + Text + Copy(LineText, Token.Column + Length(Token.Text), MaxInt);
    end;
    Delete(Lines, Declaration, 1);
    ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
    AEditor.TextPosition := GetPosition(1, Declaration);
    Result := True;
  finally
    Outline.Free;
  end;
end;

function TIdeRefactor.ExtractInterface(AEditor: TCodeEditor; const AName: string): Boolean;
begin
  Result := False;
  if (AEditor = nil) or not IsValidIdent(AName) then
    Exit;
  var Outline := ParseOutline(AEditor.Text);
  try
    var ClassNode := Shell.ClassAtCaret(AEditor, Outline);
    if ClassNode = nil then
      Exit;
    { the public methods and the properties read and written through methods (Insight.Interfaces) }
    var Guid: TGUID;
    CreateGUID(Guid);
    var Extracted := Insight.Interfaces.ExtractInterface(AEditor.Text, ClassNode.Name, AName, GUIDToString(Guid), []);
    if Extracted = '' then
      Exit;
    { an ancestor of the project that counts no references: the class will not compile yet }
    var Root := ClassNode;
    while Pos('(', Root.Detail) > 0 do
    begin
      var Next: TOutlineNode := nil;
      for var Known in Shell.CodeInsight.KnownOutlines(AEditor) do
        if Next = nil then
          Next := Known.FindType(Trim(Copy(Root.Detail, Pos('(', Root.Detail) + 1, MaxInt).Split([',', ')', '<'])[0]));
      if (Next = nil) or (Next = Root) or SameText(Next.Name, ClassNode.Name) then
        Break;
      Root := Next;
    end;
    if (Root <> ClassNode) and not SameText(Root.Name, ClassNode.Name) and (Pos('(', Root.Detail) = 0) and
      not SameText(Root.Name, 'TInterfacedObject') and not SameText(Root.Name, 'TComponent') then
      Tell(SRes(@SExtractInterfaceNoCounting, [ClassNode.Name, Root.Name]));
    ReplaceEditorText(AEditor, Extracted);
    Result := True;
  finally
    Outline.Free;
  end;
end;

function TIdeRefactor.MoveMember(AEditor: TCodeEditor; AUp: Boolean): Boolean;
begin
  Result := MoveMemberAt(AEditor, AUp, False);
end;

{ AChecked: the caller has seen to what the member uses (Extract Superclass: that goes up too) }
function TIdeRefactor.MoveMemberAt(AEditor: TCodeEditor; AUp, AChecked: Boolean): Boolean;
const
  VisibilityWords: array[TVisibility] of string = ('', 'private', 'strict private', 'protected', 'strict protected', 'public',
    'published');
begin
  Result := False;
  if AEditor = nil then
    Exit;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var Outline := ParseOutline(string.Join(#10, Lines));
  try
    var Source := Shell.ClassAtCaret(AEditor, Outline);
    if Source = nil then
      Exit;
    { the method (or field) whose declaration the caret is on }
    var Member: TOutlineNode := nil;
    for var Index := 0 to Source.Count - 1 do
      if (Source[Index].Kind in [okMethod, okField]) and (Source[Index].Line <= AEditor.TextPosition.Line + 1) and
        (DeclarationEnd(Lines, Source[Index].Line - 1) >= AEditor.TextPosition.Line) then
        Member := Source[Index];
    if Member = nil then
      Exit;
    var DeclarationLast := DeclarationEnd(Lines, Member.Line - 1);
    var Declaration := string.Join(#10, Copy(Lines, Member.Line - 1, DeclarationLast - Member.Line + 2));
    if (Member.Kind = okMethod) and (MethodsNamed(Source, Member.Name) > 1) then
    begin
      Tell(SRes(@SMoveMemberOverload, [Member.Name]));
      Exit;
    end;
    if AUp and (Pos('override', LowerCase(Declaration)) > 0) then
    begin
      Tell(SRes(@SMoveMemberOverride, [Member.Name]));
      Exit;
    end;
    { the target: the ancestor (class(TBase...)), or the one subclass in this unit }
    var Target: TOutlineNode := nil;
    if AUp then
    begin
      var Head := Source.Detail;
      var Open := Pos('(', Head);
      if Open > 0 then
      begin
        var Base := Copy(Head, Open + 1, MaxInt);
        var Stop := 1;
        while (Stop <= Length(Base)) and CharInSet(Base[Stop], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do
          Inc(Stop);
        Target := Outline.FindType(Copy(Base, 1, Stop - 1));
      end;
    end
    else
    begin
      var Count := 0;
      for var Node in Outline.Types do
        if (Node.Kind = okClass) and (Node <> Source) and LowerCase(Node.Detail).Replace(' ', '').StartsWith('class(' + LowerCase(Source.Name)) then
        begin
          Target := Node;
          Inc(Count);
        end;
      if Count <> 1 then
        Target := nil;
    end;
    if (Target = nil) or (Target.Kind <> okClass) then
    begin
      Tell(SRes(@SMoveMemberNoTarget, [Member.Name]));
      Exit;
    end;
    { a result that would not compile: the ancestor without what the method uses, the class without what its others use }
    if not AChecked then
    begin
      var Lacking: TArray<string> := nil;
      if AUp then
      begin
        var Context := Shell.ContextOf(AEditor);
        for var Name in MembersUsedBy(Outline, Source, Lines, Member.Name) do
          if Shell.MemberOfIn(Context, Target.Name, Name) = nil then
            Lacking := Lacking + [Name];
      end
      else
        for var Index := 0 to Source.Count - 1 do
          if (Source[Index].Kind = okMethod) and not SameText(Source[Index].Name, Member.Name) then
            for var Name in MembersUsedBy(Outline, Source, Lines, Source[Index].Name) do
              if SameText(Name, Member.Name) then
                Lacking := Lacking + [Source[Index].Name];
      if Lacking <> nil then
      begin
        Tell(SRes(if AUp then @SMoveMemberNeeds else @SMoveMemberUsed,
          [Member.Name, if AUp then Target.Name else Source.Name, string.Join(', ', Lacking)]));
        Exit;
      end;
    end;
    var TargetLine := Target.Line - 1;
    var TargetIndent := Copy(Lines[TargetLine], 1, Length(Lines[TargetLine]) - Length(TrimLeft(Lines[TargetLine])));
    { where in the target: the end of its section of the same visibility, else a new section before its end }
    var Word := VisibilityWords[Member.Visibility];
    if Word = '' then
      Word := 'public'
    { strict private above would be out of the class's own reach }
    else if AUp and (Member.Visibility = vStrictPrivate) then
      Word := 'strict protected';
    var SectionAt := -1;
    for var LineIndex := TargetLine + 1 to Target.EndLine - 2 do
      if SameText(Trim(Lines[LineIndex]), Word) then
        SectionAt := LineIndex;
    var Added: TArray<string>;
    var InsertAt: Integer;
    var Moved: TArray<string> := Copy(Lines, Member.Line - 1, DeclarationLast - Member.Line + 2);
    Moved[0] := TargetIndent + '  ' + TrimLeft(Moved[0]);
    if SectionAt >= 0 then
    begin
      InsertAt := SectionAt + 1;
      { a field goes first: none may follow a method }
      while (Member.Kind <> okField) and (InsertAt < Target.EndLine - 1) and not SameText(Trim(Lines[InsertAt]), 'private') and
        not SameText(Trim(Lines[InsertAt]), 'protected') and not SameText(Trim(Lines[InsertAt]), 'public') and
        not SameText(Trim(Lines[InsertAt]), 'published') and not Trim(Lines[InsertAt]).StartsWith('strict') do
        Inc(InsertAt);
      Added := Moved;
    end
    else
    begin
      InsertAt := Target.EndLine - 1;
      Added := [TargetIndent + Word] + Moved;
    end;
    { the body's heading: TSource.Name -> TTarget.Name }
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Body := Outline.Root[Index];
      if (Body.Kind = okRoutine) and SameText(Body.Name, Source.Name + '.' + Member.Name) then
      begin
        var Heading := Lines[Body.Line - 1];
        var At := Pos(LowerCase(Source.Name + '.'), LowerCase(Heading));
        if At > 0 then
          Lines[Body.Line - 1] := Copy(Heading, 1, At - 1) + Target.Name + '.' + Copy(Heading, At + Length(Source.Name) + 1, MaxInt);
      end;
    end;
    { out of the source, into the target (the later line first, so the earlier index holds) }
    var From := Member.Line - 1;
    if InsertAt > From then
    begin
      Insert(Added, Lines, InsertAt);
      System.Delete(Lines, From, Length(Moved));
    end
    else
    begin
      System.Delete(Lines, From, Length(Moved));
      Insert(Added, Lines, InsertAt);
    end;
    ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
    Result := True;
  finally
    Outline.Free;
  end;
end;

{ Extract Superclass's choice: the class's public methods (not the overrides, constructors, overloads) with the
  fields and methods of its own they use (AGoing, the fields first); the public methods that use what cannot go -
  an override, a property - stay (AStaying) }
procedure MembersGoingUp(AOutline: TOutline; AClass: TOutlineNode; const ALines: TArray<string>;
  out AGoing, AStaying: TArray<string>);

  function Movable(AMember: TOutlineNode): Boolean;
  begin
    if AMember.Kind = okField then
      Exit(True);
    var Declaration := LowerCase(string.Join(' ', Copy(ALines, AMember.Line - 1, DeclarationEnd(ALines, AMember.Line - 1) - AMember.Line + 2)));
    Result := (AMember.Kind = okMethod) and not AMember.IsClassMember and not Declaration.Contains('override') and
      not Trim(Declaration).StartsWith('constructor') and not Trim(Declaration).StartsWith('destructor') and
      (MethodsNamed(AClass, AMember.Name) = 1);
  end;

begin
  AGoing := nil;
  AStaying := nil;
  var Stuck := TStringList.Create;
  var Wanted := TStringList.Create;
  try
    Stuck.CaseSensitive := False;
    Wanted.CaseSensitive := False;
    for var Index := 0 to AClass.Count - 1 do
      if (AClass[Index].Kind in [okField, okMethod, okProperty]) and not Movable(AClass[Index]) then
        Stuck.Add(AClass[Index].Name);
    { what uses a stuck one is stuck }
    var Grew := True;
    while Grew do
    begin
      Grew := False;
      for var Index := 0 to AClass.Count - 1 do
        if (AClass[Index].Kind = okMethod) and (Stuck.IndexOf(AClass[Index].Name) < 0) then
          for var Used in MembersUsedBy(AOutline, AClass, ALines, AClass[Index].Name) do
            if Stuck.IndexOf(Used) >= 0 then
            begin
              Stuck.Add(AClass[Index].Name);
              Grew := True;
              Break;
            end;
    end;

    for var Index := 0 to AClass.Count - 1 do
      if (AClass[Index].Kind = okMethod) and (AClass[Index].Visibility in [vNone, vPublic]) then
        if Stuck.IndexOf(AClass[Index].Name) < 0 then
          Wanted.Add(AClass[Index].Name)
        else if Movable(AClass[Index]) then
          AStaying := AStaying + [AClass[Index].Name];
    { and what they use, and that uses }
    var At := 0;
    while At < Wanted.Count do
    begin
      for var Used in MembersUsedBy(AOutline, AClass, ALines, Wanted[At]) do
        if Wanted.IndexOf(Used) < 0 then
          Wanted.Add(Used);
      Inc(At);
    end;
    { the fields from the last (each goes above the ones before) }
    for var Index := AClass.Count - 1 downto 0 do
      if (AClass[Index].Kind = okField) and (Wanted.IndexOf(AClass[Index].Name) >= 0) then
        AGoing := AGoing + [AClass[Index].Name];
    for var Index := 0 to AClass.Count - 1 do
      if (AClass[Index].Kind = okMethod) and (Wanted.IndexOf(AClass[Index].Name) >= 0) then
        AGoing := AGoing + [AClass[Index].Name];
  finally
    Stuck.Free;
    Wanted.Free;
  end;
end;

function TIdeRefactor.ExtractSuperclass(AEditor: TCodeEditor; const AName: string): Boolean;
begin
  if AEditor = nil then
    Exit(False);
  { its several changes undone as one }
  AEditor.BeginUndoBlock;
  try
    Result := DoExtractSuperclass(AEditor, AName);
  finally
    AEditor.EndUndoBlock;
  end;
end;

function TIdeRefactor.DoExtractSuperclass(AEditor: TCodeEditor; const AName: string): Boolean;
begin
  Result := False;
  if (AEditor = nil) or not IsValidIdent(AName) then
    Exit;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var ClassName := '';
  { what goes up: the fields first (none may follow a method), then the methods }
  var Going: TArray<string> := nil;
  var Staying: TArray<string> := nil;
  var Outline := ParseOutline(string.Join(#10, Lines));
  try
    var ClassNode := Shell.ClassAtCaret(AEditor, Outline);
    if (ClassNode = nil) or Assigned(Outline.FindType(AName)) then
      Exit;
    ClassName := ClassNode.Name;
    MembersGoingUp(Outline, ClassNode, Lines, Going, Staying);
    var ClassLine := ClassNode.Line - 1;
    var Indent := Copy(Lines[ClassLine], 1, Length(Lines[ClassLine]) - Length(TrimLeft(Lines[ClassLine])));
    { its ancestor goes to the new class; the class's own heading names the new one }
    var Heading := Lines[ClassLine];
    var Ancestor := '';
    var Open := Pos('(', Heading);
    var Close := Pos(')', Heading);
    if (Open > 0) and (Close > Open) then
    begin
      { the interfaces stay with the class (some of their methods may) }
      Close := Open + 1;
      var Depth := 0;
      while (Close < Length(Heading)) and ((Depth > 0) or not CharInSet(Heading[Close], [',', ')'])) do
      begin
        if Heading[Close] = '<' then
          Inc(Depth)
        else if Heading[Close] = '>' then
          Dec(Depth);
        Inc(Close);
      end;
      Ancestor := Copy(Heading, Open, Close - Open) + ')';
      Lines[ClassLine] := Copy(Heading, 1, Open - 1) + '(' + AName + Copy(Heading, Close, MaxInt);
    end
    else
    begin
      var At := Pos('class', LowerCase(Heading));
      Lines[ClassLine] := Copy(Heading, 1, At + 4) + '(' + AName + ')' + Copy(Heading, At + 5, MaxInt);
    end;
    Insert([Indent + AName + ' = class' + Ancestor, Indent + 'public', Indent + 'end;', ''], Lines, ClassLine);
  finally
    Outline.Free;
  end;
  ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
  { one by one (the lines move each time) }
  for var Name in Going do
  begin
    var Again := ParseOutline(AEditor.Text.Replace(#13#10, #10));
    try
      var Node := Again.FindType(ClassName);
      if Node = nil then
        Break;
      for var Index := 0 to Node.Count - 1 do
        if (Node[Index].Kind in [okField, okMethod]) and SameText(Node[Index].Name, Name) then
        begin
          AEditor.TextPosition := GetPosition(1, Node[Index].Line - 1);
          MoveMemberAt(AEditor, True, True);
          Break;
        end;
    finally
      Again.Free;
    end;
  end;
  if Staying <> nil then
    Tell(SRes(@SExtractSuperclassStays, [ClassName, string.Join(', ', Staying)]));
  Result := True;
end;

function TIdeRefactor.ChangeParams(AEditor: TCodeEditor; const ANewParams: string): Boolean;
begin
  Result := False;
  if AEditor = nil then
    Exit;
  var OldName: string;
  var FormHandler: Boolean;
  var Spots := DeclaredSpots(AEditor, AEditor.TextPosition, OldName, FormHandler);
  if (OldName = '') or FormHandler or (Spots = nil) then
    Exit;
  var OldNames, OldDefaults, NewNames, NewDefaults: TArray<string>;
  ParamNames(Shell.RoutineParamsAt(AEditor), OldNames, OldDefaults);
  ParamNames(ANewParams, NewNames, NewDefaults);
  { a new parameter without a default: the calls could not be completed }
  for var Index := 0 to High(NewNames) do
  begin
    var Known := False;
    for var Old in OldNames do
      if SameText(Old, NewNames[Index]) then
        Known := True;
    if not Known and (NewDefaults[Index] = '') then
    begin
      Tell(SRes(@SChangeParamsNoDefault, [NewNames[Index]]));
      Exit;
    end;
  end;
  var Required := False;
  for var Value in OldDefaults do
    Required := Required or (Value = '');

  { which of several routines a call means, or an ancestor's declaration it must match: not known here }
  var DeclFile: string;
  var DeclLine, DeclColumn: Integer;
  var Node: TOutlineNode;
  if not Shell.CodeInsight.DeclarationAt(AEditor, AEditor.TextPosition, DeclFile, DeclLine, DeclColumn, Node) or (Node = nil) or
    not (Node.Kind in [okRoutine, okMethod]) then
    Exit;
  var Context := Shell.ContextOfFile(DeclFile);
  var IsShared := IsOverloaded(Context.Known[0], Node);
  if (Node.Kind = okMethod) and Assigned(Node.Parent) then
  begin
    var Open := Pos('(', Node.Parent.Detail);
    if Open > 0 then
      IsShared := IsShared or Assigned(Shell.MemberOfIn(Context,
        Trim(Copy(Node.Parent.Detail, Open + 1, MaxInt).Split([',', ')'])[0]), OldName));
  end;
  if IsShared then
  begin
    Tell(SRes(@SChangeParamsOverload, [OldName]));
    Exit;
  end;

  { file by file, the spots from the last back (the earlier places hold); nothing is written before all is known }
  var Files, Texts: TArray<string>;
  for var Spot in Spots do
    if not IsListed(Spot.FileName, Files) then
      Files := Files + [Spot.FileName];
  for var FileName in Files do
  begin
    var Text := Shell.UnitText(FileName);
    for var Index := High(Spots) downto 0 do
    begin
      var Spot := Spots[Index];
      if not SameText(Spot.FileName, FileName) then
        Continue;
      var Tokens := Tokenize(Text);
      var At := TokenIndexAt(Tokens, Spot.Line, Spot.Column);
      if At < 0 then
        Exit;
      var HasBrackets := Tokens[At + 1].IsWord('(');
      var Close := if HasBrackets then ClosingBracket(Tokens, At + 1) else At;
      var Arguments: TArray<string> := nil;
      var Replacement: string;
      if IsHeadingName(Tokens, At) then
        Replacement := if Trim(ANewParams) = '' then '' else '(' + Trim(ANewParams) + ')'
      else
      begin
        { a call: its arguments by the old names, then in the new order }
        if HasBrackets and (Close > At + 2) then
        begin
          { each from its first token to its last }
          var Depth := 0;
          var First := At + 2;
          for var Next := At + 2 to Close do
            if Tokens[Next].IsWord('(') or Tokens[Next].IsWord('[') then
              Inc(Depth)
            else if (Next = Close) or (Tokens[Next].IsWord(',') and (Depth = 0)) then
            begin
              Arguments := Arguments + [Copy(Text, Tokens[First].Offset + 1,
                Tokens[Next - 1].Offset + Length(Tokens[Next - 1].Text) - Tokens[First].Offset)];
              First := Next + 1;
            end
            else if Tokens[Next].IsWord(')') or Tokens[Next].IsWord(']') then
              Dec(Depth);
        end;
        { no call (a property's accessor, a handler set, its address), or one that is not understood }
        var Before := if At > 0 then Tokens[At - 1] else Tokens[At];
        if (Close < 0) or (not HasBrackets and Required) or Before.IsWord('@') or
          (Before.IsWord('read') or Before.IsWord('write') or Before.IsWord('stored')) or (Length(Arguments) > Length(OldNames)) then
        begin
          Tell(SRes(@SChangeParamsNoCall, [ExtractFileName(FileName), Spot.Line, OldName]));
          Exit;
        end;
        var NewArguments: TArray<string> := nil;
        for var NewIndex := 0 to High(NewNames) do
        begin
          var Value := NewDefaults[NewIndex];
          for var OldIndex := 0 to High(OldNames) do
            if SameText(OldNames[OldIndex], NewNames[NewIndex]) then
              Value := if OldIndex <= High(Arguments) then Arguments[OldIndex] else OldDefaults[OldIndex];
          NewArguments := NewArguments + [Value];
        end;
        { trailing defaults are left off }
        while (Length(NewArguments) > 0) and (NewDefaults[High(NewArguments)] <> '') and
          (NewArguments[High(NewArguments)] = NewDefaults[High(NewArguments)]) do
          SetLength(NewArguments, Length(NewArguments) - 1);
        Replacement := if NewArguments = nil then '' else '(' + string.Join(', ', NewArguments) + ')';
      end;
      if Close < 0 then
        Exit;
      var NameEnd := Tokens[At].Offset + Length(Tokens[At].Text);
      var Rest := Tokens[Close].Offset + Length(Tokens[Close].Text);
      Text := Copy(Text, 1, NameEnd) + Replacement + Copy(Text, Rest + 1, MaxInt);
    end;
    Texts := Texts + [Text];
  end;

  if not ConfirmFiles(AEditor, Files, Texts) then
    Exit(True);
  for var Index := 0 to High(Files) do
    if (Texts[Index] <> Shell.UnitText(Files[Index])) and (not EditorOnly or (Shell.EditorForFile(Files[Index]) = AEditor)) then
      Shell.SetUnitText(Files[Index], Texts[Index], False);
  Result := True;
end;

function TIdeRefactor.MoveRoutine(AEditor: TCodeEditor; const ATargetFile: string): Boolean;
begin
  Result := False;
  if (AEditor = nil) or not FileExists(ATargetFile) then
    Exit;
  var OldName: string;
  var FormHandler: Boolean;
  var Spots := DeclaredSpots(AEditor, AEditor.TextPosition, OldName, FormHandler);
  var DeclFile: string;
  var DeclLine, DeclColumn: Integer;
  var Node: TOutlineNode;
  if (OldName = '') or not Shell.CodeInsight.DeclarationAt(AEditor, AEditor.TextPosition, DeclFile, DeclLine, DeclColumn, Node) or (Node = nil) or
    (Node.Kind <> okRoutine) or (Pos('.', Node.Name) > 0) then
    Exit;
  { the editor's own file (its tab) }
  var SourceFile := '';
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
    if (Shell.Tabs.Pages[Index].ControlCount > 0) and (Shell.Tabs.Pages[Index].Controls[0] = AEditor) then
      SourceFile := Shell.Tabs.Pages[Index].Hint;
  if not SameText(ExpandFileName(DeclFile), ExpandFileName(SourceFile)) or SameText(ExpandFileName(ATargetFile), ExpandFileName(SourceFile)) then
    Exit;
  { where it goes: the declaration before the target's implementation, the body before its initialization or end }
  var TargetText := Shell.UnitText(ATargetFile).Replace(#13#10, #10).Split([#10]);
  var ImplementationAt := -1;
  var EndAt := -1;
  for var Index := 0 to High(TargetText) do
  begin
    var Code := LowerCase(Trim(TargetText[Index]));
    if (Code = 'implementation') and (ImplementationAt < 0) then
      ImplementationAt := Index
    else if ((Code = 'initialization') or (Code = 'finalization') or (Code = 'end.')) and (EndAt < 0) and (ImplementationAt >= 0) then
      EndAt := Index;
  end;
  if (ImplementationAt < 0) or (EndAt < 0) then
    Exit;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var Outline := ParseOutline(string.Join(#10, Lines));
  var Body: TOutlineNode := nil;
  try
    if IsOverloaded(Outline, Node) then
    begin
      Tell(SRes(@SMoveMemberOverload, [OldName]));
      Exit;
    end;
    for var Index := 0 to Outline.Root.Count - 1 do
      if (Outline.Root[Index].Kind = okRoutine) and SameText(Outline.Root[Index].Name, OldName) and
        (Outline.Root[Index].EndLine > Outline.Root[Index].Line) then
        Body := Outline.Root[Index];
    if Body = nil then
      Exit;
    { the body (a comment right above it too) and its heading, out of this unit }
    var From := Body.Line - 1;
    while (From > 0) and IsCommentLine(Lines[From - 1]) do
      Dec(From);
    var Till := Min(Body.EndLine - 1, High(Lines));
    var BodyLines := Copy(Lines, From, Till - From + 1);
    var Heading := string.Join(sLineBreak, Copy(Lines, Body.Line - 1, DeclarationEnd(Lines, Body.Line - 1) - Body.Line + 2)).Trim;
    if (Till + 1 <= High(Lines)) and (Trim(Lines[Till + 1]) = '') then
      Inc(Till);
    { the uses left in this unit: spots here other than the declaration and the heading }
    var StillUsedHere := False;
    var Elsewhere: TArray<string> := nil;
    for var Spot in Spots do
      if SameText(ExpandFileName(Spot.FileName), ExpandFileName(SourceFile)) then
      begin
        if (Spot.Line <> Body.Line) and (Spot.Line <> DeclLine) then
          StillUsedHere := True;
      end
      else if not SameText(ExpandFileName(Spot.FileName), ExpandFileName(ATargetFile)) then
      begin
        var Listed := False;
        for var Name in Elsewhere do
          if SameText(Name, ExtractFileName(Spot.FileName)) then
            Listed := True;
        if not Listed then
          Elsewhere := Elsewhere + [ExtractFileName(Spot.FileName)];
      end;
    System.Delete(Lines, From, Till - From + 1);
    if DeclLine <> Body.Line then
    begin
      var At := DeclLine - 1;
      if At > From then
        Dec(At, Till - From + 1);
      if (At >= 0) and (At <= High(Lines)) then
        System.Delete(Lines, At, DeclarationEnd(Lines, At) - At + 1);
    end;
    { into the target first: when it cannot be written the routine is still here }
    Insert(BodyLines + [''], TargetText, EndAt);
    Insert([Heading, ''], TargetText, ImplementationAt);
    Shell.SetUnitText(ATargetFile, string.Join(sLineBreak, TargetText), False);
    ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
    if StillUsedHere then
      Shell.AddUsesUnit(AEditor, ChangeFileExt(ExtractFileName(ATargetFile), ''));
    if Elsewhere <> nil then
      Tell(SRes(@SMoveRoutineElsewhere, [OldName, string.Join(', ', Elsewhere), ChangeFileExt(ExtractFileName(ATargetFile), '')]));
    Result := True;
  finally
    Outline.Free;
  end;
end;

procedure TIdeRefactor.MoveRoutineCommand;
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  var Target := '';
  if InputQuery(DialogCaption(SRes(@SCmdRefactorMove)), SRes(@SPromptTargetUnit), Target) then
  begin
    var TargetFile := Trim(Target);
    if not TargetFile.EndsWith('.pas', True) then
      TargetFile := TargetFile + '.pas';
    if not FileExists(TargetFile) then
      TargetFile := IncludeTrailingPathDelimiter(Shell.FFolder) + ExtractFileName(TargetFile);
    if FileExists(TargetFile) then
      Settle(MoveRoutine(Editor, TargetFile), '')
    else
      Tell(SRes(@STargetUnitNotFound, [Trim(Target)]));
  end;
end;

procedure TIdeRefactor.ChangeParamsCommand;
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  var Params := Shell.RoutineParamsAt(Editor);
  if InputQuery(DialogCaption(SRes(@SCmdRefactorChangeParams)), SRes(@SPromptParameters), Params) then
    Settle(ChangeParams(Editor, Params), '');
end;

function TIdeRefactor.IntroduceField(AEditor: TCodeEditor; const AName: string): Boolean;
begin
  if AEditor = nil then
    Exit(False);
  { its several changes undone as one }
  AEditor.BeginUndoBlock;
  try
    Result := DoIntroduceField(AEditor, AName);
  finally
    AEditor.EndUndoBlock;
  end;
end;

function TIdeRefactor.DoIntroduceField(AEditor: TCodeEditor; const AName: string): Boolean;
begin
  Result := False;
  if (AEditor = nil) or not AEditor.SelectionAvailable or not IsValidIdent(AName) then
    Exit;
  var Start := AEditor.SelectionStartPosition;
  var Stop := AEditor.SelectionEndPosition;
  if Start.Line <> Stop.Line then
    Exit;
  var Before := AEditor.Text;
  var Lines := Before.Replace(#13#10, #10).Split([#10]);
  var Line := Lines[Start.Line];
  var Expression := Trim(Copy(Line, Start.Char, Stop.Char - Start.Char));
  if Expression = '' then
    Exit;
  if not CanGoAbove(Lines, Start.Line, Start.Char) then
  begin
    Tell(SRes(@SIntroduceNoPlace));
    Exit;
  end;
  var Indent := Copy(Line, 1, Length(Line) - Length(TrimLeft(Line)));
  Lines[Start.Line] := Copy(Line, 1, Start.Char - 1) + AName + Copy(Line, Stop.Char, MaxInt);
  Insert([Indent + AName + ' := ' + Expression + ';'], Lines, Start.Line);
  ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
  { its type from the assignment now there; the field in the class (the caret in the method) }
  var TypeName := Shell.GuessType(AEditor, AName, Start.Line);
  AEditor.TextPosition := GetPosition(Length(Indent) + 1, Start.Line);
  if (TypeName = '') or not DeclareField(AEditor, AName, TypeName) then
  begin
    ReplaceEditorText(AEditor, Before);
    Tell(SRes(@SIntroduceFieldNoType, [Expression]));
    Exit;
  end;
  Result := True;
end;

function TIdeRefactor.SafeDelete(AEditor: TCodeEditor): Boolean;
begin
  Result := False;
  if AEditor = nil then
    Exit;
  var OldName: string;
  var FormHandler: Boolean;
  var Spots := DeclaredSpots(AEditor, AEditor.TextPosition, OldName, FormHandler);
  if (OldName = '') or FormHandler then
    Exit;
  var DeclFile, Unused: string;
  var DeclLine, DeclColumn: Integer;
  var Node: TOutlineNode;
  if not Shell.CodeInsight.DeclarationAt(AEditor, AEditor.TextPosition, DeclFile, DeclLine, DeclColumn, Node) or (Node = nil) or
    not (Node.Kind in [okRoutine, okMethod]) then
    Exit;
  var Text := Shell.UnitText(DeclFile);
  var Lines := Text.Replace(#13#10, #10).Split([#10]);
  var Outline := ParseOutline(string.Join(#10, Lines));
  try
    if IsOverloaded(Outline, Node) then
    begin
      Tell(SRes(@SSafeDeleteOverload, [OldName]));
      Exit;
    end;
    { its body: the routine node of that name (Class.Name for a method) }
    var Qualified := if (Node.Kind = okMethod) and Assigned(Node.Parent) then Node.Parent.Name + '.' + OldName else OldName;
    var Body: TOutlineNode := nil;
    for var Index := 0 to Outline.Root.Count - 1 do
      if (Outline.Root[Index].Kind = okRoutine) and SameText(Outline.Root[Index].Name, Qualified) and
        (Outline.Root[Index].EndLine > Outline.Root[Index].Line) then
        Body := Outline.Root[Index];
    if Body = nil then
      Exit;
    { the uses: every spot but its declaration's line and its body's heading }
    var Uses_ := 0;
    var First := '';
    for var Spot in Spots do
      if not (SameText(ExpandFileName(Spot.FileName), ExpandFileName(DeclFile)) and ((Spot.Line = Body.Line) or (Spot.Line = DeclLine))) then
      begin
        Inc(Uses_);
        if First = '' then
          First := Format('%s(%d)', [ExtractFileName(Spot.FileName), Spot.Line]);
      end;
    if Uses_ > 0 then
    begin
      Tell(SRes(@SSafeDeleteUsed, [OldName, Uses_, First]));
      Exit;
    end;
    { the body (a comment right above it and one blank line after it too), then the declaration's line }
    var From := Body.Line - 1;
    while (From > 0) and IsCommentLine(Lines[From - 1]) do
      Dec(From);
    var Till := Min(Body.EndLine - 1, High(Lines));
    if (Till + 1 <= High(Lines)) and (Trim(Lines[Till + 1]) = '') then
      Inc(Till);
    Delete(Lines, From, Till - From + 1);
    if DeclLine <> Body.Line then
    begin
      var At := DeclLine - 1;
      if At > From then
        Dec(At, Till - From + 1);
      if (At >= 0) and (At <= High(Lines)) then
        Delete(Lines, At, DeclarationEnd(Lines, At) - At + 1);
    end;
    if not EditorOnly or (Shell.EditorForFile(DeclFile) = AEditor) then
      Shell.SetUnitText(DeclFile, string.Join(sLineBreak, Lines), False);
    Tell(SRes(@SSafeDeleted, [OldName]));
    Result := True;
  finally
    Outline.Free;
  end;
end;

procedure TIdeRefactor.ExtractMethodCommand;
begin
  var Editor := Shell.ActiveEditor;
  if (Editor = nil) or not Editor.SelectionAvailable then
    Exit;
  var Name := 'NewMethod';
  if InputQuery(DialogCaption(SRes(@SCmdRefactorExtractMethod)), SRes(@SPromptMethodName), Name) and GoodName(Trim(Name)) then
    Settle(ExtractMethod(Editor, Trim(Name)), '');
end;

procedure TIdeRefactor.DeclareCommand(AField: Boolean);
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  var Caret := Editor.TextPosition;
  var LineText := if Caret.Line < Editor.Lines.Count then Editor.Lines[Caret.Line] else '';
  var WordStart := Min(Caret.Char, Length(LineText) + 1);
  while (WordStart > 1) and CharInSet(LineText[WordStart - 1], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Dec(WordStart);
  var WordStop := WordStart;
  while (WordStop <= Length(LineText)) and CharInSet(LineText[WordStop], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Inc(WordStop);
  var Name := Copy(LineText, WordStart, WordStop - WordStart);
  if Name = '' then
    Exit;
  var TypeName := Shell.GuessType(Editor, Name, Caret.Line);
  { the type, guessed, to change (an inline var from "Name :=" asks nothing) }
  var IsAssignment := not AField and Trim(Copy(TrimLeft(LineText), Length(Name) + 1, MaxInt)).StartsWith(':=') and
    SameText(Copy(TrimLeft(LineText), 1, Length(Name)), Name);
  if not IsAssignment and not Vcl.Base.Forms.Application.Unattended then
  begin
    var Dialog := Shell.ModalDialog(PlainCaption(SRes(if AField then @SCmdRefactorDeclareField else @SCmdRefactorDeclareVariable)), dsSmall);
    try
      var TypeLabel := TLabel.Create(Dialog);
      TypeLabel.Parent := Dialog;
      TypeLabel.Caption := Name + ': ';
      var TypeEdit := TEdit.Create(Dialog);
      TypeEdit.Parent := Dialog;
      TypeEdit.Text := TypeName;
      Dialog.ActiveControl := TypeEdit;
      TypeEdit.SelectAll;
      Shell.DialogButtons(Dialog);
      Shell.ArrangeDialog(Dialog, []);
      if Dialog.ShowModal <> mrOk then
        Exit;
      TypeName := Trim(TypeEdit.Text);
    finally
      Dialog.Free;
    end;
  end;
  Settle(if AField then DeclareField(Editor, Name, TypeName) else DeclareVariable(Editor, Name, TypeName), '');
end;

procedure TIdeRefactor.FindUnitCommand;
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  { the name at the caret }
  var Caret := Editor.TextPosition;
  var LineText := if Caret.Line < Editor.Lines.Count then Editor.Lines[Caret.Line] else '';
  var WordStart := Min(Caret.Char, Length(LineText) + 1);
  while (WordStart > 1) and CharInSet(LineText[WordStart - 1], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Dec(WordStart);
  var WordStop := WordStart;
  while (WordStop <= Length(LineText)) and CharInSet(LineText[WordStop], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Inc(WordStop);
  var Name := Copy(LineText, WordStart, WordStop - WordStart);
  var Units := Shell.CodeInsight.UnitsDeclaring(Editor, Name);
  if Length(Units) = 0 then
  begin
    Tell(SRes(@SDeclarationNotFound));
    Exit;
  end;
  var Chosen := 0;
  if Length(Units) > 1 then
    Chosen := Shell.ChooseFrom(PlainCaption(SRes(@SCmdRefactorFindUnit)), Units);
  if (Chosen < 0) or (Chosen > High(Units)) then
    Exit;
  Tell(SRes(if Shell.AddUsesUnit(Editor, Units[Chosen], True) then @SUnitAdded else @SUnitAlreadyUsed, [Units[Chosen]]));
end;

end.
