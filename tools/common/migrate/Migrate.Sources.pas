unit Migrate.Sources;

(* lumi migrate, a unit's text changed by the places of its tokens, so that everything else stays as it is: what the
  units (LumiMigrateUnit) and the cases that a table can not say have in common.

  A case is a class of its own, in a unit of its own (Migrate.Source.*.pas), which registers it for one of two moments.
  It goes through the tokens and changes what it is for (Convert); every case has every unit. Two cases must not change
  the same tokens. The units are named in Migrate.Cases, and nowhere else.

  Several units are converted at once: a case keeps nothing. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Generics.Collections, Insight.Lexer;
{$ENDREGION}

type
  { a unit being converted, as a case sees it }
  TSourceText = class abstract
  protected type
    TEdit = record
      Offset, Length: Integer;
      Text: string;
    end;
  protected
    FText: string;
    FTokens: TArray<TToken>;
    FEdits: TList<TEdit>;
    { a library, too }
    FIsProgram: Boolean;
    { the token "implementation"; behind the last one when there is none }
    FImplementation: Integer;
  public
    constructor Create(const AText: string);
    destructor Destroy; override;
    { AText in place of the tokens AFirst .. ALast }
    procedure Edit(AFirst, ALast: Integer; const AText: string);
    { the tokens AFirst .. ALast away, with the blanks and line ends before them }
    procedure TakeOut(AFirst, ALast: Integer);
    procedure PutAfter(AToken: Integer; const AText: string);
    { False: it can not be one, nothing is changed }
    function CommentOut(AFirst, ALast: Integer): Boolean;
    { something else goes in its place }
    function IsEdited(AToken: Integer): Boolean;
    function After(AToken: Integer): TToken;
    function Matching(AToken: Integer): Integer;
    function IsStatement(AToken: Integer): Boolean;
    function EndOfStatement(AToken: Integer): Integer;
    { a unit of the project or of --lib declares the name }
    function IsDeclaredByProject(const AName: string): Boolean; virtual; abstract;
    { the query a data set in memory has its rows from, for the name at AToken: a component of the unit's form, or of
      another one named before it; '' none }
    function QueryOf(AToken: Integer): string; virtual; abstract;
    { changed, but it may work differently; and what is left for a person }
    procedure Check(AToken: Integer; const ASubject, AText: string); virtual; abstract;
    procedure ToDo(AToken: Integer; const ASubject, AText: string); virtual; abstract;
    property Tokens: TArray<TToken> read FTokens;
    property IsProgram: Boolean read FIsProgram;
    property ImplementationToken: Integer read FImplementation;
  end;

  { smMembers: before X.Member is looked at; smEnd: after everything else that needs no answers of the compiler }
  TSourceMoment = (smMembers, smEnd);

  TSourceCase = class abstract
  public
    procedure Convert(ASource: TSourceText); virtual; abstract;
  end;

{ AOrder: the lower goes first; two cases of one moment with one order are a mistake }
procedure RegisterSource(AMoment: TSourceMoment; AOrder: Integer; ACase: TSourceCase);
procedure ConvertSource(AMoment: TSourceMoment; ASource: TSourceText);

function Among(const AText: string; const AList: array of string): Boolean;

implementation

var
  Cases: array[TSourceMoment] of TObjectList<TSourceCase>;
  Orders: array[TSourceMoment] of TList<Integer>;

function Among(const AText: string; const AList: array of string): Boolean;
begin
  for var Item in AList do
    if SameText(Item, AText) then
      Exit(True);
  Result := False;
end;

procedure RegisterSource(AMoment: TSourceMoment; AOrder: Integer; ACase: TSourceCase);
begin
  var Numbers := Orders[AMoment];
  var Place := 0;
  while (Place < Numbers.Count) and (Numbers[Place] < AOrder) do
    Inc(Place);
  if (Place < Numbers.Count) and (Numbers[Place] = AOrder) then
    raise Exception.CreateFmt('%s and %s have the same order, %d', [ACase.ClassName, Cases[AMoment][Place].ClassName, AOrder]);
  Numbers.Insert(Place, AOrder);
  Cases[AMoment].Insert(Place, ACase);
end;

procedure ConvertSource(AMoment: TSourceMoment; ASource: TSourceText);
begin
  for var Item in Cases[AMoment] do
    Item.Convert(ASource);
end;

constructor TSourceText.Create(const AText: string);
begin
  inherited Create;
  FText := AText;
  FTokens := Tokenize(AText);
  FEdits := TList<TEdit>.Create;
end;

destructor TSourceText.Destroy;
begin
  FEdits.Free;
  inherited;
end;

{ AText in place of the tokens AFirst .. ALast }
procedure TSourceText.Edit(AFirst, ALast: Integer; const AText: string);
begin
  var Item: TEdit;
  Item.Offset := FTokens[AFirst].Offset;
  Item.Length := FTokens[ALast].Offset + Length(FTokens[ALast].Text) - Item.Offset;
  Item.Text := AText;
  FEdits.Add(Item);
end;

{ text behind a token, which may be changed itself }
procedure TSourceText.PutAfter(AToken: Integer; const AText: string);
begin
  var Item: TEdit;
  Item.Offset := FTokens[AToken].Offset + Length(FTokens[AToken].Text);
  Item.Length := 0;
  Item.Text := AText;
  FEdits.Add(Item);
end;

{ the tokens AFirst .. ALast away, with the blanks and line ends before them }
procedure TSourceText.TakeOut(AFirst, ALast: Integer);
begin
  Edit(AFirst, ALast, '');
  var Item := FEdits.Last;
  while (Item.Offset > 0) and CharInSet(FText[Item.Offset], [' ', #9, #10, #13]) do
  begin
    Dec(Item.Offset);
    Inc(Item.Length);
  end;
  FEdits[FEdits.Count - 1] := Item;
end;

function TSourceText.After(AToken: Integer): TToken;
begin
  Result := if AToken < High(FTokens) then FTokens[AToken + 1] else Default(TToken);
end;

{ the bracket that closes the one at AToken; the last token when none does }
function TSourceText.Matching(AToken: Integer): Integer;
begin
  var Depth := 0;
  for var I := AToken to High(FTokens) do
    if FTokens[I].IsWord('(') or FTokens[I].IsWord('[') then
      Inc(Depth)
    else if FTokens[I].IsWord(')') or FTokens[I].IsWord(']') then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(I);
    end;
  Result := High(FTokens);
end;

{ AToken begins a statement }
function TSourceText.IsStatement(AToken: Integer): Boolean;
begin
  Result := (AToken > 0) and Among(FTokens[AToken - 1].Text, [';', 'begin', 'then', 'else', 'do', 'try', 'finally', 'except', 'repeat', ':']);
end;

{ the last token of the statement AToken is in, without its semicolon }
function TSourceText.EndOfStatement(AToken: Integer): Integer;
begin
  Result := AToken;
  var At := AToken;
  while At < High(FTokens) do
  begin
    if FTokens[At].IsWord('(') or FTokens[At].IsWord('[') then
      At := Matching(At);
    if Among(FTokens[At].Text, [';', 'end', 'else', 'until', 'except', 'finally']) then
      Exit(At - 1);
    Inc(At);
  end;
end;

function TSourceText.IsEdited(AToken: Integer): Boolean;
begin
  Result := False;
  for var Edit_ in FEdits do
    Result := Result or ((FTokens[AToken].Offset >= Edit_.Offset) and (FTokens[AToken].Offset < Edit_.Offset + Edit_.Length));
end;

{ a comment in place of a statement: an empty one is one too }
function TSourceText.CommentOut(AFirst, ALast: Integer): Boolean;
begin
  var Text := Copy(FText, FTokens[AFirst].Offset + 1, FTokens[ALast].Offset + Length(FTokens[ALast].Text) - FTokens[AFirst].Offset);
  Result := (Pos('}', Text) = 0) and (Pos('begin', LowerCase(Text)) = 0);
  if Result then
    Edit(AFirst, ALast, '{ migrate: ' + Text + ' }');
end;

procedure MakeLists;
begin
  for var Moment := Low(TSourceMoment) to High(TSourceMoment) do
  begin
    Cases[Moment] := TObjectList<TSourceCase>.Create(True);
    Orders[Moment] := TList<Integer>.Create;
  end;
end;

procedure FreeLists;
begin
  for var Moment := Low(TSourceMoment) to High(TSourceMoment) do
  begin
    Orders[Moment].Free;
    Cases[Moment].Free;
  end;
end;

initialization
  MakeLists;

finalization
  FreeLists;
end.
