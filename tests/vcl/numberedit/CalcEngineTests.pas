{ TCalcEngine: what the display shows after a row of keys. }
unit CalcEngineTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Decimals,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.CalcEngine;
{$ENDREGION}

type
  TCalcEngineTests = class(TTestCase)
  private
    FEngine: TCalcEngine;
    { the display after the keys }
    function  After(const AKeys: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TenthsAddUp;
    procedure LargeNumbersKeepTheirLastDigit;
    procedure RepeatedEquals;
    procedure OperatorsInARow;
    procedure DivideByZeroIsAnError;
    procedure ThirdsComeBack;
    procedure CurrencyRoundsAtEachStep;
    procedure PercentTwoWays;
    procedure SmallAndLarge;
  end;

implementation

procedure TCalcEngineTests.SetUp;
begin
  FEngine := TCalcEngine.Create;
end;

procedure TCalcEngineTests.TearDown;
begin
  FreeAndNil(FEngine);
end;

function TCalcEngineTests.After(const AKeys: string): string;
begin
  FEngine.Reset;
  for var Key in AKeys do
    if Key = '~' then
      FEngine.Press(ckSign)
    else
      Chk.IsTrue(FEngine.PressChar(Key), Key);
  Result := FEngine.Display;
end;

procedure TCalcEngineTests.TenthsAddUp;
begin
  Chk.AreEqual('0.3', After('0.1+0.2='));
  Chk.IsTrue(FEngine.Number = 0.3, 'exactly');
  Chk.AreEqual('1', After('0+0.1=========='));
  Chk.IsTrue(FEngine.Number = 1, 'ten tenths');
end;

procedure TCalcEngineTests.LargeNumbersKeepTheirLastDigit;
begin
  Chk.AreEqual('9223372036854775807', After('9223372036854775806+1='));
  Chk.AreEqual('9007199254740993', After('9007199254740992+1='));
  Chk.AreEqual('1219326311126352690', After('1234567890*987654321='));
  FEngine.ValueKind := cvkCurrency;
  Chk.AreEqual('922337203685477.5807', After('922337203685477.5806+0.0001='));
end;

procedure TCalcEngineTests.RepeatedEquals;
begin
  Chk.AreEqual('11', After('2+3==='));
  Chk.AreEqual('-4', After('2+3==~+4='), 'the sign of a result');
end;

procedure TCalcEngineTests.OperatorsInARow;
begin
  Chk.AreEqual('6', After('2+*3='));
  Chk.AreEqual('5', After('2+3+'));
  Chk.AreEqual('20', After('2+3*4='));
end;

procedure TCalcEngineTests.DivideByZeroIsAnError;
begin
  After('1/0=');
  Chk.IsTrue(FEngine.HasError);
  Chk.IsTrue(FEngine.Number = 0);
  FEngine.PressChar('7');
  Chk.IsFalse(FEngine.HasError);
  Chk.AreEqual('7', FEngine.Display);
end;

procedure TCalcEngineTests.ThirdsComeBack;
begin
  Chk.AreEqual('0.333333333333333', After('1/3='));
  Chk.AreEqual('1', After('1/3*3='));
end;

procedure TCalcEngineTests.CurrencyRoundsAtEachStep;
begin
  FEngine.ValueKind := cvkCurrency;
  Chk.AreEqual('0.3333', After('1/3='));
  Chk.AreEqual('0.9999', After('1/3*3='));
  { an exact half to the even digit, as a Currency rounds }
  Chk.AreEqual('0.0002', After('0.0005/2='));
  Chk.AreEqual('0.0008', After('0.0015/2='));
end;

procedure TCalcEngineTests.PercentTwoWays;
begin
  Chk.AreEqual('1200.1', After('1200+10%='));
  FEngine.PercentOfBase := True;
  Chk.AreEqual('1320', After('1200+10%='));
  Chk.AreEqual('1080', After('1200-10%='));
  Chk.AreEqual('120', After('1200*10%='));
  Chk.AreEqual('0.1', After('10%'));
end;

procedure TCalcEngineTests.SmallAndLarge;
begin
  Chk.AreEqual('0.00001', After('0.0001/10='));
  Chk.AreEqual('1E-6', After('0.00001/10=').Replace('E-06', 'E-6').Replace('E-006', 'E-6'));
  { far past what fits it is an error, not an exception }
  var Keys := '9999999999*9999999999=';
  After(Keys + StringOfChar('=', 40));
  Chk.IsTrue(FEngine.HasError);
end;

initialization
  RegisterTest(TCalcEngineTests);

end.
