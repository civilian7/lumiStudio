unit Migrate.Source.MdiClient;

{ the main form of an MDI application: the area of its children has no window of its own here, so what the code asked
  Windows about ClientHandle is asked of the form; a child from the list goes into a variable of TForm }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.StrUtils, Insight.Lexer, Migrate.Sources;
{$ENDREGION}

type
  TMdiClientCase = class(TSourceCase)
  private type
    { an argument of a call: its first and its last token }
    TArgument = record
      First, Last: Integer;
    end;
  private
    function Arguments(ASource: TSourceText; AOpen: Integer): TArray<TArgument>;
    { the tokens as they are written }
    function TextOf(ASource: TSourceText; const AArgument: TArgument): string;
    { X.ClientHandle, ClientHandle: 'X.', ''; False: another thing }
    function IsClientHandle(ASource: TSourceText; const AArgument: TArgument; out AForm: string): Boolean;
    { the statement that stands for a message to the client window; '': none }
    function InPlaceOf(ASource: TSourceText; const AForm: string; const AArguments: TArray<TArgument>): string;
    procedure TakeChildren(ASource: TSourceText);
    { ClientHandle <> 0 }
    procedure TakeComparisons(ASource: TSourceText);
    { a window procedure of the code's own put into the client window, to draw its background or to hide its scroll bars }
    procedure TakeWindowProcedures(ASource: TSourceText);
    { if GetWindowRect(ClientHandle, R) then; False: written in another way }
    function TakeCondition(ASource: TSourceText; ACall, AClose: Integer; const AForm, AAssignment: string): Boolean;
  public
    procedure Convert(ASource: TSourceText); override;
  end;

function TMdiClientCase.Arguments(ASource: TSourceText; AOpen: Integer): TArray<TArgument>;
begin
  Result := nil;
  var Tokens := ASource.Tokens;
  var Close := ASource.Matching(AOpen);
  var One: TArgument;
  One.First := AOpen + 1;
  var I := AOpen + 1;
  while I <= Close do
  begin
    if (I = Close) or Tokens[I].IsWord(',') then
    begin
      One.Last := I - 1;
      if One.Last >= One.First then
        Result := Result + [One];
      One.First := I + 1;
    end
    else if Tokens[I].IsWord('(') or Tokens[I].IsWord('[') then
      I := ASource.Matching(I);
    Inc(I);
  end;
end;

function TMdiClientCase.TextOf(ASource: TSourceText; const AArgument: TArgument): string;
begin
  Result := '';
  for var I := AArgument.First to AArgument.Last do
    Result := Result + ASource.Tokens[I].Text;
end;

function TMdiClientCase.IsClientHandle(ASource: TSourceText; const AArgument: TArgument; out AForm: string): Boolean;
begin
  AForm := '';
  Result := ASource.Tokens[AArgument.Last].IsWord('ClientHandle') and ((AArgument.First = AArgument.Last) or ASource.Tokens[AArgument.Last - 1].IsWord('.'));
  if not Result then
    Exit;
  var Before := AArgument;
  Dec(Before.Last);
  AForm := TextOf(ASource, Before);
end;

function TMdiClientCase.InPlaceOf(ASource: TSourceText; const AForm: string; const AArguments: TArray<TArgument>): string;
begin
  Result := '';
  if Length(AArguments) <> 4 then
    Exit;
  var Message_ := TextOf(ASource, AArguments[1]);
  if SameText(Message_, 'WM_MDICASCADE') then
    Result := AForm + 'Cascade'
  else if SameText(Message_, 'WM_MDIICONARRANGE') then
    Result := AForm + 'ArrangeIcons'
  else if SameText(Message_, 'WM_MDINEXT') and (TextOf(ASource, AArguments[2]) = '0') then
    Result := AForm + (if TextOf(ASource, AArguments[3]) = '0' then 'Next' else 'Previous')
  else if SameText(Message_, 'WM_MDITILE') then
  begin
    var How := TextOf(ASource, AArguments[2]);
    if SameText(How, 'MDITILE_HORIZONTAL') or (How = '1') then
      Result := 'begin ' + AForm + 'TileMode := tbHorizontal; ' + AForm + 'Tile end'
    else if SameText(How, 'MDITILE_VERTICAL') or (How = '0') then
      Result := 'begin ' + AForm + 'TileMode := tbVertical; ' + AForm + 'Tile end';
  end;
end;

{ Form := MDIChildren[I]: Delphi's are of TForm, here they are of TCustomForm }
procedure TMdiClientCase.TakeChildren(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := 1 to High(Tokens) - 1 do
  begin
    var Last := I;
    if Tokens[I].IsWord('MDIChildren') and Tokens[I + 1].IsWord('[') then
      Last := ASource.Matching(I + 1)
    else if not Tokens[I].IsWord('ActiveMDIChild') then
      Continue;
    var First := I;
    while (First > 2) and Tokens[First - 1].IsWord('.') and (Tokens[First - 2].Kind = tkIdentifier) do
      Dec(First, 2);
    if Tokens[First - 1].IsWord(':=') and MatchText(ASource.After(Last).Text, [';', 'end', 'else']) then
      ASource.PutAfter(Last, ' as TForm');
  end;
end;

procedure TMdiClientCase.TakeComparisons(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  for var I := 0 to High(Tokens) - 2 do
    if Tokens[I].IsWord('ClientHandle') and (Tokens[I + 1].IsWord('=') or Tokens[I + 1].IsWord('<>')) and (Tokens[I + 2].Text = '0') then
    begin
      ASource.Edit(I, I, 'MdiClient');
      ASource.Edit(I + 2, I + 2, 'nil');
    end;
end;

procedure TMdiClientCase.TakeWindowProcedures(ASource: TSourceText);
begin
  var Tokens := ASource.Tokens;
  var IsTold := False;
  for var I := 1 to High(Tokens) - 1 do
  begin
    if not Tokens[I + 1].IsWord('(') or ASource.IsEdited(I) then
      Continue;
    var IsGet := MatchText(Tokens[I].Text, ['GetWindowLong', 'GetWindowLongW', 'GetWindowLongPtr', 'GetWindowLongPtrW']);
    var IsSet := MatchText(Tokens[I].Text, ['SetWindowLong', 'SetWindowLongW', 'SetWindowLongPtr', 'SetWindowLongPtrW']);
    var IsCall := MatchText(Tokens[I].Text, ['CallWindowProc', 'CallWindowProcW']);
    if not (IsGet or IsSet or IsCall) then
      Continue;
    var Given := Arguments(ASource, I + 1);
    var Place := if IsCall then 1 else 0;
    var Form: string;
    if (Length(Given) <= Place) or not IsClientHandle(ASource, Given[Place], Form) then
      Continue;
    { the statement it is all of, or the right side of }
    var First := I;
    while (First > 0) and not ASource.IsStatement(First) and not MatchText(Tokens[First].Text, ['if', 'while', 'until', 'for', 'case', 'with', ';', 'then', 'do']) do
      Dec(First);
    if ASource.IsStatement(First) and (Tokens[First].Kind = tkIdentifier) and ASource.CommentOut(First, ASource.EndOfStatement(First)) then
    begin
      if IsSet and not IsTold then
        ASource.ToDo(I, Tokens[I].Text, 'the area of the children has no window: MDIBackground is its picture, MdiClient the control');
      IsTold := IsTold or IsSet;
    end
    else if IsGet then
      ASource.Edit(I, ASource.Matching(I + 1), '0');
  end;
end;

function TMdiClientCase.TakeCondition(ASource: TSourceText; ACall, AClose: Integer; const AForm, AAssignment: string): Boolean;
begin
  var Tokens := ASource.Tokens;
  Result := (ACall > 0) and Tokens[ACall - 1].IsWord('if') and ASource.After(AClose).IsWord('then');
  if not Result then
    Exit;
  var Body := AClose + 2;
  if Tokens[Body].IsWord('begin') then
    ASource.PutAfter(Body, ' ' + AAssignment + ';')
  else
  begin
    { one statement without another in it: into a block }
    var Last := ASource.EndOfStatement(Body);
    Result := Tokens[Body].Kind = tkIdentifier;
    if not Result then
      Exit;
    ASource.PutAfter(AClose + 1, ' begin ' + AAssignment + ';');
    ASource.PutAfter(Last, ' end');
  end;
  ASource.Edit(ACall, AClose, AForm + 'MdiClient <> nil');
end;

procedure TMdiClientCase.Convert(ASource: TSourceText);
begin
  if not ASource.IsDeclaredByProject('MDIChildren') then
    TakeChildren(ASource);
  if ASource.IsDeclaredByProject('ClientHandle') then
    Exit;
  var Tokens := ASource.Tokens;
  { the places that end a lock, and whether each lock of this unit is one of the client window }
  var Ends: TArray<Integer> := nil;
  var IsLocked := False;
  var IsOther := False;
  for var I := 0 to High(Tokens) - 2 do
  begin
    if not Tokens[I + 1].IsWord('(') or not MatchText(Tokens[I].Text, ['GetWindowRect', 'GetClientRect', 'InvalidateRect', 'LockWindowUpdate', 'SendMessage', 'PostMessage']) then
      Continue;
    var Given := Arguments(ASource, I + 1);
    if Given = nil then
      Continue;
    var Close := ASource.Matching(I + 1);
    var IsLock := Tokens[I].IsWord('LockWindowUpdate');
    if IsLock and (TextOf(ASource, Given[0]) = '0') then
    begin
      if ASource.IsStatement(I) then
        Ends := Ends + [I]
      else
        IsOther := True;
      Continue;
    end;
    var Form: string;
    var IsOfClient := IsClientHandle(ASource, Given[0], Form);
    if IsOfClient and (Length(Given) = 2) and not ASource.IsStatement(I) and (Tokens[I].IsWord('GetWindowRect') or Tokens[I].IsWord('GetClientRect')) and
      TakeCondition(ASource, I, Close, Form, TextOf(ASource, Given[1]) + ' := ' + Form + (if Tokens[I].IsWord('GetWindowRect') then 'MDIAreaScreenRect' else 'MdiClient.ClientRect')) then
      Continue;
    if not IsOfClient or not ASource.IsStatement(I) then
    begin
      IsOther := IsOther or IsLock;
      Continue;
    end;
    var Text := '';
    if IsLock then
    begin
      IsLocked := True;
      ASource.CommentOut(I, Close);
      Continue;
    end;
    if (Length(Given) = 2) and Tokens[I].IsWord('GetWindowRect') then
      Text := TextOf(ASource, Given[1]) + ' := ' + Form + 'MDIAreaScreenRect'
    else if (Length(Given) = 2) and Tokens[I].IsWord('GetClientRect') then
      Text := TextOf(ASource, Given[1]) + ' := ' + Form + 'MdiClient.ClientRect'
    else if Tokens[I].IsWord('InvalidateRect') then
      Text := Form + 'MdiClient.Invalidate'
    else if Tokens[I].IsWord('SendMessage') or Tokens[I].IsWord('PostMessage') then
      Text := InPlaceOf(ASource, Form, Given);
    if Text <> '' then
      ASource.Edit(I, Close, Text);
  end;
  { with a lock of another window an end may be that one's }
  if IsLocked and not IsOther then
    for var Place in Ends do
      ASource.CommentOut(Place, ASource.Matching(Place + 1));
  TakeWindowProcedures(ASource);
  TakeComparisons(ASource);
end;

initialization
  RegisterSource(smMembers, 110, TMdiClientCase.Create);
end.
