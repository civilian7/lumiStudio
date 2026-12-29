unit IdeStandardActions;

{ The action list editor's "Add Standard Action": the actions the platform brings (the units in uses below), one row
  for each command of each class - Copy, Add Row - to be put in a list and used without a line of code.

  The rows are read from the classes themselves: what a class with an enumerated Command makes of each value (its caption,
  its icon). A command added to a class is here with no change; a class whose package is not loaded is left out. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms, Vcl.ActionList;
{$ENDREGION}

type
  TStandardAction = record
    ActionClass: TComponentClass;
    { its Command's name in the form file, '' for a class of one command }
    Command: string;
    Category: string;
    Title: string;
    Icon: string;
    { what an action made of it is named, without its number: EditCopy }
    BaseName: string;
  end;

{ all there are, by category }
function StandardActions: TArray<TStandardAction>;
{ the ones the user chose; nil when cancelled }
function ChooseStandardActions(AShell: Vcl.WinForms.TWinForm): TArray<TStandardAction>;
{ AAction in AList, owned by its form (a field of the form class) and named after what it does }
function AddStandardAction(AList: TCustomActionList; const AAction: TStandardAction): TContainedAction;

implementation

{$REGION 'uses'}
uses
  System.TypInfo, System.Lang, Vcl.Base.Forms, Vcl.Edit, Vcl.ListView, Vcl.WinControls, IdeShell, IdeStrings, IdeMenus;
{$ENDREGION}

type
  { the list's OnItemChecked, given to a routine }
  TActionChecks = class(TComponent)
  public
    Keep: TProc;
    procedure Checked(ASender: TObject; AIndex: Integer);
  end;

procedure TActionChecks.Checked(ASender: TObject; AIndex: Integer);
begin
  Keep();
end;

function ActionOf(const AAction: TStandardAction; AOwner: TComponent): TCustomAction;
begin
  Result := AAction.ActionClass.Create(AOwner) as TCustomAction;
  if AAction.Command <> '' then
    SetEnumProp(Result, 'Command', AAction.Command);
end;

function StandardActions: TArray<TStandardAction>;

  { AClassName's rows in ACategory; none when no loaded package has the class }
  procedure AddClass(var AActions: TArray<TStandardAction>; const AClassName, ACategory: string);
  begin
    var Found := GetClass(AClassName);
    if (Found = nil) or not Found.InheritsFrom(TCustomAction) then
      Exit;
    var Row: TStandardAction;
    Row.ActionClass := TComponentClass(Found);
    Row.Category := ACategory;
    { TEditAction: Edit }
    var Stem := Copy(AClassName, 2, Length(AClassName) - 1 - Length('Action'));
    var Names: TArray<string> := [''];
    var Info := GetPropInfo(Found, 'Command');
    if Assigned(Info) and (Info^.PropType^.Kind = tkEnumeration) then
    begin
      Names := nil;
      { the first is "none" }
      for var Value := 1 to GetTypeData(Info^.PropType)^.MaxValue do
        Names := Names + [GetEnumName(Info^.PropType, Value)];
    end;
    for var Name in Names do
    begin
      Row.Command := Name;
      { ecCopy: Copy }
      Row.BaseName := Stem + Copy(Name, 3, MaxInt);
      var Sample := ActionOf(Row, nil);
      try
        Row.Title := Sample.Caption;
        { the two that fill a list say nothing themselves: their caption is the program's }
        if AClassName = 'TStaticListAction' then
          Row.Title := SRes(@SActionStaticList)
        else if AClassName = 'TVirtualListAction' then
          Row.Title := SRes(@SActionVirtualList);
        Row.Icon := Sample.ImageName;
      finally
        Sample.Free;
      end;
      AActions := AActions + [Row];
    end;
  end;

begin
  Result := nil;
  AddClass(Result, 'TEditAction', SRes(@SActionsEdit));
  AddClass(Result, 'TFindAction', SRes(@SActionsFind));
  AddClass(Result, 'TViewAction', SRes(@SActionsView));
  AddClass(Result, 'TNavigateAction', SRes(@SActionsNavigate));
  AddClass(Result, 'TDataSetAction', SRes(@SActionsDataSet));
  AddClass(Result, 'TFileAction', SRes(@SActionsFile));
  AddClass(Result, 'TDialogAction', SRes(@SActionsDialog));
  AddClass(Result, 'TFormatAction', SRes(@SActionsFormat));
  AddClass(Result, 'TListAction', SRes(@SActionsList));
  AddClass(Result, 'TStaticListAction', SRes(@SActionsList));
  AddClass(Result, 'TVirtualListAction', SRes(@SActionsList));
  AddClass(Result, 'TTabAction', SRes(@SActionsTab));
  AddClass(Result, 'TWindowAction', SRes(@SActionsWindow));
  AddClass(Result, 'TInternetAction', SRes(@SActionsInternet));
  AddClass(Result, 'TDownloadAction', SRes(@SActionsInternet));
  AddClass(Result, 'THelpAction', SRes(@SActionsHelp));
  AddClass(Result, 'TBarCustomizeAction', SRes(@SActionsView));
  AddClass(Result, 'TMediaAction', SRes(@SActionsMedia));
  AddClass(Result, 'TTreeListAction', SRes(@SActionsTreeList));
  AddClass(Result, 'TBandGridAction', SRes(@SActionsBandGrid));
  AddClass(Result, 'TVerticalGridAction', SRes(@SActionsVerticalGrid));
  AddClass(Result, 'TPivotAction', SRes(@SActionsPivot));
  AddClass(Result, 'TSheetAction', SRes(@SActionsSheet));
  for var Name in TArray<string>(['TScrollHomeAction', 'TScrollEndAction', 'TScrollPageUpAction', 'TScrollPageDownAction']) do
    AddClass(Result, Name, SRes(@SActionsScroll));
  AddClass(Result, 'TContentAction', SRes(@SActionsContent));
  AddClass(Result, 'TPrintAction', SRes(@SActionsPrint));
  AddClass(Result, 'TExportAction', SRes(@SActionsExport));
  AddClass(Result, 'TGridAction', SRes(@SActionsGrid));
end;

function ChooseStandardActions(AShell: Vcl.WinForms.TWinForm): TArray<TStandardAction>;
begin
  Result := nil;
  var Shell := TIdeShell(AShell);
  var All := StandardActions;
  { a checked row stays so while the filter hides it }
  var Chosen: TArray<Boolean>;
  SetLength(Chosen, Length(All));
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SActionsAdd)).TrimRight(['.']), dsMedium);
  try
    var Filter := TEdit.Create(Dialog);
    Filter.Parent := Dialog;
    Filter.SearchIcon := True;
    Filter.SetBounds(16, 12, Dialog.ClientWidth - 32, 28);
    var List := NewNameList(Dialog, Dialog, SRes(@SColumnName), 220);
    List.Columns.Add(SRes(@SActionsCategory), 120);
    List.Columns.Add(SRes(@SColumnType), 150);
    List.ShowCheckBoxes := True;
    var Fill := procedure
      begin
        List.Items.Clear;
        for var I := 0 to High(All) do
        begin
          if (Filter.Text <> '') and not (All[I].Title + ' ' + All[I].Category + ' ' + All[I].BaseName).ToLower.Contains(Filter.Text.ToLower) then
            Continue;
          var Row := List.Items.Add(All[I].Title);
          Row.IconName := All[I].Icon;
          Row.SubItems.Add(All[I].Category);
          Row.SubItems.Add(All[I].ActionClass.ClassName);
          Row.Data := TObject(Pointer(NativeInt(I)));
          Row.Checked := Chosen[I];
        end;
        if List.Items.Count > 0 then
          List.SelectedIndex := 0;
      end;
    Fill();
    Filter.OnChange := ToolButtonHandler(Fill);
    var Keep: TProc := procedure
      begin
        for var I := 0 to List.Items.Count - 1 do
          Chosen[NativeInt(Pointer(List.Items[I].Data))] := List.Items[I].Checked;
      end;
    var Holder := TActionChecks.Create(Dialog);
    Holder.Keep := Keep;
    List.OnItemChecked := Holder.Checked;
    { Enter and a double click on a row: that one alone }
    List.OnDblClick := ToolButtonHandler(procedure
      begin
        if List.SelectedIndex < 0 then
          Exit;
        Chosen[NativeInt(Pointer(List.Items[List.SelectedIndex].Data))] := True;
        Dialog.ModalResult := mrOk;
      end);
    Shell.DialogButtons(Dialog);
    List.SetBounds(16, 48, Dialog.ClientWidth - 32, Dialog.ClientHeight - 44 - 64);
    Dialog.ActiveControl := Filter;
    if Dialog.ShowModal <> mrOk then
      Exit;
    for var I := 0 to High(All) do
      if Chosen[I] then
        Result := Result + [All[I]];
    { none checked: the row the user stands on }
    if (Result = nil) and (List.SelectedIndex >= 0) then
      Result := [All[NativeInt(Pointer(List.Items[List.SelectedIndex].Data))]];
  finally
    Dialog.Free;
  end;
end;

function AddStandardAction(AList: TCustomActionList; const AAction: TStandardAction): TContainedAction;
begin
  var Owner := AList.Owner;
  var Number := 1;
  while Owner.FindComponent(AAction.BaseName + IntToStr(Number)) <> nil do
    Inc(Number);
  { in the list before its command: with the list's own pictures it takes no icon name }
  Result := AAction.ActionClass.Create(Owner) as TContainedAction;
  Result.ActionList := AList;
  if AAction.Command <> '' then
    SetEnumProp(Result, 'Command', AAction.Command);
  Result.Category := AAction.Category;
  Result.Name := AAction.BaseName + IntToStr(Number);
end;

end.
