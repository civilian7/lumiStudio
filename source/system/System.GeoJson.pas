/// <summary>
///   GeoJSON(FeatureCollection) 읽기 — <b>저장소에 하나뿐인</b> 리더.
/// </summary>
/// <remarks>
///   <para>지도·차트·행정경계가 모두 이것을 쓴다. 리더를 두 벌 두면 한쪽만 고쳐지고,
///   같은 파일이 화면마다 다르게 그려진다 — 실제로 그런 상태가 됐다가 합쳤다.</para>
///
///   <para>주의: <b>구멍을 버리지 않는다.</b> GeoJSON 의 <c>Polygon</c> 은 첫 링이 바깥이고
///   나머지가 <b>구멍</b>이다. 구멍을 버리면 어떤 구역이 다른 구역을 둘러싼 자리가
///   메워져, 안쪽 구역이 통째로 가려진다(행정경계에 실제로 있는 모양이다).
///   <see cref="TGeoJsonRing.IsHole"/> 로 갈라 둔다 — 쓰는 쪽이 무시하려면 무시하면 된다.</para>
///
///   <para>주의: <b>속성을 버리지 않는다.</b> 이름만 읽으면 「고성군」이 강원·경남에 둘 있고
///   행정구역 개편으로 이름이 바뀐다. 코드로 짝지어야 하는데 그 코드가 속성에 있다.</para>
///
///   <para>주의: <b>좌표는 Double 이다.</b> 경위도를 Single 로 담으면 소수 여섯째 자리에서
///   흔들려 정점이 1m 안팎으로 떨린다 — 확대하면 경계선이 지글거린다.</para>
///
///   <para>주의: <b>GeoJSON 은 경도가 먼저다</b>(<c>[lon, lat]</c>). 뒤집으면 한국을 읽고도
///   남태평양을 가리키는데, 숫자가 그럴듯해 한참 뒤에야 알아챈다.</para>
/// </remarks>
unit System.GeoJson;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>경위도 한 점.</summary>
  TGeoJsonPoint = record
    /// <summary>경도.</summary>
    Lon: Double;
    /// <summary>위도.</summary>
    Lat: Double;
  end;

  /// <summary>닫힌 고리 하나.</summary>
  TGeoJsonRing = record
    /// <summary>꼭짓점.</summary>
    Points: TArray<TGeoJsonPoint>;

    /// <summary>
    ///   이 링이 <b>구멍</b>인지. <c>Polygon</c> 의 첫 링이 바깥이고 나머지가 구멍입니다.
    /// </summary>
    IsHole: Boolean;

    /// <summary>
    ///   같은 피처 안에서 몇 번째 폴리곤 조각인지(0부터).
    /// </summary>
    /// <remarks>
    ///   주의: <c>MultiPolygon</c> 은 조각마다 자기 바깥 링과 자기 구멍을 갖는다 — 조각 번호가
    ///   없으면 A조각의 구멍이 B조각의 것으로 섞인다(섬이 많은 시군구에서 드러난다).
    /// </remarks>
    Part: Integer;
  end;

  /// <summary>피처 하나 — 속성 + 링들.</summary>
  TGeoJsonFeature = record
    /// <summary>모든 링(바깥·구멍 섞여 있고 <c>IsHole</c> 로 갈립니다).</summary>
    Rings: TArray<TGeoJsonRing>;

    /// <summary>이 피처를 감싸는 경계.</summary>
    MinLon: Double;
    /// <summary>이 피처를 감싸는 경계.</summary>
    MaxLon: Double;
    /// <summary>이 피처를 감싸는 경계.</summary>
    MinLat: Double;
    /// <summary>이 피처를 감싸는 경계.</summary>
    MaxLat: Double;

    /// <summary><c>properties</c> 의 값들(대소문자 무시).</summary>
    Props: TDictionary<string, string>;

    /// <summary>속성 하나를 꺼냅니다.</summary>
    /// <param name="AName">속성 이름(대소문자 무시).</param>
    /// <returns>없으면 빈 문자열.</returns>
    function Prop(const AName: string): string;

    /// <summary>여러 후보 이름 중 <b>먼저 있는</b> 속성을 꺼냅니다.</summary>
    /// <param name="ANames">후보 이름들.</param>
    /// <returns>없으면 빈 문자열.</returns>
    /// <remarks>
    ///   주의: 같은 행정경계인데 코드 속성이 <c>adm_cd</c>·<c>ADM_CD</c>·<c>EMD_CD</c>·<c>code</c>
    ///   로 자료마다 다르다. 쓰는 쪽이 후보를 늘어놓을 수 있어야 한다.
    /// </remarks>
    function PropAny(const ANames: array of string): string;
  end;

  /// <summary>
  ///   GeoJSON <c>FeatureCollection</c> 을 읽은 결과.
  /// </summary>
  TGeoJson = class
  strict private
    FFeatures: TArray<TGeoJsonFeature>;
    FMinLon: Double;
    FMaxLon: Double;
    FMinLat: Double;
    FMaxLat: Double;
    procedure ReadPolygon(AArr: TObject; var AFeature: TGeoJsonFeature; APart: Integer);
    function  ReadRing(AArr: TObject): TArray<TGeoJsonPoint>;
  public
    /// <summary>GeoJSON 문자열을 읽습니다.</summary>
    /// <param name="AGeoJson">GeoJSON 본문. 비었거나 형식이 아니면 결과가 빕니다.</param>
    constructor Create(const AGeoJson: string);
    destructor Destroy; override;

    /// <summary>피처 수.</summary>
    /// <returns>개수.</returns>
    function  Count: Integer;

    /// <summary>피처들.</summary>
    property Features: TArray<TGeoJsonFeature> read FFeatures;

    /// <summary>전체를 감싸는 경계.</summary>
    property MinLon: Double read FMinLon;
    /// <summary>전체를 감싸는 경계.</summary>
    property MaxLon: Double read FMaxLon;
    /// <summary>전체를 감싸는 경계.</summary>
    property MinLat: Double read FMinLat;
    /// <summary>전체를 감싸는 경계.</summary>
    property MaxLat: Double read FMaxLat;
  end;

implementation

{$REGION 'uses'}
uses
  System.Json,
  System.JsonHelpers,
  System.Math;
{$ENDREGION}

{$REGION 'TGeoJsonFeature'}

function TGeoJsonFeature.Prop(const AName: string): string;
begin
  Result := '';
  if not Assigned(Props) then
  begin
    Exit;
  end;

  if not Props.TryGetValue(AName.ToLower, Result) then
  begin
    Result := '';
  end;
end;

function TGeoJsonFeature.PropAny(const ANames: array of string): string;
begin
  for var I := 0 to High(ANames) do
  begin
    Result := Prop(ANames[I]);
    if Result <> '' then
    begin
      Exit;
    end;
  end;

  Result := '';
end;

{$ENDREGION}

{$REGION 'TGeoJson'}

constructor TGeoJson.Create(const AGeoJson: string);
begin
  inherited Create;

  { 주의: 경계 상자는 실제 좌표에서 시작한다 — ±180/±90 으로 두면 투영 좌표(EPSG:5179 의 미터 값 등)나 날짜 변경선을
    넘는 경도에서 최소값이 180·90 에 붙었다. 점이 하나도 없으면 끝에 뒤집힌 상자(180/-180)로 둔다. }
  FMinLon := MaxDouble;
  FMaxLon := -MaxDouble;
  FMinLat := MaxDouble;
  FMaxLat := -MaxDouble;

  if AGeoJson.Trim = '' then
  begin
    Exit;
  end;

  var LRoot := TJsonHelper.TryParseObj(AGeoJson);
  if not Assigned(LRoot) then
  begin
    Exit;
  end;

  try
    var LFeats := LRoot.PathArr('features');
    if not Assigned(LFeats) then
    begin
      Exit;
    end;

    SetLength(FFeatures, LFeats.Count);
    var LN := 0;

    for var I := 0 to LFeats.Count - 1 do
    begin
      // 주의: 원소의 형을 먼저 본다 — 형이 다른 값을 O[]·A[]·F[] 로 꺼내면 System.Json 이 예외를 내, 어긋난 피처 하나가
      //   「형식이 아니면 결과가 빈다」 는 약속을 깨고 생성자 밖으로 터진다.
      if LFeats.Types[I] <> jdtObject then
      begin
        Continue;
      end;

      var LFeat := LFeats.O[I];
      if not Assigned(LFeat) then
      begin
        Continue;
      end;

      var LGeom := LFeat.PathObj('geometry');
      if not Assigned(LGeom) then
      begin
        Continue;
      end;

      var LCoords := LGeom.PathArr('coordinates');
      if not Assigned(LCoords) then
      begin
        Continue;
      end;

      var LType := LGeom.Str('type');

      FFeatures[LN] := Default(TGeoJsonFeature);
      FFeatures[LN].MinLon := MaxDouble;
      FFeatures[LN].MaxLon := -MaxDouble;
      FFeatures[LN].MinLat := MaxDouble;
      FFeatures[LN].MaxLat := -MaxDouble;

      { 속성은 <b>전부</b> 담는다 — 어느 이름이 코드인지는 쓰는 쪽이 안다. }
      FFeatures[LN].Props := TDictionary<string, string>.Create;
      var LProps := LFeat.PathObj('properties');
      if Assigned(LProps) then
      begin
        for var LPair in LProps do
        begin
          // 주의: 객체·배열 값은 글로 꺼낼 수 없어(System.Json 이 예외를 낸다) 담지 않는다 — 속성 하나 때문에 파일 전체를
          //   못 읽는 일이 없게 한다.
          if not (LPair.Value.Typ in [jdtObject, jdtArray]) then
          begin
            FFeatures[LN].Props.AddOrSetValue(LPair.Name.ToLower, LPair.Value.Value);
          end;
        end;
      end;

      if SameText(LType, 'Polygon') then
      begin
        ReadPolygon(LCoords, FFeatures[LN], 0);
      end
      else
      if SameText(LType, 'MultiPolygon') then
      begin
        for var P := 0 to LCoords.Count - 1 do
        begin
          if LCoords.Types[P] = jdtArray then
          begin
            ReadPolygon(LCoords.A[P], FFeatures[LN], P);
          end;
        end;
      end;

      if Length(FFeatures[LN].Rings) = 0 then
      begin
        { 점·선은 여기서 다루지 않는다 — 속성만 만들고 버리면 새므로 지운다. }
        FFeatures[LN].Props.Free;
        FFeatures[LN].Props := nil;
        Continue;
      end;

      if FFeatures[LN].MinLon > FFeatures[LN].MaxLon then
      begin
        FFeatures[LN].MinLon := 180;
        FFeatures[LN].MaxLon := -180;
        FFeatures[LN].MinLat := 90;
        FFeatures[LN].MaxLat := -90;
      end
      else
      begin
        FMinLon := Min(FMinLon, FFeatures[LN].MinLon);
        FMaxLon := Max(FMaxLon, FFeatures[LN].MaxLon);
        FMinLat := Min(FMinLat, FFeatures[LN].MinLat);
        FMaxLat := Max(FMaxLat, FFeatures[LN].MaxLat);
      end;

      Inc(LN);
    end;

    SetLength(FFeatures, LN);
  finally
    LRoot.Free;
  end;
end;

destructor TGeoJson.Destroy;
begin
  for var I := 0 to High(FFeatures) do
  begin
    FFeatures[I].Props.Free;
  end;

  inherited;
end;

function TGeoJson.Count: Integer;
begin
  Result := Length(FFeatures);
end;

function IsNumber(AType: TJsonDataType): Boolean;
begin
  Result := AType in [jdtInt, jdtLong, jdtULong, jdtFloat];
end;

function TGeoJson.ReadRing(AArr: TObject): TArray<TGeoJsonPoint>;
begin
  Result := nil;

  var LArr := AArr as TJsonArray;
  if not Assigned(LArr) then
  begin
    Exit;
  end;

  SetLength(Result, LArr.Count);
  var LN := 0;

  for var I := 0 to LArr.Count - 1 do
  begin
    if LArr.Types[I] <> jdtArray then
    begin
      Continue;
    end;

    var LPair := LArr.A[I];
    if (not Assigned(LPair)) or (LPair.Count < 2) or not IsNumber(LPair.Types[0]) or not IsNumber(LPair.Types[1]) then
    begin
      Continue;
    end;

    { 주의: 경도가 먼저다. }
    Result[LN].Lon := LPair.F[0];
    Result[LN].Lat := LPair.F[1];
    Inc(LN);
  end;

  SetLength(Result, LN);
end;

procedure TGeoJson.ReadPolygon(AArr: TObject; var AFeature: TGeoJsonFeature;
  APart: Integer);
begin
  var LPoly := AArr as TJsonArray;
  if not Assigned(LPoly) then
  begin
    Exit;
  end;

  for var R := 0 to LPoly.Count - 1 do
  begin
    if LPoly.Types[R] <> jdtArray then
    begin
      Continue;
    end;

    var LPts := ReadRing(LPoly.A[R]);
    if Length(LPts) < 3 then
    begin
      Continue;
    end;

    var LIdx := Length(AFeature.Rings);
    SetLength(AFeature.Rings, LIdx + 1);
    AFeature.Rings[LIdx].Points := LPts;

    { 주의: 첫 링이 바깥이고 나머지가 구멍이다 — 이 한 줄이 도넛 모양을 살린다. }
    AFeature.Rings[LIdx].IsHole := R > 0;
    AFeature.Rings[LIdx].Part := APart;

    for var I := 0 to High(LPts) do
    begin
      AFeature.MinLon := Min(AFeature.MinLon, LPts[I].Lon);
      AFeature.MaxLon := Max(AFeature.MaxLon, LPts[I].Lon);
      AFeature.MinLat := Min(AFeature.MinLat, LPts[I].Lat);
      AFeature.MaxLat := Max(AFeature.MaxLat, LPts[I].Lat);
    end;
  end;
end;

{$ENDREGION}

end.
