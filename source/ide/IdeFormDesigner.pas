unit IdeFormDesigner;

{ the form designer: forms opened, shown, saved and remade, their text view, undo, selection, the context menu and verbs, align, creation and tab order, and the tool palette with its component templates - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Winapi.Windows, Vcl.Panel, Vcl.Edit, Vcl.Labels, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.FormFile, Vcl.FormFile.Design, Vcl.FormFile.Surface, Vcl.Designer,
  Vcl.PageControl, Vcl.ListBox, Vcl.ListView, Vcl.Bar, Vcl.Style, Vcl.Styles, Vcl.Themes, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe,
  IdeDesignArea, IdeToolPalette, IdeQuickEdit, IdeFileSync, Insight.TermFix, IdeTypes;
{$ENDREGION}

type
  { a list view whose rows are dragged to another place: AMoved after it, with the row's new place (the rows carry
    what they stand for in Data) }
  TListReorder = class(TComponent)
  private
    FMoved: TProc<Integer>;
    procedure Moved(ASender: TObject; AIndex: Integer);
  public
    constructor Create(AList: TListView; const AMoved: TProc<Integer>); reintroduce;
  end;

  { the controls in the order their places give: rows from the top (controls whose tops are within half a height of the row's
    first share it), each row from the left }
  procedure SortByPosition(var AControls: TArray<Vcl.Base.Controls.TControl>);

type
  { the form being designed: a platform form with the style sheet its controls are drawn with (Vcl.Style's scope:
    the IDE's design sheet and the project's app.css), not the IDE's own }
  TDesignSurface = class(TFormSurface, IStyleScope, IThemeScope)
  private
    FStyleSheet: TStyleSheet;
    FStyleText: string;
    FStyleGen: Integer;
    FThemeScope: TThemeScope;
  protected
    { the hover over a data link (database - query - data source): what it is }
    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
  public
    destructor Destroy; override;
    { a system color is the application's theme's, not the IDE's }
    function OwnBackground(out AColor: Vcl.Styles.TStyleColor): Boolean; override;
    function ScopeStyleSheet: TStyleSheet;
    function ScopeStyleGen: Integer;
    { the application's tokens, radius and :root font over the IDE's theme, for this surface's controls }
    function ThemeScope: TThemeScope;
    { the sheet in Vcl.Style's syntax ('' none); its controls drawn again }
    procedure SetStyleText(const AText: string);
    { the sheets (as text) whose tokens, radius and :root font the surface's controls are drawn with; none: the IDE's }
    procedure SetThemeSheets(const ASheets: array of string);
    property StyleText: string read FStyleText;
  end;

  { a frame's }
  TDesignFrameSurface = class(TDesignSurface)
  published
    property Padding;
  end;

  { a TFramelessForm's }
  TDesignFramelessSurface = class(TDesignSurface)
  published
    property CaptionBarHeight;
  end;

  { a form file open in the designer: a window of its own (Delphi 7's floating designer) }
  TDesign = class
    FileName: string;
    Surface: TDesignSurface;
    { the surface's owner, one per design: a component's name is unique among its owner's - two projects' Form1
      open at once (a project group; a new form beside a new application's) clashed when the shell owned them
      all ("Duplicate name: Form1", 2026-12-08) }
    SurfaceOwner: TComponent;
    Designed: TDesignedForm;
    Designer: TFormDesigner;
    Modified: Boolean;
    { its unit's editor tab (Delphi: one tab per unit, Code and Design at its foot), and the window
      over the tab's area the surface lives in; Showing: the design is in front, not the code }
    Page: TPageTabSheet;
    Showing: Boolean;
    { View as Text (Alt+F12): the form file in an editor on the tab, instead of the design }
    TextEditor: TCodeEditor;
    { undo and redo (Ctrl+Z, Shift+Ctrl+Z; d7studio's way): the form text before each change, the form
      remade from it; SavedText is the text now }
    UndoTexts, RedoTexts: TStringList;
    SavedText: string;
    { Delphi's design area on the unit's tab, over its code: its background, the form's frame and title bar
      around the surface (the form at its own size). A control, not a window: the form is drawn by the IDE's
      window, so menus, lists and hints drop over it (GPUI's way) }
    Backdrop: TDesignBackdrop;
    { a data module's design: no controls on it (its unit's class is a TDataModule) }
    IsDataModule: Boolean;
    { the bar above the design: what can be done with what is selected (a data module's with its find box first) }
    ActionBar: Vcl.Panel.TPanel;
    Actions: Vcl.Bar.TToolBar;
    { what the actions were made for: made again only when this changes }
    ActionsFor: string;
    FindEdit: Vcl.Edit.TEdit;
    FindStatus: Vcl.Labels.TLabel;
    { the match selected, of those the text finds }
    FindAt: Integer;
    { the form file as it was read or written last (stamped before the reading): another one is a change made outside
      the designer }
    Stamp: TFileStamp;
    { it changed outside while the design had changes: asked about when saving }
    Conflict: Boolean;
    { the words of its texts the glossary says not to write, and the text they were found in ('': to be looked at again) }
    TermFixes: TArray<TTermFix>;
    TermText: string;
    { the components the unit's fields were last brought in step with: a field of one of these names without a component
      is of one renamed or deleted; any other is the user's }
    FieldNames: TArray<string>;
    destructor Destroy; override;
    { the names of the components now }
    function ComponentNames: TArray<string>;
  end;

  { a design taken out of the designer (TakeOutDesign) to be made again (BringBackDesign) }
  TTakenDesign = record
    FileName, Text: string;
    Page: TPageTabSheet;
    UndoTexts, RedoTexts: TStringList;
    Modified, Showing: Boolean;
    { the file as it was read, and changed outside since; Lock Controls }
    Stamp: TFileStamp;
    Conflict, Locked: Boolean;
    FieldNames: TArray<string>;
  end;

  TIdeFormDesigner = class
  strict private
    FExportedFigma: string;
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    RemakingDesign: Boolean;
    TermsScheduled: Boolean;
    { the designs open now }
    Designs: TArray<TDesign>;
    { the last design used by the structure and inspector }
    LastDesign: TDesign;
    { the designer menu shown last: freed when the next one is made (it was made at every right click and only
      went with the IDE) }
    DesignPopup: TPopupMenu;
    { where it was asked for (screen pixels): a test checks the designer's point against the press }
    DesignPopupAt: TPoint;
    { the tab order dialog while it is open (nil else): for the self-test to look at }
    TabOrderWindow: Vcl.WinForms.TWinForm;
    { Delphi's Quick Edit window, made when first asked for }
    QuickEdit: TQuickEditWindow;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    { the design's form as text: the text view's while it is shown as text (a form with errors only has that: its
      design holds what could be read), else the design's }
    function FormText(ADesign: TDesign): string;
    { the form as text over its tab, the design behind it }
    procedure ShowAsText(ADesign: TDesign; const AText: string);
    { the quick edit window beside ADesigner's selected component }
    procedure ShowQuickEdit(ADesigner: TFormDesigner);
    procedure DesignQuickEdit(Sender: TObject);
    procedure DesignPlaceClassChanged(Sender: TObject);
    procedure DesignPlaced(Sender: TObject; AClass: TClass);
    procedure QuickEditClick(Sender: TObject);
    { a value set in the object inspector: the design changed }
    procedure InspectorValueChanged(Sender: TObject);
    { File > New > Form: Delphi's names (Form2 in Unit3.pas, its variable Form2); the form's name }
    function NewForm: string;
    { a .form file in the designer (its base forms' files from the same folder) }
    function OpenDesign(const AFileName: string): TDesign;
    function ActiveDesign: TDesign;
    function CanPlaceComponent(ADesign: TDesign; AClass: TClass): Boolean;
    function IsNonVisualTemplate(const AName: string): Boolean;
    { the components of the data modules beside AEdited's form (an open one as its design is now): what its
      properties may name as DataModule1.DataSource1 }
    { the active design as a file for the Figma plugin: AFile, '' asks; ExportedFigma: the file written ('' none) }
    procedure ExportFigma(const AFile: string);
    function ExportedFigma: string;
    { the changes the Figma plugin wrote put into the active design, as one step to undo: AFile, '' asks. Returns what
      was changed and what was not taken, a line each ('' cancelled) }
    function ImportFigma(const AFile: string): string;
    procedure UseModule(AEdited: TComponent; const AModuleName: string; AUse: TProc<TComponent>);
    function ModuleMembers(AEdited: TComponent): TArray<TFormModuleMember>;
    { a form file's design from its text (OpenDesign: the file's); AStamp: the file's before the text was read }
    function OpenDesignText(const AFileName, AText: string; const AStamp: TFileStamp): TDesign;
    { Alt+F12: the design as its form file text and back (Delphi's View as Text / View as Form) }
    procedure ToggleFormText;
    /// Opens a form file in its designer with the text view in front and returns that editor, for going to a
    /// line of the file (a build error, a search result). A form not edited yet shows the file's own lines.
    function OpenAsText(const AFileName: string): TCodeEditor;
    { the design made again from AText on its tab, its undo and redo kept; the new design }
    function RemakeDesign(ADesign: TDesign; const AText: string): TDesign;
    { a design out of the designer (its components freed - a package of theirs can be unloaded), its unit's tab
      left; what it was kept: its text now (unsaved changes too), undo and redo, modified, in front }
    function TakeOutDesign(ADesign: TDesign): TTakenDesign;
    { such a design made again from what was kept, on its tab; the new design }
    function BringBackDesign(const ATaken: TTakenDesign): TDesign;
    { ADesign made again from AText, its form with ARename followed; the steps to undo follow it too (the code does not
      go back with them) }
    procedure FollowRename(ADesign: TDesign; const ARename: TFormRename; const AText: string);
    procedure UndoDesign(ADesign: TDesign);
    procedure RedoDesign(ADesign: TDesign);
    procedure SelectAllInDesign(ADesign: TDesign);
    { Delphi's designer menu (right button): Edit, Control, Position, Flip Children, Tab Order, Lock
      Controls, View as Text - the same commands as the Edit menu }
    procedure DesignContextMenu(AScreenX, AScreenY: Integer);
    { the designer menu's items, for the menu and for tests: command ids, '-' a separator, '>Name' a
      submenu begins, '<' it ends }
    function DesignMenuLayout: TArray<string>;
    { the verbs of the design's selected component (its editor's), for the menu and tests }
    function DesignVerbs(ADesign: TDesign): TArray<string>;
    { Delphi's Edit menu dialogs on the design in front: Align (across and down), Size (width and height),
      Scale (percent), Tab Order (the tab stops in order); the choices applied by the Apply* methods }
    procedure AlignDialog;
    procedure CreationOrderDialog;
    procedure TabOrderDialog;
    { GExperts' Replace Components: the selected components' new class, chosen from the form classes (form.replaceClass) }
    procedure ReplaceClassDialog;
    { the selected components' names (not the form's own), in the selection's order }
    function SelectedNames: TArray<string>;
    { the Align dialog's choice: 0 no change; across 1 lefts 2 centers 3 rights 4 space equally 5 center in
      window; down 1 tops 2 centers 3 bottoms 4 space equally 5 center in window }
    procedure ApplyAlign(AAcross, ADown: Integer);
    procedure ApplyTabOrder(const AOrder: TArray<Vcl.Base.Controls.TControl>);
    { the design on a tab, in front or not }
    function DesignOnPage(APage: TPageTabSheet): TDesign;
    procedure PlaceDesigns;
    { the bar over a design: its actions follow the selection, a data module's has a find box }
    procedure CreateActionBar(ADesign: TDesign);
    procedure ScheduleActions;
    { the open designs' words to avoid looked at again and marked, when what runs now is over }
    procedure ScheduleTerms;
    procedure BuildActions(ADesign: TDesign);
    procedure AddCommandButton(ADesign: TDesign; const ACommandId, AIcon: string);
    { the data link mode chosen from the bar: the option, kept, applied to the open designs }
    function LinkModeAction(AMode: Integer): TProc;
    procedure AddVerbButtons(ADesign: TDesign; AComponent: TComponent);
    procedure FindInDesign(ADesign: TDesign; AStep: Integer);
    function DesignOfFind(AEdit: TObject): TDesign;
    procedure ModuleFindChange(ASender: TObject);
    procedure ModuleFindKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    { the design's style sheet: Tools > Options' design style sheet with the project's app.css over it, for the
      SC controls on the form (the IDE's own look stays) }
    procedure ApplyDesignStyles(ADesign: TDesign);
    { a file saved in an editor: a style sheet (app.css, the design sheet) restyles the open designs }
    procedure FileSaved(const AFileName: string);
    procedure ToggleFormUnit;
    { the component of the editor's form that its caret is on: the first name of what is written there (Button1 of
      Self.Button1.Caption), else the one with the event that name handles (TForm1.Button1Click) }
    function ComponentAt(AEditor: TCodeEditor; out AName, AClass: string): Boolean;
    { the form's design in front with that component selected (shown as text: the caret on it) }
    function ShowComponent(const AFormFile, AName: string): Boolean;
    { the design's selected component in the inspector (the form itself when none is) }
    procedure InspectSelection(ADesign: TDesign);
    { the tab's form shown as text (Alt+F12) and in front of its code: the design side, as Delphi's }
    function FormTextShowing: Boolean;
    { the form's file has nothing another program wrote since, or the user says to write over it }
    function MaySaveDesign(ADesign: TDesign): Boolean;
    procedure SaveDesign(ADesign: TDesign);
    { a typing in a form's text (View as Text): its design is modified (saved as that text) }
    procedure FormTextChanged(Sender: TObject);
    { the open forms whose files changed outside the designer (another editor, git): made again from the file when
      they have no changes of their own (their text too, when shown as text); one with changes is kept }
    procedure CheckFormFiles;
    procedure DesignSelected(Sender: TObject);
    procedure DesignChanged(Sender: TObject);
    procedure DesignNavigatorClose(Sender: TObject);
    { a toolbar's button is selected by itself on a click, as Delphi's TToolButton: the inspector shows it }
    function ScaleOfDesigner(ASender: TObject): Single;
    function DesignItemAt(ASender: TObject; AControl: Vcl.Base.Controls.TControl; AX, AY: Single): TObject;
    function DesignItemRect(ASender: TObject; AControl: Vcl.Base.Controls.TControl; AItem: TObject; out ALeft, ATop,
      AWidth, AHeight: Single): Boolean;
    { double click on a component: its default event's handler (Delphi) - declared in the
      form class, an empty body in the unit, the event in the form file, the caret in the body }
    procedure DesignDefaultAction(Sender: TObject);
    procedure DesignCreateEvent(Sender: TObject; AComponent: TComponent; const AEventName: string);
    procedure DesignEditProperty(Sender: TObject; AComponent: TComponent; const APropertyName: string);
    procedure DesignDroppedReferences(ASender: TObject; const AReferences: TArray<string>);
    function DesignOf(AComponent: TComponent): TDesign;
    { the palette: a class picked, the next click on the form places it (Delphi) }
    procedure PalettePick(ASender: TObject; AClass: TClass);
    { The palette's arrow, and Esc in it: the next click on the form selects, nothing is placed. }
    procedure PalettePointer(ASender: TObject);
    procedure PaletteMenu(ASender: TObject; AX, AY: Integer);
    { a component dragged from the palette onto the form in front: placed where it was let go (in the control
      there that takes others, else the form) }
    procedure PaletteDrop(ASender: TObject; AClass: TClass; const AScreenPoint: TPoint);
    { Component > Create Component Template (Delphi's): the design's selection, as form text, kept under a name
      in TemplatesFolder (Name.form, its page and icon in Name.json) and shown on the palette's page APage
      (Templates when '') with the icon of the component class AIconClass ('' its letter); False when nothing is
      selected }
    function CreateComponentTemplate(ADesign: TDesign; const AName: string; const APage: string = '';
      const AIconClass: string = ''): Boolean;
    { a template placed on the design (as a paste); False when there is no such template or no design }
    function PlaceComponentTemplate(ADesign: TDesign; const AName: string): Boolean;
    procedure PaletteTemplate(ASender: TObject; const AName: string);
    { the templates in TemplatesFolder onto the palette }
    procedure LoadComponentTemplates;
    procedure KeepPaletteUsage;
    { the form class's fields follow the form (Delphi adds one per component it places), the
      components' units in uses }
    { the unit's fields as the form's components (added, renamed, deleted); AToDisk: written (saving) - else
      only its editor when it is open }
    procedure SyncFormFields(ADesign: TDesign; AToDisk: Boolean = True);
    { the component classes a form file can use (Vcl.FormFile's registry) }
    procedure FillPalette;
    { the palette: Enter or a double click adds the class to the form (Delphi) }
    procedure PalettePlace(ASender: TObject; AClass: TClass);
  end;

{ a component's class and its ancestors' names, its own first: what a plugin's verbs are registered for }
function ClassChainOf(AComponent: TComponent): TArray<string>;
{ form text with the component AName of another class: its block's header names ANewClass, the properties
  ANewClass has not (the first part of a path; Bounds, ClientSize, DesignPosition kept) left out - ADropped
  their names; what is inside it (child components) stays. An exception when there is no such component }
function ReplaceFormClassText(const AText, AName: string; ANewClass: TClass; out ADropped: TArray<string>): string;

{ GExperts' Components to Code: the named components of a form text (their children too) as the Pascal code that
  makes them at run time - Create(Self), Parent (AIsControl says which are controls: a nested one's parent is the
  block around it, a top one's Self), the properties and events of their blocks (Bounds as SetBounds, ClientSize as
  ClientWidth / ClientHeight, a multi-line text joined with sLineBreak, an object value's properties by their
  path); a collection, a file() value and other groups left as comments. ADeclarations: the fields' lines }
function FormComponentsCode(const AText: string; const ANames: TArray<string>; const AIsControl: TFunc<string, Boolean>;
  out ADeclarations: string): string;
{ a unit's form class with the field AName of the type ATypeName ("A, B: TButton" split); False: no such field }
function RetypeFormField(var AText: string; const AFormClass, AName, ATypeName: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.StrUtils, System.UITypes, System.TypInfo, System.Async, Vcl.Base.ExtCtrls, Vcl.IdeServices, Vcl.Buttons, System.Lang,
  Vcl.Commands, Vcl.ComboBox, System.RegularExpressions, System.Json, System.AtomicFile, IdeRefactor, IdeShell, IdeStrings, IdeFiles,
  IdeMenus, IdeDesignApi, IdeFormSearch, Vcl.Controls, Vcl.BarBase, System.Math, Insight.Lexer, LumiFormBases, IdeTermFix, LumiNewUnit, Vcl.FormFigma, Vcl.Base.Dialogs, LumiFigma;
{$ENDREGION}

procedure SortByPosition(var AControls: TArray<Vcl.Base.Controls.TControl>);
begin
  { by top first }
  for var Outer := 1 to High(AControls) do
    for var Inner := Outer downto 1 do
    begin
      if AControls[Inner - 1].Top <= AControls[Inner].Top then
        Break;
      var Swap := AControls[Inner - 1];
      AControls[Inner - 1] := AControls[Inner];
      AControls[Inner] := Swap;
    end;
  { then each row (the controls beside the row's first) by left }
  var RowStart := 0;
  while RowStart <= High(AControls) do
  begin
    var Anchor := AControls[RowStart];
    var RowEnd := RowStart;
    while (RowEnd < High(AControls)) and (AControls[RowEnd + 1].Top < Anchor.Top + Anchor.Height / 2) do
      Inc(RowEnd);
    for var Outer := RowStart + 1 to RowEnd do
      for var Inner := Outer downto RowStart + 1 do
      begin
        if AControls[Inner - 1].Left <= AControls[Inner].Left then
          Break;
        var Swap := AControls[Inner - 1];
        AControls[Inner - 1] := AControls[Inner];
        AControls[Inner] := Swap;
      end;
    RowStart := RowEnd + 1;
  end;
end;

constructor TListReorder.Create(AList: TListView; const AMoved: TProc<Integer>);
begin
  inherited Create(AList);
  FMoved := AMoved;
  AList.AllowDragReorder := True;
  AList.OnItemMoved := Moved;
end;

procedure TListReorder.Moved(ASender: TObject; AIndex: Integer);
begin
  FMoved(AIndex);
end;

type
  { SetDesigning is protected }
  TDesigningComponent = class(TComponent);
  { DesignItemAt is protected: a control's inner element (a toolbar's button) at a point }
  TItemControl = class(Vcl.Controls.TCustomControl);

type
  { a verb's menu item: runs the selected component's verb (an editor made for the click) }
  TVerbHolder = class(TComponent)
  public
    Design: TFormDesigner;
    Index: Integer;
    { the sub item's indexes under the verb's item (PrepareItem); none: the verb itself }
    Path: TArray<Integer>;
    procedure Click(Sender: TObject);
  end;

type
  { a plugin's verb's menu item (IComponentVerbProvider) }
  TPluginVerbHolder = class(TComponent)
  public
    Verb: TPluginVerb;
    ClassName, ComponentName: string;
    procedure Click(Sender: TObject);
  end;

procedure TPluginVerbHolder.Click(Sender: TObject);
begin
  RunPluginVerb(Verb, ClassName, ComponentName);
end;

function ClassChainOf(AComponent: TComponent): TArray<string>;
begin
  Result := nil;
  var Current: TClass := AComponent.ClassType;
  while Assigned(Current) do
  begin
    Result := Result + [string(Current.ClassName)];
    Current := Current.ClassParent;
  end;
end;

procedure TVerbHolder.Click(Sender: TObject);
begin
  { a non-visual component is selected as its tile: its editor is the component's (the menu's verbs came from it) }
  var Editor := GetComponentEditor(Design.ComponentOf(Design.Selected), Design);
  if Assigned(Editor) then
    try
      if Length(Path) = 0 then
        Editor.ExecuteVerb(Index)
      else
      begin
        { a sub item: PrepareItem's again (the editor of the menu is gone), down the path to it }
        var Root := TVerbItem.Create(Editor.GetVerb(Index));
        try
          Editor.PrepareItem(Index, Root);
          var Item := Root;
          for var Step in Path do
            Item := Item[Step];
          if Assigned(Item.OnClick) then
            Item.OnClick();
        finally
          Root.Free;
        end;
      end;
    finally
      Editor.Free;
    end;
end;

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeFormDesignerShell = class helper for TIdeFormDesigner
    function Shell: TIdeShell; inline;
  end;

function TIdeFormDesignerShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

function TDesign.ComponentNames: TArray<string>;
begin
  Result := nil;
  for var I := 0 to Surface.ComponentCount - 1 do
    if Surface.Components[I].Name <> '' then
      Result := Result + [Surface.Components[I].Name];
end;

destructor TDesign.Destroy;
begin
  Designer.OnSelect := nil;
  Designer.OnChange := nil;
  Surface.Designer := nil;
  Designer.Free;
  Designed.Free;
  Surface.Free;
  SurfaceOwner.Free;
  Backdrop.Free;
  { the bar's items would free the find box and its count, which the bar's panel owns and frees too }
  if Assigned(Actions) then
    for var I := 0 to Actions.Items.Count - 1 do
      Actions.Items[I].Control := nil;
  ActionBar.Free;
  TextEditor.Free;
  UndoTexts.Free;
  RedoTexts.Free;
  inherited Destroy;
end;

var
  { the designer the object inspector asks for other modules' components (Vcl.FormFile's FormModuleMembers) }
  ModulesDesigner: TIdeFormDesigner;

function DesignModuleMembers(AEdited: TComponent): TArray<TFormModuleMember>;
begin
  Result := if Assigned(ModulesDesigner) then ModulesDesigner.ModuleMembers(AEdited) else nil;
end;

{ AUnitFile declares a data module }
function IsDataModuleUnit(const AUnitFile: string): Boolean;
begin
  Result := FileExists(AUnitFile) and
    LowerCase(TFile.ReadAllText(AUnitFile, TEncoding.UTF8)).Replace(' ', '').Contains('=class(tdatamodule)');
end;

procedure DesignModuleUse(AEdited: TComponent; const AModuleName: string; AUse: TProc<TComponent>);
begin
  if Assigned(ModulesDesigner) then
    ModulesDesigner.UseModule(AEdited, AModuleName, AUse);
end;

procedure TIdeFormDesigner.UseModule(AEdited: TComponent; const AModuleName: string; AUse: TProc<TComponent>);
begin
  var Design := ActiveDesign;
  if (Design = nil) or ((AEdited <> Design.Surface) and (AEdited.Owner <> Design.Surface)) then
    Exit;
  for var FileName in TDirectory.GetFiles(ExtractFilePath(Design.FileName), '*.form') do
  begin
    if SameText(FileName, Design.FileName) or not IsDataModuleUnit(ChangeFileExt(FileName, '.pas')) then
      Continue;
    { as open, with what is not yet saved }
    var Text := '';
    for var Open in Designs do
      if SameText(Open.FileName, FileName) then
        Text := FormText(Open);
    if Text = '' then
      Text := TFile.ReadAllText(FileName, TEncoding.UTF8);
    var Members := autofree TStringList.Create;
    var ModuleName := '';
    ParseFormMembers(Text, ModuleName, Members);
    if not SameText(ModuleName, AModuleName) then
      Continue;

    var Root: TComponent := Vcl.Base.ExtCtrls.TDataModule.CreateNew(nil);
    var Folder := Shell.WorkingFolder;
    if Folder = '' then
      Folder := if Shell.FFolder <> '' then Shell.FFolder else ExtractFilePath(FileName);
    DesignLoadingFolder := Folder;
    try
      TDesigningComponent(Root).SetDesigning(True);
      var Designed := autofree TDesignedForm.Create(Root, Text, FileName, []);
      AUse(Root);
    finally
      Root.Free;
      DesignLoadingFolder := '';
    end;
    Exit;
  end;
end;

procedure TIdeFormDesigner.ExportFigma(const AFile: string);
begin
  FExportedFigma := '';
  var Design := ActiveDesign;
  if Design = nil then
    Exit;
  var FileName := AFile;
  if FileName = '' then
  begin
    var Dialog := autofree Vcl.Base.Dialogs.TFileSaveDialog.Create(nil);
    Dialog.Filter := 'Figma (*.lumifigma.json)|*.lumifigma.json';
    Dialog.DefaultExt := 'json';
    Dialog.FileName := ChangeFileExt(Design.FileName, '.lumifigma.json');
    if not Dialog.Execute(Shell.Handle) then
      Exit;
    FileName := Dialog.FileName;
  end;
  TFile.WriteAllText(FileName, FormAsFigmaJson(Design.Designer.Form), TEncoding.UTF8);
  FExportedFigma := FileName;
  Shell.Log(SRes(@SExportFigmaDone, [FileName, ExtractFilePath(ParamStr(0)) + 'data\figma\manifest.json']));
end;

function TIdeFormDesigner.ExportedFigma: string;
begin
  Result := FExportedFigma;
end;

function TIdeFormDesigner.ImportFigma(const AFile: string): string;
begin
  Result := '';
  var Design := ActiveDesign;
  if Design = nil then
    Exit;
  var FileName := AFile;
  if FileName = '' then
  begin
    var Dialog := autofree Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
    Dialog.Filter := 'Figma (*.lumifigma-changes.json)|*.json';
    if not Dialog.Execute(Shell.Handle) then
      Exit;
    FileName := Dialog.FileName;
  end;
  var Before := FormText(Design);
  var Report: TArray<string>;
  var After := ApplyFigmaChanges(Before, TFile.ReadAllText(FileName, TEncoding.UTF8), Report);
  Result := string.Join(sLineBreak, Report);
  for var Line in Report do
    Shell.Log(Line);
  if After = Before then
  begin
    Shell.Log(SRes(@SImportFigmaNothing));
    Exit;
  end;
  if Assigned(Design.TextEditor) then
    Design.TextEditor.Text := After
  else
  begin
    Design.UndoTexts.Add(Before);
    Design.RedoTexts.Clear;
    RemakeDesign(Design, After).Modified := True;
  end;
end;

destructor TIdeFormDesigner.Destroy;
begin
  if ModulesDesigner = Self then
    ModulesDesigner := nil;
  inherited Destroy;
end;

function TIdeFormDesigner.ModuleMembers(AEdited: TComponent): TArray<TFormModuleMember>;
begin
  Result := nil;
  var Design := ActiveDesign;
  if (Design = nil) or ((AEdited <> Design.Surface) and (AEdited.Owner <> Design.Surface)) then
    Exit;
  for var FileName in TDirectory.GetFiles(ExtractFilePath(Design.FileName), '*.form') do
  begin
    if SameText(FileName, Design.FileName) or not IsDataModuleUnit(ChangeFileExt(FileName, '.pas')) then
      Continue;
    var Text := '';
    for var Open in Designs do
      if SameText(Open.FileName, FileName) then
        Text := FormText(Open);
    if Text = '' then
      Text := TFile.ReadAllText(FileName, TEncoding.UTF8);
    var Members := TStringList.Create;
    try
      var ModuleName := '';
      ParseFormMembers(Text, ModuleName, Members);
      for var I := 0 to Members.Count - 1 do
      begin
        var Member: TFormModuleMember;
        Member.Reference := ModuleName + '.' + Members.Names[I];
        Member.ComponentClass := GetClass(Members.ValueFromIndex[I]);
        if Assigned(Member.ComponentClass) then
          Result := Result + [Member];
      end;
    finally
      Members.Free;
    end;
  end;
end;

constructor TIdeFormDesigner.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  ModulesDesigner := Self;
  FormModuleMembers := DesignModuleMembers;
  FormModuleUse := DesignModuleUse;
end;

procedure TIdeFormDesigner.KeepPaletteUsage;
begin
  { the window's place too: its last state for the next start }
  var Place := Shell.WindowPlaceText;
  if Place <> '' then
    Shell.Options.WindowPlace := Place;
  Shell.Settings.PaletteToOptions;
  Shell.Settings.SaveOptions;
end;

function TIdeFormDesigner.OpenDesign(const AFileName: string): TDesign;
begin
  for var Open in Designs do
    if SameText(Open.FileName, AFileName) then
    begin
      Shell.Tabs.ActivePage := Open.Page;
      if Assigned(Open.TextEditor) then
      begin
        Open.TextEditor.Visible := True;
        Open.TextEditor.BringToFront;
      end
      else
      begin
        Open.Showing := True;
      end;
      LastDesign := Open;
      PlaceDesigns;
      Shell.RefreshStructure;
      Exit(Open);
    end;
  { before the text: a write between the two is seen as a change }
  var Stamp := StampOf(AFileName);
  Result := OpenDesignText(AFileName, TFile.ReadAllText(AFileName, TEncoding.UTF8), Stamp);
end;

procedure TIdeFormDesigner.ToggleFormText;
begin
  var Design := DesignOnPage(Shell.Tabs.ActivePage);
  if Design = nil then
    Exit;
  if Design.TextEditor = nil then
  begin
    { the form as text: an editor over the tab, the design hidden }
    if Design.Showing then
      ShowAsText(Design, Design.Designer.Save);
    Exit;
  end;
  { back to the form: made again from the text (it is not saved - the design is modified); the step can
    be undone }
  var Text := Design.TextEditor.Text;
  { modified only when it was or the text was typed in (FormTextChanged): back unchanged it is as it was (a
    change of the file outside is taken then) }
  var WasModified := Design.Modified;
  FreeAndNil(Design.TextEditor);
  Design.UndoTexts.Add(Design.SavedText);
  Design.RedoTexts.Clear;
  RemakeDesign(Design, Text).Modified := WasModified;
end;

function TIdeFormDesigner.OpenAsText(const AFileName: string): TCodeEditor;
begin
  var Design := OpenDesign(AFileName);
  if Design = nil then
    Exit(nil);
  { (the designer writes the text anew: the line numbers are the file's only when it is the file's own text) }
  if Design.TextEditor = nil then
    ShowAsText(Design, if Design.Modified then Design.Designer.Save else TFile.ReadAllText(AFileName, TEncoding.UTF8));
  Result := Design.TextEditor;
end;

function TIdeFormDesigner.FormText(ADesign: TDesign): string;
begin
  Result := if Assigned(ADesign.TextEditor) then ADesign.TextEditor.Text else ADesign.Designer.Save;
end;

procedure TIdeFormDesigner.ShowAsText(ADesign: TDesign; const AText: string);
begin
  ADesign.TextEditor := TCodeEditor.Create(Shell);
  ADesign.TextEditor.Parent := ADesign.Page;
  ADesign.TextEditor.Align := alClient;
  { coloured as a .form file opened as text is (Highlighters\Lumi Form.json) }
  var FormLanguage := HighlighterFor(ADesign.FileName);
  if FormLanguage <> '' then
    ADesign.TextEditor.SetLanguage(FormLanguage);
  ADesign.TextEditor.Text := AText;
  ADesign.TextEditor.OnChange := FormTextChanged;
  ADesign.TextEditor.BringToFront;
  ADesign.Showing := False;
  PlaceDesigns;
  if ADesign.TextEditor.CanFocus then
    ADesign.TextEditor.SetFocus;
end;

function TIdeFormDesigner.TakeOutDesign(ADesign: TDesign): TTakenDesign;
begin
  Result := Default(TTakenDesign);
  Result.FileName := ADesign.FileName;
  Result.Text := FormText(ADesign);
  Result.Page := ADesign.Page;
  Result.Modified := ADesign.Modified;
  Result.Showing := ADesign.Showing;
  Result.Stamp := ADesign.Stamp;
  Result.Conflict := ADesign.Conflict;
  Result.Locked := ADesign.Designer.Locked;
  Result.FieldNames := ADesign.FieldNames + ADesign.ComponentNames;
  Result.UndoTexts := ADesign.UndoTexts;
  Result.RedoTexts := ADesign.RedoTexts;
  ADesign.UndoTexts := nil;
  ADesign.RedoTexts := nil;
  var Kept: TArray<TDesign> := nil;
  for var Open in Designs do
    if Open <> ADesign then
      Kept := Kept + [Open];
  Designs := Kept;
  if LastDesign = ADesign then
    LastDesign := nil;
  Shell.Inspector.Component := nil;
  ADesign.Free;
end;

function TIdeFormDesigner.BringBackDesign(const ATaken: TTakenDesign): TDesign;
begin
  Shell.Tabs.ActivePage := ATaken.Page;
  RemakingDesign := True;
  try
    Result := OpenDesignText(ATaken.FileName, ATaken.Text, ATaken.Stamp);
  finally
    RemakingDesign := False;
  end;
  Result.UndoTexts.Free;
  Result.RedoTexts.Free;
  Result.UndoTexts := ATaken.UndoTexts;
  Result.RedoTexts := ATaken.RedoTexts;
  if Result.UndoTexts = nil then
    Result.UndoTexts := TStringList.Create;
  if Result.RedoTexts = nil then
    Result.RedoTexts := TStringList.Create;
  Result.Modified := ATaken.Modified;
  Result.Conflict := ATaken.Conflict;
  Result.Designer.Locked := ATaken.Locked;
  Result.FieldNames := ATaken.FieldNames;
  { the code was in front: it stays }
  if not ATaken.Showing then
  begin
    Result.Showing := False;
    PlaceDesigns;
  end;
end;

procedure TIdeFormDesigner.FollowRename(ADesign: TDesign; const ARename: TFormRename; const AText: string);
begin
  var Histories: TArray<TStringList> := [ADesign.UndoTexts, ADesign.RedoTexts];
  for var Steps in Histories do
    for var Index := 0 to Steps.Count - 1 do
    begin
      var Parts := Steps[Index].Split([#0]);
      Parts[0] := RenamedInForm(ARename, Parts[0]);
      Steps[Index] := string.Join(#0, Parts);
    end;
  if Assigned(ADesign.TextEditor) then
  begin
    ReplaceEditorText(ADesign.TextEditor, AText);
    ADesign.Modified := True;
    Exit;
  end;
  var Page := Shell.Tabs.ActivePage;
  var Focused := Shell.ActiveControl;
  var Taken := TakeOutDesign(ADesign);
  Taken.Text := AText;
  Taken.Modified := True;
  { its components by their new names }
  if ARename.Kind = frComponent then
    for var Index := 0 to High(Taken.FieldNames) do
      if SameText(Taken.FieldNames[Index], ARename.OldName) then
        Taken.FieldNames[Index] := ARename.NewName;
  BringBackDesign(Taken);
  Shell.Tabs.ActivePage := Page;
  if Assigned(Focused) and Focused.CanFocus then
    Focused.SetFocus;
end;

function TIdeFormDesigner.RemakeDesign(ADesign: TDesign; const AText: string): TDesign;
begin
  var Taken := TakeOutDesign(ADesign);
  Taken.Text := AText;
  Taken.Showing := True;
  Result := BringBackDesign(Taken);
  Result.Modified := True;
end;

procedure TIdeFormDesigner.UndoDesign(ADesign: TDesign);
begin
  if (ADesign = nil) or (ADesign.UndoTexts.Count = 0) then
    Exit;
  var NamesBefore := Shell.ManualArea.NamesOf(ADesign.Surface);
  var Parts := ADesign.UndoTexts[ADesign.UndoTexts.Count - 1].Split([#0]);
  ADesign.UndoTexts.Delete(ADesign.UndoTexts.Count - 1);
  var Unit_ := ChangeFileExt(ADesign.FileName, '.pas');
  if Length(Parts) >= 3 then
  begin
    var CaretAfter := if Length(Parts) >= 4 then Parts[3] else '';
    ADesign.RedoTexts.Add(ADesign.SavedText + #0 + Parts[1] + #0 + Parts[2] + #0 + CaretAfter);
    { the unit back too - unless it was changed since (then the code stays, the form goes back); the caret stays on
      its text }
    if SameCode(Shell.UnitText(Unit_), Parts[2]) then
      Shell.SetUnitText(Unit_, Parts[1], False, True);
  end
  else
    ADesign.RedoTexts.Add(ADesign.SavedText);
  { the fields as the form now is (a component put on and undone: its field goes) }
  var Remade := RemakeDesign(ADesign, Parts[0]);
  SyncFormFields(Remade, False);
  Shell.ManualArea.FormRemade(Remade.Designed.FormClassName, NamesBefore, Remade.Surface);
end;

procedure TIdeFormDesigner.RedoDesign(ADesign: TDesign);
begin
  if (ADesign = nil) or (ADesign.RedoTexts.Count = 0) then
    Exit;
  var NamesBefore := Shell.ManualArea.NamesOf(ADesign.Surface);
  var Parts := ADesign.RedoTexts[ADesign.RedoTexts.Count - 1].Split([#0]);
  ADesign.RedoTexts.Delete(ADesign.RedoTexts.Count - 1);
  var Unit_ := ChangeFileExt(ADesign.FileName, '.pas');
  if Length(Parts) >= 3 then
  begin
    var CaretAfter := if Length(Parts) >= 4 then Parts[3] else '';
    ADesign.UndoTexts.Add(ADesign.SavedText + #0 + Parts[1] + #0 + Parts[2] + #0 + CaretAfter);
    { the code again, the caret where it was when the code was written }
    if SameCode(Shell.UnitText(Unit_), Parts[1]) then
    begin
      Shell.SetUnitText(Unit_, Parts[2], False);
      Shell.PlaceUnitCaret(Unit_, CaretAfter);
    end;
  end
  else
    ADesign.UndoTexts.Add(ADesign.SavedText);
  var Remade := RemakeDesign(ADesign, Parts[0]);
  SyncFormFields(Remade, False);
  Shell.ManualArea.FormRemade(Remade.Designed.FormClassName, NamesBefore, Remade.Surface);
end;

procedure TIdeFormDesigner.ApplyAlign(AAcross, ADown: Integer);
begin
  var Design := ActiveDesign;
  if Design = nil then
    Exit;
  case AAcross of
    1: Design.Designer.AlignSelection(daLefts);
    2: Design.Designer.AlignSelection(daCenters);
    3: Design.Designer.AlignSelection(daRights);
    4: Design.Designer.AlignSelection(daSpaceAcross);
    5: Design.Designer.AlignSelection(daCenterInWindowAcross);
  end;
  case ADown of
    1: Design.Designer.AlignSelection(daTops);
    2: Design.Designer.AlignSelection(daMiddles);
    3: Design.Designer.AlignSelection(daBottoms);
    4: Design.Designer.AlignSelection(daSpaceDown);
    5: Design.Designer.AlignSelection(daCenterInWindowDown);
  end;
end;

procedure TIdeFormDesigner.ApplyTabOrder(const AOrder: TArray<Vcl.Base.Controls.TControl>);
begin
  for var Index := 0 to High(AOrder) do
    AOrder[Index].TabOrder := Index;
  if Assigned(ActiveDesign) then
    ActiveDesign.Designer.Modified;
end;

procedure TIdeFormDesigner.AlignDialog;
begin
  if (ActiveDesign = nil) or (ActiveDesign.Designer.SelectionCount = 0) then
    Exit;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdEditAlign)), dsMedium);
  try
    var Across := RadioGroupOf(Dialog, SRes(@SAlignAcross), [SRes(@SNoChange), SRes(@SAlignLefts), SRes(@SAlignCenters),
      SRes(@SAlignRights), SRes(@SSpaceEqually), SRes(@SCenterInWindow)], 12, 210);
    var Down := RadioGroupOf(Dialog, SRes(@SAlignDown), [SRes(@SNoChange), SRes(@SAlignTops), SRes(@SAlignCenters),
      SRes(@SAlignBottoms), SRes(@SSpaceEqually), SRes(@SCenterInWindow)], 232, 210);
    Shell.DialogButtons(Dialog);
    { Delphi's: across and down side by side }
    var Column := (Dialog.ClientWidth - 48) div 2;
    var Bottom := ArrangeRows(Dialog, 16, 16, Column, 0, [Down]);
    ArrangeRows(Dialog, 32 + Column, 16, Column, 0, [Across]);
    { both have as many choices }
    Dialog.ClientHeight := Bottom + 16 + 44;
    if Dialog.ShowModal = mrOk then
      ApplyAlign(Across.ItemIndex, Down.ItemIndex);
  finally
    Dialog.Free;
  end;
end;

{ Delphi's Creation Order: the non-visual components, moved up and down }
procedure TIdeFormDesigner.CreationOrderDialog;
begin
  var Design := ActiveDesign;
  if Design = nil then
    Exit;
  var Order := Design.Designer.NonVisualComponents;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdEditCreationOrder)), dsMedium);
  try
    var Tools := NewListTools(Dialog);
    var List := NewNameList(Dialog, Dialog, SRes(@SColumnName), 260);
    List.Columns.Add(SRes(@SColumnType), 240);
    var Fill := procedure
      begin
        List.Items.Clear;
        for var Component in Order do
          List.Items.Add(Component.Name).SubItems.Add(Component.ClassName);
      end;
    var Move := procedure(ADelta: Integer)
      begin
        var At := List.SelectedIndex;
        if (At < 0) or (At + ADelta < 0) or (At + ADelta > High(Order)) then
          Exit;
        var Swap := Order[At];
        Order[At] := Order[At + ADelta];
        Order[At + ADelta] := Swap;
        Fill();
        List.SelectedIndex := At + ADelta;
      end;
    AddListTool(Tools, 'arrow-up', SRes(@STabOrderUp), procedure begin Move(-1); end);
    AddListTool(Tools, 'arrow-down', SRes(@STabOrderDown), procedure begin Move(1); end);
    Fill();
    if List.Items.Count > 0 then
      List.SelectedIndex := 0;
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal = mrOk then
      Design.Designer.SetCreationOrder(Order);
  finally
    Dialog.Free;
  end;
end;

procedure TIdeFormDesigner.TabOrderDialog;
begin
  var Design := ActiveDesign;
  if Design = nil then
    Exit;
  { the tab stops of the selected container, else of the form }
  var Container: Vcl.Base.Controls.TControl := Design.Surface;
  if Assigned(Design.Designer.Selected) and Design.Designer.Selected.AcceptsControls then
    Container := Design.Designer.Selected;
  var Order := Shell.TabStops(Container);
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdEditTabOrder)), dsMedium);
  TabOrderWindow := Dialog;
  try
    var Tools := NewListTools(Dialog);
    Tools.Align := alTop;
    var List := NewNameList(Dialog, Dialog, '#', 48);
    List.Columns.Add(SRes(@SColumnName), 240);
    List.Columns.Add(SRes(@SColumnType), 220);
    { each row starts with its place in the tab order (from 1) and carries its control }
    var Fill := procedure
      begin
        List.Items.Clear;
        for var Place := 0 to High(Order) do
        begin
          var Row := List.Items.Add(IntToStr(Place + 1));
          Row.SubItems.Add(Order[Place].Name);
          Row.SubItems.Add(Order[Place].ClassName);
          Row.Data := Order[Place];
        end;
      end;
    Fill();
    { a control to a new place: the ones between move over by one }
    var MoveTo := procedure(AFrom, ATo: Integer)
      begin
        if (AFrom < 0) or (ATo < 0) or (AFrom > High(Order)) or (ATo > High(Order)) or (AFrom = ATo) then
          Exit;
        var Moved := Order[AFrom];
        if ATo > AFrom then
          for var Place := AFrom to ATo - 1 do
            Order[Place] := Order[Place + 1]
        else
          for var Place := AFrom downto ATo + 1 do
            Order[Place] := Order[Place - 1];
        Order[ATo] := Moved;
        Fill();
        List.SelectedIndex := ATo;
      end;
    var Move := procedure(ADelta: Integer)
      begin
        MoveTo(List.SelectedIndex, List.SelectedIndex + ADelta);
      end;
    { the tools on top (the footer is the dialog's buttons): up, down, and the order the places give }
    AddListTool(Tools, 'arrow-up', SRes(@STabOrderUp), procedure begin Move(-1); end);
    AddListTool(Tools, 'arrow-down', SRes(@STabOrderDown), procedure begin Move(1); end);
    Tools.AddSeparator;
    AddListTool(Tools, 'sort', SRes(@STabOrderByPosition), procedure
      begin
        SortByPosition(Order);
        Fill();
        if List.Items.Count > 0 then
          List.SelectedIndex := 0;
      end);
    List.Align := alClient;
    { and with the mouse: a line held and dragged over the others }
    TListReorder.Create(List, procedure(AIndex: Integer)
      begin
        for var Place := 0 to High(Order) do
          Order[Place] := Vcl.Base.Controls.TControl(List.Items[Place].Data);
        Fill();
        List.SelectedIndex := AIndex;
      end);
    if List.Items.Count > 0 then
      List.SelectedIndex := 0;
    Shell.DialogButtons(Dialog);
    if Dialog.ShowModal = mrOk then
      ApplyTabOrder(Order);
  finally
    TabOrderWindow := nil;
    Dialog.Free;
  end;
end;

{ the end of a form file statement that starts at AFrom: the line break after it outside strings, comments and
  brackets (a value of lines - triple-quoted text, braced objects, collections - is one statement) }
function FormStatementEnd(const AText: string; AFrom: Integer): Integer;
begin
  var Count := Length(AText);
  var Index := AFrom;
  var Depth := 0;
  while Index <= Count do
  begin
    var Ch := AText[Index];
    if Ch = '"' then
    begin
      if Copy(AText, Index, 3) = '"""' then
      begin
        var Closing := Pos('"""', AText, Index + 3);
        Index := if Closing = 0 then Count + 1 else Closing + 3;
        Continue;
      end;
      Inc(Index);
      while (Index <= Count) and (AText[Index] <> '"') and (AText[Index] <> #10) do
      begin
        if AText[Index] = '\' then
          Inc(Index);
        Inc(Index);
      end;
      Inc(Index);
      Continue;
    end;
    if (Ch = '/') and (Index < Count) and (AText[Index + 1] = '/') then
    begin
      while (Index <= Count) and (AText[Index] <> #10) do
        Inc(Index);
      Continue;
    end;
    if (Ch = '/') and (Index < Count) and (AText[Index + 1] = '*') then
    begin
      var Closing := Pos('*/', AText, Index + 2);
      Index := if Closing = 0 then Count + 1 else Closing + 2;
      Continue;
    end;
    if CharInSet(Ch, ['(', '[', '{']) then
      Inc(Depth)
    else if CharInSet(Ch, [')', ']', '}']) then
      Dec(Depth)
    else if (Ch = #10) and (Depth <= 0) then
      Exit(Index);
    Inc(Index);
  end;
  Result := Count + 1;
end;

{ a form text's string value (quoted, with the form syntax's escapes: quote, backslash, n, t, u and a code) as a Pascal expression: quoted runs, line breaks as
  sLineBreak, other control characters as #n }
function FormStringToPascal(const AValue: string): string;
begin
  var Text := '';
  var Index := 2;
  while Index < Length(AValue) do
  begin
    var Ch := AValue[Index];
    if (Ch = '\') and (Index + 1 < Length(AValue)) then
    begin
      Inc(Index);
      case AValue[Index] of
        'n': Ch := #10;
        't': Ch := #9;
        'u':
          begin
            var Close := Pos('}', AValue, Index);
            var Code := StrToIntDef('$' + Copy(AValue, Index + 2, Close - Index - 2), 63);
            Text := Text + Char(Code);
            Index := Close + 1;
            Continue;
          end;
      else
        Ch := AValue[Index];
      end;
    end;
    Text := Text + Ch;
    Inc(Index);
  end;
  { the parts: a quoted run, sLineBreak, #n }
  var Parts: TArray<string> := nil;
  var Run := '';
  for var Ch in Text + #0 do
    if (Ch < ' ') then
    begin
      if Run <> '' then
        Parts := Parts + ['''' + Run.Replace('''', '''''') + ''''];
      Run := '';
      if Ch = #10 then
        Parts := Parts + ['sLineBreak']
      else if Ch <> #0 then
        Parts := Parts + ['#' + IntToStr(Ord(Ch))];
    end
    else
      Run := Run + Ch;
  Result := string.Join(' + ', Parts);
  if Result = '' then
    Result := '''''';
end;

function FormComponentsCode(const AText: string; const ANames: TArray<string>; const AIsControl: TFunc<string, Boolean>;
  out ADeclarations: string): string;
type
  TFrame = record
    { the component's name (Self: the form), the path before a property of an object value }
    Name: string;
    Prefix: string;
    Emitted: Boolean;
    IsObject: Boolean;
  end;
begin
  Result := '';
  ADeclarations := '';
  var Lines := AText.Replace(#13#10, #10).Split([#10]);
  var Stack: TArray<TFrame> := nil;
  var Output: TArray<string> := nil;

  var Wanted := function(const AName: string): Boolean
    begin
      Result := False;
      for var Name in ANames do
        Result := Result or SameText(Name, AName);
    end;

  var Index := 0;
  while Index <= High(Lines) do
  begin
    var Line := Trim(Lines[Index]);
    Inc(Index);
    if (Line = '') or Line.StartsWith('//') or Line.StartsWith('format ') then
      Continue;
    var Top := if Stack = nil then Default(TFrame) else Stack[High(Stack)];

    if Line = '}' then
    begin
      if Stack <> nil then
        SetLength(Stack, Length(Stack) - 1);
      Continue;
    end;

    { the form's own block }
    if Line.StartsWith('form ') and Line.EndsWith('{') then
    begin
      var Frame := Default(TFrame);
      Frame.Name := 'Self';
      Stack := Stack + [Frame];
      Continue;
    end;

    { a component: Name: TClass {, or inherited Name { (made by the base form) }
    if Line.EndsWith('{') and not Line.Contains('=') then
    begin
      var Header := Trim(Copy(Line, 1, Length(Line) - 1));
      var Frame := Default(TFrame);
      var Inherited_ := Header.StartsWith('inherited ');
      var ClassName_ := '';
      if Inherited_ then
        Frame.Name := Trim(Copy(Header, Length('inherited ') + 1, MaxInt))
      else
      begin
        Frame.Name := Trim(Copy(Header, 1, Pos(':', Header) - 1));
        ClassName_ := Trim(Copy(Header, Pos(':', Header) + 1, MaxInt));
      end;
      Frame.Emitted := (Stack <> nil) and (Top.Emitted or Wanted(Frame.Name));
      if Frame.Emitted then
      begin
        if Output <> nil then
          Output := Output + [''];
        if not Inherited_ then
        begin
          Output := Output + [Frame.Name + ' := ' + ClassName_ + '.Create(Self);', Frame.Name + '.Name := ''' + Frame.Name + ''';'];
          ADeclarations := ADeclarations + Frame.Name + ': ' + ClassName_ + ';' + sLineBreak;
        end;
        if not Inherited_ and Assigned(AIsControl) and AIsControl(Frame.Name) then
          Output := Output + [Frame.Name + '.Parent := ' + Top.Name + ';'];
      end;
      Stack := Stack + [Frame];
      Continue;
    end;

    var Equals := Pos('=', Line);
    if (Equals = 0) or (Stack = nil) then
      Continue;
    var Path := Trim(Copy(Line, 1, Equals - 1));
    var Value := Trim(Copy(Line, Equals + 1, MaxInt));
    var Target := Top.Name + '.' + Top.Prefix + Path;

    { an object value: its properties by the path }
    if Value = '{' then
    begin
      var Frame := Top;
      Frame.Prefix := Top.Prefix + Path + '.';
      Frame.IsObject := True;
      Stack := Stack + [Frame];
      Continue;
    end;

    { a multi-line text: the lines up to the closing """, its indent taken off }
    if Value = '"""' then
    begin
      var Parts: TArray<string> := nil;
      while (Index <= High(Lines)) and (Trim(Lines[Index]) <> '"""') do
      begin
        Parts := Parts + [Lines[Index]];
        Inc(Index);
      end;
      var Margin := if Index <= High(Lines) then Length(Lines[Index]) - Length(TrimLeft(Lines[Index])) else 0;
      Inc(Index);
      var Joined := '';
      for var Part := 0 to High(Parts) do
        Joined := Joined + (if Part > 0 then '\n' else '') + Copy(Parts[Part], Margin + 1, MaxInt).Replace('\', '\\').Replace('"', '\"');
      if Top.Emitted then
        Output := Output + [Target + ' := ' + FormStringToPascal('"' + Joined + '"') + ';'];
      Continue;
    end;

    { a collection (or a list over lines): left as a comment, its lines skipped }
    if (Value = '[') or (Value.StartsWith('[') and not Value.EndsWith(']')) then
    begin
      var Depth := 1;
      while (Index <= High(Lines)) and (Depth > 0) do
      begin
        var Inner := Trim(Lines[Index]);
        if Inner.EndsWith('[') then
          Inc(Depth);
        if Inner.StartsWith(']') then
          Dec(Depth);
        Inc(Index);
      end;
      if Top.Emitted then
        Output := Output + ['// ' + Target + ': a collection, not converted'];
      Continue;
    end;

    if not Top.Emitted then
      Continue;
    if Value.StartsWith('"') then
      Output := Output + [Target + ' := ' + FormStringToPascal(Value) + ';']
    else if Value.StartsWith('(') then
    begin
      var Items := Copy(Value, 2, Length(Value) - 2).Split([',']);
      for var Item := 0 to High(Items) do
        Items[Item] := Trim(Items[Item]);
      if SameText(Path, 'Bounds') and (Length(Items) = 4) and not Top.IsObject then
        Output := Output + [Top.Name + '.SetBounds(' + string.Join(', ', Items) + ');']
      else if SameText(Path, 'ClientSize') and (Length(Items) = 2) and not Top.IsObject then
        Output := Output + [Top.Name + '.ClientWidth := ' + Items[0] + ';', Top.Name + '.ClientHeight := ' + Items[1] + ';']
      else
        Output := Output + ['// ' + Target + ' = ' + Value];
    end
    else if Value.StartsWith('file(') then
      Output := Output + ['// ' + Target + ' = ' + Value + ': load it at run time']
    else if SameText(Value, 'true') then
      Output := Output + [Target + ' := True;']
    else if SameText(Value, 'false') then
      Output := Output + [Target + ' := False;']
    else
      Output := Output + [Target + ' := ' + Value + ';'];
  end;
  Result := string.Join(sLineBreak, Output);
end;

function ReplaceFormClassText(const AText, AName: string; ANewClass: TClass; out ADropped: TArray<string>): string;
begin
  ADropped := nil;
  var Header := TRegEx.Match(AText, '^([ \t]*)' + AName + '[ \t]*:[ \t]*([A-Za-z_][\w.]*)[ \t]*\{',
    [roIgnoreCase, roMultiLine]);
  if not Header.Success then
    raise Exception.CreateFmt('%s is not in the form text', [AName]);
  var ClassGroup := Header.Groups[2];
  Result := Copy(AText, 1, ClassGroup.Index - 1) + ANewClass.ClassName + Copy(AText, ClassGroup.Index + ClassGroup.Length, MaxInt);

  { the block's statements, one a line (as the designer writes them) }
  var Count := Length(Result);
  var LineStart := Pos(#10, Result, Header.Index + Header.Length - ClassGroup.Length + Length(ANewClass.ClassName)) + 1;
  if LineStart = 1 then
    Exit;
  var Removed: TArray<TPoint> := nil;
  while LineStart <= Count do
  begin
    var Start := LineStart;
    while (Start <= Count) and CharInSet(Result[Start], [' ', #9, #13]) do
      Inc(Start);
    if Start > Count then
      Break;
    { the block's end; an empty line; a comment line }
    if Result[Start] = '}' then
      Break;
    if Result[Start] = #10 then
    begin
      LineStart := Start + 1;
      Continue;
    end;
    var Stop := FormStatementEnd(Result, Start);
    var Statement := Copy(Result, Start, Stop - Start);
    var IsChild := TRegEx.IsMatch(Statement, '^[A-Za-z_]\w*\s*:\s*[A-Za-z_][\w.]*\s*\{');
    var Equals := Pos('=', Statement);
    if not IsChild and (Equals > 0) and not Statement.StartsWith('//') and not Statement.StartsWith('/*') then
    begin
      var PropName := Trim(Copy(Statement, 1, Equals - 1));
      var Head := PropName;
      if Pos('.', Head) > 0 then
        Head := Copy(Head, 1, Pos('.', Head) - 1);
      var Kept := SameText(Head, 'Bounds') or SameText(Head, 'ClientSize') or SameText(Head, 'DesignPosition');
      if not Kept and (GetPropInfo(ANewClass, Head) = nil) then
      begin
        Removed := Removed + [Point(LineStart, Stop)];
        ADropped := ADropped + [PropName];
      end;
    end;
    LineStart := Stop + 1;
  end;

  { the lines out, the last first (the earlier places stay) }
  for var Index := High(Removed) downto 0 do
    Delete(Result, Removed[Index].X, Removed[Index].Y - Removed[Index].X + 1);
end;

function RetypeFormField(var AText: string; const AFormClass, AName, ATypeName: string): Boolean;
begin
  Result := False;
  var Lines := TStringList.Create;
  try
    Lines.Text := AText;
    var FieldAt, MethodAt: Integer;
    if not FormClassSlots(Lines, AFormClass, FieldAt, MethodAt) then
      Exit;
    var ClassLine := 0;
    for var Index := FieldAt - 1 downto 0 do
      if Pos('=class(', LowerCase(StringReplace(Lines[Index], ' ', '', [rfReplaceAll]))) > 0 then
      begin
        ClassLine := Index;
        Break;
      end;
    var ClassEnd := if MethodAt < Lines.Count then MethodAt else Lines.Count - 1;
    for var Index := ClassLine + 1 to ClassEnd do
    begin
      var Field := TRegEx.Match(Lines[Index], '^(\s*)([\w\s,]+?)\s*:\s*([A-Za-z_][\w.]*)\s*;(.*)$');
      if not Field.Success then
        Continue;
      var Names := Field.Groups[2].Value.Split([','], TStringSplitOptions.ExcludeEmpty);
      var Others: TArray<string> := nil;
      var Found := False;
      for var Name in Names do
        if SameText(Trim(Name), AName) then
          Found := True
        else
          Others := Others + [Trim(Name)];
      if not Found then
        Continue;
      var Indent := Field.Groups[1].Value;
      if Others = nil then
        Lines[Index] := Indent + Trim(AName) + ': ' + ATypeName + ';' + Field.Groups[4].Value
      else
      begin
        { a list: the others keep their type, the field its own line }
        Lines[Index] := Indent + string.Join(', ', Others) + ': ' + Field.Groups[3].Value + ';' + Field.Groups[4].Value;
        Lines.Insert(Index + 1, Indent + AName + ': ' + ATypeName + ';');
      end;
      AText := Lines.Text;
      Exit(True);
    end;
  finally
    Lines.Free;
  end;
end;

procedure TIdeFormDesigner.ReplaceClassDialog;
begin
  var Design := ActiveDesign;
  if (Design = nil) or (Design.Designer.SelectionCount = 0) then
    Exit;
  var Names: TArray<string> := nil;
  var First: TComponent := nil;
  for var Index := 0 to Design.Designer.SelectionCount - 1 do
  begin
    var Component := Design.Designer.ComponentOf(Design.Designer.Selection[Index]);
    if (Component = nil) or (Component = Design.Surface) then
      Continue;
    if First = nil then
      First := Component;
    Names := Names + [Component.Name];
  end;
  if Names = nil then
    Exit;

  var Dialog := Shell.ModalDialog(SRes(@SReplaceClassTitle), dsSmall);
  try
    var Said := TLabel.Create(Dialog);
    Said.Parent := Dialog;
    Said.Caption := SRes(@SReplaceClassPrompt, [string.Join(', ', Names), First.ClassName]);
    { the classes of its kind (a control's: controls), by name; typed in as well }
    var Classes := TComboBox.Create(Dialog);
    Classes.Parent := Dialog;
    Classes.Style := cbsDropDown;
    var ClassNames := TStringList.Create;
    try
      ClassNames.Sorted := True;
      ClassNames.Duplicates := dupIgnore;
      var IsControl := First is Vcl.Base.Controls.TControl;
      for var Registered in RegisteredFormClasses do
        if Registered.InheritsFrom(TComponent) and (Registered.InheritsFrom(Vcl.Base.Controls.TControl) = IsControl) and
          not Registered.InheritsFrom(Vcl.Base.Forms.TForm) and (Registered <> First.ClassType) then
          ClassNames.Add(Registered.ClassName);
      for var ClassName in ClassNames do
        Classes.Items.Add(ClassName);
    finally
      ClassNames.Free;
    end;
    Shell.DialogButtons(Dialog);
    Dialog.ActiveControl := Classes;
    Shell.ArrangeDialog(Dialog, []);
    if (Dialog.ShowModal <> mrOk) or (Trim(Classes.Text) = '') then
      Exit;

    var NameList := TJsonArray.Create;
    for var Name in Names do
      NameList.Add(Name);
    var Args := JsonObjectOf(['names', NameList, 'class', Trim(Classes.Text)]);
    try
      var Answer := ExecuteCommand('form.replaceClass', Args.ToJSON(True));
      var Doc := ParseJsonObject(Answer);
      try
        if Doc.Contains('dropped') and (Doc.A['dropped'].Count > 0) then
        begin
          var Dropped: TArray<string> := nil;
          for var Index := 0 to Doc.A['dropped'].Count - 1 do
            Dropped := Dropped + [Doc.A['dropped'].S[Index]];
          Shell.Log(SRes(@SReplaceClassDropped, [string.Join(', ', Dropped)]));
        end;
      finally
        Doc.Free;
      end;
    finally
      Args.Free;
    end;
  finally
    Dialog.Free;
  end;
end;

function TIdeFormDesigner.SelectedNames: TArray<string>;
begin
  Result := nil;
  var Design := ActiveDesign;
  if Design = nil then
    Exit;
  for var Index := 0 to Design.Designer.SelectionCount - 1 do
  begin
    var Component := Design.Designer.ComponentOf(Design.Designer.Selection[Index]);
    if Assigned(Component) and (Component <> Design.Surface) and (Component.Name <> '') then
      Result := Result + [Component.Name];
  end;
end;

function TIdeFormDesigner.DesignMenuLayout: TArray<string>;
begin
  Result := ['>' + SRes(@SCmdEdit), 'edit.undo', 'edit.redo', '-', 'edit.cut', 'edit.copy', 'edit.paste', 'edit.delete',
    'edit.selectAll', '<'];
  { Control > only with a control selected (the form itself is not one), as d7studio's }
  var Design := ActiveDesign;
  if Assigned(Design) and Assigned(Design.Designer.Selected) and (Design.Designer.Selected <> Design.Surface) then
    Result := Result + ['>' + SRes(@SMenuControl), 'edit.bringToFront', 'edit.sendToBack', '-', 'designer.replaceClass', '<'];
  if Assigned(Design) and Assigned(Design.Designer.Selected) and (Design.Designer.Selected <> Design.Surface) then
    Result := Result + ['designer.copyNames', 'designer.copyAsCode', 'designer.findReferences'];
  { arranging what is selected }
  if Assigned(Design) and Assigned(Design.Designer.Selected) then
    Result := Result + ['-',
      '>' + SRes(@SLayoutMenuSpacing), 'designer.space.acrossMore', 'designer.space.acrossLess', 'designer.space.acrossNone', 'designer.space.downMore', 'designer.space.downLess', 'designer.space.downNone', '<',
      '>' + SRes(@SLayoutMenuSelect), 'designer.select.sameClass', 'designer.select.siblings', 'designer.select.children', '<',
      '>' + SRes(@SLayoutMenuAnchor), 'designer.anchor.stretchAcross', 'designer.anchor.stretchBoth', 'designer.anchor.followRight', 'designer.anchor.followBottom', 'designer.anchor.reset', '<',
      '>' + SRes(@SLayoutMenuArrange), 'designer.attachLabels', 'designer.tabOrderByPlace', '-', 'designer.wrapPanel', 'designer.wrapGroupBox', 'designer.fitToContents', '-', 'designer.size.sameWidth', 'designer.size.sameHeight', '-', 'designer.bounds.copy', 'designer.bounds.pasteSize', 'designer.bounds.pastePosition', '<'];
  Result := Result + ['-',
    '>' + SRes(@SMenuPosition), 'edit.alignToGrid', '-', 'edit.align', 'edit.size', 'edit.scale', '<',
    '>' + SRes(@SCmdEditFlipChildren), 'edit.flipChildren.all', 'edit.flipChildren.selected', '<', '-',
    'edit.tabOrder', 'edit.creationOrder', '-', 'edit.lockControls', 'designer.hideNonVisual', '-',
    'designer.revertToInherited', '-', 'designer.viewAsText', 'designer.exportFigma', 'designer.importFigma'];
end;

function TIdeFormDesigner.DesignVerbs(ADesign: TDesign): TArray<string>;
begin
  Result := nil;
  var Editor := GetComponentEditor(ADesign.Designer.ComponentOf(ADesign.Designer.Selected), ADesign.Designer);
  if Editor = nil then
    Exit;
  try
    for var Index := 0 to Editor.GetVerbCount - 1 do
      Result := Result + [Editor.GetVerb(Index)];
  finally
    Editor.Free;
  end;
end;

{ a verb's item (PrepareItem's) in the menu, its own items under it - AParent nil: the menu's top }
procedure AddVerbItem(APopup: TPopupMenu; AParent: TMenuItem; ADesigner: TFormDesigner; AIndex: Integer;
  const APath: TArray<Integer>; AVerb: TVerbItem);
begin
  var Holder := TVerbHolder.Create(APopup);
  Holder.Design := ADesigner;
  Holder.Index := AIndex;
  Holder.Path := APath;
  var Item := if Assigned(AParent) then AParent.AddItem(AVerb.Caption, Holder.Click)
    else APopup.AddItem(AVerb.Caption, Holder.Click);
  Item.Enabled := AVerb.Enabled;
  Item.Checked := AVerb.Checked;
  for var I := 0 to AVerb.Count - 1 do
    AddVerbItem(APopup, Item, ADesigner, AIndex, APath + [I], AVerb[I]);
end;

procedure TIdeFormDesigner.DesignContextMenu(AScreenX, AScreenY: Integer);
begin
  FreeAndNil(DesignPopup);
  DesignPopupAt := Point(AScreenX, AScreenY);
  var Popup := TPopupMenu.Create(Shell);
  DesignPopup := Popup;
  { the selected component's verbs first, as Delphi's }
  if Assigned(ActiveDesign) then
  begin
    var Verbs := DesignVerbs(ActiveDesign);
    var Editor := GetComponentEditor(ActiveDesign.Designer.ComponentOf(ActiveDesign.Designer.Selected),
      ActiveDesign.Designer);
    try
      for var I := 0 to High(Verbs) do
      begin
        var Verb := TVerbItem.Create(Verbs[I]);
        try
          Editor.PrepareItem(I, Verb);
          AddVerbItem(Popup, nil, ActiveDesign.Designer, I, nil, Verb);
        finally
          Verb.Free;
        end;
      end;
    finally
      Editor.Free;
    end;
    if ActiveDesign.Designer.SelectionCount = 1 then
      Popup.AddItem(SRes(@SQuickEdit), QuickEditClick);
    { a plugin's verbs for it after its own }
    var Plugins: TArray<TPluginVerb> := nil;
    if Assigned(ActiveDesign.Designer.Selected) then
    begin
      var Component := ActiveDesign.Designer.ComponentOf(ActiveDesign.Designer.Selected);
      Plugins := PluginVerbs(ClassChainOf(Component), Component.Name);
      for var Verb in Plugins do
      begin
        var Holder := TPluginVerbHolder.Create(Popup);
        Holder.Verb := Verb;
        Holder.ClassName := string(Component.ClassName);
        Holder.ComponentName := Component.Name;
        Popup.AddItem(Verb.Text, Holder.Click);
      end;
    end;
    if Length(Verbs) + Length(Plugins) > 0 then
      Popup.AddSeparator;
  end;
  if Assigned(ActiveDesign) and (ActiveDesign.Designer.SelectionCount <= 1) then
    AddTermItems(Shell, Popup, DesignTermFixes(Shell, ActiveDesign, ActiveDesign.Designer.ComponentOf(ActiveDesign.Designer.Selected)));
  Shell.AddCommandItems(Popup, DesignMenuLayout);
  Popup.AddSeparator;
  Popup.AddItem(SRes(@SSendToAssistant), procedure(ASender: TObject) begin Shell.Assistant.SendDesignSelection; end);
  Shell.UiApi.AddContextItems(Popup, 'designer', if Assigned(ActiveDesign) and Assigned(ActiveDesign.Designer.Selected)
    then ActiveDesign.Designer.ComponentOf(ActiveDesign.Designer.Selected).Name else '');
  Popup.Popup(AScreenX, AScreenY);
end;

procedure TIdeFormDesigner.SelectAllInDesign(ADesign: TDesign);
begin
  if ADesign = nil then
    Exit;
  var First := True;
  for var Index := 0 to ADesign.Surface.ChildCount - 1 do
    { the non-visual components' tiles too, when they are shown }
    if (ADesign.Surface.Children[Index].Owner = ADesign.Surface) or
      ((ADesign.Surface.Children[Index] is TComponentTile) and ADesign.Surface.Children[Index].Visible) then
      if First then
      begin
        ADesign.Designer.Select(ADesign.Surface.Children[Index]);
        First := False;
      end
      else
        ADesign.Designer.ToggleSelection(ADesign.Surface.Children[Index]);
end;

function TIdeFormDesigner.OpenDesignText(const AFileName, AText: string; const AStamp: TFileStamp): TDesign;
begin
  var Text := AText;
  { the base forms (extends): in its folder, else in its project's or the open project's }
  var Bases := FindFormBases(AFileName, Text, Shell.FFolder);
  Result := TDesign.Create;
  Result.FileName := AFileName;
  { owned, through the design's own owner, by the shell: it goes with it (after the shell's destructor lets go of
    it); the owner of its own keeps form names apart between designs (SurfaceOwner) }
  Result.SurfaceOwner := TComponent.Create(Shell);
  if NeedsFrameSurface(Text, Bases.Texts) then
    Result.Surface := TDesignFrameSurface.Create(Result.SurfaceOwner)
  else if NeedsFramelessSurface(Text, Bases.Texts) then
    Result.Surface := TDesignFramelessSurface.Create(Result.SurfaceOwner)
  else
    Result.Surface := TDesignSurface.Create(Result.SurfaceOwner);
  { designing, as in Delphi's designer: every component the surface owns is (the owner passes it on when it
    takes one, before the component's constructor body) - SC's controls keep their design-time values then
    (TEdit's font is not resized by the density) and a timer does not fire }
  TDesigningComponent(Result.Surface).SetDesigning(True);
  { in the design area from the start: the Left and Top its form file gives are kept as typed, wherever it is
    drawn (scrolled) }
  Result.Surface.PlaceInDesign(0, 0);
  { Delphi's embedded designer: the form in its editor tab - a window over the
    tab's area (it clips the form) holds the form as a child window }
  { the unit's tab (opened when it is not); a form without a unit gets a tab of its own }
  var Page: TPageTabSheet;
  var UnitFile := ChangeFileExt(AFileName, '.pas');
  if FileExists(UnitFile) then
  begin
    Shell.OpenFile(UnitFile);
    Page := Shell.Tabs.ActivePage;
  end
  else
  begin
    Page := Shell.Tabs.AddTab(ExtractFileName(AFileName));
    Page.Hint := AFileName;
  end;
  Result.Page := Page;
  Result.Showing := True;
  { the design area on the tab (placed over its whole area by PlaceDesigns), the form inside it: no windows }
  var Backdrop := TDesignBackdrop.Create(nil);
  Backdrop.Surface := Result.Surface;
  Result.Backdrop := Backdrop;
  Backdrop.ShowNavigator := Shell.Options.ShowDesignNavigator;
  Backdrop.OnNavigatorClose := DesignNavigatorClose;
  Backdrop.Visible := False;
  Backdrop.Parent := Page;
  Backdrop.Align := alClient;
  Result.Surface.Parent := Backdrop;
  { the sheet before the form's controls are made: they are drawn with it from the start }
  ApplyDesignStyles(Result);
  { its full name: file("...") values are read beside it }
  { relative file names of the design (a database's): the working folder, else the project, else the form's folder;
    known while the form is read, as its components may open them then }
  var BaseFolder := Shell.WorkingFolder;
  if BaseFolder = '' then
    BaseFolder := if Shell.FFolder <> '' then Shell.FFolder else ExtractFilePath(AFileName);
  DesignLoadingFolder := BaseFolder;
  try
    Result.Designed := TDesignedForm.Create(Result.Surface, Text, AFileName, Bases.Texts, Bases.Files);
  finally
    DesignLoadingFolder := '';
  end;
  Result.IsDataModule := IsDataModuleUnit(UnitFile);
  { it is no window: no title bar, no caption buttons }
  Result.Backdrop.NoCaption := Result.IsDataModule;
  CreateActionBar(Result);
  { in from the tab's corner, under the title bar the backdrop draws (pixels of the host window) }
  Result.Backdrop.PlaceSurface;
  { a base form that is not found: what it makes is missing from the design }
  for var Problem in Bases.Problems do
  begin
    var Entry := TOutputEntry.Create;
    Entry.FileName := Problem.FileName;
    Entry.Line := Problem.Line;
    Entry.Column := Problem.Col;
    Entry.Code := Problem.Code;
    Shell.LogEntry(Problem.ToText, okError, Entry);
  end;
  for var Diag in Result.Designed.Diagnostics do
    Shell.Log(Diag.ToText);
  Result.Designer := TFormDesigner.CreateDesigned(Result.Designed);
  Result.Designer.OnSelect := DesignSelected;
  Result.Designer.OnChange := DesignChanged;
  Result.Designer.OnDefaultAction := DesignDefaultAction;
  Result.Designer.OnCreateEvent := DesignCreateEvent;
  Result.Designer.OnEditProperty := DesignEditProperty;
  Result.Designer.OnDroppedReferences := DesignDroppedReferences;
  Result.Designer.OnQuickEdit := DesignQuickEdit;
  Result.Designer.OnPlaceClassChange := DesignPlaceClassChanged;
  Result.Designer.OnPlaced := DesignPlaced;
  Result.Designer.OnItemAt := DesignItemAt;
  Result.Designer.OnItemRect := DesignItemRect;
  Result.Designer.BaseFolder := BaseFolder;
  Result.Backdrop.Designer := Result.Designer;
  Result.UndoTexts := TStringList.Create;
  Result.RedoTexts := TStringList.Create;
  Result.SavedText := Result.Designer.Save;
  Result.Stamp := AStamp;
  Result.FieldNames := Result.ComponentNames;
  Result.Designer.OnWheel := Result.Backdrop.DesignerWheel;
  Result.Designer.OnContextMenu := DesignContextMenu;
  Result.Designer.Grid := Shell.Options.GridSize;
  Result.Designer.GridVisible := Shell.Options.ShowGrid;
  Result.Designer.SnapLines := Shell.Options.SnapLines;
  Result.Designer.ShowNonVisual := Shell.Options.ShowNonVisual;
  Result.Designer.LinkMode := TLinkMode(Shell.Options.LinkMode);
  Result.Surface.Designer := Result.Designer;
  Shell.Tabs.ActivePage := Page;
  Designs := Designs + [Result];
  LastDesign := Result;
  ScheduleTerms;
  Shell.RefreshStructure;
  PlaceDesigns;
  { Delphi's: the form opened is in the inspector at once (its selection - the form itself when none) }
  InspectSelection(Result);
  Shell.FillInstances;
  Shell.Log(SRes(@SLogOpen, [ExtractFileName(AFileName)]));
  { errors in the form: what could not be read is not in the design, and saving the design would drop it from the
    file (a line, a component, the whole form). Shown as text instead (Delphi's), the file as it is; Alt+F12 makes
    the design once it reads }
  if Length(Bases.Problems) + Length(Result.Designed.Diagnostics) > 0 then
  begin
    Result.SavedText := AText;
    Shell.Inspector.Component := nil;
    ShowAsText(Result, AText);
    Shell.Log(SRes(@SFormOpenedAsText, [ExtractFileName(AFileName)]));
    Shell.ShowBottomPanel('output');
  end;
end;

function TIdeFormDesigner.DesignOnPage(APage: TPageTabSheet): TDesign;
begin
  Result := nil;
  if APage = nil then
    Exit;
  for var Open in Designs do
    if Open.Page = APage then
      Exit(Open);
end;

function TIdeFormDesigner.ActiveDesign: TDesign;
begin
  Result := DesignOnPage(Shell.Tabs.ActivePage);
  if Assigned(Result) and not Result.Showing then
    Result := nil;
end;

procedure TDesignSurface.CMHintShow(var AMsg: TCMHintShow);
begin
  AMsg.Result := 0;
  if not (Designer is TFormDesigner) then
    Exit;
  var Kind: Integer;
  var Source, Receiver: TComponent;
  if TFormDesigner(Designer).LinkAt(AMsg.HintInfo.CursorPos.X, AMsg.HintInfo.CursorPos.Y, Kind, Source, Receiver) then
  begin
    var Text := if Kind = 0 then SRes(@SLinkHintDatabase, [Source.Name, Receiver.Name])
      else if Kind = 1 then SRes(@SLinkHintDataSet, [Source.Name, Receiver.Name])
      else SRes(@SLinkHintMaster, [Source.Name, Receiver.Name]);
    AMsg.HintInfo.HintStr := Text;
  end;
end;

destructor TDesignSurface.Destroy;
begin
  if FThemeScope <> nil then
    Dec(ThemeScopesInUse);
  FreeAndNil(FThemeScope);
  FreeAndNil(FStyleSheet);
  inherited Destroy;
end;

function TDesignSurface.OwnBackground(out AColor: Vcl.Styles.TStyleColor): Boolean;
begin
  PushThemeScope(FThemeScope);
  try
    Result := inherited OwnBackground(AColor);
  finally
    PopThemeScope;
  end;
end;

function TDesignSurface.ScopeStyleSheet: TStyleSheet;
begin
  Result := FStyleSheet;
end;

function TDesignSurface.ThemeScope: TThemeScope;
begin
  Result := FThemeScope;
end;

function TDesignSurface.ScopeStyleGen: Integer;
begin
  Result := FStyleGen;
end;

procedure TDesignSurface.SetThemeSheets(const ASheets: array of string);
begin
  if FThemeScope <> nil then
    Dec(ThemeScopesInUse);
  FreeAndNil(FThemeScope);
  if Length(ASheets) > 0 then
  begin
    FThemeScope := BuildThemeScope(ASheets);
    Inc(ThemeScopesInUse);
  end;
  Invalidate;
end;

procedure TDesignSurface.SetStyleText(const AText: string);
begin
  if AText = FStyleText then
    Exit;
  FStyleText := AText;
  if AText = '' then
    FreeAndNil(FStyleSheet)
  else
  begin
    if FStyleSheet = nil then
      FStyleSheet := TStyleSheet.Create;
    FStyleSheet.Parse(AText);
  end;
  { a new generation: Vcl.Style's cache keeps each scope's styles apart by it }
  FStyleGen := NextScopeStyleGen;
  Invalidate;
end;

procedure TIdeFormDesigner.ApplyDesignStyles(ADesign: TDesign);
begin
  var Sheets: TArray<string> := nil;
  var DesignSheet := Shell.Options.DesignStyleSheet;
  if (DesignSheet <> '') and FileExists(DesignSheet) then
    Sheets := Sheets + [TFile.ReadAllText(DesignSheet, TEncoding.UTF8)];
  { the project's look, as the program has it (every form of it gets app.css) }
  var AppSheet := '';
  if Shell.FFolder <> '' then
    AppSheet := TPath.Combine(Shell.FFolder, 'app.css');
  if (AppSheet = '') or not FileExists(AppSheet) then
    AppSheet := TPath.Combine(ExtractFilePath(ADesign.FileName), 'app.css');
  if FileExists(AppSheet) then
    Sheets := Sheets + [TFile.ReadAllText(AppSheet, TEncoding.UTF8)];
  ADesign.Surface.SetStyleText(if Length(Sheets) = 0 then '' else ForeignStyleTextOf(Sheets, 'SC'));
  ADesign.Surface.SetThemeSheets(Sheets);
end;

procedure TIdeFormDesigner.FileSaved(const AFileName: string);
begin
  if SameText(ExtractFileExt(AFileName), '.css') then
    for var Open in Designs do
      ApplyDesignStyles(Open);
  if SameText(ExtractFileName(AFileName), 'terms.ko.json') then
  begin
    for var Open in Designs do
      Open.TermText := '';
    ScheduleTerms;
  end;
end;

procedure TIdeFormDesigner.CreateActionBar(ADesign: TDesign);
begin
  var Dpi := ADesign.Page.CurrentPPI;
  ADesign.ActionBar := Vcl.Panel.TPanel.Create(nil);
  ADesign.ActionBar.Visible := False;
  ADesign.ActionBar.Caption := '';
  ADesign.ActionBar.Parent := Shell.ContextTools;
  ADesign.ActionBar.Align := alClient;

  ADesign.Actions := Vcl.Bar.TToolBar.Create(ADesign.ActionBar);
  ADesign.Actions.Parent := ADesign.ActionBar;
  ADesign.Actions.Align := alClient;
  if ADesign.IsDataModule then
  begin
    { made here, put in the bar's row by BuildActions: its first items, on the bar's own background }
    ADesign.FindEdit := Vcl.Edit.TEdit.Create(ADesign.ActionBar);
    ADesign.FindEdit.SearchIcon := True;
    { Enter the next match, Esc empties: the box's, not a dialog's }
    ADesign.FindEdit.SpecialKeys := [eskReturn, eskEscape];
    ADesign.FindEdit.OnChange := ModuleFindChange;
    ADesign.FindEdit.OnKeyDown := ModuleFindKeyDown;
    ADesign.FindEdit.Height := MulDiv(24, Dpi, 96);

    ADesign.FindStatus := Vcl.Labels.TLabel.Create(ADesign.ActionBar);
    ADesign.FindStatus.Caption := '';
  end;

end;

{ after the click or the selection that asked for it has ended: a button is not freed under its own click }
procedure TIdeFormDesigner.ScheduleTerms;
begin
  if TermsScheduled then
    Exit;
  TermsScheduled := True;
  TAsync.Post(procedure
    begin
      TermsScheduled := False;
      for var Open in Designs do
        FindDesignTerms(Shell, Open);
    end);
end;

procedure TIdeFormDesigner.ScheduleActions;
begin
  TAsync.Post(procedure
    begin
      for var Open in Designs do
        if Assigned(Open.ActionBar) and Open.ActionBar.Visible then
          BuildActions(Open);
    end);
end;

{ a button's work, run when its click is over }
function Later(const AWork: TProc): TProc;
begin
  Result := procedure begin TAsync.Post(AWork); end;
end;

function CommandRun(const AId: string): TProc;
begin
  Result := procedure begin RunCommandFromScreen(AId); end;
end;

function VerbRun(ADesigner: TFormDesigner; AComponent: TComponent; AIndex: Integer; const APath: TArray<Integer>): TProc;
begin
  Result := procedure
    begin
      var Holder := TVerbHolder.Create(nil);
      try
        Holder.Design := ADesigner;
        Holder.Index := AIndex;
        Holder.Path := APath;
        Holder.Click(nil);
      finally
        Holder.Free;
      end;
    end;
end;

function PluginVerbRun(const AVerb: TPluginVerb; const AClassName, AComponentName: string): TProc;
begin
  Result := procedure begin RunPluginVerb(AVerb, AClassName, AComponentName); end;
end;

procedure TIdeFormDesigner.AddCommandButton(ADesign: TDesign; const ACommandId, AIcon: string);
begin
  var Command := FindCommand(ACommandId);
  if Command = nil then
    Exit;
  var CommandTitle := Command.Title;
  var Title := PlainCaption(CommandTitle()).TrimRight(['.']);
  var Button := ADesign.Actions.AddButton(AIcon, Later(CommandRun(ACommandId)));
  Button.Hint := Title;
  Button.Enabled := Command.IsAvailable;
end;

function TIdeFormDesigner.LinkModeAction(AMode: Integer): TProc;
begin
  Result := procedure
    begin
      Shell.Options.LinkMode := AMode;
      Shell.Settings.SaveOptions;
      Shell.Settings.ApplyOptions;
    end;
end;

{ the component editor's verbs and the plugins' for it, as its context menu has them }
procedure TIdeFormDesigner.AddVerbButtons(ADesign: TDesign; AComponent: TComponent);
begin
  var Editor := GetComponentEditor(AComponent, ADesign.Designer);
  if Assigned(Editor) then
    try
      for var I := 0 to Editor.GetVerbCount - 1 do
      begin
        var Verb := TVerbItem.Create(Editor.GetVerb(I));
        try
          Editor.PrepareItem(I, Verb);
          if Verb.Caption = '-' then
            ADesign.Actions.AddSeparator
          else if Verb.Count > 0 then
          begin
            var Drop := ADesign.Actions.AddDropdown('');
            Drop.IconName := Editor.GetVerbIcon(I);
            Drop.Hint := PlainCaption(Verb.Caption);
            for var J := 0 to Verb.Count - 1 do
              Drop.SubItems.Add(PlainCaption(Verb[J].Caption), Later(VerbRun(ADesign.Designer, AComponent, I, [J])));
          end
          else
          begin
            var Button := ADesign.Actions.AddButton(Editor.GetVerbIcon(I), Later(VerbRun(ADesign.Designer, AComponent, I, nil)));
            Button.Hint := PlainCaption(Verb.Caption);
            Button.Enabled := Verb.Enabled;
          end;
        finally
          Verb.Free;
        end;
      end;
    finally
      Editor.Free;
    end;
  for var PluginVerb in PluginVerbs(ClassChainOf(AComponent), AComponent.Name) do
  begin
    var Button := ADesign.Actions.AddButton('plugin', Later(PluginVerbRun(PluginVerb, string(AComponent.ClassName),
      AComponent.Name)));
    Button.Hint := PluginVerb.Text;
  end;
end;

procedure TIdeFormDesigner.BuildActions(ADesign: TDesign);
const
  AlignButtons: array[0..9] of array[0..1] of string = (
    ('designer.align.lefts', 'align-left'), ('designer.align.centers', 'align-center-h'),
    ('designer.align.rights', 'align-right'), ('designer.align.tops', 'align-top'),
    ('designer.align.middles', 'align-center-v'), ('designer.align.bottoms', 'align-bottom'),
    ('designer.align.centerAcross', 'center-horizontal'), ('designer.align.centerDown', 'center-vertical'),
    ('designer.align.spaceAcross', 'space-horizontal'), ('designer.align.spaceDown', 'space-vertical'));
begin
  if (ADesign.Actions = nil) or (ADesign.Designer = nil) then
    Exit;
  var Designer := ADesign.Designer;
  var Selected := Designer.Selected;
  var Component: TComponent := nil;
  if Assigned(Selected) and (Designer.SelectionCount = 1) then
    Component := Designer.ComponentOf(Selected);
  var IsControl := Component is Vcl.Base.Controls.TControl;

  { the same selection with the same verbs: the bar as it is }
  var State := IntToStr(Designer.SelectionCount) + ';' + Shell.Options.HiddenTools + ';' + BoolToStr(Designer.Locked, True) + ';';
  if Assigned(Component) then
  begin
    State := State + IntToStr(NativeUInt(Component)) + ';' + Component.Name;
    for var VerbText in DesignVerbs(ADesign) do
      State := State + ';' + VerbText;
  end;
  if State = ADesign.ActionsFor then
    Exit;
  ADesign.ActionsFor := State;

  { an item takes its control with it: the find box and its count are the design's, let go of first }
  for var I := 0 to ADesign.Actions.Items.Count - 1 do
    if (ADesign.Actions.Items[I].Control = ADesign.FindEdit) or (ADesign.Actions.Items[I].Control = ADesign.FindStatus) then
      ADesign.Actions.Items[I].Control := nil;
  ADesign.Actions.Items.Clear;
  if Designer.SelectionCount > 1 then
  begin
    var Hidden := ',' + LowerCase(Shell.Options.HiddenTools) + ',';
    if Pos(',bar:align,', Hidden) = 0 then
      for var Pair in AlignButtons do
        if Pos(',' + LowerCase(Pair[0]) + ',', Hidden) = 0 then
          AddCommandButton(ADesign, Pair[0], Pair[1]);
    if ADesign.Actions.Items.Count > 0 then
      ADesign.Actions.AddSeparator;
    AddCommandButton(ADesign, 'edit.size', 'same-width');
  end
  else if Assigned(Component) then
  begin
    AddVerbButtons(ADesign, Component);
    if IsControl then
    begin
      if ADesign.Actions.Items.Count > 0 then
        ADesign.Actions.AddSeparator;
      AddCommandButton(ADesign, 'edit.bringToFront', 'arrow-double-up');
      AddCommandButton(ADesign, 'edit.sendToBack', 'arrow-double-down');
    end;
    { a page has its editor's Delete Page }
    if (Component.ClassName <> 'TPageTabSheet') and (Component.ClassName <> 'TWizardPage') then
    begin
      if ADesign.Actions.Items.Count > 0 then
        ADesign.Actions.AddSeparator;
      AddCommandButton(ADesign, 'edit.delete', 'trash');
    end;
  end
  else
  begin
    { a data module's components in order: each dataset with its data source }
    if ADesign.IsDataModule then
    begin
      AddCommandButton(ADesign, 'designer.arrangeModule', 'grid');
      { the data links: none, always, the selected query's or table's - the option, kept }
      var LinksDrop := ADesign.Actions.AddDropdown('');
      LinksDrop.IconName := 'link';
      LinksDrop.Hint := PlainCaption(SRes(@SOptionsLinkMode)).TrimRight(['.']);
      LinksDrop.ShowSubItemMarks := True;
      var LinkNames := [SRes(@SLinkModeNone), SRes(@SLinkModeAlways), SRes(@SLinkModeSelected)];
      for var Mode := 0 to 2 do
      begin
        var Sub := LinksDrop.SubItems.Add(LinkNames[Mode], LinkModeAction(Mode));
        Sub.Checked := Shell.Options.LinkMode = Mode;
      end;
    end
    else
      AddCommandButton(ADesign, 'edit.tabOrder', 'list-ordered');
    AddCommandButton(ADesign, 'edit.creationOrder', 'sequence');
    AddCommandButton(ADesign, 'designer.viewAsText', 'code');
  end;
  { Lock Controls: down while they are, whatever is selected }
  ADesign.Actions.AddSeparator;
  AddCommandButton(ADesign, 'edit.lockControls', 'lock');
  ADesign.Actions.Items[ADesign.Actions.Items.Count - 1].Checked := Designer.Locked;
  var Hidden := ',' + LowerCase(Shell.Options.HiddenTools) + ',';
  if Assigned(Shell.EditorOnPage(ADesign.Page)) and (Pos(',bar:view,', Hidden) = 0) and
    (Pos(',view.toggleformunit,', Hidden) = 0) then
  begin
    ADesign.Actions.AddSeparator;
    AddCommandButton(ADesign, 'view.toggleFormUnit', 'tab-next');
  end;
  { a data module's find box at the bar's right end }
  if ADesign.IsDataModule then
  begin
    ADesign.Actions.AddSpacer;
    ADesign.Actions.AddControlHost(ADesign.FindEdit, 220);
    ADesign.Actions.AddControlHost(ADesign.FindStatus, 64);
  end;
end;

function TIdeFormDesigner.DesignOfFind(AEdit: TObject): TDesign;
begin
  for var Open in Designs do
    if Open.FindEdit = AEdit then
      Exit(Open);
  Result := nil;
end;

procedure TIdeFormDesigner.FindInDesign(ADesign: TDesign; AStep: Integer);
begin
  var Found := ADesign.Designer.FindComponents(ADesign.FindEdit.Text);
  { the tiles that do not match are shown faint, the matching ones with their names emphasized }
  if AStep = 0 then
    ADesign.Designer.MarkText := ADesign.FindEdit.Text;
  if Length(Found) = 0 then
  begin
    ADesign.FindStatus.Caption := if ADesign.FindEdit.Text = '' then '' else SRes(@SModuleFindNone);
    Exit;
  end;
  { AStep 0: the first (the text changed); else the next or the one before, round }
  ADesign.FindAt := if AStep = 0 then 0 else (ADesign.FindAt + AStep + Length(Found)) mod Length(Found);
  ADesign.FindStatus.Caption := Format('%d / %d', [ADesign.FindAt + 1, Length(Found)]);
  var Component := Found[ADesign.FindAt];
  ADesign.Designer.SelectComponent(Component);
  var Tile := ADesign.Designer.TileOf(Component);
  if Assigned(Tile) then
    { with its name under it }
    ADesign.Backdrop.ShowSurfacePlace(Tile.Left, Tile.Top, Tile.Width, Tile.Height + 16);
end;

procedure TIdeFormDesigner.ModuleFindChange(ASender: TObject);
begin
  var Design := DesignOfFind(ASender);
  if Assigned(Design) then
    FindInDesign(Design, 0);
end;

procedure TIdeFormDesigner.ModuleFindKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  var Design := DesignOfFind(ASender);
  if Design = nil then
    Exit;
  if AKey = VK_RETURN then
  begin
    FindInDesign(Design, if ssShift in AShift then -1 else 1);
    AKey := 0;
  end
  else if AKey = VK_ESCAPE then
  begin
    Design.FindEdit.Text := '';
    Design.FindStatus.Caption := '';
    Design.Designer.MarkText := '';
    AKey := 0;
  end;
end;

{ the pixels of a design's form for each of its units }
function TIdeFormDesigner.ScaleOfDesigner(ASender: TObject): Single;
begin
  Result := 1;
  for var Open in Designs do
    if Open.Designer = ASender then
      Exit(Open.Surface.Scale);
end;

function TIdeFormDesigner.DesignItemAt(ASender: TObject; AControl: Vcl.Base.Controls.TControl; AX, AY: Single): TObject;
begin
  Result := nil;
  if not (AControl is TCustomBar) then
    Exit;
  var Scale := ScaleOfDesigner(ASender);
  Result := TItemControl(AControl).DesignItemAt(Round(AX * Scale), Round(AY * Scale));
end;

function TIdeFormDesigner.DesignItemRect(ASender: TObject; AControl: Vcl.Base.Controls.TControl; AItem: TObject;
  out ALeft, ATop, AWidth, AHeight: Single): Boolean;
begin
  Result := False;
  if not (AControl is TCustomBar) then
    Exit;
  { the pointer is looked up in the bar's own items: nothing is read from an item that may be gone }
  var Items := TCustomBar(AControl).Items;
  for var I := 0 to Items.Count - 1 do
    if TObject(Items[I]) = AItem then
    begin
      var Scale := ScaleOfDesigner(ASender);
      var Bounds := Items[I].Bounds;
      ALeft := Bounds.Left / Scale;
      ATop := Bounds.Top / Scale;
      AWidth := Bounds.Width / Scale;
      AHeight := Bounds.Height / Scale;
      Exit(True);
    end;
end;

procedure TIdeFormDesigner.DesignNavigatorClose(Sender: TObject);
begin
  Shell.Options.ShowDesignNavigator := False;
  for var Open in Designs do
    Open.Backdrop.ShowNavigator := False;
  Shell.Settings.SaveOptions;
end;

{ each design's window over its tab's area when that tab shows, hidden otherwise }
procedure TIdeFormDesigner.PlaceDesigns;
begin
  var Current := ActiveDesign;
  if Assigned(Shell.Palette) then
  begin
    Shell.Palette.Enabled := Assigned(Current);
    Shell.Palette.NonVisualOnly := Assigned(Current) and Current.IsDataModule;
  end;
  if Assigned(Shell.PaletteFilter) then
    Shell.PaletteFilter.Enabled := Assigned(Current);
  if Assigned(Shell.PaletteArrow) then
  begin
    Shell.PaletteArrow.Enabled := Assigned(Current);
    Shell.PaletteArrow.Down := (Current = nil) or (Current.Designer.PlaceClass = nil);
  end;
  { the bar over a code editor, and over the Model View tab (its buttons) }
  var ShowCode := (Current = nil) and not FormTextShowing and
    (Assigned(Shell.ActiveEditor) or Shell.ModelViewer.Owns(Shell.Tabs.ActivePage));
  Shell.CodeTools.Visible := ShowCode or FormTextShowing;
  var ShowTools := Assigned(Current) or ShowCode or FormTextShowing;
  var ToolPage := if ShowTools then Shell.Tabs.ActivePage else nil;
  { alTop reserves its row while the page's editor stays at Controls[0]. }
  if Shell.ContextTools.Parent <> ToolPage then
    Shell.ContextTools.Parent := ToolPage;
  Shell.ContextTools.Visible := ShowTools;
  if Assigned(Shell.Positioner) then
    Shell.Positioner.Form := if Assigned(Current) then Current.Surface else nil;
  for var Open in Designs do
  begin
    if (Open <> Current) or not Open.Page.Visible then
    begin
      Open.Backdrop.Visible := False;
      Open.Designer.PlaceClass := nil;
      if Assigned(Open.ActionBar) then
        Open.ActionBar.Visible := False;
      Continue;
    end;
    if Assigned(Open.ActionBar) then
    begin
      Open.ActionBar.Visible := True;
      BuildActions(Open);
    end;
    Open.Backdrop.BringToFront;
    Open.Backdrop.Visible := True;
    Open.Backdrop.PlaceSurface;
  end;
  { the code under a form in front is hidden, not only covered: covered, it kept the focus and took what was typed }
  for var I := 0 to Shell.Tabs.PageCount - 1 do
  begin
    var Editor := Shell.EditorOnPage(Shell.Tabs.Pages[I]);
    if (Editor = nil) or Assigned(Shell.MarkdownPreviewOf(Shell.Tabs.Pages[I])) then
      Continue;
    var OnPage := DesignOnPage(Shell.Tabs.Pages[I]);
    Editor.Visible := not (Assigned(OnPage) and OnPage.Showing);
  end;
  { a file's Model tab stays over its editor and design }
  if Assigned(Shell.ModelViewer) then
    Shell.ModelViewer.KeepOnTop(Shell.Tabs.ActivePage);
end;

{ F12: from a unit to its form file (X.pas -> X.form) and back }
function TIdeFormDesigner.FormTextShowing: Boolean;
begin
  var Design := DesignOnPage(Shell.Tabs.ActivePage);
  Result := Assigned(Design) and Assigned(Design.TextEditor) and Design.TextEditor.Visible;
end;

procedure TIdeFormDesigner.InspectSelection(ADesign: TDesign);
begin
  var Selected := ADesign.Designer.ComponentOf(ADesign.Designer.Selected);
  Shell.Inspector.Component := if Assigned(Selected) then Selected else ADesign.Surface;
end;

type
  { one object of a form's text: its line (0-based) and the objects around it }
  TFormObject = record
    Name, ClassId: string;
    Line: Integer;
  end;

{ the objects of a form's text, the form itself first; AHandler: that method's object in AHandled (-1 none) }
function FormObjectsOf(const AText, AHandler: string; out AHandled: Integer): TArray<TFormObject>;
begin
  Result := nil;
  AHandled := -1;
  var Around: TArray<Integer> := nil;
  var Lines := AText.Replace(#13#10, #10).Split([#10]);

  for var I := 0 to High(Lines) do
  begin
    var LineText := Trim(Lines[I]);
    if LineText.StartsWith('}') then
      SetLength(Around, Max(0, Length(Around) - 1));

    if LineText.EndsWith('{') then
    begin
      var Header := TRegEx.Match(LineText, '^(?:\w+\s+)?(\w+)\s*:\s*([\w.]+)[^=]*\{$');
      var Inherits := TRegEx.Match(LineText, '^inherited\s+(\w+)\s*\{$');
      if Header.Success or Inherits.Success then
      begin
        var Item: TFormObject;
        Item.Name := if Header.Success then Header.Groups[1].Value else Inherits.Groups[1].Value;
        Item.ClassId := if Header.Success then Header.Groups[2].Value else '';
        Item.Line := I;
        Result := Result + [Item];
        Around := Around + [High(Result)];
      end
      else
        { a value in braces: the object around it goes on }
        Around := Around + [if Around = nil then -1 else Around[High(Around)]];
      Continue;
    end;

    if (AHandler <> '') and (AHandled < 0) and (Around <> nil) then
    begin
      var Event := TRegEx.Match(LineText, '^On\w+\s*=\s*(\w+)$');
      if Event.Success and SameText(Event.Groups[1].Value, AHandler) then
        AHandled := Around[High(Around)];
    end;
  end;
end;

function TIdeFormDesigner.ComponentAt(AEditor: TCodeEditor; out AName, AClass: string): Boolean;
begin
  Result := False;
  AName := '';
  AClass := '';
  if AEditor = nil then
    Exit;
  var FormFile := ChangeFileExt(Shell.ModuleApi.PathOf(AEditor), '.form');
  var Text := '';
  var Design: TDesign := nil;
  for var Open in Designs do
    if SameText(Open.FileName, FormFile) then
      Design := Open;
  if Assigned(Design) then
    Text := FormText(Design)
  else
  if FileExists(FormFile) then
    Text := TFile.ReadAllText(FormFile, TEncoding.UTF8);
  if Text = '' then
    Exit;

  { the names with dots at the caret, outside strings and comments }
  var Caret := AEditor.TextPosition;
  var Chain: TArray<string> := nil;
  var Tokens := Tokenize(AEditor.Text);
  for var I := 0 to High(Tokens) do
    if (Tokens[I].Kind = tkIdentifier) and (Tokens[I].Line = Caret.Line + 1) and (Tokens[I].Column <= Caret.Char) and
      (Tokens[I].Column + Length(Tokens[I].Text) >= Caret.Char) then
    begin
      var First := I;
      while (First >= 2) and Tokens[First - 1].IsWord('.') and (Tokens[First - 2].Kind = tkIdentifier) do
        Dec(First, 2);
      { part of what a call gives (Find(X).Caption): not the form's }
      if (First >= 1) and Tokens[First - 1].IsWord('.') then
        Exit;
      while First <= I do
      begin
        Chain := Chain + [Tokens[First].Text];
        Inc(First, 2);
      end;
      Break;
    end;
  if Chain = nil then
    Exit;

  var Handled := -1;
  var Objects := FormObjectsOf(Text, '', Handled);
  if Objects = nil then
    Exit;
  { Self., Form1. and TForm1. name the form }
  var OfForm := False;
  if (Length(Chain) > 1) and (SameText(Chain[0], 'Self') or SameText(Chain[0], Objects[0].Name) or
    SameText(Chain[0], Objects[0].ClassId)) then
  begin
    Delete(Chain, 0, 1);
    OfForm := True;
  end;

  var At := -1;
  for var I := 0 to High(Objects) do
    if (At < 0) and SameText(Objects[I].Name, Chain[0]) then
      At := I;
  if (At < 0) and ((Length(Chain) = 1) or OfForm) then
  begin
    FormObjectsOf(Text, Chain[0], Handled);
    At := Handled;
  end;
  if At < 0 then
    Exit;

  AName := Objects[At].Name;
  AClass := Objects[At].ClassId;
  Result := True;
end;

function TIdeFormDesigner.ShowComponent(const AFormFile, AName: string): Boolean;
begin
  Result := False;
  if not FileExists(AFormFile) then
    Exit;
  Shell.RecordPlace;
  var Design := OpenDesign(AFormFile);
  if Design = nil then
    Exit;

  if Assigned(Design.TextEditor) then
  begin
    var Handled := -1;
    for var Item in FormObjectsOf(Design.TextEditor.Text, '', Handled) do
      if SameText(Item.Name, AName) then
      begin
        Design.TextEditor.TextPosition := GetPosition(1, Item.Line);
        Result := True;
        Break;
      end;
    Exit;
  end;

  var Component := if SameText(Design.Surface.Name, AName) then TComponent(Design.Surface)
    else Design.Surface.FindComponent(AName);
  if Component = nil then
    Exit;
  Design.Designer.SelectComponent(Component);
  InspectSelection(Design);
  Shell.FillInstances;
  { a data module's component may be out of sight }
  var Tile := Design.Designer.TileOf(Component);
  if Assigned(Tile) then
    Design.Backdrop.ShowSurfacePlace(Tile.Left, Tile.Top, Tile.Width, Tile.Height + 16);
  Result := True;
end;

procedure TIdeFormDesigner.ToggleFormUnit;
begin
  { the tab's design: in front or behind its code, on the same tab }
  var Design := DesignOnPage(Shell.Tabs.ActivePage);
  { the form as text: it and the code in turn (Delphi's F12), the design made again only by Alt+F12 }
  if Assigned(Design) and Assigned(Design.TextEditor) then
  begin
    if Design.TextEditor.Visible then
    begin
      Design.TextEditor.Visible := False;
      Shell.StructureSignature := '';
      Shell.RefreshCodeStructure;
      if Assigned(Shell.ActiveEditor) and Shell.ActiveEditor.CanFocus then
        Shell.ActiveEditor.SetFocus;
    end
    else
    begin
      Design.TextEditor.Visible := True;
      Design.TextEditor.BringToFront;
      if Design.TextEditor.CanFocus then
        Design.TextEditor.SetFocus;
    end;
    Shell.UpdateChrome;
    { the Code / Design tabs below as the side in front }
    Shell.UpdateStatus(nil);
    Exit;
  end;
  if Assigned(Design) then
  begin
    if Design.Showing and (Shell.ActiveEditor = nil) then
      Exit;
    Design.Showing := not Design.Showing;
    PlaceDesigns;
    if Design.Showing then
    begin
      LastDesign := Design;
      InspectSelection(Design);
      Shell.FillInstances;
      Shell.RefreshStructure;
    end
    else
    begin
      { Delphi's: the code of a form - the inspector keeps the form's selection }
      InspectSelection(Design);
      Shell.StructureSignature := '';
      Shell.RefreshCodeStructure;
      if Assigned(Shell.ActiveEditor) and Shell.ActiveEditor.CanFocus then
        Shell.ActiveEditor.SetFocus;
    end;
    Exit;
  end;
  if Assigned(Shell.Tabs.ActivePage) then
  begin
    var FormFile := ChangeFileExt(Shell.Tabs.ActivePage.Hint, '.form');
    if FileExists(FormFile) then
      OpenDesign(FormFile);
  end;
end;

function TIdeFormDesigner.MaySaveDesign(ADesign: TDesign): Boolean;
begin
  var Stamp := StampOf(ADesign.FileName);
  if (Stamp.WriteTime = 0) or (not ADesign.Conflict and SameStamp(Stamp, ADesign.Stamp)) then
    Exit(True);
  Result := Shell.FileSync.AskOverwrite(ADesign.FileName);
  if Result then
  begin
    ADesign.Conflict := False;
    ADesign.Stamp := Stamp;
  end;
end;

procedure TIdeFormDesigner.SaveDesign(ADesign: TDesign);
begin
  { View as Text: the text is the form (user: an edit there was lost on saving - the design under it was
    written); the design is made from it when Alt+F12 goes back }
  if Assigned(ADesign.TextEditor) then
  begin
    WriteSourceText(ADesign.FileName, ADesign.TextEditor.Text);
    ADesign.Modified := False;
    ADesign.Conflict := False;
    ADesign.Stamp := StampOf(ADesign.FileName);
    Shell.Log(SRes(@SLogSave, [ExtractFileName(ADesign.FileName)]));
    Exit;
  end;

  SyncFormFields(ADesign);
  WriteSourceText(ADesign.FileName, ADesign.Designer.Save);
  ADesign.Modified := False;
  ADesign.Conflict := False;
  ADesign.Stamp := StampOf(ADesign.FileName);
  Shell.Log(SRes(@SLogSave, [ExtractFileName(ADesign.FileName)]));
end;

procedure TIdeFormDesigner.FormTextChanged(Sender: TObject);
begin
  for var Design in Designs do
    if Design.TextEditor = Sender then
      Design.Modified := True;
end;

procedure TIdeFormDesigner.CheckFormFiles;
begin
  for var Design in Copy(Designs) do
  begin
    var Stamp := StampOf(Design.FileName);
    if (Stamp.WriteTime = 0) or SameStamp(Stamp, Design.Stamp) then
      Continue;

    if Design.Modified then
    begin
      Design.Stamp := Stamp;
      if not Design.Conflict then
        Shell.FileSync.LeftAlone := Shell.FileSync.LeftAlone + [Design.FileName];
      Design.Conflict := True;
      Shell.Log(SRes(@SLogFormChangedOutside, [ExtractFileName(Design.FileName)]), okWarning);
      Continue;
    end;

    var Name := ExtractFileName(Design.FileName);
    var Text := '';
    var WasRead := False;
    try
      Text := TFile.ReadAllText(Design.FileName, TEncoding.UTF8);
      WasRead := True;
    except
      { another program is writing it: the next look reads it }
      on E: EStreamError do
        Text := '';
    end;
    if not WasRead then
      Continue;
    Design.Stamp := Stamp;
    Design.Conflict := False;
    Shell.FileSync.Reloaded := Shell.FileSync.Reloaded + [Design.FileName];
    if Assigned(Design.TextEditor) then
    begin
      { shown as text: the text is the file's (the design is made from it on the way back) }
      Design.TextEditor.OnChange := nil;
      Design.TextEditor.Text := Text;
      Design.TextEditor.OnChange := FormTextChanged;
    end
    else
    begin
      { RemakeDesign frees the design: what is kept of it read first }
      var ActivePage := Shell.Tabs.ActivePage;
      var Showing := Design.Showing;
      var Remade := RemakeDesign(Design, Text);
      Remade.Modified := False;
      if Remade.TextEditor = nil then
        Remade.Showing := Showing;
      Shell.Tabs.ActivePage := ActivePage;
      PlaceDesigns;
    end;
    Shell.Log(SRes(@SLogFormReloaded, [Name]));
  end;
end;

{$I IdePaletteOrder.inc}

{ a class's place in Delphi's palette order (PaletteOrder); one it does not list after them all }
function PaletteRank(AClass: TClass): Integer;
begin
  for var Index := 0 to High(PaletteOrder) do
    if SameText(PaletteOrder[Index], AClass.ClassName) then
      Exit(Index);
  Result := Length(PaletteOrder);
end;

procedure TIdeFormDesigner.FillPalette;
begin
  var Classes: TArray<TClass>;
  for var ComponentClass in RegisteredFormClasses do
    { controls and the non-visual components (TTimer: a tile on the form), not forms }
    if ComponentClass.InheritsFrom(TComponent) and not ComponentClass.InheritsFrom(Vcl.Base.Forms.TForm) and
      { a bare frame is an empty panel: a frame is placed by its own class }
      (ComponentClass <> Vcl.Base.ExtCtrls.TFrame) and not ComponentClass.InheritsFrom(Vcl.Base.ExtCtrls.TDataModule) then
      Classes := Classes + [TClass(ComponentClass)];
  { the design packages load in any order: within a page Delphi's order (a stable insertion sort - the ones it does
    not list keep the order they came in) }
  for var Index := 1 to High(Classes) do
  begin
    var Moving := Classes[Index];
    var Rank := PaletteRank(Moving);
    var At := Index;
    while (At > 0) and (PaletteRank(Classes[At - 1]) > Rank) do
    begin
      Classes[At] := Classes[At - 1];
      Dec(At);
    end;
    Classes[At] := Moving;
  end;
  Shell.Palette.DescriptionOf := function(AClass: TClass): string begin Result := ComponentDescription(AClass); end;
  Shell.Palette.SetClasses(Classes, function(AClass: TClass): string begin Result := FormClassCategory(AClass); end,
    function(AClass: TClass): string begin Result := FormClassIcon(AClass); end);
end;

function TIdeFormDesigner.CanPlaceComponent(ADesign: TDesign; AClass: TClass): Boolean;
begin
  Result := Assigned(ADesign) and Assigned(AClass) and AClass.InheritsFrom(TComponent) and
    not AClass.InheritsFrom(Vcl.Base.Forms.TForm) and not AClass.InheritsFrom(Vcl.Base.ExtCtrls.TDataModule) and
    (AClass <> Vcl.Base.ExtCtrls.TFrame) and
    (not ADesign.IsDataModule or not AClass.InheritsFrom(Vcl.Base.Controls.TControl));
end;

procedure TIdeFormDesigner.PalettePlace(ASender: TObject; AClass: TClass);
begin
  var Design := ActiveDesign;
  if not CanPlaceComponent(Design, AClass) then
    Exit;
  Design.Designer.PlaceClass := nil;
  if AClass.InheritsFrom(Vcl.Base.Controls.TControl) then
    Design.Designer.AddControl(Vcl.Base.Controls.TControlClass(AClass), nil, 16, 16)
  else
    Design.Designer.AddComponent(TComponentClass(AClass), 16, 16);
end;

procedure TIdeFormDesigner.DesignSelected(Sender: TObject);
begin
  ScheduleActions;
  for var Open in Designs do
    if (Open.Designer = Sender) and (Open <> LastDesign) then
    begin
      LastDesign := Open;
      Shell.RefreshStructure;
    end;
  { several selected: the inspector shows (and sets) what they have in common, as Delphi's }
  var Designer := TFormDesigner(Sender);
  if Designer.SelectionCount > 1 then
  begin
    var Objects: TArray<TObject> := nil;
    for var Index := 0 to Designer.SelectionCount - 1 do
      Objects := Objects + [TObject(Designer.ComponentOf(Designer.Selection[Index]))];
    Shell.Inspector.SetObjects(Objects);
    Shell.InspectedCount := Length(Objects);
  end
  else if Assigned(Designer.SelectedItem) then
  begin
    Shell.Inspector.Component := Designer.SelectedItem;
    Shell.InspectedCount := 1;
  end
  else
  begin
    Shell.Inspector.Component := Designer.ComponentOf(Designer.Selected);
    Shell.InspectedCount := 1;
  end;
  Shell.FillInstances;
  { the quick edit window open: it follows the selection }
  if Assigned(QuickEdit) and Assigned(QuickEdit.Target) then
    QuickEdit.Bind(Designer, if Designer.SelectionCount = 1 then Designer.ComponentOf(Designer.Selected) else nil);
  { the form's size handles show while the form itself is selected }
  for var Open in Designs do
    if (Open.Designer = Sender) and Assigned(Open.Backdrop) then
      Open.Backdrop.Redraw;
end;

procedure TIdeFormDesigner.SyncFormFields(ADesign: TDesign; AToDisk: Boolean);

  function HadComponent(const AFieldName: string): Boolean;
  begin
    Result := False;
    for var Known in ADesign.FieldNames do
      if SameText(Known, AFieldName) then
        Exit(True);
  end;

  { by its whole name: Vcl.GridPanel is not Vcl.Grid }
  function HasUnit(const AText, AUnitName: string): Boolean;
  begin
    Result := SameText(AUnitName, ChangeFileExt(ExtractFileName(ADesign.FileName), ''));
    var Code := TRegEx.Replace(AText, '\{[^}]*\}|\(\*.*?\*\)|//[^\r\n]*', ' ', [roSingleLine]);
    for var Clause in TRegEx.Matches(Code, '\buses\b([^;]*);', [roIgnoreCase]) do
      for var Used in Clause.Groups[1].Value.Split([',']) do
      begin
        var Name := Trim(Used);
        { Name in 'file' }
        for var I := 1 to Length(Name) do
          if Name[I] <= ' ' then
          begin
            SetLength(Name, I - 1);
            Break;
          end;
        if SameText(Name, AUnitName) then
          Exit(True);
      end;
  end;

begin
  var UnitFile := ChangeFileExt(ADesign.FileName, '.pas');
  if not FileExists(UnitFile) then
    Exit;
  var Lines := TStringList.Create;
  try
    { the editor's text when the unit is open: what the user typed is kept }
    Lines.Text := Shell.UnitText(UnitFile);
    var Changed := False;
    var InsertAt, MethodAt: Integer;
    if not FormClassSlots(Lines, ADesign.Designed.FormClassName, InsertAt, MethodAt) then
      Exit;
    var ClassLine := 0;
    for var Index := InsertAt - 1 downto 0 do
      if Pos('=class(', LowerCase(StringReplace(Lines[Index], ' ', '', [rfReplaceAll]))) > 0 then
      begin
        ClassLine := Index;
        Break;
      end;
    var ClassEnd := if MethodAt < Lines.Count then MethodAt else Lines.Count - 1;
    { the fields the class declares - every name of a list too (A, B, C: TButton; one written by hand: it was
      not seen, and the same fields were added again) }
    var DeclaredFields := TStringList.Create;
    DeclaredFields.CaseSensitive := False;
    { each field's type, by its name (lower case) }
    var FieldTypes := TStringList.Create;
    for var Index := ClassLine to ClassEnd do
    begin
      var Declaration := LowerCase(StringReplace(Lines[Index], ' ', '', [rfReplaceAll]));
      if Pos('//', Declaration) > 0 then
        Declaration := Copy(Declaration, 1, Pos('//', Declaration) - 1);
      var Colon := Pos(':', Declaration);
      if (Colon = 0) or Declaration.StartsWith('procedure') or Declaration.StartsWith('function') or
        Declaration.StartsWith('property') or Declaration.StartsWith('constructor') or Declaration.StartsWith('destructor') then
        Continue;
      var FieldType := Copy(Declaration, Colon + 1, MaxInt).TrimRight([';']);
      for var FieldName in Copy(Declaration, 1, Colon - 1).Split([',']) do
        if FieldName <> '' then
        begin
          DeclaredFields.Add(FieldName);
          FieldTypes.Values[FieldName] := FieldType;
        end;
    end;
    var UsesNeeded := TStringList.Create;
    try
      { a component renamed (the inspector's Name, Delphi): its field, the one of its class no component has, is
        renamed through the unit - not a second field beside it, the old one left without a component (LUMI1012).
        Only when it is that one: one component of the class without a field and one such field, and that one had a
        component (FieldNames) - a field the user declared for a control made in code is left alone }
      var Missing := TStringList.Create;
      var Orphans := TStringList.Create;
      try
        for var Index := 0 to ADesign.Surface.ComponentCount - 1 do
        begin
          var Component := ADesign.Surface.Components[Index];
          if (Component.Name <> '') and not ADesign.Designer.IsInherited(Component) and
            (DeclaredFields.IndexOf(Component.Name) < 0) then
            Missing.AddObject(LowerCase(Component.ClassName), Component);
        end;
        for var FieldName in DeclaredFields do
          if (ADesign.Surface.FindComponent(FieldName) = nil) and HadComponent(FieldName) then
            Orphans.Add(FieldTypes.Values[FieldName] + '=' + FieldName);
        for var Index := 0 to Missing.Count - 1 do
        begin
          var ClassKey := Missing[Index];
          var SameClassMissing := 0;
          for var Other in Missing do
            if Other = ClassKey then
              Inc(SameClassMissing);
          var Candidates: TArray<string> := nil;
          for var Orphan in Orphans do
            if Orphan.StartsWith(ClassKey + '=') then
              Candidates := Candidates + [Copy(Orphan, Length(ClassKey) + 2, MaxInt)];
          if (SameClassMissing <> 1) or (Length(Candidates) <> 1) then
            Continue;
          var NewName := TComponent(Missing.Objects[Index]).Name;
          var UseCount := 0;
          Lines.Text := RenameIdentifier(Lines.Text, Candidates[0], NewName, UseCount);
          DeclaredFields.Delete(DeclaredFields.IndexOf(Candidates[0]));
          DeclaredFields.Add(NewName);
          Orphans.Delete(Orphans.IndexOf(ClassKey + '=' + Candidates[0]));
          { the handlers' keys follow it: Old.OnClick -> New.OnClick }
          var Events := ADesign.Designed.Events;
          for var EventIndex := 0 to Events.Count - 1 do
            if Events.Names[EventIndex].StartsWith(Candidates[0] + '.', True) then
              Events[EventIndex] := NewName + Copy(Events[EventIndex], Length(Candidates[0]) + 1, MaxInt);
          Shell.ManualArea.ComponentRenamed(ADesign.Designed.FormClassName, Candidates[0], NewName);
          Changed := True;
        end;
        { a component deleted: its field goes too (Delphi) - a line of its own, of a component class; another
          kind of line is the user's (LUMI1012 tells) }
        for var Orphan in Orphans do
        begin
          var OrphanName := Copy(Orphan, Pos('=', Orphan) + 1, MaxInt);
          var OrphanClass := GetClass(Copy(Orphan, 1, Pos('=', Orphan) - 1));
          if (OrphanClass = nil) or not OrphanClass.InheritsFrom(TComponent) then
            Continue;
          for var Index := ClassLine + 1 to (if InsertAt < Lines.Count then InsertAt else Lines.Count) - 1 do
            if TRegEx.IsMatch(Lines[Index], '^\s*' + OrphanName + '\s*:\s*[\w.]+\s*;\s*$', [roIgnoreCase]) then
            begin
              Lines.Delete(Index);
              Dec(InsertAt);
              DeclaredFields.Delete(DeclaredFields.IndexOf(OrphanName));
              Changed := True;
              Break;
            end;
        end;
      finally
        Orphans.Free;
        Missing.Free;
      end;
      { the renames moved no line: the places stand }

      for var Index := 0 to ADesign.Surface.ComponentCount - 1 do
      begin
        var Component := ADesign.Surface.Components[Index];
        if (Component.Name = '') or ADesign.Designer.IsInherited(Component) then
          Continue;
        if DeclaredFields.IndexOf(Component.Name) < 0 then
        begin
          { one field a line (the designer's way) }
          Lines.Insert(InsertAt, '    ' + Component.Name + ': ' + Component.ClassName + ';');
          Inc(InsertAt);
          Changed := True;
        end;
        var Units := TStringList.Create;
        var Editor := GetComponentEditor(Component, ADesign.Designer);
        try
          Units.Add(Component.UnitName);
          if Editor <> nil then
            Editor.RequiresUnits(Units);
          for var UnitName in Units do
            if (UsesNeeded.IndexOf(UnitName) < 0) and not HasUnit(Lines.Text, UnitName) then
              UsesNeeded.Add(UnitName);
        finally
          Editor.Free;
          Units.Free;
        end;
      end;
      { the units of those classes: into the first uses clause }
      if UsesNeeded.Count > 0 then
        for var Index := 0 to Lines.Count - 1 do
          if LowerCase(Trim(Lines[Index])).StartsWith('uses') then
          begin
            for var Inner := Index to Lines.Count - 1 do
              if Pos(';', Lines[Inner]) > 0 then
              begin
                var At := Pos(';', Lines[Inner]);
                Lines[Inner] := Copy(Lines[Inner], 1, At - 1) + ', ' + string.Join(', ', UsesNeeded.ToStringArray) +
                  Copy(Lines[Inner], At, MaxInt);
                Changed := True;
                Break;
              end;
            Break;
          end;
    finally
      UsesNeeded.Free;
      FieldTypes.Free;
      DeclaredFields.Free;
    end;
    if Changed then
      Shell.SetUnitText(UnitFile, Lines.Text, AToDisk, True)
    { saving: the fields are in the unit's editor already (added as the form changed) - the file gets them with the
      form's, as before (the form and its unit saved together, Delphi) }
    else if AToDisk and not SameCode(Lines.Text, ReadSourceText(UnitFile)) then
    begin
      WriteSourceText(UnitFile, Lines.Text);
      Shell.FileSync.Written(UnitFile);
    end;
    ADesign.FieldNames := ADesign.ComponentNames;
  finally
    Lines.Free;
  end;
end;

procedure TIdeFormDesigner.DesignDefaultAction(Sender: TObject);
begin
  var Design: TDesign := nil;
  for var Open in Designs do
    if Open.Designer = Sender then
      Design := Open;
  if (Design = nil) or (Design.Designer.Selected = nil) then
    Exit;
  var Component: TComponent := Design.Designer.ComponentOf(Design.Designer.Selected);
  { the component's editor: its Edit (Delphi) - none, or one without verbs that is not a TDefaultEditor: the
    default event's handler }
  var Editor := GetComponentEditor(Component, Design.Designer);
  if Assigned(Editor) and (Editor.GetVerbCount = 0) and not (Editor is TDefaultEditor) then
    FreeAndNil(Editor);
  if Editor = nil then
    Editor := TDefaultEditor.Create(Component, Design.Designer);
  try
    Editor.Edit;
  finally
    Editor.Free;
  end;
end;

procedure TIdeFormDesigner.ShowQuickEdit(ADesigner: TFormDesigner);
begin
  if (ADesigner = nil) or (ADesigner.Selected = nil) or (ADesigner.SelectionCount <> 1) then
    Exit;
  if QuickEdit = nil then
  begin
    QuickEdit := TQuickEditWindow.CreateQuickEdit(ShellForm);
    QuickEdit.Inspector.OnGetEditorClass := Shell.InspectorEditorClass;
  end;
  QuickEdit.Bind(ADesigner, ADesigner.ComponentOf(ADesigner.Selected));
  QuickEdit.Show;
  { beside its button (the form itself selected, from the menu: beside the form's corner) }
  var Left, Top, Size: Single;
  if not ADesigner.QuickEditRect(Left, Top, Size) then
  begin
    Left := 0;
    Top := 0;
    Size := 0;
  end;
  var Scale := ADesigner.Form.Scale;
  var Place := ADesigner.Form.PixelsToScreen(Point(Round((Left + Size + 4) * Scale), Round(Top * Scale)));
  QuickEdit.SetBounds(Place.X, Place.Y, QuickEdit.Width, QuickEdit.Height);
end;

procedure TIdeFormDesigner.DesignQuickEdit(Sender: TObject);
begin
  ShowQuickEdit(TFormDesigner(Sender));
end;

procedure TIdeFormDesigner.QuickEditClick(Sender: TObject);
begin
  if Assigned(ActiveDesign) then
    ShowQuickEdit(ActiveDesign.Designer);
end;

procedure TIdeFormDesigner.InspectorValueChanged(Sender: TObject);
begin
  var Shown := Shell.Inspector.Component;
  for var Open in Designs do
    if Assigned(Shown) and ((Open.Designer.ComponentOf(Open.Designer.Selected) = Shown) or
      (Open.Designer.SelectedItem = Shown)) then
    begin
      Open.Designer.Modified;
      Exit;
    end;
end;

procedure TIdeFormDesigner.DesignEditProperty(Sender: TObject; AComponent: TComponent; const APropertyName: string);
begin
  EditDesignProperty(TFormDesigner(Sender), AComponent, APropertyName);
end;

procedure TIdeFormDesigner.DesignDroppedReferences(ASender: TObject; const AReferences: TArray<string>);
begin
  Shell.Log(SRes(@SPasteReferencesDropped, [string.Join(', ', AReferences)]), okWarning);
end;

procedure TIdeFormDesigner.DesignCreateEvent(Sender: TObject; AComponent: TComponent; const AEventName: string);
begin
  for var Open in Designs do
    if Open.Designer = Sender then
    begin
      Shell.CreateEventHandler(Open, AComponent, AEventName);
      Exit;
    end;
end;

function TIdeFormDesigner.DesignOf(AComponent: TComponent): TDesign;
begin
  Result := nil;
  for var Open in Designs do
    if Assigned(AComponent) and ((AComponent = Open.Surface) or (AComponent.Owner = Open.Surface)) then
      Exit(Open);
end;

procedure TIdeFormDesigner.LoadComponentTemplates;
begin
  var Names: TArray<string> := nil;
  if DirectoryExists(Shell.TemplatesFolder) then
    for var FileName in TDirectory.GetFiles(Shell.TemplatesFolder, '*.form') do
      Names := Names + [ChangeFileExt(ExtractFileName(FileName), '')];
  Shell.Palette.TemplateNames := Names;
  { each one's page and icon (Name.json beside it; none: the Templates page, its letter) }
  for var Name in Names do
  begin
    var InfoFile := TPath.Combine(Shell.TemplatesFolder, Name + '.json');
    if not FileExists(InfoFile) then
      Continue;
    try
      var Info := ParseJsonObject(TFile.ReadAllText(InfoFile, TEncoding.UTF8));
      if Info = nil then
        Continue;
      try
        Shell.Palette.SetTemplateInfo(Name, Info.S['page'], Info.S['icon']);
      finally
        Info.Free;
      end;
    except
      on EJsonException do
        Continue;
    end;
  end;
end;

function TIdeFormDesigner.CreateComponentTemplate(ADesign: TDesign; const AName: string; const APage: string;
  const AIconClass: string): Boolean;
begin
  Result := False;
  var Design := ADesign;
  if (Design = nil) or (Trim(AName) = '') then
    Exit;
  var Text := Design.Designer.SelectionText;
  if Text = '' then
    Exit;
  { the event links stay behind: their handlers are in this form's unit, not in the one it is placed on }
  var Kept: TArray<string> := nil;
  for var Line in Text.Replace(#13#10, #10).Split([#10]) do
  begin
    var Trimmed := Trim(Line);
    var At := Pos('=', Trimmed);
    var IsEvent := Trimmed.StartsWith('On') and (At > 0) and IsValidIdent(Trim(Copy(Trimmed, 1, At - 1))) and
      IsValidIdent(Trim(Copy(Trimmed, At + 1, MaxInt)));
    if not IsEvent then
      Kept := Kept + [Line];
  end;
  ForceDirectories(Shell.TemplatesFolder);
  TAtomicFile.WriteAllText(TPath.Combine(Shell.TemplatesFolder, Trim(AName) + '.form'), string.Join(#10, Kept), True);
  var Info := TJsonObject.Create;
  try
    Info.S['page'] := Trim(APage);
    Info.S['icon'] := Trim(AIconClass);
    WriteJsonFile(TPath.Combine(Shell.TemplatesFolder, Trim(AName) + '.json'), Info);
  finally
    Info.Free;
  end;
  LoadComponentTemplates;
  Result := True;
end;

function TIdeFormDesigner.IsNonVisualTemplate(const AName: string): Boolean;
begin
  Result := False;
  var FileName := TPath.Combine(Shell.TemplatesFolder, AName + '.form');
  if not FileExists(FileName) then
    Exit;
  var Objects := ParseFormObjects(TFile.ReadAllText(FileName, TEncoding.UTF8).Split([#10]));
  if Length(Objects) < 2 then
    Exit;
  { The first object is the clipboard wrapper. }
  for var Index := 1 to High(Objects) do
  begin
    var ItemClass := GetClass(Objects[Index].ClassName);
    if not Assigned(ItemClass) or ItemClass.InheritsFrom(Vcl.Base.Controls.TControl) or
      ItemClass.InheritsFrom(Vcl.Base.ExtCtrls.TDataModule) then
      Exit;
  end;
  Result := True;
end;

function TIdeFormDesigner.PlaceComponentTemplate(ADesign: TDesign; const AName: string): Boolean;
begin
  Result := False;
  var FileName := TPath.Combine(Shell.TemplatesFolder, AName + '.form');
  if (ADesign = nil) or not FileExists(FileName) or (ADesign.IsDataModule and not IsNonVisualTemplate(AName)) then
    Exit;
  Result := ADesign.Designer.PasteText(TFile.ReadAllText(FileName, TEncoding.UTF8));
end;

procedure TIdeFormDesigner.PaletteTemplate(ASender: TObject; const AName: string);
begin
  PlaceComponentTemplate(ActiveDesign, AName);
end;

procedure TIdeFormDesigner.PaletteDrop(ASender: TObject; AClass: TClass; const AScreenPoint: TPoint);
begin
  var Design := ActiveDesign;
  if not CanPlaceComponent(Design, AClass) then
    Exit;
  Design.Designer.PlaceClass := nil;
  var At := Design.Surface.ScreenToPixels(AScreenPoint);
  { Scale has the zoom in it }
  var X := At.X / Design.Surface.Scale;
  var Y := At.Y / Design.Surface.Scale;
  if (X < 0) or (Y < 0) or (X >= Design.Surface.Width) or (Y >= Design.Surface.Height) then
    Exit;
  if AClass.InheritsFrom(Vcl.Base.Controls.TControl) then
  begin
    { the form's innermost control there that takes it (a panel, a group box), else the form }
    var Into := Design.Designer.ContainerFor(X, Y, AClass);
    Design.Designer.AddControlAt(Vcl.Base.Controls.TControlClass(AClass), Into, X, Y);
  end
  else
    Design.Designer.AddComponent(TComponentClass(AClass), X, Y);
end;

procedure TIdeFormDesigner.PaletteMenu(ASender: TObject; AX, AY: Integer);
begin
  var Panel := Shell.PanelById('palette');
  if Assigned(Panel) then
    Shell.ShowPanelMenu(Panel, Point(AX, AY));
end;

procedure TIdeFormDesigner.PalettePick(ASender: TObject; AClass: TClass);
begin
  var Design := ActiveDesign;
  if not CanPlaceComponent(Design, AClass) then
  begin
    { the one chosen before is not the marked one any more }
    if Assigned(Design) then
      Design.Designer.PlaceClass := nil;
    Exit;
  end;
  Design.Designer.PlaceClass := TComponentClass(AClass);
  Shell.Palette.ShowChosen(AClass);
end;

procedure TIdeFormDesigner.DesignPlaced(Sender: TObject; AClass: TClass);
begin
  { counted once it is on the form, not when it is chosen: a list sorted by use would move under the mouse }
  Shell.Palette.Used(AClass);
end;

procedure TIdeFormDesigner.PalettePointer(ASender: TObject);
begin
  var Design := ActiveDesign;
  if Assigned(Design) then
    Design.Designer.PlaceClass := nil;
  { a row chosen with the keys has no PlaceClass; the arrow's own click has turned it over }
  Shell.Palette.ClearSelection;
  Shell.PaletteArrow.Down := True;
end;

procedure TIdeFormDesigner.DesignPlaceClassChanged(Sender: TObject);
begin
  var Selecting := TFormDesigner(Sender).PlaceClass = nil;
  Shell.PaletteArrow.Down := Selecting;
  if Selecting then
    Shell.Palette.ClearSelection;
end;

procedure TIdeFormDesigner.DesignChanged(Sender: TObject);
begin
  for var Open in Designs do
    if Open.Designer = Sender then
    begin
      ScheduleActions;
      ScheduleTerms;
      Open.Modified := True;
      LastDesign := Open;
      { the text before this change, to undo (a hundred steps) }
      if not RemakingDesign and Assigned(Open.UndoTexts) then
      begin
        var Now := Open.Designer.Save;
        if Now <> Open.SavedText then
        begin
          Open.UndoTexts.Add(Open.SavedText);
          if Open.UndoTexts.Count > 100 then
            Open.UndoTexts.Delete(0);
          Open.RedoTexts.Clear;
          Open.SavedText := Now;
        end;
      end;
      { a component put on, or renamed: its field in the unit at once, as Delphi (code insight knows it; it was
        added only on saving) }
      if not RemakingDesign and not Assigned(Open.TextEditor) then
        SyncFormFields(Open, False);
      { the title bar shows the form's caption and size }
      if Assigned(Open.Backdrop) then
        Open.Backdrop.Redraw;
    end;
  Shell.RefreshStructure;
end;

{ a platform form: its unit (the class; $R *.form links the form file, as Delphi's .dfm) and its form file }
function TIdeFormDesigner.NewForm: string;
begin
  Shell.NeedFolder;
  var Name := Shell.FreeFormName('Form');
  var UnitName := Shell.FreeName('Unit', '.pas', '.form');
  Result := Name;
  var UnitFile := Shell.ProjectArea.NewFileFolder + UnitName + '.pas';
  var FormFile := ChangeFileExt(UnitFile, '.form');
  Shell.WriteSourceFile(UnitFile, NewModuleUnitText(nmForm, UnitName, Name));
  TFile.WriteAllText(FormFile, NewModuleFormText(nmForm, Name), TEncoding.UTF8);
  Shell.AddToProgram(UnitName);
  if Shell.ProjectArea.AddFilesToProject([UnitFile]) = 0 then
    Shell.OpenFolder(Shell.FFolder);
  OpenDesign(FormFile);
end;

end.
