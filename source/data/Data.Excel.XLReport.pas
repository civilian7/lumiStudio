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
  ///   스칼라 필드 콜백 — 템플릿의 {{name}} 필드 값을 제공
  /// </summary>
  /// <param name="AName">
  ///   필드명
  /// </param>
  /// <param name="AValue">
  ///   반환할 값
  /// </param>
  TXLGetValueProc = reference to procedure(const AName: string; var AValue: Variant);

  /// <summary>
  ///   밴드 행 콜백 — 행 단위로 데이터 제공
  /// </summary>
  /// <param name="ABandName">
  ///   밴드명 (JSON 배열 키)
  /// </param>
  /// <param name="ARowIndex">
  ///   현재 행 인덱스 (0-based)
  /// </param>
  /// <param name="ARow">
  ///   행 데이터 빌더 — 여기에 필드 값을 추가
  /// </param>
  /// <param name="AEof">
  ///   True로 설정하면 반복 종료
  /// </param>
  TXLGetRowProc = reference to procedure(const ABandName: string; ARowIndex: Integer; ARow: TXLReportData; var AEof: Boolean);
  /// <summary>
  ///   리포트 데이터 빌더 — 스칼라 값과 TDataSet을 조합하여 JSON 구성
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
    ///   스칼라 문자열 값 추가
    /// </summary>
    /// <param name="AKey">
    ///   JSON 키
    /// </param>
    /// <param name="AValue">
    ///   문자열 값
    /// </param>
    function Add(const AKey, AValue: string): TXLReportData; overload;

    /// <summary>
    ///   스칼라 정수 값 추가
    /// </summary>
    /// <param name="AKey">
    ///   JSON 키
    /// </param>
    /// <param name="AValue">
    ///   정수 값
    /// </param>
    function Add(const AKey: string; AValue: Integer): TXLReportData; overload;

    /// <summary>
    ///   스칼라 실수 값 추가
    /// </summary>
    /// <param name="AKey">
    ///   JSON 키
    /// </param>
    /// <param name="AValue">
    ///   실수 값
    /// </param>
    function Add(const AKey: string; AValue: Double): TXLReportData; overload;

    /// <summary>
    ///   스칼라 Boolean 값 추가
    /// </summary>
    /// <param name="AKey">
    ///   JSON 키
    /// </param>
    /// <param name="AValue">
    ///   Boolean 값
    /// </param>
    function Add(const AKey: string; AValue: Boolean): TXLReportData; overload;

    /// <summary>
    ///   날짜·시각 값 추가 — 날짜 셀로 들어간다(셀 서식이 날짜가 아니면 날짜 서식을 붙인다)
    /// </summary>
    /// <param name="AKey">
    ///   JSON 키
    /// </param>
    /// <param name="AValue">
    ///   날짜·시각
    /// </param>
    /// <remarks>
    ///   JSON 으로 꺼내면(ToJSON) ISO 글자(yyyy-mm-ddThh:nn:ss)로 보인다.
    /// </remarks>
    function AddDate(const AKey: string; AValue: TDateTime): TXLReportData;

    /// <summary>
    ///   그림 추가 — 서식의 <c>{{img:이름}}</c> 셀에 들어간다
    /// </summary>
    /// <param name="AKey">
    ///   자리표시자 이름
    /// </param>
    /// <param name="AImage">
    ///   그림 파일 내용(PNG·JPEG·GIF·BMP)
    /// </param>
    /// <remarks>
    ///   그림은 셀(병합이면 병합 영역) 안에 비율을 지켜 가운데 맞춘다. 파일 경로나 data: URI 글자를
    ///   <c>Add</c> 로 넣어도 되고, 데이터셋의 BLOB 필드도 그대로 그림이 된다.
    ///   JSON 으로 꺼내면(ToJSON) data: URI 글자로 보인다.
    /// </remarks>
    function AddImage(const AKey: string; const AImage: TBytes): TXLReportData;

    /// <summary>
    ///   JSON 객체 직접 추가 (소유권 이전됨)
    /// </summary>
    /// <param name="AKey">
    ///   JSON 키
    /// </param>
    /// <param name="AValue">
    ///   JSON 값 (소유권 이전)
    /// </param>
    function Add(const AKey: string; AValue: TJsonObject): TXLReportData; overload;
    /// <summary>JSON 배열 직접 추가 (소유권 이전됨)</summary>
    function Add(const AKey: string; AValue: TJsonArray): TXLReportData; overload;

    /// <summary>
    ///   TDataSet을 밴드 데이터로 추가 — 생성할 때 처음부터 끝까지 바로 읽는다(JSON 으로 옮기지 않는다)
    /// </summary>
    /// <param name="AKey">
    ///   템플릿의 밴드 이름
    /// </param>
    /// <param name="ADataSet">
    ///   데이터셋. 생성이 끝나면 원래 위치로 돌아간다
    /// </param>
    /// <remarks>
    ///   주의: 데이터셋을 이 자리에서 복사하지 않는다 — Generate 를 부를 때까지 열어 두어야 한다.
    ///   지금 내용을 떠 두려면 <c>TXLReport.DataSetToJsonArray</c> 로 배열을 만들어 Add 한다.
    ///   마스터-상세로 묶은 상세 데이터셋을 이름으로 추가하고 마스터 밴드 안에 그 이름의 밴드를 두면,
    ///   마스터 행마다 그 행의 상세가 나온다.
    /// </remarks>
    function AddDataSet(const AKey: string; ADataSet: TDataSet): TXLReportData;

    /// <summary>
    ///   TDataSet의 현재 레코드를 중첩 객체로 추가
    /// </summary>
    /// <param name="AKey">
    ///   JSON 키
    /// </param>
    /// <param name="ADataSet">
    ///   데이터셋 (현재 레코드만)
    /// </param>
    function AddRecord(const AKey: string; ADataSet: TDataSet): TXLReportData;

    /// <summary>
    ///   내부 JSON 객체 반환 (소유권 유지)
    /// </summary>
    /// <remarks>
    ///   주의: AddDataSet 으로 넣은 데이터셋은 이때 배열로 떠서 JSON 에 넣는다 — 그 뒤로는 데이터셋을 다시 읽지 않는다.
    /// </remarks>
    function ToJSON: TJsonObject;

    /// <summary>
    ///   JSON 문자열로 직렬화
    /// </summary>
    function ToJsonString: string;
  end;

  /// <summary>
  ///   Excel 템플릿 + JSON 데이터 → 완성된 .xlsx 생성 엔진
  /// </summary>
  TXLReport = class
  private
    FTemplatePath: string;
    FOutputPath: string;
    class function ParseJson(const AJsonData: string): TJsonObject; static;
  public
    constructor Create;

    /// <summary>
    ///   JSON 문자열로 리포트 생성
    /// </summary>
    /// <param name="AJsonData">
    ///   JSON 문자열
    /// </param>
    procedure Generate(const AJsonData: string); overload;

    /// <summary>
    ///   TJSONObject로 리포트 생성
    /// </summary>
    /// <param name="AJsonObject">
    ///   JSON 객체 (소유권 이전 없음)
    /// </param>
    procedure Generate(AJsonObject: TJsonObject); overload;

    /// <summary>
    ///   TXLReportData로 리포트 생성
    /// </summary>
    /// <param name="AData">
    ///   데이터 빌더 (소유권 이전 없음)
    /// </param>
    procedure Generate(AData: TXLReportData); overload;

    /// <summary>
    ///   JSON 파일로 리포트 생성
    /// </summary>
    /// <param name="AJsonFilePath">
    ///   JSON 파일 경로
    /// </param>
    procedure GenerateFromFile(const AJsonFilePath: string); overload;

    /// <summary>
    ///   템플릿 + JSON 문자열 → 출력 파일 (인스턴스 불필요)
    /// </summary>
    class procedure Generate(const ATemplatePath, AJsonData, AOutputPath: string); overload; static;

    /// <summary>
    ///   템플릿 + TJSONObject → 출력 파일 (인스턴스 불필요)
    /// </summary>
    class procedure Generate(const ATemplatePath: string; AJsonObject: TJsonObject; const AOutputPath: string); overload; static;

    /// <summary>
    ///   템플릿 + TXLReportData → 출력 파일 (인스턴스 불필요)
    /// </summary>
    class procedure Generate(const ATemplatePath: string; AData: TXLReportData; const AOutputPath: string); overload; static;

    /// <summary>
    ///   템플릿 + JSON 파일 → 출력 파일 (인스턴스 불필요)
    /// </summary>
    class procedure GenerateFromFile(const ATemplatePath, AJsonFilePath, AOutputPath: string); overload; static;

    /// <summary>
    ///   콜백 기반 리포트 생성 — 템플릿을 스캔하고 필드/밴드별로 콜백 호출
    /// </summary>
    /// <param name="ATemplatePath">
    ///   템플릿 .xlsx 경로
    /// </param>
    /// <param name="AOutputPath">
    ///   출력 .xlsx 경로
    /// </param>
    /// <param name="AOnGetValue">
    ///   스칼라 필드 콜백
    /// </param>
    /// <param name="AOnGetRow">
    ///   밴드 행 콜백
    /// </param>
    class procedure Generate(const ATemplatePath, AOutputPath: string;
      AOnGetValue: TXLGetValueProc; AOnGetRow: TXLGetRowProc); overload; static;

    /// <summary>
    ///   템플릿 스캔 — 필드명/밴드명 반환
    /// </summary>
    /// <param name="ATemplatePath">
    ///   템플릿 .xlsx 경로
    /// </param>
    /// <param name="AFields">
    ///   출력: 루트 필드명 목록
    /// </param>
    /// <param name="ABands">
    ///   출력: 밴드명 → 필드명 목록 맵
    /// </param>
    class procedure ScanTemplate(const ATemplatePath: string; out AFields: TArray<string>; out ABands: TJsonObject);

    /// <summary>
    ///   엔진 버전
    /// </summary>
    class function Version: string;

    /// <summary>
    ///   TDataSet → JSON 배열 변환 유틸리티
    /// </summary>
    /// <param name="ADataSet">
    ///   변환할 데이터셋
    /// </param>
    /// <returns>
    ///   JSON 배열 문자열
    /// </returns>
    class procedure DataSetToJsonArray(ADataSet: TDataSet; const AArr: TJsonArray);

    /// <summary>
    ///   TDataSet의 현재 레코드 → JSON 객체 변환 유틸리티
    /// </summary>
    /// <param name="ADataSet">
    ///   변환할 데이터셋 (현재 레코드)
    /// </param>
    /// <returns>
    ///   JSON 객체
    /// </returns>
    class procedure RecordToJsonObject(ADataSet: TDataSet; const AObj: TJsonObject);

    /// <summary>
    ///   템플릿 .xlsx 파일 경로
    /// </summary>
    property TemplatePath: string read FTemplatePath write FTemplatePath;
    /// <summary>
    ///   출력 .xlsx 파일 경로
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
