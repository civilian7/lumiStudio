unit Vcl.Db.Design;

{ A data source's design-time screen tools, in the design package dcldbvcl: the field list (each field's display
  name, the fields put on the form as labelled inputs) and the screen wizard (a grid, an input form or both, made
  from a data set's fields). Both work on the data set the data source names; the controls they make are the
  platform's data controls (Vcl.DbFieldControls picks the one a field type wants).

  The display name is the field's DisplayLabel; a data set that keeps FieldLabels (the memory data sets, so a name
  survives the fields being made again each time the set opens) gets it there too. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Data.DB,
  Vcl.Designer;
{$ENDREGION}

type
  TScreenTemplate = (stGrid, stForm, stMasterDetail);

  TDataSourceEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

type
  { one field of the list: a field of an open set, a field definition of a closed one }
  TFieldSpec = record
    Name: string;
    Caption: string;
    DataType: TFieldType;
    Size: Integer;
    ReadOnly: Boolean;
    function DisplayName: string;
  end;

  TFieldSpecs = TArray<TFieldSpec>;

{ the fields of the data set: its fields when it has them, else its field definitions }
function FieldSpecsOf(ADataSet: TDataSet): TFieldSpecs;

const
  DataSetVerbCount = 2;

{ the screen wizard's (0) and the field list's (1) verb on a data set: the form's data source on it, else a new one }
function DataSetVerbName(AIndex: Integer): string;
function DataSetVerbIcon(AIndex: Integer): string;
procedure ExecuteDataSetVerb(ADesigner: TFormDesigner; ADataSet: TDataSet; AIndex: Integer);

{ the screen the wizard makes: AFieldNames the fields of the inputs (none: all), ANavigator a data navigator on
  top, AColumns the columns of inputs }
procedure MakeScreen(ADesigner: TFormDesigner; ASource: TDataSource; ATemplate: TScreenTemplate;
  const AFieldNames: TArray<string>; ANavigator: Boolean; AColumns: Integer);

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils,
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
  Vcl.ScrollBox,
  Vcl.Splitter,
  Vcl.DBGrids,
  Vcl.DbNavigator,
  Vcl.DbFieldControls,
  Vcl.Base.Dialogs,
  Vcl.Dialogs,
  Vcl.WinControls;   { last: its helper (integer bounds) is the active one for a TControl }
{$ENDREGION}

resourcestring
  SVerbFieldList = '필드 목록...';
  SVerbScreenWizard = '화면 만들기...';
  SNoDataSet = '데이터소스에 데이터셋이 연결되어 있지 않습니다.';
  SNoFields = '필드가 없습니다. 데이터셋을 열 수 있게 하거나 필드를 정의하세요.';
  SFieldListTitle = '필드 목록 - %s';
  SWizardTitle = '화면 만들기 - %s';
  SColField = '필드';
  SColType = '타입';
  SColCaption = '이름';
  SCaptionLabel = '선택한 필드의 이름';
  SPlaceOnForm = '폼에 놓기';
  SApply = '이름 적용';
  SClose = '닫기';
  SMake = '만들기';
  SCancel = '취소';
  STemplate = '화면 틀';
  STplGrid = '목록';
  STplForm = '입력 폼';
  STplMasterDetail = '마스터-디테일';
  SNavigator = '맨 위에 데이터 탐색 줄';
  STwoColumns = '입력 칸 2열';
  SNoCaptionStore = '이 데이터셋에는 이름을 저장할 곳이 없습니다(FieldLabels 도, 정의된 필드도 없습니다).';
  SPlaced = '%d개 필드를 폼에 놓았습니다.';

var
  Strings_: array[0..22] of TResStringItem;

const
  LABEL_W = 96;
  FIELD_GAP = 8;
  ROW_GAP = 8;
  COLUMN_W = LABEL_W + FIELD_GAP + 320 + 24;

function TFieldSpec.DisplayName: string;
begin
  Result := Caption;
  if Result = '' then
    Result := Name;
end;

function LabelsOf(ADataSet: TDataSet): TStrings;
begin
  Result := nil;
  if IsPublishedProp(ADataSet, 'FieldLabels') then
  begin
    var Value := GetObjectProp(ADataSet, 'FieldLabels');
    if Value is TStrings then
      Result := TStrings(Value);
  end;
end;

{ the fields of the data set: its fields when it has them, else its field definitions }
function FieldSpecsOf(ADataSet: TDataSet): TFieldSpecs;
begin
  Result := nil;
  var Labels := LabelsOf(ADataSet);
  if ADataSet.FieldCount > 0 then
  begin
    for var I := 0 to ADataSet.FieldCount - 1 do
    begin
      var Field := ADataSet.Fields[I];
      var Spec: TFieldSpec;
      Spec.Name := Field.FieldName;
      Spec.DataType := Field.DataType;
      Spec.Size := Field.Size;
      Spec.ReadOnly := Field.ReadOnly;
      Spec.Caption := '';
      if not SameText(Field.DisplayLabel, Field.FieldName) then
        Spec.Caption := Field.DisplayLabel;
      if Assigned(Labels) and (Labels.Values[Spec.Name] <> '') then
        Spec.Caption := Labels.Values[Spec.Name];
      Result := Result + [Spec];
    end;
    Exit;
  end;

  try
    ADataSet.FieldDefs.Update;
  except
    Exit;
  end;
  for var I := 0 to ADataSet.FieldDefs.Count - 1 do
  begin
    var Definition := ADataSet.FieldDefs[I];
    var Spec: TFieldSpec;
    Spec.Name := Definition.Name;
    Spec.DataType := Definition.DataType;
    Spec.Size := Definition.Size;
    Spec.ReadOnly := Data.DB.faReadonly in Definition.Attributes;
    Spec.Caption := '';
    if Assigned(Labels) then
      Spec.Caption := Labels.Values[Spec.Name];
    Result := Result + [Spec];
  end;
end;

{ the display names into the data set: FieldLabels where it keeps them, the fields' DisplayLabel where it has fields;
  False when there is nowhere to write }
function WriteCaptions(ADataSet: TDataSet; const ASpecs: TFieldSpecs): Boolean;
begin
  Result := False;
  var Labels := LabelsOf(ADataSet);
  if Assigned(Labels) then
  begin
    for var Spec in ASpecs do
      Labels.Values[Spec.Name] := Spec.Caption;
    Result := True;
  end;
  for var Spec in ASpecs do
  begin
    var Field := ADataSet.FindField(Spec.Name);
    if Assigned(Field) then
    begin
      Field.DisplayLabel := Spec.DisplayName;
      Result := True;
    end;
  end;
end;

{ a component name not yet on the form: Base, else Base2, Base3 ... }
function FreeName(ADesigner: TFormDesigner; const ABase: string): string;
begin
  Result := ABase;
  var Number := 1;
  while ADesigner.Form.FindComponent(Result) <> nil do
  begin
    Inc(Number);
    Result := ABase + IntToStr(Number);
  end;
end;

function NewControl(ADesigner: TFormDesigner; AClass: TControlClass; AParent: TControl; const AName: string;
  ALeft, ATop, AWidth, AHeight: Integer): TControl;
begin
  Result := ADesigner.AddControl(AClass, AParent, ALeft, ATop);
  Result.Name := FreeName(ADesigner, AName);
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.Width := AWidth;
  Result.Height := AHeight;
end;

{ a label and an input for each field, one column or more; the bottom Y }
function PlaceFields(ADesigner: TFormDesigner; AParent: TWinControl; ASource: TDataSource;
  const ASpecs: TFieldSpecs; AX, AY, AColumns: Integer): Integer;
begin
  if AColumns < 1 then
    AColumns := 1;
  var Y := AY;
  var RowHeight := 0;
  for var I := 0 to High(ASpecs) do
  begin
    var Spec := ASpecs[I];
    var Column := I mod AColumns;
    if (Column = 0) and (I > 0) then
    begin
      Inc(Y, RowHeight + ROW_GAP);
      RowHeight := 0;
    end;

    var X := AX + Column * COLUMN_W;
    var Info := SCFieldControlInfoEx(Spec.DataType, Spec.Size, Spec.ReadOnly);
    var Ident := SCFieldIdent(Spec.Name);
    var Caption: TLabel := nil;
    { a check box's caption is its label: no label before it }
    if not Info.CaptionIsLabel then
    begin
      Caption := NewControl(ADesigner, TLabel, AParent, 'lbl' + Ident, X, Y + 3, LABEL_W, 17) as TLabel;
      Caption.Caption := Spec.DisplayName;
    end;

    var Input := NewControl(ADesigner, Info.ControlClass, AParent, 'fld' + Ident, X + LABEL_W + FIELD_GAP, Y,
      Info.Width, Info.Height);
    { the label to its input: the access key goes to it, a screen reader reads the label as its name }
    if Assigned(Caption) and (Input is TWinControl) then
      Caption.FocusControl := TWinControl(Input);
    SCBindFieldControl(Input, ASource, Spec.Name);
    if Info.CaptionIsLabel and IsPublishedProp(Input, 'Caption') then
      SetStrProp(Input, 'Caption', AnsiString(Spec.DisplayName));
    if Info.Height > RowHeight then
      RowHeight := Info.Height;
  end;
  Result := Y + RowHeight;
  ADesigner.Modified;
end;

function TypeName(AType: TFieldType): string;
begin
  Result := GetEnumName(TypeInfo(TFieldType), Ord(AType));
  if Result.StartsWith('ft') then
    Result := Result.Substring(2);
end;

{$REGION 'the field list'}
type
  TFieldListDialog = class(TForm)
  private
    FDesigner: TFormDesigner;
    FSource: TDataSource;
    FSpecs: TFieldSpecs;
    FList: TListView;
    FCaptionEdit: TEdit;
    FLoading: Boolean;
    procedure Build;
    procedure Reload;
    procedure ListSelect(ASender: TObject);
    procedure CaptionChange(ASender: TObject);
    procedure ApplyClick(ASender: TObject);
    procedure PlaceClick(ASender: TObject);
    function CheckedSpecs: TFieldSpecs;
  public
    class procedure Execute(ADesigner: TFormDesigner; ASource: TDataSource);
  end;

class procedure TFieldListDialog.Execute(ADesigner: TFormDesigner; ASource: TDataSource);
begin
  var Dialog := TFieldListDialog.CreateNew(nil);
  try
    Dialog.ScaleForCurrentDPI;
    Dialog.FDesigner := ADesigner;
    Dialog.FSource := ASource;
    Dialog.Build;
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TFieldListDialog.Build;
begin
  Caption := SRes(@SFieldListTitle, [FSource.DataSet.Name]);
  Width := ScaleValue(560);
  Height := ScaleValue(460);
  BorderStyle := bsDialog;
  Position := poScreenCenter;

  FList := TListView.Create(Self);
  FList.Parent := Self;
  FList.ViewStyle := lvsReport;
  FList.ShowCheckBoxes := True;
  FList.Columns.Add(SRes(@SColField), 150);
  FList.Columns.Add(SRes(@SColType), 90);
  FList.Columns.Add(SRes(@SColCaption), 220);
  FList.SetBounds(ScaleValue(12), ScaleValue(12), ClientWidth - ScaleValue(24), ScaleValue(300));
  FList.OnSelect := ListSelect;

  var EditLabel := TLabel.Create(Self);
  EditLabel.Parent := Self;
  EditLabel.Caption := SRes(@SCaptionLabel);
  EditLabel.SetBounds(ScaleValue(12), ScaleValue(322), ScaleValue(300), ScaleValue(19));

  FCaptionEdit := TEdit.Create(Self);
  FCaptionEdit.Parent := Self;
  FCaptionEdit.SetBounds(ScaleValue(12), ScaleValue(342), ClientWidth - ScaleValue(24), ScaleValue(26));
  FCaptionEdit.OnChange := CaptionChange;

  var CloseButton := TButton.Create(Self);
  CloseButton.Parent := Self;
  CloseButton.Caption := SRes(@SClose);
  CloseButton.Cancel := True;
  CloseButton.ModalResult := mrCancel;
  CloseButton.SetBounds(ClientWidth - ScaleValue(108), ClientHeight - ScaleValue(42), ScaleValue(96), ScaleValue(30));

  var ApplyButton := TButton.Create(Self);
  ApplyButton.Parent := Self;
  ApplyButton.Caption := SRes(@SApply);
  ApplyButton.SetBounds(ClientWidth - ScaleValue(212), ClientHeight - ScaleValue(42), ScaleValue(96), ScaleValue(30));
  ApplyButton.OnClick := ApplyClick;

  var PlaceButton := TButton.Create(Self);
  PlaceButton.Parent := Self;
  PlaceButton.Caption := SRes(@SPlaceOnForm);
  PlaceButton.SetBounds(ScaleValue(12), ClientHeight - ScaleValue(42), ScaleValue(120), ScaleValue(30));
  PlaceButton.OnClick := PlaceClick;

  Reload;
end;

procedure TFieldListDialog.Reload;
begin
  FSpecs := FieldSpecsOf(FSource.DataSet);
  FList.Items.Clear;
  for var Spec in FSpecs do
  begin
    var Item := FList.Items.Add(Spec.Name);
    Item.SubItems.Add(TypeName(Spec.DataType));
    Item.SubItems.Add(Spec.Caption);
    Item.Checked := True;
  end;
end;

procedure TFieldListDialog.ListSelect(ASender: TObject);
begin
  FLoading := True;
  try
    var Item := FList.Selected;
    if Assigned(Item) then
      FCaptionEdit.Text := FSpecs[Item.Index].Caption
    else
      FCaptionEdit.Text := '';
  finally
    FLoading := False;
  end;
end;

procedure TFieldListDialog.CaptionChange(ASender: TObject);
begin
  var Item := FList.Selected;
  if FLoading or (Item = nil) then
    Exit;
  FSpecs[Item.Index].Caption := FCaptionEdit.Text;
  Item.SubItems[1] := FCaptionEdit.Text;
end;

procedure TFieldListDialog.ApplyClick(ASender: TObject);
begin
  if WriteCaptions(FSource.DataSet, FSpecs) then
    FDesigner.Modified
  else
    ShowMessage(SRes(@SNoCaptionStore));
end;

function TFieldListDialog.CheckedSpecs: TFieldSpecs;
begin
  Result := nil;
  for var I := 0 to High(FSpecs) do
    if FList.Items[I].Checked then
      Result := Result + [FSpecs[I]];
end;

procedure TFieldListDialog.PlaceClick(ASender: TObject);
begin
  var Specs := CheckedSpecs;
  if Length(Specs) = 0 then
    Exit;
  var Box := NewControl(FDesigner, TScrollBox, FDesigner.Form, 'sb' + SCFieldIdent(FSource.DataSet.Name), 0, 0,
    FDesigner.Form.ClientWidth, 300) as TScrollBox;
  Box.Align := alClient;
  PlaceFields(FDesigner, Box, FSource, Specs, 16, 16, 1);
  ShowMessage(SRes(@SPlaced, [Length(Specs)]));
end;
{$ENDREGION}

{$REGION 'the screen wizard'}
type
  TScreenWizardDialog = class(TForm)
  private
    FDesigner: TFormDesigner;
    FSource: TDataSource;
    FSpecs: TFieldSpecs;
    FTemplate: TComboBox;
    FList: TListView;
    FNavigator: TCheckBox;
    FTwoColumns: TCheckBox;
    procedure Build;
    function CheckedSpecs: TFieldSpecs;
    procedure Generate;
  public
    class function Execute(ADesigner: TFormDesigner; ASource: TDataSource): Boolean;
  end;

class function TScreenWizardDialog.Execute(ADesigner: TFormDesigner; ASource: TDataSource): Boolean;
begin
  var Dialog := TScreenWizardDialog.CreateNew(nil);
  try
    Dialog.ScaleForCurrentDPI;
    Dialog.FDesigner := ADesigner;
    Dialog.FSource := ASource;
    Dialog.FSpecs := FieldSpecsOf(ASource.DataSet);
    Dialog.Build;
    Result := Dialog.ShowModal = mrOk;
    if Result then
      Dialog.Generate;
  finally
    Dialog.Free;
  end;
end;

procedure TScreenWizardDialog.Build;
begin
  Caption := SRes(@SWizardTitle, [FSource.DataSet.Name]);
  Width := ScaleValue(480);
  Height := ScaleValue(520);
  BorderStyle := bsDialog;
  Position := poScreenCenter;

  var TemplateLabel := TLabel.Create(Self);
  TemplateLabel.Parent := Self;
  TemplateLabel.Caption := SRes(@STemplate);
  TemplateLabel.SetBounds(ScaleValue(12), ScaleValue(12), ScaleValue(200), ScaleValue(19));

  FTemplate := TComboBox.Create(Self);
  FTemplate.Parent := Self;
  FTemplate.Items.Add(SRes(@STplGrid));
  FTemplate.Items.Add(SRes(@STplForm));
  FTemplate.Items.Add(SRes(@STplMasterDetail));
  FTemplate.ItemIndex := 0;
  FTemplate.SetBounds(ScaleValue(12), ScaleValue(32), ClientWidth - ScaleValue(24), ScaleValue(26));

  FList := TListView.Create(Self);
  FList.Parent := Self;
  FList.ViewStyle := lvsReport;
  FList.ShowCheckBoxes := True;
  FList.Columns.Add(SRes(@SColField), 160);
  FList.Columns.Add(SRes(@SColType), 90);
  FList.Columns.Add(SRes(@SColCaption), 160);
  FList.SetBounds(ScaleValue(12), ScaleValue(70), ClientWidth - ScaleValue(24), ScaleValue(300));
  for var Spec in FSpecs do
  begin
    var Item := FList.Items.Add(Spec.Name);
    Item.SubItems.Add(TypeName(Spec.DataType));
    Item.SubItems.Add(Spec.Caption);
    Item.Checked := True;
  end;

  FNavigator := TCheckBox.Create(Self);
  FNavigator.Parent := Self;
  FNavigator.Caption := SRes(@SNavigator);
  FNavigator.Checked := True;
  FNavigator.SetBounds(ScaleValue(12), ScaleValue(380), ClientWidth - ScaleValue(24), ScaleValue(24));

  FTwoColumns := TCheckBox.Create(Self);
  FTwoColumns.Parent := Self;
  FTwoColumns.Caption := SRes(@STwoColumns);
  FTwoColumns.SetBounds(ScaleValue(12), ScaleValue(408), ClientWidth - ScaleValue(24), ScaleValue(24));

  var CancelButton := TButton.Create(Self);
  CancelButton.Parent := Self;
  CancelButton.Caption := SRes(@SCancel);
  CancelButton.Cancel := True;
  CancelButton.ModalResult := mrCancel;
  CancelButton.SetBounds(ClientWidth - ScaleValue(108), ClientHeight - ScaleValue(42), ScaleValue(96), ScaleValue(30));

  var OkButton := TButton.Create(Self);
  OkButton.Parent := Self;
  OkButton.Caption := SRes(@SMake);
  OkButton.Default := True;
  OkButton.ModalResult := mrOk;
  OkButton.SetBounds(ClientWidth - ScaleValue(212), ClientHeight - ScaleValue(42), ScaleValue(96), ScaleValue(30));
end;

function TScreenWizardDialog.CheckedSpecs: TFieldSpecs;
begin
  Result := nil;
  for var I := 0 to High(FSpecs) do
    if FList.Items[I].Checked then
      Result := Result + [FSpecs[I]];
end;

procedure TScreenWizardDialog.Generate;
begin
  var Names: TArray<string> := nil;
  for var Spec in CheckedSpecs do
    Names := Names + [Spec.Name];
  MakeScreen(FDesigner, FSource, TScreenTemplate(FTemplate.ItemIndex), Names, FNavigator.Checked,
    if FTwoColumns.Checked then 2 else 1);
end;

procedure MakeScreen(ADesigner: TFormDesigner; ASource: TDataSource; ATemplate: TScreenTemplate;
  const AFieldNames: TArray<string>; ANavigator: Boolean; AColumns: Integer);
begin
  var Form := ADesigner.Form;
  var Ident := SCFieldIdent(ASource.DataSet.Name);
  var Top := 0;
  var Specs: TFieldSpecs := nil;
  for var Spec in FieldSpecsOf(ASource.DataSet) do
    if (Length(AFieldNames) = 0) or (IndexText(Spec.Name, AFieldNames) >= 0) then
      Specs := Specs + [Spec];

  if ANavigator then
  begin
    var Navigator := NewControl(ADesigner, TDbNavigator, Form, 'nav' + Ident, 0, 0, Form.ClientWidth, 32) as TDbNavigator;
    Navigator.Align := alTop;
    Navigator.DataSource := ASource;
    Inc(Top, 32);
  end;

  case ATemplate of
    stGrid:
      begin
        var Grid := NewControl(ADesigner, TDbGrid, Form, 'grd' + Ident, 0, Top, Form.ClientWidth, 300) as TDbGrid;
        Grid.Align := alClient;
        Grid.DataSource := ASource;
      end;
    stForm:
      begin
        var Box := NewControl(ADesigner, TScrollBox, Form, 'sb' + Ident, 0, Top, Form.ClientWidth, 300) as TScrollBox;
        Box.Align := alClient;
        PlaceFields(ADesigner, Box, ASource, Specs, 16, 16, AColumns);
      end;
    stMasterDetail:
      begin
        var Grid := NewControl(ADesigner, TDbGrid, Form, 'grd' + Ident, 0, Top, Form.ClientWidth, 240) as TDbGrid;
        Grid.Align := alTop;
        Grid.DataSource := ASource;
        var Divider := NewControl(ADesigner, TSplitter, Form, 'spl' + Ident, 0, Top + 240, Form.ClientWidth, 5);
        Divider.Align := alTop;
        var Box := NewControl(ADesigner, TScrollBox, Form, 'sb' + Ident, 0, Top + 245, Form.ClientWidth, 200) as TScrollBox;
        Box.Align := alClient;
        PlaceFields(ADesigner, Box, ASource, Specs, 16, 16, AColumns);
      end;
  end;
  ADesigner.Modified;
end;
{$ENDREGION}

function DataSetVerbName(AIndex: Integer): string;
begin
  if AIndex = 0 then
    Result := SRes(@SVerbScreenWizard)
  else
    Result := SRes(@SVerbFieldList);
end;

function DataSetVerbIcon(AIndex: Integer): string;
begin
  if AIndex = 0 then
    Result := 'layout'
  else
    Result := 'field-text';
end;

procedure ExecuteSourceVerb(ADesigner: TFormDesigner; ASource: TDataSource; AIndex: Integer);
begin
  if ASource.DataSet = nil then
  begin
    ShowMessage(SRes(@SNoDataSet));
    Exit;
  end;
  if Length(FieldSpecsOf(ASource.DataSet)) = 0 then
  begin
    ShowMessage(SRes(@SNoFields));
    Exit;
  end;
  if AIndex = 0 then
    TScreenWizardDialog.Execute(ADesigner, ASource)
  else
    TFieldListDialog.Execute(ADesigner, ASource);
end;

procedure ExecuteDataSetVerb(ADesigner: TFormDesigner; ADataSet: TDataSet; AIndex: Integer);
begin
  { the fields first: a data source made for a data set that cannot give any would be left behind }
  if Length(FieldSpecsOf(ADataSet)) = 0 then
  begin
    ShowMessage(SRes(@SNoFields));
    Exit;
  end;
  var Source: TDataSource := nil;
  for var I := 0 to ADesigner.Form.ComponentCount - 1 do
    if (ADesigner.Form.Components[I] is TDataSource) and (TDataSource(ADesigner.Form.Components[I]).DataSet = ADataSet) then
    begin
      Source := TDataSource(ADesigner.Form.Components[I]);
      Break;
    end;
  if Source = nil then
  begin
    Source := ADesigner.AddComponent(TDataSource, 16, 16) as TDataSource;
    Source.DataSet := ADataSet;
    ADesigner.Modified;
  end;
  ExecuteSourceVerb(ADesigner, Source, AIndex);
end;

function TDataSourceEditor.GetVerbCount: Integer;
begin
  Result := DataSetVerbCount;
end;

function TDataSourceEditor.GetVerb(AIndex: Integer): string;
begin
  Result := DataSetVerbName(AIndex);
end;

function TDataSourceEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := DataSetVerbIcon(AIndex);
end;

procedure TDataSourceEditor.ExecuteVerb(AIndex: Integer);
begin
  ExecuteSourceVerb(Designer, TDataSource(Component), AIndex);
end;

initialization
  Strings_[0].Res := @SVerbFieldList; Strings_[0].Name := 'SVerbFieldList';
  Strings_[1].Res := @SVerbScreenWizard; Strings_[1].Name := 'SVerbScreenWizard';
  Strings_[2].Res := @SNoDataSet; Strings_[2].Name := 'SNoDataSet';
  Strings_[3].Res := @SNoFields; Strings_[3].Name := 'SNoFields';
  Strings_[4].Res := @SFieldListTitle; Strings_[4].Name := 'SFieldListTitle';
  Strings_[5].Res := @SWizardTitle; Strings_[5].Name := 'SWizardTitle';
  Strings_[6].Res := @SColField; Strings_[6].Name := 'SColField';
  Strings_[7].Res := @SColType; Strings_[7].Name := 'SColType';
  Strings_[8].Res := @SColCaption; Strings_[8].Name := 'SColCaption';
  Strings_[9].Res := @SCaptionLabel; Strings_[9].Name := 'SCaptionLabel';
  Strings_[10].Res := @SPlaceOnForm; Strings_[10].Name := 'SPlaceOnForm';
  Strings_[11].Res := @SApply; Strings_[11].Name := 'SApply';
  Strings_[12].Res := @SClose; Strings_[12].Name := 'SClose';
  Strings_[13].Res := @SMake; Strings_[13].Name := 'SMake';
  Strings_[14].Res := @SCancel; Strings_[14].Name := 'SCancel';
  Strings_[15].Res := @STemplate; Strings_[15].Name := 'STemplate';
  Strings_[16].Res := @STplGrid; Strings_[16].Name := 'STplGrid';
  Strings_[17].Res := @STplForm; Strings_[17].Name := 'STplForm';
  Strings_[18].Res := @STplMasterDetail; Strings_[18].Name := 'STplMasterDetail';
  Strings_[19].Res := @SNavigator; Strings_[19].Name := 'SNavigator';
  Strings_[20].Res := @STwoColumns; Strings_[20].Name := 'STwoColumns';
  Strings_[21].Res := @SNoCaptionStore; Strings_[21].Name := 'SNoCaptionStore';
  Strings_[22].Res := @SPlaced; Strings_[22].Name := 'SPlaced';
  SCRegisterResStrings('Vcl.Db.Design', Strings_);

finalization
  SCUnregisterResStrings(Strings_);

end.
