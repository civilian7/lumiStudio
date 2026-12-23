unit ShellAssert;

{ The assertions the shell's tests are written with, over fpcunit's. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit;
{$ENDREGION}

type
  Assert = class
  public
    class procedure AreEqual(const AExpected, AActual: string; const AMessage: string = ''); overload; static;
    class procedure AreEqual(AExpected, AActual: Int64; const AMessage: string = ''); overload; static;
    class procedure AreEqual(AExpected, AActual: Double; const AMessage: string = ''); overload; static;
    class procedure AreEqual(AExpected, AActual, ATolerance: Double; const AMessage: string = ''); overload; static;
    class procedure AreEqual(AExpected, AActual: Boolean; const AMessage: string = ''); overload; static;
    class procedure AreNotEqual(const AExpected, AActual: string; const AMessage: string = ''); overload; static;
    class procedure AreNotEqual(AExpected, AActual: Int64; const AMessage: string = ''); overload; static;
    class procedure AreSame(AExpected, AActual: TObject; const AMessage: string = ''); overload; static;
    class procedure AreSame(const AExpected, AActual: IInterface; const AMessage: string = ''); overload; static;
    class procedure Contains(const AText, APart: string; const AMessage: string = ''); static;
    class procedure Fail(const AMessage: string); static;
    class procedure IsFalse(AValue: Boolean; const AMessage: string = ''); static;
    class procedure IsTrue(AValue: Boolean; const AMessage: string = ''); static;
    class procedure IsNull(AValue: TObject; const AMessage: string = ''); overload; static;
    class procedure IsNull(const AValue: IInterface; const AMessage: string = ''); overload; static;
    class procedure IsNotNull(AValue: TObject; const AMessage: string = ''); overload; static;
    class procedure IsNotNull(const AValue: IInterface; const AMessage: string = ''); overload; static;
    class procedure WillRaise(const AProc: TProc; AClass: ExceptClass; const AMessage: string = ''); static;
  end;

implementation

class procedure Assert.AreEqual(const AExpected, AActual: string; const AMessage: string);
begin
  TAssert.AssertTrue(Format('%s: expected "%s", got "%s"', [AMessage, AExpected, AActual]), AExpected = AActual);
end;

class procedure Assert.AreEqual(AExpected, AActual: Int64; const AMessage: string);
begin
  TAssert.AssertTrue(Format('%s: expected %d, got %d', [AMessage, AExpected, AActual]), AExpected = AActual);
end;

class procedure Assert.AreEqual(AExpected, AActual: Double; const AMessage: string);
begin
  TAssert.AssertTrue(Format('%s: expected %g, got %g', [AMessage, AExpected, AActual]), Abs(AExpected - AActual) < 1E-9);
end;

class procedure Assert.AreEqual(AExpected, AActual, ATolerance: Double; const AMessage: string);
begin
  TAssert.AssertTrue(Format('%s: expected %g, got %g', [AMessage, AExpected, AActual]), Abs(AExpected - AActual) <= ATolerance);
end;

class procedure Assert.AreEqual(AExpected, AActual: Boolean; const AMessage: string);
begin
  TAssert.AssertTrue(Format('%s: got %s', [AMessage, BoolToStr(AActual, True)]), AExpected = AActual);
end;

class procedure Assert.AreNotEqual(const AExpected, AActual: string; const AMessage: string);
begin
  TAssert.AssertTrue(Format('%s: both "%s"', [AMessage, AActual]), AExpected <> AActual);
end;

class procedure Assert.AreNotEqual(AExpected, AActual: Int64; const AMessage: string);
begin
  TAssert.AssertTrue(Format('%s: both %d', [AMessage, AActual]), AExpected <> AActual);
end;

class procedure Assert.AreSame(AExpected, AActual: TObject; const AMessage: string);
begin
  TAssert.AssertTrue(AMessage + ': not the same object', AExpected = AActual);
end;

class procedure Assert.AreSame(const AExpected, AActual: IInterface; const AMessage: string);
begin
  TAssert.AssertTrue(AMessage + ': not the same interface', (AExpected as IInterface) = (AActual as IInterface));
end;

class procedure Assert.Contains(const AText, APart: string; const AMessage: string);
begin
  TAssert.AssertTrue(Format('%s: "%s" is not in "%s"', [AMessage, APart, AText]), Pos(APart, AText) > 0);
end;

class procedure Assert.Fail(const AMessage: string);
begin
  TAssert.Fail(AMessage);
end;

class procedure Assert.IsFalse(AValue: Boolean; const AMessage: string);
begin
  TAssert.AssertTrue(AMessage + ': expected False', not AValue);
end;

class procedure Assert.IsTrue(AValue: Boolean; const AMessage: string);
begin
  TAssert.AssertTrue(AMessage + ': expected True', AValue);
end;

class procedure Assert.IsNull(AValue: TObject; const AMessage: string);
begin
  TAssert.AssertTrue(AMessage + ': expected nil', AValue = nil);
end;

class procedure Assert.IsNull(const AValue: IInterface; const AMessage: string);
begin
  TAssert.AssertTrue(AMessage + ': expected nil', AValue = nil);
end;

class procedure Assert.IsNotNull(AValue: TObject; const AMessage: string);
begin
  TAssert.AssertTrue(AMessage + ': nil', AValue <> nil);
end;

class procedure Assert.IsNotNull(const AValue: IInterface; const AMessage: string);
begin
  TAssert.AssertTrue(AMessage + ': nil', AValue <> nil);
end;

class procedure Assert.WillRaise(const AProc: TProc; AClass: ExceptClass; const AMessage: string);
begin
  try
    AProc();
  except
    on Error: Exception do
    begin
      TAssert.AssertTrue(Format('%s: expected %s, got %s: %s', [AMessage, AClass.ClassName, Error.ClassName,
        Error.Message]), (AClass = nil) or Error.InheritsFrom(AClass));
      Exit;
    end;
  end;
  TAssert.Fail(AMessage + ': no exception');
end;

end.
