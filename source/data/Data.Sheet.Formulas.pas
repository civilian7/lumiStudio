unit Data.Sheet.Formulas;

{ A formula as text and as a tree: what it is made of, the places it speaks of, and how its text changes when it is
  copied, when rows come and go, when cells move, when a sheet takes another name. The text is without its '='. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  Data.Sheet.Types;
{$ENDREGION}

type
  { a place as a formula writes it: B2, $B$2:C5, A:C, 1:3, 'Sheet 2'!A1 }
  TSheetReference = record
    { '' the sheet of the formula }
    SheetName: string;
    Area: TSheetArea;
    TopFixed: Boolean;
    LeftFixed: Boolean;
    BottomFixed: Boolean;
    RightFixed: Boolean;
    { with a colon, even around one cell }
    IsRange: Boolean;
    WholeRows: Boolean;
    WholeColumns: Boolean;
    { its cells are gone: #REF! }
    IsLost: Boolean;
    function AsText: string;
    procedure MoveBy(ARows, ACols: Integer);
  end;

  TReferenceMap = reference to procedure(var AReference: TSheetReference);

  TTablePart = (tpAll, tpHeaders, tpData, tpTotals, tpThisRow);
  TTableParts = set of TTablePart;

  { cells by the names of a table and its columns: '표1[금액]', '표1[[#Headers],[금액]]', '표1[@금액]' }
  TTableReference = record
    { '' the table the formula stands in }
    TableName: string;
    { [] the data }
    Parts: TTableParts;
    { the columns; '' all of them, Last '' only the first }
    First: string;
    Last: string;
    { a name alone, which may be of something else }
    IsBare: Boolean;
    IsLost: Boolean;
    { what comes in its place, when a table is one no more }
    Instead: string;
    { a file has [#This Row] for @ }
    function AsText(AIsFile: Boolean = False): string;
  end;

  TTableMap = reference to procedure(var AReference: TTableReference);

  TTokenKind = (tkNumber, tkText, tkReference, tkTable, tkIdentifier, tkOperator, tkError, tkOpen, tkClose, tkComma, tkSemicolon,
    tkBraceOpen, tkBraceClose, tkBad, tkEnd);

  TFormulaToken = record
    Kind: TTokenKind;
    { from 1 }
    Start: Integer;
    Size: Integer;
    { of a text without its quotation marks }
    Text: string;
    Number: Double;
    Reference: TSheetReference;
    Table: TTableReference;
  end;

  TNodeKind = (nkValue, nkReference, nkTable, nkName, nkNegative, nkPercent, nkBinary, nkCall, nkArray, nkMissing);

  TFormulaNode = class
  public
    Kind: TNodeKind;
    Value: TSheetValue;
    Reference: TSheetReference;
    Table: TTableReference;
    { of a name or a function, in capitals; of an operator its sign }
    Text: string;
    { the operands, the arguments, or the items of an array row by row }
    Items: TArray<TFormulaNode>;
    { of an array }
    ColCount: Integer;
    { the function of a call, as the calculation has found it }
    Link: Pointer;
  end;

  TFormulaTree = class
  strict private
    FNodes: TObjectList<TFormulaNode>;
    FRoot: TFormulaNode;
    FTokens: TArray<TFormulaToken>;
    FNext: Integer;
    FIsBad: Boolean;
    function Add(AKind: TNodeKind): TFormulaNode;
    function Peek: TTokenKind;
    function IsOperator(const ASigns: array of string): Boolean;
    function ReadLevel(ALevel: Integer): TFormulaNode;
    function ReadUnary: TFormulaNode;
    function ReadPostfix: TFormulaNode;
    function ReadPrimary: TFormulaNode;
    function ReadArray: TFormulaNode;
    function Bad: TFormulaNode;
  public
    constructor Create;
    destructor Destroy; override;
    { nil when it is no formula, or one of a kind that is not known here }
    class function Parse(const AText: string): TFormulaTree; static;
    property Root: TFormulaNode read FRoot;
    property Nodes: TObjectList<TFormulaNode> read FNodes;
  end;

function FormulaTokens(const AText: string): TArray<TFormulaToken>;
{ the text with each reference as AMap leaves it }
function MapReferences(const AText: string; const AMap: TReferenceMap): string;
{ the same for the tables it speaks of }
function MapTables(const AText: string; const AMap: TTableMap): string;
{ as a formula is written: functions and places in capitals }
function TidyFormula(const AText: string): string;
{ copied that many cells further }
function CopiedFormula(const AText: string; ARows, ACols: Integer): string;
{ rows or columns came (ACount > 0) or went from AAt on in the sheet ASheet; AOwn is the sheet of the formula. A place
  as high as one of AGrowing and within its columns grows with the rows that come at its edge: the data of a table }
function AdjustedFormula(const AText, AOwn, ASheet: string; AIsRows: Boolean; AAt, ACount: Integer;
  const AGrowing: TArray<TSheetArea> = nil): string;
{ the same for a stretch of rows or columns; False when it is gone }
function AdjustSpan(var AFirst, ALast: Integer; AAt, ACount, ALimit: Integer): Boolean;
{ the cells of AArea in ASource were moved }
function MovedFormula(const AText, AOwn, ASource: string; const AArea: TSheetArea; const ATarget: string;
  ARows, ACols: Integer): string;
function RenamedFormula(const AText, AOld, ANew: string): string;
{ with quotation marks when it needs them }
function QuotedSheet(const AName: string): string;
function SameSheet(const AOne, AOther: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  Digits = ['0'..'9'];
  Letters = ['A'..'Z', 'a'..'z'];

{ ---- references ---- }

function SameSheet(const AOne, AOther: string): Boolean;
begin
  Result := AnsiSameText(AOne, AOther);
end;

function QuotedSheet(const AName: string): string;
begin
  var IsPlain := (AName <> '') and not CharInSet(AName[1], Digits + ['.']);
  for var Letter in AName do
    IsPlain := IsPlain and (CharInSet(Letter, Letters + Digits + ['_', '.']) or (Letter >= #$80));
  var Area: TSheetArea;
  if IsPlain and (TryArea(AName, Area) or (ColumnOf(AName) >= 0) or SameText(AName, 'TRUE') or SameText(AName, 'FALSE')) then
    IsPlain := False;
  Result := if IsPlain then AName else '''' + StringReplace(AName, '''', '''''', [rfReplaceAll]) + '''';
end;

function TSheetReference.AsText: string;

  function Row(AFixed: Boolean; ARow: Integer): string;
  begin
    Result := (if AFixed then '$' else '') + IntToStr(ARow + 1);
  end;

  function Col(AFixed: Boolean; ACol: Integer): string;
  begin
    Result := (if AFixed then '$' else '') + ColumnName(ACol);
  end;

begin
  if IsLost then
    Result := ErrorRef
  else if WholeColumns then
    Result := Col(LeftFixed, Area.Left) + ':' + Col(RightFixed, Area.Right)
  else if WholeRows then
    Result := Row(TopFixed, Area.Top) + ':' + Row(BottomFixed, Area.Bottom)
  else
  begin
    Result := Col(LeftFixed, Area.Left) + Row(TopFixed, Area.Top);
    if IsRange then
      Result := Result + ':' + Col(RightFixed, Area.Right) + Row(BottomFixed, Area.Bottom);
  end;
  if SheetName <> '' then
    Result := QuotedSheet(SheetName) + '!' + Result;
end;

procedure TSheetReference.MoveBy(ARows, ACols: Integer);
begin
  if not WholeColumns then
  begin
    if not TopFixed then
      Inc(Area.Top, ARows);
    if not BottomFixed then
      Inc(Area.Bottom, ARows);
    if Area.Top > Area.Bottom then
    begin
      var Row := Area.Top;
      Area.Top := Area.Bottom;
      Area.Bottom := Row;
      var Fixed := TopFixed;
      TopFixed := BottomFixed;
      BottomFixed := Fixed;
    end;
  end;
  if not WholeRows then
  begin
    if not LeftFixed then
      Inc(Area.Left, ACols);
    if not RightFixed then
      Inc(Area.Right, ACols);
    if Area.Left > Area.Right then
    begin
      var Col := Area.Left;
      Area.Left := Area.Right;
      Area.Right := Col;
      var Fixed := LeftFixed;
      LeftFixed := RightFixed;
      RightFixed := Fixed;
    end;
  end;
  if (Area.Top < 0) or (Area.Left < 0) or (Area.Bottom >= SheetRowLimit) or (Area.Right >= SheetColLimit) then
    IsLost := True;
end;

{ a name within brackets }
function EscapedColumn(const AName: string): string;
begin
  Result := '';
  for var Letter in AName do
    Result := Result + (if CharInSet(Letter, ['[', ']', '#', '''', '@']) then '''' else '') + Letter;
end;

function TTableReference.AsText(AIsFile: Boolean): string;
const
  Words: array[TTablePart] of string = ('#All', '#Headers', '#Data', '#Totals', '#This Row');
begin
  if Instead <> '' then
    Exit(Instead);
  if IsLost then
    Exit(ErrorRef);
  if IsBare then
    Exit(TableName);
  var Columns := '';
  if First <> '' then
    Columns := '[' + EscapedColumn(First) + ']' + (if Last <> '' then ':[' + EscapedColumn(Last) + ']' else '');
  if (tpThisRow in Parts) and not AIsFile then
  begin
    var IsPlain := Last = '';
    for var Letter in First do
      IsPlain := IsPlain and (CharInSet(Letter, ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) or (Letter >= #$80));
    Exit(TableName + '[@' + (if IsPlain then First else Columns) + ']');
  end;
  var Items := '';
  var Count := 0;
  for var Part := Low(TTablePart) to High(TTablePart) do
    if Part in Parts then
    begin
      Items := Items + (if Items = '' then '' else ',') + '[' + Words[Part] + ']';
      Inc(Count);
    end;
  if Columns <> '' then
    Inc(Count, if Last = '' then 1 else 2);
  var IsPadded := (Count = 1) and (Items = '') and (Trim(First) <> First);
  Items := Items + (if (Items <> '') and (Columns <> '') then ',' else '') + Columns;
  if Count = 0 then
    Result := TableName + (if (TableName = '') or AIsFile then '[]' else '')
  else
    Result := TableName + (if (Count = 1) and not IsPadded then Items else '[' + Items + ']');
end;

{ ---- tokens ---- }

function IsNameStart(ALetter: Char): Boolean;
begin
  Result := CharInSet(ALetter, Letters + ['_', '\']) or (ALetter >= #$80);
end;

function IsNameLetter(ALetter: Char): Boolean;
begin
  Result := IsNameStart(ALetter) or CharInSet(ALetter, Digits + ['.', '?']);
end;

{ one end of a reference: a cell, a column or a row }
function ReadCorner(const AText: string; var AAt: Integer; out ARow, ACol: Integer; out ARowFixed, AColFixed: Boolean): Boolean;
begin
  var At := AAt;
  ARow := -1;
  ACol := -1;
  ARowFixed := False;
  AColFixed := False;
  var Fixed := False;
  if (At <= Length(AText)) and (AText[At] = '$') then
  begin
    Fixed := True;
    Inc(At);
  end;
  var Start := At;
  while (At <= Length(AText)) and CharInSet(AText[At], Letters) do
    Inc(At);
  if At > Start then
  begin
    AColFixed := Fixed;
    ACol := ColumnOf(Copy(AText, Start, At - Start));
    if ACol < 0 then
      Exit(False);
    Fixed := False;
    if (At < Length(AText)) and (AText[At] = '$') and CharInSet(AText[At + 1], Digits) then
    begin
      Fixed := True;
      Inc(At);
    end;
    Start := At;
  end;
  while (At <= Length(AText)) and CharInSet(AText[At], Digits) do
    Inc(At);
  if At > Start then
  begin
    ARowFixed := Fixed;
    ARow := StrToIntDef(Copy(AText, Start, Min(At - Start, 8)), 0) - 1;
    if (ARow < 0) or (ARow >= SheetRowLimit) then
      Exit(False);
  end;
  Result := (ARow >= 0) or (ACol >= 0);
  AAt := At;
end;

function ReadReference(const AText: string; AAt: Integer; out AReference: TSheetReference; out AEnd: Integer): Boolean;

  function Ends(AFrom: Integer): Boolean;
  begin
    Result := (AFrom > Length(AText)) or not (IsNameLetter(AText[AFrom]) or CharInSet(AText[AFrom], ['(', '!', '$']));
  end;

begin
  Result := False;
  AReference := Default(TSheetReference);
  var At := AAt;
  { the sheet }
  if AText[At] = '''' then
  begin
    var Name := '';
    Inc(At);
    while At <= Length(AText) do
    begin
      if AText[At] = '''' then
        if (At < Length(AText)) and (AText[At + 1] = '''') then
          Inc(At)
        else
          Break;
      Name := Name + AText[At];
      Inc(At);
    end;
    if (At >= Length(AText)) or (AText[At + 1] <> '!') or (Pos('[', Name) > 0) or (Name = '') then
      Exit;
    AReference.SheetName := Name;
    Inc(At, 2);
  end
  else if IsNameStart(AText[At]) then
  begin
    var Last := At;
    while (Last <= Length(AText)) and IsNameLetter(AText[Last]) do
      Inc(Last);
    if (Last < Length(AText)) and (AText[Last] = '!') then
    begin
      AReference.SheetName := Copy(AText, At, Last - At);
      At := Last + 1;
    end;
  end;
  if Copy(AText, At, 5) = ErrorRef then
  begin
    AReference.IsLost := True;
    AEnd := At + 5;
    Exit(AReference.SheetName <> '');
  end;

  var Row, Col, LastRow, LastCol: Integer;
  if not ReadCorner(AText, At, Row, Col, AReference.TopFixed, AReference.LeftFixed) then
    Exit;
  var IsCell := (Row >= 0) and (Col >= 0);
  AEnd := At;
  LastRow := Row;
  LastCol := Col;
  AReference.BottomFixed := AReference.TopFixed;
  AReference.RightFixed := AReference.LeftFixed;
  if (At <= Length(AText)) and (AText[At] = ':') then
  begin
    var RowFixed, ColFixed: Boolean;
    var After := At + 1;
    if ReadCorner(AText, After, LastRow, LastCol, RowFixed, ColFixed) and Ends(After) and ((LastRow >= 0) = (Row >= 0)) and
      ((LastCol >= 0) = (Col >= 0)) then
    begin
      AReference.IsRange := True;
      AReference.BottomFixed := RowFixed;
      AReference.RightFixed := ColFixed;
      AEnd := After;
    end
    else
    begin
      LastRow := Row;
      LastCol := Col;
    end;
  end;
  if not IsCell and not AReference.IsRange or not Ends(AEnd) then
    Exit;
  AReference.WholeColumns := Row < 0;
  AReference.WholeRows := Col < 0;
  if Row < 0 then
  begin
    Row := 0;
    LastRow := SheetRowLimit - 1;
  end;
  if Col < 0 then
  begin
    Col := 0;
    LastCol := SheetColLimit - 1;
  end;
  AReference.Area.Top := Row;
  AReference.Area.Bottom := LastRow;
  AReference.Area.Left := Col;
  AReference.Area.Right := LastCol;
  { C5:B2 is B2:C5 }
  AReference.MoveBy(0, 0);
  Result := True;
end;

{ the brackets of a table from AAt on, which goes behind them; False when they are something else }
function ReadTable(const AText: string; var AAt: Integer; out AReference: TTableReference): Boolean;

  { up to the bracket that closes, which it leaves; a name that begins with # stands for a part }
  function ReadWords(out AWords: string; out AIsPart: Boolean): Boolean;
  begin
    AWords := '';
    AIsPart := (AAt <= Length(AText)) and (AText[AAt] = '#');
    while (AAt <= Length(AText)) and (AText[AAt] <> ']') do
    begin
      if AText[AAt] = '[' then
        Exit(False);
      if (AText[AAt] = '''') and (AAt < Length(AText)) then
        Inc(AAt);
      AWords := AWords + AText[AAt];
      Inc(AAt);
    end;
    Result := AAt <= Length(AText);
  end;

  function Take(const AWords: string; AIsPart: Boolean): Boolean;
  begin
    Result := True;
    if not AIsPart then
    begin
      Result := (AReference.First = '') and (AWords <> '');
      AReference.First := AWords;
    end
    else if SameText(AWords, '#All') then
      Include(AReference.Parts, tpAll)
    else if SameText(AWords, '#Headers') then
      Include(AReference.Parts, tpHeaders)
    else if SameText(AWords, '#Data') then
      Include(AReference.Parts, tpData)
    else if SameText(AWords, '#Totals') then
      Include(AReference.Parts, tpTotals)
    else if SameText(AWords, '#This Row') then
      Include(AReference.Parts, tpThisRow)
    else
      Result := False;
  end;

  function Follows(ALetter: Char): Boolean;
  begin
    while (AAt <= Length(AText)) and (AText[AAt] <= ' ') do
      Inc(AAt);
    Result := (AAt <= Length(AText)) and (AText[AAt] = ALetter);
    if Result then
      Inc(AAt);
  end;

  { [name] or [name]:[name] }
  function ReadItem: Boolean;
  begin
    var Words: string;
    var IsPart: Boolean;
    if not ReadWords(Words, IsPart) or not Take(Words, IsPart) then
      Exit(False);
    Inc(AAt);
    Result := True;
    if not IsPart and Follows(':') then
      Result := Follows('[') and ReadWords(AReference.Last, IsPart) and not IsPart and (AReference.Last <> '') and Follows(']');
  end;

begin
  Result := False;
  AReference := Default(TTableReference);
  Inc(AAt);
  if Follows(']') then
    Exit(True);
  var IsRow := Follows('@');
  if IsRow then
  begin
    AReference.Parts := [tpThisRow];
    if Follows(']') then
      Exit(True);
  end;
  if Follows('[') then
  begin
    if not ReadItem then
      Exit;
    while not IsRow and Follows(',') do
      if not Follows('[') or not ReadItem then
        Exit;
    Exit(Follows(']'));
  end;
  var Words: string;
  var IsPart: Boolean;
  if not ReadWords(Words, IsPart) or (IsRow and IsPart) or not Take(Words, IsPart) then
    Exit;
  Inc(AAt);
  Result := True;
end;

{ behind a place in another file: [1]Sheet!A1. AAt is behind its bracket or its quotation mark }
function BehindOutside(const AText: string; AAt: Integer): Integer;
begin
  Result := AAt;
  while (Result <= Length(AText)) and (IsNameLetter(AText[Result]) or CharInSet(AText[Result], ['!', '$', ':', '#'])) do
    Inc(Result);
end;

function FormulaTokens(const AText: string): TArray<TFormulaToken>;
var
  Tokens: TArray<TFormulaToken>;
  Count: Integer;

  procedure Add(AKind: TTokenKind; AStart, AEnd: Integer; const AWords: string);
  begin
    if Count = Length(Tokens) then
      SetLength(Tokens, Count * 2 + 8);
    Tokens[Count].Kind := AKind;
    Tokens[Count].Start := AStart;
    Tokens[Count].Size := AEnd - AStart;
    Tokens[Count].Text := AWords;
    Inc(Count);
  end;

begin
  Tokens := nil;
  Count := 0;
  var At := 1;
  while At <= Length(AText) do
  begin
    var Letter := AText[At];
    if Letter <= ' ' then
    begin
      Inc(At);
      Continue;
    end;
    var Start := At;
    var Reference: TSheetReference;
    if (CharInSet(Letter, ['$', '''']) or CharInSet(Letter, Digits) or IsNameStart(Letter)) and
      ReadReference(AText, At, Reference, At) then
    begin
      Add(tkReference, Start, At, '');
      Tokens[Count - 1].Reference := Reference;
      Continue;
    end;
    At := Start;
    if CharInSet(Letter, Digits) or (Letter = '.') then
    begin
      while (At <= Length(AText)) and CharInSet(AText[At], Digits + ['.']) do
        Inc(At);
      if (At <= Length(AText)) and CharInSet(AText[At], ['E', 'e']) then
      begin
        var After := At + 1;
        if (After <= Length(AText)) and CharInSet(AText[After], ['+', '-']) then
          Inc(After);
        if (After <= Length(AText)) and CharInSet(AText[After], Digits) then
        begin
          At := After;
          while (At <= Length(AText)) and CharInSet(AText[At], Digits) do
            Inc(At);
        end;
      end;
      Add(tkNumber, Start, At, Copy(AText, Start, At - Start));
      if not TryPlainNumber(Tokens[Count - 1].Text, Tokens[Count - 1].Number) then
        Tokens[Count - 1].Kind := tkBad;
      Continue;
    end;
    if IsNameStart(Letter) then
    begin
      while (At <= Length(AText)) and IsNameLetter(AText[At]) do
        Inc(At);
      var Name := Copy(AText, Start, At - Start);
      if (At > Length(AText)) or (AText[At] <> '[') then
      begin
        Add(tkIdentifier, Start, At, UpperCase(Name));
        Continue;
      end;
      var Table: TTableReference;
      var IsTable := ReadTable(AText, At, Table);
      Add(if IsTable then tkTable else tkBad, Start, At, '');
      Table.TableName := Name;
      Tokens[Count - 1].Table := Table;
      Continue;
    end;
    if Letter = '[' then
    begin
      var Table: TTableReference;
      var IsTable := ReadTable(AText, At, Table);
      var Behind := BehindOutside(AText, At);
      if IsTable and (Behind > At) and (AText[At] <> ':') then
      begin
        IsTable := False;
        At := Behind;
      end;
      Add(if IsTable then tkTable else tkBad, Start, At, '');
      Tokens[Count - 1].Table := Table;
      Continue;
    end;
    if Letter = '''' then
    begin
      { a sheet of another file: '[1]Sheet 2'!A1 }
      Inc(At);
      while (At <= Length(AText)) and ((AText[At] <> '''') or ((At < Length(AText)) and (AText[At + 1] = ''''))) do
        Inc(At, if AText[At] = '''' then 2 else 1);
      At := BehindOutside(AText, Min(At + 1, Length(AText) + 1));
      Add(tkBad, Start, At, '');
      Continue;
    end;
    Inc(At);
    case Letter of
      '"':
        begin
          var Words := '';
          var IsClosed := False;
          while At <= Length(AText) do
          begin
            if AText[At] = '"' then
              if (At < Length(AText)) and (AText[At + 1] = '"') then
                Inc(At)
              else
              begin
                IsClosed := True;
                Inc(At);
                Break;
              end;
            Words := Words + AText[At];
            Inc(At);
          end;
          Add(if IsClosed then tkText else tkBad, Start, At, Words);
        end;
      '#':
        begin
          var Found := '';
          for var Code in [ErrorNull, ErrorDiv, ErrorValue, ErrorRef, ErrorName, ErrorNumber, ErrorMissing] do
            if SameText(Copy(AText, Start, Length(Code)), Code) then
              Found := Code;
          if Found <> '' then
            At := Start + Length(Found);
          Add(if Found = '' then tkBad else tkError, Start, At, Found);
        end;
      '(': Add(tkOpen, Start, At, '');
      ')': Add(tkClose, Start, At, '');
      '{': Add(tkBraceOpen, Start, At, '');
      '}': Add(tkBraceClose, Start, At, '');
      ',': Add(tkComma, Start, At, '');
      ';': Add(tkSemicolon, Start, At, '');
      '+', '-', '*', '/', '^', '&', '=', '%', ':', '@':
        Add(tkOperator, Start, At, Letter);
      '<', '>':
        begin
          if (At <= Length(AText)) and ((AText[At] = '=') or ((Letter = '<') and (AText[At] = '>'))) then
            Inc(At);
          Add(tkOperator, Start, At, Copy(AText, Start, At - Start));
        end;
    else
      Add(tkBad, Start, At, Letter);
    end;
  end;
  Add(tkEnd, At, At, '');
  SetLength(Tokens, Count);
  Result := Tokens;
end;

{ ---- the text with other places ---- }

function MapReferences(const AText: string; const AMap: TReferenceMap): string;
begin
  Result := '';
  var Done := 1;
  for var Token in FormulaTokens(AText) do
    if Token.Kind = tkReference then
    begin
      var Reference := Token.Reference;
      AMap(Reference);
      Result := Result + Copy(AText, Done, Token.Start - Done) + Reference.AsText;
      Done := Token.Start + Token.Size;
    end;
  Result := Result + Copy(AText, Done, MaxInt);
end;

function MapTables(const AText: string; const AMap: TTableMap): string;
begin
  Result := '';
  var Done := 1;
  var Tokens := FormulaTokens(AText);
  for var I := 0 to High(Tokens) - 1 do
  begin
    var Reference := Tokens[I].Table;
    var Old := Copy(AText, Tokens[I].Start, Tokens[I].Size);
    if (Tokens[I].Kind = tkIdentifier) and (Tokens[I + 1].Kind <> tkOpen) then
    begin
      Reference := Default(TTableReference);
      Reference.TableName := Old;
      Reference.IsBare := True;
    end
    else if Tokens[I].Kind <> tkTable then
      Continue;
    AMap(Reference);
    var Fresh := Reference.AsText;
    if Fresh = Old then
      Continue;
    Result := Result + Copy(AText, Done, Tokens[I].Start - Done) + Fresh;
    Done := Tokens[I].Start + Tokens[I].Size;
  end;
  Result := Result + Copy(AText, Done, MaxInt);
end;

function TidyFormula(const AText: string): string;
begin
  Result := '';
  var Done := 1;
  var Tokens := FormulaTokens(AText);
  for var I := 0 to High(Tokens) do
  begin
    var Token := Tokens[I];
    var Tidy := '';
    if Token.Kind = tkReference then
      Tidy := Token.Reference.AsText
    else if (Token.Kind = tkIdentifier) and ((Tokens[I + 1].Kind = tkOpen) or (Token.Text = 'TRUE') or (Token.Text = 'FALSE')) then
      Tidy := Token.Text;
    if Tidy = '' then
      Continue;
    Result := Result + Copy(AText, Done, Token.Start - Done) + Tidy;
    Done := Token.Start + Token.Size;
  end;
  Result := Result + Copy(AText, Done, MaxInt);
end;

function CopiedFormula(const AText: string; ARows, ACols: Integer): string;
begin
  if (ARows = 0) and (ACols = 0) then
    Exit(AText);
  Result := MapReferences(AText,
    procedure(var AReference: TSheetReference)
    begin
      if not AReference.IsLost then
        AReference.MoveBy(ARows, ACols);
    end);
end;

function AdjustSpan(var AFirst, ALast: Integer; AAt, ACount, ALimit: Integer): Boolean;
begin
  if ACount >= 0 then
  begin
    if AFirst >= AAt then
      Inc(AFirst, ACount);
    if ALast >= AAt then
      Inc(ALast, ACount);
    Result := AFirst < ALimit;
    ALast := Min(ALast, ALimit - 1);
    Exit;
  end;
  var Past := AAt - ACount;
  if (AFirst >= AAt) and (ALast < Past) then
    Exit(False);
  if AFirst >= Past then
    Inc(AFirst, ACount)
  else if AFirst >= AAt then
    AFirst := AAt;
  if ALast >= Past then
    Inc(ALast, ACount)
  else if ALast >= AAt then
    ALast := AAt - 1;
  Result := True;
end;

function AdjustedFormula(const AText, AOwn, ASheet: string; AIsRows: Boolean; AAt, ACount: Integer;
  const AGrowing: TArray<TSheetArea>): string;
begin
  Result := MapReferences(AText,
    procedure(var AReference: TSheetReference)
    begin
      if AReference.IsLost or not SameSheet(if AReference.SheetName = '' then AOwn else AReference.SheetName, ASheet) then
        Exit;
      if AIsRows and AReference.IsRange then
        for var Place in AGrowing do
          if (AReference.Area.Top = Place.Top) and (AReference.Area.Bottom = Place.Bottom) and
            (AReference.Area.Left >= Place.Left) and (AReference.Area.Right <= Place.Right) then
          begin
            Inc(AReference.Area.Bottom, ACount);
            Exit;
          end;
      if AIsRows then
      begin
        if not AReference.WholeColumns then
          AReference.IsLost := not AdjustSpan(AReference.Area.Top, AReference.Area.Bottom, AAt, ACount, SheetRowLimit);
      end
      else if not AReference.WholeRows then
        AReference.IsLost := not AdjustSpan(AReference.Area.Left, AReference.Area.Right, AAt, ACount, SheetColLimit);
    end);
end;

{ One side of a span whose other side lies wholly within the cells that move along it. What moved and what stayed make
  the new span; an end that jumps over the other one leaves it as it was. }
procedure StretchSpan(var AFirst, ALast: Integer; AFrom, ATo, ASteps: Integer);
begin
  var Low := Max(AFirst, AFrom);
  var High := Min(ALast, ATo);
  if (Low > High) or ((Low > AFirst) and (High < ALast)) then
    Exit;
  if Low = AFirst then
  begin
    if Low + ASteps <= ALast then
    begin
      AFirst := Min(High + 1, Low + ASteps);
      ALast := Max(ALast, High + ASteps);
    end;
  end
  else if High + ASteps >= AFirst then
  begin
    AFirst := Min(AFirst, Low + ASteps);
    ALast := Max(Low - 1, High + ASteps);
  end;
end;

{ what cells moved here from elsewhere leave of a span }
procedure CoverSpan(var AFirst, ALast: Integer; AFrom, ATo: Integer);
begin
  if (AFrom < AFirst) and (ATo >= AFirst) and (ATo < ALast) then
    AFirst := ATo + 1
  else if (ATo > ALast) and (AFrom <= ALast) and (AFrom > AFirst) then
    ALast := AFrom - 1;
end;

function MovedFormula(const AText, AOwn, ASource: string; const AArea: TSheetArea; const ATarget: string;
  ARows, ACols: Integer): string;
begin
  var Moved := AArea;
  var Landed := TSheetArea.Make(Moved.Top + ARows, Moved.Left + ACols, Moved.Bottom + ARows, Moved.Right + ACols);
  var IsHere := SameSheet(ASource, ATarget);
  Result := MapReferences(AText,
    procedure(var AReference: TSheetReference)
    begin
      if AReference.IsLost then
        Exit;
      var Sheet := if AReference.SheetName = '' then AOwn else AReference.SheetName;
      var Area := AReference.Area;
      if SameSheet(Sheet, ASource) then
      begin
        if Moved.Contains(Area.Top, Area.Left) and Moved.Contains(Area.Bottom, Area.Right) then
        begin
          AReference.Area := TSheetArea.Make(Area.Top + ARows, Area.Left + ACols, Area.Bottom + ARows, Area.Right + ACols);
          if not IsHere then
            AReference.SheetName := if SameSheet(AOwn, ATarget) then '' else ATarget;
          Exit;
        end;
        if IsHere and Moved.Meets(Area) then
        begin
          if (ACols = 0) and (Moved.Left <= Area.Left) and (Moved.Right >= Area.Right) then
            StretchSpan(Area.Top, Area.Bottom, Moved.Top, Moved.Bottom, ARows)
          else if (ARows = 0) and (Moved.Top <= Area.Top) and (Moved.Bottom >= Area.Bottom) then
            StretchSpan(Area.Left, Area.Right, Moved.Left, Moved.Right, ACols);
          AReference.Area := Area;
          Exit;
        end;
      end;
      if not SameSheet(Sheet, ATarget) then
        Exit;
      { the cells it spoke of are gone under those that came }
      if Landed.Contains(Area.Top, Area.Left) and Landed.Contains(Area.Bottom, Area.Right) then
        AReference.IsLost := True
      else
      begin
        if (Landed.Left <= Area.Left) and (Landed.Right >= Area.Right) then
          CoverSpan(Area.Top, Area.Bottom, Landed.Top, Landed.Bottom)
        else if (Landed.Top <= Area.Top) and (Landed.Bottom >= Area.Bottom) then
          CoverSpan(Area.Left, Area.Right, Landed.Left, Landed.Right);
        AReference.Area := Area;
      end;
    end);
end;

function RenamedFormula(const AText, AOld, ANew: string): string;
begin
  Result := MapReferences(AText,
    procedure(var AReference: TSheetReference)
    begin
      if (AReference.SheetName <> '') and SameSheet(AReference.SheetName, AOld) then
        AReference.SheetName := ANew;
    end);
end;

{ ---- the tree ---- }

constructor TFormulaTree.Create;
begin
  inherited Create;
  FNodes := TObjectList<TFormulaNode>.Create(True);
end;

destructor TFormulaTree.Destroy;
begin
  FNodes.Free;
  inherited Destroy;
end;

class function TFormulaTree.Parse(const AText: string): TFormulaTree;
begin
  Result := TFormulaTree.Create;
  Result.FTokens := FormulaTokens(AText);
  Result.FRoot := Result.ReadLevel(0);
  if Result.FIsBad or (Result.Peek <> tkEnd) then
    FreeAndNil(Result)
  else
    Result.FTokens := nil;
end;

function TFormulaTree.Add(AKind: TNodeKind): TFormulaNode;
begin
  Result := TFormulaNode.Create;
  Result.Kind := AKind;
  FNodes.Add(Result);
end;

function TFormulaTree.Bad: TFormulaNode;
begin
  FIsBad := True;
  Result := Add(nkMissing);
end;

function TFormulaTree.Peek: TTokenKind;
begin
  Result := FTokens[FNext].Kind;
end;

function TFormulaTree.IsOperator(const ASigns: array of string): Boolean;
begin
  Result := False;
  if Peek = tkOperator then
    for var Sign in ASigns do
      Result := Result or (FTokens[FNext].Text = Sign);
end;

{ comparisons, &, + -, * /, ^: each from the left, as Excel does even with powers }
function TFormulaTree.ReadLevel(ALevel: Integer): TFormulaNode;

  function IsMine: Boolean;
  begin
    case ALevel of
      0: Result := IsOperator(['=', '<', '>', '<=', '>=', '<>']);
      1: Result := IsOperator(['&']);
      2: Result := IsOperator(['+', '-']);
      3: Result := IsOperator(['*', '/']);
    else
      Result := IsOperator(['^']);
    end;
  end;

begin
  Result := if ALevel = 4 then ReadUnary else ReadLevel(ALevel + 1);
  while not FIsBad and IsMine do
  begin
    var Node := Add(nkBinary);
    Node.Text := FTokens[FNext].Text;
    Inc(FNext);
    var Right := if ALevel = 4 then ReadUnary else ReadLevel(ALevel + 1);
    Node.Items := [Result, Right];
    Result := Node;
  end;
end;

{ -2^2 is 4 }
function TFormulaTree.ReadUnary: TFormulaNode;
begin
  if IsOperator(['-']) then
  begin
    Inc(FNext);
    Result := Add(nkNegative);
    Result.Items := [ReadUnary];
  end
  else if IsOperator(['+', '@']) then
  begin
    Inc(FNext);
    Result := ReadUnary;
  end
  else
    Result := ReadPostfix;
end;

function TFormulaTree.ReadPostfix: TFormulaNode;
begin
  Result := ReadPrimary;
  while not FIsBad and IsOperator(['%', ':']) do
  begin
    var IsPercent := FTokens[FNext].Text = '%';
    Inc(FNext);
    var Node := Add(if IsPercent then nkPercent else nkBinary);
    if IsPercent then
      Node.Items := [Result]
    else
    begin
      { INDEX(...):B5 }
      Node.Text := ':';
      Node.Items := [Result, ReadPrimary];
    end;
    Result := Node;
  end;
end;

function TFormulaTree.ReadArray: TFormulaNode;
begin
  Result := Add(nkArray);
  var InRow := 0;
  repeat
    Inc(FNext);
    var IsNegative := False;
    while IsOperator(['-', '+']) do
    begin
      IsNegative := IsNegative xor (FTokens[FNext].Text = '-');
      Inc(FNext);
    end;
    var Item := Add(nkValue);
    var Token := FTokens[FNext];
    case Token.Kind of
      tkNumber: Item.Value := TSheetValue.OfNumber(if IsNegative then -Token.Number else Token.Number);
      tkText: Item.Value := TSheetValue.OfText(Token.Text);
      tkError: Item.Value := TSheetValue.OfError(Token.Text);
      tkIdentifier:
        if (Token.Text = 'TRUE') or (Token.Text = 'FALSE') then
          Item.Value := TSheetValue.OfBoolean(Token.Text = 'TRUE')
        else
          Exit(Bad);
    else
      Exit(Bad);
    end;
    Result.Items := Result.Items + [Item];
    Inc(FNext);
    Inc(InRow);
    if Peek in [tkSemicolon, tkBraceClose] then
    begin
      if Result.ColCount = 0 then
        Result.ColCount := InRow
      else if Result.ColCount <> InRow then
        Exit(Bad);
      InRow := 0;
    end
    else if Peek <> tkComma then
      Exit(Bad);
  until Peek = tkBraceClose;
  Inc(FNext);
end;

function TFormulaTree.ReadPrimary: TFormulaNode;
begin
  var Token := FTokens[FNext];
  case Token.Kind of
    tkNumber, tkText, tkError:
      begin
        Inc(FNext);
        Result := Add(nkValue);
        Result.Value := if Token.Kind = tkNumber then TSheetValue.OfNumber(Token.Number)
          else (if Token.Kind = tkText then TSheetValue.OfText(Token.Text) else TSheetValue.OfError(Token.Text));
      end;
    tkReference:
      begin
        Inc(FNext);
        Result := Add(nkReference);
        Result.Reference := Token.Reference;
      end;
    tkTable:
      begin
        Inc(FNext);
        Result := Add(nkTable);
        Result.Table := Token.Table;
      end;
    tkOpen:
      begin
        Inc(FNext);
        Result := ReadLevel(0);
        if Peek <> tkClose then
          Exit(Bad);
        Inc(FNext);
      end;
    tkBraceOpen:
      Result := ReadArray;
    tkIdentifier:
      begin
        Inc(FNext);
        if Peek <> tkOpen then
        begin
          if (Token.Text = 'TRUE') or (Token.Text = 'FALSE') then
          begin
            Result := Add(nkValue);
            Result.Value := TSheetValue.OfBoolean(Token.Text = 'TRUE');
          end
          else
          begin
            Result := Add(nkName);
            Result.Text := Token.Text;
          end;
          Exit;
        end;
        Inc(FNext);
        Result := Add(nkCall);
        { as a file writes the functions that came after 2007 }
        var Name := Token.Text;
        if Name.StartsWith('_XLFN.') then
          Name := Copy(Name, 7, MaxInt);
        if Name.StartsWith('_XLWS.') then
          Name := Copy(Name, 7, MaxInt);
        Result.Text := Name;
        if Peek = tkClose then
        begin
          Inc(FNext);
          Exit;
        end;
        repeat
          if Peek in [tkComma, tkClose] then
            Result.Items := Result.Items + [Add(nkMissing)]
          else
            Result.Items := Result.Items + [ReadLevel(0)];
          if FIsBad or not (Peek in [tkComma, tkClose]) then
            Exit(Bad);
          Inc(FNext);
        until FTokens[FNext - 1].Kind = tkClose;
      end;
  else
    Result := Bad;
  end;
end;

end.
