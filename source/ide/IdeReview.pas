unit IdeReview;

{ Review Changes: a baseline of the project's files, what differs from it now, and the way back. With git the baseline
  is a tree written through an index of the IDE's own (the user's index and working tree are not touched, .gitignore is
  followed); without git it is the files open when it was taken. A revert goes through the file's editor as one step to
  undo and is saved only when the editor had no changes of its own. The tab is IdeReviewView. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections, Vcl.WinForms;
{$ENDREGION}

type
  TReviewChange = (rcModified, rcAdded, rcDeleted, rcRenamed);

  { a file that differs from the baseline }
  TReviewFile = record
    Path: string;
    { a renamed file's name at the baseline (else '') }
    OldPath: string;
    Change: TReviewChange;
    { lines; 0 for a binary file }
    Added, Removed: Integer;
    Binary: Boolean;
  end;

  { a file's text as an editor reads it: its lines, whether the last one ends with a line break, its encoding }
  TReviewText = record
    Lines: TArray<string>;
    TrailingBreak: Boolean;
    Encoding: TEncoding;
    { what each line ends with (#13#10, #10, #13); nil: not known }
    Breaks: TArray<string>;
    { the lines with line breaks between (no break after the last) }
    function Joined: string;
  end;

  TIdeReview = class
  private
    FRoot: string;
    FTree: string;
    { without git: the files open when the baseline was taken, their bytes (the key the path in lower case) }
    FKept: TDictionary<string, TBytes>;
    FKeptNames: TList<string>;
    function IndexFile(const AName: string): string;
    function WriteTree(const AIndexFile: string): string;
    { the editor's or the design's text; False: the file is not open in the IDE }
    function OpenText(const APath: string; out AText: TReviewText): Boolean;
    function ModifiedFiles: TArray<string>;
    procedure Recycle(const APath: string);
    procedure WriteNew(const APath: string; const ABytes: TBytes);
    procedure Apply(const APath: string; const ALines: TArray<string>; const AWhole: TReviewText; AIsWhole: Boolean;
      const ABytes: TBytes = nil);
    { ABytes: what the file is to hold when its design had no changes of its own; nil: ALines in the file's own encoding
      and line breaks }
    procedure ApplyForm(const APath: string; const ALines: TArray<string>; const ABytes: TBytes);
    { a checkout writes the baseline's file as it is stored: its line breaks are the file's own, not git's }
    function KeepsBreaks(const APath: string; const ABytes: TBytes): Boolean;
    procedure Reverted(const APath: string; ASaved: Boolean);
  public
    { the IDE's main window (a TIdeShell) }
    ShellForm: Vcl.WinForms.TWinForm;
    { the project folder the baseline was taken in ('': none taken) }
    Folder: string;
    TakenAt: TDateTime;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    { the files as they are now are the baseline. Raises when there is no project folder or git fails }
    procedure TakeBaseline;
    { TakeBaseline for a caller that goes on either way: a failure is written to the log }
    procedure TryTakeBaseline;
    { a baseline of the folder that is open now }
    function HasBaseline: Boolean;
    { the baseline is a git tree (else only the files open then) }
    function UsesGit: Boolean;
    { what differs from the baseline now, unsaved changes in the IDE included; nil without a baseline }
    function Files: TArray<TReviewFile>;
    { False: the baseline has no such file }
    function BaselineBytes(const APath: string; out ABytes: TBytes): Boolean;
    function BaselineText(const AFile: TReviewFile): TReviewText;
    { the file's text as the IDE has it (editor, form text or design, saved or not), else the file's on disk; no lines
      when there is none }
    function CurrentText(const APath: string): TReviewText;
    { why the file cannot be reverted now ('': it can): its editor has unsaved changes and the file on disk changed
      too, or it is read only }
    function Blocked(const APath: string): string;
    { ACount lines from AStart (0-based) of CurrentText replaced by ALines. Raises when Blocked }
    procedure RevertLines(const APath: string; AStart, ACount: Integer; const ALines: TArray<string>);
    { the whole file as at the baseline; a file added since goes to the Recycle Bin. Raises when Blocked }
    procedure RevertFile(const AFile: TReviewFile);
  end;

{ whether ABytes are not a text (a zero byte and no UTF-16 mark) }
function IsBinaryContent(const ABytes: TBytes): Boolean;
{ ABytes read as an editor reads a file }
function ReviewTextOf(const ABytes: TBytes): TReviewText;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Process, System.AtomicFile, System.Lang, Winapi.Windows, Winapi.ShellAPI, Vcl.TextEditor.Lines,
  Vcl.TextEditor.Types, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.Diff, IdeGit, IdeFileSync, IdeFormDesigner, IdeTypes, IdeStrings, IdeShell;
{$ENDREGION}

type
  TIdeReviewShell = class helper for TIdeReview
    function Shell: TIdeShell; inline;
  end;

function TIdeReviewShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

function IsBinaryContent(const ABytes: TBytes): Boolean;
begin
  if (Length(ABytes) >= 2) and ((ABytes[0] = $FF) and (ABytes[1] = $FE) or (ABytes[0] = $FE) and (ABytes[1] = $FF)) then
    Exit(False);
  for var Index := 0 to High(ABytes) do
    if ABytes[Index] = 0 then
      Exit(True);
  Result := False;
end;

function LinesText(ALines: TTextEditorLines): TReviewText;
begin
  SetLength(Result.Lines, ALines.Count);
  SetLength(Result.Breaks, ALines.Count);
  for var Index := 0 to ALines.Count - 1 do
  begin
    Result.Lines[Index] := ALines[Index];
    Result.Breaks[Index] := ALines.GetLineBreak(Index);
  end;
  Result.TrailingBreak := ALines.TrailingLineBreak;
  Result.Encoding := ALines.Encoding;
end;

function ReviewTextOf(const ABytes: TBytes): TReviewText;
begin
  var Lines := autofree TTextEditorLines.Create(nil);
  var Stream := autofree TBytesStream.Create(ABytes);
  { a new TTextEditorLines has no read buffer: reading with none never ends }
  Lines.BufferSize := Length(ABytes) + 1;
  Lines.LoadFromStream(Stream);
  Result := LinesText(Lines);
end;

function TReviewText.Joined: string;
begin
  Result := string.Join(sLineBreak, Lines);
end;

function IsFormFile(const APath: string): Boolean;
begin
  Result := SameText(ExtractFileExt(APath), '.form');
end;

function SameLines(const A, B: TArray<string>): Boolean;
begin
  if Length(A) <> Length(B) then
    Exit(False);
  for var Index := 0 to High(A) do
    if A[Index] <> B[Index] then
      Exit(False);
  Result := True;
end;

{ a text's lines as an editor has them: an empty last one after a break at its end }
function SplitText(const AText: string): TArray<string>;
begin
  Result := AText.Replace(#13#10, #10).Split([#10]);
  if AText.EndsWith(#10) and ((Length(Result) = 0) or (Result[High(Result)] <> '')) then
    Result := Result + [''];
end;

{ without the empty line after the last break: not a line to count }
function CountedLines(const ALines: TArray<string>): TArray<string>;
begin
  Result := ALines;
  if (Length(Result) > 0) and (Result[High(Result)] = '') then
    SetLength(Result, Length(Result) - 1);
end;

constructor TIdeReview.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  FKept := TDictionary<string, TBytes>.Create;
  FKeptNames := TList<string>.Create;
end;

destructor TIdeReview.Destroy;
begin
  if FTree <> '' then
  begin
    System.SysUtils.DeleteFile(IndexFile('baseline'));
    System.SysUtils.DeleteFile(IndexFile('now'));
  end;
  FKept.Free;
  FKeptNames.Free;
  inherited;
end;

function TIdeReview.IndexFile(const AName: string): string;
begin
  var Place := ExtractFilePath(Shell.RecentFile) + 'review';
  ForceDirectories(Place);
  Result := Place + '\' + AName + '-' + IntToStr(GetCurrentProcessId) + '.index';
end;

function TIdeReview.WriteTree(const AIndexFile: string): string;
begin
  { a file git cannot read is left out rather than the whole baseline }
  GitWithIndex(FRoot, AIndexFile, ['add', '-A', '--ignore-errors']);
  var Ran := GitWithIndex(FRoot, AIndexFile, ['write-tree']);
  if Ran.SpawnFailed or (Ran.ExitCode <> 0) then
    raise Exception.Create('git write-tree: ' + Trim(TEncoding.UTF8.GetString(Ran.StdErr)) + Ran.SpawnError);
  Result := Trim(TEncoding.UTF8.GetString(Ran.StdOut));
end;

procedure TIdeReview.TakeBaseline;
begin
  if Shell.FFolder = '' then
    raise Exception.Create(SRes(@SReviewNoFolder));
  Folder := '';
  FTree := '';
  FRoot := '';
  FKept.Clear;
  FKeptNames.Clear;
  var Ran := GitWithIndex(Shell.FFolder, '', ['rev-parse', '--show-toplevel']);
  var InGit := not Ran.SpawnFailed and (Ran.ExitCode = 0);
  { a project folder the repository around it ignores: git sees none of its files }
  if InGit then
  begin
    var Ignored := GitWithIndex(Shell.FFolder, '', ['check-ignore', '-q', '.']);
    InGit := Ignored.SpawnFailed or (Ignored.ExitCode <> 0);
  end;
  if InGit then
  begin
    var Top := Trim(TEncoding.UTF8.GetString(Ran.StdOut));
    FRoot := IncludeTrailingPathDelimiter(Top.Replace('/', '\'));
    var Index := IndexFile('baseline');
    System.SysUtils.DeleteFile(Index);
    { a copy of the user's index (its time kept): only the changed files are read again }
    Ran := GitWithIndex(Shell.FFolder, '', ['rev-parse', '--git-path', 'index']);
    var Theirs := Trim(TEncoding.UTF8.GetString(Ran.StdOut)).Replace('/', '\');
    if (Theirs <> '') and not TPath.IsPathRooted(Theirs) then
      Theirs := IncludeTrailingPathDelimiter(Shell.FFolder) + Theirs;
    if FileExists(Theirs) then
      TFile.Copy(Theirs, Index, True);
    FTree := WriteTree(Index);
  end
  else
  begin
    var Open: TArray<string> := nil;
    for var Index := 0 to Shell.Tabs.PageCount - 1 do
      if Assigned(Shell.EditorOnPage(Shell.Tabs.Pages[Index])) then
        Open := Open + [Shell.Tabs.Pages[Index].Hint];
    for var Design in Shell.FormDesigner.Designs do
      Open := Open + [Design.FileName];
    for var Name in Open do
      if (Name <> '') and FileExists(Name) and not FKept.ContainsKey(LowerCase(ExpandFileName(Name))) then
      begin
        FKept.Add(LowerCase(ExpandFileName(Name)), TFile.ReadAllBytes(Name));
        FKeptNames.Add(ExpandFileName(Name));
      end;
  end;
  Folder := Shell.FFolder;
  TakenAt := Now;
end;

procedure TIdeReview.TryTakeBaseline;
begin
  try
    TakeBaseline;
  except
    on E: Exception do
      Shell.Log(SRes(@SReviewFailed, [E.Message]), okWarning);
  end;
end;

function TIdeReview.HasBaseline: Boolean;
begin
  Result := (Folder <> '') and SameText(Folder, Shell.FFolder);
end;

function TIdeReview.UsesGit: Boolean;
begin
  Result := FTree <> '';
end;

function TIdeReview.BaselineBytes(const APath: string; out ABytes: TBytes): Boolean;
begin
  ABytes := nil;
  var Full := ExpandFileName(APath);
  if not UsesGit then
    Exit(FKept.TryGetValue(LowerCase(Full), ABytes));
  if not Full.StartsWith(FRoot, True) then
    Exit(False);
  { as a checkout would write it (line ends, filters) }
  var Ran := GitWithIndex(FRoot, '', ['cat-file', '--filters', FTree + ':' + Copy(Full, Length(FRoot) + 1, MaxInt).Replace('\', '/')]);
  Result := not Ran.SpawnFailed and (Ran.ExitCode = 0);
  if Result then
    ABytes := Ran.StdOut;
end;

function TIdeReview.KeepsBreaks(const APath: string; const ABytes: TBytes): Boolean;
begin
  if not UsesGit then
    Exit(True);
  var Ran := GitWithIndex(FRoot, '', ['cat-file', 'blob', FTree + ':' + Copy(ExpandFileName(APath), Length(FRoot) + 1, MaxInt).
    Replace('\', '/')]);
  Result := not Ran.SpawnFailed and (Ran.ExitCode = 0) and (Length(Ran.StdOut) = Length(ABytes)) and
    ((Length(ABytes) = 0) or CompareMem(@Ran.StdOut[0], @ABytes[0], Length(ABytes)));
end;

function TIdeReview.BaselineText(const AFile: TReviewFile): TReviewText;
begin
  var Bytes: TBytes;
  if not BaselineBytes(if AFile.OldPath <> '' then AFile.OldPath else AFile.Path, Bytes) then
    Exit(Default(TReviewText));
  Result := ReviewTextOf(Bytes);
end;

function TIdeReview.OpenText(const APath: string; out AText: TReviewText): Boolean;
begin
  AText := Default(TReviewText);
  if IsFormFile(APath) then
  begin
    for var Design in Shell.FormDesigner.Designs do
      if SameText(Design.FileName, APath) then
      begin
        if Assigned(Design.TextEditor) then
          AText := LinesText(Design.TextEditor.Lines)
        else if Design.Modified then
        begin
          AText.Lines := SplitText(Shell.FormDesigner.FormText(Design))
        end
        else
          Exit(False);
        Exit(True);
      end;
  end;
  var Editor := Shell.EditorForFile(APath);
  Result := Assigned(Editor);
  if Result then
    AText := LinesText(Editor.Lines);
end;

function TIdeReview.CurrentText(const APath: string): TReviewText;
begin
  if Blocked(APath) = '' then
  begin
    if OpenText(APath, Result) then
      Exit;
  end;
  { not open, or the editor holds something else than the file: what is on disk is what was changed outside }
  Result := Default(TReviewText);
  if FileExists(APath) then
    Result := ReviewTextOf(TFile.ReadAllBytes(APath));
end;

function TIdeReview.Blocked(const APath: string): string;
begin
  Result := '';
  if IsFormFile(APath) then
  begin
    for var Design in Shell.FormDesigner.Designs do
      if SameText(Design.FileName, APath) and Design.Modified and
        (Design.Conflict or not SameStamp(Design.Stamp, StampOf(APath))) then
        Exit(SRes(@SReviewBlocked, [ExtractFileName(APath)]));
    Exit;
  end;
  var Editor := Shell.EditorForFile(APath);
  if Editor = nil then
    Exit;
  if Editor.ReadOnly then
    Exit(SRes(@SReviewReadOnly, [ExtractFileName(APath)]));
  if Editor.Modified and Shell.FileSync.DiskDiffers(Editor, APath) then
    Result := SRes(@SReviewBlocked, [ExtractFileName(APath)]);
end;

{ the open files with unsaved changes }
function TIdeReview.ModifiedFiles: TArray<string>;
begin
  Result := nil;
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
  begin
    var Editor := Shell.EditorOnPage(Shell.Tabs.Pages[Index]);
    if Assigned(Editor) and Editor.Modified and (Shell.Tabs.Pages[Index].Hint <> '') then
      Result := Result + [ExpandFileName(Shell.Tabs.Pages[Index].Hint)];
  end;
  for var Design in Shell.FormDesigner.Designs do
    if Design.Modified then
      Result := Result + [ExpandFileName(Design.FileName)];
end;

function TIdeReview.Files: TArray<TReviewFile>;

  procedure Add(const APath, AOldPath: string; AChange: TReviewChange);
  begin
    var Item := Default(TReviewFile);
    Item.Path := APath;
    Item.OldPath := AOldPath;
    Item.Change := AChange;
    Result := Result + [Item];
  end;

begin
  Result := nil;
  if not HasBaseline then
    Exit;
  Shell.FileSync.CheckFiles;
  Shell.FormDesigner.CheckFormFiles;
  Shell.FileSync.Notify;

  if UsesGit then
  begin
    var Index := IndexFile('now');
    System.SysUtils.DeleteFile(Index);
    if FileExists(IndexFile('baseline')) then
      TFile.Copy(IndexFile('baseline'), Index, True);
    var Tree := WriteTree(Index);
    var Ran := GitWithIndex(FRoot, '', ['diff-tree', '-r', '-z', '-M', '--name-status', FTree, Tree]);
    if Ran.SpawnFailed or (Ran.ExitCode <> 0) then
      raise Exception.Create('git diff-tree: ' + Trim(TEncoding.UTF8.GetString(Ran.StdErr)) + Ran.SpawnError);
    var Parts := TEncoding.UTF8.GetString(Ran.StdOut).Split([#0]);
    var At := 0;
    while (At < High(Parts)) and (Parts[At] <> '') do
    begin
      var State := Parts[At];
      var Path := FRoot + Parts[At + 1].Replace('/', '\');
      Inc(At, 2);
      case State[1] of
        'A': Add(Path, '', rcAdded);
        'D': Add(Path, '', rcDeleted);
        'R':
          begin
            Add(FRoot + Parts[At].Replace('/', '\'), Path, rcRenamed);
            Inc(At);
          end;
      else
        Add(Path, '', rcModified);
      end;
    end;
  end
  else
    for var Name in FKeptNames do
      if not FileExists(Name) then
        Add(Name, '', rcDeleted)
      else
      begin
        var Kept := FKept[LowerCase(Name)];
        var Disk := TFile.ReadAllBytes(Name);
        if (Length(Disk) <> Length(Kept)) or
          (Length(Disk) > 0) and not CompareMem(@Disk[0], @Kept[0], Length(Disk)) then
          Add(Name, '', rcModified);
      end;

  { changed only in the IDE, not saved yet }
  for var Name in ModifiedFiles do
  begin
    var Listed := False;
    for var Item in Result do
      Listed := Listed or SameText(Item.Path, Name);
    var Bytes: TBytes;
    var Current: TReviewText;
    if not Listed and BaselineBytes(Name, Bytes) and OpenText(Name, Current) and
      not SameLines(Current.Lines, ReviewTextOf(Bytes).Lines) then
      Add(Name, '', rcModified);
  end;

  for var Index := 0 to High(Result) do
  begin
    var Old: TBytes := nil;
    var New: TBytes := nil;
    if Result[Index].Change <> rcAdded then
      BaselineBytes(if Result[Index].OldPath <> '' then Result[Index].OldPath else Result[Index].Path, Old);
    if FileExists(Result[Index].Path) then
      New := TFile.ReadAllBytes(Result[Index].Path);
    Result[Index].Binary := IsBinaryContent(Old) or IsBinaryContent(New);
    if Result[Index].Binary then
      Continue;
    var Hunks: Integer;
    var Diff := UnifiedDiff(CountedLines(ReviewTextOf(Old).Lines), CountedLines(CurrentText(Result[Index].Path).Lines),
      'a', 'b', 0, Hunks);
    var InHunk := False;
    for var Line in Diff.Split([#10]) do
      if Line.StartsWith('@@') then
        InHunk := True
      else if InHunk and Line.StartsWith('+') then
        Inc(Result[Index].Added)
      else if InHunk and Line.StartsWith('-') then
        Inc(Result[Index].Removed);
  end;
end;

procedure TIdeReview.Reverted(const APath: string; ASaved: Boolean);
begin
  Shell.Log(SRes(if ASaved then @SReviewReverted else @SReviewNotSaved, [ExtractFileName(APath)]));
  if ASaved then
  begin
    EmitEvent('module.saved', ['path', APath]);
    Shell.FormDesigner.FileSaved(APath);
    Shell.Git.GitRefresh;
  end;
end;

{ each line of ALines ending as ABreaks says: a file whose line breaks alone were changed is the same text }
procedure TakeBreaks(ALines: TTextEditorLines; const ABreaks: TArray<string>);
begin
  for var Index := 0 to High(ABreaks) do
  begin
    if ALines.GetLineBreak(Index) = ABreaks[Index] then
      Continue;
    if ABreaks[Index].Contains(#13) then
      ALines.IncludeFlag(Index, sfLineBreakCR)
    else
      ALines.ExcludeFlag(Index, sfLineBreakCR);
    if ABreaks[Index].Contains(#10) then
      ALines.IncludeFlag(Index, sfLineBreakLF)
    else
      ALines.ExcludeFlag(Index, sfLineBreakLF);
  end;
end;

{ the lines put into the file's editor as one step to undo (the file opened for it when it is not) }
procedure TIdeReview.Apply(const APath: string; const ALines: TArray<string>; const AWhole: TReviewText;
  AIsWhole: Boolean; const ABytes: TBytes);
begin
  if IsFormFile(APath) then
  begin
    ApplyForm(APath, ALines, ABytes);
    Exit;
  end;
  var Editor := Shell.EditorForFile(APath);
  var Opened := Editor = nil;
  if Opened then
    Editor := Shell.OpenFile(APath);
  if Editor = nil then
    raise Exception.Create(SRes(@SReviewReadOnly, [ExtractFileName(APath)]));
  { opened just now: nothing of the user's is in it }
  var Clean := Opened or not Editor.Modified;
  if AIsWhole then
  begin
    Editor.Lines.TrailingLineBreak := AWhole.TrailingBreak;
    Editor.Lines.Encoding := AWhole.Encoding;
  end;
  var Text := string.Join(sLineBreak, ALines);
  if Editor.Lines.TrailingLineBreak and (Length(ALines) > 0) then
    Text := Text + sLineBreak;
  ReplaceEditorText(Editor, Text);
  if AIsWhole and (Length(AWhole.Breaks) = Editor.Lines.Count) then
    TakeBreaks(Editor.Lines, AWhole.Breaks);
  Editor.Modified := True;
  Shell.EditorChanged(Editor);
  if Clean then
    Shell.SaveEditorFile(Editor, APath);
  Reverted(APath, Clean);
end;

{ a form's text view is the editor the change goes into: the design is made from it again (Alt+F12) }
procedure TIdeReview.ApplyForm(const APath: string; const ALines: TArray<string>; const ABytes: TBytes);
begin
  var Design := Shell.FormDesigner.OpenDesign(APath);
  var Clean := not Design.Modified;
  if Design.TextEditor = nil then
    Shell.FormDesigner.ShowAsText(Design,
      if Clean then TFile.ReadAllText(APath, TEncoding.UTF8) else Shell.FormDesigner.FormText(Design))
  else
  begin
    Design.TextEditor.Visible := True;
    Design.TextEditor.BringToFront;
  end;
  ReplaceEditorText(Design.TextEditor, string.Join(sLineBreak, ALines));
  Design.Modified := True;
  if Clean then
  begin
    Shell.FormDesigner.SaveDesign(Design);
    { saving keeps the encoding and the line breaks the file has now }
    if Length(ABytes) > 0 then
    begin
      TAtomicFile.WriteAllBytes(APath, ABytes);
      Design.Stamp := StampOf(APath);
    end;
  end;
  Reverted(APath, Clean);
end;

procedure TIdeReview.RevertLines(const APath: string; AStart, ACount: Integer; const ALines: TArray<string>);
begin
  Shell.FileSync.CheckFiles;
  Shell.FormDesigner.CheckFormFiles;
  var Why := Blocked(APath);
  if Why <> '' then
    raise Exception.Create(Why);
  var Current := CurrentText(APath).Lines;
  if (AStart < 0) or (ACount < 0) or (AStart + ACount > Length(Current)) then
    raise Exception.Create(SRes(@SReviewChanged));
  Apply(APath, Copy(Current, 0, AStart) + ALines + Copy(Current, AStart + ACount, Length(Current)),
    Default(TReviewText), False);
end;

procedure TIdeReview.Recycle(const APath: string);
begin
  var From := APath + #0#0;
  var Operation := Default(SHFILEOPSTRUCTW);
  Operation.hwnd := Shell.Handle;
  Operation.wFunc := FO_DELETE;
  Operation.pFrom := PWideChar(From);
  Operation.fFlags := FOF_ALLOWUNDO or FOF_NOCONFIRMATION or FOF_SILENT;
  if (SHFileOperationW(Operation) <> 0) or FileExists(APath) then
    raise Exception.Create(SRes(@SReviewNotDeleted, [ExtractFileName(APath)]));
end;

{ a file that is not there now, written as it was }
procedure TIdeReview.WriteNew(const APath: string; const ABytes: TBytes);
begin
  ForceDirectories(ExtractFilePath(APath));
  TFile.WriteAllBytes(APath, ABytes);
end;

procedure TIdeReview.RevertFile(const AFile: TReviewFile);
begin
  Shell.FileSync.CheckFiles;
  Shell.FormDesigner.CheckFormFiles;
  var Why := Blocked(AFile.Path);
  if Why <> '' then
    raise Exception.Create(Why);

  var Bytes: TBytes := nil;
  var Before := if AFile.OldPath <> '' then AFile.OldPath else AFile.Path;
  if (AFile.Change <> rcAdded) and not BaselineBytes(Before, Bytes) then
    raise Exception.Create(SRes(@SReviewNotKept, [ExtractFileName(Before)]));

  if (AFile.Change = rcModified) and FileExists(AFile.Path) then
  begin
    if IsBinaryContent(Bytes) or IsBinaryContent(TFile.ReadAllBytes(AFile.Path)) then
    begin
      { the one there now is kept in the Recycle Bin }
      Recycle(AFile.Path);
      WriteNew(AFile.Path, Bytes);
      Reverted(AFile.Path, True);
    end
    else
    begin
      var Old := ReviewTextOf(Bytes);
      var Kept := Bytes;
      if not KeepsBreaks(AFile.Path, Bytes) then
      begin
        Old.Breaks := nil;
        Kept := nil;
      end;
      Apply(AFile.Path, Old.Lines, Old, True, Kept);
    end;
    Exit;
  end;

  { added, renamed: the file there now goes; renamed, deleted: the old one comes back }
  if AFile.Change in [rcAdded, rcRenamed] then
  begin
    var Editor := Shell.EditorForFile(AFile.Path);
    if Assigned(Editor) and Editor.Modified then
      raise Exception.Create(SRes(@SReviewUnsaved, [ExtractFileName(AFile.Path)]));
    for var Design in Shell.FormDesigner.Designs do
      if SameText(Design.FileName, AFile.Path) and Design.Modified then
        raise Exception.Create(SRes(@SReviewUnsaved, [ExtractFileName(AFile.Path)]));
  end;
  if AFile.Change <> rcAdded then
  begin
    if FileExists(Before) then
      raise Exception.Create(SRes(@SReviewChanged));
    WriteNew(Before, Bytes);
  end;
  if (AFile.Change in [rcAdded, rcRenamed]) and FileExists(AFile.Path) then
    Recycle(AFile.Path);
  Reverted(if AFile.Change = rcAdded then AFile.Path else Before, True);
  Shell.RefreshFileExplorerKeeping;
end;

end.
