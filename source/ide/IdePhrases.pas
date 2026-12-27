unit IdePhrases;

{ Tools > Glossary and Tools > Phrase Dictionary, two tabs of one window. The terms are IdeGlossary's. The phrases: the sentences a program's screens share (Insight.Terms), found by a word, shown in the tone of
  the program and put in the editor - in a Pascal source as an expression, with the uses it needs. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, Vcl.WinForms, Vcl.Edit, Vcl.ComboBox, Vcl.Buttons, Vcl.ListView, Vcl.Panel, Vcl.TabControl, Insight.Terms, IdeGlossary;
{$ENDREGION}

type
  { the dialog, for the self-test too }
  TPhraseWindow = class
  private
    FShell: TWinForm;
    FAll, FShown: TArray<TPhrase>;
    FDomains: TArray<string>;
    FSearch, FCode: TEdit;
    FDomain, FTone: TComboBox;
    FList: TListView;
    FInsert, FCopy, FToProject: TButton;
    FTabs: TTabControl;
    FPage: TPanel;
    FTerms: TGlossaryPage;
    procedure ShowPage;
    function DomainName(const ADomain: string): string;
    function ChosenTone: string;
    function Chosen(out APhrase: TPhrase): Boolean;
    procedure Build;
    procedure Fill;
    procedure ShowChosen;
    procedure ToneToProject;
  public
    Dialog: TWinForm;
    constructor Create(AShell: TWinForm; AOnTerms: Boolean = False);
    destructor Destroy; override;
    procedure Search(const AWords: string);
    { the chosen phrase at the caret of the editor in front }
    procedure Insert;
    property Shown: TArray<TPhrase> read FShown;
    property Terms: TGlossaryPage read FTerms;
  end;

{ Tools > Phrase Dictionary; AOnTerms: Tools > Glossary }
procedure ShowPhrases(AShell: TWinForm; AOnTerms: Boolean = False);

implementation

{$REGION 'uses'}
uses
  System.Classes, System.Math, Vcl.Base.Controls, Vcl.Base.Forms, Vcl.Base.Dialogs, System.Lang,
  Vcl.Clipbrd, Vcl.TextEditor.Utils, IdeShell, IdeStrings, IdeMenus;
{$ENDREGION}

const
  Side = 16;
  TabsHeight = 30;
  Tones: array[0..2] of string = ('formal', 'friendly', 'brief');

constructor TPhraseWindow.Create(AShell: TWinForm; AOnTerms: Boolean);
begin
  inherited Create;
  FShell := AShell;
  Build;
  FTabs.TabIndex := if AOnTerms then 0 else 1;
  ShowPage;
end;

destructor TPhraseWindow.Destroy;
begin
  FTerms.Free;
  Dialog.Free;
  inherited Destroy;
end;

procedure TPhraseWindow.Build;

  function BarButton(ABar: TPanel; const ACaption: string; ALeft: Single; const AAction: TProc): TButton;
  begin
    Result := TButton.Create(Dialog);
    Result.Parent := ABar;
    Result.Caption := ACaption;
    Result.SetBounds(ALeft, 8, Max(84, Result.PreferredWidth), 28);
    if Assigned(AAction) then
      Result.OnClick := ToolButtonHandler(AAction);
  end;

begin
  var Shell := TIdeShell(FShell);
  var Glossary := if Shell.FFolder <> '' then GlossaryOf(Shell.FFolder) else nil;
  FAll := PhrasesFor(Glossary);
  Dialog := Shell.ModalDialog(SRes(@SDictionaryTitle), dsLarge);
  var Width := Dialog.ClientWidth - 2 * Side;
  FTabs := TTabControl.Create(Dialog);
  FTabs.Parent := Dialog;
  FTabs.SetBounds(Side, 8, Width, TabsHeight);
  FTabs.Tabs.Add(SRes(@SGlossaryWord));
  FTabs.Tabs.Add(SRes(@SPhraseText));
  FPage := TPanel.Create(Dialog);
  FPage.Parent := Dialog;
  FPage.SetBounds(0, 8 + TabsHeight, Dialog.ClientWidth, Dialog.ClientHeight - 44 - 8 - TabsHeight);

  FSearch := TEdit.Create(Dialog);
  FSearch.Parent := FPage;
  FSearch.TextHint := SRes(@SLanguageEditorSearch);
  FSearch.SetBounds(Side, Side, Width - 2 * 158, 26);
  FDomain := TComboBox.Create(Dialog);
  FDomain.Parent := FPage;
  FDomain.Style := csDropDownList;
  FDomain.SetBounds(Dialog.ClientWidth - Side - 150 - 158, Side, 150, 26);
  FTone := TComboBox.Create(Dialog);
  FTone.Parent := FPage;
  FTone.Style := csDropDownList;
  FTone.SetBounds(Dialog.ClientWidth - Side - 150, Side, 150, 26);

  { the domains there are phrases of; the project's own first }
  FDomain.Items.Add(SRes(@SLanguageEditorAllTexts));
  FDomains := ['*'];
  for var Phrase in FAll do
    if not IsListed(Phrase.Domain, FDomains) then
    begin
      FDomains := FDomains + [Phrase.Domain];
      FDomain.Items.Add(DomainName(Phrase.Domain));
    end;
  FDomain.ItemIndex := 0;
  FTone.Items.Add(SRes(@SPhraseFormal));
  FTone.Items.Add(SRes(@SPhraseFriendly));
  FTone.Items.Add(SRes(@SPhraseBrief));
  FTone.ItemIndex := 0;
  for var I := 0 to High(Tones) do
    if Assigned(Glossary) and SameText(Glossary.Tone, Tones[I]) then
      FTone.ItemIndex := I;

  var Bar := Shell.DialogBar(Dialog);
  FInsert := BarButton(Bar, SRes(@SPhraseInsert), Side, nil);
  FInsert.ModalResult := mrOk;
  FInsert.Default := True;
  FCopy := BarButton(Bar, SRes(@SAboutCopy), FInsert.Left + FInsert.Width + 8, procedure
    begin
      var Phrase: TPhrase;
      if Chosen(Phrase) then
        Vcl.Clipbrd.Clipboard.AsText := Phrase.Text(ChosenTone);
    end);
  FToProject := BarButton(Bar, SRes(@SPhraseSetTone), FCopy.Left + FCopy.Width + 8, procedure begin ToneToProject; end);
  var Close := BarButton(Bar, SRes(@SDialogClose), 0, nil);
  Close.Left := Dialog.ClientWidth - Side - Close.Width;
  Close.ModalResult := mrCancel;
  Close.Cancel := True;

  { what is put in a source, below the list }
  FCode := TEdit.Create(Dialog);
  FCode.Parent := FPage;
  FCode.ReadOnly := True;
  FCode.SetBounds(Side, FPage.Height - Side - 26, Width, 26);
  FList := TListView.Create(Dialog);
  FList.Parent := FPage;
  FList.ViewStyle := lvsReport;
  FList.Columns.Add(SRes(@SPhraseText), 400);
  FList.Columns.Add(SRes(@SPhraseUsage), 180);
  FList.Columns.Add(SRes(@SPhraseDomain), 90);
  FList.SetBounds(Side, Side + 26 + 8, Width, FCode.Top - 8 - (Side + 26 + 8));

  FSearch.OnChange := ToolButtonHandler(procedure begin Fill; end);
  FDomain.OnChange := ToolButtonHandler(procedure begin Fill; end);
  FTone.OnChange := ToolButtonHandler(procedure begin Fill; end);
  FList.OnSelect := ToolButtonHandler(procedure begin ShowChosen; end);
  FList.OnDblClick := ToolButtonHandler(procedure
    begin
      if FInsert.Enabled then
        Dialog.ModalResult := mrOk;
    end);
  Fill;
  FTerms := TGlossaryPage.Create(Shell, Dialog, Bar, FPage.BoundsRect);
  FTabs.OnChange := ToolButtonHandler(procedure begin ShowPage; end);
end;

procedure TPhraseWindow.ShowPage;
begin
  var OnTerms := FTabs.TabIndex = 0;
  FPage.Visible := not OnTerms;
  FInsert.Visible := not OnTerms;
  FCopy.Visible := not OnTerms;
  FToProject.Visible := not OnTerms;
  { Enter puts a phrase in the source: not from the terms }
  FInsert.Default := not OnTerms;
  FTerms.Visible := OnTerms;
  Dialog.ActiveControl := if OnTerms then FTerms.Search else FSearch;
end;

function TPhraseWindow.DomainName(const ADomain: string): string;
begin
  Result := if ADomain = '' then SRes(@SPhraseProject) else ADomain;
  if ADomain = '' then
    Exit;
  var Glossary := GlossaryIn(LayerFile(ADomain));
  if Assigned(Glossary) and (Glossary.Title <> '') and (CurrentLangCode = 'ko') then
    Result := Glossary.Title;
end;

function TPhraseWindow.ChosenTone: string;
begin
  Result := Tones[Max(FTone.ItemIndex, 0)];
end;

function TPhraseWindow.Chosen(out APhrase: TPhrase): Boolean;
begin
  { a row's number as it was added: a header click sorts the rows }
  var Number := if FList.SelectedIndex >= 0 then Integer(NativeInt(Pointer(FList.Items[FList.SelectedIndex].Data))) else -1;
  Result := (Number >= 0) and (Number <= High(FShown));
  if Result then
    APhrase := FShown[Number];
end;

procedure TPhraseWindow.Search(const AWords: string);
begin
  FSearch.Text := AWords;
  Fill;
end;

procedure TPhraseWindow.Fill;
begin
  var Before: TPhrase;
  var BeforeId := if Chosen(Before) then Before.Id else '';
  FShown := nil;
  for var Phrase in FindPhrases(FAll, FSearch.Text) do
    if (FDomain.ItemIndex <= 0) or SameText(Phrase.Domain, FDomains[FDomain.ItemIndex]) then
      FShown := FShown + [Phrase];
  var Choice := Min(0, High(FShown));
  FList.BeginUpdate;
  try
    FList.Items.Clear;
    for var I := 0 to High(FShown) do
    begin
      var Row := FList.Items.Add(FShown[I].Text(ChosenTone));
      Row.SubItems.Add(FShown[I].Usage);
      Row.SubItems.Add(DomainName(FShown[I].Domain));
      Row.Data := TObject(Pointer(NativeInt(I)));
      if FShown[I].Id = BeforeId then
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

procedure TPhraseWindow.ShowChosen;
begin
  var Shell := TIdeShell(FShell);
  var Phrase: TPhrase;
  var Any := Chosen(Phrase);
  var Binds: Boolean;
  FCode.Text := if Any then PhraseCode(Phrase.Text(ChosenTone), Binds) else '';
  FInsert.Enabled := Any and Assigned(Shell.ActiveEditor);
  FCopy.Enabled := Any;
  var Glossary := if Shell.FFolder <> '' then GlossaryOf(Shell.FFolder) else nil;
  FToProject.Enabled := (Shell.FFolder <> '') and
    not SameText(ChosenTone, if Assigned(Glossary) then Glossary.Tone else 'formal');
end;

procedure TPhraseWindow.ToneToProject;
begin
  var Shell := TIdeShell(FShell);
  var Glossary := GlossaryOf(Shell.FFolder);
  try
    SetTone(if Assigned(Glossary) then Glossary.FileName else IncludeTrailingPathDelimiter(Shell.FFolder) + 'terms.ko.json',
      ChosenTone);
  except
    on E: Exception do
      Vcl.Base.Dialogs.ShowMessageBox(E.Message, mkError);
  end;
  ShowChosen;
end;

procedure TPhraseWindow.Insert;
begin
  var Shell := TIdeShell(FShell);
  var Editor := Shell.ActiveEditor;
  var Phrase: TPhrase;
  if not Assigned(Editor) or not Chosen(Phrase) then
    Exit;
  var Text := Phrase.Text(ChosenTone);
  if Editor.SelectionAvailable then
    Editor.SelectedText := '';
  var Caret := Editor.TextPosition;
  var Binds := False;
  if HighlighterFor(Shell.Tabs.ActivePage.Hint) = HighlighterFor('Unit1.pas') then
  begin
    { inside a string that is there: the text alone }
    var Quotes := 0;
    if Caret.Line < Editor.Lines.Count then
      for var Letter in Copy(Editor.Lines[Caret.Line], 1, Caret.Char - 1) do
        if Letter = '''' then
          Inc(Quotes);
    Text := if Odd(Quotes) then Text.Replace('''', '''''') else PhraseCode(Text, Binds);
  end;
  InsertText(Editor, Caret, Text);
  Editor.TextPosition := GetPosition(Caret.Char + Length(Text), Caret.Line);
  if Binds then
    Shell.AddUsesUnit(Editor, 'System.Hangul');
end;

procedure ShowPhrases(AShell: TWinForm; AOnTerms: Boolean);
begin
  var Window := TPhraseWindow.Create(AShell, AOnTerms);
  try
    if Window.Dialog.ShowModal = mrOk then
      Window.Insert;
  finally
    Window.Free;
  end;
end;

end.
