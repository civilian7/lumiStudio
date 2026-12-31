/// <summary>
///   GeoJSON parser: only a shell that keeps the outward appearance. The inside is read by <c>System.GeoJson</c>
///   (core).
/// </summary>
/// <remarks>
///   Warning: with two readers only one gets fixed, and the same file is drawn differently on different screens.
///   So both the map (<c>SCMap.Regions</c>) and this unit leave parsing to the single <c>System.GeoJson</c>.
///   <para>The names and signatures of <c>TChartGeoShapes</c> are unchanged: only the inside is
///   <c>System.GeoJson</c>.</para>
///   <para>Warning: this still returns only the outer rings, because the chart's map trace does not draw holes. If
///   you need holes, use <c>System.GeoJson</c> directly.</para>
/// </remarks>
unit Charting.GeoJson;

interface

{$REGION 'uses'}
uses
  System.Types;
{$ENDREGION}

type
  /// <summary>Polygon outer ring: each point is (X=longitude, Y=latitude).</summary>
  TChartGeoRing = TArray<TPointF>;

  /// <summary>Map feature: name + outer rings (one per polygon piece).</summary>
  TChartGeoFeature = record
    Name: string;

    /// <summary>
    ///   An attribute that serves as identity, such as an administrative code. An empty string if none.
    /// </summary>
    /// <remarks>
    ///   Warning: pairing by name, there are two '고성군' (in Gangwon and Gyeongnam), and names change on
    ///   reorganization. Places that link parent and child by code prefix, as in drill-down, need this.
    /// </remarks>
    Code: string;

    Rings: TArray<TChartGeoRing>;
  end;

  /// <summary>GeoJSON parsing result: feature list + longitude/latitude bounds.</summary>
  TChartGeoShapes = class
  strict private
    FFeatures: TArray<TChartGeoFeature>;
    FMinLon: Double;
    FMaxLon: Double;
    FMinLat: Double;
    FMaxLat: Double;
  public
    /// <summary>Reads a GeoJSON string.</summary>
    /// <param name="AGeoJson">GeoJSON content.</param>
    constructor Create(const AGeoJson: string);

    /// <summary>Number of features.</summary>
    /// <returns>The count.</returns>
    function Count: Integer;

    /// <summary>The features.</summary>
    property Features: TArray<TChartGeoFeature> read FFeatures;

    /// <summary>Overall bounds.</summary>
    property MinLon: Double read FMinLon;
    /// <summary>Overall bounds.</summary>
    property MaxLon: Double read FMaxLon;
    /// <summary>Overall bounds.</summary>
    property MinLat: Double read FMinLat;
    /// <summary>Overall bounds.</summary>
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
