/// <summary>
///   SQL INSERT export writer — generates an INSERT INTO statement per row.
///   The identifier quote character and table name are options (TSqlExportOptions); values are quoted by type.
/// </summary>
unit Data.Export.Sql;

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Data.Export.Types,
  Data.Export.Base,
  Data.Export.Manager;
{$ENDREGION}

type
  TSqlExportFormat = class(TExportFormatBase)
  strict private
    function  QuoteId(const AName: string; AQuote: Char): string;
    function  SqlValue(const ASource: IExportSource; AIndex: Integer; const AOpt: TSqlExportOptions): string;
  public
    function  FormatName: string; override;
    function  FileExtension: string; override;
    procedure WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions); override;
  end;

function TSqlExportFormat.FormatName: string;
begin
  Result := 'sql';
end;

function TSqlExportFormat.FileExtension: string;
begin
  Result := 'sql';
end;

function TSqlExportFormat.QuoteId(const AName: string; AQuote: Char): string;
begin
  { SQL Server 의 [이름] — 여는 것과 닫는 것이 다르고, 이름 안의 ] 를 두 번 쓴다. }
  if AQuote = '[' then
    Exit('[' + AName.Replace(']', ']]') + ']');

  Result := AQuote + AName.Replace(AQuote, AQuote + AQuote) + AQuote;
end;

{ 0x 로 시작하고 짝수 자리 16진만 든 글자면 그 16진(0x 뺀 것)을 돌려준다. }
function TryBlobHex(const AValue: string; out AHex: string): Boolean;
begin
  Result := False;
  if (Length(AValue) < 2) or not AValue.StartsWith('0x', True) or Odd(Length(AValue) - 2) then
    Exit;

  for var I := 3 to Length(AValue) do
    if not CharInSet(AValue[I], ['0'..'9', 'a'..'f', 'A'..'F']) then
      Exit;

  AHex := AValue.Substring(2).ToUpper;
  Result := True;
end;

function TSqlExportFormat.SqlValue(const ASource: IExportSource; AIndex: Integer; const AOpt: TSqlExportOptions): string;
begin
  if ASource.IsNull(AIndex) then
  begin
    Exit('NULL');
  end;

  var LVal := ASource.Value(AIndex);

  case ASource.ColumnType(AIndex) of
    ectInteger, ectFloat:
      begin
        // 정규 표기일 때만 숫자 리터럴 — '00123' 을 따옴표 없이 쓰면 0 이 사라진다.
        if ExportIsPlainNumber(LVal) then
        begin
          Exit(LVal);
        end;
      end;
    ectBinary:
      begin
        { 주의: BLOB 은 문자열 리터럴로 쓰지 않는다 — '0x0A..' 가 그 글자 그대로 BLOB 열에 들어간다. }
        var LHex: string;
        if TryBlobHex(LVal, LHex) then
        begin
          case AOpt.BinaryStyle of
            sbs0x:
              begin
                if LHex = '' then
                  Exit('0x');

                Exit('0x' + LHex);
              end;
            sbsPgBytea:
              Exit('''' + '\x' + LHex + '''::bytea');
            sbsHexToRaw:
              Exit('HEXTORAW(''' + LHex + ''')');
          else
            Exit('X''' + LHex + '''');
          end;
        end;
      end;
    ectBoolean:
      begin
        var LLow := LVal.ToLower;
        if (LLow = 'true') or (LLow = '1') or (LLow = 't') or (LLow = 'yes') then
        begin
          Exit('TRUE');
        end;

        if (LLow = 'false') or (LLow = '0') or (LLow = 'f') or (LLow = 'no') then
        begin
          Exit('FALSE');
        end;
      end;
  end;

  { 기본: 문자열 리터럴('' 이스케이프). MySQL 대상이면 역슬래시도 두 번 — 먼저 해야 '' 와 섞이지 않는다. }
  if AOpt.BackslashEscape then
    LVal := LVal.Replace('\', '\\');

  Result := '''' + LVal.Replace('''', '''''') + '''';
end;

procedure TSqlExportFormat.WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions);
begin
  var LCols := ASource.ColumnCount;
  var LQuote := AOptions.Sql.QuoteChar;
  if LQuote = #0 then
  begin
    LQuote := '"';
  end;

  var LTable := QuoteId(AOptions.Sql.TableName, LQuote);

  { 컬럼 목록(고정) }
  var LColList := '';
  for var I := 0 to LCols - 1 do
  begin
    if I > 0 then
    begin
      LColList := LColList + ', ';
    end;

    LColList := LColList + QuoteId(ASource.ColumnName(I), LQuote);
  end;

  var LSb := TStringBuilder.Create;
  try
    if AOptions.Sql.WithTransaction then
    begin
      var LBegin := AOptions.Sql.BeginStatement;
      if LBegin = '' then
      begin
        LBegin := 'BEGIN TRANSACTION';
      end;

      LSb.Append(LBegin).Append(';').Append(sLineBreak);
    end;

    ASource.Reset;
    while ASource.MoveNext do
    begin
      LSb.Append('INSERT INTO ').Append(LTable).Append(' (').Append(LColList).Append(') VALUES (');
      for var I := 0 to LCols - 1 do
      begin
        if I > 0 then
        begin
          LSb.Append(', ');
        end;

        LSb.Append(SqlValue(ASource, I, AOptions.Sql));
      end;

      LSb.Append(');').Append(sLineBreak);
    end;

    if AOptions.Sql.WithTransaction then
    begin
      LSb.Append('COMMIT;').Append(sLineBreak);
    end;

    var LEnc := AOptions.Encoding;
    if LEnc = nil then
    begin
      LEnc := TEncoding.UTF8;
    end;

    var LBytes := LEnc.GetBytes(LSb.ToString);
    if Length(LBytes) > 0 then
    begin
      AStream.WriteBuffer(LBytes[0], Length(LBytes));
    end;
  finally
    LSb.Free;
  end;
end;

initialization
  TDataExport.RegisterFormat(TSqlExportFormat.Create);

end.
