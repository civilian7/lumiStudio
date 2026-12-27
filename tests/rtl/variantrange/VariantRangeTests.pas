/// <summary>A Variant made another integer type by VarAsType and VarCast: what does not fit raises. The expected values are
/// those of Delphi 13 Win64 (dcc64 37.0), but for the types without a sign and 32 bits, and for Int64: see the tests.</summary>
unit VariantRangeTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Variants,
  Data.DB,
  Data.FmtBcd,
  fpcunit,
  testregistry;
{$ENDREGION}

type
  TVariantRangeTests = class(TTestCase)
  private
    procedure Casts(const AName: string; const AValue: Variant; const AExpected: array of string);
    procedure Overflows(const AName: string; const AValue: Variant; AType: TVarType);
  published
    procedure ShortTypes_AsDelphi;
    procedure ShortTypes_References;
    procedure ShortTypes_KeepTheDestination;
    procedure Text_NotANumberIsACastError;
    procedure Cardinal_NegativeIntegerKeepsItsBits;
    procedure Cardinal_LongerThan32Bits;
    procedure Int64_RealTooLong;
    procedure Int64_UInt64KeepsItsBits;
    procedure Array_Element;
    procedure Array_ToDynamicArray;
    procedure Param_Word;
    procedure Param_TooLongRaises;
  end;

implementation

const
  ShortTypes: array[0..4] of TVarType = (varByte, varShortInt, varWord, varSmallInt, varInteger);
  Overflow = '!';

function CastText(const AValue: Variant; AType: TVarType): string;
begin
  try
    var Casted := VarAsType(AValue, AType);
    Result := if VarType(Casted) = AType then VarToStr(Casted) else 'type ' + IntToStr(VarType(Casted));
  except
    on EVariantOverflowError do Result := Overflow;
  end;
end;

procedure TVariantRangeTests.Casts(const AName: string; const AValue: Variant; const AExpected: array of string);
begin
  for var I := 0 to High(ShortTypes) do
  begin
    AssertEquals(AName + ' as ' + VarTypeAsText(ShortTypes[I]), AExpected[I], CastText(AValue, ShortTypes[I]));
    if AExpected[I] <> Overflow then
    begin
      var Casted: Variant;
      VarCast(Casted, AValue, ShortTypes[I]);
      AssertEquals(AName + ' VarCast ' + VarTypeAsText(ShortTypes[I]), AExpected[I], VarToStr(Casted));
    end;
  end;
end;

procedure TVariantRangeTests.Overflows(const AName: string; const AValue: Variant; AType: TVarType);
begin
  AssertEquals(AName, Overflow, CastText(AValue, AType));
end;

procedure TVariantRangeTests.ShortTypes_AsDelphi;
const
  O = Overflow;
begin
  //                                                Byte   ShortInt Word     SmallInt Integer
  Casts('Integer 127', Integer(127),               ['127', '127',   '127',   '127',   '127']);
  Casts('Integer 255', Integer(255),               ['255', O,       '255',   '255',   '255']);
  Casts('Integer 256', Integer(256),               [O,     O,       '256',   '256',   '256']);
  Casts('Integer 32768', Integer(32768),           [O,     O,       '32768', O,       '32768']);
  Casts('Integer 70000', Integer(70000),           [O,     O,       O,       O,       '70000']);
  Casts('Integer -1', Integer(-1),                 [O,     '-1',    O,       '-1',    '-1']);
  Casts('Integer -128', Integer(-128),             [O,     '-128',  O,       '-128',  '-128']);
  Casts('Integer -129', Integer(-129),             [O,     O,       O,       '-129',  '-129']);
  Casts('Integer -32769', Integer(-32769),         [O,     O,       O,       O,       '-32769']);
  Casts('Word 65535', Word(65535),                 [O,     O,       '65535', O,       '65535']);
  Casts('ShortInt -1', ShortInt(-1),               [O,     '-1',    O,       '-1',    '-1']);
  Casts('Cardinal 4294967295', Cardinal(4294967295), [O,   O,       O,       O,       O]);
  Casts('Int64 -1', Int64(-1),                     [O,     '-1',    O,       '-1',    '-1']);
  Casts('Int64 2^32', Int64(4294967296),           [O,     O,       O,       O,       O]);
  Casts('UInt64 256', UInt64(256),                 [O,     O,       '256',   '256',   '256']);
  Casts('UInt64 highest', High(UInt64),            [O,     O,       O,       O,       O]);
  Casts('Double 255.4', Double(255.4),             ['255', O,       '255',   '255',   '255']);
  Casts('Double 255.5', Double(255.5),             [O,     O,       '256',   '256',   '256']);
  Casts('Double 1e30', Double(1e30),               [O,     O,       O,       O,       O]);
  Casts('Currency 256', Currency(256),             [O,     O,       '256',   '256',   '256']);
  Casts('Currency -1', Currency(-1),               [O,     '-1',    O,       '-1',    '-1']);
  Casts('decimal 256', VarFMTBcdCreate('256', 32, 4), [O,  O,       '256',   '256',   '256']);
  Casts('decimal 5e9', VarFMTBcdCreate('5000000000', 32, 4), [O, O, O,       O,       O]);
  Casts('text 255', '255',                         ['255', O,       '255',   '255',   '255']);
  Casts('text 256', '256',                         [O,     O,       '256',   '256',   '256']);
  Casts('text -1', '-1',                           [O,     '-1',    O,       '-1',    '-1']);
  Casts('text 5000000000', '5000000000',           [O,     O,       O,       O,       O]);
  Casts('True', True,                              ['255', '-1',    '65535', '-1',    '-1']);
  Casts('Unassigned', Unassigned,                  ['0',   '0',     '0',     '0',     '0']);
end;

procedure TVariantRangeTests.ShortTypes_References;
begin
  var Number: Integer := 300;
  var Reference: Variant;
  TVarData(Reference).VType := varInteger or varByRef;
  TVarData(Reference).VPointer := @Number;
  Overflows('a reference to 300', Reference, varByte);
  AssertEquals('300', CastText(Reference, varWord));

  var Flag: WordBool := True;
  TVarData(Reference).VType := varBoolean or varByRef;
  TVarData(Reference).VPointer := @Flag;
  AssertEquals('255', CastText(Reference, varByte));
  TVarData(Reference).VType := varEmpty;
end;

procedure TVariantRangeTests.ShortTypes_KeepTheDestination;
begin
  var Value: Variant := 300;
  try
    VarCast(Value, Value, varByte);
    Fail('300 became a Byte');
  except
    on E: EVariantOverflowError do
      AssertTrue(E.Message, E.Message.Contains('Byte'));
  end;
  AssertEquals(300, Integer(Value));
end;

procedure TVariantRangeTests.Text_NotANumberIsACastError;
begin
  for var ToType in [varByte, varInteger, varLongWord, varInt64, varDouble] do
    try
      VarAsType('x', ToType);
      Fail('x became a number');
    except
      on E: EVariantTypeCastError do
        AssertTrue(E.Message, E.Message <> '');
    end;
end;

{ 32 bits without a sign arrive as an Integer: an OLE color, an HRESULT, a flag. (VarAsType of Delphi raises for a negative
  number; its assignment to a Cardinal takes the bits, and ours goes through this cast.) }
procedure TVariantRangeTests.Cardinal_NegativeIntegerKeepsItsBits;
begin
  AssertEquals('4294967295', CastText(-1, varLongWord));
  AssertEquals('2147483653', CastText(Integer(-2147483643), varLongWord));
  AssertEquals('2147500037', CastText(Int64(Integer($80004005)), varLongWord));

  var FromOle: OleVariant := Integer($80004005);
  var Bits: Cardinal := FromOle;
  AssertTrue('HRESULT', Bits = $80004005);
  var Wide: Variant := Int64(Integer($80004005));
  Bits := Wide;
  AssertTrue('HRESULT in an Int64', Bits = $80004005);
  var Color: Integer := FromOle;
  AssertTrue('color', Color = Integer($80004005));
end;

procedure TVariantRangeTests.Cardinal_LongerThan32Bits;
begin
  AssertEquals('4294967295', CastText(Int64(4294967295), varLongWord));
  AssertEquals('4294967295', CastText(Double(4294967295), varLongWord));
  Overflows('2^32', Int64(4294967296), varLongWord);
  Overflows('below -2^31', Int64(-2147483649), varLongWord);
  Overflows('UInt64', High(UInt64), varLongWord);
  Overflows('Double', Double(5e9), varLongWord);
  Overflows('Double 1e30', Double(1e30), varLongWord);
  Overflows('Currency', Currency(5000000000), varLongWord);
  Overflows('text', '5000000000', varLongWord);

  { the assignment of these is the same cast }
  var Long: Variant := Double(5e9);
  try
    var Bits: Cardinal := Long;
    Fail('5e9 became ' + UIntToStr(Bits));
  except
    on EVariantOverflowError do;
  end;
end;

{ Delphi makes the lowest Int64 of these }
procedure TVariantRangeTests.Int64_RealTooLong;
begin
  AssertEquals('5000000000', CastText(Double(5e9), varInt64));
  AssertEquals('-9223372036854775808', CastText(Double(-9223372036854775808.0), varInt64));
  Overflows('2^63', Double(9223372036854775808.0), varInt64);
  Overflows('1e30', Double(1e30), varInt64);
  Overflows('-1e30', Double(-1e30), varInt64);
  Overflows('NaN', Double(NaN), varInt64);

  var Long: Variant := Double(1e19);
  try
    var Whole: Int64 := Long;
    Fail('1e19 became ' + IntToStr(Whole));
  except
    on EVariantOverflowError do;
  end;
end;

procedure TVariantRangeTests.Int64_UInt64KeepsItsBits;
begin
  AssertEquals('-1', CastText(High(UInt64), varInt64));
end;

procedure TVariantRangeTests.Array_Element;
begin
  var Bytes := VarArrayCreate([0, 1], varByte);
  Bytes[0] := 255;
  AssertEquals(255, Integer(Bytes[0]));
  try
    Bytes[1] := 256;
    Fail('256 became ' + VarToStr(Bytes[1]));
  except
    on EVariantError do;
  end;
end;

procedure TVariantRangeTests.Array_ToDynamicArray;
begin
  var Items := VarArrayOf([1, 255]);
  var Bytes: TArray<Byte>;
  DynArrayFromVariant(Pointer(Bytes), Items, TypeInfo(TArray<Byte>));
  AssertEquals(2, Length(Bytes));
  AssertEquals(255, Bytes[1]);

  Items := VarArrayOf([1, 256]);
  try
    DynArrayFromVariant(Pointer(Bytes), Items, TypeInfo(TArray<Byte>));
    Fail('256 became ' + IntToStr(Bytes[1]));
  except
    on EVariantOverflowError do;
  end;

  var Flags: TArray<Cardinal>;
  Items := VarArrayOf([-1]);
  DynArrayFromVariant(Pointer(Flags), Items, TypeInfo(TArray<Cardinal>));
  AssertTrue('32 bits', Flags[0] = $FFFFFFFF);
end;

procedure TVariantRangeTests.Param_Word;
begin
  var Param := TParam.Create(nil);
  try
    Param.Value := 40000;
    Param.DataType := ftWord;
    AssertEquals(40000, Param.AsInteger);
  finally
    Param.Free;
  end;
end;

procedure TVariantRangeTests.Param_TooLongRaises;
begin
  var Param := TParam.Create(nil);
  try
    Param.Value := 70000;
    try
      Param.DataType := ftSmallint;
      Fail('70000 became ' + Param.AsString);
    except
      on EVariantOverflowError do;
    end;

    Param.DataType := ftUnknown;
    Param.Value := 'x';
    Param.DataType := ftInteger;
    AssertTrue('what is no number is still cleared', Param.IsNull);
  finally
    Param.Free;
  end;
end;

initialization
  RegisterTest(TVariantRangeTests);

end.
