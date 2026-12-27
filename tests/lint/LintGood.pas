unit LintGood;

{ code near to what the inspections look for, and right: lumi lint reports nothing here }

interface

procedure RunGood;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.SyncObjs, System.Generics.Collections, System.Generics.Defaults, System.Hangul;
{$ENDREGION}

type
  TGood = class
  private
    FActions: TArray<TProc>;
    FLock: TCriticalSection;
    procedure Add(const AAction: TProc);
    procedure Run(const AAction: TProc);
    function Handler(AValue: Integer): TProc;
    procedure Loops;
    procedure Locks;
  end;

procedure TGood.Add(const AAction: TProc);
begin
  FActions := FActions + [AAction];
end;

procedure TGood.Run(const AAction: TProc);
begin
  AAction();
end;

function TGood.Handler(AValue: Integer): TProc;
begin
  Result := procedure begin WriteLn(AValue); end;
end;

procedure TGood.Loops;
begin
  var Total := 0;
  for var I := 1 to 3 do
  begin
    { a value of its own }
    Add(Handler(I));
    { nothing of the loop }
    Add(procedure begin Inc(Total); end);
    { its own name }
    Add(procedure begin var I := 5; WriteLn(I); end);
    { called in the pass }
    var Show: TProc := procedure begin WriteLn(I); end;
    Show();
    TThread.Synchronize(nil, procedure begin WriteLn(I); end);
    { meant }
    Add(procedure begin WriteLn(I); end); // lumi:ignore LUMI4012 the last one is wanted
    // lumi:ignore loopCapture the last one is wanted
    Add(procedure begin WriteLn(I); end);
  end;
  for var J := 1 to 3 do
    if J = 2 then
    begin
      { the loop ends here }
      Add(procedure begin WriteLn(J); end);
      Break;
    end;
end;

procedure TGood.Locks;
begin
  FLock.Enter;
  try
    Loops;
  finally
    FLock.Leave;
  end;
  { waits }
  while FActions <> nil do ;
  { nothing between can raise }
  FLock.Enter;
  FActions := nil;
  FLock.Leave;
  FLock.Enter;
  defer FLock.Leave;
  Loops;
end;

function Conditions(AValue: Integer; const AName: string): Integer;
begin
  var Picked := if AValue = 1 then 'a' else 'b';
  if AValue = 1 then
    Result := 1
  else if (AValue = 1) and (AName = Picked) then
    Result := 2
  else
    Result := 1;
  if AValue = 1 then
    Inc(Result);
  {$IFDEF NOSUCHDEFINE}
  Exit;
  {$ELSE}
  Inc(Result);
  {$ENDIF}
  {$IFNDEF NOSUCHDEFINE}
  if AValue > 100 then
    Exit;
  {$ENDIF}
  Inc(Result);
  if AValue < 0 then
    raise EArgumentException.Create('negative');
end;

procedure Exceptions;
begin
  var Kept: Exception := nil;
  try
    Conditions(1, '');
  except
    on E: EConvertError do
      raise;
    on E: Exception do
      raise EInvalidOpException.Create(E.Message);
  end;
  if Assigned(Kept) then
    raise Kept;
end;

procedure Objects;
begin
  var List := TStringList.Create;
  List.Free;
  List := TStringList.Create;
  List.Add('a');
  List.Free;
  var Text := 'a string with // lumi:ignore LUMI4012 in it';
  WriteLn(Text);
end;

procedure Particles(const AName: string);
begin
  WriteLn(JosaFormat('%s{을|를} 삭제하시겠습니까?', [AName]));
  WriteLn(JosaFix(AName + '이(가) 있습니다.'));
  WriteLn(AName + sLineBreak + '이 파일');
  WriteLn(AName + '은행 ' + Format('%s이하', [AName]));
end;

procedure RunGood;
begin
  Particles('a');
  Conditions(1, 'b');
  Exceptions;
  Objects;
  var Good := TGood.Create;
  try
    Good.Run(procedure begin end);
  finally
    Good.Free;
  end;
end;

end.
