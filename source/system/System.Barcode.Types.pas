/// <summary>
///   Common barcode types: symbology, geometry, options. Does not know the VCL (engine layer).
/// </summary>
/// <remarks>
///   The unit of geometry coordinates is modules (1 module = 1.0). The native shim normalizes libzint's vector
///   output that way: then the renderer knows as an integer "how many modules wide is this bar" and can snap to
///   integer pixels (the premise of print readability).
/// </remarks>
unit System.Barcode.Types;

interface

{$REGION 'uses'}
uses
  System.Types;
{$ENDREGION}

type
  /// <summary>Barcode symbology.</summary>
  /// <remarks>
  ///   Warning: ordinals are append-only. The enum ordinal of a published property is stored in the <c>.dfm</c>,
  ///   so inserting in the middle or sorting silently changes the barcode kind of existing forms.
  ///   A new symbology must be added at the end, even if that disagrees with the zint id order.
  ///   <para>zint constants are not exposed for the same reason: even if numbers change in a zint upgrade, our ordinals
  ///   must stay fixed. The single <see cref="BARCODE_ZINT_ID"/> table handles the mapping.</para>
  /// </remarks>
  TBarcodeSymbology = (
    bcsCode11,                   // Code 11
    bcsC25Standard,              // 2 of 5 Standard (Matrix)
    bcsC25Inter,                 // 2 of 5 Interleaved
    bcsC25Iata,                  // 2 of 5 IATA
    bcsC25Logic,                 // 2 of 5 Data Logic
    bcsC25Ind,                   // 2 of 5 Industrial
    bcsCode39,                   // Code 39
    bcsExcode39,                 // Extended Code 39
    bcsEan8,                     // EAN-8 (European Article Number) GTIN-8
    bcsEAN2Addon,                // EAN/UPC 2-digit add-on (standalone)
    bcsEAN5Addon,                // EAN/UPC 5-digit add-on (standalone)
    bcsEan13,                    // EAN-13 (European Article Number) GTIN-13
    bcsGS1128,                   // GS1-128
    bcsCodabar,                  // Codabar
    bcsCode128,                  // Code 128
    bcsDpleit,                   // Deutsche Post Leitcode
    bcsDpident,                  // Deutsche Post Identcode
    bcsCode16K,                  // Code 16k
    bcsCode49,                   // Code 49
    bcsCode93,                   // Code 93
    bcsFlat,                     // Flattermarken
    bcsDBAROmn,                  // GS1 DataBar Omnidirectional
    bcsDBARLtd,                  // GS1 DataBar Limited
    bcsDBARExp,                  // GS1 DataBar Expanded
    bcsTelepen,                  // Telepen Alpha
    bcsUpca,                     // UPC-A
    bcsUpcaChk,                  // UPC-A including check digit
    bcsUpce,                     // UPC-E
    bcsUpceChk,                  // UPC-E including check digit
    bcsPostnet,                  // USPS (U.S. Postal Service) POSTNET
    bcsMSIPlessey,               // MSI Plessey
    bcsFim,                      // Facing Identification Mark
    bcsLogmars,                  // LOGMARS
    bcsPharma,                   // Pharmacode One-Track
    bcsPZN,                      // Pharmazentralnummer
    bcsPharmaTwo,                // Pharmacode Two-Track
    bcsCEPNET,                   // Brazilian CEPNet Postal Code
    bcsPdf417,                   // PDF417
    bcsPdf417Comp,               // Compact PDF417 (Truncated PDF417)
    bcsMaxicode,                 // MaxiCode
    bcsQrcode,                   // QR Code
    bcsCode128Ab,                // Code 128 (Suppress Code Set C)
    bcsAUSPOST,                  // Australia Post Standard Customer
    bcsAusreply,                 // Australia Post Reply Paid
    bcsAusroute,                 // Australia Post Routing
    bcsAusredirect,              // Australia Post Redirection
    bcsIsbnx,                    // ISBN
    bcsRM4SCC,                   // Royal Mail 4-State Customer Code
    bcsDatamatrix,               // Data Matrix (ECC200)
    bcsEan14,                    // EAN-14
    bcsVIN,                      // Vehicle Identification Number
    bcsCodablockf,               // Codablock-F
    bcsNVE18,                    // NVE-18 (SSCC-18)
    bcsJapanpost,                // Japanese Postal Code
    bcsKoreapost,                // Korea Post
    bcsDBARStk,                  // GS1 DataBar Stacked
    bcsDBAROmnstk,               // GS1 DataBar Stacked Omnidirectional
    bcsDBARExpstk,               // GS1 DataBar Expanded Stacked
    bcsPlanet,                   // USPS PLANET
    bcsMicropdf417,              // MicroPDF417
    bcsUSPSImail,                // USPS Intelligent Mail (OneCode)
    bcsPlessey,                  // UK Plessey
    bcsTelepenNum,               // Telepen Numeric
    bcsITF14,                    // ITF-14
    bcsKIX,                      // Dutch Post KIX Code
    bcsAztec,                    // Aztec Code
    bcsDaft,                     // DAFT Code
    bcsDPD,                      // DPD Code
    bcsMicroqr,                  // Micro QR Code
    bcsHIBC128,                  // HIBC (Health Industry Barcode) Code 128
    bcsHIBC39,                   // HIBC Code 39
    bcsHIBCDm,                   // HIBC Data Matrix
    bcsHIBCQR,                   // HIBC QR Code
    bcsHIBCPdf,                  // HIBC PDF417
    bcsHIBCMicpdf,               // HIBC MicroPDF417
    bcsHIBCBlockf,               // HIBC Codablock-F
    bcsHIBCAztec,                // HIBC Aztec Code
    bcsDotcode,                  // DotCode
    bcsHanxin,                   // Han Xin (Chinese Sensible) Code
    bcsMAILMARK2D,               // Royal Mail 2D Mailmark (CMDM) (Data Matrix)
    bcsUPUS10,                   // Universal Postal Union S10 {lint:keep}
    bcsMAILMARK4S,               // Royal Mail 4-State Mailmark
    bcsAzrune,                   // Aztec Runes
    bcsCode32,                   // Code 32
    bcsGS1128Cc,                 // GS1-128 Composite
    bcsDBAROmnCc,                // GS1 DataBar Omnidirectional Composite
    bcsDBARLtdCc,                // GS1 DataBar Limited Composite
    bcsDBARExpCc,                // GS1 DataBar Expanded Composite
    bcsUpcaCc,                   // UPC-A Composite
    bcsUpceCc,                   // UPC-E Composite
    bcsDBARStkCc,                // GS1 DataBar Stacked Composite
    bcsDBAROmnstkCc,             // GS1 DataBar Stacked Omnidirectional Composite
    bcsDBARExpstkCc,             // GS1 DataBar Expanded Stacked Composite
    bcsChannel,                  // Channel Code
    bcsCodeone,                  // Code One
    bcsGridmatrix,               // Grid Matrix
    bcsUpnqr,                    // UPNQR (Univerzalnega Plačilnega Naloga QR)
    bcsUltra,                    // Ultracode
    bcsRmqr,                     // Rectangular Micro QR Code (rMQR)
    bcsBC412,                    // IBM BC412 (SEMI T1-95)
    bcsDxfilmedge,               // DX Film Edge Barcode on 35mm and APS films
    bcsEan8Cc,                   // EAN-8 Composite
    bcsEan13Cc                  // EAN-13 Composite
  );

const
  { zint output_options bits: pairs with vendor/backend/zint.h.
    Warning: why the values are here: if callers use magic numbers, one cannot know what to fix when upgrading zint.
    Values that change must be in only one place. }
  BC_OUT_BIND            = $00002;   // Upper and lower boundary bars (including between stacked rows)
  BC_OUT_BOX             = $00004;   // Box around the symbol
  BC_OUT_QUIET_ZONES     = $00800;   // Adds the specification quiet zone (in addition to the given margin)
  BC_OUT_NO_QUIET_ZONES  = $01000;   // Removes even the default quiet zone

  BARCODE_ZINT_ID: array[TBarcodeSymbology] of Integer = (
    1,                           // BARCODE_CODE11
    2,                           // BARCODE_C25STANDARD
    3,                           // BARCODE_C25INTER
    4,                           // BARCODE_C25IATA
    6,                           // BARCODE_C25LOGIC
    7,                           // BARCODE_C25IND
    8,                           // BARCODE_CODE39
    9,                           // BARCODE_EXCODE39
    10,                          // BARCODE_EAN8
    11,                          // BARCODE_EAN_2ADDON
    12,                          // BARCODE_EAN_5ADDON
    15,                          // BARCODE_EAN13
    16,                          // BARCODE_GS1_128
    18,                          // BARCODE_CODABAR
    20,                          // BARCODE_CODE128
    21,                          // BARCODE_DPLEIT
    22,                          // BARCODE_DPIDENT
    23,                          // BARCODE_CODE16K
    24,                          // BARCODE_CODE49
    25,                          // BARCODE_CODE93
    28,                          // BARCODE_FLAT
    29,                          // BARCODE_DBAR_OMN
    30,                          // BARCODE_DBAR_LTD
    31,                          // BARCODE_DBAR_EXP
    32,                          // BARCODE_TELEPEN
    34,                          // BARCODE_UPCA
    35,                          // BARCODE_UPCA_CHK
    37,                          // BARCODE_UPCE
    38,                          // BARCODE_UPCE_CHK
    40,                          // BARCODE_POSTNET
    47,                          // BARCODE_MSI_PLESSEY
    49,                          // BARCODE_FIM
    50,                          // BARCODE_LOGMARS
    51,                          // BARCODE_PHARMA
    52,                          // BARCODE_PZN
    53,                          // BARCODE_PHARMA_TWO
    54,                          // BARCODE_CEPNET
    55,                          // BARCODE_PDF417
    56,                          // BARCODE_PDF417COMP
    57,                          // BARCODE_MAXICODE
    58,                          // BARCODE_QRCODE
    60,                          // BARCODE_CODE128AB
    63,                          // BARCODE_AUSPOST
    66,                          // BARCODE_AUSREPLY
    67,                          // BARCODE_AUSROUTE
    68,                          // BARCODE_AUSREDIRECT
    69,                          // BARCODE_ISBNX
    70,                          // BARCODE_RM4SCC
    71,                          // BARCODE_DATAMATRIX
    72,                          // BARCODE_EAN14
    73,                          // BARCODE_VIN
    74,                          // BARCODE_CODABLOCKF
    75,                          // BARCODE_NVE18
    76,                          // BARCODE_JAPANPOST
    77,                          // BARCODE_KOREAPOST
    79,                          // BARCODE_DBAR_STK
    80,                          // BARCODE_DBAR_OMNSTK
    81,                          // BARCODE_DBAR_EXPSTK
    82,                          // BARCODE_PLANET
    84,                          // BARCODE_MICROPDF417
    85,                          // BARCODE_USPS_IMAIL
    86,                          // BARCODE_PLESSEY
    87,                          // BARCODE_TELEPEN_NUM
    89,                          // BARCODE_ITF14
    90,                          // BARCODE_KIX
    92,                          // BARCODE_AZTEC
    93,                          // BARCODE_DAFT
    96,                          // BARCODE_DPD
    97,                          // BARCODE_MICROQR
    98,                          // BARCODE_HIBC_128
    99,                          // BARCODE_HIBC_39
    102,                         // BARCODE_HIBC_DM
    104,                         // BARCODE_HIBC_QR
    106,                         // BARCODE_HIBC_PDF
    108,                         // BARCODE_HIBC_MICPDF
    110,                         // BARCODE_HIBC_BLOCKF
    112,                         // BARCODE_HIBC_AZTEC
    115,                         // BARCODE_DOTCODE
    116,                         // BARCODE_HANXIN
    119,                         // BARCODE_MAILMARK_2D
    120,                         // BARCODE_UPU_S10
    121,                         // BARCODE_MAILMARK_4S
    128,                         // BARCODE_AZRUNE
    129,                         // BARCODE_CODE32
    131,                         // BARCODE_GS1_128_CC
    132,                         // BARCODE_DBAR_OMN_CC
    133,                         // BARCODE_DBAR_LTD_CC
    134,                         // BARCODE_DBAR_EXP_CC
    135,                         // BARCODE_UPCA_CC
    136,                         // BARCODE_UPCE_CC
    137,                         // BARCODE_DBAR_STK_CC
    138,                         // BARCODE_DBAR_OMNSTK_CC
    139,                         // BARCODE_DBAR_EXPSTK_CC
    140,                         // BARCODE_CHANNEL
    141,                         // BARCODE_CODEONE
    142,                         // BARCODE_GRIDMATRIX
    143,                         // BARCODE_UPNQR
    144,                         // BARCODE_ULTRA
    145,                         // BARCODE_RMQR
    146,                         // BARCODE_BC412
    147,                         // BARCODE_DXFILMEDGE
    148,                         // BARCODE_EAN8_CC
    149   // BARCODE_EAN13_CC
  );

  BARCODE_NAME: array[TBarcodeSymbology] of string = (
    'Code 11',
    '2 of 5 Standard (Matrix)',
    '2 of 5 Interleaved',
    '2 of 5 IATA',
    '2 of 5 Data Logic',
    '2 of 5 Industrial',
    'Code 39',
    'Extended Code 39',
    'EAN-8 (European Article Number) GTIN-8',
    'EAN/UPC 2-digit add-on (standalone)',
    'EAN/UPC 5-digit add-on (standalone)',
    'EAN-13 (European Article Number) GTIN-13',
    'GS1-128',
    'Codabar',
    'Code 128',
    'Deutsche Post Leitcode',
    'Deutsche Post Identcode',
    'Code 16k',
    'Code 49',
    'Code 93',
    'Flattermarken',
    'GS1 DataBar Omnidirectional',
    'GS1 DataBar Limited',
    'GS1 DataBar Expanded',
    'Telepen Alpha',
    'UPC-A',
    'UPC-A including check digit',
    'UPC-E',
    'UPC-E including check digit',
    'USPS (U.S. Postal Service) POSTNET',
    'MSI Plessey',
    'Facing Identification Mark',
    'LOGMARS',
    'Pharmacode One-Track',
    'Pharmazentralnummer',
    'Pharmacode Two-Track',
    'Brazilian CEPNet Postal Code',
    'PDF417',
    'Compact PDF417 (Truncated PDF417)',
    'MaxiCode',
    'QR Code',
    'Code 128 (Suppress Code Set C)',
    'Australia Post Standard Customer',
    'Australia Post Reply Paid',
    'Australia Post Routing',
    'Australia Post Redirection',
    'ISBN',
    'Royal Mail 4-State Customer Code',
    'Data Matrix (ECC200)',
    'EAN-14',
    'Vehicle Identification Number',
    'Codablock-F',
    'NVE-18 (SSCC-18)',
    'Japanese Postal Code',
    'Korea Post',
    'GS1 DataBar Stacked',
    'GS1 DataBar Stacked Omnidirectional',
    'GS1 DataBar Expanded Stacked',
    'USPS PLANET',
    'MicroPDF417',
    'USPS Intelligent Mail (OneCode)',
    'UK Plessey',
    'Telepen Numeric',
    'ITF-14',
    'Dutch Post KIX Code',
    'Aztec Code',
    'DAFT Code',
    'DPD Code',
    'Micro QR Code',
    'HIBC (Health Industry Barcode) Code 128',
    'HIBC Code 39',
    'HIBC Data Matrix',
    'HIBC QR Code',
    'HIBC PDF417',
    'HIBC MicroPDF417',
    'HIBC Codablock-F',
    'HIBC Aztec Code',
    'DotCode',
    'Han Xin (Chinese Sensible) Code',
    'Royal Mail 2D Mailmark (CMDM) (Data Matrix)',
    'Universal Postal Union S10',
    'Royal Mail 4-State Mailmark',
    'Aztec Runes',
    'Code 32',
    'GS1-128 Composite',
    'GS1 DataBar Omnidirectional Composite',
    'GS1 DataBar Limited Composite',
    'GS1 DataBar Expanded Composite',
    'UPC-A Composite',
    'UPC-E Composite',
    'GS1 DataBar Stacked Composite',
    'GS1 DataBar Stacked Omnidirectional Composite',
    'GS1 DataBar Expanded Stacked Composite',
    'Channel Code',
    'Code One',
    'Grid Matrix',
    'UPNQR (Univerzalnega Plačilnega Naloga QR)',
    'Ultracode',
    'Rectangular Micro QR Code (rMQR)',
    'IBM BC412 (SEMI T1-95)',
    'DX Film Edge Barcode on 35mm and APS films',
    'EAN-8 Composite',
    'EAN-13 Composite'
  );
type
  /// <summary>Rectangle (bar/module). Coordinates and sizes are in modules.</summary>
  TBarcodeRect = record
    X: Single;
    Y: Single;
    W: Single;
    H: Single;
  end;

  /// <summary>Hexagonal module: MaxiCode only.</summary>
  TBarcodeHexagon = record
    CX: Single;
    CY: Single;
    Diameter: Single;   // Short (minimum) diameter
    Rotation: Integer;  // 0/90/180/270
  end;

  /// <summary>Circle: MaxiCode central bullseye etc.</summary>
  TBarcodeCircle = record
    CX: Single;
    CY: Single;
    Diameter: Single;
    Width: Single;      // Perimeter thickness. 0 means filled
  end;

  /// <summary>One piece of human readable text (HRT).</summary>
  TBarcodeText = record
    X: Single;          // Relative to Align
    Y: Single;          // Relative to the baseline
    FontSize: Single;   // In modules: the renderer only has to multiply by the scale
    Align: Integer;     // 0=center 1=left 2=right
    Rotation: Integer;
    Text: string;
  end;

  /// <summary>Encoded result geometry. A value record, so it can be cached and moved between threads freely.</summary>
  /// <remarks>
  ///   Does not raise even on failure: look at <see cref="ErrorCode"/>. Because the form must not die when wrong data is
  ///   entered in the designer.
  /// </remarks>
  TBarcodeGeometry = record
    /// <summary>Total size (in modules).</summary>
    Width: Single;
    Height: Single;
    /// <summary>2D module grid. 1D has Rows=1.</summary>
    Rows: Integer;
    Columns: Integer;

    Rects: TArray<TBarcodeRect>;
    Hexagons: TArray<TBarcodeHexagon>;
    Circles: TArray<TBarcodeCircle>;
    Texts: TArray<TBarcodeText>;

    /// <summary>0=success. 1 to 4=warning (the result is valid). 5 or more=failure (no geometry).</summary>
    ErrorCode: Integer;
    /// <summary>Reason reported by zint. Empty string on success.</summary>
    ErrorText: string;

    /// <summary>True unless failed (ErrorCode >= 5): meaning it can be drawn.</summary>
    function IsValid: Boolean;
    /// <summary>Whether there is at least one element to draw.</summary>
    function IsEmpty: Boolean;
  end;


  /// <summary>Symbology capabilities: values reported by zint (we do not keep them as a list).</summary>
  /// <remarks>
  ///   If callers keep judgments such as "is this symbology a matrix" or "does it take GS1 data" in hard-coded lists,
  ///   they go out of step at every zint upgrade. Ask the one that knows.
  /// </remarks>
  TBarcodeCap = (
    bccHrt,              // Outputs human readable text
    bccStackable,        // Stacked
    bccEanUpc,           // EAN/UPC family
    bccComposite,        // Composite data possible
    bccEci,              // ECI supported
    bccGs1,              // GS1 data supported
    bccDotty,            // Dot output possible
    bccQuietZones,       // Has a default quiet zone
    bccFixedRatio,       // Fixed aspect ratio (matrix hint)
    bccReaderInit,       // Reader Initialisation
    bccFullMultibyte,
    bccMask,
    bccStructApp,        // Structured Append
    bccCompliantHeight,
    bccBindable
  );
  /// <summary>A set of TBarcodeCap values.</summary>
  TBarcodeCaps = set of TBarcodeCap;

  /// <summary>Encoding options. The default value (Default) uses zint defaults.</summary>
  TBarcodeOptions = record
    /// <summary>Symbol height (modules). 0 means zint default.</summary>
    Height: Integer;
    /// <summary>Left and right margin (modules). -1 means zint default (per-symbology quiet zone).</summary>
    WhitespaceWidth: Integer;
    /// <summary>Top and bottom margin (modules). -1 means zint default.</summary>
    WhitespaceHeight: Integer;
    /// <summary>Border thickness (modules).</summary>
    BorderWidth: Integer;
    /// <summary>zint output_options bits.</summary>
    OutputOptions: Integer;
    /// <summary>zint input_mode.</summary>
    InputMode: Integer;
    /// <summary>Extended Channel Interpretation. 0=none.</summary>
    Eci: Integer;
    /// <summary>Per-symbology special options (error correction level etc.). 0 means zint default.</summary>
    Option1: Integer;
    Option2: Integer;
    Option3: Integer;
    /// <summary>Whether to show HRT.</summary>
    ShowText: Boolean;

    /// <summary>
    ///   Primary message. An empty string means not specified.
    /// </summary>
    /// <remarks>
    ///   <para>Used in two places:</para>
    ///   <para>(1) GS1 Composite (<c>bcs*Cc</c>): the data of the linear component goes here, and
    ///   <c>Encode</c>'s <c>AData</c> becomes the 2D component. The order is easy to reverse, but leaving it empty
    ///   fails with <c>No primary (linear component)</c>, so it does not go wrong silently.</para>
    ///   <para>(2) MaxiCode modes 2 and 3: the structured carrier message concatenating postal code, country code
    ///   and service code.</para>
    ///   <para>Warning: up to 127 bytes (UTF-8). Exceeding it fails encoding rather than truncating:
    ///   succeeding when truncated would produce a completely different code.</para>
    /// </remarks>
    Primary: string;

    /// <summary>Options using zint defaults as they are.</summary>
    class function Create: TBarcodeOptions; static;
  end;

/// <summary>Human readable name of a symbology.</summary>
/// <param name="ASymbology">Target symbology.</param>
/// <returns>Display name (English, taken from the zint source comments).</returns>
function BarcodeName(ASymbology: TBarcodeSymbology): string;

/// <summary>Converts zint capability bits to a Delphi set.</summary>
/// <param name="ABits">ZINT_CAP_* bits returned by the native side.</param>
/// <returns>The corresponding capability set.</returns>
function BarcodeCapsFromBits(ABits: Cardinal): TBarcodeCaps;

implementation

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

{$REGION 'TBarcodeGeometry'}
function TBarcodeGeometry.IsValid: Boolean;
begin
  Result := ErrorCode < 5;
end;

function TBarcodeGeometry.IsEmpty: Boolean;
begin
  Result := (Length(Rects) = 0) and (Length(Hexagons) = 0) and (Length(Circles) = 0);
end;
{$ENDREGION}

{$REGION 'TBarcodeOptions'}
class function TBarcodeOptions.Create: TBarcodeOptions;
begin
  Result := Default(TBarcodeOptions);
  { 주의: -1 이 "zint 기본을 쓰라"는 뜻이다. 0 은 "여백 없음"이라는 <b>유효한 값</b>이므로
    제로필을 그대로 쓰면 quiet zone 이 사라져 리더가 못 읽는다. }
  Result.WhitespaceWidth := -1;
  Result.WhitespaceHeight := -1;
  Result.ShowText := True;
end;
{$ENDREGION}

function BarcodeName(ASymbology: TBarcodeSymbology): string;
begin
  Result := BARCODE_NAME[ASymbology];
end;

function BarcodeCapsFromBits(ABits: Cardinal): TBarcodeCaps;
const
  { ZINT_CAP_* — vendor/backend/zint.h 와 짝이다. 값이 바뀌면 여기도 바꿔야 한다. }
  CBits: array[TBarcodeCap] of Cardinal = (
    $0001, $0002, $0004, $0008, $0010, $0020, $0040, $0080,
    $0100, $0200, $0400, $0800, $1000, $2000, $4000);
begin
  Result := [];
  for var LCap := Low(TBarcodeCap) to High(TBarcodeCap) do
  begin
    if (ABits and CBits[LCap]) <> 0 then
    begin
      Include(Result, LCap);
    end;
  end;
end;

end.
