unit Migrate.Source.ShortText;

{ Days: array[1..7] of string[2] = ('일', ..): a letter outside ASCII is one place of two in Delphi's code page and three
  bytes here, so the constant does not compile. It is a string here. A field or a variable without a value keeps its
  length: what it takes is written when the program runs }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Lexer, Migrate.Sources;
{$ENDREGION}

type
  TShortTextCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

function HasWideLetter(const AText: string): Boolean;
begin
  for var Letter in AText do
    if Ord(Letter) > 127 then
      Exit(True);
  Result := False;
end;

procedure TShortTextCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := 0 to High(Tokens) - 5 do
  begin
    if not (Tokens[I].IsWord('string') and Tokens[I + 1].IsWord('[') and Tokens[I + 3].IsWord(']') and Tokens[I + 4].IsWord('=')) then
      Continue;
    var At := I + 5;
    var Wide := False;
    while (At < High(Tokens)) and not Tokens[At].IsWord(';') do
    begin
      Wide := Wide or HasWideLetter(Tokens[At].Text);
      Inc(At);
    end;
    if Wide then
      ASource.Edit(I + 1, I + 3, '');
  end;
end;

initialization
  RegisterSource(smEnd, 250, TShortTextCase.Create);
end.
