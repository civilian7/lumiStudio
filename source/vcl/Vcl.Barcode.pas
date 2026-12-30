/// <summary>
///   Barcode display control: encoding is done by <c>FBBarcode</c> (libzint), drawing is done here.
/// </summary>
/// <remarks>
///   Warning: the reason this control exists is not to "look nice" but to be printed and read by a scanner.
///   So the screen path turns antialiasing off and snaps the module width down to an integer. A scanner decodes
///   by the width ratios of the bars, not their absolute widths, so if rounding makes some bar 3px and another
///   2px, reading breaks down at once.
///   The print/PDF path, on the contrary, does not snap: leaving rasterization to the device resolution is more
///   accurate. The two paths share one <c>RenderTo</c> and differ only in whether they snap.
/// </remarks>
unit Vcl.Barcode;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Graphics,
  System.Barcode.Types,
  System.Barcode.Options,
  Vcl.Controls,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.Printers,
  Vcl.UIAProvider;
{$ENDREGION}

const
  /// <summary>Upper limit of the symbol area ratio considered safe for a logo to cover.</summary>
  /// <remarks>
  ///   Warning: it is set far below the error correction limit (H ≈ 30%). Error correction has a limit per block in
  ///   units of codewords (8 modules), while a logo does not scatter errors but lumps them together and wipes out
  ///   a particular block entirely. Interleaving eases this, but only to a limit.
  /// </remarks>
  BARCODE_LOGO_SAFE_COVERAGE = 0.20;

  /// <summary>Minimum contrast ratio required between modules and background.</summary>
  /// <remarks>
  ///   Warning: a scanner reads modules by the difference in brightness, not by color. Even with brand colors,
  ///   going below this ratio fails first under poor lighting or on devices with a weak camera.
  ///   The same 4.5:1 as the WCAG body text contrast criterion is used: it is not a figure from a separate QR
  ///   specification but a value commonly recommended in the industry. Black/white is 21:1, with ample margin.
  /// </remarks>
  BARCODE_MIN_CONTRAST = 4.5;

type
  /// <summary>
  ///   Barcode control. Encodes <c>Data</c> by the <c>Symbology</c> specification and draws it.
  /// </summary>
  /// <remarks>
  ///   An encoding failure is reported through <see cref="ErrorText"/>, not an exception: entering bad data in the
  ///   designer must not kill the form. In that case the reason is shown as text where the control is.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TBarcode = class(TCustomControl, IAccessibleControl, IPrintable)
  private
    FAngle: TBarcodeAngle;
    FAztec: TBarcodeAztecSettings;
    FBarColor: TColor;
    FComposite: TBarcodeCompositeSettings;
    FData: string;
    FDataMatrix: TBarcodeDataMatrixSettings;
    FGeometry: TBarcodeGeometry;
    FGeometryValid: Boolean;
    FGS1: Boolean;
    FGS1Syntax: TBarcodeGS1Syntax;
    FLogo: TPicture;
    FLogoAutoErrorLevel: Boolean;
    FLogoPadColor: TColorArgb;
    FLogoPadding: Single;
    FLogoRgba: TArray<TColorArgb>;
    FLogoRgbaH: Integer;
    FLogoRgbaValid: Boolean;
    FLogoRgbaW: Integer;
    FLogoSize: Single;
    FMaxiCode: TBarcodeMaxiCodeSettings;
    FModuleWidth: Integer;
    FRenderedModuleWidth: Single;
    FOptions: TBarcodeOptions;
    FPdf417: TBarcodePdf417Settings;
    FQR: TBarcodeQRSettings;
    FQuietZones: Boolean;
    FShowText: Boolean;
    FSymbology: TBarcodeSymbology;
    FText: TBarcodeTextSettings;
    FTooSmallLogged: Boolean;
    { Previous value for the UIA value change notification: the baseline for not sending the same value again. }
    FUIAValueLast: string;

    FOnEncoded: TNotifyEvent;
    function  BuildOptions: TBarcodeOptions;
    function  GetErrorText: string;
    function  GetGeometry: TBarcodeGeometry;
    function  GetIsEncoded: Boolean;
    function  GetLogo: TPicture;
    function  GetLogoCoverage: Single;
    function  GetLogoCoverageExceeded: Boolean;
    function  GetContrastRatio: Single;
    function  GetContrastTooLow: Boolean;
    function  GetLogoRgba: TArray<TColorArgb>;
    function  HasLogo: Boolean;
    procedure LogoChanged(ASender: TObject);
    procedure SettingsChanged(ASender: TObject);
    /// <summary>A setting that changes only the layout: just redraws, with nothing to encode again.</summary>
    procedure LayoutChanged(ASender: TObject);
    procedure SetAngle(const AValue: TBarcodeAngle);
    procedure SetAztec(const AValue: TBarcodeAztecSettings);
    procedure SetText(const AValue: TBarcodeTextSettings);
    procedure SetBarColor(const AValue: TColor);
    procedure SetComposite(const AValue: TBarcodeCompositeSettings);
    procedure SetData(const AValue: string);
    procedure SetDataMatrix(const AValue: TBarcodeDataMatrixSettings);
    procedure SetGS1(const AValue: Boolean);
    procedure SetGS1Syntax(const AValue: TBarcodeGS1Syntax);
    procedure SetLogo(const AValue: TPicture);
    procedure SetMaxiCode(const AValue: TBarcodeMaxiCodeSettings);
    procedure SetPdf417(const AValue: TBarcodePdf417Settings);
    procedure SetQR(const AValue: TBarcodeQRSettings);
    procedure SetLogoAutoErrorLevel(const AValue: Boolean);
    procedure SetLogoPadding(const AValue: Single);
    procedure SetLogoSize(const AValue: Single);
    procedure SetModuleWidth(const AValue: Integer);
    procedure SetQuietZones(const AValue: Boolean);
    procedure SetShowText(const AValue: Boolean);
    procedure SetSymbology(const AValue: TBarcodeSymbology);
    function  IsLogoSizeStored: Boolean;
    function  IsLogoPaddingStored: Boolean;
  protected
    function  UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>Discards the encoding result so that the next paint encodes again.</summary>
    procedure InvalidateGeometry;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Contrast ratio between <c>BarColor</c> and <c>Color</c> (1.0 to 21.0).</summary>
    /// <remarks>
    ///   Warning: a scanner reads modules by the difference in brightness, not by color. Check this value when
    ///   using brand colors. It is 21 for black/white and 1 for identical colors.
    /// </remarks>
    property ContrastRatio: Single read GetContrastRatio;
    /// <summary>Whether the contrast ratio is below <c>BARCODE_MIN_CONTRAST</c>.</summary>
    /// <remarks>
    ///   Warning: drawing is not blocked even when True: actual readability depends on printing, lighting and the
    ///   device, so the control cannot decide. It is only exposed so that the host can tell the user.
    /// </remarks>
    property ContrastTooLow: Boolean read GetContrastTooLow;
    /// <summary>Width in device pixels of the single module drawn last. 0 if nothing was drawn yet.</summary>
    /// <remarks>
    ///   <para>Warning: this is the one figure that decides readability. How many pixels a module has decides
    ///   whether a scanner can lock onto the grid. On screen, 3px or less is tight even without a logo, and with a
    ///   logo on top it usually cannot be read.</para>
    ///
    ///   <para>Warning: raising error correction shrinks this value. Raising EC for the same data increases the
    ///   number of modules while the control size stays the same. To put a logo in, enlarge the control too, not
    ///   just the EC.</para>
    /// </remarks>
    property RenderedModuleWidth: Single read FRenderedModuleWidth;
    /// <summary>Ratio of the logo (plus margin) to the symbol area (0 to 1). 0 if there is no logo.</summary>
    property LogoCoverage: Single read GetLogoCoverage;
    /// <summary>Whether the logo area exceeds the safe upper limit (<c>BARCODE_LOGO_SAFE_COVERAGE</c>).</summary>
    /// <remarks>
    ///   Warning: drawing is not blocked even when exceeded: readability depends on the scanner, print quality and
    ///   distance, so the control cannot decide. It is only exposed so that the host can tell the user.
    /// </remarks>
    property LogoCoverageExceeded: Boolean read GetLogoCoverageExceeded;

    /// <summary>
    ///   Draws the current encoding result on the given canvas and area. Screen, printing and export all use this
    ///   one.
    /// </summary>
    /// <param name="ACanvas">Canvas to draw on. <c>BeginDraw</c> must already have been called.</param>
    /// <param name="ABounds">Area to draw in. The result is centered inside it.</param>
    /// <param name="ASnapToInteger">
    ///   True snaps the module width down to an integer (screen). False uses a continuous scale (print, vector).
    /// </param>
    /// <returns>True if drawn. False if encoding failed or the module width is less than 1.</returns>
    function  RenderTo(ACanvas: TCanvasBase; const ABounds: TRectF;
      ASnapToInteger: Boolean): Boolean;

    /// <summary>
    ///   Encodes again with the current settings. Call it after changing <c>Options</c> directly.
    /// </summary>
    /// <remarks>
    ///   The name deliberately does not collide with <c>TControl.Refresh</c>: a collision would hide the ancestor
    ///   method, and existing code calling <c>Refresh</c> would silently do something else.
    /// </remarks>
    procedure Reencode;

    /// <summary>
    ///   Encoding options passed to zint as they are. Call <see cref="Reencode"/> after changing them.
    /// </summary>
    /// <remarks>
    ///   <para>Some values here are overwritten by the control: <c>ShowText</c>, the quiet zone bits of
    ///   <c>OutputOptions</c>, and <c>InputMode</c> (when <see cref="GS1"/> is on). Setting them here has no
    ///   effect.</para>
    ///
    ///   <para>Warning: for <c>Option1</c> to <c>Option3</c> and <c>Eci</c> too, if there is a settings object that
    ///   matches the current symbology, that object wins (QR, PDF417, DataMatrix, Aztec, MaxiCode).
    ///   Putting options in this record for those five families is silently ignored, so use the typed properties
    ///   such as <see cref="QR"/>. This record is for symbologies with no settings object (<c>Height</c>,
    ///   <c>BorderWidth</c> and so on of the Code128 family) and an escape hatch for when zint must be handled
    ///   directly.</para>
    ///
    ///   <para>Warning: only those four are ignored. <c>Height</c>, <c>WhitespaceWidth</c>,
    ///   <c>WhitespaceHeight</c>, <c>BorderWidth</c> and <c>OutputOptions</c> are size and margin, so they are
    ///   independent of the symbology and apply as they are even for families that use a settings object.
    ///   However, if the settings object set <c>Height</c> (<see cref="TBarcodePdf417Settings.RowHeight"/> of
    ///   PDF417), that one wins.</para>
    /// </remarks>
    property Options: TBarcodeOptions read FOptions write FOptions;

    /// <summary>Whether encoding succeeded and there is something to draw.</summary>
    property IsEncoded: Boolean read GetIsEncoded;

    /// <summary>Reason encoding failed. An empty string on success.</summary>
    property ErrorText: string read GetErrorText;

    // IPrintable: a barcode is always a single page.
    /// <summary>Calculates the print layout and returns the number of pages needed.</summary>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    /// <summary>Draws one page. Always called after <c>PreparePrint</c>.</summary>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

    // IAccessibleControl: it is a picture but has a value (Data is read out).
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
    /// <summary>Color of bars and text. The background is <c>Color</c>.</summary>
    property BarColor: TColor read FBarColor write SetBarColor default clBlack;

    /// <summary>Data to encode. It must follow the format the symbology requires.</summary>
    property Data: string read FData write SetData;

    /// <summary>
    ///   Whether to interpret <c>Data</c> as GS1 data. Application identifiers (AI) are written in the brackets
    ///   chosen by <c>GS1Syntax</c>, for example <c>(01)09501101530003(10)LOT-A</c>.
    /// </summary>
    /// <remarks>
    ///   <para>Warning: zint validates the AIs; we hold no AI table. When the GS1 specification changes, upgrading
    ///   zint follows it.</para>
    ///
    ///   <para>Warning: not every symbology accepts GS1. To check whether it does, look at
    ///   <c>TBarcodeEngine.Caps(Symbology)</c>. Turning it on for a symbology that cannot take it makes encoding
    ///   fail, with the reason in <see cref="ErrorText"/>.</para>
    ///
    ///   <para>Warning: this switch is not used for Composite symbologies: Composite is always GS1, and the bracket
    ///   notation is decided by <c>Composite.GS1Syntax</c>.</para>
    /// </remarks>
    property GS1: Boolean read FGS1 write SetGS1 default False;
    /// <summary>Which brackets the GS1 application identifiers were written with. The default is
/// parentheses.</summary>
    property GS1Syntax: TBarcodeGS1Syntax read FGS1Syntax write SetGS1Syntax
      default gsParenthesis;

    /// <summary>Logo picture to put in the middle of the symbol. Leave it empty for none.</summary>
    /// <remarks>
    ///   <para>A logo QR is not a separate specification; it eats into the error correction margin.
    ///   The modules covered by the logo are damaged data to the decoder, and Reed-Solomon recovers them.
    ///   So you can cover only as much as can be recovered.</para>
    ///
    ///   <para>Warning: some places must not be covered: the three finder patterns, timing patterns, alignment
    ///   patterns, and format and version information. So the logo is put only in the exact center (a pure data
    ///   area).</para>
    ///
    ///   <para>Warning: do not use it on symbologies other than QR. 1D barcodes have no or weak error correction,
    ///   and covering them simply makes them unreadable. The control does not block it, because which symbology to
    ///   use and how is the user's judgment.</para>
    /// </remarks>
    property Logo: TPicture read GetLogo write SetLogo;
    /// <summary>Ratio of one side of the logo to one side of the symbol (0 to 1). The default is 0.22.</summary>
    /// <remarks>
    ///   By area it is the square of this value: 0.22 is about 4.8%. The value matching the safe upper limit
    ///   (20% of the area) is about 0.45, but filling up to there usually makes it unreadable.
    /// </remarks>
    property LogoSize: Single read FLogoSize write SetLogoSize stored IsLogoSizeStored;
    /// <summary>Thickness of the margin around the logo (ratio to one side of the symbol). The default is
/// 0.02.</summary>
    /// <remarks>
    ///   Warning: without it the logo edge touches data modules. If that boundary smears in the scanner's
    ///   binarization, neighboring modules are ruined too, causing damage far larger than the covered area.
    /// </remarks>
    property LogoPadding: Single read FLogoPadding write SetLogoPadding stored IsLogoPaddingStored;
    /// <summary>Whether to raise QR error correction to the highest (H) when there is a logo. The default is
/// True.</summary>
    /// <remarks>
    ///   <para>Warning: the default QR error correction is only about 7%, so with a logo it almost certainly cannot
    ///   be read. Only when there is a logo is <c>Options.Option1</c> raised to 4 (H, about 30%) for
    ///   encoding.</para>
    ///
    ///   <para>Warning: it applies to QR only. The meaning of <c>Option1</c> differs per symbology, so putting 4
    ///   into another symbol would touch a completely different setting.</para>
    ///
    ///   <para>Warning: if the user set <c>Options.Option1</c> directly, that value is respected; an explicit
    ///   setting is not overwritten.</para>
    ///
    ///   <para>Warning: raising it is not free. Raising EC increases the number of modules for the same data
    ///   (for example 37 → 45). If the control size stays the same, each module actually gets smaller, going from
    ///   4px to 3px, and with a logo on top in that state it cannot be read.</para>
    ///
    ///   <para>So when putting a logo in, enlarge the control as well as raising EC. Check how large it needs to be
    ///   with <see cref="RenderedModuleWidth"/>: at least 6px on screen, and the X-dimension specification for
    ///   print.</para>
    /// </remarks>
    property LogoAutoErrorLevel: Boolean read FLogoAutoErrorLevel write SetLogoAutoErrorLevel default True;
    /// <summary>
    ///   Width of one bar (px). When 0 (default), it is calculated automatically to fit the control width.
    /// </summary>
    /// <remarks>
    ///   Warning: if printing and reading matter, fix it to an integer. When the automatic calculation yields a
    ///   fraction, bar edges do not fall on pixels and a scanner may fail to read it.
    /// </remarks>
    property ModuleWidth: Integer read FModuleWidth write SetModuleWidth default 0;

    /// <summary>Whether to include the standard quiet zone (margin). Keep it on for printing.</summary>
    property QuietZones: Boolean read FQuietZones write SetQuietZones default True;

    /// <summary>Whether to draw the human readable text (HRT) as well.</summary>
    property ShowText: Boolean read FShowText write SetShowText default True;

    /// <summary>HRT font and position.</summary>
    /// <remarks>Warning: these settings are not used when <c>ShowText</c> is False.</remarks>
    property Text: TBarcodeTextSettings read FText write SetText;

    /// <summary>Draws the symbol rotated in steps of 90 degrees.</summary>
    /// <remarks>
    ///   <para>Warning: the encoding is unchanged: only drawing is rotated, so data and error correction do not
    ///   differ. The HRT rotates with it.</para>
    ///
    ///   <para>Warning: at 90 and 270 degrees the control's width is the symbol's height. The module width is
    ///   decided by the control height, so if a vertically standing barcode cannot be read, increase the height,
    ///   not the width. Check with <see cref="RenderedModuleWidth"/>.</para>
    /// </remarks>
    property Angle: TBarcodeAngle read FAngle write SetAngle default ba0;

    /// <summary>Barcode specification. Warning: the ordinal is stored in the form file, so the order of the enumeration
/// must not be changed.</summary>
    property Symbology: TBarcodeSymbology read FSymbology write SetSymbology
      default bcsCode128;

    /// <summary>Settings for the QR family (QR, MicroQR, rMQR, HIBC QR).</summary>
    /// <remarks>Warning: when another symbology is chosen these values are not used for encoding. They are not
    ///   erased, so switching the symbology back brings them back as they were.</remarks>
    property QR: TBarcodeQRSettings read FQR write SetQR;
    /// <summary>Settings for the PDF417 family (PDF417, Compact, MicroPDF417, HIBC).</summary>
    property Pdf417: TBarcodePdf417Settings read FPdf417 write SetPdf417;
    /// <summary>Settings for the DataMatrix family (DataMatrix, HIBC DM).</summary>
    property DataMatrix: TBarcodeDataMatrixSettings read FDataMatrix write SetDataMatrix;
    /// <summary>Settings for the Aztec family (Aztec, HIBC Aztec).</summary>
    property Aztec: TBarcodeAztecSettings read FAztec write SetAztec;
    /// <summary>MaxiCode settings.</summary>
    property MaxiCode: TBarcodeMaxiCodeSettings read FMaxiCode write SetMaxiCode;
    /// <summary>GS1 Composite (<c>bcs*Cc</c>) settings.</summary>
    /// <remarks>
    ///   Warning: choosing a Composite symbology changes the meaning of <c>Data</c>: <c>Data</c> becomes the 2D
    ///   component, and the linear component goes into <c>Composite.Linear</c>. Leaving the linear component empty
    ///   makes encoding fail with <c>No primary (linear component)</c> in <see cref="ErrorText"/>.
    /// </remarks>
    property Composite: TBarcodeCompositeSettings read FComposite write SetComposite;

    /// <summary>Occurs every time encoding ends. It occurs on failure too (tell them apart with
/// <c>ErrorText</c>).</summary>
    property OnEncoded: TNotifyEvent read FOnEncoded write FOnEncoded;

    property Align;
    property AlignWithMargins;
    property Anchors;
    property Color;
    property Constraints;
    property Enabled;
    property Hint;
    property ParentShowHint;
    property PopupMenu;
    property ShowHint;
    property Visible;
    property Width;
    property Height;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnResize;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Barcode.Engine,
  Vcl.BitmapRaster,   { RasterizeGraphic — 옮길 수 없는 GDI 가 모여 있는 자리 }
  System.Lang,
  System.Log,
  Vcl.Style,
  Vcl.UIAutomation,   { UIA_ValueValuePropertyId }
  Vcl.Themes;
{$ENDREGION}

resourcestring
  SBarcodeEngineMissing = '바코드 엔진(lumibarcode.dll)을 불러오지 못했습니다: %s';
  SBarcodeNoData = '(바코드 데이터 없음)';
  SBarcodeTooSmall = '바코드를 그릴 수 없습니다 — 모듈 폭이 1px 미만입니다 (폭 %dpx, 필요 모듈 %.0f 개, %s).';

const
  { HRT 글꼴. 바코드 규격이 OCR-B 를 권하지만 시스템 기본에 없으므로, 폭이 일정하고
    숫자 판별이 쉬운 등폭 글꼴을 쓴다. 리더가 읽는 건 바지 글자가 아니다. }
  BARCODE_HRT_FONT = 'Consolas';

  { MaxiCode 육각형을 명목 크기의 몇 배로 그릴지. 1.0 이면 이웃과 맞닿아 뭉친다. }
  MAXICODE_HEX_INSET = 0.9;

  { 육각형 정점 — 짧은/긴 반지름의 배수다. zint 의 육각형은 <b>뾰족한 위</b> 방향이다.
    주의: 유닛 상수로 둔다 — 타입 있는 배열은 인라인 const 로 선언할 수 없다. }
  MAXICODE_HEX_X: array[0..5] of Single = (0, 1, 1, 0, -1, -1);
  MAXICODE_HEX_Y: array[0..5] of Single = (-1, -0.5, 0.5, 1, 0.5, -0.5);

{$REGION 'TBarcode'}

function TBarcode.IsLogoPaddingStored: Boolean;
begin
  Result := Abs(FLogoPadding - 0.02) > 1E-6;
end;

function TBarcode.IsLogoSizeStored: Boolean;
begin
  Result := Abs(FLogoSize - 0.22) > 1E-6;
end;

constructor TBarcode.Create(AOwner: TComponent);
begin
  inherited;

  Width := 200;
  Height := 100;

  FBarColor := clBlack;
  FModuleWidth := 0;
  FQuietZones := True;
  FShowText := True;
  FSymbology := bcsCode128;
  FOptions := TBarcodeOptions.Create;
  FGS1Syntax := gsParenthesis;

  FQR := TBarcodeQRSettings.Create;
  FQR.OnChange := SettingsChanged;
  FPdf417 := TBarcodePdf417Settings.Create;
  FPdf417.OnChange := SettingsChanged;
  FDataMatrix := TBarcodeDataMatrixSettings.Create;
  FDataMatrix.OnChange := SettingsChanged;
  FAztec := TBarcodeAztecSettings.Create;
  FAztec.OnChange := SettingsChanged;
  FMaxiCode := TBarcodeMaxiCodeSettings.Create;
  FMaxiCode.OnChange := SettingsChanged;
  FComposite := TBarcodeCompositeSettings.Create;
  FComposite.OnChange := SettingsChanged;

  { HRT 설정은 인코딩에 들어가지 않는다 — 다시 그리기만 하면 된다. }
  FText := TBarcodeTextSettings.Create;
  FText.OnChange := LayoutChanged;

  FLogoAutoErrorLevel := True;
  FLogoSize := 0.22;
  FLogoPadding := 0.02;
  { 여백은 밝은 쪽이어야 한다 — 리더는 밝기 대비로 모듈을 읽는다. }
  FLogoPadColor := TColorArgb.FromColor(clWhite);

  { 디자이너에 빈 사각형만 놓이면 무엇인지 알 수 없다 — 표본 데이터를 준다. }
  if csDesigning in ComponentState then
  begin
    FData := '12345678';
  end;
end;

function TBarcode.GetErrorText: string;
begin
  Result := GetGeometry.ErrorText;
end;

destructor TBarcode.Destroy;
begin
  { 주의: 알림을 먼저 끊는다 — 해제 도중 세터가 불려 이미 없는 컨트롤을 다시 그리게 되면
    거기서 나는 예외가 소멸을 중단시킨다. }
  FQR.OnChange := nil;
  FPdf417.OnChange := nil;
  FDataMatrix.OnChange := nil;
  FAztec.OnChange := nil;
  FMaxiCode.OnChange := nil;
  FComposite.OnChange := nil;
  FText.OnChange := nil;

  FreeAndNil(FText);
  FreeAndNil(FQR);
  FreeAndNil(FPdf417);
  FreeAndNil(FDataMatrix);
  FreeAndNil(FAztec);
  FreeAndNil(FMaxiCode);
  FreeAndNil(FComposite);
  FreeAndNil(FLogo);
  inherited;
end;

procedure TBarcode.SettingsChanged(ASender: TObject);
begin
  InvalidateGeometry;
end;

procedure TBarcode.SetQR(const AValue: TBarcodeQRSettings);
begin
  FQR.Assign(AValue);
end;

procedure TBarcode.SetPdf417(const AValue: TBarcodePdf417Settings);
begin
  FPdf417.Assign(AValue);
end;

procedure TBarcode.SetDataMatrix(const AValue: TBarcodeDataMatrixSettings);
begin
  FDataMatrix.Assign(AValue);
end;

procedure TBarcode.SetAztec(const AValue: TBarcodeAztecSettings);
begin
  FAztec.Assign(AValue);
end;

procedure TBarcode.SetMaxiCode(const AValue: TBarcodeMaxiCodeSettings);
begin
  FMaxiCode.Assign(AValue);
end;

procedure TBarcode.SetComposite(const AValue: TBarcodeCompositeSettings);
begin
  FComposite.Assign(AValue);
end;

procedure TBarcode.SetText(const AValue: TBarcodeTextSettings);
begin
  FText.Assign(AValue);
end;

procedure TBarcode.LayoutChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TBarcode.SetAngle(const AValue: TBarcodeAngle);
begin
  if FAngle <> AValue then
  begin
    FAngle := AValue;
    Invalidate;
  end;
end;

procedure TBarcode.SetGS1(const AValue: Boolean);
begin
  if FGS1 <> AValue then
  begin
    FGS1 := AValue;
    InvalidateGeometry;
  end;
end;

procedure TBarcode.SetGS1Syntax(const AValue: TBarcodeGS1Syntax);
begin
  if FGS1Syntax <> AValue then
  begin
    FGS1Syntax := AValue;
    if FGS1 then
    begin
      InvalidateGeometry;
    end;
  end;
end;

function TBarcode.BuildOptions: TBarcodeOptions;
begin
  { 주의: 심볼로지 계열에 맞는 설정 객체가 있으면 그것이 Option1~3·Eci 의 원천이다.
    없으면 Options 레코드를 그대로 쓴다 — 그래야 Code128 계열의 Height·BorderWidth
    같은 값이 살아남는다. }
  if BarcodeIsComposite(FSymbology) then
  begin
    Result := FComposite.ToOptions;
  end
  else
  if BarcodeIsQRFamily(FSymbology) then
  begin
    Result := FQR.ToOptions;
  end
  else
  if BarcodeIsPdf417Family(FSymbology) then
  begin
    Result := FPdf417.ToOptions;
  end
  else
  if BarcodeIsDataMatrixFamily(FSymbology) then
  begin
    Result := FDataMatrix.ToOptions;
  end
  else
  if BarcodeIsAztecFamily(FSymbology) then
  begin
    Result := FAztec.ToOptions;
  end
  else
  if BarcodeIsMaxiCodeFamily(FSymbology) then
  begin
    Result := FMaxiCode.ToOptions;
  end
  else
  begin
    Result := FOptions;

    Exit;
  end;

  { 설정 객체가 정하지 않는 값은 Options 에서 가져온다 — 여백·테두리는
    심볼로지와 무관하다. }

  { 주의: 높이는 <b>설정 객체가 정했으면 그쪽이 이긴다</b>(PDF417 의 RowHeight).
    Option1~3·Eci 와 같은 규칙이다 — 안 정했을 때만 Options 에서 가져온다.
    무조건 덮어쓰면 타입 있는 프로퍼티로 넣은 값이 <b>조용히 지워진다</b>. }
  if Result.Height = 0 then
  begin
    Result.Height := FOptions.Height;
  end;

  Result.WhitespaceWidth := FOptions.WhitespaceWidth;
  Result.WhitespaceHeight := FOptions.WhitespaceHeight;
  Result.BorderWidth := FOptions.BorderWidth;
  Result.OutputOptions := FOptions.OutputOptions;
end;

function TBarcode.GetLogo: TPicture;
begin
  { 프로퍼티 편집기가 접근하는 순간 인스턴스가 필요하므로 지연 생성한다. }
  if not Assigned(FLogo) then
  begin
    FLogo := TPicture.Create;
    FLogo.OnChange := LogoChanged;
  end;

  Result := FLogo;
end;

procedure TBarcode.SetLogo(const AValue: TPicture);
begin
  GetLogo.Assign(AValue);
end;

procedure TBarcode.LogoChanged(ASender: TObject);
begin
  FLogoRgbaValid := False;
  { 로고 유무가 오류정정 수준을 바꾸므로 기하도 다시 구워야 한다. }
  InvalidateGeometry;
  Invalidate;
end;

function TBarcode.HasLogo: Boolean;
begin
  { 주의: Assigned(FLogo) 로는 판별할 수 없다 — Logo 프로퍼티를 읽기만 해도 빈 TPicture 가 생긴다. }
  Result := Assigned(FLogo) and Assigned(FLogo.Graphic) and not FLogo.Graphic.Empty;
end;

procedure TBarcode.SetLogoAutoErrorLevel(const AValue: Boolean);
begin
  if FLogoAutoErrorLevel <> AValue then
  begin
    FLogoAutoErrorLevel := AValue;
    InvalidateGeometry;
    Invalidate;
  end;
end;

procedure TBarcode.SetLogoSize(const AValue: Single);
begin
  if not SameValue(FLogoSize, AValue) then
  begin
    FLogoSize := AValue;
    Invalidate;
  end;
end;

procedure TBarcode.SetLogoPadding(const AValue: Single);
begin
  if not SameValue(FLogoPadding, AValue) then
  begin
    FLogoPadding := AValue;
    Invalidate;
  end;
end;

{ WCAG 상대 휘도 — 채널을 선형화한 뒤 사람 눈의 감도로 가중 평균한다. }
function RelativeLuminance(AColor: TColor): Single;

  function Linearize(AByte: Byte): Single;
  begin
    var LV := AByte / 255;
    if LV <= 0.03928 then
    begin
      Result := LV / 12.92;
    end
    else
    begin
      Result := Power((LV + 0.055) / 1.055, 2.4);
    end;
  end;

begin
  { TColor 는 $00BBGGRR 순이다 — R 이 최하위 바이트다. }
  var LRgb := Cardinal(ColorToRGB(AColor));
  Result := 0.2126 * Linearize(Byte(LRgb))
          + 0.7152 * Linearize(Byte(LRgb shr 8))
          + 0.0722 * Linearize(Byte(LRgb shr 16));
end;

function TBarcode.GetContrastRatio: Single;
begin
  var LBar := RelativeLuminance(FBarColor);
  var LBack := RelativeLuminance(PlainColor);

  var LHi := LBar;
  var LLo := LBack;
  if LLo > LHi then
  begin
    LHi := LBack;
    LLo := LBar;
  end;

  Result := (LHi + 0.05) / (LLo + 0.05);
end;

function TBarcode.GetContrastTooLow: Boolean;
begin
  Result := GetContrastRatio < BARCODE_MIN_CONTRAST;
end;

function TBarcode.GetLogoCoverage: Single;
begin
  Result := 0;
  if not HasLogo then
  begin
    Exit;
  end;

  { 로고와 여백은 둘 다 "심볼 한 변 대비 비율"이므로 그대로 제곱하면 면적 비율이 된다. }
  var LSide := FLogoSize + FLogoPadding * 2;
  Result := LSide * LSide;
end;

function TBarcode.GetLogoCoverageExceeded: Boolean;
begin
  Result := GetLogoCoverage > BARCODE_LOGO_SAFE_COVERAGE;
end;

{ TPicture 를 DrawPixels 가 받는 RGBA 배열로 옮긴다. 한 번 만들어 두고 로고가 바뀔 때만 다시 만든다. }
function TBarcode.GetLogoRgba: TArray<TColorArgb>;
begin
  if FLogoRgbaValid then
  begin
    Result := FLogoRgba;
    Exit;
  end;

  FLogoRgbaValid := True;
  FLogoRgba := nil;
  FLogoRgbaW := 0;
  FLogoRgbaH := 0;

  if not HasLogo then
  begin
    Result := nil;
    Exit;
  end;

  { 배경을 흰색으로 까는 까닭 — 알파가 없는 그림(BMP·JPEG)은 넷째 바이트가 0 으로 남아
    아래 RGBA 변환에서 통째로 투명해진다. }
  var LBmp := RasterizeGraphic(FLogo.Graphic, FLogo.Width, FLogo.Height, clWhite);
  if LBmp = nil then
  begin
    Result := nil;
    Exit;
  end;

  try
    FLogoRgbaW := LBmp.Width;
    FLogoRgbaH := LBmp.Height;
    if (FLogoRgbaW <= 0) or (FLogoRgbaH <= 0) then
    begin
      FLogoRgbaW := 0;
      FLogoRgbaH := 0;
      Result := nil;
      Exit;
    end;

    SetLength(FLogoRgba, FLogoRgbaW * FLogoRgbaH);
    for var Y := 0 to FLogoRgbaH - 1 do
    begin
      var LLine := PCardinal(LBmp.ScanLine[Y]);
      for var X := 0 to FLogoRgbaW - 1 do
      begin
        { 주의: 알파를 강제로 채운다. pf32bit 비트맵의 네 번째 바이트는 VCL 이 그리는 경로에서
          0 으로 남는 일이 흔한데, DrawPixels 는 그걸 "완전 투명"으로 읽어 로고가 사라진다. }
        FLogoRgba[Y * FLogoRgbaW + X] := TColorArgb((LLine^ and $00FFFFFF) or $FF000000);
        Inc(LLine);
      end;
    end;
  finally
    LBmp.Free;
  end;

  Result := FLogoRgba;
end;

{ 인코딩은 여기 한 곳에서만 일어난다. 화면·인쇄·UIA 가 각자 인코딩하면 같은 데이터로
  서로 다른 결과를 들고 있게 된다. }
function TBarcode.GetGeometry: TBarcodeGeometry;
begin
  if not FGeometryValid then
  begin
    FGeometryValid := True;

    var LOpt := BuildOptions;
    LOpt.ShowText := FShowText;

    { 주의: Composite 는 언제나 GS1 이고 괄호 표기를 Composite.GS1Syntax 가 정한다 —
      여기서 다시 세우면 두 프로퍼티가 싸워, 어느 쪽을 고쳐도 안 듣는 자리가 생긴다. }
    if FGS1 and not BarcodeIsComposite(FSymbology) then
    begin
      BarcodeSetGS1(LOpt, FGS1Syntax);
    end;

    { quiet zone 은 published 프로퍼티가 결정한다 — 두 비트가 동시에 서면 zint 가
      어느 쪽을 택할지 우리가 보증할 수 없으므로 반대 비트를 먼저 지운다. }
    LOpt.OutputOptions := LOpt.OutputOptions and
      not (BC_OUT_QUIET_ZONES or BC_OUT_NO_QUIET_ZONES);

    if FQuietZones then
    begin
      LOpt.OutputOptions := LOpt.OutputOptions or BC_OUT_QUIET_ZONES;
    end
    else
    begin
      LOpt.OutputOptions := LOpt.OutputOptions or BC_OUT_NO_QUIET_ZONES;
    end;

    { 주의: 로고를 얹으면 오류정정 여유가 필요하다. QR 기본은 약 7%뿐이라 그대로 두면
      거의 확실히 못 읽는다 — 로고가 있을 때만 최고 수준으로 올린다.
      주의: QR 에만 적용한다. Option1 의 뜻은 심볼로지마다 달라 다른 심볼에 4 를 넣으면
      전혀 다른 설정을 건드린다.
      주의: 사용자가 QR.ErrorLevel 을 기본(M)에서 바꿔 두었으면 그 값을 존중한다 —
      명시적 설정을 덮어쓰지 않는다. }
    if FLogoAutoErrorLevel and HasLogo and (FSymbology = bcsQrcode) and
       (FQR.ErrorLevel = qelMedium) then
    begin
      LOpt.Option1 := BARCODE_QR_ECC[qelHigh];
    end;

    FGeometry := TBarcodeEngine.Encode(FSymbology, FData, LOpt);

    if (not FGeometry.IsValid) and (FData <> '') then
    begin
      TLog.Instance.Warn(Format('바코드 인코딩 실패 [%s] "%s": %s',
        [BarcodeName(FSymbology), FData, FGeometry.ErrorText]), 'Barcode');
    end;

    { 크기가 바뀌면 다시 판정해야 하므로 "너무 작다" 로그 래치도 같이 푼다. }
    FTooSmallLogged := False;

    if Assigned(FOnEncoded) then
    begin
      FOnEncoded(Self);
    end;
  end;

  Result := FGeometry;
end;

function TBarcode.GetIsEncoded: Boolean;
begin
  var LGeo := GetGeometry;
  Result := LGeo.IsValid and (not LGeo.IsEmpty);
end;

procedure TBarcode.InvalidateGeometry;
begin
  FGeometryValid := False;
  Invalidate;
end;

function TBarcode.UsesStyleFont: Boolean;
begin
  { 글자마다 크기·굵기·글꼴을 따로 정하는 그림이다 — 글꼴 덮어쓰기를 받으면 모두 같아진다 }
  Result := False;
end;

procedure TBarcode.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  D2D.Clear(LBg);

  { 주의: 안티앨리어싱을 끈다. 바 경계가 회색으로 번지면 리더의 이진화가 모듈 폭을
    잘못 읽는다. 화면에서 미리 보는 모양이 인쇄 결과와 어긋나지 않게 하는 뜻도 있다. }
  var LSavedAA := D2D.AntialiasMode;
  D2D.AntialiasMode := aaAliased;
  try
    if not RenderTo(D2D, RectF(0, 0, Width, Height), True) then
    begin
      { 그릴 수 없으면 사유를 글자로 보여 준다 — 빈 사각형은 원인을 숨긴다. }
      var LMsg := ErrorText;
      if LMsg = '' then
      begin
        if FData = '' then
        begin
          LMsg := SRes(@SBarcodeNoData);
        end
        else
        if not TBarcodeEngine.IsAvailable then
        begin
          LMsg := Format(SRes(@SBarcodeEngineMissing),
            [TBarcodeEngine.UnavailableReason]);
        end;
      end;

      D2D.AntialiasMode := LSavedAA;
      D2D.SetFont(Font.Name, 8);
      D2D.DrawText(LMsg, Width / 2, Height / 2 - 8,
        TColorArgb.FromColor(Theme('text.secondary')), taCenter);
    end;
  finally
    D2D.AntialiasMode := LSavedAA;
  end;
end;

procedure TBarcode.Reencode;
begin
  InvalidateGeometry;
end;

function TBarcode.RenderTo(ACanvas: TCanvasBase; const ABounds: TRectF;
  ASnapToInteger: Boolean): Boolean;
begin
  Result := False;

  var LGeo := GetGeometry;
  if (not LGeo.IsValid) or LGeo.IsEmpty or (LGeo.Width <= 0) or (LGeo.Height <= 0) then
  begin
    Exit;
  end;

  if (ABounds.Width <= 0) or (ABounds.Height <= 0) then
  begin
    Exit;
  end;

  { 주의: 90·270 도에서는 <b>심볼의 가로가 캔버스의 세로</b>가 된다 — 배율을 재기 전에
    쓸 수 있는 폭·높이를 먼저 맞바꾼다. 그리기 직전에만 돌리면 배율이 회전 전 기준으로
    잡혀 심볼이 경계를 넘거나 지나치게 작아진다. }
  var LSwap := FAngle in [ba90, ba270];
  var LAvailW := ABounds.Width;
  var LAvailH := ABounds.Height;
  if LSwap then
  begin
    LAvailW := ABounds.Height;
    LAvailH := ABounds.Width;
  end;

  { --- 배율 ---
    X 는 모듈 폭이다. 주의: 내림(Floor)이지 반올림이 아니다 — 반올림하면 모듈마다 픽셀 수가
    달라져 폭 비율이 깨진다. 남는 자리는 여백으로 두는 쪽이 언제나 안전하다. }
  var LScaleX: Single;
  if FModuleWidth > 0 then
  begin
    LScaleX := FModuleWidth;
  end
  else
  if ASnapToInteger then
  begin
    LScaleX := Floor(LAvailW / LGeo.Width);
  end
  else
  begin
    LScaleX := LAvailW / LGeo.Width;
  end;

  { 주의: Y 는 심볼로지에 따라 다르다.
    - <b>매트릭스형</b>(QR·DataMatrix·Aztec): 모듈이 정사각이어야 한다. 세로로 늘이면
      격자가 깨진다.
    - <b>적층형</b>(PDF417·MicroPDF417·Codablock-F·Code 16K·Code 49·DataBar Stacked):
      각 행을 <b>선형 코드처럼</b> 읽으므로 행 높이가 X 와 묶여 있지 않다 — 늘여도 된다.
    - 1D(Rows = 1): 바 높이는 판독에 쓰이지 않으므로 자유롭게 늘여 컨트롤을 채운다.

    주의: <b>둘을 「Rows > 1」 하나로 묶으면 안 된다.</b> 행이 둘 이상이면 전부
    정사각으로 고정하면 <b>PDF417 이 세로로 안 늘어난다</b> — 규격상 늘여도
    되는 것이 거부된다.

    주의: 가르는 기준은 <c>BarcodeIsStacked</c> 다. <b>기하에서 행 높이를 재는 방법은
    쓰지 않는다</b> — <c>LGeo.Height</c> 에 HRT 띠·여백·테두리가 섞여 있어
    <c>Height / Rows</c> 가 1 보다 커지고, 행 수가 적은 매트릭스(DotCode 등)에서는
    그 몫이 PDF417 의 3 에 가까워져 <b>적층형으로 오분류</b>된다. }
  var LScaleY: Single;
  if (LGeo.Rows > 1) and not BarcodeIsStacked(FSymbology) then
  begin
    LScaleY := LScaleX;
    var LFitY := LAvailH / LGeo.Height;
    if ASnapToInteger then
    begin
      LFitY := Floor(LFitY);
    end;

    if LFitY < LScaleY then
    begin
      LScaleY := LFitY;
      LScaleX := LFitY;
    end;
  end
  else
  begin
    LScaleY := LAvailH / LGeo.Height;
  end;

  { 주의: 모듈 폭을 고정했으면 그 폭으로 든 바코드가 자리를 넘는지도 본다 — 넘으면 양 끝 바와 여백이 잘려 판독할 수 없는데,
    그대로 그리고 성공으로 알렸다. 너무 작은 것과 같이 그리지 않고 알린다. }
  if (FModuleWidth > 0) and (LScaleX * LGeo.Width > LAvailW + 0.5) then
  begin
    LScaleX := 0;
  end;

  if (LScaleX < 1) or (LScaleY <= 0) then
  begin
    { 한 번만 남긴다 — 리사이즈 중에는 Paint 가 초당 수십 번 돈다. }
    if not FTooSmallLogged then
    begin
      FTooSmallLogged := True;
      TLog.Instance.Warn(Format(SRes(@SBarcodeTooSmall),
        [Round(LAvailW), LGeo.Width, BarcodeName(FSymbology)]), 'Barcode');
    end;

    Exit;
  end;

  { 판독 가능성을 좌우하는 수치라 호출자가 볼 수 있게 남긴다(RenderedModuleWidth 참조). }
  FRenderedModuleWidth := LScaleX;

  { --- HRT 를 위로 옮길 때의 밀어내기 ---
    zint 은 글자 자리를 심볼 <b>아래</b>에 비워 둔다. 위로 옮기려면 그 빈 띠만큼
    심볼을 아래로 밀고 글자를 그 자리에 넣는다.
    주의: 띠 높이를 상수로 두지 않는다 — 심볼로지마다 다르고, HRT 가 없으면 0 이다.
      실제로 잉크가 끝나는 곳을 재서 구한다. }
  var LBand: Single := 0;
  if FShowText and (FText.Position = btpTop) and (Length(LGeo.Texts) > 0) then
  begin
    var LInkBottom: Single := 0;
    for var I := 0 to High(LGeo.Rects) do
    begin
      var LB := LGeo.Rects[I].Y + LGeo.Rects[I].H;
      if LB > LInkBottom then
      begin
        LInkBottom := LB;
      end;
    end;

    LBand := LGeo.Height - LInkBottom;
    if LBand < 0 then
    begin
      LBand := 0;
    end;
  end;

  { --- 배치 ---
    심볼 좌표(모듈)를 캔버스 좌표로 옮기는 계수를 먼저 잡는다. 사분면 회전이라
    사각형은 회전 뒤에도 축에 정렬되므로, 두 꼭짓점만 옮기고 정규화하면 된다.

      cx = OX + KX0 + KXX*x + KXY*y
      cy = OY + KY0 + KYX*x + KYY*y

    주의: 방향(벡터)을 옮길 때는 KX0/KY0 를 <b>더하지 않는다</b> — 상수를 같이 더하면
      길이가 아니라 위치가 되어 도형이 통째로 밀린다. }
  var LW := LGeo.Width * LScaleX;    // 심볼 좌표계에서의 폭·높이(캔버스 픽셀)
  var LH := LGeo.Height * LScaleY;

  var LKX0: Single := 0;
  var LKXX: Single := LScaleX;
  var LKXY: Single := 0;
  var LKY0: Single := 0;
  var LKYX: Single := 0;
  var LKYY: Single := LScaleY;
  var LTextAngle: Single := 0;

  case FAngle of
    ba90:
      begin
        LKX0 := LH;  LKXX := 0;        LKXY := -LScaleY;
        LKY0 := 0;   LKYX := LScaleX;  LKYY := 0;
        LTextAngle := 90;
      end;
    ba180:
      begin
        LKX0 := LW;  LKXX := -LScaleX; LKXY := 0;
        LKY0 := LH;  LKYX := 0;        LKYY := -LScaleY;
        LTextAngle := 180;
      end;
    ba270:
      begin
        LKX0 := 0;   LKXX := 0;        LKXY := LScaleY;
        LKY0 := LW;  LKYX := -LScaleX; LKYY := 0;
        LTextAngle := 270;
      end;
  end;

  { 회전 뒤 캔버스에서 차지하는 크기로 가운데 정렬한다. }
  var LCanvasW := LW;
  var LCanvasH := LH;
  if LSwap then
  begin
    LCanvasW := LH;
    LCanvasH := LW;
  end;

  var LOffsetX := ABounds.Left + (ABounds.Width - LCanvasW) / 2;
  var LOffsetY := ABounds.Top + (ABounds.Height - LCanvasH) / 2;
  if ASnapToInteger then
  begin
    LOffsetX := Floor(LOffsetX);
    LOffsetY := Floor(LOffsetY);
  end;

  LOffsetX := LOffsetX + LKX0;
  LOffsetY := LOffsetY + LKY0;

  var LBar := TColorArgb.FromColor(FBarColor);

  for var I := 0 to High(LGeo.Rects) do
  begin
    var LR := LGeo.Rects[I];
    var LY1 := LR.Y + LBand;
    var LY2 := LR.Y + LR.H + LBand;

    var LAX := LOffsetX + LKXX * LR.X + LKXY * LY1;
    var LAY := LOffsetY + LKYX * LR.X + LKYY * LY1;
    var LBX := LOffsetX + LKXX * (LR.X + LR.W) + LKXY * LY2;
    var LBY := LOffsetY + LKYX * (LR.X + LR.W) + LKYY * LY2;

    ACanvas.FillRect(RectF(
      Min(LAX, LBX), Min(LAY, LBY),
      Max(LAX, LBX), Max(LAY, LBY)), LBar);
  end;

  { MaxiCode 육각형 — 정점 6개를 직접 잇는다. zint 의 hexagon 은 <b>뾰족한 위</b>
    방향이고 Diameter 는 짧은(마주 보는 변 사이) 지름이다. 긴 지름 = 짧은 × 2/√3.

    주의: Diameter 는 <b>명목 치수</b>라 격자 간격과 정확히 같다 — 그대로 그리면 이웃과
    맞닿아 검은 덩어리로 뭉치고 리더가 육각형 경계를 못 찾는다. zint 자신의 래스터도
    변마다 약 5%씩 깎는다(raster.c 의 hx_start/hx_end, ISO/IEC 16023:2000 Annexe J.4). }
  for var I := 0 to High(LGeo.Hexagons) do
  begin
    var LHex := LGeo.Hexagons[I];
    var LCX := LOffsetX + LKXX * LHex.CX + LKXY * (LHex.CY + LBand);
    var LCY := LOffsetY + LKYX * LHex.CX + LKYY * (LHex.CY + LBand);

    { 반지름은 <b>모듈 단위</b>로 잡아 두고 정점마다 방향을 옮긴다 — 그래야 회전해도
      육각형이 같이 돌아간다. 캔버스 픽셀로 먼저 바꾸면 90도에서 눕지 않는다. }
    var LRX := LHex.Diameter / 2 * MAXICODE_HEX_INSET;              // 짧은 반지름
    var LRY := LHex.Diameter / 2 * 1.1547 * MAXICODE_HEX_INSET;     // 긴 반지름

    ACanvas.BeginPath;
    for var V := 0 to 5 do
    begin
      var LDX := MAXICODE_HEX_X[V] * LRX;
      var LDY := MAXICODE_HEX_Y[V] * LRY;
      var LPX := LCX + LKXX * LDX + LKXY * LDY;
      var LPY := LCY + LKYX * LDX + LKYY * LDY;

      if V = 0 then
      begin
        ACanvas.MoveTo(LPX, LPY);
      end
      else
      begin
        ACanvas.LineTo(LPX, LPY);
      end;
    end;

    ACanvas.ClosePath;
    ACanvas.FillPath(LBar);
  end;

  { MaxiCode 중앙 과녁 — Width 가 0 이면 채운 원, 아니면 그 두께의 링이다. }
  for var I := 0 to High(LGeo.Circles) do
  begin
    var LC := LGeo.Circles[I];
    { 원은 돌려도 원이라 중심만 옮기면 된다. }
    var LCX := LOffsetX + LKXX * LC.CX + LKXY * (LC.CY + LBand);
    var LCY := LOffsetY + LKYX * LC.CX + LKYY * (LC.CY + LBand);
    var LOuter := LC.Diameter * LScaleX / 2;

    if LC.Width > 0 then
    begin
      ACanvas.BeginPath;
      ACanvas.PathArc(LCX, LCY, LOuter, 0, 2 * Pi);
      ACanvas.ClosePath;
      ACanvas.StrokePath(LBar, LC.Width * LScaleX);
    end
    else
    begin
      ACanvas.FillCircle(LCX, LCY, LOuter, LBar);
    end;
  end;

  { 로고 — 심볼을 다 그린 뒤 그 위에 얹는다. 판독 원리와 제약은 Logo 프로퍼티 주석 참조. }
  if HasLogo then
  begin
    var LSide := LW;
    if LH < LSide then
    begin
      LSide := LH;
    end;

    var LLogoSide := LSide * FLogoSize;
    var LPad := LSide * FLogoPadding;

    { 주의: 로고는 <b>돌리지 않는다</b> — 그림이 뒤집히면 브랜드가 거꾸로 찍힌다.
      자리만 심볼 중심으로 옮긴다. }
    var LCX := LOffsetX + LKXX * (LGeo.Width / 2) + LKXY * (LGeo.Height / 2 + LBand);
    var LCY := LOffsetY + LKYX * (LGeo.Width / 2) + LKYY * (LGeo.Height / 2 + LBand);

    { 주의: 로고를 얹기 전에 밝은 여백을 먼저 깐다. 없으면 로고 가장자리가 데이터 모듈과
      맞붙고, 리더의 이진화에서 그 경계가 번지면 이웃 모듈까지 망가진다. }
    if LPad > 0 then
    begin
      ACanvas.FillRect(RectF(
        LCX - LLogoSide / 2 - LPad, LCY - LLogoSide / 2 - LPad,
        LCX + LLogoSide / 2 + LPad, LCY + LLogoSide / 2 + LPad), FLogoPadColor);
    end;

    var LRgba := GetLogoRgba;
    if Length(LRgba) > 0 then
    begin
      ACanvas.DrawPixels(RectF(
        LCX - LLogoSide / 2, LCY - LLogoSide / 2,
        LCX + LLogoSide / 2, LCY + LLogoSide / 2), LRgba, FLogoRgbaW, FLogoRgbaH, True);
    end;
  end;

  { HRT — 글꼴 크기는 <b>X 배율</b>로 정한다. Y 배율을 쓰면 1D 에서 컨트롤을 세로로
    늘일 때마다 글자가 같이 늘어난다. }
  if FShowText and (Length(LGeo.Texts) > 0) then
  begin
    for var I := 0 to High(LGeo.Texts) do
    begin
      var LT := LGeo.Texts[I];
      if LT.Text = '' then
      begin
        Continue;
      end;

      var LSize := LT.FontSize * LScaleX;
      if FText.FontSize > 0 then
      begin
        LSize := FText.FontSize;
      end;

      if LSize < 4 then
      begin
        Continue;   // 이 크기면 읽히지 않는다 — 바를 가리느니 생략한다
      end;

      var LFont := FText.FontName;
      if LFont = '' then
      begin
        LFont := BARCODE_HRT_FONT;
      end;

      ACanvas.SetFont(LFont, LSize, FText.Bold, FText.Italic);

      var LAlign := taCenter;
      case LT.Align of
        1: LAlign := taLeftJustify;
        2: LAlign := taRightJustify;
      end;

      { zint 의 Y 는 베이스라인, 캔버스의 Y 는 상단이다 — 글자 높이만큼 올린다.
        주의: 모듈 단위로 올린다. 캔버스 픽셀로 빼면 회전했을 때 <b>엉뚱한 축</b>으로
        밀려 글자가 심볼을 파고든다. }
      var LTextH := ACanvas.MeasureText(LT.Text).cy / LScaleY;

      { 위로 옮길 때는 베이스라인을 띠의 아래쪽에 둔다 — 심볼은 이미 그만큼 내려가 있다. }
      var LBaseY := LT.Y + LBand;
      if LBand > 0 then
      begin
        LBaseY := LBand;
      end;

      var LTopY := LBaseY - LTextH;

      ACanvas.DrawText(LT.Text,
        LOffsetX + LKXX * LT.X + LKXY * LTopY,
        LOffsetY + LKYX * LT.X + LKYY * LTopY,
        LBar, LAlign, LTextAngle);
    end;
  end;

  Result := True;
end;

procedure TBarcode.SetBarColor(const AValue: TColor);
begin
  if FBarColor = AValue then
  begin
    Exit;
  end;

  FBarColor := AValue;
  Invalidate;
end;

procedure TBarcode.SetData(const AValue: string);
begin
  if FData = AValue then
  begin
    Exit;
  end;

  FData := AValue;
  InvalidateGeometry;

  { 주의: 보조기술에 알릴 값(UIAValue)을 만들면 그 자리에서 인코딩이 돈다. 폼을 읽는 중에는 Data 가 Symbology 보다 먼저 와
    기본 심볼로지로 헛되이 인코딩하고 「인코딩 실패」 경고와 OnEncoded 를 남겼다 — 읽는 중이거나 창이 아직 없으면(알릴
    상대가 없다) 건너뛴다. }
  if (csLoading in ComponentState) or not HandleAllocated then
  begin
    Exit;
  end;

  var LUIANew := UIAValue;
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LUIANew);
  FUIAValueLast := LUIANew;

end;

procedure TBarcode.SetModuleWidth(const AValue: Integer);
begin
  if FModuleWidth = AValue then
  begin
    Exit;
  end;

  FModuleWidth := Max(0, AValue);
  Invalidate;
end;

procedure TBarcode.SetQuietZones(const AValue: Boolean);
begin
  if FQuietZones = AValue then
  begin
    Exit;
  end;

  FQuietZones := AValue;
  InvalidateGeometry;
end;

procedure TBarcode.SetShowText(const AValue: Boolean);
begin
  if FShowText = AValue then
  begin
    Exit;
  end;

  FShowText := AValue;
  InvalidateGeometry;
end;

procedure TBarcode.SetSymbology(const AValue: TBarcodeSymbology);
begin
  if FSymbology = AValue then
  begin
    Exit;
  end;

  FSymbology := AValue;
  InvalidateGeometry;
end;

function TBarcode.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  if IsEncoded then
  begin
    Result := 1;
  end
  else
  begin
    Result := 0;
  end;
end;

procedure TBarcode.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
  { 주의: 인쇄는 정수 스냅을 하지 않는다. 논리 좌표를 그대로 내고 래스터화는 프린터
    해상도에 맡기는 쪽이, 96DPI 격자에 먼저 맞춘 뒤 확대하는 것보다 정확하다. }
  RenderTo(ACanvas, APage.ContentRect, False);
end;

function TBarcode.UIARole: TUIARole;
begin
  Result := urImage;
end;

function TBarcode.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Format('%s 바코드', [BarcodeName(FSymbology)]);
  end;
end;

{ 스크린 리더에게는 바 그림이 아니라 <b>담긴 값</b>이 정보다. 실패했으면 사유를 읽어 준다. }
function TBarcode.UIAValue: string;
begin
  var LGeo := GetGeometry;
  if LGeo.IsValid then
  begin
    Result := FData;
  end
  else
  begin
    Result := LGeo.ErrorText;
  end;
end;

function TBarcode.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TBarcode.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TBarcode.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TBarcode.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TBarcode.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TBarcode.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TBarcode.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — 보조기술이 바코드 데이터를 바꾸게 두지 않는다.
end;

function TBarcode.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TBarcode.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TBarcode.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TBarcode.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TBarcode.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TBarcode.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TBarcode.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TBarcode.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TBarcode.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TBarcode.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TBarcode.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
