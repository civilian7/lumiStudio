unit IdeGlossary;

{ The terms' tab of the glossary window (IdePhrases): the words of the Korean screens (Insight.Terms) looked for, the
  project's own added, changed and taken out - one for a word of lumi's stands in its place - and the words that are not
  checked, in the project and for this user. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, Vcl.Base.Controls, Vcl.WinForms, Vcl.Edit, Vcl.ComboBox, Vcl.Buttons, Vcl.ListView, Vcl.Panel, Insight.Terms;
{$ENDREGION}

type
  TGlossaryRow = record
    Entry: TTermEntry;
    { a word not checked: its own, and whether it is the project's (else this user's) }
    IsIgnored, InProject: Boolean;
    Ignored: TTermIgnore;
  end;

  TGlossaryPage = class
  private
    FShell, FDialog: TWinForm;
    FSearch: TEdit;
    FKind: TComboBox;
    FList: TListView;
    FAdd, FEdit, FRemove: TButton;
    FRows: TArray<TGlossaryRow>;
    function ProjectFile: string;
    function OnIgnored: Boolean;
    function Chosen(out ARow: TGlossaryRow): Boolean;
    function LayerName(const ALayer: string): string;
    procedure SetVisible(AValue: Boolean);
    procedure ShowChosen;
    procedure Remove;
    function AskTerm(const ACaption: string; var AEntry: TTermEntry): Boolean;
    procedure AskIgnored;
  public
    { APage: the tab's sheet it fills }
    constructor Create(AShell, ADialog: TWinForm; ABar: TPanel; APage: TControl);
    procedure Fill;
    { the buttons' }
    procedure Add;
    procedure Edit;
    { what the dialogs end in, for the self-test too }
    procedure ChangeEntry(const AOld, ANew: TTermEntry);
    procedure ChangeIgnoredWord(const AWord, AWithin: string; AInProject, ARemove: Boolean);
    { 0 all, 1 the project's, 2 the words not checked }
    procedure ShowKind(AKind: Integer; const AWords: string);
    property Rows: TArray<TGlossaryRow> read FRows;
    property Search: TEdit read FSearch;
    property Visible: Boolean write SetVisible;
  end;

{ the row over a list in a tab: the search box, and the lists added to its right (one added later stands left of the
  ones before) }
function SearchRow(APage: TControl; out ASearch: TEdit): TPanel;
function RowCombo(ARow: TPanel): TComboBox;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.Math, Winapi.Windows, System.Hangul, System.Lang, Vcl.Base.Forms, Vcl.Base.Dialogs, Vcl.Labels,
  Vcl.CheckControls, IdeShell, IdeStrings, IdeMenus, IdeTermFix;
{$ENDREGION}

const
  Side = 16;

function WordsOf(const AText: string): TArray<string>;
begin
  Result := nil;
  for var Word in AText.Split([',']) do
    if Trim(Word) <> '' then
      Result := Result + [Trim(Word)];
end;

function TextOf(const AWords: TArray<string>): string;
begin
  Result := string.Join(', ', AWords);
end;

function SearchRow(APage: TControl; out ASearch: TEdit): TPanel;
begin
  Result := TPanel.Create(APage);
  Result.Parent := APage;
  Result.Height := 26;
  Result.Align := alTop;
  Result.AlignWithMargins := True;
  Result.Margins.SetBounds(0, 0, 0, 8);
  ASearch := TEdit.Create(APage);
  ASearch.Parent := Result;
  ASearch.Align := alClient;
  ASearch.TextHint := SRes(@SLanguageEditorSearch);
end;

function RowCombo(ARow: TPanel): TComboBox;
begin
  Result := TComboBox.Create(ARow);
  Result.Parent := ARow;
  Result.Style := csDropDownList;
  Result.Width := 160;
  Result.Align := alRight;
  Result.AlignWithMargins := True;
  Result.Margins.SetBounds(8, 0, 0, 0);
end;

constructor TGlossaryPage.Create(AShell, ADialog: TWinForm; ABar: TPanel; APage: TControl);

  function BarButton(const ACaption: string; ABefore: TButton; const AAction: TProc): TButton;
  begin
    Result := TButton.Create(FDialog);
    Result.Parent := ABar;
    Result.Caption := ACaption;
    Result.SetBounds(if ABefore = nil then Side else ABefore.Left + ABefore.Width + 8, 8, Max(84, Result.PreferredWidth), 28);
    Result.OnClick := ToolButtonHandler(AAction);
  end;

begin
  inherited Create;
  FShell := AShell;
  FDialog := ADialog;
  FKind := RowCombo(SearchRow(APage, FSearch));
  FKind.Items.Add(SRes(@SLanguageEditorAllTexts));
  FKind.Items.Add(SRes(@SPhraseProject));
  FKind.Items.Add(SRes(@SGlossaryIgnored));
  FKind.ItemIndex := 0;
  FList := TListView.Create(ADialog);
  FList.Parent := APage;
  FList.Align := alClient;
  FList.ViewStyle := lvsReport;
  FList.Columns.Add(SRes(@SGlossaryWord), 120);
  FList.Columns.Add(SRes(@SGlossaryEnglish), 180);
  FList.Columns.Add(SRes(@SGlossaryAvoid), 250);
  FList.Columns.Add(SRes(@SGlossaryNote), 370);
  FList.Columns.Add(SRes(@SGlossarySource), 100);
  FAdd := BarButton(SRes(@SRepositoryAdd), nil, procedure begin Add; end);
  FEdit := BarButton(SRes(@SRepositoryEdit), FAdd, procedure begin Edit; end);
  FRemove := BarButton(SRes(@SRepositoryRemove), FEdit, procedure begin Remove; end);

  FSearch.OnChange := ToolButtonHandler(procedure begin Fill; end);
  FKind.OnChange := ToolButtonHandler(procedure begin Fill; end);
  FList.OnSelect := ToolButtonHandler(procedure begin ShowChosen; end);
  FList.OnDblClick := ToolButtonHandler(procedure
    begin
      if FEdit.Enabled then
        Edit;
    end);
  Fill;
end;

procedure TGlossaryPage.SetVisible(AValue: Boolean);
begin
  FAdd.Visible := AValue;
  FEdit.Visible := AValue;
  FRemove.Visible := AValue;
end;

{ the glossary the project's words go to: the one it has (a folder above may hold it), else one of its own; '' no project }
function TGlossaryPage.ProjectFile: string;
begin
  var Folder := TIdeShell(FShell).FFolder;
  if Folder = '' then
    Exit('');
  var Glossary := GlossaryOf(Folder);
  Result := if Assigned(Glossary) then Glossary.FileName else IncludeTrailingPathDelimiter(Folder) + 'terms.ko.json';
end;

function TGlossaryPage.OnIgnored: Boolean;
begin
  Result := FKind.ItemIndex = 2;
end;

function TGlossaryPage.LayerName(const ALayer: string): string;
begin
  if ALayer = '' then
    Exit(SRes(@SPhraseProject));
  Result := ALayer;
  var Glossary := GlossaryIn(LayerFile(ALayer));
  if Assigned(Glossary) and (Glossary.Title <> '') and (CurrentLangCode = 'ko') then
    Result := Glossary.Title;
end;

function TGlossaryPage.Chosen(out ARow: TGlossaryRow): Boolean;
begin
  { a row's number as it was added: a header click sorts the rows }
  var Number := if FList.SelectedIndex >= 0 then Integer(NativeInt(Pointer(FList.Items[FList.SelectedIndex].Data))) else -1;
  Result := (Number >= 0) and (Number <= High(FRows));
  if Result then
    ARow := FRows[Number];
end;

procedure TGlossaryPage.ShowKind(AKind: Integer; const AWords: string);
begin
  FKind.ItemIndex := AKind;
  FSearch.Text := AWords;
  Fill;
end;

procedure TGlossaryPage.Fill;

  procedure AddIgnored(AGlossary: TGlossary; AInProject: Boolean);
  begin
    if AGlossary = nil then
      Exit;
    for var Item in AGlossary.Ignored do
    begin
      if (Trim(FSearch.Text) <> '') and not (Item.Word + ' ' + TextOf(Item.Within)).Contains(Trim(FSearch.Text)) then
        Continue;
      var Row := Default(TGlossaryRow);
      Row.IsIgnored := True;
      Row.InProject := AInProject;
      Row.Ignored := Item;
      FRows := FRows + [Row];
    end;
  end;

begin
  var Before: TGlossaryRow;
  var BeforeWord := if Chosen(Before) then Before.Entry.Use + Before.Ignored.Word else '';
  FRows := nil;
  var Folder := TIdeShell(FShell).FFolder;
  var Own := if Folder <> '' then GlossaryOf(Folder) else nil;
  if OnIgnored then
  begin
    AddIgnored(Own, True);
    AddIgnored(PersonalGlossary, False);
  end
  else
  begin
    var Glossary := if Assigned(Own) then Own else GlossaryIn(LayerFile('lumi'));
    if Assigned(Glossary) then
      for var Entry in (if Trim(FSearch.Text) = '' then Glossary.Entries else Glossary.Find(FSearch.Text)) do
      begin
        var Row := Default(TGlossaryRow);
        Row.Entry := Entry;
        if (Own = nil) and (Entry.Layer = '') then
          Row.Entry.Layer := 'lumi';
        if (FKind.ItemIndex = 0) or (Row.Entry.Layer = '') then
          FRows := FRows + [Row];
      end;
  end;

  { the project's word stays chosen after a change }
  var Choice := Min(0, High(FRows));
  FList.BeginUpdate;
  try
    FList.Items.Clear;
    for var I := 0 to High(FRows) do
    begin
      var Row := FRows[I];
      var Item := FList.Items.Add(if Row.IsIgnored then Row.Ignored.Word else Row.Entry.Use);
      Item.SubItems.Add(TextOf(Row.Entry.English));
      Item.SubItems.Add(TextOf(Row.Entry.Avoid));
      Item.SubItems.Add(if not Row.IsIgnored then Row.Entry.Note
        else if Row.Ignored.Within <> nil then SRes(@SGlossaryWithin) + ': ' + TextOf(Row.Ignored.Within) else '');
      Item.SubItems.Add(if not Row.IsIgnored then LayerName(Row.Entry.Layer)
        else if Row.InProject then SRes(@SPhraseProject) else SRes(@SGlossaryAllProjects));
      Item.Data := TObject(Pointer(NativeInt(I)));
      if Row.Entry.Use + Row.Ignored.Word = BeforeWord then
        Choice := I;
    end;
  finally
    FList.EndUpdate;
  end;
  for var I := 0 to FList.Items.Count - 1 do
    if NativeInt(Pointer(FList.Items[I].Data)) = Choice then
      FList.SelectedIndex := I;
  ShowChosen;
end;

procedure TGlossaryPage.ShowChosen;
begin
  var Row: TGlossaryRow;
  var Any := Chosen(Row);
  var HasProject := TIdeShell(FShell).FFolder <> '';
  FAdd.Enabled := HasProject or OnIgnored;
  FEdit.Enabled := Any and HasProject and not Row.IsIgnored;
  FRemove.Enabled := Any and (Row.IsIgnored or (HasProject and (Row.Entry.Layer = '')));
end;

procedure TGlossaryPage.ChangeEntry(const AOld, ANew: TTermEntry);
begin
  try
    ChangeTerm(ProjectFile, AOld, ANew);
  except
    on E: Exception do
      ShowMessageBox(E.Message, mkError);
  end;
  TermsChanged(TIdeShell(FShell));
  Fill;
end;

procedure TGlossaryPage.ChangeIgnoredWord(const AWord, AWithin: string; AInProject, ARemove: Boolean);
begin
  try
    ChangeIgnored(if AInProject then ProjectFile else PersonalGlossaryFile, AWord, AWithin, ARemove, AInProject);
  except
    on E: Exception do
      ShowMessageBox(E.Message, mkError);
  end;
  TermsChanged(TIdeShell(FShell));
  Fill;
end;

function TGlossaryPage.AskTerm(const ACaption: string; var AEntry: TTermEntry): Boolean;
begin
  var Shell := TIdeShell(FShell);
  var Dialog := autofree Shell.ModalDialog(PlainCaption(ACaption), dsMedium);
  var Boxes: TArray<TEdit> := nil;
  var AddBox := procedure(const AName, AText: string)
    begin
      var Name := TLabel.Create(Dialog);
      Name.Parent := Dialog;
      Name.Caption := AName;
      var Box := TEdit.Create(Dialog);
      Box.Parent := Dialog;
      Box.Text := AText;
      Boxes := Boxes + [Box];
    end;
  AddBox(SRes(@SGlossaryWord), AEntry.Use);
  AddBox(SRes(@SGlossaryWords, [SRes(@SGlossaryEnglish)]), TextOf(AEntry.English));
  AddBox(SRes(@SGlossaryWords, [SRes(@SGlossaryAlso)]), TextOf(AEntry.Also));
  AddBox(SRes(@SGlossaryWords, [SRes(@SGlossaryAvoid)]), TextOf(AEntry.Avoid));
  AddBox(SRes(@SGlossaryNote), AEntry.Note);
  Shell.DialogButtons(Dialog);
  Dialog.ClientHeight := ArrangeRows(Dialog, Side, Side, Dialog.ClientWidth - 2 * Side, 0, []) + Side + 44;
  Dialog.ActiveControl := Boxes[0];
  repeat
    if Dialog.ShowModal <> mrOk then
      Exit(False);
    AEntry.Use := Trim(Boxes[0].Text);
    AEntry.English := WordsOf(Boxes[1].Text);
    AEntry.Also := WordsOf(Boxes[2].Text);
    AEntry.Avoid := WordsOf(Boxes[3].Text);
    AEntry.Note := Trim(Boxes[4].Text);
    var AvoidsItself := IsListed(AEntry.Use, AEntry.Avoid);
    if AvoidsItself then
      ShowMessageBox(JosaBind(SRes(@SGlossaryAvoidsItself), ['word', AEntry.Use]), mkWarning);
    Result := (AEntry.Use <> '') and not AvoidsItself;
  until Result;
end;

procedure TGlossaryPage.AskIgnored;
begin
  var Shell := TIdeShell(FShell);
  var Dialog := autofree Shell.ModalDialog(SRes(@SGlossaryIgnored), dsSmall);
  var NameLabel := TLabel.Create(Dialog);
  NameLabel.Parent := Dialog;
  NameLabel.Caption := SRes(@SGlossaryIgnored);
  var WordBox := TEdit.Create(Dialog);
  WordBox.Parent := Dialog;
  var WithinLabel := TLabel.Create(Dialog);
  WithinLabel.Parent := Dialog;
  WithinLabel.Caption := SRes(@SGlossaryWithin);
  var WithinBox := TEdit.Create(Dialog);
  WithinBox.Parent := Dialog;
  var AllBox := TCheckBox.Create(Dialog);
  AllBox.Parent := Dialog;
  AllBox.Caption := SRes(@SGlossaryAllProjects);
  AllBox.Checked := Shell.FFolder = '';
  AllBox.Enabled := Shell.FFolder <> '';
  Shell.DialogButtons(Dialog);
  Shell.ArrangeDialog(Dialog, []);
  Dialog.ActiveControl := WordBox;
  if (Dialog.ShowModal = mrOk) and (Trim(WordBox.Text) <> '') then
    ChangeIgnoredWord(WordBox.Text, WithinBox.Text, not AllBox.Checked, False);
end;

procedure TGlossaryPage.Add;
begin
  if OnIgnored then
  begin
    AskIgnored;
    Exit;
  end;
  var Entry := Default(TTermEntry);
  if AskTerm(SRes(@SRepositoryAdd), Entry) then
    ChangeEntry(Default(TTermEntry), Entry);
end;

procedure TGlossaryPage.Edit;
begin
  var Row: TGlossaryRow;
  if not Chosen(Row) then
    Exit;
  var Entry := Row.Entry;
  { lumi's own stays: the project's stands in its place }
  if AskTerm(SRes(@SRepositoryEdit), Entry) then
    ChangeEntry(if Row.Entry.Layer = '' then Row.Entry else Default(TTermEntry), Entry);
end;

procedure TGlossaryPage.Remove;
begin
  var Row: TGlossaryRow;
  if not Chosen(Row) then
    Exit;
  var Place := FList.SelectedIndex;
  if Row.IsIgnored then
    ChangeIgnoredWord(Row.Ignored.Word, '', Row.InProject, True)
  else if ShowMessageBox(JosaBind(SRes(@SGlossaryRemoveAsk), ['word', Row.Entry.Use]), mkConfirmation, [mbnYes, mbnNo]) = IDYES then
    ChangeEntry(Row.Entry, Default(TTermEntry));

  { gone: the next one in its place (lumi's own of the same word may be there again: that one stays chosen) }
  var Now: TGlossaryRow;
  if Chosen(Now) and (Now.Entry.Use + Now.Ignored.Word <> Row.Entry.Use + Row.Ignored.Word) then
    FList.SelectedIndex := Min(Place, FList.Items.Count - 1);
end;

end.
