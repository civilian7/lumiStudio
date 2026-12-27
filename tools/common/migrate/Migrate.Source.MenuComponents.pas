unit Migrate.Source.MenuComponents;

{ Components[I] as TMenuItem, TMenuItem(FindComponent('Open1')): a menu's items are no components here, so such a cast does not compile. It is made of a
  TObject, which says at run time that it is none; whoever looked for an item there has to look in the menu }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Lexer, Migrate.Sources;
{$ENDREGION}

const
  NotThere = 'a menu item is no component here and is never among them: look for it in the menu''s Items';

type
  TMenuComponentsCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

{ the "(" or "[" that the token AToken closes; -1 none }
function Opening(const ATokens: TArray<TToken>; AToken: Integer): Integer;
begin
  var Depth := 0;
  for var I := AToken downto 0 do
    if ATokens[I].IsWord(')') or ATokens[I].IsWord(']') then
      Inc(Depth)
    else if ATokens[I].IsWord('(') or ATokens[I].IsWord('[') then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(I);
    end;
  Result := -1;
end;

{ the "(" or "[" at AToken belongs to the name before it: Find(X), Items[X]; not that of if (X) }
function IsOfName(const ATokens: TArray<TToken>; AToken: Integer): Boolean;
begin
  Result := (AToken > 0) and (ATokens[AToken - 1].Kind = tkIdentifier) and
    not Among(ATokens[AToken - 1].Text, ['if', 'while', 'until', 'case', 'of', 'with', 'in', 'is', 'as', 'and', 'or', 'xor', 'not', 'div', 'mod', 'shl', 'shr',
      'to', 'downto', 'then', 'else', 'do', 'begin', 'repeat', 'try', 'finally', 'except', 'raise']);
end;

{ the first token of A.B(C).Components, whose last one is AToken }
function StartOfName(const ATokens: TArray<TToken>; AToken: Integer): Integer;
begin
  Result := AToken;
  while (Result > 1) and ATokens[Result - 1].IsWord('.') do
  begin
    Dec(Result, 2);
    if ATokens[Result].IsWord(')') or ATokens[Result].IsWord(']') then
    begin
      Result := Opening(ATokens, Result);
      if Result < 0 then
        Exit;
      if IsOfName(ATokens, Result) then
        Dec(Result);
    end;
  end;
end;

{ the token AToken ends Components[..] or FindComponent(..) }
function IsLookup(const ATokens: TArray<TToken>; AToken: Integer): Boolean;
begin
  var Name := Opening(ATokens, AToken) - 1;
  Result := (Name >= 0) and ((ATokens[AToken].IsWord(']') and ATokens[Name].IsWord('Components')) or (ATokens[AToken].IsWord(')') and ATokens[Name].IsWord('FindComponent')));
end;

procedure TMenuComponentsCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  if ASource.IsDeclaredByProject('TMenuItem') then
    Exit;
  var IsTold := False;
  { TMenuItem(Form1.FindComponent('Open1')) }
  for var I := 0 to High(Tokens) - 3 do
  begin
    if not Tokens[I].IsWord('TMenuItem') or not Tokens[I + 1].IsWord('(') or ((I > 0) and Tokens[I - 1].IsWord('.')) then
      Continue;
    var Close := ASource.Matching(I + 1);
    if not IsLookup(Tokens, Close - 1) or (StartOfName(Tokens, Opening(Tokens, Close - 1) - 1) <> I + 2) then
      Continue;
    ASource.Edit(I + 1, I + 1, '(TObject(');
    ASource.PutAfter(Close, ')');
    if not IsTold then
      ASource.ToDo(I, 'Components', NotThere);
    IsTold := True;
  end;
  for var I := 4 to High(Tokens) - 1 do
  begin
    if not Tokens[I + 1].IsWord('TMenuItem') or not (Tokens[I].IsWord('as') or Tokens[I].IsWord('is')) then
      Continue;
    { (Components[J]) as well }
    var Last := I - 1;
    while (Last > 0) and Tokens[Last].IsWord(')') do
      Dec(Last);
    if Last < I - 1 then
      if IsLookup(Tokens, I - 1) then
        Last := I - 1;
    if not IsLookup(Tokens, Last) then
      Continue;
    var Name := Opening(Tokens, Last) - 1;
    var First := if Last = I - 1 then StartOfName(Tokens, Name) else Opening(Tokens, I - 1);
    if (First < 0) or ((Last < I - 1) and IsOfName(Tokens, First)) then
      Continue;
    if Last < I - 1 then
      ASource.Edit(First, First, 'TObject(')
    else
    begin
      ASource.Edit(First, First, 'TObject(' + Tokens[First].Text);
      ASource.PutAfter(I - 1, ')');
    end;
    if not IsTold then
      ASource.ToDo(I, 'Components', NotThere);
    IsTold := True;
  end;
end;

initialization
  RegisterSource(smMembers, 160, TMenuComponentsCase.Create);
end.
