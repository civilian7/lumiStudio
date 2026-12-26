unit Migrate.Source.ProgramBody;

{ a program: what Application, TStyleManager and System do not have here }

interface

implementation

{$REGION 'uses'}
uses
  Migrate.Sources;
{$ENDREGION}

type
  TProgramBodyCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TProgramBodyCase.Convert(ASource: TSourceText);
begin
  if not ASource.IsProgram then
    Exit;
  var Tokens := ASource.Tokens;
  for var I := 0 to High(Tokens) - 2 do
    if ASource.IsStatement(I) and Tokens[I + 1].IsWord('.') and (Tokens[I].IsWord('Application') or Tokens[I].IsWord('TStyleManager')) then
    begin
      if Among(Tokens[I + 2].Text, ['initialize', 'createform', 'run', 'title', 'showmainform', 'terminate']) then
        Continue;
      if ASource.CommentOut(I, ASource.EndOfStatement(I)) then
      begin
        var Subject := Tokens[I].Text + '.' + Tokens[I + 2].Text;
        if Tokens[I + 2].IsWord('MainFormOnTaskbar') then
          ASource.Check(I, Subject, 'not here: the line is out')
        else
          ASource.ToDo(I, Subject, 'not here: the line is out');
      end;
    end
    else if ASource.IsStatement(I) and Tokens[I].IsWord('ReportMemoryLeaksOnShutdown') then
      ASource.CommentOut(I, ASource.EndOfStatement(I));
end;

initialization
  RegisterSource(smEnd, 100, TProgramBodyCase.Create);
end.
