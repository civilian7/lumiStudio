unit Migrate.Source.ManualDock;

{ Form1.ManualDock(Panel1, nil, alClient): a form shown inside another control. Here a form is put into a control by its
  Parent; what docks and is dragged out again is Vcl.Dock's }

interface

implementation

{$REGION 'uses'}
uses
  Insight.Lexer, Migrate.Sources;
{$ENDREGION}

type
  TManualDockCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TManualDockCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := (if ASource.IsProgram then 1 else ASource.ImplementationToken) to High(Tokens) - 3 do
  begin
    if not Tokens[I].IsWord('ManualDock') or not Tokens[I + 1].IsWord('(') or ASource.IsDeclaredByProject('ManualDock') then
      Continue;
    var First := StartOfName(Tokens, I);
    var Last := ASource.Matching(I + 1);
    if (First < 1) or not ASource.IsStatement(First) or not Among(ASource.After(Last).Text, [';', 'end', 'else', 'until']) then
    begin
      ASource.ToDo(I, 'ManualDock', 'put into a control by its Parent here: what it answers is asked');
      Continue;
    end;
    { the control, the one it goes beside, how it is aligned }
    var Commas: TArray<Integer> := [];
    var At := I + 2;
    while At < Last do
    begin
      if Tokens[At].IsWord('(') or Tokens[At].IsWord('[') then
        At := ASource.Matching(At)
      else if Tokens[At].IsWord(',') then
        Commas := Commas + [At];
      Inc(At);
    end;
    ASource.Check(I, 'ManualDock', 'its Parent is set: it stays there and is not dragged out; a border it has is seen (BorderStyle := bsNone)');
    if Length(Commas) < 2 then
    begin
      ASource.Edit(I, I + 1, 'Parent := ');
      ASource.Edit(if Commas = nil then Last else Commas[0], Last, '');
      Continue;
    end;
    var Owner := '';
    for var J := First to I - 1 do
      Owner := Owner + Tokens[J].Text;
    var Side := '';
    for var J := Commas[1] + 1 to Last - 1 do
      Side := Side + Tokens[J].Text;
    if First = I then
      ASource.Edit(I, I + 1, 'begin Parent := ')
    else
    begin
      ASource.Edit(First, First, 'begin ' + Tokens[First].Text);
      ASource.Edit(I, I + 1, 'Parent := ');
    end;
    ASource.Edit(Commas[0], Last, '; ' + Owner + 'Align := ' + Side + '; end');
  end;
end;

initialization
  RegisterSource(smMembers, 200, TManualDockCase.Create);
end.
