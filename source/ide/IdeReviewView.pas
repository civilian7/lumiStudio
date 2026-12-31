unit IdeReviewView;

{ View > Review Changes: a tab with the files that differ from the baseline (IdeReview) on the left and the
  comparison on the right, the baseline on its left side. A change section is reverted by the arrow beside it. The
  commands review.baseline, review.files, review.show and review.revert are the same for other programs. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.Panel, Vcl.ListBox,
  Vcl.Labels, Vcl.Timers, Vcl.Buttons, Vcl.Splitter, Vcl.Bar, Vcl.PageControl, Vcl.TextEditor.DiffViewer, IdeReview;
{$ENDREGION}

type
  { the tab's content; it goes with the tab }
  TReviewPanel = class(TPanel)
  public
    Gone: TProc;
    Info: TLabel;
    List: TListBox;
    Viewer: TDiffViewer;
    Timer: TTimer;
    Items: TArray<TReviewFile>;
    { the file shown ('': none) and its text on the right side when it was loaded }
    ShownPath, ShownText: string;
    { the tab was in front at the last tick }
    WasInFront: Boolean;
    destructor Destroy; override;
  end;

  TIdeReviewView = class
  private
    FPanel: TReviewPanel;
    procedure Build(APage: TPageTabSheet);
    function InFront: Boolean;
    procedure ShowFile(AIndex: Integer);
    procedure ListSelect(ASender: TObject; AIndex: Integer);
    procedure ApplyHunk(ASender: TObject; ATarget: TDiffSide; AStart, ACount: Integer; const ALines: TArray<string>;
      var AHandled: Boolean);
    procedure HunkMenu(ASender: TObject; AIndex: Integer; AMenu: TPopupMenu);
    procedure Tick(ASender: TObject);
    procedure RefreshClick(ASender: TObject);
    procedure BaselineClick(ASender: TObject);
    procedure RevertFileClick(ASender: TObject);
    function IndexOfFile(const APath: string): Integer;
    { the tab, the file of APath shown in it; raises when it does not differ from the baseline }
    function Select(const APath: string): Integer;
  public
    { the IDE's main window (a TIdeShell) }
    ShellForm: Vcl.WinForms.TWinForm;
    Review: TIdeReview;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    { the tab in front, made when it is not there; without a baseline of the folder one is taken }
    procedure Show;
    { the list compared again, the shown file kept when it still differs }
    procedure Reload;
    function Owns(APage: TPageTabSheet): Boolean;
    procedure RegisterCommands;
  end;

implementation

{$REGION 'uses'}
uses
  System.Json, System.Lang, System.IOUtils, Winapi.Windows, Vcl.Controls, Vcl.Base.Dialogs, Vcl.Commands,
  Vcl.TextEditor.CodeEditor, IdeTypes, IdeStrings, IdeMenus, IdeShell;
{$ENDREGION}

const
  CHANGE_NAMES: array[TReviewChange] of string = ('modified', 'added', 'deleted', 'renamed');

type
  TIdeReviewViewShell = class helper for TIdeReviewView
    function Shell: TIdeShell; inline;
  end;

function TIdeReviewViewShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

destructor TReviewPanel.Destroy;
begin
  if Assigned(Gone) then
    Gone();
  inherited;
end;

constructor TIdeReviewView.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  Review := TIdeReview.Create(AShell);
end;

destructor TIdeReviewView.Destroy;
begin
  if Assigned(FPanel) then
    FPanel.Gone := nil;
  Review.Free;
  inherited;
end;

function TIdeReviewView.Owns(APage: TPageTabSheet): Boolean;
begin
  Result := Assigned(FPanel) and Assigned(APage) and (FPanel.Parent = APage);
end;

function TIdeReviewView.InFront: Boolean;
begin
  Result := Assigned(FPanel) and Owns(Shell.Tabs.ActivePage);
end;

procedure TIdeReviewView.Build(APage: TPageTabSheet);
begin
  FPanel := TReviewPanel.Create(APage);
  FPanel.Parent := APage;
  FPanel.Align := alClient;
  FPanel.Caption := '';
  FPanel.Gone := procedure begin FPanel := nil; end;

  var Bar := TPanel.Create(FPanel);
  Bar.Parent := FPanel;
  Bar.Align := alTop;
  Bar.Height := 34;
  Bar.Caption := '';
  var Left := 4;
  var AddButton := procedure(const ACaption: string; AWidth: Integer; AClick: TNotifyEvent)
    begin
      var Button := TButton.Create(FPanel);
      Button.Parent := Bar;
      Button.Caption := ACaption;
      Button.SetBounds(Left, 4, AWidth, 26);
      Button.OnClick := AClick;
      Inc(Left, AWidth + 4);
    end;
  AddButton(SRes(@SGitRefresh), 90, RefreshClick);
  AddButton(SRes(@SReviewNewBaseline), 140, BaselineClick);
  AddButton(SRes(@SReviewRevertFile), 110, RevertFileClick);
  FPanel.Info := TLabel.Create(FPanel);
  FPanel.Info.Parent := Bar;
  FPanel.Info.SetBounds(Left + 8, 9, 520, 18);

  FPanel.List := TListBox.Create(FPanel);
  FPanel.List.Parent := FPanel;
  FPanel.List.Align := alLeft;
  FPanel.List.Width := 240;
  FPanel.List.OnSelect := ListSelect;
  var Divider := TSplitter.Create(FPanel);
  Divider.Parent := FPanel;
  Divider.Align := alLeft;
  Divider.Left := FPanel.List.Width + 1;

  FPanel.Viewer := TDiffViewer.Create(FPanel);
  FPanel.Viewer.Parent := FPanel;
  FPanel.Viewer.Align := alClient;
  { the arrow beside a change puts the baseline's lines back; nothing is typed here }
  FPanel.Viewer.ApplyTargets := [dsRight];
  FPanel.Viewer.ShowApplyAll := False;
  FPanel.Viewer.OnApplyHunk := ApplyHunk;
  FPanel.Viewer.OnHunkMenu := HunkMenu;

  FPanel.Timer := TTimer.Create(FPanel);
  FPanel.Timer.Interval := 1000;
  FPanel.Timer.OnTimer := Tick;
end;

procedure TIdeReviewView.Show;
begin
  if not Review.HasBaseline then
    Review.TakeBaseline;
  if FPanel = nil then
    Build(Shell.Tabs.AddTab(SRes(@SReviewTitle)));
  Shell.Tabs.ActivePage := TPageTabSheet(FPanel.Parent);
  Shell.FormDesigner.PlaceDesigns;
  Shell.UpdateChrome;
  FPanel.WasInFront := True;
  Reload;
end;

function TIdeReviewView.IndexOfFile(const APath: string): Integer;
begin
  Result := -1;
  if FPanel <> nil then
    for var Index := 0 to High(FPanel.Items) do
      if SameText(FPanel.Items[Index].Path, APath) then
        Exit(Index);
end;

function ShownName(const AFolder: string; const AFile: TReviewFile): string;
begin
  var Base := IncludeTrailingPathDelimiter(AFolder);
  Result := AFile.Path;
  if Result.StartsWith(Base, True) then
    Result := Copy(Result, Length(Base) + 1, MaxInt);
  if AFile.Binary then
    Result := Result + '   ' + SRes(@SReviewBinary)
  else
    Result := Result + Format('   +%d -%d', [AFile.Added, AFile.Removed]);
  case AFile.Change of
    rcAdded: Result := Result + '   ' + SRes(@SReviewAdded);
    rcDeleted: Result := Result + '   ' + SRes(@SReviewDeleted);
    rcRenamed: Result := Result + '   ' + SRes(@SReviewRenamed, [ExtractFileName(AFile.OldPath)]);
  end;
end;

procedure TIdeReviewView.Reload;
begin
  if FPanel = nil then
    Exit;
  var Wanted := FPanel.ShownPath;
  FPanel.Items := Review.Files;
  var Stamp := FormatDateTime('hh:nn:ss', Review.TakenAt);
  var Text := SRes(if Review.UsesGit then @SReviewBaselineAt else @SReviewOpenOnly, [Stamp]);
  if Length(FPanel.Items) = 0 then
    Text := Text + '  -  ' + SRes(@SReviewNoChanges);
  FPanel.Info.Caption := Text;
  FPanel.List.Items.BeginUpdate;
  try
    FPanel.List.Items.Clear;
    for var Item in FPanel.Items do
      FPanel.List.Items.Add(ShownName(Review.Folder, Item));
  finally
    FPanel.List.Items.EndUpdate;
  end;
  var Index := IndexOfFile(Wanted);
  if (Index < 0) and (Length(FPanel.Items) > 0) then
    Index := 0;
  FPanel.List.ItemIndex := Index;
  ShowFile(Index);
end;

procedure TIdeReviewView.ShowFile(AIndex: Integer);
begin
  var Viewer := FPanel.Viewer;
  if (AIndex < 0) or (AIndex > High(FPanel.Items)) then
  begin
    FPanel.ShownPath := '';
    FPanel.ShownText := '';
    Viewer.LeftTitle := '';
    Viewer.RightTitle := '';
    Viewer.SetTexts('', '');
    Exit;
  end;
  var Item := FPanel.Items[AIndex];
  FPanel.ShownPath := Item.Path;
  var Name := ExtractFileName(Item.Path);
  Viewer.LeftTitle := SRes(@SReviewBaselineAt, [FormatDateTime('hh:nn:ss', Review.TakenAt)]);
  var Why := Review.Blocked(Item.Path);
  Viewer.RightTitle := if Why <> '' then Why else Name + '  -  ' + SRes(@SReviewNow);
  var Language := HighlighterFor(Item.Path);
  var Syntax := if Language = '' then '' else FindHighlighterFile(Language);
  if Syntax <> '' then
  begin
    Viewer.LeftEditor.Highlighter.LoadFromFile(Syntax);
    Viewer.RightEditor.Highlighter.LoadFromFile(Syntax);
  end;
  if Item.Binary then
  begin
    FPanel.ShownText := '';
    Viewer.SetTexts('', '');
    Exit;
  end;
  FPanel.ShownText := Review.CurrentText(Item.Path).Joined;
  Viewer.SetTexts(if Item.Change = rcAdded then '' else Review.BaselineText(Item).Joined, FPanel.ShownText);
end;

procedure TIdeReviewView.ListSelect(ASender: TObject; AIndex: Integer);
begin
  ShowFile(AIndex);
end;

procedure TIdeReviewView.ApplyHunk(ASender: TObject; ATarget: TDiffSide; AStart, ACount: Integer;
  const ALines: TArray<string>; var AHandled: Boolean);
begin
  AHandled := False;
  if (ATarget <> dsRight) or (FPanel = nil) or (FPanel.ShownPath = '') then
    Exit;
  var Path := FPanel.ShownPath;
  { written since it was compared: the line numbers are of the old text }
  if Review.CurrentText(Path).Joined <> FPanel.ShownText then
  begin
    Shell.Log(SRes(@SReviewChanged), okWarning);
    Reload;
    Exit;
  end;
  try
    Review.RevertLines(Path, AStart, ACount, ALines);
    AHandled := True;
  finally
    { the file opened for it came to the front }
    if Assigned(FPanel) then
    begin
      Shell.Tabs.ActivePage := TPageTabSheet(FPanel.Parent);
      Shell.FormDesigner.PlaceDesigns;
      Shell.UpdateChrome;
      Reload;
    end;
  end;
end;

procedure TIdeReviewView.HunkMenu(ASender: TObject; AIndex: Integer; AMenu: TPopupMenu);
begin
  for var Index := 0 to AMenu.Items.Count - 1 do
    if AMenu.Items[Index].Name = 'miDiffHunkApplyRight' then
      AMenu.Items[Index].Caption := SRes(@SReviewRevert);
end;

procedure TIdeReviewView.Tick(ASender: TObject);
begin
  if FPanel = nil then
    Exit;
  var Front := InFront;
  var Came := Front and not FPanel.WasInFront;
  FPanel.WasInFront := Front;
  if not Front or not Review.HasBaseline then
    Exit;
  try
    if Came then
      Reload
    else if (FPanel.ShownPath <> '') and (FPanel.ShownText <> '') and
      (Review.CurrentText(FPanel.ShownPath).Joined <> FPanel.ShownText) then
      Reload;
  except
    { another program is writing: the next tick looks again }
    on E: EStreamError do ;
  end;
end;

procedure TIdeReviewView.RefreshClick(ASender: TObject);
begin
  if not Review.HasBaseline then
    Review.TakeBaseline;
  Reload;
end;

procedure TIdeReviewView.BaselineClick(ASender: TObject);
begin
  Review.TakeBaseline;
  Reload;
end;

procedure TIdeReviewView.RevertFileClick(ASender: TObject);
begin
  var Index := IndexOfFile(FPanel.ShownPath);
  if Index < 0 then
    Exit;
  var Item := FPanel.Items[Index];
  var Question := SRes(if Item.Change = rcAdded then @SReviewAskRevertAdded else @SReviewAskRevert,
    [ExtractFileName(Item.Path)]);
  if ShowMessageBox(Question, mkConfirmation, [mbnYes, mbnNo]) <> IDYES then
    Exit;
  try
    Review.RevertFile(Item);
  except
    on E: Exception do
    begin
      Shell.Log(E.Message, okError);
      ShowMessageBox(E.Message, mkError);
    end;
  end;
  if FPanel = nil then
    Exit;
  Shell.Tabs.ActivePage := TPageTabSheet(FPanel.Parent);
  Shell.FormDesigner.PlaceDesigns;
  Shell.UpdateChrome;
  Reload;
end;

function TIdeReviewView.Select(const APath: string): Integer;
begin
  var Full := APath;
  if not TPath.IsPathRooted(Full) then
    Full := IncludeTrailingPathDelimiter(Shell.FFolder) + Full;
  Full := ExpandFileName(Full);
  Show;
  Result := IndexOfFile(Full);
  if Result < 0 then
    raise Exception.Create('not changed since the baseline: ' + APath);
  FPanel.List.ItemIndex := Result;
  ShowFile(Result);
end;

procedure TIdeReviewView.RegisterCommands;
begin
  var Shell := Self.Shell;

  RegisterCommand('review.baseline', function: string begin Result := 'Take the review''s baseline now'; end,
    procedure(ACall: TCommandCall)
    begin
      Review.TakeBaseline;
      Reload;
      ACall.ResultDoc := JsonObjectOf(['git', Review.UsesGit, 'folder', Review.Folder]);
    end, 'review', '', '', '', Shell);

  RegisterCommand('review.files', function: string begin Result := 'Files changed since the baseline'; end,
    procedure(ACall: TCommandCall)
    begin
      var List := TJsonArray.Create;
      for var Item in Review.Files do
        List.Add(JsonObjectOf(['path', Item.Path, 'oldPath', Item.OldPath, 'change',
          CHANGE_NAMES[Item.Change], 'added', Item.Added, 'removed', Item.Removed,
          'binary', Item.Binary]));
      ACall.ResultDoc := JsonObjectOf(['baseline', Review.HasBaseline, 'git', Review.UsesGit, 'files', List]);
    end, 'review', '', '', '', Shell);

  RegisterCommand('review.show', function: string begin Result := 'Compare a file with the baseline'; end,
    procedure(ACall: TCommandCall)
    begin
      var Index := Select(ACall.ArgText('path'));
      ACall.ResultDoc := JsonObjectOf(['path', FPanel.Items[Index].Path, 'hunks', FPanel.Viewer.ChangeCount]);
    end, 'review', '', '', '', Shell);

  RegisterCommand('review.revert', function: string begin Result := 'Revert a change or a whole file'; end,
    procedure(ACall: TCommandCall)
    begin
      var Index := Select(ACall.ArgText('path'));
      var Item := FPanel.Items[Index];
      var Hunk := StrToIntDef(ACall.ArgText('hunk'), -1);
      if Hunk < 0 then
        Review.RevertFile(Item)
      else
      begin
        if Item.Binary or (Hunk >= FPanel.Viewer.ChangeCount) then
          raise Exception.Create('no such change: ' + IntToStr(Hunk));
        var Why := Review.Blocked(Item.Path);
        if Why <> '' then
          raise Exception.Create(Why);
        FPanel.Viewer.CopyHunkToRight(Hunk);
      end;
      Show;
      ACall.ResultDoc := JsonObjectOf(['path', Item.Path, 'files', Length(FPanel.Items)]);
    end, 'review', '', '', '', Shell);
end;

end.
