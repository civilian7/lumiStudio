unit SheetTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  fpcunit,
  testregistry,
  TestChk,
  Data.Sheet.Types,
  Data.Sheet.Book;
{$ENDREGION}

type
  TSheetTests = class(TTestCase)
  private
    FBook: TSheetBook;
    FSheet: TSheet;
    { the cells of a file made here have the font of the theme }
    FThemed: Boolean;
    { reads a file made of a usual font, sheetFormatPr and cols }
    procedure ReadFile(const AFont, AFormat, ACols: string; const ATheme: string = '');
    { cells typed one after the other: 'A1=5;B1==A1+1' }
    procedure PutAll(const ACells: string);
    procedure SaveAndLoad;
    { the pixels of the first columns and of one without a width }
    function Widths: string;
    procedure Put(const ACell, AText: string);
    function Shown(const ACell: string): string;
    { the rows that are not to be seen, counted from 1 }
    function Hidden: string;
    function Formula(const ACell: string): string;
    function Area(const AText: string): TSheetArea;
    { the formulas, else the shown texts, of a line of cells, with | between them }
    function Line(const AText: string): string;
    procedure Fill(const ASource, ATarget: string; AIsOther: Boolean = False);
    function State: string;
    { 매출: 품목, 단가 (원), a#b and 금액 in A1:D4, with a row of totals in 5 }
    procedure MakeTable;
    { 'name A1:D5 품목/단가', one after the other }
    function Tables(ASheet: TSheet): string;
    { what is written into a part of the file of the workbook, which is read back }
    procedure ReadChanged(const APart, AOld, AFresh: string);
    { AMap gets the name and the text of each part }
    procedure ReadMapped(const AMap: TFunc<string, string, string>);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TypedTexts;
    procedure FormulasCount;
    procedure FormulaErrors;
    procedure ChangesSpread;
    procedure CirclesAreFound;
    procedure FormatsAreTakenOver;
    procedure FilledRows;
    procedure FilledFormulas;
    procedure CopiedAndMoved;
    procedure InsertedAndDeleted;
    procedure RenamedSheet;
    procedure NamesInFormulas;
    procedure ArrayFormulas;
    procedure SortedRows;
    procedure MergedCells;
    procedure PastedText;
    procedure UndoneAndRedone;
    procedure PatternsReplaced;
    procedure CellsFound;
    procedure CellsReplaced;
    procedure FormatsByKind;
    procedure EdgesOfAreas;
    procedure TimesEdited;
    procedure FilesThereAndBack;
    procedure WidthsAsExcelHasThem;
    procedure WidthsStayAsTheyAre;
    procedure RowHeightsOfTheFont;
    procedure CirclesAsExcelFindsThem;
    procedure CirclesIterated;
    procedure LongChains;
    procedure NamedColumns;
    procedure FilesCalculated;
    procedure ThemeFontsKept;
    procedure TableReferences;
    procedure TablesThereAndBack;
    procedure WhatExcelAddsToTables;
    procedure TableLooks;
    procedure FiltersHideRows;
    procedure FilterConditions;
    procedure FilterDates;
    procedure FilterConditionsAsSaid;
    procedure FiltersWithRowsAndColumns;
    procedure FiltersThereAndBack;
    procedure WhatOfAFileStays;
    procedure LossesAreNotWrittenOver;
    procedure CellStylesStay;
    procedure TablesWithRowsAndColumns;
    procedure TableHeaders;
    procedure TablesCopiedMovedGone;
    procedure TablesGrow;
    procedure TablesMade;
    procedure TableTotals;
    procedure ColumnsFilled;
    procedure UnknownIsNotEmpty;
    procedure RunningSums;
    procedure RunningBests;
    procedure ConditionsByIndex;
    procedure TableToRange;
    procedure TableOverMerged;
    procedure ConditionsThatAreErrors;
  end;

implementation

{$REGION 'uses'}
uses
  System.Zip,
  System.Math,
  Winapi.Windows,
  Data.Sheet.Formulas,
  Data.Sheet.Tables,
  Data.Sheet.TableStyles,
  Data.Sheet.Filters,
  Data.Sheet.Calc,
  Data.Sheet.Search,
  Data.Sheet.FormatKinds,
  Data.Sheet.Formats,
  Data.Sheet.Xlsx;
{$ENDREGION}

procedure TSheetTests.SetUp;
begin
  FBook := TSheetBook.Create;
  FBook.StartNew;
  FSheet := FBook.Sheet(0);
end;

procedure TSheetTests.TearDown;
begin
  FreeAndNil(FBook);
end;

function TSheetTests.Area(const AText: string): TSheetArea;
begin
  Chk.IsTrue(TryArea(AText, Result), AText);
end;

procedure TSheetTests.Put(const ACell, AText: string);
begin
  var Place := Area(ACell);
  Chk.IsTrue(FBook.TypeIn(FSheet, Place.Top, Place.Left, AText), ACell + ' ' + AText);
end;

function TSheetTests.Shown(const ACell: string): string;
begin
  var Place := Area(ACell);
  Result := FSheet.ShownText(Place.Top, Place.Left);
end;

function TSheetTests.Hidden: string;
begin
  Result := '';
  for var I := 0 to High(FSheet.Layout.Rows) do
    if FSheet.Layout.Rows[I].IsHidden then
      Result := Result + (if Result = '' then '' else ' ') + IntToStr(I + 1);
end;

function TSheetTests.Formula(const ACell: string): string;
begin
  var Place := Area(ACell);
  Result := FBook.EditText(FSheet, Place.Top, Place.Left);
end;

function TSheetTests.Line(const AText: string): string;
begin
  Result := '';
  var Place := Area(AText);
  for var I := Place.Top to Place.Bottom do
    for var J := Place.Left to Place.Right do
    begin
      if (I > Place.Top) or (J > Place.Left) then
        Result := Result + '|';
      Result := Result + (if FSheet.HasFormula(I, J) then FBook.EditText(FSheet, I, J) else FSheet.ShownText(I, J));
    end;
end;

procedure TSheetTests.Fill(const ASource, ATarget: string; AIsOther: Boolean);
begin
  FBook.Fill(FSheet, Area(ASource), Area(ATarget), AIsOther);
end;

{ everything there is, for before and after }
function TSheetTests.State: string;
begin
  Result := '';
  for var K := 0 to FBook.SheetCount - 1 do
  begin
    var Cells := FBook.Sheet(K);
    Result := Result + '[' + Cells.Name + ']';
    for var I := 0 to Cells.UsedRows - 1 do
      for var J := 0 to Cells.UsedCols - 1 do
        if Cells.CellAt(I, J) <> nil then
          Result := Result + Format('%s=%s~%s~%s;', [CellName(I, J), FBook.EditText(Cells, I, J), Cells.ShownText(I, J),
            Cells.Style[I, J].Key]);
    for var Merge in Cells.Layout.Merges do
      Result := Result + '+' + Merge.Address;
    for var I := 0 to 9 do
      Result := Result + Format('%d,%d ', [Cells.RowHeight(I), Cells.ColWidth(I)]);
  end;
end;

procedure TSheetTests.TypedTexts;
const
  { typed, shown, the format it gives the cell }
  Cases: array[0..17, 0..2] of string = (('12', '12', ''), ('1,234.5', '1,234.50', '#,##0.00'), ('12.5%', '12.50%', '0.00%'),
    ('1 1/2', '1 1/2', '# ?/?'), ('2026-12-26', '2026-12-26', 'yyyy-mm-dd'), ('1:30 PM', '1:30 PM', 'h:mm AM/PM'),
    ('26-Dec', '26-Dec', 'dd-mmm'), ('3/4', '03월 04일', 'mm"월" dd"일"'), ('1.2.3', '1.2.3', ''),
    ('2026년 12월', '2026년 12월', ''), ('1,2345', '12,345', '#,##0'), ('''007', '007', ''), ('TRUE', 'TRUE', ''),
    ('1e3', '1.00E+03', '0.00E+00'), ('(5)', '-5', ''), ('-3', '-3', ''), ('abc', 'abc', ''), ('#N/A', '#N/A', ''));
begin
  for var I := 0 to High(Cases) do
  begin
    FBook.StartNew;
    FSheet := FBook.Sheet(0);
    Put('A1', Cases[I, 0]);
    Chk.AreEqual(Cases[I, 1], Shown('A1'), Cases[I, 0]);
    var Given := FSheet.Style[0, 0].NumberFormat;
    if SameText(Given, 'General') then
      Given := '';
    Chk.AreEqual(Cases[I, 2], Given, Cases[I, 0]);
  end;
end;

procedure TSheetTests.FormulasCount;
const
  Cases: array[0..21, 0..1] of string = (('=1+2*3', '7'), ('=-2^2', '4'), ('=2^3^2', '64'), ('=10%*50', '5'),
    ('="a"&1', 'a1'), ('="a"="A"', 'TRUE'), ('=SUM(A1:A3)', '6'), ('=AVERAGE(A1:A4)', '2'), ('=COUNTA(A1:A4)', '4'),
    ('=IF(A1>0,"y","n")', 'y'), ('=VLOOKUP(2,A1:B3,2,FALSE)', 'b'), ('=INDEX(B1:B3,MATCH(3,A1:A3,0))', 'c'),
    ('=SUMIF(A1:A3,">1")', '5'), ('=COUNTIF(B1:B3,"?")', '3'), ('=ROUND(2.5,0)', '3'), ('=ROUND(-2.5,0)', '-3'),
    ('=MOD(-3,2)', '1'), ('=TEXT(1234.5,"#,##0.0")', '1,234.5'), ('=LEFT("대한민국",2)', '대한'),
    ('=SUMPRODUCT(A1:A3,A1:A3)', '14'), ('=YEAR(DATE(2026,14,1))', '2027'), ('=0.1+0.2=0.3', 'TRUE'));
begin
  Put('A1', '1');
  Put('A2', '2');
  Put('A3', '3');
  Put('A4', 'x');
  Put('B1', 'a');
  Put('B2', 'b');
  Put('B3', 'c');
  for var I := 0 to High(Cases) do
  begin
    Put('D1', Cases[I, 0]);
    Chk.AreEqual(Cases[I, 1], Shown('D1'), Cases[I, 0]);
  end;
end;

procedure TSheetTests.FormulaErrors;
const
  Cases: array[0..6, 0..1] of string = (('=1/0', '#DIV/0!'), ('="a"+1', '#VALUE!'), ('=NOFUNCTION(1)', '#NAME?'),
    ('=VLOOKUP(9,A1:B3,2,FALSE)', '#N/A'), ('=SQRT(-1)', '#NUM!'), ('=INDEX(A1:A3,9)', '#REF!'), ('=IFERROR(1/0,7)', '7'));
begin
  for var I := 0 to High(Cases) do
  begin
    Put('D1', Cases[I, 0]);
    Chk.AreEqual(Cases[I, 1], Shown('D1'), Cases[I, 0]);
  end;
  Chk.IsFalse(FBook.TypeIn(FSheet, 0, 3, '=1+'), 'an unfinished formula');
  Chk.AreEqual('=IFERROR(1/0,7)', Formula('D1'));
end;

procedure TSheetTests.ChangesSpread;
begin
  Put('A1', '5');
  Put('B1', '=A1*2');
  Put('C1', '=SUM(A1:B1)');
  Put('D1', '=OFFSET(A1,0,1)');
  Chk.AreEqual('15', Shown('C1'));
  Put('A1', '6');
  Chk.AreEqual('18', Shown('C1'));
  Chk.AreEqual('12', Shown('D1'));
  { a cell of a range that was empty }
  Put('E1', '=SUM(F1:F9)');
  Put('F7', '4');
  Chk.AreEqual('4', Shown('E1'));
end;

procedure TSheetTests.CirclesAreFound;
begin
  Put('A1', '=B1+1');
  Put('B1', '=A1+1');
  Chk.AreEqual('0', Shown('B1'));
  Chk.IsTrue(FBook.HasCircle);
  Put('B1', '3');
  Chk.AreEqual('4', Shown('A1'));
  Chk.IsFalse(FBook.HasCircle);
end;

procedure TSheetTests.FormatsAreTakenOver;
begin
  Put('A1', '2026-12-26');
  Put('A2', '10%');
  Put('B1', '=A1+1');
  Put('B2', '=A1-DATE(2026,12,1)');
  Put('B3', '=A2');
  Put('B4', '=A2*2');
  Put('B5', '=DATE(2026,1,1)');
  Chk.AreEqual('2026-12-27', Shown('B1'));
  Chk.AreEqual('25', Shown('B2'));
  Chk.AreEqual('10%', Shown('B3'));
  Chk.AreEqual('0.2', Shown('B4'));
  Chk.AreEqual('2026-01-01', Shown('B5'));
end;

procedure TSheetTests.FilledRows;
begin
  Put('A1', '1');
  Fill('A1', 'A1:A3');
  Chk.AreEqual('1|1|1', Line('A1:A3'));
  Fill('A1', 'A1:A3', True);
  Chk.AreEqual('1|2|3', Line('A1:A3'));
  Put('B1', '1');
  Put('B2', '3');
  Fill('B1:B2', 'B1:B5');
  Chk.AreEqual('1|3|5|7|9', Line('B1:B5'));
  Put('C1', '월');
  Fill('C1', 'C1:C8');
  Chk.AreEqual('월|화|수|목|금|토|일|월', Line('C1:C8'));
  Put('D1', '품목 09');
  Fill('D1', 'D1:D3');
  Chk.AreEqual('품목 09|품목 10|품목 11', Line('D1:D3'));
  Put('E1', '2026-01-31');
  Put('E2', '2026-02-28');
  Fill('E1:E2', 'E1:E4');
  Chk.AreEqual('2026-01-31|2026-02-28|2026-03-31|2026-04-30', Line('E1:E4'));
  Put('F1', '갑자');
  Fill('F1', 'F1:F3');
  Chk.AreEqual('갑자|을축|병인', Line('F1:F3'));
  Put('G3', '9');
  Put('G4', '10');
  Fill('G3:G4', 'G1:G4');
  Chk.AreEqual('7|8|9|10', Line('G1:G4'));
end;

procedure TSheetTests.FilledFormulas;
begin
  Put('A1', '1');
  Put('A2', '2');
  Put('B1', '=A1*$A$1');
  Fill('B1', 'B1:B2');
  Chk.AreEqual('=A2*$A$1', Formula('B2'));
  Chk.AreEqual('2', Shown('B2'));
end;

procedure TSheetTests.CopiedAndMoved;
begin
  Put('A1', '5');
  Put('B1', '=A1');
  Put('C1', '=B1');
  var Clip := autofree FBook.CopyCells(FSheet, Area('B1'));
  FBook.Paste(Clip, FSheet, Area('B3:B4'));
  Chk.AreEqual('=A3|=A4', Line('B3:B4'));
  { moved, it keeps what it speaks of, and what speaks of it follows }
  FBook.MoveCells(FSheet, Area('B1'), FSheet, 8, 4);
  Chk.AreEqual('=A1', Formula('E9'));
  Chk.AreEqual('=E9', Formula('C1'));
  Chk.AreEqual('', Formula('B1'));
  Clip := FBook.CopyCells(FSheet, Area('E9'));
  FBook.Paste(Clip, FSheet, Area('G1'), pkValues);
  Chk.AreEqual('5', Formula('G1'));
end;

procedure TSheetTests.InsertedAndDeleted;
begin
  Put('A1', '1');
  Put('A2', '2');
  Put('A3', '3');
  Put('B5', '=SUM(A1:A3)');
  Put('B6', '=A2');
  FBook.InsertRows(FSheet, 1, 2);
  Chk.AreEqual('=SUM(A1:A5)', Formula('B7'));
  Chk.AreEqual('=A4', Formula('B8'));
  FBook.DeleteRows(FSheet, 3, 1);
  Chk.AreEqual('=SUM(A1:A4)', Formula('B6'));
  Chk.AreEqual('=#REF!', Formula('B7'));
  Chk.AreEqual('4', Shown('B6'));
  FBook.InsertCols(FSheet, 0, 1);
  Chk.AreEqual('=SUM(B1:B4)', Formula('C6'));
end;

procedure TSheetTests.RenamedSheet;
begin
  var Other := FBook.AddSheet('자료');
  Chk.IsTrue(FBook.TypeIn(Other, 0, 0, '7'));
  Put('A1', '=자료!A1*2');
  Chk.AreEqual('14', Shown('A1'));
  FBook.RenameSheet(Other, '새 자료');
  Chk.AreEqual('=''새 자료''!A1*2', Formula('A1'));
  Chk.WillRaise(
    procedure
    begin
      FBook.RenameSheet(Other, 'a/b');
    end, ESpreadsheet);
  FBook.DeleteSheet(Other);
  Chk.AreEqual('#REF!', Shown('A1'));
end;

procedure TSheetTests.NamesInFormulas;
begin
  Put('A1', '10');
  FBook.SetName('세율', QuotedSheet(FSheet.Name) + '!$A$1');
  Put('B1', '=세율*3');
  Chk.AreEqual('30', Shown('B1'));
  FBook.InsertRows(FSheet, 0, 1);
  Chk.AreEqual('30', Shown('B2'));
  FBook.DeleteName('세율');
  Chk.AreEqual('#NAME?', Shown('B2'));
end;

procedure TSheetTests.ArrayFormulas;
begin
  Put('A1', '1');
  Put('A2', '2');
  Put('A3', '3');
  FBook.SetArrayFormula(FSheet, Area('B1:B3'), 'A1:A3*2');
  Chk.AreEqual('2', Shown('B1'));
  Chk.AreEqual('6', Shown('B3'));
  { a part of one cannot be changed }
  Chk.WillRaise(
    procedure
    begin
      FBook.TypeIn(FSheet, 1, 1, '9');
    end, ESpreadsheet);
end;

procedure TSheetTests.SortedRows;
begin
  Put('A1', '이름');
  Put('A2', '나');
  Put('A3', '가');
  Put('A4', '다');
  Put('B1', '값');
  Put('B2', '2');
  Put('B3', '10');
  Put('B4', '1');
  FBook.Sort(FSheet, Area('A1:B4'), 1, False, True);
  Chk.AreEqual('이름|값|다|1|나|2|가|10', Line('A1:B4'));
  FBook.Sort(FSheet, Area('A1:B4'), 0, True, True);
  Chk.AreEqual('이름|값|다|1|나|2|가|10', Line('A1:B4'));
end;

procedure TSheetTests.MergedCells;
begin
  Put('A1', 'x');
  Put('B1', 'gone');
  FBook.Merge(FSheet, Area('A1:B2'));
  Chk.AreEqual('A1:B2', FSheet.MergeAt(1, 1).Address);
  Chk.AreEqual('', Shown('B1'));
  FBook.InsertCols(FSheet, 1, 1);
  Chk.AreEqual('A1:C2', FSheet.MergeAt(0, 0).Address);
  FBook.Unmerge(FSheet, Area('A1'));
  Chk.IsTrue(FSheet.MergeAt(0, 0).IsCell);
end;

procedure TSheetTests.PastedText;
begin
  var Place := FBook.PasteText(FSheet, 1, 1, '1'#9'2,000'#13#10'"a'#10'b"'#9'10%'#13#10);
  Chk.AreEqual('B2:C3', Place.Address);
  Chk.AreEqual('2,000', Shown('C2'));
  Chk.AreEqual('a'#10'b', FBook.EditText(FSheet, 2, 1));
  Chk.AreEqual('10%', Shown('C3'));
end;

{ every kind of change is taken back and made again }
procedure TSheetTests.UndoneAndRedone;
begin
  var States: TArray<string> := [];
  var Note := procedure
    begin
      States := States + [State];
    end;
  FBook.ForgetChanges;
  Note();
  Put('A1', '1'); Note();
  Put('A2', '=A1+1'); Note();
  Fill('A1:A2', 'A1:A4'); Note();
  FBook.ChangeStyle(FSheet, Area('A1:B2'),
    procedure(var AStyle: TSheetStyle)
    begin
      AStyle.Bold := True;
      AStyle.Fill := $FFFF00;
    end); Note();
  FBook.SetBorders(FSheet, Area('A1:C3'), bpAll, slThin); Note();
  FBook.InsertRows(FSheet, 1, 2); Note();
  FBook.DeleteCols(FSheet, 0, 1); Note();
  FBook.PasteText(FSheet, 0, 0, 'a'#9'b'#13#10'c'#9'd'); Note();
  FBook.Merge(FSheet, Area('A1:B1')); Note();
  FBook.MoveCells(FSheet, Area('A2:B2'), FSheet, 5, 3); Note();
  FBook.SetRowHeight(FSheet, 2, 3, 40); Note();
  FBook.SetColWidth(FSheet, 1, 1, 120); Note();
  FBook.ClearAll(FSheet, Area('A1:Z99')); Note();
  for var Pass := 1 to 2 do
  begin
    for var I := High(States) - 1 downto 0 do
    begin
      Chk.IsTrue(FBook.CanUndo, IntToStr(I));
      FBook.Undo;
      Chk.AreEqual(States[I], State, 'undo to ' + IntToStr(I));
    end;
    Chk.IsFalse(FBook.CanUndo, 'nothing more to undo');
    for var I := 1 to High(States) do
    begin
      FBook.Redo;
      Chk.AreEqual(States[I], State, 'redo to ' + IntToStr(I));
    end;
    Chk.IsFalse(FBook.CanRedo, 'nothing more to redo');
  end;
  { as in Excel a sheet that goes cannot be brought back, nor what was before }
  FBook.DeleteSheet(FBook.AddSheet('둘'));
  Chk.IsFalse(FBook.CanUndo);
end;

{ what Excel makes of them }
procedure TSheetTests.PatternsReplaced;
const
  Cases: array[0..18, 0..3] of string = (('aXbYb', 'a*b', 'Z', 'ZYb'), ('aXbYb', 'a*', 'Z', 'Z'), ('aXbYb', '*b', 'Z', 'ZZ'),
    ('aXbaYb', 'a*b', 'Z', 'ZZ'), ('aaa', 'aa', 'b', 'ba'), ('abcabc', 'b?', '-', 'a-a-'), ('a~b', 'a~b', 'Z', 'a~b'),
    ('a~b', 'a~~b', 'Z', 'Z'), ('a~', '~', 'Z', 'a~'), ('x*y', '~*', 'Z', 'xZy'), ('x', 'x', 'a~*b', 'a~*b'),
    ('xyz', '?', 'q', 'qqq'), ('x', 'x', '&', '&'), ('ABC', 'b', 'x', 'AxC'), ('가나다', '나', '라', '가라다'),
    ('a'#10'b', 'a*b', 'Z', 'Z'), ('Apple pie', '*', 'q', 'q'), ('a b', 'a?b', 'Z', 'Z'), ('aXXb', 'a?b', 'Z', 'aXXb'));
begin
  for var I := 0 to High(Cases) do
  begin
    var Search := Default(TSheetSearch);
    Search.Text := Cases[I, 1];
    Search.Replacement := Cases[I, 2];
    Chk.AreEqual(Cases[I, 3], ReplacedText(Search, Cases[I, 0]), Cases[I, 0] + ' ' + Cases[I, 1]);
  end;
end;

const
  SearchedCells: array[0..20] of string = ('Apple pie', 'apple', 'APPLE', 'a*b', 'a?b', 'a~b', 'aXXb', '12', '112', '1,234',
    '12%', '2026-12-26', '=B1+12', '=SUM(B1:B12)', '=UPPER("apple")', '''012', 'TRUE', '=1/0', 'aa aa aa', '12:30', 'a b');

{ the rows Excel finds in the same cells }
procedure TSheetTests.CellsFound;

  function Rows(const AText: string; AAtValues, AIsWhole: Boolean): string;
  begin
    var Search := Default(TSheetSearch);
    Search.Text := AText;
    Search.LooksAtValues := AAtValues;
    Search.IsWholeCell := AIsWhole;
    Result := '';
    for var Hit in FindAllHits(FBook, Search, FSheet) do
      Result := Result + (if Result = '' then '' else ',') + IntToStr(Hit.Row + 1);
  end;

  function Steps(AByColumns, AIsBack: Boolean): string;
  begin
    var Search := Default(TSheetSearch);
    Search.Text := 'x';
    Search.ByColumns := AByColumns;
    var Hit: TSheetHit;
    Hit.Sheet := FSheet;
    Hit.Row := 1;
    Hit.Col := 1;
    Result := '';
    for var I := 1 to 9 do
    begin
      Chk.IsTrue(FindNextHit(FBook, Search, Hit, AIsBack, Hit));
      Result := Result + CellName(Hit.Row, Hit.Col) + ' ';
    end;
  end;

begin
  for var I := 0 to High(SearchedCells) do
    Put('A' + IntToStr(I + 1), SearchedCells[I]);
  Chk.AreEqual('8,9,10,11,12,13,14,16,20', Rows('12', False, False));
  Chk.AreEqual('10', Rows('1,234', True, False));
  Chk.AreEqual('', Rows('1,234', False, False));
  Chk.AreEqual('10', Rows('1234', False, False));
  Chk.AreEqual('2,3,15', Rows('apple', True, True));
  Chk.AreEqual('2,3', Rows('apple', False, True));
  Chk.AreEqual('18', Rows('#DIV', True, False));
  Chk.AreEqual('', Rows('#DIV', False, False));
  Chk.AreEqual('11', Rows('12%', False, False));
  Chk.AreEqual('12', Rows('2026-12-26', False, False));
  Chk.AreEqual('16', Rows('012', False, True));
  Chk.AreEqual('20', Rows('PM', False, False));
  Chk.AreEqual('4,5,6,21', Rows('a?b', True, True));
  Chk.AreEqual('14', Rows('?', True, True));

  FBook.StartNew;
  FSheet := FBook.Sheet(0);
  for var Name in ['A1', 'B1', 'C1', 'A2', 'B2', 'A3', 'B3', 'C3'] do
    Put(Name, 'x');
  Chk.AreEqual('A3 B3 C3 A1 B1 C1 A2 B2 A3 ', Steps(False, False));
  Chk.AreEqual('A2 C1 B1 A1 C3 B3 A3 B2 A2 ', Steps(False, True));
  Chk.AreEqual('B3 C1 C3 A1 A2 A3 B1 B2 B3 ', Steps(True, False));
  Chk.AreEqual('B1 A3 A2 A1 C3 C1 B3 B2 B1 ', Steps(True, True));
  { hidden: found by what is in it, not by what it shows }
  FBook.HideRows(FSheet, 1, 1);
  Chk.AreEqual('1,1,1,2,2,3,3,3', Rows('x', False, False));
  Chk.AreEqual('1,1,1,3,3,3', Rows('x', True, False));
  { another sheet, and from there around }
  var Second := FBook.AddSheet;
  FBook.TypeIn(Second, 4, 4, 'only here');
  var Search := Default(TSheetSearch);
  Search.Text := 'only';
  var From: TSheetHit;
  From.Sheet := FSheet;
  From.Row := 0;
  From.Col := 0;
  var Hit: TSheetHit;
  Chk.IsFalse(FindNextHit(FBook, Search, From, False, Hit));
  Search.IsWholeBook := True;
  Chk.IsTrue(FindNextHit(FBook, Search, From, True, Hit));
  Chk.IsTrue(Hit.Sheet = Second);
  Chk.IsTrue(FindNextHit(FBook, Search, Hit, False, Hit));
  Chk.AreEqual('E5', CellName(Hit.Row, Hit.Col));
end;

procedure TSheetTests.CellsReplaced;

  { which rows changed, and to what }
  function Changed(const AText, ANew: string; AIsWhole: Boolean = False; AMatchesCase: Boolean = False): string;
  begin
    FBook.StartNew;
    FSheet := FBook.Sheet(0);
    for var I := 0 to High(SearchedCells) do
      Put('A' + IntToStr(I + 1), SearchedCells[I]);
    var Before: TArray<string> := nil;
    for var I := 0 to High(SearchedCells) do
      Before := Before + [FBook.EditText(FSheet, I, 0)];
    var Search := Default(TSheetSearch);
    Search.Text := AText;
    Search.Replacement := ANew;
    Search.IsWholeCell := AIsWhole;
    Search.MatchesCase := AMatchesCase;
    var Problem: string;
    ReplaceAllHits(FBook, Search, FSheet, Problem);
    Result := '';
    for var I := 0 to High(SearchedCells) do
      if FBook.EditText(FSheet, I, 0) <> Before[I] then
        Result := Result + IntToStr(I + 1) + ' ' + FBook.EditText(FSheet, I, 0) + '|';
    if Problem <> '' then
      Result := Result + Problem;
    { one step }
    if FBook.CanUndo and (Result <> '') and (Problem = '') then
    begin
      FBook.Undo;
      for var I := 0 to High(SearchedCells) do
        Chk.AreEqual(Before[I], FBook.EditText(FSheet, I, 0));
    end;
  end;

begin
  Chk.AreEqual('1 pear pie|2 pear|3 pear|15 =UPPER("pear")|', Changed('apple', 'pear'));
  Chk.AreEqual('2 pear|15 =UPPER("pear")|', Changed('apple', 'pear', False, True));
  Chk.AreEqual('2 pear|3 pear|', Changed('apple', 'pear', True));
  Chk.AreEqual('8 7|9 17|10 734|11 7%|12 2026-07-26|13 =B1+7|14 =SUM(B1:B7)|16 ''07|20 7:30:00 PM|', Changed('12', '7'));
  Chk.AreEqual('8 7|', Changed('12', '7', True));
  Chk.AreEqual('16 ''5|', Changed('012', '5'));
  Chk.AreEqual('2 |3 |', Changed('apple', '', True));
  Chk.AreEqual('13 =C1+12|14 =SUM(C1:C12)|', Changed('B1', 'C1'));
  Chk.AreEqual('11 1200%|', Changed('%', ''));
  Chk.AreEqual('14 =MAX(B1:B12)|', Changed('SUM(', 'MAX('));
  Chk.AreEqual('17 x|', Changed('TRUE', 'x'));
  Chk.AreEqual('2 =1+1|3 =1+1|', Changed('apple', '=1+1', True));
  Chk.AreEqual('A14: 수식이 올바르지 않습니다.', Changed('SUM(', 'SUM)'));
  { an array formula once, and all of it }
  FBook.StartNew;
  FSheet := FBook.Sheet(0);
  FBook.SetArrayFormula(FSheet, Area('C1:C2'), '=B1:B2*2');
  var Search := Default(TSheetSearch);
  Search.Text := '~*2';
  Search.Replacement := '*22';
  var Problem: string;
  Chk.AreEqual(1, ReplaceAllHits(FBook, Search, FSheet, Problem));
  Chk.AreEqual('=B1:B2*22', Formula('C2'));
end;

procedure TSheetTests.FormatsByKind;
begin
  for var Kind := Low(TFormatKind) to fkSpecial do
  begin
    Chk.AreEqual(Ord(Kind), Ord(ChoiceOf(TFormatChoice.Make(Kind).AsFormat).Kind));
    for var Offered in FormatsOf(Kind) do
      Chk.AreEqual(Offered, ChoiceOf(Offered).AsFormat);
  end;
  for var Negative := Low(TNegativeKind) to High(TNegativeKind) do
    for var Symbol := 0 to High(CurrencySymbols) do
    begin
      var Choice := TFormatChoice.Make(if Symbol = 0 then fkNumber else fkCurrency);
      Choice.Decimals := 3;
      Choice.HasCommas := True;
      Choice.Symbol := Symbol;
      Choice.Negative := Negative;
      var Back := ChoiceOf(Choice.AsFormat);
      Chk.AreEqual(Choice.AsFormat, Back.AsFormat);
      Chk.AreEqual(Ord(Choice.Kind), Ord(Back.Kind));
      Chk.IsTrue(Pos('1,234.500', ShowValue(TSheetValue.OfNumber(-1234.5), Choice.AsFormat)) > 0, Choice.AsFormat);
    end;
  { those of the tool bar and of files }
  Chk.AreEqual(Ord(fkNumber), Ord(ChoiceOf('#,##0').Kind));
  Chk.AreEqual(2, ChoiceOf('#,##0.00').Decimals);
  Chk.AreEqual(Ord(fkCurrency), Ord(ChoiceOf('"₩"#,##0;[Red]"₩"#,##0').Kind));
  Chk.AreEqual(Ord(fkAccounting), Ord(ChoiceOf(BuiltInFormat(41)).Kind));
  Chk.AreEqual(Ord(fkAccounting), Ord(ChoiceOf(BuiltInFormat(44)).Kind));
  Chk.AreEqual(Ord(fkCustom), Ord(ChoiceOf('0.0"kg"').Kind));
  Chk.IsTrue(IsUsableFormat('0.0"kg";[Red]-0'));
  Chk.IsFalse(IsUsableFormat('0"kg'));
  Chk.IsFalse(IsUsableFormat('0;0;0;0;0'));
end;

procedure TSheetTests.EdgesOfAreas;
var
  Line, Seen: TSheetBorder;
begin
  Line.Style := slThick;
  Line.Color := $FF0000;
  FBook.SetEdge(FSheet, Area('B2:D4'), seInnerRows, Line);
  Chk.IsTrue(FBook.EdgeOf(FSheet, Area('B2:D4'), seInnerRows, Seen));
  Chk.IsTrue((Seen.Style = slThick) and (Seen.Color = $FF0000));
  Chk.IsTrue(FBook.EdgeOf(FSheet, Area('B2:D4'), seTop, Seen) and (Seen.Style = slNone));
  Chk.IsTrue(FBook.EdgeOf(FSheet, Area('B2:D4'), seInnerCols, Seen) and (Seen.Style = slNone));
  { the line over C3 is there for C3 alone too, and not all along B3:F3 }
  Chk.IsTrue(FBook.EdgeOf(FSheet, Area('C3'), seTop, Seen) and (Seen.Style = slThick));
  Chk.IsFalse(FBook.EdgeOf(FSheet, Area('B3:F3'), seTop, Seen));
  { taken away from one side it is gone for the neighbour }
  Line.Style := slNone;
  FBook.SetEdge(FSheet, Area('C3'), seTop, Line);
  Chk.IsTrue(FBook.EdgeOf(FSheet, Area('C2'), seBottom, Seen) and (Seen.Style = slNone));
  Chk.AreEqual(2, Length(FBook.StylesIn(FSheet, Area('F6:G7'))) + 1);
end;

{ as Excel has them in its formula bar }
procedure TSheetTests.TimesEdited;
const
  Cases: array[0..5, 0..1] of string = (('12:30', '12:30:00 PM'), ('0:05:07', '12:05:07 AM'),
    ('2026-12-26 13:30', '2026-12-26  1:30:00 PM'), ('30:15:00', '1900-01-01  6:15:00 AM'), ('2026-12-26', '2026-12-26'),
    ('24:00:00', '1900-01-01'));
begin
  for var I := 0 to High(Cases) do
  begin
    Put('A1', '');
    Put('A1', Cases[I, 0]);
    var Before := FSheet.Value[0, 0].Number;
    if I < 5 then
      Chk.AreEqual(Cases[I, 1], Formula('A1'));
    { typed again it is the same }
    Put('A1', Formula('A1'));
    Chk.IsTrue(Abs(FSheet.Value[0, 0].Number - Before) < 1e-6, Cases[I, 0]);
  end;
end;

procedure TSheetTests.FilesThereAndBack;
begin
  Put('A1', '품목 <&> "표"');
  Put('A2', '1234.5678');
  Put('A3', '2026-12-26');
  Put('A4', '=SUM(A2,1)');
  Put('A5', '''007');
  Put('A6', 'TRUE');
  Put('A7', '=1/0');
  Put('A8', '=A1&" "');
  Put('B2', '12.5%');
  FBook.SetArrayFormula(FSheet, Area('C1:C2'), 'A2:A3*1');
  FBook.ChangeStyle(FSheet, Area('A1:B2'),
    procedure(var AStyle: TSheetStyle)
    begin
      AStyle.FontName := '굴림';
      AStyle.FontSize := 14;
      AStyle.Bold := True;
      AStyle.Italic := True;
      AStyle.Underline := True;
      AStyle.Strike := True;
      AStyle.FontColor := $C00000;
      AStyle.Fill := $FFF2CC;
      AStyle.HAlign := haCenter;
      AStyle.VAlign := vaTop;
      AStyle.Wrap := True;
    end);
  FBook.SetBorders(FSheet, Area('A1:B3'), bpOutline, slDouble, $0070C0);
  FBook.Merge(FSheet, Area('E1:F2'));
  FBook.SetRowHeight(FSheet, 3, 3, 50);
  FBook.SetColWidth(FSheet, 1, 2, 130);
  FBook.HideRows(FSheet, 8, 9);
  FBook.Freeze(FSheet, 1, 2);
  FBook.ShowGrid(FSheet, False);
  FBook.SetName('이율', QuotedSheet(FSheet.Name) + '!$B$2');
  var Second := FBook.AddSheet('둘째 장');
  Chk.IsTrue(FBook.TypeIn(Second, 0, 0, '=이율*2'));
  var Before := State;
  var FileName := TPath.Combine(TPath.GetTempPath, 'SheetTest-' + TGUID.NewGuid.ToString + '.xlsx');
  try
    SaveXlsx(FBook, FileName);
    var Back := autofree TSheetBook.Create;
    LoadXlsx(Back, FileName);
    var Mine := FBook;
    FBook := Back;
    try
      Chk.AreEqual(Before, State);
      Chk.AreEqual(0, Length(Back.Losses), 'losses');
      Chk.AreEqual(1, Back.Sheet(0).Layout.FrozenRows);
      Chk.AreEqual(2, Back.Sheet(0).Layout.FrozenCols);
      Chk.IsTrue(Back.Sheet(0).Layout.HidesGrid);
      Chk.IsTrue(Back.Sheet(0).IsHiddenRow(9));
      Chk.IsFalse(Back.Sheet(0).IsHiddenRow(10));
      Chk.AreEqual('25%', Back.Sheet(1).ShownText(0, 0).Replace('0.25', '25%'));
    finally
      FBook := Mine;
    end;
    { a file that is none leaves the workbook as it was }
    TFile.WriteAllText(FileName, 'nothing');
    Chk.WillRaise(
      procedure
      begin
        LoadXlsx(FBook, FileName);
      end, Exception);
    Chk.AreEqual(Before, State);
  finally
    TFile.Delete(FileName);
  end;
end;

procedure TSheetTests.ReadFile(const AFont, AFormat, ACols, ATheme: string);
const
  Main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  Office = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  Package = 'http://schemas.openxmlformats.org/package/2006/relationships';
begin
  var FileName := TPath.Combine(TPath.GetTempPath, 'SheetTest-' + TGUID.NewGuid.ToString + '.xlsx');
  try
    var Zip := autofree TZipFile.Create;
    Zip.Open(FileName, zmWrite);
    Zip.Add(TEncoding.UTF8.GetBytes('<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">' +
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>' +
      '<Default Extension="xml" ContentType="application/xml"/></Types>'), '[Content_Types].xml');
    Zip.Add(TEncoding.UTF8.GetBytes('<Relationships xmlns="' + Package + '"><Relationship Id="rId1" Type="' + Office +
      '/officeDocument" Target="xl/workbook.xml"/></Relationships>'), '_rels/.rels');
    Zip.Add(TEncoding.UTF8.GetBytes('<workbook xmlns="' + Main + '" xmlns:r="' + Office +
      '"><sheets><sheet name="A" sheetId="1" r:id="rId1"/></sheets></workbook>'), 'xl/workbook.xml');
    Zip.Add(TEncoding.UTF8.GetBytes('<Relationships xmlns="' + Package + '"><Relationship Id="rId1" Type="' + Office +
      '/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="' + Office + '/styles" Target="styles.xml"/>' +
      (if ATheme <> '' then '<Relationship Id="rId3" Type="' + Office + '/theme" Target="theme/theme1.xml"/>' else '') +
      '</Relationships>'), 'xl/_rels/workbook.xml.rels');
    Zip.Add(TEncoding.UTF8.GetBytes('<styleSheet xmlns="' + Main + '"><fonts><font>' + AFont +
      '</font><font><sz val="24"/><name val="' + (if FThemed then 'Tahoma"/><scheme val="minor' else 'Verdana') + '"/></font></fonts><cellStyleXfs><xf fontId="1"/></cellStyleXfs>' +
      '<cellXfs><xf fontId="0" xfId="0"/><xf fontId="1" xfId="0"/></cellXfs></styleSheet>'), 'xl/styles.xml');
    if ATheme <> '' then
      Zip.Add(TEncoding.UTF8.GetBytes('<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:themeElements>' +
        '<a:clrScheme name="x"/><a:fontScheme name="x"><a:majorFont><a:latin typeface="Impact"/><a:ea typeface="Impact"/></a:majorFont>' +
        '<a:minorFont>' + ATheme + '</a:minorFont></a:fontScheme></a:themeElements></a:theme>'), 'xl/theme/theme1.xml');
    Zip.Add(TEncoding.UTF8.GetBytes('<worksheet xmlns="' + Main + '">' + AFormat +
      (if ACols <> '' then '<cols>' + ACols + '</cols>' else '') +
      '<sheetData><row r="1"><c r="A1" s="1"><v>1</v></c></row></sheetData></worksheet>'), 'xl/worksheets/sheet1.xml');
    Zip.Close;
    LoadXlsx(FBook, FileName);
    FSheet := FBook.Sheet(0);
  finally
    TFile.Delete(FileName);
  end;
end;

function TSheetTests.Widths: string;
begin
  Result := '';
  for var I := 0 to 3 do
    Result := Result + IntToStr(FSheet.ColWidth(I)) + ' ';
  Result := Result + IntToStr(FSheet.ColWidth(20));
end;

{ the numbers are those of Excel 16 (Korean, 96 dots to an inch) with the same files }
procedure TSheetTests.WidthsAsExcelHasThem;
const
  Cols = '<col min="1" max="1" width="10"/><col min="2" max="2" width="8.7109375" customWidth="1"/>' +
    '<col min="3" max="3" width="20.5" customWidth="1"/><col min="4" max="4" width="0.5" customWidth="1"/>';

  procedure Check(const AName, ASize, AExpected: string; const AMore: string = '');
  begin
    ReadFile(AMore + '<sz val="' + ASize + '"/><name val="' + AName + '"/>', '<sheetFormatPr defaultRowHeight="15"/>', Cols);
    Chk.AreEqual(AExpected, Widths, AName + ' ' + ASize);
  end;

begin
  Check('Calibri', '11', '70 61 143 3 64');
  Check('맑은 고딕', '11', '80 70 164 4 72');
  Check('Malgun Gothic', '10', '70 61 143 3 64');
  Check('Arial', '10', '70 61 143 3 64');
  Check('Arial', '12', '90 78 184 4 80');
  Check('Verdana', '11', '100 87 205 5 88');
  Check('Verdana', '11', '110 96 225 5 96', '<b/>');
  Check('굴림', '20', '160 139 328 8 144');
  Check('궁서', '14', '100 87 205 5 88');
  { digits of several widths }
  Check('Georgia', '20', '150 131 307 7 136');
  { these Excel brings along, Windows does not have them }
  Check('Aptos Narrow', '11', '70 61 143 3 64');
  Check('Aptos', '11', '80 70 164 4 72');

  ReadFile('<sz val="11"/><name val="Verdana"/>', '<sheetFormatPr baseColWidth="10" defaultRowHeight="15"/>', '');
  Chk.AreEqual(112, FSheet.DefaultColWidth, 'baseColWidth');
  ReadFile('<sz val="11"/><name val="Verdana"/>', '<sheetFormatPr defaultColWidth="12.3" defaultRowHeight="15"/>', '');
  Chk.AreEqual(123, FSheet.DefaultColWidth, 'defaultColWidth');
  ReadFile('<sz val="11"/><name val="Verdana"/>', '', '');
  Chk.AreEqual(88, FSheet.DefaultColWidth, 'no sheetFormatPr');

  { a font of the theme is the one for the language of the screen }
  if GetUserDefaultUILanguage and $3FF = LANG_KOREAN then
  begin
    ReadFile('<sz val="11"/><name val="Calibri"/><scheme val="minor"/>', '', Cols,
      '<a:latin typeface="Impact"/><a:ea typeface="Arial"/><a:font script="Jpan" typeface="Arial"/><a:font script="Hang" typeface="Verdana"/>');
    Chk.AreEqual('100 87 205 5 88', Widths, 'theme, Hang');
    ReadFile('<sz val="11"/><name val="Calibri"/><scheme val="minor"/>', '', Cols, '<a:latin typeface="Impact"/><a:ea typeface="Verdana"/>');
    Chk.AreEqual('100 87 205 5 88', Widths, 'theme, ea');
    ReadFile('<sz val="11"/><name val="Verdana"/><scheme val="minor"/>', '', Cols, '<a:latin typeface="Impact"/><a:ea typeface=""/>');
    Chk.AreEqual('100 87 205 5 88', Widths, 'theme without a font');
  end;
end;

{ as measured in Excel 16 }
procedure TSheetTests.RowHeightsOfTheFont;

  procedure Check(const AName, ASize: string; AExpected: Integer; const AMore: string = '');
  begin
    ReadFile(AMore + '<sz val="' + ASize + '"/><name val="' + AName + '"/>', '<sheetFormatPr defaultRowHeight="15"/>', '');
    Chk.AreEqual(AExpected, FSheet.DefaultRowHeight, AName + ' ' + ASize);
  end;

begin
  Check('Calibri', '8', 15);
  Check('Calibri', '11', 20);
  Check('Calibri', '20', 35);
  Check('Calibri', '11', 20, '<b/>');
  Check('Arial', '10', 17);
  Check('Verdana', '11', 19);
  Check('Segoe UI', '9', 16);
  Check('Segoe UI', '16', 34);
  Check('맑은 고딕', '10', 18);
  Check('맑은 고딕', '11', 22);
  Check('맑은 고딕', '16', 35);
  Check('굴림', '12', 19);
  Check('굴림', '14', 25);
  Check('굴림', '20', 34);
  Check('Aptos', '10', 18);
  Check('Aptos Narrow', '11', 20);

  { the one that is not here: the height of the file. One the user has set: that too }
  Check('No Such Font', '11', 20);
  ReadFile('<sz val="11"/><name val="Calibri"/>', '<sheetFormatPr defaultRowHeight="30" customHeight="1"/>', '');
  Chk.AreEqual(40, FSheet.DefaultRowHeight, 'customHeight');
end;

procedure TSheetTests.WidthsStayAsTheyAre;
begin
  var Cols := '';
  for var I := 1 to 300 do
    Cols := Cols + '<col min="' + IntToStr(I) + '" max="' + IntToStr(I) + '" width="' + PlainNumber(I * 0.37) + '" customWidth="1"/>';
  ReadFile('<sz val="20"/><name val="Verdana"/>', '<sheetFormatPr defaultColWidth="12.3" defaultRowHeight="15"/>', Cols);
  var FileName := TPath.Combine(TPath.GetTempPath, 'SheetTest-' + TGUID.NewGuid.ToString + '.xlsx');
  try
    { with the usual font of the workbook and with one of another width }
    for var Pass := 1 to 2 do
    begin
      if Pass = 2 then
        ReadFile('<sz val="11"/><name val="Calibri"/>', '<sheetFormatPr defaultColWidth="9.3" defaultRowHeight="12.75"/>', Cols);
      var Before: TArray<Integer> := nil;
      for var I := 0 to 300 do
        Before := Before + [FSheet.ColWidth(I)];
      var Height := FSheet.DefaultRowHeight;
      for var Times := 1 to 3 do
      begin
        SaveXlsx(FBook, FileName);
        LoadXlsx(FBook, FileName);
        FSheet := FBook.Sheet(0);
        for var I := 0 to 300 do
          Chk.AreEqual(Before[I], FSheet.ColWidth(I), 'column ' + IntToStr(I) + ', time ' + IntToStr(Times));
        Chk.AreEqual(Height, FSheet.DefaultRowHeight, 'row');
      end;
    end;
  finally
    TFile.Delete(FileName);
  end;
end;

procedure TSheetTests.PutAll(const ACells: string);
begin
  FBook.StartNew;
  FSheet := FBook.Sheet(0);
  for var Item in ACells.Split([';']) do
  begin
    var At := Pos('=', Item);
    Put(Copy(Item, 1, At - 1), Copy(Item, At + 1, MaxInt));
  end;
end;

procedure TSheetTests.SaveAndLoad;
begin
  var FileName := TPath.Combine(TPath.GetTempPath, 'SheetTest-' + TGUID.NewGuid.ToString + '.xlsx');
  try
    SaveXlsx(FBook, FileName);
    LoadXlsx(FBook, FileName);
    FSheet := FBook.Sheet(0);
  finally
    TFile.Delete(FileName);
  end;
end;

{ which of these are circles is what Excel 16 says: a cell counts when it is read }
procedure TSheetTests.CirclesAsExcelFindsThem;

  procedure Check(const ACells: string; AIsCircle: Boolean; const ACell: string = ''; const AShown: string = '');
  begin
    PutAll(ACells);
    Chk.AreEqual(AIsCircle, FBook.HasCircle, ACells);
    if ACell <> '' then
      Chk.AreEqual(AShown, Shown(ACell), ACells);
    { and all at once }
    FBook.Calculate;
    Chk.AreEqual(AIsCircle, FBook.HasCircle, ACells + ' anew');
    if ACell <> '' then
      Chk.AreEqual(AShown, Shown(ACell), ACells + ' anew');
  end;

begin
  Check('A1==IF(TRUE,1,A1)', False, 'A1', '1');
  Check('B1=0;A1==IF(B1=1,A1,5)', False, 'A1', '5');
  Check('B1=1;A1==IF(B1=1,A1,5)', True);
  Check('A1==ROW(A1)', False, 'A1', '1');
  Check('A1==COLUMNS(A1:C1)', False, 'A1', '3');
  Check('A3=7;A1==INDEX(A1:A5,3)', False, 'A1', '7');
  Check('A2=7;A1==OFFSET(A1,1,0)', False, 'A1', '7');
  Check('A1==SUM(A1:A5)', True);
  Check('A1==IFERROR(1,A1)', False, 'A1', '1');
  Check('A1==CHOOSE(1,5,A1)', False, 'A1', '5');
  Check('A1==ISERROR(A1)', True);
  Check('A1==AND(FALSE,A1)', True);
  Check('A2==SUBTOTAL(9,A1:A3)', False, 'A2', '0');
  Check('A1==INDIRECT("A1")', True);
  Check('A1==B1+10;B1==C1+1;C1==A1', True);
  Check('A1=1;B1==VLOOKUP(1,A1:C3,1,FALSE);C3==B1', False, 'C3', '1');
  Check('A1=1;B1==MATCH(1,A1:A5,0);A5==B1', False, 'A5', '1');
  Check('A1=1;B1==COUNTIF(A1:A5,1);A5==B1', True);
  Check('A1=1;B1==SUMIF(A1:A5,1,C1:C5);C5==B1', False, 'C5', '0');
  Check('A1=1;B1==SUM(A1:INDEX(A1:A5,2));A5==B1', False, 'A5', '1');
  Check('A1=1;B1==SUM(OFFSET(A1:A5,0,0,2,1));A5==B1', False, 'A5', '1');
  Check('A1=1;B1==SUMPRODUCT((A1:A4=1)*1);A4==B1', True);
  Check('A1=2;B1==IFS(A1=1,B1,A1=2,9)', False, 'B1', '9');
  Check('A1=2;B1==SWITCH(A1,1,B1,2,9)', False, 'B1', '9');
  Check('A1==C1;D1==A1+1;B1==C1;C1==B1', True, 'D1', '1');
  { what stands beside a circle is no part of it }
  Check('D1==SUM(A1:C1);C1=4;A1==B1;B1==A1', True, 'D1', '4');
  { a range that holds what depends on the one that asks }
  Check('A1==B2;A2==B1;A3=5;B1==MATCH(5,A3:A9,0);B2=3;A9==B1;C1==SUM(A1:A9)', False, 'C1', '10');
end;

{ the values of Excel 16 with five iterations }
procedure TSheetTests.CirclesIterated;

  procedure Compare(const ACells, AExpected: string);
  begin
    FBook.StartNew;
    FSheet := FBook.Sheet(0);
    FBook.IsIterating := True;
    FBook.MaxIterations := 5;
    FBook.BeginChange;
    for var Item in ACells.Split([';']) do
      Put(Copy(Item, 1, 2), Copy(Item, 4, MaxInt));
    FBook.EndChange;
    var Values := '';
    for var Item in ACells.Split([';']) do
      Values := Values + Copy(Item, 1, 2) + '=' + PlainNumber(FSheet.Value[Ord(Item[2]) - Ord('1'), Ord(Item[1]) - Ord('A')].Number) + ' ';
    Chk.AreEqual(AExpected, Values.Trim, ACells);
    Chk.IsFalse(FBook.HasCircle, ACells);
  end;

begin
  Compare('A1==A1+1', 'A1=5');
  Compare('A1==B1+1;B1==A1+1', 'A1=9 B1=10');
  Compare('A1==100-B1;B1==A1*0.5', 'A1=68.75 B1=34.375');
  Compare('A1==B5*10;B5==B5+1', 'A1=40 B5=5');
  Compare('A1==A2*10;A2==B5+1;B5==B5+1', 'A1=40 A2=5 B5=5');
  Compare('C3=1;A1==C3+A1', 'C3=1 A1=5');
  Compare('A1==A1+1;B1==A1*2;C1==B1+C1', 'A1=5 B1=10 C1=30');
  { it stops when nothing changes any more }
  FBook.MaxIterations := 100;
  PutAll('A1=1');
  Chk.IsFalse(FBook.IsIterating, 'a new workbook');
  FBook.IsIterating := True;
  Put('A1', '=100-B1');
  Put('B1', '=A1*0.5');
  Chk.IsTrue(Abs(FSheet.Value[0, 0].Number - 66.6666) < 0.01);
  { a file keeps it, and its values stay when it is opened }
  Put('A3', '=A3+1');
  Chk.AreEqual('100', Shown('A3'));
  SaveAndLoad;
  Chk.IsTrue(FBook.IsIterating);
  Chk.AreEqual(100, FBook.MaxIterations);
  Chk.AreEqual('100', Shown('A3'));
end;

procedure TSheetTests.LongChains;
const
  Count = 50000;
begin
  { each cell reads the one after it, so the first one asked for needs all of them }
  FBook.BeginLoad;
  for var I := 0 to Count - 1 do
  begin
    var State := Default(TCellState);
    State.IsThere := True;
    State.HasFormula := I < Count - 1;
    State.Formula := if State.HasFormula then 'A' + IntToStr(I + 2) + '+1' else '';
    if not State.HasFormula then
      State.Value := TSheetValue.OfNumber(1);
    FBook.LoadCell(FSheet, I, 0, State);
  end;
  FBook.EndLoad;
  Chk.AreEqual(IntToStr(Count), Shown('A1'));
  Put('A' + IntToStr(Count), '2');
  Chk.AreEqual(IntToStr(Count + 1), Shown('A1'));
  { and round }
  Put('A' + IntToStr(Count), '=A1');
  Chk.IsTrue(FBook.HasCircle);
  Chk.AreEqual('0', Shown('A1'));
end;

{ a loan as a template of Office has it: whole columns by name, of which each row reads its own }
procedure TSheetTests.NamedColumns;
const
  Last = 480;
begin
  var Sheet := QuotedSheet(FSheet.Name) + '!';
  for var Name in ['No=A', 'Begins=B', 'Pays=C', 'Interest=D', 'Ends=E'] do
    FBook.SetName(Copy(Name, 1, Length(Name) - 2), Sheet + '$' + Name[Length(Name)] + '$2:$' + Name[Length(Name)] + '$' + IntToStr(Last + 1));
  FBook.BeginChange;
  for var I := 2 to Last + 1 do
  begin
    Put('A' + IntToStr(I), IntToStr(I - 1));
    Put('B' + IntToStr(I), if I = 2 then '=1000' else '=IF(No<>"",E' + IntToStr(I - 1) + ',"")');
    Put('C' + IntToStr(I), '=IF(AND(No<>"",Begins>10),10,Begins)');
    Put('D' + IntToStr(I), '=IF(No<>"",Begins*0.005,"")');
    Put('E' + IntToStr(I), '=IF(No<>"",Begins+Interest-Pays,"")');
  end;
  Put('G1', '=SUMIF(Begins,">0",Pays)');
  FBook.EndChange;
  Chk.IsFalse(FBook.HasCircle);
  var Rest: Double := 1000;
  for var I := 2 to Last + 1 do
  begin
    Chk.IsTrue(Abs(FSheet.Value[I - 1, 1].Number - Rest) < 1E-6, 'row ' + IntToStr(I));
    Rest := Rest + Rest * 0.005 - (if Rest > 10 then 10.0 else Rest);
  end;
  var Before := State;
  FBook.InsertRows(FSheet, 5, 2);
  FBook.DeleteRows(FSheet, 5, 2);
  Chk.AreEqual(Before, State, 'rows');
  { a name that means something else }
  FBook.SetName('Interest', '0');
  Chk.IsTrue(Abs(FSheet.Value[2, 1].Number - 990) < 1E-9, 'name');
  { one that leads to itself }
  FBook.SetName('Twice', 'Twice+Twice');
  Put('H1', '=Twice');
  Chk.AreEqual('#NAME?', Shown('H1'));
end;

{ a file that wants it is worked out whatever values it has }
procedure TSheetTests.FilesCalculated;
begin
  Put('A1', '2');
  Put('B1', '=A1*3');
  var FileName := TPath.Combine(TPath.GetTempPath, 'SheetTest-' + TGUID.NewGuid.ToString + '.xlsx');
  try
    for var WantsAll := False to True do
    begin
      SaveXlsx(FBook, FileName);
      var Source := autofree TZipFile.Create;
      Source.Open(FileName, zmRead);
      var Names := Source.FileNames;
      var Datas: TArray<TBytes>;
      SetLength(Datas, Length(Names));
      for var I := 0 to High(Names) do
        Source.Read(Names[I], Datas[I]);
      Source.Close;
      var Changed := autofree TZipFile.Create;
      Changed.Open(FileName, zmWrite);
      for var I := 0 to High(Names) do
      begin
        var Text := TEncoding.UTF8.GetString(Datas[I]);
        Text := Text.Replace('<v>6</v>', '<v>7</v>');
        if not WantsAll then
          Text := Text.Replace(' fullCalcOnLoad="1"', '');
        Changed.Add(TEncoding.UTF8.GetBytes(Text), Names[I]);
      end;
      Changed.Close;
      var Back := autofree TSheetBook.Create;
      LoadXlsx(Back, FileName);
      Chk.AreEqual(if WantsAll then '6' else '7', Back.Sheet(0).ShownText(0, 1));
    end;
  finally
    TFile.Delete(FileName);
  end;
end;

procedure TSheetTests.ThemeFontsKept;
begin
  if GetUserDefaultUILanguage and $3FF <> LANG_KOREAN then
    Exit;
  ReadFile('<sz val="11"/><name val="Calibri"/>', '', '', '<a:latin typeface="Impact"/><a:ea typeface="Verdana"/>');
  var Style := FBook.StyleAt(0);
  Style.FontName := FBook.ThemeFont[False];
  Chk.AreEqual('', Style.FontName, 'no font of the file is the theme''s');

  { the second font of the file is what cells have }
  FThemed := True;
  ReadFile('<sz val="11"/><name val="Calibri"/>', '', '', '<a:latin typeface="Impact"/><a:ea typeface="Verdana"/>');
  FThemed := False;
  Chk.AreEqual('Verdana', FBook.ThemeFont[False]);
  for var Turn := 1 to 2 do
  begin
    var Cell := FSheet.Style[0, 0];
    Chk.AreEqual('Verdana', Cell.FontName);
    Chk.AreEqual('minor', Cell.FontScheme);
    Chk.IsTrue(FBook.HasThemeFont(Cell));
    SaveAndLoad;
  end;
  { another font is no more the theme's, and stays so }
  FBook.ChangeStyle(FSheet, Area('A1'),
    procedure(var AStyle: TSheetStyle)
    begin
      AStyle.FontName := 'Arial';
    end);
  Chk.IsFalse(FBook.HasThemeFont(FSheet.Style[0, 0]));
  SaveAndLoad;
  Chk.AreEqual('Arial', FSheet.Style[0, 0].FontName);
  Chk.AreEqual('', FSheet.Style[0, 0].FontScheme);
end;

procedure TSheetTests.MakeTable;
begin
  PutAll('A1=품목;B1=단가 (원);C1=a#b;D1=금액;A2=가;B2=100;C2=1;A3=나;B3=200;C3=2;A4=다;B4=300;C4=3;A5=요약');
  FBook.AddTable(FSheet, Area('A1:D5'), '매출', True);
  for var I := 2 to 4 do
    Put('D' + IntToStr(I), '=[@[단가 (원)]]*[@[a''#b]]');
  Put('D5', '=SUBTOTAL(109,[금액])');
end;

function TSheetTests.Tables(ASheet: TSheet): string;
begin
  Result := '';
  for var Table in ASheet.Layout.Tables do
  begin
    Result := Result + (if Result = '' then '' else ' ') + Table.Name + ' ' + Table.Area.Address + ' ';
    for var I := 0 to High(Table.Columns) do
      Result := Result + (if I = 0 then '' else '/') + Table.Columns[I].Name;
  end;
end;

procedure TSheetTests.ReadChanged(const APart, AOld, AFresh: string);
begin
  ReadMapped(
    function(AName, AText: string): string
    begin
      if AName <> APart then
        Exit(AText);
      Chk.IsTrue(Pos(AOld, AText) > 0, AOld);
      Result := AText.Replace(AOld, AFresh);
    end);
end;

procedure TSheetTests.ReadMapped(const AMap: TFunc<string, string, string>);
begin
  var FileName := TPath.Combine(TPath.GetTempPath, 'SheetTest-' + TGUID.NewGuid.ToString + '.xlsx');
  try
    SaveXlsx(FBook, FileName);
    var Source := autofree TZipFile.Create;
    Source.Open(FileName, zmRead);
    var Names := Source.FileNames;
    var Datas: TArray<TBytes>;
    SetLength(Datas, Length(Names));
    for var I := 0 to High(Names) do
      Source.Read(Names[I], Datas[I]);
    Source.Close;
    var Changed := autofree TZipFile.Create;
    Changed.Open(FileName, zmWrite);
    for var I := 0 to High(Names) do
      Changed.Add(if Names[I].EndsWith('.xml') then TEncoding.UTF8.GetBytes(AMap(Names[I], TEncoding.UTF8.GetString(Datas[I])))
        else Datas[I], Names[I]);
    Changed.Close;
    FBook.Free;
    FBook := TSheetBook.Create;
    LoadXlsx(FBook, FileName);
    FSheet := FBook.Sheet(0);
  finally
    TFile.Delete(FileName);
  end;
end;

procedure TSheetTests.TableReferences;
begin
  MakeTable;
  Chk.AreEqual('100|400|900|1400', Shown('D2') + '|' + Shown('D3') + '|' + Shown('D4') + '|' + Shown('D5'));
  { text and value; what is typed otherwise is written as Excel writes it }
  for var Item in ['=SUM(매출[금액])~1400', '=SUM(매출)~2006', '=SUM(매출[[단가 (원)]:[금액]])~2006', '=매출[[#Totals],[금액]]~1400',
    '=매출[[#Headers],[a''#b]]~a#b', '=ROWS(매출[#All])~5', '=ROWS(매출[#Data])~3', '=COUNTA(매출[[#Headers],[#Data],[품목]])~4',
    '=매출[@금액]~400', '=SUM(매출[@])~602', '=SUM(매출[@[단가 (원)]:[a''#b]])~202', '=SUM(INDIRECT("매출[금액]"))~1400',
    '=SUM(매출[@[단가 (원)]]:매출[@금액])~602', '=INDEX(매출[품목],2)~나'] do
  begin
    var Parts := Item.Split(['~']);
    Put('F3', Parts[0]);
    Chk.AreEqual(Parts[0], Formula('F3'));
    Chk.AreEqual(Parts[1], Shown('F3'), Parts[0]);
  end;
  Put('F3', '=sum( 매출[[#this row],[a''#b]] , 매출[] )');
  Chk.AreEqual('2008', Shown('F3'));
  Chk.IsTrue(Pos('매출[@[a''#b]]', Formula('F3')) > 0, Formula('F3'));
  { not in a row of the table; no row of totals; not there }
  Put('F9', '=매출[@금액]');
  Chk.AreEqual('#VALUE!', Shown('F9'));
  Chk.IsFalse(FBook.TypeIn(FSheet, 9, 5, '=SUM(매출[없음])'));
  Chk.IsFalse(FBook.TypeIn(FSheet, 9, 5, '=SUM(없음[금액])'));
  Chk.IsFalse(FBook.TypeIn(FSheet, 9, 5, '=SUM([금액])'));
  { what they read is worked out anew }
  Put('F9', '=SUM(매출[금액])');
  Put('B2', '1000');
  Chk.AreEqual('2300', Shown('F9'));
  Chk.AreEqual('=[@[단가 (원)]]*[@[a''#b]]', Formula('D3'));
end;

procedure TSheetTests.TablesThereAndBack;
begin
  MakeTable;
  Put('F1', '=SUM(매출)');
  Put('F3', '=매출[@금액]+매출[[#Totals],[금액]]');
  var Second := FBook.AddSheet('둘째');
  FBook.TypeIn(Second, 0, 0, 'x"<' + #10 + 'y');
  FBook.TypeIn(Second, 1, 0, '5');
  FBook.AddTable(Second, Area('A1:A2'));
  var Before := State;
  var First := Tables(FSheet);
  var Other := Tables(Second);
  for var Turn := 1 to 2 do
  begin
    SaveAndLoad;
    Chk.AreEqual(Before, State);
    Chk.AreEqual(First, Tables(FSheet));
    Chk.AreEqual(Other, Tables(FBook.Sheet(1)));
    Chk.AreEqual('1800', Shown('F3'));
    Chk.IsTrue(FSheet.Layout.Tables[0].HasTotals and FSheet.Layout.Tables[0].HasFilter);
    Chk.AreEqual(UsualTableStyle, FSheet.Layout.Tables[0].StyleXml);
  end;
  { what is not understood stays: a filter, the formula of a column, another style }
  ReadChanged('xl/tables/table1.xml', '<autoFilter ref="A1:D4"/>',
    '<autoFilter ref="A1:D4"><filterColumn colId="1"><top10 val="2"/></filterColumn></autoFilter>');
  ReadChanged('xl/tables/table1.xml', 'name="금액" totalsRowFunction="sum"/>',
    'name="금액" totalsRowFunction="sum"><calculatedColumnFormula>[단가 (원)]*2</calculatedColumnFormula></tableColumn>');
  ReadChanged('xl/tables/table1.xml', 'TableStyleMedium2', 'TableStyleDark3');
  SaveAndLoad;
  var Table := FSheet.Layout.Tables[0];
  Chk.AreEqual('<filterColumn colId="1"><top10 val="2"/></filterColumn>', Table.FilterXml);
  Chk.AreEqual('매출[단가 (원)]*2', Table.Columns[3].Formula);
  Chk.IsTrue(Pos('TableStyleDark3', Table.StyleXml) > 0);
end;

{ Excel puts marks of its own (xr:uid) on filters and styles, whose names are given at the top of the file }
procedure TSheetTests.WhatExcelAddsToTables;
begin
  MakeTable;
  var Names := ' xmlns:mc="m" mc:Ignorable="xr" xmlns:xr="r"';
  ReadChanged('xl/tables/table1.xml', '<table ', '<table' + Names + ' ');
  ReadChanged('xl/tables/table1.xml', '<autoFilter ref="A1:D4"/>', '<autoFilter ref="A1:D4" xr:uid="{1}">' +
    '<filterColumn colId="0" xr:uid="{2}"><filters><filter val="a:b &amp; &quot;c&quot;"/></filters></filterColumn>' +
    '<filterColumn colId="1"><mc:AlternateContent><mc:Choice Requires="x14"><x14:filter val="1"/></mc:Choice><mc:Fallback>' +
    '<top10 val="2"/></mc:Fallback></mc:AlternateContent></filterColumn><extLst><ext uri="1"><x14:lost/></ext>' +
    '<ext xmlns:x15="k" uri="2"><x15:kept x15:a="1" xr:uid="{3}">t</x15:kept></ext></extLst></autoFilter>' +
    '<sortState ref="A2:D4" xr:uid="{4}"><sortCondition ref="A2:A4"/></sortState>');
  Chk.AreEqual('<filterColumn colId="0"><filters><filter val="a:b &amp; &quot;c&quot;"/></filters></filterColumn>' +
    '<filterColumn colId="1"><top10 val="2"/></filterColumn><extLst><ext xmlns:x15="k" uri="2"><x15:kept x15:a="1">t</x15:kept>' +
    '</ext></extLst>', FSheet.Layout.Tables[0].FilterXml);
  Chk.AreEqual('<sortState ref="A2:D4"><sortCondition ref="A2:A4"/></sortState>', FSheet.Layout.Tables[0].SortXml);
  var Looks := '<dxfs count="1"><dxf><font><b/></font></dxf></dxfs><tableStyles count="1"><tableStyle name="내 것" count="1"%s>' +
    '<tableStyleElement type="headerRow" dxfId="0"/></tableStyle></tableStyles>';
  ReadChanged('xl/styles.xml', '</styleSheet>', Format(Looks, [' xr9:uid="{5}"']) + '</styleSheet>');
  for var Turn := 1 to 2 do
  begin
    Chk.AreEqual(Format(Looks, ['']), FBook.FileStyles);
    SaveAndLoad;
  end;
  Chk.IsTrue(Pos('<top10 val="2"/>', FSheet.Layout.Tables[0].FilterXml) > 0);
end;

procedure TSheetTests.TableLooks;

  function Look(const ACell: string): string;
  begin
    var At := Area(ACell);
    var Style := FSheet.LookAt(At.Top, At.Left);
    Result := (if Style.Fill = NoColor then '-' else IntToHex(Style.Fill, 6)) + ' ' +
      (if Style.FontColor = NoColor then '-' else IntToHex(Style.FontColor, 6)) + (if Style.Bold then ' bold' else '');
    for var Side := sdLeft to sdBottom do
      if Style.Borders[Side].Style <> slNone then
        Result := Result + ' ' + Copy('LTRB', Ord(Side) + 1, 1) + IntToStr(Ord(Style.Borders[Side].Style)) + ':' +
          IntToHex(Style.Borders[Side].Color and $FFFFFF, 6);
  end;

begin
  { as Excel has them }
  Chk.AreEqual($C0E6F5, Tinted($156082, 0.799981688894314));
  Chk.AreEqual($BE5014, Tinted($E97132, -0.249977111117893));
  Chk.AreEqual($737373, Tinted(0, 0.449995422223579));
  var Style: TTableStyle;
  for var I := 0 to TableStyleCount - 1 do
    Chk.IsTrue(BuiltInTableStyle(TableStyleName(I), OfficeColors, Style), TableStyleName(I));
  Chk.IsFalse(BuiltInTableStyle('TableStyleLight22', OfficeColors, Style));
  Chk.IsFalse(BuiltInTableStyle('TableStyleDark0', OfficeColors, Style));

  MakeTable;
  Chk.AreEqual('156082 FFFFFF bold L1:44B3E1 T1:44B3E1 B1:44B3E1', Look('A1'));
  Chk.AreEqual('C0E6F5 000000 L1:44B3E1 T1:44B3E1 B1:44B3E1', Look('A2'));
  Chk.AreEqual('- - T1:44B3E1 B1:44B3E1', Look('B3'));
  Chk.AreEqual('- - bold T6:156082 R1:44B3E1 B1:44B3E1', Look('D5'));
  Chk.AreEqual('- -', Look('E3'));
  { a hidden row does not count for the stripes }
  FBook.HideRows(FSheet, 2, 2, True);
  Chk.AreEqual('- - T1:44B3E1 B1:44B3E1', Look('B4'));
  FBook.Undo;
  Chk.AreEqual('C0E6F5 000000 T1:44B3E1 B1:44B3E1', Look('B4'));
  { its own look comes first }
  FBook.ChangeStyle(FSheet, Area('A2'),
    procedure(var AStyle: TSheetStyle)
    begin
      AStyle.Fill := $FFFF00;
      AStyle.FontColor := $FF0000;
      AStyle.Borders[sdBottom].Style := slThick;
      AStyle.Borders[sdBottom].Color := $00FF00;
    end);
  Chk.AreEqual('FFFF00 FF0000 L1:44B3E1 T1:44B3E1 B3:00FF00', Look('A2'));

  { a style of the file }
  ReadChanged('xl/tables/table1.xml', 'TableStyleMedium2', '내 것');
  Chk.AreEqual('- -', Look('A3'));
  ReadChanged('xl/styles.xml', '</styleSheet>', '<dxfs count="2"><dxf><font><b/><color rgb="FF112233"/></font></dxf>' +
    '<dxf><fill><patternFill><bgColor theme="4"/></patternFill></fill><border><top style="thin"><color rgb="FF445566"/></top></border>' +
    '</dxf></dxfs><tableStyles count="1"><tableStyle name="내 것" count="2"><tableStyleElement type="headerRow" dxfId="0"/>' +
    '<tableStyleElement type="secondRowStripe" size="2" dxfId="1"/></tableStyle></tableStyles></styleSheet>');
  for var Turn := 1 to 2 do
  begin
    Chk.AreEqual('- 112233 bold|- -|156082 - T1:445566|156082 -', Look('B1') + '|' + Look('B2') + '|' + Look('B3') + '|' + Look('B4'));
    SaveAndLoad;
  end;
end;

procedure TSheetTests.FiltersHideRows;

  function Sums: string;
  begin
    Result := Shown('D1') + '|' + Shown('D2') + '|' + Shown('D3') + '|' + Shown('D4');
  end;

begin
  PutAll('A1=수;B1=글;A2=1;B2=a;A3=2;B3=b;A4=3;B4=c;A5=4;B5=a;A6=5;B6=b;D1==SUBTOTAL(9,A1:A6);D2==SUBTOTAL(109,A1:A6);' +
    'D3==AGGREGATE(9,4,A1:A6);D4==AGGREGATE(9,5,A1:A6)');
  FBook.HideRows(FSheet, 2, 2);
  Chk.AreEqual('15|13|15|13', Sums);
  FBook.AddFilter(FSheet, Area('B2'));
  Chk.AreEqual('A1:B6', FSheet.Layout.FilterArea.Address);
  { the buttons alone change nothing }
  Chk.AreEqual('15|13|15|13', Sums);
  var Before := State;
  FBook.SetFilterColumn(FSheet, -1, TFilterColumn.OfValues(1, ['A', 'b'], False));
  Chk.AreEqual('4', Hidden);
  { all hidden rows count, whoever hid them }
  Chk.AreEqual('12|12|15|12', Sums);
  FBook.HideRows(FSheet, 4, 4);
  Chk.AreEqual('8|8|15|8', Sums);
  FBook.ApplyFilter(FSheet);
  Chk.AreEqual('4', Hidden);
  FBook.SetFilterColumn(FSheet, -1, TFilterColumn.OfRule(0, '>', '1'));
  Chk.AreEqual('2 4', Hidden);
  Chk.AreEqual('11', Shown('D1'));

  { what can be chosen in a column is what the others let through }
  var Items := '';
  for var Item in FBook.FilterItems(FSheet, -1, 0) do
    Items := Items + Item.Text + (if Item.IsSeen then '+ ' else '- ');
  Chk.AreEqual('1- 2+ 4+ 5+ ', Items);
  { a changed cell is judged when it is asked for }
  Put('A3', '0');
  Chk.AreEqual('2 4', Hidden);
  FBook.ApplyFilter(FSheet);
  Chk.AreEqual('2 3 4', Hidden);
  { only what is seen is sorted }
  FBook.SortFilter(FSheet, -1, 0, True);
  Chk.AreEqual('1|0|3|5|4', Line('A2:A6'));
  var Filter: TSheetFilter;
  Chk.IsTrue(FSheet.FilterAt(0, 0, Filter) and (Filter.SortedBy = 0) and Filter.IsFalling);
  var Parts := '';
  for var Part in FSheet.SeenParts(Area('A1:B9')) do
    Parts := Parts + Part.Address + ' ';
  Chk.AreEqual('A1:B1 A5:B9 ', Parts);
  FBook.ClearFilter(FSheet);
  Chk.AreEqual('', Hidden);
  Chk.AreEqual('13', Shown('D1'));
  while FBook.CanUndo and (Before <> State) do
    FBook.Undo;
  Chk.AreEqual('3', Hidden);
  Chk.AreEqual('15|13|15|13', Sums);
  while FBook.CanRedo do
    FBook.Redo;
  Chk.AreEqual('', Hidden);
  FBook.SetFilterColumn(FSheet, -1, TFilterColumn.OfRule(1, '=', 'c'));
  FBook.DeleteFilter(FSheet);
  Chk.AreEqual('', Hidden);
  Chk.IsFalse(FSheet.Layout.HasFilter);
end;

{ as Excel 16 does it }
procedure TSheetTests.FilterConditions;
var
  Columns: TArray<TFilterColumn>;

  procedure Check(const AColumn: TFilterColumn; const AWanted: string);
  begin
    FBook.SetFilterColumn(FSheet, -1, AColumn);
    var Seen := '';
    for var I := 1 to FSheet.Layout.FilterArea.Bottom do
      if not FSheet.IsHiddenRow(I) then
        Seen := Seen + IntToStr(I + 1) + ' ';
    Chk.AreEqual(AWanted, Trim(Seen), AColumn.Xml);
    { and as it is read again }
    var Rest: string;
    Columns := ReadFilterColumns(FSheet.Layout.FilterXml, Rest);
    Chk.AreEqual(1, Length(Columns), AColumn.Xml);
    FBook.SetFilterColumn(FSheet, -1, Columns[0]);
    Seen := '';
    for var I := 1 to FSheet.Layout.FilterArea.Bottom do
      if not FSheet.IsHiddenRow(I) then
        Seen := Seen + IntToStr(I + 1) + ' ';
    Chk.AreEqual(AWanted, Trim(Seen), 'again: ' + AColumn.Xml);
  end;

  function Rule(const ASign, AText: string): TFilterRule;
  begin
    Result.Sign := ASign;
    Result.Text := AText;
  end;

begin
  PutAll('A1=h;A2=1,000;A3=20;A4=abc;A5=ABC;A6=a*c;A7=TRUE;A9=20.4;A10=300;A11=#N/A;B8=x;B12=x');
  FBook.ChangeStyle(FSheet, Area('A9'),
    procedure(var AStyle: TSheetStyle)
    begin
      AStyle.NumberFormat := '0';
    end);
  FBook.TypeIn(FSheet, 11, 0, ' ');
  FBook.AddFilter(FSheet, Area('A1:A12'));
  { by what is shown }
  Check(TFilterColumn.OfRule(0, '=', '20'), '3 9');
  Check(TFilterColumn.OfRule(0, '=', '1000'), '');
  Check(TFilterColumn.OfRule(0, '=', '1,000'), '2');
  Check(TFilterColumn.OfRule(0, '=', 'abc'), '4 5');
  Check(TFilterColumn.OfRule(0, '=', 'a*'), '4 5 6');
  Check(TFilterColumn.OfRule(0, '=', 'a~*c'), '6');
  Check(TFilterColumn.OfRule(0, '<>', 'a?c'), '2 3 7 8 9 10 11 12');
  Check(TFilterColumn.OfRule(0, '=', ''), '8 12');
  Check(TFilterColumn.OfRule(0, '<>', ''), '2 3 4 5 6 7 9 10 11');
  { by what is in it }
  Check(TFilterColumn.OfRule(0, '>', '20'), '2 9 10');
  Check(TFilterColumn.OfRule(0, '<=', '20'), '3');
  Check(TFilterColumn.OfRule(0, '>=', '1,000'), '2');
  Check(TFilterColumn.OfRule(0, '<>', '1000'), '3 4 5 6 7 8 9 10 11 12');
  Check(TFilterColumn.OfRule(0, '>', 'FALSE'), '7');
  Check(TFilterColumn.OfRule(0, '<=', 'a?c'), '4 5 6');
  Check(TFilterColumn.OfRule(0, '<', 'a?c'), '');
  Check(TFilterColumn.OfRule(0, '<', ''), '2 3 4 5 6 7 9 10 11');
  Check(TFilterColumn.OfRule(0, '=', '2*'), '');
  { 20.4 is seen as 20 and is another number }
  Check(TFilterColumn.OfRule(0, '<>', '20'), '2 4 5 6 7 8 9 10 11 12');
  Check(TFilterColumn.OfRules(0, [Rule('>', '20'), Rule('<', '300')], True), '9');
  Check(TFilterColumn.OfRules(0, [Rule('<', '21'), Rule('=', '*b*')], False), '3 4 5 9');
  { in a list a star is a star }
  Check(TFilterColumn.OfValues(0, ['a*c', '20'], False), '3 6 9');
  Check(TFilterColumn.OfValues(0, ['TRUE'], True), '7 8 12');
  { an error has no place in an order }
  Check(TFilterColumn.OfTop(0, 2), '2 3 4 5 6 7 8 9 10 11 12');
  Check(TFilterColumn.OfDynamic(0, 'belowAverage'), '');
  FBook.TypeIn(FSheet, 10, 0, 'z');
  Check(TFilterColumn.OfTop(0, 2), '2 10');
  Check(TFilterColumn.OfTop(0, 1, False, True), '3');
  Check(TFilterColumn.OfTop(0, 50, True), '2 10');
  Check(TFilterColumn.OfTop(0, 10, True), '2');
  Check(TFilterColumn.OfDynamic(0, 'aboveAverage'), '2');
  Check(TFilterColumn.OfDynamic(0, 'belowAverage'), '3 9 10');

  { days }
  FBook.StartNew;
  FSheet := FBook.Sheet(0);
  var Today := Trunc(Now);
  PutAll('A1=h;A6=2025-03-31;A7=2025-04-01;A8=2024-04-01;A9=x');
  FBook.SetCellValue(FSheet, 1, 0, TSheetValue.OfNumber(Double(Today) + 0.5));
  FBook.SetCellValue(FSheet, 2, 0, TSheetValue.OfNumber(Double(Today) - 1));
  FBook.SetCellValue(FSheet, 3, 0, TSheetValue.OfNumber(Double(Today) + 1));
  FBook.SetCellValue(FSheet, 4, 0, TSheetValue.OfNumber(Double(Today) + 7));
  FBook.ChangeStyle(FSheet, Area('A2:A5'),
    procedure(var AStyle: TSheetStyle)
    begin
      AStyle.NumberFormat := 'yyyy-mm-dd h:mm';
    end);
  FBook.AddFilter(FSheet, Area('A1'));
  Check(TFilterColumn.OfDynamic(0, 'today'), '2');
  Check(TFilterColumn.OfDynamic(0, 'yesterday'), '3');
  Check(TFilterColumn.OfDynamic(0, 'tomorrow'), '4');
  Check(TFilterColumn.OfDynamic(0, 'nextWeek'), if DayOfWeek(Today) = 7 then '4 5' else '5');
  FBook.SetCellValue(FSheet, 1, 0, TSheetValue.OfText(''));
  FBook.ClearContents(FSheet, Area('A3:A5'));
  Check(TFilterColumn.OfDynamic(0, 'Q2'), '7 8');
  Check(TFilterColumn.OfDynamic(0, 'M3'), '6');
  var Rest: string;
  Check(ReadFilterColumns('<filterColumn colId="0"><filters><dateGroupItem year="2025" month="4" dateTimeGrouping="month"/>' +
    '<dateGroupItem year="2024" dateTimeGrouping="year"/></filters></filterColumn>', Rest)[0], '7 8');
  { what it cannot judge stays as it is }
  FBook.ClearFilter(FSheet);
  FBook.HideRows(FSheet, 5, 5);
  Check(ReadFilterColumns('<filterColumn colId="0"><colorFilter dxfId="0"/></filterColumn>', Rest)[0], '2 3 4 5 7 8 9');
end;

procedure TSheetTests.FilterDates;

  { the list with those at AOut, counted from 0, left out }
  function Without(const AOut: array of Integer): string;
  begin
    FBook.SetFilterColumn(FSheet, -1, ChosenFilter(0, nil, nil));
    var Items := FBook.FilterItems(FSheet, -1, 0);
    var IsChosen: TArray<Boolean> := nil;
    SetLength(IsChosen, Length(Items));
    for var I := 0 to High(Items) do
      IsChosen[I] := True;
    for var Number in AOut do
      IsChosen[Number] := False;
    FBook.SetFilterColumn(FSheet, -1, ChosenFilter(0, Items, IsChosen));
    Result := Hidden + ' ' + FSheet.Layout.FilterXml;
    { the list shows the same again }
    Items := FBook.FilterItems(FSheet, -1, 0);
    for var I := 0 to High(Items) do
      Chk.AreEqual(IsChosen[I], Items[I].IsSeen, 'item ' + IntToStr(I));
  end;

const
  Start = '<filterColumn colId="0"><filters';
  Finish = '</filters></filterColumn>';
begin
  PutAll('A1=날짜;A2=2026-03-05;A3=2025-12-31;A4=2026-03-20;A5=2026-01-01;A6=2026-03-05;A8=미정;A9=2025-12-30;B9=x');
  FBook.AddFilter(FSheet, Area('A1:A9'));
  var Texts := '';
  for var Item in FBook.FilterItems(FSheet, -1, 0) do
    Texts := Texts + Item.Text + ' ';
  Chk.AreEqual('2026-01-01 2026-03-05 2026-03-20 2025-12-30 2025-12-31 미정  ', Texts);
  { a year of which all is chosen is one line }
  Chk.AreEqual('4 7 ' + Start + '><filter val="미정"/><dateGroupItem year="2026" month="1" dateTimeGrouping="month"/>' +
    '<dateGroupItem year="2026" month="3" day="5" dateTimeGrouping="day"/><dateGroupItem year="2025" dateTimeGrouping="year"/>' + Finish,
    Without([2, 6]));
  Chk.AreEqual('3 9 ' + Start + ' blank="1"><filter val="미정"/><dateGroupItem year="2026" dateTimeGrouping="year"/>' + Finish, Without([3, 4]));
  Chk.AreEqual('7 <filterColumn colId="0"><customFilters><customFilter operator="notEqual" val=" "/></customFilters></filterColumn>', Without([6]));
  Chk.AreEqual(' ', Without([]));
  { two moments of a day look the same }
  FBook.TypeIn(FSheet, 5, 0, '46086.5');
  Chk.AreEqual(8, Length(FBook.FilterItems(FSheet, -1, 0)));
  Chk.IsTrue(Pos('6 ' + Start + ' blank="1"><filter val="미정"/><dateGroupItem year="2026" month="1" dateTimeGrouping="month"/>' +
    '<dateGroupItem year="2026" month="3" day="5" hour="0" dateTimeGrouping="hour"/>', Without([2])) = 1);
end;

procedure TSheetTests.FilterConditionsAsSaid;

  function Conditions(const AColumn: TFilterColumn; const ADateFormat: string = ''): string;
  begin
    Result := '';
    for var Condition in ConditionsOf(AColumn, ADateFormat) do
      Result := Result + IntToStr(Ord(Condition.Test)) + ':' + Condition.Text + ' ';
  end;

begin
  { every test comes back as it was said }
  for var Test := ftEqual to ftNotContains do
    Chk.AreEqual(IntToStr(Ord(Test)) + ':12 ', Conditions(ConditionsFilter(0, [TFilterCondition.Make(Test, '12')], True)));
  Chk.AreEqual('<customFilters and="1"><customFilter operator="notEqual" val="a*"/>' +
    '<customFilter operator="notEqual" val="*c"/></customFilters>',
    ConditionsFilter(0, [TFilterCondition.Make(ftNotBegins, 'a'), TFilterCondition.Make(ftNotEnds, 'c')], True).Xml);
  { a list where it says the same }
  Chk.AreEqual('<filters><filter val="9"/><filter val="12"/></filters>',
    ConditionsFilter(0, [TFilterCondition.Make(ftEqual, '9'), TFilterCondition.Make(ftEqual, '12')], False).Xml);
  Chk.AreEqual('<filters blank="1"></filters>', ConditionsFilter(0, [TFilterCondition.Make(ftEqual, '')], True).Xml);
  { dates are typed as such, and saved as numbers }
  var Between := ConditionsFilter(0, [TFilterCondition.Make(ftAtLeast, '2026-03-05'), TFilterCondition.Make(ftAtMost, '2026-03-20')], True, 'yyyy-mm-dd');
  Chk.AreEqual('<customFilters and="1"><customFilter operator="greaterThanOrEqual" val="46086"/>' +
    '<customFilter operator="lessThanOrEqual" val="46101"/></customFilters>', Between.Xml);
  Chk.AreEqual('4:2026-03-05 6:2026-03-20 ', Conditions(Between, 'yyyy-mm-dd'));
  { a format that does not say the day }
  Chk.AreEqual('4:2026-03-05 6:2026-03-20 ', Conditions(Between, 'yyyy"년" m"월"'));
  Chk.AreEqual('', Conditions(ConditionsFilter(0, [TFilterCondition.Make(ftNone, 'a'), TFilterCondition.Make(ftContains, '')], True)));
  Chk.AreEqual('', Conditions(TFilterColumn.OfDynamic(0, 'today')));
  { a star that is one stays }
  Chk.AreEqual('1:a~* ', Conditions(TFilterColumn.OfRule(0, '=', 'a~*')));
  Chk.AreEqual('11:a~* ', Conditions(TFilterColumn.OfRule(0, '=', '*a~**')));
end;

procedure TSheetTests.FiltersWithRowsAndColumns;

  function Filtered: string;
  begin
    Result := if FSheet.Layout.HasFilter then FSheet.Layout.FilterArea.Address + ' ' + FSheet.Layout.FilterXml + ' ' + Hidden
      else 'none ' + Hidden;
  end;

begin
  PutAll('A1=a;B1=b;C1=c;A2=1;B2=5;C2=x;A3=2;B3=6;C3=y;A4=3;B4=7;C4=z');
  FBook.AddFilter(FSheet, Area('A1'));
  FBook.SetFilterColumn(FSheet, -1, TFilterColumn.OfRule(0, '>', '1'));
  FBook.SetFilterColumn(FSheet, -1, TFilterColumn.OfRule(2, '=', 'z'));
  var First := '<filterColumn colId="0"><customFilters><customFilter operator="greaterThan" val="1"/></customFilters></filterColumn>';
  var Second := '<filterColumn colId="%d"><customFilters><customFilter val="z"/></customFilters></filterColumn>';
  var Before := Filtered;
  Chk.AreEqual('A1:C4 ' + First + Format(Second, [2]) + ' 2 3', Before);
  FBook.InsertCols(FSheet, 1, 2);
  Chk.AreEqual('A1:E4 ' + First + Format(Second, [4]) + ' 2 3', Filtered);
  FBook.Undo;
  FBook.InsertCols(FSheet, 0, 1);
  Chk.AreEqual('B1:D4 ' + First + Format(Second, [2]) + ' 2 3', Filtered);
  FBook.Undo;
  FBook.DeleteCols(FSheet, 1, 1);
  Chk.AreEqual('A1:B4 ' + First + Format(Second, [1]) + ' 2 3', Filtered);
  FBook.Undo;
  { a condition that goes with its column hides nothing any more }
  FBook.DeleteCols(FSheet, 2, 1);
  Chk.AreEqual('A1:B4 ' + First + ' 2', Filtered);
  FBook.Undo;
  FBook.DeleteCols(FSheet, 0, 3);
  Chk.AreEqual('none ', Filtered);
  FBook.Undo;
  FBook.InsertRows(FSheet, 2, 1);
  Chk.AreEqual('A1:C5 ' + First + Format(Second, [2]) + ' 2 4', Filtered);
  FBook.Undo;
  FBook.DeleteRows(FSheet, 0, 1);
  Chk.AreEqual('none ', Filtered);
  FBook.Undo;
  Chk.AreEqual(Before, Filtered);
  { copied without what is hidden }
  var Clip := autofree FBook.CopyCells(FSheet, Area('A1:B4'), False, True);
  FBook.Paste(Clip, FSheet, Area('E1'));
  Chk.AreEqual('a|b|3|7||', Line('E1:F3'));
  { a table over it takes its place }
  FBook.AddTable(FSheet, Area('A1:C4'));
  Chk.AreEqual('none ', Filtered);
  FBook.SetFilterColumn(FSheet, 0, TFilterColumn.OfTop(1, 1));
  Chk.AreEqual('2 3', Hidden);
  FBook.DeleteCols(FSheet, 0, 1);
  Chk.AreEqual('<filterColumn colId="0"><top10 val="1"/></filterColumn>', FSheet.Layout.Tables[0].FilterXml);
  FBook.DeleteCols(FSheet, 0, 1);
  Chk.AreEqual('', FSheet.Layout.Tables[0].FilterXml + Hidden);
  FBook.Undo;
  Chk.AreEqual('2 3', Hidden);
  FBook.MoveCells(FSheet, Area('A1:B4'), FSheet, 9, 0);
  Chk.AreEqual('', FSheet.Layout.Tables[0].FilterXml + Hidden);
  FBook.Undo;
  FBook.DeleteFilter(FSheet, 0);
  Chk.AreEqual('', Hidden);
end;

procedure TSheetTests.FiltersThereAndBack;
begin
  FBook.RenameSheet(FSheet, '내 시트');
  PutAll('A1=a;B1=b;A2=3;B2=x;A3=2;B3=y;A4=1;B4=z');
  FBook.AddFilter(FSheet, Area('A1'));
  FBook.SetFilterColumn(FSheet, -1, TFilterColumn.OfValues(1, ['x', '"&<'], True));
  FBook.SortFilter(FSheet, -1, 0, False);
  var Layout := FSheet.Layout;
  for var Turn := 1 to 2 do
  begin
    SaveAndLoad;
    Chk.AreEqual(Layout.FilterXml, FSheet.Layout.FilterXml);
    Chk.AreEqual(Layout.SortXml, FSheet.Layout.SortXml);
    Chk.AreEqual('A1:B4', FSheet.Layout.FilterArea.Address);
    Chk.AreEqual('3 4', Hidden);
    Chk.AreEqual(0, Length(FBook.Names));
    Chk.AreEqual(0, Length(FBook.Losses));
  end;
  { the names of a file may have a prefix }
  ReadChanged('xl/worksheets/sheet1.xml', '<autoFilter ref="A1:B4">', '<autoFilter xmlns:q="u" ref="A1:B4" q:uid="1">');
  Chk.AreEqual(Layout.FilterXml, FSheet.Layout.FilterXml);
  Chk.AreEqual(Layout.SortXml, FSheet.Layout.SortXml);
end;

function Prefixed(const AXml: string): string;
begin
  Result := AXml.Replace('</', #1).Replace('<', '<x:').Replace(#1, '</x:').Replace('xmlns=', 'xmlns:x=').Replace('<x:?', '<?');
end;

procedure TSheetTests.LossesAreNotWrittenOver;
begin
  PutAll('A1=1');
  var FileName := TPath.Combine(TPath.GetTempPath, 'SheetTest-' + TGUID.NewGuid.ToString + '.xlsx');
  var Other := FileName + '.other.xlsx';
  try
    SaveXlsx(FBook, FileName);
    { a link in the sheet }
    var Zip := autofree TZipFile.Create;
    Zip.Open(FileName, zmRead);
    var Names := Zip.FileNames;
    var Datas: TArray<TBytes>;
    SetLength(Datas, Length(Names));
    for var I := 0 to High(Names) do
      Zip.Read(Names[I], Datas[I]);
    Zip.Close;
    Zip.Open(FileName, zmWrite);
    for var I := 0 to High(Names) do
    begin
      if Names[I] = 'xl/worksheets/sheet1.xml' then
        Datas[I] := TEncoding.UTF8.GetBytes(TEncoding.UTF8.GetString(Datas[I]).Replace('</sheetData>',
          '</sheetData><hyperlinks><hyperlink ref="A1" location="A2"/></hyperlinks>'));
      Zip.Add(Datas[I], Names[I]);
    end;
    Zip.Close;

    var Before := TFile.ReadAllBytes(FileName);
    LoadXlsx(FBook, FileName);
    Chk.AreEqual('하이퍼링크', FBook.LossesText);
    var Said := '';
    try
      SaveXlsx(FBook, FileName);
    except
      on E: ESheetLosses do
        Said := E.Message;
    end;
    Chk.IsTrue(Said.Contains('하이퍼링크'), Said);
    Chk.IsTrue(TEncoding.ANSI.GetString(Before) = TEncoding.ANSI.GetString(TFile.ReadAllBytes(FileName)), 'the file is as it was');

    SaveXlsx(FBook, Other);
    Chk.IsTrue(TFile.Exists(Other), 'another name is taken');

    { asked for }
    FBook.DropsLosses := True;
    SaveXlsx(FBook, FileName);
    FBook.DropsLosses := False;
    SaveXlsx(FBook, FileName);
    LoadXlsx(FBook, FileName);
    Chk.AreEqual('', FBook.LossesText);
  finally
    TFile.Delete(FileName);
    if TFile.Exists(Other) then
      TFile.Delete(Other);
  end;
end;

procedure TSheetTests.WhatOfAFileStays;
begin
  MakeTable;
  var Extension := '<extLst><ext xmlns:x14="u" uri="1"><x14:table altText="매출 &amp; 표" altTextSummary="s"/></ext></extLst>';
  { a table that speaks of a style, in a file whose names have a prefix }
  ReadMapped(
    function(AName, AText: string): string
    begin
      Result := AText;
      if AName = 'xl/styles.xml' then
        Result := AText.Replace('<cellStyleXfs count="1">', '<cellStyleXfs count="2">').Replace('</cellStyleXfs>',
          '<xf numFmtId="0" fontId="0" fillId="0" borderId="0"><alignment horizontal="center"/></xf></cellStyleXfs>').Replace('</cellStyles>',
          '<cellStyle name="내 &quot;것&quot;" xfId="1"/><cellStyle name="아무도" xfId="1"/></cellStyles>')
      else if AName = 'xl/tables/table1.xml' then
        Result := Prefixed(AText).Replace('<x:tableColumn id="1"', '<x:tableColumn dataCellStyle="내 &quot;것&quot;" id="1"')
          .Replace('<x:tableColumn id="2"', '<x:tableColumn id="2" dataCellStyle="없는 것"').Replace('</x:table>', Extension.Replace(
          '<ext', '<x:ext').Replace('</ext', '</x:ext') + '</x:table>');
    end);
  for var Turn := 1 to 2 do
  begin
    Chk.AreEqual(1, Length(FSheet.Layout.Tables));
    Chk.AreEqual(Extension, FSheet.Layout.Tables[0].ExtensionXml);
    Chk.AreEqual(UsualTableStyle, FSheet.Layout.Tables[0].StyleXml);
    Chk.AreEqual(' dataCellStyle="내 &quot;것&quot;"', FSheet.Layout.Tables[0].Columns[0].Attributes);
    Chk.AreEqual('', FSheet.Layout.Tables[0].Columns[1].Attributes);
    Chk.AreEqual(1, Length(FBook.NamedStyles));
    Chk.AreEqual('내 "것"', FBook.NamedStyles[0].Name);
    Chk.IsTrue(FBook.StyleAt(FBook.NamedStyles[0].Style).HAlign = haCenter);
    Chk.AreEqual(0, Length(FBook.Losses));
    SaveAndLoad;
  end;

  { what speaks of cells or is not known is said to be lost }
  ReadChanged('xl/worksheets/sheet1.xml', '</worksheet>', '<extLst><ext xmlns:x14="u" uri="1"><x14:sparklineGroups/></ext>' +
    '<ext xmlns:x14="u" uri="2"><x14:conditionalFormattings/></ext><ext xmlns:x15="u" uri="3"><x15:slicerList/></ext>' +
    '<ext xmlns:x9="u" uri="4"><x9:other/></ext></extLst></worksheet>');
  Chk.AreEqual('sparkline conditionalFormatting slicer extension', string.Join(' ', FBook.Losses));
  Chk.AreEqual(1, Length(FSheet.Layout.Tables));
end;

procedure TSheetTests.CellStylesStay;
begin
  PutAll('A1=1;B1=2');
  FBook.ChangeStyle(FSheet, Area('A1'), procedure(var AStyle: TSheetStyle) begin AStyle.Fill := $C6EFCE; end);
  ReadMapped(
    function(AName, AText: string): string
    begin
      Result := AText;
      if AName <> 'xl/styles.xml' then
        Exit;
      { the second look of the cells is of the second style, which is the same but for the format }
      Result := AText.Replace('<cellStyleXfs count="1">', '<cellStyleXfs count="2">').Replace('</cellStyleXfs>',
        '<xf numFmtId="9" fontId="0" fillId="2" borderId="0" applyBorder="0"><alignment vertical="center"/></xf></cellStyleXfs>')
        .Replace('</cellStyles>', '<cellStyle name="좋음" xfId="1" builtinId="26"/></cellStyles>');
      var Second := Pos('fillId="2"', Copy(Result, Pos('<cellXfs', Result), MaxInt)) + Pos('<cellXfs', Result) - 1;
      Result := Copy(Result, 1, Second - 1) + Copy(Result, Second, MaxInt).Replace('xfId="0"', 'xfId="1"', []);
    end);
  for var Turn := 1 to 2 do
  begin
    Chk.AreEqual('좋음|', FSheet.Style[0, 0].Named + '|' + FSheet.Style[0, 1].Named);
    Chk.AreEqual('좋음 builtinId="26" applyBorder="0"', FBook.NamedStyles[0].Name + FBook.NamedStyles[0].Attributes + FBook.NamedStyles[0].Applies);
    Chk.AreEqual('General 0%', FSheet.Style[0, 0].NumberFormat + ' ' + FBook.StyleAt(FBook.NamedStyles[0].Style).NumberFormat);
    SaveAndLoad;
  end;
  { a change of the cell keeps the name, a cleared cell has none }
  FBook.ChangeStyle(FSheet, Area('A1'), procedure(var AStyle: TSheetStyle) begin AStyle.Bold := True; end);
  Chk.AreEqual('좋음', FSheet.Style[0, 0].Named);
  FBook.ClearAll(FSheet, Area('A1'));
  Chk.AreEqual('', FSheet.Style[0, 0].Named);
end;

procedure TSheetTests.TablesWithRowsAndColumns;
begin
  MakeTable;
  Put('F1', '=SUM(매출[금액])');
  Put('G1', '=SUM(매출[a''#b])');
  var Before := State;
  var Whole := Tables(FSheet);
  FBook.InsertRows(FSheet, 2, 2);
  Chk.AreEqual('매출 A1:D7 품목/단가 (원)/a#b/금액', Tables(FSheet));
  Put('B3', '10');
  Put('D3', '7');
  Chk.AreEqual('1407', Shown('F1'));
  FBook.Undo;
  FBook.Undo;
  FBook.Undo;
  Chk.AreEqual(Before, State);
  Chk.AreEqual(Whole, Tables(FSheet));

  FBook.DeleteRows(FSheet, 1, 3);
  Chk.AreEqual('매출 A1:D3 품목/단가 (원)/a#b/금액', Tables(FSheet));
  Chk.AreEqual('0', Shown('F1'));
  FBook.Undo;
  FBook.DeleteRows(FSheet, 4, 1);
  Chk.IsFalse(FSheet.Layout.Tables[0].HasTotals);
  Chk.AreEqual('1400', Shown('F1'));
  FBook.Undo;
  try
    FBook.DeleteRows(FSheet, 0, 1);
    Chk.IsTrue(False, 'a table without its header');
  except
    on Problem: ESpreadsheet do
      Chk.AreEqual(Before, State);
  end;

  FBook.InsertCols(FSheet, 1, 1);
  Chk.AreEqual('매출 A1:E5 품목/열1/단가 (원)/a#b/금액', Tables(FSheet));
  Chk.AreEqual('열1', Shown('B1'));
  FBook.Undo;
  FBook.DeleteCols(FSheet, 2, 1);
  Chk.AreEqual('매출 A1:C5 품목/단가 (원)/금액', Tables(FSheet));
  Chk.AreEqual('=SUM(#REF!)', Formula('F1'));
  Chk.AreEqual('=[@[단가 (원)]]*#REF!', Formula('C2'));
  FBook.Undo;
  Chk.AreEqual(Before, State);
  Chk.AreEqual(Whole, Tables(FSheet));
end;

procedure TSheetTests.TableHeaders;
begin
  MakeTable;
  Put('F1', '=SUM(매출[금액])');
  FBook.SetName('모두', '매출[금액]');
  Put('G1', '=SUM(모두)');
  var Before := State;
  Put('D1', '합계 [원]');
  Chk.AreEqual('=SUM(매출[합계 ''[원'']])', Formula('F1'));
  Chk.AreEqual('1400|1400', Shown('F1') + '|' + Shown('G1'));
  FBook.Undo;
  Chk.AreEqual(Before, State);
  Chk.AreEqual('1400', Shown('G1'));
  FBook.Redo;
  Chk.AreEqual('1400', Shown('G1'));
  { each only once, never empty, always a text }
  Put('B1', '품목');
  Chk.AreEqual('품목2', Shown('B1'));
  Put('B1', '2026');
  Chk.IsTrue(FSheet.Value[0, 1].Kind = svText);
  FBook.ClearContents(FSheet, Area('B1'));
  Chk.AreEqual('열1', Shown('B1'));
  Chk.AreEqual('=[@열1]*[@[a''#b]]', Formula('D2'));
end;

procedure TSheetTests.TablesCopiedMovedGone;
begin
  MakeTable;
  Put('F1', '=SUM(매출[금액])');
  var Before := State;
  FBook.MoveCells(FSheet, Area('A1:D5'), FSheet, 10, 2);
  Chk.AreEqual('매출 C11:F15 품목/단가 (원)/a#b/금액', Tables(FSheet));
  Chk.AreEqual('1400', Shown('F1'));
  FBook.Undo;
  Chk.AreEqual(Before, State);

  var Copied := FBook.CopySheet(FSheet);
  Chk.AreEqual('매출2 A1:D5 품목/단가 (원)/a#b/금액', Tables(Copied));
  Chk.AreEqual('=SUM(매출2[금액])', FBook.EditText(Copied, 0, 5));
  FBook.TypeIn(Copied, 1, 1, '0');
  Chk.AreEqual('1300', Copied.ShownText(0, 5));
  Chk.AreEqual('1400', Shown('F1'));
  Put('G1', '=SUM(매출2[금액])');
  FBook.DeleteSheet(Copied);
  Chk.AreEqual('#REF!', Shown('G1'));

  FBook.ClearAll(FSheet, Area('A1:D5'));
  Chk.AreEqual('', Tables(FSheet));
  Chk.AreEqual('#REF!', Shown('F1'));
  FBook.Undo;
  Chk.AreEqual('1400', Shown('F1'));
end;

procedure TSheetTests.TablesGrow;
begin
  PutAll('A1=이름;B1=값;A2=가;B2=1;A3=나;B3=2');
  FBook.AddTable(FSheet, Area('A1:B3'));
  Chk.AreEqual('표1 A1:B3 이름/값', Tables(FSheet));
  Put('D1', '=SUM(표1[값])');
  Put('E1', '=SUM(B2:B3)');
  Put('B4', '4');
  Chk.AreEqual('표1 A1:B4 이름/값', Tables(FSheet));
  Chk.AreEqual('7|7', Shown('D1') + '|' + Shown('E1'));
  FBook.Undo;
  Chk.AreEqual('표1 A1:B3 이름/값', Tables(FSheet));
  Chk.AreEqual('3|3', Shown('D1') + '|' + Shown('E1'));
  Put('C1', '메모');
  Chk.AreEqual('표1 A1:C3 이름/값/메모', Tables(FSheet));
  FBook.Undo;
  FBook.GrowsTables := False;
  Put('B4', '4');
  Chk.AreEqual('표1 A1:B3 이름/값', Tables(FSheet));
end;

procedure TSheetTests.TablesMade;
begin
  { as Excel guesses }
  PutAll('A1=a;B1=b;A2=1;B2=2');
  Chk.IsTrue(FBook.HasHeading(FSheet, Area('A1:B2')), 'over numbers');
  Put('A2', 'c'); Put('B2', 'd');
  Chk.IsFalse(FBook.HasHeading(FSheet, Area('A1:B2')), 'all texts');
  FBook.ChangeStyle(FSheet, Area('A1:B1'), procedure(var AStyle: TSheetStyle) begin AStyle.Bold := True; end);
  Chk.IsTrue(FBook.HasHeading(FSheet, Area('A1:B2')), 'bold');
  PutAll('A1=a;B1=2024;A2=c;B2=5');
  Chk.IsFalse(FBook.HasHeading(FSheet, Area('A1:B2')), 'a year is no text');
  PutAll('A1=a;A2=c;B2=5');
  Chk.IsFalse(FBook.HasHeading(FSheet, Area('A1:B2')), 'one without a name');

  { without names a row for them comes, and what is below goes down, but not what is beside }
  PutAll('A1=1;B1=2;A2=3;B2=4;A3=low;C1=side;C3=s3');
  FBook.AddTable(FSheet, Area('A1:B2'), '', False, False);
  Chk.AreEqual('표1 A1:B3 열1/열2', Tables(FSheet));
  Chk.AreEqual('1 4 low side s3', string.Join(' ', [Shown('A2'), Shown('B3'), Shown('A4'), Shown('C1'), Shown('C3')]));
  FBook.Undo;
  Chk.AreEqual('1 4 low', string.Join(' ', [Shown('A1'), Shown('B2'), Shown('A3')]));
  Chk.AreEqual('', Tables(FSheet));
  PutAll('A1=a;B1=b;A2=low;A3=low3');
  FBook.AddTable(FSheet, Area('A1:B1'));
  Chk.AreEqual('표1 A1:B2 a/b', Tables(FSheet));
  Chk.AreEqual(' low low3', string.Join(' ', [Shown('A2'), Shown('A3'), Shown('A4')]));
end;

procedure TSheetTests.TableTotals;
begin
  PutAll('A1=이름;B1=수;C1=값;A2=가;B2=1;C2=2;A3=나;B3=3;C3=4;A5=low;E5=side;F1==A5;F2==SUM(A1:A9);F3==SUM(A1:E9)');
  FBook.AddTable(FSheet, Area('A1:C3'));
  FBook.ShowTotals(FSheet, 0);
  Chk.AreEqual('표1 A1:C4 이름/수/값', Tables(FSheet));
  Chk.AreEqual('요약||6|=SUBTOTAL(109,[값])', string.Join('|', [Shown('A4'), Shown('B4'), Shown('C4'), Formula('C4')]));
  Chk.AreEqual('low|side|=A6|=SUM(A1:A10)|=SUM(A1:E9)', string.Join('|', [Shown('A6'), Shown('E5'), Formula('F1'), Formula('F2'), Formula('F3')]));
  { what stood there comes back }
  Put('A4', '모두');
  Put('B4', '=SUBTOTAL(101,표1[수])');
  Put('C4', '');
  FBook.ShowTotals(FSheet, 0, False);
  Chk.AreEqual('표1 A1:C3 이름/수/값', Tables(FSheet));
  Chk.AreEqual('low||=A5', string.Join('|', [Shown('A5'), Shown('A4'), Formula('F1')]));
  Put('B1', '개수');
  FBook.ShowTotals(FSheet, 0);
  Chk.AreEqual('모두|2||=SUBTOTAL(101,[개수])', string.Join('|', [Shown('A4'), Shown('B4'), Shown('C4'), Formula('B4')]));
  FBook.Undo;
  Chk.AreEqual('표1 A1:C3 이름/개수/값', Tables(FSheet));
  Chk.AreEqual('low', Shown('A5'));

  { days and texts are counted; a wider table below stays where it is }
  PutAll('A1=a;B1=b;A2=1;B2=2027-01-02;A5=k;B5=l;C5=m;A6=1');
  FBook.AddTable(FSheet, Area('A1:B2'));
  FBook.AddTable(FSheet, Area('A5:C6'));
  FBook.ShowTotals(FSheet, 0);
  Chk.AreEqual('1|=SUBTOTAL(103,[b])', Shown('B3') + '|' + Formula('B3'));
  Chk.AreEqual('표1 A1:B3 a/b 표2 A5:C6 k/l/m', Tables(FSheet));
  FBook.ShowTotals(FSheet, 0, False);
  Chk.AreEqual('표1 A1:B2 a/b 표2 A5:C6 k/l/m', Tables(FSheet));
  { only the sum that was asked for }
  FBook.SumBelowTable(FSheet, 0, 0);
  Chk.AreEqual('=SUBTOTAL(109,[a])|', Formula('A3') + '|' + Shown('B3'));
end;

procedure TSheetTests.ColumnsFilled;

  procedure Check(const AWhat, ACells, ACell, AText, AExpected: string);
  begin
    PutAll('A1=n;B1=v;C1=c;A2=a;B2=2;A3=b;B3=3;A4=c;B4=4');
    FBook.AddTable(FSheet, Area('A1:C4'));
    for var Item in ACells.Split([';'], TStringSplitOptions.ExcludeEmpty) do
    begin
      var At := Pos('=', Item);
      var Place := Area(Copy(Item, 1, At - 1));
      Put(Copy(Item, 1, At - 1), Copy(Item, At + 1, MaxInt));
      FBook.FillTableColumn(FSheet, Place.Top, Place.Left);
    end;
    Put(ACell, AText);
    FBook.FillTableColumn(FSheet, Area(ACell).Top, Area(ACell).Left);
    var Col := ACell[1];
    Chk.AreEqual(AExpected, FBook.EditText(FSheet, 1, Ord(Col) - 65) + ' ' + FBook.EditText(FSheet, 2, Ord(Col) - 65) + ' ' +
      FBook.EditText(FSheet, 3, Ord(Col) - 65), AWhat);
  end;

begin
  Check('empty', '', 'C3', '=B3*2', '=B2*2 =B3*2 =B4*2');
  { first the others, then the one that was typed }
  FBook.Undo;
  Chk.AreEqual('|6|', string.Join('|', [Shown('C2'), Shown('C3'), Shown('C4')]));
  FBook.Undo;
  Chk.AreEqual('', Shown('C3'));
  Check('a number there', 'C4=7', 'C3', '=B3*2', ' =B3*2 7');
  Check('another formula', 'C2==B2*2', 'C3', '=B3*3', '=B2*3 =B3*3 =B4*3');
  Check('an exception', 'C2==B2*2;C4=7', 'C3', '=B3*3', '=B2*2 =B3*3 7');
  Check('a value', 'C2==B2*2', 'C3', '7', '=B2*2 7 =B4*2');
  Check('above the sheet', '', 'C3', '=B1+H1', ' =B1+H1 ');
  Check('beside the table', '', 'D3', '=B3*5', '=B2*5 =B3*5 =B4*5');
  Chk.AreEqual('표1 A1:D4 n/v/c/열1', Tables(FSheet));
  { below it a sum keeps to what it sums }
  Check('below the table', 'B5==SUM(B2:B4)', 'A6', 'x', 'a b c');
  Chk.AreEqual('=SUM(B2:B4)|표1 A1:C6 n/v/c', Formula('B5') + '|' + Tables(FSheet));
  Check('of itself', '', 'C5', '=SUM(표1[v])', '  ');
  Chk.AreEqual('9|표1 A1:C4 n/v/c', Shown('C5') + '|' + Tables(FSheet));
  { emptied, it knows no formula }
  Check('typed', '', 'C2', '=B2', '=B2 =B3 =B4');
  FBook.ClearContents(FSheet, Area('C2:C4'));
  Put('A5', 'd');
  Chk.AreEqual('', Formula('C5'));
end;

procedure TSheetTests.UnknownIsNotEmpty;
begin
  PutAll('A1=2;B1==A1*3;C1==A1*4');
  ReadChanged('xl/worksheets/sheet1.xml', '<f>A1*3</f>', '<f>없는함수(A1)</f>');
  Chk.AreEqual('6', Shown('B1'), 'the value of the file');
  Put('A1', '5');
  Chk.AreEqual('6', Shown('B1'));
  for var Item in ['없는함수(A1)~#NAME?', 'SUM(없는표[금액])~#REF!', '[1]Sheet1!A1~#REF!', '''[1]Sheet 1''!A1~#REF!'] do
  begin
    var Parts := Item.Split(['~']);
    TearDown;
    SetUp;
    PutAll('A1=2;B1==A1*3');
    ReadChanged('xl/worksheets/sheet1.xml', '<f>A1*3</f><v>6</v>', '<f>' + Parts[0] + '</f>');
    Chk.AreEqual(Parts[1], Shown('B1'), Parts[0]);
    Chk.AreEqual('=' + Parts[0], Formula('B1'));
  end;
end;

{ to the last digit what the numbers come to one after the other, as in Excel, however the sums are asked for }
procedure TSheetTests.RunningSums;
const
  Last = 700;

  procedure Check(const AWhat: string);
  begin
    var Down: Double := 0;
    var Both: Double := 0;
    var Count := 0;
    for var I := 1 to Last do
    begin
      var First := FSheet.Value[I - 1, 0];
      var Second := FSheet.Value[I - 1, 1];
      if First.Kind = svNumber then
      begin
        Down := Added(Down, First.Number);
        Both := Added(Both, First.Number);
        Inc(Count);
      end;
      if Second.Kind = svNumber then
        Both := Added(Both, Second.Number);
      if FSheet.Value[I - 1, 3].Number <> Down then
        Fail(AWhat + ' D' + IntToStr(I));
      if FSheet.Value[I - 1, 4].Number <> Both then
        Fail(AWhat + ' E' + IntToStr(I));
      if (Count > 0) and (FSheet.Value[I - 1, 5].Number <> Down / Count + Count) then
        Fail(AWhat + ' F' + IntToStr(I));
      var Up: Double := 0;
      if I mod 50 = 0 then
      begin
        for var J := I to Last do
          if FSheet.Value[J - 1, 0].Kind = svNumber then
            Up := Added(Up, FSheet.Value[J - 1, 0].Number);
        if FSheet.Value[I - 1, 6].Number <> Up then
          Fail(AWhat + ' G' + IntToStr(I));
      end;
    end;
  end;

begin
  FBook.BeginChange;
  for var I := 1 to Last do
  begin
    var Row := IntToStr(I);
    if I mod 13 = 0 then
      Put('A' + Row, '글')
    else
      Put('A' + Row, PlainNumber(((I * 7919) mod 1000 - 400) / 10));
    Put('B' + Row, '=A' + IntToStr(Last + 1 - I) + '&""');
    if I mod 3 = 0 then
      Put('B' + Row, '=' + IntToStr(I) + '/7');
  end;
  { the longest first, too }
  for var I := Last downto 1 do
  begin
    var Row := IntToStr(I);
    Put('D' + Row, '=SUM(A$1:A' + Row + ')');
    Put('E' + Row, '=SUM(A$1:B' + Row + ')');
    Put('F' + Row, '=AVERAGE(A$1:A' + Row + ')+COUNT(A$1:A' + Row + ')');
    Put('G' + Row, '=SUM(A' + Row + ':A$' + IntToStr(Last) + ')');
  end;
  FBook.EndChange;
  Check('first');
  Put('A300', '0.7');
  Check('typed');
  Put('A301', 'x');
  Check('text');
  FBook.Undo;
  Check('undone');
  { an error stops those that read it and no other }
  Put('A500', '=1/0');
  Chk.AreEqual('#DIV/0!', Shown('D500'));
  Chk.AreEqual('#DIV/0!', Shown('G500'));
  Chk.IsTrue(FSheet.Value[498, 3].Kind = svNumber);
  Chk.IsTrue(FSheet.Value[500, 6].Kind = svNumber);
  Put('A500', '1');
  Check('without the error');
  { one that reads the sums above it }
  Put('H1', '1');
  FBook.BeginChange;
  for var I := 2 to 200 do
    Put('H' + IntToStr(I), '=SUM(H$1:H' + IntToStr(I - 1) + ')/1024+1');
  FBook.EndChange;
  var Sum: Double := 0;
  for var I := 2 to 200 do
  begin
    Sum := Added(Sum, FSheet.Value[I - 2, 7].Number);
    Chk.IsTrue(FSheet.Value[I - 1, 7].Number = Sum / 1024 + 1, 'H' + IntToStr(I));
  end;
  { a circle }
  Put('H50', '=SUM(H$1:H200)');
  Chk.IsTrue(FBook.HasCircle);
end;

procedure TSheetTests.RunningBests;
const
  Last = 300;

  procedure Check(const AWhat: string);
  begin
    var Largest: Double := 0;
    var Smallest: Double := 0;
    var Count := 0;
    for var I := 1 to Last do
    begin
      var Value := FSheet.Value[I - 1, 0];
      if Value.Kind = svNumber then
      begin
        Largest := if Count = 0 then Value.Number else Max(Largest, Value.Number);
        Smallest := if Count = 0 then Value.Number else Min(Smallest, Value.Number);
        Inc(Count);
      end;
      if (FSheet.Value[I - 1, 1].Number <> Largest) or (FSheet.Value[I - 1, 2].Number <> Smallest) or
        (FSheet.Value[I - 1, 3].Number <> Max(Largest, 5)) then
        Fail(AWhat + ' ' + IntToStr(I));
    end;
  end;

begin
  for var IsUp in [False, True] do
  begin
    PutAll('A1=x');
    FBook.BeginChange;
    for var J := 1 to Last do
    begin
      var I := if IsUp then J else Last + 1 - J;
      var Row := IntToStr(I);
      { the first ones are texts, the first number is below zero }
      Put('A' + Row, if (I < 40) or (I mod 11 = 0) then 't' else IntToStr((I * 7919) mod 1000 - 900));
      Put('B' + Row, '=MAX(A$1:A' + Row + ')');
      Put('C' + Row, '=MIN(A$1:A' + Row + ')');
      Put('D' + Row, '=MAX(5,A$1:A' + Row + ')');
    end;
    FBook.EndChange;
    Check('first');
    Put('A100', '5000');
    Check('typed');
    Put('A100', '-5000');
    Check('typed again');
    Put('A200', '=1/0');
    Chk.AreEqual('#DIV/0!', Shown('B200') );
    Chk.AreEqual('#DIV/0!', Shown('D300'));
    Chk.AreEqual('-5000', Shown('C199'));
    Put('A200', '=SUM(A100,1)');
    Check('without the error');
  end;
end;

procedure TSheetTests.TableToRange;
begin
  PutAll('A1=품목;B1=수량;C1=값;D1=계;A2=a;B2=2;C2=5;A3=b;B3=3;C3=6;A4=c;B4=4;C4=7');
  var Other := FBook.AddSheet('다른 시트');
  FBook.AddTable(FSheet, Area('A1:D4'), '매출');
  Put('D2', '=[@수량]*[@값]');
  FBook.FillTableColumn(FSheet, 1, 3);
  FBook.ShowTotals(FSheet, 0);
  FBook.SetName('이름1', '매출[값]');
  var Texts: TArray<string> := ['=SUM(매출[값])', '=SUM(이름1)', '=SUM(매출)', '=SUM(매출[#All])', '=COUNTA(매출[#Headers])', '=매출[[#Totals],[계]]',
    '=SUM(매출[[수량]:[값]])', '=SUM(매출[[#All],[값]])', '=ROWS(매출[[#Headers],[#Data],[값]])', '=매출[@값]'];
  for var I := 0 to High(Texts) do
    FBook.TypeIn(FSheet, 7 + I, 0, Texts[I]);
  Put('F3', '=SUM(매출[@])');
  FBook.TypeIn(Other, 0, 0, '=SUM(매출[수량]*매출[값])');
  FSheet.Book.ChangeStyle(FSheet, Area('A2'), procedure(var AStyle: TSheetStyle) begin AStyle.Fill := $FF0000; end);
  { b alone is seen }
  FBook.SetFilterColumn(FSheet, 0, TFilterColumn.OfValues(0, ['b'], False));
  Chk.IsTrue(FSheet.IsHiddenRow(1), 'filtered');

  var Note: TFunc<string> :=
    function: string
    begin
      Result := '';
      for var I := 0 to 20 do
        for var J := 0 to 5 do
          Result := Result + FBook.EditText(FSheet, I, J) + '~' + FSheet.ShownText(I, J) + '~' + FSheet.LookAt(I, J).Key + '|';
      Result := Result + FBook.EditText(Other, 0, 0) + FBook.Names[0].Text + BoolToStr(FSheet.IsHiddenRow(1), True);
    end;
  var Before := Note();
  FBook.ConvertToRange(FSheet, 0);
  Chk.AreEqual(0, Length(FSheet.Layout.Tables));
  Chk.IsFalse(FSheet.IsHiddenRow(1), 'seen');
  { as Excel writes them }
  var Home := FSheet.Name + '!';
  var Wanted: TArray<string> := ['=SUM(#$C$2:$C$4)', '=SUM(이름1)', '=SUM(#$A$2:$D$4)', '=SUM(#$A$1:$D$5)', '=COUNTA(#$A$1:$D$1)', '=#$D$5',
    '=SUM(#$B$2:$C$4)', '=SUM(#$C$1:$C$5)', '=ROWS(#$C$1:$C$4)', '=#VALUE!'];
  for var I := 0 to High(Wanted) do
    Chk.AreEqual(Wanted[I].Replace('=#VALUE!', '=!').Replace('#', Home).Replace('=!', '=#VALUE!'), FBook.EditText(FSheet, 7 + I, 0));
  Chk.AreEqual('=' + Home + '$B3*' + Home + '$C3', FBook.EditText(FSheet, 2, 3));
  Chk.AreEqual('=SUM(' + Home + '$A3:$D3)', FBook.EditText(FSheet, 2, 5));
  Chk.AreEqual('=SUM(' + Home + '$B$2:$B$4*' + Home + '$C$2:$C$4)', FBook.EditText(Other, 0, 0));
  Chk.AreEqual(Home + '$C$2:$C$4', FBook.Names[0].Text);
  Chk.AreEqual('18', Shown('A8'));
  Chk.AreEqual('56', Shown('A13'));
  { the style is that of the cells now, but not over their own }
  Chk.IsTrue(FSheet.Style[0, 0].Bold, 'bold');
  Chk.IsTrue(FSheet.Style[0, 0].Fill <> NoColor, 'header');
  Chk.AreEqual($FF0000, FSheet.Style[1, 0].Fill);
  Chk.AreEqual(NoColor, FSheet.Style[2, 1].Fill);
  Chk.IsTrue(FSheet.Style[3, 1].Fill <> NoColor, 'stripe');
  var After := Note();
  FBook.Undo;
  Chk.AreEqual(Before, Note());
  { the formulas go by the table again }
  Put('C3', '9');
  Chk.AreEqual('21', Shown('A8'));
  FBook.Undo;
  FBook.ConvertToRange(FSheet, 0);
  Chk.AreEqual(After, Note());
  var Place: TSheetArea;
  var PlaceSheet: TSheet;
  Chk.IsTrue(FBook.LastPlace(PlaceSheet, Place), 'place');
  Chk.AreEqual('A1:F17', Place.Address);
end;

procedure TSheetTests.TableOverMerged;
begin
  PutAll('A1=품목;B1=수량;A2=a;B2=2;C2=5;B3=3;C3=6;A4=c;B4=4;C4=7;A8=tail');
  for var Place in ['A2:A3', 'B1:C1', 'D4:E4', 'F1:F2'] do
    FBook.Merge(FSheet, Area(Place));
  FBook.AddTable(FSheet, Area('A1:D4'));
  Chk.AreEqual('A1:E4', FSheet.Layout.Tables[0].Area.Address);
  Chk.AreEqual(1, Length(FSheet.Layout.Merges));
  Chk.AreEqual('F1:F2', FSheet.Layout.Merges[0].Address);
  FBook.Undo;
  Chk.AreEqual(4, Length(FSheet.Layout.Merges));
  Chk.AreEqual(0, Length(FSheet.Layout.Tables));
  Chk.AreEqual('A2:A3', FSheet.MergeAt(2, 0).Address);
  { without names the rows go down }
  FBook.Merge(FSheet, Area('A4:A5'));
  FBook.AddTable(FSheet, Area('A1:C4'), '', False, False);
  Chk.AreEqual('A1:C6', FSheet.Layout.Tables[0].Area.Address);
  Chk.AreEqual('품목 a c tail', Shown('A2') + ' ' + Shown('A3') + ' ' + Shown('A5') + ' ' + Shown('A9'));
  Chk.IsTrue(FSheet.MergeAt(4, 0).IsCell);
  FBook.Undo;
  Chk.AreEqual('A4:A5', FSheet.MergeAt(3, 0).Address);
  Chk.AreEqual('품목 tail', Shown('A1') + ' ' + Shown('A8'));
end;

{ one formula alone looks at each cell; worked out together they go by the rows of each value, and come to the same bits }
procedure TSheetTests.ConditionsByIndex;
const
  Last = 120;
  Formulas: array[0..11] of string = ('=COUNTIF(A$1:A#,A#)', '=COUNTIF(A$1:A$120,A#)', '=SUMIF(A$1:A$120,A#,B$1:B$120)', '=SUMIF(A$1:A#,A#,B$1)',
    '=SUMIF(A:A,A#,B:B)', '=IFERROR(AVERAGEIF(A$1:A$120,A#,B$1:B$120),"none")', '=COUNTIFS(A$1:A$120,A#,C$1:C$120,C#)',
    '=SUMIFS(B$1:B$120,C$1:C$120,C#,A$1:A$120,A#)', '=SUMIFS(B$1:B$120,A$1:A$120,A#,B$1:B$120,">1")',
    '=COUNTIF(A$1:A$120,"<>"&A#)', '=SUMIF(A#:A$120,A#,B#:B$120)', '=SUMIF(D$1:D$120,D#)');
  Kinds: array[0..15] of string = ('a', 'A', '가나', '=0.1+0.2', '0.3', '''0.3', 'co-op', 'coop', 'é', 'É', 'TRUE', '=1/0', '', 'a*', '=1/3', '0');
begin
  for var Turn := 1 to 3 do
  begin
    PutAll('A1=x');
    FBook.BeginChange;
    var Seed := Turn * 7919;
    var Next := function(AMost: Integer): Integer
      begin
        Seed := (Seed * 1103 + 12345) mod 1000003;
        Result := Seed mod AMost;
      end;
    for var I := 1 to Last do
    begin
      var Row := IntToStr(I);
      Put('A' + Row, Kinds[Next(Length(Kinds))]);
      Put('B' + Row, if Next(9) = 0 then 'text' else PlainNumber((Next(2000) - 700) / 7));
      Put('C' + Row, 'k' + IntToStr(Next(4)));
      Put('D' + Row, '=ROUND(B' + Row + ',0)');
    end;
    if Turn = 2 then
      Put('B60', '=1/0');
    FBook.EndChange;
    { alone }
    for var I := 1 to Last do
      for var J := 0 to High(Formulas) do
        Put(ColumnName(5 + J) + IntToStr(I), Formulas[J].Replace('#', IntToStr(I)));
    var Alone: TArray<TSheetValue> := nil;
    for var I := 1 to Last do
      for var J := 0 to High(Formulas) do
        Alone := Alone + [FSheet.Value[I - 1, 5 + J]];
    for var Again := 1 to 2 do
    begin
      FBook.Calculate;
      for var I := 1 to Last do
        for var J := 0 to High(Formulas) do
        begin
          var Old := Alone[(I - 1) * Length(Formulas) + J];
          var New := FSheet.Value[I - 1, 5 + J];
          if (Old.Kind <> New.Kind) or (Old.Text <> New.Text) or (PInt64(@Old.Number)^ <> PInt64(@New.Number)^) then
            Fail(Format('%d %s for %s: %s, together %s', [Turn, Formulas[J].Replace('#', IntToStr(I)), Shown('A' + IntToStr(I)),
              Old.Text + PlainNumber(Old.Number, 17), New.Text + PlainNumber(New.Number, 17)]));
        end;
    end;
  end;

  { what changes in the range counts }
  Put('A1', '가나');
  var Before := StrToInt(Shown('G1'));
  if Before < 2 then
    Fail('too few');
  for var I := 2 to Last do
    Put('A' + IntToStr(I), '가나');
  Chk.AreEqual(IntToStr(Last), Shown('G1'));
  FBook.Undo;
  Chk.AreEqual(IntToStr(Last - 1), Shown('G1'));
end;

procedure TSheetTests.ConditionsThatAreErrors;
begin
  { sums that Excel rounds twice, and ones like them that it does not }
  var Whole: Double := 2790.229837854144;
  var Part: Double := 0.6916506020982068;
  Chk.IsTrue(Added(Whole, Part) = 2790.9214884562425);
  Chk.IsTrue(Added(-Whole, -Part) = -2790.9214884562425);
  Part := 0.69165;
  Chk.IsTrue(Added(Whole, Part) = Whole + Part);
  Chk.IsTrue(IsInfinite(Added(1E308, 1E308)));

  PutAll('A1==1/0;A2==NA();A3=3;B1=5;B2=6;B3=7');
  for var Item in ['=COUNTIF(A1:A3,1/0)~1', '=COUNTIF(A1:A3,A2)~1', '=COUNTIF(A1:A3,SQRT(-1))~0', '=SUMIF(A1:A3,NA(),B1:B3)~6',
    '=COUNTIFS(A1:A3,1/0)~1', '=SUMIFS(B1:B3,A1:A3,NA())~6'] do
  begin
    var Parts := Item.Split(['~']);
    Put('D1', Parts[0]);
    Chk.AreEqual(Parts[1], Shown('D1'), Parts[0]);
  end;
end;

initialization
  RegisterTest(TSheetTests);

end.
