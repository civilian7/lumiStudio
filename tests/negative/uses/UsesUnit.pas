unit UsesUnit;

{ A unit that forgets a uses entry (TEdit: Vcl.Edit) and keeps one it does
  not need (Win32.Foundation; a unit with an initialization section would
  not be reported). }

interface

uses
  Classes, Win32.Foundation;

procedure MakeEdit;

implementation

procedure MakeEdit;
var
  E: TEdit;
begin
  E := TEdit.Create(nil);
  E.Free;
end;

end.