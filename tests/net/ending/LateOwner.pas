unit LateOwner;

{ Something the program owns and that is freed when the network layer is finalized already: this unit does not use the
  layer, and it is initialized before it. A form or a component may be in the same place. }

interface

type
  TLateWork = reference to procedure;

var
  LateWork: TLateWork;

implementation

{$REGION 'uses'}
uses
  { finalized after this one: a thread can still be waited for here }
  System.Classes;
{$ENDREGION}

initialization

finalization
  if Assigned(LateWork) then
    LateWork();
  LateWork := nil;

end.
