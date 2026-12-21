/// <summary>The tooltip a program gets from vcl alone (2026-12-21: Vcl.HintWindow moved down from vclctrls): the
/// themed window, whose simple HTML (b, i, code, br, span color) is laid out without its tags.</summary>
unit HintTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinControls,
  Vcl.WinForms;
{$ENDREGION}

type
  THintTests = class(TTestCase)
  published
    procedure WindowClass_IsTheThemedOne;
    procedure Html_TagsAreNotText;
    procedure Html_BreakMakesTwoLines;
  end;

implementation

procedure THintTests.WindowClass_IsTheThemedOne;
begin
  Chk.AreEqual('THintWindow', HintWindowClass.ClassName, 'the base package''s tooltip');
end;

procedure THintTests.Html_TagsAreNotText;
begin
  var Hint := HintWindowClass.Create(nil);
  try
    var Plain := Hint.CalcHintRect(1000, 'Save all', nil);
    var Html := Hint.CalcHintRect(1000, '<b>Save</b> <i>all</i>', nil);
    var Tags := Hint.CalcHintRect(1000, '<x>Save</x> <y>all</y>', nil);
    Chk.IsTrue(Html.Width < Plain.Width + 20, Format('as wide as the text (%d, plain %d)', [Html.Width, Plain.Width]));
    Chk.IsTrue(Tags.Width > Plain.Width + 20, Format('unknown tags stay text (%d)', [Tags.Width]));
  finally
    Hint.Free;
  end;
end;

procedure THintTests.Html_BreakMakesTwoLines;
begin
  var Hint := HintWindowClass.Create(nil);
  try
    var One := Hint.CalcHintRect(1000, '<b>Run</b> the project', nil);
    var Two := Hint.CalcHintRect(1000, '<b>Run</b><br>the project', nil);
    Chk.IsTrue(Two.Height > One.Height + 5, Format('a second line (%d, one %d)', [Two.Height, One.Height]));
  finally
    Hint.Free;
  end;
end;

initialization
  RegisterTest(THintTests);

end.
