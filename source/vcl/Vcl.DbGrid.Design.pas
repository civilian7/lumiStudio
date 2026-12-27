unit Vcl.DbGrid.Design;

{ TDBGrid's component editor, in the design package dclvcldb: the grid's verbs, then the columns made from the data
  set's fields (those it has no column for yet), then the data set's screen wizard and field list. }

interface

{$REGION 'uses'}
uses
  Vcl.Grid.Design;
{$ENDREGION}

type
  TDBGridEditor = class(TGridEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Math,
  System.SysUtils,
  System.Lang,
  Data.DB,
  Vcl.Dialogs,
  Vcl.Grid,
  Vcl.DBGrids,
  Vcl.DbMapping,
  Vcl.Db.Design,
  Vcl.WinControls;   { last: the helper the designer's own units use }
{$ENDREGION}

resourcestring
  SVerbFieldColumns = '필드로 열 만들기';
  SNoGridDataSet = '그리드의 DataSource 에 데이터셋이 연결되어 있지 않습니다.';
  SNoGridFields = '데이터셋에 필드가 없습니다.';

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

function TDBGridEditor.GetVerbCount: Integer;
begin
  Result := inherited GetVerbCount + 1 + DataSetVerbCount;
end;

function TDBGridEditor.GetVerb(AIndex: Integer): string;
begin
  var Own := inherited GetVerbCount;
  if AIndex < Own then
    Result := inherited GetVerb(AIndex)
  else if AIndex = Own then
    Result := SRes(@SVerbFieldColumns)
  else
    Result := DataSetVerbName(AIndex - Own - 1);
end;

function TDBGridEditor.GetVerbIcon(AIndex: Integer): string;
begin
  var Own := inherited GetVerbCount;
  if AIndex < Own then
    Result := inherited GetVerbIcon(AIndex)
  else if AIndex = Own then
    Result := 'columns'
  else
    Result := DataSetVerbIcon(AIndex - Own - 1);
end;

procedure TDBGridEditor.ExecuteVerb(AIndex: Integer);
begin
  var Own := inherited GetVerbCount;
  if AIndex < Own then
  begin
    inherited ExecuteVerb(AIndex);
    Exit;
  end;
  var Grid := TCustomDBGrid(Component);
  if (Grid.DataSource = nil) or (Grid.DataSource.DataSet = nil) then
  begin
    ShowMessage(SRes(@SNoGridDataSet));
    Exit;
  end;
  var DataSet := Grid.DataSource.DataSet;
  if AIndex > Own then
  begin
    ExecuteDataSetVerb(Designer, DataSet, AIndex - Own - 1);
    Exit;
  end;

  var Specs := FieldSpecsOf(DataSet);
  if Length(Specs) = 0 then
  begin
    ShowMessage(SRes(@SNoGridFields));
    Exit;
  end;
  var Added := 0;
  Grid.Columns.BeginUpdate;
  try
    for var Spec in Specs do
    begin
      var Exists := False;
      for var I := 0 to Grid.Columns.Count - 1 do
        if SameText(Grid.Columns[I].DataField, Spec.Name) then
          Exists := True;
      if Exists then
        Continue;
      var Column := Grid.Columns.AddColumn(Spec.DisplayName, ColumnWidthFor(Spec));
      Column.DataField := Spec.Name;
      Column.ReadOnly := Spec.ReadOnly;
      var ColumnType: TColumnType;
      var EditorKind: TEditorKind;
      MapFieldTypeToEditor(Spec.DataType, ColumnType, EditorKind);
      Column.ColumnType := ColumnType;
      Column.EditorKind := EditorKind;
      Inc(Added);
    end;
  finally
    Grid.Columns.EndUpdate;
  end;
  if Added > 0 then
    Designer.Modified;
end;

end.
