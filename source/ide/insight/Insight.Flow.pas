unit Insight.Flow;

{ A routine's flowchart and the flow of its data. The routine's text becomes a tree of statements (an action, an
  if, a loop, a case, a try, a jump: exit, break, continue, raise), each with the names of its parameters and
  locals it reads and writes; the definitions reaching every read are worked out over the tree (a structured
  program: sequences, branches and loops need no general graph). Pure: text in, a tree out; the drawing is
  IdeFlowView's and Mermaid's text (FlowSource) is for tools. Not covered: what an expression does inside, what a
  called routine does with a var parameter (only the few of the RTL that write their first argument), pointers,
  properties and a with's names - a name read or written that way is not seen. }

interface

uses
  SysUtils, Classes, Math, System.Generics.Collections, Insight.Lexer;

type
  TFlowKind = (fkAction, fkIf, fkWhile, fkRepeat, fkFor, fkCase, fkTry, fkWith, fkJump);

  { the definitions of a name that reach a read: node ids; FlowEntry is the value the routine starts with }
  TFlowReach = record
    Name: string;
    Defs: TArray<Integer>;
  end;

const
  FlowEntry = 0;

type
  TFlowNode = class;

  { a branch: if's then and else, a loop's body, a case's arm, a try's body, except or finally }
  TFlowBlock = class
  public
    { what the branch is called on the chart: the case's label, 'else', 'except' }
    Caption: string;
    Items: TObjectList<TFlowNode>;
    constructor Create(const ACaption: string);
    destructor Destroy; override;
  end;

  TFlowNode = class
  public
    Id: Integer;
    Kind: TFlowKind;
    { the statement's words, shortened; a loop's or branch's condition }
    Text: string;
    Line: Integer;
    { exit, break, continue, raise, goto }
    JumpWord: string;
    Reads, Writes: TArray<string>;
    Reaching: TArray<TFlowReach>;
    Blocks: TObjectList<TFlowBlock>;
    constructor Create(AKind: TFlowKind; const AText: string; ALine: Integer);
    destructor Destroy; override;
    function ReadsName(const AName: string): Boolean;
    function WritesName(const AName: string): Boolean;
  end;

  TFlowChart = class
  public
    RoutineName: string;
    Line, EndLine: Integer;
    Root: TFlowBlock;
    { the parameters and locals the data flow follows, with Result }
    Variables: TArray<string>;
    Nodes: TObjectList<TFlowNode>;
    { nodes by id (0 is the routine's start) }
    Failed: string;
    constructor Create;
    destructor Destroy; override;
    function NodeById(AId: Integer): TFlowNode;
  end;

{ the chart of the routine in lines AFirst..ALast (from 1) of ALines; Failed is set when no body is found }
function ParseFlow(const ALines: TArray<string>; AFirst, ALast: Integer; const AName: string): TFlowChart;

{ the chart of the routine whose body holds line ALine (from 1; the narrowest of nested ones); Failed is 'no routine'
  when none does }
function ParseFlowAt(const ALines: TArray<string>; ALine: Integer): TFlowChart;

{ Mermaid's words for the chart (flowchart TD); AVariable <> '' adds the data's edges for that name }
function FlowSource(AChart: TFlowChart; const AVariable: string = ''): string;

implementation

uses
  Insight.Outline;

{ ---- the tree ---- }

constructor TFlowBlock.Create(const ACaption: string);
begin
  inherited Create;
  Caption := ACaption;
  Items := TObjectList<TFlowNode>.Create(True);
end;

destructor TFlowBlock.Destroy;
begin
  Items.Free;
  inherited;
end;

constructor TFlowNode.Create(AKind: TFlowKind; const AText: string; ALine: Integer);
begin
  inherited Create;
  Kind := AKind;
  Text := AText;
  Line := ALine;
  Blocks := TObjectList<TFlowBlock>.Create(True);
end;

destructor TFlowNode.Destroy;
begin
  Blocks.Free;
  inherited;
end;

function TFlowNode.ReadsName(const AName: string): Boolean;
begin
  Result := False;
  for var Name in Reads do
    if SameText(Name, AName) then
      Exit(True);
end;

function TFlowNode.WritesName(const AName: string): Boolean;
begin
  Result := False;
  for var Name in Writes do
    if SameText(Name, AName) then
      Exit(True);
end;

constructor TFlowChart.Create;
begin
  inherited Create;
  Root := TFlowBlock.Create('');
  Nodes := TObjectList<TFlowNode>.Create(False);
end;

destructor TFlowChart.Destroy;
begin
  Nodes.Free;
  Root.Free;
  inherited;
end;

function TFlowChart.NodeById(AId: Integer): TFlowNode;
begin
  Result := nil;
  for var Node in Nodes do
    if Node.Id = AId then
      Exit(Node);
end;

{ ---- the parser ---- }

type
  TFlowParser = class
  private
    FTokens: TArray<TToken>;
    FPos: Integer;
    FStop: Integer;
    FChart: TFlowChart;
    FNames: TStringList;
    function Peek: TToken;
    function AtWord(const AWord: string): Boolean;
    function AtEnd: Boolean;
    function AtTerminator: Boolean;
    procedure SkipDirectives;
    function Make(AKind: TFlowKind; const AText: string; ALine: Integer): TFlowNode;
    procedure Names(const ATokens: TArray<TToken>; AFrom, ATo: Integer; out AReads, AWrites: TArray<string>);
    function Joined(AFrom, ATo: Integer): string;
    function UntilWord(const AWord: string): Integer;
    procedure ParseList(ABlock: TFlowBlock);
    procedure ParseStatement(ABlock: TFlowBlock);
    procedure ParseSimple(ABlock: TFlowBlock; AKind: TFlowKind = fkAction; const AJump: string = '');
    function ParseBranch(const ACaption: string): TFlowBlock;
    procedure SkipBlock;
  public
    constructor Create(AChart: TFlowChart; const ATokens: TArray<TToken>; ANames: TStringList);
    procedure ParseBody(AStart: Integer);
    function BodyStart: Integer;
  end;

const
  WriteFirstArgument: array[0..14] of string = ('inc', 'dec', 'setlength', 'delete', 'insert', 'include',
    'exclude', 'fillchar', 'move', 'read', 'readln', 'str', 'val', 'new', 'getmem');

constructor TFlowParser.Create(AChart: TFlowChart; const ATokens: TArray<TToken>; ANames: TStringList);
begin
  inherited Create;
  FChart := AChart;
  FTokens := ATokens;
  FNames := ANames;
end;

function TFlowParser.Peek: TToken;
begin
  Result := if FPos <= High(FTokens) then FTokens[FPos] else FTokens[High(FTokens)];
end;

function TFlowParser.AtWord(const AWord: string): Boolean;
begin
  Result := (FPos <= High(FTokens)) and (FTokens[FPos].Kind in [tkIdentifier, tkSymbol]) and FTokens[FPos].IsWord(AWord);
end;

function TFlowParser.AtEnd: Boolean;
begin
  Result := (FPos >= FStop) or (FPos > High(FTokens)) or (FTokens[FPos].Kind = tkEnd);
end;

{ a word a statement list ends at }
function TFlowParser.AtTerminator: Boolean;
begin
  Result := AtEnd or AtWord('end') or AtWord('until') or AtWord('except') or AtWord('finally') or AtWord('else');
end;

procedure TFlowParser.SkipDirectives;
begin
  while (FPos <= High(FTokens)) and (FTokens[FPos].Kind = tkDirective) do
    Inc(FPos);
end;

function TFlowParser.Make(AKind: TFlowKind; const AText: string; ALine: Integer): TFlowNode;
begin
  Result := TFlowNode.Create(AKind, AText, ALine);
  Result.Id := FChart.Nodes.Count + 1;
  FChart.Nodes.Add(Result);
end;

{ the words of tokens AFrom..ATo, shortened }
function TFlowParser.Joined(AFrom, ATo: Integer): string;
begin
  Result := '';
  for var Index := AFrom to Min(ATo, High(FTokens)) do
  begin
    var Token := FTokens[Index];
    if Token.Kind = tkEnd then
      Break;
    var Word := Token.Text;
    if Result = '' then
      Result := Word
    else if CharInSet(Result[Length(Result)], ['(', '[', '.', '@', '^']) or (Word = ')') or (Word = ']') or (Word = ',') or
      (Word = '.') or (Word = ';') or (Word = '(') or (Word = '[') or (Word = '^') then
      Result := Result + Word
    else
      Result := Result + ' ' + Word;
    if Length(Result) > 90 then
    begin
      Result := Copy(Result, 1, 88) + '…';
      Break;
    end;
  end;
end;

{ the index of the word at the statement's own level (outside brackets) from here, or -1 at a terminator }
function TFlowParser.UntilWord(const AWord: string): Integer;
begin
  Result := -1;
  var Depth := 0;
  var Index := FPos;
  while (Index < FStop) and (Index <= High(FTokens)) and (FTokens[Index].Kind <> tkEnd) do
  begin
    var Token := FTokens[Index];
    if (Token.Kind = tkSymbol) and ((Token.Text = '(') or (Token.Text = '[')) then
      Inc(Depth)
    else if (Token.Kind = tkSymbol) and ((Token.Text = ')') or (Token.Text = ']')) then
      Dec(Depth)
    else if (Depth <= 0) and Token.IsWord(AWord) then
      Exit(Index);
    Inc(Index);
  end;
end;

{ the names of the routine's variables read and written by tokens AFrom..ATo - the root of the left of := written (read
  too when it is indexed, dotted or the operator is +=), what else is read; the first argument of the RTL's few
  writers written and read }
procedure TFlowParser.Names(const ATokens: TArray<TToken>; AFrom, ATo: Integer; out AReads, AWrites: TArray<string>);
var
  Reads, Writes: TStringList;

  procedure Note(AList: TStringList; const AName: string);
  begin
    if (FNames.IndexOf(AName) >= 0) and (AList.IndexOf(AName) < 0) then
      AList.Add(AName);
  end;

  function QualifiedAfter(AIndex: Integer): Boolean;
  begin
    Result := (AIndex > AFrom) and (ATokens[AIndex - 1].Kind = tkSymbol) and (ATokens[AIndex - 1].Text = '.');
  end;

begin
  Reads := TStringList.Create;
  Writes := TStringList.Create;
  try
    ATo := Min(ATo, High(ATokens));
    var Assign := -1;
    var Depth := 0;
    for var Index := AFrom to ATo do
    begin
      var Token := ATokens[Index];
      if Token.Kind <> tkSymbol then
        Continue;
      if (Token.Text = '(') or (Token.Text = '[') then
        Inc(Depth)
      else if (Token.Text = ')') or (Token.Text = ']') then
        Dec(Depth)
      else if (Depth = 0) and ((Token.Text = ':=') or (Token.Text = '+=') or (Token.Text = '-=') or
        (Token.Text = '*=') or (Token.Text = '/=')) then
      begin
        Assign := Index;
        Break;
      end;
    end;
    var RootSeen := False;
    var WriterAt := -1;
    for var Index := AFrom to ATo do
    begin
      var Token := ATokens[Index];
      { the values in an interpolated string are read }
      if (Token.Kind = tkString) and Token.Text.StartsWith('$') then
      begin
        var Parts := Tokenize(Token.Text, True);
        for var Part := 1 to High(Parts) do
          if (Parts[Part].Kind = tkIdentifier) and not Parts[Part - 1].IsWord('.') then
            Note(Reads, Parts[Part].Text);
        Continue;
      end;
      if (Token.Kind <> tkIdentifier) or QualifiedAfter(Index) then
        Continue;
      if (Assign >= 0) and (Index < Assign) then
      begin
        if Token.IsWord('var') or Token.IsWord('const') then
          Continue;
        if not RootSeen then
        begin
          RootSeen := True;
          Note(Writes, Token.Text);
          { x.f := , x[i] := , x += : x is read too }
          if (Index + 1 < Assign) or (ATokens[Assign].Text <> ':=') then
            Note(Reads, Token.Text);
        end
        else
          Note(Reads, Token.Text);
      end
      else if (Assign < 0) and (Index = AFrom) then
      begin
        for var Word in WriteFirstArgument do
          if Word = Token.Lower then
            WriterAt := Index;
        if WriterAt < 0 then
          Note(Reads, Token.Text);
      end
      else if (WriterAt >= 0) and (Index > WriterAt) then
      begin
        Note(Writes, Token.Text);
        Note(Reads, Token.Text);
        WriterAt := -2;
      end
      else
        Note(Reads, Token.Text);
    end;
    AReads := Reads.ToStringArray;
    AWrites := Writes.ToStringArray;
  finally
    Reads.Free;
    Writes.Free;
  end;
end;

{ from a begin to its end, whatever is between, the position after the end }
procedure TFlowParser.SkipBlock;
begin
  var Depth := 0;
  while not AtEnd do
  begin
    var Token := Peek;
    if Token.Kind = tkIdentifier then
    begin
      if (Token.IsWord('begin') or TryHasEnd(FTokens, FPos) or Token.IsWord('asm') or RecordHasBody(FTokens, FPos)) or
        (Depth > 0) and ChoiceHasEnd(FTokens, FPos) then
        Inc(Depth)
      else if Token.IsWord('end') then
      begin
        Dec(Depth);
        if Depth <= 0 then
        begin
          Inc(FPos);
          Exit;
        end;
      end;
    end;
    Inc(FPos);
  end;
end;

{ the routine's own begin: past its heading and declarations (a nested routine's body skipped) }
function TFlowParser.BodyStart: Integer;
begin
  Result := -1;
  FPos := 0;
  FStop := Length(FTokens);
  { the heading ends at its first ; outside the parameters }
  var Depth := 0;
  while not AtEnd do
  begin
    var Token := Peek;
    if (Token.Kind = tkSymbol) and (Token.Text = '(') then
      Inc(Depth)
    else if (Token.Kind = tkSymbol) and (Token.Text = ')') then
      Dec(Depth)
    else if (Token.Kind = tkSymbol) and (Token.Text = ';') and (Depth = 0) then
    begin
      Inc(FPos);
      Break;
    end
    { "function F: T => Value;" }
    else if (Depth = 0) and Token.IsWord('=>') then
      Exit(FPos);
    Inc(FPos);
  end;
  while not AtEnd do
  begin
    var Token := Peek;
    if Token.IsWord('begin') then
      Exit(FPos);
    if Token.IsWord('procedure') or Token.IsWord('function') or Token.IsWord('constructor') or
      Token.IsWord('destructor') or Token.IsWord('operator') then
    begin
      { a nested routine: its heading, its declarations, its body }
      while not AtEnd and not AtWord('begin') and not (AtWord('=>') and IsBodyArrow(FTokens, FPos)) do
        Inc(FPos);
      if AtWord('=>') then
        FPos := LambdaEnd(FTokens, FPos) + 1
      else
        SkipBlock;
      Continue;
    end;
    Inc(FPos);
  end;
end;

function TFlowParser.ParseBranch(const ACaption: string): TFlowBlock;
begin
  Result := TFlowBlock.Create(ACaption);
  ParseStatement(Result);
end;

{ a statement of the plain kind: up to its ; (or the terminator), a begin..end or try inside (an anonymous
  routine) read through }
procedure TFlowParser.ParseSimple(ABlock: TFlowBlock; AKind: TFlowKind; const AJump: string);
begin
  var StartAt := FPos;
  var Depth := 0;
  var Nest := 0;
  { the try expressions whose except follows }
  var Tries := 0;
  while not AtEnd do
  begin
    var Token := Peek;
    if (Token.Kind = tkSymbol) and ((Token.Text = '(') or (Token.Text = '[')) then
      Inc(Depth)
    else if (Token.Kind = tkSymbol) and ((Token.Text = ')') or (Token.Text = ']')) then
      Dec(Depth)
    else if Token.Kind = tkIdentifier then
    begin
      if Token.IsWord('begin') or TryHasEnd(FTokens, FPos) or Token.IsWord('asm') or ChoiceHasEnd(FTokens, FPos) then
        Inc(Nest)
      else if Token.IsWord('end') then
      begin
        if Nest = 0 then
          Break;
        Dec(Nest);
      end
      else if Token.IsWord('try') then
        Inc(Tries)
      else if Token.IsWord('except') and (Nest = 0) and (Tries > 0) then
        Dec(Tries)
      else if (Nest = 0) and (Depth <= 0) and (Token.IsWord('else') or Token.IsWord('until') or Token.IsWord('except') or
        Token.IsWord('finally')) then
        Break;
    end
    else if (Token.Kind = tkSymbol) and (Token.Text = ';') and (Nest = 0) and (Depth <= 0) then
      Break;
    Inc(FPos);
  end;
  if FPos = StartAt then
    Exit;
  var Last := FPos - 1;
  var Node := Make(AKind, Joined(StartAt, Last), FTokens[StartAt].Line);
  Node.JumpWord := AJump;
  var Reads, Writes: TArray<string>;
  Names(FTokens, StartAt, Last, Reads, Writes);
  Node.Reads := Reads;
  Node.Writes := Writes;
  ABlock.Items.Add(Node);
end;

procedure TFlowParser.ParseStatement(ABlock: TFlowBlock);
begin
  SkipDirectives;
  if AtEnd then
    Exit;
  var Token := Peek;
  if (Token.Kind = tkSymbol) and (Token.Text = ';') then
  begin
    Inc(FPos);
    Exit;
  end;
  if Token.IsWord('begin') then
  begin
    Inc(FPos);
    ParseList(ABlock);
    if AtWord('end') then
      Inc(FPos);
    Exit;
  end;
  if Token.IsWord('if') then
  begin
    var Node := Make(fkIf, '', Token.Line);
    Inc(FPos);
    var ThenAt := UntilWord('then');
    var CondTo := if ThenAt > 0 then ThenAt - 1 else FPos;
    Node.Text := Joined(FPos, CondTo);
    var Reads, Writes: TArray<string>;
    Names(FTokens, FPos, CondTo, Reads, Writes);
    Node.Reads := Reads;
    if ThenAt > 0 then
      FPos := ThenAt + 1;
    Node.Blocks.Add(ParseBranch(''));
    if AtWord('else') then
    begin
      Inc(FPos);
      Node.Blocks.Add(ParseBranch(''));
    end;
    ABlock.Items.Add(Node);
    Exit;
  end;
  if Token.IsWord('while') or Token.IsWord('for') then
  begin
    var IsFor := Token.IsWord('for');
    var Node := Make(if IsFor then fkFor else fkWhile, '', Token.Line);
    Inc(FPos);
    var DoAt := UntilWord('do');
    var HeadTo := if DoAt > 0 then DoAt - 1 else FPos;
    Node.Text := (if IsFor then 'for ' else 'while ') + Joined(FPos, HeadTo);
    var Reads, Writes: TArray<string>;
    if IsFor then
    begin
      { for I := A to B / for X in Items: the variable is written, the rest read }
      var VarAt := FPos;
      if (VarAt <= High(FTokens)) and FTokens[VarAt].IsWord('var') then
        Inc(VarAt);
      if (VarAt <= High(FTokens)) and (FTokens[VarAt].Kind = tkIdentifier) then
      begin
        if FNames.IndexOf(FTokens[VarAt].Text) < 0 then
          FNames.Add(FTokens[VarAt].Text);
        Node.Writes := [FTokens[VarAt].Text];
      end;
      Names(FTokens, VarAt + 1, HeadTo, Reads, Writes);
    end
    else
      Names(FTokens, FPos, HeadTo, Reads, Writes);
    Node.Reads := Reads;
    if DoAt > 0 then
      FPos := DoAt + 1;
    Node.Blocks.Add(ParseBranch(''));
    ABlock.Items.Add(Node);
    Exit;
  end;
  if Token.IsWord('repeat') then
  begin
    var Node := Make(fkRepeat, '', Token.Line);
    Inc(FPos);
    var Body := TFlowBlock.Create('');
    ParseList(Body);
    Node.Blocks.Add(Body);
    if AtWord('until') then
    begin
      Inc(FPos);
      var CondAt := FPos;
      while not AtEnd and not (AtWord(';') or AtWord('end') or AtWord('else') or AtWord('until')) do
        Inc(FPos);
      Node.Text := Joined(CondAt, FPos - 1);
      var Reads, Writes: TArray<string>;
      Names(FTokens, CondAt, FPos - 1, Reads, Writes);
      Node.Reads := Reads;
    end;
    ABlock.Items.Add(Node);
    Exit;
  end;
  if Token.IsWord('case') then
  begin
    var Node := Make(fkCase, '', Token.Line);
    Inc(FPos);
    var OfAt := UntilWord('of');
    var HeadTo := if OfAt > 0 then OfAt - 1 else FPos;
    Node.Text := Joined(FPos, HeadTo);
    var Reads, Writes: TArray<string>;
    Names(FTokens, FPos, HeadTo, Reads, Writes);
    Node.Reads := Reads;
    if OfAt > 0 then
      FPos := OfAt + 1;
    while not AtEnd and not AtWord('end') do
    begin
      SkipDirectives;
      if AtWord('else') then
      begin
        Inc(FPos);
        var Arm := TFlowBlock.Create('else');
        ParseList(Arm);
        Node.Blocks.Add(Arm);
        Break;
      end;
      { the arm's labels up to the : at its level }
      var LabelAt := FPos;
      var Depth := 0;
      while not AtEnd do
      begin
        var Part := Peek;
        if (Part.Kind = tkSymbol) and ((Part.Text = '(') or (Part.Text = '[')) then
          Inc(Depth)
        else if (Part.Kind = tkSymbol) and ((Part.Text = ')') or (Part.Text = ']')) then
          Dec(Depth)
        else if (Part.Kind = tkSymbol) and (Part.Text = ':') and (Depth = 0) then
          Break;
        Inc(FPos);
      end;
      var Arm := TFlowBlock.Create(Joined(LabelAt, FPos - 1));
      if AtWord(':') then
        Inc(FPos);
      var Before := FPos;
      ParseStatement(Arm);
      if AtWord(';') then
        Inc(FPos);
      Node.Blocks.Add(Arm);
      if FPos = Before then
        Inc(FPos);
    end;
    if AtWord('end') then
      Inc(FPos);
    ABlock.Items.Add(Node);
    Exit;
  end;
  if Token.IsWord('try') then
  begin
    var Node := Make(fkTry, 'try', Token.Line);
    Inc(FPos);
    var Body := TFlowBlock.Create('try');
    ParseList(Body);
    Node.Blocks.Add(Body);
    if AtWord('except') or AtWord('finally') then
    begin
      var Handler := TFlowBlock.Create(Peek.Lower);
      Inc(FPos);
      while not AtEnd and not AtWord('end') do
      begin
        SkipDirectives;
        if AtWord('on') then
        begin
          var OnNode := Make(fkIf, '', Peek.Line);
          var OnAt := FPos;
          var DoAt := UntilWord('do');
          OnNode.Text := Joined(OnAt, if DoAt > 0 then DoAt - 1 else FPos);
          if DoAt > 0 then
            FPos := DoAt + 1;
          OnNode.Blocks.Add(ParseBranch(''));
          Handler.Items.Add(OnNode);
          if AtWord(';') then
            Inc(FPos);
        end
        else if AtWord('else') then
        begin
          Inc(FPos);
          ParseList(Handler);
        end
        else
        begin
          var Before := FPos;
          ParseStatement(Handler);
          if AtWord(';') then
            Inc(FPos);
          if FPos = Before then
            Inc(FPos);
        end;
      end;
      Node.Blocks.Add(Handler);
    end;
    if AtWord('end') then
      Inc(FPos);
    ABlock.Items.Add(Node);
    Exit;
  end;
  if Token.IsWord('with') then
  begin
    var Node := Make(fkWith, '', Token.Line);
    Inc(FPos);
    var DoAt := UntilWord('do');
    Node.Text := 'with ' + Joined(FPos, if DoAt > 0 then DoAt - 1 else FPos);
    var Reads, Writes: TArray<string>;
    Names(FTokens, FPos, if DoAt > 0 then DoAt - 1 else FPos, Reads, Writes);
    Node.Reads := Reads;
    if DoAt > 0 then
      FPos := DoAt + 1;
    Node.Blocks.Add(ParseBranch(''));
    ABlock.Items.Add(Node);
    Exit;
  end;
  if Token.IsWord('asm') then
  begin
    var Node := Make(fkAction, 'asm', Token.Line);
    SkipBlock;
    ABlock.Items.Add(Node);
    Exit;
  end;
  if Token.IsWord('exit') or Token.IsWord('break') or Token.IsWord('continue') or Token.IsWord('raise') or
    Token.IsWord('goto') then
  begin
    ParseSimple(ABlock, fkJump, Token.Lower);
    Exit;
  end;
  if (Token.IsWord('var') or Token.IsWord('const')) and (FPos + 1 <= High(FTokens)) and
    (FTokens[FPos + 1].Kind = tkIdentifier) then
    { an inline declaration: its name becomes one the flow follows }
    if FNames.IndexOf(FTokens[FPos + 1].Text) < 0 then
      FNames.Add(FTokens[FPos + 1].Text);
  var Before := FPos;
  ParseSimple(ABlock);
  if FPos = Before then
    Inc(FPos);
end;

{ statements up to a terminator; the ; between them eaten }
procedure TFlowParser.ParseList(ABlock: TFlowBlock);
begin
  while not AtTerminator do
  begin
    var Before := FPos;
    ParseStatement(ABlock);
    if AtWord(';') then
      Inc(FPos);
    if FPos = Before then
      Inc(FPos);
  end;
end;

procedure TFlowParser.ParseBody(AStart: Integer);
begin
  FPos := AStart + 1;
  FStop := Length(FTokens);
  ParseList(FChart.Root);
end;

{ ---- the data's flow: the definitions of each name reaching each read ---- }

function HasDefinition(const ADefs: TArray<Integer>; ADef: Integer): Boolean;
begin
  Result := False;
  for var Item in ADefs do
    if Item = ADef then
      Exit(True);
end;

type
  TFlowState = class
  public
    Dead: Boolean;
    Defs: TDictionary<string, TArray<Integer>>;
    constructor Create;
    destructor Destroy; override;
    function Clone: TFlowState;
    procedure CopyFrom(AOther: TFlowState);
    { the definitions of both: a name's list the union }
    procedure Join(AOther: TFlowState);
  end;

constructor TFlowState.Create;
begin
  inherited Create;
  Defs := TDictionary<string, TArray<Integer>>.Create;
end;

destructor TFlowState.Destroy;
begin
  Defs.Free;
  inherited;
end;

function TFlowState.Clone: TFlowState;
begin
  Result := TFlowState.Create;
  Result.CopyFrom(Self);
end;

procedure TFlowState.CopyFrom(AOther: TFlowState);
begin
  Dead := AOther.Dead;
  Defs.Clear;
  for var Pair in AOther.Defs do
    Defs.Add(Pair.Key, Copy(Pair.Value));
end;

procedure TFlowState.Join(AOther: TFlowState);
begin
  if AOther.Dead then
    Exit;
  if Dead then
  begin
    CopyFrom(AOther);
    Exit;
  end;
  for var Pair in AOther.Defs do
  begin
    var Mine: TArray<Integer>;
    if not Defs.TryGetValue(Pair.Key, Mine) then
      Defs.Add(Pair.Key, Copy(Pair.Value))
    else
    begin
      var Union := Mine;
      for var Def in Pair.Value do
        if not HasDefinition(Union, Def) then
          Union := Union + [Def];
      Defs[Pair.Key] := Union;
    end;
  end;
end;

type
  TFlowAnalyzer = class
  private
    FPool: TObjectList<TFlowState>;
    FBreaks: TObjectList<TList<TFlowState>>;
    function Fresh(AFrom: TFlowState): TFlowState;
    procedure RecordReads(ANode: TFlowNode; AState: TFlowState);
    procedure Write(ANode: TFlowNode; AState: TFlowState);
    procedure WalkBlock(ABlock: TFlowBlock; AState: TFlowState);
    procedure WalkNode(ANode: TFlowNode; AState: TFlowState);
    procedure WalkLoop(ANode: TFlowNode; AState: TFlowState);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Run(AChart: TFlowChart);
  end;

constructor TFlowAnalyzer.Create;
begin
  inherited Create;
  FPool := TObjectList<TFlowState>.Create(True);
  FBreaks := TObjectList<TList<TFlowState>>.Create(True);
end;

destructor TFlowAnalyzer.Destroy;
begin
  FBreaks.Free;
  FPool.Free;
  inherited;
end;

{ a state of the pool (a copy of AFrom, or a new empty one) }
function TFlowAnalyzer.Fresh(AFrom: TFlowState): TFlowState;
begin
  Result := TFlowState.Create;
  if AFrom <> nil then
    Result.CopyFrom(AFrom);
  FPool.Add(Result);
end;

procedure TFlowAnalyzer.RecordReads(ANode: TFlowNode; AState: TFlowState);
begin
  ANode.Reaching := nil;
  for var Name in ANode.Reads do
  begin
    var Reach: TFlowReach;
    Reach.Name := Name;
    if not AState.Defs.TryGetValue(LowerCase(Name), Reach.Defs) then
      Reach.Defs := nil;
    ANode.Reaching := ANode.Reaching + [Reach];
  end;
end;

procedure TFlowAnalyzer.Write(ANode: TFlowNode; AState: TFlowState);
begin
  for var Name in ANode.Writes do
    AState.Defs.AddOrSetValue(LowerCase(Name), [ANode.Id]);
end;

procedure TFlowAnalyzer.WalkBlock(ABlock: TFlowBlock; AState: TFlowState);
begin
  for var Node in ABlock.Items do
    WalkNode(Node, AState);
end;

{ while, for, repeat: the body twice, the second time from what the first brings back to the top }
procedure TFlowAnalyzer.WalkLoop(ANode: TFlowNode; AState: TFlowState);
begin
  var Body := ANode.Blocks[0];
  var Breaks := TList<TFlowState>.Create;
  FBreaks.Add(Breaks);
  try
    var Head := Fresh(AState);
    for var Pass := 1 to 2 do
    begin
      var Round := Fresh(Head);
      if ANode.Kind = fkRepeat then
      begin
        WalkBlock(Body, Round);
        RecordReads(ANode, Round);
      end
      else
      begin
        RecordReads(ANode, Round);
        Write(ANode, Round);
        WalkBlock(Body, Round);
      end;
      Head.Join(Round);
      if Pass = 2 then
        AState.CopyFrom(Head);
    end;
    if ANode.Kind <> fkRepeat then
    begin
      { the condition seen from the loop's top }
      var Top := Fresh(Head);
      RecordReads(ANode, Top);
    end;
    for var Broken in Breaks do
      AState.Join(Broken);
    AState.Dead := False;
  finally
    FBreaks.Delete(FBreaks.Count - 1);
  end;
end;

procedure TFlowAnalyzer.WalkNode(ANode: TFlowNode; AState: TFlowState);
begin
  if AState.Dead then
  begin
    ANode.Reaching := nil;
    Exit;
  end;
  case ANode.Kind of
    fkAction:
      begin
        RecordReads(ANode, AState);
        Write(ANode, AState);
      end;
    fkJump:
      begin
        RecordReads(ANode, AState);
        Write(ANode, AState);
        if (ANode.JumpWord = 'break') and (FBreaks.Count > 0) then
          FBreaks[FBreaks.Count - 1].Add(Fresh(AState));
        AState.Dead := True;
      end;
    fkIf:
      begin
        RecordReads(ANode, AState);
        var ThenState := Fresh(AState);
        WalkBlock(ANode.Blocks[0], ThenState);
        var ElseState := Fresh(AState);
        if ANode.Blocks.Count > 1 then
          WalkBlock(ANode.Blocks[1], ElseState);
        AState.Dead := True;
        AState.Join(ThenState);
        AState.Join(ElseState);
      end;
    fkWhile, fkFor, fkRepeat:
      WalkLoop(ANode, AState);
    fkCase:
      begin
        RecordReads(ANode, AState);
        var Out_ := Fresh(nil);
        Out_.Dead := True;
        var HasElse := False;
        for var Arm in ANode.Blocks do
        begin
          var ArmState := Fresh(AState);
          WalkBlock(Arm, ArmState);
          Out_.Join(ArmState);
          if Arm.Caption = 'else' then
            HasElse := True;
        end;
        if not HasElse then
          Out_.Join(AState);
        AState.CopyFrom(Out_);
      end;
    fkTry:
      begin
        var BodyState := Fresh(AState);
        WalkBlock(ANode.Blocks[0], BodyState);
        if ANode.Blocks.Count > 1 then
        begin
          { a handler starts from anywhere in the body: what it had before and what it ends with }
          var Handler := Fresh(AState);
          Handler.Join(BodyState);
          Handler.Dead := False;
          WalkBlock(ANode.Blocks[1], Handler);
          if ANode.Blocks[1].Caption = 'finally' then
          begin
            if BodyState.Dead then
              Handler.Dead := True;
            AState.CopyFrom(Handler);
          end
          else
          begin
            AState.Dead := True;
            AState.Join(BodyState);
            AState.Join(Handler);
          end;
        end
        else
          AState.CopyFrom(BodyState);
      end;
    fkWith:
      begin
        RecordReads(ANode, AState);
        WalkBlock(ANode.Blocks[0], AState);
      end;
  end;
end;

procedure TFlowAnalyzer.Run(AChart: TFlowChart);
begin
  var Start := Fresh(nil);
  for var Name in AChart.Variables do
    Start.Defs.AddOrSetValue(LowerCase(Name), [FlowEntry]);
  WalkBlock(AChart.Root, Start);
end;

procedure AnalyzeFlow(AChart: TFlowChart);
begin
  var Analyzer := TFlowAnalyzer.Create;
  try
    Analyzer.Run(AChart);
  finally
    Analyzer.Free;
  end;
end;

{ ---- Mermaid's words ---- }

type
  TFlowEdgeEnd = record
    Id: string;
    Caption: string;
  end;

  TFlowWriter = class
  public
    Lines: TStringList;
    Chart: TFlowChart;
    EndId: string;
    LastFirst: string;
    function Quote(const AText: string): string;
    procedure Connect(const AFrom: TArray<TFlowEdgeEnd>; const ATo: string);
    function Block(ABlock: TFlowBlock; const AIn: TArray<TFlowEdgeEnd>): TArray<TFlowEdgeEnd>;
    function Node(ANode: TFlowNode; const AIn: TArray<TFlowEdgeEnd>): TArray<TFlowEdgeEnd>;
  end;

function EdgeEnd(const AId, ACaption: string): TFlowEdgeEnd;
begin
  Result.Id := AId;
  Result.Caption := ACaption;
end;

function TFlowWriter.Quote(const AText: string): string;
begin
  Result := AText.Replace('"', '''').Replace(#13, ' ').Replace(#10, ' ');
end;

procedure TFlowWriter.Connect(const AFrom: TArray<TFlowEdgeEnd>; const ATo: string);
begin
  for var Edge in AFrom do
    if Edge.Caption = '' then
      Lines.Add('  ' + Edge.Id + ' --> ' + ATo)
    else
      Lines.Add('  ' + Edge.Id + ' -->|' + Quote(Edge.Caption) + '| ' + ATo);
end;

function TFlowWriter.Block(ABlock: TFlowBlock; const AIn: TArray<TFlowEdgeEnd>): TArray<TFlowEdgeEnd>;
begin
  Result := AIn;
  var First := True;
  for var Item in ABlock.Items do
  begin
    Result := Node(Item, Result);
    if First then
    begin
      LastFirst := 'N' + IntToStr(Item.Id);
      First := False;
    end;
  end;
end;

function TFlowWriter.Node(ANode: TFlowNode; const AIn: TArray<TFlowEdgeEnd>): TArray<TFlowEdgeEnd>;
begin
  var Id := 'N' + IntToStr(ANode.Id);
  Result := nil;
  case ANode.Kind of
    fkAction:
      begin
        Lines.Add('  ' + Id + '["' + Quote(ANode.Text) + '"]');
        Connect(AIn, Id);
        Result := [EdgeEnd(Id, '')];
      end;
    fkJump:
      begin
        Lines.Add('  ' + Id + '(["' + Quote(ANode.Text) + '"])');
        Connect(AIn, Id);
        if (ANode.JumpWord = 'exit') or (ANode.JumpWord = 'raise') then
          Lines.Add('  ' + Id + ' --> ' + EndId);
      end;
    fkIf:
      begin
        Lines.Add('  ' + Id + '{"' + Quote(ANode.Text) + '"}');
        Connect(AIn, Id);
        Result := Block(ANode.Blocks[0], [EdgeEnd(Id, 'yes')]);
        if ANode.Blocks.Count > 1 then
          Result := Result + Block(ANode.Blocks[1], [EdgeEnd(Id, 'no')])
        else
          Result := Result + [EdgeEnd(Id, 'no')];
      end;
    fkWhile, fkFor:
      begin
        Lines.Add('  ' + Id + '{"' + Quote(ANode.Text) + '"}');
        Connect(AIn, Id);
        Connect(Block(ANode.Blocks[0], [EdgeEnd(Id, 'next')]), Id);
        Result := [EdgeEnd(Id, 'done')];
      end;
    fkRepeat:
      begin
        var BodyOut := Block(ANode.Blocks[0], AIn);
        var Top := LastFirst;
        Lines.Add('  ' + Id + '{"until ' + Quote(ANode.Text) + '"}');
        Connect(BodyOut, Id);
        if Top <> '' then
          Lines.Add('  ' + Id + ' -->|no| ' + Top);
        Result := [EdgeEnd(Id, 'yes')];
      end;
    fkCase:
      begin
        Lines.Add('  ' + Id + '{"case ' + Quote(ANode.Text) + '"}');
        Connect(AIn, Id);
        var HasElse := False;
        for var Arm in ANode.Blocks do
        begin
          Result := Result + Block(Arm, [EdgeEnd(Id, Arm.Caption)]);
          if Arm.Caption = 'else' then
            HasElse := True;
        end;
        if not HasElse then
          Result := Result + [EdgeEnd(Id, '')];
      end;
    fkTry:
      begin
        Lines.Add('  ' + Id + '(["try"])');
        Connect(AIn, Id);
        Result := Block(ANode.Blocks[0], [EdgeEnd(Id, '')]);
        if ANode.Blocks.Count > 1 then
          Result := Result + Block(ANode.Blocks[1], [EdgeEnd(Id, ANode.Blocks[1].Caption)]);
      end;
    fkWith:
      begin
        Lines.Add('  ' + Id + '["' + Quote(ANode.Text) + '"]');
        Connect(AIn, Id);
        Result := Block(ANode.Blocks[0], [EdgeEnd(Id, '')]);
      end;
  end;
end;

function FlowSource(AChart: TFlowChart; const AVariable: string): string;
begin
  var Writer := TFlowWriter.Create;
  Writer.Lines := TStringList.Create;
  Writer.Chart := AChart;
  Writer.EndId := 'FinishNode';
  try
    Writer.Lines.Add('flowchart TD');
    Writer.Lines.Add('  StartNode(["' + Writer.Quote(AChart.RoutineName) + '"])');
    Writer.Lines.Add('  FinishNode(["end"])');
    var Last := Writer.Block(AChart.Root, [EdgeEnd('StartNode', '')]);
    Writer.Connect(Last, 'FinishNode');
    if AVariable <> '' then
      for var Node in AChart.Nodes do
        for var Reach in Node.Reaching do
          if SameText(Reach.Name, AVariable) then
            for var Def in Reach.Defs do
              Writer.Lines.Add('  ' + (if Def = FlowEntry then 'StartNode' else 'N' + IntToStr(Def)) + ' -. ' +
                Reach.Name + ' .-> N' + IntToStr(Node.Id));
    Result := Writer.Lines.Text;
  finally
    Writer.Lines.Free;
    Writer.Free;
  end;
end;

function ParseFlowAt(const ALines: TArray<string>; ALine: Integer): TFlowChart;
begin
  var Outline := ParseOutline(string.Join(#10, ALines));
  var Found := False;
  var RoutineName := '';
  var FirstLine := 0;
  var LastLine := 0;
  try
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Body := Outline.Root[Index];
      if (Body.Kind = okRoutine) and (Body.Line <= ALine) and (ALine <= Body.EndLine) and
        (not Found or (Body.EndLine - Body.Line < LastLine - FirstLine)) then
      begin
        Found := True;
        RoutineName := Body.Name;
        FirstLine := Body.Line;
        LastLine := Body.EndLine;
      end;
    end;
  finally
    Outline.Free;
  end;
  if not Found then
  begin
    Result := TFlowChart.Create;
    Result.Failed := 'no routine';
    Exit;
  end;
  Result := ParseFlow(ALines, FirstLine, LastLine, RoutineName);
end;

function ParseFlow(const ALines: TArray<string>; AFirst, ALast: Integer; const AName: string): TFlowChart;
begin
  Result := TFlowChart.Create;
  Result.RoutineName := AName;
  Result.Line := AFirst;
  Result.EndLine := ALast;
  var Text := '';
  for var LineIndex := Max(AFirst, 1) - 1 to Min(ALast, Length(ALines)) - 1 do
    Text := Text + ALines[LineIndex] + #10;
  var Tokens := Tokenize(Text);
  { token lines are relative to the routine; made absolute }
  for var Index := 0 to High(Tokens) do
    Tokens[Index].Line := Tokens[Index].Line + Max(AFirst, 1) - 1;
  var Names := TStringList.Create;
  Names.CaseSensitive := False;
  var Parser := TFlowParser.Create(Result, Tokens, Names);
  try
    Names.Add('Result');
    for var Local in RoutineLocals(ALines, AFirst, ALast) do
      if Names.IndexOf(Local.Name) < 0 then
        Names.Add(Local.Name);
    var Start := Parser.BodyStart;
    if Start < 0 then
    begin
      Result.Failed := 'no body';
      Exit;
    end;
    Parser.ParseBody(Start);
    Result.Variables := Names.ToStringArray;
  finally
    Parser.Free;
    Names.Free;
  end;
  AnalyzeFlow(Result);
end;

end.
