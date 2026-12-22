unit Data.Excel.Xls.Book;

{ An old Excel workbook (.xls: BIFF8 in an OLE compound file, Excel 97-2003) read, without a DLL: the sheets, and
  their cells' values - text, numbers, dates, booleans, errors and the stored results of formulas. No writing, no
  formats, pictures or charts; Excel 5/95 files (BIFF5) are refused.

  The file is not trusted: every offset and length is checked against the data there is, and a chain of sectors
  that comes back on itself ends in an error. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

resourcestring
  SXlsNotWorkbook = '엑셀 97-2003 파일(.xls)이 아닙니다: %s';
  SXlsOldVersion = '엑셀 95 이전의 파일은 읽지 못합니다: %s';
  SXlsEncrypted = '암호가 걸린 파일입니다: %s';
  SXlsDamaged = '파일이 손상되었습니다: %s (%s)';
  SXlsSheetMissing = '시트 번호가 범위 밖입니다: %d';

type
  EXlsError = class(Exception);
  { its content needs a password }
  EXlsEncrypted = class(EXlsError);
  { another kind of file under the name .xls (an xlsx, an HTML table), or an older Excel's }
  EXlsNotSupported = class(EXlsError);
  EXlsDamaged = class(EXlsError);

  TXlsCellKind = (xlkEmpty, xlkText, xlkNumber, xlkDate, xlkBool, xlkError);

  TXlsCell = record
    Kind: TXlsCellKind;
    { xlkText: the text; xlkError: Excel's name of it (#N/A) }
    Text: string;
    { xlkNumber: the value; xlkDate: a TDateTime, whichever year the workbook counts from; xlkBool: 0 or 1 }
    Number: Double;
  end;

  TXlsSheet = class
  strict private
    FName: string;
    FIsWorksheet: Boolean;
    FMaxRow, FMaxCol: Integer;
    { by row * 65536 + column, both from 0 }
    FCells: TDictionary<Cardinal, TXlsCell>;
  private
    procedure Put(ARow, ACol: Integer; const ACell: TXlsCell);
  public
    constructor Create(const AName: string; AIsWorksheet: Boolean);
    destructor Destroy; override;
    { rows and columns from 1; a cell without a value is xlkEmpty }
    function Cell(ARow, ACol: Integer): TXlsCell;
    { the value as text, the same on every computer: a number with '.' and no thousands separator, a date as
      yyyy-mm-dd with hh:nn:ss when it has a time (the time alone when it has no day), TRUE and FALSE }
    function CellText(ARow, ACol: Integer): string;
    property Name: string read FName;
    { False: a chart or a macro sheet, without cells here }
    property IsWorksheet: Boolean read FIsWorksheet;
    { the last row and column with a value; 0: none }
    property MaxRow: Integer read FMaxRow;
    property MaxCol: Integer read FMaxCol;
  end;

  TXlsBook = class
  strict private
    FSheets: TObjectList<TXlsSheet>;
    FDate1904: Boolean;
    procedure Load(const AData: TBytes; const AFileName: string);
  public
    constructor Create;
    destructor Destroy; override;
    { the caller frees it. EXlsEncrypted, EXlsNotSupported or EXlsDamaged when it cannot be read }
    class function Open(const AFileName: string): TXlsBook;
    { from the stream's position to its end }
    class function OpenStream(AStream: TStream): TXlsBook;
    function SheetCount: Integer;
    { from 0 }
    function Sheet(AIndex: Integer): TXlsSheet;
    property Date1904: Boolean read FDate1904;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Data.Excel.Xlsx.Book;
{$ENDREGION}

const
  { sector numbers from here up are marks (free, end of chain, a FAT's own sector) }
  FirstMark = $FFFFFFFA;
  EndOfChain = $FFFFFFFE;

  recFormula = $0006;
  recEof = $000A;
  recDateMode = $0022;
  recFilePass = $002F;
  recContinue = $003C;
  recBoundSheet = $0085;
  recMulRk = $00BD;
  recRString = $00D6;
  recXf = $00E0;
  recSst = $00FC;
  recLabelSst = $00FD;
  recNumber = $0203;
  recLabel = $0204;
  recBoolErr = $0205;
  recString = $0207;
  recRk = $027E;
  recFormat = $041E;
  recBof = $0809;
  recArray = $0221;
  recTable = $0236;
  recSharedFormula = $04BC;

  { the days between the two calendars' first ones }
  Days1904 = 1462;
  { 9999-12-31 }
  LastDay = 2958465;

type
  { why the reading stopped, before the file's name is known to the message }
  EDamage = class(Exception);
  EOtherFile = class(Exception);
  EOldFile = class(Exception);
  ELocked = class(Exception);

  { the compound file: a small file system of sectors }
  TCompoundFile = class
  strict private
    FData: TBytes;
    FSectorSize, FMiniSize, FMiniCutoff: Integer;
    FFat, FMiniFat: TArray<Cardinal>;
    FDirectory, FMiniStream: TBytes;
    function Sector(ANumber: Cardinal): Integer;
    function Chain(AFirst: Cardinal; const AFat: TArray<Cardinal>): TArray<Cardinal>;
    function ReadChain(AFirst: Cardinal): TBytes;
    function ReadFat(const ASectors: TArray<Cardinal>): TArray<Cardinal>;
    procedure LoadFat;
    function EntryStart(ASector: Integer): Cardinal;
  public
    constructor Create(const AData: TBytes);
    function Find(const AName: string; out AStream: TBytes): Boolean;
  end;

  { one record and the CONTINUE records after it }
  TRecordReader = record
  strict private
    FData: TBytes;
    { where each piece starts and ends in FData }
    FStarts, FEnds: TArray<Integer>;
    FPiece, FPosition: Integer;
    procedure NextPiece;
  public
    procedure Init(const AData: TBytes; const AStarts, AEnds: TArray<Integer>);
    function AtEnd: Boolean;
    function ReadByte: Byte;
    function ReadWord: Word;
    function ReadLong: Cardinal;
    function ReadDouble: Double;
    procedure Skip(ACount: Int64);
    { ALength characters; AWide: two bytes each. A piece that starts within them starts with a byte of its own that
      says their width again }
    function ReadCharacters(ALength: Integer; AWide: Boolean): string;
    { with its flags byte, the formatting runs and the phonetic text after it left out }
    function ReadText(ALength: Integer): string;
  end;

  TWorkbookReader = class
  strict private
    FData: TBytes;
    FPosition: Integer;
    FKind: Integer;
    FRecord: TRecordReader;
    FDate1904: Boolean;
    FTexts: TArray<string>;
    FFormats: TDictionary<Integer, string>;
    { by the cell format's number: the number format, and whether that is a date's }
    FCellFormats: TList<Integer>;
    FIsDate: TDictionary<Integer, Boolean>;
    function PeekKind: Integer;
    procedure Next;
    procedure ReadBof(out ASubstream: Integer);
    procedure ReadSharedTexts;
    function IsDateFormat(ACellFormat: Integer): Boolean;
    function NumberCell(AValue: Double; ACellFormat: Integer): TXlsCell;
    procedure ReadCells(ASheet: TXlsSheet);
  public
    constructor Create(const AData: TBytes);
    destructor Destroy; override;
    procedure Read(ASheets: TObjectList<TXlsSheet>);
    property Date1904: Boolean read FDate1904;
  end;

function WordAt(const AData: TBytes; APosition: Integer): Word;
begin
  if (APosition < 0) or (APosition > Length(AData) - 2) then
    raise EDamage.Create('offset');
  Result := AData[APosition] or (AData[APosition + 1] shl 8);
end;

function LongAt(const AData: TBytes; APosition: Integer): Cardinal;
begin
  Result := WordAt(AData, APosition) or (Cardinal(WordAt(AData, APosition + 2)) shl 16);
end;

{ TCompoundFile }

constructor TCompoundFile.Create(const AData: TBytes);
const
  Signature: array[0..7] of Byte = ($D0, $CF, $11, $E0, $A1, $B1, $1A, $E1);
begin
  inherited Create;
  FData := AData;
  if Length(FData) < 512 then
    raise EOtherFile.Create('');
  for var Index := 0 to High(Signature) do
    if FData[Index] <> Signature[Index] then
      raise EOtherFile.Create('');

  var SectorShift := WordAt(FData, 30);
  var MiniShift := WordAt(FData, 32);
  if not (SectorShift in [9, 12]) or (MiniShift <> 6) then
    raise EDamage.Create('sector size');
  FSectorSize := 1 shl SectorShift;
  FMiniSize := 1 shl MiniShift;
  FMiniCutoff := 4096;

  LoadFat;
  FDirectory := ReadChain(LongAt(FData, 48));
  if Length(FDirectory) < 128 then
    raise EDamage.Create('directory');
  if LongAt(FData, 60) < FirstMark then
    FMiniFat := ReadFat(Chain(LongAt(FData, 60), FFat));
  { the root's own stream holds the small ones }
  if EntryStart(0) < FirstMark then
    FMiniStream := ReadChain(EntryStart(0));
end;

function TCompoundFile.Sector(ANumber: Cardinal): Integer;
begin
  var Offset := (Int64(ANumber) + 1) * FSectorSize;
  if (ANumber >= FirstMark) or (Offset >= Length(FData)) then
    raise EDamage.Create('sector');
  Result := Offset;
end;

function TCompoundFile.Chain(AFirst: Cardinal; const AFat: TArray<Cardinal>): TArray<Cardinal>;
begin
  Result := nil;
  var Count := 0;
  var Current := AFirst;
  while Current <> EndOfChain do
  begin
    { longer than the table: it has come back on itself }
    if (Current >= Cardinal(Length(AFat))) or (Count >= Length(AFat)) then
      raise EDamage.Create('sector chain');
    if Count = Length(Result) then
      SetLength(Result, Max(16, Count * 2));
    Result[Count] := Current;
    Inc(Count);
    Current := AFat[Current];
  end;
  SetLength(Result, Count);
end;

function TCompoundFile.ReadChain(AFirst: Cardinal): TBytes;
begin
  var Sectors := Chain(AFirst, FFat);
  { all of them there before the room is made: a table can name more than the file has. (The last sector may be cut
    short: the rest is 0) }
  for var Number in Sectors do
    Sector(Number);
  SetLength(Result, Length(Sectors) * FSectorSize);
  for var Index := 0 to High(Sectors) do
  begin
    var Offset := Sector(Sectors[Index]);
    Move(FData[Offset], Result[Index * FSectorSize], Min(FSectorSize, Length(FData) - Offset));
  end;
end;

function TCompoundFile.ReadFat(const ASectors: TArray<Cardinal>): TArray<Cardinal>;
begin
  var PerSector := FSectorSize div 4;
  SetLength(Result, Length(ASectors) * PerSector);
  for var Index := 0 to High(ASectors) do
  begin
    var Offset := Sector(ASectors[Index]);
    for var Entry := 0 to PerSector - 1 do
      Result[Index * PerSector + Entry] :=
        if Offset + Entry * 4 + 4 <= Length(FData) then LongAt(FData, Offset + Entry * 4) else $FFFFFFFF;
  end;
end;

procedure TCompoundFile.LoadFat;
const
  InHeader = 109;
begin
  var Sectors: TArray<Cardinal> := nil;
  var Known := autofree TDictionary<Cardinal, Boolean>.Create;

  { AFrom..: numbers of the table's own sectors; a sector twice would let a small file ask for a large table }
  var Collect := procedure(AOffset, ACount: Integer)
    begin
      for var Index := 0 to ACount - 1 do
      begin
        if AOffset + Index * 4 + 4 > Length(FData) then
          Exit;
        var Number := LongAt(FData, AOffset + Index * 4);
        if Number >= FirstMark then
          Continue;
        if not Known.TryAdd(Number, True) then
          raise EDamage.Create('sector table');
        Sectors := Sectors + [Number];
      end;
    end;

  Collect(76, InHeader);
  var PerSector := FSectorSize div 4;
  var Extra := LongAt(FData, 68);
  while Extra < FirstMark do
  begin
    if not Known.TryAdd(Extra, True) then
      raise EDamage.Create('sector table');
    var Offset := Sector(Extra);
    Collect(Offset, PerSector - 1);
    if Offset + FSectorSize > Length(FData) then
      Break;
    Extra := LongAt(FData, Offset + FSectorSize - 4);
  end;
  FFat := ReadFat(Sectors);
end;

function TCompoundFile.EntryStart(ASector: Integer): Cardinal;
begin
  Result := LongAt(FDirectory, ASector * 128 + 116);
end;

function TCompoundFile.Find(const AName: string; out AStream: TBytes): Boolean;
const
  KindStream = 2;
begin
  AStream := nil;
  for var Entry := 0 to Length(FDirectory) div 128 - 1 do
  begin
    var Start := Entry * 128;
    var NameLength := WordAt(FDirectory, Start + 64) div 2 - 1;
    if (FDirectory[Start + 66] <> KindStream) or (NameLength <> Length(AName)) then
      Continue;
    var EntryName := TEncoding.Unicode.GetString(FDirectory, Start, NameLength * 2);
    if not SameText(EntryName, AName) then
      Continue;

    var Size: Int64 := LongAt(FDirectory, Start + 120);
    if Size = 0 then
      Exit(True);
    if Size >= FMiniCutoff then
      AStream := ReadChain(EntryStart(Entry))
    else
    begin
      var Sectors := Chain(EntryStart(Entry), FMiniFat);
      if Length(Sectors) > Length(FMiniStream) div FMiniSize then
        raise EDamage.Create('small sector');
      SetLength(AStream, Length(Sectors) * FMiniSize);
      for var Index := 0 to High(Sectors) do
      begin
        var Offset := Int64(Sectors[Index]) * FMiniSize;
        if Offset + FMiniSize > Length(FMiniStream) then
          raise EDamage.Create('small sector');
        Move(FMiniStream[Offset], AStream[Index * FMiniSize], FMiniSize);
      end;
    end;
    if Size > Length(AStream) then
      raise EDamage.Create('stream size');
    SetLength(AStream, Size);
    Exit(True);
  end;
  Result := False;
end;

{ TRecordReader }

procedure TRecordReader.Init(const AData: TBytes; const AStarts, AEnds: TArray<Integer>);
begin
  FData := AData;
  FStarts := AStarts;
  FEnds := AEnds;
  FPiece := 0;
  FPosition := AStarts[0];
end;

function TRecordReader.AtEnd: Boolean;
begin
  while (FPosition >= FEnds[FPiece]) and (FPiece < High(FStarts)) do
    NextPiece;
  Result := FPosition >= FEnds[FPiece];
end;

procedure TRecordReader.NextPiece;
begin
  if FPiece = High(FStarts) then
    raise EDamage.Create('record length');
  Inc(FPiece);
  FPosition := FStarts[FPiece];
end;

function TRecordReader.ReadByte: Byte;
begin
  if AtEnd then
    raise EDamage.Create('record length');
  Result := FData[FPosition];
  Inc(FPosition);
end;

function TRecordReader.ReadWord: Word;
begin
  Result := ReadByte;
  Result := Result or (ReadByte shl 8);
end;

function TRecordReader.ReadLong: Cardinal;
begin
  Result := ReadWord;
  Result := Result or (Cardinal(ReadWord) shl 16);
end;

function TRecordReader.ReadDouble: Double;
begin
  var Bits: UInt64 := ReadLong;
  Bits := Bits or (UInt64(ReadLong) shl 32);
  Move(Bits, Result, SizeOf(Result));
end;

procedure TRecordReader.Skip(ACount: Int64);
begin
  while ACount > 0 do
  begin
    if AtEnd then
      raise EDamage.Create('record length');
    var Step := Min(ACount, Int64(FEnds[FPiece] - FPosition));
    Inc(FPosition, Step);
    Dec(ACount, Step);
  end;
end;

function TRecordReader.ReadCharacters(ALength: Integer; AWide: Boolean): string;
begin
  Result := '';
  var Wide := AWide;
  while ALength > 0 do
  begin
    while FPosition >= FEnds[FPiece] do
    begin
      NextPiece;
      if FPosition < FEnds[FPiece] then
      begin
        Wide := FData[FPosition] and 1 <> 0;
        Inc(FPosition);
      end;
    end;

    var Here := FEnds[FPiece] - FPosition;
    if Wide then
      Here := Here div 2;
    { half a character at the end of a piece }
    if Here = 0 then
      raise EDamage.Create('text');
    Here := Min(Here, ALength);
    var Part: string;
    SetLength(Part, Here);
    for var Index := 0 to Here - 1 do
      Part[Index + 1] := if Wide then Char(FData[FPosition + Index * 2] or (FData[FPosition + Index * 2 + 1] shl 8))
        else Char(FData[FPosition + Index]);
    Inc(FPosition, if Wide then Here * 2 else Here);
    Result := Result + Part;
    Dec(ALength, Here);
  end;
end;

function TRecordReader.ReadText(ALength: Integer): string;
begin
  var Flags := ReadByte;
  var Runs := if Flags and 8 <> 0 then ReadWord else 0;
  var Phonetic := if Flags and 4 <> 0 then ReadLong else 0;
  Result := ReadCharacters(ALength, Flags and 1 <> 0);
  Skip(Int64(Runs) * 4 + Phonetic);
end;

{ TWorkbookReader }

constructor TWorkbookReader.Create(const AData: TBytes);
begin
  inherited Create;
  FData := AData;
  FFormats := TDictionary<Integer, string>.Create;
  FCellFormats := TList<Integer>.Create;
  FIsDate := TDictionary<Integer, Boolean>.Create;
end;

destructor TWorkbookReader.Destroy;
begin
  FIsDate.Free;
  FCellFormats.Free;
  FFormats.Free;
  inherited;
end;

function TWorkbookReader.PeekKind: Integer;
begin
  Result := if FPosition <= Length(FData) - 4 then WordAt(FData, FPosition) else -1;
end;

procedure TWorkbookReader.Next;
begin
  FKind := PeekKind;
  if FKind < 0 then
    raise EDamage.Create('end of records');
  var Starts, Ends: TArray<Integer>;
  var Count := 0;
  repeat
    var Start := FPosition + 4;
    var Finish := Start + WordAt(FData, FPosition + 2);
    if Finish > Length(FData) then
      raise EDamage.Create('record length');
    if Count = Length(Starts) then
    begin
      SetLength(Starts, Max(1, Count * 2));
      SetLength(Ends, Length(Starts));
    end;
    Starts[Count] := Start;
    Ends[Count] := Finish;
    Inc(Count);
    FPosition := Finish;
  until PeekKind <> recContinue;
  SetLength(Starts, Count);
  SetLength(Ends, Count);
  FRecord.Init(FData, Starts, Ends);
end;

procedure TWorkbookReader.ReadBof(out ASubstream: Integer);
begin
  Next;
  { BIFF2, 3 and 4 have a number of their own }
  if (FKind = $0009) or (FKind = $0209) or (FKind = $0409) then
    raise EOldFile.Create('');
  if FKind <> recBof then
    raise EDamage.Create('start of records');
  if FRecord.ReadWord <> $0600 then
    raise EOldFile.Create('');
  ASubstream := FRecord.ReadWord;
end;

procedure TWorkbookReader.ReadSharedTexts;
begin
  FRecord.ReadLong;
  var Announced: Int64 := FRecord.ReadLong;
  var Texts := autofree TList<string>.Create;
  { (some writers announce more than they write: what is there counts, and a cell asking for more is an error) }
  while (Texts.Count < Announced) and not FRecord.AtEnd do
    Texts.Add(FRecord.ReadText(FRecord.ReadWord));
  FTexts := Texts.ToArray;
end;

function TWorkbookReader.IsDateFormat(ACellFormat: Integer): Boolean;
begin
  if (ACellFormat < 0) or (ACellFormat >= FCellFormats.Count) then
    Exit(False);
  var Format := FCellFormats[ACellFormat];
  if FIsDate.TryGetValue(Format, Result) then
    Exit;
  var Code: string;
  Result := if FFormats.TryGetValue(Format, Code) then XlsxIsDateFormatCode(Code) else XlsxIsBuiltinDateFormat(Format);
  FIsDate.Add(Format, Result);
end;

function TWorkbookReader.NumberCell(AValue: Double; ACellFormat: Integer): TXlsCell;
begin
  Result := Default(TXlsCell);
  Result.Kind := xlkNumber;
  Result.Number := AValue;
  if IsNan(AValue) or IsInfinite(AValue) then
    raise EDamage.Create('number');
  if not IsDateFormat(ACellFormat) or (AValue < 0) then
    Exit;
  { below 1: a time of day, in both calendars }
  var Moment := AValue;
  if AValue >= 1 then
    if FDate1904 then
      Moment := AValue + Days1904
    { Excel's 1900 had a February 29: the days before it are one off }
    else if AValue < 60 then
      Moment := AValue + 1;
  if Moment >= LastDay + 1 then
    Exit;
  Result.Kind := xlkDate;
  Result.Number := Moment;
end;

function TextCell(const AText: string): TXlsCell;
begin
  Result := Default(TXlsCell);
  Result.Kind := if AText = '' then xlkEmpty else xlkText;
  Result.Text := AText;
end;

function BoolCell(AValue: Byte): TXlsCell;
begin
  Result := Default(TXlsCell);
  Result.Kind := xlkBool;
  Result.Number := if AValue <> 0 then 1 else 0;
end;

function ErrorCell(ACode: Byte): TXlsCell;
begin
  Result := Default(TXlsCell);
  Result.Kind := xlkError;
  case ACode of
    $00: Result.Text := '#NULL!';
    $07: Result.Text := '#DIV/0!';
    $0F: Result.Text := '#VALUE!';
    $17: Result.Text := '#REF!';
    $1D: Result.Text := '#NAME?';
    $24: Result.Text := '#NUM!';
  else
    Result.Text := '#N/A';
  end;
end;

{ a number in four bytes: a whole number or the upper half of a Double, either a hundredth of it }
function RkValue(ABits: Cardinal): Double;
begin
  if ABits and 2 <> 0 then
    Result := SarLongint(Integer(ABits), 2)
  else
  begin
    var Bits := UInt64(ABits and $FFFFFFFC) shl 32;
    Move(Bits, Result, SizeOf(Result));
  end;
  if ABits and 1 <> 0 then
    Result := Result / 100;
end;

procedure TWorkbookReader.ReadCells(ASheet: TXlsSheet);
begin
  { a chart within the sheet has records of its own between its BOF and EOF }
  var Depth := 0;
  repeat
    Next;
    if FKind = recBof then
      Inc(Depth)
    else if FKind = recEof then
      Dec(Depth);
    if Depth <> 0 then
      Continue;

    case FKind of
      recLabelSst, recLabel, recRString, recNumber, recRk, recMulRk, recFormula, recBoolErr:
        begin
          var Row: Integer := FRecord.ReadWord;
          var Column: Integer := FRecord.ReadWord;
          if FKind = recMulRk then
          begin
            { format and value for each column, then the last column: two bytes that are no value }
            var Pending := FRecord.ReadWord;
            while not FRecord.AtEnd do
            begin
              var Value := RkValue(FRecord.ReadLong);
              ASheet.Put(Row, Column, NumberCell(Value, Pending));
              Inc(Column);
              Pending := FRecord.ReadWord;
            end;
            Continue;
          end;

          var CellFormat := FRecord.ReadWord;
          case FKind of
            recLabelSst:
              begin
                var Number := FRecord.ReadLong;
                if Number >= Cardinal(Length(FTexts)) then
                  raise EDamage.Create('shared text');
                ASheet.Put(Row, Column, TextCell(FTexts[Number]));
              end;
            recLabel, recRString:
              ASheet.Put(Row, Column, TextCell(FRecord.ReadText(FRecord.ReadWord)));
            recNumber:
              ASheet.Put(Row, Column, NumberCell(FRecord.ReadDouble, CellFormat));
            recRk:
              ASheet.Put(Row, Column, NumberCell(RkValue(FRecord.ReadLong), CellFormat));
            recBoolErr:
              begin
                var Value := FRecord.ReadByte;
                ASheet.Put(Row, Column, if FRecord.ReadByte = 0 then BoolCell(Value) else ErrorCell(Value));
              end;
            recFormula:
              begin
                var Bits: UInt64 := FRecord.ReadLong;
                Bits := Bits or (UInt64(FRecord.ReadLong) shl 32);
                { not a number: its kind in the first byte, the value in the third }
                if Bits shr 48 = $FFFF then
                  case Bits and $FF of
                    0:
                      begin
                        { the text is in a record of its own, after the formula shared or the table's when there is one }
                        while (PeekKind = recSharedFormula) or (PeekKind = recArray) or (PeekKind = recTable) do
                          Next;
                        if PeekKind = recString then
                        begin
                          Next;
                          ASheet.Put(Row, Column, TextCell(FRecord.ReadText(FRecord.ReadWord)));
                        end;
                      end;
                    1: ASheet.Put(Row, Column, BoolCell((Bits shr 16) and $FF));
                    2: ASheet.Put(Row, Column, ErrorCell((Bits shr 16) and $FF));
                  end
                else
                begin
                  var Value: Double;
                  Move(Bits, Value, SizeOf(Value));
                  ASheet.Put(Row, Column, NumberCell(Value, CellFormat));
                end;
              end;
          end;
        end;
    end;
  until Depth < 0;
end;

procedure TWorkbookReader.Read(ASheets: TObjectList<TXlsSheet>);
begin
  var Substream: Integer;
  ReadBof(Substream);
  var Positions := autofree TList<Integer>.Create;
  repeat
    Next;
    case FKind of
      recFilePass:
        raise ELocked.Create('');
      recDateMode:
        FDate1904 := FRecord.ReadWord = 1;
      recFormat:
        begin
          var Number := FRecord.ReadWord;
          FFormats.AddOrSetValue(Number, FRecord.ReadText(FRecord.ReadWord));
        end;
      recXf:
        begin
          FRecord.ReadWord;
          FCellFormats.Add(FRecord.ReadWord);
        end;
      recSst:
        ReadSharedTexts;
      recBoundSheet:
        begin
          var Position := FRecord.ReadLong;
          if (Position >= Cardinal(Length(FData))) or (Positions.IndexOf(Integer(Position)) >= 0) then
            raise EDamage.Create('sheet position');
          FRecord.ReadByte;
          var Kind := FRecord.ReadByte;
          var Name := FRecord.ReadText(FRecord.ReadByte);
          Positions.Add(Position);
          ASheets.Add(TXlsSheet.Create(Name, Kind = 0));
        end;
    end;
  until FKind = recEof;

  for var Index := 0 to ASheets.Count - 1 do
    if ASheets[Index].IsWorksheet then
    begin
      FPosition := Positions[Index];
      ReadBof(Substream);
      ReadCells(ASheets[Index]);
    end;
end;

{ TXlsSheet }

constructor TXlsSheet.Create(const AName: string; AIsWorksheet: Boolean);
begin
  inherited Create;
  FName := AName;
  FIsWorksheet := AIsWorksheet;
  FCells := TDictionary<Cardinal, TXlsCell>.Create;
end;

destructor TXlsSheet.Destroy;
begin
  FCells.Free;
  inherited;
end;

procedure TXlsSheet.Put(ARow, ACol: Integer; const ACell: TXlsCell);
begin
  { BIFF8's sheet: 65536 rows, 256 columns }
  if ACol > 255 then
    raise EDamage.Create('column');
  if ACell.Kind = xlkEmpty then
    Exit;
  FCells.AddOrSetValue((Cardinal(ARow) shl 16) or Cardinal(ACol), ACell);
  FMaxRow := Max(FMaxRow, ARow + 1);
  FMaxCol := Max(FMaxCol, ACol + 1);
end;

function TXlsSheet.Cell(ARow, ACol: Integer): TXlsCell;
begin
  if (ARow < 1) or (ARow > FMaxRow) or (ACol < 1) or (ACol > FMaxCol) or
    not FCells.TryGetValue((Cardinal(ARow - 1) shl 16) or Cardinal(ACol - 1), Result) then
    Result := Default(TXlsCell);
end;

function NumberText(AValue: Double): string;
begin
  { a whole number in all its digits (an account's number), not 1.23E15 }
  Result := if (Frac(AValue) = 0) and (Abs(AValue) < 1E18) then IntToStr(Round(AValue))
    else FloatToStr(AValue, TFormatSettings.Invariant);
end;

function MomentText(AValue: Double): string;
const
  SecondsADay = 86400;
begin
  var Seconds := Round(AValue * SecondsADay);
  var Day := Seconds div SecondsADay;
  Seconds := Seconds mod SecondsADay;
  Result := '';
  if Day > 0 then
  begin
    var Year, Month, DayOfMonth: Word;
    DecodeDate(Day, Year, Month, DayOfMonth);
    Result := Format('%.4d-%.2d-%.2d', [Year, Month, DayOfMonth]);
  end;
  if (Day = 0) or (Seconds > 0) then
    Result := Result + (if Day > 0 then ' ' else '') +
      Format('%.2d:%.2d:%.2d', [Seconds div 3600, Seconds div 60 mod 60, Seconds mod 60]);
end;

function TXlsSheet.CellText(ARow, ACol: Integer): string;
begin
  var Value := Cell(ARow, ACol);
  case Value.Kind of
    xlkText, xlkError: Result := Value.Text;
    xlkNumber: Result := NumberText(Value.Number);
    xlkDate: Result := MomentText(Value.Number);
    xlkBool: Result := if Value.Number <> 0 then 'TRUE' else 'FALSE';
  else
    Result := '';
  end;
end;

{ TXlsBook }

constructor TXlsBook.Create;
begin
  inherited;
  FSheets := TObjectList<TXlsSheet>.Create(True);
end;

destructor TXlsBook.Destroy;
begin
  FSheets.Free;
  inherited;
end;

procedure TXlsBook.Load(const AData: TBytes; const AFileName: string);
begin
  try
    var Compound := autofree TCompoundFile.Create(AData);
    var Workbook: TBytes;
    if not Compound.Find('Workbook', Workbook) then
    begin
      { an xlsx with a password is a compound file too }
      if Compound.Find('EncryptedPackage', Workbook) then
        raise ELocked.Create('');
      if Compound.Find('Book', Workbook) then
        raise EOldFile.Create('');
      raise EOtherFile.Create('');
    end;
    var Reader := autofree TWorkbookReader.Create(Workbook);
    Reader.Read(FSheets);
    FDate1904 := Reader.Date1904;
  except
    on E: EOtherFile do
      raise EXlsNotSupported.CreateFmt(SXlsNotWorkbook, [AFileName]);
    on E: EOldFile do
      raise EXlsNotSupported.CreateFmt(SXlsOldVersion, [AFileName]);
    on E: ELocked do
      raise EXlsEncrypted.CreateFmt(SXlsEncrypted, [AFileName]);
    on E: EDamage do
      raise EXlsDamaged.CreateFmt(SXlsDamaged, [AFileName, E.Message]);
  end;
end;

class function TXlsBook.Open(const AFileName: string): TXlsBook;
begin
  var Stream := autofree TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  var Data: TBytes;
  SetLength(Data, Stream.Size);
  if Data <> nil then
    Stream.ReadBuffer(Data[0], Length(Data));
  Result := TXlsBook.Create;
  try
    Result.Load(Data, ExtractFileName(AFileName));
  except
    Result.Free;
    raise;
  end;
end;

class function TXlsBook.OpenStream(AStream: TStream): TXlsBook;
begin
  var Data: TBytes;
  SetLength(Data, AStream.Size - AStream.Position);
  if Data <> nil then
    AStream.ReadBuffer(Data[0], Length(Data));
  Result := TXlsBook.Create;
  try
    Result.Load(Data, '.xls');
  except
    Result.Free;
    raise;
  end;
end;

function TXlsBook.SheetCount: Integer;
begin
  Result := FSheets.Count;
end;

function TXlsBook.Sheet(AIndex: Integer): TXlsSheet;
begin
  if (AIndex < 0) or (AIndex >= FSheets.Count) then
    raise EXlsError.CreateFmt(SXlsSheetMissing, [AIndex]);
  Result := FSheets[AIndex];
end;

end.
