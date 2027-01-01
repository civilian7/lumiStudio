unit IdeRepository;

{ The object repository's windows (Delphi's): Tools > Repository - the forms File > New > Other offers, the user's own
  added, edited and deleted; Tools > Template Libraries - the folders more of them come from; and what is asked when a
  form is put in (Project > Add to Repository).

  An item is a folder with a form, its unit and an item.json: "title" (none: the folder's name) and "description", text or
  one per language (an object of "ko", "en"); "texts", an object of "name": such a text, put in for $(name) in the form
  and the unit when the item is used. The user's
  are in the settings folder's repository\, the libraries' in the folders registered, the IDE's own in data\repository
  beside it. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, Vcl.WinForms;
{$ENDREGION}

type
  TRepositoryItem = record
    { its folder's name: what it is called by (wizard.run's repository:<Name>) }
    Name: string;
    Folder: string;
    Title: string;
    Description: string;
    { a new one's name without its number: item.json's "name", or the one its form has }
    FormPrefix: string;
    { its place where the items are listed for making a dialog, the lowest first: item.json's "order" }
    Order: Integer;
    { in the user's repository: to edit and delete }
    Own: Boolean;
  end;

{ the item in AFolder; False when it has no form }
function ReadRepositoryItem(const AFolder: string; out AItem: TRepositoryItem): Boolean;
{ AItem's description into its folder }
procedure WriteRepositoryItem(const AItem: TRepositoryItem);
{ AText with the item's texts put in, in the IDE's language }
function RepositoryItemText(const AFolder, AText: string): string;
{ all there are: the user's, the libraries', the IDE's }
function AllRepositoryItems(AShell: Vcl.WinForms.TWinForm): TArray<TRepositoryItem>;
{ Tools > Repository }
procedure ShowRepository(AShell: Vcl.WinForms.TWinForm);
{ Tools > Template Libraries }
procedure ShowTemplateLibraries(AShell: Vcl.WinForms.TWinForm);
{ a form put in the user's repository, its name and details asked first: the item's name ('' none) }
function AskAddToRepository(AShell: Vcl.WinForms.TWinForm; const AFormFile: string): string;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.IOUtils, System.Json, System.Lang, System.Math, System.UITypes, Winapi.Windows, Vcl.Base.Controls,
  Vcl.Base.Forms, Vcl.Base.Dialogs, Vcl.Labels, Vcl.Edit, Vcl.Buttons, Vcl.Panel, Vcl.Bar, Vcl.ListView, IdeShell,
  IdeStrings, IdeFiles, IdeMenus, IdeNewProject, IdeComponentWizards;
{$ENDREGION}

const
  { the order of an item that gives none: after the IDE's }
  LAST_ORDER = 1000;
  InfoName = 'item.json';
  Side = 16;

{ the folder's item.json (nil none, or not readable) }
function ItemInfo(const AFolder: string): TJsonObject;
begin
  var InfoFile := TPath.Combine(AFolder, InfoName);
  Result := if FileExists(InfoFile) then ParseJsonObject(TFile.ReadAllText(InfoFile, TEncoding.UTF8)) else nil;
end;

function ReadRepositoryItem(const AFolder: string; out AItem: TRepositoryItem): Boolean;
begin
  AItem := Default(TRepositoryItem);
  Result := Length(TDirectory.GetFiles(AFolder, '*.form')) > 0;
  if not Result then
    Exit;

  AItem.Folder := ExcludeTrailingPathDelimiter(AFolder);
  AItem.Name := ExtractFileName(AItem.Folder);
  AItem.Title := AItem.Name;
  AItem.Order := LAST_ORDER;
  AItem.FormPrefix := NameInFormFile(TDirectory.GetFiles(AFolder, '*.form')[0]).TrimRight(['0', '1', '2', '3', '4', '5', '6',
    '7', '8', '9']);
  if AItem.FormPrefix = '' then
    AItem.FormPrefix := 'Form';
  var Info := ItemInfo(AFolder);
  if Info = nil then
    Exit;
  try
    AItem.Description := LocalText(Info, 'description');
    if Info.Contains('order') then
      AItem.Order := Info.I['order'];
    if IsValidIdent(Info.S['name']) then
      AItem.FormPrefix := Info.S['name'];
    var Title := LocalText(Info, 'title');
    if Title <> '' then
      AItem.Title := Title;
  finally
    Info.Free;
  end;
end;

procedure WriteRepositoryItem(const AItem: TRepositoryItem);
begin
  { what else the file says stays: the title, the texts of several languages }
  var Info := ItemInfo(AItem.Folder);
  if Info = nil then
    Info := TJsonObject.Create;
  try
    if LocalText(Info, 'description') <> AItem.Description then
      Info.S['description'] := AItem.Description;
    WriteJsonFile(TPath.Combine(AItem.Folder, InfoName), Info);
  finally
    Info.Free;
  end;
end;

function RepositoryItemText(const AFolder, AText: string): string;
begin
  Result := AText;
  var Info := ItemInfo(AFolder);
  if Info = nil then
    Exit;
  try
    if Info.Types['texts'] <> jdtObject then
      Exit;
    var Texts := Info.O['texts'];
    for var I := 0 to Texts.Count - 1 do
      Result := Result.Replace('$(' + Texts.Names[I] + ')', LocalText(Texts, Texts.Names[I]));
  finally
    Info.Free;
  end;
end;

function AllRepositoryItems(AShell: Vcl.WinForms.TWinForm): TArray<TRepositoryItem>;
begin
  Result := nil;
  var Shell := TIdeShell(AShell);
  for var Name in Shell.RepositoryItems do
  begin
    var Item: TRepositoryItem;
    var Folder := Shell.RepositoryItemFolder(Name);
    if not ReadRepositoryItem(Folder, Item) then
      Continue;
    Item.Own := SameText(ExtractFileDir(Item.Folder), ExcludeTrailingPathDelimiter(Shell.RepositoryFolder));
    Result := Result + [Item];
  end;
end;

{ where an item is from, as the list says it }
function ItemPlace(AShell: TIdeShell; const AItem: TRepositoryItem): string;
begin
  var Folder := ExtractFileDir(AItem.Folder);
  Result := if AItem.Own then SRes(@SRepositoryOwn)
    else if SameText(Folder, ExcludeTrailingPathDelimiter(AShell.ShippedRepository)) then SRes(@SRepositoryShipped)
    else Folder;
end;

{ a folder's name }
function IsItemName(const AName: string): Boolean;
begin
  Result := (AName <> '') and not AName.EndsWith('.') and
    (AName.IndexOfAny(['\', '/', ':', '*', '?', '"', '<', '>', '|']) < 0);
end;

{ the item's name (ANewName the one suggested) and description asked until the name is one it can have. AReplace: another
  item's name may be taken, when the user says so }
function EditItem(AShell: TIdeShell; const ACaption: string; var AItem: TRepositoryItem; var ANewName: string;
  AReplace: Boolean = False): Boolean;
begin
  Result := False;
  var Dialog := AShell.ModalDialog(ACaption, dsSmall);
  try
    var Boxes: TArray<TEdit> := nil;
    var Captions: TArray<string> := [SRes(@SRepositoryName), SRes(@SRepositoryDescription)];
    var Values: TArray<string> := [ANewName, AItem.Description];
    for var I := 0 to High(Captions) do
    begin
      var Caption := TLabel.Create(Dialog);
      Caption.Parent := Dialog;
      Caption.Caption := Captions[I];
      var Box := TEdit.Create(Dialog);
      Box.Parent := Dialog;
      Box.Text := Values[I];
      Caption.FocusControl := Box;
      Boxes := Boxes + [Box];
    end;
    AShell.DialogButtons(Dialog);
    AShell.ArrangeDialog(Dialog, []);
    Dialog.ActiveControl := Boxes[0];
    while Dialog.ShowModal = mrOk do
    begin
      var Name := Trim(Boxes[0].Text);
      if not IsItemName(Name) then
        Vcl.Base.Dialogs.ShowMessageBox(SRes(@SRepositoryNameInvalid, [Name]), mkError)
      else if not SameText(Name, AItem.Name) and IsListed(Name, AShell.RepositoryItems) and not (AReplace and
        (ShowMessageBox(SRes(@SRepositoryReplace, [Name]), mkConfirmation, [mbnYes, mbnNo]) = IDYES)) then
      begin
        if not AReplace then
          Vcl.Base.Dialogs.ShowMessageBox(SRes(@SRepositoryNameUsed, [Name]), mkError);
      end
      else
      begin
        ANewName := Name;
        AItem.Description := Trim(Boxes[1].Text);
        Exit(True);
      end;
    end;
  finally
    Dialog.Free;
  end;
end;

function AskAddToRepository(AShell: Vcl.WinForms.TWinForm; const AFormFile: string): string;
begin
  Result := '';
  var Shell := TIdeShell(AShell);
  if not FileExists(ChangeFileExt(AFormFile, '.pas')) then
  begin
    Vcl.Base.Dialogs.ShowMessageBox(SRes(@SRepositoryNoUnit, [ExtractFileName(AFormFile)]), mkError);
    Exit;
  end;
  var Item := Default(TRepositoryItem);
  var Name := ChangeFileExt(ExtractFileName(AFormFile), '');
  if not EditItem(Shell, DialogCaption(SRes(@SCmdProjectAddToRepository)), Item, Name, True) or
    not Shell.AddToRepository(AFormFile, Name) then
    Exit;
  Item.Name := Name;
  Item.Folder := TPath.Combine(Shell.RepositoryFolder, Name);
  { no description given: the replaced item's stays }
  var Added: TRepositoryItem;
  if (Item.Description = '') and ReadRepositoryItem(Item.Folder, Added) then
    Item.Description := Added.Description;
  WriteRepositoryItem(Item);
  Result := Item.Name;
end;

function BarButton(ADialog: Vcl.WinForms.TWinForm; ABar: TPanel; const ACaption: string; ALeft: Integer): TButton;
begin
  Result := TButton.Create(ADialog);
  Result.Parent := ABar;
  Result.Caption := ACaption;
  Result.SetBounds(ALeft, 8, Max(84, Result.PreferredWidth), 28);
end;

procedure CloseButton(ADialog: Vcl.WinForms.TWinForm; ABar: TPanel);
begin
  var Close := BarButton(ADialog, ABar, SRes(@SDialogClose), 0);
  Close.Left := ADialog.ClientWidth - 12 - Close.Width;
  Close.ModalResult := mrOk;
  Close.Default := True;
  Close.Cancel := True;
end;

{ a row's number as it was added (a header click sorts the rows): the chosen one's, -1 none }
function ChosenNumber(AList: TListView): Integer;
begin
  Result := if AList.SelectedIndex >= 0 then Integer(NativeInt(Pointer(AList.Items[AList.SelectedIndex].Data))) else -1;
end;

procedure ChooseNumber(AList: TListView; ANumber: Integer);
begin
  for var I := 0 to AList.Items.Count - 1 do
    if NativeInt(Pointer(AList.Items[I].Data)) = ANumber then
      AList.SelectedIndex := I;
end;

procedure ShowRepository(AShell: Vcl.WinForms.TWinForm);
begin
  var Shell := TIdeShell(AShell);
  var Items: TArray<TRepositoryItem> := nil;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdToolsRepository)), dsLarge);
  try
    var Bar := Shell.DialogBar(Dialog);
    var List := TListView.Create(Dialog);
    List.Parent := Dialog;
    List.ViewStyle := lvsReport;
    List.Columns.Add(SRes(@SImportColumnName), 170);
    List.Columns.Add(SRes(@SAssocColumnDescription), 380);
    List.Columns.Add(SRes(@SRepositoryPlace), 110);
    List.SetBounds(Side, Side, Dialog.ClientWidth - 2 * Side, Dialog.ClientHeight - 44 - 2 * Side);
    var Add := BarButton(Dialog, Bar, SRes(@SRepositoryAdd), Side);
    var Edit := BarButton(Dialog, Bar, SRes(@SRepositoryEdit), Round(Add.Left + Add.Width) + 8);
    var Remove := BarButton(Dialog, Bar, SRes(@SRepositoryRemove), Round(Edit.Left + Edit.Width) + 8);
    CloseButton(Dialog, Bar);

    { the user's own item chosen (-1 none, or not the user's) }
    var OwnRow := function: Integer
      begin
        Result := ChosenNumber(List);
        if (Result > High(Items)) or ((Result >= 0) and not Items[Result].Own) then
          Result := -1;
      end;
    var ShowRow := procedure
      begin
        Edit.Enabled := OwnRow() >= 0;
        Remove.Enabled := OwnRow() >= 0;
      end;
    var Fill := procedure(const AName: string)
      begin
        Items := AllRepositoryItems(Shell);
        var Chosen := Min(0, High(Items));
        List.BeginUpdate;
        try
          List.Items.Clear;
          for var I := 0 to High(Items) do
          begin
            var Row := List.Items.Add(Items[I].Title);
            Row.SubItems.Add(Items[I].Description);
            Row.SubItems.Add(ItemPlace(Shell, Items[I]));
            Row.Data := TObject(Pointer(NativeInt(I)));
            if SameText(Items[I].Name, AName) then
              Chosen := I;
          end;
        finally
          List.EndUpdate;
        end;
        ChooseNumber(List, Chosen);
        ShowRow();
      end;

    List.OnSelect := ToolButtonHandler(ShowRow);
    Add.OnClick := ToolButtonHandler(procedure
      begin
        var FormFile := PickFile(Dialog, SRes(@SRepositoryFormFiles) + ' (*.form)|*.form', False, Shell.FFolder);
        if FormFile = '' then
          Exit;
        var Name := AskAddToRepository(Shell, FormFile);
        if Name <> '' then
          Fill(Name);
      end);
    Edit.OnClick := ToolButtonHandler(procedure
      begin
        if OwnRow() < 0 then
          Exit;
        var Item := Items[OwnRow()];
        var Name := Item.Name;
        if not EditItem(Shell, DialogCaption(SRes(@SRepositoryEdit)), Item, Name) then
          Exit;
        Shell.ApplyRepositoryChanges([Item.Name], [Name]);
        Item.Folder := TPath.Combine(Shell.RepositoryFolder, Name);
        WriteRepositoryItem(Item);
        Fill(Name);
      end);
    Remove.OnClick := ToolButtonHandler(procedure
      begin
        if OwnRow() < 0 then
          Exit;
        var Name := Items[OwnRow()].Name;
        if ShowMessageBox(SRes(@SRepositoryAskDelete, [Name]), mkConfirmation, [mbnYes, mbnNo]) <> IDYES then
          Exit;
        var Place := List.SelectedIndex;
        Shell.ApplyRepositoryChanges([Name], ['']);
        Fill('');
        List.SelectedIndex := Min(Place, List.Items.Count - 1);
      end);
    Fill('');
    Dialog.ActiveControl := List;
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure ShowTemplateLibraries(AShell: Vcl.WinForms.TWinForm);
begin
  var Shell := TIdeShell(AShell);
  var Folders := Copy(Shell.TemplateLibraries);
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdToolsTemplateLibraries)), dsMedium);
  try
    var Tools := NewListTools(Dialog);
    var List := TListView.Create(Dialog);
    List.Parent := Dialog;
    List.ViewStyle := lvsReport;
    List.Columns.Add(SRes(@SLibraryName), 130);
    List.Columns.Add(SRes(@SLibraryForms), 80);
    List.Columns.Add(SRes(@SInfoFolder), 300);
    var AddRow := procedure(ANumber: Integer; const AName, AFolder: string)
      begin
        var Count := 0;
        if DirectoryExists(AFolder) then
          for var Folder in TDirectory.GetDirectories(AFolder) do
            Inc(Count, Ord(Length(TDirectory.GetFiles(Folder, '*.form')) > 0));
        var Row := List.Items.Add(AName);
        { (the user's own folder is made with its first item) }
        Row.SubItems.Add(if DirectoryExists(AFolder) or SameText(AFolder, Shell.RepositoryFolder) then IntToStr(Count)
          else SRes(@SLibraryMissing));
        Row.SubItems.Add(AFolder);
        Row.Data := TObject(Pointer(NativeInt(ANumber)));
      end;
    var Remove: TToolItem := nil;
    { the first row is the user's repository, the last the IDE's items }
    var ShowRow := procedure
      begin
        Remove.Enabled := (ChosenNumber(List) > 0) and (ChosenNumber(List) <= Length(Folders));
        Tools.Invalidate;
      end;
    var Fill := procedure(ARow: Integer)
      begin
        List.Items.Clear;
        AddRow(0, SRes(@SRepositoryOwn), Shell.RepositoryFolder);
        for var I := 0 to High(Folders) do
          AddRow(I + 1, ExtractFileName(ExcludeTrailingPathDelimiter(Folders[I])), Folders[I]);
        AddRow(Length(Folders) + 1, SRes(@SRepositoryShipped), Shell.ShippedRepository);
        ChooseNumber(List, ARow);
        ShowRow();
      end;
    List.OnSelect := ToolButtonHandler(ShowRow);
    AddListTool(Tools, 'add', SRes(@SLibraryAdd), procedure
      begin
        var Folder := PickFolder(Dialog, '');
        if (Folder = '') or IsListed(Folder, Folders + [Shell.RepositoryFolder, Shell.ShippedRepository]) then
          Exit;
        Folders := Folders + [Folder];
        Fill(Length(Folders));
      end);
    Remove := AddListTool(Tools, 'trash', SRes(@SLibraryRemove), procedure
      begin
        var Row := ChosenNumber(List);
        if (Row < 1) or (Row > Length(Folders)) then
          Exit;
        Delete(Folders, Row - 1, 1);
        Fill(Min(Row, Length(Folders)));
      end);
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    Fill(0);
    Dialog.ActiveControl := List;
    if Dialog.ShowModal <> mrOk then
      Exit;
    Shell.TemplateLibraries := Folders;
    Shell.SaveTemplateLibraries;
  finally
    Dialog.Free;
  end;
end;

end.
