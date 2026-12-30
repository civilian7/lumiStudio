/// <summary>
///   Report Snapshot — packages the form + data + rendering result as .rpx (ZIP).
///   A self-contained report file that can be previewed, printed and exported without a DB.
/// </summary>
unit Data.Excel.ReportSnapshot;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Zip,
  System.Json,
  Data.Excel.ReportTemplate,
  Data.Excel.ReportRenderer;
{$ENDREGION}

type
  /// <summary>Report snapshot. Bundles the template, query results, parameter values and rendered HTML so it can be
/// reopened later as is.</summary>
  TReportSnapshot = record
    Template: TReportTemplate;
    AllResults: TArray<TReportQuerySnapshot>;
    ParamValues: TDictionary<string, string>;
    Html: string;             // pre-rendered HTML (if absent, generated with RenderFrozen — later)
    GeneratedAt: TDateTime;
    DbName: string;
    DbDialect: string;
  end;

  /// <summary>Saves and reads report snapshots as .rpx (ZIP) files.</summary>
  TReportSnapshotIO = class
  public
    /// <summary>
    ///   Saves a snapshot to an .rpx (ZIP) file.
    /// </summary>
    /// <param name="APath">
    ///   Save path (.rpx recommended)
    /// </param>
    /// <param name="ATemplate">
    ///   Template definition
    /// </param>
    /// <param name="AResult">
    ///   Render result (including Html + AllResults)
    /// </param>
    /// <param name="AParamValues">
    ///   Parameter values (may be nil)
    /// </param>
    /// <param name="ADbName">
    ///   Display name of the source DB to embed
    /// </param>
    /// <param name="ADbDialect">
    ///   Dialect to embed
    /// </param>
    /// <returns>
    ///   Whether it succeeded
    /// </returns>
    class function SaveToFile(const APath: string;
      const ATemplate: TReportTemplate;
      const AResult: TReportResult;
      const AParamValues: TDictionary<string, string>;
      const ADbName, ADbDialect: string): Boolean; static;

    /// <summary>
    ///   Loads a snapshot from an .rpx file. The caller frees ParamValues.
    /// </summary>
    class function LoadFromFile(const APath: string; out ASnapshot: TReportSnapshot): Boolean; static;

    /// <summary>
    ///   Checks whether the path extension is .rpx.
    /// </summary>
    class function IsSnapshotFile(const APath: string): Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.StrUtils,
  System.DateUtils;
{$ENDREGION}

{$REGION 'TReportSnapshotIO'}
class function TReportSnapshotIO.IsSnapshotFile(const APath: string): Boolean;
begin
  Result := SameText(ExtractFileExt(APath), '.rpx');
end;

class function TReportSnapshotIO.SaveToFile(const APath: string;
  const ATemplate: TReportTemplate;
  const AResult: TReportResult;
  const AParamValues: TDictionary<string, string>;
  const ADbName, ADbDialect: string): Boolean;
var
  LZip: TZipFile;
  LStream: TBytesStream;

  procedure AddText(const AName, AContent: string);
  begin
    var LBytes := TEncoding.UTF8.GetBytes(AContent);
    LStream := TBytesStream.Create(LBytes);
    try
      LStream.Position := 0;
      LZip.Add(LStream, AName, zcDeflate);
    finally
      LStream.Free;
    end;
  end;

  function BuildManifest: string;
  begin
    var LObj := TJsonObject.Create;
    try
      { 주의: 형식 표시는 앱에 묶이지 않은 이름으로 적는다(옛 판은 'datachat.report.snapshot').
        LoadFromFile 은 이 값을 <b>보지 않으므로</b> 옛 이름의 .rpx 도 그대로 읽힌다 —
        나중에 이 값으로 판별하게 되면 옛 이름도 함께 받아야 한다. }
      LObj.S['format'] := 'sc.report.snapshot';
      LObj.I['version'] := 1;
      LObj.S['generatedAt'] := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss',
        Now, TFormatSettings.Invariant);
      LObj.S['dbName'] := ADbName;
      LObj.S['dbDialect'] := ADbDialect;
      LObj.I['rowCount'] := AResult.RowCount;
      LObj.S['title'] := ATemplate.Title;
      if AParamValues <> nil then
      begin
        var LP := LObj.O['paramValues'];
        for var Pair in AParamValues do
          LP.S[Pair.Key] := Pair.Value;
      end;
      Result := LObj.ToJSON(False);
    finally
      LObj.Free;
    end;
  end;

  function BuildTemplateJson: string;
  begin
    var LObj := TJsonObject.Create;
    try
      LObj.S['id']          := ATemplate.Id;
      LObj.S['name']        := ATemplate.Name;
      LObj.S['description'] := ATemplate.Description;
      LObj.S['title']       := ATemplate.Title;
      LObj.S['groupBy']     := ATemplate.GroupBy;
      LObj.S['headerHtml']      := ATemplate.HeaderHtml;
      LObj.S['footerHtml']      := ATemplate.FooterHtml;
      LObj.S['groupHeaderHtml'] := ATemplate.GroupHeaderHtml;
      LObj.S['groupFooterHtml'] := ATemplate.GroupFooterHtml;
      LObj.S['summaryHtml']     := ATemplate.SummaryHtml;
      LObj.S['pageHeaderHtml']  := ATemplate.PageHeaderHtml;
      LObj.S['pageFooterHtml']  := ATemplate.PageFooterHtml;
      if ATemplate.GroupNewPage then
      begin
        LObj.B['groupNewPage'] := True;
      end;

      LObj.S['style']       := ATemplate.Style;
      LObj.S['paperSize']   := ATemplate.PaperSize;
      LObj.S['orientation'] := ATemplate.Orientation;
      if ATemplate.PrimaryQuery <> '' then
        LObj.S['primaryQuery'] := ATemplate.PrimaryQuery;

      var LQs := LObj.A['queries'];
      for var Q in ATemplate.Queries do
      begin
        var LQObj := LQs.AddObject;
        LQObj.S['id']  := Q.Id;
        LQObj.S['sql'] := Q.Sql;
      end;

      if Length(ATemplate.Parameters) > 0 then
      begin
        var LPArr := LObj.A['parameters'];
        for var P in ATemplate.Parameters do
        begin
          var LPObj := LPArr.AddObject;
          LPObj.S['name']    := P.Name;
          LPObj.S['caption'] := P.Caption;
          LPObj.S['kind']    := P.Kind;
          LPObj.S['default'] := P.DefaultValue;
        end;
      end;

      if Length(ATemplate.Fields) > 0 then
      begin
        var LFArr := LObj.A['fields'];
        for var F in ATemplate.Fields do
        begin
          var LFObj := LFArr.AddObject;
          LFObj.S['name']    := F.Name;
          LFObj.S['caption'] := F.Caption;
          if F.Width  <> '' then
          begin
            LFObj.S['width']  := F.Width;
          end;

          if F.Align  <> '' then
          begin
            LFObj.S['align']  := F.Align;
          end;

          if F.Format <> '' then
          begin
            LFObj.S['format'] := F.Format;
          end;

          if F.Footer <> '' then
          begin
            LFObj.S['footer'] := F.Footer;
          end;

        end;
      end;

      Result := LObj.ToJSON(False);
    finally
      LObj.Free;
    end;
  end;

  function BuildDataJson(const ASnap: TReportQuerySnapshot): string;
  begin
    var LObj := TJsonObject.Create;
    try
      LObj.S['id'] := ASnap.Id;
      var LCols := LObj.A['columns'];
      for var C in ASnap.Columns do
      begin
        LCols.Add(C);
      end;

      var LRows := LObj.A['rows'];
      for var R in ASnap.Rows do
      begin
        var LRow := LRows.AddArray;
        for var V in R do
        begin
          LRow.Add(V);
        end;

      end;
      Result := LObj.ToJSON(False);
    finally
      LObj.Free;
    end;
  end;

begin
  try
    if TFile.Exists(APath) then
    begin
      TFile.Delete(APath);
    end;

    LZip := TZipFile.Create;
    try
      LZip.Open(APath, zmWrite);
      try
        AddText('manifest.json', BuildManifest);
        AddText('template.json', BuildTemplateJson);
        if AResult.Html <> '' then
          AddText('result.html', AResult.Html);
        for var I := 0 to High(AResult.AllResults) do
        begin
          var LName := AResult.AllResults[I].Id;
          if LName = '' then
          begin
            LName := 'q' + IntToStr(I + 1);
          end;

          AddText('data/' + LName + '.json', BuildDataJson(AResult.AllResults[I]));
        end;
      finally
        LZip.Close;
      end;
    finally
      LZip.Free;
    end;
    Result := True;
  except
    on E: Exception do Result := False;
  end;
end;

class function TReportSnapshotIO.LoadFromFile(const APath: string;
  out ASnapshot: TReportSnapshot): Boolean;
var
  LZip: TZipFile;

  function ReadEntry(const AName: string): string;
  var
    LStream: TStream;
    LHeader: TZipHeader;
    LBytes: TBytes;
  begin
    Result := '';
    try
      LZip.Read(AName, LStream, LHeader);
      try
        SetLength(LBytes, LStream.Size);
        LStream.Position := 0;
        if LStream.Size > 0 then
        begin
          LStream.Read(LBytes, 0, LStream.Size);
        end;

        Result := TEncoding.UTF8.GetString(LBytes);
      finally
        LStream.Free;
      end;
    except
      Result := '';
    end;
  end;

  procedure ParseTemplate(const AJson: string);
  var
    LObj: TJsonObject;
  begin
    if AJson = '' then
    begin
      Exit;
    end;

    try
      LObj := TJsonObject.Parse(AJson) as TJsonObject;
    except
      { JSON 자체가 깨졌다 — 읽을 방법이 없으므로 그대로 돌아간다. }
      Exit;
    end;

    try
      ASnapshot.Template.Id          := LObj.S['id'];
      ASnapshot.Template.Name        := LObj.S['name'];
      ASnapshot.Template.Description := LObj.S['description'];
      ASnapshot.Template.Title       := LObj.S['title'];
      ASnapshot.Template.GroupBy     := LObj.S['groupBy'];
      ASnapshot.Template.HeaderHtml      := LObj.S['headerHtml'];
      ASnapshot.Template.FooterHtml      := LObj.S['footerHtml'];
      ASnapshot.Template.GroupHeaderHtml := LObj.S['groupHeaderHtml'];
      ASnapshot.Template.GroupFooterHtml := LObj.S['groupFooterHtml'];
      ASnapshot.Template.SummaryHtml     := LObj.S['summaryHtml'];
      ASnapshot.Template.PageHeaderHtml  := LObj.S['pageHeaderHtml'];
      ASnapshot.Template.PageFooterHtml  := LObj.S['pageFooterHtml'];
      ASnapshot.Template.Style       := LObj.S['style'];
      ASnapshot.Template.PaperSize   := LObj.S['paperSize'];
      ASnapshot.Template.Orientation := LObj.S['orientation'];
      ASnapshot.Template.PrimaryQuery := LObj.S['primaryQuery'];
      if LObj.Contains('groupNewPage') then
        ASnapshot.Template.GroupNewPage := LObj.B['groupNewPage'];
      if LObj.Contains('queries') and not LObj.IsNull('queries') then
      begin
        var LQs := LObj.A['queries'];
        SetLength(ASnapshot.Template.Queries, LQs.Count);
        for var I := 0 to LQs.Count - 1 do
        begin
          var LQ := LQs.O[I];
          ASnapshot.Template.Queries[I].Id  := LQ.S['id'];
          ASnapshot.Template.Queries[I].Sql := LQ.S['sql'];
        end;
      end;
      if LObj.Contains('parameters') then
      begin
        var LPs := LObj.A['parameters'];
        SetLength(ASnapshot.Template.Parameters, LPs.Count);
        for var I := 0 to LPs.Count - 1 do
        begin
          var LP := LPs.O[I];
          ASnapshot.Template.Parameters[I].Name    := LP.S['name'];
          ASnapshot.Template.Parameters[I].Caption := LP.S['caption'];
          ASnapshot.Template.Parameters[I].Kind    := LP.S['kind'];
          ASnapshot.Template.Parameters[I].DefaultValue := LP.S['default'];
        end;
      end;
      if LObj.Contains('fields') then
      begin
        var LFs := LObj.A['fields'];
        SetLength(ASnapshot.Template.Fields, LFs.Count);
        for var I := 0 to LFs.Count - 1 do
        begin
          var LF := LFs.O[I];
          ASnapshot.Template.Fields[I].Name    := LF.S['name'];
          ASnapshot.Template.Fields[I].Caption := LF.S['caption'];
          ASnapshot.Template.Fields[I].Width   := LF.S['width'];
          ASnapshot.Template.Fields[I].Align   := LF.S['align'];
          ASnapshot.Template.Fields[I].Format  := LF.S['format'];
          ASnapshot.Template.Fields[I].Footer  := LF.S['footer'];
        end;
      end;
    finally
      LObj.Free;
    end;
  end;

  procedure ParseManifest(const AJson: string);
  var
    LObj: TJsonObject;
  begin
    if AJson = '' then
    begin
      Exit;
    end;

    try
      LObj := TJsonObject.Parse(AJson) as TJsonObject;
    except
      { JSON 자체가 깨졌다 — 읽을 방법이 없으므로 그대로 돌아간다. }
      Exit;
    end;

    try
      ASnapshot.DbName    := LObj.S['dbName'];
      ASnapshot.DbDialect := LObj.S['dbDialect'];
      var LDt := LObj.S['generatedAt'];
      if LDt <> '' then
      begin
        try
          ASnapshot.GeneratedAt := ISO8601ToDate(LDt, False);
        except
          { 의도적 무시 — 날짜 하나 때문에 스냅샷 전체를 버리지 않는다.
            해석하지 못하면 GeneratedAt 은 0 으로 남는다. }
        end;
      end;

      if LObj.Contains('paramValues') then
      begin
        var LP := LObj.O['paramValues'];
        if ASnapshot.ParamValues = nil then
          ASnapshot.ParamValues := TDictionary<string, string>.Create;
        for var Pair in LP do
          ASnapshot.ParamValues.AddOrSetValue(Pair.Name, Pair.Value);
      end;
    finally
      LObj.Free;
    end;
  end;

  procedure ParseDataEntry(const AJson: string);
  var
    LObj: TJsonObject;
    LSnap: TReportQuerySnapshot;
  begin
    if AJson = '' then
    begin
      Exit;
    end;

    try
      LObj := TJsonObject.Parse(AJson) as TJsonObject;
    except
      { JSON 자체가 깨졌다 — 읽을 방법이 없으므로 그대로 돌아간다. }
      Exit;
    end;

    try
      LSnap.Id := LObj.S['id'];
      var LCs := LObj.A['columns'];
      SetLength(LSnap.Columns, LCs.Count);
      for var I := 0 to LCs.Count - 1 do
      begin
        LSnap.Columns[I] := LCs.S[I];
      end;

      var LRs := LObj.A['rows'];
      SetLength(LSnap.Rows, LRs.Count);
      for var I := 0 to LRs.Count - 1 do
      begin
        var LRow := LRs.A[I];
        SetLength(LSnap.Rows[I], LRow.Count);
        for var J := 0 to LRow.Count - 1 do
          LSnap.Rows[I][J] := LRow.S[J];
      end;
      SetLength(ASnapshot.AllResults, Length(ASnapshot.AllResults) + 1);
      ASnapshot.AllResults[High(ASnapshot.AllResults)] := LSnap;
    finally
      LObj.Free;
    end;
  end;

begin
  Result := False;
  { 재로드 경로 — out 파라미터가 이미 살아있는 ParamValues 딕셔너리를 들고 있으면
    Default(...) 리셋 전에 해제하지 않으면 누수. }
  if ASnapshot.ParamValues <> nil then
    ASnapshot.ParamValues.Free;

  ASnapshot := Default(TReportSnapshot);
  if not TFile.Exists(APath) then
  begin
    Exit;
  end;

  try
    LZip := TZipFile.Create;
    try
      LZip.Open(APath, zmRead);
      try
        ParseManifest(ReadEntry('manifest.json'));
        ParseTemplate(ReadEntry('template.json'));
        ASnapshot.Html := ReadEntry('result.html');
        for var LName in LZip.FileNames do
          if LName.StartsWith('data/') and LName.EndsWith('.json') then
            ParseDataEntry(ReadEntry(LName));
      finally
        LZip.Close;
      end;
    finally
      LZip.Free;
    end;
    Result := True;
  except
    on E: Exception do Result := False;
  end;
end;

{$ENDREGION}

end.
