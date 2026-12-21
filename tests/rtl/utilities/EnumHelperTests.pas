/// <summary>System.EnumHelper: enumerations and sets by name and value (SC's tests).</summary>
unit EnumHelperTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk,
  System.EnumHelper;
{$ENDREGION}

type
  TTestColor = (tcRed, tcGreen, tcBlue);
  TTestColors = set of TTestColor;

  { a subrange: it does not start at 0 }
  TTestWarm = tcGreen..tcBlue;

  { stripped of their prefix, two are Foo }
  TTestAmbiguous = (abFoo, cdFoo, abBar);

  { values given: no RTTI }
  TTestNoRtti = (nrA = 1, nrB = 5);

  TEnumHelperTests = class(TTestCase)
  published
    procedure Count_And_Bounds;
    procedure Subrange_BoundsAndDefault;
    procedure EnumToString_StripsPrefix;
    procedure Names_And_Values;
    procedure Next_Previous_ClampAndWrap;
    procedure TryStringToEnum_CaseInsensitiveAndStripped;
    procedure TryStringToEnum_AmbiguousStripped_Fails;
    procedure StringToEnum_Unknown_RaisesAndKeepsValue;
    procedure IntegerToEnum_OutOfRange_Raises;
    procedure IsValid_CastOutOfRange;
    procedure Set_RoundTrip;
    procedure Set_InvalidElement;
    procedure NoRtti_Raises;
  end;

implementation

procedure TEnumHelperTests.Count_And_Bounds;
begin
  Chk.AreEqual(3, TEnumHelper.Count<TTestColor>);
  Chk.AreEqual(Ord(tcRed), Ord(TEnumHelper.Low<TTestColor>));
  Chk.AreEqual(Ord(tcBlue), Ord(TEnumHelper.High<TTestColor>));
  Chk.AreEqual(2, TEnumHelper.HighAsInteger<TTestColor>);
  Chk.AreEqual(1, TEnumHelper.EnumToInt<TTestColor>(tcGreen));
  Chk.IsTrue(TEnumHelper.IntegerInRange<TTestColor>(2));
  Chk.IsFalse(TEnumHelper.IntegerInRange<TTestColor>(3), 'out of range');
end;

procedure TEnumHelperTests.Subrange_BoundsAndDefault;
var
  Value: TTestWarm;
begin
  Chk.AreEqual(2, TEnumHelper.Count<TTestWarm>, 'the subrange''s count');
  Chk.AreEqual(Ord(tcGreen), Ord(TEnumHelper.Low<TTestWarm>));
  Chk.IsFalse(TEnumHelper.TryStringToEnum<TTestWarm>('tcRed', Value), 'the base type''s name, out of the subrange');
  Chk.AreEqual(Ord(tcGreen), Ord(Value), 'on failure the first value, not Default');
end;

procedure TEnumHelperTests.EnumToString_StripsPrefix;
begin
  Chk.AreEqual('tcBlue', TEnumHelper.EnumToString<TTestColor>(tcBlue));
  Chk.AreEqual('Blue', TEnumHelper.EnumToString<TTestColor>(tcBlue, True), 'the lowercase prefix taken off');
end;

procedure TEnumHelperTests.Names_And_Values;
begin
  var Names := TEnumHelper.Names<TTestColor>(True);
  Chk.AreEqual(3, Integer(Length(Names)));
  Chk.AreEqual('Red', Names[0]);
  Chk.AreEqual('Blue', Names[2]);

  var Values := TEnumHelper.Values<TTestWarm>;
  Chk.AreEqual(2, Integer(Length(Values)));
  Chk.AreEqual(Ord(tcGreen), Ord(Values[0]));
  Chk.AreEqual(Ord(tcBlue), Ord(Values[1]));
end;

procedure TEnumHelperTests.Next_Previous_ClampAndWrap;
begin
  Chk.AreEqual(Ord(tcBlue), Ord(TEnumHelper.NextValue<TTestColor>(tcBlue)), 'stops at the last');
  Chk.AreEqual(Ord(tcRed), Ord(TEnumHelper.NextValueWrap<TTestColor>(tcBlue)), 'after the last, the first');
  Chk.AreEqual(Ord(tcRed), Ord(TEnumHelper.PreviousValue<TTestColor>(tcRed)), 'stops at the first');
  Chk.AreEqual(Ord(tcBlue), Ord(TEnumHelper.PreviousValueWrap<TTestColor>(tcRed)), 'before the first, the last');
  Chk.AreEqual(Ord(tcBlue), Ord(TEnumHelper.NextValue<TTestColor>(tcGreen)));
end;

procedure TEnumHelperTests.TryStringToEnum_CaseInsensitiveAndStripped;
var
  Value: TTestColor;
begin
  Chk.IsTrue(TEnumHelper.TryStringToEnum<TTestColor>('TCGREEN', Value), 'case ignored');
  Chk.AreEqual(Ord(tcGreen), Ord(Value));
  Chk.IsFalse(TEnumHelper.TryStringToEnum<TTestColor>('Green', Value), 'the stripped name only when asked');
  Chk.IsTrue(TEnumHelper.TryStringToEnum<TTestColor>('Green', Value, True));
  Chk.AreEqual(Ord(tcGreen), Ord(Value));
  Chk.AreEqual(Ord(tcBlue), Ord(TEnumHelper.StringToEnumDef<TTestColor>('none', tcBlue)), 'unknown: the default');
end;

procedure TEnumHelperTests.TryStringToEnum_AmbiguousStripped_Fails;
var
  Value: TTestAmbiguous;
begin
  Chk.IsFalse(TEnumHelper.TryStringToEnum<TTestAmbiguous>('Foo', Value, True), 'two are Foo');
  Chk.IsTrue(TEnumHelper.TryStringToEnum<TTestAmbiguous>('Bar', Value, True), 'one is Bar');
  Chk.AreEqual(Ord(abBar), Ord(Value));
end;

procedure TEnumHelperTests.StringToEnum_Unknown_RaisesAndKeepsValue;
var
  Value: TTestColor;
begin
  Value := tcBlue;
  Chk.WillRaise(
    procedure
    begin
      TEnumHelper.StringToEnum<TTestColor>('purple', Value);
    end, EArgumentException);
  Chk.AreEqual(Ord(tcBlue), Ord(Value), 'on failure the value is left');
end;

procedure TEnumHelperTests.IntegerToEnum_OutOfRange_Raises;
begin
  Chk.AreEqual(Ord(tcBlue), Ord(TEnumHelper.IntegerToEnum<TTestColor>(2)));
  Chk.WillRaise(
    procedure
    begin
      TEnumHelper.IntegerToEnum<TTestColor>(7);
    end, EArgumentOutOfRangeException);
end;

procedure TEnumHelperTests.IsValid_CastOutOfRange;
begin
  var Raw := 9;
  var Bad := TTestColor(Raw);
  Chk.IsFalse(TEnumHelper.IsValid<TTestColor>(Bad), 'a value cast from an integer out of range');
  Chk.IsTrue(TEnumHelper.IsValid<TTestColor>(tcGreen));
end;

procedure TEnumHelperTests.Set_RoundTrip;
var
  Colors: TTestColors;
begin
  Chk.AreEqual('tcRed,tcBlue', TEnumHelper.SetToString<TTestColors>([tcRed, tcBlue]));
  Chk.AreEqual('[tcRed,tcBlue]', TEnumHelper.SetToString<TTestColors>([tcRed, tcBlue], True));
  Chk.IsTrue(TEnumHelper.TryStringToSet<TTestColors>('[tcGreen, tcBlue]', Colors), 'brackets and spaces taken');
  Chk.IsTrue(Colors = [tcGreen, tcBlue]);
  Chk.IsTrue(TEnumHelper.StringToSet<TTestColors>('') = [], 'empty text: the empty set');
end;

procedure TEnumHelperTests.Set_InvalidElement;
var
  Colors: TTestColors;
begin
  Chk.IsFalse(TEnumHelper.TryStringToSet<TTestColors>('tcRed,purple', Colors));
  Chk.IsTrue(Colors = [], 'on failure the empty set');
  Chk.WillRaise(
    procedure
    begin
      TEnumHelper.StringToSet<TTestColors>('tcRed,purple');
    end, EArgumentException);
end;

procedure TEnumHelperTests.NoRtti_Raises;
begin
  Chk.WillRaise(
    procedure
    begin
      TEnumHelper.Count<TTestNoRtti>;
    end, ENotSupportedException);
end;

initialization
  RegisterTest(TEnumHelperTests);

end.
