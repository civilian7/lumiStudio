/// <summary>
///   Thin unit that reopens, under unscoped names, the font, pen and brush types of the RTL's
///   <c>System.UITypes</c> and <c>Vcl.Graphics</c>. Colors are handled by <c>Vcl.Color</c>.
/// </summary>
/// <remarks>
///   <para>Warning: why it is needed. <c>System.UITypes</c> declares <c>TFontStyle</c> in a
///   <c>{$SCOPEDENUMS ON}</c> section, so with only that unit in <c>uses</c>, <c>fsBold</c> cannot be used and
///   <c>TFontStyle.fsBold</c> must be written. Because <c>Vcl.Graphics</c> reopened unscoped aliases, units
///   unrelated to graphic objects were pulling in <c>Vcl.Graphics</c> for a single font style.</para>
///
///   <para>Warning: <c>TPenStyle</c>, <c>TBrushStyle</c> and <c>TPenMode</c> are not in the RTL —
///   <c>Vcl.Graphics</c> is the original. So this unit pulls it in, but frees the consumers. The dependency has not
///   disappeared; it is gathered in one place. To really remove those three one must move to
///   <c>TStrokeStyle</c> of <c>Vcl.Canvas</c>, which is a separate matter.</para>
///
///   <para>Only aliases are put here. Values and behavior are the originals, and no new type is made, so
///   <c>.dfm</c> streaming and the Object Inspector keep working.</para>
/// </remarks>
unit Vcl.UITypes;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  Vcl.Graphics;
{$ENDREGION}

type
  { ---- Fonts (original: System.UITypes) ---- }
  TFontStyle   = System.UITypes.TFontStyle;
  TFontStyles  = System.UITypes.TFontStyles;
  TFontName    = System.UITypes.TFontName;
  TFontCharset = System.UITypes.TFontCharset;
  TFontPitch   = System.UITypes.TFontPitch;
  TFontQuality = System.UITypes.TFontQuality;

  { ---- Pen and brush (original: Vcl.Graphics — not in the RTL) ---- }
  TPenStyle    = Vcl.Graphics.TPenStyle;
  TPenMode     = Vcl.Graphics.TPenMode;
  TBrushStyle  = Vcl.Graphics.TBrushStyle;

const
  // Font style
  fsBold      = System.UITypes.TFontStyle.fsBold;
  fsItalic    = System.UITypes.TFontStyle.fsItalic;
  fsUnderline = System.UITypes.TFontStyle.fsUnderline;
  fsStrikeOut = System.UITypes.TFontStyle.fsStrikeOut;

  // Font pitch
  fpDefault  = System.UITypes.TFontPitch.fpDefault;
  fpVariable = System.UITypes.TFontPitch.fpVariable;
  fpFixed    = System.UITypes.TFontPitch.fpFixed;

  // Font quality
  fqDefault           = System.UITypes.TFontQuality.fqDefault;
  fqDraft             = System.UITypes.TFontQuality.fqDraft;
  fqProof             = System.UITypes.TFontQuality.fqProof;
  fqNonAntialiased    = System.UITypes.TFontQuality.fqNonAntialiased;
  fqAntialiased       = System.UITypes.TFontQuality.fqAntialiased;
  fqClearType         = System.UITypes.TFontQuality.fqClearType;
  fqClearTypeNatural  = System.UITypes.TFontQuality.fqClearTypeNatural;

  // Pen style
  psSolid       = Vcl.Graphics.psSolid;
  psDash        = Vcl.Graphics.psDash;
  psDot         = Vcl.Graphics.psDot;
  psDashDot     = Vcl.Graphics.psDashDot;
  psDashDotDot  = Vcl.Graphics.psDashDotDot;
  psClear       = Vcl.Graphics.psClear;
  psInsideFrame = Vcl.Graphics.psInsideFrame;
  psUserStyle   = Vcl.Graphics.psUserStyle;
  psAlternate   = Vcl.Graphics.psAlternate;

  // Pen mode
  pmBlack       = Vcl.Graphics.pmBlack;
  pmWhite       = Vcl.Graphics.pmWhite;
  pmNop         = Vcl.Graphics.pmNop;
  pmNot         = Vcl.Graphics.pmNot;
  pmCopy        = Vcl.Graphics.pmCopy;
  pmNotCopy     = Vcl.Graphics.pmNotCopy;
  pmMergePenNot = Vcl.Graphics.pmMergePenNot;
  pmMaskPenNot  = Vcl.Graphics.pmMaskPenNot;
  pmMergeNotPen = Vcl.Graphics.pmMergeNotPen;
  pmMaskNotPen  = Vcl.Graphics.pmMaskNotPen;
  pmMerge       = Vcl.Graphics.pmMerge;
  pmNotMerge    = Vcl.Graphics.pmNotMerge;
  pmMask        = Vcl.Graphics.pmMask;
  pmNotMask     = Vcl.Graphics.pmNotMask;
  pmXor         = Vcl.Graphics.pmXor;
  pmNotXor      = Vcl.Graphics.pmNotXor;

  // Brush style
  bsSolid      = Vcl.Graphics.bsSolid;
  bsClear      = Vcl.Graphics.bsClear;
  bsHorizontal = Vcl.Graphics.bsHorizontal;
  bsVertical   = Vcl.Graphics.bsVertical;
  bsFDiagonal  = Vcl.Graphics.bsFDiagonal;
  bsBDiagonal  = Vcl.Graphics.bsBDiagonal;
  bsCross      = Vcl.Graphics.bsCross;
  bsDiagCross  = Vcl.Graphics.bsDiagCross;

implementation

end.
