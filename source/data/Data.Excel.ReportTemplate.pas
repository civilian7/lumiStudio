/// <summary>
///   Report Designer — 보고서 템플릿 자료구조 + JSON 파서.
///   HTML 기반 경량 보고서. 시드 카탈로그 + 사용자 정의 통합 로드.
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
  ///   보고서 쿼리 정의. Phase 1 — 단일/다중 통합 컨테이너.
  ///   일반 보고서는 queries[0] 만 사용. Phase 2 에서 마스터-디테일/대시보드 확장 예정.
  /// </summary>
  TReportQuery = record
    Id: string;            // 기본 'main'. 다중 쿼리 시 토큰 네임스페이스 ({FIELD.id.col})
    Sql: string;
  end;

  /// <summary>결과 표의 컬럼 하나 — 이름·라벨·정렬·서식·푸터 집계.</summary>
  TReportField = record
    Name: string;          // 컬럼 이름 또는 표현식
    Caption: string;       // 표시 라벨 (헤더)
    Width: string;         // '20%' / '120px' / 빈값=auto
    Align: string;         // 'left' / 'center' / 'right'
    Format: string;         // 'integer' / 'currency' / 'date' / 'percent'
    IsExpression: Boolean;  // SUM/AVG/COUNT 표현식
    Footer: string;        // ''(없음) / 'sum' / 'avg' / 'count' / 'min' / 'max' — 컬럼 푸터 집계
  end;

  /// <summary>보고서 매개변수 하나 — 실행 전에 사용자가 채운다.</summary>
  TReportParameter = record
    Name: string;
    Caption: string;
    Kind: string;           // 'text' / 'date' / 'number' / 'select'
    DefaultValue: string;
    Options: TArray<string>;
  end;

  /// <summary>
  ///   차트 정의 — Chart.js 4.x 호환. 본문 텍스트 영역에 canvas 임베드.
  /// </summary>
  TReportChart = record
    Id: string;             // canvas id (HTML 고유)
    QueryId: string;        // 데이터 소스 쿼리 id (빈값=primary)
    Kind: string;           // 'bar' / 'line' / 'pie' / 'doughnut' / 'area' / 'scatter'
    Title: string;
    LabelsCol: string;      // x축 / 레이블에 사용할 컬럼명
    SeriesCols: TArray<string>; // y축 / 데이터셋 컬럼들
    HeightPx: Integer;      // 0=기본 320
    Position: string;       // 'header' / 'top' / 'bottom' / 'footer' (기본 'top')
    Palette: string;        // 'default' / 'pastel' / 'monochrome' / 'corporate' / 'vivid'
    // 외관 옵션 — Chart.js options 매핑
    ShowLegend: Boolean;       // 범례 표시 (기본 True)
    LegendPosition: string;    // 'top' / 'bottom' / 'left' / 'right' (기본 'top')
    ShowDataLabels: Boolean;   // 데이터 라벨 (각 점 위에 값 표시)
    ShowGrid: Boolean;         // 격자선 (기본 True, pie/doughnut 무시)
    ShowTooltip: Boolean;      // 툴팁 (기본 True)
    // 시리즈별 색상 — 빈 배열이면 Palette 사용. hex 형식 (#rrggbb).
    // 시리즈가 더 많으면 modulo 순환.
    SeriesColors: TArray<string>;
    // 회귀선 — 산점도/선 차트에서 최소제곱 회귀선 추가 표시 (기본 False)
    ShowRegression: Boolean;
    // 축 제목 — 빈 문자열이면 미표시. pie/doughnut 무시.
    XAxisLabel: string;
    YAxisLabel: string;
    // 숫자 포맷 — 축 tick / 데이터 라벨 / 툴팁 값에 적용.
    // '' (기본 — 그대로) / 'comma' (1,234,567) / 'short' (1.2K, 3.4M, 5.6B)
    // / 'percent' (12%) / 'currency' (₩1,234)
    NumberFormat: string;
    // 데이터 정렬 / 제한 — 첫 시리즈 기준.
    // SortBy: '' / 'value-desc' / 'value-asc' / 'label-asc' / 'label-desc'
    // TopN: 0=전체, 양수=상위 N행만 표시 (정렬 적용 후)
    SortBy: string;
    TopN: Integer;
    // 누적 — bar/area 에서 시리즈를 위로 쌓아 합계 표시 (기본 False).
    // line/scatter/pie/doughnut 무시.
    Stacked: Boolean;
    // Y축 범위 고정 — 빈 문자열이면 auto. 숫자 문자열로 보관 ('0', '100', '-50.5')
    YAxisMin: string;
    YAxisMax: string;
    // NULL 값 처리 — 'skip'(라인 끊김) / 'zero'(0 으로 대체) / 'interp'(전후 평균)
    // 빈 문자열은 'zero' 와 동일 (기존 동작 유지)
    NullPolicy: string;
  end;

  /// <summary>보고서 템플릿 하나의 정의 — 쿼리·컬럼·매개변수 등.</summary>
  TReportTemplate = record
    Id: string;
    Name: string;
    Description: string;
    Title: string;
    SQL: string;           // primary 쿼리 SQL (queries[0] 와 동기화 — 호환용 alias)
    Queries: TArray<TReportQuery>;  // Phase 1 — 항상 1개 이상. 단일 쿼리도 여기에 담김
    PrimaryQuery: string;  // 기본 쿼리 id (빈값 → queries[0])
    Parameters: TArray<TReportParameter>;
    GroupBy: string;
    Fields: TArray<TReportField>;
    HeaderHtml: string;       // 보고서 헤더 (문서 최상단, 1회)
    FooterHtml: string;       // 보고서 푸터 (문서 최하단, 1회)
    GroupHeaderHtml: string;
    GroupFooterHtml: string;
    SummaryHtml: string;
    PageHeaderHtml: string;   // 페이지 헤더 (인쇄/PDF 의 모든 페이지 반복)
    PageFooterHtml: string;   // 페이지 푸터 (인쇄/PDF 의 모든 페이지 반복)
    GroupNewPage: Boolean;    // 그룹마다 새 페이지 (문서형 모드 — 견적서/거래명세표 등)
    { 마스터-디테일 (Phase 3) — primary=master, 다른 쿼리=detail.
      detail SQL 안의 :M.col 토큰이 master 행의 컬럼값으로 바인딩되어 master 행마다 재실행됨. }
    MasterDetail: Boolean;        // MD 모드 활성
    MasterDetailDetailQid: string; // detail 쿼리 id (보조 쿼리 중 하나의 id)
    MasterBlockHtml: string;      // 각 master 행마다 detail 표 위에 표시될 HTML
    Style: string;
    IsUserDefined: Boolean;
    SourceFile: string;
    // 양식이 만들어진 DB 정보 (저장 시 자동 박제)
    SourceDbDialect: string;
    SourceDbPath: string;
    SourceDbName: string;
    // 출력 용지 — 미리보기 / PDF / 인쇄 모두 동일 적용
    PaperSize: string;     // 'A4' / 'Letter' / 'A3' / 'Legal' (기본 A4)
    Orientation: string;   // 'portrait' / 'landscape' (기본 portrait)
    // 차트 — 본문 텍스트 영역에 canvas 로 임베드 (Chart.js 4.x)
    Charts: TArray<TReportChart>;
    // PDF 한글 폰트 — True 시 @font-face 로 한글 폰트 명시. 시스템 폰트 (Malgun Gothic /
    // Nanum Gothic / Noto Sans KR) 를 폴백 체인으로 지정.
    EmbedKoreanFont: Boolean;
    // 사용자 지정 한글 폰트 URL (선택). 빈 문자열이면 시스템 폰트만 사용.
    // 가능한 형식:
    //   1. https://fonts.googleapis.com/css2?family=Noto+Sans+KR&display=swap (Google Fonts CSS)
    //   2. data:font/woff2;base64,... (인라인 base64 — 다른 OS 사용자 PDF 배포 시 권장)
    //   3. file:///C:/path/to/NanumGothic.woff2 (로컬 폰트 파일)
    // EmbedKoreanFont 가 True 이고 이 URL 이 지정된 경우 @font-face / @import 로 사용.
    KoreanFontUrl: string;
    // PDF / HTML 메타데이터 — <meta name="..."> 태그로 출력. 일부 PDF 뷰어는 속성으로 표시.
    Author: string;
    Keywords: string;
    Subject: string;
  end;

  /// <summary>보고서 템플릿 카탈로그. 파일에서 읽어 보관하고 사용자 템플릿 저장·삭제를 맡는다.</summary>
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
    /// <summary>프로세스 전체에서 쓰는 카탈로그 하나. 클래스 생성자에서 만든다.</summary>
    class property Instance: TReportCatalog read FInstance;
    /// <summary>
    ///   이름 → 파일명에 사용 가능한 ASCII id (소문자 + 영숫자 + _ ).
    ///   한글/공백/특수문자는 _ 로 치환. 빈 결과면 'report' + 타임스탬프.
    /// </summary>
    class function MakeId(const AName: string): string; static;
    /// <summary>아직 읽지 않았으면 템플릿을 읽는다.</summary>
    procedure EnsureLoaded;
    /// <summary>캐시를 버리고 템플릿을 디스크에서 다시 읽는다.</summary>
    procedure Reload;
    /// <summary>전체 템플릿 목록. 처음 부르면 읽는다.</summary>
    function Templates: TArray<TReportTemplate>;
    /// <summary>Id 가 같은 템플릿을 돌려준다. 대소문자는 무시하며, 없으면 빈 레코드다.</summary>
    function FindById(const AId: string): TReportTemplate;
    /// <summary>사용자 템플릿 폴더 경로(userdata/reports 아래).</summary>
    function UserDir: string;
    /// <summary>사용자 템플릿을 UserDir 아래 파일로 저장한다. Id 나 Name 이 비어 있으면 False 다.</summary>
    function SaveUserTemplate(const ATpl: TReportTemplate): Boolean;
    /// <summary>사용자 정의 템플릿의 파일을 지운다. 대상이 없거나 지우지 못하면 False 다.</summary>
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
