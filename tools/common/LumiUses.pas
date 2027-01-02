unit LumiUses;

{ Uses clauses, for lumi (build --fix, suggestions) and lumilsp (quick
  fixes): which unit declares a name, and the text edit that adds a unit to a
  uses clause or removes it. No compiler involved: a small Pascal tokenizer
  that knows comments, System.Internal.Strings and directives.

  The index is "name<TAB>unit" lines: everything a unit's interface declares
  at its top level - types, constants, variables, routines, enum values. }

interface

uses
  SysUtils, Classes, Generics.Collections;

type
  { one text edit: replace ALength characters at AStart (0-based, UTF-16
    offsets into the text) with AText }
  TTextEdit = record
    Start, Length: Integer;
    Text: string;
  end;

  { a unit in a renaming: its names before and after (the same when it keeps it), and the names its interface declares,
    which tell "Unit.Name" from a member of something that is called like the unit }
  TRenamedUnit = record
    OldName, NewName: string;
    Declared: TArray<string>;
  end;

  TRenaming = record
    { identifiers: old, new }
    Names: TArray<TPair<string, string>>;
    Units: TArray<TRenamedUnit>;
    { the files of "in 'path'": old, new, without a folder }
    Files: TArray<TPair<string, string>>;
  end;

{ The top-level names an interface section declares, as "name<TAB>unit". AMembers: gets the names of the fields,
  properties and methods its classes and records declare }
procedure IndexInterface(const ASource, AUnit: string; AOut: TStrings; AMembers: TStrings = nil);

{ of the units that declare a name, the smaller is the one meant: the run-time library's core before others, a
  Vcl.Base unit after the unit that names its class for programs (Vcl.WinControls.TWinControl is another class than
  Vcl.Base.Controls'), and an AnsiStrings unit last - added for Trim, it silently loses characters }
function UnitRank(const AUnit: string): Integer;
{ The edit adding AUnit to the uses clause of the interface (a unit) or of
  the program; a uses clause is made when there is none, with the line ends of ASource. A clause that ends in two
  branches of a condition gets the unit in front of them. False when there is no place for it in every case: the clause
  itself is under a condition }
function AddUsesEdit(const ASource, AUnit: string; out AEdit: TTextEdit): Boolean;
{ The edit removing AUnit and one comma from that uses clause; the whole clause when it was the only unit. Comments and
  directives stay, but for a comment behind the unit on a line of its own. A unit that is there twice (in two branches
  of a condition) is removed at its first place only. False when it is not there, or when its comma is in another
  branch than the unit: no edit would be right in every case (UsesUnit tells the two apart) }
function RemoveUsesEdit(const ASource, AUnit: string; out AEdit: TTextEdit): Boolean;
{ Whether a uses clause of ASource, the implementation's too, or a package's contains or requires names AUnit }
function UsesUnit(const ASource, AUnit: string): Boolean;
{ The edit removing the first "Application.CreateForm(Class, AForm);", with its line when nothing else is on it. What
  stands behind "then", "else" or "do" leaves an empty statement there, so that the next one does not fall under the
  condition: AUnderCondition. False when there is none }
function RemoveCreateFormEdit(const ASource, AForm: string; out AEdit: TTextEdit; out AUnderCondition: Boolean): Boolean;
{ The edit putting AStatement (with its semicolon) on a line of its own before Application.Run; before the whole "if" when
  that runs under one. False when there is no Application.Run }
function InsertBeforeRunEdit(const ASource, AStatement: string; out AEdit: TTextEdit): Boolean;
function ApplyEdit(const ASource: string; const AEdit: TTextEdit): string;
{ The source with the names of ARenaming replaced. A unit's: in the uses clauses, the unit's own header and before a dot
  where it stands for the unit. Other identifiers: where they stand alone or behind such a unit; comments, strings and
  members behind another dot stay. A name that a class of this source has for a member of its own is that member here
  and stays too: AMembers gets those }
function RenameIdentifiers(const ASource: string; const ARenaming: TRenaming; out AMembers: TArray<string>): string;
{ 0-based line and character of an offset }
procedure OffsetToPos(const ASource: string; AOffset: Integer; out ALine, AChar: Integer);
{ A source file exactly as it is: its line endings kept, its BOM told. A file that is not UTF-8 is read in the ANSI code
  page, or byte by byte where that page does not have all of its bytes: nothing of it is lost }
function ReadSource(const AFile: string; out ABom: Boolean): string;
{ The bytes AText has in AFile: in the encoding the file is in now (UTF-8 when it is not there). Raises when that has no
  way to write one of the characters }
function SourceBytes(const AFile, AText: string; ABom: Boolean): TBytes;
{ Writes AText in the encoding AFile is in. Raises, having written nothing, where SourceBytes does }
procedure WriteSource(const AFile, AText: string; ABom: Boolean);

implementation

uses
  System.EncodingDetect;

type
  TTokKind = (tkIdent, tkSymbol, tkString, tkEnd);
  TTok = record
    Kind: TTokKind;
    Text: string;      // identifiers upper-cased in Up
    Up: string;
    Start, Stop: Integer;  // 1-based, Stop exclusive
  end;

  TLexer = class
    S: string;
    P: Integer;
    { the conditional directives passed so far: '+' opens a condition, '|' is another branch of it, '-' ends it }
    Conditions: string;
    constructor Create(const AText: string);
    procedure PassDirective(AStart: Integer);
    function Next: TTok;
  end;
  TToks = TArray<TTok>;

constructor TLexer.Create(const AText: string);
begin
  S := AText;
  P := 1;
end;

{ a comment whose text starts at AStart: a conditional directive is noted }
procedure TLexer.PassDirective(AStart: Integer);
begin
  if (AStart > Length(S)) or (S[AStart] <> '$') then
    Exit;
  var Q := AStart + 1;
  while (Q <= Length(S)) and CharInSet(S[Q], ['A'..'Z', 'a'..'z']) do
    Inc(Q);
  match UpperCase(Copy(S, AStart + 1, Q - AStart - 1)) of
    'IF', 'IFDEF', 'IFNDEF', 'IFOPT': Conditions := Conditions + '+';
    'ELSE', 'ELSEIF', 'ELIF', 'ELIFDEF', 'ELIFNDEF', 'ELSEC': Conditions := Conditions + '|';
    'ENDIF', 'IFEND', 'ENDC': Conditions := Conditions + '-';
    _: ;
  end;
end;

function TLexer.Next: TTok;
var
  N, Q: Integer;
begin
  N := Length(S);
  { blanks and comments }
  while P <= N do
  begin
    if CharInSet(S[P], [' ', #9, #10, #13]) then
      Inc(P)
    else if S[P] = '{' then
    begin
      PassDirective(P + 1);
      Q := P + 1;
      while (Q <= N) and (S[Q] <> '}') do Inc(Q);
      P := Q + 1;
    end
    else if (S[P] = '(') and (P < N) and (S[P + 1] = '*') then
    begin
      PassDirective(P + 2);
      Q := P + 2;
      while (Q < N) and not ((S[Q] = '*') and (S[Q + 1] = ')')) do Inc(Q);
      P := Q + 2;
    end
    else if (S[P] = '/') and (P < N) and (S[P + 1] = '/') then
    begin
      while (P <= N) and not CharInSet(S[P], [#10, #13]) do Inc(P);
    end
    else
      Break;
  end;
  Result := Default(TTok);
  Result.Start := P;
  if P > N then
  begin
    Result.Kind := tkEnd;
    Result.Stop := P;
    Exit;
  end;
  if CharInSet(S[P], ['A'..'Z', 'a'..'z', '_', '&']) or (Ord(S[P]) > 127) then
  begin
    Q := P;
    if S[Q] = '&' then Inc(Q);
    while (Q <= N) and (CharInSet(S[Q], ['A'..'Z', 'a'..'z', '0'..'9', '_']) or (Ord(S[Q]) > 127)) do Inc(Q);
    Result.Kind := tkIdent;
    Result.Text := Copy(S, P, Q - P);
    if (Result.Text <> '') and (Result.Text[1] = '&') then Delete(Result.Text, 1, 1);
    Result.Up := UpperCase(Result.Text);
    P := Q;
  end
  else if S[P] = '''' then
  begin
    Q := P + 1;
    while Q <= N do
    begin
      if S[Q] = '''' then
        if (Q < N) and (S[Q + 1] = '''') then Inc(Q) else Break;
      Inc(Q);
    end;
    Result.Kind := tkString;
    Result.Text := Copy(S, P, Q - P + 1);
    P := Q + 1;
  end
  else
  begin
    Result.Kind := tkSymbol;
    Result.Text := S[P];
    if (P < N) and (Copy(S, P, 2) = ':=') then
      Result.Text := ':=';
    Inc(P, Length(Result.Text));
  end;
  Result.Stop := P;
end;

function IsSectionWord(const W: string): Boolean;
begin
  Result := (W = 'TYPE') or (W = 'CONST') or (W = 'VAR') or (W = 'THREADVAR') or (W = 'RESOURCESTRING') or
    (W = 'PROCEDURE') or (W = 'FUNCTION') or (W = 'IMPLEMENTATION') or (W = 'USES') or (W = 'PROPERTY');
end;

function UnitRank(const AUnit: string): Integer;
const
  Core: array[0..4] of string = ('SysUtils', 'Classes', 'Math', 'Types', 'StrUtils');
begin
  if (Pos('ansistrings', LowerCase(AUnit)) > 0) or SameText(AUnit, 'AnsiStrings') then
    Exit(3);
  var Name := AUnit;
  if Name.StartsWith('System.', True) then
    Delete(Name, 1, Length('System.'));
  for var Known in Core do
    if SameText(Name, Known) then
      Exit(0);
  Result := if AUnit.StartsWith('Vcl.Base.', True) then 2 else 1;
end;

procedure IndexInterface(const ASource, AUnit: string; AOut: TStrings; AMembers: TStrings);
var
  L: TLexer;
  T, Prev: TTok;
  Section: string;
  Depth, Paren: Integer;
  { inside [ ]: an attribute ([ComponentPlatforms(...)] before a class) or an index - no declaration }
  Bracket: Integer;
  AtStart, InEnum: Boolean;
  { "TFoo = class(TBase);" - a class (interface) whose head's brackets end it at once: nothing stays open }
  HeadBrackets: Boolean;
  { where the last word that opened a class, an interface, a record is }
  OpenerAt: Integer;
  { inside < > of a generic type }
  Angle: Integer;
  { a name in a class or record that may be a member's: a ":" or "," behind it says so }
  Member: string;

  procedure Add(const AName: string);
  begin
    if AName <> '' then
      AOut.Add(AName + #9 + AUnit);
  end;

begin
  L := TLexer.Create(ASource);
  try
    { to the interface }
    repeat
      T := L.Next;
    until (T.Kind = tkEnd) or (T.Up = 'INTERFACE');
    Section := '';
    Depth := 0;      // record/class/object ... end nesting
    Paren := 0;
    Bracket := 0;
    AtStart := True; // at the start of a declaration
    InEnum := False;
    HeadBrackets := False;
    OpenerAt := -1;
    Angle := 0;
    Member := '';
    Prev := T;
    while True do
    begin
      T := L.Next;
      if (T.Kind = tkEnd) or (T.Up = 'IMPLEMENTATION') then
        Break;
      if T.Kind = tkSymbol then
      begin
        if T.Text = '<' then
          Inc(Angle)
        else if (T.Text = '>') and (Angle > 0) then
          Dec(Angle)
        else if T.Text = ';' then
          Angle := 0;
        if (Member <> '') and ((T.Text = ':') or (T.Text = ',')) then
          AMembers.Add(Member);
        Member := '';
        if T.Text = '[' then
          Inc(Bracket)
        else if (T.Text = ']') and (Bracket > 0) then
          Dec(Bracket)
        else if T.Text = '(' then
        begin
          if (Paren = 0) and (Depth > 0) and (Prev.Up <> 'RECORD') and
            ((Prev.Start = OpenerAt) or (Prev.Up = 'ABSTRACT') or (Prev.Up = 'SEALED')) then
            HeadBrackets := True;
          Inc(Paren);
          { "Name = (a, b, c)": an enumeration }
          InEnum := (Depth = 0) and (Paren = 1) and (Section = 'TYPE') and (Prev.Text = '=');
        end
        else if T.Text = ')' then
        begin
          Dec(Paren);
          if Paren = 0 then InEnum := False;
        end
        else if (T.Text = ';') and (Paren = 0) then
        begin
          { "IFoo = interface;", "TFoo = class;": forward, nothing opened }
          if (Depth > 0) and ((Prev.Start = OpenerAt) or (HeadBrackets and (Prev.Text = ')'))) then
            Dec(Depth);
          HeadBrackets := False;
          if Depth = 0 then
            AtStart := True;
        end;
        Prev := T;
        Continue;
      end;
      if (T.Kind <> tkIdent) or (Bracket > 0) then
      begin
        Prev := T;
        Continue;
      end;
      { a name after the head's brackets: the class has a body after all }
      if Paren = 0 then
        HeadBrackets := False;
      if Assigned(AMembers) and (Depth > 0) and (Paren = 0) and (Angle = 0) then
        if (Prev.Up = 'PROPERTY') or (Prev.Up = 'PROCEDURE') or (Prev.Up = 'FUNCTION') then
          AMembers.Add(T.Text)
        else if Prev.Text <> ':' then
          Member := T.Text;
      if InEnum and ((Prev.Text = '(') or (Prev.Text = ',')) then
        Add(T.Text)
      else if (T.Up = 'RECORD') or (T.Up = 'CLASS') or (T.Up = 'OBJECT') or (T.Up = 'INTERFACE') or
        (T.Up = 'DISPINTERFACE') then
      begin
        { "TFoo = class", in a class too (its "end" is counted); not "class function", nor the constraint "<T: class>" }
        if ((T.Up <> 'CLASS') and (T.Up <> 'INTERFACE')) or (Prev.Text = '=') or (Prev.Up = 'PACKED') then
        begin
          Inc(Depth);
          OpenerAt := T.Start;
        end;
      end
      else if (T.Up = 'HELPER') and (Prev.Up = 'TYPE') then
        { "TStringHelper = type helper for string" }
        Inc(Depth)
      else if (T.Up = 'END') and (Depth > 0) then
        Dec(Depth)
      else if (T.Up = 'OF') and (Prev.Up = 'CLASS') and (Prev.Start = OpenerAt) and (Depth > 0) then
        Dec(Depth)   { "class of TFoo" }
      else if (Depth = 0) and (Paren = 0) then
      begin
        if IsSectionWord(T.Up) then
        begin
          if ((T.Up = 'PROCEDURE') or (T.Up = 'FUNCTION')) and not AtStart then
            { "TProc = procedure(...)": a type, not a routine }
          else if (T.Up = 'PROCEDURE') or (T.Up = 'FUNCTION') then
          begin
            { the routine's name (maybe Unit.Class.Name: the last part) }
            T := L.Next;
            if T.Kind = tkIdent then Add(T.Text);
            AtStart := False;
          end
          else
          begin
            Section := T.Up;
            AtStart := True;
          end;
        end
        else if AtStart and (Section <> '') and (Section <> 'USES') then
        begin
          Add(T.Text);
          AtStart := False;
        end;
      end;
      Prev := T;
    end;
  finally
    L.Free;
  end;
end;

{ The uses clause to edit: the one after INTERFACE (unit) or after the
  program/library header. AUsesTok is the USES token (Kind = tkEnd when
  there is none); AInsertAt the offset to make one at. }
procedure FindUses(const ASource: string; out AUsesTok, ASemicolon: TTok; out AInsertAt: Integer);
var
  L: TLexer;
  T: TTok;
  IsUnit: Boolean;
begin
  AUsesTok := Default(TTok);
  AUsesTok.Kind := tkEnd;
  ASemicolon := Default(TTok);
  AInsertAt := 0;
  L := TLexer.Create(ASource);
  try
    T := L.Next;
    IsUnit := T.Up = 'UNIT';
    if IsUnit then
      repeat
        T := L.Next;
      until (T.Kind = tkEnd) or (T.Up = 'INTERFACE')
    else
      { program/library X; }
      repeat
        T := L.Next;
      until (T.Kind = tkEnd) or (T.Text = ';');
    if T.Kind = tkEnd then
      Exit;
    AInsertAt := T.Stop - 1;
    T := L.Next;
    if T.Up <> 'USES' then
      Exit;
    AUsesTok := T;
    repeat
      T := L.Next;
    until (T.Kind = tkEnd) or (T.Text = ';');
    ASemicolon := T;
  finally
    L.Free;
  end;
end;

{ the conditions of AConditions (TLexer.Conditions) that are open from its character AFrom on; 0 as well when it leaves
  the branch it started in }
function OpenConditions(const AConditions: string; AFrom: Integer): Integer;
begin
  Result := 0;
  for var I := AFrom to Length(AConditions) do
    match AConditions[I] of
      '+': Inc(Result);
      '-':
        if Result = 0 then
          Exit
        else
          Dec(Result);
      '|':
        if Result = 0 then
          Exit;
    end;
end;

{ whether AConditions from its character AFrom on ends in the branch it started in, every condition closed }
function IsOneBranch(const AConditions: string; AFrom: Integer): Boolean;
begin
  var Depth := 0;
  for var I := AFrom to Length(AConditions) do
  begin
    if AConditions[I] = '+' then
      Inc(Depth)
    else if Depth = 0 then
      Exit(False)
    else if AConditions[I] = '-' then
      Dec(Depth);
  end;
  Result := Depth = 0;
end;

type
  { a unit of a uses clause }
  TUsesEntry = record
    Name: string;
    { 1-based, Stop exclusive; its "in 'path'" is a part of it }
    Start, Stop: Integer;
    { the comma before and behind it that is in the same branch of a condition; 0 none }
    CommaBefore, CommaAfter: Integer;
  end;

{ The units of the clause whose first word ALexer has just read. A ";" in one branch of a condition does not end the
  clause: the other branches are read as well. ALexer is left behind the last ";" }
function ReadClause(ALexer: TLexer): TArray<TUsesEntry>;
begin
  Result := nil;
  var From := Length(ALexer.Conditions) + 1;
  var Comma := 0;
  var AtComma := 0;
  var AtEntry := 0;
  var InFile := False;
  var AfterName := False;
  while True do
  begin
    var Token := ALexer.Next;
    var Passed := Length(ALexer.Conditions);
    if Token.Kind = tkEnd then
      Exit;
    if (Token.Text = ',') or (Token.Text = ';') then
    begin
      if (Token.Text = ',') and (Result <> nil) and AfterName and (Passed = AtEntry) then
        Result[High(Result)].CommaAfter := Token.Start;
      AfterName := False;
      InFile := False;
      Comma := if Token.Text = ',' then Token.Start else 0;
      AtComma := Passed;
      if Comma > 0 then
        Continue;
      { behind it only another branch goes on }
      var Stop := ALexer.P;
      var Next := ALexer.Next;
      var GoesOn := (OpenConditions(ALexer.Conditions, From) > 0) and (Next.Kind = tkIdent);
      ALexer.P := Stop;
      SetLength(ALexer.Conditions, Passed);
      if not GoesOn then
        Exit;
      Continue;
    end;
    if (Token.Kind = tkIdent) and (Token.Up = 'IN') and AfterName then
      InFile := True
    else if (Token.Text = '.') and AfterName then
      Result[High(Result)].Name := Result[High(Result)].Name + '.'
    else if (Token.Kind = tkIdent) and AfterName and Result[High(Result)].Name.EndsWith('.') then
      Result[High(Result)].Name := Result[High(Result)].Name + Token.Text
    else if Token.Kind = tkIdent then
    begin
      { a name without a comma before it starts another branch }
      var Entry := Default(TUsesEntry);
      Entry.Name := Token.Text;
      Entry.Start := Token.Start;
      if AtComma = Passed then
        Entry.CommaBefore := Comma;
      Result := Result + [Entry];
      Comma := 0;
      AfterName := True;
      InFile := False;
    end
    else if not (InFile and (Token.Kind = tkString)) then
      Continue;
    if Result <> nil then
      Result[High(Result)].Stop := Token.Stop;
    AtEntry := Passed;
  end;
end;

function UsesUnit(const ASource, AUnit: string): Boolean;
begin
  Result := False;
  var Lexer := autofree TLexer.Create(ASource);
  var Token := Lexer.Next;
  var IsPackage := Token.Up = 'PACKAGE';
  while Token.Kind <> tkEnd do
  begin
    if (Token.Up = 'USES') or (IsPackage and ((Token.Up = 'CONTAINS') or (Token.Up = 'REQUIRES'))) then
      for var Entry in ReadClause(Lexer) do
        if SameText(Entry.Name, AUnit) then
          Exit(True);
    Token := Lexer.Next;
  end;
end;

function TokensOf(const ASource: string): TToks;
begin
  Result := nil;
  var Lexer := autofree TLexer.Create(ASource);
  var Count := 0;
  repeat
    if Count = Length(Result) then
      SetLength(Result, Count * 2 + 256);
    Result[Count] := Lexer.Next;
    Inc(Count);
  until Result[Count - 1].Kind = tkEnd;
  SetLength(Result, Count);
end;

{ whether AText has one of AParts somewhere, in any case }
function HasAny(const AText: string; const AParts: TArray<string>): Boolean;
begin
  var Lower := LowerCase(AText);
  for var Part in AParts do
    if Lower.Contains(LowerCase(Part)) then
      Exit(True);
  Result := False;
end;

function RenameIdentifiers(const ASource: string; const ARenaming: TRenaming; out AMembers: TArray<string>): string;
begin
  AMembers := nil;
  var Sought: TArray<string> := nil;
  for var Name in ARenaming.Names do
    Sought := Sought + [Name.Key];
  for var Renamed in ARenaming.Units do
    Sought := Sought + [Renamed.OldName.Substring(Renamed.OldName.LastIndexOf('.') + 1)];
  if not HasAny(ASource, Sought) then
    Exit(ASource);

  var Tokens := TokensOf(ASource);
  var IsPackage := Tokens[0].Up = 'PACKAGE';
  { the unit's own name: behind "unit" }
  var OwnName := '';
  if Tokens[0].Up = 'UNIT' then
    for var I := 1 to High(Tokens) do
      if Tokens[I].Text = ';' then
        Break
      else
        OwnName := OwnName + Tokens[I].Text;

  { the units that can stand before a dot here }
  var Known: TArray<Boolean> := nil;
  var IsHome := False;
  for var Renamed in ARenaming.Units do
  begin
    IsHome := IsHome or SameText(Renamed.OldName, OwnName);
    Known := Known + [SameText(Renamed.OldName, OwnName) or UsesUnit(ASource, Renamed.OldName)];
  end;

  if not IsHome then
  begin
    var Ignored := autofree TStringList.Create;
    var Members := autofree TStringList.Create;
    IndexInterface(ASource, '', Ignored, Members);
    for var Name in ARenaming.Names do
      if Members.IndexOf(Name.Key) >= 0 then
        AMembers := AMembers + [Name.Key];
  end;

  { the units of the clauses by where they start }
  var Clauses := autofree TDictionary<Integer, TUsesEntry>.Create;
  var ClauseStop := 0;
  var NewSource := '';
  var Copied := 1;
  var Put := procedure(AStart, AStop: Integer; const AText: string)
    begin
      NewSource := NewSource + Copy(ASource, Copied, AStart - Copied) + AText;
      Copied := AStop;
    end;

  var I := 0;
  while I <= High(Tokens) do
  begin
    var Token := Tokens[I];
    if Token.Kind = tkString then
    begin
      var Bare := Copy(Token.Text, 2, Length(Token.Text) - 2);
      for var FileName in ARenaming.Files do
        if SameText(ExtractFileName(Bare), FileName.Key) then
        begin
          Put(Token.Start, Token.Stop, '''' + Copy(Bare, 1, Length(Bare) - Length(FileName.Key)) + FileName.Value + '''');
          Break;
        end;
      Inc(I);
      Continue;
    end;
    { a member behind a dot; "1..Name" is a range }
    if (Token.Kind <> tkIdent) or ((I > 0) and (Tokens[I - 1].Text = '.') and
      not ((I > 1) and (Tokens[I - 2].Text = '.') and (Tokens[I - 2].Stop = Tokens[I - 1].Start))) then
    begin
      Inc(I);
      Continue;
    end;

    if (Token.Start >= ClauseStop) and ((Token.Up = 'USES') or
      (IsPackage and ((Token.Up = 'CONTAINS') or (Token.Up = 'REQUIRES')))) then
    begin
      var Lexer := autofree TLexer.Create(ASource);
      Lexer.P := Token.Stop;
      for var Entry in ReadClause(Lexer) do
        Clauses.AddOrSetValue(Entry.Start, Entry);
      ClauseStop := Lexer.P;
      Inc(I);
      Continue;
    end;

    { the words with dots between them }
    var Last := I;
    while (Last + 2 <= High(Tokens)) and (Tokens[Last + 1].Text = '.') and (Tokens[Last + 2].Kind = tkIdent) do
      Inc(Last, 2);

    if (Token.Start < ClauseStop) or ((I = 1) and (OwnName <> '')) then
    begin
      var Whole := OwnName;
      var Entry: TUsesEntry;
      if Token.Start < ClauseStop then
        Whole := if Clauses.TryGetValue(Token.Start, Entry) then Entry.Name else '';
      for var Renamed in ARenaming.Units do
        if SameText(Renamed.OldName, Whole) and not SameStr(Renamed.OldName, Renamed.NewName) then
        begin
          Put(Token.Start, Tokens[Last].Stop, Renamed.NewName);
          Break;
        end;
      I := Last + 1;
      Continue;
    end;

    { "Unit.Name": the unit's name, and what is behind it is no member }
    var Behind := False;
    for var J := 0 to High(ARenaming.Units) do
    begin
      var Renamed := ARenaming.Units[J];
      var Parts := Renamed.OldName.Split(['.']);
      var Next := I + 2 * Length(Parts);
      if not Known[J] or (Next > Last) then
        Continue;
      var Fits := True;
      for var K := 0 to High(Parts) do
        Fits := Fits and SameText(Tokens[I + 2 * K].Text, Parts[K]);
      if Fits and not SameText(Renamed.OldName, OwnName) then
      begin
        Fits := False;
        for var Name in Renamed.Declared do
          Fits := Fits or SameText(Name, Tokens[Next].Text);
      end;
      if not Fits then
        Continue;
      if not SameStr(Renamed.OldName, Renamed.NewName) then
        Put(Token.Start, Tokens[Next - 2].Stop, Renamed.NewName);
      I := Next;
      Token := Tokens[I];
      Behind := True;
      Break;
    end;

    var IsMember := False;
    if not Behind then
      for var Name in AMembers do
        IsMember := IsMember or SameText(Name, Token.Text);
    if not IsMember then
      for var Name in ARenaming.Names do
        if SameText(Name.Key, Token.Text) then
        begin
          { a name written with & keeps it }
          Put(if ASource[Token.Start] = '&' then Token.Start + 1 else Token.Start, Token.Stop, Name.Value);
          Break;
        end;
    Inc(I);
  end;
  Result := NewSource + Copy(ASource, Copied, MaxInt);
end;

function LineBreakOf(const ASource: string): string;
begin
  Result := if ASource.Contains(#13#10) then #13#10 else if ASource.Contains(#10) then #10 else LineEnding;
end;

{ where the blanks that end at AAt (1-based, exclusive) start }
function BlanksBefore(const ASource: string; AAt: Integer): Integer;
begin
  Result := AAt;
  while (Result > 1) and CharInSet(ASource[Result - 1], [' ', #9]) do
    Dec(Result);
end;

{ whether only blanks are between the start of the line and AAt (1-based) }
function IsFirstOnLine(const ASource: string; AAt: Integer): Boolean;
begin
  var Start := BlanksBefore(ASource, AAt);
  Result := (Start = 1) or CharInSet(ASource[Start - 1], [#10, #13]);
end;

function BlanksBehind(const ASource: string; AAt: Integer): Integer;
begin
  Result := AAt;
  while (Result <= Length(ASource)) and CharInSet(ASource[Result], [' ', #9]) do
    Inc(Result);
end;

function IsLineEnd(const ASource: string; AAt: Integer): Boolean;
begin
  Result := (AAt > Length(ASource)) or CharInSet(ASource[AAt], [#10, #13]);
end;

{ The edit that takes AStart..AStop (1-based, AStop exclusive) out: with its line, and the comment that ends the line,
  when nothing else is on it; else with the blanks that would be left }
function TakeOut(const ASource: string; AStart, AStop: Integer): TTextEdit;
begin
  var Start := AStart;
  var Stop := BlanksBehind(ASource, AStop);
  if IsFirstOnLine(ASource, AStart) then
  begin
    var Line := Stop;
    if Copy(ASource, Line, 2) = '//' then
      while not IsLineEnd(ASource, Line) do
        Inc(Line)
    else if (Copy(ASource, Line, 1) = '{') and (Copy(ASource, Line + 1, 1) <> '$') then
    begin
      while not IsLineEnd(ASource, Line) and (ASource[Line] <> '}') do
        Inc(Line);
      if not IsLineEnd(ASource, Line) then
        Line := BlanksBehind(ASource, Line + 1)
      else
        Line := Stop;
    end;
    if IsLineEnd(ASource, Line) then
    begin
      Start := BlanksBefore(ASource, AStart);
      Stop := Line;
      if Copy(ASource, Stop, 1) = #13 then
        Inc(Stop);
      if Copy(ASource, Stop, 1) = #10 then
        Inc(Stop);
    end;
  end
  else if IsLineEnd(ASource, Stop) then
    Start := BlanksBefore(ASource, AStart);
  Result := Default(TTextEdit);
  Result.Start := Start - 1;
  Result.Length := Stop - Start;
end;

function AddUsesEdit(const ASource, AUnit: string; out AEdit: TTextEdit): Boolean;
var
  U, Semi: TTok;
  At: Integer;
begin
  FindUses(ASource, U, Semi, At);
  AEdit := Default(TTextEdit);
  var Break_ := LineBreakOf(ASource);
  if U.Kind <> tkEnd then
  begin
    if Semi.Kind = tkEnd then
      Exit(False);
    { where the clause starts and ends, seen from the header }
    var Lexer := autofree TLexer.Create(ASource);
    Lexer.P := At + 1;
    Lexer.Next;
    if not IsOneBranch(Lexer.Conditions, 1) then
      Exit(False);
    var From := Length(Lexer.Conditions) + 1;
    while Lexer.Next.Start < Semi.Start do;
    if IsOneBranch(Lexer.Conditions, From) then
    begin
      AEdit.Start := Semi.Start - 1;
      AEdit.Text := ', ' + AUnit;
    end
    else
    begin
      AEdit.Start := U.Stop - 1;
      AEdit.Text := if IsLineEnd(ASource, BlanksBehind(ASource, U.Stop)) then Break_ + '  ' + AUnit + ','
        else ' ' + AUnit + ',';
    end;
    Exit(True);
  end;
  if At = 0 then
    Exit(False);
  AEdit.Start := At;
  AEdit.Text := Break_ + Break_ + 'uses' + Break_ + '  ' + AUnit + ';';
  Result := True;
end;

function RemoveUsesEdit(const ASource, AUnit: string; out AEdit: TTextEdit): Boolean;
var
  U, Semi: TTok;
  At: Integer;
begin
  AEdit := Default(TTextEdit);
  FindUses(ASource, U, Semi, At);
  if (U.Kind = tkEnd) or (Semi.Kind = tkEnd) then
    Exit(False);
  var Lexer := autofree TLexer.Create(ASource);
  Lexer.P := U.Stop;
  var Entries := ReadClause(Lexer);
  var ClauseStop := Lexer.P;
  for var Entry in Entries do
  begin
    if not SameText(Entry.Name, AUnit) then
      Continue;

    if Entry.CommaAfter > 0 then
    begin
      AEdit := TakeOut(ASource, Entry.Start, Entry.CommaAfter + 1);
      { a comment between the unit and its comma }
      var Between := Trim(Copy(ASource, Entry.Stop, Entry.CommaAfter - Entry.Stop));
      if Between <> '' then
      begin
        AEdit.Start := Entry.Start - 1;
        AEdit.Length := Entry.CommaAfter + 1 - Entry.Start;
        AEdit.Text := Between + (if Between.Contains('//') then LineBreakOf(ASource) else '');
      end;
      Exit(True);
    end;

    if Entry.CommaBefore > 0 then
    begin
      AEdit.Start := Entry.CommaBefore - 1;
      AEdit.Length := Entry.Stop - Entry.CommaBefore;
      AEdit.Text := Copy(ASource, Entry.CommaBefore + 1, Entry.Start - Entry.CommaBefore - 1).TrimRight;
      if AEdit.Text <> '' then
        if (Trim(Copy(ASource, Entry.Stop, Semi.Start - Entry.Stop)) = '') and (Entry.Stop <= Semi.Start) then
        begin
          { the clause ends where the unit before ends, its comment behind the semicolon }
          AEdit.Length := Semi.Stop - Entry.CommaBefore;
          AEdit.Text := ';' + AEdit.Text + (if IsLineEnd(ASource, Semi.Stop) then '' else LineBreakOf(ASource));
        end
        else if not IsLineEnd(ASource, BlanksBehind(ASource, Entry.Stop)) then
          AEdit.Text := AEdit.Text + LineBreakOf(ASource);
      Exit(True);
    end;

    { the whole "uses X;", with the empty lines behind it }
    if (Length(Entries) = 1) and (Lexer.Conditions = '') then
    begin
      var Stop := ClauseStop;
      if IsFirstOnLine(ASource, U.Start) then
        while (Stop <= Length(ASource)) and CharInSet(ASource[Stop], [' ', #9, #10, #13]) do
          Inc(Stop);
      AEdit.Start := U.Start - 1;
      AEdit.Length := Stop - U.Start;
      Exit(True);
    end;
    { its comma is in another branch of a condition }
    Exit(False);
  end;
  Result := False;
end;

{ where "Application" of an "Application.AMember" is in ATokens from AFrom on, a unit's name before it included (ACall: of
  the member); -1 none }
function FindApplicationCall(const ATokens: TToks; const AMember: string; AFrom: Integer; out ACall: Integer): Integer;
begin
  for var I := AFrom to High(ATokens) - 2 do
    if (ATokens[I].Up = 'APPLICATION') and (ATokens[I + 1].Text = '.') and (ATokens[I + 2].Up = AMember) then
    begin
      ACall := I + 2;
      Result := I;
      while (Result > 1) and (ATokens[Result - 1].Text = '.') do
        Dec(Result, 2);
      Exit;
    end;
  ACall := -1;
  Result := -1;
end;

{ whether the statement at AIndex is the one of a then, an else, a do or a label before it }
function IsUnderCondition(const ATokens: TToks; AIndex: Integer): Boolean;
begin
  Result := False;
  if AIndex > 0 then
  begin
    var Before := ATokens[AIndex - 1];
    Result := (Before.Up = 'THEN') or (Before.Up = 'ELSE') or (Before.Up = 'DO') or (Before.Text = ':');
  end;
end;

function RemoveCreateFormEdit(const ASource, AForm: string; out AEdit: TTextEdit; out AUnderCondition: Boolean): Boolean;
begin
  AEdit := Default(TTextEdit);
  AUnderCondition := False;
  Result := False;
  var Tokens := TokensOf(ASource);
  var Call: Integer;
  var Start := FindApplicationCall(Tokens, 'CREATEFORM', 0, Call);
  while Start >= 0 do
  begin
    { (Class, Form): the last word before the bracket closes }
    var Close := Call + 1;
    while (Close < High(Tokens)) and (Tokens[Close].Text <> ')') and (Tokens[Close].Text <> ';') do
      Inc(Close);
    if (Tokens[Close].Text = ')') and SameText(Tokens[Close - 1].Text, AForm) then
    begin
      AUnderCondition := IsUnderCondition(Tokens, Start);
      if AUnderCondition or (Tokens[Close + 1].Text <> ';') then
      begin
        AEdit.Start := Tokens[Start].Start - 1;
        AEdit.Length := Tokens[Close].Stop - Tokens[Start].Start;
      end
      else
        AEdit := TakeOut(ASource, Tokens[Start].Start, Tokens[Close + 1].Stop);
      Exit(True);
    end;
    Start := FindApplicationCall(Tokens, 'CREATEFORM', Call, Call);
  end;
end;

function InsertBeforeRunEdit(const ASource, AStatement: string; out AEdit: TTextEdit): Boolean;
begin
  AEdit := Default(TTextEdit);
  var Tokens := TokensOf(ASource);
  var Call: Integer;
  var Start := FindApplicationCall(Tokens, 'RUN', 0, Call);
  Result := Start >= 0;
  if not Result then
    Exit;
  if IsUnderCondition(Tokens, Start) then
  begin
    { back to where the statement starts; a block that ended before it is passed }
    var Blocks := 0;
    while Start > 0 do
    begin
      var Before := Tokens[Start - 1];
      if Before.Up = 'END' then
        Inc(Blocks)
      else if (Before.Up = 'BEGIN') or (Before.Up = 'CASE') or (Before.Up = 'MATCH') or (Before.Up = 'TRY') then
      begin
        if Blocks = 0 then
          Break;
        Dec(Blocks);
      end
      else if (Blocks = 0) and ((Before.Text = ';') or (Before.Up = 'REPEAT') or (Before.Up = 'FINALLY') or
        (Before.Up = 'EXCEPT')) then
        Break;
      Dec(Start);
    end;
  end;
  var At := Tokens[Start].Start;
  if IsFirstOnLine(ASource, At) then
  begin
    var Line := BlanksBefore(ASource, At);
    AEdit.Start := Line - 1;
    AEdit.Text := Copy(ASource, Line, At - Line) + AStatement + LineBreakOf(ASource);
  end
  else
  begin
    AEdit.Start := At - 1;
    AEdit.Text := AStatement + ' ';
  end;
end;

function ApplyEdit(const ASource: string; const AEdit: TTextEdit): string;
begin
  Result := Copy(ASource, 1, AEdit.Start) + AEdit.Text + Copy(ASource, AEdit.Start + AEdit.Length + 1, MaxInt);
end;

type
  { as it is written; seBytes: one character a byte }
  TSourceEncoding = (seUtf8, seAnsi, seBytes);

function FileBytes(const AFile: string): TBytes;
begin
  Result := nil;
  var Stream := autofree TFileStream.Create(AFile, fmOpenRead or fmShareDenyNone);
  SetLength(Result, Stream.Size);
  if Length(Result) > 0 then
    Stream.ReadBuffer(Result[0], Length(Result));
end;

function SameBytes(const AOne, AOther: TBytes): Boolean;
begin
  Result := (Length(AOne) = Length(AOther)) and ((Length(AOne) = 0) or CompareMem(@AOne[0], @AOther[0], Length(AOne)));
end;

{ the encoding ABytes are in, and their text }
function DecodeSource(const ABytes: TBytes; out AText: string): TSourceEncoding;
begin
  if TEncodingDetector.IsValidUtf8(ABytes) then
  begin
    AText := TEncoding.UTF8.GetString(ABytes);
    Exit(seUtf8);
  end;
  try
    AText := TEncoding.ANSI.GetString(ABytes);
    if SameBytes(TEncoding.ANSI.GetBytes(AText), ABytes) then
      Exit(seAnsi);
  except
    on EEncodingError do;
  end;
  SetLength(AText, Length(ABytes));
  for var I := 0 to High(ABytes) do
    AText[I + 1] := Char(ABytes[I]);
  Result := seBytes;
end;

function HasBom(const ABytes: TBytes): Boolean;
begin
  Result := (Length(ABytes) >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF);
end;

function ReadSource(const AFile: string; out ABom: Boolean): string;
begin
  var Bytes := FileBytes(AFile);
  ABom := HasBom(Bytes);
  if ABom then
    Bytes := Copy(Bytes, 3, MaxInt);
  DecodeSource(Bytes, Result);
end;

function SourceBytes(const AFile, AText: string; ABom: Boolean): TBytes;
const
  Bom: TBytes = [$EF, $BB, $BF];
begin
  if ABom then
    Exit(Bom + TEncoding.UTF8.GetBytes(AText));
  var Encoding := seUtf8;
  if FileExists(AFile) then
  begin
    var Old := FileBytes(AFile);
    var OldText: string;
    if not HasBom(Old) then
      Encoding := DecodeSource(Old, OldText);
  end;
  match Encoding of
    seUtf8: Exit(TEncoding.UTF8.GetBytes(AText));
    seAnsi:
    begin
      try
        Result := TEncoding.ANSI.GetBytes(AText);
        if TEncoding.ANSI.GetString(Result) = AText then
          Exit;
      except
        on EEncodingError do;
      end;
    end;
    seBytes:
    begin
      SetLength(Result, Length(AText));
      var Fits := True;
      for var I := 1 to Length(AText) do
      begin
        Fits := Fits and (Ord(AText[I]) < 256);
        Result[I - 1] := Byte(Ord(AText[I]) and $FF);
      end;
      if Fits then
        Exit;
    end;
  end;
  raise Exception.Create(AFile + ' is not UTF-8, and its encoding has not all of the characters of the new text: save ' +
    'it as UTF-8 first');
end;

procedure WriteSource(const AFile, AText: string; ABom: Boolean);
begin
  var Bytes := SourceBytes(AFile, AText, ABom);
  var Stream := autofree TFileStream.Create(AFile, fmCreate);
  if Length(Bytes) > 0 then
    Stream.WriteBuffer(Bytes[0], Length(Bytes));
end;

procedure OffsetToPos(const ASource: string; AOffset: Integer; out ALine, AChar: Integer);
var
  I: Integer;
begin
  ALine := 0;
  AChar := 0;
  for I := 1 to AOffset do
    if ASource[I] = #10 then
    begin
      Inc(ALine);
      AChar := 0;
    end
    else
      Inc(AChar);
end;

end.
