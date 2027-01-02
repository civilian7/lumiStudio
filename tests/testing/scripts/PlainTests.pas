unit PlainTests;

{ A test in Pascal beside the scripts, and the form that one of them has made for it. }

interface

uses
  LumiTests;

type
  [Tests]
  TPlainTests = class
  public
    [Test] procedure RunsBesideTheScripts;
  end;

implementation

uses
  Testing.Scripts, Vcl.Forms, GreetingUnit;

procedure TPlainTests.RunsBesideTheScripts;
begin
  Check.Equal(3, 1 + 2);
end;

initialization
  RegisterTests([TPlainTests]);
  RegisterScriptForm('TGreetingForm',
    function: TForm
    begin
      Result := TGreetingForm.CreateFor('Kim');
    end);
end.
