unit Migrate.Source.MenuComponents;

{ Components[I] as TMenuItem: a menu's items are no components here, so such a cast does not compile. It is made of a
  TObject, which says at run time that it is none; whoever looked for an item there has to look in the menu }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Lexer, Migrate.Sources;
{$ENDREGION}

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

procedure TMenuComponentsCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  if ASource.IsDeclaredByProject('TMenuItem') then
    Exit;
  var IsTold := False;
  for var I := 4 to High(Tokens) - 1 do
  begin
    if not Tokens[I + 1].IsWord('TMenuItem') or not (Tokens[I].IsWord('as') or Tokens[I].IsWord('is')) then
      Continue;
    { (Components[J]) as well }
    var Last := I - 1;
    while (Last > 0) and Tokens[Last].IsWord(')') do
      Dec(Last);
    if not Tokens[Last].IsWord(']') then
      Continue;
    var Name := Opening(Tokens, Last) - 1;
    if (Name < 0) or not Tokens[Name].IsWord('Components') then
      Continue;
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
      ASource.ToDo(I, 'Components', 'a menu item is no component here and is never among them: look for it in the menu''s Items');
    IsTold := True;
  end;
end;

initialization
  RegisterSource(smMembers, 160, TMenuComponentsCase.Create);
end.
