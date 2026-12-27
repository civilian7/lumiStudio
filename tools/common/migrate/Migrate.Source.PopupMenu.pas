unit Migrate.Source.PopupMenu;

{ PopupMenu.Items[0], Edit1.PopupMenu.OnPopup: a control's PopupMenu is a TComponent here, for its unit knows no menus.
  What is asked of it is asked of a TPopupMenu }

interface

implementation

{$REGION 'uses'}
uses
  Insight.Lexer, Migrate.Sources;
{$ENDREGION}

type
  TPopupMenuCase = class(TSourceCase)
  public
    procedure Convert(ASource: TSourceText); override;
  end;

procedure TPopupMenuCase.Convert(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  { a variable of that name has a class of its own; without the unit the class has no name }
  var KnowsMenus := False;
  for var I := 0 to High(Tokens) - 1 do
  begin
    if Tokens[I].IsWord('PopupMenu') and (Tokens[I + 1].IsWord(':') or Tokens[I + 1].IsWord(',')) then
      Exit;
    KnowsMenus := KnowsMenus or Tokens[I].IsWord('Menus');
  end;
  if not KnowsMenus or ASource.IsDeclaredByProject('PopupMenu') then
    Exit;
  for var I := ASource.ImplementationToken to High(Tokens) - 2 do
  begin
    if not Tokens[I].IsWord('PopupMenu') or not Tokens[I + 1].IsWord('.') then
      Continue;
    { Self.Edit1.PopupMenu }
    var First := I;
    while (First > 1) and Tokens[First - 1].IsWord('.') and (Tokens[First - 2].Kind = tkIdentifier) do
      Dec(First, 2);
    if (First > 0) and (Tokens[First - 1].IsWord('.') or Tokens[First - 1].IsWord('^')) then
      Continue;
    if First = I then
      ASource.Edit(I, I, 'TPopupMenu(PopupMenu)')
    else
    begin
      ASource.Edit(First, First, 'TPopupMenu(' + Tokens[First].Text);
      ASource.PutAfter(I, ')');
    end;
  end;
end;

initialization
  RegisterSource(smMembers, 180, TPopupMenuCase.Create);
end.
