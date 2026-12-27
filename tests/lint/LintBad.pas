unit LintBad;

{ code that compiles and is likely wrong: run_lint.py reads the "expect" comments - the codes lumi lint reports at
  the line, no others anywhere }

interface

procedure RunBad;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.SyncObjs, LumiTests;
{$ENDREGION}

type
  TKept = class
  private
    FActions: TArray<TProc>;
    FAction: TProc;
    FLock: TCriticalSection;
    procedure Add(const AAction: TProc);
    procedure Loops;
    procedure Locks;
  end;

  [Tests]
  TForgottenTests = class // expect LUMI4021
  public
    [Test]
    procedure Adds;
  end;

  TUnmarkedTests = class // expect LUMI4021
  public
    [TestData(1, 2)]
    procedure Adds(AOne, ATwo: Integer);
  end;

  [Tests]
  THiddenTests = class
  private
    [Test]
    procedure Hidden; // expect LUMI4021
  public
    [Test]
    procedure Seen;
    procedure TestForgotten; // expect LUMI4021
    [TestData(1)] // expect LUMI4022
    [TestData(1, 2)] // expect LUMI4022
    [TestData('two', 'b')] // expect LUMI4022
    [TestData(3, 'ToDo')]
    procedure Rows(ANumber: Integer; const AText: string);
  end;

procedure TKept.Add(const AAction: TProc);
begin
  FActions := FActions + [AAction];
end;

procedure TKept.Loops;
begin
  for var I := 1 to 3 do
  begin
    var Name := IntToStr(I);
    Add(procedure begin WriteLn(Name); end); // expect LUMI4012
    FActions := FActions + [procedure begin WriteLn(I); end]; // expect LUMI4012
  end;
  var Count := 0;
  while Count < 3 do
  begin
    var Copied := Count;
    FAction := procedure begin WriteLn(Copied); end; // expect LUMI4012
    Inc(Count);
  end;
  repeat
    var Step := Count;
    Dec(Count);
    if Step > 1 then
      TThread.Queue(nil, procedure begin WriteLn(Step); end); // expect LUMI4012
  until Count = 0;
end;

procedure TKept.Locks;
begin
  FLock.Enter; // expect LUMI4017
  Loops;
  FLock.Leave;
end;

function Conditions(AValue: Integer; const AName: string): Integer;
begin
  Result := 0;
  if AValue = 1 then
    Result := 1
  else if AName = 'a' then
    Result := 2
  else if AValue = 1 then // expect LUMI4013
    Result := 3;
  if AValue > 8 then ; // expect LUMI4007
  while AValue > 99 do ; // expect LUMI4007
  begin
    Dec(AValue);
  end;
  if AValue > 5 then // expect LUMI4014
    Inc(Result)
  else
    Inc(Result);
  case AValue of
    1, 2: Result := 4;
    3:
      begin
        Exit;
        Result := 5; // expect LUMI4019
      end;
  else
    if AName = '' then // expect LUMI4014
      Result := 7
    else
      Result := 7;
  end;
end;

procedure Exceptions(AValue: Integer);
begin
  if AValue > 9 then
    EArgumentException.Create('too large'); // expect LUMI4015
  try
    Inc(AValue);
  except
    on E: EConvertError do
      raise E; // expect LUMI4016
    on E: Exception do
    begin
      WriteLn(E.Message);
      raise E; // expect LUMI4016
    end;
  end;
end;

procedure Objects;
begin
  var List := TStringList.Create;
  List.Add('a');
  List.Free;
  WriteLn(List.Count); // expect LUMI4018
  with TStringList.Create do // expect LUMI4001
    Free;
  // lumi:ignore LUMI4018 nothing there // expect LUMI4000
  WriteLn;
end;

procedure Particles(const AName: string; ACount: Integer);
begin
  WriteLn(AName + '을 삭제하시겠습니까?'); // expect LUMI4020
  WriteLn('"' + AName + '"은 이미 있습니다.'); // expect LUMI4020
  WriteLn(Format('%s이 %d건 있습니다.', [AName, ACount])); // expect LUMI4020
end;

procedure TForgottenTests.Adds;
begin
end;

procedure TUnmarkedTests.Adds(AOne, ATwo: Integer);
begin
end;

procedure THiddenTests.Hidden;
begin
end;

procedure THiddenTests.Seen;
begin
end;

procedure THiddenTests.TestForgotten;
begin
end;

procedure THiddenTests.Rows(ANumber: Integer; const AText: string);
begin
end;

procedure RunBad;
begin
  Particles('a', 1);
  Conditions(1, 'b');
  Exceptions(1);
  var Kept: TKept := nil;
  if ParamCount > 9 then
  begin
    Kept.Loops;
    Kept.Locks;
    RegisterTests([THiddenTests]);
    Objects;
  end;
end;

end.
