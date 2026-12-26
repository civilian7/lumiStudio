unit Migrate.Source.MenuItem;

{ TMenuItem.Create(Self): an item is of its menu here, and of nobody before it is added }

interface

implementation

{$REGION 'uses'}
uses
  Migrate.Sources;
{$ENDREGION}

type
  TMenuItemCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TMenuItemCase.Convert(ASource: TSourceText);
begin
  if ASource.IsDeclaredByProject('TMenuItem') then
    Exit;
  var Tokens := ASource.Tokens;
  for var I := 0 to High(Tokens) - 5 do
    if Tokens[I].IsWord('TMenuItem') and Tokens[I + 1].IsWord('.') and Tokens[I + 2].IsWord('Create') and Tokens[I + 3].IsWord('(') then
    begin
      var Last := ASource.Matching(I + 3) - 1;
      if (Last > I + 3) and not ((Last = I + 4) and Tokens[Last].IsWord('nil')) then
        ASource.Edit(I + 4, Last, 'nil');
    end;
end;

initialization
  RegisterSource(smMembers, 100, TMenuItemCase.Create);
end.
