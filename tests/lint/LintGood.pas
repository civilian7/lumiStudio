unit LintGood;

{ code near to what the inspections look for, and right: lumi lint reports nothing here }

interface

procedure RunGood;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.SyncObjs, System.Generics.Collections, System.Generics.Defaults, System.Hangul, System.Rtti, LumiTests;
{$ENDREGION}

type
  TGood = class
  private
    FActions: TArray<TProc>;
    FLock: TCriticalSection;
    FKey: TProc<Integer>;
    procedure Add(const AAction: TProc);
    procedure Run(const AAction: TProc);
    function Handler(AValue: Integer): TProc;
    procedure Loops;
    procedure Locks;
  end;

  TSummed = class
    destructor Destroy; override;
  end;

  TQueryLike = class
  private
    FSql: TStringList;
  public
    function ParamByName(const AName: string): TObject;
    function FieldByName(const AName: string): TObject;
    property SQL: TStringList read FSql;
  end;

  TOwnBase = class
  private
    FWidth: Integer;
    function GetWidth: Integer;
  public
    property Width: Integer read GetWidth write FWidth;
  end;

  TOwn = class(TOwnBase)
  private
    FHeight: Integer;
    FOther: TOwn;
    function GetWidth: Integer;
    procedure SetWidth(AValue: Integer);
    function GetHeight: Integer;
    procedure SetHeight(Height: Integer);
  public
    property Width: Integer read GetWidth write SetWidth;
    property Height: Integer read GetHeight write SetHeight;
  end;

  [Tests, Ignore('an example')]
  TGoodTests = class
  private
    FCells: array[0..1] of Integer;
    procedure TestValue;
  public
    [Setup]
    procedure TestTable;
    [Test('it adds'), MayLeak('kept')]
    procedure Adds;
    [TestData(1, 'a;b')]
    [TestData(2, 'c')]
    procedure Rows(ANumber: Integer; const AText: string);
    class procedure TestAll;
  end;

  TBaseTests = class
  public
    [Test]
    procedure OfAll;
  end;

  [Tests]
  TDescendantTests = class(TBaseTests)
  end;

  [Tests] TElsewhere = class // lumi:ignore LUMI4021 registered by another unit
  public
    [Test]
    procedure Adds;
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
var
  K: Integer;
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
    { an inline variable is another in each pass }
    Add(procedure begin WriteLn(I); end);
    var Name := IntToStr(I);
    Add(() => WriteLn(Name));
    Add(() => {
      var Length := Name.Length; { as in begin and end }
      WriteLn(Length > 3 ? 'long' : 'short');
    });
  end;
  for K := 1 to 3 do
  begin
    { its own name }
    FKey := K => WriteLn(K);
    { meant }
    Add(procedure begin WriteLn(K); end); // lumi:ignore LUMI4012 the last one is wanted
    // lumi:ignore loopCapture the last one is wanted
    Add(() => WriteLn(K));
  end;
  for K := 1 to 3 do
    if K = 2 then
    begin
      { the loop ends here }
      Add(procedure begin WriteLn(K); end);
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

function TQueryLike.ParamByName(const AName: string): TObject;
begin
  Result := nil;
end;

function TQueryLike.FieldByName(const AName: string): TObject;
begin
  Result := nil;
end;

function TOwnBase.GetWidth: Integer;
begin
  Result := FWidth;
end;

function TOwn.GetWidth: Integer;
begin
  { the one it hides, another object's }
  Result := inherited Width;
  if FOther <> nil then
    Result := FOther.Width;
end;

procedure TOwn.SetWidth(AValue: Integer);
begin
  { read, not set }
  if AValue <> Width then
    inherited Width := AValue;
end;

function TOwn.GetHeight: Integer;
begin
  Result := FHeight;
end;

procedure TOwn.SetHeight(Height: Integer);
begin
  { its parameter }
  Height := Height + 1;
  FHeight := Height;
end;

procedure FormatTypes(ACount: Integer; const AName: string; ATotal: Double; AAny: Variant);
begin
  WriteLn(Format('%d %x %s %.2f', [ACount, 255, AName, ATotal]));
  WriteLn(Format('%n %s %d', [1.5, 'a' + AName, -1]));
  WriteLn(Format('%f %s', [ACount / 2, IntToStr(ACount) + 'a']));
  WriteLn(Format('%d %s', [AAny, AAny]));
  WriteLn(Format('%f', [Length(AName) * 1.5]));
end;

procedure LoopEnds(AList: TStringList; const AText: string);
begin
  for var I := 0 to AList.Count - 1 do
    WriteLn(AList[I]);
  { the place after the last }
  for var I := 0 to AList.Count do
    if I < AList.Count then
      WriteLn(AList[I]);
  for var I := 0 to AList.Count do
    WriteLn(I);
  for var I := 1 to Length(AText) do
    WriteLn(AText[I]);
  for var I := 0 to Length(AText) - 1 do
    WriteLn(AText[I + 1]);
  for var I := AList.Count - 1 downto 0 do
    AList.Delete(I);
  { the loop ends with it }
  for var I := 0 to AList.Count - 1 do
    if AList[I] = 'a' then
    begin
      AList.Delete(I);
      Break;
    end;
  { a copy is gone through }
  for var Name in AList.ToStringArray do
    AList.Add(Name);
end;

function Lifetimes(AOwner: TComponent; AAll: TObjectList<TStringList>): TStringList;
var
  Early, Late: TStringList;
begin
  Early := nil;
  Late := nil;
  try
    Early := TStringList.Create;
    Late := TStringList.Create;
  finally
    Late.Free;
    Early.Free;
  end;
  { owned, handed over, given back }
  var Owned := TComponent.Create(AOwner);
  Owned.Name := 'a';
  var Kept := TStringList.Create;
  Kept.Add('a');
  AAll.Add(Kept);
  var Made := TStringList.Create;
  Made.Add('b');
  Result := Made;
  FreeAndNil(Late);
  Late.Free;
  Late := TStringList.Create;
  Late.Free;
  if AOwner <> nil then
  begin
    Late := TStringList.Create;
    Late.Add('a');
    Late.Free;
  end;
  { a record }
  var Context := TRttiContext.Create;
  WriteLn(Context.GetType(TObject).Name);
end;

procedure SqlNames(AIsAll: Boolean);
begin
  var Query := TQueryLike.Create;
  try
    Query.SQL.Text := 'select * from customer where name <> '':none'' and id = :id -- :gone';
    Query.ParamByName('id');
    Query.FieldByName('anything');
    if AIsAll then
      Query.SQL.Text := 'select id, created::date as day from customer where id = :first'
    else
      Query.SQL.Text := 'select id from customer where id = :second';
    Query.ParamByName('first');
    Query.SQL.Text := 'select id, created::date as day from customer';
    Query.FieldByName('Day');
    { added to in a way that is not known here }
    Query.SQL.Add(ParamStr(1));
    Query.ParamByName('more');
  finally
    Query.Free;
  end;
end;

procedure TGoodTests.TestValue;
begin
  FCells[0] := 1;
end;

procedure TGoodTests.TestTable;
begin
  TestValue;
end;

procedure TGoodTests.Adds;
begin
end;

procedure TGoodTests.Rows(ANumber: Integer; const AText: string);
begin
end;

class procedure TGoodTests.TestAll;
begin
  RegisterTests([TGoodTests, TDescendantTests]);
end;

procedure TBaseTests.OfAll;
begin
end;

procedure TElsewhere.Adds;
begin
end;

{ a case expression after an operator has no end either }
function CaseInSum(AValue: Integer): Integer;
begin
  Result := 0;
  for var I := 0 to 2 do
  begin
    Result := Result + case AValue of
      1: 2;
      3: 4;
      else I;
    Result := Result * 2;
  end;
end;

destructor TSummed.Destroy;
begin
  CaseInSum(1);
  inherited;
end;

{ nullable types: a start value of their own, True is not any value of a Boolean? }
function Nullables(const ACount: Integer?; AFlag: Boolean?): Integer?;
var
  Total: Integer?;
begin
  for var I := 1 to 2 do
    Total := (Total ?? 0) + I;
  if AFlag = True then
    Exit(Total);
  if ((AFlag and (ACount > 1)) = False) or (False <> (not AFlag)) then
    Exit(0);
  if ACount.HasValue then
    Result := ACount.Value > 9 ? 9 : ACount.Value + 1;
end;

type
  TSpot = record
    X, Y: Integer;
    function Sum: Integer;
    procedure Grow(ABy: Integer);
  end;

{ a body without begin and end sets its result }
function TSpot.Sum: Integer => X + Y;
procedure TSpot.Grow(ABy: Integer) => Inc(X, ABy);
function Parsed(const AText: string): Integer => try StrToInt(AText) except on EConvertError, ERangeError do 0; else -1;

{ so does yield }
function Spots(ACount: Integer): IEnumerable<TSpot>;
begin
  for var I := 1 to ACount do
  begin
    var Spot: TSpot;
    Spot.X := I;
    Spot.Y := 1;
    yield Spot with (Y := 2);
  end;
end;

{ "with" behind a value is no with statement; what it creates is freed }
procedure Shortened(AObject: TObject);
begin
  var Names := TStringList.Create with (Sorted := True, CommaText := 'b,a');
  try
    var Kept: TList<Integer> := autofree [1, 2, 3];
    for var Spot in Spots(Kept[^1]) do
      Names.Add(Spot.Sum.ToString);
    if AObject is TStringList (Count: > 1, Sorted: True) var List then
      WriteLn(List[List.Count - 1]);
    Names.AddStrings(['c', 'd']);
  finally
    Names.Free;
  end;
  WriteLn(Parsed('x'));
end;

procedure RunGood;
begin
  Shortened(nil);
  Nullables(nil, True);
  Particles('a');
  Conditions(1, 'b');
  Exceptions;
  Objects;
  if ParamCount > 9 then
  begin
    FormatTypes(1, 'a', 1.5, 1);
    LoopEnds(nil, '');
    Lifetimes(nil, nil);
    SqlNames(True);
  end;
  var Good := TGood.Create;
  try
    Good.Run(procedure begin end);
  finally
    Good.Free;
  end;
end;

end.
