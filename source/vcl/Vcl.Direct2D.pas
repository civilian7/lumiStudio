{-----------------------------------------------------------------------------
 Unit Name: Winapi.D2DMissing
 Author:    Based on https://github.com/FactoryXCode/MfPack
            with many fixes by PyScripter
 Purpose:   Missing parts of D2D
 History:
-----------------------------------------------------------------------------}
unit Vcl.Direct2D;

{ merged (tools\vclport\merge_units.py): SCD2DMissing, SCDirect2D, SCD2DBitmap, SCD2DHwnd }
{
  Missing parts of D2D
}

interface

{$REGION 'uses'}
uses
  export
  Winapi.D2D1,
  Winapi.DXGI,
  Winapi.DxgiFormat,
  Winapi.Wincodec,
  System.SysUtils,
  System.Types,
  System.Math,
  System.Classes,
  System.Generics.Collections,
  Winapi.ActiveX,
  // IStream — CreateBitmapFromWicStream 의 파라미터 타입(private 선언이 interface 절에 있어 필요)
  Winapi.Windows,
  Vcl.Graphics,
  Vcl.PixelBuffer,
  Vcl.Canvas;
{$ENDREGION}

{ ---- SCD2DMissing ---- }


{ ---- SCDirect2D ---- }
   // ID2D1DeviceContext 등 — DeviceContext 메서드가 interface 절에서 반환 타입으로 사용
{$ENDREGION}

type
  PDrawnTarget = ^ID2D1RenderTarget;

  /// <summary>글꼴 이름과 굵기를 DirectWrite 의 말로 옮긴 것(<c>ChooseFace</c>).</summary>
  TFaceChoice = record
    Family: string;
    Weight: DWRITE_FONT_WEIGHT;
    Stretch: DWRITE_FONT_STRETCH;
    Style: DWRITE_FONT_STYLE;
    /// <summary>설치된 글꼴인가. 아니면 <c>Family</c> 는 준 이름 그대로고, DirectWrite 가 다른 글꼴로 그린다.</summary>
    Installed: Boolean;
  end;

  /// <summary>
  ///   화살표 방향. <c>DrawArrow</c> 의 방향 인수.
  /// </summary>
  TArrowDir = (adRight, adDown, adLeft, adUp);

  /// <summary>
  ///   브러시 캐시 키 (색상 + 알파를 하나의 Int64로)
  /// </summary>
  TBrushKey = Int64;

  /// <summary>구워 둔 흐림(그림자·글자의 빛) 비트맵들. 오래 안 쓴 것부터 버려 개수와 메모리를 붙잡아 둔다.</summary>
  TBlurCache = class
  private type
    TEntry = class
      Bitmap: ID2D1Bitmap;
      ByteCount: Int64;
      LastUse: UInt64;
    end;
  private
    FEntries: TObjectDictionary<string, TEntry>;
    FByteCount: Int64;
    FClock: UInt64;
    function GetCount: Integer;
    procedure DropOldest;
  public
    const
      MAX_COUNT = 256;
      MAX_BYTES = 64 * 1024 * 1024;
    constructor Create;
    destructor Destroy; override;
    /// <summary>기억해 둔 비트맵. 없으면 <c>nil</c>.</summary>
    function  Find(const AKey: string): ID2D1Bitmap;
    /// <remarks>방금 넣은 것은 혼자서 상한을 넘어도 남긴다 — 버리면 그것을 프레임마다 다시 굽는다.</remarks>
    procedure Add(const AKey: string; const ABitmap: ID2D1Bitmap; AByteCount: Int64);
    procedure Clear;
    property ByteCount: Int64 read FByteCount;
    property Count: Integer read GetCount;
  end;

const
  { the bounds of a print's darkness (InkLevel), in percent }
  INK_LEVEL_MIN = 50;
  INK_LEVEL_MAX = 150;

  /// <summary>단일 줄 텍스트를 히트테스트/측정할 때 <b>줄바꿈이 일어나지 않도록</b> 넘기는
  ///   레이아웃 최대 폭(px). HitTestPoint/HitTestTextPosition 의 AMaxWidth 표준값이다.
  ///   컨트롤마다 다른 값을 쓰면 레이아웃 캐시가 갈리고 좌표계가 서로 어긋나므로 이 상수를 쓸 것.</summary>
  NOWRAP_WIDTH = 1000000;

  // 선 두께 3단계. 두께로 강약을 만들지 않는다 — 강약은 알파의 역할이다.
  // 주의: Vcl.Controls 가 아니라 여기 둔다 — Vcl.Controls 가 Vcl.Direct2D 를 uses 하므로 Vcl.Controls 에 두면
  //   두께를 넘기는 자리(Vcl.Direct2D 자신 포함)에서 닿을 수 없다.
  //   두께를 넘기는 모든 자리는 이미 Vcl.Direct2D 를 uses 한다(D2D 로 그리므로).
  STROKE_THIN: Single = 1.0;
  STROKE_THICK: Single = 1.5;
  STROKE_THICKER: Single = 2.0;

type

  /// <summary>도형 안티에일리어싱 모드.</summary>
  TAntialias = (
    aaDefault,
    aaAliased
  );

  /// <summary>둥글게 처리할 모서리.</summary>
  TCornerFlag = (
    cfTopLeft,
    cfTopRight,
    cfBottomLeft,
    cfBottomRight
  );
  /// <summary>둥글게 처리할 모서리 집합. 빈 집합이면 네 모서리 모두 각진 사각형.</summary>
  TCornerFlags = set of TCornerFlag;

  /// <summary>
  ///   텍스트 안티에일리어싱 모드.
  ///   주의: ClearType(서브픽셀 AA)은 배경색을 전제로 하므로 <b>투명 배경에서 깨진다</b>(글자에
  ///   색 테두리가 남는다). 알파를 가진 오프스크린에 텍스트를 그릴 때는 taGrayscale 을 쓴다.
  /// </summary>
  TTextAntialias = (
    taDefault,
    taGrayscale,
    taAliased
  );

  /// <summary>
  ///   클립 스택에 쌓인 항목의 종류.
  ///   주의: D2D 는 PushAxisAlignedClip 과 PushLayer 가 <b>하나의 스택</b>을 공유하며 LIFO 로
  ///   정확히 짝지어야 한다. 종류를 기록하지 않으면 방어적 정리가 틀린 방식으로 pop 해서
  ///   정의되지 않은 동작이 된다.
  ///   주의: ckNone — 실제로는 아무것도 push 하지 않은 항목(리소스 생성 실패·nil 인자 등으로
  ///   Push 계열이 조기 반환한 경우). 이것도 반드시 스택에 넣어야 호출측의
  ///   PushXxx/PopClip 짝이 깨지지 않는다(그렇지 않으면 PopClip 이 바깥 스택 항목을
  ///   대신 pop 해버려 감싸고 있던 클립이 한 문장 일찍 풀린다). PopClip 은 ckNone 이면
  ///   아무 D2D 호출도 하지 않는다.
  /// </summary>
  TClipKind = (
    ckNone,
    ckAxisAligned,
    ckLayer
  );

  /// <summary>비트맵을 확대·축소해 그릴 때의 보간 품질.</summary>
  /// <remarks>
  ///   주의: <b>기본값은 <c>bqLinear</c> — 현행 동작</b>이다. 나머지는 <b>선택</b>이며,
  ///   그리기 인터페이스를 <c>ID2D1RenderTarget</c> 에서 <c>ID2D1DeviceContext</c>(D2D 1.1)로
  ///   승격해야 쓸 수 있다. 승격에 실패하는 환경에서는 <b>조용히 <c>bqLinear</c> 로 폴백</b>한다.
  ///
  ///   주의: <b>축소(minification)에서만 차이가 크다.</b> <c>bqLinear</c> 는 2×2 탭이라 6:1 처럼
  ///   크게 줄이면 가는 획이 샘플링에서 빠져 <b>거칠어진다</b>. 확대는 어느 모드든 뭉개질 뿐
  ///   거칠어지지 않으므로 이득이 작다.
  ///
  ///   주의: <b>공짜가 아니다.</b> <c>bqHighCubic</c> 은 밉맵을 만들므로 첫 호출이 비싸다 —
  ///   매 프레임 그리는 자리에 그냥 켜지 말고, 결과를 캐시하는 자리에만 쓴다.
  /// </remarks>
  TBitmapQuality = (
    /// <summary>최근접 — 도트를 또렷하게. 확대에서 픽셀이 각지게 보인다.</summary>
    bqNearest,
    /// <summary>선형(2×2 탭). <b>기본값이자 현행 동작</b>.</summary>
    bqLinear,
    /// <summary>3차 보간. 확대에서 선형보다 부드럽다.</summary>
    bqCubic,
    /// <summary>이방성 — <b>축소에 유리</b>하다. 화질/비용의 균형점.</summary>
    bqAnisotropic,
    /// <summary>고품질 3차(밉맵) — <b>큰 축소에서 가장 좋고 가장 비싸다</b>.</summary>
    bqHighCubic
  );

  /// <summary>오프스크린 전환 시 저장/복구되는 렌더 상태 1프레임분.</summary>
  TD2DTargetState = record
    Target: ID2D1RenderTarget;
    BrushCache: TDictionary<TBrushKey, ID2D1SolidColorBrush>;
    { 주의: 그라디언트 브러시(ID2D1LinearGradientBrush/ID2D1RadialGradientBrush)도 솔리드 브러시와
      마찬가지로 그것을 만든 렌더타깃에 묶인다 — 화면/오프스크린 전환 시 반드시 함께 교체해야
      WRONG_RESOURCE_DOMAIN 을 피한다. }
    LinearGradCache: TDictionary<UInt64, ID2D1LinearGradientBrush>;
    RadialGradCache: TDictionary<UInt64, ID2D1RadialGradientBrush>;
    { 주의: ID2D1BitmapBrush 도 그것을 만든 렌더타깃(FTarget.CreateBitmapBrush) 소속 리소스다 —
      솔리드/그라디언트 브러시와 동일하게 화면/오프스크린 전환 시 함께 교체해야
      WRONG_RESOURCE_DOMAIN 을 피한다. }
    BitmapBrushCache: TDictionary<string, ID2D1BitmapBrush>;
    Antialias: TAntialias;
    TextAntialias: TTextAntialias;
    { 주의: 클립/레이어 스택도 렌더타깃별로 독립적이어야 한다 — 화면과 오프스크린이
      하나의 스택을 공유하면 오프스크린에서 push 한 항목이 화면 타깃의 스택에
      섞여 EndDraw 균형이 깨진다(Important I-1). }
    ClipStack: TStack<TClipKind>;
    { 주의: 변환 스택(FTransformStack)도 클립 스택과 동일한 이유로 렌더타깃별로 독립적이어야
      한다 — 화면에서 PushTransform 한 것이 오프스크린 스택에 섞이면 EndDraw 균형이
      깨지거나(팝 개수 불일치) 오프스크린이 화면의 변환을 이어받아 그림이 어긋난다. }
    TransformStack: TStack<TD2D1Matrix3x2F>;
    { 주의: 레이어 풀도 렌더타깃 소속 리소스(ID2D1Layer)를 담으므로 브러시 캐시와 동일하게
      타깃별로 독립시켜야 한다. 섞으면 WRONG_RESOURCE_DOMAIN. }
    LayerPool: TList<ID2D1Layer>;
    LayerDepth: Integer;
  end;



  { ---- TD2DTextLayout 지원 타입 ---- }

  /// <summary>TD2DTextLayout 의 가로 정렬(양끝 정렬 포함).</summary>
  TLayoutAlign = (
    tlaLeading,
    tlaCenter,
    tlaTrailing,
    tlaJustify
  );

  /// <summary>TD2DTextLayout 의 세로(문단) 정렬.</summary>
  TParaAlign = (
    tpaNear,
    tpaCenter,
    tpaFar
  );

  /// <summary>레이아웃의 줄 하나 메트릭 — 리포트 페이지 분할 등 줄 단위 배치용.</summary>
  TTextLineMetrics = record
    /// <summary>줄 시작 문자 위치(0-based, UTF-16 코드유닛).</summary>
    TextStart: Integer;
    /// <summary>줄 길이(줄바꿈 문자 포함).</summary>
    TextLength: Integer;
    /// <summary>줄 끝의 줄바꿈 문자 수(마지막 줄은 0).</summary>
    NewlineLength: Integer;
    /// <summary>레이아웃 원점 기준 줄 상단 y(px).</summary>
    Top: Single;
    /// <summary>줄 높이(px).</summary>
    Height: Single;
    /// <summary>줄 상단부터 베이스라인까지(px).</summary>
    Baseline: Single;
  end;

  /// <summary>DWrite 1.1 레이아웃 인터페이스 — 자간(SetCharacterSpacing)용.
  /// Winapi.D2D1 은 1.0 헤더라 없어서 여기서 선언한다(Win8+ 상시 지원).</summary>
  IDWriteTextLayout1 = interface(IDWriteTextLayout)
    ['{9064D822-80A7-465C-A986-DF65F78B8FEB}']
    /// <summary>지정한 문자 범위에서 글자 쌍의 간격을 커닝으로 보정할지 설정한다.</summary>
    function SetPairKerning(isPairKerningEnabled: BOOL; textRange: TDwriteTextRange): HResult; stdcall;
    /// <summary>지정한 문자 위치의 쌍 커닝 설정과 그 설정이 적용되는 범위를 얻는다.</summary>
    function GetPairKerning(currentPosition: Cardinal; out isPairKerningEnabled: BOOL; out textRange: TDwriteTextRange): HResult; stdcall;
    /// <summary>지정한 범위의 각 문자에 읽기 방향 기준 앞뒤 여백과 최소 전진 폭을 설정한다.</summary>
    function SetCharacterSpacing(leadingSpacing, trailingSpacing, minimumAdvanceWidth: Single; textRange: TDwriteTextRange): HResult; stdcall;
    /// <summary>지정한 문자 위치의 앞뒤 여백과 최소 전진 폭을 얻는다.</summary>
    /// <param name="textRange">같은 설정이 적용되는 범위를 받을 포인터. 필요 없으면 nil.</param>
    function GetCharacterSpacing(currentPosition: Cardinal; out leadingSpacing, trailingSpacing, minimumAdvanceWidth: Single; textRange: PDwriteTextRange): HResult; stdcall;
  end;

  { 등록한 그림 하나 — 원본 화소와, 그것으로 만든 타깃별 비트맵. }
  /// <summary>등록한 이미지의 알파가 미리 곱해진 BGRA32 화소와 현재 렌더 타깃용 비트맵을 보관한다.</summary>
  TD2DImageSlot = record
    Width: Integer;
    Height: Integer;
    { BGRA32 · <b>미리 곱한 알파</b>로 정규화해 둔다 — D2D 가 그 형식을 원한다. }
    Pixels: TBytes;
    Bitmap: ID2D1Bitmap;
    { 절반 미만으로 그릴 때 쓰는, 반씩 줄인 단계 하나와 그 크기(ReducedSize). 원본이 필요 없으면 Bitmap 은 비어 있다. }
    Reduced: ID2D1Bitmap;
    ReducedWidth: Integer;
    ReducedHeight: Integer;
    { 이 비트맵들을 만든 타깃. 지금 타깃과 다르면 다시 만든다. }
    Target: ID2D1RenderTarget;
  end;

  /// <summary>Direct2D 렌더 타깃에 도형과 이미지를 그리고, DirectWrite로 텍스트를 배치하고 그린다.</summary>
  TD2DCanvas = class(TCanvasBase)
  private type
    /// <summary>버퍼링된 경로 명령의 종류.</summary>
    TPathCmdKind = (
      pckMove,
      pckLine,
      pckBezier,
      pckArc,
      pckClose
    );

    /// <summary>경로 명령 1개. 종류에 따라 쓰이는 필드가 다르다(합집합 형태).</summary>
    TPathCmd = record
      Kind: TPathCmdKind;
      X: Single;
      Y: Single;
      CX1: Single;
      CY1: Single;
      CX2: Single;
      CY2: Single;
      { pckArc 전용 — 중심은 X/Y, 여기는 반지름/시작각/스윕(라디안, 화면좌표 기준 시계방향 양수) }
      ArcR: Single;
      ArcStart: Single;
      ArcSweep: Single;
    end;

    { 흐릴 모양을 그리는 코드(BakeBlurred). 모양의 색은 뜻이 없고 알파만 쓰인다. }
    TBlurShapeProc = reference to procedure(AContext: ID2D1DeviceContext; ABrush: ID2D1SolidColorBrush);

    /// <summary>레이아웃 캐시(FLayoutCache) 키. 글꼴·크기·정렬·문자열 등 레이아웃을 가르는 요소를 담는다.</summary>
    /// <remarks>
    ///   주의: 문자열로 결합하지 않는 까닭 — 캐시 히트여도 호출마다 IntToStr·결합으로 힙 할당이
    ///   7~14번 난다(그리드 셀·차트 라벨 핫패스). 레코드는 문자열을 참조 카운트로만 붙잡는다.
    /// </remarks>
    TLayoutKey = record
      Kind: Char;           // 'T' DrawText · 'R' DrawTextRect · 'H' 히트테스트
      FontKey: string;
      FontHash: Integer;    // FontKey 의 해시 — 폰트키가 바뀔 때 한 번만 계산해 둔다
      Width: Integer;
      Height: Integer;
      Flags: Integer;       // 정렬·말줄임·밑줄·취소선을 비트로
      UnderlinePos: Integer;
      Text: string;
    end;
  private
    { 주의: 팩토리는 <b>프로세스가 끝날 때까지</b> 들고 있다(finalization 에서 놓는다).
      마지막 캔버스가 소멸할 때 놓으면 <b>살아 있는 캔버스가 없는 동안의 생성마다</b>
      팩토리와 DWrite 공용 팩토리를 새로 지어 <b>한 번에 70~100ms</b> 가 든다. 살아 있는
      캔버스가 하나라도 있으면 같은 생성이 0.05ms 다.
      그 70ms 가 화면을 짓는 동안(컨트롤 캔버스가 아직 없을 때) 폭·높이를 재는 곳마다
      쌓인다 — <c>TButton.PreferredWidth</c>·<c>TLabel.AdjustBounds</c> 류가 그렇다.
      주의: 팩토리 둘은 합쳐 몇 KB 이고 DWrite 쪽은 원래 프로세스 공용이다. 들고 있어서 잃는
      것은 없다. }
    class var GD2DFactory: ID2D1Factory;
    class var GDWriteFactory: IDWriteFactory;
    class procedure EnsureFactories;
  public
    { the process's one Direct2D factory (multi-threaded): window render targets are made on it too }
    class function SharedFactory: ID2D1Factory; static;
  private
    { 주의: 렌더타깃 이중화.
      FDCTarget 은 BindDC 로 화면 DC 에 묶이는 렌더타깃(기존 FRenderTarget 의 역할).
      FTarget 은 '지금 그리는 대상' — 평소에는 FDCTarget 과 같지만, BeginOffscreen 중에는
      오프스크린 렌더타깃을 가리킨다. 모든 그리기 메서드는 FTarget 을 써야 한다.
      FDCTarget 을 직접 쓰는 곳이 하나라도 남으면 오프스크린에 그려야 할 것이 화면에 그려진다. }
    FDCTarget: ID2D1DCRenderTarget;
    { 이번 프레임을 닫기 <b>직전</b>에 한 번 부를 덧그리기(<see cref="BeforeEndDraw"/>). }
    FBeforeEndDraw: TProc;
    FPendingHookError: TObject;   // 덧그리기가 낸 예외 — 프레임을 닫은 뒤에 다시 올린다
    { 장치를 잃어 프레임이 버려졌을 때 주인에게 알리는 길과, 잇달아 버려진 횟수. }
    FOnFrameLost: TThreadMethod;
    FAfterEndDraw: TThreadMethod;
    FLostFrames: Integer;
    { 이 캔버스의 주 표면 — DC·HWND·WIC·인쇄 어느 것이든 AttachTarget 이 세운다(오프스크린은 아님). }
    FPrimaryTarget: ID2D1RenderTarget;
    { 등록한 그림. 주의: <b>원본 바이트를 들고 있는다</b> — D2D 비트맵은 만든 타깃에 매여
      있어서, 오프스크린으로 갈아타거나 장치를 잃으면 다시 만들어야 한다. }
    FImages: TList<TD2DImageSlot>;
    FTarget: ID2D1RenderTarget;
    FOffscreenTarget: ID2D1BitmapRenderTarget;
    FTargetStack: TStack<TD2DTargetState>;
    FAntialiasMode: TAntialias;
    FTextAntialiasMode: TTextAntialias;
    FFontFamily: string;
    FFontSize: Single;
    FFontBold: Boolean;
    FFontItalic: Boolean;
    { 스타일시트가 정한 글꼴(font-family/size/weight/style) — 있으면 SetFont 가 컨트롤이 준 값을 이것으로 덮는다 }
    FStyleFamily: string;
    FStyleSize: Single;
    FStyleBaseSize: Single;
    FStyleBold: Integer;
    FStyleItalic: Integer;
    FStyleFontDepth: Integer;
    FStyleFontSaved: array[0..3] of record Family: string; Size: Single; Bold, Italic: Integer; end;
    { FontKey 캐시 — 글자 호출마다 IntToStr·결합으로 키를 새로 짓지 않도록 SetFont 가 실제로
      바뀔 때만 비운다(''). PPI 는 PPI 프로퍼티가 필드 직접 쓰기라 SetFont 를 거치지 않으므로
      FontKey 가 매번 FFontKeyPPI 와 대조한다. }
    FFontKey: string;
    FFontKeyHash: Integer;
    FFontKeyPPI: Integer;
    FPPI: Integer;    { 글꼴 pt→px 환산 배율. 96 이면 1배 }
    FZoom: Single;    { 앱 줌(ScaledPx 에만 반영 — 글꼴은 Font.Size 가 이미 커져 있다) }

    { 캐시 }
    FBrushCache: TDictionary<TBrushKey, ID2D1SolidColorBrush>;
    FLiteralText: Boolean;
    { InkLevel, and what each value of a channel becomes with it }
    FInkLevel: Integer;
    FInkCurve: array[Byte] of Byte;
    FGlobalAlpha: Single;   { 전역 불투명도(1.0=불투명). GetBrush 가 모든 알파에 곱한다 }
    FFadeBaseColor: TColor; { GlobalAlpha<1 일 때 Clear 가 섞을 "뒤에 있을 색". clNone=미지정 }
    { 그라디언트 브러시 캐시.
      주의: 비싼 것은 ID2D1GradientStopCollection 이고, 브러시 자체는 싸며 시작/끝점을 바꿀 수 있다.
      따라서 스톱 배열의 해시로 브러시를 캐시하고 호출마다 SetStartPoint/SetEndPoint 만 갱신한다.
      사각형이 바뀔 때마다 브러시를 새로 만드는 구현은 프레임마다 GPU 리소스를 만든다. }
    FLinearGradCache: TDictionary<UInt64, ID2D1LinearGradientBrush>;
    FRadialGradCache: TDictionary<UInt64, ID2D1RadialGradientBrush>;
    { 비트맵 브러시(FillRectBitmap 의 타일링) 캐시. 키 = '포인터|ExtendX|ExtendY'.
      주의: ID2D1BitmapBrush 는 FTarget.CreateBitmapBrush(렌더타깃 메서드)로 만들어지므로
      솔리드/그라디언트 브러시와 마찬가지로 렌더타깃 소속이다 — TD2DTargetState 에 넣어
      화면/오프스크린 전환 시 함께 스왑한다(그림자 비트맵 캐시(FShadowCache)와는 다른 규칙 —
      그쪽은 디바이스 소속이라 스왑 대상이 아니다. FShadowCache 필드 주석 참조).
      주의: 키에 Pointer(ABitmap) 을 쓰지만, 캐시에 든 ID2D1BitmapBrush 가 내부적으로 원본
      ID2D1Bitmap 을 참조(AddRef)해 붙잡고 있으므로, 캐시 엔트리가 살아있는 한 그 비트맵은
      해제될 수 없고 따라서 같은 주소가 다른 비트맵에 재사용될 수 없다 — 포인터 재사용에 의한
      혼동은 구조적으로 발생하지 않는다(캐시가 통째로 Clear 될 때만 주소가 풀리며, 그 순간
      키도 함께 사라진다). }
    FBitmapBrushCache: TDictionary<string, ID2D1BitmapBrush>;
    { FillGradientRect/FillGradientRoundRect 전용 스크래치 — 두 색 그라디언트는 항상 스톱
      2개뿐이므로, 호출마다 SetLength 로 새 동적배열을 할당하는 대신 생성자에서 길이 2로
      한 번만 만들어두고 매 호출마다 원소만 덮어써 핫패스(그리드 paint 등) 할당을 없앤다(M-2). }
    FGradient2Stops: TArray<TGradientStop>;
    FFormatCache: array[0..1] of IDWriteTextFormat;
    FFormatKeys: array[0..1] of string;
    FFormatSlot: Integer;
    FCachedTextHeight: Integer;
    FCachedTextHeightKey: string;
    { TextWidth 캐시 — 폰트키(외부) → (텍스트 → 너비)(내부) 2단 구조.
      과거엔 호출마다 폰트키 + '|' + 텍스트 문자열 결합으로 키를 만들었으나,
      그리드 paint 핫패스에서 캐시 히트 시에도 매번 문자열 할당이 발생했다.
      외부 키를 폰트키 문자열로 두어 내부 키를 텍스트 그대로 사용 — 결합 제거. }
    FTextWidthCache: TObjectDictionary<string, TDictionary<string, Integer>>;
    { DrawSvg 가 구운 비트맵(크기·원문 → 비트맵)과, 그것을 만든 렌더타깃의 세대. 세대가 바뀌면 버린다. }
    FSvgBitmaps: TDictionary<string, ID2D1Bitmap>;
    FSvgBitmapsGen: Cardinal;
    { IDWriteTextLayout 캐시 — DrawText/DrawTextRect 가 호출마다 CreateTextLayout 으로
      레이아웃을 새로 만들던 것을 제거. 키는 (메서드 R/T + 폰트키 + 크기 + 정렬 + 말줄임
      + 밑줄위치 + 텍스트). 모든 구성 입력이 키에 포함되므로 hit 시 동일하게 구성된
      레이아웃을 안전하게 재사용한다(DrawTextLayout/GetMetrics 는 레이아웃을 변경하지 않음).
      그리드 수백 셀·차트 반복 라벨에서 CreateTextLayout 셰이핑 비용을 제거. }
    FLayoutCache: TDictionary<TLayoutKey, IDWriteTextLayout>;
    { 폰트 메트릭 캐시 — 폰트키 → TFontMetrics. IDWriteFontFace 에서 얻는 값이라
      FLayoutCache/FTextWidthCache 와 마찬가지로 DirectWrite(디바이스 비종속) 소속이다.
      주의: 렌더타깃(D2D 디바이스) 소속이 아니므로 TD2DTargetState 에 넣지 않고,
      RecreateRenderTarget(디바이스 로스 복구)에서도 비우지 않는다. }
    FMetricsCache: TDictionary<string, TFontMetrics>;
    { 스트로크 스타일(ID2D1StrokeStyle) 캐시 — 키는 캡/조인/오프셋/미터리밋/대시패턴을 직렬화한 문자열.
      주의: ID2D1StrokeStyle 은 GD2DFactory.CreateStrokeStyle(팩토리 메서드)로 만들어지며 특정
      렌더타깃/디바이스에 묶이지 않는다 — FMetricsCache 와 같은 부류(디바이스 로스에도 살아있음).
      따라서 TD2DTargetState 에 넣지 않고, RecreateRenderTarget 에서도 비우지 않는다.
      Destroy 에서만 해제한다. }
    FStrokeCache: TDictionary<string, ID2D1StrokeStyle>;
    { DrawTextRect 핫패스용 — 말줄임 InlineObject 를 Format 별로 한 번만 생성.
      과거엔 셀마다 CreateEllipsisTrimmingSign 호출 → DWrite shaping 매번 재수행. }
    FCachedTrimSign: IDWriteInlineObject;
    FCachedTrimSignKey: string;
    { BindDC 가 성공한 상태인지 — 무인자 BeginDraw 는 표면이 바인딩돼 있어야만 프레임을 연다.
      바인딩 없이 그리면 D2D 는 오류를 내지 않고 아무 데도 그리지 않으므로 여기서 걸러야
      호출자가 False 를 보고 프레임을 건너뛸 수 있다. }
    FBound: Boolean;
    { 남의 프레임에 얹혀 그린다(AttachSharedFrame): BeginDraw/EndDraw 가 타깃의 프레임을 열고 닫지 않고,
      SetTransform·ResetTransform 은 FBaseTransform(컨트롤 원점) 위에 얹는다. }
    FSharedFrame: Boolean;
    FBaseTransform: TD2D1Matrix3x2F;
    { 클립/레이어 스택 — Push/Pop 사이 예외로 누수되면 다음 프레임의 D2D 클립 스택이
      불균형해져 정의되지 않은 동작/크래시 발생. EndDraw 와 RecreateRenderTarget 에서
      미해제 항목을 방어적으로 모두 pop 한다. 종류(TClipKind)를 기록해야 PopClip 이
      PopAxisAlignedClip/PopLayer 중 올바른 것을 부를 수 있다. }
    FClipStack: TStack<TClipKind>;
    { 변환 스택 — PushTransform/PopTransform 짝을 추적한다. 클립 스택과 마찬가지로 Push/Pop
      사이 예외로 누수되면 다음 프레임이 어긋난 변환(회전/이동)으로 시작한다. EndDraw 가
      방어적으로 모두 되감고 경고를 남긴다. BeginOffscreen/EndOffscreen 이 클립 스택과
      동일하게 화면/오프스크린 몫을 통째로 스왑한다(TD2DTargetState.TransformStack). }
    FTransformStack: TStack<TD2D1Matrix3x2F>;
    FLayerPool: TList<ID2D1Layer>;   { 중첩 깊이별 ID2D1Layer 재사용 — push 마다 생성하지 않는다 }
    FLayerDepth: Integer;            { 현재 사용 중인 레이어 개수 = FLayerPool 의 사용 인덱스 }
    { 디바이스(렌더타깃) 세대 — RenderTarget 이 재생성될 때마다 바뀐다(전역 카운터라 캔버스끼리도 겹치지 않는다).
      소비처는 이 값 변화로 디바이스 로스를 감지해 캐시된 ID2D1Bitmap 을 무효화한다.
      (RenderTarget 은 in-place 재생성되어 TD2DCanvas 객체 포인터는 불변이므로
       Pointer(D2D) 비교로는 디바이스 로스를 감지할 수 없다.) }
    FDeviceGeneration: Cardinal;
    { 흐림 비트맵 캐시 — 그림자(DrawShadow)의 키 = (폭, 높이, 반경, 블러, 색, 알파), 글자의 빛(DrawGlowText)의
      키 = (글꼴, 레이아웃, 글자, 블러, 화소 밀도). 매 프레임 블러를 다시 굽지 않게 한다.
      주의: 렌더타깃(FTarget/FOffscreenTarget) 소속이 아니라 BuildShadowBitmap 이 화면 ID2D1Device 에서
      직접 뽑아낸 독립 ID2D1DeviceContext 소속이다 — 즉 브러시·그라디언트·레이어 캐시와 달리
      "디바이스 소유"이지 "렌더타깃 소유"가 아니다. 그래서 화면 타깃에서도, 그 디바이스로 만든
      어떤 오프스크린에서도 그대로 유효하며, BeginOffscreen/EndOffscreen 이 다른 캐시들처럼
      통째로 스왑할 필요가 없다(스왑하면 오프스크린 안에서 그린 그림자가 매번 캐시 미스가 되어
      가우시안 블러를 매 프레임 다시 굽는다). 디바이스 로스 시에만(RecreateRenderTarget) 무효화하고,
      Destroy 에서 해제한다 — TD2DTargetState 에 넣지 않는다(Important I-2). }
    FShadowCache: TBlurCache;
    FBlurBakes: Cardinal;
    { ID2D1DeviceContext 를 못 얻는 환경에서 폴백 경로를 탔다는 경고를 한 번만 남기기 위한 플래그. }
    FShadowFallbackLogged: Boolean;

    { 경로 명령 버퍼(TCanvasBase 의 BeginPath/MoveTo/… 용).
      주의: ID2D1PathGeometry 를 필드로 들고 있지 않고 명령만 쌓아두는 이유 — 지오메트리는
      Fill/Stroke 시점에 지역 변수로 만들었다 버린다. 필드에 캐시하면 렌더타깃 재생성
      (디바이스 로스)을 건너뛴 COM 참조가 남아 dangling AV 가 된다. 같은 경로를 채우고
      또 스트로크하는 흔한 패턴에서 지오메트리를 두 번 만드는 비용은 감수한다. }
    FPathCmds: TArray<TPathCmd>;
    FPathCount: Integer;

    { 키 캡 한 벌의 실제 치수 — <c>AHeight</c>(0=기본)에 맞춰 글자·패딩·간격·모서리를 비례로 뽑고
      쓸 높이를 돌려준다.
      주의: 재는 쪽(<c>MeasureKbdCap</c>)과 그리는 쪽(<c>DrawKbdCap</c>)이 <b>같은 식</b>을 써야
      잰 너비와 그린 너비가 어긋나지 않는다 — 그래서 식을 여기 한 곳에 둔다. }
    { FTarget, to draw on: what the controls' Canvas drew with GDI until now is on it first. By address: no counting of
      references for each figure }
    function Drawn: PDrawnTarget; inline;
    function GetRenderTarget: ID2D1RenderTarget;
    function GetCurrentTarget: ID2D1RenderTarget;
    procedure SetLayerDepth(AValue: Integer);
    /// <summary>VCL 비트맵을 그 자리에서 D2D 로 옮겨 그린다(등록하지 않는다).</summary>
    /// <remarks>
    ///   주의: <b>슬롯(<see cref="FImages"/>)을 쓰지 않는다.</b> <c>ReleaseImage</c> 는 칸을
    ///   비울 뿐 <b>지우지 않으므로</b>(손잡이가 밀리면 안 된다), 호출마다 등록·해제하면
    ///   빈 칸이 <b>끝없이 쌓인다</b>.
    /// </remarks>
    procedure BlitVclBitmap(ABitmap: Vcl.Graphics.TBitmap; const ADest: TRect;
      AHasAlpha, ASmooth: Boolean);
    /// <summary>
    ///   <c>NewBitmap</c> 과 같되, 매끄럽게 그리면서 절반 미만으로 줄어드는 그림은 그릴 크기로 줄여서 올린다.
    /// </summary>
    function NewBitmapFor(const ADest: TRectF; ASmooth: Boolean; AWidth, AHeight: Integer; ABits: Pointer;
      AStride: Integer; const AProps: TD2D1BitmapProperties; out ABitmap: ID2D1Bitmap): HRESULT;
    /// <summary>VCL <c>pf32bit</c> 비트맵의 줄 간격. <b>bottom-up 이라 음수다.</b></summary>
    function  VclBitmapStride(ABitmap: Vcl.Graphics.TBitmap): Integer;
    function KbdCapMetrics(AHeight: Integer; out AFontPt: Single;
      out APadH, AGap, ARadius: Integer): Integer;
    function GetBrush(AColor: TColor; AAlpha: Single = 1.0): ID2D1SolidColorBrush;
    { ARGB 색으로 브러시를 얻는다 — 내부적으로 (TColor, 알파)로 풀어 GetBrush 에 위임하므로
      기존 브러시 캐시를 그대로 공유한다(ARGB 경로 전용 캐시를 따로 두지 않는다). }
    function GetBrushArgb(const AColor: TColorArgb): ID2D1SolidColorBrush;
    { 현재 명령 버퍼로 지오메트리 1개를 생성·완결해 반환(실패 시 nil).
      주의: 반환값은 호출자 지역에서만 보유할 것 — 필드로 캐시 금지(위 FPathCmds 주석 참조). }
    function BuildPathGeometry: ID2D1PathGeometry;
    procedure PushPathCmd(const ACmd: TPathCmd);
    { 2색 그라디언트 스크래치(FGradient2Stops)를 ARGB 두 색으로 채운다 — FillRectGradient/
      FillPathGradient/StrokePathGradient 가 공유하는 준비 단계. }
    procedure SetGradient2Stops(const AColor1, AColor2: TColorArgb);
    { AStroke 에 대응하는 ID2D1StrokeStyle 을 캐시에서 찾거나 생성한다. 실패 시 nil
      (호출부는 nil 을 그대로 D2D DrawXxx 의 strokeStyle 인자로 넘기면 기본 실선으로 그려진다). }
    function GetStrokeStyle(const AStroke: TStrokeStyle): ID2D1StrokeStyle;
    { DrawLineEx 의 좌표 그대로(0.5px 픽셀 중심 오프셋 없이) 그리는 비공개 헬퍼.
      DrawDashedHLine 전용 — 기존 호출처(SCTreeContainer 등)가 기대하는 정수좌표 발자국을
      유지하기 위해 공개 API인 DrawLineEx 의 오프셋 적용과 분리했다(I-3). }
    procedure DrawLineExRaw(AX1, AY1, AX2, AY2: Integer; AColor: TColor; const AStroke: TStrokeStyle; AAlpha, AWidth: Single);
    function GetTextFormat: IDWriteTextFormat;
    { GetTextFormat(:549 부근)이 만드는 폰트키와 같은 식 — 폰트 메트릭 캐시와 히트테스트
      레이아웃 캐시가 이 키를 공유하므로 여기로 뽑아 중복을 없앤다. }
    function FontPx: Single;          { 현재 배율이 반영된 글꼴 픽셀 크기 }
    function EffectivePPI: Integer;    { FPPI 가 0 이면 96 으로 본다 }
    { 지금 글꼴 — 그리는 쪽(GetTextFormat)과 재는 쪽(GetFontMetrics)이 같은 답을 쓴다 }
    function ChosenFace: TFaceChoice;
    function FontKey: string;
    { 히트테스트 전용 IDWriteTextLayout — FLayoutCache 를 공유하되 키 앞에 'H' 를 붙여
      DrawText/DrawTextRect 가 만드는 레이아웃과 분리한다. }
    function GetLayout(const AText: string; AMaxWidth: Integer): IDWriteTextLayout;
    { 현재 폰트키(FFontKey)로 레이아웃 캐시 키를 만든다 — GetTextFormat 이 성공한 뒤에만 부른다
      (그때 FFontKey 가 FFormatKeys[FFormatSlot] 와 같다). }
    function MakeLayoutKey(AKind: Char; AWidth, AHeight, AFlags, AUnderlinePos: Integer;
      const AText: string): TLayoutKey;
    procedure StoreLayout(const AKey: TLayoutKey; const ALayout: IDWriteTextLayout);
    function BrushKey(AColor: TColor; AAlpha: Single): TBrushKey;
    function D2DColor(AColor: TColor; AAlpha: Single = 1.0): TD2D1ColorF;
    procedure SetInkLevel(AValue: Integer);
    { every bitmap of the target is made by these two: InkLevel is in its dots }
    function NewBitmap(AWidth, AHeight: Integer; ABits: Pointer; AStride: Integer;
      const AProps: TD2D1BitmapProperties; out ABitmap: ID2D1Bitmap): HRESULT;
    function BitmapFromSource(const ASource: IWICBitmapSource): ID2D1Bitmap;
    function D2DRectF(const ARect: TRect): TD2D1RectF; overload;
    function D2DRectF(const ARect: TRectF): TD2D1RectF; overload;
    function D2DPointF(AX, AY: Single): TD2D1Point2F;
    function GradientKey(const AStops: TArray<TGradientStop>): UInt64;
    function GetLinearGradientBrush(const AStops: TArray<TGradientStop>): ID2D1LinearGradientBrush;
    function GetRadialGradientBrush(const AStops: TArray<TGradientStop>): ID2D1RadialGradientBrush;
    function MakeStopCollection(const AStops: TArray<TGradientStop>): ID2D1GradientStopCollection;
    procedure GradientEndpoints(const ARect: TRect; AAngleDeg: Single; out AStart, AEnd: TD2D1Point2F);
    procedure BuildTabShapePath(ASink: ID2D1GeometrySink; const ARect: TRect; ARadius, AFlare: Integer; AFigureBegin: D2D1_FIGURE_BEGIN; AFigureEnd: D2D1_FIGURE_END = D2D1_FIGURE_END_CLOSED; AFlipY: Boolean = False);
    procedure BuildTrapezoidTabPath(ASink: ID2D1GeometrySink; const ARect: TRect; ABevel: Integer; AOpenTop: Boolean; AFigureBegin: D2D1_FIGURE_BEGIN; AFigureEnd: D2D1_FIGURE_END = D2D1_FIGURE_END_CLOSED);
    procedure SetAntialiasMode(AValue: TAntialias);
    procedure SetTextAntialiasMode(AValue: TTextAntialias);
    procedure ApplyAntialiasModes;
    function  DeviceContext: ID2D1DeviceContext;
    procedure SetFontCore(const AFamily: string; ASize: Single; ABold: Boolean; AItalic: Boolean);
    procedure PushLayerInternal(AGeometry: ID2D1Geometry; AOpacity: Single);
    { 현재 FTarget 의 변환 행렬을 얻는다. FTarget 이 nil 이면 항등 행렬을 돌려준다. }
    function CurrentTransform: TD2D1Matrix3x2F;
    { 모양을 오프스크린에 그린 뒤 D2D 그림자 이펙트(가우시안 블러)를 먹여 AColor 로 물들인 비트맵을 굽는다.
      그림자와 글자의 빛이 함께 쓴다. ID2D1DeviceContext 를 못 얻으면(D2D 1.1 미지원) nil. }
    function  BakeBlurred(const ASize: TD2D1SizeU; ABlur: Single; const AColor: TD2D1ColorF; const ADrawShape: TBlurShapeProc): ID2D1Bitmap;
    { DrawTextRect 가 그리는 레이아웃과 그 자리. 글자의 빛도 같은 것을 써야 어긋나지 않는다. 그릴 것이 없으면 nil. }
    function  RectTextLayout(const ARect: TRect; const AText: string; AAlignment: TAlignment; APadding: Integer; ATrimming, AUnderline, AStrikeOut: Boolean; out AOrigin: TD2D1Point2F; out AKey: TLayoutKey): IDWriteTextLayout;
    { DrawShadow 가 캐시할 그림자 비트맵을 굽는다. 실패하면 nil. }
    function  BuildShadowBitmap(AWidth, AHeight, ARadius: Integer; ABlur: Single; AColor: TColor; AAlpha: Single): ID2D1Bitmap;
    { ID2D1DeviceContext 를 못 얻는 환경 또는 오프스크린 중첩 상황에서의 폴백 —
      반경을 넓혀가며 알파를 낮춘 둥근 사각형을 여러 겹 그려 그라데이션을 흉내 낸다. }
    procedure DrawShadowFallback(const ARect: TRect; ARadius: Integer; ABlur: Single; AOffsetX, AOffsetY: Integer; AColor: TColor; AAlpha: Single);
    { WIC 디코딩 공통부 — CreateBitmapFromFile/Bytes/Stream/Resource 가 모두 이 함수로
      귀결된다(파일도 TFileStream 으로 열어 스트림 경로를 태운다). 실패 시 nil. }
    function  CreateBitmapFromWicStream(AStream: IStream): ID2D1Bitmap;
    function  GetBlurCacheBytes: Int64;
    function  GetBlurCacheCount: Integer;
  protected
    procedure DrawTextGlow(const ARect: TRect; const AText: string; AAlignment: TAlignment; AGlowColor: TColor; ABlur, AIntensity, AAlpha: Single; APadding: Integer; ATrimming: Boolean; AUnderline, AStrikeOut: Boolean); override;
    /// <summary>
    ///   렌더타깃 실물을 만든다. 기본 구현은 DC 렌더타깃(<c>BindDC</c> 로 화면 DC 에 붙이는 것)이다.
    ///   파생 클래스가 다른 표면(WIC 비트맵 등)을 공급하려면 이것만 재정의하면 되고,
    ///   <b>그리기 메서드 90여 개는 전부 그대로 상속된다</b> — 모두 <c>FTarget</c> 만 보기 때문이다.
    ///   <para>생성자에서는 호출되지 않는다(타깃은 첫 사용 시점에 지연 생성된다) — 따라서
    ///   파생 클래스는 자기 생성자에서 크기 등 필드를 먼저 채워도 안전하다.</para>
    /// </summary>
    procedure CreateTargetResources; virtual;
    /// <summary>렌더타깃을 (재)생성한다. 디바이스 종속 캐시를 모두 비운 뒤
    ///   <see cref="CreateTargetResources"/> 를 호출한다. 디바이스 손실 복구 경로이자,
    ///   타깃이 아직 없을 때의 지연 생성 경로다.</summary>
    procedure RecreateRenderTarget;
    /// <summary>만들어진 렌더타깃을 '지금 그리는 대상'으로 연결하고 디바이스 세대를 올린다.
    ///   <c>CreateTargetResources</c> 재정의에서 마지막에 호출한다.</summary>
    /// <param name="ATarget">연결할 렌더타깃.</param>
    procedure AttachTarget(const ATarget: ID2D1RenderTarget);
    ///   자기 표면을 직접 소유하는 파생(비트맵 캔버스)은 스스로 True 로 둬야 한다.</summary>
    property Bound: Boolean read FBound write FBound;
  public
    /// <summary>창 없는 플랫폼 폼처럼 <b>남이 연 프레임</b>에 얹혀 그린다 — 타깃의 BeginDraw/EndDraw 는 그쪽이 한다.
    ///   <c>ABase</c> 는 이 캔버스의 원점(컨트롤 왼쪽 위)으로 가는 변환. 같은 타깃이면 세대를 올리지 않는다(캐시 유지).</summary>
    procedure AttachSharedFrame(const ATarget: ID2D1RenderTarget; const ABase: TD2D1Matrix3x2F);
    procedure DetachSharedFrame;
    /// <summary>표면이 그릴 준비가 됐는지. DC 캔버스는 <c>BindDC</c> 성공 시 True 가 되지만,
    /// <summary>
    ///   이 캔버스로 그리는 <b>모든 것</b>에 곱해지는 전역 불투명도(0.0~1.0, 기본 1.0).
    /// </summary>
    /// <remarks>
    ///   컨트롤 단위 투명도를 <b>레이어 없이</b> 구현하기 위한 것이다(리뷰 24).
    ///   주의: <c>PushLayer</c> 로 알파를 주면 중간 표면이 생겨 그 안의 ClearType 텍스트가
    ///   깨진다 — 그래서 레이어 대신 브러시 알파에 곱한다. 브러시 생성이 이 한 곳
    ///   (<c>GetBrush</c>)을 지나므로 모든 채우기·선·텍스트에 일괄 적용된다.
    /// </remarks>
    property GlobalAlpha: Single read FGlobalAlpha write FGlobalAlpha;
    /// <summary>인쇄 농도(%). 100 이면 그대로, 작으면 연하게, 크면 진하게 그린다(<c>INK_LEVEL_MIN</c>~<c>INK_LEVEL_MAX</c>).</summary>
    /// <remarks>
    ///   색과 그림에 함께 먹고 글자·선은 벡터로 남는다. 흰색은 언제나 흰색이고, 중간 회색의 잉크가 이 비율이 된다.
    ///   주의: 그리기 전에 정한다. 이미 만든 그림(<c>CreateImage</c>)에는 먹지 않는다.
    /// </remarks>
    property InkLevel: Integer read FInkLevel write SetInkLevel;
    /// <summary>True 면 글자의 <c>&amp;</c> 를 가속키 표시로 보지 않고 그대로 그리고 잰다(목록·트리·그리드의 데이터).</summary>
    property LiteralText: Boolean read FLiteralText write FLiteralText;
    /// <summary>
    ///   <see cref="GlobalAlpha"/> 가 1 보다 작을 때 <c>Clear</c> 가 배경색과 섞을 "뒤에 있을 색".
    ///   <c>clNone</c>(기본)이면 섞지 않고 그대로 칠합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>Clear</c> 는 브러시를 거치지 않아 <see cref="GlobalAlpha"/> 가 먹지 않는다 —
    ///   그대로 두면 컨트롤을 반투명하게 만들어도 배경만 또렷이 남는다. 대상이 불투명
    ///   표면이라 알파를 그냥 실으면 검게 나오므로, 뒤에 있을 색과 미리 섞어야 한다.
    ///   윈도우 컨트롤은 부모가 비치지 않으므로 보통 부모 배경색을 넣는다.
    /// </remarks>
    property FadeBaseColor: TColor read FFadeBaseColor write FFadeBaseColor;
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   디바이스(렌더타깃) 세대 값. RenderTarget 재생성(디바이스 로스/최초 생성) 시마다
    ///   증가합니다. 소비처는 이 값이 마지막 관측값과 다르면 캐시한 ID2D1Bitmap 을
    ///   무효화하고 다음 렌더에서 재생성해야 합니다.
    /// </summary>
    property DeviceGeneration: Cardinal read FDeviceGeneration;

    /// <summary>
    ///   렌더타깃을 DC 와 영역에 바인딩합니다. 그리기는 시작하지 않습니다 —
    ///   <see cref="BeginDraw"/> 로 프레임을 여십시오.
    ///   <para>대개는 둘을 합친 <c>BeginDraw(ADC, ARect)</c> 를 쓰면 됩니다. 이 메서드가
    ///   따로 공개된 것은 백엔드 중립 렌더러가 <c>TCanvasBase.BeginDraw</c>(무인자)만
    ///   알기 때문입니다 — 표면 결정(DC 바인딩)은 소유 컨트롤이, 프레임 시작은 렌더러가
    ///   맡는 분리입니다.</para>
    /// </summary>
    /// <param name="ADC">렌더 대상 DC. 0 이면 실패.</param>
    /// <param name="ARect">DC 안에서 렌더할 영역(픽셀).</param>
    /// <returns>바인딩 성공 여부. False 면 BeginDraw 도 실패합니다.</returns>
    function BindDC(ADC: HDC; const ARect: TRect): Boolean;
    /// <summary>
    ///   DC 기반 렌더링을 시작합니다. VCL Canvas.Handle을 전달합니다.
    ///   <c>BindDC</c> + <c>BeginDraw</c> 를 합친 편의 오버로드입니다.
    /// </summary>
    function BeginDraw(ADC: HDC; const ARect: TRect): Boolean; overload; virtual;
    /// <summary>같은 일을 캔버스로. 컨트롤의 <c>Paint</c> 에서 <c>BeginDraw(Canvas, ClientRect)</c> 로 부릅니다.</summary>
    /// <remarks>주의: <c>Canvas.Handle</c> 을 읽으면 GDI 로 그릴 준비(프레임을 읽어 오는 것)를 한다. D2D 로만 그릴
    ///   때는 이쪽이 싸다.</remarks>
    function BeginDraw(ACanvas: Vcl.Graphics.TCanvas; const ARect: TRect): Boolean; overload;
    /// <summary>
    ///   이미 바인딩된 표면에서 프레임을 시작합니다(<c>TCanvasBase</c> 구현).
    ///   <b>먼저 <see cref="BindDC"/> 가 성공해 있어야 합니다</b> — 바인딩 없이 호출하면
    ///   False 를 반환하고 아무것도 그리지 않습니다.
    /// </summary>
    function BeginDraw: Boolean; overload; override;
    /// <summary>
    ///   프레임 렌더링을 종료합니다.
    /// </summary>
    /// <remarks><see cref="BeforeEndDraw"/> 가 걸려 있으면 커밋 직전에 한 번 부르고 비웁니다.</remarks>
    procedure EndDraw; override;
    /// <summary>
    ///   이번 프레임을 <b>닫기 직전</b>에 한 번 부를 덧그리기. 부른 뒤 스스로 비워집니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>덧그리기를 같은 프레임에 싣는 길</b>이다. 컨트롤이 <c>Paint</c> 끝에서
    ///   <c>EndDraw</c> 를 부른 <b>뒤에</b> 새 프레임을 열어 덧그리면, 창 렌더타깃은 두 번
    ///   내보내므로 <b>덧그림 없는 화면이 한 번 비친다</b>(깜빡임). <c>TCustomControl</c> 이 <c>OnAfterPaint</c> 를 이리로 건다.
    ///   <para>그리기 전 클립·변환 스택은 이미 비운 상태로 불린다 — 덧그리기는 클라이언트
    ///   전체를 대상으로 한다.</para>
    /// </remarks>
    property BeforeEndDraw: TProc read FBeforeEndDraw write FBeforeEndDraw;
    /// <summary>장치를 잃어(드라이버 리셋·원격 접속·절전 복귀) 이번 프레임이 화면에 나가지 못했을 때 부른다.</summary>
    /// <remarks>
    ///   주의: 버려진 프레임은 누가 다시 그리라고 하지 않으면 그대로다 — 갱신 영역은 이미 유효해졌기 때문이다.
    ///   주인 컨트롤이 여기서 <c>Invalidate</c> 한다. 장치가 계속 실패하는 동안 끝없이 다시 그리지 않도록
    ///   잇달아 세 번까지만 부른다(한 번 성공하면 다시 센다).
    /// </remarks>
    property OnFrameLost: TThreadMethod read FOnFrameLost write FOnFrameLost;
    /// <summary>프레임을 닫은 <b>뒤에</b> 한 번 부른다(부르고 비운다). 한 프레임 동안만 빌려 쓴 캔버스를 되돌리는 데 쓴다.</summary>
    property AfterEndDraw: TThreadMethod read FAfterEndDraw write FAfterEndDraw;

    { ---- 영역 채우기 ---- }
    { 주의: 아래 정수/TColor 시그니처들은 기존 44개 컨트롤의 호출부를 그대로 유지하기 위한
      편의 오버로드이며, 구현은 모두 실수/ARGB 쪽에 위임한다(손실 방향 변환이 캔버스
      경계를 통과하지 않게 하는 것이 요점). }
    /// <summary>정수 좌표 사각형의 내부를 지정한 색과 불투명도로 채운다.</summary>
    procedure FillRect(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0); overload; override;
    /// <summary>네 모서리에 같은 반경을 적용한 사각형을 지정한 색과 불투명도로 채운다.</summary>
    procedure FillRoundRect(const ARect: TRect; ARadius: Integer; AColor: TColor; AAlpha: Single = 1.0); overload; override;
    /// <summary>
    ///   <paramref name="ACorners"/> 에 지정한 모서리만 둥근 사각형을 채웁니다.
    /// </summary>
    /// <remarks>
    ///   주의: 한 변을 다른 요소와 맞대는 영역에 쓴다 — 인라인 버튼(스핀·드롭다운·Clear)은
    ///   컨트롤 가장자리에 접한 쪽만 둥글고 안쪽은 각져야 텍스트 영역과 이어져 보인다.
    ///   스핀처럼 한 칸이 위/아래로 갈리면 "위 칸은 오른쪽 위만" 처럼 모서리 단위로 달라진다.
    ///
    ///   구현은 라운드로 한 번 채운 뒤 각져야 할 모서리를 같은 색 사각으로 되메운다 —
    ///   네 모서리를 따로 path 로 그리는 것보다 단순하고 이음매가 생기지 않는다.
    /// </remarks>
    /// <param name="ARect">채울 영역.</param>
    /// <param name="ARadius">모서리 반경(px). 0 이하이면 각진 사각형으로 채웁니다.</param>
    /// <param name="ACorners">둥글게 처리할 모서리. 빈 집합이면 각진 사각형.</param>
    /// <param name="AColor">채움색.</param>
    /// <param name="AAlpha">불투명도.</param>
    procedure FillRoundRectCorners(const ARect: TRect; ARadius: Integer;
      ACorners: TCornerFlags; AColor: TColor; AAlpha: Single = 1.0);
    /// <summary>정수 좌표의 중심점과 반지름으로 정한 원의 내부를 지정한 색과 불투명도로 채운다.</summary>
    procedure FillCircle(ACX, ACY, AR: Integer; AColor: TColor; AAlpha: Single = 1.0); overload; override;
    /// <summary>정수 좌표 사각형에 내접하는 타원의 내부를 지정한 색과 불투명도로 채운다.</summary>
    procedure FillEllipse(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0); overload; override;

    { ---- 그라디언트 ---- }
    /// <summary>두 색 선형 그라디언트로 사각형을 채웁니다.</summary>
    /// <param name="AVertical">True 면 위→아래, False 면 왼쪽→오른쪽.</param>
    procedure FillGradientRect(const ARect: TRect; AFrom, ATo: TColor; AVertical: Boolean = True; AAlpha: Single = 1.0); override;
    /// <summary>두 색 선형 그라디언트로 둥근 사각형을 채웁니다.</summary>
    /// <param name="ARect">채울 사각형 영역.</param>
    /// <param name="ARadius">모서리 반경.</param>
    /// <param name="AFrom">시작(0.0) 색상.</param>
    /// <param name="ATo">끝(1.0) 색상.</param>
    /// <param name="AVertical">True 면 위→아래, False 면 왼쪽→오른쪽.</param>
    /// <param name="AAlpha">두 색 모두에 적용되는 알파(0.0~1.0).</param>
    procedure FillGradientRoundRect(const ARect: TRect; ARadius: Integer; AFrom, ATo: TColor; AVertical: Boolean = True; AAlpha: Single = 1.0);
    /// <summary>임의 스톱 + 각도의 선형 그라디언트로 사각형을 채웁니다.</summary>
    /// <param name="ARect">채울 사각형 영역.</param>
    /// <param name="AStops">색 정지점 배열(최소 2개, Offset 오름차순 권장).</param>
    /// <param name="AAngleDeg">0=왼→오른쪽, 90=위→아래(기본).</param>
    procedure FillGradientRectEx(const ARect: TRect; const AStops: TArray<TGradientStop>; AAngleDeg: Single = 90);
    /// <summary>litehtml 등 축의 두 끝점을 직접 아는 호출자용 — 각도로 되돌리지 않고 그대로 쓴다.</summary>
    /// <param name="ARect">채울 사각형 영역.</param>
    /// <param name="AStops">색 정지점 배열(최소 2개, Offset 오름차순 권장).</param>
    /// <param name="AStart">그라디언트 축의 시작점(캔버스 좌표).</param>
    /// <param name="AEnd">그라디언트 축의 끝점(캔버스 좌표).</param>
    procedure FillGradientRectPoints(const ARect: TRect; const AStops: TArray<TGradientStop>; const AStart, AEnd: TPoint); override;
    /// <summary>방사형 그라디언트로 사각형을 채웁니다(중심=사각형 중심, 반경=절반).</summary>
    /// <param name="ARect">채울 사각형 영역. 중심과 X/Y 반경을 여기서 계산한다.</param>
    /// <param name="AStops">색 정지점 배열(최소 2개). 첫 스톱이 중심, 마지막이 가장자리.</param>
    procedure FillRadialGradient(const ARect: TRect; const AStops: TArray<TGradientStop>);
    /// <summary>방사형 그라디언트를 ARect 전체에 칠한다. 타원(중심·반지름)은 별도로 지정한다 —
    ///   마지막 스톱이 타원 바깥으로 확장된다(CSS 의 기본 동작).</summary>
    /// <param name="ARect">칠할 사각형 영역(타원보다 클 수 있다 — 그 경우 바깥은 마지막 스톱색으로 채워진다).</param>
    /// <param name="AStops">색 정지점 배열(최소 2개). 첫 스톱이 중심, 마지막이 타원 가장자리.</param>
    /// <param name="ACenter">타원 중심(캔버스 좌표).</param>
    /// <param name="ARadiusX">타원의 수평 반경.</param>
    /// <param name="ARadiusY">타원의 수직 반경.</param>
    procedure FillRadialGradientEx(const ARect: TRect; const AStops: TArray<TGradientStop>; const ACenter: TPoint; ARadiusX, ARadiusY: Single); override;

    /// <summary>
    ///   <b>가산 합성</b>을 켭니다. 이 사이에 그린 것은 배경을 덮는 대신 <b>더해져</b>
    ///   겹칠수록 밝아집니다(HTML canvas 의 <c>globalCompositeOperation = 'lighter'</c>).
    /// </summary>
    /// <remarks>
    ///   빛나는 느낌(글로우·샤인)은 이 합성 없이는 나오지 않는다 — 알파 블렌딩만으로는
    ///   겹친 자리가 밝아지지 않고 그냥 진해질 뿐이다.
    ///   주의: <see cref="EndAdditive"/> 와 반드시 짝을 맞춘다(try..finally).
    ///   D2D 1.1(<c>ID2D1DeviceContext</c>)을 못 얻는 환경에서는 False 를 돌려주며,
    ///   그때는 그냥 일반 합성으로 그려도 형태는 유지된다(밝기만 덜하다).
    /// </remarks>
    /// <returns>가산 합성이 켜졌으면 True.</returns>
    function  BeginAdditive: Boolean;
    /// <summary>가산 합성을 끄고 기본 합성으로 되돌립니다.</summary>
    procedure EndAdditive;
    /// <summary>
    ///   방사형 글로우 한 점을 그립니다. 중심이 가장 밝고 가장자리로 갈수록 투명해집니다.
    /// </summary>
    /// <param name="ACX">중심 X.</param>
    /// <param name="ACY">중심 Y.</param>
    /// <param name="ARadius">반지름(px).</param>
    /// <param name="AColor">글로우 색.</param>
    /// <param name="AIntensity">중심 알파(0..1). 기본 1.0.</param>
    /// <remarks>
    ///   <see cref="BeginAdditive"/> 안에서 여러 번 부르면 겹친 자리가 자연스럽게 밝아진다.
    /// </remarks>
    procedure FillGlow(ACX, ACY, ARadius: Integer; AColor: TColor; AIntensity: Single = 1.0);
    /// <summary>선형 그라디언트로 지오메트리를 채웁니다(축은 지오메트리 경계 기준).</summary>
    /// <param name="AGeometry">채울 대상 지오메트리. 경계 사각형으로 그라디언트 축을 계산한다.</param>
    /// <param name="AStops">색 정지점 배열(최소 2개).</param>
    /// <param name="AAngleDeg">0=왼→오른쪽, 90=위→아래(기본).</param>
    procedure FillGradientGeometry(AGeometry: ID2D1PathGeometry; const AStops: TArray<TGradientStop>; AAngleDeg: Single = 90);

    { ---- 선 그리기 ---- }
    /// <summary>지정한 Y에서 두 X 좌표를 잇는 가로선을 그린다. 홀수 픽셀 두께에는 0.5px 보정을 적용한다.</summary>
    procedure DrawHLine(AX1, AX2, AY: Integer; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); override;
    /// <summary>지정한 X에서 두 Y 좌표를 잇는 세로선을 그린다. 홀수 픽셀 두께에는 0.5px 보정을 적용한다.</summary>
    procedure DrawVLine(AX, AY1, AY2: Integer; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); override;
    /// <summary>두 정수 좌표를 잇는다. 두께를 정수로 반올림해 최소 1로 제한한 값이 홀수면 양 끝의 X와 Y에 0.5px를 더한다.</summary>
    procedure DrawLine(AX1, AY1, AX2, AY2: Integer; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; override;
    /// <summary>대시/캡/조인을 지정해 선을 그립니다.</summary>
    /// <param name="AStroke">대시 패턴·캡·조인 등을 담은 스트로크 스타일(<c>SolidStroke</c>/<c>DashStroke</c> 로 생성).</param>
    /// <remarks>DrawLine 과 동일하게 0.5px 픽셀 중심 오프셋을 적용합니다 — 두 메서드는
    /// 같은 좌표 규약을 공유합니다.</remarks>
    procedure DrawLineEx(AX1, AY1, AX2, AY2: Integer; AColor: TColor; const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0); override;

    { ---- 도형 외곽선 ---- }
    /// <summary>획의 중심을 두께의 절반만큼 안으로 들여 사각형 테두리를 그린다.</summary>
    procedure DrawRect(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; override;
    /// <summary>대시/캡/조인을 지정해 사각형 외곽선을 그립니다.</summary>
    /// <param name="AStroke">대시 패턴·캡·조인 등을 담은 스트로크 스타일(<c>SolidStroke</c>/<c>DashStroke</c> 로 생성).</param>
    procedure DrawRectEx(const ARect: TRect; AColor: TColor; const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0); override;
    /// <summary>
    ///   점선 사각형 outline. ADashLen 픽셀 on/off 반복.
    /// </summary>
    procedure DrawDashedRect(const ARect: TRect; AColor: TColor; ADashLen: Integer = 4; AAlpha: Single = 1.0; AWidth: Single = 1.0);
    /// <summary>
    ///   점선 가로선. ADashLen 픽셀 on, AGap 픽셀 off 반복.
    /// </summary>
    procedure DrawDashedHLine(AX1, AX2, AY: Integer; AColor: TColor; ADashLen, AGap: Integer; AAlpha: Single = 1.0; AWidth: Single = 1.0);
    /// <summary>
    ///   점선 세로선. <c>ADashLen</c> 픽셀 on, <c>AGap</c> 픽셀 off 반복.
    /// </summary>
    /// <param name="AX">선의 x 좌표.</param>
    /// <param name="AY1">시작 y.</param>
    /// <param name="AY2">끝 y.</param>
    /// <remarks>가로판(<see cref="DrawDashedHLine"/>)과 같은 규칙으로 그립니다.</remarks>
    procedure DrawDashedVLine(AX, AY1, AY2: Integer; AColor: TColor; ADashLen, AGap: Integer; AAlpha: Single = 1.0; AWidth: Single = 1.0);
    /// <summary>획의 중심을 두께의 절반만큼 안으로 들이고 모서리 반경도 그만큼 줄여 둥근 테두리를 그린다.</summary>
    procedure DrawRoundRectOutline(const ARect: TRect; ARadius: Integer; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; override;
    /// <summary>대시/캡/조인을 지정해 둥근 사각형 외곽선을 그립니다(라운드 dash/dot 지원).</summary>
    /// <param name="AStroke">대시 패턴·캡·조인 등을 담은 스트로크 스타일(<c>SolidStroke</c>/<c>DashStroke</c> 로 생성).</param>
    procedure DrawRoundRectOutlineEx(const ARect: TRect; ARadius: Integer; AColor: TColor; const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0); override;
    /// <summary>가로·세로 반지름을 획 두께의 절반만큼 줄여 사각형 안쪽에 타원 테두리를 그린다.</summary>
    procedure DrawEllipse(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; override;
    /// <summary>
    ///   중심 (ACX, ACY), 반지름 AR 의 원호를 그립니다. 각도는 <b>도(degree)</b> 이고
    ///   <b>0 도가 3시 방향</b>, 시계 방향이 양수입니다(12 시에서 시작하려면 -90 을 줍니다).
    /// </summary>
    /// <param name="ASweepDeg">그릴 각도. 360 이상이면 완전한 원을 그립니다.</param>
    /// <param name="AWidth">선 두께(픽셀).</param>
    procedure DrawArc(ACX, ACY: Single; AR: Single; AStartDeg, ASweepDeg: Single;
      AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); override;

    { ---- 삼각형 ---- }
    /// <summary>세 점을 직선으로 이어 닫은 영역을 지정한 색과 불투명도로 채운다.</summary>
    procedure FillTriangle(const AP1, AP2, AP3: TPoint; AColor: TColor; AAlpha: Single = 1.0);
    /// <summary>
    ///   세 꼭짓점이 <b>둥글게 처리된</b> 삼각형을 채웁니다.
    /// </summary>
    /// <remarks>
    ///   <see cref="FillTriangle"/> 은 꼭짓점이 수학적으로 뾰족해 작은 글리프(스크롤바 화살표,
    ///   정렬 표시 등)에서 날카로워 보입니다. Windows 기본 위젯의 삼각형 글리프는 꼭짓점이
    ///   약간 뭉툭합니다 — 채운 뒤 같은 색으로 <b>둥근 캡·조인</b> 외곽선을 덧그려 그 느낌을 냅니다.
    ///   <para>
    ///   <b>ARadius 는 96DPI 기준 논리 px 입니다.</b> 캔버스는 자체 DPI 를 모르므로 호출자가
    ///   현재 배율로 스케일한 값을 넘겨야 합니다(<c>MulDiv(1, CurrentPPI, 96)</c> 등).
    ///   0 이면 <see cref="FillTriangle"/> 과 동일합니다.
    ///   </para>
    /// </remarks>
    /// <param name="ARadius">꼭짓점을 뭉툭하게 만들 반경(px, 이미 DPI 스케일된 값).</param>
    procedure FillTriangleSoft(const AP1, AP2, AP3: TPoint; AColor: TColor;
      ARadius: Single; AAlpha: Single = 1.0);
    /// <summary>임의의 닫힌 다각형을 채웁니다(점 3개 이상).</summary>
    /// <remarks>
    ///   작은 글리프(스크롤바 화살표 등)를 <b>좌우 대칭</b>으로 그릴 때 유용합니다.
    ///   꼭짓점이 한 점인 삼각형은 픽셀 경계에서 한쪽에만 AA 가 걸려 기울어 보이는데,
    ///   Windows 기본 위젯처럼 <b>꼭짓점을 평평하게</b>(사다리꼴) 만들면 양쪽 AA 가 대칭이 됩니다.
    /// </remarks>
    procedure FillPolygon(const APoints: array of TPoint; AColor: TColor; AAlpha: Single = 1.0); override;
    /// <summary>
    ///   닫힌 다각형의 <b>외곽선</b>을 그립니다.
    /// </summary>
    /// <remarks>
    ///   주의: 선분을 <c>DrawLine</c> 으로 이어 그리면 꺾이는 지점에서 이음매가 벌어져 굵기가
    ///   튄다(체크마크에서 겪은 것과 같은 문제). 하나의 path geometry 로 그려 마이터 조인이
    ///   적용되게 한다.
    /// </remarks>
    /// <param name="APoints">꼭짓점(3개 이상). 마지막 점에서 첫 점으로 자동으로 닫힙니다.</param>
    /// <param name="AColor">선 색.</param>
    /// <param name="AAlpha">불투명도.</param>
    /// <param name="AWidth">선 굵기.</param>
    procedure DrawPolygon(const APoints: array of TPoint; AColor: TColor;
      AAlpha: Single = 1.0; AWidth: Single = 1.0); override;

    { ---- 탭 모양 (크롬 스타일) ---- }
    /// <summary>
    ///   크롬 브라우저 스타일 탭 외곽을 채웁니다. 둥근 상단 모서리 + 하단 양옆이
    ///   바깥으로 벌어지는 오목 어깨곡선(콘텐츠로 자연스럽게 이어지는 모양).
    /// </summary>
    /// <param name="ARect">탭 본체 사각형. 좌우 어깨는 이 영역 바깥으로 확장됩니다.</param>
    /// <param name="ARadius">상단 모서리 반경.</param>
    /// <param name="AFlare">하단 어깨가 좌우로 벌어지는 폭.</param>
    /// <param name="AFlipY">
    ///   True 면 상하 반전된 모양(둥근 하단 모서리 + 상단 오목 어깨)을 그린다 — 콘텐츠가 탭 위에
    ///   놓이는 하단 배치 탭바(TabPosition=tpBottom)용.
    /// </param>
    procedure FillTabShape(const ARect: TRect; ARadius, AFlare: Integer; AColor: TColor; AAlpha: Single = 1.0; AFlipY: Boolean = False);
    /// <summary>
    ///   <see cref="FillTabShape"/> 와 동일한 크롬 탭 외곽선만 그립니다.
    /// </summary>
    /// <param name="AClosed">
    ///   True(기본)면 하단을 닫은 완전한 외곽선. False 면 하단을 열어(바닥 직선 생략) 상단+양옆만
    ///   그린다 — 크롬 탭이 콘텐츠와 이어지는(하단 경계선 없는) 테두리에 사용.
    /// </param>
    /// <param name="AFlipY"><see cref="FillTabShape"/> 의 AFlipY 와 동일.</param>
    procedure DrawTabShapeOutline(const ARect: TRect; ARadius, AFlare: Integer; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0; AClosed: Boolean = True; AFlipY: Boolean = False);
    /// <summary>
    ///   사다리꼴(대각선 베벨) 탭 외곽을 채웁니다 — 곡선 없이 직선 대각선으로 좁아지는 모양
    ///   (열린 변이 넓고, 반대 변은 사각形). <c>ABevel</c> 폭만큼 좌우가 바깥으로 벌어진다.
    /// </summary>
    /// <param name="AOpenTop">True 면 상단이 넓은 변(콘텐츠와 맞닿음), False 면 하단이 넓은 변.</param>
    procedure FillTrapezoidTab(const ARect: TRect; ABevel: Integer; AOpenTop: Boolean; AColor: TColor; AAlpha: Single = 1.0);
    /// <summary>
    ///   <see cref="FillTrapezoidTab"/> 와 동일한 외곽선만 그립니다.
    /// </summary>
    /// <param name="AClosed">
    ///   True(기본)면 완전히 닫은 외곽선. False 면 넓은 변(콘텐츠와 맞닿는 쪽)을 열어(직선 생략)
    ///   나머지 변만 그린다.
    /// </param>
    procedure DrawTrapezoidTabOutline(const ARect: TRect; ABevel: Integer; AOpenTop: Boolean; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0; AClosed: Boolean = True);

    { ---- 아이콘 ---- }
    /// <summary>
    ///   핀 아이콘을 그립니다. 중심 좌표 기준.
    /// </summary>
    procedure DrawCheckmark(ACX, ACY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0; AStrokeWidth: Single = 1.5); override;
    /// <summary>
    ///   닫기(✕) 표시를 그립니다. 중심 좌표 기준, <paramref name="ASize"/> 는 <b>전체 폭</b>입니다.
    /// </summary>
    /// <remarks>
    ///   주의: 탭 닫기·칩 삭제·Clear 버튼이 각자 두 개의 <c>DrawLine</c> 으로 그리던 것을 모았다.
    ///   크기·두께·알파가 제각각이었고 절반은 DPI 스케일도 하지 않았다.
    /// </remarks>
    /// <param name="ACX">중심 X.</param>
    /// <param name="ACY">중심 Y.</param>
    /// <param name="ASize">전체 폭(px). 대각선 두 획이 이 사각형에 내접합니다.</param>
    /// <param name="AColor">획 색.</param>
    /// <param name="AAlpha">불투명도.</param>
    /// <param name="AStrokeWidth">획 두께.</param>
    procedure DrawClose(ACX, ACY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0; AStrokeWidth: Single = 1.4);
    /// <summary>
    ///   닫기 <b>단추</b>를 그립니다 — 평소에는 옅은 ✕, 마우스를 올리면 빨간 원 위의 흰 ✕.
    /// </summary>
    /// <remarks>
    ///   주의: 앱 안의 모든 닫기 단추(문서 탭·도크 판…)가 이 한 모양을 쓴다 — 컨트롤마다
    ///   그리면 한쪽만 다른 모양으로 남는다.
    /// </remarks>
    /// <param name="ACX">중심 X.</param>
    /// <param name="ACY">중심 Y.</param>
    /// <param name="ADiameter">마우스를 올렸을 때의 원 지름(px).</param>
    /// <param name="AGlyphSize">✕ 의 폭(px).</param>
    /// <param name="AHot">마우스가 단추 위에 있는가(누르는 중도 포함).</param>
    /// <param name="ANormalColor">평소 ✕ 의 색(보통 Theme('text.secondary')).</param>
    procedure DrawCloseButton(ACX, ACY, ADiameter, AGlyphSize: Integer; AHot: Boolean; ANormalColor: TColor);
    /// <summary>
    ///   더하기(＋) 표시를 그립니다. 중심 좌표 기준, <paramref name="ASize"/> 는 전체 폭입니다.
    /// </summary>
    /// <param name="ACX">중심 X.</param>
    /// <param name="ACY">중심 Y.</param>
    /// <param name="ASize">전체 폭(px).</param>
    /// <param name="AColor">획 색.</param>
    /// <param name="AAlpha">불투명도.</param>
    /// <param name="AStrokeWidth">획 두께.</param>
    procedure DrawPlus(ACX, ACY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0; AStrokeWidth: Single = 1.5);

    /// <summary>
    ///   대화상자 런처 글리프 — ㄱ자 모서리와 오른쪽 아래로 향하는 화살표.
    /// </summary>
    /// <param name="ARect">글리프를 담을 사각형. 그 안에 맞춰 그린다.</param>
    /// <param name="AColor">획 색.</param>
    /// <param name="AAlpha">불투명도.</param>
    /// <param name="AStrokeWidth">획 두께.</param>
    /// <remarks>
    ///   리본 그룹 구석에서 "이 그룹의 전체 설정 대화상자를 연다"를 뜻하는 관용 기호다.
    ///   주의: 컨트롤 안에서 손으로 긋지 말고 이 헬퍼를 쓴다 — 손그림은 DPI 스케일을
    ///   빠뜨리기 쉽다(docs/guides/ui-design-language.md R3).
    /// </remarks>
    procedure DrawDialogLauncher(const ARect: TRect; AColor: TColor;
      AAlpha: Single = 1.0; AStrokeWidth: Single = 1.0);
    /// <summary>− 글리프. <see cref="DrawPlus"/> 의 가로획만 그린 것으로 두 글리프의 폭·두께가 항상 같다.</summary>
    procedure DrawMinus(ACX, ACY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0; AStrokeWidth: Single = 1.5);
    /// <summary>
    ///   스핀 버튼 내부(가로 구분선 + 위/아래 화살표)를 그립니다.
    /// </summary>
    /// <remarks>
    ///   주의: 인라인 스핀을 가진 컨트롤(<c>TSpinEdit</c> · <c>TDateTimePicker</c>)이 모두 이
    ///   한 곳을 거치므로 모양이 갈라질 수 없다. 각자 <c>FillTriangle</c> 로 찍으면
    ///   한쪽만 손댈 때 바로 어긋난다.
    ///
    ///   화살표는 <b>각자 칸의 한가운데</b>에 둔다 — 구분선에서 일정 거리만 띄우면 둘이
    ///   가운데로 몰려 붙어 보인다.
    /// </remarks>
    /// <param name="ARect">버튼의 <b>실제</b> 영역. 테두리 인셋을 이미 뺀 사각형을 넘깁니다.</param>
    /// <param name="AColor">화살표 색.</param>
    /// <param name="ADividerColor">위/아래를 가르는 가로 구분선 색.</param>
    /// <param name="APPI">현재 DPI.</param>
    procedure DrawSpinButtons(const ARect: TRect; AColor, ADividerColor: TColor; APPI: Integer);
    /// <summary>
    ///   포커스 표시 사각형을 <b>점선</b>으로 그립니다(Windows 관례).
    /// </summary>
    /// <remarks>
    ///   주의: 실선이면 둥근 버튼 안에 각진 실선이 들어가 별개의 상자처럼 보인다.
    ///   Windows 는 포커스를 점선 사각형으로 표시하고 색도 강조색이 아니라 글자색 계열을 쓴다 —
    ///   테두리·강조선과 헷갈리지 않게 하기 위해서다. 호출측은 글자색을 넘기면 된다.
    /// </remarks>
    /// <param name="ARect">점선을 그릴 사각형(호출측이 인셋을 이미 적용).</param>
    /// <param name="AColor">점선 색. 보통 그 컨트롤의 글자색.</param>
    /// <param name="AAlpha">투명도(기본 0.5 — 은은하게).</param>
    procedure DrawFocusRect(const ARect: TRect; AColor: TColor; AAlpha: Single = 0.5); override;
    /// <summary>고정 표시를 <b>압정(押釘)</b> 모양으로 그립니다(중심 좌표 기준).</summary>
    /// <remarks>
    ///   머리·목·챙·바늘을 갖춘 한 붓 그리기다 — 원 하나에 선 하나면 압정이 아니라
    ///   <b>막대사탕</b>으로 보인다. 치수는 배율을 따른다(96DPI 고정이면 고배율에서 점처럼 작아진다).
    ///   <para>주의: <b>색은 호출측이 정한다</b> — 여기서 빨강 같은 것을 박으면 테마를 벗어난다.</para>
    /// </remarks>
    /// <param name="ACX">가로 중심.</param>
    /// <param name="ACY">세로 중심.</param>
    /// <param name="AColor">칠할 색. 보통 <c>Theme('text.secondary')</c> 계열.</param>
    /// <param name="AAlpha">투명도.</param>
    /// <param name="ASize">한 변(px). 0 이면 96DPI 기준 12 — 호출측이 DPI 로 올려 넘긴다.</param>
    procedure DrawPin(ACX, ACY: Integer; AColor: TColor; AAlpha: Single = 1.0;
      ASize: Integer = 0; AHorizontal: Boolean = False);
    /// <summary>
    ///   별표(*) 표시를 도형으로 그립니다(중심 좌표 기준, 3선 교차 = 6방향).
    ///   필수 입력 표시 등에 공용으로 사용합니다.
    /// </summary>
    procedure DrawAsterisk(ACX, ACY, ARadius: Integer; AColor: TColor; AAlpha: Single = 1.0; AThickness: Single = 1.2);

    { ---- 앱 공통 그리기 패턴 (구 SCGraphics 헬퍼) ---- }
    /// <summary>
    ///   삼각형 화살표를 그립니다.
    /// </summary>
    procedure DrawArrow(ACX, ACY: Integer; ADir: TArrowDir; AColor: TColor; ASize: Integer = 4);
    /// <summary>
    ///   뱃지(작은 둥근 사각형 + 중앙 글자)를 그립니다.
    /// </summary>
    procedure DrawBadge(AX, AY: Integer; const AText: string; ABgColor: TColor; const AFont: string; ASize: Integer = 14; AFontSize: Integer = 6; AOutline: Boolean = False);
    /// <summary>
    ///   색상 표시 원을 그립니다.
    /// </summary>
    procedure DrawColorDot(ACX, ACY, ARadius: Integer; AColor: TColor; ABorderColor: TColor = clNone);
    /// <summary>
    ///   선택/호버 배경을 둥근 사각형으로 그립니다.
    /// </summary>
    procedure DrawSelectionBg(const ARect: TRect; ASelected, AHover: Boolean; AAccentColor, ABorderColor: TColor; ARadius: Integer = 3; ASelAlpha: Single = 0.35); overload;
    /// <summary>
    ///   선택/호버 배경을 그립니다 — 호버를 <b>세기</b>(0~1)로 받는 오버로드.
    /// </summary>
    /// <param name="ARect">그릴 사각.</param>
    /// <param name="ASelected">선택 상태. True 면 호버 세기와 무관하게 선택 배경만 그립니다.</param>
    /// <param name="AHoverAlpha">호버 세기(0=없음, 1=완전). 상태 전환 진행률을 그대로 넘기면 됩니다.</param>
    /// <param name="AAccentColor">선택 배경색.</param>
    /// <param name="ABorderColor">호버 배경색.</param>
    /// <param name="ARadius">모서리 반지름.</param>
    /// <param name="ASelAlpha">
    ///   선택 배경의 불투명도. 기본 0.35 는 <b>accent(브랜드 색)를 옅게 깔던</b> 시절의 값이다.
    ///   <c>selection</c> 토큰처럼 이미 옅은 색을 넘길 때는 1.0 을 준다 — 아니면 두 번 옅어져
    ///   선택이 보이지 않는다.
    /// </param>
    procedure DrawSelectionBg(const ARect: TRect; ASelected: Boolean; AHoverAlpha: Single; AAccentColor, ABorderColor: TColor; ARadius: Integer = 3; ASelAlpha: Single = 0.35); overload;
    /// <summary>
    ///   필터 매칭 부분을 강조색으로 그리는 텍스트(매칭부 AHighlightColor, 나머지 ANormalColor).
    /// </summary>
    procedure DrawHighlightedText(const AText, AFilter: string; AX, AY: Integer; ANormalColor, AHighlightColor: TColor);
    /// <summary>
    ///   키 캡(kbd) 그룹 너비를 측정합니다. 예: "Ctrl+S" → 2개 박스 총 너비.
    /// </summary>
    /// <param name="AHeight">캡 높이(px). <b>0 이면 기본 높이</b>(<see cref="KbdCapHeight"/>).
    ///   주의: <see cref="DrawKbdCap"/> 에 넘길 값과 <b>같은 값</b>을 넘겨야 잰 너비와 그린 너비가 맞는다.</param>
    function MeasureKbdCap(const AShortcut: string; AHeight: Integer = 0): Integer;
    /// <summary>
    ///   지정 위치에 mkdocs Material 스타일 키 캡 그룹을 그립니다. 그린 너비 반환.
    /// </summary>
    /// <param name="AHeight">
    ///   캡 높이(px). <b>0 이면 기본 높이</b>(<see cref="KbdCapHeight"/>) — 메뉴·힌트는 이 자리를 비운다.
    ///   <para>주의: <b>줄 높이에 맞춰야 하는 자리가 있다</b>: 편집기 거터의 북마크 표식은 글꼴·줌에
    ///   따라 줄 높이가 변하는데 캡이 고정 크기면 확대할수록 <b>줄 한가운데 작은 점</b>이 된다.
    ///   그런 자리는 줄 높이를 넘긴다.</para>
    ///   <para>주의: 높이를 주면 <b>글자 크기·좌우 패딩·모서리·간격이 함께 비례</b>한다 — 높이만
    ///   늘리면 글자가 캡 안에서 헤엄친다.</para>
    /// </param>
    function DrawKbdCap(AX, AY: Integer; const AShortcut: string; ATextColor, ABgColor, ABorderColor: TColor;
      AHeight: Integer = 0): Integer;

    { ---- 텍스트 ---- }
    /// <summary>이후 텍스트 그리기와 측정에 쓸 글꼴 이름, 크기(pt), 굵게·기울임 여부를 설정한다.</summary>
    procedure SetFont(const AFamily: string; ASize: Single; ABold: Boolean = False; AItalic: Boolean = False); override;
    /// <summary>
    ///   스타일시트가 정한 글꼴을 건다. 이후 SetFont 는 여기 정해진 것(빈 글꼴·음수 크기·-1 는 미설정)을
    ///   컨트롤이 준 값보다 앞세운다 — 컨트롤마다 스타일 글꼴을 읽는 코드를 따로 두지 않아도 CSS 의
    ///   font-* 가 모든 컨트롤에 닿는다.
    /// </summary>
    procedure SetStyleFont(const AFamily: string; ASize: Single; ABold, AItalic: Integer; ABaseSize: Single = -1);
    /// <summary>
    ///   스타일 글꼴을 한 부분(머리글·셀 등)만 바꾼다: 비어 있지 않은 값만 지금 값을 덮고, PopStyleFont 가
    ///   되돌린다(네 겹까지). 바꾼 뒤 컨트롤은 SetFont 를 다시 불러야 새 글꼴이 걸린다.
    /// </summary>
    procedure PushStyleFont(const AFamily: string; ASize: Single; ABold, AItalic: Integer);
    procedure PopStyleFont;
    /// <summary>현재 캔버스에 설정된 글꼴 이름을 반환한다.</summary>
    function  FontFamily: string; override;
    /// <summary>현재 캔버스에 설정된 글꼴 크기를 포인트 단위로 반환한다.</summary>
    function  FontSize: Single; override;
    /// <summary>현재 글꼴 설정에서 굵게가 켜져 있으면 True를 반환한다.</summary>
    function  FontBold: Boolean; override;
    /// <summary>현재 글꼴 설정에서 기울임이 켜져 있으면 True를 반환한다.</summary>
    function  FontItalic: Boolean; override;
    /// <summary>글꼴 pt 를 픽셀로 환산할 때 쓰는 배율(기본 96 = 96DPI).</summary>
    /// <remarks>
    ///   주의: <b>이것이 없으면 글자만 DPI 를 따라가지 않는다.</b> 캔버스 좌표는 디바이스
    ///   픽셀이라 컨트롤이 <c>Sc()</c> 로 올려 주지만, 글꼴은 <c>SetFont</c> 에 넘긴
    ///   <b>pt</b> 를 여기서 픽셀로 바꾸므로 배율을 모르면 96DPI 크기 그대로 그려진다 —
    ///   상자는 커지고 글자는 안 커지는 모양이 된다.
    ///   <para>컨트롤은 <c>BeginD2DPaint</c> 에서 자기 <c>CurrentPPI</c> 를 넣는다.
    ///   96 이면 1배라 100% 에서는 pt 가 그대로 px 환산된다.</para>
    ///   <para>주의: <b>글꼴 크기를 손으로 DPI 보정하지 않는다</b> — 여기서
    ///   한 번 더 곱해져 두 배로 커진다.</para>
    /// </remarks>
    property PPI: Integer read FPPI write FPPI;
    /// <summary>96DPI 기준 논리값을 이 캔버스의 배율로 올린다.</summary>
    /// <remarks>
    ///   주의: <b>렌더러(class function)에는 배율 원천이 없다</b> — 컨트롤이 아니라
    ///   <c>CurrentPPI</c> 를 볼 수 없어서, 여백·반경·선 두께가 96DPI 값 그대로
    ///   박혀 있기 쉽다. 캔버스는 배율을 아니 여기서 꺼내 쓴다.
    /// </remarks>
    /// <param name="AValue">96DPI 기준 값.</param>
    /// <returns>이 캔버스 배율의 픽셀 값.</returns>
    function ScaledPx(AValue: Integer): Integer;
    /// <summary>키 캡 글꼴 크기(pt) — 앱 줌이 반영된 값.</summary>
    function KbdFontPt: Single;
    /// <summary>키 캡 한 칸의 높이(픽셀) — 이 캔버스의 배율이 반영된 값.</summary>
    /// <remarks>
    ///   주의: <b>세로 가운데를 맞추려면 이 값을 물어야 한다.</b> 캡은 <c>DrawKbdCap</c> 안에서
    ///   96DPI 상수를 <c>ScaledPx</c> 로 올려 그리는데, 부르는 쪽이 그 상수를 자기 파일에
    ///   다시 적어 두면 <b>배율을 안 올린 값</b>과 견주게 되어 고DPI 에서 캡이 위로
    ///   치우친다(<c>Vcl.Bar</c> 의 메뉴 단축키가 그 상태였다).
    /// </remarks>
    function KbdCapHeight: Integer;
    /// <summary>앱 줌 배율(1.0=없음). <see cref="ScaledPx"/> 에만 곱해진다.</summary>
    /// <remarks>
    ///   주의: <b>글꼴에는 곱하지 않는다</b> — 줌은 VCL 이 <c>Font.Height</c> 를 이미 키워
    ///   두므로 <c>SetFont</c> 에 오는 pt 자체가 커져 있다. 여기서 또 곱하면 두 배가 된다.
    ///   치수만 따로 올려 주면 된다.
    /// </remarks>
    property Zoom: Single read FZoom write FZoom;
    /// <summary>텍스트를 그립니다. <c>&amp;</c> 는 가속키 표시로 해석되어 제거되고 다음 글자에
    ///   밑줄이 붙습니다 — 이 가속키 규약 때문에 백엔드 중립 <c>DrawText</c>(실수/ARGB,
    ///   정렬·회전 지원) 오버로드와 별개 구현으로 남습니다.</summary>
    procedure DrawText(const AText: string; AX, AY: Integer; AColor: TColor; AAlpha: Single = 1.0); overload; override;
    /// <summary>사각형 안에 글자를 그립니다.</summary>
    /// <param name="AUnderline">글자 전체에 밑줄. 액셀러레이터 밑줄과는 별개입니다.</param>
    /// <param name="AStrikeOut">글자 전체에 취소선.</param>
    procedure DrawTextRect(const ARect: TRect; const AText: string; AAlignment: TAlignment; AColor: TColor; AAlpha: Single = 1.0; APadding: Integer = 4; ATrimming: Boolean = True; AUnderline: Boolean = False; AStrikeOut: Boolean = False); override;
    /// <summary>
    ///   <see cref="DrawTextRect"/> 와 같되, <paramref name="AHighlight"/> 와 일치하는
    ///   <b>부분 문자열만</b> 다른 색·배경으로 강조합니다(검색 결과 표시).
    /// </summary>
    /// <param name="ARect">그릴 사각형.</param>
    /// <param name="AText">전체 텍스트.</param>
    /// <param name="AAlignment">가로 정렬.</param>
    /// <param name="AColor">기본 글자색.</param>
    /// <param name="AHighlight">강조할 부분 문자열(대소문자 무시). 빈 문자열이면 일반 렌더.</param>
    /// <param name="AHighlightColor">일치 부분의 글자색.</param>
    /// <param name="AHighlightBg">일치 부분의 배경색. <c>clNone</c> 이면 배경을 칠하지 않습니다.</param>
    /// <param name="AAlpha">불투명도.</param>
    /// <param name="APadding">좌우 안쪽 여백.</param>
    /// <param name="ATrimming">넘치면 말줄임(…) 처리.</param>
    /// <remarks>
    ///   주의: 텍스트를 조각내 여러 번 그리지 않는다 — DirectWrite 레이아웃 하나에 <b>범위별
    ///   서식</b>(<c>SetDrawingEffect</c>)을 얹고, 배경은 <c>HitTestTextRange</c> 가 돌려준
    ///   사각형에 칠한다. 조각내면 커닝·정렬·말줄임이 다 어긋난다.
    ///   <para>강조가 있는 호출은 <b>레이아웃 캐시를 쓰지 않는다</b> — 캐시된 레이아웃에
    ///   범위 서식을 남기면 같은 문자열의 다른 셀까지 물든다.</para>
    /// </remarks>
    procedure DrawTextRectHighlight(const ARect: TRect; const AText: string;
      AAlignment: TAlignment; AColor: TColor; const AHighlight: string;
      AHighlightColor: TColor; AHighlightBg: TColor = clNone; AAlpha: Single = 1.0;
      APadding: Integer = 4; ATrimming: Boolean = True);
    /// <summary>현재 글꼴로 액셀러레이터 표시를 처리한 텍스트의 폭을 잰다. 끝 공백을 포함해 정수 픽셀로 올림한다.</summary>
    function TextWidth(const AText: string): Integer; override;
    /// <summary>현재 글꼴의 텍스트 레이아웃 높이를 정수 픽셀로 올림해 반환한다. 빈 문자열은 <c>Wg</c>로 측정한다.</summary>
    /// <remarks>주의: 같은 글꼴의 캐시가 유효하면 이전 측정값을 재사용한다. 줄 수에 따른 높이는 <see cref="TextHeightForWidth"/>로 잰다.</remarks>
    function TextHeight(const AText: string): Integer; override;
    /// <summary>
    ///   지정한 최대 폭 안에서 워드랩이 적용된 실제 텍스트 높이를 반환합니다.
    ///   캐시 없음 — 헤더 레이아웃 계산 등 호출 빈도가 낮은 용도에 사용합니다.
    /// </summary>
    /// <param name="AText">측정할 텍스트</param>
    /// <param name="AMaxWidth">텍스트 레이아웃 최대 폭(픽셀)</param>
    /// <returns>워드랩을 고려한 텍스트 높이(픽셀). 실패 시 0</returns>
    function  TextHeightForWidth(const AText: string; AMaxWidth: Integer): Integer; override;

    { ---- 폰트 메트릭 · 히트테스트 ---- }
    /// <summary>
    ///   현재 폰트의 수직 메트릭(px)을 반환합니다. IDWriteFontFace.GetMetrics 의 디자인
    ///   단위 값을 스케일한 것이라 글리프 내용에 좌우되지 않습니다('Ag' 를 레이아웃해
    ///   재는 방식과 달리 안정적입니다). 폰트 키로 캐시됩니다.
    /// </summary>
    /// <returns>현재 폰트(FontFamily/FontSize/FontBold/FontItalic)의 수직 메트릭. 실패 시 전 필드 0.</returns>
    function GetFontMetrics: TFontMetrics; override;
    function  LeadingAbove(const AText: string): Single; override;
    procedure SetBoldWeight(AWeight: Integer); override;
    /// <summary>
    ///   현재 폰트로 한 줄을 DirectWrite 가 놓는 대로 잰다: 줄 높이와 줄 위에서 기준선까지(px).
    ///   DrawText·DrawTextRect 가 쓰는 레이아웃과 같아 그려지는 자리와 맞는다(디자이너가 글자
    ///   기준선을 맞출 때 쓴다). AText 를 주면 그 글로 잰다 — 다른 글꼴로 그려지는 글자가 있으면
    ///   기준선이 달라진다. 재지 못하면 둘 다 0.
    /// </summary>
    procedure MeasureTextLine(out AHeight, ABaseline: Single; const AText: string = '');
    /// <summary>
    ///   레이아웃된 텍스트에서 (AX, AY) 위치에 대응하는 캐럿/삽입 위치를 반환합니다.
    ///   주의: 반환값은 "찍힌 글자의 인덱스"가 아니라 "캐럿을 놓을 삽입 위치"입니다주의: —
    ///   찍은 지점이 글자의 뒤쪽 절반이면(ATrailing=True) 내부에서 이미 다음 글자 앞으로
    ///   +길이 보정을 마친 값을 돌려줍니다. DirectWrite 의 흔한 관용구
    ///   `pos := HitTestPoint(...); if trailing then Inc(pos, len);` 를 이 API 결과에
    ///   그대로 적용하면 글자 하나를 두 번 건너뛰는 버그가 됩니다 — ATrailing 은 참고용
    ///   정보일 뿐이며 반환값에 다시 반영해서는 안 됩니다.
    ///   주의: 인덱스는 0-based UTF-16 코드 단위입니다(델파이 string 의 1-based 인덱스가 아닙니다).
    ///   주의: 이 좌표는 LEADING/NEAR 정렬·자동 줄바꿈으로 구성된 히트테스트 전용 레이아웃
    ///   기준입니다. DrawTextRect 는 단락 정렬(CENTER)·정렬(taLeftJustify 등)·말줄임
    ///   트리밍을 적용하므로, DrawTextRect 로 그린 화면과 이 좌표계가 다를 수 있습니다.
    /// </summary>
    /// <param name="AText">히트테스트할 텍스트.</param>
    /// <param name="AMaxWidth">레이아웃 최대 폭(px) — 그리기에 쓴 폭과 같아야 좌표가 일치한다.</param>
    /// <param name="AX">레이아웃 원점 기준 X 좌표(px).</param>
    /// <param name="AY">레이아웃 원점 기준 Y 좌표(px).</param>
    /// <param name="ATrailing">찍은 지점이 해당 글자의 뒤쪽 절반이면 True. 주의: 정보 제공용 —
    ///   이미 반환값에 반영되어 있으므로 호출자가 다시 더하면 안 된다.</param>
    /// <returns>
    ///   캐럿/삽입 위치(0-based, 뒤쪽 절반이면 이미 +길이 보정된 값). 실패 시 -1.
    /// </returns>
    function HitTestPoint(const AText: string; AMaxWidth, AX, AY: Integer; out ATrailing: Boolean): Integer;
    /// <summary>
    ///   문자 인덱스의 화면 좌표를 반환합니다. 캐럿 배치에 씁니다.
    ///   주의: AIndex 는 0-based UTF-16 코드 단위입니다(델파이 string 의 1-based 인덱스가 아닙니다).
    ///   주의: 이 좌표는 LEADING/NEAR 정렬·자동 줄바꿈으로 구성된 히트테스트 전용 레이아웃
    ///   기준입니다(HitTestPoint 참조) — DrawTextRect 가 그린 화면과 정렬/트리밍이 다르면
    ///   좌표도 어긋납니다.
    /// </summary>
    /// <param name="AText">레이아웃할 텍스트.</param>
    /// <param name="AMaxWidth">레이아웃 최대 폭(px).</param>
    /// <param name="AIndex">0-based 문자 인덱스.</param>
    /// <param name="ATrailing">True 면 해당 문자의 뒤쪽 경계, False 면 앞쪽 경계.</param>
    /// <param name="APoint">해당 위치의 좌표(레이아웃 원점 기준, px)를 돌려받는다.</param>
    /// <returns>해당 줄의 높이(px). 실패 시 0.</returns>
    function HitTestTextPosition(const AText: string; AMaxWidth, AIndex: Integer; ATrailing: Boolean; out APoint: TPoint): Integer;
    /// <summary>
    ///   텍스트 범위를 덮는 사각형들을 반환합니다(줄바꿈되면 여러 개). 드래그 선택
    ///   영역을 그릴 때 씁니다.
    ///   주의: AStart 는 1-based 입니다(델파이 string 인덱스와 동일) — HitTestPoint/
    ///   HitTestTextPosition 의 0-based 인덱스와 다르니 주의. 내부에서 0-based 로
    ///   변환해 DirectWrite 에 전달한다.
    ///   주의: 이 좌표는 LEADING/NEAR 정렬·자동 줄바꿈으로 구성된 히트테스트 전용 레이아웃
    ///   기준입니다(HitTestPoint 참조) — DrawTextRect 가 그린 화면과 정렬/트리밍이 다르면
    ///   좌표도 어긋납니다.
    /// </summary>
    /// <param name="AText">레이아웃할 텍스트.</param>
    /// <param name="AMaxWidth">레이아웃 최대 폭(px).</param>
    /// <param name="AStart">시작 위치(1-based).</param>
    /// <param name="ALength">문자 수.</param>
    /// <returns>범위를 덮는 사각형 배열(레이아웃 원점 기준, px). 실패 시 빈 배열.</returns>
    function GetTextRangeRects(const AText: string; AMaxWidth, AStart, ALength: Integer): TArray<TRect>;
    /// <summary>
    ///   문자열 앞에서 <c>ACount</c> 개 코드 단위까지의 폭(px)을 돌려줍니다. 캐럿 X 를
    ///   구하거나 선택 배경의 좌우 끝을 잡을 때 씁니다. 현재 폰트(<c>SetFont</c>)로 잽니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>문자열을 잘라 재지 않는다</b>(<c>TextWidth(Copy(AText, 1, ACount))</c>).
    ///   잘라 재면 셋이 틀린다 — ①커닝이 경계에서 끊겨 부분의 합이 전체와 달라지고
    ///   ②이모지(서로게이트 페어)·결합 문자·합자의 <b>중간을 가르며</b> ③호출마다
    ///   레이아웃을 새로 만든다. 여기서는 <b>온전한 문자열 하나</b>의 레이아웃에 묻는다.
    ///   <para>주의: <see cref="ColumnFromX"/> 와 <b>같은 레이아웃</b>을 쓰므로 X→위치→X
    ///   왕복이 서로 맞는다. 한쪽만 히트테스트를 쓰면 왕복이 어긋난다.</para>
    ///   <para>주의: <c>ACount</c> 는 0-based UTF-16 코드 단위 <b>개수</b>다(델파이 문자열의
    ///   1-based 인덱스가 아니다). 줄바꿈 없는 한 줄 기준이다.</para>
    /// </remarks>
    /// <param name="AText">잴 문자열 전체. 잘라 넘기지 않는다.</param>
    /// <param name="ACount">앞에서부터 셀 코드 단위 개수(0 이면 0 을 돌려준다).</param>
    /// <returns>그 위치의 X(px). 히트테스트가 실패하면 접두 측정으로 물러선다.</returns>
    function TextPrefixWidth(const AText: string; ACount: Integer): Single;
    /// <summary>
    ///   한 줄 문자열에서 X(px)에 해당하는 <b>삽입 위치</b>를 돌려줍니다. 마우스로 캐럿을
    ///   놓을 때 씁니다. 현재 폰트(<c>SetFont</c>)로 잽니다.
    /// </summary>
    /// <remarks>
    ///   주의: 반환값은 "찍힌 글자의 인덱스"가 아니라 <b>캐럿을 놓을 삽입 위치</b>다 —
    ///   글자의 뒤쪽 절반을 찍으면 다음 글자 앞을 가리킨다(보정이 이미 되어 있다).
    ///   <para>주의: 글자마다 접두 폭을 두 번씩 재면 한 번의 클릭에 레이아웃을
    ///   <b>2N 개</b> 만들고 문자열을 O(n²) 만큼 복사한다. 여기서는 히트테스트 한 번이다.</para>
    ///   <para>주의: <see cref="TextPrefixWidth"/> 와 짝이다 — 둘을 섞어 쓰면 왕복이 맞는다.</para>
    /// </remarks>
    /// <param name="AText">한 줄 문자열 전체.</param>
    /// <param name="AX">문자열 시작을 0 으로 한 X 좌표(px).</param>
    /// <returns>0-based 삽입 위치(0 ~ Length(AText)).</returns>
    function ColumnFromX(const AText: string; AX: Single): Integer;

    { ---- 클리핑 ---- }
    /// <summary>
    ///   축정렬 사각형 클립을 push 합니다. PopClip 으로 닫습니다.
    ///   FTarget 이 없으면(디바이스 로스 등) 아무것도 하지 않되, PopClip 과의 짝을
    ///   맞추기 위해 스택에는 ckNone 항목을 남깁니다.
    /// </summary>
    /// <param name="ARect">클립할 사각형 영역(픽셀).</param>
    procedure PushClip(const ARect: TRect); overload;
    /// <summary>
    ///   둥근 사각형 마스크 + 그룹 투명도를 갖는 레이어를 push 합니다. PopClip 으로 닫습니다.
    ///   ARadius=0 이고 AOpacity>=1.0 이면 자동으로 축정렬 클립으로 강등됩니다(레이어는 비쌉니다).
    /// </summary>
    /// <param name="ARect">레이어의 마스크가 될 둥근 사각형 영역(픽셀).</param>
    /// <param name="ARadius">모서리 반경(px). 0 이면 직각.</param>
    /// <param name="AOpacity">이 레이어에 그려진 모든 것에 곱해지는 투명도(0.0 ~ 1.0).</param>
    procedure PushLayer(const ARect: TRect; ARadius: Integer; AOpacity: Single = 1.0);
    /// <summary>임의 지오메트리를 마스크로 하는 레이어를 push 합니다. PopClip 으로 닫습니다.</summary>
    /// <param name="AGeometry">마스크로 쓸 지오메트리. nil 이면 아무것도 하지 않습니다.</param>
    /// <param name="AOpacity">이 레이어에 그려진 모든 것에 곱해지는 투명도(0.0 ~ 1.0).</param>
    procedure PushLayerGeometry(AGeometry: ID2D1PathGeometry; AOpacity: Single = 1.0);
    /// <summary>현재 경로 버퍼를 마스크로 하는 레이어를 push 합니다. <c>PopClip</c> 으로 닫습니다.</summary>
    /// <remarks>주의: <c>PushLayerGeometry(PathGeometry)</c> 와 같은 일을 하는
    ///   <b>백엔드 중립</b> 이름입니다. 리포트처럼 PDF·SVG 로도 나가는 그리기 코드는
    ///   이쪽을 부릅니다 — <c>ID2D1PathGeometry</c> 를 손에 쥐면 그 코드가 D2D 에 묶입니다.</remarks>
    procedure PushClipPath; override;
    /// <summary>둥근 사각형 클립. <c>PushLayer</c> 로 곧장 간다(경로 버퍼를 건드리지 않는다).</summary>
    procedure PushClipRoundRect(const ARect: TRectF; ARadius: Single); override;
    /// <summary>
    ///   마스크 없이 그룹 투명도만 적용하는 레이어를 push 합니다. PopClip 으로 닫습니다.
    ///   자식 전체를 한 번에 페이드할 때 씁니다(개별 알파를 곱하는 것과 결과가 다릅니다 —
    ///   겹친 도형의 경계가 비쳐 보이지 않습니다).
    /// </summary>
    /// <param name="AOpacity">이 레이어에 그려진 모든 것에 곱해지는 투명도(0.0 ~ 1.0).</param>
    procedure PushOpacity(AOpacity: Single); override;
    /// <summary>
    ///   PushClip/PushLayer/PushLayerGeometry/PushOpacity 로 push 한 가장 안쪽 항목을 닫습니다.
    ///   종류(ckAxisAligned/ckLayer)에 맞는 D2D Pop 을 호출하며, push 가 실제로는 아무것도
    ///   하지 않았던 항목(ckNone)이면 아무 D2D 호출도 하지 않습니다.
    /// </summary>
    procedure PopClip; override;

    /// <summary>렌더 타깃을 지정한 <c>TColor</c>로 지운다.</summary>
    procedure Clear(AColor: TColor); overload;

    { ---- 백엔드 중립 API (TCanvasBase 구현) ----
      좌표 Single · 색 ARGB 패킹. 위의 정수/TColor 오버로드들이 최종적으로 여기에 위임한다.
      주의: DrawLine 만은 위임 방향에 주의 — 정수판은 1px 선이 두 행에 번지지 않도록 0.5px
      픽셀 중심 오프셋을 더한 뒤 넘긴다. 실수판은 좌표를 그대로 쓴다(차트처럼 이미
      소수 좌표를 계산해 오는 호출자가 반 픽셀 밀리면 안 되므로). }
    /// <summary>렌더 타깃을 지정한 ARGB 색으로 지운다.</summary>
    /// <remarks>주의: <c>GlobalAlpha</c>가 1보다 작아도 <c>FadeBaseColor</c>를 지정해야 배경색을 섞어 페이드를 반영한다.</remarks>
    procedure Clear(const AColor: TColorArgb); overload; override;
    /// <summary>실수 좌표로 지정한 사각형의 내부를 ARGB 색으로 채운다.</summary>
    procedure FillRect(const ARect: TRectF; const AColor: TColorArgb); overload; override;
    /// <summary>실수 좌표 사각형의 경계를 획의 중심으로 삼아 지정한 두께로 테두리를 그린다.</summary>
    procedure StrokeRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single); override;
    /// <summary>반 픽셀 보정 없이 지정한 두 실수 좌표를 잇는 선을 그린다.</summary>
    procedure DrawLine(AX1, AY1, AX2, AY2: Single; const AColor: TColorArgb; AWidth: Single); overload; override;
    /// <summary>실수 좌표의 중심점과 반지름으로 정한 원의 내부를 ARGB 색으로 채운다.</summary>
    procedure FillCircle(ACX, ACY, AR: Single; const AColor: TColorArgb); overload; override;
    /// <summary><see cref="StrokeRect"/>와 같이 실수 좌표 사각형의 경계를 획의 중심으로 삼아 테두리를 그린다.</summary>
    procedure DrawRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single = 1.0); overload; override;
    /// <summary>실수 좌표 사각형의 네 모서리에 같은 반경을 적용하고 내부를 ARGB 색으로 채운다.</summary>
    procedure FillRoundRect(const ARect: TRectF; ARadius: Single; const AColor: TColorArgb); overload; override;
    /// <summary>지정한 실수 좌표와 모서리 반경으로 둥근 경로를 만들고 그 경로에 획을 가운데 맞춰 그린다.</summary>
    procedure DrawRoundRectOutline(const ARect: TRectF; ARadius: Single; const AColor: TColorArgb;
      AWidth: Single = 1.0); overload; override;
    /// <summary>실수 좌표 사각형에 내접하는 타원의 내부를 ARGB 색으로 채운다.</summary>
    procedure FillEllipse(const ARect: TRectF; const AColor: TColorArgb); overload; override;
    /// <summary>실수 좌표 사각형에 내접하는 타원의 경계를 획의 중심으로 삼아 그린다.</summary>
    procedure DrawEllipse(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single = 1.0); overload; override;
    /// <summary>사각형을 두 ARGB 색의 선형 그라디언트로 채운다. 세로는 위에서 아래로, 가로는 왼쪽에서 오른쪽으로 진행한다.</summary>
    procedure FillRectGradient(const ARect: TRectF; const AColor1, AColor2: TColorArgb; AVertical: Boolean = True); override;
    /// <summary>현재 경로를 <c>ABounds</c>에서 계산한 가로 또는 세로 축을 따라 두 색의 선형 그라디언트로 채운다.</summary>
    procedure FillPathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF; AVertical: Boolean = True); override;
    /// <summary>쌓인 경로 명령을 비워 새 경로를 기록할 준비를 한다.</summary>
    procedure BeginPath; override;
    /// <summary>지정한 좌표에서 새 하위 경로를 시작한다. 진행 중인 하위 경로는 열린 채로 끝난다.</summary>
    procedure MoveTo(AX, AY: Single); override;
    /// <summary>진행 중인 하위 경로의 끝에서 지정한 좌표까지 직선을 추가한다.</summary>
    procedure LineTo(AX, AY: Single); override;
    /// <summary>진행 중인 하위 경로의 끝에서 지정한 좌표까지 두 제어점을 사용하는 3차 베지어 곡선을 추가한다.</summary>
    procedure BezierTo(ACX1, ACY1, ACX2, ACY2, AX, AY: Single); override;
    /// <summary>중심과 반지름으로 정한 원호를 추가한다. 각도는 라디안이며 0은 오른쪽, 양의 스윕은 시계 방향이다.</summary>
    /// <remarks>주의: 하위 경로가 열려 있으면 현재 끝점에서 원호 시작점까지 직선도 추가된다.</remarks>
    procedure PathArc(ACx, ACy, AR: Single; AStartRad, ASweepRad: Single); override;
    /// <summary>진행 중인 하위 경로의 끝점을 시작점에 이어 닫는다.</summary>
    procedure ClosePath; override;
    /// <summary>기록된 경로의 내부를 지정한 ARGB 색으로 채운다. 경로 명령은 버퍼에 남는다.</summary>
    procedure FillPath(const AColor: TColorArgb); override;
    /// <summary>기록된 경로를 따라 지정한 ARGB 색과 두께로 실선을 그린다.</summary>
    procedure StrokePath(const AColor: TColorArgb; AWidth: Single); override;
    /// <summary>현재 경로에 지정한 두께로 획을 그리고 <c>ABounds</c>에서 계산한 가로 또는 세로 축을 따라 두 색을 보간한다.</summary>
    procedure StrokePathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF; AVertical: Boolean; AWidth: Single); override;
    /// <summary>현재 경로를 고정 패턴으로 그린다. <c>ADotted</c>가 True면 점선, False면 파선이다.</summary>
    procedure StrokePathDashed(const AColor: TColorArgb; AWidth: Single; ADotted: Boolean); override;
    /// <summary>버퍼된 패스를 임의 스트로크 스타일(대시 배열·캡·조인)로 그립니다.
    /// StrokePathDashed 의 2종 고정 패턴으로 부족한 자리(리포트 프레임 등)용.</summary>
    procedure StrokePathEx(const AColor: TColorArgb; AWidth: Single; const AStroke: TStrokeStyle); override;
    /// <summary>버퍼된 패스(BeginPath..ClosePath)를 그리지 않고 지오메트리로 돌려줍니다 —
    /// PushLayerGeometry(임의 도형 클립)·FillGeometry 등에 쓴다. 패스 버퍼는 소모되지 않는다.</summary>
    function  PathGeometry: ID2D1PathGeometry;
    /// <summary>현재 글꼴로 텍스트의 폭과 높이를 실수 픽셀 값으로 잰다. 폭에는 끝 공백을 포함하지 않는다.</summary>
    function  MeasureText(const AText: string): TSizeF; override;
    /// <summary>글자별 누적 폭을 DirectWrite 레이아웃 <b>하나</b>로 한 번에 잰다.</summary>
    /// <remarks>기반 구현(앞에서부터 잘라 가며 재기)은 글자 수의 제곱이다. 여기서는 레이아웃을
    ///   한 번만 만들고 글자마다 뒤쪽 모서리 좌표를 물어 <c>O(n)</c> 으로 채운다.</remarks>
    function  MeasureCharWidths(const AText: string): TArray<Single>; override;
    /// <summary>지정한 좌표를 기준으로 텍스트를 가로 정렬해 그리고, 회전 각도(도)가 있으면 그 좌표를 반올림한 점을 중심으로 회전한다.</summary>
    /// <remarks><c>&amp;</c>는 액셀러레이터 표시로 해석하지 않고 문자로 그린다.</remarks>
    procedure DrawText(const AText: string; AX, AY: Single; const AColor: TColorArgb; AAlign: TAlignment = taLeftJustify; AAngle: Single = 0); overload; override;
    /// <summary>실수 좌표의 축정렬 사각형으로 그리기 영역을 제한한다. <see cref="PopClip"/>으로 해제한다.</summary>
    procedure PushClip(const ARect: TRectF); overload; override;
    /// <summary>입력 화소를 알파가 미리 곱해진 BGRA32로 복사해 등록하고 이미지 핸들을 반환한다.</summary>
    /// <param name="AStride">원본에서 한 행의 시작부터 다음 행의 시작까지의 바이트 거리.</param>
    /// <remarks>주의: 이미 알파를 곱한 BGRA32는 <c>scpfPBgra32</c>로 지정한다. <c>scpfBgra32</c>로 넘기면 알파가 다시 곱해져 반투명 부분이 어두워진다.</remarks>
    /// <returns>등록된 이미지의 핸들. 크기가 0 이하이거나 화소 포인터가 nil이면 0.</returns>
    function  CreateImage(AWidth, AHeight: Integer; APixels: PByte; AStride: Integer;
      AFormat: TCanvasPixelFormat): TCanvasImage; override;
    /// <summary>등록한 이미지를 지정한 사각형 크기로 그리고 불투명도를 적용한다. 렌더 타깃이 바뀌면 비트맵을 다시 만든다.</summary>
    /// <param name="ASmooth">True면 선형 보간, False면 최근접 화소를 사용한다.</param>
    procedure DrawImage(AImage: TCanvasImage; const ARect: TRectF;
      AOpacity: Single = 1.0; ASmooth: Boolean = True); override;
    /// <summary>이미지 핸들에 해당하는 화소와 비트맵을 해제한다. 다른 이미지 핸들은 그대로 유지된다.</summary>
    procedure ReleaseImage(AImage: TCanvasImage); override;
    /// <summary>화소 배열을 가로·세로 격자 크기로 읽어 지정한 사각형에 맞춰 그린다.</summary>
    /// <remarks>주의: 반투명 화소는 RGB에 알파를 미리 곱한 값이어야 한다.</remarks>
    procedure DrawPixels(const ARect: TRectF; const ARgba: TArray<TColorArgb>; AGridW, AGridH: Integer; ASmooth: Boolean); override;

    /// <summary>
    ///   ID2D1PathGeometry를 채우기 색상으로 그립니다.
    /// </summary>
    procedure FillGeometry(AGeometry: ID2D1PathGeometry; AColor: TColor; AAlpha: Single = 1.0);
    /// <summary>
    ///   ID2D1PathGeometry를 스트로크로 그립니다.
    /// </summary>
    procedure DrawGeometry(AGeometry: ID2D1PathGeometry; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0);
    /// <summary>SVG 경로 글자(<c>d</c> 속성)를 지오메트리로 만든다. 외부 DLL 없이 이 유닛이 직접 읽는다.</summary>
    /// <param name="APathData">경로 명령(M L H V C S Q T A Z, 대소문자 모두).</param>
    /// <returns>지오메트리. 읽지 못하면 nil.</returns>
    /// <remarks>
    ///   채움 규칙은 nonzero(아이콘의 구멍은 반대 방향 하위 경로로 뚫는다).
    ///   지오메트리는 장치에 묶이지 않는다 — 한 번 만들어 어느 캔버스에나, 장치가 바뀐 뒤에도 쓴다.
    /// </remarks>
    class function CreateSvgPathGeometry(const APathData: string): ID2D1PathGeometry; static;
    /// <summary>뷰박스 좌표의 SVG 경로 지오메트리를 대상 사각형에 맞춰 그린다(벡터 그대로 — 굽지 않는다).</summary>
    /// <param name="AGeometry"><see cref="CreateSvgPathGeometry"/> 가 만든 지오메트리.</param>
    /// <param name="ARect">그릴 자리.</param>
    /// <param name="AViewBoxW">뷰박스 너비.</param>
    /// <param name="AViewBoxH">뷰박스 높이.</param>
    /// <param name="AStrokeWidth">0 이면 채우고, 크면 그 굵기(뷰박스 단위)로 선을 긋는다.</param>
    /// <param name="AColor">색.</param>
    /// <param name="AAlpha">불투명도.</param>
    procedure DrawSvgPathGeometry(AGeometry: ID2D1PathGeometry; const ARect: TRectF;
      AViewBoxW, AViewBoxH, AStrokeWidth: Single; AColor: TColor; AAlpha: Single = 1.0);
    /// <summary>대시/캡/조인을 지정해 지오메트리를 스트로크합니다.</summary>
    /// <param name="AStroke">대시 패턴·캡·조인 등을 담은 스트로크 스타일(<c>SolidStroke</c>/<c>DashStroke</c> 로 생성).</param>
    procedure DrawGeometryEx(AGeometry: ID2D1PathGeometry; AColor: TColor;
      const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0);
    /// <summary>
    ///   큐빅 베지어 곡선을 그립니다.
    /// </summary>
    /// <param name="AX1">
    ///   시작점 X
    /// </param>
    /// <param name="AY1">
    ///   시작점 Y
    /// </param>
    /// <param name="ACX1">
    ///   컨트롤포인트1 X
    /// </param>
    /// <param name="ACY1">
    ///   컨트롤포인트1 Y
    /// </param>
    /// <param name="ACX2">
    ///   컨트롤포인트2 X
    /// </param>
    /// <param name="ACY2">
    ///   컨트롤포인트2 Y
    /// </param>
    /// <param name="AX2">
    ///   끝점 X
    /// </param>
    /// <param name="AY2">
    ///   끝점 Y
    /// </param>
    procedure DrawBezier(AX1, AY1, ACX1, ACY1, ACX2, ACY2, AX2, AY2: Single; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0);

    /// <summary>
    ///   변환 행렬을 설정합니다.
    /// </summary>
    /// <remarks>
    ///   이 메서드는 현재 변환을 <b>덮어씁니다</b> — 이미 push 된 변환이 있어도 사라집니다.
    ///   회전된 텍스트나 차트 축 라벨처럼 변환을 중첩해야 한다면 <see cref="PushTransform"/> /
    ///   <see cref="TranslateBy"/> / <see cref="ScaleBy"/> / <see cref="RotateAround"/> 와
    ///   <see cref="PopTransform"/> 짝을 쓰십시오. SetTransform 을 중첩 호출하면(예: 이동 안에서
    ///   또 SetTransform) 바깥 변환이 그대로 사라져 의도한 것과 다르게 그려집니다.
    /// </remarks>
    procedure SetTransform(const AMatrix: TD2D1Matrix3x2F);
    /// <summary>
    ///   변환 행렬을 항등 행렬로 초기화합니다.
    /// </summary>
    /// <remarks>
    ///   SetTransform 과 마찬가지로 현재 변환을 <b>덮어씁니다</b> — PushTransform 으로 쌓아온
    ///   변환이 있어도 모두 사라집니다. 중첩된 변환 중 하나만 되돌리려면 <see cref="PopTransform"/>
    ///   을 쓰십시오. <b>변환 스택도 함께 비웁니다</b> — 비우지 않으면 이후 PopTransform 이
    ///   방금 항등으로 되돌린 화면 위에 리셋 이전의 바깥 행렬을 다시 얹어버리기 때문입니다.
    /// </remarks>
    procedure ResetTransform;
    /// <summary>현재 변환에 AMatrix 를 곱해 push 합니다(덮어쓰지 않고 중첩). PopTransform 으로 되돌립니다.</summary>
    /// <param name="AMatrix">현재 변환 안쪽(로컬 좌표계)에 적용할 행렬. 이후 그리기는
    ///   이 행렬이 적용된 뒤 기존 변환이 적용된 좌표계에서 그려집니다.</param>
    procedure PushTransform(const AMatrix: TD2D1Matrix3x2F); overload;
    /// <summary>백엔드 중립 행렬로 push 합니다(<c>TCanvasBase</c> 계약).</summary>
    procedure PushTransform(const AMatrix: TMatrix); overload; override;
    /// <summary>가장 최근 PushTransform(또는 TranslateBy/ScaleBy/RotateAround)이 push 한 변환을 되돌립니다.</summary>
    procedure PopTransform; override;

    { 주의: RotateAround·TranslateBy·ScaleBy 는 여기 두지 않는다 — 전부 PushTransform 한 줄이라
      TCanvasBase 의 것을 그대로 쓴다. 두 벌을 두면 한쪽만 고쳐지는 날이 온다. }

    /// <summary>
    ///   이미지 파일(PNG/JPG/BMP/GIF 등)을 WIC 로 디코드해 D2D 비트맵 생성.
    ///   실패 시 nil. 반환값은 caller 가 캐시하여 재사용 권장(프레임마다 생성 금지).
    /// </summary>
    /// <remarks>
    ///   주의: CreateBitmapFrom{File,Bytes,Stream} 이 만든 비트맵은 WIC 소스 연쇄
    ///   (디코더→IStream/파일)를 <b>지연 참조</b>한다 — 화면·오프스크린 그리기는 생성
    ///   시점의 GPU 복사만 쓰지만, <b>XPS 벡터 인쇄(ID2D1PrintControl.AddPage)는
    ///   인쇄 충실도를 위해 원본 WIC 소스에서 재인코딩</b>한다. 원본 스트림/바이트를
    ///   해제한 뒤 인쇄 커맨드리스트에 이 비트맵이 실려 있으면 AddPage 가
    ///   0x80030009(STG_E_INVALIDPOINTER)로 죽는다.
    ///   인쇄에 실릴 비트맵은 DecodeImageToBuffer + CreateBitmapFromBuffer
    ///   (CPU 픽셀로 연쇄 절단) 경로를 쓸 것.
    /// </remarks>
    function CreateBitmapFromFile(const APath: string): ID2D1Bitmap;
    /// <summary>메모리의 이미지 바이트(PNG/JPG/…)를 WIC 로 디코드해 D2D 비트맵을 만듭니다. 실패 시 nil.</summary>
    /// <param name="ABytes">디코드할 이미지 파일 바이트(PNG/JPG/BMP/GIF 등 WIC 지원 포맷).</param>
    /// <returns>생성된 ID2D1Bitmap. 실패 시 nil.</returns>
    function  CreateBitmapFromBytes(const ABytes: TBytes): ID2D1Bitmap;
    /// <summary>스트림의 이미지를 WIC 로 디코드해 D2D 비트맵을 만듭니다. 실패 시 nil.</summary>
    /// <param name="AStream">디코드할 이미지 스트림. 내부에서 Position 을 0으로 되감는다.</param>
    /// <returns>생성된 ID2D1Bitmap. 실패 시 nil.</returns>
    function  CreateBitmapFromStream(AStream: TStream): ID2D1Bitmap;
    /// <summary>RCDATA 리소스의 이미지를 디코드해 D2D 비트맵을 만듭니다. 실패 시 nil.</summary>
    /// <param name="AResName">RT_RCDATA 로 등록된 리소스 이름.</param>
    /// <returns>생성된 ID2D1Bitmap. 실패 시 nil.</returns>
    function  CreateBitmapFromResource(const AResName: string): ID2D1Bitmap;
    /// <summary>
    ///   비트맵을 타일링해 사각형을 채웁니다(패턴 배경, background-repeat).
    ///   타일 원점은 사각형의 좌상단입니다.
    /// </summary>
    /// <param name="ARect">채울 사각형 영역. 타일 원점이 됩니다.</param>
    /// <param name="ABitmap">타일로 반복할 비트맵.</param>
    /// <param name="AExtendX">X 축 경계 밖 처리 방식(기본 beWrap).</param>
    /// <param name="AExtendY">Y 축 경계 밖 처리 방식(기본 beWrap).</param>
    /// <param name="AAlpha">브러시 전체에 적용되는 알파(0.0~1.0).</param>
    procedure FillRectBitmap(const ARect: TRect; ABitmap: ID2D1Bitmap; AExtendX: TBitmapExtend = beWrap; AExtendY: TBitmapExtend = beWrap; AAlpha: Single = 1.0);
    /// <summary>
    ///   비트맵을 ATile 크기로 스케일해 ATile 의 좌상단에 위상을 맞춰 ARect 를 타일링합니다
    ///   (background-size 가 지정된 background-repeat 용). FillRectBitmap 은 비트맵의
    ///   자연 크기를 타일 주기로 쓰지만, 이 메서드는 ATile.Width/Height 를 실제 타일 크기로
    ///   삼아 브러시 변환에 Scale(ATile.Width/원본폭, ATile.Height/원본높이) 를 먼저 적용하고
    ///   Translation(ATile.Left, ATile.Top) 을 이어 붙인다 — WRAP 확장은 브러시 좌표계(=
    ///   비트맵의 스케일 전 픽셀 공간)에서 주기적이므로, 스케일 후 주기가 정확히
    ///   ATile.Width/Height 가 된다. ATile 의 좌표는 실제 위상 기준점(예: origin_box) 이면
    ///   되고, ARect(채우는 사각형) 는 굳이 그 위상에 맞춰 미리 밀 필요가 없다 — WRAP 은
    ///   어떤 배수만큼 떨어져 있어도 같은 결과를 낸다.
    /// </summary>
    /// <param name="ARect">채울 사각형 영역.</param>
    /// <param name="ABitmap">타일로 반복할 원본 비트맵(자연 크기 그대로 스케일 전 소스).</param>
    /// <param name="ATile">타일의 위상 기준점(Left/Top)과 실제로 그려야 할 크기(Width/Height).</param>
    /// <param name="AExtendX">X 축 경계 밖 처리 방식(기본 beWrap).</param>
    /// <param name="AExtendY">Y 축 경계 밖 처리 방식(기본 beWrap).</param>
    /// <param name="AAlpha">브러시 전체에 적용되는 알파(0.0~1.0).</param>
    procedure FillRectBitmapTiled(const ARect: TRect; ABitmap: ID2D1Bitmap; const ATile: TRect; AExtendX: TBitmapExtend = beWrap; AExtendY: TBitmapExtend = beWrap; AAlpha: Single = 1.0);
    /// <summary>
    ///   HICON 을 WIC 로 D2D 비트맵으로 변환합니다.
    ///   AIcon=0 또는 RenderTarget 미초기화 시 nil 반환.
    ///   실패 시 nil. 반환값은 caller 가 캐시하여 재사용 권장.
    /// </summary>
    /// <param name="AIcon">변환할 HICON 핸들. 0이면 nil 반환.</param>
    /// <returns>생성된 ID2D1Bitmap. 실패 시 nil.</returns>
    function CreateBitmapFromHIcon(AIcon: HICON): ID2D1Bitmap;
    /// <summary>
    ///   ARGB8888 premultiplied 버퍼에서 D2D 비트맵을 생성합니다.
    ///   stride = AWidth * 4. 픽셀 포맷은 DXGI_FORMAT_B8G8R8A8_UNORM premultiplied.
    ///   실패 시 nil (RenderTarget 미초기화, nil 버퍼, 크기 0 포함).
    /// </summary>
    /// <param name="ABuffer">ARGB8888 premultiplied 픽셀 배열 포인터</param>
    /// <param name="AWidth">비트맵 폭(픽셀)</param>
    /// <param name="AHeight">비트맵 높이(픽셀)</param>
    /// <returns>생성된 ID2D1Bitmap. 실패 시 nil.</returns>
    function  CreateBitmapFromBuffer(ABuffer: PCardinal; AWidth, AHeight: Integer): ID2D1Bitmap;
    /// <summary>
    ///   D2D 비트맵을 대상 사각형에 스케일하여 그립니다.
    /// </summary>
    /// <param name="ABitmap">그릴 비트맵. <c>nil</c> 이면 아무 일도 하지 않습니다.</param>
    /// <param name="ADest">그릴 위치·크기.</param>
    /// <param name="AAlpha">불투명도. 0.0(투명) ~ 1.0(불투명).</param>
    /// <param name="AQuality">보간 품질. 생략하면 <c>bqLinear</c> — <b>현행과 같은 동작</b>입니다.</param>
    /// <remarks>
    ///   주의: <c>bqLinear</c> 를 넘을 때만 <c>ID2D1DeviceContext</c> 로 승격합니다. 승격할 수 없는
    ///   환경(D2D 1.1 미지원)에서는 <b>조용히 선형으로 그립니다</b> — 그림이 사라지는 것보다
    ///   낫고, 품질은 어차피 보이는 것이라 호출측이 판단할 수 있습니다.
    /// </remarks>
    procedure DrawBitmap(ABitmap: ID2D1Bitmap; const ADest: TRect; AAlpha: Single = 1.0;
      AQuality: TBitmapQuality = bqLinear); overload;
    /// <summary>
    ///   VCL <c>TBitmap</c> 을 대상 사각형에 스케일하여 그립니다 — GDI 로 만든 그림을
    ///   D2D 면에 얹는 다리입니다.
    /// </summary>
    /// <param name="ABitmap">그릴 비트맵. <c>nil</c> 이거나 크기가 0 이면 아무 일도 하지 않습니다.</param>
    /// <param name="ADest">그릴 위치·크기(클라이언트 좌표).</param>
    /// <param name="ASmooth">확대·축소 시 보간할지. <c>False</c> 면 도트가 또렷합니다.</param>
    /// <remarks>
    ///   <para>주의: <b>매 프레임 부르지 마십시오.</b> 픽셀을 한 줄씩 복사하므로 큰 그림에서는
    ///   비쌉니다. 원본이 바뀔 때만 부르고, 결과가 필요하면 호출측이 캐시하십시오.</para>
    ///   <para>주의: <b>알파를 강제로 채웁니다.</b> <c>pf32bit</c> 비트맵의 네 번째 바이트는 VCL 이
    ///   그리는 경로에서 <c>0</c> 으로 남는 일이 흔한데, 그대로 두면 "완전 투명"으로 읽혀
    ///   그림이 통째로 사라집니다. 그래서 이 함수는 <b>불투명하게</b> 그립니다.</para>
    ///   <para>원본이 <c>pf32bit</c> 가 아니면 내부에서 32비트 사본을 만들어 씁니다 —
    ///   넘긴 비트맵의 <c>PixelFormat</c> 은 바뀌지 않습니다.</para>
    ///   <para>주의: <b>기반의 같은 이름 메서드를 <c>override</c> 한다</b> — 이쪽은 <c>DrawPixels</c>
    ///   (비트맵 업로드)로 푼다. 기반은 문서 백엔드까지 함께 보므로 손잡이 경로를 쓴다.</para>
    /// </remarks>
    procedure DrawBitmap(ABitmap: Vcl.Graphics.TBitmap; const ADest: TRect;
      ASmooth: Boolean = True); overload; override;
    /// <summary>
    ///   VCL 비트맵을 <b>알파 채널을 보존해</b> 그립니다. pf32bit 의 네 번째 바이트를
    ///   straight 알파로 읽어 premultiply 후 합성합니다 — PNG 에서 옮겨 담은 도장·서명
    ///   이미지처럼 알파가 실린 비트맵용.
    /// </summary>
    /// <remarks>
    ///   주의: VCL 이 GDI 로 그린 픽셀은 알파가 0 인 채 남는 일이 흔하다 — 그런 비트맵을
    ///   여기로 보내면 <b>전부 투명해져 아무것도 안 나온다</b>. 알파를 실제로 채운
    ///   비트맵에만 쓰고, 불확실하면 DrawBitmap(알파 강제 불투명)을 쓸 것.
    /// </remarks>
    procedure DrawBitmapAlpha(ABitmap: Vcl.Graphics.TBitmap; const ADest: TRect;
      ASmooth: Boolean = True); override;
    /// <summary>
    ///   VCL 비트맵을 <b>한 번 등록</b>해 두고 <see cref="DrawImage"/> 로 되풀이해 그립니다.
    /// </summary>
    /// <param name="ABitmap">등록할 비트맵. 내용은 <b>등록 시점에 복사</b>된다.</param>
    /// <param name="AHasAlpha">넷째 바이트가 <b>진짜 알파</b>면 <c>True</c>.</param>
    /// <returns>그림 손잡이. 실패하면 <c>0</c>. 다 쓰면 <see cref="ReleaseImage"/>.</returns>
    /// <remarks>
    ///   <para>주의: <b>같은 그림을 반복해 그릴 때 쓴다.</b> <see cref="DrawBitmap"/> 은
    ///   <b>호출마다</b> 화소를 정규화하고 D2D 비트맵을 새로 만든다 — 아이콘·배경·로고처럼
    ///   내용이 안 바뀌는 그림에는 그 값을 매 프레임 치르는 셈이다. 여기로 등록해 두면
    ///   두 번째부터 비용이 <b>0</b> 이고, 타깃이 바뀌면(디바이스 로스·오프스크린)
    ///   슬롯이 알아서 다시 만든다.</para>
    ///   <para>주의: <b>자동으로 캐시하지 않는 까닭</b> — <c>TBitmap</c> 은 <b>내용이 바뀌었는지
    ///   알려 주지 않는다</b>. 포인터로 캐시하면 남이 <c>Canvas</c> 로 고쳐 그린 그림이
    ///   <b>옛 모습으로 남고</b>, 그 결함은 「가끔 화면이 안 바뀐다」로 보고된다.
    ///   내용이 바뀌면 <b>부르는 쪽이</b> 풀고 다시 등록한다.</para>
    /// </remarks>
    function  CreateImageFromBitmap(ABitmap: Vcl.Graphics.TBitmap;
      AHasAlpha: Boolean = False): TCanvasImage;
    /// <summary>
    ///   <c>TPixelBuffer</c> 를 <b>복사 없이</b> 그립니다.
    /// </summary>
    /// <param name="ABuffer">그릴 버퍼(BGRA8 · top-down).</param>
    /// <param name="ADest">놓을 자리.</param>
    /// <param name="AHasAlpha">알파가 <b>미리 곱해져</b> 있으면 <c>True</c>. 아니면 알파를 무시한다.</param>
    /// <param name="ASmooth">확대·축소 시 부드럽게.</param>
    /// <remarks>
    ///   주의: <c>TBitmap</c> 판이 치르던 중간 배열 할당과 줄 옮기기가 없다 — 버퍼가 이미 D2D 가
    ///   원하는 모양이기 때문이다. 다만 <b>GPU 업로드는 그대로 남는다</b>. 같은 그림을
    ///   되풀이해 그린다면 이것보다 <see cref="CreateImage"/> + <see cref="DrawImage"/> 가
    ///   훨씬 낫다.
    /// </remarks>
    procedure DrawBuffer(ABuffer: TPixelBuffer; const ADest: TRect;
      AHasAlpha: Boolean = False; ASmooth: Boolean = True);
    /// <summary>
    ///   D2D 비트맵의 픽셀 크기(가로,세로). 비트맵이 nil 이면 (0,0).
    /// </summary>
    function BitmapSize(ABitmap: ID2D1Bitmap): TSize;

    /// <summary>
    ///   둥근 사각형의 블러 드롭섀도를 그립니다. 결과 비트맵은 (크기·반경·블러·색·알파)로
    ///   캐시되므로 매 프레임 다시 굽지 않습니다. ID2D1DeviceContext 를 못 얻는 환경(D2D 1.1
    ///   미지원)에서는 다중 패스 근사로 자동 폴백합니다(한 번만 로그).
    /// </summary>
    /// <param name="ARect">그림자를 드리울 원본 도형(카드 본체)의 사각형.</param>
    /// <param name="ARadius">모서리 반경(px).</param>
    /// <param name="ABlur">가우시안 표준편차(px). 0 이하면 블러 없이 단색 사각형.</param>
    /// <param name="AOffsetX">그림자 X 오프셋(px).</param>
    /// <param name="AOffsetY">그림자 Y 오프셋(px).</param>
    /// <param name="AColor">그림자 색상.</param>
    /// <param name="AAlpha">그림자 알파(0.0~1.0).</param>
    procedure DrawShadow(const ARect: TRect; ARadius: Integer; ABlur: Single; AOffsetX, AOffsetY: Integer; AColor: TColor; AAlpha: Single = 0.35);

    /// <summary>
    ///   SVG XML 문자열을 ASize×ASize 로 래스터화하여 (AX,AY)에 그립니다(RenderSvgToBuffer, 크기·문서별 캐시).
    /// </summary>
    procedure DrawSvg(const ASvgXml: string; AX, AY, ASize: Integer; AAlpha: Single = 1.0); overload;
    /// <summary>SVG XML 문자열을 대상 사각형에 맞춰 그립니다(정사각 기준 크기 = 짧은 변).</summary>
    procedure DrawSvg(const ASvgXml: string; const ADest: TRect; AAlpha: Single = 1.0); overload;
    /// <summary>.svg 파일을 읽어 그립니다. (XML 문자열과 시그니처가 겹쳐 오버로드 불가라 별도 이름.)</summary>
    procedure DrawSvgFile(const AFileName: string; AX, AY, ASize: Integer; AAlpha: Single = 1.0);
    /// <summary>RCDATA 리소스(SVG)를 읽어 그립니다. AResName = 리소스 이름.</summary>
    procedure DrawSvgResource(const AResName: string; AX, AY, ASize: Integer; AAlpha: Single = 1.0);

    /// <summary>
    ///   [Direct2D 네이티브] SVG XML 에서 ID2D1SvgDocument 를 생성한다(GPU 벡터).
    ///   반환 문서를 caller 가 캐시해 DrawSvgImage 로 반복 그리면 GPU 에서 효율적.
    ///   D2D 가 모르는 것은 System.Svg 가 아는 꼴로 바꿔 넘긴다(RenderSvgToBuffer 참고).
    /// </summary>
    /// <returns>ID2D1SvgDocument (IUnknown). 실패 시 nil.</returns>
    function CreateSvgDocumentFromXml(const ASvgXml: string; AWidth, AHeight: Single): IUnknown;
    /// <summary>[Direct2D 네이티브] CreateSvgDocumentFromXml 로 만든 문서를 (AX,AY)에 ASize 로 그린다.</summary>
    procedure DrawSvgImage(ASvgDoc: IUnknown; AX, AY, ASize: Integer);

    /// <summary>필요할 때 초기화하는 공용 단일 스레드 Direct2D 팩토리를 돌려준다.</summary>
    /// <returns>공용 <c>ID2D1Factory</c>. 만들지 못했으면 nil.</returns>
    class function D2DFactory: ID2D1Factory;

    /// <summary>프로세스 공용 DirectWrite 팩토리를 돌려줍니다.</summary>
    /// <returns>공용 <c>IDWriteFactory</c>. 만들지 못했으면 nil.</returns>
    /// <remarks>
    ///   캔버스를 거치지 않고 텍스트 서식·레이아웃을 직접 만들어야 하는 곳이 씁니다.
    ///   주의: <b>팩토리를 따로 만들지 마십시오</b> — 이 캔버스가 그리는 글자와 같은 팩토리를 써야
    ///   글꼴 컬렉션을 한 번만 적재하고, 잰 값과 그린 값이 갈리지 않습니다.
    ///   주의: <b>해제하지 마십시오</b> — 프로세스가 끝날 때 이 유닛이 놓습니다.
    /// </remarks>
    class function DWriteFactory: IDWriteFactory;

    /// <summary>
    ///   오프스크린 렌더타깃으로 전환합니다. 이후의 모든 그리기는 화면이 아니라 크기
    ///   AWidth×AHeight 의 투명 비트맵으로 갑니다. EndOffscreen 으로 반드시 닫아야 합니다.
    ///   중첩 호출은 허용하지 않습니다(False 반환).
    /// </summary>
    /// <returns>전환 성공 여부. False 면 EndOffscreen 을 호출하면 안 됩니다.</returns>
    function  BeginOffscreen(AWidth, AHeight: Integer): Boolean;
    /// <summary>오프스크린을 닫고 그려진 비트맵을 반환합니다. 실패 시 nil.</summary>
    function  EndOffscreen: ID2D1Bitmap;
    /// <summary>
    ///   BeginOffscreen/EndOffscreen 을 감싸는 편의 래퍼. ADrawProc 이 예외를 던져도
    ///   렌더타깃 스택은 복구되지만, 그 예외 자체는 삼키지 않고 그대로 이 메서드
    ///   호출자에게 다시 전파됩니다(finally 로 스택만 복구, except 로 감추지 않음).
    /// </summary>
    /// <param name="ADrawProc">오프스크린에 그릴 코드. 인자로 이 캔버스가 전달됩니다.</param>
    /// <returns>그려진 비트맵. 실패 시 nil.</returns>
    /// <exception cref="Exception">ADrawProc 이 던진 예외가 그대로 전파됩니다.</exception>
    function  SnapshotToBitmap(AWidth, AHeight: Integer; const ADrawProc: TProc<TD2DCanvas>): ID2D1Bitmap;
    /// <summary>
    ///   D2D 비트맵의 픽셀을 CPU 메모리로 읽어옵니다(BGRA premultiplied, stride = AWidth*4).
    ///   ID2D1DeviceContext 를 얻지 못하면 False.
    ///   주의: <c>ID2D1Bitmap1.Map</c> 은 BeginDraw/EndDraw 사이(그리기 도중)에는 유효하지
    ///   않습니다 — 호출자는 EndDraw(또는 EndOffscreen) 이후에만 읽어와야 합니다.
    /// </summary>
    function  BitmapToBuffer(ABitmap: ID2D1Bitmap; out ABuffer: TArray<Cardinal>; out AWidth, AHeight: Integer): Boolean;

    /// <summary>도형 안티에일리어싱 모드. aaAliased 는 1px 격자선·축선을 선명하게 만든다.</summary>
    property AntialiasMode: TAntialias read FAntialiasMode write SetAntialiasMode;
    /// <summary>
    ///   텍스트 안티에일리어싱 모드. 투명 배경(오프스크린)에 텍스트를 그릴 때는 taGrayscale 을
    ///   써야 한다 — ClearType 은 투명 배경에서 색 테두리를 남긴다.
    ///   BeginOffscreen 은 이 값을 자동으로 taGrayscale 로 바꾸고 EndOffscreen 에서 복구한다.
    /// </summary>
    property TextAntialiasMode: TTextAntialias read FTextAntialiasMode write SetTextAntialiasMode;
    /// <summary>흐림 비트맵(그림자·글자의 빛)을 지금까지 구운 횟수. 그대로면 캐시에서 나온 것이다.</summary>
    property BlurBakes: Cardinal read FBlurBakes;
    /// <summary>기억해 둔 흐림 비트맵의 수(최대 <c>TBlurCache.MAX_COUNT</c>).</summary>
    property BlurCacheCount: Integer read GetBlurCacheCount;
    /// <summary>기억해 둔 흐림 비트맵의 크기(최대 <c>TBlurCache.MAX_BYTES</c>, 한 장이 넘으면 그 한 장).</summary>
    property BlurCacheBytes: Int64 read GetBlurCacheBytes;
    /// <summary>지금 그리기가 향하는 렌더타깃(화면 또는 오프스크린).</summary>
    property CurrentTarget: ID2D1RenderTarget read GetCurrentTarget;
    /// <summary>이 캔버스의 주 렌더타깃(화면·창·비트맵·인쇄 표면). 아직 없으면 <c>nil</c>.</summary>
    /// <remarks>
    ///   주의: <c>ID2D1DCRenderTarget</c>(DC 캔버스 전용)이 아니다 — 창 렌더타깃(<c>TD2DHwndCanvas</c>)·
    ///   비트맵 캔버스에서도 <c>nil</c> 이 아니다.
    ///   오프스크린이 열려 있어도 이 값은 주 표면이다(지금 그리는 곳은 <see cref="CurrentTarget"/>).
    /// </remarks>
    property RenderTarget: ID2D1RenderTarget read GetRenderTarget;
  end;

  /// <summary>
  ///   DirectWrite 리치 텍스트 레이아웃 래퍼 — 런(문자 범위)별 폰트·크기·굵기·밑줄·색,
  ///   자간·행간·정렬(양끝 포함)·RTL, 줄 단위 메트릭과 히트테스트를 제공합니다.
  ///   TD2DCanvas.DrawText 계열보다 세밀한 제어가 필요한 자리(리포트 엔진 텍스트 등)용.
  /// </summary>
  /// <remarks>
  ///   <para>측정(Size/LineMetrics/HitTest…)은 캔버스 없이 가능합니다(전역 DWrite 팩토리).
  ///   그리기는 DrawTo 로 — 런 색은 그 시점에 대상 캔버스의 브러시로 적용됩니다.</para>
  ///   <para>주의: TD2DCanvas.SetFont 의 볼드는 UI 타입 램프에 맞춰 SemiBold(600)지만,
  ///   이 클래스의 AWeight 는 <b>그대로</b> 쓴다(보통 700) — 문서 렌더링은 진짜 Bold 가 맞다.</para>
  ///   <para>좌표·크기는 96DPI 논리 px, 폰트 크기는 pt(내부에서 ×96/72).</para>
  /// </remarks>
  TD2DTextLayout = class
  private type
    TColorRun = record
      Start: Integer;
      Length: Integer;
      Color: TColorArgb;
    end;
  private
    FColorRuns: TArray<TColorRun>;
    FLayout: IDWriteTextLayout;
    FText: string;
    { 비 D2D 캔버스 폴백이 SetFont 에 다시 넘길 값 — 레이아웃은 IDWrite 안에만 있다. }
    FFamily: string;
    FSizePt: Single;
    FBold: Boolean;
    FItalic: Boolean;
    function  GetIsValid: Boolean;
    function  Range(AStart, ALength: Integer): TDwriteTextRange;
  public
    /// <summary>텍스트와 기본 서식으로 레이아웃을 만듭니다. 폭·높이는 무제한으로
    /// 시작하므로 줄바꿈이 필요하면 SetMaxSize + SetWordWrap 을 이어서 호출합니다.</summary>
    /// <param name="AWeight">DWrite 폰트 굵기(100~950). 400=Normal, 700=Bold.</param>
    constructor Create(const AText, AFamily: string; ASizePt: Single;
      AWeight: Integer = 400; AItalic: Boolean = False; const ALocale: string = 'ko-KR');
    /// <summary>레이아웃을 캔버스에 그립니다. 런 색(SetRunColor)은 이 시점에 적용됩니다.</summary>
    procedure DrawTo(ACanvas: TD2DCanvas; AX, AY: Single; const AColor: TColorArgb); overload;
    /// <summary>
    ///   백엔드 중립 판 — <b>어느 캔버스에나</b> 그립니다(PDF·SVG 포함).
    /// </summary>
    /// <remarks>
    ///   <para>D2D 캔버스면 위 오버로드로 곧장 넘어가 <b>손실이 없습니다</b>.</para>
    ///
    ///   <para>주의: 그 밖의 캔버스에는 <b>줄 단위로 풀어</b> 그립니다 — 줄의 시작 좌표는
    ///   <see cref="HitTestPosition"/> 에서 받으므로 <b>줄바꿈·가로 정렬은 그대로</b>
    ///   유지됩니다. 다만 <b>런 서식은 잃습니다</b>(범위 색·굵기·밑줄·취소선) — 그것은
    ///   IDWrite 레이아웃 안에만 있고 계약에는 「글자를 그린다」밖에 없습니다.
    ///   HTML 태그가 섞인 메모를 이 경로로 내보내면 서식 없이 글자만 나옵니다.</para>
    /// </remarks>
    procedure DrawTo(ACanvas: TCanvasBase; AX, AY: Single; const AColor: TColorArgb); overload;
    /// <summary>점 → 문자 위치(0-based). AInside=글자 위 여부, ATrailing=뒤쪽 절반 여부.</summary>
    function  HitTestPoint(AX, AY: Single; out AInside, ATrailing: Boolean): Integer;
    /// <summary>문자 위치 → 좌표. 반환값은 그 줄의 높이(px).</summary>
    function  HitTestPosition(AIndex: Integer; ATrailing: Boolean; out APos: TPointF): Single;
    /// <summary>줄 단위 메트릭 — 리포트 페이지 분할이 이것으로 "몇 줄까지 들어가는지"를 계산한다.</summary>
    function  LineMetrics: TArray<TTextLineMetrics>;
    /// <summary>문자 범위가 차지하는 사각형들(줄바꿈되면 줄마다 하나).</summary>
    function  RangeRects(AStart, ALength: Integer): TArray<TRectF>;
    /// <summary>가로 정렬. tlaJustify 는 양끝 정렬.</summary>
    procedure SetAlignment(AAlign: TLayoutAlign);
    /// <summary>자간(px). 전체 텍스트에 적용. 앞/뒤 여백을 각각 지정.</summary>
    procedure SetCharacterSpacing(ALeading, ATrailing: Single);
    /// <summary>행간을 고정값으로. (0,0)이면 폰트 기본 행간으로 되돌린다.</summary>
    procedure SetLineSpacing(AHeight, ABaseline: Single);
    /// <summary>레이아웃 박스 크기(px). 줄바꿈·정렬·말줄임의 기준.</summary>
    procedure SetMaxSize(AWidth, AHeight: Single);
    /// <summary>세로(문단) 정렬.</summary>
    procedure SetParaAlignment(AAlign: TParaAlign);
    /// <summary>RTL(오른쪽→왼쪽) 읽기 방향.</summary>
    procedure SetRTL(AValue: Boolean);
    /// <summary>범위 색 지정. 실제 적용은 DrawTo 시점(브러시가 캔버스 소유라서).</summary>
    procedure SetRunColor(AStart, ALength: Integer; const AColor: TColorArgb);
    /// <summary>범위 폰트 교체(HTML 태그의 굵게/기울임/크기 런).</summary>
    procedure SetRunFont(AStart, ALength: Integer; const AFamily: string;
      ASizePt: Single; AWeight: Integer; AItalic: Boolean);
    /// <summary>범위 취소선.</summary>
    procedure SetRunStrikeout(AStart, ALength: Integer; AValue: Boolean);
    /// <summary>범위 밑줄.</summary>
    procedure SetRunUnderline(AStart, ALength: Integer; AValue: Boolean);
    /// <summary>워드랩 켜기/끄기(기본 꺼짐 — 무제한 폭으로 시작하므로).</summary>
    procedure SetWordWrap(AWrap: Boolean);
    /// <summary>배치 결과 크기(px). 폭은 실제 잉크 폭, 높이는 전체 줄 높이 합.</summary>
    function  Size: TSizeF;
    /// <summary>레이아웃 생성 성공 여부. False 면 모든 호출이 무해한 no-op.</summary>
    property IsValid: Boolean read GetIsValid;
    /// <summary>이 객체가 사용하는 DirectWrite 레이아웃 인터페이스. 레이아웃 생성에 실패하면 nil.</summary>
    property Native: IDWriteTextLayout read FLayout;
    /// <summary>레이아웃 생성자에 전달한 원본 문자열.</summary>
    property Text: string read FText;
  end;

/// <summary>
///   TFont 폰트로 텍스트의 D2D 픽셀 너비를 측정합니다.
///   BeginDraw 없이 호출 가능 — TCustomControl 상속 외 (TCustomWinForm 등) 에서도
///   layout 측정 용도로 사용. 내부적으로 thread-local TD2DCanvas 사용.
/// </summary>
/// <param name="AFont">잴 폰트.</param>
/// <param name="AText">잴 문자열.</param>
/// <param name="AForceBold">
///   True 면 <paramref name="AFont"/> 에 굵게가 없어도 <b>굵은 폭</b>으로 잽니다.
///   주의: 한 폰트로 그리되 <b>일부 항목만</b> 굵게 그리는 목록(메뉴의 기본 항목 등)이
///   자리를 미리 잡아 두는 용도다 — 안 재면 굵어진 만큼 오른쪽이 잘린다.
/// </param>
/// <remarks>
///   <b>글꼴의 배율</b>(<c>AFont.PixelsPerInch</c> — 컨트롤의 Font 면 그 컨트롤의 배율)로 잽니다. 배율을 따로 알면
///   <c>APPI</c> 를 받는 오버로드로 <b>그리는 쪽과 같은 배율</b>을 주십시오.
/// </remarks>
function D2DMeasureTextWidth(AFont: TFont; const AText: string; AForceBold: Boolean = False): Integer; overload;

/// <summary>가속키 표시(<c>&amp;</c>)를 뺀, 그려지는 글자. <c>&amp;&amp;</c> 는 <c>&amp;</c> 하나가 됩니다.</summary>
/// <param name="AUnderlinePos">밑줄 칠 글자의 자리(0부터). 없으면 -1.</param>
function StripAccelerator(const AText: string; out AUnderlinePos: Integer): string;

/// <summary>TFont 폰트로 텍스트의 D2D 픽셀 너비를 지정한 배율에서 측정합니다.</summary>
/// <param name="AFont">잴 폰트.</param>
/// <param name="AText">잴 문자열.</param>
/// <param name="APPI">잴 배율. 그리는 캔버스의 PPI(보통 <c>CurrentPPI</c>)와 같아야 합니다.</param>
/// <param name="AForceBold">True 면 굵은 폭으로 잽니다.</param>
/// <returns>디바이스 픽셀 너비. 글자나 폰트가 없으면 0.</returns>
/// <remarks>
///   주의: 배율이 다른 모니터가 섞이면 주 모니터 배율로 잰 폭은 그린 글자보다 좁다 — 메뉴 캡션이
///   단축키 캡을 덮는다.
/// </remarks>
function D2DMeasureTextWidth(AFont: TFont; const AText: string; APPI: Integer;
  AForceBold: Boolean = False): Integer; overload;


/// <summary>글자를 <b>재기만</b> 하는 공용 캔버스를 잠그고 돌려줍니다.</summary>
/// <param name="APPI">잴 배율. 그리는 쪽과 <b>같은 값</b>을 주십시오 — 갈리면 상자가
///   글자보다 작게 잡혀 글자가 잘립니다.</param>
/// <returns>공용 캔버스. <b>해제하지 마십시오.</b></returns>
/// <remarks>
///   주의: <b>재기만 할 거면 캔버스를 새로 만들지 말고 이것을 빌리십시오.</b> 공용 캔버스는 글꼴
///   서식과 글자 폭 캐시를 들고 있어 같은 글꼴로 거듭 잴 때 빠르고, 할당도 없습니다.
///   <para>주의: 팩토리는 프로세스 끝까지 들고 있으므로 캔버스를 새로 만들어도 0.05ms 이고,
///   프로세스의 첫 생성만 약 100ms 듭니다.</para>
///   주의: <b>반드시 <c>try..finally</c> 로 <see cref="MeasureEnd"/> 와 짝지으십시오.</b>
///   주의: 잠금 안에서 <b>남의 측정 API</b>(<c>RichTextSize</c> 등)를 부르면 글꼴 상태가
///   바뀔 수 있습니다 — 잰 값을 먼저 지역변수에 담으십시오.
/// </remarks>
function MeasureBegin(APPI: Integer): TD2DCanvas;

/// <summary><see cref="MeasureBegin"/> 의 잠금을 놓습니다.</summary>
procedure MeasureEnd;

var
  /// <summary>
  ///   캡션의 액셀러레이터(<c>&amp;</c> 다음 글자) 밑줄을 그릴지 여부.
  /// </summary>
  /// <remarks>
  ///   <para>주의: Windows 관례 — <b>Alt 를 누르기 전에는 밑줄을 숨긴다</b>(keyboard cues).
  ///   시작값은 <c>SPI_GETKEYBOARDCUES</c> 로 시스템 설정을 따르고, 그 뒤에는 폼이
  ///   <c>WM_UPDATEUISTATE</c> 를 받아 갱신한다(<c>Vcl.Forms</c>).</para>
  ///
  ///   <para>이 값이 바뀌면 텍스트 레이아웃 캐시 키도 함께 바뀌도록
  ///   <c>DrawText</c>/<c>DrawTextRect</c> 가 밑줄 위치를 -1 로 낮춘다.</para>
  /// </remarks>
  ShowAccelerators: Boolean = False;

/// <summary>
///   시스템 설정(<c>SPI_GETKEYBOARDCUES</c>)에서 액셀러레이터 표시 여부의 시작값을 읽는다.
/// </summary>
/// <remarks>'항상 밑줄 표시' 를 켜 둔 환경에서는 처음부터 True 가 된다.</remarks>
procedure InitAcceleratorCues;

/// <summary>
///   PNG·JPG·BMP·GIF·TIFF 바이트를 <b>디바이스 독립</b> ARGB 픽셀 버퍼로 디코드합니다(WIC).
/// </summary>
/// <remarks>
///   <para>주의: <c>CreateBitmapFromBytes</c> 와 나누는 지점 — 그쪽은 <c>ID2D1Bitmap</c> 을 돌려주는데
///   그 비트맵은 <b>렌더타깃 소유</b>라 디바이스 로스나 오프스크린 전환에서 무효가 된다. 반면
///   이 함수가 주는 픽셀 버퍼는 아무에게도 묶이지 않아 <b>그대로 캐시해 둘 수 있다</b> — 매 프레임
///   <see cref="TD2DCanvas.CreateBitmapFromBuffer"/> 로 올려 그리면 된다(SVG 아이콘이 쓰는
///   방식과 같다). 디코드는 비싸고 비트맵 생성은 싸다.</para>
///   <para>버퍼는 32bpp PBGRA(프리멀티플라이드), 행 패딩 없이 <c>AWidth * AHeight</c> 개다.</para>
/// </remarks>
/// <param name="ABytes">이미지 파일 바이트.</param>
/// <param name="AWidth">디코드된 폭(px).</param>
/// <param name="AHeight">디코드된 높이(px).</param>
/// <param name="ABuffer">ARGB 픽셀. 실패하면 비어 있습니다.</param>
/// <returns>디코드에 성공하면 True.</returns>
function DecodeImageToBuffer(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out ABuffer: TArray<Cardinal>): Boolean;

/// <summary>
///   윈도 아이콘 핸들을 32bpp PBGRA 픽셀 버퍼로 풉니다.
/// </summary>
/// <remarks>
///   <para><see cref="DecodeImageToBuffer"/> 의 아이콘 판입니다 — 결과 버퍼는 아무에게도
///   묶이지 않으므로 <c>TCanvasBase.CreateImage(..., scpfPBgra32)</c> 로 어느 캔버스에나
///   올릴 수 있습니다. <c>ID2D1Bitmap</c> 을 돌려주는
///   <see cref="TD2DCanvas.CreateBitmapFromHIcon"/> 은 <b>D2D 면에만</b> 쓸 수 있어
///   PDF·SVG 로 내보낼 때 그 그림이 통째로 빠집니다.</para>
///   <para>주의: WIC 가 아이콘의 AND 마스크를 알파로 풀어 줍니다. 키 색(자홍 등)을 가정해
///   픽셀을 훑는 옛 방식은 아이콘에 그 색이 실제로 쓰이면 그 자리를 뚫었습니다.</para>
/// </remarks>
/// <param name="AIcon">아이콘 핸들. 0 이면 False.</param>
/// <param name="AWidth">아이콘 폭(px).</param>
/// <param name="AHeight">아이콘 높이(px).</param>
/// <param name="ABuffer">PBGRA 픽셀. 실패하면 비어 있습니다.</param>
/// <returns>디코드에 성공하면 True.</returns>
function DecodeIconToBuffer(AIcon: HICON; out AWidth, AHeight: Integer;
  out ABuffer: TArray<Cardinal>): Boolean;

/// <summary>
///   32bpp 픽셀 버퍼를 <b>PNG 바이트</b>로 굽습니다 — <see cref="DecodeImageToBuffer"/> 의 반대편.
/// </summary>
/// <remarks>
///   <para>주의: <b><c>Vcl.Imaging.pngimage</c> 대신 쓴다</b>. <c>TPngImage</c> 는
///   순수 파스칼 zlib 로 굽는 옛 코드라 느리고, <c>TBitmap</c> 을 거치므로 <b>알파가 사라진다</b>
///   (<c>TBitmap.Assign</c> 이 32bpp 를 24bpp 로 떨어뜨리는 경로가 있다). WIC 는 OS 가 들고 있는
///   코덱이라 더 빠르고 알파를 그대로 싣는다.</para>
///   <para>버퍼는 <c>AWidth * AHeight</c> 개의 32bpp 픽셀이어야 합니다. 행 패딩은 없습니다.</para>
///   <para>주의: <c>APremultiplied</c> — 알파가 <b>색에 이미 곱해져</b> 있으면 True(D2D·WIC 의
///   <c>PBGRA</c> 가 그렇습니다). GDI 의 <c>TBitmap</c> 픽셀처럼 곱해지지 않은 값이면 False 로
///   주십시오. 틀리면 반투명한 자리가 <b>어둡거나 허옇게</b> 나옵니다.</para>
/// </remarks>
/// <param name="ABuffer">BGRA 픽셀. 비어 있으면 빈 결과.</param>
/// <param name="AWidth">폭(px).</param>
/// <param name="AHeight">높이(px).</param>
/// <param name="APremultiplied">알파가 색에 이미 곱해져 있는가.</param>
/// <returns>PNG 파일 바이트. 실패하면 빈 배열.</returns>
function EncodeBufferToPng(const ABuffer: TArray<Cardinal>; AWidth, AHeight: Integer;
  APremultiplied: Boolean = False): TBytes;

/// <summary>
///   이미지 소스 문자열을 바이트로 풉니다. <c>data:</c> URI(RFC 2397)와 로컬 파일 경로를 받습니다.
/// </summary>
/// <remarks>
///   <para>받는 형태 — <c>data:image/png;base64,iVBORw0...</c> · <c>data:,&lt;원문&gt;</c> ·
///   <c>C:\path\logo.png</c>. 그 밖(http 등)은 <b>False</b> 를 돌려준다. 컴포넌트가 네트워크를
///   직접 타지 않는다는 규칙 때문이다 — 원격 이미지는 앱이 받아서 <c>data:</c> 로 넘긴다.</para>
/// </remarks>
/// <param name="ASource">이미지 소스 문자열.</param>
/// <param name="ABytes">풀어낸 바이트. 실패하면 비어 있습니다.</param>
/// <returns>바이트를 얻었으면 True.</returns>
function LoadImageSource(const ASource: string; out ABytes: TBytes): Boolean;

resourcestring
  SDirect2DEndDrawFailedFormat = 'D2D EndDraw 실패 hr=%.8x — 이 프레임은 화면에 나가지 않았습니다(이후 같은 경고는 생략)';
  SDirect2DBeginOffscreenNested = 'BeginOffscreen 중첩 호출 — 무시';
  SDirect2DCreateCompatibleRenderTargetFailed = 'CreateCompatibleRenderTarget 실패';
  SDirect2DEndOffscreenEndDrawFailedFormat = 'EndOffscreen: EndDraw 실패 (HRESULT=%.8x)';
  SDirect2DEndOffscreenFailedFormat = 'EndOffscreen 실패: %s: %s';
  SDirect2DBitmapToBufferQIFailed = 'BitmapToBuffer: ID2D1DeviceContext QI 실패';
  SDirect2DBitmapToBufferCreateBitmapFailed = 'BitmapToBuffer: CreateBitmap(CPU_READ) 실패';
  SDirect2DBitmapToBufferCopyFailed = 'BitmapToBuffer: CopyFromBitmap 실패';
  SDirect2DBitmapToBufferMapFailed = 'BitmapToBuffer: Map 실패';
  SDirect2DCreateStrokeStyleFailed = 'CreateStrokeStyle 실패';
  SDirect2DBindDCOffscreenOpenIgnored = 'BindDC: 오프스크린이 열린 채로 호출됨 — 무시';
  SDirect2DBeginDrawOffscreenOpenIgnored = 'BeginDraw: 오프스크린이 열린 채로 호출됨 — 무시';
  SDirect2DEndDrawOffscreenOpenIgnored = 'EndDraw: 오프스크린이 열린 채로 호출됨 — 무시';
  SDirect2DEndDrawUnreleasedTransformFormat = 'EndDraw: 미해제 변환 %d 개 — 되감는다';
  SDirect2DMakeStopCollectionTooFewStops = 'MakeStopCollection: 그라데이션 스톱이 2개 미만 — 생성 불가';
  SDirect2DCreateGradientStopCollectionFailed = 'CreateGradientStopCollection 실패';
  SDirect2DCreateLinearGradientBrushFailed = 'CreateLinearGradientBrush 실패';
  SDirect2DCreateRadialGradientBrushFailed = 'CreateRadialGradientBrush 실패';
  SDirect2DNoDWriteFactoryFontMetricsZero = 'DirectWrite 팩토리 없음 — 폰트 메트릭 0 반환';
  SDirect2DSystemFontCollectionFailedFontMetricsZero = '시스템 폰트 컬렉션 조회 실패 — 폰트 메트릭 0 반환';
  SDirect2DFontFamilyNotFoundFallbackFormat = '폰트 패밀리 없음: %s — 폴백';
  SDirect2DFontFamilyLookupFailedFormat = '폰트 패밀리 조회 실패(인덱스 %d) — 폰트 메트릭 0 반환';
  SDirect2DNoMatchingFontFormat = '일치하는 폰트 없음: %s(Bold=%s, Italic=%s) — 폰트 메트릭 0 반환';
  SDirect2DCreateFontFaceFailedFormat = '폰트 페이스 생성 실패: %s — 폰트 메트릭 0 반환';
  SDirect2DCreateTextFormatFailedForHitTest = '텍스트 포맷 생성 실패 — 히트테스트 레이아웃 생성 불가';
  SDirect2DCreateTextLayoutFailedFormat = 'CreateTextLayout 실패(폭=%d) — 히트테스트 불가';
  SDirect2DHitTestPointFailedFormat = 'HitTestPoint 실패(%d, %d) — -1 반환';
  SDirect2DHitTestTextPositionFailedFormat = 'HitTestTextPosition 실패(인덱스 %d) — 0 반환';
  SDirect2DHitTestTextRangeProbeFailedFormat = 'HitTestTextRange 프로브 실패: HRESULT=$%x';
  SDirect2DHitTestTextRangeFailedFormat = 'HitTestTextRange 실패: HRESULT=$%x';
  SDirect2DCreateRoundedRectGeometryFailedFallback = 'CreateRoundedRectangleGeometry 실패 — 축정렬 클립으로 대체';
  SDirect2DCreateLayerFailedSkip = 'CreateLayer 실패 — 레이어를 건너뛴다';
  SDirect2DOpenImageFileFailedFormat = '이미지 파일 열기 실패: %s (%s: %s)';
  SDirect2DStreamSeekFailedFormat = '스트림 탐색 실패: %s: %s';
  SDirect2DResourceNotFoundFormat = '리소스 없음: %s (%s: %s)';
  SDirect2DFillRectBitmapCreateBrushFailed = 'FillRectBitmap: CreateBitmapBrush 실패';
  SDirect2DFillRectBitmapTiledCreateBrushFailed = 'FillRectBitmapTiled: CreateBitmapBrush 실패';
  SDirect2DBuildShadowBitmapEndDrawFailedFormat = 'BuildShadowBitmap: EndDraw 실패 (HRESULT=%.8x)';
  SDirect2DShadowBitmapBakeFailedFormat = '그림자 비트맵을 굽지 못했다(%s) — 다중 패스로 근사한다';
  SDirect2DTextLayoutCreateFormatFailedFormat = 'TD2DTextLayout: 텍스트 포맷 생성 실패(%s %.1fpt)';
  SDirect2DTextLayoutCreateLayoutFailed = 'TD2DTextLayout: 레이아웃 생성 실패';

var
  /// <summary>각진 모서리(flat). True 면 둥근 사각형을 그냥 사각형으로 그린다 — 반경이 짧은 변의 절반에 이르는
  ///   원·알약 모양(라디오, 스위치, 배지)은 그대로. 앱의 스타일(--sc-radius-md: 0)이 켠다.</summary>
  GD2DSquareCorners: Boolean = False;

/// <summary>
///   한 줄 글자를 높이 <paramref name="AHeight"/> 의 세로 가운데에 놓았을 때(DrawTextRect 처럼) 그 기준선의
///   위치(위에서 px). 플랫폼 디자이너가 글자 줄을 맞출 때 쓴다(TControl.TextBaseline). 재기 전용 캔버스로 재므로
///   핸들이 없어도 된다. 재지 못하면 -1.
/// </summary>
function CenteredTextBaseline(const AFontName: string; AFontSize: Integer; ABold, AItalic: Boolean;
  APPI, AHeight: Integer): Single;


{ ---- SCD2DBitmap ---- }


resourcestring
  SBitmapCanvasSizeInvalid = '비트맵 캔버스 크기가 잘못됐습니다 (%d×%d)';
  SWicFactoryCreateFailed = 'WIC 팩토리 생성 실패 — 비트맵 캔버스를 만들 수 없습니다';
  SWicBitmapCreateFailed = 'WIC 비트맵 생성 실패 (%d×%d)';
  SPngSaveFailedNoWicBitmap = 'PNG 저장 실패 — WIC 비트맵이 없습니다';
  SPngStreamCreateFailed = 'PNG 스트림 생성 실패: %s';
  SPngEncoderCreateFailed = 'PNG 인코더 생성 실패';
  SPngFrameCreateFailed = 'PNG 프레임 생성 실패';
  SPngWriteFailed = 'PNG 쓰기 실패: %s';
  SPngSaveFailedReplaceStep = 'PNG 저장 실패(교체 단계): %s';
  SPngEncodeFailed = 'PNG 인코딩 실패 (%d×%d)';
  SPngStreamNil = 'PNG 인코딩 실패 — 대상 스트림이 nil 입니다';
  SD2DBitmapCreateWicRenderTargetFailed = 'WIC 렌더타깃 생성 실패 — 이후 그리기는 무시된다';

type
  /// <summary>비트맵 캔버스 생성·저장 실패.</summary>
  ED2DBitmapError = class(Exception);

  /// <summary>
  ///   WIC 비트맵 렌더타깃 위의 <c>TD2DCanvas</c>. <b>그리기 API 는 하나도 재정의하지 않는다</b> —
  ///   부모의 90여 개 메서드가 모두 <c>FTarget</c> 만 보므로, 표면을 바꾸는 것만으로 전부
  ///   그대로 동작한다(<c>CreateTargetResources</c> 재정의가 전부).
  ///
  ///   <para>사용: <c>BeginDraw</c> → 그리기 → <c>EndDraw</c> → <c>SaveToPng</c>/<c>SnapshotPixel</c>.
  ///   DC 바인딩이 필요 없다.</para>
  ///
  ///   <para>워커 스레드에서도 만들고 그릴 수 있다: Direct2D 팩토리는 다중 스레드용이고, COM 은 부르는 쪽이
  ///   초기화하지 않아도 된다(<see cref="TWic.Factory"/>). 캔버스 하나는 한 번에 한 스레드만 쓴다.</para>
  /// </summary>
  TD2DBitmapCanvas = class(TD2DCanvas)
  strict private
    class function WicFactory: IWICImagingFactory;
  private
    FBitmapHeight: Integer;
    FBitmapWidth: Integer;
    FDpi: Single;
    FWicBitmap: IWICBitmap;
  private
    /// <summary>
    ///   PNG 인코딩 공통부 — <c>SaveToPng</c>(파일)·<c>SaveToPngStream</c>·<c>ToPngBytes</c> 가
    ///   모두 이 경로를 쓴다. 두 벌로 나뉘면 한쪽만 고쳐져 "파일과 메모리 결과가 다르다"가 된다.
    /// </summary>
    /// <param name="AStream">인코딩 결과를 받을 COM 스트림.</param>
    /// <exception cref="ED2DBitmapError">인코더·프레임 생성이나 쓰기에 실패한 경우.</exception>
    procedure EncodePngTo(const AStream: IStream);
  protected
    /// <summary>DC 렌더타깃 대신 WIC 비트맵 렌더타깃을 만들어 연결한다.</summary>
    procedure CreateTargetResources; override;
  public
    /// <summary>고정 크기 오프스크린 표면을 만든다.</summary>
    /// <param name="AWidth">표면 폭(디바이스 픽셀). 1 미만이면 예외.</param>
    /// <param name="AHeight">표면 높이(디바이스 픽셀). 1 미만이면 예외.</param>
    /// <param name="ADpi">렌더타깃 DPI(기본 96). 96 보다 크면 그리기 좌표가 DIP(96 기준 논리)로
    ///   해석되어 전체가 <c>ADpi/96</c> 배로 확대 렌더된다 — 파이프라인은 논리 좌표 그대로 두고
    ///   타깃만 키우는 High-DPI 방식이라 텍스트도 선명하다.</param>
    /// <exception cref="ED2DBitmapError">크기가 잘못됐거나 WIC 비트맵을 만들지 못한 경우.</exception>
    constructor Create(AWidth, AHeight: Integer; ADpi: Single = 96); reintroduce;

    /// <summary>표면이 이미 바인딩된 상태이므로 곧바로 프레임을 연다(DC 바인딩 불필요).</summary>
    function  BeginDraw: Boolean; override;

    /// <summary><c>EndDraw</c> 이후 호출 — (AX, AY) 픽셀의 ARGB 색. 범위를 벗어나면 투명(0).</summary>
    /// <param name="AX">픽셀 X(0-based).</param>
    /// <param name="AY">픽셀 Y(0-based).</param>
    /// <returns>해당 픽셀의 <c>$AARRGGBB</c> 색.</returns>
    function  SnapshotPixel(AX, AY: Integer): Cardinal;
    /// <summary><c>EndDraw</c> 이후 호출 — 현재 표면을 PNG 파일로 저장한다.
    ///   임시 파일에 인코딩한 뒤 교체하는 원자적 저장이라, 도중에 실패해도 기존 파일이
    ///   잘린 채 남지 않는다.</summary>
    /// <param name="APath">저장할 PNG 경로.</param>
    /// <exception cref="ED2DBitmapError">인코더 생성·쓰기·교체 중 실패한 경우.</exception>
    procedure SaveToPng(const APath: string);
    /// <summary>
    ///   <c>EndDraw</c> 이후 호출 — 현재 표면을 PNG 으로 인코딩해 스트림에 씁니다.
    ///   파일을 거치지 않는 경로(HTTP 응답·base64 직렬화·메모리 캐시)용입니다.
    /// </summary>
    /// <param name="AStream">결과를 받을 스트림. 현재 위치부터 씁니다.</param>
    /// <exception cref="ED2DBitmapError">스트림이 nil 이거나 인코딩에 실패한 경우.</exception>
    procedure SaveToPngStream(AStream: TStream);
    /// <summary>
    ///   <c>EndDraw</c> 이후 호출 — 현재 표면을 PNG 바이트로 인코딩해 돌려줍니다.
    ///   <b>알파 채널이 보존</b>됩니다(32bpp BGRA) — GDI <c>TBitmap</c> 을 경유하면
    ///   <c>pf24bit</c> 로 내려 투명이 사라집니다.
    /// </summary>
    /// <returns>PNG 파일 바이트열.</returns>
    /// <exception cref="ED2DBitmapError">인코딩에 실패한 경우.</exception>
    function  ToPngBytes: TBytes;
    /// <summary><c>EndDraw</c> 이후 호출 — 현재 표면 픽셀을 GDI DC 의 (0,0) 으로 blit 한다.</summary>
    /// <param name="ADC">대상 DC. 0 이면 아무 것도 하지 않는다.</param>
    procedure BlitToDC(ADC: HDC); overload;
    /// <summary>지정 위치(AX,AY)에 블릿합니다 — 여러 페이지를 한 DC 에 배치할 때
    /// SetViewportOrgEx 우회 없이 쓴다.</summary>
    procedure BlitToDC(ADC: HDC; AX, AY: Integer); overload;
    /// <summary>
    ///   <c>EndDraw</c> 이후 호출 — 표면 픽셀을 호출자가 준 메모리로 그대로 복사한다.
    /// </summary>
    /// <param name="ADest">받을 메모리. <c>AStride * BitmapHeight</c> 바이트 이상이어야 한다.</param>
    /// <param name="AStride">대상의 한 행 바이트 수. <c>BitmapWidth * 4</c> 이상.</param>
    /// <returns>복사했으면 <c>True</c>.</returns>
    /// <remarks>
    ///   <para>주의: <b>32bpp premultiplied BGRA</b>(<c>GUID_WICPixelFormat32bppPBGRA</c>) 그대로다 —
    ///   <c>UpdateLayeredWindow</c> 의 <c>AC_SRC_ALPHA</c> 가 요구하는 바로 그 형식이라
    ///   중간 변환 없이 DIB 에 바로 받을 수 있다(<c>TGhostWindow</c> 가 그렇게 쓴다).</para>
    ///
    ///   <para>주의: <see cref="BlitToDC"/> 와 달리 <b>알파를 버리지 않는다</b>. GDI DC 로 blit 하면
    ///   알파가 무시되므로, 반투명이 필요한 경로는 이쪽으로 받아 직접 다뤄야 한다.</para>
    /// </remarks>
    function  CopyPixelsTo(ADest: PByte; AStride: Integer): Boolean;

    /// <summary>렌더타깃 DPI(생성 시 지정, 기본 96). 논리(DIP)→픽셀 배율 = <c>Dpi/96</c>.</summary>
    property Dpi: Single read FDpi;
    /// <summary>표면 높이(디바이스 픽셀).</summary>
    property BitmapHeight: Integer read FBitmapHeight;
    /// <summary>표면 폭(디바이스 픽셀).</summary>
    property BitmapWidth: Integer read FBitmapWidth;
  end;


{ ---- SCD2DHwnd ---- }


type
  /// <summary>
  ///   HWND 렌더타깃 위의 <c>TD2DCanvas</c>. 그리기 API 는 하나도 재정의하지 않는다 —
  ///   <c>TD2DBitmapCanvas</c> 와 같이 표면(<c>CreateTargetResources</c>)만 바꾼다.
  /// </summary>
  /// <remarks>
  ///   사용: <c>BeginDraw</c>(무인자) → 그리기 → <c>EndDraw</c>. 크기는 <c>BeginDraw</c> 가
  ///   창의 클라이언트 크기에 맞춘다. 주의: 창 핸들이 바뀌면(<c>RecreateWnd</c>) 이 캔버스를 버려야
  ///   한다 — 옛 핸들에 묶여 있다.
  /// </remarks>
  TD2DHwndCanvas = class(TD2DCanvas)
  private
    FHwndTarget: ID2D1HwndRenderTarget;
    { 표면의 지금 크기 — 주의: COM 의 GetPixelSize 는 구조체 반환이라 Win64 호출 규약이 어긋날 수 있어 직접 들고 있다. }
    FPixelSize: TD2D1SizeU;
    FWnd: HWND;
    /// <summary>창의 클라이언트 크기(디바이스 픽셀). 최소 1×1.</summary>
    function  ClientPixelSize: TD2D1SizeU;
  protected
    /// <summary>DC 렌더타깃 대신 이 창의 HWND 렌더타깃을 만들어 연결한다.</summary>
    procedure CreateTargetResources; override;
  public
    /// <summary>창 하나에 묶인 캔버스를 만듭니다.</summary>
    /// <param name="AWnd">그릴 창. 유효해야 합니다.</param>
    constructor Create(AWnd: HWND); reintroduce;

    /// <summary>프레임을 엽니다 — 표면이 창의 현재 크기와 다르면 먼저 맞춥니다(DC 바인딩 없음).</summary>
    function  BeginDraw: Boolean; overload; override;
    /// <summary>DC 를 받는 판 — 그 DC 가 이 창의 것이면 창 렌더타깃으로 그린다.</summary>
    /// <remarks>
    ///   주의: <c>BeginD2DPaint</c> 를 거치지 않고 <c>D2D.BeginDraw(Canvas.Handle, ClientRect)</c> 를 직접
    ///   부르는 컨트롤(그리드·내비·트리)이 있다 — 그 DC 는 자기 창의 것이므로 그대로 창에 그리면 된다.
    ///   다른 표면(비트맵 DC 등)에는 그릴 수 없어 False 를 돌려준다 — 그런 경로는
    ///   <c>TD2DBitmapCanvas</c> 로 그려야 한다.
    /// </remarks>
    function  BeginDraw(ADC: HDC; const ARect: TRect): Boolean; overload; override;

    /// <summary>이 캔버스가 묶인 창.</summary>
    property Wnd: HWND read FWnd;
  end;

resourcestring
  SD2DHwndCreateRenderTargetFailed = 'HWND 렌더타깃 생성 실패 — 이후 그리기는 무시된다';
  SD2DHwndForeignDcIgnored = '창 렌더타깃 캔버스에 다른 표면의 DC 가 왔다 — 그리지 않는다(TD2DBitmapCanvas 를 쓸 것)';

/// <summary>
///   SVG 문서를 AWidth×AHeight 픽셀로 그려 32bpp premultiplied BGRA 버퍼로 돌려준다(행 = AWidth 픽셀, 위에서 아래).
///   문서는 그 크기에 맞춘다(viewBox 를 preserveAspectRatio 대로; viewBox 가 없으면 width·height 를 viewBox 로).
/// </summary>
/// <remarks>
///   Windows 의 Direct2D SVG(ID2D1SvgDocument, Windows 10 1703+)로 그린다 — 외부 DLL 없이 실행 파일만으로 돈다.
///   D2D 가 읽지 않는 것(style 요소의 CSS, symbol, text, xlink: 없는 href 등)은 System.Svg 가 아는 꼴로 바꿔 넘긴다.
///   그래도 그려지지 않는 것(filter 등)의 이름은 <c>SvgNotDrawn</c>(System.Svg)이 알려 준다.
///   메인 스레드 전용(TD2DBitmapCanvas 와 같다).
/// </remarks>
/// <returns>그렸으면 True. 문서를 읽지 못했거나 표면을 만들지 못하면 False.</returns>
function RenderSvgToBuffer(const ASvgUtf8: AnsiString; AWidth, AHeight: Integer; var ABuffer: TArray<Cardinal>): Boolean;

/// <summary>SVG 문서의 고유 크기: 뿌리 요소의 width·height, 없으면 viewBox, 그것도 없으면 24 x 24.</summary>
procedure SvgNaturalSize(const ASvg: string; out AWidth, AHeight: Integer);

/// <summary>
///   단축키 글("Ctrl+S")을 키 캡 하나하나의 이름으로 나눈다 — <see cref="TD2DCanvas.MeasureKbdCap"/> 과
///   <see cref="TD2DCanvas.DrawKbdCap"/> 이 그리는 캡이 이것이다.
/// </summary>
/// <remarks>
///   주의: <b><c>+</c> 는 키 이름이기도 하다</b>(<c>Ctrl++</c>, <c>Num +</c>). 앞에 키가 있고 뒤에 글이 남은 <c>+</c> 만
///   키를 잇는 것으로 본다 — 무조건 <c>+</c> 에서 자르면 <c>Ctrl++</c> 가 [Ctrl][ ][ ] 로 그려진다.
/// </remarks>
function KbdCapKeys(const AShortcut: string): TArray<string>;

/// <summary>GDI·델파이의 글꼴 이름으로 그릴 글꼴을 고른다. 재는 쪽과 그리는 쪽이 함께 쓴다.</summary>
/// <param name="AFamily">글꼴 이름. 한글 이름과 영문 이름 모두.</param>
/// <param name="AWeight">바라는 굵기(400 보통, 700 굵게 …).</param>
/// <remarks>
///   GDI 는 한 이름에 네 벌만 담아 「Arial Black」「나눔고딕 ExtraBold」 같은 이름을 따로 두지만, DirectWrite 에는 「Arial」
///   「NanumGothic」 의 한 굵기로 들어 있어 그 이름으로는 찾지 못한다. 보통 굵기로 달라고 하면 이름에 든 굵기 그대로다. 굵게를 더
///   켜면 둘 가운데 굵은 것이다: ExtraBold(800)는 가늘어지지 않고, Light(300)는 굵어진다.
/// </remarks>
function ChooseFace(const AFamily: string; AWeight: Integer; AItalic: Boolean): TFaceChoice;

/// <summary>그림을 절반 미만으로 줄여 그리는가, 그렇다면 먼저 얼마로 줄일 것인가.</summary>
/// <param name="ADrawnWidth">놓이는 너비(타깃의 단위 — 변환과 DPI 는 여기서 곱한다).</param>
/// <param name="AByHalves">
///   저장해 둘 그림이면 True: 반씩 줄인 단계 가운데 그릴 크기보다 작지 않은 것을 고른다. 그릴 크기가 조금씩 바뀌어도(확대·축소,
///   애니메이션) 같은 단계라 다시 줄이지 않는다. 한 번 그리고 버릴 그림이면 False: 그릴 크기 그대로.
/// </param>
/// <returns>
///   줄일 것이 없으면 False. 주의: <b>명령 목록에 기록하는 중(인쇄·PDF)이면 언제나 False</b> — 종이의 화소는 여기서 알 수 없고,
///   화면 크기로 줄이면 인쇄가 흐려진다.
/// </returns>
/// <remarks>
///   Direct2D 의 선형 보간은 원본의 네 점만 섞는다. 절반 미만으로 줄이면 나머지 점은 버려져 가는 획이 끊긴다.
/// </remarks>
function ReducedSize(const ATarget: ID2D1RenderTarget; AWidth, AHeight: Integer; ADrawnWidth, ADrawnHeight: Single;
  AByHalves: Boolean; out ANewWidth, ANewHeight: Integer): Boolean;


type
  { Text that does not fit the rectangle it was given: cut to an ellipsis on one line, or wrapped higher than the
    rectangle. The rectangle is in the window's client coordinates (the canvas' transform added). ANeeded and
    AAvailable are widths, or heights when AVertical. }
  TTextFitProbe = procedure(const AText: string; const ARect: TRect; ANeeded, AAvailable: Integer; AVertical: Boolean);

var
  { set by the layout check of the design host (lumi form layout); nil otherwise }
  GTextFitProbe: TTextFitProbe = nil;

implementation

{$REGION 'uses'}
uses
  System.UITypes,
  System.Internal.FloatText,
  Vcl.CanvasWalk,
  // Screen.PixelsPerInch — 측정용 캔버스의 기본 배율 (FPC: SC 는 DIP 라 96)
  System.Generics.Defaults,
  // TEqualityComparer — 레이아웃 캐시 키 비교자
  System.Hash,
  // THashBobJenkins — 레이아웃 캐시 키 해시
  System.SyncObjs,
  // TInterlocked — 팩터리 늦은 생성
  System.IOUtils,
  System.StrUtils,
  System.Svg,
  System.NetEncoding,
  // TNetEncoding.Base64 — data: URI 페이로드 디코드
  System.Win.ComObj,
  Vcl.SvgText,
  Vcl.AnimTypes,
  // LerpColor — 반투명 컨트롤의 배경 혼합
  // Winapi.ActiveX 는 이제 interface 절 uses 로 이동(CreateBitmapFromWicStream 의 IStream 파라미터).
  System.Log,
  // TLog.Instance — 오프스크린/픽셀 리드백 실패 로깅
  System.Lang,
  Vcl.Wic;
{$ENDREGION}

{ ---- SCD2DMissing ---- }



{ ---- SCDirect2D ---- }


var
  // 렌더타깃 세대의 전역 카운터 — 캔버스가 달라도 값이 겹치지 않게 한다(TD2DCanvas.AttachTarget).
  GD2DTargetGeneration: Integer;
  // EndDraw 실패를 이미 한 번 남겼는가(TD2DCanvas.EndDraw).
  GD2DEndDrawFailLogged: Boolean;

const
  /// <summary>
  ///   D2D1_DRAW_TEXT_OPTIONS_ENABLE_COLOR_FONT_BITMAP.
  ///   컬러 폰트(이모지 등)의 컬러 글리프를 실제로 그리게 한다. 이 옵션이 없으면 컬러 글리프가
  ///   그려지지 않아 이모지 자리가 빈칸이 된다(GDI ExtTextOut 과 같은 증상).
  ///   Winapi.D2D1 은 D2D 1.0 헤더라 이 상수를 정의하지 않아 여기서 선언한다($00000004).
  ///   미지원 렌더타깃에서는 무시된다(DrawTextLayout 은 HRESULT 를 반환하지 않는다).
  /// </summary>
  D2D_DRAW_TEXT_COLOR_FONT: D2D1_DRAW_TEXT_OPTIONS = $00000004;

type
  { 레이아웃 캐시 키 비교자. 정수 필드를 먼저 대조하고 문자열은 마지막에 본다 —
    폰트키는 대개 같은 인스턴스라 포인터 비교로 끝난다. }
  TLayoutKeyComparer = class(TEqualityComparer<TD2DCanvas.TLayoutKey>)
  public
    function  Equals(const ALeft, ARight: TD2DCanvas.TLayoutKey): Boolean; overload; override;
    function  GetHashCode(const AValue: TD2DCanvas.TLayoutKey): Integer; overload; override;
  end;

{$REGION 'TLayoutKeyComparer'}
function TLayoutKeyComparer.Equals(const ALeft, ARight: TD2DCanvas.TLayoutKey): Boolean;
begin
  Result := (ALeft.Kind = ARight.Kind) and (ALeft.Width = ARight.Width) and
    (ALeft.Height = ARight.Height) and (ALeft.Flags = ARight.Flags) and
    (ALeft.UnderlinePos = ARight.UnderlinePos) and (ALeft.FontHash = ARight.FontHash) and
    (ALeft.FontKey = ARight.FontKey) and (ALeft.Text = ARight.Text);
end;

function TLayoutKeyComparer.GetHashCode(const AValue: TD2DCanvas.TLayoutKey): Integer;
begin
  // shl·xor 만 쓴다 — 곱셈이면 Debug 구성의 {$Q+} 에서 overflow 예외가 난다.
  var LSeed := AValue.FontHash xor (Ord(AValue.Kind) shl 24) xor (AValue.Width shl 12) xor
    AValue.Height xor (AValue.Flags shl 20) xor (AValue.UnderlinePos shl 6);
  Result := THashBobJenkins.GetHashValue(Pointer(AValue.Text)^, Length(AValue.Text) * SizeOf(Char), LSeed);
end;
{$ENDREGION}

{$REGION 'TBlurCache'}
constructor TBlurCache.Create;
begin
  inherited Create;
  FEntries := TObjectDictionary<string, TEntry>.Create([doOwnsValues]);
end;

destructor TBlurCache.Destroy;
begin
  FEntries.Free;
  inherited;
end;

function TBlurCache.GetCount: Integer;
begin
  Result := FEntries.Count;
end;

function TBlurCache.Find(const AKey: string): ID2D1Bitmap;
begin
  Result := nil;
  var LEntry: TEntry;
  if FEntries.TryGetValue(AKey, LEntry) then
  begin
    Inc(FClock);
    LEntry.LastUse := FClock;
    Result := LEntry.Bitmap;
  end;
end;

procedure TBlurCache.Add(const AKey: string; const ABitmap: ID2D1Bitmap; AByteCount: Int64);
begin
  while (FEntries.Count > 0) and ((FEntries.Count >= MAX_COUNT) or (FByteCount + AByteCount > MAX_BYTES)) do
  begin
    DropOldest;
  end;

  Inc(FClock);
  var LEntry := TEntry.Create;
  LEntry.Bitmap := ABitmap;
  LEntry.ByteCount := AByteCount;
  LEntry.LastUse := FClock;
  FEntries.Add(AKey, LEntry);
  Inc(FByteCount, AByteCount);
end;

procedure TBlurCache.DropOldest;
begin
  var LOldestKey := '';
  var LOldest: TEntry := nil;
  for var LPair in FEntries do
  begin
    if (LOldest = nil) or (LPair.Value.LastUse < LOldest.LastUse) then
    begin
      LOldest := LPair.Value;
      LOldestKey := LPair.Key;
    end;
  end;

  Dec(FByteCount, LOldest.ByteCount);
  FEntries.Remove(LOldestKey);
end;

procedure TBlurCache.Clear;
begin
  FEntries.Clear;
  FByteCount := 0;
end;
{$ENDREGION}

{$REGION 'TD2DCanvas'}
class procedure TD2DCanvas.EnsureFactories;
begin
  { 주의: 워커에서도 불린다(Vcl.Mermaid 의 글자 재기) — 지역에 만들고 비어 있을 때만 원자적으로 걸어, 둘이 동시에 만들어도
    하나만 남고 나머지는 지역 변수와 함께 풀린다. 그대로 대입하면 둘 다 nil 을 보고 대입해 하나가 새거나 참조 수가 어긋났다. }
  { 주의: 프로세스에 팩토리는 <b>이것 하나</b> — 폼의 창 렌더 타깃(Vcl.Base.Graphics.D2DFactory)도 이것을 쓴다.
    팩토리마다 D3D 디바이스가 따로 생겨, 둘이면 그래픽 드라이버 스레드가 두 벌(NVIDIA 에서 디바이스당 약 27개,
    메모리 수십 MB) 뜬다. 다중 스레드 팩토리: 워커에서도 잰다. }
  if GD2DFactory = nil then
  begin
    var LD2D: ID2D1Factory;
    if Succeeded(D2D1CreateFactory(D2D1_FACTORY_TYPE_MULTI_THREADED, ID2D1Factory, nil, LD2D)) and
       (TInterlocked.CompareExchange(Pointer(GD2DFactory), Pointer(LD2D), nil) = nil) then
    begin
      Pointer(LD2D) := nil;   // 참조는 전역으로 넘어갔다
    end;
  end;

  if GDWriteFactory = nil then
  begin
    var LDWrite: IDWriteFactory;
    if Succeeded(DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, IDWriteFactory, IUnknown(LDWrite))) and
       (TInterlocked.CompareExchange(Pointer(GDWriteFactory), Pointer(LDWrite), nil) = nil) then
    begin
      Pointer(LDWrite) := nil;
    end;
  end;
end;

class function TD2DCanvas.SharedFactory: ID2D1Factory;
begin
  TD2DCanvas.EnsureFactories;
  Result := TD2DCanvas.GD2DFactory;
end;

constructor TD2DCanvas.Create;
begin
  inherited Create;
  FGlobalAlpha := 1.0;
  FInkLevel := 100;
  FStyleSize := -1;
  FStyleBaseSize := -1;
  FStyleBold := -1;
  FStyleItalic := -1;
  FBrushCache := TDictionary<TBrushKey, ID2D1SolidColorBrush>.Create;
  FLinearGradCache := TDictionary<UInt64, ID2D1LinearGradientBrush>.Create;
  FRadialGradCache := TDictionary<UInt64, ID2D1RadialGradientBrush>.Create;
  FBitmapBrushCache := TDictionary<string, ID2D1BitmapBrush>.Create;
  SetLength(FGradient2Stops, 2);   { 두 색 그라디언트 스크래치 — 길이는 여기서 한 번만 확정(M-2) }
  FTextWidthCache := TObjectDictionary<string, TDictionary<string, Integer>>.Create([doOwnsValues]);
  FLayoutCache := TDictionary<TLayoutKey, IDWriteTextLayout>.Create(TLayoutKeyComparer.Create);
  FMetricsCache := TDictionary<string, TFontMetrics>.Create;
  FSvgBitmaps := TDictionary<string, ID2D1Bitmap>.Create;
  FStrokeCache := TDictionary<string, ID2D1StrokeStyle>.Create;
  FImages := TList<TD2DImageSlot>.Create;
  FFontFamily := SLang('system.font');
  FBaseTransform := TD2D1Matrix3x2F.Identity;
  FFontSize := 9;
  { 주의: 기본값을 96 이 아니라 <b>주 모니터 배율</b>로 둔다. 컨트롤이 그리는 캔버스는
    BeginD2DPaint 가 자기 CurrentPPI 로 덮어쓰지만, 글자 폭을 <b>재기만</b> 하는 임시
    캔버스(레이아웃 계산용)는 그 경로를 타지 않는다 — 96 으로 두면 재는 쪽과 그리는
    쪽의 배율이 갈려, 고배율에서 상자가 글자보다 작게 잡히고 글자가 잘린다. }
  FPPI := USER_DEFAULT_SCREEN_DPI;
  FZoom := 1;

  FTargetStack := TStack<TD2DTargetState>.Create;
  FClipStack := TStack<TClipKind>.Create;
  FTransformStack := TStack<TD2D1Matrix3x2F>.Create;
  FLayerPool := TList<ID2D1Layer>.Create;
  FShadowCache := TBlurCache.Create;
  FAntialiasMode := aaDefault;
  FTextAntialiasMode := taDefault;

  EnsureFactories;

  { 주의: 가상 호출이다 — 델파이는 생성자 본문 실행 전에 VMT 를 세우므로 파생 클래스의
    재정의가 불린다. 파생은 아직 자기 필드가 비어 있는 이 시점에 표면을 만들 수 없으므로
    (예: 비트맵 캔버스의 WIC 비트맵은 파생 생성자에서 만들어진다) 조용히 빠져나가고,
    파생 생성자가 필드를 채운 뒤 RecreateRenderTarget 으로 다시 시도한다.
    주의: 이 호출을 인라인 CreateDCRenderTarget 으로 되돌리지 말 것 — 그러면 파생 캔버스가
    'DC 가 붙지 않은 DC 렌더타깃'을 그대로 물려받아, 그리기가 오류 없이 전부 허공으로
    사라진다(BeginDraw 는 True 를 돌려주고 결과 이미지만 텅 빈다). }
  CreateTargetResources;
end;

destructor TD2DCanvas.Destroy;
begin
  SetLayerDepth(0);
  { 주의: 그림 슬롯이 ID2D1Bitmap 참조를 쥐고 있다 — 타깃보다 <b>먼저</b> 놓는다. }
  FreeAndNil(FImages);

  { 캐시 → RenderTarget 순서로 해제. COM Release 가 예외를 던지면 finalization 체인이
    깨질 수 있으므로 각 해제를 try/except 로 격리. 이중 해제 방어. }
  try
    { 주의: 오프스크린이 열린 채로(예: SnapshotToBitmap 의 draw proc 이 예외를 던져 EndOffscreen 이
      호출되지 못한 채) 소멸되면 아래 FTargetStack 드레인만으로는 부족하다 — EndOffscreen 은
      단순히 스택을 되감을 뿐 아니라 오프스크린 자신의 미해제 클립/변환을 먼저 비우고
      FOffscreenTarget.EndDraw 를 호출해 D2D 커맨드버퍼를 마무리한다. 이를 건너뛰면 릴리스
      빌드는 죽지 않지만 D2D 디버그 레이어가 어서션을 던지고 GPU 커맨드버퍼 상태가 붕 뜬다.
      아래에서 아직 아무 필드도 Free 하지 않았으므로 EndOffscreen 이 건드리는 필드
      (FClipStack/FTransformStack/FBrushCache 계열/FTarget/FTargetStack/FLayerPool 등)는
      모두 유효 — 반드시 첫 Free 호출보다 앞서 실행한다. }
    if FOffscreenTarget <> nil then
    begin
      EndOffscreen;   // 스택·캐시를 되감고 EndDraw 를 마무리한다.
    end;

    { 주의: 오프스크린이 열린 채로 소멸되면 FTargetStack 에 스택된 프레임마다
      BrushCache 딕셔너리가 하나씩 쌓여 있다 — FTargetStack.Free 는 스택 자체만
      해제하고 내용물(BrushCache)은 드레인하지 않으므로 그대로 두면 각 프레임의
      브러시 캐시가 누수된다(Important I-2). 팝하며 개별 Free. }
    while FTargetStack.Count > 0 do
    begin
      var LState := FTargetStack.Pop;
      if Assigned(LState.BrushCache) then
      begin
        LState.BrushCache.Clear;
        LState.BrushCache.Free;
      end;
      { 주의: 그라디언트 브러시 캐시도 BrushCache 와 동일하게 프레임별로 쌓여 있으므로 함께 드레인. }
      if Assigned(LState.LinearGradCache) then
      begin
        LState.LinearGradCache.Clear;
        LState.LinearGradCache.Free;
      end;
      if Assigned(LState.RadialGradCache) then
      begin
        LState.RadialGradCache.Clear;
        LState.RadialGradCache.Free;
      end;
      if Assigned(LState.BitmapBrushCache) then
      begin
        LState.BitmapBrushCache.Clear;
        LState.BitmapBrushCache.Free;
      end;
      LState.ClipStack.Free;
      { 주의: 변환 스택도 클립 스택과 마찬가지로 프레임별로 쌓여 있으므로 함께 드레인. }
      LState.TransformStack.Free;
      LState.LayerPool.Free;
    end;

    FBrushCache.Clear;
    FBrushCache.Free;
    FLinearGradCache.Clear;
    FLinearGradCache.Free;
    FRadialGradCache.Clear;
    FRadialGradCache.Free;
    FBitmapBrushCache.Clear;
    FBitmapBrushCache.Free;
    FShadowCache.Free;
    FTextWidthCache.Free;
    FSvgBitmaps.Free;
    FLayoutCache.Clear;
    FLayoutCache.Free;
    FMetricsCache.Free;
    FStrokeCache.Clear;
    FStrokeCache.Free;
    FFormatCache[0] := nil;
    FFormatCache[1] := nil;
    FFormatKeys[0] := '';
    FFormatKeys[1] := '';
    FDCTarget := nil;
    FTarget := nil;
    FPrimaryTarget := nil;
    FOffscreenTarget := nil;
    FTargetStack.Free;
    FClipStack.Free;
    FTransformStack.Free;
    FLayerPool.Free;
  except
    on E: Exception do
      OutputDebugString(PChar('[D2D] Destroy raised: ' + E.ClassName + ' ' + E.Message));
  end;

  inherited;
end;

procedure TD2DCanvas.RecreateRenderTarget;
begin
  { 주의: 실패 경로(아래 GD2DFactory=nil 또는 CreateDCRenderTarget 실패)에서도 FTarget 을 죽은
    타깃으로 남겨두지 않도록 맨 먼저 비운다 — 현재는 두 호출부(BeginDraw/EndDraw)가 호출
    전에 이미 FTarget 을 nil 로 만들어둬서 우연히 안전할 뿐이다. 이 메서드가 다른 경로
    (Reset, DPI 변경, 디바이스 로스 훅 등)에서 직접 호출되면 그 우연한 전제가 깨져
    FTarget 이 죽은 포인터로 남고, 다음 BeginDraw 가 "FTarget<>nil" 만 보고 재생성을
    건너뛴 뒤 nil 이 된 FDCTarget.BindDC 를 호출해 매 페인트 AV 로 이어진다. }
  FTarget := nil;
  FPrimaryTarget := nil;

  { 새 RenderTarget 은 클립/레이어 스택이 비어 있으므로 추적값도 초기화 —
    이전 타깃의 미해제 클립·레이어가 다음 프레임으로 누수되지 않도록 한다.
    주의: 레이어 풀은 이전 타깃이 만든 ID2D1Layer 를 담고 있다 — 새 타깃에서 쓰면
    WRONG_RESOURCE_DOMAIN 이 된다. 반드시 비운다. }
  FClipStack.Clear;
  { 주의: 변환 스택도 클립 스택과 동일한 이유로 초기화 — 죽은 타깃 기준으로 저장된 이전 행렬을
    복원해봐야 의미가 없고(디바이스 자체가 새로 생겼다), 남겨두면 다음 PopTransform 개수가
    맞지 않아 혼란을 준다. }
  FTransformStack.Clear;
  FLayerPool.Clear;
  SetLayerDepth(0);

  { 주의: 디바이스 로스가 오프스크린이 열린 중간에 발생하면 FTargetStack 에 쌓인 화면
    브러시 캐시는 죽은 타깃 소속이라 그대로 두면 EndOffscreen 이 되살려 다음 화면
    그리기가 WRONG_RESOURCE_DOMAIN 에 부딪힌다. 스택을 드레인하고 오프스크린도
    강제로 닫는다(Important I-3) — 이 시점 이후 오프스크린은 복구 불가이므로
    호출부는 이번 프레임의 오프스크린 결과를 버려야 한다. }
  while FTargetStack.Count > 0 do
  begin
    var LState := FTargetStack.Pop;
    if Assigned(LState.BrushCache) then
    begin
      LState.BrushCache.Clear;
      LState.BrushCache.Free;
    end;
    if Assigned(LState.LinearGradCache) then
    begin
      LState.LinearGradCache.Clear;
      LState.LinearGradCache.Free;
    end;
    if Assigned(LState.RadialGradCache) then
    begin
      LState.RadialGradCache.Clear;
      LState.RadialGradCache.Free;
    end;
    if Assigned(LState.BitmapBrushCache) then
    begin
      LState.BitmapBrushCache.Clear;
      LState.BitmapBrushCache.Free;
    end;
    LState.ClipStack.Free;
    LState.TransformStack.Free;
    LState.LayerPool.Free;
  end;
  FOffscreenTarget := nil;

  { 디바이스 종속 캐시(이전 타깃이 만든 브러시·포맷·트리밍 사인)를 무효화한다 — 새 타깃에서 재사용하면
    D2D WRONG_RESOURCE_DOMAIN 이 된다. BeginDraw(nil 재생성)·EndDraw(RECREATE_TARGET) 양 경로에서
    일관되게 정리하도록 여기로 중앙화(이전엔 EndDraw 경로만 정리해 BeginDraw 재생성 시 stale 브러시 사용).
    주의: 그라디언트 브러시도 렌더타깃 소속이므로 동일하게 무효화한다.
    주의: 비트맵 브러시(FBitmapBrushCache)도 렌더타깃 소속이므로 동일하게 무효화한다.
    주의: 그림자 비트맵 캐시(FShadowCache)는 렌더타깃이 아니라 디바이스 소속이지만, 여기서 도는
    RecreateRenderTarget 자체가 디바이스 로스 복구이므로 함께 무효화한다(FShadowCache 필드 주석 참조). }
  FBrushCache.Clear;
  FLinearGradCache.Clear;
  FRadialGradCache.Clear;
  FBitmapBrushCache.Clear;
  FShadowCache.Clear;
  FFormatCache[0] := nil;
  FFormatCache[1] := nil;
  FFormatKeys[0] := '';
  FFormatKeys[1] := '';
  FCachedTrimSign := nil;
  FCachedTrimSignKey := '';

  EnsureFactories;
  if GD2DFactory = nil then
    Exit;

  CreateTargetResources;
end;

procedure TD2DCanvas.CreateTargetResources;
var
  LProps: TD2D1RenderTargetProperties;
begin
  LProps := D2D1RenderTargetProperties(D2D1_RENDER_TARGET_TYPE_DEFAULT,
    D2D1PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
    0, 0, D2D1_RENDER_TARGET_USAGE_GDI_COMPATIBLE, D2D1_FEATURE_LEVEL_DEFAULT);

  GD2DFactory.CreateDCRenderTarget(LProps, FDCTarget);

  if FDCTarget <> nil then
  begin
    AttachTarget(FDCTarget);
  end;
end;

procedure TD2DCanvas.AttachSharedFrame(const ATarget: ID2D1RenderTarget; const ABase: TD2D1Matrix3x2F);
begin
  if FTarget <> ATarget then
  begin
    { 주의: 경로·도형은 그 타깃을 만든 팩터리의 것이어야 한다(D2DERR_WRONG_FACTORY 0x88990012 — 그 프레임 전체가
      버려져 화면이 까맣게 남는다). 남의 타깃에 얹혀 그릴 때는 그 팩터리를 쓴다(플랫폼 것은 다중 스레드라 일꾼에서도 안전). }
    var LFactory: ID2D1Factory;
    ATarget.GetFactory(LFactory);
    if (LFactory <> nil) and (LFactory <> GD2DFactory) then
    begin
      GD2DFactory := LFactory;
    end;

    { 주의: <b>다른 타깃으로 바뀌면 타깃 소속 캐시를 버린다.</b> 브러시·그라디언트·비트맵 브러시·레이어·그림자
      비트맵은 그것을 만든 렌더타깃에서만 쓸 수 있다. 플랫폼 창은 줌·DPI 변경·디바이스 손실에서 타깃을 새로
      만드는데, 옛 캐시를 그대로 쓰면 EndDraw 가 D2DERR_WRONG_RESOURCE_DOMAIN(0x88990015)으로 실패해
      <b>그 뒤 모든 프레임</b>이 버려진다(줌한 폼이 하얗게 남았다). RecreateRenderTarget 의 정리와 같은 목록이다. }
    if FTarget <> nil then
    begin
      FBrushCache.Clear;
      FLinearGradCache.Clear;
      FRadialGradCache.Clear;
      FBitmapBrushCache.Clear;
      FShadowCache.Clear;
      FLayerPool.Clear;
      SetLayerDepth(0);
    end;

    AttachTarget(ATarget);
  end;
  FSharedFrame := True;
  FBound := True;
  FBaseTransform := ABase;
end;

procedure TD2DCanvas.DetachSharedFrame;
begin
  FSharedFrame := False;
  FBound := False;
  FBaseTransform := TD2D1Matrix3x2F.Identity;
end;

procedure TD2DCanvas.AttachTarget(const ATarget: ID2D1RenderTarget);
begin
  FTarget := ATarget;
  FPrimaryTarget := ATarget;
  ApplyAntialiasModes;

  { 새 렌더타깃 — 세대를 바꿔 소비처가 캐시 비트맵을 무효화하게 한다.
    주의: <b>프로세스 전체에서 겹치지 않는 값</b>을 준다. 캔버스마다 0 부터 세면, 창이 다시 만들어져
      <b>새 캔버스</b>가 생겼을 때 첫 렌더타깃의 세대가 옛 캔버스와 같은 1 이 되어 소비처가 바뀐 줄
      모른다 — 옛 렌더타깃에서 만든 비트맵을 그대로 그려 EndDraw 가 D2DERR_WRONG_RESOURCE_DOMAIN
      으로 실패하고 <b>그 프레임 전체가 화면에 나가지 않는다</b>(옛 그림이 남는다). }
  FDeviceGeneration := Cardinal(AtomicIncrement(GD2DTargetGeneration));
end;

procedure TD2DCanvas.ApplyAntialiasModes;
begin
  if FTarget = nil then
  begin
    Exit;
  end;

  case FAntialiasMode of
    aaAliased:
    begin
      FTarget.SetAntialiasMode(D2D1_ANTIALIAS_MODE_ALIASED);
    end;
  else
    begin
      FTarget.SetAntialiasMode(D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
    end;
  end;

  case FTextAntialiasMode of
    taGrayscale:
    begin
      FTarget.SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    end;
    taAliased:
    begin
      FTarget.SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_ALIASED);
    end;
  else
    begin
      FTarget.SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_CLEARTYPE);
    end;
  end;
end;

procedure TD2DCanvas.SetAntialiasMode(AValue: TAntialias);
begin
  if FAntialiasMode = AValue then
  begin
    Exit;
  end;

  FAntialiasMode := AValue;
  ApplyAntialiasModes;
end;

procedure TD2DCanvas.SetTextAntialiasMode(AValue: TTextAntialias);
begin
  if FTextAntialiasMode = AValue then
  begin
    Exit;
  end;

  FTextAntialiasMode := AValue;
  ApplyAntialiasModes;
end;

function TD2DCanvas.BeginOffscreen(AWidth, AHeight: Integer): Boolean;
var
  LState: TD2DTargetState;
  LSize: TD2D1SizeF;
begin
  Result := False;

  if (FTarget = nil) or (AWidth <= 0) or (AHeight <= 0) then
  begin
    Exit;
  end;

  // 중첩 금지 — DrawShadow 가 내부적으로 오프스크린을 쓰므로, 사용자가 오프스크린 안에서
  // 그림자를 그리면 여기서 걸린다. 조용히 깨지는 대신 명시적으로 실패시킨다.
  if FOffscreenTarget <> nil then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DBeginOffscreenNested), 'D2D');
    Exit;
  end;

  LSize := D2D1SizeF(AWidth, AHeight);
  if not Succeeded(FTarget.CreateCompatibleRenderTarget(@LSize, nil, nil,
    D2D1_COMPATIBLE_RENDER_TARGET_OPTIONS_NONE, FOffscreenTarget)) then
  begin
    FOffscreenTarget := nil;
    TLog.Instance.Warn(SRes(@SDirect2DCreateCompatibleRenderTargetFailed), 'D2D');
    Exit;
  end;

  // 주의: 브러시는 그것을 만든 렌더타깃에서만 유효하다. 캐시를 통째로 교체하지 않으면
  //   오프스크린에서 화면 브러시를 써서 D2D WRONG_RESOURCE_DOMAIN 이 된다.
  //   TextFormat/TextLayout/TextWidth 캐시는 DirectWrite 소속이라 RT 와 무관 — 공유한다.
  LState.Target := FTarget;
  LState.BrushCache := FBrushCache;
  { 주의: 그라디언트 브러시도 솔리드 브러시와 동일하게 렌더타깃 소속 리소스 — 화면 몫을 저장해두고
    오프스크린 동안은 새 빈 캐시로 시작한다. }
  LState.LinearGradCache := FLinearGradCache;
  LState.RadialGradCache := FRadialGradCache;
  { 주의: 비트맵 브러시(FillRectBitmap)도 렌더타깃 소속 리소스 — 동일하게 화면 몫을 저장해두고
    오프스크린 동안은 새 빈 캐시로 시작한다. }
  LState.BitmapBrushCache := FBitmapBrushCache;
  LState.Antialias := FAntialiasMode;
  LState.TextAntialias := FTextAntialiasMode;
  { 주의: 클립/레이어 스택도 타깃별로 저장 — 화면에서 이미 PushClip/PushLayer 된 채로
    BeginOffscreen 되면 스택을 그대로 두는 한 오프스크린 안의 push 가 화면 몫과
    섞여 EndDraw 균형이 깨진다(Important I-1). 화면 몫을 저장해두고 새로 시작한다.
    레이어 풀도 화면 타깃 소속 ID2D1Layer 를 담고 있으므로 함께 교체 — 그대로 두면
    오프스크린에서 화면 타깃의 레이어를 재사용하려다 WRONG_RESOURCE_DOMAIN. }
  LState.ClipStack := FClipStack;
  { 주의: 변환 스택도 클립/레이어 스택과 동일한 이유로 화면 몫을 저장해두고 오프스크린은
    항등 변환에서 새로 시작한다 — CreateCompatibleRenderTarget 이 만든 새 렌더타깃은
    어차피 항등 변환이므로 화면의 PushTransform 상태를 이어받을 이유가 없다. }
  LState.TransformStack := FTransformStack;
  LState.LayerPool := FLayerPool;
  LState.LayerDepth := FLayerDepth;
  { 주의: 그림자 비트맵 캐시(FShadowCache)는 렌더타깃 소속이 아니라 화면 ID2D1Device 소속이다
    (FShadowCache 필드 주석 참조) — 화면/오프스크린이 같은 디바이스를 공유하므로 여기서
    스왑하지 않고 그대로 이어 쓴다. 오프스크린 안에서 그린 그림자도 캐시 히트가 나야
    매 프레임 가우시안 블러를 다시 굽지 않는다(Important I-2). }
  FClipStack := TStack<TClipKind>.Create;
  FTransformStack := TStack<TD2D1Matrix3x2F>.Create;
  FLayerPool := TList<ID2D1Layer>.Create;
  SetLayerDepth(0);
  FTargetStack.Push(LState);

  FBrushCache := TDictionary<TBrushKey, ID2D1SolidColorBrush>.Create;
  FLinearGradCache := TDictionary<UInt64, ID2D1LinearGradientBrush>.Create;
  FRadialGradCache := TDictionary<UInt64, ID2D1RadialGradientBrush>.Create;
  FBitmapBrushCache := TDictionary<string, ID2D1BitmapBrush>.Create;
  FTarget := FOffscreenTarget;

  // 주의: 알파를 가진 표면에 ClearType 은 색 테두리를 남긴다 — grayscale 로 강제.
  FTextAntialiasMode := taGrayscale;
  ApplyAntialiasModes;

  FOffscreenTarget.BeginDraw;
  Drawn^.Clear(D2D1ColorF(0, 0, 0, 0));   // 완전 투명

  Result := True;
end;

function TD2DCanvas.EndOffscreen: ID2D1Bitmap;
var
  LState: TD2DTargetState;
  LHR: HRESULT;
begin
  Result := nil;

  if FOffscreenTarget = nil then
  begin
    Exit;
  end;

  try
    { 주의: 오프스크린 자신의 미해제 클립/레이어를 먼저 비운다 — BeginOffscreen 이 스택을
      새로 시작해두었으므로(Important I-1) 지금 이 스택은 오프스크린 몫만 가리킨다.
      D2D 는 EndDraw 시점에 스택이 비어 있어야 하므로 여기서 드레인 — 종류에 맞는
      Pop 을 불러야 하므로 PopClip 경유(PopAxisAlignedClip 을 직접 부르면 레이어가
      섞였을 때 정의되지 않은 동작). }
    while FClipStack.Count > 0 do
    begin
      PopClip;
    end;

    { 주의: 변환도 클립과 동일한 이유로 오프스크린 자신의 미해제 변환을 먼저 비운다 —
      BeginOffscreen 이 스택을 새로 시작해두었으므로 지금 이 스택은 오프스크린 몫만
      가리킨다. D2D 는 EndDraw 자체는 변환 스택 균형을 요구하지 않지만, 비우지 않으면
      FTransformStack.Count 가 계속 남아 다음 EndOffscreen/EndDraw 의 방어적 드레인
      로직과 셈이 어긋난다. }
    while FTransformStack.Count > 0 do
    begin
      PopTransform;
    end;

    { 주의: EndDraw 는 stdcall HRESULT 반환이라 실패해도 예외를 던지지 않는다 — 반환값을
      직접 검사하지 않으면 실패가 조용히 묻히고 GetBitmap 이 미정의 내용을 돌려준다(Minor M-1). }
    LHR := FOffscreenTarget.EndDraw;
    if Succeeded(LHR) then
    begin
      FOffscreenTarget.GetBitmap(Result);
    end
    else
    begin
      Result := nil;
      TLog.Instance.Warn(SRes(@SDirect2DEndOffscreenEndDrawFailedFormat, [Cardinal(LHR)]), 'D2D');
    end;
  except
    on E: Exception do
    begin
      Result := nil;
      TLog.Instance.Error(SRes(@SDirect2DEndOffscreenFailedFormat, [E.ClassName, E.Message]), 'D2D');
    end;
  end;

  // 어떤 경우에도 스택을 되감는다 — 안 되감으면 이후 모든 그리기가 죽은 오프스크린으로 간다.
  if FTargetStack.Count > 0 then
  begin
    LState := FTargetStack.Pop;
    FBrushCache.Clear;
    FBrushCache.Free;
    FBrushCache := LState.BrushCache;
    { 주의: 오프스크린 소속으로 새로 만들었던 그라디언트 캐시를 해제하고 화면 몫을 복구. }
    FLinearGradCache.Clear;
    FLinearGradCache.Free;
    FLinearGradCache := LState.LinearGradCache;
    FRadialGradCache.Clear;
    FRadialGradCache.Free;
    FRadialGradCache := LState.RadialGradCache;
    { 주의: 오프스크린 소속으로 새로 만들었던 비트맵 브러시 캐시를 해제하고 화면 몫을 복구. }
    FBitmapBrushCache.Clear;
    FBitmapBrushCache.Free;
    FBitmapBrushCache := LState.BitmapBrushCache;
    { FShadowCache 는 디바이스 소속이라 BeginOffscreen 에서 스왑하지 않았으므로 여기서도
      복구할 것이 없다(Important I-2). }
    FTarget := LState.Target;
    FAntialiasMode := LState.Antialias;
    FTextAntialiasMode := LState.TextAntialias;
    { 주의: 화면 몫의 클립/레이어 스택·풀을 복구 — BeginOffscreen 이 저장해둔 값(Important I-1).
      오프스크린 소속으로 새로 만들었던 스택/풀은 여기서(드레인 완료 후) 해제한다. }
    FClipStack.Free;
    FClipStack := LState.ClipStack;
    FTransformStack.Free;
    FTransformStack := LState.TransformStack;
    FLayerPool.Free;
    FLayerPool := LState.LayerPool;
    SetLayerDepth(LState.LayerDepth);
    ApplyAntialiasModes;
  end;

  FOffscreenTarget := nil;
end;

function TD2DCanvas.SnapshotToBitmap(AWidth, AHeight: Integer;
  const ADrawProc: TProc<TD2DCanvas>): ID2D1Bitmap;
begin
  Result := nil;

  if not Assigned(ADrawProc) then
  begin
    Exit;
  end;

  if not BeginOffscreen(AWidth, AHeight) then
  begin
    Exit;
  end;

  try
    ADrawProc(Self);
  finally
    Result := EndOffscreen;
  end;
end;

type
  { DeviceContext is protected }
  TContextCanvas = class(Vcl.Graphics.TCanvas);

function TD2DCanvas.Drawn: PDrawnTarget;
begin
  if CanvasFramesPending <> 0 then
    SettleCanvasFrames(Pointer(FTarget));
  FrameTouched := True;
  Result := @FTarget;
end;

procedure TD2DCanvas.SetLayerDepth(AValue: Integer);
begin
  if AValue <> FLayerDepth then
    AtomicIncrement(LayersOpen, AValue - FLayerDepth);
  FLayerDepth := AValue;
end;

function TD2DCanvas.GetRenderTarget: ID2D1RenderTarget;
begin
  if CanvasFramesPending <> 0 then
    SettleCanvasFrames(Pointer(FPrimaryTarget));
  FrameTouched := True;
  Result := FPrimaryTarget;
end;

function TD2DCanvas.GetCurrentTarget: ID2D1RenderTarget;
begin
  Result := Drawn^;
end;

function TD2DCanvas.DeviceContext: ID2D1DeviceContext;
begin
  // 주의: <b>지금 그리고 있는 타깃(FTarget)</b>에 묻는다 — FDCTarget 이 아니다.
  //   FDCTarget 은 화면(GDI DC) 캔버스에만 있다. WIC 비트맵 캔버스(TD2DBitmapCanvas)와
  //   인쇄 캔버스(TD2DPrintCanvas)는 제 타깃을 AttachTarget 으로 붙이므로 FDCTarget 이
  //   nil 이다. FDCTarget 에 물으면 네 호출처가 전부 조용히 물러선다: 그림자는 가우시안 대신
  //   다중 패스로, 가산 합성은 무동작, BitmapToBuffer 는 실패.
  //   주의: 오프스크린 중에는 FTarget 이 FOffscreenTarget 이다 — 가산 합성이 <b>실제로 그리는
  //   타깃</b>에 걸리는 쪽이 맞다.
  //   DrawSvgImage 가 같은 방식(FTarget 을 QI)으로 ID2D1DeviceContext5 를 얻고 있다.
  // 실패하면 nil — 호출부가 폴백을 갖는다.
  if (FTarget = nil) or not Supports(Drawn^, ID2D1DeviceContext, Result) then
  begin
    Result := nil;
  end;
end;

function TD2DCanvas.GetBlurCacheBytes: Int64;
begin
  Result := FShadowCache.ByteCount;
end;

function TD2DCanvas.GetBlurCacheCount: Integer;
begin
  Result := FShadowCache.Count;
end;

function TD2DCanvas.BitmapToBuffer(ABitmap: ID2D1Bitmap;
  out ABuffer: TArray<Cardinal>; out AWidth, AHeight: Integer): Boolean;
var
  LDC: ID2D1DeviceContext;
  LReadable: ID2D1Bitmap1;
  LProps: D2D1_BITMAP_PROPERTIES1;
  LSize: TD2D1SizeU;
  LMapped: D2D1_MAPPED_RECT;
  LDestPoint: D2D1_POINT_2U;
  LSrcRect: D2D1_RECT_U;
  LRow: Integer;
  LSrc: PByte;
begin
  Result := False;
  ABuffer := nil;
  AWidth := 0;
  AHeight := 0;

  if ABitmap = nil then
  begin
    Exit;
  end;

  LDC := DeviceContext;
  if LDC = nil then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DBitmapToBufferQIFailed), 'D2D');
    Exit;
  end;

  { 주의: ID2D1Bitmap.GetPixelSize 는 함수가 아니라 out 파라미터를 받는 procedure — RTL 헤더가
    그렇게 번역되어 있다(D2D COM 원형은 값 반환처럼 보이지만 Delphi 바인딩은 절차형). }
  ABitmap.GetPixelSize(LSize);
  AWidth := LSize.width;
  AHeight := LSize.height;
  if (AWidth <= 0) or (AHeight <= 0) then
  begin
    Exit;
  end;

  { 주의: D2D1_BITMAP_PROPERTIES1(확장판)의 픽셀 포맷 필드명은 D2D1_BITMAP_PROPERTIES(구형)와
    달리 _pixelFormat 이다 — Vcl.Direct2D.pas 선언 그대로. }
  FillChar(LProps, SizeOf(LProps), 0);
  LProps.pixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
  LProps.pixelFormat.alphaMode := D2D1_ALPHA_MODE_PREMULTIPLIED;
  LProps.dpiX := 96;
  LProps.dpiY := 96;
  LProps.bitmapOptions := D2D1_BITMAP_OPTIONS_CPU_READ or D2D1_BITMAP_OPTIONS_CANNOT_DRAW;

  if not Succeeded(LDC.CreateBitmap(LSize, nil, 0, @LProps, LReadable)) then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DBitmapToBufferCreateBitmapFailed), 'D2D');
    Exit;
  end;

  { 주의: ID2D1Bitmap.CopyFromBitmap 의 destPoint/srcRect 는 RTL 헤더상 var 레코드 파라미터라
    (C++ 원형의 선택적 포인터와 달리) nil 을 넘길 수 없다 — 전체 비트맵 복사 좌표를 채워 넘긴다. }
  LDestPoint.x := 0;
  LDestPoint.y := 0;
  LSrcRect.left := 0;
  LSrcRect.top := 0;
  LSrcRect.right := AWidth;
  LSrcRect.bottom := AHeight;
  if not Succeeded(LReadable.CopyFromBitmap(LDestPoint, ABitmap, LSrcRect)) then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DBitmapToBufferCopyFailed), 'D2D');
    Exit;
  end;

  if not Succeeded(LReadable.Map(D2D1_MAP_OPTIONS_READ, LMapped)) then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DBitmapToBufferMapFailed), 'D2D');
    Exit;
  end;

  try
    SetLength(ABuffer, AWidth * AHeight);
    LSrc := LMapped.bits;
    for LRow := 0 to AHeight - 1 do
    begin
      Move(LSrc^, ABuffer[LRow * AWidth], AWidth * 4);
      Inc(LSrc, LMapped.pitch);   // 주의: pitch ≠ width*4 인 경우가 있다 — 행마다 pitch 로 전진.
    end;

    Result := True;
  finally
    LReadable.Unmap;
  end;
end;

function TD2DCanvas.D2DColor(AColor: TColor; AAlpha: Single): TD2D1ColorF;
var
  LC: TColor;
begin
  LC := ColorToRGB(AColor);
  if FInkLevel <> 100 then
  begin
    LC := RGB(FInkCurve[GetRValue(LC)], FInkCurve[GetGValue(LC)], FInkCurve[GetBValue(LC)]);
  end;

  Result := D2D1ColorF(GetRValue(LC) / 255.0, GetGValue(LC) / 255.0,
    GetBValue(LC) / 255.0, AAlpha);
end;

procedure TD2DCanvas.SetInkLevel(AValue: Integer);
begin
  { 0 is a record nobody filled: as it is }
  var Level := if AValue = 0 then 100 else EnsureRange(AValue, INK_LEVEL_MIN, INK_LEVEL_MAX);
  if Level = FInkLevel then
  begin
    Exit;
  end;

  FInkLevel := Level;
  FBrushCache.Clear;
  FLinearGradCache.Clear;
  FRadialGradCache.Clear;
  FSvgBitmaps.Clear;

  { less ink: that share of it. More: a curve, so that what is nearly black stays apart; half ink gets just that share }
  var Share := Level / 100;
  var Bend := if Level > 100 then -Log2(1 - Share / 2) else 1.0;
  for var I := 0 to 255 do
  begin
    var Light := I / 255;
    FInkCurve[I] := Round(255 * (if Level > 100 then Power(Light, Bend) else 1 - (1 - Light) * Share));
  end;
end;

function TD2DCanvas.NewBitmap(AWidth, AHeight: Integer; ABits: Pointer; AStride: Integer;
  const AProps: TD2D1BitmapProperties; out ABitmap: ID2D1Bitmap): HRESULT;
begin
  if FInkLevel = 100 then
  begin
    Exit(FTarget.CreateBitmap(D2D1SizeU(AWidth, AHeight), ABits, AStride, AProps, ABitmap));
  end;

  var HasAlpha := AProps.pixelFormat.alphaMode = D2D1_ALPHA_MODE_PREMULTIPLIED;
  var Dots: TBytes;
  SetLength(Dots, AWidth * AHeight * 4);
  for var I := 0 to AHeight - 1 do
  begin
    var Source := PByte(ABits) + NativeInt(AStride) * I;
    var Target := PByte(@Dots[NativeInt(AWidth) * 4 * I]);
    for var J := 0 to AWidth - 1 do
    begin
      var Alpha: Integer := if HasAlpha then Source[3] else 255;
      for var K := 0 to 2 do
      begin
        if Alpha = 255 then
        begin
          Target[K] := FInkCurve[Source[K]];
        end
        else
        if Alpha > 0 then
        begin
          { the colour itself, without its alpha }
          Target[K] := (FInkCurve[Min(255, Source[K] * 255 div Alpha)] * Alpha + 127) div 255;
        end;
      end;
      Target[3] := Source[3];
      Inc(Source, 4);
      Inc(Target, 4);
    end;
  end;

  Result := FTarget.CreateBitmap(D2D1SizeU(AWidth, AHeight), @Dots[0], AWidth * 4, AProps, ABitmap);
end;

type
  { 이름 하나를 풀어 둔 것 — 굵게·기울임과 상관없다 }
  TNamedFace = record
    Family: string;
    { 이름에 든 굵기. 0: 이름이 패밀리다 }
    Weight: Integer;
    Stretch: DWRITE_FONT_STRETCH;
    Slanted: Boolean;
    Installed: Boolean;
  end;

var
  GNamedFaces: TDictionary<string, TNamedFace>;
  GNamedFacesLock: TRTLCriticalSection;

function FindNamedFace(const AFamily: string): TNamedFace;
begin
  Result.Family := AFamily;
  Result.Weight := 0;
  Result.Stretch := DWRITE_FONT_STRETCH_NORMAL;
  Result.Slanted := False;
  Result.Installed := False;

  var LFactory := TD2DCanvas.DWriteFactory;
  var LFonts: IDWriteFontCollection;
  if (AFamily = '') or (LFactory = nil) or not Succeeded(LFactory.GetSystemFontCollection(LFonts, False)) then
    Exit;

  var LIndex: UINT32;
  var LExists: BOOL := False;
  if Succeeded(LFonts.FindFamilyName(PWideChar(AFamily), LIndex, LExists)) and LExists then
  begin
    Result.Installed := True;
    Exit;
  end;

  { GDI 의 이름. 설치되지 않은 이름이면 DWRITE_E_NOFONT 다 — GDI 처럼 다른 글꼴을 골라 주지 않는다. }
  var LInterop: IDWriteGdiInterop;
  var LDescription: LOGFONTW;
  FillChar(LDescription, SizeOf(LDescription), 0);
  if (Length(AFamily) >= Length(LDescription.lfFaceName)) or not Succeeded(LFactory.GetGdiInterop(LInterop)) then
    Exit;

  LDescription.lfWeight := FW_NORMAL;
  LDescription.lfCharSet := DEFAULT_CHARSET;
  Move(AFamily[1], LDescription.lfFaceName, Length(AFamily) * SizeOf(Char));
  var LFont: IDWriteFont;
  var LFamily: IDWriteFontFamily;
  var LNames: IDWriteLocalizedStrings;
  var LLength: UINT32;
  if not Succeeded(LInterop.CreateFontFromLOGFONT(LDescription, LFont)) or
    not Succeeded(LFont.GetFontFamily(LFamily)) or not Succeeded(LFamily.GetFamilyNames(LNames)) or
    not Succeeded(LNames.GetStringLength(0, LLength)) or (LLength = 0) then
    Exit;

  var LName: string;
  SetLength(LName, LLength + 1);
  if not Succeeded(LNames.GetString(0, PWideChar(LName), LLength + 1)) then
    Exit;

  SetLength(LName, LLength);
  Result.Family := LName;
  Result.Weight := Ord(LFont.GetWeight);
  Result.Stretch := LFont.GetStretch;
  Result.Slanted := LFont.GetStyle <> DWRITE_FONT_STYLE_NORMAL;
  Result.Installed := True;
end;

function ChooseFace(const AFamily: string; AWeight: Integer; AItalic: Boolean): TFaceChoice;
begin
  { 이름마다 한 번만 찾는다. DirectWrite 의 글꼴 목록도 실행 중에는 바뀌지 않는다(위의 False). }
  var LNamed: TNamedFace;
  EnterCriticalSection(GNamedFacesLock);
  try
    if GNamedFaces = nil then
      GNamedFaces := TDictionary<string, TNamedFace>.Create;
    if not GNamedFaces.TryGetValue(AFamily, LNamed) then
    begin
      LNamed := FindNamedFace(AFamily);
      GNamedFaces.Add(AFamily, LNamed);
    end;
  finally
    LeaveCriticalSection(GNamedFacesLock);
  end;

  Result.Family := LNamed.Family;
  { 보통 굵기를 바라면 이름의 굵기 그대로, 굵게를 바라면 둘 가운데 굵은 것 }
  Result.Weight := DWRITE_FONT_WEIGHT(if (LNamed.Weight > 0) and (AWeight <= FW_NORMAL) then LNamed.Weight
    else Max(AWeight, LNamed.Weight));
  Result.Stretch := LNamed.Stretch;
  Result.Style := if AItalic or LNamed.Slanted then DWRITE_FONT_STYLE_ITALIC else DWRITE_FONT_STYLE_NORMAL;
  Result.Installed := LNamed.Installed;
end;

{ 한 변이 ASide 화소인 그림이 표면에서 ADrawn 화소를 차지할 때 먼저 줄일 크기. 절반 이상이면 ASide 그대로(선형 보간으로
  충분하다). AByHalves: 반씩 줄인 단계 가운데 그릴 크기보다 작지 않은 가장 작은 것. }
function ReducedSide(ASide: Integer; ADrawn: Single; AByHalves: Boolean): Integer;
begin
  { 0.01: 배율을 곱했다 나눈 크기도 정확히 절반이면 절반이다 }
  Result := ASide;
  if (ADrawn <= 0) or (ADrawn * 2 >= ASide - 0.01) then
    Exit;

  if not AByHalves then
    Exit(Max(1, Ceil(ADrawn - 0.01)));

  var LParts := 1;
  while ASide >= ADrawn * LParts * 2 do
    LParts := LParts * 2;
  Result := Max(1, (ASide + LParts - 1) div LParts);
end;

{ 줄인 화소(위에서 아래, 줄 간격은 너비 × 4). 새 화소 하나는 그 자리에 들어오는 원본 화소 모두의 가중 평균이다(Fant).
  화소의 알파는 미리 곱해져 있어야 한다 — 아니면 투명한 화소의 색이 가장자리에 섞인다. 줄이지 못하면 nil. }
function ReducedPixels(ABits: Pointer; AStride, AWidth, AHeight, ANewWidth, ANewHeight: Integer): TBytes;
begin
  Result := nil;
  var LFactory := TWic.Factory;
  var LSource: IWICBitmap;
  var LScaler: IWICBitmapScaler;
  if (LFactory = nil) or
    not Succeeded(LFactory.CreateBitmapFromMemory(AWidth, AHeight, GUID_WICPixelFormat32bppPBGRA, AStride,
      AStride * AHeight, PByte(ABits), LSource)) or
    not Succeeded(LFactory.CreateBitmapScaler(LScaler)) or
    not Succeeded(LScaler.Initialize(LSource, ANewWidth, ANewHeight, WICBitmapInterpolationModeFant)) then
    Exit;

  var LPixels: TBytes;
  SetLength(LPixels, ANewWidth * ANewHeight * 4);
  if Succeeded(LScaler.CopyPixels(nil, ANewWidth * 4, Length(LPixels), @LPixels[0])) then
    Result := LPixels;
end;

function ReducedSize(const ATarget: ID2D1RenderTarget; AWidth, AHeight: Integer; ADrawnWidth, ADrawnHeight: Single;
  AByHalves: Boolean; out ANewWidth, ANewHeight: Integer): Boolean;
begin
  var LDpiX, LDpiY: Single;
  ATarget.GetDpi(LDpiX, LDpiY);
  var LTransform: TD2D1Matrix3x2F;
  ATarget.GetTransform(LTransform);
  ANewWidth := ReducedSide(AWidth, Abs(ADrawnWidth) * LDpiX / 96 * Hypot(LTransform._11, LTransform._12), AByHalves);
  ANewHeight := ReducedSide(AHeight, Abs(ADrawnHeight) * LDpiY / 96 * Hypot(LTransform._21, LTransform._22), AByHalves);
  Result := (ANewWidth < AWidth) or (ANewHeight < AHeight);
  if not Result then
    Exit;

  var LContext: ID2D1DeviceContext;
  if Supports(ATarget, ID2D1DeviceContext, LContext) then
  begin
    var LSurface: ID2D1Image := nil;
    LContext.GetTarget(LSurface);
    Result := not Supports(LSurface, ID2D1CommandList);
  end;
end;

function TD2DCanvas.NewBitmapFor(const ADest: TRectF; ASmooth: Boolean; AWidth, AHeight: Integer; ABits: Pointer;
  AStride: Integer; const AProps: TD2D1BitmapProperties; out ABitmap: ID2D1Bitmap): HRESULT;
begin
  var LNewWidth, LNewHeight: Integer;
  if ASmooth and ReducedSize(FTarget, AWidth, AHeight, ADest.Width, ADest.Height, False, LNewWidth, LNewHeight) then
  begin
    var LReduced := ReducedPixels(ABits, AStride, AWidth, AHeight, LNewWidth, LNewHeight);
    if LReduced <> nil then
      Exit(NewBitmap(LNewWidth, LNewHeight, @LReduced[0], LNewWidth * 4, AProps, ABitmap));
  end;

  Result := NewBitmap(AWidth, AHeight, ABits, AStride, AProps, ABitmap);
end;

function TD2DCanvas.BitmapFromSource(const ASource: IWICBitmapSource): ID2D1Bitmap;
begin
  Result := nil;

  if FInkLevel <> 100 then
  begin
    var LWidth: UINT := 0;
    var LHeight: UINT := 0;
    if (ASource.GetSize(LWidth, LHeight) <> S_OK) or (LWidth = 0) or (LHeight = 0) then
    begin
      Exit;
    end;

    var Dots: TBytes;
    SetLength(Dots, NativeInt(LWidth) * LHeight * 4);
    if ASource.CopyPixels(nil, LWidth * 4, Length(Dots), @Dots[0]) = S_OK then
    begin
      Result := CreateBitmapFromBuffer(PCardinal(@Dots[0]), LWidth, LHeight);
    end;

    Exit;
  end;

  if FTarget.CreateBitmapFromWicBitmap(ASource, nil, Result) <> S_OK then
  begin
    Result := nil;
  end;
end;

function TD2DCanvas.D2DRectF(const ARect: TRect): TD2D1RectF;
begin
  Result := Winapi.D2D1.D2D1RectF(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom);
end;

function TD2DCanvas.D2DRectF(const ARect: TRectF): TD2D1RectF;
begin
  { 실수 경로 — D2D 가 원래 받는 형태 그대로다(정수 오버로드처럼 올림/변환이 없다). }
  Result := Winapi.D2D1.D2D1RectF(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom);
end;

function TD2DCanvas.D2DPointF(AX, AY: Single): TD2D1Point2F;
begin
  Result := Winapi.D2D1.D2D1PointF(AX, AY);
end;

function TD2DCanvas.BrushKey(AColor: TColor; AAlpha: Single): TBrushKey;
begin
  { 색상 (하위 32비트) + 알파 × 100 (상위 32비트) }
  Result := Int64(ColorToRGB(AColor)) or (Int64(Round(AAlpha * 100)) shl 32);
end;

function TD2DCanvas.GetBrush(AColor: TColor; AAlpha: Single): ID2D1SolidColorBrush;
var
  LKey: TBrushKey;
begin
  if FTarget = nil then
    Exit(nil);

  { 전역 불투명도를 곱한다 — 캐시 키에도 반영되므로 알파가 다르면 별도 브러시가 된다. }
  if FGlobalAlpha < 1.0 then
  begin
    AAlpha := AAlpha * FGlobalAlpha;
  end;

  LKey := BrushKey(AColor, AAlpha);

  if not FBrushCache.TryGetValue(LKey, Result) then
  begin
    FTarget.CreateSolidColorBrush(D2DColor(AColor, AAlpha), nil, Result);
    if Result <> nil then
    begin
      { 브러시 캐시 크기 제한 — 이전엔 초과 시 Clear() 로 전부 날려 다음 paint 에
        모든 브러시를 재생성하는 스파이크 발생. 주의: TDictionary.Keys.ToArray 는 내부
        버킷 순서를 반환할 뿐 삽입 순서가 아니므로, 아래에서 버리는 32개는
        "가장 오래된" 것이 아니라 임의로 선택된 항목이다(M-3) — 그래도 전량 삭제보다는
        스파이크가 작은 partial eviction 이다. }
      if FBrushCache.Count >= 100 then
      begin
        var LKeys := FBrushCache.Keys.ToArray;
        for var I := 0 to Min(31, Length(LKeys) - 1) do
          FBrushCache.Remove(LKeys[I]);
      end;
      FBrushCache.Add(LKey, Result);
    end;
  end;
end;

function TD2DCanvas.GetStrokeStyle(const AStroke: TStrokeStyle): ID2D1StrokeStyle;
const
  CCap: array[TCapStyle] of D2D1_CAP_STYLE = (
    D2D1_CAP_STYLE_FLAT,
    D2D1_CAP_STYLE_SQUARE,
    D2D1_CAP_STYLE_ROUND,
    D2D1_CAP_STYLE_TRIANGLE
  );
  CJoin: array[TLineJoin] of D2D1_LINE_JOIN = (
    D2D1_LINE_JOIN_MITER,
    D2D1_LINE_JOIN_BEVEL,
    D2D1_LINE_JOIN_ROUND
  );
var
  LProps: TD2D1StrokeStyleProperties;
  LDashes: PSingle;
begin
  Result := nil;

  EnsureFactories;
  if GD2DFactory = nil then
  begin
    Exit;
  end;

  { 캐시 키 — 대시 패턴 + 캡 + 조인 + 오프셋 + miter.
    주의: M-1: 기본 로케일로 Format 하면 소수점 구분자가 쉼표인 로케일에서 원소 구분자 ','
    와 뒤섞여 키가 충돌할 수 있다 — TFormatSettings.Invariant(항상 '.') 로 고정하고,
    부동소수 축약(2자리)으로 서로 다른 대시 길이가 같은 키로 뭉치지 않도록 4자리로 늘린다. }
  var LKey := Format('%d|%d|%d|%.4f|%.4f|', [Ord(AStroke.StartCap), Ord(AStroke.EndCap),
    Ord(AStroke.LineJoin), AStroke.DashOffset, AStroke.MiterLimit], TFormatSettings.Invariant);
  for var I := 0 to High(AStroke.DashPattern) do
  begin
    LKey := LKey + Format('%.4f,', [AStroke.DashPattern[I]], TFormatSettings.Invariant);
  end;

  if FStrokeCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  LProps.startCap := CCap[AStroke.StartCap];
  LProps.endCap := CCap[AStroke.EndCap];
  LProps.dashCap := CCap[AStroke.StartCap];
  LProps.lineJoin := CJoin[AStroke.LineJoin];
  LProps.miterLimit := AStroke.MiterLimit;
  LProps.dashOffset := AStroke.DashOffset;

  if Length(AStroke.DashPattern) > 0 then
  begin
    LProps.dashStyle := D2D1_DASH_STYLE_CUSTOM;
    LDashes := @AStroke.DashPattern[0];
  end
  else
  begin
    LProps.dashStyle := D2D1_DASH_STYLE_SOLID;
    LDashes := nil;
  end;

  if not Succeeded(GD2DFactory.CreateStrokeStyle(LProps, LDashes,
    Length(AStroke.DashPattern), Result)) then
  begin
    Result := nil;
    TLog.Instance.Warn(SRes(@SDirect2DCreateStrokeStyleFailed), 'D2D');
    Exit;
  end;

  { 주의: ID2D1StrokeStyle 은 팩토리 소속(렌더타깃 종속이 아님) — 디바이스 로스에도 살아 있다.
    따라서 RecreateRenderTarget 에서 비우지 않는다. }
  if FStrokeCache.Count >= 16 then
  begin
    FStrokeCache.Clear;
  end;

  FStrokeCache.Add(LKey, Result);
end;

function TD2DCanvas.EffectivePPI: Integer;
begin
  { 주의: 0 이면 초기화를 못 거친 것이다 — 그대로 두면 글자 크기가 0 이 되어 아무것도
    그려지지 않는다(빈 화면으로만 보여 원인을 짚기 어렵다). 96 으로 본다. }
  if FPPI <= 0 then
  begin
    Result := 96;
  end
  else
  begin
    Result := FPPI;
  end;
end;

function TD2DCanvas.ScaledPx(AValue: Integer): Integer;
begin
  Result := Round(AValue * EffectivePPI / 96 * FZoom);
end;

function TD2DCanvas.FontPx: Single;
begin
  Result := FFontSize * EffectivePPI / 72;
end;

function TD2DCanvas.FontKey: string;
begin
  { GetTextFormat 의 캐시 키와 같은 식 — 폰트명 + 크기(0.1pt 단위 반올림) + 볼드 + 이탤릭 + PPI.
    폰트 메트릭 캐시(FMetricsCache)와 히트테스트 레이아웃 캐시(GetLayout)가 이 키를 공유한다.
    주의: PPI 가 키에 들어가야 한다 — 모니터를 옮겨 배율이 바뀌면 같은 pt 라도 픽셀 크기가
    달라지는데, 키가 같으면 옛 배율로 만든 포맷을 그대로 돌려주어 글자만 옛 크기로 남는다. }
  var LPPI := EffectivePPI;
  if (FFontKey = '') or (FFontKeyPPI <> LPPI) then
  begin
    FFontKey := FFontFamily + ':' + IntToStr(Round(FFontSize * 10)) + ':' +
      IntToStr(if FFontBold then BoldWeight else 0) + ':' + IntToStr(Ord(FFontItalic)) + ':' + IntToStr(LPPI);
    FFontKeyHash := THashBobJenkins.GetHashValue(FFontKey);
    FFontKeyPPI := LPPI;
  end;

  Result := FFontKey;
end;

function TD2DCanvas.MakeLayoutKey(AKind: Char; AWidth, AHeight, AFlags, AUnderlinePos: Integer;
  const AText: string): TLayoutKey;
begin
  Result.Kind := AKind;
  Result.FontKey := FFontKey;
  Result.FontHash := FFontKeyHash;
  Result.Width := AWidth;
  Result.Height := AHeight;
  Result.Flags := AFlags;
  Result.UnderlinePos := AUnderlinePos;
  Result.Text := AText;
end;

function TD2DCanvas.ChosenFace: TFaceChoice;
begin
  Result := ChooseFace(FFontFamily, if FFontBold then BoldWeight else FW_NORMAL, FFontItalic);
end;

procedure TD2DCanvas.SetBoldWeight(AWeight: Integer);
begin
  inherited;
  FFontKey := '';
end;

function TD2DCanvas.GetTextFormat: IDWriteTextFormat;
var
  LKey: string;
  LSlot: Integer;
begin
  if GDWriteFactory = nil then
    Exit(nil);

  { 캐시 키: 폰트명 + 크기 + 볼드 + 이탤릭 — FontKey 로 통일(폰트 메트릭 캐시와 동일 식 공유) }
  LKey := FontKey;

  { 2슬롯 캐시 검색 }
  for var I := 0 to 1 do
  begin
    if FFormatKeys[I] = LKey then
    begin
      FFormatSlot := I;
      Exit(FFormatCache[I]);
    end;
  end;

  Result := nil;
  var LFace := ChosenFace;
  GDWriteFactory.CreateTextFormat(PWideChar(LFace.Family), nil,
    LFace.Weight, LFace.Style, LFace.Stretch,
    FontPx, 'ko-KR', Result);

  { 주의: <b>실패를 캐시하지 않는다.</b> 만들지 못하면 nil 인데, 그것을 슬롯에 넣으면 같은
    폰트키로 오는 <b>이후 모든 요청이 캐시 히트로 nil 을 돌려받는다</b> — 한 번의 실패가
    영구화된다. 그 상태에서 TextWidth 는 0 을 내고 DrawText 는 아무것도 그리지 않아,
    화면에는 <b>빈 칸</b>만 남는다(원인을 짚기 어려운 모양이다). 실패하면 캐시를 건드리지
    않고 그대로 돌려보내 다음 호출이 다시 시도하게 둔다. }
  if Result = nil then
  begin
    Exit;
  end;

  { 미사용 슬롯에 저장 }
  LSlot := 1 - FFormatSlot;
  FFormatCache[LSlot] := Result;
  FFormatKeys[LSlot] := LKey;
  FFormatSlot := LSlot;
end;

function TD2DCanvas.BindDC(ADC: HDC; const ARect: TRect): Boolean;
var
  LR: TRect;
begin
  FBound := False;

  { 주의: 불변식 강제(Important I-3b) — 오프스크린이 열린 채로 호출되면 안 된다.
    이 검사가 없으면 FDCTarget.BindDC 로 화면 DC 를 바인딩해 놓고 실제로는
    FTarget(=오프스크린)에 BeginDraw 를 호출하게 되어, 이번 프레임 전체가
    조용히 오프스크린으로 그려진다. }
  if FOffscreenTarget <> nil then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DBindDCOffscreenOpenIgnored), 'D2D');
    Result := False;
    Exit;
  end;

  { RenderTarget 이 이전 프레임의 디바이스 로스(BindDC/BeginDraw 실패)로 해제됐으면 재생성한다.
    이 재생성이 없으면 일시적 실패 한 번으로 이 캔버스가 영구 사망(이후 BeginDraw 모두 False). }
  if FTarget = nil then
  begin
    try
      RecreateRenderTarget;
    except
      FTarget := nil;
    end;
  end;

  Result := (FTarget <> nil) and (ADC <> 0);
  if not Result then
  begin
    Exit;
  end;

  { 주의: <b>DC 가 바뀌어도 캐시를 비우지 않는다.</b> 브러시는 DC 가 아니라 FDCTarget(같은 COM
    렌더타깃 객체)에 묶이고, BindDC 는 그 FDCTarget 에 표면(DC)만 다시 붙인다. 글자 폭·레이아웃은
    DWrite 객체라 DC 와 아예 무관하다. FDCTarget 이 실제로 재생성되는 디바이스 로스 때는
    RecreateRenderTarget 이 정리한다.
    VCL 더블 버퍼(TForm 이 켠다)는 그릴 때마다 메모리 DC 를 새로 만들므로, DC 가 바뀔 때
    비우면 <b>그리기마다</b> 캐시가 비워진다(리스트박스 2000항목 4.8ms 대 2.5ms). }

  LR := ARect;
  try
    { 주의: 화면 DC 바인딩은 FDCTarget 전용 — FTarget 이 오프스크린을 가리키는 중이면
      안 되지만(위에서 걸렀다), BindDC 자체는 항상 FDCTarget 대상이어야 한다. }
    Result := Succeeded(FDCTarget.BindDC(ADC, LR));
  except
    { Device lost / BindDC 실패 — FDCTarget/FTarget 해제하여 다음 paint에서 재생성 }
    FDCTarget := nil;
    FTarget := nil;
    FPrimaryTarget := nil;
    Result := False;
  end;

  FBound := Result;
end;

function TD2DCanvas.BeginDraw: Boolean;
begin
  { BindDC 와 동일한 오프스크린 불변식 — 무인자 경로로도 화면 프레임을 열 수 있으므로
    여기서도 막아야 한다. }
  if FOffscreenTarget <> nil then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DBeginDrawOffscreenOpenIgnored), 'D2D');
    Result := False;
    Exit;
  end;

  { 바인딩이 선행되지 않았으면 그릴 표면이 없다 — 조용히 건너뛴다(호출자는 False 로 프레임 스킵). }
  Result := FBound and (FTarget <> nil);
  if not Result then
  begin
    Exit;
  end;

  { 새 프레임 시작 — 이전 프레임의 미해제 클립/레이어가 남아 있지 않도록 초기화.
    주의: 레이어 풀(FLayerPool) 자체는 비우지 않는다 — 동일 FDCTarget 에 계속 묶인 채로
    프레임마다 재사용하는 것이 목적(브러시 캐시와 동일한 수명 규칙). }
  FClipStack.Clear;
  { 변환 스택도 클립 스택과 동일하게 새 프레임 시작 시 초기화 — 이전 프레임의 미해제
    변환이 이번 프레임으로 넘어오지 않도록 한다. }
  FTransformStack.Clear;
  SetLayerDepth(0);
  FPathCount := 0;   { 경로 버퍼도 프레임 경계에서 리셋 — 이전 프레임 잔여 경로가 섞이지 않게 }

  try
    if not FSharedFrame then
    begin
      FTarget.BeginDraw;
    end;
    ApplyAntialiasModes;
  except
    FDCTarget := nil;
    FTarget := nil;
    FPrimaryTarget := nil;
    FBound := False;
    Result := False;
  end;
end;

function TD2DCanvas.BeginDraw(ADC: HDC; const ARect: TRect): Boolean;
begin
  { 창 없는 플랫폼: 컨트롤의 Canvas.Handle 은 그리는 동안 폼 프레임을 뜻한다 — DC 대신 그 프레임에 얹힌다
    (TCustomControl.BeginD2DPaint 와 같은 길). Paint 에서 BeginDraw(Canvas.Handle, ...) 로 그리는 컨트롤용. }
  var LFrame: IUnknown;
  var LTarget: ID2D1RenderTarget;
  if Vcl.Graphics.PaintFrameFor(ADC, LFrame) and Supports(LFrame, ID2D1RenderTarget, LTarget) then
  begin
    var LBase: TD2D1Matrix3x2F;
    LTarget.GetTransform(LBase);
    AttachSharedFrame(LTarget, LBase);
    Exit(BeginDraw);
  end;
  Result := BindDC(ADC, ARect) and BeginDraw;
end;

function TD2DCanvas.BeginDraw(ACanvas: Vcl.Graphics.TCanvas; const ARect: TRect): Boolean;
begin
  Result := BeginDraw(TContextCanvas(ACanvas).DeviceContext, ARect);
end;

procedure TD2DCanvas.EndDraw;
var
  LHR: HRESULT;
begin
  { 주의: 불변식 강제(Important I-3b) — 오프스크린이 열린 채로 호출되면 안 된다.
    이 검사가 없으면 FTarget(=오프스크린)에 EndDraw 를 호출해 오프스크린을
    조기 종료시키고, 화면 타깃은 결코 EndDraw 되지 않는다. }
  if FOffscreenTarget <> nil then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DEndDrawOffscreenOpenIgnored), 'D2D');
    Exit;
  end;

  if FTarget <> nil then
  begin
    { Push/Pop 사이 예외로 미해제된 클립·레이어를 방어적으로 모두 pop — D2D 는 EndDraw
      시점에 스택이 비어 있어야 하며, 불균형 시 다음 프레임이 깨진다.
      주의: 종류에 맞는 Pop 을 불러야 한다(PopAxisAlignedClip vs PopLayer) — PopClip 경유. }
    while FClipStack.Count > 0 do
    begin
      PopClip;
    end;

    { 미해제 변환도 되감는다 — 남으면 다음 프레임이 회전/이동된 상태로 시작한다. }
    if FTransformStack.Count > 0 then
    begin
      TLog.Instance.Warn(SRes(@SDirect2DEndDrawUnreleasedTransformFormat, [FTransformStack.Count]), 'D2D');

      while FTransformStack.Count > 0 do
      begin
        PopTransform;
      end;
    end;

    { 주의: 덧그리기는 <b>같은 프레임</b>에 싣는다(<see cref="BeforeEndDraw"/>). 먼저 비워 두고
      부른다 — 그 안에서 다시 EndDraw 에 닿아도 두 번 돌지 않는다. }
    if Assigned(FBeforeEndDraw) then
    begin
      var LHook := FBeforeEndDraw;
      FBeforeEndDraw := nil;

      { 주의: 덧그리기(앱의 OnAfterPaint)가 예외를 내도 프레임은 닫는다. 여기서 그대로 올리면 EndDraw 가 불리지
        않아 렌더타깃이 그리는 중으로 남고, 그 컨트롤은 다음 프레임부터 그려지지 않는다. 예외는 붙들어 두었다가
        프레임을 닫은 뒤에 다시 올린다. }
      try
        LHook();
      except
        FPendingHookError := TObject(AcquireExceptionObject);
      end;

      { 덧그리기가 남긴 클립·변환도 되감는다 — 위와 같은 까닭. }
      while FClipStack.Count > 0 do
      begin
        PopClip;
      end;

      while FTransformStack.Count > 0 do
      begin
        PopTransform;
      end;
    end;

    if FSharedFrame then
    begin
      LHR := S_OK;   { 프레임은 연 쪽이 닫는다 }
    end
    else
    begin
      LHR := FTarget.EndDraw;
    end;
    { 주의: 실패를 <b>한 번은</b> 남긴다 — EndDraw 가 실패하면 그 프레임 전체가 화면에 나가지 않는데,
      조용히 버리면 원인을 찾을 길이 없다(D2DERR_WRONG_RESOURCE_DOMAIN 등). 매 프레임 남기면
      로그가 넘치므로 프로세스당 한 번만. 다시 만들기(RECREATE_TARGET)는 아래에서 처리하는 정상 경로다. }
    if (LHR <> S_OK) and (LHR <> HRESULT($8899000C)) and not GD2DEndDrawFailLogged then
    begin
      GD2DEndDrawFailLogged := True;
      TLog.Instance.Warn(SRes(@SDirect2DEndDrawFailedFormat, [Cardinal(LHR)]), 'D2D');
    end;

    if LHR = HRESULT($8899000C) {D2DERR_RECREATE_TARGET} then
    begin
      { GPU 리셋/디바이스 손실 — RenderTarget 재생성(디바이스 종속 캐시 정리는 RecreateRenderTarget 이 수행) }
      FTarget := nil;
      { 재생성된 타깃에는 아직 어떤 DC 도 붙어 있지 않다 — 바인딩 표시를 내려야
        다음 무인자 BeginDraw 가 "바인딩된 줄 알고" 허공에 프레임을 열지 않는다. }
      FBound := False;
      RecreateRenderTarget;

      Inc(FLostFrames);
      if (FLostFrames <= 3) and Assigned(FOnFrameLost) then
      begin
        FOnFrameLost;
      end;
    end
    else
    if LHR = S_OK then
    begin
      FLostFrames := 0;
    end;
  end;

  if Assigned(FAfterEndDraw) then
  begin
    var LAfter: TThreadMethod := FAfterEndDraw;
    FAfterEndDraw := nil;
    LAfter();
  end;

  if FPendingHookError <> nil then
  begin
    var LError := FPendingHookError;
    FPendingHookError := nil;
    raise LError;
  end;
end;

{ ---- 백엔드 중립 API (TCanvasBase 구현) ---- }

function TD2DCanvas.GetBrushArgb(const AColor: TColorArgb): ID2D1SolidColorBrush;
begin
  { ARGB 를 (TColor, 알파)로 풀어 기존 GetBrush 에 위임 — 브러시 캐시를 정수 경로와
    공유하기 위해서다. 알파는 255 단계 ↔ Single 왕복이라 값이 변하지 않는다. }
  Result := GetBrush(AColor.ToColor, AColor.AlphaF);
end;

procedure TD2DCanvas.Clear(const AColor: TColorArgb);
begin
  if FTarget = nil then
  begin
    Exit;
  end;

  { 주의: Clear 는 브러시를 거치지 않아 GlobalAlpha 가 먹지 않는다 — 그대로 두면 컨트롤을
    반투명하게 만들어도 배경만 또렷이 남아 아무것도 흐려지지 않는다. 대상이 불투명
    표면이라 알파를 그냥 실으면 검게 나오므로, 뒤에 있을 색과 미리 섞어 칠한다.
    FadeBaseColor 를 지정하지 않았으면(clNone) 그대로 칠한다. }
  if (FGlobalAlpha < 1) and (FFadeBaseColor <> clNone) then
  begin
    Drawn^.Clear(D2DColor(LerpColor(FFadeBaseColor, AColor.ToColor, FGlobalAlpha),
      AColor.AlphaF));

    Exit;
  end;

  Drawn^.Clear(D2DColor(AColor.ToColor, AColor.AlphaF));
end;

procedure TD2DCanvas.FillRect(const ARect: TRectF; const AColor: TColorArgb);
begin
  var LBrush := GetBrushArgb(AColor);
  { 다른 프리미티브와 동일하게 FTarget nil 검사 — 중첩 device-loss 로
    FTarget 가 nil 이어도 LBrush 가 non-nil 일 수 있어 AV 방어 필요 }
  if (FTarget <> nil) and (LBrush <> nil) then
  begin
    Drawn^.FillRectangle(D2DRectF(ARect), LBrush);
  end;
end;

procedure TD2DCanvas.StrokeRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single);
begin
  var LBrush := GetBrushArgb(AColor);
  if (FTarget <> nil) and (LBrush <> nil) then
  begin
    Drawn^.DrawRectangle(D2DRectF(ARect), LBrush, AWidth);
  end;
end;

procedure TD2DCanvas.DrawLine(AX1, AY1, AX2, AY2: Single; const AColor: TColorArgb; AWidth: Single);
begin
  var LBrush := GetBrushArgb(AColor);
  if (FTarget <> nil) and (LBrush <> nil) then
  begin
    { 주의: 정수 오버로드와 달리 0.5px 픽셀 중심 오프셋을 넣지 않는다 — 소수 좌표를 직접
      계산해 넘기는 호출자(차트 축·데이터 좌표)가 반 픽셀 밀리면 안 된다. }
    Drawn^.DrawLine(D2DPointF(AX1, AY1), D2DPointF(AX2, AY2), LBrush, AWidth);
  end;
end;

procedure TD2DCanvas.FillCircle(ACX, ACY, AR: Single; const AColor: TColorArgb);
var
  LE: TD2D1Ellipse;
begin
  var LBrush := GetBrushArgb(AColor);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  LE.point := D2DPointF(ACX, ACY);
  LE.radiusX := AR;
  LE.radiusY := AR;
  Drawn^.FillEllipse(LE, LBrush);
end;

procedure TD2DCanvas.DrawRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single);
begin
  StrokeRect(ARect, AColor, AWidth);
end;

procedure TD2DCanvas.FillRoundRect(const ARect: TRectF; ARadius: Single; const AColor: TColorArgb);
var
  LRR: TD2D1RoundedRect;
begin
  if GD2DSquareCorners and (ARadius * 2 < Min(ARect.Width, ARect.Height) - 1) then
    ARadius := 0; // flat: 모서리만 각지게(원·알약 모양은 그대로)
  var LBrush := GetBrushArgb(AColor);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  LRR.rect := D2DRectF(ARect);
  LRR.radiusX := ARadius;
  LRR.radiusY := ARadius;
  Drawn^.FillRoundedRectangle(LRR, LBrush);
end;

procedure TD2DCanvas.DrawRoundRectOutline(const ARect: TRectF; ARadius: Single;
  const AColor: TColorArgb; AWidth: Single);
var
  LRR: TD2D1RoundedRect;
begin
  if GD2DSquareCorners and (ARadius * 2 < Min(ARect.Width, ARect.Height) - 1) then
    ARadius := 0; // flat: 모서리만 각지게(원·알약 모양은 그대로)
  var LBrush := GetBrushArgb(AColor);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  // 정수판과 달리 반 획 인셋을 하지 않는다 — 실수 좌표를 주는 쪽이 획의 자리를 정한다.
  LRR.rect := D2DRectF(ARect);
  LRR.radiusX := ARadius;
  LRR.radiusY := ARadius;
  Drawn^.DrawRoundedRectangle(LRR, LBrush, AWidth);
end;

procedure TD2DCanvas.FillEllipse(const ARect: TRectF; const AColor: TColorArgb);
var
  LE: TD2D1Ellipse;
begin
  var LBrush := GetBrushArgb(AColor);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  LE.point := D2DPointF((ARect.Left + ARect.Right) * 0.5, (ARect.Top + ARect.Bottom) * 0.5);
  LE.radiusX := ARect.Width * 0.5;
  LE.radiusY := ARect.Height * 0.5;
  Drawn^.FillEllipse(LE, LBrush);
end;

procedure TD2DCanvas.DrawEllipse(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single);
var
  LE: TD2D1Ellipse;
begin
  var LBrush := GetBrushArgb(AColor);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  LE.point := D2DPointF((ARect.Left + ARect.Right) * 0.5, (ARect.Top + ARect.Bottom) * 0.5);
  LE.radiusX := ARect.Width * 0.5;
  LE.radiusY := ARect.Height * 0.5;
  Drawn^.DrawEllipse(LE, LBrush, AWidth);
end;

procedure TD2DCanvas.SetGradient2Stops(const AColor1, AColor2: TColorArgb);
begin
  { M-2 와 동일 — 생성자에서 길이 2로 확정된 스크래치에 원소만 덮어써 할당을 없앤다. }
  FGradient2Stops[0].Color := AColor1.ToColor;
  FGradient2Stops[0].Alpha := AColor1.AlphaF;
  FGradient2Stops[0].Offset := 0.0;
  FGradient2Stops[1].Color := AColor2.ToColor;
  FGradient2Stops[1].Alpha := AColor2.AlphaF;
  FGradient2Stops[1].Offset := 1.0;
end;

procedure TD2DCanvas.FillRectGradient(const ARect: TRectF; const AColor1, AColor2: TColorArgb;
  AVertical: Boolean);
begin
  SetGradient2Stops(AColor1, AColor2);

  var LBrush := GetLinearGradientBrush(FGradient2Stops);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  { 축 끝점을 사각형에서 직접 계산한다 — 정수 경로의 GradientEndpoints(각도 기반)를
    쓰지 않는 이유는 TRect 를 받기 때문이며, 두 색 세로/가로는 각도로 되돌릴 필요가 없다. }
  if AVertical then
  begin
    LBrush.SetStartPoint(D2DPointF(ARect.Left, ARect.Top));
    LBrush.SetEndPoint(D2DPointF(ARect.Left, ARect.Bottom));
  end
  else
  begin
    LBrush.SetStartPoint(D2DPointF(ARect.Left, ARect.Top));
    LBrush.SetEndPoint(D2DPointF(ARect.Right, ARect.Top));
  end;

  Drawn^.FillRectangle(D2DRectF(ARect), LBrush);
end;

procedure TD2DCanvas.FillPathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF;
  AVertical: Boolean);
begin
  if FTarget = nil then
  begin
    Exit;
  end;

  var LGeometry := BuildPathGeometry;   { 지역 — 메서드 종료 시 release }
  if LGeometry = nil then
  begin
    Exit;
  end;

  SetGradient2Stops(AColor1, AColor2);

  var LBrush := GetLinearGradientBrush(FGradient2Stops);
  if LBrush = nil then
  begin
    Exit;
  end;

  if AVertical then
  begin
    LBrush.SetStartPoint(D2DPointF(ABounds.Left, ABounds.Top));
    LBrush.SetEndPoint(D2DPointF(ABounds.Left, ABounds.Bottom));
  end
  else
  begin
    LBrush.SetStartPoint(D2DPointF(ABounds.Left, ABounds.Top));
    LBrush.SetEndPoint(D2DPointF(ABounds.Right, ABounds.Top));
  end;

  Drawn^.FillGeometry(LGeometry, LBrush, nil);
end;

procedure TD2DCanvas.PushPathCmd(const ACmd: TPathCmd);
begin
  if FPathCount >= Length(FPathCmds) then
  begin
    SetLength(FPathCmds, Max(16, FPathCount * 2));
  end;

  FPathCmds[FPathCount] := ACmd;
  Inc(FPathCount);
end;

procedure TD2DCanvas.BeginPath;
begin
  { 명령만 버퍼링한다 — 지오메트리는 Fill/Stroke 시점에 지역으로 생성·소멸(필드 캐시 금지). }
  FPathCount := 0;
end;

procedure TD2DCanvas.MoveTo(AX, AY: Single);
begin
  var LCmd := Default(TPathCmd);
  LCmd.Kind := pckMove;
  LCmd.X := AX;
  LCmd.Y := AY;
  PushPathCmd(LCmd);
end;

procedure TD2DCanvas.LineTo(AX, AY: Single);
begin
  var LCmd := Default(TPathCmd);
  LCmd.Kind := pckLine;
  LCmd.X := AX;
  LCmd.Y := AY;
  PushPathCmd(LCmd);
end;

procedure TD2DCanvas.BezierTo(ACX1, ACY1, ACX2, ACY2, AX, AY: Single);
begin
  var LCmd := Default(TPathCmd);
  LCmd.Kind := pckBezier;
  LCmd.CX1 := ACX1;
  LCmd.CY1 := ACY1;
  LCmd.CX2 := ACX2;
  LCmd.CY2 := ACY2;
  LCmd.X := AX;
  LCmd.Y := AY;
  PushPathCmd(LCmd);
end;

procedure TD2DCanvas.PathArc(ACx, ACy, AR: Single; AStartRad, ASweepRad: Single);
begin
  var LCmd := Default(TPathCmd);
  LCmd.Kind := pckArc;
  LCmd.X := ACx;
  LCmd.Y := ACy;
  LCmd.ArcR := AR;
  LCmd.ArcStart := AStartRad;
  LCmd.ArcSweep := ASweepRad;
  PushPathCmd(LCmd);
end;

procedure TD2DCanvas.ClosePath;
begin
  var LCmd := Default(TPathCmd);
  LCmd.Kind := pckClose;
  PushPathCmd(LCmd);
end;

function TD2DCanvas.BuildPathGeometry: ID2D1PathGeometry;
begin
  Result := nil;
  if (GD2DFactory = nil) or (FPathCount = 0) then
  begin
    Exit;
  end;

  if not Succeeded(GD2DFactory.CreatePathGeometry(Result)) then
  begin
    Result := nil;
    Exit;
  end;

  var LSink: ID2D1GeometrySink := nil;
  if not Succeeded(Result.Open(LSink)) then
  begin
    Result := nil;
    Exit;
  end;

  var LFigureOpen := False;
  for var I := 0 to FPathCount - 1 do
  begin
    var LCmd := FPathCmds[I];
    case LCmd.Kind of
      pckMove:
        begin
          if LFigureOpen then
          begin
            LSink.EndFigure(D2D1_FIGURE_END_OPEN);
          end;

          LSink.BeginFigure(D2DPointF(LCmd.X, LCmd.Y), D2D1_FIGURE_BEGIN_FILLED);
          LFigureOpen := True;
        end;

      pckLine:
        begin
          if LFigureOpen then
          begin
            LSink.AddLine(D2DPointF(LCmd.X, LCmd.Y));
          end;
        end;

      pckBezier:
        begin
          if LFigureOpen then
          begin
            var LBezier: TD2D1BezierSegment;
            LBezier.point1 := D2DPointF(LCmd.CX1, LCmd.CY1);
            LBezier.point2 := D2DPointF(LCmd.CX2, LCmd.CY2);
            LBezier.point3 := D2DPointF(LCmd.X, LCmd.Y);
            LSink.AddBezier(LBezier);
          end;
        end;

      pckArc:
        begin
          { 시작점(중심+반지름·시작각) — 경로 진행 중이면 직선으로 잇고, 없으면 figure 시작.
            표준 cos/sin 이 y-아래 화면좌표에서 곧 시계방향 양수 규약이 된다. }
          var LSx := LCmd.X + LCmd.ArcR * Cos(LCmd.ArcStart);
          var LSy := LCmd.Y + LCmd.ArcR * Sin(LCmd.ArcStart);
          if LFigureOpen then
          begin
            LSink.AddLine(D2DPointF(LSx, LSy));
          end
          else
          begin
            LSink.BeginFigure(D2DPointF(LSx, LSy), D2D1_FIGURE_BEGIN_FILLED);
            LFigureOpen := True;
          end;

          { |sweep| 을 ≤π/2 조각으로 분할 — ArcSegment 의 large-arc 모호성 제거(항상 SMALL) }
          var LRemain := LCmd.ArcSweep;
          if LRemain > 2 * Pi then
          begin
            LRemain := 2 * Pi;
          end;

          if LRemain < -2 * Pi then
          begin
            LRemain := -2 * Pi;
          end;

          var LAngle := LCmd.ArcStart;
          while Abs(LRemain) > 1E-6 do
          begin
            var LStep := LRemain;
            if LStep > Pi / 2 then
            begin
              LStep := Pi / 2;
            end;

            if LStep < -Pi / 2 then
            begin
              LStep := -Pi / 2;
            end;

            LAngle := LAngle + LStep;
            LRemain := LRemain - LStep;

            var LSeg: TD2D1ArcSegment;
            LSeg.point := D2DPointF(LCmd.X + LCmd.ArcR * Cos(LAngle),
              LCmd.Y + LCmd.ArcR * Sin(LAngle));
            LSeg.size := D2D1SizeF(LCmd.ArcR, LCmd.ArcR);
            LSeg.rotationAngle := 0;
            if LStep >= 0 then
            begin
              LSeg.sweepDirection := D2D1_SWEEP_DIRECTION_CLOCKWISE;
            end
            else
            begin
              LSeg.sweepDirection := D2D1_SWEEP_DIRECTION_COUNTER_CLOCKWISE;
            end;

            LSeg.arcSize := D2D1_ARC_SIZE_SMALL;
            LSink.AddArc(LSeg);
          end;
        end;

      pckClose:
        begin
          if LFigureOpen then
          begin
            LSink.EndFigure(D2D1_FIGURE_END_CLOSED);
            LFigureOpen := False;
          end;
        end;
    end;
  end;

  if LFigureOpen then
  begin
    LSink.EndFigure(D2D1_FIGURE_END_OPEN);
  end;

  LSink.Close;
end;

procedure TD2DCanvas.FillPath(const AColor: TColorArgb);
begin
  var LBrush := GetBrushArgb(AColor);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  var LGeometry := BuildPathGeometry;   { 지역 — 메서드 종료 시 release }
  if LGeometry <> nil then
  begin
    Drawn^.FillGeometry(LGeometry, LBrush);
  end;
end;

procedure TD2DCanvas.StrokePath(const AColor: TColorArgb; AWidth: Single);
begin
  var LBrush := GetBrushArgb(AColor);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  var LGeometry := BuildPathGeometry;
  if LGeometry <> nil then
  begin
    Drawn^.DrawGeometry(LGeometry, LBrush, AWidth);
  end;
end;

procedure TD2DCanvas.StrokePathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF;
  AVertical: Boolean; AWidth: Single);
begin
  if FTarget = nil then
  begin
    Exit;
  end;

  var LGeometry := BuildPathGeometry;
  if LGeometry = nil then
  begin
    Exit;
  end;

  SetGradient2Stops(AColor1, AColor2);

  var LBrush := GetLinearGradientBrush(FGradient2Stops);
  if LBrush = nil then
  begin
    Exit;
  end;

  if AVertical then
  begin
    LBrush.SetStartPoint(D2DPointF(ABounds.Left, ABounds.Top));
    LBrush.SetEndPoint(D2DPointF(ABounds.Left, ABounds.Bottom));
  end
  else
  begin
    LBrush.SetStartPoint(D2DPointF(ABounds.Left, ABounds.Top));
    LBrush.SetEndPoint(D2DPointF(ABounds.Right, ABounds.Top));
  end;

  Drawn^.DrawGeometry(LGeometry, LBrush, AWidth);
end;

procedure TD2DCanvas.StrokePathDashed(const AColor: TColorArgb; AWidth: Single; ADotted: Boolean);
begin
  var LBrush := GetBrushArgb(AColor);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  var LGeometry := BuildPathGeometry;
  if LGeometry = nil then
  begin
    Exit;
  end;

  { 대시 패턴은 기존 스트로크 스타일 캐시(FStrokeCache)를 그대로 쓴다 — 파선/점선 전용
    class var 를 새로 두면 같은 자원을 두 곳에서 관리하게 된다. }
  var LStroke: TStrokeStyle;
  if ADotted then
  begin
    LStroke := DashStroke([1, 2]);
  end
  else
  begin
    LStroke := DashStroke([4, 3]);
  end;

  Drawn^.DrawGeometry(LGeometry, LBrush, AWidth, GetStrokeStyle(LStroke));
end;

function TD2DCanvas.PathGeometry: ID2D1PathGeometry;
begin
  Result := BuildPathGeometry;
end;

procedure TD2DCanvas.StrokePathEx(const AColor: TColorArgb; AWidth: Single;
  const AStroke: TStrokeStyle);
begin
  var LBrush := GetBrushArgb(AColor);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  var LGeometry := BuildPathGeometry;
  if LGeometry <> nil then
  begin
    Drawn^.DrawGeometry(LGeometry, LBrush, AWidth, GetStrokeStyle(AStroke));
  end;
end;

function TD2DCanvas.MeasureText(const AText: string): TSizeF;
begin
  Result := TSizeF.Create(0, 0);

  var LLayout := GetLayout(AText, NOWRAP_WIDTH);
  if LLayout = nil then
  begin
    Exit;
  end;

  var LMetrics: TDwriteTextMetrics;
  if Succeeded(LLayout.GetMetrics(LMetrics)) then
  begin
    Result := TSizeF.Create(LMetrics.width, LMetrics.height);
  end;
end;

function TD2DCanvas.MeasureCharWidths(const AText: string): TArray<Single>;
begin
  var LLen := Length(AText);
  SetLength(Result, LLen);
  if LLen = 0 then
  begin
    Exit;
  end;

  { 주의: 레이아웃을 <b>한 번만</b> 만든다. 줄바꿈 없이(NOWRAP_WIDTH) 한 줄로 흘려야
    글자 좌표가 곧 누적 폭이 된다 — 줄이 접히면 두 번째 줄부터 X 가 0 으로 되돌아간다. }
  var LLayout := GetLayout(AText, NOWRAP_WIDTH);
  if LLayout = nil then
  begin
    // 레이아웃을 못 만들면 기반 구현(느리지만 맞는 길)으로 물러난다.
    Result := inherited MeasureCharWidths(AText);
    Exit;
  end;

  var LX: Single;
  var LY: Single;
  var LHM: DWRITE_HIT_TEST_METRICS;
  for var I := 0 to LLen - 1 do
  begin
    { trailing=True 는 그 글자의 <b>뒤쪽</b> 모서리다 — 곧 처음부터 그 글자까지의 폭이다.
      대리 쌍·결합 문자는 앞뒤 원소가 같은 값이 되는데, GDI 의 GetTextExtentExPoint 도
      WideChar 하나에 원소 하나였으므로 호출부가 기대하는 모양과 같다. }
    if Succeeded(LLayout.HitTestTextPosition(I, True, LX, LY, LHM)) then
    begin
      Result[I] := LX;
    end
    else
    if I > 0 then
    begin
      Result[I] := Result[I - 1];   // 실패한 글자는 폭 0 으로 본다(단조 증가를 깨지 않는다)
    end;
  end;
end;

procedure TD2DCanvas.DrawText(const AText: string; AX, AY: Single; const AColor: TColorArgb;
  AAlign: TAlignment; AAngle: Single);
begin
  var LBrush := GetBrushArgb(AColor);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  { 주의: 정수 오버로드와 달리 '&' 를 가속키로 해석하지 않는다 — 차트 라벨·축 눈금에는
    데이터 문자열이 그대로 들어오므로 '&' 를 삼키면 안 된다. }
  var LLayout := GetLayout(AText, NOWRAP_WIDTH);
  if LLayout = nil then
  begin
    Exit;
  end;

  var LX := AX;
  if AAlign <> taLeftJustify then
  begin
    var LMetrics: TDwriteTextMetrics;
    if Succeeded(LLayout.GetMetrics(LMetrics)) then
    begin
      if AAlign = taCenter then
      begin
        LX := AX - LMetrics.width * 0.5;
      end
      else
      begin
        LX := AX - LMetrics.width;
      end;
    end;
  end;

  if AAngle <> 0 then
  begin
    { (AX, AY) 를 고정점으로 회전 — 축 라벨 회전용. PushTransform 경유라 이미 걸려 있는
      변환(스크롤 이동 등) 위에 곱해지며 PopTransform 으로 정확히 되돌아간다. }
    RotateAround(Round(AX), Round(AY), AAngle);
  end;

  Drawn^.DrawTextLayout(D2DPointF(LX, AY), LLayout, LBrush, D2D_DRAW_TEXT_COLOR_FONT);

  if AAngle <> 0 then
  begin
    PopTransform;
  end;
end;

procedure TD2DCanvas.PushClip(const ARect: TRectF);
begin
  if FTarget = nil then
  begin
    { 주의: 아무것도 push 하지 않았어도 스택엔 넣는다 — 정수 오버로드와 동일한 규약. }
    FClipStack.Push(ckNone);
    Exit;
  end;

  Drawn^.PushAxisAlignedClip(D2DRectF(ARect), D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
  FClipStack.Push(ckAxisAligned);
end;

{ 주의: <b>어떤 형식으로 받든 BGRA32 · 미리 곱한 알파로 정규화한다.</b> D2D 가 그 형식을
  원하고, 여기서 한 번 맞춰 두면 타깃이 바뀌어 비트맵을 다시 만들 때 변환을 되풀이하지
  않는다.

  주의: <b>계약은 곱하지 않은 알파</b>다 — 부르는 쪽은 보통 VCL 비트맵을 넘기고 그것은
  곱해져 있지 않다. 곱하는 일을 부르는 쪽에 떠넘기면 <b>반투명 가장자리가 검게</b>
  나오는 것으로 나타나는데, 원인을 알기 어렵다. }
function TD2DCanvas.CreateImage(AWidth, AHeight: Integer; APixels: PByte;
  AStride: Integer; AFormat: TCanvasPixelFormat): TCanvasImage;
begin
  Result := 0;

  if (AWidth <= 0) or (AHeight <= 0) or (APixels = nil) then
  begin
    Exit;
  end;

  var LSlot := Default(TD2DImageSlot);
  LSlot.Width := AWidth;
  LSlot.Height := AHeight;
  SetLength(LSlot.Pixels, AWidth * AHeight * 4);

  for var Y := 0 to AHeight - 1 do
  begin
    var LSrc := APixels;
    Inc(LSrc, NativeInt(AStride) * Y);

    var LDst := Y * AWidth * 4;

    for var X := 0 to AWidth - 1 do
    begin
      var LB: Byte := 0;
      var LG: Byte := 0;
      var LR: Byte := 0;
      var LA: Byte := 255;

      case AFormat of
        scpfBgra32, scpfPBgra32:
          begin
            LB := LSrc^; Inc(LSrc);
            LG := LSrc^; Inc(LSrc);
            LR := LSrc^; Inc(LSrc);
            LA := LSrc^; Inc(LSrc);
          end;
        scpfRgba32:
          begin
            LR := LSrc^; Inc(LSrc);
            LG := LSrc^; Inc(LSrc);
            LB := LSrc^; Inc(LSrc);
            LA := LSrc^; Inc(LSrc);
          end;
        scpfBgr24:
          begin
            LB := LSrc^; Inc(LSrc);
            LG := LSrc^; Inc(LSrc);
            LR := LSrc^; Inc(LSrc);
          end;
        scpfRgb24:
          begin
            LR := LSrc^; Inc(LSrc);
            LG := LSrc^; Inc(LSrc);
            LB := LSrc^; Inc(LSrc);
          end;
        scpfGray8:
          begin
            LB := LSrc^;
            LG := LB;
            LR := LB;
            Inc(LSrc);
          end;
        { 넷째 바이트는 읽지 않는다 — LA 는 위에서 255 로 시작한다. }
        scpfBgrx32:
          begin
            LB := LSrc^; Inc(LSrc);
            LG := LSrc^; Inc(LSrc);
            LR := LSrc^; Inc(LSrc);
            Inc(LSrc);
          end;
      end;

      { 주의: PBGRA 는 <b>이미 곱해져</b> 있다 — 또 곱하면 반투명이 어두워진다. }
      if (LA <> 255) and (AFormat <> scpfPBgra32) then
      begin
        LB := (LB * LA + 127) div 255;
        LG := (LG * LA + 127) div 255;
        LR := (LR * LA + 127) div 255;
      end;

      LSlot.Pixels[LDst] := LB;
      LSlot.Pixels[LDst + 1] := LG;
      LSlot.Pixels[LDst + 2] := LR;
      LSlot.Pixels[LDst + 3] := LA;
      Inc(LDst, 4);
    end;
  end;

  FImages.Add(LSlot);

  { 손잡이는 1부터 — 0 이 「없음」이다. }
  Result := FImages.Count;
end;

procedure TD2DCanvas.ReleaseImage(AImage: TCanvasImage);
begin
  if (AImage <= 0) or (AImage > FImages.Count) then
  begin
    Exit;
  end;

  { 주의: 칸을 지우지 않고 <b>비운다</b> — 지우면 뒤 손잡이가 밀려 남이 쥔 번호가
    다른 그림을 가리킨다. }
  var LSlot := FImages[AImage - 1];
  LSlot.Pixels := nil;
  LSlot.Bitmap := nil;
  LSlot.Reduced := nil;
  LSlot.Target := nil;
  LSlot.Width := 0;
  LSlot.Height := 0;
  FImages[AImage - 1] := LSlot;
end;

procedure TD2DCanvas.DrawImage(AImage: TCanvasImage; const ARect: TRectF;
  AOpacity: Single; ASmooth: Boolean);
begin
  if (FTarget = nil) or (AImage <= 0) or (AImage > FImages.Count) then
  begin
    Exit;
  end;

  var LSlot := FImages[AImage - 1];
  if (LSlot.Width <= 0) or (Length(LSlot.Pixels) = 0) then
  begin
    Exit;
  end;

  { 주의: 비트맵은 <b>만든 타깃에 매인다</b>. 오프스크린으로 갈아탔거나 장치를 잃어
    타깃이 바뀌었으면 그대로 쓰면 안 된다 — 조용히 안 그려지거나 죽는다. }
  if LSlot.Target <> FTarget then
  begin
    LSlot.Bitmap := nil;
    LSlot.Reduced := nil;
    LSlot.Target := FTarget;
  end;

  var LProps: TD2D1BitmapProperties;
  LProps.pixelFormat := D2D1PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM,
    D2D1_ALPHA_MODE_PREMULTIPLIED);
  LProps.dpiX := 96;
  LProps.dpiY := 96;

  { 절반 미만으로 줄이면 반씩 줄인 단계를 만들어 두고 그것을 그린다 — 크기가 조금씩 바뀌는 동안에는 같은 단계다. }
  var LBitmap: ID2D1Bitmap := nil;
  var LNewWidth, LNewHeight: Integer;
  if ASmooth and ReducedSize(FTarget, LSlot.Width, LSlot.Height, ARect.Width, ARect.Height, True, LNewWidth,
    LNewHeight) then
  begin
    if (LSlot.Reduced = nil) or (LSlot.ReducedWidth <> LNewWidth) or (LSlot.ReducedHeight <> LNewHeight) then
    begin
      LSlot.Reduced := nil;
      var LPixels := ReducedPixels(@LSlot.Pixels[0], LSlot.Width * 4, LSlot.Width, LSlot.Height, LNewWidth, LNewHeight);
      if (LPixels <> nil) and Succeeded(NewBitmap(LNewWidth, LNewHeight, @LPixels[0], LNewWidth * 4, LProps, LBitmap)) then
      begin
        LSlot.Reduced := LBitmap;
        LSlot.ReducedWidth := LNewWidth;
        LSlot.ReducedHeight := LNewHeight;
      end;
    end;

    LBitmap := LSlot.Reduced;
  end;

  if LBitmap = nil then
  begin
    if LSlot.Bitmap = nil then
    begin
      if not Succeeded(NewBitmap(LSlot.Width, LSlot.Height,
        @LSlot.Pixels[0], LSlot.Width * 4, LProps, LBitmap)) then
      begin
        Exit;
      end;

      LSlot.Bitmap := LBitmap;
    end;

    LBitmap := LSlot.Bitmap;
  end;
  FImages[AImage - 1] := LSlot;

  var LMode := D2D1_BITMAP_INTERPOLATION_MODE_NEAREST_NEIGHBOR;
  if ASmooth then
  begin
    LMode := D2D1_BITMAP_INTERPOLATION_MODE_LINEAR;
  end;

  var LDest := D2DRectF(ARect);
  Drawn^.DrawBitmap(LBitmap, @LDest, AOpacity, LMode, nil);
end;

procedure TD2DCanvas.DrawPixels(const ARect: TRectF; const ARgba: TArray<TColorArgb>;
  AGridW, AGridH: Integer; ASmooth: Boolean);
begin
  if (FTarget = nil) or (AGridW <= 0) or (AGridH <= 0)
    or (Length(ARgba) < AGridW * AGridH) then
  begin
    Exit;
  end;

  { TColorArgb($AARRGGBB) DWORD 는 little-endian 메모리에서 BGRA 바이트 순 = B8G8R8A8 그대로.
    주의: 반투명 입력은 premultiplied 전제(불투명이면 무관). }
  var LProps: TD2D1BitmapProperties;
  LProps.pixelFormat := D2D1PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED);
  LProps.dpiX := 96;
  LProps.dpiY := 96;

  var LBitmap: ID2D1Bitmap := nil;
  if not Succeeded(NewBitmapFor(ARect, ASmooth, AGridW, AGridH, @ARgba[0],
    AGridW * SizeOf(TColorArgb), LProps, LBitmap)) then
  begin
    Exit;
  end;

  var LMode := D2D1_BITMAP_INTERPOLATION_MODE_NEAREST_NEIGHBOR;
  if ASmooth then
  begin
    LMode := D2D1_BITMAP_INTERPOLATION_MODE_LINEAR;
  end;

  var LDest := D2DRectF(ARect);
  Drawn^.DrawBitmap(LBitmap, @LDest, 1.0, LMode, nil);
end;

{ ---- 영역 채우기 ---- }

procedure TD2DCanvas.FillRect(const ARect: TRect; AColor: TColor; AAlpha: Single);
begin
  FillRect(TRectF(ARect), ToArgb(AColor, AAlpha));
end;

procedure TD2DCanvas.FillRoundRect(const ARect: TRect; ARadius: Integer;
  AColor: TColor; AAlpha: Single);
var
  LBrush: ID2D1SolidColorBrush;
  LRR: TD2D1RoundedRect;
begin
  if GD2DSquareCorners and (ARadius * 2 < Min(ARect.Width, ARect.Height) - 1) then
    ARadius := 0; // flat: 모서리만 각지게(원·알약 모양은 그대로)
  LBrush := GetBrush(AColor, AAlpha);
  { FillRect 와 동일한 device-loss nil 가드 }
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  LRR.rect := D2DRectF(ARect);
  LRR.radiusX := ARadius;
  LRR.radiusY := ARadius;
  Drawn^.FillRoundedRectangle(LRR, LBrush);
end;

procedure TD2DCanvas.FillCircle(ACX, ACY, AR: Integer; AColor: TColor; AAlpha: Single);
begin
  FillCircle(Single(ACX), Single(ACY), Single(AR), ToArgb(AColor, AAlpha));
end;

procedure TD2DCanvas.FillEllipse(const ARect: TRect; AColor: TColor; AAlpha: Single);
var
  LBrush: ID2D1SolidColorBrush;
  LE: TD2D1Ellipse;
begin
  LBrush := GetBrush(AColor, AAlpha);
  { FillRect 와 동일한 device-loss nil 가드 }
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  LE.point := D2DPointF((ARect.Left + ARect.Right) * 0.5, (ARect.Top + ARect.Bottom) * 0.5);
  LE.radiusX := ARect.Width * 0.5;
  LE.radiusY := ARect.Height * 0.5;

  Drawn^.FillEllipse(LE, LBrush);
end;

{ ---- 그라디언트 ---- }

{ 주의: <b>FNV-1a 는 <u>넘침을 전제로</u> 정의된 계산이다</b> — 64비트를 넘긴 자리는 버려야
  해시가 맞는다. 그런데 오버플로 검사(Q+)가 켜져 있으면 그 곱셈이 곧바로
  <c>EIntOverflow</c> 가 된다.
  주의: <b>패키지에서는 조용하고 앱에서만 터진다</b> — 라이브러리는 Q- 로 빌드되지만,
  라이브러리 <b>소스</b>를 검색 경로에 두고 컴파일하는 앱(Debug 는 보통 -$Q+)에서는
  이 함수가 앱의 스위치로 다시 컴파일된다. 그러면 그라디언트 브러시 캐시 키를 만들다 여기서
  터져 <c>Paint</c> 가 중단되고, 화면에는 「Integer overflow」 한 줄만 남는다.
  주의: 그래서 <b>소비자의 스위치에 기대지 않고</b> 이 함수만 IFOPT 로 감싸
  감싼다. 유닛 전체를 Q- 로 두면 진짜 결함까지 함께 숨는다. }
{$IFOPT Q+}{$DEFINE Q_WAS_ON}{$Q-}{$ENDIF}
function TD2DCanvas.GradientKey(const AStops: TArray<TGradientStop>): UInt64;
begin
  { FNV-1a 64bit — 스톱 배열 전체(색·알파·오프셋)를 하나의 키로. }
  Result := UInt64($CBF29CE484222325);

  for var I := 0 to High(AStops) do
  begin
    var LC := UInt64(Cardinal(ColorToRGB(AStops[I].Color)));
    var LA := UInt64(Round(AStops[I].Alpha * 255));
    var LO := UInt64(Round(AStops[I].Offset * 1000));

    Result := (Result xor LC) * UInt64($100000001B3);
    Result := (Result xor LA) * UInt64($100000001B3);
    Result := (Result xor LO) * UInt64($100000001B3);
  end;
end;
{$IFDEF Q_WAS_ON}{$Q+}{$UNDEF Q_WAS_ON}{$ENDIF}
function TD2DCanvas.MakeStopCollection(
  const AStops: TArray<TGradientStop>): ID2D1GradientStopCollection;
var
  LStops: array of TD2D1GradientStop;
begin
  Result := nil;

  if FTarget = nil then
  begin
    Exit;
  end;

  if Length(AStops) < 2 then
  begin
    { 스톱이 2개 미만이면 D2D 그라디언트 자체가 성립하지 않는다 — 조용히 nil 을 돌려주면
      호출자는 진단 없이 그리기가 사라지는 것만 본다(Important I-1). }
    TLog.Instance.Warn(SRes(@SDirect2DMakeStopCollectionTooFewStops), 'D2D');
    Exit;
  end;

  SetLength(LStops, Length(AStops));
  for var I := 0 to High(AStops) do
  begin
    LStops[I].position := AStops[I].Offset;
    LStops[I].color := D2DColor(AStops[I].Color, AStops[I].Alpha);
  end;

  if not Succeeded(FTarget.CreateGradientStopCollection(@LStops[0], Length(LStops),
    D2D1_GAMMA_2_2, D2D1_EXTEND_MODE_CLAMP, Result)) then
  begin
    Result := nil;
    TLog.Instance.Warn(SRes(@SDirect2DCreateGradientStopCollectionFailed), 'D2D');
  end;
end;

function TD2DCanvas.GetLinearGradientBrush(
  const AStops: TArray<TGradientStop>): ID2D1LinearGradientBrush;
var
  LProps: TD2D1LinearGradientBrushProperties;
begin
  Result := nil;

  if FTarget = nil then
  begin
    Exit;
  end;

  var LKey := GradientKey(AStops);
  if FLinearGradCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LColl := MakeStopCollection(AStops);
  if LColl = nil then
  begin
    Exit;
  end;

  LProps.startPoint := D2DPointF(0, 0);
  LProps.endPoint := D2DPointF(0, 1);   { 호출마다 SetStartPoint/SetEndPoint 로 덮는다 }

  if not Succeeded(FTarget.CreateLinearGradientBrush(LProps, nil, LColl, Result)) then
  begin
    Result := nil;
    TLog.Instance.Warn(SRes(@SDirect2DCreateLinearGradientBrushFailed), 'D2D');
    Exit;
  end;

  { 캐시 크기 제한 32 — 초과 시 8개를 버린다(전량 삭제는 스파이크를 만든다).
    주의: TDictionary.Keys.ToArray 는 버킷 순서이지 삽입 순서가 아니므로, 버려지는 8개는
    "가장 오래된" 것이 아니라 임의로 선택된다(M-3). }
  if FLinearGradCache.Count >= 32 then
  begin
    var LKeys := FLinearGradCache.Keys.ToArray;
    for var I := 0 to Min(7, Length(LKeys) - 1) do
    begin
      FLinearGradCache.Remove(LKeys[I]);
    end;
  end;

  FLinearGradCache.Add(LKey, Result);
end;

function TD2DCanvas.GetRadialGradientBrush(
  const AStops: TArray<TGradientStop>): ID2D1RadialGradientBrush;
var
  LProps: TD2D1RadialGradientBrushProperties;
begin
  Result := nil;

  if FTarget = nil then
  begin
    Exit;
  end;

  var LKey := GradientKey(AStops);
  if FRadialGradCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LColl := MakeStopCollection(AStops);
  if LColl = nil then
  begin
    Exit;
  end;

  LProps.center := D2DPointF(0, 0);
  LProps.gradientOriginOffset := D2DPointF(0, 0);
  LProps.radiusX := 1;
  LProps.radiusY := 1;   { 호출마다 SetCenter/SetRadiusX/Y 로 덮는다 }

  if not Succeeded(FTarget.CreateRadialGradientBrush(LProps, nil, LColl, Result)) then
  begin
    Result := nil;
    TLog.Instance.Warn(SRes(@SDirect2DCreateRadialGradientBrushFailed), 'D2D');
    Exit;
  end;

  { 캐시 크기 제한 32 — 초과 시 8개를 버린다(전량 삭제는 스파이크를 만든다).
    주의: TDictionary.Keys.ToArray 는 버킷 순서이지 삽입 순서가 아니므로, 버려지는 8개는
    "가장 오래된" 것이 아니라 임의로 선택된다(M-3). }
  if FRadialGradCache.Count >= 32 then
  begin
    var LKeys := FRadialGradCache.Keys.ToArray;
    for var I := 0 to Min(7, Length(LKeys) - 1) do
    begin
      FRadialGradCache.Remove(LKeys[I]);
    end;
  end;

  FRadialGradCache.Add(LKey, Result);
end;

procedure TD2DCanvas.GradientEndpoints(const ARect: TRect; AAngleDeg: Single;
  out AStart, AEnd: TD2D1Point2F);
begin
  { 각도 0 = 왼→오른쪽, 90 = 위→아래(기본).
    사각형 중심을 지나는 방향 벡터로, 사각형을 완전히 덮는 시작/끝점을 만든다. }
  var LRad := DegToRad(AAngleDeg);
  var LDX := Cos(LRad);
  var LDY := Sin(LRad);

  var LCX := (ARect.Left + ARect.Right) / 2;
  var LCY := (ARect.Top + ARect.Bottom) / 2;

  { 방향 벡터에 사각형을 투영한 반지름 — 이만큼 앞뒤로 벌리면 사각형 전체가 덮인다. }
  var LHalf := (Abs(LDX) * ARect.Width + Abs(LDY) * ARect.Height) / 2;

  AStart := D2DPointF(LCX - LDX * LHalf, LCY - LDY * LHalf);
  AEnd := D2DPointF(LCX + LDX * LHalf, LCY + LDY * LHalf);
end;

procedure TD2DCanvas.FillGradientRectEx(const ARect: TRect;
  const AStops: TArray<TGradientStop>; AAngleDeg: Single);
var
  LStart: TD2D1Point2F;
  LEnd: TD2D1Point2F;
begin
  var LBrush := GetLinearGradientBrush(AStops);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  GradientEndpoints(ARect, AAngleDeg, LStart, LEnd);
  LBrush.SetStartPoint(LStart);
  LBrush.SetEndPoint(LEnd);

  Drawn^.FillRectangle(D2DRectF(ARect), LBrush);
end;

procedure TD2DCanvas.FillGradientRectPoints(const ARect: TRect;
  const AStops: TArray<TGradientStop>; const AStart, AEnd: TPoint);
begin
  { 주의: GradientEndpoints 와 달리 각도로 되돌리지 않는다 — 호출자(litehtml 등)가 이미 정확한
    시작/끝점을 알고 있을 때, 그 축을 사각형 중심 기준으로 재계산하면 원래 축이 계산된
    박스(예: litehtml 의 origin_box)와 여기서 채우는 박스(border_box)가 다를 경우 축이
    엉뚱하게 늘어나고 이동한다. }
  var LBrush := GetLinearGradientBrush(AStops);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  LBrush.SetStartPoint(D2DPointF(AStart.X, AStart.Y));
  LBrush.SetEndPoint(D2DPointF(AEnd.X, AEnd.Y));

  Drawn^.FillRectangle(D2DRectF(ARect), LBrush);
end;

procedure TD2DCanvas.FillGradientRect(const ARect: TRect; AFrom, ATo: TColor;
  AVertical: Boolean; AAlpha: Single);
begin
  { M-2: 호출마다 SetLength 로 동적배열을 새로 할당하지 않는다 — FGradient2Stops 는
    생성자에서 길이 2로 확정된 스크래치이며, 여기서는 원소만 덮어쓴다. }
  FGradient2Stops[0].Color := AFrom;
  FGradient2Stops[0].Alpha := AAlpha;
  FGradient2Stops[0].Offset := 0.0;
  FGradient2Stops[1].Color := ATo;
  FGradient2Stops[1].Alpha := AAlpha;
  FGradient2Stops[1].Offset := 1.0;

  if AVertical then
  begin
    FillGradientRectEx(ARect, FGradient2Stops, 90);
  end
  else
  begin
    FillGradientRectEx(ARect, FGradient2Stops, 0);
  end;
end;

procedure TD2DCanvas.FillGradientRoundRect(const ARect: TRect; ARadius: Integer;
  AFrom, ATo: TColor; AVertical: Boolean; AAlpha: Single);
var
  LStart: TD2D1Point2F;
  LEnd: TD2D1Point2F;
  LRR: TD2D1RoundedRect;
begin
  if GD2DSquareCorners and (ARadius * 2 < Min(ARect.Width, ARect.Height) - 1) then
    ARadius := 0; // flat: 모서리만 각지게(원·알약 모양은 그대로)
  { M-2: FillGradientRect 와 동일 — 스크래치 재사용, 할당 없음. }
  FGradient2Stops[0].Color := AFrom;
  FGradient2Stops[0].Alpha := AAlpha;
  FGradient2Stops[0].Offset := 0.0;
  FGradient2Stops[1].Color := ATo;
  FGradient2Stops[1].Alpha := AAlpha;
  FGradient2Stops[1].Offset := 1.0;

  var LBrush := GetLinearGradientBrush(FGradient2Stops);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  if AVertical then
  begin
    GradientEndpoints(ARect, 90, LStart, LEnd);
  end
  else
  begin
    GradientEndpoints(ARect, 0, LStart, LEnd);
  end;

  LBrush.SetStartPoint(LStart);
  LBrush.SetEndPoint(LEnd);

  LRR.rect := D2DRectF(ARect);
  LRR.radiusX := ARadius;
  LRR.radiusY := ARadius;
  Drawn^.FillRoundedRectangle(LRR, LBrush);
end;

procedure TD2DCanvas.FillRadialGradient(const ARect: TRect;
  const AStops: TArray<TGradientStop>);
begin
  var LBrush := GetRadialGradientBrush(AStops);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  LBrush.SetCenter(D2DPointF((ARect.Left + ARect.Right) / 2, (ARect.Top + ARect.Bottom) / 2));
  LBrush.SetRadiusX(ARect.Width / 2);
  LBrush.SetRadiusY(ARect.Height / 2);

  Drawn^.FillRectangle(D2DRectF(ARect), LBrush);
end;

function TD2DCanvas.BeginAdditive: Boolean;
begin
  Result := False;

  var LDC := DeviceContext;
  if LDC = nil then
  begin
    Exit;   { D2D 1.1 미지원 — 호출부는 일반 합성으로 그대로 진행한다 }
  end;

  { 주의: D2D 의 실제 vtable 은 void 를 돌려주는데 이 저장소의 선언은 HResult 로 통일돼 있다
    (Vcl.Direct2D). 반환값을 판정에 쓰면 쓰레기 값을 보게 되므로 결과는 버리고 호출만 한다. }
  LDC.SetPrimitiveBlend(D2D1_PRIMITIVE_BLEND_ADD);
  Result := True;
end;

procedure TD2DCanvas.EndAdditive;
begin
  var LDC := DeviceContext;
  if LDC <> nil then
  begin
    LDC.SetPrimitiveBlend(D2D1_PRIMITIVE_BLEND_SOURCE_OVER);
  end;
end;

procedure TD2DCanvas.FillGlow(ACX, ACY, ARadius: Integer; AColor: TColor; AIntensity: Single);
begin
  if ARadius <= 0 then
  begin
    Exit;
  end;

  if AIntensity <= 0 then
  begin
    Exit;
  end;

  if AIntensity > 1 then
  begin
    AIntensity := 1;
  end;

  { 중심 밝음 -> 가장자리 투명. 중간 스톱을 하나 두어 감쇠를 부드럽게 한다 —
    두 스톱만 쓰면 선형이라 원 가장자리에 테가 보인다. }
  var LStops: TArray<TGradientStop>;
  SetLength(LStops, 3);
  LStops[0].Color := AColor;  LStops[0].Alpha := AIntensity;        LStops[0].Offset := 0.0;
  LStops[1].Color := AColor;  LStops[1].Alpha := AIntensity * 0.35; LStops[1].Offset := 0.45;
  LStops[2].Color := AColor;  LStops[2].Alpha := 0.0;               LStops[2].Offset := 1.0;

  FillRadialGradientEx(
    Rect(ACX - ARadius, ACY - ARadius, ACX + ARadius, ACY + ARadius),
    LStops, Point(ACX, ACY), ARadius, ARadius);
end;

procedure TD2DCanvas.FillRadialGradientEx(const ARect: TRect;
  const AStops: TArray<TGradientStop>; const ACenter: TPoint; ARadiusX, ARadiusY: Single);
begin
  { 주의: FillRadialGradient 과 달리 채우는 사각형(ARect)과 타원(ACenter/ARadiusX/Y)을 분리한다 —
    ARect 가 타원보다 크면, 스톱 컬렉션이 D2D1_EXTEND_MODE_CLAMP(MakeStopCollection 참조)로
    만들어져 있으므로 타원 바깥은 자동으로 마지막 스톱 색이 채워진다(CSS radial-gradient 의
    기본 동작 — 마지막 스톱이 레이어 전체로 확장). 호출자가 ARect 를 타원 바운딩 박스로
    좁혀서 넘기면 옛 FillRadialGradient 와 동일하게 동작한다. }
  var LBrush := GetRadialGradientBrush(AStops);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  LBrush.SetCenter(D2DPointF(ACenter.X, ACenter.Y));
  LBrush.SetRadiusX(ARadiusX);
  LBrush.SetRadiusY(ARadiusY);

  Drawn^.FillRectangle(D2DRectF(ARect), LBrush);
end;

procedure TD2DCanvas.FillGradientGeometry(AGeometry: ID2D1PathGeometry;
  const AStops: TArray<TGradientStop>; AAngleDeg: Single);
var
  LBounds: TD2D1RectF;
  LStart: TD2D1Point2F;
  LEnd: TD2D1Point2F;
begin
  var LBrush := GetLinearGradientBrush(AStops);
  if (FTarget = nil) or (LBrush = nil) or (AGeometry = nil) then
  begin
    Exit;
  end;

  { 지오메트리의 경계 사각형을 기준으로 그라디언트 축을 잡는다.
    주의: GetBounds 의 worldTransform 은 포인터가 아니라 값 타입 레코드라 nil 을 줄 수 없다 —
    Winapi.D2D1 은 이 델파이 버전에서 D2D1Matrix3x2F(...) 생성 함수를 노출하지 않으므로
    TD2D1Matrix3x2F.Identity 로 항등 행렬을 만든다. }
  if not Succeeded(AGeometry.GetBounds(TD2D1Matrix3x2F.Identity, LBounds)) then
  begin
    Exit;
  end;

  GradientEndpoints(Rect(Round(LBounds.left), Round(LBounds.top),
    Round(LBounds.right), Round(LBounds.bottom)), AAngleDeg, LStart, LEnd);
  LBrush.SetStartPoint(LStart);
  LBrush.SetEndPoint(LEnd);

  Drawn^.FillGeometry(AGeometry, LBrush, nil);
end;

{ ---- 선 그리기 ---- }

procedure TD2DCanvas.DrawHLine(AX1, AX2, AY: Integer;
  AColor: TColor; AAlpha, AWidth: Single);
begin
  DrawLine(AX1, AY, AX2, AY, AColor, AAlpha, AWidth);
end;

procedure TD2DCanvas.DrawVLine(AX, AY1, AY2: Integer;
  AColor: TColor; AAlpha, AWidth: Single);
begin
  DrawLine(AX, AY1, AX, AY2, AColor, AAlpha, AWidth);
end;

procedure TD2DCanvas.DrawLine(AX1, AY1, AX2, AY2: Integer;
  AColor: TColor; AAlpha, AWidth: Single);
begin
  { 주의: 0.5px 픽셀 중심 오프셋은 여기서 더한다 — 실수 오버로드는 좌표를 그대로 쓰므로
    (선언부 주석 참조), 정수 좌표 호출자가 기대하는 "1px 선이 한 행에 또렷하게" 를
    유지하려면 위임 전에 보정해야 한다.

    주의: 단 <b>굵기가 홀수일 때만</b>이다. D2D 스트로크는 좌표를 중심으로 양쪽으로 퍼지므로
    굵기 2 를 X+0.5 에 그리면 [X-0.5, X+1.5) 를 덮어 양옆이 반씩 켜진 흐릿한 3픽셀이
    된다 — 1px 선과 나란히 놓이면 굵기가 제멋대로인 것처럼 보인다(그리드 고정 영역
    경계선에서 드러났다). 짝수 굵기는 정수 경계가 중심이어야 또렷하다. }
  var LOffset: Single := 0;

  if Odd(System.Math.Max(1, Round(AWidth))) then
  begin
    LOffset := 0.5;
  end;

  DrawLine(AX1 + LOffset, AY1 + LOffset, AX2 + LOffset, AY2 + LOffset,
    ToArgb(AColor, AAlpha), AWidth);
end;

procedure TD2DCanvas.DrawLineEx(AX1, AY1, AX2, AY2: Integer; AColor: TColor;
  const AStroke: TStrokeStyle; AAlpha, AWidth: Single);
begin
  { 주의: I-3: DrawLine 과 동일한 이름 규약("Ex"는 스트로크 스타일만 추가한다는 뜻)을 지키기 위해
    DrawLine 과 같은 0.5px 픽셀 중심 오프셋을 적용한다 — 그래야 기본 안티앨리어싱에서
    정수 y 의 1px 선이 두 행에 걸쳐 절반씩 번지지 않고 DrawLine 처럼 한 행에 또렷하게 찍힌다.
    레거시 좌표 그대로(오프셋 없이) 그려야 하는 DrawDashedHLine 은 비공개 DrawLineExRaw 를
    쓴다 — 그쪽이 특수 경우이고 공개 API 는 일관성을 지킨다. }
  var LBrush := GetBrush(AColor, AAlpha);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  Drawn^.DrawLine(D2DPointF(AX1 + 0.5, AY1 + 0.5), D2DPointF(AX2 + 0.5, AY2 + 0.5),
    LBrush, AWidth, GetStrokeStyle(AStroke));
end;

procedure TD2DCanvas.DrawLineExRaw(AX1, AY1, AX2, AY2: Integer; AColor: TColor;
  const AStroke: TStrokeStyle; AAlpha, AWidth: Single);
begin
  { DrawLineEx 와 달리 픽셀 중심 오프셋을 넣지 않는다 — DrawDashedHLine 전용
    (기존 DrawDashedHLine 은 오프셋 없이 정수 좌표를 그대로 넘겼으므로, 여기서 오프셋을
    추가하면 SCTreeContainer 등 기존 호출처의 시각적 결과가 반 픽셀 밀린다). }
  var LBrush := GetBrush(AColor, AAlpha);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  Drawn^.DrawLine(D2DPointF(AX1, AY1), D2DPointF(AX2, AY2), LBrush, AWidth,
    GetStrokeStyle(AStroke));
end;

{ ---- 도형 외곽선 ---- }

procedure TD2DCanvas.DrawRect(const ARect: TRect; AColor: TColor;
  AAlpha, AWidth: Single);
var
  LBrush: ID2D1SolidColorBrush;
begin
  LBrush := GetBrush(AColor, AAlpha);
  { FillRect 와 동일한 device-loss nil 가드 }
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  { 주의: DrawRoundRectOutline 과 <b>같은 보정</b>. D2D 스트로크는 경로 중앙 정렬이라 좌표가
    정수 경계에 걸리면 획이 픽셀 경계를 반씩 걸쳐 흐릿하게 렌더되고, 바깥 절반은 컨트롤
    밖으로 잘린다. 폭의 절반만큼 안으로 들여 획 전체가 내부·픽셀 그리드에 떨어지게 한다.
    라운드 쪽만 보정돼 있어서 각진 테두리와 둥근 테두리의 선명도가 달랐다. }
  var LHalf := AWidth / 2;
  Drawn^.DrawRectangle(
    D2DRectF(TRectF.Create(ARect.Left + LHalf, ARect.Top + LHalf,
      ARect.Right - LHalf, ARect.Bottom - LHalf)),
    LBrush, AWidth);
end;

procedure TD2DCanvas.DrawRectEx(const ARect: TRect; AColor: TColor;
  const AStroke: TStrokeStyle; AAlpha, AWidth: Single);
begin
  var LBrush := GetBrush(AColor, AAlpha);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  Drawn^.DrawRectangle(D2DRectF(ARect), LBrush, AWidth, GetStrokeStyle(AStroke));
end;

procedure TD2DCanvas.DrawDashedRect(const ARect: TRect; AColor: TColor;
  ADashLen: Integer; AAlpha, AWidth: Single);
begin
  { 대시 길이는 선 굵기의 배수로 지정한다(D2D 규약) — px 단위 ADashLen 을 배수로 환산한다.
    주의: 기존 DrawDashedRect 는 상/하/좌/우 네 변을 각각 개별 DrawLine 으로 그려 모서리에서
    대시가 겹치지 않았다. DrawRectEx(단일 스트로크 사각형)로 바꾸면 D2D 가 네 변을 하나의
    폐곡선으로 취급해 대시 오프셋이 모서리를 타고 이어진다 — 시각적으로 더 자연스러운
    결과이며(모서리에서 대시가 끊기지 않음) 기존 호출처가 기대하는 "점선 테두리"라는
    본질은 그대로 유지된다.
    주의: I-1: 폐곡선 하나로 그리는 대시 스트로크는 시작 정점(왼쪽 위 모서리)에서 항상 대시 위상이
    시작되므로 왼쪽 위 모서리는 반드시 대시로 시작하지만, 나머지 세 모서리는 둘레 길이를
    패턴 길이로 나눈 나머지에 따라 대시/갭 어디든 걸릴 수 있다(옛 4변 개별 구현은 변마다
    위상을 재시작했다). DrawDashedRect 는 현재 호출처가 없으므로 지금은 참고 사항이며,
    포커스 사각형 등 실제 용도가 생기면 변별 위상 재시작(변별 DrawLineEx 4회) 또는 계산된
    DashOffset 도입이 필요하다.
    주의: I-1: 옛 구현은 상/하/좌/우 변을 Top·Bottom-1·Left·Right-1 에 그렸다(포함 좌표계) —
    DrawRectEx 가 그대로 받는 D2DRectF(ARect) = (Left,Top,Right,Bottom) 을 넘기면 우/하변이
    배타적 경계로 1px 바깥으로 밀린다. 옛 발자국을 보존하려면 Right-1/Bottom-1 로 좁혀 넘긴다.
    주의: I-2: ADashLen=0 이면 대시 패턴이 [0,0]이 되어 CreateStrokeStyle 이 실패하고(매 페인트마다
    경고 로그) GetStrokeStyle 이 nil 을 반환해 조용히 실선이 된다 — 옛 구현처럼 최소 1px 로
    클램프해 "점선 요청이 실선이 되는" 계약 위반을 막는다. }
  if ADashLen < 1 then
  begin
    ADashLen := 1;
  end;

  var LUnit := ADashLen / Max(AWidth, 0.01);
  var LFootprint := Rect(ARect.Left, ARect.Top, ARect.Right - 1, ARect.Bottom - 1);
  DrawRectEx(LFootprint, AColor, DashStroke([LUnit, LUnit]), AAlpha, AWidth);
end;

procedure TD2DCanvas.DrawDashedVLine(AX, AY1, AY2: Integer; AColor: TColor;
  ADashLen, AGap: Integer; AAlpha, AWidth: Single);
begin
  { 가로판과 같은 클램프·환산 규칙(0 이면 대시 패턴이 [0,0]이 되어 조용히 실선이 된다). }
  if ADashLen < 1 then
  begin
    ADashLen := 1;
  end;

  if AGap < 1 then
  begin
    AGap := 1;
  end;

  var LDashUnit := ADashLen / Max(AWidth, 0.01);
  var LGapUnit := AGap / Max(AWidth, 0.01);
  DrawLineExRaw(AX, AY1, AX, AY2, AColor, DashStroke([LDashUnit, LGapUnit]), AAlpha, AWidth);
end;

procedure TD2DCanvas.DrawDashedHLine(AX1, AX2, AY: Integer; AColor: TColor;
  ADashLen, AGap: Integer; AAlpha, AWidth: Single);
begin
  { ADashLen/AGap(px) 을 선 굵기의 배수로 환산 — D2D 대시 패턴은 배수 단위(D2D 규약).
    주의: I-2: 옛 구현처럼 둘 다 최소 1px 로 클램프한다 — 0 이면 대시 패턴이 [0,0]이 되어
    CreateStrokeStyle 이 실패(매 페인트 경고 로그)하고 조용히 실선으로 그려진다. }
  if ADashLen < 1 then
  begin
    ADashLen := 1;
  end;

  if AGap < 1 then
  begin
    AGap := 1;
  end;

  var LDashUnit := ADashLen / Max(AWidth, 0.01);
  var LGapUnit := AGap / Max(AWidth, 0.01);
  { 주의: I-3: DrawLineEx(공개 API)는 DrawLine 과 동일한 +0.5 픽셀 중심 오프셋을 적용하도록
    바뀌었다 — 여기서는 기존 발자국(정수 좌표 그대로)을 유지해야 하므로 오프셋 없는
    비공개 헬퍼 DrawLineExRaw 를 통해 그린다. }
  DrawLineExRaw(AX1, AY, AX2, AY, AColor, DashStroke([LDashUnit, LGapUnit]), AAlpha, AWidth);
end;

procedure TD2DCanvas.DrawRoundRectOutline(const ARect: TRect; ARadius: Integer;
  AColor: TColor; AAlpha, AWidth: Single);
var
  LBrush: ID2D1SolidColorBrush;
  LRR: TD2D1RoundedRect;
begin
  if GD2DSquareCorners and (ARadius * 2 < Min(ARect.Width, ARect.Height) - 1) then
    ARadius := 0; // flat: 모서리만 각지게(원·알약 모양은 그대로)
  LBrush := GetBrush(AColor, AAlpha);
  { FillRect 와 동일한 device-loss nil 가드 }
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  { D2D 스트로크는 경로 중앙 정렬이라, 좌표가 정수 경계(ClientRect)에 걸리면 스트로크가 픽셀
    경계를 반씩 걸쳐 흐릿하게 렌더된다(1px 테두리·라운드 모서리가 특히 거칠다). 폭의 절반만큼
    안으로 들여 스트로크 전체가 컨트롤 내부·픽셀 그리드에 맞게 떨어지도록 한다(1px→0.5px 인셋).
    반지름도 같은 양만큼 줄여 배경 라운드와 동심을 유지한다. }
  var LHalf := AWidth / 2;
  var LRad := ARadius - LHalf;
  if LRad < 0 then
  begin
    LRad := 0;
  end;

  LRR.rect := Winapi.D2D1.D2D1RectF(ARect.Left + LHalf, ARect.Top + LHalf, ARect.Right - LHalf, ARect.Bottom - LHalf);
  LRR.radiusX := LRad;
  LRR.radiusY := LRad;
  Drawn^.DrawRoundedRectangle(LRR, LBrush, AWidth);
end;

procedure TD2DCanvas.DrawRoundRectOutlineEx(const ARect: TRect; ARadius: Integer;
  AColor: TColor; const AStroke: TStrokeStyle; AAlpha, AWidth: Single);
var
  LBrush: ID2D1SolidColorBrush;
  LRR: TD2D1RoundedRect;
begin
  if GD2DSquareCorners and (ARadius * 2 < Min(ARect.Width, ARect.Height) - 1) then
    ARadius := 0; // flat: 모서리만 각지게(원·알약 모양은 그대로)
  LBrush := GetBrush(AColor, AAlpha);
  { FillRect 와 동일한 device-loss nil 가드 }
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  { 픽셀 정렬 — DrawRoundRectOutline 과 동일하게 폭의 절반만큼 안으로 들인다(설명은 그쪽 참조). }
  var LHalf := AWidth / 2;
  var LRad := ARadius - LHalf;
  if LRad < 0 then
  begin
    LRad := 0;
  end;

  LRR.rect := Winapi.D2D1.D2D1RectF(ARect.Left + LHalf, ARect.Top + LHalf, ARect.Right - LHalf, ARect.Bottom - LHalf);
  LRR.radiusX := LRad;
  LRR.radiusY := LRad;
  Drawn^.DrawRoundedRectangle(LRR, LBrush, AWidth, GetStrokeStyle(AStroke));
end;

{ 원호 — 진행바 링·스피너가 공유하는 단일 출처. D2D 는 호를 직접 그리는 API 가 없어
  path geometry 로 만든다. }
procedure TD2DCanvas.DrawArc(ACX, ACY: Single; AR: Single; AStartDeg, ASweepDeg: Single;
  AColor: TColor; AAlpha, AWidth: Single);
var
  LGeometry: ID2D1PathGeometry;
  LSink: ID2D1GeometrySink;
  LArcSeg: TD2D1ArcSegment;
begin
  if (AR <= 0) or (ASweepDeg = 0) then
  begin
    Exit;
  end;

  { 한 바퀴를 넘으면 타원으로 그린다 — 시작점과 끝점이 같아 호로는 그려지지 않는다. }
  if Abs(ASweepDeg) >= 360 then
  begin
    DrawEllipse(Rect(Round(ACX - AR), Round(ACY - AR), Round(ACX + AR), Round(ACY + AR)),
      AColor, AAlpha, AWidth);
    Exit;
  end;

  var LStartRad := DegToRad(AStartDeg);
  var LEndRad := DegToRad(AStartDeg + ASweepDeg);

  var LSX := ACX + AR * Cos(LStartRad);
  var LSY := ACY + AR * Sin(LStartRad);
  var LEX := ACX + AR * Cos(LEndRad);
  var LEY := ACY + AR * Sin(LEndRad);

  if not Succeeded(D2DFactory.CreatePathGeometry(LGeometry)) then
  begin
    Exit;
  end;

  if not Succeeded(LGeometry.Open(LSink)) then
  begin
    Exit;
  end;

  LSink.BeginFigure(D2D1PointF(LSX, LSY), D2D1_FIGURE_BEGIN_HOLLOW);

  LArcSeg.point := D2D1PointF(LEX, LEY);
  LArcSeg.size := D2D1SizeF(AR, AR);
  LArcSeg.rotationAngle := 0;

  if ASweepDeg >= 0 then
  begin
    LArcSeg.sweepDirection := D2D1_SWEEP_DIRECTION_CLOCKWISE;
  end
  else
  begin
    LArcSeg.sweepDirection := D2D1_SWEEP_DIRECTION_COUNTER_CLOCKWISE;
  end;

  if Abs(ASweepDeg) > 180 then
  begin
    LArcSeg.arcSize := D2D1_ARC_SIZE_LARGE;
  end
  else
  begin
    LArcSeg.arcSize := D2D1_ARC_SIZE_SMALL;
  end;

  LSink.AddArc(LArcSeg);
  LSink.EndFigure(D2D1_FIGURE_END_OPEN);
  LSink.Close;

  DrawGeometry(LGeometry, AColor, AAlpha, AWidth);
end;

procedure TD2DCanvas.DrawEllipse(const ARect: TRect; AColor: TColor; AAlpha, AWidth: Single);
var
  LBrush: ID2D1SolidColorBrush;
  LE: TD2D1Ellipse;
begin
  LBrush := GetBrush(AColor, AAlpha);
  { FillRect 와 동일한 device-loss nil 가드 }
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  { 주의: DrawRoundRectOutline 과 같은 보정. 반지름을 사각형 절반으로 잡으면 획의 <b>바깥
    절반이 사각형 밖으로 나가</b> 컨트롤 경계에서 잘린다 — 원의 좌·우(그리고 상·하)
    끝점이 정확히 경계에 닿는 지점이라 그쪽만 선이 가늘어 보인다.
    폭의 절반만큼 줄이면 획 전체가 안쪽에 들어오고, 1px 획일 때 경로가 x.5 에 놓여
    픽셀 그리드에도 맞는다. }
  var LHalf := AWidth * 0.5;

  LE.point := D2DPointF((ARect.Left + ARect.Right) * 0.5, (ARect.Top + ARect.Bottom) * 0.5);
  LE.radiusX := ARect.Width * 0.5 - LHalf;
  LE.radiusY := ARect.Height * 0.5 - LHalf;

  if (LE.radiusX <= 0) or (LE.radiusY <= 0) then
  begin
    Exit;   { 획이 도형보다 두꺼우면 그릴 것이 없다 }
  end;

  Drawn^.DrawEllipse(LE, LBrush, AWidth);
end;

{ ---- 삼각형 ---- }

procedure TD2DCanvas.FillTriangle(const AP1, AP2, AP3: TPoint;
  AColor: TColor; AAlpha: Single);
{ TODO: PathGeometry created per call. Consider caching for repeated shapes like sort arrows. }
var
  LBrush: ID2D1SolidColorBrush;
  LGeometry: ID2D1PathGeometry;
  LSink: ID2D1GeometrySink;
begin
  LBrush := GetBrush(AColor, AAlpha);
  { FillRect 와 동일한 device-loss nil 가드 }
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  if not Succeeded(GD2DFactory.CreatePathGeometry(LGeometry)) or (LGeometry = nil) then
    Exit;

  { Open HRESULT 를 명확히 검사 — 실패하면 sink 가 유효하지 않으므로 중단 }
  if not Succeeded(LGeometry.Open(LSink)) or (LSink = nil) then
    Exit;

  { sink 빌드 중 예외가 나도 반드시 Close — Close 누락 시 geometry 가
    finalize 불가 상태가 되어 D2D 프레임이 영구 blank 렌더로 오염됨 }
  try
    LSink.BeginFigure(D2DPointF(AP1.X, AP1.Y), D2D1_FIGURE_BEGIN_FILLED);
    LSink.AddLine(D2DPointF(AP2.X, AP2.Y));
    LSink.AddLine(D2DPointF(AP3.X, AP3.Y));
    LSink.EndFigure(D2D1_FIGURE_END_CLOSED);
  finally
    LSink.Close;
  end;

  Drawn^.FillGeometry(LGeometry, LBrush);
end;

procedure TD2DCanvas.FillPolygon(const APoints: array of TPoint; AColor: TColor; AAlpha: Single);
var
  LBrush: ID2D1SolidColorBrush;
  LGeometry: ID2D1PathGeometry;
  LSink: ID2D1GeometrySink;
begin
  if Length(APoints) < 3 then
  begin
    Exit;
  end;

  LBrush := GetBrush(AColor, AAlpha);
  { FillRect 와 동일한 device-loss nil 가드 }
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  if not Succeeded(GD2DFactory.CreatePathGeometry(LGeometry)) or (LGeometry = nil) then
    Exit;

  if not Succeeded(LGeometry.Open(LSink)) or (LSink = nil) then
    Exit;

  { sink 빌드 중 예외가 나도 반드시 Close — 누락 시 geometry 가 finalize 불가 상태가 되어
    D2D 프레임이 영구 blank 렌더로 오염된다(FillTriangle 과 동일 규약). }
  try
    LSink.BeginFigure(D2DPointF(APoints[0].X, APoints[0].Y), D2D1_FIGURE_BEGIN_FILLED);
    for var I := 1 to High(APoints) do
    begin
      LSink.AddLine(D2DPointF(APoints[I].X, APoints[I].Y));
    end;

    LSink.EndFigure(D2D1_FIGURE_END_CLOSED);
  finally
    LSink.Close;
  end;

  Drawn^.FillGeometry(LGeometry, LBrush);
end;

procedure TD2DCanvas.DrawPolygon(const APoints: array of TPoint; AColor: TColor;
  AAlpha: Single; AWidth: Single);
var
  LBrush: ID2D1SolidColorBrush;
  LGeometry: ID2D1PathGeometry;
  LSink: ID2D1GeometrySink;
begin
  if Length(APoints) < 3 then
  begin
    Exit;
  end;

  LBrush := GetBrush(AColor, AAlpha);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  if not Succeeded(GD2DFactory.CreatePathGeometry(LGeometry)) or (LGeometry = nil) then
  begin
    Exit;
  end;

  if not Succeeded(LGeometry.Open(LSink)) or (LSink = nil) then
  begin
    Exit;
  end;

  { FillPolygon 과 같은 규약 — 예외가 나도 반드시 Close 한다. }
  try
    LSink.BeginFigure(D2DPointF(APoints[0].X, APoints[0].Y), D2D1_FIGURE_BEGIN_HOLLOW);
    for var I := 1 to High(APoints) do
    begin
      LSink.AddLine(D2DPointF(APoints[I].X, APoints[I].Y));
    end;

    LSink.EndFigure(D2D1_FIGURE_END_CLOSED);
  finally
    LSink.Close;
  end;

  Drawn^.DrawGeometry(LGeometry, LBrush, AWidth, nil);
end;

procedure TD2DCanvas.FillTriangleSoft(const AP1, AP2, AP3: TPoint; AColor: TColor;
  ARadius, AAlpha: Single);
var
  LGx, LGy: Single;   // 무게중심 — 안쪽 방향 판정에 쓴다(중첩 루틴이 참조)

  { 변(P→Q)을 안쪽(무게중심 쪽)으로 ARadius 만큼 평행이동한 직선을 (점 R, 방향 D)로 돌려준다. }
  procedure OffsetEdge(APx, APy, AQx, AQy: Single; out ARx, ARy, ADx, ADy: Single);
  begin
    ADx := AQx - APx;
    ADy := AQy - APy;

    var LLen := Sqrt(ADx * ADx + ADy * ADy);
    if LLen = 0 then
    begin
      ARx := APx;
      ARy := APy;

      Exit;
    end;

    { 법선 두 개 중 무게중심 쪽을 고른다. }
    var LNx := -ADy / LLen;
    var LNy := ADx / LLen;
    if ((LGx - APx) * LNx + (LGy - APy) * LNy) < 0 then
    begin
      LNx := -LNx;
      LNy := -LNy;
    end;

    ARx := APx + LNx * ARadius;
    ARy := APy + LNy * ARadius;
  end;

  { 두 직선(점+방향)의 교점. 평행이면 False. }
  function LineCross(AR1x, AR1y, AD1x, AD1y, AR2x, AR2y, AD2x, AD2y: Single;
    out AXx, AXy: Single): Boolean;
  begin
    AXx := 0;
    AXy := 0;

    var LDen := AD1x * AD2y - AD1y * AD2x;
    Result := Abs(LDen) > 1E-6;
    if not Result then
    begin
      Exit;
    end;

    var LT := ((AR2x - AR1x) * AD2y - (AR2y - AR1y) * AD2x) / LDen;
    AXx := AR1x + AD1x * LT;
    AXy := AR1y + AD1y * LT;
  end;

var
  LR1x, LR1y, LD1x, LD1y: Single;   // 변 AB
  LR2x, LR2y, LD2x, LD2y: Single;   // 변 BC
  LR3x, LR3y, LD3x, LD3y: Single;   // 변 CA
  LX1, LY1, LX2, LY2, LX3, LY3: Single;
begin
  if ARadius <= 0 then
  begin
    FillTriangle(AP1, AP2, AP3, AColor, AAlpha);   // 뭉툭 처리 없음 — 순수 삼각형

    Exit;
  end;

  { 주의: 반경이 1px 미만이면 인셋을 하지 않는다.
    인셋 꼭짓점은 소수 좌표로 나오는데 FillTriangle 이 TPoint(정수)를 받아 Round 하면
    0.5px 오차가 통째로 1px 로 커져, 작은 글리프에서 오히려 밑변·높이가 1px 씩 줄어든다
    (밑변 8→7, 높이 6→5). 이 경우 원본을 그대로 채우고 가는 라운드 스트로크만
    덧그린다 — 바깥으로 ARadius(<1px)만 나가므로 크기 변화가 사실상 없다. }
  if ARadius < 1 then
  begin
    FillTriangle(AP1, AP2, AP3, AColor, AAlpha);

    var LThinStroke := Default(TStrokeStyle);
    LThinStroke.StartCap := csRound;
    LThinStroke.EndCap   := csRound;
    LThinStroke.LineJoin := ljRound;

    DrawLineEx(AP1.X, AP1.Y, AP2.X, AP2.Y, AColor, LThinStroke, AAlpha, ARadius * 2);
    DrawLineEx(AP2.X, AP2.Y, AP3.X, AP3.Y, AColor, LThinStroke, AAlpha, ARadius * 2);
    DrawLineEx(AP3.X, AP3.Y, AP1.X, AP1.Y, AColor, LThinStroke, AAlpha, ARadius * 2);

    Exit;
  end;

  { 주의: 스트로크는 경로 중앙 정렬이라 바깥으로 ARadius 만큼 삐져나간다. 그대로 덧그리면
    삼각형이 사방으로 ARadius 씩 커진다. 먼저 안쪽으로 ARadius 만큼 줄인 뒤 스트로크로
    되밀어 최종 바깥 경계가 AP1..AP3 와 같아지게 한다(크기 보존 + 꼭짓점만 둥글게).

    주의: 무게중심 기준 균등 축소를 쓰면 안 된다 — 축소는 방향마다 같은 '비율'로 작용하는데
    스트로크는 모든 변에 같은 '거리'로 작용해서, 가늘고 긴 삼각형일수록 밑변이 더 좁아진다
    (실측 밑변 8 이 7 로 나왔던 원인). 각 변을 법선 방향으로 정확히 ARadius 평행이동한 뒤
    인접 변끼리 교점을 잡는다 = 정확한 폴리곤 인셋. }
  LGx := (AP1.X + AP2.X + AP3.X) / 3;
  LGy := (AP1.Y + AP2.Y + AP3.Y) / 3;

  OffsetEdge(AP1.X, AP1.Y, AP2.X, AP2.Y, LR1x, LR1y, LD1x, LD1y);
  OffsetEdge(AP2.X, AP2.Y, AP3.X, AP3.Y, LR2x, LR2y, LD2x, LD2y);
  OffsetEdge(AP3.X, AP3.Y, AP1.X, AP1.Y, LR3x, LR3y, LD3x, LD3y);

  { 각 꼭짓점 = 그 점에 인접한 두 변의 오프셋 직선 교점 }
  if (not LineCross(LR3x, LR3y, LD3x, LD3y, LR1x, LR1y, LD1x, LD1y, LX1, LY1)) or
     (not LineCross(LR1x, LR1y, LD1x, LD1y, LR2x, LR2y, LD2x, LD2y, LX2, LY2)) or
     (not LineCross(LR2x, LR2y, LD2x, LD2y, LR3x, LR3y, LD3x, LD3y, LX3, LY3)) then
  begin
    FillTriangle(AP1, AP2, AP3, AColor, AAlpha);   // 퇴화 삼각형 — 원본 그대로

    Exit;
  end;

  var LQ1 := Point(Round(LX1), Round(LY1));
  var LQ2 := Point(Round(LX2), Round(LY2));
  var LQ3 := Point(Round(LX3), Round(LY3));

  FillTriangle(LQ1, LQ2, LQ3, AColor, AAlpha);

  var LStroke := Default(TStrokeStyle);
  LStroke.StartCap := csRound;
  LStroke.EndCap   := csRound;
  LStroke.LineJoin := ljRound;

  var LW := ARadius * 2;
  DrawLineEx(LQ1.X, LQ1.Y, LQ2.X, LQ2.Y, AColor, LStroke, AAlpha, LW);
  DrawLineEx(LQ2.X, LQ2.Y, LQ3.X, LQ3.Y, AColor, LStroke, AAlpha, LW);
  DrawLineEx(LQ3.X, LQ3.Y, LQ1.X, LQ1.Y, AColor, LStroke, AAlpha, LW);
end;

{ ---- 탭 모양 (크롬 스타일) ---- }

/// <summary>
///   크롬 탭 외곽 path 를 sink 에 빌드합니다. 채움/외곽선 양쪽에서 공유.
///   AFigureBegin 으로 FILLED / HOLLOW 를 구분합니다.
/// </summary>
procedure TD2DCanvas.BuildTabShapePath(ASink: ID2D1GeometrySink; const ARect: TRect;
  ARadius, AFlare: Integer; AFigureBegin: D2D1_FIGURE_BEGIN; AFigureEnd: D2D1_FIGURE_END;
  AFlipY: Boolean);

  { AFlipY 면 Y 좌표를 ARect 의 수평 중심선 기준으로 반전한다 — 상단↔하단 모서리를 바꿔
    "둥근 상단+하단 오목 어깨"(위 배치)를 "둥근 하단+상단 오목 어깨"(아래 배치, 콘텐츠가
    탭 위에 있음)로 뒤집는다. }
  function FY(AY: Integer): Integer;
  begin
    if AFlipY then
      Result := ARect.Top + ARect.Bottom - AY
    else
      Result := AY;
  end;

var
  LQuad: TD2D1QuadraticBezierSegment;
begin
  { 좌하단(AFlipY 면 좌상단) 바깥 — 어깨 시작점 }
  ASink.BeginFigure(D2DPointF(ARect.Left - AFlare, FY(ARect.Bottom)), AFigureBegin);

  { 좌측 오목 어깨: 바깥에서 안쪽으로 (control = 탭 좌하단/좌상단 코너) }
  LQuad.point1 := D2DPointF(ARect.Left, FY(ARect.Bottom));
  LQuad.point2 := D2DPointF(ARect.Left, FY(ARect.Bottom - AFlare));
  ASink.AddQuadraticBezier(LQuad);

  { 좌측변 }
  ASink.AddLine(D2DPointF(ARect.Left, FY(ARect.Top + ARadius)));

  { 상단(AFlipY 면 하단) 좌 모서리 (control = 탭 코너) }
  LQuad.point1 := D2DPointF(ARect.Left, FY(ARect.Top));
  LQuad.point2 := D2DPointF(ARect.Left + ARadius, FY(ARect.Top));
  ASink.AddQuadraticBezier(LQuad);

  { 상단변(AFlipY 면 하단변) }
  ASink.AddLine(D2DPointF(ARect.Right - ARadius, FY(ARect.Top)));

  { 상단(AFlipY 면 하단) 우 모서리 (control = 탭 코너) }
  LQuad.point1 := D2DPointF(ARect.Right, FY(ARect.Top));
  LQuad.point2 := D2DPointF(ARect.Right, FY(ARect.Top + ARadius));
  ASink.AddQuadraticBezier(LQuad);

  { 우측변 }
  ASink.AddLine(D2DPointF(ARect.Right, FY(ARect.Bottom - AFlare)));

  { 우측 오목 어깨: 안쪽에서 바깥으로 (control = 탭 우하단/우상단 코너) }
  LQuad.point1 := D2DPointF(ARect.Right, FY(ARect.Bottom));
  LQuad.point2 := D2DPointF(ARect.Right + AFlare, FY(ARect.Bottom));
  ASink.AddQuadraticBezier(LQuad);

  { CLOSED 면 마주보는 변 직선을 자동으로 닫는다(우측 바깥 → 좌측 바깥). OPEN 이면 그 변을
    생략해 나머지 삼면만 남긴다(콘텐츠와 이어지는 크롬 탭 테두리). }
  ASink.EndFigure(AFigureEnd);
end;

/// <summary>
///   사다리꼴(직선 대각선 베벨) 탭 외곽 path 를 sink 에 빌드합니다. 곡선 없이 직선으로만
///   구성 — 넓은 변(AOpenTop 쪽)이 대각선으로 좁아져 반대편 사각형 변으로 이어진다.
/// </summary>
procedure TD2DCanvas.BuildTrapezoidTabPath(ASink: ID2D1GeometrySink; const ARect: TRect;
  ABevel: Integer; AOpenTop: Boolean; AFigureBegin: D2D1_FIGURE_BEGIN; AFigureEnd: D2D1_FIGURE_END);
var
  LOuterY, LInnerY: Integer;
begin
  if AOpenTop then
  begin
    LOuterY := ARect.Top;
    LInnerY := ARect.Top + ABevel;
  end
  else
  begin
    LOuterY := ARect.Bottom;
    LInnerY := ARect.Bottom - ABevel;
  end;

  { 좌측 바깥(넓은 변) 시작점 }
  ASink.BeginFigure(D2DPointF(ARect.Left - ABevel, LOuterY), AFigureBegin);

  { 좌측 대각선 베벨 — 바깥에서 안쪽으로 }
  ASink.AddLine(D2DPointF(ARect.Left, LInnerY));

  if AOpenTop then
  begin
    { 좌측변 아래로, 하단(사각형) 변, 우측변 위로 }
    ASink.AddLine(D2DPointF(ARect.Left, ARect.Bottom));
    ASink.AddLine(D2DPointF(ARect.Right, ARect.Bottom));
    ASink.AddLine(D2DPointF(ARect.Right, LInnerY));
  end
  else
  begin
    { 좌측변 위로, 상단(사각형) 변, 우측변 아래로 }
    ASink.AddLine(D2DPointF(ARect.Left, ARect.Top));
    ASink.AddLine(D2DPointF(ARect.Right, ARect.Top));
    ASink.AddLine(D2DPointF(ARect.Right, LInnerY));
  end;

  { 우측 대각선 베벨 — 안쪽에서 바깥으로 }
  ASink.AddLine(D2DPointF(ARect.Right + ABevel, LOuterY));

  { CLOSED 면 넓은 변(좌측 바깥 → 우측 바깥)을 자동으로 닫는다. OPEN 이면 그 변을 생략해
    나머지 삼면만 남긴다(콘텐츠와 이어지는 테두리). }
  ASink.EndFigure(AFigureEnd);
end;

procedure TD2DCanvas.FillTabShape(const ARect: TRect; ARadius, AFlare: Integer;
  AColor: TColor; AAlpha: Single; AFlipY: Boolean);
var
  LBrush: ID2D1SolidColorBrush;
  LGeometry: ID2D1PathGeometry;
  LSink: ID2D1GeometrySink;
begin
  LBrush := GetBrush(AColor, AAlpha);
  { FillRect 와 동일한 device-loss nil 가드 }
  if (FTarget = nil) or (LBrush = nil) then
    Exit;

  if not Succeeded(GD2DFactory.CreatePathGeometry(LGeometry)) or (LGeometry = nil) then
    Exit;

  if not Succeeded(LGeometry.Open(LSink)) or (LSink = nil) then
    Exit;

  { sink 빌드 중 예외가 나도 반드시 Close — 누락 시 geometry finalize 불가 → 프레임 오염 }
  try
    BuildTabShapePath(LSink, ARect, ARadius, AFlare, D2D1_FIGURE_BEGIN_FILLED, D2D1_FIGURE_END_CLOSED, AFlipY);
  finally
    LSink.Close;
  end;

  Drawn^.FillGeometry(LGeometry, LBrush);
end;

procedure TD2DCanvas.DrawTabShapeOutline(const ARect: TRect; ARadius, AFlare: Integer;
  AColor: TColor; AAlpha, AWidth: Single; AClosed: Boolean; AFlipY: Boolean);
var
  LBrush: ID2D1SolidColorBrush;
  LGeometry: ID2D1PathGeometry;
  LSink: ID2D1GeometrySink;
  LEnd: D2D1_FIGURE_END;
begin
  LBrush := GetBrush(AColor, AAlpha);
  { FillRect 와 동일한 device-loss nil 가드 }
  if (FTarget = nil) or (LBrush = nil) then
    Exit;

  if not Succeeded(GD2DFactory.CreatePathGeometry(LGeometry)) or (LGeometry = nil) then
    Exit;

  if not Succeeded(LGeometry.Open(LSink)) or (LSink = nil) then
    Exit;

  if AClosed then
    LEnd := D2D1_FIGURE_END_CLOSED
  else
    LEnd := D2D1_FIGURE_END_OPEN;

  try
    BuildTabShapePath(LSink, ARect, ARadius, AFlare, D2D1_FIGURE_BEGIN_HOLLOW, LEnd, AFlipY);
  finally
    LSink.Close;
  end;

  Drawn^.DrawGeometry(LGeometry, LBrush, AWidth);
end;

procedure TD2DCanvas.FillTrapezoidTab(const ARect: TRect; ABevel: Integer; AOpenTop: Boolean;
  AColor: TColor; AAlpha: Single);
var
  LBrush: ID2D1SolidColorBrush;
  LGeometry: ID2D1PathGeometry;
  LSink: ID2D1GeometrySink;
begin
  LBrush := GetBrush(AColor, AAlpha);
  if (FTarget = nil) or (LBrush = nil) then
    Exit;

  if not Succeeded(GD2DFactory.CreatePathGeometry(LGeometry)) or (LGeometry = nil) then
    Exit;

  if not Succeeded(LGeometry.Open(LSink)) or (LSink = nil) then
    Exit;

  try
    BuildTrapezoidTabPath(LSink, ARect, ABevel, AOpenTop, D2D1_FIGURE_BEGIN_FILLED, D2D1_FIGURE_END_CLOSED);
  finally
    LSink.Close;
  end;

  Drawn^.FillGeometry(LGeometry, LBrush);
end;

procedure TD2DCanvas.DrawTrapezoidTabOutline(const ARect: TRect; ABevel: Integer; AOpenTop: Boolean;
  AColor: TColor; AAlpha, AWidth: Single; AClosed: Boolean);
var
  LBrush: ID2D1SolidColorBrush;
  LGeometry: ID2D1PathGeometry;
  LSink: ID2D1GeometrySink;
  LEnd: D2D1_FIGURE_END;
begin
  LBrush := GetBrush(AColor, AAlpha);
  if (FTarget = nil) or (LBrush = nil) then
    Exit;

  if not Succeeded(GD2DFactory.CreatePathGeometry(LGeometry)) or (LGeometry = nil) then
    Exit;

  if not Succeeded(LGeometry.Open(LSink)) or (LSink = nil) then
    Exit;

  if AClosed then
    LEnd := D2D1_FIGURE_END_CLOSED
  else
    LEnd := D2D1_FIGURE_END_OPEN;

  try
    BuildTrapezoidTabPath(LSink, ARect, ABevel, AOpenTop, D2D1_FIGURE_BEGIN_HOLLOW, LEnd);
  finally
    LSink.Close;
  end;

  Drawn^.DrawGeometry(LGeometry, LBrush, AWidth);
end;

{ ---- 아이콘 ---- }

{ 압정의 옆모습을 한 붓으로 그린다 — 머리(넓적) → 목(좁음) → 챙(가장 넓음) → 바늘(뾰족).
  값은 한 변을 1 로 본 비율이라 어느 크기에서도 같은 모양이 나온다.
  주의: 반듯한 좌우대칭이라야 작게 그려도 압정으로 읽힌다 — 기울인 판(45°)은 12px 에서 뭉갠다. }
const
  PIN_X: array[0..14] of Single =
    (0.16, 0.84, 0.84, 0.68, 0.68, 0.95, 0.95, 0.56, 0.50, 0.44, 0.05, 0.05, 0.32, 0.32, 0.16);
  PIN_Y: array[0..14] of Single =
    (0.00, 0.00, 0.17, 0.17, 0.56, 0.56, 0.72, 0.72, 1.00, 0.72, 0.72, 0.56, 0.56, 0.17, 0.17);

procedure TD2DCanvas.DrawPin(ACX, ACY: Integer; AColor: TColor; AAlpha: Single;
  ASize: Integer; AHorizontal: Boolean);
begin
  var LSize := ASize;

  if LSize <= 0 then
  begin
    LSize := ScaledPx(12);
  end;

  var LLeft := ACX - LSize / 2;
  var LTop := ACY - LSize / 2;

  BeginPath;

  for var I := Low(PIN_X) to High(PIN_X) do
  begin
    var LX := LLeft + PIN_X[I] * LSize;
    var LY := LTop + PIN_Y[I] * LSize;
    { 눕힌 압정(풀린 상태): 같은 실루엣을 대각선으로 접어 바늘이 오른쪽을 향하게 한다 }
    if AHorizontal then
    begin
      LX := LLeft + PIN_Y[I] * LSize;
      LY := LTop + PIN_X[I] * LSize;
    end;

    if I = Low(PIN_X) then
    begin
      MoveTo(LX, LY);
    end
    else
    begin
      LineTo(LX, LY);
    end;
  end;

  ClosePath;
  FillPath(TColorArgb.FromColor(AColor).WithAlphaF(AAlpha));
end;

procedure TD2DCanvas.DrawAsterisk(ACX, ACY, ARadius: Integer; AColor: TColor;
  AAlpha: Single; AThickness: Single);
var
  LX: Integer;
  LY: Integer;
begin
  { 6방향 별표 = 60도 간격 3선 교차. 수직선 + ↘ + ↗.
    가로 반경 ≈ r*0.87, 세로 반경 ≈ r*0.5 (sin60 / cos60). }
  LX := Round(ARadius * 0.87);
  LY := Round(ARadius * 0.5);
  DrawLine(ACX, ACY - ARadius, ACX, ACY + ARadius, AColor, AAlpha, AThickness);
  DrawLine(ACX - LX, ACY - LY, ACX + LX, ACY + LY, AColor, AAlpha, AThickness);
  DrawLine(ACX - LX, ACY + LY, ACX + LX, ACY - LY, AColor, AAlpha, AThickness);
end;

procedure TD2DCanvas.FillRoundRectCorners(const ARect: TRect; ARadius: Integer;
  ACorners: TCornerFlags; AColor: TColor; AAlpha: Single);
begin
  if GD2DSquareCorners and (ARadius * 2 < Min(ARect.Width, ARect.Height) - 1) then
    ARadius := 0; // flat: 모서리만 각지게(원·알약 모양은 그대로)
  if ARect.IsEmpty then
  begin
    Exit;
  end;

  if (ARadius <= 0) or (ACorners = []) then
  begin
    FillRect(ARect, AColor, AAlpha);

    Exit;
  end;

  FillRoundRect(ARect, ARadius, AColor, AAlpha);

  if not (cfTopLeft in ACorners) then
  begin
    FillRect(Rect(ARect.Left, ARect.Top, ARect.Left + ARadius, ARect.Top + ARadius), AColor, AAlpha);
  end;

  if not (cfTopRight in ACorners) then
  begin
    FillRect(Rect(ARect.Right - ARadius, ARect.Top, ARect.Right, ARect.Top + ARadius), AColor, AAlpha);
  end;

  if not (cfBottomLeft in ACorners) then
  begin
    FillRect(Rect(ARect.Left, ARect.Bottom - ARadius, ARect.Left + ARadius, ARect.Bottom), AColor, AAlpha);
  end;

  if not (cfBottomRight in ACorners) then
  begin
    FillRect(Rect(ARect.Right - ARadius, ARect.Bottom - ARadius, ARect.Right, ARect.Bottom), AColor, AAlpha);
  end;
end;

procedure TD2DCanvas.DrawSpinButtons(const ARect: TRect;
  AColor, ADividerColor: TColor; APPI: Integer);
begin
  if ARect.IsEmpty then
  begin
    Exit;
  end;

  var LMidY := (ARect.Top + ARect.Bottom) div 2;
  var LCX   := (ARect.Left + ARect.Right) div 2;

  { 화살표 규격 — 96DPI 기준 밑변 8 × 높이 4. DrawArrow 가 밑변 2×ASize / 높이 ASize 를
    그리므로 ASize 로 4 를 넘긴다(= 기본값). }
  var LSize := MulDiv(4, APPI, 96);
  if LSize < 2 then
  begin
    LSize := 2;
  end;

  DrawHLine(ARect.Left, ARect.Right, LMidY, ADividerColor);

  { 위 칸 [Top, 구분선] · 아래 칸 [구분선, Bottom] 의 각 한가운데 }
  DrawArrow(LCX, (ARect.Top + LMidY) div 2, adUp, AColor, LSize);
  DrawArrow(LCX, (LMidY + ARect.Bottom) div 2, adDown, AColor, LSize);
end;

procedure TD2DCanvas.DrawClose(ACX, ACY, ASize: Integer;
  AColor: TColor; AAlpha: Single; AStrokeWidth: Single);
begin
  var LHalf := ASize div 2;
  if LHalf < 1 then
  begin
    Exit;
  end;

  DrawLine(ACX - LHalf, ACY - LHalf, ACX + LHalf, ACY + LHalf, AColor, AAlpha, AStrokeWidth);
  DrawLine(ACX + LHalf, ACY - LHalf, ACX - LHalf, ACY + LHalf, AColor, AAlpha, AStrokeWidth);
end;

procedure TD2DCanvas.DrawCloseButton(ACX, ACY, ADiameter, AGlyphSize: Integer; AHot: Boolean; ANormalColor: TColor);
const
  // 마우스를 올린 닫기의 원 — 빨강(BGR). 상태 색 토큰이 아니라 「닫는다」는 표시라 테마와 무관하게 같다.
  CLOSE_HOT_FILL = $4747F4;
  CLOSE_HOT_GLYPH = $FFFFFF;
begin
  if AHot then
  begin
    FillCircle(ACX, ACY, ADiameter div 2, CLOSE_HOT_FILL, 0.3);
    DrawClose(ACX, ACY, AGlyphSize, CLOSE_HOT_GLYPH, 1.0, 1.5);
  end
  else
  begin
    DrawClose(ACX, ACY, AGlyphSize, ANormalColor, 0.6, 1);
  end;
end;

procedure TD2DCanvas.DrawPlus(ACX, ACY, ASize: Integer;
  AColor: TColor; AAlpha: Single; AStrokeWidth: Single);
begin
  var LHalf := ASize div 2;
  if LHalf < 1 then
  begin
    Exit;
  end;

  DrawLine(ACX - LHalf, ACY, ACX + LHalf, ACY, AColor, AAlpha, AStrokeWidth);
  DrawLine(ACX, ACY - LHalf, ACX, ACY + LHalf, AColor, AAlpha, AStrokeWidth);
end;

procedure TD2DCanvas.DrawDialogLauncher(const ARect: TRect; AColor: TColor;
  AAlpha: Single; AStrokeWidth: Single);
begin
  var LSize := Min(ARect.Width, ARect.Height);
  if LSize < 6 then
  begin
    Exit;
  end;

  { 사각형 안에서 정사각 영역을 잡아 가운데 맞춤 — 호출자가 여백을 계산하지 않아도 된다. }
  var LL := ARect.Left + (ARect.Width - LSize) div 2;
  var LT := ARect.Top + (ARect.Height - LSize) div 2;
  var LR := LL + LSize;
  var LB := LT + LSize;

  { ㄱ자 모서리 — 왼쪽 세로 + 아래 가로. 나머지 두 변은 비워 '펼침'을 암시한다. }
  DrawLine(LL, LT, LL, LB, AColor, AAlpha, AStrokeWidth);
  DrawLine(LL, LB, LR, LB, AColor, AAlpha, AStrokeWidth);

  { 오른쪽 위에서 왼쪽 아래로 내려오는 화살표 — 대각선 + 화살촉 두 획. }
  var LHead := Max(2, LSize div 3);

  DrawLine(LR, LT, LL + LHead, LB - LHead, AColor, AAlpha, AStrokeWidth);
  DrawLine(LR, LT, LR - LHead, LT, AColor, AAlpha, AStrokeWidth);
  DrawLine(LR, LT, LR, LT + LHead, AColor, AAlpha, AStrokeWidth);
end;

procedure TD2DCanvas.DrawMinus(ACX, ACY, ASize: Integer;
  AColor: TColor; AAlpha: Single; AStrokeWidth: Single);
begin
  { DrawPlus 의 가로획과 <b>같은 산식</b>을 쓴다 — +/− 를 나란히 놓았을 때 길이가
    어긋나면 바로 눈에 띈다. }
  var LHalf := ASize div 2;
  if LHalf < 1 then
  begin
    Exit;
  end;

  DrawLine(ACX - LHalf, ACY, ACX + LHalf, ACY, AColor, AAlpha, AStrokeWidth);
end;

procedure TD2DCanvas.DrawCheckmark(ACX, ACY, ASize: Integer;
  AColor: TColor; AAlpha: Single; AStrokeWidth: Single);
begin
  { ✓ 체크마크를 <b>폴리곤</b>으로 채운다.
    주의: DrawLine 두 개로 그리면 두 선분의 이음매가 마이터 처리되지 않아
      꺾이는 지점에서 굵기가 튀어 보인다. 폴리곤은 크기·DPI 와 무관하게 두께가 균일하다. }
  var LHalf := ASize div 2;
  if LHalf < 2 then
  begin
    Exit;
  end;

  var LT := AStrokeWidth * 0.7;
  if LT < 0.7 then
  begin
    LT := 0.7;
  end;

  { 세 꼭짓점: 짧은 획 시작 → 꺾임 → 긴 획 끝 }
  var LX1 := ACX - LHalf + 1;
  var LY1 := ACY;
  var LX2 := ACX - 1;
  var LY2 := ACY + LHalf - 1;
  var LX3 := ACX + LHalf;
  var LY3 := ACY - LHalf + 1;

  FillPolygon([
    Point(Round(LX1 - LT), Round(LY1 + LT)),
    Point(Round(LX1 + LT), Round(LY1 - LT)),
    Point(Round(LX2), Round(LY2 - LT * 2)),
    Point(Round(LX3 + LT), Round(LY3 - LT)),
    Point(Round(LX3 - LT), Round(LY3 + LT)),
    Point(Round(LX2), Round(LY2))
  ], AColor, AAlpha);
end;

procedure TD2DCanvas.DrawFocusRect(const ARect: TRect; AColor: TColor; AAlpha: Single);
begin
  { 1:1 대시 = 점선. 선 굵기 배수라 1px 선에서 1px 점/1px 공백이 된다. }
  DrawRectEx(ARect, AColor, DashStroke([1, 1]), AAlpha, 1.0);
end;

{ ---- 텍스트 ---- }

procedure TD2DCanvas.SetStyleFont(const AFamily: string; ASize: Single; ABold, AItalic: Integer; ABaseSize: Single);
begin
  FStyleFamily := AFamily;
  FStyleSize := ASize;
  FStyleBaseSize := ABaseSize;
  FStyleBold := ABold;
  FStyleItalic := AItalic;
  FStyleFontDepth := 0;
end;

procedure TD2DCanvas.PushStyleFont(const AFamily: string; ASize: Single; ABold, AItalic: Integer);
begin
  if FStyleFontDepth > High(FStyleFontSaved) then
    Exit;
  with FStyleFontSaved[FStyleFontDepth] do
  begin
    Family := FStyleFamily;
    Size := FStyleSize;
    Bold := FStyleBold;
    Italic := FStyleItalic;
  end;
  Inc(FStyleFontDepth);
  if AFamily <> '' then
    FStyleFamily := AFamily;
  if ASize >= 0 then
    FStyleSize := ASize;
  if ABold >= 0 then
    FStyleBold := ABold;
  if AItalic >= 0 then
    FStyleItalic := AItalic;
end;

procedure TD2DCanvas.PopStyleFont;
begin
  if FStyleFontDepth = 0 then
    Exit;
  Dec(FStyleFontDepth);
  with FStyleFontSaved[FStyleFontDepth] do
  begin
    FStyleFamily := Family;
    FStyleSize := Size;
    FStyleBold := Bold;
    FStyleItalic := Italic;
  end;
end;

procedure TD2DCanvas.SetFont(const AFamily: string; ASize: Single; ABold: Boolean; AItalic: Boolean);
begin
  var LFamily := AFamily;
  var LSize := ASize;
  var LBold := ABold;
  var LItalic := AItalic;
  if FStyleFamily <> '' then
    LFamily := FStyleFamily;
  if FStyleSize >= 0 then
  begin
    { 컨트롤 글꼴과 크기가 다른 글자(보조 글자 등)는 그 차이를 지킨다 — 모두 같은 크기가 되지 않게 }
    if (FStyleBaseSize > 0) and (Abs(ASize - FStyleBaseSize) > 0.01) then
      LSize := Max(1, ASize + (FStyleSize - FStyleBaseSize))
    else
      LSize := FStyleSize;
  end;
  if FStyleBold >= 0 then
    LBold := FStyleBold = 1;
  if FStyleItalic >= 0 then
    LItalic := FStyleItalic = 1;
  SetFontCore(LFamily, LSize, LBold, LItalic);
end;

procedure TD2DCanvas.SetFontCore(const AFamily: string; ASize: Single; ABold: Boolean; AItalic: Boolean);
begin
  // 컨트롤은 그릴 때마다 같은 값으로 부른다 — 바뀐 것이 없으면 폰트키를 그대로 둬야
  // 다음 글자 호출이 키를 다시 짓지 않는다. 크기는 정확 비교가 맞다(값이 조금이라도
  // 다르면 다시 지어도 결과 키는 같을 뿐 틀리지 않는다).
  if (FFontKey <> '') and (FFontSize = ASize) and (FFontBold = ABold) and (FFontItalic = AItalic) and
    (FFontFamily = AFamily) then
  begin
    Exit;
  end;

  FFontKey := '';
  FFontFamily := AFamily;
  FFontSize := ASize;
  FFontBold := ABold;
  FFontItalic := AItalic;
end;

/// <summary>
///   &amp; 문자를 제거하고 밑줄 위치를 반환합니다.
/// </summary>
procedure InitAcceleratorCues;
var
  LCues: BOOL;
begin
  LCues := False;

  { 실패하면(구형 OS 등) 숨김이 기본 — Windows 기본 동작과 같다. }
  if SystemParametersInfo(SPI_GETKEYBOARDCUES, 0, @LCues, 0) then
  begin
    ShowAccelerators := LCues;
  end;
end;

function DecodeImageToBuffer(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out ABuffer: TArray<Cardinal>): Boolean;
var
  LWic: IWICImagingFactory;
  LDecoder: IWICBitmapDecoder;
  LFrame: IWICBitmapFrameDecode;
  LConv: IWICFormatConverter;
  LW: UINT;
  LH: UINT;
begin
  Result := False;
  AWidth := 0;
  AHeight := 0;
  ABuffer := nil;

  if Length(ABytes) = 0 then
  begin
    Exit;
  end;

  if CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER,
       IID_IWICImagingFactory, LWic) <> S_OK then
  begin
    Exit;
  end;

  { 바이트를 그대로 감싸는 메모리 IStream — 복사 없이 디코더에 넘긴다. }
  var LStream := TStreamAdapter.Create(TBytesStream.Create(ABytes), soOwned) as IStream;

  if LWic.CreateDecoderFromStream(LStream, GUID_NULL, WICDecodeMetadataCacheOnLoad, LDecoder) <> S_OK then
  begin
    Exit;
  end;

  if LDecoder.GetFrame(0, LFrame) <> S_OK then
  begin
    Exit;
  end;

  if LWic.CreateFormatConverter(LConv) <> S_OK then
  begin
    Exit;
  end;

  { D2D 가 받는 형식으로 통일 — 프리멀티플라이드 BGRA. }
  if LConv.Initialize(TWic.Upright(LFrame, TWic.OrientationOf(LFrame)), GUID_WICPixelFormat32bppPBGRA,
       WICBitmapDitherTypeNone, nil, 0.0, WICBitmapPaletteTypeCustom) <> S_OK then
  begin
    Exit;
  end;

  if LConv.GetSize(LW, LH) <> S_OK then
  begin
    Exit;
  end;

  if (LW = 0) or (LH = 0) then
  begin
    Exit;
  end;

  SetLength(ABuffer, Integer(LW) * Integer(LH));
  if LConv.CopyPixels(nil, LW * SizeOf(Cardinal), Length(ABuffer) * SizeOf(Cardinal),
       PByte(ABuffer)) <> S_OK then
  begin
    ABuffer := nil;
    Exit;
  end;

  AWidth := Integer(LW);
  AHeight := Integer(LH);
  Result := True;
end;

function EncodeBufferToPng(const ABuffer: TArray<Cardinal>; AWidth, AHeight: Integer;
  APremultiplied: Boolean = False): TBytes;
var
  LWic: IWICImagingFactory;
  LEncoder: IWICBitmapEncoder;
  LFrame: IWICBitmapFrameEncode;
  LProps: IPropertyBag2;
begin
  Result := nil;

  if (AWidth <= 0) or (AHeight <= 0) or (Length(ABuffer) < AWidth * AHeight) then
  begin
    Exit;
  end;

  if CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER,
       IID_IWICImagingFactory, LWic) <> S_OK then
  begin
    Exit;
  end;

  var LMem := TMemoryStream.Create;
  try
    { soReference — 어댑터가 스트림 수명을 갖지 않는다(여기서 해제한다). }
    var LStream := TStreamAdapter.Create(LMem, soReference) as IStream;

    if (LWic.CreateEncoder(GUID_ContainerFormatPng, GUID_NULL, LEncoder) <> S_OK)
      or (LEncoder.Initialize(LStream, WICBitmapEncoderNoCache) <> S_OK) then
    begin
      Exit;
    end;

    if (LEncoder.CreateNewFrame(LFrame, LProps) <> S_OK)
      or (LFrame.Initialize(LProps) <> S_OK) then
    begin
      Exit;
    end;

    if LFrame.SetSize(AWidth, AHeight) <> S_OK then
    begin
      Exit;
    end;

    { 주의: <b>받은 그대로의 형식을 적는다.</b> 프리멀티플라이드 버퍼를 <c>BGRA</c> 라고 적으면
      PNG 뷰어가 알파를 한 번 더 나누지 않아 <b>반투명한 자리가 어둡게</b> 굳는다. }
    var LFormat := GUID_WICPixelFormat32bppBGRA;

    if APremultiplied then
    begin
      LFormat := GUID_WICPixelFormat32bppPBGRA;
    end;

    if LFrame.SetPixelFormat(LFormat) <> S_OK then
    begin
      Exit;
    end;

    { 주의: 인코더가 그 형식을 못 받으면 <c>SetPixelFormat</c> 이 <b>가장 가까운 것</b>으로 바꿔
      돌려준다 — 우리가 넘기는 줄 크기는 그대로이므로 32bpp 가 아니게 바뀌면 포기한다. }
    if not IsEqualGUID(LFormat, GUID_WICPixelFormat32bppBGRA)
      and not IsEqualGUID(LFormat, GUID_WICPixelFormat32bppPBGRA) then
    begin
      Exit;
    end;

    { a PNG holds no multiplied colours: the encoder asks for BGRA instead of PBGRA, and writes what it is given }
    var LPixels := ABuffer;
    if APremultiplied and IsEqualGUID(LFormat, GUID_WICPixelFormat32bppBGRA) then
    begin
      LPixels := Copy(ABuffer, 0, AWidth * AHeight);
      for var I := 0 to High(LPixels) do
      begin
        var LAlpha := LPixels[I] shr 24;
        if (LAlpha = 0) or (LAlpha = 255) then
          Continue;
        var LHalf := LAlpha div 2;
        LPixels[I] := (LAlpha shl 24) or
          (Min(((LPixels[I] shr 16) and 255) * 255 + LHalf, 255 * LAlpha) div LAlpha shl 16) or
          (Min(((LPixels[I] shr 8) and 255) * 255 + LHalf, 255 * LAlpha) div LAlpha shl 8) or
          (Min((LPixels[I] and 255) * 255 + LHalf, 255 * LAlpha) div LAlpha);
      end;
    end;

    if LFrame.WritePixels(AHeight, AWidth * SizeOf(Cardinal),
         AWidth * AHeight * SizeOf(Cardinal), PByte(LPixels)) <> S_OK then
    begin
      Exit;
    end;

    if (LFrame.Commit <> S_OK) or (LEncoder.Commit <> S_OK) then
    begin
      Exit;
    end;

    SetLength(Result, LMem.Size);

    if LMem.Size > 0 then
    begin
      Move(LMem.Memory^, Result[0], LMem.Size);
    end;
  finally
    { 주의: 인코더·프레임을 먼저 놓아야 스트림에 물린 참조가 풀린다. }
    LFrame := nil;
    LEncoder := nil;
    LMem.Free;
  end;
end;

function DecodeIconToBuffer(AIcon: HICON; out AWidth, AHeight: Integer;
  out ABuffer: TArray<Cardinal>): Boolean;
var
  LWic: IWICImagingFactory;
  LBmp: IWICBitmap;
  LConv: IWICFormatConverter;
  LW: UINT;
  LH: UINT;
begin
  Result := False;
  AWidth := 0;
  AHeight := 0;
  ABuffer := nil;

  if AIcon = 0 then
  begin
    Exit;
  end;

  if CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER,
       IID_IWICImagingFactory, LWic) <> S_OK then
  begin
    Exit;
  end;

  { 주의: WIC 가 아이콘의 AND 마스크를 알파로 풀어 준다 — 키 색을 가정해 픽셀을 훑던
    옛 방식은 아이콘에 그 색이 실제로 쓰이면 그 자리를 뚫어 버렸다. }
  if LWic.CreateBitmapFromHICON(AIcon, LBmp) <> S_OK then
  begin
    Exit;
  end;

  if LWic.CreateFormatConverter(LConv) <> S_OK then
  begin
    Exit;
  end;

  if LConv.Initialize(LBmp, GUID_WICPixelFormat32bppPBGRA,
       WICBitmapDitherTypeNone, nil, 0.0, WICBitmapPaletteTypeCustom) <> S_OK then
  begin
    Exit;
  end;

  if LConv.GetSize(LW, LH) <> S_OK then
  begin
    Exit;
  end;

  if (LW = 0) or (LH = 0) then
  begin
    Exit;
  end;

  SetLength(ABuffer, Integer(LW) * Integer(LH));
  if LConv.CopyPixels(nil, LW * SizeOf(Cardinal), Length(ABuffer) * SizeOf(Cardinal),
       PByte(ABuffer)) <> S_OK then
  begin
    ABuffer := nil;
    Exit;
  end;

  AWidth := Integer(LW);
  AHeight := Integer(LH);
  Result := True;
end;

function LoadImageSource(const ASource: string; out ABytes: TBytes): Boolean;
begin
  Result := False;
  ABytes := nil;

  if ASource = '' then
  begin
    Exit;
  end;

  if ASource.StartsWith('data:', True) then
  begin
    { RFC 2397 — data:[<mime>][;base64],<payload>. 콤마 앞이 헤더다. }
    var LComma := ASource.IndexOf(',');
    if LComma < 0 then
    begin
      Exit;
    end;

    var LHeader := ASource.Substring(0, LComma);
    var LPayload := ASource.Substring(LComma + 1);

    { 주의: ';base64' 의 대소문자는 규정돼 있지 않다 — 소문자로 낮춰 비교한다
      (litehtml 컨테이너가 같은 이유로 물렸던 자리다). }
    if LHeader.ToLower.Contains(';base64') then
    begin
      try
        ABytes := TNetEncoding.Base64.DecodeStringToBytes(LPayload);
      except
        { 잘못된 base64 — 그림 없이 진행한다. 예외를 올리면 토스트 하나가 앱을 세운다. }
        ABytes := nil;
      end;
    end
    else
    begin
      ABytes := TEncoding.UTF8.GetBytes(TNetEncoding.URL.Decode(LPayload));
    end;

    Result := Length(ABytes) > 0;
    Exit;
  end;

  { 스킴이 붙어 있는데 data: 가 아니면 파일 경로가 아니다(http/https 등) — 받아오지 않는다. }
  if ASource.Contains('://') then
  begin
    Exit;
  end;

  if not TFile.Exists(ASource) then
  begin
    Exit;
  end;

  try
    ABytes := TFile.ReadAllBytes(ASource);
  except
    ABytes := nil;
  end;

  Result := Length(ABytes) > 0;
end;

function StripAccelerator(const AText: string; out AUnderlinePos: Integer): string;
var
  I, LLen: Integer;
begin
  AUnderlinePos := -1;
  if Pos('&', AText) = 0 then
  begin
    Result := AText;
    Exit;
  end;

  SetLength(Result, Length(AText));
  LLen := 0;
  I := 1;
  while I <= Length(AText) do
  begin
    if (AText[I] = '&') and (I < Length(AText)) then
    begin
      if AText[I + 1] = '&' then
      begin
        Inc(LLen);
        Result[LLen] := '&';
        Inc(I, 2);
      end
      else
      begin
        AUnderlinePos := LLen;
        Inc(I);
      end;
    end
    else
    begin
      Inc(LLen);
      Result[LLen] := AText[I];
      Inc(I);
    end;
  end;
  SetLength(Result, LLen);
end;

procedure TD2DCanvas.StoreLayout(const AKey: TLayoutKey; const ALayout: IDWriteTextLayout);
begin
  { 레이아웃 캐시 크기 제한 — 브러시 캐시와 동일한 partial eviction 전략.
    초과 시 가장 오래된 일부만 버려 다음 paint 의 재생성 스파이크를 완화한다.
    레이아웃은 DWrite(디바이스 독립) 객체라 D2D 디바이스 손실과 무관하게 유효. }
  if FLayoutCache.Count >= 1024 then
  begin
    var LKeys := FLayoutCache.Keys.ToArray;
    for var I := 0 to Min(255, Length(LKeys) - 1) do
      FLayoutCache.Remove(LKeys[I]);
  end;

  FLayoutCache.Add(AKey, ALayout);
end;

procedure TD2DCanvas.DrawText(const AText: string; AX, AY: Integer;
  AColor: TColor; AAlpha: Single);
var
  LBrush: ID2D1SolidColorBrush;
  LFormat: IDWriteTextFormat;
  LLayout: IDWriteTextLayout;
  LDisplayText: string;
  LUnderlinePos: Integer;
  LRange: TDwriteTextRange;
  LKey: TLayoutKey;
begin
  LBrush := GetBrush(AColor, AAlpha);
  { FillRect 와 동일한 device-loss nil 가드 }
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  LFormat := GetTextFormat;
  if LFormat = nil then
  begin
    Exit;
  end;

  if FLiteralText then
  begin
    LDisplayText := AText;
    LUnderlinePos := -1;
  end
  else
    LDisplayText := StripAccelerator(AText, LUnderlinePos);

  { 주의: Windows 는 Alt 를 누르기 전까지 액셀러레이터 밑줄을 숨긴다(keyboard cues).
    숨김 상태에서는 밑줄 위치를 -1 로 낮춘다 — 캐시 키까지 달라져야 밑줄이 그려진
    레이아웃이 그대로 재사용되는 일이 없다. }
  if not ShowAccelerators then
  begin
    LUnderlinePos := -1;
  end;

  { 레이아웃 캐시 조회 — 키: 'T' + 폰트키 + 밑줄위치 + 텍스트. 고정 크기(2000x200),
    NO_WRAP/LEADING/NEAR 는 메서드 프리픽스 'T' 가 보장. }
  LKey := MakeLayoutKey('T', 0, 0, 0, LUnderlinePos, LDisplayText);
  if not FLayoutCache.TryGetValue(LKey, LLayout) then
  begin
    GDWriteFactory.CreateTextLayout(PWideChar(LDisplayText), Length(LDisplayText),
      LFormat, 2000, 200, LLayout);
    if LLayout = nil then
    begin
      Exit;
    end;

    LLayout.SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
    LLayout.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_LEADING);
    LLayout.SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_NEAR);

    if LUnderlinePos >= 0 then
    begin
      LRange.startPosition := LUnderlinePos;
      LRange.length := 1;
      LLayout.SetUnderline(True, LRange);
    end;

    StoreLayout(LKey, LLayout);
  end;

  Drawn^.DrawTextLayout(D2DPointF(AX, AY), LLayout, LBrush, D2D_DRAW_TEXT_COLOR_FONT);
end;

function IsHangulSyllable(AChar: Char): Boolean; inline;
begin
  Result := (AChar >= #$AC00) and (AChar <= #$D7A3);
end;

// 주의: DirectWrite 는 UAX #14 대로 한글 음절 사이를 <b>어디서나</b> 끊는다 — 「지금」이
//   「지/금」으로 갈린다. CSS 의 word-break: keep-all 에 해당하는 설정이 없으므로 붙은
//   음절 사이에 WORD JOINER(U+2060, 폭 없음·줄바꿈 금지)를 끼워 띄어쓰기에서만 줄을
//   바꾸게 한다. 한 낱말이 폭보다 길면 WRAP 모드가 글자 단위로 끊어 주므로 넘치지 않는다.
//   주의: 줄바꿈으로 재는 쪽(TextHeightForWidth)과 그리는 쪽(DrawTextRect)이 <b>같이</b> 써야 한다 —
//   한쪽만 쓰면 잰 줄 수와 그린 줄 수가 달라 글자가 잘린다.
//   AUnderlinePos(0 기준)는 끼운 글자 수만큼 뒤로 민다.
function KeepHangulWords(const AText: string; var AUnderlinePos: Integer): string;
begin
  var LCount := 0;
  for var I := 2 to Length(AText) do
  begin
    if IsHangulSyllable(AText[I - 1]) and IsHangulSyllable(AText[I]) then
    begin
      Inc(LCount);
    end;
  end;

  if LCount = 0 then
  begin
    Exit(AText);
  end;

  var LOldPos := AUnderlinePos;
  SetLength(Result, Length(AText) + LCount);
  var LLen := 0;
  for var I := 1 to Length(AText) do
  begin
    if (I > 1) and IsHangulSyllable(AText[I - 1]) and IsHangulSyllable(AText[I]) then
    begin
      Inc(LLen);
      Result[LLen] := #$2060;

      if (LOldPos >= 0) and (I - 1 <= LOldPos) then
      begin
        Inc(AUnderlinePos);
      end;
    end;

    Inc(LLen);
    Result[LLen] := AText[I];
  end;
end;

function TD2DCanvas.RectTextLayout(const ARect: TRect; const AText: string; AAlignment: TAlignment;
  APadding: Integer; ATrimming, AUnderline, AStrikeOut: Boolean; out AOrigin: TD2D1Point2F;
  out AKey: TLayoutKey): IDWriteTextLayout;
var
  LFormat: IDWriteTextFormat;
  LLayout: IDWriteTextLayout;
  LRect: TD2D1RectF;
  LDisplayText: string;
  LUnderlinePos: Integer;
  LRange: TDwriteTextRange;
  LTrimming: TDwriteTrimming;
  LTrimmingSign: IDWriteInlineObject;
begin
  Result := nil;

  LFormat := GetTextFormat;
  if LFormat = nil then
  begin
    Exit;
  end;

  if FLiteralText then
  begin
    LDisplayText := AText;
    LUnderlinePos := -1;
  end
  else
    LDisplayText := StripAccelerator(AText, LUnderlinePos);

  { keyboard cues — Alt 를 누르기 전에는 밑줄을 숨긴다(위 DrawText 주석 참조). }
  if not ShowAccelerators then
  begin
    LUnderlinePos := -1;
  end;

  if not ATrimming then
  begin
    LDisplayText := KeepHangulWords(LDisplayText, LUnderlinePos);
  end;

  LRect := Winapi.D2D1.D2D1RectF(ARect.Left + APadding, ARect.Top,
    ARect.Right - APadding, ARect.Bottom);

  { 좁은 컬럼에서 패딩으로 rect가 역전되면 CreateTextLayout이 음수 너비로 AV 가능 }
  if (LRect.right <= LRect.left) or (LRect.bottom <= LRect.top) then
  begin
    Exit;
  end;

  AOrigin := D2DPointF(LRect.left, LRect.top);

  { 레이아웃 캐시 조회 — 키: 'R' + 폰트키 + 크기 + 정렬 + 말줄임 + 밑줄위치 + 텍스트.
    셀 rect 는 정수 픽셀이므로 너비/높이를 정수로 라운딩해 키에 포함(부호 안전).
    ParagraphAlignment(CENTER) 은 메서드 프리픽스 'R' 이 보장. }
  { 주의: 밑줄·취소선도 <b>키에 넣는다</b> — 레이아웃에 구워지는 값이라, 키에서 빠지면 같은
    글자를 밑줄 있는 채로 한 번 그린 뒤에는 꺼도 계속 밑줄이 나온다. }
  AKey := MakeLayoutKey('R', Round(LRect.right - LRect.left), Round(LRect.bottom - LRect.top),
    Ord(AAlignment) or (Ord(ATrimming) shl 4) or (Ord(AUnderline) shl 5) or (Ord(AStrikeOut) shl 6),
    LUnderlinePos, LDisplayText);
  if not FLayoutCache.TryGetValue(AKey, LLayout) then
  begin
    GDWriteFactory.CreateTextLayout(PWideChar(LDisplayText), Length(LDisplayText),
      LFormat, LRect.right - LRect.left, LRect.bottom - LRect.top, LLayout);
    if LLayout = nil then
    begin
      Exit;
    end;

    if ATrimming then
      LLayout.SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP)
    else
      LLayout.SetWordWrapping(DWRITE_WORD_WRAPPING_WRAP);
    LLayout.SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);

    case AAlignment of
      taLeftJustify:  LLayout.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_LEADING);
      taCenter:       LLayout.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_CENTER);
      taRightJustify: LLayout.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_TRAILING);
    end;

    { 말줄임 설정 — TrimmingSign 은 Format 고정이므로 한 번만 생성 후 재사용.
      셀 1개마다 CreateEllipsisTrimmingSign 호출하면 DWrite 가 매번 ellipsis glyph
      shaping 을 다시 수행해 그리드 paint FPS 크게 하락. }
    if ATrimming then
    begin
      LTrimming.granularity := DWRITE_TRIMMING_GRANULARITY_CHARACTER;
      LTrimming.delimiter := 0;
      LTrimming.delimiterCount := 0;
      if (FCachedTrimSign = nil) or (FCachedTrimSignKey <> FFormatKeys[FFormatSlot]) then
      begin
        GDWriteFactory.CreateEllipsisTrimmingSign(LFormat, FCachedTrimSign);
        FCachedTrimSignKey := FFormatKeys[FFormatSlot];
      end;
      LTrimmingSign := FCachedTrimSign;
      LLayout.SetTrimming(LTrimming, LTrimmingSign);
    end;

    if LUnderlinePos >= 0 then
    begin
      LRange.startPosition := LUnderlinePos;
      LRange.length := 1;
      LLayout.SetUnderline(True, LRange);
    end;

    { 글자 전체 밑줄·취소선 — DWrite 는 굵기·위치를 폰트 메트릭에서 가져온다. }
    if AUnderline or AStrikeOut then
    begin
      LRange.startPosition := 0;
      LRange.length := Length(LDisplayText);

      if AUnderline then
      begin
        LLayout.SetUnderline(True, LRange);
      end;

      if AStrikeOut then
      begin
        LLayout.SetStrikethrough(True, LRange);
      end;
    end;

    StoreLayout(AKey, LLayout);
  end;

  Result := LLayout;

  if Assigned(GTextFitProbe) then
  begin
    var LAt := ARect;
    var LTransform := CurrentTransform;
    LAt.Offset(Round(LTransform._31), Round(LTransform._32));
    if ATrimming then
    begin
      var LNeeded: Integer := Ceil(MeasureText(LDisplayText).cx);
      var LRoom := ARect.Width - APadding * 2;
      if LNeeded > LRoom then
        GTextFitProbe(LDisplayText, LAt, LNeeded, LRoom, False);
    end
    else
    begin
      var LMetrics: TDwriteTextMetrics;
      if Succeeded(LLayout.GetMetrics(LMetrics)) and (LMetrics.height > ARect.Height + 1) then
        GTextFitProbe(LDisplayText, LAt, Ceil(LMetrics.height), ARect.Height, True);
    end;
  end;
end;

procedure TD2DCanvas.DrawTextRect(const ARect: TRect; const AText: string;
  AAlignment: TAlignment; AColor: TColor; AAlpha: Single; APadding: Integer;
  ATrimming: Boolean; AUnderline: Boolean; AStrikeOut: Boolean);
var
  LOrigin: TD2D1Point2F;
  LKey: TLayoutKey;
begin
  var LBrush := GetBrush(AColor, AAlpha);
  { FillRect 와 동일한 device-loss nil 가드 }
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  var LLayout := RectTextLayout(ARect, AText, AAlignment, APadding, ATrimming, AUnderline, AStrikeOut, LOrigin, LKey);
  if LLayout <> nil then
  begin
    Drawn^.DrawTextLayout(LOrigin, LLayout, LBrush, D2D_DRAW_TEXT_COLOR_FONT);
  end;
end;

procedure TD2DCanvas.DrawTextGlow(const ARect: TRect; const AText: string; AAlignment: TAlignment;
  AGlowColor: TColor; ABlur, AIntensity, AAlpha: Single; APadding: Integer; ATrimming: Boolean;
  AUnderline, AStrikeOut: Boolean);
const
  { 흐린 그림은 표준편차가 이만한 화소면 충분하다 — 그보다 촘촘해도 눈에 보이는 차이가 없다. }
  BLUR_PIXELS = 4.0;
  { 한 장의 화소 수 상한(BGRA 16MB). 넘으면 성기게 굽는다. }
  MASK_PIXELS = 4 * 1024 * 1024;
  MASK_SIDE = 8192;
  DENSITY_STEPS = 4096;
  BLUR_STEPS = 16;
var
  LOrigin: TD2D1Point2F;
  LKey: TLayoutKey;
  LOverhang: TDwriteOverhangMetrics;
  LMetrics: TDwriteTextMetrics;
  LDpiX, LDpiY: Single;
begin
  if FTarget = nil then
  begin
    Exit;
  end;

  var LLayout := RectTextLayout(ARect, AText, AAlignment, APadding, ATrimming, AUnderline, AStrikeOut, LOrigin, LKey);
  if (LLayout = nil) or not Succeeded(LLayout.GetMetrics(LMetrics)) or
     not Succeeded(LLayout.GetOverhangMetrics(LOverhang)) then
  begin
    Exit;
  end;

  { 화면에 놓이는 배율 — 변환과 렌더타깃의 DPI(고해상도 비트맵 캔버스)를 함께 본다. }
  var LTransform := CurrentTransform;
  FTarget.GetDpi(LDpiX, LDpiY);
  var LScale: Single := Max(Hypot(LTransform._11, LTransform._12), Hypot(LTransform._21, LTransform._22)) * LDpiX / 96;
  if IsNan(LScale) or IsInfinite(LScale) or (LScale < 0.001) then
  begin
    Exit;
  end;

  { 글자가 실제로 덮는 자리(레이아웃 상자 기준). 상자 밖으로 넘친 글자와 밑줄까지 넣는다. }
  var LInkLeft: Single := Min(LMetrics.left, -LOverhang.left);
  var LInkTop: Single := Min(LMetrics.top, -LOverhang.top);
  var LInkWidth: Single := Max(LMetrics.left + LMetrics.width, LMetrics.layoutWidth + LOverhang.right) - LInkLeft;
  var LInkHeight: Single := Max(LMetrics.top + LMetrics.height, LMetrics.layoutHeight + LOverhang.bottom) - LInkTop;
  if (LInkWidth <= 0) or (LInkHeight <= 0) then
  begin
    Exit;
  end;

  { 주의: 캔버스 한 단위에 화소 몇 개로 구울지. 흐림이 크면 배율과 무관해져서, 확대·축소 애니메이션에서도 한 장을
    계속 쓰고 메모리도 흐림이 클수록 준다. 배율이 그대로 드러나는 작은 흐림은 1/4 단위로 올려 잡는다. }
  var LBlur: Single := Max(1, Round(ABlur * BLUR_STEPS)) / BLUR_STEPS;
  var LDensity: Single := Min(Ceil(Min(LScale, 1000) * 4) / 4, BLUR_PIXELS / LBlur);
  LDensity := Min(LDensity, MASK_SIDE / (Max(LInkWidth, LInkHeight) + LBlur * 8));
  LDensity := Min(LDensity, Sqrt(MASK_PIXELS / ((LInkWidth + LBlur * 8) * (LInkHeight + LBlur * 8))));
  var LDensityStep := Max(1, Round(LDensity * DENSITY_STEPS));
  LDensity := LDensityStep / DENSITY_STEPS;

  var LPad := Ceil(LBlur * LDensity * 3) + 1;
  var LSize: TD2D1SizeU;
  LSize.width := Ceil(LInkWidth * LDensity) + LPad * 2;
  LSize.height := Ceil(LInkHeight * LDensity) + LPad * 2;

  { 주의: 색·세기·투명도는 키에 없다 — 알파만 굽고 색은 그릴 때 입히므로, 색을 바꾸는 애니메이션도 한 장을 쓴다. }
  var LCacheKey := Format('glow|%s|%d|%d|%d|%d|%d|%d|%s', [LKey.FontKey, LKey.Width, LKey.Height, LKey.Flags,
    LKey.UnderlinePos, Round(LBlur * BLUR_STEPS), LDensityStep, LKey.Text]);
  var LMask := FShadowCache.Find(LCacheKey);
  if LMask = nil then
  begin
    LMask := BakeBlurred(LSize, LBlur * LDensity, D2D1ColorF(1, 1, 1, 1),
      procedure(AContext: ID2D1DeviceContext; ABrush: ID2D1SolidColorBrush)
      begin
        AContext.SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
        AContext.SetTransform(TD2D1Matrix3x2F.Scale(LDensity, LDensity, D2D1PointF(0, 0)) *
          TD2D1Matrix3x2F.Translation(LPad - LInkLeft * LDensity, LPad - LInkTop * LDensity));
        AContext.DrawTextLayout(D2DPointF(0, 0), LLayout, ABrush, D2D_DRAW_TEXT_COLOR_FONT);
        AContext.SetTransform(TD2D1Matrix3x2F.Identity);
      end);
    if LMask = nil then
    begin
      { 흐리지 못하는 환경 — 글자는 부르는 쪽이 그린다. 매 프레임 남기지 않도록 한 번만 적는다. }
      if not FShadowFallbackLogged then
      begin
        TLog.Instance.Warn(SRes(@SDirect2DShadowBitmapBakeFailedFormat, [ClassName]), 'D2D');
        FShadowFallbackLogged := True;
      end;

      Exit;
    end;

    FShadowCache.Add(LCacheKey, LMask, Int64(LSize.width) * LSize.height * 4);
  end;

  var LDest: TD2D1RectF;
  LDest.left := LOrigin.x + LInkLeft - LPad / LDensity;
  LDest.top := LOrigin.y + LInkTop - LPad / LDensity;
  LDest.right := LDest.left + LSize.width / LDensity;
  LDest.bottom := LDest.top + LSize.height / LDensity;

  { 주의: FillOpacityMask 는 도형 안티에일리어싱이 꺼져 있어야 그린다(아니면 프레임 전체가 D2DERR_WRONG_STATE). }
  var LMode := FTarget.GetAntialiasMode;
  FTarget.SetAntialiasMode(D2D1_ANTIALIAS_MODE_ALIASED);
  try
    { 1 을 넘는 세기는 겹쳐 그린다. }
    while AIntensity > 0.002 do
    begin
      var LBrush := GetBrush(AGlowColor, AAlpha * Min(AIntensity, 1));
      if LBrush = nil then
      begin
        Break;
      end;

      Drawn^.FillOpacityMask(LMask, LBrush, D2D1_OPACITY_MASK_CONTENT_GRAPHICS, @LDest, nil);
      AIntensity := AIntensity - 1;
    end;
  finally
    FTarget.SetAntialiasMode(LMode);
  end;
end;

procedure TD2DCanvas.DrawTextRectHighlight(const ARect: TRect; const AText: string;
  AAlignment: TAlignment; AColor: TColor; const AHighlight: string;
  AHighlightColor: TColor; AHighlightBg: TColor; AAlpha: Single;
  APadding: Integer; ATrimming: Boolean);
var
  LBrush: ID2D1SolidColorBrush;
  LHiBrush: ID2D1SolidColorBrush;
  LFormat: IDWriteTextFormat;
  LLayout: IDWriteTextLayout;
  LRect: TD2D1RectF;
  LDisplayText: string;
  LLowerText: string;
  LLowerNeedle: string;
  LUnderlinePos: Integer;
  LRange: TDwriteTextRange;
  LTrimming: TDwriteTrimming;
  LTrimmingSign: IDWriteInlineObject;
  LMetrics: array[0..31] of TDwriteHitTestMetrics;
  LActual: UINT32;
  LPos: Integer;
begin
  { 강조어가 없으면 일반 경로로 — 레이아웃 캐시를 그대로 쓰는 쪽이 훨씬 빠르다. }
  if AHighlight = '' then
  begin
    DrawTextRect(ARect, AText, AAlignment, AColor, AAlpha, APadding, ATrimming);

    Exit;
  end;

  LBrush := GetBrush(AColor, AAlpha);
  if (FTarget = nil) or (LBrush = nil) then
  begin
    Exit;
  end;

  LFormat := GetTextFormat;
  if LFormat = nil then
  begin
    Exit;
  end;

  if FLiteralText then
  begin
    LDisplayText := AText;
    LUnderlinePos := -1;
  end
  else
    LDisplayText := StripAccelerator(AText, LUnderlinePos);
  if not ShowAccelerators then
  begin
    LUnderlinePos := -1;
  end;

  { 일치가 하나도 없으면 역시 일반 경로 — 굳이 캐시를 버릴 이유가 없다. }
  LLowerText := LowerCase(LDisplayText);
  LLowerNeedle := LowerCase(AHighlight);
  if Pos(LLowerNeedle, LLowerText) = 0 then
  begin
    DrawTextRect(ARect, AText, AAlignment, AColor, AAlpha, APadding, ATrimming);

    Exit;
  end;

  LRect := Winapi.D2D1.D2D1RectF(ARect.Left + APadding, ARect.Top,
    ARect.Right - APadding, ARect.Bottom);

  if (LRect.right <= LRect.left) or (LRect.bottom <= LRect.top) then
  begin
    Exit;
  end;

  { 주의: 캐시를 쓰지 않고 매번 만든다 — 아래에서 범위 서식을 얹기 때문에, 캐시에 넣으면
    같은 문자열을 그리는 다른 셀까지 강조된 채로 나온다. }
  GDWriteFactory.CreateTextLayout(PWideChar(LDisplayText), Length(LDisplayText),
    LFormat, LRect.right - LRect.left, LRect.bottom - LRect.top, LLayout);
  if LLayout = nil then
  begin
    Exit;
  end;

  if ATrimming then
  begin
    LLayout.SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
  end
  else
  begin
    LLayout.SetWordWrapping(DWRITE_WORD_WRAPPING_WRAP);
  end;

  LLayout.SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);

  case AAlignment of
    taLeftJustify:  LLayout.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_LEADING);
    taCenter:       LLayout.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_CENTER);
    taRightJustify: LLayout.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_TRAILING);
  end;

  if ATrimming then
  begin
    LTrimming.granularity := DWRITE_TRIMMING_GRANULARITY_CHARACTER;
    LTrimming.delimiter := 0;
    LTrimming.delimiterCount := 0;
    if (FCachedTrimSign = nil) or (FCachedTrimSignKey <> FFormatKeys[FFormatSlot]) then
    begin
      GDWriteFactory.CreateEllipsisTrimmingSign(LFormat, FCachedTrimSign);
      FCachedTrimSignKey := FFormatKeys[FFormatSlot];
    end;

    LTrimmingSign := FCachedTrimSign;
    LLayout.SetTrimming(LTrimming, LTrimmingSign);
  end;

  if LUnderlinePos >= 0 then
  begin
    LRange.startPosition := LUnderlinePos;
    LRange.length := 1;
    LLayout.SetUnderline(True, LRange);
  end;

  LHiBrush := GetBrush(AHighlightColor, AAlpha);

  { 모든 일치에 대해 ①배경을 칠하고 ②그 범위의 글자색을 바꾼다.
    배경은 DrawTextLayout 전에 칠해야 글자가 위로 온다. }
  LPos := Pos(LLowerNeedle, LLowerText);
  while LPos > 0 do
  begin
    LRange.startPosition := LPos - 1;              { DWrite 는 0-based }
    LRange.length := Length(LLowerNeedle);

    if AHighlightBg <> clNone then
    begin
      LActual := 0;
      if Succeeded(LLayout.HitTestTextRange(LRange.startPosition, LRange.length,
        LRect.left, LRect.top, LMetrics[0], Length(LMetrics), LActual)) then
      begin
        for var I := 0 to Integer(LActual) - 1 do
        begin
          FillRect(Rect(Round(LMetrics[I].left), Round(LMetrics[I].top),
            Round(LMetrics[I].left + LMetrics[I].width),
            Round(LMetrics[I].top + LMetrics[I].height)), AHighlightBg, AAlpha);
        end;
      end;
    end;

    if LHiBrush <> nil then
    begin
      LLayout.SetDrawingEffect(LHiBrush, LRange);
    end;

    LPos := Pos(LLowerNeedle, LLowerText, LPos + Length(LLowerNeedle));
  end;

  Drawn^.DrawTextLayout(D2DPointF(LRect.left, LRect.top), LLayout, LBrush, D2D_DRAW_TEXT_COLOR_FONT);
end;

function TD2DCanvas.TextWidth(const AText: string): Integer;
{ TODO: IDWriteTextLayout creation is expensive. Consider pooling for grid paint cycles. }
var
  LFormat: IDWriteTextFormat;
  LLayout: IDWriteTextLayout;
  LMetrics: TDwriteTextMetrics;
  LFontKey: string;
  LInner: TDictionary<string, Integer>;
  LText: string;
  LUnderlinePos: Integer;
begin
  Result := 0;
  if AText = '' then
  begin
    Exit;
  end;

  { 주의: <b>그리는 것과 같은 문자열을 잰다.</b> <see cref="DrawText"/>·<see cref="DrawTextRect"/>
    는 '&' 를 액셀러레이터 표시로 보고 떼어 낸 뒤 그린다 — 여기서만 원문을 재면
    <b>'&' 한 글자만큼 넓게</b> 나와, 재서 배치하는 쪽(버튼 캡션 가운데 맞춤 등)이 조용히
    어긋난다. 두 경로가 같은 규칙을 지나게 한다. }
  if FLiteralText then
  begin
    LText := AText;
    LUnderlinePos := -1;
  end
  else
    LText := StripAccelerator(AText, LUnderlinePos);

  { SetFont 직후엔 FFormatSlot/FFormatKeys 가 이전 폰트를 가리킨다(stale) — 그대로
    캐시를 조회하면 이전 폰트로 측정된 값이 반환된다. 캐시 조회 전에 GetTextFormat 으로
    슬롯/키를 현재 폰트 기준으로 갱신하고, 반환된 포맷을 측정에 그대로 사용한다
    (슬롯 캐시 히트 시 문자열 비교 2회뿐이라 핫패스 비용 미미). }
  LFormat := GetTextFormat;
  if LFormat = nil then
  begin
    Exit;
  end;

  { 캐시 조회: 폰트키(외부) → 텍스트(내부). 핫패스에서 키 문자열 결합을 제거 —
    외부 키는 이미 존재하는 폰트키 문자열, 내부 키는 텍스트 그대로 사용. }
  LFontKey := FFormatKeys[FFormatSlot];
  if FTextWidthCache.TryGetValue(LFontKey, LInner) then
  begin
    { 주의: 캐시 키도 <b>떼어 낸 문자열</b>이어야 한다 — 'OK' 와 '&OK' 는 같은 폭인데 원문을
      키로 쓰면 항목이 둘로 갈린다(값은 같으니 결과는 맞고 캐시만 낭비된다). }
    if LInner.TryGetValue(LText, Result) then
      Exit;
  end;

  GDWriteFactory.CreateTextLayout(PWideChar(LText), Length(LText), LFormat,
    10000, 200, LLayout);
  if LLayout = nil then
  begin
    Exit;
  end;

  LLayout.GetMetrics(LMetrics);
  Result := Ceil(LMetrics.widthIncludingTrailingWhitespace);

  { 캐시 저장 — 폰트키별 내부 딕셔너리 확보 후 추가. 캐시 크기 제한 (메모리 보호) }
  if not FTextWidthCache.TryGetValue(LFontKey, LInner) then
  begin
    { 주의: 글꼴 열쇠의 수에도 상한을 둔다. 글자 크기를 연속으로 바꿔 가며 그리는 화면(확대·축소)은 크기마다
      열쇠가 하나씩 생겨 캐시가 끝없이 자란다. 넘으면 통째로 비운다 — 다시 재는 값이 메모리가 새는 것보다 싸다. }
    if FTextWidthCache.Count >= 64 then
    begin
      FTextWidthCache.Clear;
    end;

    LInner := TDictionary<string, Integer>.Create;
    FTextWidthCache.Add(LFontKey, LInner);
  end;

  // 같은 텍스트는 같은 너비 — 방어적으로 AddOrSetValue 사용(덮어써도 무해)
  if LInner.Count < 2000 then
    LInner.AddOrSetValue(LText, Result);
end;

function TD2DCanvas.TextHeight(const AText: string): Integer;
var
  LFormat: IDWriteTextFormat;
  LLayout: IDWriteTextLayout;
  LMetrics: TDwriteTextMetrics;
  LStr: string;
begin
  Result := 0;

  { SetFont 직후 stale 폰트키로 캐시를 조회하지 않도록 먼저 GetTextFormat 으로
    FFormatSlot/FFormatKeys 를 현재 폰트 기준으로 갱신한다. }
  LFormat := GetTextFormat;
  if LFormat = nil then
  begin
    Exit;
  end;

  { TextHeight는 동일 폰트에서 항상 같은 값 — 폰트키로 캐시 }
  if (FCachedTextHeightKey <> '') and (FFormatKeys[FFormatSlot] = FCachedTextHeightKey) then
    Exit(FCachedTextHeight);

  LStr := AText;
  if LStr = '' then
  begin
    LStr := 'Wg';
  end;

  GDWriteFactory.CreateTextLayout(PWideChar(LStr), Length(LStr), LFormat,
    10000, 200, LLayout);
  if LLayout = nil then
  begin
    Exit;
  end;

  LLayout.GetMetrics(LMetrics);
  Result := Ceil(LMetrics.height);

  FCachedTextHeight := Result;
  FCachedTextHeightKey := FFormatKeys[FFormatSlot];
end;

function CenteredTextBaseline(const AFontName: string; AFontSize: Integer; ABold, AItalic: Boolean;
  APPI, AHeight: Integer): Single;
begin
  Result := -1;
  var LD2D := TD2DCanvas.Create;
  try
    LD2D.PPI := APPI;
    LD2D.SetFont(AFontName, AFontSize, ABold, AItalic);

    var LLineHeight, LBaseline: Single;
    LD2D.MeasureTextLine(LLineHeight, LBaseline);
    if LLineHeight > 0 then
    begin
      Result := (AHeight - LLineHeight) / 2 + LBaseline;
    end;
  finally
    LD2D.Free;
  end;
end;

procedure TD2DCanvas.MeasureTextLine(out AHeight, ABaseline: Single; const AText: string);
begin
  AHeight := 0;
  ABaseline := 0;

  var LFormat := GetTextFormat;
  if LFormat = nil then
  begin
    Exit;
  end;

  { a character from a fallback font moves the line's baseline }
  var LText := if AText = '' then 'Wg' else AText;
  var LLayout: IDWriteTextLayout;
  GDWriteFactory.CreateTextLayout(PWideChar(LText), Length(LText), LFormat, 10000, 200, LLayout);
  if LLayout = nil then
  begin
    Exit;
  end;

  var LLine: TDwriteLineMetrics;
  var LCount: Cardinal := 0;
  if Succeeded(LLayout.GetLineMetrics(@LLine, 1, LCount)) and (LCount >= 1) then
  begin
    AHeight := LLine.height;
    ABaseline := LLine.baseline;
  end;
end;

function TD2DCanvas.TextHeightForWidth(const AText: string; AMaxWidth: Integer): Integer;
var
  LFormat: IDWriteTextFormat;
  LLayout: IDWriteTextLayout;
  LMetrics: TDwriteTextMetrics;
  LStr: string;
begin
  Result := 0;
  if (AText = '') or (AMaxWidth <= 0) then
  begin
    Exit;
  end;

  LFormat := GetTextFormat;
  if LFormat = nil then
  begin
    Exit;
  end;

  var LNoUnderline := -1;
  LStr := KeepHangulWords(AText, LNoUnderline);
  GDWriteFactory.CreateTextLayout(PWideChar(LStr), Length(LStr), LFormat,
    AMaxWidth, 100000, LLayout);
  if LLayout = nil then
  begin
    Exit;
  end;

  LLayout.SetWordWrapping(DWRITE_WORD_WRAPPING_WRAP);
  LLayout.GetMetrics(LMetrics);
  Result := Ceil(LMetrics.height);
end;

{ ---- 폰트 메트릭 · 히트테스트 ---- }

function TD2DCanvas.FontFamily: string;
begin
  Result := FFontFamily;
end;

function TD2DCanvas.FontSize: Single;
begin
  Result := FFontSize;
end;

function TD2DCanvas.FontBold: Boolean;
begin
  Result := FFontBold;
end;

function TD2DCanvas.FontItalic: Boolean;
begin
  Result := FFontItalic;
end;

function TD2DCanvas.GetFontMetrics: TFontMetrics;
begin
  FillChar(Result, SizeOf(Result), 0);

  if GDWriteFactory = nil then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DNoDWriteFactoryFontMetricsZero), 'D2D');
    Exit;
  end;

  var LKey := FontKey;
  if FMetricsCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LColl: IDWriteFontCollection;
  if not Succeeded(GDWriteFactory.GetSystemFontCollection(LColl, False)) then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DSystemFontCollectionFailedFontMetricsZero), 'D2D');
    Exit;
  end;

  var LIndex: UINT32;
  var LExists: BOOL;
  var LChosen := ChosenFace;
  if not Succeeded(LColl.FindFamilyName(PWideChar(LChosen.Family), LIndex, LExists)) or not LExists then
  begin
    { 폰트를 못 찾으면 DirectWrite 는 Segoe UI 의 줄로 그린다 — 재는 값도 그것이어야 한다. 그것도 없으면 인덱스
      0(시스템 첫 패밀리): 0 을 반환하는 것보다 낫다. }
    TLog.Instance.Warn(SRes(@SDirect2DFontFamilyNotFoundFallbackFormat, [FFontFamily]), 'D2D');
    if not Succeeded(LColl.FindFamilyName('Segoe UI', LIndex, LExists)) or not LExists then
      LIndex := 0;
  end;

  var LFamily: IDWriteFontFamily;
  if not Succeeded(LColl.GetFontFamily(LIndex, LFamily)) then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DFontFamilyLookupFailedFormat, [LIndex]), 'D2D');
    Exit;
  end;

  var LFont: IDWriteFont;
  if not Succeeded(LFamily.GetFirstMatchingFont(LChosen.Weight, LChosen.Stretch, LChosen.Style, LFont)) then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DNoMatchingFontFormat, [FFontFamily, BoolToStr(FFontBold, True), BoolToStr(FFontItalic, True)]), 'D2D');
    Exit;
  end;

  var LFace: IDWriteFontFace;
  if not Succeeded(LFont.CreateFontFace(LFace)) then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DCreateFontFaceFailedFormat, [FFontFamily]), 'D2D');
    Exit;
  end;

  var LFM: DWRITE_FONT_METRICS;
  LFace.GetMetrics(LFM);

  { 디자인 단위 → px. GetTextFormat 이 pt→px 를 FFontSize * FPPI/72 로 하므로 여기서도 같은 크기를 쓴다.
    주의: 'Ag' 같은 문자열을 레이아웃해 재는 방식(TextEditor.D2DRenderer 의 관행)과 달리, 디자인 단위
    메트릭을 스케일하므로 글리프 내용에 좌우되지 않는다. }
  var LPx := FontPx;
  var LScale := LPx / LFM.designUnitsPerEm;

  Result.Ascent := LFM.ascent * LScale;
  Result.Descent := LFM.descent * LScale;
  Result.LineGap := LFM.lineGap * LScale;
  Result.LineHeight := Result.Ascent + Result.Descent + Result.LineGap;
  Result.XHeight := LFM.xHeight * LScale;
  Result.CapHeight := LFM.capHeight * LScale;
  Result.Baseline := Result.Ascent + Result.LineGap;

  { underlinePosition/strikethroughPosition 은 DirectWrite 가 "y-up" em 좌표계로 준다
    (밑줄은 관례상 음수 = 베이스라인 아래, 취소선은 관례상 양수 = 베이스라인 위).
    화면 픽셀 좌표(y-down)에서 "베이스라인으로부터 아래로 얼마나" 를 뜻하는 양수로
    바꾸려고 밑줄은 부호를 반전하고, 취소선은 그대로 둔다(둘 다 "베이스라인에서 그
    방향으로 떨어진 거리"라는 의미가 되도록). }
  Result.UnderlinePosition := -LFM.underlinePosition * LScale;
  Result.UnderlineThickness := LFM.underlineThickness * LScale;
  Result.StrikethroughPosition := LFM.strikethroughPosition * LScale;
  Result.StrikethroughThickness := LFM.strikethroughThickness * LScale;

  // 글꼴 열쇠가 끝없이 늘지 않게 한다(FTextWidthCache 와 같은 까닭).
  if FMetricsCache.Count >= 256 then
  begin
    FMetricsCache.Clear;
  end;

  FMetricsCache.AddOrSetValue(LKey, Result);
end;

function TD2DCanvas.LeadingAbove(const AText: string): Single;
begin
  Result := 0;
  var LLayout := GetLayout(AText, NOWRAP_WIDTH);
  if LLayout = nil then
    Exit;

  { 줄이 여럿이면 자리가 모자란다고 답하며 몇 줄인지 알려 준다 }
  var LLines: TArray<TDwriteLineMetrics>;
  SetLength(LLines, 1);
  var LCount: Cardinal := 0;
  var LStatus := LLayout.GetLineMetrics(@LLines[0], 1, LCount);
  if not Succeeded(LStatus) and (LCount > 1) then
  begin
    SetLength(LLines, LCount);
    LStatus := LLayout.GetLineMetrics(@LLines[0], LCount, LCount);
  end;
  if not Succeeded(LStatus) or (LCount = 0) then
    Exit;

  { 0.01: 같은 값을 두 길로 셈한 차이 — 여백이 없는 글꼴은 변환 없이 그대로 그린다 }
  var LDistance := LLines[0].baseline - GetFontMetrics.Ascent;
  if Abs(LDistance) >= 0.01 then
    Result := LDistance;
end;

function TD2DCanvas.GetLayout(const AText: string; AMaxWidth: Integer): IDWriteTextLayout;
begin
  Result := nil;

  var LFormat := GetTextFormat;
  if LFormat = nil then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DCreateTextFormatFailedForHitTest), 'D2D');
    Exit;
  end;

  { 히트테스트용 레이아웃 — 기존 FLayoutCache 를 재사용한다(키 앞에 'H' 를 붙여
    DrawText/DrawTextRect 가 만드는 레이아웃과 분리). }
  var LKey := MakeLayoutKey('H', AMaxWidth, 0, 0, -1, AText);
  if FLayoutCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  if not Succeeded(GDWriteFactory.CreateTextLayout(PWideChar(AText), Length(AText),
    LFormat, AMaxWidth, 100000, Result)) then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DCreateTextLayoutFailedFormat, [AMaxWidth]), 'D2D');
    Result := nil;
    Exit;
  end;

  StoreLayout(LKey, Result);
end;

function TD2DCanvas.HitTestPoint(const AText: string; AMaxWidth, AX, AY: Integer;
  out ATrailing: Boolean): Integer;
begin
  Result := -1;
  ATrailing := False;

  var LLayout := GetLayout(AText, AMaxWidth);
  if LLayout = nil then
  begin
    Exit;
  end;

  var LTrailing: BOOL;
  var LInside: BOOL;
  var LHM: DWRITE_HIT_TEST_METRICS;
  if not Succeeded(LLayout.HitTestPoint(AX, AY, LTrailing, LInside, LHM)) then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DHitTestPointFailedFormat, [AX, AY]), 'D2D');
    Exit;
  end;

  ATrailing := LTrailing;
  Result := LHM.textPosition;

  { trailing 이면 '이 글자의 뒤' — 다음 글자 앞을 가리킨다. }
  if LTrailing then
  begin
    Result := Result + Integer(LHM.length);
  end;
end;

function TD2DCanvas.HitTestTextPosition(const AText: string;
  AMaxWidth, AIndex: Integer; ATrailing: Boolean; out APoint: TPoint): Integer;
begin
  Result := 0;
  APoint := Point(0, 0);

  var LLayout := GetLayout(AText, AMaxWidth);
  if LLayout = nil then
  begin
    Exit;
  end;

  var LX: Single;
  var LY: Single;
  var LHM: DWRITE_HIT_TEST_METRICS;
  if not Succeeded(LLayout.HitTestTextPosition(AIndex, ATrailing, LX, LY, LHM)) then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DHitTestTextPositionFailedFormat, [AIndex]), 'D2D');
    Exit;
  end;

  APoint := Point(Round(LX), Round(LY));
  Result := Round(LHM.height);
end;

function TD2DCanvas.TextPrefixWidth(const AText: string; ACount: Integer): Single;
begin
  Result := 0;
  if ACount <= 0 then
  begin
    Exit;
  end;

  { 온전한 문자열의 레이아웃에 "이 위치의 X 가 어디냐"고 묻는다 — 잘라 재는 것과 다르다. }
  var LPt: TPoint;
  if HitTestTextPosition(AText, NOWRAP_WIDTH, ACount, False, LPt) > 0 then
  begin
    Result := LPt.X;

    Exit;
  end;

  { 레이아웃 생성 실패(디바이스 로스 등) — 접두 측정으로 물러선다. }
  Result := TextWidth(Copy(AText, 1, ACount));
end;

function TD2DCanvas.ColumnFromX(const AText: string; AX: Single): Integer;
begin
  Result := 0;

  var LLen := Length(AText);
  if (LLen = 0) or (AX <= 0) then
  begin
    Exit;
  end;

  var LTrailing: Boolean;
  var LPos := HitTestPoint(AText, NOWRAP_WIDTH, Round(AX), 0, LTrailing);
  if LPos >= 0 then
  begin
    if LPos > LLen then
    begin
      LPos := LLen;
    end;

    Result := LPos;

    Exit;
  end;

  { 히트테스트 실패 시에만 도는 폴백 — 경계 중점 비교. }
  Result := LLen;
  for var I := 0 to LLen - 1 do
  begin
    var LW1 := TextPrefixWidth(AText, I);
    var LW2 := TextPrefixWidth(AText, I + 1);
    if AX < (LW1 + LW2) / 2 then
    begin
      Result := I;

      Break;
    end;
  end;
end;

function TD2DCanvas.GetTextRangeRects(const AText: string;
  AMaxWidth, AStart, ALength: Integer): TArray<TRect>;
begin
  Result := nil;

  var LLayout := GetLayout(AText, AMaxWidth);
  if (LLayout = nil) or (ALength <= 0) then
  begin
    Exit;
  end;

  { 주의: DirectWrite 는 0-based 텍스트 위치를 쓴다. 델파이 string 은 1-based 이므로
    호출자가 넘긴 AStart(1-based)를 0-based 로 낮춘다. HitTestPoint/HitTestTextPosition 은
    이미 0-based 를 그대로 주고받으므로 이 변환은 이 함수 안에서만 필요하다. }
  var LStart0 := AStart - 1;
  if LStart0 < 0 then
  begin
    LStart0 := 0;
  end;

  { 첫 호출로 필요한 사각형 개수만 알아낸다 — 버퍼 1개로 호출하면 DirectWrite 가
    실제 필요 개수를 LNeeded 에 채워준다(E_NOT_SUFFICIENT_BUFFER 는 정상 흐름).
    주의: HitTestTextRange 의 hitTestMetrics 파라미터는 var(참조) 로 선언돼 있지만 실제로는
    포인터로 동작해 여러 원소를 채운다 — LMetrics[0] 을 그대로 넘긴다(주소 연산자 불필요/불가). }
  var LMetrics: TArray<DWRITE_HIT_TEST_METRICS>;
  SetLength(LMetrics, 1);
  var LNeeded: Cardinal := 0;
  { E_NOT_SUFFICIENT_BUFFER($8007007A)는 버퍼 1개로 탐침한 정상 흐름이므로 경고하지 않는다.
    그 외 실패(HRESULT)는 진짜 오류이므로 로그를 남긴다. }
  const E_NOT_SUFFICIENT_BUFFER = HRESULT($8007007A);
  var LProbeHR := LLayout.HitTestTextRange(LStart0, ALength, 0, 0, LMetrics[0], 1, LNeeded);
  if not Succeeded(LProbeHR) and (LProbeHR <> E_NOT_SUFFICIENT_BUFFER) then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DHitTestTextRangeProbeFailedFormat, [Cardinal(LProbeHR)]), 'D2D');
  end;

  if LNeeded = 0 then
  begin
    Exit;
  end;

  SetLength(LMetrics, LNeeded);
  var LCount: Cardinal := 0;
  var LHR := LLayout.HitTestTextRange(LStart0, ALength, 0, 0, LMetrics[0], LNeeded, LCount);
  if not Succeeded(LHR) then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DHitTestTextRangeFailedFormat, [Cardinal(LHR)]), 'D2D');
    Exit;
  end;

  SetLength(Result, LCount);
  for var I := 0 to Integer(LCount) - 1 do
  begin
    Result[I] := Rect(
      Round(LMetrics[I].left),
      Round(LMetrics[I].top),
      Round(LMetrics[I].left + LMetrics[I].width),
      Round(LMetrics[I].top + LMetrics[I].height));
  end;
end;

{ ---- 클리핑 ---- }

procedure TD2DCanvas.PushClip(const ARect: TRect);
begin
  { ckNone 규약(FTarget=nil 이어도 스택에는 넣는다)은 실수 오버로드가 그대로 지킨다. }
  PushClip(TRectF(ARect));
end;

procedure TD2DCanvas.PushLayer(const ARect: TRect; ARadius: Integer; AOpacity: Single);
var
  LGeom: ID2D1RoundedRectangleGeometry;
  LRR: TD2D1RoundedRect;
begin
  if FTarget = nil then
  begin
    { 주의: PopClip 과 짝을 맞추기 위해 ckNone 을 push — Important 항 참조. }
    FClipStack.Push(ckNone);
    Exit;
  end;

  { 주의: 성능 안전장치 — 반경도 없고 투명도도 없으면 레이어가 필요 없다.
    레이어는 중간 표면을 만들므로 GPU 비용이 크다. 축정렬 클립으로 강등한다. }
  if (ARadius <= 0) and (AOpacity >= 1.0) then
  begin
    PushClip(ARect);
    Exit;
  end;

  LRR.rect := D2DRectF(ARect);
  LRR.radiusX := ARadius;
  LRR.radiusY := ARadius;

  if not Succeeded(GD2DFactory.CreateRoundedRectangleGeometry(LRR, LGeom)) then
  begin
    { 지오메트리를 못 만들면 클립 없이 그리는 것보다 축정렬 클립이 낫다. }
    TLog.Instance.Warn(SRes(@SDirect2DCreateRoundedRectGeometryFailedFallback), 'D2D');
    PushClip(ARect);
    Exit;
  end;

  { 주의: LGeom 은 이 프로시저가 끝나면(PopClip 이 불리기 전에) 해제된다 — 이것으로 충분한
    이유는 PushLayerInternal 안에서 D2D1_LAYER_PARAMETERS.geometricMask 에 대입하는
    순간 D2D 가 내부적으로 AddRef 해서 자기 수명 동안 붙들기 때문이다. 나중에 필드로
    승격해 붙들어두는 식으로 "고치지" 말 것 — 불필요하고, LGeom 은 지역 변수로 충분하다. }
  PushLayerInternal(LGeom, AOpacity);
end;

procedure TD2DCanvas.PushLayerGeometry(AGeometry: ID2D1PathGeometry; AOpacity: Single);
begin
  if (FTarget = nil) or (AGeometry = nil) then
  begin
    { 주의: PopClip 과 짝을 맞추기 위해 ckNone 을 push — Important 항 참조. }
    FClipStack.Push(ckNone);
    Exit;
  end;

  PushLayerInternal(AGeometry, AOpacity);
end;

procedure TD2DCanvas.PushClipRoundRect(const ARect: TRectF; ARadius: Single);
begin
  if GD2DSquareCorners and (ARadius * 2 < Min(ARect.Width, ARect.Height) - 1) then
    ARadius := 0; // flat: 모서리만 각지게(원·알약 모양은 그대로)
  PushLayer(ARect.Round, Round(ARadius));
end;

procedure TD2DCanvas.PushClipPath;
begin
  { BuildPathGeometry 는 경로 버퍼를 소모하지 않는다 — push 뒤에도 같은 경로를
    FillPath 로 칠할 수 있다. 지오메트리가 nil 이어도 PushLayerGeometry 가
    ckNone 을 push 하므로 PopClip 짝은 언제나 맞는다. }
  PushLayerGeometry(BuildPathGeometry);
end;

procedure TD2DCanvas.PushOpacity(AOpacity: Single);
begin
  if FTarget = nil then
  begin
    { 주의: PopClip 과 짝을 맞추기 위해 ckNone 을 push — Important 항 참조. }
    FClipStack.Push(ckNone);
    Exit;
  end;

  { 마스크 지오메트리 없이 투명도만 — 대상 전체가 그룹이 된다. }
  PushLayerInternal(nil, AOpacity);
end;

{ 레이어 push 의 공통부. AGeometry = nil 이면 마스크 없이 투명도만 적용한다. }
procedure TD2DCanvas.PushLayerInternal(AGeometry: ID2D1Geometry; AOpacity: Single);
var
  LLayer: ID2D1Layer;
  LParams: D2D1_LAYER_PARAMETERS;
begin
  { 레이어 풀 — 중첩 깊이마다 별도 ID2D1Layer 가 필요하지만, 매 push 마다 만들지는 않는다. }
  if FLayerDepth < FLayerPool.Count then
  begin
    LLayer := FLayerPool[FLayerDepth];
  end
  else
  begin
    if not Succeeded(FTarget.CreateLayer(nil, LLayer)) then
    begin
      TLog.Instance.Warn(SRes(@SDirect2DCreateLayerFailedSkip), 'D2D');
      { 주의: PopClip 과 짝을 맞추기 위해 ckNone 을 push — Important 항 참조.
        이대로 두면 이 호출의 PopClip 이 바깥 스택 항목을 대신 pop 해 감싸고 있던
        클립/레이어가 한 문장 일찍 풀린다(조용한 렌더링 오염). }
      FClipStack.Push(ckNone);
      Exit;
    end;

    FLayerPool.Add(LLayer);
  end;

  { managed 필드(geometricMask/opacityBrush)를 포함한 레코드이므로 FillChar 대신
    Default 로 초기화한다 — FillChar 는 인터페이스 필드를 0바이트로 덮어써 참조카운트를
    건드리지 않으므로, 컴파일러가 미리 0으로 잡아준 지역변수일 때만 우연히 안전하다. }
  LParams := Default(D2D1_LAYER_PARAMETERS);
  LParams.contentBounds := D2D1RectF(-1e9, -1e9, 1e9, 1e9);   { 무한 — 마스크가 경계를 정한다 }
  LParams.geometricMask := AGeometry;
  LParams.maskAntialiasMode := D2D1_ANTIALIAS_MODE_PER_PRIMITIVE;
  LParams.maskTransform := TD2D1Matrix3x2F.Identity;   { 항등 }
  LParams.opacity := AOpacity;
  LParams.opacityBrush := nil;
  LParams.layerOptions := D2D1_LAYER_OPTIONS_NONE;

  Drawn^.PushLayer(LParams, LLayer);
  SetLayerDepth(FLayerDepth + 1);
  FClipStack.Push(ckLayer);
end;

procedure TD2DCanvas.PopClip;
begin
  if FClipStack.Count = 0 then
  begin
    Exit;
  end;

  { 주의: pop 은 무조건 수행 — FTarget 이 nil 이라 D2D 호출만 건너뛰더라도 스택은 반드시
    비운다. 그래야 EndOffscreen/EndDraw 의 "while FClipStack.Count > 0 do PopClip;"
    드레인 루프가 FTarget=nil 상태에서도 종료된다(그렇지 않으면 무한 루프). }
  case FClipStack.Pop of
    ckNone:
      begin
        { push 가 실제로는 아무것도 하지 않은 항목 — D2D 호출 없음. }
      end;
    ckAxisAligned:
      begin
        if FTarget <> nil then
        begin
          Drawn^.PopAxisAlignedClip;
        end;
      end;
    ckLayer:
      begin
        if FTarget <> nil then
        begin
          Drawn^.PopLayer;
        end;
        SetLayerDepth(FLayerDepth - 1);
      end;
  end;
end;

procedure TD2DCanvas.Clear(AColor: TColor);
begin
  Clear(ToArgb(AColor));
end;

procedure TD2DCanvas.FillGeometry(AGeometry: ID2D1PathGeometry;
  AColor: TColor; AAlpha: Single);
var
  LBrush: ID2D1SolidColorBrush;
begin
  if (FTarget = nil) or (AGeometry = nil) then
    Exit;
  LBrush := GetBrush(AColor, AAlpha);
  if LBrush <> nil then
    Drawn^.FillGeometry(AGeometry, LBrush);
end;

procedure TD2DCanvas.DrawGeometry(AGeometry: ID2D1PathGeometry;
  AColor: TColor; AAlpha: Single; AWidth: Single);
var
  LBrush: ID2D1SolidColorBrush;
begin
  if (FTarget = nil) or (AGeometry = nil) then
    Exit;
  LBrush := GetBrush(AColor, AAlpha);
  if LBrush <> nil then
    Drawn^.DrawGeometry(AGeometry, LBrush, AWidth);
end;

procedure TD2DCanvas.DrawGeometryEx(AGeometry: ID2D1PathGeometry; AColor: TColor;
  const AStroke: TStrokeStyle; AAlpha, AWidth: Single);
begin
  var LBrush := GetBrush(AColor, AAlpha);
  if (FTarget = nil) or (LBrush = nil) or (AGeometry = nil) then
  begin
    Exit;
  end;

  Drawn^.DrawGeometry(AGeometry, LBrush, AWidth, GetStrokeStyle(AStroke));
end;

procedure TD2DCanvas.DrawBezier(AX1, AY1, ACX1, ACY1, ACX2, ACY2,
  AX2, AY2: Single; AColor: TColor; AAlpha: Single; AWidth: Single);
var
  LGeometry: ID2D1PathGeometry;
  LSink: ID2D1GeometrySink;
  LBezier: TD2D1BezierSegment;
begin
  if FTarget = nil then
    Exit;

  if not Succeeded(GD2DFactory.CreatePathGeometry(LGeometry)) or (LGeometry = nil) then
    Exit;

  { Open HRESULT 를 명확히 검사 — 실패하면 sink 가 유효하지 않으므로 중단 }
  if not Succeeded(LGeometry.Open(LSink)) or (LSink = nil) then
    Exit;

  { sink 빌드 중 예외가 나도 반드시 Close — Close 누락 시 geometry 가
    finalize 불가 상태가 되어 D2D 프레임이 영구 blank 렌더로 오염됨 }
  try
    LSink.BeginFigure(D2DPointF(AX1, AY1), D2D1_FIGURE_BEGIN_HOLLOW);
    LBezier.point1 := D2DPointF(ACX1, ACY1);
    LBezier.point2 := D2DPointF(ACX2, ACY2);
    LBezier.point3 := D2DPointF(AX2, AY2);
    LSink.AddBezier(LBezier);
    LSink.EndFigure(D2D1_FIGURE_END_OPEN);
  finally
    LSink.Close;
  end;

  DrawGeometry(LGeometry, AColor, AAlpha, AWidth);
end;

procedure TD2DCanvas.SetTransform(const AMatrix: TD2D1Matrix3x2F);
begin
  if FTarget <> nil then
  begin
    FTarget.SetTransform(AMatrix * FBaseTransform);
  end;
end;

procedure TD2DCanvas.ResetTransform;
var
  LIdentity: TD2D1Matrix3x2F;
begin
  if FTarget <> nil then
  begin
    LIdentity._11 := 1;
    LIdentity._12 := 0;
    LIdentity._21 := 0;
    LIdentity._22 := 1;
    LIdentity._31 := 0;
    LIdentity._32 := 0;
    FTarget.SetTransform(LIdentity * FBaseTransform);
  end;

  { 주의: M-2: 변환 스택도 함께 비운다 — 비우지 않으면 이후 PopTransform 이 지금 막 항등으로
    되돌린 화면 위에 리셋 이전(바깥) 행렬을 다시 얹어, 방금 리셋한 의미가 사라진다.
    ResetTransform 은 이미(문서화된 대로) push 스택과 무관하게 현재 변환을 덮어쓰는
    연산이므로, 스택도 함께 무효화하는 편이 "되돌릴 것이 없다"는 실제 상태와 일치한다. }
  FTransformStack.Clear;
end;

function TD2DCanvas.CurrentTransform: TD2D1Matrix3x2F;
begin
  if FTarget = nil then
  begin
    Result := TD2D1Matrix3x2F.Identity;
    Exit;
  end;

  { ID2D1RenderTarget.GetTransform 은 함수가 아니라 var 파라미터를 받는 procedure 다
    (Winapi.D2D1) — Result 를 그대로 넘긴다. }
  FTarget.GetTransform(Result);
end;

procedure TD2DCanvas.PushTransform(const AMatrix: TD2D1Matrix3x2F);
begin
  if FTarget = nil then
  begin
    { 주의: PopTransform 과 짝을 맞추기 위해 항등 변환이라도 push 한다 — PushClip 이 FTarget=nil
      일 때 ckNone 을 push 하는 것과 같은 이유(균형 유지). 여기서 아무것도 push 하지 않으면
      이 호출과 짝인 PopTransform 이 바깥(호출자를 감싸는) 스택 항목을 대신 pop 해버린다. }
    FTransformStack.Push(TD2D1Matrix3x2F.Identity);
    Exit;
  end;

  var LCur := CurrentTransform;
  FTransformStack.Push(LCur);

  { 주의: 현재 행렬에 '곱한다'. SetTransform 처럼 덮어쓰면 중첩이 불가능하다.
    D2D_MATRIX_3X2_F(Winapi.D2D1) 에는 이미 class operator Multiply(Left, Right)가
    SetProduct(Left, Right)(Left 를 적용한 뒤 Right 를 적용하는 합성)로 정의되어 있으므로
    행렬 곱을 직접 구현하지 않고 `*` 연산자를 그대로 쓴다 — AMatrix(새로 push 하는,
    안쪽/로컬) 를 먼저 적용하고 LCur(기존, 바깥쪽) 를 나중에 적용해야 "중첩" 의미가 된다. }
  FTarget.SetTransform(AMatrix * LCur);
end;

procedure TD2DCanvas.PopTransform;
begin
  if FTransformStack.Count = 0 then
  begin
    Exit;
  end;

  { 주의: pop 은 무조건 수행 — PopClip(3149 근처 주석 참조)과 동일한 이유. FTarget 이 nil 이라
    D2D 호출을 건너뛰더라도 스택은 반드시 비운다. 그러지 않으면 EndOffscreen/EndDraw 의
    "while FTransformStack.Count > 0 do PopTransform;" 드레인 루프가 FTarget=nil 상태에서
    영원히 끝나지 않는다(무한 루프). }
  var LPrev := FTransformStack.Pop;
  if FTarget <> nil then
  begin
    FTarget.SetTransform(LPrev);
  end;
end;

procedure TD2DCanvas.PushTransform(const AMatrix: TMatrix);
var
  LM: TD2D1Matrix3x2F;
begin
  { 성분 순서가 같아 재배열이 없다 — TMatrix 를 D2D 배치에 맞춰 정의한 이유다. }
  LM._11 := AMatrix.M11;
  LM._12 := AMatrix.M12;
  LM._21 := AMatrix.M21;
  LM._22 := AMatrix.M22;
  LM._31 := AMatrix.DX;
  LM._32 := AMatrix.DY;

  PushTransform(LM);
end;

function TD2DCanvas.CreateBitmapFromWicStream(AStream: IStream): ID2D1Bitmap;
var
  LWic: IWICImagingFactory;
  LDecoder: IWICBitmapDecoder;
  LFrame: IWICBitmapFrameDecode;
  LConv: IWICFormatConverter;
  LSource: IWICBitmapSource;
  LScaler: IWICBitmapScaler;
  LW, LH: UINT;
begin
  Result := nil;

  if (FTarget = nil) or (AStream = nil) then
  begin
    Exit;
  end;

  if CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER,
       IID_IWICImagingFactory, LWic) <> S_OK then
  begin
    Exit;
  end;

  { 주의: 브리핑 원안은 IWICImagingFactory.CreateStream 으로 IWICStream 을 만들고
    IWICStream.InitializeFromIStream 으로 감싸는 2단계였다 — 그런데 IWICImagingFactory 는
    CreateDecoderFromStream(pIStream: IStream; ...) 을 직접 제공해 IWICStream 래핑 없이
    바로 디코더를 만들 수 있다(Winapi.Wincodec.pas:1516). 불필요한 중간 객체를 없앤다. }
  if LWic.CreateDecoderFromStream(AStream, GUID_NULL, WICDecodeMetadataCacheOnLoad, LDecoder) <> S_OK then
  begin
    Exit;
  end;

  if LDecoder.GetFrame(0, LFrame) <> S_OK then
  begin
    Exit;
  end;

  { 주의: 렌더 타깃의 최대 비트맵 크기를 넘는 그림(파노라마 PNG·스캐너 TIFF)은 그대로는 만들어지지 않는다 — 긴 변을
    그 크기에 맞춰 줄여 디코딩한다. 줄이지 않으면 nil 이라 그림이 비었다. 그리는 쪽은 사각형에 늘려 그리므로 비율만
    지키면 된다. }
  LSource := LFrame;
  LW := 0;
  LH := 0;
  var LMax := FTarget.GetMaximumBitmapSize;
  if (LFrame.GetSize(LW, LH) = S_OK) and (LMax > 0) and ((LW > LMax) or (LH > LMax)) then
  begin
    var LScale := LMax / System.Math.Max(LW, LH);
    if (LWic.CreateBitmapScaler(LScaler) = S_OK) and
       (LScaler.Initialize(LFrame, System.Math.Max(1, Trunc(LW * LScale)), System.Math.Max(1, Trunc(LH * LScale)),
         WICBitmapInterpolationModeFant) = S_OK) then
    begin
      LSource := LScaler;
    end;
  end;

  if LWic.CreateFormatConverter(LConv) <> S_OK then
  begin
    Exit;
  end;

  if LConv.Initialize(TWic.Upright(LSource, TWic.OrientationOf(LFrame)), GUID_WICPixelFormat32bppPBGRA,
       WICBitmapDitherTypeNone, nil, 0.0, WICBitmapPaletteTypeCustom) <> S_OK then
  begin
    Exit;
  end;

  Result := BitmapFromSource(LConv);
end;

function TD2DCanvas.CreateBitmapFromFile(const APath: string): ID2D1Bitmap;
var
  LStream: TFileStream;
begin
  Result := nil;

  if (FTarget = nil) or (not FileExists(APath)) then
  begin
    Exit;
  end;

  try
    { 주의: M-2: WIC 는 IStream::Read 를 작은 단위로 여러 번 호출한다 — 언버퍼드 TFileStream 은
      대형 PNG/JPEG 에서 시스템 콜이 과다해져 느려진다. CreateDecoderFromFilename(구 방식)이
      쓰던 WIC 자체 버퍼드 스트림과 동등하게 TBufferedFileStream 으로 감싼다. }
    LStream := TBufferedFileStream.Create(APath, fmOpenRead or fmShareDenyWrite);
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(SRes(@SDirect2DOpenImageFileFailedFormat, [APath, E.ClassName, E.Message]), 'D2D');
      Exit;
    end;
  end;

  try
    Result := CreateBitmapFromWicStream(TStreamAdapter.Create(LStream, soReference));
  finally
    LStream.Free;
  end;
end;

function TD2DCanvas.CreateBitmapFromBytes(const ABytes: TBytes): ID2D1Bitmap;
var
  LStream: TBytesStream;
begin
  Result := nil;

  if Length(ABytes) = 0 then
  begin
    Exit;
  end;

  LStream := TBytesStream.Create(ABytes);
  try
    Result := CreateBitmapFromStream(LStream);
  finally
    LStream.Free;
  end;
end;

function TD2DCanvas.CreateBitmapFromStream(AStream: TStream): ID2D1Bitmap;
begin
  Result := nil;

  if AStream = nil then
  begin
    Exit;
  end;

  { 주의: M-3: 유닛의 "절대 raise 하지 않는다" 계약 — Position 설정은 탐색 불가능한(non-seekable)
    스트림에서 예외를 던질 수 있으므로 try/except 로 감싸 nil+Warn 으로 흡수한다. }
  try
    AStream.Position := 0;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(SRes(@SDirect2DStreamSeekFailedFormat, [E.ClassName, E.Message]), 'D2D');
      Exit;
    end;
  end;

  Result := CreateBitmapFromWicStream(TStreamAdapter.Create(AStream, soReference));
end;

function TD2DCanvas.CreateBitmapFromResource(const AResName: string): ID2D1Bitmap;
var
  LRes: TResourceStream;
begin
  Result := nil;

  if AResName = '' then
  begin
    Exit;
  end;

  try
    LRes := TResourceStream.Create(ProgramInstance, AResName, RT_RCDATA);
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(SRes(@SDirect2DResourceNotFoundFormat, [AResName, E.ClassName, E.Message]), 'D2D');
      Exit;
    end;
  end;

  try
    Result := CreateBitmapFromStream(LRes);
  finally
    LRes.Free;
  end;
end;

procedure TD2DCanvas.FillRectBitmap(const ARect: TRect; ABitmap: ID2D1Bitmap;
  AExtendX: TBitmapExtend; AExtendY: TBitmapExtend; AAlpha: Single);
const
  CExtend: array[TBitmapExtend] of D2D1_EXTEND_MODE = (
    D2D1_EXTEND_MODE_CLAMP,
    D2D1_EXTEND_MODE_WRAP,
    D2D1_EXTEND_MODE_MIRROR
  );
var
  LBrush: ID2D1BitmapBrush;
  LProps: TD2D1BitmapBrushProperties;
  LBrushProps: TD2D1BrushProperties;
begin
  if (FTarget = nil) or (ABitmap = nil) then
  begin
    Exit;
  end;

  var LKey := Format('%p|%d|%d', [Pointer(ABitmap), Ord(AExtendX), Ord(AExtendY)]);

  if not FBitmapBrushCache.TryGetValue(LKey, LBrush) then
  begin
    LProps.extendModeX := CExtend[AExtendX];
    LProps.extendModeY := CExtend[AExtendY];
    LProps.interpolationMode := D2D1_BITMAP_INTERPOLATION_MODE_LINEAR;

    LBrushProps.opacity := 1.0;
    LBrushProps.transform := TD2D1Matrix3x2F.Identity;

    if not Succeeded(FTarget.CreateBitmapBrush(ABitmap, @LProps, @LBrushProps, LBrush)) then
    begin
      { 주의: M-1: 유닛의 다른 실패 경로(BeginOffscreen/EndOffscreen/BitmapToBuffer 등)는 모두
        실패 시 로그를 남긴다 — 이 경로만 조용히 빠져나가던 것을 맞춘다. }
      TLog.Instance.Warn(SRes(@SDirect2DFillRectBitmapCreateBrushFailed), 'D2D');
      Exit;
    end;

    if FBitmapBrushCache.Count >= 16 then
    begin
      FBitmapBrushCache.Clear;
    end;

    FBitmapBrushCache.Add(LKey, LBrush);
  end;

  { 타일 원점을 사각형 좌상단에 맞춘다 — 안 하면 패턴이 (0,0) 기준으로 어긋난다. }
  LBrush.SetTransform(TD2D1Matrix3x2F.Translation(ARect.Left, ARect.Top));
  LBrush.SetOpacity(AAlpha);

  Drawn^.FillRectangle(D2DRectF(ARect), LBrush);
end;

procedure TD2DCanvas.FillRectBitmapTiled(const ARect: TRect; ABitmap: ID2D1Bitmap; const ATile: TRect;
  AExtendX: TBitmapExtend; AExtendY: TBitmapExtend; AAlpha: Single);
const
  CExtend: array[TBitmapExtend] of D2D1_EXTEND_MODE = (
    D2D1_EXTEND_MODE_CLAMP,
    D2D1_EXTEND_MODE_WRAP,
    D2D1_EXTEND_MODE_MIRROR
  );
var
  LBrush: ID2D1BitmapBrush;
  LProps: TD2D1BitmapBrushProperties;
  LBrushProps: TD2D1BrushProperties;
begin
  if (FTarget = nil) or (ABitmap = nil) or (ATile.Width <= 0) or (ATile.Height <= 0) then
  begin
    Exit;
  end;

  var LNatural := BitmapSize(ABitmap);
  if (LNatural.cx <= 0) or (LNatural.cy <= 0) then
  begin
    Exit;
  end;

  { 주의: FillRectBitmap 과 같은 브러시 캐시를 공유한다 — 키가 비트맵 포인터+확장모드일 뿐
    변환(Transform)은 캐시되지 않고 매 호출 직전에 새로 설정하므로, 같은 브러시를
    FillRectBitmap(자연 크기)과 FillRectBitmapTiled(스케일)가 번갈아 써도 서로 간섭하지
    않는다. }
  var LKey := Format('%p|%d|%d', [Pointer(ABitmap), Ord(AExtendX), Ord(AExtendY)]);

  if not FBitmapBrushCache.TryGetValue(LKey, LBrush) then
  begin
    LProps.extendModeX := CExtend[AExtendX];
    LProps.extendModeY := CExtend[AExtendY];
    LProps.interpolationMode := D2D1_BITMAP_INTERPOLATION_MODE_LINEAR;

    LBrushProps.opacity := 1.0;
    LBrushProps.transform := TD2D1Matrix3x2F.Identity;

    if not Succeeded(FTarget.CreateBitmapBrush(ABitmap, @LProps, @LBrushProps, LBrush)) then
    begin
      TLog.Instance.Warn(SRes(@SDirect2DFillRectBitmapTiledCreateBrushFailed), 'D2D');
      Exit;
    end;

    if FBitmapBrushCache.Count >= 16 then
    begin
      FBitmapBrushCache.Clear;
    end;

    FBitmapBrushCache.Add(LKey, LBrush);
  end;

  { 주의: 타일 크기(ATile.Width/Height)가 비트맵의 자연 크기와 다르면(예: background-size 로
    확대/축소) 브러시 좌표계 자체를 스케일해야 한다 — 그러지 않으면 ID2D1BitmapBrush 는
    항상 원본 픽셀 크기로 그리므로 background-size 가 조용히 무시된다. Scale 을 먼저
    적용해(원본 픽셀 → 타일 크기) WRAP 의 주기 자체를 ATile.Width/Height 로 만들고, 그
    다음 Translation 으로 타일의 위상 기준점(ATile.Left/Top)에 맞춘다 — 이 순서를
    바꾸면(Translation 먼저) 이동 거리 자체가 스케일되어 버려 위상이 어긋난다. }
  var LScaleX := ATile.Width / LNatural.cx;
  var LScaleY := ATile.Height / LNatural.cy;

  LBrush.SetTransform(
    TD2D1Matrix3x2F.Scale(LScaleX, LScaleY, D2D1PointF(0, 0)) *
    TD2D1Matrix3x2F.Translation(ATile.Left, ATile.Top));
  LBrush.SetOpacity(AAlpha);

  Drawn^.FillRectangle(D2DRectF(ARect), LBrush);
end;

function TD2DCanvas.CreateBitmapFromHIcon(AIcon: HICON): ID2D1Bitmap;
var
  LWic: IWICImagingFactory;
  LBmp: IWICBitmap;
  LConv: IWICFormatConverter;
begin
  Result := nil;
  if (AIcon = 0) or (FTarget = nil) then
  begin
    Exit;
  end;

  if CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER,
       IID_IWICImagingFactory, LWic) <> S_OK then
  begin
    Exit;
  end;

  if LWic.CreateBitmapFromHICON(AIcon, LBmp) <> S_OK then
  begin
    Exit;
  end;

  if LWic.CreateFormatConverter(LConv) <> S_OK then
  begin
    Exit;
  end;

  if LConv.Initialize(LBmp, GUID_WICPixelFormat32bppPBGRA,
       WICBitmapDitherTypeNone, nil, 0.0, WICBitmapPaletteTypeCustom) <> S_OK then
  begin
    Exit;
  end;

  Result := BitmapFromSource(LConv);
end;

function TD2DCanvas.CreateBitmapFromBuffer(ABuffer: PCardinal; AWidth, AHeight: Integer): ID2D1Bitmap;
var
  LProps: TD2D1BitmapProperties;
begin
  Result := nil;
  if (FTarget = nil) or (ABuffer = nil) or (AWidth <= 0) or (AHeight <= 0) then
    Exit;

  LProps.pixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
  LProps.pixelFormat.alphaMode := D2D1_ALPHA_MODE_PREMULTIPLIED;
  LProps.dpiX := 96;
  LProps.dpiY := 96;

  // 버퍼(RenderSvgToBuffer 등): uint32 0xAARRGGBB → LE 메모리 B,G,R,A == D2D B8G8R8A8 premultiplied. stride = width*4.
  if NewBitmap(AWidth, AHeight, ABuffer, AWidth * 4, LProps, Result) <> S_OK then
    Result := nil;
end;

{ TBitmapQuality → D2D 1.1 의 보간 모드. bqNearest·bqLinear 도 값이 있으므로 그대로 매핑한다. }
function BitmapQualityToD2D(AQuality: TBitmapQuality): D2D1_INTERPOLATION_MODE;
begin
  case AQuality of
    bqNearest:
      begin
        Result := D2D1_INTERPOLATION_MODE_NEAREST_NEIGHBOR;
      end;

    bqCubic:
      begin
        Result := D2D1_INTERPOLATION_MODE_CUBIC;
      end;

    bqAnisotropic:
      begin
        Result := D2D1_INTERPOLATION_MODE_ANISOTROPIC;
      end;

    bqHighCubic:
      begin
        Result := D2D1_INTERPOLATION_MODE_HIGH_QUALITY_CUBIC;
      end;
  else
    Result := D2D1_INTERPOLATION_MODE_LINEAR;
  end;
end;

procedure TD2DCanvas.DrawBitmap(ABitmap: ID2D1Bitmap; const ADest: TRect;
  AAlpha: Single; AQuality: TBitmapQuality);
var
  LDest: TD2D1RectF;
  LDC: ID2D1DeviceContext;
begin
  if (FTarget = nil) or (ABitmap = nil) then
    Exit;

  LDest := D2DRectF(ADest);

  { 고품질 모드는 D2D 1.1 의 D2D1_INTERPOLATION_MODE 에만 있고, 그것을 받는 것은
    ID2D1DeviceContext.DrawBitmap 뿐이다 — ID2D1RenderTarget 쪽 열거형에는
    NEAREST/LINEAR 둘밖에 없어 값을 넣을 자리 자체가 없다.

    주의: DeviceContext 메서드(FDCTarget QI)를 쓰지 않는다 — 오프스크린으로 그리는 동안에는
    FTarget 이 FDCTarget 과 다른 면이라, 그쪽에 그리면 엉뚱한 표면에 나간다.
    지금 그리고 있는 FTarget 을 그대로 승격해야 한다. }
  { 선형으로 절반 미만까지 줄이면 원본의 점이 버려진다(ReducedSize) — 줄이는 만큼 커널이 넓어지는 모드로 그린다. 화소가
    GPU 에만 있어 여기서는 미리 줄여 둘 수 없다. }
  if AQuality = bqLinear then
  begin
    var LSize: TD2D1SizeU;
    ABitmap.GetPixelSize(LSize);
    var LNewWidth, LNewHeight: Integer;
    if ReducedSize(FTarget, LSize.width, LSize.height, ADest.Width, ADest.Height, True, LNewWidth, LNewHeight) then
      AQuality := bqHighCubic;
  end;

  if (AQuality > bqLinear) and Supports(Drawn^, ID2D1DeviceContext, LDC) then
  begin
    LDC.DrawBitmap(ABitmap, LDest, AAlpha, BitmapQualityToD2D(AQuality), nil, nil);

    Exit;
  end;

  var LMode := D2D1_BITMAP_INTERPOLATION_MODE_LINEAR;
  if AQuality = bqNearest then
  begin
    LMode := D2D1_BITMAP_INTERPOLATION_MODE_NEAREST_NEIGHBOR;
  end;

  Drawn^.DrawBitmap(ABitmap, @LDest, AAlpha, LMode, nil);
end;

function TD2DCanvas.VclBitmapStride(ABitmap: Vcl.Graphics.TBitmap): Integer;
begin
  { 주의: <b>VCL 의 <c>pf32bit</c> DIB 는 아래에서 위로 놓인다</b>(bottom-up) — 1920 폭에서
    <c>ScanLine[1] - ScanLine[0] = -7680</c>. 그래서 첫 줄 주소와
    <b>음수 스트라이드</b>를 함께 넘겨야 한다. 「연속 메모리니까 그냥 넘기면 된다」로
    고치면 <b>그림이 세로로 뒤집힌다</b> — 그리고 대칭인 그림에서는 눈에 안 보인다.
    주의: <c>CreateImage</c> 가 <c>NativeInt(AStride) * Y</c> 로 더하므로 음수가 그대로 통한다. }
  if ABitmap.Height > 1 then
  begin
    Result := NativeInt(ABitmap.ScanLine[1]) - NativeInt(ABitmap.ScanLine[0]);
  end
  else
  begin
    Result := ABitmap.Width * 4;
  end;
end;

function TD2DCanvas.CreateImageFromBitmap(ABitmap: Vcl.Graphics.TBitmap;
  AHasAlpha: Boolean): TCanvasImage;
var
  LSrc: Vcl.Graphics.TBitmap;
  LOwned: Boolean;
begin
  Result := 0;

  if (ABitmap = nil) or (ABitmap.Width <= 0) or (ABitmap.Height <= 0) then
  begin
    Exit;
  end;

  { 픽셀당 4바이트가 아니면 손대지 않고 32비트 사본을 만들어 쓴다. }
  LOwned := ABitmap.PixelFormat <> pf32bit;
  if LOwned then
  begin
    LSrc := Vcl.Graphics.TBitmap.Create;
  end
  else
  begin
    LSrc := ABitmap;
  end;

  try
    if LOwned then
    begin
      LSrc.PixelFormat := pf32bit;
      LSrc.Canvas.Brush.Style := bsClear;   { 새 비트맵의 흰 바탕이 아니라 0(투명)에서 시작한다 }
      LSrc.SetSize(ABitmap.Width, ABitmap.Height);
      LSrc.Canvas.Draw(0, 0, ABitmap);
    end;

    { 주의: <c>scpfBgrx32</c> 가 「넷째 바이트를 읽지 말라」는 뜻이다 —
      <c>or $FF000000</c> 을 손으로 하지 않는다. 알파가 <b>진짜로</b> 있는 비트맵만
      <c>scpfBgra32</c>(곱하지 않은 알파)로 넘긴다. }
    if AHasAlpha then
    begin
      Result := CreateImage(LSrc.Width, LSrc.Height, PByte(LSrc.ScanLine[0]),
        VclBitmapStride(LSrc), scpfBgra32);
    end
    else
    begin
      Result := CreateImage(LSrc.Width, LSrc.Height, PByte(LSrc.ScanLine[0]),
        VclBitmapStride(LSrc), scpfBgrx32);
    end;
  finally
    if LOwned then
    begin
      LSrc.Free;
    end;
  end;
end;

procedure TD2DCanvas.BlitVclBitmap(ABitmap: Vcl.Graphics.TBitmap; const ADest: TRect;
  AHasAlpha, ASmooth: Boolean);
var
  LSrc: Vcl.Graphics.TBitmap;
  LOwned: Boolean;
  LBuf: TBytes;
begin
  if (FTarget = nil) or (ABitmap = nil)
    or (ABitmap.Width <= 0) or (ABitmap.Height <= 0) then
  begin
    Exit;
  end;

  LOwned := ABitmap.PixelFormat <> pf32bit;
  if LOwned then
  begin
    LSrc := Vcl.Graphics.TBitmap.Create;
  end
  else
  begin
    LSrc := ABitmap;
  end;

  try
    if LOwned then
    begin
      LSrc.PixelFormat := pf32bit;
      LSrc.Canvas.Brush.Style := bsClear;   { 새 비트맵의 흰 바탕이 아니라 0(투명)에서 시작한다 }
      LSrc.SetSize(ABitmap.Width, ABitmap.Height);
      LSrc.Canvas.Draw(0, 0, ABitmap);
    end;

    var LW := LSrc.Width;
    var LH := LSrc.Height;
    SetLength(LBuf, LW * LH * 4);

    if AHasAlpha then
    begin
      { 곱하지 않은 알파 → 미리 곱한 알파. 화소마다 봐야 하므로 줄 복사로는 안 된다. }
      for var Y := 0 to LH - 1 do
      begin
        var LLine := PCardinal(LSrc.ScanLine[Y]);
        var LDst := PCardinal(@LBuf[Y * LW * 4]);
        for var X := 0 to LW - 1 do
        begin
          var LPx := LLine^;
          var LA := LPx shr 24;
          if LA = 255 then
          begin
            LDst^ := LPx;
          end
          else
          if LA = 0 then
          begin
            LDst^ := 0;
          end
          else
          begin
            LDst^ := (LA shl 24)
              or ((((LPx shr 16) and $FF) * LA div 255) shl 16)
              or ((((LPx shr 8) and $FF) * LA div 255) shl 8)
              or ((LPx and $FF) * LA div 255);
          end;

          Inc(LLine);
          Inc(LDst);
        end;
      end;
    end
    else
    begin
      { 주의: <b>불투명이면 화소를 하나도 만지지 않는다.</b> 화소마다
        <c>or $FF000000</c> 을 하면 1920×1080 에서 <b>회당 4.8ms</b> 다.
        대신 <b>줄 단위로 옮기고</b> 알파는 <c>ALPHA_MODE_IGNORE</c> 로 D2D 에게
        「읽지 말라」고 말한다. }
      for var Y := 0 to LH - 1 do
      begin
        Move(LSrc.ScanLine[Y]^, LBuf[Y * LW * 4], LW * 4);
      end;
    end;

    var LProps: TD2D1BitmapProperties;
    if AHasAlpha then
    begin
      LProps.pixelFormat := D2D1PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED);
    end
    else
    begin
      LProps.pixelFormat := D2D1PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_IGNORE);
    end;

    LProps.dpiX := 96;
    LProps.dpiY := 96;

    { 주의: 줄인 그림을 기억하지 않는다 — TBitmap 은 내용이 바뀌었는지 알려 주지 않는다(DrawBitmap 의 주의). 화소는
      어차피 호출마다 모두 옮긴다. }
    var LPlace := TRectF.Create(ADest);
    var LBitmap: ID2D1Bitmap := nil;
    if not Succeeded(NewBitmapFor(LPlace, ASmooth, LW, LH, @LBuf[0], LW * 4, LProps, LBitmap)) then
    begin
      { 주의: <c>ALPHA_MODE_IGNORE</c> 를 거절하는 타깃이 있을 수 있다. 그때는 알파를 채워
        미리 곱한 형식으로 되돌아간다 — <b>그림이 사라지는 것보다 느린 편이 낫다</b>. }
      if AHasAlpha then
      begin
        Exit;
      end;

      var LFix := PCardinal(@LBuf[0]);
      for var I := 0 to LW * LH - 1 do
      begin
        LFix^ := LFix^ or $FF000000;
        Inc(LFix);
      end;

      LProps.pixelFormat := D2D1PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED);
      if not Succeeded(NewBitmapFor(LPlace, ASmooth, LW, LH, @LBuf[0], LW * 4, LProps, LBitmap)) then
      begin
        Exit;
      end;
    end;

    var LMode := D2D1_BITMAP_INTERPOLATION_MODE_NEAREST_NEIGHBOR;
    if ASmooth then
    begin
      LMode := D2D1_BITMAP_INTERPOLATION_MODE_LINEAR;
    end;

    var LDestF := D2DRectF(LPlace);
    Drawn^.DrawBitmap(LBitmap, @LDestF, 1.0, LMode, nil);
  finally
    if LOwned then
    begin
      LSrc.Free;
    end;
  end;
end;

procedure TD2DCanvas.DrawBuffer(ABuffer: TPixelBuffer; const ADest: TRect;
  AHasAlpha, ASmooth: Boolean);
begin
  if (FTarget = nil) or not Assigned(ABuffer) or ABuffer.IsEmpty then
  begin
    Exit;
  end;

  { 주의: <b>복사가 없다.</b> 버퍼는 이미 D2D 가 원하는 모양이다 — BGRA8 · top-down ·
    연속 메모리 · 양수 스트라이드. <c>TBitmap</c> 경로가 치르던 중간 배열 할당과 줄 옮기기가
    통째로 빠진다. }
  var LProps: TD2D1BitmapProperties;
  if AHasAlpha then
  begin
    LProps.pixelFormat := D2D1PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED);
  end
  else
  begin
    LProps.pixelFormat := D2D1PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_IGNORE);
  end;

  LProps.dpiX := 96;
  LProps.dpiY := 96;

  var LBitmap: ID2D1Bitmap := nil;
  if not Succeeded(NewBitmapFor(TRectF.Create(ADest), ASmooth, ABuffer.Width, ABuffer.Height,
    ABuffer.Bits, ABuffer.Stride, LProps, LBitmap)) then
  begin
    Exit;
  end;

  var LMode := D2D1_BITMAP_INTERPOLATION_MODE_NEAREST_NEIGHBOR;
  if ASmooth then
  begin
    LMode := D2D1_BITMAP_INTERPOLATION_MODE_LINEAR;
  end;

  var LDestF := D2DRectF(TRectF.Create(ADest));
  Drawn^.DrawBitmap(LBitmap, @LDestF, 1.0, LMode, nil);
end;

procedure TD2DCanvas.DrawBitmap(ABitmap: Vcl.Graphics.TBitmap; const ADest: TRect;
  ASmooth: Boolean);
begin
  { 주의: <b>같은 그림을 되풀이해 그린다면 이 길로 오지 말 것.</b> 여기는 호출마다 화소를
    다시 정규화하고 D2D 비트맵을 다시 만든다. 아이콘·배경처럼 <b>내용이 안 바뀌는</b>
    그림은 <see cref="CreateImageFromBitmap"/> 으로 <b>한 번 등록</b>하고
    <c>DrawImage</c> 로 그린다 — 그러면 두 번째부터 비용이 0 이다.
    주의: 자동으로 캐시하지 않는 까닭: <c>TBitmap</c> 은 <b>내용이 바뀌었는지 알려 주지 않는다</b>.
    포인터로 캐시하면 남이 <c>Canvas</c> 로 고쳐 그린 그림이 <b>옛 모습으로 남는다</b>. }
  BlitVclBitmap(ABitmap, ADest, False, ASmooth);
end;

procedure TD2DCanvas.DrawBitmapAlpha(ABitmap: Vcl.Graphics.TBitmap; const ADest: TRect;
  ASmooth: Boolean);
begin
  { 주의: <c>pf32bit</c> 가 아니면 실을 알파가 없다 — 여기서 거른다.
    주의: 알파를 곱하는 일은 <c>CreateImage</c> 가 한다(<c>scpfBgra32</c> = 곱하지 않은 알파).
    같은 변환을 두 곳에서 되풀이하지 않는다. }
  if (ABitmap = nil) or (ABitmap.PixelFormat <> pf32bit) then
  begin
    Exit;
  end;

  { 주의: 되풀이해 그린다면 <see cref="CreateImageFromBitmap"/> + <c>DrawImage</c> 로 — 위 주석 참조. }
  BlitVclBitmap(ABitmap, ADest, True, ASmooth);
end;

function TD2DCanvas.BitmapSize(ABitmap: ID2D1Bitmap): TSize;
var
  LSz: TD2D1SizeF;
begin
  Result := TSize.Create(0, 0);
  if ABitmap = nil then
    Exit;
  ABitmap.GetSize(LSz);
  Result.cx := Round(LSz.width);
  Result.cy := Round(LSz.height);
end;

function TD2DCanvas.BakeBlurred(const ASize: TD2D1SizeU; ABlur: Single; const AColor: TD2D1ColorF;
  const ADrawShape: TBlurShapeProc): ID2D1Bitmap;
begin
  Result := nil;

  { 주의: DrawShadow·DrawGlowText 는 이미 오프스크린(FOffscreenTarget<>nil) 중이어도 호출될 수 있다 — 예를 들어
    이 캔버스로 아이콘/카드 스냅샷을 만드는 도중에도 그림자가 필요할 수 있다. 그런데
    BeginOffscreen(=ID2D1RenderTarget.CreateCompatibleRenderTarget)은 FOffscreenTarget 필드
    하나만 쓰므로 중첩을 허용하지 않는다(Offscreen_Nested_ReturnsFalse). 그래서 그림자는
    FTarget/FOffscreenTarget 을 전혀 건드리지 않는 완전히 독립된 ID2D1DeviceContext 를 화면
    디바이스에서 새로 뽑아, 그 위에 모양(둥근 사각형·글자)과 이펙트(가우시안 블러) 출력을 모두
    직접 그린다. 이 방식은 (a) 화면 FDCTarget 이 이미 BeginDraw 중이어도, (b) 다른 오프스크린이
    이미 열려 있어도 안전하다 — 전부 별개의 리소스/컨텍스트이기 때문이다. }
  var LScreenDC := DeviceContext;
  if LScreenDC = nil then
  begin
    Exit;
  end;

  var LDevice: ID2D1Device;
  LScreenDC.GetDevice(LDevice);
  if LDevice = nil then
  begin
    Exit;
  end;

  var LWorkDC: ID2D1DeviceContext;
  if not Succeeded(LDevice.CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, LWorkDC)) then
  begin
    Exit;
  end;

  var LProps: D2D1_BITMAP_PROPERTIES1;
  FillChar(LProps, SizeOf(LProps), 0);
  LProps.pixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
  LProps.pixelFormat.alphaMode := D2D1_ALPHA_MODE_PREMULTIPLIED;
  LProps.dpiX := 96;
  LProps.dpiY := 96;
  LProps.bitmapOptions := D2D1_BITMAP_OPTIONS_TARGET;

  { 1) '모양'을 이 독립 컨텍스트 소속의 비트맵에 직접 그린다(ADrawShape).
    TD2DCanvas 의 그리기 메서드는 FTarget(화면/오프스크린)에 그리므로 여기서는 쓸 수 없다 —
    LWorkDC 에 직접 브러시를 만들어 그린다. 블러가 번질 여백은 부르는 쪽이 ASize 에 넣어 둔다. }
  var LShapeBmp: ID2D1Bitmap1;
  if not Succeeded(LWorkDC.CreateBitmap(ASize, nil, 0, @LProps, LShapeBmp)) then
  begin
    Exit;
  end;

  { 주의: 모양(Shape) 비트맵의 색상 자체는 D2D 그림자 이펙트에 아무 의미가 없다 — 이펙트는 입력의
    알파 채널만 읽어 블러링한 뒤 D2D1_SHADOW_PROP_COLOR 의 알파를 곱해 최종 알파를 만든다.
    여기서 AColor 의 알파를 또 넣으면 실제 전달 알파가 AAlpha × AAlpha 로 이중 적용된다(Critical) —
    예: AAlpha=0.25 를 넣으면 중심 알파가 0.0625 로, SCCard 가 대체한 하드 섀도(0.1)보다도
    옅어진다. 모양은 항상 불투명(1.0)으로 채우고, 실제 알파는 아래 SHADOW_PROP_COLOR 에서만
    적용한다. }
  var LBrush: ID2D1SolidColorBrush;
  if not Succeeded(LWorkDC.CreateSolidColorBrush(D2D1ColorF(1, 1, 1, 1), nil, LBrush)) then
  begin
    Exit;
  end;

  LWorkDC.SetTarget(LShapeBmp as ID2D1Image);
  LWorkDC.BeginDraw;
  LWorkDC.Clear(D2D1ColorF(0, 0, 0, 0));   // 완전 투명 — TARGET 비트맵의 초기 내용은 미정의
  ADrawShape(LWorkDC, LBrush);

  if not Succeeded(LWorkDC.EndDraw) then
  begin
    Exit;
  end;

  { 2) 그 모양 위에 D2D 그림자 이펙트(가우시안 블러)를 입혀 최종 비트맵으로 굽는다(캐시 가능한
    형태로). }
  var LEffect: ID2D1Effect;
  if not Succeeded(LWorkDC.CreateEffect(CLSID_D2D1Shadow, LEffect)) then
  begin
    Exit;
  end;

  { 주의: 이 헤더(Vcl.Direct2D.pas)에서는 ID2D1Bitmap/ID2D1Bitmap1 이 ID2D1Image 를 상속하도록
    번역되어 있지 않다(실제 D2D ABI 와 달리 남매 인터페이스로 선언됨) — "as ID2D1Image" 로
    QueryInterface 해 넘긴다. 실제 COM 객체는 이 QI 를 지원한다. }
  LEffect.SetInput(0, LShapeBmp as ID2D1Image, True);

  { 주의: ID2D1Properties.SetValue 의 data 파라미터는 PByte 다(brief 원안은 @ABlur/@LColor 를 그대로
    넘겼으나 PSingle/^TD2D1ColorF → PByte 는 서로 다른 포인터 타입이라 캐스팅 없이는 E2010).
    PByte(...) 로 명시 캐스팅한다. }
  LEffect.SetValue(D2D1_SHADOW_PROP_BLUR_STANDARD_DEVIATION, D2D1_PROPERTY_TYPE_FLOAT,
    PByte(@ABlur), SizeOf(Single));

  var LColor := AColor;
  LEffect.SetValue(D2D1_SHADOW_PROP_COLOR, D2D1_PROPERTY_TYPE_VECTOR4,
    PByte(@LColor), SizeOf(TD2D1ColorF));

  { 주의: ID2D1DeviceContext.DrawImage 는 이 헤더에 ID2D1Effect 오버로드가 없다(procedure 한 종류,
    image: ID2D1Image 하나뿐) — GetOutput 으로 이펙트의 출력 이미지를 얻어 그린다
    (ID2D1Effect.GetOutput 문서에 "DrawImage 로 그릴 수 있다"고 명시돼 있다). }
  var LOutputImage: ID2D1Image;
  LEffect.GetOutput(LOutputImage);

  var LTargetBmp: ID2D1Bitmap1;
  if not Succeeded(LWorkDC.CreateBitmap(ASize, nil, 0, @LProps, LTargetBmp)) then
  begin
    Exit;
  end;

  LWorkDC.SetTarget(LTargetBmp as ID2D1Image);
  LWorkDC.BeginDraw;
  LWorkDC.Clear(D2D1ColorF(0, 0, 0, 0));   // 완전 투명 — TARGET 비트맵의 초기 내용은 미정의
  LWorkDC.DrawImage(LOutputImage, nil, nil, D2D1_INTERPOLATION_MODE_LINEAR,
    D2D1_COMPOSITE_MODE_SOURCE_OVER);

  var LHR := LWorkDC.EndDraw;
  if not Succeeded(LHR) then
  begin
    { 주의: DrawShadow 는 실패할 때마다(즉 매 프레임) 이 경로를 타므로 무가드 Warn 은 로그를
      프레임마다 채운다 — DrawShadowFallback 이 쓰는 것과 같은 1회성 플래그로 묶는다(Important I-3). }
    if not FShadowFallbackLogged then
    begin
      TLog.Instance.Warn(SRes(@SDirect2DBuildShadowBitmapEndDrawFailedFormat, [Cardinal(LHR)]), 'D2D');
      FShadowFallbackLogged := True;
    end;

    Exit;
  end;

  Inc(FBlurBakes);
  Result := LTargetBmp;
end;

function TD2DCanvas.BuildShadowBitmap(AWidth, AHeight, ARadius: Integer;
  ABlur: Single; AColor: TColor; AAlpha: Single): ID2D1Bitmap;
begin
  { 블러가 번질 여백을 사방에 둔다. }
  var LPad := Ceil(ABlur * 3);
  var LSize: TD2D1SizeU;
  LSize.width := AWidth + LPad * 2;
  LSize.height := AHeight + LPad * 2;

  var LRR: TD2D1RoundedRect;
  LRR.rect := D2DRectF(Rect(LPad, LPad, LPad + AWidth, LPad + AHeight));
  LRR.radiusX := ARadius;
  LRR.radiusY := ARadius;

  Result := BakeBlurred(LSize, ABlur, D2DColor(AColor, AAlpha),
    procedure(AContext: ID2D1DeviceContext; ABrush: ID2D1SolidColorBrush)
    begin
      AContext.FillRoundedRectangle(LRR, ABrush);
    end);
end;

procedure TD2DCanvas.DrawShadowFallback(const ARect: TRect; ARadius: Integer;
  ABlur: Single; AOffsetX, AOffsetY: Integer; AColor: TColor; AAlpha: Single);
begin
  { ID2D1DeviceContext 를 못 얻는 환경 — 반경을 넓혀가며 알파를 낮춘 둥근 사각형 다중 패스로
    그라데이션을 흉내 낸다. 진짜 가우시안은 아니지만 '오프셋된 단일 하드 사각형'보다는 낫다. }
  { 주의: 원인을 단정하지 않는다 — BuildShadowBitmap 은 장치 컨텍스트 말고도 이펙트·비트맵 생성,
    EndDraw 실패 등 여러 자리에서 nil 을 준다. 「ID2D1DeviceContext 없음」처럼 한 원인으로
    적으면 다른 결함이 「환경이 D2D 1.1 을 지원하지 않는다」로 읽힌다. 캔버스 클래스를 함께
    남겨 어느 캔버스인지 가를 수 있게 한다. }
  if not FShadowFallbackLogged then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DShadowBitmapBakeFailedFormat, [ClassName]), 'D2D');
    FShadowFallbackLogged := True;
  end;

  var LSteps := Max(2, Round(ABlur));
  for var I := LSteps downto 1 do
  begin
    var LGrow := Round(ABlur * I / LSteps);
    var LA := AAlpha * (1.0 - I / (LSteps + 1)) / LSteps * 2;

    FillRoundRect(
      Rect(ARect.Left + AOffsetX - LGrow, ARect.Top + AOffsetY - LGrow,
           ARect.Right + AOffsetX + LGrow, ARect.Bottom + AOffsetY + LGrow),
      ARadius + LGrow, AColor, LA);
  end;
end;

procedure TD2DCanvas.DrawShadow(const ARect: TRect; ARadius: Integer; ABlur: Single;
  AOffsetX, AOffsetY: Integer; AColor: TColor; AAlpha: Single);
begin
  if (FTarget = nil) or ARect.IsEmpty then
  begin
    Exit;
  end;

  if ABlur <= 0 then
  begin
    FillRoundRect(Rect(ARect.Left + AOffsetX, ARect.Top + AOffsetY,
      ARect.Right + AOffsetX, ARect.Bottom + AOffsetY), ARadius, AColor, AAlpha);
    Exit;
  end;

  { 주의: BuildShadowBitmap 은 FTarget/FOffscreenTarget 을 전혀 건드리지 않는 독립 디바이스
    컨텍스트에서 모양+이펙트를 굽는다 — 그래서 화면이든(FTarget=FDCTarget) 이미 열린
    오프스크린 안이든(FTarget=FOffscreenTarget) 상관없이 안전하게 호출할 수 있다. 여기서
    FOffscreenTarget 여부로 분기할 필요가 없다(과거엔 BeginOffscreen 을 내부에서 재사용해
    중첩 문제가 있었으나 지금은 아니다). }
  { 주의: %.1f/%.2f 로 블러·알파를 반올림해 키에 넣는다 — 예: ABlur=8.04 와 8.06 은 같은 "8.0"
    엔트리를 공유한다(Minor M-2). 오늘은 호출측이 고정 상수만 넘겨 무해하지만, 향후 애니메이션
    등으로 연속값을 넘기면 시각적으로 다른 두 그림자가 같은 캐시 비트맵을 공유하게 된다. }
  var LKey := Format('%d|%d|%d|%.1f|%d|%.2f',
    [ARect.Width, ARect.Height, ARadius, ABlur, ColorToRGB(AColor), AAlpha]);

  var LBmp := FShadowCache.Find(LKey);
  if LBmp = nil then
  begin
    LBmp := BuildShadowBitmap(ARect.Width, ARect.Height, ARadius, ABlur, AColor, AAlpha);

    if LBmp = nil then
    begin
      DrawShadowFallback(ARect, ARadius, ABlur, AOffsetX, AOffsetY, AColor, AAlpha);
      Exit;
    end;

    var LPixels: TD2D1SizeU;
    LBmp.GetPixelSize(LPixels);
    FShadowCache.Add(LKey, LBmp, Int64(LPixels.width) * LPixels.height * 4);
  end;

  { BuildShadowBitmap 이 사방에 Ceil(ABlur*3) 만큼 여백을 두었다 — 그만큼 왼쪽·위로 당겨 그린다. }
  var LPad := Ceil(ABlur * 3);
  var LSize := BitmapSize(LBmp);

  DrawBitmap(LBmp, Rect(
    ARect.Left + AOffsetX - LPad,
    ARect.Top + AOffsetY - LPad,
    ARect.Left + AOffsetX - LPad + LSize.cx,
    ARect.Top + AOffsetY - LPad + LSize.cy));
end;

procedure TD2DCanvas.DrawSvg(const ASvgXml: string; AX, AY, ASize: Integer; AAlpha: Single);
var
  LBuffer: TArray<Cardinal>;
  LBitmap: ID2D1Bitmap;
begin
  if (FTarget = nil) or (ASvgXml = '') or (ASize <= 0) then
  begin
    Exit;
  end;

  { 주의: 구운 비트맵을 기억한다. 같은 그림을 프레임마다 다시 파싱·래스터화하면 SVG 하나에 수백 µs 가 들어,
    그림이 여럿인 화면은 호버로 다시 그리는 것만으로 느려진다. 비트맵은 렌더타깃 소속이라 타깃이 바뀌면 버린다. }
  if FSvgBitmapsGen <> FDeviceGeneration then
  begin
    FSvgBitmaps.Clear;
    FSvgBitmapsGen := FDeviceGeneration;
  end;

  var LKey := IntToStr(ASize) + ':' + ASvgXml;
  if not FSvgBitmaps.TryGetValue(LKey, LBitmap) then
  begin
    // ASize×ASize premultiplied BGRA 로 그려(RenderSvgToBuffer) 현재 캔버스 RT 의 비트맵으로.
    if not RenderSvgToBuffer(UTF8Encode(ASvgXml), ASize, ASize, LBuffer) then
    begin
      Exit;
    end;

    LBitmap := CreateBitmapFromBuffer(PCardinal(LBuffer), ASize, ASize);
    if LBitmap = nil then
    begin
      Exit;
    end;

    if FSvgBitmaps.Count >= 64 then
    begin
      FSvgBitmaps.Clear;
    end;

    FSvgBitmaps.Add(LKey, LBitmap);
  end;

  DrawBitmap(LBitmap, Rect(AX, AY, AX + ASize, AY + ASize), AAlpha);
end;

procedure TD2DCanvas.DrawSvg(const ASvgXml: string; const ADest: TRect; AAlpha: Single);
begin
  var LSize := Min(ADest.Width, ADest.Height);
  DrawSvg(ASvgXml, ADest.Left, ADest.Top, LSize, AAlpha);
end;

procedure TD2DCanvas.DrawSvgFile(const AFileName: string; AX, AY, ASize: Integer; AAlpha: Single);
begin
  if not TFile.Exists(AFileName) then
  begin
    Exit;
  end;

  DrawSvg(TFile.ReadAllText(AFileName, TEncoding.UTF8), AX, AY, ASize, AAlpha);
end;

procedure TD2DCanvas.DrawSvgResource(const AResName: string; AX, AY, ASize: Integer; AAlpha: Single);
var
  LStream: TResourceStream;
  LBytes: TBytes;
begin
  if FindResource(ProgramInstance, PChar(AResName), RT_RCDATA) = 0 then
  begin
    Exit;
  end;

  LStream := TResourceStream.Create(ProgramInstance, AResName, RT_RCDATA);
  try
    SetLength(LBytes, LStream.Size);
    if LStream.Size > 0 then
    begin
      LStream.ReadBuffer(LBytes[0], LStream.Size);
    end;
  finally
    LStream.Free;
  end;

  DrawSvg(TEncoding.UTF8.GetString(LBytes), AX, AY, ASize, AAlpha);
end;

function TD2DCanvas.CreateSvgDocumentFromXml(const ASvgXml: string;
  AWidth, AHeight: Single): IUnknown;
var
  LDC5: ID2D1DeviceContext5;

  function DocumentOf(const AText: string): IUnknown;
  begin
    Result := nil;
    var Bytes := TEncoding.UTF8.GetBytes(AText);
    if Bytes = nil then
      Exit;
    var Memory := TMemoryStream.Create;
    var Stream := TStreamAdapter.Create(Memory, soOwned) as IStream;
    Memory.WriteBuffer(Bytes[0], Length(Bytes));
    Memory.Position := 0;

    var Viewport: D2D1_SIZE_F;
    Viewport.width := AWidth;
    Viewport.height := AHeight;
    var Document: ID2D1SvgDocument;
    if Succeeded(LDC5.CreateSvgDocument(Stream, Viewport, Document)) then
      Result := Document;
  end;

begin
  Result := nil;
  if FTarget = nil then
    Exit;
  if not Supports(Drawn^, ID2D1DeviceContext5, LDC5) then
    Exit;

  if SvgIsPlain(ASvgXml) then
    Result := DocumentOf(ASvgXml);
  { not plain, or refused as it is: a prefix without its namespace, for one }
  if Result = nil then
  begin
    var Plain: string;
    var Missing: TArray<string>;
    if SvgRewrite(ASvgXml, AWidth, AHeight, Plain, Missing) then
      Result := DocumentOf(Plain);
  end;
end;

procedure TD2DCanvas.DrawSvgImage(ASvgDoc: IUnknown; AX, AY, ASize: Integer);
var
  LDC5: ID2D1DeviceContext5;
  LDoc: ID2D1SvgDocument;
  LMatrix: TD2D1Matrix3x2F;
begin
  if (FTarget = nil) or (ASvgDoc = nil) then
  begin
    Exit;
  end;

  if ASize <= 0 then   // 최소화 상태 등 렌더 의미 없음
  begin
    Exit;
  end;

  if not Supports(Drawn^, ID2D1DeviceContext5, LDC5) then
  begin
    Exit;
  end;

  if not Supports(ASvgDoc, ID2D1SvgDocument, LDoc) then
  begin
    Exit;
  end;

  // 뷰포트 크기에 맞춰 스케일 + 이동 변환
  var LViewport: D2D1_SIZE_F;
  LDoc.GetViewportSize(LViewport);

  var LScale: Single := 1.0;
  if (LViewport.width > 0) and (LViewport.height > 0) then
  begin
    LScale := Min(ASize / LViewport.width, ASize / LViewport.height);
  end;

  if LScale < 0.001 then   // 의미 있는 크기 아님
  begin
    Exit;
  end;

  { 주의: I-2: 호출 시점의 변환을 저장해두고 그 위에 곱해서 적용 — ResetTransform 으로 되돌리면
    호출자가 PushTransform 등으로 쌓아둔 바깥 변환까지 항등으로 지워버린다(이 유닛이 막
    금지하려는 "SetTransform 중첩 덮어쓰기" 패턴을 내부 메서드가 그대로 저지르는 셈). }
  var LSaved := CurrentTransform;

  LMatrix._11 := LScale;
  LMatrix._12 := 0;
  LMatrix._21 := 0;
  LMatrix._22 := LScale;
  LMatrix._31 := AX;
  LMatrix._32 := AY;

  { 주의: DrawSvgDocument(네이티브 호출)가 예외를 던지면 try/finally 없이는 아래 SetTransform
    복원이 건너뛰어져 합성된 행렬이 렌더타깃에 그대로 남는다 — 이번 프레임의 이후 모든
    그리기가 잘못된 변환으로 렌더링되고, 나중의 PopTransform 은 타깃 위 행렬과 어긋나는
    값으로 복원해 조용한 시각적 손상을 낳는다. }
  FTarget.SetTransform(LMatrix * LSaved);
  try
    LDC5.DrawSvgDocument(LDoc);
  finally
    { 변환 복원 — 호출자의 변환으로 되돌린다(항등이 아니라 저장해둔 값). }
    FTarget.SetTransform(LSaved);
  end;
end;

class function TD2DCanvas.D2DFactory: ID2D1Factory;
begin
  EnsureFactories;
  Result := GD2DFactory;
end;

{$REGION 'SVG 문서'}

function RenderSvgToBuffer(const ASvgUtf8: AnsiString; AWidth, AHeight: Integer; var ABuffer: TArray<Cardinal>): Boolean;
begin
  Result := False;
  if (ASvgUtf8 = '') or (AWidth <= 0) or (AHeight <= 0) then
    Exit;

  var Surface := TD2DBitmapCanvas.Create(AWidth, AHeight);
  try
    if not Surface.BeginDraw then
      Exit;

    var Drawn := False;
    try
      var Context: ID2D1DeviceContext5;
      if not Supports(Surface.CurrentTarget, ID2D1DeviceContext5, Context) then
        Exit;

      var Document := Surface.CreateSvgDocumentFromXml(UTF8ToString(ASvgUtf8), AWidth, AHeight);
      var SvgDocument: ID2D1SvgDocument;
      if not Supports(Document, ID2D1SvgDocument, SvgDocument) then
        Exit;

      { the document fills the surface: no viewBox - its width and height are one; then the root as large as the
        viewport (100%), the viewBox scaled into it as its preserveAspectRatio says }
      var Root: ID2D1SvgElement;
      SvgDocument.GetRoot(Root);
      if Root <> nil then
      begin
        if not Root.IsAttributeSpecified('viewBox') then
        begin
          var DocumentWidth, DocumentHeight: D2D1_SVG_LENGTH;
          if Succeeded(Root.GetAttributeValue('width', D2D1_SVG_ATTRIBUTE_POD_TYPE_LENGTH, @DocumentWidth,
              SizeOf(DocumentWidth))) and Succeeded(Root.GetAttributeValue('height', D2D1_SVG_ATTRIBUTE_POD_TYPE_LENGTH,
              @DocumentHeight, SizeOf(DocumentHeight))) and (DocumentWidth.units = D2D1_SVG_LENGTH_UNITS_NUMBER) and
            (DocumentHeight.units = D2D1_SVG_LENGTH_UNITS_NUMBER) and (DocumentWidth.value > 0) and
            (DocumentHeight.value > 0) then
          begin
            var Box: D2D1_SVG_VIEWBOX;
            Box.x := 0;
            Box.y := 0;
            Box.width := DocumentWidth.value;
            Box.height := DocumentHeight.value;
            Root.SetAttributeValue('viewBox', D2D1_SVG_ATTRIBUTE_POD_TYPE_VIEWBOX, @Box, SizeOf(Box));
          end;
        end;

        var Whole: D2D1_SVG_LENGTH;
        Whole.value := 100;
        Whole.units := D2D1_SVG_LENGTH_UNITS_PERCENTAGE;
        Root.SetAttributeValue('width', D2D1_SVG_ATTRIBUTE_POD_TYPE_LENGTH, @Whole, SizeOf(Whole));
        Root.SetAttributeValue('height', D2D1_SVG_ATTRIBUTE_POD_TYPE_LENGTH, @Whole, SizeOf(Whole));
      end;

      Surface.CurrentTarget.Clear(D2D1ColorF(0, 0, 0, 0));
      Context.DrawSvgDocument(SvgDocument);
      Drawn := True;
    finally
      Surface.EndDraw;
    end;

    if not Drawn then
      Exit;

    SetLength(ABuffer, AWidth * AHeight);
    Result := Surface.CopyPixelsTo(PByte(ABuffer), AWidth * 4);
  finally
    Surface.Free;
  end;
end;

{ 문자열에서 정수 부분을 파싱(공백/부호/소수 허용, 첫 숫자군만). }
function ExtractNum(const AText: string; var APos: Integer): Integer;
begin
  var LLen := Length(AText);
  while (APos <= LLen) and not CharInSet(AText[APos], ['0'..'9', '-', '.']) do
  begin
    Inc(APos);
  end;

  var LStart := APos;
  while (APos <= LLen) and CharInSet(AText[APos], ['0'..'9', '-', '.']) do
  begin
    Inc(APos);
  end;

  Result := Trunc(StrToFloatDef(Copy(AText, LStart, APos - LStart), 0, TFormatSettings.Invariant));
end;

{ 태그 문자열 안에서 실제 속성으로 쓰인 AName 의 위치를 찾는다(없으면 0).
  단어 경계 검사: 앞 문자가 공백/따옴표류여야 하고('stroke-width' 등 오매치 방지),
  이름 뒤(공백 허용)에 '=' 가 와야 한다(style="width:..." 값 내부 오매치 방지). }
function FindAttr(const ATag, AName: string): Integer;
begin
  Result := 0;
  var LLen := Length(ATag);
  var LFrom := 1;
  repeat
    var LPos := Pos(AName, ATag, LFrom);
    if LPos <= 0 then
    begin
      Exit;
    end;

    // 이름 끝 다음부터 공백을 건너뛰고 '=' 인지 확인
    var LAfter := LPos + Length(AName);
    while (LAfter <= LLen) and CharInSet(ATag[LAfter], [' ', #9, #10, #13]) do
    begin
      Inc(LAfter);
    end;

    if (LPos > 1) and CharInSet(ATag[LPos - 1], [' ', #9, #10, #13, '"', '''']) and
       (LAfter <= LLen) and (ATag[LAfter] = '=') then
    begin
      Exit(LPos);
    end;

    LFrom := LPos + 1;
  until False;
end;

{ 길이 속성(width·height)의 값(px). 단위(mm, pt 등)는 96dpi 의 px 로 바꾼다. 없거나 백분율이면 0. }
function AttrLength(const ATag, AName: string): Integer;
begin
  Result := 0;
  var LAt := FindAttr(ATag, AName);
  if LAt <= 0 then
  begin
    Exit;
  end;

  var LP: Integer := LAt + Length(AName);
  while (LP <= Length(ATag)) and not CharInSet(ATag[LP], ['0'..'9', '-', '.', '>']) do
    Inc(LP);
  var LStart := LP;
  while (LP <= Length(ATag)) and CharInSet(ATag[LP], ['0'..'9', '-', '.']) do
    Inc(LP);
  var LValue := StrToFloatDef(Copy(ATag, LStart, LP - LStart), 0, TFormatSettings.Invariant);

  var LUnit := '';
  while (LP <= Length(ATag)) and CharInSet(ATag[LP], ['a'..'z', 'A'..'Z', '%']) do
  begin
    LUnit := LUnit + ATag[LP];
    Inc(LP);
  end;
  case IndexText(LUnit, ['pt', 'pc', 'mm', 'cm', 'in', 'em', 'rem', '%']) of
    0: LValue := LValue * 96 / 72;
    1, 5, 6: LValue := LValue * 16;
    2: LValue := LValue * 96 / 25.4;
    3: LValue := LValue * 96 / 2.54;
    4: LValue := LValue * 96;
    7: Exit;
  end;
  if (LUnit = '') or SameText(LUnit, 'px') then
    Exit(Trunc(LValue));
  Result := Round(EnsureRange(LValue, 0.0, 1.0E6));
end;

procedure SvgNaturalSize(const ASvg: string; out AWidth, AHeight: Integer);
begin
  AWidth := 0;
  AHeight := 0;

  { <svg 루트 태그 구간(첫 '<svg' ~ 그 뒤 첫 '>')만 잘라 속성을 찾는다
    — 주석/스타일/자식 요소의 stroke-width 등 오매치 방지 }
  var LTag := '';
  var LOpen := Pos('<svg', ASvg);
  if LOpen > 0 then
  begin
    var LClose := Pos('>', ASvg, LOpen);
    if LClose > LOpen then
    begin
      LTag := Copy(ASvg, LOpen, LClose - LOpen + 1);
    end;
  end;

  if LTag = '' then
  begin
    LTag := ASvg;   // 루트 태그를 못 찾으면 기존처럼 전체에서 검색(방어적 폴백)
  end;

  { 주의: 고유 크기는 width·height 다 — viewBox 는 좌표계일 뿐이다. viewBox 를 먼저 쓰면 Material Symbols 처럼
    width="24" viewBox="0 -960 960 960" 인 아이콘이 960 x 960 이 되어 AutoSize 인 TImage 가 40배로 커졌다.
    백분율(width="100%")은 크기가 아니므로 건너뛰고, 없는 쪽만 viewBox 로 채운다. }
  AWidth := AttrLength(LTag, 'width');
  AHeight := AttrLength(LTag, 'height');

  var LVb := FindAttr(LTag, 'viewBox');
  if (LVb > 0) and ((AWidth <= 0) or (AHeight <= 0)) then
  begin
    var LP := LVb;
    ExtractNum(LTag, LP);   // minx
    ExtractNum(LTag, LP);   // miny
    var LVbW := ExtractNum(LTag, LP);
    var LVbH := ExtractNum(LTag, LP);

    // 한쪽만 있으면 viewBox 의 비율로 다른 쪽을 정한다(브라우저와 같다).
    if (AWidth > 0) and (LVbW > 0) then
    begin
      AHeight := Round(AWidth * LVbH / LVbW);
    end
    else
    if (AHeight > 0) and (LVbH > 0) then
    begin
      AWidth := Round(AHeight * LVbW / LVbH);
    end
    else
    begin
      AWidth := LVbW;
      AHeight := LVbH;
    end;
  end;

  { 최종 기본값 }
  if AWidth <= 0 then
  begin
    AWidth := 24;
  end;

  if AHeight <= 0 then
  begin
    AHeight := 24;
  end;
end;

{$ENDREGION}

{$REGION 'SVG 경로'}

{ SVG 경로 글자를 지오메트리 싱크에 풀어 넣는 파서.
  주의: 기본 컨트롤의 아이콘(닫기·화살표·펼치기 표시…)이 전부 이 길로 그려진다. 여기가 외부 DLL 에 기대면
    DLL 을 싣지 않은 앱은 아이콘 자리가 전부 빈다 — 그래서 캔버스가 직접 읽는다. }
function SvgPoint(AX, AY: Single): TD2D1Point2F; inline;
begin
  Result.x := AX;
  Result.y := AY;
end;

function SvgBezier(ACX1, ACY1, ACX2, ACY2, AX, AY: Single): TD2D1BezierSegment; inline;
begin
  Result.point1 := SvgPoint(ACX1, ACY1);
  Result.point2 := SvgPoint(ACX2, ACY2);
  Result.point3 := SvgPoint(AX, AY);
end;


type
  TSvgPathParser = class
  private
    FData: string;
    FLen: Integer;
    FPos: Integer;
    FCurX, FCurY: Single;
    FStartX, FStartY: Single;
    FLastCX, FLastCY: Single;
    FLastCmd: Char;
    FFigureOpen: Boolean;

    procedure SkipWhitespaceAndComma;
    function PeekChar: Char;
    function IsDigitOrSign: Boolean;
    function ReadNumber: Single;
    function ReadFlag: Integer;
    procedure AddQuadBezierAsCubic(ASink: ID2D1GeometrySink; AQX, AQY, AX1, AY1: Single);
    procedure AddSvgArc(ASink: ID2D1GeometrySink; AX0, AY0, ARX, ARY, ARotation: Single; ALargeArc, ASweep: Integer; AX1, AY1: Single);
  public
    procedure Parse(const AData: string; ASink: ID2D1GeometrySink);
  end;

procedure TSvgPathParser.SkipWhitespaceAndComma;
begin
  while (FPos <= FLen) and CharInSet(FData[FPos], [' ', #9, #10, #13, ',']) do
    Inc(FPos);
end;

function TSvgPathParser.PeekChar: Char;
begin
  if FPos <= FLen then
    Result := FData[FPos]
  else
    Result := #0;
end;

function TSvgPathParser.IsDigitOrSign: Boolean;
begin
  Result := CharInSet(PeekChar, ['0'..'9', '+', '-', '.']);
end;

function TSvgPathParser.ReadNumber: Single;
var
  LStart: Integer;
begin
  SkipWhitespaceAndComma;
  LStart := FPos;

  { 부호 }
  if (FPos <= FLen) and CharInSet(FData[FPos], ['+', '-']) then
    Inc(FPos);

  { 정수부 }
  while (FPos <= FLen) and CharInSet(FData[FPos], ['0'..'9']) do
    Inc(FPos);

  { 소수점 }
  if (FPos <= FLen) and (FData[FPos] = '.') then
  begin
    Inc(FPos);
    while (FPos <= FLen) and CharInSet(FData[FPos], ['0'..'9']) do
      Inc(FPos);
  end;

  { 지수 }
  if (FPos <= FLen) and CharInSet(FData[FPos], ['e', 'E']) then
  begin
    Inc(FPos);
    if (FPos <= FLen) and CharInSet(FData[FPos], ['+', '-']) then
      Inc(FPos);
    while (FPos <= FLen) and CharInSet(FData[FPos], ['0'..'9']) do
      Inc(FPos);
  end;

  if FPos = LStart then
    Result := 0
  else
    TextToSingle(PChar(FData) + (LStart - 1), FPos - LStart, '.', 0, Result);
end;

function TSvgPathParser.ReadFlag: Integer;
begin
  SkipWhitespaceAndComma;
  if (FPos <= FLen) and CharInSet(FData[FPos], ['0', '1']) then
  begin
    if FData[FPos] = '1' then
      Result := 1
    else
      Result := 0;
    Inc(FPos);
  end
  else
    Result := 0;
end;

procedure TSvgPathParser.AddQuadBezierAsCubic(ASink: ID2D1GeometrySink;
  AQX, AQY, AX1, AY1: Single);
var
  LCX1, LCY1, LCX2, LCY2: Single;
begin
  { 2차 곡선을 3차로: 첫 제어점 = 시작 + 2/3*(Q - 시작), 둘째 제어점 = 끝 + 2/3*(Q - 끝) }
  LCX1 := FCurX + 2.0 / 3.0 * (AQX - FCurX);
  LCY1 := FCurY + 2.0 / 3.0 * (AQY - FCurY);
  LCX2 := AX1 + 2.0 / 3.0 * (AQX - AX1);
  LCY2 := AY1 + 2.0 / 3.0 * (AQY - AY1);
  ASink.AddBezier(SvgBezier(LCX1, LCY1, LCX2, LCY2, AX1, AY1));
end;

procedure TSvgPathParser.AddSvgArc(ASink: ID2D1GeometrySink;
  AX0, AY0, ARX, ARY, ARotation: Single;
  ALargeArc, ASweep: Integer; AX1, AY1: Single);
var
  LCos, LSin: Single;
  LDX2, LDY2: Single;
  LX1P, LY1P: Single;
  LRX2, LRY2, LX1P2, LY1P2: Single;
  LLambda: Single;
  LSQ, LCoeF: Single;
  LCXP, LCYP: Single;
  LCX, LCY: Single;
  LUX, LUY, LVX, LVY: Single;
  LN, LP: Single;
  LTheta1, LDTheta: Single;
  LRadAngle: Single;
  LSegs: Integer;
  LDelta: Single;
  LT: Single;
  LAngle1, LAngle2: Single;
  I: Integer;
  LA1CosT, LA1SinT, LA2CosT, LA2SinT: Single;
  LE2X, LE2Y: Single;
  LQ1X, LQ1Y, LQ2X, LQ2Y: Single;
begin
  if (AX0 = AX1) and (AY0 = AY1) then
    Exit;

  ARX := Abs(ARX);
  ARY := Abs(ARY);
  if (ARX < 0.001) or (ARY < 0.001) then
  begin
    ASink.AddLine(SvgPoint(AX1, AY1));
    Exit;
  end;

  LRadAngle := ARotation * PI / 180.0;
  LCos := Cos(LRadAngle);
  LSin := Sin(LRadAngle);

  LDX2 := (AX0 - AX1) / 2.0;
  LDY2 := (AY0 - AY1) / 2.0;
  LX1P := LCos * LDX2 + LSin * LDY2;
  LY1P := -LSin * LDX2 + LCos * LDY2;

  LRX2 := ARX * ARX;
  LRY2 := ARY * ARY;
  LX1P2 := LX1P * LX1P;
  LY1P2 := LY1P * LY1P;

  { 반경 보정 }
  LLambda := LX1P2 / LRX2 + LY1P2 / LRY2;
  if LLambda > 1.0 then
  begin
    ARX := ARX * Sqrt(LLambda);
    ARY := ARY * Sqrt(LLambda);
    LRX2 := ARX * ARX;
    LRY2 := ARY * ARY;
  end;

  { 중심 계산 }
  LSQ := (LRX2 * LRY2 - LRX2 * LY1P2 - LRY2 * LX1P2) /
         (LRX2 * LY1P2 + LRY2 * LX1P2);
  if LSQ < 0 then
    LSQ := 0;
  LCoeF := Sqrt(LSQ);
  if ALargeArc = ASweep then
    LCoeF := -LCoeF;

  LCXP := LCoeF * ARX * LY1P / ARY;
  LCYP := -LCoeF * ARY * LX1P / ARX;

  LCX := LCos * LCXP - LSin * LCYP + (AX0 + AX1) / 2.0;
  LCY := LSin * LCXP + LCos * LCYP + (AY0 + AY1) / 2.0;

  { 각도 계산 }
  LUX := (LX1P - LCXP) / ARX;
  LUY := (LY1P - LCYP) / ARY;
  LN := Sqrt(LUX * LUX + LUY * LUY);
  if LN < 0.001 then
    LN := 0.001;
  LP := LUX;
  if LUY < 0 then
    LTheta1 := -ArcCos(LP / LN)
  else
    LTheta1 := ArcCos(LP / LN);

  LVX := (-LX1P - LCXP) / ARX;
  LVY := (-LY1P - LCYP) / ARY;
  LN := Sqrt((LUX * LUX + LUY * LUY) * (LVX * LVX + LVY * LVY));
  if LN < 0.001 then
    LN := 0.001;
  LP := LUX * LVX + LUY * LVY;
  if LP / LN < -1.0 then
  begin
    LDTheta := PI;
  end
  else
  if LP / LN > 1.0 then
  begin
    LDTheta := 0;
  end
  else
  if (LUX * LVY - LUY * LVX) < 0 then
  begin
    LDTheta := -ArcCos(LP / LN);
  end
  else
  begin
    LDTheta := ArcCos(LP / LN);
  end;

  if (ASweep = 0) and (LDTheta > 0) then
  begin
    LDTheta := LDTheta - 2.0 * PI;
  end
  else
  if (ASweep = 1) and (LDTheta < 0) then
  begin
    LDTheta := LDTheta + 2.0 * PI;
  end;

  { 세그먼트로 분할하여 베지어 근사 }
  LSegs := Ceil(Abs(LDTheta) / (PI / 2.0));
  if LSegs < 1 then
    LSegs := 1;
  LDelta := LDTheta / LSegs;
  LT := 8.0 / 3.0 * Sin(LDelta / 4.0) * Sin(LDelta / 4.0) / Sin(LDelta / 2.0);

  for I := 0 to LSegs - 1 do
  begin
    LAngle1 := LTheta1 + I * LDelta;
    LAngle2 := LTheta1 + (I + 1) * LDelta;

    LA1CosT := Cos(LAngle1);
    LA1SinT := Sin(LAngle1);
    LA2CosT := Cos(LAngle2);
    LA2SinT := Sin(LAngle2);

    LE2X := LCos * ARX * LA2CosT - LSin * ARY * LA2SinT + LCX;
    LE2Y := LSin * ARX * LA2CosT + LCos * ARY * LA2SinT + LCY;

    var LE1X := LCos * ARX * LA1CosT - LSin * ARY * LA1SinT + LCX;
    var LE1Y := LSin * ARX * LA1CosT + LCos * ARY * LA1SinT + LCY;

    LQ1X := LE1X + LT * (-LCos * ARX * LA1SinT - LSin * ARY * LA1CosT);
    LQ1Y := LE1Y + LT * (-LSin * ARX * LA1SinT + LCos * ARY * LA1CosT);
    LQ2X := LE2X - LT * (-LCos * ARX * LA2SinT - LSin * ARY * LA2CosT);
    LQ2Y := LE2Y - LT * (-LSin * ARX * LA2SinT + LCos * ARY * LA2CosT);

    ASink.AddBezier(SvgBezier(LQ1X, LQ1Y, LQ2X, LQ2Y, LE2X, LE2Y));
  end;
end;

procedure TSvgPathParser.Parse(const AData: string; ASink: ID2D1GeometrySink);
var
  LCmd: Char;
  LX, LY, LX1, LY1, LX2, LY2: Single;
  LRX, LRY, LRot: Single;
  LLargeArc, LSweep: Integer;
  LPrevX, LPrevY: Single;
begin
  FData := AData;
  FLen := Length(FData);
  FPos := 1;
  FCurX := 0;
  FCurY := 0;
  FStartX := 0;
  FStartY := 0;
  FLastCX := 0;
  FLastCY := 0;
  FLastCmd := #0;
  FFigureOpen := False;

  ASink.SetFillMode(D2D1_FILL_MODE_WINDING);

  while FPos <= FLen do
  begin
    SkipWhitespaceAndComma;
    if FPos > FLen then
      Break;

    LCmd := FData[FPos];

    if CharInSet(LCmd, ['A'..'Z', 'a'..'z']) then
      Inc(FPos)
    else
    begin
      { 암묵적 반복: 이전 명령을 재사용 }
      if FLastCmd = #0 then
        Break;
      LCmd := FLastCmd;
      if LCmd = 'M' then
      begin
        LCmd := 'L';
      end
      else
      if LCmd = 'm' then
      begin
        LCmd := 'l';
      end;
    end;

    repeat
      SkipWhitespaceAndComma;

      case LCmd of
        'M':
        begin
          if FFigureOpen then
            ASink.EndFigure(D2D1_FIGURE_END_OPEN);
          FCurX := ReadNumber;
          FCurY := ReadNumber;
          FStartX := FCurX;
          FStartY := FCurY;
          ASink.BeginFigure(SvgPoint(FCurX, FCurY), D2D1_FIGURE_BEGIN_FILLED);
          FFigureOpen := True;
          LCmd := 'L';
        end;

        'm':
        begin
          if FFigureOpen then
            ASink.EndFigure(D2D1_FIGURE_END_OPEN);
          FCurX := FCurX + ReadNumber;
          FCurY := FCurY + ReadNumber;
          FStartX := FCurX;
          FStartY := FCurY;
          ASink.BeginFigure(SvgPoint(FCurX, FCurY), D2D1_FIGURE_BEGIN_FILLED);
          FFigureOpen := True;
          LCmd := 'l';
        end;

        'L':
        begin
          LX := ReadNumber;
          LY := ReadNumber;
          ASink.AddLine(SvgPoint(LX, LY));
          FCurX := LX;
          FCurY := LY;
        end;

        'l':
        begin
          LX := FCurX + ReadNumber;
          LY := FCurY + ReadNumber;
          ASink.AddLine(SvgPoint(LX, LY));
          FCurX := LX;
          FCurY := LY;
        end;

        'H':
        begin
          LX := ReadNumber;
          ASink.AddLine(SvgPoint(LX, FCurY));
          FCurX := LX;
        end;

        'h':
        begin
          LX := FCurX + ReadNumber;
          ASink.AddLine(SvgPoint(LX, FCurY));
          FCurX := LX;
        end;

        'V':
        begin
          LY := ReadNumber;
          ASink.AddLine(SvgPoint(FCurX, LY));
          FCurY := LY;
        end;

        'v':
        begin
          LY := FCurY + ReadNumber;
          ASink.AddLine(SvgPoint(FCurX, LY));
          FCurY := LY;
        end;

        'C':
        begin
          LX1 := ReadNumber; LY1 := ReadNumber;
          LX2 := ReadNumber; LY2 := ReadNumber;
          LX := ReadNumber; LY := ReadNumber;
          ASink.AddBezier(SvgBezier(LX1, LY1, LX2, LY2, LX, LY));
          FLastCX := LX2;
          FLastCY := LY2;
          FCurX := LX;
          FCurY := LY;
        end;

        'c':
        begin
          LX1 := FCurX + ReadNumber; LY1 := FCurY + ReadNumber;
          LX2 := FCurX + ReadNumber; LY2 := FCurY + ReadNumber;
          LX := FCurX + ReadNumber; LY := FCurY + ReadNumber;
          ASink.AddBezier(SvgBezier(LX1, LY1, LX2, LY2, LX, LY));
          FLastCX := LX2;
          FLastCY := LY2;
          FCurX := LX;
          FCurY := LY;
        end;

        'S':
        begin
          if CharInSet(FLastCmd, ['C', 'c', 'S', 's']) then
          begin
            LX1 := 2 * FCurX - FLastCX;
            LY1 := 2 * FCurY - FLastCY;
          end
          else
          begin
            LX1 := FCurX;
            LY1 := FCurY;
          end;
          LX2 := ReadNumber; LY2 := ReadNumber;
          LX := ReadNumber; LY := ReadNumber;
          ASink.AddBezier(SvgBezier(LX1, LY1, LX2, LY2, LX, LY));
          FLastCX := LX2;
          FLastCY := LY2;
          FCurX := LX;
          FCurY := LY;
        end;

        's':
        begin
          if CharInSet(FLastCmd, ['C', 'c', 'S', 's']) then
          begin
            LX1 := 2 * FCurX - FLastCX;
            LY1 := 2 * FCurY - FLastCY;
          end
          else
          begin
            LX1 := FCurX;
            LY1 := FCurY;
          end;
          LX2 := FCurX + ReadNumber; LY2 := FCurY + ReadNumber;
          LX := FCurX + ReadNumber; LY := FCurY + ReadNumber;
          ASink.AddBezier(SvgBezier(LX1, LY1, LX2, LY2, LX, LY));
          FLastCX := LX2;
          FLastCY := LY2;
          FCurX := LX;
          FCurY := LY;
        end;

        'Q':
        begin
          LX1 := ReadNumber; LY1 := ReadNumber;
          LX := ReadNumber; LY := ReadNumber;
          AddQuadBezierAsCubic(ASink, LX1, LY1, LX, LY);
          FLastCX := LX1;
          FLastCY := LY1;
          FCurX := LX;
          FCurY := LY;
        end;

        'q':
        begin
          LX1 := FCurX + ReadNumber; LY1 := FCurY + ReadNumber;
          LX := FCurX + ReadNumber; LY := FCurY + ReadNumber;
          AddQuadBezierAsCubic(ASink, LX1, LY1, LX, LY);
          FLastCX := LX1;
          FLastCY := LY1;
          FCurX := LX;
          FCurY := LY;
        end;

        'T':
        begin
          if CharInSet(FLastCmd, ['Q', 'q', 'T', 't']) then
          begin
            LX1 := 2 * FCurX - FLastCX;
            LY1 := 2 * FCurY - FLastCY;
          end
          else
          begin
            LX1 := FCurX;
            LY1 := FCurY;
          end;
          LX := ReadNumber; LY := ReadNumber;
          AddQuadBezierAsCubic(ASink, LX1, LY1, LX, LY);
          FLastCX := LX1;
          FLastCY := LY1;
          FCurX := LX;
          FCurY := LY;
        end;

        't':
        begin
          if CharInSet(FLastCmd, ['Q', 'q', 'T', 't']) then
          begin
            LX1 := 2 * FCurX - FLastCX;
            LY1 := 2 * FCurY - FLastCY;
          end
          else
          begin
            LX1 := FCurX;
            LY1 := FCurY;
          end;
          LX := FCurX + ReadNumber; LY := FCurY + ReadNumber;
          AddQuadBezierAsCubic(ASink, LX1, LY1, LX, LY);
          FLastCX := LX1;
          FLastCY := LY1;
          FCurX := LX;
          FCurY := LY;
        end;

        'A':
        begin
          LRX := ReadNumber; LRY := ReadNumber;
          LRot := ReadNumber;
          LLargeArc := ReadFlag;
          LSweep := ReadFlag;
          LX := ReadNumber; LY := ReadNumber;
          LPrevX := FCurX;
          LPrevY := FCurY;
          AddSvgArc(ASink, LPrevX, LPrevY, LRX, LRY, LRot, LLargeArc, LSweep, LX, LY);
          FCurX := LX;
          FCurY := LY;
        end;

        'a':
        begin
          LRX := ReadNumber; LRY := ReadNumber;
          LRot := ReadNumber;
          LLargeArc := ReadFlag;
          LSweep := ReadFlag;
          LX := FCurX + ReadNumber; LY := FCurY + ReadNumber;
          LPrevX := FCurX;
          LPrevY := FCurY;
          AddSvgArc(ASink, LPrevX, LPrevY, LRX, LRY, LRot, LLargeArc, LSweep, LX, LY);
          FCurX := LX;
          FCurY := LY;
        end;

        'Z', 'z':
        begin
          ASink.EndFigure(D2D1_FIGURE_END_CLOSED);
          FFigureOpen := False;
          FCurX := FStartX;
          FCurY := FStartY;
        end;
      else
        Break;
      end;

      FLastCmd := LCmd;
      SkipWhitespaceAndComma;

    until (FPos > FLen) or CharInSet(FData[FPos], ['A'..'Z', 'a'..'z']) or (not IsDigitOrSign);
  end;

  { 열린 figure 닫기 }
  if FFigureOpen then
    ASink.EndFigure(D2D1_FIGURE_END_OPEN);
end;

class function TD2DCanvas.CreateSvgPathGeometry(const APathData: string): ID2D1PathGeometry;
begin
  Result := nil;
  if APathData = '' then
  begin
    Exit;
  end;

  var LFactory := D2DFactory;
  if LFactory = nil then
  begin
    Exit;
  end;

  var LGeometry: ID2D1PathGeometry;
  if not Succeeded(LFactory.CreatePathGeometry(LGeometry)) or (LGeometry = nil) then
  begin
    Exit;
  end;

  var LSink: ID2D1GeometrySink;
  if not Succeeded(LGeometry.Open(LSink)) or (LSink = nil) then
  begin
    Exit;
  end;

  { 주의: 읽다가 실패한 지오메트리를 돌려주면 안 된다 — 닫히지 않은 지오메트리로 그리면 그 프레임이
    통째로 실패한다. 어떤 예외든 nil 로 물러난다. }
  var LParser := TSvgPathParser.Create;
  try
    try
      LParser.Parse(APathData, LSink);
      if not Succeeded(LSink.Close) then
      begin
        Exit;
      end;
    except
      on E: Exception do
      begin
        Exit;
      end;
    end;
  finally
    LParser.Free;
  end;

  Result := LGeometry;
end;

procedure TD2DCanvas.DrawSvgPathGeometry(AGeometry: ID2D1PathGeometry; const ARect: TRectF;
  AViewBoxW, AViewBoxH, AStrokeWidth: Single; AColor: TColor; AAlpha: Single);
begin
  if (AGeometry = nil) or (AViewBoxW <= 0) or (AViewBoxH <= 0) then
  begin
    Exit;
  end;

  // 뷰박스 → 대상 사각형. 선 굵기도 함께 늘고 준다(SVG 와 같다).
  var LMatrix: TD2D1Matrix3x2F;
  LMatrix._11 := ARect.Width / AViewBoxW;
  LMatrix._12 := 0;
  LMatrix._21 := 0;
  LMatrix._22 := ARect.Height / AViewBoxH;
  LMatrix._31 := ARect.Left;
  LMatrix._32 := ARect.Top;

  PushTransform(LMatrix);
  try
    if AStrokeWidth > 0 then
    begin
      // SVG 의 기본값에 맞춘다 — 끝은 평평하게, 모서리는 뾰족하게, 뾰족함의 한도는 4.
      var LStroke := SolidStroke;
      LStroke.MiterLimit := 4;
      DrawGeometryEx(AGeometry, AColor, LStroke, AAlpha, AStrokeWidth);
    end
    else
    begin
      FillGeometry(AGeometry, AColor, AAlpha);
    end;
  finally
    PopTransform;
  end;
end;

{$ENDREGION}

class function TD2DCanvas.DWriteFactory: IDWriteFactory;
begin
  EnsureFactories;
  Result := GDWriteFactory;
end;

var
  GMeasureCanvas: TD2DCanvas;
  GMeasureLock: TRTLCriticalSection;
  { 잠금이 살아 있는가. 유닛이 정리된 뒤(프로세스 종료 중)에 늦게 해제되는 컨트롤이 재는 일이 있다 —
    지워진 잠금에 들어가면 종료가 접근 위반으로 끝나므로 그때는 잠그지 않는다(스레드는 이미 하나뿐이다). }
  GMeasureLockLive: Boolean;

function MeasureBegin(APPI: Integer): TD2DCanvas;
begin
  if GMeasureLockLive then
  begin
    EnterCriticalSection(GMeasureLock);
  end;

  if GMeasureCanvas = nil then
  begin
    GMeasureCanvas := TD2DCanvas.Create;
  end;

  GMeasureCanvas.PPI := APPI;

  Result := GMeasureCanvas;
end;

procedure MeasureEnd;
begin
  if GMeasureLockLive then
  begin
    LeaveCriticalSection(GMeasureLock);
  end;
end;

function D2DMeasureTextWidth(AFont: TFont; const AText: string; AForceBold: Boolean): Integer;
begin
  // 주의: 배율을 명시한다 — 공용 캔버스는 MeasureBegin 이 마지막으로 준 PPI 를 들고 있어,
  //   안 주면 직전 호출자에 따라 폭이 달라졌다.
  // 주의: <b>글꼴 자신의 배율</b>을 쓴다. 컨트롤의 Font 는 VCL 이 배율 변경마다 PixelsPerInch 를 컨트롤과
  //   같이 옮기므로 이것이 곧 그 컨트롤의 배율이고, 새로 만든 TFont 는 주 모니터 배율로 시작한다.
  var LPPI := USER_DEFAULT_SCREEN_DPI;
  if Assigned(AFont) and (AFont.PixelsPerInch > 0) then
  begin
    LPPI := AFont.PixelsPerInch;
  end;

  Result := D2DMeasureTextWidth(AFont, AText, LPPI, AForceBold);
end;

function D2DMeasureTextWidth(AFont: TFont; const AText: string; APPI: Integer; AForceBold: Boolean): Integer;
begin
  if (AText = '') or (AFont = nil) then
  begin
    Exit(0);
  end;

  var LCanvas := MeasureBegin(APPI);
  try
    LCanvas.SetFont(AFont.Name, AFont.Size, AForceBold or (fsBold in AFont.Style));
    Result := LCanvas.TextWidth(AText);
  finally
    MeasureEnd;
  end;
end;
{$ENDREGION}

const
  { 주의: 96DPI·줌 100% 기준 논리값 — 쓸 때 ScaledPx 로 올린다. 키 캡은 <b>고정 폰트</b>라
    컨트롤 글꼴을 따라가지 않으므로, 배율을 여기서 직접 먹이지 않으면 본문 글자만
    커지고 캡은 그대로 남는다(메뉴의 Alt·F4 캡이 안 커졌다). }
  CKbdPadH_96     = 5;     { 키 캡 좌우 내부 패딩 }
  CKbdGap_96      = 3;     { 키 캡 사이 간격 }
  CKbdHeight_96   = 16;    { 키 캡 높이 }
  CKbdRadius_96   = 3;     { 둥근 모서리 반지름 }
  CKbdFontName    = 'Consolas'; { 키 캡 텍스트 고정폭 }
  CKbdFontSize    = 7.5;   { 키 캡 텍스트 크기(pt) — 배율은 KbdFontPt 가 먹인다 }

{$REGION '앱 공통 패턴(구 TD2DCanvasHelper)'}
procedure TD2DCanvas.DrawArrow(ACX, ACY: Integer; ADir: TArrowDir;
  AColor: TColor; ASize: Integer);
begin
  var LH := ASize div 2;
  case ADir of
    adDown:
      FillTriangle(
        Point(ACX - ASize, ACY - LH),
        Point(ACX + ASize, ACY - LH),
        Point(ACX, ACY + LH), AColor);

    adUp:
      FillTriangle(
        Point(ACX - ASize, ACY + LH),
        Point(ACX + ASize, ACY + LH),
        Point(ACX, ACY - LH), AColor);

    adRight:
      FillTriangle(
        Point(ACX - LH, ACY - ASize),
        Point(ACX - LH, ACY + ASize),
        Point(ACX + LH, ACY), AColor);

    adLeft:
      FillTriangle(
        Point(ACX + LH, ACY - ASize),
        Point(ACX + LH, ACY + ASize),
        Point(ACX - LH, ACY), AColor);
  end;
end;

procedure TD2DCanvas.DrawBadge(AX, AY: Integer; const AText: string;
  ABgColor: TColor; const AFont: string; ASize, AFontSize: Integer;
  AOutline: Boolean);
begin
  var LTextColor: TColor;
  if AOutline then
  begin
    DrawRoundRectOutline(Rect(AX, AY, AX + ASize, AY + ASize), ScaledPx(3), ABgColor, 1.0, STROKE_THIN);
    LTextColor := ABgColor;
  end
  else
  begin
    FillRoundRect(Rect(AX, AY, AX + ASize, AY + ASize), ScaledPx(3), ABgColor);
    LTextColor := $FFFFFF;
  end;

  SetFont(AFont, AFontSize, True);
  DrawTextRect(Rect(AX, AY, AX + ASize, AY + ASize), AText, taCenter, LTextColor, 1.0, 0);
end;

procedure TD2DCanvas.DrawColorDot(ACX, ACY, ARadius: Integer; AColor: TColor;
  ABorderColor: TColor);
begin
  if ABorderColor <> clNone then
    FillCircle(ACX, ACY, ARadius + 1, ABorderColor);

  FillCircle(ACX, ACY, ARadius, AColor);
end;

procedure TD2DCanvas.DrawSelectionBg(const ARect: TRect; ASelected, AHover: Boolean;
  AAccentColor, ABorderColor: TColor; ARadius: Integer; ASelAlpha: Single);
begin
  var LHoverAlpha: Single := 0;
  if AHover then
  begin
    LHoverAlpha := 1;
  end;

  DrawSelectionBg(ARect, ASelected, LHoverAlpha, AAccentColor, ABorderColor, ARadius, ASelAlpha);
end;

procedure TD2DCanvas.DrawSelectionBg(const ARect: TRect; ASelected: Boolean;
  AHoverAlpha: Single; AAccentColor, ABorderColor: TColor; ARadius: Integer; ASelAlpha: Single);
begin
  if ASelected then
  begin
    FillRoundRect(ARect, ARadius, AAccentColor, ASelAlpha);

    Exit;
  end;

  if AHoverAlpha > 0.001 then
  begin
    FillRoundRect(ARect, ARadius, ABorderColor, 0.3 * AHoverAlpha);
  end;
end;

procedure TD2DCanvas.DrawHighlightedText(const AText, AFilter: string; AX, AY: Integer; ANormalColor, AHighlightColor: TColor);
var
  LLower: string;
  LFilterLower: string;
  LPre: string;
  LMatch: string;
  LPost: string;
  LPos: Integer;
  LLen: Integer;
  LCurX: Integer;
begin
  if AFilter = '' then
  begin
    DrawText(AText, AX, AY, ANormalColor);
    Exit;
  end;

  LLower := AText.ToLower;
  LFilterLower := AFilter.ToLower;
  LPos := Pos(LFilterLower, LLower);

  if LPos = 0 then
  begin
    DrawText(AText, AX, AY, ANormalColor);
    Exit;
  end;

  LLen := Length(LFilterLower);
  LCurX := AX;

  { 매칭 전 }
  if LPos > 1 then
  begin
    LPre := Copy(AText, 1, LPos - 1);
    DrawText(LPre, LCurX, AY, ANormalColor);
    Inc(LCurX, TextWidth(LPre));
  end;

  { 매칭 부분 }
  LMatch := Copy(AText, LPos, LLen);
  DrawText(LMatch, LCurX, AY, AHighlightColor);
  Inc(LCurX, TextWidth(LMatch));

  { 매칭 후 }
  if LPos + LLen <= Length(AText) then
  begin
    LPost := Copy(AText, LPos + LLen);
    DrawText(LPost, LCurX, AY, ANormalColor);
  end;
end;

function TD2DCanvas.KbdFontPt: Single;
begin
  { 주의: 줌만 곱한다 — pt→px 는 GetTextFormat 이 PPI 로 하므로 여기서 또 하면 두 배가 된다.
    본문 글꼴은 VCL 이 Font.Height 를 키워 저절로 커지지만, 키 캡은 고정 pt 라
    아무도 키워 주지 않는다. }
  Result := CKbdFontSize * FZoom;
end;

function TD2DCanvas.KbdCapHeight: Integer;
begin
  Result := ScaledPx(CKbdHeight_96);
end;

function TD2DCanvas.KbdCapMetrics(AHeight: Integer; out AFontPt: Single;
  out APadH, AGap, ARadius: Integer): Integer;
begin
  { 기본 높이 — AHeight 가 0 이면 아래 비율이 1 이 되어 <b>기본 크기 그대로</b>다. }
  var LBase := ScaledPx(CKbdHeight_96);

  if LBase <= 0 then
  begin
    LBase := CKbdHeight_96;   { ScaledPx 가 0 을 낼 일은 없지만, 0 으로 나누는 자리를 남기지 않는다 }
  end;

  Result := AHeight;

  if Result <= 0 then
  begin
    Result := LBase;
  end;

  AFontPt := KbdFontPt * Result / LBase;
  APadH := MulDiv(ScaledPx(CKbdPadH_96), Result, LBase);
  AGap := MulDiv(ScaledPx(CKbdGap_96), Result, LBase);
  ARadius := MulDiv(ScaledPx(CKbdRadius_96), Result, LBase);
end;

function KbdCapKeys(const AShortcut: string): TArray<string>;
begin
  Result := nil;
  var Key := '';
  for var I := 1 to Length(AShortcut) do
  begin
    { a + joins two keys only where a key is before it and something after it: one that begins a key or ends the
      text is the key's own name ('Ctrl++', 'Num +') }
    if (AShortcut[I] = '+') and (Key <> '') and (I < Length(AShortcut)) then
    begin
      Result := Result + [Key];
      Key := '';
    end
    else
      Key := Key + AShortcut[I];
  end;
  if (Key <> '') or (AShortcut = '') then
    Result := Result + [Key];
end;

function TD2DCanvas.MeasureKbdCap(const AShortcut: string; AHeight: Integer = 0): Integer;
var
  LKeys: TArray<string>;
  LOrigFamily: string;
  LOrigSize: Single;
  LOrigBold: Boolean;
begin
  Result := 0;
  if AShortcut = '' then
  begin
    Exit;
  end;

  var LFontPt: Single;
  var LPadH: Integer;
  var LGap: Integer;
  var LRadius: Integer;

  KbdCapMetrics(AHeight, LFontPt, LPadH, LGap, LRadius);

  LOrigFamily := FontFamily;
  LOrigSize := FontSize;
  LOrigBold := FontBold;
  SetFont(CKbdFontName, LFontPt, False);

  LKeys := KbdCapKeys(AShortcut);
  for var I := 0 to High(LKeys) do
  begin
    if I > 0 then
      Inc(Result, LGap);
    Inc(Result, TextWidth(LKeys[I]) + LPadH * 2);
  end;

  SetFont(LOrigFamily, LOrigSize, LOrigBold);
end;

function TD2DCanvas.DrawKbdCap(AX, AY: Integer; const AShortcut: string;
  ATextColor, ABgColor, ABorderColor: TColor; AHeight: Integer = 0): Integer;
var
  LKeys: TArray<string>;
  LX: Integer;
  LW: Integer;
  LRect: TRect;
  LOrigFamily: string;
  LOrigSize: Single;
  LOrigBold: Boolean;
begin
  Result := 0;
  if AShortcut = '' then
  begin
    Exit;
  end;

  var LFontPt: Single;
  var LPadH: Integer;
  var LGap: Integer;
  var LRadius: Integer;

  var LCapH := KbdCapMetrics(AHeight, LFontPt, LPadH, LGap, LRadius);

  LOrigFamily := FontFamily;
  LOrigSize := FontSize;
  LOrigBold := FontBold;
  SetFont(CKbdFontName, LFontPt, False);

  LKeys := KbdCapKeys(AShortcut);
  LX := AX;

  for var I := 0 to High(LKeys) do
  begin
    if I > 0 then
      Inc(LX, LGap);
    LW := TextWidth(LKeys[I]) + LPadH * 2;
    LRect := Rect(LX, AY, LX + LW, AY + LCapH);

    { 드롭 섀도우 — 캡 아래 2 라인 (점차 흐려짐) — mkdocs Material 입체감 }
    DrawHLine(LRect.Left + ScaledPx(2), LRect.Right - ScaledPx(2), LRect.Bottom, ABorderColor, 0.45, 1.0);
    DrawHLine(LRect.Left + ScaledPx(3), LRect.Right - ScaledPx(3), LRect.Bottom + 1, ABorderColor, 0.18, 1.0);

    { 캡 본체 + 외곽선 }
    FillRoundRect(LRect, LRadius, ABgColor, 1.0);
    DrawRoundRectOutline(LRect, LRadius, ABorderColor, 0.7);

    { 내부 하단 진한 라인 — bottom border 두꺼움 효과 }
    DrawHLine(LRect.Left + ScaledPx(2), LRect.Right - ScaledPx(2), LRect.Bottom - ScaledPx(2), ABorderColor, 0.55, 1.0);

    { 키 텍스트 — 첫 글자 bold (특수키 Ctrl/Alt/Shift/Win 식별 강조).
      Consolas 는 고정폭이라 bold/normal advance 가 동일 → 캡 너비/정렬 불변. }
    var LKey := LKeys[I];
    if LKey <> '' then
    begin
      var LFirst := Copy(LKey, 1, 1);
      var LRest := Copy(LKey, 2, MaxInt);
      SetFont(CKbdFontName, LFontPt, True);
      var LFirstW := TextWidth(LFirst);
      var LRestW := 0;
      if LRest <> '' then
      begin
        SetFont(CKbdFontName, LFontPt, False);
        LRestW := TextWidth(LRest);
      end;
      var LTextH := TextHeight('A');
      var LTx := LRect.Left + (LW - (LFirstW + LRestW)) div 2;
      var LTy := LRect.Top + (LCapH - LTextH) div 2;
      SetFont(CKbdFontName, LFontPt, True);
      DrawText(LFirst, LTx, LTy, ATextColor);
      if LRest <> '' then
      begin
        SetFont(CKbdFontName, LFontPt, False);
        DrawText(LRest, LTx + LFirstW, LTy, ATextColor);
      end;
    end;

    Inc(LX, LW);
  end;

  SetFont(LOrigFamily, LOrigSize, LOrigBold);
  Result := LX - AX;
end;
{$ENDREGION}

{$REGION 'TD2DTextLayout'}
constructor TD2DTextLayout.Create(const AText, AFamily: string; ASizePt: Single;
  AWeight: Integer; AItalic: Boolean; const ALocale: string);
begin
  inherited Create;
  FText := AText;
  FFamily := AFamily;
  FSizePt := ASizePt;
  FBold := AWeight >= 600;
  FItalic := AItalic;

  TD2DCanvas.EnsureFactories;
  if TD2DCanvas.GDWriteFactory = nil then
  begin
    Exit;
  end;

  var LFace := ChooseFace(AFamily, AWeight, AItalic);
  var LFormat: IDWriteTextFormat := nil;
  TD2DCanvas.GDWriteFactory.CreateTextFormat(PWideChar(LFace.Family), nil,
    LFace.Weight, LFace.Style, LFace.Stretch,
    ASizePt * 96 / 72, PWideChar(ALocale), LFormat);
  if LFormat = nil then
  begin
    TLog.Instance.Warn(SRes(@SDirect2DTextLayoutCreateFormatFailedFormat, [AFamily, ASizePt]), 'D2D');

    Exit;
  end;

  { 폭·높이 무제한 + 랩 없음으로 시작 — 줄바꿈이 필요한 자리가 SetMaxSize/SetWordWrap 을 명시한다. }
  if not Succeeded(TD2DCanvas.GDWriteFactory.CreateTextLayout(PWideChar(FText),
    Length(FText), LFormat, NOWRAP_WIDTH, NOWRAP_WIDTH, FLayout)) then
  begin
    FLayout := nil;
    TLog.Instance.Warn(SRes(@SDirect2DTextLayoutCreateLayoutFailed), 'D2D');

    Exit;
  end;

  FLayout.SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
end;

procedure TD2DTextLayout.DrawTo(ACanvas: TD2DCanvas; AX, AY: Single; const AColor: TColorArgb);
begin
  if (FLayout = nil) or (ACanvas = nil) or (ACanvas.FTarget = nil) then
  begin
    Exit;
  end;

  var LBrush := ACanvas.GetBrushArgb(AColor);
  if LBrush = nil then
  begin
    Exit;
  end;

  { 런 색은 브러시가 렌더타깃 소유라 그리기 시점에만 적용할 수 있다. }
  for var I := 0 to High(FColorRuns) do
  begin
    var LRunBrush := ACanvas.GetBrushArgb(FColorRuns[I].Color);
    if LRunBrush <> nil then
    begin
      FLayout.SetDrawingEffect(LRunBrush, Range(FColorRuns[I].Start, FColorRuns[I].Length));
    end;
  end;

  ACanvas.Drawn^.DrawTextLayout(Winapi.D2D1.D2D1PointF(AX, AY), FLayout, LBrush,
    D2D_DRAW_TEXT_COLOR_FONT);
end;

procedure TD2DTextLayout.DrawTo(ACanvas: TCanvasBase; AX, AY: Single;
  const AColor: TColorArgb);
begin
  if (FLayout = nil) or (ACanvas = nil) then
  begin
    Exit;
  end;

  { D2D 면 네이티브 경로 — 런 서식까지 그대로 나간다. }
  if ACanvas is TD2DCanvas then
  begin
    DrawTo(TD2DCanvas(ACanvas), AX, AY, AColor);
    Exit;
  end;

  { 주의: 줄 시작 좌표를 <b>레이아웃에게 묻는다</b>. 정렬을 여기서 다시 계산하면 DirectWrite 가
    실제로 앉힌 자리와 어긋나 화면과 문서가 갈린다 — 특히 가운데·오른쪽 정렬에서. }
  ACanvas.SetFont(FFamily, FSizePt, FBold, FItalic);

  for var LLine in LineMetrics do
  begin
    var LLen := LLine.TextLength - LLine.NewlineLength;
    if LLen <= 0 then
    begin
      Continue;
    end;

    var LPos: TPointF;
    HitTestPosition(LLine.TextStart, False, LPos);

    { AY 는 <b>상단</b> 기준이다(계약). HitTestPosition 이 주는 y 도 줄 상단이므로
      베이스라인을 더하지 않는다 — 더하면 한 줄씩 아래로 밀린다. }
    ACanvas.DrawText(Copy(FText, LLine.TextStart + 1, LLen), AX + LPos.X, AY + LPos.Y, AColor);
  end;
end;

function TD2DTextLayout.GetIsValid: Boolean;
begin
  Result := Assigned(FLayout);
end;

function TD2DTextLayout.HitTestPoint(AX, AY: Single; out AInside, ATrailing: Boolean): Integer;
begin
  Result := -1;
  AInside := False;
  ATrailing := False;
  if FLayout = nil then
  begin
    Exit;
  end;

  var LTrailing: BOOL;
  var LInside: BOOL;
  var LHM: TDwriteHitTestMetrics;
  if Succeeded(FLayout.HitTestPoint(AX, AY, LTrailing, LInside, LHM)) then
  begin
    Result := Integer(LHM.textPosition);
    AInside := LInside;
    ATrailing := LTrailing;
  end;
end;

function TD2DTextLayout.HitTestPosition(AIndex: Integer; ATrailing: Boolean;
  out APos: TPointF): Single;
begin
  Result := 0;
  APos := TPointF.Zero;
  if FLayout = nil then
  begin
    Exit;
  end;

  var LX: Single;
  var LY: Single;
  var LHM: TDwriteHitTestMetrics;
  if Succeeded(FLayout.HitTestTextPosition(Cardinal(AIndex), ATrailing, LX, LY, LHM)) then
  begin
    APos := TPointF.Create(LX, LY);
    Result := LHM.height;
  end;
end;

function TD2DTextLayout.LineMetrics: TArray<TTextLineMetrics>;
begin
  Result := nil;
  if FLayout = nil then
  begin
    Exit;
  end;

  var LCount: Cardinal := 0;
  FLayout.GetLineMetrics(nil, 0, LCount);
  if LCount = 0 then
  begin
    Exit;
  end;

  var LRaw: TArray<TDwriteLineMetrics>;
  SetLength(LRaw, LCount);
  if not Succeeded(FLayout.GetLineMetrics(@LRaw[0], LCount, LCount)) then
  begin
    Exit;
  end;

  SetLength(Result, LCount);
  var LTop: Single := 0;
  var LStart := 0;
  for var I := 0 to Integer(LCount) - 1 do
  begin
    Result[I].TextStart := LStart;
    Result[I].TextLength := Integer(LRaw[I].length);
    Result[I].NewlineLength := Integer(LRaw[I].newlineLength);
    Result[I].Top := LTop;
    Result[I].Height := LRaw[I].height;
    Result[I].Baseline := LRaw[I].baseline;
    LTop := LTop + LRaw[I].height;
    LStart := LStart + Integer(LRaw[I].length);
  end;
end;

function TD2DTextLayout.Range(AStart, ALength: Integer): TDwriteTextRange;
begin
  Result.startPosition := Cardinal(AStart);
  Result.length := Cardinal(ALength);
end;

function TD2DTextLayout.RangeRects(AStart, ALength: Integer): TArray<TRectF>;
begin
  Result := nil;
  if FLayout = nil then
  begin
    Exit;
  end;

  var LCount: Cardinal := 0;
  var LDummy: TDwriteHitTestMetrics;
  FLayout.HitTestTextRange(Cardinal(AStart), Cardinal(ALength), 0, 0, LDummy, 0, LCount);
  if LCount = 0 then
  begin
    Exit;
  end;

  var LRaw: TArray<TDwriteHitTestMetrics>;
  SetLength(LRaw, LCount);
  if not Succeeded(FLayout.HitTestTextRange(Cardinal(AStart), Cardinal(ALength), 0, 0,
    LRaw[0], LCount, LCount)) then
  begin
    Exit;
  end;

  SetLength(Result, LCount);
  for var I := 0 to Integer(LCount) - 1 do
  begin
    Result[I] := TRectF.Create(LRaw[I].left, LRaw[I].top,
      LRaw[I].left + LRaw[I].width, LRaw[I].top + LRaw[I].height);
  end;
end;

procedure TD2DTextLayout.SetAlignment(AAlign: TLayoutAlign);
begin
  if FLayout = nil then
  begin
    Exit;
  end;

  case AAlign of
    tlaLeading:
    begin
      FLayout.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_LEADING);
    end;

    tlaCenter:
    begin
      FLayout.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_CENTER);
    end;

    tlaTrailing:
    begin
      FLayout.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_TRAILING);
    end;

    tlaJustify:
    begin
      FLayout.SetTextAlignment(DWRITE_TEXT_ALIGNMENT_JUSTIFIED);
    end;
  end;
end;

procedure TD2DTextLayout.SetCharacterSpacing(ALeading, ATrailing: Single);
begin
  if FLayout = nil then
  begin
    Exit;
  end;

  { 자간은 DWrite 1.1(IDWriteTextLayout1) — Win8+ 상시 지원이라 실패는 조용히 무시. }
  var LLayout1: IDWriteTextLayout1;
  if Supports(FLayout, IDWriteTextLayout1, LLayout1) then
  begin
    LLayout1.SetCharacterSpacing(ALeading, ATrailing, 0, Range(0, Length(FText)));
  end;
end;

procedure TD2DTextLayout.SetLineSpacing(AHeight, ABaseline: Single);
begin
  if FLayout = nil then
  begin
    Exit;
  end;

  if (AHeight = 0) and (ABaseline = 0) then
  begin
    FLayout.SetLineSpacing(DWRITE_LINE_SPACING_METHOD_DEFAULT, 0, 0);
  end
  else
  begin
    FLayout.SetLineSpacing(DWRITE_LINE_SPACING_METHOD_UNIFORM, AHeight, ABaseline);
  end;
end;

procedure TD2DTextLayout.SetMaxSize(AWidth, AHeight: Single);
begin
  if FLayout = nil then
  begin
    Exit;
  end;

  FLayout.SetMaxWidth(AWidth);
  FLayout.SetMaxHeight(AHeight);
end;

procedure TD2DTextLayout.SetParaAlignment(AAlign: TParaAlign);
begin
  if FLayout = nil then
  begin
    Exit;
  end;

  case AAlign of
    tpaNear:
    begin
      FLayout.SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_NEAR);
    end;

    tpaCenter:
    begin
      FLayout.SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_CENTER);
    end;

    tpaFar:
    begin
      FLayout.SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_FAR);
    end;
  end;
end;

procedure TD2DTextLayout.SetRTL(AValue: Boolean);
begin
  if FLayout = nil then
  begin
    Exit;
  end;

  if AValue then
  begin
    FLayout.SetReadingDirection(DWRITE_READING_DIRECTION(1));
  end
  else
  begin
    FLayout.SetReadingDirection(DWRITE_READING_DIRECTION(0));
  end;
end;

procedure TD2DTextLayout.SetRunColor(AStart, ALength: Integer; const AColor: TColorArgb);
begin
  var LRun: TColorRun;
  LRun.Start := AStart;
  LRun.Length := ALength;
  LRun.Color := AColor;
  FColorRuns := FColorRuns + [LRun];
end;

procedure TD2DTextLayout.SetRunFont(AStart, ALength: Integer; const AFamily: string;
  ASizePt: Single; AWeight: Integer; AItalic: Boolean);
begin
  if FLayout = nil then
  begin
    Exit;
  end;

  var LRange := Range(AStart, ALength);
  var LFace := ChooseFace(if AFamily <> '' then AFamily else FFamily, AWeight, AItalic);
  if AFamily <> '' then
  begin
    FLayout.SetFontFamilyName(PWideChar(LFace.Family), LRange);
    FLayout.SetFontStretch(LFace.Stretch, LRange);
  end;

  if ASizePt > 0 then
  begin
    FLayout.SetFontSize(ASizePt * 96 / 72, LRange);
  end;

  FLayout.SetFontWeight(LFace.Weight, LRange);
  FLayout.SetFontStyle(LFace.Style, LRange);
end;

procedure TD2DTextLayout.SetRunStrikeout(AStart, ALength: Integer; AValue: Boolean);
begin
  if FLayout = nil then
  begin
    Exit;
  end;

  FLayout.SetStrikethrough(AValue, Range(AStart, ALength));
end;

procedure TD2DTextLayout.SetRunUnderline(AStart, ALength: Integer; AValue: Boolean);
begin
  if FLayout = nil then
  begin
    Exit;
  end;

  FLayout.SetUnderline(AValue, Range(AStart, ALength));
end;

procedure TD2DTextLayout.SetWordWrap(AWrap: Boolean);
begin
  if FLayout = nil then
  begin
    Exit;
  end;

  if AWrap then
  begin
    FLayout.SetWordWrapping(DWRITE_WORD_WRAPPING_WRAP);
  end
  else
  begin
    FLayout.SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
  end;
end;

function TD2DTextLayout.Size: TSizeF;
begin
  Result := TSizeF.Create(0, 0);
  if FLayout = nil then
  begin
    Exit;
  end;

  var LM: TDwriteTextMetrics;
  if Succeeded(FLayout.GetMetrics(LM)) then
  begin
    Result := TSizeF.Create(LM.width, LM.height);
  end;
end;
{$ENDREGION}


{ ---- SCD2DBitmap ---- }


{ 파일 기반 IStream 생성 (PNG 내보내기용). WIC 의 InitializeFromFilename 은 파일이 없을 때
  생성하지 못하는 경우가 있어 이쪽을 쓴다. }
function SHCreateStreamOnFileEx(pszFile: PWideChar; grfMode: DWORD; dwAttributes: DWORD;
  fCreate: BOOL; pstmTemplate: IStream; out ppstm: IStream): HRESULT; stdcall;
  external 'shlwapi.dll' name 'SHCreateStreamOnFileEx';

{$REGION 'TD2DBitmapCanvas'}
constructor TD2DBitmapCanvas.Create(AWidth, AHeight: Integer; ADpi: Single);
begin
  if (AWidth < 1) or (AHeight < 1) then
  begin
    raise ED2DBitmapError.Create(SRes(@SBitmapCanvasSizeInvalid, [AWidth, AHeight]));
  end;

  inherited Create;

  FBitmapWidth := AWidth;
  FBitmapHeight := AHeight;
  FDpi := ADpi;
  if FDpi <= 0 then
  begin
    FDpi := 96;
  end;

  var LWic := WicFactory;
  if LWic = nil then
  begin
    raise ED2DBitmapError.Create(SRes(@SWicFactoryCreateFailed));
  end;

  if not Succeeded(LWic.CreateBitmap(AWidth, AHeight, @GUID_WICPixelFormat32bppPBGRA,
    WICBitmapCacheOnLoad, FWicBitmap)) then
  begin
    raise ED2DBitmapError.Create(SRes(@SWicBitmapCreateFailed, [AWidth, AHeight]));
  end;

  { 부모 생성자도 CreateTargetResources 를 부르지만, 그때는 FWicBitmap 이 아직 nil 이라
    우리 재정의가 그냥 빠져나간다. 비트맵이 준비된 지금 다시 만든다. }
  RecreateRenderTarget;
end;

class function TD2DBitmapCanvas.WicFactory: IWICImagingFactory;
begin
  // 팩토리는 프로세스에 하나(TWic)만 둔다. 스레드의 COM 도 TWic 이 챙긴다.
  Result := TWic.Factory;
end;

procedure TD2DBitmapCanvas.CreateTargetResources;
begin
  if FWicBitmap = nil then
  begin
    Exit;
  end;

  var LProps := D2D1RenderTargetProperties(D2D1_RENDER_TARGET_TYPE_DEFAULT,
    D2D1PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
    FDpi, FDpi, D2D1_RENDER_TARGET_USAGE_NONE, D2D1_FEATURE_LEVEL_DEFAULT);

  var LTarget: ID2D1RenderTarget := nil;
  if not Succeeded(D2DFactory.CreateWicBitmapRenderTarget(FWicBitmap, LProps, LTarget)) then
  begin
    TLog.Instance.Error(SRes(@SD2DBitmapCreateWicRenderTargetFailed), 'D2D');
    Exit;
  end;

  AttachTarget(LTarget);
end;

function TD2DBitmapCanvas.BeginDraw: Boolean;
begin
  { DC 캔버스와 달리 표면을 스스로 소유하므로 BindDC 단계가 없다 — 타깃을 지연 생성하고
    바인딩 표시를 직접 세운 뒤 부모의 프레임 시작 로직을 그대로 탄다. }
  if CurrentTarget = nil then
  begin
    RecreateRenderTarget;
  end;

  Bound := CurrentTarget <> nil;
  Result := inherited BeginDraw;
end;

function TD2DBitmapCanvas.SnapshotPixel(AX, AY: Integer): Cardinal;
begin
  Result := 0;
  if (FWicBitmap = nil) or (AX < 0) or (AY < 0)
    or (AX >= FBitmapWidth) or (AY >= FBitmapHeight) then
  begin
    Exit;
  end;

  var LRect: WICRect;
  LRect.X := AX;
  LRect.Y := AY;
  LRect.Width := 1;
  LRect.Height := 1;

  var LPixel: Cardinal := 0;
  if Succeeded(FWicBitmap.CopyPixels(@LRect, SizeOf(Cardinal), SizeOf(Cardinal), @LPixel)) then
  begin
    { 32bppPBGRA DWORD = AARRGGBB (little-endian) — TColorArgb 와 같은 표현이다. }
    Result := LPixel;
  end;
end;

function TD2DBitmapCanvas.CopyPixelsTo(ADest: PByte; AStride: Integer): Boolean;
begin
  Result := False;
  if (FWicBitmap = nil) or (ADest = nil) or (AStride < FBitmapWidth * 4) then
  begin
    Exit;
  end;

  var LRect: WICRect;
  LRect.X := 0;
  LRect.Y := 0;
  LRect.Width := FBitmapWidth;
  LRect.Height := FBitmapHeight;

  Result := Succeeded(FWicBitmap.CopyPixels(@LRect, AStride,
    AStride * FBitmapHeight, ADest));
end;

procedure TD2DBitmapCanvas.BlitToDC(ADC: HDC);
begin
  BlitToDC(ADC, 0, 0);
end;

procedure TD2DBitmapCanvas.BlitToDC(ADC: HDC; AX, AY: Integer);
begin
  if (FWicBitmap = nil) or (ADC = 0) then
  begin
    Exit;
  end;

  var LStride := FBitmapWidth * 4;
  var LBuf: TBytes;
  SetLength(LBuf, LStride * FBitmapHeight);

  var LRect: WICRect;
  LRect.X := 0;
  LRect.Y := 0;
  LRect.Width := FBitmapWidth;
  LRect.Height := FBitmapHeight;
  if not Succeeded(FWicBitmap.CopyPixels(@LRect, LStride, Length(LBuf), @LBuf[0])) then
  begin
    Exit;
  end;

  { 32bppPBGRA → 32bpp BI_RGB(BGRA 바이트순) top-down DIB. GDI DC 는 알파를 무시하므로
    불투명 표면이면 그대로 blit 해도 색이 맞는다. }
  var LBmi: TBitmapInfo;
  FillChar(LBmi, SizeOf(LBmi), 0);
  LBmi.bmiHeader.biSize := SizeOf(TBitmapInfoHeader);
  LBmi.bmiHeader.biWidth := FBitmapWidth;
  LBmi.bmiHeader.biHeight := -FBitmapHeight;   // 음수 = top-down
  LBmi.bmiHeader.biPlanes := 1;
  LBmi.bmiHeader.biBitCount := 32;
  LBmi.bmiHeader.biCompression := BI_RGB;

  SetDIBitsToDevice(ADC, AX, AY, FBitmapWidth, FBitmapHeight, 0, 0, 0, FBitmapHeight,
    @LBuf[0], LBmi, DIB_RGB_COLORS);
end;

procedure TD2DBitmapCanvas.EncodePngTo(const AStream: IStream);
begin
  var LWic := WicFactory;
  if (LWic = nil) or (FWicBitmap = nil) then
  begin
    raise ED2DBitmapError.Create(SRes(@SPngSaveFailedNoWicBitmap));
  end;

  var LEncoder: IWICBitmapEncoder := nil;
  if not Succeeded(LWic.CreateEncoder(GUID_ContainerFormatPng, GUID_NULL, LEncoder))
    or not Succeeded(LEncoder.Initialize(AStream, WICBitmapEncoderNoCache)) then
  begin
    raise ED2DBitmapError.Create(SRes(@SPngEncoderCreateFailed));
  end;

  var LFrame: IWICBitmapFrameEncode := nil;
  var LProps: IPropertyBag2 := nil;
  if not Succeeded(LEncoder.CreateNewFrame(LFrame, LProps))
    or not Succeeded(LFrame.Initialize(LProps)) then
  begin
    raise ED2DBitmapError.Create(SRes(@SPngFrameCreateFailed));
  end;

  LFrame.SetSize(FBitmapWidth, FBitmapHeight);
  var LFormat := GUID_WICPixelFormat32bppBGRA;
  LFrame.SetPixelFormat(LFormat);

  if not Succeeded(LFrame.WriteSource(FWicBitmap, nil))
    or not Succeeded(LFrame.Commit)
    or not Succeeded(LEncoder.Commit) then
  begin
    raise ED2DBitmapError.Create(SRes(@SPngEncodeFailed, [FBitmapWidth, FBitmapHeight]));
  end;
end;

procedure TD2DBitmapCanvas.SaveToPngStream(AStream: TStream);
begin
  if AStream = nil then
  begin
    raise ED2DBitmapError.Create(SRes(@SPngStreamNil));
  end;

  { soReference — 어댑터가 스트림 수명을 갖지 않는다(호출자 소유). }
  EncodePngTo(TStreamAdapter.Create(AStream, soReference));
end;

function TD2DBitmapCanvas.ToPngBytes: TBytes;
begin
  var LStream := TMemoryStream.Create;
  try
    SaveToPngStream(LStream);

    SetLength(Result, LStream.Size);
    if LStream.Size > 0 then
    begin
      Move(LStream.Memory^, Result[0], LStream.Size);
    end;
  finally
    LStream.Free;
  end;
end;

procedure TD2DBitmapCanvas.SaveToPng(const APath: string);
const
  STGM_READWRITE = $00000002;
  STGM_CREATE = $00001000;
  STGM_SHARE_EXCLUSIVE = $00000010;
begin
  { 원자적 저장 — 임시 파일에 인코딩한 뒤 원본을 교체한다. 대상 경로를 직접 열면
    인코딩 도중 실패 시 기존 PNG 가 잘린 채 남는다. }
  var LTempPath := APath + '.tmp';
  var LStream: IStream := nil;
  if not Succeeded(SHCreateStreamOnFileEx(PWideChar(LTempPath),
    STGM_READWRITE or STGM_CREATE or STGM_SHARE_EXCLUSIVE, FILE_ATTRIBUTE_NORMAL,
    True, nil, LStream)) then
  begin
    raise ED2DBitmapError.Create(SRes(@SPngStreamCreateFailed, [LTempPath]));
  end;

  try
    EncodePngTo(LStream);
  except
    LStream := nil;                 // 핸들을 놓은 뒤 임시 파일 정리
    TFile.Delete(LTempPath);
    raise;
  end;

  { 인코딩 성공 후에만 교체 — 스트림을 먼저 놓아 파일 핸들을 푼다. }
  LStream := nil;

  if not MoveFileEx(PWideChar(LTempPath), PWideChar(APath), MOVEFILE_REPLACE_EXISTING) then
  begin
    TFile.Delete(LTempPath);
    raise ED2DBitmapError.Create(SRes(@SPngSaveFailedReplaceStep, [APath]));
  end;
end;
{$ENDREGION}


{ ---- SCD2DHwnd ---- }


{$REGION 'TD2DHwndCanvas'}
constructor TD2DHwndCanvas.Create(AWnd: HWND);
begin
  inherited Create;

  FWnd := AWnd;

  { 부모 생성자도 CreateTargetResources 를 부르지만 그때는 FWnd 가 0 이라 그냥 빠져나간다.
    창이 정해진 지금 다시 만든다. }
  RecreateRenderTarget;
end;

function TD2DHwndCanvas.ClientPixelSize: TD2D1SizeU;
begin
  var LRect: TRect;
  if (FWnd = 0) or not GetClientRect(FWnd, LRect) then
  begin
    LRect := TRect.Empty;
  end;

  if LRect.Width < 1 then
  begin
    LRect.Width := 1;
  end;

  if LRect.Height < 1 then
  begin
    LRect.Height := 1;
  end;

  Result := D2D1SizeU(LRect.Width, LRect.Height);
end;

procedure TD2DHwndCanvas.CreateTargetResources;
begin
  FHwndTarget := nil;
  if (FWnd = 0) or not IsWindow(FWnd) then
  begin
    Exit;
  end;

  { 주의: DPI 96 — 좌표는 DC 캔버스와 같이 디바이스 픽셀이다(배율은 컨트롤이 Sc() 로 이미 입혔다). }
  var LProps := D2D1RenderTargetProperties(D2D1_RENDER_TARGET_TYPE_DEFAULT,
    D2D1PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED), 96, 96);

  var LHwndProps: TD2D1HwndRenderTargetProperties;
  LHwndProps.hwnd := FWnd;
  FPixelSize := ClientPixelSize;
  LHwndProps.pixelSize := FPixelSize;
  { 주의: IMMEDIATELY — 기본값(NONE)은 EndDraw 가 수직 동기를 기다려 12ms 씩 UI 스레드를 멈춘다. }
  LHwndProps.presentOptions := D2D1_PRESENT_OPTIONS_IMMEDIATELY;

  if not Succeeded(D2DFactory.CreateHwndRenderTarget(LProps, LHwndProps, FHwndTarget)) then
  begin
    FHwndTarget := nil;
    TLog.Instance.Error(SRes(@SD2DHwndCreateRenderTargetFailed), 'D2D');
    Exit;
  end;

  AttachTarget(FHwndTarget);
end;

function TD2DHwndCanvas.BeginDraw: Boolean;
begin
  if CurrentTarget = nil then
  begin
    RecreateRenderTarget;
  end;

  if FHwndTarget <> nil then
  begin
    var LSize := ClientPixelSize;
    if (FPixelSize.width <> LSize.width) or (FPixelSize.height <> LSize.height) then
    begin
      FPixelSize := LSize;

      { 주의: 크기 변경이 실패하면 타깃을 새로 만든다. 실패를 버리면 타깃이 옛 크기로 남아, 창을 키운 만큼이
        그려지지 않거나 늘어나 보인다. }
      if Failed(FHwndTarget.Resize(FPixelSize)) then
      begin
        RecreateRenderTarget;
      end;
    end;
  end;

  Bound := CurrentTarget <> nil;
  Result := inherited BeginDraw;
end;

function TD2DHwndCanvas.BeginDraw(ADC: HDC; const ARect: TRect): Boolean;
begin
  if (ADC <> 0) and (WindowFromDC(ADC) <> FWnd) then
  begin
    TLog.Instance.Warn(SRes(@SD2DHwndForeignDcIgnored), 'D2D');
    Exit(False);
  end;

  Result := BeginDraw;
end;
{$ENDREGION}


var
  Direct2DResStrings: array[0..54] of TResStringItem;

initialization
  SvgTextOutline := OutlineSvgText;
  Direct2DResStrings[0].Res := @SBitmapCanvasSizeInvalid; Direct2DResStrings[0].Name := 'SBitmapCanvasSizeInvalid';
  Direct2DResStrings[1].Res := @SWicFactoryCreateFailed; Direct2DResStrings[1].Name := 'SWicFactoryCreateFailed';
  Direct2DResStrings[2].Res := @SWicBitmapCreateFailed; Direct2DResStrings[2].Name := 'SWicBitmapCreateFailed';
  Direct2DResStrings[3].Res := @SPngSaveFailedNoWicBitmap; Direct2DResStrings[3].Name := 'SPngSaveFailedNoWicBitmap';
  Direct2DResStrings[4].Res := @SPngStreamCreateFailed; Direct2DResStrings[4].Name := 'SPngStreamCreateFailed';
  Direct2DResStrings[5].Res := @SPngEncoderCreateFailed; Direct2DResStrings[5].Name := 'SPngEncoderCreateFailed';
  Direct2DResStrings[6].Res := @SPngFrameCreateFailed; Direct2DResStrings[6].Name := 'SPngFrameCreateFailed';
  Direct2DResStrings[7].Res := @SPngWriteFailed; Direct2DResStrings[7].Name := 'SPngWriteFailed';
  Direct2DResStrings[8].Res := @SPngSaveFailedReplaceStep; Direct2DResStrings[8].Name := 'SPngSaveFailedReplaceStep';
  Direct2DResStrings[9].Res := @SPngEncodeFailed; Direct2DResStrings[9].Name := 'SPngEncodeFailed';
  Direct2DResStrings[10].Res := @SPngStreamNil; Direct2DResStrings[10].Name := 'SPngStreamNil';
  Direct2DResStrings[11].Res := @SD2DBitmapCreateWicRenderTargetFailed; Direct2DResStrings[11].Name := 'SD2DBitmapCreateWicRenderTargetFailed';
  Direct2DResStrings[12].Res := @SD2DHwndCreateRenderTargetFailed; Direct2DResStrings[12].Name := 'SD2DHwndCreateRenderTargetFailed';
  Direct2DResStrings[13].Res := @SD2DHwndForeignDcIgnored; Direct2DResStrings[13].Name := 'SD2DHwndForeignDcIgnored';
  Direct2DResStrings[14].Res := @SDirect2DEndDrawFailedFormat; Direct2DResStrings[14].Name := 'SDirect2DEndDrawFailedFormat';
  Direct2DResStrings[15].Res := @SDirect2DBeginOffscreenNested; Direct2DResStrings[15].Name := 'SDirect2DBeginOffscreenNested';
  Direct2DResStrings[16].Res := @SDirect2DCreateCompatibleRenderTargetFailed; Direct2DResStrings[16].Name := 'SDirect2DCreateCompatibleRenderTargetFailed';
  Direct2DResStrings[17].Res := @SDirect2DEndOffscreenEndDrawFailedFormat; Direct2DResStrings[17].Name := 'SDirect2DEndOffscreenEndDrawFailedFormat';
  Direct2DResStrings[18].Res := @SDirect2DEndOffscreenFailedFormat; Direct2DResStrings[18].Name := 'SDirect2DEndOffscreenFailedFormat';
  Direct2DResStrings[19].Res := @SDirect2DBitmapToBufferQIFailed; Direct2DResStrings[19].Name := 'SDirect2DBitmapToBufferQIFailed';
  Direct2DResStrings[20].Res := @SDirect2DBitmapToBufferCreateBitmapFailed; Direct2DResStrings[20].Name := 'SDirect2DBitmapToBufferCreateBitmapFailed';
  Direct2DResStrings[21].Res := @SDirect2DBitmapToBufferCopyFailed; Direct2DResStrings[21].Name := 'SDirect2DBitmapToBufferCopyFailed';
  Direct2DResStrings[22].Res := @SDirect2DBitmapToBufferMapFailed; Direct2DResStrings[22].Name := 'SDirect2DBitmapToBufferMapFailed';
  Direct2DResStrings[23].Res := @SDirect2DCreateStrokeStyleFailed; Direct2DResStrings[23].Name := 'SDirect2DCreateStrokeStyleFailed';
  Direct2DResStrings[24].Res := @SDirect2DBindDCOffscreenOpenIgnored; Direct2DResStrings[24].Name := 'SDirect2DBindDCOffscreenOpenIgnored';
  Direct2DResStrings[25].Res := @SDirect2DBeginDrawOffscreenOpenIgnored; Direct2DResStrings[25].Name := 'SDirect2DBeginDrawOffscreenOpenIgnored';
  Direct2DResStrings[26].Res := @SDirect2DEndDrawOffscreenOpenIgnored; Direct2DResStrings[26].Name := 'SDirect2DEndDrawOffscreenOpenIgnored';
  Direct2DResStrings[27].Res := @SDirect2DEndDrawUnreleasedTransformFormat; Direct2DResStrings[27].Name := 'SDirect2DEndDrawUnreleasedTransformFormat';
  Direct2DResStrings[28].Res := @SDirect2DMakeStopCollectionTooFewStops; Direct2DResStrings[28].Name := 'SDirect2DMakeStopCollectionTooFewStops';
  Direct2DResStrings[29].Res := @SDirect2DCreateGradientStopCollectionFailed; Direct2DResStrings[29].Name := 'SDirect2DCreateGradientStopCollectionFailed';
  Direct2DResStrings[30].Res := @SDirect2DCreateLinearGradientBrushFailed; Direct2DResStrings[30].Name := 'SDirect2DCreateLinearGradientBrushFailed';
  Direct2DResStrings[31].Res := @SDirect2DCreateRadialGradientBrushFailed; Direct2DResStrings[31].Name := 'SDirect2DCreateRadialGradientBrushFailed';
  Direct2DResStrings[32].Res := @SDirect2DNoDWriteFactoryFontMetricsZero; Direct2DResStrings[32].Name := 'SDirect2DNoDWriteFactoryFontMetricsZero';
  Direct2DResStrings[33].Res := @SDirect2DSystemFontCollectionFailedFontMetricsZero; Direct2DResStrings[33].Name := 'SDirect2DSystemFontCollectionFailedFontMetricsZero';
  Direct2DResStrings[34].Res := @SDirect2DFontFamilyNotFoundFallbackFormat; Direct2DResStrings[34].Name := 'SDirect2DFontFamilyNotFoundFallbackFormat';
  Direct2DResStrings[35].Res := @SDirect2DFontFamilyLookupFailedFormat; Direct2DResStrings[35].Name := 'SDirect2DFontFamilyLookupFailedFormat';
  Direct2DResStrings[36].Res := @SDirect2DNoMatchingFontFormat; Direct2DResStrings[36].Name := 'SDirect2DNoMatchingFontFormat';
  Direct2DResStrings[37].Res := @SDirect2DCreateFontFaceFailedFormat; Direct2DResStrings[37].Name := 'SDirect2DCreateFontFaceFailedFormat';
  Direct2DResStrings[38].Res := @SDirect2DCreateTextFormatFailedForHitTest; Direct2DResStrings[38].Name := 'SDirect2DCreateTextFormatFailedForHitTest';
  Direct2DResStrings[39].Res := @SDirect2DCreateTextLayoutFailedFormat; Direct2DResStrings[39].Name := 'SDirect2DCreateTextLayoutFailedFormat';
  Direct2DResStrings[40].Res := @SDirect2DHitTestPointFailedFormat; Direct2DResStrings[40].Name := 'SDirect2DHitTestPointFailedFormat';
  Direct2DResStrings[41].Res := @SDirect2DHitTestTextPositionFailedFormat; Direct2DResStrings[41].Name := 'SDirect2DHitTestTextPositionFailedFormat';
  Direct2DResStrings[42].Res := @SDirect2DHitTestTextRangeProbeFailedFormat; Direct2DResStrings[42].Name := 'SDirect2DHitTestTextRangeProbeFailedFormat';
  Direct2DResStrings[43].Res := @SDirect2DHitTestTextRangeFailedFormat; Direct2DResStrings[43].Name := 'SDirect2DHitTestTextRangeFailedFormat';
  Direct2DResStrings[44].Res := @SDirect2DCreateRoundedRectGeometryFailedFallback; Direct2DResStrings[44].Name := 'SDirect2DCreateRoundedRectGeometryFailedFallback';
  Direct2DResStrings[45].Res := @SDirect2DCreateLayerFailedSkip; Direct2DResStrings[45].Name := 'SDirect2DCreateLayerFailedSkip';
  Direct2DResStrings[46].Res := @SDirect2DOpenImageFileFailedFormat; Direct2DResStrings[46].Name := 'SDirect2DOpenImageFileFailedFormat';
  Direct2DResStrings[47].Res := @SDirect2DStreamSeekFailedFormat; Direct2DResStrings[47].Name := 'SDirect2DStreamSeekFailedFormat';
  Direct2DResStrings[48].Res := @SDirect2DResourceNotFoundFormat; Direct2DResStrings[48].Name := 'SDirect2DResourceNotFoundFormat';
  Direct2DResStrings[49].Res := @SDirect2DFillRectBitmapCreateBrushFailed; Direct2DResStrings[49].Name := 'SDirect2DFillRectBitmapCreateBrushFailed';
  Direct2DResStrings[50].Res := @SDirect2DFillRectBitmapTiledCreateBrushFailed; Direct2DResStrings[50].Name := 'SDirect2DFillRectBitmapTiledCreateBrushFailed';
  Direct2DResStrings[51].Res := @SDirect2DBuildShadowBitmapEndDrawFailedFormat; Direct2DResStrings[51].Name := 'SDirect2DBuildShadowBitmapEndDrawFailedFormat';
  Direct2DResStrings[52].Res := @SDirect2DShadowBitmapBakeFailedFormat; Direct2DResStrings[52].Name := 'SDirect2DShadowBitmapBakeFailedFormat';
  Direct2DResStrings[53].Res := @SDirect2DTextLayoutCreateFormatFailedFormat; Direct2DResStrings[53].Name := 'SDirect2DTextLayoutCreateFormatFailedFormat';
  Direct2DResStrings[54].Res := @SDirect2DTextLayoutCreateLayoutFailed; Direct2DResStrings[54].Name := 'SDirect2DTextLayoutCreateLayoutFailed';
  RegisterLangStrings('Vcl.Direct2D', Direct2DResStrings);
  { Vcl.Direct2D }

  InitializeCriticalSection(GNamedFacesLock);
  InitializeCriticalSection(GMeasureLock);
  GMeasureLockLive := True;
  InitAcceleratorCues;


finalization
  { Vcl.Direct2D }
  SvgTextOutline := nil;

  FreeAndNil(GMeasureCanvas);
  GMeasureLockLive := False;
  DeleteCriticalSection(GMeasureLock);
  FreeAndNil(GNamedFaces);
  DeleteCriticalSection(GNamedFacesLock);

  { 팩토리는 여기서 한 번만 놓는다. 이 유닛을 uses 하는 유닛은 모두 이보다 먼저 종료되므로
    (종료는 초기화의 역순이다) 이 시점에 남은 캔버스는 없다. }
  { 주의: 자체 RTL 을 가진 DLL 이면 여기는 FreeLibrary 의 DllMain 안이다. 그래픽 드라이버는 마지막 참조가 놓일 때 자기 스레드가
    끝나기를 기다리는데, 그 스레드는 DllMain 이 돌아와야 끝난다 - 서로 기다려 멈춘다. 놓지 않고 잊는다(프로세스가 끝날 때
    Windows 가 거둔다). }
  if IsLibrary then
  begin
    Pointer(TD2DCanvas.GD2DFactory) := nil;
  end;

  TD2DCanvas.GDWriteFactory := nil;
  TD2DCanvas.GD2DFactory := nil;
  UnregisterLangStrings(Direct2DResStrings);

end.
