unit LumiMcpTools;

{ The tools lumi mcp offers without the IDE: each is a lumi command, run as its own process in the project folder.
  Their names start with lumi_, so none is taken for one of the IDE's. }

interface

{$REGION 'uses'}
uses
  System.Json;
{$ENDREGION}

{ the tool objects of tools/list, added to ATools }
procedure AddCliTools(ATools: TJsonArray);
{ True: AName is one of them }
function IsCliTool(const AName: string): Boolean;
{ the result object of tools/call (content, isError). ALumi: the lumi.exe that runs the command. AArguments may be
  nil. The caller frees the result }
function CallCliTool(const AName: string; AArguments: TJsonObject; const ALumi: string): TJsonObject;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.IOUtils, System.NetEncoding, LumiRun;
{$ENDREGION}

const
  { a result longer than this is cut: an agent reads all of it }
  MostText = 60000;
  MostPictures = 8;

type
  TCliTool = record
    Name: string;
    Description: string;
    { the input schema's properties and its required names }
    Properties: string;
    Required: string;
  end;

const
  Folder = '"folder":{"type":"string","description":"the project folder; default: where lumi mcp was started"}';
  Files = '"files":{"type":"array","items":{"type":"string"},"description":"form files, relative to the folder"}';

  Tools: array[0..21] of TCliTool = (
    (Name: 'lumi_build'; Description: 'Compile the project. fix: put the uses clauses right first.';
      Properties: Folder + ',"fix":{"type":"boolean"}'; Required: ''),
    (Name: 'lumi_lint'; Description: 'Code that compiles but is likely wrong.'; Properties: Folder; Required: ''),
    (Name: 'lumi_tests'; Description: 'Build and run a test project. only: one class or method.';
      Properties: Folder + ',"only":{"type":"string"}'; Required: ''),
    (Name: 'lumi_api'; Description: 'The declaration and comment of a type, member or routine (TButton.OnClick). ' +
      'Look it up instead of guessing. Name not known: give search (words) instead of name. brief: without inherited ' +
      'names and examples.'; Properties: Folder + ',"name":{"type":"string"},"search":{"type":"string"},"brief":{"type":"boolean"}';
      Required: ''),
    (Name: 'lumi_form_schema'; Description: 'The properties and events a form file may set, by class (or ' +
      'Class.Property). brief: one line a property, without descriptions.';
      Properties: Folder + ',"classes":{"type":"array","items":{"type":"string"}},"brief":{"type":"boolean"}';
      Required: '"classes"'),
    (Name: 'lumi_form_check'; Description: 'Classes, properties and values of form files.';
      Properties: Folder + ',' + Files; Required: '"files"'),
    (Name: 'lumi_form_layout'; Description: 'Texts that do not fit, controls outside their parent or over each ' +
      'other, and wrong CSS, in form and style files.'; Properties: Folder + ',' + Files; Required: '"files"'),
    (Name: 'lumi_form_shot'; Description: 'Pictures of forms, every page, without running the program.';
      Properties: Folder + ',' + Files; Required: '"files"'),
    (Name: 'lumi_run_shot'; Description: 'Build and start the program off the screen, take a picture of each form and ' +
      'dialog it shows and end it. delay: milliseconds before the pictures (default 1500).';
      Properties: Folder + ',"delay":{"type":"integer"}'; Required: ''),
    (Name: 'lumi_new'; Description: 'A new project in the folder. kind: app, console, test, library, activex or package; or template: an id that list: true gives. with: tests,ci.';
      Properties: Folder + ',"name":{"type":"string"},"kind":{"type":"string","enum":["app","console","test","library","activex","package"]},"with":{"type":"string"},"template":{"type":"string"},"list":{"type":"boolean"}';
      Required: ''),
    (Name: 'lumi_agents'; Description: 'Write AGENTS.md (how to work on the project) into a project that has none.';
      Properties: Folder; Required: ''),
    (Name: 'lumi_terms_find'; Description: 'How a term is written on a Korean screen (the glossary). Look a word up ' +
      'before writing a screen text.'; Properties: Folder + ',"word":{"type":"string"}'; Required: '"word"'),
    (Name: 'lumi_terms_check'; Description: 'Korean screen texts that do not follow the glossary. changed: only the ' +
      'lines changed since the last commit.'; Properties: Folder + ',"changed":{"type":"boolean"}'; Required: ''),
    (Name: 'lumi_add'; Description: 'Add to the project in the folder: a form, frame, datamodule or dialog (name: the form''s), ' +
      'a unit, or a test (name: the unit to test). create: make the form as the program starts. template: a dialog''s ' +
      '(ok, login, about, duallist).';
      Properties: Folder + ',"kind":{"type":"string","enum":["form","frame","datamodule","dialog","unit","test"]},"name":{"type":"string"},"create":{"type":"boolean"},"template":{"type":"string"}';
      Required: '"kind","name"'),
    (Name: 'lumi_doctor'; Description: 'What is wrong with the toolchain, the libraries, the tools and the project.';
      Properties: Folder; Required: ''),
    (Name: 'lumi_remove'; Description: 'Take a unit, or a form''s unit, out of the project. delete: delete its files too.';
      Properties: Folder + ',"name":{"type":"string"},"delete":{"type":"boolean"}'; Required: '"name"'),
    (Name: 'lumi_rename'; Description: 'Name a unit or a form anew in all the project''s sources. unit: the form''s new unit name.';
      Properties: Folder + ',"name":{"type":"string"},"to":{"type":"string"},"unit":{"type":"string"}';
      Required: '"name","to"'),
    (Name: 'lumi_info'; Description: 'What the project is made of: kind, main file, configurations, units, forms.';
      Properties: Folder; Required: ''),
    (Name: 'lumi_debug'; Description: 'Build and run the program under the debugger. breaks: "File.pas:12"; each stop gives ' +
      'the call stack, locals and the values of evals, and an exception its class and message. hits: breakpoint stops ' +
      'before it is ended (default 1). timeout: seconds (default 60).';
      Properties: Folder + ',"breaks":{"type":"array","items":{"type":"string"}},"evals":{"type":"array","items":{"type":"string"}},"hits":{"type":"integer"},"timeout":{"type":"integer"}';
      Required: ''),
    (Name: 'lumi_report_check'; Description: 'Errors and warnings of report templates (.lumireport).';
      Properties: Folder + ',"files":{"type":"array","items":{"type":"string"}}'; Required: '"files"'),
    (Name: 'lumi_report_shot'; Description: 'Pictures of the pages of report templates, with their sampleData. ' +
      'Queries are not run.'; Properties: Folder + ',"files":{"type":"array","items":{"type":"string"}}';
      Required: '"files"'),
    (Name: 'lumi_hierarchy'; Description: 'The types that come from a class, or implement an interface, in the project and the ' +
      'platform. Of a member (TControl.Paint): which of them override, hide or publish it, and whether they call ' +
      'inherited. Ask before changing a class others come from. depth: levels below.';
      Properties: Folder + ',"name":{"type":"string"},"depth":{"type":"integer"}'; Required: '"name"'));

function IndexOfTool(const AName: string): Integer;
begin
  for var I := 0 to High(Tools) do
    if Tools[I].Name = AName then
      Exit(I);
  Result := -1;
end;

function IsCliTool(const AName: string): Boolean;
begin
  Result := IndexOfTool(AName) >= 0;
end;

procedure AddCliTools(ATools: TJsonArray);
begin
  for var Tool in Tools do
  begin
    var Item := ATools.AddObject;
    Item.S['name'] := Tool.Name;
    Item.S['description'] := Tool.Description;
    Item.O['inputSchema'] := ParseJsonObject('{"type":"object","properties":{' + Tool.Properties + '},"required":[' +
      Tool.Required + ']}');
  end;
end;

{ a value that goes on a command line as a name or a file: never an option }
function Plain(const AValue: string): string;
begin
  if (AValue = '') or AValue.StartsWith('-') then
    raise Exception.Create('not a name or a file: "' + AValue + '"');
  Result := AValue;
end;

function CallCliTool(const AName: string; AArguments: TJsonObject; const ALumi: string): TJsonObject;
var
  Arguments: TJsonObject;

  function Text(const AProperty: string): string;
  begin
    Result := if (Arguments <> nil) and (Arguments.Types[AProperty] = jdtString) then Arguments.S[AProperty] else '';
  end;

  function Flag(const AProperty: string): Boolean;
  begin
    Result := (Arguments <> nil) and (Arguments.Types[AProperty] = jdtBool) and Arguments.B[AProperty];
  end;

  function List(const AProperty: string): TArray<string>;
  begin
    Result := nil;
    if (Arguments <> nil) and (Arguments.Types[AProperty] = jdtArray) then
      for var I := 0 to Arguments.A[AProperty].Count - 1 do
        Result := Result + [Plain(Arguments.A[AProperty].S[I])];
    if Result = nil then
      raise Exception.Create(AProperty + ': at least one is needed');
  end;

begin
  Arguments := AArguments;
  Result := TJsonObject.Create;
  var Content := Result.A['content'];
  try
    var Dir := Text('folder');
    Dir := if Dir = '' then GetCurrentDir else ExpandFileName(Dir);
    if not DirectoryExists(Dir) then
      raise Exception.Create('no folder ' + Dir);
    var Shots := IncludeTrailingPathDelimiter(Dir) + 'out\mcp-shots';
    var Line: TArray<string> := nil;
    case IndexOfTool(AName) of
      0:
      begin
        Line := ['build', '.'];
        if (Arguments <> nil) and (Arguments.Types['fix'] = jdtBool) and Arguments.B['fix'] then
          Line := Line + ['--fix'];
      end;
      1: Line := ['lint', '.'];
      2:
      begin
        Line := ['tests', '.'];
        if Text('only') <> '' then
          Line := Line + ['--only=' + Text('only')];
      end;
      3:
      begin
        if Text('search') <> '' then
        begin
          Line := ['api', '--search'];
          for var Word in Text('search').Split([' '], TStringSplitOptions.ExcludeEmpty) do
            Line := Line + [Plain(Word)];
        end
        else
          Line := ['api', Plain(Text('name'))];
        if Flag('brief') then
          Line := Line + ['--brief'];
      end;
      4:
      begin
        Line := ['form', 'schema'] + List('classes');
        if Flag('brief') then
          Line := Line + ['--brief'];
      end;
      5: Line := ['form', 'check'] + List('files');
      6: Line := ['form', 'layout'] + List('files');
      7: Line := ['form', 'shot'] + List('files') + ['--out=' + Shots];
      8:
      begin
        Line := ['run', '.', '--shot=' + Shots];
        if (Arguments <> nil) and (Arguments.Types['delay'] in [jdtInt, jdtLong]) then
          Line := Line + ['--shot-delay=' + IntToStr(Arguments.I['delay'])];
      end;
      9:
      begin
        if (Arguments <> nil) and (Arguments.Types['list'] = jdtBool) and Arguments.B['list'] then
          Line := ['new', '--list', '--json']
        else
        begin
          Line := ['new', Plain(Text('name'))];
          if Text('kind') <> '' then
            Line := Line + ['--kind=' + Text('kind')];
          if Text('template') <> '' then
            Line := Line + ['--template=' + Plain(Text('template'))];
          for var Part in Text('with').Split([','], TStringSplitOptions.ExcludeEmpty) do
            if (Part = 'tests') or (Part = 'ci') then
              Line := Line + ['--with=' + Part];
        end;
      end;
      10: Line := ['agents', '.'];
      11:
      begin
        Line := ['terms', 'find'];
        for var Word in Text('word').Split([' '], TStringSplitOptions.ExcludeEmpty) do
          Line := Line + [Plain(Word)];
      end;
      12:
      begin
        Line := ['terms', 'check', '.'];
        if Flag('changed') then
          Line := Line + ['--changed'];
      end;
      13:
      begin
        Line := ['add', Plain(Text('kind')), Plain(Text('name'))];
        if Flag('create') then
          Line := Line + ['--create'];
        if Text('template') <> '' then
          Line := Line + ['--template=' + Plain(Text('template'))];
        Line := Line + ['--json'];
      end;
      14: Line := ['doctor', '--json'];
      15:
      begin
        Line := ['remove', Plain(Text('name')), '--json'];
        if Flag('delete') then
          Line := Line + ['--delete'];
      end;
      16:
      begin
        Line := ['rename', Plain(Text('name')), Plain(Text('to')), '--json'];
        if Text('unit') <> '' then
          Line := Line + ['--unit=' + Plain(Text('unit'))];
      end;
      17: Line := ['info', '--json'];
      18:
      begin
        Line := ['debug', '.', '--json'];
        { each value is one word behind its option: it cannot become another option }
        if (Arguments <> nil) and (Arguments.Types['breaks'] = jdtArray) then
          for var I := 0 to Arguments.A['breaks'].Count - 1 do
            Line := Line + ['--break=' + Arguments.A['breaks'].S[I]];
        if (Arguments <> nil) and (Arguments.Types['evals'] = jdtArray) then
          for var I := 0 to Arguments.A['evals'].Count - 1 do
            Line := Line + ['--eval=' + Arguments.A['evals'].S[I]];
        for var Name in ['hits', 'timeout'] do
          if (Arguments <> nil) and (Arguments.Types[Name] in [jdtInt, jdtLong]) then
            Line := Line + ['--' + Name + '=' + IntToStr(Arguments.I[Name])];
      end;
      19: Line := ['report', 'check'] + List('files');
      20: Line := ['report', 'shot'] + List('files') + ['--out=' + Shots];
      21:
      begin
        Line := ['hierarchy', Plain(Text('name'))];
        if (Arguments <> nil) and (Arguments.Types['depth'] in [jdtInt, jdtLong]) then
          Line := Line + ['--depth=' + IntToStr(Arguments.I['depth'])];
      end;
    else
      raise Exception.Create('no tool ' + AName);
    end;

    var Raw: RawByteString;
    var Stopped := False;
    var Code := RunCapture(ALumi, Line, Dir, True, nil, Raw, 600000, @Stopped);
    var Output := UTF8ToString(Raw);
    if Stopped then
      Output := Output + sLineBreak + 'stopped: nothing was said for 10 minutes';
    if Length(Output) > MostText then
      Output := '... (' + IntToStr(Length(Output) - MostText) + ' characters before)' + sLineBreak +
        Copy(Output, Length(Output) - MostText + 1, MaxInt);
    var Said := Content.AddObject;
    Said.S['type'] := 'text';
    Said.S['text'] := if Trim(Output) = '' then 'exit ' + IntToStr(Code) else Output;
    Result.B['isError'] := (Code <> 0) or Stopped;

    { the pictures the command names, as images }
    var Count := 0;
    var Lines := autofree TStringList.Create;
    Lines.Text := Output;
    for var Said2 in Lines do
    begin
      var Found := Trim(Said2);
      if not Found.StartsWith('picture: ') then
        Continue;
      var FileName := Trim(Copy(Found, Length('picture: ') + 1, MaxInt));
      if not FileExists(FileName) or (Count >= MostPictures) then
        Continue;
      var Image := Content.AddObject;
      Image.S['type'] := 'image';
      Image.S['mimeType'] := 'image/png';
      var Encoder := autofree TBase64Encoding.Create(0);
      Image.S['data'] := Encoder.EncodeBytesToString(TFile.ReadAllBytes(FileName));
      Inc(Count);
    end;
  except
    on E: Exception do
    begin
      var Failed := Content.AddObject;
      Failed.S['type'] := 'text';
      Failed.S['text'] := E.Message;
      Result.B['isError'] := True;
    end;
  end;
end;

end.
