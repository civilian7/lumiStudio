unit IdeTaskFiles;

{ The task files of a project: one Markdown file with a YAML header for each task, in backlog\tasks of the project's folder. The
  format is the one of Backlog.md 2 (github.com/MrLesk/Backlog.md, MIT), so both tools work on the same files; no code of it
  is here. What the board calls a feature is a milestone there: a file in backlog\milestones, and its id in the task's
  milestone field. No UI. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections;
{$ENDREGION}

type
  { Why a task cannot be changed as asked. }
  TTaskProblem = (tpOther, tpNeedsTitle, tpNeedsSpec, tpWaits, tpOpenChecks, tpChangedOutside, tpUnknownTask, tpCircle,
    tpUnknownFeature, tpFeatureThere, tpFeatureInUse, tpNeededByOthers);

  { The message is English, for an agent; a window says it in the user's language, from Problem, Id and Detail. }
  ETaskError = class(Exception)
  strict private
    FProblem: TTaskProblem;
    FId, FDetail: string;
  public
    constructor CreateProblem(AProblem: TTaskProblem; const AId, ADetail, AMessage: string);
    property Problem: TTaskProblem read FProblem;
    { the task, '' when it is about none }
    property Id: string read FId;
    { what it waits for, the checks that are open, the id that is not there }
    property Detail: string read FDetail;
  end;

  TTaskSection = (tsDescription, tsCriteria, tsDoneDefinition, tsPlan, tsNotes, tsSummary);

  { One line of a check list. Number is the one in the file (#3); 0 for a new one, which gets its number when written. }
  TTaskCheck = record
    Number: Integer;
    Text: string;
    Done: Boolean;
  end;

  { What was asked or answered, and by whom. Author is '' when the file does not say it. }
  TTaskMessage = record
    Text: string;
    Date, Author: string;
  end;

  { A question of a task, Q1 and so on. }
  TTaskQuestion = record
    Number: Integer;
    Asked: TTaskMessage;
    Answers: TArray<TTaskMessage>;
    function IsOpen: Boolean;
  end;

  { A task: its file's text, changed in place. Setting a value that is already there changes nothing; fields, sections and
    text this class does not know stay as they are, and so do the line ends. Nothing is written before TTaskStore.Save. }
  TTask = class
  strict private
    FFileName: string;
    FLines: TList<string>;
    FLineEnd: string;
    FHasBom: Boolean;
    FLoadedText: string;
    function HeaderEnd: Integer;
    { the lines of a header key, AFirst..ALast with the key's own; False: not there }
    function FindKey(const AKey: string; out AFirst, ALast: Integer): Boolean;
    procedure PutKey(const AKey: string; const ALines: TArray<string>);
    { the lines between a section's markers or, without markers, under its heading; False: not there }
    function FindSection(ASection: TTaskSection; out AFirst, ALast: Integer; out AIsMarked: Boolean): Boolean;
    { the headings of level two outside code blocks and marked sections: their line numbers }
    function Headings: TArray<Integer>;
    procedure PutSection(ASection: TTaskSection; const ABody: TArray<string>);
    procedure AddHistory(const AFrom, ATo: string; AFinished: Boolean);
    function CheckNumbers(ASection: TTaskSection): string;
    { the lines between the markers of the questions; False: the file has none }
    function FindQuestions(out AFirst, ALast: Integer): Boolean;
    function GetId: string;
    function GetTitle: string;
    procedure SetTitle(const AValue: string);
    function GetStatus: string;
    function GetPriority: string;
    procedure SetPriority(const AValue: string);
    function GetMilestone: string;
    procedure SetMilestone(const AValue: string);
    function GetOrdinal: Double;
    procedure SetOrdinal(AValue: Double);
    function GetAssignees: TArray<string>;
    procedure SetAssignees(const AValue: TArray<string>);
    function GetLabels: TArray<string>;
    procedure SetLabels(const AValue: TArray<string>);
    function GetDependencies: TArray<string>;
    procedure SetDependencies(const AValue: TArray<string>);
    function GetSectionText(ASection: TTaskSection): string;
    procedure SetSectionText(ASection: TTaskSection; const AValue: string);
    function GetChecks(ASection: TTaskSection): TArray<TTaskCheck>;
    procedure SetChecks(ASection: TTaskSection; const AValue: TArray<TTaskCheck>);
    procedure SetField(const AKey, AValue, AFieldGroup: string);
    procedure SetList(const AKey: string; const AValue: TArray<string>; const AFieldGroup: string);
  strict protected
    { Notes the time of a change in the header. }
    procedure Touch(const AFieldGroup: string); virtual;
    { Whether the file has its sections between marker lines. }
    function UsesMarks: Boolean; virtual;
  private
    { the file's text as it was read, to see a change from outside }
    property LoadedText: string read FLoadedText write FLoadedText;
  public
    { Reads AText. Raises ETaskError when it has no header or no id. }
    constructor Create(const AFileName, AText: string);
    destructor Destroy; override;
    { the whole file as it is to be written }
    function Text: string;
    { A header field's text, '' when it is not there or is a list. }
    function Field(const AKey: string): string;
    { A header field's list; a single value is a list of one. }
    function List(const AKey: string): TArray<string>;
    { Sets the status and adds to the history the file keeps. AFinished: it is the last status of the project. }
    procedure SetStatus(const AValue: string; AFinished: Boolean);
    { Adds a paragraph to a text section. }
    procedure Append(ASection: TTaskSection; const AText: string);
    { How many checks of both lists are done, and how many there are. }
    procedure CountChecks(out ADone, AAll: Integer);
    { The checks of both lists that are open: 'AC #2 its text'. }
    function OpenChecks: TArray<string>;
    { The questions in the order of the file. Lines that are not in the format are left out. }
    function Questions: TArray<TTaskQuestion>;
    function HasOpenQuestion: Boolean;
    { Adds a question and returns its number. AAuthor may be ''. Raises ETaskError for an empty text. }
    function Ask(const AText, AAuthor: string): Integer;
    { Adds an answer to question ANumber. Raises ETaskError when there is no such question or the text is empty. }
    procedure Answer(ANumber: Integer; const AText, AAuthor: string);
    function IsChanged: Boolean;

    property FileName: string read FFileName write FFileName;
    property Id: string read GetId;
    property Title: string read GetTitle write SetTitle;
    property Status: string read GetStatus;
    property Priority: string read GetPriority write SetPriority;
    property Milestone: string read GetMilestone write SetMilestone;
    { The place in its column, the smallest on top; 0 when the file has none. }
    property Ordinal: Double read GetOrdinal write SetOrdinal;
    property Assignees: TArray<string> read GetAssignees write SetAssignees;
    property Labels: TArray<string> read GetLabels write SetLabels;
    property Dependencies: TArray<string> read GetDependencies write SetDependencies;
    { A text section. Setting one that holds a marker line of the format raises ETaskError. }
    property Section[ASection: TTaskSection]: string read GetSectionText write SetSectionText;
    { A check list: tsCriteria or tsDoneDefinition. }
    property Checks[ASection: TTaskSection]: TArray<TTaskCheck> read GetChecks write SetChecks;
  end;

  { A feature of the project: a milestone file of Backlog.md, which has an id, a title and a description. It keeps no times
    and has no marker lines; a heading of level two in its description is written as one of level three. }
  TFeature = class(TTask)
  strict private
    function GetDescription: string;
    procedure SetDescription(const AValue: string);
  strict protected
    procedure Touch(const AFieldGroup: string); override;
    function UsesMarks: Boolean; override;
  public
    property Description: string read GetDescription write SetDescription;
  end;

  { How far a feature is. Drafts are not in All: nobody has decided yet that they will be done. }
  TFeatureProgress = record
    { What a task's milestone field is compared by: the feature's id, the text of the field when no feature has it, '' for the
      tasks without a feature. }
    Key: string;
    Title: string;
    { nil when there is no file for it }
    Feature: TFeature;
    Done, All, Drafts, InReview: Integer;
  end;

  { Who wants a change: the user at the IDE's screen, or a program outside it, which is an AI agent. }
  TTaskActor = (taPerson, taAgent);

  { The tasks of one project. Load reads them all; a file that cannot be read is in Problems, not in Tasks. }
  TTaskStore = class
  strict private
    FRoot, FFolder: string;
    FTasks: TObjectList<TTask>;
    FFeatures: TObjectList<TFeature>;
    { the milestone fields of the tasks put away to completed\ }
    FCompleted: TArray<string>;
    { the ids of the features put away }
    FArchived: TArray<string>;
    FProblems: TStringList;
    FStatuses, FDoneDefinition: TArray<string>;
    FPrefix, FDefaultStatus: string;
    FIdDigits: Integer;
    FSignature: string;
    { goal.md as it was read }
    FGoalText: string;
    function GetGoal: string;
    procedure SetGoal(const AValue: string);
    { The folder with tasks\ and, when the project has none, a configuration. }
    procedure MakeFolder;
    function ConfigFile: string;
    procedure ReadConfig;
    { the Markdown files of a folder in Folder, none when it is not there }
    function FilesIn(const ASub: string): TArray<string>;
    function ReadSignature: string;
    { the highest number of the files in these folders, their names beginning with APrefix and a hyphen; 0 when none }
    function HighestNumber(const APrefix: string; const AFolders: TArray<string>): Integer;
    function NextNumber: Integer;
    function IsFinishedId(const AId: string): Boolean;
    function FileNameFor(ATask: TTask): string;
    { raises when another feature goes by this title }
    procedure CheckFeatureTitle(AFeature: TFeature; const ATitle: string);
  public
    { The tasks of the project in AProjectFolder, in its own backlog\ folder: those of a folder above or of another project
      in the same repository are not looked at. Without that folder there are no tasks; the first Save makes it. }
    constructor Create(const AProjectFolder: string);
    destructor Destroy; override;
    { Reads the configuration and the tasks again. TTask objects from before are freed. }
    procedure Load;
    { True when the files are not as Load saw them (one added, deleted or written since). }
    function IsStale: Boolean;
    { The task with this id ('TASK-3', 'task-3' or '3'), nil when there is none. }
    function Find(const AId: string): TTask;
    { As Find, but raises ETaskError. }
    function Need(const AId: string): TTask;
    { Makes a task with the next id and the project's definition of done. It is in Tasks; write it with Save. }
    function Add(const ATitle: string; const AStatus: string = ''): TTask;
    { Writes the task, renaming its file when the title changed. Raises ETaskError when the file was changed by another
      program since it was read: Load and do it again. }
    procedure Save(ATask: TTask);
    { Forgets a task Add made and Save did not write. }
    procedure Forget(ATask: TTask);
    { The status as the configuration writes it. Raises ETaskError for one it does not have. }
    function StatusNamed(const AStatus: string): string;
    { Whether ATask may go to AStatus: the only place that decides it, for the board, the dialog and the commands. Raises
      ETaskError with the reason. An agent does not pass its own work: a person lets a draft become work and approves what
      is in review. A project without those statuses has no such steps. AVerified: verify.run has just gone well. }
    procedure CheckMove(ATask: TTask; const AStatus: string; AActor: TTaskActor; AVerified: Boolean = False);
    { Moves the task's file to archive\tasks and frees ATask. Raises ETaskError when another task depends on it. }
    procedure Archive(ATask: TTask);
    { Whether a person has to do something before ATask goes on: let the draft become work, approve what is in review, or
      answer a question. Never for a finished one. }
    function WaitsForAPerson(ATask: TTask): Boolean;
    { A person sends a reviewed task back to be worked on; AReason, which goes into the notes, is what to put right. }
    procedure Reject(ATask: TTask; const AReason: string);
    { 'Draft' of the configuration: proposals nobody works on yet. '' when the project has none. }
    function DraftStatus: string;
    { 'Review': done and verified, waiting for a person. '' when the project has none. }
    function ReviewStatus: string;
    { The status of work going on: 'In Progress', or else the one before the review or the end. }
    function WorkStatus: string;
    { The last status: work there is finished. }
    function FinishedStatus: string;
    function GoalFile: string;
    { The feature with this id ('m-2' or '2') or title, nil when there is none. }
    function FindFeature(const AName: string): TFeature;
    { As FindFeature, but raises ETaskError. }
    function NeedFeature(const AName: string): TFeature;
    { Makes a feature with the next id. It is in Features; write it with Save. Raises ETaskError when the title is taken. }
    function AddFeature(const ATitle: string; const ADescription: string = ''): TFeature;
    { Gives a feature another title, which Save writes. Raises ETaskError when the title is taken. }
    procedure RenameFeature(AFeature: TFeature; const ATitle: string);
    { Moves the feature's file to archive\milestones and frees AFeature. Raises ETaskError while it has unfinished tasks. }
    procedure ArchiveFeature(AFeature: TFeature);
    { Puts ATask into the feature with this id or title, '' into none. Raises ETaskError when there is no such feature. }
    procedure SetFeature(ATask: TTask; const AName: string);
    { What TFeatureProgress.Key is for ATask. }
    function FeatureKey(ATask: TTask): string;
    { Every feature with its tasks counted, in the order of the ids; then milestone texts without a file; last, when there are
      any, the tasks without a feature. Tasks put away to completed\ count as done. }
    function Progress: TArray<TFeatureProgress>;
    { The ids ATask depends on that are not finished. One that is nowhere counts as not finished. }
    function OpenDependencies(ATask: TTask): TArray<string>;
    { ATask's dependencies set: each must be a task, and none may lead back to ATask. Raises ETaskError. }
    procedure SetDependencies(ATask: TTask; const AIds: TArray<string>);
    { The tasks of a status in the order of the board. }
    function InStatus(const AStatus: string): TArray<TTask>;
    { Puts ATask into AStatus at the place AIndex (from 0; -1: last) and saves it, without CheckMove. Other files are written only when there
      is no number left between two neighbors. }
    procedure Place(ATask: TTask; const AStatus: string; AIndex: Integer);

    { the project's folder }
    property Root: string read FRoot;
    { the folder with tasks\ and config.yml }
    property Folder: string read FFolder;
    property Tasks: TObjectList<TTask> read FTasks;
    property Features: TObjectList<TFeature> read FFeatures;
    property Problems: TStringList read FProblems;
    property Statuses: TArray<string> read FStatuses;
    { the status of work nobody has begun }
    property DefaultStatus: string read FDefaultStatus;
    { docs\goal.md: what the project is for, Markdown; '' when there is none. Setting it writes the file, and raises ETaskError
      when another program changed it since Load. }
    property Goal: string read GetGoal write SetGoal;
  end;

function TaskCheck(const AText: string; ADone: Boolean = False; ANumber: Integer = 0): TTaskCheck;

implementation

{$REGION 'uses'}
uses
  System.Character, System.StrUtils, System.Math, System.DateUtils, System.IOUtils, System.AtomicFile, System.Yaml;
{$ENDREGION}

const
  SectionTitles: array[TTaskSection] of string = ('Description', 'Acceptance Criteria', 'Definition of Done',
    'Implementation Plan', 'Implementation Notes', 'Final Summary');
  SectionMarks: array[TTaskSection] of string = ('SECTION:DESCRIPTION', 'AC', 'DOD', 'SECTION:PLAN', 'SECTION:NOTES',
    'SECTION:FINAL_SUMMARY');
  OrdinalStep = 1000;
  QuestionsTitle = '## Questions & answers';
  QuestionsBegin = '<!-- SECTION:QUESTIONS:BEGIN -->';
  QuestionsEnd = '<!-- SECTION:QUESTIONS:END -->';

constructor ETaskError.CreateProblem(AProblem: TTaskProblem; const AId, ADetail, AMessage: string);
begin
  inherited Create(AMessage);
  FProblem := AProblem;
  FId := AId;
  FDetail := ADetail;
end;

function TaskCheck(const AText: string; ADone: Boolean; ANumber: Integer): TTaskCheck;
begin
  Result.Text := AText;
  Result.Done := ADone;
  Result.Number := ANumber;
end;

function BeginMark(ASection: TTaskSection): string;
begin
  Result := '<!-- ' + SectionMarks[ASection] + ':BEGIN -->';
end;

function EndMark(ASection: TTaskSection): string;
begin
  Result := '<!-- ' + SectionMarks[ASection] + ':END -->';
end;

function IsMarkLine(const ALine: string): Boolean;
begin
  var Line := Trim(ALine);
  Result := (Line = QuestionsBegin) or (Line = QuestionsEnd);
  for var Section := Low(TTaskSection) to High(TTaskSection) do
    if (Line = BeginMark(Section)) or (Line = EndMark(Section)) then
      Exit(True);
end;

{ a value as YAML: plain when nothing in it means something there, else between single quotes }
function YamlText(const AValue: string): string;
const
  Words: array of string = ['true', 'false', 'null', 'yes', 'no', 'on', 'off', 'y', 'n'];
begin
  var Value := AValue.Replace(#13, '').Replace(#10, ' ').Trim;
  var IsPlain := (Value <> '') and not MatchText(Value, Words) and (TCharacter.IsLetter(Value[1]) or (Ord(Value[1]) > 127));
  for var Ch in Value do
    IsPlain := IsPlain and (TCharacter.IsLetterOrDigit(Ch) or (Ord(Ch) > 127) or CharInSet(Ch, [' ', '.', '/', '_', '-', '(', ')', '\', '+']));
  Result := if IsPlain then Value else '''' + Value.Replace('''', '''''') + '''';
end;

function UtcText(AWithMilliseconds: Boolean): string;
begin
  Result := FormatDateTime(if AWithMilliseconds then 'yyyy"-"mm"-"dd"T"hh":"nn":"ss"."zzz"Z"' else 'yyyy"-"mm"-"dd"T"hh":"nn":"ss"Z"',
    TTimeZone.Local.ToUniversalTime(Now));
end;

function SameLists(const A, B: TArray<string>): Boolean;
begin
  Result := Length(A) = Length(B);
  for var I := 0 to High(A) do
    if Result then
      Result := A[I] = B[I];
end;

{ the number of an id: 12 of TASK-12; a subtask's (TASK-12.1) is its parent's; 0: none }
function IdNumber(const AId: string): Integer;
begin
  var Text := Copy(AId, LastDelimiter('-', AId) + 1, MaxInt);
  Result := StrToIntDef(Text.Split(['.'])[0], 0);
end;

{$REGION 'TTask'}
constructor TTask.Create(const AFileName, AText: string);
begin
  inherited Create;
  FLines := TList<string>.Create;
  FFileName := AFileName;
  FLoadedText := AText;
  FHasBom := AText.StartsWith(#$FEFF);
  FLineEnd := if Pos(#13#10, AText) > 0 then #13#10 else #10;
  FLines.AddRange(AText.TrimLeft([#$FEFF]).Replace(#13#10, #10).Split([#10]));
  if HeaderEnd < 0 then
    raise ETaskError.CreateFmt('%s has no header between two --- lines', [ExtractFileName(AFileName)]);
  if Id = '' then
    raise ETaskError.CreateFmt('%s has no id in its header', [ExtractFileName(AFileName)]);
end;

destructor TTask.Destroy;
begin
  FLines.Free;
  inherited Destroy;
end;

function TTask.Text: string;
begin
  Result := (if FHasBom then #$FEFF else '') + string.Join(FLineEnd, FLines.ToArray);
end;

function TTask.IsChanged: Boolean;
begin
  Result := Text <> FLoadedText;
end;

function TTask.HeaderEnd: Integer;
begin
  if (FLines.Count > 0) and (FLines[0].TrimRight = '---') then
    for var I := 1 to FLines.Count - 1 do
      if FLines[I].TrimRight = '---' then
        Exit(I);
  Result := -1;
end;

function TTask.FindKey(const AKey: string; out AFirst, ALast: Integer): Boolean;
begin
  var Stop := HeaderEnd;
  for var I := 1 to Stop - 1 do
    if FLines[I].StartsWith(AKey + ':') then
    begin
      AFirst := I;
      ALast := I;
      { what belongs to it is indented, or a list's items beside it }
      while (ALast + 1 < Stop) and (FLines[ALast + 1].StartsWith(' ') or FLines[ALast + 1].StartsWith('- ')
        or (Trim(FLines[ALast + 1]) = '')) do
        Inc(ALast);
      while Trim(FLines[ALast]) = '' do
        Dec(ALast);
      Exit(True);
    end;
  AFirst := -1;
  ALast := -1;
  Result := False;
end;

procedure TTask.PutKey(const AKey: string; const ALines: TArray<string>);
begin
  var First, Last: Integer;
  if FindKey(AKey, First, Last) then
    FLines.DeleteRange(First, Last - First + 1)
  else
    First := HeaderEnd;
  FLines.InsertRange(First, ALines);
end;

function TTask.Field(const AKey: string): string;
begin
  var First, Last: Integer;
  if not FindKey(AKey, First, Last) then
    Exit('');
  var Doc := autofree TYamlDoc.Create;
  Doc.LoadFromString(string.Join(#10, Copy(FLines.ToArray, First, Last - First + 1)));
  Result := Doc.Root.GetStr(AKey);
end;

function TTask.List(const AKey: string): TArray<string>;
begin
  Result := nil;
  var First, Last: Integer;
  if not FindKey(AKey, First, Last) then
    Exit;
  var Doc := autofree TYamlDoc.Create;
  Doc.LoadFromString(string.Join(#10, Copy(FLines.ToArray, First, Last - First + 1)));
  var Node := Doc.Root.Map[AKey];
  if Node = nil then
    Exit;
  if Node.Kind = yknSeq then
  begin
    for var I := 0 to Node.Count - 1 do
      Result := Result + [Node.Items[I].Scalar];
  end
  else if Node.Scalar <> '' then
    Result := [Node.Scalar];
end;

function TTask.UsesMarks: Boolean;
begin
  Result := True;
end;

{ the times the file keeps: a file without them gets none, except updated_date }
procedure TTask.Touch(const AFieldGroup: string);
begin
  PutKey('updated_date', ['updated_date: ''' + UtcText(False) + '''']);
  var First, Last: Integer;
  if (AFieldGroup = '') or not FindKey('field_updated_at', First, Last) or (First = Last) then
    Exit;
  var Line := '  ' + AFieldGroup + ': ''' + UtcText(True) + '''';
  for var I := First + 1 to Last do
    if Trim(FLines[I]).StartsWith(AFieldGroup + ':') then
    begin
      FLines[I] := Line;
      Exit;
    end;
  FLines.Insert(Last + 1, Line);
end;

procedure TTask.SetField(const AKey, AValue, AFieldGroup: string);
begin
  if Field(AKey) = AValue then
    Exit;
  PutKey(AKey, if AValue = '' then nil else [AKey + ': ' + YamlText(AValue)]);
  Touch(AFieldGroup);
end;

procedure TTask.SetList(const AKey: string; const AValue: TArray<string>; const AFieldGroup: string);
begin
  if SameLists(List(AKey), AValue) then
    Exit;
  var Lines: TArray<string> := [if AValue = nil then AKey + ': []' else AKey + ':'];
  for var Value in AValue do
    Lines := Lines + ['  - ' + YamlText(Value)];
  PutKey(AKey, Lines);
  Touch(AFieldGroup);
end;

function TTask.GetId: string;
begin
  Result := Field('id');
end;

function TTask.GetTitle: string;
begin
  Result := Field('title');
end;

procedure TTask.SetTitle(const AValue: string);
begin
  if Trim(AValue) = '' then
    raise ETaskError.CreateProblem(tpNeedsTitle, '', '', 'a task needs a title');
  SetField('title', Trim(AValue), 'content');
end;

function TTask.GetStatus: string;
begin
  Result := Field('status');
end;

procedure TTask.SetStatus(const AValue: string; AFinished: Boolean);
begin
  var Before := Status;
  if Before = AValue then
    Exit;
  SetField('status', AValue, 'status');
  AddHistory(Before, AValue, AFinished);
end;

function TTask.CheckNumbers(ASection: TTaskSection): string;
begin
  Result := '';
  for var Check in Checks[ASection] do
    if Check.Done then
      Result := Result + (if Result = '' then '' else ', ') + Check.Number.ToString;
end;

procedure TTask.AddHistory(const AFrom, ATo: string; AFinished: Boolean);
begin
  var First, Last: Integer;
  { a file without a history gets none }
  if not FindKey('workflow_history', First, Last) then
    Exit;
  var Lines: TArray<string> := ['  - at: ''' + UtcText(False) + ''''];
  if AFrom <> '' then
    Lines := Lines + ['    from: ' + YamlText(AFrom)];
  Lines := Lines + ['    status: ' + YamlText(ATo)];
  if AFinished then
    Lines := Lines + ['    checked: {ac: [' + CheckNumbers(tsCriteria) + '], dod: [' + CheckNumbers(tsDoneDefinition) + ']}'];
  if First = Last then
    FLines[First] := 'workflow_history:';
  FLines.InsertRange(Last + 1, Lines);
end;

function TTask.GetPriority: string;
begin
  Result := Field('priority');
end;

procedure TTask.SetPriority(const AValue: string);
begin
  SetField('priority', AValue, 'content');
end;

function TTask.GetMilestone: string;
begin
  Result := Field('milestone');
end;

procedure TTask.SetMilestone(const AValue: string);
begin
  SetField('milestone', AValue, 'content');
end;

function TTask.GetOrdinal: Double;
begin
  Result := StrToFloatDef(Field('ordinal'), 0, TFormatSettings.Invariant);
end;

procedure TTask.SetOrdinal(AValue: Double);
begin
  { the place alone is no change of the task: its dates stay }
  if Ordinal <> AValue then
    PutKey('ordinal', ['ordinal: ' + FloatToStr(AValue, TFormatSettings.Invariant)]);
end;

function TTask.GetAssignees: TArray<string>;
begin
  Result := List('assignee');
end;

procedure TTask.SetAssignees(const AValue: TArray<string>);
begin
  SetList('assignee', AValue, 'assignee');
end;

function TTask.GetLabels: TArray<string>;
begin
  Result := List('labels');
end;

procedure TTask.SetLabels(const AValue: TArray<string>);
begin
  SetList('labels', AValue, 'content');
end;

function TTask.GetDependencies: TArray<string>;
begin
  Result := List('dependencies');
end;

procedure TTask.SetDependencies(const AValue: TArray<string>);
begin
  SetList('dependencies', AValue, 'content');
end;

function TTask.Headings: TArray<Integer>;
begin
  Result := nil;
  var Fence := '';
  var EndOfMarked := '';
  for var I := HeaderEnd + 1 to FLines.Count - 1 do
  begin
    var Line := Trim(FLines[I]);
    if EndOfMarked <> '' then
    begin
      if Line = EndOfMarked then
        EndOfMarked := '';
      Continue;
    end;
    if Fence <> '' then
    begin
      if Line = Fence then
        Fence := '';
      Continue;
    end;
    if Line.StartsWith('```') or Line.StartsWith('~~~') then
    begin
      Fence := Copy(Line, 1, 3);
      Continue;
    end;
    for var Section := Low(TTaskSection) to High(TTaskSection) do
      if Line = BeginMark(Section) then
        EndOfMarked := EndMark(Section);
    if Line = QuestionsBegin then
      EndOfMarked := QuestionsEnd;
    if FLines[I].StartsWith('## ') then
      Result := Result + [I];
  end;
end;

function TTask.FindSection(ASection: TTaskSection; out AFirst, ALast: Integer; out AIsMarked: Boolean): Boolean;
begin
  for var I := HeaderEnd + 1 to FLines.Count - 1 do
    if Trim(FLines[I]) = BeginMark(ASection) then
      for var J := I + 1 to FLines.Count - 1 do
        if Trim(FLines[J]) = EndMark(ASection) then
        begin
          AFirst := I + 1;
          ALast := J - 1;
          AIsMarked := True;
          Exit(True);
        end;

  AIsMarked := False;
  var Found := Headings;
  for var I := 0 to High(Found) do
    if Trim(Copy(FLines[Found[I]], 4, MaxInt)).StartsWith(SectionTitles[ASection], True) then
    begin
      AFirst := Found[I] + 1;
      ALast := (if I < High(Found) then Found[I + 1] else FLines.Count) - 1;
      Exit(True);
    end;
  Result := False;
end;

procedure TTask.PutSection(ASection: TTaskSection; const ABody: TArray<string>);

  function InMarks: TArray<string>;
  begin
    Result := if UsesMarks then [BeginMark(ASection)] + ABody + [EndMark(ASection)] else ABody;
  end;

begin
  var First, Last: Integer;
  var IsMarked: Boolean;
  if FindSection(ASection, First, Last, IsMarked) then
  begin
    FLines.DeleteRange(First, Last - First + 1);
    if IsMarked then
      FLines.InsertRange(First, ABody)
    else
      FLines.InsertRange(First, [''] + InMarks + ['']);
    Exit;
  end;

  { before the first section that comes later, else at the end }
  var Before := FLines.Count;
  for var Heading in Headings do
    for var Later := Low(TTaskSection) to High(TTaskSection) do
      if (Later > ASection) and (Before = FLines.Count) and (Trim(Copy(FLines[Heading], 4, MaxInt)) = SectionTitles[Later]) then
        Before := Heading;
  if Before = FLines.Count then
  begin
    while (FLines.Count > 0) and (Trim(FLines.Last) = '') do
      FLines.Delete(FLines.Count - 1);
    FLines.Add('');
    Before := FLines.Count;
  end;
  FLines.InsertRange(Before, ['## ' + SectionTitles[ASection], ''] + InMarks + ['']);
end;

function TTask.GetSectionText(ASection: TTaskSection): string;
begin
  var First, Last: Integer;
  var IsMarked: Boolean;
  Result := if FindSection(ASection, First, Last, IsMarked)
    then string.Join(#10, Copy(FLines.ToArray, First, Last - First + 1)).Trim([#10]) else '';
end;

procedure TTask.SetSectionText(ASection: TTaskSection; const AValue: string);
begin
  var Value := AValue.Replace(#13#10, #10).Replace(#13, #10).TrimRight.Trim([#10]);
  if Value = Section[ASection] then
    Exit;
  var Body: TArray<string> := if Value = '' then nil else Value.Split([#10]);
  for var Line in Body do
    if IsMarkLine(Line) then
      raise ETaskError.CreateFmt('a text cannot have the line %s: the task files use it', [Trim(Line)]);
  PutSection(ASection, Body);
  Touch('content');
end;

procedure TTask.Append(ASection: TTaskSection; const AText: string);
begin
  var Before := Section[ASection];
  Section[ASection] := if Before = '' then AText else Before + #10#10 + AText;
end;

{ "- [x] #1 the text": its parts; False: another line }
function ReadCheck(const ALine: string; out ACheck: TTaskCheck): Boolean;
begin
  ACheck := Default(TTaskCheck);
  var Line := ALine.TrimRight;
  Result := (Line.StartsWith('- [') or Line.StartsWith('* [')) and (Length(Line) >= 5) and (Line[5] = ']')
    and CharInSet(Line[4], [' ', 'x', 'X']);
  if not Result then
    Exit;
  ACheck.Done := Line[4] <> ' ';
  ACheck.Text := Trim(Copy(Line, 6, MaxInt));
  if ACheck.Text.StartsWith('#') then
  begin
    var Space := Pos(' ', ACheck.Text + ' ');
    ACheck.Number := StrToIntDef(Copy(ACheck.Text, 2, Space - 2), 0);
    if ACheck.Number > 0 then
      ACheck.Text := Trim(Copy(ACheck.Text, Space, MaxInt));
  end;
end;

function TTask.GetChecks(ASection: TTaskSection): TArray<TTaskCheck>;
begin
  Result := nil;
  for var Line in Section[ASection].Split([#10]) do
  begin
    var Check: TTaskCheck;
    if ReadCheck(Line, Check) then
    begin
      if Check.Number = 0 then
        Check.Number := Length(Result) + 1;
      Result := Result + [Check];
    end
    else if (Result <> nil) and Line.StartsWith('  ') then
      Result[High(Result)].Text := Result[High(Result)].Text + #10 + Trim(Line);
  end;
end;

procedure TTask.SetChecks(ASection: TTaskSection; const AValue: TArray<TTaskCheck>);
begin
  var Before := Checks[ASection];
  var IsSame := Length(Before) = Length(AValue);
  for var I := 0 to High(AValue) do
    IsSame := IsSame and (Before[I].Text = AValue[I].Text) and (Before[I].Done = AValue[I].Done);
  if IsSame then
    Exit;

  { lines of the list's block that are no checks stay, above them }
  var Body: TArray<string> := nil;
  var HasCheck := False;
  for var Line in Section[ASection].Split([#10]) do
  begin
    var Check: TTaskCheck;
    if ReadCheck(Line, Check) then
      HasCheck := True
    else if (Trim(Line) <> '') and not (HasCheck and Line.StartsWith('  ')) then
      Body := Body + [Line];
  end;

  var Highest := 0;
  for var Check in AValue do
    Highest := Max(Highest, Check.Number);
  for var Check in AValue do
  begin
    var Number := Check.Number;
    if Number = 0 then
    begin
      Inc(Highest);
      Number := Highest;
    end;
    var Lines := Trim(Check.Text).Replace(#13#10, #10).Split([#10]);
    for var I := 0 to High(Lines) do
      if IsMarkLine(Lines[I]) then
        raise ETaskError.CreateFmt('a check cannot have the line %s: the task files use it', [Trim(Lines[I])])
      else
        Body := Body + [if I = 0 then '- [' + (if Check.Done then 'x' else ' ') + '] #' + Number.ToString + ' ' + Lines[0]
          else '  ' + Trim(Lines[I])];
  end;
  PutSection(ASection, Body);
  Touch('content');
end;

procedure TTask.CountChecks(out ADone, AAll: Integer);
begin
  ADone := 0;
  AAll := 0;
  for var Section in [tsCriteria, tsDoneDefinition] do
    for var Check in Checks[Section] do
    begin
      Inc(AAll);
      if Check.Done then
        Inc(ADone);
    end;
end;

function TTask.OpenChecks: TArray<string>;
begin
  Result := nil;
  for var Section in [tsCriteria, tsDoneDefinition] do
    for var Check in Checks[Section] do
      if not Check.Done then
        Result := Result + [SectionMarks[Section] + ' #' + Check.Number.ToString + ' ' + Check.Text];
end;

function TTaskQuestion.IsOpen: Boolean;
begin
  Result := Answers = nil;
end;

function TTask.FindQuestions(out AFirst, ALast: Integer): Boolean;
begin
  for var Heading in Headings do
  begin
    if FLines[Heading].TrimRight <> QuestionsTitle then
      Continue;
    AFirst := Heading + 1;
    while (AFirst < FLines.Count) and (Trim(FLines[AFirst]) = '') do
      Inc(AFirst);
    if (AFirst >= FLines.Count) or (FLines[AFirst].TrimRight <> QuestionsBegin) then
      Continue;
    Inc(AFirst);
    for var I := AFirst to FLines.Count - 1 do
      if FLines[I].TrimRight = QuestionsEnd then
      begin
        ALast := I - 1;
        Exit(True);
      end;
  end;
  AFirst := -1;
  ALast := -1;
  Result := False;
end;

{ the number of "### Q3", 0 for another line }
function QuestionNumber(const ALine: string): Integer;
begin
  Result := if ALine.StartsWith('### Q') then StrToIntDef(Copy(ALine.TrimRight, 6, MaxInt), 0) else 0;
end;

{ "Asked 2027-01-02T08:00:00Z by @claude": its parts }
function ReadMessageLine(const ALine, AWord: string; out AMessage: TTaskMessage): Boolean;
begin
  AMessage := Default(TTaskMessage);
  Result := ALine.StartsWith(AWord + ' ');
  if not Result then
    Exit;
  var Rest := Trim(Copy(ALine, Length(AWord) + 2, MaxInt));
  var By := Pos(' by ', Rest);
  AMessage.Date := if By > 0 then Copy(Rest, 1, By - 1) else Rest;
  AMessage.Author := if By > 0 then Trim(Copy(Rest, By + 4, MaxInt)) else '';
end;

function TTask.Questions: TArray<TTaskQuestion>;
begin
  Result := nil;
  var First, Last: Integer;
  if not FindQuestions(First, Last) then
    Exit;
  for var I := First to Last do
  begin
    var Line := FLines[I].TrimRight;
    var Message: TTaskMessage;
    if QuestionNumber(Line) > 0 then
    begin
      var Question := Default(TTaskQuestion);
      Question.Number := QuestionNumber(Line);
      Result := Result + [Question];
    end
    else if Result = nil then
      Continue
    else if ReadMessageLine(Line, 'Asked', Message) then
      Result[High(Result)].Asked := Message
    else if ReadMessageLine(Line, 'Answered', Message) then
      Result[High(Result)].Answers := Result[High(Result)].Answers + [Message]
    else if Line.StartsWith('>') then
    begin
      var Text := Copy(Line, 2, MaxInt);
      if Text.StartsWith(' ') then
        Delete(Text, 1, 1);
      var Answers := Result[High(Result)].Answers;
      if Answers = nil then
        Result[High(Result)].Asked.Text := Result[High(Result)].Asked.Text
          + (if Result[High(Result)].Asked.Text = '' then '' else #10) + Text
      else
      begin
        Answers[High(Answers)].Text := Answers[High(Answers)].Text + (if Answers[High(Answers)].Text = '' then '' else #10) + Text;
        Result[High(Result)].Answers := Answers;
      end;
    end;
  end;
end;

function TTask.HasOpenQuestion: Boolean;
begin
  Result := False;
  for var Question in Questions do
    Result := Result or Question.IsOpen;
end;

{ a message as the format has it: who and when, and the text as a quote }
function MessageLines(const AWord, AText, AAuthor: string): TArray<string>;
begin
  var Text := Trim(AText.Replace(#13#10, #10).Replace(#13, #10));
  if Text = '' then
    raise ETaskError.Create('a question or an answer cannot be empty');
  var Author := Trim(AAuthor.Replace(#13, ' ').Replace(#10, ' '));
  Result := [AWord + ' ' + UtcText(False) + (if Author = '' then '' else ' by ' + Author), ''];
  for var Line in Text.Split([#10]) do
    Result := Result + [if Line = '' then '>' else '> ' + Line];
end;

function TTask.Ask(const AText, AAuthor: string): Integer;
begin
  var Lines := MessageLines('Asked', AText, AAuthor);
  Result := 1;
  for var Question in Questions do
    Result := Max(Result, Question.Number + 1);
  Lines := ['### Q' + Result.ToString, ''] + Lines;
  var First, Last: Integer;
  if FindQuestions(First, Last) then
  begin
    while (Last >= First) and (Trim(FLines[Last]) = '') do
      Dec(Last);
    if Last >= First then
      Lines := [''] + Lines;
    FLines.InsertRange(Last + 1, Lines);
  end
  else
  begin
    while (FLines.Count > 0) and (Trim(FLines.Last) = '') do
      FLines.Delete(FLines.Count - 1);
    FLines.AddRange(['', QuestionsTitle, '', QuestionsBegin] + Lines + [QuestionsEnd, '']);
    { a code block nobody closed swallows what comes after it }
    if not FindQuestions(First, Last) then
      raise ETaskError.CreateFmt('%s has a code block that is not closed: close it first', [Id]);
  end;
  Touch('content');
end;

procedure TTask.Answer(ANumber: Integer; const AText, AAuthor: string);
begin
  var Lines := MessageLines('Answered', AText, AAuthor);
  var First, Last: Integer;
  if FindQuestions(First, Last) then
    for var I := First to Last do
      if QuestionNumber(FLines[I]) = ANumber then
      begin
        { behind the last quote of this question: a link to a decision stays below }
        var At := I;
        for var J := I + 1 to Last do
          if QuestionNumber(FLines[J]) > 0 then
            Break
          else if FLines[J].StartsWith('>') then
            At := J;
        FLines.InsertRange(At + 1, [''] + Lines);
        Touch('content');
        Exit;
      end;
  raise ETaskError.CreateFmt('%s has no question Q%d', [Id, ANumber]);
end;
{$ENDREGION}

{$REGION 'TFeature'}
procedure TFeature.Touch(const AFieldGroup: string);
begin
end;

function TFeature.UsesMarks: Boolean;
begin
  Result := False;
end;

function TFeature.GetDescription: string;
begin
  Result := Section[tsDescription];
end;

procedure TFeature.SetDescription(const AValue: string);
begin
  { '## ' would end the section }
  var Lines := AValue.Replace(#13#10, #10).Split([#10]);
  for var I := 0 to High(Lines) do
    if Lines[I].StartsWith('## ') then
      Lines[I] := '#' + Lines[I];
  Section[tsDescription] := string.Join(#10, Lines);
end;
{$ENDREGION}

{$REGION 'TTaskStore'}
function ReadYaml(const AFileName: string): TYamlDoc;
begin
  Result := TYamlDoc.Create;
  try
    if FileExists(AFileName) then
      Result.LoadFromFile(AFileName);
  except
    Result.Free;
    raise;
  end;
end;

{ the folder of tasks AFolder itself has, '' none }
function TaskFolderOf(const AFolder: string): string;
begin
  var Config := TPath.Combine(AFolder, 'backlog.config.yml');
  if FileExists(Config) then
  begin
    var Doc := autofree ReadYaml(Config);
    var Name := Doc.Root.GetStr('backlog_directory', 'backlog');
    { only inside the project }
    if TPath.IsPathRooted(Name) or Name.Replace('\', '/').Contains('..') then
      raise ETaskError.CreateFmt('backlog_directory in %s has to be a folder inside the project', [Config]);
    Exit(TPath.Combine(AFolder, Name.Replace('/', '\')));
  end;
  for var Name in ['backlog', '.backlog'] do
    if DirectoryExists(TPath.Combine(AFolder, Name + '\tasks')) then
      Exit(TPath.Combine(AFolder, Name));
  Result := '';
end;

constructor TTaskStore.Create(const AProjectFolder: string);
begin
  inherited Create;
  FTasks := TObjectList<TTask>.Create(True);
  FFeatures := TObjectList<TFeature>.Create(True);
  FProblems := TStringList.Create;

  FRoot := ExcludeTrailingPathDelimiter(ExpandFileName(AProjectFolder));
  FFolder := TaskFolderOf(FRoot);
  if FFolder = '' then
    FFolder := TPath.Combine(FRoot, 'backlog');
  Load;
end;

destructor TTaskStore.Destroy;
begin
  FProblems.Free;
  FFeatures.Free;
  FTasks.Free;
  inherited Destroy;
end;

function TTaskStore.ConfigFile: string;
begin
  Result := TPath.Combine(FRoot, 'backlog.config.yml');
  if not FileExists(Result) then
    Result := TPath.Combine(FFolder, 'config.yml');
end;

procedure TTaskStore.ReadConfig;

  function Names(ARoot: TYamlNode; const AKey: string): TArray<string>;
  begin
    Result := nil;
    var Node := ARoot.Map[AKey];
    if (Node <> nil) and (Node.Kind = yknSeq) then
      for var I := 0 to Node.Count - 1 do
        Result := Result + [Node.Items[I].Scalar];
  end;

begin
  var Doc := autofree ReadYaml(ConfigFile);
  FStatuses := Names(Doc.Root, 'statuses');
  if FStatuses = nil then
    FStatuses := ['Draft', 'To Do', 'In Progress', 'Review', 'Done'];
  FDoneDefinition := Names(Doc.Root, 'definition_of_done');
  FPrefix := Doc.Root.GetStr('task_prefix', 'task');
  FDefaultStatus := Doc.Root.GetStr('default_status');
  if FDefaultStatus = '' then
    FDefaultStatus := if MatchText('To Do', FStatuses) then 'To Do' else FStatuses[0];
  FIdDigits := Doc.Root.GetInt('zero_padded_ids', 0);
end;

function TTaskStore.FilesIn(const ASub: string): TArray<string>;
begin
  var Folder := TPath.Combine(FFolder, ASub);
  Result := if DirectoryExists(Folder) then TDirectory.GetFiles(Folder, '*.md') else nil;
end;

function TTaskStore.ReadSignature: string;
begin
  Result := '';
  var Files := [ConfigFile, GoalFile];
  for var Sub in ['tasks', 'milestones', 'completed'] do
    Files := Files + FilesIn(Sub);
  for var Name in Files do
    if FileExists(Name) then
      Result := Result + Name + '|' + FloatToStr(TFile.GetLastWriteTimeUtc(Name), TFormatSettings.Invariant) + '|'
        + TFile.GetSize(Name).ToString + #10;
end;

procedure TTaskStore.Load;
begin
  FTasks.Clear;
  FProblems.Clear;
  { before the files: one written while they are read makes the store stale }
  FSignature := ReadSignature;
  ReadConfig;
  FGoalText := if FileExists(GoalFile) then TEncoding.UTF8.GetString(TFile.ReadAllBytes(GoalFile)) else '';

  FFeatures.Clear;
  for var Name in FilesIn('milestones') do
    if ExtractFileName(Name).StartsWith('m-', True) then
      try
        var Feature := TFeature.Create(Name, TEncoding.UTF8.GetString(TFile.ReadAllBytes(Name)));
        { by number }
        var At := FFeatures.Count;
        while (At > 0) and (IdNumber(FFeatures[At - 1].Id) > IdNumber(Feature.Id)) do
          Dec(At);
        FFeatures.Insert(At, Feature);
      except
        on E: Exception do
          FProblems.Add(if E is ETaskError then E.Message else ExtractFileName(Name) + ': ' + E.Message);
      end;

  FArchived := nil;
  for var Name in FilesIn('archive\milestones') do
    FArchived := FArchived + [ExtractFileName(Name).Split([' '])[0]];

  FCompleted := nil;
  for var Name in FilesIn('completed') do
    try
      var Task := autofree TTask.Create(Name, TEncoding.UTF8.GetString(TFile.ReadAllBytes(Name)));
      FCompleted := FCompleted + [Task.Milestone];
    except
      on E: Exception do
        FProblems.Add(if E is ETaskError then E.Message else ExtractFileName(Name) + ': ' + E.Message);
    end;

  for var Name in FilesIn('tasks') do
  begin
    { a folder's own text is no task }
    if SameText(ExtractFileName(Name), 'readme.md') then
      Continue;
    try
      var Task := TTask.Create(Name, TEncoding.UTF8.GetString(TFile.ReadAllBytes(Name)));
      var Twin := Find(Task.Id);
      if Twin <> nil then
      begin
        FProblems.Add(Format('%s has the id of %s: %s', [ExtractFileName(Name), ExtractFileName(Twin.FileName), Task.Id]));
        Task.Free;
      end
      else
        FTasks.Add(Task);
    except
      on E: Exception do
        FProblems.Add(if E is ETaskError then E.Message else ExtractFileName(Name) + ': ' + E.Message);
    end;
  end;
end;

function TTaskStore.IsStale: Boolean;
begin
  Result := ReadSignature <> FSignature;
end;

function TTaskStore.Find(const AId: string): TTask;
begin
  Result := nil;
  var Id := Trim(AId);
  if Id = '' then
    Exit;
  if CharInSet(Id[1], ['0'..'9']) then
    Id := FPrefix + '-' + Id;
  for var Task in FTasks do
    if SameText(Task.Id, Id) then
      Exit(Task);
end;

function TTaskStore.Need(const AId: string): TTask;
begin
  Result := Find(AId);
  if Result = nil then
    raise ETaskError.CreateProblem(tpUnknownTask, '', AId, Format('no task %s in %s', [AId, FFolder]));
end;

{ a finished task may have been moved to completed\ }
function TTaskStore.IsFinishedId(const AId: string): Boolean;
begin
  var Task := Find(AId);
  if Task <> nil then
    Exit(SameText(Task.Status, FinishedStatus));
  Result := False;
  var Id := LowerCase(Trim(AId));
  if (Id <> '') and CharInSet(Id[1], ['0'..'9']) then
    Id := LowerCase(FPrefix) + '-' + Id;
  if DirectoryExists(FFolder + '\completed') then
    for var Name in TDirectory.GetFiles(FFolder + '\completed', '*.md') do
      if LowerCase(ExtractFileName(Name)).StartsWith(Id + ' ') then
        Exit(True);
end;

function TTaskStore.HighestNumber(const APrefix: string; const AFolders: TArray<string>): Integer;
begin
  Result := 0;
  for var Sub in AFolders do
    for var Name in FilesIn(Sub) do
      if LowerCase(ExtractFileName(Name)).StartsWith(LowerCase(APrefix) + '-') then
        Result := Max(Result, IdNumber(ChangeFileExt(ExtractFileName(Name), '').Split([' '])[0]));
end;

function TTaskStore.NextNumber: Integer;
begin
  { an id is never given twice: also those of files that could not be read and of tasks put away }
  Result := HighestNumber(FPrefix, ['tasks', 'completed', 'archive\tasks']);
  for var Task in FTasks do
    Result := Max(Result, IdNumber(Task.Id));
  Inc(Result);
end;

function TTaskStore.FileNameFor(ATask: TTask): string;
begin
  var Name := '';
  for var Ch in ATask.Title do
    if CharInSet(Ch, [' ', '/', '\', ':', #9]) then
      Name := Name + '-'
    else if (Ord(Ch) >= 32) and not CharInSet(Ch, ['*', '?', '"', '<', '>', '|', '''', '`']) then
      Name := Name + Ch;
  while Name.Contains('--') do
    Name := Name.Replace('--', '-');
  { as Backlog.md names them }
  Name := if ATask is TFeature then LowerCase(Copy(Name, 1, 50)) else Copy(Name, 1, 90);
  { not half of a surrogate pair }
  if (Name <> '') and TCharacter.IsHighSurrogate(Name[Length(Name)]) then
    SetLength(Name, Length(Name) - 1);
  Result := TPath.Combine(FFolder, (if ATask is TFeature then 'milestones\' else 'tasks\') + LowerCase(ATask.Id) + ' - '
    + Name.Trim(['-', '.']) + '.md');
end;

function TTaskStore.Add(const ATitle, AStatus: string): TTask;
begin
  if Trim(ATitle) = '' then
    raise ETaskError.CreateProblem(tpNeedsTitle, '', '', 'a task needs a title');
  var Status := StatusNamed(if AStatus = '' then FDefaultStatus else AStatus);
  var Id := UpperCase(FPrefix) + '-' + NextNumber.ToString.PadLeft(FIdDigits, '0');
  var Last := 0.0;
  for var Task in InStatus(Status) do
    Last := Max(Last, Task.Ordinal);
  var Stamp := UtcText(False);
  Result := TTask.Create('', string.Join(#10, ['---', 'id: ' + Id,
    'title: ' + YamlText(ATitle), 'status: ' + YamlText(Status), 'assignee: []', 'created_date: ''' + Stamp + '''',
    'updated_date: ''' + Stamp + '''', 'labels: []', 'dependencies: []',
    'ordinal: ' + FloatToStr(Last + OrdinalStep, TFormatSettings.Invariant), 'workflow_history:', '  - at: ''' + Stamp + '''',
    '    status: ' + YamlText(Status), '---', '', '## Description', '', BeginMark(tsDescription), EndMark(tsDescription), '']));
  { not in a file yet }
  Result.LoadedText := '';
  Result.FileName := FileNameFor(Result);
  FTasks.Add(Result);
  var Checks: TArray<TTaskCheck> := nil;
  for var Text in FDoneDefinition do
    Checks := Checks + [TaskCheck(Text)];
  Result.Checks[tsDoneDefinition] := Checks;
end;

procedure TTaskStore.Forget(ATask: TTask);
begin
  if ATask.LoadedText <> '' then
    Exit;
  if ATask is TFeature then
    FFeatures.Remove(TFeature(ATask))
  else
    FTasks.Remove(ATask);
end;

procedure TTaskStore.MakeFolder;
begin
  ForceDirectories(FFolder + '\tasks');
  if FileExists(ConfigFile) then
    Exit;
  var Names := '';
  for var Status in FStatuses do
    Names := Names + (if Names = '' then '' else ', ') + '"' + Status + '"';
  TAtomicFile.WriteAllText(ConfigFile, string.Join(#10, ['project_name: ' + YamlText(ExtractFileName(FRoot)),
    'default_status: "' + FDefaultStatus + '"', 'statuses: [' + Names + ']', 'labels: []', 'definition_of_done: []',
    'task_prefix: "' + FPrefix + '"', 'auto_commit: false', '']));
end;

function TTaskStore.GoalFile: string;
begin
  Result := FFolder + '\docs\goal.md';
end;

function TTaskStore.GetGoal: string;
begin
  Result := FGoalText.TrimLeft([#$FEFF]).Replace(#13#10, #10).Trim;
end;

procedure TTaskStore.SetGoal(const AValue: string);
begin
  var Value := AValue.Replace(#13#10, #10).Trim;
  if Value = Goal then
    Exit;
  var WasStale := IsStale;
  var Now := if FileExists(GoalFile) then TEncoding.UTF8.GetString(TFile.ReadAllBytes(GoalFile)) else '';
  if Now <> FGoalText then
    raise ETaskError.CreateProblem(tpChangedOutside, ExtractFileName(GoalFile), '',
      'goal.md was changed by another program since it was read: read it again and repeat the change');
  MakeFolder;
  ForceDirectories(ExtractFilePath(GoalFile));
  var LineEnd := if Now.Contains(#13#10) then #13#10 else #10;
  FGoalText := (Value + #10).Replace(#10, LineEnd);
  TAtomicFile.WriteAllText(GoalFile, FGoalText);
  if not WasStale then
    FSignature := ReadSignature;
end;

procedure TTaskStore.Save(ATask: TTask);
begin
  if not ATask.IsChanged then
    Exit;
  var IsNew := ATask.LoadedText = '';
  var WasStale := IsStale;
  if IsNew then
  begin
    if FileExists(ATask.FileName) then
      raise ETaskError.CreateFmt('%s is there already', [ATask.FileName]);
    ForceDirectories(ExtractFilePath(ATask.FileName));
    MakeFolder;
  end
  else if not FileExists(ATask.FileName)
    or (TEncoding.UTF8.GetString(TFile.ReadAllBytes(ATask.FileName)) <> ATask.LoadedText) then
    raise ETaskError.CreateProblem(tpChangedOutside, ATask.Id, '',
      ATask.Id + ' was changed by another program since it was read: read it again and repeat the change');

  { the name follows the title, unless it never did }
  var Wanted := FileNameFor(ATask);
  if not IsNew and not SameText(Wanted, ATask.FileName) then
  begin
    var Before := autofree TTask.Create(ATask.FileName, ATask.LoadedText);
    if (Before.Title <> ATask.Title) and not FileExists(Wanted) then
    begin
      TFile.Move(ATask.FileName, Wanted);
      ATask.FileName := Wanted;
    end;
  end;

  var Text := ATask.Text;
  TAtomicFile.WriteAllText(ATask.FileName, Text);
  ATask.LoadedText := Text;
  { our own writing does not make it stale, another program's before it does }
  if not WasStale then
    FSignature := ReadSignature;
end;

function TTaskStore.StatusNamed(const AStatus: string): string;
begin
  for var Status in FStatuses do
    if SameText(Status, Trim(AStatus)) then
      Exit(Status);
  raise ETaskError.CreateFmt('no status %s: the project has %s', [AStatus, string.Join(', ', FStatuses)]);
end;

function TTaskStore.FinishedStatus: string;
begin
  Result := FStatuses[High(FStatuses)];
end;

{ the first of the names the configuration has, as it writes it }
function FirstOf(const ANames, AStatuses: array of string): string;
begin
  for var Name in ANames do
    for var Status in AStatuses do
      if SameText(Name, Status) then
        Exit(Status);
  Result := '';
end;

function TTaskStore.DraftStatus: string;
begin
  Result := FirstOf(['Draft', '초안'], FStatuses);
end;

function TTaskStore.ReviewStatus: string;
begin
  Result := FirstOf(['Review', 'In Review', '검토'], FStatuses);
end;

function TTaskStore.WorkStatus: string;
begin
  Result := FirstOf(['In Progress', '진행 중', '하는 중'], FStatuses);
  if Result <> '' then
    Exit;
  Result := FStatuses[0];
  for var Status in FStatuses do
    if (Status <> ReviewStatus) and (Status <> FinishedStatus) then
      Result := Status;
end;

procedure TTaskStore.CheckMove(ATask: TTask; const AStatus: string; AActor: TTaskActor; AVerified: Boolean);
begin
  var Target := StatusNamed(AStatus);
  var Before := ATask.Status;
  if SameText(Before, Target) then
    Exit;

  if AActor = taAgent then
  begin
    if Before = DraftStatus then
      raise ETaskError.CreateFmt('%s is a draft: a person looks at it and moves it to %s', [ATask.Id, FDefaultStatus]);
    if (Before = ReviewStatus) or (Before = FinishedStatus) then
      raise ETaskError.CreateFmt('%s is in %s: only a person moves it from there', [ATask.Id, Before]);
    if (Target = FinishedStatus) and (ReviewStatus <> '') then
      raise ETaskError.CreateFmt('%s: a person approves it; tasks.finish puts it into %s', [ATask.Id, ReviewStatus]);
    if ((Target = FinishedStatus) or (Target = ReviewStatus)) and not AVerified then
      raise ETaskError.CreateFmt('%s: tasks.finish sets %s, after it has verified the project', [ATask.Id, Target]);
  end;

  { what is worked on has to say what it is and when it is done }
  if ((Before = DraftStatus) or ((AActor = taAgent) and (Target = WorkStatus)))
    and ((ATask.Section[tsDescription] = '') or (ATask.Checks[tsCriteria] = nil)) then
    raise ETaskError.CreateProblem(tpNeedsSpec, ATask.Id, '',
      ATask.Id + ' needs a description and at least one acceptance criterion first');

  if (Target = WorkStatus) or (Target = ReviewStatus) or (Target = FinishedStatus) then
  begin
    var Waits := OpenDependencies(ATask);
    if Waits <> nil then
      raise ETaskError.CreateProblem(tpWaits, ATask.Id, string.Join(', ', Waits),
        Format('%s waits for %s', [ATask.Id, string.Join(', ', Waits)]));
  end;
  if (Target = ReviewStatus) or (Target = FinishedStatus) then
  begin
    var Open := ATask.OpenChecks;
    if Open <> nil then
      raise ETaskError.CreateProblem(tpOpenChecks, ATask.Id, string.Join('; ', Open),
        Format('%s has open checks: %s', [ATask.Id, string.Join('; ', Open)]));
  end;
end;

procedure TTaskStore.Archive(ATask: TTask);
begin
  var Needing: TArray<string> := nil;
  for var Task in FTasks do
    for var Id in Task.Dependencies do
      if (Task <> ATask) and (Find(Id) = ATask) then
        Needing := Needing + [Task.Id];
  if Needing <> nil then
    raise ETaskError.CreateProblem(tpNeededByOthers, ATask.Id, string.Join(', ', Needing),
      Format('%s is needed by %s', [ATask.Id, string.Join(', ', Needing)]));
  var WasStale := IsStale;
  ForceDirectories(FFolder + '\archive\tasks');
  TFile.Move(ATask.FileName, TPath.Combine(FFolder + '\archive\tasks', ExtractFileName(ATask.FileName)));
  FTasks.Remove(ATask);
  if not WasStale then
    FSignature := ReadSignature;
end;

function TTaskStore.WaitsForAPerson(ATask: TTask): Boolean;
begin
  var Status := ATask.Status;
  Result := (Status <> '') and not SameText(Status, FinishedStatus)
    and (MatchText(Status, [DraftStatus, ReviewStatus]) or ATask.HasOpenQuestion);
end;

procedure TTaskStore.Reject(ATask: TTask; const AReason: string);
begin
  if ATask.Status <> ReviewStatus then
    raise ETaskError.CreateFmt('%s is not in review', [ATask.Id]);
  if Trim(AReason) = '' then
    raise ETaskError.Create('a rejection needs its reason');
  ATask.Append(tsNotes, 'Rejected: ' + Trim(AReason));
  Place(ATask, WorkStatus, 0);
end;

function TTaskStore.FindFeature(const AName: string): TFeature;
begin
  Result := nil;
  var Name := Trim(AName);
  if Name = '' then
    Exit;
  { an id goes before a title }
  var Number := if Name.StartsWith('m-', True) then Copy(Name, 3, MaxInt) else Name;
  for var Feature in FFeatures do
    if SameText(Feature.Id, Name) or ((StrToIntDef(Number, -1) >= 0) and (StrToInt(Number) = IdNumber(Feature.Id))) then
      Exit(Feature);
  for var Feature in FFeatures do
    if SameText(Trim(Feature.Title), Name) then
      Exit(Feature);
end;

function TTaskStore.NeedFeature(const AName: string): TFeature;
begin
  Result := FindFeature(AName);
  if Result <> nil then
    Exit;
  var Names: TArray<string> := nil;
  for var Feature in FFeatures do
    Names := Names + [Feature.Id + ' ' + Feature.Title];
  raise ETaskError.CreateProblem(tpUnknownFeature, '', AName, Format('no feature %s: the project has %s', [AName,
    if Names = nil then 'none' else string.Join(', ', Names)]));
end;

procedure TTaskStore.CheckFeatureTitle(AFeature: TFeature; const ATitle: string);
begin
  if Trim(ATitle) = '' then
    raise ETaskError.CreateProblem(tpNeedsTitle, '', '', 'a feature needs a title');
  var Twin := FindFeature(ATitle);
  if (Twin <> nil) and (Twin <> AFeature) then
    raise ETaskError.CreateProblem(tpFeatureThere, '', Trim(ATitle), Format('%s already goes by %s', [Twin.Id, Trim(ATitle)]));
end;

function TTaskStore.AddFeature(const ATitle, ADescription: string): TFeature;
begin
  CheckFeatureTitle(nil, ATitle);
  var Number := HighestNumber('m', ['milestones', 'archive\milestones']);
  for var Feature in FFeatures do
    Number := Max(Number, IdNumber(Feature.Id));
  Result := TFeature.Create('', string.Join(#10, ['---', 'id: m-' + (Number + 1).ToString, 'title: ' + YamlText(ATitle), '---',
    '', '## Description', '', '']));
  Result.LoadedText := '';
  Result.Description := ADescription;
  Result.FileName := FileNameFor(Result);
  FFeatures.Add(Result);
end;

procedure TTaskStore.RenameFeature(AFeature: TFeature; const ATitle: string);
begin
  CheckFeatureTitle(AFeature, ATitle);
  { tasks another tool wrote with the title instead of the id would lose it }
  var Old := AFeature.Title;
  if Old = Trim(ATitle) then
    Exit;
  for var Task in FTasks do
    if SameText(Trim(Task.Milestone), Trim(Old)) then
    begin
      Task.Milestone := AFeature.Id;
      Save(Task);
    end;
  AFeature.Title := ATitle;
end;

procedure TTaskStore.ArchiveFeature(AFeature: TFeature);
begin
  var Open: TArray<string> := nil;
  for var Task in FTasks do
    if (FindFeature(Task.Milestone) = AFeature) and not SameText(Task.Status, FinishedStatus) then
      Open := Open + [Task.Id];
  if Open <> nil then
    raise ETaskError.CreateProblem(tpFeatureInUse, AFeature.Id, string.Join(', ', Open),
      Format('%s has unfinished tasks: %s', [AFeature.Id, string.Join(', ', Open)]));
  var WasStale := IsStale;
  ForceDirectories(FFolder + '\archive\milestones');
  TFile.Move(AFeature.FileName, TPath.Combine(FFolder + '\archive\milestones', ExtractFileName(AFeature.FileName)));
  FFeatures.Remove(AFeature);
  if not WasStale then
    FSignature := ReadSignature;
end;

procedure TTaskStore.SetFeature(ATask: TTask; const AName: string);
begin
  ATask.Milestone := if Trim(AName) = '' then '' else NeedFeature(AName).Id;
end;

function TTaskStore.FeatureKey(ATask: TTask): string;
begin
  var Feature := FindFeature(ATask.Milestone);
  Result := if Feature <> nil then Feature.Id else Trim(ATask.Milestone);
end;

function TTaskStore.Progress: TArray<TFeatureProgress>;
var
  Found: TArray<TFeatureProgress>;

  function PlaceOf(const AKey, ATitle: string; AFeature: TFeature): Integer;
  begin
    for var I := 0 to High(Found) do
      if SameText(Found[I].Key, AKey) then
        Exit(I);
    var New := Default(TFeatureProgress);
    New.Key := AKey;
    New.Title := ATitle;
    New.Feature := AFeature;
    Found := Found + [New];
    Result := High(Found);
  end;

begin
  Found := nil;
  for var Feature in FFeatures do
    PlaceOf(Feature.Id, Feature.Title, Feature);
  var Loose := Default(TFeatureProgress);
  for var Task in FTasks do
  begin
    var Key := FeatureKey(Task);
    { one of a feature put away is history }
    if MatchText(Key, FArchived) then
      Continue;
    var Count := if Key = '' then Loose else Found[PlaceOf(Key, Key, nil)];
    if SameText(Task.Status, DraftStatus) then
      Inc(Count.Drafts)
    else
    begin
      Inc(Count.All);
      if SameText(Task.Status, FinishedStatus) then
        Inc(Count.Done)
      else if SameText(Task.Status, ReviewStatus) then
        Inc(Count.InReview);
    end;
    if Key = '' then
      Loose := Count
    else
      Found[PlaceOf(Key, Key, nil)] := Count;
  end;
  for var Name in FCompleted do
  begin
    var Feature := FindFeature(Name);
    if (Feature = nil) and (Trim(Name) <> '') then
      Continue;
    if Feature = nil then
    begin
      Inc(Loose.All);
      Inc(Loose.Done);
    end
    else
    begin
      var At := PlaceOf(Feature.Id, Feature.Title, Feature);
      Inc(Found[At].All);
      Inc(Found[At].Done);
    end;
  end;
  if Loose.All + Loose.Drafts > 0 then
    Found := Found + [Loose];
  Result := Found;
end;

function TTaskStore.OpenDependencies(ATask: TTask): TArray<string>;
begin
  Result := nil;
  for var Id in ATask.Dependencies do
    if not IsFinishedId(Id) then
      Result := Result + [Id];
end;

procedure TTaskStore.SetDependencies(ATask: TTask; const AIds: TArray<string>);

  { AFrom needs ATask, itself or through others }
  function LeadsBack(AFrom: TTask; ASeen: TList<TTask>): Boolean;
  begin
    if AFrom = ATask then
      Exit(True);
    Result := False;
    if ASeen.Contains(AFrom) then
      Exit;
    ASeen.Add(AFrom);
    for var Id in AFrom.Dependencies do
    begin
      var Next := Find(Id);
      if (Next <> nil) and LeadsBack(Next, ASeen) then
        Exit(True);
    end;
  end;

begin
  var Ids: TArray<string> := nil;
  for var Wanted in AIds do
  begin
    if Trim(Wanted) = '' then
      Continue;
    var Task := Find(Wanted);
    if Task = nil then
    begin
      { one put away already is fine }
      if not IsFinishedId(Wanted) then
        Need(Wanted);
      Ids := Ids + [UpperCase(Trim(Wanted))];
      Continue;
    end;
    var Seen := autofree TList<TTask>.Create;
    if LeadsBack(Task, Seen) then
      raise ETaskError.CreateProblem(tpCircle, ATask.Id, Task.Id,
        Format('%s cannot depend on %s: that one depends on it', [ATask.Id, Task.Id]));
    if not MatchText(Task.Id, Ids) then
      Ids := Ids + [Task.Id];
  end;
  ATask.Dependencies := Ids;
end;

function TTaskStore.InStatus(const AStatus: string): TArray<TTask>;
begin
  Result := nil;
  for var Task in FTasks do
    if SameText(Task.Status, AStatus) then
    begin
      var At := Length(Result);
      { those without a place are last, by number }
      var Own := if Task.Ordinal = 0 then MaxDouble else Task.Ordinal;
      while At > 0 do
      begin
        var Other := if Result[At - 1].Ordinal = 0 then MaxDouble else Result[At - 1].Ordinal;
        if (Other < Own) or ((Other = Own) and (IdNumber(Result[At - 1].Id) <= IdNumber(Task.Id))) then
          Break;
        Dec(At);
      end;
      Insert(Task, Result, At);
    end;
end;

procedure TTaskStore.Place(ATask: TTask; const AStatus: string; AIndex: Integer);
begin
  var Status := StatusNamed(AStatus);
  var Others: TArray<TTask> := nil;
  for var Task in InStatus(Status) do
    if Task <> ATask then
      Others := Others + [Task];
  var At := if (AIndex < 0) or (AIndex > Length(Others)) then Length(Others) else AIndex;

  ATask.SetStatus(Status, Status = FinishedStatus);
  var Lower := if At = 0 then 0 else Others[At - 1].Ordinal;
  var Upper := if At = Length(Others) then Lower + 2 * OrdinalStep else Others[At].Ordinal;
  var Middle := (Lower + Upper) / 2;
  { a neighbor without a number, or no room between the two: all of them numbered again }
  if ((At > 0) and (Lower = 0)) or (Middle <= Lower) or (Middle >= Upper) then
  begin
    Insert(ATask, Others, At);
    for var I := 0 to High(Others) do
      Others[I].Ordinal := (I + 1) * OrdinalStep;
    for var Task in Others do
      Save(Task);
  end
  else
  begin
    ATask.Ordinal := Middle;
    Save(ATask);
  end;
end;
{$ENDREGION}

end.
