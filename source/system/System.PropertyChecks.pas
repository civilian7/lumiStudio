unit System.PropertyChecks;

{ What a class knows about its own properties' values that the form check cannot read from RTTI: an object property
  of the class (TMapper's: its XML and statement id) checked as a whole when the build reads a form file.
  The form check (Vcl.FormFile) asks here; a class in a layer below the forms registers its check, so it needs
  nothing of them. }

interface

type
  { The literal properties of the object in the form file, as name, value, name, value ...: '' when they are fine,
    else what is wrong (one sentence). }
  TObjectPropertyCheck = function(const ANamesAndValues: TArray<string>): string;

{ ACheck for the object properties of AClass (and its descendants) in form files. }
procedure RegisterObjectPropertyCheck(AClass: TClass; ACheck: TObjectPropertyCheck);
{ The check of the class or its nearest ancestor that has one (nil: none). }
function FindObjectPropertyCheck(AClass: TClass): TObjectPropertyCheck;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Generics.Collections;
{$ENDREGION}

var
  GChecks: TDictionary<TClass, TObjectPropertyCheck>;

procedure RegisterObjectPropertyCheck(AClass: TClass; ACheck: TObjectPropertyCheck);
begin
  if GChecks = nil then
    GChecks := TDictionary<TClass, TObjectPropertyCheck>.Create;
  GChecks.AddOrSetValue(AClass, ACheck);
end;

function FindObjectPropertyCheck(AClass: TClass): TObjectPropertyCheck;
begin
  Result := nil;
  var Current := AClass;
  while Assigned(GChecks) and Assigned(Current) do
  begin
    if GChecks.TryGetValue(Current, Result) then
      Exit;
    Current := Current.ClassParent;
  end;
end;

initialization

finalization
  FreeAndNil(GChecks);

end.
