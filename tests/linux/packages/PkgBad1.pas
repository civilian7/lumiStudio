unit PkgBad1;
interface
implementation
uses PkgApi;
initialization
  Note('first');
finalization
  Note('~first');
end.
