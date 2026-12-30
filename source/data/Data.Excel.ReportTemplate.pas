/// <summary>
///   Report Designer — report template data structures + JSON parser.
///   HTML-based lightweight reports. Loads the seed catalog and user definitions together.
/// </summary>
unit Data.Excel.ReportTemplate;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json;
{$ENDREGION}

type
  /// <summary>
  ///   Report query definition. Phase 1 — one container for single and multiple queries.
  ///   Ordinary reports use only queries[0]. Master-detail/dashboard extensions are planned for Phase 2.
  /// </summary>
  TReportQuery = record
    Id: string;            // default 'main'. Token namespace when there are several queries ({FIELD.id.col})
    Sql: string;
  end;

  /// <summary>One column of the result table — name, label, alignment, format, footer aggregate.</summary>
  TReportField = record
    Name: string;          // column name or expression
    Caption: string;       // display label (header)
    Width: string;         // '20%' / '120px' / empty=auto
    Align: string;         // 'left' / 'center' / 'right'
    Format: string;         // 'integer' / 'currency' / 'date' / 'percent'
    IsExpression: Boolean;  // SUM/AVG/COUNT expression
    Footer: string;        // '' (none) / 'sum' / 'avg' / 'count' / 'min' / 'max' — column footer aggregate
  end;

  /// <summary>One report parameter — the user fills it in before running.</summary>
  TReportParameter = record
    Name: string;
    Caption: string;
    Kind: string;           // 'text' / 'date' / 'number' / 'select'
    DefaultValue: string;
    Options: TArray<string>;
  end;

  /// <summary>
  ///   Chart definition — compatible with Chart.js 4.x. Embeds a canvas in the body text area.
  /// </summary>
  TReportChart = record
    Id: string;             // canvas id (unique in the HTML)
    QueryId: string;        // id of the data source query (empty=primary)
    Kind: string;           // 'bar' / 'line' / 'pie' / 'doughnut' / 'area' / 'scatter'
    Title: string;
    LabelsCol: string;      // column name used for the x axis / labels
    SeriesCols: TArray<string>; // y axis / dataset columns
    HeightPx: Integer;      // 0=default 320
    Position: string;       // 'header' / 'top' / 'bottom' / 'footer' (default 'top')
    Palette: string;        // 'default' / 'pastel' / 'monochrome' / 'corporate' / 'vivid'
    // appearance options — mapped to Chart.js options
    ShowLegend: Boolean;       // show legend (default True)
    LegendPosition: string;    // 'top' / 'bottom' / 'left' / 'right' (default 'top')
    ShowDataLabels: Boolean;   // data labels (show the value above each point)
    ShowGrid: Boolean;         // grid lines (default True, ignored for pie/doughnut)
    ShowTooltip: Boolean;      // tooltip (default True)
    // per-series colors — an empty array uses the Palette. hex format (#rrggbb).
    // with more series, they cycle by modulo.
    SeriesColors: TArray<string>;
    // regression line — adds a least-squares regression line to scatter/line charts (default False)
    ShowRegression: Boolean;
    // axis title — an empty string shows none. Ignored for pie/doughnut.
    XAxisLabel: string;
    YAxisLabel: string;
    // number format — applied to axis ticks / data labels / tooltip values.
    // '' (default — as is) / 'comma' (1,234,567) / 'short' (1.2K, 3.4M, 5.6B)
    // / 'percent' (12%) / 'currency' (₩1,234)
    NumberFormat: string;
    // data sorting / limit — based on the first series.
    // SortBy: '' / 'value-desc' / 'value-asc' / 'label-asc' / 'label-desc'
    // TopN: 0=all, a positive number shows only the top N rows (after sorting)
    SortBy: string;
    TopN: Integer;
    // stacking — in bar/area, stacks series upward to show the total (default False).
    // Ignored for line/scatter/pie/doughnut.
    Stacked: Boolean;
    // fixed Y axis range — an empty string is auto. Kept as number strings ('0', '100', '-50.5')
    YAxisMin: string;
    YAxisMax: string;
    // NULL handling — 'skip' (line breaks) / 'zero' (replace with 0) / 'interp' (average of neighbors)
    // an empty string is the same as 'zero' (keeps the existing behavior)
    NullPolicy: string;
  end;

  /// <summary>Definition of one report template — queries, columns, parameters, etc.</summary>
  TReportTemplate = record
    Id: string;
    Name: string;
    Description: string;
    Title: string;
    SQL: string;           // SQL of the primary query (synced with queries[0] — compatibility alias)
    Queries: TArray<TReportQuery>;  // Phase 1 — always one or more. A single query is also held here
    PrimaryQuery: string;  // id of the default query (empty -> queries[0])
    Parameters: TArray<TReportParameter>;
    GroupBy: string;
    Fields: TArray<TReportField>;
    HeaderHtml: string;       // report header (top of the document, once)
    FooterHtml: string;       // report footer (bottom of the document, once)
    GroupHeaderHtml: string;
    GroupFooterHtml: string;
    SummaryHtml: string;
    PageHeaderHtml: string;   // page header (repeated on every page of print/PDF)
    PageFooterHtml: string;   // page footer (repeated on every page of print/PDF)
    GroupNewPage: Boolean;    // new page per group (document mode — quotations, transaction statements, etc.)
    { Master-detail (Phase 3) — primary=master, other query=detail.
      A :M.col token in the detail SQL is bound to the column value of the master row, and the detail is run
      again for each master row. }
    MasterDetail: Boolean;        // MD mode enabled
    MasterDetailDetailQid: string; // id of the detail query (id of one of the secondary queries)
    MasterBlockHtml: string;      // HTML shown above the detail table for each master row
    Style: string;
    IsUserDefined: Boolean;
    SourceFile: string;
    // information of the DB the form was made with (embedded automatically on save)
    SourceDbDialect: string;
    SourceDbPath: string;
    SourceDbName: string;
    // output paper — applied equally to preview / PDF / print
    PaperSize: string;     // 'A4' / 'Letter' / 'A3' / 'Legal' (default A4)
    Orientation: string;   // 'portrait' / 'landscape' (default portrait)
    // charts — embedded as canvas in the body text area (Chart.js 4.x)
    Charts: TArray<TReportChart>;
    // Korean font in PDF — if True, the Korean font is declared with @font-face. System fonts (Malgun Gothic /
    // Nanum Gothic / Noto Sans KR) are given as a fallback chain.
    EmbedKoreanFont: Boolean;
    // user-specified Korean font URL (optional). An empty string uses system fonts only.
    // possible forms:
    //   1. https://fonts.googleapis.com/css2?family=Noto+Sans+KR&display=swap (Google Fonts CSS)
    //   2. data:font/woff2;base64,... (inline base64 — recommended when distributing PDFs to users of other OSes)
    //   3. file:///C:/path/to/NanumGothic.woff2 (local font file)
    // used through @font-face / @import when EmbedKoreanFont is True and this URL is given.
    KoreanFontUrl: string;
    // PDF / HTML metadata — output as <meta name="..."> tags. Some PDF viewers show them as properties.
    Author: string;
    Keywords: string;
    Subject: string;
  end;

  /// <summary>Report template catalog. Reads from files and keeps them, and handles saving and deleting user
/// templates.</summary>
  TReportCatalog = class
  strict private
    class var FInstance: TReportCatalog;
    class constructor Create;
    class destructor Destroy;
  private
    FTemplates: TArray<TReportTemplate>;
    FLoaded: Boolean;
    procedure DoLoad;
    function ParseField(AObj: TJsonObject): TReportField;
    function ParseParam(AObj: TJsonObject): TReportParameter;
    function ParseTemplate(AObj: TJsonObject): TReportTemplate;
  public
    /// <summary>The one catalog used by the whole process. Created in the class constructor.</summary>
    class property Instance: TReportCatalog read FInstance;
    /// <summary>
    ///   Name -> an ASCII id usable in a file name (lowercase + alphanumerics + _ ).
    ///   Korean, spaces and special characters become _. An empty result gives 'report' + timestamp.
    /// </summary>
    class function MakeId(const AName: string): string; static;
    /// <summary>Reads the templates if they have not been read yet.</summary>
    procedure EnsureLoaded;
    /// <summary>Discards the cache and reads the templates from disk again.</summary>
    procedure Reload;
    /// <summary>List of all templates. Reads them on the first call.</summary>
    function Templates: TArray<TReportTemplate>;
    /// <summary>Returns the template with the same Id. Case is ignored; if there is none, an empty record.</summary>
    function FindById(const AId: string): TReportTemplate;
    /// <summary>Path of the user template folder (under userdata/reports).</summary>
    function UserDir: string;
    /// <summary>Saves a user template to a file under UserDir. False if Id or Name is empty.</summary>
    function SaveUserTemplate(const ATpl: TReportTemplate): Boolean;
    /// <summary>Deletes the file of a user-defined template. False if there is no target or it cannot be
/// deleted.</summary>
    function DeleteUserTemplate(const AId: string): Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.StrUtils,
  System.AppInfo,
  System.Log;
{$ENDREGION}

{$REGION 'TReportCatalog'}
class constructor TReportCatalog.Create;
begin
  FInstance := TReportCatalog.Create;
end;

class destructor TReportCatalog.Destroy;
begin
  FreeAndNil(FInstance);
end;

procedure TReportCatalog.EnsureLoaded;
begin
  if not FLoaded then
  begin
    DoLoad;
  end;

end;

procedure TReportCatalog.Reload;
begin
  FLoaded := False;
  DoLoad;
end;

function TReportCatalog.UserDir: string;
begin
  Result := TPath.Combine(TAppInfo.Paths.Data, 'reports');
end;

function TReportCatalog.ParseField(AObj: TJsonObject): TReportField;
begin
  Result := Default(TReportField);
  Result.Name := AObj.S['name'];
  Result.Caption := AObj.S['caption'];
  Result.Width := AObj.S['width'];
  Result.Align := AObj.S['align'];
  Result.Format := AObj.S['format'];
  Result.Footer := AObj.S['footer'];
  if AObj.Contains('expression') then
  begin
    Result.IsExpression := AObj.B['expression'];
  end;

end;

function TReportCatalog.ParseParam(AObj: TJsonObject): TReportParameter;
begin
  Result := Default(TReportParameter);
  Result.Name := AObj.S['name'];
  Result.Caption := AObj.S['caption'];
  Result.Kind := AObj.S['kind'];
  Result.DefaultValue := AObj.S['default'];
  if AObj.Contains('options') then
  begin
    var LArr := AObj.A['options'];
    SetLength(Result.Options, LArr.Count);
    for var I := 0 to LArr.Count - 1 do
      Result.Options[I] := LArr.S[I];
  end;
end;

function TReportCatalog.ParseTemplate(AObj: TJsonObject): TReportTemplate;
begin
  Result := Default(TReportTemplate);
  Result.Id := AObj.S['id'];
  Result.Name := AObj.S['name'];
  Result.Description := AObj.S['description'];
  Result.Title := AObj.S['title'];
  Result.SQL := AObj.S['sql'];
  Result.PrimaryQuery := AObj.S['primaryQuery'];
  { queries[] 우선, 없으면 sql 단일을 'main' 으로 래핑 }
  if AObj.Contains('queries') and not AObj.IsNull('queries') then
  begin
    var LQArr := AObj.A['queries'];
    SetLength(Result.Queries, LQArr.Count);
    for var I := 0 to LQArr.Count - 1 do
    begin
      var LQ := LQArr.O[I];
      Result.Queries[I].Id  := LQ.S['id'];
      Result.Queries[I].Sql := LQ.S['sql'];
      if Result.Queries[I].Id = '' then
        Result.Queries[I].Id := 'q' + IntToStr(I + 1);
    end;
  end;
  if Length(Result.Queries) = 0 then
  begin
    SetLength(Result.Queries, 1);
    Result.Queries[0].Id := 'main';
    Result.Queries[0].Sql := Result.SQL;
  end;
  { SQL alias 동기화 — primary 가 지정되어 있으면 그것, 아니면 queries[0] }
  if Result.PrimaryQuery <> '' then
  begin
    for var Q in Result.Queries do
      if SameText(Q.Id, Result.PrimaryQuery) then
      begin
        Result.SQL := Q.Sql;
        Break;
      end;
  end
  else
  if Result.SQL = '' then
    Result.SQL := Result.Queries[0].Sql;
  Result.GroupBy := AObj.S['groupBy'];
  Result.HeaderHtml := AObj.S['headerHtml'];
  Result.FooterHtml := AObj.S['footerHtml'];
  Result.GroupHeaderHtml := AObj.S['groupHeaderHtml'];
  Result.GroupFooterHtml := AObj.S['groupFooterHtml'];
  Result.SummaryHtml := AObj.S['summaryHtml'];
  Result.PageHeaderHtml := AObj.S['pageHeaderHtml'];
  Result.PageFooterHtml := AObj.S['pageFooterHtml'];
  if AObj.Contains('groupNewPage') then
    Result.GroupNewPage := AObj.B['groupNewPage'];
  if AObj.Contains('masterDetail') then
    Result.MasterDetail := AObj.B['masterDetail'];
  Result.MasterDetailDetailQid := AObj.S['masterDetailDetailQid'];
  Result.MasterBlockHtml := AObj.S['masterBlockHtml'];
  Result.Style := AObj.S['style'];
  Result.PaperSize := AObj.S['paperSize'];
  Result.Orientation := AObj.S['orientation'];
  if Result.PaperSize = '' then
  begin
    Result.PaperSize := 'A4';
  end;

  if Result.Orientation = '' then
  begin
    Result.Orientation := 'portrait';
  end;

  if AObj.Contains('sourceDb') and not AObj.IsNull('sourceDb') then
  begin
    var LDb := AObj.O['sourceDb'];
    if LDb <> nil then
    begin
      Result.SourceDbDialect := LDb.S['dialect'];
      Result.SourceDbPath    := LDb.S['filePath'];
      Result.SourceDbName    := LDb.S['displayName'];
    end;
  end;

  if AObj.Contains('parameters') then
  begin
    var LArr := AObj.A['parameters'];
    SetLength(Result.Parameters, LArr.Count);
    for var I := 0 to LArr.Count - 1 do
      Result.Parameters[I] := ParseParam(LArr.O[I]);
  end;
  if AObj.Contains('fields') then
  begin
    var LArr := AObj.A['fields'];
    SetLength(Result.Fields, LArr.Count);
    for var I := 0 to LArr.Count - 1 do
      Result.Fields[I] := ParseField(LArr.O[I]);
  end;
  if AObj.Contains('charts') then
  begin
    var LArr := AObj.A['charts'];
    SetLength(Result.Charts, LArr.Count);
    for var I := 0 to LArr.Count - 1 do
    begin
      var LC := LArr.O[I];
      Result.Charts[I].Id        := LC.S['id'];
      Result.Charts[I].QueryId   := LC.S['queryId'];
      Result.Charts[I].Kind      := LC.S['kind'];
      Result.Charts[I].Title     := LC.S['title'];
      Result.Charts[I].LabelsCol := LC.S['labelsCol'];
      Result.Charts[I].HeightPx  := LC.I['heightPx'];
      Result.Charts[I].Position  := LC.S['position'];
      Result.Charts[I].Palette   := LC.S['palette'];
      // 외관 옵션 — 누락 시 기본 True (호환성)
      if LC.Contains('showLegend') then
        Result.Charts[I].ShowLegend := LC.B['showLegend']
      else
        Result.Charts[I].ShowLegend := True;
      Result.Charts[I].LegendPosition := LC.S['legendPosition'];
      if LC.Contains('showDataLabels') then
        Result.Charts[I].ShowDataLabels := LC.B['showDataLabels'];
      if LC.Contains('showGrid') then
        Result.Charts[I].ShowGrid := LC.B['showGrid']
      else
        Result.Charts[I].ShowGrid := True;
      if LC.Contains('showTooltip') then
        Result.Charts[I].ShowTooltip := LC.B['showTooltip']
      else
        Result.Charts[I].ShowTooltip := True;
      if LC.Contains('seriesColors') then
      begin
        var LSerC := LC.A['seriesColors'];
        SetLength(Result.Charts[I].SeriesColors, LSerC.Count);
        for var J := 0 to LSerC.Count - 1 do
          Result.Charts[I].SeriesColors[J] := LSerC.S[J];
      end;
      if LC.Contains('showRegression') then
        Result.Charts[I].ShowRegression := LC.B['showRegression'];
      Result.Charts[I].XAxisLabel := LC.S['xAxisLabel'];
      Result.Charts[I].YAxisLabel := LC.S['yAxisLabel'];
      Result.Charts[I].NumberFormat := LC.S['numberFormat'];
      Result.Charts[I].SortBy := LC.S['sortBy'];
      Result.Charts[I].TopN := LC.I['topN'];
      if LC.Contains('stacked') then
        Result.Charts[I].Stacked := LC.B['stacked'];
      Result.Charts[I].YAxisMin := LC.S['yAxisMin'];
      Result.Charts[I].YAxisMax := LC.S['yAxisMax'];
      Result.Charts[I].NullPolicy := LC.S['nullPolicy'];
      if LC.Contains('seriesCols') then
      begin
        var LSer := LC.A['seriesCols'];
        SetLength(Result.Charts[I].SeriesCols, LSer.Count);
        for var J := 0 to LSer.Count - 1 do
          Result.Charts[I].SeriesCols[J] := LSer.S[J];
      end;
      if Result.Charts[I].Id = '' then
        Result.Charts[I].Id := 'chart' + IntToStr(I + 1);
      if Result.Charts[I].Kind = '' then
      begin
        Result.Charts[I].Kind := 'bar';
      end;

      if Result.Charts[I].Position = '' then
      begin
        Result.Charts[I].Position := 'top';
      end;

      if Result.Charts[I].HeightPx = 0 then
      begin
        Result.Charts[I].HeightPx := 320;
      end;

    end;
  end;
  if AObj.Contains('embedKoreanFont') then
    Result.EmbedKoreanFont := AObj.B['embedKoreanFont'];
  Result.KoreanFontUrl := AObj.S['koreanFontUrl'];
  Result.Author   := AObj.S['author'];
  Result.Keywords := AObj.S['keywords'];
  Result.Subject  := AObj.S['subject'];
end;

procedure TReportCatalog.DoLoad;
var
  LRoot: TJsonObject;
  LArr: TJsonArray;
  LList: TList<TReportTemplate>;
  LPath: string;
begin
  FLoaded := True;
  SetLength(FTemplates, 0);
  LList := TList<TReportTemplate>.Create;
  try
    { 시스템 카탈로그 }
    LPath := TPath.Combine(TAppInfo.Paths.Resources, 'report-templates.json');
    if TFile.Exists(LPath) then
    begin
      try
        LRoot := TJsonObject.Parse(TFile.ReadAllText(LPath, TEncoding.UTF8))
          as TJsonObject;
      except LRoot := nil; end;
      if LRoot <> nil then
      try
        if LRoot.Contains('templates') then
        begin
          LArr := LRoot.A['templates'];
          for var I := 0 to LArr.Count - 1 do
            LList.Add(ParseTemplate(LArr.O[I]));
        end;
      finally
        LRoot.Free;
      end;
    end;

    { 사용자 카탈로그 — .rpt 우선, .json 은 호환 로드 (옛 파일) }
    var LUDir := UserDir;
    if TDirectory.Exists(LUDir) then
    begin
      var LFiles := TDirectory.GetFiles(LUDir, '*.rpt') +
                    TDirectory.GetFiles(LUDir, '*.json');
      for var LFile in LFiles do
      begin
        try
          LRoot := TJsonObject.Parse(TFile.ReadAllText(LFile, TEncoding.UTF8))
            as TJsonObject;
        except Continue; end;
        try
          var LTpl := ParseTemplate(LRoot);
          LTpl.IsUserDefined := True;
          LTpl.SourceFile := LFile;
          LList.Add(LTpl);
        finally
          LRoot.Free;
        end;
      end;
    end;

    FTemplates := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TReportCatalog.Templates: TArray<TReportTemplate>;
begin
  EnsureLoaded;
  Result := FTemplates;
end;

class function TReportCatalog.MakeId(const AName: string): string;
var
  LCh: Char;
begin
  Result := '';
  for LCh in AName.ToLower do
  begin
    if CharInSet(LCh, ['a'..'z', '0'..'9']) then
      Result := Result + LCh
    else
    if (LCh = '_') or (LCh = '-') then
      Result := Result + '_'
    else
    if Result <> '' then
      Result := Result + '_';
  end;
  while Result.EndsWith('_') do
    Result := Result.Substring(0, Length(Result) - 1);
  if Result = '' then
    Result := 'report_' + FormatDateTime('yyyymmddhhnnss', Now);
end;

function TReportCatalog.FindById(const AId: string): TReportTemplate;
begin
  EnsureLoaded;
  for var T in FTemplates do
    if SameText(T.Id, AId) then
    begin
      Exit(T);
    end;

  Result := Default(TReportTemplate);
end;

function TReportCatalog.SaveUserTemplate(
  const ATpl: TReportTemplate): Boolean;
var
  LRoot, LObj: TJsonObject;
  LArr: TJsonArray;
  LDir, LPath: string;
begin
  Result := False;
  if (ATpl.Id = '') or (ATpl.Name = '') then
  begin
    Exit;
  end;

  LDir := UserDir;
  if not TDirectory.Exists(LDir) then
  begin
    TDirectory.CreateDirectory(LDir);
  end;

  LRoot := TJsonObject.Create;
  try
    LRoot.S['id'] := ATpl.Id;
    LRoot.S['name'] := ATpl.Name;
    LRoot.S['description'] := ATpl.Description;
    LRoot.S['title'] := ATpl.Title;
    { Phase 1: queries[] 가 정식 컨테이너. sql 은 호환 위해 primary 만 남김 }
    var LSavedQueries := ATpl.Queries;
    if Length(LSavedQueries) = 0 then
    begin
      SetLength(LSavedQueries, 1);
      LSavedQueries[0].Id := 'main';
      LSavedQueries[0].Sql := ATpl.SQL;
    end;
    var LQArr := LRoot.A['queries'];
    for var Q in LSavedQueries do
    begin
      var LQObj := LQArr.AddObject;
      LQObj.S['id'] := IfThen(Q.Id <> '', Q.Id, 'main');
      LQObj.S['sql'] := Q.Sql;
    end;
    if ATpl.PrimaryQuery <> '' then
    begin
      LRoot.S['primaryQuery'] := ATpl.PrimaryQuery;
    end;

    { 단일 쿼리는 sql 도 같이 써서 옛 리더 호환 (Phase 2 에서 제거) }
    if Length(LSavedQueries) = 1 then
    begin
      LRoot.S['sql'] := LSavedQueries[0].Sql;
    end;

    LRoot.S['groupBy'] := ATpl.GroupBy;
    LRoot.S['headerHtml'] := ATpl.HeaderHtml;
    LRoot.S['footerHtml'] := ATpl.FooterHtml;
    LRoot.S['groupHeaderHtml'] := ATpl.GroupHeaderHtml;
    LRoot.S['groupFooterHtml'] := ATpl.GroupFooterHtml;
    LRoot.S['summaryHtml'] := ATpl.SummaryHtml;
    LRoot.S['pageHeaderHtml'] := ATpl.PageHeaderHtml;
    LRoot.S['pageFooterHtml'] := ATpl.PageFooterHtml;
    if ATpl.GroupNewPage then
    begin
      LRoot.B['groupNewPage'] := True;
    end;

    if ATpl.MasterDetail then
    begin
      LRoot.B['masterDetail'] := True;
    end;

    if ATpl.MasterDetailDetailQid <> '' then
      LRoot.S['masterDetailDetailQid'] := ATpl.MasterDetailDetailQid;
    if ATpl.MasterBlockHtml <> '' then
      LRoot.S['masterBlockHtml'] := ATpl.MasterBlockHtml;
    LRoot.S['style'] := ATpl.Style;
    if ATpl.PaperSize <> '' then
    begin
      LRoot.S['paperSize'] := ATpl.PaperSize;
    end;

    if ATpl.Orientation <> '' then
    begin
      LRoot.S['orientation'] := ATpl.Orientation;
    end;

    if (ATpl.SourceDbPath <> '') or (ATpl.SourceDbDialect <> '') then
    begin
      var LDb := LRoot.O['sourceDb'];
      LDb.S['dialect']     := ATpl.SourceDbDialect;
      LDb.S['filePath']    := ATpl.SourceDbPath;
      LDb.S['displayName'] := ATpl.SourceDbName;
    end;

    if Length(ATpl.Parameters) > 0 then
    begin
      LArr := LRoot.A['parameters'];
      for var P in ATpl.Parameters do
      begin
        LObj := LArr.AddObject;
        LObj.S['name'] := P.Name;
        LObj.S['caption'] := P.Caption;
        LObj.S['kind'] := P.Kind;
        if P.DefaultValue <> '' then
        begin
          LObj.S['default'] := P.DefaultValue;
        end;

        if Length(P.Options) > 0 then
        begin
          var LOA := LObj.A['options'];
          for var O in P.Options do
          begin
            LOA.Add(O);
          end;

        end;
      end;
    end;
    if Length(ATpl.Fields) > 0 then
    begin
      LArr := LRoot.A['fields'];
      for var F in ATpl.Fields do
      begin
        LObj := LArr.AddObject;
        LObj.S['name'] := F.Name;
        if F.Caption <> '' then
        begin
          LObj.S['caption'] := F.Caption;
        end;

        if F.Width <> '' then
        begin
          LObj.S['width'] := F.Width;
        end;

        if F.Align <> '' then
        begin
          LObj.S['align'] := F.Align;
        end;

        if F.Format <> '' then
        begin
          LObj.S['format'] := F.Format;
        end;

        if F.Footer <> '' then
        begin
          LObj.S['footer'] := F.Footer;
        end;

        if F.IsExpression then
        begin
          LObj.B['expression'] := True;
        end;

      end;
    end;

    LPath := TPath.Combine(LDir, ATpl.Id + '.rpt');
    TFile.WriteAllText(LPath, LRoot.ToJSON(False), TEncoding.UTF8);
    Result := True;
  finally
    LRoot.Free;
  end;
end;

function TReportCatalog.DeleteUserTemplate(const AId: string): Boolean;
begin
  Result := False;
  EnsureLoaded;
  for var T in FTemplates do
  begin
    if SameText(T.Id, AId) and T.IsUserDefined and (T.SourceFile <> '') then
    begin
      try
        TFile.Delete(T.SourceFile);
        Result := True;
        Reload;
      except
        on E: Exception do
        begin
          { 주의: 삭제 실패는 Result=False 로만 드러나 "지워진 것처럼" 보이기 쉽다. }
          TLog.Instance.Error(Format('사용자 템플릿 삭제 실패: %s (%s: %s)',
            [T.SourceFile, E.ClassName, E.Message]), 'Excel');
        end;
      end;

      Exit;
    end;
  end;
end;

{$ENDREGION}

end.
