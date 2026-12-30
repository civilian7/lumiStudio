/// <summary>
///   Typed options per symbology. zint's <c>Option1</c>, <c>Option2</c> and <c>Option3</c> mean different things
///   per symbology; the mapping is kept in this one place.
/// </summary>
/// <remarks>
///   <para>Warning: <c>TBarcodeOptions.Option1</c> is only a number with no meaning: in QR it is the error
///   correction level (1 to 4), in PDF417 0 to 8, in MaxiCode the mode (2 to 6), in Aztec the level (1 to 4). If each
///   caller memorizes this convention and puts it in, a barcode still comes out when it is wrong (it is just
///   encoded at a different grade, which the eye cannot distinguish). So the mapping is hidden inside
///   <c>ToOptions</c>.</para>
///
///   <para>Warning: this table is the truth. Keeping the mapping at each call site is easy to get wrong:
///   PDF417 has <c>Auto</c> as ordinal 0, so passing the ordinal as is shifts everything by one, and DataMatrix is
///   off from the 9th on because zint inserts DMRE sizes into the list. Both look like "a barcode comes out but the
///   grade/size differs from the one specified", caught neither by the build nor by the eye.</para>
///
///   <para>Each record is made with <c>Create</c> and gives engine options with <c>ToOptions</c>.
///   <c>ToOptions</c> does not touch values that were not specified: the default is zint automatic.</para>
/// </remarks>
unit System.Barcode.Options;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Barcode.Types;
{$ENDREGION}

type
{$REGION 'QR'}
  /// <summary>QR error correction level.</summary>
  /// <remarks>zint <c>Option1</c> = 1(L), 2(M), 3(Q), 4(H). Recovery rates are about 7, 15, 25, 30%.</remarks>
  TBarcodeQRErrorLevel = (
    /// <summary>L: about 7% recovery. Holds the most data.</summary>
    qelLow,
    /// <summary>M: about 15% recovery. zint default.</summary>
    qelMedium,
    /// <summary>Q: about 25% recovery.</summary>
    qelQuartile,
    /// <summary>H: about 30% recovery. Used when putting a logo on top.</summary>
    qelHigh
  );

  /// <summary>Common options of QR, MicroQR and rMQR.</summary>
  TBarcodeQROptions = record
    /// <summary>Error correction level.</summary>
    ErrorLevel: TBarcodeQRErrorLevel;
    /// <summary>Version (symbol size) 1 to 40. 0 means automatic.</summary>
    /// <remarks>Warning: fixing the version makes encoding fail when the data does not fit that size:
    ///   a common mistake is the barcode disappearing entirely while trying to fit the size.</remarks>
    Version: Integer;
    /// <summary>Extended Channel Interpretation. 0 means not specified.</summary>
    Eci: Integer;
    /// <summary>Holds Kanji and Kana compressed (also applies to Latin-1 and binary data).</summary>
    FullMultibyte: Boolean;

    /// <summary>Default: error correction M, automatic version.</summary>
    class function Create: TBarcodeQROptions; static;
    /// <summary>Converts to engine options.</summary>
    function ToOptions: TBarcodeOptions;
  end;
{$ENDREGION}

{$REGION 'PDF417'}
  /// <summary>PDF417 error correction level.</summary>
  /// <remarks>
  ///   Warning: zint <c>Option1</c> is 0 to 8 and <c>-1</c> is automatic. So passing <c>pelAuto</c> with
  ///   <c>Ord</c> becomes 0 (the weakest level), shifting everything by one.
  ///   <c>ToOptions</c> turns automatic into -1.
  /// </remarks>
  TBarcodePdf417ErrorLevel = (
    /// <summary>zint chooses according to data length.</summary>
    pelAuto,
    pelLevel0,
    pelLevel1,
    pelLevel2,
    pelLevel3,
    pelLevel4,
    pelLevel5,
    pelLevel6,
    pelLevel7,
    pelLevel8
  );

  /// <summary>PDF417 and MicroPDF417 options.</summary>
  TBarcodePdf417Options = record
    /// <summary>Error correction level.</summary>
    ErrorLevel: TBarcodePdf417ErrorLevel;
    /// <summary>Number of data columns 1 to 30. 0 means automatic.</summary>
    Columns: Integer;
    /// <summary>Number of rows 3 to 90. 0 means automatic.</summary>
    Rows: Integer;
    /// <summary>Extended Channel Interpretation. 0 means not specified.</summary>
    Eci: Integer;
    /// <summary>Height of one row (modules). 0 means zint default (PDF417 3X, MicroPDF417 2X).</summary>
    /// <remarks>
    ///   Warning: PDF417 is stacked, so its vertical size can be changed. Unlike matrix types whose modules must
    ///   be square, such as QR and DataMatrix: each row is read like a linear code, so taller rows do not hinder reading.
    ///   <para>The specification (ISO/IEC 15438) minimum is 3X. Going lower makes zint issue
    ///   <c>ZINT_WARN_NONCOMPLIANT</c> (a warning), but the symbol still comes out normally.
    ///   There is no upper limit.</para>
    ///   <para>Warning: it is the height of a single row, not the number of rows. If <see cref="Rows"/> is 0
    ///   (automatic) the row count is not known in advance, so it cannot be specified as a total height. It is passed to
    ///   zint's <c>HEIGHTPERROW_MODE</c>.</para>
    /// </remarks>
    RowHeight: Integer;

    /// <summary>Default: everything automatic.</summary>
    class function Create: TBarcodePdf417Options; static;
    /// <summary>Converts to engine options.</summary>
    function ToOptions: TBarcodeOptions;
  end;
{$ENDREGION}

{$REGION 'DataMatrix'}
  /// <summary>DataMatrix symbol size.</summary>
  /// <remarks>
  ///   Warning: the order must be the same as the zint table. <c>ToOptions</c> passes the ordinal as
  ///   <c>Option2</c> (automatic is 0). zint lists square and rectangle (DMRE) mixed, so writing "squares first,
  ///   rectangles later" goes off from the 9th on: a size different from the one specified comes out while the barcode
  ///   itself looks fine. The source is <c>dm_matrixH</c>/<c>dm_matrixW</c> in
  ///   <c>dll/barcode/third_party/backend/dmatrix.h</c>. When upgrading zint, check this table against it.
  /// </remarks>
  TBarcodeDataMatrixSize = (
    /// <summary>zint chooses according to the data.</summary>
    dmsAuto,
    dms10x10, dms12x12, dms8x18,  dms14x14,
    dms8x32,  dms16x16, dms12x26, dms18x18,
    dms8x48,  dms20x20, dms12x36, dms8x64,
    dms22x22, dms16x36, dms8x80,  dms24x24,
    dms8x96,  dms12x64, dms26x26, dms20x36,
    dms16x48, dms8x120, dms20x44, dms32x32,
    dms16x64, dms8x144, dms12x88, dms26x40,
    dms22x48, dms24x48, dms20x64, dms36x36,
    dms26x48, dms24x64, dms40x40, dms26x64,
    dms44x44, dms48x48, dms52x52, dms64x64,
    dms72x72, dms80x80, dms88x88, dms96x96,
    dms104x104, dms120x120, dms132x132, dms144x144
  );

  /// <summary>DataMatrix automatic size selection method.</summary>
  TBarcodeDataMatrixShape = (
    /// <summary>Both square and rectangle are candidates. DMRE excluded (zint default).</summary>
    dmshAny,
    /// <summary>Chooses square only.</summary>
    dmshSquare,
    /// <summary>Also includes DMRE (extended rectangle) sizes as candidates.</summary>
    dmshDmre
  );

  /// <summary>DataMatrix options.</summary>
  TBarcodeDataMatrixOptions = record
    /// <summary>Symbol size. If <c>dmsAuto</c>, <c>Shape</c> decides the candidates.</summary>
    Size: TBarcodeDataMatrixSize;
    /// <summary>Which sizes are candidates when automatic.</summary>
    Shape: TBarcodeDataMatrixShape;
    /// <summary>Extended Channel Interpretation. 0 means not specified.</summary>
    /// <remarks>26 for UTF-8 data.</remarks>
    Eci: Integer;

    /// <summary>Default: automatic size.</summary>
    class function Create: TBarcodeDataMatrixOptions; static;
    /// <summary>Converts to engine options.</summary>
    function ToOptions: TBarcodeOptions;
  end;
{$ENDREGION}

{$REGION 'Aztec'}
  /// <summary>Aztec error correction level.</summary>
  /// <remarks>
  ///   Warning: zint takes levels 1 to 4, not percentages (1=10%, 2=23%, 3=36%, 4=50%).
  ///   Passing a percentage as is is out of range and encoding fails.
  /// </remarks>
  TBarcodeAztecErrorLevel = (
    /// <summary>zint chooses according to data length (about 23%).</summary>
    aelAuto,
    /// <summary>About 10%.</summary>
    aelPercent10,
    /// <summary>About 23%.</summary>
    aelPercent23,
    /// <summary>About 36%.</summary>
    aelPercent36,
    /// <summary>About 50%.</summary>
    aelPercent50
  );

  /// <summary>Aztec and Aztec Rune options.</summary>
  TBarcodeAztecOptions = record
    /// <summary>Error correction level.</summary>
    ErrorLevel: TBarcodeAztecErrorLevel;
    /// <summary>Symbol size 1 to 36. 0 means automatic.</summary>
    /// <remarks>1 to 4 are Compact Aztec, 5 to 36 the number of layers of full Aztec.</remarks>
    Size: Integer;
    /// <summary>Extended Channel Interpretation. 0 means not specified.</summary>
    Eci: Integer;
    /// <summary>Holds Kanji and Kana compressed.</summary>
    FullMultibyte: Boolean;

    /// <summary>Default: everything automatic.</summary>
    class function Create: TBarcodeAztecOptions; static;
    /// <summary>Converts to engine options.</summary>
    function ToOptions: TBarcodeOptions;
  end;
{$ENDREGION}

{$REGION 'MaxiCode'}
  /// <summary>MaxiCode mode.</summary>
  /// <remarks>zint <c>Option1</c> = 2 to 6. Modes 2 and 3 are structured carrier messages holding a postal code.</remarks>
  TBarcodeMaxiCodeMode = (
    /// <summary>Mode 2: numeric postal code (US).</summary>
    mcmMode2,
    /// <summary>Mode 3: alphanumeric postal code (other countries).</summary>
    mcmMode3,
    /// <summary>Mode 4: standard symbol. The default.</summary>
    mcmMode4,
    /// <summary>Mode 5: enhanced error correction.</summary>
    mcmMode5,
    /// <summary>Mode 6: reader programming.</summary>
    mcmMode6
  );

  /// <summary>MaxiCode options.</summary>
  TBarcodeMaxiCodeOptions = record
    /// <summary>Mode.</summary>
    Mode: TBarcodeMaxiCodeMode;
    /// <summary>Extended Channel Interpretation. 0 means not specified.</summary>
    Eci: Integer;

    /// <summary>Default: mode 4.</summary>
    class function Create: TBarcodeMaxiCodeOptions; static;
    /// <summary>Converts to engine options.</summary>
    function ToOptions: TBarcodeOptions;
  end;
{$ENDREGION}

{$REGION 'GS1'}
  /// <summary>Which brackets to write application identifiers (AI) with in GS1 data.</summary>
  TBarcodeGS1Syntax = (
    /// <summary>Square brackets: <c>[01]09501101530003</c>. zint default.</summary>
    gsBracket,
    /// <summary>Round brackets: <c>(01)09501101530003</c>. The notation of GS1 documents and what people write.</summary>
    gsParenthesis
  );
{$ENDREGION}

{$REGION '회전'}
  /// <summary>Angle at which the symbol is drawn rotated.</summary>
  /// <remarks>
  ///   Warning: only multiples of 90 degrees. Rotating by an arbitrary angle misaligns module boundaries with the
  ///   pixel grid, making bar widths uneven, and reading breaks at that moment (readers decode by width ratios,
  ///   not absolute widths). What is actually needed, such as vertical labels, is quadrant rotation.
  /// </remarks>
  TBarcodeAngle = (
    /// <summary>Not rotated.</summary>
    ba0,
    /// <summary>90 degrees clockwise: a vertical layout read from bottom to top.</summary>
    ba90,
    /// <summary>180 degrees.</summary>
    ba180,
    /// <summary>270 degrees clockwise: a vertical layout read from top to bottom.</summary>
    ba270
  );
{$ENDREGION}

{$REGION 'HRT'}
  /// <summary>Which side of the symbol to put the human readable text (HRT) on.</summary>
  TBarcodeTextPosition = (
    /// <summary>Where zint put it: usually below the symbol.</summary>
    btpDefault,
    /// <summary>Above the symbol. Pushes the symbol down to make room.</summary>
    btpTop
  );

{$ENDREGION}

{$REGION 'Composite'}
  /// <summary>2D component method of GS1 Composite.</summary>
  /// <remarks>
  ///   zint <c>Option1</c> = 1(CC-A), 2(CC-B), 3(CC-C). The capacity is A &lt; B &lt; C.
  ///   Warning: CC-C can only be put on GS1-128: specifying it for the DataBar family fails.
  /// </remarks>
  TBarcodeCompositeMode = (
    /// <summary>zint chooses according to data length. Usually leave it as is.</summary>
    ccmAuto,
    /// <summary>CC-A: the smallest format, based on MicroPDF417.</summary>
    ccmCcA,
    /// <summary>CC-B: based on MicroPDF417. Holds more than CC-A.</summary>
    ccmCcB,
    /// <summary>CC-C: based on PDF417. GS1-128 only.</summary>
    ccmCcC
  );

  /// <summary>
  ///   GS1 Composite options: the linear component and the 2D component are encoded as one symbol.
  /// </summary>
  /// <remarks>
  ///   Warning: there are two pieces of data. The 2D component goes in <c>Encode</c>'s <c>AData</c>, the linear
  ///   component here in <see cref="Linear"/>. Reversing the order makes zint fail with
  ///   <c>No primary (linear component)</c> or reject it as data that does not fit the linear code, so it does not go
  ///   wrong silently.
  /// </remarks>
  TBarcodeCompositeOptions = record
    /// <summary>2D component method.</summary>
    Mode: TBarcodeCompositeMode;
    /// <summary>Linear component data. Leaving it empty makes encoding fail.</summary>
    /// <remarks>Must follow the format the symbology requires: 12 to 13 digits for EAN-13, GS1 data with AIs for
    ///   GS1-128/DataBar.</remarks>
    Linear: string;
    /// <summary>Which brackets the AIs are written with. Applies to both the 2D and linear components.</summary>
    GS1Syntax: TBarcodeGS1Syntax;

    /// <summary>Default: automatic method, AIs in round brackets.</summary>
    class function Create: TBarcodeCompositeOptions; static;
    /// <summary>Converts to engine options.</summary>
    /// <remarks>Composite is always GS1 data, so <c>InputMode</c> is set as well.</remarks>
    function ToOptions: TBarcodeOptions;
  end;
{$ENDREGION}

const
  /// <summary>QR error correction level → zint <c>Option1</c>.</summary>
  BARCODE_QR_ECC: array[TBarcodeQRErrorLevel] of Integer = (1, 2, 3, 4);

  /// <summary>Aztec error correction level → zint <c>Option1</c>. Automatic is 0 (not specified).</summary>
  BARCODE_AZTEC_ECC: array[TBarcodeAztecErrorLevel] of Integer = (0, 1, 2, 3, 4);

  /// <summary>MaxiCode mode → zint <c>Option1</c>.</summary>
  BARCODE_MAXICODE_MODE: array[TBarcodeMaxiCodeMode] of Integer = (2, 3, 4, 5, 6);

  /// <summary>Composite 2D component method → zint <c>Option1</c>. Automatic is 0 (not specified).</summary>
  BARCODE_COMPOSITE_MODE: array[TBarcodeCompositeMode] of Integer = (0, 1, 2, 3);

  /// <summary>zint <c>input_mode</c>: interpret data as GS1.</summary>
  BARCODE_GS1_MODE = 2;
  /// <summary>zint <c>input_mode</c> bit: AIs are written with round brackets.</summary>
  BARCODE_GS1PARENS_MODE = $0010;
  /// <summary>zint <c>input_mode</c>: the data is UTF-8.</summary>
  BARCODE_UNICODE_MODE = 1;
  /// <summary>zint <c>input_mode</c> bit: read <c>Height</c> as the height of one row.</summary>
  BARCODE_HEIGHTPERROW_MODE = $0040;
  /// <summary>
  ///   Low three bits of zint <c>input_mode</c>: the data interpretation mode (Data/Unicode/GS1).
  /// </summary>
  /// <remarks>
  ///   Warning: this place is a value, not bit flags (0=Data, 1=Unicode, 2=GS1).
  ///   Above it (<c>$0008</c> and up) are flags. Assigning <c>InputMode</c> as a whole when changing the interpretation
  ///   mode erases the upper flags too.
  /// </remarks>
  BARCODE_INPUT_MODE_MASK = $0007;

  /// <summary>zint <c>Option3</c>: turns on Kanji/Kana compression.</summary>
  BARCODE_FULL_MULTIBYTE = 200;
  /// <summary>zint <c>Option3</c>: look only at squares in DataMatrix automatic selection.</summary>
  BARCODE_DM_SQUARE = 100;
  /// <summary>zint <c>Option3</c>: include DMRE in DataMatrix automatic selection.</summary>
  BARCODE_DM_DMRE = 101;

  /// <summary>ECI number meaning UTF-8.</summary>
  BARCODE_ECI_UTF8 = 26;

type
{$REGION 'published 설정 객체'}
  /// <summary>Common ancestor of the symbology settings exposed in the designer.</summary>
  /// <remarks>
  ///   Warning: records cannot be <c>published</c>: so values stay in records and only the surface exposed to the
  ///   designer is wrapped in this <c>TPersistent</c> branch. Changing a value is reported with
  ///   <see cref="OnChange"/> so the owning control re-encodes.
  /// </remarks>
  TBarcodeSettings = class(TPersistent)
  private
    FOnChange: TNotifyEvent;
  protected
    /// <summary>Notifies the owner that a value changed.</summary>
    procedure Changed;
  public
    /// <summary>Fired when a value changes. The owning control uses it to re-encode.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  /// <summary>QR, MicroQR and rMQR settings.</summary>
  TBarcodeQRSettings = class(TBarcodeSettings)
  private
    FValue: TBarcodeQROptions;

    function  GetEci: Integer;
    function  GetErrorLevel: TBarcodeQRErrorLevel;
    function  GetFullMultibyte: Boolean;
    function  GetVersion: Integer;
    procedure SetEci(const AValue: Integer);
    procedure SetErrorLevel(const AValue: TBarcodeQRErrorLevel);
    procedure SetFullMultibyte(const AValue: Boolean);
    procedure SetVersion(const AValue: Integer);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>Converts to engine options.</summary>
    function  ToOptions: TBarcodeOptions;
    /// <summary>The record value as is.</summary>
    property Value: TBarcodeQROptions read FValue write FValue;
  published
    /// <summary>Error correction level. <c>qelHigh</c> is needed if a logo is put on top.</summary>
    property ErrorLevel: TBarcodeQRErrorLevel read GetErrorLevel write SetErrorLevel
      default qelMedium;
    /// <summary>Version (symbol size) 1 to 40. 0 means automatic.</summary>
    property Version: Integer read GetVersion write SetVersion default 0;
    /// <summary>Extended Channel Interpretation. 0 means not specified.</summary>
    property Eci: Integer read GetEci write SetEci default 0;
    /// <summary>Whether to turn on Kanji/Kana compression.</summary>
    property FullMultibyte: Boolean read GetFullMultibyte write SetFullMultibyte default False;
  end;

  /// <summary>PDF417 and MicroPDF417 settings.</summary>
  TBarcodePdf417Settings = class(TBarcodeSettings)
  private
    FValue: TBarcodePdf417Options;

    function  GetColumns: Integer;
    function  GetEci: Integer;
    function  GetErrorLevel: TBarcodePdf417ErrorLevel;
    function  GetRowHeight: Integer;
    function  GetRows: Integer;
    procedure SetColumns(const AValue: Integer);
    procedure SetEci(const AValue: Integer);
    procedure SetErrorLevel(const AValue: TBarcodePdf417ErrorLevel);
    procedure SetRowHeight(const AValue: Integer);
    procedure SetRows(const AValue: Integer);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>Converts to engine options.</summary>
    function  ToOptions: TBarcodeOptions;
    /// <summary>The record value as is.</summary>
    property Value: TBarcodePdf417Options read FValue write FValue;
  published
    /// <summary>Error correction level.</summary>
    property ErrorLevel: TBarcodePdf417ErrorLevel read GetErrorLevel write SetErrorLevel
      default pelAuto;
    /// <summary>Number of data columns 1 to 30. 0 means automatic.</summary>
    property Columns: Integer read GetColumns write SetColumns default 0;
    /// <summary>Number of rows 3 to 90. 0 means automatic.</summary>
    property Rows: Integer read GetRows write SetRows default 0;
    /// <summary>
    ///   Height of one row (modules). 0 means zint default (PDF417 3X, MicroPDF417 2X).
    /// </summary>
    /// <remarks>
    ///   Warning: PDF417 can change its vertical size: being stacked, each row is read like a linear code, so
    ///   taller rows do not hinder reading. The specification minimum is 3X and going below only makes zint warn
    ///   (the symbol still comes out). There is no upper limit.
    ///   For details see <see cref="TBarcodePdf417Options.RowHeight"/>.
    /// </remarks>
    property RowHeight: Integer read GetRowHeight write SetRowHeight default 0;
    /// <summary>Extended Channel Interpretation. 0 means not specified.</summary>
    property Eci: Integer read GetEci write SetEci default 0;
  end;

  /// <summary>DataMatrix settings.</summary>
  TBarcodeDataMatrixSettings = class(TBarcodeSettings)
  private
    FValue: TBarcodeDataMatrixOptions;

    function  GetEci: Integer;
    function  GetShape: TBarcodeDataMatrixShape;
    function  GetSize: TBarcodeDataMatrixSize;
    procedure SetEci(const AValue: Integer);
    procedure SetShape(const AValue: TBarcodeDataMatrixShape);
    procedure SetSize(const AValue: TBarcodeDataMatrixSize);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>Converts to engine options.</summary>
    function  ToOptions: TBarcodeOptions;
    /// <summary>The record value as is.</summary>
    property Value: TBarcodeDataMatrixOptions read FValue write FValue;
  published
    /// <summary>Symbol size. Warning: the ordinal is stored in the form file, so the enum order must not change.</summary>
    property Size: TBarcodeDataMatrixSize read GetSize write SetSize default dmsAuto;
    /// <summary>Which sizes are candidates when automatic.</summary>
    property Shape: TBarcodeDataMatrixShape read GetShape write SetShape default dmshAny;
    /// <summary>Extended Channel Interpretation. 26 for UTF-8.</summary>
    property Eci: Integer read GetEci write SetEci default 0;
  end;

  /// <summary>Aztec and Aztec Rune settings.</summary>
  TBarcodeAztecSettings = class(TBarcodeSettings)
  private
    FValue: TBarcodeAztecOptions;

    function  GetEci: Integer;
    function  GetErrorLevel: TBarcodeAztecErrorLevel;
    function  GetFullMultibyte: Boolean;
    function  GetSize: Integer;
    procedure SetEci(const AValue: Integer);
    procedure SetErrorLevel(const AValue: TBarcodeAztecErrorLevel);
    procedure SetFullMultibyte(const AValue: Boolean);
    procedure SetSize(const AValue: Integer);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>Converts to engine options.</summary>
    function  ToOptions: TBarcodeOptions;
    /// <summary>The record value as is.</summary>
    property Value: TBarcodeAztecOptions read FValue write FValue;
  published
    /// <summary>Error correction level.</summary>
    property ErrorLevel: TBarcodeAztecErrorLevel read GetErrorLevel write SetErrorLevel
      default aelAuto;
    /// <summary>Symbol size 1 to 36. 0 means automatic.</summary>
    property Size: Integer read GetSize write SetSize default 0;
    /// <summary>Extended Channel Interpretation. 0 means not specified.</summary>
    property Eci: Integer read GetEci write SetEci default 0;
    /// <summary>Whether to turn on Kanji/Kana compression.</summary>
    property FullMultibyte: Boolean read GetFullMultibyte write SetFullMultibyte default False;
  end;

  /// <summary>MaxiCode settings.</summary>
  TBarcodeMaxiCodeSettings = class(TBarcodeSettings)
  private
    FValue: TBarcodeMaxiCodeOptions;

    function  GetEci: Integer;
    function  GetMode: TBarcodeMaxiCodeMode;
    procedure SetEci(const AValue: Integer);
    procedure SetMode(const AValue: TBarcodeMaxiCodeMode);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>Converts to engine options.</summary>
    function  ToOptions: TBarcodeOptions;
    /// <summary>The record value as is.</summary>
    property Value: TBarcodeMaxiCodeOptions read FValue write FValue;
  published
    /// <summary>Mode.</summary>
    property Mode: TBarcodeMaxiCodeMode read GetMode write SetMode default mcmMode4;
    /// <summary>Extended Channel Interpretation. 0 means not specified.</summary>
    property Eci: Integer read GetEci write SetEci default 0;
  end;

  /// <summary>HRT display settings.</summary>
  /// <remarks>
  ///   Warning: the font is not kept as a <c>TFont</c>: that would tie this package to the VCL, and D2D picks
  ///   the font by family name, size, weight and italic anyway. Whoever handles the screen rendering uses those four as
  ///   they are, and if a <c>TFont</c> is wanted on the form, the caller copies it over.
  ///
  ///   Warning: HRT is not decoration: it is the last resort for a person to type by hand when the reader fails.
  ///   Keep a monospace font whose digits are easy to tell apart (<c>0</c>/<c>O</c>, <c>1</c>/<c>l</c>).
  /// </remarks>
  TBarcodeTextSettings = class(TBarcodeSettings)
  private
    FBold: Boolean;
    FFontName: string;
    FFontSize: Single;
    FItalic: Boolean;
    FPosition: TBarcodeTextPosition;

    procedure SetBold(const AValue: Boolean);
    procedure SetFontName(const AValue: string);
    procedure SetFontSize(const AValue: Single);
    procedure SetItalic(const AValue: Boolean);
    procedure SetPosition(const AValue: TBarcodeTextPosition);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Font family. If empty, uses the control default (monospace).</summary>
    property FontName: string read FFontName write SetFontName;
    /// <summary>Font size (pt). If 0, uses the size zint decided, fitted to the scale.</summary>
    /// <remarks>Warning: giving a fixed size makes the text cover the bars when the control is shrunk:
    ///   0 (automatic) is safe.</remarks>
    property FontSize: Single read FFontSize write SetFontSize;
    /// <summary>Whether the font is bold.</summary>
    property Bold: Boolean read FBold write SetBold default False;
    /// <summary>Whether the font is italic.</summary>
    property Italic: Boolean read FItalic write SetItalic default False;
    /// <summary>Which side of the symbol to put it on.</summary>
    property Position: TBarcodeTextPosition read FPosition write SetPosition
      default btpDefault;
  end;

  /// <summary>GS1 Composite settings.</summary>
  TBarcodeCompositeSettings = class(TBarcodeSettings)
  private
    FValue: TBarcodeCompositeOptions;

    function  GetGS1Syntax: TBarcodeGS1Syntax;
    function  GetLinear: string;
    function  GetMode: TBarcodeCompositeMode;
    procedure SetGS1Syntax(const AValue: TBarcodeGS1Syntax);
    procedure SetLinear(const AValue: string);
    procedure SetMode(const AValue: TBarcodeCompositeMode);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>Converts to engine options.</summary>
    function  ToOptions: TBarcodeOptions;
    /// <summary>The record value as is.</summary>
    property Value: TBarcodeCompositeOptions read FValue write FValue;
  published
    /// <summary>2D component method.</summary>
    property Mode: TBarcodeCompositeMode read GetMode write SetMode default ccmAuto;
    /// <summary>Linear component data. Warning: leaving it empty makes encoding fail.</summary>
    property Linear: string read GetLinear write SetLinear;
    /// <summary>Which brackets the AIs are written with.</summary>
    property GS1Syntax: TBarcodeGS1Syntax read GetGS1Syntax write SetGS1Syntax
      default gsParenthesis;
  end;
{$ENDREGION}

/// <summary>
///   Whether this symbology is GS1 Composite: one that takes a separate linear component.
/// </summary>
/// <param name="ASymbology">Target symbology.</param>
/// <returns>True if Composite.</returns>
/// <remarks>
///   Warning: a Composite symbol has two pieces of data. The 2D component goes in <c>AData</c> as usual and the
///   linear component in <c>TBarcodeOptions.Primary</c>. Leaving the linear component empty makes zint fail with
///   <c>No primary (linear component)</c>.
/// </remarks>
function BarcodeIsComposite(ASymbology: TBarcodeSymbology): Boolean;

/// <summary>Whether this symbology uses <c>TBarcodeQROptions</c>.</summary>
function BarcodeIsQRFamily(ASymbology: TBarcodeSymbology): Boolean;
/// <summary>Whether this symbology uses <c>TBarcodePdf417Options</c>.</summary>
function BarcodeIsPdf417Family(ASymbology: TBarcodeSymbology): Boolean;
/// <summary>Whether this symbology uses <c>TBarcodeDataMatrixOptions</c>.</summary>
function BarcodeIsDataMatrixFamily(ASymbology: TBarcodeSymbology): Boolean;
/// <summary>Whether this symbology uses <c>TBarcodeAztecOptions</c>.</summary>
function BarcodeIsAztecFamily(ASymbology: TBarcodeSymbology): Boolean;
/// <summary>Whether this symbology uses <c>TBarcodeMaxiCodeOptions</c>.</summary>
function BarcodeIsMaxiCodeFamily(ASymbology: TBarcodeSymbology): Boolean;

/// <summary>
///   Whether this symbology is stacked: linear code stacked in several rows.
/// </summary>
/// <param name="ASymbology">Target symbology.</param>
/// <returns>True if stacked.</returns>
/// <remarks>
///   Warning: this decides whether it may be stretched vertically. Stacked types read each row like a linear
///   code, so row height is not tied to the module width (X): the PDF417 specification row height is 3X and going
///   higher does not hinder reading. Matrix types (QR, DataMatrix, Aztec, DotCode) are grids with equal width and
///   height, so stretching breaks the grid.
///   <para>Warning: do not decide by "two or more rows" (<c>Rows > 1</c>): that binds stacked types to square too, and
///   PDF417 does not stretch vertically, which is where the misunderstanding "PDF417 cannot be resized
///   vertically" comes from.</para>
///   <para>Warning: zint has no capability bit telling this. <c>ZINT_CAP_STACKABLE</c> has a different
///   meaning, "can it be stacked with other symbols" (linear codes), and <c>ZINT_CAP_FIXED_RATIO</c> is
///   only the three MaxiCode, DotCode and Ultracode (<c>z_is_fixed_ratio</c> in
///   <c>vendor/backend/common.c</c>). So they are listed here: when upgrading zint, check this list along with added
///   symbologies.</para>
/// </remarks>
function BarcodeIsStacked(ASymbology: TBarcodeSymbology): Boolean;

/// <summary>Sets <c>input_mode</c> so GS1 data can be carried.</summary>
/// <param name="AOptions">Options to change. Other values are not touched.</param>
/// <param name="ASyntax">Whether the AIs are written with round or square brackets.</param>
/// <remarks>
///   Warning: we do not keep the AI table: zint validates. Keeping the AI table ourselves would only leave that table
///   outdated when the GS1 specification changes.
/// </remarks>
procedure BarcodeSetGS1(var AOptions: TBarcodeOptions;
  ASyntax: TBarcodeGS1Syntax = gsParenthesis);

implementation

{$REGION 'TBarcodeQROptions'}
class function TBarcodeQROptions.Create: TBarcodeQROptions;
begin
  Result := Default(TBarcodeQROptions);
  Result.ErrorLevel := qelMedium;
end;

function TBarcodeQROptions.ToOptions: TBarcodeOptions;
begin
  Result := TBarcodeOptions.Create;
  Result.Option1 := BARCODE_QR_ECC[ErrorLevel];
  Result.Option2 := Version;
  Result.Eci := Eci;
  if FullMultibyte then
  begin
    Result.Option3 := BARCODE_FULL_MULTIBYTE;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodePdf417Options'}
class function TBarcodePdf417Options.Create: TBarcodePdf417Options;
begin
  Result := Default(TBarcodePdf417Options);
end;

function TBarcodePdf417Options.ToOptions: TBarcodeOptions;
begin
  Result := TBarcodeOptions.Create;
  { 주의: 자동은 -1 이다. 0 은 "수준 0" 이라는 <b>유효한 값</b>이라 서수를 그대로 쓰면
    자동을 고른 사용자가 가장 약한 오류정정을 받는다. }
  if ErrorLevel = pelAuto then
  begin
    Result.Option1 := -1;
  end
  else
  begin
    Result.Option1 := Ord(ErrorLevel) - 1;
  end;

  Result.Option2 := Columns;
  Result.Option3 := Rows;
  Result.Eci := Eci;

  { 행 높이는 zint 의 <b>행당 높이</b> 모드로 넘긴다 — 전체 높이로 주면 행 수가
    자동일 때 값을 정할 수 없다. 0 이면 아무것도 세우지 않아 zint 기본(3X)이 된다. }
  if RowHeight > 0 then
  begin
    Result.Height := RowHeight;
    Result.InputMode := Result.InputMode or BARCODE_HEIGHTPERROW_MODE;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeDataMatrixOptions'}
class function TBarcodeDataMatrixOptions.Create: TBarcodeDataMatrixOptions;
begin
  Result := Default(TBarcodeDataMatrixOptions);
end;

function TBarcodeDataMatrixOptions.ToOptions: TBarcodeOptions;
begin
  Result := TBarcodeOptions.Create;
  { dmsAuto 가 0 이고 zint 도 0 이 자동이라 서수가 그대로 맞는다. }
  Result.Option2 := Ord(Size);
  Result.Eci := Eci;

  case Shape of
    dmshSquare:
      begin
        Result.Option3 := BARCODE_DM_SQUARE;
      end;
    dmshDmre:
      begin
        Result.Option3 := BARCODE_DM_DMRE;
      end;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeAztecOptions'}
class function TBarcodeAztecOptions.Create: TBarcodeAztecOptions;
begin
  Result := Default(TBarcodeAztecOptions);
end;

function TBarcodeAztecOptions.ToOptions: TBarcodeOptions;
begin
  Result := TBarcodeOptions.Create;
  Result.Option1 := BARCODE_AZTEC_ECC[ErrorLevel];
  Result.Option2 := Size;
  Result.Eci := Eci;
  if FullMultibyte then
  begin
    Result.Option3 := BARCODE_FULL_MULTIBYTE;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeMaxiCodeOptions'}
class function TBarcodeMaxiCodeOptions.Create: TBarcodeMaxiCodeOptions;
begin
  Result := Default(TBarcodeMaxiCodeOptions);
  Result.Mode := mcmMode4;
end;

function TBarcodeMaxiCodeOptions.ToOptions: TBarcodeOptions;
begin
  Result := TBarcodeOptions.Create;
  Result.Option1 := BARCODE_MAXICODE_MODE[Mode];
  Result.Eci := Eci;
end;
{$ENDREGION}

{$REGION 'TBarcodeSettings'}
procedure TBarcodeSettings.Changed;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeQRSettings'}
constructor TBarcodeQRSettings.Create;
begin
  inherited Create;
  FValue := TBarcodeQROptions.Create;
end;

procedure TBarcodeQRSettings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodeQRSettings then
  begin
    FValue := TBarcodeQRSettings(ASource).Value;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

function TBarcodeQRSettings.ToOptions: TBarcodeOptions;
begin
  Result := FValue.ToOptions;
end;

function TBarcodeQRSettings.GetErrorLevel: TBarcodeQRErrorLevel;
begin
  Result := FValue.ErrorLevel;
end;

procedure TBarcodeQRSettings.SetErrorLevel(const AValue: TBarcodeQRErrorLevel);
begin
  if FValue.ErrorLevel <> AValue then
  begin
    FValue.ErrorLevel := AValue;
    Changed;
  end;
end;

function TBarcodeQRSettings.GetVersion: Integer;
begin
  Result := FValue.Version;
end;

procedure TBarcodeQRSettings.SetVersion(const AValue: Integer);
begin
  if FValue.Version <> AValue then
  begin
    FValue.Version := AValue;
    Changed;
  end;
end;

function TBarcodeQRSettings.GetEci: Integer;
begin
  Result := FValue.Eci;
end;

procedure TBarcodeQRSettings.SetEci(const AValue: Integer);
begin
  if FValue.Eci <> AValue then
  begin
    FValue.Eci := AValue;
    Changed;
  end;
end;

function TBarcodeQRSettings.GetFullMultibyte: Boolean;
begin
  Result := FValue.FullMultibyte;
end;

procedure TBarcodeQRSettings.SetFullMultibyte(const AValue: Boolean);
begin
  if FValue.FullMultibyte <> AValue then
  begin
    FValue.FullMultibyte := AValue;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodePdf417Settings'}
constructor TBarcodePdf417Settings.Create;
begin
  inherited Create;
  FValue := TBarcodePdf417Options.Create;
end;

procedure TBarcodePdf417Settings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodePdf417Settings then
  begin
    FValue := TBarcodePdf417Settings(ASource).Value;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

function TBarcodePdf417Settings.ToOptions: TBarcodeOptions;
begin
  Result := FValue.ToOptions;
end;

function TBarcodePdf417Settings.GetErrorLevel: TBarcodePdf417ErrorLevel;
begin
  Result := FValue.ErrorLevel;
end;

procedure TBarcodePdf417Settings.SetErrorLevel(const AValue: TBarcodePdf417ErrorLevel);
begin
  if FValue.ErrorLevel <> AValue then
  begin
    FValue.ErrorLevel := AValue;
    Changed;
  end;
end;

function TBarcodePdf417Settings.GetColumns: Integer;
begin
  Result := FValue.Columns;
end;

procedure TBarcodePdf417Settings.SetColumns(const AValue: Integer);
begin
  if FValue.Columns <> AValue then
  begin
    FValue.Columns := AValue;
    Changed;
  end;
end;

function TBarcodePdf417Settings.GetRows: Integer;
begin
  Result := FValue.Rows;
end;

procedure TBarcodePdf417Settings.SetRows(const AValue: Integer);
begin
  if FValue.Rows <> AValue then
  begin
    FValue.Rows := AValue;
    Changed;
  end;
end;

function TBarcodePdf417Settings.GetRowHeight: Integer;
begin
  Result := FValue.RowHeight;
end;

procedure TBarcodePdf417Settings.SetRowHeight(const AValue: Integer);
begin
  if FValue.RowHeight <> AValue then
  begin
    FValue.RowHeight := AValue;
    Changed;
  end;
end;

function TBarcodePdf417Settings.GetEci: Integer;
begin
  Result := FValue.Eci;
end;

procedure TBarcodePdf417Settings.SetEci(const AValue: Integer);
begin
  if FValue.Eci <> AValue then
  begin
    FValue.Eci := AValue;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeDataMatrixSettings'}
constructor TBarcodeDataMatrixSettings.Create;
begin
  inherited Create;
  FValue := TBarcodeDataMatrixOptions.Create;
end;

procedure TBarcodeDataMatrixSettings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodeDataMatrixSettings then
  begin
    FValue := TBarcodeDataMatrixSettings(ASource).Value;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

function TBarcodeDataMatrixSettings.ToOptions: TBarcodeOptions;
begin
  Result := FValue.ToOptions;
end;

function TBarcodeDataMatrixSettings.GetSize: TBarcodeDataMatrixSize;
begin
  Result := FValue.Size;
end;

procedure TBarcodeDataMatrixSettings.SetSize(const AValue: TBarcodeDataMatrixSize);
begin
  if FValue.Size <> AValue then
  begin
    FValue.Size := AValue;
    Changed;
  end;
end;

function TBarcodeDataMatrixSettings.GetShape: TBarcodeDataMatrixShape;
begin
  Result := FValue.Shape;
end;

procedure TBarcodeDataMatrixSettings.SetShape(const AValue: TBarcodeDataMatrixShape);
begin
  if FValue.Shape <> AValue then
  begin
    FValue.Shape := AValue;
    Changed;
  end;
end;

function TBarcodeDataMatrixSettings.GetEci: Integer;
begin
  Result := FValue.Eci;
end;

procedure TBarcodeDataMatrixSettings.SetEci(const AValue: Integer);
begin
  if FValue.Eci <> AValue then
  begin
    FValue.Eci := AValue;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeAztecSettings'}
constructor TBarcodeAztecSettings.Create;
begin
  inherited Create;
  FValue := TBarcodeAztecOptions.Create;
end;

procedure TBarcodeAztecSettings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodeAztecSettings then
  begin
    FValue := TBarcodeAztecSettings(ASource).Value;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

function TBarcodeAztecSettings.ToOptions: TBarcodeOptions;
begin
  Result := FValue.ToOptions;
end;

function TBarcodeAztecSettings.GetErrorLevel: TBarcodeAztecErrorLevel;
begin
  Result := FValue.ErrorLevel;
end;

procedure TBarcodeAztecSettings.SetErrorLevel(const AValue: TBarcodeAztecErrorLevel);
begin
  if FValue.ErrorLevel <> AValue then
  begin
    FValue.ErrorLevel := AValue;
    Changed;
  end;
end;

function TBarcodeAztecSettings.GetSize: Integer;
begin
  Result := FValue.Size;
end;

procedure TBarcodeAztecSettings.SetSize(const AValue: Integer);
begin
  if FValue.Size <> AValue then
  begin
    FValue.Size := AValue;
    Changed;
  end;
end;

function TBarcodeAztecSettings.GetEci: Integer;
begin
  Result := FValue.Eci;
end;

procedure TBarcodeAztecSettings.SetEci(const AValue: Integer);
begin
  if FValue.Eci <> AValue then
  begin
    FValue.Eci := AValue;
    Changed;
  end;
end;

function TBarcodeAztecSettings.GetFullMultibyte: Boolean;
begin
  Result := FValue.FullMultibyte;
end;

procedure TBarcodeAztecSettings.SetFullMultibyte(const AValue: Boolean);
begin
  if FValue.FullMultibyte <> AValue then
  begin
    FValue.FullMultibyte := AValue;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeMaxiCodeSettings'}
constructor TBarcodeMaxiCodeSettings.Create;
begin
  inherited Create;
  FValue := TBarcodeMaxiCodeOptions.Create;
end;

procedure TBarcodeMaxiCodeSettings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodeMaxiCodeSettings then
  begin
    FValue := TBarcodeMaxiCodeSettings(ASource).Value;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

function TBarcodeMaxiCodeSettings.ToOptions: TBarcodeOptions;
begin
  Result := FValue.ToOptions;
end;

function TBarcodeMaxiCodeSettings.GetMode: TBarcodeMaxiCodeMode;
begin
  Result := FValue.Mode;
end;

procedure TBarcodeMaxiCodeSettings.SetMode(const AValue: TBarcodeMaxiCodeMode);
begin
  if FValue.Mode <> AValue then
  begin
    FValue.Mode := AValue;
    Changed;
  end;
end;

function TBarcodeMaxiCodeSettings.GetEci: Integer;
begin
  Result := FValue.Eci;
end;

procedure TBarcodeMaxiCodeSettings.SetEci(const AValue: Integer);
begin
  if FValue.Eci <> AValue then
  begin
    FValue.Eci := AValue;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeTextSettings'}
constructor TBarcodeTextSettings.Create;
begin
  inherited Create;
  FFontSize := 0;   // 0 = zint 가 준 크기
end;

procedure TBarcodeTextSettings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodeTextSettings then
  begin
    var LSrc := TBarcodeTextSettings(ASource);
    FFontName := LSrc.FontName;
    FFontSize := LSrc.FontSize;
    FBold := LSrc.Bold;
    FItalic := LSrc.Italic;
    FPosition := LSrc.Position;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

procedure TBarcodeTextSettings.SetFontName(const AValue: string);
begin
  if FFontName <> AValue then
  begin
    FFontName := AValue;
    Changed;
  end;
end;

procedure TBarcodeTextSettings.SetFontSize(const AValue: Single);
begin
  if FFontSize <> AValue then
  begin
    FFontSize := AValue;
    Changed;
  end;
end;

procedure TBarcodeTextSettings.SetBold(const AValue: Boolean);
begin
  if FBold <> AValue then
  begin
    FBold := AValue;
    Changed;
  end;
end;

procedure TBarcodeTextSettings.SetItalic(const AValue: Boolean);
begin
  if FItalic <> AValue then
  begin
    FItalic := AValue;
    Changed;
  end;
end;

procedure TBarcodeTextSettings.SetPosition(const AValue: TBarcodeTextPosition);
begin
  if FPosition <> AValue then
  begin
    FPosition := AValue;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeCompositeOptions'}
class function TBarcodeCompositeOptions.Create: TBarcodeCompositeOptions;
begin
  Result := Default(TBarcodeCompositeOptions);
  Result.GS1Syntax := gsParenthesis;
end;

function TBarcodeCompositeOptions.ToOptions: TBarcodeOptions;
begin
  Result := TBarcodeOptions.Create;
  Result.Option1 := BARCODE_COMPOSITE_MODE[Mode];
  Result.Primary := Linear;

  { Composite 는 언제나 GS1 데이터다 — 사용자가 따로 켜지 않아도 된다. }
  BarcodeSetGS1(Result, GS1Syntax);
end;
{$ENDREGION}

{$REGION 'TBarcodeCompositeSettings'}
constructor TBarcodeCompositeSettings.Create;
begin
  inherited Create;
  FValue := TBarcodeCompositeOptions.Create;
end;

procedure TBarcodeCompositeSettings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodeCompositeSettings then
  begin
    FValue := TBarcodeCompositeSettings(ASource).Value;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

function TBarcodeCompositeSettings.ToOptions: TBarcodeOptions;
begin
  Result := FValue.ToOptions;
end;

function TBarcodeCompositeSettings.GetMode: TBarcodeCompositeMode;
begin
  Result := FValue.Mode;
end;

procedure TBarcodeCompositeSettings.SetMode(const AValue: TBarcodeCompositeMode);
begin
  if FValue.Mode <> AValue then
  begin
    FValue.Mode := AValue;
    Changed;
  end;
end;

function TBarcodeCompositeSettings.GetLinear: string;
begin
  Result := FValue.Linear;
end;

procedure TBarcodeCompositeSettings.SetLinear(const AValue: string);
begin
  if FValue.Linear <> AValue then
  begin
    FValue.Linear := AValue;
    Changed;
  end;
end;

function TBarcodeCompositeSettings.GetGS1Syntax: TBarcodeGS1Syntax;
begin
  Result := FValue.GS1Syntax;
end;

procedure TBarcodeCompositeSettings.SetGS1Syntax(const AValue: TBarcodeGS1Syntax);
begin
  if FValue.GS1Syntax <> AValue then
  begin
    FValue.GS1Syntax := AValue;
    Changed;
  end;
end;
{$ENDREGION}

function BarcodeIsComposite(ASymbology: TBarcodeSymbology): Boolean;
begin
  Result := ASymbology in [bcsGS1128Cc, bcsDBAROmnCc, bcsDBARLtdCc, bcsDBARExpCc,
    bcsUpcaCc, bcsUpceCc, bcsDBARStkCc, bcsDBAROmnstkCc, bcsDBARExpstkCc,
    bcsEan8Cc, bcsEan13Cc];
end;

function BarcodeIsQRFamily(ASymbology: TBarcodeSymbology): Boolean;
begin
  { 주의: UPNQR 은 규격이 오류정정·버전을 못박아 두어 옵션을 받지 않는다 — 여기에 넣으면
    사용자가 고른 값이 조용히 무시된다. }
  Result := ASymbology in [bcsQrcode, bcsMicroqr, bcsRmqr, bcsHIBCQR];
end;

function BarcodeIsPdf417Family(ASymbology: TBarcodeSymbology): Boolean;
begin
  Result := ASymbology in [bcsPdf417, bcsPdf417Comp, bcsMicropdf417,
    bcsHIBCPdf, bcsHIBCMicpdf];
end;

function BarcodeIsDataMatrixFamily(ASymbology: TBarcodeSymbology): Boolean;
begin
  Result := ASymbology in [bcsDatamatrix, bcsHIBCDm];
end;

function BarcodeIsAztecFamily(ASymbology: TBarcodeSymbology): Boolean;
begin
  { 주의: Aztec Rune 는 0~255 한 바이트만 담는 고정 심볼이라 옵션이 없다. }
  Result := ASymbology in [bcsAztec, bcsHIBCAztec];
end;

function BarcodeIsMaxiCodeFamily(ASymbology: TBarcodeSymbology): Boolean;
begin
  Result := ASymbology = bcsMaxicode;
end;

function BarcodeIsStacked(ASymbology: TBarcodeSymbology): Boolean;
begin
  Result := ASymbology in [
    { PDF417 계열 — 규격 행 높이 3X(MicroPDF417 은 2X), 상한 없음. }
    bcsPdf417, bcsPdf417Comp, bcsMicropdf417, bcsHIBCPdf, bcsHIBCMicpdf,
    { Code 128 을 여러 줄로 쌓은 것. }
    bcsCodablockf, bcsHIBCBlockf,
    { 자체 적층 규격. }
    bcsCode16K, bcsCode49,
    { GS1 DataBar 의 적층 판본. }
    bcsDBARStk, bcsDBAROmnstk, bcsDBARExpstk
  ];
end;

procedure BarcodeSetGS1(var AOptions: TBarcodeOptions;
  ASyntax: TBarcodeGS1Syntax);
begin
  { 주의: <b>낮은 세 비트만 갈아 끼운다.</b> <c>InputMode</c> 를 통째로 대입하면 위쪽
    <b>플래그까지 지워진다</b> — 이 함수는 옵션이 다 만들어진 뒤에 불리므로,
    앞서 세워 둔 것(PDF417 의 행당 높이 모드 같은)이 조용히 사라진다.
    증상은 "GS1 을 켜면 다른 설정 하나가 안 듣는다" 라 원인에서 멀다. }
  AOptions.InputMode := (AOptions.InputMode and not BARCODE_INPUT_MODE_MASK) or
    BARCODE_GS1_MODE;
  if ASyntax = gsParenthesis then
  begin
    AOptions.InputMode := AOptions.InputMode or BARCODE_GS1PARENS_MODE;
  end;
end;

end.
