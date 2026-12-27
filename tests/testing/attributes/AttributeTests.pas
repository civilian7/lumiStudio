unit AttributeTests;

{ the attributes of LumiTests: what they run, in which order and with what }

interface

{$REGION 'uses'}
uses
  System.SysUtils, LumiTests;
{$ENDREGION}

type
  TShade = (shLight, shMiddle, shDark);

  { every test on an object of its own, prepared and cleaned up }
  [Tests]
  TOrderTests = class
  strict private
    FCount: Integer;
    class var FLog: string;
  public
    constructor Create;
    destructor Destroy; override;
    [SetupAll]
    class procedure Begin_;
    [Setup]
    procedure Prepare;
    [TearDown]
    procedure Clean;
    [TearDownAll]
    class procedure Finish;

    [Test]
    procedure First;
    [Test('the second one, on a new object')]
    procedure Second;
    class property Log: string read FLog;
  end;

  { runs after TOrderTests }
  [Tests]
  TAfterOrderTests = class
  public
    [Test]
    procedure TheOrder;
  end;

  { rows of data: each a test }
  [Tests]
  TDataTests = class
  public
    class function Squares: TArray<string>;

    [TestData(10000, 10, 9000)]
    [TestData(10000, 0, 10000)]
    [TestData(9999, 10, 8999)]
    procedure Discounts(AAmount, ARate, AExpected: Integer);

    [TestDataFile('rounding.txt')]
    procedure FromFile(AAmount, ARate, AExpected: Integer);

    [TestDataFrom('Squares')]
    procedure FromFunction(ANumber: Integer; ASquare: Int64);

    [TestData('shMiddle, 12.34, 0.5, 2026-12-27, "a, ""b""", x, true, 255, 18446744073709551615')]
    procedure Types(AShade: TShade; AAmount: Currency; AHalf: Single; ADay: TDateTime; const AText: string; ALetter: Char;
      AFlag: Boolean; ASmall: Byte; ALarge: UInt64);

    [TestData('a, b')]
    procedure OneText(const AText: string);

    [TestData(1, 'one', True)]
    [TestData(2.5, 'two', False)]
    procedure Mixed(ANumber: Double; const AName: string; AFlag: Boolean);
  end;

  TBaseTests = class
  protected
    FSteps: string;
  public
    [Setup]
    procedure PrepareBase;
    [Test]
    procedure Inherited_;
    [Test]
    procedure Overridden; virtual;
  end;

  [Tests]
  TDerivedTests = class(TBaseTests)
  public
    [Setup]
    procedure PrepareDerived;
    procedure Overridden; override;
  end;

  [Tests]
  TPartTests = class
  strict private
    class var FKept: TObject;
  public
    [Test]
    procedure Parts;
    [Test, Ignore('shown as ignored')]
    procedure Ignored;
    [Test]
    procedure Skipped;
    [Test, MayLeak('kept until the program ends')]
    procedure KeepsMemory;
    [TearDownAll]
    class procedure Finish;
  end;

implementation

{ ---- the order ---- }

constructor TOrderTests.Create;
begin
  inherited Create;
  FLog := FLog + 'create ';
end;

destructor TOrderTests.Destroy;
begin
  FLog := FLog + 'free ';
  inherited Destroy;
end;

class procedure TOrderTests.Begin_;
begin
  FLog := FLog + 'all ';
end;

procedure TOrderTests.Prepare;
begin
  FLog := FLog + 'prepare ';
  Inc(FCount);
end;

procedure TOrderTests.Clean;
begin
  FLog := FLog + 'clean ';
end;

class procedure TOrderTests.Finish;
begin
  FLog := FLog + 'finish';
end;

procedure TOrderTests.First;
begin
  FLog := FLog + 'first ';
  Inc(FCount);
  Check.Equal(2, FCount);
end;

procedure TOrderTests.Second;
begin
  FLog := FLog + 'second ';
  Check.Equal(1, FCount);
end;

procedure TAfterOrderTests.TheOrder;
begin
  Check.Equal('all create prepare first clean free create prepare second clean free finish', TOrderTests.Log);
end;

{ ---- the data ---- }

class function TDataTests.Squares: TArray<string>;
begin
  Result := nil;
  for var I := 1 to 3 do
    Result := Result + [Format('%d, %d', [I, I * I])];
end;

procedure TDataTests.Discounts(AAmount, ARate, AExpected: Integer);
begin
  Check.Equal(AExpected, (AAmount * (100 - ARate) + 50) div 100);
end;

procedure TDataTests.FromFile(AAmount, ARate, AExpected: Integer);
begin
  Discounts(AAmount, ARate, AExpected);
end;

procedure TDataTests.FromFunction(ANumber: Integer; ASquare: Int64);
begin
  Check.Equal(ASquare, Int64(ANumber) * ANumber);
end;

procedure TDataTests.Types(AShade: TShade; AAmount: Currency; AHalf: Single; ADay: TDateTime; const AText: string;
  ALetter: Char; AFlag: Boolean; ASmall: Byte; ALarge: UInt64);
begin
  Check.Equal<TShade>(shMiddle, AShade);
  Check.Equal(12.34, AAmount);
  Check.Equal(0.5, AHalf);
  Check.Equal(EncodeDate(2026, 12, 27), ADay);
  Check.Equal('a, "b"', AText);
  Check.Equal('x', ALetter);
  Check.IsTrue(AFlag);
  Check.Equal(255, ASmall);
  Check.Equal(High(UInt64), ALarge);
end;

procedure TDataTests.OneText(const AText: string);
begin
  Check.Equal('a, b', AText);
end;

procedure TDataTests.Mixed(ANumber: Double; const AName: string; AFlag: Boolean);
begin
  Check.Equal(ANumber < 2, AFlag);
  Check.Equal(3, Length(AName));
end;

{ ---- ancestors ---- }

procedure TBaseTests.PrepareBase;
begin
  FSteps := FSteps + 'base ';
end;

procedure TBaseTests.Inherited_;
begin
  Check.Equal('base derived ', FSteps);
end;

procedure TBaseTests.Overridden;
begin
  Check.Fail('the overriding one runs');
end;

procedure TDerivedTests.PrepareDerived;
begin
  FSteps := FSteps + 'derived ';
end;

procedure TDerivedTests.Overridden;
begin
  Check.Equal('base derived ', FSteps);
end;

{ ---- parts ---- }

procedure TPartTests.Parts;
begin
  var Sum := 0;
  for var I := 1 to 3 do
    Test.Run(Format('part %d', [I]),
      procedure
      begin
        Inc(Sum);
        Check.IsTrue(Sum > 0);
      end);
  Check.Equal(3, Sum);
end;

procedure TPartTests.Ignored;
begin
  Check.Fail('an ignored test does not run');
end;

procedure TPartTests.Skipped;
begin
  Test.Skip('nothing to test here');
end;

procedure TPartTests.KeepsMemory;
begin
  var Before := FKept;
  FKept := TObject.Create;
  Before.Free;
  Check.NotNil(FKept);
end;

class procedure TPartTests.Finish;
begin
  FreeAndNil(FKept);
end;

initialization
  RegisterTests([TOrderTests, TAfterOrderTests, TDataTests, TDerivedTests, TPartTests]);
end.
