unit Data.Excel.XLReport;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Json,
  System.JsonHelpers,
  Data.DB,
  Data.Excel.XLReport.Types;
{$ENDREGION}

resourcestring
  SXLRJsonParse = 'JSON 을 읽을 수 없습니다';

type
  TXLReportData = class;

  /// <summary>
  ///   Scalar field callback — provides the value of a {{name}} field of the template
  /// </summary>
  /// <param name="AName">
  ///   Field name
  /// </param>
  /// <param name="AValue">
  ///   Value to return
  /// </param>
  TXLGetValueProc = reference to procedure(const AName: string; var AValue: Variant);

  /// <summary>
  ///   Band row callback — provides data row by row
  /// </summary>
  /// <param name="ABandName">
  ///   Band name (JSON array key)
  /// </param>
  /// <param name="ARowIndex">
  ///   Current row index (0-based)
  /// </param>
  /// <param name="ARow">
  ///   Row data builder — add field values here
  /// </param>
  /// <param name="AEof">
  ///   Set to True to end the repetition
  /// </param>
  TXLGetRowProc = reference to procedure(const ABandName: string; ARowIndex: Integer; ARow: TXLReportData; var AEof: Boolean);
  /// <summary>
  ///   Report data builder — composes JSON by combining scalar values and TDataSet
  /// </summary>
  /// <remarks>
  ///   var LData := TXLReportData.Create;
  ///   try
  ///     LData.Add('company', '주식회사 ABC');
  ///     LData.Add('total', 350);
  ///     LData.AddDataSet('customers', qryCustomers);
  ///     TXLReport.Generate('template.xlsx', LData, 'output.xlsx');
  ///   finally
  ///     LData.Free;
  ///   end;
  /// </remarks>
  TXLReportData = class
  private
    FJson: TJsonObject;
    FDataSets: TList<TPair<string, TDataSet>>;
    FDates: TDictionary<string, TDateTime>;
    FImages: TDictionary<string, TBytes>;
    class procedure FieldToJson(AField: TField; const AObj: TJsonObject;
      const AKey: string); static;
    procedure MaterializeDataSets;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   Adds a scalar string value
    /// </summary>
    /// <param name="AKey">
    ///   JSON key
    /// </param>
    /// <param name="AValue">
    ///   String value
    /// </param>
    function Add(const AKey, AValue: string): TXLReportData; overload;

    /// <summary>
    ///   Adds a scalar integer value
    /// </summary>
    /// <param name="AKey">
    ///   JSON key
    /// </param>
    /// <param name="AValue">
    ///   Integer value
    /// </param>
    function Add(const AKey: string; AValue: Integer): TXLReportData; overload;

    /// <summary>
    ///   Adds a scalar real value
    /// </summary>
    /// <param name="AKey">
    ///   JSON key
    /// </param>
    /// <param name="AValue">
    ///   Real value
    /// </param>
    function Add(const AKey: string; AValue: Double): TXLReportData; overload;

    /// <summary>
    ///   Adds a scalar Boolean value
    /// </summary>
    /// <param name="AKey">
    ///   JSON key
    /// </param>
    /// <param name="AValue">
    ///   Boolean value
    /// </param>
    function Add(const AKey: string; AValue: Boolean): TXLReportData; overload;

    /// <summary>
    ///   Adds a date/time value — it goes into a date cell (a date format is applied if the cell format is not a
    ///   date)
    /// </summary>
    /// <param name="AKey">
    ///   JSON key
    /// </param>
    /// <param name="AValue">
    ///   Date/time
    /// </param>
    /// <remarks>
    ///   Taken out as JSON (ToJSON), it shows as ISO text (yyyy-mm-ddThh:nn:ss).
    /// </remarks>
    function AddDate(const AKey: string; AValue: TDateTime): TXLReportData;

    /// <summary>
    ///   Adds a picture — goes into the <c>{{img:name}}</c> cell of the form
    /// </summary>
    /// <param name="AKey">
    ///   Placeholder name
    /// </param>
    /// <param name="AImage">
    ///   Picture file content (PNG, JPEG, GIF, BMP)
    /// </param>
    /// <remarks>
    ///   The picture is centered inside the cell (the merged area if merged) with the aspect ratio kept. A file path
    ///   or data: URI text may also be put in with <c>Add</c>, and a BLOB field of a dataset becomes a picture as is.
    ///   Taken out as JSON (ToJSON), it shows as data: URI text.
    /// </remarks>
    function AddImage(const AKey: string; const AImage: TBytes): TXLReportData;

    /// <summary>
    ///   Adds a JSON object directly (ownership is transferred)
    /// </summary>
    /// <param name="AKey">
    ///   JSON key
    /// </param>
    /// <param name="AValue">
    ///   JSON value (ownership transferred)
    /// </param>
    function Add(const AKey: string; AValue: TJsonObject): TXLReportData; overload;
    /// <summary>Adds a JSON array directly (ownership is transferred)</summary>
    function Add(const AKey: string; AValue: TJsonArray): TXLReportData; overload;

    /// <summary>
    ///   Adds a TDataSet as band data — read directly from start to end at generation (not converted to JSON)
    /// </summary>
    /// <param name="AKey">
    ///   Band name of the template
    /// </param>
    /// <param name="ADataSet">
    ///   Dataset. It returns to the original position when generation is finished
    /// </param>
    /// <remarks>
    ///   Warning: the dataset is not copied here — it must stay open until Generate is called.
    ///   To capture the current content now, make an array with <c>TXLReport.DataSetToJsonArray</c> and Add it.
    ///   If a detail dataset linked master-detail is added by name and a band of that name is placed inside the
    ///   master band, each master row shows that row's details.
    /// </remarks>
    function AddDataSet(const AKey: string; ADataSet: TDataSet): TXLReportData;

    /// <summary>
    ///   Adds the current record of a TDataSet as a nested object
    /// </summary>
    /// <param name="AKey">
    ///   JSON key
    /// </param>
    /// <param name="ADataSet">
    ///   Dataset (current record only)
    /// </param>
    function AddRecord(const AKey: string; ADataSet: TDataSet): TXLReportData;

    /// <summary>
    ///   Returns the internal JSON object (ownership is kept)
    /// </summary>
    /// <remarks>
    ///   Warning: datasets added with AddDataSet are captured as arrays and put into the JSON at this point — after
    ///   that the datasets are not read again.
    /// </remarks>
    function ToJSON: TJsonObject;

    /// <summary>
    ///   Serializes to a JSON string
    /// </summary>
    function ToJsonString: string;
  end;

  /// <summary>
  ///   Engine that generates a finished .xlsx from an Excel template + JSON data
  /// </summary>
  TXLReport = class
  private
    FTemplatePath: string;
    FOutputPath: string;
    class function ParseJson(const AJsonData: string): TJsonObject; static;
  public
    constructor Create;

    /// <summary>
    ///   Generates a report from a JSON string
    /// </summary>
    /// <param name="AJsonData">
    ///   JSON string
    /// </param>
    procedure Generate(const AJsonData: string); overload;

    /// <summary>
    ///   Generates a report from a TJSONObject
    /// </summary>
    /// <param name="AJsonObject">
    ///   JSON object (no ownership transfer)
    /// </param>
    procedure Generate(AJsonObject: TJsonObject); overload;

    /// <summary>
    ///   Generates a report from a TXLReportData
    /// </summary>
    /// <param name="AData">
    ///   Data builder (no ownership transfer)
    /// </param>
    procedure Generate(AData: TXLReportData); overload;

    /// <summary>
    ///   Generates a report from a JSON file
    /// </summary>
    /// <param name="AJsonFilePath">
    ///   JSON file path
    /// </param>
    procedure GenerateFromFile(const AJsonFilePath: string); overload;

    /// <summary>
    ///   Template + JSON string -> output file (no instance needed)
    /// </summary>
    class procedure Generate(const ATemplatePath, AJsonData, AOutputPath: string); overload; static;

    /// <summary>
    ///   Template + TJSONObject -> output file (no instance needed)
    /// </summary>
    class procedure Generate(const ATemplatePath: string; AJsonObject: TJsonObject; const AOutputPath: string); overload; static;

    /// <summary>
    ///   Template + TXLReportData -> output file (no instance needed)
    /// </summary>
    class procedure Generate(const ATemplatePath: string; AData: TXLReportData; const AOutputPath: string); overload; static;

    /// <summary>
    ///   Template + JSON file -> output file (no instance needed)
    /// </summary>
    class procedure GenerateFromFile(const ATemplatePath, AJsonFilePath, AOutputPath: string); overload; static;

    /// <summary>
    ///   Callback-based report generation — scans the template and calls the callbacks per field and band
    /// </summary>
    /// <param name="ATemplatePath">
    ///   Template .xlsx path
    /// </param>
    /// <param name="AOutputPath">
    ///   Output .xlsx path
    /// </param>
    /// <param name="AOnGetValue">
    ///   Scalar field callback
    /// </param>
    /// <param name="AOnGetRow">
    ///   Band row callback
    /// </param>
    class procedure Generate(const ATemplatePath, AOutputPath: string;
      AOnGetValue: TXLGetValueProc; AOnGetRow: TXLGetRowProc); overload; static;

    /// <summary>
    ///   Scans a template — returns field names and band names
    /// </summary>
    /// <param name="ATemplatePath">
    ///   Template .xlsx path
    /// </param>
    /// <param name="AFields">
    ///   Output: list of root field names
    /// </param>
    /// <param name="ABands">
    ///   Output: map of band name -> field name list
    /// </param>
    class procedure ScanTemplate(const ATemplatePath: string; out AFields: TArray<string>; out ABands: TJsonObject);

    /// <summary>
    ///   Engine version
    /// </summary>
    class function Version: string;

    /// <summary>
    ///   TDataSet -> JSON array conversion utility
    /// </summary>
    /// <param name="ADataSet">
    ///   Dataset to convert
    /// </param>
    /// <returns>
    ///   JSON array string
    /// </returns>
    class procedure DataSetToJsonArray(ADataSet: TDataSet; const AArr: TJsonArray);

    /// <summary>
    ///   Utility converting the current record of a TDataSet -> JSON object
    /// </summary>
    /// <param name="ADataSet">
    ///   Dataset to convert (current record)
    /// </param>
    /// <returns>
    ///   JSON object
    /// </returns>
    class procedure RecordToJsonObject(ADataSet: TDataSet; const AObj: TJsonObject);

    /// <summary>
    ///   Template .xlsx file path
    /// </summary>
    property TemplatePath: string read FTemplatePath write FTemplatePath;
    /// <summary>
    ///   Output .xlsx file path
    /// </summary>
    property OutputPath: string read FOutputPath write FOutputPath;
  end;

implementation

{$REGION 'uses'}
uses
  System.Variants,
  System.DateUtils,
  System.IOUtils,
  System.NetEncoding,
  Data.Excel.XLReport.Engine,
  System.Lang;

type
  /// <summary>TXLReportData 를 엔진의 값 자리로 — 날짜·그림, 데이터셋, JSON 순으로 찾는다.</summary>
  TReportDataScope = class(TInterfacedObject, IXLScope)
  strict private
    FData: TXLReportData;
    FJson: IXLScope;
  public
    constructor Create(AData: TXLReportData);
    function TryGetValue(const APath: string; out AValue: TXLValue): Boolean;
    function TryGetList(const APath: string; out AList: IXLList): Boolean;
  end;

constructor TReportDataScope.Create(AData: TXLReportData);
begin
  inherited Create;
  FData := AData;
  FJson := XLJsonScope(AData.FJson);
end;

function TReportDataScope.TryGetValue(const APath: string; out AValue: TXLValue): Boolean;
begin
  var LDate: TDateTime;
  if FData.FDates.TryGetValue(APath, LDate) then
  begin
    AValue := TXLValue.FromDate(LDate);
    Exit(True);
  end;

  var LImage: TBytes;
  if FData.FImages.TryGetValue(APath, LImage) then
  begin
    AValue := TXLValue.FromBytes(LImage);
    Exit(True);
  end;

  Result := FJson.TryGetValue(APath, AValue);
end;

function TReportDataScope.TryGetList(const APath: string; out AList: IXLList): Boolean;
begin
  for var LPair in FData.FDataSets do
  begin
    if LPair.Key = APath then
    begin
      AList := XLDataSetList(LPair.Value);
      Exit(True);
    end;
  end;

  Result := FJson.TryGetList(APath, AList);
end;
{$ENDREGION}

{$REGION 'TXLReportData'}
constructor TXLReportData.Create;
begin
  inherited;
  FJson := TJsonObject.Create;
  FDataSets := TList<TPair<string, TDataSet>>.Create;
  FDates := TDictionary<string, TDateTime>.Create;
  FImages := TDictionary<string, TBytes>.Create;
end;

destructor TXLReportData.Destroy;
begin
  FImages.Free;
  FDates.Free;
  FDataSets.Free;
  FJson.Free;
  inherited;
end;

procedure TXLReportData.MaterializeDataSets;
begin
  for var LPair in FDataSets do
  begin
    FJson.Remove(LPair.Key);
    TXLReport.DataSetToJsonArray(LPair.Value, FJson.A[LPair.Key]);
  end;

  FDataSets.Clear;
end;

{ 주의: 값을 만들어 돌려주지 않고 받는 객체에 쓴다 — System.Json 은 홑값을 객체로 들고 있지 않다.
  null 은 키를 만들지 않는 것으로 갈음한다(읽는 쪽이 없는 키를 빈 값으로 본다). }
class procedure TXLReportData.FieldToJson(AField: TField; const AObj: TJsonObject;
  const AKey: string);
begin
  if AField.IsNull then
    Exit;

  case AField.DataType of
    ftSmallint, ftInteger, ftWord, ftAutoInc, ftShortint, ftByte:
      AObj.I[AKey] := AField.AsInteger;

    ftLargeint:
      AObj.L[AKey] := AField.AsLargeInt;

    ftCurrency, ftBCD, ftFMTBcd:
      begin
        // JSON 의 수는 Double 로 읽힌다 — 15자리를 넘으면 글로 넘겨 끝자리를 지킨다(엔진은 글자 셀에 적는다).
        var LValue := TXLValue.FromDecimal(AField.AsDecimal);
        if LValue.Kind = xvDecimal then
        begin
          AObj.S[AKey] := LValue.Str;
        end
        else
        begin
          AObj.F[AKey] := LValue.Num;
        end;
      end;

    ftFloat, ftExtended, ftSingle:
      AObj.F[AKey] := AField.AsFloat;

    ftBoolean:
      AObj.B[AKey] := AField.AsBoolean;

    ftDate:
      AObj.S[AKey] := FormatDateTime('yyyy-mm-dd', AField.AsDateTime);

    ftTime:
      AObj.S[AKey] := FormatDateTime('hh:nn:ss', AField.AsDateTime);

    ftDateTime, ftTimeStamp:
      AObj.S[AKey] := FormatDateTime('yyyy-mm-dd hh:nn:ss', AField.AsDateTime);
  else
    AObj.S[AKey] := AField.AsString;
  end;
end;

function TXLReportData.Add(const AKey, AValue: string): TXLReportData;
begin
  FJson.S[AKey] := AValue;
  Result := Self;
end;

function TXLReportData.Add(const AKey: string; AValue: Integer): TXLReportData;
begin
  FJson.F[AKey] := AValue;
  Result := Self;
end;

function TXLReportData.Add(const AKey: string; AValue: Double): TXLReportData;
begin
  FJson.F[AKey] := AValue;
  Result := Self;
end;

function TXLReportData.Add(const AKey: string; AValue: Boolean): TXLReportData;
begin
  FJson.B[AKey] := AValue;
  Result := Self;
end;

function TXLReportData.AddDate(const AKey: string; AValue: TDateTime): TXLReportData;
begin
  FDates.AddOrSetValue(AKey, AValue);
  FJson.S[AKey] := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', AValue, TFormatSettings.Invariant);
  Result := Self;
end;

function TXLReportData.AddImage(const AKey: string; const AImage: TBytes): TXLReportData;
begin
  FImages.AddOrSetValue(AKey, AImage);
  var LEncoding := TBase64Encoding.Create(0);
  try
    FJson.S[AKey] := 'data:image;base64,' + LEncoding.EncodeBytesToString(AImage);
  finally
    LEncoding.Free;
  end;

  Result := Self;
end;

function TXLReportData.Add(const AKey: string; AValue: TJsonObject): TXLReportData;
begin
  FJson.O[AKey] := AValue;   { 소유가 넘어간다 }
  Result := Self;
end;

function TXLReportData.Add(const AKey: string; AValue: TJsonArray): TXLReportData;
begin
  FJson.A[AKey] := AValue;   { 소유가 넘어간다 }
  Result := Self;
end;

function TXLReportData.AddDataSet(const AKey: string; ADataSet: TDataSet): TXLReportData;
begin
  for var I := FDataSets.Count - 1 downto 0 do
  begin
    if FDataSets[I].Key = AKey then
    begin
      FDataSets.Delete(I);
    end;
  end;

  FDataSets.Add(TPair<string, TDataSet>.Create(AKey, ADataSet));
  Result := Self;
end;

function TXLReportData.AddRecord(const AKey: string; ADataSet: TDataSet): TXLReportData;
begin
  TXLReport.RecordToJsonObject(ADataSet, FJson.O[AKey]);
  Result := Self;
end;

function TXLReportData.ToJSON: TJsonObject;
begin
  MaterializeDataSets;
  Result := FJson;
end;

function TXLReportData.ToJsonString: string;
begin
  Result := ToJSON.ToJSON;
end;

// ============================================================================
// TXLReport
// ============================================================================

{$ENDREGION}

{$REGION 'TXLReport'}
constructor TXLReport.Create;
begin
  inherited;
end;

class function TXLReport.ParseJson(const AJsonData: string): TJsonObject;
begin
  Result := TJsonHelper.TryParseObj(AJsonData);
  if Result = nil then
  begin
    raise EXLReportException.Create(xreJsonParseFailed, SXLRJsonParse);
  end;
end;

// --- DataSet 변환 유틸리티 ---

class procedure TXLReport.RecordToJsonObject(ADataSet: TDataSet; const AObj: TJsonObject);
begin
  for var I := 0 to ADataSet.FieldCount - 1 do
    TXLReportData.FieldToJson(ADataSet.Fields[I], AObj, ADataSet.Fields[I].FieldName);
end;

class procedure TXLReport.DataSetToJsonArray(ADataSet: TDataSet; const AArr: TJsonArray);
begin

  var LBookmark := ADataSet.Bookmark;
  ADataSet.DisableControls;
  try
    ADataSet.First;
    while not ADataSet.Eof do
    begin
      RecordToJsonObject(ADataSet, AArr.AddObject);
      ADataSet.Next;
    end;
  finally
    ADataSet.Bookmark := LBookmark;
    ADataSet.EnableControls;
  end;
end;

// --- 인스턴스 메서드 ---

procedure TXLReport.Generate(const AJsonData: string);
begin
  Generate(FTemplatePath, AJsonData, FOutputPath);
end;

procedure TXLReport.Generate(AJsonObject: TJsonObject);
begin
  Generate(FTemplatePath, AJsonObject, FOutputPath);
end;

procedure TXLReport.Generate(AData: TXLReportData);
begin
  Generate(FTemplatePath, AData, FOutputPath);
end;

procedure TXLReport.GenerateFromFile(const AJsonFilePath: string);
begin
  GenerateFromFile(FTemplatePath, AJsonFilePath, FOutputPath);
end;

// --- class 메서드 (인스턴스 불필요) ---

class procedure TXLReport.Generate(const ATemplatePath, AJsonData, AOutputPath: string);
begin
  var LJson := ParseJson(AJsonData);
  try
    Generate(ATemplatePath, LJson, AOutputPath);
  finally
    LJson.Free;
  end;
end;

class procedure TXLReport.Generate(const ATemplatePath: string; AJsonObject: TJsonObject; const AOutputPath: string);
begin
  TXLReportEngine.Generate(ATemplatePath, AOutputPath, XLJsonScope(AJsonObject));
end;

class procedure TXLReport.Generate(const ATemplatePath: string; AData: TXLReportData; const AOutputPath: string);
begin
  TXLReportEngine.Generate(ATemplatePath, AOutputPath, TReportDataScope.Create(AData));
end;

class procedure TXLReport.GenerateFromFile(const ATemplatePath, AJsonFilePath, AOutputPath: string);
begin
  var LText: string;
  try
    LText := TFile.ReadAllText(AJsonFilePath, TEncoding.UTF8);
  except
    on E: Exception do
    begin
      raise EXLReportException.Create(xreJsonParseFailed, E.Message);
    end;
  end;

  Generate(ATemplatePath, LText, AOutputPath);
end;

class procedure TXLReport.ScanTemplate(const ATemplatePath: string;
  out AFields: TArray<string>;
  out ABands: TJsonObject);
begin
  var LBands: TArray<TXLBandFields>;
  TXLReportEngine.Scan(ATemplatePath, AFields, LBands);
  ABands := TJsonObject.Create;
  for var LBand in LBands do
  begin
    var LArr := ABands.A[LBand.Key];
    for var LField in LBand.Value do
    begin
      LArr.Add(LField);
    end;
  end;
end;

class procedure TXLReport.Generate(const ATemplatePath, AOutputPath: string;
  AOnGetValue: TXLGetValueProc; AOnGetRow: TXLGetRowProc);
begin
  // 1. 템플릿 스캔
  var LFields: TArray<string>;
  var LBands: TJsonObject;
  ScanTemplate(ATemplatePath, LFields, LBands);
  try
    var LData := TXLReportData.Create;
    try
      // 2. 스칼라 필드 콜백 호출
      if Assigned(AOnGetValue) then
      begin
        for var LField in LFields do
        begin
          var LValue: Variant := Unassigned;
          AOnGetValue(LField, LValue);
          if not VarIsEmpty(LValue) and not VarIsNull(LValue) then
          begin
            case VarType(LValue) and varTypeMask of
              varSmallint, varInteger, varShortInt, varByte, varWord, varLongWord:
                LData.Add(LField, Integer(LValue));
              varInt64, varUInt64:
                LData.Add(LField, Double(Int64(LValue)));
              varSingle, varDouble, varCurrency:
                LData.Add(LField, Double(LValue));
              varBoolean:
                LData.Add(LField, Boolean(LValue));
              varDate:
                LData.AddDate(LField, VarToDateTime(LValue));
            else
              LData.Add(LField, VarToStr(LValue));
            end;
          end;
        end;
      end;

      // 3. 밴드 행 콜백 호출
      if Assigned(AOnGetRow) then
      begin
        for var LPair in LBands do
        begin
          var LBandName := LPair.Name;
          var LArray := TJsonArray.Create;
          { LArray 소유권을 즉시 확보 — 행 채우기 루프 중 예외 발생 시
            LData.Add 전이므로 누수. try/except 로 보호하여 누수 방지. }
          try
            var LRowIndex := 0;
            var LEof := False;
            while not LEof do
            begin
              var LRow := TXLReportData.Create;
              try
                AOnGetRow(LBandName, LRowIndex, LRow, LEof);
                if not LEof then
                  LArray.Add(LRow.ToJSON.Clone);
              finally
                LRow.Free;
              end;
              Inc(LRowIndex);
            end;

            LData.Add(LBandName, LArray);
          except
            LArray.Free;
            raise;
          end;
        end;
      end;

      // 4. 생성
      Generate(ATemplatePath, LData, AOutputPath);
    finally
      LData.Free;
    end;
  finally
    LBands.Free;
  end;
end;

class function TXLReport.Version: string;
begin
  Result := '2.0';
end;

{$ENDREGION}

var
  XLReportResStrings: array[0..0] of TResStringItem;

initialization
  XLReportResStrings[0].Res := @SXLRJsonParse; XLReportResStrings[0].Name := 'SXLRJsonParse';
  RegisterLangStrings('Data.Excel.XLReport', XLReportResStrings);

finalization
  UnregisterLangStrings(XLReportResStrings);

end.
