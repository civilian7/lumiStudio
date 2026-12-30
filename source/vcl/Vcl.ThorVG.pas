/// <summary>
///   lumithorvg.dll Delphi binding + high level render helpers. ThorVG (SVG/Lottie/.lottie vector render engine).
/// </summary>
/// <remarks>
///   The capi binding (tvg_*) and RenderSvgToBuffer are in one unit (splitting into .Api gains nothing).
///   cdecl + opaque handles. Frames are rendered into an ARGB8888 buffer with the SW canvas
///   (SVG icon bitmaps, Lottie animation frames). Win64 only.
/// </remarks>
unit Vcl.ThorVG;

{ delayed is supported only on Win32/Win64 → suppresses the W1002 SYMBOL_PLATFORM warning (Win64 only). }
{$WARN SYMBOL_PLATFORM OFF}

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Opaque canvas handle</summary>
  Tvg_Canvas = Pointer;
  /// <summary>Opaque paint handle (picture/shape)</summary>
  Tvg_Paint = Pointer;
  /// <summary>Opaque animation handle (Lottie)</summary>
  Tvg_Animation = Pointer;

const
  ThorVGDll = 'lumithorvg.dll';

  { Tvg_Result }
  TVG_RESULT_SUCCESS = 0;
  { what tvg_animation_set_frame answers for the frame it is on already }
  TVG_RESULT_INSUFFICIENT_CONDITION = 2;

  { Tvg_Colorspace }
  TVG_COLORSPACE_ABGR8888 = 0;
  TVG_COLORSPACE_ARGB8888 = 1;   // uint32 0xAARRGGBB → LE memory B,G,R,A = D2D B8G8R8A8 (premul)

  { Tvg_Engine_Option }
  TVG_ENGINE_OPTION_NONE    = 0;
  TVG_ENGINE_OPTION_DEFAULT = 1;

{$REGION 'ThorVG capi (tvg_*)'}
{ Engine }
/// <summary>Acquires a ThorVG engine reference. The first call initializes the engine with threads worker
/// threads.</summary>
function tvg_engine_init(threads: Cardinal): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Releases a ThorVG engine reference. Releasing the last one shuts the engine down.</summary>
function tvg_engine_term: Integer; cdecl; external ThorVGDll delayed;

{ SW canvas }
/// <summary>Creates a software rendering canvas with the given engine options.</summary>
/// <returns>Canvas handle. nil if the engine is not initialized.</returns>
function tvg_swcanvas_create(op: Integer): Tvg_Canvas; cdecl; external ThorVGDll delayed;
/// <summary>Sets a caller-owned 32-bit pixel buffer as the output target of the software canvas.</summary>
/// <param name="stride">Distance to the next row in the buffer (in 32-bit pixels).</param>
function tvg_swcanvas_set_target(canvas: Tvg_Canvas; buffer: PCardinal; stride, w, h: Cardinal; cs: Integer): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Destroys the canvas and releases the paint references the canvas holds.</summary>
function tvg_canvas_destroy(canvas: Tvg_Canvas): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Inserts target just before the at paint in the canvas. Returns an error if at is nil.</summary>
function tvg_canvas_insert(canvas: Tvg_Canvas; target: Tvg_Paint; at: Tvg_Paint): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Removes the given paint from the canvas and releases its reference. If paint is nil, removes
/// all.</summary>
function tvg_canvas_remove(canvas: Tvg_Canvas; paint: Tvg_Paint): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Applies the paint changes of the canvas and updates the data needed for drawing.</summary>
function tvg_canvas_update(canvas: Tvg_Canvas): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Draws the canvas paints into the output buffer. If clear is True, clears the buffer before
/// drawing.</summary>
function tvg_canvas_draw(canvas: Tvg_Canvas; clear: Boolean): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Waits until the canvas rendering finishes so that the output buffer can be read.</summary>
function tvg_canvas_sync(canvas: Tvg_Canvas): Integer; cdecl; external ThorVGDll delayed;
// Adds a paint to the canvas (append only, to work around the tvg_canvas_insert(at=nil) bug)
/// <summary>Adds a paint at the end of the canvas drawing order and holds a reference to it.</summary>
function tvg_canvas_add(canvas: Tvg_Canvas; paint: Tvg_Paint): Integer; cdecl; external ThorVGDll delayed;

{ Animation (Lottie) }
/// <summary>Creates both an animation that controls Lottie playback and a picture to load the data into.</summary>
function tvg_animation_new: Tvg_Animation; cdecl; external ThorVGDll delayed;
/// <summary>Deletes the animation and releases the picture reference the animation holds.</summary>
function tvg_animation_del(animation: Tvg_Animation): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Returns the picture handle used to load Lottie data and draw it on the canvas.</summary>
function tvg_animation_get_picture(animation: Tvg_Animation): Tvg_Paint; cdecl; external ThorVGDll delayed;
/// <summary>Updates the picture to the given frame, counting the start of the playback range as 0.</summary>
function tvg_animation_set_frame(animation: Tvg_Animation; no: Single): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Writes the number of frames of the current playback range into cnt.</summary>
/// <remarks>Warning: if no animation data is loaded or the picture cannot be played, returns success and writes 0
///   into cnt.</remarks>
function tvg_animation_get_total_frame(animation: Tvg_Animation; out cnt: Single): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Writes the playback time (seconds) of the current playback range into duration.</summary>
/// <remarks>Warning: if no animation data is loaded or the picture cannot be played, returns success and writes 0
///   into duration.</remarks>
function tvg_animation_get_duration(animation: Tvg_Animation; out duration: Single): Integer; cdecl; external ThorVGDll delayed;

{ Picture (image/vector) }
/// <summary>Loads the image file at the given path into the picture.</summary>
function tvg_picture_load(picture: Tvg_Paint; const path: PAnsiChar): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Sets the width and height, in pixels, at which to render the picture.</summary>
function tvg_picture_set_size(picture: Tvg_Paint; w, h: Single): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Writes the width and height currently set on the loaded picture into w and h.</summary>
function tvg_picture_get_size(picture: Tvg_Paint; out w, h: Single): Integer; cdecl; external ThorVGDll delayed;
/// <summary>Creates an empty picture to load image data into.</summary>
function tvg_picture_new: Tvg_Paint; cdecl; external ThorVGDll delayed;
// Loads an SVG/Lottie string (memory) — mimetype 'svg' or 'lottie'
/// <summary>Loads image data from memory into the picture according to the given byte length and format.</summary>
/// <remarks>Warning: if copy is False the engine references the original data, so keep the original buffer while
///   the picture is in use.</remarks>
function tvg_picture_load_data(picture: Tvg_Paint; const data: PAnsiChar; size: Cardinal; const mimetype: PAnsiChar; const rpath: PAnsiChar; copy: Boolean): Integer; cdecl; external ThorVGDll delayed;

{ Paint — the capi has no tvg_paint_del, so it is implemented as a wrapper of tvg_paint_unref(paint, True). }
/// <summary>Releases a paint reference and deletes the paint if no references remain.</summary>
/// <returns>TVG_RESULT_SUCCESS regardless of the result of releasing the reference.</returns>
function tvg_paint_del(paint: Tvg_Paint): Integer;
{$ENDREGION}

/// <summary>Returns whether lumithorvg.dll can be loaded. The first call probes with LoadLibrary and caches the
///   result (on success the handle is kept so that delay-load reuses the same module). A guard in advance so that a
///   delay-load exception (EExternalException) does not propagate into CreateWnd/form creation when the DLL is
///   missing.</summary>
function ThorVGAvailable: Boolean;

/// <summary>Renders an SVG string (UTF-8) into an AWidth×AHeight ARGB8888 buffer.</summary>
/// <returns>True on success. ABuffer is owned by the caller (Length = AWidth*AHeight).
///   False without calling tvg_* when lumithorvg.dll is missing.</returns>
function RenderSvgToBuffer(const ASvgUtf8: AnsiString; AWidth, AHeight: Integer; var ABuffer: TArray<Cardinal>): Boolean;

/// <summary>Acquires a ThorVG engine reference (reference counted, thread safe). Call before rendering and pair it
///   with ThorVGEngineRelease after use. SVG/Lottie consumers share the engine lifecycle.</summary>
procedure ThorVGEngineAcquire;
/// <summary>Releases a ThorVG engine reference. Releasing the last one shuts the engine down.</summary>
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
