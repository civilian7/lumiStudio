unit LumiStandIn;

(* lumi migrate, the units of a library whose code does not work here: the same unit with what it declares and nothing
  behind it. The types, constants and headings are those of its source; the bodies are empty, a property holds its value.

  The declarations are parts, each on a line of its own, so that an error of the compiler says which part it is: Blame
  makes that part simpler or takes it out. Who makes it compiles and blames until nothing is left to blame. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.RegularExpressions, Insight.Lexer;
{$ENDREGION}

type
  TPartKind = (pkRaw, pkHead, pkMember, pkEnd);

  { a declaration, or a member of a class or record }
  TStandInPart = class
  public
    Kind: TPartKind;
    { 'type', 'const', 'var', 'resourcestring'; '' a function }
    Section: string;
    { what is written, and what goes there after the first and the second blame ('' gone) }
    Text: string;
    Simpler: TArray<string>;
    { the lines of the implementation }
    Body: TArray<string>;
    { the plainest body, once the first is blamed }
    PlainBody: TArray<string>;
    Name: string;
    Visibility: string;
    { the class or record it is in }
    Owner: TStandInPart;
    IsClass, IsRecord, IsInterface: Boolean;
    IsGone: Boolean;
    { a property of the base's, shown here; a class: one like its base was tried }
    IsShown: Boolean;
    { of a class: what its constructor and destructor do more }
    Base: string;
    { of a property: its field := its default }
    Start: string;
    { of a property the application may take as there: the class of its object, and how it goes on after the type }
    Holds, Access: string;
  end;

const
  { how a unit begins that Delphi was asked for: declarations only (data\migrate\AskDelphi.dpr) }
  AskedMark = '{ asked of Delphi by lumi migrate';

type
  TBaseOf = reference to function(const AClass: string): string;
  TDeclares = reference to function(const AClass, AMember: string): Boolean;
  TIncludeText = reference to function(const AName: string): string;

  TStandIn = class
  private
    FTokens: TArray<TToken>;
    FName: string;
    FUses: TStringList;
    FParts: TObjectList<TStandInPart>;
    { by the line of the text: its part; the parts of the bodies as well }
    FLines: TList<TStandInPart>;
    FBodyLines: TDictionary<Integer, Boolean>;
    FUsesLine: Integer;
    FAt: Integer;
    FGone, FAbsent: TStringList;
    procedure TakeOut(APart: TStandInPart);
    function KeyOf(APart: TStandInPart): string;
    function Weaken(APart: TStandInPart): Boolean;
    function Token(AOffset: Integer = 0): TToken;
    function Render(AFirst, ALast: Integer): string;
    function SkipTo(const AEnd: string): Integer;
    function Add(AKind: TPartKind; const ASection, AName, AText: string; AOwner: TStandInPart): TStandInPart;
    procedure ReadType;
    procedure ReadMembers(AOwner: TStandInPart);
    procedure ReadRoutine(AOwner: TStandInPart; const AVisibility: string);
    procedure ReadProperty(AOwner: TStandInPart; const AVisibility: string);
    procedure ReadInterface;
    { the class of the items of a collection of the unit's: what its constructor says; '' not known }
    function ItemClassOf(const ACollection: string): string;
    procedure KeepItems(ACollection: TStandInPart);
  public
    { the class of the platform a class of a library comes from }
    BaseOf: TBaseOf;
    { a class of the platform like one that is not there, with its unit before it; '' none }
    LikeOf: TBaseOf;
    { a class of a library, or one it comes from in a library, declares the member itself }
    Declares: TDeclares;
    { AText: the converted unit; AInclude: the text of a file it includes }
    constructor Create(const AText: string; const AInclude: TIncludeText);
    destructor Destroy; override;
    function UnitText: string;
    { BaseOf is known: a property whose class is a TPersistent of the library is there when it is wanted (Chart.LeftAxis),
      and a collection has its items }
    procedure GiveObjects;
    { a class's properties that begin with a value of their own }
    function Starting(AOwner: TStandInPart): TArray<TStandInPart>;
    { an error at that line of the last UnitText; False: nothing there to blame }
    function Blame(ALine: Integer; const AMessage: string): Boolean;
    { the properties AAbsent names ('property|class of the platform', in small letters) out before anything is tried }
    procedure LeaveOut(AAbsent: TStrings);
    { those it shows of the platform's classes, each once: 'property|class' }
    function ShownProperties: TArray<string>;
    { what turned out not to be there: for the next units }
    property Absent: TStringList read FAbsent;
    property UnitName: string read FName;
    { the declarations that had to go }
    property Gone: TStringList read FGone;
  end;

{ the tokens Delphi 11 would see in a program for 64-bit Windows }
function DelphiTokens(const AText: string; const AInclude: TIncludeText): TArray<TToken>;

implementation

const
  Directives: array of string = ['virtual', 'override', 'overload', 'abstract', 'reintroduce', 'dynamic', 'stdcall', 'cdecl', 'safecall', 'register',
    'pascal', 'inline', 'static', 'final', 'deprecated', 'platform', 'library', 'message', 'external', 'forward', 'assembler', 'varargs', 'dispid',
    'experimental', 'winapi', 'far', 'near', 'export', 'delayed'];
  { those that stay }
  Kept: array of string = ['override', 'overload', 'reintroduce', 'stdcall', 'cdecl', 'safecall', 'static'];
  { TPersistents that are parts of what has them, and how they are made }
  Makers: array of string = ['TStrings=TStringList.Create', 'TStringList=TStringList.Create', 'TFont=TFont.Create', 'TPen=TPen.Create', 'TBrush=TBrush.Create',
    'TPicture=TPicture.Create', 'TBitmap=TBitmap.Create', 'TIcon=TIcon.Create'];

function Among(const AText: string; const AList: array of string): Boolean;
begin
  for var Item in AList do
    if SameText(Item, AText) then
      Exit(True);
  Result := False;
end;

{ ---- conditions ---- }

{ $IF: numbers of versions, defined(), and, or, not; what it does not know is true }
function Holds(const AText: string; ADefines: TStringList): Boolean;
begin
  var Tokens := Tokenize(AText);
  var At := 0;
  var Either: reference to function(): Boolean;

  var Single: reference to function(): Boolean;
  Single := function(): Boolean
    begin
      if At > High(Tokens) then
        Exit(True);
      if Tokens[At].IsWord('not') then
      begin
        Inc(At);
        Exit(not Single());
      end;
      if Tokens[At].IsWord('(') then
      begin
        Inc(At);
        Result := Either();
        Inc(At);
        Exit;
      end;
      if Tokens[At].IsWord('defined') and (At + 3 <= High(Tokens)) then
      begin
        Result := ADefines.IndexOf(Tokens[At + 2].Text) >= 0;
        Inc(At, 4);
        Exit;
      end;
      if Tokens[At].IsWord('declared') then
      begin
        Inc(At, 4);
        Exit(True);
      end;
      { CompilerVersion >= 20 }
      if (At + 2 <= High(Tokens)) and Among(Tokens[At + 1].Text, ['>', '<', '=', '>=', '<=', '<>']) then
      begin
        var Settings := TFormatSettings.Invariant;
        var Limit := StrToFloatDef(Tokens[At + 2].Text, 0, Settings);
        var Value: Double := 35;
        var Sign := Tokens[At + 1].Text;
        Inc(At, 3);
        Exit(if Sign = '>' then Value > Limit else if Sign = '<' then Value < Limit else if Sign = '=' then Value = Limit else if Sign = '>=' then
          Value >= Limit else if Sign = '<=' then Value <= Limit else Value <> Limit);
      end;
      Inc(At);
      Result := True;
    end;
  Either := function(): Boolean
    begin
      Result := Single();
      while (At <= High(Tokens)) and (Tokens[At].IsWord('and') or Tokens[At].IsWord('or')) do
      begin
        var IsAnd := Tokens[At].IsWord('and');
        Inc(At);
        var Next := Single();
        Result := if IsAnd then Result and Next else Result or Next;
      end;
    end;
  Result := Either();
end;

procedure Preprocess(const AText: string; const AInclude: TIncludeText; ADefines: TStringList; ADepth: Integer; ARead: TList<TToken>);
begin
  { for each open condition: it holds now; one branch of it held already }
  var IsOn: TArray<Boolean> := nil;
  var WasOn: TArray<Boolean> := nil;
  for var Item in Tokenize(AText) do
  begin
    var Live := True;
    for var Value in IsOn do
      Live := Live and Value;
    if Item.Kind = tkEnd then
      Break;
    if Item.Kind <> tkDirective then
    begin
      if Live then
        ARead.Add(Item);
      Continue;
    end;
    var Text := Item.Text;
    Text := if Text.StartsWith('{') then Copy(Text, 3, Length(Text) - 3) else Copy(Text, 4, Length(Text) - 5);
    var Space := 1;
    while (Space <= Length(Text)) and CharInSet(Text[Space], ['A'..'Z', 'a'..'z']) do
      Inc(Space);
    var Word := LowerCase(Copy(Text, 1, Space - 1));
    var Rest := Trim(Copy(Text, Space, MaxInt));
    var Name := if Rest = '' then '' else Rest.Split([' ', #9, #13, #10])[0];
    if Among(Word, ['ifdef', 'ifndef', 'if', 'ifopt']) then
    begin
      var Value := if Word = 'ifdef' then ADefines.IndexOf(Name) >= 0 else if Word = 'ifndef' then ADefines.IndexOf(Name) < 0 else if Word = 'if' then
        Holds(Rest, ADefines) else False;
      IsOn := IsOn + [Value];
      WasOn := WasOn + [Value];
    end
    else if Among(Word, ['else', 'elseif']) and (Length(IsOn) > 0) then
    begin
      var Value := not WasOn[High(WasOn)] and ((Word = 'else') or Holds(Rest, ADefines));
      IsOn[High(IsOn)] := Value;
      WasOn[High(WasOn)] := WasOn[High(WasOn)] or Value;
    end
    else if Among(Word, ['endif', 'ifend']) and (Length(IsOn) > 0) then
    begin
      SetLength(IsOn, Length(IsOn) - 1);
      SetLength(WasOn, Length(WasOn) - 1);
    end
    else if Live and (Word = 'define') then
      ADefines.Add(Name)
    else if Live and (Word = 'undef') and (ADefines.IndexOf(Name) >= 0) then
      ADefines.Delete(ADefines.IndexOf(Name))
    else if Live and Among(Word, ['i', 'include']) and (Name <> '') and not CharInSet(Rest[1], ['+', '-', '%']) and (ADepth < 8) then
      Preprocess(AInclude(Name.Replace('''', '')), AInclude, ADefines, ADepth + 1, ARead);
  end;
end;

function DelphiTokens(const AText: string; const AInclude: TIncludeText): TArray<TToken>;
begin
  var Defines := autofree TStringList.Create;
  Defines.CaseSensitive := False;
  Defines.Sorted := True;
  Defines.Duplicates := dupIgnore;
  for var Name in ['MSWINDOWS', 'WIN64', 'CPUX64', 'CPU64BITS', 'UNICODE', 'VER350', 'CONDITIONALEXPRESSIONS', 'NATIVECODE', 'ASSEMBLER', 'DCC'] do
    Defines.Add(Name);
  var Read := autofree TList<TToken>.Create;
  Preprocess(AText, AInclude, Defines, 0, Read);
  Result := Read.ToArray;
end;

{ ---- reading ---- }

constructor TStandIn.Create(const AText: string; const AInclude: TIncludeText);
begin
  inherited Create;
  FUses := TStringList.Create;
  FParts := TObjectList<TStandInPart>.Create(True);
  FLines := TList<TStandInPart>.Create;
  FBodyLines := TDictionary<Integer, Boolean>.Create;
  FGone := TStringList.Create;
  FAbsent := TStringList.Create;
  FTokens := DelphiTokens(AText, AInclude);
  ReadInterface;
end;

destructor TStandIn.Destroy;
begin
  FUses.Free;
  FParts.Free;
  FLines.Free;
  FBodyLines.Free;
  FGone.Free;
  FAbsent.Free;
  inherited;
end;

function TStandIn.Token(AOffset: Integer): TToken;
begin
  Result := if FAt + AOffset <= High(FTokens) then FTokens[FAt + AOffset] else Default(TToken);
end;

{ the tokens in one line: a blank where one is needed }
function TStandIn.Render(AFirst, ALast: Integer): string;
begin
  Result := '';
  { a declaration that does not end: up to the last there is }
  for var I := AFirst to (if ALast < High(FTokens) then ALast else High(FTokens)) do
  begin
    var IsWord := FTokens[I].Kind in [tkIdentifier, tkNumber, tkString];
    if (I > AFirst) and ((IsWord and (FTokens[I - 1].Kind in [tkIdentifier, tkNumber, tkString])) or (IsWord and Among(FTokens[I - 1].Text, [',', ';', ':', '=', ')', ']'])) or
      FTokens[I].IsWord('=') or ((FTokens[I - 1].Kind = tkIdentifier) and Among(FTokens[I].Text, ['+', '-', '*', '/', '<>', '..']))) then
      Result := Result + ' ';
    Result := Result + FTokens[I].Text;
  end;
end;

{ from FAt to AEnd outside of brackets and records; its place }
function TStandIn.SkipTo(const AEnd: string): Integer;
begin
  var Depth := 0;
  Result := FAt;
  while Result < High(FTokens) do
  begin
    var Item := FTokens[Result];
    if (Depth <= 0) and Item.IsWord(AEnd) then
      Exit;
    if Item.IsWord('(') or Item.IsWord('[') or Item.IsWord('record') then
      Inc(Depth)
    else if Item.IsWord(')') or Item.IsWord(']') or Item.IsWord('end') then
      Dec(Depth);
    Inc(Result);
  end;
end;

function TStandIn.Add(AKind: TPartKind; const ASection, AName, AText: string; AOwner: TStandInPart): TStandInPart;
begin
  Result := TStandInPart.Create;
  Result.Kind := AKind;
  Result.Section := ASection;
  Result.Name := AName;
  Result.Text := AText;
  Result.Owner := AOwner;
  FParts.Add(Result);
end;

procedure TStandIn.ReadInterface;
begin
  while (FAt < High(FTokens)) and not Token.IsWord('unit') do
    Inc(FAt);
  Inc(FAt);
  while (FAt < High(FTokens)) and not Token.IsWord(';') do
  begin
    FName := FName + Token.Text;
    Inc(FAt);
  end;
  while (FAt < High(FTokens)) and not Token.IsWord('interface') do
    Inc(FAt);
  Inc(FAt);
  var Section := '';
  while FAt <= High(FTokens) do
  begin
    var Word := Token.Lower;
    if Word = 'implementation' then
      Break;
    if Word = 'uses' then
    begin
      Inc(FAt);
      var Last := SkipTo(';');
      for var Name in Render(FAt, Last - 1).Split([',']) do
        FUses.Add(Trim(Name));
      FAt := Last + 1;
      Continue;
    end;
    if Among(Word, ['type', 'const', 'var', 'resourcestring', 'threadvar']) then
    begin
      Section := Word;
      Inc(FAt);
      Continue;
    end;
    if Among(Word, ['procedure', 'function', 'operator']) then
    begin
      ReadRoutine(nil, '');
      Continue;
    end;
    { an attribute; a semicolon too many }
    if Token.IsWord('[') or Token.IsWord(';') then
    begin
      if Token.IsWord('[') then
      begin
        var Depth := 0;
        while FAt < High(FTokens) do
        begin
          if Token.IsWord('[') then
            Inc(Depth)
          else if Token.IsWord(']') then
            Dec(Depth);
          if Depth = 0 then
            Break;
          Inc(FAt);
        end;
      end;
      Inc(FAt);
      Continue;
    end;
    if Section = 'type' then
    begin
      ReadType;
      Continue;
    end;
    if Section = '' then
    begin
      Inc(FAt);
      Continue;
    end;
    var Last := SkipTo(';');
    var Part := Add(pkRaw, Section, Token.Text, Render(FAt, Last), nil);
    { without its value }
    if Section = 'var' then
      for var I := FAt to Last do
        if FTokens[I].IsWord('=') then
        begin
          Part.Simpler := [Render(FAt, I - 1) + ';'];
          Break;
        end;
    FAt := Last + 1;
  end;
end;

procedure TStandIn.ReadType;
begin
  var First := FAt;
  var Name := '';
  while (FAt < High(FTokens)) and not Token.IsWord('=') do
  begin
    Name := Name + Token.Text;
    Inc(FAt);
  end;
  Inc(FAt);
  var Kind := FAt;
  if Token.IsWord('packed') then
    Inc(FAt);
  var IsBody := Among(Token.Text, ['class', 'record', 'interface', 'dispinterface', 'object']) and not (Token.IsWord('class') and Token(1).IsWord('of')) and
    not Token(1).IsWord(';');
  if IsBody and Token.IsWord('class') and Token(1).IsWord('(') then
  begin
    { "class(TBase);" is whole }
    var Mark := FAt;
    Inc(FAt);
    while (FAt < High(FTokens)) and not Token.IsWord(')') do
      Inc(FAt);
    IsBody := not Token(1).IsWord(';');
    FAt := Mark;
  end;
  if not IsBody then
  begin
    FAt := Kind;
    var IsForward := (Token.IsWord('class') or Token.IsWord('interface')) and Token(1).IsWord(';');
    var IsWhole := Token.IsWord('class') and Token(1).IsWord('(');
    var Last := SkipTo(';');
    { "procedure(..); stdcall;" }
    while (Last + 2 <= High(FTokens)) and Among(FTokens[Last + 1].Text, ['stdcall', 'cdecl', 'safecall', 'register', 'pascal']) and FTokens[Last + 2].IsWord(';') do
      Inc(Last, 2);
    var Part := Add(pkRaw, 'type', Name, Render(First, Last), nil);
    Part.IsClass := IsForward or IsWhole;
    if IsForward then
      Part.Base := 'forward';
    FAt := Last + 1;
    Exit;
  end;
  var IsClass := Token.IsWord('class');
  var IsInterface := Among(Token.Text, ['interface', 'dispinterface']);
  Inc(FAt);
  while Among(Token.Text, ['abstract', 'sealed']) do
    Inc(FAt);
  if Token.IsWord('helper') then
  begin
    while (FAt < High(FTokens)) and not Token.IsWord('for') do
      Inc(FAt);
    Inc(FAt, 2);
  end
  else if Token.IsWord('(') then
  begin
    while (FAt < High(FTokens)) and not Token.IsWord(')') do
      Inc(FAt);
    Inc(FAt);
  end;
  var Head := Add(pkHead, 'type', Name, Render(First, FAt - 1).Replace('class abstract', 'class').Replace('class sealed', 'class'), nil);
  Head.IsClass := IsClass;
  Head.IsInterface := IsInterface;
  Head.IsRecord := not IsClass and not IsInterface;
  if IsClass then
  begin
    { without its interfaces, then on what every class is made on }
    var Open := Pos('(', Head.Text);
    if Open > 0 then
    begin
      Head.Base := Trim(Copy(Head.Text, Open + 1, MaxInt).Split([',', ')'])[0]);
      if Pos(',', Head.Text) > 0 then
        Head.Simpler := [Copy(Head.Text, 1, Open) + Head.Base + ')'];
      { its base went: something a form can still have }
      if not SameText(Head.Base, 'TObject') and not SameText(Head.Base, 'TComponent') and not Token.IsWord('helper') then
        Head.Simpler := Head.Simpler + [Copy(Head.Text, 1, Open) + 'TComponent)'];
    end;
  end;
  ReadMembers(Head);
  Add(pkEnd, 'type', Name, 'end;', Head);
  if Token.IsWord('end') then
    Inc(FAt);
  while Among(Token.Text, ['deprecated', 'platform']) do
    Inc(FAt);
  if Token.IsWord(';') then
    Inc(FAt);
end;

procedure TStandIn.ReadMembers(AOwner: TStandInPart);
begin
  var Visibility := '';
  var Lead := '';
  while (FAt < High(FTokens)) and not Token.IsWord('end') do
  begin
    var Word := Token.Lower;
    if Word = 'strict' then
    begin
      Inc(FAt);
      Continue;
    end;
    if Among(Word, ['private', 'protected', 'public', 'published', 'automated']) and not Token(1).IsWord(':') and not Token(1).IsWord(',') then
    begin
      Visibility := if Word = 'automated' then 'public' else Word;
      Lead := '';
      Inc(FAt);
      Continue;
    end;
    if Token.IsWord('[') then
    begin
      { an interface's GUID stays, an attribute goes }
      var First := FAt;
      while (FAt < High(FTokens)) and not Token.IsWord(']') do
        Inc(FAt);
      if AOwner.IsInterface then
        Add(pkMember, 'type', '', Render(First, FAt), AOwner);
      Inc(FAt);
      Continue;
    end;
    if Token.IsWord(';') then
    begin
      Inc(FAt);
      Continue;
    end;
    var IsClassWord := (Word = 'class') and Among(Token(1).Text, ['procedure', 'function', 'constructor', 'destructor', 'operator', 'var', 'property']);
    var Next := if IsClassWord then Token(1).Lower else Word;
    if Among(Next, ['procedure', 'function', 'constructor', 'destructor', 'operator']) then
    begin
      Lead := '';
      ReadRoutine(AOwner, Visibility);
      Continue;
    end;
    if Next = 'property' then
    begin
      Lead := '';
      if IsClassWord then
        Inc(FAt);
      ReadProperty(AOwner, Visibility);
      Continue;
    end;
    if Among(Next, ['var', 'const', 'type']) and not Token(1).IsWord(':') then
    begin
      Lead := (if IsClassWord then 'class ' else '') + Next + ' ';
      Inc(FAt, if IsClassWord then 2 else 1);
      Continue;
    end;
    { a variant part: with all that follows }
    var First := FAt;
    if Word = 'case' then
    begin
      var Depth := 0;
      while FAt < High(FTokens) do
      begin
        if Token.IsWord('record') then
          Inc(Depth)
        else if Token.IsWord('end') then
        begin
          if Depth = 0 then
            Break;
          Dec(Depth);
        end;
        Inc(FAt);
      end;
      Add(pkMember, 'type', '', Render(First, FAt - 1), AOwner);
      Continue;
    end;
    { fields; the last one before "end" may have no semicolon }
    var Depth := 0;
    while FAt < High(FTokens) do
    begin
      if (Depth = 0) and (Token.IsWord(';') or Token.IsWord('end')) then
        Break;
      if Token.IsWord('(') or Token.IsWord('[') or Token.IsWord('record') then
        Inc(Depth)
      else if Token.IsWord(')') or Token.IsWord(']') or Token.IsWord('end') then
        Dec(Depth);
      Inc(FAt);
    end;
    if AOwner.IsRecord or (Visibility <> 'private') then
    begin
      var Part := Add(pkMember, 'type', FTokens[First].Text, Lead + Render(First, FAt - 1) + ';', AOwner);
      Part.Visibility := Visibility;
    end;
    if Token.IsWord(';') then
      Inc(FAt);
  end;
end;

{ a function of the unit, or a method }
procedure TStandIn.ReadRoutine(AOwner: TStandInPart; const AVisibility: string);
begin
  var First := FAt;
  if Token.IsWord('class') then
    Inc(FAt);
  var Word := Token.Lower;
  var NameAt := FAt + 1;
  var Last := SkipTo(';');
  var Name := FTokens[NameAt].Text;
  { "function IFoo.Bar = Baz": nothing to keep }
  var IsAlias := False;
  for var I := NameAt to NameAt + 4 do
    IsAlias := IsAlias or ((I < Last) and FTokens[I].IsWord('=') and not FTokens[NameAt + 1].IsWord('('));
  var Head := Render(First, Last);
  { the directives }
  FAt := Last + 1;
  var Words := '';
  var IsOverride := False;
  var IsMessage := False;
  var IsVirtual := False;
  var IsOverload := False;
  while Among(Token.Text, Directives) and not Token(1).IsWord(':') and not Token(1).IsWord(',') and not Token(1).IsWord('=') do
  begin
    var Directive := Token.Lower;
    IsOverride := IsOverride or (Directive = 'override');
    IsMessage := IsMessage or (Directive = 'message');
    IsVirtual := IsVirtual or Among(Directive, ['virtual', 'dynamic', 'abstract']);
    IsOverload := IsOverload or (Directive = 'overload');
    if Among(Directive, Kept) then
      Words := Words + ' ' + Directive + ';';
    FAt := SkipTo(';') + 1;
  end;
  if IsVirtual and Assigned(AOwner) and AOwner.IsClass then
    Words := ' virtual;' + Words;
  if IsMessage or IsAlias or ((AVisibility = 'private') and Assigned(AOwner) and AOwner.IsClass) then
    Exit;

  var Part := Add(if Assigned(AOwner) then pkMember else pkRaw, if Assigned(AOwner) then 'type' else '', Name, Head + Words, AOwner);
  Part.Visibility := AVisibility;
  if Assigned(AOwner) and AOwner.IsInterface then
    Exit;
  { an override that has nothing to override: a method of its own }
  if IsOverride then
    Part.Simpler := [Head + Words.Replace(' override;', '')];

  { the parameters without their defaults, and their names }
  var Heading := '';
  var Names: TArray<string> := nil;
  var Depth := 0;
  var InType := False;
  var Skipping := False;
  var Piece := '';
  var Return := '';
  for var I := First to Last do
  begin
    var Item := FTokens[I];
    if I = NameAt then
      Piece := Piece + ' ' + (if Assigned(AOwner) then AOwner.Name + '.' else '') + Item.Text
    else
    begin
      if Item.IsWord('(') or Item.IsWord('[') then
        Inc(Depth);
      if (Depth = 1) and Item.IsWord(':') then
        InType := True;
      if (Depth = 1) and Item.IsWord('=') then
        Skipping := True;
      if (Item.IsWord(';') and (Depth = 1)) or (Item.IsWord(')') and (Depth = 1)) then
        Skipping := False;
      if (Depth = 1) and (Item.Kind = tkIdentifier) and not InType and (not Among(Item.Text, ['const', 'var', 'out', 'constref']) or FTokens[I + 1].IsWord(':')) then
        Names := Names + [Item.Text];
      if Item.IsWord(';') then
        InType := False;
      if not Skipping then
        Piece := Piece + (if (I > First) and (Item.Kind in [tkIdentifier, tkNumber]) and (FTokens[I - 1].Kind in [tkIdentifier]) then ' ' else '') + Item.Text +
          (if Among(Item.Text, [',', ';', ':']) then ' ' else '');
      if (Depth = 0) and Item.IsWord(':') then
        Return := Render(I + 1, Last - 1);
      if Item.IsWord(')') or Item.IsWord(']') then
        Dec(Depth);
    end;
  end;
  Heading := Trim(Piece) + (if IsOverload and (AOwner = nil) then ' overload;' else '');
  var Call := Name + (if Length(Names) > 0 then '(' + string.Join(', ', Names) + ')' else '');
  var Inside: TArray<string> := nil;
  if IsOverride then
    Inside := [if Return <> '' then '  Result := inherited ' + Call + ';' else '  inherited ' + Call + ';']
  else if Return <> '' then
    Inside := ['  Result := System.Default(' + Return + ');'];
  Part.Body := [Heading, 'begin'] + Inside + ['end;', ''];
  Part.PlainBody := [Heading, 'begin', 'end;', ''];
end;

procedure TStandIn.ReadProperty(AOwner: TStandInPart; const AVisibility: string);
begin
  Inc(FAt);
  var First := FAt;
  var Name := Token.Text;
  var Last := SkipTo(';');
  FAt := Last + 1;
  var IsDefault := Token.IsWord('default') and Token(1).IsWord(';');
  if IsDefault then
    Inc(FAt, 2);
  if (AVisibility = 'private') and AOwner.IsClass then
    Exit;
  if AOwner.IsInterface then
  begin
    Add(pkMember, 'type', Name, 'property ' + Render(First, Last) + (if IsDefault then ' default;' else ''), AOwner);
    Exit;
  end;

  { Name[Indexes]: Type read .. write .. default .. }
  var At := First + 1;
  var Indexes := '';
  if FTokens[At].IsWord('[') then
  begin
    var Close := At;
    while (Close < Last) and not FTokens[Close].IsWord(']') do
      Inc(Close);
    Indexes := Render(At + 1, Close - 1);
    At := Close + 1;
  end;
  if not FTokens[At].IsWord(':') then
  begin
    { one of the base's, shown here }
    var Shown := Add(pkMember, 'type', Name, 'property ' + Render(First, Last), AOwner);
    Shown.Visibility := AVisibility;
    Shown.IsShown := True;
    if Last > First + 1 then
      Shown.Simpler := ['property ' + Name + ';'];
    Exit;
  end;
  Inc(At);
  var TypeFirst := At;
  while (At < Last) and not Among(FTokens[At].Text, ['read', 'write', 'default', 'nodefault', 'stored', 'index', 'implements', 'readonly', 'writeonly', 'dispid']) do
    Inc(At);
  var Kind := Render(TypeFirst, At - 1);
  var CanWrite := False;
  var TakesByMethod := False;
  var Value := '';
  for var I := At to Last - 1 do
  begin
    CanWrite := CanWrite or FTokens[I].IsWord('write');
    TakesByMethod := TakesByMethod or (FTokens[I].IsWord('write') and FTokens[I + 1].Lower.StartsWith('set'));
    if FTokens[I].IsWord('default') and (I + 1 < Last) then
    begin
      var Ending := I + 1;
      while (Ending < Last) and not Among(FTokens[Ending].Text, ['stored', 'read', 'write', 'index']) do
        Inc(Ending);
      Value := Render(I + 1, Ending - 1);
    end;
  end;

  var Part := Add(pkMember, 'type', Name, '', AOwner);
  Part.Visibility := AVisibility;
  var Field := 'F' + Name + 'Kept';
  var Back := (if AVisibility = '' then 'public' else AVisibility) + ' ';
  if not AOwner.IsClass then
    Back := '';
  var Hidden := if AOwner.IsClass then 'private ' else '';
  if Indexes <> '' then
  begin
    Part.Text := Hidden + 'function Get' + Field + '(' + Indexes + '): ' + Kind + '; ' + (if CanWrite then 'procedure Set' + Field + '(' + Indexes + '; const AKept: ' + Kind + '); ' else '') + Back +
      'property ' + Name + '[' + Indexes + ']: ' + Kind + ' read Get' + Field + (if CanWrite then ' write Set' + Field else '') + ';' + (if IsDefault then ' default;' else '');
    Part.Body := ['function ' + AOwner.Name + '.Get' + Field + '(' + Indexes + '): ' + Kind + ';', 'begin', '  Result := System.Default(' + Kind + ');', 'end;', ''];
    if CanWrite then
      Part.Body := Part.Body + ['procedure ' + AOwner.Name + '.Set' + Field + '(' + Indexes + '; const AKept: ' + Kind + ');', 'begin', 'end;', ''];
    Exit;
  end;
  var Maker := '';
  for var Item in Makers do
    if SameText(Item.Split(['='])[0], Kind) then
      Maker := Item.Split(['='])[1];
  if (Maker <> '') and AOwner.IsClass then
  begin
    { its own object, there when it is wanted; it is given away with the program }
    Part.Text := Hidden + Field + ': ' + Kind + '; function Get' + Field + ': ' + Kind + '; ' + (if CanWrite then 'procedure Set' + Field + '(const AKept: ' + Kind + '); ' else '') + Back +
      'property ' + Name + ': ' + Kind + ' read Get' + Field + (if CanWrite then ' write Set' + Field else '') + ';';
    Part.Body := ['function ' + AOwner.Name + '.Get' + Field + ': ' + Kind + ';', 'begin', '  if ' + Field + ' = nil then', '    ' + Field + ' := ' + Maker + ';',
      '  Result := ' + Field + ';', 'end;', ''];
    if CanWrite then
      Part.Body := Part.Body + ['procedure ' + AOwner.Name + '.Set' + Field + '(const AKept: ' + Kind + ');', 'begin', '  Get' + Field + '.Assign(AKept);', 'end;', ''];
    Exit;
  end;
  var Plain := Hidden + Field + ': ' + Kind + '; ' + Back + 'property ' + Name + ': ' + Kind + ' read ' + Field + (if CanWrite then ' write ' + Field else '');
  Part.Text := Plain + (if Value <> '' then ' default ' + Value else '') + ';';
  if Value <> '' then
    Part.Simpler := [Plain + ';'];
  { one that takes another object by a method makes a copy of it, and has its own; by a field it only points at it }
  if AOwner.IsClass and ((AVisibility = 'published') or not CanWrite or TakesByMethod) then
  begin
    Part.Holds := Kind;
    Part.Access := Hidden + Field + ': ' + Kind + '; function Get' + Field + ': ' + Kind + '; ' + Back + 'property ' + Name + ': ' + Kind + ' read Get' + Field +
      (if CanWrite then ' write ' + Field else '') + ';';
  end;
  { a form leaves out a value that is the default: the library's constructor gave it }
  if (Value <> '') and AOwner.IsClass and not Among(Value, ['0', 'False', '[]', 'nil']) then
    Part.Start := Field + ' := ' + Value + ';';
end;

function TStandIn.ItemClassOf(const ACollection: string): string;
begin
  Result := '';
  { constructor TColumns.Create(AOwner: TGrid); begin inherited Create(TColumn); or, of a TOwnedCollection, (AOwner, TColumn) }
  for var I := 0 to High(FTokens) - 3 do
  begin
    if not (FTokens[I].IsWord('constructor') and SameText(FTokens[I + 1].Text, ACollection) and FTokens[I + 2].IsWord('.')) then
      Continue;
    for var J := I + 4 to High(FTokens) - 4 do
    begin
      if Among(FTokens[J].Text, ['constructor', 'destructor', 'procedure', 'function']) then
        Break;
      if not (FTokens[J].IsWord('inherited') and FTokens[J + 1].IsWord('create') and FTokens[J + 2].IsWord('(')) then
        Continue;
      var Last := J + 3;
      while (Last < High(FTokens)) and not FTokens[Last].IsWord(')') and not FTokens[Last].IsWord(';') do
        Inc(Last);
      if FTokens[Last].IsWord(')') and (FTokens[Last - 1].Kind = tkIdentifier) and Among(FTokens[Last - 2].Text, ['(', ',']) then
        Exit(FTokens[Last - 1].Text);
    end;
  end;
end;

{ Add, Insert and Items of a collection are the collection's own }
procedure TStandIn.KeepItems(ACollection: TStandInPart);
begin
  for var Part in FParts do
  begin
    if (Part.Owner <> ACollection) or (Length(Part.Body) < 3) or not Part.Body[2].StartsWith('  Result := System.Default(') then
      Continue;
    var Heading := Part.Body[0];
    var Found := TRegEx.Match(Heading, '^function \w+\.Add: (\w+);', [roIgnoreCase]);
    if Found.Success then
      Part.Body[2] := '  Result := ' + Found.Groups[1].Value + '(inherited Add);';
    Found := TRegEx.Match(Heading, '^function \w+\.Insert\((?:const )?(\w+): Integer\): (\w+);', [roIgnoreCase]);
    if Found.Success then
      Part.Body[2] := '  Result := ' + Found.Groups[2].Value + '(inherited Insert(' + Found.Groups[1].Value + '));';
    Found := TRegEx.Match(Heading, '^function \w+\.GetFItemsKept\((?:const )?(\w+): Integer\): (\w+);', [roIgnoreCase]);
    if Found.Success then
      Part.Body[2] := '  Result := ' + Found.Groups[2].Value + '(inherited Items[' + Found.Groups[1].Value + ']);';
  end;
end;

procedure TStandIn.GiveObjects;
begin
  for var Part in FParts do
    if (Part.Kind = pkHead) and Part.IsClass and Among(BaseOf(Part.Name), ['TCollection', 'TOwnedCollection']) and (ItemClassOf(Part.Name) <> '') then
      KeepItems(Part);
  for var Part in FParts do
  begin
    var Base := if Part.Holds = '' then '' else BaseOf(Part.Holds);
    if Among(Base, ['TCollection', 'TOwnedCollection']) then
    begin
      var ItemClass := ItemClassOf(Part.Holds);
      if ItemClass = '' then
        Continue;
      var Collection := 'F' + Part.Name + 'Kept';
      Part.Text := Part.Access;
      Part.Simpler := nil;
      { made by the platform's constructor: the library's own does nothing here }
      Part.Body := ['function ' + Part.Owner.Name + '.Get' + Collection + ': ' + Part.Holds + ';', 'begin', '  if ' + Collection + ' = nil then', '  begin',
        '    ' + Collection + ' := ' + Part.Holds + '(' + Part.Holds + '.NewInstance);',
        '    ' + Base + '(' + Collection + ').Create(' + (if SameText(Base, 'TOwnedCollection') then 'Self, ' else '') + ItemClass + ');', '  end;',
        '  Result := ' + Collection + ';', 'end;', ''];
      Continue;
    end;
    if (Part.Holds = '') or SameText(Part.Holds, 'TPersistent') or not SameText(BaseOf(Part.Holds), 'TPersistent') then
      Continue;
    var Field := 'F' + Part.Name + 'Kept';
    Part.Text := Part.Access;
    Part.Simpler := nil;
    { without its constructor: nobody knows what that one wants }
    Part.Body := ['function ' + Part.Owner.Name + '.Get' + Field + ': ' + Part.Holds + ';', 'begin', '  if ' + Field + ' = nil then',
      '    ' + Field + ' := ' + Part.Holds + '(' + Part.Holds + '.NewInstance);', '  Result := ' + Field + ';', 'end;', ''];
  end;
end;

function TStandIn.Starting(AOwner: TStandInPart): TArray<TStandInPart>;
begin
  Result := nil;
  for var Part in FParts do
    if (Part.Owner = AOwner) and not Part.IsGone and (Part.Start <> '') and (Pos(' default ', Part.Text) > 0) then
      Result := Result + [Part];
end;

{ ---- writing ---- }

function TStandIn.UnitText: string;
begin
  var Lines := autofree TStringList.Create;
  FLines.Clear;
  FBodyLines.Clear;
  var Put: reference to procedure(const AText: string; APart: TStandInPart);
  Put := procedure(const AText: string; APart: TStandInPart)
    begin
      Lines.Add(AText);
      FLines.Add(APart);
    end;
  Put('{ made by lumi migrate: what the library''s unit declares, with nothing behind it. A property holds its value, a method does', nil);
  Put('  nothing, a function gives nothing: fill in what the application needs. }', nil);
  Put('unit ' + FName + ';', nil);
  Put('', nil);
  Put('interface', nil);
  Put('', nil);
  FUsesLine := Lines.Count + 2;
  if FUses.Count > 0 then
  begin
    Put('uses', nil);
    for var I := 0 to FUses.Count - 1 do
      Put('  ' + FUses[I] + (if I < FUses.Count - 1 then ',' else ';'), nil);
    Put('', nil);
  end;
  var Section := '';
  var Visibility := '';
  for var Part in FParts do
  begin
    if Part.IsGone or (Assigned(Part.Owner) and Part.Owner.IsGone) then
      Continue;
    if (Part.Section <> Section) and (Part.Section <> '') then
      Put(Part.Section, nil);
    Section := Part.Section;
    if Part.Kind = pkHead then
      Visibility := '';
    if (Part.Kind = pkMember) and not Part.Owner.IsInterface and (Part.Visibility <> Visibility) and (Part.Visibility <> '') then
    begin
      Visibility := Part.Visibility;
      Put('  ' + Visibility, nil);
    end;
    if (Part.Kind = pkEnd) and (Length(Starting(Part.Owner)) > 0) then
      Put('    public class function NewInstance: TObject; override;', nil);
    Put((if Part.Kind = pkMember then '    ' else '  ') + Part.Text, Part);
  end;
  Put('', nil);
  Put('implementation', nil);
  Put('', nil);
  for var Part in FParts do
    if not Part.IsGone and not (Assigned(Part.Owner) and Part.Owner.IsGone) then
      for var Text in Part.Body do
      begin
        FBodyLines.AddOrSetValue(Lines.Count, True);
        Put(Text, Part);
      end;
  { before any constructor, so that one of a class on it has the last word }
  for var Part in FParts do
    if (Part.Kind = pkHead) and not Part.IsGone and (Length(Starting(Part)) > 0) then
    begin
      Put('class function ' + Part.Name + '.NewInstance: TObject;', nil);
      Put('begin', nil);
      Put('  Result := inherited NewInstance;', nil);
      for var Item in Starting(Part) do
        Put('  ' + Part.Name + '(Result).' + Item.Start, Item);
      Put('end;', nil);
      Put('', nil);
    end;
  Put('end.', nil);
  Result := Lines.Text;
end;

procedure TStandIn.TakeOut(APart: TStandInPart);
begin
  if APart.IsGone then
    Exit;
  APart.IsGone := True;
  FGone.Add((if Assigned(APart.Owner) then APart.Owner.Name + '.' else '') + APart.Name);
  { a class that is out takes its announcement with it }
  if APart.IsClass or APart.IsInterface then
    for var Other in FParts do
      if (Other.Base = 'forward') and SameText(Other.Name, APart.Name) then
        Other.IsGone := True;
end;

function TStandIn.KeyOf(APart: TStandInPart): string;
begin
  { declared on the way to the platform's class: that one has no say in it, and neither have other classes }
  if Assigned(Declares) and Assigned(APart.Owner) and Declares(APart.Owner.Base, APart.Name) then
    Exit(LowerCase(APart.Name + '|' + APart.Owner.Name + '|'));
  Result := LowerCase(APart.Name + '|' + (if Assigned(BaseOf) and Assigned(APart.Owner) then BaseOf(APart.Owner.Base) else ''));
end;

procedure TStandIn.LeaveOut(AAbsent: TStrings);
begin
  for var Part in FParts do
    if Part.IsShown and (Part.Kind = pkMember) and (AAbsent.IndexOf(KeyOf(Part)) >= 0) then
      TakeOut(Part);
end;

function TStandIn.ShownProperties: TArray<string>;
begin
  Result := nil;
  var Seen := autofree TStringList.Create;
  Seen.Sorted := True;
  for var Part in FParts do
    if Part.IsShown and (Part.Kind = pkMember) and (Seen.IndexOf(KeyOf(Part)) < 0) then
    begin
      Seen.Add(KeyOf(Part));
      Result := Result + [KeyOf(Part)];
    end;
end;

{ the next plainer form of a part, or out; False: it is out already }
function TStandIn.Weaken(APart: TStandInPart): Boolean;
begin
  if APart.IsGone then
    Exit(False);
  Result := True;
  if Length(APart.Simpler) = 0 then
  begin
    TakeOut(APart);
    Exit;
  end;
  { an override that was none has no "inherited" either }
  if Pos(' override;', APart.Text) > 0 then
    APart.Body := APart.PlainBody;
  APart.Text := APart.Simpler[0];
  APart.Simpler := Copy(APart.Simpler, 1, MaxInt);
  { a class whose base is not there: on one like it, before the plainest }
  if (APart.Kind = pkHead) and APart.Text.EndsWith('(TComponent)') and Assigned(LikeOf) and not APart.IsShown then
  begin
    APart.IsShown := True;
    var Like := LikeOf(APart.Base);
    if Like <> '' then
    begin
      APart.Simpler := [APart.Text];
      APart.Text := APart.Text.Replace('(TComponent)', '(' + Like + ')');
      var Home := Copy(Like, 1, Like.LastIndexOf('.'));
      if FUses.IndexOf(Home) < 0 then
        FUses.Insert(0, Home);
    end;
  end;
end;

{ AName is a word of AText }
function Names(const AText, AName: string): Boolean;
begin
  var Text := LowerCase(AText);
  var Name := LowerCase(AName);
  var At := Pos(Name, Text);
  while At > 0 do
  begin
    var Behind := At + Length(Name);
    if ((At = 1) or not CharInSet(Text[At - 1], ['a'..'z', '0'..'9', '_', '.', '&'])) and
      ((Behind > Length(Text)) or not CharInSet(Text[Behind], ['a'..'z', '0'..'9', '_'])) then
      Exit(True);
    At := Pos(Name, Text, Behind);
  end;
  Result := False;
end;

function TStandIn.Blame(ALine: Integer; const AMessage: string): Boolean;
begin
  Result := False;
  { a unit that is not there }
  var Missing := Pos('find unit ', AMessage);
  if Missing > 0 then
  begin
    var Name := Copy(AMessage, Missing + 10, MaxInt).Split([' '])[0];
    for var I := FUses.Count - 1 downto 0 do
      if SameText(FUses[I], Name) then
      begin
        FUses.Delete(I);
        Result := True;
      end;
    Exit;
  end;
  { a name that is not there: all that says it, at once. A parameter or a field may have the name too, in brackets it is a value }
  Missing := Pos('(5000) Identifier not found "', AMessage);
  if Missing > 0 then
  begin
    var Name := Copy(AMessage, Missing + 29, MaxInt).Split(['"'])[0];
    for var Part in FParts do
      while not Part.IsGone and not (Assigned(Part.Owner) and Part.Owner.IsGone) and (Part.Kind <> pkEnd) and Names(Part.Text, Name) and
        not SameText(Part.Name, Name) do
        Result := Weaken(Part) or Result;
    if Result then
      Exit;
  end;
  if (ALine < 1) or (ALine > FLines.Count) then
    Exit;
  var Part := FLines[ALine - 1];
  if Part = nil then
    Exit;
  if FBodyLines.ContainsKey(ALine - 1) and (Length(Part.PlainBody) > 0) and (Length(Part.PlainBody) < Length(Part.Body)) then
  begin
    Part.Body := Part.PlainBody;
    Exit(True);
  end;
  if Part.Kind = pkEnd then
    Part := Part.Owner;
  { a property of the base's that is not there: neither for the other classes on that base }
  if Part.IsShown and (Part.Kind = pkMember) and (Pos('(3109)', AMessage) > 0) then
  begin
    var Key := KeyOf(Part);
    FAbsent.Add(Key);
    LeaveOut(FAbsent);
    Exit(True);
  end;
  Result := Weaken(Part);
end;

end.
