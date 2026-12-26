unit Vcl.FieldDefs.Design;

{ The field definitions' editor of a data set (Delphi's Fields Editor for a memory table, its FieldDefs): one list of
  the definitions - name, type, size, precision, required, read only and the description - edited on a copy, put
  back on OK. In the design package dclvcldb. }

interface

{$REGION 'uses'}
uses
  Data.DB,
  Vcl.Designer;
{$ENDREGION}

{ the dialog on ADataSet's FieldDefs; True when the definitions were changed (and the designer told) }
function EditFieldDefs(ADesigner: TFormDesigner; ADataSet: TDataSet): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Math,
  System.TypInfo,
  System.Lang,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.Buttons,
  Vcl.Edit,
  Vcl.ComboBox,
  Vcl.CheckControls,
  Vcl.ListView,
  Vcl.Dialogs,
  Vcl.WinControls;   { last: its helper (integer bounds) is the active one for a TControl }
{$ENDREGION}

resourcestring
  SDefsTitle = '필드 정의 - %s';
  SColName = '이름';
  SColType = '타입';
  SColSize = '크기';
  SColRequired = '필수';
  SColDescription = '설명';
  SLabelName = '이름';
  SLabelType = '타입';
  SLabelSize = '크기';
  SLabelPrecision = '정밀도';
  SLabelDescription = '설명';
  SCheckRequired = '필수';
  SCheckReadOnly = '읽기 전용';
  SButtonAdd = '추가';
  SButtonDelete = '삭제';
  SButtonUp = '위로';
  SButtonDown = '아래로';
  SButtonOk = '확인';
  SButtonCancel = '취소';
  SNewFieldName = 'Field%d';

type
  TDefRow = record
    Name: string;
    DataType: TFieldType;
    Size: Integer;
    Precision: Integer;
    Required: Boolean;
    ReadOnly: Boolean;
    Description: string;
  end;

  TFieldDefsDialog = class(TForm)
  private
    FDataSet: TDataSet;
    FRows: TArray<TDefRow>;
    FTypes: TArray<TFieldType>;
    FList: TListView;
    FName, FSize, FPrecision, FDescription: TEdit;
    FType: TComboBox;
    FRequired, FReadOnly: TCheckBox;
    FLoading: Boolean;
    procedure Build;
    procedure Reload(ASelect: Integer);
    procedure ShowRow;
    function Current: Integer;
    procedure ListSelect(ASender: TObject);
    procedure FieldChange(ASender: TObject);
    procedure AddClick(ASender: TObject);
    procedure DeleteClick(ASender: TObject);
    procedure UpClick(ASender: TObject);
    procedure DownClick(ASender: TObject);
    function Apply: Boolean;
  public
    class function Execute(ADesigner: TFormDesigner; ADataSet: TDataSet): Boolean;
  end;

function TypeText(AType: TFieldType): string;
begin
  Result := GetEnumName(TypeInfo(TFieldType), Ord(AType));
  if Result.StartsWith('ft') then
    Result := Result.Substring(2);
end;

class function TFieldDefsDialog.Execute(ADesigner: TFormDesigner; ADataSet: TDataSet): Boolean;
begin
  Result := False;
  var Dialog := TFieldDefsDialog.CreateNew(nil);
  try
    Dialog.ScaleForCurrentDPI;
    Dialog.FDataSet := ADataSet;
    Dialog.Build;
    if Dialog.ShowModal = mrOk then
    begin
      Result := Dialog.Apply;
      if Result then
        ADesigner.Modified;
    end;
  finally
    Dialog.Free;
  end;
end;

procedure TFieldDefsDialog.Build;
begin
  Caption := SRes(@SDefsTitle, [FDataSet.Name]);
  Width := ScaleValue(720);
  Height := ScaleValue(560);
  BorderStyle := bsDialog;
  Position := poScreenCenter;

  { the working copy: the definitions as they are }
  for var I := 0 to FDataSet.FieldDefs.Count - 1 do
  begin
    var Def := FDataSet.FieldDefs[I];
    var Row := Default(TDefRow);
    Row.Name := Def.Name;
    Row.DataType := Def.DataType;
    Row.Size := Def.Size;
    Row.Precision := Def.Precision;
    Row.Required := Def.Required;
    Row.ReadOnly := Data.DB.faReadOnly in Def.Attributes;
    Row.Description := Def.Description;
    FRows := FRows + [Row];
  end;

  FList := TListView.Create(Self);
  FList.Parent := Self;
  FList.ViewStyle := lvsReport;
  FList.Columns.Add(SRes(@SColName), 150);
  FList.Columns.Add(SRes(@SColType), 100);
  FList.Columns.Add(SRes(@SColSize), 60);
  FList.Columns.Add(SRes(@SColRequired), 60);
  FList.Columns.Add(SRes(@SColDescription), 300);
  FList.SetBounds(ScaleValue(12), ScaleValue(12), ClientWidth - ScaleValue(24), ScaleValue(280));
  FList.OnSelect := ListSelect;

  var Top := ScaleValue(304);
  var Place := procedure(ALabel: string; AControl: TControl; ALeft, AWidth: Integer; ARow: Integer)
    begin
      var Caption := TLabel.Create(Self);
      Caption.Parent := Self;
      Caption.Caption := ALabel;
      Caption.SetBounds(ScaleValue(ALeft), Top + ScaleValue(ARow * 56), ScaleValue(AWidth), ScaleValue(19));
      AControl.Parent := Self;
      AControl.SetBounds(ScaleValue(ALeft), Top + ScaleValue(ARow * 56 + 20), ScaleValue(AWidth), ScaleValue(26));
    end;

  FName := TEdit.Create(Self);
  Place(SRes(@SLabelName), FName, 12, 200, 0);
  FName.OnChange := FieldChange;

  FType := TComboBox.Create(Self);
  FTypes := [ftString, ftWideString, ftSmallint, ftInteger, ftLargeint, ftWord, ftBoolean, ftFloat, ftCurrency, ftBCD,
    ftFMTBcd, ftDate, ftTime, ftDateTime, ftTimeStamp, ftMemo, ftWideMemo, ftBlob, ftGraphic, ftGuid, ftVariant];
  for var DataType in FTypes do
    FType.Items.Add(TypeText(DataType));
  Place(SRes(@SLabelType), FType, 224, 180, 0);
  FType.OnClick := FieldChange;

  FSize := TEdit.Create(Self);
  Place(SRes(@SLabelSize), FSize, 416, 90, 0);
  FSize.OnChange := FieldChange;

  FPrecision := TEdit.Create(Self);
  Place(SRes(@SLabelPrecision), FPrecision, 518, 90, 0);
  FPrecision.OnChange := FieldChange;

  FRequired := TCheckBox.Create(Self);
  FRequired.Caption := SRes(@SCheckRequired);
  FRequired.Parent := Self;
  FRequired.SetBounds(ScaleValue(12), Top + ScaleValue(60), ScaleValue(120), ScaleValue(24));
  FRequired.OnClick := FieldChange;

  FReadOnly := TCheckBox.Create(Self);
  FReadOnly.Caption := SRes(@SCheckReadOnly);
  FReadOnly.Parent := Self;
  FReadOnly.SetBounds(ScaleValue(140), Top + ScaleValue(60), ScaleValue(140), ScaleValue(24));
  FReadOnly.OnClick := FieldChange;

  FDescription := TEdit.Create(Self);
  Place(SRes(@SLabelDescription), FDescription, 12, 596, 1);
  FDescription.OnChange := FieldChange;
  FDescription.SetBounds(ScaleValue(12), Top + ScaleValue(56 + 20), ClientWidth - ScaleValue(24), ScaleValue(26));

  var ButtonTop := ClientHeight - ScaleValue(42);
  var Make := function(ACaption: string; ALeft: Integer; AClick: TNotifyEvent): TButton
    begin
      Result := TButton.Create(Self);
      Result.Parent := Self;
      Result.Caption := ACaption;
      Result.SetBounds(ScaleValue(ALeft), ButtonTop, ScaleValue(80), ScaleValue(30));
      Result.OnClick := AClick;
    end;
  Make(SRes(@SButtonAdd), 12, AddClick);
  Make(SRes(@SButtonDelete), 98, DeleteClick);
  Make(SRes(@SButtonUp), 184, UpClick);
  Make(SRes(@SButtonDown), 270, DownClick);

  var OkButton := TButton.Create(Self);
  OkButton.Parent := Self;
  OkButton.Caption := SRes(@SButtonOk);
  OkButton.Default := True;
  OkButton.ModalResult := mrOk;
  OkButton.SetBounds(ClientWidth - ScaleValue(200), ButtonTop, ScaleValue(88), ScaleValue(30));

  var CancelButton := TButton.Create(Self);
  CancelButton.Parent := Self;
  CancelButton.Caption := SRes(@SButtonCancel);
  CancelButton.Cancel := True;
  CancelButton.ModalResult := mrCancel;
  CancelButton.SetBounds(ClientWidth - ScaleValue(100), ButtonTop, ScaleValue(88), ScaleValue(30));

  Reload(if Length(FRows) > 0 then 0 else -1);
end;

function TFieldDefsDialog.Current: Integer;
begin
  Result := -1;
  var Item := FList.Selected;
  if Assigned(Item) then
    Result := Item.Index;
end;

procedure TFieldDefsDialog.Reload(ASelect: Integer);
begin
  FLoading := True;
  try
    FList.Items.Clear;
    for var Row in FRows do
    begin
      var Item := FList.Items.Add(Row.Name);
      Item.SubItems.Add(TypeText(Row.DataType));
      Item.SubItems.Add(if Row.Size > 0 then IntToStr(Row.Size) else '');
      Item.SubItems.Add(if Row.Required then '*' else '');
      Item.SubItems.Add(Row.Description);
    end;
    if (ASelect >= 0) and (ASelect < FList.Items.Count) then
      FList.Selected := FList.Items[ASelect];
  finally
    FLoading := False;
  end;
  ShowRow;
end;

procedure TFieldDefsDialog.ShowRow;
begin
  FLoading := True;
  try
    var At := Current;
    var Enabled_ := At >= 0;
    FName.Enabled := Enabled_;
    FType.Enabled := Enabled_;
    FSize.Enabled := Enabled_;
    FPrecision.Enabled := Enabled_;
    FRequired.Enabled := Enabled_;
    FReadOnly.Enabled := Enabled_;
    FDescription.Enabled := Enabled_;
    if not Enabled_ then
    begin
      FName.Text := '';
      FSize.Text := '';
      FPrecision.Text := '';
      FDescription.Text := '';
      FType.ItemIndex := -1;
      FRequired.Checked := False;
      FReadOnly.Checked := False;
      Exit;
    end;
    var Row := FRows[At];
    FName.Text := Row.Name;
    FType.ItemIndex := -1;
    for var I := 0 to High(FTypes) do
      if FTypes[I] = Row.DataType then
        FType.ItemIndex := I;
    FSize.Text := IntToStr(Row.Size);
    FPrecision.Text := IntToStr(Row.Precision);
    FRequired.Checked := Row.Required;
    FReadOnly.Checked := Row.ReadOnly;
    FDescription.Text := Row.Description;
  finally
    FLoading := False;
  end;
end;

procedure TFieldDefsDialog.ListSelect(ASender: TObject);
begin
  if not FLoading then
    ShowRow;
end;

{ one of the detail controls changed: the row, and its line in the list }
procedure TFieldDefsDialog.FieldChange(ASender: TObject);
begin
  var At := Current;
  if FLoading or (At < 0) then
    Exit;
  var Row := FRows[At];
  Row.Name := Trim(FName.Text);
  if FType.ItemIndex >= 0 then
    Row.DataType := FTypes[FType.ItemIndex];
  Row.Size := StrToIntDef(Trim(FSize.Text), 0);
  Row.Precision := StrToIntDef(Trim(FPrecision.Text), 0);
  Row.Required := FRequired.Checked;
  Row.ReadOnly := FReadOnly.Checked;
  Row.Description := FDescription.Text;
  FRows[At] := Row;
  var Item := FList.Items[At];
  FLoading := True;
  try
    Item.Caption := Row.Name;
    Item.SubItems[0] := TypeText(Row.DataType);
    Item.SubItems[1] := if Row.Size > 0 then IntToStr(Row.Size) else '';
    Item.SubItems[2] := if Row.Required then '*' else '';
    Item.SubItems[3] := Row.Description;
  finally
    FLoading := False;
  end;
end;

procedure TFieldDefsDialog.AddClick(ASender: TObject);
begin
  var Row := Default(TDefRow);
  var Number := Length(FRows) + 1;
  repeat
    Row.Name := Format(SRes(@SNewFieldName), [Number]);
    var Taken := False;
    for var Other in FRows do
      if SameText(Other.Name, Row.Name) then
        Taken := True;
    if not Taken then
      Break;
    Inc(Number);
  until False;
  Row.DataType := ftString;
  Row.Size := 20;
  FRows := FRows + [Row];
  Reload(High(FRows));
  FName.SetFocus;
end;

procedure TFieldDefsDialog.DeleteClick(ASender: TObject);
begin
  var At := Current;
  if At < 0 then
    Exit;
  Delete(FRows, At, 1);
  Reload(Min(At, High(FRows)));
end;

procedure TFieldDefsDialog.UpClick(ASender: TObject);
begin
  var At := Current;
  if At <= 0 then
    Exit;
  var Row := FRows[At];
  FRows[At] := FRows[At - 1];
  FRows[At - 1] := Row;
  Reload(At - 1);
end;

procedure TFieldDefsDialog.DownClick(ASender: TObject);
begin
  var At := Current;
  if (At < 0) or (At >= High(FRows)) then
    Exit;
  var Row := FRows[At];
  FRows[At] := FRows[At + 1];
  FRows[At + 1] := Row;
  Reload(At + 1);
end;

{ the copy put back: the definitions rebuilt in its order; False when nothing differs }
function TFieldDefsDialog.Apply: Boolean;
begin
  var Same := FDataSet.FieldDefs.Count = Length(FRows);
  if Same then
    for var I := 0 to High(FRows) do
    begin
      var Def := FDataSet.FieldDefs[I];
      var Row := FRows[I];
      if (Def.Name <> Row.Name) or (Def.DataType <> Row.DataType) or (Def.Size <> Row.Size) or
        (Def.Precision <> Row.Precision) or (Def.Required <> Row.Required) or
        ((Data.DB.faReadOnly in Def.Attributes) <> Row.ReadOnly) or (Def.Description <> Row.Description) then
        Same := False;
    end;
  Result := not Same;
  if Same then
    Exit;
  FDataSet.FieldDefs.Clear;
  for var Row in FRows do
  begin
    if Row.Name = '' then
      Continue;
    var Def := FDataSet.FieldDefs.AddFieldDef;
    Def.Name := Row.Name;
    Def.DataType := Row.DataType;
    Def.Size := Row.Size;
    Def.Precision := Row.Precision;
    Def.Required := Row.Required;
    if Row.ReadOnly then
      Def.Attributes := Def.Attributes + [Data.DB.faReadOnly];
    Def.Description := Row.Description;
  end;
end;

function EditFieldDefs(ADesigner: TFormDesigner; ADataSet: TDataSet): Boolean;
begin
  Result := TFieldDefsDialog.Execute(ADesigner, ADataSet);
end;

end.
