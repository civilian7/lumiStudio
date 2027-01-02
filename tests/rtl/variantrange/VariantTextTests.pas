/// <summary>What WriteStr and an interpolated string write for a Variant: the text of the value it holds.</summary>
unit VariantTextTests;

interface

{$REGION 'uses'}
uses
  System.Variants,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TVariantTextTests = class(TTestCase)
  published
    procedure WriteStr_WritesTheValue;
    procedure WriteStr_KeepsEveryLetter;
    procedure Null_IsEmpty;
    procedure Interpolation_WritesTheValue;
  end;

implementation

const
  Letters = #$4F60#$1EBF#$0E01#$D55C;

function Written(const AValue: Variant): string;
begin
  WriteStr(Result, '[', AValue, '|', AValue:6, ']');
end;

procedure TVariantTextTests.WriteStr_WritesTheValue;
begin
  Chk.AreEqual('[5|     5]', Written(5));
  Chk.AreEqual('[True|  True]', Written(True));
  Chk.AreEqual('[ab|    ab]', Written('ab'));
end;

procedure TVariantTextTests.WriteStr_KeepsEveryLetter;
begin
  Chk.AreEqual('[' + Letters + '|  ' + Letters + ']', Written(Letters));
end;

procedure TVariantTextTests.Null_IsEmpty;
begin
  Chk.AreEqual('[|      ]', Written(Null));
  Chk.AreEqual('[|      ]', Written(Unassigned));
end;

procedure TVariantTextTests.Interpolation_WritesTheValue;
begin
  var Value: Variant := 5;
  Chk.AreEqual('[5]', $'[{Value}]');
  Chk.AreEqual('[6]', $'[{Value + 1}]');
  Value := Letters;
  Chk.AreEqual(Letters, $'{Value}');
  Value := Null;
  Chk.AreEqual('[]', $'[{Value}]');
end;

initialization
  RegisterTest(TVariantTextTests);

end.
