/// <summary>System.EnumHelper: enumerations and sets by name and value (SC's tests).</summary>
unit EnumHelperTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IniFiles,
  System.TypInfo,
  System.Threading,
  System.Json,
  System.JsonHelpers,
  System.JsonMapper,
  Data.DB,
  Data.MemoryDataSet,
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

  { another type with a value for the same alias }
  TTestLight = (tlOn, tlOff);

  TTestPainted = record
    Color: TTestColor;
  end;

  TEnumHelperTests = class(TTestCase)
  private
    procedure Known(AType: PTypeInfo; const AAlias: string; AValue: Integer; const AReal: string);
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
    procedure Alias_IsRead_RealNameIsSaid;
    procedure Alias_InSetAndSubrange;
    procedure Alias_IsOfItsTypeOnly;
    procedure Alias_TwiceAndTakenBack;
    procedure Alias_Wrong_IsRefused;
    procedure Alias_InJson;
    procedure Alias_ReadWhileRegistered;
    procedure Alias_OfTheRtl;
  end;

const
  { another name of a value, as a unit declares it }
  tcCrimson = tcRed;
  tcSky = tcBlue;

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

procedure TEnumHelperTests.Known(AType: PTypeInfo; const AAlias: string; AValue: Integer; const AReal: string);
var
  Ordinal: Integer;
begin
  Chk.IsTrue(TEnumHelper.TryStringToOrdinal(AType, AAlias, Ordinal), AAlias);
  Chk.AreEqual(AValue, Ordinal, AAlias);
  Chk.IsTrue(TEnumHelper.TryStringToOrdinal(AType, AAlias.ToUpper, Ordinal), AAlias + ' in upper case');
  Chk.AreEqual(AReal, TEnumHelper.OrdinalToString(AType, AValue));
end;

procedure TEnumHelperTests.Alias_IsRead_RealNameIsSaid;
var
  Color: TTestColor;
  Ordinal: Integer;
begin
  Chk.IsFalse(TEnumHelper.TryStringToEnum<TTestColor>('tcCrimson', Color), 'not registered yet');
  TEnumHelper.RegisterAlias<TTestColor>('tcCrimson', tcCrimson);
  TEnumHelper.RegisterAlias<TTestColor>('tcSky', tcSky);
  { a real name goes first }
  TEnumHelper.RegisterAlias<TTestColor>('tcGreen', tcBlue);
  try
    Known(TypeInfo(TTestColor), 'tcCrimson', Ord(tcCrimson), 'tcRed');
    Known(TypeInfo(TTestColor), 'tcSky', Ord(tcSky), 'tcBlue');
    Known(TypeInfo(TTestColor), 'tcGreen', Ord(tcGreen), 'tcGreen');
    Chk.IsTrue(TEnumHelper.TryStringToEnum<TTestColor>('TCSKY', Color) and (Color = tcBlue));
    Chk.AreEqual('tcBlue', TEnumHelper.EnumToString<TTestColor>(tcSky));
    Chk.IsFalse(TEnumHelper.TryStringToOrdinal(TypeInfo(TTestColor), 'tcPink', Ordinal), 'no such name');
    Chk.AreEqual(-1, Ordinal);
    Chk.IsFalse(TEnumHelper.TryStringToOrdinal(TypeInfo(TTestColor), '', Ordinal), 'empty');
    Chk.IsFalse(TEnumHelper.TryStringToOrdinal(TypeInfo(Integer), '1', Ordinal), 'no enumeration');
    Chk.IsFalse(TEnumHelper.TryStringToOrdinal(nil, 'tcRed', Ordinal), 'no type');
    Chk.AreEqual('', TEnumHelper.OrdinalToString(TypeInfo(TTestColor), 3), 'out of range');
  finally
    RemoveEnumElementAliases(TypeInfo(TTestColor));
  end;
  Chk.IsFalse(TEnumHelper.TryStringToEnum<TTestColor>('tcCrimson', Color), 'taken back');
end;

procedure TEnumHelperTests.Alias_InSetAndSubrange;
var
  Colors: TTestColors;
  Warm: TTestWarm;
begin
  TEnumHelper.RegisterAlias<TTestColor>('tcCrimson', tcCrimson);
  TEnumHelper.RegisterAlias<TTestColor>('tcSky', tcSky);
  try
    Chk.IsTrue(TEnumHelper.TryStringToSet<TTestColors>('[tcCrimson, tcsky]', Colors));
    Chk.IsTrue(Colors = [tcRed, tcBlue]);
    Chk.AreEqual('tcRed,tcBlue', TEnumHelper.SetToString<TTestColors>(Colors));
    Chk.IsFalse(TEnumHelper.TryStringToSet<TTestColors>('tcCrimson,tcPink', Colors), 'one unknown');
    Chk.IsTrue(TEnumHelper.TryStringToEnum<TTestWarm>('tcSky', Warm) and (Warm = tcBlue), 'a subrange');
    Chk.IsFalse(TEnumHelper.TryStringToEnum<TTestWarm>('tcCrimson', Warm), 'outside the subrange');
  finally
    RemoveEnumElementAliases(TypeInfo(TTestColor));
  end;
end;

procedure TEnumHelperTests.Alias_IsOfItsTypeOnly;
var
  Color: TTestColor;
begin
  TEnumHelper.RegisterAlias<TTestColor>('xSame', tcBlue);
  TEnumHelper.RegisterAlias<TTestLight>('xSame', tlOff);
  TEnumHelper.RegisterAlias<TTestLight>('xOther', tlOn);
  try
    Known(TypeInfo(TTestColor), 'xSame', Ord(tcBlue), 'tcBlue');
    Known(TypeInfo(TTestLight), 'xSame', Ord(tlOff), 'tlOff');
    Chk.IsFalse(TEnumHelper.TryStringToEnum<TTestColor>('xOther', Color), 'an alias of the other type');
  finally
    RemoveEnumElementAliases(TypeInfo(TTestColor));
    RemoveEnumElementAliases(TypeInfo(TTestLight));
  end;
end;

{ two units say the same: the name stays until both have taken it back }
procedure TEnumHelperTests.Alias_TwiceAndTakenBack;
var
  Color: TTestColor;
begin
  TEnumHelper.RegisterAlias<TTestColor>('tcSky', tcSky);
  TEnumHelper.RegisterAlias<TTestColor>('tcSky', tcSky);
  TEnumHelper.UnregisterAlias<TTestColor>('tcSky', tcSky);
  Chk.IsTrue(TEnumHelper.TryStringToEnum<TTestColor>('tcSky', Color));
  TEnumHelper.UnregisterAlias<TTestColor>('tcSky', tcSky);
  Chk.IsFalse(TEnumHelper.TryStringToEnum<TTestColor>('tcSky', Color));
  TEnumHelper.UnregisterAlias<TTestColor>('tcSky', tcSky);
end;

procedure TEnumHelperTests.Alias_Wrong_IsRefused;
begin
  TEnumHelper.RegisterAlias<TTestColor>('tcSky', tcSky);
  try
    Chk.WillRaise(
      procedure
      begin
        TEnumHelper.RegisterAlias<TTestColor>('TCSKY', tcRed);
      end, EArgumentException, 'the same alias for another value');
    Known(TypeInfo(TTestColor), 'tcSky', Ord(tcSky), 'tcBlue');
    Chk.WillRaise(
      procedure
      begin
        AddEnumElementAliases(TypeInfo(TTestColor), ['a', 'b', 'c', 'd']);
      end, EArgumentException, 'more names than values');
    Chk.WillRaise(
      procedure
      begin
        AddEnumElementAliases(TypeInfo(Integer), ['a']);
      end, EArgumentException, 'no enumeration');
  finally
    RemoveEnumElementAliases(TypeInfo(TTestColor));
  end;
end;

procedure TEnumHelperTests.Alias_InJson;
begin
  TEnumHelper.RegisterAlias<TTestColor>('tcSky', tcSky);
  try
    var Obj := TJsonObject.Parse('{"Color": "tcSky"}') as TJsonObject;
    try
      Chk.IsTrue(TJsonHelper.SafeEnum<TTestColor>(Obj, 'Color', tcGreen) = tcBlue, 'JsonHelpers');
    finally
      Obj.Free;
    end;
    Chk.IsTrue(TJsonMapper.FromJson<TTestPainted>('{"Color": "tcSky"}').Color = tcBlue, 'JsonMapper');
  finally
    RemoveEnumElementAliases(TypeInfo(TTestColor));
  end;
end;

procedure TEnumHelperTests.Alias_ReadWhileRegistered;
begin
  TEnumHelper.RegisterAlias<TTestColor>('tcSky', tcSky);
  try
    var Missed := 0;
    TParallel.&For(1, 2000,
      procedure(I: Integer)
      var
        Color: TTestColor;
      begin
        if I mod 4 = 0 then
        begin
          TEnumHelper.RegisterAlias<TTestLight>('l' + I.ToString, tlOff);
          TEnumHelper.UnregisterAlias<TTestLight>('l' + I.ToString, tlOff);
        end
        else if not TEnumHelper.TryStringToEnum<TTestColor>('tcSky', Color) or (Color <> tcBlue) then
          AtomicIncrement(Missed);
      end);
    Chk.AreEqual(0, Missed);
  finally
    RemoveEnumElementAliases(TypeInfo(TTestColor));
  end;
end;

procedure TEnumHelperTests.Alias_OfTheRtl;
begin
  Known(TypeInfo(TShiftStateEnum), 'ssCommand', Ord(ssCommand), 'ssMeta');
  Known(TypeInfo(TIniFileOption), 'ifoWriteStringBoolean', Ord(ifoWriteStringBoolean), 'ifoStringBoolean');
  Known(TypeInfo(TUpdateStatus), 'susUnmodified', Ord(susUnmodified), 'usUnmodified');
  Known(TypeInfo(TRowUpdateStatus), 'susModified', Ord(susModified), 'usModified');
  Known(TypeInfo(TRowUpdateStatus), 'susInserted', Ord(susInserted), 'usInserted');
  Known(TypeInfo(TRowUpdateStatus), 'susDeleted', Ord(susDeleted), 'usDeleted');
  Chk.IsTrue(TEnumHelper.StringToSet<TShiftState>('[ssCommand,ssCtrl]') = [ssMeta, ssCtrl]);
end;

initialization
  RegisterTest(TEnumHelperTests);

end.
