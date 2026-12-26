unit Migrate.Source.WinControl;

{ a class of its own on TWinControl: here that is the name for a parent of any kind, the properties are TCustomControl's }

interface

implementation

{$REGION 'uses'}
uses
  Migrate.Sources;
{$ENDREGION}

type
  TWinControlCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TWinControlCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := 0 to High(Tokens) - 3 do
    if Tokens[I].IsWord('=') and Tokens[I + 1].IsWord('class') and Tokens[I + 2].IsWord('(') and Tokens[I + 3].IsWord('TWinControl') then
      ASource.Edit(I + 3, I + 3, 'TCustomControl');
end;

initialization
  RegisterSource(smEnd, 200, TWinControlCase.Create);
end.
