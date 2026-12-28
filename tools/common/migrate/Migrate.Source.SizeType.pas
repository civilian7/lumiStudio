unit Migrate.Source.SizeType;

{ Delphi's Windows.SIZE (a struct, the same layout as TSize): here only TSize is declared, SIZE is not, since it would
  hide System.Types' function Size. Only where it names a type (after a colon, before ';', ')', ',' or 'of'), never a
  variable or field named Size or sIZE }

interface

implementation

{$REGION 'uses'}
uses
  Insight.Lexer, Migrate.Sources;
{$ENDREGION}

type
  TSizeTypeCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TSizeTypeCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := 1 to High(Tokens) - 1 do
    if Tokens[I].IsWord('SIZE') and (Tokens[I - 1].IsWord(':') or Tokens[I - 1].IsWord('of')) and
      (Tokens[I + 1].IsWord(';') or Tokens[I + 1].IsWord(')') or Tokens[I + 1].IsWord(',') or Tokens[I + 1].IsWord('=')) then
      ASource.Edit(I, I, 'TSize');
end;

initialization
  RegisterSource(smEnd, 265, TSizeTypeCase.Create);
end.
