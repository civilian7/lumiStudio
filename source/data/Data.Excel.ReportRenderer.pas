/// <summary>
///   Report Renderer — report template + data -> HTML output.
///   Parameter substitution + field formatting + automatic GROUP BY handling. Charts are added in Phase 3.
/// </summary>
unit Data.Excel.ReportRenderer;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.Sql.Provider,
  Data.Sql.QueryResult,
  Data.Excel.ReportTemplate;
{$ENDREGION}

type
  /// <summary>Holds the result snapshot of one query. Used for .rpx packaging and frozen re-rendering.</summary>
  TReportQuerySnapshot = record
    Id: string;
    Columns: TArray<string>;
    Rows: TArray<TArray<string>>;
  end;

  /// <summary>Holds the render result. Carries Html and the primary query's Columns, Rows and AllResults.</summary>
  TReportResult = record
    Success: Boolean;
    Error: string;
    Html: string;
    RowCount: Integer;
    Title: string;
    Columns: TArray<string>;            // primary query (compatibility)
    Rows: TArray<TArray<string>>;       // primary query (compatibility)
    AllResults: TArray<TReportQuerySnapshot>;  // primary + secondary — for .rpx packaging
  end;

  /// <summary>Static entry point that renders a report template and data to HTML.</summary>
  TReportRenderer = class
  private
    class function FormatValue(const AValue, AFormat: string): string; static;
    class function ResolveParams(const ASource: string; const AParams: TDictionary<string, string>): string; static;
    class function HtmlEscape(const S: string): string; static;
    class function SubstituteFieldValue(const ATemplate: string; const AColNames: TArray<string>; const ARow: TArray<string>; const AFields: TArray<TReportField>): string; static;
    class function ComputeAggregate(const AKind, AColName: string; const AColNames: TArray<string>; const ARows: TList<TArray<string>>; const AFields: TArray<TReportField>): string; static;
    class function FindColIndex(const AColName: string; const AColNames: TArray<string>): Integer; static;
    class function GetFieldFormat(const AColName: string; const AFields: TArray<TReportField>): string; static;
    class function BuildDefaultStyle: string; static; class function PageCss(const APaperSize, AOrientation: string): string; static;
  public
    /// <summary>
    ///   SQL execution + template rendering.
    /// </summary>
    class function Render(AProvider: IDatabaseProvider; const ATemplate: TReportTemplate; const AParamValues: TDictionary<string, string>): TReportResult; static;
    /// <summary>
    ///   Renders from snapshot data (no SQL execution). Used to re-render when .rpx parameters change.
    /// </summary>
    class function RenderFrozen(const ATemplate: TReportTemplate; const AAllResults: TArray<TReportQuerySnapshot>; const AParamValues: TDictionary<string, string>): TReportResult; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.RegularExpressions,
  System.StrUtils,
  System.Math,
  System.Generics.Defaults,
  System.Json,
  System.Log;
{$ENDREGION}

type
  // Render 와 RenderFrozen 사이의 공유 형식 — 메모리 관리는 호출측 담당
  TAuxResultRec = record
    Id: string;
    Cols: TArray<string>;
    Rows: TList<TArray<string>>;
  end;

  // 마스터-디테일: master 행마다 미리 실행해둔 detail 결과 (호출측 메모리 소유)
  TMasterDetailEntry = record
    DetailRows: TList<TArray<string>>;
  end;

{$REGION 'TReportRenderer'}
class function TReportRenderer.HtmlEscape(const S: string): string;
begin
  Result := S
    .Replace('&', '&amp;', [rfReplaceAll])
    .Replace('<', '&lt;',  [rfReplaceAll])
    .Replace('>', '&gt;',  [rfReplaceAll])
    .Replace('"', '&quot;',[rfReplaceAll]);
end;

class function TReportRenderer.FormatValue(const AValue,
  AFormat: string): string;
var
  LNum: Double;
  LDate: TDateTime;
begin
  Result := AValue;
  if AValue = '' then
  begin
    Exit('');
  end;

  if AFormat = '' then
  begin
    Exit;
  end;

  // 표준 토큰
  if SameText(AFormat, 'integer') or SameText(AFormat, 'currency') then
  begin
    if TryStrToFloat(AValue, LNum) then
      Result := FormatFloat('#,##0', LNum);
  end
  else
  if SameText(AFormat, 'decimal1') then
  begin
    if TryStrToFloat(AValue, LNum) then
      Result := FormatFloat('#,##0.0', LNum);
  end
  else
  if SameText(AFormat, 'decimal') or SameText(AFormat, 'decimal2') then
  begin
    if TryStrToFloat(AValue, LNum) then
      Result := FormatFloat('#,##0.00', LNum);
  end
  else
  if SameText(AFormat, 'decimal3') then
  begin
    if TryStrToFloat(AValue, LNum) then
      Result := FormatFloat('#,##0.000', LNum);
  end
  else
  if SameText(AFormat, 'percent') then
  begin
    if TryStrToFloat(AValue, LNum) then
      Result := FormatFloat('0.0', LNum * 100) + '%';
  end
  else
  if SameText(AFormat, 'date') then
  begin
    if TryStrToDateTime(AValue, LDate) then
      Result := FormatDateTime('yyyy-mm-dd', LDate);
  end
  else
  if SameText(AFormat, 'datetime') then
  begin
    if TryStrToDateTime(AValue, LDate) then
      Result := FormatDateTime('yyyy-mm-dd hh:nn', LDate);
  end
  // 사용자 정의 — '#,##0.0' '0.00' 'yyyy-mm-dd' 같은 직접 형식 그대로 사용
  else
  begin
    try
      if (Pos('mm', AFormat) > 0) or (Pos('yy', AFormat) > 0) or
         (Pos('dd', AFormat) > 0) or (Pos('hh', AFormat) > 0) then
      begin
        if TryStrToDateTime(AValue, LDate) then
          Result := FormatDateTime(AFormat, LDate);
      end
      else
      if TryStrToFloat(AValue, LNum) then
        Result := FormatFloat(AFormat, LNum);
    except
      // 형식 오류 시 원본 유지
    end;
  end;
end;

class function TReportRenderer.ResolveParams(const ASource: string;
  const AParams: TDictionary<string, string>): string;
var
  LMatches: TMatchCollection;
  LRe: TRegEx;
  LKey, LVal: string;
begin
  Result := ASource;
  LRe := TRegEx.Create('\{PARAM\.([a-zA-Z_][a-zA-Z0-9_]*)\}');
  LMatches := LRe.Matches(Result);
  for var I := LMatches.Count - 1 downto 0 do
  begin
    LKey := LMatches[I].Groups[1].Value;
    if AParams.TryGetValue(LKey, LVal) then
      Result := Result.Replace('{PARAM.' + LKey + '}', LVal, [rfReplaceAll]);
  end;
end;

class function TReportRenderer.FindColIndex(const AColName: string;
  const AColNames: TArray<string>): Integer;
begin
  for var I := 0 to High(AColNames) do
    if SameText(AColNames[I], AColName) then
    begin
      Exit(I);
    end;

  Result := -1;
end;

class function TReportRenderer.GetFieldFormat(const AColName: string;
  const AFields: TArray<TReportField>): string;
begin
  for var F in AFields do
    if SameText(F.Name, AColName) then
    begin
      Exit(F.Format);
    end;

  Result := '';
end;

class function TReportRenderer.SubstituteFieldValue(
  const ATemplate: string; const AColNames: TArray<string>;
  const ARow: TArray<string>;
  const AFields: TArray<TReportField>): string;
var
  LRe: TRegEx;
  LMatches: TMatchCollection;
begin
  Result := ATemplate;
  LRe := TRegEx.Create('\{FIELD\.([a-zA-Z_][a-zA-Z0-9_]*)\}');
  LMatches := LRe.Matches(Result);
  for var I := LMatches.Count - 1 downto 0 do
  begin
    var LKey := LMatches[I].Groups[1].Value;
    var LIdx := FindColIndex(LKey, AColNames);
    if (LIdx >= 0) and (LIdx < Length(ARow)) then
      Result := Result.Replace('{FIELD.' + LKey + '}',
        FormatValue(ARow[LIdx], GetFieldFormat(LKey, AFields)), [rfReplaceAll]);
  end;
end;

class function TReportRenderer.ComputeAggregate(const AKind, AColName: string;
  const AColNames: TArray<string>;
  const ARows: TList<TArray<string>>;
  const AFields: TArray<TReportField>): string;
var
  LIdx: Integer;
  LSum, LMinV, LMaxV, LNum: Double;
  LCount: Integer;
  LFormat: string;
begin
  Result := '';
  LIdx := FindColIndex(AColName, AColNames);
  if LIdx < 0 then
  begin
    Exit;
  end;

  LSum := 0; LCount := 0; LMinV := MaxDouble; LMaxV := -MaxDouble;
  for var R in ARows do
  begin
    if (LIdx >= Length(R)) or (R[LIdx] = '') then
    begin
      Continue;
    end;

    if not TryStrToFloat(R[LIdx], LNum) then
    begin
      Continue;
    end;

    LSum := LSum + LNum;
    Inc(LCount);
    if LNum < LMinV then
    begin
      LMinV := LNum;
    end;

    if LNum > LMaxV then
    begin
      LMaxV := LNum;
    end;

  end;
  LFormat := GetFieldFormat(AColName, AFields);
  if LFormat = '' then
  begin
    LFormat := 'currency';
  end;

  if SameText(AKind, 'SUM') then Result := FormatValue(FloatToStr(LSum), LFormat)
  else if SameText(AKind, 'AVG') and (LCount > 0) then Result := FormatValue(FloatToStr(LSum/LCount), LFormat)
  else if SameText(AKind, 'COUNT') then Result := IntToStr(LCount)
  else if SameText(AKind, 'MIN') and (LCount > 0) then Result := FormatValue(FloatToStr(LMinV), LFormat)
  else if SameText(AKind, 'MAX') and (LCount > 0) then Result := FormatValue(FloatToStr(LMaxV), LFormat);
end;

class function TReportRenderer.PageCss(const APaperSize, AOrientation: string): string;
var
  LWidthMm, LHeightMm: Integer;
  LSize, LOrient: string;
begin
  LSize := APaperSize;
  if LSize = '' then
  begin
    LSize := 'A4';
  end;

  LOrient := AOrientation;
  if LOrient = '' then
  begin
    LOrient := 'portrait';
  end;

  // mm 단위 (CSS @page 와 .page wrapper 양쪽에 사용)
  if SameText(LSize, 'A4') then begin LWidthMm := 210; LHeightMm := 297; end
  else if SameText(LSize, 'A3') then begin LWidthMm := 297; LHeightMm := 420; end
  else if SameText(LSize, 'A5') then begin LWidthMm := 148; LHeightMm := 210; end
  else if SameText(LSize, 'Letter') then begin LWidthMm := 216; LHeightMm := 279; end
  else if SameText(LSize, 'Legal') then begin LWidthMm := 216; LHeightMm := 356; end
  else begin LWidthMm := 210; LHeightMm := 297; end;

  if SameText(LOrient, 'landscape') then
  begin
    var LTmp := LWidthMm;
    LWidthMm := LHeightMm;
    LHeightMm := LTmp;
  end;

  Result :=
    // 인쇄/PDF 페이지 정의
    Format('@page { size: %s %s; margin: 18mm 18mm 18mm 18mm; }',
      [LSize, LOrient]) + sLineBreak +

    // 화면 미리보기 — 페이지마다 실제 .page div (서버측 분할)
    // min-height 로 빈 페이지도 A4 크기 유지, 콘텐츠가 살짝 넘치면 자연스럽게 늘어남(잘림 방지)
    Format('.page { width: %dmm; min-height: %dmm; padding: 18mm; ' +
           'box-sizing: border-box; margin: 12px auto; ' +
           'color: #222; background: white; ' +
           'box-shadow: 0 0 8px rgba(0,0,0,0.18); ' +
           'position: relative; overflow: visible; ' +
           'display: flex; flex-direction: column; }',
           [LWidthMm, LHeightMm]) + sLineBreak +
    '.page-body { flex: 1; min-height: 0; overflow: visible; }' + sLineBreak +
    // 워드 풍 뷰 — 회색 배경 + 가운데 흰 페이지(들) 세로 나열
    'body { background: #9aa0a6; margin: 0; padding: 18px 0; }' + sLineBreak +

    // 페이지 헤더/푸터 (모든 페이지 반복) — Chromium 인쇄 시 position:fixed 가 페이지마다 반복
    '.page-header, .page-footer {' + sLineBreak +
    '  font-size: 9pt; color: #666; }' + sLineBreak +
    '.page-header { padding-bottom: 6px; border-bottom: 1px solid #ddd; ' +
                   'margin-bottom: 10px; }' + sLineBreak +
    '.page-footer { padding-top: 6px; border-top: 1px solid #ddd; ' +
                   'margin-top: 10px; }' + sLineBreak +

    // 페이지 번호는 서버측에서 직접 채움 ({PAGE}, {PAGES} 토큰)

    // 인쇄/PDF — 각 .page 가 한 장의 용지가 되도록 강제 분할
    '@media print {' + sLineBreak +
    '  body { background: white; margin: 0; padding: 0; }' + sLineBreak +
    '  .page { width: auto; height: auto; padding: 0; ' +
            'margin: 0; box-shadow: none; page-break-after: always; ' +
            'overflow: visible; }' + sLineBreak +
    '  .page:last-child { page-break-after: auto; }' + sLineBreak +
    '  .page-body { overflow: visible; }' + sLineBreak +
    '}';
end;

class function TReportRenderer.BuildDefaultStyle: string;
begin
  Result :=
    '.page{font-family:''맑은 고딕'',Malgun Gothic,Arial,sans-serif;font-size:11pt}' +
    'h1{font-size:18pt;font-weight:bold;margin-bottom:6px;border-bottom:2px solid #333;padding-bottom:6px}' +
    '.meta{color:#666;font-size:10pt;margin-bottom:14px}' +
    'table{width:100%;border-collapse:collapse;margin-top:8px}' +
    'th{background:#f2f2f2;border-bottom:1px solid #888;padding:6px 8px;font-weight:bold;text-align:left;font-size:10pt}' +
    'td{border-bottom:1px solid #ddd;padding:5px 8px;font-size:10pt}' +
    'tr:nth-child(even) td{background:#fafafa}' +
    '.align-right{text-align:right}' +
    '.align-center{text-align:center}' +
    '.summary{margin-top:14px;padding:10px;background:#f8f8f8;border-left:3px solid #333;font-weight:bold}' +
    'tr.grp-hdr td{background:#e8eef5;font-weight:bold;padding:8px;border-top:2px solid #333}' +
    'tr.col-footer td{background:#f0f0f0;font-weight:bold;border-top:2px solid #333;border-bottom:2px solid #333;padding:6px 8px}' +
    // 마스터-디테일 — detail 표 스타일 (master 블록 아래에 위치)
    'table.md-detail{margin-top:10px;border-top:2px solid #333}' +
    'table.md-detail th{background:#eef2f7;font-size:10pt}' +
    'table.md-detail td{font-size:10pt}' +
    'table.md-detail tfoot td{font-weight:bold;background:#f8f8f8;border-top:2px solid #333}' +
    // 문서형 — 그룹 끝에 page-break (인쇄/PDF). 화면에서는 큰 여백 + 점선
    'tr.grp-end td{padding:0;border:0}' +
    '@media screen { tr.grp-end td{height:24px;border-top:1px dashed #999} }' +
    '@media print { tr.grp-end{page-break-after:always} }' +
    '';
end;

// BuildHtml — 데이터가 모두 로드된 후 실제 HTML 빌드. Render/RenderFrozen 공용.
// ARows 는 GroupBy 정렬로 변경됨 (호출측 합의). 메모리는 호출측 소유.
function BuildHtml(
  const ATemplate: TReportTemplate;
  const AParamValues: TDictionary<string, string>;
  const APrimaryQid: string;
  const ACols: TArray<string>;
  ARows: TList<TArray<string>>;
  const AAuxResults: TArray<TAuxResultRec>;
  const AMdDetailCols: TArray<string> = nil;
  const AMdEntries: TArray<TMasterDetailEntry> = nil): string;
var
  LSB: TStringBuilder;
  LToday, LTime, LDateTime: string;
  LRowCount: Integer;
  LFields: TArray<TReportField>;
  LFieldCount: Integer;
  LRowsPerPage, LFirstPageRows: Integer;
  LRowsOnPage, LCapacity, LPageIndex: Integer;
  LPageOpen: Boolean;

  function FindAuxByQid(const AQid: string;
    out AAuxCols: TArray<string>; out AAuxRows: TList<TArray<string>>): Boolean;
  begin
    Result := False;
    if AQid = '' then
    begin
      Exit;
    end;

    for var A in AAuxResults do
      if SameText(A.Id, AQid) then
      begin
        AAuxCols := A.Cols;
        AAuxRows := A.Rows;
        Exit(True);
      end;
  end;

  function ResolveAll(const S: string; const ARow: TArray<string>;
    AGroupRows: TList<TArray<string>>; const AGroupValue: string): string;
  var
    LRe: TRegEx;
    LMatches: TMatchCollection;
  begin
    Result := S;
    if Result = '' then
    begin
      Exit;
    end;

    Result := Result.Replace('{TITLE}', ATemplate.Title, [rfReplaceAll]);
    Result := Result.Replace('{DATE}', LToday, [rfReplaceAll]);
    Result := Result.Replace('{TIME}', LTime, [rfReplaceAll]);
    Result := Result.Replace('{DATETIME}', LDateTime, [rfReplaceAll]);
    Result := Result.Replace('{ROWCOUNT}', IntToStr(LRowCount), [rfReplaceAll]);
    Result := Result.Replace('{GROUP}', AGroupValue, [rfReplaceAll]);
    // 보조 쿼리 ROWCOUNT — {ROWCOUNT@qid}
    LRe := TRegEx.Create('\{ROWCOUNT@([a-zA-Z_][a-zA-Z0-9_]*)\}');
    LMatches := LRe.Matches(Result);
    for var I := LMatches.Count - 1 downto 0 do
    begin
      var LQid := LMatches[I].Groups[1].Value;
      var LAuxCols: TArray<string>; var LAuxRows: TList<TArray<string>>;
      if FindAuxByQid(LQid, LAuxCols, LAuxRows) then
        Result := Result.Replace(LMatches[I].Value, IntToStr(LAuxRows.Count),
          [rfReplaceAll])
      else
        Result := Result.Replace(LMatches[I].Value, '0', [rfReplaceAll]);
    end;
    // 페이지 번호 — 현재(LPageIndex+1)는 즉시, 총 페이지는 마커
    Result := Result.Replace('{PAGE}', IntToStr(LPageIndex + 1), [rfReplaceAll]);
    Result := Result.Replace('{PAGES}', '__SC_TOTAL_PAGES__', [rfReplaceAll]);
    Result := TReportRenderer.ResolveParams(Result, AParamValues);
    Result := TReportRenderer.SubstituteFieldValue(Result, ACols, ARow,
      ATemplate.Fields);
    // 그룹 집계
    if AGroupRows <> nil then
    begin
      LRe := TRegEx.Create('\{GROUP_(SUM|AVG|COUNT|MIN|MAX)\.([a-zA-Z_][a-zA-Z0-9_]*)\}');
      LMatches := LRe.Matches(Result);
      for var I := LMatches.Count - 1 downto 0 do
      begin
        var LKind := LMatches[I].Groups[1].Value;
        var LCol := LMatches[I].Groups[2].Value;
        Result := Result.Replace(LMatches[I].Value,
          TReportRenderer.ComputeAggregate(LKind, LCol, ACols, AGroupRows,
            ATemplate.Fields), [rfReplaceAll]);
      end;
    end;
    // 보조 쿼리 집계 — {KIND@qid.col}
    LRe := TRegEx.Create('\{(SUM|AVG|COUNT|MIN|MAX)@([a-zA-Z_][a-zA-Z0-9_]*)\.([a-zA-Z_][a-zA-Z0-9_]*)\}');
    LMatches := LRe.Matches(Result);
    for var I := LMatches.Count - 1 downto 0 do
    begin
      var LKind := LMatches[I].Groups[1].Value;
      var LQid  := LMatches[I].Groups[2].Value;
      var LCol  := LMatches[I].Groups[3].Value;
      var LAuxCols: TArray<string>; var LAuxRows: TList<TArray<string>>;
      var LVal := '';
      if FindAuxByQid(LQid, LAuxCols, LAuxRows) then
        LVal := TReportRenderer.ComputeAggregate(LKind, LCol, LAuxCols,
          LAuxRows, ATemplate.Fields);
      Result := Result.Replace(LMatches[I].Value, LVal, [rfReplaceAll]);
    end;
    // 보조 쿼리 필드 — {FIELD@qid.col}
    LRe := TRegEx.Create('\{FIELD@([a-zA-Z_][a-zA-Z0-9_]*)\.([a-zA-Z_][a-zA-Z0-9_]*)\}');
    LMatches := LRe.Matches(Result);
    for var I := LMatches.Count - 1 downto 0 do
    begin
      var LQid := LMatches[I].Groups[1].Value;
      var LCol := LMatches[I].Groups[2].Value;
      var LAuxCols: TArray<string>; var LAuxRows: TList<TArray<string>>;
      var LVal := '';
      if FindAuxByQid(LQid, LAuxCols, LAuxRows) and (LAuxRows.Count > 0) then
      begin
        var LIdx := TReportRenderer.FindColIndex(LCol, LAuxCols);
        if (LIdx >= 0) and (LIdx < Length(LAuxRows[0])) then
          LVal := LAuxRows[0][LIdx];
      end;
      Result := Result.Replace(LMatches[I].Value,
        TReportRenderer.HtmlEscape(LVal), [rfReplaceAll]);
    end;
    // 전체 집계 — {SUM.col} / {AVG.col} / {COUNT.col} / {MIN.col} / {MAX.col}
    LRe := TRegEx.Create('\{(SUM|AVG|COUNT|MIN|MAX)\.([a-zA-Z_][a-zA-Z0-9_]*)\}');
    LMatches := LRe.Matches(Result);
    for var I := LMatches.Count - 1 downto 0 do
    begin
      var LKind := LMatches[I].Groups[1].Value;
      var LCol := LMatches[I].Groups[2].Value;
      Result := Result.Replace(LMatches[I].Value,
        TReportRenderer.ComputeAggregate(LKind, LCol, ACols, ARows,
          ATemplate.Fields), [rfReplaceAll]);
    end;
  end;

  procedure RenderRow(const R: TArray<string>; const AFields: TArray<TReportField>);
  begin
    LSB.Append('<tr>');
    for var F in AFields do
    begin
      var LIdx := TReportRenderer.FindColIndex(F.Name, ACols);
      var LVal := '';
      if (LIdx >= 0) and (LIdx < Length(R)) then
        LVal := TReportRenderer.FormatValue(R[LIdx], F.Format);
      var LCls := '';
      if F.Align = 'right' then LCls := ' class="align-right"'
      else if F.Align = 'center' then LCls := ' class="align-center"';
      LSB.AppendFormat('<td%s>%s</td>',
        [LCls, TReportRenderer.HtmlEscape(LVal)]);
    end;
    LSB.Append('</tr>');
  end;

  { 차트 emit 헬퍼 — 지정된 position 의 차트만 출력. 빈 position 은 'top' 으로 간주. }
  procedure EmitChartsAt(const APos: string);
  begin
    if Length(ATemplate.Charts) = 0 then
    begin
      Exit;
    end;

    for var LCh in ATemplate.Charts do
    begin
      var LChPos := LCh.Position;
      if LChPos = '' then
      begin
        LChPos := 'top';
      end;

      if LChPos <> APos then
      begin
        Continue;
      end;

      LSB.AppendFormat(
        '<div class="report-chart report-chart-%s"><canvas id="%s" height="%d" '
        + 'data-chart-kind="%s" data-chart-title="%s" '
        + 'data-chart-labels-col="%s" data-chart-series-cols="%s" '
        + 'data-chart-query-id="%s" data-chart-palette="%s" '
        + 'data-chart-show-legend="%d" data-chart-legend-position="%s" '
        + 'data-chart-show-data-labels="%d" data-chart-show-grid="%d" '
        + 'data-chart-show-tooltip="%d" data-chart-series-colors="%s" '
        + 'data-chart-show-regression="%d" '
        + 'data-chart-x-axis-label="%s" data-chart-y-axis-label="%s" '
        + 'data-chart-number-format="%s" '
        + 'data-chart-sort-by="%s" data-chart-top-n="%d" '
        + 'data-chart-stacked="%d" '
        + 'data-chart-y-axis-min="%s" data-chart-y-axis-max="%s" '
        + 'data-chart-null-policy="%s"></canvas></div>',
        [TReportRenderer.HtmlEscape(LChPos),
         TReportRenderer.HtmlEscape(LCh.Id),
         LCh.HeightPx,
         TReportRenderer.HtmlEscape(LCh.Kind),
         TReportRenderer.HtmlEscape(LCh.Title),
         TReportRenderer.HtmlEscape(LCh.LabelsCol),
         TReportRenderer.HtmlEscape(string.Join(',', LCh.SeriesCols)),
         TReportRenderer.HtmlEscape(LCh.QueryId),
         TReportRenderer.HtmlEscape(LCh.Palette),
         Ord(LCh.ShowLegend),
         TReportRenderer.HtmlEscape(LCh.LegendPosition),
         Ord(LCh.ShowDataLabels),
         Ord(LCh.ShowGrid),
         Ord(LCh.ShowTooltip),
         TReportRenderer.HtmlEscape(string.Join(',', LCh.SeriesColors)),
         Ord(LCh.ShowRegression),
         TReportRenderer.HtmlEscape(LCh.XAxisLabel),
         TReportRenderer.HtmlEscape(LCh.YAxisLabel),
         TReportRenderer.HtmlEscape(LCh.NumberFormat),
         TReportRenderer.HtmlEscape(LCh.SortBy),
         LCh.TopN,
         Ord(LCh.Stacked),
         TReportRenderer.HtmlEscape(LCh.YAxisMin),
         TReportRenderer.HtmlEscape(LCh.YAxisMax),
         TReportRenderer.HtmlEscape(LCh.NullPolicy)]);
    end;
  end;

  procedure StartPage;
  begin
    LSB.Append('<div class="page">');
    if ATemplate.PageHeaderHtml <> '' then
    begin
      LSB.Append('<div class="page-header">');
      LSB.Append(ResolveAll(ATemplate.PageHeaderHtml, nil, nil, ''));
      LSB.Append('</div>');
    end;
    LSB.Append('<div class="page-body">');
    if LPageIndex = 0 then
    begin
      EmitChartsAt('header');
      if ATemplate.HeaderHtml <> '' then
        LSB.Append(ResolveAll(ATemplate.HeaderHtml, nil, nil, ''));
      EmitChartsAt('top');
    end;
    LSB.Append('<table><thead><tr>');
    for var F in LFields do
    begin
      LSB.Append('<th');
      if F.Width <> '' then
      begin
        LSB.AppendFormat(' style="width:%s"', [F.Width]);
      end;

      LSB.Append('>')
        .Append(TReportRenderer.HtmlEscape(IfThen(F.Caption <> '',
          F.Caption, F.Name)))
        .Append('</th>');
    end;
    LSB.Append('</tr></thead><tbody>');
    LPageOpen := True;
    LRowsOnPage := 0;
  end;

  function HasColumnFooters: Boolean;
  begin
    Result := False;
    for var F in LFields do
      if F.Footer <> '' then
      begin
        Exit(True);
      end;

  end;

  procedure EmitColumnFooterRow;
  var
    LVal: string;
  begin
    LSB.Append('<tr class="col-footer">');
    for var F in LFields do
    begin
      LVal := '';
      if F.Footer <> '' then
        LVal := TReportRenderer.ComputeAggregate(F.Footer, F.Name,
          ACols, ARows, LFields);
      var LCls := ' class="align-right"';
      if F.Align = 'left' then LCls := ' class="align-left"'
      else if F.Align = 'center' then LCls := ' class="align-center"';
      LSB.AppendFormat('<td%s>%s</td>',
        [LCls, TReportRenderer.HtmlEscape(LVal)]);
    end;
    LSB.Append('</tr>');
  end;

  procedure EndPage(AIsLast: Boolean);
  begin
    if not LPageOpen then
    begin
      Exit;
    end;

    if AIsLast and HasColumnFooters then
      EmitColumnFooterRow;
    LSB.Append('</tbody></table>');
    if AIsLast then
    begin
      EmitChartsAt('bottom');
      if ATemplate.SummaryHtml <> '' then
        LSB.Append(ResolveAll(ATemplate.SummaryHtml, nil, nil, ''));
      if ATemplate.FooterHtml <> '' then
        LSB.Append(ResolveAll(ATemplate.FooterHtml, nil, nil, ''));
      EmitChartsAt('footer');
    end;
    LSB.Append('</div>');
    if ATemplate.PageFooterHtml <> '' then
    begin
      LSB.Append('<div class="page-footer">');
      LSB.Append(ResolveAll(ATemplate.PageFooterHtml, nil, nil, ''));
      LSB.Append('</div>');
    end;
    LSB.Append('</div>');
    LPageOpen := False;
    Inc(LPageIndex);
    LCapacity := LRowsPerPage;
  end;

  procedure BreakIfFull;
  begin
    if LRowsOnPage >= LCapacity then
    begin
      EndPage(False);
      StartPage;
    end;
  end;

begin
  LRowCount := ARows.Count;
  LToday := FormatDateTime('yyyy-mm-dd', Now);
  LTime := FormatDateTime('hh:nn', Now);
  LDateTime := FormatDateTime('yyyy-mm-dd hh:nn', Now);

  // GroupBy 정렬 (ARows in-place)
  var LGroupIdx := -1;
  if ATemplate.GroupBy <> '' then
  begin
    LGroupIdx := TReportRenderer.FindColIndex(ATemplate.GroupBy, ACols);
    if LGroupIdx >= 0 then
      ARows.Sort(TComparer<TArray<string>>.Construct(
        function(const A, B: TArray<string>): Integer
        var
          LVA: string;
          LVB: string;
        begin
          { ragged row 보호 — LGroupIdx 가 행 길이를 벗어나면 range error.
            누락 셀은 빈 문자열로 취급. }
          if LGroupIdx < Length(A) then
            LVA := A[LGroupIdx]
          else
            LVA := '';

          if LGroupIdx < Length(B) then
            LVB := B[LGroupIdx]
          else
            LVB := '';

          Result := CompareText(LVA, LVB);
        end));
  end;

  LSB := TStringBuilder.Create;
  try
    LFields := ATemplate.Fields;
    if Length(LFields) = 0 then
    begin
      SetLength(LFields, Length(ACols));
      for var I := 0 to High(ACols) do
      begin
        LFields[I].Name := ACols[I];
        LFields[I].Caption := ACols[I];
      end;
    end;
    LFieldCount := Length(LFields);

    LRowsPerPage := 38;
    if SameText(ATemplate.PaperSize, 'A3') then LRowsPerPage := 60
    else if SameText(ATemplate.PaperSize, 'A5') then LRowsPerPage := 20
    else if SameText(ATemplate.PaperSize, 'Legal') then LRowsPerPage := 46
    else if SameText(ATemplate.PaperSize, 'Letter') then LRowsPerPage := 36;
    if SameText(ATemplate.Orientation, 'landscape') then
      LRowsPerPage := Max(10, LRowsPerPage * 2 div 3);
    LFirstPageRows := LRowsPerPage;
    if ATemplate.HeaderHtml <> '' then
    begin
      LFirstPageRows := Max(6, LRowsPerPage - 4);
    end;

    LPageOpen := False;
    LRowsOnPage := 0;
    LPageIndex := 0;
    LCapacity := LFirstPageRows;

    LSB.Append('<!DOCTYPE html><html><head><meta charset="utf-8"><title>');
    LSB.Append(TReportRenderer.HtmlEscape(ATemplate.Title));
    LSB.Append('</title>');
    LSB.Append('<meta name="generator" content="SC Report">');
    if ATemplate.Author <> '' then
      LSB.AppendFormat('<meta name="author" content="%s">',
        [TReportRenderer.HtmlEscape(ATemplate.Author)]);
    if ATemplate.Keywords <> '' then
      LSB.AppendFormat('<meta name="keywords" content="%s">',
        [TReportRenderer.HtmlEscape(ATemplate.Keywords)]);
    if ATemplate.Subject <> '' then
      LSB.AppendFormat('<meta name="subject" content="%s">',
        [TReportRenderer.HtmlEscape(ATemplate.Subject)]);
    LSB.AppendFormat('<meta name="dcterms.created" content="%s">',
      [FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now)]);
    LSB.Append('<style>');
    LSB.Append(TReportRenderer.PageCss(ATemplate.PaperSize, ATemplate.Orientation));
    LSB.Append(TReportRenderer.BuildDefaultStyle);
    { 한글 폰트 임베드 옵션 — 시스템 한글 폰트 폴백 체인. PDF 변환 시 Chrome 이
      이 font-family 우선순위로 글리프 선택. 다른 OS 사용자에게 PDF 배포 시
      base64 임베드 (woff2) 가 추가로 필요하나 현재는 시스템 폰트 의존. }
    if ATemplate.EmbedKoreanFont then
    begin
      { 사용자 지정 URL 이 있으면 @font-face 또는 @import 로 우선 임베드.
        - https://...css 형식 (Google Fonts 등) → @import
        - data:font/...; base64,... 또는 woff2 URL → @font-face }
      if ATemplate.KoreanFontUrl <> '' then
      begin
        var LUrl := ATemplate.KoreanFontUrl;
        if LUrl.ToLower.Contains('.css') or LUrl.ToLower.Contains('googleapis')
        then
          LSB.AppendFormat('@import url(''%s'');', [LUrl])
        else
        begin
          { 주의: 옛 이름(DataChatKorean)도 같은 글꼴로 함께 선언한다 — 사용자가 저장해 둔 서식의
            Style 이 그 이름을 직접 부르고 있을 수 있다. 새 이름은 앱에 묶이지 않은 SCKorean. }
          LSB.AppendFormat(
            '@font-face{font-family:"SCKorean";src:url(''%s'');'
            + 'font-display:swap}', [LUrl]);
          LSB.AppendFormat(
            '@font-face{font-family:"DataChatKorean";src:url(''%s'');'
            + 'font-display:swap}', [LUrl]);
        end;
      end;
      LSB.Append(
        'body,.page,table,th,td{font-family:'
        + IfThen(ATemplate.KoreanFontUrl <> '', '"SCKorean",', '')
        + '''맑은 고딕'',Malgun Gothic,'
        + '''나눔고딕'',Nanum Gothic,''Noto Sans KR'',sans-serif !important}');
    end;
    if ATemplate.Style <> '' then
    begin
      LSB.Append(ATemplate.Style);
    end;

    LSB.Append('</style>');
    { Chart.js 4.x — 차트 정의가 있으면 CDN 또는 로컬 번들 로드 }
    if Length(ATemplate.Charts) > 0 then
      LSB.Append(
        '<script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.1/dist/chart.umd.min.js"></script>');
    LSB.Append('</head><body>');

    { 마스터-디테일이 요청됐으나 entry 수가 master 행 수와 불일치하면 일반 보고서로
      조용히 강등된다 — 사용자는 왜 MD 가 안 됐는지 알 수 없으므로 진단 로그를 남긴다.
      (강등 동작 자체는 유지 — 빈 보고서보다 일반 보고서가 낫다.) }
    if ATemplate.MasterDetail and
       ((Length(AMdEntries) <> ARows.Count) or (ARows.Count = 0)) then
      TLog.Instance.Warn(Format(
        '마스터-디테일 강등: detail entry %d개 vs master 행 %d개 불일치 — 일반 보고서로 출력',
        [Length(AMdEntries), ARows.Count]), 'Report.MasterDetail');

    if ATemplate.MasterDetail and (Length(AMdEntries) = ARows.Count)
       and (ARows.Count > 0) then
    begin
      // 마스터-디테일 모드 — 각 master 행 = 한 페이지(또는 그 이상).
      for var I := 0 to ARows.Count - 1 do
      begin
        var LMaster := ARows[I];
        LSB.Append('<div class="page">');
        if ATemplate.PageHeaderHtml <> '' then
        begin
          LSB.Append('<div class="page-header">');
          LSB.Append(ResolveAll(ATemplate.PageHeaderHtml, LMaster, nil, ''));
          LSB.Append('</div>');
        end;
        LSB.Append('<div class="page-body">');

        // 첫 페이지에만 차트(header/top) + 보고서 헤더 — 차트는 보고서 헤더 양쪽에 배치
        if I = 0 then
        begin
          EmitChartsAt('header');
          if ATemplate.HeaderHtml <> '' then
            LSB.Append(ResolveAll(ATemplate.HeaderHtml, LMaster, nil, ''));
          EmitChartsAt('top');
        end;

        // 마스터 블록 HTML — master 행의 FIELD 토큰 치환됨
        if ATemplate.MasterBlockHtml <> '' then
          LSB.Append(ResolveAll(ATemplate.MasterBlockHtml, LMaster, nil, ''));

        // 디테일 표 — Fields 정의 있으면 그것 사용 (caption/width/align/format/footer)
        if (AMdEntries[I].DetailRows <> nil) and (Length(AMdDetailCols) > 0) then
        begin
          var LDFields := ATemplate.Fields;
          if Length(LDFields) = 0 then
          begin
            SetLength(LDFields, Length(AMdDetailCols));
            for var K := 0 to High(AMdDetailCols) do
            begin
              LDFields[K].Name := AMdDetailCols[K];
              LDFields[K].Caption := AMdDetailCols[K];
            end;
          end;
          LSB.Append('<table class="md-detail"><thead><tr>');
          for var DF in LDFields do
          begin
            LSB.Append('<th');
            if DF.Width <> '' then
            begin
              LSB.AppendFormat(' style="width:%s"', [DF.Width]);
            end;

            LSB.Append('>')
              .Append(TReportRenderer.HtmlEscape(IfThen(DF.Caption <> '',
                DF.Caption, DF.Name)))
              .Append('</th>');
          end;
          LSB.Append('</tr></thead><tbody>');
          for var DR in AMdEntries[I].DetailRows do
          begin
            LSB.Append('<tr>');
            for var DF in LDFields do
            begin
              var LIdx := TReportRenderer.FindColIndex(DF.Name, AMdDetailCols);
              var LVal := '';
              if (LIdx >= 0) and (LIdx < Length(DR)) then
                LVal := TReportRenderer.FormatValue(DR[LIdx], DF.Format);
              var LCls := '';
              if DF.Align = 'right' then LCls := ' class="align-right"'
              else if DF.Align = 'center' then LCls := ' class="align-center"';
              LSB.AppendFormat('<td%s>%s</td>',
                [LCls, TReportRenderer.HtmlEscape(LVal)]);
            end;
            LSB.Append('</tr>');
          end;
          // 컬럼 푸터 (subtotal) — Footer 가 지정된 컬럼만 집계
          var LHasFooter := False;
          for var DF in LDFields do
            if DF.Footer <> '' then begin LHasFooter := True; Break; end;
          if LHasFooter then
          begin
            LSB.Append('</tbody><tfoot><tr>');
            for var DF in LDFields do
            begin
              var LVal := '';
              if DF.Footer <> '' then
                LVal := TReportRenderer.ComputeAggregate(DF.Footer,
                  DF.Name, AMdDetailCols, AMdEntries[I].DetailRows, LDFields);
              var LCls := ' class="align-right"';
              if DF.Align = 'left' then LCls := ' class="align-left"'
              else if DF.Align = 'center' then LCls := ' class="align-center"';
              LSB.AppendFormat('<td%s>%s</td>',
                [LCls, TReportRenderer.HtmlEscape(LVal)]);
            end;
            LSB.Append('</tr></tfoot></table>');
          end
          else
            LSB.Append('</tbody></table>');
        end;

        // 마지막 페이지에만 summary/footer + 차트(bottom/footer)
        if I = ARows.Count - 1 then
        begin
          EmitChartsAt('bottom');
          if ATemplate.SummaryHtml <> '' then
            LSB.Append(ResolveAll(ATemplate.SummaryHtml, LMaster, nil, ''));
          if ATemplate.FooterHtml <> '' then
            LSB.Append(ResolveAll(ATemplate.FooterHtml, LMaster, nil, ''));
          EmitChartsAt('footer');
        end;

        LSB.Append('</div>'); // page-body
        if ATemplate.PageFooterHtml <> '' then
        begin
          LSB.Append('<div class="page-footer">');
          LSB.Append(ResolveAll(ATemplate.PageFooterHtml, LMaster, nil, ''));
          LSB.Append('</div>');
        end;
        LSB.Append('</div>'); // page
        Inc(LPageIndex);
      end;
    end
    else
    begin
      StartPage;

      if LGroupIdx >= 0 then
      begin
        var LCurGroup := '';
        var LGroupRows := TList<TArray<string>>.Create;
        try
          for var I := 0 to ARows.Count - 1 do
          begin
            var R := ARows[I];
            var LVal := '';
            if LGroupIdx < Length(R) then
            begin
              LVal := R[LGroupIdx];
            end;

            if (I = 0) or (LVal <> LCurGroup) then
            begin
              if I > 0 then
              begin
                if ATemplate.GroupFooterHtml <> '' then
                begin
                  BreakIfFull;
                  LSB.AppendFormat('<tr><td colspan="%d">%s</td></tr>',
                    [LFieldCount, ResolveAll(ATemplate.GroupFooterHtml, nil,
                    LGroupRows, LCurGroup)]);
                  Inc(LRowsOnPage);
                end;
                if ATemplate.GroupNewPage then
                begin
                  EndPage(False);
                  StartPage;
                end;
                LGroupRows.Clear;
              end;
              LCurGroup := LVal;

              BreakIfFull;
              if ATemplate.GroupHeaderHtml <> '' then
                LSB.AppendFormat('<tr class="grp-hdr"><td colspan="%d">%s</td></tr>',
                  [LFieldCount, ResolveAll(ATemplate.GroupHeaderHtml, R,
                  nil, LCurGroup)])
              else
                LSB.AppendFormat('<tr class="grp-hdr"><td colspan="%d">%s</td></tr>',
                  [LFieldCount, TReportRenderer.HtmlEscape(LCurGroup)]);
              Inc(LRowsOnPage);
            end;

            LGroupRows.Add(R);
            BreakIfFull;
            RenderRow(R, LFields);
            Inc(LRowsOnPage);
          end;

          if (LGroupRows.Count > 0) and (ATemplate.GroupFooterHtml <> '') then
          begin
            BreakIfFull;
            LSB.AppendFormat('<tr><td colspan="%d">%s</td></tr>',
              [LFieldCount, ResolveAll(ATemplate.GroupFooterHtml, nil,
              LGroupRows, LCurGroup)]);
            Inc(LRowsOnPage);
          end;
        finally
          LGroupRows.Free;
        end;
      end
      else
      begin
        for var R in ARows do
        begin
          BreakIfFull;
          RenderRow(R, LFields);
          Inc(LRowsOnPage);
        end;
      end;

      EndPage(True);
    end;
    { 차트 데이터 — 쿼리 결과를 JSON blob 으로 임베드. 차트 init 가 queryId 로 선택.
      blob id 형식: '__report-data-' + qid. 빈 queryId 는 primary 데이터 사용. }
    if Length(ATemplate.Charts) > 0 then
    begin
      var LDataObj: TJsonObject := TJsonObject.Create;
      try
        var LPrimaryId: string := APrimaryQid;
        if LPrimaryId = '' then
        begin
          LPrimaryId := 'main';
        end;

        { primary }
        var LPObj: TJsonObject := LDataObj.O[LPrimaryId];
        var LPCols: TJsonArray := LPObj.A['cols'];
        for var C: string in ACols do
        begin
          LPCols.Add(C);
        end;

        var LPRows: TJsonArray := LPObj.A['rows'];
        for var R: TArray<string> in ARows do
        begin
          var LRowArr: TJsonArray := LPRows.AddArray;
          for var V: string in R do
          begin
            LRowArr.Add(V);
          end;

        end;

        { aux 쿼리들 }
        for var A: TAuxResultRec in AAuxResults do
        begin
          if A.Id = '' then
          begin
            Continue;
          end;

          var LAObj: TJsonObject := LDataObj.O[A.Id];
          var LACols: TJsonArray := LAObj.A['cols'];
          for var C: string in A.Cols do
          begin
            LACols.Add(C);
          end;

          var LARows: TJsonArray := LAObj.A['rows'];
          for var R: TArray<string> in A.Rows do
          begin
            var LRowArr: TJsonArray := LARows.AddArray;
            for var V: string in R do
            begin
              LRowArr.Add(V);
            end;

          end;
        end;

        LSB.Append(
          '<script type="application/json" id="__report-data">');
        LSB.Append(LDataObj.ToJSON);
        LSB.Append('</script>');
        LSB.AppendFormat(
          '<script>window.__SC_REPORT_PRIMARY_QID=%s;</script>',
          ['"' + TReportRenderer.HtmlEscape(LPrimaryId) + '"']);
      finally
        LDataObj.Free;
      end;

      { 차트 초기화 스크립트 — JSON blob 에서 queryId 로 데이터 선택, 컬럼명으로 인덱스 찾기.
        Chart.js 4.x 로드 가정. PDF 생성 시 canvas 에 그린 후 Chrome 이 PDF 변환. }
      LSB.Append(
        '<script>(function(){if(typeof Chart==="undefined")return;'
        + 'var dataElem=document.getElementById("__report-data");'
        + 'if(!dataElem)return;'
        + 'var allData={};try{allData=JSON.parse(dataElem.textContent||"{}");}catch(e){return;}'
        + 'var primaryQid=window.__SC_REPORT_PRIMARY_QID||"main";'
        + 'var canvases=document.querySelectorAll("canvas[data-chart-kind]");'
        + 'canvases.forEach(function(cv){'
        + 'var kind=cv.dataset.chartKind;'
        + 'var title=cv.dataset.chartTitle;'
        + 'var labelsCol=cv.dataset.chartLabelsCol;'
        + 'var seriesCols=(cv.dataset.chartSeriesCols||"").split(",").filter(function(s){return s.length>0;});'
        + 'var qid=cv.dataset.chartQueryId||primaryQid;'
        + 'var src=allData[qid]||allData[primaryQid];'
        + 'if(!src||!src.cols||!src.rows)return;'
        + 'var headers=src.cols;'
        + 'var labelIdx=headers.indexOf(labelsCol);if(labelIdx<0)labelIdx=0;'
        + 'var seriesIdx=seriesCols.map(function(c){return headers.indexOf(c);}).filter(function(i){return i>=0;});'
        + 'if(seriesIdx.length===0&&headers.length>labelIdx+1)seriesIdx=[labelIdx+1];'
        + 'var PALETTES={'
        + '"default":["#3b82f6","#10b981","#f59e0b","#ef4444","#8b5cf6","#06b6d4"],'
        + '"pastel":["#93c5fd","#a7f3d0","#fde68a","#fca5a5","#c4b5fd","#a5f3fc"],'
        + '"monochrome":["#1e293b","#334155","#475569","#64748b","#94a3b8","#cbd5e1"],'
        + '"corporate":["#1e3a8a","#0f766e","#92400e","#7f1d1d","#581c87","#155e75"],'
        + '"vivid":["#ef4444","#f97316","#eab308","#22c55e","#3b82f6","#a855f7"]};'
        + 'var paletteName=cv.dataset.chartPalette||"default";'
        + 'var palette=PALETTES[paletteName]||PALETTES["default"];'
        + 'var seriesOverride=(cv.dataset.chartSeriesColors||"").split(",").filter(function(s){return s.length>0;});'
        + 'var pickColor=function(k){return (seriesOverride.length>0)?seriesOverride[k%seriesOverride.length]:palette[k%palette.length];};'
        + 'var labels=[],datasets=seriesIdx.map(function(i,k){return{label:headers[i],data:[],'
        + 'backgroundColor:pickColor(k),borderColor:pickColor(k)};});'
        + 'var sortBy=cv.dataset.chartSortBy||"";'
        + 'var topN=parseInt(cv.dataset.chartTopN,10)||0;'
        + 'var rowsArr=src.rows.slice();'
        + 'if(sortBy){var firstSer=seriesIdx[0]==null?-1:seriesIdx[0];'
        + 'rowsArr.sort(function(a,b){'
        + 'if(sortBy==="value-desc"||sortBy==="value-asc"){'
        + 'if(firstSer<0)return 0;'
        + 'var av=parseFloat(String(a[firstSer]).replace(/[,\\s%₩$]/g,""))||0;'
        + 'var bv=parseFloat(String(b[firstSer]).replace(/[,\\s%₩$]/g,""))||0;'
        + 'return sortBy==="value-desc"?bv-av:av-bv;}'
        + 'if(sortBy==="label-asc"||sortBy==="label-desc"){'
        + 'var al=String(a[labelIdx]==null?"":a[labelIdx]);'
        + 'var bl=String(b[labelIdx]==null?"":b[labelIdx]);'
        + 'return sortBy==="label-desc"?bl.localeCompare(al):al.localeCompare(bl);}'
        + 'return 0;});}'
        + 'if(topN>0&&rowsArr.length>topN)rowsArr=rowsArr.slice(0,topN);'
        + 'var nullPolicy=cv.dataset.chartNullPolicy||"zero";'
        + 'rowsArr.forEach(function(row){'
        + 'labels.push(String(row[labelIdx]==null?"":row[labelIdx]));'
        + 'seriesIdx.forEach(function(i,k){var v=row[i];'
        + 'if(v==null||v===""){if(nullPolicy==="skip"||nullPolicy==="interp")'
        + '{datasets[k].data.push(null);}else{datasets[k].data.push(0);}return;}'
        + 'if(typeof v==="string")v=v.replace(/[,\\s%₩$]/g,"");'
        + 'datasets[k].data.push(parseFloat(v)||0);});});'
        + 'if(nullPolicy==="interp"){'
        + 'datasets.forEach(function(ds){var d=ds.data;'
        + 'for(var ii=0;ii<d.length;ii++){if(d[ii]==null){'
        + 'var prev=null,next=null;'
        + 'for(var jj=ii-1;jj>=0;jj--){if(d[jj]!=null){prev=d[jj];break;}}'
        + 'for(var jj2=ii+1;jj2<d.length;jj2++){if(d[jj2]!=null){next=d[jj2];break;}}'
        + 'if(prev!=null&&next!=null)d[ii]=(prev+next)/2;'
        + 'else if(prev!=null)d[ii]=prev;'
        + 'else if(next!=null)d[ii]=next;'
        + 'else d[ii]=0;}}});}'
        + 'if(nullPolicy==="skip"){'
        + 'datasets.forEach(function(ds){ds.spanGaps=false;});}'
        + 'var actualKind=(kind==="area")?"line":kind;'
        + 'var fillOpt=(kind==="area");'
        + 'if(fillOpt)datasets.forEach(function(d){d.fill=true;d.backgroundColor=d.backgroundColor+"55";});'
        + 'if(kind==="pie"||kind==="doughnut"){'
        + 'var pieColors=(seriesOverride.length>0)?seriesOverride:palette;'
        + 'datasets.forEach(function(d){d.backgroundColor=pieColors;});}'
        + 'var showRegression=cv.dataset.chartShowRegression==="1";'
        + 'if(showRegression&&(kind==="scatter"||kind==="line"||kind==="area")){'
        + 'datasets.forEach(function(ds){'
        + 'var n=ds.data.length;if(n<2)return;'
        + 'var sx=0,sy=0,sxy=0,sxx=0;'
        + 'for(var ri=0;ri<n;ri++){var xv=ri,yv=parseFloat(ds.data[ri])||0;'
        + 'sx+=xv;sy+=yv;sxy+=xv*yv;sxx+=xv*xv;}'
        + 'var denom=n*sxx-sx*sx;if(denom===0)return;'
        + 'var slope=(n*sxy-sx*sy)/denom,intercept=(sy-slope*sx)/n;'
        + 'var regData=[];for(var rj=0;rj<n;rj++)regData.push(slope*rj+intercept);'
        + 'datasets.push({label:(ds.label||"")+" (회귀)",data:regData,'
        + 'borderColor:ds.borderColor||"#94a3b8",backgroundColor:"transparent",'
        + 'borderDash:[5,3],borderWidth:1.5,pointRadius:0,fill:false,type:"line"});});}'
        + 'var showLegend=cv.dataset.chartShowLegend!=="0";'
        + 'var legendPos=cv.dataset.chartLegendPosition||"top";'
        + 'var showTooltip=cv.dataset.chartShowTooltip!=="0";'
        + 'var showGrid=cv.dataset.chartShowGrid!=="0";'
        + 'var showLabels=cv.dataset.chartShowDataLabels==="1";'
        + 'var dataLabelsPlugin={id:"reportDataLabels",afterDatasetsDraw:function(chart){if(!showLabels)return;'
        + 'var ctx=chart.ctx;ctx.save();ctx.fillStyle="#374151";ctx.font="10px sans-serif";'
        + 'ctx.textAlign="center";ctx.textBaseline="bottom";'
        + 'chart.data.datasets.forEach(function(ds,di){var meta=chart.getDatasetMeta(di);'
        + 'meta.data.forEach(function(el,i){var v=ds.data[i];if(v==null)return;'
        + 'var p=el.tooltipPosition?el.tooltipPosition():el;'
        + 'ctx.fillText(fmtNum(v),p.x,p.y-2);});});ctx.restore();}};'
        + 'var xLbl=cv.dataset.chartXAxisLabel||"";'
        + 'var yLbl=cv.dataset.chartYAxisLabel||"";'
        + 'var stacked=cv.dataset.chartStacked==="1"&&(kind==="bar"||kind==="area"||kind==="line");'
        + 'var numFmt=cv.dataset.chartNumberFormat||"";'
        + 'var fmtNum=function(v){if(v==null||v==="")return "";'
        + 'var n=Number(v);if(isNaN(n))return String(v);'
        + 'if(numFmt==="comma")return n.toLocaleString();'
        + 'if(numFmt==="percent")return n.toFixed(0)+"%";'
        + 'if(numFmt==="currency")return "₩"+Math.round(n).toLocaleString();'
        + 'if(numFmt==="short"){var a=Math.abs(n);'
        + 'if(a>=1e9)return (n/1e9).toFixed(1)+"B";'
        + 'if(a>=1e6)return (n/1e6).toFixed(1)+"M";'
        + 'if(a>=1e3)return (n/1e3).toFixed(1)+"K";'
        + 'return String(n);}'
        + 'return String(n);};'
        + 'try{new Chart(cv.getContext("2d"),{type:actualKind,data:{labels:labels,datasets:datasets},'
        + 'plugins:[dataLabelsPlugin],'
        + 'options:{responsive:false,maintainAspectRatio:false,plugins:{'
        + 'title:{display:!!title,text:title},'
        + 'legend:{display:showLegend,position:legendPos},'
        + 'tooltip:{enabled:showTooltip,callbacks:{label:function(ctx){'
        + 'var lbl=ctx.dataset.label||"";'
        + 'var v=fmtNum(ctx.parsed&&ctx.parsed.y!=null?ctx.parsed.y:ctx.parsed);'
        + 'return lbl?(lbl+": "+v):v;}}}},'
        + 'var yMinStr=cv.dataset.chartYAxisMin||"";'
        + 'var yMaxStr=cv.dataset.chartYAxisMax||"";'
        + 'var yMin=yMinStr===""?undefined:parseFloat(yMinStr);'
        + 'var yMax=yMaxStr===""?undefined:parseFloat(yMaxStr);'
        + 'if(isNaN(yMin))yMin=undefined;if(isNaN(yMax))yMax=undefined;'
        + 'scales:(kind==="pie"||kind==="doughnut")?{}:'
        + '{y:{beginAtZero:yMin===undefined,grid:{display:showGrid},stacked:stacked,'
        + 'min:yMin,max:yMax,'
        + 'ticks:{callback:function(v){return fmtNum(v);}},'
        + 'title:{display:!!yLbl,text:yLbl}},'
        + 'x:{grid:{display:showGrid},stacked:stacked,'
        + 'title:{display:!!xLbl,text:xLbl}}}}});'
        + '}catch(e){console.error("[report-chart]",e);}});})();</script>');
    end;
    LSB.Append('</body></html>');
    Result := LSB.ToString
      .Replace('__SC_TOTAL_PAGES__', IntToStr(Max(1, LPageIndex)), [rfReplaceAll]);
  finally
    LSB.Free;
  end;
end;

class function TReportRenderer.Render(AProvider: IDatabaseProvider;
  const ATemplate: TReportTemplate;
  const AParamValues: TDictionary<string, string>): TReportResult;
var
  LSql: string;
  LRes: TQueryResult;
  LColNames: TArray<string>;
  LRows: TList<TArray<string>>;
  LAuxResults: TArray<TAuxResultRec>;
  LPrimaryQid: string;

  { :name 과 :M.col 을 값으로 바꾼다 — <b>한 번 훑으며</b>, 이름 전체가 맞을 때만, 문자열 리터럴 밖에서만.
    주의: 전에는 인자마다 Replace 를 차례로 돌렸다. 앞 인자의 값에 든 ":다른이름" 이 다음 차례에 또 바뀌어
    리터럴이 닫혔고(SQL 삽입), :id 가 :id2 의 앞부분도 바꿨으며, MySQL 에서는 값의 백슬래시가 따옴표를 먹었다.
    값은 방언의 QuoteLiteral 로 감싼다. }
  function ApplyParams(const ASource: string; const AMasterCols: TArray<string> = nil;
    const AMasterRow: TArray<string> = nil): string;
  begin
    var LOut := TStringBuilder.Create(Length(ASource) + 64);
    try
      var LPos := 1;
      var LLen := Length(ASource);
      while LPos <= LLen do
      begin
        var LChar := ASource[LPos];
        if LChar = '''' then
        begin
          { 리터럴은 그대로 — 닫는 따옴표까지('' 는 따옴표 하나) }
          var LEnd := LPos + 1;
          while LEnd <= LLen do
          begin
            if ASource[LEnd] = '''' then
            begin
              if (LEnd < LLen) and (ASource[LEnd + 1] = '''') then
                Inc(LEnd)
              else
                Break;
            end;
            Inc(LEnd);
          end;
          LOut.Append(Copy(ASource, LPos, LEnd - LPos + 1));
          LPos := LEnd + 1;
          Continue;
        end;

        if (LChar = ':') and (LPos < LLen) and ((LPos = 1) or (ASource[LPos - 1] <> ':')) and
          (CharInSet(ASource[LPos + 1], ['A'..'Z', 'a'..'z', '_']) or (Ord(ASource[LPos + 1]) > 127)) then
        begin
          var LEnd := LPos + 1;
          while (LEnd <= LLen) and (CharInSet(ASource[LEnd], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) or
            (Ord(ASource[LEnd]) > 127)) do
            Inc(LEnd);
          { 이름 끝의 점은 이름이 아니다(문장 끝) }
          while ASource[LEnd - 1] = '.' do
            Dec(LEnd);
          var LName := Copy(ASource, LPos + 1, LEnd - LPos - 1);
          var LValue := '';
          var LFound := False;
          if LName.StartsWith('M.') then
          begin
            for var C := 0 to High(AMasterCols) do
              if AMasterCols[C] = Copy(LName, 3, MaxInt) then
              begin
                if C < Length(AMasterRow) then
                  LValue := AMasterRow[C];
                LFound := True;
                Break;
              end;
          end;

          if not LFound and (AParamValues <> nil) then
            LFound := AParamValues.TryGetValue(LName, LValue);

          if LFound then
          begin
            LOut.Append(AProvider.Dialect.QuoteLiteral(LValue));
            LPos := LEnd;
            Continue;
          end;
        end;

        LOut.Append(LChar);
        Inc(LPos);
      end;

      Result := LOut.ToString;
    finally
      LOut.Free;
    end;
  end;

begin
  Result := Default(TReportResult);
  if AProvider = nil then
  begin
    Result.Error := 'No active provider';
    Exit;
  end;

  { Primary 쿼리 결정 — Template.PrimaryQuery 가 있으면 그것, 없으면 queries[0] }
  var LPrimarySql := '';
  LPrimaryQid := '';
  if Length(ATemplate.Queries) > 0 then
  begin
    LPrimaryQid := ATemplate.Queries[0].Id;
    LPrimarySql := ATemplate.Queries[0].Sql;
    if ATemplate.PrimaryQuery <> '' then
      for var Q in ATemplate.Queries do
        if SameText(Q.Id, ATemplate.PrimaryQuery) then
        begin
          LPrimaryQid := Q.Id;
          LPrimarySql := Q.Sql;
          Break;
        end;
  end;
  if LPrimarySql = '' then
  begin
    LPrimarySql := ATemplate.SQL;
  end;

  if LPrimarySql.Trim = '' then
  begin
    Result.Error := 'Template SQL is empty';
    Exit;
  end;

  LSql := ApplyParams(LPrimarySql);

  try
    LRes := AProvider.Connection.QueryResult(LSql);
  except
    on E: Exception do
    begin
      Result.Error := 'SQL error: ' + E.Message;
      Exit;
    end;
  end;
  try
    if not LRes.Success then
    begin
      Result.Error := 'Query failed: ' + LRes.ErrorMessage;
      Exit;
    end;

    SetLength(LColNames, Length(LRes.Columns));
    for var I := 0 to High(LRes.Columns) do
      LColNames[I] := LRes.Columns[I].Name;

    LRows := TList<TArray<string>>.Create;
    try
      for var I := 0 to LRes.RowCount - 1 do
        LRows.Add(LRes.Rows[I]);

      Result.RowCount := LRows.Count;
      Result.Title := ATemplate.Title;
      Result.Columns := LColNames;
      SetLength(Result.Rows, LRows.Count);
      for var I := 0 to LRows.Count - 1 do
        Result.Rows[I] := LRows[I];

      { AllResults 에 primary 추가 — .rpx 패키징 시 사용 }
      SetLength(Result.AllResults, 1);
      Result.AllResults[0].Id := LPrimaryQid;
      Result.AllResults[0].Columns := LColNames;
      Result.AllResults[0].Rows := Result.Rows;

      { 보조 쿼리 일괄 실행 (primary 제외) — 결과를 LAuxResults 에 적재 }
      SetLength(LAuxResults, 0);
      for var Q in ATemplate.Queries do
      begin
        if SameText(Q.Id, LPrimaryQid) then
        begin
          Continue;
        end;

        if Q.Sql.Trim = '' then
        begin
          Continue;
        end;

        var LAuxRes: TQueryResult;
        try
          LAuxRes := AProvider.Connection.QueryResult(ApplyParams(Q.Sql));
        except
          on E: Exception do
          begin
            // 보조 쿼리 실패는 토큰을 빈값으로 — 경고만 남기고 진행
            Continue;
          end;
        end;
        try
          if not LAuxRes.Success then
          begin
            Continue;
          end;

          var LAux: TAuxResultRec;
          LAux.Id := Q.Id;
          SetLength(LAux.Cols, Length(LAuxRes.Columns));
          for var I := 0 to High(LAuxRes.Columns) do
            LAux.Cols[I] := LAuxRes.Columns[I].Name;
          LAux.Rows := TList<TArray<string>>.Create;
          { LAux.Rows 생성 직후 곧바로 LAuxResults 에 등록 — populate 도중 예외가
            나도 바깥 finally(for A in LAuxResults do A.Rows.Free) 가 회수한다. }
          SetLength(LAuxResults, Length(LAuxResults) + 1);
          LAuxResults[High(LAuxResults)] := LAux;
          for var I := 0 to LAuxRes.RowCount - 1 do
            LAux.Rows.Add(LAuxRes.Rows[I]);
          { AllResults 에도 누적 }
          var LSnap: TReportQuerySnapshot;
          LSnap.Id := LAux.Id;
          LSnap.Columns := LAux.Cols;
          SetLength(LSnap.Rows, LAux.Rows.Count);
          for var I := 0 to LAux.Rows.Count - 1 do
            LSnap.Rows[I] := LAux.Rows[I];
          SetLength(Result.AllResults, Length(Result.AllResults) + 1);
          Result.AllResults[High(Result.AllResults)] := LSnap;
        finally
          LAuxRes.Free;
        end;
      end;

      { 마스터-디테일 모드 — master 행마다 detail SQL 재실행 (:M.col 바인딩) }
      var LMdEntries: TArray<TMasterDetailEntry>;
      var LMdDetailCols: TArray<string>;
      SetLength(LMdEntries, 0);
      if ATemplate.MasterDetail and (ATemplate.MasterDetailDetailQid <> '') then
      begin
        // detail SQL 찾기
        var LDetailSqlTpl := '';
        for var Q in ATemplate.Queries do
          if SameText(Q.Id, ATemplate.MasterDetailDetailQid) then
          begin
            LDetailSqlTpl := Q.Sql;
            Break;
          end;
        if LDetailSqlTpl <> '' then
        begin
          SetLength(LMdEntries, LRows.Count);
          for var I := 0 to LRows.Count - 1 do
          begin
            // master 행 컬럼을 :M.col 토큰에 바인딩
            var LMaster := LRows[I];
            var LDetailSql := ApplyParams(LDetailSqlTpl, LColNames, LMaster);

            LMdEntries[I].DetailRows := TList<TArray<string>>.Create;
            try
              var LDR := AProvider.Connection.QueryResult(LDetailSql);
              try
                if LDR.Success then
                begin
                  if Length(LMdDetailCols) = 0 then
                  begin
                    SetLength(LMdDetailCols, Length(LDR.Columns));
                    for var K := 0 to High(LDR.Columns) do
                      LMdDetailCols[K] := LDR.Columns[K].Name;
                  end;
                  for var R in LDR.Rows do
                    LMdEntries[I].DetailRows.Add(R);
                end;
              finally
                LDR.Free;
              end;
            except
              // 개별 master 의 detail 실패는 빈 detail 로 진행
            end;
          end;
        end;
      end;

      try
        { HTML 빌드는 BuildHtml 에 위임 (RenderFrozen 과 공유) }
        Result.Html := BuildHtml(ATemplate, AParamValues, LPrimaryQid,
          LColNames, LRows, LAuxResults, LMdDetailCols, LMdEntries);
      finally
        for var E in LMdEntries do
          if E.DetailRows <> nil then
          begin
            E.DetailRows.Free;
          end;

        SetLength(LMdEntries, 0);
      end;
    finally
      LRows.Free;
      for var A in LAuxResults do
      begin
        A.Rows.Free;
      end;

      SetLength(LAuxResults, 0);
    end;
    Result.Success := True;
  finally
    LRes.Free;
  end;
end;

class function TReportRenderer.RenderFrozen(
  const ATemplate: TReportTemplate;
  const AAllResults: TArray<TReportQuerySnapshot>;
  const AParamValues: TDictionary<string, string>): TReportResult;
var
  LCols: TArray<string>;
  LRows: TList<TArray<string>>;
  LAuxResults: TArray<TAuxResultRec>;
  LPrimaryQid: string;
  LPrimary: TReportQuerySnapshot;
  LFound: Boolean;
begin
  Result := Default(TReportResult);
  if Length(AAllResults) = 0 then
  begin
    Result.Error := 'No data in snapshot';
    Exit;
  end;

  // primary qid 결정
  LPrimaryQid := '';
  if ATemplate.PrimaryQuery <> '' then
  begin
    LPrimaryQid := ATemplate.PrimaryQuery;
  end;

  if LPrimaryQid = '' then
  begin
    LPrimaryQid := AAllResults[0].Id;
  end;

  LFound := False;
  for var R in AAllResults do
    if SameText(R.Id, LPrimaryQid) then
    begin
      LPrimary := R;
      LFound := True;
      Break;
    end;
  if not LFound then
  begin
    LPrimary := AAllResults[0];
    LPrimaryQid := LPrimary.Id;
  end;

  LCols := LPrimary.Columns;
  LRows := TList<TArray<string>>.Create;
  try
    for var Row in LPrimary.Rows do
    begin
      LRows.Add(Row);
    end;

    Result.RowCount := LRows.Count;
    Result.Title := ATemplate.Title;
    Result.Columns := LCols;
    SetLength(Result.Rows, LRows.Count);
    for var I := 0 to LRows.Count - 1 do
      Result.Rows[I] := LRows[I];
    Result.AllResults := AAllResults;

    // 보조 쿼리 — primary 외 모든 결과
    SetLength(LAuxResults, 0);
    for var R in AAllResults do
    begin
      if SameText(R.Id, LPrimaryQid) then
      begin
        Continue;
      end;

      var LAux: TAuxResultRec;
      LAux.Id := R.Id;
      LAux.Cols := R.Columns;
      LAux.Rows := TList<TArray<string>>.Create;
      for var Row in R.Rows do
      begin
        LAux.Rows.Add(Row);
      end;

      SetLength(LAuxResults, Length(LAuxResults) + 1);
      LAuxResults[High(LAuxResults)] := LAux;
    end;

    try
      Result.Html := BuildHtml(ATemplate, AParamValues, LPrimaryQid,
        LCols, LRows, LAuxResults);
      Result.Success := True;
    finally
      for var A in LAuxResults do
      begin
        A.Rows.Free;
      end;

      SetLength(LAuxResults, 0);
    end;
  finally
    LRows.Free;
  end;
end;

{$ENDREGION}

end.
