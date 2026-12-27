unit Migrate.Source.ModuleHandle;

{ LoadCursor(HInstance, 'PEN') in a unit: Delphi's HInstance is the module the unit is in, a package or the program. Here it
  is the program's always, and what the package brings with it would not be found: the module of a class of the unit }

interface

implementation

{$REGION 'uses'}
uses
  Insight.Lexer, Migrate.Sources;
{$ENDREGION}

type
  TModuleHandleCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TModuleHandleCase.Convert(ASource: TSourceText);
begin
  if ASource.IsProgram then
    Exit;
  var Tokens := ASource.Tokens;
  { a parameter or a field of the name in this very unit; one in another unit is nobody's business here }
  for var I := 1 to High(Tokens) do
    if Tokens[I].IsWord(':') and Tokens[I - 1].IsWord('HInstance') then
      Exit;
  var OwnClass := '';
  for var I := 0 to High(Tokens) - 3 do
  begin
    { a whole class, not class of, class; or class helper }
    if (OwnClass = '') and (Tokens[I].Kind = tkIdentifier) and Tokens[I + 1].IsWord('=') and Tokens[I + 2].IsWord('class') and
      not Among(Tokens[I + 3].Text, ['of', ';', 'helper']) then
      OwnClass := Tokens[I].Text;
    { the first argument: that is where resources are asked for. A window's class takes it among others }
    if (I < 2) or (OwnClass = '') or not Tokens[I].IsWord('HInstance') or not Tokens[I - 1].IsWord('(') or not Tokens[I + 1].IsWord(',') then
      Continue;
    ASource.Edit(I, I, 'FindClassHInstance(' + OwnClass + ')');
    ASource.Need('FindClassHInstance');
  end;
end;

initialization
  RegisterSource(smNames, 100, TModuleHandleCase.Create);
end.
