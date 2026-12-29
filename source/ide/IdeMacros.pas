unit IdeMacros;

{ Delphi's Macro Library: the keyboard macros kept by name (a .tmac file each in the user's macros folder, their
  order in order.txt), played on the active editor once or many times, saved from it, renamed, deleted, moved,
  imported and exported. Commands macros.* do each of these with arguments (for agents and the self-check); the
  panel's menu asks for what they need. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms, Vcl.Base.Forms, Vcl.ListBox;
{$ENDREGION}

type
  TIdeMacros = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    { the panel's list: the macros' names, in their order }
    List: TListBox;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { %LOCALAPPDATA%\Lumi\lumiStudio\macros\ }
    function Folder: string;
    function FileOf(const AName: string): string;
    { order.txt's names that have a file, then the other files' (sorted) }
    function Names: TArray<string>;
    procedure Refresh;
    { the active editor's recorded macro under AName (replaced when there is one): False when it has none }
    function Save(const AName: string): Boolean;
    { the macro played ACount times on the active editor (it becomes the editor's macro, Shift+Ctrl+P plays it) }
    function Play(const AName: string; ACount: Integer = 1): Boolean;
    function Delete(const AName: string): Boolean;
    function Rename(const AName, ANewName: string): Boolean;
    { up (ABy -1) or down (1) in the order }
    function Move(const AName: string; ABy: Integer): Boolean;
    { a .tmac file copied in (its name the file's); the name taken }
    function Import(const AFileName: string): string;
    function Export(const AName, AFileName: string): Boolean;
    procedure RegisterCommands;
    { the panel's menu and the list's double click (play) }
    procedure BuildMenu;
    function Selected: string;
    procedure ListDblClick(ASender: TObject; AIndex: Integer);
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.AtomicFile, System.Math, System.StrUtils, Vcl.Commands, Vcl.Base.Dialogs, System.Json, System.Lang, Vcl.Bar, Vcl.InputDialog, Vcl.TextEditor.CodeEditor,
  Vcl.TextEditor.Types, IdeShell, IdeStrings, IdeMenus;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeMacrosShell = class helper for TIdeMacros
    function Shell: TIdeShell; inline;
  end;

function TIdeMacrosShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeMacros.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

function TIdeMacros.Folder: string;
begin
  Result := ExtractFilePath(Shell.RecentFile) + 'macros\';
end;

function TIdeMacros.FileOf(const AName: string): string;
begin
  Result := Folder + AName + '.tmac';
end;

{ a name a file can have: not empty, none of \/:*?"<>| }
function GoodName(const AName: string): Boolean;
begin
  Result := (Trim(AName) = AName) and (AName <> '') and (AName.IndexOfAny(['\', '/', ':', '*', '?', '"', '<', '>', '|']) < 0);
end;

function TIdeMacros.Names: TArray<string>;
begin
  Result := nil;
  if not TDirectory.Exists(Folder) then
    Exit;

  var Order := Folder + 'order.txt';
  if TFile.Exists(Order) then
    for var Name in TFile.ReadAllLines(Order, TEncoding.UTF8) do
      if GoodName(Name) and TFile.Exists(FileOf(Name)) and (IndexText(Name, Result) < 0) then
        Result := Result + [Name];

  var Others := TStringList.Create;
  try
    for var FileName in TDirectory.GetFiles(Folder, '*.tmac') do
    begin
      var Name := ChangeFileExt(ExtractFileName(FileName), '');
      if IndexText(Name, Result) < 0 then
        Others.Add(Name);
    end;
    Others.Sort;
    for var Name in Others do
      Result := Result + [Name];
  finally
    Others.Free;
  end;
end;

{ the order kept as it is now }
procedure SaveOrder(AMacros: TIdeMacros; const ANames: TArray<string>);
begin
  TAtomicFile.WriteAllText(AMacros.Folder + 'order.txt', string.Join(sLineBreak, ANames) + sLineBreak, True);
end;

procedure TIdeMacros.Refresh;
begin
  if not Assigned(List) then
    Exit;

  var Chosen := Selected;
  var Place := List.SelectedIndex;
  var Shown := Names;
  List.Items.Clear;
  for var Name in Shown do
    List.Items.Add(Name);
  { the chosen one deleted or renamed: the one now in its place }
  var Index := IndexText(Chosen, Shown);
  List.SelectedIndex := if (Index < 0) and (Chosen <> '') then Min(Place, High(Shown)) else Index;
end;

function TIdeMacros.Save(const AName: string): Boolean;
begin
  var Editor := Shell.ActiveEditor;
  Result := GoodName(AName) and Assigned(Editor) and not Editor.MacroIsEmpty;
  if not Result then
    Exit;

  ForceDirectories(Folder);
  Editor.MacroSaveToFile(FileOf(AName));
  var Order := Names;
  if IndexText(AName, Order) < 0 then
    Order := Order + [AName];
  SaveOrder(Self, Order);
  Refresh;
end;

function TIdeMacros.Play(const AName: string; ACount: Integer): Boolean;
begin
  var Editor := Shell.ActiveEditor;
  Result := Assigned(Editor) and GoodName(AName) and TFile.Exists(FileOf(AName)) and (ACount > 0);
  if not Result then
    Exit;

  Editor.MacroLoadFromFile(FileOf(AName));
  for var Time := 1 to ACount do
    Editor.MacroPlay;
end;

function TIdeMacros.Delete(const AName: string): Boolean;
begin
  Result := GoodName(AName) and TFile.Exists(FileOf(AName));
  if not Result then
    Exit;

  TFile.Delete(FileOf(AName));
  SaveOrder(Self, Names);
  Refresh;
end;

function TIdeMacros.Rename(const AName, ANewName: string): Boolean;
begin
  Result := GoodName(AName) and GoodName(ANewName) and TFile.Exists(FileOf(AName)) and not TFile.Exists(FileOf(ANewName));
  if not Result then
    Exit;

  { its place in the order kept }
  var Order := Names;
  TFile.Move(FileOf(AName), FileOf(ANewName));
  for var Index := 0 to High(Order) do
    if SameText(Order[Index], AName) then
      Order[Index] := ANewName;
  SaveOrder(Self, Order);
  Refresh;
end;

function TIdeMacros.Move(const AName: string; ABy: Integer): Boolean;
begin
  var Order := Names;
  var At := IndexText(AName, Order);
  Result := (At >= 0) and (At + ABy >= 0) and (At + ABy <= High(Order));
  if not Result then
    Exit;

  Order[At] := Order[At + ABy];
  Order[At + ABy] := AName;
  SaveOrder(Self, Order);
  Refresh;
  if Assigned(List) then
    List.SelectedIndex := At + ABy;
end;

function TIdeMacros.Import(const AFileName: string): string;
begin
  Result := ChangeFileExt(ExtractFileName(AFileName), '');
  if not (GoodName(Result) and TFile.Exists(AFileName)) then
    Exit('');

  ForceDirectories(Folder);
  if not SameText(ExpandFileName(AFileName), ExpandFileName(FileOf(Result))) then
    TFile.Copy(AFileName, FileOf(Result), True);
  var Order := Names;
  if IndexText(Result, Order) < 0 then
    Order := Order + [Result];
  SaveOrder(Self, Order);
  Refresh;
end;

function TIdeMacros.Export(const AName, AFileName: string): Boolean;
begin
  Result := GoodName(AName) and TFile.Exists(FileOf(AName)) and (AFileName <> '');
  if Result then
    TFile.Copy(FileOf(AName), AFileName, True);
end;

function TIdeMacros.Selected: string;
begin
  Result := '';
  if Assigned(List) and (List.SelectedIndex >= 0) and (List.SelectedIndex < List.Items.Count) then
    Result := List.Items[List.SelectedIndex].Caption;
end;

{ the macros as JSON: [names] }
function NamesDoc(const ANames: TArray<string>): TJsonObject;
begin
  var Items := TJsonArray.Create;
  for var Name in ANames do
    Items.Add(Name);
  Result := JsonObjectOf(['macros', Items]);
end;

procedure TIdeMacros.RegisterCommands;
begin
  var Shell := Self.Shell;
  RegisterCommand('macros.list', function: string begin Result := 'Macros'; end,
    procedure(ACall: TCommandCall) begin ACall.ResultDoc := NamesDoc(Names); end, 'edit', '', '', '', Shell);
  RegisterCommand('macros.save', function: string begin Result := 'Save the recorded macro'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['ok', Save(ACall.ArgText('name'))]);
    end, 'edit', '', '', '', Shell);
  RegisterCommand('macros.play', function: string begin Result := 'Play a macro'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['ok', Play(ACall.ArgText('name'), ACall.ArgInt('count', 1))]);
    end, 'edit', '', '',
    '', Shell);
  RegisterCommand('macros.delete', function: string begin Result := 'Delete a macro'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['ok', Delete(ACall.ArgText('name'))]);
    end, 'edit', '', '', '', Shell);
  RegisterCommand('macros.rename', function: string begin Result := 'Rename a macro'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['ok', Rename(ACall.ArgText('name'), ACall.ArgText('newName'))]);
    end, 'edit', '', '',
    '', Shell);
  RegisterCommand('macros.move', function: string begin Result := 'Move a macro up or down'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['ok', Move(ACall.ArgText('name'), ACall.ArgInt('by', 1))]);
    end, 'edit', '', '',
    '', Shell);
  RegisterCommand('macros.import', function: string begin Result := 'Import a macro file'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['name', Import(ACall.ArgText('path'))]);
    end, 'edit', '', '', '', Shell);
  RegisterCommand('macros.export', function: string begin Result := 'Export a macro file'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['ok', Export(ACall.ArgText('name'), ACall.ArgText('path'))]);
    end, 'edit', '', '',
    '', Shell);
end;

procedure TIdeMacros.ListDblClick(ASender: TObject; AIndex: Integer);
begin
  Play(Selected);
end;

procedure TIdeMacros.BuildMenu;
begin
  List.OnDblClickItem := ListDblClick;
  Shell.SetPanelMenu('macros', procedure(APopup: TPopupMenu)
    begin
      var Name := Selected;
      var Editor := Shell.ActiveEditor;

      APopup.AddItem(SRes(@SMacroLibraryPlay), procedure(ASender: TObject) begin Play(Name); end).Enabled :=
        (Name <> '') and Assigned(Editor);
      APopup.AddItem(SRes(@SMacroLibraryRepeat), procedure(ASender: TObject)
        begin
          var Count := '2';
          if InputQuery(DialogCaption(SRes(@SMacroLibraryRepeat)), SRes(@SPromptMacroCount), Count) then
            Play(Name, StrToIntDef(Count, 0));
        end).Enabled := (Name <> '') and Assigned(Editor);
      APopup.AddSeparator;

      APopup.AddItem(SRes(@SMacroLibrarySave), procedure(ASender: TObject)
        begin
          var NewName := '';
          if InputQuery(DialogCaption(SRes(@SMacroLibrarySave)), SRes(@SPromptMacroName), NewName) then
            Save(Trim(NewName));
        end).Enabled := Assigned(Editor) and not Editor.MacroIsEmpty;
      APopup.AddItem(SRes(@SMacroLibraryRename), procedure(ASender: TObject)
        begin
          var NewName := Name;
          if InputQuery(DialogCaption(SRes(@SMacroLibraryRename)), SRes(@SPromptMacroName), NewName) then
            Rename(Name, Trim(NewName));
        end).Enabled := Name <> '';
      APopup.AddItem(SRes(@SMenuDeleteItem), procedure(ASender: TObject) begin Delete(Name); end).Enabled := Name <> '';
      APopup.AddSeparator;

      var At := IndexText(Name, Names);
      APopup.AddItem(SRes(@SMacroLibraryMoveUp), procedure(ASender: TObject) begin Move(Name, -1); end).Enabled := At > 0;
      APopup.AddItem(SRes(@SMacroLibraryMoveDown), procedure(ASender: TObject) begin Move(Name, 1); end).Enabled :=
        (At >= 0) and (At < High(Names));
      APopup.AddSeparator;

      APopup.AddItem(SRes(@SMacroLibraryImport), procedure(ASender: TObject)
        begin
          var FileDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
          try
            FileDialog.Filter := 'Macro (*.tmac)|*.tmac';
            if FileDialog.Execute(Shell.Handle) then
              Import(FileDialog.FileName);
          finally
            FileDialog.Free;
          end;
        end);
      APopup.AddItem(SRes(@SMacroLibraryExport), procedure(ASender: TObject)
        begin
          var FileDialog := Vcl.Base.Dialogs.TFileSaveDialog.Create(nil);
          try
            FileDialog.Filter := 'Macro (*.tmac)|*.tmac';
            FileDialog.FileName := Name + '.tmac';
            if FileDialog.Execute(Shell.Handle) then
              Export(Name, FileDialog.FileName);
          finally
            FileDialog.Free;
          end;
        end).Enabled := Name <> '';
    end);
end;

end.
