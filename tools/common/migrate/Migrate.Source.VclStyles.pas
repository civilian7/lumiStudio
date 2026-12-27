unit Migrate.Source.VclStyles;

{ an application that lets its user choose a VCL style: the themes are what there is to choose from here }

interface

implementation

{$REGION 'uses'}
uses
  Insight.Lexer, Migrate.Sources;
{$ENDREGION}

type
  TVclStylesCase = class(TSourceCase)
  private
    procedure TakeSetStyle(ASource: TSourceText; AToken: Integer);
  public
    procedure Convert(ASource: TSourceText); override;
  end;

const
  Manager = 'TThemeManager.Instance.';

{ TStyleManager.SetStyle(Name), TrySetStyle(Name) }
procedure TVclStylesCase.TakeSetStyle(ASource: TSourceText; AToken: Integer);
begin
  var Tokens := ASource.Tokens;
  var Subject := 'TStyleManager.' + Tokens[AToken + 2].Text;
  if not ASource.After(AToken + 2).IsWord('(') then
    Exit;
  var Close := ASource.Matching(AToken + 3);
  { a style by its name is one of Delphi's: none of them is here }
  if ASource.IsStatement(AToken) and (Close = AToken + 5) and (Tokens[AToken + 4].Kind = tkString) then
  begin
    if ASource.CommentOut(AToken, ASource.EndOfStatement(AToken)) then
      ASource.Check(AToken, Subject, 'no VCL styles: ' + Manager + 'SetByName with a theme of lumi''s');
    Exit;
  end;
  var HasOneArgument := True;
  var Depth := 0;
  for var I := AToken + 4 to Close - 1 do
    if Tokens[I].IsWord('(') or Tokens[I].IsWord('[') then
      Inc(Depth)
    else if Tokens[I].IsWord(')') or Tokens[I].IsWord(']') then
      Dec(Depth)
    else if (Depth = 0) and Tokens[I].IsWord(',') then
      HasOneArgument := False;
  if ASource.IsStatement(AToken) and HasOneArgument then
    ASource.Edit(AToken, AToken + 2, Manager + 'SetByName')
  else
    ASource.ToDo(AToken, Subject, Manager + 'SetByName, which has no result and leaves an unknown name alone');
end;

procedure TVclStylesCase.Convert(ASource: TSourceText);
begin
  { in a program they are out }
  if ASource.IsProgram then
    Exit;
  var Tokens := ASource.Tokens;
  for var I := 0 to High(Tokens) - 3 do
  begin
    if not (Tokens[I].IsWord('TStyleManager') and Tokens[I + 1].IsWord('.')) or ASource.IsEdited(I) then
      Continue;
    if Tokens[I + 2].IsWord('StyleNames') then
      ASource.Edit(I, I + 2, Manager + 'AvailableThemes')
    else if Tokens[I + 2].IsWord('SetStyle') or Tokens[I + 2].IsWord('TrySetStyle') then
      TakeSetStyle(ASource, I)
    else if Tokens[I + 2].IsWord('ActiveStyle') and Tokens[I + 3].IsWord('.') and ASource.After(I + 3).IsWord('Name') then
      ASource.Edit(I, I + 4, Manager + 'GetCurrentName')
    else if Tokens[I + 2].IsWord('LoadFromFile') then
      ASource.ToDo(I, 'TStyleManager.LoadFromFile', 'a .vsf is not read here: a theme is a JSON file, ' + Manager + 'LoadFromFile');
  end;
end;

initialization
  RegisterSource(smMembers, 130, TVclStylesCase.Create);
end.
