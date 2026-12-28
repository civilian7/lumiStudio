unit Migrate.Objects.FinishesEdit;

{ A speed button, a menu item and an action take no focus: here they first put the value being typed into its field, and
  do not run when the field refuses it. What cancels or only closes has to run all the same: FinishesEdit = False.
  Whether it does is in its handler, in the form's unit. }

interface

{$REGION 'uses'}
uses
  System.Generics.Collections, LumiDfm, Migrate.Objects;
{$ENDREGION}

type
  { lvNot: it does something with the values. lvCancels: it calls a data set's Cancel, or only closes the form.
    lvUnsure: it calls a method that cancels, or it posts as well }
  TLeaving = (lvNot, lvCancels, lvUnsure);

{ what AHandler of the form's class does with the values being typed; AThrough: the method that calls Cancel }
function LeavingOf(AForm: TFormContext; const AHandler: string; out AThrough: string): TLeaving;
{ FinishesEdit, by the handler AEvent names, into AProperties }
procedure SayFinishesEdit(AForm: TFormContext; AObject: TDfmObject; const AEvent, ASubject: string; AProperties: TObjectList<TDfmProperty>);

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Lexer;
{$ENDREGION}

type
  TFinishesEditCase = class(TObjectCase)
  public
    function Takes(AObject: TDfmObject; AForm: TFormContext): Boolean; override;
    procedure Convert(AObject: TDfmObject; AForm: TFormContext); override;
  end;

{ the tokens of AClass.AMethod after its name, to its last end; nil: it is not in this unit }
function BodyOf(const ATokens: TArray<TToken>; const AClass, AMethod: string): TArray<TToken>;
begin
  Result := nil;
  for var I := 1 to High(ATokens) - 3 do
  begin
    if not (ATokens[I].IsWord(AClass) and ATokens[I + 1].IsWord('.') and ATokens[I + 2].IsWord(AMethod)) or
      not (ATokens[I - 1].IsWord('procedure') or ATokens[I - 1].IsWord('function')) then
      Continue;
    var Depth := 0;
    { procedures inside this one, whose end is still to come }
    var Inner := 0;
    for var J := I + 3 to High(ATokens) do
      if ATokens[J].IsWord('begin') or ATokens[J].IsWord('case') or ATokens[J].IsWord('try') or ATokens[J].IsWord('asm') then
        Inc(Depth)
      else if (Depth = 0) and (ATokens[J].IsWord('procedure') or ATokens[J].IsWord('function')) then
        Inc(Inner)
      else if ATokens[J].IsWord('end') and (Depth > 0) then
      begin
        Dec(Depth);
        if Depth > 0 then
          Continue;
        if Inner = 0 then
          Exit(Copy(ATokens, I + 3, J - I - 2));
        Dec(Inner);
      end;
    Exit;
  end;
end;

{ a call of a method AName of something: X.Cancel, not X.Cancel := True; in a with, Cancel alone }
function Calls(const ABody: TArray<TToken>; const AName: string): Boolean;
begin
  var InWith := False;
  for var I := 1 to High(ABody) - 1 do
    if ABody[I].IsWord('with') then
      InWith := True
    else if ABody[I].IsWord(AName) and (ABody[I - 1].IsWord('.') or InWith) and not ABody[I + 1].IsWord(':=') then
      Exit(True);
  Result := False;
end;

{ nothing but Close, or ModalResult := mrCancel }
function OnlyCloses(const ABody: TArray<TToken>): Boolean;
begin
  Result := False;
  var Start := 0;
  while (Start <= High(ABody)) and not ABody[Start].IsWord('begin') do
    Inc(Start);
  for var I := Start + 1 to High(ABody) - 1 do
    if IsIn(ABody[I].Text, ['Close', 'mrCancel']) then
      Result := True
    else if not IsIn(ABody[I].Text, ['Self', '.', ';', 'ModalResult', ':=']) then
      Exit(False);
end;

function LeavingOf(AForm: TFormContext; const AHandler: string; out AThrough: string): TLeaving;
begin
  AThrough := '';
  Result := lvNot;
  var Text := AForm.SourceText;
  var Lower := LowerCase(Text);
  if (Pos('cancel', Lower) = 0) and (Pos('close', Lower) = 0) then
    Exit;
  var Tokens := Tokenize(Text);
  var Body := BodyOf(Tokens, AForm.FormClass, AHandler);
  if OnlyCloses(Body) then
    Exit(lvCancels);
  if Calls(Body, 'Cancel') then
    Exit(if Calls(Body, 'Post') or Calls(Body, 'ApplyUpdates') then lvUnsure else lvCancels);
  { one step further: a method of the form that cancels }
  for var I := 1 to High(Body) - 1 do
    if (Body[I].Kind = tkIdentifier) and (not Body[I - 1].IsWord('.') or ((I > 1) and Body[I - 2].IsWord('Self'))) and
      not SameText(Body[I].Text, AHandler) and Calls(BodyOf(Tokens, AForm.FormClass, Body[I].Text), 'Cancel') then
    begin
      AThrough := Body[I].Text;
      Exit(lvUnsure);
    end;
end;

procedure SayFinishesEdit(AForm: TFormContext; AObject: TDfmObject; const AEvent, ASubject: string; AProperties: TObjectList<TDfmProperty>);
begin
  var Handler := AObject.Find(AEvent);
  if (Handler = nil) or (Handler.Kind <> dvName) then
    Exit;
  var Through: string;
  case LeavingOf(AForm, Handler.Text, Through) of
    lvCancels:
      AProperties.Add(TDfmProperty.Create('FinishesEdit', TDfmValue.Create(dvName, 'False'), AObject.Line));
    lvUnsure:
      AForm.ToDo(AObject.Line, ASubject + '.' + AEvent, 'FinishesEdit = False if it cancels: ' + Handler.Text +
        (if Through <> '' then ' calls ' + Through + ', which calls Cancel' else ' calls both Cancel and Post') +
        '. Without it a value the field refuses keeps it from running');
  end;
end;

function EventOf(AObject: TDfmObject; AForm: TFormContext): string;
begin
  Result := if AForm.Descends(AObject.TypeName, 'TSpeedButton') or AForm.Descends(AObject.TypeName, 'TToolButton') then 'OnClick'
    else if AForm.Descends(AObject.TypeName, 'TAction') then 'OnExecute' else '';
end;

function TFinishesEditCase.Takes(AObject: TDfmObject; AForm: TFormContext): Boolean;
begin
  var Event := EventOf(AObject, AForm);
  Result := (Event <> '') and Assigned(AObject.Find(Event));
end;

procedure TFinishesEditCase.Convert(AObject: TDfmObject; AForm: TFormContext);
begin
  SayFinishesEdit(AForm, AObject, EventOf(AObject, AForm), AObject.TypeName, AObject.Properties);
end;

initialization
  RegisterObject(omObject, 200, TFinishesEditCase.Create);
end.
