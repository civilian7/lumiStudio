unit LumiData;

{ Where the IDE's and lumi's data files are }

interface

{ The data file AName ('advice.json', 'agents\AGENTS.md'): in data\ beside the program, else in source\ide\data of
  the sources the program was built in. '' when it is in neither }
function LumiDataFile(const AName: string): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

function LumiDataFile(const AName: string): string;
begin
  var Bin := ExtractFilePath(ParamStr(0));
  Result := Bin + 'data\' + AName;
  if FileExists(Result) then
    Exit;
  Result := ExpandFileName(Bin + '..\source\ide\data\' + AName);
  if not FileExists(Result) then
    Result := '';
end;

end.
