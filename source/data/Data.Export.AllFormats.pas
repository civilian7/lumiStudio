/// <summary>
///   Registers all export formats (CSV, TSV, Excel, HTML, JSON, Markdown, SQL, XML). Format units register
///   themselves in initialization, so a unit that publishes methods exporting by name (<c>ExportToHtml</c> etc.)
///   puts this in its uses. Without it, an "unsupported format" exception occurs unless the app uses that format
///   unit separately.
/// </summary>
unit Data.Export.AllFormats;

interface

implementation

{$REGION 'uses'}
uses
  Data.Export.Csv,
  Data.Export.Html,
  Data.Export.Json,
  Data.Export.Markdown,
  Data.Export.Sql,
  Data.Export.Xlsx,
  Data.Export.Xml;
{$ENDREGION}

end.
