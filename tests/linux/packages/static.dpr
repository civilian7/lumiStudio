program static;
{ a program with its own RTL cannot load a package }
uses
  System.SysUtils;
begin
  try
    LoadPackage('libtoppkg.so');
    WriteLn('FAIL loaded');
  except
    on E: EPackageError do
      WriteLn('ok   ', E.Message);
  end;
end.
