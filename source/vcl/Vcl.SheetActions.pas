/// <summary>
///   Actions of <c>TSpreadsheet</c>. Cut, copy and undo are <c>TEditAction</c>, bold and alignment
///   <c>TFormatAction</c>, find <c>TFindAction</c> and zoom <c>TViewAction</c>, and they apply to spreadsheets too.
/// </summary>
unit Vcl.SheetActions;

interface

{$REGION 'uses'}
uses
  Vcl.WinControls,
  Vcl.StdActns,
  Vcl.Sheet;
{$ENDREGION}

type
  /// <summary>Spreadsheet commands. Names are stored in the form file, so add only at the end.</summary>
  TSheetCommand = (shNone, shPasteValues, shPasteFormulas, shPasteStyles, shInsertRows, shInsertColumns, shDeleteRows,
    shDeleteColumns, shClear, shHideRows, shShowRows, shHideColumns, shShowColumns, shFitRows, shFitColumns, shFillDown,
    shFillRight, shFillUp, shFillLeft, shMerge, shWrap, shAlignTop, shAlignMiddle, shAlignBottom, shBorderAll, shBorderOutline,
    shBorderThick, shBorderTop, shBorderBottom, shBorderLeft, shBorderRight, shBorderNone, shFormatCells, shFormatGeneral,
    shFormatNumber, shFormatCurrency, shFormatDate, shFormatLongDate, shFormatTime, shFormatPercent, shFormatFraction,
    shFormatScientific, shFormatText, shMoreDecimals, shLessDecimals, shSum, shAverage, shCountNumbers, shMaximum, shMinimum,
    shSortAscending, shSortDescending, shFilter, shFilterClear, shFilterApply, shTable, shTableTotals, shTableToRange, shFreeze,
    shNewSheet, shDeleteSheet, shRenameSheet, shCopySheet, shPriorSheet, shNextSheet);

  /// <summary>Action on the spreadsheet's selected cells and sheet.</summary>
  /// <remarks>The cell being typed is committed first. If a wrong formula prevents committing, nothing is done. With
  /// <c>ReadOnly</c> only sheet movement works.</remarks>
  TSheetAction = class(TControlAction)
  private
    FCommand: TSheetCommand;
    procedure SetCommand(AValue: TSheetCommand);
    function CanDo(ASheet: TSpreadsheet): Boolean;
    function IsOn(ASheet: TSpreadsheet): Boolean;
  protected
    function TargetClass: TControlClass; override;
  public
    /// <summary>True for deleting rows, columns and sheets and clearing contents.</summary>
    function NeedsChosenTarget: Boolean; override;
    function HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TSheetCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: TSheetCommand): string; static;
    /// <summary>Creates the action and links it to a button or menu item.</summary>
    class function Bind(AClient: TObject; ASheet: TSpreadsheet; ACommand: TSheetCommand): TSheetAction; static;
  published
    /// <summary>Spreadsheet command. Choosing it fills caption, hint and icon if they are empty or default.</summary>
    property Command: TSheetCommand read FCommand write SetCommand default shNone;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.UITypes,
  Data.Sheet.Types,
  Data.Sheet.Book,
  Vcl.SheetGrid;
{$ENDREGION}

const
  { as the tool bar's }
  Formats: array[shFormatGeneral..shFormatText] of string = ('General', '#,##0', '"₩"#,##0;[Red]-"₩"#,##0', 'yyyy-mm-dd',
    'yyyy"년" m"월" d"일" dddd', 'h:mm:ss', '0%', '# ?/?', '0.00E+00', '@');
  Functions: array[shSum..shMinimum] of string = ('SUM', 'AVERAGE', 'COUNT', 'MAX', 'MIN');
  Upright: array[shAlignTop..shAlignBottom] of TSheetVAlign = (vaTop, vaMiddle, vaBottom);

class function TSheetAction.CommandCaption(ACommand: TSheetCommand): string;
begin
  case ACommand of
    shPasteValues: Result := SLangDef('action.sheet.pastevalues', '값 붙여넣기');
    shPasteFormulas: Result := SLangDef('action.sheet.pasteformulas', '수식 붙여넣기');
    shPasteStyles: Result := SLangDef('action.sheet.pastestyles', '서식 붙여넣기');
    shInsertRows: Result := SLangDef('action.sheet.insertrows', '행 삽입');
    shInsertColumns: Result := SLangDef('action.sheet.insertcolumns', '열 삽입');
    shDeleteRows: Result := SLangDef('action.sheet.deleterows', '행 삭제');
    shDeleteColumns: Result := SLangDef('action.sheet.deletecolumns', '열 삭제');
    shClear: Result := SLangDef('action.sheet.clear', '내용 지우기');
    shHideRows: Result := SLangDef('action.sheet.hiderows', '행 숨기기');
    shShowRows: Result := SLangDef('action.sheet.showrows', '행 숨기기 취소');
    shHideColumns: Result := SLangDef('action.sheet.hidecolumns', '열 숨기기');
    shShowColumns: Result := SLangDef('action.sheet.showcolumns', '열 숨기기 취소');
    shFitRows: Result := SLangDef('action.sheet.fitrows', '행 높이 자동 맞춤');
    shFitColumns: Result := SLangDef('action.sheet.fitcolumns', '열 너비 자동 맞춤');
    shFillDown: Result := SLangDef('action.sheet.filldown', '아래쪽 채우기');
    shFillRight: Result := SLangDef('action.sheet.fillright', '오른쪽 채우기');
    shFillUp: Result := SLangDef('action.sheet.fillup', '위쪽 채우기');
    shFillLeft: Result := SLangDef('action.sheet.fillleft', '왼쪽 채우기');
    shMerge: Result := SLangDef('action.sheet.merge', '병합하고 가운데 맞춤');
    shWrap: Result := SLangDef('action.sheet.wrap', '자동 줄 바꿈');
    shAlignTop: Result := SLangDef('action.sheet.aligntop', '위쪽 맞춤');
    shAlignMiddle: Result := SLangDef('action.sheet.alignmiddle', '세로 가운데 맞춤');
    shAlignBottom: Result := SLangDef('action.sheet.alignbottom', '아래쪽 맞춤');
    shBorderAll: Result := SLangDef('action.sheet.borderall', '모든 테두리');
    shBorderOutline: Result := SLangDef('action.sheet.borderoutline', '바깥쪽 테두리');
    shBorderThick: Result := SLangDef('action.sheet.borderthick', '굵은 바깥쪽 테두리');
    shBorderTop: Result := SLangDef('action.sheet.bordertop', '위쪽 테두리');
    shBorderBottom: Result := SLangDef('action.sheet.borderbottom', '아래쪽 테두리');
    shBorderLeft: Result := SLangDef('action.sheet.borderleft', '왼쪽 테두리');
    shBorderRight: Result := SLangDef('action.sheet.borderright', '오른쪽 테두리');
    shBorderNone: Result := SLangDef('action.sheet.bordernone', '테두리 없음');
    shFormatCells: Result := SLangDef('action.sheet.formatcells', '셀 서식...');
    shFormatGeneral: Result := SLangDef('action.sheet.formatgeneral', '일반 형식');
    shFormatNumber: Result := SLangDef('action.sheet.formatnumber', '숫자 형식');
    shFormatCurrency: Result := SLangDef('action.sheet.formatcurrency', '통화 형식');
    shFormatDate: Result := SLangDef('action.sheet.formatdate', '날짜 형식');
    shFormatLongDate: Result := SLangDef('action.sheet.formatlongdate', '자세한 날짜 형식');
    shFormatTime: Result := SLangDef('action.sheet.formattime', '시간 형식');
    shFormatPercent: Result := SLangDef('action.sheet.formatpercent', '백분율 형식');
    shFormatFraction: Result := SLangDef('action.sheet.formatfraction', '분수 형식');
    shFormatScientific: Result := SLangDef('action.sheet.formatscientific', '지수 형식');
    shFormatText: Result := SLangDef('action.sheet.formattext', '텍스트 형식');
    shMoreDecimals: Result := SLangDef('action.sheet.moredecimals', '자릿수 늘림');
    shLessDecimals: Result := SLangDef('action.sheet.lessdecimals', '자릿수 줄임');
    shSum: Result := SLangDef('action.sheet.sum', '합계');
    shAverage: Result := SLangDef('action.sheet.average', '평균');
    shCountNumbers: Result := SLangDef('action.sheet.countnumbers', '숫자 개수');
    shMaximum: Result := SLangDef('action.sheet.maximum', '최대값');
    shMinimum: Result := SLangDef('action.sheet.minimum', '최소값');
    shSortAscending: Result := SLangDef('action.sheet.sortascending', '오름차순 정렬');
    shSortDescending: Result := SLangDef('action.sheet.sortdescending', '내림차순 정렬');
    shFilter: Result := SLangDef('action.sheet.filter', '필터');
    shFilterClear: Result := SLangDef('action.sheet.filterclear', '필터 지우기');
    shFilterApply: Result := SLangDef('action.sheet.filterapply', '필터 다시 적용');
    shTable: Result := SLangDef('action.sheet.table', '표 만들기...');
    shTableTotals: Result := SLangDef('action.sheet.tabletotals', '요약 행');
    shTableToRange: Result := SLangDef('action.sheet.tabletorange', '범위로 변환');
    shFreeze: Result := SLangDef('action.sheet.freeze', '틀 고정');
    shNewSheet: Result := SLangDef('action.sheet.newsheet', '새 시트');
    shDeleteSheet: Result := SLangDef('action.sheet.deletesheet', '시트 삭제');
    shRenameSheet: Result := SLangDef('action.sheet.renamesheet', '시트 이름 바꾸기...');
    shCopySheet: Result := SLangDef('action.sheet.copysheet', '시트 복사본 만들기');
    shPriorSheet: Result := SLangDef('action.sheet.priorsheet', '이전 시트');
    shNextSheet: Result := SLangDef('action.sheet.nextsheet', '다음 시트');
  else
    Result := '';
  end;
end;

class function TSheetAction.CommandIcon(ACommand: TSheetCommand): string;
begin
  case ACommand of
    shPasteValues, shPasteFormulas, shPasteStyles: Result := 'paste';
    shInsertRows: Result := 'table-row-above';
    shInsertColumns: Result := 'table-column-left';
    shDeleteRows: Result := 'table-row-delete';
    shDeleteColumns: Result := 'table-column-delete';
    shClear: Result := 'eraser';
    shHideRows, shHideColumns: Result := 'eye-off';
    shShowRows, shShowColumns: Result := 'eye';
    shFitRows: Result := 'same-height';
    shFitColumns: Result := 'same-width';
    shFillDown: Result := 'arrow-down';
    shFillRight: Result := 'chevron-right';
    shFillUp: Result := 'arrow-up';
    shFillLeft: Result := 'chevron-left';
    shMerge: Result := 'table-merge';
    shWrap: Result := 'wrap';
    shAlignTop: Result := 'align-top';
    shAlignMiddle: Result := 'align-center-v';
    shAlignBottom: Result := 'align-bottom';
    shBorderAll: Result := 'border-all';
    shBorderOutline, shBorderThick: Result := 'border-outer';
    shBorderTop: Result := 'border-top';
    shBorderBottom: Result := 'border-bottom';
    shBorderLeft: Result := 'border-left';
    shBorderRight: Result := 'border-right';
    shBorderNone: Result := 'border-none';
    shFormatCells: Result := 'format';
    shSum, shAverage, shCountNumbers, shMaximum, shMinimum: Result := 'function';
    shSortAscending, shSortDescending: Result := 'sort';
    shFilter, shFilterApply: Result := 'filter';
    shFilterClear: Result := 'eraser';
    shTable: Result := 'table';
    shFreeze: Result := 'pin';
    shNewSheet: Result := 'add';
    shDeleteSheet: Result := 'trash';
    shRenameSheet: Result := 'pen';
    shCopySheet: Result := 'copy';
    shPriorSheet: Result := 'prev';
    shNextSheet: Result := 'next';
  else
    Result := '';
  end;
end;

function TSheetAction.TargetClass: TControlClass;
begin
  Result := TSpreadsheet;
end;

procedure TSheetAction.SetCommand(AValue: TSheetCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

function TSheetAction.NeedsChosenTarget: Boolean;
begin
  Result := FCommand in [shDeleteRows, shDeleteColumns, shClear, shDeleteSheet];
end;

function TSheetAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := (FCommand <> shNone) and inherited HandlesTarget(Target);
end;

function TSheetAction.CanDo(ASheet: TSpreadsheet): Boolean;
begin
  if (ASheet = nil) or (ASheet.Sheet = nil) then
    Exit(False);
  var At := ASheet.Book.IndexOf(ASheet.Sheet);
  var Filter: TSheetFilter;
  case FCommand of
    shNone: Result := False;
    shPriorSheet: Result := At > 0;
    shNextSheet: Result := At < ASheet.Book.SheetCount - 1;
    shDeleteSheet: Result := not ASheet.ReadOnly and (ASheet.Book.SheetCount > 1);
    shTable: Result := not ASheet.ReadOnly and (ASheet.Grid.TableHere < 0);
    shTableTotals, shTableToRange: Result := not ASheet.ReadOnly and (ASheet.Grid.TableHere >= 0);
    shFilterClear, shFilterApply: Result := not ASheet.ReadOnly and ASheet.Grid.FilterHere(Filter) and Filter.IsOn;
  else
    Result := not ASheet.ReadOnly;
  end;
end;

function TSheetAction.IsOn(ASheet: TSpreadsheet): Boolean;
begin
  var Style := ASheet.Sheet.Style[ASheet.Grid.ActiveRow, ASheet.Grid.ActiveCol];
  var Layout := ASheet.Sheet.Layout;
  var Filter: TSheetFilter;
  case FCommand of
    shWrap: Result := Style.Wrap;
    shAlignTop..shAlignBottom: Result := Style.VAlign = Upright[FCommand];
    shFormatGeneral..shFormatText:
      Result := (Style.NumberFormat = Formats[FCommand]) or ((FCommand = shFormatGeneral) and (Style.NumberFormat = ''));
    shFilter: Result := ASheet.Grid.FilterHere(Filter);
    shTableTotals: Result := (ASheet.Grid.TableHere >= 0) and Layout.Tables[ASheet.Grid.TableHere].HasTotals;
    shFreeze: Result := (Layout.FrozenRows > 0) or (Layout.FrozenCols > 0);
  else
    Result := False;
  end;
end;

procedure TSheetAction.UpdateTarget(Target: TObject);
begin
  var Sheet := TSpreadsheet(ResolveTarget(Target));
  Enabled := CanDo(Sheet);
  Checked := Assigned(Sheet) and Assigned(Sheet.Sheet) and IsOn(Sheet);
end;

procedure TSheetAction.ExecuteTarget(Target: TObject);
begin
  var Sheet := TSpreadsheet(ResolveTarget(Target));
  if not CanDo(Sheet) or not Sheet.Grid.EndEdit(True) then
    Exit;
  var Grid := Sheet.Grid;
  case FCommand of
    shPasteValues: Grid.PasteHere(pkValues);
    shPasteFormulas: Grid.PasteHere(pkFormulas);
    shPasteStyles: Grid.PasteHere(pkStyles);
    shInsertRows: Grid.InsertRowsHere;
    shInsertColumns: Grid.InsertColsHere;
    shDeleteRows: Grid.DeleteRowsHere;
    shDeleteColumns: Grid.DeleteColsHere;
    shClear: Grid.ClearSelected;
    shHideRows, shShowRows: Grid.HideHere(True, FCommand = shHideRows);
    shHideColumns, shShowColumns: Grid.HideHere(False, FCommand = shHideColumns);
    shFitRows: Grid.FitRows;
    shFitColumns: Grid.FitCols;
    shFillDown: Grid.FillHere(sgDown);
    shFillRight: Grid.FillHere(sgRight);
    shFillUp: Grid.FillHere(sgUp);
    shFillLeft: Grid.FillHere(sgLeft);
    shMerge: Grid.ToggleMerge;
    shWrap:
      begin
        var Wraps := not IsOn(Sheet);
        Grid.StyleSelected(
          procedure(var AStyle: TSheetStyle)
          begin
            AStyle.Wrap := Wraps;
          end);
      end;
    shAlignTop..shAlignBottom:
      begin
        var Place := Upright[FCommand];
        Grid.StyleSelected(
          procedure(var AStyle: TSheetStyle)
          begin
            AStyle.VAlign := Place;
          end);
      end;
    shBorderAll: Grid.BorderSelected(bpAll);
    shBorderOutline: Grid.BorderSelected(bpOutline);
    shBorderThick: Grid.BorderSelected(bpOutline, slMedium);
    shBorderTop: Grid.BorderSelected(bpTop);
    shBorderBottom: Grid.BorderSelected(bpBottom);
    shBorderLeft: Grid.BorderSelected(bpLeft);
    shBorderRight: Grid.BorderSelected(bpRight);
    shBorderNone: Grid.BorderSelected(bpNone);
    shFormatCells: Sheet.AskFormat;
    shFormatGeneral..shFormatText: Sheet.FormatAs(Formats[FCommand]);
    shMoreDecimals: Sheet.ChangeDecimals(1);
    shLessDecimals: Sheet.ChangeDecimals(-1);
    shSum..shMinimum: Grid.AutoSum(Functions[FCommand]);
    shSortAscending: Grid.SortHere(False);
    shSortDescending: Grid.SortHere(True);
    shFilter: Grid.ToggleFilter;
    shFilterClear: Grid.ClearFilterHere;
    shFilterApply: Grid.ApplyFilterHere;
    shTable: Sheet.AskTable;
    shTableTotals: Grid.ToggleTotals;
    shTableToRange: Sheet.AskTableToRange;
    shFreeze: Grid.FreezeHere;
    shNewSheet: Sheet.AddNewSheet;
    shDeleteSheet: Sheet.DeleteThisSheet;
    shRenameSheet: Sheet.RenameThisSheet;
    shCopySheet: Sheet.CopyThisSheet;
    shPriorSheet: Sheet.Sheet := Sheet.Book.Sheet(Sheet.Book.IndexOf(Sheet.Sheet) - 1);
    shNextSheet: Sheet.Sheet := Sheet.Book.Sheet(Sheet.Book.IndexOf(Sheet.Sheet) + 1);
  end;
end;

class function TSheetAction.Bind(AClient: TObject; ASheet: TSpreadsheet; ACommand: TSheetCommand): TSheetAction;
begin
  Result := TSheetAction.Create(ActionOwner(AClient, ASheet));
  Result.Control := ASheet;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

end.
