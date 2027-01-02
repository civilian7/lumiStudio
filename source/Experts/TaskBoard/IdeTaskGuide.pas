unit IdeTaskGuide;

{ The working order with the task board, for an AI agent, as a block of the project's AGENTS.md. No UI. }

interface

{$REGION 'uses'}
uses
  IdeTaskFiles;
{$ENDREGION}

{ Writes the block into AGENTS.md of the store's project: a file without one gets it at its end, an older one is replaced,
  and a missing file is made. The rest of the file stays as it is. False: the block is there already, nothing written. Raises ETaskError
  when the file is not UTF-8 or has only one of the block's two marker lines. }
function PutAgentGuide(AStore: TTaskStore): Boolean;
{ The block without its marker lines. }
function AgentGuide(AStore: TTaskStore): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.IOUtils, System.AtomicFile;
{$ENDREGION}

const
  BeginLine = '<!-- LUMI TASK BOARD BEGIN -->';
  EndLine = '<!-- LUMI TASK BOARD END -->';

function AgentGuide(AStore: TTaskStore): string;
begin
  Result := string.Join(#10, [
    '## Task board',
    '',
    'The goal, the features and the tasks of this project are files in `backlog\`. A person sees them in lumiStudio (Project >',
    'Task Board). With the IDE open, work on them with `lumi ide call <command> name=value ...`, or the `call` tool of `lumi mcp`:',
    '',
    '1. `tasks.overview` - the goal, how far each feature is, what waits for a person.',
    '2. `tasks.list ready=true` - what can be begun, the most urgent first. Read one whole with `tasks.get id=3`.',
    '3. `tasks.update id=3 status="' + AStore.WorkStatus + '" plan="..."` - before the code.',
    '4. `tasks.update id=3 check=1 evidence="..."` - each criterion as it is met, with the test, the file or the picture that shows it.',
    '5. `tasks.finish id=3 summary="..."` - verifies the project and hands the task to a person, who approves it or sends it back with a note.',
    '',
    '- What only the user can decide: `tasks.ask id=3 question="..."`, with the choices and what you would do. Go on with another',
    '  task meanwhile; `inProgress` of `tasks.overview` shows when it is answered (`openQuestion` false), `tasks.get` the answer.',
    '- Work on what is ready, not on drafts: a person decides what is done. Propose work with `tasks.create` (`feature`,',
    '  `description`, `criteria` that can be checked); it becomes a draft.',
    '- A feature is what a user can do with the program, not a layer of the code. Add one with `tasks.addFeature`.',
    '- Write the goal (`tasks.setGoal`) only from what the user said.',
    '- Do not set a status in the files by hand.']);
end;

function PutAgentGuide(AStore: TTaskStore): Boolean;
begin
  var FileName := TPath.Combine(AStore.Root, 'AGENTS.md');
  var Before := '';
  if FileExists(FileName) then
  begin
    var Bytes := TFile.ReadAllBytes(FileName);
    Before := TEncoding.UTF8.GetString(Bytes);
    var Again := TEncoding.UTF8.GetBytes(Before);
    if (Length(Again) <> Length(Bytes)) or ((Bytes <> nil) and not CompareMem(@Again[0], @Bytes[0], Length(Bytes))) then
      raise ETaskError.CreateFmt('%s is not UTF-8: save it as UTF-8 first', [FileName]);
  end;

  var LineEnd := if Before.Contains(#10) and not Before.Contains(#13#10) then #10 else #13#10;
  var First := -1;
  var Last := -1;
  var All := if Before = '' then nil else Before.Replace(#13#10, #10).Split([#10]);
  for var I := 0 to High(All) do
    if Trim(All[I]) = BeginLine then
      First := I
    else if Trim(All[I]) = EndLine then
      Last := I;
  if (First < 0) <> (Last < 0) then
    raise ETaskError.CreateFmt('%s has only one of the lines %s and %s', [FileName, BeginLine, EndLine]);
  if Last < First then
    raise ETaskError.CreateFmt('%s has the line %s before %s', [FileName, EndLine, BeginLine]);

  var Block: TArray<string> := [BeginLine] + AgentGuide(AStore).Split([#10]) + [EndLine];
  var After: TArray<string>;
  if First >= 0 then
    After := Copy(All, 0, First) + Block + Copy(All, Last + 1)
  else
  begin
    while (All <> nil) and (Trim(All[High(All)]) = '') do
      SetLength(All, High(All));
    if All <> nil then
      All := All + [''];
    After := All + Block + [''];
  end;
  var Text := string.Join(LineEnd, After);
  Result := Text <> Before;
  if Result then
    TAtomicFile.WriteAllText(FileName, Text);
end;

end.
