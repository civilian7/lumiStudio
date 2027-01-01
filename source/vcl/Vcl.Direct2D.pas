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
  // IStream — parameter type of CreateBitmapFromWicStream (needed because a private declaration is in the interface section)
  Winapi.Windows,
  Vcl.Graphics,
  Vcl.PixelBuffer,
  Vcl.Canvas;
{$ENDREGION}

{ ---- SCD2DMissing ---- }


{ ---- SCDirect2D ---- }
   // ID2D1DeviceContext and so on — used as a return type of the DeviceContext method in the interface section
{$ENDREGION}

type
  PDrawnTarget = ^ID2D1RenderTarget;

  /// <summary>Font name and weight translated into DirectWrite's terms (<c>ChooseFace</c>).</summary>
  TFaceChoice = record
    Family: string;
    Weight: DWRITE_FONT_WEIGHT;
    Stretch: DWRITE_FONT_STRETCH;
    Style: DWRITE_FONT_STYLE;
    /// <summary>Whether it is an installed font. If not, <c>Family</c> is the given name as is, and DirectWrite draws with another font.</summary>
    Installed: Boolean;
  end;

  /// <summary>
  ///   Arrow direction. The direction argument of <c>DrawArrow</c>.
  /// </summary>
  TArrowDir = (adRight, adDown, adLeft, adUp);

  /// <summary>
  ///   Brush cache key (color + alpha as one Int64)
  /// </summary>
  TBrushKey = Int64;

  /// <summary>Baked blur (shadow, text glow) bitmaps. The least recently used are dropped first to hold count and memory down.</summary>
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
    /// <summary>Remembered bitmap. <c>nil</c> if none.</summary>
    function  Find(const AKey: string): ID2D1Bitmap;
    /// <remarks>The one just put in is kept even if it alone exceeds the limit — dropping it would rebake it every frame.</remarks>
    procedure Add(const AKey: string; const ABitmap: ID2D1Bitmap; AByteCount: Int64);
    procedure Clear;
    property ByteCount: Int64 read FByteCount;
    property Count: Integer read GetCount;
  end;

const
  { the bounds of a print's darkness (InkLevel), in percent }
  INK_LEVEL_MIN = 50;
  INK_LEVEL_MAX = 150;

  /// <summary>Layout max width (px) passed when hit-testing or measuring single-line text so that no line wrapping
  ///   happens. The standard value of AMaxWidth of HitTestPoint/HitTestTextPosition.
  ///   If controls use different values the layout cache splits and coordinate systems disagree, so use this
  ///   constant.</summary>
  NOWRAP_WIDTH = 1000000;

  // Three line widths. Strength is not made with width — strength is the role of alpha.
  // Warning: kept here, not in Vcl.Controls — Vcl.Controls uses Vcl.Direct2D, so if put in Vcl.Controls, places that
  //   pass a width (including Vcl.Direct2D itself) could not reach it.
  //   Every place that passes a width already uses Vcl.Direct2D (since it draws with D2D).
  STROKE_THIN: Single = 1.0;
  STROKE_THICK: Single = 1.5;
  STROKE_THICKER: Single = 2.0;

type

  /// <summary>Shape antialiasing mode.</summary>
  TAntialias = (
    aaDefault,
    aaAliased
  );

  /// <summary>Corner to round.</summary>
  TCornerFlag = (
    cfTopLeft,
    cfTopRight,
    cfBottomLeft,
    cfBottomRight
  );
  /// <summary>Set of corners to round. An empty set is a rectangle with all four corners square.</summary>
  TCornerFlags = set of TCornerFlag;

  /// <summary>
  ///   Text antialiasing mode.
  ///   Warning: ClearType (subpixel AA) assumes a background color, so it breaks on a transparent background (color
  ///   fringes remain on letters). Use taGrayscale when drawing text offscreen with alpha.
  /// </summary>
  TTextAntialias = (
    taDefault,
    taGrayscale,
    taAliased
  );

  /// <summary>
  ///   Kind of an item pushed on the clip stack.
  ///   Warning: in D2D, PushAxisAlignedClip and PushLayer share one stack and must be paired exactly in LIFO order.
  ///   Without recording the kind, defensive cleanup pops the wrong way, which is undefined behavior.
  ///   Warning: ckNone — an item where nothing was actually pushed (a Push method returned early because resource
  ///   creation failed, a nil argument and so on). It must also go on the stack so that the caller's PushXxx/PopClip
  ///   pairing does not break (otherwise PopClip pops an outer stack item instead and the enclosing clip is released
  ///   one statement early). PopClip makes no D2D call for ckNone.
  /// </summary>
  TClipKind = (
    ckNone,
    ckAxisAligned,
    ckLayer
  );

  /// <summary>Interpolation quality when drawing a bitmap scaled up or down.</summary>
  /// <remarks>
  ///   Warning: the default is <c>bqLinear</c> — the current behavior. The others are a choice and need the drawing
  ///   interface to be promoted from <c>ID2D1RenderTarget</c> to <c>ID2D1DeviceContext</c> (D2D 1.1). In environments
  ///   where the promotion fails it silently falls back to <c>bqLinear</c>.
  ///
  ///   Warning: the difference is large only in minification. <c>bqLinear</c> is a 2×2 tap, so shrinking a lot, like
  ///   6:1, drops thin strokes from sampling and looks rough. Enlarging only blurs in any mode, not roughens, so the
  ///   gain is small.
  ///
  ///   Warning: it is not free. <c>bqHighCubic</c> makes mipmaps, so the first call is expensive — do not just turn
  ///   it on where drawing happens every frame; use it only where the result is cached.
  /// </remarks>
  TBitmapQuality = (
    /// <summary>Nearest neighbor — keeps dots crisp. Pixels look blocky when enlarged.</summary>
    bqNearest,
    /// <summary>Linear (2×2 tap). The default and current behavior.</summary>
    bqLinear,
    /// <summary>Cubic interpolation. Smoother than linear when enlarging.</summary>
    bqCubic,
    /// <summary>Anisotropic — good for shrinking. A balance of quality and cost.</summary>
    bqAnisotropic,
    /// <summary>High quality cubic (mipmap) — best and most expensive for large shrinking.</summary>
    bqHighCubic
  );

  /// <summary>One frame of render state saved and restored when switching to offscreen.</summary>
  TD2DTargetState = record
    Target: ID2D1RenderTarget;
    BrushCache: TDictionary<TBrushKey, ID2D1SolidColorBrush>;
    { Warning: gradient brushes (ID2D1LinearGradientBrush/ID2D1RadialGradientBrush), like solid brushes, are bound to the
      render target that made them — they must be swapped together on screen/offscreen switching to avoid
      WRONG_RESOURCE_DOMAIN. }
    LinearGradCache: TDictionary<UInt64, ID2D1LinearGradientBrush>;
    RadialGradCache: TDictionary<UInt64, ID2D1RadialGradientBrush>;
    { Warning: ID2D1BitmapBrush is also a resource belonging to the render target that made it
      (FTarget.CreateBitmapBrush) — like solid/gradient brushes it must be swapped together on screen/offscreen
      switching to avoid WRONG_RESOURCE_DOMAIN. }
    BitmapBrushCache: TDictionary<string, ID2D1BitmapBrush>;
    Antialias: TAntialias;
    TextAntialias: TTextAntialias;
    { Warning: the clip/layer stack must also be independent per render target — if screen and offscreen share one stack,
      items pushed offscreen mix into the screen target's stack and EndDraw balance breaks. }
    ClipStack: TStack<TClipKind>;
    { Warning: the transform stack (FTransformStack) must also be independent per render target for the same reason as the
      clip stack — if a PushTransform on screen mixes into the offscreen stack, EndDraw balance breaks (pop count
      mismatch) or the offscreen inherits the screen's transform and the drawing is off. }
    TransformStack: TStack<TD2D1Matrix3x2F>;
    { Warning: the layer pool also holds resources belonging to a render target (ID2D1Layer), so it must be separated per
      target like the brush cache. Mixing them gives WRONG_RESOURCE_DOMAIN. }
    LayerPool: TList<ID2D1Layer>;
    LayerDepth: Integer;
  end;



  { ---- TD2DTextLayout support types ---- }

  /// <summary>Horizontal alignment of TD2DTextLayout (including justified).</summary>
  TLayoutAlign = (
    tlaLeading,
    tlaCenter,
    tlaTrailing,
    tlaJustify
  );

  /// <summary>Vertical (paragraph) alignment of TD2DTextLayout.</summary>
  TParaAlign = (
    tpaNear,
    tpaCenter,
    tpaFar
  );

  /// <summary>Metrics of one line of a layout — for line-based placement such as report page breaking.</summary>
  TTextLineMetrics = record
    /// <summary>Position of the first character of the line (0-based, UTF-16 code units).</summary>
    TextStart: Integer;
    /// <summary>Line length (including the line break characters).</summary>
    TextLength: Integer;
    /// <summary>Number of line break characters at the end of the line (0 for the last line).</summary>
    NewlineLength: Integer;
    /// <summary>Top y of the line relative to the layout origin (px).</summary>
    Top: Single;
    /// <summary>Line height (px).</summary>
    Height: Single;
    /// <summary>From the top of the line to the baseline (px).</summary>
    Baseline: Single;
  end;

  /// <summary>DWrite 1.1 layout interface — for letter spacing (SetCharacterSpacing).
  /// Winapi.D2D1 is the 1.0 header and lacks it, so it is declared here (always supported on Win8+).</summary>
  IDWriteTextLayout1 = interface(IDWriteTextLayout)
    ['{9064D822-80A7-465C-A986-DF65F78B8FEB}']
    /// <summary>Sets whether the spacing of character pairs in the given range is adjusted by kerning.</summary>
    function SetPairKerning(isPairKerningEnabled: BOOL; textRange: TDwriteTextRange): HResult; stdcall;
    /// <summary>Gets the pair kerning setting at the given character position and the range it applies to.</summary>
    function GetPairKerning(currentPosition: Cardinal; out isPairKerningEnabled: BOOL; out textRange: TDwriteTextRange): HResult; stdcall;
    /// <summary>Sets the leading and trailing spacing in reading direction and the minimum advance width for each character in the given range.</summary>
    function SetCharacterSpacing(leadingSpacing, trailingSpacing, minimumAdvanceWidth: Single; textRange: TDwriteTextRange): HResult; stdcall;
    /// <summary>Gets the leading and trailing spacing and minimum advance width at the given character position.</summary>
    /// <param name="textRange">Pointer to receive the range the same setting applies to. nil if not needed.</param>
    function GetCharacterSpacing(currentPosition: Cardinal; out leadingSpacing, trailingSpacing, minimumAdvanceWidth: Single; textRange: PDwriteTextRange): HResult; stdcall;
  end;

  { One registered picture — the source pixels and the per-target bitmaps made from them. }
  /// <summary>Keeps the premultiplied-alpha BGRA32 pixels of a registered image and the bitmap for the current render target.</summary>
  TD2DImageSlot = record
    Width: Integer;
    Height: Integer;
    { Normalized to BGRA32 with premultiplied alpha — D2D wants that format. }
    Pixels: TBytes;
    Bitmap: ID2D1Bitmap;
    { One halved step used when drawing at less than half size, and its size (ReducedSize). Bitmap is empty if the original is not needed. }
    Reduced: ID2D1Bitmap;
    ReducedWidth: Integer;
    ReducedHeight: Integer;
    { Target that made these bitmaps. Remade if it differs from the current target. }
    Target: ID2D1RenderTarget;
  end;

  /// <summary>Draws shapes and images on a Direct2D render target and lays out and draws text with DirectWrite.</summary>
  TD2DCanvas = class(TCanvasBase)
  private type
    /// <summary>Kind of buffered path command.</summary>
    TPathCmdKind = (
      pckMove,
      pckLine,
      pckBezier,
      pckArc,
      pckClose
    );

    /// <summary>One path command. Which fields are used depends on the kind (union style).</summary>
    TPathCmd = record
      Kind: TPathCmdKind;
      X: Single;
      Y: Single;
      CX1: Single;
      CY1: Single;
      CX2: Single;
      CY2: Single;
      { pckArc only — the center is X/Y, these are radius/start angle/sweep (radians, clockwise positive in screen coordinates) }
      ArcR: Single;
      ArcStart: Single;
      ArcSweep: Single;
    end;

    { Code that draws the shape to blur (BakeBlurred). The shape's color has no meaning; only alpha is used. }
    TBlurShapeProc = reference to procedure(AContext: ID2D1DeviceContext; ABrush: ID2D1SolidColorBrush);

    /// <summary>Key of the layout cache (FLayoutCache). Holds the elements that distinguish layouts, such as font, size, alignment and string.</summary>
    /// <remarks>
    ///   Warning: why it is not concatenated into a string — even on a cache hit, IntToStr and concatenation make
    ///   7~14 heap allocations per call (grid cell and chart label hot path). A record holds strings only by reference
    ///   count.
    /// </remarks>
    TLayoutKey = record
      Kind: Char;           // 'T' DrawText · 'R' DrawTextRect · 'H' hit test
      FontKey: string;
      FontHash: Integer;    // Hash of FontKey — computed once when the font key changes
      Width: Integer;
      Height: Integer;
      Flags: Integer;       // Alignment, ellipsis, underline and strikeout as bits
      UnderlinePos: Integer;
      Text: string;
    end;
  private
    { Warning: the factories are held until the process ends (released in finalization).
      If released when the last canvas is destroyed, every creation while no canvas is alive builds the factory and the
      shared DWrite factory anew, costing a lot each time. With at least one canvas alive the same creation is nearly
      free.
      That cost accumulates, while a screen is being built (no control canvas yet), at every place that measures width
      or height — such as <c>TButton.PreferredWidth</c> and <c>TLabel.AdjustBounds</c>.
      Warning: the two factories together are a few KB, and the DWrite one is shared by the process anyway. Holding
      them loses nothing. }
    class var GD2DFactory: ID2D1Factory;
    class var GDWriteFactory: IDWriteFactory;
    class procedure EnsureFactories;
  public
    { the process's one Direct2D factory (multi-threaded): window render targets are made on it too }
    class function SharedFactory: ID2D1Factory; static;
  private
    { Warning: dual render targets.
      FDCTarget is the render target bound to the screen DC by BindDC (the role of the old FRenderTarget).
      FTarget is "what is being drawn to now" — normally the same as FDCTarget, but during BeginOffscreen it points at
      the offscreen render target. All drawing methods must use FTarget.
      If even one place uses FDCTarget directly, what should be drawn offscreen is drawn on screen. }
    FDCTarget: ID2D1DCRenderTarget;
    { Overlay to be called once right before closing this frame (<see cref="BeforeEndDraw"/>). }
    FBeforeEndDraw: TProc;
    FPendingHookError: TObject;   // Exception raised by the overlay — raised again after the frame is closed
    { Path to notify the owner when a frame was discarded because the device was lost, and the number of consecutive discards. }
    FOnFrameLost: TThreadMethod;
    FAfterEndDraw: TThreadMethod;
    FLostFrames: Integer;
    { Primary surface of this canvas — set by AttachTarget, whether DC, HWND, WIC or print (not offscreen). }
    FPrimaryTarget: ID2D1RenderTarget;
    { Registered pictures. Warning: the original bytes are kept — a D2D bitmap is bound to the target that made it, so it
      must be remade when switching to offscreen or losing the device. }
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
    { Font set by the stylesheet (font-family/size/weight/style) — if present, SetFont overrides the control's values with these }
    FStyleFamily: string;
    FStyleSize: Single;
    FStyleBaseSize: Single;
    FStyleBold: Integer;
    FStyleItalic: Integer;
    FStyleFontDepth: Integer;
    FStyleFontSaved: array[0..3] of record Family: string; Size: Single; Bold, Italic: Integer; end;
    { FontKey cache — so that the key is not built anew by IntToStr and concatenation on each text call, it is cleared ('')
      only when SetFont actually changes something. PPI does not pass through SetFont since the PPI property writes the
      field directly, so FontKey compares with FFontKeyPPI each time. }
    FFontKey: string;
    FFontKeyHash: Integer;
    FFontKeyPPI: Integer;
    FPPI: Integer;    { Font pt→px conversion scale. 96 means 1x }
    FZoom: Single;    { App zoom (applies only to ScaledPx — the font is already enlarged in Font.Size) }

    { Cache }
    FBrushCache: TDictionary<TBrushKey, ID2D1SolidColorBrush>;
    FLiteralText: Boolean;
    { InkLevel, and what each value of a channel becomes with it }
    FInkLevel: Integer;
    FInkCurve: array[Byte] of Byte;
    FGlobalAlpha: Single;   { Global opacity (1.0 = opaque). GetBrush multiplies it into all alpha }
    FFadeBaseColor: TColor; { "Color behind" that Clear blends with when GlobalAlpha<1. clNone = not set }
    { Gradient brush cache.
      Warning: what is expensive is ID2D1GradientStopCollection; the brush itself is cheap and its start/end points can
      be changed. So brushes are cached by a hash of the stop array and only SetStartPoint/SetEndPoint are updated per
      call. An implementation that makes a new brush whenever the rectangle changes creates GPU resources every
      frame. }
    FLinearGradCache: TDictionary<UInt64, ID2D1LinearGradientBrush>;
    FRadialGradCache: TDictionary<UInt64, ID2D1RadialGradientBrush>;
    { Bitmap brush (tiling of FillRectBitmap) cache. Key = 'pointer|ExtendX|ExtendY'.
      Warning: ID2D1BitmapBrush is made by FTarget.CreateBitmapBrush (a render target method), so like solid and
      gradient brushes it belongs to the render target — it is put in TD2DTargetState and swapped on screen/offscreen
      switching (a different rule from the shadow bitmap cache (FShadowCache) — that one belongs to the device and is
      not swapped. See the comment of the FShadowCache field).
      Warning: Pointer(ABitmap) is used in the key, but the cached ID2D1BitmapBrush internally references (AddRef) the
      source ID2D1Bitmap and holds it, so while the cache entry lives that bitmap cannot be freed and hence the same
      address cannot be reused by another bitmap — confusion by pointer reuse cannot happen structurally (addresses are
      released only when the whole cache is Cleared, and the keys disappear at that moment too). }
    FBitmapBrushCache: TDictionary<string, ID2D1BitmapBrush>;
    { Scratch only for FillGradientRect/FillGradientRoundRect — a two-color gradient always has exactly 2 stops, so
      instead of allocating a new dynamic array with SetLength per call it is made once with length 2 in the
      constructor and only its elements are overwritten, removing allocations on hot paths (grid paint and so on). }
    FGradient2Stops: TArray<TGradientStop>;
    FFormatCache: array[0..1] of IDWriteTextFormat;
    FFormatKeys: array[0..1] of string;
    FFormatSlot: Integer;
    FCachedTextHeight: Integer;
    FCachedTextHeightKey: string;
    { TextWidth cache — two levels: font key (outer) → (text → width) (inner).
      Building the key by concatenating font key + '|' + text allocated a string on every call, even on a cache hit, in
      the grid paint hot path. With the font key string as the outer key, the inner key is the text as is — no
      concatenation. }
    FTextWidthCache: TObjectDictionary<string, TDictionary<string, Integer>>;
    { Bitmaps DrawSvg baked (size + source → bitmap) and the generation of the render target that made them. Discarded when the generation changes. }
    FSvgBitmaps: TDictionary<string, ID2D1Bitmap>;
    FSvgBitmapsGen: Cardinal;
    { IDWriteTextLayout cache — removes DrawText/DrawTextRect creating a layout anew with CreateTextLayout on each call.
      The key is (method R/T + font key + size + alignment + ellipsis + underline position + text). All inputs of the
      configuration are in the key, so on a hit an identically configured layout is safely reused
      (DrawTextLayout/GetMetrics do not change the layout).
      Removes the CreateTextLayout shaping cost for hundreds of grid cells and repeated chart labels. }
    FLayoutCache: TDictionary<TLayoutKey, IDWriteTextLayout>;
    { Font metrics cache — font key → TFontMetrics. These values come from IDWriteFontFace, so like
      FLayoutCache/FTextWidthCache they belong to DirectWrite (device independent).
      Warning: they do not belong to a render target (D2D device), so they are not put in TD2DTargetState and are not
      cleared in RecreateRenderTarget (device loss recovery). }
    FMetricsCache: TDictionary<string, TFontMetrics>;
    { Stroke style (ID2D1StrokeStyle) cache — the key is a string serializing cap/join/offset/miter limit/dash pattern.
      Warning: ID2D1StrokeStyle is made by GD2DFactory.CreateStrokeStyle (a factory method) and is not bound to a
      particular render target or device — the same class as FMetricsCache (survives device loss).
      So it is not put in TD2DTargetState and not cleared in RecreateRenderTarget. Released only in Destroy. }
    FStrokeCache: TDictionary<string, ID2D1StrokeStyle>;
    { For the DrawTextRect hot path — the ellipsis InlineObject is created only once per Format.
      Calling CreateEllipsisTrimmingSign per cell redid DWrite shaping every time. }
    FCachedTrimSign: IDWriteInlineObject;
    FCachedTrimSignKey: string;
    { Whether BindDC succeeded — the argument-less BeginDraw opens a frame only when a surface is bound.
      Drawing without a binding, D2D raises no error and draws nowhere, so it must be filtered here for the caller to
      see False and skip the frame. }
    FBound: Boolean;
    { Draws on someone else's frame (AttachSharedFrame): BeginDraw/EndDraw do not open and close the target's frame, and
      SetTransform/ResetTransform are put on top of FBaseTransform (control origin). }
    FSharedFrame: Boolean;
    FBaseTransform: TD2D1Matrix3x2F;
    { Clip/layer stack — if it leaks through an exception between Push/Pop, the next frame's D2D clip stack is unbalanced,
      causing undefined behavior or a crash. EndDraw and RecreateRenderTarget defensively pop all unreleased items.
      The kind (TClipKind) must be recorded so that PopClip can call the correct one of
      PopAxisAlignedClip/PopLayer. }
    FClipStack: TStack<TClipKind>;
    { Transform stack — tracks PushTransform/PopTransform pairs. Like the clip stack, if it leaks through an exception
      between Push/Pop, the next frame starts with a wrong transform (rotation/translation). EndDraw defensively
      unwinds all and leaves a warning. BeginOffscreen/EndOffscreen swap the screen/offscreen portions as a whole, like
      the clip stack (TD2DTargetState.TransformStack). }
    FTransformStack: TStack<TD2D1Matrix3x2F>;
    FLayerPool: TList<ID2D1Layer>;   { ID2D1Layer reused per nesting depth — not created on each push }
    FLayerDepth: Integer;            { Number of layers in use now = used index of FLayerPool }
    { Device (render target) generation — changes each time RenderTarget is recreated (a global counter, so it does not
      overlap between canvases either).
      Consumers detect device loss by a change of this value and invalidate cached ID2D1Bitmap.
      (RenderTarget is recreated in place, so the TD2DCanvas object pointer does not change and comparing Pointer(D2D)
       cannot detect device loss.) }
    FDeviceGeneration: Cardinal;
    { Blur bitmap cache — key of shadows (DrawShadow) = (width, height, radius, blur, color, alpha), key of text glow
      (DrawGlowText) = (font, layout, text, blur, pixel density). Keeps the blur from being rebaked every frame.
      Warning: they do not belong to a render target (FTarget/FOffscreenTarget) but to an independent
      ID2D1DeviceContext that BuildShadowBitmap extracts directly from the screen ID2D1Device — so unlike the brush,
      gradient and layer caches they are "device owned", not "render target owned". So they remain valid on the screen
      target and on any offscreen made with that device, and BeginOffscreen/EndOffscreen need not swap them as a whole
      like other caches (swapping would make shadows drawn inside offscreen miss the cache every time and rebake the
      Gaussian blur every frame). Invalidated only on device loss (RecreateRenderTarget), released in Destroy — not put
      in TD2DTargetState. }
    FShadowCache: TBlurCache;
    FBlurBakes: Cardinal;
    { Flag to leave only once the warning that the fallback path was taken where ID2D1DeviceContext cannot be obtained. }
    FShadowFallbackLogged: Boolean;

    { Path command buffer (for BeginPath/MoveTo/… of TCanvasBase).
      Warning: why no ID2D1PathGeometry is held in a field and only commands are stored — the geometry is made in a
      local variable at Fill/Stroke time and discarded. Caching it in a field would leave a COM reference that skips
      render target recreation (device loss) and becomes a dangling AV. The cost of making the geometry twice in the
      common pattern of filling and then stroking the same path is accepted. }
    FPathCmds: TArray<TPathCmd>;
    FPathCount: Integer;

    { Actual dimensions of one set of key caps — text, padding, spacing and corners are derived proportionally to
      <c>AHeight</c> (0 = default) and the height to use is returned.
      Warning: the measuring side (<c>MeasureKbdCap</c>) and the drawing side (<c>DrawKbdCap</c>) must use the same
      formula so that measured and drawn widths agree — so the formula is kept in this one place. }
    { FTarget, to draw on: what the controls' Canvas drew with GDI until now is on it first. By address: no counting of
      references for each figure }
    function Drawn: PDrawnTarget; inline;
    function GetRenderTarget: ID2D1RenderTarget;
    function GetCurrentTarget: ID2D1RenderTarget;
    procedure SetLayerDepth(AValue: Integer);
    /// <summary>Moves a VCL bitmap to D2D on the spot and draws it (not registered).</summary>
    /// <remarks>
    ///   Warning: does not use a slot (<see cref="FImages"/>). <c>ReleaseImage</c> only empties the slot and does not
    ///   delete it (handles must not shift), so registering and releasing per call would pile up empty slots without
    ///   end.
    /// </remarks>
    procedure BlitVclBitmap(ABitmap: Vcl.Graphics.TBitmap; const ADest: TRect;
      AHasAlpha, ASmooth: Boolean);
    /// <summary>
    ///   Like <c>NewBitmap</c>, but a picture drawn smoothly and shrunk to less than half is reduced to the drawing
    ///   size before uploading.
    /// </summary>
    function NewBitmapFor(const ADest: TRectF; ASmooth: Boolean; AWidth, AHeight: Integer; ABits: Pointer;
      AStride: Integer; const AProps: TD2D1BitmapProperties; out ABitmap: ID2D1Bitmap): HRESULT;
    /// <summary>Row stride of a VCL <c>pf32bit</c> bitmap. Negative because it is bottom-up.</summary>
    function  VclBitmapStride(ABitmap: Vcl.Graphics.TBitmap): Integer;
    function KbdCapMetrics(AHeight: Integer; out AFontPt: Single;
      out APadH, AGap, ARadius: Integer): Integer;
    function GetBrush(AColor: TColor; AAlpha: Single = 1.0): ID2D1SolidColorBrush;
    { Gets a brush from an ARGB color — internally splits it into (TColor, alpha) and delegates to GetBrush, so it shares
      the existing brush cache as is (no separate cache for the ARGB path). }
    function GetBrushArgb(const AColor: TColorArgb): ID2D1SolidColorBrush;
    { Creates and completes one geometry from the current command buffer and returns it (nil on failure).
      Warning: keep the return value only in the caller's local — do not cache it in a field (see the FPathCmds comment
      above). }
    function BuildPathGeometry: ID2D1PathGeometry;
    procedure PushPathCmd(const ACmd: TPathCmd);
    { Fills the two-color gradient scratch (FGradient2Stops) with two ARGB colors — the preparation step shared by
      FillRectGradient/FillPathGradient/StrokePathGradient. }
    procedure SetGradient2Stops(const AColor1, AColor2: TColorArgb);
    { Finds in the cache or creates the ID2D1StrokeStyle for AStroke. nil on failure
      (if the caller passes nil as is to the strokeStyle argument of a D2D DrawXxx, it draws with the default solid
      line). }
    function GetStrokeStyle(const AStroke: TStrokeStyle): ID2D1StrokeStyle;
    { Private helper drawing with DrawLineEx's coordinates as is (without the 0.5px pixel center offset).
      Only for DrawDashedHLine — separated from the offset applied by the public DrawLineEx API to keep the integer
      coordinate footprint existing callers (SCTreeContainer and others) expect. }
    procedure DrawLineExRaw(AX1, AY1, AX2, AY2: Integer; AColor: TColor; const AStroke: TStrokeStyle; AAlpha, AWidth: Single);
    function GetTextFormat: IDWriteTextFormat;
    { Same expression as the font key made by GetTextFormat — the font metrics cache and the hit test layout cache share
      this key, so it is extracted here to remove duplication. }
    function FontPx: Single;          { Font pixel size with the current scale applied }
    function EffectivePPI: Integer;    { FPPI 0 is treated as 96 }
    { Current font — the drawing side (GetTextFormat) and the measuring side (GetFontMetrics) use the same answer }
    function ChosenFace: TFaceChoice;
    function FontKey: string;
    { IDWriteTextLayout only for hit testing — shares FLayoutCache but with 'H' put before the key to separate it from
      layouts made by DrawText/DrawTextRect. }
    function GetLayout(const AText: string; AMaxWidth: Integer): IDWriteTextLayout;
    { Makes the layout cache key with the current font key (FFontKey) — call only after GetTextFormat succeeded
      (then FFontKey equals FFormatKeys[FFormatSlot]). }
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
    { Gets the transform matrix of the current FTarget. Returns the identity matrix if FTarget is nil. }
    function CurrentTransform: TD2D1Matrix3x2F;
    { Draws the shape offscreen, applies the D2D shadow effect (Gaussian blur) and bakes a bitmap tinted with AColor.
      Shared by shadows and text glow. nil if ID2D1DeviceContext cannot be obtained (D2D 1.1 not supported). }
    function  BakeBlurred(const ASize: TD2D1SizeU; ABlur: Single; const AColor: TD2D1ColorF; const ADrawShape: TBlurShapeProc): ID2D1Bitmap;
    { Layout DrawTextRect draws and its place. Text glow must use the same one so as not to be off. nil if nothing to draw. }
    function  RectTextLayout(const ARect: TRect; const AText: string; AAlignment: TAlignment; APadding: Integer; ATrimming, AUnderline, AStrikeOut: Boolean; out AOrigin: TD2D1Point2F; out AKey: TLayoutKey): IDWriteTextLayout;
    { Bakes the shadow bitmap DrawShadow caches. nil on failure. }
    function  BuildShadowBitmap(AWidth, AHeight, ARadius: Integer; ABlur: Single; AColor: TColor; AAlpha: Single): ID2D1Bitmap;
    { Fallback where ID2D1DeviceContext cannot be obtained or in offscreen nesting — draws several layers of rounded
      rectangles with widening radius and lowering alpha to imitate a gradation. }
    procedure DrawShadowFallback(const ARect: TRect; ARadius: Integer; ABlur: Single; AOffsetX, AOffsetY: Integer; AColor: TColor; AAlpha: Single);
    { Common part of WIC decoding — CreateBitmapFromFile/Bytes/Stream/Resource all end up in this function (files are also
      opened with TFileStream and go through the stream path). nil on failure. }
    function  CreateBitmapFromWicStream(AStream: IStream): ID2D1Bitmap;
    function  GetBlurCacheBytes: Int64;
    function  GetBlurCacheCount: Integer;
  protected
    procedure DrawTextGlow(const ARect: TRect; const AText: string; AAlignment: TAlignment; AGlowColor: TColor; ABlur, AIntensity, AAlpha: Single; APadding: Integer; ATrimming: Boolean; AUnderline, AStrikeOut: Boolean); override;
    /// <summary>
    ///   Creates the actual render target. The default implementation is a DC render target (attached to the screen
    ///   DC with <c>BindDC</c>).
    ///   A derived class supplying another surface (WIC bitmap and so on) only needs to override this, and the more
    ///   than 90 drawing methods are all inherited as is — because they all look only at <c>FTarget</c>.
    ///   <para>It is not called from the constructor (the target is created lazily on first use) — so a derived class
    ///   may safely fill fields such as size in its own constructor first.</para>
    /// </summary>
    procedure CreateTargetResources; virtual;
    /// <summary>(Re)creates the render target. Clears all device dependent caches and then calls
    ///   <see cref="CreateTargetResources"/>. It is the device loss recovery path and also the lazy creation path when
    ///   there is no target yet.</summary>
    procedure RecreateRenderTarget;
    /// <summary>Connects the created render target as "what is being drawn to now" and raises the device generation.
    ///   Call last in a <c>CreateTargetResources</c> override.</summary>
    /// <param name="ATarget">Render target to connect.</param>
    procedure AttachTarget(const ATarget: ID2D1RenderTarget);
    /// <summary>Whether the surface is ready to draw. A DC canvas becomes True on a successful <c>BindDC</c>;
    ///   a derived class that owns its surface (bitmap canvas) must set it to True itself.</summary>
    property Bound: Boolean read FBound write FBound;
  public
    /// <summary>Draws on a frame someone else opened, as with a windowless platform form — BeginDraw/EndDraw of the target are done by them.
    ///   <c>ABase</c> is the transform to this canvas's origin (top left of the control). For the same target the generation is not raised (cache kept).</summary>
    procedure AttachSharedFrame(const ATarget: ID2D1RenderTarget; const ABase: TD2D1Matrix3x2F);
    procedure DetachSharedFrame;
    /// <summary>
    ///   Global opacity multiplied into everything drawn with this canvas (0.0~1.0, default 1.0).
    /// </summary>
    /// <remarks>
    ///   For implementing per-control transparency without layers.
    ///   Warning: giving alpha with <c>PushLayer</c> creates an intermediate surface that breaks ClearType text inside
    ///   it — so it is multiplied into brush alpha instead of using a layer. Brush creation passes through this one
    ///   place (<c>GetBrush</c>), so it applies to all fills, lines and text.
    /// </remarks>
    property GlobalAlpha: Single read FGlobalAlpha write FGlobalAlpha;
    /// <summary>Print density (%). 100 draws as is, smaller draws lighter, larger darker (<c>INK_LEVEL_MIN</c>~<c>INK_LEVEL_MAX</c>).</summary>
    /// <remarks>
    ///   It applies to both colors and pictures, and text and lines remain vectors. White is always white, and the ink
    ///   of middle gray becomes this ratio.
    ///   Warning: set it before drawing. It does not apply to pictures already made (<c>CreateImage</c>).
    /// </remarks>
    property InkLevel: Integer read FInkLevel write SetInkLevel;
    /// <summary>True draws and measures <c>&amp;</c> in text as is, not as an accelerator mark (data of lists, trees and grids).</summary>
    property LiteralText: Boolean read FLiteralText write FLiteralText;
    /// <summary>
    ///   The "color behind" that <c>Clear</c> blends with the background color when <see cref="GlobalAlpha"/> is less
    ///   than 1. <c>clNone</c> (default) paints as is without blending.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>Clear</c> does not go through a brush, so <see cref="GlobalAlpha"/> does not apply — left as is,
    ///   even with the control translucent only the background would remain crisp. The target is an opaque surface, so
    ///   just putting alpha would come out black; it must be blended with the color behind beforehand.
    ///   A windowed control's parent does not show through, so usually the parent background color is put.
    /// </remarks>
    property FadeBaseColor: TColor read FFadeBaseColor write FFadeBaseColor;
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   Device (render target) generation value. Increases each time the RenderTarget is recreated (device loss /
    ///   first creation). If this value differs from the last observed one, consumers must invalidate the cached
    ///   ID2D1Bitmap and recreate it at the next render.
    /// </summary>
    property DeviceGeneration: Cardinal read FDeviceGeneration;

    /// <summary>
    ///   Binds the render target to a DC and area. Does not start drawing — open the frame with
    ///   <see cref="BeginDraw"/>.
    ///   <para>Usually use <c>BeginDraw(ADC, ARect)</c>, which combines both. This method is public separately because
    ///   backend-neutral renderers know only <c>TCanvasBase.BeginDraw</c> (no arguments) — the separation is that the
    ///   owning control decides the surface (DC binding) and the renderer starts the frame.</para>
    /// </summary>
    /// <param name="ADC">DC to render into. 0 fails.</param>
    /// <param name="ARect">Area in the DC to render (pixels).</param>
    /// <returns>Whether binding succeeded. If False, BeginDraw fails too.</returns>
    function BindDC(ADC: HDC; const ARect: TRect): Boolean;
    /// <summary>
    ///   Starts DC based rendering. Pass the VCL Canvas.Handle.
    ///   Convenience overload combining <c>BindDC</c> + <c>BeginDraw</c>.
    /// </summary>
    function BeginDraw(ADC: HDC; const ARect: TRect): Boolean; overload; virtual;
    /// <summary>The same with a canvas. Call as <c>BeginDraw(Canvas, ClientRect)</c> in the control's <c>Paint</c>.</summary>
    /// <remarks>Warning: reading <c>Canvas.Handle</c> prepares for drawing with GDI (reading the frame back). This one
    ///   is cheaper when drawing only with D2D.</remarks>
    function BeginDraw(ACanvas: Vcl.Graphics.TCanvas; const ARect: TRect): Boolean; overload;
    /// <summary>
    ///   Starts a frame on an already bound surface (<c>TCanvasBase</c> implementation).
    ///   <see cref="BindDC"/> must have succeeded first — called without a binding it returns False and draws nothing.
    /// </summary>
    function BeginDraw: Boolean; overload; override;
    /// <summary>
    ///   Ends frame rendering.
    /// </summary>
    /// <remarks>If <see cref="BeforeEndDraw"/> is set, it is called once right before commit and cleared.</remarks>
    procedure EndDraw; override;
    /// <summary>
    ///   Overlay to call once right before closing this frame. Clears itself after being called.
    /// </summary>
    /// <remarks>
    ///   Warning: it is the way to put an overlay into the same frame. If a control opens a new frame and overlays
    ///   after calling <c>EndDraw</c> at the end of <c>Paint</c>, a window render target presents twice, so the screen
    ///   without the overlay flashes once (flicker). <c>TCustomControl</c> hooks <c>OnAfterPaint</c> here.
    ///   <para>It is called with the clip and transform stacks from before drawing already emptied — the overlay
    ///   targets the whole client.</para>
    /// </remarks>
    property BeforeEndDraw: TProc read FBeforeEndDraw write FBeforeEndDraw;
    /// <summary>Called when the device was lost (driver reset, remote connection, resume from sleep) and this frame did not reach the screen.</summary>
    /// <remarks>
    ///   Warning: a discarded frame stays as is unless someone asks to redraw — the update region is already
    ///   validated. The owning control calls <c>Invalidate</c> here. So that it does not redraw endlessly while the
    ///   device keeps failing, it is called at most three times in a row (counted anew after one success).
    /// </remarks>
    property OnFrameLost: TThreadMethod read FOnFrameLost write FOnFrameLost;
    /// <summary>Called once after the frame is closed (then cleared). Used to give back a canvas borrowed for just one frame.</summary>
    property AfterEndDraw: TThreadMethod read FAfterEndDraw write FAfterEndDraw;

    { ---- Area fill ---- }
    { Warning: the integer/TColor signatures below are convenience overloads that keep the call sites of the existing 44
      controls as they are, and all implementations delegate to the float/ARGB side (the point is that lossy
      conversions do not cross the canvas boundary). }
    /// <summary>Fills the inside of an integer coordinate rectangle with the given color and opacity.</summary>
    procedure FillRect(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0); overload; override;
    /// <summary>Fills a rectangle with the same radius at all four corners with the given color and opacity.</summary>
    procedure FillRoundRect(const ARect: TRect; ARadius: Integer; AColor: TColor; AAlpha: Single = 1.0); overload; override;
    /// <summary>
    ///   Fills a rectangle rounded only at the corners in <paramref name="ACorners"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: used for areas that share a side with another element — inline buttons (spin, drop-down, Clear) must
    ///   be round only on the side touching the control edge and square inside to look connected to the text area.
    ///   When one cell is split into up/down like a spin, it differs per corner, as in "upper cell only top right".
    ///
    ///   The implementation fills once rounded and then refills the corners that must be square with a square of the
    ///   same color — simpler than drawing the four corners as separate paths, and no seams.
    /// </remarks>
    /// <param name="ARect">Area to fill.</param>
    /// <param name="ARadius">Corner radius (px). 0 or less fills a square-cornered rectangle.</param>
    /// <param name="ACorners">Corners to round. An empty set is a square-cornered rectangle.</param>
    /// <param name="AColor">Fill color.</param>
    /// <param name="AAlpha">Opacity.</param>
    procedure FillRoundRectCorners(const ARect: TRect; ARadius: Integer;
      ACorners: TCornerFlags; AColor: TColor; AAlpha: Single = 1.0);
    /// <summary>Fills the inside of a circle defined by an integer coordinate center and radius with the given color and opacity.</summary>
    procedure FillCircle(ACX, ACY, AR: Integer; AColor: TColor; AAlpha: Single = 1.0); overload; override;
    /// <summary>Fills the inside of the ellipse inscribed in an integer coordinate rectangle with the given color and opacity.</summary>
    procedure FillEllipse(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0); overload; override;

    { ---- Gradient ---- }
    /// <summary>Fills a rectangle with a two-color linear gradient.</summary>
    /// <param name="AVertical">True is top→bottom, False left→right.</param>
    procedure FillGradientRect(const ARect: TRect; AFrom, ATo: TColor; AVertical: Boolean = True; AAlpha: Single = 1.0); override;
    /// <summary>Fills a rounded rectangle with a two-color linear gradient.</summary>
    /// <param name="ARect">Rectangle to fill.</param>
    /// <param name="ARadius">Corner radius.</param>
    /// <param name="AFrom">Start (0.0) color.</param>
    /// <param name="ATo">End (1.0) color.</param>
    /// <param name="AVertical">True is top→bottom, False left→right.</param>
    /// <param name="AAlpha">Alpha applied to both colors (0.0~1.0).</param>
    procedure FillGradientRoundRect(const ARect: TRect; ARadius: Integer; AFrom, ATo: TColor; AVertical: Boolean = True; AAlpha: Single = 1.0);
    /// <summary>Fills a rectangle with a linear gradient of arbitrary stops and angle.</summary>
    /// <param name="ARect">Rectangle to fill.</param>
    /// <param name="AStops">Array of color stops (at least 2, ascending Offset recommended).</param>
    /// <param name="AAngleDeg">0 = left→right, 90 = top→bottom (default).</param>
    procedure FillGradientRectEx(const ARect: TRect; const AStops: TArray<TGradientStop>; AAngleDeg: Single = 90);
    /// <summary>For callers such as litehtml that know the two end points of the axis directly — used as is without converting back to an angle.</summary>
    /// <param name="ARect">Rectangle to fill.</param>
    /// <param name="AStops">Array of color stops (at least 2, ascending Offset recommended).</param>
    /// <param name="AStart">Start point of the gradient axis (canvas coordinates).</param>
    /// <param name="AEnd">End point of the gradient axis (canvas coordinates).</param>
    procedure FillGradientRectPoints(const ARect: TRect; const AStops: TArray<TGradientStop>; const AStart, AEnd: TPoint); override;
    /// <summary>Fills a rectangle with a radial gradient (center = rectangle center, radius = half).</summary>
    /// <param name="ARect">Rectangle to fill. The center and X/Y radii are computed from it.</param>
    /// <param name="AStops">Array of color stops (at least 2). The first stop is the center, the last the edge.</param>
    procedure FillRadialGradient(const ARect: TRect; const AStops: TArray<TGradientStop>);
    /// <summary>Paints a radial gradient over the whole of ARect. The ellipse (center, radius) is given separately —
    ///   the last stop extends outside the ellipse (the CSS default behavior).</summary>
    /// <param name="ARect">Rectangle to paint (may be larger than the ellipse — then the outside is filled with the last stop color).</param>
    /// <param name="AStops">Array of color stops (at least 2). The first stop is the center, the last the ellipse edge.</param>
    /// <param name="ACenter">Ellipse center (canvas coordinates).</param>
    /// <param name="ARadiusX">Horizontal radius of the ellipse.</param>
    /// <param name="ARadiusY">Vertical radius of the ellipse.</param>
    procedure FillRadialGradientEx(const ARect: TRect; const AStops: TArray<TGradientStop>; const ACenter: TPoint; ARadiusX, ARadiusY: Single); override;

    /// <summary>
    ///   Turns on additive blending. What is drawn meanwhile is added to the background instead of covering it, so it
    ///   gets brighter where it overlaps (HTML canvas <c>globalCompositeOperation = 'lighter'</c>).
    /// </summary>
    /// <remarks>
    ///   A shining feel (glow, shine) does not come out without this blending — with alpha blending alone overlaps do
    ///   not get brighter, only denser.
    ///   Warning: always pair it with <see cref="EndAdditive"/> (try..finally).
    ///   Where D2D 1.1 (<c>ID2D1DeviceContext</c>) cannot be obtained it returns False, and then drawing with normal
    ///   blending still keeps the shape (only less bright).
    /// </remarks>
    /// <returns>True if additive blending was turned on.</returns>
    function  BeginAdditive: Boolean;
    /// <summary>Turns additive blending off and returns to the default blending.</summary>
    procedure EndAdditive;
    /// <summary>
    ///   Draws one radial glow point. Brightest at the center and more transparent toward the edge.
    /// </summary>
    /// <param name="ACX">Center X.</param>
    /// <param name="ACY">Center Y.</param>
    /// <param name="ARadius">Radius (px).</param>
    /// <param name="AColor">Glow color.</param>
    /// <param name="AIntensity">Center alpha (0..1). Default 1.0.</param>
    /// <remarks>
    ///   Calling it several times inside <see cref="BeginAdditive"/> brightens overlaps naturally.
    /// </remarks>
    procedure FillGlow(ACX, ACY, ARadius: Integer; AColor: TColor; AIntensity: Single = 1.0);
    /// <summary>Fills a geometry with a linear gradient (the axis is based on the geometry bounds).</summary>
    /// <param name="AGeometry">Geometry to fill. The gradient axis is computed from its bounding rectangle.</param>
    /// <param name="AStops">Array of color stops (at least 2).</param>
    /// <param name="AAngleDeg">0 = left→right, 90 = top→bottom (default).</param>
    procedure FillGradientGeometry(AGeometry: ID2D1PathGeometry; const AStops: TArray<TGradientStop>; AAngleDeg: Single = 90);

    { ---- Line drawing ---- }
    /// <summary>Draws a horizontal line joining two X coordinates at the given Y. Applies 0.5px correction for odd pixel widths.</summary>
    procedure DrawHLine(AX1, AX2, AY: Integer; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); override;
    /// <summary>Draws a vertical line joining two Y coordinates at the given X. Applies 0.5px correction for odd pixel widths.</summary>
    procedure DrawVLine(AX, AY1, AY2: Integer; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); override;
    /// <summary>Joins two integer coordinates. If the width rounded to an integer and limited to at least 1 is odd, 0.5px is added to X and Y at both ends.</summary>
    procedure DrawLine(AX1, AY1, AX2, AY2: Integer; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; override;
    /// <summary>Draws a line with dash/cap/join specified.</summary>
    /// <param name="AStroke">Stroke style holding dash pattern, cap, join and so on (created with <c>SolidStroke</c>/<c>DashStroke</c>).</param>
    /// <remarks>Applies the same 0.5px pixel center offset as DrawLine — the two methods share the same coordinate
    /// convention.</remarks>
    procedure DrawLineEx(AX1, AY1, AX2, AY2: Integer; AColor: TColor; const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0); override;

    { ---- Shape outlines ---- }
    /// <summary>Draws a rectangle border with the stroke center inset by half the width.</summary>
    procedure DrawRect(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; override;
    /// <summary>Draws a rectangle outline with dash/cap/join specified.</summary>
    /// <param name="AStroke">Stroke style holding dash pattern, cap, join and so on (created with <c>SolidStroke</c>/<c>DashStroke</c>).</param>
    procedure DrawRectEx(const ARect: TRect; AColor: TColor; const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0); override;
    /// <summary>
    ///   Dotted rectangle outline. Repeats ADashLen pixels on/off.
    /// </summary>
    procedure DrawDashedRect(const ARect: TRect; AColor: TColor; ADashLen: Integer = 4; AAlpha: Single = 1.0; AWidth: Single = 1.0);
    /// <summary>
    ///   Dotted horizontal line. Repeats ADashLen pixels on, AGap pixels off.
    /// </summary>
    procedure DrawDashedHLine(AX1, AX2, AY: Integer; AColor: TColor; ADashLen, AGap: Integer; AAlpha: Single = 1.0; AWidth: Single = 1.0);
    /// <summary>
    ///   Dotted vertical line. Repeats <c>ADashLen</c> pixels on, <c>AGap</c> pixels off.
    /// </summary>
    /// <param name="AX">x coordinate of the line.</param>
    /// <param name="AY1">Start y.</param>
    /// <param name="AY2">End y.</param>
    /// <remarks>Drawn by the same rule as the horizontal version (<see cref="DrawDashedHLine"/>).</remarks>
    procedure DrawDashedVLine(AX, AY1, AY2: Integer; AColor: TColor; ADashLen, AGap: Integer; AAlpha: Single = 1.0; AWidth: Single = 1.0);
    /// <summary>Draws a rounded border with the stroke center inset by half the width and the corner radius reduced by the same.</summary>
    procedure DrawRoundRectOutline(const ARect: TRect; ARadius: Integer; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; override;
    /// <summary>Draws a rounded rectangle outline with dash/cap/join specified (supports round dash/dot).</summary>
    /// <param name="AStroke">Stroke style holding dash pattern, cap, join and so on (created with <c>SolidStroke</c>/<c>DashStroke</c>).</param>
    procedure DrawRoundRectOutlineEx(const ARect: TRect; ARadius: Integer; AColor: TColor; const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0); override;
    /// <summary>Draws an ellipse border inside a rectangle with the horizontal and vertical radii reduced by half the stroke width.</summary>
    procedure DrawEllipse(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; override;
    /// <summary>
    ///   Draws a circular arc with center (ACX, ACY) and radius AR. Angles are in degrees, 0 degrees is at 3 o'clock
    ///   and clockwise is positive (give -90 to start at 12 o'clock).
    /// </summary>
    /// <param name="ASweepDeg">Angle to draw. 360 or more draws a full circle.</param>
    /// <param name="AWidth">Line width (pixels).</param>
    procedure DrawArc(ACX, ACY: Single; AR: Single; AStartDeg, ASweepDeg: Single;
      AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); override;

    { ---- Triangle ---- }
    /// <summary>Fills the closed area joining three points with straight lines with the given color and opacity.</summary>
    procedure FillTriangle(const AP1, AP2, AP3: TPoint; AColor: TColor; AAlpha: Single = 1.0);
    /// <summary>
    ///   Fills a triangle whose three vertices are rounded.
    /// </summary>
    /// <remarks>
    ///   <see cref="FillTriangle"/> has mathematically sharp vertices that look pointed in small glyphs (scroll bar
    ///   arrows, sort indicators and so on). The triangle glyphs of default Windows widgets have slightly blunt
    ///   vertices — after filling, an outline with round caps and joins in the same color gives that feel.
    ///   <para>
    ///   ARadius is in 96 DPI logical px. The canvas does not know its own DPI, so the caller must pass a value scaled
    ///   to the current scale (<c>MulDiv(1, CurrentPPI, 96)</c> and so on).
    ///   0 is the same as <see cref="FillTriangle"/>.
    ///   </para>
    /// </remarks>
    /// <param name="ARadius">Radius that blunts the vertices (px, already DPI-scaled).</param>
    procedure FillTriangleSoft(const AP1, AP2, AP3: TPoint; AColor: TColor;
      ARadius: Single; AAlpha: Single = 1.0);
    /// <summary>Fills an arbitrary closed polygon (3 or more points).</summary>
    /// <remarks>
    ///   Useful for drawing small glyphs (scroll bar arrows and so on) left-right symmetrically.
    ///   A triangle with a single-point vertex gets AA on only one side at a pixel boundary and looks tilted; making
    ///   the vertex flat (a trapezoid) like default Windows widgets makes the AA symmetric on both sides.
    /// </remarks>
    procedure FillPolygon(const APoints: array of TPoint; AColor: TColor; AAlpha: Single = 1.0); override;
    /// <summary>
    ///   Draws the outline of a closed polygon.
    /// </summary>
    /// <remarks>
    ///   Warning: drawing segments joined with <c>DrawLine</c> opens seams at the bends and makes the thickness jump
    ///   (the same problem as with check marks). It is drawn as one path geometry so that miter joins apply.
    /// </remarks>
    /// <param name="APoints">Vertices (3 or more). Closed automatically from the last point to the first.</param>
    /// <param name="AColor">Line color.</param>
    /// <param name="AAlpha">Opacity.</param>
    /// <param name="AWidth">Line width.</param>
    procedure DrawPolygon(const APoints: array of TPoint; AColor: TColor;
      AAlpha: Single = 1.0; AWidth: Single = 1.0); override;

    { ---- Tab shape (Chrome style) ---- }
    /// <summary>
    ///   Fills the outline of a Chrome browser style tab. Rounded top corners + concave shoulder curves flaring
    ///   outward on both sides at the bottom (a shape that continues naturally into the content).
    /// </summary>
    /// <param name="ARect">Tab body rectangle. The left and right shoulders extend outside this area.</param>
    /// <param name="ARadius">Top corner radius.</param>
    /// <param name="AFlare">Width by which the bottom shoulders flare to the sides.</param>
    /// <param name="AFlipY">
    ///   True draws the upside-down shape (rounded bottom corners + concave top shoulders) — for bottom-placed tab
    ///   bars (TabPosition=tpBottom) where content sits above the tabs.
    /// </param>
    procedure FillTabShape(const ARect: TRect; ARadius, AFlare: Integer; AColor: TColor; AAlpha: Single = 1.0; AFlipY: Boolean = False);
    /// <summary>
    ///   Draws only the outline of the same Chrome tab as <see cref="FillTabShape"/>.
    /// </summary>
    /// <param name="AClosed">
    ///   True (default) is a complete outline with the bottom closed. False leaves the bottom open (no bottom line)
    ///   and draws only top + sides — for borders where the Chrome tab joins the content (no bottom boundary).
    /// </param>
    /// <param name="AFlipY">Same as AFlipY of <see cref="FillTabShape"/>.</param>
    procedure DrawTabShapeOutline(const ARect: TRect; ARadius, AFlare: Integer; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0; AClosed: Boolean = True; AFlipY: Boolean = False);
    /// <summary>
    ///   Fills the outline of a trapezoid (diagonal bevel) tab — a shape narrowing with straight diagonals and no
    ///   curves (the open side wide, the opposite side square). The sides flare outward by <c>ABevel</c>.
    /// </summary>
    /// <param name="AOpenTop">True means the top is the wide side (touching content), False the bottom.</param>
    procedure FillTrapezoidTab(const ARect: TRect; ABevel: Integer; AOpenTop: Boolean; AColor: TColor; AAlpha: Single = 1.0);
    /// <summary>
    ///   Draws only the outline of the same shape as <see cref="FillTrapezoidTab"/>.
    /// </summary>
    /// <param name="AClosed">
    ///   True (default) is a fully closed outline. False leaves the wide side (touching content) open (no line) and
    ///   draws only the other sides.
    /// </param>
    procedure DrawTrapezoidTabOutline(const ARect: TRect; ABevel: Integer; AOpenTop: Boolean; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0; AClosed: Boolean = True);

    { ---- Icons ---- }
    /// <summary>
    ///   Draws a pin icon. Based on the center coordinates.
    /// </summary>
    procedure DrawCheckmark(ACX, ACY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0; AStrokeWidth: Single = 1.5); override;
    /// <summary>
    ///   Draws a close (✕) mark. Based on the center coordinates; <paramref name="ASize"/> is the total width.
    /// </summary>
    /// <remarks>
    ///   Warning: gathers what tab close, chip delete and Clear buttons each drew with two <c>DrawLine</c>. Sizes,
    ///   widths and alphas varied and half of them did not even scale for DPI.
    /// </remarks>
    /// <param name="ACX">Center X.</param>
    /// <param name="ACY">Center Y.</param>
    /// <param name="ASize">Total width (px). The two diagonal strokes are inscribed in this square.</param>
    /// <param name="AColor">Stroke color.</param>
    /// <param name="AAlpha">Opacity.</param>
    /// <param name="AStrokeWidth">Stroke width.</param>
    procedure DrawClose(ACX, ACY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0; AStrokeWidth: Single = 1.4);
    /// <summary>
    ///   Draws a close button — normally a faint ✕, on hover a white ✕ on a red circle.
    /// </summary>
    /// <remarks>
    ///   Warning: every close button in the app (document tabs, dock panels…) uses this one shape — if each control
    ///   draws its own, one remains in a different shape.
    /// </remarks>
    /// <param name="ACX">Center X.</param>
    /// <param name="ACY">Center Y.</param>
    /// <param name="ADiameter">Diameter of the circle on hover (px).</param>
    /// <param name="AGlyphSize">Width of the ✕ (px).</param>
    /// <param name="AHot">Whether the mouse is over the button (including while pressing).</param>
    /// <param name="ANormalColor">Color of the normal ✕ (usually Theme('text.secondary')).</param>
    procedure DrawCloseButton(ACX, ACY, ADiameter, AGlyphSize: Integer; AHot: Boolean; ANormalColor: TColor);
    /// <summary>
    ///   Draws a plus (＋) mark. Based on the center coordinates; <paramref name="ASize"/> is the total width.
    /// </summary>
    /// <param name="ACX">Center X.</param>
    /// <param name="ACY">Center Y.</param>
    /// <param name="ASize">Total width (px).</param>
    /// <param name="AColor">Stroke color.</param>
    /// <param name="AAlpha">Opacity.</param>
    /// <param name="AStrokeWidth">Stroke width.</param>
    procedure DrawPlus(ACX, ACY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0; AStrokeWidth: Single = 1.5);

    /// <summary>
    ///   Dialog launcher glyph — an L-shaped corner and an arrow pointing to the bottom right.
    /// </summary>
    /// <param name="ARect">Rectangle to hold the glyph. Drawn to fit inside it.</param>
    /// <param name="AColor">Stroke color.</param>
    /// <param name="AAlpha">Opacity.</param>
    /// <param name="AStrokeWidth">Stroke width.</param>
    /// <remarks>
    ///   The customary symbol in the corner of a ribbon group meaning "open the full settings dialog of this group".
    ///   Warning: use this helper instead of drawing by hand in a control — hand drawing easily misses DPI scaling
    ///   (docs/guides/ui-design-language.md R3).
    /// </remarks>
    procedure DrawDialogLauncher(const ARect: TRect; AColor: TColor;
      AAlpha: Single = 1.0; AStrokeWidth: Single = 1.0);
    /// <summary>− glyph. Only the horizontal stroke of <see cref="DrawPlus"/>, so the two glyphs always have the same width and thickness.</summary>
    procedure DrawMinus(ACX, ACY, ASize: Integer; AColor: TColor; AAlpha: Single = 1.0; AStrokeWidth: Single = 1.5);
    /// <summary>
    ///   Draws the inside of a spin button (horizontal divider + up/down arrows).
    /// </summary>
    /// <remarks>
    ///   Warning: all controls with an inline spin (<c>TSpinEdit</c>, <c>TDateTimePicker</c>) go through this one place,
    ///   so their shapes cannot diverge. If each stamped <c>FillTriangle</c> itself, they would differ as soon as only
    ///   one side was touched.
    ///
    ///   Arrows are placed at the center of their own cell — just keeping a fixed distance from the divider would
    ///   crowd both toward the middle.
    /// </remarks>
    /// <param name="ARect">The actual area of the button. Pass a rectangle with the border inset already subtracted.</param>
    /// <param name="AColor">Arrow color.</param>
    /// <param name="ADividerColor">Color of the horizontal divider between up and down.</param>
    /// <param name="APPI">Current DPI.</param>
    procedure DrawSpinButtons(const ARect: TRect; AColor, ADividerColor: TColor; APPI: Integer);
    /// <summary>
    ///   Draws a focus indicator rectangle as a dotted line (Windows convention).
    /// </summary>
    /// <remarks>
    ///   Warning: with a solid line, a square solid line inside a rounded button looks like a separate box.
    ///   Windows marks focus with a dotted rectangle and uses the text color family, not the accent color — so as not
    ///   to confuse it with borders and accent lines. The caller just passes the text color.
    /// </remarks>
    /// <param name="ARect">Rectangle to draw the dotted line in (the caller has already applied the inset).</param>
    /// <param name="AColor">Dotted line color. Usually the control's text color.</param>
    /// <param name="AAlpha">Transparency (default 0.5 — subtle).</param>
    procedure DrawFocusRect(const ARect: TRect; AColor: TColor; AAlpha: Single = 0.5); override;
    /// <summary>Draws the pinned mark in the shape of a push pin (based on the center coordinates).</summary>
    /// <remarks>
    ///   A one-stroke drawing with head, neck, brim and needle — with one circle and one line it looks like a lollipop,
    ///   not a pin. Dimensions follow the scale (fixed at 96 DPI it shrinks to a dot at high scale).
    ///   <para>Warning: the caller decides the color — hard-coding something like red here would leave the theme.</para>
    /// </remarks>
    /// <param name="ACX">Horizontal center.</param>
    /// <param name="ACY">Vertical center.</param>
    /// <param name="AColor">Fill color. Usually of the <c>Theme('text.secondary')</c> family.</param>
    /// <param name="AAlpha">Transparency.</param>
    /// <param name="ASize">Side length (px). 0 means 12 at 96 DPI — the caller scales it up by DPI and passes it.</param>
    procedure DrawPin(ACX, ACY: Integer; AColor: TColor; AAlpha: Single = 1.0;
      ASize: Integer = 0; AHorizontal: Boolean = False);
    /// <summary>
    ///   Draws an asterisk (*) mark as shapes (based on the center coordinates, 3 crossing lines = 6 directions).
    ///   Shared for required-input marks and the like.
    /// </summary>
    procedure DrawAsterisk(ACX, ACY, ARadius: Integer; AColor: TColor; AAlpha: Single = 1.0; AThickness: Single = 1.2);

    { ---- App common drawing patterns (former SCGraphics helpers) ---- }
    /// <summary>
    ///   Draws a triangle arrow.
    /// </summary>
    procedure DrawArrow(ACX, ACY: Integer; ADir: TArrowDir; AColor: TColor; ASize: Integer = 4);
    /// <summary>
    ///   Draws a badge (small rounded rectangle + centered text).
    /// </summary>
    procedure DrawBadge(AX, AY: Integer; const AText: string; ABgColor: TColor; const AFont: string; ASize: Integer = 14; AFontSize: Integer = 6; AOutline: Boolean = False);
    /// <summary>
    ///   Draws a color indicator circle.
    /// </summary>
    procedure DrawColorDot(ACX, ACY, ARadius: Integer; AColor: TColor; ABorderColor: TColor = clNone);
    /// <summary>
    ///   Draws a selection/hover background as a rounded rectangle.
    /// </summary>
    procedure DrawSelectionBg(const ARect: TRect; ASelected, AHover: Boolean; AAccentColor, ABorderColor: TColor; ARadius: Integer = 3; ASelAlpha: Single = 0.35); overload;
    /// <summary>
    ///   Draws a selection/hover background — overload that takes hover as a strength (0~1).
    /// </summary>
    /// <param name="ARect">Rectangle to draw.</param>
    /// <param name="ASelected">Selection state. If True, only the selection background is drawn regardless of hover strength.</param>
    /// <param name="AHoverAlpha">Hover strength (0 = none, 1 = full). Pass the state transition progress as is.</param>
    /// <param name="AAccentColor">Selection background color.</param>
    /// <param name="ABorderColor">Hover background color.</param>
    /// <param name="ARadius">Corner radius.</param>
    /// <param name="ASelAlpha">
    ///   Opacity of the selection background. The default 0.35 is the value from when the accent (brand color) was laid
    ///   lightly. When passing an already light color such as the <c>selection</c> token, give 1.0 — otherwise it is
    ///   lightened twice and the selection is invisible.
    /// </param>
    procedure DrawSelectionBg(const ARect: TRect; ASelected: Boolean; AHoverAlpha: Single; AAccentColor, ABorderColor: TColor; ARadius: Integer = 3; ASelAlpha: Single = 0.35); overload;
    /// <summary>
    ///   Text drawing the filter-matching part in an emphasis color (matched part AHighlightColor, rest ANormalColor).
    /// </summary>
    procedure DrawHighlightedText(const AText, AFilter: string; AX, AY: Integer; ANormalColor, AHighlightColor: TColor);
    /// <summary>
    ///   Measures the width of a key cap (kbd) group. E.g. "Ctrl+S" → total width of 2 boxes.
    /// </summary>
    /// <param name="AHeight">Cap height (px). 0 means the default height (<see cref="KbdCapHeight"/>).
    ///   Warning: pass the same value as will be passed to <see cref="DrawKbdCap"/> so that measured and drawn widths
    ///   match.</param>
    function MeasureKbdCap(const AShortcut: string; AHeight: Integer = 0): Integer;
    /// <summary>
    ///   Draws a mkdocs Material style key cap group at the given position. Returns the drawn width.
    /// </summary>
    /// <param name="AHeight">
    ///   Cap height (px). 0 means the default height (<see cref="KbdCapHeight"/>) — menus and hints leave it empty.
    ///   <para>Warning: some places must fit the line height: the bookmark mark in the editor gutter has a line height
    ///   varying with font and zoom, and with a fixed cap size it becomes a small dot in the middle of the line the
    ///   more you zoom. Pass the line height in such places.</para>
    ///   <para>Warning: when a height is given, font size, side padding, corners and spacing scale with it — growing
    ///   only the height would leave the text swimming in the cap.</para>
    /// </param>
    function DrawKbdCap(AX, AY: Integer; const AShortcut: string; ATextColor, ABgColor, ABorderColor: TColor;
      AHeight: Integer = 0): Integer;

    { ---- Text ---- }
    /// <summary>Sets the font name, size (pt), bold and italic used for subsequent text drawing and measuring.</summary>
    procedure SetFont(const AFamily: string; ASize: Single; ABold: Boolean = False; AItalic: Boolean = False); override;
    /// <summary>
    ///   Applies the font set by the stylesheet. Later SetFont puts what is set here (empty font, negative size and -1
    ///   mean unset) ahead of the values the control gives — CSS font-* reaches every control without each having its
    ///   own code to read style fonts.
    /// </summary>
    procedure SetStyleFont(const AFamily: string; ASize: Single; ABold, AItalic: Integer; ABaseSize: Single = -1);
    /// <summary>
    ///   Changes the style font for just one part (header, cell and so on): only non-empty values override the current
    ///   ones, and PopStyleFont restores (up to four levels). After changing, the control must call SetFont again for
    ///   the new font to apply.
    /// </summary>
    procedure PushStyleFont(const AFamily: string; ASize: Single; ABold, AItalic: Integer);
    procedure PopStyleFont;
    /// <summary>Returns the font name set on the current canvas.</summary>
    function  FontFamily: string; override;
    /// <summary>Returns the font size set on the current canvas in points.</summary>
    function  FontSize: Single; override;
    /// <summary>Returns True if bold is on in the current font settings.</summary>
    function  FontBold: Boolean; override;
    /// <summary>Returns True if italic is on in the current font settings.</summary>
    function  FontItalic: Boolean; override;
    /// <summary>Scale used to convert font pt to pixels (default 96 = 96 DPI).</summary>
    /// <remarks>
    ///   Warning: without this only text does not follow DPI. Canvas coordinates are device pixels, so controls scale
    ///   them up with <c>Sc()</c>, but fonts convert the pt passed to <c>SetFont</c> into pixels here, so without
    ///   knowing the scale they are drawn at 96 DPI size — the box grows and the text does not.
    ///   <para>A control puts its <c>CurrentPPI</c> in <c>BeginD2DPaint</c>.
    ///   96 is 1x, so at 100% pt converts to px as is.</para>
    ///   <para>Warning: do not correct the font size for DPI by hand — it is multiplied once more here and becomes
    ///   twice as large.</para>
    /// </remarks>
    property PPI: Integer read FPPI write FPPI;
    /// <summary>Scales a 96 DPI logical value up to this canvas's scale.</summary>
    /// <remarks>
    ///   Warning: renderers (class functions) have no source of scale — they are not controls and cannot see
    ///   <c>CurrentPPI</c>, so margins, radii and line widths easily stay at 96 DPI values. The canvas knows the scale,
    ///   so take it from here.
    /// </remarks>
    /// <param name="AValue">Value at 96 DPI.</param>
    /// <returns>Pixel value at this canvas's scale.</returns>
    function ScaledPx(AValue: Integer): Integer;
    /// <summary>Key cap font size (pt) — with the app zoom applied.</summary>
    function KbdFontPt: Single;
    /// <summary>Height of one key cap (pixels) — with this canvas's scale applied.</summary>
    /// <remarks>
    ///   Warning: to center vertically you must ask for this value. A cap is drawn in <c>DrawKbdCap</c> by scaling a
    ///   96 DPI constant with <c>ScaledPx</c>, and a caller that rewrites the constant in its own file compares with
    ///   an unscaled value, so at high DPI the cap sits too high.
    /// </remarks>
    function KbdCapHeight: Integer;
    /// <summary>App zoom factor (1.0 = none). Multiplied only into <see cref="ScaledPx"/>.</summary>
    /// <remarks>
    ///   Warning: it is not multiplied into fonts — for zoom, VCL has already enlarged <c>Font.Height</c>, so the pt
    ///   arriving at <c>SetFont</c> is larger. Multiplying here again would double it. Only dimensions need scaling.
    /// </remarks>
    property Zoom: Single read FZoom write FZoom;
    /// <summary>Draws text. <c>&amp;</c> is interpreted as an accelerator mark, removed, and the next character is
    ///   underlined — because of this accelerator convention it remains a separate implementation from the
    ///   backend-neutral <c>DrawText</c> (float/ARGB, with alignment and rotation) overload.</summary>
    procedure DrawText(const AText: string; AX, AY: Integer; AColor: TColor; AAlpha: Single = 1.0); overload; override;
    /// <summary>Draws text inside a rectangle.</summary>
    /// <param name="AUnderline">Underline the whole text. Separate from the accelerator underline.</param>
    /// <param name="AStrikeOut">Strikeout the whole text.</param>
    procedure DrawTextRect(const ARect: TRect; const AText: string; AAlignment: TAlignment; AColor: TColor; AAlpha: Single = 1.0; APadding: Integer = 4; ATrimming: Boolean = True; AUnderline: Boolean = False; AStrikeOut: Boolean = False); override;
    /// <summary>
    ///   Like <see cref="DrawTextRect"/>, but highlights only the substrings matching <paramref name="AHighlight"/> in
    ///   another color and background (search result marking).
    /// </summary>
    /// <param name="ARect">Rectangle to draw in.</param>
    /// <param name="AText">Whole text.</param>
    /// <param name="AAlignment">Horizontal alignment.</param>
    /// <param name="AColor">Default text color.</param>
    /// <param name="AHighlight">Substring to highlight (case ignored). Normal rendering if empty.</param>
    /// <param name="AHighlightColor">Text color of matching parts.</param>
    /// <param name="AHighlightBg">Background color of matching parts. <c>clNone</c> paints no background.</param>
    /// <param name="AAlpha">Opacity.</param>
    /// <param name="APadding">Left and right inner padding.</param>
    /// <param name="ATrimming">Ellipsis (…) on overflow.</param>
    /// <remarks>
    ///   Warning: the text is not drawn in pieces several times — per-range formatting (<c>SetDrawingEffect</c>) is put
    ///   on one DirectWrite layout, and the background is painted on the rectangles <c>HitTestTextRange</c> returns.
    ///   Splitting would break kerning, alignment and ellipsis.
    ///   <para>Calls with highlighting do not use the layout cache — leaving range formatting on a cached layout would
    ///   color other cells with the same string too.</para>
    /// </remarks>
    procedure DrawTextRectHighlight(const ARect: TRect; const AText: string;
      AAlignment: TAlignment; AColor: TColor; const AHighlight: string;
      AHighlightColor: TColor; AHighlightBg: TColor = clNone; AAlpha: Single = 1.0;
      APadding: Integer = 4; ATrimming: Boolean = True);
    /// <summary>Measures the width of text with accelerator marks processed, in the current font. Includes trailing spaces and rounds up to whole pixels.</summary>
    function TextWidth(const AText: string): Integer; override;
    /// <summary>Returns the text layout height of the current font rounded up to whole pixels. An empty string is measured with <c>Wg</c>.</summary>
    /// <remarks>Warning: reuses the previous measurement while the cache for the same font is valid. Measure height by line count with <see cref="TextHeightForWidth"/>.</remarks>
    function TextHeight(const AText: string): Integer; override;
    /// <summary>
    ///   Returns the actual text height with word wrap applied within the given maximum width.
    ///   No cache — used for infrequent purposes such as header layout computation.
    /// </summary>
    /// <param name="AText">Text to measure</param>
    /// <param name="AMaxWidth">Maximum width of the text layout (pixels)</param>
    /// <returns>Text height with word wrap considered (pixels). 0 on failure</returns>
    function  TextHeightForWidth(const AText: string; AMaxWidth: Integer): Integer; override;

    { ---- Font metrics · hit testing ---- }
    /// <summary>
    ///   Returns the vertical metrics (px) of the current font. Scaled from the design unit values of
    ///   IDWriteFontFace.GetMetrics, so they do not depend on glyph content (stable, unlike measuring by laying out
    ///   'Ag'). Cached by font key.
    /// </summary>
    /// <returns>Vertical metrics of the current font (FontFamily/FontSize/FontBold/FontItalic). All fields 0 on failure.</returns>
    function GetFontMetrics: TFontMetrics; override;
    function  LeadingAbove(const AText: string): Single; override;
    procedure SetBoldWeight(AWeight: Integer); override;
    /// <summary>
    ///   Measures one line as DirectWrite places it with the current font: line height and from the top of the line to
    ///   the baseline (px). Same layout as DrawText and DrawTextRect use, so it matches where they draw (the designer
    ///   uses it to align text baselines). If AText is given, it is measured with that text — if some characters are
    ///   drawn with another font the baseline differs. Both 0 if it cannot be measured.
    /// </summary>
    procedure MeasureTextLine(out AHeight, ABaseline: Single; const AText: string = '');
    /// <summary>
    ///   Returns the caret/insert position corresponding to (AX, AY) in laid out text.
    ///   Warning: the return value is not "the index of the character hit" but "the insert position to put the caret" —
    ///   if the hit point is in the back half of a character (ATrailing=True), it returns a value already corrected
    ///   internally by +length to before the next character. Applying the common DirectWrite idiom
    ///   `pos := HitTestPoint(...); if trailing then Inc(pos, len);` to this API's result is a bug that skips a
    ///   character twice — ATrailing is for reference only and must not be applied to the return value again.
    ///   Warning: the index is a 0-based UTF-16 code unit (not the 1-based index of a Delphi string).
    ///   Warning: these coordinates are based on a hit-test-only layout built with LEADING/NEAR alignment and word
    ///   wrap. DrawTextRect applies paragraph alignment (CENTER), alignment (taLeftJustify etc.) and ellipsis trimming,
    ///   so what DrawTextRect drew may differ from this coordinate system.
    /// </summary>
    /// <param name="AText">Text to hit test.</param>
    /// <param name="AMaxWidth">Maximum layout width (px) — must equal the width used for drawing for coordinates to match.</param>
    /// <param name="AX">X coordinate relative to the layout origin (px).</param>
    /// <param name="AY">Y coordinate relative to the layout origin (px).</param>
    /// <param name="ATrailing">True if the hit point is in the back half of that character. Warning: informational —
    ///   already reflected in the return value, so the caller must not add it again.</param>
    /// <returns>
    ///   Caret/insert position (0-based, already +length corrected if the back half). -1 on failure.
    /// </returns>
    function HitTestPoint(const AText: string; AMaxWidth, AX, AY: Integer; out ATrailing: Boolean): Integer;
    /// <summary>
    ///   Returns the screen coordinates of a character index. Used for caret placement.
    ///   Warning: AIndex is a 0-based UTF-16 code unit (not the 1-based index of a Delphi string).
    ///   Warning: these coordinates are based on a hit-test-only layout built with LEADING/NEAR alignment and word
    ///   wrap (see HitTestPoint) — if alignment/trimming differs from what DrawTextRect drew, the coordinates are off
    ///   too.
    /// </summary>
    /// <param name="AText">Text to lay out.</param>
    /// <param name="AMaxWidth">Maximum layout width (px).</param>
    /// <param name="AIndex">0-based character index.</param>
    /// <param name="ATrailing">True for the trailing boundary of that character, False for the leading one.</param>
    /// <param name="APoint">Receives the coordinates of that position (relative to the layout origin, px).</param>
    /// <returns>Height of that line (px). 0 on failure.</returns>
    function HitTestTextPosition(const AText: string; AMaxWidth, AIndex: Integer; ATrailing: Boolean; out APoint: TPoint): Integer;
    /// <summary>
    ///   Returns the rectangles covering a text range (several if wrapped). Used to draw drag selection areas.
    ///   Warning: AStart is 1-based (same as a Delphi string index) — note it differs from the 0-based index of
    ///   HitTestPoint/HitTestTextPosition. Converted to 0-based internally before passing to DirectWrite.
    ///   Warning: these coordinates are based on a hit-test-only layout built with LEADING/NEAR alignment and word
    ///   wrap (see HitTestPoint) — if alignment/trimming differs from what DrawTextRect drew, the coordinates are off
    ///   too.
    /// </summary>
    /// <param name="AText">Text to lay out.</param>
    /// <param name="AMaxWidth">Maximum layout width (px).</param>
    /// <param name="AStart">Start position (1-based).</param>
    /// <param name="ALength">Number of characters.</param>
    /// <returns>Array of rectangles covering the range (relative to the layout origin, px). Empty array on failure.</returns>
    function GetTextRangeRects(const AText: string; AMaxWidth, AStart, ALength: Integer): TArray<TRect>;
    /// <summary>
    ///   Returns the width (px) of the first <c>ACount</c> code units of a string. Used to find the caret X or the left
    ///   and right ends of a selection background. Measured with the current font (<c>SetFont</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: the string is not cut and measured (<c>TextWidth(Copy(AText, 1, ACount))</c>).
    ///   Cutting gets three things wrong — (1) kerning breaks at the boundary so the sum of parts differs from the
    ///   whole, (2) it splits emoji (surrogate pairs), combining characters and ligatures in the middle, and (3) it
    ///   builds a new layout on every call. Here the layout of the one whole string is asked.
    ///   <para>Warning: it uses the same layout as <see cref="ColumnFromX"/>, so X→position→X round trips agree. If only
    ///   one side used hit testing, round trips would drift.</para>
    ///   <para>Warning: <c>ACount</c> is a 0-based count of UTF-16 code units (not a 1-based Delphi string index). Based
    ///   on a single line without line breaks.</para>
    /// </remarks>
    /// <param name="AText">The whole string to measure. Do not pass a cut one.</param>
    /// <param name="ACount">Number of code units from the start to count (0 returns 0).</param>
    /// <returns>X at that position (px). Falls back to prefix measurement if hit testing fails.</returns>
    function TextPrefixWidth(const AText: string; ACount: Integer): Single;
    /// <summary>
    ///   Returns the insert position corresponding to X (px) in a single-line string. Used to place the caret with the
    ///   mouse. Measured with the current font (<c>SetFont</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: the return value is not "the index of the character hit" but the insert position for the caret —
    ///   hitting the back half of a character points before the next one (already corrected).
    ///   <para>Warning: measuring the prefix width twice per character builds 2N layouts for one click and copies the
    ///   string O(n²). Here it is one hit test.</para>
    ///   <para>Warning: pairs with <see cref="TextPrefixWidth"/> — used together, round trips agree.</para>
    /// </remarks>
    /// <param name="AText">The whole single-line string.</param>
    /// <param name="AX">X coordinate with the string start as 0 (px).</param>
    /// <returns>0-based insert position (0 ~ Length(AText)).</returns>
    function ColumnFromX(const AText: string; AX: Single): Integer;

    { ---- Clipping ---- }
    /// <summary>
    ///   Pushes an axis-aligned rectangle clip. Closed with PopClip.
    ///   If there is no FTarget (device loss and so on) it does nothing but leaves a ckNone item on the stack to keep
    ///   the pairing with PopClip.
    /// </summary>
    /// <param name="ARect">Rectangle to clip to (pixels).</param>
    procedure PushClip(const ARect: TRect); overload;
    /// <summary>
    ///   Pushes a layer with a rounded rectangle mask + group opacity. Closed with PopClip.
    ///   With ARadius=0 and AOpacity>=1.0 it is automatically demoted to an axis-aligned clip (layers are expensive).
    /// </summary>
    /// <param name="ARect">Rounded rectangle area (pixels) that becomes the layer's mask.</param>
    /// <param name="ARadius">Corner radius (px). 0 is a right angle.</param>
    /// <param name="AOpacity">Opacity multiplied into everything drawn on this layer (0.0 ~ 1.0).</param>
    procedure PushLayer(const ARect: TRect; ARadius: Integer; AOpacity: Single = 1.0);
    /// <summary>Pushes a layer with an arbitrary geometry as mask. Closed with PopClip.</summary>
    /// <param name="AGeometry">Geometry to use as mask. Does nothing if nil.</param>
    /// <param name="AOpacity">Opacity multiplied into everything drawn on this layer (0.0 ~ 1.0).</param>
    procedure PushLayerGeometry(AGeometry: ID2D1PathGeometry; AOpacity: Single = 1.0);
    /// <summary>Pushes a layer with the current path buffer as mask. Closed with <c>PopClip</c>.</summary>
    /// <remarks>Warning: the backend-neutral name doing the same as <c>PushLayerGeometry(PathGeometry)</c>. Drawing
    ///   code that also goes to PDF and SVG, such as reports, calls this one — holding an <c>ID2D1PathGeometry</c>
    ///   would tie that code to D2D.</remarks>
    procedure PushClipPath; override;
    /// <summary>Rounded rectangle clip. Goes straight to <c>PushLayer</c> (does not touch the path buffer).</summary>
    procedure PushClipRoundRect(const ARect: TRectF; ARadius: Single); override;
    /// <summary>
    ///   Pushes a layer applying only group opacity without a mask. Closed with PopClip.
    ///   Used to fade all children at once (the result differs from multiplying individual alphas — overlapping shape
    ///   boundaries do not show through).
    /// </summary>
    /// <param name="AOpacity">Opacity multiplied into everything drawn on this layer (0.0 ~ 1.0).</param>
    procedure PushOpacity(AOpacity: Single); override;
    /// <summary>
    ///   Closes the innermost item pushed with PushClip/PushLayer/PushLayerGeometry/PushOpacity.
    ///   Calls the D2D Pop matching the kind (ckAxisAligned/ckLayer), and makes no D2D call for an item where the push
    ///   actually did nothing (ckNone).
    /// </summary>
    procedure PopClip; override;

    /// <summary>Clears the render target with the given <c>TColor</c>.</summary>
    procedure Clear(AColor: TColor); overload;

    { ---- Backend-neutral API (TCanvasBase implementation) ----
      Single coordinates, ARGB packed colors. The integer/TColor overloads above finally delegate here.
      Warning: note the delegation direction for DrawLine only — the integer version adds a 0.5px pixel center offset
      so that a 1px line does not spread over two rows before passing on. The float version uses coordinates as is
      (callers that already computed fractional coordinates, like charts, must not be shifted by half a pixel). }
    /// <summary>Clears the render target with the given ARGB color.</summary>
    /// <remarks>Warning: even if <c>GlobalAlpha</c> is less than 1, <c>FadeBaseColor</c> must be set to blend the background color and reflect the fade.</remarks>
    procedure Clear(const AColor: TColorArgb); overload; override;
    /// <summary>Fills the inside of a rectangle given in float coordinates with an ARGB color.</summary>
    procedure FillRect(const ARect: TRectF; const AColor: TColorArgb); overload; override;
    /// <summary>Draws a border of the given width with the float coordinate rectangle boundary as the stroke center.</summary>
    procedure StrokeRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single); override;
    /// <summary>Draws a line joining two given float coordinates without half-pixel correction.</summary>
    procedure DrawLine(AX1, AY1, AX2, AY2: Single; const AColor: TColorArgb; AWidth: Single); overload; override;
    /// <summary>Fills the inside of a circle defined by a float center and radius with an ARGB color.</summary>
    procedure FillCircle(ACX, ACY, AR: Single; const AColor: TColorArgb); overload; override;
    /// <summary>Draws a border with the float coordinate rectangle boundary as the stroke center, like <see cref="StrokeRect"/>.</summary>
    procedure DrawRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single = 1.0); overload; override;
    /// <summary>Applies the same radius at all four corners of a float coordinate rectangle and fills the inside with an ARGB color.</summary>
    procedure FillRoundRect(const ARect: TRectF; ARadius: Single; const AColor: TColorArgb); overload; override;
    /// <summary>Makes a rounded path from the given float coordinates and corner radius and draws a stroke centered on it.</summary>
    procedure DrawRoundRectOutline(const ARect: TRectF; ARadius: Single; const AColor: TColorArgb;
      AWidth: Single = 1.0); overload; override;
    /// <summary>Fills the inside of the ellipse inscribed in a float coordinate rectangle with an ARGB color.</summary>
    procedure FillEllipse(const ARect: TRectF; const AColor: TColorArgb); overload; override;
    /// <summary>Draws with the boundary of the ellipse inscribed in a float coordinate rectangle as the stroke center.</summary>
    procedure DrawEllipse(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single = 1.0); overload; override;
    /// <summary>Fills a rectangle with a linear gradient of two ARGB colors. Vertical goes top to bottom, horizontal left to right.</summary>
    procedure FillRectGradient(const ARect: TRectF; const AColor1, AColor2: TColorArgb; AVertical: Boolean = True); override;
    /// <summary>Fills the current path with a two-color linear gradient along the vertical or horizontal axis computed from <c>ABounds</c>.</summary>
    procedure FillPathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF; AVertical: Boolean = True); override;
    /// <summary>Empties the accumulated path commands, ready to record a new path.</summary>
    procedure BeginPath; override;
    /// <summary>Starts a new subpath at the given coordinates. The subpath in progress ends open.</summary>
    procedure MoveTo(AX, AY: Single); override;
    /// <summary>Adds a straight line from the end of the subpath in progress to the given coordinates.</summary>
    procedure LineTo(AX, AY: Single); override;
    /// <summary>Adds a cubic Bezier curve with two control points from the end of the subpath in progress to the given coordinates.</summary>
    procedure BezierTo(ACX1, ACY1, ACX2, ACY2, AX, AY: Single); override;
    /// <summary>Adds an arc defined by center and radius. Angles are radians, 0 is to the right, a positive sweep is clockwise.</summary>
    /// <remarks>Warning: if a subpath is open, a line from the current end point to the arc start is added too.</remarks>
    procedure PathArc(ACx, ACy, AR: Single; AStartRad, ASweepRad: Single); override;
    /// <summary>Closes the subpath in progress by joining its end point to its start point.</summary>
    procedure ClosePath; override;
    /// <summary>Fills the inside of the recorded path with the given ARGB color. The path commands stay in the buffer.</summary>
    procedure FillPath(const AColor: TColorArgb); override;
    /// <summary>Draws a solid line along the recorded path with the given ARGB color and width.</summary>
    procedure StrokePath(const AColor: TColorArgb; AWidth: Single); override;
    /// <summary>Strokes the current path with the given width, interpolating two colors along the vertical or horizontal axis computed from <c>ABounds</c>.</summary>
    procedure StrokePathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF; AVertical: Boolean; AWidth: Single); override;
    /// <summary>Draws the current path with a fixed pattern. <c>ADotted</c> True is dotted, False dashed.</summary>
    procedure StrokePathDashed(const AColor: TColorArgb; AWidth: Single; ADotted: Boolean); override;
    /// <summary>Draws the buffered path with an arbitrary stroke style (dash array, caps, joins).
    /// For places where the two fixed patterns of StrokePathDashed are not enough (report frames and so on).</summary>
    procedure StrokePathEx(const AColor: TColorArgb; AWidth: Single; const AStroke: TStrokeStyle); override;
    /// <summary>Returns the buffered path (BeginPath..ClosePath) as geometry without drawing —
    /// used for PushLayerGeometry (arbitrary shape clip), FillGeometry and so on. The path buffer is not consumed.</summary>
    function  PathGeometry: ID2D1PathGeometry;
    /// <summary>Measures the width and height of text in float pixels with the current font. The width does not include trailing spaces.</summary>
    function  MeasureText(const AText: string): TSizeF; override;
    /// <summary>Measures the cumulative width per character at once with a single DirectWrite layout.</summary>
    /// <remarks>The base implementation (measuring while cutting from the front) is quadratic in the number of
    ///   characters. Here the layout is built only once and the trailing edge coordinate is asked per character,
    ///   filling it in <c>O(n)</c>.</remarks>
    function  MeasureCharWidths(const AText: string): TArray<Single>; override;
    /// <summary>Draws text horizontally aligned relative to the given coordinates, and if there is a rotation angle (degrees), rotates around that point rounded.</summary>
    /// <remarks><c>&amp;</c> is drawn as a character, not interpreted as an accelerator mark.</remarks>
    procedure DrawText(const AText: string; AX, AY: Single; const AColor: TColorArgb; AAlign: TAlignment = taLeftJustify; AAngle: Single = 0); overload; override;
    /// <summary>Restricts the drawing area to an axis-aligned rectangle in float coordinates. Released with <see cref="PopClip"/>.</summary>
    procedure PushClip(const ARect: TRectF); overload; override;
    /// <summary>Copies the input pixels to premultiplied-alpha BGRA32, registers them and returns an image handle.</summary>
    /// <param name="AStride">Byte distance from the start of one row to the start of the next in the source.</param>
    /// <remarks>Warning: give already premultiplied BGRA32 as <c>scpfPBgra32</c>. Passing it as <c>scpfBgra32</c> multiplies alpha again and darkens translucent parts.</remarks>
    /// <returns>Handle of the registered image. 0 if the size is 0 or less or the pixel pointer is nil.</returns>
    function  CreateImage(AWidth, AHeight: Integer; APixels: PByte; AStride: Integer;
      AFormat: TCanvasPixelFormat): TCanvasImage; override;
    /// <summary>Draws a registered image at the size of the given rectangle with opacity applied. The bitmap is remade when the render target changes.</summary>
    /// <param name="ASmooth">True uses linear interpolation, False nearest neighbor.</param>
    procedure DrawImage(AImage: TCanvasImage; const ARect: TRectF;
      AOpacity: Single = 1.0; ASmooth: Boolean = True); override;
    /// <summary>Releases the pixels and bitmap of the image handle. Other image handles remain.</summary>
    procedure ReleaseImage(AImage: TCanvasImage); override;
    /// <summary>Reads a pixel array as a horizontal by vertical grid and draws it fitted to the given rectangle.</summary>
    /// <remarks>Warning: translucent pixels must have RGB already premultiplied by alpha.</remarks>
    procedure DrawPixels(const ARect: TRectF; const ARgba: TArray<TColorArgb>; AGridW, AGridH: Integer; ASmooth: Boolean); override;

    /// <summary>
    ///   Draws an ID2D1PathGeometry with a fill color.
    /// </summary>
    procedure FillGeometry(AGeometry: ID2D1PathGeometry; AColor: TColor; AAlpha: Single = 1.0);
    /// <summary>
    ///   Draws an ID2D1PathGeometry as a stroke.
    /// </summary>
    procedure DrawGeometry(AGeometry: ID2D1PathGeometry; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0);
    /// <summary>Makes a geometry from SVG path text (the <c>d</c> attribute). This unit reads it itself without an external DLL.</summary>
    /// <param name="APathData">Path commands (M L H V C S Q T A Z, both cases).</param>
    /// <returns>Geometry. nil if it could not be read.</returns>
    /// <remarks>
    ///   Fill rule is nonzero (holes in icons are punched with subpaths in the opposite direction).
    ///   The geometry is not bound to a device — make it once and use it on any canvas, even after the device changes.
    /// </remarks>
    class function CreateSvgPathGeometry(const APathData: string): ID2D1PathGeometry; static;
    /// <summary>Draws an SVG path geometry in view box coordinates fitted to the target rectangle (as vectors — not baked).</summary>
    /// <param name="AGeometry">Geometry made by <see cref="CreateSvgPathGeometry"/>.</param>
    /// <param name="ARect">Where to draw.</param>
    /// <param name="AViewBoxW">View box width.</param>
    /// <param name="AViewBoxH">View box height.</param>
    /// <param name="AStrokeWidth">0 fills; greater strokes lines of that width (view box units).</param>
    /// <param name="AColor">Color.</param>
    /// <param name="AAlpha">Opacity.</param>
    procedure DrawSvgPathGeometry(AGeometry: ID2D1PathGeometry; const ARect: TRectF;
      AViewBoxW, AViewBoxH, AStrokeWidth: Single; AColor: TColor; AAlpha: Single = 1.0);
    /// <summary>Strokes a geometry with dash/cap/join specified.</summary>
    /// <param name="AStroke">Stroke style holding dash pattern, cap, join and so on (created with <c>SolidStroke</c>/<c>DashStroke</c>).</param>
    procedure DrawGeometryEx(AGeometry: ID2D1PathGeometry; AColor: TColor;
      const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0);
    /// <summary>
    ///   Draws a cubic Bezier curve.
    /// </summary>
    /// <param name="AX1">
    ///   Start point X
    /// </param>
    /// <param name="AY1">
    ///   Start point Y
    /// </param>
    /// <param name="ACX1">
    ///   Control point 1 X
    /// </param>
    /// <param name="ACY1">
    ///   Control point 1 Y
    /// </param>
    /// <param name="ACX2">
    ///   Control point 2 X
    /// </param>
    /// <param name="ACY2">
    ///   Control point 2 Y
    /// </param>
    /// <param name="AX2">
    ///   End point X
    /// </param>
    /// <param name="AY2">
    ///   End point Y
    /// </param>
    procedure DrawBezier(AX1, AY1, ACX1, ACY1, ACX2, ACY2, AX2, AY2: Single; AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0);

    /// <summary>
    ///   Sets the transform matrix.
    /// </summary>
    /// <remarks>
    ///   This method overwrites the current transform — even pushed transforms are gone.
    ///   If transforms must be nested, as with rotated text or chart axis labels, use pairs of
    ///   <see cref="PushTransform"/> / <see cref="TranslateBy"/> / <see cref="ScaleBy"/> /
    ///   <see cref="RotateAround"/> and <see cref="PopTransform"/>. Nesting SetTransform calls (e.g. SetTransform
    ///   again inside a translation) discards the outer transform and draws other than intended.
    /// </remarks>
    procedure SetTransform(const AMatrix: TD2D1Matrix3x2F);
    /// <summary>
    ///   Resets the transform matrix to identity.
    /// </summary>
    /// <remarks>
    ///   Like SetTransform it overwrites the current transform — all transforms accumulated with PushTransform are
    ///   gone. To undo just one of nested transforms use <see cref="PopTransform"/>. It also empties the transform
    ///   stack — otherwise a later PopTransform would put the pre-reset outer matrix back on the screen just returned
    ///   to identity.
    /// </remarks>
    procedure ResetTransform;
    /// <summary>Multiplies AMatrix into the current transform and pushes (nesting, not overwriting). Undone with PopTransform.</summary>
    /// <param name="AMatrix">Matrix applied inside the current transform (local coordinate system). Later drawing
    ///   is in a coordinate system where this matrix is applied and then the existing transform.</param>
    procedure PushTransform(const AMatrix: TD2D1Matrix3x2F); overload;
    /// <summary>Pushes a backend-neutral matrix (<c>TCanvasBase</c> contract).</summary>
    procedure PushTransform(const AMatrix: TMatrix); overload; override;
    /// <summary>Undoes the transform pushed by the most recent PushTransform (or TranslateBy/ScaleBy/RotateAround).</summary>
    procedure PopTransform; override;

    { Warning: RotateAround, TranslateBy and ScaleBy are not placed here — all are one line of PushTransform, so
      TCanvasBase's are used as is. With two copies, a day comes when only one is fixed. }

    /// <summary>
    ///   Decodes an image file (PNG/JPG/BMP/GIF etc.) with WIC and creates a D2D bitmap.
    ///   nil on failure. The caller is advised to cache and reuse the result (do not create every frame).
    /// </summary>
    /// <remarks>
    ///   Warning: bitmaps made by CreateBitmapFrom{File,Bytes,Stream} reference the WIC source chain
    ///   (decoder→IStream/file) lazily — screen and offscreen drawing use only the GPU copy made at creation, but XPS
    ///   vector printing (ID2D1PrintControl.AddPage) re-encodes from the original WIC source for print fidelity. If the
    ///   original stream/bytes are freed and this bitmap is on a print command list, AddPage dies with
    ///   0x80030009 (STG_E_INVALIDPOINTER).
    ///   For bitmaps that go into print, use the DecodeImageToBuffer + CreateBitmapFromBuffer path (cuts the chain
    ///   with CPU pixels).
    /// </remarks>
    function CreateBitmapFromFile(const APath: string): ID2D1Bitmap;
    /// <summary>Decodes image bytes in memory (PNG/JPG/…) with WIC into a D2D bitmap. nil on failure.</summary>
    /// <param name="ABytes">Image file bytes to decode (a WIC supported format such as PNG/JPG/BMP/GIF).</param>
    /// <returns>The created ID2D1Bitmap. nil on failure.</returns>
    function  CreateBitmapFromBytes(const ABytes: TBytes): ID2D1Bitmap;
    /// <summary>Decodes a stream's image with WIC into a D2D bitmap. nil on failure.</summary>
    /// <param name="AStream">Image stream to decode. Its Position is rewound to 0 internally.</param>
    /// <returns>The created ID2D1Bitmap. nil on failure.</returns>
    function  CreateBitmapFromStream(AStream: TStream): ID2D1Bitmap;
    /// <summary>Decodes an image of an RCDATA resource into a D2D bitmap. nil on failure.</summary>
    /// <param name="AResName">Resource name registered as RT_RCDATA.</param>
    /// <returns>The created ID2D1Bitmap. nil on failure.</returns>
    function  CreateBitmapFromResource(const AResName: string): ID2D1Bitmap;
    /// <summary>
    ///   Fills a rectangle by tiling a bitmap (pattern background, background-repeat).
    ///   The tile origin is the top left of the rectangle.
    /// </summary>
    /// <param name="ARect">Rectangle to fill. Its origin is the tile origin.</param>
    /// <param name="ABitmap">Bitmap to repeat as tiles.</param>
    /// <param name="AExtendX">Handling outside the X boundary (default beWrap).</param>
    /// <param name="AExtendY">Handling outside the Y boundary (default beWrap).</param>
    /// <param name="AAlpha">Alpha applied to the whole brush (0.0~1.0).</param>
    procedure FillRectBitmap(const ARect: TRect; ABitmap: ID2D1Bitmap; AExtendX: TBitmapExtend = beWrap; AExtendY: TBitmapExtend = beWrap; AAlpha: Single = 1.0);
    /// <summary>
    ///   Scales a bitmap to ATile's size and tiles ARect with the phase aligned to ATile's top left (for
    ///   background-repeat with background-size). FillRectBitmap uses the bitmap's natural size as the tile period,
    ///   while this method takes ATile.Width/Height as the actual tile size, first applying
    ///   Scale(ATile.Width/source width, ATile.Height/source height) to the brush transform and then
    ///   Translation(ATile.Left, ATile.Top) — WRAP extension is periodic in brush coordinates (= the bitmap's
    ///   pre-scale pixel space), so after scaling the period is exactly ATile.Width/Height. ATile's coordinates just
    ///   need to be the real phase reference (e.g. origin_box), and ARect (the fill rectangle) need not be shifted to
    ///   that phase beforehand — WRAP gives the same result at any multiple away.
    /// </summary>
    /// <param name="ARect">Rectangle to fill.</param>
    /// <param name="ABitmap">Source bitmap to repeat (natural size, before scaling).</param>
    /// <param name="ATile">Tile phase reference (Left/Top) and size to actually draw (Width/Height).</param>
    /// <param name="AExtendX">Handling outside the X boundary (default beWrap).</param>
    /// <param name="AExtendY">Handling outside the Y boundary (default beWrap).</param>
    /// <param name="AAlpha">Alpha applied to the whole brush (0.0~1.0).</param>
    procedure FillRectBitmapTiled(const ARect: TRect; ABitmap: ID2D1Bitmap; const ATile: TRect; AExtendX: TBitmapExtend = beWrap; AExtendY: TBitmapExtend = beWrap; AAlpha: Single = 1.0);
    /// <summary>
    ///   Converts an HICON to a D2D bitmap with WIC.
    ///   Returns nil if AIcon=0 or the RenderTarget is not initialized.
    ///   nil on failure. The caller is advised to cache and reuse the result.
    /// </summary>
    /// <param name="AIcon">HICON handle to convert. 0 returns nil.</param>
    /// <returns>The created ID2D1Bitmap. nil on failure.</returns>
    function CreateBitmapFromHIcon(AIcon: HICON): ID2D1Bitmap;
    /// <summary>
    ///   Creates a D2D bitmap from an ARGB8888 premultiplied buffer.
    ///   stride = AWidth * 4. Pixel format is DXGI_FORMAT_B8G8R8A8_UNORM premultiplied.
    ///   nil on failure (including uninitialized RenderTarget, nil buffer, size 0).
    /// </summary>
    /// <param name="ABuffer">Pointer to the ARGB8888 premultiplied pixel array</param>
    /// <param name="AWidth">Bitmap width (pixels)</param>
    /// <param name="AHeight">Bitmap height (pixels)</param>
    /// <returns>The created ID2D1Bitmap. nil on failure.</returns>
    function  CreateBitmapFromBuffer(ABuffer: PCardinal; AWidth, AHeight: Integer): ID2D1Bitmap;
    /// <summary>
    ///   Draws a D2D bitmap scaled into the target rectangle.
    /// </summary>
    /// <param name="ABitmap">Bitmap to draw. Does nothing if <c>nil</c>.</param>
    /// <param name="ADest">Position and size to draw.</param>
    /// <param name="AAlpha">Opacity. 0.0 (transparent) ~ 1.0 (opaque).</param>
    /// <param name="AQuality">Interpolation quality. Omitted is <c>bqLinear</c> — the same behavior as now.</param>
    /// <remarks>
    ///   Warning: it is promoted to <c>ID2D1DeviceContext</c> only when above <c>bqLinear</c>. Where promotion is not
    ///   possible (D2D 1.1 not supported) it silently draws linearly — better than the picture disappearing, and
    ///   quality is visible anyway, so the caller can judge.
    /// </remarks>
    procedure DrawBitmap(ABitmap: ID2D1Bitmap; const ADest: TRect; AAlpha: Single = 1.0;
      AQuality: TBitmapQuality = bqLinear); overload;
    /// <summary>
    ///   Draws a VCL <c>TBitmap</c> scaled into the target rectangle — the bridge for putting GDI-made pictures on a
    ///   D2D surface.
    /// </summary>
    /// <param name="ABitmap">Bitmap to draw. Does nothing if <c>nil</c> or size 0.</param>
    /// <param name="ADest">Position and size to draw (client coordinates).</param>
    /// <param name="ASmooth">Whether to interpolate when scaling. <c>False</c> keeps dots crisp.</param>
    /// <remarks>
    ///   <para>Warning: do not call every frame. Pixels are copied line by line, so it is expensive for large
    ///   pictures. Call only when the source changes, and have the caller cache if the result is needed.</para>
    ///   <para>Warning: alpha is forced to filled. The fourth byte of a <c>pf32bit</c> bitmap often stays <c>0</c> in
    ///   VCL drawing paths, and left as is it reads as fully transparent and the whole picture disappears. So this
    ///   function draws opaque.</para>
    ///   <para>If the source is not <c>pf32bit</c> a 32-bit copy is made internally — the <c>PixelFormat</c> of the
    ///   passed bitmap does not change.</para>
    ///   <para>Warning: it overrides the base method of the same name — this side uses <c>DrawPixels</c> (bitmap
    ///   upload). The base also considers document backends, so it uses the handle path.</para>
    /// </remarks>
    procedure DrawBitmap(ABitmap: Vcl.Graphics.TBitmap; const ADest: TRect;
      ASmooth: Boolean = True); overload; override;
    /// <summary>
    ///   Draws a VCL bitmap preserving the alpha channel. Reads the fourth byte of pf32bit as straight alpha,
    ///   premultiplies and composites — for bitmaps carrying alpha, such as stamp and signature images moved from PNG.
    /// </summary>
    /// <remarks>
    ///   Warning: pixels VCL drew with GDI often stay with alpha 0 — sending such a bitmap here makes it all
    ///   transparent and nothing appears. Use only on bitmaps whose alpha was actually filled; if unsure, use
    ///   DrawBitmap (alpha forced opaque).
    /// </remarks>
    procedure DrawBitmapAlpha(ABitmap: Vcl.Graphics.TBitmap; const ADest: TRect;
      ASmooth: Boolean = True); override;
    /// <summary>
    ///   Registers a VCL bitmap once and draws it repeatedly with <see cref="DrawImage"/>.
    /// </summary>
    /// <param name="ABitmap">Bitmap to register. Its content is copied at registration time.</param>
    /// <param name="AHasAlpha"><c>True</c> if the fourth byte is real alpha.</param>
    /// <returns>Picture handle. <c>0</c> on failure. When done, <see cref="ReleaseImage"/>.</returns>
    /// <remarks>
    ///   <para>Warning: use it when the same picture is drawn repeatedly. <see cref="DrawBitmap"/> normalizes pixels
    ///   and builds a new D2D bitmap on every call — for pictures whose content does not change, such as icons,
    ///   backgrounds and logos, that cost is paid every frame. Registered here, the cost is 0 from the second time,
    ///   and when the target changes (device loss, offscreen) the slot remakes it by itself.</para>
    ///   <para>Warning: why it does not cache automatically — <c>TBitmap</c> does not tell whether its content changed.
    ///   Caching by pointer would leave a picture someone redrew through <c>Canvas</c> in its old look, and that
    ///   defect is reported as "sometimes the screen does not change". When content changes, the caller releases and
    ///   registers again.</para>
    /// </remarks>
    function  CreateImageFromBitmap(ABitmap: Vcl.Graphics.TBitmap;
      AHasAlpha: Boolean = False): TCanvasImage;
    /// <summary>
    ///   Draws a <c>TPixelBuffer</c> without copying.
    /// </summary>
    /// <param name="ABuffer">Buffer to draw (BGRA8, top-down).</param>
    /// <param name="ADest">Where to place it.</param>
    /// <param name="AHasAlpha"><c>True</c> if alpha is premultiplied. Otherwise alpha is ignored.</param>
    /// <param name="ASmooth">Smooth when scaling.</param>
    /// <remarks>
    ///   Warning: there is no intermediate array allocation and row moving that the <c>TBitmap</c> version paid for —
    ///   the buffer is already in the shape D2D wants. But the GPU upload remains. If the same picture is drawn
    ///   repeatedly, <see cref="CreateImage"/> + <see cref="DrawImage"/> is much better than this.
    /// </remarks>
    procedure DrawBuffer(ABuffer: TPixelBuffer; const ADest: TRect;
      AHasAlpha: Boolean = False; ASmooth: Boolean = True);
    /// <summary>
    ///   Pixel size (width, height) of a D2D bitmap. (0,0) if the bitmap is nil.
    /// </summary>
    function BitmapSize(ABitmap: ID2D1Bitmap): TSize;

    /// <summary>
    ///   Draws a blurred drop shadow of a rounded rectangle. The result bitmap is cached by
    ///   (size, radius, blur, color, alpha), so it is not rebaked every frame. Where ID2D1DeviceContext cannot be
    ///   obtained (D2D 1.1 not supported) it falls back automatically to a multi-pass approximation (logged once).
    /// </summary>
    /// <param name="ARect">Rectangle of the source shape casting the shadow (the card body).</param>
    /// <param name="ARadius">Corner radius (px).</param>
    /// <param name="ABlur">Gaussian standard deviation (px). 0 or less is a solid rectangle without blur.</param>
    /// <param name="AOffsetX">Shadow X offset (px).</param>
    /// <param name="AOffsetY">Shadow Y offset (px).</param>
    /// <param name="AColor">Shadow color.</param>
    /// <param name="AAlpha">Shadow alpha (0.0~1.0).</param>
    procedure DrawShadow(const ARect: TRect; ARadius: Integer; ABlur: Single; AOffsetX, AOffsetY: Integer; AColor: TColor; AAlpha: Single = 0.35);

    /// <summary>
    ///   Rasterizes an SVG XML string at ASize×ASize and draws it at (AX,AY) (RenderSvgToBuffer, cached per size and
    ///   document).
    /// </summary>
    procedure DrawSvg(const ASvgXml: string; AX, AY, ASize: Integer; AAlpha: Single = 1.0); overload;
    /// <summary>Draws an SVG XML string fitted to the target rectangle (square reference size = the shorter side).</summary>
    procedure DrawSvg(const ASvgXml: string; const ADest: TRect; AAlpha: Single = 1.0); overload;
    /// <summary>Reads and draws an .svg file. (A separate name, since the signature clashes with the XML string one and cannot overload.)</summary>
    procedure DrawSvgFile(const AFileName: string; AX, AY, ASize: Integer; AAlpha: Single = 1.0);
    /// <summary>Reads and draws an RCDATA resource (SVG). AResName = resource name.</summary>
    procedure DrawSvgResource(const AResName: string; AX, AY, ASize: Integer; AAlpha: Single = 1.0);

    /// <summary>
    ///   [Direct2D native] Creates an ID2D1SvgDocument from SVG XML (GPU vectors).
    ///   If the caller caches the returned document and draws it repeatedly with DrawSvgImage, it is efficient on the
    ///   GPU. What D2D does not know is converted into forms System.Svg knows before passing (see RenderSvgToBuffer).
    /// </summary>
    /// <returns>ID2D1SvgDocument (IUnknown). nil on failure.</returns>
    function CreateSvgDocumentFromXml(const ASvgXml: string; AWidth, AHeight: Single): IUnknown;
    /// <summary>[Direct2D native] Draws a document made by CreateSvgDocumentFromXml at (AX,AY) with size ASize.</summary>
    procedure DrawSvgImage(ASvgDoc: IUnknown; AX, AY, ASize: Integer);

    /// <summary>Returns the shared single-threaded Direct2D factory, initialized when needed.</summary>
    /// <returns>Shared <c>ID2D1Factory</c>. nil if it could not be created.</returns>
    class function D2DFactory: ID2D1Factory;

    /// <summary>Returns the process-shared DirectWrite factory.</summary>
    /// <returns>Shared <c>IDWriteFactory</c>. nil if it could not be created.</returns>
    /// <remarks>
    ///   Used by places that must create text formats and layouts directly without going through a canvas.
    ///   Warning: do not create a separate factory — the same factory as the text this canvas draws must be used, so
    ///   that font collections are loaded only once and measured and drawn values do not diverge.
    ///   Warning: do not release it — this unit releases it when the process ends.
    /// </remarks>
    class function DWriteFactory: IDWriteFactory;

    /// <summary>
    ///   Switches to an offscreen render target. All later drawing goes not to the screen but to a transparent bitmap
    ///   of size AWidth×AHeight. Must be closed with EndOffscreen. Nested calls are not allowed (returns False).
    /// </summary>
    /// <returns>Whether switching succeeded. If False, EndOffscreen must not be called.</returns>
    function  BeginOffscreen(AWidth, AHeight: Integer): Boolean;
    /// <summary>Closes offscreen and returns the drawn bitmap. nil on failure.</summary>
    function  EndOffscreen: ID2D1Bitmap;
    /// <summary>
    ///   Convenience wrapper around BeginOffscreen/EndOffscreen. Even if ADrawProc raises, the render target stack is
    ///   restored, but the exception itself is not swallowed and propagates to the caller of this method (only the
    ///   stack is restored with finally; nothing is hidden with except).
    /// </summary>
    /// <param name="ADrawProc">Code to draw offscreen. This canvas is passed as argument.</param>
    /// <returns>The drawn bitmap. nil on failure.</returns>
    /// <exception cref="Exception">The exception ADrawProc raised propagates as is.</exception>
    function  SnapshotToBitmap(AWidth, AHeight: Integer; const ADrawProc: TProc<TD2DCanvas>): ID2D1Bitmap;
    /// <summary>
    ///   Reads the pixels of a D2D bitmap into CPU memory (BGRA premultiplied, stride = AWidth*4).
    ///   False if ID2D1DeviceContext cannot be obtained.
    ///   Warning: <c>ID2D1Bitmap1.Map</c> is not valid between BeginDraw/EndDraw (while drawing) — the caller must
    ///   read only after EndDraw (or EndOffscreen).
    /// </summary>
    function  BitmapToBuffer(ABitmap: ID2D1Bitmap; out ABuffer: TArray<Cardinal>; out AWidth, AHeight: Integer): Boolean;

    /// <summary>Shape antialiasing mode. aaAliased makes 1px grid lines and axis lines sharp.</summary>
    property AntialiasMode: TAntialias read FAntialiasMode write SetAntialiasMode;
    /// <summary>
    ///   Text antialiasing mode. When drawing text on a transparent background (offscreen), use taGrayscale —
    ///   ClearType leaves color fringes on transparent backgrounds.
    ///   BeginOffscreen changes this to taGrayscale automatically and EndOffscreen restores it.
    /// </summary>
    property TextAntialiasMode: TTextAntialias read FTextAntialiasMode write SetTextAntialiasMode;
    /// <summary>Number of times blur bitmaps (shadow, text glow) have been baked so far. If unchanged, it came from the cache.</summary>
    property BlurBakes: Cardinal read FBlurBakes;
    /// <summary>Number of remembered blur bitmaps (at most <c>TBlurCache.MAX_COUNT</c>).</summary>
    property BlurCacheCount: Integer read GetBlurCacheCount;
    /// <summary>Size of remembered blur bitmaps (at most <c>TBlurCache.MAX_BYTES</c>; if one exceeds it, that one).</summary>
    property BlurCacheBytes: Int64 read GetBlurCacheBytes;
    /// <summary>Render target drawing goes to now (screen or offscreen).</summary>
    property CurrentTarget: ID2D1RenderTarget read GetCurrentTarget;
    /// <summary>Primary render target of this canvas (screen, window, bitmap or print surface). <c>nil</c> if none yet.</summary>
    /// <remarks>
    ///   Warning: it is not <c>ID2D1DCRenderTarget</c> (DC canvas only) — on a window render target
    ///   (<c>TD2DHwndCanvas</c>) and a bitmap canvas it is not <c>nil</c> either.
    ///   Even with offscreen open, this is the primary surface (where drawing goes now is
    ///   <see cref="CurrentTarget"/>).
    /// </remarks>
    property RenderTarget: ID2D1RenderTarget read GetRenderTarget;
  end;

  /// <summary>
  ///   DirectWrite rich text layout wrapper — per-run (character range) font, size, weight, underline, color, letter
  ///   spacing, line spacing, alignment (including justify), RTL, line metrics and hit testing.
  ///   For places that need finer control than the TD2DCanvas.DrawText family (report engine text and so on).
  /// </summary>
  /// <remarks>
  ///   <para>Measuring (Size/LineMetrics/HitTest…) is possible without a canvas (global DWrite factory).
  ///   Drawing is with DrawTo — run colors are applied then with the brushes of the target canvas.</para>
  ///   <para>Warning: bold in TD2DCanvas.SetFont is SemiBold(600) to fit the UI type ramp, but this class uses AWeight
  ///   as is (usually 700) — real Bold is right for document rendering.</para>
  ///   <para>Coordinates and sizes are 96 DPI logical px, font sizes pt (×96/72 internally).</para>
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
    { Value the non-D2D canvas fallback passes to SetFont again — the layout exists only inside IDWrite. }
    FFamily: string;
    FSizePt: Single;
    FBold: Boolean;
    FItalic: Boolean;
    function  GetIsValid: Boolean;
    function  Range(AStart, ALength: Integer): TDwriteTextRange;
  public
    /// <summary>Makes a layout from text and default formatting. Width and height start unlimited, so if wrapping is
    /// needed call SetMaxSize + SetWordWrap afterwards.</summary>
    /// <param name="AWeight">DWrite font weight (100~950). 400=Normal, 700=Bold.</param>
    /// <param name="ALocale">A locale name ('ja-JP'); empty is <see cref="TextLocale"/>.</param>
    constructor Create(const AText, AFamily: string; ASizePt: Single;
      AWeight: Integer = 400; AItalic: Boolean = False; const ALocale: string = '');
    /// <summary>Draws the layout on a canvas. Run colors (SetRunColor) are applied at this point.</summary>
    procedure DrawTo(ACanvas: TD2DCanvas; AX, AY: Single; const AColor: TColorArgb); overload;
    /// <summary>
    ///   Backend-neutral version — draws on any canvas (including PDF and SVG).
    /// </summary>
    /// <remarks>
    ///   <para>On a D2D canvas it passes straight to the overload above with no loss.</para>
    ///
    ///   <para>Warning: on other canvases it is drawn line by line — line start coordinates come from
    ///   <see cref="HitTestPosition"/>, so wrapping and horizontal alignment are preserved. But run formatting is lost
    ///   (range color, weight, underline, strikeout) — it exists only inside the IDWrite layout and the contract has
    ///   only "draw text". Exporting a memo with HTML tags through this path yields text without formatting.</para>
    /// </remarks>
    procedure DrawTo(ACanvas: TCanvasBase; AX, AY: Single; const AColor: TColorArgb); overload;
    /// <summary>Point → character position (0-based). AInside = whether over a character, ATrailing = whether the back half.</summary>
    function  HitTestPoint(AX, AY: Single; out AInside, ATrailing: Boolean): Integer;
    /// <summary>Character position → coordinates. The return value is that line's height (px).</summary>
    function  HitTestPosition(AIndex: Integer; ATrailing: Boolean; out APos: TPointF): Single;
    /// <summary>Line metrics — report page breaking uses this to compute "how many lines fit".</summary>
    function  LineMetrics: TArray<TTextLineMetrics>;
    /// <summary>Rectangles occupied by a character range (one per line when wrapped).</summary>
    function  RangeRects(AStart, ALength: Integer): TArray<TRectF>;
    /// <summary>Horizontal alignment. tlaJustify is justified.</summary>
    procedure SetAlignment(AAlign: TLayoutAlign);
    /// <summary>Letter spacing (px). Applies to the whole text. Specifies leading and trailing spacing separately.</summary>
    procedure SetCharacterSpacing(ALeading, ATrailing: Single);
    /// <summary>Line spacing as a fixed value. (0,0) reverts to the font default line spacing.</summary>
    procedure SetLineSpacing(AHeight, ABaseline: Single);
    /// <summary>Layout box size (px). The basis for wrapping, alignment and ellipsis.</summary>
    procedure SetMaxSize(AWidth, AHeight: Single);
    /// <summary>Vertical (paragraph) alignment.</summary>
    procedure SetParaAlignment(AAlign: TParaAlign);
    /// <summary>RTL (right to left) reading direction.</summary>
    procedure SetRTL(AValue: Boolean);
    /// <summary>Sets a range color. Actually applied at DrawTo time (because brushes belong to the canvas).</summary>
    procedure SetRunColor(AStart, ALength: Integer; const AColor: TColorArgb);
    /// <summary>Replaces the font of a range (bold/italic/size runs of HTML tags).</summary>
    procedure SetRunFont(AStart, ALength: Integer; const AFamily: string;
      ASizePt: Single; AWeight: Integer; AItalic: Boolean);
    /// <summary>Range strikeout.</summary>
    procedure SetRunStrikeout(AStart, ALength: Integer; AValue: Boolean);
    /// <summary>Range underline.</summary>
    procedure SetRunUnderline(AStart, ALength: Integer; AValue: Boolean);
    /// <summary>Word wrap on/off (off by default — it starts with unlimited width).</summary>
    procedure SetWordWrap(AWrap: Boolean);
    /// <summary>Size of the laid out result (px). Width is the actual ink width, height the sum of all line heights.</summary>
    function  Size: TSizeF;
    /// <summary>Whether layout creation succeeded. If False all calls are harmless no-ops.</summary>
    property IsValid: Boolean read GetIsValid;
    /// <summary>DirectWrite layout interface this object uses. nil if layout creation failed.</summary>
    property Native: IDWriteTextLayout read FLayout;
    /// <summary>Original string passed to the layout constructor.</summary>
    property Text: string read FText;
  end;

/// <summary>
///   Measures the D2D pixel width of text with a TFont.
///   Callable without BeginDraw — also used for layout measurement outside TCustomControl descendants
///   (TCustomWinForm and so on). Uses a thread-local TD2DCanvas internally.
/// </summary>
/// <param name="AFont">Font to measure with.</param>
/// <param name="AText">String to measure.</param>
/// <param name="AForceBold">
///   True measures the bold width even if <paramref name="AFont"/> has no bold.
///   Warning: for lists that draw in one font but only some items bold (default menu item and so on) to reserve room
///   beforehand — without measuring it, the right side is cut by the added boldness.
/// </param>
/// <remarks>
///   Measured at the font's scale (<c>AFont.PixelsPerInch</c> — for a control's Font, that control's scale). If you
///   know the scale separately, give the same scale as the drawing side with the overload taking <c>APPI</c>.
/// </remarks>
function D2DMeasureTextWidth(AFont: TFont; const AText: string; AForceBold: Boolean = False): Integer; overload;

/// <summary>The text drawn, with accelerator marks (<c>&amp;</c>) removed. <c>&amp;&amp;</c> becomes a single <c>&amp;</c>.</summary>
/// <param name="AUnderlinePos">Position of the character to underline (from 0). -1 if none.</param>
function StripAccelerator(const AText: string; out AUnderlinePos: Integer): string;

/// <summary>Measures the D2D pixel width of text with a TFont at the given scale.</summary>
/// <param name="AFont">Font to measure with.</param>
/// <param name="AText">String to measure.</param>
/// <param name="APPI">Scale to measure at. Must equal the PPI of the drawing canvas (usually <c>CurrentPPI</c>).</param>
/// <param name="AForceBold">True measures the bold width.</param>
/// <returns>Width in device pixels. 0 if there is no text or font.</returns>
/// <remarks>
///   Warning: with monitors of different scales, a width measured at the primary monitor's scale is narrower than the
///   drawn text — a menu caption covers the shortcut caps.
/// </remarks>
function D2DMeasureTextWidth(AFont: TFont; const AText: string; APPI: Integer;
  AForceBold: Boolean = False): Integer; overload;


/// <summary>Locks and returns a shared canvas used only for measuring text.</summary>
/// <param name="APPI">Scale to measure at. Give the same value as the drawing side — if they differ, the box is made
///   smaller than the text and the text is cut.</param>
/// <returns>Shared canvas. Do not release it.</returns>
/// <remarks>
///   Warning: if you only measure, borrow this instead of creating a canvas. The shared canvas holds font formats and
///   text width caches, so repeated measurement with the same font is fast and allocation-free.
///   <para>Warning: the factory is held to the end of the process, so creating a new canvas is nearly free; only the
///   first creation in the process is expensive.</para>
///   Warning: always pair it with <see cref="MeasureEnd"/> using <c>try..finally</c>.
///   Warning: calling someone else's measuring API (<c>RichTextSize</c> and so on) inside the lock may change the font
///   state — put the measured value in a local variable first.
/// </remarks>
function MeasureBegin(APPI: Integer): TD2DCanvas;

/// <summary>Releases the lock of <see cref="MeasureBegin"/>.</summary>
procedure MeasureEnd;

var
  /// <summary>
  ///   Whether to draw the accelerator underline (the character after <c>&amp;</c>) of captions.
  /// </summary>
  /// <remarks>
  ///   <para>Warning: Windows convention — the underline is hidden until Alt is pressed (keyboard cues).
  ///   The initial value follows the system setting via <c>SPI_GETKEYBOARDCUES</c>, and afterwards forms update it on
  ///   <c>WM_UPDATEUISTATE</c> (<c>Vcl.Forms</c>).</para>
  ///
  ///   <para>So that text layout cache keys change with this value, <c>DrawText</c>/<c>DrawTextRect</c> lower the
  ///   underline position to -1.</para>
  /// </remarks>
  ShowAccelerators: Boolean = False;

/// <summary>
///   Reads the initial value of whether to show accelerators from the system setting (<c>SPI_GETKEYBOARDCUES</c>).
/// </summary>
/// <remarks>Where "always underline" is on, it is True from the start.</remarks>
procedure InitAcceleratorCues;

/// <summary>
///   Decodes PNG, JPG, BMP, GIF or TIFF bytes into a device-independent ARGB pixel buffer (WIC).
/// </summary>
/// <remarks>
///   <para>Warning: where it differs from <c>CreateBitmapFromBytes</c> — that returns an <c>ID2D1Bitmap</c>, but that
///   bitmap is owned by the render target and becomes invalid on device loss or offscreen switching. The pixel buffer
///   this function gives is bound to no one, so it can be cached as is — upload and draw it every frame with
///   <see cref="TD2DCanvas.CreateBitmapFromBuffer"/> (the same way SVG icons do). Decoding is expensive and bitmap
///   creation cheap.</para>
///   <para>The buffer is 32bpp PBGRA (premultiplied), <c>AWidth * AHeight</c> entries without row padding.</para>
/// </remarks>
/// <param name="ABytes">Image file bytes.</param>
/// <param name="AWidth">Decoded width (px).</param>
/// <param name="AHeight">Decoded height (px).</param>
/// <param name="ABuffer">ARGB pixels. Empty on failure.</param>
/// <returns>True if decoding succeeded.</returns>
function DecodeImageToBuffer(const ABytes: TBytes; out AWidth, AHeight: Integer;
  out ABuffer: TArray<Cardinal>): Boolean;

/// <summary>
///   Unpacks a Windows icon handle into a 32bpp PBGRA pixel buffer.
/// </summary>
/// <remarks>
///   <para>The icon version of <see cref="DecodeImageToBuffer"/> — the resulting buffer is bound to no one, so it can
///   be uploaded to any canvas with <c>TCanvasBase.CreateImage(..., scpfPBgra32)</c>. The <c>ID2D1Bitmap</c> returned
///   by <see cref="TD2DCanvas.CreateBitmapFromHIcon"/> can be used only on D2D surfaces, so that picture goes missing
///   entirely when exporting to PDF or SVG.</para>
///   <para>Warning: WIC turns the icon's AND mask into alpha. The old method of scanning pixels assuming a key color
///   (magenta etc.) punched holes where the icon actually used that color.</para>
/// </remarks>
/// <param name="AIcon">Icon handle. False if 0.</param>
/// <param name="AWidth">Icon width (px).</param>
/// <param name="AHeight">Icon height (px).</param>
/// <param name="ABuffer">PBGRA pixels. Empty on failure.</param>
/// <returns>True if decoding succeeded.</returns>
function DecodeIconToBuffer(AIcon: HICON; out AWidth, AHeight: Integer;
  out ABuffer: TArray<Cardinal>): Boolean;

/// <summary>
///   Bakes a 32bpp pixel buffer into PNG bytes — the reverse of <see cref="DecodeImageToBuffer"/>.
/// </summary>
/// <remarks>
///   <para>Warning: use it instead of <c>Vcl.Imaging.pngimage</c>. <c>TPngImage</c> is old code baking with pure Pascal
///   zlib, so it is slow, and it goes through <c>TBitmap</c>, so alpha disappears (there is a path where
///   <c>TBitmap.Assign</c> drops 32bpp to 24bpp). WIC is a codec the OS holds, so it is faster and carries alpha as
///   is.</para>
///   <para>The buffer must be <c>AWidth * AHeight</c> 32bpp pixels. No row padding.</para>
///   <para>Warning: <c>APremultiplied</c> — True if alpha is already multiplied into the colors (D2D and WIC
///   <c>PBGRA</c> are). Give False for values that are not multiplied, like GDI <c>TBitmap</c> pixels. If wrong,
///   translucent places come out dark or whitish.</para>
/// </remarks>
/// <param name="ABuffer">BGRA pixels. Empty result if empty.</param>
/// <param name="AWidth">Width (px).</param>
/// <param name="AHeight">Height (px).</param>
/// <param name="APremultiplied">Whether alpha is already multiplied into the colors.</param>
/// <returns>PNG file bytes. Empty array on failure.</returns>
function EncodeBufferToPng(const ABuffer: TArray<Cardinal>; AWidth, AHeight: Integer;
  APremultiplied: Boolean = False): TBytes;

/// <summary>
///   Unpacks an image source string into bytes. Accepts <c>data:</c> URIs (RFC 2397) and local file paths.
/// </summary>
/// <remarks>
///   <para>Accepted forms — <c>data:image/png;base64,iVBORw0...</c>, <c>data:,&lt;raw text&gt;</c>,
///   <c>C:\path\logo.png</c>. Others (http and so on) return False. This is because of the rule that components do not
///   go to the network themselves — the app fetches remote images and passes them as <c>data:</c>.</para>
/// </remarks>
/// <param name="ASource">Image source string.</param>
/// <param name="ABytes">Unpacked bytes. Empty on failure.</param>
/// <returns>True if bytes were obtained.</returns>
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
  /// <summary>Square corners (flat). True draws rounded rectangles as plain rectangles — circle and pill shapes whose
  ///   radius reaches half the shorter side (radio, switch, badge) stay. Turned on by the app's style
  ///   (--sc-radius-md: 0).</summary>
  GD2DSquareCorners: Boolean = False;

/// <summary>
///   Position of the baseline (px from the top) when one line of text is placed at the vertical center of height
///   <paramref name="AHeight"/> (as DrawTextRect does). The platform designer uses it to align text rows
///   (TControl.TextBaseline). Measured with a measure-only canvas, so no handle is needed. -1 if it cannot be measured.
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
  /// <summary>Failure to create or save a bitmap canvas.</summary>
  ED2DBitmapError = class(Exception);

  /// <summary>
  ///   <c>TD2DCanvas</c> on a WIC bitmap render target. It overrides not one drawing API — the parent's 90-odd methods
  ///   all look only at <c>FTarget</c>, so just changing the surface makes all work as is (overriding
  ///   <c>CreateTargetResources</c> is all).
  ///
  ///   <para>Use: <c>BeginDraw</c> → draw → <c>EndDraw</c> → <c>SaveToPng</c>/<c>SnapshotPixel</c>.
  ///   No DC binding needed.</para>
  ///
  ///   <para>It can be created and drawn on worker threads too: the Direct2D factory is multithreaded, and the caller
  ///   need not initialize COM (<see cref="TWic.Factory"/>). One canvas is used by one thread at a time.</para>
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
    ///   Common part of PNG encoding — <c>SaveToPng</c> (file), <c>SaveToPngStream</c> and <c>ToPngBytes</c> all use
    ///   this path. If split into two, only one gets fixed and "file and memory results differ" happens.
    /// </summary>
    /// <param name="AStream">COM stream to receive the encoding result.</param>
    /// <exception cref="ED2DBitmapError">When creating the encoder or frame, or writing, fails.</exception>
    procedure EncodePngTo(const AStream: IStream);
  protected
    /// <summary>Creates and connects a WIC bitmap render target instead of a DC render target.</summary>
    procedure CreateTargetResources; override;
  public
    /// <summary>Creates a fixed-size offscreen surface.</summary>
    /// <param name="AWidth">Surface width (device pixels). Exception if less than 1.</param>
    /// <param name="AHeight">Surface height (device pixels). Exception if less than 1.</param>
    /// <param name="ADpi">Render target DPI (default 96). Above 96, drawing coordinates are read as DIP (logical at
    ///   96) and everything is rendered enlarged <c>ADpi/96</c> times — High-DPI by keeping the pipeline in logical
    ///   coordinates and enlarging only the target, so text is sharp too.</param>
    /// <exception cref="ED2DBitmapError">When the size is wrong or the WIC bitmap could not be created.</exception>
    constructor Create(AWidth, AHeight: Integer; ADpi: Single = 96); reintroduce;

    /// <summary>The surface is already bound, so the frame opens directly (no DC binding needed).</summary>
    function  BeginDraw: Boolean; override;

    /// <summary>Call after <c>EndDraw</c> — ARGB color of pixel (AX, AY). Transparent (0) if out of range.</summary>
    /// <param name="AX">Pixel X (0-based).</param>
    /// <param name="AY">Pixel Y (0-based).</param>
    /// <returns><c>$AARRGGBB</c> color of that pixel.</returns>
    function  SnapshotPixel(AX, AY: Integer): Cardinal;
    /// <summary>Call after <c>EndDraw</c> — saves the current surface as a PNG file.
    ///   It encodes into a temporary file and then replaces (atomic save), so even if it fails midway the existing file
    ///   is not left truncated.</summary>
    /// <param name="APath">PNG path to save.</param>
    /// <exception cref="ED2DBitmapError">On failure in encoder creation, writing or replacing.</exception>
    procedure SaveToPng(const APath: string);
    /// <summary>
    ///   Call after <c>EndDraw</c> — encodes the current surface as PNG and writes it to a stream.
    ///   For paths that do not go through a file (HTTP responses, base64 serialization, memory caches).
    /// </summary>
    /// <param name="AStream">Stream to receive the result. Written from the current position.</param>
    /// <exception cref="ED2DBitmapError">When the stream is nil or encoding fails.</exception>
    procedure SaveToPngStream(AStream: TStream);
    /// <summary>
    ///   Call after <c>EndDraw</c> — encodes the current surface into PNG bytes and returns them.
    ///   The alpha channel is preserved (32bpp BGRA) — going through a GDI <c>TBitmap</c> would drop to
    ///   <c>pf24bit</c> and lose transparency.
    /// </summary>
    /// <returns>PNG file bytes.</returns>
    /// <exception cref="ED2DBitmapError">When encoding fails.</exception>
    function  ToPngBytes: TBytes;
    /// <summary>Call after <c>EndDraw</c> — blits the current surface pixels to (0,0) of a GDI DC.</summary>
    /// <param name="ADC">Target DC. Does nothing if 0.</param>
    procedure BlitToDC(ADC: HDC); overload;
    /// <summary>Blits at the given position (AX,AY) — used to place several pages on one DC without going around with
    /// SetViewportOrgEx.</summary>
    procedure BlitToDC(ADC: HDC; AX, AY: Integer); overload;
    /// <summary>
    ///   Call after <c>EndDraw</c> — copies the surface pixels as is into memory the caller gave.
    /// </summary>
    /// <param name="ADest">Memory to receive. Must be at least <c>AStride * BitmapHeight</c> bytes.</param>
    /// <param name="AStride">Bytes per row of the destination. At least <c>BitmapWidth * 4</c>.</param>
    /// <returns><c>True</c> if copied.</returns>
    /// <remarks>
    ///   <para>Warning: it is 32bpp premultiplied BGRA (<c>GUID_WICPixelFormat32bppPBGRA</c>) as is — exactly the
    ///   format required by <c>AC_SRC_ALPHA</c> of <c>UpdateLayeredWindow</c>, so it can be received straight into a
    ///   DIB without intermediate conversion (<c>TGhostWindow</c> uses it so).</para>
    ///
    ///   <para>Warning: unlike <see cref="BlitToDC"/> it does not discard alpha. Blitting to a GDI DC ignores alpha, so
    ///   paths needing translucency must receive it this way and handle it themselves.</para>
    /// </remarks>
    function  CopyPixelsTo(ADest: PByte; AStride: Integer): Boolean;

    /// <summary>Render target DPI (given at creation, default 96). Logical (DIP)→pixel scale = <c>Dpi/96</c>.</summary>
    property Dpi: Single read FDpi;
    /// <summary>Surface height (device pixels).</summary>
    property BitmapHeight: Integer read FBitmapHeight;
    /// <summary>Surface width (device pixels).</summary>
    property BitmapWidth: Integer read FBitmapWidth;
  end;


{ ---- SCD2DHwnd ---- }


type
  /// <summary>
  ///   <c>TD2DCanvas</c> on an HWND render target. It overrides no drawing API — like <c>TD2DBitmapCanvas</c> it only
  ///   changes the surface (<c>CreateTargetResources</c>).
  /// </summary>
  /// <remarks>
  ///   Use: <c>BeginDraw</c> (no arguments) → draw → <c>EndDraw</c>. <c>BeginDraw</c> fits the size to the window's
  ///   client size. Warning: if the window handle changes (<c>RecreateWnd</c>) this canvas must be discarded — it is
  ///   bound to the old handle.
  /// </remarks>
  TD2DHwndCanvas = class(TD2DCanvas)
  private
    FHwndTarget: ID2D1HwndRenderTarget;
    { Current size of the surface — warning: COM's GetPixelSize returns a structure and may mismatch the Win64 calling convention, so we keep it ourselves. }
    FPixelSize: TD2D1SizeU;
    FWnd: HWND;
    /// <summary>Client size of the window (device pixels). At least 1×1.</summary>
    function  ClientPixelSize: TD2D1SizeU;
  protected
    /// <summary>Creates and connects this window's HWND render target instead of a DC render target.</summary>
    procedure CreateTargetResources; override;
  public
    /// <summary>Creates a canvas bound to one window.</summary>
    /// <param name="AWnd">Window to draw. Must be valid.</param>
    constructor Create(AWnd: HWND); reintroduce;

    /// <summary>Opens a frame — first matches the surface if it differs from the window's current size (no DC binding).</summary>
    function  BeginDraw: Boolean; overload; override;
    /// <summary>Version taking a DC — if that DC belongs to this window, draws with the window render target.</summary>
    /// <remarks>
    ///   Warning: some controls (grid, nav, tree) call <c>D2D.BeginDraw(Canvas.Handle, ClientRect)</c> directly without
    ///   going through <c>BeginD2DPaint</c> — that DC belongs to their own window, so just drawing on the window is
    ///   fine.
    ///   It cannot draw on other surfaces (bitmap DCs etc.) and returns False — such paths must draw with
    ///   <c>TD2DBitmapCanvas</c>.
    /// </remarks>
    function  BeginDraw(ADC: HDC; const ARect: TRect): Boolean; overload; override;

    /// <summary>Window this canvas is bound to.</summary>
    property Wnd: HWND read FWnd;
  end;

resourcestring
  SD2DHwndCreateRenderTargetFailed = 'HWND 렌더타깃 생성 실패 — 이후 그리기는 무시된다';
  SD2DHwndForeignDcIgnored = '창 렌더타깃 캔버스에 다른 표면의 DC 가 왔다 — 그리지 않는다(TD2DBitmapCanvas 를 쓸 것)';

/// <summary>
///   Draws an SVG document at AWidth×AHeight pixels and returns a 32bpp premultiplied BGRA buffer (row = AWidth
///   pixels, top to bottom). The document is fitted to that size (viewBox per preserveAspectRatio; without a viewBox,
///   width and height become the viewBox).
/// </summary>
/// <remarks>
///   Drawn with Windows Direct2D SVG (ID2D1SvgDocument, Windows 10 1703+) — runs with the executable alone without an
///   external DLL. What D2D does not read (CSS in style elements, symbol, text, href without xlink: and so on) is
///   converted into forms System.Svg knows before passing.
///   Names of what still does not draw (filter and so on) are reported by <c>SvgNotDrawn</c> (System.Svg).
///   Main thread only (same as TD2DBitmapCanvas).
/// </remarks>
/// <returns>True if drawn. False if the document could not be read or the surface not created.</returns>
function RenderSvgToBuffer(const ASvgUtf8: AnsiString; AWidth, AHeight: Integer; var ABuffer: TArray<Cardinal>): Boolean;

/// <summary>Intrinsic size of an SVG document: width and height of the root element, or the viewBox, or 24 x 24 failing that.</summary>
procedure SvgNaturalSize(const ASvg: string; out AWidth, AHeight: Integer);

/// <summary>
///   Splits shortcut text ("Ctrl+S") into the name of each key cap — these are the caps that
///   <see cref="TD2DCanvas.MeasureKbdCap"/> and <see cref="TD2DCanvas.DrawKbdCap"/> draw.
/// </summary>
/// <remarks>
///   Warning: <c>+</c> is also a key name (<c>Ctrl++</c>, <c>Num +</c>). Only a <c>+</c> with a key before it and text
///   left after it is treated as joining keys — cutting at <c>+</c> unconditionally would draw <c>Ctrl++</c> as
///   [Ctrl][ ][ ].
/// </remarks>
function KbdCapKeys(const AShortcut: string): TArray<string>;

/// <summary>Chooses the font to draw from a GDI/Delphi font name. Used by both the measuring and drawing sides.</summary>
/// <param name="AFamily">Font name. Both Korean and English names.</param>
/// <param name="AWeight">Wanted weight (400 normal, 700 bold …).</param>
/// <remarks>
///   GDI holds only four faces per name, so it has separate names such as "Arial Black" and "나눔고딕 ExtraBold", but in
///   DirectWrite they are one weight of "Arial" or "NanumGothic", and are not found by those names. Asking for normal
///   weight gives the weight in the name as is. Turning bold on too gives the bolder of the two: ExtraBold (800) does
///   not get thinner, Light (300) gets bolder.
/// </remarks>
function ChooseFace(const AFamily: string; AWeight: Integer; AItalic: Boolean): TFaceChoice;

/// <summary>Whether a picture is drawn shrunk to less than half, and if so to what size to reduce it first.</summary>
/// <param name="ADrawnWidth">Width it is placed at (in the target's units — transform and DPI are multiplied here).</param>
/// <param name="AByHalves">
///   True for a picture to be stored: picks the smallest halved step not smaller than the drawn size. Even if the drawn
///   size changes a little (zoom, animation) it is the same step, so it is not reduced again. False for a picture drawn
///   once and discarded: the drawn size as is.
/// </param>
/// <returns>
///   False if there is nothing to reduce. Warning: always False while recording into a command list (print, PDF) — the
///   paper pixels cannot be known here, and reducing to screen size would blur the print.
/// </returns>
/// <remarks>
///   Direct2D linear interpolation mixes only four source points. Shrinking to less than half discards the other points
///   and breaks thin strokes.
/// </remarks>
function ReducedSize(const ATarget: ID2D1RenderTarget; AWidth, AHeight: Integer; ADrawnWidth, ADrawnHeight: Single;
  AByHalves: Boolean; out ANewWidth, ANewHeight: Integer): Boolean;

{ The locale DirectWrite is given for text: the Windows user's ('ja-JP'), 'en-US' when there is none. It decides the font
  a character gets that the chosen font has not got, and with that the shape of a Chinese character. }
function TextLocale: string;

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
  { TextLocale's answer: read once at the start }
  UserTextLocale: string;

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

function TextLocale: string;
begin
  Result := UserTextLocale;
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
    FontPx, PWideChar(TextLocale), Result);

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
  if GD2DSquareCorners then
  begin
    ARadius := 0;
    AFlare := 0;
  end;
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
  if GD2DSquareCorners then
  begin
    ARadius := 0;
    AFlare := 0;
  end;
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
    ASizePt * 96 / 72, PWideChar(if ALocale <> '' then ALocale else TextLocale), LFormat);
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
  var LocaleBuffer: array[0..LOCALE_NAME_MAX_LENGTH - 1] of Char;
  UserTextLocale := if GetUserDefaultLocaleName(LocaleBuffer, Length(LocaleBuffer)) > 1 then string(PChar(@LocaleBuffer[0])) else 'en-US';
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
