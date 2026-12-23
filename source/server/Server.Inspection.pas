unit Server.Inspection;

{ "lumiserver check" and "describe" run by another program: in a process of their own at the worker's level, since both
  run the services' code, and with this program's environment. The supervisor does it for the administration, so that
  secrets and permissions are those the server itself has. }

interface

{$REGION 'uses'}
uses
  System.Json;
{$ENDREGION}

const
  { what stands beside the services folder while a change is made: the folder to come, and the one before }
  NextFolder = '.next';
  PreviousFolder = '.prev';
  ServerProgram = 'lumiserver.exe';

{ the report, the caller's to free. Raises when the process gives none. AProgram: the lumiserver.exe that will run it, ''
  for the one beside this program }
function InspectConfig(const AConfigFile, AServicesFolder: string; AWithDatabases: Boolean;
  const AProgram: string = ''): TJsonObject;
function InspectPackage(const APackageFile, AServicesFolder: string; const AProgram: string = ''): TJsonObject;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Server.WorkerProcess;
{$ENDREGION}

const
  LongestMs = 60000;

{ lumiserver itself, or the one beside this program }
function RunInspection(const AProgram, AArguments, AFolder: string): TJsonObject;
begin
  var Output := '';
  var ProgramFile := if AProgram <> '' then AProgram else ExtractFilePath(ParamStr(0)) + ServerProgram;
  var Code := RunLowered('"' + ProgramFile + '" ' + AArguments + ' --json', AFolder, LongestMs, Output);

  { what a service writes to the console by itself comes before the report }
  var Start := if Output.StartsWith('{') then 0 else Output.LastIndexOf(#10'{') + 1;
  Result := nil;
  if (Start > 0) or Output.StartsWith('{') then
    try
      var Parsed := TJsonBaseObject.Parse(Output.Substring(Start));
      if Parsed is TJsonObject then
        Result := TJsonObject(Parsed)
      else
        Parsed.Free;
    except
      on EJsonParserException do
        Result := nil;
    end;
  if Result = nil then
    raise Exception.CreateFmt('the check broke off with %d: %s', [Code, Output.Trim]);
end;

function InspectConfig(const AConfigFile, AServicesFolder: string; AWithDatabases: Boolean;
  const AProgram: string): TJsonObject;
begin
  Result := RunInspection(AProgram, Format('check "%s" --services "%s"%s', [AConfigFile,
    ExcludeTrailingPathDelimiter(AServicesFolder), if AWithDatabases then ' --databases' else '']),
    ExtractFilePath(AConfigFile));
end;

function InspectPackage(const APackageFile, AServicesFolder: string; const AProgram: string): TJsonObject;
begin
  Result := RunInspection(AProgram, Format('describe "%s" --services "%s"', [APackageFile,
    ExcludeTrailingPathDelimiter(AServicesFolder)]), ExtractFilePath(APackageFile));
end;

end.
