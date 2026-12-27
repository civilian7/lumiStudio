unit OldTests;

{ a TTestCase beside the classes with attributes, in one program }

interface

{$REGION 'uses'}
uses
  LumiTests, fpcunit;
{$ENDREGION}

type
  TOldTests = class(TTestCase)
  private
    FReady: Boolean;
  protected
    procedure SetUp; override;
  published
    procedure TestOldNames;
    procedure TestNewChecks;
  end;

implementation

procedure TOldTests.SetUp;
begin
  FReady := True;
end;

procedure TOldTests.TestOldNames;
begin
  CheckTrue(FReady);
  CheckEquals(3, 1 + 2);
end;

procedure TOldTests.TestNewChecks;
begin
  TCheck.IsTrue(FReady);
  TCheck.Equal(3, 1 + 2);
end;

initialization
  RegisterTests([TOldTests]);
end.
