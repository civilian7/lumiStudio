unit Vcl.Lottie;

// Lottie 애니메이션 재생 엔진 (ThorVG / lumithorvg.dll).
// .json(Lottie) 직접 로드, .lottie(dotLottie zip)는 내부 animations/*.json 추출하여 로드.
// 프레임 단위로 지정 크기에 렌더하여 ARGB8888(=LE 메모리 BGRA premul, D2D 소스) 버퍼를 얻는다.
//
// SVG 아이콘과 동일 엔진(Vcl.ThorVG). 엔진 lifecycle 은 Vcl.ThorVG 의 참조 카운트를 공유한다.
// UI 메인 스레드 전용 — 인스턴스별 캔버스라 별도 락은 두지 않는다.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>Lottie 애니메이션 1개. 프레임을 지정 크기로 렌더해 내부 버퍼(BGRA premul)에 보관.</summary>
  TLottieAnimation = class
  strict private
    FCanvas: Pointer;             // Tvg_Canvas (swcanvas)
    FAnimation: Pointer;          // Tvg_Animation
    FBuffer: TArray<Cardinal>;    // 렌더 프레임 ARGB8888 (FWidth*FHeight)
    FWidth: Integer;
    FHeight: Integer;
    FTotalFrames: Integer;
    FFps: Double;
    FLoaded: Boolean;

    procedure ClearHandles;
    function LoadLottieBytes(const AJson: TBytes): Boolean;
  public
    destructor Destroy; override;
    /// <summary>Lottie JSON 바이트를 로드하고 렌더 크기를 지정한다(메모리 경로 — 디스크 접근 없음).
    ///   재호출 시 기존 핸들·엔진 참조를 먼저 정리한다.</summary>
    function LoadBytes(const AJson: TBytes; AWidth, AHeight: Integer): Boolean;
    /// <summary>Lottie(.json/.lottie) 파일을 로드하고 렌더 크기를 지정한다.</summary>
    function LoadFile(const APath: string; AWidth, AHeight: Integer): Boolean;
    /// <summary>지정 프레임을 내부 버퍼에 렌더한다.</summary>
    function RenderFrame(AFrameIndex: Integer): Boolean;
    /// <summary>렌더 버퍼(ARGB8888=BGRA premul, FWidth*FHeight*4). 렌더 전이면 nil.</summary>
    function BufferPtr: Pointer;
    property Loaded: Boolean read FLoaded;
    /// <summary>애니메이션 원본 폭(px).</summary>
    property Width: Integer read FWidth;
    /// <summary>애니메이션 원본 높이(px).</summary>
    property Height: Integer read FHeight;
    /// <summary>전체 프레임 수.</summary>
    property TotalFrames: Integer read FTotalFrames;
    /// <summary>초당 프레임 수(제작 시 지정된 값).</summary>
    property FPS: Double read FFps;
  end;

  /// <summary>버튼 애니메이션 재생 모드.</summary>
  TLottiePlayMode = (
    lpmOnce,              // 활성(포커스/호버) 시 1회 재생
    lpmLoopWhileActive   // 활성 동안 계속 반복
  );

  /// <summary>애니메이션을 활성화하는 트리거.</summary>
  TLottieTrigger = (
    ltNone,
    ltFocus,
    ltHover,
    ltFocusOrHover
  );

  /// <summary>
  ///   Lottie 애니메이션 컨트롤 공통 베이스 — 엔진 로드 + 타이머 재생 + D2D 프레임 렌더.
  ///   직접 쓰지 말고 TLottieViewer / TLottieButton 을 사용한다. UI 메인 스레드 전용.
  /// </summary>
  TLottieControl = class(TBorderedControl)
  strict private
    FAnim: TLottieAnimation;
    FFrame: Integer;
    FLoopPlay: Boolean;
    FPlaying: Boolean;
    FSource: string;
    FLoadedWidth: Integer;   // 지금 든 애니메이션을 읽은 크기
    FLoadedHeight: Integer;
    FSourceBytes: TBytes;   // Source 에서 추출한 Lottie JSON 캐시 — Resize 재로드 시 디스크 재읽기/zip 재해제 방지
    { 참이면 FSourceBytes 가 .dfm 에 실린 내용이다 — 파일을 읽지 않고, SourceData 로 다시 쓴다. }
    FEmbedded: Boolean;
    FSpeed: Double;
    FTimerOn: Boolean;

    function  IntervalMs: Integer;
    function  IsSpeedStored: Boolean;
    procedure ReadSourceData(AStream: TStream);
    procedure WriteSourceData(AStream: TStream);
    procedure SetSource(const AValue: string);
    procedure SetSpeed(const AValue: Double);
    procedure StartTimer;
    procedure StopTimer;
    procedure CMVisibleChanged(var AMsg: TMessage); message CM_VISIBLECHANGED;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
  strict protected
    /// <summary>현재 프레임을 ADest 영역에 그린다(BeginDraw 컨텍스트 내부에서 호출).</summary>
    procedure DrawFrame(const ADest: TRect);
    /// <summary>비루프 재생이 끝까지 도달했을 때 호출.</summary>
    procedure DoAnimComplete; virtual;
    /// <summary>현재 크기로 애니메이션을 다시 로드하고 프레임 0(정지화면)을 렌더.</summary>
    procedure ReloadAnim;
    /// <summary>지정 loop 모드로 프레임 0부터 재생.</summary>
    procedure PlayInternal(ALoop: Boolean);
    /// <summary>재생 정지. AResetFrame 이면 프레임 0(정지화면)으로.</summary>
    procedure StopInternal(AResetFrame: Boolean);
    /// <summary>재생 중 루프 여부를 즉시 변경(재시작 없이).</summary>
    procedure SetLoopMode(ALoop: Boolean);
    /// <summary>로드 직후 초기 재생 판단(뷰어=AutoPlay, 버튼=활성상태). 서브클래스 재정의.</summary>
    procedure StartIfNeeded; virtual;
    procedure CreateWnd; override;
    procedure DefineProperties(AFiler: TFiler); override;
    procedure Resize; override;
    property Anim: TLottieAnimation read FAnim;
    property Frame: Integer read FFrame;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Lottie(.json/.lottie) 파일 로드.</summary>
    procedure LoadFromFile(const APath: string);
    /// <summary>총 프레임 수(로드 전 0).</summary>
    function  TotalFrames: Integer;
    /// <summary>재생 중 여부.</summary>
    property Playing: Boolean read FPlaying;
    /// <summary>Lottie 파일 경로. 설정 시 로드한다.</summary>
  published
    { Anim/Frame/Playing 은 읽기 전용 런타임 상태라 스트리밍 대상이 아니다 — public 유지. }
    /// <summary>재생할 Lottie JSON 의 파일 경로 또는 리소스 이름.</summary>
    /// <remarks>주의: 설계 화면에서 절대 경로를 주면 그 파일의 <b>내용</b>을 .dfm 에 싣고(<c>SourceData</c>)
    ///   이 값은 파일 이름만 남긴다 — 개발자 PC 의 경로는 배포한 곳에 없다. 실행 중에 주는 경로는 그대로 읽는다.</remarks>
    property Source: string read FSource write SetSource;
    /// <summary>재생 배속(기본 1.0).</summary>
    property Speed: Double read FSpeed write SetSpeed stored IsSpeedStored;

  public
    function AutomationKind: TAutomationKind; override;
  end;

  /// <summary>Lottie 애니메이션 뷰어. 로드 후 자동/수동 재생, 루프 지원.</summary>
  [ComponentPlatforms(pfidWindows)]
  TLottieViewer = class(TLottieControl, IAccessibleControl)
  strict private
    FAutoPlay: Boolean;
    FLoop: Boolean;
    FOnComplete: TNotifyEvent;
    procedure SetLoop(const AValue: Boolean);
  strict protected
    procedure DoAnimComplete; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure StartIfNeeded; override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>처음부터 재생.</summary>
    procedure Play;
    /// <summary>정지(정지화면으로).</summary>
    procedure Stop;

    /// <summary>Space 로 재생·정지를 뒤집고 Home 으로 처음으로.</summary>
    /// <remarks>
    ///   주의: <b><c>TabStop</c> 을 켜 두고도 키를 하나도 처리하지 않았다</b> — 포커스는
    ///   받는데 재생조차 시작할 수 없었다. 재생·정지는 미디어 컨트롤의 기본 조작이고,
    ///   Space 가 그 표준이다.
    /// </remarks>
    /// <param name="AKey">눌린 가상 키 코드. 처리했으면 0 으로 지운다.</param>
    /// <param name="AShift">보조 키 상태.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;

    // IAccessibleControl — 애니메이션 뷰어(역할만, 패턴 없음).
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
  published
    property Source;
    property Speed;
    /// <summary>로드/표시 시 자동 재생.</summary>
    property AutoPlay: Boolean read FAutoPlay write FAutoPlay default True;
    /// <summary>반복 재생.</summary>
    property Loop: Boolean read FLoop write SetLoop default True;
    /// <summary>비루프 1회 재생이 끝나면 발생.</summary>
    property OnComplete: TNotifyEvent read FOnComplete write FOnComplete;
  end;

  /// <summary>
  ///   Lottie 애니메이션 버튼(카드형). 포커스/호버 시 애니메이션(모드에 따라 1회 또는 반복).
  ///   테두리·모서리 라운드·배경/호버색을 지원한다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TLottieButton = class(TLottieControl, IAccessibleControl)
  strict private
    { 주의: <c>Caption</c> 의 캐시 — 주인은 <c>TControl.Caption</c>, 갱신은 <c>CMTextChanged</c> 뿐. }
    FCaption: string;
    FColor: TColor;
    FFocusedNow: Boolean;
    FHoverColor: TColor;
    FHovering: Boolean;
    FPlayMode: TLottiePlayMode;
    FTrigger: TLottieTrigger;

    function  IsActive: Boolean;
    procedure SetColor(const AValue: TColor);
    procedure SetHoverColor(const AValue: TColor);
    procedure UpdateAnimState;
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
  strict protected
    procedure Click; override;
    procedure DoAnimComplete; override;
    procedure StartIfNeeded; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary><c>AddControl&lt;T&gt;</c> 가 넘긴 글자를 <b>자체 캡션</b>에 넣습니다.</summary>
    /// <param name="AValue">표시할 글자.</param>
    /// <returns>항상 True.</returns>
    /// <remarks>
    ///   주의: 조상 <c>TLottieControl</c> 은 글자를 받지 않는다고 답한다 — 재정의하지 않으면
    ///   <c>AddControl</c> 이 「글자를 받지 않는다」며 <c>EControlError</c> 를 낸다.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    // IAccessibleControl — Lottie 애니메이션 카드형 버튼(Invoke=Click).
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
  published
    property Source;
    property Speed;
    /// <summary>버튼 캡션(선택). 하단 중앙에 표시.</summary>
    property Caption;
    /// <summary>애니메이션 활성 트리거(포커스/호버).</summary>
    property AnimTrigger: TLottieTrigger read FTrigger write FTrigger default ltFocusOrHover;
    /// <summary>재생 모드(1회 / 활성동안 반복).</summary>
    property AnimMode: TLottiePlayMode read FPlayMode write FPlayMode default lpmLoopWhileActive;
    /// <summary>배경색.</summary>
    property Color: TColor read FColor write SetColor default TColors.White;
    /// <summary>호버 시 배경색(clNone 이면 배경색 유지).</summary>
    property HoverColor: TColor read FHoverColor write SetHoverColor default TColors.SysNone;
    /// <summary>테두리(표시/모양/색/모서리) — base Border. 카드형이라 기본 Rounded+표시.</summary>
    property Border;
    property TabStop default True;
    property OnClick;
  end;

implementation

{$REGION 'uses'}
uses
  { (its clNone ... are compression levels: the colour is written Vcl.Graphics.clNone here) }
  System.ZLib,      // .lottie(zip) 의 deflate 항목 풀기(raw deflate) - 외부 DLL 없이
  System.IOUtils,
  Winapi.Windows,
  Vcl.Graphics,   // TCanvas(Canvas.Handle=D2D BindDC용 HDC), TFont
  System.Log,          // 공통 로거(파일 읽기 실패 등 경고)
  Vcl.ThorVG;       // ThorVG 바인딩(tvg_*) + 공유 엔진 lifecycle
{$ENDREGION}

{ the first animations/*.json of a .lottie (a zip): its central directory read, the entry stored or deflated.
  nil when the archive is not one or has none (an entry over 64 MB is skipped: no Lottie JSON is that large). }
function LottieJsonFromZip(const AZip: TBytes): TBytes;
const
  EndOfDirectory = $06054B50;
  DirectoryEntry = $02014B50;
  LocalEntry = $04034B50;
  LargestEntry = 64 * 1024 * 1024;

  function Word16(AOffset: Int64): Integer;
  begin
    Result := AZip[AOffset] or (AZip[AOffset + 1] shl 8);
  end;

  function Word32(AOffset: Int64): Cardinal;
  begin
    Result := Cardinal(AZip[AOffset]) or (Cardinal(AZip[AOffset + 1]) shl 8) or (Cardinal(AZip[AOffset + 2]) shl 16) or
      (Cardinal(AZip[AOffset + 3]) shl 24);
  end;

begin
  Result := nil;
  var Size := Length(AZip);

  { the end of the central directory: the last record of the archive, a comment of up to 64 KB after it }
  var EndAt := Size - 22;
  while (EndAt >= 0) and (EndAt >= Size - 22 - 65535) and (Word32(EndAt) <> EndOfDirectory) do
    Dec(EndAt);

  if EndAt < 0 then
    Exit;

  var Count := Word16(EndAt + 10);
  var At := Int64(Word32(EndAt + 16));
  for var Entry := 1 to Count do
  begin
    if (At + 46 > Size) or (Word32(At) <> DirectoryEntry) then
      Exit;

    var Method := Word16(At + 10);
    var PackedSize := Int64(Word32(At + 20));
    var Unpacked := Int64(Word32(At + 24));
    var NameLength := Word16(At + 28);
    var Next := At + 46 + NameLength + Word16(At + 30) + Word16(At + 32);
    var LocalAt := Int64(Word32(At + 42));
    if At + 46 + NameLength > Size then
      Exit;

    var Name := LowerCase(TEncoding.UTF8.GetString(AZip, At + 46, NameLength)).Replace('\', '/');
    At := Next;
    if not (Name.EndsWith('.json') and Name.Contains('animations/')) or (Unpacked > LargestEntry) then
      Continue;

    if (LocalAt + 30 > Size) or (Word32(LocalAt) <> LocalEntry) then
      Exit;

    var DataAt := LocalAt + 30 + Word16(LocalAt + 26) + Word16(LocalAt + 28);
    if DataAt + PackedSize > Size then
      Exit;

    case Method of
      0:
        Result := Copy(AZip, DataAt, PackedSize);
      8:
        begin
          var Source := TBytesStream.Create(Copy(AZip, DataAt, PackedSize));
          { raw deflate (no zlib header): windowBits -15 }
          var Inflater := TZDecompressionStream.Create(Source, -15, True);
          try
            SetLength(Result, Unpacked);
            if (Unpacked > 0) and (Inflater.Read(Result[0], Unpacked) <> Unpacked) then
              Result := nil;
          finally
            Inflater.Free;
          end;
        end;
    end;

    Exit;
  end;
end;

// Lottie 파일에서 JSON 바이트를 읽는다. .lottie(dotLottie zip, 'PK')는 내부 animations/*.json 추출,
// 그 외는 raw Lottie JSON 그대로. 실패(부재/읽기오류/손상 아카이브) 시 nil — 예외는 전파하지 않는다.
function ReadLottieJsonFromFile(const APath: string): TBytes;
begin
  Result := nil;
  if not TFile.Exists(APath) then
  begin
    Exit;
  end;

  var LBytes: TBytes;
  try
    LBytes := TFile.ReadAllBytes(APath);
  except
    on E: Exception do
    begin
      // 잠금/권한 등 읽기 실패가 CreateWnd/Resize 로 전파되지 않도록 흡수(리사이즈 예외 루프 방지)
      TLog.Instance.Warn(Format('Lottie 파일 읽기 실패: %s (%s: %s)', [APath, E.ClassName, E.Message]), 'Lottie');
      Exit;
    end;
  end;

  if Length(LBytes) < 2 then
  begin
    Exit;
  end;

  if (LBytes[0] = Ord('P')) and (LBytes[1] = Ord('K')) then
  begin
    try
      Result := LottieJsonFromZip(LBytes);
    except
      on E: Exception do
      begin
        // 손상 아카이브 — 로드 실패(nil)로 처리하고 호출자에게 예외를 올리지 않는다
        TLog.Instance.Warn(Format('.lottie 아카이브 해제 실패: %s (%s: %s)', [APath, E.ClassName, E.Message]), 'Lottie');
        Result := nil;
      end;
    end;
  end
  else
  begin
    Result := LBytes;
  end;
end;

{$REGION 'TLottieAnimation'}
destructor TLottieAnimation.Destroy;
begin
  ClearHandles;
  inherited;
end;

procedure TLottieAnimation.ClearHandles;
begin
  if FAnimation <> nil then
  begin
    tvg_animation_del(FAnimation);   // 컨트롤러 해제(picture 는 canvas 소유)
    FAnimation := nil;
  end;

  if FCanvas <> nil then
  begin
    tvg_canvas_destroy(FCanvas);     // 추가된 picture 함께 해제
    FCanvas := nil;
  end;

  if FLoaded then
  begin
    ThorVGEngineRelease;
    FLoaded := False;
  end;
end;

function TLottieAnimation.LoadLottieBytes(const AJson: TBytes): Boolean;
var
  LPicture: Pointer;
  LTotalFrames: Single;
begin
  Result := False;
  if Length(AJson) < 2 then
  begin
    Exit;
  end;

  FCanvas := tvg_swcanvas_create(0);
  if FCanvas = nil then
  begin
    Exit;
  end;

  // 렌더 타깃 = 내부 버퍼(ARGB8888). stride = FWidth.
  tvg_swcanvas_set_target(FCanvas, PCardinal(FBuffer), FWidth, FWidth, FHeight, TVG_COLORSPACE_ARGB8888);

  FAnimation := tvg_animation_new;
  if FAnimation = nil then
  begin
    Exit;
  end;

  LPicture := tvg_animation_get_picture(FAnimation);
  if LPicture = nil then
  begin
    Exit;
  end;

  // copy=True: ThorVG 가 데이터를 복사하므로 AJson 은 이후 해제해도 됨.
  if tvg_picture_load_data(LPicture, PAnsiChar(@AJson[0]), Length(AJson), 'lottie', nil, True) <> TVG_RESULT_SUCCESS then
  begin
    Exit;
  end;

  tvg_picture_set_size(LPicture, FWidth, FHeight);

  // tvg_canvas_add: at 파라미터 없는 append(insert at=nil 버그 우회). add 가 picture 소유권 인수.
  if tvg_canvas_add(FCanvas, LPicture) <> TVG_RESULT_SUCCESS then
  begin
    Exit;
  end;

  LTotalFrames := 0;
  tvg_animation_get_total_frame(FAnimation, LTotalFrames);
  FTotalFrames := Trunc(LTotalFrames);
  if FTotalFrames < 1 then
  begin
    FTotalFrames := 1;
  end;

  // ThorVG 는 fps 를 직접 노출하지 않음 — Lottie 기본 30fps 로 가정(소비자 타이밍용).
  FFps := 30;

  Result := True;
end;

function TLottieAnimation.LoadBytes(const AJson: TBytes; AWidth, AHeight: Integer): Boolean;
begin
  Result := False;

  // 재호출 시 기존 캔버스/애니메이션 핸들·엔진 참조 누수 방지
  ClearHandles;

  // lumithorvg.dll 부재 시 delay-load 예외 없이 조용히 실패
  if not ThorVGAvailable then
  begin
    Exit;
  end;

  if (AWidth <= 0) or (AHeight <= 0) or (Length(AJson) < 2) then
  begin
    Exit;
  end;

  FWidth := AWidth;
  FHeight := AHeight;
  SetLength(FBuffer, FWidth * FHeight);

  ThorVGEngineAcquire;
  if not LoadLottieBytes(AJson) then
  begin
    // 실패 시 부분 생성 자원 정리
    if FAnimation <> nil then
    begin
      tvg_animation_del(FAnimation);
      FAnimation := nil;
    end;

    if FCanvas <> nil then
    begin
      tvg_canvas_destroy(FCanvas);
      FCanvas := nil;
    end;

    ThorVGEngineRelease;
    Exit;
  end;

  FLoaded := True;
  Result := True;
end;

function TLottieAnimation.LoadFile(const APath: string; AWidth, AHeight: Integer): Boolean;
begin
  Result := LoadBytes(ReadLottieJsonFromFile(APath), AWidth, AHeight);
end;

function TLottieAnimation.RenderFrame(AFrameIndex: Integer): Boolean;
begin
  Result := False;
  if not FLoaded then
  begin
    Exit;
  end;

  if AFrameIndex < 0 then
  begin
    AFrameIndex := 0;
  end;

  if AFrameIndex > FTotalFrames - 1 then
  begin
    AFrameIndex := FTotalFrames - 1;
  end;

  { the frame it is on already (the first, just loaded) is not an error: drawn as it is }
  var FrameSet := tvg_animation_set_frame(FAnimation, AFrameIndex);
  if (FrameSet <> TVG_RESULT_SUCCESS) and (FrameSet <> TVG_RESULT_INSUFFICIENT_CONDITION) then
  begin
    Exit;
  end;

  tvg_canvas_update(FCanvas);
  if (tvg_canvas_draw(FCanvas, True) = TVG_RESULT_SUCCESS) and
     (tvg_canvas_sync(FCanvas) = TVG_RESULT_SUCCESS) then
  begin
    Result := True;
  end;
end;

function TLottieAnimation.BufferPtr: Pointer;
begin
  if Length(FBuffer) > 0 then
  begin
    Result := @FBuffer[0];
  end
  else
  begin
    Result := nil;
  end;
end;
{$ENDREGION}

{$REGION 'TLottieControl'}
constructor TLottieControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSpeed := 1.0;
  Width := 96;
  Height := 96;
end;

destructor TLottieControl.Destroy;
begin
  StopTimer;
  FreeAndNil(FAnim);
  inherited;
end;

procedure TLottieControl.DefineProperties(AFiler: TFiler);
begin
  inherited;

  AFiler.DefineBinaryProperty('SourceData', ReadSourceData, WriteSourceData, FEmbedded);
end;

function TLottieControl.IsSpeedStored: Boolean;
begin
  Result := FSpeed <> 1.0;
end;

procedure TLottieControl.LoadFromFile(const APath: string);
begin
  SetSource(APath);
end;

procedure TLottieControl.ReadSourceData(AStream: TStream);
begin
  var LBytes: TBytes;
  SetLength(LBytes, AStream.Size - AStream.Position);
  if Length(LBytes) > 0 then
  begin
    AStream.ReadBuffer(LBytes[0], Length(LBytes));
  end;

  FSourceBytes := LBytes;
  FEmbedded := Length(LBytes) > 0;
  ReloadAnim;
  StartIfNeeded;
end;

procedure TLottieControl.SetSource(const AValue: string);
begin
  if FSource = AValue then
  begin
    Exit;
  end;

  FSource := AValue;
  FSourceBytes := nil;   // 소스 변경 — JSON 캐시 무효화(다음 로드 시 파일에서 재추출)
  FEmbedded := False;

  // 설계 화면에서 고른 파일은 내용을 싣고 이름만 남긴다 — 읽는 중(.dfm)에는 SourceData 가 뒤따라온다.
  if (csDesigning in ComponentState) and not (csLoading in ComponentState) and TPath.IsPathRooted(AValue) then
  begin
    var LBytes := ReadLottieJsonFromFile(AValue);
    if LBytes <> nil then
    begin
      FSourceBytes := LBytes;
      FEmbedded := True;
      FSource := TPath.GetFileName(AValue);
    end;
  end;

  ReloadAnim;
  StartIfNeeded;
end;

procedure TLottieControl.WriteSourceData(AStream: TStream);
begin
  if Length(FSourceBytes) > 0 then
  begin
    AStream.WriteBuffer(FSourceBytes[0], Length(FSourceBytes));
  end;
end;

procedure TLottieControl.SetSpeed(const AValue: Double);
begin
  var LVal := AValue;
  if LVal <= 0 then
  begin
    LVal := 1.0;
  end;

  if FSpeed = LVal then
  begin
    Exit;
  end;

  FSpeed := LVal;
  if FTimerOn then
  begin
    StopTimer;
    StartTimer;
  end;
end;

function TLottieControl.TotalFrames: Integer;
begin
  if (FAnim <> nil) and FAnim.Loaded then
  begin
    Result := FAnim.TotalFrames;
  end
  else
  begin
    Result := 0;
  end;
end;

function TLottieControl.IntervalMs: Integer;
begin
  var LFps := 30.0;
  if (FAnim <> nil) and (FAnim.FPS > 0) then
  begin
    LFps := FAnim.FPS;
  end;

  var LEff := LFps * FSpeed;
  if LEff < 1 then
  begin
    LEff := 1;
  end;

  Result := Round(1000 / LEff);
  if Result < 10 then
  begin
    Result := 10;
  end;
end;

procedure TLottieControl.StartTimer;
begin
  if FTimerOn or (not HandleAllocated) then
  begin
    Exit;
  end;

  SetTimer(Handle, 1, IntervalMs, nil);
  FTimerOn := True;
end;

procedure TLottieControl.StopTimer;
begin
  if not FTimerOn then
  begin
    Exit;
  end;

  if HandleAllocated then
  begin
    KillTimer(Handle, 1);
  end;

  FTimerOn := False;
end;

procedure TLottieControl.CMVisibleChanged(var AMsg: TMessage);
begin
  inherited;
  if not Visible then
  begin
    // 비가시 상태 — 타이머 중지(불필요한 프레임 진행/렌더 방지). FPlaying 은 유지해 재표시 시 재개.
    StopTimer;
  end
  else
  begin
    if FPlaying then
    begin
      StartTimer;
    end
    else
    begin
      StartIfNeeded;
    end;
  end;
end;

procedure TLottieControl.WMTimer(var AMsg: TWMTimer);
begin
  // 우리 타이머(ID=1)가 아니면 기본 처리에 위임
  if AMsg.TimerID <> 1 then
  begin
    inherited;
    Exit;
  end;

  if (FAnim = nil) or (not FAnim.Loaded) or (not FPlaying) then
  begin
    Exit;
  end;

  Inc(FFrame);
  if FFrame >= FAnim.TotalFrames then
  begin
    if FLoopPlay then
    begin
      FFrame := 0;
    end
    else
    begin
      FFrame := FAnim.TotalFrames - 1;
      FAnim.RenderFrame(FFrame);
      Invalidate;
      StopInternal(False);
      DoAnimComplete;
      Exit;
    end;
  end;

  FAnim.RenderFrame(FFrame);
  Invalidate;
end;

procedure TLottieControl.ReloadAnim;
begin
  StopTimer;
  FPlaying := False;
  FFrame := 0;
  FreeAndNil(FAnim);

  if ((FSource = '') and not FEmbedded) or (not HandleAllocated) then
  begin
    Exit;
  end;

  if (ClientWidth <= 0) or (ClientHeight <= 0) then
  begin
    Exit;
  end;

  // 파일→JSON 추출은 최초 1회만 — Resize 재로드는 캐시 bytes(메모리 경로)로 처리
  if (FSourceBytes = nil) and not FEmbedded then
  begin
    FSourceBytes := ReadLottieJsonFromFile(FSource);
  end;

  if FSourceBytes = nil then
  begin
    Invalidate;
    Exit;
  end;

  FLoadedWidth := ClientWidth;
  FLoadedHeight := ClientHeight;
  FAnim := TLottieAnimation.Create;
  if FAnim.LoadBytes(FSourceBytes, ClientWidth, ClientHeight) then
  begin
    FAnim.RenderFrame(0);
  end
  else
  begin
    FreeAndNil(FAnim);
  end;

  Invalidate;
end;

procedure TLottieControl.PlayInternal(ALoop: Boolean);
begin
  if (FAnim = nil) or (not FAnim.Loaded) then
  begin
    Exit;
  end;

  FLoopPlay := ALoop;
  FFrame := 0;
  FAnim.RenderFrame(0);
  Invalidate;
  FPlaying := True;
  StartTimer;
end;

procedure TLottieControl.StopInternal(AResetFrame: Boolean);
begin
  StopTimer;
  FPlaying := False;

  if AResetFrame and (FAnim <> nil) and FAnim.Loaded then
  begin
    FFrame := 0;
    FAnim.RenderFrame(0);
    Invalidate;
  end;
end;

procedure TLottieControl.SetLoopMode(ALoop: Boolean);
begin
  FLoopPlay := ALoop;
end;

procedure TLottieControl.DrawFrame(const ADest: TRect);
begin
  if (FAnim = nil) or (not FAnim.Loaded) or (FAnim.BufferPtr = nil) then
  begin
    Exit;
  end;

  var LBmp := D2D.CreateBitmapFromBuffer(FAnim.BufferPtr, FAnim.Width, FAnim.Height);
  if LBmp <> nil then
  begin
    D2D.DrawBitmap(LBmp, ADest);
  end;
end;

procedure TLottieControl.DoAnimComplete;
begin
  // 베이스: 없음. 서브클래스에서 재정의.
end;

procedure TLottieControl.StartIfNeeded;
begin
  // 베이스: 없음. 서브클래스(뷰어=AutoPlay, 버튼=활성체크)에서 재정의.
end;

procedure TLottieControl.CreateWnd;
begin
  inherited;
  ReloadAnim;
  StartIfNeeded;
end;

procedure TLottieControl.Resize;
begin
  inherited;

  { 주의: 크기가 실제로 달라졌을 때만 다시 읽는다 — Resize 는 위치만 바뀌어도 온다. }
  if (FAnim <> nil) and (ClientWidth = FLoadedWidth) and (ClientHeight = FLoadedHeight) then
  begin
    Exit;
  end;

  { 벡터라 새 크기로 재로드해 선명하게 — 재생 상태와 보던 프레임을 유지한다. }
  var LWasPlaying := FPlaying;
  var LWasLoop := FLoopPlay;
  var LFrame := FFrame;
  ReloadAnim;

  if LWasPlaying then
  begin
    PlayInternal(LWasLoop);
  end;

  if (FAnim <> nil) and FAnim.Loaded and (LFrame > 0) and (LFrame < FAnim.TotalFrames) then
  begin
    FFrame := LFrame;
    FAnim.RenderFrame(FFrame);
    Invalidate;
  end;
end;
{$ENDREGION}

{$REGION 'TLottieViewer'}
constructor TLottieViewer.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  { 주의: <b>TabStop 을 켜야 KeyDown 에 닿는다</b> — 끄면 Space/Enter 재생·정지와 Home
    되감기가 전부 죽은 코드가 된다. }
  TabStop := True;
  FAutoPlay := True;
  FLoop := True;
end;

procedure TLottieViewer.SetLoop(const AValue: Boolean);
begin
  if FLoop = AValue then
  begin
    Exit;
  end;

  FLoop := AValue;
  if Playing then
  begin
    SetLoopMode(FLoop);
  end;
end;

procedure TLottieViewer.StartIfNeeded;
begin
  if FAutoPlay and not (csDesigning in ComponentState) then
  begin
    Play;
  end;
end;

procedure TLottieViewer.Play;
begin
  PlayInternal(FLoop);
end;

procedure TLottieViewer.Stop;
begin
  StopInternal(True);
end;

procedure TLottieViewer.DoAnimComplete;
begin
  if Assigned(FOnComplete) then
  begin
    FOnComplete(Self);
  end;
end;

procedure TLottieViewer.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(ParentBgColor);
  DrawFrame(ClientRect);
end;

function TLottieViewer.UIARole: TUIARole;
begin
  Result := urImage;
end;

function TLottieViewer.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TLottieViewer.UIAValue: string;
begin
  Result := '';
end;

function TLottieViewer.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TLottieViewer.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TLottieViewer.UIAInvoke;
begin
  // 애니메이션 뷰어 — Invoke 패턴 미지원(no-op).
end;

function TLottieViewer.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TLottieViewer.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TLottieViewer.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TLottieViewer.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원(no-op).
end;

function TLottieViewer.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TLottieViewer.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TLottieViewer.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TLottieViewer.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TLottieViewer.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TLottieViewer.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TLottieViewer.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TLottieViewer.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TLottieViewer.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TLottieViewer.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TLottieViewer.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

{$REGION 'TLottieButton'}
constructor TLottieButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TabStop := True;
  FTrigger := ltFocusOrHover;
  FPlayMode := lpmLoopWhileActive;
  FColor := clWhite;
  FHoverColor := Vcl.Graphics.clNone;

  { 카드형 기본: 라운드 테두리 표시 — 현재값 + dfm stored 기본값을 함께 설정 }
  Border.InitDefaults(True, bscRounded, clSilver, 8);

  Width := 120;
  Height := 120;
end;

function TLottieButton.IsActive: Boolean;
begin
  Result := ((FTrigger in [ltFocus, ltFocusOrHover]) and FFocusedNow) or
            ((FTrigger in [ltHover, ltFocusOrHover]) and FHovering);
end;

procedure TLottieButton.UpdateAnimState;
begin
  if IsActive then
  begin
    if not Playing then
    begin
      PlayInternal(FPlayMode = lpmLoopWhileActive);
    end;
  end
  else
  begin
    { 비활성: 반복모드면 즉시 정지(정지화면). 1회모드는 진행 중 재생을 끝까지 두어 자연 종료. }
    if FPlayMode = lpmLoopWhileActive then
    begin
      StopInternal(True);
    end;
  end;
end;

procedure TLottieButton.StartIfNeeded;
begin
  UpdateAnimState;
end;

procedure TLottieButton.DoEnter;
begin
  inherited;
  FFocusedNow := True;
  UpdateAnimState;
  Invalidate;
end;

procedure TLottieButton.DoExit;
begin
  inherited;
  FFocusedNow := False;
  UpdateAnimState;
  Invalidate;
end;

procedure TLottieButton.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;
  FHovering := True;
  UpdateAnimState;
  Invalidate;
end;

procedure TLottieButton.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  FHovering := False;
  UpdateAnimState;
  Invalidate;
end;

procedure TLottieButton.Click;
begin
  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  inherited;
end;

procedure TLottieButton.DoAnimComplete;
begin
  // 1회 재생 종료 — 마지막 프레임에서 정지(추가 동작 없음).
end;

procedure TLottieButton.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(ParentBgColor);

  var LRadius := MulDiv(Border.CornerRadius, CurrentPPI, 96);
  var LBw := BorderThickness;   { base: 표시 중이면 DPI 스케일 두께, 아니면 0 }

  { 테두리 외곽선이 잘리지 않도록 두께만큼 안쪽으로 }
  var LBox := ClientRect;
  if LBw > 0 then
  begin
    InflateRect(LBox, -LBw, -LBw);
  end;

  { 배경(호버색 우선) }
  var LBg := FColor;
  if FHovering and (FHoverColor <> Vcl.Graphics.clNone) then
  begin
    LBg := FHoverColor;
  end;

  if LBg <> Vcl.Graphics.clNone then
  begin
    D2D.FillRoundRect(LBox, LRadius, LBg);
  end;

  { 애니메이션 영역(패딩 + 캡션 스트립 제외) }
  var LPad := MulDiv(8, CurrentPPI, 96);
  var LAnimR := LBox;
  InflateRect(LAnimR, -LPad, -LPad);

  var LCapH := 0;
  if FCaption <> '' then
  begin
    LCapH := MulDiv(20, CurrentPPI, 96);
    LAnimR.Bottom := LAnimR.Bottom - LCapH;
  end;

  if (LAnimR.Width > 0) and (LAnimR.Height > 0) then
  begin
    DrawFrame(LAnimR);
  end;

  { 캡션 }
  if FCaption <> '' then
  begin
    var LCapR := Rect(LBox.Left, LBox.Bottom - LCapH - LPad div 2, LBox.Right, LBox.Bottom - LPad div 2);
    D2D.DrawTextRect(LCapR, FCaption, taCenter, Font.Color);
  end;

  { 테두리 — base Border(표시/색/모양/모서리 + 스타일시트·테마 캐스케이드) }
  DrawBorder;

  { 포커스 링 }
  if FFocusedNow then
  begin
    D2D.DrawRoundRectOutline(LBox, LRadius, clHighlight, 1.0, LBw + 1);
  end;
end;

function TLottieButton.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TLottieButton.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  FCaption := Caption;
  Invalidate;
end;

procedure TLottieButton.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Invalidate;
  end;
end;

procedure TLottieButton.SetHoverColor(const AValue: TColor);
begin
  if FHoverColor <> AValue then
  begin
    FHoverColor := AValue;
    Invalidate;
  end;
end;

function TLottieButton.UIARole: TUIARole;
begin
  Result := urButton;
end;

function TLottieButton.UIAName: string;
begin
  Result := UIACaptionName(FCaption);
  if Result = '' then
  begin
    Result := Hint;
  end;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TLottieButton.UIAValue: string;
begin
  Result := '';
end;

function TLottieButton.UIAPatterns: TUIAPatterns;
begin
  Result := [upInvoke];
end;

function TLottieButton.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TLottieButton.UIAInvoke;
begin
  if Enabled then
  begin
    Click;
  end;
end;

function TLottieButton.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TLottieButton.UIAToggle;
begin
  // Toggle 패턴 미지원(Invoke 로 노출) — 무동작.
end;

function TLottieButton.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TLottieButton.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원(Invoke 로 노출) — 무동작.
end;

function TLottieButton.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TLottieButton.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TLottieButton.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TLottieButton.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TLottieButton.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TLottieButton.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TLottieButton.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TLottieButton.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TLottieButton.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TLottieButton.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TLottieButton.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}


{$REGION 'TLottieViewer (키보드)'}
procedure TLottieViewer.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  case AKey of
    VK_SPACE, VK_RETURN:
    begin
      { 표준 미디어 조작 — 누를 때마다 뒤집는다. }
      if Playing then
      begin
        Stop;
      end
      else
      begin
        Play;
      end;

      AKey := 0;
    end;

    VK_HOME:
    begin
      { 처음으로 되돌린다 — 멈춘 채로 첫 프레임을 보여 준다. }
      Stop;
      AKey := 0;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;
{$ENDREGION}

function TLottieControl.AutomationKind: TAutomationKind;
begin
  Result := akImage;
end;

end.
