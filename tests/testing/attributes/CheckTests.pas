unit CheckTests;

{ Check: that what is right passes, and that what is wrong fails, with its words }

interface

{$REGION 'uses'}
uses
  System.SysUtils, LumiTests;
{$ENDREGION}

type
  EPriceError = class(Exception);
  EDeeperError = class(EPriceError);

  TPoint3 = record
    X, Y, Z: Integer;
  end;

  [Tests]
  TCheckTests = class
  strict private
    { AAction fails a check, and says AText }
    procedure Fails(const AAction: TProc; const AText: string);
  public
    [Test]
    procedure Passes;
    [Test]
    procedure Numbers;
    [Test]
    procedure Texts;
    [Test]
    procedure LongTexts;
    [Test]
    procedure Values;
    [Test]
    procedure Conditions;
    [Test]
    procedure Exceptions;
    [Test]
    procedure Everything;
  end;

implementation

procedure TCheckTests.Fails(const AAction: TProc; const AText: string);
begin
  var Mark := TTestNotes.Mark;
  var Said := '';
  try
    AAction();
  except
    on E: ECheckFailed do
      Said := E.Message;
  end;
  { this one was meant }
  TTestNotes.Return(Mark);
  Check.Equal(AText, Said);
end;

procedure TCheckTests.Passes;
begin
  Check.Equal(3, 1 + 2);
  Check.Equal('a', Copy('abc', 1, 1));
  Check.Equal(True, 1 < 2);
  var Amount: Currency := 0.1;
  Check.Equal(0.1, Amount);
  Check.Equal(Amount, Amount);
  Check.Equal<TArray<string>>(['a', 'b'], ['a', 'b']);
  Check.NotEqual(3, 4);
  Check.NotEqual('a', 'A');
  Check.Near(0.3, 0.1 + 0.2, 1E-12);
  Check.IsTrue(True);
  Check.IsFalse(False);
  Check.IsNil(TObject(nil));
  Check.NotNil(Self);
  Check.Contains('bc', 'abcd');
  Check.NoError(procedure begin end);
end;

procedure TCheckTests.Numbers;
begin
  Fails(procedure begin Check.Equal(3, 4); end, 'expected 3 but was 4');
  Fails(procedure begin Check.Equal(3, 4, 'items'); end, 'items: expected 3 but was 4');
  Fails(procedure begin Check.Equal(0.3, 0.1 + 0.2); end, 'expected 0.3 but was 0.30000000000000004');
  Fails(procedure begin Check.NotEqual(4, 4); end, 'expected a value other than 4');
  { 12.34567 is no amount of four decimals }
  Fails(procedure begin var Amount: Currency := 12.3457; Check.Equal(12.34567, Amount); end, 'expected 12.34567 but was 12.3457');
  Fails(procedure begin Check.Near(1, 1.5, 0.1); end, 'expected 1 (within 0.1) but was 1.5');
  { not equal to itself, and not near it either }
  Fails(procedure begin Check.Near(1, 0 / StrToFloat('0'), 0.1); end, 'expected 1 (within 0.1) but was Nan');
end;

procedure TCheckTests.Texts;
begin
  Fails(procedure begin Check.Equal('one', 'two'); end, 'expected "one" but was "two"');
  Fails(procedure begin Check.Equal('', ' '); end, 'expected "" but was " "');
  Fails(procedure begin Check.Contains('x', 'abc'); end, '"x" is not in "abc"');
end;

procedure TCheckTests.LongTexts;
begin
  Fails(
    procedure
    begin
      Check.Equal('one'#10'two'#10'three', 'one'#10'2'#10'three');
    end, 'the texts differ from line 2 on (- expected, + was)'#10'  one'#10'- two'#10'+ 2'#10'  three');
end;

procedure TCheckTests.Values;
begin
  Fails(procedure begin Check.Equal<TArray<Integer>>([1, 2], [1, 3]); end, 'expected [1, 2] but was [1, 3]');
  Fails(procedure begin Check.Equal<TArray<Integer>>([1, 2], [1]); end, 'expected [1, 2] but was [1]');
  var One := Default(TPoint3);
  var Other := One;
  Check.Equal<TPoint3>(One, Other);
  Other.Z := 7;
  Fails(procedure begin Check.Equal<TPoint3>(One, Other); end, 'expected (X: 0; Y: 0; Z: 0) but was (X: 0; Y: 0; Z: 7)');
end;

procedure TCheckTests.Conditions;
begin
  Fails(procedure begin Check.IsTrue(False, 'it is ready'); end, 'it is ready');
  Fails(procedure begin Check.IsFalse(True); end, 'expected False but was True');
  Fails(procedure begin Check.IsNil(Self); end, 'expected nil but was a TCheckTests');
  Fails(procedure begin Check.NotNil(TObject(nil)); end, 'expected an object but was nil');
  Fails(procedure begin Check.Fail('no'); end, 'no');
end;

procedure TCheckTests.Exceptions;
begin
  Check.Raises<EPriceError>(procedure begin raise EPriceError.Create('110 %'); end);
  Check.Raises<EPriceError>(procedure begin raise EDeeperError.Create('110 %'); end, '110');
  Check.Raises(EPriceError, procedure begin raise EPriceError.Create('110 %'); end);
  Fails(
    procedure
    begin
      Check.Raises<EPriceError>(procedure begin end);
    end, 'expected EPriceError but nothing was raised');
  Fails(
    procedure
    begin
      Check.Raises<EPriceError>(procedure begin raise EPriceError.Create('low'); end, 'high');
    end, 'EPriceError was raised, but "high" is not in its message: low');
  Fails(
    procedure
    begin
      Check.NoError(procedure begin raise EPriceError.Create('low'); end);
    end, 'expected no exception but EPriceError was raised: low');
  { a check that fails inside is not the exception that was asked for }
  Fails(
    procedure
    begin
      Check.Raises<Exception>(procedure begin Check.Equal(1, 2); end);
    end, 'expected 1 but was 2');
end;

procedure TCheckTests.Everything;
begin
  var Mark := TTestNotes.Mark;
  var Reached := False;
  try
    Check.All(
      procedure
      begin
        Check.Equal(1, 2);
        Check.Equal('a', 'b');
        Reached := True;
      end);
  except
    on E: ECheckFailed do
      Check.Contains('expected 1', E.Message);
  end;
  var Count := TTestNotes.Mark - Mark;
  TTestNotes.Return(Mark);
  Check.IsTrue(Reached);
  Check.Equal(2, Count);
end;

initialization
  RegisterTests([TCheckTests]);
end.
