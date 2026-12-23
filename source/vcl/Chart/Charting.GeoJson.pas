/// <summary>
///   GeoJSON 파서 — <b>겉모습만 남은 껍데기</b>다. 속은 <c>System.GeoJson</c>(core)이 읽는다.
/// </summary>
/// <remarks>
///   주의: 리더를 두 벌 두면 한쪽만 고쳐지고, 같은 파일이 화면마다 다르게 그려진다.
///   그래서 지도(<c>SCMap.Regions</c>)와 이 유닛 모두 파싱을 <c>System.GeoJson</c> 하나에 맡긴다.
///   <para><c>TChartGeoShapes</c> 의 이름과 시그니처는 그대로다 — 속만 <c>System.GeoJson</c> 이다.</para>
///   <para>주의: <b>여기서는 여전히 바깥 링만</b> 돌려준다 — 차트의 지도 트레이스는 구멍을
///   그리지 않기 때문이다. 구멍이 필요하면 <c>System.GeoJson</c> 을 직접 쓴다.</para>
/// </remarks>
unit Charting.GeoJson;

interface

{$REGION 'uses'}
uses
  System.Types;
{$ENDREGION}

type
  /// <summary>폴리곤 외곽 링 — 각 점은 (X=경도, Y=위도).</summary>
  TChartGeoRing = TArray<TPointF>;

  /// <summary>지도 피처 — 이름 + 외곽 링들(폴리곤 조각별).</summary>
  TChartGeoFeature = record
    Name: string;

    /// <summary>
    ///   행정코드 등 <b>신원</b>이 되는 속성. 없으면 빈 문자열.
    /// </summary>
    /// <remarks>
    ///   주의: 이름으로 짝지으면 「고성군」이 강원·경남에 둘 있고 개편으로 이름이 바뀐다.
    ///   드릴다운처럼 <b>부모-자식을 코드 접두어로 잇는</b> 곳에는 이것이 있어야 한다.
    /// </remarks>
    Code: string;

    Rings: TArray<TChartGeoRing>;
  end;

  /// <summary>GeoJSON 파싱 결과 — 피처 목록 + 경위도 바운드.</summary>
  TChartGeoShapes = class
  strict private
    FFeatures: TArray<TChartGeoFeature>;
    FMinLon: Double;
    FMaxLon: Double;
    FMinLat: Double;
    FMaxLat: Double;
  public
    /// <summary>GeoJSON 문자열을 읽습니다.</summary>
    /// <param name="AGeoJson">GeoJSON 본문.</param>
    constructor Create(const AGeoJson: string);

    /// <summary>피처 수.</summary>
    /// <returns>개수.</returns>
    function Count: Integer;

    /// <summary>피처들.</summary>
    property Features: TArray<TChartGeoFeature> read FFeatures;

    /// <summary>전체 경계.</summary>
    property MinLon: Double read FMinLon;
    /// <summary>전체 경계.</summary>
    property MaxLon: Double read FMaxLon;
    /// <summary>전체 경계.</summary>
    property MinLat: Double read FMinLat;
    /// <summary>전체 경계.</summary>
    property MaxLat: Double read FMaxLat;
  end;

implementation

{$REGION 'uses'}
uses
  System.GeoJson;
{$ENDREGION}

const
  { 이름이 들어 있을 법한 속성들 — 앞에 있는 것부터 본다. }
  NAME_KEYS: array [0 .. 4] of string = ('name', 'NAME', 'NAME_KO', 'NAME_EN', 'ADMIN');

  { 주의: 가장 잔 것부터 본다 — 읍면동 피처에 상위 코드가 함께 담긴 자료에서, 시도 코드를
    먼저 보면 한 시도의 읍면동이 전부 같은 코드가 되어 하나로 뭉친다. }
  CODE_KEYS: array [0 .. 5] of string = (
    'emd_cd', 'sig_cd', 'ctprvn_cd', 'code', 'adm_cd', 'admin_cd');

{$REGION 'TChartGeoShapes'}

constructor TChartGeoShapes.Create(const AGeoJson: string);
begin
  inherited Create;

  var LGeo := TGeoJson.Create(AGeoJson);
  try
    FMinLon := LGeo.MinLon;
    FMaxLon := LGeo.MaxLon;
    FMinLat := LGeo.MinLat;
    FMaxLat := LGeo.MaxLat;

    SetLength(FFeatures, LGeo.Count);

    for var I := 0 to LGeo.Count - 1 do
    begin
      var LF := LGeo.Features[I];
      FFeatures[I].Name := LF.PropAny(NAME_KEYS);
      FFeatures[I].Code := LF.PropAny(CODE_KEYS);

      { 주의: 바깥 링만 옮긴다 — 차트의 지도 트레이스는 구멍을 그리지 않는다.
        구멍까지 필요하면 System.GeoJson 을 직접 쓴다(행정경계가 그렇게 한다). }
      var LN := 0;
      SetLength(FFeatures[I].Rings, Length(LF.Rings));

      for var R := 0 to High(LF.Rings) do
      begin
        if LF.Rings[R].IsHole then
        begin
          Continue;
        end;

        var LSrc := LF.Rings[R].Points;
        var LRing: TChartGeoRing;
        SetLength(LRing, Length(LSrc));
        for var K := 0 to High(LSrc) do
        begin
          LRing[K] := PointF(LSrc[K].Lon, LSrc[K].Lat);
        end;

        FFeatures[I].Rings[LN] := LRing;
        Inc(LN);
      end;

      SetLength(FFeatures[I].Rings, LN);
    end;
  finally
    LGeo.Free;
  end;
end;

function TChartGeoShapes.Count: Integer;
begin
  Result := Length(FFeatures);
end;

{$ENDREGION}

end.
