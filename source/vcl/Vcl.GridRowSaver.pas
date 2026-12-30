/// <summary>Saving several records edited at once by a data grid: all are saved or none is changed.</summary>
/// <remarks>
///   Done only when the dataset answers through <c>IRowBatch</c> that it can roll everything back. The grid does not
///   know what that dataset is. <c>TDBGrid</c> and <c>TDBBandGrid</c> call it from <c>TCustomGrid.WriteRows</c>.
/// </remarks>
unit Vcl.GridRowSaver;

interface

{$REGION 'uses'}
uses
  Vcl.Grid,
  Vcl.GridDataBinder;
{$ENDREGION}

/// <summary>Takes over writes that touch two or more rows. The meaning is the same as <c>TCustomGrid.WriteRows</c>.</summary>
/// <param name="AOnConfirm">If given, this is asked instead of the confirmation window.</param>
/// <param name="AAsk">Whether it may ask with a window when there is no handler. If False, raises an exception without saving.</param>
/// <exception cref="EGridRowsNotSaved">When not saved, or when it failed and everything was rolled back.</exception>
function SaveGridRows(AGrid: TCustomGrid; ABinder: TGridDataBinder; AOnConfirm: TGridConfirmSaveRowsEvent;
  var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer; AAsk: Boolean;
  out AChanged: Integer): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  System.Hash,
  System.SysUtils,
  System.UITypes,
  Data.DB,
  Data.RowBatch,
  System.DataBinding,
  System.Lang,
  System.Log,
  Vcl.Base.Controls,
  Vcl.Base.Dialogs,
  Vcl.DataSetBinding,
  Vcl.DbMapping,
  Vcl.WinForms;
{$ENDREGION}

type
  { protected 메서드를 부르는 자리 }
  TGridAccess = class(TCustomGrid);

  { 고칠 레코드 하나 }
  TRowWrite = record
    DataRow: Integer;
    ViewRow: Integer;
    Cells: TArray<TGridCellWrite>;
    OldTexts: TArray<string>;
    Bookmark: TBookmark;
    { 물어보는 동안 레코드가 바뀌었는지 보는 값 }
    Print: Cardinal;
  end;

  TGridRowSaver = class
  strict private
    FGrid: TGridAccess;
    FBinder: TGridDataBinder;
    FDataSet: TDataSet;
    FBatch: IRowBatch;
    FRows: TArray<TRowWrite>;
    FRefused: TArray<TGridRefusedCell>;
    FDroppedLines: Integer;
    { 데이터셋이 고치고 있는 레코드에 아직 저장하지 않은 값이 있다 }
    FPending: Boolean;

    function  CellError(const ACell: TGridCellWrite): string;
    function  ConfirmText: string;
    procedure Fail(const AText: string; AViewRow: Integer = -1);
    function  Print: Cardinal;
    procedure Plan(const ACells: TArray<TGridCellWrite>);
    procedure TakeRecords;
    procedure CheckRecords;
    procedure StorePending;
    procedure WriteRow(const ARow: TRowWrite);
    procedure StoreRows;
    procedure NotifyCommitted;
  public
    function  Run(AGrid: TCustomGrid; ABinder: TGridDataBinder; AOnConfirm: TGridConfirmSaveRowsEvent;
      var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer; AAsk: Boolean;
      out AChanged: Integer): Boolean;
  end;

function SaveGridRows(AGrid: TCustomGrid; ABinder: TGridDataBinder; AOnConfirm: TGridConfirmSaveRowsEvent;
  var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer; AAsk: Boolean;
  out AChanged: Integer): Boolean;
begin
  var LSaver := TGridRowSaver.Create;
  try
    Result := LSaver.Run(AGrid, ABinder, AOnConfirm, ACells, ARefused, ADroppedLines, AAsk, AChanged);
  finally
    LSaver.Free;
  end;
end;

{ 처리기가 Abort 했으면 적힌 까닭이 없다 }
function ReasonOf(AError: Exception): string;
begin
  Result := if AError is EAbort then SLangDef('grid.rows.aborted', '프로그램이 저장을 취소했습니다.') else AError.Message;
end;

{$REGION 'TGridRowSaver'}

procedure TGridRowSaver.Fail(const AText: string; AViewRow: Integer);
begin
  raise EGridRowsNotSaved.Create(AText, FRefused, FDroppedLines, AViewRow);
end;

function TGridRowSaver.CellError(const ACell: TGridCellWrite): string;
begin
  var LIndex := FBinder.FieldIndexOfColumn(ACell.Col);
  var LField := if LIndex >= 0 then FDataSet.Fields[LIndex] else nil;
  if (LField = nil) or LField.ReadOnly or (LField.FieldKind <> fkData) or not FDataSet.CanModify or
    FGrid.CellWriteBlocked(ACell.Col, ACell.DataRow) then
  begin
    Exit(SLangDef('grid.edit.readonly', '읽기 전용입니다.'));
  end;

  if FGrid.AcceptsText(ACell.Col, ACell.DataRow, ACell.Value, Result) then
  begin
    Result := FieldTextError(LField, FGrid.Columns[ACell.Col].ColumnType, ACell.Value, FormatSettings);
  end;
end;

{ 값이 달라지는 셀만 레코드별로 모은다 }
procedure TGridRowSaver.Plan(const ACells: TArray<TGridCellWrite>);
begin
  FRows := nil;
  FRefused := nil;

  var LSame: TArray<Boolean>;
  var LOld: TArray<string>;
  SetLength(LSame, Length(ACells));
  SetLength(LOld, Length(ACells));

  { 편집 중에는 다른 레코드를 읽을 수 없다. 그때는 달라지는 것으로 보고, 저장한 뒤 다시 센다. }
  var LCurrent := DataSetCurrentRow(FDataSet);
  var LCursor := FBinder.Cursor;
  LCursor.BeginScan;
  try
    for var I := 0 to High(ACells) do
    begin
      if not FPending or (ACells[I].DataRow = LCurrent) then
      begin
        LOld[I] := FGrid.Cells[ACells[I].Col, ACells[I].DataRow];
        LSame[I] := (LOld[I] = ACells[I].Value) or
          ((ACells[I].Text <> '') and (FGrid.CellCopyText(ACells[I].Col, ACells[I].DataRow) = ACells[I].Text));
      end;
    end;
  finally
    LCursor.EndScan;
  end;

  { 앱의 검증은 훑는 동안이 아니라 현재 레코드가 제자리인 때 부른다 }
  var LRows := autofree TList<TRowWrite>.Create;
  var LRefused := autofree TList<TGridRefusedCell>.Create;
  var LRow := Default(TRowWrite);
  LRow.DataRow := -1;
  for var I := 0 to High(ACells) do
  begin
    if LSame[I] then
    begin
      Continue;
    end;

    var LError := CellError(ACells[I]);
    if LError <> '' then
    begin
      var LCell: TGridRefusedCell;
      LCell.Col := ACells[I].Col;
      LCell.DataRow := ACells[I].DataRow;
      LCell.ViewRow := ACells[I].ViewRow;
      LCell.Text := ACells[I].Text;
      LCell.Reason := LError;
      LRefused.Add(LCell);

      Continue;
    end;

    if LRow.DataRow <> ACells[I].DataRow then
    begin
      if LRow.DataRow >= 0 then
      begin
        LRows.Add(LRow);
      end;

      LRow := Default(TRowWrite);
      LRow.DataRow := ACells[I].DataRow;
      LRow.ViewRow := ACells[I].ViewRow;
    end;

    LRow.Cells := LRow.Cells + [ACells[I]];
    LRow.OldTexts := LRow.OldTexts + [LOld[I]];
  end;

  if LRow.DataRow >= 0 then
  begin
    LRows.Add(LRow);
  end;

  FRows := LRows.ToArray;
  FRefused := LRefused.ToArray;
end;

function TGridRowSaver.ConfirmText: string;
begin
  Result := Format(if FBatch.RowBatchStores then
    SLangDef('grid.rows.confirm.save', '%d개 행을 수정해 저장합니다. 계속하시겠습니까?')
    else SLangDef('grid.rows.confirm.change', '%d개 행을 수정합니다. 계속하시겠습니까?'), [Length(FRows)]);

  if FPending then
  begin
    Result := Result + sLineBreak + SLangDef('grid.rows.confirm.pending', '지금 편집 중인 행을 먼저 저장합니다.');
  end;

  if FRefused <> nil then
  begin
    Result := Result + sLineBreak + sLineBreak +
      Format(SLangDef('grid.rows.confirm.refused', '다음 셀 %d개는 바꾸지 않습니다.'), [Length(FRefused)]) +
      FGrid.RefusedList(FRefused, False);
  end;

  if FDroppedLines > 0 then
  begin
    Result := Result + sLineBreak + sLineBreak +
      Format(SLangDef('grid.rows.confirm.dropped', '행이 모자라 %d줄은 붙여넣지 않습니다.'), [FDroppedLines]);
  end;
end;

function TGridRowSaver.Print: Cardinal;
begin
  var LHash := THashBobJenkins.Create;
  for var I := 0 to FDataSet.FieldCount - 1 do
  begin
    { 계산 필드는 다른 레코드에 따라 달라질 수 있고, 큰 값은 읽는 데 오래 걸린다 }
    var LField := FDataSet.Fields[I];
    if (LField.FieldKind = fkData) and not LField.IsBlob and not (LField is TDataSetField) then
    begin
      LHash.Update(if LField.IsNull then #1 else LField.AsString);
      LHash.Update(#0);
    end;
  end;

  Result := Cardinal(LHash.HashAsInteger);
end;

{ 쓰는 동안 정렬과 필터가 행의 자리를 바꾼다. 자리 번호가 아니라 책갈피로 레코드를 잡아 둔다. }
procedure TGridRowSaver.TakeRecords;
begin
  var LCursor := FBinder.Cursor;
  LCursor.BeginScan;
  try
    for var I := 0 to High(FRows) do
    begin
      LCursor.MoveTo(FRows[I].DataRow);
      if DataSetCurrentRow(FDataSet) <> FRows[I].DataRow then
      begin
        Fail(SLangDef('grid.rows.changed', '그사이 자료가 바뀌어 저장하지 않았습니다. 다시 시도하십시오.'), FRows[I].ViewRow);
      end;

      FRows[I].Bookmark := FDataSet.Bookmark;
      FRows[I].Print := Print;
    end;
  finally
    LCursor.EndScan;
  end;
end;

procedure TGridRowSaver.CheckRecords;
begin
  var LCursor := FBinder.Cursor;
  if LCursor = nil then
  begin
    Fail(SLangDef('grid.rows.changed', '그사이 자료가 바뀌어 저장하지 않았습니다. 다시 시도하십시오.'));
  end;

  LCursor.BeginScan;
  try
    for var LRow in FRows do
    begin
      var LSame := FDataSet.BookmarkValid(LRow.Bookmark);
      if LSame then
      begin
        FDataSet.GotoBookmark(LRow.Bookmark);
        LSame := Print = LRow.Print;
      end;

      if not LSame then
      begin
        Fail(SLangDef('grid.rows.changed', '그사이 자료가 바뀌어 저장하지 않았습니다. 다시 시도하십시오.'), LRow.ViewRow);
      end;
    end;
  finally
    LCursor.EndScan;
  end;
end;

{ 편집 중이던 레코드는 행을 떠날 때처럼 따로 저장한다. 묶음에 넣으면 실패했을 때 사용자가 친 값도 함께 사라진다.
  저장이 거부되면 예외가 나가고 레코드는 편집 중인 채다. }
procedure TGridRowSaver.StorePending;
begin
  var LRecNo := FDataSet.RecNo;
  var LCount := FDataSet.RecordCount;
  FDataSet.Post;
  FPending := False;

  if (FDataSet.State <> dsBrowse) or (FDataSet.RecNo <> LRecNo) or (FDataSet.RecordCount <> LCount) then
  begin
    Fail(SLangDef('grid.rows.moved', '편집 중이던 행을 저장하면서 행의 차례가 바뀌었습니다. 다른 행은 바꾸지 않았습니다. 다시 시도하십시오.'));
  end;
end;

procedure TGridRowSaver.WriteRow(const ARow: TRowWrite);
begin
  { 앞의 행을 저장하던 처리기가 이 행을 지웠거나 필터 밖으로 보냈다 }
  if not FDataSet.BookmarkValid(ARow.Bookmark) then
  begin
    DatabaseError(SLangDef('grid.rows.gone', '행이 더 이상 없습니다.'));
  end;

  FDataSet.GotoBookmark(ARow.Bookmark);
  FDataSet.Edit;

  var LCursor := FBinder.Cursor;
  for var LCell in ARow.Cells do
  begin
    { 필드의 처리기가 레코드를 저장하거나 취소했으면 다음 값이 어디로 갈지 알 수 없다 }
    if FDataSet.State <> dsEdit then
    begin
      Abort;
    end;

    var LBinding := LCursor.BindFieldAt(DataSetCurrentRow(FDataSet), FBinder.FieldIndexOfColumn(LCell.Col));
    if not LBinding.BeginEdit then
    begin
      DatabaseError(SLangDef('grid.edit.readonly', '읽기 전용입니다.'));
    end;

    AssignBindingFromText(LBinding, FGrid.Columns[LCell.Col].ColumnType, LCell.Value, FormatSettings);
  end;

  if FDataSet.State <> dsEdit then
  begin
    Abort;
  end;

  FDataSet.Post;
  if FDataSet.State <> dsBrowse then
  begin
    Abort;
  end;

  FBatch.CheckRowBatch;
end;

procedure TGridRowSaver.StoreRows;
begin
  var LCursorShape := Screen.Cursor;
  var LHome := FDataSet.Bookmark;
  var LTopRow := FGrid.TopRow;
  var LCol := FGrid.Col;
  var LProblem := '';
  var LProblemRow := -1;

  Screen.Cursor := crHourGlass;
  FDataSet.DisableControls;
  try
    var LStarted := False;
    try
      FBatch.BeginRowBatch;
      LStarted := True;

      for var I := 0 to High(FRows) do
      begin
        LProblemRow := FRows[I].ViewRow;
        WriteRow(FRows[I]);
      end;

      LProblemRow := -1;
      LStarted := False;   { 확정이 실패하면 데이터셋이 스스로 되돌린다 }
      FBatch.CommitRowBatch;
    except
      on E: Exception do
      begin
        LProblem := ReasonOf(E);
        if E is ERowBatchUnknown then
        begin
          LProblemRow := -2;
        end;

        TLog.Instance.Warn(Format('여러 행 저장 실패 — 모두 되돌립니다(%s: %s)', [E.ClassName, E.Message]), 'DBGRID');

        if LStarted then
        begin
          try
            FBatch.RollbackRowBatch;
          except
            on EBack: Exception do
            begin
              LProblem := Format(SLangDef('grid.rows.rollback.failed', '%s 되돌리지도 못했습니다: %s'), [LProblem, EBack.Message]);
              LProblemRow := -2;
            end;
          end;
        end;
      end;
    end;

    if FDataSet.Active and (LHome <> nil) and FDataSet.BookmarkValid(LHome) then
    begin
      FDataSet.GotoBookmark(LHome);
    end;
  finally
    FDataSet.EnableControls;
    Screen.Cursor := LCursorShape;
  end;

  if FGrid.Col <> LCol then
  begin
    FGrid.Col := LCol;
  end;

  if FGrid.TopRow <> LTopRow then
  begin
    FGrid.TopRow := LTopRow;
  end;

  if LProblem = '' then
  begin
    Exit;
  end;

  { 바뀐 행이 없다고 말할 수 없다 }
  if LProblemRow = -2 then
  begin
    Fail(LProblem);
  end;

  if LProblemRow >= 0 then
  begin
    Fail(Format(SLangDef('grid.rows.failed.row', '%d행을 저장하지 못해 아무 행도 바꾸지 않았습니다. %s'),
      [LProblemRow + 1, LProblem]), LProblemRow);
  end;

  Fail(Format(SLangDef('grid.rows.failed', '저장하지 못해 아무 행도 바꾸지 않았습니다. %s'), [LProblem]));
end;

{ 모두 확정된 뒤에만 알린다 }
procedure TGridRowSaver.NotifyCommitted;
begin
  var LCursor := FBinder.Cursor;
  if (LCursor = nil) or ((FGrid.ChangeTracker = nil) and not Assigned(FGrid.OnEditCommitted)) then
  begin
    Exit;
  end;

  LCursor.BeginScan;
  try
    { 정렬이 바뀌었을 수 있다 — 바뀐 뒤의 자리로 알린다 }
    for var I := 0 to High(FRows) do
    begin
      FRows[I].DataRow := -1;
      if FDataSet.BookmarkValid(FRows[I].Bookmark) then
      begin
        FDataSet.GotoBookmark(FRows[I].Bookmark);
        FRows[I].DataRow := DataSetCurrentRow(FDataSet);
      end;
    end;
  finally
    LCursor.EndScan;
  end;

  for var LRow in FRows do
  begin
    { 필터에서 빠져 보이지 않는 행에는 알릴 번호가 없다 }
    if LRow.DataRow < 0 then
    begin
      Continue;
    end;

    for var I := 0 to High(LRow.Cells) do
    begin
      if FGrid.ChangeTracker <> nil then
      begin
        FGrid.ChangeTracker.TrackCellChange(LRow.Cells[I].Col, LRow.DataRow, LRow.OldTexts[I], LRow.Cells[I].Value);
      end;

      FGrid.DoEditCommitted(LRow.Cells[I].Col, LRow.DataRow, LRow.OldTexts[I], LRow.Cells[I].Value);
    end;
  end;
end;

function TGridRowSaver.Run(AGrid: TCustomGrid; ABinder: TGridDataBinder; AOnConfirm: TGridConfirmSaveRowsEvent;
  var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer; AAsk: Boolean;
  out AChanged: Integer): Boolean;
begin
  AChanged := 0;
  FGrid := TGridAccess(AGrid);
  FBinder := ABinder;
  FDroppedLines := ADroppedLines;

  { 고칠 수 없는 그리드면 한 셀씩 쓰는 길도 아무것도 하지 않는다 }
  if (FBinder.Cursor = nil) or not (dgEditing in FBinder.Options) or (goReadOnly in FGrid.Options) then
  begin
    Exit(False);
  end;

  FDataSet := FBinder.DataSource.DataSet;
  if FDataSet.State = dsInsert then
  begin
    Fail(SLangDef('grid.rows.inserting', '새 행을 입력하는 중입니다. 새 행을 저장하거나 취소한 뒤 다시 시도하십시오.'));
  end;

  FPending := (FDataSet.State = dsEdit) and FDataSet.Modified;
  if (FDataSet.State = dsEdit) and not FPending then
  begin
    FDataSet.Cancel;
  end;

  Plan(ACells);

  { 바뀌는 행이 하나 이하면 평소의 편집이다 — 저장은 행을 떠날 때 한다 }
  if Length(FRows) <= 1 then
  begin
    ACells := if FRows = nil then nil else FRows[0].Cells;
    ARefused := FRefused;

    Exit(False);
  end;

  var LError := RowBatchErrorOf(FDataSet, FBatch);
  if LError <> '' then
  begin
    Fail(Format(SLangDef('grid.rows.failed', '저장하지 못해 아무 행도 바꾸지 않았습니다. %s'), [LError]));
  end;

  if not FPending then
  begin
    TakeRecords;
  end;

  var LCurrent := FDataSet.RecNo;
  var LCount := FDataSet.RecordCount;
  var LSave := False;
  if Assigned(AOnConfirm) then
  begin
    AOnConfirm(FGrid, Length(FRows), FRefused, FDroppedLines, LSave);
  end
  else
  if AAsk then
  begin
    { 엑셀에서처럼 붙여넣고 Enter 를 치는 손이 저장을 고르지 않게 한다 — 저장한 뒤에는 되돌릴 수 없다 }
    LSave := ShowMessageBox(ConfirmText, mkConfirmation, [mbnYes, mbnNo], SLangDef('grid.rows.confirm.title', '여러 행 저장'),
      [mbnNo]) = Integer(mrYes);
  end
  else
  begin
    Fail(Format(SLangDef('grid.rows.unconfirmed',
      '%d개 행을 저장하는 일이라 아무 행도 바꾸지 않았습니다. 코드에서 저장하려면 OnConfirmSaveRows 에서 ASave 를 True 로 하십시오.'),
      [Length(FRows)]));
  end;

  Result := True;
  if not LSave then
  begin
    Exit;
  end;

  { 창이 떠 있는 동안에도 타이머는 돈다 }
  if (FBinder.DataSource = nil) or (FBinder.DataSource.DataSet <> FDataSet) or not FDataSet.Active or
    ((FDataSet.State = dsEdit) <> FPending) or (FDataSet.State = dsInsert) or
    (FPending and ((FDataSet.RecNo <> LCurrent) or (FDataSet.RecordCount <> LCount))) then
  begin
    Fail(SLangDef('grid.rows.changed', '그사이 자료가 바뀌어 저장하지 않았습니다. 다시 시도하십시오.'));
  end;

  if FPending then
  begin
    var LConfirmed := Length(FRefused);
    StorePending;
    Plan(ACells);

    { 확인할 때 보이지 않던 거절이 생겼다 }
    if Length(FRefused) > LConfirmed then
    begin
      Fail(FGrid.RefusedText(FRefused, False));
    end;

    if FRows = nil then
    begin
      Exit;
    end;

    TakeRecords;
  end
  else
  begin
    CheckRecords;
  end;

  StoreRows;

  for var LRow in FRows do
  begin
    Inc(AChanged, Length(LRow.Cells));
  end;

  NotifyCommitted;
end;

{$ENDREGION}

end.
