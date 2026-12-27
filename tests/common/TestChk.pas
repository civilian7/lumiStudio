unit TestChk;

{ The names the ported tests wrote (DUnitX's Assert) for the checks of LumiTests. New tests use Check. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.DB,
  Testing.Checks;
{$ENDREGION}

type
  Chk = class
  public
    class procedure AreEqual(AExpected, AActual: Integer; const AMsg: string = ''); overload; static;
    class procedure AreEqual(AExpected, AActual: Int64; const AMsg: string = ''); overload; static;
    class procedure AreEqual(const AExpected, AActual: string; const AMsg: string = ''); overload; static;
    class procedure AreEqual(AExpected, AActual: Boolean; const AMsg: string = ''); overload; static;
    class procedure AreEqual(AExpected, AActual: TFieldType; const AMsg: string = ''); overload; static;
    class procedure AreEqual(AExpected, AActual, ADelta: Double; const AMsg: string = ''); overload; static;
    class procedure AreNotEqual(AUnexpected, AActual: Integer; const AMsg: string = ''); overload; static;
    class procedure AreNotEqual(const AUnexpected, AActual: string; const AMsg: string = ''); overload; static;
    class procedure Contains(const AText, ASub: string; const AMsg: string = ''); static;
    class procedure IsTrue(ACondition: Boolean; const AMsg: string = ''); static;
    class procedure IsFalse(ACondition: Boolean; const AMsg: string = ''); static;
    class procedure IsNull(AValue: TObject; const AMsg: string = ''); static;
    class procedure IsNotNull(AValue: TObject; const AMsg: string = ''); static;
    class procedure WillRaise(const AProc: TProc; AClass: ExceptClass; const AMsg: string = ''); static;
  end;

implementation

class procedure Chk.AreEqual(AExpected, AActual: Integer; const AMsg: string);
begin
  TCheck.Equal(AExpected, AActual, AMsg);
end;

class procedure Chk.AreEqual(AExpected, AActual: Int64; const AMsg: string);
begin
  TCheck.Equal(AExpected, AActual, AMsg);
end;

class procedure Chk.AreEqual(const AExpected, AActual: string; const AMsg: string);
begin
  TCheck.Equal(AExpected, AActual, AMsg);
end;

class procedure Chk.AreEqual(AExpected, AActual: Boolean; const AMsg: string);
begin
  TCheck.Equal(AExpected, AActual, AMsg);
end;

class procedure Chk.AreEqual(AExpected, AActual: TFieldType; const AMsg: string);
begin
  TCheck.Equal<TFieldType>(AExpected, AActual, AMsg);
end;

class procedure Chk.AreEqual(AExpected, AActual, ADelta: Double; const AMsg: string);
begin
  TCheck.Near(AExpected, AActual, ADelta, AMsg);
end;

class procedure Chk.AreNotEqual(AUnexpected, AActual: Integer; const AMsg: string);
begin
  TCheck.NotEqual(AUnexpected, AActual, AMsg);
end;

class procedure Chk.AreNotEqual(const AUnexpected, AActual: string; const AMsg: string);
begin
  TCheck.NotEqual(AUnexpected, AActual, AMsg);
end;

class procedure Chk.Contains(const AText, ASub: string; const AMsg: string);
begin
  TCheck.Contains(ASub, AText, AMsg);
end;

class procedure Chk.IsTrue(ACondition: Boolean; const AMsg: string);
begin
  TCheck.IsTrue(ACondition, AMsg);
end;

class procedure Chk.IsFalse(ACondition: Boolean; const AMsg: string);
begin
  TCheck.IsFalse(ACondition, AMsg);
end;

class procedure Chk.IsNull(AValue: TObject; const AMsg: string);
begin
  TCheck.IsNil(AValue, AMsg);
end;

class procedure Chk.IsNotNull(AValue: TObject; const AMsg: string);
begin
  TCheck.NotNil(AValue, AMsg);
end;

class procedure Chk.WillRaise(const AProc: TProc; AClass: ExceptClass; const AMsg: string);
begin
  TCheck.Raises(AClass, AProc, '', AMsg);
end;

end.
