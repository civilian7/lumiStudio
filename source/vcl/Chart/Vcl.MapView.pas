/// <summary>
///   지도 뷰 — GeoJSON 도형을 그리고 <b>끌어 옮기고 확대·축소</b>하며, 그 위에 표식을 얹는다.
/// </summary>
/// <remarks>
///   행정구역·권역별 데이터를 지도에 올려 보는 자리다.
///   <para>주의: <b>타일을 내려받지 않는다</b>(오프라인 벡터 지도다). 온라인 타일 지도는 네트워크·
///   디스크 캐시·타일 서버 이용약관이 함께 따라오는 별개의 물건이라 여기에 섞지 않았다.
///   경계선 데이터(GeoJSON)만 있으면 어디서도 같은 그림이 나온다.</para>
///   <para>주의: 파싱은 <c>TChartGeoShapes</c>(Chart)를 그대로 쓴다 — GeoJSON 리더를 두 벌 두지 않는다.
///   그래서 이 유닛은 controls 가 아니라 <b>Chart 패키지</b>에 있다.</para>
/// </remarks>
unit Vcl.MapView;

interface

{$REGION 'uses'}
uses
  Vcl.ActionTargets,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  System.Generics.Defaults,
  Winapi.Windows,   { VK_* · DLGC_WANTARROWS }
  Winapi.Messages,
  Vcl.Controls,
  Charting.GeoJson,
  Vcl.Canvas,       { TColorArgb — 패스 API 가 받는 색 타입 }
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Color;  { IAccessibleControl — 접근성 계약 }
{$ENDREGION}

type
  /// <summary>지도 위의 표식 하나.</summary>
  TMapMarker = record
    /// <summary>경도.</summary>
    Lon: Double;
    /// <summary>위도.</summary>
    Lat: Double;
    /// <summary>표식 옆에 적을 글(비우면 점만).</summary>
    Caption: string;
    /// <summary>표식 색. <c>clNone</c> 이면 테마 강조색.</summary>
    Color: TColor;
  end;

  /// <summary>지도 위의 표식 하나 — <c>.dfm</c> 에 담기는 컬렉션 항목.</summary>
  /// <remarks>
  ///   주의: <c>SCMap</c> 의 <c>TMapMarker</c>(타일 지도)와 이름을 가르려고 <c>View</c> 를 붙였다 —
  ///   두 유닛을 함께 쓰는 폼이 있다.
  /// </remarks>
  TMapViewMarker = class(TCollectionItem)
  private
    FCaption: string;
    FColor: TColor;
    FLat: Double;
    FLon: Double;
    procedure SetCaption(const AValue: string);
    procedure SetColor(AValue: TColor);
    procedure SetLat(AValue: Double);
    procedure SetLon(AValue: Double);
  public
    /// <summary>색을 <c>clNone</c>(테마 강조색)으로 두고 만든다.</summary>
    /// <param name="ACollection">담길 목록.</param>
    constructor Create(ACollection: TCollection); override;
    /// <summary>다른 표식의 자리·글·색을 복사한다.</summary>
    /// <param name="ASource">원본.</param>
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>경도.</summary>
    property Lon: Double read FLon write SetLon;
    /// <summary>위도.</summary>
    property Lat: Double read FLat write SetLat;
    /// <summary>표식 옆에 적을 글(비우면 점만).</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>표식 색. <c>clNone</c>(기본)이면 테마 강조색.</summary>
    property Color: TColor read FColor write SetColor default clNone;
  end;

  /// <summary>지도 표식 목록. 항목이 바뀌면 지도를 다시 그린다.</summary>
  TMapViewMarkers = class(TOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TMapViewMarker;
  protected
    /// <summary>항목이 바뀌면 주인 지도를 다시 그린다.</summary>
    /// <param name="AItem">바뀐 항목(nil 이면 목록 전체).</param>
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>표식을 더한다.</summary>
    /// <param name="ALon">경도.</param>
    /// <param name="ALat">위도.</param>
    /// <param name="ACaption">옆에 적을 글(선택).</param>
    /// <param name="AColor">색(<c>clNone</c> 이면 테마 강조색).</param>
    /// <returns>더한 항목.</returns>
    function  AddMarker(ALon, ALat: Double; const ACaption: string = '';
      AColor: TColor = clNone): TMapViewMarker;
    /// <summary>번호로 꺼낸다.</summary>
    property Items[AIndex: Integer]: TMapViewMarker read GetItem; default;
  end;

  /// <summary>도형(행정구역 등)을 눌렀을 때의 이벤트.</summary>
  /// <param name="ASender">지도.</param>
  /// <param name="AIndex">도형 번호.</param>
  /// <param name="AName">도형 이름(GeoJSON 의 name 속성).</param>
  TMapShapeEvent = procedure(ASender: TObject; AIndex: Integer; const AName: string) of object;

  /// <summary>
  ///   구역을 눌렀을 때 — <b>코드까지</b> 함께 줍니다.
  /// </summary>
  /// <param name="ASender">지도.</param>
  /// <param name="AIndex">도형 번호.</param>
  /// <param name="ACode">행정전산망(법정동) 코드. 자료에 없으면 빈 문자열.</param>
  /// <param name="AName">구역 이름.</param>
  /// <remarks>
  ///   주의: <see cref="TMapShapeEvent"/> 는 <b>이름밖에 주지 않는다</b> — 「고성군」은
  ///   강원·경남에 둘 있고, 「중구」·「남구」는 광역시마다 있다. 자기 자료와 짝지으려면
  ///   코드가 있어야 한다. 새로 붙이는 코드는 이쪽을 쓴다.
  /// </remarks>
  TMapRegionEvent = procedure(ASender: TObject; AIndex: Integer;
    const ACode, AName: string) of object;

  /// <summary>도형 색을 앱이 정하는 이벤트(값에 따라 칠하는 단계 지도).</summary>
  /// <param name="ASender">지도.</param>
  /// <param name="AIndex">도형 번호.</param>
  /// <param name="AName">도형 이름.</param>
  /// <param name="AColor">칠할 색. 기본값은 테마 색이다.</param>
  TMapShapeColorEvent = procedure(ASender: TObject; AIndex: Integer; const AName: string;
    var AColor: TColor) of object;

  /// <summary><see cref="TMapShapeColorEvent"/> 와 같은 인자의 익명 메서드 — <see cref="MapEvent"/> 로 건다.</summary>
  TMapShapeColorProc = reference to procedure(ASender: TObject; AIndex: Integer; const AName: string;
    var AColor: TColor);

  /// <summary>지도 뷰 컨트롤.</summary>
  /// <remarks>
  ///   주의: <b>접근성</b>: 구역을 <c>urList</c>/<c>urListItem</c> 으로 낸다. 지도는 <b>자리와
  ///   색으로만</b> 말하는 화면이라, 계약을 안 내면 낭독기 사용자에게는 <b>아무것도 없는
  ///   네모</b>다 — 어떤 구역이 있는지도, 무엇이 골라져 있는지도 알 길이 없다.
  ///   <para>주의: 구역 수가 <see cref="UIA_FULL_EMIT_LIMIT"/> 를 넘으면(읍면동 5천 개)
  ///   <b>화면에 보이는 것만</b> 낸다 — 집의 관례다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TMapView = class(TCustomControl, IAccessibleControl, IViewTarget)
  private
    FGeoJson: string;
    FHoverIndex: Integer;
    FMarkers: TMapViewMarkers;
    FOffsetX: Double;
    FOffsetY: Double;
    FPanning: Boolean;
    FPanLastX: Integer;
    FPanLastY: Integer;
    FSelectedIndex: Integer;
    FShapes: TChartGeoShapes;
    FShowNames: Boolean;
    /// <summary>구역마다 이름을 놓을 자리(경위도). GeoJson 을 넣을 때 한 번 계산한다.</summary>
    FLabelPts: TArray<TPointF>;
    /// <summary>구역의 경계 상자 넓이 — 이름을 <b>어느 것부터</b> 놓을지 정하는 값.</summary>
    FLabelArea: TArray<Double>;
    /// <summary>구역의 경계 상자(경위도, Left/Right=경도·Top/Bottom=위도 최소/최대). 점이 없는 구역은 빈 상자.</summary>
    /// <remarks>ShapeAt 이 상자 밖 구역의 링을 훑지 않게 한다 — 마우스가 움직일 때마다 모든 정점을 투영하면
    ///   읍면동 지도에서 호버가 끊긴다.</remarks>
    FShapeBox: TArray<TRectF>;
    FSelectionColor: TColor;
    /// <summary>실제로 쓸 선택 색 — 지도에 안 쓰인 색으로 골라 둔다.</summary>
    FSelColorUsed: TColor;
    FZoom: Double;

    FOnRegionClick: TMapRegionEvent;
    FOnShapeClick: TMapShapeEvent;
    FOnGetShapeColor: TMapShapeColorEvent;
    procedure SetGeoJson(const AValue: string);
    procedure SetShowNames(AValue: Boolean);
    /// <summary>이름을 놓을 자리를 구역마다 한 번 계산해 둔다.</summary>
    /// <remarks>
    ///   주의: <b>매 프레임 계산하면 안 된다</b> — 폴리곤 안쪽 자리를 찾는 셈은 정점 수에
    ///   비례해 무거워서, 읍면동 5천 개를 60fps 로 다시 재면 화면이 멈춘다.
    /// </remarks>
    procedure ComputeLabelPoints;
    /// <summary>선택/호버를 빼고, 그 구역이 원래 칠해질 색.</summary>
    /// <param name="AIndex">도형 인덱스.</param>
    /// <returns>채움 색.</returns>
    function  ResolveFill(AIndex: Integer): TColor;
    /// <summary>지도에 <b>안 쓰인</b> 색을 골라 선택 색으로 삼는다.</summary>
    /// <remarks>
    ///   주의: 단계구분도는 <b>한 계열</b>로 칠한다(파랑 5단계 같은 것). 거기에 테마 강조색을
    ///   그대로 쓰면 그 계열 안에 섞여 <b>골랐는지 아닌지 알 수 없다</b> — 고른 표시가
    ///   자료의 한 단계처럼 보인다. 지금 쓰이는 색들과 가장 먼 색을 고른다.
    /// </remarks>
    procedure UpdateSelectionColor;
    procedure SetZoom(AValue: Double);
    function  IsZoomStored: Boolean;
    procedure SetMarkers(AValue: TMapViewMarkers);
    function  IsMarkersStored: Boolean;
  protected
    /// <summary>경위도를 화면 좌표로. 배율·이동을 모두 반영한다.</summary>
    /// <remarks>주의: 그리기와 히트테스트가 <b>이 함수 하나만</b> 쓴다 — 두 곳에서 따로 계산하면
    ///   클릭 자리와 그림이 어긋난다.</remarks>
    function  MapToScreen(ALon, ALat: Double): TPointF;
    /// <summary>도형이 화면을 꽉 채우도록 배율·이동을 다시 잡는다.</summary>
    procedure FitToView;
    /// <summary>그 자리에 있는 도형 번호(없으면 -1).</summary>
    function  ShapeAt(AX, AY: Integer): Integer;
    /// <summary>구역을 고르고 <b>알린다</b> — 마우스와 낭독기가 <b>같은 길</b>을 탄다.</summary>
    /// <param name="AIndex">고를 구역(-1 이면 선택 해제만).</param>
    /// <remarks>
    ///   주의: 갈라 두면 낭독기로 고른 것과 마우스로 고른 것이 <b>다른 일</b>을 한다 —
    ///   이벤트가 안 나가 드릴다운이 죽는 식으로.
    /// </remarks>
    procedure SelectShape(AIndex: Integer);
    /// <summary>구역의 경계 상자(화면 좌표). 도형이 없으면 빈 사각형.</summary>
    function  ShapeBounds(AIndex: Integer): TRect;

    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>표식을 더한다.</summary>
    /// <param name="ALon">경도.</param>
    /// <param name="ALat">위도.</param>
    /// <param name="ACaption">옆에 적을 글(선택).</param>
    /// <param name="AColor">색(<c>clNone</c> 이면 테마 강조색).</param>
    procedure AddMarker(ALon, ALat: Double; const ACaption: string = '';
      AColor: TColor = clNone);
    /// <summary>표식을 모두 지운다.</summary>
    procedure ClearMarkers;
    /// <summary>도형이 화면에 꽉 차도록 맞춘다(<c>GeoJson</c> 을 넣으면 자동으로 한 번 부른다).</summary>
    procedure ZoomToFit;
    /// <summary>보기 명령을 할 수 있는가(IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>보기 명령을 수행한다(IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);

    /// <summary>화살표로 지도를 옮기고 +/- 로 확대·축소한다.</summary>
    /// <remarks>
    ///   주의: <b><c>TabStop</c> 을 켜 두고도 키를 하나도 처리하지 않았다.</b> 지도에서
    ///   화살표 이동과 +/- 줌은 표준 조작이라, 마우스 없이는 아무 데도 갈 수 없었다.
    ///   <para>한 번에 옮기는 거리는 <b>화면 크기의 1/8</b>이다 — 고정 픽셀로 두면
    ///   확대했을 때 너무 조금, 축소했을 때 너무 많이 움직인다.</para>
    /// </remarks>
    /// <param name="AKey">눌린 가상 키 코드. 처리했으면 0 으로 지운다.</param>
    /// <param name="AShift">보조 키 상태.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>DLGC_WANTARROWS 를 더한다 — 없으면 대화상자 관리자가 화살표를 먼저 가로채 KeyDown 에 닿지 않는다.</summary>
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;

    /// <summary>지금 들고 있는 도형 수.</summary>
    /// <remarks>GeoJSON 을 넣은 뒤 <b>실제로 몇 개가 읽혔는지</b> 확인하는 자리다 —
    ///   파일이 비었거나 형식이 다르면 조용히 0 이 되어 빈 화면으로만 보인다.</remarks>
    function  ShapeCount: Integer;

    /// <summary>그 도형의 코드(행정코드 등). 없으면 빈 문자열.</summary>
    /// <param name="AIndex">도형 인덱스.</param>
    /// <returns>코드.</returns>
    /// <remarks>주의: <c>OnShapeClick</c> 은 이름만 준다 — 드릴다운처럼 코드로 이어야 하는
    ///   곳에서는 인덱스로 이것을 물어본다.</remarks>
    function  ShapeCode(AIndex: Integer): string;

    { IAccessibleControl — 구역 목록. }
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    /// <summary>고른 도형 번호(-1 = 없음).</summary>
    property SelectedIndex: Integer read FSelectedIndex;
  published
    /// <summary>
    ///   그릴 도형 — GeoJSON 문자열. 넣으면 화면에 맞춰 자동으로 배율이 잡힙니다.
    /// </summary>
    /// <remarks>주의: 큰 파일을 <c>.dfm</c> 에 담지 마십시오 — 폼 로드가 그만큼 느려집니다.
    ///   보통 파일에서 읽어 코드로 넣습니다.</remarks>
    property GeoJson: string read FGeoJson write SetGeoJson;
    /// <summary>
    ///   지도 위의 표식. 디자이너에서 넣으면 <c>.dfm</c> 에 담깁니다.
    /// </summary>
    /// <remarks>
    ///   <see cref="AddMarker"/>·<see cref="ClearMarkers"/> 도 이 목록을 고칩니다 — 코드로 넣은 것과
    ///   디자이너에서 넣은 것이 한 목록입니다.
    /// </remarks>
    property Markers: TMapViewMarkers read FMarkers write SetMarkers stored IsMarkersStored;
    /// <summary>도형 이름을 가운데에 적을지. 기본 False.</summary>
    property ShowNames: Boolean read FShowNames write SetShowNames default False;

    /// <summary>
    ///   고른 구역을 칠할 색. <c>clNone</c>(기본)이면 <b>지도에 안 쓰인 색을 골라</b> 씁니다.
    /// </summary>
    /// <remarks>
    ///   자동으로 고르면 자료의 색이 바뀔 때 선택 색도 따라 바뀝니다. 화면마다 같은
    ///   색이어야 한다면 여기에 못 박으십시오.
    /// </remarks>
    property SelectionColor: TColor read FSelectionColor write FSelectionColor default clNone;
    /// <summary>확대 배율. 1 이 "화면에 꽉 참"입니다.</summary>
    /// <remarks>주의: <c>GeoJson</c> 을 넣으면 1 로 돌아간다 — 그래서 <c>.dfm</c> 에서는 그 뒤에 읽힌다
    ///   (선언 순서). 1 이면 담지 않는다.</remarks>
    property Zoom: Double read FZoom write SetZoom stored IsZoomStored;

    /// <summary>
    ///   구역을 눌렀을 때 — 코드와 이름을 함께 줍니다.
    /// </summary>
    /// <remarks>
    ///   <see cref="OnShapeClick"/> 과 <b>둘 다</b> 발생합니다(먼저 이것, 다음 그것) —
    ///   기존 코드를 고치지 않고 옮겨 갈 수 있게.
    /// </remarks>
    property OnRegionClick: TMapRegionEvent read FOnRegionClick write FOnRegionClick;

    /// <summary>도형을 눌렀을 때 발생합니다.</summary>
    property OnShapeClick: TMapShapeEvent read FOnShapeClick write FOnShapeClick;
    /// <summary>도형별 색을 정합니다(값에 따라 칠하는 단계 지도).</summary>
    property OnGetShapeColor: TMapShapeColorEvent read FOnGetShapeColor write FOnGetShapeColor;

    property Align;
    property Anchors;
    property Color;
    property Font;
    property Height;
    property TabOrder;
    /// <summary>키보드로 옮기고 확대하므로 기본으로 탭 정지점이다.</summary>
    property TabStop default True;
    property Visible;
    property Width;
  end;

/// <summary>람다를 <see cref="TMapShapeColorEvent"/>(<c>OnGetShapeColor</c>) 로 바꾼다.</summary>
/// <param name="AOwner">람다를 쥔 어댑터의 주인 — 보통 지도 뷰 자신. 주인이 해제될 때 람다도 풀린다.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TMapShapeColorProc): TMapShapeColorEvent; overload;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Vcl.Themes,
  Vcl.ControlEvents;
{$ENDREGION}

type
  { 람다 하나를 쥐고 TMapShapeColorEvent 로 내놓는 어댑터 — SCEvents.MapEvent 와 같은 짜임(주인과 함께 해제). }
  TMapShapeColorAdapter = class(TComponent)
  public
    Proc: TMapShapeColorProc;
    procedure Invoke(ASender: TObject; AIndex: Integer; const AName: string; var AColor: TColor);
  end;

procedure TMapShapeColorAdapter.Invoke(ASender: TObject; AIndex: Integer; const AName: string; var AColor: TColor);
begin
  // 주의: 지역 변수로 붙잡고 부른다 — 람다가 주인을 해제해도 도는 클로저는 산다.
  var LProc := Proc;
  LProc(ASender, AIndex, AName, AColor);
end;

function MapEvent(AOwner: TComponent; const AProc: TMapShapeColorProc): TMapShapeColorEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TMapShapeColorAdapter.Create(AOwner);
    LAdapter.Proc := AProc;
    Result := LAdapter.Invoke;
  end;
end;

constructor TMapView.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];

  FMarkers := TMapViewMarkers.Create(Self, TMapViewMarker);
  FZoom := 1;
  FSelectedIndex := -1;
  FHoverIndex := -1;
  FSelectionColor := clNone;
  FSelColorUsed := clNone;

  TabStop := True;
  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 400;
  Height := 300;
end;

destructor TMapView.Destroy;
begin
  inherited;

  { 주의: inherited 이후 — 소멸 중 Paint 경로가 이것들을 만질 수 있다(KI-1 패턴). }
  FreeAndNil(FShapes);
  FreeAndNil(FMarkers);
end;

procedure TMapView.SetGeoJson(const AValue: string);
begin
  if FGeoJson = AValue then
  begin
    Exit;
  end;

  FGeoJson := AValue;

  FreeAndNil(FShapes);
  FSelectedIndex := -1;
  FHoverIndex := -1;

  if FGeoJson.Trim <> '' then
  begin
    { 잘못된 JSON 이 와도 컨트롤이 죽지 않게 한다 — 지도가 안 나올 뿐이다. }
    try
      FShapes := TChartGeoShapes.Create(FGeoJson);
      ComputeLabelPoints;
      UpdateSelectionColor;
    except
      on E: Exception do
      begin
        FreeAndNil(FShapes);
      end;
    end;
  end;

  FitToView;
  Invalidate;
end;

procedure TMapView.SetShowNames(AValue: Boolean);
begin
  if FShowNames <> AValue then
  begin
    FShowNames := AValue;
    Invalidate;
  end;
end;

function TMapView.IsZoomStored: Boolean;
begin
  Result := not SameValue(FZoom, 1);
end;

function TMapView.IsMarkersStored: Boolean;
begin
  Result := FMarkers.Count > 0;
end;

procedure TMapView.SetMarkers(AValue: TMapViewMarkers);
begin
  FMarkers.Assign(AValue);
end;

procedure TMapView.SetZoom(AValue: Double);
begin
  AValue := EnsureRange(AValue, 0.05, 200);

  if not SameValue(FZoom, AValue) then
  begin
    FZoom := AValue;
    Invalidate;
  end;
end;

procedure TMapView.FitToView;
begin
  FOffsetX := 0;
  FOffsetY := 0;
  FZoom := 1;
end;

function TMapView.MapToScreen(ALon, ALat: Double): TPointF;
begin
  Result := System.Types.PointF(0, 0);
  if FShapes = nil then
  begin
    Exit;
  end;

  var LSpanX := FShapes.MaxLon - FShapes.MinLon;
  var LSpanY := FShapes.MaxLat - FShapes.MinLat;

  if (LSpanX <= 0) or (LSpanY <= 0) then
  begin
    Exit;
  end;

  { 가로·세로 중 <b>작은</b> 배율을 쓴다 — 큰 쪽을 쓰면 지도가 화면 밖으로 삐져나간다. }
  var LScale := Min(ClientWidth / LSpanX, ClientHeight / LSpanY) * FZoom;

  { 가운데 정렬 — 남는 자리를 반씩 나눈다. }
  var LOx := (ClientWidth - LSpanX * LScale) / 2 + FOffsetX;
  var LOy := (ClientHeight - LSpanY * LScale) / 2 + FOffsetY;

  { 주의: 위도는 위로 갈수록 커지는데 화면 Y 는 아래로 갈수록 커진다 — 뒤집지 않으면 지도가
    남북으로 거꾸로 나온다. }
  Result.X := LOx + (ALon - FShapes.MinLon) * LScale;
  Result.Y := LOy + (FShapes.MaxLat - ALat) * LScale;
end;

function TMapView.ResolveFill(AIndex: Integer): TColor;
begin
  Result := Theme('bg.card');
  if (not Assigned(FShapes)) or (AIndex < 0) or (AIndex > High(FShapes.Features)) then
  begin
    Exit;
  end;

  if Assigned(FOnGetShapeColor) then
  begin
    FOnGetShapeColor(Self, AIndex, FShapes.Features[AIndex].Name, Result);
  end;
end;

procedure TMapView.UpdateSelectionColor;
const
  { 어느 계열과도 잘 겹치지 않는 후보들. TColor 는 $00BBGGRR 이다 —
    주의: 웹 표기(#RRGGBB)를 그대로 옮기면 빨강과 파랑이 뒤바뀐다. }
  CANDIDATES: array [0 .. 6] of TColor = (
    $008CFF,   { 주황 }
    $FF00FF,   { 자홍 }
    $00A000,   { 초록 }
    $1414DC,   { 빨강 }
    $C8C800,   { 청록 }
    $00D2FF,   { 노랑 }
    $C80096);  { 보라 }

  { 두 색이 얼마나 다른지 — 사람 눈에 가깝게 초록에 가중치를 준다. }
  function Dist(A, B: TColor): Double;
  begin
    var LA := ColorToRGB(A);
    var LB := ColorToRGB(B);
    var LDr := GetRValue(LA) - GetRValue(LB);
    var LDg := GetGValue(LA) - GetGValue(LB);
    var LDb := GetBValue(LA) - GetBValue(LB);
    Result := Sqrt(2 * LDr * LDr + 4 * LDg * LDg + 3 * LDb * LDb);
  end;

begin
  FSelColorUsed := FSelectionColor;
  if FSelColorUsed <> clNone then
  begin
    Exit;   { 앱이 못 박았으면 그쪽이 이긴다 }
  end;

  FSelColorUsed := CANDIDATES[0];
  if not Assigned(FShapes) then
  begin
    Exit;
  end;

  { 주의: 전부 물어보지 않는다 — 읍면동 5천 개에 콜백을 5천 번 부르는 값이 만만치 않다.
    색은 대개 몇 가지뿐이라 성기게 훑어도 같은 답이 나온다. }
  var LStep := 1;
  if Length(FShapes.Features) > 400 then
  begin
    LStep := Length(FShapes.Features) div 400;
  end;

  var LUsed: TArray<TColor>;
  var LN := 0;
  SetLength(LUsed, 512);
  LUsed[LN] := Theme('bg.card');
  Inc(LN);

  var I := 0;
  while (I <= High(FShapes.Features)) and (LN < Length(LUsed)) do
  begin
    var LC := ResolveFill(I);
    var LSeen := False;
    for var K := 0 to LN - 1 do
    begin
      if LUsed[K] = LC then
      begin
        LSeen := True;
        Break;
      end;
    end;

    if not LSeen then
    begin
      LUsed[LN] := LC;
      Inc(LN);
    end;

    Inc(I, LStep);
  end;

  { 쓰인 색들과 <가장 먼> 후보를 고른다. }
  var LBestD: Double := -1;
  for var C := 0 to High(CANDIDATES) do
  begin
    var LMin: Double := 1e30;
    for var K := 0 to LN - 1 do
    begin
      LMin := Min(LMin, Dist(CANDIDATES[C], LUsed[K]));
    end;

    if LMin > LBestD then
    begin
      LBestD := LMin;
      FSelColorUsed := CANDIDATES[C];
    end;
  end;
end;

procedure TMapView.ComputeLabelPoints;

  { 점이 이 구역 안에 있는지 — 모든 링을 홀짝으로 센다(구멍도 저절로 처리된다). }
  function Inside(const AF: TChartGeoFeature; AX, AY: Double): Boolean;
  begin
    Result := False;
    for var R := 0 to High(AF.Rings) do
    begin
      var LR := AF.Rings[R];
      var LJ := High(LR);
      for var K := 0 to High(LR) do
      begin
        if ((LR[K].Y > AY) <> (LR[LJ].Y > AY)) and
           (AX < (LR[LJ].X - LR[K].X) * (AY - LR[K].Y) / (LR[LJ].Y - LR[K].Y) + LR[K].X) then
        begin
          Result := not Result;
        end;

        LJ := K;
      end;
    end;
  end;

  { 경계까지의 <b>가장 가까운</b> 거리 — 클수록 구역 한복판이다.
    주의: 정점이 많은 구역은 건너뛰며 잰다. 정확도는 조금 떨어져도 자리를 고르는 데는
      충분하고, 그러지 않으면 읍면동 5천 개에서 몇 초씩 걸린다. }
  function EdgeDist(const AF: TChartGeoFeature; AX, AY: Double): Double;
  begin
    Result := 1e30;
    for var R := 0 to High(AF.Rings) do
    begin
      var LR := AF.Rings[R];
      var LStep := 1;
      if Length(LR) > 200 then
      begin
        LStep := Length(LR) div 200;
      end;

      var K := 0;
      while K < High(LR) do
      begin
        var LA := LR[K];
        var LB := LR[Min(K + LStep, High(LR))];
        var LDx := LB.X - LA.X;
        var LDy := LB.Y - LA.Y;
        var LL := LDx * LDx + LDy * LDy;
        var LPx := LA.X;
        var LPy := LA.Y;

        if LL > 0 then
        begin
          var LT := ((AX - LA.X) * LDx + (AY - LA.Y) * LDy) / LL;
          LT := EnsureRange(LT, 0.0, 1.0);
          LPx := LA.X + LDx * LT;
          LPy := LA.Y + LDy * LT;
        end;

        var LD := Sqrt(Sqr(AX - LPx) + Sqr(AY - LPy));
        if LD < Result then
        begin
          Result := LD;
        end;

        Inc(K, LStep);
      end;
    end;
  end;

begin
  FLabelPts := nil;
  FLabelArea := nil;
  FShapeBox := nil;
  if not Assigned(FShapes) then
  begin
    Exit;
  end;

  SetLength(FLabelPts, Length(FShapes.Features));
  SetLength(FLabelArea, Length(FShapes.Features));
  SetLength(FShapeBox, Length(FShapes.Features));

  for var I := 0 to High(FShapes.Features) do
  begin
    var LF := FShapes.Features[I];
    if Length(LF.Rings) = 0 then
    begin
      Continue;
    end;

    { 경계 상자 — 모든 링의 모든 점으로 잡는다. 점이 하나도 없으면 상자도 이름 자리도 두지 않는다. }
    var LMinX: Single := MaxSingle;
    var LMaxX: Single := -MaxSingle;
    var LMinY: Single := MaxSingle;
    var LMaxY: Single := -MaxSingle;

    for var R := 0 to High(LF.Rings) do
    begin
      for var K := 0 to High(LF.Rings[R]) do
      begin
        LMinX := Min(LMinX, LF.Rings[R][K].X);
        LMaxX := Max(LMaxX, LF.Rings[R][K].X);
        LMinY := Min(LMinY, LF.Rings[R][K].Y);
        LMaxY := Max(LMaxY, LF.Rings[R][K].Y);
      end;
    end;

    if LMinX > LMaxX then
    begin
      Continue;   { 점이 하나도 없는 구역 — 이름 자리도 상자도 없다 }
    end;

    FShapeBox[I] := TRectF.Create(LMinX, LMinY, LMaxX, LMaxY);

    { 주의: <b>경계 상자 가운데는 구역 안이 아닐 수 있다.</b> 경기도는 서울을 둘러싼
      도넛이라 상자 가운데가 <b>그 구멍(=서울) 안</b>에 떨어진다 — 그래서 「경기도」와
      「서울특별시」가 같은 자리에 겹쳐 적혔다.
      구역 <b>안쪽</b>이면서 경계에서 <b>가장 먼</b> 자리를 찾는다(지도에서 쓰는
      pole of inaccessibility 를 성기게 흉내 낸 것이다). 격자로 훑고 가장 좋은 곳
      둘레를 두 번 더 좁혀 본다. }
    var LBestX := (LMinX + LMaxX) / 2;
    var LBestY := (LMinY + LMaxY) / 2;
    var LBestD: Double := -1;

    var LX0 := LMinX;
    var LX1 := LMaxX;
    var LY0 := LMinY;
    var LY1 := LMaxY;

    for var LPass := 0 to 2 do
    begin
      var LN := 10;
      if LPass > 0 then
      begin
        LN := 5;
      end;

      for var GY := 0 to LN do
      begin
        for var GX := 0 to LN do
        begin
          var LPx := LX0 + (LX1 - LX0) * GX / LN;
          var LPy := LY0 + (LY1 - LY0) * GY / LN;

          if not Inside(LF, LPx, LPy) then
          begin
            Continue;
          end;

          var LD := EdgeDist(LF, LPx, LPy);
          if LD > LBestD then
          begin
            LBestD := LD;
            LBestX := LPx;
            LBestY := LPy;
          end;
        end;
      end;

      if LBestD < 0 then
      begin
        Break;   { 안쪽 표본을 하나도 못 찾았다 — 상자 가운데로 둔다 }
      end;

      { 가장 좋은 자리 둘레만 다시 훑는다. }
      var LRx := (LX1 - LX0) / 6;
      var LRy := (LY1 - LY0) / 6;
      LX0 := LBestX - LRx;
      LX1 := LBestX + LRx;
      LY0 := LBestY - LRy;
      LY1 := LBestY + LRy;
    end;

    FLabelPts[I] := System.Types.PointF(LBestX, LBestY);
    FLabelArea[I] := (LMaxX - LMinX) * (LMaxY - LMinY);
  end;
end;

function TMapView.ShapeCode(AIndex: Integer): string;
begin
  Result := '';
  if not Assigned(FShapes) then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= Length(FShapes.Features)) then
  begin
    Exit;
  end;

  Result := FShapes.Features[AIndex].Code;
end;

function TMapView.ShapeCount: Integer;
begin
  if Assigned(FShapes) then
  begin
    Exit(FShapes.Count);
  end;

  Result := 0;
end;

function TMapView.ShapeAt(AX, AY: Integer): Integer;
begin
  Result := -1;
  if FShapes = nil then
  begin
    Exit;
  end;

  { 링 안쪽인지 — 오른쪽으로 반직선을 그어 교차 횟수가 홀수면 안쪽이다(ray casting). }
  for var I := 0 to High(FShapes.Features) do
  begin
    { 경계 상자 밖이면 링을 훑지 않는다. 화면에서 위도가 뒤집히므로 두 모서리를 정렬해 본다. }
    if I <= High(FShapeBox) then
    begin
      var LBox := FShapeBox[I];
      if LBox.IsEmpty and (LBox.Left = 0) and (LBox.Top = 0) then
      begin
        Continue;   { 점이 없는 구역 }
      end;

      var LA := MapToScreen(LBox.Left, LBox.Top);
      var LB := MapToScreen(LBox.Right, LBox.Bottom);
      if (AX < Min(LA.X, LB.X) - 1) or (AX > Max(LA.X, LB.X) + 1) or
         (AY < Min(LA.Y, LB.Y) - 1) or (AY > Max(LA.Y, LB.Y) + 1) then
      begin
        Continue;
      end;
    end;

    for var R := 0 to High(FShapes.Features[I].Rings) do
    begin
      var LRing := FShapes.Features[I].Rings[R];
      if Length(LRing) < 3 then
      begin
        Continue;
      end;

      var LInside := False;
      var LJ := High(LRing);

      for var K := 0 to High(LRing) do
      begin
        var LPk := MapToScreen(LRing[K].X, LRing[K].Y);
        var LPj := MapToScreen(LRing[LJ].X, LRing[LJ].Y);

        if ((LPk.Y > AY) <> (LPj.Y > AY)) and
          (AX < (LPj.X - LPk.X) * (AY - LPk.Y) / (LPj.Y - LPk.Y) + LPk.X) then
        begin
          LInside := not LInside;
        end;

        LJ := K;
      end;

      if LInside then
      begin
        Exit(I);
      end;
    end;
  end;
end;

procedure TMapView.AddMarker(ALon, ALat: Double; const ACaption: string; AColor: TColor);
begin
  FMarkers.AddMarker(ALon, ALat, ACaption, AColor);
end;

procedure TMapView.ClearMarkers;
begin
  FMarkers.Clear;
end;

procedure TMapView.ZoomToFit;
begin
  FitToView;
  Invalidate;
end;

procedure TMapView.Resize;
begin
  inherited;

  Invalidate;
end;

procedure TMapView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  FPanning := True;
  FPanLastX := AX;
  FPanLastY := AY;

  SelectShape(ShapeAt(AX, AY));

  { 주의: 핸들러가 지도를 갈아 끼웠으면 <b>누르고 있던 상태를 접는다</b> — 남겨 두면 손을
    떼기 전 움직임이 새 지도를 끌어 버린다(눌렀을 뿐인데 화면이 밀린다). }
  if not Assigned(FShapes) then
  begin
    FPanning := False;
  end;
end;

procedure TMapView.SelectShape(AIndex: Integer);
begin
  if AIndex <> FSelectedIndex then
  begin
    FSelectedIndex := AIndex;

    { 자료의 색이 바뀌었을 수 있다(값을 다시 얹는 앱이 흔하다) — 고를 때마다 다시 고른다. }
    UpdateSelectionColor;
    Invalidate;
  end;

  if (AIndex < 0) or not Assigned(FShapes) or (AIndex >= Length(FShapes.Features)) then
  begin
    Exit;
  end;

  { 주의: <b>알리기 전에 값을 다 꺼내 둔다.</b> 핸들러가 <c>GeoJson</c> 을 갈아 끼우는 것은
    아주 흔한 쓰임인데(드릴다운이 그렇다), 그러면 <c>FShapes</c> 가 통째로 새것이 되어
    <b>이 인덱스는 더 이상 그 구역을 가리키지 않는다</b> — 다음 줄에서 다시 읽으면
    엉뚱한 구역이거나 범위 밖이다.
    주의: 자기 자신을 바꾸는 핸들러를 부르는 자리에서는, 부르기 전에 필요한 것을 <b>복사</b>해
    둔다. 이 저장소가 메뉴·팝업에서 이미 겪은 것과 같은 모양이다. }
  var LCode := FShapes.Features[AIndex].Code;
  var LName := FShapes.Features[AIndex].Name;

  { 코드를 함께 주는 쪽을 <b>먼저</b> 쏜다 — 이름만 쓰던 쪽이 먼저 상태를 바꾸면,
    코드로 판단하려던 처리가 이미 바뀐 상태를 보게 된다. }
  if Assigned(FOnRegionClick) then
  begin
    FOnRegionClick(Self, AIndex, LCode, LName);
  end;

  if Assigned(FOnShapeClick) then
  begin
    FOnShapeClick(Self, AIndex, LName);
  end;
end;

procedure TMapView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FPanning then
  begin
    { 끌면 지도가 손가락을 따라온다 — 오프셋을 같은 방향으로 더한다. }
    FOffsetX := FOffsetX + (AX - FPanLastX);
    FOffsetY := FOffsetY + (AY - FPanLastY);

    FPanLastX := AX;
    FPanLastY := AY;

    Invalidate;

    Exit;
  end;

  var LIndex := ShapeAt(AX, AY);
  if LIndex <> FHoverIndex then
  begin
    FHoverIndex := LIndex;
    Invalidate;
  end;
end;

procedure TMapView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  FPanning := False;
end;

function TMapView.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  // OnMouseWheel 이 처리했으면 확대·축소하지 않는다
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  if Result then
  begin
    Exit;
  end;

  { 휠로 확대·축소 — 한 눈금에 10%. }
  if AWheelDelta > 0 then
  begin
    Zoom := FZoom * 1.1;
  end
  else
  begin
    Zoom := FZoom / 1.1;
  end;

  Result := True;
end;

procedure TMapView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.SetFont(Font.Name, Font.Size);

  { the colour the app set, else the theme's (ParentColor on: Color is the parent's, not the app's) }
  var LBg := if ParentColor or (Color = clNone) or (Color = clDefault) then Theme('bg') else Color;

  D2D.FillRect(ClientRect, LBg);

  if FShapes = nil then
  begin
    D2D.DrawTextRect(ClientRect, 'GeoJson 을 넣으십시오', taCenter, Theme('text.secondary'));

    Exit;
  end;

  var LLine := Theme('border.strong');

  { 이음매를 메울 두께 — DPI 를 따라간다. 1px 로는 고해상도 화면에서 틈이 남는다. }
  var LSeamW: Single := Max(1.5, MulDiv(2, CurrentPPI, 96));

  for var I := 0 to High(FShapes.Features) do
  begin
    var LFill := ResolveFill(I);

    if I = FSelectedIndex then
    begin
      LFill := FSelColorUsed;
    end
    else
    if I = FHoverIndex then
    begin
      LFill := Theme('accent.subtle');
    end;

    for var R := 0 to High(FShapes.Features[I].Rings) do
    begin
      var LRing := FShapes.Features[I].Rings[R];
      if Length(LRing) < 3 then
      begin
        Continue;
      end;


      { 폴리곤 하나를 패스로 그린다 — 점마다 선을 긋는 것보다 빠르고 채울 수 있다. }
      var LPt := MapToScreen(LRing[0].X, LRing[0].Y);
      D2D.BeginPath;
      D2D.MoveTo(LPt.X, LPt.Y);

      for var K := 1 to High(LRing) do
      begin
        LPt := MapToScreen(LRing[K].X, LRing[K].Y);
        D2D.LineTo(LPt.X, LPt.Y);
      end;

      D2D.ClosePath;
      { 색은 TColorArgb 로 넘긴다 — 패스 API 는 베이스 캔버스(TCanvasBase) 계약이라
        TColor 를 받지 않는다. }
      D2D.FillPath(TColorArgb.FromColor(LFill));

      { 주의: <b>이음매를 메운다.</b> 인접한 두 구역이 <b>같은 경계선을 각자 따로</b>
        단순화하므로 서로 다른 꼭짓점을 버린다 — 그 차이만큼 사이가 벌어져 배경이
        비친다(허용오차 100m·화면 37m/px 이면 2~3픽셀이다). 자기 테두리를 <b>제 채움
        색으로</b> 한 번 더 그으면 양쪽이 절반씩 나와 가운데서 만나 틈이 사라진다.
        주의: 제대로 고치려면 이웃과 <b>같은 선을 공유해</b> 단순화해야 한다(TopoJSON 이
        하는 일). 그것은 별개의 물건이라, 여기서는 보이는 틈을 덮는다. }
      D2D.StrokePath(TColorArgb.FromColor(LFill), LSeamW);

      D2D.StrokePath(TColorArgb.FromColor(LLine), 1);
    end;

  end;

  { 주의: <b>고른 구역의 테두리도 한 층 위에 얹는다.</b> 도형 루프 안에서 그으면 경계가
    맞닿은 <b>이웃의 면이 그 위를 덮어</b> 테두리가 반쪽만 남는다 — 고른 표시가
    가장 잘 보여야 하는데 가장 잘 지워지는 자리에 있었다.
    주의: 색만으로는 약하다. 단계구분도의 한 칸으로 읽힐 수 있어 <b>굵은 테두리</b>를 함께
    두른다 — 색을 못 가리는 사람에게도 골랐다는 것이 전달된다. }
  if (FSelectedIndex >= 0) and (FSelectedIndex <= High(FShapes.Features)) then
  begin
    var LSel := FShapes.Features[FSelectedIndex];
    for var R := 0 to High(LSel.Rings) do
    begin
      var LRing := LSel.Rings[R];
      if Length(LRing) < 3 then
      begin
        Continue;
      end;

      var LPt := MapToScreen(LRing[0].X, LRing[0].Y);
      D2D.BeginPath;
      D2D.MoveTo(LPt.X, LPt.Y);

      for var K := 1 to High(LRing) do
      begin
        LPt := MapToScreen(LRing[K].X, LRing[K].Y);
        D2D.LineTo(LPt.X, LPt.Y);
      end;

      D2D.ClosePath;

      { 어두운 선을 깔고 그 위에 선택 색을 얹는다 — 밝은 면 위에서도, 어두운 면
        위에서도 테두리가 사라지지 않는다. }
      D2D.StrokePath(TColorArgb.FromColor(Theme('text')),
        Max(3.0, MulDiv(4, CurrentPPI, 96)));
      D2D.StrokePath(TColorArgb.FromColor(FSelColorUsed),
        Max(1.5, MulDiv(2, CurrentPPI, 96)));
    end;
  end;

  { 주의: 이름은 <b>도형을 다 그린 뒤</b> 두 번째 패스로 얹는다. 도형 루프 안에서 적으면
    <b>나중에 그린 이웃의 면이 앞서 적은 이름을 덮는다</b> — 경계가 맞닿은 구역들이라
    거의 모든 이름이 반쯤 잘려 보인다. 한 층 위에 얹어야 다 읽힌다. }
  if FShowNames then
  begin
    { 주의: <b>큰 구역부터 놓는다.</b> 자리가 모자랄 때 무엇을 포기할지 정해야 하는데,
      그리는 순서(자료 순서)대로 놓으면 <b>포기되는 것이 매번 달라진다</b> — 지도를
      조금 움직일 때마다 다른 이름이 사라져 깜빡이는 것처럼 보인다.
      넓이 순으로 놓으면 순서가 <b>화면과 무관하게</b> 정해져 그 흔들림이 없다.
      주의: 손이 얹힌 구역은 <b>맨 앞</b>이다 — 가리켜 물었는데 이름이 없으면 답이 안 된다. }
    var LOrder: TArray<Integer>;
    SetLength(LOrder, Length(FShapes.Features));
    for var I := 0 to High(LOrder) do
    begin
      LOrder[I] := I;
    end;

    TArray.Sort<Integer>(LOrder, TComparer<Integer>.Construct(
      function(const A, B: Integer): Integer
      begin
        { 주의: 같은 원소끼리는 0 이어야 한다 — Compare(x, x) 가 -1 이면 퀵정렬의 분할 루프가 피벗을 지나쳐
          배열 끝 너머를 읽는다. }
        if A = B then
        begin
          Exit(0);
        end;

        if A = FHoverIndex then
        begin
          Exit(-1);
        end;

        if B = FHoverIndex then
        begin
          Exit(1);
        end;

        Result := CompareValue(FLabelArea[B], FLabelArea[A]);
      end));

    { 이미 놓은 자리들 — 겹치면 조금 비켜 보고, 그래도 안 되면 그 이름은 접는다. }
    var LTaken: TArray<TRect>;
    var LTakenN := 0;
    SetLength(LTaken, Length(LOrder));

    for var LOi := 0 to High(LOrder) do
    begin
      var I := LOrder[LOi];

      if (FShapes.Features[I].Name = '') or (Length(FShapes.Features[I].Rings) = 0) then
      begin
        Continue;
      end;

      { 자리는 GeoJson 을 넣을 때 <b>한 번</b> 잡아 두었다(ComputeLabelPoints) —
        구역 안쪽이면서 경계에서 가장 먼 곳이다. }
      if I > High(FLabelPts) then
      begin
        Continue;
      end;

      var LC := MapToScreen(FLabelPts[I].X, FLabelPts[I].Y);
      var LTw := D2D.TextWidth(FShapes.Features[I].Name);
      var LTh := D2D.TextHeight('A');

      { 화면 밖은 건너뛴다 — 그리는 값은 같고 헛일만 준다. }
      if (LC.X < -LTw) or (LC.X > ClientWidth + LTw) or
         (LC.Y < -LTh) or (LC.Y > ClientHeight + LTh) then
      begin
        Continue;
      end;

      { 후보 자리 — 제자리, 그다음 위·아래·왼쪽·오른쪽으로 조금씩. 자리를 아주
        옮기지는 않는다. 이름이 제 구역에서 멀어지면 <b>어느 것의 이름인지</b>
        알 수 없어져, 겹치는 것보다 나쁘다. }
      var LStep := Round(LTh * 0.9);
      var LOffsets: array [0 .. 6] of TPoint;
      LOffsets[0] := Point(0, 0);
      LOffsets[1] := Point(0, -LStep);
      LOffsets[2] := Point(0, LStep);
      LOffsets[3] := Point(-LTw div 2, 0);
      LOffsets[4] := Point(LTw div 2, 0);
      LOffsets[5] := Point(0, -LStep * 2);
      LOffsets[6] := Point(0, LStep * 2);

      { LPlaced 가 True 일 때만 아래에서 쓰이고, 그 경로는 반드시 루프 안에서 대입한다 —
        0 으로 채우면 죽은 값이라 H2077 이 난다. }
      var LPlaced := False;
      var LX: Integer;
      var LY: Integer;

      for var LOf := 0 to High(LOffsets) do
      begin
        LX := Round(LC.X - LTw / 2) + LOffsets[LOf].X;
        LY := Round(LC.Y - LTh / 2) + LOffsets[LOf].Y;

        { 글자끼리 <b>딱 붙는 것</b>도 겹친 것처럼 읽힌다 — 조금 부풀려 견준다. }
        var LR := Rect(LX - Sc(2), LY - Sc(1), LX + LTw + Sc(2), LY + LTh + Sc(1));

        var LHit := False;
        for var K := 0 to LTakenN - 1 do
        begin
          if LR.IntersectsWith(LTaken[K]) then
          begin
            LHit := True;
            Break;
          end;
        end;

        if not LHit then
        begin
          LTaken[LTakenN] := LR;
          Inc(LTakenN);
          LPlaced := True;
          Break;
        end;
      end;

      { 주의: 놓을 자리가 없으면 <b>접는다</b>. 다 적으면 글자가 서로 덮여 아무것도 못 읽는다 —
        겹쳐서 못 읽느니 큰 것만이라도 읽히는 편이 낫다. 손을 얹으면 그 이름이 맨 앞으로
        가므로, 접힌 이름도 가리키면 나온다. }
      if not LPlaced then
      begin
        Continue;
      end;

      D2D.DrawText(FShapes.Features[I].Name, LX, LY, Theme('text'));
    end;
  end;

  { 표식 — 도형 위에 그린다. }
  var LDot := MulDiv(8, CurrentPPI, 96);
  for var I := 0 to FMarkers.Count - 1 do
  begin
    var LM := FMarkers[I];
    var LP := MapToScreen(LM.Lon, LM.Lat);

    var LC := LM.Color;
    if LC = clNone then
    begin
      LC := Theme('accent');
    end;

    D2D.FillCircle(Round(LP.X), Round(LP.Y), LDot div 2, LC);

    if LM.Caption <> '' then
    begin
      D2D.DrawText(LM.Caption, Round(LP.X) + LDot, Round(LP.Y) - LDot div 2, Theme('text'));
    end;
  end;
end;


{$REGION 'TMapViewMarker'}
constructor TMapViewMarker.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FColor := clNone;
end;

procedure TMapViewMarker.Assign(ASource: TPersistent);
begin
  if ASource is TMapViewMarker then
  begin
    var LSrc := TMapViewMarker(ASource);
    FLon := LSrc.FLon;
    FLat := LSrc.FLat;
    FCaption := LSrc.FCaption;
    FColor := LSrc.FColor;
    Changed(False);
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TMapViewMarker.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TMapViewMarker.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);
  end;
end;

procedure TMapViewMarker.SetLat(AValue: Double);
begin
  if not SameValue(FLat, AValue) then
  begin
    FLat := AValue;
    Changed(False);
  end;
end;

procedure TMapViewMarker.SetLon(AValue: Double);
begin
  if not SameValue(FLon, AValue) then
  begin
    FLon := AValue;
    Changed(False);
  end;
end;
{$ENDREGION}

{$REGION 'TMapViewMarkers'}
function TMapViewMarkers.AddMarker(ALon, ALat: Double; const ACaption: string;
  AColor: TColor): TMapViewMarker;
begin
  BeginUpdate;
  try
    Result := TMapViewMarker(Add);
    Result.Lon := ALon;
    Result.Lat := ALat;
    Result.Caption := ACaption;
    Result.Color := AColor;
  finally
    EndUpdate;
  end;
end;

function TMapViewMarkers.GetItem(AIndex: Integer): TMapViewMarker;
begin
  Result := TMapViewMarker(inherited GetItem(AIndex));
end;

procedure TMapViewMarkers.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  if GetOwner is TControl then
  begin
    TControl(GetOwner).Invalidate;
  end;
end;
{$ENDREGION}


{$REGION 'TMapView (키보드)'}
procedure TMapView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  { 주의: 한 번에 옮기는 거리는 화면 크기의 1/8 — 고정 픽셀이면 확대했을 때 너무 조금,
    축소했을 때 너무 많이 움직인다. }
  var LStepX := Max(1, ClientWidth div 8);
  var LStepY := Max(1, ClientHeight div 8);

  case AKey of
    VK_LEFT:
    begin
      FOffsetX := FOffsetX + LStepX;
      Invalidate;
      AKey := 0;
    end;

    VK_RIGHT:
    begin
      FOffsetX := FOffsetX - LStepX;
      Invalidate;
      AKey := 0;
    end;

    VK_UP:
    begin
      FOffsetY := FOffsetY + LStepY;
      Invalidate;
      AKey := 0;
    end;

    VK_DOWN:
    begin
      FOffsetY := FOffsetY - LStepY;
      Invalidate;
      AKey := 0;
    end;

    VK_ADD, VK_OEM_PLUS:
    begin
      Zoom := Zoom * 1.25;
      AKey := 0;
    end;

    VK_SUBTRACT, VK_OEM_MINUS:
    begin
      Zoom := Zoom / 1.25;
      AKey := 0;
    end;

    VK_HOME:
    begin
      { 전체가 보이는 자리로 — 길을 잃었을 때 돌아올 곳이 있어야 한다. }
      ZoomToFit;
      AKey := 0;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TMapView.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  { 없으면 화살표가 KeyDown 에 닿지 않는다 — 대화상자 관리자가 먼저 가로챈다. }
  AMessage.Result := AMessage.Result or DLGC_WANTARROWS;
end;
{$ENDREGION}

function TMapView.ShapeBounds(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if not Assigned(FShapes) or (AIndex < 0) or (AIndex >= Length(FShapes.Features)) then
  begin
    Exit;
  end;

  var LMinLon := 1e30;
  var LMaxLon := -1e30;
  var LMinLat := 1e30;
  var LMaxLat := -1e30;

  var LFeature := FShapes.Features[AIndex];
  for var R := 0 to High(LFeature.Rings) do
  begin
    var LRing := LFeature.Rings[R];
    for var K := 0 to High(LRing) do
    begin
      LMinLon := Min(LMinLon, LRing[K].X);
      LMaxLon := Max(LMaxLon, LRing[K].X);
      LMinLat := Min(LMinLat, LRing[K].Y);
      LMaxLat := Max(LMaxLat, LRing[K].Y);
    end;
  end;

  if LMinLon > LMaxLon then
  begin
    Exit;
  end;

  { 주의: 모서리 둘만 옮기면 된다 — <c>MapToScreen</c> 이 <b>일차</b>라서다. 다만 위도는
    화면에서 뒤집히므로 Min/Max 로 다시 세운다. }
  var LA := MapToScreen(LMinLon, LMinLat);
  var LB := MapToScreen(LMaxLon, LMaxLat);

  Result := Rect(Floor(Min(LA.X, LB.X)), Floor(Min(LA.Y, LB.Y)),
    Ceil(Max(LA.X, LB.X)), Ceil(Max(LA.Y, LB.Y)));
end;

{ IAccessibleControl }

function TMapView.UIARole: TUIARole;
begin
  Result := urList;
end;

function TMapView.UIAName: string;
begin
  Result := Name;
end;

function TMapView.UIAValue: string;
begin
  { 고른 구역이 화면에서는 <b>색</b> 하나로만 표시된다 — 글로도 말해 준다. }
  if (FSelectedIndex >= 0) and Assigned(FShapes) and
     (FSelectedIndex < Length(FShapes.Features)) then
  begin
    Result := FShapes.Features[FSelectedIndex].Name;
    Exit;
  end;

  if ShapeCount = 0 then
  begin
    Result := '지도 자료 없음';
    Exit;
  end;

  Result := '';
end;

function TMapView.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TMapView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TMapView.UIAInvoke;
begin
  // 지도 자체는 누를 것이 아니다 — 구역을 고른다.
end;

function TMapView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TMapView.UIAToggle;
begin
  // no-op.
end;

function TMapView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TMapView.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TMapView.UIAElements: TUIAElements;
begin
  Result := nil;

  var LCount := ShapeCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  { 주의: 읍면동은 5천 개다. 전부 내면 낭독기가 훑는 데만 몇 초가 걸리고, 어차피 화면 밖의
    구역은 짚어 줄 자리도 없다 — 많으면 <b>보이는 것만</b> 낸다(집의 관례). }
  var LAll := UIAEmitAll(LCount);
  var LClient := ClientRect;

  for var I := 0 to LCount - 1 do
  begin
    var LRect := ShapeBounds(I);
    if LRect.IsEmpty then
    begin
      Continue;
    end;

    if not LAll and not LRect.IntersectsWith(LClient) then
    begin
      Continue;
    end;

    var LTopLeft := ClientToScreen(LRect.TopLeft);
    var LBotRight := ClientToScreen(LRect.BottomRight);

    var LElement := Default(TUIAElement);
    LElement.Id := I;
    LElement.Role := urListItem;
    LElement.Name := FShapes.Features[I].Name;

    { 코드는 이름만으로 갈리지 않는 구역을 가른다 — 「고성군」은 강원·경남에 둘 있다. }
    LElement.Value := FShapes.Features[I].Code;
    LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
    LElement.Patterns := [upSelectionItem];
    LElement.Row := I;
    LElement.Col := 0;
    LElement.Selected := I = FSelectedIndex;
    LElement.Enabled := True;
    LElement.Level := -1;
    LElement.ParentId := -1;

    Result := Result + [LElement];
  end;
end;

procedure TMapView.UIAElementInvoke(const AId: Integer);
begin
  UIAElementSelect(AId);
end;

procedure TMapView.UIAElementSelect(const AId: Integer);
begin
  { 마우스로 누른 것과 <b>같은 길</b>이다 — 고르고, 코드·이름을 함께 알린다. }
  SelectShape(AId);
end;

procedure TMapView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // no-op.
end;

function TMapView.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TMapView.UIASelectSelf;
begin
  // no-op.
end;

procedure TMapView.UIAElementToggle(const AId: Integer);
begin
  // no-op.
end;

function TMapView.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TMapView.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TMapView.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TMapView.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$REGION 'TMapView (IViewTarget)'}
function TMapView.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := ACommand = vwZoomFit;
end;

procedure TMapView.ExecuteView(ACommand: TViewCommand);
begin
  if ACommand = vwZoomFit then
  begin
    ZoomToFit;
  end;
end;
{$ENDREGION}

initialization
  { found by its class name in a form file (GetClass), as every component: see Vcl.Labels }
  RegisterClasses([TMapView]);

end.
