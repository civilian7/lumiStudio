unit Migrate.Source.OldDirectives;

{ words of 16 bits, and a "forward" the interface needs none of }

interface

implementation

{$REGION 'uses'}
uses
  Migrate.Sources;
{$ENDREGION}

type
  TOldDirectivesCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TOldDirectivesCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := 1 to High(Tokens) - 1 do
    if Tokens[I - 1].IsWord(';') and Tokens[I + 1].IsWord(';') and
      (Tokens[I].IsWord('far') or Tokens[I].IsWord('near') or (Tokens[I].IsWord('forward') and (I < ASource.ImplementationToken) and not ASource.IsProgram)) then
      ASource.TakeOut(I, I + 1)
    { Delphi does without the semicolon behind it }
    else if Tokens[I - 1].IsWord(';') and (Tokens[I].IsWord('far') or Tokens[I].IsWord('near')) and (Tokens[I + 1].IsWord('function') or Tokens[I + 1].IsWord('procedure')) then
      ASource.TakeOut(I, I);
end;

initialization
  RegisterSource(smEnd, 300, TOldDirectivesCase.Create);
end.
