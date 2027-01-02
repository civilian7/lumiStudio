unit IdeProjectApi;

{ The open API's second stage (ToolsAPI v2): the project (what it is, its files, the project file's options a key at a
  time, the build configuration; building is ide.build, a job when asked) and running the program (start without
  the debugger, its state, end it, its parameters, the programs running) - commands (api\project.json, run.json),
  the plugins' IProjectServices and IRunServices on them. Events: project.optionsChanged, run.started, run.ended
  (build.* are the build's own). }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms;
{$ENDREGION}

type
  TIdeProjectApi = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    procedure RegisterCommands;
    { the project's .lumiproj ('' no project open) }
    function ProjectFile: string;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Json, Winapi.Windows, Vcl.Commands, System.Lang, LumiPe, LumiDeploy, LumiUpx, IdeTypes, IdeStrings, IdeFiles, IdeToolPaths, IdeShell, LumiProjectFile, LumiTarget;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeProjectApiShell = class helper for TIdeProjectApi
    function Shell: TIdeShell; inline;
  end;

function TIdeProjectApiShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeProjectApi.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

function TIdeProjectApi.ProjectFile: string;
begin
  Result := if Shell.FFolder = '' then '' else ProjectFileFor(Shell.FFolder);
end;

{ .lumiproj read (an empty document when there is none); raises when no project is open }
function ReadProject(const AFile: string): TJsonObject;
begin
  if AFile = '' then
    raise Exception.Create('no project open');
  Result := ReadJsonFile(AFile);
end;

{ ASource's ASourceName as ATarget's ATargetName, whatever kind of value it is (a copy) }
procedure CopyJsonValue(ASource: TJsonObject; const ASourceName: string; ATarget: TJsonObject; const ATargetName: string);
begin
  case ASource.Types[ASourceName] of
    jdtString: ATarget.S[ATargetName] := ASource.S[ASourceName];
    jdtInt, jdtLong, jdtULong: ATarget.L[ATargetName] := ASource.L[ASourceName];
    jdtFloat: ATarget.F[ATargetName] := ASource.F[ASourceName];
    jdtBool: ATarget.B[ATargetName] := ASource.B[ASourceName];
    jdtArray: ATarget.A[ATargetName] := ASource.A[ASourceName].Clone;
    jdtObject:
      if ASource.O[ASourceName] = nil then
        ATarget.O[ATargetName] := nil
      else
        ATarget.O[ATargetName] := ASource.O[ASourceName].Clone;
  else
    ATarget.O[ATargetName] := nil;
  end;
end;

procedure TIdeProjectApi.RegisterCommands;
begin
  var Api := Self;
  var Shell := Self.Shell;

  RegisterCommand('project.info', function: string begin Result := 'The project'; end,
    procedure(ACall: TCommandCall)
    begin
      var Folder := Shell.FFolder;
      if Folder = '' then
        raise Exception.Create('no project open');
      var Sources := TJsonArray.Create;
      for var Source in Shell.SearchFiles('*.pas;*.fpr;*.dpr;*.form', Folder) do
        Sources.Add(Source);
      { the last build may have been another project's }
      var OwnBuild := SameText(Shell.ProjectArea.LastBuildFolder, ExcludeTrailingPathDelimiter(Folder));
      var Projects := TJsonArray.Create;
      for var Project in Shell.ProjectArea.GroupProjects do
        Projects.Add(Project);
      var Configurations := TJsonArray.Create;
      for var Configuration in Shell.ProjectArea.ProjectConfigurations(Folder) do
        Configurations.Add(Configuration);
      ACall.ResultDoc := JsonObjectOf(['folder', Folder, 'name', ExtractFileName(ExcludeTrailingPathDelimiter(Folder)),
        'configuration', Shell.ProjectArea.ActiveConfiguration(Folder), 'configurations', Configurations,
        'target', TargetNames[Shell.ProjectArea.ProjectTarget(Folder)], 'output', if OwnBuild then Shell.LastOutput else '', 'lastBuildOk', OwnBuild and Shell.LastBuildOk, 'files', Sources, 'group',
        Shell.ProjectArea.GroupFile, 'groupProjects', Projects]);
    end, 'project', '', '', '', Shell);
  RegisterCommand('project.addFile', function: string begin Result := 'Add a file to the project'; end,
    procedure(ACall: TCommandCall)
    begin
      var Source := ACall.ArgText('path');
      if not FileExists(Source) then
        raise Exception.Create('no such file: ' + Source);
      if Shell.FFolder = '' then
        raise Exception.Create('no project open');
      ACall.Result := Shell.ProjectArea.AddFilesToProject([Source]) > 0;
      if ACall.Result then
        EmitEvent('project.fileAdded', ['project', Shell.FFolder, 'path',
          if SameText(Copy(ExpandFileName(Source), 1, Length(Shell.FFolder) + 1), Shell.FFolder + '\') then ExpandFileName(Source)
            else Shell.ProjectArea.NewFileFolder + ExtractFileName(Source)]);
    end, 'project', '', '', '', Shell);
  RegisterCommand('project.option', function: string begin Result := 'A project option'; end,
    procedure(ACall: TCommandCall)
    begin
      var Doc := ReadProject(Api.ProjectFile);
      try
        var Key := ACall.ArgText('key');
        var Config := ACall.ArgText('configuration');
        var Answer := JsonObjectOf(['key', Key]);
        { a configuration's: its own value, else the project's (inherited, Delphi's Base) }
        var Own: TJsonObject := nil;
        if (Config <> '') and (Doc.Types['configurations'] = jdtObject) and
          (Doc.O['configurations'].Types[Config] = jdtObject) then
          Own := Doc.O['configurations'].O[Config];
        if (Config <> '') and (Own = nil) then
          raise Exception.Create('no build configuration ' + Config);
        if Assigned(Own) and Own.Contains(Key) then
          CopyJsonValue(Own, Key, Answer, 'value')
        else if Doc.Contains(Key) then
          CopyJsonValue(Doc, Key, Answer, 'value')
        else
          Answer.O['value'] := nil;
        if Config <> '' then
        begin
          Answer.S['configuration'] := Config;
          Answer.B['inherited'] := not Own.Contains(Key);
        end;
        ACall.ResultDoc := Answer;
      finally
        Doc.Free;
      end;
    end, 'project', '', '', '', Shell);
  RegisterCommand('project.setOption', function: string begin Result := 'Set a project option'; end,
    procedure(ACall: TCommandCall)
    begin
      var Key := ACall.ArgText('key');
      if Key = '' then
        raise Exception.Create('needs a key');
      // the value as JSON text (a quoted string, a number, true, an array, an object); null takes the key away
      var Given := ParseJsonObject('{"v":' + ACall.ArgText('value', 'null') + '}');
      if Given = nil then
        raise Exception.Create('value is not JSON: ' + ACall.ArgText('value'));
      var Doc := ReadProject(Api.ProjectFile);
      try
        var Config := ACall.ArgText('configuration');
        var Target := Doc;
        if Config <> '' then
        begin
          if (Doc.Types['configurations'] <> jdtObject) or (Doc.O['configurations'].Types[Config] <> jdtObject) then
            raise Exception.Create('no build configuration ' + Config);
          Target := Doc.O['configurations'].O[Config];
        end;
        var Clearing := (Given.Types['v'] = jdtNone) or (Given.Types['v'] = jdtObject) and (Given.O['v'] = nil);
        { a configuration's value the same as the project's: not kept, it inherits it (Delphi's) }
        if (Config <> '') and not Clearing and Doc.Contains(Key) then
        begin
          var BaseValue := TJsonObject.Create;
          try
            CopyJsonValue(Doc, Key, BaseValue, 'v');
            Clearing := BaseValue.ToJSON(True) = Given.ToJSON(True);
          finally
            BaseValue.Free;
          end;
        end;
        if Target.Contains(Key) then
          Target.Remove(Key);
        if not Clearing then
          CopyJsonValue(Given, 'v', Target, Key);
        WriteJsonFile(Api.ProjectFile, Doc);
      finally
        Doc.Free;
        Given.Free;
      end;
      { the tree shows it }
      if Key = TargetKey then
        Shell.FillProjectTree;
      EmitEvent('project.optionsChanged', ['project', Shell.FFolder, 'key', Key]);
    end, 'project', '', '', '', Shell);
  RegisterCommand('project.setConfiguration', function: string begin Result := 'Set the build configuration'; end,
    procedure(ACall: TCommandCall)
    begin
      if Shell.FFolder = '' then
        raise Exception.Create('no project open');
      Shell.ProjectArea.SetActiveConfiguration(Shell.FFolder, ACall.ArgText('name'));
      EmitEvent('project.optionsChanged', ['project', Shell.FFolder, 'key', 'configuration']);
      ACall.Result := Shell.ProjectArea.ActiveConfiguration(Shell.FFolder);
    end, 'project', '', '', '', Shell);

  { running the program (without the debugger: Run > Run Without Debugging) }
  var RunState := function: TJsonObject
    begin
      var Running := Assigned(Shell.Runner.Running) and Shell.Runner.Running.Running;
      { the last build may have been another project's }
      var IsOwn := SameText(Shell.ProjectArea.LastBuildFolder, ExcludeTrailingPathDelimiter(Shell.FFolder));
      Result := JsonObjectOf(['program', if Running then Shell.Runner.RunningOutput else if IsOwn then Shell.LastOutput else Shell.ProjectArea.ProjectOutput, 'running', Running, 'pid',
        if Running then Integer(Shell.Runner.Running.ProcessID) else 0, 'exitCode', Shell.Runner.LastRunExitCode,
        'parameters', Shell.Runner.RunParameters]);
    end;
  RegisterCommand('run.start', function: string begin Result := 'Run the program'; end,
    procedure(ACall: TCommandCall)
    begin
      Shell.Runner.CheckRunsHere;
      { a program that runs keeps its name: RunProgram says it is busy }
      if not (Assigned(Shell.Runner.Running) and Shell.Runner.Running.Running) then
        Shell.ProjectArea.TakeOwnOutput;
      if (Shell.LastOutput = '') or not FileExists(Shell.LastOutput) then
        raise Exception.Create('no program built: build first');
      Shell.Runner.RunProgram;
      ACall.ResultDoc := RunState();
    end, 'run', '', '', '', Shell);
  RegisterCommand('run.state', function: string begin Result := 'The running program'; end,
    procedure(ACall: TCommandCall) begin ACall.ResultDoc := RunState(); end, 'run', '', '', '', Shell);
  RegisterCommand('run.terminate', function: string begin Result := 'End the running program'; end,
    procedure(ACall: TCommandCall)
    begin
      var Was := Assigned(Shell.Runner.Running) and Shell.Runner.Running.Running;
      Shell.Runner.ResetProgram;
      ACall.Result := Was;
    end, 'run', '', '', '', Shell);
  RegisterCommand('run.getParameters', function: string begin Result := 'The run parameters'; end,
    procedure(ACall: TCommandCall) begin ACall.Result := Shell.Runner.RunParameters; end, 'run', '', '', '', Shell);
  RegisterCommand('run.setParameters', function: string begin Result := 'Set the run parameters'; end,
    procedure(ACall: TCommandCall)
    begin
      if Shell.FFolder = '' then
        raise Exception.Create('no project open');
      Shell.Runner.SetRunParameters(ACall.ArgText('parameters'));
    end, 'run', '', '', '', Shell);
  { GExperts' PE Information, for what a deployment needs: the DLLs a program (a package) imports, each found
    where Windows looks (its folder first; api-ms-* sets are Windows' own) or not, and the names it exports;
    written to the messages too unless log is false }
  RegisterCommand('project.peInfo', function: string begin Result := SRes(@SProjectPeInfo); end,
    procedure(ACall: TCommandCall)
    begin
      var FileName := ACall.ArgText('file', Shell.ProjectArea.ProjectOutput);
      if FileName = '' then
        raise Exception.Create('no file: build the project first, or name one');
      if not FileExists(FileName) then
        raise Exception.CreateFmt('no file %s', [FileName]);

      var Modules := TStringList.Create;
      var ExportNames := ReadExports(FileName);
      try
        Modules.CaseSensitive := False;
        { a packed program's own imports are in its unpacked copy }
        var IsCopy := False;
        var Readable := ReadableProgram(FileName, ExtractFilePath(LumiExePath), IsCopy);
        var Imported: TPeImports := nil;
        try
          Imported := ReadImports(Readable);
        finally
          if IsCopy then
            System.SysUtils.DeleteFile(Readable);
        end;
        for var Import in Imported do
        begin
          var At := Modules.IndexOf(Import.Module);
          if At < 0 then
            At := Modules.AddObject(Import.Module, TStringList.Create);
          TStringList(Modules.Objects[At]).Add(Import.Name);
        end;

        var Imports := TJsonArray.Create;
        var Missing := TJsonArray.Create;
        var Lines: TArray<string> := nil;
        for var Index := 0 to Modules.Count - 1 do
        begin
          var Module := Modules[Index];
          var Names := TStringList(Modules.Objects[Index]);
          var Found := '';
          if FileExists(ExtractFilePath(FileName) + Module) then
            Found := ExtractFilePath(FileName) + Module
          else if LowerCase(Module).StartsWith('api-ms-') or LowerCase(Module).StartsWith('ext-ms-') then
            Found := '(Windows API set)'
          else
          begin
            var Buffer: array[0..MAX_PATH] of WideChar;
            if SearchPath(nil, PWideChar(UnicodeString(Module)), nil, Length(Buffer), @Buffer[0], nil) > 0 then
              Found := Buffer;
          end;
          var NameList := TJsonArray.Create;
          for var Name in Names do
            NameList.Add(Name);
          Imports.Add(JsonObjectOf(['module', Module, 'found', Found <> '', 'path', Found, 'names', NameList]));
          if Found = '' then
          begin
            Missing.Add(Module);
            Lines := Lines + [SRes(@SPeInfoMissing, [Module, Names.Count])];
          end
          else
            Lines := Lines + [SRes(@SPeInfoModule, [Module, Names.Count, Found])];
        end;

        var ExportList := TJsonArray.Create;
        for var Name in ExportNames do
          ExportList.Add(Name);
        if not SameText(ACall.ArgText('log', 'true'), 'false') then
        begin
          Shell.Log(SRes(@SPeInfoHeader, [ExtractFileName(FileName), Modules.Count, ExportNames.Count]));
          for var Line in Lines do
            Shell.Log(Line);
          Shell.ShowBottomPanel('output');
        end;
        ACall.ResultDoc := JsonObjectOf(['file', FileName, 'imports', Imports, 'missing', Missing, 'exports', ExportList]);
      finally
        for var Index := 0 to Modules.Count - 1 do
          Modules.Objects[Index].Free;
        Modules.Free;
        ExportNames.Free;
      end;
    end, 'project', '', '', '', Shell);

  { Project > Runtime Dependencies as data }
  RegisterCommand('project.runtimeModules', function: string begin Result := 'The modules the program needs'; end,
    procedure(ACall: TCommandCall)
    begin
      var FileName := ACall.ArgText('file', Shell.ProjectArea.ProjectOutput);
      if FileName = '' then
        raise Exception.Create('no file: build the project first, or name one');
      if not FileExists(FileName) then
        raise Exception.CreateFmt('no file %s', [FileName]);
      var List := TJsonArray.Create;
      var Problems := TJsonArray.Create;
      for var Module in Shell.ProjectArea.RuntimeModules(FileName) do
      begin
        var NeededBy := TJsonArray.Create;
        for var By in Module.NeededBy do
          NeededBy.Add(By);
        List.Add(JsonObjectOf(['module', Module.Name,
          'kind', if Module.Kind = rmPackage then 'package' else if Module.Kind = rmNative then 'native' else 'windows',
          'found', Module.Found, 'path', Module.FileName, 'onDemand', Module.OnDemand,
          'missingNames', Module.MissingNames, 'neededBy', NeededBy]));
        if not Module.Found or (Module.MissingNames > 0) then
          Problems.Add(Module.Name);
      end;
      ACall.ResultDoc := JsonObjectOf(['file', FileName, 'modules', List, 'problems', Problems]);
    end, 'project', '', '', '', Shell);

  { CnPack's Project Backup, kept to what git tracks (no build output, no secrets git ignores): the files as they
    are now, in a zip (Windows' own tar) - out\archive\<project>-<time>.zip unless file names one }
  RegisterCommand('project.archive', function: string begin Result := SRes(@SProjectArchive); end,
    procedure(ACall: TCommandCall)
    begin
      var Folder := ACall.ArgText('folder', Shell.FFolder);
      if Folder = '' then
        raise Exception.Create('no project is open');
      var Listed: string;
      if RunToEnd('git', ['-c', 'core.quotepath=off', 'ls-files'], Listed, Folder) <> 0 then
        raise Exception.Create('the project is not in a git repository: an archive takes the files git tracks');
      var Files: TArray<string> := nil;
      for var Line in Listed.Replace(#13, '').Split([#10]) do
        if (Line <> '') and FileExists(TPath.Combine(Folder, Line.Replace('/', '\'))) then
          Files := Files + [Line];
      if Files = nil then
        raise Exception.Create('git tracks no file here');

      var Target := ACall.ArgText('file', '');
      if Target = '' then
        Target := TPath.Combine(Folder, 'out\archive\' + ExtractFileName(ExcludeTrailingPathDelimiter(Folder)) + '-' +
          FormatDateTime('yyyymmdd-hhnnss', Now) + '.zip');
      Target := ExpandFileName(Target);
      ForceDirectories(ExtractFilePath(Target));
      if FileExists(Target) then
        DeleteFile(Target);

      var ListFile := TPath.GetTempFileName;
      try
        { without a byte order mark: tar reads one as part of the first name }
        TFile.WriteAllBytes(ListFile, TEncoding.UTF8.GetBytes(string.Join(#10, Files) + #10));
        var Said: string;
        var Tar := IncludeTrailingPathDelimiter(GetEnvironmentVariable('SystemRoot')) + 'System32\tar.exe';
        if (RunToEnd(Tar, ['-a', '-c', '-f', Target, '-C', Folder, '-T', ListFile], Said, Folder, True) <> 0) or
          not FileExists(Target) then
          raise Exception.Create('tar did not make the archive: ' + Trim(Said));
      finally
        DeleteFile(ListFile);
      end;
      Shell.Log(SRes(@SProjectArchived, [Target, Length(Files)]));
      ACall.ResultDoc := JsonObjectOf(['file', Target, 'count', Length(Files)]);
    end, 'project', '', '', '', Shell);

  RegisterCommand('run.programs', function: string begin Result := 'Programs running'; end,
    procedure(ACall: TCommandCall)
    begin
      var Programs := TJsonArray.Create;
      for var Running in Shell.Runner.RunningPrograms do
        Programs.Add(JsonObjectOf(['pid', Running.Id, 'file', Running.FileName]));
      ACall.ResultDoc := JsonObjectOf(['programs', Programs]);
    end, 'run', '', '', '', Shell);
end;

end.
