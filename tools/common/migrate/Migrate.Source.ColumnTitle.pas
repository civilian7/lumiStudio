unit Migrate.Source.ColumnTitle;

{ Grid.Columns[I].Title.Caption: the title of a column is a text here, so it is Grid.Columns[I].Title. The Column a
  grid's event gives keeps Title.Caption }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Lexer, Migrate.Sources;
{$ENDREGION}

type
  TColumnTitleCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TColumnTitleCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := 0 to High(Tokens) - 6 do
  begin
    if not (Tokens[I].IsWord('Columns') and Tokens[I + 1].IsWord('[')) then
      Continue;
    var Last := ASource.Matching(I + 1);
    if (Last + 4 <= High(Tokens)) and Tokens[Last + 1].IsWord('.') and Tokens[Last + 2].IsWord('Title') and Tokens[Last + 3].IsWord('.') and
      Tokens[Last + 4].IsWord('Caption') then
      ASource.Edit(Last + 3, Last + 4, '');
  end;
end;

initialization
  RegisterSource(smEnd, 260, TColumnTitleCase.Create);
end.
