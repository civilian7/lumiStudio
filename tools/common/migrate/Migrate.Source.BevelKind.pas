unit Migrate.Source.BevelKind;

{ BevelKind := bkNone: a bitmap button's Kind has a bkNone as well, so here the control's stands behind its type }

interface

implementation

{$REGION 'uses'}
uses
  Migrate.Sources;
{$ENDREGION}

type
  TBevelKindCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TBevelKindCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := 0 to High(Tokens) - 2 do
    if Tokens[I].IsWord('BevelKind') and (Tokens[I + 1].IsWord(':=') or Tokens[I + 1].IsWord('=') or Tokens[I + 1].IsWord('<>')) and
      Tokens[I + 2].IsWord('bkNone') then
      ASource.Edit(I + 2, I + 2, 'TBevelKind.bkNone');
end;

initialization
  RegisterSource(smMembers, 120, TBevelKindCase.Create);
end.
