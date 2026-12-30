/// <summary>
///   D2D image display control. Decodes with WIC (Vcl.Image) (PNG/JPG/GIF/BMP/TIFF, and WebP/AVIF/JXL/HEIF if a
///   codec exists) and renders as an ID2D1Bitmap. Supports display modes (Stretch/Proportional/Center/Zoom),
///   mouse wheel zoom, scroll (pan), clipboard copy/paste, internet loading and saving in other formats.
/// </summary>
/// <remarks>
///   The original bytes (Data) are preserved, so DB binding (TDBImage) and saving the original work as is.
/// </remarks>
unit Vcl.ImageBox;

interface

{$REGION 'uses'}
uses
  Vcl.EditTarget,
  Vcl.ActionTargets,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.D2D1,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

const
  /// <summary>Minimum scale of Zoom mode (5%).</summary>
  IMAGE_ZOOM_MIN = 0.05;

  /// <summary>Maximum scale of Zoom mode (4000%).</summary>
  IMAGE_ZOOM_MAX = 40.0;

type
  /// <summary>Part of the zoom overlay bar that was pressed.</summary>
  TImageZoomPart = (
    izpNone,
    izpZoomOut,
    izpTrack,
    izpZoomIn,
    izpFit,
    izpActualSize,
    izpWindow
  );

  /// <summary>How the image is displayed.</summary>
  TImageDisplayMode = (
    idmStretch,        // stretched to fill the whole control (ratio ignored)
    idmProportional,   // fitted keeping the ratio (letterbox)
    idmCenter,         // centered at original size
    idmZoom            // free scale by Zoom/Offset (pan)
  );

  /// <summary>
  ///   Control that loads an image from bytes/file/URL and shows it with D2D.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TImageBox = class(TBorderedControl, IAccessibleControl, IViewTarget, IEditTarget, IExportTarget, IContentTarget)
  private
    FBgra: TBytes;             // decoded BGRA (straight alpha): source for saving and clipboard. Rendering uses a premultiplied copy
    FBitmap: ID2D1Bitmap;      // current D2D bitmap (device-dependent: recreated on device loss)
    FData: TBytes;             // original encoded bytes (for DB and saving the original)
    FDisplayMode: TImageDisplayMode;
    FImgH: Integer;
    FImgW: Integer;
    FInfoText: string;
    FLastDeviceGen: Cardinal;
    FOffset: TPoint;           // pan offset in Zoom mode
    FOpensWindow: Boolean;
    FPressedBar: Boolean;      // the last press was on the zoom bar: that double-click does not belong to the picture
    FPanOrigin: TPoint;
    FPanStart: TPoint;
    FPanning: Boolean;
    FQuality: TBitmapQuality;
    FReadOnly: Boolean;
    FShowInfo: Boolean;
    FShowFocusRing: Boolean;
    FShowZoomBar: Boolean;
    FStartMode: TImageDisplayMode;   // display mode before the user started zooming (when FZoomStarted)
    FWindow: TComponent;       // window opened by OpenInWindow
    FWindowCaption: string;
    FZoom: Double;
    FZoomOutToFit: Boolean;
    FZoomStarted: Boolean;     // idmZoom was started by a zoom action, not by code
    FZoomBarHot: TImageZoomPart;
    FZoomDragging: Boolean;

    procedure AdoptImage(ASource: TImageBox);
    procedure ApplyEditedPixels(const APixels: TBytes; AWidth, AHeight: Integer);
    procedure DecodeData;
    procedure DrawZoomBar;
    procedure EnsureBitmap;
    procedure ReadImageData(AStream: TStream);
    procedure SetData(const AValue: TBytes);
    procedure WriteImageData(AStream: TStream);
    procedure SetDisplayMode(AValue: TImageDisplayMode);
    procedure SetQuality(AValue: TBitmapQuality);
    procedure SetShowInfo(AValue: Boolean);
    procedure SetShowFocusRing(AValue: Boolean);
    procedure SetOpensWindow(AValue: Boolean);
    procedure SetShowZoomBar(AValue: Boolean);
    procedure SetZoom(AValue: Double);
    procedure SetZoomCentered(AValue: Double);
    function  FitRect: TRect;
    function  FitZoom: Double;
    function  GetShownZoom: Double;
    procedure StartZoom;
    procedure ZoomAround(AZoom: Double; const APoint: TPoint);
    procedure ZoomBy(AFactor: Double; const APoint: TPoint);
    function  ViewCenter: TPoint;
    function  ZoomBarButtonRect(APart: TImageZoomPart): TRect;
    function  ZoomBarPartAt(AX, AY: Integer): TImageZoomPart;
    function  ZoomBarRect: TRect;
    function  ZoomBarVisible: Boolean;
    function  ZoomFromTrackX(AX: Integer): Double;
    function  ZoomTrackRect: TRect;
    function  IsZoomStored: Boolean;
  protected
    /// <summary>Where the picture is actually drawn (client coordinates). Empty rectangle if there is no picture.</summary>
    /// <remarks>
    ///   Warning: this is the only reference descendants use to convert between screen and picture
    ///   coordinates. The calculation differs per display mode (<c>idmStretch</c>, <c>idmCenter</c>,
    ///   <c>idmZoom</c>, <c>idmProportional</c>) and <c>idmZoom</c> includes even the pan offset, so it is not
    ///   a value that can be recomputed from outside.
    ///   <para>Warning: it is opened as protected. A descendant that drags to pick a crop area would otherwise
    ///   copy the <c>idmProportional</c> calculation — and the day an internal value such as the info bar height
    ///   changes, only the selection rectangle would silently drift.</para>
    ///   <para>Warning: why it is <c>virtual</c>: a descendant that narrows the area (adding a tool row etc.)
    ///   need only override this one, and drawing, hit testing and selection all follow.</para>
    /// </remarks>
    function  ImageRect: TRect; virtual;
    /// <summary>Height of the bottom info bar (device px). 0 if <c>ShowInfo</c> is off.</summary>
    /// <remarks>Warning: open for the same reason as <see cref="ImageRect"/> — a descendant putting something at the
    ///   bottom needs to know that place.</remarks>
    function  InfoBarHeight: Integer; virtual;
    /// <summary>Place to draw over the picture: called within the same frame (under the border and focus ring).</summary>
    /// <param name="AD2D">The canvas open now. Do not call <c>BeginDraw</c>/<c>EndDraw</c> here.</param>
    /// <remarks>
    ///   Warning: drawing over with <c>OnAfterPaint</c> flickers. That hook opens one more frame after
    ///   <c>Paint</c> has already presented to the screen with <c>EndDraw</c> — on a window render target, every
    ///   paint shows "the picture without the overlay" first and then the overlay on top. Where it repaints
    ///   continuously while dragging (the crop box), that becomes severe flicker.
    ///   <para>The default implementation does nothing.</para>
    /// </remarks>
    procedure PaintOverlay(AD2D: TD2DCanvas); virtual;
    procedure DblClick; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    /// <summary>Zoom in/out with +/-, pan with arrows, original size with Ctrl+0.</summary>
    /// <remarks>
    ///   Warning: panning only makes sense in idmZoom — other display modes do not use the offset, so arrows
    ///   are not consumed and pass to the form (otherwise tab movement feels blocked).
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    function  WantKeyDlgCode: Word; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>The point every load (load/clear/paste) passes through. A descendant (TDBImage) overrides it to apply to the DB.</summary>
    procedure SetImageData(const ABytes: TBytes); virtual;

    /// <summary>
    ///   Defines the pseudo property <c>Data</c> to carry image bytes in the <c>.dfm</c>.
    /// </summary>
    /// <remarks>
    ///   <para>Warning: <c>TBytes</c> is not streamed by RTTI — as VCL <c>TPicture</c> does, it is read and written
    ///   directly with <c>DefineProperties</c>.</para>
    ///   <para>Warning: do not use it in new code — the proper paths are the SVG registry for icons and
    ///   file, URL or DB for photos. This is a place for moving old forms as they are, which have
    ///   <c>Picture.Data</c> in the <c>.dfm</c>.</para>
    ///   <para>Warning: the format differs from VCL's <c>Picture.Data</c> — that was
    ///   <c>#7'TBitmap'</c> + length + BMP, while here it is the encoded bytes as they are
    ///   (BMP, PNG, JPEG, whatever; <c>DetectFileType</c> recognizes them).</para>
    /// </remarks>
    procedure DefineProperties(AFiler: TFiler); override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;

    // IAccessibleControl: image display control (role only, no patterns).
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

    /// <summary>Loads an image with the file open dialog. True when loaded.</summary>
    function  Execute: Boolean;
    /// <summary>Clears the displayed image.</summary>
    procedure Clear;
    /// <summary>Loads from a file.</summary>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>Loads from a stream (current position to the end).</summary>
    procedure LoadFromStream(const AStream: TStream);
    /// <summary>
    ///   Receives an image from a URL (http/https) and loads it. A synchronous (blocking) call, so the current thread
    ///   stops until the response arrives — be careful when using it on the UI thread with large images or a slow network.
    /// </summary>
    /// <remarks>The receiving is done by a function registered in System.UrlFetch: put Net.UrlFetch (nethttp) in the program's uses.
    ///   Without it, that fact is logged with Warn and the result is False.</remarks>
    /// <param name="AUrl">Image URL (http/https)</param>
    /// <param name="ATimeoutMs">Connect/send/receive timeout (milliseconds). Default 10000</param>
    /// <returns>True when received and loaded. On failure (no means to receive/exception/non-2xx/empty body), logs a Warn and returns False</returns>
    function  LoadFromURL(const AUrl: string; ATimeoutMs: Integer = 10000): Boolean;
    /// <summary>Saves the original bytes to a file as is (format kept). No-op for empty data.</summary>
    procedure SaveToFile(const AFileName: string);
    /// <summary>Writes the original bytes to a stream as is.</summary>
    procedure SaveToStream(const AStream: TStream);
    /// <summary>Re-encodes in the format of the extension and saves (PNG/JPG/BMP/TIFF/GIF, and HEIF etc. if a codec exists). Uses the WIC encoder.</summary>
    /// <returns>True on success.</returns>
    function  ExportToFile(const AFileName: string; AQuality: Integer = 90): Boolean;

    /// <summary>Copies the current image to the clipboard (DIB).</summary>
    procedure CopyToClipboard;
    /// <summary>Pastes the image on the clipboard (if any). No-op when ReadOnly.</summary>
    procedure PasteFromClipboard;
    // IEditTarget: picture copy and paste.
    /// <summary>True if it can cut.</summary>
    function  CanCut: Boolean;
    /// <summary>True if it can copy.</summary>
    function  CanCopy: Boolean;
    { CanPaste already exists above (whether there is a picture on the clipboard): it fills the contract. }
    /// <summary>True if it can delete.</summary>
    function  CanDelete: Boolean;
    /// <summary>True if it can select all.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Cuts.</summary>
    procedure EditCut;
    /// <summary>Copies.</summary>
    procedure EditCopy;
    /// <summary>Pastes.</summary>
    procedure EditPaste;
    /// <summary>Deletes.</summary>
    procedure EditDelete;
    /// <summary>Selects all.</summary>
    procedure EditSelectAll;
    /// <summary>Whether it can be exported in this format (IExportTarget).</summary>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>Exports to a file (IExportTarget).</summary>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
    /// <summary>Whether there is an image on the clipboard to paste.</summary>
    function  CanPaste: Boolean;
    /// <summary>Whether there is a displayed image.</summary>
    function  HasImage: Boolean;
    /// <summary>Restores the state first shown: reverts a display mode changed by zoom actions, at scale 1.0 and centered.</summary>
    procedure ResetView;
    /// <summary>Zooms in one step (1.25x). If shown fitted, continues from the size seen now.</summary>
    procedure ZoomIn;
    /// <summary>Zooms out one step. With <see cref="ZoomOutToFit"/>, stops at fit.</summary>
    procedure ZoomOut;
    /// <summary>Fits to the control (DisplayMode = idmProportional).</summary>
    procedure Fit;
    /// <summary>Shows at original size (1:1). The center of what was viewed is kept.</summary>
    procedure ActualSize;
    /// <summary>
    ///   Shows the current picture in a separate large window. It can be zoomed and dragged, and closed with Esc.
    ///   Does nothing if there is no picture. If already up, shows the current picture there and brings it to the front.
    /// </summary>
    /// <remarks>The window belongs to the form this control is on, so it disappears with the form.</remarks>
    procedure OpenInWindow;
    /// <summary>Scale seen on screen now. Relative to the picture's width regardless of display mode. 0 if there is no picture.</summary>
    property ShownZoom: Double read GetShownZoom;
    /// <summary>Whether the view command can be done (IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>Performs the view command (IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);

    /// <summary>
    ///   Rotates the image 90 degrees clockwise. Width and height swap.
    /// </summary>
    /// <remarks>The edit result is applied to the original bytes (<c>Data</c>) too, so <c>SaveToFile</c> writes the edited version.</remarks>
    procedure RotateRight;

    /// <summary>Rotates the image 90 degrees counterclockwise. Width and height swap.</summary>
    procedure RotateLeft;

    /// <summary>Flips the image horizontally.</summary>
    procedure FlipHorizontal;

    /// <summary>Flips the image vertically.</summary>
    procedure FlipVertical;
    /// <summary>Whether a content command can be done (IContentTarget).</summary>
    function  CanContent(ACommand: TContentCommand): Boolean;
    /// <summary>Performs a content command (IContentTarget).</summary>
    procedure ExecuteContent(ACommand: TContentCommand);

    /// <summary>
    ///   Crops the image to the <paramref name="ARect"/> area (image pixel coordinates).
    ///   The area is clipped to the image bounds, and nothing is done if the result is empty.
    /// </summary>
    /// <param name="ARect">Area to cut. Original pixel coordinates, not screen coordinates.</param>
    procedure Crop(const ARect: TRect);

    /// <summary>Image bytes to display (original encoding).</summary>
    property Data: TBytes read FData write SetData;
    /// <summary>Information text (format, resolution, size).</summary>
    property InfoText: string read FInfoText;
    /// <summary>Decoded original width/height.</summary>
    property ImageWidth: Integer read FImgW;
    /// <summary>Original height (px) of the held picture. 0 if there is no picture.</summary>
    property ImageHeight: Integer read FImgH;
  published
    /// <summary>Display mode. Default idmProportional.</summary>
    property DisplayMode: TImageDisplayMode read FDisplayMode write SetDisplayMode default idmProportional;
    /// <summary>Zoom scale (idmZoom mode). Default 1.0.</summary>
    property Zoom: Double read FZoom write SetZoom stored IsZoomStored;
    /// <summary>Whether to show the bottom info bar. Default True.</summary>
    property ShowInfo: Boolean read FShowInfo write SetShowInfo default True;

    /// <summary>Whether to draw a border ring when focused. On by default.</summary>
    /// <remarks>
    ///   Warning: turn it off on read-only screens. Where the picture itself is the content, like sheet music or
    ///    drawings, the blue border looks like part of the picture — especially around a staff.
    ///   Warning: keep it on in value-entry cells (forms navigated with Tab). Without the ring you cannot tell where
    ///    you are, and turning on tab stops is pointless.
    /// </remarks>
    property ShowFocusRing: Boolean read FShowFocusRing write SetShowFocusRing default True;

    /// <summary>Interpolation quality when drawing the picture stretched or shrunk. Default <c>bqLinear</c> (current behavior).</summary>
    /// <remarks>
    ///   Warning: it is noticeably better only when shrinking. <c>bqAnisotropic</c> or <c>bqHighCubic</c> pay off
    ///   where the picture is shown smaller than the original (thumbnails, previews, document pages). Enlarging only
    ///   blurs in any mode, so the gain is small.
    ///
    ///   Warning: not free — <c>bqHighCubic</c> builds mipmaps, so the first draw is expensive. Better not to
    ///   turn it on where it repaints often (animation, pan, continuous zoom).
    ///
    ///   Where D2D 1.1 is unavailable it silently draws linearly.
    /// </remarks>
    property Quality: TBitmapQuality read FQuality write SetQuality default bqLinear;

    /// <summary>Whether to show the zoom overlay bar at the bottom (zoom out, slider, zoom in, fit, 1:1). Shown only when there is a picture.</summary>
    property ShowZoomBar: Boolean read FShowZoomBar write SetShowZoomBar default False;
    /// <summary>Whether shrinking below fit returns to fit. Default False.</summary>
    property ZoomOutToFit: Boolean read FZoomOutToFit write FZoomOutToFit default False;
    /// <summary>Whether it can be viewed large in a new window: a button appears on the zoom bar, and when ReadOnly a double-click opens it too. Default False.</summary>
    property OpensWindow: Boolean read FOpensWindow write SetOpensWindow default False;
    /// <summary>Title of the window opened by OpenInWindow. If empty, the picture's format and size.</summary>
    property WindowCaption: string read FWindowCaption write FWindowCaption;
    /// <summary>If True, blocks interactive loading (double-click/paste). Default False.</summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
  end;


type
  /// <summary>Kind of overlay image source.</summary>
  TOverlayKind = (
    okFile,
    okData
  );

  /// <summary>
  ///   Record of an image source to show in the overlay.
  ///   Uses Path (okFile) or Key (okData) depending on Kind.
  /// </summary>
  TOverlaySource = record
    Kind: TOverlayKind;
    /// <summary>Full path of the image file of an okFile item.</summary>
    Path: string;
    /// <summary>Data identification key of an okData item.</summary>
    Key: string;
  end;

  /// <summary>Event handler type that requests the image bytes of an okData item.</summary>
  TOverlayFetchEvent = procedure(ASender: TObject; const AKey: string; out AData: TBytes) of object;

  /// <summary>
  ///   Full-screen built-in image viewer overlay shown on double-click in a thumbnail viewer (TThumbView) etc.
  ///   Attaches alClient to the top-level form and covers the whole window.
  ///   Navigate and close with the overlay buttons close (X, top right), previous (◀, center left), next
  ///   (▶, center right), and the arrow keys (←→), Home/End and ESC.
  ///   Freed automatically (Release) on close/ESC/background click. No palette registration needed: a runtime helper.
  /// </summary>
  TImageOverlay = class(TCustomControl)
  private
    FBitmap: ID2D1Bitmap;
    FBitmapH: Integer;
    FBitmapW: Integer;
    FBgraBuf: TBytes;
    FDisplayRect: TRect;
    FFetchOwner: TComponent;   // component owning the FOnFetch handler: prevents dangling with free notification
    FHoverBtn: Integer;
    FIndex: Integer;
    FLastDeviceGen: Cardinal;
    FNeedDecode: Boolean;
    FOffset: TPoint;
    FOnFetch: TOverlayFetchEvent;
    FPanOrigin: TPoint;
    FPanStart: TPoint;
    FPanning: Boolean;
    FSources: TArray<TOverlaySource>;
    FZoom: Double;
    FZoomEnabled: Boolean;

    function  BtnMargin: Integer;
    function  BtnRadius: Integer;
    procedure CMRelease(var AMsg: TMessage); message CM_RELEASE;
    function  CloseCenter: TPoint;
    procedure ClearBitmap;
    procedure CloseOverlay;
    procedure DecodeCurrent;
    function  HitButton(AX, AY: Integer): Integer;
    function  ImageDisplayRect: TRect;
    function  NextCenter: TPoint;
    procedure PaintButton(ACX, ACY, ARadius, ABtnIndex: Integer);
    function  PrevCenter: TPoint;
    procedure RecenterImage;
  protected
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Paint; override;
    procedure Resize; override;
    function  WantKeyDlgCode: Word; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Shows the built-in image viewer overlay over the whole top-level form.
    ///   Does nothing if ASources is empty or no top-level TWinForm can be found.
    ///   Freed automatically by the close button, ESC or a background click.
    /// </summary>
    /// <param name="AOwnerForm">Reference control. Walks up the parent chain to find the top-level TWinForm.</param>
    /// <param name="ASources">Array of image sources to show.</param>
    /// <param name="AStartIndex">Index shown first (corrected to 0 if out of range).</param>
    /// <param name="AOnFetch">Callback requesting the image bytes of okData items. nil allowed.</param>
    /// <param name="AZoomEnabled">If True, allows wheel zoom and drag pan. Default False (fixed fit).</param>
    class procedure Show(AOwnerForm: TWinControl;
      const ASources: TArray<TOverlaySource>;
      AStartIndex: Integer;
      AOnFetch: TOverlayFetchEvent;
      AZoomEnabled: Boolean = False);

    /// <summary>
    ///   Moves to the given index. If the index is out of range, it wraps around.
    /// </summary>
    /// <param name="AIndex">Target index.</param>
    procedure NavigateTo(AIndex: Integer);

  public
    function AutomationKind: TAutomationKind; override;
  end;


resourcestring
  SImageBoxReencodeFailedFormat = '편집 결과 재인코딩 실패 — 저장용 원본 바이트를 비웁니다 (%s: %s)';
  SImageBoxFilter = '이미지 파일|*.png;*.jpg;*.jpeg;*.gif;*.bmp;*.webp;*.avif;*.tif;*.tiff;*.svg|모든 파일|*.*';
  SImageBoxUrlLoadEmptyBodyFormat = 'URL 이미지 로드 실패: %s (응답 본문이 비어 있음)';
  SImageBoxUrlLoadFailedFormat = 'URL 이미지 로드 실패: %s (%s: %s)';
  SImageBoxClipboardCopyFailedFormat = '클립보드 복사 실패 (%s: %s)';
  SImageBoxClipboardPasteFailedFormat = '클립보드 붙여넣기 실패 (%s: %s)';

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Math,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.Clipbrd,
  Vcl.Dialogs,
  Vcl.Image,
  Vcl.Image.Types,
  System.UrlFetch,
  System.Log,
  Vcl.Style,
  System.Utils;

{ straight alpha → premultiplied 인플레이스 변환 (D2D1_ALPHA_MODE_PREMULTIPLIED 요건).
  A=255 픽셀은 건너뜀. }
procedure PremultiplyBgra(var ABgra: TBytes; APixelCount: Integer);
begin
  for var I := 0 to APixelCount - 1 do
  begin
    var LBase := I * 4;
    var LA := ABgra[LBase + 3];
    if LA < 255 then
    begin
      ABgra[LBase + 0] := Byte(Integer(ABgra[LBase + 0]) * LA div 255);
      ABgra[LBase + 1] := Byte(Integer(ABgra[LBase + 1]) * LA div 255);
      ABgra[LBase + 2] := Byte(Integer(ABgra[LBase + 2]) * LA div 255);
    end;
  end;
end;

{ FBGraphics 코어(IImage)로 이미지를 디코드해 BGRA8 버퍼로 추출. AFitW/H>0 이면 맞춤 리사이즈.
  APremultiply=True 면 D2D 렌더용 premultiplied, False 면 straight alpha 원본 그대로 반환.
  이미지 데이터는 Vcl.Image.TImageData. }
function ExtractBgra(const AImg: IImage; AFitW, AFitH: Integer; out ABgra: TBytes;
  out AW, AH: Integer; APremultiply: Boolean = True): Boolean;
begin
  Result := False;
  AW := 0;
  AH := 0;
  if (AImg = nil) or AImg.IsEmpty then
  begin
    Exit;
  end;

  if (AFitW > 0) and (AFitH > 0) then
  begin
    AImg.Resize(AFitW, AFitH);
  end;

  AImg.ConvertTo(pfBGRA8);
  var LLock := AImg.Lock;
  try
    AW := LLock.Width;
    AH := LLock.Height;
    SetLength(ABgra, AW * AH * 4);
    for var Y := 0 to AH - 1 do
    begin
      Move((LLock.Pixels + NativeInt(Y) * NativeInt(LLock.Stride))^, ABgra[Y * AW * 4], AW * 4);
    end;
  finally
    AImg.Unlock;
  end;

  if APremultiply then
  begin
    PremultiplyBgra(ABgra, AW * AH);
  end;

  Result := AW > 0;
end;
{$ENDREGION}

const
  INFO_HEIGHT = 22;   // 96DPI 정보바 높이

  { 줌 오버레이 바 — 전부 96DPI 논리값. 사용 시점에 CurrentPPI 로 스케일한다. }
  ZOOMBAR_H       = 28;
  ZOOMBAR_TRACK   = 122;  // 트랙 폭(양옆 여백 빼고)
  ZOOMBAR_TRACK_MIN = 40; // 이보다 좁아지면 트랙 없이 단추만
  ZOOMBAR_MARGIN  = 10;   // 정보바(또는 아래 테두리) 로부터의 간격
  ZOOMBAR_BTN     = 26;   // 버튼 하나의 폭
  ZOOMBAR_PAD     = 4;
  ZOOMBAR_THUMB   = 10;

  ZOOM_STEP       = 1.25; // 단추·키·명령 한 번
  ZOOM_WHEEL_STEP = 1.15;

type
  { OpenInWindow 의 창: 그림 하나, Esc 로 닫힘 }
  TImageWindow = class(TForm)
  private
    FBox: TImageBox;
    procedure CloseOnEscape(Sender: TObject; var AKey: Word; AShift: TShiftState);
    procedure FreeOnClose(Sender: TObject; var AAction: TCloseAction);
    procedure PlaceFor(ASource: TImageBox);
  public
    constructor CreateNew(AOwner: TComponent; Dummy: Integer = 0); override;
  end;

{ TImageBox }

{$REGION 'TImageBox'}
function TImageBox.IsZoomStored: Boolean;
begin
  Result := Abs(FZoom - 1) > 1E-9;
end;

constructor TImageBox.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csOpaque];
  { 주의: <b>조작할 수 있으니 탭으로 닿아야 한다</b> — 줌바 슬라이더·± 버튼·팬 끌기·
    더블클릭 불러오기가 마우스 전용이면 안 된다. 같은 유닛의 TImageOverlay 와 같은
    규약(TabStop := True + KeyDown)이다. }
  TabStop := True;
  FDisplayMode := idmProportional;
  FZoom := 1.0;
  FShowInfo := True;
  FShowFocusRing := True;
  FQuality := bqLinear;   { 현행 동작이 기본 — 고품질은 호출측이 명시적으로 켠다 }
  Width := 200;
  Height := 160;
end;

function TImageBox.InfoBarHeight: Integer;
begin
  if FShowInfo then
  begin
    Result := MulDiv(INFO_HEIGHT, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

procedure TImageBox.DecodeData;
begin
  FBgra := nil;
  FImgW := 0;
  FImgH := 0;
  FBitmap := nil;
  FInfoText := '';

  if Length(FData) = 0 then
  begin
    Exit;
  end;

  try
    // straight alpha 로 보관 — ExportToFile/CopyToClipboard 가 원본 픽셀을 그대로 쓴다
    if ExtractBgra(Vcl.Image.TImageData.FromBytes(FData), 0, 0, FBgra, FImgW, FImgH, False) then
    begin
      FInfoText := Format('%s  %dx%d  %s',
        [DetectFileType(FData), FImgW, FImgH, FormatHumanBytes(Length(FData))]);
    end
    else
    begin
      FInfoText := FormatHumanBytes(Length(FData)) + '  ' + SLang('imagebox.decode.failed');
    end;
  except
    on E: Exception do
    begin
      FInfoText := FormatHumanBytes(Length(FData)) + '  ' + SLang('imagebox.decode.failed');
    end;
  end;
end;

procedure TImageBox.EnsureBitmap;
begin
  if (FImgW <= 0) or (FImgH <= 0) or (Length(FBgra) = 0) then
  begin
    FBitmap := nil;
    Exit;
  end;

  { device-loss: RenderTarget in-place 재생성 시 DeviceGeneration 이 바뀐다 → 비트맵 재생성 }
  if (FBitmap = nil) or (D2D.DeviceGeneration <> FLastDeviceGen) then
  begin
    { FBgra 는 straight alpha 원본 — D2D 는 premultiplied 를 요구하므로 렌더용
      사본만 premultiply 한다(디코드/디바이스 로스 시에만 수행되어 비용 미미). }
    var LPremul := Copy(FBgra);
    PremultiplyBgra(LPremul, FImgW * FImgH);
    FBitmap := D2D.CreateBitmapFromBuffer(PCardinal(LPremul), FImgW, FImgH);
    FLastDeviceGen := D2D.DeviceGeneration;
  end;
end;

function TImageBox.ImageRect: TRect;
begin
  Result := Default(TRect);
  if (FImgW <= 0) or (FImgH <= 0) then
  begin
    Exit;
  end;

  var LViewH := ClientHeight - InfoBarHeight;
  var LViewW := ClientWidth;
  if (LViewW <= 0) or (LViewH <= 0) then
  begin
    Exit;
  end;

  case FDisplayMode of
    idmStretch:
      begin
        Result := Rect(0, 0, LViewW, LViewH);
      end;

    idmCenter:
      begin
        var LX := (LViewW - FImgW) div 2;
        var LY := (LViewH - FImgH) div 2;
        Result := Rect(LX, LY, LX + FImgW, LY + FImgH);
      end;

    idmZoom:
      begin
        var LW := Max(1, Round(FImgW * FZoom));
        var LH := Max(1, Round(FImgH * FZoom));
        Result := Rect(FOffset.X, FOffset.Y, FOffset.X + LW, FOffset.Y + LH);
      end;

    else  // idmProportional
      begin
        Result := FitRect;
      end;
  end;
end;

{ 비율을 지켜 컨트롤에 맞춘 자리 }
function TImageBox.FitRect: TRect;
begin
  Result := Default(TRect);
  var LScale := FitZoom;
  if LScale <= 0 then
  begin
    Exit;
  end;

  var LW := Max(1, Round(FImgW * LScale));
  var LH := Max(1, Round(FImgH * LScale));
  var LX := (ClientWidth - LW) div 2;
  var LY := (ClientHeight - InfoBarHeight - LH) div 2;
  Result := Rect(LX, LY, LX + LW, LY + LH);
end;

{ 맞춤의 배율. 그림이나 자리가 없으면 0 }
function TImageBox.FitZoom: Double;
begin
  var LViewH := ClientHeight - InfoBarHeight;
  if (FImgW <= 0) or (FImgH <= 0) or (ClientWidth <= 0) or (LViewH <= 0) then
  begin
    Exit(0);
  end;

  Result := Min(ClientWidth / FImgW, LViewH / FImgH);
end;

function TImageBox.GetShownZoom: Double;
begin
  case FDisplayMode of
    idmZoom:
      begin
        Result := if HasImage then FZoom else 0;
      end;

    idmCenter:
      begin
        Result := if HasImage then 1 else 0;
      end;

    idmStretch:
      begin
        Result := if HasImage then ClientWidth / FImgW else 0;
      end;

    else
      begin
        Result := FitZoom;
      end;
  end;
end;

function TImageBox.ViewCenter: TPoint;
begin
  Result := Point(ClientWidth div 2, (ClientHeight - InfoBarHeight) div 2);
end;

{ 확대 조작의 시작: 지금 보이는 크기와 자리를 그대로 자유 배율로 옮긴다. 늘려 채운 그림은 가로세로 배율이
  달라 이어받을 하나의 배율이 없으므로 맞춤에서 시작한다. }
procedure TImageBox.StartZoom;
begin
  if (FDisplayMode = idmZoom) or not HasImage or (FitZoom <= 0) then
  begin
    Exit;
  end;

  if FDisplayMode = idmCenter then
  begin
    FZoom := 1;
    FOffset := ImageRect.TopLeft;
  end
  else
  begin
    FZoom := FitZoom;
    FOffset := FitRect.TopLeft;
  end;

  FStartMode := FDisplayMode;
  FZoomStarted := True;
  FDisplayMode := idmZoom;
end;

{ 화면의 한 점을 제자리에 두고 배율을 바꾼다. }
procedure TImageBox.ZoomAround(AZoom: Double; const APoint: TPoint);
begin
  if not HasImage then
  begin
    Exit;
  end;

  StartZoom;
  if FDisplayMode <> idmZoom then
  begin
    Exit;
  end;

  { 아주 큰 그림은 맞춤이 이미 최소 배율보다 작다 — 거기서 튀지 않게 맞춤까지는 허용한다. }
  var LLowest := IMAGE_ZOOM_MIN;
  if FitZoom > 0 then
  begin
    LLowest := Min(LLowest, FitZoom);
  end;

  AZoom := EnsureRange(AZoom, LLowest, IMAGE_ZOOM_MAX);
  FOffset.X := Round(APoint.X - (APoint.X - FOffset.X) * (AZoom / FZoom));
  FOffset.Y := Round(APoint.Y - (APoint.Y - FOffset.Y) * (AZoom / FZoom));
  FZoom := AZoom;
  Invalidate;
end;

procedure TImageBox.ZoomBy(AFactor: Double; const APoint: TPoint);
begin
  if not HasImage then
  begin
    Exit;
  end;

  var LWanted := ShownZoom * AFactor;
  if FZoomOutToFit and (AFactor < 1) and (LWanted <= FitZoom * 1.001) then
  begin
    Fit;
    Exit;
  end;

  if FDisplayMode = idmStretch then
  begin
    LWanted := FitZoom * AFactor;
  end;

  ZoomAround(LWanted, APoint);
end;

procedure TImageBox.ZoomIn;
begin
  ZoomBy(ZOOM_STEP, ViewCenter);
end;

procedure TImageBox.ZoomOut;
begin
  ZoomBy(1 / ZOOM_STEP, ViewCenter);
end;

procedure TImageBox.Fit;
begin
  FZoomStarted := False;
  DisplayMode := idmProportional;
end;

procedure TImageBox.ActualSize;
begin
  ZoomAround(1, ViewCenter);
end;

function TImageBox.ZoomBarVisible: Boolean;
begin
  { 어느 표시 방식에서든 확대를 시작할 수 있다. 이미지가 없으면 조작할 대상이 없다. }
  Result := FShowZoomBar and HasImage;
end;

function TImageBox.ZoomBarRect: TRect;
begin
  Result := Default(TRect);
  if not ZoomBarVisible then
  begin
    Exit;
  end;

  var LH := MulDiv(ZOOMBAR_H, CurrentPPI, 96);
  var LM := MulDiv(ZOOMBAR_MARGIN, CurrentPPI, 96);

  { 좁은 컨트롤에서는 트랙이 줄고, 너무 짧아지면 단추만 남는다. }
  var LButtons := MulDiv(ZOOMBAR_BTN, CurrentPPI, 96) * (if FOpensWindow then 5 else 4);
  var LPads := MulDiv(ZOOMBAR_PAD, CurrentPPI, 96) * 2;
  var LTrack := Min(MulDiv(ZOOMBAR_TRACK, CurrentPPI, 96), ClientWidth - LM * 2 - LButtons - LPads);
  var LW := LButtons;
  if LTrack >= MulDiv(ZOOMBAR_TRACK_MIN, CurrentPPI, 96) then
  begin
    LW := LButtons + LPads + LTrack;
  end;

  { 정보바 위에 얹는다 — 정보바를 가리면 배율 텍스트가 겹쳐 읽히지 않는다. }
  var LBottom := ClientHeight - InfoBarHeight - LM;
  var LLeft := (ClientWidth - LW) div 2;

  Result := Rect(LLeft, LBottom - LH, LLeft + LW, LBottom);
end;

function TImageBox.ZoomTrackRect: TRect;
begin
  Result := Default(TRect);
  var LBar := ZoomBarRect;
  if LBar.IsEmpty then
  begin
    Exit;
  end;

  var LBtn := MulDiv(ZOOMBAR_BTN, CurrentPPI, 96);
  var LPad := MulDiv(ZOOMBAR_PAD, CurrentPPI, 96);

  { 트랙은 [-] 와 [+] 사이 — 단추만 남은 바에서는 비어 있다. }
  Result := Rect(LBar.Left + LBtn + LPad, LBar.Top + LPad,
    ZoomBarButtonRect(izpZoomIn).Left - LPad, LBar.Bottom - LPad);
  if Result.Right <= Result.Left then
  begin
    Result := Default(TRect);
  end;
end;

{ [-] [트랙] [+] [맞춤] [1:1] [새 창] — 새 창은 OpensWindow 일 때만 }
function TImageBox.ZoomBarButtonRect(APart: TImageZoomPart): TRect;
begin
  Result := Default(TRect);
  var LBar := ZoomBarRect;
  if LBar.IsEmpty then
  begin
    Exit;
  end;

  var LBtn := MulDiv(ZOOMBAR_BTN, CurrentPPI, 96);
  if APart = izpZoomOut then
  begin
    Exit(Rect(LBar.Left, LBar.Top, LBar.Left + LBtn, LBar.Bottom));
  end;

  if (APart in [izpNone, izpTrack]) or ((APart = izpWindow) and not FOpensWindow) then
  begin
    Exit;
  end;

  { 오른쪽 끝에서 몇 번째 }
  var LFromRight := Ord(if FOpensWindow then izpWindow else izpActualSize) - Ord(APart);
  var LRight := LBar.Right - LFromRight * LBtn;
  Result := Rect(LRight - LBtn, LBar.Top, LRight, LBar.Bottom);
end;

{ 배율 슬라이더는 <b>로그 눈금</b>이다. 0.05~40 을 선형으로 놓으면 1.0(100%)이 왼쪽 끝
  2.4% 지점에 붙어 실사용 구간이 거의 전부 왼쪽 몇 픽셀에 몰린다. }
function TImageBox.ZoomFromTrackX(AX: Integer): Double;
begin
  var LTrack := ZoomTrackRect;
  if LTrack.Width <= 0 then
  begin
    Exit(FZoom);
  end;

  var LT := EnsureRange((AX - LTrack.Left) / LTrack.Width, 0.0, 1.0);
  Result := IMAGE_ZOOM_MIN * Power(IMAGE_ZOOM_MAX / IMAGE_ZOOM_MIN, LT);
end;

function TImageBox.ZoomBarPartAt(AX, AY: Integer): TImageZoomPart;
begin
  Result := izpNone;
  var LBar := ZoomBarRect;
  if LBar.IsEmpty or not PtInRect(LBar, Point(AX, AY)) then
  begin
    Exit;
  end;

  for var LPart in [izpZoomOut, izpZoomIn, izpFit, izpActualSize, izpWindow] do
  begin
    if PtInRect(ZoomBarButtonRect(LPart), Point(AX, AY)) then
    begin
      Exit(LPart);
    end;
  end;

  Result := izpTrack;
end;

{ 바로 배율을 바꿀 때는 <b>뷰 중심</b>을 기준으로 확대/축소한다. 휠은 커서 위치를 기준으로
  하지만 바에는 커서가 이미지 위에 없으므로, 중심을 잡지 않으면 화면이 튄다. }
procedure TImageBox.SetZoomCentered(AValue: Double);
begin
  if FZoomOutToFit and (AValue <= FitZoom * 1.001) then
  begin
    Fit;
    Exit;
  end;

  ZoomAround(AValue, ViewCenter);
end;

procedure TImageBox.SetOpensWindow(AValue: Boolean);
begin
  if FOpensWindow <> AValue then
  begin
    FOpensWindow := AValue;
    Invalidate;
  end;
end;

procedure TImageBox.SetShowZoomBar(AValue: Boolean);
begin
  if FShowZoomBar = AValue then
  begin
    Exit;
  end;

  FShowZoomBar := AValue;
  Invalidate;
end;

procedure TImageBox.DrawZoomBar;
begin
  var LBar := ZoomBarRect;
  if LBar.IsEmpty then
  begin
    Exit;
  end;

  { 줌 슬라이더 어휘 — SCQueryBuilder/SCErdViewer 의 줌 슬라이더와 동일 개념 재사용:
    필 배경/테두리=::box, 버튼(+/-/1:1)=::button, 트랙=::separator, 썸=::scrollbar. }
  var LBoxStyle := ResolvedPartStyle('box', ssNormal);
  var LButtonStyle := ResolvedPartStyle('button', ssNormal);
  var LSepStyle := ResolvedPartStyle('separator', ssNormal);
  var LScrollStyle := ResolvedPartStyle('scrollbar', ssNormal);

  var LR := LBar.Height div 2;
  var LFg: TColor;
  ResolveStyleColor(LButtonStyle.Fg, Theme('text'), LFg);

  { 이미지 위에 얹히므로 불투명 알약으로 깐다 — 반투명이면 밝은 사진 위에서 안 보인다. }
  var LBoxBg: TColor;
  ResolveStyleColor(LBoxStyle.Bg, Theme('surface'), LBoxBg);
  D2D.FillRoundRect(LBar, LR, LBoxBg, 0.94);

  var LBoxBorder: TColor;
  ResolveStyleColor(LBoxStyle.BorderColor, Theme('border'), LBoxBorder);
  D2D.DrawRoundRectOutline(LBar, LR, LBoxBorder, 1.0, 1.0);

  var LCY := LBar.Top + LBar.Height div 2;
  var LSign := MulDiv(5, CurrentPPI, 96);

  { [-] 축소 }
  var LOutCX := ZoomBarButtonRect(izpZoomOut).CenterPoint.X;
  D2D.DrawLine(LOutCX - LSign, LCY, LOutCX + LSign, LCY, LFg, 1.0, STROKE_THIN);

  { [+] 확대 }
  var LInCX := ZoomBarButtonRect(izpZoomIn).CenterPoint.X;
  D2D.DrawPlus(LInCX, LCY, LSign * 2, LFg, 1.0, STROKE_THIN);

  { [1:1] 원본 크기 }
  D2D.SetFont(Font.Name, Font.Size);
  D2D.DrawTextRect(ZoomBarButtonRect(izpActualSize), '1:1', taCenter, LFg, 0.9, 0, False);

  { [맞춤] 네 귀퉁이 }
  var LFitCX := ZoomBarButtonRect(izpFit).CenterPoint.X;
  var LArm := MulDiv(3, CurrentPPI, 96);
  for var LSideX in [-1, 1] do
  begin
    for var LSideY in [-1, 1] do
    begin
      var LCornerX := LFitCX + LSideX * LSign;
      var LCornerY := LCY + LSideY * LSign;
      D2D.DrawLine(LCornerX, LCornerY, LCornerX - LSideX * LArm, LCornerY, LFg, 1.0, STROKE_THIN);
      D2D.DrawLine(LCornerX, LCornerY, LCornerX, LCornerY - LSideY * LArm, LFg, 1.0, STROKE_THIN);
    end;
  end;

  { [새 창] 열린 네모에서 오른쪽 위로 나가는 화살표 }
  if FOpensWindow then
  begin
    var LCX := ZoomBarButtonRect(izpWindow).CenterPoint.X;
    D2D.DrawLine(LCX - 1, LCY - LSign + 1, LCX - LSign, LCY - LSign + 1, LFg, 1.0, STROKE_THIN);
    D2D.DrawLine(LCX - LSign, LCY - LSign + 1, LCX - LSign, LCY + LSign, LFg, 1.0, STROKE_THIN);
    D2D.DrawLine(LCX - LSign, LCY + LSign, LCX + LSign - 1, LCY + LSign, LFg, 1.0, STROKE_THIN);
    D2D.DrawLine(LCX + LSign - 1, LCY + LSign, LCX + LSign - 1, LCY + 1, LFg, 1.0, STROKE_THIN);
    D2D.DrawLine(LCX, LCY, LCX + LSign, LCY - LSign, LFg, 1.0, STROKE_THIN);
    D2D.DrawLine(LCX + LSign, LCY - LSign, LCX + LSign - LArm, LCY - LSign, LFg, 1.0, STROKE_THIN);
    D2D.DrawLine(LCX + LSign, LCY - LSign, LCX + LSign, LCY - LSign + LArm, LFg, 1.0, STROKE_THIN);
  end;

  { 트랙 + 썸 }
  var LTrack := ZoomTrackRect;
  if LTrack.IsEmpty then
  begin
    Exit;
  end;

  var LMidY := LTrack.Top + LTrack.Height div 2;
  var LLineH := Max(2, MulDiv(2, CurrentPPI, 96));

  var LTrackColor: TColor;
  ResolveStyleColor(LSepStyle.BorderColor, Theme('border'), LTrackColor);
  D2D.FillRoundRect(Rect(LTrack.Left, LMidY - LLineH div 2, LTrack.Right, LMidY + LLineH div 2),
    LLineH div 2, LTrackColor);

  { 배율 → 트랙 위치. ZoomFromTrackX 의 역함수다 — 한쪽만 고치면 썸이 실제 배율과 어긋난다. }
  var LT := Ln(Max(ShownZoom, IMAGE_ZOOM_MIN) / IMAGE_ZOOM_MIN) / Ln(IMAGE_ZOOM_MAX / IMAGE_ZOOM_MIN);
  LT := EnsureRange(LT, 0.0, 1.0);

  var LThumbR := MulDiv(ZOOMBAR_THUMB, CurrentPPI, 96) div 2;
  var LThumbX := LTrack.Left + Round(LT * LTrack.Width);

  var LThumbRect := Rect(LThumbX - LThumbR, LMidY - LThumbR, LThumbX + LThumbR, LMidY + LThumbR);
  var LThumbFill: TColor;
  ResolveStyleColor(LScrollStyle.Fg, Theme('accent'), LThumbFill);
  D2D.FillCircle(LThumbX, LMidY, LThumbR, LThumbFill);
  D2D.DrawEllipse(LThumbRect, LTrackColor, 1.0, 1.0);
end;

procedure TImageBox.PaintOverlay(AD2D: TD2DCanvas);
begin
  { 기본은 덧그릴 것이 없다 — 파생이 재정의한다. }
end;

procedure TImageBox.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LStyle := ResolvedStyle(ssNormal);
  var LBg: TColor;
  ResolveStyleColor(LStyle.Bg, Theme('bg'), LBg);
  D2D.FillRect(ClientRect, LBg);

  EnsureBitmap;
  if FBitmap <> nil then
  begin
    D2D.DrawBitmap(FBitmap, ImageRect, 1.0, FQuality);
  end;

  if FShowInfo then
  begin
    { 하단 정보 스트립 — ContentPanel/MonthCalendar 의 ::footer 와 같은 개념 재사용 }
    var LFooterStyle := ResolvedPartStyle('footer', ssNormal);
    var LInfoRect := Rect(0, ClientHeight - InfoBarHeight, ClientWidth, ClientHeight);
    var LFooterBg: TColor;
    ResolveStyleColor(LFooterStyle.Bg, Theme('surface'), LFooterBg);
    D2D.FillRect(LInfoRect, LFooterBg);
    if FInfoText <> '' then
    begin
      D2D.SetFont(Font.Name, Font.Size);
      var LFooterFg: TColor;
      ResolveStyleColor(LFooterStyle.Fg, Theme('text.secondary'), LFooterFg);
      D2D.DrawTextRect(LInfoRect, FInfoText, taCenter, LFooterFg, 0.8, 0, False);
    end;
  end;
  if ZoomBarVisible then
  begin
    DrawZoomBar;
  end;

  PaintOverlay(D2D);

  DrawBorder;
  DrawBorderEdges;

  { 포커스 링 — 탭으로 닿게 해 놓고 표시가 없으면 어디에 있는지 알 수 없어
    탭을 켠 뜻이 없다. }
  if FShowFocusRing and Focused and Enabled then
  begin
    D2D.DrawRect(ClientRect, Theme('border.focus'), 1.0, Sc(1.5));
  end;
end;

procedure TImageBox.ReadImageData(AStream: TStream);
begin
  var LBytes: TBytes;
  SetLength(LBytes, AStream.Size - AStream.Position);
  if Length(LBytes) > 0 then
  begin
    AStream.ReadBuffer(LBytes[0], Length(LBytes));
  end;

  SetData(LBytes);
end;

procedure TImageBox.WriteImageData(AStream: TStream);
begin
  if Length(FData) > 0 then
  begin
    AStream.WriteBuffer(FData[0], Length(FData));
  end;
end;

procedure TImageBox.DefineProperties(AFiler: TFiler);
begin
  inherited;

  // 값이 있을 때만 쓴다 — 빈 이미지에 비어 있는 Data 블록을 남기지 않는다.
  // 주의: 주석 안에 중괄호를 넣지 말 것 — { } 주석이 거기서 닫혀 버린다.
  AFiler.DefineBinaryProperty('Data', ReadImageData, WriteImageData,
    Length(FData) > 0);
end;

procedure TImageBox.SetData(const AValue: TBytes);
begin
  FData := AValue;
  DecodeData;
  ResetView;
  Invalidate;
end;

procedure TImageBox.SetImageData(const ABytes: TBytes);
begin
  SetData(ABytes);
end;

procedure TImageBox.SetDisplayMode(AValue: TImageDisplayMode);
begin
  if FDisplayMode <> AValue then
  begin
    FDisplayMode := AValue;
    FZoomStarted := False;
    ResetView;
    Invalidate;
  end;
end;

procedure TImageBox.SetQuality(AValue: TBitmapQuality);
begin
  if FQuality <> AValue then
  begin
    FQuality := AValue;
    Invalidate;
  end;
end;

procedure TImageBox.SetShowInfo(AValue: Boolean);
begin
  if FShowInfo <> AValue then
  begin
    FShowInfo := AValue;
    Invalidate;
  end;
end;

procedure TImageBox.SetShowFocusRing(AValue: Boolean);
begin
  if FShowFocusRing <> AValue then
  begin
    FShowFocusRing := AValue;
    Invalidate;
  end;
end;

procedure TImageBox.SetZoom(AValue: Double);
begin
  AValue := EnsureRange(AValue, IMAGE_ZOOM_MIN, IMAGE_ZOOM_MAX);
  if not SameValue(FZoom, AValue) then
  begin
    FZoom := AValue;
    if FDisplayMode = idmZoom then
    begin
      Invalidate;
    end;
  end;
end;

{$POINTERMATH ON}   // 주의: 아래 편집 루틴은 PCardinal 을 인덱스로 다룬다(기본은 꺼져 있다)

{ 편집 결과를 반영하는 공통 경로.

  주의: <b>FData 도 함께 다시 인코딩</b>한다. FBgra 만 바꾸면 화면과 ExportToFile 은 편집본을,
    SaveToFile/SaveToStream 은 <b>편집 전 원본</b>을 쓰게 되어 "저장했더니 회전이 사라졌다"가
    된다(SaveToStream 은 FData 를 그대로 흘려보낸다). }
procedure TImageBox.ApplyEditedPixels(const APixels: TBytes; AWidth, AHeight: Integer);
begin
  if (AWidth <= 0) or (AHeight <= 0) or (Length(APixels) < AWidth * AHeight * 4) then
  begin
    Exit;
  end;

  FBgra := APixels;
  FImgW := AWidth;
  FImgH := AHeight;
  FBitmap := nil;   // 크기가 바뀌었으므로 다음 EnsureBitmap 에서 재생성

  { 편집본을 PNG 로 다시 인코딩해 원본 바이트를 교체한다. 실패하면 최소한 옛 바이트가
    남지 않도록 비운다 — 낡은 바이트를 저장하는 것보다 저장이 안 되는 편이 낫다. }
  var LStream := TMemoryStream.Create;
  try
    try
      var LImg := Vcl.Image.TImageData.FromPixels(@FBgra[0], FImgW, FImgH, FImgW * 4, pfBGRA8);
      LImg.SaveToStream(LStream, ifPNG);

      LStream.Position := 0;
      SetLength(FData, LStream.Size);
      if LStream.Size > 0 then
      begin
        LStream.ReadBuffer(FData[0], LStream.Size);
      end;
    except
      on E: Exception do
      begin
        TLog.Instance.Warn(
          SRes(@SImageBoxReencodeFailedFormat, [E.ClassName, E.Message]), 'ImageBox');
        FData := nil;
      end;
    end;
  finally
    LStream.Free;
  end;

  FInfoText := Format('%d x %d', [FImgW, FImgH]);
  ResetView;
  Invalidate;
end;

procedure TImageBox.RotateRight;
begin
  if not HasImage then
  begin
    Exit;
  end;

  var LW := FImgW;
  var LH := FImgH;
  var LDst: TBytes;
  SetLength(LDst, LW * LH * 4);

  var LSrc := PCardinal(FBgra);
  var LOut := PCardinal(LDst);

  { 시계 방향 90도 — 원본 (x, y) → 결과 (LH-1-y, x). 결과 폭은 LH 다. }
  for var Y := 0 to LH - 1 do
  begin
    for var X := 0 to LW - 1 do
    begin
      var LDstX := LH - 1 - Y;
      var LDstY := X;
      LOut[LDstY * LH + LDstX] := LSrc[Y * LW + X];
    end;
  end;

  ApplyEditedPixels(LDst, LH, LW);
end;

procedure TImageBox.RotateLeft;
begin
  if not HasImage then
  begin
    Exit;
  end;

  var LW := FImgW;
  var LH := FImgH;
  var LDst: TBytes;
  SetLength(LDst, LW * LH * 4);

  var LSrc := PCardinal(FBgra);
  var LOut := PCardinal(LDst);

  { 반시계 90도 — 원본 (x, y) → 결과 (y, LW-1-x). }
  for var Y := 0 to LH - 1 do
  begin
    for var X := 0 to LW - 1 do
    begin
      var LDstX := Y;
      var LDstY := LW - 1 - X;
      LOut[LDstY * LH + LDstX] := LSrc[Y * LW + X];
    end;
  end;

  ApplyEditedPixels(LDst, LH, LW);
end;

procedure TImageBox.FlipHorizontal;
begin
  if not HasImage then
  begin
    Exit;
  end;

  var LDst: TBytes;
  SetLength(LDst, FImgW * FImgH * 4);

  var LSrc := PCardinal(FBgra);
  var LOut := PCardinal(LDst);

  for var Y := 0 to FImgH - 1 do
  begin
    for var X := 0 to FImgW - 1 do
    begin
      LOut[Y * FImgW + (FImgW - 1 - X)] := LSrc[Y * FImgW + X];
    end;
  end;

  ApplyEditedPixels(LDst, FImgW, FImgH);
end;

procedure TImageBox.FlipVertical;
begin
  if not HasImage then
  begin
    Exit;
  end;

  var LDst: TBytes;
  SetLength(LDst, FImgW * FImgH * 4);

  var LSrc := PCardinal(FBgra);
  var LOut := PCardinal(LDst);

  { 행 단위로 통째로 옮긴다 — 픽셀 루프보다 빠르고 의도도 분명하다. }
  for var Y := 0 to FImgH - 1 do
  begin
    Move(LSrc[Y * FImgW], LOut[(FImgH - 1 - Y) * FImgW], FImgW * 4);
  end;

  ApplyEditedPixels(LDst, FImgW, FImgH);
end;

procedure TImageBox.Crop(const ARect: TRect);
begin
  if not HasImage then
  begin
    Exit;
  end;

  { 범위를 벗어난 영역은 잘라 들어간다 — 밖을 읽으면 접근 위반이다. }
  var LLeft := EnsureRange(ARect.Left, 0, FImgW);
  var LTop := EnsureRange(ARect.Top, 0, FImgH);
  var LRight := EnsureRange(ARect.Right, 0, FImgW);
  var LBottom := EnsureRange(ARect.Bottom, 0, FImgH);

  var LW := LRight - LLeft;
  var LH := LBottom - LTop;

  if (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  var LDst: TBytes;
  SetLength(LDst, LW * LH * 4);

  var LSrc := PCardinal(FBgra);
  var LOut := PCardinal(LDst);

  for var Y := 0 to LH - 1 do
  begin
    Move(LSrc[(LTop + Y) * FImgW + LLeft], LOut[Y * LW], LW * 4);
  end;

  ApplyEditedPixels(LDst, LW, LH);
end;

{$POINTERMATH OFF}

procedure TImageBox.ResetView;
begin
  if FZoomStarted then
  begin
    FZoomStarted := False;
    FDisplayMode := FStartMode;
  end;

  Invalidate;
  FZoom := 1.0;
  { Zoom 모드 초기 오프셋 = 중앙 }
  if (FImgW > 0) and (FImgH > 0) then
  begin
    var LViewH := ClientHeight - InfoBarHeight;
    FOffset := Point((ClientWidth - FImgW) div 2, (LViewH - FImgH) div 2);
  end
  else
  begin
    FOffset := Point(0, 0);
  end;
end;

function TImageBox.HasImage: Boolean;
begin
  Result := (FImgW > 0) and (FImgH > 0);
end;

procedure TImageBox.Clear;
begin
  SetImageData(nil);
end;

procedure TImageBox.DblClick;
begin
  inherited;
  { 줌바 단추를 빨리 누른 것이다 — 불러오기 창을 띄우지 않는다. }
  if FPressedBar then
  begin
    Exit;
  end;

  if not FReadOnly then
  begin
    Execute;
  end
  else
  if FOpensWindow then
  begin
    OpenInWindow;
  end;
end;

function TImageBox.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  if HasImage then
  begin
    { 휠 확대/축소 — 커서 아래 지점을 고정 유지 }
    ZoomBy(if AWheelDelta > 0 then ZOOM_WHEEL_STEP else 1 / ZOOM_WHEEL_STEP, ScreenToClient(AMousePos));
    Result := True;
  end
  else
  begin
    Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  end;
end;

procedure TImageBox.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 주의: 줌바 판정이 먼저다. 팬이 먼저 걸리면 바를 누른 순간 이미지가 끌려간다. }
  var LPart := ZoomBarPartAt(AX, AY);
  FPressedBar := LPart <> izpNone;
  if LPart <> izpNone then
  begin
    case LPart of
      izpZoomOut:
        begin
          ZoomOut;
        end;

      izpZoomIn:
        begin
          ZoomIn;
        end;

      izpFit:
        begin
          Fit;
        end;

      izpActualSize:
        begin
          ActualSize;
        end;

      izpWindow:
        begin
          OpenInWindow;
        end;

      izpTrack:
        begin
          FZoomDragging := True;
          SetZoomCentered(ZoomFromTrackX(AX));
        end;
    end;

    Exit;
  end;

  if (FDisplayMode = idmZoom) and HasImage then
  begin
    FPanning := True;
    FPanStart := Point(AX, AY);
    FPanOrigin := FOffset;
  end;
end;

procedure TImageBox.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FZoomDragging then
  begin
    SetZoomCentered(ZoomFromTrackX(AX));
    Exit;
  end;

  if FPanning then
  begin
    FOffset := Point(FPanOrigin.X + (AX - FPanStart.X), FPanOrigin.Y + (AY - FPanStart.Y));
    Invalidate;
    Exit;
  end;

  var LHot := ZoomBarPartAt(AX, AY);
  if LHot <> FZoomBarHot then
  begin
    FZoomBarHot := LHot;
    Invalidate;
  end;
end;

procedure TImageBox.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  FPanning := False;
  FZoomDragging := False;
end;

function TImageBox.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode;

  { 팬을 쓰지 않는 표시 모드에서는 화살표를 가져가지 않는다 — 가져가 놓고 아무 일도
    하지 않으면 그 컨트롤에서 탭 이동이 막힌 것처럼 느껴진다. }
  if FDisplayMode = idmZoom then
  begin
    Result := Result or DLGC_WANTARROWS;
  end;
end;

procedure TImageBox.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if not Enabled or (FImgW = 0) then
  begin
    Exit;
  end;

  { 줌 — 마우스 ± 버튼과 <b>같은 배율(1.25)·같은 경로</b>를 탄다. }
  case AKey of
    VK_ADD, VK_OEM_PLUS:
      begin
        ZoomIn;
        AKey := 0;

        Exit;
      end;
    VK_SUBTRACT, VK_OEM_MINUS:
      begin
        ZoomOut;
        AKey := 0;

        Exit;
      end;
    Ord('0'), VK_NUMPAD0:
      begin
        if ssCtrl in AShift then
        begin
          ActualSize;
          AKey := 0;
        end;

        Exit;
      end;
  end;

  if FDisplayMode <> idmZoom then
  begin
    Exit;
  end;

  { 팬 — 한 번에 컨트롤의 1/10 씩. Ctrl 을 잡으면 1px 씩 미세 조정. }
  var LStep := System.Math.Max(1, Width div 10);
  if ssCtrl in AShift then
  begin
    LStep := 1;
  end;

  var LDX := 0;
  var LDY := 0;
  case AKey of
    VK_LEFT:
      begin
        LDX := LStep;
      end;
    VK_RIGHT:
      begin
        LDX := -LStep;
      end;
    VK_UP:
      begin
        LDY := LStep;
      end;
    VK_DOWN:
      begin
        LDY := -LStep;
      end;
  else
    Exit;
  end;

  FOffset := Point(FOffset.X + LDX, FOffset.Y + LDY);
  Invalidate;
  AKey := 0;
end;

function TImageBox.Execute: Boolean;
begin
  Result := False;
  var LDialog := TOpenDialog.Create(nil);
  try
    LDialog.Filter := SRes(@SImageBoxFilter);
    LDialog.Options := LDialog.Options + [ofFileMustExist];
    if LDialog.Execute then
    begin
      LoadFromFile(LDialog.FileName);
      Result := True;
    end;
  finally
    LDialog.Free;
  end;
end;

procedure TImageBox.LoadFromFile(const AFileName: string);
begin
  var LStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TImageBox.LoadFromStream(const AStream: TStream);
begin
  var LBytes: TBytes;
  SetLength(LBytes, AStream.Size - AStream.Position);
  if Length(LBytes) > 0 then
  begin
    AStream.ReadBuffer(LBytes[0], Length(LBytes));
  end;

  SetImageData(LBytes);
end;

function TImageBox.LoadFromURL(const AUrl: string; ATimeoutMs: Integer): Boolean;
begin
  Result := False;
  try
    { 네트워크 층을 모른다: 등록된 받기 함수(Net.UrlFetch)가 받는다. 비2xx 는 그 함수가 예외로 알린다. }
    var LBytes := TUrlFetch.Get(AUrl, ATimeoutMs);
    if Length(LBytes) = 0 then
    begin
      TLog.Instance.Warn(SRes(@SImageBoxUrlLoadEmptyBodyFormat, [AUrl]), 'ImageBox');
      Exit;
    end;

    SetImageData(LBytes);
    Result := True;
  except
    on E: Exception do
    begin
      // 실패를 반환값으로 통보하므로 예외는 로깅 후 흡수(호출자는 False 로 판별)
      TLog.Instance.Warn(SRes(@SImageBoxUrlLoadFailedFormat, [AUrl, E.ClassName, E.Message]), 'ImageBox');
    end;
  end;
end;

procedure TImageBox.SaveToFile(const AFileName: string);
begin
  if Length(FData) = 0 then
  begin
    Exit;
  end;

  var LStream := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TImageBox.SaveToStream(const AStream: TStream);
begin
  if Length(FData) > 0 then
  begin
    AStream.WriteBuffer(FData[0], Length(FData));
  end;
end;

function TImageBox.ExportToFile(const AFileName: string; AQuality: Integer): Boolean;
begin
  Result := False;
  if not HasImage then
  begin
    Exit;
  end;

  { FBGraphics 코어: BGRA 버퍼 → IImage → 확장자 형식(ifAuto)으로 인코딩 }
  try
    var LImg := Vcl.Image.TImageData.FromPixels(@FBgra[0], FImgW, FImgH, FImgW * 4, pfBGRA8);
    LImg.SaveToFile(AFileName, ifAuto, AQuality);
    Result := True;
  except
    on E: Exception do
    begin
      Result := False;
    end;
  end;
end;

procedure TImageBox.CopyToClipboard;
begin
  if not HasImage then
  begin
    Exit;
  end;

  var LBmp := TBitmap.Create;
  try
    LBmp.PixelFormat := pf32bit;
    LBmp.SetSize(FImgW, FImgH);
    LBmp.AlphaFormat := afIgnored;
    for var Y := 0 to FImgH - 1 do
    begin
      Move(FBgra[Y * FImgW * 4], PCardinal(LBmp.ScanLine[Y])^, FImgW * 4);
    end;

    try
      Clipboard.Assign(LBmp);
    except
      on E: Exception do
      begin
        // 클립보드는 타 프로세스가 점유 중일 수 있음 — 실패는 로깅 후 조용히 리턴
        TLog.Instance.Warn(SRes(@SImageBoxClipboardCopyFailedFormat, [E.ClassName, E.Message]), 'ImageBox');
      end;
    end;
  finally
    LBmp.Free;
  end;
end;

function TImageBox.CanPaste: Boolean;
begin
  Result := Clipboard.HasFormat(CF_BITMAP) or Clipboard.HasFormat(CF_DIB);
end;

procedure TImageBox.PasteFromClipboard;
begin
  if FReadOnly or not CanPaste then
  begin
    Exit;
  end;

  var LBmp := TBitmap.Create;
  var LStream := TMemoryStream.Create;
  try
    try
      LBmp.Assign(Clipboard);
    except
      on E: Exception do
      begin
        // 클립보드 형식 변환 실패/타 프로세스 점유 — 로깅 후 조용히 리턴
        TLog.Instance.Warn(SRes(@SImageBoxClipboardPasteFailedFormat, [E.ClassName, E.Message]), 'ImageBox');
        Exit;
      end;
    end;
    { PNG 로 인코딩해 원본 바이트(FData)로 보관 → DB·저장 일관성 }
    LBmp.SaveToStream(LStream);   // BMP; 원본형식이 없으므로 BMP 바이트로 보관
    LStream.Position := 0;
    var LBytes: TBytes;
    SetLength(LBytes, LStream.Size);
    if LStream.Size > 0 then
    begin
      LStream.ReadBuffer(LBytes[0], LStream.Size);
    end;

    SetImageData(LBytes);
  finally
    LStream.Free;
    LBmp.Free;
  end;
end;

procedure TImageBox.ThemeChanged;
begin
  inherited;
  Invalidate;
end;

function TImageBox.UIARole: TUIARole;
begin
  Result := urImage;
end;

function TImageBox.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TImageBox.UIAValue: string;
begin
  Result := '';
end;

function TImageBox.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TImageBox.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TImageBox.UIAInvoke;
begin
  // Invoke 패턴 미지원(no-op).
end;

function TImageBox.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TImageBox.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TImageBox.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TImageBox.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원(no-op).
end;

function TImageBox.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TImageBox.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TImageBox.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TImageBox.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TImageBox.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TImageBox.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TImageBox.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TImageBox.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TImageBox.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TImageBox.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TImageBox.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}


{$REGION 'TImageOverlay'}

// 이미지를 박스에 aspect-fit 크기로 맞춘다. 업스케일 금지(원본보다 크게 안 함).
procedure ComputeOverlayFit(ASrcW, ASrcH, ABoxW, ABoxH: Integer; out AW, AH: Integer);
begin
  if (ASrcW <= 0) or (ASrcH <= 0) then
  begin
    AW := ABoxW;
    AH := ABoxH;
    Exit;
  end;

  var LScale := Min(ABoxW / ASrcW, ABoxH / ASrcH);
  if LScale > 1.0 then
  begin
    LScale := 1.0;  // 업스케일 금지
  end;

  AW := Max(1, Round(ASrcW * LScale));
  AH := Max(1, Round(ASrcH * LScale));
end;

constructor TImageOverlay.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FHoverBtn := -1;
  FIndex := 0;
  FNeedDecode := True;
  FDisplayRect := Default(TRect);
  FZoom := 1.0;
  TabStop := True;
end;

destructor TImageOverlay.Destroy;
begin
  if Assigned(FFetchOwner) then
  begin
    FFetchOwner.RemoveFreeNotification(Self);
    FFetchOwner := nil;
  end;

  ClearBitmap;
  inherited Destroy;
end;

procedure TImageOverlay.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  // FOnFetch 핸들러를 소유한 컴포넌트가 먼저 해제되는 경우 — 댕글링 메서드
  // 포인터 호출(UAF)을 막기 위해 콜백을 끊고 오버레이도 닫는다.
  if (AOperation = opRemove) and (AComponent = FFetchOwner) then
  begin
    FFetchOwner := nil;
    FOnFetch := nil;
    CloseOverlay;
  end;
end;

function TImageOverlay.BtnMargin: Integer;
begin
  Result := MulDiv(16, CurrentPPI, 96);
end;

function TImageOverlay.BtnRadius: Integer;
begin
  Result := MulDiv(20, CurrentPPI, 96);
end;

function TImageOverlay.CloseCenter: TPoint;
begin
  var LR := BtnRadius;
  var LM := BtnMargin;
  Result := Point(ClientWidth - LM - LR, LM + LR);
end;

function TImageOverlay.PrevCenter: TPoint;
begin
  var LR := BtnRadius;
  var LM := BtnMargin;
  Result := Point(LM + LR, ClientHeight div 2);
end;

function TImageOverlay.NextCenter: TPoint;
begin
  var LR := BtnRadius;
  var LM := BtnMargin;
  Result := Point(ClientWidth - LM - LR, ClientHeight div 2);
end;

procedure TImageOverlay.ClearBitmap;
begin
  FBitmap := nil;
  FBgraBuf := nil;
  FBitmapW := 0;
  FBitmapH := 0;
end;

// 현재 줌/오프셋을 반영한 이미지 표시 사각형(클라이언트 좌표).
function TImageOverlay.ImageDisplayRect: TRect;
begin
  if (FBitmapW <= 0) or (FBitmapH <= 0) then
  begin
    Result := Default(TRect);
    Exit;
  end;

  var LW := Max(1, Round(FBitmapW * FZoom));
  var LH := Max(1, Round(FBitmapH * FZoom));
  Result := Rect(FOffset.X, FOffset.Y, FOffset.X + LW, FOffset.Y + LH);
end;

// 현재 줌 기준으로 이미지를 클라이언트 중앙에 배치한다.
procedure TImageOverlay.RecenterImage;
begin
  var LW := Max(1, Round(FBitmapW * FZoom));
  var LH := Max(1, Round(FBitmapH * FZoom));
  FOffset := Point((ClientWidth - LW) div 2, (ClientHeight - LH) div 2);
end;

function TImageOverlay.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  if Result then
  begin
    Exit;
  end;

  if (not FZoomEnabled) or (FBitmap = nil) then
  begin
    Exit;
  end;

  var LPt := ScreenToClient(AMousePos);
  var LOld := FZoom;
  var LFactor := 1.2;
  if AWheelDelta < 0 then
  begin
    LFactor := 1.0 / 1.2;
  end;

  var LNew := EnsureRange(LOld * LFactor, 1.0, 8.0);
  if SameValue(LNew, LOld) then
  begin
    Exit;
  end;

  { 커서 아래 지점을 고정한 채 확대/축소(uniform scale about cursor) }
  FOffset.X := Round(LPt.X - (LPt.X - FOffset.X) * (LNew / LOld));
  FOffset.Y := Round(LPt.Y - (LPt.Y - FOffset.Y) * (LNew / LOld));
  FZoom := LNew;

  if FZoom <= 1.0 then
  begin
    RecenterImage;
  end;

  Invalidate;
  Result := True;
end;

procedure TImageOverlay.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FPanning then
  begin
    FPanning := False;
  end;
end;

procedure TImageOverlay.CloseOverlay;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // 자기 자신 비동기 해제 — CM_RELEASE 를 직접 핸들(CMRelease)해 Free.
  // (CM_RELEASE 는 TWinForm 만 기본 처리하므로 컨트롤은 자체 핸들러가 필요하다.)
  if HandleAllocated then
  begin
    PostMessage(Handle, CM_RELEASE, 0, 0);
  end
  else
  begin
    Free;
  end;
end;

procedure TImageOverlay.CMRelease(var AMsg: TMessage);
begin
  Free;
end;

procedure TImageOverlay.DecodeCurrent;
begin
  FBgraBuf := nil;
  FBitmapW := 0;
  FBitmapH := 0;

  if Length(FSources) = 0 then
  begin
    Exit;
  end;

  var LSource := FSources[FIndex];
  var LImg: IImage := nil;
  try
    if LSource.Kind = okFile then
    begin
      LImg := Vcl.Image.TImageData.FromFile(LSource.Path);
    end
    else
    begin
      var LFetchData: TBytes := nil;
      if Assigned(FOnFetch) then
      begin
        FOnFetch(Self, LSource.Key, LFetchData);
      end;

      if Length(LFetchData) = 0 then
      begin
        Exit;
      end;

      LImg := Vcl.Image.TImageData.FromBytes(LFetchData);
    end;

    if (LImg = nil) or LImg.IsEmpty then
    begin
      Exit;
    end;

    var LFitW: Integer;
    var LFitH: Integer;
    ComputeOverlayFit(LImg.Width, LImg.Height, ClientWidth, ClientHeight, LFitW, LFitH);
    ExtractBgra(LImg, LFitW, LFitH, FBgraBuf, FBitmapW, FBitmapH);   // premultiply 포함
  except
    on E: Exception do
    begin
      FBgraBuf := nil;
      FBitmapW := 0;
      FBitmapH := 0;
    end;
  end;
end;

function TImageOverlay.HitButton(AX, AY: Integer): Integer;
var
  LR: Integer;
  LC: TPoint;
  LDX: Integer;
  LDY: Integer;
begin
  Result := -1;
  LR := BtnRadius;

  // 닫기(0) — 우상단
  LC := CloseCenter;
  LDX := AX - LC.X;
  LDY := AY - LC.Y;
  if LDX * LDX + LDY * LDY <= LR * LR then
  begin
    Result := 0;
    Exit;
  end;

  // 이전/다음: 항목 2개 이상일 때만 히트 검사
  if Length(FSources) <= 1 then
  begin
    Exit;
  end;

  // 이전(1) — 좌중앙
  LC := PrevCenter;
  LDX := AX - LC.X;
  LDY := AY - LC.Y;
  if LDX * LDX + LDY * LDY <= LR * LR then
  begin
    Result := 1;
    Exit;
  end;

  // 다음(2) — 우중앙
  LC := NextCenter;
  LDX := AX - LC.X;
  LDY := AY - LC.Y;
  if LDX * LDX + LDY * LDY <= LR * LR then
  begin
    Result := 2;
    Exit;
  end;
end;

procedure TImageOverlay.PaintButton(ACX, ACY, ARadius, ABtnIndex: Integer);
begin
  var LHover := (ABtnIndex = FHoverBtn);
  var LBgAlpha: Single;
  if LHover then
  begin
    LBgAlpha := 0.45;
  end
  else
  begin
    LBgAlpha := 0.28;
  end;

  // 원형 반투명 배경 — 이미지가 비치도록 옅게
  D2D.FillCircle(ACX, ACY, ARadius, $000000, LBgAlpha);

  // 호버 시 accent 테두리 — ::button 파트 재사용(미지정 시 기존 리터럴 = 회귀 0)
  if LHover then
  begin
    var LHoverBorder: TColor;
    ResolveStyleColor(ResolvedPartStyle('button', ssHover).BorderColor, Theme('accent'), LHoverBorder);
    D2D.DrawEllipse(
      Rect(ACX - ARadius, ACY - ARadius, ACX + ARadius, ACY + ARadius),
      LHoverBorder, 0.9, Single(Max(1, MulDiv(1, CurrentPPI, 96))));
  end;

  var LGS := MulDiv(8, CurrentPPI, 96);
  var LLW := Single(Max(1, MulDiv(2, CurrentPPI, 96)));

  // 글리프
  if ABtnIndex = 0 then
  begin
    // 닫기: X 두 대각선
    D2D.DrawLine(ACX - LGS, ACY - LGS, ACX + LGS, ACY + LGS, $FFFFFF, 0.95, LLW);
    D2D.DrawLine(ACX + LGS, ACY - LGS, ACX - LGS, ACY + LGS, $FFFFFF, 0.95, LLW);
  end
  else
  if ABtnIndex = 1 then
  begin
    // 이전: ◀ 왼쪽 삼각형
    D2D.DrawArrow(ACX, ACY, adLeft, $FFFFFF, LGS);
  end
  else
  begin
    // 다음: ▶ 오른쪽 삼각형
    D2D.DrawArrow(ACX, ACY, adRight, $FFFFFF, LGS);
  end;
end;

procedure TImageOverlay.Paint;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // 인덱스 변경 또는 크기 변경 시 재디코드 — 반드시 BeginDraw 이전에 수행.
  // 디코드는 파일 IO·사용자 콜백(FOnFetch)을 실행하므로 BeginDraw~EndDraw 사이에서
  // 호출하면 재진입(중첩 paint·메시지 처리)으로 D2D 프레임이 오염될 수 있다.
  if FNeedDecode then
  begin
    // 플래그를 먼저 내려 콜백에서 발생하는 중첩 Paint 의 재귀 디코드를 차단
    FNeedDecode := False;
    ClearBitmap;
    FDisplayRect := Default(TRect);
    DecodeCurrent;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  try
    // 디바이스 로스(렌더타깃 재생성) 감지 → 비트맵 무효화.
    // RenderTarget in-place 재생성으로 D2D 포인터는 불변 → DeviceGeneration 으로 감지.
    if D2D.DeviceGeneration <> FLastDeviceGen then
    begin
      FBitmap := nil;
      FLastDeviceGen := D2D.DeviceGeneration;
    end;

    // D2D 비트맵 생성 — BGRA 있고 비트맵 없을 때(디바이스 로스 복구 포함)
    if (FBitmap = nil) and (Length(FBgraBuf) > 0) then
    begin
      FBitmap := D2D.CreateBitmapFromBuffer(PCardinal(@FBgraBuf[0]), FBitmapW, FBitmapH);
    end;

    // 어두운 배경
    D2D.FillRect(ClientRect, $000000, 1.0);

    // 이미지 배치 — 줌≤1(또는 줌 비활성)은 중앙, 줌인 상태는 FOffset/FZoom 반영
    if FBitmap <> nil then
    begin
      if FZoom <= 1.0 then
      begin
        RecenterImage;
      end;

      FDisplayRect := ImageDisplayRect;
      D2D.DrawBitmap(FBitmap, FDisplayRect);
    end;

    // 하단 캡션 바 — 파일명 + 인덱스
    if Length(FSources) > 0 then
    begin
      var LCapH := MulDiv(28, CurrentPPI, 96);
      var LCapRect := Rect(0, ClientHeight - LCapH, ClientWidth, ClientHeight);
      var LSource := FSources[FIndex];
      var LCapText: string;
      if LSource.Kind = okFile then
      begin
        LCapText := System.SysUtils.ExtractFileName(LSource.Path);
      end
      else
      begin
        LCapText := LSource.Key;
      end;
      LCapText := Format('%s  [%d / %d]', [LCapText, FIndex + 1, Length(FSources)]);

      D2D.FillRect(LCapRect, $000000, 0.55);
      D2D.DrawTextRect(LCapRect, LCapText, taCenter, $FFFFFF, 0.85);
    end;

    // 오버레이 버튼
    var LR := BtnRadius;
    PaintButton(CloseCenter.X, CloseCenter.Y, LR, 0);

    if Length(FSources) > 1 then
    begin
      PaintButton(PrevCenter.X, PrevCenter.Y, LR, 1);
      PaintButton(NextCenter.X, NextCenter.Y, LR, 2);
    end;
  finally
    D2D.EndDraw;
  end;
end;

procedure TImageOverlay.Resize;
begin
  inherited;
  // 크기 변경 시 fit 크기가 달라지므로 재디코드 + 줌 리셋
  FZoom := 1.0;
  FPanning := False;
  ClearBitmap;
  FDisplayRect := Default(TRect);
  FNeedDecode := True;
end;

procedure TImageOverlay.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  case AKey of
    VK_ESCAPE:
    begin
      AKey := 0;
      CloseOverlay;
    end;
    VK_LEFT:
    begin
      AKey := 0;
      NavigateTo(FIndex - 1);
    end;
    VK_RIGHT:
    begin
      AKey := 0;
      NavigateTo(FIndex + 1);
    end;
    VK_HOME:
    begin
      AKey := 0;
      NavigateTo(0);
    end;
    VK_END:
    begin
      AKey := 0;
      NavigateTo(High(FSources));
    end;
  end;
end;

procedure TImageOverlay.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LBtn := HitButton(AX, AY);

  if LBtn = 0 then
  begin
    CloseOverlay;
  end
  else
  if LBtn = 1 then
  begin
    NavigateTo(FIndex - 1);
  end
  else
  if LBtn = 2 then
  begin
    NavigateTo(FIndex + 1);
  end
  else
  if FZoomEnabled and (FZoom > 1.0) and PtInRect(ImageDisplayRect, Point(AX, AY)) then
  begin
    // 확대 상태에서 이미지 위 드래그 → 팬 시작
    FPanning := True;
    FPanStart := Point(AX, AY);
    FPanOrigin := FOffset;
  end
  else
  if not PtInRect(FDisplayRect, Point(AX, AY)) then
  begin
    // 배경(이미지 밖) 클릭 — 닫기
    CloseOverlay;
  end;
end;

procedure TImageOverlay.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FPanning then
  begin
    FOffset.X := FPanOrigin.X + (AX - FPanStart.X);
    FOffset.Y := FPanOrigin.Y + (AY - FPanStart.Y);
    Invalidate;
    Exit;
  end;

  var LBtn := HitButton(AX, AY);
  if LBtn <> FHoverBtn then
  begin
    FHoverBtn := LBtn;
    Invalidate;
  end;
end;

function TImageOverlay.WantKeyDlgCode: Word;
begin
  Result := DLGC_WANTARROWS;
end;

procedure TImageOverlay.NavigateTo(AIndex: Integer);
begin
  var LN := Length(FSources);
  if LN = 0 then
  begin
    Exit;
  end;

  FIndex := ((AIndex mod LN) + LN) mod LN;
  FZoom := 1.0;          // 새 이미지는 fit 으로 리셋
  FPanning := False;
  ClearBitmap;
  FDisplayRect := Default(TRect);
  FNeedDecode := True;
  Invalidate;
end;

class procedure TImageOverlay.Show(AOwnerForm: TWinControl;
  const ASources: TArray<TOverlaySource>;
  AStartIndex: Integer;
  AOnFetch: TOverlayFetchEvent;
  AZoomEnabled: Boolean);
begin
  if Length(ASources) = 0 then
  begin
    Exit;
  end;

  // 최상위 TWinForm 탐색 — 부모 체인을 올라간다
  var LForm: TWinForm := nil;
  var LCtrl: TWinControl := AOwnerForm;
  while Assigned(LCtrl) do
  begin
    if LCtrl is TWinForm then
    begin
      LForm := TWinForm(LCtrl);
    end;

    LCtrl := LCtrl.Parent;
  end;

  if not Assigned(LForm) then
  begin
    Exit;
  end;

  var LOverlay := TImageOverlay.Create(LForm);
  LOverlay.FSources := ASources;
  LOverlay.FOnFetch := AOnFetch;

  // 콜백 소유 컴포넌트를 free-notification 으로 추적 — 소유자가 오버레이보다 먼저
  // 해제되면 Notification(opRemove)에서 FOnFetch 를 끊어 댕글링 호출을 방지한다.
  if Assigned(AOnFetch) and (TObject(TMethod(AOnFetch).Data) is TComponent) then
  begin
    LOverlay.FFetchOwner := TComponent(TMethod(AOnFetch).Data);
    LOverlay.FFetchOwner.FreeNotification(LOverlay);
  end;

  LOverlay.FIndex := Max(0, Min(AStartIndex, High(ASources)));
  LOverlay.FZoomEnabled := AZoomEnabled;
  LOverlay.FNeedDecode := True;
  LOverlay.Parent := LForm;
  LOverlay.Align := alClient;
  LOverlay.BringToFront;
  if LOverlay.CanFocus then
  begin
    LOverlay.SetFocus;
  end;
end;

{$ENDREGION}


{$REGION 'TImageBox (새 창에서 보기)'}
constructor TImageWindow.CreateNew(AOwner: TComponent; Dummy: Integer);
begin
  inherited;
  KeyPreview := True;
  OnKeyDown := CloseOnEscape;
  OnClose := FreeOnClose;

  FBox := TImageBox.Create(Self);
  FBox.Parent := Self;
  FBox.Align := alClient;
  FBox.ReadOnly := True;
  FBox.ShowInfo := False;
  FBox.ShowFocusRing := False;
  FBox.ShowZoomBar := True;
  FBox.ZoomOutToFit := True;
end;

procedure TImageWindow.CloseOnEscape(Sender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (AKey = VK_ESCAPE) and (AShift = []) then
  begin
    AKey := 0;
    Close;
  end;
end;

procedure TImageWindow.FreeOnClose(Sender: TObject; var AAction: TCloseAction);
begin
  AAction := caFree;
end;

{ 원본 크기까지, 그 폼이 있는 모니터의 85% 안에서. 작은 그림도 단추가 들어갈 만큼은 잡는다. }
procedure TImageWindow.PlaceFor(ASource: TImageBox);
begin
  var LForm := Vcl.WinForms.GetParentForm(ASource);
  var LWork := if Assigned(LForm) and LForm.HandleAllocated
    then Screen.MonitorFromWindow(LForm.Handle).WorkareaRect else Screen.WorkAreaRect;
  var LFrameW := Width - ClientWidth;
  var LFrameH := Height - ClientHeight;
  var LMostW := MulDiv(LWork.Width, 85, 100);
  var LMostH := MulDiv(LWork.Height, 85, 100);

  var LScale := Min(1, Min((LMostW - LFrameW) / ASource.ImageWidth, (LMostH - LFrameH) / ASource.ImageHeight));
  var LW := EnsureRange(Round(ASource.ImageWidth * LScale) + LFrameW, Min(Sc(480), LMostW), LMostW);
  var LH := EnsureRange(Round(ASource.ImageHeight * LScale) + LFrameH, Min(Sc(360), LMostH), LMostH);

  Position := poDesigned;
  SetBounds(LWork.Left + (LWork.Width - LW) div 2, LWork.Top + (LWork.Height - LH) div 2, LW, LH);
end;

{ 다른 상자가 이미 푼 그림을 그대로 쓴다. 편집은 언제나 새 배열을 만들므로 함께 써도 된다. }
procedure TImageBox.AdoptImage(ASource: TImageBox);
begin
  FData := ASource.FData;
  FBgra := ASource.FBgra;
  FImgW := ASource.FImgW;
  FImgH := ASource.FImgH;
  FInfoText := ASource.FInfoText;
  FBitmap := nil;
  ResetView;
end;

procedure TImageBox.OpenInWindow;
begin
  if not HasImage or (csDesigning in ComponentState) then
  begin
    Exit;
  end;

  var LWindow := TImageWindow(FWindow);
  if LWindow = nil then
  begin
    var LForm := Vcl.WinForms.GetParentForm(Self);
    LWindow := TImageWindow.CreateNew(if Assigned(LForm) then TComponent(LForm) else TComponent(Application));
    FWindow := LWindow;
    LWindow.FreeNotification(Self);
    if Assigned(LForm) then
    begin
      LWindow.PopupMode := pmExplicit;
      LWindow.PopupParent := LForm;
    end;

    LWindow.PlaceFor(Self);
  end;

  LWindow.FBox.AdoptImage(Self);
  LWindow.FBox.Quality := FQuality;
  LWindow.Caption := if FWindowCaption <> '' then FWindowCaption else FInfoText;
  LWindow.Show;
  LWindow.BringToFront;
  LWindow.ActiveControl := LWindow.FBox;
end;

procedure TImageBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (AComponent = FWindow) then
  begin
    FWindow := nil;
  end;
end;
{$ENDREGION}

{$REGION 'TImageBox (IViewTarget)'}
function TImageBox.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := HasImage and (ACommand in [vwZoomIn, vwZoomOut, vwZoomReset, vwZoomFit]);
end;

procedure TImageBox.ExecuteView(ACommand: TViewCommand);
begin
  case ACommand of
    vwZoomIn:
      ZoomIn;
    vwZoomOut:
      ZoomOut;
    vwZoomReset:
      ActualSize;
    vwZoomFit:
      Fit;
  end;
end;
{$ENDREGION}

{$REGION 'TImageBox (복사·붙여넣기·내보내기)'}
function TImageBox.CanCut: Boolean;
begin
  Result := False;
end;

function TImageBox.CanCopy: Boolean;
begin
  Result := HasImage;
end;

function TImageBox.CanDelete: Boolean;
begin
  Result := False;
end;

function TImageBox.CanSelectAll: Boolean;
begin
  Result := False;
end;

procedure TImageBox.EditCut;
begin
end;

procedure TImageBox.EditCopy;
begin
  CopyToClipboard;
end;

procedure TImageBox.EditPaste;
begin
  PasteFromClipboard;
end;

procedure TImageBox.EditDelete;
begin
end;

procedure TImageBox.EditSelectAll;
begin
end;

function TImageBox.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := HasImage and (AFormat = exPng);
end;

procedure TImageBox.ExportFile(AFormat: TExportFormat; const AFileName: string);
begin
  if AFormat = exPng then
  begin
    ExportToFile(AFileName);
  end;
end;
{$ENDREGION}

{$REGION 'TImageBox (IContentTarget)'}
function TImageBox.CanContent(ACommand: TContentCommand): Boolean;
begin
  Result := HasImage and (ACommand in [ccClear, ccRotateLeft, ccRotateRight, ccFlipHorizontal, ccFlipVertical]);
end;

procedure TImageBox.ExecuteContent(ACommand: TContentCommand);
begin
  case ACommand of
    ccClear:
      Clear;
    ccRotateLeft:
      RotateLeft;
    ccRotateRight:
      RotateRight;
    ccFlipHorizontal:
      FlipHorizontal;
    ccFlipVertical:
      FlipVertical;
  end;
end;
{$ENDREGION}

function TImageOverlay.AutomationKind: TAutomationKind;
begin
  Result := akDecoration;
end;

var
  ImageBoxResStrings: array[0..5] of TResStringItem;

initialization
  ImageBoxResStrings[0].Res := @SImageBoxReencodeFailedFormat; ImageBoxResStrings[0].Name := 'SImageBoxReencodeFailedFormat';
  ImageBoxResStrings[1].Res := @SImageBoxFilter; ImageBoxResStrings[1].Name := 'SImageBoxFilter';
  ImageBoxResStrings[2].Res := @SImageBoxUrlLoadEmptyBodyFormat; ImageBoxResStrings[2].Name := 'SImageBoxUrlLoadEmptyBodyFormat';
  ImageBoxResStrings[3].Res := @SImageBoxUrlLoadFailedFormat; ImageBoxResStrings[3].Name := 'SImageBoxUrlLoadFailedFormat';
  ImageBoxResStrings[4].Res := @SImageBoxClipboardCopyFailedFormat; ImageBoxResStrings[4].Name := 'SImageBoxClipboardCopyFailedFormat';
  ImageBoxResStrings[5].Res := @SImageBoxClipboardPasteFailedFormat; ImageBoxResStrings[5].Name := 'SImageBoxClipboardPasteFailedFormat';
  RegisterLangStrings('Vcl.ImageBox', ImageBoxResStrings);

finalization
  UnregisterLangStrings(ImageBoxResStrings);

end.
