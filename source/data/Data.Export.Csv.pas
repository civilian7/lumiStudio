/// <summary>
///   CSV/TSV export writer. Wraps the core System.Csv.TCsvWriter (quoting/escaping).
///   Registers itself as 'csv' (optional delimiter) and 'tsv' (tab forced).
/// </summary>
unit Data.Export.Csv;

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Csv,
  Data.Export.Types,
  Data.Export.Base,
  Data.Export.Manager;
{$ENDREGION}

type
  TCsvExportFormat = class(TExportFormatBase)
  strict private
    FName: string;
    FExt: string;
    FForceDelim: Char;   // #0 = 옵션 구분자 사용
  public
    constructor Create(const AName, AExt: string; AForceDelim: Char);

    function  FormatName: string; override;
    function  FileExtension: string; override;
    procedure WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions); override;
  end;

constructor TCsvExportFormat.Create(const AName, AExt: string; AForceDelim: Char);
begin
  inherited Create;

  FName := AName;
  FExt := AExt;
  FForceDelim := AForceDelim;
end;

function TCsvExportFormat.FormatName: string;
begin
  Result := FName;
end;

function TCsvExportFormat.FileExtension: string;
begin
  Result := FExt;
end;

procedure TCsvExportFormat.WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions);
begin
  var LEnc := AOptions.Encoding;
  if LEnc = nil then
  begin
    LEnc := TEncoding.UTF8;
  end;

  { BOM — 라이터는 AWriteBom=False 로 항상 BOM 을 억제하고, CsvBom 옵션에 따라 여기서 수동 부착.
    (라이터의 BOM 억제는 UTF-8 계열만 지원 — 그 외 인코딩은 라이터가 preamble 을 또 쓸 수 있음) }
  if AOptions.CsvBom then
  begin
    var LPre := LEnc.GetPreamble;
    if Length(LPre) > 0 then
    begin
      AStream.WriteBuffer(LPre[0], Length(LPre));
    end;
  end;

  var LOpts := TCsvOptions.Default;
  if FForceDelim <> #0 then
    LOpts.Delimiter := FForceDelim
  else
    LOpts.Delimiter := AOptions.CsvDelimiter;

  LOpts.Quote := AOptions.CsvQuote;

  var LWriter := TCsvWriter.Create(AStream, False, LOpts, LEnc, False);   // AWriteBom=False 고정 — BOM 은 위에서 수동 부착
  try
    var LCols := ASource.ColumnCount;

    if AOptions.IncludeHeader then
    begin
      var LHdr: TArray<string>;
      SetLength(LHdr, LCols);
      for var I := 0 to LCols - 1 do
      begin
        LHdr[I] := ASource.ColumnName(I);
      end;

      LWriter.WriteRow(LHdr);
    end;

    ASource.Reset;
    while ASource.MoveNext do
    begin
      var LRow: TArray<string>;
      SetLength(LRow, LCols);
      for var I := 0 to LCols - 1 do
      begin
        if ASource.IsNull(I) then
        begin
          LRow[I] := AOptions.NullText;
        end
        else
        if AOptions.CsvFormulaGuard then
        begin
          LRow[I] := ExportGuardFormula(ASource.Value(I));
        end
        else
        begin
          LRow[I] := ASource.Value(I);
        end;
      end;

      LWriter.WriteRow(LRow);
    end;
  finally
    LWriter.Free;
  end;
end;

initialization
  TDataExport.RegisterFormat(TCsvExportFormat.Create('csv', 'csv', #0));
  TDataExport.RegisterFormat(TCsvExportFormat.Create('tsv', 'tsv', #9));
end.
