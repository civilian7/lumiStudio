/// <summary>
///   lumithorvg.dll Delphi 바인딩 + 고수준 렌더 헬퍼. ThorVG(SVG/Lottie/.lottie 벡터 렌더 엔진).
/// </summary>
/// <remarks>
///   capi 바인딩(tvg_*)과 RenderSvgToBuffer 를 한 유닛에 둔다(.Api 분리 이득 없음).
///   cdecl + opaque handle. SW 캔버스로 프레임을 ARGB8888 버퍼에 렌더한다
///   (SVG 아이콘 비트맵, Lottie 애니메이션 프레임). Win64 전용.
/// </remarks>
unit Vcl.ThorVG;

{ delayed 는 Win32/Win64 만 지원 → W1002 SYMBOL_PLATFORM 워닝 억제(Win64 전용). }
{$WARN SYMBOL_PLATFORM OFF}

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>불투명 캔버스 핸들</summary>
  Tvg_Canvas = Pointer;
  /// <summary>불투명 페인트 핸들(픽처/도형)</summary>
  Tvg_Paint = Pointer;
  /// <summary>불투명 애니메이션 핸들(Lottie)</summary>
  Tvg_Animation = Pointer;

const
  ThorVGDll = 'lumithorvg.dll';

  { Tvg_Result }
  TVG_RESULT_SUCCESS = 0;
  { what tvg_animation_set_frame answers for the frame it is on already }
  TVG_RESULT_INSUFFICIENT_CONDITION = 2;

  { Tvg_Colorspace }
  TVG_COLORSPACE_ABGR8888 = 0;
  TVG_COLORSPACE_ARGB8888 = 1;   // uint32 0xAARRGGBB → LE 메모리 B,G,R,A = D2D B8G8R8A8(premul)

  { Tvg_Engine_Option }
  TVG_ENGINE_OPTION_NONE    = 0;
  TVG_ENGINE_OPTION_DEFAULT = 1;

{$REGION 'ThorVG capi (tvg_*)'}
{ 엔진 }
/// <summary>ThorVG 엔진 참조를 획득한다. 최초 호출에서 threads 개의 작업 스레드로 엔진을 초기화한다.</summary>
function tvg_engine_init(threads: Cardinal): Integer; cdecl; external ThorVGDll delayed;
/// <summary>ThorVG 엔진 참조를 해제한다. 마지막 참조 해제 시 엔진을 종료한다.</summary>
function tvg_engine_term: Integer; cdecl; external ThorVGDll delayed;

{ SW 캔버스 }
/// <summary>지정한 엔진 옵션으로 소프트웨어 렌더링 캔버스를 생성한다.</summary>
/// <returns>캔버스 핸들. 엔진이 초기화되지 않았으면 nil.</returns>
function tvg_swcanvas_create(op: Integer): Tvg_Canvas; cdecl; external ThorVGDll delayed;
/// <summary>호출자 소유의 32비트 픽셀 버퍼를 소프트웨어 캔버스의 출력 대상으로 지정한다.</summary>
/// <param name="stride">버퍼에서 다음 행까지의 간격(32비트 픽셀 단위).</param>
function tvg_swcanvas_set_target(canvas: Tvg_Canvas; buffer: PCardinal; stride, w, h: Cardinal; cs: Integer): Integer; cdecl; external ThorVGDll delayed;
/// <summary>캔버스를 파괴하고 캔버스가 보유한 페인트 참조를 해제한다.</summary>
function tvg_canvas_destroy(canvas: Tvg_Canvas): Integer; cdecl; external ThorVGDll delayed;
/// <summary>캔버스에 있는 at 페인트 바로 앞에 target 을 삽입한다. at 이 nil 이면 오류를 반환한다.</summary>
function tvg_canvas_insert(canvas: Tvg_Canvas; target: Tvg_Paint; at: Tvg_Paint): Integer; cdecl; external ThorVGDll delayed;
/// <summary>캔버스에서 지정한 페인트를 제거하고 그 참조를 해제한다. paint 가 nil 이면 모두 제거한다.</summary>
function tvg_canvas_remove(canvas: Tvg_Canvas; paint: Tvg_Paint): Integer; cdecl; external ThorVGDll delayed;
/// <summary>캔버스의 페인트 변경 사항을 반영해 그리기에 필요한 데이터를 갱신한다.</summary>
function tvg_canvas_update(canvas: Tvg_Canvas): Integer; cdecl; external ThorVGDll delayed;
/// <summary>캔버스의 페인트를 출력 버퍼에 그린다. clear 가 True 이면 그리기 전에 버퍼를 지운다.</summary>
function tvg_canvas_draw(canvas: Tvg_Canvas; clear: Boolean): Integer; cdecl; external ThorVGDll delayed;
/// <summary>캔버스의 렌더링이 끝날 때까지 기다려 출력 버퍼를 읽을 수 있게 한다.</summary>
function tvg_canvas_sync(canvas: Tvg_Canvas): Integer; cdecl; external ThorVGDll delayed;
// 캔버스에 페인트 추가 (tvg_canvas_insert(at=nil) 버그 우회용 append 전용)
/// <summary>캔버스의 그리기 순서 맨 뒤에 페인트를 추가하고 그 참조를 보유한다.</summary>
function tvg_canvas_add(canvas: Tvg_Canvas; paint: Tvg_Paint): Integer; cdecl; external ThorVGDll delayed;

{ 애니메이션 (Lottie) }
/// <summary>Lottie 재생을 제어할 애니메이션과 데이터를 로드할 픽처를 함께 생성한다.</summary>
function tvg_animation_new: Tvg_Animation; cdecl; external ThorVGDll delayed;
/// <summary>애니메이션을 삭제하고 애니메이션이 보유한 픽처 참조를 해제한다.</summary>
function tvg_animation_del(animation: Tvg_Animation): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Lottie 데이터를 로드하고 캔버스에 그릴 때 사용하는 픽처 핸들을 반환한다.</summary>
function tvg_animation_get_picture(animation: Tvg_Animation): Tvg_Paint; cdecl; external ThorVGDll delayed;
/// <summary>재생 구간 시작을 0 으로 하여 지정한 프레임으로 픽처를 갱신한다.</summary>
function tvg_animation_set_frame(animation: Tvg_Animation; no: Single): Integer; cdecl; external ThorVGDll delayed;
/// <summary>현재 재생 구간의 프레임 수를 cnt 에 기록한다.</summary>
/// <remarks>주의: 애니메이션 데이터가 로드되지 않았거나 재생할 수 없는 픽처이면 성공을 반환하면서 cnt 에 0 을 기록한다.</remarks>
function tvg_animation_get_total_frame(animation: Tvg_Animation; out cnt: Single): Integer; cdecl; external ThorVGDll delayed;
/// <summary>현재 재생 구간의 재생 시간(초)을 duration 에 기록한다.</summary>
/// <remarks>주의: 애니메이션 데이터가 로드되지 않았거나 재생할 수 없는 픽처이면 성공을 반환하면서 duration 에 0 을 기록한다.</remarks>
function tvg_animation_get_duration(animation: Tvg_Animation; out duration: Single): Integer; cdecl; external ThorVGDll delayed;

{ 픽처 (이미지/벡터) }
/// <summary>지정한 경로의 이미지 파일을 픽처에 로드한다.</summary>
function tvg_picture_load(picture: Tvg_Paint; const path: PAnsiChar): Integer; cdecl; external ThorVGDll delayed;
/// <summary>픽처를 렌더링할 너비와 높이를 픽셀 단위로 지정한다.</summary>
function tvg_picture_set_size(picture: Tvg_Paint; w, h: Single): Integer; cdecl; external ThorVGDll delayed;
/// <summary>로드한 픽처에 현재 설정된 너비와 높이를 w 와 h 에 기록한다.</summary>
function tvg_picture_get_size(picture: Tvg_Paint; out w, h: Single): Integer; cdecl; external ThorVGDll delayed;
/// <summary>이미지 데이터를 로드할 빈 픽처를 생성한다.</summary>
function tvg_picture_new: Tvg_Paint; cdecl; external ThorVGDll delayed;
// SVG/Lottie 문자열(메모리) 로드 — mimetype 'svg' 또는 'lottie'
/// <summary>지정한 바이트 길이와 형식에 따라 메모리의 이미지 데이터를 픽처에 로드한다.</summary>
/// <remarks>주의: copy 가 False 이면 엔진이 원본 데이터를 참조하므로 픽처를 사용하는 동안 원본 버퍼를 유지한다.</remarks>
function tvg_picture_load_data(picture: Tvg_Paint; const data: PAnsiChar; size: Cardinal; const mimetype: PAnsiChar; const rpath: PAnsiChar; copy: Boolean): Integer; cdecl; external ThorVGDll delayed;

{ 페인트 — capi 에 tvg_paint_del 이 없어 tvg_paint_unref(paint, True) 래퍼로 구현. }
/// <summary>페인트 참조를 해제하고 남은 참조가 없으면 페인트를 삭제한다.</summary>
/// <returns>참조 해제 결과와 관계없이 TVG_RESULT_SUCCESS.</returns>
function tvg_paint_del(paint: Tvg_Paint): Integer;
{$ENDREGION}

/// <summary>lumithorvg.dll 로드 가능 여부를 반환한다. 최초 호출 시 LoadLibrary 프로브 후 결과를
///   캐시한다(성공 시 핸들을 유지해 delay-load 가 동일 모듈을 재사용). DLL 부재 시 delay-load
///   예외(EExternalException)가 CreateWnd/폼 생성으로 전파되는 것을 막기 위한 사전 가드.</summary>
function ThorVGAvailable: Boolean;

/// <summary>SVG 문자열(UTF-8)을 AWidth×AHeight ARGB8888 버퍼로 렌더한다.</summary>
/// <returns>성공 시 True. ABuffer 는 호출자 소유(Length = AWidth*AHeight).
///   lumithorvg.dll 부재 시 tvg_* 호출 없이 False.</returns>
function RenderSvgToBuffer(const ASvgUtf8: AnsiString; AWidth, AHeight: Integer; var ABuffer: TArray<Cardinal>): Boolean;

/// <summary>ThorVG 엔진 참조를 획득한다(참조 카운트, 스레드 안전). 렌더 전에 호출하고
///   사용 후 ThorVGEngineRelease 로 짝을 맞춘다. SVG/Lottie 소비자가 엔진 lifecycle 을 공유한다.</summary>
procedure ThorVGEngineAcquire;
/// <summary>ThorVG 엔진 참조를 해제한다. 마지막 참조 해제 시 엔진을 종료한다.</summary>
procedure ThorVGEngineRelease;

implementation

{$REGION 'uses'}
uses
  System.SyncObjs,
  System.DllLoader;
{$ENDREGION}

// tvg_paint_unref 는 내부 구현 전용 — 소비자는 tvg_paint_del 만 사용할 것
function tvg_paint_unref(paint: Tvg_Paint; free: Boolean): Word; cdecl; external ThorVGDll delayed;

function tvg_paint_del(paint: Tvg_Paint): Integer;
begin
  tvg_paint_unref(paint, True);
  Result := TVG_RESULT_SUCCESS;
end;

var
  GEngineLock: TCriticalSection = nil;
  GEngineStarted: Boolean = False;   // 엔진을 켰다 — 유닛이 정리될 때 한 번 내린다
  GEngineRefCount: Integer = 0;
  GDllChecked: Boolean = False;
  GDllAvailable: Boolean = False;

function ThorVGAvailable: Boolean;
begin
  { 주의: 유닛이 정리된 뒤(프로세스 종료 중)에도 늦게 해제되는 컨트롤이 이리 온다. 잠금은 이미 없으므로
    「쓸 수 없다」로 답한다 — 없는 잠금에 들어가면 종료가 접근 위반으로 끝난다. }
  if GEngineLock = nil then
  begin
    Exit(False);
  end;

  if not GDllChecked then
  begin
    GEngineLock.Enter;
    try
      if not GDllChecked then
      begin
        // 프로브 성공 시 핸들은 유지한다(FreeLibrary 금지) — delay-load 가 동일 모듈을 재사용.
        GDllAvailable := TDllLoader.Load(ThorVGDll) <> 0;
        GDllChecked := True;
      end;
    finally
      GEngineLock.Leave;
    end;
  end;

  Result := GDllAvailable;
end;

// 호출자가 GEngineLock 을 보유한 상태에서 사용하는 내부 카운트 로직.
procedure DoEngineAcquire;
begin
  if not GEngineStarted then
  begin
    tvg_engine_init(0);
    GEngineStarted := True;
  end;

  Inc(GEngineRefCount);
end;

procedure DoEngineRelease;
begin
  { 주의: 마지막 참조가 풀려도 엔진을 <b>내리지 않는다</b>. SVG 를 구울 때마다 참조가 0→1→0 으로 오가므로, 그때마다
    엔진을 켜고 끄면 그림 하나마다 초기화 값을 다시 치른다. 한 번 켠 엔진은 유닛이 정리될 때 내린다. }
  if GEngineRefCount > 0 then
  begin
    Dec(GEngineRefCount);
  end;
end;

procedure ThorVGEngineAcquire;
begin
  // DLL 부재 시 no-op — delay-load 예외가 소비자(CreateWnd 등)로 전파되지 않게 한다.
  if not ThorVGAvailable then
  begin
    Exit;
  end;

  GEngineLock.Enter;
  try
    DoEngineAcquire;
  finally
    GEngineLock.Leave;
  end;
end;

procedure ThorVGEngineRelease;
begin
  // 유닛이 정리된 뒤다 — 엔진은 이미 내려갔다(ThorVGAvailable 의 주의 참조).
  if GEngineLock = nil then
  begin
    Exit;
  end;

  GEngineLock.Enter;
  try
    DoEngineRelease;
  finally
    GEngineLock.Leave;
  end;
end;

function RenderSvgToBuffer(const ASvgUtf8: AnsiString; AWidth, AHeight: Integer; var ABuffer: TArray<Cardinal>): Boolean;
begin
  Result := False;
  if not ThorVGAvailable then
  begin
    Exit;
  end;

  if (ASvgUtf8 = '') or (AWidth <= 0) or (AHeight <= 0) then
  begin
    Exit;
  end;

  SetLength(ABuffer, AWidth * AHeight);
  FillChar(ABuffer[0], Length(ABuffer) * SizeOf(Cardinal), 0);

  // 공유 엔진 참조카운트만 락(acquire/release 내부). 렌더 자체는 직렬화하지 않음
  // — SVG 렌더는 메인 스레드(Vcl.Svg) 전용이라 인스턴스별 캔버스에 락이 불필요.
  ThorVGEngineAcquire;
  try
    var LCanvas := tvg_swcanvas_create(0);
    if LCanvas = nil then
    begin
      Exit;
    end;

    try
      // target → picture load → add → draw → sync
      tvg_swcanvas_set_target(LCanvas, PCardinal(ABuffer), AWidth, AWidth, AHeight, TVG_COLORSPACE_ARGB8888);
      var LPic := tvg_picture_new;
      if LPic = nil then
      begin
        Exit;
      end;

      if tvg_picture_load_data(LPic, PAnsiChar(ASvgUtf8), Length(ASvgUtf8), 'svg', nil, True) <> TVG_RESULT_SUCCESS then
      begin
        tvg_paint_del(LPic);
        Exit;
      end;

      tvg_picture_set_size(LPic, AWidth, AHeight);
      // tvg_canvas_add: at 파라미터 없는 append (insert at=nil 버그 우회). add 가 picture 소유권 인수.
      if tvg_canvas_add(LCanvas, LPic) <> TVG_RESULT_SUCCESS then
      begin
        tvg_paint_del(LPic);
        Exit;
      end;

      if (tvg_canvas_draw(LCanvas, True) = TVG_RESULT_SUCCESS)
        and (tvg_canvas_sync(LCanvas) = TVG_RESULT_SUCCESS) then
      begin
        Result := True;
      end;

    finally
      tvg_canvas_destroy(LCanvas);  // canvas 가 추가된 paint 함께 해제
    end;

  finally
    ThorVGEngineRelease;
  end;
end;

initialization
  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(System.DllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);
  GEngineLock := TCriticalSection.Create;

finalization
  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);
  if GEngineStarted then
  begin
    try
      tvg_engine_term;
    except
      // 프로세스가 내려가는 중이다 — DLL 이 먼저 내려갔을 수 있다.
    end;

    GEngineStarted := False;
  end;

  FreeAndNil(GEngineLock);

end.
