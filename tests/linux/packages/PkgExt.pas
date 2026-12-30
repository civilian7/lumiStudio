unit PkgExt;
interface
uses
  System.SysUtils, System.Classes, System.Process, System.Crypt, System.CommandLine, System.DllLoader, System.Log.Relay, System.Ipc.Pipe;
type
  TExtPlugin = class(TComponent)
  published
    function Speak: string;
  end;
implementation
function TExtPlugin.Speak: string;
begin

  var Data := TCrypt.UnprotectData(TCrypt.ProtectData(TEncoding.UTF8.GetBytes('secret')));
  Result := TEncoding.UTF8.GetString(Data) + ' ' + Length(TCommandLine.SplitArgs('a "b c" d')).ToString + ' ' +
    BoolToStr(TDllLoader.HasSystemLibrary('libm.so.6'), True) + ' ' + ExecuteProcess('/bin/sh', '-c "exit 7"').ToString;
end;
initialization
  RegisterClass(TExtPlugin);
finalization
  UnRegisterClass(TExtPlugin);
end.
