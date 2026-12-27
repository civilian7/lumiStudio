unit Migrate.Source.PropType;

{ PropInfo.PropType^: Delphi keeps a pointer to the pointer of a property's type information, here it is the pointer itself }

interface

implementation

{$REGION 'uses'}
uses
  Insight.Lexer, Migrate.Sources;
{$ENDREGION}

type
  TPropTypeCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TPropTypeCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  var NamesUnit := False;
  for var I := 1 to High(Tokens) - 1 do
  begin
    NamesUnit := NamesUnit or Tokens[I].IsWord('TypInfo');
    if NamesUnit and Tokens[I].IsWord('PropType') and Tokens[I - 1].IsWord('.') and Tokens[I + 1].IsWord('^') and not ASource.IsDeclaredByProject('PropType') then
      ASource.Edit(I + 1, I + 1, '');
  end;
end;

initialization
  RegisterSource(smMembers, 210, TPropTypeCase.Create);
end.
