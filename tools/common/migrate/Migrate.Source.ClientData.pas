unit Migrate.Source.ClientData;

{ Open of a TClientDataSet asked its provider for the rows. A data set in memory is filled from the query, which has the
  parameters and the SQL as well (Migrate.Objects.ClientData found it on the form) }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Lexer, Migrate.Sources;
{$ENDREGION}

type
  TClientDataSourceCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TClientDataSourceCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := ASource.ImplementationToken to High(Tokens) - 2 do
  begin
    if (Tokens[I].Kind <> tkIdentifier) or not Tokens[I + 1].IsWord('.') then
      Continue;
    var Query := ASource.QueryOf(I);
    if Query = '' then
      Continue;
    { MainForm.Table: the query is the same form's }
    var First := I;
    var Table := Tokens[I].Text;
    if Tokens[I - 1].IsWord('.') then
    begin
      First := I - 2;
      Table := Tokens[First].Text + '.' + Table;
      Query := Tokens[First].Text + '.' + Query;
    end;
    var Member := I + 2;
    if Tokens[Member].IsWord('Params') then
      ASource.Edit(First, Member, Query + '.Params')
    else if Tokens[Member].IsWord('CommandText') then
      ASource.Edit(First, Member, Query + '.SQL.Text')
    else if ASource.IsStatement(First) then
    begin
      var Last := ASource.EndOfStatement(First);
      if Tokens[Member].IsWord('FetchParams') and (Last = Member) then
        ASource.CommentOut(First, Last)
      else if ((Last = Member) and (Tokens[Member].IsWord('Open') or Tokens[Member].IsWord('Refresh'))) or
        ((Last = Member + 2) and Tokens[Member].IsWord('Active') and Tokens[Member + 1].IsWord(':=') and Tokens[Last].IsWord('True')) then
      begin
        ASource.Edit(First, Last, 'begin ' + Query + '.Open; ' + Table + '.Data := ' + Query + '.Data; ' + Query + '.Close end');
        ASource.Check(First, 'TClientDataSet.' + Tokens[Member].Text, 'all rows are read from the query, then it is closed');
      end;
    end;
  end;
end;

initialization
  RegisterSource(smMembers, 150, TClientDataSourceCase.Create);
end.
