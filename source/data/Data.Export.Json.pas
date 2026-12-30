/// <summary>
///   JSON export writer — an array of objects [{"col":val,...}]. With the Typed option, numbers, booleans and null
///   are written raw by ColumnType; otherwise everything is written as strings.
/// </summary>
unit Data.Export.Json;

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

// 주의: TEncodingDetector.JsStringEscape 를 쓰지 않는다 — 작은따옴표 JS 리터럴용이라 '"' 를 두고 CR 을
//   지우며 제어 문자를 그대로 둔다. 따옴표가 든 값이 깨진 JSON 이 됐다(LumiQuery 실측).
function JsonEscape(const AText: string): string;
begin
  var LSb := TStringBuilder.Create(Length(AText) + 8);
  try
    for var LCh in AText do
    begin
      case LCh of
        '"':
          begin
            LSb.Append('\"');
          end;
        '\':
          begin
            LSb.Append('\\');
          end;
        #8:
          begin
            LSb.Append('\b');
          end;
        #9:
          begin
            LSb.Append('\t');
          end;
        #10:
          begin
            LSb.Append('\n');
          end;
        #12:
          begin
            LSb.Append('\f');
          end;
        #13:
          begin
            LSb.Append('\r');
          end;
        #0..#7, #11, #14..#31:
          begin
            LSb.Append('\u').Append(IntToHex(Ord(LCh), 4));
          end;
      else
        LSb.Append(LCh);
      end;
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

type
  TJsonExportFormat = class(TExportFormatBase)
  strict private
    function JsonValue(const ASource: IExportSource; AIndex: Integer; const AOptions: TExportOptions): string;
  public
    function  FormatName: string; override;
    function  FileExtension: string; override;
    procedure WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions); override;
  end;

function TJsonExportFormat.FormatName: string;
begin
  Result := 'json';
end;

function TJsonExportFormat.FileExtension: string;
begin
  Result := 'json';
end;

function TJsonExportFormat.JsonValue(const ASource: IExportSource; AIndex: Integer; const AOptions: TExportOptions): string;
begin
  if ASource.IsNull(AIndex) then
  begin
    Exit('null');
  end;

  var LVal := ASource.Value(AIndex);

  if AOptions.Json.Typed then
  begin
    case ASource.ColumnType(AIndex) of
      ectInteger, ectFloat:
        begin
          // 정규 표기일 때만 원시 숫자 — '00123' 을 그대로 쓰면 JSON 이 깨진다.
          if ExportIsPlainNumber(LVal) then
          begin
            Exit(LVal);
          end;
        end;
      ectBoolean:
        begin
          var LLow := LVal.ToLower;
          if (LLow = 'true') or (LLow = '1') or (LLow = 't') or (LLow = 'yes') then
          begin
            Exit('true');
          end;

          if (LLow = 'false') or (LLow = '0') or (LLow = 'f') or (LLow = 'no') then
          begin
            Exit('false');
          end;
        end;
    end;
  end;

  { 기본: 문자열(이스케이프) }
  Result := '"' + JsonEscape(LVal) + '"';
end;

procedure TJsonExportFormat.WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions);
begin
  var LNL := '';
  var LSp := '';
  if AOptions.Json.Pretty then
  begin
    LNL := sLineBreak;
    LSp := ' ';
  end;

  var LCols := ASource.ColumnCount;
  var LSb := TStringBuilder.Create;
  try
    LSb.Append('[');

    ASource.Reset;
    var LFirst := True;
    while ASource.MoveNext do
    begin
      if not LFirst then
      begin
        LSb.Append(',');
      end;

      LFirst := False;
      LSb.Append(LNL);
      if AOptions.Json.Pretty then
      begin
        LSb.Append('  ');
      end;

      LSb.Append('{');
      for var I := 0 to LCols - 1 do
      begin
        if I > 0 then
        begin
          LSb.Append(',');
        end;

        LSb.Append(LNL);
        if AOptions.Json.Pretty then
        begin
          LSb.Append('    ');
        end;

        LSb.Append('"').Append(JsonEscape(ASource.ColumnName(I))).Append('":').Append(LSp);
        LSb.Append(JsonValue(ASource, I, AOptions));
      end;

      LSb.Append(LNL);
      if AOptions.Json.Pretty then
      begin
        LSb.Append('  ');
      end;

      LSb.Append('}');
    end;

    if not LFirst then
    begin
      LSb.Append(LNL);
    end;

    LSb.Append(']');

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
  TDataExport.RegisterFormat(TJsonExportFormat.Create);

end.
