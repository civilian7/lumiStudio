unit IdeManual;

(* The user's manual of the application in the project (docs\design\manual-generator.md): Project > Manual, the open API's
  manual.* methods (api\manual.json), and a control's text that follows it when the designer gives it another name.
  LumiManual reads and writes the texts, as lumi manual does; making the manual is lumi's own run, like a package's. A form
  or a text that is open here and not saved counts as it is on the screen, and a text open in an editor is changed there,
  not in the file behind it. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, Vcl.WinForms, LumiManual;
{$ENDREGION}

type
  TIdeManual = class
  strict private
    FOpenText: TManualOpenText;
    FSaveText: TManualSaveText;
    { a file changed here and not saved: a form in the designer, a source or a text in an editor }
    function TextOfOpenFile(const AFileName: string; out AText: string): Boolean;
    function PutInEditor(const AFileName, AText: string): Boolean;
    { the open project's manual; an exception when no project is open. The caller frees the facts and the texts }
    procedure Load(out AFacts: TManualFacts; out ATexts: TManualTexts; out AOptions: TManualOptions);
    function DiagnosticsJson(const AFound: TManualDiagnostics): TJsonArray;
    { lumi manual, everything saved first: its answer. An exception when there is none }
    function Generate(const ALanguages, AForms: TArray<string>; AWithPictures: Boolean = True): TJsonObject;
    function Check(const ALanguage: string): TJsonArray;
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    procedure RegisterCommands;
    { Project > Manual: made and opened in the browser; the texts checked; the text file of the form in front opened }
    procedure GenerateAndShow;
    procedure CheckTexts;
    procedure EditShownForm;
    { the class of the form in front; an exception when there is none }
    function ShownFormClass: string;
    { a form's text file, open in its editor, with an empty section for each item without a text }
    function EditPage(const AFormClass, ALanguage: string): string;
    { the designer gave a component of a form another name: its texts' headings and the lock's lines too }
    procedure ComponentRenamed(const AFormClass, AOldName, ANewName: string);
    { an undo or a redo made the form anew: a rename taken back is one too. ABefore: NamesOf the form before it }
    function NamesOf(AForm: TComponent): TArray<string>;
    procedure FormRemade(const AFormClass: string; const ABefore: TArray<string>; AForm: TComponent);
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Character, Winapi.Windows, Win32.UI.Shell, Win32.UI.WindowsAndMessaging, Vcl.Base.Forms, Vcl.Commands, Vcl.Jobs,
  Vcl.TextEditor.CodeEditor, System.Lang, LumiPe,
  LumiProjectFile, IdeTypes, IdeStrings, IdeShell, IdeToolPaths;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeManualShell = class helper for TIdeManual
    function Shell: TIdeShell; inline;
  end;

function TIdeManualShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeManual.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  FOpenText := TextOfOpenFile;
  FSaveText := PutInEditor;
end;

destructor TIdeManual.Destroy;
begin
  UnregisterCommands(Self);
  inherited Destroy;
end;

function TIdeManual.TextOfOpenFile(const AFileName: string; out AText: string): Boolean;
begin
  for var Open in Shell.FormDesigner.Designs do
    if Open.Modified and SameText(ExpandFileName(Open.FileName), AFileName) then
    begin
      AText := if Assigned(Open.TextEditor) then Open.TextEditor.Text else Open.Designer.Save;
      Exit(True);
    end;
  var Editor := Shell.EditorForFile(AFileName);
  Result := Assigned(Editor) and Editor.Modified;
  if Result then
    AText := Editor.Text;
end;

function TIdeManual.PutInEditor(const AFileName, AText: string): Boolean;
begin
  Result := Assigned(Shell.EditorForFile(AFileName));
  if Result then
    Shell.SetUnitText(AFileName, AText, False);
end;

procedure TIdeManual.Load(out AFacts: TManualFacts; out ATexts: TManualTexts; out AOptions: TManualOptions);
begin
  AFacts := nil;
  ATexts := nil;
  var Folder := Shell.FFolder;
  if (Folder = '') or not HasProjectFile(Folder) then
    raise EManualError.Create('no project is open');
  var Project := autofree ParseJsonObject(ReadProjectText(ProjectFileOf(Folder)));
  if Project = nil then
    raise EManualError.Create(ProjectFileOf(Folder) + ' is not a JSON object');
  AOptions := ManualOptionsOf(Project, ProjectNameOf(Folder));
  AFacts := LoadProjectFacts(Folder, Project, LatestBuildFile(TPath.Combine(Folder, 'out'), 'formschema.json'), FOpenText);
  try
    ATexts := LoadManualTexts(Folder, FOpenText, FSaveText);
  except
    FreeAndNil(AFacts);
    raise;
  end;
end;

function TIdeManual.DiagnosticsJson(const AFound: TManualDiagnostics): TJsonArray;
begin
  Result := TJsonArray.Create;
  for var Found in AFound do
  begin
    var Entry := JsonObjectOf(['file', Found.FileName, 'line', Found.Line, 'column', Found.Column, 'severity', Found.Severity,
      'code', Found.Code, 'message', Found.Text]);
    if Found.RenameKey <> '' then
      Entry.O['fix'] := JsonObjectOf(['renameKey', Found.RenameKey, 'key', Found.OldKey]);
    Result.Add(Entry);
  end;
end;

function TIdeManual.Generate(const ALanguages, AForms: TArray<string>; AWithPictures: Boolean): TJsonObject;
begin
  if (Shell.FFolder = '') or not HasProjectFile(Shell.FFolder) then
    raise EManualError.Create('no project is open');
  { lumi reads the files }
  Shell.SaveAll;
  var Arguments: TArray<string> := ['manual', Shell.FFolder, '--json'];
  for var Language in ALanguages do
    Arguments := Arguments + ['--lang=' + Language];
  for var FormClass in AForms do
    Arguments := Arguments + ['--form=' + FormClass];
  if not AWithPictures then
    Arguments := Arguments + ['--no-shots'];
  var Output := '';
  RunToEnd(LumiExePath, Arguments, Output);
  var Start := Pos('{', Output);
  try
    Result := if Start > 0 then ParseJsonObject(Copy(Output, Start, MaxInt)) else nil;
  except
    on EJsonException do
      Result := nil;
  end;
  if Result = nil then
    raise EManualError.Create(SRes(@SLogBuildUnreadable, [Trim(Output)]));
end;

function TIdeManual.Check(const ALanguage: string): TJsonArray;
begin
  var Facts: TManualFacts;
  var Texts: TManualTexts;
  var Options: TManualOptions;
  Load(Facts, Texts, Options);
  try
    if ALanguage <> '' then
      Options.OnlyLanguages := [ALanguage];
    Options.AllHints := True;
    Result := DiagnosticsJson(CheckManual(Facts, Texts, Options));
  finally
    Texts.Free;
    Facts.Free;
  end;
end;

procedure TIdeManual.GenerateAndShow;
begin
  try
    var Answer := autofree Generate(nil, nil);
    Shell.ProjectArea.ShowDiagnostics(Answer.A['diagnostics']);
    if not Answer.B['ok'] then
    begin
      Shell.Log(SRes(@SLogManualFailed), okError);
      Shell.ShowBottomPanel('errors');
      Exit;
    end;
    var IndexFile := Answer.O['manual'].S['index'];
    Shell.Log(SRes(@SLogManualMade, [IndexFile, Answer.O['manual'].I['missing']]));
    if FileExists(IndexFile) and not Vcl.Base.Forms.Application.Unattended then
      Win32.UI.Shell.ShellExecuteW(0, 'open', PWideChar(UnicodeString(IndexFile)), nil, nil, SW_SHOWNORMAL);
  except
    on E: EManualError do
    begin
      Shell.Log(E.Message, okError);
      Shell.ShowBottomPanel('output');
    end;
  end;
end;

procedure TIdeManual.CheckTexts;
begin
  try
    var Found := autofree Check('');
    Shell.ProjectArea.ShowDiagnostics(Found);
    Shell.Log(SRes(@SLogManualChecked, [Found.Count]));
    Shell.ShowBottomPanel(if Found.Count > 0 then 'errors' else 'output');
  except
    on E: EManualError do
    begin
      Shell.Log(E.Message, okError);
      Shell.ShowBottomPanel('output');
    end;
  end;
end;

{ the class a form file is of, by its first line: form CustomerForm: TCustomerForm }
function FormClassIn(const AText: string): string;
begin
  Result := '';
  for var Line in AText.Replace(#13, '').Split([#10]) do
  begin
    if not Trim(Line).StartsWith('form ') or (Pos(':', Line) = 0) then
      Continue;
    var Rest := Trim(Copy(Line, Pos(':', Line) + 1, MaxInt));
    var Finish := 1;
    while (Finish <= Length(Rest)) and (Rest[Finish].IsLetterOrDigit or (Rest[Finish] = '_')) do
      Inc(Finish);
    Exit(Copy(Rest, 1, Finish - 1));
  end;
end;

function TIdeManual.ShownFormClass: string;
begin
  var FormFile := Shell.ShownFormFile;
  if FormFile = '' then
    raise EManualError.Create('no form is in front');
  var Text: string;
  if not TextOfOpenFile(ExpandFileName(FormFile), Text) then
    Text := TFile.ReadAllText(FormFile, TEncoding.UTF8);
  Result := FormClassIn(Text);
end;

procedure TIdeManual.EditShownForm;
begin
  try
    EditPage(ShownFormClass, '');
  except
    on E: EManualError do
    begin
      Shell.Log(E.Message, okError);
      Shell.ShowBottomPanel('output');
    end;
  end;
end;

function TIdeManual.EditPage(const AFormClass, ALanguage: string): string;
begin
  var Facts: TManualFacts;
  var Texts: TManualTexts;
  var Options: TManualOptions;
  Load(Facts, Texts, Options);
  try
    var Language := if ALanguage <> '' then ALanguage else ManualLanguages(Facts, Texts, Options)[0];
    var IsNew := Texts.FileOf(Language, AFormClass) = nil;
    Result := AddManualPage(Facts, Texts, Language, AFormClass);
    if IsNew then
      Shell.FillProjectTree;
  finally
    Texts.Free;
    Facts.Free;
  end;
  Shell.OpenFile(Result);
end;

procedure TIdeManual.ComponentRenamed(const AFormClass, AOldName, ANewName: string);
begin
  { most projects have no texts, and a new component gets its first name here }
  if (AOldName = '') or (ANewName = '') or (Shell.FFolder = '') or
    not DirectoryExists(TPath.Combine(Shell.FFolder, ManualFolder)) then
    Exit;
  try
    var Texts := autofree LoadManualTexts(Shell.FFolder, FOpenText, FSaveText);
    RenameManualKey(Texts, AFormClass + '.' + AOldName, AFormClass + '.' + ANewName);
  except
    { the component has its name; its text keeps the old one, and lumi manual check tells }
    on E: Exception do
      Shell.Log(E.Message, okWarning);
  end;
end;

function TIdeManual.NamesOf(AForm: TComponent): TArray<string>;
begin
  Result := nil;
  for var I := 0 to AForm.ComponentCount - 1 do
    if AForm.Components[I].Name <> '' then
      Result := Result + [AForm.Components[I].ClassName + '=' + AForm.Components[I].Name];
end;

{ those of AList that AOther has not }
function OnlyIn(const AList, AOther: TArray<string>): TArray<string>;
begin
  Result := nil;
  for var Name in AList do
  begin
    var IsThere := False;
    for var Other in AOther do
      IsThere := IsThere or SameText(Name, Other);
    if not IsThere then
      Result := Result + [Name];
  end;
end;

procedure TIdeManual.FormRemade(const AFormClass: string; const ABefore: TArray<string>; AForm: TComponent);
begin
  var After := NamesOf(AForm);
  var Gone := OnlyIn(ABefore, After);
  var Came := OnlyIn(After, ABefore);
  { one component gone and one of its class there instead: the same one }
  if (Length(Gone) <> 1) or (Length(Came) <> 1) then
    Exit;
  var OldParts := Gone[0].Split(['=']);
  var NewParts := Came[0].Split(['=']);
  if SameText(OldParts[0], NewParts[0]) then
    ComponentRenamed(AFormClass, OldParts[1], NewParts[1]);
end;

{ a call's list of texts }
function ListArg(ACall: TCommandCall; const AName: string): TArray<string>;
begin
  Result := nil;
  if ACall.HasArg(AName) and (ACall.Args.Types[AName] = jdtArray) then
    for var I := 0 to ACall.Args.A[AName].Count - 1 do
      Result := Result + [ACall.Args.A[AName].S[I]];
end;

procedure TIdeManual.RegisterCommands;
type
  TManualUse = reference to procedure(AFacts: TManualFacts; ATexts: TManualTexts; const AOptions: TManualOptions);
begin
  var Area := Self;
  { the project's manual for the length of a call }
  var WithManual := procedure(const AUse: TManualUse)
    begin
      var Facts: TManualFacts;
      var Texts: TManualTexts;
      var Options: TManualOptions;
      Area.Load(Facts, Texts, Options);
      try
        AUse(Facts, Texts, Options);
      finally
        Texts.Free;
        Facts.Free;
      end;
    end;

  RegisterCommand('manual.generate', function: string begin Result := 'Make the application''s manual'; end,
    procedure(ACall: TCommandCall)
    begin
      var Languages := ListArg(ACall, 'languages');
      var FormClasses := ListArg(ACall, 'forms');
      var WithPictures := not ACall.HasArg('screenshots') or ACall.Args.B['screenshots'];
      if not ACall.HasArg('wait') or ACall.Args.B['wait'] then
      begin
        ACall.ResultDoc := Area.Generate(Languages, FormClasses, WithPictures);
        Exit;
      end;
      var Job := StartJob('manual', Area.Shell.FFolder);
      Vcl.Base.Forms.Queue(procedure
        begin
          try
            var Answer := autofree Area.Generate(Languages, FormClasses, WithPictures);
            FinishJob(Job, Answer.B['ok'], Answer.ToJSON(True));
          except
            on E: Exception do
            begin
              var Failure := autofree JsonObjectOf(['ok', False, 'message', E.Message]);
              FinishJob(Job, False, Failure.ToJSON(True));
            end;
          end;
        end);
      ACall.ResultDoc := JsonObjectOf(['job', Job]);
    end, 'project', '', '', '', Self);

  RegisterCommand('manual.check', function: string begin Result := 'What is wrong with the manual''s texts'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['diagnostics', Area.Check(ACall.ArgText('language'))]);
    end, 'project', '', '', '', Self);

  RegisterCommand('manual.facts', function: string begin Result := 'What the forms say for the manual'; end,
    procedure(ACall: TCommandCall)
    begin
      WithManual(procedure(AFacts: TManualFacts; ATexts: TManualTexts; const AOptions: TManualOptions)
        begin
          var Options := AOptions;
          if ACall.ArgText('language') <> '' then
            Options.OnlyLanguages := [ACall.ArgText('language')];
          ACall.ResultDoc := ParseJsonObject(ManualFactsJson(ProjectNameOf(Area.Shell.FFolder), AFacts, ATexts,
            ManualLanguages(AFacts, ATexts, Options), ListArg(ACall, 'forms'), ACall.HasArg('missing') and ACall.Args.B['missing']));
        end);
    end, 'project', '', '', '', Self);

  RegisterCommand('manual.texts', function: string begin Result := 'The manual''s texts'; end,
    procedure(ACall: TCommandCall)
    begin
      WithManual(procedure(AFacts: TManualFacts; ATexts: TManualTexts; const AOptions: TManualOptions)
        begin
          ACall.ResultDoc := JsonObjectOf(['texts', ManualTextsJson(AFacts, ATexts, ACall.ArgText('language'), ACall.ArgText('form'))]);
        end);
    end, 'project', '', '', '', Self);

  RegisterCommand('manual.setTexts', function: string begin Result := 'Write texts of the manual'; end,
    procedure(ACall: TCommandCall)
    begin
      if not ACall.HasArg('texts') or (ACall.Args.Types['texts'] <> jdtArray) then
        raise EManualError.Create('texts: an array of {"key", "text"}');
      WithManual(procedure(AFacts: TManualFacts; ATexts: TManualTexts; const AOptions: TManualOptions)
        begin
          ACall.ResultDoc := JsonObjectOf(['results', ManualResultsJson(SetManualTexts(AFacts, ATexts, ACall.ArgText('language'),
            ManualTextItemsOf(ACall.Args.A['texts'])))]);
        end);
    end, 'project', '', '', '', Self);

  RegisterCommand('manual.accept', function: string begin Result := 'Accept texts of the manual as right'; end,
    procedure(ACall: TCommandCall)
    begin
      WithManual(procedure(AFacts: TManualFacts; ATexts: TManualTexts; const AOptions: TManualOptions)
        begin
          var Count := 0;
          var Unknown := TJsonArray.Create;
          for var Key in AcceptManualTexts(AFacts, ATexts, [ACall.ArgText('language')], ListArg(ACall, 'keys'), Count) do
            Unknown.Add(Key);
          ACall.ResultDoc := JsonObjectOf(['count', Count, 'unknown', Unknown]);
        end);
    end, 'project', '', '', '', Self);

  RegisterCommand('manual.renameKey', function: string begin Result := 'Rename a target in the manual''s texts'; end,
    procedure(ACall: TCommandCall)
    begin
      WithManual(procedure(AFacts: TManualFacts; ATexts: TManualTexts; const AOptions: TManualOptions)
        begin
          { a typing mistake would leave the text without a target }
          var Target := AFacts.FindTarget(ACall.ArgText('newKey'));
          if Target = nil then
            raise EManualError.Create('no ' + ACall.ArgText('newKey') + ' in the forms');
          ACall.ResultDoc := JsonObjectOf(['count', RenameManualKey(ATexts, ACall.ArgText('oldKey'), Target.FullKey)]);
        end);
    end, 'project', '', '', '', Self);

  RegisterCommand('manual.editPage', function: string begin Result := 'Open a form''s text file of the manual'; end,
    procedure(ACall: TCommandCall)
    begin
      var FormClass := ACall.ArgText('form');
      if FormClass = '' then
        FormClass := Area.ShownFormClass;
      ACall.ResultDoc := JsonObjectOf(['file', Area.EditPage(FormClass, ACall.ArgText('language'))]);
    end, 'project', '', '', '', Self);
end;

end.
