/// <summary>HTML table export writer. With the option (<c>THtmlExportOptions.Document</c>) it can be wrapped in a
/// styled document.</summary>
unit Data.Export.Html;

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
  THtmlExportFormat = class(TExportFormatBase)
  public
    function  FormatName: string; override;
    function  FileExtension: string; override;
    procedure WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions); override;
  end;

function HtmlEscape(const S: string): string;
begin
  Result := S.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;');
end;

function THtmlExportFormat.FormatName: string;
begin
  Result := 'html';
end;

function THtmlExportFormat.FileExtension: string;
begin
  Result := 'html';
end;

procedure THtmlExportFormat.WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions);
begin
  var LEnc := AOptions.Encoding;
  if LEnc = nil then
  begin
    LEnc := TEncoding.UTF8;
  end;

  var LCols := ASource.ColumnCount;
  var LSb := TStringBuilder.Create;
  try
    if AOptions.Html.Document then
    begin
      // 선언하는 문자셋이 실제로 쓰는 인코딩과 어긋나면 브라우저가 한글을 깨뜨린다.
      var LCharset := LEnc.MIMEName.ToLower;
      if LCharset = '' then
      begin
        LCharset := 'utf-8';
      end;

      var LCss := AOptions.Html.Css;
      if LCss = '' then
      begin
        LCss := EXPORT_HTML_CSS;
      end;

      LSb.Append('<!DOCTYPE html>').Append(sLineBreak);
      LSb.Append('<html><head><meta charset="').Append(LCharset).Append('">').Append(sLineBreak);
      if AOptions.Html.Title <> '' then
      begin
        LSb.Append('<title>').Append(HtmlEscape(AOptions.Html.Title)).Append('</title>').Append(sLineBreak);
      end;

      LSb.Append('<style>').Append(sLineBreak).Append(LCss).Append(sLineBreak);
      LSb.Append('</style></head><body>').Append(sLineBreak);
      if AOptions.Html.Caption <> '' then
      begin
        LSb.Append('<div class="meta">').Append(HtmlEscape(AOptions.Html.Caption)).Append('</div>').Append(sLineBreak);
      end;
    end;

    LSb.Append('<table border="1" cellspacing="0" cellpadding="4">').Append(sLineBreak);

    if AOptions.IncludeHeader then
    begin
      LSb.Append('<thead><tr>');
      for var I := 0 to LCols - 1 do
      begin
        LSb.Append('<th>').Append(HtmlEscape(ASource.ColumnName(I))).Append('</th>');
      end;

      LSb.Append('</tr></thead>').Append(sLineBreak);
    end;

    LSb.Append('<tbody>').Append(sLineBreak);
    ASource.Reset;
    while ASource.MoveNext do
    begin
      LSb.Append('<tr>');
      for var I := 0 to LCols - 1 do
      begin
        if ASource.IsNull(I) then
          LSb.Append('<td></td>')
        else
          LSb.Append('<td>').Append(HtmlEscape(ASource.Value(I))).Append('</td>');
      end;

      LSb.Append('</tr>').Append(sLineBreak);
    end;

    LSb.Append('</tbody>').Append(sLineBreak).Append('</table>').Append(sLineBreak);

    if AOptions.Html.Document then
    begin
      LSb.Append('</body></html>').Append(sLineBreak);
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
  TDataExport.RegisterFormat(THtmlExportFormat.Create);

end.
