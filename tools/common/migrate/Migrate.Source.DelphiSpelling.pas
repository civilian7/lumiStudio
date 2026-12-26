unit Migrate.Source.DelphiSpelling;

{ what Delphi reads and the compiler here does not: a $ without digits, which is 0 there, and an argument of an OLE call
  by a name that is a word of the language, Range(start := 0, end := 9) }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Migrate.Sources, Insight.Lexer;
{$ENDREGION}

type
  TDelphiSpellingCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TDelphiSpellingCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := 1 to High(Tokens) - 1 do
    if Tokens[I].Text = '$' then
    begin
      ASource.Edit(I, I, '$0');
      ASource.Check(I, '$', 'a $ without digits is 0, in Delphi too: a slip of the source''s?');
    end
    else if Tokens[I + 1].IsWord(':=') and (Tokens[I - 1].IsWord('(') or Tokens[I - 1].IsWord(',')) then
      for var Word_ in ['begin', 'case', 'end', 'file', 'for', 'if', 'in', 'object', 'set', 'string', 'to', 'type', 'unit', 'with'] do
        if Tokens[I].IsWord(Word_) then
          ASource.Edit(I, I, '&' + Tokens[I].Text);
end;

initialization
  RegisterSource(smEnd, 400, TDelphiSpellingCase.Create);
end.
