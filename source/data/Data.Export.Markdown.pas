/// <summary>Markdown pipe table export writer.</summary>
unit Data.Export.Markdown;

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
  TMarkdownExportFormat = class(TExportFormatBase)
  public
    function  FormatName: string; override;
    function  FileExtension: string; override;
    procedure WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions); override;
  end;

function MdCell(const S: string): string;
begin
  { 파이프·개행 이스케이프(테이블 셀은 한 줄) }
  Result := S.Replace('|', '\|').Replace(#13#10, ' ').Replace(#10, ' ').Replace(#13, ' ');
end;

function TMarkdownExportFormat.FormatName: string;
begin
  Result := 'markdown';
end;

function TMarkdownExportFormat.FileExtension: string;
begin
  Result := 'md';
end;

procedure TMarkdownExportFormat.WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions);
begin
  var LCols := ASource.ColumnCount;
  var LSb := TStringBuilder.Create;
  try
    { 헤더 + 구분선(Markdown 표는 헤더 필수 — IncludeHeader=False 여도 컬럼명 사용) }
    LSb.Append('|');
    for var I := 0 to LCols - 1 do
    begin
      LSb.Append(' ').Append(MdCell(ASource.ColumnName(I))).Append(' |');
    end;

    LSb.Append(sLineBreak).Append('|');
    for var I := 0 to LCols - 1 do
    begin
      LSb.Append(' --- |');
    end;

    LSb.Append(sLineBreak);

    ASource.Reset;
    while ASource.MoveNext do
    begin
      LSb.Append('|');
      for var I := 0 to LCols - 1 do
      begin
        if ASource.IsNull(I) then
          LSb.Append('  |')
        else
          LSb.Append(' ').Append(MdCell(ASource.Value(I))).Append(' |');
      end;

      LSb.Append(sLineBreak);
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
  TDataExport.RegisterFormat(TMarkdownExportFormat.Create);

end.
