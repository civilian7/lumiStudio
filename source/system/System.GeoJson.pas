/// <summary>
///   Reading GeoJSON (FeatureCollection): the only reader in the repository.
/// </summary>
/// <remarks>
///   <para>Maps, charts and administrative boundaries all use it. With two readers only one gets fixed and the same
///   file draws differently on different screens.</para>
///
///   <para>Warning: holes are not thrown away. In a GeoJSON <c>Polygon</c> the first ring is the outer one and
///   the rest are holes. Throwing holes away fills the spot where one area surrounds another, and the inner
///   area is completely covered (a shape that really occurs in administrative boundaries). They are marked by
///   <see cref="TGeoJsonRing.IsHole"/>; a user who wants to ignore them can.</para>
///
///   <para>Warning: properties are not thrown away. Reading only the name fails, since '고성군' exists twice, in
///   Gangwon and Gyeongnam, and names change with administrative reorganization. Matching must be by code, and the
///   code is in the properties.</para>
///
///   <para>Warning: coordinates are Double. Holding longitude and latitude in Single wobbles at the sixth
///   decimal place and vertices jitter by about 1m, so boundaries shimmer when zoomed in.</para>
///
///   <para>Warning: GeoJSON puts longitude first (<c>[lon, lat]</c>). Swapped, reading Korea points at the
///   South Pacific, and since the numbers look plausible it is noticed much later.</para>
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
  /// <summary>One longitude/latitude point.</summary>
  TGeoJsonPoint = record
    /// <summary>Longitude.</summary>
    Lon: Double;
    /// <summary>Latitude.</summary>
    Lat: Double;
  end;

  /// <summary>One closed ring.</summary>
  TGeoJsonRing = record
    /// <summary>Vertices.</summary>
    Points: TArray<TGeoJsonPoint>;

    /// <summary>
    ///   Whether this ring is a hole. The first ring of a <c>Polygon</c> is the outer one and the rest holes.
    /// </summary>
    IsHole: Boolean;

    /// <summary>
    ///   Which polygon piece within the same feature this is (from 0).
    /// </summary>
    /// <remarks>
    ///   Warning: in a <c>MultiPolygon</c> each piece has its own outer ring and its own holes. Without the piece number
    ///   the holes of piece A get mixed into piece B (it shows in districts with many islands).
    /// </remarks>
    Part: Integer;
  end;

  /// <summary>One feature: properties + rings.</summary>
  TGeoJsonFeature = record
    /// <summary>All rings (outer and holes mixed, told apart by <c>IsHole</c>).</summary>
    Rings: TArray<TGeoJsonRing>;

    /// <summary>Bounds enclosing this feature.</summary>
    MinLon: Double;
    /// <summary>Bounds enclosing this feature.</summary>
    MaxLon: Double;
    /// <summary>Bounds enclosing this feature.</summary>
    MinLat: Double;
    /// <summary>Bounds enclosing this feature.</summary>
    MaxLat: Double;

    /// <summary>Values of <c>properties</c> (case-insensitive).</summary>
    Props: TDictionary<string, string>;

    /// <summary>Gets one property.</summary>
    /// <param name="AName">Property name (case-insensitive).</param>
    /// <returns>Empty string if absent.</returns>
    function Prop(const AName: string): string;

    /// <summary>Gets the property that exists first among several candidate names.</summary>
    /// <param name="ANames">Candidate names.</param>
    /// <returns>Empty string if none.</returns>
    /// <remarks>
    ///   Warning: for the same administrative boundaries the code property differs by data source: <c>adm_cd</c>,
    ///   <c>ADM_CD</c>, <c>EMD_CD</c>, <c>code</c>. The user must be able to list candidates.
    /// </remarks>
    function PropAny(const ANames: array of string): string;
  end;

  /// <summary>
  ///   Result of reading a GeoJSON <c>FeatureCollection</c>.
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
    /// <summary>Reads a GeoJSON string.</summary>
    /// <param name="AGeoJson">GeoJSON body. The result is empty if it is empty or not in the format.</param>
    constructor Create(const AGeoJson: string);
    destructor Destroy; override;

    /// <summary>Number of features.</summary>
    /// <returns>The count.</returns>
    function  Count: Integer;

    /// <summary>The features.</summary>
    property Features: TArray<TGeoJsonFeature> read FFeatures;

    /// <summary>Bounds enclosing everything.</summary>
    property MinLon: Double read FMinLon;
    /// <summary>Bounds enclosing everything.</summary>
    property MaxLon: Double read FMaxLon;
    /// <summary>Bounds enclosing everything.</summary>
    property MinLat: Double read FMinLat;
    /// <summary>Bounds enclosing everything.</summary>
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
