unit Data.Sheet.Search;

{ Finding and replacing in a workbook as Excel does it: * and ? stand for other letters and ~ takes that from them; the
  formulas and the values as they are typed are searched, or what the cells show; what is replaced is typed anew. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sheet.Types,
  Data.Sheet.Book;
{$ENDREGION}

type
  TSheetSearch = record
    Text: string;
    Replacement: string;
    MatchesCase: Boolean;
    IsWholeCell: Boolean;
    { what the cells show, not what is in them; replacing always looks at what is in them }
    LooksAtValues: Boolean;
    ByColumns: Boolean;
    IsWholeBook: Boolean;
    { only in these cells of the sheet; nil in all of them }
    Areas: TArray<TSheetArea>;
  end;

  TSheetHit = record
    Sheet: TSheet;
    Row: Integer;
    Col: Integer;
  end;

function HasMatch(const ASearch: TSheetSearch; const AText: string): Boolean;
{ AText with every match replaced }
function ReplacedText(const ASearch: TSheetSearch; const AText: string): string;
function IsHit(const ASearch: TSheetSearch; ASheet: TSheet; ARow, ACol: Integer): Boolean;
{ the next one behind AFrom, at the end from the beginning again; AFrom itself comes last }
function FindNextHit(ABook: TSheetBook; const ASearch: TSheetSearch; const AFrom: TSheetHit; AIsBack: Boolean;
  out AHit: TSheetHit): Boolean;
{ all of them, in their order from AFrom's sheet on }
function FindAllHits(ABook: TSheetBook; const ASearch: TSheetSearch; ASheet: TSheet): TArray<TSheetHit>;
{ False when nothing in the cell matches; ESpreadsheet when it would be a wrong formula, and the cell stays }
function ReplaceInCell(ABook: TSheetBook; const ASearch: TSheetSearch; const AHit: TSheetHit): Boolean;
{ in one step; how many cells. AProblem is that of the formula it stopped at, '' none }
function ReplaceAllHits(ABook: TSheetBook; const ASearch: TSheetSearch; ASheet: TSheet; out AProblem: string): Integer;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Lang,
  Data.Sheet.Formats;
{$ENDREGION}

type
  TPieceKind = (pkLetter, pkAnyLetter, pkAnything);

  TPiece = record
    Kind: TPieceKind;
    Letter: Char;
  end;

  TPattern = record
    Pieces: TArray<TPiece>;
    MatchesCase: Boolean;
    IsWhole: Boolean;
    { nothing is like it: a ~ at its end }
    IsImpossible: Boolean;
    class function Make(const ASearch: TSheetSearch): TPattern; static;
    function Prepared(const AText: string): string;
    { AText is a prepared one; AEnd is behind the match }
    function MatchAt(const AText: string; AStart: Integer; out AEnd: Integer): Boolean;
    function Find(const AText: string; AFrom: Integer; out AStart, AEnd: Integer): Boolean;
  end;

{ ---- patterns ---- }

class function TPattern.Make(const ASearch: TSheetSearch): TPattern;
begin
  Result.Pieces := nil;
  Result.MatchesCase := ASearch.MatchesCase;
  Result.IsWhole := ASearch.IsWholeCell;
  Result.IsImpossible := ASearch.Text = '';
  var Text := Result.Prepared(ASearch.Text);
  var I := 1;
  while I <= Length(Text) do
  begin
    var Piece: TPiece;
    Piece.Kind := pkLetter;
    Piece.Letter := Text[I];
    case Text[I] of
      '*': Piece.Kind := pkAnything;
      '?': Piece.Kind := pkAnyLetter;
      '~':
        begin
          Inc(I);
          if I > Length(Text) then
          begin
            Result.IsImpossible := True;
            Exit;
          end;
          Piece.Letter := Text[I];
        end;
    end;
    Result.Pieces := Result.Pieces + [Piece];
    Inc(I);
  end;
end;

function TPattern.Prepared(const AText: string): string;
begin
  Result := if MatchesCase then AText else AnsiUpperCase(AText);
end;

function TPattern.MatchAt(const AText: string; AStart: Integer; out AEnd: Integer): Boolean;
begin
  { the last * and where it was tried last: only that one can still take more }
  var StarAt := -1;
  var StarEnd := 0;
  var At := AStart;
  var I := 0;
  repeat
    if I = Length(Pieces) then
    begin
      if not IsWhole or (At > Length(AText)) then
      begin
        AEnd := At;
        Exit(True);
      end;
    end
    else if Pieces[I].Kind = pkAnything then
    begin
      if I = High(Pieces) then
      begin
        AEnd := Length(AText) + 1;
        Exit(True);
      end;
      StarAt := I;
      StarEnd := At;
      Inc(I);
      Continue;
    end
    else if (At <= Length(AText)) and ((Pieces[I].Kind = pkAnyLetter) or (Pieces[I].Letter = AText[At])) then
    begin
      Inc(I);
      Inc(At);
      Continue;
    end;
    { not so: the * takes one letter more }
    if (StarAt < 0) or (StarEnd > Length(AText)) then
      Exit(False);
    Inc(StarEnd);
    At := StarEnd;
    I := StarAt + 1;
  until False;
end;

function TPattern.Find(const AText: string; AFrom: Integer; out AStart, AEnd: Integer): Boolean;
begin
  if IsImpossible then
    Exit(False);
  for var I := AFrom to (if IsWhole then Min(1, Length(AText)) else Length(AText)) do
    if MatchAt(AText, I, AEnd) then
    begin
      AStart := I;
      Exit(True);
    end;
  Result := False;
end;

function HasMatch(const ASearch: TSheetSearch; const AText: string): Boolean;
begin
  var Pattern := TPattern.Make(ASearch);
  var First, Behind: Integer;
  Result := Pattern.Find(Pattern.Prepared(AText), 1, First, Behind);
end;

function ReplacedText(const ASearch: TSheetSearch; const AText: string): string;
begin
  var Pattern := TPattern.Make(ASearch);
  var Prepared := Pattern.Prepared(AText);
  Result := '';
  var At := 1;
  var First, Behind: Integer;
  while Pattern.Find(Prepared, At, First, Behind) do
  begin
    Result := Result + Copy(AText, At, First - At) + ASearch.Replacement;
    if Behind = First then
    begin
      Result := Result + Copy(AText, First, 1);
      Inc(Behind);
    end;
    At := Behind;
  end;
  Result := Result + Copy(AText, At, MaxInt);
end;

{ ---- cells ---- }

{ what is in the cell, without the ' before a text }
function TextIn(ASheet: TSheet; ARow, ACol: Integer): string;
begin
  var Cell := ASheet.CellAt(ARow, ACol);
  if Cell = nil then
    Exit('');
  Result := if (Cell.Formula = nil) and (Cell.Value.Kind = svText) then Cell.Value.Text
    else ASheet.Book.EditText(ASheet, ARow, ACol);
end;

function IsLikely(const APattern: TPattern; const ASearch: TSheetSearch; ASheet: TSheet; ARow, ACol: Integer): Boolean;
begin
  if ASheet.CellAt(ARow, ACol) = nil then
    Exit(False);
  if ASearch.Areas <> nil then
  begin
    var IsInside := False;
    for var Area in ASearch.Areas do
      IsInside := IsInside or Area.Contains(ARow, ACol);
    if not IsInside then
      Exit(False);
  end;
  { what is hidden shows nothing }
  if ASearch.LooksAtValues and (ASheet.IsHiddenRow(ARow) or ASheet.IsHiddenCol(ACol)) then
    Exit(False);
  var Text := if ASearch.LooksAtValues then ASheet.ShownText(ARow, ACol) else TextIn(ASheet, ARow, ACol);
  var First, Behind: Integer;
  Result := (Text <> '') and APattern.Find(APattern.Prepared(Text), 1, First, Behind);
end;

function IsHit(const ASearch: TSheetSearch; ASheet: TSheet; ARow, ACol: Integer): Boolean;
begin
  Result := IsLikely(TPattern.Make(ASearch), ASearch, ASheet, ARow, ACol);
end;

{ the cells of a sheet one after another: AAt counts along the rows, or down the columns }
function HitAt(ASheet: TSheet; AByColumns: Boolean; AAt: Int64): TSheetHit;
begin
  Result.Sheet := ASheet;
  var Size := if AByColumns then ASheet.UsedRows else ASheet.UsedCols;
  Result.Row := if AByColumns then Integer(AAt mod Size) else Integer(AAt div Size);
  Result.Col := if AByColumns then Integer(AAt div Size) else Integer(AAt mod Size);
end;

function FindNextHit(ABook: TSheetBook; const ASearch: TSheetSearch; const AFrom: TSheetHit; AIsBack: Boolean;
  out AHit: TSheetHit): Boolean;
begin
  var Pattern := TPattern.Make(ASearch);
  var Step := if AIsBack then -1 else 1;
  var Sheets := if ASearch.IsWholeBook and (ASearch.Areas = nil) then ABook.SheetCount else 1;
  var Home := ABook.IndexOf(AFrom.Sheet);
  { AFrom's sheet twice: behind it, and at the end what is before it }
  for var I := 0 to Sheets do
  begin
    var Cells := AFrom.Sheet;
    if I < Sheets then
      Cells := ABook.Sheet((Home + I * Step + Sheets) mod ABook.SheetCount);
    if Sheets = 1 then
      Cells := AFrom.Sheet;
    var Count := Int64(Cells.UsedRows) * Cells.UsedCols;
    if Count = 0 then
      Continue;
    var First: Int64 := if AIsBack then Count - 1 else 0;
    var Last: Int64 := if AIsBack then 0 else Count - 1;
    if (I = 0) or (I = Sheets) then
    begin
      { the place of AFrom, which may be outside of what is used }
      var Lines := if ASearch.ByColumns then Cells.UsedCols else Cells.UsedRows;
      var Size := if ASearch.ByColumns then Cells.UsedRows else Cells.UsedCols;
      var Line := if ASearch.ByColumns then AFrom.Col else AFrom.Row;
      var Place := if ASearch.ByColumns then AFrom.Row else AFrom.Col;
      { the first one that is not before it }
      var Here := if Line >= Lines then Count else Int64(Line) * Size + Min(Place, Size);
      var IsOn := (Line < Lines) and (Place < Size);
      if I = 0 then
        First := if AIsBack then Here - 1 else (if IsOn then Here + 1 else Here)
      else
        Last := if AIsBack or IsOn then Here else Here - 1;
    end;
    var At := First;
    while if AIsBack then At >= Last else At <= Last do
    begin
      if At < Count then
      begin
        var Hit := HitAt(Cells, ASearch.ByColumns, At);
        if IsLikely(Pattern, ASearch, Cells, Hit.Row, Hit.Col) then
        begin
          AHit := Hit;
          Exit(True);
        end;
      end;
      Inc(At, Step);
    end;
  end;
  Result := False;
end;

function FindAllHits(ABook: TSheetBook; const ASearch: TSheetSearch; ASheet: TSheet): TArray<TSheetHit>;
begin
  Result := nil;
  var Found := 0;
  var Pattern := TPattern.Make(ASearch);
  var Sheets := if ASearch.IsWholeBook and (ASearch.Areas = nil) then ABook.SheetCount else 1;
  for var I := 0 to Sheets - 1 do
  begin
    var Cells := if Sheets = 1 then ASheet else ABook.Sheet((ABook.IndexOf(ASheet) + I) mod Sheets);
    var At: Int64 := 0;
    while At < Int64(Cells.UsedRows) * Cells.UsedCols do
    begin
      var Hit := HitAt(Cells, ASearch.ByColumns, At);
      if IsLikely(Pattern, ASearch, Cells, Hit.Row, Hit.Col) then
      begin
        if Found = Length(Result) then
          SetLength(Result, Max(16, Found * 2));
        Result[Found] := Hit;
        Inc(Found);
      end;
      Inc(At);
    end;
  end;
  SetLength(Result, Found);
end;

{ ---- replacing ---- }

function ReplaceInCell(ABook: TSheetBook; const ASearch: TSheetSearch; const AHit: TSheetHit): Boolean;
begin
  var Search := ASearch;
  Search.LooksAtValues := False;
  if not IsHit(Search, AHit.Sheet, AHit.Row, AHit.Col) then
    Exit(False);
  Result := True;
  var Cell := AHit.Sheet.CellAt(AHit.Row, AHit.Col);
  var Text := ReplacedText(Search, TextIn(AHit.Sheet, AHit.Row, AHit.Col));
  if (Cell.Formula <> nil) and Cell.Formula.IsArray and Text.StartsWith('=') then
  begin
    ABook.SetArrayFormula(AHit.Sheet, Cell.Formula.Area, Text);
    Exit;
  end;
  { a text that was marked as one stays one }
  if (Text <> '') and (Cell.Formula = nil) and (Cell.Value.Kind = svText) and
    (ABook.EditText(AHit.Sheet, AHit.Row, AHit.Col) <> Cell.Value.Text) then
    Text := '''' + Text;
  { 12% without its % is 12, though 12 typed there would be 12% }
  var Format: string;
  var Plain := ReadTyped(Text, Format);
  if Plain.IsNumber and (Format = '') and (Pos('%', AHit.Sheet.Style[AHit.Row, AHit.Col].NumberFormat) > 0) then
    ABook.SetCellValue(AHit.Sheet, AHit.Row, AHit.Col, Plain)
  else if not ABook.TypeIn(AHit.Sheet, AHit.Row, AHit.Col, Text) then
    raise ESpreadsheet.Create(SRes(@SSheetBadFormula));
end;

function ReplaceAllHits(ABook: TSheetBook; const ASearch: TSheetSearch; ASheet: TSheet; out AProblem: string): Integer;
begin
  Result := 0;
  AProblem := '';
  var Search := ASearch;
  Search.LooksAtValues := False;
  var Hits := FindAllHits(ABook, Search, ASheet);
  { an array formula is in all of its cells, and is replaced once }
  var Arrays: TArray<TSheetHit> := nil;
  var ArrayAreas: TArray<TSheetArea> := nil;
  ABook.BeginChange;
  try
    for var Hit in Hits do
    begin
      var IsDone := False;
      for var I := 0 to High(Arrays) do
        IsDone := IsDone or ((Arrays[I].Sheet = Hit.Sheet) and ArrayAreas[I].Contains(Hit.Row, Hit.Col));
      if IsDone then
        Continue;
      var Cell := Hit.Sheet.CellAt(Hit.Row, Hit.Col);
      if (Cell <> nil) and (Cell.Formula <> nil) and Cell.Formula.IsArray then
      begin
        Arrays := Arrays + [Hit];
        ArrayAreas := ArrayAreas + [Cell.Formula.Area];
      end;
      try
        if ReplaceInCell(ABook, Search, Hit) then
          Inc(Result);
      except
        on E: ESpreadsheet do
        begin
          AProblem := CellName(Hit.Row, Hit.Col) + ': ' + E.Message;
          Break;
        end;
      end;
    end;
  finally
    ABook.EndChange;
  end;
end;

end.
