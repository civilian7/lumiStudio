unit IdeScriptSite;

{ What the test script window asks of the IDE, so that it can be tested without one. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Json, IdeScriptCode;
{$ENDREGION}

type
  TScriptProject = record
    Folder: string;
    Scripts: TArray<string>;
  end;

  { a test of a script as it ran last. Line: of the failure, from 1; 0 none }
  TScriptResult = record
    Script, Name, Status, Message: string;
    Line, Milliseconds: Integer;
    { the sources have changed since }
    IsOld: Boolean;
  end;

  TScriptResults = record
    Results: TArray<TScriptResult>;
    { the test program did not build, so nothing ran }
    IsBroken: Boolean;
  end;

  TScriptSite = class abstract
  public
    { the folder of the project that is open, '' none }
    function ProjectFolder: string; virtual; abstract;
    { the test projects of it with their scripts, and the classes of the forms }
    function Projects(out AFormClasses: TArray<string>): TArray<TScriptProject>; virtual; abstract;
    { the components of a form; nil when there is no such form }
    function PartsOf(const AFormClass: string): TArray<TScriptNamed>; virtual; abstract;
    { makes a script for a form and returns its file; raises when there is one }
    function AddScript(const AFormClass: string): string; virtual; abstract;
    { runs tests (test.run's names) and comes back when they are over; messages are handled meanwhile }
    function Run(const AOnly: string): TScriptResults; virtual; abstract;
    { the last results, without running }
    function LastResults: TScriptResults; virtual; abstract;
    procedure Stop; virtual; abstract;
    { an option of the IDE's editor, '' not known }
    function EditorOption(const AKey: string): string; virtual; abstract;
  end;

{ the results in an answer of test.run or test.list: those of scripts alone }
function ScriptResultsOf(const AAnswer: string): TScriptResults;
{ the class the tests of a script have: OrderForm of OrderForm.test.js }
function ScriptClassOf(const AFileName: string): string;

implementation

function ScriptResultsOf(const AAnswer: string): TScriptResults;
begin
  Result := Default(TScriptResults);
  var Doc := autofree ParseJsonObject(AAnswer);
  if Doc = nil then
    Exit;
  Result.IsBroken := Doc.A['buildFailed'].Count > 0;
  for var I := 0 to Doc.A['tests'].Count - 1 do
  begin
    var Test := Doc.A['tests'].O[I];
    if Test.S['script'] = '' then
      Continue;
    var Item := Default(TScriptResult);
    Item.Script := Test.S['script'];
    Item.Name := Test.S['method'];
    Item.Status := Test.S['status'];
    Item.IsOld := Test.B['old'];
    Item.Message := Test.S['message'];
    Item.Line := Test.I['line'];
    Item.Milliseconds := Test.I['ms'];
    Result.Results := Result.Results + [Item];
  end;
end;

{ as Testing.Scripts and LumiTestScripts name it }
function ScriptClassOf(const AFileName: string): string;
begin
  Result := ExtractFileName(AFileName);
  if Result.ToLower.EndsWith('.test.js') then
    Result := Copy(Result, 1, Length(Result) - Length('.test.js'));
  Result := Result.Replace('.', '_').Replace(',', '_');
end;

end.
