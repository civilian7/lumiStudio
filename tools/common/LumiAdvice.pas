unit LumiAdvice;

{ What to do about a problem that carries no fix of its own, by diagnostic code: data\advice.json, for the IDE's
  agent API and lumi's --json output }

interface

{ The advice for ACode ('LUMI4001'); '' when there is none }
function AdviceFor(const ACode: string): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.IOUtils, System.Json;
{$ENDREGION}

var
  Advices: TJsonObject = nil;
  Loaded: Boolean = False;

procedure Load;
begin
  Loaded := True;
  var Bin := ExtractFilePath(ParamStr(0));
  var FileName := Bin + 'data\advice.json';
  if not FileExists(FileName) then
    FileName := ExpandFileName(Bin + '..\source\ide\data\advice.json');
  if FileExists(FileName) then
    Advices := ParseJsonObject(TFile.ReadAllText(FileName, TEncoding.UTF8));
end;

function AdviceFor(const ACode: string): string;
begin
  if not Loaded then
    Load;
  Result := if Assigned(Advices) then Advices.S[ACode] else '';
end;

finalization
  Advices.Free;
end.
