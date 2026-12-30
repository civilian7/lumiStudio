unit Winapi.CommonTypes;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ The part of Delphi's Winapi.CommonTypes that the platform uses. }

interface

{ enumerations of Windows: 4 bytes, as it writes them into "out" parameters }
{$MINENUMSIZE 4}

{$SCOPEDENUMS ON}

type
  AsyncStatus = (Started = 0, Completed = 1, Canceled = 2, Error = 3);
  PAsyncStatus = ^AsyncStatus;

implementation

end.
