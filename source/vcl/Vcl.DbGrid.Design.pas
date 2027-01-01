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
  System.SysUtils,
  System.Lang,
  Data.DB,
  Vcl.Dialogs,
  Vcl.DBGrids,
  Vcl.Db.Design,
  Vcl.WinControls;   { last: the helper the designer's own units use }
{$ENDREGION}

resourcestring
  SVerbFieldColumns = '필드로 열 만들기';
  SNoGridDataSet = '그리드의 DataSource 에 데이터셋이 연결되어 있지 않습니다.';
  SNoGridFields = '데이터셋에 필드가 없습니다.';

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
  var Specs: TFieldSpecs := nil;
  if (Grid.DataSource = nil) or not UseDataSetOf(Designer, Grid.DataSource,
    procedure(ADataSet: TDataSet; AInModule: Boolean)
    begin
      Specs := FieldSpecsOf(ADataSet);
    end) then
  begin
    ShowMessage(SRes(@SNoGridDataSet));
    Exit;
  end;
  if AIndex > Own then
  begin
    if Assigned(Grid.DataSource.DataSet) then
      ExecuteDataSetVerb(Designer, Grid.DataSource.DataSet, AIndex - Own - 1)
    else
      { a module's: the grid's data source is what the verbs work on }
      ExecuteSourceVerb(Designer, Grid.DataSource, AIndex - Own - 1);
    Exit;
  end;

  if Length(Specs) = 0 then
  begin
    ShowMessage(SRes(@SNoGridFields));
    Exit;
  end;
  if AddFieldColumns(Grid, Specs) > 0 then
    Designer.Modified;
end;

end.
