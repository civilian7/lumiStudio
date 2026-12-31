unit IdeLanguageEditor;

{ Tools > Language Editor: the IDE's own texts translated into another language, in a window of its own beside the IDE -
  every text with its Korean and English, the translation typed in the list or in the box below, what is wrong with it;
  the language made, saved, taken from and given to a .lang file, and put on the running IDE at once. The same for other
  programs (translation.*, api\translation.json). The texts and their checks are IdeLanguageTexts'. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Types, System.Generics.Collections, Vcl.WinForms, Vcl.WinControls,
  Vcl.Base.Controls, Vcl.Base.Forms, Vcl.Panel, Vcl.Buttons, Vcl.Labels, Vcl.ComboBox, Vcl.Edit, Vcl.Memo, Vcl.Splitter,
  Vcl.Grid, Vcl.GridStyleRules, Vcl.Bar, IdeLanguageTexts;
{$ENDREGION}

type
  TIdeLanguageEditor = class(TComponent)
  private
    FWindow: Vcl.WinForms.TWinForm;
    FTexts: TLanguageTexts;
    { the rows shown (their numbers in FTexts) }
    FShown: TArray<Integer>;
    { the row the boxes below show: what is typed there is its translation }
    FDetailRow: Integer;
    { the codes of the language box's items }
    FCodes: TArray<string>;
    { the languages' commands registered (tools.language.<code>) }
    FCommandIds: TArray<string>;
    FObserver: Integer;
    { the boxes filled by the program, not the user }
    FFilling: Boolean;
    FTop, FDetail: TPanel;
    FLanguageBox, FPartBox, FFilterBox: TComboBox;
    FSearch: TEdit;
    FProgress, FProblem: TLabel;
    FGrid: TGrid;
    FNames: array[0..2] of TLabel;
    FBoxes: array[0..2] of TMemo;
    FNewButton, FImportButton, FExportButton, FSaveButton, FApplyButton: TButton;
    procedure ApplyLanguage;
    procedure BuildWindow;
    procedure FillLanguages;
    procedure FillRows;
    procedure ShowProgress;
    procedure ShowRow;
    function CurrentRow: Integer;
    procedure OpenLanguage(const ACode: string);
    procedure LanguageChange(ASender: TObject);
    procedure FilterChange(ASender: TObject);
    procedure TranslationChange(ASender: TObject);
    procedure DetailResize(ASender: TObject);
    procedure GridResize(ASender: TObject);
    procedure GridText(ASender: TObject; ACol, ARow: Integer; var AText: string);
    procedure GridSetText(ASender: TObject; ACol, ARow: Integer; const AText: string);
    procedure GridStyle(ASender: TObject; ACol, ADataRow: Integer; var AStyle: TGridCellStyle);
    procedure GridSelect(ASender: TObject);
    procedure NewClick(ASender: TObject);
    procedure ImportClick(ASender: TObject);
    procedure ExportClick(ASender: TObject);
    procedure SaveClick(ASender: TObject);
    procedure ApplyClick(ASender: TObject);
    procedure WindowClose(ASender: TObject; var AAction: TCloseAction);
    procedure WindowCloseQuery(ASender: TObject; var ACanClose: Boolean);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm); reintroduce;
    destructor Destroy; override;
    { the window shown (made the first time), on the language the IDE shows now or the first one of the user's }
    procedure Show;
    { a changed language asked about: False when cancelled }
    function ConfirmSave: Boolean;
    procedure RegisterCommands;
    { a command for each language beside Korean and English (tools.language.<code>): the ones there are now }
    procedure RefreshLanguageCommands;
    { the languages to choose from, under the title bar's button }
    { the list of the IDE's languages, the one in use checked; Show puts it at a point of the screen }
    function LanguageMenu: TPopupMenu;
    procedure ShowLanguageMenu(AX, AY: Integer);
    { what the search box, the list, the translation box and Save do }
    procedure SearchFor(const AText: string);
    procedure TypeTranslation(const AText: string);
    procedure ChooseRow(ARow: Integer);
    procedure Save;
    property Window: Vcl.WinForms.TWinForm read FWindow;
    property Texts: TLanguageTexts read FTexts;
    property Grid: TGrid read FGrid;
    property Shown: TArray<Integer> read FShown;
  end;

implementation

{$REGION 'uses'}
uses
  System.StrUtils, System.UITypes, System.Math, Vcl.Base.Dialogs, Vcl.Commands, Vcl.Themes, System.Json, System.Lang,
  Win32.UI.WindowsAndMessaging, IdeShell, IdeStrings, IdeMenus;
{$ENDREGION}

const
  ColumnKey = 0;
  ColumnKorean = 1;
  ColumnEnglish = 2;
  ColumnText = 3;
  ColumnProblem = 4;

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeLanguageEditorShell = class helper for TIdeLanguageEditor
    function Shell: TIdeShell; inline;
  end;

function TIdeLanguageEditorShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

function ProblemText(AProblems: TLanguageProblems): string;
const
  Texts: array[TLanguageProblem] of PResStringRec = (@SLanguageEditorPlaceholders, @SLanguageEditorLineBreaks,
    @SLanguageEditorSpaces, @SLanguageEditorAccessKey, @SLanguageEditorAccessKeyTwice, @SLanguageEditorUnknownKey,
    @SLanguageEditorTerms);
begin
  Result := '';
  for var Problem in AProblems do
    Result := Result + (if Result <> '' then ', ' else '') + SRes(Texts[Problem]);
end;

{ a text's problems, with the glossary's words }
function RowProblemText(const ARow: TLanguageRow): string;
begin
  Result := ProblemText(ARow.Problems) + (if ARow.Terms <> '' then ': ' + ARow.Terms else '');
end;

function ProblemNames(AProblems: TLanguageProblems): TJsonArray;
begin
  Result := TJsonArray.Create;
  for var Problem in AProblems do
    Result.Add(LanguageProblemNames[Problem]);
end;

{ a box's text as it is: Text would end with a line break that is not in it, and lose one that is }
function BoxText(ABox: TMemo): string;
begin
  Result := string.Join(sLineBreak, ABox.Lines.ToStringArray);
end;

procedure FillBoxText(ABox: TMemo; const AText: string);
begin
  ABox.Lines.BeginUpdate;
  try
    ABox.Lines.Clear;
    if AText <> '' then
      ABox.Lines.AddStrings(AText.Split([sLineBreak]));
  finally
    ABox.Lines.EndUpdate;
  end;
end;

{$REGION 'the window'}
constructor TIdeLanguageEditor.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create(nil);
  ShellForm := AShell;
  FObserver := RegisterLanguageObserver(ApplyLanguage);
end;

destructor TIdeLanguageEditor.Destroy;
begin
  UnregisterCommands(Self);
  UnregisterLanguageObserver(FObserver);
  FreeAndNil(FWindow);
  FreeAndNil(FTexts);
  inherited Destroy;
end;

procedure TIdeLanguageEditor.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);
  if (AOperation = opRemove) and (AComponent = FWindow) then
  begin
    FWindow := nil;
    FGrid := nil;
    FreeAndNil(FTexts);
    FShown := nil;
  end;
end;

procedure TIdeLanguageEditor.Show;
begin
  if Assigned(FWindow) then
  begin
    FWindow.Show;
    FWindow.BringToFront;
    Exit;
  end;

  BuildWindow;
  { the language to work on: the one the IDE shows, else the first of the user's own }
  var Chosen := CurrentLangCode;
  if (Chosen = 'ko') or (Chosen = 'en') then
    for var Info in IdeLanguages do
      if (Info.Code <> 'ko') and (Info.Code <> 'en') then
      begin
        Chosen := Info.Code;
        Break;
      end;
  OpenLanguage(Chosen);
  FWindow.Show;
end;

procedure TIdeLanguageEditor.BuildWindow;
const
  BoxNames: array[0..2] of string = ('KoreanText', 'EnglishText', 'TranslationText');

  function ComboOn(ALeft, AWidth: Integer; AChange: TNotifyEvent): TComboBox;
  begin
    Result := TComboBox.Create(FWindow);
    Result.Parent := FTop;
    Result.SetBounds(ALeft, 10, AWidth, 24);
    Result.OnChange := AChange;
  end;

  function ButtonOn(ABar: TPanel; AClick: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(FWindow);
    Result.Parent := ABar;
    Result.OnClick := AClick;
  end;

  procedure ColumnOf(AWidth: Integer);
  begin
    var Column := TGridColumn(FGrid.Columns.Add);
    Column.Width := AWidth;
    Column.ReadOnly := True;
  end;

begin
  FWindow := Shell.ModalDialog(PlainCaption(SRes(@SCmdToolsLanguageEditor)), dsView);
  FWindow.FreeNotification(Self);
  FWindow.OnClose := WindowClose;
  FWindow.OnCloseQuery := WindowCloseQuery;

  { the language, what is shown of it, how far it is }
  FTop := TPanel.Create(FWindow);
  FTop.Parent := FWindow;
  FTop.Align := alTop;
  FTop.Height := 44;
  FLanguageBox := ComboOn(16, 180, LanguageChange);
  FNewButton := ButtonOn(FTop, NewClick);
  FPartBox := ComboOn(320, 130, FilterChange);
  FFilterBox := ComboOn(458, 130, FilterChange);
  FSearch := TEdit.Create(FWindow);
  FSearch.Parent := FTop;
  FSearch.SetBounds(596, 10, 200, 24);
  FSearch.OnChange := FilterChange;
  FProgress := TLabel.Create(FWindow);
  FProgress.Parent := FTop;
  FProgress.SetBounds(808, 13, 270, 20);

  var Bar := Shell.DialogBar(FWindow);
  FImportButton := ButtonOn(Bar, ImportClick);
  FExportButton := ButtonOn(Bar, ExportClick);
  FSaveButton := ButtonOn(Bar, SaveClick);
  FApplyButton := ButtonOn(Bar, ApplyClick);

  { the text chosen: the originals and its translation side by side }
  FDetail := TPanel.Create(FWindow);
  FDetail.Parent := FWindow;
  FDetail.Align := alBottom;
  FDetail.Height := 170;
  FDetail.OnResize := DetailResize;
  for var I := 0 to High(FBoxes) do
  begin
    FNames[I] := TLabel.Create(FWindow);
    FNames[I].Parent := FDetail;
    FBoxes[I] := TMemo.Create(FWindow);
    FBoxes[I].Parent := FDetail;
    FBoxes[I].WordWrap := True;
    FBoxes[I].ScrollBars := ssVertical;
    FBoxes[I].ReadOnly := I < High(FBoxes);
    FNames[I].FocusControl := FBoxes[I];
    FBoxes[I].Name := BoxNames[I];
  end;
  FBoxes[High(FBoxes)].OnChange := TranslationChange;
  FProblem := TLabel.Create(FWindow);
  FProblem.Parent := FDetail;

  var Divider := TSplitter.Create(FWindow);
  Divider.Parent := FWindow;
  Divider.Align := alBottom;
  Divider.Top := FDetail.Top - 1;

  { thousands of rows: the grid asks for the ones it draws }
  FGrid := TGrid.Create(FWindow);
  FGrid.Parent := FWindow;
  FGrid.Align := alClient;
  FGrid.DataMode := gdmVirtual;
  FGrid.SelectionMode := smRow;
  FGrid.Options := [goColResize, goGridLines];
  ColumnOf(230);
  ColumnOf(220);
  ColumnOf(220);
  ColumnOf(220);
  ColumnOf(160);
  FGrid.Columns[ColumnText].ReadOnly := False;
  FGrid.Columns[ColumnText].EditTrigger := etDblClick;
  FGrid.OnResize := GridResize;
  FGrid.OnGetCellText := GridText;
  FGrid.OnSetCellText := GridSetText;
  FGrid.OnGetCellStyle := GridStyle;
  FGrid.OnSelectionChanged := GridSelect;

  ApplyLanguage;
  DetailResize(nil);
  GridResize(nil);
end;

{ the window's own texts, in the language of now }
procedure TIdeLanguageEditor.ApplyLanguage;

  procedure FillBox(ABox: TComboBox; const AItems: array of string);
  begin
    var Chosen := Max(ABox.ItemIndex, 0);
    ABox.Items.Clear;
    for var Item in AItems do
      ABox.Items.Add(Item);
    ABox.ItemIndex := Chosen;
  end;

  { the buttons from a place on, each as wide as its caption needs }
  procedure PlaceButton(AButton: TButton; const ACaption: string; var ALeft: Integer);
  begin
    AButton.Caption := ACaption;
    AButton.SetBounds(ALeft, 8, Max(84, AButton.PreferredWidth), 28);
    Inc(ALeft, AButton.Width + 8);
  end;

begin
  if FWindow = nil then
    Exit;

  FFilling := True;
  try
    FWindow.Caption := PlainCaption(SRes(@SCmdToolsLanguageEditor)).TrimRight(['.']);
    FillBox(FPartBox, [SRes(@SLanguageEditorAllParts), 'IDE', SRes(@SLanguageEditorMenus), SRes(@SLanguageEditorControls)]);
    FillBox(FFilterBox, [SRes(@SLanguageEditorAllTexts), SRes(@SLanguageEditorUntranslated), SRes(@SLanguageEditorProblems)]);
    FSearch.TextHint := SRes(@SLanguageEditorSearch);

    var Left := 204;
    PlaceButton(FNewButton, SRes(@SLanguageEditorNew), Left);
    var BoxLeft := Left + 8;
    for var Box in [TControl(FPartBox), FFilterBox, FSearch] do
    begin
      Box.Left := BoxLeft;
      Inc(BoxLeft, Round(Box.Width) + 8);
    end;
    FProgress.Left := BoxLeft + 4;

    Left := 16;
    PlaceButton(FImportButton, SRes(@SLanguageEditorImport), Left);
    PlaceButton(FExportButton, SRes(@SLanguageEditorExport), Left);
    { save and apply at the right end, where a dialog's buttons are }
    Left := 0;
    PlaceButton(FSaveButton, SRes(@SLanguageEditorSave), Left);
    PlaceButton(FApplyButton, SRes(@SLanguageEditorApply), Left);
    FApplyButton.Left := FWindow.ClientWidth - 16 - FApplyButton.Width;
    FSaveButton.Left := FApplyButton.Left - 8 - FSaveButton.Width;
    FApplyButton.Anchors := [Vcl.Base.Controls.akTop, Vcl.Base.Controls.akRight];
    FSaveButton.Anchors := [Vcl.Base.Controls.akTop, Vcl.Base.Controls.akRight];

    FNames[0].Caption := LanguageTitle('ko');
    FNames[1].Caption := LanguageTitle('en');
    FNames[2].Caption := SRes(@SLanguageEditorTranslation);
    FGrid.Columns[ColumnKey].Title := SRes(@SLanguageEditorKey);
    FGrid.Columns[ColumnKorean].Title := FNames[0].Caption;
    FGrid.Columns[ColumnEnglish].Title := FNames[1].Caption;
    FGrid.Columns[ColumnText].Title := FNames[2].Caption;
    FGrid.Columns[ColumnProblem].Title := SRes(@SLanguageEditorProblem);
  finally
    FFilling := False;
  end;
  ShowProgress;
  ShowRow;
  FGrid.Invalidate;
end;

procedure TIdeLanguageEditor.DetailResize(ASender: TObject);
begin
  var Wide := (Round(FDetail.ClientWidth) - 32 - 16) div 3;
  var High_ := Max(Round(FDetail.ClientHeight) - 32 - 28, 40);
  for var I := 0 to High(FBoxes) do
  begin
    FNames[I].SetBounds(12 + I * (Wide + 8), 8, Wide, 20);
    FBoxes[I].SetBounds(16 + I * (Wide + 8), 32, Wide, High_);
  end;
  FProblem.SetBounds(12, 32 + High_ + 6, 3 * Wide + 16, 20);
end;

{ the three texts share what the key and the problem leave }
procedure TIdeLanguageEditor.GridResize(ASender: TObject);
const
  ScrollBarWidth = 8;
begin
  var Wide := (Round(FGrid.ClientWidth) - Round(FGrid.Columns[ColumnKey].Width) - Round(FGrid.Columns[ColumnProblem].Width) -
    ScrollBarWidth) div 3;
  for var I := ColumnKorean to ColumnText do
    FGrid.Columns[I].Width := Max(Wide, 80);
end;

procedure TIdeLanguageEditor.FillLanguages;
begin
  FFilling := True;
  try
    FCodes := nil;
    FLanguageBox.Items.Clear;
    for var Info in IdeLanguages do
    begin
      FCodes := FCodes + [Info.Code];
      FLanguageBox.Items.Add(Format('%s (%s)', [Info.Title, Info.Code]));
      if Assigned(FTexts) and (Info.Code = FTexts.Code) then
        FLanguageBox.ItemIndex := High(FCodes);
    end;
  finally
    FFilling := False;
  end;
end;

procedure TIdeLanguageEditor.OpenLanguage(const ACode: string);
begin
  var Opened := TLanguageTexts.Create(ACode);
  FreeAndNil(FTexts);
  FTexts := Opened;
  FillLanguages;
  FillRows;
end;

procedure TIdeLanguageEditor.FillRows;
const
  Parts: array[0..3] of TLanguageParts = ([lpIde, lpMenus, lpControls], [lpIde], [lpMenus], [lpControls]);
begin
  if FTexts = nil then
    Exit;
  FGrid.EditorMode := False;
  { the text that was chosen stays chosen while it is still shown }
  var Before := CurrentRow;
  FShown := FTexts.Filter(TLanguageFilter(Max(FFilterBox.ItemIndex, 0)), Parts[Max(FPartBox.ItemIndex, 0)], FSearch.Text);
  FGrid.RowCount := Length(FShown);
  var Chosen := 0;
  for var I := 0 to High(FShown) do
    if FShown[I] = Before then
      Chosen := I;
  if Length(FShown) > 0 then
    FGrid.Row := Chosen;
  FGrid.Invalidate;
  ShowProgress;
  ShowRow;
end;

{ the chosen row's number in FTexts, -1 none }
function TIdeLanguageEditor.CurrentRow: Integer;
begin
  Result := -1;
  if Assigned(FTexts) and (FGrid.Row >= 0) and (FGrid.Row <= High(FShown)) then
    Result := FShown[FGrid.Row];
end;

procedure TIdeLanguageEditor.ShowProgress;
begin
  if (FTexts = nil) or (FWindow = nil) then
    Exit;
  var All := FTexts.Total;
  var Done := FTexts.Translated;
  FProgress.Caption := SRes(@SLanguageEditorProgress, [Done, All, if All > 0 then Done * 100 div All else 0,
    FTexts.ProblemCount]);
  FSaveButton.Enabled := FTexts.Modified;
end;

procedure TIdeLanguageEditor.ShowRow;
begin
  if FWindow = nil then
    Exit;
  FFilling := True;
  try
    var Chosen := CurrentRow;
    FDetailRow := Chosen;
    var Row := Default(TLanguageRow);
    if Chosen >= 0 then
      Row := FTexts[Chosen];
    FillBoxText(FBoxes[0], Row.Korean);
    FillBoxText(FBoxes[1], Row.English);
    { (not while it is typed in: the caret stays) }
    if BoxText(FBoxes[2]) <> Row.Text then
      FillBoxText(FBoxes[2], Row.Text);
    FBoxes[2].ReadOnly := Chosen < 0;
    FProblem.Caption := RowProblemText(Row);
    FProblem.TextColor := Theme('status.danger');
  finally
    FFilling := False;
  end;
end;

procedure TIdeLanguageEditor.LanguageChange(ASender: TObject);
begin
  if FFilling or (FLanguageBox.ItemIndex < 0) or (FCodes[FLanguageBox.ItemIndex] = FTexts.Code) then
    Exit;
  var Wanted := FCodes[FLanguageBox.ItemIndex];
  if ConfirmSave then
    OpenLanguage(Wanted)
  else
    FillLanguages;
end;

procedure TIdeLanguageEditor.FilterChange(ASender: TObject);
begin
  if not FFilling then
    FillRows;
end;

procedure TIdeLanguageEditor.TranslationChange(ASender: TObject);
begin
  if FFilling or (FDetailRow < 0) then
    Exit;
  FTexts.SetText(FTexts[FDetailRow].Key, BoxText(FBoxes[2]));
  FProblem.Caption := RowProblemText(FTexts[FDetailRow]);
  ShowProgress;
  FGrid.Invalidate;
end;

procedure TIdeLanguageEditor.GridText(ASender: TObject; ACol, ARow: Integer; var AText: string);
begin
  if (FTexts = nil) or (ARow < 0) or (ARow > High(FShown)) then
    Exit;
  var Row := FTexts[FShown[ARow]];
  case ACol of
    ColumnKey: AText := Row.Key;
    ColumnKorean: AText := OneLine(Row.Korean);
    ColumnEnglish: AText := OneLine(Row.English);
    ColumnText: AText := OneLine(Row.Text);
    ColumnProblem: AText := RowProblemText(Row);
  end;
end;

procedure TIdeLanguageEditor.GridSetText(ASender: TObject; ACol, ARow: Integer; const AText: string);
begin
  if (FTexts = nil) or (ACol <> ColumnText) or (ARow < 0) or (ARow > High(FShown)) then
    Exit;
  FTexts.SetText(FTexts[FShown[ARow]].Key, AText);
  ShowProgress;
  ShowRow;
end;

procedure TIdeLanguageEditor.GridStyle(ASender: TObject; ACol, ADataRow: Integer; var AStyle: TGridCellStyle);
begin
  if ACol = ColumnProblem then
  begin
    Include(AStyle.Flags, csfFontColor);
    AStyle.FontColor := Theme('status.danger');
  end;
end;

procedure TIdeLanguageEditor.GridSelect(ASender: TObject);
begin
  if not FFilling then
    ShowRow;
end;

procedure TIdeLanguageEditor.NewClick(ASender: TObject);
begin
  if not ConfirmSave then
    Exit;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SLanguageEditorNew)), dsSmall);
  try
    var CodeLabel := TLabel.Create(Dialog);
    CodeLabel.Parent := Dialog;
    CodeLabel.Caption := SRes(@SLanguageEditorCode);
    var CodeBox := TEdit.Create(Dialog);
    CodeBox.Parent := Dialog;
    var NameLabel := TLabel.Create(Dialog);
    NameLabel.Parent := Dialog;
    NameLabel.Caption := SRes(@SLanguageEditorName);
    var NameBox := TEdit.Create(Dialog);
    NameBox.Parent := Dialog;
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    Dialog.ActiveControl := CodeBox;
    while Dialog.ShowModal = mrOk do
      try
        CreateLanguage(CodeBox.Text, NameBox.Text);
        RefreshLanguageCommands;
        Shell.UpdateTitleBar;
        OpenLanguage(LanguageCodeOf(CodeBox.Text));
        Break;
      except
        on E: ELanguageText do
          ShowMessageBox(SRes(@SLanguageNotAdded, [Trim(CodeBox.Text)]), mkWarning, [mbnOk]);
      end;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeLanguageEditor.ImportClick(ASender: TObject);
begin
  var OpenDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    OpenDialog.Filter := 'Language (*.lang)|*.lang';
    if not OpenDialog.Execute(FWindow.Handle) then
      Exit;
    try
      var Taken := FTexts.ImportFrom(OpenDialog.FileName);
      FillRows;
      ShowMessageBox(SRes(@SLanguageEditorImported, [Taken.Taken, Taken.Problems]), mkInformation, [mbnOk]);
    except
      on E: Exception do
        ShowMessageBox(E.Message, mkError, [mbnOk]);
    end;
  finally
    OpenDialog.Free;
  end;
end;

procedure TIdeLanguageEditor.ExportClick(ASender: TObject);
begin
  var SaveDialog := Vcl.Base.Dialogs.TFileSaveDialog.Create(nil);
  try
    SaveDialog.DefaultExt := 'lang';
    SaveDialog.Filter := 'Language (*.lang)|*.lang';
    SaveDialog.FileName := FTexts.Code + '.lang';
    if SaveDialog.Execute(FWindow.Handle) then
      FTexts.ExportTo(SaveDialog.FileName);
  finally
    SaveDialog.Free;
  end;
end;

procedure TIdeLanguageEditor.SearchFor(const AText: string);
begin
  FSearch.Text := AText;
end;

procedure TIdeLanguageEditor.ChooseRow(ARow: Integer);
begin
  FGrid.Row := ARow;
  ShowRow;
end;

procedure TIdeLanguageEditor.TypeTranslation(const AText: string);
begin
  FillBoxText(FBoxes[High(FBoxes)], AText);
end;

procedure TIdeLanguageEditor.Save;
begin
  FGrid.EditorMode := False;
  FTexts.Save;
  ShowProgress;
end;

procedure TIdeLanguageEditor.SaveClick(ASender: TObject);
begin
  Save;
end;

procedure TIdeLanguageEditor.ApplyClick(ASender: TObject);
begin
  { the IDE reads the language's file: what is typed is saved first }
  Save;
  Shell.SetLanguage(FTexts.Code);
end;

function TIdeLanguageEditor.ConfirmSave: Boolean;
begin
  Result := True;
  if Assigned(FGrid) then
    FGrid.EditorMode := False;
  if (FTexts = nil) or not FTexts.Modified or Vcl.Base.Forms.Application.Unattended then
    Exit;
  case ShowMessageBox(SRes(@SAskSave, [FTexts.Title]), mkConfirmation, [mbnYes, mbnNo, mbnCancel]) of
    IDYES: FTexts.Save;
    IDNO: ;
  else
    Result := False;
  end;
end;

procedure TIdeLanguageEditor.WindowCloseQuery(ASender: TObject; var ACanClose: Boolean);
begin
  ACanClose := ConfirmSave;
end;

procedure TIdeLanguageEditor.WindowClose(ASender: TObject; var AAction: TCloseAction);
begin
  AAction := caFree;
end;
{$ENDREGION}

{$REGION 'the languages to choose'}
{ (made here, not in a loop: each its own language) }
function LanguageHandler(AEditor: TIdeLanguageEditor; const ACode: string): TProc;
begin
  Result := procedure begin AEditor.Shell.SetLanguage(ACode); end;
end;

procedure RegisterLanguageCommand(AEditor: TIdeLanguageEditor; const AId: string; const AInfo: TLanguageInfo);
begin
  var Title := AInfo.Title;
  var Choose := LanguageHandler(AEditor, AInfo.Code);
  RegisterCommand(AId, function: string begin Result := Title; end, procedure(ACall: TCommandCall) begin Choose(); end,
    'tools', '', '', '', AEditor);
end;

procedure TIdeLanguageEditor.RefreshLanguageCommands;
begin
  var Found: TArray<string> := nil;
  for var Info in IdeLanguages do
  begin
    { Korean and English have theirs in the menus' table }
    if (Info.Code = 'ko') or (Info.Code = 'en') then
      Continue;
    var Id := 'tools.language.' + Info.Code;
    RegisterLanguageCommand(Self, Id, Info);
    Found := Found + [Id];
  end;

  for var Id in FCommandIds do
    if not MatchStr(Id, Found) then
      UnregisterCommand(Id);
  FCommandIds := Found;
end;

procedure AddLanguageItem(AMenu: TPopupMenu; AEditor: TIdeLanguageEditor; const AInfo: TLanguageInfo);
begin
  var Choose := LanguageHandler(AEditor, AInfo.Code);
  AMenu.AddItem(AInfo.Title, procedure(ASender: TObject) begin Choose(); end).Checked := AInfo.Code = CurrentLangCode;
end;

function TIdeLanguageEditor.LanguageMenu: TPopupMenu;
begin
  FindComponent('LanguageMenu').Free;
  Result := TPopupMenu.Create(Self);
  Result.Name := 'LanguageMenu';
  for var Info in IdeLanguages do
    AddLanguageItem(Result, Self, Info);
end;

procedure TIdeLanguageEditor.ShowLanguageMenu(AX, AY: Integer);
begin
  LanguageMenu.Popup(AX, AY);
end;
{$ENDREGION}

{$REGION 'the open API'}
function RowDocument(const ARow: TLanguageRow): TJsonObject;
begin
  Result := JsonObjectOf(['key', ARow.Key, 'part', LanguagePartNames[ARow.Part], 'korean', ARow.Korean, 'english', ARow.English,
    'text', ARow.Text, 'problems', ProblemNames(ARow.Problems)]);
  if ARow.Terms <> '' then
    Result.S['terms'] := ARow.Terms;
end;

{ the language a call names: it has to be there (translation.create makes one) }
function LanguageOfCall(ACall: TCommandCall): TLanguageTexts;
begin
  var Code := LanguageCodeOf(ACall.ArgText('language'));
  for var Info in IdeLanguages do
    if Info.Code = Code then
      Exit(TLanguageTexts.Create(Code));
  raise ELanguageText.CreateFmt('no such language: %s', [ACall.ArgText('language')]);
end;

procedure TIdeLanguageEditor.RegisterCommands;
begin
  var Editor := Self;

  { a language changed by a call: the window, when it shows that one, takes the same texts (what is typed there and not
    saved stays) }
  var FollowInWindow := procedure(const AChanged: TLanguageTexts; const AKeys: TArray<string>)
    begin
      if (Editor.FTexts = nil) or (Editor.FTexts.Code <> AChanged.Code) then
        Exit;
      if not Editor.FTexts.Modified then
      begin
        Editor.OpenLanguage(AChanged.Code);
        Exit;
      end;
      for var Key in AKeys do
        if Editor.FTexts.IndexOf(Key) >= 0 then
          Editor.FTexts.SetText(Key, AChanged[AChanged.IndexOf(Key)].Text);
      Editor.FillRows;
    end;

  RegisterCommand('translation.languages', function: string begin Result := 'The IDE''s languages'; end,
    procedure(ACall: TCommandCall)
    begin
      var Languages := TJsonArray.Create;
      for var Info in IdeLanguages do
      begin
        var Texts := TLanguageTexts.Create(Info.Code);
        try
          Languages.Add(JsonObjectOf(['code', Info.Code, 'name', Info.Title, 'current', Info.Code = CurrentLangCode,
            'user', Info.IsUser, 'translated', Texts.Translated, 'total', Texts.Total, 'problems', Texts.ProblemCount]));
        finally
          Texts.Free;
        end;
      end;
      ACall.ResultDoc := JsonObjectOf(['languages', Languages, 'folder', LanguageFolder]);
    end, 'tools', '', '', '', Self);

  RegisterCommand('translation.create', function: string begin Result := 'Create a language of the IDE'; end,
    procedure(ACall: TCommandCall)
    begin
      CreateLanguage(ACall.ArgText('code'), ACall.ArgText('name'));
      Editor.RefreshLanguageCommands;
      Editor.Shell.UpdateTitleBar;
      if Assigned(Editor.FWindow) then
        Editor.FillLanguages;
      var Code := LanguageCodeOf(ACall.ArgText('code'));
      ACall.ResultDoc := JsonObjectOf(['code', Code, 'name', LanguageTitle(Code), 'file', LanguageFileOf(Code)]);
    end, 'tools', '', '', '', Self);

  RegisterCommand('translation.texts', function: string begin Result := 'A language''s texts'; end,
    procedure(ACall: TCommandCall)
    begin
      var Texts := LanguageOfCall(ACall);
      try
        var State := ACall.ArgText('state', 'untranslated');
        var Wanted := IndexStr(State, ['all', 'untranslated', 'problems']);
        if Wanted < 0 then
          raise ELanguageText.CreateFmt('state: all, untranslated or problems, not %s', [State]);
        var Parts: TLanguageParts := [lpIde, lpMenus, lpControls];
        if ACall.ArgText('part') <> '' then
        begin
          var Part := IndexStr(ACall.ArgText('part'), LanguagePartNames);
          if Part < 0 then
            raise ELanguageText.CreateFmt('part: ide, menus or controls, not %s', [ACall.ArgText('part')]);
          Parts := [TLanguagePart(Part)];
        end;

        var Found := Texts.Filter(TLanguageFilter(Wanted), Parts, ACall.ArgText('search'));
        var First := Max(ACall.ArgInt('offset'), 0);
        var Last := Min(First + Max(ACall.ArgInt('limit', 200), 0), Length(Found)) - 1;
        var Rows := TJsonArray.Create;
        for var I := First to Last do
          Rows.Add(RowDocument(Texts[Found[I]]));
        ACall.ResultDoc := JsonObjectOf(['language', Texts.Code, 'count', Length(Found), 'texts', Rows]);
      finally
        Texts.Free;
      end;
    end, 'tools', '', '', '', Self);

  RegisterCommand('translation.setTexts', function: string begin Result := 'Translate texts'; end,
    procedure(ACall: TCommandCall)
    begin
      { an object, or (from a command line) its JSON }
      var Given: TJsonObject := nil;
      var Parsed: TJsonObject := nil;
      if Assigned(ACall.Args) and (ACall.Args.Types['texts'] = jdtObject) then
        Given := ACall.Args.O['texts']
      else
      begin
        Parsed := ParseJsonObject(ACall.ArgText('texts'));
        Given := Parsed;
      end;
      try
        if Given = nil then
          raise ELanguageText.Create('texts: an object, {"key": "translation"}');
        var Texts := LanguageOfCall(ACall);
        try
          var Keys: TArray<string> := nil;
          var Unknown := TJsonArray.Create;
          var Problems := TJsonArray.Create;
          for var I := 0 to Given.Count - 1 do
          begin
            var Key := Given.Names[I];
            if Texts.IndexOf(Key) < 0 then
            begin
              Unknown.Add(Key);
              Continue;
            end;
            Texts.SetText(Key, Given.S[Key]);
            Keys := Keys + [Key];
          end;
          { (after all of them: two items of a menu that change places are no problem) }
          for var Key in Keys do
            if Texts[Texts.IndexOf(Key)].Problems <> [] then
              Problems.Add(RowDocument(Texts[Texts.IndexOf(Key)]));
          Texts.Save;
          FollowInWindow(Texts, Keys);
          ACall.ResultDoc := JsonObjectOf(['language', Texts.Code, 'set', Length(Keys), 'unknown', Unknown, 'problems', Problems,
            'translated', Texts.Translated, 'total', Texts.Total]);
        finally
          Texts.Free;
        end;
      finally
        Parsed.Free;
      end;
    end, 'tools', '', '', '', Self);

  RegisterCommand('translation.check', function: string begin Result := 'Check a language'; end,
    procedure(ACall: TCommandCall)
    begin
      var Texts := LanguageOfCall(ACall);
      try
        var Rows := TJsonArray.Create;
        for var RowNumber in Texts.Filter(lfProblems, [lpIde, lpMenus, lpControls], '') do
          Rows.Add(RowDocument(Texts[RowNumber]));
        ACall.ResultDoc := JsonObjectOf(['language', Texts.Code, 'translated', Texts.Translated, 'total', Texts.Total,
          'problems', Rows]);
      finally
        Texts.Free;
      end;
    end, 'tools', '', '', '', Self);

  RegisterCommand('translation.export', function: string begin Result := 'Export a language'; end,
    procedure(ACall: TCommandCall)
    begin
      if ACall.ArgText('path') = '' then
        raise ELanguageText.Create('path: the file to write');
      var Texts := LanguageOfCall(ACall);
      try
        Texts.ExportTo(ACall.ArgText('path'));
        ACall.ResultDoc := JsonObjectOf(['language', Texts.Code, 'path', ACall.ArgText('path'), 'texts', Texts.Translated]);
      finally
        Texts.Free;
      end;
    end, 'tools', '', '', '', Self);

  RegisterCommand('translation.import', function: string begin Result := 'Import into a language'; end,
    procedure(ACall: TCommandCall)
    begin
      var Texts := LanguageOfCall(ACall);
      try
        var Taken := Texts.ImportFrom(ACall.ArgText('path'));
        Texts.Save;
        var Keys: TArray<string> := nil;
        for var I := 0 to Texts.Count - 1 do
          Keys := Keys + [Texts[I].Key];
        FollowInWindow(Texts, Keys);
        ACall.ResultDoc := JsonObjectOf(['language', Texts.Code, 'taken', Taken.Taken, 'problems', Taken.Problems]);
      finally
        Texts.Free;
      end;
    end, 'tools', '', '', '', Self);

  RegisterCommand('translation.apply', function: string begin Result := 'Show the IDE in a language'; end,
    procedure(ACall: TCommandCall)
    begin
      var Code := LanguageCodeOf(ACall.ArgText('language'));
      for var Info in IdeLanguages do
        if Info.Code = Code then
        begin
          Editor.Shell.SetLanguage(Code);
          ACall.ResultDoc := JsonObjectOf(['language', CurrentLangCode]);
          Exit;
        end;
      raise ELanguageText.CreateFmt('no such language: %s', [ACall.ArgText('language')]);
    end, 'tools', '', '', '', Self);

  RefreshLanguageCommands;
end;
{$ENDREGION}

end.
