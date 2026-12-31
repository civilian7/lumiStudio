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

{ The top-level names an interface section declares, as "name<TAB>unit". }
procedure IndexInterface(const ASource, AUnit: string; AOut: TStrings);

{ of the units that declare a name, the smaller is the one meant: the run-time library's core before others, a
  Vcl.Base unit after the unit that names its class for programs (Vcl.WinControls.TWinControl is another class than
  Vcl.Base.Controls'), and an AnsiStrings unit last - added for Trim, it silently loses characters }
function UnitRank(const AUnit: string): Integer;
{ The edit adding AUnit to the uses clause of the interface (a unit) or of
  the program; a uses clause is made when there is none. }
function AddUsesEdit(const ASource, AUnit: string; out AEdit: TTextEdit): Boolean;
{ The edit removing AUnit (and its comma) from a uses clause; the whole
  clause when it was the only unit. }
function RemoveUsesEdit(const ASource, AUnit: string; out AEdit: TTextEdit): Boolean;
function ApplyEdit(const ASource: string; const AEdit: TTextEdit): string;
{ The source with every identifier that ANames has replaced (names match without case; comments, strings and
  members behind a dot stay), and the file of an "in 'path'" that AFiles has }
function RenameIdentifiers(const ASource: string; const ANames, AFiles: TArray<TPair<string, string>>): string;
{ 0-based line and character of an offset }
procedure OffsetToPos(const ASource: string; AOffset: Integer; out ALine, AChar: Integer);
{ A source file exactly as it is (UTF-8; its BOM and line endings kept). }
function ReadSource(const AFile: string; out ABom: Boolean): string;
procedure WriteSource(const AFile, AText: string; ABom: Boolean);

implementation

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
    constructor Create(const AText: string);
    function Next: TTok;
  end;

constructor TLexer.Create(const AText: string);
begin
  S := AText;
  P := 1;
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
      Q := P + 1;
      while (Q <= N) and (S[Q] <> '}') do Inc(Q);
      P := Q + 1;
    end
    else if (S[P] = '(') and (P < N) and (S[P + 1] = '*') then
    begin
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

procedure IndexInterface(const ASource, AUnit: string; AOut: TStrings);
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
    Prev := T;
    while True do
    begin
      T := L.Next;
      if (T.Kind = tkEnd) or (T.Up = 'IMPLEMENTATION') then
        Break;
      if T.Kind = tkSymbol then
      begin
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

function RenameIdentifiers(const ASource: string; const ANames, AFiles: TArray<TPair<string, string>>): string;
begin
  var Lexer := TLexer.Create(ASource);
  try
    Result := '';
    var Copied := 1;
    var AfterDot := False;
    repeat
      var Token := Lexer.Next;
      var NewText := '';
      if (Token.Kind = tkIdent) and not AfterDot then
      begin
        for var Name in ANames do
          if SameText(Name.Key, Token.Text) then
            NewText := Name.Value;
      end
      else if Token.Kind = tkString then
        for var FileName in AFiles do
        begin
          var Bare := Copy(Token.Text, 2, Length(Token.Text) - 2);
          if SameText(ExtractFileName(Bare), FileName.Key) then
            NewText := '''' + Copy(Bare, 1, Length(Bare) - Length(FileName.Key)) + FileName.Value + '''';
        end;
      if NewText <> '' then
      begin
        { a name written with & keeps it }
        var Start := Token.Start;
        if (Token.Kind = tkIdent) and (ASource[Start] = '&') then
          Inc(Start);
        Result := Result + Copy(ASource, Copied, Start - Copied) + NewText;
        Copied := Token.Stop;
      end;
      AfterDot := Token.Text = '.';
      if Token.Kind = tkEnd then
        Break;
    until False;
    Result := Result + Copy(ASource, Copied, MaxInt);
  finally
    Lexer.Free;
  end;
end;

function AddUsesEdit(const ASource, AUnit: string; out AEdit: TTextEdit): Boolean;
var
  U, Semi: TTok;
  At: Integer;
begin
  FindUses(ASource, U, Semi, At);
  AEdit := Default(TTextEdit);
  if U.Kind <> tkEnd then
  begin
    if Semi.Kind = tkEnd then
      Exit(False);
    AEdit.Start := Semi.Start - 1;
    AEdit.Text := ', ' + AUnit;
    Exit(True);
  end;
  if At = 0 then
    Exit(False);
  AEdit.Start := At;
  AEdit.Text := LineEnding + LineEnding + 'uses' + LineEnding + '  ' + AUnit + ';';
  Result := True;
end;

function RemoveUsesEdit(const ASource, AUnit: string; out AEdit: TTextEdit): Boolean;
var
  L: TLexer;
  T, NameStart, Last, Prev: TTok;
  Names: array of TTok;   // first token of each entry
  Ends: array of Integer; // offset after each entry's last token
  I, Count, Hit: Integer;
  Entry: string;
  U, Semi: TTok;
  At: Integer;
begin
  AEdit := Default(TTextEdit);
  FindUses(ASource, U, Semi, At);
  if (U.Kind = tkEnd) or (Semi.Kind = tkEnd) then
    Exit(False);
  { the entries: dotted names, separated by commas }
  L := TLexer.Create(ASource);
  try
    L.P := U.Stop;
    Names := nil;
    Ends := nil;
    Entry := '';
    Hit := -1;
    NameStart := Default(TTok);
    Last := Default(TTok);
    repeat
      T := L.Next;
      if (T.Text = ',') or (T.Text = ';') then
      begin
        SetLength(Names, Length(Names) + 1);
        Names[High(Names)] := NameStart;
        SetLength(Ends, Length(Ends) + 1);
        Ends[High(Ends)] := Last.Stop - 1;
        if SameText(Entry, AUnit) then Hit := High(Names);
        Entry := '';
        NameStart := Default(TTok);
      end
      else if T.Kind in [tkIdent, tkSymbol] then
      begin
        if Entry = '' then NameStart := T;
        { "Name in 'path'": the name is what is before "in" }
        if (T.Kind = tkIdent) and (T.Up = 'IN') and (Entry <> '') then
        else if T.Kind = tkIdent then Entry := Entry + T.Text
        else if T.Text = '.' then Entry := Entry + '.';
        Last := T;
      end
      else if T.Kind = tkString then
        Last := T;
    until (T.Kind = tkEnd) or (T.Text = ';');
  finally
    L.Free;
  end;
  Count := Length(Names);
  if Hit < 0 then
    Exit(False);
  if Count = 1 then
  begin
    { the whole "uses X;" }
    AEdit.Start := U.Start - 1;
    AEdit.Length := Semi.Stop - U.Start;
    Exit(True);
  end;
  if Hit < Count - 1 then
  begin
    { "X, " up to the next entry }
    AEdit.Start := Names[Hit].Start - 1;
    AEdit.Length := Names[Hit + 1].Start - Names[Hit].Start;
  end
  else
  begin
    { the last one: ", X" from the end of the previous entry }
    AEdit.Start := Ends[Hit - 1];
    AEdit.Length := Ends[Hit] - Ends[Hit - 1];
  end;
  Result := True;
end;

function ApplyEdit(const ASource: string; const AEdit: TTextEdit): string;
begin
  Result := Copy(ASource, 1, AEdit.Start) + AEdit.Text + Copy(ASource, AEdit.Start + AEdit.Length + 1, MaxInt);
end;

function ReadSource(const AFile: string; out ABom: Boolean): string;
var
  B: TBytes;
  S: TFileStream;
begin
  S := TFileStream.Create(AFile, fmOpenRead or fmShareDenyNone);
  try
    SetLength(B, S.Size);
    if Length(B) > 0 then
      S.ReadBuffer(B[0], Length(B));
  finally
    S.Free;
  end;
  ABom := (Length(B) >= 3) and (B[0] = $EF) and (B[1] = $BB) and (B[2] = $BF);
  if ABom then
    Result := TEncoding.UTF8.GetString(B, 3, Length(B) - 3)
  else
    Result := TEncoding.UTF8.GetString(B);
end;

procedure WriteSource(const AFile, AText: string; ABom: Boolean);
var
  B: TBytes;
  S: TFileStream;
const
  Bom: array[0..2] of Byte = ($EF, $BB, $BF);
begin
  B := TEncoding.UTF8.GetBytes(AText);
  S := TFileStream.Create(AFile, fmCreate);
  try
    if ABom then
      S.WriteBuffer(Bom[0], 3);
    if Length(B) > 0 then
      S.WriteBuffer(B[0], Length(B));
  finally
    S.Free;
  end;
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
