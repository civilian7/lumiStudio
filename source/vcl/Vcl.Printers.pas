unit Vcl.Printers;

{ merged (tools\vclport\merge_units.py): Vcl.Printers, SCPrint, SCPrintD2D }
{ Delphi's Vcl.Printers for MoonCompiler (FPC): the printers Windows knows
  and a GDI print job on one of them. Printer is the process' TPrinter;
  BeginDoc / NewPage / EndDoc make the job, Canvas draws on the current page
  (device pixels of the printer), Abort drops the job.

  The printer's settings are its DEVMODE (GetPrinter / SetPrinter hand it
  over as a global memory handle, as Delphi does); Orientation and Copies
  change it. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.WinSpool,
  SysUtils,
  Classes,
  System.UITypes,
  Vcl.Graphics,
  System.Types,
  { TColor: watermark color }
  Vcl.Canvas,
  Winapi.ActiveX,
  Winapi.D2D1,
  Winapi.Wincodec,
  Vcl.Direct2D;
{$ENDREGION}

{ ---- Vcl.Printers ---- }


type
  TPrinterOrientation = System.UITypes.TPrinterOrientation;
const
  poPortrait = System.UITypes.poPortrait;
  poLandscape = System.UITypes.poLandscape;
  pcCopies = System.UITypes.pcCopies;
  pcOrientation = System.UITypes.pcOrientation;
  pcCollation = System.UITypes.pcCollation;
type
  TPrinterCapability = System.UITypes.TPrinterCapability;
  TPrinterCapabilities = System.UITypes.TPrinterCapabilities;
  EPrinter = class(Exception);

  TPrinter = class
  private
    FPrinters: TStringList;
    FFonts: TStringList;
    FPrinterIndex: Integer;
    FDevMode: HGLOBAL;
    FHandle: HDC;
    FCanvas: TCanvas;
    FPrinting: Boolean;
    FAborted: Boolean;
    FPageNumber: Integer;
    FTitle: string;
    FFileName: string;
    function GetPrinters: TStrings;
    function GetFonts: TStrings;
    function GetPrinterIndex: Integer;
    procedure SetPrinterIndex(AValue: Integer);
    function GetDeviceName: string;
    procedure LoadDevMode;
    function LockDevMode: PDeviceModeW;
    procedure UnlockDevMode;
    function GetHandle: HDC;
    procedure FreeHandle;
    function GetCanvas: TCanvas;
    function GetPageWidth: Integer;
    function GetPageHeight: Integer;
    function GetOrientation: TPrinterOrientation;
    procedure SetOrientation(AValue: TPrinterOrientation);
    function GetCopies: Integer;
    procedure SetCopies(AValue: Integer);
    function GetCapabilities: TPrinterCapabilities;
  public
    constructor Create;
    destructor Destroy; override;
    procedure BeginDoc;
    procedure EndDoc;
    procedure NewPage;
    procedure Abort;
    procedure Refresh;
    { the selected printer: device name, driver, port and its DEVMODE (a
      global memory handle the printer keeps owning) }
    procedure GetPrinter(ADevice, ADriver, APort: PChar; var ADeviceMode: THandle);
    { select by device name; ADeviceMode (may be 0) becomes the printer's
      settings - the printer takes it over }
    procedure SetPrinter(ADevice, ADriver, APort: PChar; ADeviceMode: THandle);
    { the driver's settings dialog for the selected printer }
    function PropertiesDlg(AOwner: HWND = 0): Boolean;
    property Aborted: Boolean read FAborted;
    property Canvas: TCanvas read GetCanvas;
    property Capabilities: TPrinterCapabilities read GetCapabilities;
    property Copies: Integer read GetCopies write SetCopies;
    { the names of the fonts the selected printer can print with (TrueType ones included), read when first asked
      for; another printer has its own list }
    property Fonts: TStrings read GetFonts;
    { print to this file instead of the device ('' the device) }
    property FileName: string read FFileName write FFileName;
    property Handle: HDC read GetHandle;
    property Orientation: TPrinterOrientation read GetOrientation write SetOrientation;
    property PageHeight: Integer read GetPageHeight;
    property PageWidth: Integer read GetPageWidth;
    property PageNumber: Integer read FPageNumber;
    property PrinterIndex: Integer read GetPrinterIndex write SetPrinterIndex;
    property Printing: Boolean read FPrinting;
    property Printers: TStrings read GetPrinters;
    property Title: string read FTitle write FTitle;
  end;

function Printer: TPrinter;
function SetPrinter(ANewPrinter: TPrinter): TPrinter;


{ ---- SCPrint ---- }


const
  /// <summary>The fixed text stamped on the page when print permission was not obtained.</summary>
  /// <remarks>
  ///   Warning: it does not go through the translation dictionary (<c>SLang</c>). There is a trap where an empty
  ///   value in <c>.lang</c> makes the message vanish, so one line in a translation file could erase the stamp,
  ///   and then it is not 'fixed'. To change the wording, edit this constant.
  /// </remarks>
  PRINT_UNAUTHORIZED_MARK = '미인증 출력';

  /// <summary>Width of A4 paper (mm).</summary>
  /// <remarks>
  ///   Warning: this is the default paper, not an 'assumption' but a <u>named default</u>.
  ///   Hard-coding pixel constants (2480x3508) in the implementation would leave outsiders unable to tell that
  ///   the number is A4 or why it has that value. When a document knows its own paper
  ///   (<see cref="IPrintPaper"/>), that wins.
  /// </remarks>
  PAPER_A4_WIDTH_MM = 210.0;
  /// <summary>Height of A4 paper (mm).</summary>
  PAPER_A4_HEIGHT_MM = 297.0;

type
  /// <summary>Result of the print permission decision.</summary>
  TPrintGrant = record
    /// <summary>Whether printing is allowed.</summary>
    Granted: Boolean;
    /// <summary>Reason for denial (for logs). Meaningless when allowed.</summary>
    Reason: string;

    /// <summary>Allowed.</summary>
    /// <returns>A result with <c>Granted = True</c>.</returns>
    class function Allow: TPrintGrant; static;
    /// <summary>Denied.</summary>
    /// <param name="AReason">Reason for denial; it goes to the log.</param>
    /// <returns>A result with <c>Granted = False</c>.</returns>
    class function Deny(const AReason: string): TPrintGrant; static;
  end;

  /// <summary>Where print permission is obtained right before output.</summary>
  /// <remarks>
  ///   Warning: permission checking is opt-in. It is checked only when the app registers an implementation or
  ///   turns on <see cref="TPrintJob.RequireAuthorization"/>; paper from an app that specifies nothing gets no
  ///   stamp. Treating no registration as denial would stamp "Unauthorized output" on every printout of apps
  ///   unrelated to a permission server (editors and the like).
  ///   Warning: once checking is on, denial is the default (fail-closed). Output that did not obtain permission is
  ///   stamped with the fixed text (<see cref="PRINT_UNAUTHORIZED_MARK"/>), but printing itself is not blocked.
  ///   Blocking would mean nothing can be done in an emergency, whereas marking leaves a later record of how that
  ///   paper came out.
  ///   Warning: this unit does not know the license or permission server settings. The app registers an
  ///   implementation only when those conditions are met, otherwise it does not. A flag like <c>LicenseValid</c>
  ///   on the component would be bypassed just by turning the flag on.
  ///   Warning: make it cheap or cache it yourself. The job runner asks only once per process
  ///   (<see cref="TPrintJob.ResetAuthorization"/> asks again), but an implementation that calls a remote server
  ///   must handle failure and delay itself; raising an exception here is treated as denial.
  /// </remarks>
  IPrintAuthority = interface
    ['{3F5A9C21-7E64-4B08-A1D3-6C90E2B75418}']
    /// <summary>Decides whether this output is allowed.</summary>
    /// <param name="ATitle">Document title, for the audit record.</param>
    /// <returns>Whether allowed, and the reason if denied.</returns>
    function AcquirePrintGrant(const ATitle: string): TPrintGrant;
  end;

  /// <summary>A stamp text printed diagonally across the page (such as 'Draft', 'Confidential', 'Copy').</summary>
  /// <remarks>
  ///   Warning: this is the only drawing code. The print pipeline (<see cref="TPrintJob.RenderPageToDC"/>) calls
  ///   it automatically after drawing the page, and an export that renders by its own path only has to call
  ///   <see cref="Draw"/> as well. Keeping it only inside the pipeline creates the asymmetry of being stamped on
  ///   printing but not on export; a defect of that same shape actually existed (node size was missing only on the
  ///   page path).
  ///   Warning: it attaches to the output, not the document. A watermark says what kind of paper this is and is
  ///   not saved content. A mark that must stay in the document is added as a document object.
  /// </remarks>
  TPrintWatermark = record
    /// <summary>The text to stamp. Draws nothing if the string is empty.</summary>
    Text: string;
    /// <summary>Text color. Gray by default.</summary>
    Color: TColor;
    /// <summary>Opacity (0 to 1). Default 0.12: it must not get in the way of reading the body.</summary>
    Opacity: Single;
    /// <summary>Angle (degrees). Default -45 (from bottom left to top right).</summary>
    Angle: Single;
    /// <summary>Font family. If empty, <c>'맑은 고딕'</c> is used.</summary>
    FontFamily: string;
    /// <summary>Font size (pt). With <c>0</c> it is chosen automatically to fill 3/4 of the page diagonal.</summary>
    FontSize: Single;
    /// <summary>Bold. Default <c>True</c>.</summary>
    Bold: Boolean;

    /// <summary>A watermark with only the text on top of the defaults (gray, 12%, -45 degrees, automatic size,
/// bold).</summary>
    /// <param name="AText">The text to stamp.</param>
    /// <returns>A watermark ready to use.</returns>
    class function Make(const AText: string): TPrintWatermark; static;
    /// <summary>Whether there is nothing to stamp (empty text or fully transparent).</summary>
    /// <returns><c>True</c> if nothing needs drawing.</returns>
    function  IsEmpty: Boolean;
    /// <summary>Stamps the text diagonally in the middle of the page.</summary>
    /// <param name="ACanvas">The canvas to draw on. <c>BeginDraw</c> must already have been called.</param>
    /// <param name="ARect">Page rectangle (logical coordinates). Placed in the middle of this rectangle.</param>
    /// <remarks>
    ///   Warning: rotation in <c>DrawText</c> uses (AX, AY) as the fixed point and <c>AY</c> refers to the
    ///   top. To put the center of the text block in the middle of the page, the fixed point must be
    ///   moved back by the rotation; passing just the center makes the slanted text sag downward.
    /// </remarks>
    procedure Draw(ACanvas: TCanvasBase; const ARect: TRectF);
  end;

  /// <summary>What the page is used for: paper, preview screen, file.</summary>
  TPrintPurpose = (ppPrint, ppPreview, ppExport);

  /// <summary>Information needed to draw one page. Coordinates are 96 DPI logical units.</summary>
  TPrintPageInfo = record
    /// <summary>What the page is used for. The preview window and file export fill it in; otherwise it is
/// printing.</summary>
    Purpose: TPrintPurpose;
    /// <summary>Page number starting at 1.</summary>
    PageIndex: Integer;
    /// <summary>Total page count. Filled with the value returned by <c>PreparePrint</c>.</summary>
    PageCount: Integer;
    /// <summary>The whole paper area (logical units). Top left is (0,0).</summary>
    PageRect: TRectF;
    /// <summary>The print area without margins (logical units). Most controls only need to draw inside it.</summary>
    ContentRect: TRectF;
    /// <summary>Target device resolution (dpi). Used only to compute physical size, not for coordinate
/// conversion.</summary>
    PPI: Integer;
    /// <summary>Document title. The control decides whether to use it in a header.</summary>
    Title: string;
    /// <summary>Width of the actual paper (mm). 0 means unknown; then <c>PageRect</c> is the paper.</summary>
    /// <remarks>
    ///   Warning: for a page from a printer, <c>PageRect</c> is not the paper but the printable area
    ///   (smaller by the hardware margins). Look at this value to learn the paper name and actual size.
    /// </remarks>
    PaperWidthMM: Single;
    /// <summary>Height of the actual paper (mm). 0 means unknown.</summary>
    PaperHeightMM: Single;
    /// <summary>Print density (%). 0 and 100 leave it as is. Not used when exporting to a file.</summary>
    InkLevel: Integer;
    /// <summary>Stamp text to print on this page. Carried over from the job settings.</summary>
    /// <remarks>
    ///   Warning: it is carried in the page information, not in the options: <c>RenderPageToDC</c>, which draws the
    ///   page, does not receive the job settings. Preview and printing both carry the page information, so putting
    ///   it here makes the two paths match by itself.
    /// </remarks>
    Watermark: TPrintWatermark;
  end;

  /// <summary>
  ///   Something that can be printed; implemented by controls.
  /// </summary>
  IPrintable = interface
    ['{6C1E3A94-5D72-4F18-9E30-7A5B2C8D4110}']
    /// <summary>
    ///   Calculates the layout for the given page and returns the total page count.
    /// </summary>
    /// <param name="APage">Page information (<c>PageIndex</c> and <c>PageCount</c> are not meaningful yet).</param>
    /// <returns>Total page count. 0 means there is nothing to print.</returns>
    /// <remarks>
    ///   The control may keep the result so as not to recalculate per page;
    ///   <c>PrintPage</c> always comes after this call.
    /// </remarks>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;

    /// <summary>Draws one page on the canvas.</summary>
    /// <param name="ACanvas">The canvas to draw on. <c>BeginDraw</c> has already been called.</param>
    /// <param name="APage">Information on the page to draw.</param>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
  end;

  /// <summary>
  ///   Optional contract also implemented by a document that knows its own paper.
  /// </summary>
  /// <remarks>
  ///   Warning: with <see cref="IPrintable"/> alone the caller decides the page size, which is right for things
  ///   that may flow onto any paper such as grids and lists. Form documents are the opposite: the paper is a
  ///   property of the document and designed in mm. Letting the caller decide makes even rendering an A4
  ///   form on A4 a matter of chance.
  ///   Warning: implementing it is optional. Without it, A4 is used.
  ///   Warning: when printing on a printer (and in preview), the paper size is decided by what is loaded in
  ///   the printer, and only the orientation follows this document. Paths where we build the page
  ///   (file export) use this paper as is.
  /// </remarks>
  IPrintPaper = interface
    ['{2F5A7C31-9B44-4D6E-8A10-6C3D5E9F2B77}']
    /// <summary>The paper size (mm) this document wants.</summary>
    /// <param name="AWidthMM">Paper width (mm).</param>
    /// <param name="AHeightMM">Paper height (mm).</param>
    /// <returns><c>True</c> if a paper is set. If <c>False</c>, the caller decides.</returns>
    function GetPaperSizeMM(out AWidthMM, AHeightMM: Single): Boolean;
  end;

  /// <summary>Optional contract also implemented by a document whose paper can differ per page.</summary>
  /// <remarks>
  ///   Documents bundling several forms mix landscape and portrait pages. Preview and image export turn the page
  ///   to that page's orientation (<see cref="TPrintJob.PageInfoForPage"/>). Printing to paper does not change the
  ///   page, so the document draws it rotated.
  /// </remarks>
  IPrintPagePaper = interface
    ['{B1C7E0A4-3D58-4F2B-9A67-0E5C81D4F326}']
    /// <summary>Paper size (mm) of one page.</summary>
    /// <param name="APageNo">Page number (from 1).</param>
    function GetPageSizeMM(APageNo: Integer; out AWidthMM, AHeightMM: Single): Boolean;
  end;

  /// <summary>A choice that only has meaning when exporting to a file.</summary>
  TPrintExportOption = (
    /// <summary>Puts the page in as one picture instead of text and lines (PDF).</summary>
    /// <remarks>
    ///   Warning: vector is the default: text can be searched and copied and lines stay sharp when zoomed. Use the
    ///   picture method only to make text unselectable, or as an escape hatch when the vector result looks
    ///   different from the screen.
    /// </remarks>
    peoRasterPages
  );
  /// <summary>Set of export choices. Empty means the default (vector).</summary>
  TPrintExportOptions = set of TPrintExportOption;

  /// <summary>Which pages to output within the range.</summary>
  TPrintPageSet = (
    /// <summary>All pages.</summary>
    psAll,
    /// <summary>Odd pages only (1, 3, 5 ...).</summary>
    psOdd,
    /// <summary>Even pages only (2, 4, 6 ...).</summary>
    psEven
  );

  /// <summary>Job settings such as print margins and title.</summary>
  TPrintOptions = record
    /// <summary>Margin on all sides (mm). Default 12.7 mm (0.5 inch).</summary>
    MarginMM: Single;
    /// <summary>Document title. Passed on as page information.</summary>
    Title: string;
    /// <summary>A stamp showing the state of this output ('Draft', 'Copy', 'Void').</summary>
    /// <remarks>
    ///   Warning: policy stamps do not go here. The caller fills this value in every time, so missing just one
    ///   place among printing, preview and export makes the stamp disappear there; a 'Confidential' that can be
    ///   turned off is no protection. Wording forced by the organization or program is set in
    ///   <see cref="TPrintJob.PolicyWatermark"/>.
    ///   Warning: when both exist, the policy wins; two stamps on one page make both unreadable.
    /// </remarks>
    Watermark: TPrintWatermark;
    /// <summary>Whether to ask which printer to use before printing. Default <c>True</c>.</summary>
    /// <remarks>
    ///   Warning: on by default. If turned off, it goes straight to the default printer; on a
    ///   computer whose default is 'Microsoft Print to PDF', 'Print' silently turns into a PDF save dialog.
    ///   Printing is an irreversible outward action, so the chance to check where it goes must be the default.
    ///   Turn it off only where asking is not allowed, such as batch output.
    ///   Warning: <c>Print</c> is the only place that asks. If each entry point (shell menu, preview button, grid
    ///   print) asked on its own, fixing only one would make it ask or not depending on the route taken;
    ///   in fact only the shell menu asked and the preview button did not.
    /// </remarks>
    ConfirmPrinter: Boolean;
    /// <summary>First page to print (from 1). 0 means from the beginning.</summary>
    FromPage: Integer;
    /// <summary>Last page to print. 0 means to the end.</summary>
    ToPage: Integer;
    /// <summary>Whether to output only odd or even pages within the range (by page number). All pages by default.
/// File export follows it too.</summary>
    PageSet: TPrintPageSet;
    /// <summary>The page being viewed (from 1). This is the "Current page" of the print dialog. If 0 it cannot be
/// chosen.</summary>
    CurrentPage: Integer;
    /// <summary>Number of copies. At least 1.</summary>
    Copies: Integer;
    /// <summary>Whether to print collated (1,2,3, 1,2,3). If False, each page as many times as copies
/// (1,1, 2,2, 3,3).</summary>
    Collate: Boolean;
    /// <summary>Print density (%), 50 to 150. 100 is as is, smaller prints lighter, larger darker. The preview follows
/// it too.</summary>
    InkLevel: Integer;
    /// <summary>File export choices. The default is the empty set: PDF comes out as text and lines (vector).</summary>
    ExportOptions: TPrintExportOptions;
    /// <summary>Whether a page number belongs to <c>PageSet</c>. The range (<c>FromPage</c> to <c>ToPage</c>) is not
/// considered.</summary>
    /// <param name="APageNo">Page number (from 1).</param>
    function InPageSet(APageNo: Integer): Boolean;
    /// <summary>Options filled with defaults.</summary>
    class function Default: TPrintOptions; static;
  end;

  /// <summary>
  ///   Print backend: prints a whole document and returns the number of pages actually output.
  /// </summary>
  /// <remarks>Returning 0 means "nothing was output", and only then does it move on to the next backend. If even
  ///   one page went out it cannot be undone, so it is not retried.</remarks>
  TPrintBackend = function(const ADoc: IPrintable;
    const AOptions: TPrintOptions): Integer;

  /// <summary>
  ///   Print job runner: sends to a printer, or renders one page into a bitmap.
  /// </summary>
  TPrintJob = class
  strict private
    class function BuildPageInfo(APxW, APxH, APPI: Integer;
      const AOptions: TPrintOptions): TPrintPageInfo; static;
    class var FAuthority: IPrintAuthority;
    /// Warning: process-wide cache. The preview rebuilds the page information every time the zoom changes;
    /// without caching, the permission server would be called on every zoom.
    class var FGrantChecked: Boolean;
    class var FGrantResult: Boolean;
    class var FPolicyWatermark: TPrintWatermark;
    class var FRequireAuthorization: Boolean;
    class var FVectorBackend: TPrintBackend;

    class function GetPolicyWatermark: TPrintWatermark; static;
    class procedure SetPolicyWatermark(const AValue: TPrintWatermark); static;
  public
    /// <summary>Registers the implementation from which print permission is obtained.</summary>
    /// <param name="AAuthority">The implementation. <c>nil</c> unregisters (= denied if checking is on).</param>
    /// <remarks>
    ///   Warning: the app calls it only when the license is valid and it is configured to use a permission
    ///   server. Without registration, <see cref="IsPrintAuthorized"/> is always <c>False</c>.
    ///   Warning: passing an implementation also turns on <see cref="RequireAuthorization"/>; registration is the
    ///   opt-in. Unregistering with <c>nil</c> does not turn it off: it means "permission was lost", not
    ///   "stop checking".
    ///   Warning: registering clears the cache; the next output asks anew.
    /// </remarks>
    class procedure RegisterAuthority(const AAuthority: IPrintAuthority);

    /// <summary>Whether print permission was obtained in this process (asked once and remembered).</summary>
    /// <param name="ATitle">Document title, passed to the implementation as is.</param>
    /// <returns><c>True</c> if allowed. Always <c>False</c> if there is no implementation.</returns>
    /// <remarks>
    ///   Warning: if the implementation raises an exception it counts as denial; letting it through
    ///   silently when the permission server is down would become a way around it.
    /// </remarks>
    class function  IsPrintAuthorized(const ATitle: string): Boolean;

    /// <summary>Clears the remembered permission decision; the next output asks again.</summary>
    /// <remarks>Call it when something that could change the decision happens, such as login or license
    /// renewal.</remarks>
    class procedure ResetAuthorization;

    /// <summary>
    ///   Stamp text forced by the organization or program ('Confidential', organization name and the like).
    ///   Applies to the whole process and is not dropped on any path: printing, preview or export.
    /// </summary>
    /// <remarks>
    ///   Warning: it is kept here, not in the job settings. As an option the caller would have to fill it
    ///   every time, and missing a single entry point would let output go out unstamped that way; two defects of
    ///   that shape actually existed (node size was missing only on the page path, and the printer check only in
    ///   the preview).
    ///   Warning: it beats <see cref="TPrintOptions.Watermark"/>. Two stamps on one page make both
    ///   unreadable. If the user's 'Draft' is pushed out, that is written to the log.
    ///   Warning: export must ask for this too; blocking only printing while PNG export is open is
    ///   meaningless as a policy. A side that renders by its own path gets the stamp to print now from
    ///   <see cref="EffectiveWatermark"/>.
    ///   Warning: code in the same process can erase this value; what the component guarantees is only that "the
    ///   default path works correctly". Real enforcement is a matter of where this value is read from to set
    ///   it (registry, signed policy file).
    /// </remarks>
    class property PolicyWatermark: TPrintWatermark read GetPolicyWatermark
      write SetPolicyWatermark;

    /// <summary>Whether to check print permission and stamp "Unauthorized output" on output that did not get it.
/// Default <c>False</c>.</summary>
    /// <remarks>
    ///   Warning: opt-in. If not turned on, permission is not asked and no stamp is printed.
    ///   Passing an implementation to <see cref="RegisterAuthority"/> turns it on by itself. Turned on without an
    ///   implementation, all output is unauthorized; use that to mark "a product that uses a permission server but
    ///   is not connected yet".
    /// </remarks>
    class property RequireAuthorization: Boolean read FRequireAuthorization write FRequireAuthorization;

    /// <summary>Returns the stamp that will actually be printed for this job (the policy one if there is a
/// policy).</summary>
    /// <param name="AOptions">Job settings.</param>
    /// <returns>The stamp to print. If there is none, a value whose <c>IsEmpty</c> is True.</returns>
    /// <remarks>
    ///   Warning: called by an export that renders by its own path; the print pipeline already follows this rule.
    /// </remarks>
    class function EffectiveWatermark(const AOptions: TPrintOptions): TPrintWatermark; static;

    /// <summary>
    ///   Registers the vector print backend. When registered, <see cref="Print"/> tries it first.
    /// </summary>
    /// <param name="ABackend">The backend function. nil unregisters.</param>
    /// <remarks>
    ///   Warning: <c>Vcl.Printers</c> registers it in its own <c>initialization</c>: this unit using
    ///   <c>Vcl.Printers</c> would be circular, so the direction is reversed.
    ///   Without registration only the raster path is used.
    /// </remarks>
    class procedure RegisterVectorBackend(ABackend: TPrintBackend);

    /// <summary>
    ///   Makes a <see cref="TPrintPageInfo"/> from the page of the current default printer.
    /// </summary>
    /// <param name="AOptions">Margins and title.</param>
    /// <returns>Page information (<c>PageIndex</c>=1, <c>PageCount</c>=0).</returns>
    /// <remarks>Without a printer, A4 at 300 dpi is assumed, so that just previewing is not blocked.</remarks>
    class function  PageInfoFromPrinter(const AOptions: TPrintOptions): TPrintPageInfo;

    /// <summary>Makes print information from the page of the given device context.</summary>
    /// <param name="ADC">Printer DC. If 0, an assumed page (equivalent to A4) is used.</param>
    /// <param name="AOptions">Margins, title and watermark settings.</param>
    /// <returns>Page information to hand to the drawing side.</returns>
    /// <remarks>
    ///   Warning: <see cref="PageInfoFromPrinter"/> reads the currently selected printer. A path that makes
    ///   its own DC, such as rendering to PDF, must follow that DC's resolution and size, so it uses this one.
    /// </remarks>
    class function  PageInfoFromDC(ADC: HDC; const AOptions: TPrintOptions): TPrintPageInfo;

    /// <summary>Makes page information from a known paper size (mm).</summary>
    /// <param name="AWidthMM">Paper width (mm). A4 if 0 or less.</param>
    /// <param name="AHeightMM">Paper height (mm). A4 if 0 or less.</param>
    /// <param name="AOptions">Margins, title and watermark settings.</param>
    /// <param name="APPI">Resolution used for conversion. If 0 (default), the default print resolution.</param>
    /// <returns>Page information to hand to the drawing side.</returns>
    /// <remarks>
    ///   Warning: for paths where we build the page, such as PDF and images. When sending to a printer the
    ///   printer decides the paper, so use <see cref="PageInfoFromPrinter"/>.
    ///   Warning: a size of 0 or less falls back to A4, which is better than making a 0x0 page from bad values.
    /// </remarks>
    class function  PageInfoFromPaperMM(AWidthMM, AHeightMM: Single;
      const AOptions: TPrintOptions; APPI: Integer = 0): TPrintPageInfo;

    /// <summary>Makes page information directly from device pixels and resolution.</summary>
    /// <param name="APxW">Page width (device pixels).</param>
    /// <param name="APxH">Page height (device pixels).</param>
    /// <param name="APPI">Resolution (dpi) of those pixels.</param>
    /// <param name="AOptions">Margins, title and watermark settings.</param>
    /// <returns>Page information to hand to the drawing side.</returns>
    /// <remarks>Warning: if size or resolution is 0 or less, it falls back to the A4 defaults.</remarks>
    class function  PageInfoFromPixels(APxW, APxH, APPI: Integer;
      const AOptions: TPrintOptions): TPrintPageInfo;

    /// <summary>Makes page information that fits the document: if the document knows its own paper, it is
/// used.</summary>
    /// <param name="ADoc">The document to draw.</param>
    /// <param name="AOptions">Margins, title and watermark settings.</param>
    /// <returns>Page information. A4 if the document does not know its paper.</returns>
    /// <remarks>
    ///   Warning: every path where we build the page calls this (currently PDF export). If each entry point
    ///   built its own page, the same document would come out at different sizes depending on the route.
    ///   Warning: a document announces its paper by also implementing <see cref="IPrintPaper"/>. Without it, A4.
    /// </remarks>
    class function  PageInfoForDoc(const ADoc: IPrintable;
      const AOptions: TPrintOptions): TPrintPageInfo;

    /// <summary>The page of one page number. If the document implements <see cref="IPrintPagePaper"/>, that page's
/// paper is followed.</summary>
    /// <remarks>Preview turns the printer's paper to that page's orientation; export uses that page's size as
    /// is.</remarks>
    class function  PageInfoForPage(const ADoc: IPrintable; const APage: TPrintPageInfo; APageNo: Integer):
      TPrintPageInfo; static;
    /// <summary>The size (mm) if the document announces its own paper through <see cref="IPrintPaper"/>.</summary>
    class function  DocPaper(const ADoc: IPrintable; out AWidthMM, AHeightMM: Single): Boolean;

    /// <summary>
    ///   The page to print on: the current printer's paper laid in the orientation the document wants. The
    ///   printer's orientation setting stays as it is.
    /// </summary>
    /// <remarks>Without a printer, the document's paper, and A4 if that is unknown too.</remarks>
    class function  PageInfoForPrint(const ADoc: IPrintable;
      const AOptions: TPrintOptions): TPrintPageInfo;

    /// <summary>
    ///   Draws one page on a D2D offscreen and blits it to a GDI DC (shared by printing and preview).
    /// </summary>
    /// <param name="ADoc">The document to draw.</param>
    /// <param name="APage">Page information.</param>
    /// <param name="ADC">Target GDI DC (printer DC or screen/bitmap DC).</param>
    /// <returns>True if drawn and blitted.</returns>
    class function  RenderPageToDC(const ADoc: IPrintable; const APage: TPrintPageInfo;
      ADC: HDC): Boolean; overload;

    /// <summary>
    ///   Draws one page at the given resolution and blits it to a GDI DC.
    /// </summary>
    /// <param name="ADoc">The document to draw.</param>
    /// <param name="APage">Page information.</param>
    /// <param name="ADC">Target GDI DC.</param>
    /// <param name="ARenderPPI">Render resolution (DPI). May differ from <c>APage.PPI</c>.</param>
    /// <returns>True if drawn and blitted.</returns>
    /// <remarks>
    ///   Warning: layout does not depend on resolution: pagination and drawing are all done in the 96 DPI
    ///   logical units of <c>PageRect</c>/<c>ContentRect</c>, and resolution is used only for scaling the canvas.
    ///   So a preview drawn at screen resolution has the same layout as the paper.
    ///
    ///   Why the preview uses this: rendering at printer resolution (600 dpi) and shrinking to screen size is a
    ///   6:1 reduction, and D2D's bitmap interpolation is <c>LINEAR</c> (2x2 taps), so thin strokes drop out of
    ///   sampling and text becomes rough. Drawing at screen size lets DirectWrite anti-alias at that size,
    ///   giving the same sharpness as screen rendering.
    /// </remarks>
    class function  RenderPageToDC(const ADoc: IPrintable; const APage: TPrintPageInfo;
      ADC: HDC; ARenderPPI: Single): Boolean; overload;
    /// <summary>
    ///   Corrects the page with the printer's physical paper information: carries the paper size (mm) and sets the
    ///   margins again from the paper edge.
    /// </summary>
    /// <param name="AInfo">Page made from the printable area.</param>
    /// <param name="APhysW">Paper width (device px, PHYSICALWIDTH). Not corrected if 0.</param>
    /// <param name="APhysH">Paper height (PHYSICALHEIGHT).</param>
    /// <param name="AOffX">Left offset of the printable area (PHYSICALOFFSETX).</param>
    /// <param name="AOffY">Top offset (PHYSICALOFFSETY).</param>
    /// <param name="APPIX">Horizontal resolution (LOGPIXELSX).</param>
    /// <param name="APPIY">Vertical resolution (LOGPIXELSY).</param>
    /// <param name="AMarginMM">Margin from the paper edge (mm).</param>
    class procedure ApplyPhysicalPaper(var AInfo: TPrintPageInfo; APhysW, APhysH, AOffX, AOffY,
      APPIX, APPIY: Integer; AMarginMM: Single); static;
    /// <summary>
    ///   The order of page numbers actually output, reflecting range, copies and collation. Used by both print
    ///   paths (raster and vector).
    /// </summary>
    /// <param name="ACount">Page count of the document.</param>
    /// <param name="AOptions">Range, copies, collation.</param>
    /// <returns>Order of page numbers counted from 1.</returns>
    class function  PageSequence(ACount: Integer; const AOptions: TPrintOptions): TArray<Integer>; static;

    /// <summary>Prints the document on the default printer.</summary>
    /// <param name="ADoc">The document to print.</param>
    /// <param name="AOptions">Margins and title.</param>
    /// <returns>Number of pages printed. 0 means there was nothing to print.</returns>
    /// <exception cref="Exception">Print failures are not swallowed; they propagate to the caller.</exception>
    /// <remarks>
    ///   If a vector backend (<see cref="RegisterVectorBackend"/>) is registered it is tried first, and it falls
    ///   back to the raster path only when that could not output a single page.
    /// </remarks>
    class function  Print(const ADoc: IPrintable; const AOptions: TPrintOptions): Integer;

    /// <summary>Prints by the raster path only (skips the vector backend).</summary>
    /// <param name="ADoc">The document to print.</param>
    /// <param name="AOptions">Margins and title.</param>
    /// <returns>Number of pages printed.</returns>
    /// <remarks>Used to compare the output of the two paths.</remarks>
    class function  PrintRaster(const ADoc: IPrintable; const AOptions: TPrintOptions): Integer;
  end;

resourcestring
  SPrintPageRenderFailedBeginDrawRejected = '인쇄 페이지 렌더 실패 — BeginDraw 거부';
  SPrintNoPermissionProviderUnverified = '인쇄 권한 구현체가 없어 미인증으로 출력합니다';
  SPrintPermissionDeniedFormat = '인쇄 권한 거부: %s';
  SPrintPermissionQueryFailedFormat = '인쇄 권한 조회 실패 — 미인증으로 처리합니다 (%s: %s)';
  SPrintPolicyWatermarkSetFormat = '정책 워터마크 설정: %s';
  SPrintPolicyWatermarkOverridesJobFormat = '정책 워터마크(%s)가 잡 워터마크(%s)를 대신합니다';


{ ---- SCPrintD2D ---- }


type
  /// <summary>
  ///   Factory that makes an XPS package target from a printer name. Always present on the minimum supported
  ///   system (Windows 10).
  /// </summary>
  /// <remarks>Copied from the declaration in the Windows SDK <c>DocumentTarget.h</c>.</remarks>
  IPrintDocumentPackageTargetFactory = interface(IUnknown)
  ['{d2959bf7-b31b-4a3d-9600-712eb1335ba4}']
    /// <summary>Creates a package target for one print job.</summary>
    /// <param name="printerName">Printer name.</param>
    /// <param name="jobName">Job name shown in the spooler.</param>
    /// <param name="jobOutputStream">Output stream when writing to a file. nil when sending to a printer.</param>
    /// <param name="jobPrintTicketStream">Print ticket. nil to use the default settings.</param>
    /// <param name="docPackageTarget">The created target.</param>
    function CreateDocumentPackageTargetForPrintJob(printerName: PWideChar;
      jobName: PWideChar; const jobOutputStream: IStream;
      const jobPrintTicketStream: IStream;
      out docPackageTarget: IPrintDocumentPackageTarget): HResult; stdcall;
  end;

  /// <summary>
  ///   D2D 1.1 extension of <c>ID2D1Factory</c>; only <c>ID2D1Device</c> creation is needed, so it is declared
  ///   only up to the first method.
  /// </summary>
  /// <remarks>
  ///   Warning: omitting the later methods is safe because <c>CreateDevice</c> is the first extension slot
  ///   of the vtable. To call a later method, all the ones before it must be declared.
  /// </remarks>
  ID2D1Factory1 = interface(ID2D1Factory)
  ['{bb12d362-daee-4b9a-aa1d-14ba401cfa1f}']
    /// <summary>Creates a D2D device from a DXGI device.</summary>
    function CreateDevice(const dxgiDevice: IUnknown;
      out d2dDevice: ID2D1Device): HResult; stdcall;
  end;

  /// <summary>
  ///   Print runner based on <c>ID2D1PrintControl</c>.
  /// </summary>
  TD2DPrinter = class
  public
    /// <summary>
    ///   Checks whether vector D2D printing can be used in this environment.
    /// </summary>
    /// <returns>True if the D3D11 device, D2D 1.1 factory and package target factory are all ready.</returns>
    /// <remarks>
    ///   The result is not cached: initialization failure can vary with the driver state, and the cost of checking
    ///   (one device creation) is negligible next to printing itself.
    /// </remarks>
    class function IsAvailable: Boolean;

    /// <summary>
    ///   Prints the document by the vector D2D path.
    /// </summary>
    /// <param name="ADoc">The document to print.</param>
    /// <param name="AOptions">Margins and title.</param>
    /// <param name="APrinterName">Printer name. Empty string means the current default printer.</param>
    /// <returns>Number of pages printed. 0 means nothing was printed (this path is unusable or there is no
    /// content).</returns>
    /// <exception cref="Exception">Failures during printing are not swallowed; they propagate to the
    /// caller.</exception>
    class function Print(const ADoc: IPrintable; const AOptions: TPrintOptions;
      const APrinterName: string = ''): Integer;

    /// <summary>
    ///   Exports the document to an XPS file (the result can be checked without a printer).
    /// </summary>
    /// <param name="ADoc">The document to print.</param>
    /// <param name="AOptions">Margins and title.</param>
    /// <param name="AFileName">The .xps path to save to.</param>
    /// <returns>Number of pages written.</returns>
    class function ExportToXps(const ADoc: IPrintable; const AOptions: TPrintOptions;
      const AFileName: string): Integer;
  end;

  /// <summary>
  ///   Takes pages as lists of drawing commands (<c>ID2D1CommandList</c>): they are drawn with the same
  ///   canvas (<c>TD2DCanvas</c>) as screen and paper, so glyph widths, line breaks and page breaks stay.
  /// </summary>
  /// <remarks>
  ///   Warning: the same route vector printing (<see cref="TD2DPrinter"/>) uses. The list received is replayed
  ///   through <c>Stream</c> to move it to another format (PDF: <c>Vcl.PrintPdf</c>).
  ///   Warning: unusable without a D3D11 device (<see cref="IsReady"/> = False); the caller falls back to the
  ///   picture method.
  /// </remarks>
  TD2DPageRecorder = class
  private
    FCanvas: TD2DCanvas;
    FContext: ID2D1DeviceContext;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Whether the device and context are ready.</summary>
    function IsReady: Boolean;

    /// <summary>Draws one page and returns it as a closed command list, including the stamp (watermark).</summary>
    /// <param name="ADoc">The document to draw. The caller must already have called <c>PreparePrint</c>.</param>
    /// <param name="APage">Page information (including <c>PageIndex</c>). Coordinates are 96 DPI logical
    /// units.</param>
    /// <returns>The command list. <c>nil</c> if it could not be drawn.</returns>
    /// <remarks>Warning: the background is not painted; the receiver decides the paper color.</remarks>
    function RecordPage(const ADoc: IPrintable; const APage: TPrintPageInfo): ID2D1CommandList;

    /// <summary>The context that received the commands. Brushes and pictures in the list are bound to this
/// context's device.</summary>
    property Context: ID2D1DeviceContext read FContext;
  end;


implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Log,
  System.DialogOwner,
  Vcl.PrintDialog,
  { PrintConfirmPrinter — 인쇄 직전에 어느 프린터로 보낼지 묻는다 }
  System.Lang,
  Winapi.DXGI,
  Winapi.D3DCommon,
  Vcl.Wic,
  Vcl.Base.Forms,
  Vcl.Forms,
  System.DllLoader;
{$ENDREGION}

{ ---- SCPrint ---- }


type
  { PRINTER_INFO_4W }
  TPrinterInfo4 = record
    pPrinterName: PWideChar;
    pServerName: PWideChar;
    Attributes: DWORD;
  end;
  PPrinterInfo4 = ^TPrinterInfo4;

function GetDefaultPrinterW(pszBuffer: PWideChar; var pcchBuffer: DWORD): BOOL; stdcall;
  external 'winspool.drv' name 'GetDefaultPrinterW';

var
  ThePrinter: TPrinter;

function Printer: TPrinter;
begin
  if not Assigned(ThePrinter) then
    ThePrinter := TPrinter.Create;
  Result := ThePrinter;
end;

function SetPrinter(ANewPrinter: TPrinter): TPrinter;
begin
  Result := ThePrinter;
  ThePrinter := ANewPrinter;
end;

constructor TPrinter.Create;
begin
  inherited Create;
  FPrinterIndex := -1;
end;

destructor TPrinter.Destroy;
begin
  if FPrinting then
    Abort;
  FreeHandle;
  FCanvas.Free;
  if FDevMode <> 0 then
    GlobalFree(FDevMode);
  FFonts.Free;
  FPrinters.Free;
  inherited Destroy;
end;

procedure TPrinter.Refresh;
begin
  FreeAndNil(FFonts);
  FreeAndNil(FPrinters);
  FPrinterIndex := -1;
  FreeHandle;
  if FDevMode <> 0 then
  begin
    GlobalFree(FDevMode);
    FDevMode := 0;
  end;
end;

function TPrinter.GetPrinters: TStrings;
var
  Needed, Returned: DWORD;
begin
  if not Assigned(FPrinters) then
  begin
    FPrinters := TStringList.Create;
    Needed := 0;
    Returned := 0;
    EnumPrintersW(PRINTER_ENUM_LOCAL or PRINTER_ENUM_CONNECTIONS, nil, 4, nil, 0, @Needed, @Returned);
    if Needed > 0 then
    begin
      var Buffer: TBytes;
      SetLength(Buffer, Needed);
      if EnumPrintersW(PRINTER_ENUM_LOCAL or PRINTER_ENUM_CONNECTIONS, nil, 4, @Buffer[0], Needed, @Needed, @Returned) then
      begin
        var Info := PPrinterInfo4(@Buffer[0]);
        for var Index := 0 to Integer(Returned) - 1 do
        begin
          FPrinters.Add(Info^.pPrinterName);
          Inc(Info);
        end;
      end;
    end;
  end;
  Result := FPrinters;
end;

function AddFontName(var ALogFont: TLogFont; var AMetric: TTextMetric; AFontType: Integer;
  AFontNames: Pointer): Integer; stdcall;
begin
  TStrings(AFontNames).Add(PChar(@ALogFont.lfFaceName[0]));
  { go on with the next one }
  Result := 1;
end;

function TPrinter.GetFonts: TStrings;
begin
  if not Assigned(FFonts) then
  begin
    { first: without a printer this raises, and there is no list }
    var DeviceContext := GetHandle;
    FFonts := TStringList.Create;
    EnumFonts(DeviceContext, nil, @AddFontName, Pointer(FFonts));
  end;
  Result := FFonts;
end;

function TPrinter.GetPrinterIndex: Integer;
var
  Name: array[0..511] of WideChar;
  Size: DWORD;
begin
  if FPrinterIndex < 0 then
  begin
    Size := Length(Name);
    if GetDefaultPrinterW(@Name[0], Size) then
      FPrinterIndex := Printers.IndexOf(string(PWideChar(@Name[0])));
    if (FPrinterIndex < 0) and (Printers.Count > 0) then
      FPrinterIndex := 0;
  end;
  Result := FPrinterIndex;
end;

procedure TPrinter.SetPrinterIndex(AValue: Integer);
begin
  if FPrinting then
    raise EPrinter.Create('Printing in progress');
  if (AValue < -1) or (AValue >= Printers.Count) then
    raise EPrinter.Create('Printer index out of range');
  if AValue = -1 then
    AValue := -1;
  FPrinterIndex := AValue;
  FreeAndNil(FFonts);
  FreeHandle;
  if FDevMode <> 0 then
  begin
    GlobalFree(FDevMode);
    FDevMode := 0;
  end;
end;

function TPrinter.GetDeviceName: string;
begin
  var Index := GetPrinterIndex;
  if Index < 0 then
    raise EPrinter.Create('There is no printer');
  Result := Printers[Index];
end;

{ the printer's current settings, from the driver }
procedure TPrinter.LoadDevMode;
var
  PrinterHandle: THandle;
begin
  if FDevMode <> 0 then
    Exit;
  var Device := GetDeviceName;
  if not OpenPrinterW(PWideChar(Device), @PrinterHandle, nil) then
    RaiseLastOSError;
  try
    var Size := DocumentPropertiesW(0, PrinterHandle, PWideChar(Device), nil, nil, 0);
    if Size <= 0 then
      RaiseLastOSError;
    FDevMode := GlobalAlloc(GHND, Size);
    var Mode := PDeviceModeW(GlobalLock(FDevMode));
    try
      DocumentPropertiesW(0, PrinterHandle, PWideChar(Device), Mode, nil, DM_OUT_BUFFER);
    finally
      GlobalUnlock(FDevMode);
    end;
  finally
    ClosePrinter(PrinterHandle);
  end;
end;

function TPrinter.LockDevMode: PDeviceModeW;
begin
  LoadDevMode;
  Result := PDeviceModeW(GlobalLock(FDevMode));
end;

procedure TPrinter.UnlockDevMode;
begin
  GlobalUnlock(FDevMode);
end;

function TPrinter.GetHandle: HDC;
begin
  if FHandle = 0 then
  begin
    var Mode := LockDevMode;
    try
      FHandle := CreateDCW(nil, PWideChar(GetDeviceName), nil, Mode);
    finally
      UnlockDevMode;
    end;
    if FHandle = 0 then
      RaiseLastOSError;
    if Assigned(FCanvas) then
      FCanvas.Handle := FHandle;
  end;
  Result := FHandle;
end;

procedure TPrinter.FreeHandle;
begin
  if FHandle <> 0 then
  begin
    if Assigned(FCanvas) then
      FCanvas.Handle := 0;
    DeleteDC(FHandle);
    FHandle := 0;
  end;
end;

function TPrinter.GetCanvas: TCanvas;
begin
  if not Assigned(FCanvas) then
    FCanvas := TCanvas.Create;
  FCanvas.Handle := GetHandle;
  Result := FCanvas;
end;

procedure TPrinter.BeginDoc;
var
  DocInfo: TDocInfoW;
begin
  if FPrinting then
    raise EPrinter.Create('Printing in progress');
  FAborted := False;
  FPageNumber := 1;
  DocInfo := Default(TDocInfoW);
  DocInfo.cbSize := SizeOf(DocInfo);
  { a job with no name: some drivers and spoolers refuse or mishandle it (the SC original's bug) - as the
    Direct2D path does (PrintD2D), a name always }
  var JobName := FTitle;
  if JobName = '' then
    JobName := 'Document';
  DocInfo.lpszDocName := PWideChar(JobName);
  if FFileName <> '' then
    DocInfo.lpszOutput := PWideChar(FFileName);
  if StartDocW(GetHandle, @DocInfo) <= 0 then
    RaiseLastOSError;
  FPrinting := True;
  StartPage(FHandle);
end;

{ TCustomForm.Print's }
procedure PrintForm(const ATitle: string; const APage: TProc<HDC>);
begin
  var Before := Printer.Title;
  Printer.Title := ATitle;
  try
    Printer.BeginDoc;
    try
      APage(Printer.Handle);
    except
      Printer.Abort;
      raise;
    end;
    Printer.EndDoc;
  finally
    Printer.Title := Before;
  end;
end;

procedure TPrinter.NewPage;
begin
  if not FPrinting then
    raise EPrinter.Create('Not printing');
  EndPage(FHandle);
  StartPage(FHandle);
  Inc(FPageNumber);
  { the device context forgets the selected objects with each page }
  if Assigned(FCanvas) then
  begin
    FCanvas.Handle := 0;
    FCanvas.Handle := FHandle;
  end;
end;

procedure TPrinter.EndDoc;
begin
  if not FPrinting then
    raise EPrinter.Create('Not printing');
  EndPage(FHandle);
  if not FAborted then
    Winapi.Windows.EndDoc(FHandle);
  FPrinting := False;
  FAborted := False;
  FPageNumber := 0;
  FreeHandle;
end;

procedure TPrinter.Abort;
begin
  if not FPrinting then
    raise EPrinter.Create('Not printing');
  AbortDoc(FHandle);
  FAborted := True;
  FPrinting := False;
  FreeHandle;
end;

function TPrinter.GetPageWidth: Integer;
begin
  Result := GetDeviceCaps(GetHandle, HORZRES);
end;

function TPrinter.GetPageHeight: Integer;
begin
  Result := GetDeviceCaps(GetHandle, VERTRES);
end;

function TPrinter.GetOrientation: TPrinterOrientation;
begin
  var Mode := LockDevMode;
  try
    Result := if Mode^.dmOrientation = DMORIENT_LANDSCAPE then poLandscape else poPortrait;
  finally
    UnlockDevMode;
  end;
end;

procedure TPrinter.SetOrientation(AValue: TPrinterOrientation);
begin
  var Mode := LockDevMode;
  try
    Mode^.dmOrientation := if AValue = poLandscape then DMORIENT_LANDSCAPE else DMORIENT_PORTRAIT;
    Mode^.dmFields := Mode^.dmFields or DM_ORIENTATION;
  finally
    UnlockDevMode;
  end;
  FreeHandle;
end;

function TPrinter.GetCopies: Integer;
begin
  var Mode := LockDevMode;
  try
    Result := Mode^.dmCopies;
  finally
    UnlockDevMode;
  end;
end;

procedure TPrinter.SetCopies(AValue: Integer);
begin
  var Mode := LockDevMode;
  try
    Mode^.dmCopies := AValue;
    Mode^.dmFields := Mode^.dmFields or DM_COPIES;
  finally
    UnlockDevMode;
  end;
  FreeHandle;
end;

function TPrinter.GetCapabilities: TPrinterCapabilities;
begin
  Result := [];
  var Mode := LockDevMode;
  try
    if Mode^.dmFields and DM_COPIES <> 0 then Include(Result, pcCopies);
    if Mode^.dmFields and DM_ORIENTATION <> 0 then Include(Result, pcOrientation);
    if Mode^.dmFields and DM_COLLATE <> 0 then Include(Result, pcCollation);
  finally
    UnlockDevMode;
  end;
end;

procedure TPrinter.GetPrinter(ADevice, ADriver, APort: PChar; var ADeviceMode: THandle);
begin
  var Device := GetDeviceName;
  if Assigned(ADevice) then
    StrPLCopy(ADevice, Device, 255);
  if Assigned(ADriver) then
    ADriver^ := #0;
  if Assigned(APort) then
    APort^ := #0;
  LoadDevMode;
  ADeviceMode := FDevMode;
end;

procedure TPrinter.SetPrinter(ADevice, ADriver, APort: PChar; ADeviceMode: THandle);
begin
  var Index := Printers.IndexOf(string(ADevice));
  if Index < 0 then
  begin
    { a printer added since the list was made }
    FreeAndNil(FPrinters);
    Index := Printers.IndexOf(string(ADevice));
    if Index < 0 then
      raise EPrinter.CreateFmt('Unknown printer: %s', [string(ADevice)]);
  end;
  if HGLOBAL(ADeviceMode) = FDevMode then
  begin
    FPrinterIndex := Index;
    FreeHandle;
    Exit;
  end;
  SetPrinterIndex(Index);
  FDevMode := HGLOBAL(ADeviceMode);
end;

function TPrinter.PropertiesDlg(AOwner: HWND): Boolean;
var
  PrinterHandle: THandle;
begin
  var Tester := Vcl.Base.Forms.CurrentModalTester;
  if Assigned(Tester) then
  begin
    var Request := Default(Vcl.Base.Forms.TModalRequest);
    Request.Kind := 'PrinterProperties';
    Request.Result := IDCANCEL;
    Tester.Ask(Request);
    Exit(Request.Result = IDOK);
  end;
  var Device := GetDeviceName;
  if not OpenPrinterW(PWideChar(Device), @PrinterHandle, nil) then
    Exit(False);
  try
    if Assigned(Vcl.Base.Forms.Application) then
      Vcl.Base.Forms.Application.ModalStarted;
    try
      var Mode := LockDevMode;
      try
        Result := DocumentPropertiesW(OwnerForDialog(AOwner), PrinterHandle, PWideChar(Device), Mode, Mode,
          DM_IN_BUFFER or DM_OUT_BUFFER or DM_IN_PROMPT) = IDOK;
      finally
        UnlockDevMode;
      end;
    finally
      if Assigned(Vcl.Base.Forms.Application) then
        Vcl.Base.Forms.Application.ModalFinished;
    end;
  finally
    ClosePrinter(PrinterHandle);
  end;
  FreeHandle;
end;


{ ---- SCPrintD2D ---- }


const
  { 워터마크 자동 크기를 잴 때 쓰는 기준 글자 크기 — 이 크기로 한 번 재고 비례로 키운다. }
  CWatermarkRefSize = 100;

  { 기본 인쇄 해상도 — 프린터를 모를 때 지면을 이 해상도의 픽셀로 셈한다. }
  CFallbackPPI = 300;
  CLogicalPPI = 96;

  { 주의: 기본 지면은 <b>A4</b> 다 — 픽셀 수를 박지 않고 공개 상수에서 계산한다.
    (210mm / 25.4 × 300 = 2480.3, 297mm / 25.4 × 300 = 3507.9) }
  CFallbackPageWpx = Round(PAPER_A4_WIDTH_MM / 25.4 * CFallbackPPI);
  CFallbackPageHpx = Round(PAPER_A4_HEIGHT_MM / 25.4 * CFallbackPPI);

{$REGION 'TPrintOptions'}

{$REGION 'TPrintWatermark'}

class function TPrintWatermark.Make(const AText: string): TPrintWatermark;
begin
  Result := Default(TPrintWatermark);
  Result.Text := AText;
  Result.Color := TColors.Gray;
  Result.Opacity := 0.12;
  Result.Angle := -45;
  Result.FontFamily := '';
  Result.FontSize := 0;
  Result.Bold := True;
end;

function TPrintWatermark.IsEmpty: Boolean;
begin
  Result := (Trim(Text) = '') or (Opacity <= 0);
end;

procedure TPrintWatermark.Draw(ACanvas: TCanvasBase; const ARect: TRectF);
begin
  if not Assigned(ACanvas) or IsEmpty or ARect.IsEmpty then
  begin
    Exit;
  end;

  var LFamily := FontFamily;
  if LFamily = '' then
  begin
    LFamily := '맑은 고딕';
  end;

  var LSize := FontSize;
  if LSize <= 0 then
  begin
    { 주의: 기준 크기로 한 번 재서 비례로 키운다 — 지면 크기·문구 길이가 제각각이라 숫자를
      박을 수 없다. 대각선의 3/4 을 채우면 A4 세로·가로 어느 쪽에서도 여백이 남는다. }
    ACanvas.SetFont(LFamily, CWatermarkRefSize, Bold);
    var LRefW := ACanvas.MeasureText(Text).cx;
    if LRefW <= 0 then
    begin
      Exit;
    end;

    var LDiag := Sqrt(Sqr(ARect.Width) + Sqr(ARect.Height));
    LSize := CWatermarkRefSize * (LDiag * 0.75) / LRefW;
  end;

  LSize := Min(Max(LSize, 6), 400);
  ACanvas.SetFont(LFamily, LSize, Bold);

  var LExtent := ACanvas.MeasureText(Text);

  { 회전 고정점을 되잡는다 — 글자 덩어리의 가운데는 고정점에서 (0, 높이/2) 아래에 있고,
    각 θ 로 돌면 그 점이 (-h/2·sinθ, h/2·cosθ) 로 간다. 그만큼 빼면 가운데가 지면
    한가운데에 놓인다. }
  var LRad := DegToRad(Angle);
  var LHalfH := LExtent.cy * 0.5;
  var LCenter := ARect.CenterPoint;

  ACanvas.DrawText(Text, LCenter.X + LHalfH * Sin(LRad), LCenter.Y - LHalfH * Cos(LRad),
    ToArgb(Color, Min(Max(Opacity, 0), 1)), taCenter, Angle);
end;

{$ENDREGION}

class function TPrintOptions.Default: TPrintOptions;
begin
  Result.MarginMM := 12.7;   { 0.5 inch }
  Result.ConfirmPrinter := True;
  { 주의: <c>Default(TPrintWatermark)</c> 로 적을 수 없다 — 이 메서드 이름이 <c>Default</c> 라
    컴파일러가 내장 함수 대신 <b>자기 자신</b>으로 해석한다(E2034). 빈 문구로 만든다. }
  Result.Watermark := TPrintWatermark.Make('');
  Result.Title := '';
  Result.FromPage := 0;
  Result.ToPage := 0;
  Result.PageSet := psAll;
  Result.CurrentPage := 0;
  Result.Copies := 1;
  Result.Collate := True;
  Result.InkLevel := 100;
  Result.ExportOptions := [];
end;

function TPrintOptions.InPageSet(APageNo: Integer): Boolean;
begin
  case PageSet of
    psOdd: Result := Odd(APageNo);
    psEven: Result := not Odd(APageNo);
  else
    Result := True;
  end;
end;

{$ENDREGION}

{$REGION 'TPrintJob'}

class function TPrintJob.PageInfoFromDC(ADC: HDC;
  const AOptions: TPrintOptions): TPrintPageInfo;
begin
  var LPxW := CFallbackPageWpx;
  var LPxH := CFallbackPageHpx;
  var LPPI := CFallbackPPI;

  if ADC <> 0 then
  begin
    LPxW := Winapi.Windows.GetDeviceCaps(ADC, HORZRES);
    LPxH := Winapi.Windows.GetDeviceCaps(ADC, VERTRES);
    LPPI := Winapi.Windows.GetDeviceCaps(ADC, LOGPIXELSY);

    { 주의: 가로·세로 해상도가 다른 프린터가 있다 — 한 해상도(세로)로 환산하므로 가로 픽셀을 세로 해상도로 맞춘다. }
    var LPPIX := Winapi.Windows.GetDeviceCaps(ADC, LOGPIXELSX);
    if (LPPIX > 0) and (LPPI > 0) and (LPPIX <> LPPI) then
    begin
      LPxW := Round(LPxW * LPPI / LPPIX);
    end;
  end;

  Result := BuildPageInfo(LPxW, LPxH, LPPI, AOptions);

  if ADC <> 0 then
  begin
    ApplyPhysicalPaper(Result,
      Winapi.Windows.GetDeviceCaps(ADC, PHYSICALWIDTH), Winapi.Windows.GetDeviceCaps(ADC, PHYSICALHEIGHT),
      Winapi.Windows.GetDeviceCaps(ADC, PHYSICALOFFSETX), Winapi.Windows.GetDeviceCaps(ADC, PHYSICALOFFSETY),
      Winapi.Windows.GetDeviceCaps(ADC, LOGPIXELSX), LPPI, AOptions.MarginMM);
  end;
end;

class procedure TPrintJob.ApplyPhysicalPaper(var AInfo: TPrintPageInfo; APhysW, APhysH, AOffX, AOffY,
  APPIX, APPIY: Integer; AMarginMM: Single);
begin
  { 화면·메타파일처럼 종이가 없는 장치는 0 을 돌려준다 — 그때는 지면 = 종이다. }
  if (APhysW <= 0) or (APhysH <= 0) or (APPIX <= 0) or (APPIY <= 0) then
  begin
    Exit;
  end;

  AInfo.PaperWidthMM := APhysW / APPIX * 25.4;
  AInfo.PaperHeightMM := APhysH / APPIY * 25.4;

  { 주의: 여백은 <b>종이 가장자리</b>부터 잰다 — 그리는 원점은 인쇄 가능 영역의 모서리라, 지면 기준으로 여백을 빼면 실제
    종이 여백이 하드웨어 여백(대개 4mm 남짓)만큼 더 커졌다. 하드웨어 여백보다 작은 여백은 인쇄 가능 영역의 끝까지다. }
  var LMargin := Max(0, AMarginMM) / 25.4 * CLogicalPPI;
  var LOffX := AOffX * CLogicalPPI / APPIX;
  var LOffY := AOffY * CLogicalPPI / APPIY;
  var LPaperW := APhysW * CLogicalPPI / APPIX;
  var LPaperH := APhysH * CLogicalPPI / APPIY;
  LMargin := Min(LMargin, Min(LPaperW, LPaperH) / 3);

  var LPage := AInfo.PageRect;
  AInfo.ContentRect := RectF(
    Max(LPage.Left, LMargin - LOffX),
    Max(LPage.Top, LMargin - LOffY),
    Min(LPage.Right, LPaperW - LMargin - LOffX),
    Min(LPage.Bottom, LPaperH - LMargin - LOffY));
end;

class function TPrintJob.PageInfoFromPixels(APxW, APxH, APPI: Integer;
  const AOptions: TPrintOptions): TPrintPageInfo;
begin
  { BuildPageInfo 가 0 이하를 A4·기본 해상도로 되돌린다 — 판정을 한 곳에만 둔다. }
  Result := BuildPageInfo(APxW, APxH, APPI, AOptions);
end;

class function TPrintJob.PageInfoFromPaperMM(AWidthMM, AHeightMM: Single;
  const AOptions: TPrintOptions; APPI: Integer): TPrintPageInfo;
begin
  var LPPI := APPI;
  if LPPI <= 0 then
  begin
    LPPI := CFallbackPPI;
  end;

  var LW := AWidthMM;
  var LH := AHeightMM;
  if (LW <= 0) or (LH <= 0) then
  begin
    LW := PAPER_A4_WIDTH_MM;
    LH := PAPER_A4_HEIGHT_MM;
  end;

  Result := BuildPageInfo(Round(LW / 25.4 * LPPI), Round(LH / 25.4 * LPPI), LPPI, AOptions);
end;

class function TPrintJob.DocPaper(const ADoc: IPrintable; out AWidthMM, AHeightMM: Single): Boolean;
var
  LPaper: IPrintPaper;
begin
  AWidthMM := 0;
  AHeightMM := 0;
  Result := Assigned(ADoc) and Supports(ADoc, IPrintPaper, LPaper) and LPaper.GetPaperSizeMM(AWidthMM, AHeightMM) and
    (AWidthMM > 0) and (AHeightMM > 0);
end;

type
  { the printer turned the way a document wants, until TurnBack }
  TPrinterTurn = record
    Turned: Boolean;
    Before, Wanted: TPrinterOrientation;
    procedure Turn(const ADoc: IPrintable);
    procedure TurnBack;
  end;

procedure TPrinterTurn.Turn(const ADoc: IPrintable);
var
  LWidthMM, LHeightMM: Single;
begin
  Turned := False;
  if not TPrintJob.DocPaper(ADoc, LWidthMM, LHeightMM) or (Vcl.Printers.Printer.Printers.Count = 0) then
  begin
    Exit;
  end;

  try
    Wanted := if LWidthMM > LHeightMM then poLandscape else poPortrait;
    Before := Vcl.Printers.Printer.Orientation;
    if Before <> Wanted then
    begin
      Vcl.Printers.Printer.Orientation := Wanted;
      Turned := True;
    end;
  except
    { a printer that cannot be asked: the page as it is (PageInfoFromPrinter falls back the same way) }
    on EPrinter do;
  end;
end;

procedure TPrinterTurn.TurnBack;
begin
  { changed since (the printer's own dialog): the user's choice stays }
  if Turned and (Vcl.Printers.Printer.Orientation = Wanted) then
  begin
    Vcl.Printers.Printer.Orientation := Before;
  end;
  Turned := False;
end;

class function TPrintJob.PageInfoForPrint(const ADoc: IPrintable;
  const AOptions: TPrintOptions): TPrintPageInfo;
var
  LTurn: TPrinterTurn;
begin
  if Vcl.Printers.Printer.Printers.Count = 0 then
  begin
    Exit(PageInfoForDoc(ADoc, AOptions));
  end;

  LTurn.Turn(ADoc);
  try
    Result := PageInfoFromPrinter(AOptions);
  finally
    LTurn.TurnBack;
  end;
end;

class function TPrintJob.PageInfoForDoc(const ADoc: IPrintable;
  const AOptions: TPrintOptions): TPrintPageInfo;
var
  LWidthMM: Single;
  LHeightMM: Single;
begin
  { 문서가 제 용지를 알면 그것이 이긴다. 모르면 A4. }
  if DocPaper(ADoc, LWidthMM, LHeightMM) then
  begin
    Result := PageInfoFromPaperMM(LWidthMM, LHeightMM, AOptions);

    Exit;
  end;

  Result := PageInfoFromPaperMM(PAPER_A4_WIDTH_MM, PAPER_A4_HEIGHT_MM, AOptions);
end;

class function TPrintJob.PageInfoForPage(const ADoc: IPrintable; const APage: TPrintPageInfo; APageNo: Integer):
  TPrintPageInfo;
var
  LPaper: IPrintPagePaper;
  LWidthMM, LHeightMM: Single;
begin
  Result := APage;
  Result.PageIndex := APageNo;
  if not Supports(ADoc, IPrintPagePaper, LPaper) or not LPaper.GetPageSizeMM(APageNo, LWidthMM, LHeightMM) or
    (LWidthMM <= 0) or (LHeightMM <= 0) then
  begin
    Exit;
  end;

  var LMargins := RectF(APage.ContentRect.Left - APage.PageRect.Left, APage.ContentRect.Top - APage.PageRect.Top,
    APage.PageRect.Right - APage.ContentRect.Right, APage.PageRect.Bottom - APage.ContentRect.Bottom);
  if APage.Purpose = ppExport then
  begin
    Result.PageRect := RectF(0, 0, LWidthMM / 25.4 * CLogicalPPI, LHeightMM / 25.4 * CLogicalPPI);
  end
  else
  begin
    if (LWidthMM > LHeightMM) = (APage.PageRect.Width > APage.PageRect.Height) then
    begin
      Exit;
    end;
    Result.PageRect := RectF(0, 0, APage.PageRect.Height, APage.PageRect.Width);
    LMargins := RectF(LMargins.Top, LMargins.Left, LMargins.Bottom, LMargins.Right);
    LWidthMM := APage.PaperHeightMM;
    LHeightMM := APage.PaperWidthMM;
  end;

  Result.ContentRect := RectF(LMargins.Left, LMargins.Top, Result.PageRect.Right - LMargins.Right,
    Result.PageRect.Bottom - LMargins.Bottom);
  if APage.PaperWidthMM > 0 then
  begin
    Result.PaperWidthMM := LWidthMM;
    Result.PaperHeightMM := LHeightMM;
  end;
end;

class function TPrintJob.PageInfoFromPrinter(const AOptions: TPrintOptions): TPrintPageInfo;
begin
  var LPxW := CFallbackPageWpx;
  var LPxH := CFallbackPageHpx;
  var LPPI := CFallbackPPI;

  try
    if Vcl.Printers.Printer.Printers.Count > 0 then
    begin
      LPxW := Vcl.Printers.Printer.PageWidth;
      LPxH := Vcl.Printers.Printer.PageHeight;
      LPPI := Winapi.Windows.GetDeviceCaps(Vcl.Printers.Printer.Handle, LOGPIXELSY);
    end;
  except
    { 프린터 조회 실패가 미리보기를 막을 이유는 없다 — 가정 지면으로 계속한다. }
  end;

  Result := BuildPageInfo(LPxW, LPxH, LPPI, AOptions);
end;

{ 장치 픽셀·해상도에서 지면 정보를 만든다 — 프린터에서 읽든 DC 에서 읽든 <b>여기</b>서
  같은 규칙으로 계산한다(여백 환산·1/3 제한·워터마크 정책). }
class function TPrintJob.BuildPageInfo(APxW, APxH, APPI: Integer;
  const AOptions: TPrintOptions): TPrintPageInfo;
begin
  Result := Default(TPrintPageInfo);

  var LPxW := APxW;
  var LPxH := APxH;
  var LPPI := APPI;

  if (LPxW <= 0) or (LPxH <= 0) then
  begin
    LPxW := CFallbackPageWpx;
    LPxH := CFallbackPageHpx;
  end;

  if LPPI <= 0 then
  begin
    LPPI := CFallbackPPI;
  end;

  { 주의: 장치 픽셀을 96DPI 논리 단위로 환산해 넘긴다 — 컨트롤은 화면에 그릴 때와 같은
    좌표계로 그리면 되고, 확대는 캔버스(TD2DBitmapCanvas 의 Dpi)가 맡는다. }
  var LLogW := LPxW * CLogicalPPI / LPPI;
  var LLogH := LPxH * CLogicalPPI / LPPI;

  { 여백(mm) → 논리 단위. 1 inch = 25.4mm = 96 논리 px. }
  var LMargin := Max(0, AOptions.MarginMM) / 25.4 * CLogicalPPI;

  { 여백이 지면을 삼키면 아무것도 그릴 수 없다 — 지면의 1/3 로 제한한다. }
  LMargin := Min(LMargin, Min(LLogW, LLogH) / 3);

  Result.PageIndex := 1;
  Result.PageCount := 0;
  Result.PPI := LPPI;
  Result.Title := AOptions.Title;
  Result.InkLevel := AOptions.InkLevel;
  { 주의: 지면 정보에 실어 보낸다 — 그리는 쪽(RenderPageToDC)은 잡 설정을 받지 않는다.
    정책이 세워져 있으면 그것이 이긴다(EffectiveWatermark). }
  Result.Watermark := EffectiveWatermark(AOptions);
  Result.PageRect := RectF(0, 0, LLogW, LLogH);
  Result.ContentRect := RectF(LMargin, LMargin, LLogW - LMargin, LLogH - LMargin);
end;

class function TPrintJob.RenderPageToDC(const ADoc: IPrintable;
  const APage: TPrintPageInfo; ADC: HDC): Boolean;
begin
  Result := RenderPageToDC(ADoc, APage, ADC, APage.PPI);
end;

class function TPrintJob.RenderPageToDC(const ADoc: IPrintable;
  const APage: TPrintPageInfo; ADC: HDC; ARenderPPI: Single): Boolean;
begin
  Result := False;

  if not Assigned(ADoc) or (ADC = 0) or (ARenderPPI <= 0) then
  begin
    Exit;
  end;

  var LScale := ARenderPPI / CLogicalPPI;
  var LPxW := Max(1, Round(APage.PageRect.Width * LScale));
  var LPxH := Max(1, Round(APage.PageRect.Height * LScale));

  { 주의: 캔버스는 장치 픽셀 크기로 만들되 Dpi 를 함께 준다 — 그러면 그리기는 논리 좌표
    그대로이고 D2D 가 알아서 확대해 렌더한다(텍스트도 벡터 품질로 커진다). }
  var LCanvas := TD2DBitmapCanvas.Create(LPxW, LPxH, ARenderPPI);
  try
    if APage.Purpose <> ppExport then
    begin
      LCanvas.InkLevel := APage.InkLevel;
    end;

    if not LCanvas.BeginDraw then
    begin
      TLog.Instance.Warn(SRes(@SPrintPageRenderFailedBeginDrawRejected), 'PRINT');

      Exit;
    end;

    try
      { 종이는 흰색에서 시작한다. 투명으로 두면 프린터 DC 에 blit 할 때 배경이 검게 나온다. }
      LCanvas.Clear(TColorArgb.FromARGB($FF, $FF, $FF, $FF));
      ADoc.PrintPage(LCanvas, APage);

      { 주의: 문서를 그린 <b>뒤</b>에 얹는다 — 먼저 그리면 본문에 덮여 보이지 않는다.
        여백을 뺀 안쪽이 아니라 <b>지면 전체</b> 한가운데에 놓는다. }
      APage.Watermark.Draw(LCanvas, APage.PageRect);
    finally
      LCanvas.EndDraw;
    end;

    LCanvas.BlitToDC(ADC);
    Result := True;
  finally
    LCanvas.Free;
  end;
end;

{$REGION 'TPrintGrant'}

class function TPrintGrant.Allow: TPrintGrant;
begin
  Result.Granted := True;
  Result.Reason := '';
end;

class function TPrintGrant.Deny(const AReason: string): TPrintGrant;
begin
  Result.Granted := False;
  Result.Reason := AReason;
end;

{$ENDREGION}

class procedure TPrintJob.RegisterAuthority(const AAuthority: IPrintAuthority);
begin
  FAuthority := AAuthority;

  if Assigned(AAuthority) then
  begin
    FRequireAuthorization := True;
  end;

  ResetAuthorization;
end;

class procedure TPrintJob.ResetAuthorization;
begin
  FGrantChecked := False;
  FGrantResult := False;
end;

class function TPrintJob.IsPrintAuthorized(const ATitle: string): Boolean;
begin
  if FGrantChecked then
  begin
    Result := FGrantResult;

    Exit;
  end;

  FGrantChecked := True;
  FGrantResult := False;

  { 주의: 구현체가 없으면 거부다. 라이선스가 유효하고 권한 서버를 쓰기로 설정된 앱만
    등록하므로, 그 밖의 모든 경우가 여기로 떨어진다. }
  if not Assigned(FAuthority) then
  begin
    TLog.Instance.Info(SRes(@SPrintNoPermissionProviderUnverified), 'PRINT');
    Result := False;

    Exit;
  end;

  try
    var LGrant := FAuthority.AcquirePrintGrant(ATitle);
    FGrantResult := LGrant.Granted;

    if not FGrantResult then
    begin
      TLog.Instance.Warn(SRes(@SPrintPermissionDeniedFormat, [LGrant.Reason]), 'PRINT');
    end;
  except
    on E: Exception do
    begin
      { 주의: 권한 서버가 죽었을 때 통과시키지 않는다 — 그것이 곧 우회 수단이 된다.
        예외는 삼키되(인쇄 자체는 계속된다) 반드시 남긴다. }
      FGrantResult := False;
      TLog.Instance.Error(SRes(@SPrintPermissionQueryFailedFormat, [E.ClassName, E.Message]), 'PRINT');
    end;
  end;

  Result := FGrantResult;
end;

class function TPrintJob.GetPolicyWatermark: TPrintWatermark;
begin
  Result := FPolicyWatermark;
end;

class procedure TPrintJob.SetPolicyWatermark(const AValue: TPrintWatermark);
begin
  FPolicyWatermark := AValue;

  if not FPolicyWatermark.IsEmpty then
  begin
    TLog.Instance.Info(SRes(@SPrintPolicyWatermarkSetFormat, [FPolicyWatermark.Text]), 'PRINT');
  end;
end;

class function TPrintJob.EffectiveWatermark(const AOptions: TPrintOptions): TPrintWatermark;
begin
  { 주의: 순서는 <b>미인증 > 정책 > 상태</b>다. 권한 없이 나가는 종이는 다른 무엇보다 먼저
    표시돼야 하므로, 기관 정책이 세워져 있어도 이것이 이긴다.
    주의: 검사는 옵트인이다(RequireAuthorization) — 켜지 않은 앱에는 묻지도 찍지도 않는다. }
  if FRequireAuthorization and not IsPrintAuthorized(AOptions.Title) then
  begin
    Result := TPrintWatermark.Make(PRINT_UNAUTHORIZED_MARK);
    { 기관 도장보다 눈에 띄어야 한다 — 못 보고 넘기면 표시한 뜻이 없다. }
    Result.Opacity := 0.18;

    Exit;
  end;

  if FPolicyWatermark.IsEmpty then
  begin
    Result := AOptions.Watermark;

    Exit;
  end;

  { 주의: 정책이 이긴다 — 겹쳐 찍으면 둘 다 못 읽는다. 사용자가 고른 도장이 밀려난 것은
    조용히 넘기지 않는다(왜 '초안' 이 안 찍혔는지 추적할 수 있어야 한다). }
  if not AOptions.Watermark.IsEmpty then
  begin
    TLog.Instance.Warn(SRes(@SPrintPolicyWatermarkOverridesJobFormat, [FPolicyWatermark.Text, AOptions.Watermark.Text]), 'PRINT');
  end;

  Result := FPolicyWatermark;
end;

class procedure TPrintJob.RegisterVectorBackend(ABackend: TPrintBackend);
begin
  FVectorBackend := ABackend;
end;

class function TPrintJob.PageSequence(ACount: Integer; const AOptions: TPrintOptions): TArray<Integer>;
begin
  Result := nil;

  var LFrom := Max(1, AOptions.FromPage);
  var LTo := ACount;
  if (AOptions.ToPage > 0) and (AOptions.ToPage < LTo) then
  begin
    LTo := AOptions.ToPage;
  end;

  if LFrom > LTo then
  begin
    Exit;
  end;

  var LPages: TArray<Integer> := nil;
  for var P := LFrom to LTo do
  begin
    if AOptions.InPageSet(P) then
    begin
      LPages := LPages + [P];
    end;
  end;

  var LCopies := Max(1, AOptions.Copies);
  if AOptions.Collate then
  begin
    for var C := 1 to LCopies do
    begin
      Result := Result + LPages;
    end;
  end
  else
  begin
    for var P in LPages do
    begin
      for var C := 1 to LCopies do
      begin
        Result := Result + [P];
      end;
    end;
  end;
end;

class function TPrintJob.Print(const ADoc: IPrintable; const AOptions: TPrintOptions): Integer;
var
  LTurn: TPrinterTurn;
begin
  Result := 0;
  var LOptions := AOptions;

  { the document's direction for the whole job, the dialog included; the printer's own setting comes back after }
  LTurn.Turn(ADoc);
  try
    { 주의: 그리기보다 <b>먼저</b> 묻는다 — 취소할 사람에게 인쇄를 시키지 않는다. 훅이 프린터를 바꿀 수 있으므로 지면
      정보(PageInfoFromPrinter)는 그 뒤에 다시 읽는다. 대화상자의 「끝」 칸을 채우려고 지금 프린터로 쪽 수만 미리 센다.
      주의: 대화상자에서 고른 범위·매수·한 부씩을 옵션으로 옮긴다 — 옮기지 않으면 「2~3쪽, 5부」 를 골라도 전체가 1부 나갔다. }
    if LOptions.ConfirmPrinter then
    begin
      var LMaxPage := 0;
      if Assigned(ADoc) then
      begin
        LMaxPage := Max(0, ADoc.PreparePrint(PageInfoFromPrinter(LOptions)));
      end;

      var LChoice: TPrintResult;
      var LPrinterBefore := Vcl.Printers.Printer.PrinterIndex;
      { the page looked at may be beyond the last one on this printer's paper }
      var LCurrentPage := if LOptions.CurrentPage <= LMaxPage then LOptions.CurrentPage else 0;
      if not PrintConfirmPrinter(LMaxPage, LChoice, LOptions.InkLevel, LCurrentPage, LOptions.PageSet) then
      begin
        Exit;
      end;

      { another printer has its own settings }
      if Vcl.Printers.Printer.PrinterIndex <> LPrinterBefore then
      begin
        LTurn.Turn(ADoc);
      end;

      LOptions.Copies := Max(1, LChoice.Copies);
      LOptions.Collate := LChoice.Collate;
      LOptions.InkLevel := LChoice.InkLevel;
      LOptions.PageSet := LChoice.PageSet;
      if LChoice.Range in [prPageRange, prCurrentPage] then
      begin
        LOptions.FromPage := LChoice.PageFrom;
        LOptions.ToPage := LChoice.PageTo;
      end;
    end;

    if Assigned(FVectorBackend) then
    begin
      { 주의: 한 장이라도 나갔으면 되돌릴 수 없다 — 0(아무것도 못 냄)일 때만 래스터로 내려간다.
        백엔드가 예외를 던지면 그대로 전파한다(조용히 두 번 인쇄하는 것보다 낫다). }
      Result := FVectorBackend(ADoc, LOptions);
      if Result > 0 then
      begin
        Exit;
      end;
    end;

    Result := PrintRaster(ADoc, LOptions);
  finally
    LTurn.TurnBack;
  end;
end;

class function TPrintJob.PrintRaster(const ADoc: IPrintable;
  const AOptions: TPrintOptions): Integer;
begin
  Result := 0;

  if not Assigned(ADoc) then
  begin
    Exit;
  end;

  var LPage := PageInfoFromPrinter(AOptions);
  var LCount := ADoc.PreparePrint(LPage);
  if LCount <= 0 then
  begin
    Exit;
  end;

  LPage.PageCount := LCount;

  var LSequence := PageSequence(LCount, AOptions);
  if Length(LSequence) = 0 then
  begin
    Exit;
  end;

  { the job's name in the spooler: the document's title (before: Printer.Title was never set here) }
  Vcl.Printers.Printer.Title := AOptions.Title;
  Vcl.Printers.Printer.BeginDoc;
  try
    for var I := 0 to High(LSequence) do
    begin
      if I > 0 then
      begin
        Vcl.Printers.Printer.NewPage;
      end;

      LPage.PageIndex := LSequence[I];
      RenderPageToDC(ADoc, LPage, Vcl.Printers.Printer.Canvas.Handle);
    end;

    Vcl.Printers.Printer.EndDoc;
    Result := Length(LSequence);
  except
    { 인쇄 실패 — 작업을 중단하고 그대로 전파한다(예외를 삼키지 않는다). }
    Vcl.Printers.Printer.Abort;
    raise;
  end;
end;

{$ENDREGION}


{ ---- Vcl.Printers ---- }


// 주의: <b>Winapi.D3D11 을 uses 하지 않는다</b> — 대신 여기서 쓰는 것만 직접 선언한다.
//
// 그 유닛의 C++ 헤더가 RAD Studio 12.3 에서 <b>단독으로도 깨져 있다</b>(오류 20건).
// Embarcadero 가 자기네 SDK 헤더 D3D11.h 3행에 `#define D3D11_NO_HELPERS` 를 박아 놓고도
// Winapi.D3D11.hpp 는 그 헬퍼 타입(CD3D11_DEFAULT)을 계속 참조하고, D3D11CreateDevice 를
// SDK 와 다른 타입으로 다시 선언하며, 매크로인 MAKE_HRESULT 를 함수로 선언한다.
// 우리 쪽에서 include 순서나 매크로로 우회할 수 없다.
//
// 그런데 이 유닛이 그 하나 때문에 <b>FBControls 패키지 전체의 C++ 헤더를 못 쓰게</b> 만들었다 —
// 패키지 헤더는 링크되는 유닛을 전부 모으므로 implementation uses 여도 빠지지 않는다.
//
// 여기서 필요한 것은 디바이스 인터페이스 둘과 생성 함수 하나뿐이고, 두 인터페이스는
// <b>메서드를 하나도 부르지 않는다</b>(QueryInterface 로 IDXGIDevice 를 얻는 데만 쓴다).
// 그래서 본문 없는 인터페이스로 충분하다. GUID·시그니처는 RTL 의 Winapi.D3D11.pas 원문과 같다.
//
// 주의: 선언을 <b>implementation 절</b>에 둔다 — interface 절에 두면 그대로 .hpp 로 나가
//   같은 문제를 우리 손으로 다시 만든다.
type
  ID3D11Device = interface(IUnknown)
    ['{DB6F6DDB-AC77-4E88-8253-819DF9BBF140}']
  end;

  ID3D11DeviceContext = interface(IUnknown)
    ['{C0BFA96C-E089-44FB-8EAF-26F8796190DA}']
  end;

const
  D3D11_SDK_VERSION = 7;
  D3D11_CREATE_DEVICE_BGRA_SUPPORT = $20;

function D3D11CreateDevice(pAdapter: IDXGIAdapter; DriverType: D3D_DRIVER_TYPE;
  Software: HMODULE; Flags: UINT; const pFeatureLevels: PD3D_FEATURE_LEVEL;
  FeatureLevels: UINT; SDKVersion: UINT; out ppDevice: ID3D11Device;
  out pFeatureLevel: D3D_FEATURE_LEVEL;
  out ppImmediateContext: ID3D11DeviceContext): HRESULT; stdcall;
{ 주의: delayed 는 플랫폼 전용 지시어라 컴파일러가 W1002 를 낸다 — 이 유닛은 Windows
  DLL 래퍼이므로 <b>의도한 것</b>이고 고칠 것이 없다. DLL 이 없어도 앱이 뜨게 하려고
  일부러 지연 로드를 쓴다.
  주의: 유닛 전체가 아니라 <b>이 선언 구간만</b> 끈다 — 여기서 나는 다른 플랫폼 경고까지
  덮으면 그것을 놓친다. 끄지 않으면 이 한 가지가 저장소 전체 경고의 대부분이 되어
  나머지를 가린다. }
{$WARN SYMBOL_PLATFORM OFF}
  external 'd3d11.dll' delayed;
{$WARN SYMBOL_PLATFORM ON}

const
  { Windows SDK DocumentTarget.h — PrintDocumentPackageTargetFactory 코클래스. }
  CLSID_PrintDocumentPackageTargetFactory: TGUID = '{348ef17d-6c81-4982-92b4-ee188a43867a}';

  { 지원하지 않는 D2D 명령을 래스터로 떨어뜨릴 때의 해상도. 150 이 D2D 기본값이고,
    벡터로 번역되지 않는 것(그림자 이펙트 등)에만 적용된다. }
  CRasterDPI = 300.0;

  { Windows SDK d2d1_1.h — D2D1_COLOR_SPACE 는 Vcl.Direct2D 에 값이 없어 여기서 정의한다. }
  D2D1_COLOR_SPACE_SRGB = D2D1_COLOR_SPACE(1);

{ 파일 기반 IStream — XPS 파일 내보내기용. }
function SHCreateStreamOnFileW(pszFile: PWideChar; grfMode: DWORD;
  out ppstm: IStream): HRESULT; stdcall; external 'shlwapi.dll' name 'SHCreateStreamOnFileW';

{ 인쇄용 WIC 팩토리 — ID2D1PrintControl 이 폰트·이미지 인코딩에 쓴다. 프로세스 공용
  팩토리(TWic)를 쓴다 — 따로 들고 있으면 종료 순서 함정(Vcl.Wic 의 ReleaseFactoryAtExit)을
  제각각 다시 밟는다. }
function PrintWicFactory: IWICImagingFactory;
begin
  Result := TWic.Factory;
  if Result = nil then
  begin
    { S_FALSE(이미 초기화)·RPC_E_CHANGED_MODE(다른 모델) 모두 진행 가능 — 결과를 보지 않는다.
      주의: TWic 은 실패를 기억하므로 초기화 뒤 한 번 풀고 다시 묻는다. }
    CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
    TWic.Release;
    Result := TWic.Factory;
  end;
end;

type
  /// <summary>
  ///   <c>ID2D1DeviceContext</c> 를 표면으로 삼는 캔버스. 명령을 커맨드 리스트에 담기 위한
  ///   것이라 표면을 <b>스스로 만들지 않고</b> 바깥에서 받은 것을 붙이기만 한다.
  /// </summary>
  TD2DPrintCanvas = class(TD2DCanvas)
  private
    FContext: ID2D1DeviceContext;
  protected
    /// <summary>바깥에서 받은 디바이스 컨텍스트를 그대로 연결한다.</summary>
    procedure CreateTargetResources; override;
  public
    /// <summary>인쇄용 캔버스를 만든다.</summary>
    /// <param name="AContext">그리기를 받을 디바이스 컨텍스트.</param>
    constructor Create(const AContext: ID2D1DeviceContext); reintroduce;

    /// <summary>표면이 이미 준비돼 있으므로 곧바로 프레임을 연다.</summary>
    function  BeginDraw: Boolean; override;
  end;

{$REGION 'TD2DPrintCanvas'}

constructor TD2DPrintCanvas.Create(const AContext: ID2D1DeviceContext);
begin
  inherited Create;

  FContext := AContext;
end;

procedure TD2DPrintCanvas.CreateTargetResources;
begin
  if FContext <> nil then
  begin
    AttachTarget(FContext);
  end;
end;

function TD2DPrintCanvas.BeginDraw: Boolean;
begin
  if CurrentTarget = nil then
  begin
    RecreateRenderTarget;
  end;

  Bound := CurrentTarget <> nil;
  Result := inherited BeginDraw;
end;

{$ENDREGION}

{$REGION 'D2D 디바이스 준비'}

{ D3D11 → DXGI → D2D 디바이스 사슬. 하드웨어가 없거나 BGRA 를 못 하면 WARP(소프트웨어)로
  한 번 더 시도한다 — 원격 데스크톱·가상 머신에서 흔한 경우다. 실패하면 nil. }
function CreateD2DPrintDevice: ID2D1Device;

  function TryCreate(ADriver: D3D_DRIVER_TYPE): ID3D11Device;
  begin
    Result := nil;

    var LLevel: D3D_FEATURE_LEVEL;
    var LImmediate: ID3D11DeviceContext;
    var LDevice: ID3D11Device;

    { 주의: BGRA_SUPPORT 가 없으면 D2D 가 이 디바이스를 거부한다 — D2D 는 BGRA 표면만 쓴다. }
    if Succeeded(D3D11CreateDevice(nil, ADriver, 0, D3D11_CREATE_DEVICE_BGRA_SUPPORT,
      nil, 0, D3D11_SDK_VERSION, LDevice, LLevel, LImmediate)) then
    begin
      Result := LDevice;
    end;
  end;

begin
  Result := nil;

  var LD3D := TryCreate(D3D_DRIVER_TYPE_HARDWARE);
  if LD3D = nil then
  begin
    LD3D := TryCreate(D3D_DRIVER_TYPE_WARP);
  end;

  if LD3D = nil then
  begin
    TLog.Instance.Warn('D3D11 디바이스 생성 실패 — 벡터 인쇄를 쓸 수 없다', 'PRINT');

    Exit;
  end;

  var LDxgi: IDXGIDevice;
  if not Supports(LD3D, IDXGIDevice, LDxgi) then
  begin
    TLog.Instance.Warn('IDXGIDevice 질의 실패 — 벡터 인쇄를 쓸 수 없다', 'PRINT');

    Exit;
  end;

  { 화면 캔버스가 쓰는 팩토리와 같은 것을 쓴다 — D2D 1.1 이면 QI 로 확장이 나온다. }
  var LFactory1: ID2D1Factory1;
  if not Supports(TD2DCanvas.D2DFactory, ID2D1Factory1, LFactory1) then
  begin
    TLog.Instance.Warn('ID2D1Factory1 질의 실패 — D2D 1.1 미지원 환경', 'PRINT');

    Exit;
  end;

  if not Succeeded(LFactory1.CreateDevice(LDxgi, Result)) then
  begin
    TLog.Instance.Warn('ID2D1Device 생성 실패 — 벡터 인쇄를 쓸 수 없다', 'PRINT');
    Result := nil;
  end;
end;

{ 인쇄 대상(패키지 타깃)을 만든다. AFileName 이 비어 있으면 프린터로, 아니면 XPS 파일로. }
function CreatePackageTarget(const APrinterName, AJobName, AFileName: string;
  out ATarget: IPrintDocumentPackageTarget): Boolean;
begin
  Result := False;
  ATarget := nil;

  var LFactory: IPrintDocumentPackageTargetFactory;
  if not Succeeded(CoCreateInstance(CLSID_PrintDocumentPackageTargetFactory, nil,
    CLSCTX_INPROC_SERVER, IPrintDocumentPackageTargetFactory, LFactory)) then
  begin
    { 주의: <b>OS 버전 탓으로 단정하지 않는다.</b> 최하 지원이 Windows 10 이라 이 COM 클래스는
      <u>언제나 등록돼 있다</u> — 여기까지 왔다면 까닭은 다른 데 있다(세션 0 서비스,
      WDDM 없는 원격 세션, 스풀러 정지 등). 메시지에 OS 버전을 적으면 읽는 사람을
      엉뚱한 곳으로 보낸다. }
    TLog.Instance.Warn('IPrintDocumentPackageTargetFactory 를 만들지 못했습니다 — 벡터(XPS) 인쇄를 건너뜁니다.', 'PRINT');

    Exit;
  end;

  var LOutStream: IStream := nil;
  if AFileName <> '' then
  begin
    if not Succeeded(SHCreateStreamOnFileW(PWideChar(AFileName),
      STGM_CREATE or STGM_WRITE or STGM_SHARE_EXCLUSIVE, LOutStream)) then
    begin
      TLog.Instance.Error(Format('XPS 출력 파일을 열 수 없다: %s', [AFileName]), 'PRINT');

      Exit;
    end;
  end;

  Result := Succeeded(LFactory.CreateDocumentPackageTargetForPrintJob(
    PWideChar(APrinterName), PWideChar(AJobName), LOutStream, nil, ATarget))
    and (ATarget <> nil);

  if not Result then
  begin
    TLog.Instance.Error(Format('인쇄 패키지 타깃 생성 실패 (프린터: %s)', [APrinterName]), 'PRINT');
  end;
end;

{$ENDREGION}

{$REGION 'TD2DPrinter'}

class function TD2DPrinter.IsAvailable: Boolean;
begin
  Result := False;

  if CreateD2DPrintDevice = nil then
  begin
    Exit;
  end;

  var LFactory: IPrintDocumentPackageTargetFactory;
  Result := Succeeded(CoCreateInstance(CLSID_PrintDocumentPackageTargetFactory, nil,
    CLSCTX_INPROC_SERVER, IPrintDocumentPackageTargetFactory, LFactory));
end;

{ Print/ExportToXps 공통 본체 — 타깃을 어떻게 만드느냐만 다르다. }
function RunPrintJob(const ADoc: IPrintable; const AOptions: TPrintOptions;
  const APrinterName, AFileName: string): Integer;
begin
  Result := 0;

  if not Assigned(ADoc) then
  begin
    Exit;
  end;

  var LDevice := CreateD2DPrintDevice;
  if LDevice = nil then
  begin
    Exit;
  end;

  var LJobName := AOptions.Title;
  if LJobName = '' then
  begin
    LJobName := 'Document';
  end;

  var LTarget: IPrintDocumentPackageTarget;
  if not CreatePackageTarget(APrinterName, LJobName, AFileName, LTarget) then
  begin
    Exit;
  end;

  var LProps: D2D1_PRINT_CONTROL_PROPERTIES;
  LProps.fontSubset := D2D1_PRINT_FONT_SUBSET_MODE_DEFAULT;
  LProps.rasterDPI := CRasterDPI;
  LProps.colorSpace := D2D1_COLOR_SPACE_SRGB;

  var LPrintControl: ID2D1PrintControl;
  if not Succeeded(LDevice.CreatePrintControl(PrintWicFactory, LTarget,
    @LProps, LPrintControl)) then
  begin
    TLog.Instance.Error('ID2D1PrintControl 생성 실패', 'PRINT');

    Exit;
  end;

  var LContext: ID2D1DeviceContext;
  if not Succeeded(LDevice.CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, LContext)) then
  begin
    TLog.Instance.Error('인쇄용 ID2D1DeviceContext 생성 실패', 'PRINT');

    Exit;
  end;

  { 주의: DPI 를 96 으로 고정한다 — 그러면 그리기 좌표가 그대로 DIP 이고, AddPage 에 넘기는
    페이지 크기와 단위가 일치한다. IPrintable 이 96DPI 논리 단위를 쓰기로 한 것이
    여기서 그대로 맞아떨어진다. }
  LContext.SetDpi(CLogicalPPI, CLogicalPPI);

  var LPage := TPrintJob.PageInfoFromPrinter(AOptions);
  var LCount := ADoc.PreparePrint(LPage);
  if LCount <= 0 then
  begin
    LPrintControl.Close;

    Exit;
  end;

  LPage.PageCount := LCount;

  // 범위·매수·한 부씩을 반영한 쪽 차례 — 래스터 경로와 같은 규칙(TPrintJob.PageSequence).
  var LSequence := TPrintJob.PageSequence(LCount, AOptions);

  var LCanvas := TD2DPrintCanvas.Create(LContext);
  try
    LCanvas.InkLevel := LPage.InkLevel;
    for var LSeq := 0 to High(LSequence) do
    begin
      var I := LSequence[LSeq];
      var LCommands: ID2D1CommandList;
      if not Succeeded(LContext.CreateCommandList(LCommands)) then
      begin
        TLog.Instance.Error(Format('%d 페이지 커맨드 리스트 생성 실패', [I]), 'PRINT');

        Break;
      end;

      LContext.SetTarget(LCommands);

      if LCanvas.BeginDraw then
      begin
        try
          { 종이는 흰색에서 시작한다 — 배경을 칠하지 않으면 뷰어마다 다르게 보인다. }
          LCanvas.Clear(TColorArgb.FromARGB($FF, $FF, $FF, $FF));

          LPage.PageIndex := I;
          ADoc.PrintPage(LCanvas, LPage);

          { 주의: 래스터 경로(Vcl.Printers)와 같이 문서 <b>뒤</b>에 워터마크를 얹는다 — 빠뜨리면 미리보기에 보이는 「미인증」·정책
            도장이 종이에는 찍히지 않아 출력 통제가 벡터 경로로 새어 나갔다. }
          LPage.Watermark.Draw(LCanvas, LPage.PageRect);
        finally
          LCanvas.EndDraw;
        end;
      end;

      { 주의: 타깃을 먼저 떼야 커맨드 리스트를 닫을 수 있다 — 컨텍스트가 붙잡고 있는 동안
        Close 는 실패한다. }
      LContext.SetTarget(nil);
      LCommands.Close;

      var LSize: D2D_SIZE_F;
      LSize.width := LPage.PageRect.Width;
      LSize.height := LPage.PageRect.Height;

      if not Succeeded(LPrintControl.AddPage(LCommands, LSize, nil)) then
      begin
        TLog.Instance.Error(Format('%d 페이지 추가 실패', [I]), 'PRINT');

        Break;
      end;

      Inc(Result);
    end;
  finally
    LCanvas.Free;
  end;

  if not Succeeded(LPrintControl.Close) then
  begin
    TLog.Instance.Error('인쇄 패키지 마무리(Close) 실패 — 출력이 불완전할 수 있다', 'PRINT');
  end;
end;

class function TD2DPrinter.Print(const ADoc: IPrintable;
  const AOptions: TPrintOptions; const APrinterName: string): Integer;
begin
  var LName := APrinterName;
  if LName = '' then
  begin
    try
      if Vcl.Printers.Printer.Printers.Count > 0 then
      begin
        LName := Vcl.Printers.Printer.Printers[Vcl.Printers.Printer.PrinterIndex];
      end;
    except
      { 프린터 목록 조회 실패 — 이름 없이 진행하면 아래에서 타깃 생성이 실패하고
        호출측이 래스터 경로로 되돌아갈 수 있다. }
    end;
  end;

  if LName = '' then
  begin
    TLog.Instance.Warn('기본 프린터를 찾을 수 없다 — 벡터 인쇄를 건너뛴다', 'PRINT');

    Exit(0);
  end;

  Result := RunPrintJob(ADoc, AOptions, LName, '');
end;

class function TD2DPrinter.ExportToXps(const ADoc: IPrintable;
  const AOptions: TPrintOptions; const AFileName: string): Integer;
begin
  { 파일로 뽑을 때도 프린터 이름은 필요하다 — 드라이버가 인쇄 티켓의 기본값을 준다.
    이름을 못 얻으면 빈 문자열로 두고 타깃 생성에 맡긴다. }
  var LName := '';
  try
    if Vcl.Printers.Printer.Printers.Count > 0 then
    begin
      LName := Vcl.Printers.Printer.Printers[Vcl.Printers.Printer.PrinterIndex];
    end;
  except
    { 위와 같은 이유로 무시한다. }
  end;

  Result := RunPrintJob(ADoc, AOptions, LName, AFileName);
end;

{$ENDREGION}

{$REGION 'TD2DPageRecorder'}

constructor TD2DPageRecorder.Create;
begin
  inherited Create;

  var LDevice := CreateD2DPrintDevice;
  if LDevice = nil then
  begin
    Exit;
  end;

  if not Succeeded(LDevice.CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, FContext)) then
  begin
    FContext := nil;

    Exit;
  end;

  { 주의: DPI 를 96 으로 고정한다 — 그리기 좌표가 그대로 IPrintable 의 논리 단위다(RunPrintJob 과 같다). }
  FContext.SetDpi(CLogicalPPI, CLogicalPPI);
  FCanvas := TD2DPrintCanvas.Create(FContext);
end;

destructor TD2DPageRecorder.Destroy;
begin
  FCanvas.Free;
  FContext := nil;

  inherited;
end;

function TD2DPageRecorder.IsReady: Boolean;
begin
  Result := (FContext <> nil) and (FCanvas <> nil);
end;

function TD2DPageRecorder.RecordPage(const ADoc: IPrintable; const APage: TPrintPageInfo): ID2D1CommandList;
begin
  Result := nil;

  if not IsReady or not Assigned(ADoc) then
  begin
    Exit;
  end;

  var LCommands: ID2D1CommandList;
  if not Succeeded(FContext.CreateCommandList(LCommands)) then
  begin
    Exit;
  end;

  FContext.SetTarget(LCommands);
  var LDrawn := False;
  try
    if FCanvas.BeginDraw then
    begin
      try
        ADoc.PrintPage(FCanvas, APage);

        { 주의: 문서 <b>뒤</b>에 얹는다 — 인쇄·미리보기와 같은 차례다. 빠뜨리면 도장이 이 길로만 사라진다. }
        APage.Watermark.Draw(FCanvas, APage.PageRect);
        LDrawn := True;
      finally
        FCanvas.EndDraw;
      end;
    end;
  finally
    { 주의: 타깃을 먼저 떼야 목록을 닫을 수 있다. }
    FContext.SetTarget(nil);
  end;

  if LDrawn and Succeeded(LCommands.Close) then
  begin
    Result := LCommands;
  end;
end;

{$ENDREGION}

{ TPrintJob 에 등록할 백엔드 진입점 — 시그니처를 맞추기 위한 얇은 껍데기다. }
function VectorPrintBackend(const ADoc: IPrintable;
  const AOptions: TPrintOptions): Integer;
begin
  Result := TD2DPrinter.Print(ADoc, AOptions);
end;


var
  PrintersResStrings: array[0..5] of TResStringItem;

initialization
  PrintersResStrings[0].Res := @SPrintPageRenderFailedBeginDrawRejected; PrintersResStrings[0].Name := 'SPrintPageRenderFailedBeginDrawRejected';
  PrintersResStrings[1].Res := @SPrintNoPermissionProviderUnverified; PrintersResStrings[1].Name := 'SPrintNoPermissionProviderUnverified';
  PrintersResStrings[2].Res := @SPrintPermissionDeniedFormat; PrintersResStrings[2].Name := 'SPrintPermissionDeniedFormat';
  PrintersResStrings[3].Res := @SPrintPermissionQueryFailedFormat; PrintersResStrings[3].Name := 'SPrintPermissionQueryFailedFormat';
  PrintersResStrings[4].Res := @SPrintPolicyWatermarkSetFormat; PrintersResStrings[4].Name := 'SPrintPolicyWatermarkSetFormat';
  PrintersResStrings[5].Res := @SPrintPolicyWatermarkOverridesJobFormat; PrintersResStrings[5].Name := 'SPrintPolicyWatermarkOverridesJobFormat';
  RegisterLangStrings('Vcl.Printers', PrintersResStrings);
  { Vcl.Printers }

  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(System.DllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);
  { 주의: 방향을 뒤집어 등록한다 — Vcl.Printers 가 이 유닛을 uses 하면 순환이 된다.
    이 유닛이 링크되기만 하면 라이브러리 전체의 인쇄가 벡터 우선이 된다. }
  TPrintJob.RegisterVectorBackend(VectorPrintBackend);
  FormPrintHook := PrintForm;


finalization
  { Vcl.Printers }

  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);
  TPrintJob.RegisterVectorBackend(nil);
  FormPrintHook := nil;

  { Vcl.Printers }

  FreeAndNil(ThePrinter);
  UnregisterLangStrings(PrintersResStrings);

end.
