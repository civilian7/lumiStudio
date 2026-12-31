unit IdeFileSync;

{ the open code files and their files on disk: a file another program (a git switch, an AI agent, another editor)
  wrote is read again, and what it wrote is not saved over without a question }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms, Vcl.TextEditor.CodeEditor;
{$ENDREGION}

type
  { a file's last write in UTC (0: no such file) and its size: the time alone counts in steps of some 15 ms }
  TFileStamp = record
    WriteTime, Size: Int64;
  end;

  { the file as the editor last read or wrote it; the editor owns it }
  TDiskState = class(TComponent)
  public
    FileName: string;
    { its last write and size (StampOf) }
    Stamp: TFileStamp;
    { its lines with #10 between, without the empty ones at its end }
    Text: string;
    { its editor has changes and the file changed too: said once, asked about when saving }
    Conflict: Boolean;
  end;

  TIdeFileSync = class
  public
    { the IDE's main window (a TIdeShell) }
    ShellForm: Vcl.WinForms.TWinForm;
    { the files read again, and those left alone, since the last notice }
    Reloaded, LeftAlone: TArray<string>;
    { the last notice's text }
    LastNotice: string;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { AEditor shows AFileName as it is on disk now: after it was read or written }
    procedure Settled(AEditor: TCodeEditor; const AFileName: string);
    { the IDE itself wrote AFileName (a form saved writes its unit too): no change from outside }
    procedure Written(const AFileName: string);
    { the open code files that changed on disk: read again (one step to undo), or left alone when the editor has
      changes of its own. From the status timer, and after git changed the files }
    procedure CheckFiles;
    { one notice for all of them (Options > Autorecover turns it off, so does the notice's link) }
    procedure Notify;
    { before AEditor is written to AFileName: the file has nothing another program wrote since, or the user says to
      write over it. False in an unattended run }
    function MaySave(AEditor: TCodeEditor; const AFileName: string): Boolean;
    { True when AFileName on disk holds neither what AEditor last read or wrote nor what it shows now: another
      program wrote it, and the editor's changes are not on it }
    function DiskDiffers(AEditor: TCodeEditor; const AFileName: string): Boolean;
    { the same for every changed editor and design: Abort when one may not be saved }
    procedure CheckSaveAll;
    { AFileName changed outside: written over? }
    function AskOverwrite(const AFileName: string): Boolean;
  end;

{ AFileName's stamp now }
function StampOf(const AFileName: string): TFileStamp;
function SameStamp(const AStamp, AOther: TFileStamp): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Math, System.Lang, Winapi.Windows, Vcl.Base.Forms, Vcl.Base.Dialogs, Vcl.Toast, Vcl.TextEditor.Lines, Vcl.TextEditor.Types,
  Vcl.TextEditor.Utils, IdeShell, IdeStrings;
{$ENDREGION}

type
  TIdeFileSyncShell = class helper for TIdeFileSync
    function Shell: TIdeShell; inline;
  end;

function TIdeFileSyncShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

function StampOf(const AFileName: string): TFileStamp;
begin
  Result := Default(TFileStamp);
  var Data: TWin32FileAttributeData;
  if not GetFileAttributesEx(PChar(AFileName), GetFileExInfoStandard, @Data) then
    Exit;
  Result.WriteTime := (Int64(Data.ftLastWriteTime.dwHighDateTime) shl 32) or Int64(Data.ftLastWriteTime.dwLowDateTime);
  Result.Size := (Int64(Data.nFileSizeHigh) shl 32) or Int64(Data.nFileSizeLow);
end;

function SameStamp(const AStamp, AOther: TFileStamp): Boolean;
begin
  Result := (AStamp.WriteTime = AOther.WriteTime) and (AStamp.Size = AOther.Size);
end;

function TextOf(ALines: TTextEditorLines): string;
begin
  var Last := ALines.Count - 1;
  while (Last >= 0) and (ALines[Last] = '') do
    Dec(Last);
  var Parts: TArray<string>;
  SetLength(Parts, Last + 1);
  for var Index := 0 to Last do
    Parts[Index] := ALines[Index];
  Result := string.Join(#10, Parts);
end;

{ the file read as an editor reads it (its encoding found the same way); nil: it cannot be read now }
function LinesOnDisk(AEditor: TCodeEditor; const AFileName: string): TTextEditorLines;
begin
  Result := TTextEditorLines.Create(nil);
  try
    Result.BufferSize := AEditor.FileMaxReadBufferSize;
    var Stream := autofree TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
    Result.LoadFromStream(Stream);
  except
    { another program is writing it: the next look reads it }
    on E: EStreamError do
      FreeAndNil(Result);
  end;
end;

function StateOf(AEditor: TCodeEditor): TDiskState;
begin
  for var Index := 0 to AEditor.ComponentCount - 1 do
    if AEditor.Components[Index] is TDiskState then
      Exit(TDiskState(AEditor.Components[Index]));
  Result := TDiskState.Create(AEditor);
end;

{ the lines that differ replaced as one step to undo: the marks, the folds and the caret of the others stay }
procedure ReplaceChangedLines(AEditor: TCodeEditor; ANew: TTextEditorLines);
begin
  var OldCount := AEditor.Lines.Count;
  var NewCount := ANew.Count;
  var Head := 0;
  while (Head < OldCount) and (Head < NewCount) and (AEditor.Lines[Head] = ANew[Head]) do
    Inc(Head);
  if (Head = OldCount) and (Head = NewCount) then
    Exit;
  var Tail := 0;
  while (Tail < OldCount - Head) and (Tail < NewCount - Head) and
    (AEditor.Lines[OldCount - 1 - Tail] = ANew[NewCount - 1 - Tail]) do
    Inc(Tail);

  var Caret := AEditor.TextPosition;
  var TopLine := AEditor.TopLine;
  { whole lines, from the end of the line before the change (its start when it is the first) to the end of its last }
  var FirstLine := Max(0, Head - 1);
  var LastOld := OldCount - 1 - Tail;
  var LastNew := NewCount - 1 - Tail;
  { a change at the very top: the line after it comes along (nothing may be left of one side) }
  if (Head = 0) and (Tail > 0) then
  begin
    Inc(LastOld);
    Inc(LastNew);
  end;
  var Parts: TArray<string>;
  SetLength(Parts, LastNew - FirstLine + 1);
  for var Index := FirstLine to LastNew do
    Parts[Index - FirstLine] := ANew[Index];
  AEditor.TextBetween[GetPosition(1, FirstLine), GetPosition(Length(AEditor.Lines[LastOld]) + 1, LastOld)] :=
    string.Join(sLineBreak, Parts);

  if Caret.Line >= OldCount - Tail then
    Caret.Line := Caret.Line + NewCount - OldCount;
  Caret.Line := EnsureRange(Caret.Line, 0, AEditor.Lines.Count - 1);
  AEditor.TextPosition := Caret;
  AEditor.ClearSelection;
  AEditor.TopLine := TopLine;
end;

constructor TIdeFileSync.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

procedure TIdeFileSync.Settled(AEditor: TCodeEditor; const AFileName: string);
begin
  var State := StateOf(AEditor);
  State.FileName := AFileName;
  State.Conflict := False;
  State.Stamp := StampOf(AFileName);
  var Lines := autofree LinesOnDisk(AEditor, AFileName);
  State.Text := if Assigned(Lines) then TextOf(Lines) else '';
end;

procedure TIdeFileSync.Written(const AFileName: string);
begin
  var Editor := Shell.EditorForFile(AFileName);
  if Assigned(Editor) then
    Settled(Editor, AFileName);
end;

procedure TIdeFileSync.CheckFiles;
begin
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
  begin
    var Page := Shell.Tabs.Pages[Index];
    var Editor := Shell.EditorOnPage(Page);
    if (Editor = nil) or (Page.Hint = '') then
      Continue;
    var State := StateOf(Editor);
    var Stamp := StampOf(Page.Hint);
    if (Stamp.WriteTime = 0) or (Stamp.WriteTime = State.Stamp.WriteTime) and (Stamp.Size = State.Stamp.Size) and
      SameText(State.FileName, Page.Hint) then
      Continue;
    { opened or saved somewhere that did not say so: from here on }
    if not SameText(State.FileName, Page.Hint) then
    begin
      Settled(Editor, Page.Hint);
      Continue;
    end;

    var Lines := autofree LinesOnDisk(Editor, Page.Hint);
    if Lines = nil then
      Continue;
    var OnDisk := TextOf(Lines);
    { only touched, or written with what is shown }
    var Shown := OnDisk = TextOf(Editor.Lines);
    if (OnDisk = State.Text) or Shown then
    begin
      State.Stamp := Stamp;
      State.Text := OnDisk;
      State.Conflict := False;
      if Shown then
        Editor.Modified := False;
      Continue;
    end;

    if Editor.Modified then
    begin
      { State.Text stays: the question comes when it is saved }
      State.Stamp := Stamp;
      if not State.Conflict then
      begin
        Shell.Log(SRes(@SLogFormChangedOutside, [ExtractFileName(Page.Hint)]), okWarning);
        LeftAlone := LeftAlone + [Page.Hint];
      end;
      State.Conflict := True;
      Continue;
    end;

    ReplaceChangedLines(Editor, Lines);
    Editor.Lines.Encoding := Lines.Encoding;
    Editor.Modified := False;
    State.Stamp := Stamp;
    State.Text := OnDisk;
    State.Conflict := False;
    Shell.Git.GitMarkLines(Editor, Page.Hint);
    Shell.Log(SRes(@SLogFormReloaded, [ExtractFileName(Page.Hint)]));
    Reloaded := Reloaded + [Page.Hint];
    EmitEvent('module.reloaded', ['path', Page.Hint]);
  end;
end;

{ the names, three at most, then how many more }
function NamesText(const AFiles: TArray<string>): string;
begin
  var Names: TArray<string> := nil;
  for var Index := 0 to Min(High(AFiles), 2) do
    Names := Names + [ExtractFileName(AFiles[Index])];
  Result := string.Join(', ', Names);
  if Length(AFiles) > 3 then
    Result := SRes(@SReloadAndMore, [Result, Length(AFiles) - 3]);
end;

procedure TIdeFileSync.Notify;
begin
  if (Reloaded = nil) and (LeftAlone = nil) then
    Exit;
  var Lines: TArray<string> := nil;
  if Reloaded <> nil then
    Lines := Lines + [SRes(@SReloadNotice, [NamesText(Reloaded)])];
  if LeftAlone <> nil then
    Lines := Lines + [SRes(@SReloadLeftAlone, [NamesText(LeftAlone)])];
  var FirstFile := if LeftAlone <> nil then LeftAlone[0] else Reloaded[0];
  var Warning := LeftAlone <> nil;
  Reloaded := nil;
  LeftAlone := nil;
  if not Shell.Options.NotifyReloads then
    Exit;
  LastNotice := string.Join(sLineBreak, Lines);
  if Vcl.Base.Forms.Application.Unattended then
    Exit;

  var Info := TToastInfo.Create(LastNotice);
  Info.Title := SRes(@SReloadTitle);
  Info.Kind := if Warning then tkWarn else tkInfo;
  Info.DurationMs := if Warning then 8000 else 5000;
  Info.OnClick := procedure begin Shell.OpenFile(FirstFile); end;
  Info.ActionText := SRes(@SReloadNoticeOff);
  Info.OnAction := procedure
    begin
      Shell.Options.NotifyReloads := False;
      Shell.Settings.SaveOptions;
    end;
  TToast.Show(Info);
end;

function TIdeFileSync.AskOverwrite(const AFileName: string): Boolean;
begin
  if Vcl.Base.Forms.Application.Unattended then
  begin
    LastNotice := AFileName;
    Shell.Log(SRes(@SLogFormChangedOutside, [ExtractFileName(AFileName)]), okError);
    Exit(False);
  end;
  Result := ShowMessageBox(SRes(@SAskOverwriteChanged, [ExtractFileName(AFileName)]), mkWarning, [mbnYes, mbnNo]) = IDYES;
end;

function TIdeFileSync.MaySave(AEditor: TCodeEditor; const AFileName: string): Boolean;
begin
  Result := True;
  var State := StateOf(AEditor);
  { a new file, or another name (Save As asked about it) }
  if not FileExists(AFileName) or not SameText(State.FileName, AFileName) then
    Exit;
  { what is there now, whatever its time says }
  var Stamp := StampOf(AFileName);
  var Lines := autofree LinesOnDisk(AEditor, AFileName);
  if Lines = nil then
    Exit;
  var OnDisk := TextOf(Lines);
  if (OnDisk = State.Text) or (OnDisk = TextOf(AEditor.Lines)) then
    Exit;
  Result := AskOverwrite(AFileName);
  { said yes: not asked again for the same save }
  if Result then
  begin
    State.Conflict := False;
    State.Stamp := Stamp;
    State.Text := OnDisk;
  end;
end;

function TIdeFileSync.DiskDiffers(AEditor: TCodeEditor; const AFileName: string): Boolean;
begin
  Result := False;
  var State := StateOf(AEditor);
  if not FileExists(AFileName) or not SameText(State.FileName, AFileName) then
    Exit;
  var Lines := autofree LinesOnDisk(AEditor, AFileName);
  if Lines = nil then
    Exit;
  var OnDisk := TextOf(Lines);
  Result := (OnDisk <> State.Text) and (OnDisk <> TextOf(AEditor.Lines));
end;

procedure TIdeFileSync.CheckSaveAll;
begin
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
  begin
    var Editor := Shell.EditorOnPage(Shell.Tabs.Pages[Index]);
    if Assigned(Editor) and Editor.Modified and not MaySave(Editor, Shell.Tabs.Pages[Index].Hint) then
      Abort;
  end;
  for var Design in Shell.FormDesigner.Designs do
    if Design.Modified and not Shell.FormDesigner.MaySaveDesign(Design) then
      Abort;
end;

end.
