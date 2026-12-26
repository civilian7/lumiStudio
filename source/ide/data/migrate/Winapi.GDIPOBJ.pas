{ The classes of GDI+ with the names Delphi's unit of this name gives them: TGPGraphics, TGPBitmap, TGPPen, TGPFont … lumi
  migrate puts this unit into a project that uses it; from then on it is the project's own. New code draws with TCanvas
  of Vcl.Graphics or with Direct2D.

  Written from Microsoft's description of the C++ classes, version 1.0; each method calls its function of Winapi.GDIPAPI.

  No method raises: a method answers a TStatus, and GetLastStatus tells the first failure since it was last asked (also
  that of a constructor) and forgets it. An object that was not given (nil) is InvalidParameter, not an access violation.

  The unit starts GDI+ and ends it. An object freed after that (by a unit that ends later) frees its own memory only: GDI+
  has already let go of the rest.

  Different from Delphi's: Clone answers an object of the class it is called on (Delphi's a TGPBrush for a brush of any
  kind); no DirectDraw surfaces. }
unit Winapi.GDIPOBJ;

interface

uses
  Winapi.Windows, Winapi.ActiveX, System.SysUtils, Winapi.GDIPAPI;

type
  { m11, m12, m21, m22, dx, dy }
  TMatrixArray = array[0..5] of Single;

  TGPImage = class;
  TGPBitmap = class;
  TGPMetafile = class;
  TGPGraphics = class;
  TGPImageAttributes = class;
  TGPGraphicsPath = class;
  TGPFontCollection = class;
  TGPPen = class;

  TGdiplusBase = class
  protected
    FNative: Pointer;
    FLastResult: TStatus;
    { gives FNative back to GDI+ }
    procedure DeleteNative; virtual;
    procedure DropNative;
    function SetStatus(AStatus: TStatus): TStatus;
    function SameKind(ANative: Pointer; AStatus: TStatus): TGdiplusBase;
    property lastResult: TStatus read FLastResult write FLastResult;
  public
    { an object for a handle of the flat API, which it takes over }
    constructor CreateNative(ANative: Pointer; AStatus: TStatus);
    destructor Destroy; override;
    { the first failure since the last call; it is Ok afterwards }
    function GetLastStatus: TStatus;
  end;

  TGdiplusClass = class of TGdiplusBase;

  { a transformation: x' = m11 x + m21 y + dx, y' = m12 x + m22 y + dy }
  TGPMatrix = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativeMatrix: Pointer read FNative write FNative;
  public
    constructor Create; overload;
    constructor Create(AM11: Single; AM12: Single; AM21: Single; AM22: Single; ADx: Single; ADy: Single); overload;
    constructor Create(const ARect: TGPRectF; const ADstplg: TGPPointF); overload;
    constructor Create(const ARect: TGPRect; const ADstplg: TGPPoint); overload;
    function Clone: TGPMatrix;
    function GetElements(out AElements: TMatrixArray): TStatus;
    function SetElements(AM11: Single; AM12: Single; AM21: Single; AM22: Single; ADx: Single; ADy: Single): TStatus;
    function OffsetX: Single;
    function OffsetY: Single;
    function Reset: TStatus;
    function Multiply(AMatrix: TGPMatrix; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function Translate(AOffsetX: Single; AOffsetY: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function Scale(AScaleX: Single; AScaleY: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function Rotate(AAngle: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function RotateAt(AAngle: Single; const ACenter: TGPPointF; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function Shear(AShearX: Single; AShearY: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function Invert: TStatus;
    function TransformPoints(APts: PGPPointF; ACount: Integer = 1): TStatus; overload;
    function TransformPoints(APts: PGPPoint; ACount: Integer = 1): TStatus; overload;
    function TransformVectors(APts: PGPPointF; ACount: Integer = 1): TStatus; overload;
    function TransformVectors(APts: PGPPoint; ACount: Integer = 1): TStatus; overload;
    function IsInvertible: BOOL;
    function IsIdentity: BOOL;
    function Equals(AMatrix: TGPMatrix): BOOL; reintroduce;
  end;

  TGPRegion = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativeRegion: Pointer read FNative write FNative;
  public
    constructor Create; overload;
    constructor Create(const ARect: TGPRectF); overload;
    constructor Create(const ARect: TGPRect); overload;
    constructor Create(APath: TGPGraphicsPath); overload;
    constructor Create(ARegionData: PByte; ASize: Integer); overload;
    constructor Create(AHRgn: HRGN); overload;
    { nil: GDI+ did not take it }
    class function FromHRGN(AHRgn: HRGN): TGPRegion;
    function Clone: TGPRegion;
    function MakeInfinite: TStatus;
    function MakeEmpty: TStatus;
    function GetDataSize: UINT;
    function GetData(ABuffer: PByte; ABufferSize: UINT; ASizeFilled: PUINT = nil): TStatus;
    function Intersect(const ARect: TGPRect): TStatus; overload;
    function Intersect(const ARect: TGPRectF): TStatus; overload;
    function Intersect(APath: TGPGraphicsPath): TStatus; overload;
    function Intersect(ARegion: TGPRegion): TStatus; overload;
    function Union(const ARect: TGPRect): TStatus; overload;
    function Union(const ARect: TGPRectF): TStatus; overload;
    function Union(APath: TGPGraphicsPath): TStatus; overload;
    function Union(ARegion: TGPRegion): TStatus; overload;
    function Xor_(const ARect: TGPRect): TStatus; overload;
    function Xor_(const ARect: TGPRectF): TStatus; overload;
    function Xor_(APath: TGPGraphicsPath): TStatus; overload;
    function Xor_(ARegion: TGPRegion): TStatus; overload;
    function Exclude(const ARect: TGPRect): TStatus; overload;
    function Exclude(const ARect: TGPRectF): TStatus; overload;
    function Exclude(APath: TGPGraphicsPath): TStatus; overload;
    function Exclude(ARegion: TGPRegion): TStatus; overload;
    function Complement(const ARect: TGPRect): TStatus; overload;
    function Complement(const ARect: TGPRectF): TStatus; overload;
    function Complement(APath: TGPGraphicsPath): TStatus; overload;
    function Complement(ARegion: TGPRegion): TStatus; overload;
    function Translate(ADx: Single; ADy: Single): TStatus; overload;
    function Translate(ADx: Integer; ADy: Integer): TStatus; overload;
    function Transform(AMatrix: TGPMatrix): TStatus;
    function GetBounds(out ARect: TGPRect; AG: TGPGraphics): TStatus; overload;
    function GetBounds(out ARect: TGPRectF; AG: TGPGraphics): TStatus; overload;
    function GetHRGN(AG: TGPGraphics): HRGN;
    function IsEmpty(AG: TGPGraphics): BOOL;
    function IsInfinite(AG: TGPGraphics): BOOL;
    function IsVisible(AX: Integer; AY: Integer; AG: TGPGraphics = nil): BOOL; overload;
    function IsVisible(const APoint: TGPPoint; AG: TGPGraphics = nil): BOOL; overload;
    function IsVisible(AX: Single; AY: Single; AG: TGPGraphics = nil): BOOL; overload;
    function IsVisible(const APoint: TGPPointF; AG: TGPGraphics = nil): BOOL; overload;
    function IsVisible(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AG: TGPGraphics): BOOL; overload;
    function IsVisible(const ARect: TGPRect; AG: TGPGraphics = nil): BOOL; overload;
    function IsVisible(AX: Single; AY: Single; AWidth: Single; AHeight: Single; AG: TGPGraphics = nil): BOOL; overload;
    function IsVisible(const ARect: TGPRectF; AG: TGPGraphics = nil): BOOL; overload;
    function Equals(ARegion: TGPRegion; AG: TGPGraphics): BOOL; reintroduce;
    function GetRegionScansCount(AMatrix: TGPMatrix): UINT;
    function GetRegionScans(AMatrix: TGPMatrix; ARects: PGPRectF; out ACount: Integer): TStatus; overload;
    function GetRegionScans(AMatrix: TGPMatrix; ARects: PGPRect; out ACount: Integer): TStatus; overload;
  end;

  TGPFontFamily = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativeFamily: Pointer read FNative write FNative;
  public
    constructor Create; overload;
    constructor Create(const AName: string; AFontCollection: TGPFontCollection = nil); overload;
    { of this unit: not to be freed }
    class function GenericSansSerif: TGPFontFamily;
    class function GenericSerif: TGPFontFamily;
    class function GenericMonospace: TGPFontFamily;
    function GetFamilyName(out AName: string; ALanguage: LANGID = 0): TStatus;
    function Clone: TGPFontFamily;
    function IsAvailable: BOOL;
    function IsStyleAvailable(AStyle: Integer): BOOL;
    function GetEmHeight(AStyle: Integer): UINT16;
    function GetCellAscent(AStyle: Integer): UINT16;
    function GetCellDescent(AStyle: Integer): UINT16;
    function GetLineSpacing(AStyle: Integer): UINT16;
  end;

  { the fonts of the system, or those of the program itself }
  TGPFontCollection = class(TGdiplusBase)
  protected
    property nativeFontCollection: Pointer read FNative write FNative;
  public
    constructor Create; overload;
    function GetFamilyCount: Integer;
    { AFamilies: objects of the caller (TGPFontFamily.Create), which become the families }
    function GetFamilies(ANumSought: Integer; const AFamilies: array of TGPFontFamily; out ANumFound: Integer): TStatus;
  end;

  TGPInstalledFontCollection = class(TGPFontCollection)
  public
    constructor Create; overload;
  end;

  TGPPrivateFontCollection = class(TGPFontCollection)
  protected
    procedure DeleteNative; override;
  public
    constructor Create; overload;
    function AddFontFile(const AFilename: string): TStatus;
    function AddMemoryFont(AMemory: Pointer; ALength: Integer): TStatus;
  end;

  TGPFont = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativeFont: Pointer read FNative write FNative;
  public
    constructor Create(AHdc: HDC); overload;
    constructor Create(AHdc: HDC; ALogfont: PLogFontA); overload;
    constructor Create(AHdc: HDC; ALogfont: PLogFontW); overload;
    constructor Create(AHdc: HDC; AHfont: HFONT); overload;
    constructor Create(AFamily: TGPFontFamily; AEmSize: Single; AStyle: Integer = FontStyleRegular;
      AUnit: TUnit = UnitPoint); overload;
    { without a family of this name it is the generic sans serif, and GetLastStatus is Ok all the same }
    constructor Create(const AFamilyName: string; AEmSize: Single; AStyle: Integer = FontStyleRegular;
      AUnit: TUnit = UnitPoint; AFontCollection: TGPFontCollection = nil); overload;
    function GetLogFontA(AG: TGPGraphics; out ALogfontA: TLogFontA): TStatus;
    function GetLogFontW(AG: TGPGraphics; out ALogfontW: TLogFontW): TStatus;
    function Clone: TGPFont;
    function IsAvailable: BOOL;
    function GetStyle: Integer;
    function GetSize: Single;
    function GetUnit: TUnit;
    function GetHeight(AGraphics: TGPGraphics): Single; overload;
    function GetHeight(ADpi: Single): Single; overload;
    { AFamily: an object of the caller, which becomes the family }
    function GetFamily(AFamily: TGPFontFamily): TStatus;
  end;

  TGPStringFormat = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativeFormat: Pointer read FNative write FNative;
  public
    constructor Create(AFormatFlags: Integer = 0; ALanguage: LANGID = LANG_NEUTRAL); overload;
    { of this unit, not to be freed: TGPStringFormat.Create(TGPStringFormat.GenericDefault) is a copy to change }
    class function GenericDefault: TGPStringFormat;
    class function GenericTypographic: TGPStringFormat;
    constructor Create(AFormat: TGPStringFormat); overload;
    function Clone: TGPStringFormat;
    function SetFormatFlags(AFlags: Integer): TStatus;
    function GetFormatFlags: Integer;
    function SetAlignment(AAlign: TStringAlignment): TStatus;
    function GetAlignment: TStringAlignment;
    function SetLineAlignment(AAlign: TStringAlignment): TStatus;
    function GetLineAlignment: TStringAlignment;
    function SetHotkeyPrefix(AHotkeyPrefix: THotkeyPrefix): TStatus;
    function GetHotkeyPrefix: THotkeyPrefix;
    function SetTabStops(AFirstTabOffset: Single; ACount: Integer; ATabStops: PSingle): TStatus;
    function GetTabStopCount: Integer;
    function GetTabStops(ACount: Integer; AFirstTabOffset: PSingle; ATabStops: PSingle): TStatus;
    function SetDigitSubstitution(ALanguage: LANGID; ASubstitute: TStringDigitSubstitute): TStatus;
    function GetDigitSubstitutionLanguage: LANGID;
    function GetDigitSubstitutionMethod: TStringDigitSubstitute;
    function SetTrimming(ATrimming: TStringTrimming): TStatus;
    function GetTrimming: TStringTrimming;
    function SetMeasurableCharacterRanges(ARangeCount: Integer; ARanges: PCharacterRange): TStatus;
    function GetMeasurableCharacterRangeCount: Integer;
  end;

  TGPImageAttributes = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativeImageAttr: Pointer read FNative write FNative;
  public
    constructor Create; overload;
    function Clone: TGPImageAttributes;
    function SetToIdentity(AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function Reset(AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function SetColorMatrix(const AColorMatrix: TColorMatrix; AMode: TColorMatrixFlags = ColorMatrixFlagsDefault;
      AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function ClearColorMatrix(AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function SetColorMatrices(const AColorMatrix: TColorMatrix; const AGrayMatrix: TColorMatrix;
      AMode: TColorMatrixFlags = ColorMatrixFlagsDefault; AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function ClearColorMatrices(AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function SetThreshold(AThreshold: Single; AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function ClearThreshold(AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function SetGamma(AGamma: Single; AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function ClearGamma(AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function SetNoOp(AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function ClearNoOp(AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function SetColorKey(AColorLow: ARGB; AColorHigh: ARGB; AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function ClearColorKey(AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function SetOutputChannel(AChannelFlags: ColorChannelFlags;
      AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function ClearOutputChannel(AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function SetOutputChannelColorProfile(const AColorProfileFilename: string;
      AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function ClearOutputChannelColorProfile(AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function SetRemapTable(AMapSize: UINT; AMap: PColorMap; AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function ClearRemapTable(AType: TColorAdjustType = ColorAdjustTypeDefault): TStatus;
    function SetBrushRemapTable(AMapSize: UINT; AMap: PColorMap): TStatus;
    function ClearBrushRemapTable: TStatus;
    function SetWrapMode(AWrap: TWrapMode; AColor: ARGB = aclBlack; AClamp: BOOL = False): TStatus;
    function GetAdjustedPalette(AColorPalette: PColorPalette; AColorAdjustType: TColorAdjustType): TStatus;
  end;

  { a picture: a bitmap or a metafile. A file stays open as long as the object lives }
  TGPImage = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativeImage: Pointer read FNative write FNative;
  public
    constructor Create(const AFilename: string; AUseEmbeddedColorManagement: BOOL = False); overload;
    constructor Create(AStream: IStream; AUseEmbeddedColorManagement: BOOL = False); overload;
    class function FromFile(const AFilename: string; AUseEmbeddedColorManagement: BOOL = False): TGPImage;
    class function FromStream(AStream: IStream; AUseEmbeddedColorManagement: BOOL = False): TGPImage;
    function Clone: TGPImage;
    function Save(const AFilename: string; const AClsidEncoder: TGUID;
      AEncoderParams: PEncoderParameters = nil): TStatus; overload;
    function Save(AStream: IStream; const AClsidEncoder: TGUID; AEncoderParams: PEncoderParameters = nil): TStatus;
      overload;
    function SaveAdd(AEncoderParams: PEncoderParameters): TStatus; overload;
    { another picture as the next page of the file that Save began }
    function SaveAdd(ANewImage: TGPImage; AEncoderParams: PEncoderParameters): TStatus; overload;
    function GetType: TImageType;
    function GetPhysicalDimension(out ASize: TGPSizeF): TStatus;
    function GetBounds(out ASrcRect: TGPRectF; out ASrcUnit: TUnit): TStatus;
    function GetWidth: UINT;
    function GetHeight: UINT;
    function GetHorizontalResolution: Single;
    function GetVerticalResolution: Single;
    function GetFlags: UINT;
    function GetRawFormat(out AFormat: TGUID): TStatus;
    function GetPixelFormat: TPixelFormat;
    function GetPaletteSize: Integer;
    function GetPalette(APalette: PColorPalette; ASize: Integer): TStatus;
    function SetPalette(APalette: PColorPalette): TStatus;
    function GetThumbnailImage(AThumbWidth: UINT; AThumbHeight: UINT; ACallback: GetThumbnailImageAbort = nil;
      ACallbackData: Pointer = nil): TGPImage;
    function GetFrameDimensionsCount: UINT;
    function GetFrameDimensionsList(ADimensionIDs: PGUID; ACount: UINT): TStatus;
    function GetFrameCount(const ADimensionID: TGUID): UINT;
    function SelectActiveFrame(const ADimensionID: TGUID; AFrameIndex: UINT): TStatus;
    function RotateFlip(ARotateFlipType: TRotateFlipType): TStatus;
    function GetPropertyCount: UINT;
    function GetPropertyIdList(ANumOfProperty: UINT; AList: PPropID): TStatus;
    function GetPropertyItemSize(APropId: PROPID): UINT;
    function GetPropertyItem(APropId: PROPID; APropSize: UINT; ABuffer: PPropertyItem): TStatus;
    function GetPropertySize(out ATotalBufferSize: UINT; out ANumProperties: UINT): TStatus;
    function GetAllPropertyItems(ATotalBufferSize: UINT; ANumProperties: UINT; AAllItems: PPropertyItem): TStatus;
    function RemovePropertyItem(APropId: PROPID): TStatus;
    function SetPropertyItem(const AItem: TPropertyItem): TStatus;
    function GetEncoderParameterListSize(const AClsidEncoder: TGUID): UINT;
    function GetEncoderParameterList(const AClsidEncoder: TGUID; ASize: UINT; ABuffer: PEncoderParameters): TStatus;
  end;

  TGPBitmap = class(TGPImage)
  public
    constructor Create(const AFilename: string; AUseEmbeddedColorManagement: BOOL = False); overload;
    constructor Create(AStream: IStream; AUseEmbeddedColorManagement: BOOL = False); overload;
    class function FromFile(const AFilename: string; AUseEmbeddedColorManagement: BOOL = False): TGPBitmap;
    class function FromStream(AStream: IStream; AUseEmbeddedColorManagement: BOOL = False): TGPBitmap;
    constructor Create(AWidth: Integer; AHeight: Integer; AStride: Integer; AFormat: TPixelFormat; AScan0: PByte);
      overload;
    constructor Create(AWidth: Integer; AHeight: Integer; AFormat: TPixelFormat = PixelFormat32bppARGB); overload;
    constructor Create(AWidth: Integer; AHeight: Integer; ATarget: TGPGraphics); overload;
    function Clone(const ARect: TGPRect; AFormat: TPixelFormat): TGPBitmap; overload;
    { a part of it; nil when GDI+ does not take the part or the format (GetLastStatus) }
    function Clone(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AFormat: TPixelFormat): TGPBitmap;
      overload;
    function Clone(const ARect: TGPRectF; AFormat: TPixelFormat): TGPBitmap; overload;
    function Clone(AX: Single; AY: Single; AWidth: Single; AHeight: Single; AFormat: TPixelFormat): TGPBitmap; overload;
    function LockBits(const ARect: TGPRect; AFlags: UINT; AFormat: TPixelFormat;
      out ALockedBitmapData: TBitmapData): TStatus;
    function UnlockBits(var ALockedBitmapData: TBitmapData): TStatus;
    function GetPixel(AX: Integer; AY: Integer; out AColor: ARGB): TStatus;
    function SetPixel(AX: Integer; AY: Integer; AColor: ARGB): TStatus;
    function SetResolution(AXdpi: Single; AYdpi: Single): TStatus;
    constructor Create(const AGdiBitmapInfo: TBitmapInfo; AGdiBitmapData: Pointer); overload;
    constructor Create(AHbm: HBITMAP; AHpal: HPALETTE); overload;
    constructor Create(AHicon: HICON); overload;
    { ABitmapName: also MAKEINTRESOURCE(…) }
    constructor Create(AHInstance: HINST; ABitmapName: PWideChar); overload;
    constructor Create(AHInstance: HINST; const ABitmapName: string); overload;
    class function FromBITMAPINFO(const AGdiBitmapInfo: TBitmapInfo; AGdiBitmapData: Pointer): TGPBitmap;
    class function FromHBITMAP(AHbm: HBITMAP; AHpal: HPALETTE): TGPBitmap;
    class function FromHICON(AHicon: HICON): TGPBitmap;
    class function FromResource(AHInstance: HINST; ABitmapName: PWideChar): TGPBitmap; overload;
    class function FromResource(AHInstance: HINST; const ABitmapName: string): TGPBitmap; overload;
    function GetHBITMAP(AColorBackground: ARGB; out AHbmReturn: HBITMAP): TStatus;
    function GetHICON(out AHicon: HICON): TStatus;
  end;

  TGPMetafile = class(TGPImage)
  public
    constructor Create(AHWmf: HMETAFILE; const AWmfPlaceableFileHeader: TWmfPlaceableFileHeader;
      ADeleteWmf: BOOL = False); overload;
    { AHandle is an enhanced metafile, which stays the caller's, or a device context to record for. Delphi tells the
      two apart by their types; here they are the same type, so the handle itself is asked }
    constructor Create(AHandle: HDC); overload;
    constructor Create(AHEmf: HENHMETAFILE; ADeleteEmf: BOOL); overload;
    constructor Create(const AFilename: string); overload;
    constructor Create(const AFilename: string; const AWmfPlaceableFileHeader: TWmfPlaceableFileHeader); overload;
    constructor Create(AStream: IStream); overload;
    constructor Create(AReferenceHdc: HDC; AType: TEmfType; const ADescription: string = ''); overload;
    constructor Create(AReferenceHdc: HDC; const AFrameRect: TGPRectF;
      AFrameUnit: TMetafileFrameUnit = MetafileFrameUnitGdi; AType: TEmfType = EmfTypeEmfPlusDual;
      const ADescription: string = ''); overload;
    constructor Create(AReferenceHdc: HDC; const AFrameRect: TGPRect;
      AFrameUnit: TMetafileFrameUnit = MetafileFrameUnitGdi; AType: TEmfType = EmfTypeEmfPlusDual;
      const ADescription: string = ''); overload;
    constructor Create(const AFileName: string; AReferenceHdc: HDC; AType: TEmfType = EmfTypeEmfPlusDual;
      const ADescription: string = ''); overload;
    constructor Create(const AFileName: string; AReferenceHdc: HDC; const AFrameRect: TGPRectF;
      AFrameUnit: TMetafileFrameUnit = MetafileFrameUnitGdi; AType: TEmfType = EmfTypeEmfPlusDual;
      const ADescription: string = ''); overload;
    constructor Create(const AFileName: string; AReferenceHdc: HDC; const AFrameRect: TGPRect;
      AFrameUnit: TMetafileFrameUnit = MetafileFrameUnitGdi; AType: TEmfType = EmfTypeEmfPlusDual;
      const ADescription: string = ''); overload;
    constructor Create(AStream: IStream; AReferenceHdc: HDC; AType: TEmfType = EmfTypeEmfPlusDual;
      const ADescription: string = ''); overload;
    constructor Create(AStream: IStream; AReferenceHdc: HDC; const AFrameRect: TGPRectF;
      AFrameUnit: TMetafileFrameUnit = MetafileFrameUnitGdi; AType: TEmfType = EmfTypeEmfPlusDual;
      const ADescription: string = ''); overload;
    constructor Create(AStream: IStream; AReferenceHdc: HDC; const AFrameRect: TGPRect;
      AFrameUnit: TMetafileFrameUnit = MetafileFrameUnitGdi; AType: TEmfType = EmfTypeEmfPlusDual;
      const ADescription: string = ''); overload;
    class function GetMetafileHeader(AHWmf: HMETAFILE; const AWmfPlaceableFileHeader: TWmfPlaceableFileHeader;
      AHeader: TMetafileHeader): TStatus; overload;
    class function GetMetafileHeader(AHEmf: HENHMETAFILE; AHeader: TMetafileHeader): TStatus; overload;
    class function GetMetafileHeader(const AFilename: string; AHeader: TMetafileHeader): TStatus; overload;
    class function GetMetafileHeader(AStream: IStream; AHeader: TMetafileHeader): TStatus; overload;
    function GetMetafileHeader(AHeader: TMetafileHeader): TStatus; overload;
    function GetHENHMETAFILE: HENHMETAFILE;
    function PlayRecord(ARecordType: TEmfPlusRecordType; AFlags: UINT; ADataSize: UINT; AData: PByte): TStatus;
    function SetDownLevelRasterizationLimit(AMetafileRasterizationLimitDpi: UINT): TStatus;
    function GetDownLevelRasterizationLimit: UINT;
    class function EmfToWmfBits(AHemf: HENHMETAFILE; ACbData16: UINT; APData16: PByte;
      AIMapMode: Integer = MM_ANISOTROPIC; AEFlags: TEmfToWmfBitsFlags = EmfToWmfBitsFlagsDefault): UINT;
  end;

  { a bitmap in the format of the device it is drawn on }
  TGPCachedBitmap = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativeCachedBitmap: Pointer read FNative write FNative;
  public
    constructor Create(ABitmap: TGPBitmap; AGraphics: TGPGraphics); overload;
  end;

  { what fills: one of the classes below }
  TGPBrush = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativeBrush: Pointer read FNative write FNative;
  public
    function Clone: TGPBrush;
    function GetType: TBrushType;
  end;

  TGPSolidBrush = class(TGPBrush)
  public
    constructor Create(AColor: ARGB); overload;
    function GetColor(out AColor: ARGB): TStatus;
    function SetColor(AColor: ARGB): TStatus;
  end;

  TGPTextureBrush = class(TGPBrush)
  public
    constructor Create(AImage: TGPImage; AWrapMode: TWrapMode = WrapModeTile); overload;
    constructor Create(AImage: TGPImage; AWrapMode: TWrapMode; const ADstRect: TGPRectF); overload;
    constructor Create(AImage: TGPImage; const ADstRect: TGPRectF; AImageAttributes: TGPImageAttributes = nil);
      overload;
    constructor Create(AImage: TGPImage; const ADstRect: TGPRect; AImageAttributes: TGPImageAttributes = nil); overload;
    constructor Create(AImage: TGPImage; AWrapMode: TWrapMode; const ADstRect: TGPRect); overload;
    constructor Create(AImage: TGPImage; AWrapMode: TWrapMode; ADstX: Single; ADstY: Single; ADstWidth: Single;
      ADstHeight: Single); overload;
    constructor Create(AImage: TGPImage; AWrapMode: TWrapMode; ADstX: Integer; ADstY: Integer; ADstWidth: Integer;
      ADstHeight: Integer); overload;
    function SetTransform(AMatrix: TGPMatrix): TStatus;
    function GetTransform(AMatrix: TGPMatrix): TStatus;
    function ResetTransform: TStatus;
    function MultiplyTransform(AMatrix: TGPMatrix; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function TranslateTransform(ADx: Single; ADy: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function ScaleTransform(ASx: Single; ASy: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function RotateTransform(AAngle: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function SetWrapMode(AWrapMode: TWrapMode): TStatus;
    function GetWrapMode: TWrapMode;
    function GetImage: TGPImage;
  end;

  TGPLinearGradientBrush = class(TGPBrush)
  public
    constructor Create(const APoint1: TGPPointF; const APoint2: TGPPointF; AColor1: ARGB; AColor2: ARGB); overload;
    constructor Create(const APoint1: TGPPoint; const APoint2: TGPPoint; AColor1: ARGB; AColor2: ARGB); overload;
    constructor Create(const ARect: TGPRectF; AColor1: ARGB; AColor2: ARGB; AMode: TLinearGradientMode); overload;
    constructor Create(const ARect: TGPRect; AColor1: ARGB; AColor2: ARGB; AMode: TLinearGradientMode); overload;
    constructor Create(const ARect: TGPRectF; AColor1: ARGB; AColor2: ARGB; AAngle: Single;
      AIsAngleScalable: BOOL = False); overload;
    constructor Create(const ARect: TGPRect; AColor1: ARGB; AColor2: ARGB; AAngle: Single;
      AIsAngleScalable: BOOL = False); overload;
    function SetLinearColors(AColor1: ARGB; AColor2: ARGB): TStatus;
    function GetLinearColors(out AColor1, AColor2: TGPColor): TStatus;
    function GetRectangle(out ARect: TGPRectF): TStatus; overload;
    function GetRectangle(out ARect: TGPRect): TStatus; overload;
    function SetGammaCorrection(AUseGammaCorrection: BOOL): TStatus;
    function GetGammaCorrection: BOOL;
    function GetBlendCount: Integer;
    function SetBlend(ABlendFactors: PSingle; ABlendPositions: PSingle; ACount: Integer): TStatus;
    function GetBlend(ABlendFactors: PSingle; ABlendPositions: PSingle; ACount: Integer): TStatus;
    function GetInterpolationColorCount: Integer;
    function SetInterpolationColors(APresetColors: PGPColor; ABlendPositions: PSingle; ACount: Integer): TStatus;
    function GetInterpolationColors(APresetColors: PGPColor; ABlendPositions: PSingle; ACount: Integer): TStatus;
    function SetBlendBellShape(AFocus: Single; AScale: Single = 1.0): TStatus;
    function SetBlendTriangularShape(AFocus: Single; AScale: Single = 1.0): TStatus;
    function SetTransform(AMatrix: TGPMatrix): TStatus;
    function GetTransform(AMatrix: TGPMatrix): TStatus;
    function ResetTransform: TStatus;
    function MultiplyTransform(AMatrix: TGPMatrix; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function TranslateTransform(ADx: Single; ADy: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function ScaleTransform(ASx: Single; ASy: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function RotateTransform(AAngle: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function SetWrapMode(AWrapMode: TWrapMode): TStatus;
    function GetWrapMode: TWrapMode;
  end;

  TGPHatchBrush = class(TGPBrush)
  public
    constructor Create(AHatchStyle: THatchStyle; AForeColor: ARGB; ABackColor: ARGB = aclBlack); overload;
    function GetHatchStyle: THatchStyle;
    function GetForegroundColor(out AColor: ARGB): TStatus;
    function GetBackgroundColor(out AColor: ARGB): TStatus;
  end;

  TGPGraphicsPath = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativePath: Pointer read FNative write FNative;
  public
    constructor Create(AFillMode: TFillMode = FillModeAlternate); overload;
    constructor Create(APoints: PGPPointF; ATypes: PByte; ACount: Integer; AFillMode: TFillMode = FillModeAlternate);
      overload;
    constructor Create(APoints: PGPPoint; ATypes: PByte; ACount: Integer; AFillMode: TFillMode = FillModeAlternate);
      overload;
    function Clone: TGPGraphicsPath;
    function Reset: TStatus;
    function GetFillMode: TFillMode;
    function SetFillMode(AFillmode: TFillMode): TStatus;
    function GetPathData(APathData: TPathData): TStatus;
    function StartFigure: TStatus;
    function CloseFigure: TStatus;
    function CloseAllFigures: TStatus;
    function SetMarker: TStatus;
    function ClearMarkers: TStatus;
    function Reverse: TStatus;
    function GetLastPoint(out ALastPoint: TGPPointF): TStatus;
    function AddLine(const APt1: TGPPointF; const APt2: TGPPointF): TStatus; overload;
    function AddLine(AX1: Single; AY1: Single; AX2: Single; AY2: Single): TStatus; overload;
    function AddLines(APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function AddLine(const APt1: TGPPoint; const APt2: TGPPoint): TStatus; overload;
    function AddLine(AX1: Integer; AY1: Integer; AX2: Integer; AY2: Integer): TStatus; overload;
    function AddLines(APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function AddArc(const ARect: TGPRectF; AStartAngle: Single; ASweepAngle: Single): TStatus; overload;
    function AddArc(AX: Single; AY: Single; AWidth: Single; AHeight: Single; AStartAngle: Single;
      ASweepAngle: Single): TStatus; overload;
    function AddArc(const ARect: TGPRect; AStartAngle: Single; ASweepAngle: Single): TStatus; overload;
    function AddArc(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AStartAngle: Single;
      ASweepAngle: Single): TStatus; overload;
    function AddBezier(const APt1: TGPPointF; const APt2: TGPPointF; const APt3: TGPPointF;
      const APt4: TGPPointF): TStatus; overload;
    function AddBezier(AX1: Single; AY1: Single; AX2: Single; AY2: Single; AX3: Single; AY3: Single; AX4: Single;
      AY4: Single): TStatus; overload;
    function AddBeziers(APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function AddBezier(const APt1: TGPPoint; const APt2: TGPPoint; const APt3: TGPPoint;
      const APt4: TGPPoint): TStatus; overload;
    function AddBezier(AX1: Integer; AY1: Integer; AX2: Integer; AY2: Integer; AX3: Integer; AY3: Integer;
      AX4: Integer; AY4: Integer): TStatus; overload;
    function AddBeziers(APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function AddCurve(APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function AddCurve(APoints: PGPPointF; ACount: Integer; ATension: Single): TStatus; overload;
    function AddCurve(APoints: PGPPointF; ACount: Integer; AOffset: Integer; ANumberOfSegments: Integer;
      ATension: Single): TStatus; overload;
    function AddCurve(APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function AddCurve(APoints: PGPPoint; ACount: Integer; ATension: Single): TStatus; overload;
    function AddCurve(APoints: PGPPoint; ACount: Integer; AOffset: Integer; ANumberOfSegments: Integer;
      ATension: Single): TStatus; overload;
    function AddClosedCurve(APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function AddClosedCurve(APoints: PGPPointF; ACount: Integer; ATension: Single): TStatus; overload;
    function AddClosedCurve(APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function AddClosedCurve(APoints: PGPPoint; ACount: Integer; ATension: Single): TStatus; overload;
    function AddRectangle(const ARect: TGPRectF): TStatus; overload;
    function AddRectangles(ARects: PGPRectF; ACount: Integer): TStatus; overload;
    function AddRectangle(const ARect: TGPRect): TStatus; overload;
    function AddRectangles(ARects: PGPRect; ACount: Integer): TStatus; overload;
    function AddEllipse(const ARect: TGPRectF): TStatus; overload;
    function AddEllipse(AX: Single; AY: Single; AWidth: Single; AHeight: Single): TStatus; overload;
    function AddEllipse(const ARect: TGPRect): TStatus; overload;
    function AddEllipse(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): TStatus; overload;
    function AddPie(const ARect: TGPRectF; AStartAngle: Single; ASweepAngle: Single): TStatus; overload;
    function AddPie(AX: Single; AY: Single; AWidth: Single; AHeight: Single; AStartAngle: Single;
      ASweepAngle: Single): TStatus; overload;
    function AddPie(const ARect: TGPRect; AStartAngle: Single; ASweepAngle: Single): TStatus; overload;
    function AddPie(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AStartAngle: Single;
      ASweepAngle: Single): TStatus; overload;
    function AddPolygon(APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function AddPolygon(APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function AddPath(AAddingPath: TGPGraphicsPath; AConnect: BOOL): TStatus;
    function AddString(const AString: string; ALength: Integer; AFamily: TGPFontFamily; AStyle: Integer;
      AEmSize: Single; const AOrigin: TGPPointF; AFormat: TGPStringFormat): TStatus; overload;
    function AddString(const AString: string; ALength: Integer; AFamily: TGPFontFamily; AStyle: Integer;
      AEmSize: Single; const ALayoutRect: TGPRectF; AFormat: TGPStringFormat): TStatus; overload;
    function AddString(const AString: string; ALength: Integer; AFamily: TGPFontFamily; AStyle: Integer;
      AEmSize: Single; const AOrigin: TGPPoint; AFormat: TGPStringFormat): TStatus; overload;
    function AddString(const AString: string; ALength: Integer; AFamily: TGPFontFamily; AStyle: Integer;
      AEmSize: Single; const ALayoutRect: TGPRect; AFormat: TGPStringFormat): TStatus; overload;
    function Transform(AMatrix: TGPMatrix): TStatus;
    function GetBounds(out ABounds: TGPRectF; AMatrix: TGPMatrix = nil; APen: TGPPen = nil): TStatus; overload;
    function GetBounds(out ABounds: TGPRect; AMatrix: TGPMatrix = nil; APen: TGPPen = nil): TStatus; overload;
    function Flatten(AMatrix: TGPMatrix = nil; AFlatness: Single = FlatnessDefault): TStatus;
    function Widen(APen: TGPPen; AMatrix: TGPMatrix = nil; AFlatness: Single = FlatnessDefault): TStatus;
    function Outline(AMatrix: TGPMatrix = nil; AFlatness: Single = FlatnessDefault): TStatus;
    function Warp(ADestPoints: PGPPointF; ACount: Integer; const ASrcRect: TGPRectF; AMatrix: TGPMatrix = nil;
      AWarpMode: TWarpMode = WarpModePerspective; AFlatness: Single = FlatnessDefault): TStatus;
    function GetPointCount: Integer;
    function GetPathTypes(ATypes: PByte; ACount: Integer): TStatus;
    function GetPathPoints(APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function GetPathPoints(APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function IsVisible(const APoint: TGPPointF; AG: TGPGraphics = nil): BOOL; overload;
    function IsVisible(AX: Single; AY: Single; AG: TGPGraphics = nil): BOOL; overload;
    function IsVisible(const APoint: TGPPoint; AG: TGPGraphics = nil): BOOL; overload;
    function IsVisible(AX: Integer; AY: Integer; AG: TGPGraphics = nil): BOOL; overload;
    function IsOutlineVisible(const APoint: TGPPointF; APen: TGPPen; AG: TGPGraphics = nil): BOOL; overload;
    function IsOutlineVisible(AX: Single; AY: Single; APen: TGPPen; AG: TGPGraphics = nil): BOOL; overload;
    function IsOutlineVisible(const APoint: TGPPoint; APen: TGPPen; AG: TGPGraphics = nil): BOOL; overload;
    function IsOutlineVisible(AX: Integer; AY: Integer; APen: TGPPen; AG: TGPGraphics = nil): BOOL; overload;
  end;

  TGPCustomLineCap = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativeCap: Pointer read FNative write FNative;
  public
    constructor Create(AFillPath: TGPGraphicsPath; AStrokePath: TGPGraphicsPath; ABaseCap: TLineCap = LineCapFlat;
      ABaseInset: Single = 0); overload;
    function Clone: TGPCustomLineCap;
    function SetStrokeCap(AStrokeCap: TLineCap): TStatus;
    function SetStrokeCaps(AStartCap: TLineCap; AEndCap: TLineCap): TStatus;
    function GetStrokeCaps(out AStartCap: TLineCap; out AEndCap: TLineCap): TStatus;
    function SetStrokeJoin(ALineJoin: TLineJoin): TStatus;
    function GetStrokeJoin: TLineJoin;
    function SetBaseCap(ABaseCap: TLineCap): TStatus;
    function GetBaseCap: TLineCap;
    function SetBaseInset(AInset: Single): TStatus;
    function GetBaseInset: Single;
    function SetWidthScale(AWidthScale: Single): TStatus;
    function GetWidthScale: Single;
  end;

  TGPAdjustableArrowCap = class(TGPCustomLineCap)
  public
    constructor Create(AHeight: Single; AWidth: Single; AIsFilled: BOOL = True); overload;
    function SetHeight(AHeight: Single): TStatus;
    function GetHeight: Single;
    function SetWidth(AWidth: Single): TStatus;
    function GetWidth: Single;
    function SetMiddleInset(AMiddleInset: Single): TStatus;
    function GetMiddleInset: Single;
    function SetFillState(AIsFilled: BOOL): TStatus;
    function IsFilled: BOOL;
  end;

  TGPPathGradientBrush = class(TGPBrush)
  public
    constructor Create(APoints: PGPPointF; ACount: Integer; AWrapMode: TWrapMode = WrapModeClamp); overload;
    constructor Create(APoints: PGPPoint; ACount: Integer; AWrapMode: TWrapMode = WrapModeClamp); overload;
    constructor Create(APath: TGPGraphicsPath); overload;
    function GetCenterColor(out AColor: ARGB): TStatus;
    function SetCenterColor(AColor: ARGB): TStatus;
    function GetPointCount: Integer;
    function GetSurroundColorCount: Integer;
    function GetSurroundColors(AColors: PGPColor; var ACount: Integer): TStatus;
    function SetSurroundColors(AColors: PGPColor; var ACount: Integer): TStatus;
    function GetGraphicsPath(APath: TGPGraphicsPath): TStatus;
    function SetGraphicsPath(APath: TGPGraphicsPath): TStatus;
    function GetCenterPoint(out APoint: TGPPointF): TStatus; overload;
    function GetCenterPoint(out APoint: TGPPoint): TStatus; overload;
    function SetCenterPoint(const APoint: TGPPointF): TStatus; overload;
    function SetCenterPoint(const APoint: TGPPoint): TStatus; overload;
    function GetRectangle(out ARect: TGPRectF): TStatus; overload;
    function GetRectangle(out ARect: TGPRect): TStatus; overload;
    function SetGammaCorrection(AUseGammaCorrection: BOOL): TStatus;
    function GetGammaCorrection: BOOL;
    function GetBlendCount: Integer;
    function GetBlend(ABlendFactors: PSingle; ABlendPositions: PSingle; ACount: Integer): TStatus;
    function SetBlend(ABlendFactors: PSingle; ABlendPositions: PSingle; ACount: Integer): TStatus;
    function GetInterpolationColorCount: Integer;
    function SetInterpolationColors(APresetColors: PGPColor; ABlendPositions: PSingle; ACount: Integer): TStatus;
    function GetInterpolationColors(APresetColors: PGPColor; ABlendPositions: PSingle; ACount: Integer): TStatus;
    function SetBlendBellShape(AFocus: Single; AScale: Single = 1.0): TStatus;
    function SetBlendTriangularShape(AFocus: Single; AScale: Single = 1.0): TStatus;
    function GetTransform(AMatrix: TGPMatrix): TStatus;
    function SetTransform(AMatrix: TGPMatrix): TStatus;
    function ResetTransform: TStatus;
    function MultiplyTransform(AMatrix: TGPMatrix; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function TranslateTransform(ADx: Single; ADy: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function ScaleTransform(ASx: Single; ASy: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function RotateTransform(AAngle: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function GetFocusScales(out AXScale: Single; out AYScale: Single): TStatus;
    function SetFocusScales(AXScale: Single; AYScale: Single): TStatus;
    function GetWrapMode: TWrapMode;
    function SetWrapMode(AWrapMode: TWrapMode): TStatus;
  end;

  TGPGraphicsPathIterator = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativeIterator: Pointer read FNative write FNative;
  public
    constructor Create(APath: TGPGraphicsPath); overload;
    function NextSubpath(out AStartIndex: Integer; out AEndIndex: Integer; out AIsClosed: BOOL): Integer; overload;
    function NextSubpath(APath: TGPGraphicsPath; out AIsClosed: BOOL): Integer; overload;
    function NextPathType(out APathType: TPathPointType; out AStartIndex: Integer; out AEndIndex: Integer): Integer;
    function NextMarker(out AStartIndex: Integer; out AEndIndex: Integer): Integer; overload;
    function NextMarker(APath: TGPGraphicsPath): Integer; overload;
    function GetCount: Integer;
    function GetSubpathCount: Integer;
    function HasCurve: BOOL;
    procedure Rewind;
    function Enumerate(APoints: PGPPointF; ATypes: PByte; ACount: Integer): Integer;
    function CopyData(APoints: PGPPointF; ATypes: PByte; AStartIndex: Integer; AEndIndex: Integer): Integer;
  end;

  TGPPen = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativePen: Pointer read FNative write FNative;
  public
    constructor Create(AColor: ARGB; AWidth: Single = 1.0); overload;
    constructor Create(ABrush: TGPBrush; AWidth: Single = 1.0); overload;
    function Clone: TGPPen;
    function SetWidth(AWidth: Single): TStatus;
    function GetWidth: Single;
    function SetLineCap(AStartCap: TLineCap; AEndCap: TLineCap; ADashCap: TDashCap): TStatus;
    function SetStartCap(AStartCap: TLineCap): TStatus;
    function SetEndCap(AEndCap: TLineCap): TStatus;
    function SetDashCap(ADashCap: TDashCap): TStatus;
    function GetStartCap: TLineCap;
    function GetEndCap: TLineCap;
    function GetDashCap: TDashCap;
    function SetLineJoin(ALineJoin: TLineJoin): TStatus;
    function GetLineJoin: TLineJoin;
    function SetCustomStartCap(ACustomCap: TGPCustomLineCap): TStatus;
    { ACustomCap: an object of the caller, which becomes a copy of the cap }
    function GetCustomStartCap(ACustomCap: TGPCustomLineCap): TStatus;
    function SetCustomEndCap(ACustomCap: TGPCustomLineCap): TStatus;
    function GetCustomEndCap(ACustomCap: TGPCustomLineCap): TStatus;
    function SetMiterLimit(AMiterLimit: Single): TStatus;
    function GetMiterLimit: Single;
    function SetAlignment(APenAlignment: TPenAlignment): TStatus;
    function GetAlignment: TPenAlignment;
    function SetTransform(AMatrix: TGPMatrix): TStatus;
    function GetTransform(AMatrix: TGPMatrix): TStatus;
    function ResetTransform: TStatus;
    function MultiplyTransform(AMatrix: TGPMatrix; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function TranslateTransform(ADx: Single; ADy: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function ScaleTransform(ASx: Single; ASy: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function RotateTransform(AAngle: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function GetPenType: TPenType;
    function SetColor(AColor: ARGB): TStatus;
    function SetBrush(ABrush: TGPBrush): TStatus;
    function GetColor(out AColor: ARGB): TStatus;
    { a copy, for the caller to free }
    function GetBrush: TGPBrush;
    function GetDashStyle: TDashStyle;
    function SetDashStyle(ADashStyle: TDashStyle): TStatus;
    function GetDashOffset: Single;
    function SetDashOffset(ADashOffset: Single): TStatus;
    function SetDashPattern(ADashArray: PSingle; ACount: Integer): TStatus;
    function GetDashPatternCount: Integer;
    function GetDashPattern(ADashArray: PSingle; ACount: Integer): TStatus;
    function SetCompoundArray(ACompoundArray: PSingle; ACount: Integer): TStatus;
    function GetCompoundArrayCount: Integer;
    function GetCompoundArray(ACompoundArray: PSingle; ACount: Integer): TStatus;
  end;

  TGPGraphics = class(TGdiplusBase)
  protected
    procedure DeleteNative; override;
    property nativeGraphics: Pointer read FNative write FNative;
  public
    class function FromHDC(AHdc: HDC): TGPGraphics; overload;
    class function FromHDC(AHdc: HDC; AHdevice: THandle): TGPGraphics; overload;
    class function FromHWND(AHwnd: HWND; AIcm: BOOL = False): TGPGraphics;
    class function FromImage(AImage: TGPImage): TGPGraphics;
    constructor Create(AHdc: HDC); overload;
    constructor Create(AHdc: HDC; AHdevice: THandle); overload;
    { a window: AIcm always given, for TGPGraphics.Create(a handle) takes the handle for a device context }
    constructor Create(AHwnd: HWND; AIcm: BOOL); overload;
    constructor Create(AImage: TGPImage); overload;
    procedure Flush(AIntention: TFlushIntention = FlushIntentionFlush);
    function GetHDC: HDC;
    procedure ReleaseHDC(AHdc: HDC);
    function SetRenderingOrigin(AX: Integer; AY: Integer): TStatus;
    function GetRenderingOrigin(out AX: Integer; out AY: Integer): TStatus;
    function SetCompositingMode(ACompositingMode: TCompositingMode): TStatus;
    function GetCompositingMode: TCompositingMode;
    function SetCompositingQuality(ACompositingQuality: TCompositingQuality): TStatus;
    function GetCompositingQuality: TCompositingQuality;
    function SetTextRenderingHint(ANewMode: TTextRenderingHint): TStatus;
    function GetTextRenderingHint: TTextRenderingHint;
    function SetTextContrast(AContrast: UINT): TStatus;
    function GetTextContrast: UINT;
    function GetInterpolationMode: TInterpolationMode;
    function SetInterpolationMode(AInterpolationMode: TInterpolationMode): TStatus;
    function GetSmoothingMode: TSmoothingMode;
    function SetSmoothingMode(ASmoothingMode: TSmoothingMode): TStatus;
    function GetPixelOffsetMode: TPixelOffsetMode;
    function SetPixelOffsetMode(APixelOffsetMode: TPixelOffsetMode): TStatus;
    function SetTransform(AMatrix: TGPMatrix): TStatus;
    function ResetTransform: TStatus;
    function MultiplyTransform(AMatrix: TGPMatrix; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function TranslateTransform(ADx: Single; ADy: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function ScaleTransform(ASx: Single; ASy: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function RotateTransform(AAngle: Single; AOrder: TMatrixOrder = MatrixOrderPrepend): TStatus;
    function GetTransform(AMatrix: TGPMatrix): TStatus;
    function SetPageUnit(AUnit: TUnit): TStatus;
    function SetPageScale(AScale: Single): TStatus;
    function GetPageUnit: TUnit;
    function GetPageScale: Single;
    function GetDpiX: Single;
    function GetDpiY: Single;
    function TransformPoints(ADestSpace: TCoordinateSpace; ASrcSpace: TCoordinateSpace; APts: PGPPointF;
      ACount: Integer): TStatus; overload;
    function TransformPoints(ADestSpace: TCoordinateSpace; ASrcSpace: TCoordinateSpace; APts: PGPPoint;
      ACount: Integer): TStatus; overload;
    function GetNearestColor(var AColor: ARGB): TStatus;
    function DrawLine(APen: TGPPen; AX1: Single; AY1: Single; AX2: Single; AY2: Single): TStatus; overload;
    function DrawLine(APen: TGPPen; const APt1: TGPPointF; const APt2: TGPPointF): TStatus; overload;
    function DrawLines(APen: TGPPen; APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function DrawLine(APen: TGPPen; AX1: Integer; AY1: Integer; AX2: Integer; AY2: Integer): TStatus; overload;
    function DrawLine(APen: TGPPen; const APt1: TGPPoint; const APt2: TGPPoint): TStatus; overload;
    function DrawLines(APen: TGPPen; APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function DrawArc(APen: TGPPen; AX: Single; AY: Single; AWidth: Single; AHeight: Single; AStartAngle: Single;
      ASweepAngle: Single): TStatus; overload;
    function DrawArc(APen: TGPPen; const ARect: TGPRectF; AStartAngle: Single; ASweepAngle: Single): TStatus; overload;
    function DrawArc(APen: TGPPen; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AStartAngle: Single;
      ASweepAngle: Single): TStatus; overload;
    function DrawArc(APen: TGPPen; const ARect: TGPRect; AStartAngle: Single; ASweepAngle: Single): TStatus; overload;
    function DrawBezier(APen: TGPPen; AX1: Single; AY1: Single; AX2: Single; AY2: Single; AX3: Single; AY3: Single;
      AX4: Single; AY4: Single): TStatus; overload;
    function DrawBezier(APen: TGPPen; const APt1: TGPPointF; const APt2: TGPPointF; const APt3: TGPPointF;
      const APt4: TGPPointF): TStatus; overload;
    function DrawBeziers(APen: TGPPen; APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function DrawBezier(APen: TGPPen; AX1: Integer; AY1: Integer; AX2: Integer; AY2: Integer; AX3: Integer;
      AY3: Integer; AX4: Integer; AY4: Integer): TStatus; overload;
    function DrawBezier(APen: TGPPen; const APt1: TGPPoint; const APt2: TGPPoint; const APt3: TGPPoint;
      const APt4: TGPPoint): TStatus; overload;
    function DrawBeziers(APen: TGPPen; APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function DrawRectangle(APen: TGPPen; const ARect: TGPRectF): TStatus; overload;
    function DrawRectangle(APen: TGPPen; AX: Single; AY: Single; AWidth: Single; AHeight: Single): TStatus; overload;
    function DrawRectangles(APen: TGPPen; ARects: PGPRectF; ACount: Integer): TStatus; overload;
    function DrawRectangle(APen: TGPPen; const ARect: TGPRect): TStatus; overload;
    function DrawRectangle(APen: TGPPen; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): TStatus;
      overload;
    function DrawRectangles(APen: TGPPen; ARects: PGPRect; ACount: Integer): TStatus; overload;
    function DrawEllipse(APen: TGPPen; const ARect: TGPRectF): TStatus; overload;
    function DrawEllipse(APen: TGPPen; AX: Single; AY: Single; AWidth: Single; AHeight: Single): TStatus; overload;
    function DrawEllipse(APen: TGPPen; const ARect: TGPRect): TStatus; overload;
    function DrawEllipse(APen: TGPPen; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): TStatus; overload;
    function DrawPie(APen: TGPPen; const ARect: TGPRectF; AStartAngle: Single; ASweepAngle: Single): TStatus; overload;
    function DrawPie(APen: TGPPen; AX: Single; AY: Single; AWidth: Single; AHeight: Single; AStartAngle: Single;
      ASweepAngle: Single): TStatus; overload;
    function DrawPie(APen: TGPPen; const ARect: TGPRect; AStartAngle: Single; ASweepAngle: Single): TStatus; overload;
    function DrawPie(APen: TGPPen; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AStartAngle: Single;
      ASweepAngle: Single): TStatus; overload;
    function DrawPolygon(APen: TGPPen; APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function DrawPolygon(APen: TGPPen; APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function DrawPath(APen: TGPPen; APath: TGPGraphicsPath): TStatus;
    function DrawCurve(APen: TGPPen; APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function DrawCurve(APen: TGPPen; APoints: PGPPointF; ACount: Integer; ATension: Single): TStatus; overload;
    function DrawCurve(APen: TGPPen; APoints: PGPPointF; ACount: Integer; AOffset: Integer;
      ANumberOfSegments: Integer; ATension: Single = 0.5): TStatus; overload;
    function DrawCurve(APen: TGPPen; APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function DrawCurve(APen: TGPPen; APoints: PGPPoint; ACount: Integer; ATension: Single): TStatus; overload;
    function DrawCurve(APen: TGPPen; APoints: PGPPoint; ACount: Integer; AOffset: Integer; ANumberOfSegments: Integer;
      ATension: Single = 0.5): TStatus; overload;
    function DrawClosedCurve(APen: TGPPen; APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function DrawClosedCurve(APen: TGPPen; APoints: PGPPointF; ACount: Integer; ATension: Single): TStatus; overload;
    function DrawClosedCurve(APen: TGPPen; APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function DrawClosedCurve(APen: TGPPen; APoints: PGPPoint; ACount: Integer; ATension: Single): TStatus; overload;
    function Clear(AColor: ARGB): TStatus;
    function FillRectangle(ABrush: TGPBrush; const ARect: TGPRectF): TStatus; overload;
    function FillRectangle(ABrush: TGPBrush; AX: Single; AY: Single; AWidth: Single; AHeight: Single): TStatus;
      overload;
    function FillRectangles(ABrush: TGPBrush; ARects: PGPRectF; ACount: Integer): TStatus; overload;
    function FillRectangle(ABrush: TGPBrush; const ARect: TGPRect): TStatus; overload;
    function FillRectangle(ABrush: TGPBrush; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): TStatus;
      overload;
    function FillRectangles(ABrush: TGPBrush; ARects: PGPRect; ACount: Integer): TStatus; overload;
    function FillPolygon(ABrush: TGPBrush; APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function FillPolygon(ABrush: TGPBrush; APoints: PGPPointF; ACount: Integer; AFillMode: TFillMode): TStatus;
      overload;
    function FillPolygon(ABrush: TGPBrush; APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function FillPolygon(ABrush: TGPBrush; APoints: PGPPoint; ACount: Integer; AFillMode: TFillMode): TStatus; overload;
    function FillEllipse(ABrush: TGPBrush; const ARect: TGPRectF): TStatus; overload;
    function FillEllipse(ABrush: TGPBrush; AX: Single; AY: Single; AWidth: Single; AHeight: Single): TStatus; overload;
    function FillEllipse(ABrush: TGPBrush; const ARect: TGPRect): TStatus; overload;
    function FillEllipse(ABrush: TGPBrush; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): TStatus;
      overload;
    function FillPie(ABrush: TGPBrush; const ARect: TGPRectF; AStartAngle: Single; ASweepAngle: Single): TStatus;
      overload;
    function FillPie(ABrush: TGPBrush; AX: Single; AY: Single; AWidth: Single; AHeight: Single; AStartAngle: Single;
      ASweepAngle: Single): TStatus; overload;
    function FillPie(ABrush: TGPBrush; const ARect: TGPRect; AStartAngle: Single; ASweepAngle: Single): TStatus;
      overload;
    function FillPie(ABrush: TGPBrush; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer;
      AStartAngle: Single; ASweepAngle: Single): TStatus; overload;
    function FillPath(ABrush: TGPBrush; APath: TGPGraphicsPath): TStatus;
    function FillClosedCurve(ABrush: TGPBrush; APoints: PGPPointF; ACount: Integer): TStatus; overload;
    function FillClosedCurve(ABrush: TGPBrush; APoints: PGPPointF; ACount: Integer; AFillMode: TFillMode;
      ATension: Single = 0.5): TStatus; overload;
    function FillClosedCurve(ABrush: TGPBrush; APoints: PGPPoint; ACount: Integer): TStatus; overload;
    function FillClosedCurve(ABrush: TGPBrush; APoints: PGPPoint; ACount: Integer; AFillMode: TFillMode;
      ATension: Single = 0.5): TStatus; overload;
    function FillRegion(ABrush: TGPBrush; ARegion: TGPRegion): TStatus;
    function DrawString(const AString: string; ALength: Integer; AFont: TGPFont; const ALayoutRect: TGPRectF;
      AStringFormat: TGPStringFormat; ABrush: TGPBrush): TStatus; overload;
    function DrawString(const AString: string; ALength: Integer; AFont: TGPFont; const AOrigin: TGPPointF;
      ABrush: TGPBrush): TStatus; overload;
    function DrawString(const AString: string; ALength: Integer; AFont: TGPFont; const AOrigin: TGPPointF;
      AStringFormat: TGPStringFormat; ABrush: TGPBrush): TStatus; overload;
    function MeasureString(const AString: string; ALength: Integer; AFont: TGPFont; const ALayoutRect: TGPRectF;
      AStringFormat: TGPStringFormat; out ABoundingBox: TGPRectF; ACodepointsFitted: PInteger = nil;
      ALinesFilled: PInteger = nil): TStatus; overload;
    function MeasureString(const AString: string; ALength: Integer; AFont: TGPFont; const ALayoutRectSize: TGPSizeF;
      AStringFormat: TGPStringFormat; out ASize: TGPSizeF; ACodepointsFitted: PInteger = nil;
      ALinesFilled: PInteger = nil): TStatus; overload;
    function MeasureString(const AString: string; ALength: Integer; AFont: TGPFont; const AOrigin: TGPPointF;
      AStringFormat: TGPStringFormat; out ABoundingBox: TGPRectF): TStatus; overload;
    function MeasureString(const AString: string; ALength: Integer; AFont: TGPFont; const ALayoutRect: TGPRectF;
      out ABoundingBox: TGPRectF): TStatus; overload;
    function MeasureString(const AString: string; ALength: Integer; AFont: TGPFont; const AOrigin: TGPPointF;
      out ABoundingBox: TGPRectF): TStatus; overload;
    { ARegions: objects of the caller, which become the areas of the ranges }
    function MeasureCharacterRanges(const AString: string; ALength: Integer; AFont: TGPFont;
      const ALayoutRect: TGPRectF; AStringFormat: TGPStringFormat; ARegionCount: Integer;
      const ARegions: array of TGPRegion): TStatus;
    function DrawDriverString(AText: PWord; ALength: Integer; AFont: TGPFont; ABrush: TGPBrush; APositions: PGPPointF;
      AFlags: Integer; AMatrix: TGPMatrix): TStatus;
    function MeasureDriverString(AText: PWord; ALength: Integer; AFont: TGPFont; APositions: PGPPointF;
      AFlags: Integer; AMatrix: TGPMatrix; out ABoundingBox: TGPRectF): TStatus;
    function DrawCachedBitmap(ACb: TGPCachedBitmap; AX: Integer; AY: Integer): TStatus;
    function DrawImage(AImage: TGPImage; const APoint: TGPPointF): TStatus; overload;
    function DrawImage(AImage: TGPImage; AX: Single; AY: Single): TStatus; overload;
    function DrawImage(AImage: TGPImage; const ARect: TGPRectF): TStatus; overload;
    function DrawImage(AImage: TGPImage; AX: Single; AY: Single; AWidth: Single; AHeight: Single): TStatus; overload;
    function DrawImage(AImage: TGPImage; const APoint: TGPPoint): TStatus; overload;
    function DrawImage(AImage: TGPImage; AX: Integer; AY: Integer): TStatus; overload;
    function DrawImage(AImage: TGPImage; const ARect: TGPRect): TStatus; overload;
    function DrawImage(AImage: TGPImage; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): TStatus;
      overload;
    function DrawImage(AImage: TGPImage; ADestPoints: PGPPointF; ACount: Integer): TStatus; overload;
    function DrawImage(AImage: TGPImage; ADestPoints: PGPPoint; ACount: Integer): TStatus; overload;
    function DrawImage(AImage: TGPImage; AX: Single; AY: Single; ASrcx: Single; ASrcy: Single; ASrcwidth: Single;
      ASrcheight: Single; ASrcUnit: TUnit): TStatus; overload;
    function DrawImage(AImage: TGPImage; const ADestRect: TGPRectF; ASrcx: Single; ASrcy: Single; ASrcwidth: Single;
      ASrcheight: Single; ASrcUnit: TUnit; AImageAttributes: TGPImageAttributes = nil;
      ACallback: DrawImageAbort = nil; ACallbackData: Pointer = nil): TStatus; overload;
    function DrawImage(AImage: TGPImage; ADestPoints: PGPPointF; ACount: Integer; ASrcx: Single; ASrcy: Single;
      ASrcwidth: Single; ASrcheight: Single; ASrcUnit: TUnit; AImageAttributes: TGPImageAttributes = nil;
      ACallback: DrawImageAbort = nil; ACallbackData: Pointer = nil): TStatus; overload;
    function DrawImage(AImage: TGPImage; AX: Integer; AY: Integer; ASrcx: Integer; ASrcy: Integer; ASrcwidth: Integer;
      ASrcheight: Integer; ASrcUnit: TUnit): TStatus; overload;
    function DrawImage(AImage: TGPImage; const ADestRect: TGPRect; ASrcx: Integer; ASrcy: Integer; ASrcwidth: Integer;
      ASrcheight: Integer; ASrcUnit: TUnit; AImageAttributes: TGPImageAttributes = nil;
      ACallback: DrawImageAbort = nil; ACallbackData: Pointer = nil): TStatus; overload;
    function DrawImage(AImage: TGPImage; ADestPoints: PGPPoint; ACount: Integer; ASrcx: Integer; ASrcy: Integer;
      ASrcwidth: Integer; ASrcheight: Integer; ASrcUnit: TUnit; AImageAttributes: TGPImageAttributes = nil;
      ACallback: DrawImageAbort = nil; ACallbackData: Pointer = nil): TStatus; overload;
    function EnumerateMetafile(AMetafile: TGPMetafile; const ADestPoint: TGPPointF; ACallback: EnumerateMetafileProc;
      ACallbackData: Pointer = nil; AImageAttributes: TGPImageAttributes = nil): TStatus; overload;
    function EnumerateMetafile(AMetafile: TGPMetafile; const ADestPoint: TGPPoint; ACallback: EnumerateMetafileProc;
      ACallbackData: Pointer = nil; AImageAttributes: TGPImageAttributes = nil): TStatus; overload;
    function EnumerateMetafile(AMetafile: TGPMetafile; const ADestRect: TGPRectF; ACallback: EnumerateMetafileProc;
      ACallbackData: Pointer = nil; AImageAttributes: TGPImageAttributes = nil): TStatus; overload;
    function EnumerateMetafile(AMetafile: TGPMetafile; const ADestRect: TGPRect; ACallback: EnumerateMetafileProc;
      ACallbackData: Pointer = nil; AImageAttributes: TGPImageAttributes = nil): TStatus; overload;
    function EnumerateMetafile(AMetafile: TGPMetafile; ADestPoints: PGPPointF; ACount: Integer;
      ACallback: EnumerateMetafileProc; ACallbackData: Pointer = nil;
      AImageAttributes: TGPImageAttributes = nil): TStatus; overload;
    function EnumerateMetafile(AMetafile: TGPMetafile; ADestPoints: PGPPoint; ACount: Integer;
      ACallback: EnumerateMetafileProc; ACallbackData: Pointer = nil;
      AImageAttributes: TGPImageAttributes = nil): TStatus; overload;
    function EnumerateMetafile(AMetafile: TGPMetafile; const ADestPoint: TGPPointF; const ASrcRect: TGPRectF;
      ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer = nil;
      AImageAttributes: TGPImageAttributes = nil): TStatus; overload;
    function EnumerateMetafile(AMetafile: TGPMetafile; const ADestPoint: TGPPoint; const ASrcRect: TGPRect;
      ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer = nil;
      AImageAttributes: TGPImageAttributes = nil): TStatus; overload;
    function EnumerateMetafile(AMetafile: TGPMetafile; const ADestRect: TGPRectF; const ASrcRect: TGPRectF;
      ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer = nil;
      AImageAttributes: TGPImageAttributes = nil): TStatus; overload;
    function EnumerateMetafile(AMetafile: TGPMetafile; const ADestRect: TGPRect; const ASrcRect: TGPRect;
      ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer = nil;
      AImageAttributes: TGPImageAttributes = nil): TStatus; overload;
    function EnumerateMetafile(AMetafile: TGPMetafile; ADestPoints: PGPPointF; ACount: Integer;
      const ASrcRect: TGPRectF; ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer = nil;
      AImageAttributes: TGPImageAttributes = nil): TStatus; overload;
    function EnumerateMetafile(AMetafile: TGPMetafile; ADestPoints: PGPPoint; ACount: Integer;
      const ASrcRect: TGPRect; ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer = nil;
      AImageAttributes: TGPImageAttributes = nil): TStatus; overload;
    function SetClip(AG: TGPGraphics; ACombineMode: TCombineMode = CombineModeReplace): TStatus; overload;
    function SetClip(const ARect: TGPRectF; ACombineMode: TCombineMode = CombineModeReplace): TStatus; overload;
    function SetClip(const ARect: TGPRect; ACombineMode: TCombineMode = CombineModeReplace): TStatus; overload;
    function SetClip(APath: TGPGraphicsPath; ACombineMode: TCombineMode = CombineModeReplace): TStatus; overload;
    function SetClip(ARegion: TGPRegion; ACombineMode: TCombineMode = CombineModeReplace): TStatus; overload;
    function SetClip(AHRgn: HRGN; ACombineMode: TCombineMode = CombineModeReplace): TStatus; overload;
    function IntersectClip(const ARect: TGPRectF): TStatus; overload;
    function IntersectClip(const ARect: TGPRect): TStatus; overload;
    function IntersectClip(ARegion: TGPRegion): TStatus; overload;
    function ExcludeClip(const ARect: TGPRectF): TStatus; overload;
    function ExcludeClip(const ARect: TGPRect): TStatus; overload;
    function ExcludeClip(ARegion: TGPRegion): TStatus; overload;
    function ResetClip: TStatus;
    function TranslateClip(ADx: Single; ADy: Single): TStatus; overload;
    function TranslateClip(ADx: Integer; ADy: Integer): TStatus; overload;
    function GetClip(ARegion: TGPRegion): TStatus;
    function GetClipBounds(out ARect: TGPRectF): TStatus; overload;
    function GetClipBounds(out ARect: TGPRect): TStatus; overload;
    function IsClipEmpty: BOOL;
    function GetVisibleClipBounds(out ARect: TGPRectF): TStatus; overload;
    function GetVisibleClipBounds(out ARect: TGPRect): TStatus; overload;
    function IsVisibleClipEmpty: BOOL;
    function IsVisible(AX: Integer; AY: Integer): BOOL; overload;
    function IsVisible(const APoint: TGPPoint): BOOL; overload;
    function IsVisible(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): BOOL; overload;
    function IsVisible(const ARect: TGPRect): BOOL; overload;
    function IsVisible(AX: Single; AY: Single): BOOL; overload;
    function IsVisible(const APoint: TGPPointF): BOOL; overload;
    function IsVisible(AX: Single; AY: Single; AWidth: Single; AHeight: Single): BOOL; overload;
    function IsVisible(const ARect: TGPRectF): BOOL; overload;
    function Save: GraphicsState;
    function Restore(AGstate: GraphicsState): TStatus;
    function BeginContainer(const ADstrect: TGPRectF; const ASrcrect: TGPRectF; AUnit: TUnit): GraphicsContainer;
      overload;
    function BeginContainer(const ADstrect: TGPRect; const ASrcrect: TGPRect; AUnit: TUnit): GraphicsContainer;
      overload;
    function BeginContainer: GraphicsContainer; overload;
    function EndContainer(AState: GraphicsContainer): TStatus;
    function AddMetafileComment(AData: PByte; ASizeData: UINT): TStatus;
    class function GetHalftonePalette: HPALETTE;
  end;

{ the image formats GDI+ writes and reads }
function GetImageDecodersSize(out ANumDecoders, ASize: UINT): TStatus;
function GetImageDecoders(ANumDecoders, ASize: UINT; ADecoders: PImageCodecInfo): TStatus;
function GetImageEncodersSize(out ANumEncoders, ASize: UINT): TStatus;
function GetImageEncoders(ANumEncoders, ASize: UINT; AEncoders: PImageCodecInfo): TStatus;

var
  { how this unit started GDI+ }
  StartupInput: TGdiplusStartupInput;
  gdiplusToken: ULONG_PTR;

implementation

type
  TGetShared = function(var ANative: Pointer): GpStatus; stdcall;

var
  StartupOutput: TGdiplusStartupOutput;
  HookToken: ULONG_PTR;
  { GDI+ has ended: nothing of it may be called }
  IsShutDown: Boolean;

  GenericSansSerifFamily, GenericSerifFamily, GenericMonospaceFamily: TGdiplusBase;
  GenericDefaultFormat, GenericTypographicFormat: TGdiplusBase;

{ nil: GDI+ answers InvalidParameter where it needs an object }
function NativeOf(AObject: TGdiplusBase): Pointer; inline;
begin
  if AObject = nil then
    Result := nil
  else
    Result := AObject.FNative;
end;

{ the object GDI+ has one of, made when it is first asked for }
function Shared(var AObject: TGdiplusBase; AClass: TGdiplusClass; AGet: TGetShared): TGdiplusBase;
begin
  if AObject = nil then
  begin
    var Native: Pointer := nil;
    var NativeStatus := AGet(Native);
    AObject := AClass.CreateNative(Native, NativeStatus);
  end;
  Result := AObject;
end;

{ TGdiplusBase }

constructor TGdiplusBase.CreateNative(ANative: Pointer; AStatus: TStatus);
begin
  inherited Create;
  FNative := ANative;
  FLastResult := AStatus;
end;

destructor TGdiplusBase.Destroy;
begin
  DropNative;
  inherited Destroy;
end;

procedure TGdiplusBase.DeleteNative;
begin
end;

procedure TGdiplusBase.DropNative;
begin
  if (FNative <> nil) and not IsShutDown then
    DeleteNative;
  FNative := nil;
end;

function TGdiplusBase.SetStatus(AStatus: TStatus): TStatus;
begin
  if AStatus <> Ok then
    FLastResult := AStatus;
  Result := AStatus;
end;

function TGdiplusBase.SameKind(ANative: Pointer; AStatus: TStatus): TGdiplusBase;
begin
  Result := TGdiplusClass(ClassType).CreateNative(ANative, AStatus);
end;

function TGdiplusBase.GetLastStatus: TStatus;
begin
  Result := FLastResult;
  FLastResult := Ok;
end;

{ TGPMatrix }

procedure TGPMatrix.DeleteNative;
begin
  GdipDeleteMatrix(FNative);
end;

constructor TGPMatrix.Create;
begin
  inherited Create;
  FLastResult := GdipCreateMatrix(FNative);
end;

constructor TGPMatrix.Create(AM11: Single; AM12: Single; AM21: Single; AM22: Single; ADx: Single; ADy: Single);
begin
  inherited Create;
  FLastResult := GdipCreateMatrix2(AM11, AM12, AM21, AM22, ADx, ADy, FNative);
end;

constructor TGPMatrix.Create(const ARect: TGPRectF; const ADstplg: TGPPointF);
begin
  inherited Create;
  FLastResult := GdipCreateMatrix3(@ARect, @ADstplg, FNative);
end;

constructor TGPMatrix.Create(const ARect: TGPRect; const ADstplg: TGPPoint);
begin
  inherited Create;
  FLastResult := GdipCreateMatrix3I(@ARect, @ADstplg, FNative);
end;

function TGPMatrix.Clone: TGPMatrix;
begin
  var CopyNative: Pointer := nil;
  var CopyStatus := SetStatus(GdipCloneMatrix(FNative, CopyNative));

  Result := TGPMatrix(SameKind(CopyNative, CopyStatus));
end;

function TGPMatrix.GetElements(out AElements: TMatrixArray): TStatus;
begin
  Result := SetStatus(GdipGetMatrixElements(FNative, @AElements));
end;

function TGPMatrix.SetElements(AM11: Single; AM12: Single; AM21: Single; AM22: Single; ADx: Single;
  ADy: Single): TStatus;
begin
  Result := SetStatus(GdipSetMatrixElements(FNative, AM11, AM12, AM21, AM22, ADx, ADy));
end;

function TGPMatrix.OffsetX: Single;
begin
  var Elements: TMatrixArray;
  if GetElements(Elements) = Ok then
    Result := Elements[4]
  else
    Result := 0;
end;

function TGPMatrix.OffsetY: Single;
begin
  var Elements: TMatrixArray;
  if GetElements(Elements) = Ok then
    Result := Elements[5]
  else
    Result := 0;
end;

function TGPMatrix.Reset: TStatus;
begin
  Result := SetStatus(GdipSetMatrixElements(FNative, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0));
end;

function TGPMatrix.Multiply(AMatrix: TGPMatrix; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipMultiplyMatrix(FNative, NativeOf(AMatrix), AOrder));
end;

function TGPMatrix.Translate(AOffsetX: Single; AOffsetY: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipTranslateMatrix(FNative, AOffsetX, AOffsetY, AOrder));
end;

function TGPMatrix.Scale(AScaleX: Single; AScaleY: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipScaleMatrix(FNative, AScaleX, AScaleY, AOrder));
end;

function TGPMatrix.Rotate(AAngle: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipRotateMatrix(FNative, AAngle, AOrder));
end;

function TGPMatrix.RotateAt(AAngle: Single; const ACenter: TGPPointF; AOrder: TMatrixOrder): TStatus;
begin
  { to the origin, round it and back }
  var Sign: Single := if AOrder = MatrixOrderPrepend then 1 else -1;

  Result := Translate(Sign * ACenter.X, Sign * ACenter.Y, AOrder);
  if Result = Ok then
    Result := Rotate(AAngle, AOrder);
  if Result = Ok then
    Result := Translate(-Sign * ACenter.X, -Sign * ACenter.Y, AOrder);
end;

function TGPMatrix.Shear(AShearX: Single; AShearY: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipShearMatrix(FNative, AShearX, AShearY, AOrder));
end;

function TGPMatrix.Invert: TStatus;
begin
  Result := SetStatus(GdipInvertMatrix(FNative));
end;

function TGPMatrix.TransformPoints(APts: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipTransformMatrixPoints(FNative, APts, ACount));
end;

function TGPMatrix.TransformPoints(APts: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipTransformMatrixPointsI(FNative, APts, ACount));
end;

function TGPMatrix.TransformVectors(APts: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipVectorTransformMatrixPoints(FNative, APts, ACount));
end;

function TGPMatrix.TransformVectors(APts: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipVectorTransformMatrixPointsI(FNative, APts, ACount));
end;

function TGPMatrix.IsInvertible: BOOL;
begin
  Result := False;
  SetStatus(GdipIsMatrixInvertible(FNative, Result));
end;

function TGPMatrix.IsIdentity: BOOL;
begin
  Result := False;
  SetStatus(GdipIsMatrixIdentity(FNative, Result));
end;

function TGPMatrix.Equals(AMatrix: TGPMatrix): BOOL;
begin
  Result := False;
  SetStatus(GdipIsMatrixEqual(FNative, NativeOf(AMatrix), Result));
end;

{ TGPRegion }

procedure TGPRegion.DeleteNative;
begin
  GdipDeleteRegion(FNative);
end;

constructor TGPRegion.Create;
begin
  inherited Create;
  FLastResult := GdipCreateRegion(FNative);
end;

constructor TGPRegion.Create(const ARect: TGPRectF);
begin
  inherited Create;
  FLastResult := GdipCreateRegionRect(@ARect, FNative);
end;

constructor TGPRegion.Create(const ARect: TGPRect);
begin
  inherited Create;
  FLastResult := GdipCreateRegionRectI(@ARect, FNative);
end;

constructor TGPRegion.Create(APath: TGPGraphicsPath);
begin
  inherited Create;
  FLastResult := GdipCreateRegionPath(NativeOf(APath), FNative);
end;

constructor TGPRegion.Create(ARegionData: PByte; ASize: Integer);
begin
  inherited Create;
  FLastResult := GdipCreateRegionRgnData(ARegionData, ASize, FNative);
end;

constructor TGPRegion.Create(AHRgn: HRGN);
begin
  inherited Create;
  FLastResult := GdipCreateRegionHrgn(AHRgn, FNative);
end;

class function TGPRegion.FromHRGN(AHRgn: HRGN): TGPRegion;
begin
  Result := TGPRegion.Create(AHRgn);
  if Result.FLastResult <> Ok then
    FreeAndNil(Result);
end;

function TGPRegion.Clone: TGPRegion;
begin
  var CopyNative: Pointer := nil;
  var CopyStatus := SetStatus(GdipCloneRegion(FNative, CopyNative));

  Result := TGPRegion(SameKind(CopyNative, CopyStatus));
end;

function TGPRegion.MakeInfinite: TStatus;
begin
  Result := SetStatus(GdipSetInfinite(FNative));
end;

function TGPRegion.MakeEmpty: TStatus;
begin
  Result := SetStatus(GdipSetEmpty(FNative));
end;

function TGPRegion.GetDataSize: UINT;
begin
  Result := 0;
  SetStatus(GdipGetRegionDataSize(FNative, Result));
end;

function TGPRegion.GetData(ABuffer: PByte; ABufferSize: UINT; ASizeFilled: PUINT): TStatus;
begin
  Result := SetStatus(GdipGetRegionData(FNative, ABuffer, ABufferSize, ASizeFilled));
end;

function TGPRegion.Intersect(const ARect: TGPRect): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRectI(FNative, @ARect, CombineModeIntersect));
end;

function TGPRegion.Intersect(const ARect: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRect(FNative, @ARect, CombineModeIntersect));
end;

function TGPRegion.Intersect(APath: TGPGraphicsPath): TStatus;
begin
  Result := SetStatus(GdipCombineRegionPath(FNative, NativeOf(APath), CombineModeIntersect));
end;

function TGPRegion.Intersect(ARegion: TGPRegion): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRegion(FNative, NativeOf(ARegion), CombineModeIntersect));
end;

function TGPRegion.Union(const ARect: TGPRect): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRectI(FNative, @ARect, CombineModeUnion));
end;

function TGPRegion.Union(const ARect: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRect(FNative, @ARect, CombineModeUnion));
end;

function TGPRegion.Union(APath: TGPGraphicsPath): TStatus;
begin
  Result := SetStatus(GdipCombineRegionPath(FNative, NativeOf(APath), CombineModeUnion));
end;

function TGPRegion.Union(ARegion: TGPRegion): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRegion(FNative, NativeOf(ARegion), CombineModeUnion));
end;

function TGPRegion.Xor_(const ARect: TGPRect): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRectI(FNative, @ARect, CombineModeXor));
end;

function TGPRegion.Xor_(const ARect: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRect(FNative, @ARect, CombineModeXor));
end;

function TGPRegion.Xor_(APath: TGPGraphicsPath): TStatus;
begin
  Result := SetStatus(GdipCombineRegionPath(FNative, NativeOf(APath), CombineModeXor));
end;

function TGPRegion.Xor_(ARegion: TGPRegion): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRegion(FNative, NativeOf(ARegion), CombineModeXor));
end;

function TGPRegion.Exclude(const ARect: TGPRect): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRectI(FNative, @ARect, CombineModeExclude));
end;

function TGPRegion.Exclude(const ARect: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRect(FNative, @ARect, CombineModeExclude));
end;

function TGPRegion.Exclude(APath: TGPGraphicsPath): TStatus;
begin
  Result := SetStatus(GdipCombineRegionPath(FNative, NativeOf(APath), CombineModeExclude));
end;

function TGPRegion.Exclude(ARegion: TGPRegion): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRegion(FNative, NativeOf(ARegion), CombineModeExclude));
end;

function TGPRegion.Complement(const ARect: TGPRect): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRectI(FNative, @ARect, CombineModeComplement));
end;

function TGPRegion.Complement(const ARect: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRect(FNative, @ARect, CombineModeComplement));
end;

function TGPRegion.Complement(APath: TGPGraphicsPath): TStatus;
begin
  Result := SetStatus(GdipCombineRegionPath(FNative, NativeOf(APath), CombineModeComplement));
end;

function TGPRegion.Complement(ARegion: TGPRegion): TStatus;
begin
  Result := SetStatus(GdipCombineRegionRegion(FNative, NativeOf(ARegion), CombineModeComplement));
end;

function TGPRegion.Translate(ADx: Single; ADy: Single): TStatus;
begin
  Result := SetStatus(GdipTranslateRegion(FNative, ADx, ADy));
end;

function TGPRegion.Translate(ADx: Integer; ADy: Integer): TStatus;
begin
  Result := SetStatus(GdipTranslateRegionI(FNative, ADx, ADy));
end;

function TGPRegion.Transform(AMatrix: TGPMatrix): TStatus;
begin
  Result := SetStatus(GdipTransformRegion(FNative, NativeOf(AMatrix)));
end;

function TGPRegion.GetBounds(out ARect: TGPRect; AG: TGPGraphics): TStatus;
begin
  Result := SetStatus(GdipGetRegionBoundsI(FNative, NativeOf(AG), @ARect));
end;

function TGPRegion.GetBounds(out ARect: TGPRectF; AG: TGPGraphics): TStatus;
begin
  Result := SetStatus(GdipGetRegionBounds(FNative, NativeOf(AG), @ARect));
end;

function TGPRegion.GetHRGN(AG: TGPGraphics): HRGN;
begin
  Result := 0;
  SetStatus(GdipGetRegionHRgn(FNative, NativeOf(AG), Result));
end;

function TGPRegion.IsEmpty(AG: TGPGraphics): BOOL;
begin
  Result := False;
  SetStatus(GdipIsEmptyRegion(FNative, NativeOf(AG), Result));
end;

function TGPRegion.IsInfinite(AG: TGPGraphics): BOOL;
begin
  Result := False;
  SetStatus(GdipIsInfiniteRegion(FNative, NativeOf(AG), Result));
end;

function TGPRegion.IsVisible(AX: Integer; AY: Integer; AG: TGPGraphics): BOOL;
begin
  Result := IsVisible(MakePoint(AX, AY), AG);
end;

function TGPRegion.IsVisible(const APoint: TGPPoint; AG: TGPGraphics): BOOL;
begin
  Result := False;
  SetStatus(GdipIsVisibleRegionPointI(FNative, APoint.X, APoint.Y, NativeOf(AG), Result));
end;

function TGPRegion.IsVisible(AX: Single; AY: Single; AG: TGPGraphics): BOOL;
begin
  Result := IsVisible(MakePoint(AX, AY), AG);
end;

function TGPRegion.IsVisible(const APoint: TGPPointF; AG: TGPGraphics): BOOL;
begin
  Result := False;
  SetStatus(GdipIsVisibleRegionPoint(FNative, APoint.X, APoint.Y, NativeOf(AG), Result));
end;

function TGPRegion.IsVisible(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AG: TGPGraphics): BOOL;
begin
  Result := IsVisible(MakeRect(AX, AY, AWidth, AHeight), AG);
end;

function TGPRegion.IsVisible(const ARect: TGPRect; AG: TGPGraphics): BOOL;
begin
  Result := False;
  SetStatus(GdipIsVisibleRegionRectI(FNative, ARect.X, ARect.Y, ARect.Width, ARect.Height, NativeOf(AG), Result));
end;

function TGPRegion.IsVisible(AX: Single; AY: Single; AWidth: Single; AHeight: Single; AG: TGPGraphics): BOOL;
begin
  Result := IsVisible(MakeRect(AX, AY, AWidth, AHeight), AG);
end;

function TGPRegion.IsVisible(const ARect: TGPRectF; AG: TGPGraphics): BOOL;
begin
  Result := False;
  SetStatus(GdipIsVisibleRegionRect(FNative, ARect.X, ARect.Y, ARect.Width, ARect.Height, NativeOf(AG), Result));
end;

function TGPRegion.Equals(ARegion: TGPRegion; AG: TGPGraphics): BOOL;
begin
  Result := False;
  SetStatus(GdipIsEqualRegion(FNative, NativeOf(ARegion), NativeOf(AG), Result));
end;

function TGPRegion.GetRegionScansCount(AMatrix: TGPMatrix): UINT;
begin
  Result := 0;
  SetStatus(GdipGetRegionScansCount(FNative, Result, NativeOf(AMatrix)));
end;

function TGPRegion.GetRegionScans(AMatrix: TGPMatrix; ARects: PGPRectF; out ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipGetRegionScans(FNative, ARects, ACount, NativeOf(AMatrix)));
end;

function TGPRegion.GetRegionScans(AMatrix: TGPMatrix; ARects: PGPRect; out ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipGetRegionScansI(FNative, ARects, ACount, NativeOf(AMatrix)));
end;

{ TGPFontFamily }

procedure TGPFontFamily.DeleteNative;
begin
  GdipDeleteFontFamily(FNative);
end;

constructor TGPFontFamily.Create;
begin
  inherited Create;
end;

constructor TGPFontFamily.Create(const AName: string; AFontCollection: TGPFontCollection);
begin
  inherited Create;
  FLastResult := GdipCreateFontFamilyFromName(PWideChar(AName), NativeOf(AFontCollection), FNative);
end;

class function TGPFontFamily.GenericSansSerif: TGPFontFamily;
begin
  Result := TGPFontFamily(Shared(GenericSansSerifFamily, TGPFontFamily, GdipGetGenericFontFamilySansSerif));
end;

class function TGPFontFamily.GenericSerif: TGPFontFamily;
begin
  Result := TGPFontFamily(Shared(GenericSerifFamily, TGPFontFamily, GdipGetGenericFontFamilySerif));
end;

class function TGPFontFamily.GenericMonospace: TGPFontFamily;
begin
  Result := TGPFontFamily(Shared(GenericMonospaceFamily, TGPFontFamily, GdipGetGenericFontFamilyMonospace));
end;

function TGPFontFamily.GetFamilyName(out AName: string; ALanguage: LANGID): TStatus;
begin
  var Buffer: array[0..LF_FACESIZE - 1] of WideChar;
  Buffer[0] := #0;
  Result := SetStatus(GdipGetFamilyName(FNative, @Buffer[0], ALanguage));
  if Result = Ok then
    AName := PWideChar(@Buffer[0])
  else
    AName := '';
end;

function TGPFontFamily.Clone: TGPFontFamily;
begin
  var CopyNative: Pointer := nil;
  var CopyStatus := SetStatus(GdipCloneFontFamily(FNative, CopyNative));

  Result := TGPFontFamily(SameKind(CopyNative, CopyStatus));
end;

function TGPFontFamily.IsAvailable: BOOL;
begin
  Result := FNative <> nil;
end;

function TGPFontFamily.IsStyleAvailable(AStyle: Integer): BOOL;
begin
  Result := False;
  if SetStatus(GdipIsStyleAvailable(FNative, AStyle, Result)) <> Ok then
    Result := False;
end;

function TGPFontFamily.GetEmHeight(AStyle: Integer): UINT16;
begin
  Result := 0;
  SetStatus(GdipGetEmHeight(FNative, AStyle, Result));
end;

function TGPFontFamily.GetCellAscent(AStyle: Integer): UINT16;
begin
  Result := 0;
  SetStatus(GdipGetCellAscent(FNative, AStyle, Result));
end;

function TGPFontFamily.GetCellDescent(AStyle: Integer): UINT16;
begin
  Result := 0;
  SetStatus(GdipGetCellDescent(FNative, AStyle, Result));
end;

function TGPFontFamily.GetLineSpacing(AStyle: Integer): UINT16;
begin
  Result := 0;
  SetStatus(GdipGetLineSpacing(FNative, AStyle, Result));
end;

{ TGPFontCollection }

constructor TGPFontCollection.Create;
begin
  inherited Create;
end;

function TGPFontCollection.GetFamilyCount: Integer;
begin
  Result := 0;
  SetStatus(GdipGetFontCollectionFamilyCount(FNative, Result));
end;

function TGPFontCollection.GetFamilies(ANumSought: Integer; const AFamilies: array of TGPFontFamily;
  out ANumFound: Integer): TStatus;
begin
  ANumFound := 0;
  if (ANumSought <= 0) or (ANumSought > Length(AFamilies)) then
    Exit(SetStatus(InvalidParameter));

  for var I := 0 to ANumSought - 1 do
    if AFamilies[I] = nil then
      Exit(SetStatus(InvalidParameter));

  var Natives: TArray<Pointer>;
  SetLength(Natives, ANumSought);
  Result := SetStatus(GdipGetFontCollectionFamilyList(FNative, ANumSought, @Natives[0], ANumFound));
  if Result <> Ok then
    Exit;

  for var I := 0 to ANumFound - 1 do
  begin
    AFamilies[I].DropNative;
    Result := AFamilies[I].SetStatus(GdipCloneFontFamily(Natives[I], AFamilies[I].FNative));
  end;
end;

{ TGPInstalledFontCollection }

constructor TGPInstalledFontCollection.Create;
begin
  inherited Create;
  FLastResult := GdipNewInstalledFontCollection(FNative);
end;

{ TGPPrivateFontCollection }

procedure TGPPrivateFontCollection.DeleteNative;
begin
  GdipDeletePrivateFontCollection(FNative);
end;

constructor TGPPrivateFontCollection.Create;
begin
  inherited Create;
  FLastResult := GdipNewPrivateFontCollection(FNative);
end;

function TGPPrivateFontCollection.AddFontFile(const AFilename: string): TStatus;
begin
  Result := SetStatus(GdipPrivateAddFontFile(FNative, PWideChar(AFilename)));
end;

function TGPPrivateFontCollection.AddMemoryFont(AMemory: Pointer; ALength: Integer): TStatus;
begin
  Result := SetStatus(GdipPrivateAddMemoryFont(FNative, AMemory, ALength));
end;

{ TGPFont }

procedure TGPFont.DeleteNative;
begin
  GdipDeleteFont(FNative);
end;

constructor TGPFont.Create(AHdc: HDC);
begin
  inherited Create;
  FLastResult := GdipCreateFontFromDC(AHdc, FNative);
end;

constructor TGPFont.Create(AHdc: HDC; ALogfont: PLogFontA);
begin
  inherited Create;
  if ALogfont <> nil then
    FLastResult := GdipCreateFontFromLogfontA(AHdc, ALogfont, FNative)
  else
    FLastResult := GdipCreateFontFromDC(AHdc, FNative);
end;

constructor TGPFont.Create(AHdc: HDC; ALogfont: PLogFontW);
begin
  inherited Create;
  if ALogfont <> nil then
    FLastResult := GdipCreateFontFromLogfontW(AHdc, ALogfont, FNative)
  else
    FLastResult := GdipCreateFontFromDC(AHdc, FNative);
end;

constructor TGPFont.Create(AHdc: HDC; AHfont: HFONT);
begin
  inherited Create;
  var LogFont: TLogFontW;
  if (AHfont <> 0) and (GetObjectW(AHfont, SizeOf(LogFont), @LogFont) <> 0) then
    FLastResult := GdipCreateFontFromLogfontW(AHdc, @LogFont, FNative)
  else
    FLastResult := GdipCreateFontFromDC(AHdc, FNative);
end;

constructor TGPFont.Create(AFamily: TGPFontFamily; AEmSize: Single; AStyle: Integer; AUnit: TUnit);
begin
  inherited Create;
  FLastResult := GdipCreateFont(NativeOf(AFamily), AEmSize, AStyle, Ord(AUnit), FNative);
end;

constructor TGPFont.Create(const AFamilyName: string; AEmSize: Single; AStyle: Integer; AUnit: TUnit;
  AFontCollection: TGPFontCollection);
begin
  inherited Create;
  var Family := TGPFontFamily.Create(AFamilyName, AFontCollection);
  try
    FLastResult := Family.FLastResult;
    if FLastResult = Ok then
      FLastResult := GdipCreateFont(Family.FNative, AEmSize, AStyle, Ord(AUnit), FNative);
  finally
    Family.Free;
  end;

  { no such family, or not in this style }
  if FLastResult <> Ok then
  begin
    var Substitute := TGPFontFamily.GenericSansSerif;
    FLastResult := GdipCreateFont(NativeOf(Substitute), AEmSize, AStyle, Ord(AUnit), FNative);
  end;
end;

function TGPFont.GetLogFontA(AG: TGPGraphics; out ALogfontA: TLogFontA): TStatus;
begin
  Result := SetStatus(GdipGetLogFontA(FNative, NativeOf(AG), ALogfontA));
end;

function TGPFont.GetLogFontW(AG: TGPGraphics; out ALogfontW: TLogFontW): TStatus;
begin
  Result := SetStatus(GdipGetLogFontW(FNative, NativeOf(AG), ALogfontW));
end;

function TGPFont.Clone: TGPFont;
begin
  var CopyNative: Pointer := nil;
  var CopyStatus := SetStatus(GdipCloneFont(FNative, CopyNative));

  Result := TGPFont(SameKind(CopyNative, CopyStatus));
end;

function TGPFont.IsAvailable: BOOL;
begin
  Result := FNative <> nil;
end;

function TGPFont.GetStyle: Integer;
begin
  Result := 0;
  SetStatus(GdipGetFontStyle(FNative, Result));
end;

function TGPFont.GetSize: Single;
begin
  Result := 0;
  SetStatus(GdipGetFontSize(FNative, Result));
end;

function TGPFont.GetUnit: TUnit;
begin
  Result := TUnit(0);
  SetStatus(GdipGetFontUnit(FNative, Result));
end;

function TGPFont.GetHeight(AGraphics: TGPGraphics): Single;
begin
  Result := 0;
  SetStatus(GdipGetFontHeight(FNative, NativeOf(AGraphics), Result));
end;

function TGPFont.GetHeight(ADpi: Single): Single;
begin
  Result := 0;
  SetStatus(GdipGetFontHeightGivenDPI(FNative, ADpi, Result));
end;

function TGPFont.GetFamily(AFamily: TGPFontFamily): TStatus;
begin
  if AFamily = nil then
    Exit(SetStatus(InvalidParameter));

  AFamily.DropNative;
  Result := SetStatus(AFamily.SetStatus(GdipGetFamily(FNative, AFamily.FNative)));
end;

{ TGPStringFormat }

procedure TGPStringFormat.DeleteNative;
begin
  GdipDeleteStringFormat(FNative);
end;

constructor TGPStringFormat.Create(AFormatFlags: Integer; ALanguage: LANGID);
begin
  inherited Create;
  FLastResult := GdipCreateStringFormat(AFormatFlags, ALanguage, FNative);
end;

class function TGPStringFormat.GenericDefault: TGPStringFormat;
begin
  Result := TGPStringFormat(Shared(GenericDefaultFormat, TGPStringFormat, GdipStringFormatGetGenericDefault));
end;

class function TGPStringFormat.GenericTypographic: TGPStringFormat;
begin
  Result := TGPStringFormat(Shared(GenericTypographicFormat, TGPStringFormat, GdipStringFormatGetGenericTypographic));
end;

constructor TGPStringFormat.Create(AFormat: TGPStringFormat);
begin
  inherited Create;
  FLastResult := GdipCloneStringFormat(NativeOf(AFormat), FNative);
end;

function TGPStringFormat.Clone: TGPStringFormat;
begin
  var CopyNative: Pointer := nil;
  var CopyStatus := SetStatus(GdipCloneStringFormat(FNative, CopyNative));

  Result := TGPStringFormat(SameKind(CopyNative, CopyStatus));
end;

function TGPStringFormat.SetFormatFlags(AFlags: Integer): TStatus;
begin
  Result := SetStatus(GdipSetStringFormatFlags(FNative, AFlags));
end;

function TGPStringFormat.GetFormatFlags: Integer;
begin
  Result := 0;
  SetStatus(GdipGetStringFormatFlags(FNative, Result));
end;

function TGPStringFormat.SetAlignment(AAlign: TStringAlignment): TStatus;
begin
  Result := SetStatus(GdipSetStringFormatAlign(FNative, AAlign));
end;

function TGPStringFormat.GetAlignment: TStringAlignment;
begin
  Result := TStringAlignment(0);
  SetStatus(GdipGetStringFormatAlign(FNative, Result));
end;

function TGPStringFormat.SetLineAlignment(AAlign: TStringAlignment): TStatus;
begin
  Result := SetStatus(GdipSetStringFormatLineAlign(FNative, AAlign));
end;

function TGPStringFormat.GetLineAlignment: TStringAlignment;
begin
  Result := TStringAlignment(0);
  SetStatus(GdipGetStringFormatLineAlign(FNative, Result));
end;

function TGPStringFormat.SetHotkeyPrefix(AHotkeyPrefix: THotkeyPrefix): TStatus;
begin
  Result := SetStatus(GdipSetStringFormatHotkeyPrefix(FNative, Ord(AHotkeyPrefix)));
end;

function TGPStringFormat.GetHotkeyPrefix: THotkeyPrefix;
begin
  var Prefix := 0;
  SetStatus(GdipGetStringFormatHotkeyPrefix(FNative, Prefix));
  Result := THotkeyPrefix(Prefix);
end;

function TGPStringFormat.SetTabStops(AFirstTabOffset: Single; ACount: Integer; ATabStops: PSingle): TStatus;
begin
  Result := SetStatus(GdipSetStringFormatTabStops(FNative, AFirstTabOffset, ACount, ATabStops));
end;

function TGPStringFormat.GetTabStopCount: Integer;
begin
  Result := 0;
  SetStatus(GdipGetStringFormatTabStopCount(FNative, Result));
end;

function TGPStringFormat.GetTabStops(ACount: Integer; AFirstTabOffset: PSingle; ATabStops: PSingle): TStatus;
begin
  Result := SetStatus(GdipGetStringFormatTabStops(FNative, ACount, AFirstTabOffset, ATabStops));
end;

function TGPStringFormat.SetDigitSubstitution(ALanguage: LANGID; ASubstitute: TStringDigitSubstitute): TStatus;
begin
  Result := SetStatus(GdipSetStringFormatDigitSubstitution(FNative, ALanguage, ASubstitute));
end;

function TGPStringFormat.GetDigitSubstitutionLanguage: LANGID;
begin
  Result := 0;
  SetStatus(GdipGetStringFormatDigitSubstitution(FNative, @Result, nil));
end;

function TGPStringFormat.GetDigitSubstitutionMethod: TStringDigitSubstitute;
begin
  Result := TStringDigitSubstitute(0);
  SetStatus(GdipGetStringFormatDigitSubstitution(FNative, nil, @Result));
end;

function TGPStringFormat.SetTrimming(ATrimming: TStringTrimming): TStatus;
begin
  Result := SetStatus(GdipSetStringFormatTrimming(FNative, ATrimming));
end;

function TGPStringFormat.GetTrimming: TStringTrimming;
begin
  Result := TStringTrimming(0);
  SetStatus(GdipGetStringFormatTrimming(FNative, Result));
end;

function TGPStringFormat.SetMeasurableCharacterRanges(ARangeCount: Integer; ARanges: PCharacterRange): TStatus;
begin
  Result := SetStatus(GdipSetStringFormatMeasurableCharacterRanges(FNative, ARangeCount, ARanges));
end;

function TGPStringFormat.GetMeasurableCharacterRangeCount: Integer;
begin
  Result := 0;
  SetStatus(GdipGetStringFormatMeasurableCharacterRangeCount(FNative, Result));
end;

{ TGPImageAttributes }

procedure TGPImageAttributes.DeleteNative;
begin
  GdipDisposeImageAttributes(FNative);
end;

constructor TGPImageAttributes.Create;
begin
  inherited Create;
  FLastResult := GdipCreateImageAttributes(FNative);
end;

function TGPImageAttributes.Clone: TGPImageAttributes;
begin
  var CopyNative: Pointer := nil;
  var CopyStatus := SetStatus(GdipCloneImageAttributes(FNative, CopyNative));

  Result := TGPImageAttributes(SameKind(CopyNative, CopyStatus));
end;

function TGPImageAttributes.SetToIdentity(AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesToIdentity(FNative, AType));
end;

function TGPImageAttributes.Reset(AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipResetImageAttributes(FNative, AType));
end;

function TGPImageAttributes.SetColorMatrix(const AColorMatrix: TColorMatrix; AMode: TColorMatrixFlags;
  AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesColorMatrix(FNative, AType, True, @AColorMatrix, nil, AMode));
end;

function TGPImageAttributes.ClearColorMatrix(AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesColorMatrix(FNative, AType, False, nil, nil, ColorMatrixFlagsDefault));
end;

function TGPImageAttributes.SetColorMatrices(const AColorMatrix: TColorMatrix; const AGrayMatrix: TColorMatrix;
  AMode: TColorMatrixFlags; AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesColorMatrix(FNative, AType, True, @AColorMatrix, @AGrayMatrix, AMode));
end;

function TGPImageAttributes.ClearColorMatrices(AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesColorMatrix(FNative, AType, False, nil, nil, ColorMatrixFlagsDefault));
end;

function TGPImageAttributes.SetThreshold(AThreshold: Single; AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesThreshold(FNative, AType, True, AThreshold));
end;

function TGPImageAttributes.ClearThreshold(AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesThreshold(FNative, AType, False, 0.0));
end;

function TGPImageAttributes.SetGamma(AGamma: Single; AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesGamma(FNative, AType, True, AGamma));
end;

function TGPImageAttributes.ClearGamma(AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesGamma(FNative, AType, False, 0.0));
end;

function TGPImageAttributes.SetNoOp(AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesNoOp(FNative, AType, True));
end;

function TGPImageAttributes.ClearNoOp(AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesNoOp(FNative, AType, False));
end;

function TGPImageAttributes.SetColorKey(AColorLow: ARGB; AColorHigh: ARGB; AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesColorKeys(FNative, AType, True, AColorLow, AColorHigh));
end;

function TGPImageAttributes.ClearColorKey(AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesColorKeys(FNative, AType, False, 0, 0));
end;

function TGPImageAttributes.SetOutputChannel(AChannelFlags: ColorChannelFlags; AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesOutputChannel(FNative, AType, True, AChannelFlags));
end;

function TGPImageAttributes.ClearOutputChannel(AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesOutputChannel(FNative, AType, False, ColorChannelFlagsLast));
end;

function TGPImageAttributes.SetOutputChannelColorProfile(const AColorProfileFilename: string;
  AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesOutputChannelColorProfile(FNative, AType, True,
    PWideChar(AColorProfileFilename)));
end;

function TGPImageAttributes.ClearOutputChannelColorProfile(AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesOutputChannelColorProfile(FNative, AType, False, nil));
end;

function TGPImageAttributes.SetRemapTable(AMapSize: UINT; AMap: PColorMap; AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesRemapTable(FNative, AType, True, AMapSize, AMap));
end;

function TGPImageAttributes.ClearRemapTable(AType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesRemapTable(FNative, AType, False, 0, nil));
end;

function TGPImageAttributes.SetBrushRemapTable(AMapSize: UINT; AMap: PColorMap): TStatus;
begin
  Result := SetRemapTable(AMapSize, AMap, ColorAdjustTypeBrush);
end;

function TGPImageAttributes.ClearBrushRemapTable: TStatus;
begin
  Result := ClearRemapTable(ColorAdjustTypeBrush);
end;

function TGPImageAttributes.SetWrapMode(AWrap: TWrapMode; AColor: ARGB; AClamp: BOOL): TStatus;
begin
  Result := SetStatus(GdipSetImageAttributesWrapMode(FNative, AWrap, AColor, AClamp));
end;

function TGPImageAttributes.GetAdjustedPalette(AColorPalette: PColorPalette;
  AColorAdjustType: TColorAdjustType): TStatus;
begin
  Result := SetStatus(GdipGetImageAttributesAdjustedPalette(FNative, AColorPalette, AColorAdjustType));
end;

{ TGPImage }

procedure TGPImage.DeleteNative;
begin
  GdipDisposeImage(FNative);
end;

constructor TGPImage.Create(const AFilename: string; AUseEmbeddedColorManagement: BOOL);
begin
  inherited Create;
  if AUseEmbeddedColorManagement then
    FLastResult := GdipLoadImageFromFileICM(PWideChar(AFilename), FNative)
  else
    FLastResult := GdipLoadImageFromFile(PWideChar(AFilename), FNative);
end;

constructor TGPImage.Create(AStream: IStream; AUseEmbeddedColorManagement: BOOL);
begin
  inherited Create;
  if AUseEmbeddedColorManagement then
    FLastResult := GdipLoadImageFromStreamICM(AStream, FNative)
  else
    FLastResult := GdipLoadImageFromStream(AStream, FNative);
end;

class function TGPImage.FromFile(const AFilename: string; AUseEmbeddedColorManagement: BOOL): TGPImage;
begin
  Result := TGPImage.Create(AFilename, AUseEmbeddedColorManagement);
end;

class function TGPImage.FromStream(AStream: IStream; AUseEmbeddedColorManagement: BOOL): TGPImage;
begin
  Result := TGPImage.Create(AStream, AUseEmbeddedColorManagement);
end;

function TGPImage.Clone: TGPImage;
begin
  var CopyNative: Pointer := nil;
  var CopyStatus := SetStatus(GdipCloneImage(FNative, CopyNative));

  Result := TGPImage(SameKind(CopyNative, CopyStatus));
end;

function TGPImage.Save(const AFilename: string; const AClsidEncoder: TGUID;
  AEncoderParams: PEncoderParameters): TStatus;
begin
  Result := SetStatus(GdipSaveImageToFile(FNative, PWideChar(AFilename), @AClsidEncoder, AEncoderParams));
end;

function TGPImage.Save(AStream: IStream; const AClsidEncoder: TGUID; AEncoderParams: PEncoderParameters): TStatus;
begin
  Result := SetStatus(GdipSaveImageToStream(FNative, AStream, @AClsidEncoder, AEncoderParams));
end;

function TGPImage.SaveAdd(AEncoderParams: PEncoderParameters): TStatus;
begin
  Result := SetStatus(GdipSaveAdd(FNative, AEncoderParams));
end;

function TGPImage.SaveAdd(ANewImage: TGPImage; AEncoderParams: PEncoderParameters): TStatus;
begin
  Result := SetStatus(GdipSaveAddImage(FNative, NativeOf(ANewImage), AEncoderParams));
end;

function TGPImage.GetType: TImageType;
begin
  Result := ImageTypeUnknown;
  SetStatus(GdipGetImageType(FNative, Result));
end;

function TGPImage.GetPhysicalDimension(out ASize: TGPSizeF): TStatus;
begin
  Result := SetStatus(GdipGetImageDimension(FNative, ASize.Width, ASize.Height));
end;

function TGPImage.GetBounds(out ASrcRect: TGPRectF; out ASrcUnit: TUnit): TStatus;
begin
  Result := SetStatus(GdipGetImageBounds(FNative, @ASrcRect, ASrcUnit));
end;

function TGPImage.GetWidth: UINT;
begin
  Result := 0;
  SetStatus(GdipGetImageWidth(FNative, Result));
end;

function TGPImage.GetHeight: UINT;
begin
  Result := 0;
  SetStatus(GdipGetImageHeight(FNative, Result));
end;

function TGPImage.GetHorizontalResolution: Single;
begin
  Result := 0;
  SetStatus(GdipGetImageHorizontalResolution(FNative, Result));
end;

function TGPImage.GetVerticalResolution: Single;
begin
  Result := 0;
  SetStatus(GdipGetImageVerticalResolution(FNative, Result));
end;

function TGPImage.GetFlags: UINT;
begin
  Result := 0;
  SetStatus(GdipGetImageFlags(FNative, Result));
end;

function TGPImage.GetRawFormat(out AFormat: TGUID): TStatus;
begin
  Result := SetStatus(GdipGetImageRawFormat(FNative, @AFormat));
end;

function TGPImage.GetPixelFormat: TPixelFormat;
begin
  Result := 0;
  SetStatus(GdipGetImagePixelFormat(FNative, Result));
end;

function TGPImage.GetPaletteSize: Integer;
begin
  Result := 0;
  SetStatus(GdipGetImagePaletteSize(FNative, Result));
end;

function TGPImage.GetPalette(APalette: PColorPalette; ASize: Integer): TStatus;
begin
  Result := SetStatus(GdipGetImagePalette(FNative, APalette, ASize));
end;

function TGPImage.SetPalette(APalette: PColorPalette): TStatus;
begin
  Result := SetStatus(GdipSetImagePalette(FNative, APalette));
end;

function TGPImage.GetThumbnailImage(AThumbWidth: UINT; AThumbHeight: UINT; ACallback: GetThumbnailImageAbort;
  ACallbackData: Pointer): TGPImage;
begin
  var Thumbnail: Pointer := nil;
  var ThumbnailStatus := SetStatus(GdipGetImageThumbnail(FNative, AThumbWidth, AThumbHeight, Thumbnail, ACallback,
    ACallbackData));

  Result := TGPImage.CreateNative(Thumbnail, ThumbnailStatus);
end;

function TGPImage.GetFrameDimensionsCount: UINT;
begin
  Result := 0;
  SetStatus(GdipImageGetFrameDimensionsCount(FNative, Result));
end;

function TGPImage.GetFrameDimensionsList(ADimensionIDs: PGUID; ACount: UINT): TStatus;
begin
  Result := SetStatus(GdipImageGetFrameDimensionsList(FNative, ADimensionIDs, ACount));
end;

function TGPImage.GetFrameCount(const ADimensionID: TGUID): UINT;
begin
  Result := 0;
  SetStatus(GdipImageGetFrameCount(FNative, @ADimensionID, Result));
end;

function TGPImage.SelectActiveFrame(const ADimensionID: TGUID; AFrameIndex: UINT): TStatus;
begin
  Result := SetStatus(GdipImageSelectActiveFrame(FNative, @ADimensionID, AFrameIndex));
end;

function TGPImage.RotateFlip(ARotateFlipType: TRotateFlipType): TStatus;
begin
  Result := SetStatus(GdipImageRotateFlip(FNative, ARotateFlipType));
end;

function TGPImage.GetPropertyCount: UINT;
begin
  Result := 0;
  SetStatus(GdipGetPropertyCount(FNative, Result));
end;

function TGPImage.GetPropertyIdList(ANumOfProperty: UINT; AList: PPropID): TStatus;
begin
  Result := SetStatus(GdipGetPropertyIdList(FNative, ANumOfProperty, AList));
end;

function TGPImage.GetPropertyItemSize(APropId: PROPID): UINT;
begin
  Result := 0;
  SetStatus(GdipGetPropertyItemSize(FNative, APropId, Result));
end;

function TGPImage.GetPropertyItem(APropId: PROPID; APropSize: UINT; ABuffer: PPropertyItem): TStatus;
begin
  Result := SetStatus(GdipGetPropertyItem(FNative, APropId, APropSize, ABuffer));
end;

function TGPImage.GetPropertySize(out ATotalBufferSize: UINT; out ANumProperties: UINT): TStatus;
begin
  Result := SetStatus(GdipGetPropertySize(FNative, ATotalBufferSize, ANumProperties));
end;

function TGPImage.GetAllPropertyItems(ATotalBufferSize: UINT; ANumProperties: UINT; AAllItems: PPropertyItem): TStatus;
begin
  Result := SetStatus(GdipGetAllPropertyItems(FNative, ATotalBufferSize, ANumProperties, AAllItems));
end;

function TGPImage.RemovePropertyItem(APropId: PROPID): TStatus;
begin
  Result := SetStatus(GdipRemovePropertyItem(FNative, APropId));
end;

function TGPImage.SetPropertyItem(const AItem: TPropertyItem): TStatus;
begin
  Result := SetStatus(GdipSetPropertyItem(FNative, @AItem));
end;

function TGPImage.GetEncoderParameterListSize(const AClsidEncoder: TGUID): UINT;
begin
  Result := 0;
  SetStatus(GdipGetEncoderParameterListSize(FNative, @AClsidEncoder, Result));
end;

function TGPImage.GetEncoderParameterList(const AClsidEncoder: TGUID; ASize: UINT;
  ABuffer: PEncoderParameters): TStatus;
begin
  Result := SetStatus(GdipGetEncoderParameterList(FNative, @AClsidEncoder, ASize, ABuffer));
end;

{ TGPBitmap }

constructor TGPBitmap.Create(const AFilename: string; AUseEmbeddedColorManagement: BOOL);
begin
  inherited Create;
  if AUseEmbeddedColorManagement then
    FLastResult := GdipCreateBitmapFromFileICM(PWideChar(AFilename), FNative)
  else
    FLastResult := GdipCreateBitmapFromFile(PWideChar(AFilename), FNative);
end;

constructor TGPBitmap.Create(AStream: IStream; AUseEmbeddedColorManagement: BOOL);
begin
  inherited Create;
  if AUseEmbeddedColorManagement then
    FLastResult := GdipCreateBitmapFromStreamICM(AStream, FNative)
  else
    FLastResult := GdipCreateBitmapFromStream(AStream, FNative);
end;

class function TGPBitmap.FromFile(const AFilename: string; AUseEmbeddedColorManagement: BOOL): TGPBitmap;
begin
  Result := TGPBitmap.Create(AFilename, AUseEmbeddedColorManagement);
end;

class function TGPBitmap.FromStream(AStream: IStream; AUseEmbeddedColorManagement: BOOL): TGPBitmap;
begin
  Result := TGPBitmap.Create(AStream, AUseEmbeddedColorManagement);
end;

constructor TGPBitmap.Create(AWidth: Integer; AHeight: Integer; AStride: Integer; AFormat: TPixelFormat; AScan0: PByte);
begin
  inherited Create;
  FLastResult := GdipCreateBitmapFromScan0(AWidth, AHeight, AStride, AFormat, AScan0, FNative);
end;

constructor TGPBitmap.Create(AWidth: Integer; AHeight: Integer; AFormat: TPixelFormat);
begin
  inherited Create;
  FLastResult := GdipCreateBitmapFromScan0(AWidth, AHeight, 0, AFormat, nil, FNative);
end;

constructor TGPBitmap.Create(AWidth: Integer; AHeight: Integer; ATarget: TGPGraphics);
begin
  inherited Create;
  FLastResult := GdipCreateBitmapFromGraphics(AWidth, AHeight, NativeOf(ATarget), FNative);
end;

function TGPBitmap.Clone(const ARect: TGPRect; AFormat: TPixelFormat): TGPBitmap;
begin
  Result := Clone(ARect.X, ARect.Y, ARect.Width, ARect.Height, AFormat);
end;

function TGPBitmap.Clone(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AFormat: TPixelFormat): TGPBitmap;
begin
  var Part: Pointer := nil;
  if SetStatus(GdipCloneBitmapAreaI(AX, AY, AWidth, AHeight, AFormat, FNative, Part)) = Ok then
    Result := TGPBitmap.CreateNative(Part, Ok)
  else
    Result := nil;
end;

function TGPBitmap.Clone(const ARect: TGPRectF; AFormat: TPixelFormat): TGPBitmap;
begin
  Result := Clone(ARect.X, ARect.Y, ARect.Width, ARect.Height, AFormat);
end;

function TGPBitmap.Clone(AX: Single; AY: Single; AWidth: Single; AHeight: Single; AFormat: TPixelFormat): TGPBitmap;
begin
  var Part: Pointer := nil;
  if SetStatus(GdipCloneBitmapArea(AX, AY, AWidth, AHeight, AFormat, FNative, Part)) = Ok then
    Result := TGPBitmap.CreateNative(Part, Ok)
  else
    Result := nil;
end;

function TGPBitmap.LockBits(const ARect: TGPRect; AFlags: UINT; AFormat: TPixelFormat;
  out ALockedBitmapData: TBitmapData): TStatus;
begin
  Result := SetStatus(GdipBitmapLockBits(FNative, @ARect, AFlags, AFormat, @ALockedBitmapData));
end;

function TGPBitmap.UnlockBits(var ALockedBitmapData: TBitmapData): TStatus;
begin
  Result := SetStatus(GdipBitmapUnlockBits(FNative, @ALockedBitmapData));
end;

function TGPBitmap.GetPixel(AX: Integer; AY: Integer; out AColor: ARGB): TStatus;
begin
  Result := SetStatus(GdipBitmapGetPixel(FNative, AX, AY, AColor));
end;

function TGPBitmap.SetPixel(AX: Integer; AY: Integer; AColor: ARGB): TStatus;
begin
  Result := SetStatus(GdipBitmapSetPixel(FNative, AX, AY, AColor));
end;

function TGPBitmap.SetResolution(AXdpi: Single; AYdpi: Single): TStatus;
begin
  Result := SetStatus(GdipBitmapSetResolution(FNative, AXdpi, AYdpi));
end;

constructor TGPBitmap.Create(const AGdiBitmapInfo: TBitmapInfo; AGdiBitmapData: Pointer);
begin
  inherited Create;
  FLastResult := GdipCreateBitmapFromGdiDib(@AGdiBitmapInfo, AGdiBitmapData, FNative);
end;

constructor TGPBitmap.Create(AHbm: HBITMAP; AHpal: HPALETTE);
begin
  inherited Create;
  FLastResult := GdipCreateBitmapFromHBITMAP(AHbm, AHpal, FNative);
end;

constructor TGPBitmap.Create(AHicon: HICON);
begin
  inherited Create;
  FLastResult := GdipCreateBitmapFromHICON(AHicon, FNative);
end;

constructor TGPBitmap.Create(AHInstance: HINST; const ABitmapName: string);
begin
  Create(AHInstance, PWideChar(ABitmapName));
end;

constructor TGPBitmap.Create(AHInstance: HINST; ABitmapName: PWideChar);
begin
  inherited Create;
  FLastResult := GdipCreateBitmapFromResource(AHInstance, ABitmapName, FNative);
end;

class function TGPBitmap.FromBITMAPINFO(const AGdiBitmapInfo: TBitmapInfo; AGdiBitmapData: Pointer): TGPBitmap;
begin
  Result := TGPBitmap.Create(AGdiBitmapInfo, AGdiBitmapData);
end;

class function TGPBitmap.FromHBITMAP(AHbm: HBITMAP; AHpal: HPALETTE): TGPBitmap;
begin
  Result := TGPBitmap.Create(AHbm, AHpal);
end;

class function TGPBitmap.FromHICON(AHicon: HICON): TGPBitmap;
begin
  Result := TGPBitmap.Create(AHicon);
end;

class function TGPBitmap.FromResource(AHInstance: HINST; const ABitmapName: string): TGPBitmap;
begin
  Result := TGPBitmap.Create(AHInstance, PWideChar(ABitmapName));
end;

class function TGPBitmap.FromResource(AHInstance: HINST; ABitmapName: PWideChar): TGPBitmap;
begin
  Result := TGPBitmap.Create(AHInstance, ABitmapName);
end;

function TGPBitmap.GetHBITMAP(AColorBackground: ARGB; out AHbmReturn: HBITMAP): TStatus;
begin
  Result := SetStatus(GdipCreateHBITMAPFromBitmap(FNative, AHbmReturn, AColorBackground));
end;

function TGPBitmap.GetHICON(out AHicon: HICON): TStatus;
begin
  Result := SetStatus(GdipCreateHICONFromBitmap(FNative, AHicon));
end;

{ TGPMetafile }

constructor TGPMetafile.Create(AHWmf: HMETAFILE; const AWmfPlaceableFileHeader: TWmfPlaceableFileHeader;
  ADeleteWmf: BOOL);
begin
  inherited Create;
  FLastResult := GdipCreateMetafileFromWmf(AHWmf, ADeleteWmf, @AWmfPlaceableFileHeader, FNative);
end;

constructor TGPMetafile.Create(AHandle: HDC);
begin
  if GetObjectType(AHandle) = OBJ_ENHMETAFILE then
    Create(AHandle, False)
  else
    Create(AHandle, EmfTypeEmfPlusDual);
end;

constructor TGPMetafile.Create(AHEmf: HENHMETAFILE; ADeleteEmf: BOOL);
begin
  inherited Create;
  FLastResult := GdipCreateMetafileFromEmf(AHEmf, ADeleteEmf, FNative);
end;

constructor TGPMetafile.Create(const AFilename: string);
begin
  inherited Create;
  FLastResult := GdipCreateMetafileFromFile(PWideChar(AFilename), FNative);
end;

constructor TGPMetafile.Create(const AFilename: string; const AWmfPlaceableFileHeader: TWmfPlaceableFileHeader);
begin
  inherited Create;
  FLastResult := GdipCreateMetafileFromWmfFile(PWideChar(AFilename), @AWmfPlaceableFileHeader, FNative);
end;

constructor TGPMetafile.Create(AStream: IStream);
begin
  inherited Create;
  FLastResult := GdipCreateMetafileFromStream(AStream, FNative);
end;

constructor TGPMetafile.Create(AReferenceHdc: HDC; AType: TEmfType; const ADescription: string);
begin
  inherited Create;
  FLastResult := GdipRecordMetafile(AReferenceHdc, AType, nil, MetafileFrameUnitGdi, PWideChar(ADescription), FNative);
end;

constructor TGPMetafile.Create(AReferenceHdc: HDC; const AFrameRect: TGPRectF; AFrameUnit: TMetafileFrameUnit;
  AType: TEmfType; const ADescription: string);
begin
  inherited Create;
  FLastResult := GdipRecordMetafile(AReferenceHdc, AType, @AFrameRect, AFrameUnit, PWideChar(ADescription), FNative);
end;

constructor TGPMetafile.Create(AReferenceHdc: HDC; const AFrameRect: TGPRect; AFrameUnit: TMetafileFrameUnit;
  AType: TEmfType; const ADescription: string);
begin
  inherited Create;
  FLastResult := GdipRecordMetafileI(AReferenceHdc, AType, @AFrameRect, AFrameUnit, PWideChar(ADescription), FNative);
end;

constructor TGPMetafile.Create(const AFileName: string; AReferenceHdc: HDC; AType: TEmfType;
  const ADescription: string);
begin
  inherited Create;
  FLastResult := GdipRecordMetafileFileName(PWideChar(AFileName), AReferenceHdc, AType, nil, MetafileFrameUnitGdi,
    PWideChar(ADescription), FNative);
end;

constructor TGPMetafile.Create(const AFileName: string; AReferenceHdc: HDC; const AFrameRect: TGPRectF;
  AFrameUnit: TMetafileFrameUnit; AType: TEmfType; const ADescription: string);
begin
  inherited Create;
  FLastResult := GdipRecordMetafileFileName(PWideChar(AFileName), AReferenceHdc, AType, @AFrameRect, AFrameUnit,
    PWideChar(ADescription), FNative);
end;

constructor TGPMetafile.Create(const AFileName: string; AReferenceHdc: HDC; const AFrameRect: TGPRect;
  AFrameUnit: TMetafileFrameUnit; AType: TEmfType; const ADescription: string);
begin
  inherited Create;
  FLastResult := GdipRecordMetafileFileNameI(PWideChar(AFileName), AReferenceHdc, AType, @AFrameRect, AFrameUnit,
    PWideChar(ADescription), FNative);
end;

constructor TGPMetafile.Create(AStream: IStream; AReferenceHdc: HDC; AType: TEmfType; const ADescription: string);
begin
  inherited Create;
  FLastResult := GdipRecordMetafileStream(AStream, AReferenceHdc, AType, nil, MetafileFrameUnitGdi,
    PWideChar(ADescription), FNative);
end;

constructor TGPMetafile.Create(AStream: IStream; AReferenceHdc: HDC; const AFrameRect: TGPRectF;
  AFrameUnit: TMetafileFrameUnit; AType: TEmfType; const ADescription: string);
begin
  inherited Create;
  FLastResult := GdipRecordMetafileStream(AStream, AReferenceHdc, AType, @AFrameRect, AFrameUnit,
    PWideChar(ADescription), FNative);
end;

constructor TGPMetafile.Create(AStream: IStream; AReferenceHdc: HDC; const AFrameRect: TGPRect;
  AFrameUnit: TMetafileFrameUnit; AType: TEmfType; const ADescription: string);
begin
  inherited Create;
  FLastResult := GdipRecordMetafileStreamI(AStream, AReferenceHdc, AType, @AFrameRect, AFrameUnit,
    PWideChar(ADescription), FNative);
end;

class function TGPMetafile.GetMetafileHeader(AHWmf: HMETAFILE; const AWmfPlaceableFileHeader: TWmfPlaceableFileHeader;
  AHeader: TMetafileHeader): TStatus;
begin
  Result := GdipGetMetafileHeaderFromWmf(AHWmf, @AWmfPlaceableFileHeader, AHeader);
end;

class function TGPMetafile.GetMetafileHeader(AHEmf: HENHMETAFILE; AHeader: TMetafileHeader): TStatus;
begin
  Result := GdipGetMetafileHeaderFromEmf(AHEmf, AHeader);
end;

class function TGPMetafile.GetMetafileHeader(const AFilename: string; AHeader: TMetafileHeader): TStatus;
begin
  Result := GdipGetMetafileHeaderFromFile(PWideChar(AFilename), AHeader);
end;

class function TGPMetafile.GetMetafileHeader(AStream: IStream; AHeader: TMetafileHeader): TStatus;
begin
  Result := GdipGetMetafileHeaderFromStream(AStream, AHeader);
end;

function TGPMetafile.GetMetafileHeader(AHeader: TMetafileHeader): TStatus;
begin
  Result := SetStatus(GdipGetMetafileHeaderFromMetafile(FNative, AHeader));
end;

function TGPMetafile.GetHENHMETAFILE: HENHMETAFILE;
begin
  Result := 0;
  SetStatus(GdipGetHemfFromMetafile(FNative, Result));
end;

function TGPMetafile.PlayRecord(ARecordType: TEmfPlusRecordType; AFlags: UINT; ADataSize: UINT; AData: PByte): TStatus;
begin
  Result := SetStatus(GdipPlayMetafileRecord(FNative, ARecordType, AFlags, ADataSize, AData));
end;

function TGPMetafile.SetDownLevelRasterizationLimit(AMetafileRasterizationLimitDpi: UINT): TStatus;
begin
  Result := SetStatus(GdipSetMetafileDownLevelRasterizationLimit(FNative, AMetafileRasterizationLimitDpi));
end;

function TGPMetafile.GetDownLevelRasterizationLimit: UINT;
begin
  Result := 0;
  SetStatus(GdipGetMetafileDownLevelRasterizationLimit(FNative, Result));
end;

class function TGPMetafile.EmfToWmfBits(AHemf: HENHMETAFILE; ACbData16: UINT; APData16: PByte; AIMapMode: Integer;
  AEFlags: TEmfToWmfBitsFlags): UINT;
begin
  Result := GdipEmfToWmfBits(AHemf, ACbData16, APData16, AIMapMode, Ord(AEFlags));
end;

{ TGPCachedBitmap }

procedure TGPCachedBitmap.DeleteNative;
begin
  GdipDeleteCachedBitmap(FNative);
end;

constructor TGPCachedBitmap.Create(ABitmap: TGPBitmap; AGraphics: TGPGraphics);
begin
  inherited Create;
  FLastResult := GdipCreateCachedBitmap(NativeOf(ABitmap), NativeOf(AGraphics), FNative);
end;

{ TGPBrush }

procedure TGPBrush.DeleteNative;
begin
  GdipDeleteBrush(FNative);
end;

function TGPBrush.Clone: TGPBrush;
begin
  var CopyNative: Pointer := nil;
  var CopyStatus := SetStatus(GdipCloneBrush(FNative, CopyNative));

  Result := TGPBrush(SameKind(CopyNative, CopyStatus));
end;

function TGPBrush.GetType: TBrushType;
begin
  Result := TBrushType(0);
  SetStatus(GdipGetBrushType(FNative, Result));
end;

{ TGPSolidBrush }

constructor TGPSolidBrush.Create(AColor: ARGB);
begin
  inherited Create;
  FLastResult := GdipCreateSolidFill(AColor, FNative);
end;

function TGPSolidBrush.GetColor(out AColor: ARGB): TStatus;
begin
  Result := SetStatus(GdipGetSolidFillColor(FNative, AColor));
end;

function TGPSolidBrush.SetColor(AColor: ARGB): TStatus;
begin
  Result := SetStatus(GdipSetSolidFillColor(FNative, AColor));
end;

{ TGPTextureBrush }

constructor TGPTextureBrush.Create(AImage: TGPImage; AWrapMode: TWrapMode);
begin
  inherited Create;
  FLastResult := GdipCreateTexture(NativeOf(AImage), AWrapMode, FNative);
end;

constructor TGPTextureBrush.Create(AImage: TGPImage; AWrapMode: TWrapMode; const ADstRect: TGPRectF);
begin
  inherited Create;
  FLastResult := GdipCreateTexture2(NativeOf(AImage), AWrapMode, ADstRect.X, ADstRect.Y, ADstRect.Width,
    ADstRect.Height, FNative);
end;

constructor TGPTextureBrush.Create(AImage: TGPImage; const ADstRect: TGPRectF; AImageAttributes: TGPImageAttributes);
begin
  inherited Create;
  FLastResult := GdipCreateTextureIA(NativeOf(AImage), NativeOf(AImageAttributes), ADstRect.X, ADstRect.Y,
    ADstRect.Width, ADstRect.Height, FNative);
end;

constructor TGPTextureBrush.Create(AImage: TGPImage; const ADstRect: TGPRect; AImageAttributes: TGPImageAttributes);
begin
  inherited Create;
  FLastResult := GdipCreateTextureIAI(NativeOf(AImage), NativeOf(AImageAttributes), ADstRect.X, ADstRect.Y,
    ADstRect.Width, ADstRect.Height, FNative);
end;

constructor TGPTextureBrush.Create(AImage: TGPImage; AWrapMode: TWrapMode; const ADstRect: TGPRect);
begin
  inherited Create;
  FLastResult := GdipCreateTexture2I(NativeOf(AImage), AWrapMode, ADstRect.X, ADstRect.Y, ADstRect.Width,
    ADstRect.Height, FNative);
end;

constructor TGPTextureBrush.Create(AImage: TGPImage; AWrapMode: TWrapMode; ADstX: Single; ADstY: Single;
  ADstWidth: Single; ADstHeight: Single);
begin
  inherited Create;
  FLastResult := GdipCreateTexture2(NativeOf(AImage), AWrapMode, ADstX, ADstY, ADstWidth, ADstHeight, FNative);
end;

constructor TGPTextureBrush.Create(AImage: TGPImage; AWrapMode: TWrapMode; ADstX: Integer; ADstY: Integer;
  ADstWidth: Integer; ADstHeight: Integer);
begin
  inherited Create;
  FLastResult := GdipCreateTexture2I(NativeOf(AImage), AWrapMode, ADstX, ADstY, ADstWidth, ADstHeight, FNative);
end;

function TGPTextureBrush.SetTransform(AMatrix: TGPMatrix): TStatus;
begin
  Result := SetStatus(GdipSetTextureTransform(FNative, NativeOf(AMatrix)));
end;

function TGPTextureBrush.GetTransform(AMatrix: TGPMatrix): TStatus;
begin
  Result := SetStatus(GdipGetTextureTransform(FNative, NativeOf(AMatrix)));
end;

function TGPTextureBrush.ResetTransform: TStatus;
begin
  Result := SetStatus(GdipResetTextureTransform(FNative));
end;

function TGPTextureBrush.MultiplyTransform(AMatrix: TGPMatrix; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipMultiplyTextureTransform(FNative, NativeOf(AMatrix), AOrder));
end;

function TGPTextureBrush.TranslateTransform(ADx: Single; ADy: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipTranslateTextureTransform(FNative, ADx, ADy, AOrder));
end;

function TGPTextureBrush.ScaleTransform(ASx: Single; ASy: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipScaleTextureTransform(FNative, ASx, ASy, AOrder));
end;

function TGPTextureBrush.RotateTransform(AAngle: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipRotateTextureTransform(FNative, AAngle, AOrder));
end;

function TGPTextureBrush.SetWrapMode(AWrapMode: TWrapMode): TStatus;
begin
  Result := SetStatus(GdipSetTextureWrapMode(FNative, AWrapMode));
end;

function TGPTextureBrush.GetWrapMode: TWrapMode;
begin
  Result := TWrapMode(0);
  SetStatus(GdipGetTextureWrapMode(FNative, Result));
end;

function TGPTextureBrush.GetImage: TGPImage;
begin
  var Picture: Pointer := nil;
  var PictureStatus := SetStatus(GdipGetTextureImage(FNative, Picture));

  Result := TGPImage.CreateNative(Picture, PictureStatus);
end;

{ TGPLinearGradientBrush }

constructor TGPLinearGradientBrush.Create(const APoint1: TGPPointF; const APoint2: TGPPointF; AColor1: ARGB;
  AColor2: ARGB);
begin
  inherited Create;
  FLastResult := GdipCreateLineBrush(@APoint1, @APoint2, AColor1, AColor2, WrapModeTile, FNative);
end;

constructor TGPLinearGradientBrush.Create(const APoint1: TGPPoint; const APoint2: TGPPoint; AColor1: ARGB;
  AColor2: ARGB);
begin
  inherited Create;
  FLastResult := GdipCreateLineBrushI(@APoint1, @APoint2, AColor1, AColor2, WrapModeTile, FNative);
end;

constructor TGPLinearGradientBrush.Create(const ARect: TGPRectF; AColor1: ARGB; AColor2: ARGB;
  AMode: TLinearGradientMode);
begin
  inherited Create;
  FLastResult := GdipCreateLineBrushFromRect(@ARect, AColor1, AColor2, AMode, WrapModeTile, FNative);
end;

constructor TGPLinearGradientBrush.Create(const ARect: TGPRect; AColor1: ARGB; AColor2: ARGB;
  AMode: TLinearGradientMode);
begin
  inherited Create;
  FLastResult := GdipCreateLineBrushFromRectI(@ARect, AColor1, AColor2, AMode, WrapModeTile, FNative);
end;

constructor TGPLinearGradientBrush.Create(const ARect: TGPRectF; AColor1: ARGB; AColor2: ARGB; AAngle: Single;
  AIsAngleScalable: BOOL);
begin
  inherited Create;
  FLastResult := GdipCreateLineBrushFromRectWithAngle(@ARect, AColor1, AColor2, AAngle, AIsAngleScalable,
    WrapModeTile, FNative);
end;

constructor TGPLinearGradientBrush.Create(const ARect: TGPRect; AColor1: ARGB; AColor2: ARGB; AAngle: Single;
  AIsAngleScalable: BOOL);
begin
  inherited Create;
  FLastResult := GdipCreateLineBrushFromRectWithAngleI(@ARect, AColor1, AColor2, AAngle, AIsAngleScalable,
    WrapModeTile, FNative);
end;

function TGPLinearGradientBrush.SetLinearColors(AColor1: ARGB; AColor2: ARGB): TStatus;
begin
  Result := SetStatus(GdipSetLineColors(FNative, AColor1, AColor2));
end;

function TGPLinearGradientBrush.GetLinearColors(out AColor1, AColor2: TGPColor): TStatus;
begin
  var Colors: array[0..1] of ARGB;
  Colors[0] := 0;
  Colors[1] := 0;
  Result := SetStatus(GdipGetLineColors(FNative, @Colors[0]));
  AColor1 := Colors[0];
  AColor2 := Colors[1];
end;

function TGPLinearGradientBrush.GetRectangle(out ARect: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipGetLineRect(FNative, @ARect));
end;

function TGPLinearGradientBrush.GetRectangle(out ARect: TGPRect): TStatus;
begin
  Result := SetStatus(GdipGetLineRectI(FNative, @ARect));
end;

function TGPLinearGradientBrush.SetGammaCorrection(AUseGammaCorrection: BOOL): TStatus;
begin
  Result := SetStatus(GdipSetLineGammaCorrection(FNative, AUseGammaCorrection));
end;

function TGPLinearGradientBrush.GetGammaCorrection: BOOL;
begin
  Result := False;
  SetStatus(GdipGetLineGammaCorrection(FNative, Result));
end;

function TGPLinearGradientBrush.GetBlendCount: Integer;
begin
  Result := 0;
  SetStatus(GdipGetLineBlendCount(FNative, Result));
end;

function TGPLinearGradientBrush.SetBlend(ABlendFactors: PSingle; ABlendPositions: PSingle; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipSetLineBlend(FNative, ABlendFactors, ABlendPositions, ACount));
end;

function TGPLinearGradientBrush.GetBlend(ABlendFactors: PSingle; ABlendPositions: PSingle; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipGetLineBlend(FNative, ABlendFactors, ABlendPositions, ACount));
end;

function TGPLinearGradientBrush.GetInterpolationColorCount: Integer;
begin
  Result := 0;
  SetStatus(GdipGetLinePresetBlendCount(FNative, Result));
end;

function TGPLinearGradientBrush.SetInterpolationColors(APresetColors: PGPColor; ABlendPositions: PSingle;
  ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipSetLinePresetBlend(FNative, APresetColors, ABlendPositions, ACount));
end;

function TGPLinearGradientBrush.GetInterpolationColors(APresetColors: PGPColor; ABlendPositions: PSingle;
  ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipGetLinePresetBlend(FNative, APresetColors, ABlendPositions, ACount));
end;

function TGPLinearGradientBrush.SetBlendBellShape(AFocus: Single; AScale: Single): TStatus;
begin
  Result := SetStatus(GdipSetLineSigmaBlend(FNative, AFocus, AScale));
end;

function TGPLinearGradientBrush.SetBlendTriangularShape(AFocus: Single; AScale: Single): TStatus;
begin
  Result := SetStatus(GdipSetLineLinearBlend(FNative, AFocus, AScale));
end;

function TGPLinearGradientBrush.SetTransform(AMatrix: TGPMatrix): TStatus;
begin
  Result := SetStatus(GdipSetLineTransform(FNative, NativeOf(AMatrix)));
end;

function TGPLinearGradientBrush.GetTransform(AMatrix: TGPMatrix): TStatus;
begin
  Result := SetStatus(GdipGetLineTransform(FNative, NativeOf(AMatrix)));
end;

function TGPLinearGradientBrush.ResetTransform: TStatus;
begin
  Result := SetStatus(GdipResetLineTransform(FNative));
end;

function TGPLinearGradientBrush.MultiplyTransform(AMatrix: TGPMatrix; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipMultiplyLineTransform(FNative, NativeOf(AMatrix), AOrder));
end;

function TGPLinearGradientBrush.TranslateTransform(ADx: Single; ADy: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipTranslateLineTransform(FNative, ADx, ADy, AOrder));
end;

function TGPLinearGradientBrush.ScaleTransform(ASx: Single; ASy: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipScaleLineTransform(FNative, ASx, ASy, AOrder));
end;

function TGPLinearGradientBrush.RotateTransform(AAngle: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipRotateLineTransform(FNative, AAngle, AOrder));
end;

function TGPLinearGradientBrush.SetWrapMode(AWrapMode: TWrapMode): TStatus;
begin
  Result := SetStatus(GdipSetLineWrapMode(FNative, AWrapMode));
end;

function TGPLinearGradientBrush.GetWrapMode: TWrapMode;
begin
  Result := TWrapMode(0);
  SetStatus(GdipGetLineWrapMode(FNative, Result));
end;

{ TGPHatchBrush }

constructor TGPHatchBrush.Create(AHatchStyle: THatchStyle; AForeColor: ARGB; ABackColor: ARGB);
begin
  inherited Create;
  FLastResult := GdipCreateHatchBrush(Ord(AHatchStyle), AForeColor, ABackColor, FNative);
end;

function TGPHatchBrush.GetHatchStyle: THatchStyle;
begin
  Result := THatchStyle(0);
  SetStatus(GdipGetHatchStyle(FNative, Result));
end;

function TGPHatchBrush.GetForegroundColor(out AColor: ARGB): TStatus;
begin
  Result := SetStatus(GdipGetHatchForegroundColor(FNative, AColor));
end;

function TGPHatchBrush.GetBackgroundColor(out AColor: ARGB): TStatus;
begin
  Result := SetStatus(GdipGetHatchBackgroundColor(FNative, AColor));
end;

{ TGPGraphicsPath }

procedure TGPGraphicsPath.DeleteNative;
begin
  GdipDeletePath(FNative);
end;

constructor TGPGraphicsPath.Create(AFillMode: TFillMode);
begin
  inherited Create;
  FLastResult := GdipCreatePath(AFillMode, FNative);
end;

constructor TGPGraphicsPath.Create(APoints: PGPPointF; ATypes: PByte; ACount: Integer; AFillMode: TFillMode);
begin
  inherited Create;
  FLastResult := GdipCreatePath2(APoints, ATypes, ACount, AFillMode, FNative);
end;

constructor TGPGraphicsPath.Create(APoints: PGPPoint; ATypes: PByte; ACount: Integer; AFillMode: TFillMode);
begin
  inherited Create;
  FLastResult := GdipCreatePath2I(APoints, ATypes, ACount, AFillMode, FNative);
end;

function TGPGraphicsPath.Clone: TGPGraphicsPath;
begin
  var CopyNative: Pointer := nil;
  var CopyStatus := SetStatus(GdipClonePath(FNative, CopyNative));

  Result := TGPGraphicsPath(SameKind(CopyNative, CopyStatus));
end;

function TGPGraphicsPath.Reset: TStatus;
begin
  Result := SetStatus(GdipResetPath(FNative));
end;

function TGPGraphicsPath.GetFillMode: TFillMode;
begin
  Result := FillModeAlternate;
  SetStatus(GdipGetPathFillMode(FNative, Result));
end;

function TGPGraphicsPath.SetFillMode(AFillmode: TFillMode): TStatus;
begin
  Result := SetStatus(GdipSetPathFillMode(FNative, AFillmode));
end;

function TGPGraphicsPath.GetPathData(APathData: TPathData): TStatus;
begin
  if APathData = nil then
    Exit(SetStatus(InvalidParameter));

  FreeMem(APathData.Points);
  APathData.Points := nil;
  FreeMem(APathData.Types);
  APathData.Types := nil;
  APathData.Count := 0;

  var PointCount := 0;
  Result := SetStatus(GdipGetPointCount(FNative, PointCount));
  if (Result <> Ok) or (PointCount <= 0) then
    Exit;

  GetMem(APathData.Points, PointCount * SizeOf(TGPPointF));
  GetMem(APathData.Types, PointCount);
  APathData.Count := PointCount;
  Result := SetStatus(GdipGetPathData(FNative, APathData));
end;

function TGPGraphicsPath.StartFigure: TStatus;
begin
  Result := SetStatus(GdipStartPathFigure(FNative));
end;

function TGPGraphicsPath.CloseFigure: TStatus;
begin
  Result := SetStatus(GdipClosePathFigure(FNative));
end;

function TGPGraphicsPath.CloseAllFigures: TStatus;
begin
  Result := SetStatus(GdipClosePathFigures(FNative));
end;

function TGPGraphicsPath.SetMarker: TStatus;
begin
  Result := SetStatus(GdipSetPathMarker(FNative));
end;

function TGPGraphicsPath.ClearMarkers: TStatus;
begin
  Result := SetStatus(GdipClearPathMarkers(FNative));
end;

function TGPGraphicsPath.Reverse: TStatus;
begin
  Result := SetStatus(GdipReversePath(FNative));
end;

function TGPGraphicsPath.GetLastPoint(out ALastPoint: TGPPointF): TStatus;
begin
  Result := SetStatus(GdipGetPathLastPoint(FNative, @ALastPoint));
end;

function TGPGraphicsPath.AddLine(const APt1: TGPPointF; const APt2: TGPPointF): TStatus;
begin
  Result := AddLine(APt1.X, APt1.Y, APt2.X, APt2.Y);
end;

function TGPGraphicsPath.AddLine(AX1: Single; AY1: Single; AX2: Single; AY2: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathLine(FNative, AX1, AY1, AX2, AY2));
end;

function TGPGraphicsPath.AddLines(APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathLine2(FNative, APoints, ACount));
end;

function TGPGraphicsPath.AddLine(const APt1: TGPPoint; const APt2: TGPPoint): TStatus;
begin
  Result := AddLine(APt1.X, APt1.Y, APt2.X, APt2.Y);
end;

function TGPGraphicsPath.AddLine(AX1: Integer; AY1: Integer; AX2: Integer; AY2: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathLineI(FNative, AX1, AY1, AX2, AY2));
end;

function TGPGraphicsPath.AddLines(APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathLine2I(FNative, APoints, ACount));
end;

function TGPGraphicsPath.AddArc(const ARect: TGPRectF; AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := AddArc(ARect.X, ARect.Y, ARect.Width, ARect.Height, AStartAngle, ASweepAngle);
end;

function TGPGraphicsPath.AddArc(AX: Single; AY: Single; AWidth: Single; AHeight: Single; AStartAngle: Single;
  ASweepAngle: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathArc(FNative, AX, AY, AWidth, AHeight, AStartAngle, ASweepAngle));
end;

function TGPGraphicsPath.AddArc(const ARect: TGPRect; AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := AddArc(ARect.X, ARect.Y, ARect.Width, ARect.Height, AStartAngle, ASweepAngle);
end;

function TGPGraphicsPath.AddArc(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AStartAngle: Single;
  ASweepAngle: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathArcI(FNative, AX, AY, AWidth, AHeight, AStartAngle, ASweepAngle));
end;

function TGPGraphicsPath.AddBezier(const APt1: TGPPointF; const APt2: TGPPointF; const APt3: TGPPointF;
  const APt4: TGPPointF): TStatus;
begin
  Result := AddBezier(APt1.X, APt1.Y, APt2.X, APt2.Y, APt3.X, APt3.Y, APt4.X, APt4.Y);
end;

function TGPGraphicsPath.AddBezier(AX1: Single; AY1: Single; AX2: Single; AY2: Single; AX3: Single; AY3: Single;
  AX4: Single; AY4: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathBezier(FNative, AX1, AY1, AX2, AY2, AX3, AY3, AX4, AY4));
end;

function TGPGraphicsPath.AddBeziers(APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathBeziers(FNative, APoints, ACount));
end;

function TGPGraphicsPath.AddBezier(const APt1: TGPPoint; const APt2: TGPPoint; const APt3: TGPPoint;
  const APt4: TGPPoint): TStatus;
begin
  Result := AddBezier(APt1.X, APt1.Y, APt2.X, APt2.Y, APt3.X, APt3.Y, APt4.X, APt4.Y);
end;

function TGPGraphicsPath.AddBezier(AX1: Integer; AY1: Integer; AX2: Integer; AY2: Integer; AX3: Integer; AY3: Integer;
  AX4: Integer; AY4: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathBezierI(FNative, AX1, AY1, AX2, AY2, AX3, AY3, AX4, AY4));
end;

function TGPGraphicsPath.AddBeziers(APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathBeziersI(FNative, APoints, ACount));
end;

function TGPGraphicsPath.AddCurve(APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathCurve(FNative, APoints, ACount));
end;

function TGPGraphicsPath.AddCurve(APoints: PGPPointF; ACount: Integer; ATension: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathCurve2(FNative, APoints, ACount, ATension));
end;

function TGPGraphicsPath.AddCurve(APoints: PGPPointF; ACount: Integer; AOffset: Integer; ANumberOfSegments: Integer;
  ATension: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathCurve3(FNative, APoints, ACount, AOffset, ANumberOfSegments, ATension));
end;

function TGPGraphicsPath.AddCurve(APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathCurveI(FNative, APoints, ACount));
end;

function TGPGraphicsPath.AddCurve(APoints: PGPPoint; ACount: Integer; ATension: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathCurve2I(FNative, APoints, ACount, ATension));
end;

function TGPGraphicsPath.AddCurve(APoints: PGPPoint; ACount: Integer; AOffset: Integer; ANumberOfSegments: Integer;
  ATension: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathCurve3I(FNative, APoints, ACount, AOffset, ANumberOfSegments, ATension));
end;

function TGPGraphicsPath.AddClosedCurve(APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathClosedCurve(FNative, APoints, ACount));
end;

function TGPGraphicsPath.AddClosedCurve(APoints: PGPPointF; ACount: Integer; ATension: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathClosedCurve2(FNative, APoints, ACount, ATension));
end;

function TGPGraphicsPath.AddClosedCurve(APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathClosedCurveI(FNative, APoints, ACount));
end;

function TGPGraphicsPath.AddClosedCurve(APoints: PGPPoint; ACount: Integer; ATension: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathClosedCurve2I(FNative, APoints, ACount, ATension));
end;

function TGPGraphicsPath.AddRectangle(const ARect: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipAddPathRectangle(FNative, ARect.X, ARect.Y, ARect.Width, ARect.Height));
end;

function TGPGraphicsPath.AddRectangles(ARects: PGPRectF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathRectangles(FNative, ARects, ACount));
end;

function TGPGraphicsPath.AddRectangle(const ARect: TGPRect): TStatus;
begin
  Result := SetStatus(GdipAddPathRectangleI(FNative, ARect.X, ARect.Y, ARect.Width, ARect.Height));
end;

function TGPGraphicsPath.AddRectangles(ARects: PGPRect; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathRectanglesI(FNative, ARects, ACount));
end;

function TGPGraphicsPath.AddEllipse(const ARect: TGPRectF): TStatus;
begin
  Result := AddEllipse(ARect.X, ARect.Y, ARect.Width, ARect.Height);
end;

function TGPGraphicsPath.AddEllipse(AX: Single; AY: Single; AWidth: Single; AHeight: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathEllipse(FNative, AX, AY, AWidth, AHeight));
end;

function TGPGraphicsPath.AddEllipse(const ARect: TGPRect): TStatus;
begin
  Result := AddEllipse(ARect.X, ARect.Y, ARect.Width, ARect.Height);
end;

function TGPGraphicsPath.AddEllipse(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathEllipseI(FNative, AX, AY, AWidth, AHeight));
end;

function TGPGraphicsPath.AddPie(const ARect: TGPRectF; AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := AddPie(ARect.X, ARect.Y, ARect.Width, ARect.Height, AStartAngle, ASweepAngle);
end;

function TGPGraphicsPath.AddPie(AX: Single; AY: Single; AWidth: Single; AHeight: Single; AStartAngle: Single;
  ASweepAngle: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathPie(FNative, AX, AY, AWidth, AHeight, AStartAngle, ASweepAngle));
end;

function TGPGraphicsPath.AddPie(const ARect: TGPRect; AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := AddPie(ARect.X, ARect.Y, ARect.Width, ARect.Height, AStartAngle, ASweepAngle);
end;

function TGPGraphicsPath.AddPie(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer; AStartAngle: Single;
  ASweepAngle: Single): TStatus;
begin
  Result := SetStatus(GdipAddPathPieI(FNative, AX, AY, AWidth, AHeight, AStartAngle, ASweepAngle));
end;

function TGPGraphicsPath.AddPolygon(APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathPolygon(FNative, APoints, ACount));
end;

function TGPGraphicsPath.AddPolygon(APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipAddPathPolygonI(FNative, APoints, ACount));
end;

function TGPGraphicsPath.AddPath(AAddingPath: TGPGraphicsPath; AConnect: BOOL): TStatus;
begin
  Result := SetStatus(GdipAddPathPath(FNative, NativeOf(AAddingPath), AConnect));
end;

function TGPGraphicsPath.AddString(const AString: string; ALength: Integer; AFamily: TGPFontFamily; AStyle: Integer;
  AEmSize: Single; const AOrigin: TGPPointF; AFormat: TGPStringFormat): TStatus;
begin
  var LayoutRect := MakeRect(AOrigin.X, AOrigin.Y, 0.0, 0.0);
  Result := SetStatus(GdipAddPathString(FNative, PWideChar(AString), ALength, NativeOf(AFamily), AStyle, AEmSize,
    @LayoutRect, NativeOf(AFormat)));
end;

function TGPGraphicsPath.AddString(const AString: string; ALength: Integer; AFamily: TGPFontFamily; AStyle: Integer;
  AEmSize: Single; const ALayoutRect: TGPRectF; AFormat: TGPStringFormat): TStatus;
begin
  Result := SetStatus(GdipAddPathString(FNative, PWideChar(AString), ALength, NativeOf(AFamily), AStyle, AEmSize,
    @ALayoutRect, NativeOf(AFormat)));
end;

function TGPGraphicsPath.AddString(const AString: string; ALength: Integer; AFamily: TGPFontFamily; AStyle: Integer;
  AEmSize: Single; const AOrigin: TGPPoint; AFormat: TGPStringFormat): TStatus;
begin
  var LayoutRect := MakeRect(AOrigin.X, AOrigin.Y, 0, 0);
  Result := SetStatus(GdipAddPathStringI(FNative, PWideChar(AString), ALength, NativeOf(AFamily), AStyle, AEmSize,
    @LayoutRect, NativeOf(AFormat)));
end;

function TGPGraphicsPath.AddString(const AString: string; ALength: Integer; AFamily: TGPFontFamily; AStyle: Integer;
  AEmSize: Single; const ALayoutRect: TGPRect; AFormat: TGPStringFormat): TStatus;
begin
  Result := SetStatus(GdipAddPathStringI(FNative, PWideChar(AString), ALength, NativeOf(AFamily), AStyle, AEmSize,
    @ALayoutRect, NativeOf(AFormat)));
end;

function TGPGraphicsPath.Transform(AMatrix: TGPMatrix): TStatus;
begin
  if AMatrix = nil then
    Exit(Ok);

  Result := SetStatus(GdipTransformPath(FNative, AMatrix.FNative));
end;

function TGPGraphicsPath.GetBounds(out ABounds: TGPRectF; AMatrix: TGPMatrix; APen: TGPPen): TStatus;
begin
  Result := SetStatus(GdipGetPathWorldBounds(FNative, @ABounds, NativeOf(AMatrix), NativeOf(APen)));
end;

function TGPGraphicsPath.GetBounds(out ABounds: TGPRect; AMatrix: TGPMatrix; APen: TGPPen): TStatus;
begin
  Result := SetStatus(GdipGetPathWorldBoundsI(FNative, @ABounds, NativeOf(AMatrix), NativeOf(APen)));
end;

function TGPGraphicsPath.Flatten(AMatrix: TGPMatrix; AFlatness: Single): TStatus;
begin
  Result := SetStatus(GdipFlattenPath(FNative, NativeOf(AMatrix), AFlatness));
end;

function TGPGraphicsPath.Widen(APen: TGPPen; AMatrix: TGPMatrix; AFlatness: Single): TStatus;
begin
  Result := SetStatus(GdipWidenPath(FNative, NativeOf(APen), NativeOf(AMatrix), AFlatness));
end;

function TGPGraphicsPath.Outline(AMatrix: TGPMatrix; AFlatness: Single): TStatus;
begin
  Result := SetStatus(GdipWindingModeOutline(FNative, NativeOf(AMatrix), AFlatness));
end;

function TGPGraphicsPath.Warp(ADestPoints: PGPPointF; ACount: Integer; const ASrcRect: TGPRectF; AMatrix: TGPMatrix;
  AWarpMode: TWarpMode; AFlatness: Single): TStatus;
begin
  Result := SetStatus(GdipWarpPath(FNative, NativeOf(AMatrix), ADestPoints, ACount, ASrcRect.X, ASrcRect.Y,
    ASrcRect.Width, ASrcRect.Height, AWarpMode, AFlatness));
end;

function TGPGraphicsPath.GetPointCount: Integer;
begin
  Result := 0;
  SetStatus(GdipGetPointCount(FNative, Result));
end;

function TGPGraphicsPath.GetPathTypes(ATypes: PByte; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipGetPathTypes(FNative, ATypes, ACount));
end;

function TGPGraphicsPath.GetPathPoints(APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipGetPathPoints(FNative, APoints, ACount));
end;

function TGPGraphicsPath.GetPathPoints(APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipGetPathPointsI(FNative, APoints, ACount));
end;

function TGPGraphicsPath.IsVisible(const APoint: TGPPointF; AG: TGPGraphics): BOOL;
begin
  Result := IsVisible(APoint.X, APoint.Y, AG);
end;

function TGPGraphicsPath.IsVisible(AX: Single; AY: Single; AG: TGPGraphics): BOOL;
begin
  Result := False;
  SetStatus(GdipIsVisiblePathPoint(FNative, AX, AY, NativeOf(AG), Result));
end;

function TGPGraphicsPath.IsVisible(const APoint: TGPPoint; AG: TGPGraphics): BOOL;
begin
  Result := IsVisible(APoint.X, APoint.Y, AG);
end;

function TGPGraphicsPath.IsVisible(AX: Integer; AY: Integer; AG: TGPGraphics): BOOL;
begin
  Result := False;
  SetStatus(GdipIsVisiblePathPointI(FNative, AX, AY, NativeOf(AG), Result));
end;

function TGPGraphicsPath.IsOutlineVisible(const APoint: TGPPointF; APen: TGPPen; AG: TGPGraphics): BOOL;
begin
  Result := IsOutlineVisible(APoint.X, APoint.Y, APen, AG);
end;

function TGPGraphicsPath.IsOutlineVisible(AX: Single; AY: Single; APen: TGPPen; AG: TGPGraphics): BOOL;
begin
  Result := False;
  SetStatus(GdipIsOutlineVisiblePathPoint(FNative, AX, AY, NativeOf(APen), NativeOf(AG), Result));
end;

function TGPGraphicsPath.IsOutlineVisible(const APoint: TGPPoint; APen: TGPPen; AG: TGPGraphics): BOOL;
begin
  Result := IsOutlineVisible(APoint.X, APoint.Y, APen, AG);
end;

function TGPGraphicsPath.IsOutlineVisible(AX: Integer; AY: Integer; APen: TGPPen; AG: TGPGraphics): BOOL;
begin
  Result := False;
  SetStatus(GdipIsOutlineVisiblePathPointI(FNative, AX, AY, NativeOf(APen), NativeOf(AG), Result));
end;

{ TGPCustomLineCap }

procedure TGPCustomLineCap.DeleteNative;
begin
  GdipDeleteCustomLineCap(FNative);
end;

constructor TGPCustomLineCap.Create(AFillPath: TGPGraphicsPath; AStrokePath: TGPGraphicsPath; ABaseCap: TLineCap;
  ABaseInset: Single);
begin
  inherited Create;
  FLastResult := GdipCreateCustomLineCap(NativeOf(AFillPath), NativeOf(AStrokePath), ABaseCap, ABaseInset, FNative);
end;

function TGPCustomLineCap.Clone: TGPCustomLineCap;
begin
  var CopyNative: Pointer := nil;
  var CopyStatus := SetStatus(GdipCloneCustomLineCap(FNative, CopyNative));

  Result := TGPCustomLineCap(SameKind(CopyNative, CopyStatus));
end;

function TGPCustomLineCap.SetStrokeCap(AStrokeCap: TLineCap): TStatus;
begin
  Result := SetStrokeCaps(AStrokeCap, AStrokeCap);
end;

function TGPCustomLineCap.SetStrokeCaps(AStartCap: TLineCap; AEndCap: TLineCap): TStatus;
begin
  Result := SetStatus(GdipSetCustomLineCapStrokeCaps(FNative, AStartCap, AEndCap));
end;

function TGPCustomLineCap.GetStrokeCaps(out AStartCap: TLineCap; out AEndCap: TLineCap): TStatus;
begin
  Result := SetStatus(GdipGetCustomLineCapStrokeCaps(FNative, AStartCap, AEndCap));
end;

function TGPCustomLineCap.SetStrokeJoin(ALineJoin: TLineJoin): TStatus;
begin
  Result := SetStatus(GdipSetCustomLineCapStrokeJoin(FNative, ALineJoin));
end;

function TGPCustomLineCap.GetStrokeJoin: TLineJoin;
begin
  Result := TLineJoin(0);
  SetStatus(GdipGetCustomLineCapStrokeJoin(FNative, Result));
end;

function TGPCustomLineCap.SetBaseCap(ABaseCap: TLineCap): TStatus;
begin
  Result := SetStatus(GdipSetCustomLineCapBaseCap(FNative, ABaseCap));
end;

function TGPCustomLineCap.GetBaseCap: TLineCap;
begin
  Result := TLineCap(0);
  SetStatus(GdipGetCustomLineCapBaseCap(FNative, Result));
end;

function TGPCustomLineCap.SetBaseInset(AInset: Single): TStatus;
begin
  Result := SetStatus(GdipSetCustomLineCapBaseInset(FNative, AInset));
end;

function TGPCustomLineCap.GetBaseInset: Single;
begin
  Result := 0;
  SetStatus(GdipGetCustomLineCapBaseInset(FNative, Result));
end;

function TGPCustomLineCap.SetWidthScale(AWidthScale: Single): TStatus;
begin
  Result := SetStatus(GdipSetCustomLineCapWidthScale(FNative, AWidthScale));
end;

function TGPCustomLineCap.GetWidthScale: Single;
begin
  Result := 0;
  SetStatus(GdipGetCustomLineCapWidthScale(FNative, Result));
end;

{ TGPAdjustableArrowCap }

constructor TGPAdjustableArrowCap.Create(AHeight: Single; AWidth: Single; AIsFilled: BOOL);
begin
  inherited Create;
  FLastResult := GdipCreateAdjustableArrowCap(AHeight, AWidth, AIsFilled, FNative);
end;

function TGPAdjustableArrowCap.SetHeight(AHeight: Single): TStatus;
begin
  Result := SetStatus(GdipSetAdjustableArrowCapHeight(FNative, AHeight));
end;

function TGPAdjustableArrowCap.GetHeight: Single;
begin
  Result := 0;
  SetStatus(GdipGetAdjustableArrowCapHeight(FNative, Result));
end;

function TGPAdjustableArrowCap.SetWidth(AWidth: Single): TStatus;
begin
  Result := SetStatus(GdipSetAdjustableArrowCapWidth(FNative, AWidth));
end;

function TGPAdjustableArrowCap.GetWidth: Single;
begin
  Result := 0;
  SetStatus(GdipGetAdjustableArrowCapWidth(FNative, Result));
end;

function TGPAdjustableArrowCap.SetMiddleInset(AMiddleInset: Single): TStatus;
begin
  Result := SetStatus(GdipSetAdjustableArrowCapMiddleInset(FNative, AMiddleInset));
end;

function TGPAdjustableArrowCap.GetMiddleInset: Single;
begin
  Result := 0;
  SetStatus(GdipGetAdjustableArrowCapMiddleInset(FNative, Result));
end;

function TGPAdjustableArrowCap.SetFillState(AIsFilled: BOOL): TStatus;
begin
  Result := SetStatus(GdipSetAdjustableArrowCapFillState(FNative, AIsFilled));
end;

function TGPAdjustableArrowCap.IsFilled: BOOL;
begin
  Result := False;
  SetStatus(GdipGetAdjustableArrowCapFillState(FNative, Result));
end;

{ TGPPathGradientBrush }

constructor TGPPathGradientBrush.Create(APoints: PGPPointF; ACount: Integer; AWrapMode: TWrapMode);
begin
  inherited Create;
  FLastResult := GdipCreatePathGradient(APoints, ACount, AWrapMode, FNative);
end;

constructor TGPPathGradientBrush.Create(APoints: PGPPoint; ACount: Integer; AWrapMode: TWrapMode);
begin
  inherited Create;
  FLastResult := GdipCreatePathGradientI(APoints, ACount, AWrapMode, FNative);
end;

constructor TGPPathGradientBrush.Create(APath: TGPGraphicsPath);
begin
  inherited Create;
  FLastResult := GdipCreatePathGradientFromPath(NativeOf(APath), FNative);
end;

function TGPPathGradientBrush.GetCenterColor(out AColor: ARGB): TStatus;
begin
  Result := SetStatus(GdipGetPathGradientCenterColor(FNative, AColor));
end;

function TGPPathGradientBrush.SetCenterColor(AColor: ARGB): TStatus;
begin
  Result := SetStatus(GdipSetPathGradientCenterColor(FNative, AColor));
end;

function TGPPathGradientBrush.GetPointCount: Integer;
begin
  Result := 0;
  SetStatus(GdipGetPathGradientPointCount(FNative, Result));
end;

function TGPPathGradientBrush.GetSurroundColorCount: Integer;
begin
  Result := 0;
  SetStatus(GdipGetPathGradientSurroundColorCount(FNative, Result));
end;

function TGPPathGradientBrush.GetSurroundColors(AColors: PGPColor; var ACount: Integer): TStatus;
begin
  if AColors = nil then
    Exit(SetStatus(InvalidParameter));

  { GDI+ writes a colour for every point, however many of them are set }
  var PointCount := GetPointCount;
  if (PointCount <= 0) or (ACount < GetSurroundColorCount) then
    Exit(SetStatus(InsufficientBuffer));

  var Colors: TArray<ARGB>;
  SetLength(Colors, PointCount);
  var Found := PointCount;
  Result := SetStatus(GdipGetPathGradientSurroundColorsWithCount(FNative, @Colors[0], Found));
  if Result <> Ok then
    Exit;

  if Found > ACount then
    Exit(SetStatus(InsufficientBuffer));

  Move(Colors[0], AColors^, Found * SizeOf(ARGB));
  ACount := Found;
end;

function TGPPathGradientBrush.SetSurroundColors(AColors: PGPColor; var ACount: Integer): TStatus;
begin
  if (AColors = nil) or (ACount <= 0) or (ACount > GetPointCount) then
    Exit(SetStatus(InvalidParameter));

  Result := SetStatus(GdipSetPathGradientSurroundColorsWithCount(FNative, AColors, ACount));
end;

function TGPPathGradientBrush.GetGraphicsPath(APath: TGPGraphicsPath): TStatus;
begin
  Result := SetStatus(GdipGetPathGradientPath(FNative, NativeOf(APath)));
end;

function TGPPathGradientBrush.SetGraphicsPath(APath: TGPGraphicsPath): TStatus;
begin
  Result := SetStatus(GdipSetPathGradientPath(FNative, NativeOf(APath)));
end;

function TGPPathGradientBrush.GetCenterPoint(out APoint: TGPPointF): TStatus;
begin
  Result := SetStatus(GdipGetPathGradientCenterPoint(FNative, @APoint));
end;

function TGPPathGradientBrush.GetCenterPoint(out APoint: TGPPoint): TStatus;
begin
  Result := SetStatus(GdipGetPathGradientCenterPointI(FNative, @APoint));
end;

function TGPPathGradientBrush.SetCenterPoint(const APoint: TGPPointF): TStatus;
begin
  Result := SetStatus(GdipSetPathGradientCenterPoint(FNative, @APoint));
end;

function TGPPathGradientBrush.SetCenterPoint(const APoint: TGPPoint): TStatus;
begin
  Result := SetStatus(GdipSetPathGradientCenterPointI(FNative, @APoint));
end;

function TGPPathGradientBrush.GetRectangle(out ARect: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipGetPathGradientRect(FNative, @ARect));
end;

function TGPPathGradientBrush.GetRectangle(out ARect: TGPRect): TStatus;
begin
  Result := SetStatus(GdipGetPathGradientRectI(FNative, @ARect));
end;

function TGPPathGradientBrush.SetGammaCorrection(AUseGammaCorrection: BOOL): TStatus;
begin
  Result := SetStatus(GdipSetPathGradientGammaCorrection(FNative, AUseGammaCorrection));
end;

function TGPPathGradientBrush.GetGammaCorrection: BOOL;
begin
  Result := False;
  SetStatus(GdipGetPathGradientGammaCorrection(FNative, Result));
end;

function TGPPathGradientBrush.GetBlendCount: Integer;
begin
  Result := 0;
  SetStatus(GdipGetPathGradientBlendCount(FNative, Result));
end;

function TGPPathGradientBrush.GetBlend(ABlendFactors: PSingle; ABlendPositions: PSingle; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipGetPathGradientBlend(FNative, ABlendFactors, ABlendPositions, ACount));
end;

function TGPPathGradientBrush.SetBlend(ABlendFactors: PSingle; ABlendPositions: PSingle; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipSetPathGradientBlend(FNative, ABlendFactors, ABlendPositions, ACount));
end;

function TGPPathGradientBrush.GetInterpolationColorCount: Integer;
begin
  Result := 0;
  SetStatus(GdipGetPathGradientPresetBlendCount(FNative, Result));
end;

function TGPPathGradientBrush.SetInterpolationColors(APresetColors: PGPColor; ABlendPositions: PSingle;
  ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipSetPathGradientPresetBlend(FNative, APresetColors, ABlendPositions, ACount));
end;

function TGPPathGradientBrush.GetInterpolationColors(APresetColors: PGPColor; ABlendPositions: PSingle;
  ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipGetPathGradientPresetBlend(FNative, APresetColors, ABlendPositions, ACount));
end;

function TGPPathGradientBrush.SetBlendBellShape(AFocus: Single; AScale: Single): TStatus;
begin
  Result := SetStatus(GdipSetPathGradientSigmaBlend(FNative, AFocus, AScale));
end;

function TGPPathGradientBrush.SetBlendTriangularShape(AFocus: Single; AScale: Single): TStatus;
begin
  Result := SetStatus(GdipSetPathGradientLinearBlend(FNative, AFocus, AScale));
end;

function TGPPathGradientBrush.GetTransform(AMatrix: TGPMatrix): TStatus;
begin
  Result := SetStatus(GdipGetPathGradientTransform(FNative, NativeOf(AMatrix)));
end;

function TGPPathGradientBrush.SetTransform(AMatrix: TGPMatrix): TStatus;
begin
  Result := SetStatus(GdipSetPathGradientTransform(FNative, NativeOf(AMatrix)));
end;

function TGPPathGradientBrush.ResetTransform: TStatus;
begin
  Result := SetStatus(GdipResetPathGradientTransform(FNative));
end;

function TGPPathGradientBrush.MultiplyTransform(AMatrix: TGPMatrix; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipMultiplyPathGradientTransform(FNative, NativeOf(AMatrix), AOrder));
end;

function TGPPathGradientBrush.TranslateTransform(ADx: Single; ADy: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipTranslatePathGradientTransform(FNative, ADx, ADy, AOrder));
end;

function TGPPathGradientBrush.ScaleTransform(ASx: Single; ASy: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipScalePathGradientTransform(FNative, ASx, ASy, AOrder));
end;

function TGPPathGradientBrush.RotateTransform(AAngle: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipRotatePathGradientTransform(FNative, AAngle, AOrder));
end;

function TGPPathGradientBrush.GetFocusScales(out AXScale: Single; out AYScale: Single): TStatus;
begin
  Result := SetStatus(GdipGetPathGradientFocusScales(FNative, AXScale, AYScale));
end;

function TGPPathGradientBrush.SetFocusScales(AXScale: Single; AYScale: Single): TStatus;
begin
  Result := SetStatus(GdipSetPathGradientFocusScales(FNative, AXScale, AYScale));
end;

function TGPPathGradientBrush.GetWrapMode: TWrapMode;
begin
  Result := TWrapMode(0);
  SetStatus(GdipGetPathGradientWrapMode(FNative, Result));
end;

function TGPPathGradientBrush.SetWrapMode(AWrapMode: TWrapMode): TStatus;
begin
  Result := SetStatus(GdipSetPathGradientWrapMode(FNative, AWrapMode));
end;

{ TGPGraphicsPathIterator }

procedure TGPGraphicsPathIterator.DeleteNative;
begin
  GdipDeletePathIter(FNative);
end;

constructor TGPGraphicsPathIterator.Create(APath: TGPGraphicsPath);
begin
  inherited Create;
  FLastResult := GdipCreatePathIter(FNative, NativeOf(APath));
end;

function TGPGraphicsPathIterator.NextSubpath(out AStartIndex: Integer; out AEndIndex: Integer;
  out AIsClosed: BOOL): Integer;
begin
  Result := 0;
  SetStatus(GdipPathIterNextSubpath(FNative, Result, AStartIndex, AEndIndex, AIsClosed));
end;

function TGPGraphicsPathIterator.NextSubpath(APath: TGPGraphicsPath; out AIsClosed: BOOL): Integer;
begin
  Result := 0;
  SetStatus(GdipPathIterNextSubpathPath(FNative, Result, NativeOf(APath), AIsClosed));
end;

function TGPGraphicsPathIterator.NextPathType(out APathType: TPathPointType; out AStartIndex: Integer;
  out AEndIndex: Integer): Integer;
begin
  Result := 0;
  var PointType: Byte := 0;
  SetStatus(GdipPathIterNextPathType(FNative, Result, @PointType, AStartIndex, AEndIndex));
  APathType := TPathPointType(PointType);
end;

function TGPGraphicsPathIterator.NextMarker(out AStartIndex: Integer; out AEndIndex: Integer): Integer;
begin
  Result := 0;
  SetStatus(GdipPathIterNextMarker(FNative, Result, AStartIndex, AEndIndex));
end;

function TGPGraphicsPathIterator.NextMarker(APath: TGPGraphicsPath): Integer;
begin
  Result := 0;
  SetStatus(GdipPathIterNextMarkerPath(FNative, Result, NativeOf(APath)));
end;

function TGPGraphicsPathIterator.GetCount: Integer;
begin
  Result := 0;
  SetStatus(GdipPathIterGetCount(FNative, Result));
end;

function TGPGraphicsPathIterator.GetSubpathCount: Integer;
begin
  Result := 0;
  SetStatus(GdipPathIterGetSubpathCount(FNative, Result));
end;

function TGPGraphicsPathIterator.HasCurve: BOOL;
begin
  Result := False;
  SetStatus(GdipPathIterHasCurve(FNative, Result));
end;

procedure TGPGraphicsPathIterator.Rewind;
begin
  SetStatus(GdipPathIterRewind(FNative));
end;

function TGPGraphicsPathIterator.Enumerate(APoints: PGPPointF; ATypes: PByte; ACount: Integer): Integer;
begin
  Result := 0;
  SetStatus(GdipPathIterEnumerate(FNative, Result, APoints, ATypes, ACount));
end;

function TGPGraphicsPathIterator.CopyData(APoints: PGPPointF; ATypes: PByte; AStartIndex: Integer;
  AEndIndex: Integer): Integer;
begin
  Result := 0;
  SetStatus(GdipPathIterCopyData(FNative, Result, APoints, ATypes, AStartIndex, AEndIndex));
end;

{ TGPPen }

procedure TGPPen.DeleteNative;
begin
  GdipDeletePen(FNative);
end;

constructor TGPPen.Create(AColor: ARGB; AWidth: Single);
begin
  inherited Create;
  FLastResult := GdipCreatePen1(AColor, AWidth, UnitWorld, FNative);
end;

constructor TGPPen.Create(ABrush: TGPBrush; AWidth: Single);
begin
  inherited Create;
  FLastResult := GdipCreatePen2(NativeOf(ABrush), AWidth, UnitWorld, FNative);
end;

function TGPPen.Clone: TGPPen;
begin
  var CopyNative: Pointer := nil;
  var CopyStatus := SetStatus(GdipClonePen(FNative, CopyNative));

  Result := TGPPen(SameKind(CopyNative, CopyStatus));
end;

function TGPPen.SetWidth(AWidth: Single): TStatus;
begin
  Result := SetStatus(GdipSetPenWidth(FNative, AWidth));
end;

function TGPPen.GetWidth: Single;
begin
  Result := 0;
  SetStatus(GdipGetPenWidth(FNative, Result));
end;

function TGPPen.SetLineCap(AStartCap: TLineCap; AEndCap: TLineCap; ADashCap: TDashCap): TStatus;
begin
  Result := SetStatus(GdipSetPenLineCap197819(FNative, AStartCap, AEndCap, ADashCap));
end;

function TGPPen.SetStartCap(AStartCap: TLineCap): TStatus;
begin
  Result := SetStatus(GdipSetPenStartCap(FNative, AStartCap));
end;

function TGPPen.SetEndCap(AEndCap: TLineCap): TStatus;
begin
  Result := SetStatus(GdipSetPenEndCap(FNative, AEndCap));
end;

function TGPPen.SetDashCap(ADashCap: TDashCap): TStatus;
begin
  Result := SetStatus(GdipSetPenDashCap197819(FNative, ADashCap));
end;

function TGPPen.GetStartCap: TLineCap;
begin
  Result := TLineCap(0);
  SetStatus(GdipGetPenStartCap(FNative, Result));
end;

function TGPPen.GetEndCap: TLineCap;
begin
  Result := TLineCap(0);
  SetStatus(GdipGetPenEndCap(FNative, Result));
end;

function TGPPen.GetDashCap: TDashCap;
begin
  Result := TDashCap(0);
  SetStatus(GdipGetPenDashCap197819(FNative, Result));
end;

function TGPPen.SetLineJoin(ALineJoin: TLineJoin): TStatus;
begin
  Result := SetStatus(GdipSetPenLineJoin(FNative, ALineJoin));
end;

function TGPPen.GetLineJoin: TLineJoin;
begin
  Result := TLineJoin(0);
  SetStatus(GdipGetPenLineJoin(FNative, Result));
end;

function TGPPen.SetCustomStartCap(ACustomCap: TGPCustomLineCap): TStatus;
begin
  Result := SetStatus(GdipSetPenCustomStartCap(FNative, NativeOf(ACustomCap)));
end;

function TGPPen.GetCustomStartCap(ACustomCap: TGPCustomLineCap): TStatus;
begin
  if ACustomCap = nil then
    Exit(SetStatus(InvalidParameter));

  ACustomCap.DropNative;
  Result := SetStatus(GdipGetPenCustomStartCap(FNative, ACustomCap.FNative));
end;

function TGPPen.SetCustomEndCap(ACustomCap: TGPCustomLineCap): TStatus;
begin
  Result := SetStatus(GdipSetPenCustomEndCap(FNative, NativeOf(ACustomCap)));
end;

function TGPPen.GetCustomEndCap(ACustomCap: TGPCustomLineCap): TStatus;
begin
  if ACustomCap = nil then
    Exit(SetStatus(InvalidParameter));

  ACustomCap.DropNative;
  Result := SetStatus(GdipGetPenCustomEndCap(FNative, ACustomCap.FNative));
end;

function TGPPen.SetMiterLimit(AMiterLimit: Single): TStatus;
begin
  Result := SetStatus(GdipSetPenMiterLimit(FNative, AMiterLimit));
end;

function TGPPen.GetMiterLimit: Single;
begin
  Result := 0;
  SetStatus(GdipGetPenMiterLimit(FNative, Result));
end;

function TGPPen.SetAlignment(APenAlignment: TPenAlignment): TStatus;
begin
  Result := SetStatus(GdipSetPenMode(FNative, APenAlignment));
end;

function TGPPen.GetAlignment: TPenAlignment;
begin
  Result := TPenAlignment(0);
  SetStatus(GdipGetPenMode(FNative, Result));
end;

function TGPPen.SetTransform(AMatrix: TGPMatrix): TStatus;
begin
  Result := SetStatus(GdipSetPenTransform(FNative, NativeOf(AMatrix)));
end;

function TGPPen.GetTransform(AMatrix: TGPMatrix): TStatus;
begin
  Result := SetStatus(GdipGetPenTransform(FNative, NativeOf(AMatrix)));
end;

function TGPPen.ResetTransform: TStatus;
begin
  Result := SetStatus(GdipResetPenTransform(FNative));
end;

function TGPPen.MultiplyTransform(AMatrix: TGPMatrix; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipMultiplyPenTransform(FNative, NativeOf(AMatrix), AOrder));
end;

function TGPPen.TranslateTransform(ADx: Single; ADy: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipTranslatePenTransform(FNative, ADx, ADy, AOrder));
end;

function TGPPen.ScaleTransform(ASx: Single; ASy: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipScalePenTransform(FNative, ASx, ASy, AOrder));
end;

function TGPPen.RotateTransform(AAngle: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipRotatePenTransform(FNative, AAngle, AOrder));
end;

function TGPPen.GetPenType: TPenType;
begin
  Result := TPenType(0);
  SetStatus(GdipGetPenFillType(FNative, Result));
end;

function TGPPen.SetColor(AColor: ARGB): TStatus;
begin
  Result := SetStatus(GdipSetPenColor(FNative, AColor));
end;

function TGPPen.SetBrush(ABrush: TGPBrush): TStatus;
begin
  Result := SetStatus(GdipSetPenBrushFill(FNative, NativeOf(ABrush)));
end;

function TGPPen.GetColor(out AColor: ARGB): TStatus;
begin
  AColor := 0;
  if GetPenType <> PenTypeSolidColor then
    Exit(SetStatus(WrongState));

  Result := SetStatus(GdipGetPenColor(FNative, AColor));
end;

function TGPPen.GetBrush: TGPBrush;
begin
  var BrushClass: TGdiplusClass;
  case GetPenType of
    PenTypeSolidColor: BrushClass := TGPSolidBrush;
    PenTypeHatchFill: BrushClass := TGPHatchBrush;
    PenTypeTextureFill: BrushClass := TGPTextureBrush;
    PenTypePathGradient: BrushClass := TGPPathGradientBrush;
    PenTypeLinearGradient: BrushClass := TGPLinearGradientBrush;
  else
    Exit(nil);
  end;

  var Fill: Pointer := nil;
  var FillStatus := SetStatus(GdipGetPenBrushFill(FNative, Fill));
  Result := TGPBrush(BrushClass.CreateNative(Fill, FillStatus));
end;

function TGPPen.GetDashStyle: TDashStyle;
begin
  Result := TDashStyle(0);
  SetStatus(GdipGetPenDashStyle(FNative, Result));
end;

function TGPPen.SetDashStyle(ADashStyle: TDashStyle): TStatus;
begin
  Result := SetStatus(GdipSetPenDashStyle(FNative, ADashStyle));
end;

function TGPPen.GetDashOffset: Single;
begin
  Result := 0;
  SetStatus(GdipGetPenDashOffset(FNative, Result));
end;

function TGPPen.SetDashOffset(ADashOffset: Single): TStatus;
begin
  Result := SetStatus(GdipSetPenDashOffset(FNative, ADashOffset));
end;

function TGPPen.SetDashPattern(ADashArray: PSingle; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipSetPenDashArray(FNative, ADashArray, ACount));
end;

function TGPPen.GetDashPatternCount: Integer;
begin
  Result := 0;
  SetStatus(GdipGetPenDashCount(FNative, Result));
end;

function TGPPen.GetDashPattern(ADashArray: PSingle; ACount: Integer): TStatus;
begin
  if (ADashArray = nil) or (ACount <= 0) then
    Exit(SetStatus(InvalidParameter));

  Result := SetStatus(GdipGetPenDashArray(FNative, ADashArray, ACount));
end;

function TGPPen.SetCompoundArray(ACompoundArray: PSingle; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipSetPenCompoundArray(FNative, ACompoundArray, ACount));
end;

function TGPPen.GetCompoundArrayCount: Integer;
begin
  Result := 0;
  SetStatus(GdipGetPenCompoundCount(FNative, Result));
end;

function TGPPen.GetCompoundArray(ACompoundArray: PSingle; ACount: Integer): TStatus;
begin
  if (ACompoundArray = nil) or (ACount <= 0) then
    Exit(SetStatus(InvalidParameter));

  Result := SetStatus(GdipGetPenCompoundArray(FNative, ACompoundArray, ACount));
end;

{ TGPGraphics }

procedure TGPGraphics.DeleteNative;
begin
  GdipDeleteGraphics(FNative);
end;

class function TGPGraphics.FromHDC(AHdc: HDC): TGPGraphics;
begin
  Result := TGPGraphics.Create(AHdc);
end;

class function TGPGraphics.FromHDC(AHdc: HDC; AHdevice: THandle): TGPGraphics;
begin
  Result := TGPGraphics.Create(AHdc, AHdevice);
end;

class function TGPGraphics.FromHWND(AHwnd: HWND; AIcm: BOOL): TGPGraphics;
begin
  Result := TGPGraphics.Create(AHwnd, AIcm);
end;

class function TGPGraphics.FromImage(AImage: TGPImage): TGPGraphics;
begin
  Result := TGPGraphics.Create(AImage);
end;

constructor TGPGraphics.Create(AHdc: HDC);
begin
  inherited Create;
  FLastResult := GdipCreateFromHDC(AHdc, FNative);
end;

constructor TGPGraphics.Create(AHdc: HDC; AHdevice: THandle);
begin
  inherited Create;
  FLastResult := GdipCreateFromHDC2(AHdc, AHdevice, FNative);
end;

constructor TGPGraphics.Create(AHwnd: HWND; AIcm: BOOL);
begin
  inherited Create;
  if AIcm then
    FLastResult := GdipCreateFromHWNDICM(AHwnd, FNative)
  else
    FLastResult := GdipCreateFromHWND(AHwnd, FNative);
end;

constructor TGPGraphics.Create(AImage: TGPImage);
begin
  inherited Create;
  FLastResult := GdipGetImageGraphicsContext(NativeOf(AImage), FNative);
end;

procedure TGPGraphics.Flush(AIntention: TFlushIntention);
begin
  SetStatus(GdipFlush(FNative, AIntention));
end;

function TGPGraphics.GetHDC: HDC;
begin
  Result := 0;
  SetStatus(GdipGetDC(FNative, Result));
end;

procedure TGPGraphics.ReleaseHDC(AHdc: HDC);
begin
  SetStatus(GdipReleaseDC(FNative, AHdc));
end;

function TGPGraphics.SetRenderingOrigin(AX: Integer; AY: Integer): TStatus;
begin
  Result := SetStatus(GdipSetRenderingOrigin(FNative, AX, AY));
end;

function TGPGraphics.GetRenderingOrigin(out AX: Integer; out AY: Integer): TStatus;
begin
  Result := SetStatus(GdipGetRenderingOrigin(FNative, AX, AY));
end;

function TGPGraphics.SetCompositingMode(ACompositingMode: TCompositingMode): TStatus;
begin
  Result := SetStatus(GdipSetCompositingMode(FNative, ACompositingMode));
end;

function TGPGraphics.GetCompositingMode: TCompositingMode;
begin
  Result := TCompositingMode(0);
  SetStatus(GdipGetCompositingMode(FNative, Result));
end;

function TGPGraphics.SetCompositingQuality(ACompositingQuality: TCompositingQuality): TStatus;
begin
  Result := SetStatus(GdipSetCompositingQuality(FNative, ACompositingQuality));
end;

function TGPGraphics.GetCompositingQuality: TCompositingQuality;
begin
  Result := TCompositingQuality(0);
  SetStatus(GdipGetCompositingQuality(FNative, Result));
end;

function TGPGraphics.SetTextRenderingHint(ANewMode: TTextRenderingHint): TStatus;
begin
  Result := SetStatus(GdipSetTextRenderingHint(FNative, ANewMode));
end;

function TGPGraphics.GetTextRenderingHint: TTextRenderingHint;
begin
  Result := TTextRenderingHint(0);
  SetStatus(GdipGetTextRenderingHint(FNative, Result));
end;

function TGPGraphics.SetTextContrast(AContrast: UINT): TStatus;
begin
  Result := SetStatus(GdipSetTextContrast(FNative, AContrast));
end;

function TGPGraphics.GetTextContrast: UINT;
begin
  Result := 0;
  SetStatus(GdipGetTextContrast(FNative, Result));
end;

function TGPGraphics.GetInterpolationMode: TInterpolationMode;
begin
  Result := InterpolationModeInvalid;
  SetStatus(GdipGetInterpolationMode(FNative, Result));
end;

function TGPGraphics.SetInterpolationMode(AInterpolationMode: TInterpolationMode): TStatus;
begin
  Result := SetStatus(GdipSetInterpolationMode(FNative, AInterpolationMode));
end;

function TGPGraphics.GetSmoothingMode: TSmoothingMode;
begin
  Result := SmoothingModeInvalid;
  SetStatus(GdipGetSmoothingMode(FNative, Result));
end;

function TGPGraphics.SetSmoothingMode(ASmoothingMode: TSmoothingMode): TStatus;
begin
  Result := SetStatus(GdipSetSmoothingMode(FNative, ASmoothingMode));
end;

function TGPGraphics.GetPixelOffsetMode: TPixelOffsetMode;
begin
  Result := PixelOffsetModeInvalid;
  SetStatus(GdipGetPixelOffsetMode(FNative, Result));
end;

function TGPGraphics.SetPixelOffsetMode(APixelOffsetMode: TPixelOffsetMode): TStatus;
begin
  Result := SetStatus(GdipSetPixelOffsetMode(FNative, APixelOffsetMode));
end;

function TGPGraphics.SetTransform(AMatrix: TGPMatrix): TStatus;
begin
  Result := SetStatus(GdipSetWorldTransform(FNative, NativeOf(AMatrix)));
end;

function TGPGraphics.ResetTransform: TStatus;
begin
  Result := SetStatus(GdipResetWorldTransform(FNative));
end;

function TGPGraphics.MultiplyTransform(AMatrix: TGPMatrix; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipMultiplyWorldTransform(FNative, NativeOf(AMatrix), AOrder));
end;

function TGPGraphics.TranslateTransform(ADx: Single; ADy: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipTranslateWorldTransform(FNative, ADx, ADy, AOrder));
end;

function TGPGraphics.ScaleTransform(ASx: Single; ASy: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipScaleWorldTransform(FNative, ASx, ASy, AOrder));
end;

function TGPGraphics.RotateTransform(AAngle: Single; AOrder: TMatrixOrder): TStatus;
begin
  Result := SetStatus(GdipRotateWorldTransform(FNative, AAngle, AOrder));
end;

function TGPGraphics.GetTransform(AMatrix: TGPMatrix): TStatus;
begin
  Result := SetStatus(GdipGetWorldTransform(FNative, NativeOf(AMatrix)));
end;

function TGPGraphics.SetPageUnit(AUnit: TUnit): TStatus;
begin
  Result := SetStatus(GdipSetPageUnit(FNative, AUnit));
end;

function TGPGraphics.SetPageScale(AScale: Single): TStatus;
begin
  Result := SetStatus(GdipSetPageScale(FNative, AScale));
end;

function TGPGraphics.GetPageUnit: TUnit;
begin
  Result := TUnit(0);
  SetStatus(GdipGetPageUnit(FNative, Result));
end;

function TGPGraphics.GetPageScale: Single;
begin
  Result := 0;
  SetStatus(GdipGetPageScale(FNative, Result));
end;

function TGPGraphics.GetDpiX: Single;
begin
  Result := 0;
  SetStatus(GdipGetDpiX(FNative, Result));
end;

function TGPGraphics.GetDpiY: Single;
begin
  Result := 0;
  SetStatus(GdipGetDpiY(FNative, Result));
end;

function TGPGraphics.TransformPoints(ADestSpace: TCoordinateSpace; ASrcSpace: TCoordinateSpace; APts: PGPPointF;
  ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipTransformPoints(FNative, ADestSpace, ASrcSpace, APts, ACount));
end;

function TGPGraphics.TransformPoints(ADestSpace: TCoordinateSpace; ASrcSpace: TCoordinateSpace; APts: PGPPoint;
  ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipTransformPointsI(FNative, ADestSpace, ASrcSpace, APts, ACount));
end;

function TGPGraphics.GetNearestColor(var AColor: ARGB): TStatus;
begin
  Result := SetStatus(GdipGetNearestColor(FNative, @AColor));
end;

function TGPGraphics.DrawLine(APen: TGPPen; AX1: Single; AY1: Single; AX2: Single; AY2: Single): TStatus;
begin
  Result := SetStatus(GdipDrawLine(FNative, NativeOf(APen), AX1, AY1, AX2, AY2));
end;

function TGPGraphics.DrawLine(APen: TGPPen; const APt1: TGPPointF; const APt2: TGPPointF): TStatus;
begin
  Result := DrawLine(APen, APt1.X, APt1.Y, APt2.X, APt2.Y);
end;

function TGPGraphics.DrawLines(APen: TGPPen; APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawLines(FNative, NativeOf(APen), APoints, ACount));
end;

function TGPGraphics.DrawLine(APen: TGPPen; AX1: Integer; AY1: Integer; AX2: Integer; AY2: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawLineI(FNative, NativeOf(APen), AX1, AY1, AX2, AY2));
end;

function TGPGraphics.DrawLine(APen: TGPPen; const APt1: TGPPoint; const APt2: TGPPoint): TStatus;
begin
  Result := DrawLine(APen, APt1.X, APt1.Y, APt2.X, APt2.Y);
end;

function TGPGraphics.DrawLines(APen: TGPPen; APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawLinesI(FNative, NativeOf(APen), APoints, ACount));
end;

function TGPGraphics.DrawArc(APen: TGPPen; AX: Single; AY: Single; AWidth: Single; AHeight: Single;
  AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := SetStatus(GdipDrawArc(FNative, NativeOf(APen), AX, AY, AWidth, AHeight, AStartAngle, ASweepAngle));
end;

function TGPGraphics.DrawArc(APen: TGPPen; const ARect: TGPRectF; AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := DrawArc(APen, ARect.X, ARect.Y, ARect.Width, ARect.Height, AStartAngle, ASweepAngle);
end;

function TGPGraphics.DrawArc(APen: TGPPen; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer;
  AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := SetStatus(GdipDrawArcI(FNative, NativeOf(APen), AX, AY, AWidth, AHeight, AStartAngle, ASweepAngle));
end;

function TGPGraphics.DrawArc(APen: TGPPen; const ARect: TGPRect; AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := DrawArc(APen, ARect.X, ARect.Y, ARect.Width, ARect.Height, AStartAngle, ASweepAngle);
end;

function TGPGraphics.DrawBezier(APen: TGPPen; AX1: Single; AY1: Single; AX2: Single; AY2: Single; AX3: Single;
  AY3: Single; AX4: Single; AY4: Single): TStatus;
begin
  Result := SetStatus(GdipDrawBezier(FNative, NativeOf(APen), AX1, AY1, AX2, AY2, AX3, AY3, AX4, AY4));
end;

function TGPGraphics.DrawBezier(APen: TGPPen; const APt1: TGPPointF; const APt2: TGPPointF; const APt3: TGPPointF;
  const APt4: TGPPointF): TStatus;
begin
  Result := DrawBezier(APen, APt1.X, APt1.Y, APt2.X, APt2.Y, APt3.X, APt3.Y, APt4.X, APt4.Y);
end;

function TGPGraphics.DrawBeziers(APen: TGPPen; APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawBeziers(FNative, NativeOf(APen), APoints, ACount));
end;

function TGPGraphics.DrawBezier(APen: TGPPen; AX1: Integer; AY1: Integer; AX2: Integer; AY2: Integer; AX3: Integer;
  AY3: Integer; AX4: Integer; AY4: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawBezierI(FNative, NativeOf(APen), AX1, AY1, AX2, AY2, AX3, AY3, AX4, AY4));
end;

function TGPGraphics.DrawBezier(APen: TGPPen; const APt1: TGPPoint; const APt2: TGPPoint; const APt3: TGPPoint;
  const APt4: TGPPoint): TStatus;
begin
  Result := DrawBezier(APen, APt1.X, APt1.Y, APt2.X, APt2.Y, APt3.X, APt3.Y, APt4.X, APt4.Y);
end;

function TGPGraphics.DrawBeziers(APen: TGPPen; APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawBeziersI(FNative, NativeOf(APen), APoints, ACount));
end;

function TGPGraphics.DrawRectangle(APen: TGPPen; const ARect: TGPRectF): TStatus;
begin
  Result := DrawRectangle(APen, ARect.X, ARect.Y, ARect.Width, ARect.Height);
end;

function TGPGraphics.DrawRectangle(APen: TGPPen; AX: Single; AY: Single; AWidth: Single; AHeight: Single): TStatus;
begin
  Result := SetStatus(GdipDrawRectangle(FNative, NativeOf(APen), AX, AY, AWidth, AHeight));
end;

function TGPGraphics.DrawRectangles(APen: TGPPen; ARects: PGPRectF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawRectangles(FNative, NativeOf(APen), ARects, ACount));
end;

function TGPGraphics.DrawRectangle(APen: TGPPen; const ARect: TGPRect): TStatus;
begin
  Result := DrawRectangle(APen, ARect.X, ARect.Y, ARect.Width, ARect.Height);
end;

function TGPGraphics.DrawRectangle(APen: TGPPen; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawRectangleI(FNative, NativeOf(APen), AX, AY, AWidth, AHeight));
end;

function TGPGraphics.DrawRectangles(APen: TGPPen; ARects: PGPRect; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawRectanglesI(FNative, NativeOf(APen), ARects, ACount));
end;

function TGPGraphics.DrawEllipse(APen: TGPPen; const ARect: TGPRectF): TStatus;
begin
  Result := DrawEllipse(APen, ARect.X, ARect.Y, ARect.Width, ARect.Height);
end;

function TGPGraphics.DrawEllipse(APen: TGPPen; AX: Single; AY: Single; AWidth: Single; AHeight: Single): TStatus;
begin
  Result := SetStatus(GdipDrawEllipse(FNative, NativeOf(APen), AX, AY, AWidth, AHeight));
end;

function TGPGraphics.DrawEllipse(APen: TGPPen; const ARect: TGPRect): TStatus;
begin
  Result := DrawEllipse(APen, ARect.X, ARect.Y, ARect.Width, ARect.Height);
end;

function TGPGraphics.DrawEllipse(APen: TGPPen; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawEllipseI(FNative, NativeOf(APen), AX, AY, AWidth, AHeight));
end;

function TGPGraphics.DrawPie(APen: TGPPen; const ARect: TGPRectF; AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := DrawPie(APen, ARect.X, ARect.Y, ARect.Width, ARect.Height, AStartAngle, ASweepAngle);
end;

function TGPGraphics.DrawPie(APen: TGPPen; AX: Single; AY: Single; AWidth: Single; AHeight: Single;
  AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := SetStatus(GdipDrawPie(FNative, NativeOf(APen), AX, AY, AWidth, AHeight, AStartAngle, ASweepAngle));
end;

function TGPGraphics.DrawPie(APen: TGPPen; const ARect: TGPRect; AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := DrawPie(APen, ARect.X, ARect.Y, ARect.Width, ARect.Height, AStartAngle, ASweepAngle);
end;

function TGPGraphics.DrawPie(APen: TGPPen; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer;
  AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := SetStatus(GdipDrawPieI(FNative, NativeOf(APen), AX, AY, AWidth, AHeight, AStartAngle, ASweepAngle));
end;

function TGPGraphics.DrawPolygon(APen: TGPPen; APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawPolygon(FNative, NativeOf(APen), APoints, ACount));
end;

function TGPGraphics.DrawPolygon(APen: TGPPen; APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawPolygonI(FNative, NativeOf(APen), APoints, ACount));
end;

function TGPGraphics.DrawPath(APen: TGPPen; APath: TGPGraphicsPath): TStatus;
begin
  Result := SetStatus(GdipDrawPath(FNative, NativeOf(APen), NativeOf(APath)));
end;

function TGPGraphics.DrawCurve(APen: TGPPen; APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawCurve(FNative, NativeOf(APen), APoints, ACount));
end;

function TGPGraphics.DrawCurve(APen: TGPPen; APoints: PGPPointF; ACount: Integer; ATension: Single): TStatus;
begin
  Result := SetStatus(GdipDrawCurve2(FNative, NativeOf(APen), APoints, ACount, ATension));
end;

function TGPGraphics.DrawCurve(APen: TGPPen; APoints: PGPPointF; ACount: Integer; AOffset: Integer;
  ANumberOfSegments: Integer; ATension: Single): TStatus;
begin
  Result := SetStatus(GdipDrawCurve3(FNative, NativeOf(APen), APoints, ACount, AOffset, ANumberOfSegments, ATension));
end;

function TGPGraphics.DrawCurve(APen: TGPPen; APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawCurveI(FNative, NativeOf(APen), APoints, ACount));
end;

function TGPGraphics.DrawCurve(APen: TGPPen; APoints: PGPPoint; ACount: Integer; ATension: Single): TStatus;
begin
  Result := SetStatus(GdipDrawCurve2I(FNative, NativeOf(APen), APoints, ACount, ATension));
end;

function TGPGraphics.DrawCurve(APen: TGPPen; APoints: PGPPoint; ACount: Integer; AOffset: Integer;
  ANumberOfSegments: Integer; ATension: Single): TStatus;
begin
  Result := SetStatus(GdipDrawCurve3I(FNative, NativeOf(APen), APoints, ACount, AOffset, ANumberOfSegments, ATension));
end;

function TGPGraphics.DrawClosedCurve(APen: TGPPen; APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawClosedCurve(FNative, NativeOf(APen), APoints, ACount));
end;

function TGPGraphics.DrawClosedCurve(APen: TGPPen; APoints: PGPPointF; ACount: Integer; ATension: Single): TStatus;
begin
  Result := SetStatus(GdipDrawClosedCurve2(FNative, NativeOf(APen), APoints, ACount, ATension));
end;

function TGPGraphics.DrawClosedCurve(APen: TGPPen; APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawClosedCurveI(FNative, NativeOf(APen), APoints, ACount));
end;

function TGPGraphics.DrawClosedCurve(APen: TGPPen; APoints: PGPPoint; ACount: Integer; ATension: Single): TStatus;
begin
  Result := SetStatus(GdipDrawClosedCurve2I(FNative, NativeOf(APen), APoints, ACount, ATension));
end;

function TGPGraphics.Clear(AColor: ARGB): TStatus;
begin
  Result := SetStatus(GdipGraphicsClear(FNative, AColor));
end;

function TGPGraphics.FillRectangle(ABrush: TGPBrush; const ARect: TGPRectF): TStatus;
begin
  Result := FillRectangle(ABrush, ARect.X, ARect.Y, ARect.Width, ARect.Height);
end;

function TGPGraphics.FillRectangle(ABrush: TGPBrush; AX: Single; AY: Single; AWidth: Single; AHeight: Single): TStatus;
begin
  Result := SetStatus(GdipFillRectangle(FNative, NativeOf(ABrush), AX, AY, AWidth, AHeight));
end;

function TGPGraphics.FillRectangles(ABrush: TGPBrush; ARects: PGPRectF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipFillRectangles(FNative, NativeOf(ABrush), ARects, ACount));
end;

function TGPGraphics.FillRectangle(ABrush: TGPBrush; const ARect: TGPRect): TStatus;
begin
  Result := FillRectangle(ABrush, ARect.X, ARect.Y, ARect.Width, ARect.Height);
end;

function TGPGraphics.FillRectangle(ABrush: TGPBrush; AX: Integer; AY: Integer; AWidth: Integer;
  AHeight: Integer): TStatus;
begin
  Result := SetStatus(GdipFillRectangleI(FNative, NativeOf(ABrush), AX, AY, AWidth, AHeight));
end;

function TGPGraphics.FillRectangles(ABrush: TGPBrush; ARects: PGPRect; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipFillRectanglesI(FNative, NativeOf(ABrush), ARects, ACount));
end;

function TGPGraphics.FillPolygon(ABrush: TGPBrush; APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := FillPolygon(ABrush, APoints, ACount, FillModeAlternate);
end;

function TGPGraphics.FillPolygon(ABrush: TGPBrush; APoints: PGPPointF; ACount: Integer; AFillMode: TFillMode): TStatus;
begin
  Result := SetStatus(GdipFillPolygon(FNative, NativeOf(ABrush), APoints, ACount, AFillMode));
end;

function TGPGraphics.FillPolygon(ABrush: TGPBrush; APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := FillPolygon(ABrush, APoints, ACount, FillModeAlternate);
end;

function TGPGraphics.FillPolygon(ABrush: TGPBrush; APoints: PGPPoint; ACount: Integer; AFillMode: TFillMode): TStatus;
begin
  Result := SetStatus(GdipFillPolygonI(FNative, NativeOf(ABrush), APoints, ACount, AFillMode));
end;

function TGPGraphics.FillEllipse(ABrush: TGPBrush; const ARect: TGPRectF): TStatus;
begin
  Result := FillEllipse(ABrush, ARect.X, ARect.Y, ARect.Width, ARect.Height);
end;

function TGPGraphics.FillEllipse(ABrush: TGPBrush; AX: Single; AY: Single; AWidth: Single; AHeight: Single): TStatus;
begin
  Result := SetStatus(GdipFillEllipse(FNative, NativeOf(ABrush), AX, AY, AWidth, AHeight));
end;

function TGPGraphics.FillEllipse(ABrush: TGPBrush; const ARect: TGPRect): TStatus;
begin
  Result := FillEllipse(ABrush, ARect.X, ARect.Y, ARect.Width, ARect.Height);
end;

function TGPGraphics.FillEllipse(ABrush: TGPBrush; AX: Integer; AY: Integer; AWidth: Integer;
  AHeight: Integer): TStatus;
begin
  Result := SetStatus(GdipFillEllipseI(FNative, NativeOf(ABrush), AX, AY, AWidth, AHeight));
end;

function TGPGraphics.FillPie(ABrush: TGPBrush; const ARect: TGPRectF; AStartAngle: Single;
  ASweepAngle: Single): TStatus;
begin
  Result := FillPie(ABrush, ARect.X, ARect.Y, ARect.Width, ARect.Height, AStartAngle, ASweepAngle);
end;

function TGPGraphics.FillPie(ABrush: TGPBrush; AX: Single; AY: Single; AWidth: Single; AHeight: Single;
  AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := SetStatus(GdipFillPie(FNative, NativeOf(ABrush), AX, AY, AWidth, AHeight, AStartAngle, ASweepAngle));
end;

function TGPGraphics.FillPie(ABrush: TGPBrush; const ARect: TGPRect; AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := FillPie(ABrush, ARect.X, ARect.Y, ARect.Width, ARect.Height, AStartAngle, ASweepAngle);
end;

function TGPGraphics.FillPie(ABrush: TGPBrush; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer;
  AStartAngle: Single; ASweepAngle: Single): TStatus;
begin
  Result := SetStatus(GdipFillPieI(FNative, NativeOf(ABrush), AX, AY, AWidth, AHeight, AStartAngle, ASweepAngle));
end;

function TGPGraphics.FillPath(ABrush: TGPBrush; APath: TGPGraphicsPath): TStatus;
begin
  Result := SetStatus(GdipFillPath(FNative, NativeOf(ABrush), NativeOf(APath)));
end;

function TGPGraphics.FillClosedCurve(ABrush: TGPBrush; APoints: PGPPointF; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipFillClosedCurve(FNative, NativeOf(ABrush), APoints, ACount));
end;

function TGPGraphics.FillClosedCurve(ABrush: TGPBrush; APoints: PGPPointF; ACount: Integer; AFillMode: TFillMode;
  ATension: Single): TStatus;
begin
  Result := SetStatus(GdipFillClosedCurve2(FNative, NativeOf(ABrush), APoints, ACount, ATension, AFillMode));
end;

function TGPGraphics.FillClosedCurve(ABrush: TGPBrush; APoints: PGPPoint; ACount: Integer): TStatus;
begin
  Result := SetStatus(GdipFillClosedCurveI(FNative, NativeOf(ABrush), APoints, ACount));
end;

function TGPGraphics.FillClosedCurve(ABrush: TGPBrush; APoints: PGPPoint; ACount: Integer; AFillMode: TFillMode;
  ATension: Single): TStatus;
begin
  Result := SetStatus(GdipFillClosedCurve2I(FNative, NativeOf(ABrush), APoints, ACount, ATension, AFillMode));
end;

function TGPGraphics.FillRegion(ABrush: TGPBrush; ARegion: TGPRegion): TStatus;
begin
  Result := SetStatus(GdipFillRegion(FNative, NativeOf(ABrush), NativeOf(ARegion)));
end;

function TGPGraphics.DrawString(const AString: string; ALength: Integer; AFont: TGPFont; const ALayoutRect: TGPRectF;
  AStringFormat: TGPStringFormat; ABrush: TGPBrush): TStatus;
begin
  Result := SetStatus(GdipDrawString(FNative, PWideChar(AString), ALength, NativeOf(AFont), @ALayoutRect,
    NativeOf(AStringFormat), NativeOf(ABrush)));
end;

function TGPGraphics.DrawString(const AString: string; ALength: Integer; AFont: TGPFont; const AOrigin: TGPPointF;
  ABrush: TGPBrush): TStatus;
begin
  var LayoutRect := MakeRect(AOrigin.X, AOrigin.Y, 0.0, 0.0);
  Result := SetStatus(GdipDrawString(FNative, PWideChar(AString), ALength, NativeOf(AFont), @LayoutRect, nil,
    NativeOf(ABrush)));
end;

function TGPGraphics.DrawString(const AString: string; ALength: Integer; AFont: TGPFont; const AOrigin: TGPPointF;
  AStringFormat: TGPStringFormat; ABrush: TGPBrush): TStatus;
begin
  var LayoutRect := MakeRect(AOrigin.X, AOrigin.Y, 0.0, 0.0);
  Result := SetStatus(GdipDrawString(FNative, PWideChar(AString), ALength, NativeOf(AFont), @LayoutRect,
    NativeOf(AStringFormat), NativeOf(ABrush)));
end;

function TGPGraphics.MeasureString(const AString: string; ALength: Integer; AFont: TGPFont;
  const ALayoutRect: TGPRectF; AStringFormat: TGPStringFormat; out ABoundingBox: TGPRectF;
  ACodepointsFitted: PInteger; ALinesFilled: PInteger): TStatus;
begin
  Result := SetStatus(GdipMeasureString(FNative, PWideChar(AString), ALength, NativeOf(AFont), @ALayoutRect,
    NativeOf(AStringFormat), @ABoundingBox, ACodepointsFitted, ALinesFilled));
end;

function TGPGraphics.MeasureString(const AString: string; ALength: Integer; AFont: TGPFont;
  const ALayoutRectSize: TGPSizeF; AStringFormat: TGPStringFormat; out ASize: TGPSizeF; ACodepointsFitted: PInteger;
  ALinesFilled: PInteger): TStatus;
begin
  var LayoutRect := MakeRect(0.0, 0.0, ALayoutRectSize.Width, ALayoutRectSize.Height);
  var BoundingBox := MakeRect(0.0, 0.0, 0.0, 0.0);
  Result := SetStatus(GdipMeasureString(FNative, PWideChar(AString), ALength, NativeOf(AFont), @LayoutRect,
    NativeOf(AStringFormat), @BoundingBox, ACodepointsFitted, ALinesFilled));
  ASize := MakeSize(BoundingBox.Width, BoundingBox.Height);
end;

function TGPGraphics.MeasureString(const AString: string; ALength: Integer; AFont: TGPFont; const AOrigin: TGPPointF;
  AStringFormat: TGPStringFormat; out ABoundingBox: TGPRectF): TStatus;
begin
  var LayoutRect := MakeRect(AOrigin.X, AOrigin.Y, 0.0, 0.0);
  Result := SetStatus(GdipMeasureString(FNative, PWideChar(AString), ALength, NativeOf(AFont), @LayoutRect,
    NativeOf(AStringFormat), @ABoundingBox, nil, nil));
end;

function TGPGraphics.MeasureString(const AString: string; ALength: Integer; AFont: TGPFont;
  const ALayoutRect: TGPRectF; out ABoundingBox: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipMeasureString(FNative, PWideChar(AString), ALength, NativeOf(AFont), @ALayoutRect, nil,
    @ABoundingBox, nil, nil));
end;

function TGPGraphics.MeasureString(const AString: string; ALength: Integer; AFont: TGPFont; const AOrigin: TGPPointF;
  out ABoundingBox: TGPRectF): TStatus;
begin
  var LayoutRect := MakeRect(AOrigin.X, AOrigin.Y, 0.0, 0.0);
  Result := SetStatus(GdipMeasureString(FNative, PWideChar(AString), ALength, NativeOf(AFont), @LayoutRect, nil,
    @ABoundingBox, nil, nil));
end;

function TGPGraphics.MeasureCharacterRanges(const AString: string; ALength: Integer; AFont: TGPFont;
  const ALayoutRect: TGPRectF; AStringFormat: TGPStringFormat; ARegionCount: Integer;
  const ARegions: array of TGPRegion): TStatus;
begin
  if (ARegionCount <= 0) or (ARegionCount > Length(ARegions)) then
    Exit(SetStatus(InvalidParameter));

  var Natives: TArray<Pointer>;
  SetLength(Natives, ARegionCount);
  for var I := 0 to ARegionCount - 1 do
    Natives[I] := NativeOf(ARegions[I]);

  Result := SetStatus(GdipMeasureCharacterRanges(FNative, PWideChar(AString), ALength, NativeOf(AFont), @ALayoutRect,
    NativeOf(AStringFormat), ARegionCount, @Natives[0]));
end;

function TGPGraphics.DrawDriverString(AText: PWord; ALength: Integer; AFont: TGPFont; ABrush: TGPBrush;
  APositions: PGPPointF; AFlags: Integer; AMatrix: TGPMatrix): TStatus;
begin
  Result := SetStatus(GdipDrawDriverString(FNative, AText, ALength, NativeOf(AFont), NativeOf(ABrush), APositions,
    AFlags, NativeOf(AMatrix)));
end;

function TGPGraphics.MeasureDriverString(AText: PWord; ALength: Integer; AFont: TGPFont; APositions: PGPPointF;
  AFlags: Integer; AMatrix: TGPMatrix; out ABoundingBox: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipMeasureDriverString(FNative, AText, ALength, NativeOf(AFont), APositions, AFlags,
    NativeOf(AMatrix), @ABoundingBox));
end;

function TGPGraphics.DrawCachedBitmap(ACb: TGPCachedBitmap; AX: Integer; AY: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawCachedBitmap(FNative, NativeOf(ACb), AX, AY));
end;

function TGPGraphics.DrawImage(AImage: TGPImage; const APoint: TGPPointF): TStatus;
begin
  Result := DrawImage(AImage, APoint.X, APoint.Y);
end;

function TGPGraphics.DrawImage(AImage: TGPImage; AX: Single; AY: Single): TStatus;
begin
  Result := SetStatus(GdipDrawImage(FNative, NativeOf(AImage), AX, AY));
end;

function TGPGraphics.DrawImage(AImage: TGPImage; const ARect: TGPRectF): TStatus;
begin
  Result := DrawImage(AImage, ARect.X, ARect.Y, ARect.Width, ARect.Height);
end;

function TGPGraphics.DrawImage(AImage: TGPImage; AX: Single; AY: Single; AWidth: Single; AHeight: Single): TStatus;
begin
  Result := SetStatus(GdipDrawImageRect(FNative, NativeOf(AImage), AX, AY, AWidth, AHeight));
end;

function TGPGraphics.DrawImage(AImage: TGPImage; const APoint: TGPPoint): TStatus;
begin
  Result := DrawImage(AImage, APoint.X, APoint.Y);
end;

function TGPGraphics.DrawImage(AImage: TGPImage; AX: Integer; AY: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawImageI(FNative, NativeOf(AImage), AX, AY));
end;

function TGPGraphics.DrawImage(AImage: TGPImage; const ARect: TGPRect): TStatus;
begin
  Result := DrawImage(AImage, ARect.X, ARect.Y, ARect.Width, ARect.Height);
end;

function TGPGraphics.DrawImage(AImage: TGPImage; AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): TStatus;
begin
  Result := SetStatus(GdipDrawImageRectI(FNative, NativeOf(AImage), AX, AY, AWidth, AHeight));
end;

function TGPGraphics.DrawImage(AImage: TGPImage; ADestPoints: PGPPointF; ACount: Integer): TStatus;
begin
  if not (ACount in [3, 4]) then
    Exit(SetStatus(InvalidParameter));

  Result := SetStatus(GdipDrawImagePoints(FNative, NativeOf(AImage), ADestPoints, ACount));
end;

function TGPGraphics.DrawImage(AImage: TGPImage; ADestPoints: PGPPoint; ACount: Integer): TStatus;
begin
  if not (ACount in [3, 4]) then
    Exit(SetStatus(InvalidParameter));

  Result := SetStatus(GdipDrawImagePointsI(FNative, NativeOf(AImage), ADestPoints, ACount));
end;

function TGPGraphics.DrawImage(AImage: TGPImage; AX: Single; AY: Single; ASrcx: Single; ASrcy: Single;
  ASrcwidth: Single; ASrcheight: Single; ASrcUnit: TUnit): TStatus;
begin
  Result := SetStatus(GdipDrawImagePointRect(FNative, NativeOf(AImage), AX, AY, ASrcx, ASrcy, ASrcwidth, ASrcheight,
    ASrcUnit));
end;

function TGPGraphics.DrawImage(AImage: TGPImage; const ADestRect: TGPRectF; ASrcx: Single; ASrcy: Single;
  ASrcwidth: Single; ASrcheight: Single; ASrcUnit: TUnit; AImageAttributes: TGPImageAttributes;
  ACallback: DrawImageAbort; ACallbackData: Pointer): TStatus;
begin
  Result := SetStatus(GdipDrawImageRectRect(FNative, NativeOf(AImage), ADestRect.X, ADestRect.Y, ADestRect.Width,
    ADestRect.Height, ASrcx, ASrcy, ASrcwidth, ASrcheight, ASrcUnit, NativeOf(AImageAttributes), ACallback,
    ACallbackData));
end;

function TGPGraphics.DrawImage(AImage: TGPImage; ADestPoints: PGPPointF; ACount: Integer; ASrcx: Single;
  ASrcy: Single; ASrcwidth: Single; ASrcheight: Single; ASrcUnit: TUnit; AImageAttributes: TGPImageAttributes;
  ACallback: DrawImageAbort; ACallbackData: Pointer): TStatus;
begin
  Result := SetStatus(GdipDrawImagePointsRect(FNative, NativeOf(AImage), ADestPoints, ACount, ASrcx, ASrcy, ASrcwidth,
    ASrcheight, ASrcUnit, NativeOf(AImageAttributes), ACallback, ACallbackData));
end;

function TGPGraphics.DrawImage(AImage: TGPImage; AX: Integer; AY: Integer; ASrcx: Integer; ASrcy: Integer;
  ASrcwidth: Integer; ASrcheight: Integer; ASrcUnit: TUnit): TStatus;
begin
  Result := SetStatus(GdipDrawImagePointRectI(FNative, NativeOf(AImage), AX, AY, ASrcx, ASrcy, ASrcwidth, ASrcheight,
    ASrcUnit));
end;

function TGPGraphics.DrawImage(AImage: TGPImage; const ADestRect: TGPRect; ASrcx: Integer; ASrcy: Integer;
  ASrcwidth: Integer; ASrcheight: Integer; ASrcUnit: TUnit; AImageAttributes: TGPImageAttributes;
  ACallback: DrawImageAbort; ACallbackData: Pointer): TStatus;
begin
  Result := SetStatus(GdipDrawImageRectRectI(FNative, NativeOf(AImage), ADestRect.X, ADestRect.Y, ADestRect.Width,
    ADestRect.Height, ASrcx, ASrcy, ASrcwidth, ASrcheight, ASrcUnit, NativeOf(AImageAttributes), ACallback,
    ACallbackData));
end;

function TGPGraphics.DrawImage(AImage: TGPImage; ADestPoints: PGPPoint; ACount: Integer; ASrcx: Integer;
  ASrcy: Integer; ASrcwidth: Integer; ASrcheight: Integer; ASrcUnit: TUnit; AImageAttributes: TGPImageAttributes;
  ACallback: DrawImageAbort; ACallbackData: Pointer): TStatus;
begin
  Result := SetStatus(GdipDrawImagePointsRectI(FNative, NativeOf(AImage), ADestPoints, ACount, ASrcx, ASrcy,
    ASrcwidth, ASrcheight, ASrcUnit, NativeOf(AImageAttributes), ACallback, ACallbackData));
end;

function TGPGraphics.EnumerateMetafile(AMetafile: TGPMetafile; const ADestPoint: TGPPointF;
  ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: TGPImageAttributes): TStatus;
begin
  Result := SetStatus(GdipEnumerateMetafileDestPoint(FNative, NativeOf(AMetafile), @ADestPoint, ACallback,
    ACallbackData, NativeOf(AImageAttributes)));
end;

function TGPGraphics.EnumerateMetafile(AMetafile: TGPMetafile; const ADestPoint: TGPPoint;
  ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: TGPImageAttributes): TStatus;
begin
  Result := SetStatus(GdipEnumerateMetafileDestPointI(FNative, NativeOf(AMetafile), @ADestPoint, ACallback,
    ACallbackData, NativeOf(AImageAttributes)));
end;

function TGPGraphics.EnumerateMetafile(AMetafile: TGPMetafile; const ADestRect: TGPRectF;
  ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: TGPImageAttributes): TStatus;
begin
  Result := SetStatus(GdipEnumerateMetafileDestRect(FNative, NativeOf(AMetafile), @ADestRect, ACallback,
    ACallbackData, NativeOf(AImageAttributes)));
end;

function TGPGraphics.EnumerateMetafile(AMetafile: TGPMetafile; const ADestRect: TGPRect;
  ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: TGPImageAttributes): TStatus;
begin
  Result := SetStatus(GdipEnumerateMetafileDestRectI(FNative, NativeOf(AMetafile), @ADestRect, ACallback,
    ACallbackData, NativeOf(AImageAttributes)));
end;

function TGPGraphics.EnumerateMetafile(AMetafile: TGPMetafile; ADestPoints: PGPPointF; ACount: Integer;
  ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: TGPImageAttributes): TStatus;
begin
  Result := SetStatus(GdipEnumerateMetafileDestPoints(FNative, NativeOf(AMetafile), ADestPoints, ACount, ACallback,
    ACallbackData, NativeOf(AImageAttributes)));
end;

function TGPGraphics.EnumerateMetafile(AMetafile: TGPMetafile; ADestPoints: PGPPoint; ACount: Integer;
  ACallback: EnumerateMetafileProc; ACallbackData: Pointer; AImageAttributes: TGPImageAttributes): TStatus;
begin
  Result := SetStatus(GdipEnumerateMetafileDestPointsI(FNative, NativeOf(AMetafile), ADestPoints, ACount, ACallback,
    ACallbackData, NativeOf(AImageAttributes)));
end;

function TGPGraphics.EnumerateMetafile(AMetafile: TGPMetafile; const ADestPoint: TGPPointF; const ASrcRect: TGPRectF;
  ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer;
  AImageAttributes: TGPImageAttributes): TStatus;
begin
  Result := SetStatus(GdipEnumerateMetafileSrcRectDestPoint(FNative, NativeOf(AMetafile), @ADestPoint, @ASrcRect,
    ASrcUnit, ACallback, ACallbackData, NativeOf(AImageAttributes)));
end;

function TGPGraphics.EnumerateMetafile(AMetafile: TGPMetafile; const ADestPoint: TGPPoint; const ASrcRect: TGPRect;
  ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer;
  AImageAttributes: TGPImageAttributes): TStatus;
begin
  Result := SetStatus(GdipEnumerateMetafileSrcRectDestPointI(FNative, NativeOf(AMetafile), @ADestPoint, @ASrcRect,
    ASrcUnit, ACallback, ACallbackData, NativeOf(AImageAttributes)));
end;

function TGPGraphics.EnumerateMetafile(AMetafile: TGPMetafile; const ADestRect: TGPRectF; const ASrcRect: TGPRectF;
  ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer;
  AImageAttributes: TGPImageAttributes): TStatus;
begin
  Result := SetStatus(GdipEnumerateMetafileSrcRectDestRect(FNative, NativeOf(AMetafile), @ADestRect, @ASrcRect,
    ASrcUnit, ACallback, ACallbackData, NativeOf(AImageAttributes)));
end;

function TGPGraphics.EnumerateMetafile(AMetafile: TGPMetafile; const ADestRect: TGPRect; const ASrcRect: TGPRect;
  ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer;
  AImageAttributes: TGPImageAttributes): TStatus;
begin
  Result := SetStatus(GdipEnumerateMetafileSrcRectDestRectI(FNative, NativeOf(AMetafile), @ADestRect, @ASrcRect,
    ASrcUnit, ACallback, ACallbackData, NativeOf(AImageAttributes)));
end;

function TGPGraphics.EnumerateMetafile(AMetafile: TGPMetafile; ADestPoints: PGPPointF; ACount: Integer;
  const ASrcRect: TGPRectF; ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer;
  AImageAttributes: TGPImageAttributes): TStatus;
begin
  Result := SetStatus(GdipEnumerateMetafileSrcRectDestPoints(FNative, NativeOf(AMetafile), ADestPoints, ACount,
    @ASrcRect, ASrcUnit, ACallback, ACallbackData, NativeOf(AImageAttributes)));
end;

function TGPGraphics.EnumerateMetafile(AMetafile: TGPMetafile; ADestPoints: PGPPoint; ACount: Integer;
  const ASrcRect: TGPRect; ASrcUnit: TUnit; ACallback: EnumerateMetafileProc; ACallbackData: Pointer;
  AImageAttributes: TGPImageAttributes): TStatus;
begin
  Result := SetStatus(GdipEnumerateMetafileSrcRectDestPointsI(FNative, NativeOf(AMetafile), ADestPoints, ACount,
    @ASrcRect, ASrcUnit, ACallback, ACallbackData, NativeOf(AImageAttributes)));
end;

function TGPGraphics.SetClip(AG: TGPGraphics; ACombineMode: TCombineMode): TStatus;
begin
  Result := SetStatus(GdipSetClipGraphics(FNative, NativeOf(AG), ACombineMode));
end;

function TGPGraphics.SetClip(const ARect: TGPRectF; ACombineMode: TCombineMode): TStatus;
begin
  Result := SetStatus(GdipSetClipRect(FNative, ARect.X, ARect.Y, ARect.Width, ARect.Height, ACombineMode));
end;

function TGPGraphics.SetClip(const ARect: TGPRect; ACombineMode: TCombineMode): TStatus;
begin
  Result := SetStatus(GdipSetClipRectI(FNative, ARect.X, ARect.Y, ARect.Width, ARect.Height, ACombineMode));
end;

function TGPGraphics.SetClip(APath: TGPGraphicsPath; ACombineMode: TCombineMode): TStatus;
begin
  Result := SetStatus(GdipSetClipPath(FNative, NativeOf(APath), ACombineMode));
end;

function TGPGraphics.SetClip(ARegion: TGPRegion; ACombineMode: TCombineMode): TStatus;
begin
  Result := SetStatus(GdipSetClipRegion(FNative, NativeOf(ARegion), ACombineMode));
end;

function TGPGraphics.SetClip(AHRgn: HRGN; ACombineMode: TCombineMode): TStatus;
begin
  Result := SetStatus(GdipSetClipHrgn(FNative, AHRgn, ACombineMode));
end;

function TGPGraphics.IntersectClip(const ARect: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipSetClipRect(FNative, ARect.X, ARect.Y, ARect.Width, ARect.Height, CombineModeIntersect));
end;

function TGPGraphics.IntersectClip(const ARect: TGPRect): TStatus;
begin
  Result := SetStatus(GdipSetClipRectI(FNative, ARect.X, ARect.Y, ARect.Width, ARect.Height, CombineModeIntersect));
end;

function TGPGraphics.IntersectClip(ARegion: TGPRegion): TStatus;
begin
  Result := SetStatus(GdipSetClipRegion(FNative, NativeOf(ARegion), CombineModeIntersect));
end;

function TGPGraphics.ExcludeClip(const ARect: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipSetClipRect(FNative, ARect.X, ARect.Y, ARect.Width, ARect.Height, CombineModeExclude));
end;

function TGPGraphics.ExcludeClip(const ARect: TGPRect): TStatus;
begin
  Result := SetStatus(GdipSetClipRectI(FNative, ARect.X, ARect.Y, ARect.Width, ARect.Height, CombineModeExclude));
end;

function TGPGraphics.ExcludeClip(ARegion: TGPRegion): TStatus;
begin
  Result := SetStatus(GdipSetClipRegion(FNative, NativeOf(ARegion), CombineModeExclude));
end;

function TGPGraphics.ResetClip: TStatus;
begin
  Result := SetStatus(GdipResetClip(FNative));
end;

function TGPGraphics.TranslateClip(ADx: Single; ADy: Single): TStatus;
begin
  Result := SetStatus(GdipTranslateClip(FNative, ADx, ADy));
end;

function TGPGraphics.TranslateClip(ADx: Integer; ADy: Integer): TStatus;
begin
  Result := SetStatus(GdipTranslateClipI(FNative, ADx, ADy));
end;

function TGPGraphics.GetClip(ARegion: TGPRegion): TStatus;
begin
  Result := SetStatus(GdipGetClip(FNative, NativeOf(ARegion)));
end;

function TGPGraphics.GetClipBounds(out ARect: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipGetClipBounds(FNative, @ARect));
end;

function TGPGraphics.GetClipBounds(out ARect: TGPRect): TStatus;
begin
  Result := SetStatus(GdipGetClipBoundsI(FNative, @ARect));
end;

function TGPGraphics.IsClipEmpty: BOOL;
begin
  Result := False;
  SetStatus(GdipIsClipEmpty(FNative, @Result));
end;

function TGPGraphics.GetVisibleClipBounds(out ARect: TGPRectF): TStatus;
begin
  Result := SetStatus(GdipGetVisibleClipBounds(FNative, @ARect));
end;

function TGPGraphics.GetVisibleClipBounds(out ARect: TGPRect): TStatus;
begin
  Result := SetStatus(GdipGetVisibleClipBoundsI(FNative, @ARect));
end;

function TGPGraphics.IsVisibleClipEmpty: BOOL;
begin
  Result := False;
  SetStatus(GdipIsVisibleClipEmpty(FNative, Result));
end;

function TGPGraphics.IsVisible(AX: Integer; AY: Integer): BOOL;
begin
  Result := IsVisible(MakePoint(AX, AY));
end;

function TGPGraphics.IsVisible(const APoint: TGPPoint): BOOL;
begin
  Result := False;
  SetStatus(GdipIsVisiblePointI(FNative, APoint.X, APoint.Y, Result));
end;

function TGPGraphics.IsVisible(AX: Integer; AY: Integer; AWidth: Integer; AHeight: Integer): BOOL;
begin
  Result := IsVisible(MakeRect(AX, AY, AWidth, AHeight));
end;

function TGPGraphics.IsVisible(const ARect: TGPRect): BOOL;
begin
  Result := True;
  SetStatus(GdipIsVisibleRectI(FNative, ARect.X, ARect.Y, ARect.Width, ARect.Height, Result));
end;

function TGPGraphics.IsVisible(AX: Single; AY: Single): BOOL;
begin
  Result := IsVisible(MakePoint(AX, AY));
end;

function TGPGraphics.IsVisible(const APoint: TGPPointF): BOOL;
begin
  Result := False;
  SetStatus(GdipIsVisiblePoint(FNative, APoint.X, APoint.Y, Result));
end;

function TGPGraphics.IsVisible(AX: Single; AY: Single; AWidth: Single; AHeight: Single): BOOL;
begin
  Result := IsVisible(MakeRect(AX, AY, AWidth, AHeight));
end;

function TGPGraphics.IsVisible(const ARect: TGPRectF): BOOL;
begin
  Result := True;
  SetStatus(GdipIsVisibleRect(FNative, ARect.X, ARect.Y, ARect.Width, ARect.Height, Result));
end;

function TGPGraphics.Save: GraphicsState;
begin
  Result := 0;
  SetStatus(GdipSaveGraphics(FNative, Result));
end;

function TGPGraphics.Restore(AGstate: GraphicsState): TStatus;
begin
  Result := SetStatus(GdipRestoreGraphics(FNative, AGstate));
end;

function TGPGraphics.BeginContainer(const ADstrect: TGPRectF; const ASrcrect: TGPRectF;
  AUnit: TUnit): GraphicsContainer;
begin
  Result := 0;
  SetStatus(GdipBeginContainer(FNative, @ADstrect, @ASrcrect, AUnit, Result));
end;

function TGPGraphics.BeginContainer(const ADstrect: TGPRect; const ASrcrect: TGPRect; AUnit: TUnit): GraphicsContainer;
begin
  Result := 0;
  SetStatus(GdipBeginContainerI(FNative, @ADstrect, @ASrcrect, AUnit, Result));
end;

function TGPGraphics.BeginContainer: GraphicsContainer;
begin
  Result := 0;
  SetStatus(GdipBeginContainer2(FNative, Result));
end;

function TGPGraphics.EndContainer(AState: GraphicsContainer): TStatus;
begin
  Result := SetStatus(GdipEndContainer(FNative, AState));
end;

function TGPGraphics.AddMetafileComment(AData: PByte; ASizeData: UINT): TStatus;
begin
  Result := SetStatus(GdipComment(FNative, ASizeData, AData));
end;

class function TGPGraphics.GetHalftonePalette: HPALETTE;
begin
  Result := GdipCreateHalftonePalette;
end;

{ the image formats }

function GetImageDecodersSize(out ANumDecoders, ASize: UINT): TStatus;
begin
  Result := GdipGetImageDecodersSize(ANumDecoders, ASize);
end;

function GetImageDecoders(ANumDecoders, ASize: UINT; ADecoders: PImageCodecInfo): TStatus;
begin
  Result := GdipGetImageDecoders(ANumDecoders, ASize, ADecoders);
end;

function GetImageEncodersSize(out ANumEncoders, ASize: UINT): TStatus;
begin
  Result := GdipGetImageEncodersSize(ANumEncoders, ASize);
end;

function GetImageEncoders(ANumEncoders, ASize: UINT; AEncoders: PImageCodecInfo): TStatus;
begin
  Result := GdipGetImageEncoders(ANumEncoders, ASize, AEncoders);
end;

initialization
  StartupInput.GdiplusVersion := 1;
  { a DLL is started and ended under the loader's lock, where waiting for a thread of GDI+ would never end }
  StartupInput.SuppressBackgroundThread := IsLibrary;
  if (GdiplusStartup(gdiplusToken, @StartupInput, @StartupOutput) = Ok) and IsLibrary then
    StartupOutput.NotificationHook(HookToken);

finalization
  GenericSansSerifFamily.Free;
  GenericSerifFamily.Free;
  GenericMonospaceFamily.Free;
  GenericDefaultFormat.Free;
  GenericTypographicFormat.Free;

  IsShutDown := True;
  if gdiplusToken <> 0 then
  begin
    if HookToken <> 0 then
      StartupOutput.NotificationUnhook(HookToken);
    GdiplusShutdown(gdiplusToken);
  end;

end.
