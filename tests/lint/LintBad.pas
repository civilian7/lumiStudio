unit LintBad;

{ code that compiles and is likely wrong: run_lint.py reads the "expect" comments - the codes lumi lint reports at
  the line, no others anywhere }

interface

procedure RunBad;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.SyncObjs, System.Generics.Collections, LumiTests;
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

  { what a query has, for the names }
  TQueryLike = class
  private
    FSql: TStringList;
  public
    function ParamByName(const AName: string): TObject;
    function FieldByName(const AName: string): TObject;
    property SQL: TStringList read FSql;
  end;

  TOwn = class
  private
    FWidth: Integer;
    function GetWidth: Integer;
    procedure SetWidth(AValue: Integer);
  public
    property Width: Integer read GetWidth write SetWidth;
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
var
  I: Integer;
begin
  for I := 1 to 3 do
  begin
    Add(procedure begin WriteLn(I); end); // expect LUMI4012
    Add(() => WriteLn(I)); // expect LUMI4012
    Add(AAction := () => WriteLn(I)); // expect LUMI4012
    FActions := FActions + [procedure begin WriteLn(I); end]; // expect LUMI4012
  end;
  for I := 1 to 3 do
  begin
    var Count := 0;
    while Count < I do
    begin
      FAction := procedure begin WriteLn(I); end; // expect LUMI4012
      Inc(Count);
    end;
    if I > 1 then
      TThread.Queue(nil, procedure begin WriteLn(I); end); // expect LUMI4012
  end;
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

function TQueryLike.ParamByName(const AName: string): TObject;
begin
  Result := nil;
end;

function TQueryLike.FieldByName(const AName: string): TObject;
begin
  Result := nil;
end;

function TOwn.GetWidth: Integer;
begin
  Result := Width; // expect LUMI4026
  FWidth := Result;
end;

procedure TOwn.SetWidth(AValue: Integer);
begin
  if AValue > 0 then
    Self.Width := AValue; // expect LUMI4026
end;

procedure FormatTypes(ACount: Integer; const AName: string; ATotal: Double);
var
  Big: Int64;
begin
  Big := ACount;
  WriteLn(Format('%d', [AName])); // expect LUMI4009
  WriteLn(Format('%.2f', [ACount])); // expect LUMI4009
  WriteLn(Format('%s: %n', [AName, Big])); // expect LUMI4009
  WriteLn(Format('%d%%', [ATotal])); // expect LUMI4009
  WriteLn(Format('%s', [Length(AName)])); // expect LUMI4009
  WriteLn(Format('%d', [IntToStr(ACount)])); // expect LUMI4009
end;

procedure LoopEnds(AList: TStringList; const AValues: TArray<Integer>; const AText: string);
begin
  for var I := 0 to AList.Count do
    WriteLn(AList[I]); // expect LUMI4023
  for var I := 0 to Length(AValues) do
    WriteLn(AValues[I]); // expect LUMI4023
  for var I := 0 to Length(AText) - 1 do
    WriteLn(AText[I]); // expect LUMI4023
  for var I := 0 to AList.Count - 1 do
    if AList[I] = '' then
      AList.Delete(I); // expect LUMI4024
  for var Name in AList do
    if Name = 'a' then
      AList.Add('b'); // expect LUMI4024
end;

procedure Lifetimes;
var
  Early, Late: TStringList;
begin
  try
    Early := TStringList.Create; // expect LUMI4025
    Late := TStringList.Create; // expect LUMI4025
    Early.AddStrings(Late);
  finally
    Late.Free;
    FreeAndNil(Early);
  end;
  var Lost := TStringList.Create; // expect LUMI4028
  Lost.Add('a');
  var Numbers := TList<Integer>.Create; // expect LUMI4028
  var Listed: TList<Integer> := [1, 2, 3]; // expect LUMI4028
  Listed.Add(4);
  var Filled := TStringList.Create with (Sorted := True); // expect LUMI4028
  Filled.Add('a');
  Numbers.Add(1);
  var Gone := TStringList.Create;
  FreeAndNil(Gone);
  Gone.Add('a'); // expect LUMI4018
end;

procedure SqlNames;
begin
  var Query := TQueryLike.Create;
  try
    Query.SQL.Text := 'select c.id, c.name as customer, sum(o.price) total ' +
      'from customer c join orders o on o.customer = c.id where c.city = :city';
    Query.SQL.Add('and c.id > :id');
    Query.ParamByName('city');
    Query.ParamByName('ID');
    Query.ParamByName('town'); // expect LUMI4027
    Query.FieldByName('customer');
    Query.FieldByName('total');
    Query.FieldByName('name'); // expect LUMI4027
  finally
    Query.Free;
  end;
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
    FormatTypes(1, 'a', 1.5);
    LoopEnds(nil, nil, '');
    Lifetimes;
    SqlNames;
    TOwn(nil).Width := TOwn(nil).Width;
  end;
end;

end.
