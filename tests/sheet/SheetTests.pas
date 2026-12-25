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
    procedure Put(const ACell, AText: string);
    function Shown(const ACell: string): string;
    function Formula(const ACell: string): string;
    function Area(const AText: string): TSheetArea;
    { the formulas, else the shown texts, of a line of cells, with | between them }
    function Line(const AText: string): string;
    procedure Fill(const ASource, ATarget: string; AIsOther: Boolean = False);
    function State: string;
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
    procedure FilesThereAndBack;
  end;

implementation

{$REGION 'uses'}
uses
  Data.Sheet.Formulas,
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
  for var Round := 1 to 2 do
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

initialization
  RegisterTest(TSheetTests);

end.
