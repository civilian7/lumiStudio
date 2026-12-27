unit IdeThemeEditor;

{ The IDE's theme in use and Tools > Theme Editor: Light, Dark or one of the user's own (IdeThemes: a file each in the
  settings folder's themes\). The chosen one is an option (theme: 'light', 'dark' or a name); the options also keep the
  last theme used in each scheme (lightTheme, darkTheme) - the caption bar's light/dark button changes between those
  two, and a theme whose file is gone or broken is shown as the scheme it belonged to. The editor changes a copy of each
  theme with the IDE behind it following; OK writes them and uses the one shown, Cancel puts back what was. The open API
  (api\theme.json) does the same without the window. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, System.Generics.Collections, System.Json,
  Winapi.Windows, Vcl.WinControls, Vcl.WinForms, Vcl.Controls, Vcl.Direct2D, Vcl.Panel, Vcl.Labels, Vcl.Edit, Vcl.ButtonTypes, Vcl.Buttons,
  Vcl.CheckControls, Vcl.ComboBox, Vcl.ListBox, Vcl.WinXCtrls, Vcl.StatusBar, Vcl.TabControl, Vcl.TextEditor.CodeEditor,
  IdeThemes;
{$ENDREGION}

type
  TThemeWindow = class;

  TIdeThemeEditor = class
  private
    { the user theme's style sheet on the screen ('' a shipped theme) }
    FShownCss: string;
    { the last trouble logged: said once, not at every change of an option }
    FReported: string;
    { the theme options.theme last put on: the event is for a change }
    FApplied: string;
    procedure Report(const AText: string);
    { AName's theme; missing or broken: its scheme's shipped one (AUsable False), the reason logged }
    function Resolve(const AName: string; out AUsable: Boolean): TIdeTheme;
    procedure SetSheet(const ACss: string);
    procedure RegisterEditing;
    procedure RegisterFiles;
    function ThemeDoc(ATheme: TIdeTheme; AAll: Boolean): TJsonObject;
    { the named theme, or the one on the screen (a broken one's: what is shown for it) }
    function CallTheme(const AName: string): TIdeTheme;
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    Store: TThemeStore;
    { the editor while it is open }
    Window: TThemeWindow;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    { the theme of the options on the IDE }
    procedure ApplyOptions;
    { ATheme on the IDE, the options as they are }
    procedure Show(ATheme: TIdeTheme);
    { choose a theme: an option, kept }
    procedure Use(const AName: string);
    { the theme the light/dark button changes to }
    function Counterpart: string;
    { a user's theme renamed, deleted: the options that name it follow }
    procedure Rename(const AName, ANewName: string);
    procedure Delete(const AName: string);
    { a name not used yet: AName, AName 2, ... }
    function FreeName(const AName: string): string;
    { Tools > Theme Editor }
    procedure Execute;
    procedure RegisterCommands;
  end;

  { a theme in the editor: a copy, written with OK }
  TThemeDraft = class
  public
    Theme: TIdeTheme;
    { its file's name when the editor opened ('' a new one) }
    SavedName: string;
    Changed: Boolean;
    destructor Destroy; override;
  end;

  TThemeStep = record
    Draft: TThemeDraft;
    Token: string;
    HadOld, HasNew: Boolean;
    OldColor, NewColor: TColor;
  end;

  { the editor's window: the themes along the top, their colors on the left, real controls and code on the right with
    the pairs whose contrast is low under them }
  TThemeWindow = class(TComponent)
  private
    FArea: TIdeThemeEditor;
    FDrafts: TObjectList<TThemeDraft>;
    FCurrent: TThemeDraft;
    { every color of the current theme as shown }
    FShown: TThemeColors;
    FContrasts: TArray<TThemeContrast>;
    FUndo, FRedo: TArray<TThemeStep>;
    FUpdating: Boolean;
    FSecondary, FLink, FSuccess, FWarning, FDanger: TLabel;
    procedure BuildTop(APanel: TPanel);
    procedure BuildColors(APanel: TPanel);
    procedure BuildPreview(APanel: TPanel);
    procedure FillThemes;
    procedure FillColors;
    procedure ShowSelected;
    { the current theme's colors changed: the IDE, the list, the preview }
    procedure Refresh;
    procedure Change(const AToken: string; ASet: Boolean; AColor: TColor);
    procedure PutBack(const AStep: TThemeStep; AOld: Boolean);
    function AddDraft(ATheme: TIdeTheme): TThemeDraft;
    { another theme of the window has the name }
    function NameTaken(const AName: string; ADraft: TThemeDraft): Boolean;
    { a theme's name asked, and with AWithBase the theme it starts from (ABase); asked again while it cannot be used }
    function AskName(const ACaption: string; var AName, ABase: string; AWithBase: Boolean; ADraft: TThemeDraft): Boolean;
    procedure ThemeChange(Sender: TObject);
    procedure NewClick(Sender: TObject);
    procedure DuplicateClick(Sender: TObject);
    procedure RenameClick(Sender: TObject);
    procedure DeleteClick(Sender: TObject);
    procedure ImportClick(Sender: TObject);
    procedure ExportClick(Sender: TObject);
    procedure SearchChange(ASender: TObject; const AText: string);
    procedure ColorSelect(ASender: TObject; AIndex: Integer);
    procedure ColorDblClick(ASender: TObject; AIndex: Integer);
    procedure ColorDraw(ASender: TObject; ACanvas: TD2DCanvas; AIndex: Integer; const ARect: TRect; ASelected, AHover: Boolean;
      var AHandled: Boolean);
    procedure ContrastSelect(ASender: TObject; AIndex: Integer);
    procedure ContrastDraw(ASender: TObject; ACanvas: TD2DCanvas; AIndex: Integer; const ARect: TRect; ASelected,
      AHover: Boolean; var AHandled: Boolean);
    procedure ValueChange(Sender: TObject);
    procedure ValueExit(Sender: TObject);
    procedure PickClick(Sender: TObject);
    procedure ResetClick(Sender: TObject);
    { Ctrl+Z, Ctrl+Y (Ctrl+Shift+Z) outside the boxes, which have their own }
    procedure DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure UndoClick(Sender: TObject);
    procedure RedoClick(Sender: TObject);
  public
    Dialog: Vcl.WinForms.TWinForm;
    ThemeBox: TComboBox;
    NewButton, DuplicateButton, RenameButton, DeleteButton, ImportButton, ExportButton: TButton;
    Search: TSearchBox;
    Colors: TListBox;
    TokenLabel, ContrastLabel: TLabel;
    ValueBox: TEdit;
    PickButton, ResetButton, UndoButton, RedoButton: TButton;
    Code: TCodeEditor;
    Contrast: TListBox;
    constructor CreateFor(AArea: TIdeThemeEditor; ADialog: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    { a theme shown (light, dark or a user's) }
    procedure SelectTheme(const AName: string);
    procedure SelectColor(const AToken: string);
    function SelectedToken: string;
    { the chosen color's value ('' the base's); False: not a color }
    function SetValue(const AText: string): Boolean;
    { a new theme on ABase's colors, shown }
    procedure NewTheme(const AName, ABase: string);
    procedure Undo;
    procedure Redo;
    { every changed theme written; the name of the one shown }
    function Commit: string;
    property Current: TThemeDraft read FCurrent;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Math, System.Lang, Vcl.Commands, Vcl.Base.Forms, Vcl.Base.Dialogs, Vcl.DialogService, Vcl.Color, Vcl.Styles, Vcl.Themes,
  IdeStrings, IdeMenus, IdeShell, IdeThemeStrings;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeThemeEditorShell = class helper for TIdeThemeEditor
    function Shell: TIdeShell; inline;
  end;

function TIdeThemeEditorShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

{ two decimals, cut: 4.496 is not enough and does not read 4.50 }
function ShownRatio(ARatio: Double): Double;
begin
  Result := Floor(ARatio * 100) / 100;
end;

{ TIdeThemeEditor }

constructor TIdeThemeEditor.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  Store := TThemeStore.Create;
  Store.Folder := TPath.Combine(ExtractFilePath(Shell.RecentFile), 'themes');
end;

destructor TIdeThemeEditor.Destroy;
begin
  Store.Free;
  inherited;
end;

procedure TIdeThemeEditor.Report(const AText: string);
begin
  if AText = FReported then
    Exit;
  FReported := AText;
  if AText <> '' then
    Shell.Log(AText);
end;

function TIdeThemeEditor.Resolve(const AName: string; out AUsable: Boolean): TIdeTheme;
begin
  AUsable := True;
  try
    Result := Store.Load(AName);
    Report(if Result.Problems = nil then '' else SRes(@SThemeProblem, [AName, string.Join('; ', Result.Problems)]));
  except
    on E: EIdeTheme do
    begin
      AUsable := False;
      { the scheme it was last used in }
      var Base := if SameText(AName, Shell.Options.DarkTheme) then DarkThemeName else LightThemeName;
      Report(SRes(@SThemeFallback, [AName, ThemeTitle(Base), E.Message]));
      Result := Store.Load(Base);
    end;
  end;
end;

procedure TIdeThemeEditor.SetSheet(const ACss: string);
begin
  var FileName := ExtractFilePath(ParamStr(0)) + 'data\ide.css';
  var Text := if FileExists(FileName) then TFile.ReadAllText(FileName, TEncoding.UTF8) else '';
  SetAppStyleText(Text + #10 + ACss, FileName);
end;

procedure TIdeThemeEditor.Show(ATheme: TIdeTheme);
begin
  var Css := ATheme.Css;
  var Scheme := if ATheme.Dark then csDark else csLight;
  var SchemeChanges := Vcl.Base.Forms.Application.ColorScheme <> Scheme;
  var SheetChanges := Css <> FShownCss;

  { a sheet applies in its theme's scheme only: with both there the scheme changes without the shipped one between them }
  if SchemeChanges and SheetChanges then
    SetSheet(FShownCss + Css);
  if SchemeChanges then
    Vcl.Base.Forms.Application.ColorScheme := Scheme;
  if SheetChanges then
  begin
    FShownCss := Css;
    SetSheet(Css);
    Vcl.Base.Forms.Application.RestyleForms;
  end;

  if ATheme.Dark <> Vcl.Themes.IsDarkTheme then
    Vcl.Themes.SetTheme(if ATheme.Dark then ttDark else ttLight);
  if SchemeChanges or SheetChanges then
    Shell.UpdateTitleBar;
end;

procedure TIdeThemeEditor.ApplyOptions;
begin
  var Usable: Boolean;
  var Theme := Resolve(Shell.Options.Theme, Usable);
  try
    { the theme of its scheme from now on }
    if Usable then
    begin
      var Light := Shell.Options.LightTheme;
      var Dark := Shell.Options.DarkTheme;
      if Theme.Dark then
      begin
        Dark := Shell.Options.Theme;
        if SameText(Light, Dark) then
          Light := LightThemeName;
      end
      else
      begin
        Light := Shell.Options.Theme;
        if SameText(Light, Dark) then
          Dark := DarkThemeName;
      end;
      if (Light <> Shell.Options.LightTheme) or (Dark <> Shell.Options.DarkTheme) then
      begin
        Shell.Options.LightTheme := Light;
        Shell.Options.DarkTheme := Dark;
        Shell.Settings.SaveOptions;
      end;
    end;

    Show(Theme);
    var Applied := Theme.Name + '|' + Theme.BaseName;
    if (FApplied <> '') and (FApplied <> Applied) then
      EmitEvent('theme.changed', ['name', Theme.Name, 'base', Theme.BaseName]);
    FApplied := Applied;
  finally
    Theme.Free;
  end;
end;

procedure TIdeThemeEditor.Use(const AName: string);
begin
  { what is not there is an error here, not a fallback }
  var Theme := Store.Load(AName);
  try
    Shell.Options.Theme := Theme.Name;
  finally
    Theme.Free;
  end;
  Shell.Settings.SaveOptions;
  Shell.Settings.ApplyOptions;
end;

function TIdeThemeEditor.Counterpart: string;
begin
  var Shipped := if Vcl.Themes.IsDarkTheme then LightThemeName else DarkThemeName;
  Result := if Vcl.Themes.IsDarkTheme then Shell.Options.LightTheme else Shell.Options.DarkTheme;
  if not Store.Exists(Result) or SameText(Result, Shell.Options.Theme) then
    Result := Shipped;
end;

procedure TIdeThemeEditor.Rename(const AName, ANewName: string);
begin
  Store.Rename(AName, ANewName);
  if SameText(Shell.Options.LightTheme, AName) then
    Shell.Options.LightTheme := ANewName;
  if SameText(Shell.Options.DarkTheme, AName) then
    Shell.Options.DarkTheme := ANewName;
  if SameText(Shell.Options.Theme, AName) then
    Shell.Options.Theme := ANewName;
  Shell.Settings.SaveOptions;
end;

procedure TIdeThemeEditor.Delete(const AName: string);
begin
  Store.Delete(AName);
  if SameText(Shell.Options.Theme, AName) then
    Shell.Options.Theme := if SameText(Shell.Options.DarkTheme, AName) then DarkThemeName else LightThemeName;
  if SameText(Shell.Options.LightTheme, AName) then
    Shell.Options.LightTheme := LightThemeName;
  if SameText(Shell.Options.DarkTheme, AName) then
    Shell.Options.DarkTheme := DarkThemeName;
  Shell.Settings.SaveOptions;
end;

function TIdeThemeEditor.FreeName(const AName: string): string;
begin
  Result := AName;
  var Number := 2;
  while Store.Exists(Result) or (Window <> nil) and Window.NameTaken(Result, nil) do
  begin
    Result := AName + ' ' + IntToStr(Number);
    Inc(Number);
  end;
end;

procedure TIdeThemeEditor.Execute;
begin
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdToolsThemeEditor)), dsView);
  try
    Dialog.Constraints.MinWidth := 1000;
    Dialog.Constraints.MinHeight := 600;
    Shell.DialogButtons(Dialog);
    Window := TThemeWindow.CreateFor(Self, Dialog);
    var Chosen := '';
    while Dialog.ShowModal = mrOk do
      try
        Chosen := Window.Commit;
        Break;
      except
        { not written (the disk, a name): the changes stay in the window }
        on E: Exception do
          ShowMessageBox(E.Message, mkError);
      end;
    if Chosen <> '' then
      Use(Chosen)
    else
      ApplyOptions;
  finally
    Window := nil;
    Dialog.Free;
  end;
end;

{ ---- the open API ---- }

function TIdeThemeEditor.CallTheme(const AName: string): TIdeTheme;
begin
  if AName <> '' then
    Exit(Store.Load(AName));
  var Usable: Boolean;
  Result := Resolve(Shell.Options.Theme, Usable);
end;

function TextArray(const ATexts: TArray<string>): TJsonArray;
begin
  Result := TJsonArray.Create;
  for var Text in ATexts do
    Result.Add(Text);
end;

function TIdeThemeEditor.ThemeDoc(ATheme: TIdeTheme; AAll: Boolean): TJsonObject;
begin
  var Own := TJsonObject.Create;
  for var Token in ATheme.Tokens do
  begin
    var Color: TColor;
    if ATheme.TryColor(Token, Color) then
      Own.S[Token] := TColorToWebHex(Color).ToLower;
  end;
  Result := JsonObjectOf(['name', ATheme.Name, 'base', ATheme.BaseName, 'shipped', ATheme.Shipped, 'file',
    if ATheme.Shipped then '' else Store.FileOf(ATheme.Name), 'colors', Own, 'problems', TextArray(ATheme.Problems)]);
  if not AAll then
    Exit;

  var Shown := ATheme.Effective;
  try
    var Every := TJsonObject.Create;
    for var Token in ThemeColorTokenNames do
      Every.S[Token] := TColorToWebHex(Shown[Token]).ToLower;
    Result.O['effective'] := Every;
  finally
    Shown.Free;
  end;
end;

{ an object argument: as it is, or (from a plugin's interface) its text. The caller frees it }
function ObjectArg(ACall: TCommandCall; const AName: string): TJsonObject;
begin
  var Text := if Assigned(ACall.Args) and (ACall.Args.Types[AName] = jdtObject) and (ACall.Args.O[AName] <> nil) then
    ACall.Args.O[AName].ToJSON(True) else ACall.ArgText(AName, '{}');
  Result := ParseJsonObject(Text);
  if Result = nil then
    raise Exception.Create(AName + ': a JSON object of token: color');
end;

procedure TIdeThemeEditor.RegisterEditing;
begin
  RegisterCommand('theme.list', function: string begin Result := 'The IDE''s themes'; end,
    procedure(ACall: TCommandCall)
    begin
      var Themes := TJsonArray.Create;
      for var Name in [LightThemeName, DarkThemeName] do
        Themes.Add(JsonObjectOf(['name', Name, 'base', Name, 'shipped', True, 'colors', 0]));
      for var Name in Store.Names do
        try
          var Theme := Store.Load(Name);
          try
            Themes.Add(JsonObjectOf(['name', Name, 'base', Theme.BaseName, 'shipped', False, 'colors',
              Integer(Length(Theme.Tokens)), 'problems', TextArray(Theme.Problems)]));
          finally
            Theme.Free;
          end;
        except
          on E: EIdeTheme do
            Themes.Add(JsonObjectOf(['name', Name, 'shipped', False, 'broken', True, 'problems', TextArray([E.Message])]));
        end;
      ACall.ResultDoc := JsonObjectOf(['current', Shell.Options.Theme, 'scheme',
        if Vcl.Themes.IsDarkTheme then DarkThemeName else LightThemeName, 'themes', Themes]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('theme.tokens', function: string begin Result := 'The colors of a theme'; end,
    procedure(ACall: TCommandCall)
    begin
      var Tokens := TJsonArray.Create;
      for var Token in ThemeColorTokenNames do
        Tokens.Add(JsonObjectOf(['token', Token, 'group', ThemeGroupOf(Token), 'title', ThemeColorTitle(Token), 'follows',
          ThemeTokenFallback(Token)]));
      ACall.ResultDoc := JsonObjectOf(['tokens', Tokens]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('theme.get', function: string begin Result := 'A theme'; end,
    procedure(ACall: TCommandCall)
    begin
      var Theme := CallTheme(ACall.ArgText('name'));
      try
        ACall.ResultDoc := ThemeDoc(Theme, ACall.ArgText('all', 'false') = 'true');
      finally
        Theme.Free;
      end;
    end, 'tools', '', '', '', Shell);
  RegisterCommand('theme.create', function: string begin Result := 'New theme'; end,
    procedure(ACall: TCommandCall)
    begin
      var Name := Trim(ACall.ArgText('name'));
      var Problem := ThemeNameProblem(Name);
      if Problem <> '' then
        raise EIdeTheme.Create(Problem);
      if Store.Exists(Name) then
        raise EIdeTheme.Create(SRes(@SThemeNameUsed, [Name]));

      var Wanted := ObjectArg(ACall, 'colors');
      try
        var Theme := Store.Load(ACall.ArgText('base', LightThemeName));
        try
          Theme.Name := Name;
          Theme.Shipped := False;
          Theme.SetColors(Wanted);
          Store.Save(Theme);
          ACall.ResultDoc := ThemeDoc(Theme, False);
        finally
          Theme.Free;
        end;
      finally
        Wanted.Free;
      end;
    end, 'tools', '', '', '', Shell);
  RegisterCommand('theme.setColors', function: string begin Result := 'Set a theme''s colors'; end,
    procedure(ACall: TCommandCall)
    begin
      var Wanted := ObjectArg(ACall, 'colors');
      try
        var Theme := Store.Load(ACall.ArgText('name'));
        try
          Theme.SetColors(Wanted);
          Store.Save(Theme);
          ACall.ResultDoc := ThemeDoc(Theme, False);
          if SameText(Shell.Options.Theme, Theme.Name) then
            ApplyOptions;
        finally
          Theme.Free;
        end;
      finally
        Wanted.Free;
      end;
    end, 'tools', '', '', '', Shell);
  RegisterCommand('theme.check', function: string begin Result := 'Check a theme''s contrast'; end,
    procedure(ACall: TCommandCall)
    begin
      var Theme := CallTheme(ACall.ArgText('name'));
      try
        var Pairs := TJsonArray.Create;
        var Low := 0;
        for var Pair in Theme.Contrasts do
        begin
          if not Pair.Enough then
            Inc(Low);
          if not Pair.Enough or (ACall.ArgText('all', 'false') = 'true') then
            Pairs.Add(JsonObjectOf(['text', Pair.Text, 'background', Pair.Back, 'textColor', TColorToWebHex(Pair.TextColor).ToLower,
              'backgroundColor', TColorToWebHex(Pair.BackColor).ToLower, 'ratio', ShownRatio(Pair.Ratio), 'enough', Pair.Enough]));
        end;
        ACall.ResultDoc := JsonObjectOf(['name', Theme.Name, 'low', Low, 'pairs', Pairs]);
      finally
        Theme.Free;
      end;
    end, 'tools', '', '', '', Shell);
end;

procedure TIdeThemeEditor.RegisterFiles;
begin
  RegisterCommand('theme.apply', function: string begin Result := 'Use a theme'; end,
    procedure(ACall: TCommandCall) begin Use(ACall.ArgText('name')); end, 'tools', '', '', '', Shell);
  RegisterCommand('theme.rename', function: string begin Result := 'Rename a theme'; end,
    procedure(ACall: TCommandCall)
    begin
      Rename(ACall.ArgText('name'), Trim(ACall.ArgText('newName')));
      ApplyOptions;
    end, 'tools', '', '', '', Shell);
  RegisterCommand('theme.delete', function: string begin Result := 'Delete a theme'; end,
    procedure(ACall: TCommandCall)
    begin
      Delete(ACall.ArgText('name'));
      ApplyOptions;
    end, 'tools', '', '', '', Shell);
  RegisterCommand('theme.import', function: string begin Result := 'Import a theme'; end,
    procedure(ACall: TCommandCall)
    begin
      var Text := ACall.ArgText('json');
      var FileName := ACall.ArgText('file');
      if Assigned(ACall.Args) and (ACall.Args.Types['json'] = jdtObject) and (ACall.Args.O['json'] <> nil) then
        Text := ACall.Args.O['json'].ToJSON(True);
      if Text = '' then
        Text := TFile.ReadAllText(FileName, TEncoding.UTF8);

      var Theme := TIdeTheme.FromJson(Text, Trim(ACall.ArgText('name')));
      try
        if Theme.Name = '' then
          Theme.Name := TPath.GetFileNameWithoutExtension(FileName);
        if Store.Exists(Theme.Name) and (ACall.ArgText('replace', 'false') <> 'true') then
          raise EIdeTheme.Create(SRes(@SThemeNameUsed, [Theme.Name]));
        Store.Save(Theme);
        ACall.ResultDoc := ThemeDoc(Theme, False);
        if SameText(Shell.Options.Theme, Theme.Name) then
          ApplyOptions;
      finally
        Theme.Free;
      end;
    end, 'tools', '', '', '', Shell);
  RegisterCommand('theme.export', function: string begin Result := 'Export a theme'; end,
    procedure(ACall: TCommandCall)
    begin
      var FileName := ACall.ArgText('file');
      var Theme := Store.Load(ACall.ArgText('name'));
      try
        if FileName <> '' then
          TFile.WriteAllText(FileName, Theme.ToJson, TEncoding.UTF8);
        ACall.ResultDoc := JsonObjectOf(['file', FileName, 'json', Theme.ToJson]);
      finally
        Theme.Free;
      end;
    end, 'tools', '', '', '', Shell);
end;

procedure TIdeThemeEditor.RegisterCommands;
begin
  RegisterEditing;
  RegisterFiles;
end;

{ TThemeDraft }

destructor TThemeDraft.Destroy;
begin
  Theme.Free;
  inherited;
end;

{ TThemeWindow }

constructor TThemeWindow.CreateFor(AArea: TIdeThemeEditor; ADialog: Vcl.WinForms.TWinForm);
begin
  inherited Create(ADialog);
  FArea := AArea;
  Dialog := ADialog;
  Dialog.KeyPreview := True;
  Dialog.OnKeyDown := DialogKeyDown;
  FDrafts := TObjectList<TThemeDraft>.Create;
  for var Name in [LightThemeName, DarkThemeName] + AArea.Store.Names do
    try
      var Draft := AddDraft(AArea.Store.Load(Name));
      Draft.SavedName := Name;
      Draft.Changed := False;
    except
      { a broken file cannot be edited: said, left out }
      on E: EIdeTheme do
        AArea.Report(SRes(@SThemeProblem, [Name, E.Message]));
    end;

  var Top := TPanel.Create(ADialog);
  Top.Parent := ADialog;
  Top.Align := alTop;
  Top.Height := 48;
  BuildTop(Top);

  var Left := TPanel.Create(ADialog);
  Left.Parent := ADialog;
  Left.Align := alLeft;
  Left.Width := 600;
  BuildColors(Left);

  var Right := TPanel.Create(ADialog);
  Right.Parent := ADialog;
  Right.Align := alClient;
  BuildPreview(Right);

  FillThemes;
  SelectTheme(AArea.Shell.Options.Theme);
  if FCurrent = nil then
    SelectTheme(if Vcl.Themes.IsDarkTheme then DarkThemeName else LightThemeName);
end;

destructor TThemeWindow.Destroy;
begin
  FShown.Free;
  FDrafts.Free;
  inherited;
end;

{ AButtons in a row from ALeft, each as wide as its caption asks }
procedure ArrangeButtonRow(const AButtons: array of TButton; ALeft: Integer);
begin
  var Measure := autofree TD2DCanvas.Create;
  Measure.PPI := 96;
  for var Button in AButtons do
  begin
    Measure.SetFont(Button.Font.Name, Button.Font.Size, False);
    Button.SetBounds(ALeft, Button.Top, Max(76, Measure.TextWidth(string(Button.Caption).Replace('&', '')) + 36), Button.Height);
    ALeft := ALeft + Button.Width + 8;
  end;
end;

function NewButtonAt(AParent: TPanel; ACaption: PResStringRec; ALeft, ATop, AWidth: Integer; AClick: TNotifyEvent): TButton;
begin
  Result := TButton.Create(AParent.Owner);
  Result.Parent := AParent;
  Result.Caption := SRes(ACaption);
  Result.SetBounds(ALeft, ATop, AWidth, 28);
  Result.OnClick := AClick;
end;

procedure TThemeWindow.BuildTop(APanel: TPanel);
begin
  ThemeBox := TComboBox.Create(Dialog);
  ThemeBox.Parent := APanel;
  ThemeBox.SetBounds(16, 12, 240, 28);
  ThemeBox.DropDownCount := 16;
  ThemeBox.OnChange := ThemeChange;

  NewButton := NewButtonAt(APanel, @SThemeNew, 268, 12, 116, NewClick);
  DuplicateButton := NewButtonAt(APanel, @SThemeDuplicate, 392, 12, 104, DuplicateClick);
  RenameButton := NewButtonAt(APanel, @SThemeRename, 504, 12, 124, RenameClick);
  DeleteButton := NewButtonAt(APanel, @SThemeDelete, 636, 12, 96, DeleteClick);
  ImportButton := NewButtonAt(APanel, @SThemeImport, 740, 12, 108, ImportClick);
  ExportButton := NewButtonAt(APanel, @SThemeExport, 856, 12, 108, ExportClick);
  ArrangeButtonRow([NewButton, DuplicateButton, RenameButton, DeleteButton, ImportButton, ExportButton], 268);
end;

procedure TThemeWindow.BuildColors(APanel: TPanel);
begin
  var Head := TPanel.Create(Dialog);
  Head.Parent := APanel;
  Head.Align := alTop;
  Head.Height := 40;
  Search := TSearchBox.Create(Dialog);
  Search.Parent := Head;
  Search.SetBounds(16, 4, 568, 28);
  Search.Placeholder := SRes(@SThemeSearch);
  Search.OnTextChanged := SearchChange;

  { the chosen color: its name and value, picked or typed }
  var Foot := TPanel.Create(Dialog);
  Foot.Parent := APanel;
  Foot.Align := alBottom;
  Foot.Height := 80;
  TokenLabel := TLabel.Create(Dialog);
  TokenLabel.Parent := Foot;
  TokenLabel.AutoSize := False;
  TokenLabel.SetBounds(16, 8, 568, 22);
  ValueBox := TEdit.Create(Dialog);
  ValueBox.Parent := Foot;
  ValueBox.SetBounds(16, 38, 96, 28);
  ValueBox.OnChange := ValueChange;
  ValueBox.OnExit := ValueExit;
  PickButton := NewButtonAt(Foot, @SThemePick, 132, 38, 100, PickClick);
  ResetButton := NewButtonAt(Foot, @SThemeReset, 240, 38, 116, ResetClick);
  UndoButton := NewButtonAt(Foot, @SThemeUndo, 364, 38, 88, UndoClick);
  RedoButton := NewButtonAt(Foot, @SThemeRedo, 460, 38, 84, RedoClick);
  ArrangeButtonRow([PickButton, ResetButton, UndoButton, RedoButton], 120);

  var Body := TPanel.Create(Dialog);
  Body.Parent := APanel;
  Body.Align := alClient;
  Colors := TListBox.Create(Dialog);
  Colors.Parent := Body;
  Colors.SetBounds(16, 0, 568, Body.ClientHeight);
  Colors.Anchors := [akLeft, akTop, akRight, akBottom];
  Colors.ItemHeight := 26;
  Colors.OnPaintItem := ColorDraw;
  Colors.OnSelect := ColorSelect;
  Colors.OnDblClickItem := ColorDblClick;
end;

procedure TThemeWindow.BuildPreview(APanel: TPanel);

  function Place(AControl: TWinControl; ALeft, ATop, AWidth, AHeight: Integer): TWinControl;
  begin
    AControl.Parent := APanel;
    AControl.SetBounds(ALeft, ATop, AWidth, AHeight);
    Result := AControl;
  end;

  function TextAt(const AText: string; ALeft, ATop, AWidth: Integer): TLabel;
  begin
    Result := TLabel.Create(Dialog);
    Result.Parent := APanel;
    Result.AutoSize := False;
    Result.SetBounds(ALeft, ATop, AWidth, 22);
    Result.Caption := AText;
  end;

begin
  { real controls, drawn in the theme as every window is }
  var Pages := TTabControl.Create(Dialog);
  Place(Pages, 0, 4, 484, 30);
  for var I := 1 to 3 do
    Pages.Tabs.Add(SRes(@SThemeSampleTab) + ' ' + IntToStr(I));
  Pages.TabIndex := 0;

  TextAt(SRes(@SThemeSampleText), 0, 44, 100);
  FSecondary := TextAt(SRes(@SThemeSampleSecondary), 0, 68, 110);
  FLink := TextAt(ThemeColorTitle('text.link'), 0, 92, 60);
  FSuccess := TextAt(ThemeColorTitle('status.success'), 0, 116, 60);
  FWarning := TextAt(ThemeColorTitle('status.warning'), 60, 116, 60);
  FDanger := TextAt(ThemeColorTitle('status.danger'), 120, 116, 50);

  var Box := TEdit.Create(Dialog);
  Place(Box, 176, 44, 140, 28);
  Box.Text := SRes(@SThemeSampleText);
  var Combo := TComboBox.Create(Dialog);
  Place(Combo, 176, 78, 140, 28);
  for var I := 1 to 3 do
    Combo.Items.Add(SRes(@SThemeSampleItem, [I]));
  Combo.ItemIndex := 0;
  var Check := TCheckBox.Create(Dialog);
  Place(Check, 176, 114, 140, 24);
  Check.Caption := SRes(@SThemeSampleText);
  Check.Checked := True;

  var Items := TListBox.Create(Dialog);
  Place(Items, 330, 44, 154, 94);
  for var I := 1 to 6 do
    Items.Items.Add(SRes(@SThemeSampleItem, [I]));
  Items.SelectedIndex := 1;

  var Primary := NewButtonAt(APanel, @SThemeSampleText, 0, 148, 90, nil);
  Primary.Variant := bvPrimary;
  NewButtonAt(APanel, @SThemeSampleText, 98, 148, 90, nil);
  NewButtonAt(APanel, @SThemeSampleDisabled, 196, 148, 110, nil).Enabled := False;

  Code := TCodeEditor.Create(Dialog);
  Place(Code, 0, 188, 484, 250);
  Code.Anchors := [akLeft, akTop, akRight, akBottom];
  var Language := HighlighterFor('Sample.pas');
  if Language <> '' then
    Code.SetLanguage(Language);
  FArea.Shell.Settings.ApplyEditorOptions(Code, 'Sample.pas');
  Code.MinimapVisible := False;
  Code.Text := string.Join(sLineBreak, ['{$R *.form}', '', 'type', '  TTotal = record', '    Count: Integer;',
    '    Price: Double;', '  end;', '', '// ' + SRes(@SThemePreview), 'function Text(const ATotal: TTotal): string;', 'begin',
    '  if ATotal.Count > 12 then', '    Exit(Format(''%.2f'', [ATotal.Price * 0.9]));',
    '  Result := IntToStr($FF);', 'end;']);
  Code.ReadOnly := True;

  var Status := TStatusBar.Create(Dialog);
  Status.Align := alNone;
  Place(Status, 0, 442, 484, 24);
  Status.Anchors := [akLeft, akRight, akBottom];
  Status.SizeGrip := False;
  var Panel := Status.Panels.Add('text');
  Panel.AutoWidth := True;
  Panel.Text := SRes(@SThemeSampleText);

  ContrastLabel := TextAt('', 0, 474, 484);
  ContrastLabel.Anchors := [akLeft, akRight, akBottom];
  Contrast := TListBox.Create(Dialog);
  Place(Contrast, 0, 500, 484, 118);
  Contrast.Anchors := [akLeft, akRight, akBottom];
  Contrast.ItemHeight := 24;
  Contrast.OnPaintItem := ContrastDraw;
  Contrast.OnSelect := ContrastSelect;
end;

function TThemeWindow.AddDraft(ATheme: TIdeTheme): TThemeDraft;
begin
  Result := TThemeDraft.Create;
  Result.Theme := ATheme;
  Result.Changed := True;
  FDrafts.Add(Result);
end;

function TThemeWindow.NameTaken(const AName: string; ADraft: TThemeDraft): Boolean;
begin
  Result := False;
  for var Draft in FDrafts do
    if (Draft <> ADraft) and SameText(Draft.Theme.Name, AName) then
      Exit(True);
end;

procedure TThemeWindow.FillThemes;
begin
  FUpdating := True;
  try
    ThemeBox.Items.Clear;
    for var Draft in FDrafts do
      ThemeBox.Items.Add(ThemeTitle(Draft.Theme.Name));
    ThemeBox.ItemIndex := FDrafts.IndexOf(FCurrent);
  finally
    FUpdating := False;
  end;
end;

procedure TThemeWindow.SelectTheme(const AName: string);
begin
  for var Draft in FDrafts do
    if SameText(Draft.Theme.Name, AName) then
    begin
      FCurrent := Draft;
      FUpdating := True;
      try
        ThemeBox.ItemIndex := FDrafts.IndexOf(Draft);
      finally
        FUpdating := False;
      end;
      if Colors.Items.Count = 0 then
        FillColors;
      Refresh;
      Exit;
    end;
end;

procedure TThemeWindow.ThemeChange(Sender: TObject);
begin
  if FUpdating or (ThemeBox.ItemIndex < 0) then
    Exit;
  SelectTheme(FDrafts[ThemeBox.ItemIndex].Theme.Name);
end;

procedure TThemeWindow.FillColors;
begin
  var Kept := SelectedToken;
  var Wanted := Trim(Search.Text);
  Colors.Items.BeginUpdate;
  try
    Colors.Clear;
    for var Group in ThemeGroups do
    begin
      var Title := SRes(Group.Title);
      var Headed := False;
      for var Token in ThemeColorTokenNames do
      begin
        if ThemeGroupOf(Token) <> Group.Id then
          Continue;
        var ColorTitle := ThemeColorTitle(Token);
        if (Wanted <> '') and (Pos(Wanted.ToLower, (Token + ' ' + ColorTitle + ' ' + Title).ToLower) = 0) then
          Continue;
        if not Headed then
          Colors.AddGroupHeader(Title).Height := 26;
        Headed := True;
        Colors.AddItem(ColorTitle, Token);
      end;
    end;
  finally
    Colors.Items.EndUpdate;
  end;

  if (Kept <> '') and (Colors.IndexOfValue(Kept) >= 0) then
    SelectColor(Kept)
  else if Colors.Items.Count > 1 then
  begin
    Colors.SelectedIndex := 1;
    { its group's name in sight too }
    Colors.EnsureItemVisible(0);
  end;
end;

procedure TThemeWindow.SearchChange(ASender: TObject; const AText: string);
begin
  FillColors;
  ShowSelected;
end;

function TThemeWindow.SelectedToken: string;
begin
  Result := if (Colors.SelectedIndex >= 0) and (Colors.SelectedIndex < Colors.Items.Count) then
    Colors.Items[Colors.SelectedIndex].Value else '';
end;

procedure TThemeWindow.SelectColor(const AToken: string);
begin
  if (Colors.IndexOfValue(AToken) < 0) and (Search.Text <> '') then
  begin
    Search.SetText('');
    FillColors;
  end;
  var Index := Colors.IndexOfValue(AToken);
  if Index < 0 then
    Exit;
  Colors.SelectedIndex := Index;
  Colors.EnsureItemVisible(Index);
  ShowSelected;
end;

procedure TThemeWindow.ColorSelect(ASender: TObject; AIndex: Integer);
begin
  ShowSelected;
end;

procedure TThemeWindow.ColorDblClick(ASender: TObject; AIndex: Integer);
begin
  if PickButton.Enabled then
    PickClick(nil);
end;

procedure TThemeWindow.ShowSelected;
begin
  if (FCurrent = nil) or (FShown = nil) then
    Exit;
  var Token := SelectedToken;
  var Editable := (Token <> '') and not FCurrent.Theme.Shipped;
  FUpdating := True;
  try
    TokenLabel.Caption := if Token = '' then '' else ThemeColorTitle(Token) + '  (' + Token + ')';
    ValueBox.Text := if Token = '' then '' else TColorToWebHex(FShown[Token]).ToLower;
  finally
    FUpdating := False;
  end;

  var Own: TColor;
  ValueBox.Enabled := Editable;
  PickButton.Enabled := Editable;
  ResetButton.Enabled := Editable and FCurrent.Theme.TryColor(Token, Own);
  UndoButton.Enabled := FUndo <> nil;
  RedoButton.Enabled := FRedo <> nil;
  RenameButton.Enabled := not FCurrent.Theme.Shipped;
  DeleteButton.Enabled := not FCurrent.Theme.Shipped;
end;

procedure TThemeWindow.Refresh;
begin
  FreeAndNil(FShown);
  FShown := FCurrent.Theme.Effective;
  FArea.Show(FCurrent.Theme);

  FSecondary.TextColor := FShown['text.secondary'];
  FLink.TextColor := FShown['text.link'];
  FSuccess.TextColor := FShown['status.success'];
  FWarning.TextColor := FShown['status.warning'];
  FDanger.TextColor := FShown['status.danger'];

  FContrasts := nil;
  for var Pair in FCurrent.Theme.Contrasts do
    if not Pair.Enough then
      FContrasts := FContrasts + [Pair];
  ContrastLabel.Caption := SRes(@SThemeContrast, [Length(FContrasts)]);
  Contrast.Items.BeginUpdate;
  try
    Contrast.Clear;
    for var Pair in FContrasts do
      Contrast.AddItem(SRes(@SThemeContrastRow, [ThemeColorTitle(Pair.Text), ThemeColorTitle(Pair.Back)]), Pair.Text);
  finally
    Contrast.Items.EndUpdate;
  end;

  Colors.Invalidate;
  ShowSelected;
end;

procedure DrawRowBack(ACanvas: TD2DCanvas; const ARect: TRect; AFocused, ASelected, AHover: Boolean);
begin
  if ASelected then
    ACanvas.FillRect(ARect, Theme('accent'), if AFocused then 0.5 else 0.22)
  else if AHover then
    ACanvas.FillRect(ARect, Theme('accent'), 0.12);
end;

procedure TThemeWindow.ColorDraw(ASender: TObject; ACanvas: TD2DCanvas; AIndex: Integer; const ARect: TRect; ASelected,
  AHover: Boolean; var AHandled: Boolean);
begin
  if FShown = nil then
    Exit;
  AHandled := True;
  var Scale := Colors.CurrentPPI / 96;
  var At := function(ALogical: Integer): Integer begin Result := ARect.Left + Round(ALogical * Scale); end;
  var Token := Colors.Items[AIndex].Value;
  var Own: TColor;
  var Changed := FCurrent.Theme.TryColor(Token, Own);
  DrawRowBack(ACanvas, ARect, Colors.Focused, ASelected, AHover);

  var Inset := Round(5 * Scale);
  var Swatch := Rect(At(10), ARect.Top + Inset, At(42), ARect.Bottom - Inset);
  ACanvas.FillRect(Swatch, FShown[Token]);
  ACanvas.DrawRect(Swatch, Theme('border.strong'));

  { what the theme sets itself is bold }
  ACanvas.SetFont(Colors.Font.Name, Colors.Font.Size, Changed);
  ACanvas.DrawTextRect(Rect(At(52), ARect.Top, At(326), ARect.Bottom), Colors.Items[AIndex].Caption, taLeftJustify,
    Theme('text'), 1.0, 0);
  ACanvas.SetFont(Colors.Font.Name, Colors.Font.Size, False);
  ACanvas.DrawTextRect(Rect(At(334), ARect.Top, At(486), ARect.Bottom), Token, taLeftJustify, Theme('text.secondary'), 1.0, 0);
  ACanvas.DrawTextRect(Rect(At(490), ARect.Top, ARect.Right - Round(8 * Scale), ARect.Bottom),
    TColorToWebHex(FShown[Token]).ToLower, taLeftJustify, Theme('text'), 1.0, 0);
end;

procedure TThemeWindow.ContrastDraw(ASender: TObject; ACanvas: TD2DCanvas; AIndex: Integer; const ARect: TRect; ASelected,
  AHover: Boolean; var AHandled: Boolean);
begin
  if AIndex > High(FContrasts) then
    Exit;
  AHandled := True;
  var Pair := FContrasts[AIndex];
  var Scale := Contrast.CurrentPPI / 96;
  DrawRowBack(ACanvas, ARect, Contrast.Focused, ASelected, AHover);

  { the two as they meet }
  var Sample := Rect(ARect.Left + Round(8 * Scale), ARect.Top + Round(3 * Scale), ARect.Left + Round(48 * Scale),
    ARect.Bottom - Round(3 * Scale));
  ACanvas.FillRect(Sample, Pair.BackColor);
  ACanvas.DrawRect(Sample, Theme('border'));
  ACanvas.SetFont(Contrast.Font.Name, Contrast.Font.Size, False);
  ACanvas.DrawTextRect(Sample, 'Aa', taCenter, Pair.TextColor, 1.0, 0);

  var RatioLeft := ARect.Right - Round(64 * Scale);
  ACanvas.DrawTextRect(Rect(Sample.Right + Round(10 * Scale), ARect.Top, RatioLeft, ARect.Bottom),
    Contrast.Items[AIndex].Caption, taLeftJustify, Theme('text'), 1.0, 0);
  ACanvas.DrawTextRect(Rect(RatioLeft, ARect.Top, ARect.Right - Round(8 * Scale), ARect.Bottom), Format('%.2f:1', [ShownRatio(Pair.Ratio)]),
    taRightJustify, Theme('text'), 1.0, 0);
end;

procedure TThemeWindow.ContrastSelect(ASender: TObject; AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex <= High(FContrasts)) then
    SelectColor(FContrasts[AIndex].Text);
end;

procedure TThemeWindow.Change(const AToken: string; ASet: Boolean; AColor: TColor);
begin
  if (AToken = '') or FCurrent.Theme.Shipped then
    Exit;
  var Step := Default(TThemeStep);
  Step.Draft := FCurrent;
  Step.Token := AToken;
  Step.HadOld := FCurrent.Theme.TryColor(AToken, Step.OldColor);
  if ASet then
    FCurrent.Theme.SetColor(AToken, AColor)
  else
    FCurrent.Theme.ResetColor(AToken);
  Step.HasNew := FCurrent.Theme.TryColor(AToken, Step.NewColor);
  if (Step.HadOld = Step.HasNew) and (not Step.HasNew or (Step.OldColor = Step.NewColor)) then
    Exit;

  FUndo := FUndo + [Step];
  FRedo := nil;
  FCurrent.Changed := True;
  Refresh;
end;

function TThemeWindow.SetValue(const AText: string): Boolean;
begin
  var Color: TColor := 0;
  var Emptied := Trim(AText) = '';
  Result := Emptied or TryThemeColor(AText, Color);
  if Result then
    Change(SelectedToken, not Emptied, Color);
end;

procedure TThemeWindow.PutBack(const AStep: TThemeStep; AOld: Boolean);
begin
  FCurrent := AStep.Draft;
  var HasOwn := if AOld then AStep.HadOld else AStep.HasNew;
  if HasOwn then
    FCurrent.Theme.SetColor(AStep.Token, if AOld then AStep.OldColor else AStep.NewColor)
  else
    FCurrent.Theme.ResetColor(AStep.Token);
  FCurrent.Changed := True;
  FillThemes;
  Refresh;
  SelectColor(AStep.Token);
end;

procedure TThemeWindow.Undo;
begin
  if FUndo = nil then
    Exit;
  var Step := FUndo[High(FUndo)];
  SetLength(FUndo, Length(FUndo) - 1);
  FRedo := FRedo + [Step];
  PutBack(Step, True);
end;

procedure TThemeWindow.Redo;
begin
  if FRedo = nil then
    Exit;
  var Step := FRedo[High(FRedo)];
  SetLength(FRedo, Length(FRedo) - 1);
  FUndo := FUndo + [Step];
  PutBack(Step, False);
end;

procedure TThemeWindow.DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if not (ssCtrl in Shift) or (ssAlt in Shift) or ValueBox.Focused or Search.Focused then
    Exit;
  if (Key = Ord('Z')) and not (ssShift in Shift) then
    Undo
  else if (Key = Ord('Y')) or (Key = Ord('Z')) then
    Redo
  else
    Exit;
  Key := 0;
end;

procedure TThemeWindow.UndoClick(Sender: TObject);
begin
  Undo;
end;

procedure TThemeWindow.RedoClick(Sender: TObject);
begin
  Redo;
end;

procedure TThemeWindow.ValueChange(Sender: TObject);
begin
  { a whole #rrggbb at once; other ways to write a color when the box is left }
  if FUpdating then
    Exit;
  var Text := Trim(ValueBox.Text);
  if Text.StartsWith('#') then
    Text := Copy(Text, 2, MaxInt);
  if Length(Text) = 6 then
    SetValue(Text);
end;

procedure TThemeWindow.ValueExit(Sender: TObject);
begin
  if FUpdating or not ValueBox.Enabled then
    Exit;
  { not a color: the one it has }
  if not SetValue(ValueBox.Text) then
    ShowSelected;
end;

procedure TThemeWindow.PickClick(Sender: TObject);
begin
  var Token := SelectedToken;
  if Token = '' then
    Exit;
  var Color := FShown[Token];
  if TDialogService.SelectColor(Color) then
    Change(Token, True, Color);
end;

procedure TThemeWindow.ResetClick(Sender: TObject);
begin
  Change(SelectedToken, False, 0);
end;

function TThemeWindow.AskName(const ACaption: string; var AName, ABase: string; AWithBase: Boolean; ADraft: TThemeDraft): Boolean;
begin
  Result := False;
  var Ask := FArea.Shell.ModalDialog(ACaption, dsSmall);
  try
    var NameLabel := TLabel.Create(Ask);
    NameLabel.Parent := Ask;
    NameLabel.Caption := SRes(@SThemeName);
    var NameBox := TEdit.Create(Ask);
    NameBox.Parent := Ask;
    NameBox.Text := AName;
    NameLabel.FocusControl := NameBox;

    var BaseBox: TComboBox := nil;
    if AWithBase then
    begin
      var BaseLabel := TLabel.Create(Ask);
      BaseLabel.Parent := Ask;
      BaseLabel.Caption := SRes(@SThemeBase);
      BaseBox := TComboBox.Create(Ask);
      BaseBox.Parent := Ask;
      BaseLabel.FocusControl := BaseBox;
      for var Draft in FDrafts do
      begin
        BaseBox.Items.Add(ThemeTitle(Draft.Theme.Name));
        if SameText(Draft.Theme.Name, ABase) then
          BaseBox.ItemIndex := BaseBox.Items.Count - 1;
      end;
    end;

    FArea.Shell.DialogButtons(Ask);
    FArea.Shell.ArrangeDialog(Ask, []);
    Ask.ActiveControl := NameBox;
    while Ask.ShowModal = mrOk do
    begin
      var Name := Trim(NameBox.Text);
      var Problem := ThemeNameProblem(Name);
      if (Problem = '') and NameTaken(Name, ADraft) then
        Problem := SRes(@SThemeNameUsed, [Name]);
      if Problem <> '' then
      begin
        ShowMessageBox(Problem, mkWarning);
        Continue;
      end;

      AName := Name;
      if (BaseBox <> nil) and (BaseBox.ItemIndex >= 0) then
        ABase := FDrafts[BaseBox.ItemIndex].Theme.Name;
      Exit(True);
    end;
  finally
    Ask.Free;
  end;
end;

procedure TThemeWindow.NewTheme(const AName, ABase: string);
begin
  for var Draft in FDrafts do
    if SameText(Draft.Theme.Name, ABase) then
    begin
      var Theme := Draft.Theme.Clone;
      Theme.Name := AName;
      Theme.Shipped := False;
      Theme.Problems := nil;
      AddDraft(Theme);
      Break;
    end;
  FillThemes;
  SelectTheme(AName);
end;

procedure TThemeWindow.NewClick(Sender: TObject);
begin
  var Name := '';
  var Base := FCurrent.Theme.BaseName;
  if AskName(SRes(@SThemeNewTitle), Name, Base, True, nil) then
    NewTheme(Name, Base);
end;

procedure TThemeWindow.DuplicateClick(Sender: TObject);
begin
  var Name := FArea.FreeName(ThemeTitle(FCurrent.Theme.Name) + ' 2');
  var Base := FCurrent.Theme.Name;
  if AskName(SRes(@SThemeDuplicateTitle), Name, Base, False, nil) then
    NewTheme(Name, Base);
end;

procedure TThemeWindow.RenameClick(Sender: TObject);
begin
  var Name := FCurrent.Theme.Name;
  var Base := '';
  if not AskName(SRes(@SThemeRenameTitle), Name, Base, False, FCurrent) or (Name = FCurrent.Theme.Name) then
    Exit;

  { the file at once, as in a folder; the colors changed here still wait for OK }
  if FCurrent.SavedName <> '' then
  begin
    FArea.Rename(FCurrent.SavedName, Name);
    FCurrent.SavedName := Name;
  end;
  FCurrent.Theme.Name := Name;
  FillThemes;
end;

procedure TThemeWindow.DeleteClick(Sender: TObject);
begin
  if ShowMessageBox(SRes(@SThemeDeleteAsk, [FCurrent.Theme.Name]), mkConfirmation, [mbnYes, mbnNo]) <> IDYES then
    Exit;
  var Gone := FCurrent;
  if Gone.SavedName <> '' then
    FArea.Delete(Gone.SavedName);

  { its steps with it }
  var Kept: TArray<TThemeStep> := nil;
  for var Step in FUndo do
    if Step.Draft <> Gone then
      Kept := Kept + [Step];
  FUndo := Kept;
  Kept := nil;
  for var Step in FRedo do
    if Step.Draft <> Gone then
      Kept := Kept + [Step];
  FRedo := Kept;

  var Base := Gone.Theme.BaseName;
  FCurrent := nil;
  FDrafts.Remove(Gone);
  FillThemes;
  SelectTheme(Base);
end;

procedure TThemeWindow.ImportClick(Sender: TObject);
begin
  var FileDialog := autofree TFileOpenDialog.Create(nil);
  FileDialog.Filter := 'JSON (*.json)|*.json';
  if not FileDialog.Execute(Dialog.Handle) then
    Exit;

  var Theme: TIdeTheme := nil;
  try
    Theme := TIdeTheme.FromJson(TFile.ReadAllText(FileDialog.FileName, TEncoding.UTF8), '');
  except
    on E: Exception do
    begin
      ShowMessageBox(SRes(@SThemeNotTheme, [E.Message]), mkError);
      Exit;
    end;
  end;
  if ThemeNameProblem(Theme.Name) <> '' then
    Theme.Name := TPath.GetFileNameWithoutExtension(FileDialog.FileName);
  Theme.Name := FArea.FreeName(if IsShippedTheme(Theme.Name) then Theme.Name + ' 2' else Theme.Name);

  AddDraft(Theme);
  FillThemes;
  SelectTheme(Theme.Name);
  if Theme.Problems <> nil then
    ShowMessageBox(SRes(@SThemeProblem, [Theme.Name, sLineBreak + string.Join(sLineBreak, Theme.Problems)]), mkWarning);
end;

procedure TThemeWindow.ExportClick(Sender: TObject);
begin
  var FileDialog := autofree TFileSaveDialog.Create(nil);
  FileDialog.Filter := 'JSON (*.json)|*.json';
  FileDialog.DefaultExt := 'json';
  FileDialog.FileName := FCurrent.Theme.Name + '.json';
  if FileDialog.Execute(Dialog.Handle) then
    TFile.WriteAllText(FileDialog.FileName, FCurrent.Theme.ToJson, TEncoding.UTF8);
end;

function TThemeWindow.Commit: string;
begin
  { a value typed and Enter pressed: the box was not left }
  ValueExit(nil);
  for var Draft in FDrafts do
    if Draft.Changed and not Draft.Theme.Shipped then
    begin
      FArea.Store.Save(Draft.Theme);
      Draft.SavedName := Draft.Theme.Name;
      Draft.Changed := False;
    end;
  Result := FCurrent.Theme.Name;
end;

end.
