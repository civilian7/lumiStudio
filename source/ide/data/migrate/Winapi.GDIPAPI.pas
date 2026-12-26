{ The flat API of GDI+ (gdiplus.dll) with the names Delphi's unit of this name gives it: types, constants, the Gdip…
  functions and the small makers (MakeColor, MakeRect …). lumi migrate puts this unit into a project that uses it; from
  then on it is the project's own. New code draws with TCanvas of Vcl.Graphics or with Direct2D.

  Written from Microsoft's description of the flat API, version 1.0. Winapi.GDIPOBJ starts GDI+; a program that uses this
  unit alone calls GdiplusStartup and GdiplusShutdown itself, as in Delphi.

  Different from Delphi's: no DirectDraw surfaces (GdipCreateBitmapFromDirectDrawSurface) and no GdipTestControl. }
unit Winapi.GDIPAPI;

{$MINENUMSIZE 4}  { the enumerations are ints of C }

interface

uses
  Winapi.Windows, Winapi.ActiveX, System.Types, System.SysUtils;

const
  WINGDIPDLL = 'gdiplus.dll';

  GDIP_EMFPLUS_RECORD_BASE = $4000;
  GDIP_WMF_RECORD_BASE = $10000;
  GDIP_EMFPLUSFLAGS_DISPLAY = 1;

  FlatnessDefault = 1.0 / 4.0;
  REAL_MAX: Single = 3.402823466E+38;
  REAL_MIN: Single = 1.175494351E-38;
  REAL_TOLERANCE: Single = 1.175494351E-36;
  REAL_EPSILON: Single = 1.192092896E-07;

type
  REAL = Single;
  PUINT = ^UINT;
  PBOOL = ^BOOL;
  PPropID = ^PROPID;

  { the objects of GDI+: handles, made and deleted by the functions below }
  GpGraphics = Pointer;
  GpImage = Pointer;
  GpBitmap = Pointer;
  GpMetafile = Pointer;
  GpPen = Pointer;
  GpBrush = Pointer;
  GpSolidFill = Pointer;
  GpLineGradient = Pointer;
  GpPathGradient = Pointer;
  GpHatch = Pointer;
  GpTexture = Pointer;
  GpPath = Pointer;
  GpPathIterator = Pointer;
  GpMatrix = Pointer;
  GpRegion = Pointer;
  GpFont = Pointer;
  GpFontFamily = Pointer;
  GpFontCollection = Pointer;
  GpStringFormat = Pointer;
  GpImageAttributes = Pointer;
  GpCachedBitmap = Pointer;
  GpCustomLineCap = Pointer;
  GpAdjustableArrowCap = Pointer;

  GraphicsState = UINT;
  GraphicsContainer = UINT;

type
  Status = (
    Ok,
    GenericError,
    InvalidParameter,
    OutOfMemory,
    ObjectBusy,
    InsufficientBuffer,
    NotImplemented,
    Win32Error,
    WrongState,
    Aborted,
    FileNotFound,
    ValueOverflow,
    AccessDenied,
    UnknownImageFormat,
    FontFamilyNotFound,
    FontStyleNotFound,
    NotTrueTypeFont,
    UnsupportedGdiplusVersion,
    GdiplusNotInitialized,
    PropertyNotFound,
    PropertyNotSupported);
  TStatus = Status;
  GpStatus = Status;

type
  FillMode = (
    FillModeAlternate,
    FillModeWinding);
  TFillMode = FillMode;

type
  QualityMode = (
    QualityModeInvalid = -1,
    QualityModeDefault,
    QualityModeLow,
    QualityModeHigh);
  TQualityMode = QualityMode;

type
  CompositingMode = (
    CompositingModeSourceOver,
    CompositingModeSourceCopy);
  TCompositingMode = CompositingMode;

type
  CompositingQuality = (
    CompositingQualityInvalid = -1,
    CompositingQualityDefault,
    CompositingQualityHighSpeed,
    CompositingQualityHighQuality,
    CompositingQualityGammaCorrected,
    CompositingQualityAssumeLinear);
  TCompositingQuality = CompositingQuality;

type
  Unit_ = (
    UnitWorld,
    UnitDisplay,
    UnitPixel,
    UnitPoint,
    UnitInch,
    UnitDocument,
    UnitMillimeter);
  TUnit = Unit_;

type
  MetafileFrameUnit = (
    MetafileFrameUnitPixel = 2,
    MetafileFrameUnitPoint,
    MetafileFrameUnitInch,
    MetafileFrameUnitDocument,
    MetafileFrameUnitMillimeter,
    MetafileFrameUnitGdi);
  TMetafileFrameUnit = MetafileFrameUnit;

type
  CoordinateSpace = (
    CoordinateSpaceWorld,
    CoordinateSpacePage,
    CoordinateSpaceDevice);
  TCoordinateSpace = CoordinateSpace;

type
  WrapMode = (
    WrapModeTile,
    WrapModeTileFlipX,
    WrapModeTileFlipY,
    WrapModeTileFlipXY,
    WrapModeClamp);
  TWrapMode = WrapMode;

type
  HatchStyle = (
    HatchStyleHorizontal,
    HatchStyleVertical,
    HatchStyleForwardDiagonal,
    HatchStyleBackwardDiagonal,
    HatchStyleCross,
    HatchStyleDiagonalCross,
    HatchStyle05Percent,
    HatchStyle10Percent,
    HatchStyle20Percent,
    HatchStyle25Percent,
    HatchStyle30Percent,
    HatchStyle40Percent,
    HatchStyle50Percent,
    HatchStyle60Percent,
    HatchStyle70Percent,
    HatchStyle75Percent,
    HatchStyle80Percent,
    HatchStyle90Percent,
    HatchStyleLightDownwardDiagonal,
    HatchStyleLightUpwardDiagonal,
    HatchStyleDarkDownwardDiagonal,
    HatchStyleDarkUpwardDiagonal,
    HatchStyleWideDownwardDiagonal,
    HatchStyleWideUpwardDiagonal,
    HatchStyleLightVertical,
    HatchStyleLightHorizontal,
    HatchStyleNarrowVertical,
    HatchStyleNarrowHorizontal,
    HatchStyleDarkVertical,
    HatchStyleDarkHorizontal,
    HatchStyleDashedDownwardDiagonal,
    HatchStyleDashedUpwardDiagonal,
    HatchStyleDashedHorizontal,
    HatchStyleDashedVertical,
    HatchStyleSmallConfetti,
    HatchStyleLargeConfetti,
    HatchStyleZigZag,
    HatchStyleWave,
    HatchStyleDiagonalBrick,
    HatchStyleHorizontalBrick,
    HatchStyleWeave,
    HatchStylePlaid,
    HatchStyleDivot,
    HatchStyleDottedGrid,
    HatchStyleDottedDiamond,
    HatchStyleShingle,
    HatchStyleTrellis,
    HatchStyleSphere,
    HatchStyleSmallGrid,
    HatchStyleSmallCheckerBoard,
    HatchStyleLargeCheckerBoard,
    HatchStyleOutlinedDiamond,
    HatchStyleSolidDiamond,
    HatchStyleTotal);
  THatchStyle = HatchStyle;

const
  HatchStyleLargeGrid = HatchStyleCross;
  HatchStyleMin = HatchStyleHorizontal;
  HatchStyleMax = HatchStyleSolidDiamond;

type
  DashStyle = (
    DashStyleSolid,
    DashStyleDash,
    DashStyleDot,
    DashStyleDashDot,
    DashStyleDashDotDot,
    DashStyleCustom);
  TDashStyle = DashStyle;

type
  DashCap = (
    DashCapFlat,
    DashCapRound = 2,
    DashCapTriangle);
  TDashCap = DashCap;

type
  LineCap = (
    LineCapFlat,
    LineCapSquare,
    LineCapRound,
    LineCapTriangle,
    LineCapNoAnchor = $10,
    LineCapSquareAnchor,
    LineCapRoundAnchor,
    LineCapDiamondAnchor,
    LineCapArrowAnchor,
    LineCapAnchorMask = $F0,
    LineCapCustom = $FF);
  TLineCap = LineCap;

type
  CustomLineCapType = (
    CustomLineCapTypeDefault,
    CustomLineCapTypeAdjustableArrow);
  TCustomLineCapType = CustomLineCapType;

type
  LineJoin = (
    LineJoinMiter,
    LineJoinBevel,
    LineJoinRound,
    LineJoinMiterClipped);
  TLineJoin = LineJoin;

{$PUSH}{$MINENUMSIZE 1}  { a byte: what GDI+ stores for a point }
type
  PathPointType = (
    PathPointTypeStart,
    PathPointTypeLine,
    PathPointTypeBezier = 3,
    PathPointTypePathTypeMask = 7,
    PathPointTypeDashMode = $10,
    PathPointTypePathMarker = $20,
    PathPointTypeCloseSubpath = $80);
  TPathPointType = PathPointType;
{$POP}

const
  PathPointTypeBezier3 = PathPointTypeBezier;

type
  WarpMode = (
    WarpModePerspective,
    WarpModeBilinear);
  TWarpMode = WarpMode;

type
  LinearGradientMode = (
    LinearGradientModeHorizontal,
    LinearGradientModeVertical,
    LinearGradientModeForwardDiagonal,
    LinearGradientModeBackwardDiagonal);
  TLinearGradientMode = LinearGradientMode;

type
  CombineMode = (
    CombineModeReplace,
    CombineModeIntersect,
    CombineModeUnion,
    CombineModeXor,
    CombineModeExclude,
    CombineModeComplement);
  TCombineMode = CombineMode;

type
  ImageType = (
    ImageTypeUnknown,
    ImageTypeBitmap,
    ImageTypeMetafile);
  TImageType = ImageType;

type
  InterpolationMode = (
    InterpolationModeInvalid = -1,
    InterpolationModeDefault,
    InterpolationModeLowQuality,
    InterpolationModeHighQuality,
    InterpolationModeBilinear,
    InterpolationModeBicubic,
    InterpolationModeNearestNeighbor,
    InterpolationModeHighQualityBilinear,
    InterpolationModeHighQualityBicubic);
  TInterpolationMode = InterpolationMode;

type
  PenAlignment = (
    PenAlignmentCenter,
    PenAlignmentInset);
  TPenAlignment = PenAlignment;

type
  BrushType = (
    BrushTypeSolidColor,
    BrushTypeHatchFill,
    BrushTypeTextureFill,
    BrushTypePathGradient,
    BrushTypeLinearGradient);
  TBrushType = BrushType;

type
  PenType = (
    PenTypeUnknown = -1,
    PenTypeSolidColor,
    PenTypeHatchFill,
    PenTypeTextureFill,
    PenTypePathGradient,
    PenTypeLinearGradient);
  TPenType = PenType;

type
  MatrixOrder = (
    MatrixOrderPrepend,
    MatrixOrderAppend);
  TMatrixOrder = MatrixOrder;

type
  GenericFontFamily = (
    GenericFontFamilySerif,
    GenericFontFamilySansSerif,
    GenericFontFamilyMonospace);
  TGenericFontFamily = GenericFontFamily;

type
  FontStyle = Integer;
  TFontStyle = FontStyle;

const
  FontStyleRegular = 0;
  FontStyleBold = 1;
  FontStyleItalic = 2;
  FontStyleBoldItalic = 3;
  FontStyleUnderline = 4;
  FontStyleStrikeout = 8;

type
  SmoothingMode = (
    SmoothingModeInvalid = -1,
    SmoothingModeDefault,
    SmoothingModeHighSpeed,
    SmoothingModeHighQuality,
    SmoothingModeNone,
    SmoothingModeAntiAlias,
    SmoothingModeAntiAlias8x8);
  TSmoothingMode = SmoothingMode;

const
  SmoothingModeAntiAlias8x4 = SmoothingModeAntiAlias;

type
  PixelOffsetMode = (
    PixelOffsetModeInvalid = -1,
    PixelOffsetModeDefault,
    PixelOffsetModeHighSpeed,
    PixelOffsetModeHighQuality,
    PixelOffsetModeNone,
    PixelOffsetModeHalf);
  TPixelOffsetMode = PixelOffsetMode;

type
  TextRenderingHint = (
    TextRenderingHintSystemDefault,
    TextRenderingHintSingleBitPerPixelGridFit,
    TextRenderingHintSingleBitPerPixel,
    TextRenderingHintAntiAliasGridFit,
    TextRenderingHintAntiAlias,
    TextRenderingHintClearTypeGridFit);
  TTextRenderingHint = TextRenderingHint;

type
  MetafileType = (
    MetafileTypeInvalid,
    MetafileTypeWmf,
    MetafileTypeWmfPlaceable,
    MetafileTypeEmf,
    MetafileTypeEmfPlusOnly,
    MetafileTypeEmfPlusDual);
  TMetafileType = MetafileType;

type
  EmfType = (
    EmfTypeEmfOnly = 3,
    EmfTypeEmfPlusOnly,
    EmfTypeEmfPlusDual);
  TEmfType = EmfType;

type
  ObjectType = (
    ObjectTypeInvalid,
    ObjectTypeBrush,
    ObjectTypePen,
    ObjectTypePath,
    ObjectTypeRegion,
    ObjectTypeImage,
    ObjectTypeFont,
    ObjectTypeStringFormat,
    ObjectTypeImageAttributes,
    ObjectTypeCustomLineCap);
  TObjectType = ObjectType;

const
  ObjectTypeMax = ObjectTypeCustomLineCap;
  ObjectTypeMin = ObjectTypeBrush;

type
  EmfPlusRecordType = (
    EmfRecordTypeHeader = 1,
    EmfRecordTypePolyBezier,
    EmfRecordTypePolygon,
    EmfRecordTypePolyline,
    EmfRecordTypePolyBezierTo,
    EmfRecordTypePolyLineTo,
    EmfRecordTypePolyPolyline,
    EmfRecordTypePolyPolygon,
    EmfRecordTypeSetWindowExtEx,
    EmfRecordTypeSetWindowOrgEx,
    EmfRecordTypeSetViewportExtEx,
    EmfRecordTypeSetViewportOrgEx,
    EmfRecordTypeSetBrushOrgEx,
    EmfRecordTypeEOF,
    EmfRecordTypeSetPixelV,
    EmfRecordTypeSetMapperFlags,
    EmfRecordTypeSetMapMode,
    EmfRecordTypeSetBkMode,
    EmfRecordTypeSetPolyFillMode,
    EmfRecordTypeSetROP2,
    EmfRecordTypeSetStretchBltMode,
    EmfRecordTypeSetTextAlign,
    EmfRecordTypeSetColorAdjustment,
    EmfRecordTypeSetTextColor,
    EmfRecordTypeSetBkColor,
    EmfRecordTypeOffsetClipRgn,
    EmfRecordTypeMoveToEx,
    EmfRecordTypeSetMetaRgn,
    EmfRecordTypeExcludeClipRect,
    EmfRecordTypeIntersectClipRect,
    EmfRecordTypeScaleViewportExtEx,
    EmfRecordTypeScaleWindowExtEx,
    EmfRecordTypeSaveDC,
    EmfRecordTypeRestoreDC,
    EmfRecordTypeSetWorldTransform,
    EmfRecordTypeModifyWorldTransform,
    EmfRecordTypeSelectObject,
    EmfRecordTypeCreatePen,
    EmfRecordTypeCreateBrushIndirect,
    EmfRecordTypeDeleteObject,
    EmfRecordTypeAngleArc,
    EmfRecordTypeEllipse,
    EmfRecordTypeRectangle,
    EmfRecordTypeRoundRect,
    EmfRecordTypeArc,
    EmfRecordTypeChord,
    EmfRecordTypePie,
    EmfRecordTypeSelectPalette,
    EmfRecordTypeCreatePalette,
    EmfRecordTypeSetPaletteEntries,
    EmfRecordTypeResizePalette,
    EmfRecordTypeRealizePalette,
    EmfRecordTypeExtFloodFill,
    EmfRecordTypeLineTo,
    EmfRecordTypeArcTo,
    EmfRecordTypePolyDraw,
    EmfRecordTypeSetArcDirection,
    EmfRecordTypeSetMiterLimit,
    EmfRecordTypeBeginPath,
    EmfRecordTypeEndPath,
    EmfRecordTypeCloseFigure,
    EmfRecordTypeFillPath,
    EmfRecordTypeStrokeAndFillPath,
    EmfRecordTypeStrokePath,
    EmfRecordTypeFlattenPath,
    EmfRecordTypeWidenPath,
    EmfRecordTypeSelectClipPath,
    EmfRecordTypeAbortPath,
    EmfRecordTypeReserved_069,
    EmfRecordTypeGdiComment,
    EmfRecordTypeFillRgn,
    EmfRecordTypeFrameRgn,
    EmfRecordTypeInvertRgn,
    EmfRecordTypePaintRgn,
    EmfRecordTypeExtSelectClipRgn,
    EmfRecordTypeBitBlt,
    EmfRecordTypeStretchBlt,
    EmfRecordTypeMaskBlt,
    EmfRecordTypePlgBlt,
    EmfRecordTypeSetDIBitsToDevice,
    EmfRecordTypeStretchDIBits,
    EmfRecordTypeExtCreateFontIndirect,
    EmfRecordTypeExtTextOutA,
    EmfRecordTypeExtTextOutW,
    EmfRecordTypePolyBezier16,
    EmfRecordTypePolygon16,
    EmfRecordTypePolyline16,
    EmfRecordTypePolyBezierTo16,
    EmfRecordTypePolylineTo16,
    EmfRecordTypePolyPolyline16,
    EmfRecordTypePolyPolygon16,
    EmfRecordTypePolyDraw16,
    EmfRecordTypeCreateMonoBrush,
    EmfRecordTypeCreateDIBPatternBrushPt,
    EmfRecordTypeExtCreatePen,
    EmfRecordTypePolyTextOutA,
    EmfRecordTypePolyTextOutW,
    EmfRecordTypeSetICMMode,
    EmfRecordTypeCreateColorSpace,
    EmfRecordTypeSetColorSpace,
    EmfRecordTypeDeleteColorSpace,
    EmfRecordTypeGLSRecord,
    EmfRecordTypeGLSBoundedRecord,
    EmfRecordTypePixelFormat,
    EmfRecordTypeDrawEscape,
    EmfRecordTypeExtEscape,
    EmfRecordTypeStartDoc,
    EmfRecordTypeSmallTextOut,
    EmfRecordTypeForceUFIMapping,
    EmfRecordTypeNamedEscape,
    EmfRecordTypeColorCorrectPalette,
    EmfRecordTypeSetICMProfileA,
    EmfRecordTypeSetICMProfileW,
    EmfRecordTypeAlphaBlend,
    EmfRecordTypeSetLayout,
    EmfRecordTypeTransparentBlt,
    EmfRecordTypeReserved_117,
    EmfRecordTypeGradientFill,
    EmfRecordTypeSetLinkedUFIs,
    EmfRecordTypeSetTextJustification,
    EmfRecordTypeColorMatchToTargetW,
    EmfRecordTypeCreateColorSpaceW,
    EmfPlusRecordTypeInvalid = $4000,
    EmfPlusRecordTypeHeader,
    EmfPlusRecordTypeEndOfFile,
    EmfPlusRecordTypeComment,
    EmfPlusRecordTypeGetDC,
    EmfPlusRecordTypeMultiFormatStart,
    EmfPlusRecordTypeMultiFormatSection,
    EmfPlusRecordTypeMultiFormatEnd,
    EmfPlusRecordTypeObject,
    EmfPlusRecordTypeClear,
    EmfPlusRecordTypeFillRects,
    EmfPlusRecordTypeDrawRects,
    EmfPlusRecordTypeFillPolygon,
    EmfPlusRecordTypeDrawLines,
    EmfPlusRecordTypeFillEllipse,
    EmfPlusRecordTypeDrawEllipse,
    EmfPlusRecordTypeFillPie,
    EmfPlusRecordTypeDrawPie,
    EmfPlusRecordTypeDrawArc,
    EmfPlusRecordTypeFillRegion,
    EmfPlusRecordTypeFillPath,
    EmfPlusRecordTypeDrawPath,
    EmfPlusRecordTypeFillClosedCurve,
    EmfPlusRecordTypeDrawClosedCurve,
    EmfPlusRecordTypeDrawCurve,
    EmfPlusRecordTypeDrawBeziers,
    EmfPlusRecordTypeDrawImage,
    EmfPlusRecordTypeDrawImagePoints,
    EmfPlusRecordTypeDrawString,
    EmfPlusRecordTypeSetRenderingOrigin,
    EmfPlusRecordTypeSetAntiAliasMode,
    EmfPlusRecordTypeSetTextRenderingHint,
    EmfPlusRecordTypeSetTextContrast,
    EmfPlusRecordTypeSetInterpolationMode,
    EmfPlusRecordTypeSetPixelOffsetMode,
    EmfPlusRecordTypeSetCompositingMode,
    EmfPlusRecordTypeSetCompositingQuality,
    EmfPlusRecordTypeSave,
    EmfPlusRecordTypeRestore,
    EmfPlusRecordTypeBeginContainer,
    EmfPlusRecordTypeBeginContainerNoParams,
    EmfPlusRecordTypeEndContainer,
    EmfPlusRecordTypeSetWorldTransform,
    EmfPlusRecordTypeResetWorldTransform,
    EmfPlusRecordTypeMultiplyWorldTransform,
    EmfPlusRecordTypeTranslateWorldTransform,
    EmfPlusRecordTypeScaleWorldTransform,
    EmfPlusRecordTypeRotateWorldTransform,
    EmfPlusRecordTypeSetPageTransform,
    EmfPlusRecordTypeResetClip,
    EmfPlusRecordTypeSetClipRect,
    EmfPlusRecordTypeSetClipPath,
    EmfPlusRecordTypeSetClipRegion,
    EmfPlusRecordTypeOffsetClip,
    EmfPlusRecordTypeDrawDriverString,
    EmfPlusRecordTotal,
    WmfRecordTypeSaveDC = $1001E,
    WmfRecordTypeRealizePalette = $10035,
    WmfRecordTypeSetPalEntries = $10037,
    WmfRecordTypeStartPage = $1004F,
    WmfRecordTypeEndPage,
    WmfRecordTypeAbortDoc = $10052,
    WmfRecordTypeEndDoc = $1005E,
    WmfRecordTypeCreatePalette = $100F7,
    WmfRecordTypeCreateBrush,
    WmfRecordTypeSetBkMode = $10102,
    WmfRecordTypeSetMapMode,
    WmfRecordTypeSetROP2,
    WmfRecordTypeSetRelAbs,
    WmfRecordTypeSetPolyFillMode,
    WmfRecordTypeSetStretchBltMode,
    WmfRecordTypeSetTextCharExtra,
    WmfRecordTypeRestoreDC = $10127,
    WmfRecordTypeInvertRegion = $1012A,
    WmfRecordTypePaintRegion,
    WmfRecordTypeSelectClipRegion,
    WmfRecordTypeSelectObject,
    WmfRecordTypeSetTextAlign,
    WmfRecordTypeResizePalette = $10139,
    WmfRecordTypeDIBCreatePatternBrush = $10142,
    WmfRecordTypeSetLayout = $10149,
    WmfRecordTypeResetDC = $1014C,
    WmfRecordTypeStartDoc,
    WmfRecordTypeDeleteObject = $101F0,
    WmfRecordTypeCreatePatternBrush = $101F9,
    WmfRecordTypeSetBkColor = $10201,
    WmfRecordTypeSetTextColor = $10209,
    WmfRecordTypeSetTextJustification,
    WmfRecordTypeSetWindowOrg,
    WmfRecordTypeSetWindowExt,
    WmfRecordTypeSetViewportOrg,
    WmfRecordTypeSetViewportExt,
    WmfRecordTypeOffsetWindowOrg,
    WmfRecordTypeOffsetViewportOrg = $10211,
    WmfRecordTypeLineTo = $10213,
    WmfRecordTypeMoveTo,
    WmfRecordTypeOffsetClipRgn = $10220,
    WmfRecordTypeFillRegion = $10228,
    WmfRecordTypeSetMapperFlags = $10231,
    WmfRecordTypeSelectPalette = $10234,
    WmfRecordTypeCreatePenIndirect = $102FA,
    WmfRecordTypeCreateFontIndirect,
    WmfRecordTypeCreateBrushIndirect,
    WmfRecordTypeCreateBitmapIndirect,
    WmfRecordTypePolygon = $10324,
    WmfRecordTypePolyline,
    WmfRecordTypeScaleWindowExt = $10410,
    WmfRecordTypeScaleViewportExt = $10412,
    WmfRecordTypeExcludeClipRect = $10415,
    WmfRecordTypeIntersectClipRect,
    WmfRecordTypeEllipse = $10418,
    WmfRecordTypeFloodFill,
    WmfRecordTypeRectangle = $1041B,
    WmfRecordTypeSetPixel = $1041F,
    WmfRecordTypeFrameRegion = $10429,
    WmfRecordTypeAnimatePalette = $10436,
    WmfRecordTypeTextOut = $10521,
    WmfRecordTypePolyPolygon = $10538,
    WmfRecordTypeExtFloodFill = $10548,
    WmfRecordTypeRoundRect = $1061C,
    WmfRecordTypePatBlt,
    WmfRecordTypeEscape = $10626,
    WmfRecordTypeDrawText = $1062F,
    WmfRecordTypeCreateBitmap = $106FE,
    WmfRecordTypeCreateRegion,
    WmfRecordTypeArc = $10817,
    WmfRecordTypePie = $1081A,
    WmfRecordTypeChord = $10830,
    WmfRecordTypeBitBlt = $10922,
    WmfRecordTypeDIBBitBlt = $10940,
    WmfRecordTypeExtTextOut = $10A32,
    WmfRecordTypeStretchBlt = $10B23,
    WmfRecordTypeDIBStretchBlt = $10B41,
    WmfRecordTypeSetDIBToDev = $10D33,
    WmfRecordTypeStretchDIB = $10F43);
  TEmfPlusRecordType = EmfPlusRecordType;

const
  EmfRecordTypeMax = EmfRecordTypeCreateColorSpaceW;
  EmfRecordTypeMin = EmfRecordTypeHeader;
  EmfPlusRecordTypeMax = EmfPlusRecordTypeDrawDriverString;
  EmfPlusRecordTypeMin = EmfPlusRecordTypeHeader;

type
  StringFormatFlags = Integer;
  TStringFormatFlags = StringFormatFlags;

const
  StringFormatFlagsDirectionRightToLeft = 1;
  StringFormatFlagsDirectionVertical = 2;
  StringFormatFlagsNoFitBlackBox = 4;
  StringFormatFlagsDisplayFormatControl = $20;
  StringFormatFlagsNoFontFallback = $400;
  StringFormatFlagsMeasureTrailingSpaces = $800;
  StringFormatFlagsNoWrap = $1000;
  StringFormatFlagsLineLimit = $2000;
  StringFormatFlagsNoClip = $4000;
  StringFormatFlagsBypassGDI = $80000000;

type
  StringTrimming = (
    StringTrimmingNone,
    StringTrimmingCharacter,
    StringTrimmingWord,
    StringTrimmingEllipsisCharacter,
    StringTrimmingEllipsisWord,
    StringTrimmingEllipsisPath);
  TStringTrimming = StringTrimming;

type
  StringDigitSubstitute = (
    StringDigitSubstituteUser,
    StringDigitSubstituteNone,
    StringDigitSubstituteNational,
    StringDigitSubstituteTraditional);
  TStringDigitSubstitute = StringDigitSubstitute;

type
  HotkeyPrefix = (
    HotkeyPrefixNone,
    HotkeyPrefixShow,
    HotkeyPrefixHide);
  THotkeyPrefix = HotkeyPrefix;

type
  StringAlignment = (
    StringAlignmentNear,
    StringAlignmentCenter,
    StringAlignmentFar);
  TStringAlignment = StringAlignment;

type
  DriverStringOptions = Integer;
  TDriverStringOptions = DriverStringOptions;

const
  DriverStringOptionsCmapLookup = 1;
  DriverStringOptionsVertical = 2;
  DriverStringOptionsRealizedAdvance = 4;
  DriverStringOptionsLimitSubpixel = 8;

type
  FlushIntention = (
    FlushIntentionFlush,
    FlushIntentionSync);
  TFlushIntention = FlushIntention;

type
  EncoderParameterValueType = Integer;
  TEncoderParameterValueType = EncoderParameterValueType;

const
  EncoderParameterValueTypeByte = 1;
  EncoderParameterValueTypeASCII = 2;
  EncoderParameterValueTypeShort = 3;
  EncoderParameterValueTypeLong = 4;
  EncoderParameterValueTypeRational = 5;
  EncoderParameterValueTypeLongRange = 6;
  EncoderParameterValueTypeUndefined = 7;
  EncoderParameterValueTypeRationalRange = 8;

type
  EncoderValue = (
    EncoderValueColorTypeCMYK,
    EncoderValueColorTypeYCCK,
    EncoderValueCompressionLZW,
    EncoderValueCompressionCCITT3,
    EncoderValueCompressionCCITT4,
    EncoderValueCompressionRle,
    EncoderValueCompressionNone,
    EncoderValueScanMethodInterlaced,
    EncoderValueScanMethodNonInterlaced,
    EncoderValueVersionGif87,
    EncoderValueVersionGif89,
    EncoderValueRenderProgressive,
    EncoderValueRenderNonProgressive,
    EncoderValueTransformRotate90,
    EncoderValueTransformRotate180,
    EncoderValueTransformRotate270,
    EncoderValueTransformFlipHorizontal,
    EncoderValueTransformFlipVertical,
    EncoderValueMultiFrame,
    EncoderValueLastFrame,
    EncoderValueFlush,
    EncoderValueFrameDimensionTime,
    EncoderValueFrameDimensionResolution,
    EncoderValueFrameDimensionPage);
  TEncoderValue = EncoderValue;

type
  EmfToWmfBitsFlags = (
    EmfToWmfBitsFlagsDefault,
    EmfToWmfBitsFlagsEmbedEmf,
    EmfToWmfBitsFlagsIncludePlaceable,
    EmfToWmfBitsFlagsNoXORClip = 4);
  TEmfToWmfBitsFlags = EmfToWmfBitsFlags;

type
  PaletteFlags = (
    PaletteFlagsHasAlpha = 1,
    PaletteFlagsGrayScale,
    PaletteFlagsHalftone = 4);
  TPaletteFlags = PaletteFlags;

type
  ImageCodecFlags = (
    ImageCodecFlagsEncoder = 1,
    ImageCodecFlagsDecoder,
    ImageCodecFlagsSupportBitmap = 4,
    ImageCodecFlagsSupportVector = 8,
    ImageCodecFlagsSeekableEncode = $10,
    ImageCodecFlagsBlockingDecode = $20,
    ImageCodecFlagsBuiltin = $10000,
    ImageCodecFlagsSystem = $20000,
    ImageCodecFlagsUser = $40000);
  TImageCodecFlags = ImageCodecFlags;

type
  ImageLockMode = Integer;
  TImageLockMode = ImageLockMode;

const
  ImageLockModeRead = 1;
  ImageLockModeWrite = 2;
  ImageLockModeUserInputBuf = 4;

type
  ImageFlags = (
    ImageFlagsNone,
    ImageFlagsScalable,
    ImageFlagsHasAlpha,
    ImageFlagsHasTranslucent = 4,
    ImageFlagsPartiallyScalable = 8,
    ImageFlagsColorSpaceRGB = $10,
    ImageFlagsColorSpaceCMYK = $20,
    ImageFlagsColorSpaceGRAY = $40,
    ImageFlagsColorSpaceYCBCR = $80,
    ImageFlagsColorSpaceYCCK = $100,
    ImageFlagsHasRealDPI = $1000,
    ImageFlagsHasRealPixelSize = $2000,
    ImageFlagsReadOnly = $10000,
    ImageFlagsCaching = $20000);
  TImageFlags = ImageFlags;

type
  RotateFlipType = (
    RotateNoneFlipNone,
    Rotate90FlipNone,
    Rotate180FlipNone,
    Rotate270FlipNone,
    RotateNoneFlipX,
    Rotate90FlipX,
    Rotate180FlipX,
    Rotate270FlipX);
  TRotateFlipType = RotateFlipType;

const
  RotateNoneFlipY = Rotate180FlipX;
  Rotate90FlipY = Rotate270FlipX;
  Rotate180FlipY = RotateNoneFlipX;
  Rotate270FlipY = Rotate90FlipX;
  RotateNoneFlipXY = Rotate180FlipNone;
  Rotate90FlipXY = Rotate270FlipNone;
  Rotate180FlipXY = RotateNoneFlipNone;
  Rotate270FlipXY = Rotate90FlipNone;

type
  ColorMode = (
    ColorModeARGB32,
    ColorModeARGB64);
  TColorMode = ColorMode;

type
  ColorChannelFlags = (
    ColorChannelFlagsC,
    ColorChannelFlagsM,
    ColorChannelFlagsY,
    ColorChannelFlagsK,
    ColorChannelFlagsLast);
  TColorChannelFlags = ColorChannelFlags;

type
  ColorMatrixFlags = (
    ColorMatrixFlagsDefault,
    ColorMatrixFlagsSkipGrays,
    ColorMatrixFlagsAltGray);
  TColorMatrixFlags = ColorMatrixFlags;

type
  ColorAdjustType = (
    ColorAdjustTypeDefault,
    ColorAdjustTypeBitmap,
    ColorAdjustTypeBrush,
    ColorAdjustTypePen,
    ColorAdjustTypeText,
    ColorAdjustTypeCount,
    ColorAdjustTypeAny);
  TColorAdjustType = ColorAdjustType;

type
  DebugEventLevel = (
    DebugEventLevelFatal,
    DebugEventLevelWarning);
  TDebugEventLevel = DebugEventLevel;
type
  PStringDigitSubstitute = ^StringDigitSubstitute;

{ ---- colours: $AARRGGBB, unlike TColor and COLORREF ($00BBGGRR) ---- }

type
  ARGB = DWORD;
  PARGB = ^ARGB;
  TGPColor = ARGB;
  PGPColor = PARGB;

const
  ALPHA_SHIFT = 24;
  RED_SHIFT = 16;
  GREEN_SHIFT = 8;
  BLUE_SHIFT = 0;
  ALPHA_MASK = ARGB($FF000000);

  AlphaShift = ALPHA_SHIFT;
  RedShift = RED_SHIFT;
  GreenShift = GREEN_SHIFT;
  BlueShift = BLUE_SHIFT;

  AlphaMask = ARGB($FF000000);
  RedMask = ARGB($00FF0000);
  GreenMask = ARGB($0000FF00);
  BlueMask = ARGB($000000FF);

  aclAliceBlue = ARGB($FFF0F8FF);
  aclAntiqueWhite = ARGB($FFFAEBD7);
  aclAqua = ARGB($FF00FFFF);
  aclAquamarine = ARGB($FF7FFFD4);
  aclAzure = ARGB($FFF0FFFF);
  aclBeige = ARGB($FFF5F5DC);
  aclBisque = ARGB($FFFFE4C4);
  aclBlack = ARGB($FF000000);
  aclBlanchedAlmond = ARGB($FFFFEBCD);
  aclBlue = ARGB($FF0000FF);
  aclBlueViolet = ARGB($FF8A2BE2);
  aclBrown = ARGB($FFA52A2A);
  aclBurlyWood = ARGB($FFDEB887);
  aclCadetBlue = ARGB($FF5F9EA0);
  aclChartreuse = ARGB($FF7FFF00);
  aclChocolate = ARGB($FFD2691E);
  aclCoral = ARGB($FFFF7F50);
  aclCornflowerBlue = ARGB($FF6495ED);
  aclCornsilk = ARGB($FFFFF8DC);
  aclCrimson = ARGB($FFDC143C);
  aclCyan = ARGB($FF00FFFF);
  aclDarkBlue = ARGB($FF00008B);
  aclDarkCyan = ARGB($FF008B8B);
  aclDarkGoldenrod = ARGB($FFB8860B);
  aclDarkGray = ARGB($FFA9A9A9);
  aclDarkGreen = ARGB($FF006400);
  aclDarkKhaki = ARGB($FFBDB76B);
  aclDarkMagenta = ARGB($FF8B008B);
  aclDarkOliveGreen = ARGB($FF556B2F);
  aclDarkOrange = ARGB($FFFF8C00);
  aclDarkOrchid = ARGB($FF9932CC);
  aclDarkRed = ARGB($FF8B0000);
  aclDarkSalmon = ARGB($FFE9967A);
  aclDarkSeaGreen = ARGB($FF8FBC8B);
  aclDarkSlateBlue = ARGB($FF483D8B);
  aclDarkSlateGray = ARGB($FF2F4F4F);
  aclDarkTurquoise = ARGB($FF00CED1);
  aclDarkViolet = ARGB($FF9400D3);
  aclDeepPink = ARGB($FFFF1493);
  aclDeepSkyBlue = ARGB($FF00BFFF);
  aclDimGray = ARGB($FF696969);
  aclDodgerBlue = ARGB($FF1E90FF);
  aclFirebrick = ARGB($FFB22222);
  aclFloralWhite = ARGB($FFFFFAF0);
  aclForestGreen = ARGB($FF228B22);
  aclFuchsia = ARGB($FFFF00FF);
  aclGainsboro = ARGB($FFDCDCDC);
  aclGhostWhite = ARGB($FFF8F8FF);
  aclGold = ARGB($FFFFD700);
  aclGoldenrod = ARGB($FFDAA520);
  aclGray = ARGB($FF808080);
  aclGreen = ARGB($FF008000);
  aclGreenYellow = ARGB($FFADFF2F);
  aclHoneydew = ARGB($FFF0FFF0);
  aclHotPink = ARGB($FFFF69B4);
  aclIndianRed = ARGB($FFCD5C5C);
  aclIndigo = ARGB($FF4B0082);
  aclIvory = ARGB($FFFFFFF0);
  aclKhaki = ARGB($FFF0E68C);
  aclLavender = ARGB($FFE6E6FA);
  aclLavenderBlush = ARGB($FFFFF0F5);
  aclLawnGreen = ARGB($FF7CFC00);
  aclLemonChiffon = ARGB($FFFFFACD);
  aclLightBlue = ARGB($FFADD8E6);
  aclLightCoral = ARGB($FFF08080);
  aclLightCyan = ARGB($FFE0FFFF);
  aclLightGoldenrodYellow = ARGB($FFFAFAD2);
  aclLightGray = ARGB($FFD3D3D3);
  aclLightGreen = ARGB($FF90EE90);
  aclLightPink = ARGB($FFFFB6C1);
  aclLightSalmon = ARGB($FFFFA07A);
  aclLightSeaGreen = ARGB($FF20B2AA);
  aclLightSkyBlue = ARGB($FF87CEFA);
  aclLightSlateGray = ARGB($FF778899);
  aclLightSteelBlue = ARGB($FFB0C4DE);
  aclLightYellow = ARGB($FFFFFFE0);
  aclLime = ARGB($FF00FF00);
  aclLimeGreen = ARGB($FF32CD32);
  aclLinen = ARGB($FFFAF0E6);
  aclMagenta = ARGB($FFFF00FF);
  aclMaroon = ARGB($FF800000);
  aclMediumAquamarine = ARGB($FF66CDAA);
  aclMediumBlue = ARGB($FF0000CD);
  aclMediumOrchid = ARGB($FFBA55D3);
  aclMediumPurple = ARGB($FF9370DB);
  aclMediumSeaGreen = ARGB($FF3CB371);
  aclMediumSlateBlue = ARGB($FF7B68EE);
  aclMediumSpringGreen = ARGB($FF00FA9A);
  aclMediumTurquoise = ARGB($FF48D1CC);
  aclMediumVioletRed = ARGB($FFC71585);
  aclMidnightBlue = ARGB($FF191970);
  aclMintCream = ARGB($FFF5FFFA);
  aclMistyRose = ARGB($FFFFE4E1);
  aclMoccasin = ARGB($FFFFE4B5);
  aclNavajoWhite = ARGB($FFFFDEAD);
  aclNavy = ARGB($FF000080);
  aclOldLace = ARGB($FFFDF5E6);
  aclOlive = ARGB($FF808000);
  aclOliveDrab = ARGB($FF6B8E23);
  aclOrange = ARGB($FFFFA500);
  aclOrangeRed = ARGB($FFFF4500);
  aclOrchid = ARGB($FFDA70D6);
  aclPaleGoldenrod = ARGB($FFEEE8AA);
  aclPaleGreen = ARGB($FF98FB98);
  aclPaleTurquoise = ARGB($FFAFEEEE);
  aclPaleVioletRed = ARGB($FFDB7093);
  aclPapayaWhip = ARGB($FFFFEFD5);
  aclPeachPuff = ARGB($FFFFDAB9);
  aclPeru = ARGB($FFCD853F);
  aclPink = ARGB($FFFFC0CB);
  aclPlum = ARGB($FFDDA0DD);
  aclPowderBlue = ARGB($FFB0E0E6);
  aclPurple = ARGB($FF800080);
  aclRed = ARGB($FFFF0000);
  aclRosyBrown = ARGB($FFBC8F8F);
  aclRoyalBlue = ARGB($FF4169E1);
  aclSaddleBrown = ARGB($FF8B4513);
  aclSalmon = ARGB($FFFA8072);
  aclSandyBrown = ARGB($FFF4A460);
  aclSeaGreen = ARGB($FF2E8B57);
  aclSeaShell = ARGB($FFFFF5EE);
  aclSienna = ARGB($FFA0522D);
  aclSilver = ARGB($FFC0C0C0);
  aclSkyBlue = ARGB($FF87CEEB);
  aclSlateBlue = ARGB($FF6A5ACD);
  aclSlateGray = ARGB($FF708090);
  aclSnow = ARGB($FFFFFAFA);
  aclSpringGreen = ARGB($FF00FF7F);
  aclSteelBlue = ARGB($FF4682B4);
  aclTan = ARGB($FFD2B48C);
  aclTeal = ARGB($FF008080);
  aclThistle = ARGB($FFD8BFD8);
  aclTomato = ARGB($FFFF6347);
  aclTransparent = ARGB($00FFFFFF);
  aclTurquoise = ARGB($FF40E0D0);
  aclViolet = ARGB($FFEE82EE);
  aclWheat = ARGB($FFF5DEB3);
  aclWhite = ARGB($FFFFFFFF);
  aclWhiteSmoke = ARGB($FFF5F5F5);
  aclYellow = ARGB($FFFFFF00);
  aclYellowGreen = ARGB($FF9ACD32);

function MakeColor(ARed, AGreen, ABlue: Byte): ARGB; overload;
function MakeColor(AAlpha, ARed, AGreen, ABlue: Byte): ARGB; overload;
function GetAlpha(AColor: ARGB): Byte;
function GetRed(AColor: ARGB): Byte;
function GetGreen(AColor: ARGB): Byte;
function GetBlue(AColor: ARGB): Byte;
{ opaque; a system colour (clBtnFace) goes through ColorToRGB first }
function ColorRefToARGB(AColor: COLORREF): ARGB;
function ARGBToColorRef(AColor: ARGB): COLORREF;

{ ---- points, sizes and rectangles: a rectangle has a width and a height, not a right and a bottom ---- }

type
  PGPPointF = ^TGPPointF;
  TGPPointF = packed record
    X, Y: Single;
  end;
  GpPointF = TGPPointF;
  TPointFDynArray = array of TGPPointF;

  PGPPoint = ^TGPPoint;
  TGPPoint = packed record
    X, Y: Integer;
  end;
  GpPoint = TGPPoint;
  TPointDynArray = array of TGPPoint;

  PGPSizeF = ^TGPSizeF;
  TGPSizeF = packed record
    Width, Height: Single;
  end;
  GpSizeF = TGPSizeF;

  PGPSize = ^TGPSize;
  TGPSize = packed record
    Width, Height: Integer;
  end;

  PGPRectF = ^TGPRectF;
  TGPRectF = packed record
    X, Y, Width, Height: Single;
  end;
  GpRectF = TGPRectF;
  TRectFDynArray = array of TGPRectF;

  PGPRect = ^TGPRect;
  TGPRect = packed record
    X, Y, Width, Height: Integer;
  end;
  GpRect = TGPRect;
  TRectDynArray = array of TGPRect;

function MakePoint(AX, AY: Single): TGPPointF; overload;
function MakePoint(AX, AY: Integer): TGPPoint; overload;
function MakeSize(AWidth, AHeight: Single): TGPSizeF; overload;
function MakeSize(AWidth, AHeight: Integer): TGPSize; overload;
function MakeRect(AX, AY, AWidth, AHeight: Single): TGPRectF; overload;
function MakeRect(const ALocation: TGPPointF; const ASize: TGPSizeF): TGPRectF; overload;
function MakeRect(AX, AY, AWidth, AHeight: Integer): TGPRect; overload;
function MakeRect(const ALocation: TGPPoint; const ASize: TGPSize): TGPRect; overload;
function MakeRect(const ARect: TRect): TGPRect; overload;

{ ---- images ---- }

type
  PixelFormat = Integer;
  TPixelFormat = PixelFormat;

const
  PixelFormatIndexed = $10000;
  PixelFormatGDI = $20000;
  PixelFormatAlpha = $40000;
  PixelFormatPAlpha = $80000;
  PixelFormatExtended = $100000;
  PixelFormatCanonical = $200000;
  PixelFormatUndefined = 0;
  PixelFormatDontCare = 0;
  PixelFormat1bppIndexed = $30101;
  PixelFormat4bppIndexed = $30402;
  PixelFormat8bppIndexed = $30803;
  PixelFormat16bppGrayScale = $101004;
  PixelFormat16bppRGB555 = $21005;
  PixelFormat16bppRGB565 = $21006;
  PixelFormat16bppARGB1555 = $61007;
  PixelFormat24bppRGB = $21808;
  PixelFormat32bppRGB = $22009;
  PixelFormat32bppARGB = $26200A;
  PixelFormat32bppPARGB = $E200B;
  PixelFormat48bppRGB = $10300C;
  PixelFormat64bppARGB = $34400D;
  PixelFormat64bppPARGB = $1C400E;
  PixelFormat32bppCMYK = $200F;
  PixelFormatMax = 16;

function GetPixelFormatSize(APixelFormat: PixelFormat): UINT;
function IsIndexedPixelFormat(APixelFormat: PixelFormat): Boolean;
function IsAlphaPixelFormat(APixelFormat: PixelFormat): Boolean;
function IsExtendedPixelFormat(APixelFormat: PixelFormat): Boolean;
function IsCanonicalPixelFormat(APixelFormat: PixelFormat): Boolean;

type
  PColorPalette = ^ColorPalette;
  ColorPalette = record
    Flags: UINT;
    Count: UINT;
    { Count of them }
    Entries: array[0..0] of ARGB;
  end;
  TColorPalette = ColorPalette;

  PColorMatrix = ^ColorMatrix;
  ColorMatrix = packed array[0..4, 0..4] of Single;
  TColorMatrix = ColorMatrix;

  PColorMap = ^ColorMap;
  ColorMap = packed record
    oldColor: ARGB;
    newColor: ARGB;
  end;
  TColorMap = ColorMap;

  PBitmapData = ^BitmapData;
  BitmapData = record
    Width: UINT;
    Height: UINT;
    { bytes from one row to the next; below 0 when the last row comes first }
    Stride: Integer;
    PixelFormat: Integer;
    Scan0: Pointer;
    Reserved: UINT_PTR;
  end;
  TBitmapData = BitmapData;

  PImageCodecInfo = ^ImageCodecInfo;
  ImageCodecInfo = record
    Clsid: TGUID;
    FormatID: TGUID;
    CodecName: PWideChar;
    DllName: PWideChar;
    FormatDescription: PWideChar;
    FilenameExtension: PWideChar;
    MimeType: PWideChar;
    Flags: DWORD;
    Version: DWORD;
    SigCount: DWORD;
    SigSize: DWORD;
    SigPattern: PByte;
    SigMask: PByte;
  end;
  TImageCodecInfo = ImageCodecInfo;

  PEncoderParameter = ^EncoderParameter;
  EncoderParameter = record
    Guid: TGUID;
    NumberOfValues: ULONG;
    { EncoderParameterValueType… }
    Type_: ULONG;
    Value: Pointer;
  end;
  TEncoderParameter = EncoderParameter;

  PEncoderParameters = ^EncoderParameters;
  EncoderParameters = record
    Count: UINT;
    { Count of them: more than one needs memory of its own (SizeOf(TEncoderParameters) + (Count - 1) *
      SizeOf(TEncoderParameter)) }
    Parameter: array[0..0] of TEncoderParameter;
  end;
  TEncoderParameters = EncoderParameters;

  PPropertyItem = ^PropertyItem;
  PropertyItem = record
    id: PROPID;
    length: ULONG;
    type_: Word;
    value: Pointer;
  end;
  TPropertyItem = PropertyItem;

const
  PropertyTagTypeByte = 1;
  PropertyTagTypeASCII = 2;
  PropertyTagTypeShort = 3;
  PropertyTagTypeLong = 4;
  PropertyTagTypeRational = 5;
  PropertyTagTypeUndefined = 7;
  PropertyTagTypeSLONG = 9;
  PropertyTagTypeSRational = 10;
  PropertyTagExifIFD = $8769;
  PropertyTagGpsIFD = $8825;
  PropertyTagNewSubfileType = $00FE;
  PropertyTagSubfileType = $00FF;
  PropertyTagImageWidth = $0100;
  PropertyTagImageHeight = $0101;
  PropertyTagBitsPerSample = $0102;
  PropertyTagCompression = $0103;
  PropertyTagPhotometricInterp = $0106;
  PropertyTagThreshHolding = $0107;
  PropertyTagCellWidth = $0108;
  PropertyTagCellHeight = $0109;
  PropertyTagFillOrder = $010A;
  PropertyTagDocumentName = $010D;
  PropertyTagImageDescription = $010E;
  PropertyTagEquipMake = $010F;
  PropertyTagEquipModel = $0110;
  PropertyTagStripOffsets = $0111;
  PropertyTagOrientation = $0112;
  PropertyTagSamplesPerPixel = $0115;
  PropertyTagRowsPerStrip = $0116;
  PropertyTagStripBytesCount = $0117;
  PropertyTagMinSampleValue = $0118;
  PropertyTagMaxSampleValue = $0119;
  PropertyTagXResolution = $011A;
  PropertyTagYResolution = $011B;
  PropertyTagPlanarConfig = $011C;
  PropertyTagPageName = $011D;
  PropertyTagXPosition = $011E;
  PropertyTagYPosition = $011F;
  PropertyTagFreeOffset = $0120;
  PropertyTagFreeByteCounts = $0121;
  PropertyTagGrayResponseUnit = $0122;
  PropertyTagGrayResponseCurve = $0123;
  PropertyTagT4Option = $0124;
  PropertyTagT6Option = $0125;
  PropertyTagResolutionUnit = $0128;
  PropertyTagPageNumber = $0129;
  PropertyTagTransferFuncition = $012D;
  PropertyTagSoftwareUsed = $0131;
  PropertyTagDateTime = $0132;
  PropertyTagArtist = $013B;
  PropertyTagHostComputer = $013C;
  PropertyTagPredictor = $013D;
  PropertyTagWhitePoint = $013E;
  PropertyTagPrimaryChromaticities = $013F;
  PropertyTagColorMap = $0140;
  PropertyTagHalftoneHints = $0141;
  PropertyTagTileWidth = $0142;
  PropertyTagTileLength = $0143;
  PropertyTagTileOffset = $0144;
  PropertyTagTileByteCounts = $0145;
  PropertyTagInkSet = $014C;
  PropertyTagInkNames = $014D;
  PropertyTagNumberOfInks = $014E;
  PropertyTagDotRange = $0150;
  PropertyTagTargetPrinter = $0151;
  PropertyTagExtraSamples = $0152;
  PropertyTagSampleFormat = $0153;
  PropertyTagSMinSampleValue = $0154;
  PropertyTagSMaxSampleValue = $0155;
  PropertyTagTransferRange = $0156;
  PropertyTagJPEGProc = $0200;
  PropertyTagJPEGInterFormat = $0201;
  PropertyTagJPEGInterLength = $0202;
  PropertyTagJPEGRestartInterval = $0203;
  PropertyTagJPEGLosslessPredictors = $0205;
  PropertyTagJPEGPointTransforms = $0206;
  PropertyTagJPEGQTables = $0207;
  PropertyTagJPEGDCTables = $0208;
  PropertyTagJPEGACTables = $0209;
  PropertyTagYCbCrCoefficients = $0211;
  PropertyTagYCbCrSubsampling = $0212;
  PropertyTagYCbCrPositioning = $0213;
  PropertyTagREFBlackWhite = $0214;
  PropertyTagICCProfile = $8773;
  PropertyTagGamma = $0301;
  PropertyTagICCProfileDescriptor = $0302;
  PropertyTagSRGBRenderingIntent = $0303;
  PropertyTagImageTitle = $0320;
  PropertyTagCopyright = $8298;
  PropertyTagResolutionXUnit = $5001;
  PropertyTagResolutionYUnit = $5002;
  PropertyTagResolutionXLengthUnit = $5003;
  PropertyTagResolutionYLengthUnit = $5004;
  PropertyTagPrintFlags = $5005;
  PropertyTagPrintFlagsVersion = $5006;
  PropertyTagPrintFlagsCrop = $5007;
  PropertyTagPrintFlagsBleedWidth = $5008;
  PropertyTagPrintFlagsBleedWidthScale = $5009;
  PropertyTagHalftoneLPI = $500A;
  PropertyTagHalftoneLPIUnit = $500B;
  PropertyTagHalftoneDegree = $500C;
  PropertyTagHalftoneShape = $500D;
  PropertyTagHalftoneMisc = $500E;
  PropertyTagHalftoneScreen = $500F;
  PropertyTagJPEGQuality = $5010;
  PropertyTagGridSize = $5011;
  PropertyTagThumbnailFormat = $5012;
  PropertyTagThumbnailWidth = $5013;
  PropertyTagThumbnailHeight = $5014;
  PropertyTagThumbnailColorDepth = $5015;
  PropertyTagThumbnailPlanes = $5016;
  PropertyTagThumbnailRawBytes = $5017;
  PropertyTagThumbnailSize = $5018;
  PropertyTagThumbnailCompressedSize = $5019;
  PropertyTagColorTransferFunction = $501A;
  PropertyTagThumbnailData = $501B;
  PropertyTagThumbnailImageWidth = $5020;
  PropertyTagThumbnailImageHeight = $5021;
  PropertyTagThumbnailBitsPerSample = $5022;
  PropertyTagThumbnailCompression = $5023;
  PropertyTagThumbnailPhotometricInterp = $5024;
  PropertyTagThumbnailImageDescription = $5025;
  PropertyTagThumbnailEquipMake = $5026;
  PropertyTagThumbnailEquipModel = $5027;
  PropertyTagThumbnailStripOffsets = $5028;
  PropertyTagThumbnailOrientation = $5029;
  PropertyTagThumbnailSamplesPerPixel = $502A;
  PropertyTagThumbnailRowsPerStrip = $502B;
  PropertyTagThumbnailStripBytesCount = $502C;
  PropertyTagThumbnailResolutionX = $502D;
  PropertyTagThumbnailResolutionY = $502E;
  PropertyTagThumbnailPlanarConfig = $502F;
  PropertyTagThumbnailResolutionUnit = $5030;
  PropertyTagThumbnailTransferFunction = $5031;
  PropertyTagThumbnailSoftwareUsed = $5032;
  PropertyTagThumbnailDateTime = $5033;
  PropertyTagThumbnailArtist = $5034;
  PropertyTagThumbnailWhitePoint = $5035;
  PropertyTagThumbnailPrimaryChromaticities = $5036;
  PropertyTagThumbnailYCbCrCoefficients = $5037;
  PropertyTagThumbnailYCbCrSubsampling = $5038;
  PropertyTagThumbnailYCbCrPositioning = $5039;
  PropertyTagThumbnailRefBlackWhite = $503A;
  PropertyTagThumbnailCopyRight = $503B;
  PropertyTagLuminanceTable = $5090;
  PropertyTagChrominanceTable = $5091;
  PropertyTagFrameDelay = $5100;
  PropertyTagLoopCount = $5101;
  PropertyTagGlobalPalette = $5102;
  PropertyTagIndexBackground = $5103;
  PropertyTagIndexTransparent = $5104;
  PropertyTagPixelUnit = $5110;
  PropertyTagPixelPerUnitX = $5111;
  PropertyTagPixelPerUnitY = $5112;
  PropertyTagPaletteHistogram = $5113;
  PropertyTagExifExposureTime = $829A;
  PropertyTagExifFNumber = $829D;
  PropertyTagExifExposureProg = $8822;
  PropertyTagExifSpectralSense = $8824;
  PropertyTagExifISOSpeed = $8827;
  PropertyTagExifOECF = $8828;
  PropertyTagExifVer = $9000;
  PropertyTagExifDTOrig = $9003;
  PropertyTagExifDTDigitized = $9004;
  PropertyTagExifCompConfig = $9101;
  PropertyTagExifCompBPP = $9102;
  PropertyTagExifShutterSpeed = $9201;
  PropertyTagExifAperture = $9202;
  PropertyTagExifBrightness = $9203;
  PropertyTagExifExposureBias = $9204;
  PropertyTagExifMaxAperture = $9205;
  PropertyTagExifSubjectDist = $9206;
  PropertyTagExifMeteringMode = $9207;
  PropertyTagExifLightSource = $9208;
  PropertyTagExifFlash = $9209;
  PropertyTagExifFocalLength = $920A;
  PropertyTagExifSubjectArea = $9214;
  PropertyTagExifMakerNote = $927C;
  PropertyTagExifUserComment = $9286;
  PropertyTagExifDTSubsec = $9290;
  PropertyTagExifDTOrigSS = $9291;
  PropertyTagExifDTDigSS = $9292;
  PropertyTagExifFPXVer = $A000;
  PropertyTagExifColorSpace = $A001;
  PropertyTagExifPixXDim = $A002;
  PropertyTagExifPixYDim = $A003;
  PropertyTagExifRelatedWav = $A004;
  PropertyTagExifInterop = $A005;
  PropertyTagExifFlashEnergy = $A20B;
  PropertyTagExifSpatialFR = $A20C;
  PropertyTagExifFocalXRes = $A20E;
  PropertyTagExifFocalYRes = $A20F;
  PropertyTagExifFocalResUnit = $A210;
  PropertyTagExifSubjectLoc = $A214;
  PropertyTagExifExposureIndex = $A215;
  PropertyTagExifSensingMethod = $A217;
  PropertyTagExifFileSource = $A300;
  PropertyTagExifSceneType = $A301;
  PropertyTagExifCfaPattern = $A302;
  PropertyTagExifCustomRendered = $A401;
  PropertyTagExifExposureMode = $A402;
  PropertyTagExifWhiteBalance = $A403;
  PropertyTagExifDigitalZoomRatio = $A404;
  PropertyTagExifFocalLengthIn35mmFilm = $A405;
  PropertyTagExifSceneCaptureType = $A406;
  PropertyTagExifGainControl = $A407;
  PropertyTagExifContrast = $A408;
  PropertyTagExifSaturation = $A409;
  PropertyTagExifSharpness = $A40A;
  PropertyTagExifDeviceSettingDesc = $A40B;
  PropertyTagExifSubjectDistanceRange = $A40C;
  PropertyTagExifUniqueImageID = $A420;
  PropertyTagGpsVer = $0000;
  PropertyTagGpsLatitudeRef = $0001;
  PropertyTagGpsLatitude = $0002;
  PropertyTagGpsLongitudeRef = $0003;
  PropertyTagGpsLongitude = $0004;
  PropertyTagGpsAltitudeRef = $0005;
  PropertyTagGpsAltitude = $0006;
  PropertyTagGpsGpsTime = $0007;
  PropertyTagGpsGpsSatellites = $0008;
  PropertyTagGpsGpsStatus = $0009;
  PropertyTagGpsGpsMeasureMode = $00A;
  PropertyTagGpsGpsDop = $000B;
  PropertyTagGpsSpeedRef = $000C;
  PropertyTagGpsSpeed = $000D;
  PropertyTagGpsTrackRef = $000E;
  PropertyTagGpsTrack = $000F;
  PropertyTagGpsImgDirRef = $0010;
  PropertyTagGpsImgDir = $0011;
  PropertyTagGpsMapDatum = $0012;
  PropertyTagGpsDestLatRef = $0013;
  PropertyTagGpsDestLat = $0014;
  PropertyTagGpsDestLongRef = $0015;
  PropertyTagGpsDestLong = $0016;
  PropertyTagGpsDestBearRef = $0017;
  PropertyTagGpsDestBear = $0018;
  PropertyTagGpsDestDistRef = $0019;
  PropertyTagGpsDestDist = $001A;
  PropertyTagGpsProcessingMethod = $001B;
  PropertyTagGpsAreaInformation = $001C;
  PropertyTagGpsDate = $001D;
  PropertyTagGpsDifferential = $001E;

  ImageFormatUndefined: TGUID = '{B96B3CA9-0728-11D3-9D7B-0000F81EF32E}';
  ImageFormatMemoryBMP: TGUID = '{B96B3CAA-0728-11D3-9D7B-0000F81EF32E}';
  ImageFormatBMP: TGUID = '{B96B3CAB-0728-11D3-9D7B-0000F81EF32E}';
  ImageFormatEMF: TGUID = '{B96B3CAC-0728-11D3-9D7B-0000F81EF32E}';
  ImageFormatWMF: TGUID = '{B96B3CAD-0728-11D3-9D7B-0000F81EF32E}';
  ImageFormatJPEG: TGUID = '{B96B3CAE-0728-11D3-9D7B-0000F81EF32E}';
  ImageFormatPNG: TGUID = '{B96B3CAF-0728-11D3-9D7B-0000F81EF32E}';
  ImageFormatGIF: TGUID = '{B96B3CB0-0728-11D3-9D7B-0000F81EF32E}';
  ImageFormatTIFF: TGUID = '{B96B3CB1-0728-11D3-9D7B-0000F81EF32E}';
  ImageFormatEXIF: TGUID = '{B96B3CB2-0728-11D3-9D7B-0000F81EF32E}';
  ImageFormatIcon: TGUID = '{B96B3CB5-0728-11D3-9D7B-0000F81EF32E}';
  FrameDimensionTime: TGUID = '{6AEDBD6D-3FB5-418A-83A6-7F45229DC872}';
  FrameDimensionResolution: TGUID = '{84236F7B-3BD3-428F-8DAB-4EA1439CA315}';
  FrameDimensionPage: TGUID = '{7462DC86-6180-4C7E-8E3F-EE7333A7A483}';
  FormatIDImageInformation: TGUID = '{E5836CBE-5EEF-4F1D-ACDE-AE4C43B608CE}';
  FormatIDJpegAppHeaders: TGUID = '{1C4AFDCD-6177-43CF-ABC7-5F51AF39EE85}';
  EncoderCompression: TGUID = '{E09D739D-CCD4-44EE-8EBA-3FBF8BE4FC58}';
  EncoderColorDepth: TGUID = '{66087055-AD66-4C7C-9A18-38A2310B8337}';
  EncoderScanMethod: TGUID = '{3A4E2661-3109-4E56-8536-42C156E7DCFA}';
  EncoderVersion: TGUID = '{24D18C76-814A-41A4-BF53-1C219CCCF797}';
  EncoderRenderMethod: TGUID = '{6D42C53A-229A-4825-8BB7-5C99E2B9A8B8}';
  EncoderQuality: TGUID = '{1D5BE4B5-FA4A-452D-9CDD-5DB35105E7EB}';
  EncoderTransformation: TGUID = '{8D0EB2D1-A58E-4EA8-AA14-108074B7B6F9}';
  EncoderLuminanceTable: TGUID = '{EDB33BCE-0266-4A77-B904-27216099E717}';
  EncoderChrominanceTable: TGUID = '{F2E455DC-09B3-4316-8260-676ADA32481C}';
  EncoderSaveFlag: TGUID = '{292266FC-AC40-47BF-8CFC-A85B89A655DE}';
  CodecIImageBytes: TGUID = '{025D1823-6C7D-447B-BBDB-A3CBC3DFA2FC}';

{ ---- text ---- }

type
  PCharacterRange = ^CharacterRange;
  CharacterRange = packed record
    First: Integer;
    Length: Integer;
  end;
  TCharacterRange = CharacterRange;

{ ---- paths ---- }

type
  { the points of a path and what each of them is (PathPointType…) }
  TPathData = class
  public
    Count: Integer;
    Points: PGPPointF;
    Types: PByte;
    constructor Create;
    { frees Points and Types, which TGPGraphicsPath.GetPathData allocated with GetMem }
    destructor Destroy; override;
  end;

{ ---- metafiles ---- }

type
  ENHMETAHEADER3 = record
    iType: DWORD;
    nSize: DWORD;
    rclBounds: TRect;
    rclFrame: TRect;
    dSignature: DWORD;
    nVersion: DWORD;
    nBytes: DWORD;
    nRecords: DWORD;
    nHandles: Word;
    sReserved: Word;
    nDescription: DWORD;
    offDescription: DWORD;
    nPalEntries: DWORD;
    szlDevice: TSize;
    szlMillimeters: TSize;
  end;
  TENHMETAHEADER3 = ENHMETAHEADER3;
  PENHMETAHEADER3 = ^TENHMETAHEADER3;

  PWMFRect16 = packed record
    Left, Top, Right, Bottom: SmallInt;
  end;
  TPWMFRect16 = PWMFRect16;

  PWmfPlaceableFileHeader = ^WmfPlaceableFileHeader;
  WmfPlaceableFileHeader = packed record
    { $9AC6CDD7 }
    Key: DWORD;
    Hmf: SmallInt;
    BoundingBox: TPWMFRect16;
    Inch: SmallInt;
    Reserved: DWORD;
    Checksum: SmallInt;
  end;
  TWmfPlaceableFileHeader = WmfPlaceableFileHeader;

  { which of the two: GetType }
  TMetafileOriginalHeader = record
    case Integer of
      0: (WmfHeader: TMetaHeader);
      1: (EmfHeader: TENHMETAHEADER3);
  end;

  { the fields are what GDI+ fills, one after the other and in its order: from @Type_ on }
  TMetafileHeader = class
  public
    Type_: TMetafileType;
    Size: UINT;
    Version: UINT;
    EmfPlusFlags: UINT;
    DpiX: Single;
    DpiY: Single;
    X: Integer;
    Y: Integer;
    Width: Integer;
    Height: Integer;
    Header: TMetafileOriginalHeader;
    EmfPlusHeaderSize: Integer;
    LogicalDpiX: Integer;
    LogicalDpiY: Integer;
    function GetType: TMetafileType;
    function GetMetafileSize: UINT;
    function GetVersion: UINT;
    function GetEmfPlusFlags: UINT;
    function GetDpiX: Single;
    function GetDpiY: Single;
    procedure GetBounds(out ARect: TGPRect);
    function IsWmf: BOOL;
    function IsWmfPlaceable: BOOL;
    function IsEmf: BOOL;
    function IsEmfOrEmfPlus: BOOL;
    function IsEmfPlus: BOOL;
    function IsEmfPlusDual: BOOL;
    function IsEmfPlusOnly: BOOL;
    function IsDisplay: BOOL;
    { nil: the metafile is of the other kind }
    function GetWmfHeader: PMetaHeader;
    function GetEmfHeader: PENHMETAHEADER3;
  end;

function ObjectTypeIsValid(AType: ObjectType): Boolean;
function GDIP_WMF_RECORD_TO_EMFPLUS(ARecord: Integer): Integer;
function GDIP_EMFPLUS_RECORD_TO_WMF(ARecord: Integer): Integer;
function GDIP_IS_WMF_RECORDTYPE(ARecord: Integer): Boolean;

{ ---- what GDI+ calls back ---- }

type
  { True: stop }
  ImageAbort = function(AData: Pointer): BOOL; stdcall;
  DrawImageAbort = ImageAbort;
  GetThumbnailImageAbort = ImageAbort;
  { False: stop }
  EnumerateMetafileProc = function(ARecordType: EmfPlusRecordType; AFlags, ADataSize: UINT; AData: PByte;
    ACallbackData: Pointer): BOOL; stdcall;
  DebugEventProc = procedure(ALevel: DebugEventLevel; AMessage: PAnsiChar); stdcall;

{ ---- start and end ---- }

type
  NotificationHookProc = function(out AToken: ULONG_PTR): GpStatus; stdcall;
  NotificationUnhookProc = procedure(AToken: ULONG_PTR); stdcall;

  PGdiplusStartupInput = ^GdiplusStartupInput;
  GdiplusStartupInput = record
    { 1 }
    GdiplusVersion: UINT32;
    DebugEventCallback: DebugEventProc;
    { True: the program calls the two functions of GdiplusStartupOutput itself }
    SuppressBackgroundThread: BOOL;
    SuppressExternalCodecs: BOOL;
  end;
  TGdiplusStartupInput = GdiplusStartupInput;

  PGdiplusStartupOutput = ^GdiplusStartupOutput;
  GdiplusStartupOutput = record
    NotificationHook: NotificationHookProc;
    NotificationUnhook: NotificationUnhookProc;
  end;
  TGdiplusStartupOutput = GdiplusStartupOutput;

function GdiplusStartup(out AToken: ULONG_PTR; AInput: PGdiplusStartupInput; AOutput: PGdiplusStartupOutput): GpStatus; stdcall; external WINGDIPDLL;
procedure GdiplusShutdown(AToken: ULONG_PTR); stdcall; external WINGDIPDLL;

function GdipAlloc(ASize: SIZE_T): Pointer; stdcall; external WINGDIPDLL;
procedure GdipFree(AMemory: Pointer); stdcall; external WINGDIPDLL;

{ ---- the functions ---- }

function GdipCreatePath(ABrushMode: TFillMode; var APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreatePath2(AArg0: PGPPointF; AArg1: PByte; AArg2: Integer; AArg3: TFillMode; var APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreatePath2I(AArg0: PGPPoint; AArg1: PByte; AArg2: Integer; AArg3: TFillMode; var APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipClonePath(APath: GpPath; var AClonePath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeletePath(APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipResetPath(APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPointCount(APath: GpPath; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathTypes(APath: GpPath; ATypes: PByte; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathPoints(AArg0: GpPath; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathPointsI(AArg0: GpPath; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathFillMode(APath: GpPath; var AFillmode: TFillMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathFillMode(APath: GpPath; AFillmode: TFillMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathData(APath: GpPath; APathData: Pointer): GpStatus; overload; stdcall; external WINGDIPDLL;
function GdipGetPathData(APath: GpPath; APathData: TPathData): GpStatus; overload;
function GdipStartPathFigure(APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipClosePathFigure(APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipClosePathFigures(APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathMarker(APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipClearPathMarkers(APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipReversePath(APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathLastPoint(APath: GpPath; ALastPoint: PGPPointF): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathLine(APath: GpPath; AX1: Single; AY1: Single; AX2: Single; AY2: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathLine2(APath: GpPath; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathArc(APath: GpPath; AX: Single; AY: Single; AWidth: Single; AHeight: Single; AStartAngle: Single; ASweepAngle: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathBezier(APath: GpPath; AX1: Single; AY1: Single; AX2: Single; AY2: Single; AX3: Single; AY3: Single; AX4: Single; AY4: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathBeziers(APath: GpPath; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathCurve(APath: GpPath; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathCurve2(APath: GpPath; APoints: PGPPointF; ACount: Integer; ATension: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathCurve3(APath: GpPath; APoints: PGPPointF; ACount: Integer; AOffset: Integer; ANumberOfSegments: Integer; ATension: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathClosedCurve(APath: GpPath; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathClosedCurve2(APath: GpPath; APoints: PGPPointF; ACount: Integer; ATension: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathRectangle(APath: GpPath; AX: Single; AY: Single; AWidth: Single; AHeight: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathRectangles(APath: GpPath; ARects: PGPRectF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathEllipse(APath: GpPath; AX: Single; AY: Single; AWidth: Single; AHeight: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathPie(APath: GpPath; AX: Single; AY: Single; AWidth: Single; AHeight: Single; AStartAngle: Single; ASweepAngle: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathPolygon(APath: GpPath; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathPath(APath: GpPath; AAddingPath: GpPath; AConnect: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathString(APath: GpPath; AString: PWideChar; ALength: Integer; AFamily: GpFontFamily; AStyle: Integer; AEmSize: Single; ALayoutRect: PGPRectF; AFormat: GpStringFormat): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathStringI(APath: GpPath; AString: PWideChar; ALength: Integer; AFamily: GpFontFamily; AStyle: Integer; AEmSize: Single; ALayoutRect: PGPRect; AFormat: GpStringFormat): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathLineI(APath: GpPath; AX1: Integer; AY1: Integer; AX2: Integer; AY2: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathLine2I(APath: GpPath; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathArcI(APath: GpPath; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AStartAngle: Single; ASweepAngle: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathBezierI(APath: GpPath; AX1: Integer; AY1: Integer; AX2: Integer; AY2: Integer; AX3: Integer; AY3: Integer; AX4: Integer; AY4: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathBeziersI(APath: GpPath; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathCurveI(APath: GpPath; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathCurve2I(APath: GpPath; APoints: PGPPoint; ACount: Integer; ATension: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathCurve3I(APath: GpPath; APoints: PGPPoint; ACount: Integer; AOffset: Integer; ANumberOfSegments: Integer; ATension: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathClosedCurveI(APath: GpPath; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathClosedCurve2I(APath: GpPath; APoints: PGPPoint; ACount: Integer; ATension: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathRectangleI(APath: GpPath; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathRectanglesI(APath: GpPath; ARects: PGPRect; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathEllipseI(APath: GpPath; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathPieI(APath: GpPath; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AStartAngle: Single; ASweepAngle: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipAddPathPolygonI(APath: GpPath; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipFlattenPath(APath: GpPath; AMatrix: GpMatrix; AFlatness: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipWindingModeOutline(APath: GpPath; AMatrix: GpMatrix; AFlatness: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipWidenPath(ANativePath: GpPath; APen: GpPen; AMatrix: GpMatrix; AFlatness: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipWarpPath(APath: GpPath; AMatrix: GpMatrix; APoints: PGPPointF; ACount: Integer; ASrcx: Single; ASrcy: Single; ASrcwidth: Single; ASrcheight: Single; AWarpMode: TWarpMode; AFlatness: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipTransformPath(APath: GpPath; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathWorldBounds(APath: GpPath; ABounds: PGPRectF; AMatrix: GpMatrix; APen: GpPen): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathWorldBoundsI(APath: GpPath; ABounds: PGPRect; AMatrix: GpMatrix; APen: GpPen): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsVisiblePathPoint(APath: GpPath; AX: Single; AY: Single; AGraphics: GpGraphics; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsVisiblePathPointI(APath: GpPath; AX: Integer; AY: Integer; AGraphics: GpGraphics; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsOutlineVisiblePathPoint(APath: GpPath; AX: Single; AY: Single; APen: GpPen; AGraphics: GpGraphics; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsOutlineVisiblePathPointI(APath: GpPath; AX: Integer; AY: Integer; APen: GpPen; AGraphics: GpGraphics; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreatePathIter(var AIterator: GpPathIterator; APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeletePathIter(AIterator: GpPathIterator): GpStatus; stdcall; external WINGDIPDLL;
function GdipPathIterNextSubpath(AIterator: GpPathIterator; var AResultCount: Integer; var AStartIndex: Integer; var AEndIndex: Integer; var AIsClosed: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipPathIterNextSubpathPath(AIterator: GpPathIterator; var AResultCount: Integer; APath: GpPath; var AIsClosed: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipPathIterNextPathType(AIterator: GpPathIterator; var AResultCount: Integer; APathType: PByte; var AStartIndex: Integer; var AEndIndex: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipPathIterNextMarker(AIterator: GpPathIterator; var AResultCount: Integer; var AStartIndex: Integer; var AEndIndex: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipPathIterNextMarkerPath(AIterator: GpPathIterator; var AResultCount: Integer; APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipPathIterGetCount(AIterator: GpPathIterator; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipPathIterGetSubpathCount(AIterator: GpPathIterator; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipPathIterIsValid(AIterator: GpPathIterator; var AValid: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipPathIterHasCurve(AIterator: GpPathIterator; var AHasCurve: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipPathIterRewind(AIterator: GpPathIterator): GpStatus; stdcall; external WINGDIPDLL;
function GdipPathIterEnumerate(AIterator: GpPathIterator; var AResultCount: Integer; APoints: PGPPointF; ATypes: PByte; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipPathIterCopyData(AIterator: GpPathIterator; var AResultCount: Integer; APoints: PGPPointF; ATypes: PByte; AStartIndex: Integer; AEndIndex: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateMatrix(var AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateMatrix2(AM11: Single; AM12: Single; AM21: Single; AM22: Single; ADx: Single; ADy: Single; var AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateMatrix3(ARect: PGPRectF; ADstplg: PGPPointF; var AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateMatrix3I(ARect: PGPRect; ADstplg: PGPPoint; var AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipCloneMatrix(AMatrix: GpMatrix; var ACloneMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeleteMatrix(AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetMatrixElements(AMatrix: GpMatrix; AM11: Single; AM12: Single; AM21: Single; AM22: Single; ADx: Single; ADy: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipMultiplyMatrix(AMatrix: GpMatrix; AMatrix2: GpMatrix; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipTranslateMatrix(AMatrix: GpMatrix; AOffsetX: Single; AOffsetY: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipScaleMatrix(AMatrix: GpMatrix; AScaleX: Single; AScaleY: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipRotateMatrix(AMatrix: GpMatrix; AAngle: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipShearMatrix(AMatrix: GpMatrix; AShearX: Single; AShearY: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipInvertMatrix(AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipTransformMatrixPoints(AMatrix: GpMatrix; APts: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipTransformMatrixPointsI(AMatrix: GpMatrix; APts: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipVectorTransformMatrixPoints(AMatrix: GpMatrix; APts: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipVectorTransformMatrixPointsI(AMatrix: GpMatrix; APts: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetMatrixElements(AMatrix: GpMatrix; AMatrixOut: PSingle): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsMatrixInvertible(AMatrix: GpMatrix; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsMatrixIdentity(AMatrix: GpMatrix; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsMatrixEqual(AMatrix: GpMatrix; AMatrix2: GpMatrix; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateRegion(var ARegion: GpRegion): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateRegionRect(ARect: PGPRectF; var ARegion: GpRegion): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateRegionRectI(ARect: PGPRect; var ARegion: GpRegion): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateRegionPath(APath: GpPath; var ARegion: GpRegion): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateRegionRgnData(ARegionData: PByte; ASize: Integer; var ARegion: GpRegion): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateRegionHrgn(AHRgn: HRGN; var ARegion: GpRegion): GpStatus; stdcall; external WINGDIPDLL;
function GdipCloneRegion(ARegion: GpRegion; var ACloneRegion: GpRegion): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeleteRegion(ARegion: GpRegion): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetInfinite(ARegion: GpRegion): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetEmpty(ARegion: GpRegion): GpStatus; stdcall; external WINGDIPDLL;
function GdipCombineRegionRect(ARegion: GpRegion; ARect: PGPRectF; ACombineMode: TCombineMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipCombineRegionRectI(ARegion: GpRegion; ARect: PGPRect; ACombineMode: TCombineMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipCombineRegionPath(ARegion: GpRegion; APath: GpPath; ACombineMode: TCombineMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipCombineRegionRegion(ARegion: GpRegion; ARegion2: GpRegion; ACombineMode: TCombineMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipTranslateRegion(ARegion: GpRegion; ADx: Single; ADy: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipTranslateRegionI(ARegion: GpRegion; ADx: Integer; ADy: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipTransformRegion(ARegion: GpRegion; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetRegionBounds(ARegion: GpRegion; AGraphics: GpGraphics; ARect: PGPRectF): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetRegionBoundsI(ARegion: GpRegion; AGraphics: GpGraphics; ARect: PGPRect): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetRegionHRgn(ARegion: GpRegion; AGraphics: GpGraphics; var AHRgn: HRGN): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsEmptyRegion(ARegion: GpRegion; AGraphics: GpGraphics; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsInfiniteRegion(ARegion: GpRegion; AGraphics: GpGraphics; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsEqualRegion(ARegion: GpRegion; ARegion2: GpRegion; AGraphics: GpGraphics; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetRegionDataSize(ARegion: GpRegion; var ABufferSize: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetRegionData(ARegion: GpRegion; ABuffer: PByte; ABufferSize: UINT; ASizeFilled: PUINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsVisibleRegionPoint(ARegion: GpRegion; AX: Single; AY: Single; AGraphics: GpGraphics; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsVisibleRegionPointI(ARegion: GpRegion; AX: Integer; AY: Integer; AGraphics: GpGraphics; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsVisibleRegionRect(ARegion: GpRegion; AX: Single; AY: Single; AWidth: Single; AHeight: Single; AGraphics: GpGraphics; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsVisibleRegionRectI(ARegion: GpRegion; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AGraphics: GpGraphics; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetRegionScansCount(ARegion: GpRegion; var ACount: UINT; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetRegionScans(ARegion: GpRegion; ARects: PGPRectF; var ACount: Integer; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetRegionScansI(ARegion: GpRegion; ARects: PGPRect; var ACount: Integer; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipCloneBrush(ABrush: GpBrush; var ACloneBrush: GpBrush): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeleteBrush(ABrush: GpBrush): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetBrushType(ABrush: GpBrush; var AType: TBrushType): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateHatchBrush(AHatchstyle: Integer; AForecol: ARGB; ABackcol: ARGB; var ABrush: GpHatch): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetHatchStyle(ABrush: GpHatch; var AHatchstyle: THatchStyle): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetHatchForegroundColor(ABrush: GpHatch; var AForecol: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetHatchBackgroundColor(ABrush: GpHatch; var ABackcol: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateTexture(AImage: GpImage; AWrapmode: TWrapMode; var ATexture: GpTexture): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateTexture2(AImage: GpImage; AWrapmode: TWrapMode; AX: Single; AY: Single; AWidth: Single; AHeight: Single; var ATexture: GpTexture): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateTextureIA(AImage: GpImage; AImageAttributes: GpImageAttributes; AX: Single; AY: Single; AWidth: Single; AHeight: Single; var ATexture: GpTexture): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateTexture2I(AImage: GpImage; AWrapmode: TWrapMode; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; var ATexture: GpTexture): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateTextureIAI(AImage: GpImage; AImageAttributes: GpImageAttributes; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; var ATexture: GpTexture): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetTextureTransform(ABrush: GpTexture; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetTextureTransform(ABrush: GpTexture; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipResetTextureTransform(ABrush: GpTexture): GpStatus; stdcall; external WINGDIPDLL;
function GdipMultiplyTextureTransform(ABrush: GpTexture; AMatrix: GpMatrix; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipTranslateTextureTransform(ABrush: GpTexture; ADx: Single; ADy: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipScaleTextureTransform(ABrush: GpTexture; ASx: Single; ASy: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipRotateTextureTransform(ABrush: GpTexture; AAngle: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetTextureWrapMode(ABrush: GpTexture; AWrapmode: TWrapMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetTextureWrapMode(ABrush: GpTexture; var AWrapmode: TWrapMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetTextureImage(ABrush: GpTexture; var AImage: GpImage): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateSolidFill(AColor: ARGB; var ABrush: GpSolidFill): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetSolidFillColor(ABrush: GpSolidFill; AColor: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetSolidFillColor(ABrush: GpSolidFill; var AColor: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateLineBrush(APoint1: PGPPointF; APoint2: PGPPointF; AColor1: ARGB; AColor2: ARGB; AWrapMode: TWrapMode; var ALineGradient: GpLineGradient): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateLineBrushI(APoint1: PGPPoint; APoint2: PGPPoint; AColor1: ARGB; AColor2: ARGB; AWrapMode: TWrapMode; var ALineGradient: GpLineGradient): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateLineBrushFromRect(ARect: PGPRectF; AColor1: ARGB; AColor2: ARGB; AMode: TLinearGradientMode; AWrapMode: TWrapMode; var ALineGradient: GpLineGradient): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateLineBrushFromRectI(ARect: PGPRect; AColor1: ARGB; AColor2: ARGB; AMode: TLinearGradientMode; AWrapMode: TWrapMode; var ALineGradient: GpLineGradient): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateLineBrushFromRectWithAngle(ARect: PGPRectF; AColor1: ARGB; AColor2: ARGB; AAngle: Single; AIsAngleScalable: BOOL; AWrapMode: TWrapMode; var ALineGradient: GpLineGradient): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateLineBrushFromRectWithAngleI(ARect: PGPRect; AColor1: ARGB; AColor2: ARGB; AAngle: Single; AIsAngleScalable: BOOL; AWrapMode: TWrapMode; var ALineGradient: GpLineGradient): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetLineColors(ABrush: GpLineGradient; AColor1: ARGB; AColor2: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLineColors(ABrush: GpLineGradient; AColors: PARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLineRect(ABrush: GpLineGradient; ARect: PGPRectF): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLineRectI(ABrush: GpLineGradient; ARect: PGPRect): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetLineGammaCorrection(ABrush: GpLineGradient; AUseGammaCorrection: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLineGammaCorrection(ABrush: GpLineGradient; var AUseGammaCorrection: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLineBlendCount(ABrush: GpLineGradient; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLineBlend(ABrush: GpLineGradient; ABlend: PSingle; APositions: PSingle; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetLineBlend(ABrush: GpLineGradient; ABlend: PSingle; APositions: PSingle; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLinePresetBlendCount(ABrush: GpLineGradient; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLinePresetBlend(ABrush: GpLineGradient; ABlend: PARGB; APositions: PSingle; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetLinePresetBlend(ABrush: GpLineGradient; ABlend: PARGB; APositions: PSingle; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetLineSigmaBlend(ABrush: GpLineGradient; AFocus: Single; AScale: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetLineLinearBlend(ABrush: GpLineGradient; AFocus: Single; AScale: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetLineWrapMode(ABrush: GpLineGradient; AWrapmode: TWrapMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLineWrapMode(ABrush: GpLineGradient; var AWrapmode: TWrapMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLineTransform(ABrush: GpLineGradient; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetLineTransform(ABrush: GpLineGradient; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipResetLineTransform(ABrush: GpLineGradient): GpStatus; stdcall; external WINGDIPDLL;
function GdipMultiplyLineTransform(ABrush: GpLineGradient; AMatrix: GpMatrix; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipTranslateLineTransform(ABrush: GpLineGradient; ADx: Single; ADy: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipScaleLineTransform(ABrush: GpLineGradient; ASx: Single; ASy: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipRotateLineTransform(ABrush: GpLineGradient; AAngle: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreatePathGradient(APoints: PGPPointF; ACount: Integer; AWrapMode: TWrapMode; var APolyGradient: GpPathGradient): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreatePathGradientI(APoints: PGPPoint; ACount: Integer; AWrapMode: TWrapMode; var APolyGradient: GpPathGradient): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreatePathGradientFromPath(APath: GpPath; var APolyGradient: GpPathGradient): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientCenterColor(ABrush: GpPathGradient; var AColors: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientCenterColor(ABrush: GpPathGradient; AColors: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientSurroundColorsWithCount(ABrush: GpPathGradient; AColor: PARGB; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientSurroundColorsWithCount(ABrush: GpPathGradient; AColor: PARGB; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientPath(ABrush: GpPathGradient; APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientPath(ABrush: GpPathGradient; APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientCenterPoint(ABrush: GpPathGradient; APoints: PGPPointF): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientCenterPointI(ABrush: GpPathGradient; APoints: PGPPoint): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientCenterPoint(ABrush: GpPathGradient; APoints: PGPPointF): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientCenterPointI(ABrush: GpPathGradient; APoints: PGPPoint): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientRect(ABrush: GpPathGradient; ARect: PGPRectF): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientRectI(ABrush: GpPathGradient; ARect: PGPRect): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientPointCount(ABrush: GpPathGradient; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientSurroundColorCount(ABrush: GpPathGradient; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientGammaCorrection(ABrush: GpPathGradient; AUseGammaCorrection: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientGammaCorrection(ABrush: GpPathGradient; var AUseGammaCorrection: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientBlendCount(ABrush: GpPathGradient; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientBlend(ABrush: GpPathGradient; ABlend: PSingle; APositions: PSingle; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientBlend(ABrush: GpPathGradient; ABlend: PSingle; APositions: PSingle; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientPresetBlendCount(ABrush: GpPathGradient; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientPresetBlend(ABrush: GpPathGradient; ABlend: PARGB; APositions: PSingle; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientPresetBlend(ABrush: GpPathGradient; ABlend: PARGB; APositions: PSingle; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientSigmaBlend(ABrush: GpPathGradient; AFocus: Single; AScale: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientLinearBlend(ABrush: GpPathGradient; AFocus: Single; AScale: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientWrapMode(ABrush: GpPathGradient; var AWrapmode: TWrapMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientWrapMode(ABrush: GpPathGradient; AWrapmode: TWrapMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientTransform(ABrush: GpPathGradient; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientTransform(ABrush: GpPathGradient; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipResetPathGradientTransform(ABrush: GpPathGradient): GpStatus; stdcall; external WINGDIPDLL;
function GdipMultiplyPathGradientTransform(ABrush: GpPathGradient; AMatrix: GpMatrix; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipTranslatePathGradientTransform(ABrush: GpPathGradient; ADx: Single; ADy: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipScalePathGradientTransform(ABrush: GpPathGradient; ASx: Single; ASy: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipRotatePathGradientTransform(ABrush: GpPathGradient; AAngle: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPathGradientFocusScales(ABrush: GpPathGradient; var AXScale: Single; var AYScale: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPathGradientFocusScales(ABrush: GpPathGradient; AXScale: Single; AYScale: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreatePen1(AColor: ARGB; AWidth: Single; AUnit: TUnit; var APen: GpPen): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreatePen2(ABrush: GpBrush; AWidth: Single; AUnit: TUnit; var APen: GpPen): GpStatus; stdcall; external WINGDIPDLL;
function GdipClonePen(APen: GpPen; var AClonepen: GpPen): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeletePen(APen: GpPen): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenWidth(APen: GpPen; AWidth: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenWidth(APen: GpPen; var AWidth: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenUnit(APen: GpPen; AUnit: TUnit): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenUnit(APen: GpPen; var AUnit: TUnit): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenLineCap197819(APen: GpPen; AStartCap: TLineCap; AEndCap: TLineCap; ADashCap: TDashCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenStartCap(APen: GpPen; AStartCap: TLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenEndCap(APen: GpPen; AEndCap: TLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenDashCap197819(APen: GpPen; ADashCap: TDashCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenStartCap(APen: GpPen; var AStartCap: TLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenEndCap(APen: GpPen; var AEndCap: TLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenDashCap197819(APen: GpPen; var ADashCap: TDashCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenLineJoin(APen: GpPen; ALineJoin: TLineJoin): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenLineJoin(APen: GpPen; var ALineJoin: TLineJoin): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenCustomStartCap(APen: GpPen; ACustomCap: GpCustomLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenCustomStartCap(APen: GpPen; var ACustomCap: GpCustomLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenCustomEndCap(APen: GpPen; ACustomCap: GpCustomLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenCustomEndCap(APen: GpPen; var ACustomCap: GpCustomLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenMiterLimit(APen: GpPen; AMiterLimit: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenMiterLimit(APen: GpPen; var AMiterLimit: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenMode(APen: GpPen; APenMode: TPenAlignment): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenMode(APen: GpPen; var APenMode: TPenAlignment): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenTransform(APen: GpPen; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenTransform(APen: GpPen; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipResetPenTransform(APen: GpPen): GpStatus; stdcall; external WINGDIPDLL;
function GdipMultiplyPenTransform(APen: GpPen; AMatrix: GpMatrix; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipTranslatePenTransform(APen: GpPen; ADx: Single; ADy: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipScalePenTransform(APen: GpPen; ASx: Single; ASy: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipRotatePenTransform(APen: GpPen; AAngle: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenColor(APen: GpPen; AArgb: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenColor(APen: GpPen; var AArgb: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenBrushFill(APen: GpPen; ABrush: GpBrush): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenBrushFill(APen: GpPen; var ABrush: GpBrush): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenFillType(APen: GpPen; var AType: TPenType): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenDashStyle(APen: GpPen; var ADashstyle: TDashStyle): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenDashStyle(APen: GpPen; ADashstyle: TDashStyle): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenDashOffset(APen: GpPen; var AOffset: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenDashOffset(APen: GpPen; AOffset: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenDashCount(APen: GpPen; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenDashArray(APen: GpPen; ADash: PSingle; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenDashArray(APen: GpPen; ADash: PSingle; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenCompoundCount(APen: GpPen; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPenCompoundArray(APen: GpPen; ADash: PSingle; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPenCompoundArray(APen: GpPen; ADash: PSingle; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateCustomLineCap(AFillPath: GpPath; AStrokePath: GpPath; ABaseCap: TLineCap; ABaseInset: Single; var ACustomCap: GpCustomLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeleteCustomLineCap(ACustomCap: GpCustomLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipCloneCustomLineCap(ACustomCap: GpCustomLineCap; var AClonedCap: GpCustomLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetCustomLineCapType(ACustomCap: GpCustomLineCap; var ACapType: TCustomLineCapType): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetCustomLineCapStrokeCaps(ACustomCap: GpCustomLineCap; AStartCap: TLineCap; AEndCap: TLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetCustomLineCapStrokeCaps(ACustomCap: GpCustomLineCap; var AStartCap: TLineCap; var AEndCap: TLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetCustomLineCapStrokeJoin(ACustomCap: GpCustomLineCap; ALineJoin: TLineJoin): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetCustomLineCapStrokeJoin(ACustomCap: GpCustomLineCap; var ALineJoin: TLineJoin): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetCustomLineCapBaseCap(ACustomCap: GpCustomLineCap; ABaseCap: TLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetCustomLineCapBaseCap(ACustomCap: GpCustomLineCap; var ABaseCap: TLineCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetCustomLineCapBaseInset(ACustomCap: GpCustomLineCap; AInset: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetCustomLineCapBaseInset(ACustomCap: GpCustomLineCap; var AInset: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetCustomLineCapWidthScale(ACustomCap: GpCustomLineCap; AWidthScale: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetCustomLineCapWidthScale(ACustomCap: GpCustomLineCap; var AWidthScale: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateAdjustableArrowCap(AHeight: Single; AWidth: Single; AIsFilled: BOOL; var ACap: GpAdjustableArrowCap): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetAdjustableArrowCapHeight(ACap: GpAdjustableArrowCap; AHeight: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetAdjustableArrowCapHeight(ACap: GpAdjustableArrowCap; var AHeight: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetAdjustableArrowCapWidth(ACap: GpAdjustableArrowCap; AWidth: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetAdjustableArrowCapWidth(ACap: GpAdjustableArrowCap; var AWidth: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetAdjustableArrowCapMiddleInset(ACap: GpAdjustableArrowCap; AMiddleInset: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetAdjustableArrowCapMiddleInset(ACap: GpAdjustableArrowCap; var AMiddleInset: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetAdjustableArrowCapFillState(ACap: GpAdjustableArrowCap; AFillState: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetAdjustableArrowCapFillState(ACap: GpAdjustableArrowCap; var AFillState: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipLoadImageFromStream(AStream: IStream; var AImage: GpImage): GpStatus; stdcall; external WINGDIPDLL;
function GdipLoadImageFromFile(AFilename: PWideChar; var AImage: GpImage): GpStatus; stdcall; external WINGDIPDLL;
function GdipLoadImageFromStreamICM(AStream: IStream; var AImage: GpImage): GpStatus; stdcall; external WINGDIPDLL;
function GdipLoadImageFromFileICM(AFilename: PWideChar; var AImage: GpImage): GpStatus; stdcall; external WINGDIPDLL;
function GdipCloneImage(AImage: GpImage; var ACloneImage: GpImage): GpStatus; stdcall; external WINGDIPDLL;
function GdipDisposeImage(AImage: GpImage): GpStatus; stdcall; external WINGDIPDLL;
function GdipSaveImageToFile(AImage: GpImage; AFilename: PWideChar; AClsidEncoder: PGUID; AEncoderParams: PEncoderParameters): GpStatus; stdcall; external WINGDIPDLL;
function GdipSaveImageToStream(AImage: GpImage; AStream: IStream; AClsidEncoder: PGUID; AEncoderParams: PEncoderParameters): GpStatus; stdcall; external WINGDIPDLL;
function GdipSaveAdd(AImage: GpImage; AEncoderParams: PEncoderParameters): GpStatus; stdcall; external WINGDIPDLL;
function GdipSaveAddImage(AImage: GpImage; ANewImage: GpImage; AEncoderParams: PEncoderParameters): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageGraphicsContext(AImage: GpImage; var AGraphics: GpGraphics): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageBounds(AImage: GpImage; ASrcRect: PGPRectF; var ASrcUnit: TUnit): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageDimension(AImage: GpImage; var AWidth: Single; var AHeight: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageType(AImage: GpImage; var AType: TImageType): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageWidth(AImage: GpImage; var AWidth: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageHeight(AImage: GpImage; var AHeight: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageHorizontalResolution(AImage: GpImage; var AResolution: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageVerticalResolution(AImage: GpImage; var AResolution: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageFlags(AImage: GpImage; var AFlags: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageRawFormat(AImage: GpImage; AFormat: PGUID): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImagePixelFormat(AImage: GpImage; var AFormat: TPixelFormat): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageThumbnail(AImage: GpImage; AThumbWidth: UINT; AThumbHeight: UINT; var AThumbImage: GpImage; ACallback: GetThumbnailImageAbort; ACallbackData: Pointer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetEncoderParameterListSize(AImage: GpImage; AClsidEncoder: PGUID; var ASize: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetEncoderParameterList(AImage: GpImage; AClsidEncoder: PGUID; ASize: UINT; ABuffer: PEncoderParameters): GpStatus; stdcall; external WINGDIPDLL;
function GdipImageGetFrameDimensionsCount(AImage: GpImage; var ACount: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipImageGetFrameDimensionsList(AImage: GpImage; ADimensionIDs: PGUID; ACount: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipImageGetFrameCount(AImage: GpImage; ADimensionID: PGUID; var ACount: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipImageSelectActiveFrame(AImage: GpImage; ADimensionID: PGUID; AFrameIndex: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipImageRotateFlip(AImage: GpImage; ARfType: TRotateFlipType): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImagePalette(AImage: GpImage; APalette: PColorPalette; ASize: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetImagePalette(AImage: GpImage; APalette: PColorPalette): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImagePaletteSize(AImage: GpImage; var ASize: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPropertyCount(AImage: GpImage; var ANumOfProperty: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPropertyIdList(AImage: GpImage; ANumOfProperty: UINT; AList: PPropID): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPropertyItemSize(AImage: GpImage; APropId: PROPID; var ASize: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPropertyItem(AImage: GpImage; APropId: PROPID; APropSize: UINT; ABuffer: PPropertyItem): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPropertySize(AImage: GpImage; var ATotalBufferSize: UINT; var ANumProperties: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetAllPropertyItems(AImage: GpImage; ATotalBufferSize: UINT; ANumProperties: UINT; AAllItems: PPropertyItem): GpStatus; stdcall; external WINGDIPDLL;
function GdipRemovePropertyItem(AImage: GpImage; APropId: PROPID): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPropertyItem(AImage: GpImage; AItem: PPropertyItem): GpStatus; stdcall; external WINGDIPDLL;
function GdipImageForceValidation(AImage: GpImage): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateBitmapFromStream(AStream: IStream; var ABitmap: GpBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateBitmapFromFile(AFilename: PWideChar; var ABitmap: GpBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateBitmapFromStreamICM(AStream: IStream; var ABitmap: GpBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateBitmapFromFileICM(AFilename: PWideChar; var ABitmap: GpBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateBitmapFromScan0(AWidth: Integer; AHeight: Integer; AStride: Integer; AFormat: TPixelFormat; AScan0: PByte; var ABitmap: GpBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateBitmapFromGraphics(AWidth: Integer; AHeight: Integer; ATarget: GpGraphics; var ABitmap: GpBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateBitmapFromGdiDib(AGdiBitmapInfo: PBitmapInfo; AGdiBitmapData: Pointer; var ABitmap: GpBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateBitmapFromHBITMAP(AHbm: HBITMAP; AHpal: HPALETTE; var ABitmap: GpBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateHBITMAPFromBitmap(ABitmap: GpBitmap; var AHbmReturn: HBITMAP; ABackground: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateBitmapFromHICON(AHicon: HICON; var ABitmap: GpBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateHICONFromBitmap(ABitmap: GpBitmap; var AHbmReturn: HICON): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateBitmapFromResource(AHInstance: HINST; ALpBitmapName: PWideChar; var ABitmap: GpBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipCloneBitmapArea(AX: Single; AY: Single; AWidth: Single; AHeight: Single; AFormat: TPixelFormat; ASrcBitmap: GpBitmap; var ADstBitmap: GpBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipCloneBitmapAreaI(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AFormat: TPixelFormat; ASrcBitmap: GpBitmap; var ADstBitmap: GpBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipBitmapLockBits(ABitmap: GpBitmap; ARect: PGPRect; AFlags: UINT; AFormat: TPixelFormat; ALockedBitmapData: PBitmapData): GpStatus; stdcall; external WINGDIPDLL;
function GdipBitmapUnlockBits(ABitmap: GpBitmap; ALockedBitmapData: PBitmapData): GpStatus; stdcall; external WINGDIPDLL;
function GdipBitmapGetPixel(ABitmap: GpBitmap; AX: Integer; AY: Integer; var AColor: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipBitmapSetPixel(ABitmap: GpBitmap; AX: Integer; AY: Integer; AColor: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipBitmapSetResolution(ABitmap: GpBitmap; AXdpi: Single; AYdpi: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateImageAttributes(var AImageattr: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipCloneImageAttributes(AImageattr: GpImageAttributes; var ACloneImageattr: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipDisposeImageAttributes(AImageattr: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetImageAttributesToIdentity(AImageattr: GpImageAttributes; AType: TColorAdjustType): GpStatus; stdcall; external WINGDIPDLL;
function GdipResetImageAttributes(AImageattr: GpImageAttributes; AType: TColorAdjustType): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetImageAttributesColorMatrix(AImageattr: GpImageAttributes; AType: TColorAdjustType; AEnableFlag: BOOL; AColorMatrix: PColorMatrix; AGrayMatrix: PColorMatrix; AFlags: TColorMatrixFlags): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetImageAttributesThreshold(AImageattr: GpImageAttributes; AType: TColorAdjustType; AEnableFlag: BOOL; AThreshold: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetImageAttributesGamma(AImageattr: GpImageAttributes; AType: TColorAdjustType; AEnableFlag: BOOL; AGamma: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetImageAttributesNoOp(AImageattr: GpImageAttributes; AType: TColorAdjustType; AEnableFlag: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetImageAttributesColorKeys(AImageattr: GpImageAttributes; AType: TColorAdjustType; AEnableFlag: BOOL; AColorLow: ARGB; AColorHigh: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetImageAttributesOutputChannel(AImageattr: GpImageAttributes; AType: TColorAdjustType; AEnableFlag: BOOL; AChannelFlags: ColorChannelFlags): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetImageAttributesOutputChannelColorProfile(AImageattr: GpImageAttributes; AType: TColorAdjustType; AEnableFlag: BOOL; AColorProfileFilename: PWideChar): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetImageAttributesRemapTable(AImageattr: GpImageAttributes; AType: TColorAdjustType; AEnableFlag: BOOL; AMapSize: UINT; AMap: PColorMap): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetImageAttributesWrapMode(AImageAttr: GpImageAttributes; AWrap: TWrapMode; AArgb: ARGB; AClamp: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetImageAttributesICMMode(AImageAttr: GpImageAttributes; AOn: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageAttributesAdjustedPalette(AImageAttr: GpImageAttributes; AColorPalette: PColorPalette; AColorAdjustType: TColorAdjustType): GpStatus; stdcall; external WINGDIPDLL;
function GdipFlush(AGraphics: GpGraphics; AIntention: TFlushIntention): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateFromHDC(AHdc: HDC; var AGraphics: GpGraphics): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateFromHDC2(AHdc: HDC; AHDevice: THandle; var AGraphics: GpGraphics): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateFromHWND(AHwnd: HWND; var AGraphics: GpGraphics): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateFromHWNDICM(AHwnd: HWND; var AGraphics: GpGraphics): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeleteGraphics(AGraphics: GpGraphics): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetDC(AGraphics: GpGraphics; var AHdc: HDC): GpStatus; stdcall; external WINGDIPDLL;
function GdipReleaseDC(AGraphics: GpGraphics; AHdc: HDC): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetCompositingMode(AGraphics: GpGraphics; ACompositingMode: TCompositingMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetCompositingMode(AGraphics: GpGraphics; var ACompositingMode: TCompositingMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetRenderingOrigin(AGraphics: GpGraphics; AX: Integer; AY: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetRenderingOrigin(AGraphics: GpGraphics; var AX: Integer; var AY: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetCompositingQuality(AGraphics: GpGraphics; ACompositingQuality: TCompositingQuality): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetCompositingQuality(AGraphics: GpGraphics; var ACompositingQuality: TCompositingQuality): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetSmoothingMode(AGraphics: GpGraphics; ASmoothingMode: TSmoothingMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetSmoothingMode(AGraphics: GpGraphics; var ASmoothingMode: TSmoothingMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPixelOffsetMode(AGraphics: GpGraphics; APixelOffsetMode: TPixelOffsetMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPixelOffsetMode(AGraphics: GpGraphics; var APixelOffsetMode: TPixelOffsetMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetTextRenderingHint(AGraphics: GpGraphics; AMode: TTextRenderingHint): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetTextRenderingHint(AGraphics: GpGraphics; var AMode: TTextRenderingHint): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetTextContrast(AGraphics: GpGraphics; AContrast: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetTextContrast(AGraphics: GpGraphics; var AContrast: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetInterpolationMode(AGraphics: GpGraphics; AInterpolationMode: TInterpolationMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetInterpolationMode(AGraphics: GpGraphics; var AInterpolationMode: TInterpolationMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetWorldTransform(AGraphics: GpGraphics; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipResetWorldTransform(AGraphics: GpGraphics): GpStatus; stdcall; external WINGDIPDLL;
function GdipMultiplyWorldTransform(AGraphics: GpGraphics; AMatrix: GpMatrix; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipTranslateWorldTransform(AGraphics: GpGraphics; ADx: Single; ADy: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipScaleWorldTransform(AGraphics: GpGraphics; ASx: Single; ASy: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipRotateWorldTransform(AGraphics: GpGraphics; AAngle: Single; AOrder: TMatrixOrder): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetWorldTransform(AGraphics: GpGraphics; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipResetPageTransform(AGraphics: GpGraphics): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPageUnit(AGraphics: GpGraphics; var AUnit: TUnit): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetPageScale(AGraphics: GpGraphics; var AScale: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPageUnit(AGraphics: GpGraphics; AUnit: TUnit): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetPageScale(AGraphics: GpGraphics; AScale: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetDpiX(AGraphics: GpGraphics; var ADpi: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetDpiY(AGraphics: GpGraphics; var ADpi: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipTransformPoints(AGraphics: GpGraphics; ADestSpace: TCoordinateSpace; ASrcSpace: TCoordinateSpace; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipTransformPointsI(AGraphics: GpGraphics; ADestSpace: TCoordinateSpace; ASrcSpace: TCoordinateSpace; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetNearestColor(AGraphics: GpGraphics; AArgb: PARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateHalftonePalette(): HPALETTE; stdcall; external WINGDIPDLL;
function GdipDrawLine(AGraphics: GpGraphics; APen: GpPen; AX1: Single; AY1: Single; AX2: Single; AY2: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawLineI(AGraphics: GpGraphics; APen: GpPen; AX1: Integer; AY1: Integer; AX2: Integer; AY2: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawLines(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawLinesI(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawArc(AGraphics: GpGraphics; APen: GpPen; AX: Single; AY: Single; AWidth: Single; AHeight: Single; AStartAngle: Single; ASweepAngle: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawArcI(AGraphics: GpGraphics; APen: GpPen; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AStartAngle: Single; ASweepAngle: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawBezier(AGraphics: GpGraphics; APen: GpPen; AX1: Single; AY1: Single; AX2: Single; AY2: Single; AX3: Single; AY3: Single; AX4: Single; AY4: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawBezierI(AGraphics: GpGraphics; APen: GpPen; AX1: Integer; AY1: Integer; AX2: Integer; AY2: Integer; AX3: Integer; AY3: Integer; AX4: Integer; AY4: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawBeziers(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawBeziersI(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawRectangle(AGraphics: GpGraphics; APen: GpPen; AX: Single; AY: Single; AWidth: Single; AHeight: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawRectangleI(AGraphics: GpGraphics; APen: GpPen; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawRectangles(AGraphics: GpGraphics; APen: GpPen; ARects: PGPRectF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawRectanglesI(AGraphics: GpGraphics; APen: GpPen; ARects: PGPRect; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawEllipse(AGraphics: GpGraphics; APen: GpPen; AX: Single; AY: Single; AWidth: Single; AHeight: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawEllipseI(AGraphics: GpGraphics; APen: GpPen; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawPie(AGraphics: GpGraphics; APen: GpPen; AX: Single; AY: Single; AWidth: Single; AHeight: Single; AStartAngle: Single; ASweepAngle: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawPieI(AGraphics: GpGraphics; APen: GpPen; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AStartAngle: Single; ASweepAngle: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawPolygon(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawPolygonI(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawPath(AGraphics: GpGraphics; APen: GpPen; APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawCurve(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawCurveI(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawCurve2(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPointF; ACount: Integer; ATension: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawCurve2I(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPoint; ACount: Integer; ATension: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawCurve3(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPointF; ACount: Integer; AOffset: Integer; ANumberOfSegments: Integer; ATension: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawCurve3I(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPoint; ACount: Integer; AOffset: Integer; ANumberOfSegments: Integer; ATension: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawClosedCurve(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawClosedCurveI(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawClosedCurve2(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPointF; ACount: Integer; ATension: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawClosedCurve2I(AGraphics: GpGraphics; APen: GpPen; APoints: PGPPoint; ACount: Integer; ATension: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGraphicsClear(AGraphics: GpGraphics; AColor: ARGB): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillRectangle(AGraphics: GpGraphics; ABrush: GpBrush; AX: Single; AY: Single; AWidth: Single; AHeight: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillRectangleI(AGraphics: GpGraphics; ABrush: GpBrush; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillRectangles(AGraphics: GpGraphics; ABrush: GpBrush; ARects: PGPRectF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillRectanglesI(AGraphics: GpGraphics; ABrush: GpBrush; ARects: PGPRect; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillPolygon(AGraphics: GpGraphics; ABrush: GpBrush; APoints: PGPPointF; ACount: Integer; AFillMode: TFillMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillPolygonI(AGraphics: GpGraphics; ABrush: GpBrush; APoints: PGPPoint; ACount: Integer; AFillMode: TFillMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillPolygon2(AGraphics: GpGraphics; ABrush: GpBrush; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillPolygon2I(AGraphics: GpGraphics; ABrush: GpBrush; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillEllipse(AGraphics: GpGraphics; ABrush: GpBrush; AX: Single; AY: Single; AWidth: Single; AHeight: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillEllipseI(AGraphics: GpGraphics; ABrush: GpBrush; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillPie(AGraphics: GpGraphics; ABrush: GpBrush; AX: Single; AY: Single; AWidth: Single; AHeight: Single; AStartAngle: Single; ASweepAngle: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillPieI(AGraphics: GpGraphics; ABrush: GpBrush; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AStartAngle: Single; ASweepAngle: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillPath(AGraphics: GpGraphics; ABrush: GpBrush; APath: GpPath): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillClosedCurve(AGraphics: GpGraphics; ABrush: GpBrush; APoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillClosedCurveI(AGraphics: GpGraphics; ABrush: GpBrush; APoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillClosedCurve2(AGraphics: GpGraphics; ABrush: GpBrush; APoints: PGPPointF; ACount: Integer; ATension: Single; AFillMode: TFillMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillClosedCurve2I(AGraphics: GpGraphics; ABrush: GpBrush; APoints: PGPPoint; ACount: Integer; ATension: Single; AFillMode: TFillMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipFillRegion(AGraphics: GpGraphics; ABrush: GpBrush; ARegion: GpRegion): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawImage(AGraphics: GpGraphics; AImage: GpImage; AX: Single; AY: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawImageI(AGraphics: GpGraphics; AImage: GpImage; AX: Integer; AY: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawImageRect(AGraphics: GpGraphics; AImage: GpImage; AX: Single; AY: Single; AWidth: Single; AHeight: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawImageRectI(AGraphics: GpGraphics; AImage: GpImage; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawImagePoints(AGraphics: GpGraphics; AImage: GpImage; ADstpoints: PGPPointF; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawImagePointsI(AGraphics: GpGraphics; AImage: GpImage; ADstpoints: PGPPoint; ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawImagePointRect(AGraphics: GpGraphics; AImage: GpImage; AX: Single; AY: Single; ASrcx: Single; ASrcy: Single; ASrcwidth: Single; ASrcheight: Single; ASrcUnit: TUnit): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawImagePointRectI(AGraphics: GpGraphics; AImage: GpImage; AX: Integer; AY: Integer; ASrcx: Integer; ASrcy: Integer; ASrcwidth: Integer; ASrcheight: Integer; ASrcUnit: TUnit): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawImageRectRect(AGraphics: GpGraphics; AImage: GpImage; ADstx: Single; ADsty: Single; ADstwidth: Single; ADstheight: Single; ASrcx: Single; ASrcy: Single; ASrcwidth: Single; ASrcheight: Single; ASrcUnit: TUnit; AImageAttributes: GpImageAttributes; ACallback: DrawImageAbort; ACallbackData: Pointer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawImageRectRectI(AGraphics: GpGraphics; AImage: GpImage; ADstx: Integer; ADsty: Integer; ADstwidth: Integer; ADstheight: Integer; ASrcx: Integer; ASrcy: Integer; ASrcwidth: Integer; ASrcheight: Integer; ASrcUnit: TUnit; AImageAttributes: GpImageAttributes; ACallback: DrawImageAbort; ACallbackData: Pointer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawImagePointsRect(AGraphics: GpGraphics; AImage: GpImage; APoints: PGPPointF; ACount: Integer; ASrcx: Single; ASrcy: Single; ASrcwidth: Single; ASrcheight: Single; ASrcUnit: TUnit; AImageAttributes: GpImageAttributes; ACallback: DrawImageAbort; ACallbackData: Pointer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawImagePointsRectI(AGraphics: GpGraphics; AImage: GpImage; APoints: PGPPoint; ACount: Integer; ASrcx: Integer; ASrcy: Integer; ASrcwidth: Integer; ASrcheight: Integer; ASrcUnit: TUnit; AImageAttributes: GpImageAttributes; ACallback: DrawImageAbort; ACallbackData: Pointer): GpStatus; stdcall; external WINGDIPDLL;
function GdipEnumerateMetafileDestPoint(AGraphics: GpGraphics; AMetafile: GpMetafile; ADestPoint: PGPPointF; ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipEnumerateMetafileDestPointI(AGraphics: GpGraphics; AMetafile: GpMetafile; ADestPoint: PGPPoint; ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipEnumerateMetafileDestRect(AGraphics: GpGraphics; AMetafile: GpMetafile; ADestRect: PGPRectF; ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipEnumerateMetafileDestRectI(AGraphics: GpGraphics; AMetafile: GpMetafile; ADestRect: PGPRect; ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipEnumerateMetafileDestPoints(AGraphics: GpGraphics; AMetafile: GpMetafile; ADestPoints: PGPPointF; ACount: Integer; ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipEnumerateMetafileDestPointsI(AGraphics: GpGraphics; AMetafile: GpMetafile; ADestPoints: PGPPoint; ACount: Integer; ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipEnumerateMetafileSrcRectDestPoint(AGraphics: GpGraphics; AMetafile: GpMetafile; ADestPoint: PGPPointF; ASrcRect: PGPRectF; ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipEnumerateMetafileSrcRectDestPointI(AGraphics: GpGraphics; AMetafile: GpMetafile; ADestPoint: PGPPoint; ASrcRect: PGPRect; ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipEnumerateMetafileSrcRectDestRect(AGraphics: GpGraphics; AMetafile: GpMetafile; ADestRect: PGPRectF; ASrcRect: PGPRectF; ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipEnumerateMetafileSrcRectDestRectI(AGraphics: GpGraphics; AMetafile: GpMetafile; ADestRect: PGPRect; ASrcRect: PGPRect; ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipEnumerateMetafileSrcRectDestPoints(AGraphics: GpGraphics; AMetafile: GpMetafile; ADestPoints: PGPPointF; ACount: Integer; ASrcRect: PGPRectF; ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipEnumerateMetafileSrcRectDestPointsI(AGraphics: GpGraphics; AMetafile: GpMetafile; ADestPoints: PGPPoint; ACount: Integer; ASrcRect: PGPRect; ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: GpImageAttributes): GpStatus; stdcall; external WINGDIPDLL;
function GdipPlayMetafileRecord(AMetafile: GpMetafile; ARecordType: TEmfPlusRecordType; AFlags: UINT; ADataSize: UINT; AData: PByte): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetClipGraphics(AGraphics: GpGraphics; ASrcgraphics: GpGraphics; ACombineMode: TCombineMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetClipRect(AGraphics: GpGraphics; AX: Single; AY: Single; AWidth: Single; AHeight: Single; ACombineMode: TCombineMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetClipRectI(AGraphics: GpGraphics; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; ACombineMode: TCombineMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetClipPath(AGraphics: GpGraphics; APath: GpPath; ACombineMode: TCombineMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetClipRegion(AGraphics: GpGraphics; ARegion: GpRegion; ACombineMode: TCombineMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetClipHrgn(AGraphics: GpGraphics; AHRgn: HRGN; ACombineMode: TCombineMode): GpStatus; stdcall; external WINGDIPDLL;
function GdipResetClip(AGraphics: GpGraphics): GpStatus; stdcall; external WINGDIPDLL;
function GdipTranslateClip(AGraphics: GpGraphics; ADx: Single; ADy: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipTranslateClipI(AGraphics: GpGraphics; ADx: Integer; ADy: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetClip(AGraphics: GpGraphics; ARegion: GpRegion): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetClipBounds(AGraphics: GpGraphics; ARect: PGPRectF): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetClipBoundsI(AGraphics: GpGraphics; ARect: PGPRect): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsClipEmpty(AGraphics: GpGraphics; AResult: PBOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetVisibleClipBounds(AGraphics: GpGraphics; ARect: PGPRectF): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetVisibleClipBoundsI(AGraphics: GpGraphics; ARect: PGPRect): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsVisibleClipEmpty(AGraphics: GpGraphics; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsVisiblePoint(AGraphics: GpGraphics; AX: Single; AY: Single; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsVisiblePointI(AGraphics: GpGraphics; AX: Integer; AY: Integer; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsVisibleRect(AGraphics: GpGraphics; AX: Single; AY: Single; AWidth: Single; AHeight: Single; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsVisibleRectI(AGraphics: GpGraphics; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; var AResult: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipSaveGraphics(AGraphics: GpGraphics; var AState: GraphicsState): GpStatus; stdcall; external WINGDIPDLL;
function GdipRestoreGraphics(AGraphics: GpGraphics; AState: GraphicsState): GpStatus; stdcall; external WINGDIPDLL;
function GdipBeginContainer(AGraphics: GpGraphics; ADstrect: PGPRectF; ASrcrect: PGPRectF; AUnit: TUnit; var AState: GraphicsContainer): GpStatus; stdcall; external WINGDIPDLL;
function GdipBeginContainerI(AGraphics: GpGraphics; ADstrect: PGPRect; ASrcrect: PGPRect; AUnit: TUnit; var AState: GraphicsContainer): GpStatus; stdcall; external WINGDIPDLL;
function GdipBeginContainer2(AGraphics: GpGraphics; var AState: GraphicsContainer): GpStatus; stdcall; external WINGDIPDLL;
function GdipEndContainer(AGraphics: GpGraphics; AState: GraphicsContainer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetMetafileHeaderFromWmf(AHWmf: HMETAFILE; AWmfPlaceableFileHeader: PWmfPlaceableFileHeader; AHeader: Pointer): GpStatus; overload; stdcall; external WINGDIPDLL;
function GdipGetMetafileHeaderFromWmf(AHWmf: HMETAFILE; AWmfPlaceableFileHeader: PWmfPlaceableFileHeader; AHeader: TMetafileHeader): GpStatus; overload;
function GdipGetMetafileHeaderFromEmf(AHEmf: HENHMETAFILE; AHeader: Pointer): GpStatus; overload; stdcall; external WINGDIPDLL;
function GdipGetMetafileHeaderFromEmf(AHEmf: HENHMETAFILE; AHeader: TMetafileHeader): GpStatus; overload;
function GdipGetMetafileHeaderFromFile(AFilename: PWideChar; AHeader: Pointer): GpStatus; overload; stdcall; external WINGDIPDLL;
function GdipGetMetafileHeaderFromFile(AFilename: PWideChar; AHeader: TMetafileHeader): GpStatus; overload;
function GdipGetMetafileHeaderFromStream(AStream: IStream; AHeader: Pointer): GpStatus; overload; stdcall; external WINGDIPDLL;
function GdipGetMetafileHeaderFromStream(AStream: IStream; AHeader: TMetafileHeader): GpStatus; overload;
function GdipGetMetafileHeaderFromMetafile(AMetafile: GpMetafile; AHeader: Pointer): GpStatus; overload; stdcall; external WINGDIPDLL;
function GdipGetMetafileHeaderFromMetafile(AMetafile: GpMetafile; AHeader: TMetafileHeader): GpStatus; overload;
function GdipGetHemfFromMetafile(AMetafile: GpMetafile; var AHEmf: HENHMETAFILE): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateStreamOnFile(AFilename: PWideChar; AAccess: UINT; out AStream: IStream): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateMetafileFromWmf(AHWmf: HMETAFILE; ADeleteWmf: BOOL; AWmfPlaceableFileHeader: PWmfPlaceableFileHeader; var AMetafile: GpMetafile): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateMetafileFromEmf(AHEmf: HENHMETAFILE; ADeleteEmf: BOOL; var AMetafile: GpMetafile): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateMetafileFromFile(AFile: PWideChar; var AMetafile: GpMetafile): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateMetafileFromWmfFile(AFile: PWideChar; AWmfPlaceableFileHeader: PWmfPlaceableFileHeader; var AMetafile: GpMetafile): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateMetafileFromStream(AStream: IStream; var AMetafile: GpMetafile): GpStatus; stdcall; external WINGDIPDLL;
function GdipRecordMetafile(AReferenceHdc: HDC; AType: TEmfType; AFrameRect: PGPRectF; AFrameUnit: TMetafileFrameUnit; ADescription: PWideChar; var AMetafile: GpMetafile): GpStatus; stdcall; external WINGDIPDLL;
function GdipRecordMetafileI(AReferenceHdc: HDC; AType: TEmfType; AFrameRect: PGPRect; AFrameUnit: TMetafileFrameUnit; ADescription: PWideChar; var AMetafile: GpMetafile): GpStatus; stdcall; external WINGDIPDLL;
function GdipRecordMetafileFileName(AFileName: PWideChar; AReferenceHdc: HDC; AType: TEmfType; AFrameRect: PGPRectF; AFrameUnit: TMetafileFrameUnit; ADescription: PWideChar; var AMetafile: GpMetafile): GpStatus; stdcall; external WINGDIPDLL;
function GdipRecordMetafileFileNameI(AFileName: PWideChar; AReferenceHdc: HDC; AType: TEmfType; AFrameRect: PGPRect; AFrameUnit: TMetafileFrameUnit; ADescription: PWideChar; var AMetafile: GpMetafile): GpStatus; stdcall; external WINGDIPDLL;
function GdipRecordMetafileStream(AStream: IStream; AReferenceHdc: HDC; AType: TEmfType; AFrameRect: PGPRectF; AFrameUnit: TMetafileFrameUnit; ADescription: PWideChar; var AMetafile: GpMetafile): GpStatus; stdcall; external WINGDIPDLL;
function GdipRecordMetafileStreamI(AStream: IStream; AReferenceHdc: HDC; AType: TEmfType; AFrameRect: PGPRect; AFrameUnit: TMetafileFrameUnit; ADescription: PWideChar; var AMetafile: GpMetafile): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetMetafileDownLevelRasterizationLimit(AMetafile: GpMetafile; AMetafileRasterizationLimitDpi: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetMetafileDownLevelRasterizationLimit(AMetafile: GpMetafile; var AMetafileRasterizationLimitDpi: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageDecodersSize(var ANumDecoders: UINT; var ASize: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageDecoders(ANumDecoders: UINT; ASize: UINT; ADecoders: PImageCodecInfo): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageEncodersSize(var ANumEncoders: UINT; var ASize: UINT): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetImageEncoders(ANumEncoders: UINT; ASize: UINT; AEncoders: PImageCodecInfo): GpStatus; stdcall; external WINGDIPDLL;
function GdipComment(AGraphics: GpGraphics; ASizeData: UINT; AData: PByte): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateFontFamilyFromName(AName: PWideChar; AFontCollection: GpFontCollection; var AFontFamily: GpFontFamily): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeleteFontFamily(AFontFamily: GpFontFamily): GpStatus; stdcall; external WINGDIPDLL;
function GdipCloneFontFamily(AFontFamily: GpFontFamily; var AClonedFontFamily: GpFontFamily): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetGenericFontFamilySansSerif(var ANativeFamily: GpFontFamily): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetGenericFontFamilySerif(var ANativeFamily: GpFontFamily): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetGenericFontFamilyMonospace(var ANativeFamily: GpFontFamily): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetFamilyName(AFamily: GpFontFamily; AName: PWideChar; ALanguage: LANGID): GpStatus; stdcall; external WINGDIPDLL;
function GdipIsStyleAvailable(AFamily: GpFontFamily; AStyle: Integer; var AIsStyleAvailable: BOOL): GpStatus; stdcall; external WINGDIPDLL;
function GdipFontCollectionEnumerable(AFontCollection: GpFontCollection; AGraphics: GpGraphics; var ANumFound: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipFontCollectionEnumerate(AFontCollection: GpFontCollection; ANumSought: Integer; var AGpfamilies: GpFontFamily; var ANumFound: Integer; AGraphics: GpGraphics): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetEmHeight(AFamily: GpFontFamily; AStyle: Integer; var AEmHeight: UINT16): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetCellAscent(AFamily: GpFontFamily; AStyle: Integer; var ACellAscent: UINT16): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetCellDescent(AFamily: GpFontFamily; AStyle: Integer; var ACellDescent: UINT16): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLineSpacing(AFamily: GpFontFamily; AStyle: Integer; var ALineSpacing: UINT16): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateFontFromDC(AHdc: HDC; var AFont: GpFont): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateFontFromLogfontA(AHdc: HDC; ALogfont: PLogFontA; var AFont: GpFont): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateFontFromLogfontW(AHdc: HDC; ALogfont: PLogFontW; var AFont: GpFont): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateFont(AFontFamily: GpFontFamily; AEmSize: Single; AStyle: Integer; AUnit: Integer; var AFont: GpFont): GpStatus; stdcall; external WINGDIPDLL;
function GdipCloneFont(AFont: GpFont; var ACloneFont: GpFont): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeleteFont(AFont: GpFont): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetFamily(AFont: GpFont; var AFamily: GpFontFamily): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetFontStyle(AFont: GpFont; var AStyle: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetFontSize(AFont: GpFont; var ASize: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetFontUnit(AFont: GpFont; var AUnit: TUnit): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetFontHeight(AFont: GpFont; AGraphics: GpGraphics; var AHeight: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetFontHeightGivenDPI(AFont: GpFont; ADpi: Single; var AHeight: Single): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLogFontA(AFont: GpFont; AGraphics: GpGraphics; var ALogfontA: TLogFontA): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetLogFontW(AFont: GpFont; AGraphics: GpGraphics; var ALogfontW: TLogFontW): GpStatus; stdcall; external WINGDIPDLL;
function GdipNewInstalledFontCollection(var AFontCollection: GpFontCollection): GpStatus; stdcall; external WINGDIPDLL;
function GdipNewPrivateFontCollection(var AFontCollection: GpFontCollection): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeletePrivateFontCollection(var AFontCollection: GpFontCollection): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetFontCollectionFamilyCount(AFontCollection: GpFontCollection; var ANumFound: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetFontCollectionFamilyList(AFontCollection: GpFontCollection; ANumSought: Integer; AGpfamilies: Pointer; var ANumFound: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipPrivateAddFontFile(AFontCollection: GpFontCollection; AFilename: PWideChar): GpStatus; stdcall; external WINGDIPDLL;
function GdipPrivateAddMemoryFont(AFontCollection: GpFontCollection; AMemory: Pointer; ALength: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawString(AGraphics: GpGraphics; AString: PWideChar; ALength: Integer; AFont: GpFont; ALayoutRect: PGPRectF; AStringFormat: GpStringFormat; ABrush: GpBrush): GpStatus; stdcall; external WINGDIPDLL;
function GdipMeasureString(AGraphics: GpGraphics; AString: PWideChar; ALength: Integer; AFont: GpFont; ALayoutRect: PGPRectF; AStringFormat: GpStringFormat; ABoundingBox: PGPRectF; ACodepointsFitted: PInteger; ALinesFilled: PInteger): GpStatus; stdcall; external WINGDIPDLL;
function GdipMeasureCharacterRanges(AGraphics: GpGraphics; AString: PWideChar; ALength: Integer; AFont: GpFont; ALayoutRect: PGPRectF; AStringFormat: GpStringFormat; ARegionCount: Integer; ARegions: Pointer): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawDriverString(AGraphics: GpGraphics; AText: PWord; ALength: Integer; AFont: GpFont; ABrush: GpBrush; APositions: PGPPointF; AFlags: Integer; AMatrix: GpMatrix): GpStatus; stdcall; external WINGDIPDLL;
function GdipMeasureDriverString(AGraphics: GpGraphics; AText: PWord; ALength: Integer; AFont: GpFont; APositions: PGPPointF; AFlags: Integer; AMatrix: GpMatrix; ABoundingBox: PGPRectF): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateStringFormat(AFormatAttributes: Integer; ALanguage: LANGID; var AFormat: GpStringFormat): GpStatus; stdcall; external WINGDIPDLL;
function GdipStringFormatGetGenericDefault(var AFormat: GpStringFormat): GpStatus; stdcall; external WINGDIPDLL;
function GdipStringFormatGetGenericTypographic(var AFormat: GpStringFormat): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeleteStringFormat(AFormat: GpStringFormat): GpStatus; stdcall; external WINGDIPDLL;
function GdipCloneStringFormat(AFormat: GpStringFormat; var ANewFormat: GpStringFormat): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetStringFormatFlags(AFormat: GpStringFormat; AFlags: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetStringFormatFlags(AFormat: GpStringFormat; var AFlags: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetStringFormatAlign(AFormat: GpStringFormat; AAlign: TStringAlignment): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetStringFormatAlign(AFormat: GpStringFormat; var AAlign: TStringAlignment): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetStringFormatLineAlign(AFormat: GpStringFormat; AAlign: TStringAlignment): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetStringFormatLineAlign(AFormat: GpStringFormat; var AAlign: TStringAlignment): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetStringFormatTrimming(AFormat: GpStringFormat; ATrimming: TStringTrimming): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetStringFormatTrimming(AFormat: GpStringFormat; var ATrimming: TStringTrimming): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetStringFormatHotkeyPrefix(AFormat: GpStringFormat; AHotkeyPrefix: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetStringFormatHotkeyPrefix(AFormat: GpStringFormat; var AHotkeyPrefix: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetStringFormatTabStops(AFormat: GpStringFormat; AFirstTabOffset: Single; ACount: Integer; ATabStops: PSingle): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetStringFormatTabStops(AFormat: GpStringFormat; ACount: Integer; AFirstTabOffset: PSingle; ATabStops: PSingle): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetStringFormatTabStopCount(AFormat: GpStringFormat; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetStringFormatDigitSubstitution(AFormat: GpStringFormat; ALanguage: LANGID; ASubstitute: TStringDigitSubstitute): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetStringFormatDigitSubstitution(AFormat: GpStringFormat; ALanguage: PWord; ASubstitute: PStringDigitSubstitute): GpStatus; stdcall; external WINGDIPDLL;
function GdipGetStringFormatMeasurableCharacterRangeCount(AFormat: GpStringFormat; var ACount: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipSetStringFormatMeasurableCharacterRanges(AFormat: GpStringFormat; ARangeCount: Integer; ARanges: PCharacterRange): GpStatus; stdcall; external WINGDIPDLL;
function GdipCreateCachedBitmap(ABitmap: GpBitmap; AGraphics: GpGraphics; var ACachedBitmap: GpCachedBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipDeleteCachedBitmap(ACachedBitmap: GpCachedBitmap): GpStatus; stdcall; external WINGDIPDLL;
function GdipDrawCachedBitmap(AGraphics: GpGraphics; ACachedBitmap: GpCachedBitmap; AX: Integer; AY: Integer): GpStatus; stdcall; external WINGDIPDLL;
function GdipEmfToWmfBits(AHemf: HENHMETAFILE; ACbData16: UINT; APData16: PByte; AIMapMode: Integer; AEFlags: Integer): UINT; stdcall; external WINGDIPDLL;

implementation

{ colours }

function MakeColor(ARed, AGreen, ABlue: Byte): ARGB;
begin
  Result := MakeColor(255, ARed, AGreen, ABlue);
end;

function MakeColor(AAlpha, ARed, AGreen, ABlue: Byte): ARGB;
begin
  Result := (ARGB(AAlpha) shl AlphaShift) or (ARGB(ARed) shl RedShift) or (ARGB(AGreen) shl GreenShift) or ARGB(ABlue);
end;

function GetAlpha(AColor: ARGB): Byte;
begin
  Result := Byte(AColor shr AlphaShift);
end;

function GetRed(AColor: ARGB): Byte;
begin
  Result := Byte(AColor shr RedShift);
end;

function GetGreen(AColor: ARGB): Byte;
begin
  Result := Byte(AColor shr GreenShift);
end;

function GetBlue(AColor: ARGB): Byte;
begin
  Result := Byte(AColor);
end;

function ColorRefToARGB(AColor: COLORREF): ARGB;
begin
  Result := MakeColor(GetRValue(AColor), GetGValue(AColor), GetBValue(AColor));
end;

function ARGBToColorRef(AColor: ARGB): COLORREF;
begin
  Result := RGB(GetRed(AColor), GetGreen(AColor), GetBlue(AColor));
end;

{ points, sizes and rectangles }

function MakePoint(AX, AY: Single): TGPPointF;
begin
  Result.X := AX;
  Result.Y := AY;
end;

function MakePoint(AX, AY: Integer): TGPPoint;
begin
  Result.X := AX;
  Result.Y := AY;
end;

function MakeSize(AWidth, AHeight: Single): TGPSizeF;
begin
  Result.Width := AWidth;
  Result.Height := AHeight;
end;

function MakeSize(AWidth, AHeight: Integer): TGPSize;
begin
  Result.Width := AWidth;
  Result.Height := AHeight;
end;

function MakeRect(AX, AY, AWidth, AHeight: Single): TGPRectF;
begin
  Result.X := AX;
  Result.Y := AY;
  Result.Width := AWidth;
  Result.Height := AHeight;
end;

function MakeRect(const ALocation: TGPPointF; const ASize: TGPSizeF): TGPRectF;
begin
  Result := MakeRect(ALocation.X, ALocation.Y, ASize.Width, ASize.Height);
end;

function MakeRect(AX, AY, AWidth, AHeight: Integer): TGPRect;
begin
  Result.X := AX;
  Result.Y := AY;
  Result.Width := AWidth;
  Result.Height := AHeight;
end;

function MakeRect(const ALocation: TGPPoint; const ASize: TGPSize): TGPRect;
begin
  Result := MakeRect(ALocation.X, ALocation.Y, ASize.Width, ASize.Height);
end;

function MakeRect(const ARect: TRect): TGPRect;
begin
  Result := MakeRect(ARect.Left, ARect.Top, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
end;

{ images }

function GetPixelFormatSize(APixelFormat: PixelFormat): UINT;
begin
  Result := (APixelFormat shr 8) and $FF;
end;

function IsIndexedPixelFormat(APixelFormat: PixelFormat): Boolean;
begin
  Result := (APixelFormat and PixelFormatIndexed) <> 0;
end;

function IsAlphaPixelFormat(APixelFormat: PixelFormat): Boolean;
begin
  Result := (APixelFormat and PixelFormatAlpha) <> 0;
end;

function IsExtendedPixelFormat(APixelFormat: PixelFormat): Boolean;
begin
  Result := (APixelFormat and PixelFormatExtended) <> 0;
end;

function IsCanonicalPixelFormat(APixelFormat: PixelFormat): Boolean;
begin
  Result := (APixelFormat and PixelFormatCanonical) <> 0;
end;

{ TPathData }

constructor TPathData.Create;
begin
  inherited Create;
end;

destructor TPathData.Destroy;
begin
  FreeMem(Points);
  FreeMem(Types);
  inherited Destroy;
end;

{ TMetafileHeader }

function TMetafileHeader.GetType: TMetafileType;
begin
  Result := Type_;
end;

function TMetafileHeader.GetMetafileSize: UINT;
begin
  Result := Size;
end;

function TMetafileHeader.GetVersion: UINT;
begin
  Result := Version;
end;

function TMetafileHeader.GetEmfPlusFlags: UINT;
begin
  Result := EmfPlusFlags;
end;

function TMetafileHeader.GetDpiX: Single;
begin
  Result := DpiX;
end;

function TMetafileHeader.GetDpiY: Single;
begin
  Result := DpiY;
end;

procedure TMetafileHeader.GetBounds(out ARect: TGPRect);
begin
  ARect := MakeRect(X, Y, Width, Height);
end;

function TMetafileHeader.IsWmf: BOOL;
begin
  Result := Type_ in [MetafileTypeWmf, MetafileTypeWmfPlaceable];
end;

function TMetafileHeader.IsWmfPlaceable: BOOL;
begin
  Result := Type_ = MetafileTypeWmfPlaceable;
end;

function TMetafileHeader.IsEmf: BOOL;
begin
  Result := Type_ = MetafileTypeEmf;
end;

function TMetafileHeader.IsEmfOrEmfPlus: BOOL;
begin
  Result := Type_ >= MetafileTypeEmf;
end;

function TMetafileHeader.IsEmfPlus: BOOL;
begin
  Result := Type_ >= MetafileTypeEmfPlusOnly;
end;

function TMetafileHeader.IsEmfPlusDual: BOOL;
begin
  Result := Type_ = MetafileTypeEmfPlusDual;
end;

function TMetafileHeader.IsEmfPlusOnly: BOOL;
begin
  Result := Type_ = MetafileTypeEmfPlusOnly;
end;

function TMetafileHeader.IsDisplay: BOOL;
begin
  Result := IsEmfPlus and ((EmfPlusFlags and GDIP_EMFPLUSFLAGS_DISPLAY) <> 0);
end;

function TMetafileHeader.GetWmfHeader: PMetaHeader;
begin
  if IsWmf then
    Result := @Header.WmfHeader
  else
    Result := nil;
end;

function TMetafileHeader.GetEmfHeader: PENHMETAHEADER3;
begin
  if IsEmfOrEmfPlus then
    Result := @Header.EmfHeader
  else
    Result := nil;
end;

function ObjectTypeIsValid(AType: ObjectType): Boolean;
begin
  Result := (AType >= ObjectTypeMin) and (AType <= ObjectTypeMax);
end;

function GDIP_WMF_RECORD_TO_EMFPLUS(ARecord: Integer): Integer;
begin
  Result := ARecord or GDIP_WMF_RECORD_BASE;
end;

function GDIP_EMFPLUS_RECORD_TO_WMF(ARecord: Integer): Integer;
begin
  Result := ARecord and not GDIP_WMF_RECORD_BASE;
end;

function GDIP_IS_WMF_RECORDTYPE(ARecord: Integer): Boolean;
begin
  Result := (ARecord and GDIP_WMF_RECORD_BASE) <> 0;
end;

{ the functions that fill a class: what GDI+ knows starts at its first field }

function GdipGetPathData(APath: GpPath; APathData: TPathData): GpStatus;
begin
  if APathData = nil then
    Exit(InvalidParameter);

  Result := GdipGetPathData(APath, @APathData.Count);
end;

function GdipGetMetafileHeaderFromWmf(AHWmf: HMETAFILE; AWmfPlaceableFileHeader: PWmfPlaceableFileHeader; AHeader: TMetafileHeader): GpStatus;
begin
  if AHeader = nil then
    Exit(InvalidParameter);

  Result := GdipGetMetafileHeaderFromWmf(AHWmf, AWmfPlaceableFileHeader, @AHeader.Type_);
end;

function GdipGetMetafileHeaderFromEmf(AHEmf: HENHMETAFILE; AHeader: TMetafileHeader): GpStatus;
begin
  if AHeader = nil then
    Exit(InvalidParameter);

  Result := GdipGetMetafileHeaderFromEmf(AHEmf, @AHeader.Type_);
end;

function GdipGetMetafileHeaderFromFile(AFilename: PWideChar; AHeader: TMetafileHeader): GpStatus;
begin
  if AHeader = nil then
    Exit(InvalidParameter);

  Result := GdipGetMetafileHeaderFromFile(AFilename, @AHeader.Type_);
end;

function GdipGetMetafileHeaderFromStream(AStream: IStream; AHeader: TMetafileHeader): GpStatus;
begin
  if AHeader = nil then
    Exit(InvalidParameter);

  Result := GdipGetMetafileHeaderFromStream(AStream, @AHeader.Type_);
end;

function GdipGetMetafileHeaderFromMetafile(AMetafile: GpMetafile; AHeader: TMetafileHeader): GpStatus;
begin
  if AHeader = nil then
    Exit(InvalidParameter);

  Result := GdipGetMetafileHeaderFromMetafile(AMetafile, @AHeader.Type_);
end;

end.
