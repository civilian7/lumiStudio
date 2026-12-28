unit IdeHeapSnapshots;

{ d7studio's Heap Snapshots (View > Debug Windows > Heap Snapshots): what the running program has allocated - by
  class, strings and other memory - taken while it runs, each one compared with the one before it, saved and opened
  again (.lumiheap: the lines as the program wrote them). The program's side is System.Internal.LeakTrack (a run from
  the IDE with the leak report on): asked by an event, it writes its live blocks' groups to <LUMI_LEAKS>.heap. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Math, System.Generics.Collections, System.Generics.Defaults, Winapi.Windows,
  Vcl.WinControls,
  Vcl.Controls, Vcl.Panel, Vcl.Buttons, Vcl.ComboBox, Vcl.TreeView;
{$ENDREGION}

type
  THeapGroup = record
    Kind, Name, Sample: string;
    Count, Bytes: Int64;
    Stack: TArray<string>;
    { the same group in another snapshot: kind and name, and its allocating stack when by line }
    function Key(ABySite: Boolean): string;
  end;

  THeapSnapshot = record
    Title: string;
    { the lines as the program wrote them (what Save writes) }
    Text: string;
    Groups: TArray<THeapGroup>;
    Count, Bytes: Int64;
  end;

  { a snapshot's lines: its groups (the largest first) and its totals }
function ParseHeapSnapshot(const AText, ATitle: string): THeapSnapshot;

type
  THeapSnapshots = class(TComponent)
  private
    FList: TComboBox;
    FShowing: Boolean;
    FByLineButton: TButton;
    { each stack frame's file|line ('' none), asked once }
    FPlaces: TDictionary<string, string>;
    procedure ListChanged(Sender: TObject);
    procedure ResolvePlaces(const AGroups: TArray<THeapGroup>);
    { by line: the first of a group's frames in the project's sources (else the first with a line), file|line }
    function SiteOf(const AGroup: THeapGroup): string;
    function PlaceText(const APlace: string): string;
  public
    Panel: TPanel;
    Tree: TTreeView;
    Snapshots: TArray<THeapSnapshot>;
    { the program to ask (Diagnostic Tools' process) and its leak report's file (the snapshot is it and .heap); a
      message to log when there is none }
    ProcessId: TFunc<Cardinal>;
    ReportFile: TFunc<string>;
    { the program stopped under the debugger: the debugger lets its snapshot thread alone run (its error, '' none) }
    DebuggerStopped: TFunc<Boolean>;
    DebuggerSnapshot: TFunc<string>;
    OnMessage: TProc<string>;
    { the frames' places (file|line, '' none) and the project's folder (a group's line is its sources') }
    ResolveFrames: TFunc<TArray<string>, TArray<string>>;
    ProjectFolder: TFunc<string>;
    { the groups by the line that allocated them (the stack's first line in the project), else by kind and name }
    ByLine: Boolean;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetByLine(AValue: Boolean);
    { the program asked for its allocations now; False (and a message) when it is not running or does not answer }
    function Take: Boolean;
    procedure Add(const ASnapshot: THeapSnapshot);
    { snapshot AIndex in the tree: its groups with what changed since the one before it }
    procedure Show(AIndex: Integer);
    procedure Clear;
    procedure SaveTo(const AFileName: string);
    procedure OpenFrom(const AFileName: string);
    procedure SaveDialog;
    procedure OpenDialog;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Json, Vcl.Base.Dialogs, System.Lang, IdeStrings;
{$ENDREGION}

{ a change with its sign: +3, -2 }
function Signed(AValue: Int64): string;
begin
  Result := if AValue > 0 then '+' + IntToStr(AValue) else IntToStr(AValue);
end;

function THeapGroup.Key(ABySite: Boolean): string;
begin
  Result := Kind + '|' + Name;
  if ABySite then
    Result := Result + '|' + string.Join(',', Stack);
end;

function HeapGroupsBy(const AGroups: TArray<THeapGroup>; ABySite: Boolean): TArray<THeapGroup>;
begin
  { the program's groups are by kind, name and allocating stack: by kind and name, those of one summed }
  if ABySite then
    Exit(AGroups);
  Result := nil;
  var At := TDictionary<string, Integer>.Create;
  try
    for var Group in AGroups do
    begin
      var Index: Integer;
      if At.TryGetValue(Group.Key(False), Index) then
      begin
        Inc(Result[Index].Count, Group.Count);
        Inc(Result[Index].Bytes, Group.Bytes);
      end
      else
      begin
        At.Add(Group.Key(False), Length(Result));
        Result := Result + [Group];
      end;
    end;
  finally
    At.Free;
  end;
  TArray.Sort<THeapGroup>(Result, TComparer<THeapGroup>.Construct(
    function(const A, B: THeapGroup): Integer
    begin
      Result := CompareValue(B.Bytes, A.Bytes);
    end));
end;

function ParseHeapSnapshot(const AText, ATitle: string): THeapSnapshot;
begin
  Result := Default(THeapSnapshot);
  Result.Title := ATitle;
  Result.Text := AText;
  for var Line in AText.Replace(#13, '').Split([#10], TStringSplitOptions.ExcludeEmpty) do
  begin
    var Item := ParseJsonObject(Line);
    if Item = nil then
      Continue;
    try
      if Item.S['kind'] = 'done' then
      begin
        Result.Count := Item.L['count'];
        Result.Bytes := Item.L['bytes'];
        Continue;
      end;
      var Group := Default(THeapGroup);
      Group.Kind := Item.S['kind'];
      Group.Name := Item.S['name'];
      Group.Sample := Item.S['sample'];
      Group.Count := Item.L['count'];
      Group.Bytes := Item.L['bytes'];
      if Item.Contains('stack') then
        for var Index := 0 to Item.A['stack'].Count - 1 do
          Group.Stack := Group.Stack + [Item.A['stack'].S[Index]];
      Result.Groups := Result.Groups + [Group];
    finally
      Item.Free;
    end;
  end;
  { the largest first }
  TArray.Sort<THeapGroup>(Result.Groups, TComparer<THeapGroup>.Construct(
    function(const A, B: THeapGroup): Integer
    begin
      Result := CompareValue(B.Bytes, A.Bytes);
    end));
end;

type
  { a button's click that runs a procedure (owned by the button) }
  THeapButtonHolder = class(TComponent)
  public
    Action: TProc;
    procedure Click(Sender: TObject);
  end;

procedure THeapButtonHolder.Click(Sender: TObject);
begin
  if Assigned(Action) then
    Action();
end;

{ THeapSnapshots }

constructor THeapSnapshots.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Panel := TPanel.Create(Self);
  var Bar := TPanel.Create(Self);
  Bar.Parent := Panel;
  Bar.Align := alTop;
  Bar.Height := 34;
  var Left := 4;
  var Snapshots_ := Self;
  var AddButton := procedure(const ACaption: string; const AAction: TProc)
    begin
      var Button := TButton.Create(Snapshots_);
      Button.Parent := Bar;
      Button.Caption := ACaption;
      Button.SetBounds(Left, 3, 120, 28);
      var Holder := THeapButtonHolder.Create(Button);
      Holder.Action := AAction;
      Button.OnClick := Holder.Click;
      Inc(Left, 126);
    end;
  AddButton(SRes(@SHeapTake), procedure begin Take; end);
  AddButton(SRes(@SHeapSave), procedure begin SaveDialog; end);
  AddButton(SRes(@SHeapOpen), procedure begin OpenDialog; end);
  AddButton(SRes(@SHeapClear), procedure begin Clear; end);
  AddButton(SRes(@SHeapByLine), procedure begin SetByLine(not ByLine); end);
  FByLineButton := TButton(Bar.Controls[Bar.ControlCount - 1]);
  FPlaces := TDictionary<string, string>.Create;
  FList := TComboBox.Create(Self);
  FList.Parent := Bar;
  FList.SetBounds(Left + 8, 3, 320, 28);
  FList.OnChange := ListChanged;
  Tree := TTreeView.Create(Self);
  Tree.ToggleOnNodeClick := False;
  Tree.Parent := Panel;
  Tree.Align := alClient;
end;

destructor THeapSnapshots.Destroy;
begin
  inherited;
  FPlaces.Free;
end;

procedure THeapSnapshots.ListChanged(Sender: TObject);
begin
  if not FShowing and (FList.ItemIndex >= 0) then
    Show(FList.ItemIndex);
end;

function THeapSnapshots.Take: Boolean;
begin
  Result := False;
  var Say := procedure(const AText: string)
    begin
      if Assigned(OnMessage) then
        OnMessage(AText);
    end;
  var Id: Cardinal := if Assigned(ProcessId) then ProcessId() else 0;
  var Report := if Assigned(ReportFile) then ReportFile() else '';
  if (Id = 0) or (Report = '') then
  begin
    Say(SRes(@SHeapNoProgram));
    Exit;
  end;
  var Request := OpenEvent(EVENT_MODIFY_STATE, False, PChar('Local\lumi-heap-' + IntToStr(Id)));
  var Done := OpenEvent(SYNCHRONIZE, False, PChar('Local\lumi-heap-done-' + IntToStr(Id)));
  try
    if (Request = 0) or (Done = 0) then
    begin
      Say(SRes(@SHeapNoProgram));
      Exit;
    end;
    var SnapshotFile := Report + '.heap';
    SysUtils.DeleteFile(SnapshotFile);
    if Assigned(DebuggerStopped) and DebuggerStopped() then
    begin
      { stopped, its threads do not run: the debugger runs the snapshot's alone }
      var Failed := if Assigned(DebuggerSnapshot) then DebuggerSnapshot() else 'none';
      if (Failed <> '') or not FileExists(SnapshotFile) then
      begin
        Say(SRes(@SHeapNoAnswer));
        Exit;
      end;
    end
    else
    begin
      SetEvent(Request);
      if (WaitForSingleObject(Done, 15000) <> WAIT_OBJECT_0) or not FileExists(SnapshotFile) then
      begin
        Say(SRes(@SHeapNoAnswer));
        Exit;
      end;
    end;
    var Text := TFile.ReadAllText(SnapshotFile, TEncoding.UTF8);
    SysUtils.DeleteFile(SnapshotFile);
    if Text.Contains('"kind":"busy"') then
    begin
      Say(SRes(@SHeapBusy));
      Exit;
    end;
    Add(ParseHeapSnapshot(Text, SRes(@SHeapTitle, [Length(Snapshots) + 1, FormatDateTime('hh:nn:ss', Now)])));
    Result := True;
  finally
    if Request <> 0 then
      CloseHandle(Request);
    if Done <> 0 then
      CloseHandle(Done);
  end;
end;

procedure THeapSnapshots.Add(const ASnapshot: THeapSnapshot);
begin
  Snapshots := Snapshots + [ASnapshot];
  FList.Items.Add(Format('%s  (%d, %.1f KB)', [ASnapshot.Title, ASnapshot.Count, ASnapshot.Bytes / 1024]));
  Show(High(Snapshots));
end;

procedure THeapSnapshots.Show(AIndex: Integer);
begin
  Tree.RootNodes.Clear;
  if (AIndex < 0) or (AIndex > High(Snapshots)) then
  begin
    Tree.Invalidate;
    Exit;
  end;
  FShowing := True;
  try
    FList.ItemIndex := AIndex;
  finally
    FShowing := False;
  end;
  var Groups := HeapGroupsBy(Snapshots[AIndex].Groups, ByLine);
  var Previous: TArray<THeapGroup> := nil;
  if AIndex > 0 then
    Previous := HeapGroupsBy(Snapshots[AIndex - 1].Groups, ByLine);
  { the one before it: each group's change since (a group gone shown at none) }
  var Before := TDictionary<string, THeapGroup>.Create;
  var Current := TDictionary<string, Boolean>.Create;
  try
    for var Group in Previous do
      Before.AddOrSetValue(Group.Key(ByLine), Group);
    var Shown := Groups;
    for var Group in Groups do
      Current.AddOrSetValue(Group.Key(ByLine), True);
    for var Gone in Previous do
      if not Current.ContainsKey(Gone.Key(ByLine)) then
      begin
        var Freed := Gone;
        Freed.Count := 0;
        Freed.Bytes := 0;
        Freed.Sample := '';
        Shown := Shown + [Freed];
      end;
    ResolvePlaces(Shown);
    for var Group in Shown do
    begin
      var Name := if Group.Kind = 'block' then SRes(@SLeakBlock) else Group.Name;
      var Text := SRes(@SHeapGroup, [Name, Group.Count, Group.Bytes]);
      var Earlier: THeapGroup;
      if (AIndex > 0) and Before.TryGetValue(Group.Key(ByLine), Earlier) then
      begin
        if (Earlier.Count <> Group.Count) or (Earlier.Bytes <> Group.Bytes) then
          Text := Text + '   ' + SRes(@SHeapChange, [Signed(Group.Count - Earlier.Count), Signed(Group.Bytes - Earlier.Bytes)]);
      end
      else if AIndex > 0 then
        Text := Text + '   ' + SRes(@SHeapNew);
      var Node := TTreeNode(Tree.RootNodes.Add);
      { by line: the line that made the blocks after it (double click opens it) }
      var Site := if ByLine then SiteOf(Group) else '';
      if Site <> '' then
      begin
        Text := Text + '   ' + PlaceText(Site);
        Node.Hint := Site;
      end;
      Node.Text := Text;
      if Group.Sample <> '' then
        Node.SubText := '''' + Group.Sample + '''';
      for var Frame in Group.Stack do
      begin
        var Place := '';
        FPlaces.TryGetValue(Frame, Place);
        var FrameNode := Node.AddChild(if Place <> '' then PlaceText(Place) else Frame);
        FrameNode.Hint := Place;
        if Place <> '' then
          FrameNode.SubText := Frame;
      end;
    end;
  finally
    Current.Free;
    Before.Free;
  end;
  Tree.Invalidate;
end;

procedure THeapSnapshots.ResolvePlaces(const AGroups: TArray<THeapGroup>);
begin
  var Asked: TArray<string> := nil;
  for var Group in AGroups do
    for var Frame in Group.Stack do
      if not FPlaces.ContainsKey(Frame) then
      begin
        FPlaces.Add(Frame, '');
        Asked := Asked + [Frame];
      end;
  if (Length(Asked) = 0) or not Assigned(ResolveFrames) then
    Exit;
  var Places := ResolveFrames(Asked);
  for var Index := 0 to Min(High(Asked), High(Places)) do
    FPlaces[Asked[Index]] := Places[Index];
end;

function THeapSnapshots.SiteOf(const AGroup: THeapGroup): string;
begin
  Result := '';
  var Folder := if Assigned(ProjectFolder) then ProjectFolder() else '';
  if Folder <> '' then
    Folder := IncludeTrailingPathDelimiter(ExpandFileName(Folder));
  { the first frame in the project's own sources; else the first with a line }
  for var Frame in AGroup.Stack do
  begin
    var Place := '';
    if not FPlaces.TryGetValue(Frame, Place) or (Place = '') then
      Continue;
    if Result = '' then
      Result := Place;
    if (Folder <> '') and SameText(Copy(ExpandFileName(Place.Split(['|'])[0]), 1, Length(Folder)), Folder) then
      Exit(Place);
  end;
end;

function THeapSnapshots.PlaceText(const APlace: string): string;
begin
  var Parts := APlace.Split(['|']);
  Result := if Length(Parts) = 2 then ExtractFileName(Parts[0]) + '(' + Parts[1] + ')' else APlace;
end;

procedure THeapSnapshots.SetByLine(AValue: Boolean);
begin
  ByLine := AValue;
  FByLineButton.Caption := SRes(if ByLine then @SHeapByKind else @SHeapByLine);
  Show(FList.ItemIndex);
end;

procedure THeapSnapshots.Clear;
begin
  Snapshots := nil;
  FPlaces.Clear;
  FList.Items.Clear;
  Tree.RootNodes.Clear;
  Tree.Invalidate;
end;

procedure THeapSnapshots.SaveTo(const AFileName: string);
begin
  var Index := FList.ItemIndex;
  if (Index < 0) or (Index > High(Snapshots)) then
    Exit;
  TFile.WriteAllText(AFileName, Snapshots[Index].Text, TEncoding.UTF8);
end;

procedure THeapSnapshots.OpenFrom(const AFileName: string);
begin
  Add(ParseHeapSnapshot(TFile.ReadAllText(AFileName, TEncoding.UTF8), ExtractFileName(AFileName)));
end;

procedure THeapSnapshots.SaveDialog;
begin
  if FList.ItemIndex < 0 then
    Exit;
  var Dialog := TFileSaveDialog.Create(nil);
  try
    Dialog.DefaultExt := 'lumiheap';
    Dialog.Filter := 'Heap snapshots (*.lumiheap)|*.lumiheap';
    if Dialog.Execute(0) then
      SaveTo(Dialog.FileName);
  finally
    Dialog.Free;
  end;
end;

procedure THeapSnapshots.OpenDialog;
begin
  var Dialog := TFileOpenDialog.Create(nil);
  try
    Dialog.Filter := 'Heap snapshots (*.lumiheap)|*.lumiheap';
    if Dialog.Execute(0) then
      OpenFrom(Dialog.FileName);
  finally
    Dialog.Free;
  end;
end;

end.
