/// <summary>
///   모든 내보내기 포맷(CSV, TSV, Excel, HTML, JSON, Markdown, SQL, XML)을 등록한다. 포맷 유닛은 initialization 에서 스스로
///   등록하므로, 이름으로 내보내는 메서드(<c>ExportToHtml</c> 등)를 공개한 유닛은 이것을 uses 에 넣는다. 넣지 않으면 앱이
///   그 포맷 유닛을 따로 쓰지 않는 한 「지원하지 않는 포맷」 예외가 난다.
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
