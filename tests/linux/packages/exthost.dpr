program exthost;
{ over the three packages of the runtime; a package that says "requires rtlwin, rtl, rtlwinx" is loaded while it runs }
uses
  cthreads, System.SysUtils, System.Classes, System.Crypt;
type
  TSpeak = function: string of object;
var
  M: TMethod;
begin
  WriteLn(if TCrypt.HashString('abc') <> '' then 'ok hash' else 'FAIL hash');
  var H := LoadPackage('libextpkg.so');
  WriteLn(if FindClass('TExtPlugin') <> nil then 'ok loaded' else 'FAIL loaded');
  var P := TComponentClass(FindClass('TExtPlugin')).Create(nil);
  M.Code := P.MethodAddress('Speak'); M.Data := P;
  var S := TSpeak(M)();
  WriteLn(if S = 'secret 3 True 7' then 'ok ' else 'FAIL ', S);
  P.Free; UnloadPackage(H); WriteLn('ok unloaded');
end.
