unit Vcl.Db.Design;

{ A data source's design-time screen tools, in the design package dclvcldb: the field list (each field's display
  name, the fields put on the form as labelled inputs) and the screen wizard (a list, an input form or both in one
  of several layouts, made from a data set's fields). Both work on the data set the data source names, also one of a
  data module (DataSet = ShopModule.Customers: the module is read while its fields are); the controls they make are
  the platform's data controls (Vcl.DbFieldControls picks the one a field type wants).

  The display name is the field's DisplayLabel; a data set that keeps FieldLabels (the memory data sets, so a name
  survives the fields being made again each time the set opens) gets it there too. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Data.DB,
  Vcl.DBGrids,
  Vcl.Designer;
{$ENDREGION}

type
  { the layouts the screen wizard makes: a list, inputs, the list above or left of the inputs, or each on a tab }
  TScreenTemplate = (stGrid, stForm, stListAbove, stListBeside, stTabs);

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

type
  { what a statement does, as far as its words tell }
  TSqlUse = (suReads, suEmpty, suManyStatements, suNotSelect, suWrites);

{ What ASql does: suReads for one SELECT (or WITH) without a word that changes anything, the only kind run at design
  time. AWord: the word that changes something, in lower case, for suWrites ('with x as (...) delete ...') }
function SqlUseOf(const ASql: string; out AWord: string): TSqlUse;

{ The fields of the data set: its fields when it has them, else - a closed query that reads only - those it has when
  opened for a moment, else its field definitions, which a query keeps from the statement it ran last. Empty when there
  are none; FieldsError says why when opening failed }
function FieldSpecsOf(ADataSet: TDataSet): TFieldSpecs;

var
  { what the last FieldSpecsOf could not open the data set for ('' nothing) }
  FieldsError: string;

const
  DataSetVerbCount = 2;

{ the screen wizard's (0) and the field list's (1) verb on a data set: the form's data source on it, else a new one }
function DataSetVerbName(AIndex: Integer): string;
function DataSetVerbIcon(AIndex: Integer): string;
procedure ExecuteDataSetVerb(ADesigner: TFormDesigner; ADataSet: TDataSet; AIndex: Integer);
{ the same two verbs on a data source, whose data set may be a data module's }
procedure ExecuteSourceVerb(ADesigner: TFormDesigner; ASource: TDataSource; AIndex: Integer);

{ Runs AUse with ASource's data set: its own, or the one of a data module it names, which is loaded for the time
  of the call (AInModule). False: the source names none }
function UseDataSetOf(ADesigner: TFormDesigner; ASource: TDataSource;
  const AUse: TProc<TDataSet, Boolean>): Boolean;

{ a grid column for each field the grid has none for yet; how many were added }
function AddFieldColumns(AGrid: TCustomDBGrid; const ASpecs: TFieldSpecs): Integer;

{ The screen the wizard makes on ADesigner's form, which is widened when the layout needs it: ASpecs the fields, in
  the order they are shown; ADataSetName the base of the components' names; ANavigator a data navigator on top;
  AColumns the columns of inputs }
procedure MakeScreen(ADesigner: TFormDesigner; ASource: TDataSource; ATemplate: TScreenTemplate;
  const ADataSetName: string; const ASpecs: TFieldSpecs; ANavigator: Boolean; AColumns: Integer);

implementation

{$REGION 'uses'}
uses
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
  Vcl.ScrollBox,
  Vcl.Splitter,
  Vcl.Grid,
  Vcl.DbMapping,
  Vcl.PageControl,
  Vcl.FormFile,
  Vcl.Base.ExtCtrls,
  Vcl.Panel,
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
  STplListAbove = '목록 위, 입력 아래';
  SNavigator = '맨 위에 데이터 내비게이터';
  SInputColumns = '입력 칸 열 수';
  STplListBeside = '목록 왼쪽, 입력 오른쪽';
  STplTabs = '탭(목록 / 상세)';
  SUp = '위로';
  SDown = '아래로';
  STabList = '목록';
  STabDetail = '상세';
  SPartInput = '입력';
  SPartNavigator = '내비게이터';
  SModuleCaptions = '데이터셋이 데이터모듈에 있어 이름은 저장되지 않습니다. 폼에 놓는 컨트롤에는 쓰입니다.';
  SNoCaptionStore = '이 데이터셋에는 이름을 저장할 곳이 없습니다(FieldLabels 도, 정의된 필드도 없습니다).';
  SPlaced = '%d개 필드를 폼에 놓았습니다.';

var
  Strings_: array[0..31] of TResStringItem;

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

{ the fields as the data set has them now }
function SpecsOfFields(ADataSet: TDataSet; ALabels: TStrings): TFieldSpecs;
begin
  Result := nil;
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
    if Assigned(ALabels) and (ALabels.Values[Spec.Name] <> '') then
      Spec.Caption := ALabels.Values[Spec.Name];
    Result := Result + [Spec];
  end;
end;

function SqlUseOf(const ASql: string; out AWord: string): TSqlUse;
const
  Forbidden: array[0..18] of string = ('insert', 'update', 'delete', 'merge', 'upsert', 'drop', 'create', 'alter',
    'truncate', 'attach', 'detach', 'pragma', 'grant', 'revoke', 'exec', 'execute', 'call', 'into', 'vacuum');
begin
  AWord := '';
  var Words: TArray<string> := nil;
  var Ended := False;
  var At := 1;
  while At <= Length(ASql) do
  begin
    var Current := ASql[At];
    var Next := if At < Length(ASql) then ASql[At + 1] else #0;
    if (Current = '-') and (Next = '-') then
    begin
      while (At <= Length(ASql)) and (ASql[At] <> #10) do
        Inc(At);
    end
    else if (Current = '/') and (Next = '*') then
    begin
      Inc(At, 2);
      while (At < Length(ASql)) and not ((ASql[At] = '*') and (ASql[At + 1] = '/')) do
        Inc(At);
      Inc(At, 2);
    end
    else if Current <= ' ' then
      Inc(At)
    else if Current = ';' then
    begin
      Ended := True;
      Inc(At);
    end
    else
    begin
      if Ended then
        Exit(suManyStatements);
      { a string or a quoted name: its words are not the statement's }
      if CharInSet(Current, ['''', '"', '`', '[']) then
      begin
        var Closing: Char := if Current = '[' then ']' else Current;
        Inc(At);
        while (At <= Length(ASql)) and (ASql[At] <> Closing) do
          Inc(At);
        Inc(At);
      end
      else if CharInSet(Current, ['A'..'Z', 'a'..'z', '_']) or (Current > #127) then
      begin
        var Start := At;
        while (At <= Length(ASql)) and (CharInSet(ASql[At], ['A'..'Z', 'a'..'z', '0'..'9', '_']) or (ASql[At] > #127)) do
          Inc(At);
        Words := Words + [LowerCase(Copy(ASql, Start, At - Start))];
      end
      else
        Inc(At);
    end;
  end;

  if Length(Words) = 0 then
    Exit(suEmpty);
  if (Words[0] <> 'select') and (Words[0] <> 'with') then
    Exit(suNotSelect);
  for var Word_ in Words do
    for var Bad in Forbidden do
      if Word_ = Bad then
      begin
        AWord := Bad;
        Exit(suWrites);
      end;
  Result := suReads;
end;

{ ADataSet has a statement of its own, and running it changes nothing }
function HasReadingSql(ADataSet: TDataSet): Boolean;
begin
  Result := False;
  if not IsPublishedProp(ADataSet, 'SQL') then
    Exit;
  var Value := GetObjectProp(ADataSet, 'SQL');
  var Word_: string;
  Result := (Value is TStrings) and (SqlUseOf(TStrings(Value).Text, Word_) = suReads);
end;

{ the field definitions of a closed data set; FieldsError when they cannot be had }
function SpecsOfDefinitions(ADataSet: TDataSet; ALabels: TStrings): TFieldSpecs;
begin
  Result := nil;
  try
    ADataSet.FieldDefs.Update;
  except
    on E: Exception do
      FieldsError := E.Message;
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
    if Assigned(ALabels) then
      Spec.Caption := ALabels.Values[Spec.Name];
    Result := Result + [Spec];
  end;
end;

function FieldSpecsOf(ADataSet: TDataSet): TFieldSpecs;
begin
  Result := nil;
  FieldsError := '';
  var Labels := LabelsOf(ADataSet);
  if ADataSet.FieldCount > 0 then
    Exit(SpecsOfFields(ADataSet, Labels));

  { the definitions are the design of a set without a statement; a query's are those of the statement it ran last }
  var HasSql := IsPublishedProp(ADataSet, 'SQL');
  if not HasSql then
    Result := SpecsOfDefinitions(ADataSet, Labels);
  if (Length(Result) = 0) and not ADataSet.Active and (not HasSql or HasReadingSql(ADataSet)) then
    try
      ADataSet.Open;
      try
        Result := SpecsOfFields(ADataSet, Labels);
        FieldsError := '';
      finally
        ADataSet.Close;
      end;
    except
      on E: Exception do
        FieldsError := E.Message;
    end;
  if HasSql and (Length(Result) = 0) then
    Result := SpecsOfDefinitions(ADataSet, Labels);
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

{ AMake's changes to the form as one change: one step to undo, where each component put on would be one }
procedure AsOneChange(ADesigner: TFormDesigner; const AMake: TProc);
begin
  var Told := ADesigner.OnChange;
  ADesigner.OnChange := nil;
  try
    AMake();
  finally
    ADesigner.OnChange := Told;
    ADesigner.Modified;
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

{ the text of a field's label: an & in the field's own name is no access key }
function LabelText(const ASpec: TFieldSpec): string;
begin
  Result := if ASpec.Caption <> '' then ASpec.Caption else ASpec.Name.Replace('&', '&&');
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
    var Info := FieldControlInfoEx(Spec.DataType, Spec.Size, Spec.ReadOnly);
    var Ident := FieldIdent(Spec.Name);
    var Caption: TLabel := nil;
    { a check box's caption is its label: no label before it }
    if not Info.CaptionIsLabel then
    begin
      Caption := NewControl(ADesigner, TLabel, AParent, 'lbl' + Ident, X, Y + 3, LABEL_W, 17) as TLabel;
      Caption.Caption := LabelText(Spec);
    end;

    var Input := NewControl(ADesigner, Info.ControlClass, AParent, 'fld' + Ident, X + LABEL_W + FIELD_GAP, Y,
      Info.Width, Info.Height);
    { the label to its input: the access key goes to it, a screen reader reads the label as its name }
    if Assigned(Caption) and (Input is TWinControl) then
    begin
      Caption.FocusControl := TWinControl(Input);
      { the label stays by its input when that is moved; its width kept so that the captions line up }
      Caption.AutoSize := False;
      Caption.Width := LABEL_W;
      Caption.LabelSpacing := FIELD_GAP;
      Caption.LabelPosition := lpLeft;
    end;
    BindFieldControl(Input, ASource, Spec.Name);
    if Info.CaptionIsLabel and IsPublishedProp(Input, 'Caption') then
      SetUnicodeStrProp(Input, 'Caption', LabelText(Spec));
    if Info.Height > RowHeight then
      RowHeight := Info.Height;
  end;
  Result := Y + RowHeight;
end;

function TypeName(AType: TFieldType): string;
begin
  Result := GetEnumName(TypeInfo(TFieldType), Ord(AType));
  if Result.StartsWith('ft') then
    Result := Result.Substring(2);
end;

function UseDataSetOf(ADesigner: TFormDesigner; ASource: TDataSource;
  const AUse: TProc<TDataSet, Boolean>): Boolean;
begin
  if Assigned(ASource.DataSet) then
  begin
    AUse(ASource.DataSet, False);
    Exit(True);
  end;
  { another module's is kept as its name only }
  var Reference := FormExternalRefs.Value(ASource, 'DataSet');
  var Dot := Pos('.', Reference);
  var Found := False;
  if (Dot > 0) and Assigned(FormModuleUse) then
  begin
    var Use := AUse;
    var Name := Copy(Reference, Dot + 1, MaxInt);
    FormModuleUse(ADesigner.Form, Copy(Reference, 1, Dot - 1), procedure(AModule: TComponent)
      begin
        var Component := AModule.FindComponent(Name);
        if Component is TDataSet then
        begin
          Use(TDataSet(Component), True);
          Found := True;
        end;
      end);
  end;
  Result := Found;
end;

{ a column's width in pixels for a field: its characters, a long text field cut at 24 characters }
function ColumnWidthFor(const ASpec: TFieldSpec): Integer;
begin
  var Chars := case ASpec.DataType of
    ftString, ftWideString, ftFixedChar, ftFixedWideChar, ftGuid: Min(Max(ASpec.Size, 6), 24);
    ftBoolean: 6;
    ftDate, ftTime: 12;
    ftDateTime, ftTimeStamp: 18;
    ftMemo, ftWideMemo: 24;
    else 12;
  Result := Chars * 8 + 16;
end;

function AddFieldColumns(AGrid: TCustomDBGrid; const ASpecs: TFieldSpecs): Integer;
begin
  Result := 0;
  AGrid.Columns.BeginUpdate;
  try
    for var Spec in ASpecs do
    begin
      var Exists := False;
      for var I := 0 to AGrid.Columns.Count - 1 do
        if SameText(AGrid.Columns[I].DataField, Spec.Name) then
          Exists := True;
      if Exists then
        Continue;
      var Column := AGrid.Columns.AddColumn(Spec.DisplayName, ColumnWidthFor(Spec));
      Column.DataField := Spec.Name;
      Column.ReadOnly := Spec.ReadOnly;
      var ColumnType: TColumnType;
      var EditorKind: TEditorKind;
      MapFieldTypeToEditor(Spec.DataType, ColumnType, EditorKind);
      Column.ColumnType := ColumnType;
      Column.EditorKind := EditorKind;
      Inc(Result);
    end;
  finally
    AGrid.Columns.EndUpdate;
  end;
end;

{$REGION 'the field list'}
type
  TFieldListDialog = class(TForm)
  private
    FDesigner: TFormDesigner;
    FSource: TDataSource;
    FSpecs: TFieldSpecs;
    FDataSetName: string;
    FInModule: Boolean;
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
    class procedure Execute(ADesigner: TFormDesigner; ASource: TDataSource; const ADataSetName: string;
      const ASpecs: TFieldSpecs; AInModule: Boolean);
  end;

class procedure TFieldListDialog.Execute(ADesigner: TFormDesigner; ASource: TDataSource; const ADataSetName: string;
  const ASpecs: TFieldSpecs; AInModule: Boolean);
begin
  var Dialog := TFieldListDialog.CreateNew(nil);
  try
    Dialog.ScaleForCurrentDPI;
    Dialog.FDesigner := ADesigner;
    Dialog.FSource := ASource;
    Dialog.FDataSetName := ADataSetName;
    Dialog.FSpecs := ASpecs;
    Dialog.FInModule := AInModule;
    Dialog.Build;
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TFieldListDialog.Build;
begin
  Caption := SRes(@SFieldListTitle, [FDataSetName]);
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
  { a module's data set is gone again: nowhere to keep them }
  if FInModule then
    ShowMessage(SRes(@SModuleCaptions))
  else if WriteCaptions(FSource.DataSet, FSpecs) then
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
  AsOneChange(FDesigner, procedure
    begin
      var Box := NewControl(FDesigner, TScrollBox, FDesigner.Form, 'sb' + FieldIdent(FDataSetName), 0, 0,
        FDesigner.Form.ClientWidth, 300) as TScrollBox;
      Box.Align := alClient;
      PlaceFields(FDesigner, Box, FSource, Specs, 16, 16, 1);
    end);
  ShowMessage(SRes(@SPlaced, [Length(Specs)]));
end;
{$ENDREGION}

{$REGION 'the screen wizard'}
type
  TScreenWizardDialog = class(TForm)
  private
    FSpecs: TFieldSpecs;
    FTemplates: array[TScreenTemplate] of TRadioButton;
    FPreview: TPanel;
    FList: TListView;
    FCaptionEdit: TEdit;
    FNavigator: TCheckBox;
    FColumns: TComboBox;
    FLoading: Boolean;
    procedure Build(const ADataSetName: string);
    procedure FillList(ASelected: Integer);
    procedure KeepChecks;
    procedure MoveField(AStep: Integer);
    procedure ListSelect(ASender: TObject);
    procedure CaptionChange(ASender: TObject);
    procedure UpClick(ASender: TObject);
    procedure DownClick(ASender: TObject);
    procedure LayoutChange(ASender: TObject);
    procedure DrawPreview;
    function Template: TScreenTemplate;
    function Checked: TFieldSpecs;
  private
    FChecked: TArray<Boolean>;
  public
    class procedure Execute(ADesigner: TFormDesigner; ASource: TDataSource; const ADataSetName: string;
      const ASpecs: TFieldSpecs);
  end;

class procedure TScreenWizardDialog.Execute(ADesigner: TFormDesigner; ASource: TDataSource;
  const ADataSetName: string; const ASpecs: TFieldSpecs);
begin
  var Dialog := TScreenWizardDialog.CreateNew(nil);
  try
    Dialog.ScaleForCurrentDPI;
    Dialog.FSpecs := Copy(ASpecs);
    SetLength(Dialog.FChecked, Length(ASpecs));
    for var I := 0 to High(Dialog.FChecked) do
      Dialog.FChecked[I] := True;
    Dialog.Build(ADataSetName);
    if Dialog.ShowModal <> mrOk then
      Exit;
    var Specs := Dialog.Checked;
    if Length(Specs) > 0 then
      AsOneChange(ADesigner, procedure
        begin
          MakeScreen(ADesigner, ASource, Dialog.Template, ADataSetName, Specs, Dialog.FNavigator.Checked,
            Dialog.FColumns.ItemIndex + 1);
        end);
  finally
    Dialog.Free;
  end;
end;

procedure TScreenWizardDialog.Build(const ADataSetName: string);
begin
  Caption := SRes(@SWizardTitle, [ADataSetName]);
  Width := ScaleValue(720);
  Height := ScaleValue(580);
  BorderStyle := bsDialog;
  Position := poScreenCenter;

  var TemplateLabel := TLabel.Create(Self);
  TemplateLabel.Parent := Self;
  TemplateLabel.Caption := SRes(@STemplate);
  TemplateLabel.SetBounds(ScaleValue(12), ScaleValue(12), ScaleValue(220), ScaleValue(19));

  var Names: array[TScreenTemplate] of string;
  Names[stGrid] := SRes(@STplGrid);
  Names[stForm] := SRes(@STplForm);
  Names[stListAbove] := SRes(@STplListAbove);
  Names[stListBeside] := SRes(@STplListBeside);
  Names[stTabs] := SRes(@STplTabs);
  for var Kind := Low(TScreenTemplate) to High(TScreenTemplate) do
  begin
    var Radio := TRadioButton.Create(Self);
    Radio.Parent := Self;
    Radio.Caption := Names[Kind];
    Radio.SetBounds(ScaleValue(12), ScaleValue(36 + Ord(Kind) * 28), ScaleValue(220), ScaleValue(24));
    Radio.Checked := Kind = stGrid;
    Radio.OnClick := LayoutChange;
    FTemplates[Kind] := Radio;
  end;

  FPreview := TPanel.Create(Self);
  FPreview.Parent := Self;
  FPreview.SetBounds(ScaleValue(12), ScaleValue(188), ScaleValue(220), ScaleValue(160));

  FList := TListView.Create(Self);
  FList.Parent := Self;
  FList.ViewStyle := lvsReport;
  FList.ShowCheckBoxes := True;
  FList.Columns.Add(SRes(@SColField), 160);
  FList.Columns.Add(SRes(@SColType), 90);
  FList.Columns.Add(SRes(@SColCaption), 160);
  FList.SetBounds(ScaleValue(248), ScaleValue(12), ClientWidth - ScaleValue(260), ScaleValue(336));
  FList.OnSelect := ListSelect;

  var EditLabel := TLabel.Create(Self);
  EditLabel.Parent := Self;
  EditLabel.Caption := SRes(@SCaptionLabel);
  EditLabel.SetBounds(ScaleValue(248), ScaleValue(358), ScaleValue(260), ScaleValue(19));

  FCaptionEdit := TEdit.Create(Self);
  FCaptionEdit.Parent := Self;
  FCaptionEdit.SetBounds(ScaleValue(248), ScaleValue(380), ClientWidth - ScaleValue(448), ScaleValue(26));
  FCaptionEdit.OnChange := CaptionChange;

  var UpButton := TButton.Create(Self);
  UpButton.Parent := Self;
  UpButton.Caption := SRes(@SUp);
  UpButton.SetBounds(ClientWidth - ScaleValue(188), ScaleValue(378), ScaleValue(84), ScaleValue(30));
  UpButton.OnClick := UpClick;

  var DownButton := TButton.Create(Self);
  DownButton.Parent := Self;
  DownButton.Caption := SRes(@SDown);
  DownButton.SetBounds(ClientWidth - ScaleValue(96), ScaleValue(378), ScaleValue(84), ScaleValue(30));
  DownButton.OnClick := DownClick;

  FNavigator := TCheckBox.Create(Self);
  FNavigator.Parent := Self;
  FNavigator.Caption := SRes(@SNavigator);
  FNavigator.Checked := True;
  FNavigator.SetBounds(ScaleValue(12), ScaleValue(424), ScaleValue(300), ScaleValue(24));
  FNavigator.OnClick := LayoutChange;

  var ColumnsLabel := TLabel.Create(Self);
  ColumnsLabel.Parent := Self;
  ColumnsLabel.Caption := SRes(@SInputColumns);
  ColumnsLabel.SetBounds(ScaleValue(12), ScaleValue(459), ScaleValue(110), ScaleValue(19));

  FColumns := TComboBox.Create(Self);
  FColumns.Parent := Self;
  for var I := 1 to 3 do
    FColumns.Items.Add(IntToStr(I));
  FColumns.ItemIndex := 0;
  FColumns.SetBounds(ScaleValue(128), ScaleValue(456), ScaleValue(72), ScaleValue(26));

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

  FillList(0);
  DrawPreview;
end;

procedure TScreenWizardDialog.FillList(ASelected: Integer);
begin
  FList.Items.Clear;
  for var I := 0 to High(FSpecs) do
  begin
    var Item := FList.Items.Add(FSpecs[I].Name);
    Item.SubItems.Add(TypeName(FSpecs[I].DataType));
    Item.SubItems.Add(FSpecs[I].Caption);
    Item.Checked := FChecked[I];
  end;
  if (ASelected >= 0) and (ASelected < FList.Items.Count) then
    FList.Selected := FList.Items[ASelected];
end;

procedure TScreenWizardDialog.KeepChecks;
begin
  for var I := 0 to High(FChecked) do
    FChecked[I] := FList.Items[I].Checked;
end;

procedure TScreenWizardDialog.MoveField(AStep: Integer);
begin
  var Item := FList.Selected;
  if Item = nil then
    Exit;
  var From := Item.Index;
  var Dest := From + AStep;
  if (Dest < 0) or (Dest > High(FSpecs)) then
    Exit;
  KeepChecks;
  var Spec := FSpecs[From];
  FSpecs[From] := FSpecs[Dest];
  FSpecs[Dest] := Spec;
  var Check := FChecked[From];
  FChecked[From] := FChecked[Dest];
  FChecked[Dest] := Check;
  FillList(Dest);
end;

procedure TScreenWizardDialog.UpClick(ASender: TObject);
begin
  MoveField(-1);
end;

procedure TScreenWizardDialog.DownClick(ASender: TObject);
begin
  MoveField(1);
end;

procedure TScreenWizardDialog.ListSelect(ASender: TObject);
begin
  FLoading := True;
  try
    var Item := FList.Selected;
    FCaptionEdit.Text := if Assigned(Item) then FSpecs[Item.Index].Caption else '';
  finally
    FLoading := False;
  end;
end;

procedure TScreenWizardDialog.CaptionChange(ASender: TObject);
begin
  var Item := FList.Selected;
  if FLoading or (Item = nil) then
    Exit;
  FSpecs[Item.Index].Caption := FCaptionEdit.Text;
  Item.SubItems[1] := FCaptionEdit.Text;
end;

procedure TScreenWizardDialog.LayoutChange(ASender: TObject);
begin
  DrawPreview;
end;

function TScreenWizardDialog.Template: TScreenTemplate;
begin
  Result := stGrid;
  for var Kind := Low(TScreenTemplate) to High(TScreenTemplate) do
    if FTemplates[Kind].Checked then
      Result := Kind;
end;

{ the chosen layout as boxes with their names }
procedure TScreenWizardDialog.DrawPreview;

  procedure Part(const ACaption: string; ALeft, ATop, AWidth, AHeight: Integer);
  begin
    var Box := TPanel.Create(FPreview);
    Box.Parent := FPreview;
    Box.Caption := ACaption;
    Box.BevelOuter := bvLowered;
    Box.SetBounds(ScaleValue(ALeft), ScaleValue(ATop), ScaleValue(AWidth), ScaleValue(AHeight));
  end;

begin
  { made while the dialog is built, before the options below it }
  if FPreview = nil then
    Exit;
  while FPreview.ControlCount > 0 do
    FPreview.Controls[0].Free;
  var Top := 8;
  if Assigned(FNavigator) and FNavigator.Checked then
  begin
    Part(SRes(@SPartNavigator), 8, 8, 204, 22);
    Top := 34;
  end;
  var Room := 152 - Top;
  case Template of
    stGrid: Part(SRes(@STabList), 8, Top, 204, Room);
    stForm: Part(SRes(@SPartInput), 8, Top, 204, Room);
    stListAbove:
      begin
        Part(SRes(@STabList), 8, Top, 204, Room div 2 - 2);
        Part(SRes(@SPartInput), 8, Top + Room div 2 + 2, 204, Room - Room div 2 - 2);
      end;
    stListBeside:
      begin
        Part(SRes(@STabList), 8, Top, 90, Room);
        Part(SRes(@SPartInput), 102, Top, 110, Room);
      end;
    stTabs:
      begin
        Part(SRes(@STabList), 8, Top, 60, 22);
        Part(SRes(@STabDetail), 70, Top, 60, 22);
        Part(SRes(@STabList), 8, Top + 24, 204, Room - 24);
      end;
  end;
end;

function TScreenWizardDialog.Checked: TFieldSpecs;
begin
  Result := nil;
  for var I := 0 to High(FSpecs) do
    if FList.Items[I].Checked then
      Result := Result + [FSpecs[I]];
end;

procedure MakeScreen(ADesigner: TFormDesigner; ASource: TDataSource; ATemplate: TScreenTemplate;
  const ADataSetName: string; const ASpecs: TFieldSpecs; ANavigator: Boolean; AColumns: Integer);
const
  NAVIGATOR_H = 32;
  LIST_BESIDE_W = 360;
begin
  var Form := ADesigner.Form;
  var Ident := FieldIdent(ADataSetName);
  var Specs := ASpecs;

  { wide enough for the inputs' columns (and the list beside them) }
  var Inputs := 32 + Max(AColumns, 1) * COLUMN_W;
  var Wanted := case ATemplate of
    stGrid: 0;
    stListBeside: LIST_BESIDE_W + 5 + Inputs;
    else Inputs;
  if Form.ClientWidth < Wanted then
    Form.Width := Form.Width + Wanted - Form.ClientWidth;
  { tall enough that the inputs under a list are not cut off, up to a screen's worth }
  if ATemplate = stListAbove then
  begin
    var Rows := (Length(Specs) + Max(AColumns, 1) - 1) div Max(AColumns, 1);
    var Tall := Min(NAVIGATOR_H + 245 + 32 + Rows * 32, 720);
    if Form.ClientHeight < Tall then
      Form.Height := Form.Height + Tall - Form.ClientHeight;
  end;

  var Top := 0;
  if ANavigator then
  begin
    var Navigator := NewControl(ADesigner, TDBNavigator, Form, 'nav' + Ident, 0, 0, Form.ClientWidth,
      NAVIGATOR_H) as TDBNavigator;
    Navigator.Align := alTop;
    Navigator.Caption := '';
    Navigator.DataSource := ASource;
    Top := NAVIGATOR_H;
  end;

  var Grid := function(AParent: TControl; ATop, AWidth, AHeight: Integer; AAlign: TAlign): TDBGrid
    begin
      Result := NewControl(ADesigner, TDBGrid, AParent, 'grd' + Ident, 0, ATop, AWidth, AHeight) as TDBGrid;
      Result.Align := AAlign;
      Result.DataSource := ASource;
      AddFieldColumns(Result, Specs);
    end;
  var Inputs_ := procedure(AParent: TControl; ALeft, ATop, AWidth, AHeight: Integer)
    begin
      var Box := NewControl(ADesigner, TScrollBox, AParent, 'sb' + Ident, ALeft, ATop, AWidth, AHeight) as TScrollBox;
      Box.Align := alClient;
      PlaceFields(ADesigner, Box, ASource, Specs, 16, 16, AColumns);
    end;

  case ATemplate of
    stGrid:
      Grid(Form, Top, Form.ClientWidth, 300, alClient);
    stForm:
      Inputs_(Form, 0, Top, Form.ClientWidth, 300);
    stListAbove:
      begin
        Grid(Form, Top, Form.ClientWidth, 240, alTop);
        var Divider := NewControl(ADesigner, TSplitter, Form, 'spl' + Ident, 0, Top + 240, Form.ClientWidth, 5);
        Divider.Align := alTop;
        Inputs_(Form, 0, Top + 245, Form.ClientWidth, 200);
      end;
    stListBeside:
      begin
        Grid(Form, Top, LIST_BESIDE_W, 300, alLeft);
        var Divider := NewControl(ADesigner, TSplitter, Form, 'spl' + Ident, LIST_BESIDE_W, Top, 5, 300);
        Divider.Align := alLeft;
        Inputs_(Form, LIST_BESIDE_W + 5, Top, Form.ClientWidth - LIST_BESIDE_W - 5, 300);
      end;
    stTabs:
      begin
        var Pages := NewControl(ADesigner, TPageControl, Form, 'pc' + Ident, 0, Top, Form.ClientWidth, 300) as TPageControl;
        Pages.Align := alClient;
        var Sheet := function(const AName, ACaption: string): TPageTabSheet
          begin
            Result := TPageTabSheet.Create(Form);
            Result.Name := FreeName(ADesigner, AName);
            Pages.AddTabSheet(Result, ACaption);
          end;
        var List := Sheet('ts' + Ident + 'List', SRes(@STabList));
        var Detail := Sheet('ts' + Ident + 'Detail', SRes(@STabDetail));
        Grid(List, 0, Form.ClientWidth, 300, alClient);
        Inputs_(Detail, 0, 0, Form.ClientWidth, 300);
        Pages.ActivePage := List;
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
  { the fields first, then the dialog: a module's data set is there only while it is asked }
  var Specs: TFieldSpecs := nil;
  var DataSetName := '';
  var InModule := False;
  if not UseDataSetOf(ADesigner, ASource, procedure(ADataSet: TDataSet; AFromModule: Boolean)
    begin
      Specs := FieldSpecsOf(ADataSet);
      DataSetName := ADataSet.Name;
      InModule := AFromModule;
    end) then
  begin
    ShowMessage(SRes(@SNoDataSet));
    Exit;
  end;
  if Length(Specs) = 0 then
  begin
    ShowMessage(Trim(SRes(@SNoFields) + sLineBreak + FieldsError));
    Exit;
  end;
  if AIndex = 0 then
    TScreenWizardDialog.Execute(ADesigner, ASource, DataSetName, Specs)
  else
    TFieldListDialog.Execute(ADesigner, ASource, DataSetName, Specs, InModule);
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
  Strings_[18].Res := @STplListAbove; Strings_[18].Name := 'STplListAbove';
  Strings_[19].Res := @SNavigator; Strings_[19].Name := 'SNavigator';
  Strings_[20].Res := @SInputColumns; Strings_[20].Name := 'SInputColumns';
  Strings_[21].Res := @SNoCaptionStore; Strings_[21].Name := 'SNoCaptionStore';
  Strings_[22].Res := @SPlaced; Strings_[22].Name := 'SPlaced';
  Strings_[23].Res := @STplListBeside; Strings_[23].Name := 'STplListBeside';
  Strings_[24].Res := @STplTabs; Strings_[24].Name := 'STplTabs';
  Strings_[25].Res := @SUp; Strings_[25].Name := 'SUp';
  Strings_[26].Res := @SDown; Strings_[26].Name := 'SDown';
  Strings_[27].Res := @STabList; Strings_[27].Name := 'STabList';
  Strings_[28].Res := @STabDetail; Strings_[28].Name := 'STabDetail';
  Strings_[29].Res := @SPartInput; Strings_[29].Name := 'SPartInput';
  Strings_[30].Res := @SPartNavigator; Strings_[30].Name := 'SPartNavigator';
  Strings_[31].Res := @SModuleCaptions; Strings_[31].Name := 'SModuleCaptions';
  RegisterLangStrings('Vcl.Db.Design', Strings_);

finalization
  UnregisterLangStrings(Strings_);

end.
