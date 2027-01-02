unit IdeNewDialog;

{ File > New > Dialog: one window for a new dialog - the template it is made from, its name, its unit's and its title
  asked before its files are made.

  The dialogs are the object repository's items (IdeRepository): a folder with a form, its unit and an item.json that
  says how it is listed and what the new one is called. Nothing about a dialog is written here, so that one is changed,
  added or replaced by its folder alone; the user's own of the same name comes before the IDE's. }

interface

{$REGION 'uses'}
uses
  Vcl.WinForms;
{$ENDREGION}

type
  TNewDialogDetails = record
    { the repository item it is made from }
    Item: string;
    { the form's name, without the T of its class }
    Name: string;
    UnitName: string;
    { the title bar's text; '' the template's }
    Title: string;
  end;

{ AShell, here and below: the IDE's main window (a TIdeShell).
  Why ADetails can not make a dialog; '' they can }
function NewDialogProblem(AShell: TWinForm; const ADetails: TNewDialogDetails): string;
{ asks for the details, then makes the dialog. Needs an open project }
procedure AskNewDialog(AShell: TWinForm);

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.Generics.Defaults, System.Lang, System.Math,
  System.UITypes, Vcl.Base.Controls, Vcl.Base.Dialogs, Vcl.Labels, Vcl.Edit, Vcl.ListBox, Vcl.Buttons, IdeShell, IdeStrings,
  IdeRepository, Insight.Format;
{$ENDREGION}

function NewDialogProblem(AShell: TWinForm; const ADetails: TNewDialogDetails): string;
begin
  var Shell := TIdeShell(AShell);
  if not IsValidIdent(ADetails.Name) or IsReservedWord(ADetails.Name) then
    Exit(SRes(@SNewDialogNameInvalid, [ADetails.Name]));
  if not IsValidIdent(ADetails.UnitName) or IsReservedWord(ADetails.UnitName) then
    Exit(SRes(@SUnitNameInvalid, [ADetails.UnitName]));
  if SameText(ADetails.Name, ADetails.UnitName) then
    Exit(SRes(@SNewDialogSameNames));
  if Shell.FormNameTaken(ADetails.Name) then
    Exit(SRes(@SNewDialogNameUsed, [ADetails.Name]));
  var UnitFile := Shell.ProjectArea.NewFileFolder + ADetails.UnitName + '.pas';
  if FileExists(UnitFile) or FileExists(ChangeFileExt(UnitFile, '.form')) then
    Exit(SRes(@SNewDialogNameUsed, [ADetails.UnitName]));
  Result := '';
end;

procedure AskNewDialog(AShell: TWinForm);
const
  ABOUT_HEIGHT = 48;
  LIST_BOTTOM = 300;
begin
  var Shell := TIdeShell(AShell);
  var Templates := AllRepositoryItems(Shell);
  if Length(Templates) = 0 then
    Exit;
  TArray.Sort<TRepositoryItem>(Templates, TComparer<TRepositoryItem>.Construct(
    function(const ALeft, ARight: TRepositoryItem): Integer
    begin
      Result := ALeft.Order - ARight.Order;
      if Result = 0 then
        Result := CompareText(ALeft.Title, ARight.Title);
    end));

  var Dialog := Shell.ModalDialog(SRes(@SNewDialogCaption), dsLarge);
  try
    var List := TListBox.Create(Dialog);
    List.Parent := Dialog;
    for var Item in Templates do
      List.Items.Add(Item.Title, 'project-form');

    var NewField := function(const ACaption, AText: string): TEdit
      begin
        var Caption := TLabel.Create(Dialog);
        Caption.Parent := Dialog;
        Caption.Caption := ACaption;
        Result := TEdit.Create(Dialog);
        Result.Parent := Dialog;
        Result.Text := AText;
        Caption.FocusControl := Result;
      end;
    { the names given here: one that was typed over stays as it is }
    var GivenName := Shell.FreeFormName(Templates[0].FormPrefix);
    var FirstUnit := Shell.FreeName('Unit', '.pas', '.form');
    var GivenUnit := FirstUnit;
    var NameBox := NewField(SRes(@SRepositoryName), GivenName);
    var UnitBox := NewField(SRes(@SNewDialogUnit), GivenUnit);
    var TitleBox := NewField(SRes(@SNewDialogTitle), '');
    NameBox.OnChange := ToolButtonHandler(procedure
      begin
        if UnitBox.Text <> GivenUnit then
          Exit;
        { a name of the user's own names the unit too }
        var Name := Trim(NameBox.Text);
        GivenUnit := if (Name = GivenName) or (Name = '') then FirstUnit else Name + 'Unit';
        UnitBox.Text := GivenUnit;
      end);

    Shell.DialogButtons(Dialog);
    Shell.ArrangeListBeside(Dialog, List, []);
    { the chosen template's description under the list }
    var About := TLabel.Create(Dialog);
    About.Parent := Dialog;
    About.WordWrap := True;
    About.SetBounds(List.Left, LIST_BOTTOM - ABOUT_HEIGHT, List.Width, ABOUT_HEIGHT);
    List.Height := About.Top - 8 - List.Top;
    Dialog.ClientHeight := LIST_BOTTOM + 16 + 44;
    List.OnSelect := ToolListChangeHandler(List, procedure(ARow: Integer)
      begin
        if ARow < 0 then
          Exit;
        if NameBox.Text = GivenName then
        begin
          GivenName := Shell.FreeFormName(Templates[ARow].FormPrefix);
          NameBox.Text := GivenName;
        end;
        About.Caption := Templates[ARow].Description;
      end);
    List.SelectedIndex := 0;
    About.Caption := Templates[0].Description;
    Dialog.ActiveControl := NameBox;
    while Dialog.ShowModal = mrOk do
    begin
      var Details: TNewDialogDetails;
      Details.Item := Templates[Max(List.SelectedIndex, 0)].Name;
      Details.Name := Trim(NameBox.Text);
      Details.UnitName := Trim(UnitBox.Text);
      Details.Title := Trim(TitleBox.Text);
      var Problem := NewDialogProblem(Shell, Details);
      if Problem <> '' then
      begin
        ShowMessageBox(Problem, mkError);
        Continue;
      end;
      Dialog.Hide;
      Shell.UseRepositoryItem(Details.Item, Details.Name, Details.UnitName, Details.Title);
      Break;
    end;
  finally
    Dialog.Free;
  end;
end;

end.
