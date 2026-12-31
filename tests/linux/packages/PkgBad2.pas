unit PkgBad2;
interface
implementation
uses PkgApi, PkgBad1;
initialization
  raise EPlugin.Create('cannot start');
end.
