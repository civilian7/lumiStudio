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
      its declaration and body; each call's arguments follow the parameters by name, a new one takes its default }
    function ChangeParams(AEditor: TCodeEditor; const ANewParams: string): Boolean;
    procedure ChangeParamsCommand;
    { Move: the global routine at the caret into ATargetFile (declared in its interface, its body before the
      unit's end); this unit uses the target when it still calls it; other units that call it are told }
    function MoveRoutine(AEditor: TCodeEditor; const ATargetFile: string): Boolean;
    procedure MoveRoutineCommand;
    procedure DeclareCommand(AField: Boolean);
    { Delphi's refactoring preview: the changed lines shown, OK keeps the change, Cancel takes it back }
    function ConfirmRefactoring(AEditor: TCodeEditor; const ABefore: string): Boolean;
  end;


{ Delphi's name for a string's resource: Str and the text's words (StrText when it has none in A..Z) }
function ResourceNameOf(const ALiteral: string): string;
{ declarations at the end of the implementation's ASection (resourcestring, const) when it has one before ALimit
  (a line, from 0), else in a new one after the implementation's uses clause; False: no implementation before it }
function AddImplementationDeclarations(var ALines: TArray<string>; const ASection: string;
  const ADeclarations: TArray<string>; ALimit: Integer): Boolean;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Math, System.UITypes, Vcl.ListBox, Vcl.Edit, Vcl.Labels, Insight.Lexer, Insight.Outline, Insight.Interfaces, System.Lang,
  Vcl.InputDialog, IdeShell, IdeStrings, IdeMenus;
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

constructor TIdeRefactor.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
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
    Changes.Font.Name := 'Consolas';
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

function TIdeRefactor.RemoveWith(AEditor: TCodeEditor): Boolean;
begin
  Result := False;
  if AEditor = nil then
    Exit;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  { the with line (the caret's or the nearest above): with Subject do }
  var WithLine := -1;
  var Subject := '';
  for var Index := Min(AEditor.TextPosition.Line, High(Lines)) downto 0 do
  begin
    var Code := Trim(Lines[Index]);
    if LowerCase(Code).StartsWith('with ') and (Pos(' do', LowerCase(Code)) > 0) then
    begin
      WithLine := Index;
      Subject := Trim(Copy(Code, 6, Pos(' do', LowerCase(Code)) - 6));
      Break;
    end;
  end;
  if (WithLine < 0) or not IsValidIdent(Subject) then
    Exit;
  { its type, from its declaration above }
  var TypeName := '';
  for var Index := WithLine downto 0 do
  begin
    var Code := Lines[Index];
    var At := Pos(LowerCase(Subject) + ':', LowerCase(Code.Replace(' :', ':')));
    if At > 0 then
    begin
      var Rest := TrimLeft(Copy(Code.Replace(' :', ':'), At + Length(Subject) + 1, MaxInt));
      var Stop := 1;
      while (Stop <= Length(Rest)) and CharInSet(Rest[Stop], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
        Inc(Stop);
      TypeName := Copy(Rest, 1, Stop - 1);
      Break;
    end;
  end;
  if TypeName = '' then
    Exit;
  var Members := TStringList.Create;
  try
    Members.CaseSensitive := False;
    for var Known in Shell.CodeInsight.KnownOutlines(AEditor) do
    begin
      var Found := Known.FindType(TypeName);
      if Assigned(Found) and (Found.Kind in [okClass, okRecord]) then
      begin
        for var Child := 0 to Found.Count - 1 do
          if Found[Child].Kind in [okField, okMethod, okProperty] then
            Members.Add(Found[Child].Name);
        Break;
      end;
    end;
    if Members.Count = 0 then
      Exit;
    { the statement it covers: the rest of its line, or a begin..end block that follows }
    var Indent := Copy(Lines[WithLine], 1, Length(Lines[WithLine]) - Length(TrimLeft(Lines[WithLine])));
    var Tail := Trim(Copy(Trim(Lines[WithLine]), Pos(' do', LowerCase(Trim(Lines[WithLine]))) + 3, MaxInt));
    var First := WithLine + 1;
    var Last := WithLine + 1;
    if Tail <> '' then
    begin
      Lines[WithLine] := Indent + Tail;
      First := WithLine;
      Last := WithLine;
    end
    else
    begin
      Delete(Lines, WithLine, 1);
      First := WithLine;
      Last := WithLine;
      if (Last <= High(Lines)) and SameText(Trim(Lines[Last]), 'begin') then
      begin
        var Depth := 0;
        for var Index := Last to High(Lines) do
        begin
          for var Word in LowerCase(Trim(Lines[Index])).Split([' ', ';', '(', ')']) do
            if (Word = 'begin') or (Word = 'case') or (Word = 'try') then
              Inc(Depth)
            else if Word = 'end' then
              Dec(Depth);
          if Depth = 0 then
          begin
            Last := Index;
            Break;
          end;
        end;
      end;
    end;
    { each member name (whole word, not after a dot, outside strings) gets the subject before it }
    for var Index := First to Min(Last, High(Lines)) do
    begin
      var Code := Lines[Index];
      var Rebuilt := '';
      var At := 1;
      while At <= Length(Code) do
      begin
        if Copy(Code, At, 2) = '//' then
        begin
          Rebuilt := Rebuilt + Copy(Code, At, MaxInt);
          Break;
        end
        else if Code[At] = '''' then
        begin
          var Close := Pos('''', Code, At + 1);
          if Close = 0 then Close := Length(Code);
          Rebuilt := Rebuilt + Copy(Code, At, Close - At + 1);
          At := Close + 1;
        end
        else if CharInSet(Code[At], ['A'..'Z', 'a'..'z', '_']) then
        begin
          var Start := At;
          while (At <= Length(Code)) and CharInSet(Code[At], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
            Inc(At);
          var Word := Copy(Code, Start, At - Start);
          var AfterDot := (Start > 1) and (Code[Start - 1] = '.');
          if not AfterDot and (Members.IndexOf(Word) >= 0) then
            Rebuilt := Rebuilt + Subject + '.' + Word
          else
            Rebuilt := Rebuilt + Word;
        end
        else
        begin
          Rebuilt := Rebuilt + Code[At];
          Inc(At);
        end;
      end;
      Lines[Index] := Rebuilt;
    end;
  finally
    Members.Free;
  end;
  ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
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
    Shell.Log(PlainCaption(SRes(@SCmdRefactorCleanUses)).Replace('...', '') + ': 0');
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

{ is the line in the declaration of one of AOwners (but AOwner, which is checked by its file) in this unit's outline }
function InOwnerDeclaration(AOwn: TOutline; const AOwners: TArray<TOutlineNode>; AOwner: TOutlineNode; ALine: Integer): Boolean;
begin
  Result := False;
  for var TypeNode in AOwn.Types do
    for var Each in AOwners do
      if (Each <> AOwner) and SameText(Each.Name, TypeNode.Name) and (Each.Kind = TypeNode.Kind) and
        (ALine >= TypeNode.Line) and (ALine <= TypeNode.EndLine) then
        Exit(True);
end;

function TIdeRefactor.RenameSpots(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; out AOldName: string;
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
  var OwnedBy := function(const AContext: TCodeContext; const ATypeName: string): Boolean
    begin
      Result := False;
      for var Each in Owners do
        if IsTypeOrDescendant(AContext, ATypeName, Each.Name) then
          Exit(True);
    end;
  if Assigned(Owner) then
    for var Open in Shell.FormDesigner.Designs do
      if SameText(Open.Designed.FormClassName, Owner.Name) then
        for var Index := 0 to Open.Designed.Events.Count - 1 do
          if SameText(Open.Designed.Events.ValueFromIndex[Index], AOldName) then
            AFormHandler := True;
  for var FileName in Shell.SearchFiles('*.pas;*.fpr;*.dpr', Shell.FFolder) do
  begin
    var Context := Shell.ContextOfFile(FileName);
    var Own := Context.Known[0];
    var Tokens := Tokenize(string.Join(#10, Context.Lines));
    for var Index := 0 to High(Tokens) do
    begin
      var Token := Tokens[Index];
      if (Token.Kind <> tkIdentifier) or not SameText(Token.Text, AOldName) then
        Continue;
      var AfterDot := (Index > 0) and Tokens[Index - 1].IsWord('.');
      var Before := if (Index > 1) and AfterDot then Tokens[Index - 2] else Default(TToken);
      var Take := False;
      if Owner = nil then
        { a global name: bare, or after its unit's name }
        Take := not AfterDot or ((Before.Kind = tkIdentifier) and SameText(Before.Text, DeclUnit))
      else if SameText(ExpandFileName(FileName), ExpandFileName(DeclFile)) and (Token.Line >= Owner.Line) and
        (Token.Line <= Owner.EndLine) then
        { in the class's declaration }
        Take := True
      else if not AfterDot and InOwnerDeclaration(Own, Owners, Owner, Token.Line) then
        { in the declaration of an interface or class it goes with }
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
        { bare, inside a method of the class or a descendant }
        for var Routine := 0 to Own.Root.Count - 1 do
        begin
          var Body := Own.Root[Routine];
          if (Body.Kind = okRoutine) and (Body.Line <= Token.Line) and (Body.EndLine >= Token.Line) and (Pos('.', Body.Name) > 0) and
            OwnedBy(Context, Copy(Body.Name, 1, LastDelimiter('.', Body.Name) - 1)) then
            Take := True;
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
    Shell.Log(SRes(@SDeclarationNotFound));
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
    for var Spot in Spots do
      List.Items.Add(Format('%s(%d): %s', [ExtractFileName(Spot.FileName), Spot.Line, Spot.Text]));
    for var SpotIndex := 0 to List.Items.Count - 1 do
      List.Items[SpotIndex].Checked := True;
    Dialog.ActiveControl := NewName;
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;
    var Wanted := Trim(NewName.Text);
    if not IsValidIdent(Wanted) or SameText(Wanted, OldName) and (Wanted = OldName) then
      Exit;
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
            Shell.Log(SRes(@SExtractMethodExit));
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
  if not AddImplementationDeclarations(Lines, ASection, ['  ' + AName + ' = ' + Literal + ';'], CaretLine) then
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
  { every project source with the name (an open one through its editor) }
  var Sources := Shell.SearchFiles('*.pas;*.fpr;*.fpk;*.dpr;*.dpk', ExtractFilePath(AUnitFile));
  for var Source in Sources do
  begin
    var Before := Shell.UnitText(Source);
    var After := RenameUnitInText(Before, OldName, ANewName);
    if After <> Before then
      Shell.SetUnitText(Source, After, True);
  end;
  { the files themselves: the unit, its form }
  RenameFile(AUnitFile, NewFile);
  var OldForm := ChangeFileExt(AUnitFile, '.form');
  var NewForm := ChangeFileExt(NewFile, '.form');
  if FileExists(OldForm) then
    RenameFile(OldForm, NewForm);
  for var Open in Shell.FormDesigner.Designs do
    if SameText(Open.FileName, OldForm) then
      Open.FileName := NewForm;
  { its page follows it }
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
    if SameText(Shell.Tabs.Pages[Index].Hint, AUnitFile) then
    begin
      Shell.Tabs.Pages[Index].Hint := NewFile;
      Shell.Tabs.Pages[Index].Caption := ExtractFileName(NewFile);
      if (Shell.Tabs.Pages[Index].ControlCount > 0) and (Shell.Tabs.Pages[Index].Controls[0] is TCodeEditor) then
        TCodeEditor(Shell.Tabs.Pages[Index].Controls[0]).Modified := False;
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
  if SCInputQuery(PlainCaption(SRes(@SCmdRefactorExtractConstant)), SRes(@SPromptConstantName), Name) then
    ExtractResourceString(Editor, Trim(Name), 'const');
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

function AddImplementationDeclarations(var ALines: TArray<string>; const ASection: string;
  const ADeclarations: TArray<string>; ALimit: Integer): Boolean;
begin
  { the implementation line, and a section of that kind right after it }
  var Implementation_ := -1;
  for var Index := 0 to High(ALines) do
    if SameText(Trim(ALines[Index]), 'implementation') then
    begin
      Implementation_ := Index;
      Break;
    end;
  if (Implementation_ < 0) or (Implementation_ >= ALimit) then
    Exit(False);

  var Section := -1;
  for var Index := Implementation_ + 1 to ALimit - 1 do
    if SameText(Trim(ALines[Index]), ASection) then
    begin
      Section := Index;
      Break;
    end
    else if (Trim(ALines[Index]) <> '') and not SameText(Trim(ALines[Index]), 'uses') and not ALines[Index].StartsWith('  ') then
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
  begin
    { after the implementation's uses clause when it has one }
    var At := Implementation_ + 1;
    while (At < Length(ALines)) and (Trim(ALines[At]) = '') do
      Inc(At);
    if (At < Length(ALines)) and SameText(Trim(ALines[At]), 'uses') then
    begin
      while (At < Length(ALines)) and not ALines[At].TrimRight.EndsWith(';') do
        Inc(At);
      Inc(At);
    end
    else
      At := Implementation_ + 1;
    Insert(['', ASection] + ADeclarations, ALines, At);
  end;
  Result := True;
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
  if SCInputQuery(PlainCaption(SRes(@SCmdRefactorExtractResourceString)), SRes(@SPromptResourceName), Name) then
    ExtractResourceString(Editor, Trim(Name));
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
      var Code := Trim(Lines[LineIndex]);
      if SameText(Copy(Code, 1, 4 + Length(Name)), 'var ' + Name) and Trim(Copy(Code, 5 + Length(Name), MaxInt)).StartsWith(':=') then
      begin
        Declaration := LineIndex;
        Expression := Trim(Copy(Code, Pos(':=', Code) + 2, MaxInt)).TrimRight([';', ' ']);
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
    ReplaceEditorText(AEditor, Extracted);
    Result := True;
  finally
    Outline.Free;
  end;
end;

function TIdeRefactor.MoveMember(AEditor: TCodeEditor; AUp: Boolean): Boolean;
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
    { the method whose declaration the caret is on }
    var Member: TOutlineNode := nil;
    for var Index := 0 to Source.Count - 1 do
      if (Source[Index].Kind = okMethod) and (Source[Index].Line = AEditor.TextPosition.Line + 1) then
        Member := Source[Index];
    if Member = nil then
      Exit;
    var Declaration := Lines[Member.Line - 1];
    if AUp and (Pos('override', LowerCase(Declaration)) > 0) then
    begin
      Shell.Log(SRes(@SMoveMemberOverride, [Member.Name]));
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
      Shell.Log(SRes(@SMoveMemberNoTarget, [Member.Name]));
      Exit;
    end;
    var TargetLine := Target.Line - 1;
    var TargetIndent := Copy(Lines[TargetLine], 1, Length(Lines[TargetLine]) - Length(TrimLeft(Lines[TargetLine])));
    { where in the target: the end of its section of the same visibility, else a new section before its end }
    var Word := VisibilityWords[Member.Visibility];
    if Word = '' then
      Word := 'public';
    var SectionAt := -1;
    for var LineIndex := TargetLine + 1 to Target.EndLine - 2 do
      if SameText(Trim(Lines[LineIndex]), Word) then
        SectionAt := LineIndex;
    var Added: TArray<string>;
    var InsertAt: Integer;
    var Moved := TargetIndent + '  ' + TrimLeft(Declaration);
    if SectionAt >= 0 then
    begin
      InsertAt := SectionAt + 1;
      while (InsertAt < Target.EndLine - 1) and not SameText(Trim(Lines[InsertAt]), 'private') and
        not SameText(Trim(Lines[InsertAt]), 'protected') and not SameText(Trim(Lines[InsertAt]), 'public') and
        not SameText(Trim(Lines[InsertAt]), 'published') and not Trim(Lines[InsertAt]).StartsWith('strict') do
        Inc(InsertAt);
      Added := [Moved];
    end
    else
    begin
      InsertAt := Target.EndLine - 1;
      Added := [TargetIndent + Word, Moved];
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
      System.Delete(Lines, From, 1);
    end
    else
    begin
      System.Delete(Lines, From, 1);
      Insert(Added, Lines, InsertAt);
    end;
    ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
    Result := True;
  finally
    Outline.Free;
  end;
end;

function TIdeRefactor.ExtractSuperclass(AEditor: TCodeEditor; const AName: string): Boolean;
begin
  Result := False;
  if (AEditor = nil) or not IsValidIdent(AName) then
    Exit;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var ClassName := '';
  var Outline := ParseOutline(string.Join(#10, Lines));
  try
    var ClassNode := Shell.ClassAtCaret(AEditor, Outline);
    if (ClassNode = nil) or Assigned(Outline.FindType(AName)) then
      Exit;
    ClassName := ClassNode.Name;
    var ClassLine := ClassNode.Line - 1;
    var Indent := Copy(Lines[ClassLine], 1, Length(Lines[ClassLine]) - Length(TrimLeft(Lines[ClassLine])));
    { its ancestor goes to the new class; the class's own heading names the new one }
    var Heading := Lines[ClassLine];
    var Ancestor := '';
    var Open := Pos('(', Heading);
    var Close := Pos(')', Heading);
    if (Open > 0) and (Close > Open) then
    begin
      Ancestor := Copy(Heading, Open, Close - Open + 1);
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
  { the public methods, one by one (the lines move each time) }
  var Moved := True;
  while Moved do
  begin
    Moved := False;
    var Text := AEditor.Text.Replace(#13#10, #10);
    var Again := ParseOutline(Text);
    try
      var Node := Again.FindType(ClassName);
      if Node = nil then
        Break;
      var Each := Text.Split([#10]);
      for var Index := 0 to Node.Count - 1 do
      begin
        var Member := Node[Index];
        if (Member.Kind = okMethod) and (Member.Visibility in [vNone, vPublic]) and not Member.IsClassMember and
          (Pos('override', LowerCase(Each[Member.Line - 1])) = 0) and not Trim(Each[Member.Line - 1]).StartsWith('constructor') and
          not Trim(Each[Member.Line - 1]).StartsWith('destructor') then
        begin
          AEditor.TextPosition := GetPosition(1, Member.Line - 1);
          Moved := MoveMember(AEditor, True);
          Break;
        end;
      end;
    finally
      Again.Free;
    end;
  end;
  Result := True;
end;

function TIdeRefactor.ChangeParams(AEditor: TCodeEditor; const ANewParams: string): Boolean;
begin
  Result := False;
  if AEditor = nil then
    Exit;
  var OldName: string;
  var FormHandler: Boolean;
  var Spots := RenameSpots(AEditor, AEditor.TextPosition, OldName, FormHandler);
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
      Shell.Log(SRes(@SChangeParamsNoDefault, [NewNames[Index]]));
      Exit;
    end;
  end;
  { file by file, the spots from the last back (the earlier columns hold) }
  var Files := TStringList.Create;
  try
    Files.CaseSensitive := False;
    for var Spot in Spots do
      if Files.IndexOf(Spot.FileName) < 0 then
        Files.Add(Spot.FileName);
    for var FileName in Files do
    begin
      var Lines := Shell.UnitText(FileName).Replace(#13#10, #10).Split([#10]);
      for var Index := High(Spots) downto 0 do
      begin
        var Spot := Spots[Index];
        if not SameText(Spot.FileName, FileName) then
          Continue;
        var Line := Lines[Spot.Line - 1];
        var NameEnd := Spot.Column + Length(OldName);
        var Trimmed := LowerCase(TrimLeft(Line));
        var IsHeading := Trimmed.StartsWith('procedure ') or Trimmed.StartsWith('function ') or Trimmed.StartsWith('class procedure ') or
          Trimmed.StartsWith('class function ') or Trimmed.StartsWith('constructor ');
        var After: Integer;
        var Inside := BracketedFrom(Line, NameEnd, After);
        var HasBrackets := (NameEnd <= Length(Line)) and (Line[NameEnd] = '(');
        if not HasBrackets then
          After := NameEnd;
        var Replacement: string;
        if IsHeading then
          Replacement := if Trim(ANewParams) = '' then '' else '(' + Trim(ANewParams) + ')'
        else
        begin
          { a call: its arguments by the old names, then in the new order }
          var Arguments := SplitTop(Inside, ',');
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
        Lines[Spot.Line - 1] := Copy(Line, 1, NameEnd - 1) + Replacement + Copy(Line, After, MaxInt);
      end;
      var NewText := string.Join(sLineBreak, Lines);
      var Open := Shell.EditorForFile(FileName);
      if Assigned(Open) then
        ReplaceEditorText(Open, NewText)
      else
        TFile.WriteAllText(FileName, NewText, TEncoding.UTF8);
    end;
  finally
    Files.Free;
  end;
  Result := True;
end;

function TIdeRefactor.MoveRoutine(AEditor: TCodeEditor; const ATargetFile: string): Boolean;
begin
  Result := False;
  if (AEditor = nil) or not FileExists(ATargetFile) then
    Exit;
  var OldName: string;
  var FormHandler: Boolean;
  var Spots := RenameSpots(AEditor, AEditor.TextPosition, OldName, FormHandler);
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
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var Outline := ParseOutline(string.Join(#10, Lines));
  var Body: TOutlineNode := nil;
  try
    for var Index := 0 to Outline.Root.Count - 1 do
      if (Outline.Root[Index].Kind = okRoutine) and SameText(Outline.Root[Index].Name, OldName) and
        (Outline.Root[Index].EndLine > Outline.Root[Index].Line) then
        Body := Outline.Root[Index];
    if Body = nil then
      Exit;
    { the body (a comment right above it too) and its heading, out of this unit }
    var From := Body.Line - 1;
    while (From > 0) and (Trim(Lines[From - 1]).StartsWith('{') or Trim(Lines[From - 1]).StartsWith('//')) do
      Dec(From);
    var Till := Min(Body.EndLine - 1, High(Lines));
    var BodyLines := Copy(Lines, From, Till - From + 1);
    var Heading := Trim(Lines[Body.Line - 1]);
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
        System.Delete(Lines, At, 1);
    end;
    ReplaceEditorText(AEditor, string.Join(sLineBreak, Lines));
    { into the target: the declaration before its implementation, the body before its initialization or end }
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
    Insert(BodyLines + [''], TargetText, EndAt);
    Insert([Heading, ''], TargetText, ImplementationAt);
    var TargetOutput := string.Join(sLineBreak, TargetText);
    var TargetEditor := Shell.EditorForFile(ATargetFile);
    if Assigned(TargetEditor) then
      ReplaceEditorText(TargetEditor, TargetOutput)
    else
      TFile.WriteAllText(ATargetFile, TargetOutput, TEncoding.UTF8);
    if StillUsedHere then
      Shell.AddUsesUnit(AEditor, ChangeFileExt(ExtractFileName(ATargetFile), ''));
    if Elsewhere <> nil then
      Shell.Log(SRes(@SMoveRoutineElsewhere, [OldName, string.Join(', ', Elsewhere), ChangeFileExt(ExtractFileName(ATargetFile), '')]));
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
  if SCInputQuery(PlainCaption(SRes(@SCmdRefactorMove)), SRes(@SPromptTargetUnit), Target) then
  begin
    var TargetFile := Trim(Target);
    if not TargetFile.EndsWith('.pas', True) then
      TargetFile := TargetFile + '.pas';
    if not FileExists(TargetFile) then
      TargetFile := IncludeTrailingPathDelimiter(Shell.FFolder) + ExtractFileName(TargetFile);
    MoveRoutine(Editor, TargetFile);
  end;
end;

procedure TIdeRefactor.ChangeParamsCommand;
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  var Params := Shell.RoutineParamsAt(Editor);
  if SCInputQuery(PlainCaption(SRes(@SCmdRefactorChangeParams)), SRes(@SPromptParameters), Params) then
    ChangeParams(Editor, Params);
end;

function TIdeRefactor.IntroduceField(AEditor: TCodeEditor; const AName: string): Boolean;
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
    Shell.Log(SRes(@SIntroduceFieldNoType, [Expression]));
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
  var Spots := RenameSpots(AEditor, AEditor.TextPosition, OldName, FormHandler);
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
      Shell.Log(SRes(@SSafeDeleteUsed, [OldName, Uses_, First]));
      Exit;
    end;
    { the body (a comment right above it and one blank line after it too), then the declaration's line }
    var From := Body.Line - 1;
    while (From > 0) and (Trim(Lines[From - 1]).StartsWith('{') or Trim(Lines[From - 1]).StartsWith('//')) do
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
        Delete(Lines, At, 1);
    end;
    var NewText := string.Join(sLineBreak, Lines);
    var Open := Shell.EditorForFile(DeclFile);
    if Assigned(Open) then
      ReplaceEditorText(Open, NewText)
    else
      TFile.WriteAllText(DeclFile, NewText, TEncoding.UTF8);
    Shell.Log(SRes(@SSafeDeleted, [OldName]));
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
  if SCInputQuery(PlainCaption(SRes(@SCmdRefactorExtractMethod)), SRes(@SPromptMethodName), Name) then
    ExtractMethod(Editor, Trim(Name));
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
      Shell.DialogButtons(Dialog);
      Shell.ArrangeDialog(Dialog, []);
      if Dialog.ShowModal <> mrOk then
        Exit;
      TypeName := Trim(TypeEdit.Text);
    finally
      Dialog.Free;
    end;
  end;
  if AField then
    DeclareField(Editor, Name, TypeName)
  else
    DeclareVariable(Editor, Name, TypeName);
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
    Shell.Log(SRes(@SDeclarationNotFound));
    Exit;
  end;
  var Chosen := 0;
  if Length(Units) > 1 then
    Chosen := Shell.ChooseFrom(PlainCaption(SRes(@SCmdRefactorFindUnit)), Units);
  if (Chosen >= 0) and (Chosen <= High(Units)) and Shell.AddUsesUnit(Editor, Units[Chosen]) then
    Shell.Log(SRes(@SUnitAdded, [Units[Chosen]]));
end;

end.
