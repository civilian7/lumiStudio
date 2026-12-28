unit RttiInvokeTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Variants,
  System.Rtti,
  fpcunit,
  testregistry;
{$ENDREGION}

type
  {$RTTI EXPLICIT METHODS([vcPublic])}
  TEcho = class
  public
    function Given(const AValue: Variant): Variant;
    function Copied(AValue: Variant): Variant;
    function Last(A, B, C: Integer; const AValue: OleVariant; D: Double): OleVariant;
    function Sum(const APoint: TPoint): Integer;
  end;

  TRttiInvokeTests = class(TTestCase)
  private
    function Invoked(const AName: string; const AArguments: array of TValue): Variant;
  published
    procedure Variant_ConstAndResult;
    procedure Variant_ByValueLeavesTheCallersAlone;
    procedure Variant_OnTheStack;
    procedure SmallRecord_Const;
  end;

implementation

function VariantValue(const AValue: Variant): TValue;
begin
  Result := TValue.From(TypeInfo(Variant), @AValue);
end;

function TEcho.Given(const AValue: Variant): Variant;
begin
  Result := AValue;
end;

function TEcho.Copied(AValue: Variant): Variant;
begin
  AValue := VarToStr(AValue) + '!';
  Result := AValue;
end;

function TEcho.Last(A, B, C: Integer; const AValue: OleVariant; D: Double): OleVariant;
begin
  Result := A + B + C + AValue + D;
end;

function TEcho.Sum(const APoint: TPoint): Integer;
begin
  Result := APoint.X + APoint.Y;
end;

function TRttiInvokeTests.Invoked(const AName: string; const AArguments: array of TValue): Variant;
begin
  var Context := TRttiContext.Create;
  var Echo := autofree TEcho.Create;
  Result := Context.GetType(TEcho).GetMethod(AName).Invoke(Echo, AArguments).AsVariant;
end;

procedure TRttiInvokeTests.Variant_ConstAndResult;
begin
  AssertEquals('text', '한글', VarToStr(Invoked('Given', [VariantValue('한글')])));
  AssertEquals('number', 12, Integer(Invoked('Given', [VariantValue(12)])));
  AssertTrue('null', VarIsNull(Invoked('Given', [VariantValue(Null)])));
end;

procedure TRttiInvokeTests.Variant_ByValueLeavesTheCallersAlone;
begin
  var Given := VariantValue('abc');
  AssertEquals('result', 'abc!', VarToStr(Invoked('Copied', [Given])));
  AssertEquals('argument', 'abc', VarToStr(Given.AsVariant));
end;

procedure TRttiInvokeTests.Variant_OnTheStack;
begin
  var Number: OleVariant := 1000;
  AssertEquals(1006.5, Double(Invoked('Last', [1, 2, 3, TValue.From(TypeInfo(OleVariant), @Number), 0.5])), 0);
end;

{ 1, 2, 4 and 8 bytes go in the register itself, const or not }
procedure TRttiInvokeTests.SmallRecord_Const;
begin
  var Context := TRttiContext.Create;
  var Echo := autofree TEcho.Create;
  var Point := TPoint.Create(30, 12);
  AssertEquals(42, Context.GetType(TEcho).GetMethod('Sum').Invoke(Echo, [TValue.From(TypeInfo(TPoint), @Point)]).AsInteger);
end;

initialization
  RegisterTest(TRttiInvokeTests);

end.
