unit Reporting.Engine;

{ A template and its data into pages: the bands walked, groups opened and closed, totals taken, texts laid out, pages
  broken. Every place is decided here; what draws the pages decides nothing. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Diagnostics,
  System.Generics.Collections,
  Reporting.Expressions,
  Reporting.Data,
  Reporting.Pictures,
  Reporting.Model,
  Reporting.Fonts,
  Reporting.TextLayout,
  Reporting.Html,
  Reporting.Pages,
  Reporting.Signature;
{$ENDREGION}

type
  EReportEngine = class(Exception);

  { A script that does not load, a function of it that raised, took too long or set what cannot be printed. Message has
    all of it; Problem what the script said }
  EReportScript = class(EReportEngine)
  private
    FProblem, FFunctionName, FBandName, FItemName: string;
    FLine, FColumn, FRow, FPage: Integer;
    procedure WriteMessage;
  public
    constructor Create(const AFunction, AProblem: string; ALine: Integer = 0; AColumn: Integer = 0);
    { the innermost place stays: a second call changes nothing }
    procedure Locate(const ABand, AItem: string; ARow, APage: Integer);
    property Problem: string read FProblem;
    property FunctionName: string read FFunctionName;
    { of the script, from 1; 0: not known }
    property Line: Integer read FLine;
    property Column: Integer read FColumn;
    property BandName: string read FBandName;
    property ItemName: string read FItemName;
    { from 1; 0: outside the rows, before the pages }
    property Row: Integer read FRow;
    property Page: Integer read FPage;
  end;

  { a name the application answers itself; AHandled False leaves it to the data }
  TReportValueEvent = procedure(ASender: TObject; const AName: string; var AValue: Variant; var AHandled: Boolean)
    of object;
  TReportBandEvent = procedure(ASender: TObject; ABand: TReportBand; var AAllowed: Boolean) of object;

  { The template's script as the engine sees it. This package has no script engine: what runs it is the
    application's (Reporting.Script, in reportscript: QuickJS) }
  TReportScript = class(TReportScriptProbe)
  public
    function Call(const AName: string; const AArguments: TArray<Variant>): Variant; virtual; abstract;
    { an event: the function is called with one object that has ANames as its properties and takes no other; the first
      AFixed of them cannot be set. AValues come back as the function left them }
    function CallWith(const AName: string; const ANames: TArray<string>; AFixed: Integer;
      var AValues: TArray<Variant>): Variant; virtual; abstract;
  end;

  { what a script asks }
  TReportScriptHost = class
  public
    { value("SUM(Amount)"): a report expression }
    function Value(const AExpression: string): Variant; virtual; abstract;
    { row.amount. False: there is no such field }
    function FindField(const AName: string; out AValue: Variant): Boolean; virtual; abstract;
    { params.closing }
    function FindParameter(const AName: string; out AValue: Variant): Boolean; virtual; abstract;
    { rows("sales"): a table, with every row of it; nil: there is none of that name }
    function FindRows(const AName: string): TReportTable; virtual;
    procedure Log(const AText: string); virtual; abstract;
  end;

  { TReportEngine.Cancel: no message is due }
  EReportCancelled = class(EAbort);

  { ASeed: where Math.random() begins, the same for each walk over a report's pages. AHost is the script's from then on,
    which frees it }
  TReportScriptFactory = function(const ASource: string; AHost: TReportScriptHost; ASeed: Cardinal): TReportScript;
  TReportLogEvent = procedure(ASender: TObject; const AText: string) of object;

  TReportBarcodeImage = record
    { the bars in modules, within Width x Height }
    Bars: TArray<TReportRect>;
    Width, Height: Double;
    { a square code keeps its shape }
    IsMatrix: Boolean;
    Error: string;
  end;
  { AWidth, AHeight: the room for it. A code whose rows can be long or short takes the shape that fills it }
  TReportBarcodeEncoder = function(const ASymbology, AText: string; AWidth, AHeight: Double): TReportBarcodeImage;

  { what a chart shows, its rows already totalled }
  TReportChartData = record
    Kind: TReportChartKind;
    Title: string;
    Categories: TArray<string>;
    Series: TArray<string>;
    { by series, then category; NaN: none }
    Values: TArray<TArray<Double>>;
    Stacked, ShowValues, ShowLegend: Boolean;
    Format: string;
    { by series, a pie's by category; as many as the template has }
    Colors: TArray<TReportColor>;
    FontName: string;
    FontSize: Double;
    { Fill 0: white }
    Color, Fill: TReportColor;
    { millimetres }
    Width, Height: Double;
  end;
  { a PNG }
  TReportChartDrawer = function(const AChart: TReportChartData): TBytes;

  { ASvg: TReportSvg.Text, into the whole of AWidth x AHeight millimetres. A PNG with a clear ground; nil: it cannot be
    read }
  TReportSvgDrawer = function(const ASvg: string; AWidth, AHeight: Double; ADpi: Integer): TBytes;

  { a seal; Picture: a scanned one, else its letters }
  TReportStampData = record
    Kind: TReportStampKind;
    Text, Title, FontName: string;
    Picture: TBytes;
    { 0: the scan's own, else a seal's red }
    Color: TReportColor;
    { millimetres: the whole picture, and in it the room around the seal }
    Width, Height, Margin: Double;
    Tilt: Double;
    Wear: Integer;
  end;
  { a PNG with a clear ground; nil: the scan cannot be read }
  TReportStampDrawer = function(const AStamp: TReportStampData): TBytes;

  { whose text an event is about }
  TEventText = record
    Element: TReportElement;
    Handler, Name, TypeName: string;
    { which of the element's: a cross table's cells are not in the template }
    Where: string;
    { what else is told of it, read-only }
    TellNames: TArray<string>;
    TellValues: TArray<Variant>;
    IsHtml, TagsInData: Boolean;
  end;

  TTextLook = record
    Face: TReportFace;
    FontName: string;
    FontSize: Double;
    Bold, Italic, Underline, Strikeout: Boolean;
    Color, Fill, FrameColor: TReportColor;
    Frame: TReportSides;
    FrameWidth: Double;
    FrameStyle: TReportLineStyle;
  end;

  { what an event changed of an item that is no text }
  TItemChange = record
    IsChanged: Boolean;
    Look: TTextLook;
    { a barcode's }
    Text: string;
    Checked: Boolean;
  end;

  { A table's cell before it is drawn: its box may still grow over the rows below or be cut by a page }
  TCellBox = record
    Item: TReportItem;
    Look: TTextLook;
    Layout: TReportTextLayout;
    HorzAlign: TReportHorzAlign;
    VertAlign: TReportVertAlign;
    Padding, Angle: Double;
    { over several rows: cut, each part says the text }
    Merged: Boolean;
    { of one that is made smaller where it does not fit: what to lay out again }
    Overflow: TReportOverflow;
    Source: string;
    IsHtml: Boolean;
    IsVertical: Boolean;
    Wrap: TReportWrap;
    LineSpacing: Double;
    { what a check box before the text takes }
    Indent: Double;
    { of a cell with Digits, on its first place: the whole text, for the signed code }
    SignText: string;
  end;

  { A mark on a band, with what it takes of the band's height: where a page may be cut }
  TBandMark = record
    Mark: TReportMark;
    Top, Bottom: Double;
    { a box or an upright line: may be cut in two }
    Divisible: Boolean;
    { an rmCell mark's: drawn into Mark.Bounds when the band goes on the page }
    Box: TArray<TCellBox>;
    { an rmImage mark's: drawn when the band goes on the page - a band is made to be measured, too }
    Chart: TArray<TReportChartData>;
    Stamp: TArray<TReportStampData>;
    { a link over its bounds; an rmCell mark without a cell is nothing else }
    Target: string;
  end;

  { rows of a table: a page cuts them between two rows, and their header comes again }
  TBandImage = class;

  TTableRun = class;

  TBandSpan = record
    First, Last: Double;
  end;

  TBandSection = record
    { of the HeaderHeight, PageRows are those of a page's own header }
    Top, HeaderHeight, PageRows, Bottom: Double;
    Header: TArray<TBandMark>;
    { the rows' ends }
    Breaks: TArray<Double>;
    { of the groups that are kept together }
    GroupEnds: TArray<Double>;
    { No break within one, if a page can hold it: a part of the merged cell there would be too low for its text }
    Held: TArray<TBandSpan>;
    { nil: the rest says nothing }
    Run: TTableRun;
    { the record its first break ends }
    FirstRecord: Integer;
    Left: Double;
    { where the page's footer goes, -1: it has it; where empty rows go }
    Slot, FillAt: Double;
    HiddenOn: TReportOutputs;
  end;

  TFormFrame = record
    Item: TReportFormItem;
    Document: TReportDocument;
    Names: TArray<string>;
    Values: TArray<Variant>;
  end;

  TBandImage = class
  public
    Height: Double;
    Marks: TList<TBandMark>;
    Sections: TArray<TBandSection>;
    Repeats: TDictionary<TReportItem, string>;
    constructor Create;
    destructor Destroy; override;
  end;

  TGroupSpan = record
    Header: TReportBand;
    Footer: TReportBand;
    First, Last: Integer;
    { kept together, and a page can hold it: nothing in it asks for a new page }
    IsWhole: Boolean;
  end;

  { A data band under way: its rows and the one being printed }
  TRowContext = class
  public
    Serial: Integer;
    { nil: a table walked for a total alone }
    Band: TReportBand;
    Table: TReportTable;
    Rows: TArray<Integer>;
    Current: Integer;
    Groups: TArray<TGroupSpan>;
    OpenGroups: Integer;
    { an empty row of a form }
    Blank: Boolean;
    HeaderShown: Boolean;
    { the rows of this page, and the last one on paper }
    PageFirst, PageLast, LastPrinted: Integer;

    { of a table with RowBy: where each of its printed rows begins in Rows. Its last group is the row }
    RowStarts: TArray<Integer>;
    { of a table with columns for the values of an expression: which value a row has, -1: none; how many there are;
      the one whose cell is written: its rows alone are there. -1: all }
    ColumnOf: TArray<Integer>;
    ColumnCount: Integer;
    ColumnNow: Integer;
    { where a running total ends while a row of several is written; -1: at the current one }
    RunTo: Integer;
    { of the printed rows }
    function RecordCount: Integer;
    function FirstOf(ARecord: Integer): Integer;
    function LastOf(ARecord: Integer): Integer;
  end;

  { a table's columns as they are printed: which of the template's, and of which value (-1: no value's) }
  TTableSlot = record
    Column, Value: Integer;
  end;

  { as many of them as stand side by side; Places by them, and the value each is of }
  TTableGrid = record
    Slots: TArray<TTableSlot>;
    Across: TArray<Double>;
    Places: TArray<TReportCellPlace>;
    Values: TArray<Integer>;
  end;

  { A table that has rows for each page, or a number of them on one: which of its rows are on a page is known when the
    page is cut, and then it writes these }
  TTableRun = class
  public
    Context: TRowContext;
    { those it stood in, and its own }
    Contexts: TArray<TRowContext>;
    PageBand: TReportBand;
    { with the empty ones }
    Records: Integer;
    HeaderHeight, FooterHeight, RecordHeight: Double;
    RowsPerPage: Integer;
    FillPage: Boolean;
    { the rows of a kind, each record AStretch higher }
    Write: TFunc<TReportRowKind, Double, TBandImage>;
    { what Write holds holds it too }
    Release: TProc;
    destructor Destroy; override;
  end;

  TTotalState = record
    Last: Integer;
    Count: Int64;
    Sum, Lowest, Highest: Variant;
  end;

  { what an event's function read that may be another thing when the band is printed than when it was measured }
  TEventRead = (erPage, erGroups, erPrinted);
  TEventReads = set of TEventRead;

  { An event's answer, kept: a band is made more than once (measured, made again on the next page), its functions are
    called once }
  TEventAnswer = record
    Given, Values: TArray<Variant>;
    Answer: Variant;
    { it holds while these are what they were }
    Reads: TEventReads;
    Page, Changes: Integer;
    Groups, Printed: string;
  end;

  TReportEngine = class(TReportScope)
  private
    FDocument: TReportDocument;
    FData: TReportData;
    FParameters: TDictionary<string, Variant>;
    FOnGetValue: TReportValueEvent;
    FOnBandPrint: TReportBandEvent;
    FScript: TReportScript;
    { of the form templates, opened when they are first asked; nil: the template has none }
    FFormScripts: TObjectDictionary<TReportDocument, TReportScript>;
    { by element and row (PlaceKey) }
    FAnswers: TDictionary<string, TEventAnswer>;
    { what log() wrote, of the last walk }
    FLog: TStringList;
    { milliseconds of this report's script, over all its walks }
    FScriptTime: Double;
    FScriptWatch: TStopwatch;
    FScriptDepth: Integer;
    FIsCancelled: Boolean;
    FShouldStop: TFunc<Boolean>;
    FRunScripts: Boolean;
    FOnScriptLog: TReportLogEvent;
    FReads: TEventReads;
    { how often an event ran that is there to change the script's own variables: OnStartPage, OnAfterPrint }
    FScriptChanges: Integer;

    FExpressions: TObjectDictionary<string, TReportExpression>;
    FTemplates: TObjectDictionary<string, TReportTextTemplate>;
    FConditions: TObjectDictionary<string, TReportStyle>;
    { related by RelateByLinks: for this run only }
    FByLinks: TList<TReportTable>;
    { the rows of a table by their link columns, by "table#1link" }
    FLinks: TObjectDictionary<string, TObjectDictionary<string, TList<Integer>>>;
    FTotals: TDictionary<string, TTotalState>;
    FRoots: TObjectDictionary<TReportBand, TRowContext>;
    FContexts: TArray<TRowContext>;
    FNextSerial: Integer;

    FPages: TReportPages;
    FPage: TReportPage;
    FPageWidth, FPageHeight: Double;
    FRow: Double;
    FTop, FBottom: Double;
    { where the page footers begin }
    FFooterTop: Double;
    { what the page printed of the items with SignAs }
    FSigned: TArray<TReportSignedField>;
    { what the page's number takes at its top }
    FSerialHeight: Double;
    { under the page's own headers; and what a new page would have under those that it repeats: see LookAhead }
    FPageTop: Double;
    FNextRoom: Double;
    FFooterHeight: Double;
    FColumn: Integer;
    FColumnHeight: Double;
    { A data band whose columns are filled downwards, while it prints; nil: none. Then the column at hand, where the
      columns begin on this page, the lowest that those before it came to, where the column's rows begin under the
      repeated headers, and FTop as it is for the first column }
    FDown: TReportBand;
    FDownColumn: Integer;
    FDownTop, FDownBottom, FDownStart, FDownPageTop: Double;
    FDownHasRow: Boolean;
    FPrinting: TReportBand;
    FRepeated: TDictionary<TReportItem, string>;
    FTotalPages: Integer;
    FTotalPagesUsed: Boolean;
    { among other reports (Reporting.Bundle) }
    FBundleTitle: string;
    FPagesBefore, FPagesOfAll: Integer;
    FCountsThrough: Boolean;
    FAsksBundle: Boolean;
    FStarted: TDateTime;
    FSeed: Cardinal;
    FSigningKey: TReportSigningKey;
    FDesigning: Boolean;
    FEventSender: TObject;
    FRole: TReportMarkRole;
    { a table's rows, as if a data band printed them }
    FTableBands: TObjectDictionary<TReportTableItem, TReportBand>;
    { the warnings of texts that were cut, of each item }
    FCuts: TDictionary<TReportItem, Integer>;
    FTableRuns: TObjectList<TTableRun>;
    { drawn already, by what they show: a second run for TotalPages, a header repeated }
    FCharts: TDictionary<string, TBytes>;
    { pictures that were of another kind, and the PNG of each; nil: not to be read }
    FConverted: TArray<TPair<TBytes, TBytes>>;
    { read last: a logo comes with every page or row }
    FSvgBytes: TBytes;
    FSvg: TReportSvg;
    { the forms being drawn, the innermost last: where their styles and files are, the names they were given }
    FForms: TArray<TFormFrame>;

    function PageNumber: Integer;
    function StyleOf(const AStyleName: string): TReportStyle;
    function BuildForm(AItem: TReportFormItem): TBandImage;
    function ExpressionOf(const ASource: string): TReportExpression;
    function TemplateOf(const ASource: string): TReportTextTemplate;
    function IsTrue(const ASource: string): Boolean;

    { rows }
    function NewContext(ABand: TReportBand; ATable: TReportTable): TRowContext;
    procedure Push(AContext: TRowContext);
    function TableOf(const ACaption: string; AElement: TReportElement = nil): TReportTable;
    function RootContext(ABand: TReportBand): TRowContext;
    function MainContext: TRowContext;
    function SelectRows(AContext: TRowContext; const ALink, AFilter, ASort: string): TArray<Integer>;
    function LinkedRows(ATable: TReportTable; const ALink: string): TArray<Integer>;
    procedure SortRows(AContext: TRowContext; const ASort: string);
    procedure FindGroups(AContext: TRowContext);
    function GroupEnd(AContext: TRowContext; ALevel, AFirst, ALast: Integer): Integer;
    function FieldOf(AContext: TRowContext; const AName: string; out AValue: Variant): Boolean;
    function BandOfField(const AName: string): TReportBand;
    { the rows of ATable under the row that is open: its own detail, or a detail's detail. False: not under any }
    function RowsUnderOpen(ATable: TReportTable; out ARows: TArray<Integer>): Boolean;
    { while the report runs: the tables that a link of the template alone puts under others, for the totals }
    procedure RelateByLinks;
    procedure RelateByLink(const ATable, ALink, AFilter: string; AHolder: TReportBand);
    { the data is the application's: it gets it back as it was }
    procedure ForgetLinks;
    { a table under an open row that has the field; nil }
    function DetailOfField(const AName: string): TReportTable;
    procedure Accumulate(AArgument: TReportNode; ATarget: TReportBand; AContext: TRowContext; AFirst, ALast: Integer;
      var ATotal: TTotalState);
    procedure FindRange(AContext: TRowContext; ATarget: TReportBand; const ARange: string; out AFirst, ALast: Integer);

    { a band's look }
    procedure ApplyStyle(var ALook: TTextLook; AStyle: TReportStyle);
    function DocumentLook: TTextLook;
    procedure ApplyConditions(var ALook: TTextLook; AConditions: TStrings);
    function LookOf(AItem: TReportItem): TTextLook;
    procedure AddBox(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect; const ALook: TTextLook);
    procedure AddLine(AImage: TBandImage; AItem: TReportItem; ALeft, ATop, ARight, ABottom: Double;
      const ALook: TTextLook);
    procedure AddTextGround(AImage: TBandImage; AItem: TReportItem; const AWhole, ALineBox: TReportRect; ALeft, AExtra: Double;
      const ALine: TReportTextLine; const ALook: TTextLook; AAngle: Double);
    function EvaluateHtml(const ASource, AFormat: string; AHideZero, ATagsInData: Boolean; out AValue: Variant;
      out AUsedFormat: string): string;
    function LayoutText(AIsHtml: Boolean; const ALook: TTextLook; const AText: string; ARoom: Double; AWrap: TReportWrap;
      ALineSpacing: Double; out AParts: TArray<TReportCellPart>; AScale: Double = 1;
      AVertical: Boolean = False): TReportTextLayout;
    { ABox.Layout and its look made smaller until they fit in ABounds; False: they stay as they are }
    function ShrinkText(var ABox: TCellBox; const ABounds: TReportRect; out AParts: TArray<TReportCellPart>): Boolean;
    { some of a text is not printed }
    procedure NoteCut(AItem: TReportItem; const ALayout: TReportTextLayout);
    { a field of a row above this one by its relations, where no row being printed has it }
    function FindMaster(const AName: string; out AValue: Variant): Boolean;
    function LayoutOf(AItem: TReportTextItem; const ALook: TTextLook; const AText: string; ARoom: Double;
      out AParts: TArray<TReportCellPart>): TReportTextLayout;
    procedure AddTextLines(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect; const ALook: TTextLook;
      const ALayout: TReportTextLayout; AHorzAlign: TReportHorzAlign; AVertAlign: TReportVertAlign; APadding: Double;
      AAngle: Double = 0);
    procedure AddCaption(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect; const AText: string);
    procedure AddShape(AImage: TBandImage; AItem: TReportShapeItem; const ABounds: TReportRect;
      const AChange: TItemChange);
    function UsualPictureOf(const ABytes: TBytes): TBytes;
    function SvgOf(const ABytes: TBytes; out ASvg: TReportSvg): Boolean;
    function SvgPicture(const ASvg: TReportSvg; const AName: string; AWidth, AHeight: Double): TBytes;
    procedure AddImage(AImage: TBandImage; AItem: TReportImageItem; const ABounds: TReportRect);
    { a cell of Digits places; False: the text has more characters than places, or it is no single line }
    function AddDigits(AImage: TBandImage; AItem: TReportItem; ACell: TReportTableCell; const ABounds: TReportRect;
      const ALook: TTextLook; const AText, ASignAs: string; AMerged: Boolean): Boolean;
    procedure NoteSigned(const AName, AText: string);
    function SignatureRoom: TReportRect;
    { the report's number at the top of the page; the height it takes, also of a page without one }
    function AddSerial: Double;
    { AError says why there is none }
    function EncodeCode(const ASymbology, AText: string; const ABounds: TReportRect; out AError: string): TReportBarcodeImage;
    { in the middle of its room; gives back the width of a module }
    function PlaceCode(AImage: TBandImage; AItem: TReportItem; const ACode: TReportBarcodeImage;
      const ABounds: TReportRect; AColor: TReportColor): Double;
    procedure AddSignature;
    procedure AddBarcode(AImage: TBandImage; AItem: TReportBarcodeItem; const ABounds: TReportRect;
      const AChange: TItemChange);
    procedure AddCheck(AImage: TBandImage; AItem: TReportCheckItem; const ABounds: TReportRect;
      const AChange: TItemChange);
    procedure AddChart(AImage: TBandImage; AItem: TReportChartItem; const ABounds: TReportRect);
    function ChartPicture(const AChart: TReportChartData): Integer;
    procedure AddStamp(AImage: TBandImage; AItem: TReportStampItem; const ABounds: TReportRect);
    function StampPicture(const AStamp: TReportStampData): Integer;
    procedure ReadChart(AItem: TReportChartItem; var AChart: TReportChartData);
    function BuildCrossTab(AItem: TReportCrossTabItem): TBandImage;
    { as large as it is in its cell }
    function CheckSide(ACell: TReportTableCell; const ALook: TTextLook; AHasText: Boolean): Double;
    { on the cell just added to AImage, its last mark }
    procedure AddCellItem(AImage: TBandImage; ATable: TReportTableItem; ACell: TReportTableCell; const AArea: TReportRect;
      const ALook: TTextLook; const ALayout: TReportTextLayout; AAlign: TReportHorzAlign; const AText: string;
      AIndent: Double; const AChange: TItemChange);
    function IsChecked(AItem: TReportCheckItem; const AChange: TItemChange): Boolean;
    function BuildTable(AItem: TReportTableItem): TBandImage;
    procedure BuildGrid(AInto: TBandImage; AItem: TReportTableItem; const AGrid: TTableGrid);
    { the table's rows, the last context then }
    function OpenTable(AItem: TReportTableItem): TRowContext;
    procedure JoinRows(AContext: TRowContext; const ARowBy: string);
    procedure FindColumns(AContext: TRowContext; const ARepeatBy, ARepeatSort: string);
    { for a cell of a value's column: AContext at the first of its rows, and blank where it has none }
    procedure PickColumn(AContext: TRowContext; AValue, ACurrent: Integer; ABlank: Boolean);
    function EvaluateText(const ASource, AFormat: string; AHideZero: Boolean; out AValue: Variant;
      out AUsedFormat: string): string;
    procedure AddCell(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect; const ALook: TTextLook;
      const ALayout: TReportTextLayout; const AText, AFormat: string; const AValue: Variant;
      AHorzAlign: TReportHorzAlign; AVertAlign: TReportVertAlign; APadding, AAngle: Double; AWrap: Boolean;
      ADrawn: Boolean = False);
    { AIsInCell: what stands in a table's cell, no band of the report }
    function BuildBand(ABand: TReportBand; AWidth: Double; AIsInCell: Boolean = False): TBandImage;
    function BandHeight(ABand: TReportBand): Double;

    { pages }
    function ContentWidth: Double;
    function ColumnWidth(ABand: TReportBand): Double;
    { where content begins across the page, and how wide it is: a column while columns are filled downwards }
    function FlowLeft: Double;
    function FlowWidth: Double;
    function IsAcross(ABand: TReportBand): Boolean;
    procedure BeginColumns;
    procedure OpenColumns;
    { to the next column; from the last one, or from one that has nothing yet, to the next page }
    procedure MoveOn;
    procedure NextColumn;
    procedure EndColumns;
    function SummaryHeight: Double;
    { Moves on when ANeeded has no room here and has it after. AIsLast: the rows end with what is needed, so the
      summary has to have room under the columns too }
    procedure MakeRoom(ANeeded: Double; AIsLast: Boolean);
    { columns filled downwards, and no rows come after those of AContext up to ALast: here or above }
    function EndsColumns(AContext: TRowContext; ALast: Integer): Boolean;
    procedure StartPage;
    procedure EndPage;
    procedure NewPage;
    { What may not be parted at the end of a page. Each is the height that has to be there, ABefore of it taken
      already; what would not fit on a page of its own is not asked for }
    function PageRoom: Double;
    function HasFixedHeight(ABand: TReportBand): Boolean;
    procedure LookAhead;
    function LeadHeight(ABand: TReportBand; ABefore: Double; out AIsPart: Boolean): Double;
    function LineHeight(AContext: TRowContext; ALast: Integer): Double;
    function ClosingHeight(ABefore: Double; ALevel: Integer; AIsFilled: Boolean): Double;
    function RowNeed(AContext: TRowContext; ABefore: Double): Double;
    function StartNeed(AContext: TRowContext; ABefore: Double): Double;
    function DataNeed(ABand: TReportBand; ABefore: Double): Double;
    function IsPlaced(AContext: TRowContext): Boolean;
    function SurelyFits(AContext: TRowContext): Boolean;
    procedure KeepRow(AContext: TRowContext);
    procedure FlushColumns;
    function AtTop: Boolean;
    { AtTop, and no column of this page is before this one }
    function AtPageTop: Boolean;
    procedure Emit(AImage: TBandImage; ALeft, ATop: Double);
    { a table's rows for a page that has its records AFirst..ALast; put into AInto at ATop }
    procedure AddTableRows(AInto: TBandImage; const ASection: TBandSection; AKind: TReportRowKind; AFirst, ALast: Integer;
      ATop: Double; AStretch: Double = 0);
    { the page's footer of the tables that end on AImage }
    procedure FinishTables(AImage: TBandImage);
    { empty rows for the tables that fill their last page }
    procedure FillTables(AImage: TBandImage; ARoom: Double);
    function NeedsCut(AImage: TBandImage; ARoom: Double): Boolean;
    function Cut(AImage: TBandImage; ARoom: Double): TBandImage;
    function NewScript(ADocument: TReportDocument): TReportScript;
    procedure OpenScript;
    function FormScript(ADocument: TReportDocument): TReportScript;
    { an event of the template: False when the handler is empty or the report is only being designed; a name the
      script does not have is an error. A form's events are functions of the form's own script }
    function Fire(const AHandler: string; const ANames: TArray<string>; AFixed: Integer; var AValues: TArray<Variant>;
      out AAnswer: Variant): Boolean;
    { Fire, or the answer there is for this element on this row. AIsPlain: called with the values as its arguments,
      not with an object }
    function Ask(AElement: TReportElement; const AHandler: string; const ANames: TArray<string>; AFixed: Integer;
      var AValues: TArray<Variant>; out AAnswer: Variant; AIsPlain: Boolean = False;
      const AWhere: string = ''): Boolean;
    { the event's place in a script's error }
    procedure Locate(AError: EReportScript; ABand: TReportBand; AItem: TReportItem);
    function CurrentRow: Integer;
    procedure WriteLog(const AText: string);
    procedure SendLog;
    { a script read a number that has more digits than it can hold }
    function NoteInexact(const AName: string; const AValue: Variant): Boolean;
    function FindField(const AName: string; out AValue: Variant): Boolean;
    function FindGiven(const AName: string; out AValue: Variant): Boolean;
    function FindOutside(const AName: string; out AValue: Variant): Boolean;
    function PlaceKey(AElement: TReportElement): string;
    function GroupsNow: string;
    function PrintedNow: string;
    { a row of the outermost band is on paper: its answers are not asked for again }
    procedure ForgetAnswers(AContext: TRowContext);
    procedure ItemBeforePrint(AItem: TReportItem; var AShown: Boolean; out AChange: TItemChange);
    function CallScript(AScript: TReportScript; const AName: string; const AArguments: TArray<Variant>): Variant;
    procedure EnterScript;
    procedure LeaveScript;
    procedure CheckStop;
    procedure TextBeforePrint(const ASubject: TEventText; var AShown: Boolean; var AText: string; var AValue: Variant;
      var AFormat: string; var ALook: TTextLook; var AAlign: TReportHorzAlign);
    { the item an error names by a text: a table's cell }
    procedure LocateAt(AError: EReportScript; ABand: TReportBand; const AItem: string);
    { by the template: VisibleIf, onBand, the band's event. Measured and printed alike }
    function Shown(ABand: TReportBand): Boolean;
    { and by the application (OnBandPrint), asked only when the band is printed }
    function Allowed(ABand: TReportBand): Boolean;
    procedure AfterPrint(ABand: TReportBand; AIsRepeated: Boolean = False);
    procedure NoteOutline(ABand: TReportBand);
    procedure PrintBand(ABand: TReportBand);
    procedure PrintRow(AContext: TRowContext);
    procedure PrintSpan(AContext: TRowContext; ALevel, AFirst, ALast: Integer);
    procedure PrintBlankRows(AContext: TRowContext);
    procedure PrintData(ABand: TReportBand);
    procedure RepeatHeaders;
    function MeasureSpan(AContext: TRowContext; ALevel, AFirst, ALast: Integer): Double;
    function MeasureData(ABand: TReportBand): Double;
    procedure Walk;
    procedure DesignBand(ABand: TReportBand);
  public
    constructor Create(ADocument: TReportDocument; AData: TReportData);
    destructor Destroy; override;
    { the caller frees the pages; AFonts stays its owner's (many runs with the same faces), nil: the pages' own }
    function Run(AFonts: TReportFonts = nil): TReportPages;
    { the bands as designed, a page each, in VisitBands' order: the texts as written, nothing evaluated, no data }
    function RunDesign(AFonts: TReportFonts = nil): TReportPages;
    procedure SetParameter(const AName: string; const AValue: Variant);
    function FindValue(const AName: string; out AValue: Variant): Boolean; override;
    function Aggregate(ANode: TReportNode; AKind: TReportAggregate; AArgument: TReportNode; const ARange: string): Variant;
      override;
    function CallFunction(const AName: string; const AArguments: TArray<Variant>; out AValue: Variant): Boolean; override;
    property OnGetValue: TReportValueEvent read FOnGetValue write FOnGetValue;
    property OnBandPrint: TReportBandEvent read FOnBandPrint write FOnBandPrint;
    { from another thread, or from an event of the engine: Run stops at the next band with EReportCancelled. An engine
      that was cancelled stays so }
    procedure Cancel;
    { asked before every band; True stops the report as Cancel does }
    property ShouldStop: TFunc<Boolean> read FShouldStop write FShouldStop;
    { False: a template with a script, or a form with one, is an error and not run }
    property RunScripts: Boolean read FRunScripts write FRunScripts;
    { what the script's log() wrote, a line each, when the report is made or has failed }
    property OnScriptLog: TReportLogEvent read FOnScriptLog write FOnScriptLog;
    { what the events get as their sender: the component over the engine }
    property EventSender: TObject read FEventSender write FEventSender;
    { what signs the pages of a template with SignatureCode; the caller's. Without it such a report does not run: a
      document that should be signed never goes out unsigned }
    property SigningKey: TReportSigningKey read FSigningKey write FSigningKey;
    { one of several reports (Reporting.Bundle): the pages of those before it, and of all of them; 0: it stands alone.
      The template has them as BundlePage, BundlePages and BundleTitle, and with CountsThrough as Page and TotalPages }
    property BundleTitle: string read FBundleTitle write FBundleTitle;
    property PagesBefore: Integer read FPagesBefore write FPagesBefore;
    property PagesOfAll: Integer read FPagesOfAll write FPagesOfAll;
    property CountsThrough: Boolean read FCountsThrough write FCountsThrough;
    { Run read a number that changes with the other reports }
    property AsksBundle: Boolean read FAsksBundle;
  end;

var
  { set by the unit that has the barcode library (Vcl.Report); nil: a barcode is left out with a warning }
  ReportBarcodeEncoder: TReportBarcodeEncoder;
  { nil: Vcl.Report.Chart is not in the program, charts are left out }
  ReportChartDrawer: TReportChartDrawer;
  { nil: Vcl.Report.Stamp is not in the program, seals are left out }
  ReportStampDrawer: TReportStampDrawer;
  { nil: Vcl.Report.Svg is not in the program, SVG pictures are left out }
  ReportSvgDrawer: TReportSvgDrawer;
  { nil: Reporting.Script is not in the program, and a template with a script does not run }
  { milliseconds the scripts of one report may take together; 0: no limit. For a server that prints templates others
    wrote. One call has a limit of its own (ReportScriptTimeLimit) }
  ReportScriptTotalLimit: Cardinal = 0;
  ReportScriptFactory: TReportScriptFactory;

{ width and height in pixels from the picture's own header: PNG, JPEG, GIF, BMP }
function ReportImageSize(const ABytes: TBytes; out AWidth, AHeight: Integer): Boolean;

{ the warning of a report whose font is not on this machine }
function ReportFontReplaced(AFonts: TReportFonts; const AFamily: string): string;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Variants,
  System.Math,
  System.TypInfo,
  System.IOUtils,
  System.ImageFiles,
  System.Generics.Defaults,
  Reporting.Numbers;
{$ENDREGION}

resourcestring
  SReportNoSuchTable = '리포트 데이터에 표가 없습니다: %s';
  SReportTableNotSet = '데이터 표를 정하지 않았습니다(Table 속성): %s';
  SReportNoSuchRange = '집계 범위를 알 수 없습니다: %s';
  SReportNoRoom = '쪽에 내용을 둘 자리가 없습니다. 여백, 머리글, 바닥글의 높이를 확인하십시오';
  SReportNoScript = '리포트에 스크립트가 있지만 이 프로그램에는 스크립트 엔진이 없습니다';
  SReportNoHandler = '스크립트에 %s 함수가 없습니다';
  SReportScriptsOff = '이 프로그램은 스크립트가 있는 템플릿을 실행하지 않습니다';
  SReportCancelled = '리포트를 취소했습니다';
  SReportScriptTooLong = '리포트의 스크립트가 모두 합쳐 %d밀리초를 넘어 멈췄습니다';
  SReportScriptFailed = '리포트 스크립트: %s';
  SReportBadScriptValue = '%s에 넣을 수 없는 값입니다: %s';
  SReportAtLine = '스크립트 %d번째 줄';
  SReportAtBand = '밴드 %s';
  SReportAtItem = '항목 %s';
  SReportAtRow = '%d번째 행';
  SReportAtPage = '%d쪽';
  SReportTextCut = '%s: 글이 자리보다 길어 잘렸습니다: %s';
  SReportMoreCut = '%s: 잘린 글이 더 있습니다';
  SReportSeveralMasters = '%s: 이 행이 딸린 %s 의 행이 여럿이라 값을 정할 수 없습니다';
  SReportInexact = '%s: 자릿수가 많아 스크립트에서는 끝자리가 달라질 수 있습니다. 계산은 value("식")으로 하십시오';
  SReportLogCut = '기록이 %d줄을 넘어 나머지는 버렸습니다';
  SReportItemError = '%s: %s';
  SReportFormDepth = '템플릿이 템플릿을 너무 깊이 부릅니다: %s';
  SReportFontReplaced = '글꼴 "%s" 이(가) 없거나 TrueType 이 아니어서 "%s" 으로 바꾸었습니다';
  SReportImageBad = '그림을 읽을 수 없습니다: %s';
  SReportNoStamps = '도장을 그리는 라이브러리가 연결되지 않아 도장을 찍지 않았습니다';
  SReportNoSvg = 'SVG를 그리는 라이브러리가 연결되지 않아 그림을 그리지 않았습니다: %s';
  SReportSvgMissing = '%s: SVG에 그릴 수 없는 요소가 있습니다: %s';
  SReportNoCharts = '차트 라이브러리가 연결되지 않아 차트를 그리지 않았습니다';
  SReportNoSigningKey = '서명할 키가 없습니다(SigningKey)';
  SReportSmallCode = '%s: 코드의 한 칸이 %.2f mm 여서 읽히지 않을 수 있습니다. %.0f mm 이상으로 키우거나 넣을 값을 줄이십시오';
  SReportNoBarcodes = '바코드 라이브러리가 연결되지 않아 바코드를 그리지 않았습니다';

const
  Tolerance = 0.01;
  { millimetres: three dots of a printer of 300 an inch, about the least a telephone reads }
  SmallestModule = 0.25;
  { of a page's signed code, millimetres: a QR code's side, a PDF417's height, and the empty paper before it }
  SquareSide = 30;
  StripHeight = 14;
  CodeGap = 3;
  TotalKinds: array[TReportTotalKind] of TReportAggregate = (raSum, raAvg, raMin, raMax, raCount);

{$REGION 'helpers'}
function ReportFontReplaced(AFonts: TReportFonts; const AFamily: string): string;
begin
  Result := SRes(@SReportFontReplaced, [AFamily, AFonts.Fallback]);
end;

function ReportImageSize(const ABytes: TBytes; out AWidth, AHeight: Integer): Boolean;

  function Big(AOffset: Integer): Integer;
  begin
    Result := if AOffset + 1 < Length(ABytes) then (ABytes[AOffset] shl 8) or ABytes[AOffset + 1] else 0;
  end;

  function Small(AOffset: Integer): Integer;
  begin
    Result := if AOffset + 1 < Length(ABytes) then (ABytes[AOffset + 1] shl 8) or ABytes[AOffset] else 0;
  end;

begin
  AWidth := 0;
  AHeight := 0;
  if Length(ABytes) < 26 then
    Exit(False);

  var Kind := ImageFileKindOf(ABytes);
  if Kind = ikPng then
  begin
    AWidth := (Big(16) shl 16) or Big(18);
    AHeight := (Big(20) shl 16) or Big(22);
  end
  else if Kind = ikGif then
  begin
    AWidth := Small(6);
    AHeight := Small(8);
  end
  else if Kind = ikBmp then
  begin
    AWidth := Small(18) or (Small(20) shl 16);
    AHeight := Abs(Small(22) or (Small(24) shl 16));
  end
  else if Kind = ikJpeg then
  begin
    var Place := 2;
    while Place + 9 < Length(ABytes) do
    begin
      if ABytes[Place] <> $FF then
        Exit(False);
      var Marker := ABytes[Place + 1];
      if (Marker in [$C0..$CF]) and not (Marker in [$C4, $C8, $CC]) then
      begin
        AHeight := Big(Place + 5);
        AWidth := Big(Place + 7);
        Break;
      end;
      Inc(Place, 2 + Big(Place + 2));
    end;
  end;
  Result := (AWidth > 0) and (AHeight > 0);
end;

{ at the commas outside brackets and quotes }
function SplitList(const AText: string): TArray<string>;
begin
  Result := nil;
  var Depth := 0;
  var Quote := #0;
  var Start := 1;
  for var I := 1 to Length(AText) + 1 do
  begin
    if (I > Length(AText)) or ((AText[I] = ',') and (Depth = 0) and (Quote = #0)) then
    begin
      var Piece := Trim(Copy(AText, Start, I - Start));
      if Piece <> '' then
        Result := Result + [Piece];
      Start := I + 1;
    end
    else if Quote <> #0 then
    begin
      if AText[I] = Quote then
        Quote := #0;
    end
    else if (AText[I] = '''') or (AText[I] = '"') then
      Quote := AText[I]
    else if AText[I] = '(' then
      Inc(Depth)
    else if AText[I] = ')' then
      Dec(Depth);
  end;
end;

function IsInside(ABand, AAncestor: TReportBand): Boolean;
begin
  while ABand <> nil do
  begin
    if ABand = AAncestor then
      Exit(True);
    ABand := ABand.Parent;
  end;
  Result := False;
end;

procedure AddToTotal(var ATotal: TTotalState; const AValue: Variant; ACounted: Boolean);
begin
  if not ACounted then
    Exit;
  Inc(ATotal.Count);
  if ReportValueIsNull(AValue) then
    Exit;

  if ReportValueIsNull(ATotal.Lowest) or (CompareReportValues(AValue, ATotal.Lowest) < 0) then
    ATotal.Lowest := AValue;
  if ReportValueIsNull(ATotal.Highest) or (CompareReportValues(AValue, ATotal.Highest) > 0) then
    ATotal.Highest := AValue;
end;

function TotalOf(const ATotal: TTotalState; AKind: TReportAggregate): Variant;
begin
  case AKind of
    raSum: Result := ATotal.Sum;
    raAvg: Result := if ATotal.Count = 0 then Null else ReportDivided(ATotal.Sum, ATotal.Count);
    raMin: Result := ATotal.Lowest;
    raMax: Result := ATotal.Highest;
  else
    Result := ATotal.Count;
  end;
end;

procedure ClearTotal(out ATotal: TTotalState);
begin
  ATotal.Last := -1;
  ATotal.Count := 0;
  ATotal.Sum := Int64(0);
  ATotal.Lowest := Null;
  ATotal.Highest := Null;
end;

constructor TBandImage.Create;
begin
  inherited Create;
  Marks := TList<TBandMark>.Create;
  Repeats := TDictionary<TReportItem, string>.Create;
end;

destructor TBandImage.Destroy;
begin
  Repeats.Free;
  Marks.Free;
  inherited;
end;
{$ENDREGION}

{$REGION 'scripts'}
constructor EReportScript.Create(const AFunction, AProblem: string; ALine, AColumn: Integer);
begin
  inherited Create('');
  FFunctionName := AFunction;
  FProblem := AProblem;
  FLine := ALine;
  FColumn := AColumn;
  WriteMessage;
end;

procedure EReportScript.WriteMessage;
begin
  var Places: TArray<string> := nil;
  if FLine > 0 then
    Places := Places + [SRes(@SReportAtLine, [FLine])];
  if FBandName <> '' then
    Places := Places + [SRes(@SReportAtBand, [FBandName])];
  if FItemName <> '' then
    Places := Places + [SRes(@SReportAtItem, [FItemName])];
  if FRow > 0 then
    Places := Places + [SRes(@SReportAtRow, [FRow])];
  if FPage > 0 then
    Places := Places + [SRes(@SReportAtPage, [FPage])];

  var Said := if FFunctionName = '' then FProblem else FFunctionName + '(): ' + FProblem;
  Message := SRes(@SReportScriptFailed, [Said + (if Places = nil then '' else ' (' + string.Join(', ', Places) + ')')]);
end;

procedure EReportScript.Locate(const ABand, AItem: string; ARow, APage: Integer);
begin
  if FBandName <> '' then
    Exit;
  FBandName := ABand;
  FItemName := AItem;
  FRow := ARow;
  FPage := APage;
  WriteMessage;
end;

type
  TEngineHost = class(TReportScriptHost)
  private
    FEngine: TReportEngine;
  public
    constructor Create(AEngine: TReportEngine);
    function Value(const AExpression: string): Variant; override;
    function FindField(const AName: string; out AValue: Variant): Boolean; override;
    function FindParameter(const AName: string; out AValue: Variant): Boolean; override;
    function FindRows(const AName: string): TReportTable; override;
    procedure Log(const AText: string); override;
  end;

function TReportScriptHost.FindRows(const AName: string): TReportTable;
begin
  Result := nil;
end;

function TEngineHost.FindRows(const AName: string): TReportTable;
begin
  Result := FEngine.FData.FindTable(AName);
  if Result = nil then
    Exit;
  for var Column := 0 to Result.Columns.Count - 1 do
    for var Row := 0 to Result.RowCount - 1 do
      { said once: the first is enough }
      if FEngine.NoteInexact(Result.Columns[Column], Result[Row, Column]) then
        Break;
end;

constructor TEngineHost.Create(AEngine: TReportEngine);
begin
  inherited Create;
  FEngine := AEngine;
end;

function TEngineHost.Value(const AExpression: string): Variant;
begin
  Result := FEngine.ExpressionOf(AExpression).Evaluate(FEngine);
  FEngine.NoteInexact(AExpression, Result);
end;

function TEngineHost.FindField(const AName: string; out AValue: Variant): Boolean;
begin
  Result := FEngine.FindField(AName, AValue);
  if Result then
    FEngine.NoteInexact(AName, AValue);
end;

function TEngineHost.FindParameter(const AName: string; out AValue: Variant): Boolean;
begin
  Result := FEngine.FParameters.TryGetValue(LowerCase(AName), AValue) or
    FEngine.FData.Values.TryGetValue(LowerCase(AName), AValue);
  if Result then
    FEngine.NoteInexact(AName, AValue);
end;

procedure TEngineHost.Log(const AText: string);
begin
  FEngine.WriteLog(AText);
end;

function TReportEngine.CurrentRow: Integer;
begin
  Result := if FContexts = nil then 0 else FContexts[High(FContexts)].Current + 1;
end;

procedure TReportEngine.LocateAt(AError: EReportScript; ABand: TReportBand; const AItem: string);
begin
  var Band := if ABand = nil then '' else if ABand.Name <> '' then ABand.Name else BandKindName(ABand.Kind);
  AError.Locate(Band, AItem, CurrentRow, FPages.Count);
end;

procedure TReportEngine.Locate(AError: EReportScript; ABand: TReportBand; AItem: TReportItem);
begin
  LocateAt(AError, ABand, if AItem = nil then '' else if AItem.Name <> '' then AItem.Name else AItem.TypeName);
end;

procedure TReportEngine.WriteLog(const AText: string);
const
  MostLines = 10000;
begin
  if FLog.Count > MostLines then
    Exit;
  if FLog.Count = MostLines then
  begin
    FLog.Add(SRes(@SReportLogCut, [MostLines]));
    Exit;
  end;

  var Place := '';
  if FPrinting <> nil then
  begin
    Place := SRes(@SReportAtBand, [if FPrinting.Name <> '' then FPrinting.Name else BandKindName(FPrinting.Kind)]);
    if CurrentRow > 0 then
      Place := Place + ', ' + SRes(@SReportAtRow, [CurrentRow]);
    Place := Place + ': ';
  end;
  FLog.Add(Place + AText);
end;

function TReportEngine.NoteInexact(const AName: string; const AValue: Variant): Boolean;
begin
  Result := ReportValueIsLong(AValue);
  if Result then
    FPages.Warnings.Add(SRes(@SReportInexact, [AName]));
end;
{$ENDREGION}

{$REGION 'life'}
constructor TReportEngine.Create(ADocument: TReportDocument; AData: TReportData);
begin
  inherited Create;
  FEventSender := Self;
  FDocument := ADocument;
  FData := AData;
  FParameters := TDictionary<string, Variant>.Create;
  FExpressions := TObjectDictionary<string, TReportExpression>.Create([doOwnsValues]);
  FTemplates := TObjectDictionary<string, TReportTextTemplate>.Create([doOwnsValues]);
  FConditions := TObjectDictionary<string, TReportStyle>.Create([doOwnsValues]);
  FByLinks := TList<TReportTable>.Create;
  FLinks := TObjectDictionary<string, TObjectDictionary<string, TList<Integer>>>.Create([doOwnsValues]);
  FTotals := TDictionary<string, TTotalState>.Create;
  FRoots := TObjectDictionary<TReportBand, TRowContext>.Create([doOwnsValues]);
  FRepeated := TDictionary<TReportItem, string>.Create;
  FTableBands := TObjectDictionary<TReportTableItem, TReportBand>.Create([doOwnsValues]);
  FCuts := TDictionary<TReportItem, Integer>.Create;
  FTableRuns := TObjectList<TTableRun>.Create;
  FCharts := TDictionary<string, TBytes>.Create;
  FFormScripts := TObjectDictionary<TReportDocument, TReportScript>.Create([doOwnsValues]);
  FAnswers := TDictionary<string, TEventAnswer>.Create;
  FLog := TStringList.Create;
  FRunScripts := True;
  for var Parameter in ADocument.Parameters do
    FParameters.AddOrSetValue(LowerCase(Parameter.Name), ReportParameterValue(Parameter.Value));
end;

destructor TReportEngine.Destroy;
begin
  FLog.Free;
  FAnswers.Free;
  FFormScripts.Free;
  FScript.Free;
  FCharts.Free;
  FTableRuns.Free;
  FTableBands.Free;
  FCuts.Free;
  FRepeated.Free;
  FRoots.Free;
  FTotals.Free;
  FLinks.Free;
  FByLinks.Free;
  FConditions.Free;
  FTemplates.Free;
  FExpressions.Free;
  FParameters.Free;
  inherited;
end;

procedure TReportEngine.SetParameter(const AName: string; const AValue: Variant);
begin
  FParameters.AddOrSetValue(LowerCase(AName), AValue);
end;

function TReportEngine.ExpressionOf(const ASource: string): TReportExpression;
begin
  if not FExpressions.TryGetValue(ASource, Result) then
  begin
    Result := TReportExpression.Create(ASource);
    FExpressions.Add(ASource, Result);
  end;
end;

function TReportEngine.TemplateOf(const ASource: string): TReportTextTemplate;
begin
  if not FTemplates.TryGetValue(ASource, Result) then
  begin
    Result := TReportTextTemplate.Create(ASource);
    FTemplates.Add(ASource, Result);
  end;
end;

function TReportEngine.IsTrue(const ASource: string): Boolean;
begin
  Result := FDesigning or (ASource = '') or ReportValueIsTrue(ExpressionOf(ASource).Evaluate(Self));
end;
{$ENDREGION}

{$REGION 'rows'}
function TReportEngine.NewContext(ABand: TReportBand; ATable: TReportTable): TRowContext;
begin
  Result := TRowContext.Create;
  Inc(FNextSerial);
  Result.Serial := FNextSerial;
  Result.Band := ABand;
  Result.Table := ATable;
  Result.PageFirst := -1;
  Result.PageLast := -1;
  Result.LastPrinted := -1;
  Result.ColumnNow := -1;
  Result.RunTo := -1;
end;

procedure TReportEngine.Push(AContext: TRowContext);
begin
  FContexts := FContexts + [AContext];
end;

function TReportEngine.TableOf(const ACaption: string; AElement: TReportElement): TReportTable;
begin
  { no table was named: said with the band or item that wants one, not as a table without a name }
  if Trim(ACaption) = '' then
    raise EReportEngine.CreateFmt(SRes(@SReportTableNotSet), [if AElement <> nil then AElement.Name else '']);
  Result := FData.FindTable(ACaption);
  if Result = nil then
    raise EReportEngine.CreateFmt(SRes(@SReportNoSuchTable), [ACaption]);
end;

function TReportEngine.LinkedRows(ATable: TReportTable; const ALink: string): TArray<Integer>;
begin
  var Pairs := ALink.Split([',']);
  var ByKey: TObjectDictionary<string, TList<Integer>>;
  var LinkKey := LowerCase(ATable.Caption + #1 + ALink);
  if not FLinks.TryGetValue(LinkKey, ByKey) then
  begin
    { the rows by their link columns, once }
    ByKey := TObjectDictionary<string, TList<Integer>>.Create([doOwnsValues]);
    FLinks.Add(LinkKey, ByKey);
    for var I := 0 to ATable.RowCount - 1 do
    begin
      var Key := '';
      for var Pair in Pairs do
      begin
        var Column := ATable.ColumnOf(Trim(Pair.Split(['='])[0]));
        if Column < 0 then
          raise EReportEngine.CreateFmt(SRes(@SReportNoSuchTable), [ATable.Caption + '.' + Trim(Pair.Split(['='])[0])]);
        Key := Key + FormatReportValue(ATable[I, Column], '') + #1;
      end;
      var Rows: TList<Integer>;
      if not ByKey.TryGetValue(Key, Rows) then
      begin
        Rows := TList<Integer>.Create;
        ByKey.Add(Key, Rows);
      end;
      Rows.Add(I);
    end;
  end;

  var Wanted := '';
  for var Pair in Pairs do
    Wanted := Wanted + FormatReportValue(ExpressionOf(Trim(Pair.Split(['='])[1])).Evaluate(Self), '') + #1;
  var Found: TList<Integer>;
  Result := if ByKey.TryGetValue(Wanted, Found) then Found.ToArray else nil;
end;

{ the context's rows, chosen under the contexts open now: the row above decides }
function TReportEngine.SelectRows(AContext: TRowContext; const ALink, AFilter, ASort: string): TArray<Integer>;
begin
  var Table := AContext.Table;
  var Above: TRowContext := nil;
  for var Open in FContexts do
    if Table.Parent = Open.Table then
      Above := Open;

  { a link of the band's own goes before the one its query has }
  if (Table.Parent <> nil) and (Above <> nil) and not (Table.IsRelated and (Trim(ALink) <> '')) and
    not FByLinks.Contains(Table) then
  begin
    AContext.Rows := nil;
    if not Above.Blank and (Above.Current < Length(Above.Rows)) then
      AContext.Rows := Table.RowsUnder(Above.Rows[Above.Current]);
  end
  else if (ALink <> '') and (FContexts <> nil) then
    AContext.Rows := LinkedRows(Table, ALink)
  else
  begin
    SetLength(AContext.Rows, Table.RowCount);
    for var I := 0 to Table.RowCount - 1 do
      AContext.Rows[I] := I;
  end;

  var Before := FContexts;
  Push(AContext);
  try
    if AFilter <> '' then
    begin
      var Kept := TList<Integer>.Create;
      try
        for var I := 0 to High(AContext.Rows) do
        begin
          AContext.Current := I;
          if IsTrue(AFilter) then
            Kept.Add(AContext.Rows[I]);
        end;
        AContext.Rows := Kept.ToArray;
      finally
        Kept.Free;
      end;
    end;
    if ASort <> '' then
      SortRows(AContext, ASort);
  finally
    FContexts := Before;
  end;
  AContext.Current := 0;
  Result := AContext.Rows;
end;

procedure TReportEngine.SortRows(AContext: TRowContext; const ASort: string);
begin
  var Parts := SplitList(ASort);
  var Descending: TArray<Boolean>;
  SetLength(Descending, Length(Parts));
  for var I := 0 to High(Parts) do
  begin
    Descending[I] := Parts[I].EndsWith(' desc', True);
    if Descending[I] then
      Parts[I] := Trim(Copy(Parts[I], 1, Length(Parts[I]) - 5))
    else if Parts[I].EndsWith(' asc', True) then
      Parts[I] := Trim(Copy(Parts[I], 1, Length(Parts[I]) - 4));
  end;

  var Keys: TArray<TArray<Variant>>;
  var Order: TArray<Integer>;
  SetLength(Keys, Length(AContext.Rows));
  SetLength(Order, Length(AContext.Rows));
  for var I := 0 to High(AContext.Rows) do
  begin
    AContext.Current := I;
    Order[I] := I;
    SetLength(Keys[I], Length(Parts));
    for var J := 0 to High(Parts) do
      Keys[I][J] := ExpressionOf(Parts[J]).Evaluate(Self);
  end;

  TArray.Sort<Integer>(Order, TComparer<Integer>.Construct(
    function(const ALeft, ARight: Integer): Integer
    begin
      for var K := 0 to High(Descending) do
      begin
        Result := CompareReportValues(Keys[ALeft][K], Keys[ARight][K]);
        if Descending[K] then
          Result := -Result;
        if Result <> 0 then
          Exit;
      end;
      { equal ones as they came }
      Result := ALeft - ARight;
    end));

  var Sorted: TArray<Integer>;
  SetLength(Sorted, Length(Order));
  for var I := 0 to High(Order) do
    Sorted[I] := AContext.Rows[Order[I]];
  AContext.Rows := Sorted;
end;

procedure TReportEngine.FindGroups(AContext: TRowContext);
begin
  AContext.Groups := nil;
  AContext.OpenGroups := 0;
  for var Band in AContext.Band.Bands do
    if Band.Kind = rbGroupHeader then
    begin
      var Span: TGroupSpan;
      Span.Header := Band;
      Span.Footer := nil;
      Span.First := 0;
      Span.Last := -1;
      AContext.Groups := AContext.Groups + [Span];
    end;

  { the footers: by name, else from the innermost out }
  for var Band in AContext.Band.Bands do
    if Band.Kind = rbGroupFooter then
      for var I := High(AContext.Groups) downto 0 do
        if (AContext.Groups[I].Footer = nil) and
          ((Band.Group = '') or SameText(Band.Group, AContext.Groups[I].Header.Name)) then
        begin
          AContext.Groups[I].Footer := Band;
          Break;
        end;
end;

function TReportEngine.GroupEnd(AContext: TRowContext; ALevel, AFirst, ALast: Integer): Integer;
begin
  var Expression := ExpressionOf(AContext.Groups[ALevel].Header.Expression);
  var Before := AContext.Current;
  AContext.Current := AFirst;
  var Key := Expression.Evaluate(Self);
  Result := AFirst;
  while Result < ALast do
  begin
    AContext.Current := Result + 1;
    if CompareReportValues(Expression.Evaluate(Self), Key) <> 0 then
      Break;
    Inc(Result);
  end;
  AContext.Current := Before;
end;

{ a data band of the page's own level keeps its context to the end: a summary's totals, the last page's footer }
function TReportEngine.RootContext(ABand: TReportBand): TRowContext;
begin
  if FRoots.TryGetValue(ABand, Result) then
    Exit;

  Result := NewContext(ABand, TableOf(ABand.Table, ABand));
  FRoots.Add(ABand, Result);
  var Before := FContexts;
  FContexts := nil;
  try
    SelectRows(Result, '', ABand.Filter, ABand.Sort);
  finally
    FContexts := Before;
  end;
  FindGroups(Result);
end;

function TReportEngine.MainContext: TRowContext;
begin
  for var Band in FDocument.Bands do
    if Band.Kind = rbData then
      Exit(RootContext(Band));
  Result := nil;
end;
{$ENDREGION}

{$REGION 'names and totals'}
function TReportEngine.FieldOf(AContext: TRowContext; const AName: string; out AValue: Variant): Boolean;
begin
  var Column := AContext.Table.ColumnOf(AName);
  if Column < 0 then
  begin
    { Orders.Amount, items.qty for the table orders.items }
    for var I := Length(AName) downto 2 do
      if AName[I] = '.' then
      begin
        var Qualifier := Copy(AName, 1, I - 1);
        if SameText(AContext.Table.Caption, Qualifier) or AContext.Table.Caption.EndsWith('.' + Qualifier, True) then
        begin
          Column := AContext.Table.ColumnOf(Copy(AName, I + 1, MaxInt));
          Break;
        end;
      end;
  end;
  if Column < 0 then
    Exit(False);

  Result := True;
  if AContext.Blank or (AContext.Current < 0) or (AContext.Current >= Length(AContext.Rows)) then
    AValue := Null
  else
    AValue := AContext.Table[AContext.Rows[AContext.Current], Column];
end;

{ by the application, by the values a form item gives its form }
function TReportEngine.FindGiven(const AName: string; out AValue: Variant): Boolean;
begin
  if Assigned(FOnGetValue) then
  begin
    var Handled := False;
    var Given: Variant := Null;
    FOnGetValue(FEventSender, AName, Given, Handled);
    if Handled then
    begin
      { what the application looked at is not known here: it may have been the page }
      Include(FReads, erPage);
      AValue := Given;
      Exit(True);
    end;
  end;

  for var I := High(FForms) downto 0 do
    for var J := 0 to High(FForms[I].Names) do
      if SameText(FForms[I].Names[J], AName) then
      begin
        AValue := FForms[I].Values[J];
        Exit(True);
      end;
  Result := False;
end;

function TReportEngine.FindValue(const AName: string; out AValue: Variant): Boolean;
begin
  if FindGiven(AName, AValue) then
    Exit(True);
  for var I := High(FContexts) downto 0 do
    if FieldOf(FContexts[I], AName, AValue) then
      Exit(True);
  if FParameters.TryGetValue(LowerCase(AName), AValue) or FData.Values.TryGetValue(LowerCase(AName), AValue) then
    Exit(True);

  if SameText(AName, 'Page') then
  begin
    Include(FReads, erPage);
    AValue := Int64(PageNumber);
  end
  else if SameText(AName, 'BundlePage') then
  begin
    Include(FReads, erPage);
    FAsksBundle := True;
    AValue := Int64(FPagesBefore + FPages.Count);
  end
  else if (FPagesOfAll > 0) and (SameText(AName, 'BundlePages') or FCountsThrough and SameText(AName, 'TotalPages')) then
  begin
    FAsksBundle := True;
    AValue := Int64(FPagesOfAll);
  end
  else if SameText(AName, 'BundleTitle') then
    AValue := if FPagesOfAll > 0 then FBundleTitle else FDocument.Title
  else if SameText(AName, 'TotalPages') or SameText(AName, 'BundlePages') then
  begin
    FTotalPagesUsed := True;
    AValue := Int64(FTotalPages);
  end
  else if SameText(AName, 'Now') then
    AValue := VarFromDateTime(FStarted)
  else if SameText(AName, 'Today') then
    AValue := VarFromDateTime(Int(FStarted))
  else if SameText(AName, 'ReportTitle') then
    AValue := FDocument.Title
  else if SameText(AName, 'Row') or SameText(AName, 'GroupRow') or SameText(AName, 'RowCount') then
  begin
    AValue := Null;
    if SameText(AName, 'GroupRow') then
      Include(FReads, erGroups);
    if FContexts <> nil then
    begin
      var Inner := FContexts[High(FContexts)];
      if SameText(AName, 'RowCount') then
        AValue := Int64(Length(Inner.Rows))
      else if not Inner.Blank then
        AValue := Int64(Inner.Current + 1 -
          (if SameText(AName, 'GroupRow') and (Inner.OpenGroups > 0) then Inner.Groups[Inner.OpenGroups - 1].First
          else 0));
    end;
  end
  else
    Exit(FindOutside(AName, AValue));
  Result := True;
end;

function TReportEngine.FindMaster(const AName: string; out AValue: Variant): Boolean;
begin
  for var I := High(FContexts) downto 0 do
  begin
    var Context := FContexts[I];
    var Table := Context.Table;
    var Row := if Context.Blank or (Context.Current < 0) or (Context.Current >= Length(Context.Rows)) then -1 else
      Context.Rows[Context.Current];
    while Table.Parent <> nil do
    begin
      if Row >= 0 then
        Row := Table.ParentRowOf(Row);
      Table := Table.Parent;
      var Above := NewContext(nil, Table);
      try
        if Row >= 0 then
          Above.Rows := [Row];
        if FieldOf(Above, AName, AValue) then
        begin
          { none of them is the right one }
          if Row = TReportTable.SeveralParents then
            raise EReportEngine.Create(SRes(@SReportSeveralMasters, [AName, Table.Caption]));
          Exit(True);
        end;
      finally
        Above.Free;
      end;
    end;
  end;
  Result := False;
end;

{ outside its rows: the title's name of the first one, a table of one row (the company) }
function TReportEngine.FindOutside(const AName: string; out AValue: Variant): Boolean;
begin
  if FindMaster(AName, AValue) then
    Exit(True);
  var Main := if FContexts = nil then MainContext else nil;
  if (Main <> nil) and FieldOf(Main, AName, AValue) then
    Exit(True);
  if Pos('.', AName) > 0 then
    for var Table in FData.Tables do
    begin
      var Single := NewContext(nil, Table);
      try
        Single.Rows := if Table.RowCount > 0 then TArray<Integer>.Create(0) else nil;
        if FieldOf(Single, AName, AValue) then
          Exit(True);
      finally
        Single.Free;
      end;
    end;
  Result := False;
end;

{ row.name of a script: a field, as an expression finds it, and nothing else of that name }
function TReportEngine.FindField(const AName: string; out AValue: Variant): Boolean;
begin
  if FindGiven(AName, AValue) then
    Exit(True);
  for var I := High(FContexts) downto 0 do
    if FieldOf(FContexts[I], AName, AValue) then
      Exit(True);
  Result := FindOutside(AName, AValue);
end;

{ the data band that prints the rows a name belongs to; nil }
function TReportEngine.BandOfField(const AName: string): TReportBand;
begin
  for var I := High(FContexts) downto 0 do
  begin
    var Ignored: Variant;
    if (FContexts[I].Band <> nil) and FieldOf(FContexts[I], AName, Ignored) then
      Exit(FContexts[I].Band);
  end;

  var Found: TReportBand := nil;
  FDocument.VisitBands(
    procedure(ABand: TReportBand)
    begin
      if (Found <> nil) or (ABand.Kind <> rbData) then
        Exit;
      var Probe := NewContext(ABand, TableOf(ABand.Table, ABand));
      try
        var Ignored: Variant;
        if FieldOf(Probe, AName, Ignored) then
          Found := ABand;
      finally
        Probe.Free;
      end;
    end);
  Result := Found;
end;

function TReportEngine.RowsUnderOpen(ATable: TReportTable; out ARows: TArray<Integer>): Boolean;
begin
  ARows := nil;
  { from the innermost open row up: the way down from it to the table }
  for var I := High(FContexts) downto 0 do
  begin
    var Way: TArray<TReportTable> := nil;
    var Step := ATable;
    while (Step <> nil) and (Step <> FContexts[I].Table) do
    begin
      Way := [Step] + Way;
      Step := Step.Parent;
    end;
    if (Step = nil) or (Way = nil) then
      Continue;

    var Open := FContexts[I];
    if Open.Blank or (Open.Current < 0) or (Open.Current >= Length(Open.Rows)) then
      Exit(True);
    var Rows: TArray<Integer> := [Open.Rows[Open.Current]];
    for var Detail in Way do
    begin
      var Below := TList<Integer>.Create;
      try
        for var Row in Rows do
          Below.AddRange(Detail.RowsUnder(Row));
        Rows := Below.ToArray;
      finally
        Below.Free;
      end;
    end;
    ARows := Rows;
    Exit(True);
  end;
  Result := False;
end;

{ a filter shows other rows than the link brings: a total of those would not be what is on the paper }
procedure TReportEngine.RelateByLink(const ATable, ALink, AFilter: string; AHolder: TReportBand);
begin
  while (AHolder <> nil) and (AHolder.Kind <> rbData) do
    AHolder := AHolder.Parent;
  if (AHolder = nil) or (Trim(ALink) = '') or (Trim(AFilter) <> '') then
    Exit;
  var Detail := FData.FindTable(ATable);
  var Master := FData.FindTable(AHolder.Table);
  if (Detail = nil) or (Master = nil) or (Detail.Parent <> nil) then
    Exit;
  { not under itself, by whatever way }
  var Step := Master;
  while Step <> nil do
  begin
    if Step = Detail then
      Exit;
    Step := Step.Parent;
  end;
  var Ignored: string;
  if Detail.Relate(Master, ALink, Ignored) then
    FByLinks.Add(Detail);
end;

procedure TReportEngine.RelateByLinks;
begin
  FDocument.VisitBands(
    procedure(ABand: TReportBand)
    begin
      if ABand.Kind = rbData then
        RelateByLink(ABand.Table, ABand.Link, ABand.Filter, ABand.Parent);
      for var Item in ABand.Items do
        if Item is TReportTableItem then
          RelateByLink(TReportTableItem(Item).Table, TReportTableItem(Item).Link, TReportTableItem(Item).Filter, ABand)
        else if Item is TReportChartItem then
          RelateByLink(TReportChartItem(Item).Table, TReportChartItem(Item).Link, TReportChartItem(Item).Filter, ABand)
        else if Item is TReportCrossTabItem then
          RelateByLink(TReportCrossTabItem(Item).Table, TReportCrossTabItem(Item).Link, TReportCrossTabItem(Item).Filter, ABand);
    end);
end;

procedure TReportEngine.ForgetLinks;
begin
  for var Table in FByLinks do
    Table.Unrelate;
  FByLinks.Clear;
end;

function TReportEngine.DetailOfField(const AName: string): TReportTable;
begin
  Result := nil;
  if FContexts = nil then
    Exit;
  for var Table in FData.Tables do
  begin
    if Table.Parent = nil then
      Continue;
    var Probe := NewContext(nil, Table);
    try
      var Ignored: Variant;
      var Rows: TArray<Integer>;
      if FieldOf(Probe, AName, Ignored) and RowsUnderOpen(Table, Rows) then
        Exit(Table);
    finally
      Probe.Free;
    end;
  end;
end;

{ The rows of ATarget under the context's rows AFirst..ALast. FContexts ends with the context }
procedure TReportEngine.Accumulate(AArgument: TReportNode; ATarget: TReportBand; AContext: TRowContext;
  AFirst, ALast: Integer; var ATotal: TTotalState);
begin
  var Place := AContext.Current;
  var WasBlank := AContext.Blank;
  AContext.Blank := False;
  try
    for var I := AFirst to ALast do
    begin
      if (AContext.ColumnNow >= 0) and (AContext.ColumnOf[I] <> AContext.ColumnNow) then
        Continue;
      AContext.Current := I;
      if AContext.Band = ATarget then
      begin
        var Value := if AArgument <> nil then AArgument.Evaluate(Self) else Null;
        var Counted := (AArgument = nil) or not ReportValueIsNull(Value);
        AddToTotal(ATotal, Value, Counted);
        if (AArgument <> nil) and Counted and not (VarType(Value) = varDate) and
          not (VarIsStr(Value) and (AArgument.Kind = rnName)) then
          ATotal.Sum := ATotal.Sum + ReportNumberOf(Value)
        else if VarIsStr(Value) then
        begin
          { a text column: MIN, MAX and COUNT take it, a sum takes the numbers among them }
          var Number: Variant;
          if TryReportNumber(VarToStr(Value), Number) then
            ATotal.Sum := ATotal.Sum + Number;
        end;
        Continue;
      end;

      { one level down, on the way to the target }
      var Step := ATarget;
      while Step.Parent <> AContext.Band do
        Step := Step.Parent;
      var Below := NewContext(Step, TableOf(Step.Table, Step));
      try
        SelectRows(Below, Step.Link, Step.Filter, '');
        var Before := FContexts;
        Push(Below);
        try
          Accumulate(AArgument, ATarget, Below, 0, High(Below.Rows), ATotal);
        finally
          FContexts := Before;
        end;
      finally
        Below.Free;
      end;
    end;
  finally
    AContext.Current := Place;
    AContext.Blank := WasBlank;
  end;
end;

procedure TReportEngine.FindRange(AContext: TRowContext; ATarget: TReportBand; const ARange: string;
  out AFirst, ALast: Integer);

  function OfPage: Boolean;
  begin
    Result := (FPrinting <> nil) and (FPrinting.Kind in [rbPageHeader, rbPageFooter, rbBackground]);
  end;

begin
  AFirst := 0;
  ALast := High(AContext.Rows);
  var Level := -1;

  if ARange = '' then
  begin
    if FPrinting = nil then
      Exit;
    if OfPage then
    begin
      Include(FReads, erPrinted);
      AFirst := AContext.PageFirst;
      ALast := AContext.PageLast;
      if AFirst < 0 then
        ALast := AFirst - 1;
      Exit;
    end;

    if (FPrinting.Kind in [rbGroupHeader, rbGroupFooter]) and (FPrinting.Parent = AContext.Band) then
    begin
      for var I := 0 to High(AContext.Groups) do
        if (AContext.Groups[I].Header = FPrinting) or (AContext.Groups[I].Footer = FPrinting) then
          Level := I;
    end
    else if (ATarget <> AContext.Band) and IsInside(FPrinting, AContext.Band) and
      not ((FPrinting.Kind in [rbDataHeader, rbDataFooter]) and (FPrinting.Parent = AContext.Band)) then
    begin
      { on a row, the rows below it }
      AFirst := AContext.Current;
      ALast := AContext.Current;
      Exit;
    end;
  end
  else if SameText(ARange, 'page') then
  begin
    Include(FReads, erPrinted);
    AFirst := AContext.PageFirst;
    ALast := AContext.PageLast;
    if AFirst < 0 then
      ALast := AFirst - 1;
    Exit;
  end
  else if SameText(ARange, 'running') then
  begin
    if OfPage or (FPrinting = nil) or not IsInside(FPrinting, AContext.Band) then
    begin
      Include(FReads, erPrinted);
      ALast := AContext.LastPrinted;
    end
    else
      ALast := if AContext.RunTo >= 0 then AContext.RunTo else AContext.Current;
    Exit;
  end
  else if SameText(ARange, 'group') then
    Level := AContext.OpenGroups - 1
  else if not SameText(ARange, 'all') then
  begin
    for var I := 0 to High(AContext.Groups) do
      if SameText(AContext.Groups[I].Header.Name, ARange) then
        Level := I;
    if Level < 0 then
      raise EReportEngine.CreateFmt(SRes(@SReportNoSuchRange), [ARange]);
  end;

  if (Level >= 0) or SameText(ARange, 'group') then
    Include(FReads, erGroups);
  if Level >= 0 then
  begin
    AFirst := AContext.Groups[Level].First;
    ALast := AContext.Groups[Level].Last;
  end;
end;

function TReportEngine.Aggregate(ANode: TReportNode; AKind: TReportAggregate; AArgument: TReportNode;
  const ARange: string): Variant;
begin
  { whose rows? }
  var Target: TReportBand := nil;
  var Table: TReportTable := nil;
  if AArgument <> nil then
  begin
    var Names := TStringList.Create;
    try
      AArgument.CollectNames(Names);
      for var NameText in Names do
        if Target = nil then
          Target := BandOfField(NameText);

      if Target = nil then
        for var NameText in Names do
        begin
          { COUNT(Orders): the rows of a table }
          if (AArgument.Kind = rnName) and (AKind = raCount) and (FData.FindTable(NameText) <> nil) then
          begin
            Table := FData.FindTable(NameText);
            FDocument.VisitBands(
              procedure(ABand: TReportBand)
              begin
                if (Target = nil) and (ABand.Kind = rbData) and (FData.FindTable(ABand.Table) = Table) then
                  Target := ABand;
              end);
            AArgument := nil;
            Break;
          end;
          { of a detail that no band prints: a table or a chart of the row has it }
          Table := DetailOfField(NameText);
          if Table <> nil then
            Break;
          { a table no band prints }
          if Pos('.', NameText) > 0 then
            Table := FData.FindTable(Copy(NameText, 1, NameText.LastIndexOf('.')));
        end;

      { printed by a band that stands elsewhere: here it is the open row's own detail that is meant }
      var IsUnderOpen := Target = nil;
      for var Open in FContexts do
        IsUnderOpen := IsUnderOpen or (Open.Band <> nil) and IsInside(Target, Open.Band);
      if not IsUnderOpen then
      begin
        var Ignored: TArray<Integer>;
        var Detail: TReportTable := if AArgument = nil then FData.FindTable(Target.Table) else nil;
        if (Detail <> nil) and not RowsUnderOpen(Detail, Ignored) then
          Detail := nil;
        if AArgument <> nil then
          for var NameText in Names do
            if Detail = nil then
              Detail := DetailOfField(NameText);
        if Detail <> nil then
        begin
          Table := Detail;
          Target := nil;
        end;
      end;
    finally
      Names.Free;
    end;
  end;

  var Total: TTotalState;
  if (Target = nil) and (Table <> nil) then
  begin
    ClearTotal(Total);
    var Loose := NewContext(nil, Table);
    var Before := FContexts;
    try
      if RowsUnderOpen(Table, Loose.Rows) then
        Push(Loose)
      else
      begin
        SetLength(Loose.Rows, Table.RowCount);
        for var I := 0 to Table.RowCount - 1 do
          Loose.Rows[I] := I;
        FContexts := [Loose];
      end;
      Accumulate(AArgument, nil, Loose, 0, High(Loose.Rows), Total);
    finally
      FContexts := Before;
      Loose.Free;
    end;
    Exit(TotalOf(Total, AKind));
  end;

  { an open context of the target or above it, else the page level's }
  var Context: TRowContext := nil;
  var Depth := -1;
  for var I := 0 to High(FContexts) do
    if (Target = nil) or (FContexts[I].Band <> nil) and IsInside(Target, FContexts[I].Band) then
    begin
      Context := FContexts[I];
      Depth := I;
    end;
  if Context = nil then
  begin
    var Root := Target;
    while (Root <> nil) and (Root.Parent <> nil) do
      Root := Root.Parent;
    Context := if Root <> nil then RootContext(Root) else MainContext;
    if Context = nil then
      Exit(if AKind in [raSum, raCount] then Variant(Int64(0)) else Null);
  end;
  if Target = nil then
    Target := Context.Band;

  var First, Last: Integer;
  FindRange(Context, Target, ARange, First, Last);
  if Last < First then
    Exit(if AKind in [raSum, raCount] then Variant(Int64(0)) else Null);

  { a range that grows (running totals, page after page) goes on from where it was }
  var Key := Format('%x:%d:%d:%d', [NativeUInt(ANode), Context.Serial, First, Context.ColumnNow]);
  if not FTotals.TryGetValue(Key, Total) or (Total.Last > Last) then
  begin
    ClearTotal(Total);
    Total.Last := First - 1;
  end;
  if Total.Last < Last then
  begin
    var Before := FContexts;
    var PrintingBefore := FPrinting;
    FContexts := if Depth >= 0 then Copy(FContexts, 0, Depth + 1) else TArray<TRowContext>.Create(Context);
    try
      Accumulate(AArgument, Target, Context, Total.Last + 1, Last, Total);
    finally
      FContexts := Before;
      FPrinting := PrintingBefore;
    end;
    Total.Last := Last;
    FTotals.AddOrSetValue(Key, Total);
  end;
  Result := TotalOf(Total, AKind);
end;
{$ENDREGION}

{$REGION 'marks'}
procedure TReportEngine.ApplyStyle(var ALook: TTextLook; AStyle: TReportStyle);
begin
  if AStyle.FontName <> '' then
    ALook.FontName := AStyle.FontName;
  if AStyle.FontSize > 0 then
    ALook.FontSize := AStyle.FontSize;
  ALook.Bold := ALook.Bold or AStyle.Bold;
  ALook.Italic := ALook.Italic or AStyle.Italic;
  ALook.Underline := ALook.Underline or AStyle.Underline;
  ALook.Strikeout := ALook.Strikeout or AStyle.Strikeout;
  ALook.Color := ReportColorOf(AStyle.Color, ALook.Color);
  ALook.Fill := ReportColorOf(AStyle.Fill, ALook.Fill);
  if AStyle.Frame <> [] then
  begin
    ALook.Frame := AStyle.Frame;
    { a cell's own lines in a row that has none }
    if ALook.FrameWidth <= 0 then
      ALook.FrameWidth := 0.2;
  end;
  ALook.FrameColor := ReportColorOf(AStyle.FrameColor, ALook.FrameColor);
  if not SameValue(AStyle.FrameWidth, 0.2, 1E-6) then
    ALook.FrameWidth := AStyle.FrameWidth;
  if AStyle.FrameStyle <> lsSolid then
    ALook.FrameStyle := AStyle.FrameStyle;
  { no width, no line: how a cell of a table says it has none }
  if ALook.FrameWidth <= 0 then
    ALook.Frame := [];
end;

function TReportEngine.DocumentLook: TTextLook;
begin
  Result.FontName := FDocument.FontName;
  Result.FontSize := FDocument.FontSize;
  Result.Bold := False;
  Result.Italic := False;
  Result.Underline := False;
  Result.Strikeout := False;
  Result.Color := $FF000000;
  Result.Fill := 0;
  Result.FrameColor := $FF000000;
  Result.Frame := [];
  Result.FrameWidth := 0.2;
  Result.FrameStyle := lsSolid;
end;

procedure TReportEngine.ApplyConditions(var ALook: TTextLook; AConditions: TStrings);
begin
  if FDesigning then
    Exit;
  for var Line in AConditions do
  begin
    var Condition: string;
    var Style: TReportStyle;
    if not FConditions.TryGetValue(Line, Style) then
    begin
      Style := TReportStyle.Create;
      FConditions.Add(Line, Style);
      SplitReportCondition(Line, Condition, Style);
      { the condition kept with its look }
      Style.Name := Condition;
    end;
    if (Style.Name <> '') and IsTrue(Style.Name) then
      ApplyStyle(ALook, Style);
  end;
end;

{ a form's own styles before the report's }
function TReportEngine.StyleOf(const AStyleName: string): TReportStyle;
begin
  for var I := High(FForms) downto 0 do
  begin
    Result := FForms[I].Document.FindStyle(AStyleName);
    if Result <> nil then
      Exit;
  end;
  Result := FDocument.FindStyle(AStyleName);
end;

function TReportEngine.LookOf(AItem: TReportItem): TTextLook;
begin
  Result := DocumentLook;
  if AItem is TReportTextItem then
  begin
    var Shared := StyleOf(TReportTextItem(AItem).Style);
    if Shared <> nil then
      ApplyStyle(Result, Shared);
  end;
  ApplyStyle(Result, AItem);
  if AItem is TReportTextItem then
    ApplyConditions(Result, TReportTextItem(AItem).Conditions);
  Result.Face := FPages.Fonts.Face(Result.FontName, Result.Bold, Result.Italic);
end;

procedure AddMark(AImage: TBandImage; const AMark: TReportMark; ATop, ABottom: Double; ADivisible: Boolean = False);
begin
  var Placed: TBandMark;
  Placed.Mark := AMark;
  Placed.Top := ATop;
  Placed.Bottom := ABottom;
  Placed.Divisible := ADivisible;
  Placed.Box := nil;
  Placed.Chart := nil;
  Placed.Stamp := nil;
  Placed.Target := '';
  AImage.Marks.Add(Placed);
end;

function NewMark(AKind: TReportMarkKind; const ABounds: TReportRect; ASource: TReportItem): TReportMark;
begin
  Result := Default(TReportMark);
  Result.Kind := AKind;
  Result.Bounds := ABounds;
  Result.Source := NativeUInt(ASource);
end;

procedure TReportEngine.AddLine(AImage: TBandImage; AItem: TReportItem; ALeft, ATop, ARight, ABottom: Double;
  const ALook: TTextLook);
begin
  var Mark := NewMark(rmLine, TReportRect.Make(ALeft, ATop, ARight - ALeft, ABottom - ATop), AItem);
  Mark.Color := ALook.FrameColor;
  Mark.LineWidth := ALook.FrameWidth;
  Mark.LineStyle := ALook.FrameStyle;
  AddMark(AImage, Mark, Min(ATop, ABottom), Max(ATop, ABottom), SameValue(ALeft, ARight, 1E-6));
end;

{ the fill and the sides of a frame }
procedure TReportEngine.AddBox(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect;
  const ALook: TTextLook);
begin
  if ALook.Fill shr 24 <> 0 then
  begin
    var Mark := NewMark(rmFill, ABounds, AItem);
    Mark.Fill := ALook.Fill;
    AddMark(AImage, Mark, ABounds.Top, ABounds.Bottom, True);
  end;

  if rsLeft in ALook.Frame then
    AddLine(AImage, AItem, ABounds.Left, ABounds.Top, ABounds.Left, ABounds.Bottom, ALook);
  if rsRight in ALook.Frame then
    AddLine(AImage, AItem, ABounds.Right, ABounds.Top, ABounds.Right, ABounds.Bottom, ALook);
  if rsTop in ALook.Frame then
    AddLine(AImage, AItem, ABounds.Left, ABounds.Top, ABounds.Right, ABounds.Top, ALook);
  if rsBottom in ALook.Frame then
    AddLine(AImage, AItem, ABounds.Left, ABounds.Bottom, ABounds.Right, ABounds.Bottom, ALook);
end;

procedure AddDiagonal(AImage: TBandImage; const ACell: TReportMark);
begin
  var Which := ACell.Cell[0].Diagonal;
  for var Line in [dgDown, dgUp] do
    if (Which = Line) or (Which = dgBoth) then
    begin
      var Mark := NewMark(rmLine, if Line = dgDown then ACell.Bounds else TReportRect.Make(ACell.Bounds.Left,
        ACell.Bounds.Bottom, ACell.Bounds.Width, -ACell.Bounds.Height), nil);
      Mark.Source := ACell.Source;
      Mark.Color := ACell.Cell[0].DiagonalEdge.Color;
      Mark.LineWidth := ACell.Cell[0].DiagonalEdge.Width;
      Mark.LineStyle := ACell.Cell[0].DiagonalEdge.Style;
      AddMark(AImage, Mark, ACell.Bounds.Top, ACell.Bounds.Bottom);
    end;
end;

{ of the last cell added }
procedure MarkStretch(AImage: TBandImage; AStretch: Double);
begin
  if AStretch = 0 then
    Exit;
  var Cell := AImage.Marks.Last;
  Cell.Mark.Cell[0].Stretch := AStretch;
  AImage.Marks[AImage.Marks.Count - 1] := Cell;
end;

{ the last cell added }
procedure MarkSigned(AImage: TBandImage; const AName: string);
begin
  if AName = '' then
    Exit;
  var Cell := AImage.Marks.Last;
  Cell.Mark.Cell[0].SignAs := AName;
  AImage.Marks[AImage.Marks.Count - 1] := Cell;
end;

{ without its tags }
function TextOfParts(const AParts: TArray<TReportCellPart>): string;
begin
  Result := '';
  for var Part in AParts do
    Result := Result + Part.Text;
end;

procedure MarkParts(AImage: TBandImage; const AParts: TArray<TReportCellPart>);
begin
  if AParts = nil then
    Exit;
  var Cell := AImage.Marks.Last;
  Cell.Mark.Cell[0].Parts := AParts;
  AImage.Marks[AImage.Marks.Count - 1] := Cell;
end;

procedure MarkTarget(AImage: TBandImage; const ATarget: string);
begin
  var Placed := AImage.Marks.Last;
  Placed.Target := Trim(ATarget);
  AImage.Marks[AImage.Marks.Count - 1] := Placed;
end;

{ a box turned with its text, by quarters; False: it would not be upright }
function TurnBox(var ABox: TReportRect; const AWhole: TReportRect; AAngle: Double): Boolean;
begin
  var Quarters := Round(AAngle / 90);
  Result := SameValue(AAngle, Quarters * 90, 0.001);
  Quarters := ((Quarters mod 4) + 4) mod 4;
  if not Result or (Quarters = 0) then
    Exit;

  { its middle from the middle of the whole, clockwise }
  var X := ABox.Left + ABox.Width / 2 - AWhole.Left - AWhole.Width / 2;
  var Y := ABox.Top + ABox.Height / 2 - AWhole.Top - AWhole.Height / 2;
  for var I := 1 to Quarters do
  begin
    var Before := X;
    X := -Y;
    Y := Before;
  end;
  var Width := if Odd(Quarters) then ABox.Height else ABox.Width;
  var Height := if Odd(Quarters) then ABox.Width else ABox.Height;
  ABox := TReportRect.Make(AWhole.Left + AWhole.Width / 2 + X - Width / 2, AWhole.Top + AWhole.Height / 2 + Y - Height / 2,
    Width, Height);
end;

{ what lies under a line of a rich text: the colours behind its letters, its links, or the rule it is }
procedure TReportEngine.AddTextGround(AImage: TBandImage; AItem: TReportItem; const AWhole, ALineBox: TReportRect;
  ALeft, AExtra: Double; const ALine: TReportTextLine; const ALook: TTextLook; AAngle: Double);

  procedure Place(const AMark: TReportMark; const ALink: string);
  begin
    var Mark := AMark;
    if not TurnBox(Mark.Bounds, AWhole, AAngle) then
      Exit;
    AddMark(AImage, Mark, Mark.Bounds.Top, Mark.Bounds.Bottom);
    if ALink <> '' then
      MarkTarget(AImage, ALink);
  end;

begin
  if ALine.IsRule then
  begin
    var Rule := NewMark(rmFill, TReportRect.Make(ALineBox.Left, ALineBox.Top + ALineBox.Height / 2 - 0.1, ALineBox.Width, 0.2),
      AItem);
    Rule.Fill := ALook.Color;
    Place(Rule, '');
    Exit;
  end;

  for var Run in ALine.Runs do
  begin
    var Width := Run.Width;
    if AExtra > 0 then
      for var Letter in Run.Text do
        if Letter = ' ' then
          Width := Width + AExtra;
    var Box := TReportRect.Make(ALeft, ALineBox.Top, Min(Width, ALineBox.Right - ALeft), ALineBox.Height);
    ALeft := ALeft + Width;
    if Box.Width <= 0 then
      Continue;
    if Run.Fill shr 24 <> 0 then
    begin
      var Ground := NewMark(rmFill, Box, AItem);
      Ground.Fill := Run.Fill;
      Place(Ground, '');
    end;
    if (Run.Link <> '') and not FDesigning then
      Place(NewMark(rmCell, Box, AItem), Run.Link);
  end;
end;

{ the letters of a line over ARoom, each a run of its own; one letter stays a line to be put in the middle }
procedure SpreadLine(AFonts: TReportFonts; ASize, AStretch: Double; ARoom: Double; var ALine: TReportTextLine);
begin
  var Runs: TArray<TReportTextRun>;
  for var Run in ALine.Runs do
  begin
    var Position := 1;
    while Position <= Length(Run.Text) do
    begin
      var Size: Integer;
      ReportCodeAt(Run.Text, Position, Size);
      var One := Run;
      One.Text := Copy(Run.Text, Position, Size);
      One.Width := ReportTextWidth(AFonts, Run.Face, if ASize > 0 then ASize else Run.FontSize, One.Text) *
        AStretch;
      Runs := Runs + [One];
      Inc(Position, Size);
    end;
  end;
  if (Length(Runs) < 2) or (ALine.Width >= ARoom) then
    Exit;

  var Gap := (ARoom - ALine.Width) / High(Runs);
  for var I := 0 to High(Runs) - 1 do
    Runs[I].Width := Runs[I].Width + Gap;
  ALine.Runs := Runs;
  ALine.Width := ARoom;
end;

procedure TReportEngine.AddTextLines(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect;
  const ALook: TTextLook; const ALayout: TReportTextLayout; AHorzAlign: TReportHorzAlign;
  AVertAlign: TReportVertAlign; APadding: Double; AAngle: Double);
begin
  if Length(ALayout.Lines) = 0 then
    Exit;

  { a quarter turn: laid out in the box on its side, turned around the middle }
  var Box := ABounds;
  if (AAngle = 90) or (AAngle = 270) then
    Box := TReportRect.Make(ABounds.Left + (ABounds.Width - ABounds.Height) / 2,
      ABounds.Top + (ABounds.Height - ABounds.Width) / 2, ABounds.Height, ABounds.Width);
  var Inner := TReportRect.Make(Box.Left + APadding, Box.Top + APadding, Max(Box.Width - 2 * APadding, 0),
    Max(Box.Height - 2 * APadding, 0));

  { the lines that fit; the first whatever its height }
  var Shown := Length(ALayout.Lines);
  var Used := ALayout.Height;
  while (Shown > 1) and (Used > Inner.Height + 0.1) do
  begin
    Dec(Shown);
    Used := if ALayout.IsRich then Used - ALayout.HeightOf(Shown) else Shown * ALayout.LineHeight;
  end;
  for var I := Shown to High(ALayout.Lines) do
    if Trim(ALayout.Lines[I].Text) <> '' then
    begin
      NoteCut(AItem, ALayout);
      Break;
    end;
  var LineTop := Inner.Top;
  if AVertAlign = vaMiddle then
    LineTop := Inner.Top + (Inner.Height - Used) / 2
  else if AVertAlign = vaBottom then
    LineTop := Inner.Bottom - Used;

  { where the line before begins }
  var TopBefore := LineTop;
  for var I := 0 to Shown - 1 do
  begin
    var Line := ALayout.Lines[I];
    var Extra: Double := 0;
    var LineStart := LineTop;
    var Room := Inner.Width - Line.Indent;
    var LineHeight := if ALayout.IsRich then Line.Height else ALayout.LineHeight;
    var Baseline := LineTop + (if ALayout.IsRich then Line.Gap + Line.Ascent else ALayout.Ascent);
    LineTop := LineTop + Line.Gap;
    var LineLeft := Inner.Left + Line.Indent;
    var LineAlign := if Line.HasAlign then Line.Align else AHorzAlign;
    if ALayout.IsUpright and (LineAlign in [haJustify, haDistribute]) then
      LineAlign := haCenter;
    if (LineAlign = haDistribute) and not Line.IsRule then
      SpreadLine(FPages.Fonts, if ALayout.IsRich then 0 else ALook.FontSize, ReportStretch(ALayout.Stretch), Room, Line);
    case LineAlign of
      haCenter, haDistribute: LineLeft := LineLeft + (Room - Line.Width) / 2;
      haRight: LineLeft := Inner.Right - Line.Width;
      haJustify:
        if not Line.EndsParagraph and (Line.SpaceCount > 0) then
          Extra := Max((Room - Line.Width) / Line.SpaceCount, 0);
    end;

    var TooWide := Line.Width > Room + 0.05;
    if TooWide then
    begin
      { its beginning, whatever the alignment }
      LineLeft := Inner.Left + Line.Indent;
      NoteCut(AItem, ALayout);
    end;
    if ALayout.IsRich then
      AddTextGround(AImage, AItem, ABounds, TReportRect.Make(Inner.Left + Line.Indent, LineTop, Room, LineHeight), LineLeft,
        Extra, Line, ALook, AAngle);
    for var Run in Line.Runs do
    begin
      if Run.Text = '' then
      begin
        LineLeft := LineLeft + Run.Width;
        Continue;
      end;
      var Mark := NewMark(rmText, TReportRect.Make(LineLeft, Baseline - Run.Rise, Run.Width, LineHeight),
        AItem);
      Mark.Text := Run.Text;
      Mark.Face := Run.Face;
      Mark.FontSize := ALook.FontSize;
      Mark.Color := ALook.Color;
      Mark.Underline := ALook.Underline;
      Mark.Strikeout := ALook.Strikeout;
      if ALayout.IsRich then
      begin
        Mark.FontSize := Run.FontSize;
        Mark.Color := Run.Color;
        Mark.Underline := Run.Underline;
        Mark.Strikeout := Run.Strikeout;
      end;
      Mark.SpaceExtra := Extra;
      Mark.Stretch := ALayout.Stretch;
      Mark.Angle := AAngle;
      Mark.PivotX := ABounds.Left + ABounds.Width / 2;
      Mark.PivotY := ABounds.Top + ABounds.Height / 2;
      if TooWide then
      begin
        Mark.Clipped := True;
        Mark.Clip := Box;
      end;

      { a page's end leaves two lines of a text above it and takes two below: the second line stays with the first,
        the last with the one before }
      if AAngle = 0 then
        AddMark(AImage, Mark, if (I = 1) or (I > 0) and (I = Shown - 1) then TopBefore else LineTop, LineTop + LineHeight)
      else
        AddMark(AImage, Mark, ABounds.Top, ABounds.Bottom);

      LineLeft := LineLeft + Run.Width;
      if Extra > 0 then
        for var Letter in Run.Text do
          if Letter = ' ' then
            LineLeft := LineLeft + Extra;
    end;
    TopBefore := LineStart;
    LineTop := LineTop + LineHeight;
  end;
end;

function EdgeOf(const ALook: TTextLook): TReportEdge;
begin
  Result.Style := ALook.FrameStyle;
  Result.Width := ALook.FrameWidth;
  Result.Color := ALook.FrameColor;
end;

{ ADrawn: its marks are there already, this one is for a file of cells. Else the box and the text are drawn when the band
  goes on the page }
procedure TReportEngine.AddCell(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect;
  const ALook: TTextLook; const ALayout: TReportTextLayout; const AText, AFormat: string; const AValue: Variant;
  AHorzAlign: TReportHorzAlign; AVertAlign: TReportVertAlign; APadding, AAngle: Double; AWrap: Boolean;
  ADrawn: Boolean);
begin
  var Placed: TBandMark;
  Placed.Mark := NewMark(rmCell, ABounds, AItem);
  Placed.Top := ABounds.Top;
  Placed.Bottom := ABounds.Bottom;
  Placed.Divisible := True;

  SetLength(Placed.Mark.Cell, 1);
  Placed.Mark.Cell[0].Text := AText;
  Placed.Mark.Cell[0].Value := AValue;
  Placed.Mark.Cell[0].Format := AFormat;
  Placed.Mark.Cell[0].FontName := ALook.FontName;
  Placed.Mark.Cell[0].FontSize := ALook.FontSize;
  Placed.Mark.Cell[0].Bold := ALook.Bold;
  Placed.Mark.Cell[0].Italic := ALook.Italic;
  Placed.Mark.Cell[0].Underline := ALook.Underline;
  Placed.Mark.Cell[0].Strikeout := ALook.Strikeout;
  Placed.Mark.Cell[0].Color := ALook.Color;
  Placed.Mark.Cell[0].Fill := ALook.Fill;
  Placed.Mark.Cell[0].Frame := ALook.Frame;
  for var Side := Low(TReportSide) to High(TReportSide) do
    Placed.Mark.Cell[0].Edges[Side] := EdgeOf(ALook);
  Placed.Mark.Cell[0].HorzAlign := AHorzAlign;
  Placed.Mark.Cell[0].VertAlign := AVertAlign;
  Placed.Mark.Cell[0].Angle := AAngle;
  Placed.Mark.Cell[0].Wrap := AWrap;
  if Length(ALayout.Lines) > 1 then
    Placed.Mark.Cell[0].TextHeight := ALayout.Height;

  if not ADrawn then
  begin
    SetLength(Placed.Box, 1);
    Placed.Box[0].Item := AItem;
    Placed.Box[0].Look := ALook;
    Placed.Box[0].Layout := ALayout;
    Placed.Box[0].HorzAlign := AHorzAlign;
    Placed.Box[0].VertAlign := AVertAlign;
    Placed.Box[0].Padding := APadding;
    Placed.Box[0].Angle := AAngle;
    Placed.Box[0].Merged := False;
  end;
  AImage.Marks.Add(Placed);
end;

{ in the designer: what has no picture yet }
procedure TReportEngine.AddCaption(AImage: TBandImage; AItem: TReportItem; const ABounds: TReportRect;
  const AText: string);
begin
  var Look := LookOf(AItem);
  Look.Color := $FF808080;
  AddTextLines(AImage, AItem, ABounds, Look, LayoutReportText(FPages.Fonts, Look.Face, Look.FontSize, AText,
    ABounds.Width, wrLetter), haCenter, vaMiddle, 0);
end;

procedure TReportEngine.AddShape(AImage: TBandImage; AItem: TReportShapeItem; const ABounds: TReportRect;
  const AChange: TItemChange);
begin
  var Look := if AChange.IsChanged then AChange.Look else LookOf(AItem);
  if AItem.Shape = rshRectangle then
  begin
    AddBox(AImage, AItem, ABounds, Look);
    Exit;
  end;

  var Mark := NewMark(if AItem.Shape = rshEllipse then rmEllipse else rmRoundRect, ABounds, AItem);
  Mark.Fill := Look.Fill;
  Mark.Color := if Look.Frame = [] then 0 else Look.FrameColor;
  Mark.LineWidth := Look.FrameWidth;
  Mark.LineStyle := Look.FrameStyle;
  Mark.Radius := Min(AItem.Radius, Min(ABounds.Width, ABounds.Height) / 2);
  AddMark(AImage, Mark, ABounds.Top, ABounds.Bottom);
end;

{ one that every file can have; what is on each page is converted once }
function TReportEngine.UsualPictureOf(const ABytes: TBytes): TBytes;
begin
  for var Known in FConverted do
    if (Length(Known.Key) = Length(ABytes)) and CompareMem(@Known.Key[0], @ABytes[0], Length(ABytes)) then
      Exit(Known.Value);
  Result := ReportUsualPicture(ABytes);
  if (Result = nil) or (@Result[0] <> @ABytes[0]) then
    FConverted := FConverted + [TPair<TBytes, TBytes>.Create(ABytes, Result)];
end;

function TReportEngine.SvgOf(const ABytes: TBytes; out ASvg: TReportSvg): Boolean;
begin
  if (FSvgBytes = nil) or (Length(FSvgBytes) <> Length(ABytes)) or
    not CompareMem(@FSvgBytes[0], @ABytes[0], Length(ABytes)) then
  begin
    if not ReadReportSvg(ABytes, ASvg) then
      Exit(False);
    FSvgBytes := ABytes;
    FSvg := ASvg;
  end;
  ASvg := FSvg;
  Result := True;
end;

{ drawn once for each size; nil: a warning says why }
function TReportEngine.SvgPicture(const ASvg: TReportSvg; const AName: string; AWidth, AHeight: Double): TBytes;
begin
  Result := nil;
  if not Assigned(ReportSvgDrawer) then
  begin
    FPages.Warnings.Add(SRes(@SReportNoSvg, [AName]));
    Exit;
  end;

  { in the designer its size changes with the mouse }
  var Dpi := if FDesigning then 150 else 600;
  var Key := 'svg'#1 + FormatFloat('0.###', AWidth) + #1 + FormatFloat('0.###', AHeight) + #1 + ASvg.Text;
  if FCharts.TryGetValue(Key, Result) then
    Exit;
  Result := ReportSvgDrawer(ASvg.Text, AWidth, AHeight, Dpi);
  FCharts.Add(Key, Result);
  if Result = nil then
    FPages.Warnings.Add(SRes(@SReportImageBad, [AName + ' (SVG)']))
  else if ASvg.Missing <> '' then
    FPages.Warnings.Add(SRes(@SReportSvgMissing, [AName, ASvg.Missing]));
end;

procedure TReportEngine.AddImage(AImage: TBandImage; AItem: TReportImageItem; const ABounds: TReportRect);
begin
  AddBox(AImage, AItem, ABounds, LookOf(AItem));

  var Bytes: TBytes := nil;
  try
    if FDesigning and (AItem.Value <> '') then
    begin
      AddCaption(AImage, AItem, ABounds, '[' + AItem.Value + ']');
      Exit;
    end;
    if AItem.Value <> '' then
      Bytes := ReportValueToBytes(ExpressionOf(AItem.Value).Evaluate(Self))
    else if AItem.Data <> '' then
      Bytes := ReportValueToBytes(AItem.Data)
    else if AItem.FileName <> '' then
      Bytes := (if FForms <> nil then FForms[High(FForms)].Document else FDocument).ReadFile(AItem.FileName);
  except
    on Error: Exception do
      FPages.Warnings.Add(SRes(@SReportImageBad, [Error.Message]));
  end;
  if Bytes = nil then
    Exit;

  var Usual: TBytes := nil;
  var PixelWidth, PixelHeight: Double;
  var Svg: TReportSvg;
  var IsSvg := SvgOf(Bytes, Svg);
  var IsRead := IsSvg;
  if IsSvg then
  begin
    PixelWidth := Svg.Width;
    PixelHeight := Svg.Height;
  end
  else
  begin
    Usual := UsualPictureOf(Bytes);
    var DotsAcross, DotsDown: Integer;
    IsRead := ReportImageSize(Usual, DotsAcross, DotsDown);
    PixelWidth := DotsAcross;
    PixelHeight := DotsDown;
  end;
  if not IsRead then
  begin
    var Kind := ReportPictureKindName(Bytes);
    FPages.Warnings.Add(SRes(@SReportImageBad, [AItem.Name + (if Kind = '' then '' else ' (' + Kind + ')')]));
    Exit;
  end;

  var Place := ABounds;
  if AItem.Fit <> ifStretch then
  begin
    var Scale: Double := Min(ABounds.Width / PixelWidth, ABounds.Height / PixelHeight);
    if AItem.Fit = ifCenter then
      { at 96 dots an inch, smaller only when it has to be }
      Scale := Min(Scale, 25.4 / 96);
    Place.Width := PixelWidth * Scale;
    Place.Height := PixelHeight * Scale;
    Place.Left := ABounds.Left + (ABounds.Width - Place.Width) / 2;
    Place.Top := ABounds.Top + (ABounds.Height - Place.Height) / 2;
  end;

  if IsSvg then
  begin
    Usual := SvgPicture(Svg, AItem.Name, Place.Width, Place.Height);
    if Usual = nil then
      Exit;
  end;

  var Mark := NewMark(rmImage, Place, AItem);
  Mark.Image := FPages.AddImage(Usual);
  AddMark(AImage, Mark, Place.Top, Place.Bottom);
end;

{ what a signed code says: its values as they are printed, and the signature }
function TReportEngine.EncodeCode(const ASymbology, AText: string; const ABounds: TReportRect;
  out AError: string): TReportBarcodeImage;
begin
  Result := Default(TReportBarcodeImage);
  AError := '';
  if not Assigned(ReportBarcodeEncoder) then
    AError := SRes(@SReportNoBarcodes)
  else
  begin
    Result := ReportBarcodeEncoder(ASymbology, AText, ABounds.Width, ABounds.Height);
    AError := if (Result.Error = '') and ((Result.Width <= 0) or (Result.Height <= 0)) then ASymbology else Result.Error;
  end;
end;

function TReportEngine.PlaceCode(AImage: TBandImage; AItem: TReportItem; const ACode: TReportBarcodeImage;
  const ABounds: TReportRect; AColor: TReportColor): Double;
begin
  var Room := ABounds;
  Result := Room.Width / ACode.Width;
  var ScaleY: Double := Room.Height / ACode.Height;
  if ACode.IsMatrix then
  begin
    Result := Min(Result, ScaleY);
    ScaleY := Result;
    Room.Left := Room.Left + (Room.Width - ACode.Width * Result) / 2;
    Room.Top := Room.Top + (Room.Height - ACode.Height * ScaleY) / 2;
    Room.Width := ACode.Width * Result;
    Room.Height := ACode.Height * ScaleY;
  end;

  var Mark := NewMark(rmBars, Room, AItem);
  Mark.Fill := AColor;
  Mark.ModuleWidth := Result;
  Mark.ModuleHeight := if ACode.IsMatrix then ScaleY else 0;
  SetLength(Mark.Bars, Length(ACode.Bars));
  for var I := 0 to High(ACode.Bars) do
    Mark.Bars[I] := TReportRect.Make(Room.Left + ACode.Bars[I].Left * Result, Room.Top + ACode.Bars[I].Top * ScaleY,
      ACode.Bars[I].Width * Result, ACode.Bars[I].Height * ScaleY);
  AddMark(AImage, Mark, Room.Top, Room.Bottom);
end;

procedure TReportEngine.AddBarcode(AImage: TBandImage; AItem: TReportBarcodeItem; const ABounds: TReportRect;
  const AChange: TItemChange);
begin
  var Look := LookOf(AItem);
  AddBox(AImage, AItem, ABounds, Look);
  { designed: a code that every symbology takes, unless the text is a fixed one }
  var Text := if AChange.IsChanged then AChange.Text else if not FDesigning then
    TemplateOf(AItem.Text).Evaluate(Self, '') else
    if ReportTextHasField(AItem.Text) then '0123456789' else AItem.Text;
  if Text = '' then
    Exit;

  var Problem: string;
  var Code := EncodeCode(AItem.Symbology, Text, ABounds, Problem);
  if Problem <> '' then
  begin
    if FDesigning and Assigned(ReportBarcodeEncoder) then
      AddCaption(AImage, AItem, ABounds, AItem.Symbology);
    FPages.Warnings.Add(if Assigned(ReportBarcodeEncoder) then SRes(@SReportItemError, [AItem.Name, Problem]) else
      Problem);
    Exit;
  end;

  var Room := ABounds;
  if AItem.ShowText and not Code.IsMatrix then
  begin
    var Layout := LayoutReportText(FPages.Fonts, Look.Face, Look.FontSize, Text, ABounds.Width, wrNone);
    Room.Height := Max(Room.Height - Layout.LineHeight, 1);
    AddTextLines(AImage, AItem, TReportRect.Make(ABounds.Left, Room.Bottom, ABounds.Width, Layout.LineHeight), Look,
      Layout, haCenter, vaTop, 0);
  end;
  PlaceCode(AImage, AItem, Code, Room, Look.Color);
end;

{$REGION 'the codes of a page'}
procedure HideMarks(AImage: TBandImage; AFirstMark, AFirstSection: Integer; AOutputs: TReportOutputs); forward;

procedure TReportEngine.NoteSigned(const AName, AText: string);
begin
  if (AName = '') or (Trim(AText) = '') or (FDocument.SignatureCode = scNone) then
    Exit;

  { printed twice: once is enough. Another text under the same name: with a number }
  var Taken := 0;
  for var Field in FSigned do
    if (Field.Name = AName) or Field.Name.StartsWith(AName + ' ') and
      (StrToIntDef(Field.Name.Substring(Length(AName) + 1), 0) > 1) then
    begin
      if Field.Value = AText then
        Exit;
      Inc(Taken);
    end;
  FSigned := FSigned + [TReportSignedField.Make(if Taken = 0 then AName else Format('%s %d', [AName, Taken + 1]), AText)];
end;

{ on the paper }
function TReportEngine.SignatureRoom: TReportRect;
begin
  var Size := FDocument.SignatureSize;
  if FDocument.SignatureCode = scPdf417 then
  begin
    if Size <= 0 then
      Size := StripHeight;
    Exit(TReportRect.Make(FDocument.MarginLeft, FPageHeight - FDocument.MarginBottom - Size, ContentWidth, Size));
  end;

  if Size <= 0 then
    Size := SquareSide;
  var Left := FDocument.MarginLeft;
  if FDocument.SignaturePlace in [spBottomCenter, spTopCenter] then
    Left := Left + (ContentWidth - Size) / 2
  else if FDocument.SignaturePlace in [spBottomRight, spTopRight] then
    Left := Left + ContentWidth - Size;
  Result := if FDocument.SignaturePlace = spCustom then
    TReportRect.Make(FDocument.SignatureLeft, FDocument.SignatureTop, Size, Size)
    else if FDocument.SignaturePlace in [spTopLeft, spTopCenter, spTopRight] then
    TReportRect.Make(Left, FDocument.MarginTop + FSerialHeight, Size, Size)
    else TReportRect.Make(Left, FPageHeight - FDocument.MarginBottom - Size, Size, Size);
end;

{ the last on a page }
procedure TReportEngine.AddSignature;
begin
  if (FDocument.SignatureCode = scNone) or (FSigned = nil) then
    Exit;
  if (FSigningKey = nil) and not FDesigning then
    raise EReportEngine.Create(SRes(@SReportNoSigningKey));

  var Text := if FDesigning then TReportSignature.Sample(FSigned) else TReportSignature.Encode(FSigningKey, FSigned);
  if FDocument.SignatureAddress <> '' then
    Text := FDocument.SignatureAddress + '#' + Text;
  var Room := SignatureRoom;
  var Problem: string;
  var Code := EncodeCode(if FDocument.SignatureCode = scPdf417 then 'pdf417' else 'qrcode', Text, Room, Problem);
  if Problem <> '' then
  begin
    { never a page that should be signed and is not }
    if not FDesigning then
      raise EReportEngine.Create(SRes(@SReportItemError, ['SignatureCode', Problem]));
    Exit;
  end;

  var Image := TBandImage.Create;
  try
    var Module := PlaceCode(Image, nil, Code, Room, $FF000000);
    var Warning := SRes(@SReportSmallCode, ['SignatureCode', Module, Code.Width * SmallestModule]);
    if not FDesigning and (Module < SmallestModule) and (FPages.Warnings.IndexOf(Warning) < 0) then
      FPages.Warnings.Add(Warning);
    if not FDesigning then
      HideMarks(Image, 0, 0, [roPreview, roPrint, roExport] - FDocument.SignatureOn);
    FRole := mrPageFooter;
    Emit(Image, 0, 0);
    FRole := mrContent;
  finally
    Image.Free;
  end;
end;

function TReportEngine.AddSerial: Double;
const
  Symbologies: array[TReportSerialCode] of string = ('', 'code128', 'code39', 'qrcode', 'datamatrix');
  { the usual width of a bar, and the letters under it }
  BarWidth = 0.33;
  LetterSize = 8;
begin
  if FDocument.SerialCode = ecNone then
    Exit(0);
  var IsSquare := FDocument.SerialCode in [ecQrCode, ecDataMatrix];
  var Size := FDocument.SerialSize;
  if Size <= 0 then
    Size := if IsSquare then 15 else 8;
  var Text := if not FDesigning then Trim(TemplateOf(FDocument.SerialNumber).Evaluate(Self, '')) else
    if ReportTextHasField(FDocument.SerialNumber) then '2026-000123' else FDocument.SerialNumber;

  var Look := Default(TTextLook);
  Look.Face := FPages.Fonts.Face(FDocument.FontName, False, False);
  Look.FontName := FDocument.FontName;
  Look.FontSize := LetterSize;
  Look.Color := $FF000000;
  var Layout := LayoutReportText(FPages.Fonts, Look.Face, LetterSize, if Text = '' then '0' else Text, 0, wrNone);

  var Code := Default(TReportBarcodeImage);
  var Problem := '';
  if Text <> '' then
    Code := EncodeCode(Symbologies[FDocument.SerialCode], Text, TReportRect.Make(0, 0, if IsSquare then Size else
      ContentWidth, Size), Problem);
  var HasCode := (Text <> '') and (Problem = '');
  var CodeWidth: Double := 0;
  if HasCode then
  begin
    { never so small that it can not be read }
    if IsSquare then
      Size := Max(Size, Max(Code.Width, Code.Height) * SmallestModule);
    CodeWidth := if IsSquare then Size else Min(Code.Width * BarWidth, ContentWidth);
  end
  else if (Text <> '') and not FDesigning then
  begin
    var Said := SRes(@SReportItemError, ['SerialCode', Problem]);
    if FPages.Warnings.IndexOf(Said) < 0 then
      FPages.Warnings.Add(Said);
  end;

  { the number is printed where its code is not }
  var HasLetters := FDocument.SerialText or not HasCode;
  Result := Size + (if FDocument.SerialText then Layout.LineHeight else 0) + CodeGap;
  if Text = '' then
    Exit;

  var Width := Min(Max(CodeWidth, if HasLetters then Layout.Lines[0].Width + 0.2 else 0), ContentWidth);
  var Left := FDocument.MarginLeft;
  if FDocument.SerialPlace = epCenter then
    Left := Left + (ContentWidth - Width) / 2
  else if FDocument.SerialPlace = epRight then
    Left := Left + ContentWidth - Width;

  var Image := TBandImage.Create;
  try
    var Top := FDocument.MarginTop;
    if HasCode then
    begin
      var Module := PlaceCode(Image, nil, Code, TReportRect.Make(Left + (Width - CodeWidth) / 2, Top, CodeWidth, Size),
        $FF000000);
      var Warning := SRes(@SReportSmallCode, ['SerialCode', Module, Code.Width * SmallestModule]);
      if not FDesigning and (Module < SmallestModule - 0.001) and (FPages.Warnings.IndexOf(Warning) < 0) then
        FPages.Warnings.Add(Warning);
      Top := Top + Size;
    end;
    if HasLetters then
      AddTextLines(Image, nil, TReportRect.Make(Left, Top, Width, Layout.LineHeight), Look, Layout, haCenter, vaTop, 0);
    var RoleBefore := FRole;
    FRole := mrPageHeader;
    Emit(Image, 0, 0);
    FRole := RoleBefore;
  finally
    Image.Free;
  end;
end;
{$ENDREGION}

function TReportEngine.IsChecked(AItem: TReportCheckItem; const AChange: TItemChange): Boolean;
begin
  Result := if AChange.IsChanged then AChange.Checked else (AItem.Value <> '') and IsTrue(AItem.Value);
end;

procedure TReportEngine.AddCheck(AImage: TBandImage; AItem: TReportCheckItem; const ABounds: TReportRect;
  const AChange: TItemChange);
begin
  var Look := LookOf(AItem);
  var Side := Min(ABounds.Width, ABounds.Height);
  var Box := TReportRect.Make(ABounds.Left + (ABounds.Width - Side) / 2, ABounds.Top + (ABounds.Height - Side) / 2,
    Side, Side);
  Look.Frame := [rsLeft, rsTop, rsRight, rsBottom];
  AddBox(AImage, AItem, Box, Look);

  var Checked := IsChecked(AItem, AChange);
  var Plain := Look;
  Plain.Frame := [];
  AddCell(AImage, AItem, ABounds, Plain, Default(TReportTextLayout), if Checked then '☑' else '☐', '', Null, haCenter,
    vaMiddle, 0, 0, False, True);
  if not Checked then
    Exit;
  Look.FrameColor := Look.Color;
  Look.FrameWidth := Max(Side * 0.1, 0.3);
  Look.FrameStyle := lsSolid;
  AddLine(AImage, AItem, Box.Left + Side * 0.2, Box.Top + Side * 0.5, Box.Left + Side * 0.42, Box.Top + Side * 0.75, Look);
  AddLine(AImage, AItem, Box.Left + Side * 0.42, Box.Top + Side * 0.75, Box.Left + Side * 0.82, Box.Top + Side * 0.24,
    Look);
end;
{$ENDREGION}

{ the cell just added is made smaller where its text does not fit }
procedure MarkShrunk(AImage: TBandImage; ACell: TReportTableCell; const ASource: string; AIndent: Double);
begin
  var Placed := AImage.Marks.Last;
  if (ACell.Overflow = ofCut) or (Placed.Box = nil) then
    Exit;
  Placed.Box[0].Overflow := ACell.Overflow;
  Placed.Box[0].Source := ASource;
  Placed.Box[0].IsHtml := ACell.Html;
  Placed.Box[0].IsVertical := ACell.Vertical;
  Placed.Box[0].Wrap := ACell.Wrap;
  Placed.Box[0].LineSpacing := ACell.LineSpacing;
  Placed.Box[0].Indent := AIndent;
  AImage.Marks[AImage.Marks.Count - 1] := Placed;
end;

{ the sides that are not as the frame of the cell just added, and its diagonal }
procedure MarkLines(AImage: TBandImage; ACell: TReportTableCell; const ALook: TTextLook);
const
  UsualWidth = 0.2;
begin
  if not ACell.Vertical and (ACell.Diagonal = dgNone) and (ACell.Borders.Count = 0) then
    Exit;

  var Placed := AImage.Marks.Last;
  Placed.Mark.Cell[0].Vertical := ACell.Vertical and not ACell.Html;
  Placed.Mark.Cell[0].Diagonal := ACell.Diagonal;
  Placed.Mark.Cell[0].DiagonalEdge := EdgeOf(ALook);
  if ALook.FrameWidth <= 0 then
    Placed.Mark.Cell[0].DiagonalEdge.Width := UsualWidth;
  for var Line in ACell.Borders do
  begin
    var Edge := EdgeOf(ALook);
    if Edge.Width <= 0 then
      Edge.Width := UsualWidth;
    var Sides: TReportSides;
    if not ParseReportBorder(Line, Sides, Edge.Style, Edge.Width, Edge.Color) then
      Continue;
    for var Side in Sides do
      if Edge.Width > 0 then
      begin
        Include(Placed.Mark.Cell[0].Frame, Side);
        Placed.Mark.Cell[0].Edges[Side] := Edge;
      end
      else
        Exclude(Placed.Mark.Cell[0].Frame, Side);
  end;
  AImage.Marks[AImage.Marks.Count - 1] := Placed;
end;

{ the cell just added is over several rows }
procedure MarkMerged(AImage: TBandImage; AMerged: Boolean);
begin
  if not AMerged then
    Exit;
  var Placed := AImage.Marks.Last;
  Placed.Box[0].Merged := True;
  AImage.Marks[AImage.Marks.Count - 1] := Placed;
end;

function TReportEngine.AddDigits(AImage: TBandImage; AItem: TReportItem; ACell: TReportTableCell;
  const ABounds: TReportRect; const ALook: TTextLook; const AText, ASignAs: string; AMerged: Boolean): Boolean;
begin
  { the places are the thousands' separators }
  var Letters := Trim(AText).Replace(',', '').Replace(' ', '');
  if (Length(Letters) > ACell.Digits) or (Pos(#10, Letters) > 0) then
    Exit(False);

  var Width := ABounds.Width / ACell.Digits;
  for var I := 0 to ACell.Digits - 1 do
  begin
    var Place := I - (ACell.Digits - Length(Letters));
    var Letter := if Place >= 0 then Letters[Place + 1] else '';
    { a digit is a number in a file of cells, too }
    var Value: Variant := Null;
    if (Letter >= '0') and (Letter <= '9') then
      Value := StrToInt(Letter);
    var Parts: TArray<TReportCellPart>;
    AddCell(AImage, AItem, TReportRect.Make(ABounds.Left + I * Width, ABounds.Top, Width, ABounds.Height), ALook,
      LayoutText(False, ALook, Letter, Width, wrNone, ACell.LineSpacing, Parts), Letter, '', Value, haCenter,
      ACell.VertAlign, 0, 0, False);
    MarkLines(AImage, ACell, ALook);

    { between two places the frame's line, whatever the cell's own sides are }
    var Placed := AImage.Marks.Last;
    Placed.Mark.Cell[0].Diagonal := dgNone;
    Placed.Mark.Cell[0].Vertical := False;
    for var Side in [rsLeft, rsRight] do
    begin
      if I = (if Side = rsLeft then 0 else ACell.Digits - 1) then
        Continue;
      Placed.Mark.Cell[0].Edges[Side] := EdgeOf(ALook);
      if ALook.Frame <> [] then
        Include(Placed.Mark.Cell[0].Frame, Side)
      else
        Exclude(Placed.Mark.Cell[0].Frame, Side);
    end;
    if I = 0 then
    begin
      Placed.Mark.Cell[0].SignAs := ASignAs;
      Placed.Box[0].SignText := Letters;
    end;
    AImage.Marks[AImage.Marks.Count - 1] := Placed;
    MarkMerged(AImage, AMerged);
  end;
  Result := True;
end;

{ the mark just added is a link }
{ the marks and the tables' headers from there on are not drawn on these }
procedure HideMarks(AImage: TBandImage; AFirstMark, AFirstSection: Integer; AOutputs: TReportOutputs);
begin
  if AOutputs = [] then
    Exit;
  for var I := AFirstMark to AImage.Marks.Count - 1 do
  begin
    var Placed := AImage.Marks[I];
    Placed.Mark.HiddenOn := Placed.Mark.HiddenOn + AOutputs;
    AImage.Marks[I] := Placed;
  end;
  for var I := AFirstSection to High(AImage.Sections) do
    for var J := 0 to High(AImage.Sections[I].Header) do
      AImage.Sections[I].Header[J].Mark.HiddenOn := AImage.Sections[I].Header[J].Mark.HiddenOn + AOutputs;
  for var I := AFirstSection to High(AImage.Sections) do
    AImage.Sections[I].HiddenOn := AImage.Sections[I].HiddenOn + AOutputs;
end;

{ where the last line of a text ends, and its middle; False: turned or without a line }
function TextEnd(AHorzAlign: TReportHorzAlign; AVertAlign: TReportVertAlign; APadding, AAngle: Double;
  const ABounds: TReportRect; const ALayout: TReportTextLayout; out ALeft, AMiddle: Double): Boolean; overload;
begin
  Result := (AAngle = 0) and (ALayout.Lines <> nil);
  if not Result then
    Exit;
  var Room := ABounds.Width - 2 * APadding;
  var Width := Min(ALayout.Lines[High(ALayout.Lines)].Width, Room);
  var From := ABounds.Left + APadding;
  ALeft := if AHorzAlign = haRight then From + Room else if AHorzAlign = haCenter then
    From + (Room + Width) / 2 else From + Width;
  var Bottom := if AVertAlign = vaBottom then ABounds.Bottom - APadding else if AVertAlign = vaMiddle then
    ABounds.Top + (ABounds.Height + ALayout.Height) / 2 else ABounds.Top + APadding + ALayout.Height;
  var LastLine := High(ALayout.Lines);
  if ALayout.Lines[LastLine].HasAlign then
    ALeft := if ALayout.Lines[LastLine].Align = haRight then From + Room else
      if ALayout.Lines[LastLine].Align = haCenter then From + (Room + Width) / 2 else From + Width;
  if ALeft < From + Room then
    ALeft := ALeft + ALayout.Lines[LastLine].Indent;
  AMiddle := Bottom - (if ALayout.IsRich then ALayout.Lines[LastLine].Height else ALayout.LineHeight) / 2;
end;

function TextEnd(AItem: TReportTextItem; const ABounds: TReportRect; const ALayout: TReportTextLayout;
  out ALeft, AMiddle: Double): Boolean; overload;
begin
  Result := TextEnd(AItem.HorzAlign, AItem.VertAlign, AItem.Padding, AItem.Angle, ABounds, ALayout, ALeft, AMiddle);
end;

{ where the first of the lines begins, and the middle of the first line }
procedure TextStart(AHorzAlign: TReportHorzAlign; AVertAlign: TReportVertAlign; APadding: Double;
  const ABounds: TReportRect; const ALayout: TReportTextLayout; out ALeft, AMiddle: Double);
begin
  var Inner := TReportRect.Make(ABounds.Left + APadding, ABounds.Top + APadding, ABounds.Width - 2 * APadding,
    ABounds.Height - 2 * APadding);
  ALeft := Inner.Right;
  for var Line in ALayout.Lines do
  begin
    var Align := if Line.HasAlign then Line.Align else AHorzAlign;
    var Free := Max(Inner.Width - Line.Indent - Line.Width, 0);
    ALeft := Min(ALeft, Inner.Left + Line.Indent + (if Align = haCenter then Free / 2 else if Align = haRight then Free else 0));
  end;
  var Free := Max(Inner.Height - ALayout.Height, 0);
  AMiddle := Inner.Top + (if AVertAlign = vaMiddle then Free / 2 else if AVertAlign = vaBottom then Free else 0) +
    ALayout.HeightOf(0) / 2;
end;

{$REGION 'the seal'}
procedure TReportEngine.AddStamp(AImage: TBandImage; AItem: TReportStampItem; const ABounds: TReportRect);
const
  { designed: a name for the look of it }
  SampleName = '홍길동';
  SampleCompany = '주식회사한빛';
begin
  if not Assigned(ReportStampDrawer) then
  begin
    if FDesigning then
      AddCaption(AImage, AItem, ABounds, AItem.TypeName)
    else
      FPages.Warnings.Add(SRes(@SReportNoStamps));
    Exit;
  end;

  var Stamp := Default(TReportStampData);
  Stamp.Kind := AItem.Kind;
  if not FDesigning then
  begin
    Stamp.Text := Trim(TemplateOf(AItem.Text).Evaluate(Self, ''));
    Stamp.Title := Trim(TemplateOf(AItem.Title).Evaluate(Self, ''));
  end
  else
  begin
    Stamp.Text := if (AItem.Text <> '') and not ReportTextHasField(AItem.Text) then AItem.Text else
      if AItem.Kind in [skRound, skOval] then SampleName else SampleCompany;
    Stamp.Title := AItem.Title;
  end;

  try
    if (AItem.Value <> '') and not FDesigning then
      Stamp.Picture := ReportValueToBytes(ExpressionOf(AItem.Value).Evaluate(Self))
    else if AItem.Data <> '' then
      Stamp.Picture := ReportValueToBytes(AItem.Data);
  except
    on Error: Exception do
      FPages.Warnings.Add(SRes(@SReportImageBad, [Error.Message]));
  end;
  if (Stamp.Text = '') and (Stamp.Picture = nil) then
    Exit;

  Stamp.FontName := AItem.FontName;
  Stamp.Color := ReportColorOf(AItem.Color, 0);
  Stamp.Tilt := AItem.Tilt;
  Stamp.Wear := AItem.Wear;
  { turned, its corners are past its bounds }
  Stamp.Margin := Max(ABounds.Width, ABounds.Height) * 0.1;
  Stamp.Width := ABounds.Width + 2 * Stamp.Margin;
  Stamp.Height := ABounds.Height + 2 * Stamp.Margin;
  AddMark(AImage, NewMark(rmImage, TReportRect.Make(ABounds.Left - Stamp.Margin, ABounds.Top - Stamp.Margin,
    Stamp.Width, Stamp.Height), AItem), ABounds.Top, ABounds.Bottom);
  var Placed := AImage.Marks.Last;
  Placed.Stamp := [Stamp];
  AImage.Marks[AImage.Marks.Count - 1] := Placed;
end;

{ the same seal once, however often it is pressed; -1: its scan cannot be read }
function TReportEngine.StampPicture(const AStamp: TReportStampData): Integer;
begin
  { FNV-1a over the scan }
  var Mixed: UInt64 := UInt64($CBF29CE484222325);
  {$push}{$Q-}{$R-}
  for var Each in AStamp.Picture do
    Mixed := (Mixed xor Each) * UInt64($100000001B3);
  {$pop}
  var Key := 'stamp'#1 + string.Join(#1, [IntToStr(Ord(AStamp.Kind)), AStamp.Text, AStamp.Title, AStamp.FontName,
    IntToHex(AStamp.Color, 8), FormatFloat('0.###', AStamp.Width), FormatFloat('0.###', AStamp.Height),
    FormatFloat('0.###', AStamp.Tilt), IntToStr(AStamp.Wear), IntToStr(Length(AStamp.Picture)), IntToHex(Int64(Mixed), 16)]);
  var Picture: TBytes;
  if not FCharts.TryGetValue(Key, Picture) then
  begin
    var Stamp := AStamp;
    var Svg: TReportSvg;
    if (Stamp.Picture <> nil) and SvgOf(Stamp.Picture, Svg) then
    begin
      var Scale := Min(Stamp.Width / Svg.Width, Stamp.Height / Svg.Height);
      Stamp.Picture := SvgPicture(Svg, Stamp.Text, Svg.Width * Scale, Svg.Height * Scale);
      if Stamp.Picture = nil then
        Exit(-1);
    end;
    Picture := ReportStampDrawer(Stamp);
    FCharts.Add(Key, Picture);
    if Picture = nil then
      FPages.Warnings.Add(SRes(@SReportImageBad, [AStamp.Text]));
  end;
  Result := if Picture = nil then -1 else FPages.AddImage(Picture);
end;
{$ENDREGION}

{$REGION 'the chart'}
{ the rows of the table, totalled by category and series, both in the order the rows bring them }
procedure TReportEngine.ReadChart(AItem: TReportChartItem; var AChart: TReportChartData);

  function PlaceOf(APlaces: TDictionary<string, Integer>; var ANames: TArray<string>; const AName: string): Integer;
  begin
    if not APlaces.TryGetValue(AName, Result) then
    begin
      Result := Length(ANames);
      ANames := ANames + [AName];
      APlaces.Add(AName, Result);
    end;
  end;

begin
  var Expressions: TArray<string>;
  SetLength(Expressions, AItem.Values.Count);
  var SeriesPlaces := TDictionary<string, Integer>.Create;
  var CategoryPlaces := TDictionary<string, Integer>.Create;
  var Cells := TDictionary<Int64, TTotalState>.Create;
  var Context := NewContext(nil, TableOf(AItem.Table, AItem));
  var Before := FContexts;
  try
    for var I := 0 to AItem.Values.Count - 1 do
    begin
      var Caption: string;
      TReportChartItem.SplitValue(AItem.Values[I], Expressions[I], Caption);
      if AItem.SeriesBy = '' then
        AChart.Series := AChart.Series + [Caption];
    end;
    if AItem.SeriesBy <> '' then
      SetLength(Expressions, Min(Length(Expressions), 1));

    SelectRows(Context, AItem.Link, AItem.Filter, AItem.Sort);
    Push(Context);
    for var I := 0 to High(Context.Rows) do
    begin
      Context.Current := I;
      var Category := PlaceOf(CategoryPlaces, AChart.Categories, if AItem.Category = '' then IntToStr(I + 1) else
        FormatReportValue(ExpressionOf(AItem.Category).Evaluate(Self), ''));
      for var J := 0 to High(Expressions) do
      begin
        var Series := if AItem.SeriesBy = '' then J else PlaceOf(SeriesPlaces, AChart.Series,
          FormatReportValue(ExpressionOf(AItem.SeriesBy).Evaluate(Self), ''));
        var Value := ExpressionOf(Expressions[J]).Evaluate(Self);
        if ReportValueIsNull(Value) then
          Continue;
        var CellKey := Int64(Series) shl 32 or Int64(Category);
        var Total: TTotalState;
        if not Cells.TryGetValue(CellKey, Total) then
          ClearTotal(Total);
        AddToTotal(Total, Value, True);
        if AItem.Total in [tkSum, tkAvg] then
          Total.Sum := Total.Sum + ReportNumberOf(Value);
        Cells.AddOrSetValue(CellKey, Total);
      end;
    end;

    SetLength(AChart.Values, Length(AChart.Series), Length(AChart.Categories));
    for var I := 0 to High(AChart.Series) do
      for var J := 0 to High(AChart.Categories) do
      begin
        var Total: TTotalState;
        AChart.Values[I, J] := if Cells.TryGetValue(Int64(I) shl 32 or Int64(J), Total) then
          Double(ReportNumberOf(TotalOf(Total, TotalKinds[AItem.Total]))) else NaN;
      end;
  finally
    FContexts := Before;
    Context.Free;
    Cells.Free;
    CategoryPlaces.Free;
    SeriesPlaces.Free;
  end;
end;

function TReportEngine.ChartPicture(const AChart: TReportChartData): Integer;
begin
  var Key := TStringBuilder.Create;
  try
    var AddText: TProc<string> :=
      procedure(AText: string)
      begin
        { its length first: no text can look like two }
        Key.Append(Length(AText)).Append(':').Append(AText);
      end;
    var AddNumber: TProc<Double> :=
      procedure(AValue: Double)
      begin
        Key.Append(IntToHex(PInt64(@AValue)^, 16));
      end;
    Key.Append(Ord(AChart.Kind)).Append(Ord(AChart.Stacked)).Append(Ord(AChart.ShowValues)).Append(Ord(AChart.ShowLegend));
    AddText(AChart.Title);
    AddText(AChart.Format);
    AddText(AChart.FontName);
    AddNumber(AChart.FontSize);
    AddNumber(AChart.Width);
    AddNumber(AChart.Height);
    Key.Append(IntToHex(AChart.Color, 8)).Append(IntToHex(AChart.Fill, 8));
    Key.Append(Length(AChart.Colors)).Append(',').Append(Length(AChart.Series)).Append(',').Append(Length(AChart.Categories));
    for var Color in AChart.Colors do
      Key.Append(IntToHex(Color, 8));
    for var Name in AChart.Categories do
      AddText(Name);
    for var I := 0 to High(AChart.Series) do
    begin
      AddText(AChart.Series[I]);
      for var Value in AChart.Values[I] do
        AddNumber(Value);
    end;

    var Picture: TBytes;
    if not FCharts.TryGetValue(Key.ToString, Picture) then
    begin
      Picture := ReportChartDrawer(AChart);
      FCharts.Add(Key.ToString, Picture);
    end;
    Result := FPages.AddImage(Picture);
  finally
    Key.Free;
  end;
end;

procedure TReportEngine.AddChart(AImage: TBandImage; AItem: TReportChartItem; const ABounds: TReportRect);
const
  Sample: array[0..3] of Double = (40, 65, 50, 80);
begin
  var Look := LookOf(AItem);
  if not Assigned(ReportChartDrawer) then
  begin
    AddBox(AImage, AItem, ABounds, Look);
    if FDesigning then
      AddCaption(AImage, AItem, ABounds, AItem.TypeName)
    else
      FPages.Warnings.Add(SRes(@SReportNoCharts));
    Exit;
  end;

  var Chart := Default(TReportChartData);
  Chart.Kind := AItem.Kind;
  Chart.Title := if FDesigning then AItem.Title else TemplateOf(AItem.Title).Evaluate(Self, '');
  Chart.Stacked := AItem.Stacked;
  Chart.ShowValues := AItem.ShowValues;
  Chart.ShowLegend := AItem.ShowLegend;
  Chart.Format := AItem.Format;
  for var Color in AItem.Colors do
    Chart.Colors := Chart.Colors + [ReportColorOf(Color, 0)];
  Chart.FontName := Look.FontName;
  Chart.FontSize := Look.FontSize;
  Chart.Color := Look.Color;
  Chart.Fill := Look.Fill;
  Chart.Width := ABounds.Width;
  Chart.Height := ABounds.Height;
  if FDesigning then
  begin
    { its shape: there are no rows yet }
    Chart.Categories := ['A', 'B', 'C', 'D'];
    for var I := 0 to Max(AItem.Values.Count, 1) - 1 do
    begin
      var Expression := '';
      var Caption := '';
      if I < AItem.Values.Count then
        TReportChartItem.SplitValue(AItem.Values[I], Expression, Caption);
      Chart.Series := Chart.Series + [Caption];
      var Heights: TArray<Double>;
      SetLength(Heights, Length(Sample));
      for var J := 0 to High(Sample) do
        Heights[J] := Sample[(I + J) mod Length(Sample)];
      Chart.Values := Chart.Values + [Heights];
    end;
  end
  else
    ReadChart(AItem, Chart);

  if (Chart.Categories <> nil) and (Chart.Width > 1) and (Chart.Height > 1) then
  begin
    AddMark(AImage, NewMark(rmImage, ABounds, AItem), ABounds.Top, ABounds.Bottom);
    var Placed := AImage.Marks.Last;
    Placed.Chart := [Chart];
    AImage.Marks[AImage.Marks.Count - 1] := Placed;
  end;
  { its frame over the picture }
  Look.Fill := 0;
  AddBox(AImage, AItem, ABounds, Look);
end;
{$ENDREGION}

{$REGION 'the cross table'}
function TReportEngine.BuildCrossTab(AItem: TReportCrossTabItem): TBandImage;
type
  TKeyList = TList<TArray<Variant>>;
  TCellWriter = reference to procedure(ATarget: TBandImage; ABounds: TReportRect; AValue: Variant; AFormat: string;
    AAlign: TReportHorzAlign; AKind, ARow, AColumn: string);

  function KeyOf(AFields: TStrings; out AText: string): TArray<Variant>;
  begin
    SetLength(Result, AFields.Count);
    AText := '';
    for var I := 0 to AFields.Count - 1 do
    begin
      Result[I] := ExpressionOf(AFields[I]).Evaluate(Self);
      AText := AText + FormatReportValue(Result[I], '') + #1;
    end;
  end;

  { the keys in order, and where each went }
  function SortKeys(AKeys: TKeyList): TArray<Integer>;
  begin
    SetLength(Result, AKeys.Count);
    for var I := 0 to High(Result) do
      Result[I] := I;
    if AItem.Sorted then
      TArray.Sort<Integer>(Result, TComparer<Integer>.Construct(
        function(const ALeft, ARight: Integer): Integer
        begin
          for var K := 0 to High(AKeys[ALeft]) do
          begin
            Result := CompareReportValues(AKeys[ALeft][K], AKeys[ARight][K]);
            if Result <> 0 then
              Exit;
          end;
          Result := ALeft - ARight;
        end));
  end;

  { the captions of a key, one behind the other; the totals' }
  function CaptionOf(AKeys: TKeyList; AKey: Integer): string;
  begin
    if AKey < 0 then
      Exit(AItem.TotalCaption);
    Result := '';
    for var K := 0 to High(AKeys[AKey]) do
      Result := Result + (if K = 0 then '' else ' / ') + FormatReportValue(AKeys[AKey][K], '');
  end;

  function SameUpTo(AKeys: TKeyList; AOne, AOther, ALevel: Integer): Boolean;
  begin
    Result := True;
    for var K := 0 to ALevel do
      if CompareReportValues(AKeys[AOne][K], AKeys[AOther][K]) <> 0 then
        Exit(False);
  end;

begin
  Result := TBandImage.Create;
  var RowKeys := TKeyList.Create;
  var ColumnKeys := TKeyList.Create;
  var RowPlaces := TDictionary<string, Integer>.Create;
  var ColumnPlaces := TDictionary<string, Integer>.Create;
  var Cells := TDictionary<Int64, TTotalState>.Create;
  var Context := NewContext(nil, TableOf(AItem.Table, AItem));
  var Before := FContexts;
  try
    { the totals: -1 is the totals' own row or column }
    SelectRows(Context, AItem.Link, AItem.Filter, '');
    Push(Context);
    for var I := 0 to High(Context.Rows) do
    begin
      Context.Current := I;
      var RowText, ColumnText: string;
      var RowKey := KeyOf(AItem.RowFields, RowText);
      var ColumnKey := KeyOf(AItem.ColumnFields, ColumnText);
      var RowPlace, ColumnPlace: Integer;
      if not RowPlaces.TryGetValue(RowText, RowPlace) then
      begin
        RowPlace := RowKeys.Add(RowKey);
        RowPlaces.Add(RowText, RowPlace);
      end;
      if not ColumnPlaces.TryGetValue(ColumnText, ColumnPlace) then
      begin
        ColumnPlace := ColumnKeys.Add(ColumnKey);
        ColumnPlaces.Add(ColumnText, ColumnPlace);
      end;

      var Value := if AItem.Value = '' then Null else ExpressionOf(AItem.Value).Evaluate(Self);
      for var CellRow in TArray<Integer>.Create(RowPlace, -1) do
        for var CellColumn in TArray<Integer>.Create(ColumnPlace, -1) do
        begin
          var CellKey := Int64(CellRow + 1) shl 32 or Int64(CellColumn + 1);
          var Total: TTotalState;
          if not Cells.TryGetValue(CellKey, Total) then
            ClearTotal(Total);
          var Counted := (AItem.Value = '') or not ReportValueIsNull(Value);
          AddToTotal(Total, Value, Counted);
          if not ReportValueIsNull(Value) and (AItem.Total in [tkSum, tkAvg]) then
            Total.Sum := Total.Sum + ReportNumberOf(Value);
          Cells.AddOrSetValue(CellKey, Total);
        end;
    end;
    FContexts := Before;

    var RowOrder := SortKeys(RowKeys);
    var ColumnOrder := SortKeys(ColumnKeys);
    if AItem.RowTotals and (ColumnKeys.Count > 0) then
      ColumnOrder := ColumnOrder + [-1];
    if AItem.ColumnTotals and (RowKeys.Count > 0) then
      RowOrder := RowOrder + [-1];

    var Look := LookOf(AItem);
    Look.Frame := [rsLeft, rsTop, rsRight, rsBottom];
    var HeaderLook := Look;
    HeaderLook.Fill := ReportColorOf(AItem.HeaderFill, 0);
    HeaderLook.Face := FPages.Fonts.Face(Look.FontName, True, Look.Italic);

    HeaderLook.Bold := True;

    var WriteCell: TCellWriter :=
      procedure(ATarget: TBandImage; ABounds: TReportRect; AValue: Variant; AFormat: string; AAlign: TReportHorzAlign;
        AKind, ARow, AColumn: string)
      begin
        var CellLook := if AKind <> 'value' then HeaderLook else Look;
        var Text := FormatReportValue(AValue, AFormat);
        if Trim(AItem.OnCellPrint) <> '' then
        begin
          var Subject := Default(TEventText);
          Subject.Element := AItem;
          Subject.Handler := AItem.OnCellPrint;
          Subject.Name := AItem.Name;
          Subject.TypeName := 'crossCell';
          Subject.Where := Format('@%.3f,%.3f', [ABounds.Left, ABounds.Top], TFormatSettings.Invariant);
          Subject.TellNames := ['kind', 'row', 'column'];
          Subject.TellValues := [AKind, ARow, AColumn];
          var IsShown := True;
          try
            TextBeforePrint(Subject, IsShown, Text, AValue, AFormat, CellLook, AAlign);
          except
            on Error: EReportScript do
            begin
              LocateAt(Error, FPrinting, Format('%s [%s, %s]', [if AItem.Name <> '' then AItem.Name else AItem.TypeName,
                ARow, AColumn]));
              raise;
            end;
          end;
          if not IsShown then
            Exit;
        end;
        AddCell(ATarget, AItem, ABounds, CellLook, LayoutReportText(FPages.Fonts, CellLook.Face, CellLook.FontSize,
          Text, ABounds.Width - 1.6, wrWord), Text, AFormat, AValue, AAlign, vaMiddle, 0.8, 0, True);
      end;

    { as many columns side by side as the width holds; the rest in a block below }
    var Levels := Max(AItem.ColumnFields.Count, 1);
    var RowHeaders := AItem.RowHeaderWidth * AItem.RowFields.Count;
    var PerBlock := Max(Trunc((AItem.Width - RowHeaders + Tolerance) / Max(AItem.CellWidth, 1)), 1);
    var BlockTop: Double := 0;
    var FirstColumn := 0;
    while FirstColumn < Length(ColumnOrder) do
    begin
      var LastColumn := Min(FirstColumn + PerBlock, Length(ColumnOrder)) - 1;
      var Header := TBandImage.Create;
      try
        if AItem.RowFields.Count > 0 then
          WriteCell(Header, TReportRect.Make(0, BlockTop, RowHeaders, Levels * AItem.RowHeight), '', '', haLeft,
            'corner', '', '');
        for var Level := 0 to Levels - 1 do
        begin
          var I := FirstColumn;
          while I <= LastColumn do
          begin
            var CellTop := BlockTop + Level * AItem.RowHeight;
            var CellLeft := RowHeaders + (I - FirstColumn) * AItem.CellWidth;
            if ColumnOrder[I] < 0 then
            begin
              if Level = 0 then
                WriteCell(Header, TReportRect.Make(CellLeft, CellTop, AItem.CellWidth, Levels * AItem.RowHeight),
                  AItem.TotalCaption, '', haCenter, 'column', '', AItem.TotalCaption);
              Inc(I);
              Continue;
            end;
            { equal ones above others are one cell }
            var Next := I + 1;
            if Level < Levels - 1 then
              while (Next <= LastColumn) and (ColumnOrder[Next] >= 0) and
                SameUpTo(ColumnKeys, ColumnOrder[I], ColumnOrder[Next], Level) do
                Inc(Next);
            var Caption := if AItem.ColumnFields.Count = 0 then Null else ColumnKeys[ColumnOrder[I]][Level];
            WriteCell(Header, TReportRect.Make(CellLeft, CellTop, (Next - I) * AItem.CellWidth, AItem.RowHeight), Caption, '',
              haCenter, 'column', '', FormatReportValue(Caption, ''));
            I := Next;
          end;
        end;

        var Section := Default(TBandSection);
        Section.Top := BlockTop;
        Section.HeaderHeight := Levels * AItem.RowHeight;
        Section.Header := Header.Marks.ToArray;
        Section.Breaks := nil;
        Result.Marks.AddRange(Section.Header);

        var RowTop := BlockTop + Section.HeaderHeight;
        for var I := 0 to High(RowOrder) do
        begin
          var IsTotal := RowOrder[I] < 0;
          if IsTotal then
          begin
            if AItem.RowFields.Count > 0 then
              WriteCell(Result, TReportRect.Make(0, RowTop, RowHeaders, AItem.RowHeight), AItem.TotalCaption, '',
                haCenter, 'row', AItem.TotalCaption, '');
          end
          else
            for var Level := 0 to AItem.RowFields.Count - 1 do
            begin
              { the outer ones once, over the rows they share }
              if (Level < AItem.RowFields.Count - 1) and (I > 0) and
                SameUpTo(RowKeys, RowOrder[I], RowOrder[I - 1], Level) then
                Continue;
              var Next := I + 1;
              if Level < AItem.RowFields.Count - 1 then
                while (Next <= High(RowOrder)) and (RowOrder[Next] >= 0) and
                  SameUpTo(RowKeys, RowOrder[I], RowOrder[Next], Level) do
                  Inc(Next);
              var MarksBefore := Result.Marks.Count;
              WriteCell(Result, TReportRect.Make(Level * AItem.RowHeaderWidth, RowTop, AItem.RowHeaderWidth,
                (Next - I) * AItem.RowHeight), RowKeys[RowOrder[I]][Level], '', haLeft, 'row',
                FormatReportValue(RowKeys[RowOrder[I]][Level], ''), '');
              { a cell the script left out is no mark }
              if (Next - I > 1) and (Result.Marks.Count > MarksBefore) then
                MarkMerged(Result, True);
            end;

          for var J := FirstColumn to LastColumn do
          begin
            var Total: TTotalState;
            var Caption: Variant := Null;
            if Cells.TryGetValue(Int64(RowOrder[I] + 1) shl 32 or Int64(ColumnOrder[J] + 1), Total) then
              Caption := TotalOf(Total, TotalKinds[AItem.Total]);
            WriteCell(Result, TReportRect.Make(RowHeaders + (J - FirstColumn) * AItem.CellWidth, RowTop, AItem.CellWidth,
              AItem.RowHeight), Caption, AItem.Format, haRight,
              if IsTotal or (ColumnOrder[J] < 0) then 'total' else 'value', CaptionOf(RowKeys, RowOrder[I]),
              CaptionOf(ColumnKeys, ColumnOrder[J]));
          end;
          RowTop := RowTop + AItem.RowHeight;
          Section.Breaks := Section.Breaks + [RowTop];
        end;

        Section.Bottom := RowTop;
        Result.Sections := Result.Sections + [Section];
        Result.Height := RowTop;
        BlockTop := RowTop + 3;
        FirstColumn := LastColumn + 1;
      finally
        Header.Free;
      end;
    end;
  finally
    FContexts := Before;
    Context.Free;
    Cells.Free;
    ColumnPlaces.Free;
    RowPlaces.Free;
    ColumnKeys.Free;
    RowKeys.Free;
  end;
end;
{$ENDREGION}

{$REGION 'the table'}
function HasPlaces(ACell: TReportTableCell): Boolean;
begin
  Result := (ACell.Digits > 1) and not ACell.Html and not ACell.HasItems;
end;

procedure IndentLines(var ALayout: TReportTextLayout; AIndent: Double);
begin
  if AIndent = 0 then
    Exit;
  ALayout.Lines := Copy(ALayout.Lines);
  for var I := 0 to High(ALayout.Lines) do
    ALayout.Lines[I].Indent := ALayout.Lines[I].Indent + AIndent;
end;

function MergesSame(ACell: TReportTableCell): Boolean;
begin
  Result := ACell.MergeSame and not HasPlaces(ACell) and not ACell.HasItems;
end;

const
  { between a check box and its text }
  CheckGap = 1;

function TReportEngine.CheckSide(ACell: TReportTableCell; const ALook: TTextLook; AHasText: Boolean): Double;
const
  Usual = 5;
  { a letter's height, of its line's }
  OfLine = 0.85;
begin
  var Item := ACell.Item;
  Result := if (Item.Width > 0) and (Item.Height > 0) then Min(Item.Width, Item.Height) else Max(Item.Width, Item.Height);
  if Result > 0 then
    Exit;
  Result := Usual;
  if AHasText then
    Result := Min(Result, OfLine * LayoutReportText(FPages.Fonts, ALook.Face, ALook.FontSize, '0', 100, wrNone).LineHeight);
end;

procedure TReportEngine.AddCellItem(AImage: TBandImage; ATable: TReportTableItem; ACell: TReportTableCell;
  const AArea: TReportRect; const ALook: TTextLook; const ALayout: TReportTextLayout; AAlign: TReportHorzAlign;
  const AText: string; AIndent: Double; const AChange: TItemChange);
const
  { a code wants white around it }
  LeastAroundCode = 1;
  UsualSeal = 16;
  { of the cell: not on its lines }
  SealOfCell = 0.9;
  { of the seal: how far past the end of the name it goes }
  SealPastText = 0.7;
begin
  var Item := ACell.Item;
  { a name to come and none here: no seal }
  if (Item is TReportStampItem) and (Trim(ACell.Text) <> '') and (Trim(AText) = '') then
    Exit;

  var Around := if Item is TReportBarcodeItem then Max(ACell.Padding, LeastAroundCode) else ACell.Padding;
  var Room := TReportRect.Make(AArea.Left + Around, AArea.Top + Around, Max(AArea.Width - 2 * Around, 0),
    Max(AArea.Height - 2 * Around, 0));
  var Place := Room;
  if Item is TReportStampItem then
  begin
    var Side := Min(UsualSeal, SealOfCell * Min(AArea.Width, AArea.Height));
    Place.Width := if Item.Width > 0 then Item.Width else if Item.Height > 0 then Item.Height else Side;
    Place.Height := if Item.Height > 0 then Item.Height else Place.Width;
  end
  else if Item is TReportCheckItem then
  begin
    Place.Width := Min(CheckSide(ACell, ALook, AIndent > 0), Min(Room.Width, Room.Height));
    Place.Height := Place.Width;
  end
  else
  begin
    if Item.Width > 0 then
      Place.Width := Min(Item.Width, Room.Width);
    if Item.Height > 0 then
      Place.Height := Min(Item.Height, Room.Height);
  end;
  if (Place.Width <= 0) or (Place.Height <= 0) then
    Exit;

  if AAlign in [haCenter, haDistribute] then
    Place.Left := Room.Left + (Room.Width - Place.Width) / 2
  else if AAlign = haRight then
    Place.Left := Room.Left + Room.Width - Place.Width;
  if ACell.VertAlign = vaMiddle then
    Place.Top := Room.Top + (Room.Height - Place.Height) / 2
  else if ACell.VertAlign = vaBottom then
    Place.Top := Room.Top + Room.Height - Place.Height;

  var TextLeft, TextMiddle: Double;
  if AIndent > 0 then
  begin
    TextStart(AAlign, ACell.VertAlign, ACell.Padding, AArea, ALayout, TextLeft, TextMiddle);
    Place.Left := TextLeft - AIndent;
    Place.Top := TextMiddle - Place.Height / 2;
  end
  else if (Item is TReportStampItem) and not ACell.Vertical and (Trim(AText) <> '') and TextEnd(AAlign, ACell.VertAlign,
    ACell.Padding, ACell.Angle, AArea, ALayout, TextLeft, TextMiddle) then
  begin
    { on the end of the name, within the cell where it has the room }
    Place.Left := Max(Min(TextLeft + (SealPastText - 1) * Place.Width, AArea.Right - Place.Width), AArea.Left);
    Place.Top := TextMiddle - Place.Height / 2;
    if Place.Height <= AArea.Height then
      Place.Top := EnsureRange(Place.Top, AArea.Top, AArea.Bottom - Place.Height);
  end;
  Place.Left := Place.Left + Item.Left;
  Place.Top := Place.Top + Item.Top;

  var CellMark := AImage.Marks.Count - 1;
  if Item is TReportImageItem then
    AddImage(AImage, TReportImageItem(Item), Place)
  else if Item is TReportBarcodeItem then
    AddBarcode(AImage, TReportBarcodeItem(Item), Place, AChange)
  else if Item is TReportCheckItem then
    AddCheck(AImage, TReportCheckItem(Item), Place, AChange)
  else if Item is TReportStampItem then
    AddStamp(AImage, TReportStampItem(Item), Place);

  { A file of cells has the picture over the cell; the rest is said by the cell: a check box and a code's letters as
    text, no lines for a box }
  var Whole := AImage.Marks[CellMark];
  var IsExported := roExport in Item.ShowOn;
  for var I := AImage.Marks.Count - 1 downto CellMark + 1 do
  begin
    var Placed := AImage.Marks[I];
    if Placed.Mark.Kind = rmCell then
    begin
      AImage.Marks.Delete(I);
      Continue;
    end;
    if Placed.Mark.Kind in [rmImage, rmBars] then
      Continue;
    if (Placed.Mark.Kind = rmText) and (Item is TReportBarcodeItem) and IsExported and not FDesigning and
      (Whole.Mark.Cell[0].Text = '') then
    begin
      Whole.Mark.Cell[0].Text := Placed.Mark.Text;
      Whole.Mark.Cell[0].HorzAlign := haCenter;
      Whole.Mark.Cell[0].VertAlign := vaBottom;
      AImage.Marks[CellMark] := Whole;
    end;
    Placed.Mark.Source := NativeUInt(ATable);
    AImage.Marks[I] := Placed;
  end;
  if not FDesigning then
    HideMarks(AImage, CellMark + 1, Length(AImage.Sections), [roPreview, roPrint, roExport] - Item.ShowOn);
end;

procedure MoveMarks(AFrom, AInto: TBandImage; ALeft, ATop: Double); forward;

{ What a cell has wherever it was put, moved to the cell. A file of cells has the pictures over the cell, and what the
  texts and the check boxes say after the cell's own text; it has no lines and boxes inside a cell }
procedure AddContent(AImage: TBandImage; ATable: TReportTableItem; ACellMark: Integer; AContent: TBandImage; ALeft, ATop: Double);
begin
  var Lines := TList<TReportMark>.Create;
  try
    var TextSources := TDictionary<NativeUInt, Boolean>.Create;
    try
      var First := AImage.Marks.Count;
      MoveMarks(AContent, AImage, ALeft, ATop);
      for var I := First to AImage.Marks.Count - 1 do
      begin
        var Mark := AImage.Marks[I].Mark;
        if (Mark.Kind = rmCell) and (Mark.Cell[0].Text <> '') and not (roExport in Mark.HiddenOn) then
          Lines.Add(Mark);
        if (Mark.Kind = rmCell) and (TObject(Mark.Source) is TReportTextItem) then
          TextSources.AddOrSetValue(Mark.Source, True);
      end;
      for var I := First to AImage.Marks.Count - 1 do
      begin
        var Placed := AImage.Marks[I];
        if Placed.Mark.Kind = rmCell then
          Include(Placed.Mark.HiddenOn, roExport);
        if not (Placed.Mark.Kind in [rmImage, rmBars]) and not TextSources.ContainsKey(Placed.Mark.Source) then
          Placed.Mark.Source := NativeUInt(ATable);
        AImage.Marks[I] := Placed;
      end;
    finally
      TextSources.Free;
    end;
    if Lines.Count = 0 then
      Exit;

    { as they are read }
    Lines.Sort(TComparer<TReportMark>.Construct(
      function(const AOne, AOther: TReportMark): Integer
      begin
        Result := CompareValue(AOne.Bounds.Top, AOther.Bounds.Top, Tolerance);
        if Result = 0 then
          Result := CompareValue(AOne.Bounds.Left, AOther.Bounds.Left);
      end));
    var Whole := AImage.Marks[ACellMark];
    Whole.Mark.Cell := Copy(Whole.Mark.Cell);
    var Text := Whole.Mark.Cell[0].Text;
    var RowMiddle := -MaxDouble;
    for var Line in Lines do
    begin
      if Text <> '' then
        Text := Text + (if Line.Bounds.Top < RowMiddle then ' ' else #10);
      Text := Text + Line.Cell[0].Text;
      RowMiddle := Max(RowMiddle, Line.Bounds.Top + Line.Bounds.Height / 2);
    end;
    Whole.Mark.Cell[0].Text := Text;
    Whole.Mark.Cell[0].Value := Null;
    Whole.Mark.Cell[0].Parts := nil;
    AImage.Marks[ACellMark] := Whole;
  finally
    Lines.Free;
  end;
end;

function CellPlaceText(ATable: TReportTableItem; const APlace: TReportCellPlace): string;
begin
  Result := Format('%s [%d, %d]', [if ATable.Name <> '' then ATable.Name else ATable.TypeName, APlace.Row + 1,
    APlace.Column + 1]);
end;

function TRowContext.RecordCount: Integer;
begin
  Result := if RowStarts = nil then Length(Rows) else Length(RowStarts);
end;

function TRowContext.FirstOf(ARecord: Integer): Integer;
begin
  Result := if (ARecord <= High(RowStarts)) and (ARecord >= 0) then RowStarts[ARecord] else ARecord;
end;

function TRowContext.LastOf(ARecord: Integer): Integer;
begin
  Result := if RowStarts = nil then ARecord else if ARecord < High(RowStarts) then RowStarts[ARecord + 1] - 1 else
    High(Rows);
end;

{ the rows that are one of the table's brought together, each where the first of them is; within the table's groups }
procedure TReportEngine.JoinRows(AContext: TRowContext; const ARowBy: string);
begin
  var Joined := TDictionary<string, Integer>.Create;
  var Lists := TObjectList<TList<Integer>>.Create;
  try
    for var I := 0 to High(AContext.Rows) do
    begin
      AContext.Current := I;
      var Key := '';
      { the last group is the row itself }
      for var J := 0 to High(AContext.Groups) - 1 do
        Key := Key + FormatReportValue(ExpressionOf(AContext.Groups[J].Header.Expression).Evaluate(Self), '') + #1;
      Key := Key + FormatReportValue(ExpressionOf(ARowBy).Evaluate(Self), '');
      var Place: Integer;
      if not Joined.TryGetValue(Key, Place) then
      begin
        Place := Lists.Add(TList<Integer>.Create);
        Joined.Add(Key, Place);
      end;
      Lists[Place].Add(AContext.Rows[I]);
    end;

    var Ordered: TArray<Integer>;
    SetLength(Ordered, Length(AContext.Rows));
    SetLength(AContext.RowStarts, Lists.Count);
    var Next := 0;
    for var I := 0 to Lists.Count - 1 do
    begin
      AContext.RowStarts[I] := Next;
      for var Row in Lists[I] do
      begin
        Ordered[Next] := Row;
        Inc(Next);
      end;
    end;
    AContext.Rows := Ordered;
    AContext.Current := 0;
  finally
    Lists.Free;
    Joined.Free;
  end;
end;

{ the values there are, in order, and which one each row has. A row without a value has no column }
procedure TReportEngine.FindColumns(AContext: TRowContext; const ARepeatBy, ARepeatSort: string);
begin
  var Known := TDictionary<string, Integer>.Create;
  var Keys: TArray<Variant>;
  try
    SetLength(AContext.ColumnOf, Length(AContext.Rows));
    for var I := 0 to High(AContext.Rows) do
    begin
      AContext.Current := I;
      AContext.ColumnOf[I] := -1;
      var Value := ExpressionOf(ARepeatBy).Evaluate(Self);
      if ReportValueIsNull(Value) then
        Continue;
      var Key := FormatReportValue(Value, '');
      var Place: Integer;
      if not Known.TryGetValue(Key, Place) then
      begin
        Place := Length(Keys);
        Known.Add(Key, Place);
        Keys := Keys + [if Trim(ARepeatSort) = '' then Value else ExpressionOf(ARepeatSort).Evaluate(Self)];
      end;
      AContext.ColumnOf[I] := Place;
    end;
    AContext.Current := 0;

    var Order: TArray<Integer>;
    SetLength(Order, Length(Keys));
    for var I := 0 to High(Order) do
      Order[I] := I;
    TArray.Sort<Integer>(Order, TComparer<Integer>.Construct(
      function(const ALeft, ARight: Integer): Integer
      begin
        Result := CompareReportValues(Keys[ALeft], Keys[ARight]);
        if Result = 0 then
          Result := ALeft - ARight;
      end));
    var Places: TArray<Integer>;
    SetLength(Places, Length(Order));
    for var I := 0 to High(Order) do
      Places[Order[I]] := I;
    for var I := 0 to High(AContext.ColumnOf) do
      if AContext.ColumnOf[I] >= 0 then
        AContext.ColumnOf[I] := Places[AContext.ColumnOf[I]];
    AContext.ColumnCount := Length(Keys);
  finally
    Known.Free;
  end;
end;

procedure TReportEngine.PickColumn(AContext: TRowContext; AValue, ACurrent: Integer; ABlank: Boolean);
begin
  if (AContext = nil) or (AContext.ColumnOf = nil) then
    Exit;
  AContext.ColumnNow := AValue;
  AContext.Current := ACurrent;
  AContext.Blank := ABlank;
  if (AValue < 0) or ABlank then
    Exit;

  { those that SUM would take here }
  var First, Last: Integer;
  FindRange(AContext, AContext.Band, '', First, Last);
  for var I := Max(First, 0) to Last do
    if AContext.ColumnOf[I] = AValue then
    begin
      AContext.Current := I;
      Exit;
    end;
  AContext.Blank := True;
end;

function RepeatedColumn(ATable: TReportTableItem): Integer;
begin
  Result := -1;
  for var I := 0 to ATable.Columns.Count - 1 do
    if Trim(ATable.Columns[I].RepeatBy) <> '' then
      Exit(I);
end;

function TReportEngine.OpenTable(AItem: TReportTableItem): TRowContext;
begin
  var Band: TReportBand;
  if not FTableBands.TryGetValue(AItem, Band) then
  begin
    Band := TReportBand.Create;
    Band.Kind := rbData;
    Band.Table := AItem.Table;
    FTableBands.Add(AItem, Band);
    { its groups and its pages, for the totals of their rows }
    for var I := 0 to AItem.Groups.Count - 1 do
    begin
      var GroupHeader := Band.AddBand(rbGroupHeader);
      GroupHeader.Name := 'group' + IntToStr(I + 1);
      GroupHeader.Expression := AItem.Groups[I];
      Band.AddBand(rbGroupFooter).Group := GroupHeader.Name;
    end;
    if Trim(AItem.RowBy) <> '' then
    begin
      var RowBand := Band.AddBand(rbGroupHeader);
      RowBand.Name := 'row';
      RowBand.Expression := AItem.RowBy;
    end;
    Band.AddBand(rbPageFooter);
  end;

  var Before := FContexts;
  Result := NewContext(Band, TableOf(AItem.Table, AItem));
  try
    if (Before = nil) or not Before[High(Before)].Blank then
      SelectRows(Result, AItem.Link, AItem.Filter, AItem.Sort);
    Push(Result);
    FindGroups(Result);
    if Trim(AItem.RowBy) <> '' then
      JoinRows(Result, AItem.RowBy);
    var Repeated := RepeatedColumn(AItem);
    if Repeated >= 0 then
      FindColumns(Result, AItem.Columns[Repeated].RepeatBy, AItem.Columns[Repeated].RepeatSort);
  except
    FContexts := Before;
    Result.Free;
    raise;
  end;
end;

function TReportEngine.BuildTable(AItem: TReportTableItem): TBandImage;
const
  { between the columns that fit and the next ones under them }
  BelowGap = 3;
begin
  Result := TBandImage.Create;
  if (AItem.Rows.Count = 0) or (AItem.Columns.Count = 0) then
    Exit;

  { the columns there are; a cell of others alone is not there either }
  var Shown: TArray<Boolean>;
  SetLength(Shown, AItem.Columns.Count);
  var IsAny := False;
  for var I := 0 to High(Shown) do
  begin
    Shown[I] := FDesigning or IsTrue(AItem.Columns[I].VisibleIf);
    IsAny := IsAny or Shown[I];
  end;
  if not IsAny then
    Exit;
  var Edges := AItem.ColumnEdges(Shown);
  var First := RepeatedColumn(AItem);
  if FDesigning or (AItem.Table = '') then
    First := -1;

  if First < 0 then
  begin
    var Grid := Default(TTableGrid);
    Grid.Across := Edges;
    SetLength(Grid.Slots, AItem.Columns.Count);
    for var I := 0 to High(Grid.Slots) do
    begin
      Grid.Slots[I].Column := I;
      Grid.Slots[I].Value := -1;
    end;
    for var Place in AItem.Places do
      if Edges[Place.Column + Place.ColumnSpan] - Edges[Place.Column] > Tolerance then
      begin
        Grid.Places := Grid.Places + [Place];
        Grid.Values := Grid.Values + [-1];
      end;
    BuildGrid(Result, AItem, Grid);
    Exit;
  end;

  { those that repeat, the ones before them and the ones after them }
  var Last := First;
  while (Last < AItem.Columns.Count - 1) and (Trim(AItem.Columns[Last + 1].RepeatBy) <> '') do
    Inc(Last);
  var Wide := Edges[Last + 1] - Edges[First];
  var After := Edges[High(Edges)] - Edges[Last + 1];
  var Room := Max(ColumnWidth(FPrinting) - AItem.Left, AItem.Width);
  var Before := FContexts;
  var Context := OpenTable(AItem);
  var Total := if Wide > Tolerance then Context.ColumnCount else 0;
  FContexts := Before;
  Context.Free;

  var PerGrid := if Total = 0 then 1 else Max(Trunc((Room - Edges[First] + Tolerance) / Wide), 1);
  var Next := 0;
  var IsLast := False;
  repeat
    var Count := Min(PerGrid, Total - Next);
    { the columns after them once, where they have the room }
    IsLast := (Next + Count = Total) and ((Count = 0) or (Edges[First] + Count * Wide + After <= Room + Tolerance));

    var Grid := Default(TTableGrid);
    Grid.Across := [0];
    var AddSlot: TProc<Integer, Integer> :=
      procedure(AColumn, AValue: Integer)
      begin
        var Slot: TTableSlot;
        Slot.Column := AColumn;
        Slot.Value := AValue;
        Grid.Slots := Grid.Slots + [Slot];
        Grid.Across := Grid.Across + [Grid.Across[High(Grid.Across)] + Edges[AColumn + 1] - Edges[AColumn]];
      end;
    for var I := 0 to First - 1 do
      AddSlot(I, -1);
    for var J := Next to Next + Count - 1 do
      for var I := First to Last do
        AddSlot(I, J);
    if IsLast then
      for var I := Last + 1 to AItem.Columns.Count - 1 do
        AddSlot(I, -1);

    for var Place in AItem.Places do
    begin
      var IsOfValue := (Place.Column >= First) and (Place.Column + Place.ColumnSpan <= Last + 1);
      var I := 0;
      while I <= High(Grid.Slots) do
      begin
        if (Grid.Slots[I].Column < Place.Column) or (Grid.Slots[I].Column >= Place.Column + Place.ColumnSpan) then
        begin
          Inc(I);
          Continue;
        end;
        { over all of them, or a cell for each value }
        var Stop := I + 1;
        while (Stop <= High(Grid.Slots)) and (Grid.Slots[Stop].Column >= Place.Column) and
          (Grid.Slots[Stop].Column < Place.Column + Place.ColumnSpan) and
          (not IsOfValue or (Grid.Slots[Stop].Value = Grid.Slots[I].Value)) do
          Inc(Stop);
        if Grid.Across[Stop] - Grid.Across[I] > Tolerance then
        begin
          var Placed := Place;
          Placed.Column := I;
          Placed.ColumnSpan := Stop - I;
          { from left to right, as they are read }
          var Index := Length(Grid.Places);
          while (Index > 0) and (Grid.Places[Index - 1].Row = Placed.Row) and (Grid.Places[Index - 1].Column > I) do
            Dec(Index);
          Insert([Placed], Grid.Places, Index);
          Insert([if IsOfValue then Grid.Slots[I].Value else -1], Grid.Values, Index);
        end;
        I := Stop;
      end;
    end;
    if Next > 0 then
      Result.Height := Result.Height + BelowGap;
    BuildGrid(Result, AItem, Grid);
    Next := Next + Count;
  until IsLast;
end;

procedure LowerMark(var AMark: TBandMark; ABy: Double); forward;

{ the table once with these columns, under what AInto has }
procedure TReportEngine.BuildGrid(AInto: TBandImage; AItem: TReportTableItem; const AGrid: TTableGrid);
type
  { a column's cell that goes on as long as the text stays }
  TRunning = record
    { its mark; -1: none }
    Mark: Integer;
    Text: string;
    { where it began, what its text needs, the lowest of its rows }
    Top, Needed, Least: Double;
  end;
  { the marks of an item in a cell of the last row, and how much of a growth is over them }
  TRowItem = record
    First, Last: Integer;
    Share: Double;
  end;
begin
  var Grid := AGrid;
  var Across := Grid.Across;
  var FirstMark := AInto.Marks.Count;
  var Down := AItem.RowEdges;
  var TableLook := DocumentLook;
  ApplyStyle(TableLook, AItem);
  var Running: TArray<TRunning>;
  SetLength(Running, Length(Grid.Slots));
  for var I := 0 to High(Running) do
    Running[I].Mark := -1;
  var FirstData := 0;
  while (FirstData < AItem.Rows.Count) and (AItem.Rows[FirstData].Kind = rkHeader) do
    Inc(FirstData);
  var HeaderEnd := FirstData;

  { a page's own rows have the room that was left for them; empty ones may be higher }
  var IsFixed := False;
  var Stretch: Double := 0;
  { the rows AFirst..ALast once; Running is the captured state of the data rows }
  var Image := AInto;
  var Top := AInto.Height;
  var Bottom := Top;
  var Context: TRowContext := nil;
  { the band it stands in, for a script's error }
  var Owner := FPrinting;
  var Ends := TList<Double>.Create;
  var GroupEnds := TList<Double>.Create;
  var Held: TArray<TBandSpan>;
  { of the last record }
  var RowMark := FirstMark;
  var RowItems: TArray<TRowItem>;
  { a number of rows on a page is what was asked for: there each of them is high enough for the text }
  var GrowsAtEnd := AItem.RowsPerPage = 0;

  { The cells that went on over the rows end, but for the columns that are True. The last row has what their texts need
    beyond the rows they are over }
  var EndRuns: TProc<TArray<Boolean>> :=
    procedure(AGoesOn: TArray<Boolean>)
    begin
      var Missing: Double := 0;
      for var I := 0 to High(Running) do
        if (Running[I].Mark >= 0) and not ((I <= High(AGoesOn)) and AGoesOn[I]) then
          Missing := Max(Missing, Running[I].Needed - (Bottom - Running[I].Top));

      if Missing > Tolerance then
      begin
        var Before := Bottom;
        var Extend: TProc<Integer> :=
          procedure(AMark: Integer)
          begin
            var Placed := Image.Marks[AMark];
            if (Placed.Box = nil) or (Abs(Placed.Bottom - Before) > Tolerance) then
              Exit;
            Placed.Bottom := Placed.Bottom + Missing;
            Placed.Mark.Bounds.Height := Placed.Mark.Bounds.Height + Missing;
            Image.Marks[AMark] := Placed;
          end;
        for var One in Running do
          if (One.Mark >= 0) and (One.Mark < RowMark) then
            Extend(One.Mark);
        for var I := RowMark to Image.Marks.Count - 1 do
          Extend(I);
        for var One in RowItems do
          for var I := One.First to One.Last do
          begin
            var Placed := Image.Marks[I];
            LowerMark(Placed, Missing * One.Share);
            Image.Marks[I] := Placed;
          end;
        Bottom := Bottom + Missing;
        if (Ends.Count > 0) and (Abs(Ends.Last - Before) <= Tolerance) then
          Ends[Ends.Count - 1] := Bottom;
        if (GroupEnds.Count > 0) and (Abs(GroupEnds.Last - Before) <= Tolerance) then
          GroupEnds[GroupEnds.Count - 1] := Bottom;
      end;

      for var I := 0 to High(Running) do
        if (Running[I].Mark >= 0) and not ((I <= High(AGoesOn)) and AGoesOn[I]) then
        begin
          if Running[I].Needed > Running[I].Least + Tolerance then
          begin
            var Span: TBandSpan;
            Span.First := Running[I].Top;
            Span.Last := Min(Running[I].Top + Running[I].Needed, Bottom);
            Held := Held + [Span];
            Span.First := Max(Bottom - Running[I].Needed, Running[I].Top);
            Span.Last := Bottom;
            Held := Held + [Span];
          end;
          Running[I].Mark := -1;
        end;
    end;

  var WriteRows: TProc<Integer, Integer, Integer> :=
    procedure(AFirst, ALast, ANumber: Integer)
    begin
      var Heights: TArray<Double>;
      CheckStop;
      SetLength(Heights, ALast - AFirst + 1);
      for var I := AFirst to ALast do
        if IsTrue(AItem.Rows[I].VisibleIf) then
          Heights[I - AFirst] := Down[I + 1] - Down[I];
      Heights[High(Heights)] := Heights[High(Heights)] + Stretch;
      { a group's row ends the cells that went on over it }
      if AItem.Rows[AFirst].Kind <> rkData then
        EndRuns(nil);

      var Current := if Context = nil then 0 else Context.Current;
      var IsBlankRow := (Context <> nil) and Context.Blank;
      var Places := Grid.Places;
      var Which := Grid.Values;
      { over a row of the data, cells of the same text side by side are one: a year over its months }
      if (AItem.Rows[AFirst].Kind <> rkData) and (Context <> nil) and (Context.ColumnOf <> nil) then
      begin
        Places := nil;
        Which := nil;
        var TextBefore := '';
        for var I := 0 to High(Grid.Places) do
        begin
          var Place := Grid.Places[I];
          if (Place.Row < AFirst) or (Place.Row > ALast) then
            Continue;
          var Text := '';
          if (Grid.Values[I] >= 0) and MergesSame(Place.Cell) then
          begin
            PickColumn(Context, Grid.Values[I], Current, IsBlankRow);
            var Ignored: Variant;
            var IgnoredFormat: string;
            Text := EvaluateText(Place.Cell.Text, '', False, Ignored, IgnoredFormat);
            var Previous := High(Places);
            if (Previous >= 0) and (Places[Previous].Cell = Place.Cell) and (Text = TextBefore) and
              (Places[Previous].Column + Places[Previous].ColumnSpan = Place.Column) then
            begin
              Places[Previous].ColumnSpan := Places[Previous].ColumnSpan + Place.ColumnSpan;
              Continue;
            end;
          end;
          TextBefore := Text;
          Places := Places + [Place];
          Which := Which + [Grid.Values[I]];
        end;
      end;

      var Looks: TArray<TTextLook>;
      var Layouts: TArray<TReportTextLayout>;
      var Texts, Printed, Formats: TArray<string>;
      var Parts: TArray<TArray<TReportCellPart>>;
      var Values: TArray<Variant>;
      SetLength(Looks, Length(Places));
      SetLength(Layouts, Length(Places));
      SetLength(Texts, Length(Places));
      SetLength(Printed, Length(Places));
      SetLength(Parts, Length(Places));
      SetLength(Formats, Length(Places));
      SetLength(Values, Length(Places));
      var Aligns: TArray<TReportHorzAlign>;
      var Hidden: TArray<Boolean>;
      var Angles: TArray<Double>;
      SetLength(Angles, Length(Places));
      SetLength(Aligns, Length(Places));
      SetLength(Hidden, Length(Places));
      var HasItem: TArray<Boolean>;
      var Changes: TArray<TItemChange>;
      var Indents: TArray<Double>;
      var Contents: TArray<TBandImage>;
      SetLength(Contents, Length(Places));
      { they go with the rows }
      var Built := autofree TObjectList<TBandImage>.Create;
      SetLength(HasItem, Length(Places));
      SetLength(Changes, Length(Places));
      SetLength(Indents, Length(Places));
      for var I := 0 to High(Places) do
      begin
        var Place := Places[I];
        if (Place.Row < AFirst) or (Place.Row > ALast) then
          Continue;
        PickColumn(Context, Which[I], Current, IsBlankRow);
        var IsBlank := (FContexts <> nil) and FContexts[High(FContexts)].Blank;
        var Cell := Place.Cell;
        var Row := AItem.Rows[Place.Row];
        var Column := AItem.Columns[Grid.Slots[Place.Column].Column];
        Looks[I] := TableLook;
        var ColumnStyle := StyleOf(Column.Style);
        if ColumnStyle <> nil then
          ApplyStyle(Looks[I], ColumnStyle);
        ApplyStyle(Looks[I], Column);
        if (Row.Kind = rkData) and Odd(ANumber) then
          Looks[I].Fill := ReportColorOf(AItem.AlternateFill, Looks[I].Fill);
        ApplyStyle(Looks[I], Row);
        var Shared := StyleOf(Cell.Style);
        if Shared <> nil then
          ApplyStyle(Looks[I], Shared);
        ApplyStyle(Looks[I], Cell);
        ApplyConditions(Looks[I], Cell.Conditions);
        Looks[I].Face := FPages.Fonts.Face(Looks[I].FontName, Looks[I].Bold, Looks[I].Italic);

        var Format := if Cell.Format <> '' then Cell.Format else Column.Format;
        Texts[I] := if Cell.Html then
          EvaluateHtml(Cell.Text, Format, Cell.HideZero, Cell.TagsInData, Values[I], Formats[I]) else
          EvaluateText(Cell.Text, Format, Cell.HideZero, Values[I], Formats[I]);
        Aligns[I] := Cell.HorzAlign;
        if (Trim(Cell.OnBeforePrint) <> '') and (Heights[Place.Row - AFirst] > 0) then
        begin
          var Subject := Default(TEventText);
          Subject.Element := Cell;
          Subject.Handler := Cell.OnBeforePrint;
          Subject.Name := AItem.Name;
          Subject.TypeName := 'cell';
          Subject.TellNames := ['row', 'column'];
          Subject.TellValues := [Place.Row + 1, Place.Column + 1];
          if Which[I] >= 0 then
            Subject.Where := '#' + IntToStr(Which[I]);
          Subject.IsHtml := Cell.Html;
          Subject.TagsInData := Cell.TagsInData;
          var IsShown := True;
          try
            TextBeforePrint(Subject, IsShown, Texts[I], Values[I], Formats[I], Looks[I], Aligns[I]);
          except
            on Error: EReportScript do
            begin
              LocateAt(Error, Owner, CellPlaceText(AItem, Place));
              raise;
            end;
          end;
          Hidden[I] := not IsShown;
        end;
        if (Cell.Item <> nil) and not IsBlank and not Hidden[I] and (Heights[Place.Row - AFirst] > 0) then
          try
            HasItem[I] := FDesigning or IsTrue(Cell.Item.VisibleIf);
            ItemBeforePrint(Cell.Item, HasItem[I], Changes[I]);
          except
            on Error: EReportScript do
            begin
              LocateAt(Error, Owner, CellPlaceText(AItem, Place));
              raise;
            end;
          end;
        if (Length(Cell.EveryItem) > Ord(Cell.Item <> nil)) and not IsBlank and not Hidden[I] and
          (Heights[Place.Row - AFirst] > 0) then
        begin
          Contents[I] := BuildBand(Cell.Content, Across[Place.Column + Place.ColumnSpan] - Across[Place.Column], True);
          Built.Add(Contents[I]);
        end;
        { the letters under one another: there is nothing to turn }
        Angles[I] := if Cell.Vertical and not Cell.Html then 0 else Cell.Angle;
        var OnSide := (Angles[I] = 90) or (Angles[I] = 270);
        var Room := (if OnSide then Down[Place.Row + Place.RowSpan] - Down[Place.Row] else
          Across[Place.Column + Place.ColumnSpan] - Across[Place.Column]) - 2 * Cell.Padding;
        var IsCheck := HasItem[I] and (Cell.Item is TReportCheckItem);
        if IsCheck and (Trim(Texts[I]) <> '') and (Angles[I] = 0) and not Cell.Vertical then
          Indents[I] := CheckSide(Cell, Looks[I], True) + CheckGap;
        Layouts[I] := LayoutText(Cell.Html, Looks[I], Texts[I], Room - Indents[I], if HasPlaces(Cell) then wrNone else
          Cell.Wrap, Cell.LineSpacing, Parts[I], 1, Cell.Vertical);
        IndentLines(Layouts[I], Indents[I]);
        Printed[I] := if Cell.Html then TextOfParts(Parts[I]) else Texts[I];
        { a file of cells has the box as a letter }
        if IsCheck and not FDesigning and (roExport in Cell.Item.ShowOn) then
        begin
          var Box: string := if IsChecked(TReportCheckItem(Cell.Item), Changes[I]) then '☑' else '☐';
          if Trim(Printed[I]) <> '' then
            Box := Box + ' ';
          Printed[I] := Box + Printed[I];
          Values[I] := Null;
          if Parts[I] <> nil then
          begin
            Parts[I] := Copy(Parts[I]);
            Parts[I][0].Text := Box + Parts[I][0].Text;
          end;
        end;
      end;

      { the cells that are one with the row above }
      var IsRun, Continues, GoesOn: TArray<Boolean>;
      var Keys: TArray<string>;
      var RunNeeds: TArray<Double>;
      SetLength(IsRun, Length(Places));
      SetLength(Continues, Length(Places));
      SetLength(Keys, Length(Places));
      SetLength(RunNeeds, Length(Places));
      SetLength(GoesOn, Length(Running));
      if (AItem.Rows[AFirst].Kind = rkData) and not FDesigning then
      begin
        var StillSame := True;
        for var I := 0 to High(Places) do
        begin
          var Place := Places[I];
          if (Place.Row < AFirst) or (Place.Row > ALast) or not MergesSame(Place.Cell) then
            Continue;
          if Hidden[I] then
            StillSame := False
          { over the rows of the data only when it is as high as they are }
          else if Place.RowSpan = ALast - AFirst + 1 then
          begin
            PickColumn(Context, Which[I], Current, IsBlankRow);
            var IsBlank := (FContexts <> nil) and FContexts[High(FContexts)].Blank;
            Keys[I] := Texts[I];
            if (Trim(Place.Cell.MergeBy) <> '') and not IsBlank then
              Keys[I] := Keys[I] + #0 + FormatReportValue(ExpressionOf(Place.Cell.MergeBy).Evaluate(Self), '');
            StillSame := StillSame and (Running[Place.Column].Mark >= 0) and (Running[Place.Column].Text = Keys[I]) and
              not IsBlank;
            IsRun[I] := True;
            Continues[I] := StillSame;
            GoesOn[Place.Column] := StillSame;
          end;
        end;
        EndRuns(GoesOn);
      end;

      { the rows grow for the cells of one row first, then the last row of a merged one }
      if not FDesigning and not IsFixed then
        for var Merged := False to True do
          for var I := 0 to High(Places) do
          begin
            var Place := Places[I];
            var OnSide := (Angles[I] = 90) or (Angles[I] = 270);
            if (Place.Row < AFirst) or (Place.Row > ALast) or ((Place.RowSpan > 1) <> Merged) or Hidden[I] or
              OnSide and (Contents[I] = nil) then
              Continue;
            var Last := Place.Row + Place.RowSpan - 1;
            while (Last > Place.Row) and (Heights[Last - AFirst] = 0) do
              Dec(Last);
            if not AItem.Rows[Last].CanGrow or (Heights[Last - AFirst] = 0) then
              Continue;
            var Room: Double := 0;
            for var K := Place.Row to Last do
              Room := Room + Heights[K - AFirst];
            var Needed := if OnSide then 0 else Layouts[I].Height + 2 * Place.Cell.Padding;
            if Contents[I] <> nil then
              Needed := Max(Needed, Contents[I].Height);
            if HasItem[I] and not (Place.Cell.Item is TReportStampItem) then
              Needed := Max(Needed, Place.Cell.Item.Height + 2 * Place.Cell.Padding);
            { one that may go on over the next rows has its room when it ends }
            if IsRun[I] and GrowsAtEnd then
              RunNeeds[I] := Needed
            else if Needed > Room + Tolerance then
              Heights[Last - AFirst] := Heights[Last - AFirst] + Needed - Room;
          end;

      var Tops: TArray<Double>;
      SetLength(Tops, Length(Heights) + 1);
      Tops[0] := Bottom;
      for var I := 0 to High(Heights) do
        Tops[I + 1] := Tops[I] + Heights[I];

      RowMark := Image.Marks.Count;
      RowItems := nil;
      for var I := 0 to High(Places) do
      begin
        var Place := Places[I];
        if (Place.Row < AFirst) or (Place.Row > ALast) then
          Continue;
        PickColumn(Context, Which[I], Current, IsBlankRow);
        var Cell := Place.Cell;
        var CellTop := Tops[Place.Row - AFirst];
        var CellBottom := Tops[Min(Place.Row - AFirst + Place.RowSpan, High(Tops))];

        { the script left it out: a hole, and the end of what went on above it }
        if Hidden[I] then
          Continue;

        if IsRun[I] then
        begin
          var Column := Place.Column;
          if Continues[I] then
          begin
            var Above := Image.Marks[Running[Column].Mark];
            Above.Mark.Bounds.Height := CellBottom - Above.Mark.Bounds.Top;
            Above.Bottom := CellBottom;
            Above.Box[0].Merged := True;
            Image.Marks[Running[Column].Mark] := Above;
            Running[Column].Least := Min(Running[Column].Least, CellBottom - CellTop);
            Continue;
          end;
          Running[Column].Mark := if FContexts[High(FContexts)].Blank then -1 else Image.Marks.Count;
          Running[Column].Text := Keys[I];
          Running[Column].Top := CellTop;
          Running[Column].Needed := RunNeeds[I];
          Running[Column].Least := CellBottom - CellTop;
        end;
        if CellBottom - CellTop < Tolerance then
        begin
          if MergesSame(Cell) then
            Running[Place.Column].Mark := -1;
          Continue;
        end;

        var Area := TReportRect.Make(Across[Place.Column], CellTop,
          Across[Place.Column + Place.ColumnSpan] - Across[Place.Column], CellBottom - CellTop);
        var IsLink := (Cell.Target <> '') and not FDesigning and not ((FContexts <> nil) and
          FContexts[High(FContexts)].Blank);
        if HasPlaces(Cell) and not FDesigning then
        begin
          var FirstPlace := Image.Marks.Count;
          if AddDigits(Image, AItem, Cell, Area, Looks[I], Texts[I],
            ReportSignedName(Cell, AItem.Rows[Place.Row]), Place.RowSpan > 1) then
          begin
            if IsLink then
            begin
              var Placed := Image.Marks[FirstPlace];
              for var K := FirstPlace to Image.Marks.Count - 1 do
              begin
                Placed := Image.Marks[K];
                Placed.Target := Trim(TemplateOf(Cell.Target).Evaluate(Self, ''));
                Image.Marks[K] := Placed;
              end;
            end;
            Continue;
          end;
          { more than there are places: as it is, and said }
          NoteCut(AItem, Layouts[I]);
        end;

        AddCell(Image, AItem, Area, Looks[I], Layouts[I], Printed[I], Formats[I], Values[I], Aligns[I], Cell.VertAlign,
          Cell.Padding, Angles[I], Cell.Wrap <> wrNone);
        MarkLines(Image, Cell, Looks[I]);
        MarkParts(Image, Parts[I]);
        MarkMerged(Image, Place.RowSpan > 1);
        MarkShrunk(Image, Cell, Texts[I], Indents[I]);
        MarkSigned(Image, ReportSignedName(Cell, AItem.Rows[Place.Row]));
        if IsLink then
          MarkTarget(Image, TemplateOf(Cell.Target).Evaluate(Self, ''));
        var CellMark := Image.Marks.Count - 1;
        if HasPlaces(Cell) and FDesigning and (Looks[I].Frame <> []) then
          for var K := 1 to Cell.Digits - 1 do
            AddLine(Image, AItem, Area.Left + Area.Width * K / Cell.Digits, Area.Top, Area.Left + Area.Width * K / Cell.Digits,
              Area.Bottom, Looks[I]);
        if HasItem[I] then
          AddCellItem(Image, AItem, Cell, Area, Looks[I], Layouts[I], Aligns[I], Texts[I], Indents[I], Changes[I]);
        if (Image.Marks.Count > CellMark + 1) and (Cell.VertAlign <> vaTop) and
          (Abs(CellBottom - Tops[High(Tops)]) <= Tolerance) then
        begin
          var Within: TRowItem;
          Within.First := CellMark + 1;
          Within.Last := Image.Marks.Count - 1;
          Within.Share := if Cell.VertAlign = vaMiddle then 0.5 else 1;
          RowItems := RowItems + [Within];
        end;
        if Contents[I] <> nil then
          AddContent(Image, AItem, CellMark, Contents[I], Area.Left, Area.Top);
      end;
      PickColumn(Context, -1, Current, IsBlankRow);
      Bottom := Tops[High(Tops)];
    end;

  { of a group's: those of one of them }
  var WriteKind: TProc<TReportRowKind, Integer> :=
    procedure(AKind: TReportRowKind; AGroup: Integer)
    begin
      var First := -1;
      var Last := -1;
      for var I := 0 to AItem.Rows.Count - 1 do
        if (AItem.Rows[I].Kind = AKind) and ((AGroup = 0) or (AItem.Rows[I].Group = AGroup)) then
        begin
          if First < 0 then
            First := I;
          Last := I;
        end;
      if First >= 0 then
        WriteRows(First, Last, 0);
    end;
  var HeightOfKind :=
    function(AKind: TReportRowKind): Double
    begin
      Result := 0;
      for var I := 0 to AItem.Rows.Count - 1 do
        if AItem.Rows[I].Kind = AKind then
          Result := Result + Down[I + 1] - Down[I];
    end;

  var Section := Default(TBandSection);
  var Run: TTableRun := nil;
  var Before := FContexts;
  var PrintingBefore := FPrinting;
  try
    if (AItem.Table = '') or FDesigning then
    begin
      if FirstData > 0 then
      begin
        WriteRows(0, FirstData - 1, 0);
        Section.HeaderHeight := Bottom - Top;
        Section.Header := Copy(Image.Marks.ToArray, FirstMark, MaxInt);
      end;
      { a merged cell's rows are written together }
      var First := FirstData;
      while First < AItem.Rows.Count do
      begin
        var Last := First;
        var I := First;
        while I <= Last do
        begin
          for var Place in Grid.Places do
            if Place.Row = I then
              Last := Max(Last, Place.Row + Place.RowSpan - 1);
          Inc(I);
        end;
        WriteRows(First, Last, 0);
        Ends.Add(Bottom);
        First := Last + 1;
      end;
      EndRuns(nil);
    end
    else
    begin
      Context := OpenTable(AItem);
      var Band := Context.Band;
      var HasRowBy := Context.RowStarts <> nil;
      var GroupCount := Length(Context.Groups) - Ord(Trim(AItem.RowBy) <> '');
      { totals are the table's rows', wherever it stands }
      FPrinting := Band;

      if HeaderEnd > 0 then
      begin
        WriteRows(0, HeaderEnd - 1, 0);
        Section.HeaderHeight := Bottom - Top;
        Section.Header := Copy(Image.Marks.ToArray, FirstMark, MaxInt);
      end;
      while (FirstData < AItem.Rows.Count) and (AItem.Rows[FirstData].Kind < rkData) do
        Inc(FirstData);
      var LastData := FirstData - 1;
      while (LastData + 1 < AItem.Rows.Count) and (AItem.Rows[LastData + 1].Kind = rkData) do
        Inc(LastData);
      var FooterHeight := HeightOfKind(rkPageFooter);
      var RowTotal := Max(Context.RecordCount, AItem.MinRows);
      if HeightOfKind(rkData) = 0 then
        RowTotal := 0;
      for var I := 0 to RowTotal - 1 do
      begin
        var RowFirst := Context.FirstOf(I);
        Context.Blank := I >= Context.RecordCount;
        var RowLast := if Context.Blank then I else Context.LastOf(I);
        Context.Current := RowFirst;
        if not Context.Blank then
          for var J := 0 to GroupCount - 1 do
          begin
            if (RowFirst > 0) and (RowFirst <= Context.Groups[J].Last) then
              Continue;
            Context.OpenGroups := J;
            Context.Groups[J].First := RowFirst;
            Context.Groups[J].Last := GroupEnd(Context, J, RowFirst, if J = 0 then High(Context.Rows) else
              Context.Groups[J - 1].Last);
            FPrinting := Context.Groups[J].Header;
            WriteKind(rkGroupHeader, J + 1);
            Context.OpenGroups := J + 1;
          end;
        FPrinting := Band;
        if HasRowBy and not Context.Blank then
        begin
          { its totals are those of its rows }
          Context.Groups[GroupCount].First := RowFirst;
          Context.Groups[GroupCount].Last := RowLast;
          FPrinting := Context.Groups[GroupCount].Header;
          Context.RunTo := RowLast;
        end;
        WriteRows(FirstData, LastData, I);
        Context.RunTo := -1;
        Context.Current := RowLast;
        if not Context.Blank then
          for var J := GroupCount - 1 downto 0 do
            if Context.Groups[J].Last = RowLast then
            begin
              Context.OpenGroups := J + 1;
              FPrinting := Context.Groups[J].Footer;
              WriteKind(rkGroupFooter, J + 1);
              if J = 0 then
                GroupEnds.Add(Bottom);
            end;
        FPrinting := Band;
        Context.OpenGroups := GroupCount;
        if I < RowTotal - 1 then
          Ends.Add(Bottom);
      end;
      EndRuns(nil);
      Context.OpenGroups := 0;
      Context.Blank := (Before <> nil) and Before[High(Before)].Blank;
      Context.Current := Max(High(Context.Rows), 0);

      { what a page asks for later }
      Section.FillAt := Bottom;
      Section.Slot := if FooterHeight > 0 then Bottom else -1;
      Bottom := Bottom + FooterHeight;
      { the last record goes with it }
      if RowTotal > 0 then
        Ends.Add(Bottom);
      if (FooterHeight > 0) or (HeightOfKind(rkPageHeader) > 0) or AItem.FillPage or (AItem.RowsPerPage > 0) then
      begin
        Run := TTableRun.Create;
        FTableRuns.Add(Run);
        Run.Context := Context;
        Run.Contexts := Copy(FContexts);
        Run.PageBand := Band.Bands.Last;
        Run.Records := RowTotal;
        Run.HeaderHeight := HeightOfKind(rkPageHeader);
        Run.FooterHeight := FooterHeight;
        Run.RecordHeight := HeightOfKind(rkData);
        Run.RowsPerPage := AItem.RowsPerPage;
        Run.FillPage := AItem.FillPage;
        Section.Run := Run;
      end;
      if HeightOfKind(rkFooter) > 0 then
      begin
        WriteKind(rkFooter, 0);
        { a total is not left without a row: the last one goes with it, where a page can hold them }
        var LastBegins := if Ends.Count > 1 then Ends[Ends.Count - 2] else Top + Section.HeaderHeight;
        if (Ends.Count > 0) and (Bottom - LastBegins + Section.HeaderHeight + FooterHeight <= PageRoom) then
          Ends[Ends.Count - 1] := Bottom
        else
          Ends.Add(Bottom);
      end;
      if AItem.KeepTogether and (GroupEnds.Count > 0) then
      begin
        var LastBegins := if GroupEnds.Count > 1 then GroupEnds[GroupEnds.Count - 2] else Top + Section.HeaderHeight;
        if (RowTotal <= Context.RecordCount) and ((Ends.Count = 0) or (Ends.Last <= GroupEnds.Last + FooterHeight + Tolerance) or
          (Bottom - LastBegins + Section.HeaderHeight + FooterHeight <= PageRoom)) then
          GroupEnds[GroupEnds.Count - 1] := Max(GroupEnds.Last, Bottom);
        Section.GroupEnds := GroupEnds.ToArray;
      end;
    end;
    Section.Breaks := Ends.ToArray;
    Section.Held := Held;
    Section.Top := Top;
    Section.Bottom := Bottom;
    AInto.Height := Bottom;
    AInto.Sections := AInto.Sections + [Section];
  finally
    FPrinting := PrintingBefore;
    FContexts := Before;
    GroupEnds.Free;
    Ends.Free;
    if Run = nil then
    begin
      WriteRows := nil;
      WriteKind := nil;
      EndRuns := nil;
      Context.Free;
    end;
  end;
  if Run = nil then
    Exit;

  Run.Write :=
    function(AKind: TReportRowKind; AStretch: Double): TBandImage
    begin
      var Rows := TBandImage.Create;
      Image := Rows;
      Bottom := 0;
      IsFixed := AKind <> rkData;
      Stretch := AStretch;
      try
        WriteKind(AKind, 0);
        Rows.Height := Bottom;
      except
        Rows.Free;
        raise;
      end;
      Result := Rows;
    end;
  Run.Release :=
    procedure
    begin
      WriteRows := nil;
      WriteKind := nil;
      EndRuns := nil;
    end;
end;
{$ENDREGION}

{$REGION 'a band laid out'}
{ the text of an html item or cell, its values as text unless they may have tags. AValue and AUsedFormat: of a text that
  is one expression, else Null }
function TReportEngine.EvaluateHtml(const ASource, AFormat: string; AHideZero, ATagsInData: Boolean; out AValue: Variant;
  out AUsedFormat: string): string;
begin
  if FDesigning then
  begin
    AValue := Null;
    AUsedFormat := '';
    Exit(ReportHtmlWritten(ASource));
  end;
  if ATagsInData then
    Exit(EvaluateText(ASource, AFormat, AHideZero, AValue, AUsedFormat));

  var Template := TemplateOf(ASource);
  if Template.IsSingleExpression or (FContexts <> nil) and FContexts[High(FContexts)].Blank then
    Exit(ReportHtmlEscape(EvaluateText(ASource, AFormat, AHideZero, AValue, AUsedFormat)));
  AValue := Null;
  AUsedFormat := '';
  Result := '';
  for var Part in Template.Parts do
    if Part.Expression = nil then
      Result := Result + Part.Text
    else
      Result := Result + ReportHtmlEscape(FormatReportValue(Part.Expression.Evaluate(Self),
        if Part.Format <> '' then Part.Format else AFormat));
end;

{ the text broken into lines; AParts: of a text with tags, each with its look }
function TReportEngine.LayoutText(AIsHtml: Boolean; const ALook: TTextLook; const AText: string; ARoom: Double;
  AWrap: TReportWrap; ALineSpacing: Double; out AParts: TArray<TReportCellPart>; AScale: Double;
  AVertical: Boolean): TReportTextLayout;
begin
  AParts := nil;
  if AVertical and not AIsHtml then
  begin
    Result := LayoutReportColumns(FPages.Fonts, ALook.Face, ALook.FontSize * AScale, AText, ALineSpacing);
    Result.Source := AText;
    Exit;
  end;
  if not AIsHtml then
  begin
    Result := LayoutReportText(FPages.Fonts, ALook.Face, ALook.FontSize * AScale, AText, ARoom, AWrap, ALineSpacing);
    Result.Source := AText;
    Exit;
  end;

  var Look := Default(TReportHtmlLook);
  Look.FontName := ALook.FontName;
  Look.FontSize := ALook.FontSize;
  Look.Bold := ALook.Bold;
  Look.Italic := ALook.Italic;
  Look.Underline := ALook.Underline;
  Look.Strikeout := ALook.Strikeout;
  Look.Color := ALook.Color;
  var Pieces: TArray<TReportHtmlPiece>;
  Result := LayoutReportHtml(FPages.Fonts, Look, AText, ARoom, AWrap, ALineSpacing, Pieces, AScale);
  SetLength(AParts, Length(Pieces));
  for var I := 0 to High(Pieces) do
  begin
    AParts[I].Text := Pieces[I].Text;
    AParts[I].FontName := Pieces[I].Look.FontName;
    AParts[I].FontSize := Pieces[I].Look.FontSize;
    AParts[I].Bold := Pieces[I].Look.Bold;
    AParts[I].Italic := Pieces[I].Look.Italic;
    AParts[I].Underline := Pieces[I].Look.Underline;
    AParts[I].Strikeout := Pieces[I].Look.Strikeout;
    AParts[I].Color := Pieces[I].Look.Color;
    AParts[I].Fill := Pieces[I].Look.Fill;
    AParts[I].Rise := Pieces[I].Look.Rise;
    Result.Source := Result.Source + Pieces[I].Text;
  end;
end;

{ what a text has inside its box, on its side with a quarter turn }
function RoomOf(const ABounds: TReportRect; APadding, AAngle: Double): TReportRect;
begin
  var OnSide := (AAngle = 90) or (AAngle = 270);
  Result := TReportRect.Make(0, 0, Max((if OnSide then ABounds.Height else ABounds.Width) - 2 * APadding, 0),
    Max((if OnSide then ABounds.Width else ABounds.Height) - 2 * APadding, 0));
end;

{ as AddTextLines prints it: the first line is printed whatever its height }
function TextFits(const ALayout: TReportTextLayout; const ARoom: TReportRect): Boolean;
begin
  if (Length(ALayout.Lines) > 1) and (ALayout.Height > ARoom.Height + 0.1) then
    Exit(False);
  for var Line in ALayout.Lines do
    if Line.Width > ARoom.Width - Line.Indent + 0.05 then
      Exit(False);
  Result := True;
end;

function TReportEngine.ShrinkText(var ABox: TCellBox; const ABounds: TReportRect; out AParts: TArray<TReportCellPart>): Boolean;
const
  { of the size, or of the width, it was given: smaller is hard to read on paper }
  SmallestPercent = 60;
  StepPercent = 2;
  { and at the smallest the lines this much closer: most fonts leave a wide space between them }
  ClosestLines = 0.8;
begin
  AParts := nil;
  var Room := RoomOf(ABounds, ABox.Padding, ABox.Angle);
  if (ABox.Overflow = ofCut) or FDesigning or TextFits(ABox.Layout, Room) then
    Exit(False);
  { letters under one another are not too wide but too many }
  var IsNarrowed := (ABox.Overflow = ofNarrow) and not ABox.IsVertical;

  { with its words whole; if they do not fit at the smallest, broken between syllables before a line is lost }
  var Percent := 100;
  var Fits := False;
  for var IsLast := False to True do
  begin
    if Fits or IsLast and ((ABox.Wrap <> wrWord) or ABox.IsVertical) then
      Break;
    var Wrap := if IsLast then wrLetter else ABox.Wrap;
    Percent := if IsLast then 100 + StepPercent else 100;
    repeat
      Dec(Percent, StepPercent);
      var Spacing := ABox.LineSpacing * (1 - (1 - ClosestLines) * (100 - Percent) / (100 - SmallestPercent));
      var Scale := Percent / 100;
      ABox.Layout := LayoutText(ABox.IsHtml, ABox.Look, ABox.Source, (Room.Width - ABox.Indent) / (if IsNarrowed then
        Scale else 1), Wrap, Spacing, AParts, if IsNarrowed then 1 else Scale, ABox.IsVertical);
      if IsNarrowed then
        ABox.Layout.Narrow(Scale);
      IndentLines(ABox.Layout, ABox.Indent);
      Fits := TextFits(ABox.Layout, Room);
    until Fits or (Percent <= SmallestPercent);
  end;
  if not IsNarrowed then
    ABox.Look.FontSize := ABox.Look.FontSize * Percent / 100;
  Result := True;
end;

procedure TReportEngine.NoteCut(AItem: TReportItem; const ALayout: TReportTextLayout);
const
  LongestText = 60;
  MostOfItem = 10;
begin
  if FDesigning or (AItem = nil) then
    Exit;

  var Text := Trim(ALayout.Source.Replace(#13, '').Replace(#10, ' '));
  if Text = '' then
    for var Line in ALayout.Lines do
      if Length(Text) <= LongestText then
        Text := Trim(Text + ' ' + Trim(Line.Text));
  if Length(Text) > LongestText then
    Text := Copy(Text, 1, LongestText) + '...';

  var Name := if AItem.Name <> '' then AItem.Name else AItem.TypeName;
  var Warning := SRes(@SReportTextCut, [Name, Text]);
  if FPages.Warnings.IndexOf(Warning) >= 0 then
    Exit;
  var Count := 0;
  FCuts.TryGetValue(AItem, Count);
  if Count > MostOfItem then
    Exit;
  FPages.Warnings.Add(if Count = MostOfItem then SRes(@SReportMoreCut, [Name]) else Warning);
  FCuts.AddOrSetValue(AItem, Count + 1);
end;

function TReportEngine.LayoutOf(AItem: TReportTextItem; const ALook: TTextLook; const AText: string; ARoom: Double;
  out AParts: TArray<TReportCellPart>): TReportTextLayout;
begin
  Result := LayoutText(AItem is TReportHtmlItem, ALook, AText, ARoom, AItem.Wrap, AItem.LineSpacing, AParts);
end;

function TReportEngine.EvaluateText(const ASource, AFormat: string; AHideZero: Boolean; out AValue: Variant;
  out AUsedFormat: string): string;
begin
  AValue := Null;
  AUsedFormat := '';
  if FDesigning then
    Exit(ASource);
  if (FContexts <> nil) and FContexts[High(FContexts)].Blank then
    Exit('');

  var Template := TemplateOf(ASource);
  if not Template.IsSingleExpression then
    Exit(Template.Evaluate(Self, AFormat));
  AValue := Template.Parts[0].Expression.Evaluate(Self);
  AUsedFormat := if Template.Parts[0].Format <> '' then Template.Parts[0].Format else AFormat;
  if AHideZero and (ReportValueIsNull(AValue) or VarIsNumeric(AValue) and (Double(AValue) = 0)) then
  begin
    AValue := Null;
    Exit('');
  end;
  Result := FormatReportValue(AValue, AUsedFormat);
end;

procedure MoveMarks(AFrom, AInto: TBandImage; ALeft, ATop: Double);
begin
  for var Placed in AFrom.Marks do
  begin
    var Moved := Placed;
    Moved.Top := Moved.Top + ATop;
    Moved.Bottom := Moved.Bottom + ATop;
    Moved.Mark.Bounds.Left := Moved.Mark.Bounds.Left + ALeft;
    Moved.Mark.Bounds.Top := Moved.Mark.Bounds.Top + ATop;
    Moved.Mark.PivotX := Moved.Mark.PivotX + ALeft;
    Moved.Mark.PivotY := Moved.Mark.PivotY + ATop;
    Moved.Mark.Clip.Left := Moved.Mark.Clip.Left + ALeft;
    Moved.Mark.Clip.Top := Moved.Mark.Clip.Top + ATop;
    if Moved.Mark.Bars <> nil then
    begin
      Moved.Mark.Bars := Copy(Moved.Mark.Bars);
      for var I := 0 to High(Moved.Mark.Bars) do
      begin
        Moved.Mark.Bars[I].Left := Moved.Mark.Bars[I].Left + ALeft;
        Moved.Mark.Bars[I].Top := Moved.Mark.Bars[I].Top + ATop;
      end;
    end;
    AInto.Marks.Add(Moved);
  end;
end;

{ the header marks of a section are moved the same way }
function MovedMarks(const AMarks: TArray<TBandMark>; ALeft, ATop: Double): TArray<TBandMark>;
begin
  var Source := TBandImage.Create;
  var Target := TBandImage.Create;
  try
    Source.Marks.AddRange(AMarks);
    MoveMarks(Source, Target, ALeft, ATop);
    Result := Target.Marks.ToArray;
  finally
    Target.Free;
    Source.Free;
  end;
end;

{ nil in the designer when the form is not there: the item says its file instead }
function TReportEngine.BuildForm(AItem: TReportFormItem): TBandImage;
const
  MaxDepth = 8;
begin
  var Owner := if FForms <> nil then FForms[High(FForms)].Document else FDocument;
  var Frame: TFormFrame;
  Frame.Item := AItem;
  var Problem: string;
  var Band := Owner.FormBand(AItem, Frame.Document, Problem);
  if (Band <> nil) and (Length(FForms) >= MaxDepth) then
  begin
    Band := nil;
    Problem := SRes(@SReportFormDepth, [AItem.Source]);
  end;
  if Band = nil then
  begin
    if FDesigning then
      Exit(nil);
    raise EReportEngine.Create(Problem);
  end;

  { given by this report, so read before the form's frame is there }
  if not FDesigning then
    for var Line in AItem.Values do
    begin
      var ValueName, ValueExpression: string;
      if not TReportFormItem.SplitValue(Line, ValueName, ValueExpression) then
        Continue;
      Frame.Names := Frame.Names + [ValueName];
      Frame.Values := Frame.Values + [ExpressionOf(ValueExpression).Evaluate(Self)];
    end;

  FForms := FForms + [Frame];
  try
    Result := BuildBand(Band, AItem.Width);
  finally
    SetLength(FForms, Length(FForms) - 1);
  end;
end;

function TReportEngine.BuildBand(ABand: TReportBand; AWidth: Double; AIsInCell: Boolean): TBandImage;
type
  TItemPlace = record
    Shown: Boolean;
    Top, Height: Double;
    Look: TTextLook;
    Layout: TReportTextLayout;
    { of a text with tags }
    Parts: TArray<TReportCellPart>;
    Table: TBandImage;
    { Source: the text before its tags were read }
    Text, Source, Format: string;
    Value: Variant;
    Align: TReportHorzAlign;
    Change: TItemChange;
  end;
begin
  CheckStop;
  Result := TBandImage.Create;
  var PrintingBefore := FPrinting;
  { a form's band is no band of this report: its totals are those of the band it is drawn in }
  if (FForms = nil) and not AIsInCell then
    FPrinting := ABand;
  { whose name an error says }
  var Named := if AIsInCell and (FPrinting <> nil) then FPrinting else ABand;
  var Places: TArray<TItemPlace>;
  SetLength(Places, ABand.Items.Count);
  try
    { from the top down: what grew pushes down what stands below it }
    var Order: TArray<Integer>;
    SetLength(Order, ABand.Items.Count);
    for var I := 0 to High(Order) do
      Order[I] := I;
    TArray.Sort<Integer>(Order, TComparer<Integer>.Construct(
      function(const ALeft, ARight: Integer): Integer
      begin
        Result := CompareValue(ABand.Items[ALeft].Top, ABand.Items[ARight].Top);
        if Result = 0 then
          Result := ALeft - ARight;
      end));

    var DesignBottom: Double := 0;
    var ActualBottom: Double := 0;
    for var Position := 0 to High(Order) do
    begin
      var ItemIndex := Order[Position];
      var Item := ABand.Items[ItemIndex];
      try
        Places[ItemIndex].Shown := IsTrue(Item.VisibleIf);
        Places[ItemIndex].Height := Item.Height;
        if not (Item is TReportTextItem) then
          ItemBeforePrint(Item, Places[ItemIndex].Shown, Places[ItemIndex].Change);

        var Moved: Double := 0;
        var IsFirst := True;
        for var J := 0 to Position - 1 do
        begin
          var Above := ABand.Items[Order[J]];
          if Above.Top + Above.Height > Item.Top + Tolerance then
            Continue;
          var Change := Places[Order[J]].Top + Places[Order[J]].Height - (Above.Top + Above.Height);
          Moved := if IsFirst then Change else Max(Moved, Change);
          IsFirst := False;
        end;
        Places[ItemIndex].Top := Item.Top + Moved;

        if Item is TReportTextItem then
        begin
          var TextItem := TReportTextItem(Item);
          var Text := if Item is TReportHtmlItem then
            EvaluateHtml(TextItem.Text, TextItem.Format, TextItem.HideZero, TReportHtmlItem(Item).TagsInData,
              Places[ItemIndex].Value, Places[ItemIndex].Format) else
            EvaluateText(TextItem.Text, TextItem.Format, TextItem.HideZero, Places[ItemIndex].Value, Places[ItemIndex].Format);
          if TextItem.HideRepeated and not FDesigning then
          begin
            Result.Repeats.AddOrSetValue(Item, Text);
            var Earlier: string;
            if FRepeated.TryGetValue(Item, Earlier) and (Earlier = Text) then
            begin
              Text := '';
              Places[ItemIndex].Value := Null;
            end;
          end;
          Places[ItemIndex].Look := LookOf(Item);
          Places[ItemIndex].Align := TextItem.HorzAlign;
          var Subject := Default(TEventText);
          Subject.Element := TextItem;
          Subject.Handler := TextItem.OnBeforePrint;
          Subject.Name := TextItem.Name;
          Subject.TypeName := TextItem.TypeName;
          Subject.IsHtml := Item is TReportHtmlItem;
          Subject.TagsInData := Subject.IsHtml and TReportHtmlItem(Item).TagsInData;
          TextBeforePrint(Subject, Places[ItemIndex].Shown, Text, Places[ItemIndex].Value,
            Places[ItemIndex].Format, Places[ItemIndex].Look, Places[ItemIndex].Align);
          Places[ItemIndex].Text := Text;
          Places[ItemIndex].Source := Text;
          var OnSide := (TextItem.Angle = 90) or (TextItem.Angle = 270);
          var TextRoom := (if OnSide then Item.Height else Item.Width) - 2 * TextItem.Padding;
          Places[ItemIndex].Layout := LayoutOf(TextItem, Places[ItemIndex].Look, Text, TextRoom, Places[ItemIndex].Parts);
          if Item is TReportHtmlItem then
            Places[ItemIndex].Text := TextOfParts(Places[ItemIndex].Parts);
          var Needed := Places[ItemIndex].Layout.Height + 2 * TextItem.Padding;
          if not OnSide and not FDesigning and (TextItem.CanGrow and (Needed > Item.Height) or TextItem.CanShrink and
            (Needed < Item.Height)) then
            Places[ItemIndex].Height := Needed;
        end
        else if (Item is TReportCrossTabItem) and Places[ItemIndex].Shown and not FDesigning then
        begin
          Places[ItemIndex].Table := BuildCrossTab(TReportCrossTabItem(Item));
          Places[ItemIndex].Height := Places[ItemIndex].Table.Height;
        end
        else if (Item is TReportTableItem) and Places[ItemIndex].Shown then
        begin
          Places[ItemIndex].Table := BuildTable(TReportTableItem(Item));
          Places[ItemIndex].Height := Places[ItemIndex].Table.Height;
        end
        else if (Item is TReportFormItem) and Places[ItemIndex].Shown then
        begin
          Places[ItemIndex].Table := BuildForm(TReportFormItem(Item));
          if Places[ItemIndex].Table <> nil then
            Places[ItemIndex].Height := Places[ItemIndex].Table.Height;
        end;
      except
        on Error: EReportScript do
        begin
          Locate(Error, Named, Item);
          raise;
        end;
        on EReportCancelled do
          raise;
        on Error: Exception do
          raise EReportEngine.CreateFmt(SRes(@SReportItemError), [if Item.Name <> '' then Item.Name else
            BandKindName(Named.Kind), Error.Message]);
      end;

      if not Places[ItemIndex].Shown and ABand.CanShrink then
        Places[ItemIndex].Height := 0;
      if not Item.Stretch or AIsInCell then
      begin
        DesignBottom := Max(DesignBottom, Item.Top + Item.Height);
        ActualBottom := Max(ActualBottom, Places[ItemIndex].Top + Places[ItemIndex].Height);
      end;
    end;

    { the space under the lowest item stays }
    Result.Height := if AIsInCell then ActualBottom else ActualBottom + (ABand.Height - DesignBottom);
    if not ABand.CanShrink then
      Result.Height := Max(Result.Height, ABand.Height);

    var Fill := ReportColorOf(ABand.Fill, 0);
    if (ABand.Kind = rbData) and (ABand.AlternateFill <> '') and (FContexts <> nil) and
      Odd(FContexts[High(FContexts)].Current) then
      Fill := ReportColorOf(ABand.AlternateFill, 0);
    if Fill shr 24 <> 0 then
    begin
      var Mark := NewMark(rmFill, TReportRect.Make(0, 0, AWidth, Result.Height), nil);
      Mark.Fill := Fill;
      AddMark(Result, Mark, 0, Result.Height, True);
    end;

    for var I := 0 to ABand.Items.Count - 1 do
    begin
      if not Places[I].Shown then
        Continue;
      var Item := ABand.Items[I];
      var Bounds := TReportRect.Make(Item.Left, Places[I].Top, Item.Width, Places[I].Height);
      if Item.Stretch and not AIsInCell then
        Bounds.Height := Max(Result.Height - Bounds.Top - Max(ABand.Height - Item.Top - Item.Height, 0), 0);
      var FirstMark := Result.Marks.Count;
      var FirstSection := Length(Result.Sections);

      { under what is in it: a table's cells have their own }
      if (Item.Target <> '') and not FDesigning and not ((FContexts <> nil) and FContexts[High(FContexts)].Blank) then
      begin
        AddMark(Result, NewMark(rmCell, Bounds, Item), Bounds.Top, Bounds.Bottom, True);
        MarkTarget(Result, TemplateOf(Item.Target).Evaluate(Self, ''));
      end;

      if Item is TReportTextItem then
      begin
        var TextItem := TReportTextItem(Item);
        if TextItem.Overflow <> ofCut then
        begin
          var Box := Default(TCellBox);
          Box.Look := Places[I].Look;
          Box.Layout := Places[I].Layout;
          Box.Padding := TextItem.Padding;
          Box.Angle := TextItem.Angle;
          Box.Overflow := TextItem.Overflow;
          Box.Source := Places[I].Source;
          Box.IsHtml := Item is TReportHtmlItem;
          Box.Wrap := TextItem.Wrap;
          Box.LineSpacing := TextItem.LineSpacing;
          var Parts: TArray<TReportCellPart>;
          if ShrinkText(Box, Bounds, Parts) then
          begin
            Places[I].Look := Box.Look;
            Places[I].Layout := Box.Layout;
            Places[I].Parts := Parts;
          end;
        end;
        AddBox(Result, Item, Bounds, Places[I].Look);
        AddTextLines(Result, Item, Bounds, Places[I].Look, Places[I].Layout, Places[I].Align, TextItem.VertAlign,
          TextItem.Padding, TextItem.Angle);
        if not FDesigning then
          AddCell(Result, Item, Bounds, Places[I].Look, Places[I].Layout, Places[I].Text, Places[I].Format,
            Places[I].Value, Places[I].Align, TextItem.VertAlign, TextItem.Padding, TextItem.Angle,
            TextItem.Wrap <> wrNone, True);
        if not FDesigning then
        begin
          MarkParts(Result, Places[I].Parts);
          MarkSigned(Result, ReportSignedName(TextItem));
          MarkStretch(Result, Places[I].Layout.Stretch);
        end;
      end
      else if Item is TReportLineItem then
      begin
        var Look := if Places[I].Change.IsChanged then Places[I].Change.Look else LookOf(Item);
        if TReportLineItem(Item).Descending then
          AddLine(Result, Item, Bounds.Left, Bounds.Top, Bounds.Right, Bounds.Bottom, Look)
        else
          AddLine(Result, Item, Bounds.Left, Bounds.Bottom, Bounds.Right, Bounds.Top, Look);
      end
      else if Item is TReportShapeItem then
        AddShape(Result, TReportShapeItem(Item), Bounds, Places[I].Change)
      else if (FContexts <> nil) and FContexts[High(FContexts)].Blank and not (Item is TReportTableItem) then
        Continue
      else if Item is TReportImageItem then
        AddImage(Result, TReportImageItem(Item), Bounds)
      else if Item is TReportStampItem then
      begin
        var IsPressed := True;
        if (TReportStampItem(Item).Over <> '') and not FDesigning then
          for var J := 0 to ABand.Items.Count - 1 do
            if (ABand.Items[J] is TReportTextItem) and SameText(ABand.Items[J].Name, TReportStampItem(Item).Over) then
            begin
              var Under := TReportTextItem(ABand.Items[J]);
              { no name, no seal }
              IsPressed := Places[J].Shown and (Trim(Places[J].Text) <> '');
              { as far from the end of what is printed as it was put from the end of what is written }
              var WrittenLeft, WrittenMiddle, PrintedLeft, PrintedMiddle: Double;
              var Parts: TArray<TReportCellPart>;
              var Written := LayoutOf(Under, Places[J].Look, if Under is TReportHtmlItem then ReportHtmlWritten(Under.Text) else
                Under.Text, Under.Width - 2 * Under.Padding, Parts);
              if TextEnd(Under, TReportRect.Make(Under.Left, Under.Top, Under.Width, Under.Height), Written, WrittenLeft,
                WrittenMiddle) and TextEnd(Under, TReportRect.Make(Under.Left, Places[J].Top, Under.Width,
                Places[J].Height), Places[J].Layout, PrintedLeft, PrintedMiddle) then
              begin
                Bounds.Left := Bounds.Left + PrintedLeft - WrittenLeft;
                Bounds.Top := Item.Top + PrintedMiddle - WrittenMiddle;
              end;
            end;
        if IsPressed then
          AddStamp(Result, TReportStampItem(Item), Bounds);
      end
      else if Item is TReportBarcodeItem then
        AddBarcode(Result, TReportBarcodeItem(Item), Bounds, Places[I].Change)
      else if Item is TReportChartItem then
        AddChart(Result, TReportChartItem(Item), Bounds)
      else if Item is TReportCheckItem then
        AddCheck(Result, TReportCheckItem(Item), Bounds, Places[I].Change)
      else if FDesigning and (Item is TReportCrossTabItem) then
      begin
        var CrossTab := TReportCrossTabItem(Item);
        AddBox(Result, Item, Bounds, LookOf(Item));
        AddCaption(Result, Item, Bounds, Format('%s: %s / %s = %s', [CrossTab.Table, CrossTab.RowFields.CommaText,
          CrossTab.ColumnFields.CommaText, CrossTab.Value]));
      end
      else if (Item is TReportFormItem) and (Places[I].Table = nil) then
      begin
        AddBox(Result, Item, Bounds, LookOf(Item));
        AddCaption(Result, Item, Bounds, TReportFormItem(Item).Source);
      end
      else if Places[I].Table <> nil then
      begin
        MoveMarks(Places[I].Table, Result, Bounds.Left, Bounds.Top);
        for var Section in Places[I].Table.Sections do
        begin
          var Moved := Section;
          Moved.Top := Moved.Top + Bounds.Top;
          Moved.Bottom := Moved.Bottom + Bounds.Top;
          Moved.Breaks := Copy(Moved.Breaks);
          for var K := 0 to High(Moved.Breaks) do
            Moved.Breaks[K] := Moved.Breaks[K] + Bounds.Top;
          Moved.GroupEnds := Copy(Moved.GroupEnds);
          for var K := 0 to High(Moved.GroupEnds) do
            Moved.GroupEnds[K] := Moved.GroupEnds[K] + Bounds.Top;
          Moved.Held := Copy(Moved.Held);
          for var K := 0 to High(Moved.Held) do
          begin
            Moved.Held[K].First := Moved.Held[K].First + Bounds.Top;
            Moved.Held[K].Last := Moved.Held[K].Last + Bounds.Top;
          end;
          Moved.Left := Moved.Left + Bounds.Left;
          if Moved.Slot >= 0 then
            Moved.Slot := Moved.Slot + Bounds.Top;
          Moved.FillAt := Moved.FillAt + Bounds.Top;
          { kept with the header's top at 0: where it goes on the next page }
          Moved.Header := MovedMarks(Section.Header, Bounds.Left, -Section.Top);
          Result.Sections := Result.Sections + [Moved];
        end;
      end;
      { designed, it is seen whatever it is for }
      if not FDesigning then
        HideMarks(Result, FirstMark, FirstSection, [roPreview, roPrint, roExport] - Item.ShowOn);
    end;
  finally
    FPrinting := PrintingBefore;
    for var Place in Places do
      Place.Table.Free;
  end;
end;

{ nothing in it grows or shrinks: its height is known without making it, and the functions of a script are not called
  for a look ahead }
function TReportEngine.HasFixedHeight(ABand: TReportBand): Boolean;
begin
  Result := not ABand.CanShrink;
  for var Item in ABand.Items do
    Result := Result and not ((Item is TReportTextItem) and TReportTextItem(Item).CanGrow or
      (Item is TReportCrossTabItem) or (Item is TReportTableItem) or (Item is TReportFormItem));
end;

function TReportEngine.BandHeight(ABand: TReportBand): Double;
begin
  if (ABand = nil) or not Shown(ABand) then
    Exit(0);
  if HasFixedHeight(ABand) then
    Exit(ABand.Height);
  var Image := BuildBand(ABand, ColumnWidth(ABand));
  try
    Result := Image.Height;
  finally
    Image.Free;
  end;
end;
{$ENDREGION}

{$REGION 'pages'}
function TReportEngine.ContentWidth: Double;
begin
  Result := FPageWidth - FDocument.MarginLeft - FDocument.MarginRight;
end;

function TReportEngine.ColumnWidth(ABand: TReportBand): Double;
begin
  { the band of the columns is measured before they are open too; the summary is under them, as wide as the page }
  if (ABand = FDown) and (FDown <> nil) or (ABand.Kind = rbSummary) then
    Result := ContentWidth
  else
    Result := FlowWidth;
  if (ABand.Kind = rbData) and (ABand.ColumnCount > 1) then
    Result := (Result - (ABand.ColumnCount - 1) * ABand.ColumnGap) / ABand.ColumnCount;
end;

function TReportEngine.FlowWidth: Double;
begin
  Result := if FDown = nil then ContentWidth else
    (ContentWidth - (FDown.ColumnCount - 1) * FDown.ColumnGap) / FDown.ColumnCount;
end;

function TReportEngine.FlowLeft: Double;
begin
  Result := FDocument.MarginLeft;
  if FDown <> nil then
    Result := Result + FDownColumn * (FlowWidth + FDown.ColumnGap);
end;

function TReportEngine.IsAcross(ABand: TReportBand): Boolean;
begin
  Result := (ABand.ColumnCount > 1) and (ABand <> FDown);
end;

procedure TReportEngine.OpenColumns;
begin
  FDownColumn := 0;
  FDownTop := FRow;
  FDownBottom := FRow;
  FDownStart := FRow;
  FDownHasRow := False;
end;

procedure TReportEngine.BeginColumns;
begin
  OpenColumns;
  FDownPageTop := FTop;
end;

procedure TReportEngine.NextColumn;
begin
  FlushColumns;
  FDownBottom := Max(FDownBottom, FRow);
  Inc(FDownColumn);
  FRow := FDownTop;
  FRepeated.Clear;
  RepeatHeaders;
  FDownStart := FRow;
  FDownHasRow := False;
  { a column that begins lower than the page does is not the top of a page: what is higher than it goes on }
  FTop := FRow - (FDownTop - FPageTop);
end;

procedure TReportEngine.MoveOn;
begin
  { a column without a row is as short as those after it }
  if (FDown <> nil) and (FDownColumn < FDown.ColumnCount - 1) and (FRow > FDownStart + Tolerance) then
    NextColumn
  else
    NewPage;
end;

procedure TReportEngine.EndColumns;
begin
  if FDown = nil then
    Exit;
  FlushColumns;
  FRow := Max(FRow, FDownBottom);
  FTop := FDownPageTop;
  FDown := nil;
end;

function TReportEngine.SummaryHeight: Double;
begin
  Result := 0;
  var Before := FContexts;
  FContexts := nil;
  try
    for var Band in FDocument.Bands do
    begin
      if Band.Kind <> rbSummary then
        Continue;
      if Band.NewPage then
        Break;
      Result := Result + BandHeight(Band);
    end;
  finally
    FContexts := Before;
  end;
end;

function TReportEngine.EndsColumns(AContext: TRowContext; ALast: Integer): Boolean;
begin
  Result := (FDown <> nil) and (ALast >= High(AContext.Rows));
  for var Context in FContexts do
    if (Context <> AContext) and (Context.Band <> nil) then
      Result := Result and (Context.Current >= High(Context.Rows));
end;

procedure TReportEngine.MakeRoom(ANeeded: Double; AIsLast: Boolean);
begin
  { columns begun low on the page, under a title: what no column there holds and a new page does }
  if (FDown <> nil) and FDownHasRow and (FDownColumn < FDown.ColumnCount - 1) and
    (ANeeded > FBottom - FRow + Tolerance) and (ANeeded <= FNextRoom + Tolerance) and
    (ANeeded > FNextRoom - (FDownTop - FPageTop) + Tolerance) then
  begin
    NewPage;
    Exit;
  end;

  { not where a column has a header and no row yet: it is not left for a total's sake }
  if (FDown <> nil) and AIsLast and (FDownHasRow or (FRow <= FDownTop + Tolerance)) then
  begin
    var Summary := SummaryHeight;
    if (Summary > 0) and (Max(FDownBottom, FRow + ANeeded) + Summary > FBottom + Tolerance) and
      (ANeeded + Summary <= FBottom - FPageTop + Tolerance) then
    begin
      { no column helps where those before this one are already too long }
      if Max(FDownBottom, FRow) + Summary > FBottom + Tolerance then
        NewPage
      else
        MoveOn;
      Exit;
    end;
  end;
  if (ANeeded > FBottom - FRow + Tolerance) and (ANeeded <= FNextRoom + Tolerance) then
    MoveOn;
end;

function TReportEngine.AtTop: Boolean;
begin
  Result := FRow <= FTop + Tolerance;
end;

function TReportEngine.AtPageTop: Boolean;
begin
  Result := AtTop and ((FDown = nil) or (FDownColumn = 0));
end;

{ The lines of a table's cells: where two cells touch one line is drawn, the thicker, and of two as thick the lower or
  the right cell's. The cells get it too, for the files that draw their own. ALines: after which mark each is drawn }
procedure JoinCellLines(AImage: TBandImage; ALines: TList<TPair<Integer, TReportMark>>);
type
  { a side of a cell: a level one goes across at Place }
  TCellSide = record
    Place, First, Last: Double;
    Cell: Integer;
    Side: TReportSide;
    HasLine: Boolean;
    Edge: TReportEdge;
  end;
const
  Near = 0.02;

  procedure Join(ASides: TList<TCellSide>; AIsLevel: Boolean; ALastMark: Integer);
  begin
    ASides.Sort(TComparer<TCellSide>.Construct(
      function(const ALeftSide, ARightSide: TCellSide): Integer
      begin
        Result := CompareValue(ALeftSide.Place, ARightSide.Place, 1E-9);
        if Result = 0 then
          Result := CompareValue(ALeftSide.First, ARightSide.First, 1E-9);
        if Result = 0 then
          Result := ALeftSide.Cell - ARightSide.Cell;
      end));

    var GroupStart := 0;
    while GroupStart < ASides.Count do
    begin
      var GroupEnd := GroupStart;
      while (GroupEnd + 1 < ASides.Count) and (ASides[GroupEnd + 1].Place - ASides[GroupStart].Place <= Near) do
        Inc(GroupEnd);

      { every place where one of them begins or ends }
      var Sides: TArray<TCellSide>;
      var Stops: TArray<Double>;
      SetLength(Sides, GroupEnd - GroupStart + 1);
      SetLength(Stops, 2 * Length(Sides));
      for var I := 0 to High(Sides) do
      begin
        Sides[I] := ASides[GroupStart + I];
        Stops[2 * I] := Sides[I].First;
        Stops[2 * I + 1] := Sides[I].Last;
      end;
      TArray.Sort<Double>(Stops);
      GroupStart := GroupEnd + 1;

      { of each side: what is drawn along it, is it one line, has the other cell one everywhere }
      var Drawn: TArray<TReportEdge>;
      var IsDrawn, IsMixed, IsAlone: TArray<Boolean>;
      SetLength(Drawn, Length(Sides));
      SetLength(IsDrawn, Length(Sides));
      SetLength(IsMixed, Length(Sides));
      SetLength(IsAlone, Length(Sides));

      var Open := -1;
      var OpenFrom: Double := 0;
      var OpenTo: Double := 0;
      var Finish: TProc :=
        procedure
        begin
          if Open < 0 then
            Exit;
          var Side := Sides[Open];
          var Whole := AImage.Marks[Side.Cell].Mark;
          var Line := NewMark(rmLine, if AIsLevel then TReportRect.Make(OpenFrom, Side.Place, OpenTo - OpenFrom, 0) else
            TReportRect.Make(Side.Place, OpenFrom, 0, OpenTo - OpenFrom), nil);
          Line.Source := Whole.Source;
          Line.Role := Whole.Role;
          Line.HiddenOn := Whole.HiddenOn;
          Line.Color := Side.Edge.Color;
          Line.LineWidth := Side.Edge.Width;
          Line.LineStyle := Side.Edge.Style;
          ALines.Add(TPair<Integer, TReportMark>.Create(ALastMark, Line));
          Open := -1;
        end;

      { the sides are in the order they begin: those before Passed have ended }
      var Passed := 0;
      for var I := 0 to High(Stops) - 1 do
      begin
        if Stops[I + 1] - Stops[I] <= Near then
          Continue;
        var Middle := (Stops[I] + Stops[I + 1]) / 2;
        while (Passed <= High(Sides)) and (Sides[Passed].Last < Middle) do
          Inc(Passed);

        var Winner := -1;
        var Here: TArray<Integer> := nil;
        for var K := Passed to High(Sides) do
        begin
          if Sides[K].First > Middle then
            Break;
          if Sides[K].Last < Middle then
            Continue;
          Here := Here + [K];
          if not Sides[K].HasLine then
            Continue;
          if Winner < 0 then
            Winner := K
          else
          begin
            var More := Sides[K].Edge.Weight - Sides[Winner].Edge.Weight;
            if (More > 0.001) or (More > -0.001) and (Sides[K].Side in [rsLeft, rsTop]) then
              Winner := K;
          end;
        end;

        for var K in Here do
        begin
          var OtherHas := False;
          for var Other in Here do
            OtherHas := OtherHas or (Other <> K) and Sides[Other].HasLine;
          IsAlone[K] := IsAlone[K] or not OtherHas;
          if Winner < 0 then
            Continue;
          if IsDrawn[K] and not Drawn[K].IsLike(Sides[Winner].Edge) then
            IsMixed[K] := True;
          Drawn[K] := Sides[Winner].Edge;
          IsDrawn[K] := True;
        end;

        { on with the line where it looks the same }
        if (Open >= 0) and ((Winner < 0) or (Stops[I] - OpenTo > Near) or
          not Sides[Open].Edge.IsLike(Sides[Winner].Edge) or
          (AImage.Marks[Sides[Open].Cell].Mark.Role <> AImage.Marks[Sides[Winner].Cell].Mark.Role) or
          (AImage.Marks[Sides[Open].Cell].Mark.HiddenOn <> AImage.Marks[Sides[Winner].Cell].Mark.HiddenOn)) then
          Finish();
        if Winner >= 0 then
        begin
          if Open < 0 then
          begin
            Open := Winner;
            OpenFrom := Stops[I];
          end;
          OpenTo := Stops[I + 1];
        end;
      end;
      Finish();
      Finish := nil;

      for var I := 0 to High(Sides) do
      begin
        if not Sides[I].HasLine or not IsDrawn[I] or not IsMixed[I] and Drawn[I].IsLike(Sides[I].Edge) or
          IsMixed[I] and IsAlone[I] then
          Continue;
        var Placed := AImage.Marks[Sides[I].Cell];
        { its own: a header's is on every page }
        Placed.Mark.Cell := Copy(Placed.Mark.Cell);
        if IsMixed[I] then
          { the cells beside it have each their part }
          Exclude(Placed.Mark.Cell[0].Frame, Sides[I].Side)
        else
          Placed.Mark.Cell[0].Edges[Sides[I].Side] := Drawn[I];
        AImage.Marks[Sides[I].Cell] := Placed;
      end;
    end;
  end;

begin
  var Items := TDictionary<NativeUInt, Integer>.Create;
  var Level := TList<TCellSide>.Create;
  var Upright := TList<TCellSide>.Create;
  try
    { the last cell of each table }
    for var I := 0 to AImage.Marks.Count - 1 do
      if AImage.Marks[I].Box <> nil then
        Items.AddOrSetValue(AImage.Marks[I].Mark.Source, I);

    { the tables in the order they end: so the lines are in the marks' order }
    for var LastCell := 0 to AImage.Marks.Count - 1 do
    begin
      var Source := AImage.Marks[LastCell].Mark.Source;
      if (AImage.Marks[LastCell].Box = nil) or (Items[Source] <> LastCell) then
        Continue;
      Level.Clear;
      Upright.Clear;
      for var I := 0 to LastCell do
      begin
        var Placed := AImage.Marks[I];
        if (Placed.Box = nil) or (Placed.Mark.Source <> Source) then
          Continue;
        for var Side := Low(TReportSide) to High(TReportSide) do
        begin
          var IsLevel := Side in [rsTop, rsBottom];
          var One: TCellSide;
          One.Cell := I;
          One.Side := Side;
          One.HasLine := Side in Placed.Mark.Cell[0].Frame;
          One.Edge := Placed.Mark.Cell[0].Edges[Side];
          One.Place := if Side = rsLeft then Placed.Mark.Bounds.Left else if Side = rsRight then Placed.Mark.Bounds.Right else
            if Side = rsTop then Placed.Mark.Bounds.Top else Placed.Mark.Bounds.Bottom;
          One.First := if IsLevel then Placed.Mark.Bounds.Left else Placed.Mark.Bounds.Top;
          One.Last := if IsLevel then Placed.Mark.Bounds.Right else Placed.Mark.Bounds.Bottom;
          if IsLevel then
            Level.Add(One)
          else
            Upright.Add(One);
        end;
      end;
      Join(Upright, False, LastCell);
      Join(Level, True, LastCell);
    end;
  finally
    Upright.Free;
    Level.Free;
    Items.Free;
  end;
end;

procedure TReportEngine.Emit(AImage: TBandImage; ALeft, ATop: Double);
begin
  FinishTables(AImage);
  var Placed := TBandImage.Create;
  var CellLines := TList<TPair<Integer, TReportMark>>.Create;
  try
    MoveMarks(AImage, Placed, ALeft, ATop);
    JoinCellLines(Placed, CellLines);
    var NextLine := 0;
    { those of the tables whose last cell is before AMark }
    var DrawLines: TProc<Integer> :=
      procedure(AMark: Integer)
      begin
        while (NextLine < CellLines.Count) and (CellLines[NextLine].Key < AMark) do
        begin
          var Line := CellLines[NextLine].Value;
          if Line.Role = mrContent then
            Line.Role := FRole;
          FPage.Marks.Add(Line);
          Inc(NextLine);
        end;
      end;
    for var I := 0 to Placed.Marks.Count - 1 do
    begin
      var Mark := Placed.Marks[I];
      DrawLines(I);
      if Mark.Target <> '' then
      begin
        var Link: TReportLink;
        Link.Bounds := Mark.Mark.Bounds;
        Link.Target := Mark.Target;
        Link.HiddenOn := Mark.Mark.HiddenOn;
        FPage.Links.Add(Link);
      end;
      if (Mark.Mark.Kind = rmCell) and (Mark.Mark.Cell = nil) then
        Continue;

      var Role := if Mark.Mark.Role = mrContent then FRole else Mark.Mark.Role;
      var Final := Mark.Mark;
      if Mark.Box <> nil then
      begin
        { a cell, now that its size is known }
        var Drawn := TBandImage.Create;
        try
          var Box := Mark.Box[0];
          var Parts: TArray<TReportCellPart>;
          if ShrinkText(Box, Mark.Mark.Bounds, Parts) then
          begin
            { its own: a header's is on every page }
            Final.Cell := Copy(Final.Cell);
            Final.Cell[0].FontSize := Box.Look.FontSize;
            Final.Cell[0].Stretch := Box.Layout.Stretch;
            Final.Cell[0].TextHeight := if Length(Box.Layout.Lines) > 1 then Box.Layout.Height else 0;
            if Box.IsHtml then
              Final.Cell[0].Parts := Parts;
          end;
          { its lines come when all the cells are there }
          Box.Look.Frame := [];
          AddBox(Drawn, Box.Item, Mark.Mark.Bounds, Box.Look);
          AddDiagonal(Drawn, Mark.Mark);
          AddTextLines(Drawn, Box.Item, Mark.Mark.Bounds, Box.Look, Box.Layout, Box.HorzAlign, Box.VertAlign, Box.Padding,
            Box.Angle);
          for var Part in Drawn.Marks do
          begin
            var Piece := Part.Mark;
            Piece.Role := Role;
            Piece.HiddenOn := Mark.Mark.HiddenOn;
            FPage.Marks.Add(Piece);
          end;
        finally
          Drawn.Free;
        end;
      end;
      Final.Role := Role;
      if Mark.Chart <> nil then
        Final.Image := ChartPicture(Mark.Chart[0]);
      if Mark.Stamp <> nil then
      begin
        Final.Image := StampPicture(Mark.Stamp[0]);
        if Final.Image < 0 then
          Continue;
      end;
      if (Final.Kind = rmCell) and not (roPrint in Final.HiddenOn) then
        NoteSigned(Final.Cell[0].SignAs, if (Mark.Box <> nil) and (Mark.Box[0].SignText <> '') then Mark.Box[0].SignText else
          Final.Cell[0].Text);
      FPage.Marks.Add(Final);
    end;
    DrawLines(MaxInt);
    DrawLines := nil;
  finally
    CellLines.Free;
    Placed.Free;
  end;
  for var Pair in AImage.Repeats do
    FRepeated.AddOrSetValue(Pair.Key, Pair.Value);
end;

function SaidValue(const AValue: Variant): string;
begin
  Result := if ReportValueIsNull(AValue) then 'null' else VarToStr(AValue);
end;

{ a check the function may have set }
function Truth(const AFunction, AProperty: string; const AValue: Variant): Boolean;
begin
  if VarType(AValue) <> varBoolean then
    raise EReportScript.Create(AFunction, SRes(@SReportBadScriptValue, [AProperty, SaidValue(AValue)]));
  Result := Boolean(AValue);
end;

function IsFalse(const AValue: Variant): Boolean;
begin
  Result := (VarType(AValue) = varBoolean) and not Boolean(AValue);
end;

{ title, groupHeader: as the template names them }
function BandKindName(ABand: TReportBand): string;
begin
  Result := GetEnumName(TypeInfo(TReportBandKind), Ord(ABand.Kind)).Substring(2);
  Result := LowerCase(Result.Substring(0, 1)) + Result.Substring(1);
end;

function TReportEngine.Shown(ABand: TReportBand): Boolean;
begin
  var PrintingBefore := FPrinting;
  FPrinting := ABand;
  try
    try
      Result := IsTrue(ABand.VisibleIf);
      var Answer: Variant;
      if Result and (FScript <> nil) and FScript.HasFunction('onBand') then
      begin
        var Arguments: TArray<Variant> := [ABand.Name, BandKindName(ABand)];
        Ask(ABand, 'onBand', nil, 0, Arguments, Answer, True);
        Result := not IsFalse(Answer);
      end;
      if Result and (Trim(ABand.OnBeforePrint) <> '') then
      begin
        var Values: TArray<Variant> := [ABand.Name, BandKindName(ABand), True];
        if Ask(ABand, ABand.OnBeforePrint, ['name', 'kind', 'visible'], 2, Values, Answer) then
          Result := Truth(Trim(ABand.OnBeforePrint), 'visible', Values[2]) and not IsFalse(Answer);
      end;
    except
      on Error: EReportScript do
      begin
        Locate(Error, ABand, nil);
        raise;
      end;
    end;
  finally
    FPrinting := PrintingBefore;
  end;
end;

procedure TReportEngine.AfterPrint(ABand: TReportBand; AIsRepeated: Boolean);
begin
  if Trim(ABand.OnAfterPrint) = '' then
    Exit;
  var PrintingBefore := FPrinting;
  FPrinting := ABand;
  try
    var Values: TArray<Variant> := [ABand.Name, BandKindName(ABand), Int64(PageNumber), AIsRepeated];
    var Answer: Variant;
    try
      if Fire(ABand.OnAfterPrint, ['name', 'kind', 'page', 'repeated'], 4, Values, Answer) then
        Inc(FScriptChanges);
    except
      on Error: EReportScript do
      begin
        Locate(Error, ABand, nil);
        raise;
      end;
    end;
  finally
    FPrinting := PrintingBefore;
  end;
end;

function TReportEngine.Allowed(ABand: TReportBand): Boolean;
begin
  Result := Shown(ABand);
  if Result and Assigned(FOnBandPrint) then
    FOnBandPrint(FEventSender, ABand, Result);
end;

{ as the reader counts }
function TReportEngine.PageNumber: Integer;
begin
  Result := FPages.Count;
  if FCountsThrough then
  begin
    FAsksBundle := True;
    Inc(Result, FPagesBefore);
  end;
end;

procedure TReportEngine.StartPage;
begin
  FPage := TReportPage.Create(FPageWidth, FPageHeight);
  FPages.Pages.Add(FPage);
  { asked for the number only by an event: a bundle runs again what read it }
  if Trim(FDocument.OnStartPage) <> '' then
  begin
    var PageValues: TArray<Variant> := [Int64(PageNumber)];
    var PageAnswer: Variant;
    if Fire(FDocument.OnStartPage, ['page'], 1, PageValues, PageAnswer) then
      Inc(FScriptChanges);
  end;
  FRow := FDocument.MarginTop;
  FSigned := nil;
  FRepeated.Clear;
  FColumn := 0;
  FColumnHeight := 0;

  FRole := mrBackground;
  for var Band in FDocument.Bands do
    if (Band.Kind = rbBackground) and Allowed(Band) then
    begin
      var Image := BuildBand(Band, FPageWidth);
      try
        { from the paper's corner, under everything }
        Emit(Image, 0, 0);
        AfterPrint(Band);
      finally
        Image.Free;
      end;
    end;

  if FDocument.Watermark <> '' then
  begin
    { as wide as three quarters of the diagonal }
    var Face := FPages.Fonts.Face(FDocument.FontName, True, False);
    var Diagonal := Sqrt(Sqr(FPageWidth) + Sqr(FPageHeight));
    var Size := Min(Diagonal * 0.75 / Max(ReportTextWidth(FPages.Fonts, Face, 1, FDocument.Watermark), 0.01), 160);
    var Look := Default(TTextLook);
    Look.Face := Face;
    Look.FontSize := Size;
    Look.Color := $FFE6E6E6;
    var Image := TBandImage.Create;
    try
      AddTextLines(Image, nil, TReportRect.Make(-FPageWidth, 0, FPageWidth * 3, FPageHeight), Look,
        LayoutReportText(FPages.Fonts, Face, Size, FDocument.Watermark, 0, wrNone), haCenter, vaMiddle, 0, -45);
      Emit(Image, 0, 0);
    finally
      Image.Free;
    end;
  end;

  { the first on the page: nothing has to leave room for it }
  FSerialHeight := AddSerial;
  FRow := FRow + FSerialHeight;
  FRole := mrContent;

  FFooterHeight := 0;
  for var Band in FDocument.Bands do
    if Band.Kind = rbPageFooter then
      FFooterHeight := FFooterHeight + BandHeight(Band);
  FBottom := FPageHeight - FDocument.MarginBottom - FFooterHeight;
  { the signed code: a strip under the footers, a square beside them }
  if FDocument.SignatureCode = scPdf417 then
    FBottom := FBottom - SignatureRoom.Height - CodeGap;
  FFooterTop := FBottom;
  if (FDocument.SignatureCode = scQrCode) and (FDocument.SignaturePlace in [spBottomLeft, spBottomCenter,
    spBottomRight]) then
    FBottom := Min(FBottom, SignatureRoom.Top - CodeGap);

  { the title before the first page's header }
  var TitleTop := FRow;
  if FPages.Count = 1 then
    for var Band in FDocument.Bands do
      if Band.Kind = rbTitle then
      begin
        FTop := FRow;
        PrintBand(Band);
        if Band.NewPage then
        begin
          EndPage;
          StartPage;
          Exit;
        end;
        { it went over the page: that one has its header already }
        if FPages.Count > 1 then
          Exit;
      end;

  var TitleHeight := FRow - TitleTop;

  { a title that took the page (a cover): no header under it, and what follows begins on the next page }
  if (FPages.Count = 1) and (FRow > TitleTop + Tolerance) and (FBottom - FRow < 1) then
  begin
    FTop := TitleTop;
    Exit;
  end;

  FRole := mrPageHeader;
  for var Band in FDocument.Bands do
    if (Band.Kind = rbPageHeader) and Allowed(Band) then
    begin
      var Image := BuildBand(Band, ContentWidth);
      try
        Emit(Image, FDocument.MarginLeft, FRow);
        AfterPrint(Band);
        FRow := FRow + Image.Height;
      finally
        Image.Free;
      end;
    end;
  { or beside the headers }
  if (FDocument.SignatureCode = scQrCode) and (FDocument.SignaturePlace in [spTopLeft, spTopCenter, spTopRight]) then
    FRow := Max(FRow, SignatureRoom.Bottom + CodeGap);
  FRole := mrContent;
  { a page without the title has that much more room: what needs it goes there }
  FTop := FRow - TitleHeight;
  FPageTop := FTop;
  if FBottom - FTop < 1 then
    raise EReportEngine.Create(SRes(@SReportNoRoom));
end;

procedure TReportEngine.EndPage;
begin
  { a footer speaks of the rows above it, not of the one that did not fit }
  var Places: TArray<Integer>;
  SetLength(Places, Length(FContexts));
  for var I := 0 to High(FContexts) do
  begin
    Places[I] := FContexts[I].Current;
    if FContexts[I].LastPrinted >= 0 then
      FContexts[I].Current := FContexts[I].LastPrinted;
  end;

  var FooterRow := FFooterTop;
  FRole := mrPageFooter;
  for var Band in FDocument.Bands do
    if (Band.Kind = rbPageFooter) and Allowed(Band) then
    begin
      var Image := BuildBand(Band, ContentWidth);
      try
        Emit(Image, FDocument.MarginLeft, FooterRow);
        AfterPrint(Band);
        FooterRow := FooterRow + Image.Height;
      finally
        Image.Free;
      end;
    end;

  FRole := mrContent;
  AddSignature;
  for var I := 0 to High(FContexts) do
    FContexts[I].Current := Places[I];
  for var Root in FRoots.Values do
  begin
    Root.PageFirst := -1;
    Root.PageLast := -1;
  end;
end;

procedure TReportEngine.RepeatHeaders;
begin
  FRole := mrRepeated;
  for var Context in FContexts do
  begin
    if Context.Band = nil then
      Continue;
    if Context.HeaderShown then
      for var Band in Context.Band.Bands do
        if (Band.Kind = rbDataHeader) and Band.RepeatOnPage and Allowed(Band) then
        begin
          var Image := BuildBand(Band, FlowWidth);
          try
            Emit(Image, FlowLeft, FRow);
            AfterPrint(Band, True);
            FRow := FRow + Image.Height;
          finally
            Image.Free;
          end;
        end;
    for var I := 0 to Context.OpenGroups - 1 do
      if Context.Groups[I].Header.RepeatOnPage and Allowed(Context.Groups[I].Header) then
      begin
        var Image := BuildBand(Context.Groups[I].Header, FlowWidth);
        try
          Emit(Image, FlowLeft, FRow);
          AfterPrint(Context.Groups[I].Header, True);
          FRow := FRow + Image.Height;
        finally
          Image.Free;
        end;
      end;
  end;
  FRole := mrContent;
  FTop := FRow;
  if FBottom - FTop < 1 then
    raise EReportEngine.Create(SRes(@SReportNoRoom));
end;

procedure TReportEngine.NewPage;
begin
  EndPage;
  StartPage;
  if FDown <> nil then
    OpenColumns;
  RepeatHeaders;
  if FDown <> nil then
  begin
    FDownStart := FRow;
    FDownPageTop := FTop;
  end;
end;

procedure TReportEngine.FlushColumns;
begin
  if FColumn > 0 then
  begin
    FRow := FRow + FColumnHeight;
    FColumn := 0;
    FColumnHeight := 0;
  end;
end;

{ in a file of cells a text cut by the end of a page is one text, in its upper part }
procedure ClearCellText(var ALower: TBandMark);
begin
  ALower.Mark.Cell := Copy(ALower.Mark.Cell);
  ALower.Mark.Cell[0].Text := '';
  ALower.Mark.Cell[0].Parts := nil;
  ALower.Mark.Cell[0].TextHeight := 0;
  ALower.Mark.Cell[0].Value := Null;
end;

{ a row higher than the page: the lines that fit above, the rest below }
procedure SplitCellText(var AUpper, ALower: TBandMark);
begin
  { each part its own copy }
  AUpper.Box := Copy(AUpper.Box);
  ALower.Box := Copy(ALower.Box);
  var Lines := AUpper.Box[0].Layout.Lines;
  var Room := AUpper.Mark.Bounds.Height - 2 * AUpper.Box[0].Padding;
  var Above := 0;
  if AUpper.Box[0].Layout.IsRich then
    { each line as high as its letters }
    while (Above < Length(Lines)) and (AUpper.Box[0].Layout.HeightOf(Above) <= Room + 0.01) do
    begin
      Room := Room - AUpper.Box[0].Layout.HeightOf(Above);
      Inc(Above);
    end
  else if AUpper.Box[0].Layout.LineHeight > 0 then
    Above := EnsureRange(Trunc(Room / AUpper.Box[0].Layout.LineHeight + 0.01), 0, Length(Lines));
  { two lines at least on either side }
  if (Above > 2) and (Above = High(Lines)) then
    Dec(Above);
  AUpper.Box[0].Layout.Lines := Copy(Lines, 0, Above);
  ALower.Box[0].Layout.Lines := Copy(Lines, Above, MaxInt);
  { its parts are as they were laid out }
  AUpper.Box[0].Overflow := ofCut;
  ALower.Box[0].Overflow := ofCut;
  ClearCellText(ALower);
end;

destructor TTableRun.Destroy;
begin
  Write := nil;
  if Assigned(Release) then
    Release();
  Context.Free;
  inherited;
end;

{ further down in the same image }
procedure LowerMark(var AMark: TBandMark; ABy: Double);
begin
  AMark.Top := AMark.Top + ABy;
  AMark.Bottom := AMark.Bottom + ABy;
  AMark.Mark.Bounds.Top := AMark.Mark.Bounds.Top + ABy;
  AMark.Mark.PivotY := AMark.Mark.PivotY + ABy;
  AMark.Mark.Clip.Top := AMark.Mark.Clip.Top + ABy;
  if AMark.Mark.Bars <> nil then
  begin
    AMark.Mark.Bars := Copy(AMark.Mark.Bars);
    for var I := 0 to High(AMark.Mark.Bars) do
      AMark.Mark.Bars[I].Top := AMark.Mark.Bars[I].Top + ABy;
  end;
end;

procedure TReportEngine.AddTableRows(AInto: TBandImage; const ASection: TBandSection; AKind: TReportRowKind; AFirst,
  ALast: Integer; ATop, AStretch: Double);
begin
  var Context := ASection.Run.Context;
  var Before := FContexts;
  var PrintingBefore := FPrinting;
  var CurrentBefore := Context.Current;
  var BlankBefore := Context.Blank;
  var Rows: TBandImage := nil;
  try
    { the empty rows of a form are no rows of the page }
    var Last := Min(ALast, Context.RecordCount - 1);
    FContexts := ASection.Run.Contexts;
    Context.PageFirst := if AFirst > Last then -1 else Context.FirstOf(AFirst);
    if Last >= 0 then
      Last := Context.LastOf(Last);
    Context.PageLast := Last;
    Context.LastPrinted := Last;
    Context.Current := Max(Last, 0);
    Context.Blank := Context.Blank or (AKind = rkData);
    FPrinting := if AKind = rkData then Context.Band else ASection.Run.PageBand;

    Rows := ASection.Run.Write(AKind, AStretch);
    for var I := 0 to Rows.Marks.Count - 1 do
    begin
      var Placed := Rows.Marks[I];
      if AKind <> rkData then
        Placed.Mark.Role := mrTablePage;
      Placed.Mark.HiddenOn := Placed.Mark.HiddenOn + ASection.HiddenOn;
      Rows.Marks[I] := Placed;
    end;
    MoveMarks(Rows, AInto, ASection.Left, ATop);
  finally
    Rows.Free;
    Context.Current := CurrentBefore;
    Context.Blank := BlankBefore;
    FPrinting := PrintingBefore;
    FContexts := Before;
  end;
end;

procedure TReportEngine.FinishTables(AImage: TBandImage);
begin
  for var I := 0 to High(AImage.Sections) do
  begin
    var Section := AImage.Sections[I];
    if (Section.Run = nil) or (Section.Slot < 0) then
      Continue;
    AddTableRows(AImage, Section, rkPageFooter, Section.FirstRecord, Section.Run.Records - 1, Section.Slot);
    AImage.Sections[I].Slot := -1;
  end;
end;

procedure TReportEngine.FillTables(AImage: TBandImage; ARoom: Double);
begin
  for var I := 0 to High(AImage.Sections) do
  begin
    var Section := AImage.Sections[I];
    if (Section.Run = nil) or not Section.Run.FillPage or (Section.Run.RecordHeight < 1) then
      Continue;

    var Space := ARoom - AImage.Height;
    var Count := Trunc(Space / Section.Run.RecordHeight + 0.001);
    var Stretch: Double := 0;
    if Section.Run.RowsPerPage > 0 then
      Count := Min(Count, Section.Run.RowsPerPage - (Section.Run.Records - Section.FirstRecord))
    else if Count > 0 then
      Stretch := Max(Space / Count - Section.Run.RecordHeight, 0);
    if Count <= 0 then
      Continue;

    var RowHeight := Section.Run.RecordHeight + Stretch;
    Space := Count * RowHeight;
    for var J := 0 to AImage.Marks.Count - 1 do
      if AImage.Marks[J].Top >= Section.FillAt - Tolerance then
      begin
        var Placed := AImage.Marks[J];
        LowerMark(Placed, Space);
        AImage.Marks[J] := Placed;
      end;
    for var J := 0 to Count - 1 do
      AddTableRows(AImage, Section, rkData, 0, -1, Section.FillAt + J * RowHeight, Stretch);
    AImage.Height := AImage.Height + Space;
    for var J := 0 to High(AImage.Sections) do
      if AImage.Sections[J].Slot >= Section.FillAt - Tolerance then
        AImage.Sections[J].Slot := AImage.Sections[J].Slot + Space;
    { one takes all there is }
    Break;
  end;
end;

{ where the records of this page have to end; Infinity: anywhere }
function RecordLimit(const ASection: TBandSection): Double;
begin
  Result := Infinity;
  if (ASection.Run <> nil) and (ASection.Run.RowsPerPage > 0) and
    (ASection.Run.Records - ASection.FirstRecord > ASection.Run.RowsPerPage) then
    Result := ASection.Breaks[ASection.Run.RowsPerPage - 1];
end;

function TReportEngine.NeedsCut(AImage: TBandImage; ARoom: Double): Boolean;
begin
  if AImage.Height > ARoom + Tolerance then
    Exit(True);
  for var Section in AImage.Sections do
    if RecordLimit(Section) < Infinity then
      Exit(True);
  Result := False;
end;

{ AImage keeps what is above the cut; the rest is given back, from 0 }
function IsHeld(const ASection: TBandSection; APlace: Double): Boolean;
begin
  Result := False;
  for var Span in ASection.Held do
    if (APlace > Span.First + Tolerance) and (APlace < Span.Last - Tolerance) then
      Exit(True);
end;

function TReportEngine.Cut(AImage: TBandImage; ARoom: Double): TBandImage;
type
  PBandMark = ^TBandMark;
const
  { a table's name: how near above it, and how high at most }
  NameGap = 4;
  NameHeight = 14;
begin
  { A table of many pages is cut once a page, and each cut looked at - and copied - every mark that was left:
    16,000 rows took nine seconds, four times as long for twice the rows. Only the marks that can reach the cut
    are looked at now, and those under it stay in their list. Above[I]: no mark from I on starts higher. }
  { a page's footer under the last of its rows }
  var Room := ARoom;
  for var Section in AImage.Sections do
    if Section.Run <> nil then
    begin
      if (Section.Slot + Section.Run.FooterHeight > ARoom + Tolerance) and (Section.Slot >= 0) and
        (Section.Top + Section.HeaderHeight < ARoom - Section.Run.FooterHeight) then
        Room := Min(Room, ARoom - Section.Run.FooterHeight);
      Room := Min(Room, RecordLimit(Section));
    end;
  ARoom := Room;

  var Count := AImage.Marks.Count;
  var Items := AImage.Marks.List;
  var Above: TArray<Double>;
  SetLength(Above, Count + 1);
  Above[Count] := Infinity;
  for var I := Count - 1 downto 0 do
    Above[I] := Min(Above[I + 1], Min(Items[I].Top, Items[I].Bottom));

  { the first mark from which all are under APlace }
  var UnderFrom :=
    function(APlace: Double): Integer
    begin
      var First := 0;
      var Last := Count;
      while First < Last do
      begin
        var Middle := (First + Last) div 2;
        if Above[Middle] >= APlace - Tolerance then
          Last := Middle
        else
          First := Middle + 1;
      end;
      Result := First;
    end;

  { not through a line of text or a picture: up to its top }
  var Place := ARoom;
  var Reach := UnderFrom(ARoom);
  var Moved: Boolean;
  repeat
    Moved := False;
    for var I := 0 to Reach - 1 do
    begin
      var Mark: PBandMark := @Items[I];
      { one that is higher than the page and begins it can be nowhere better: the rest is cut without it }
      if not Mark.Divisible and (Mark.Top < Place - Tolerance) and (Mark.Bottom > Place + Tolerance) and
        not (AtTop and (Mark.Top < 1) and (Mark.Bottom - Mark.Top > PageRoom)) then
      begin
        Place := Mark.Top;
        Moved := True;
      end;
    end;
    { a table: between two of its rows, unless the first is higher than the room }
    for var Section in AImage.Sections do
      if (Place > Section.Top + Section.HeaderHeight + Tolerance) and (Place < Section.Bottom - Tolerance) then
      begin
        var RowEnd := -1.0;
        { of those a merged cell's text does not allow; taken where the page has nothing else }
        var HeldEnd := -1.0;
        for var Candidate in Section.Breaks do
          if (Candidate <= Place + Tolerance) and (Candidate > Section.Top + Section.HeaderHeight + Tolerance) then
            if IsHeld(Section, Candidate) then
              HeldEnd := Candidate
            else
              RowEnd := Candidate
          else if Candidate > Place + Tolerance then
            Break;
        if (RowEnd < 0) and (HeldEnd >= 0) then
          RowEnd := if AtTop and (Section.Top <= 1) then HeldEnd else Section.Top;
        { between two groups, if one of them has room }
        if Section.GroupEnds <> nil then
        begin
          var GroupEnd := -1.0;
          for var Candidate in Section.GroupEnds do
            if (Candidate <= Place + Tolerance) and (Candidate > Section.Top + Section.HeaderHeight + Tolerance) then
              GroupEnd := Candidate;
          if GroupEnd >= 0 then
            RowEnd := GroupEnd
          else if ((Section.Top > 1) or not AtTop) and (Section.GroupEnds[0] - Section.Top <= FBottom - FTop) then
            RowEnd := Section.Top;
        end;
        { it can stand whole on the next page }
        if (RowEnd < 0) and (Section.Top > 1) then
          RowEnd := Section.Top;
        if (RowEnd >= 0) and (RowEnd < Place - Tolerance) then
        begin
          Place := RowEnd;
          Moved := True;
        end;
      end;
  until not Moved;

  { and a header is not left without a row }
  for var Section in AImage.Sections do
    if (Place > Section.Top + Tolerance) and (Place <= Section.Top + Section.HeaderHeight + Tolerance) and
      (Section.Top > 1) then
      Place := Section.Top;

  { nor the line that names a table without the table }
  for var Section in AImage.Sections do
    if (Section.Top > 1) and (Abs(Place - Section.Top) <= Tolerance) then
    begin
      var NameTop := Place;
      for var I := 0 to Reach - 1 do
        if (Items[I].Bottom <= Place + Tolerance) and (Items[I].Bottom > Section.Top - NameGap) and
          (Items[I].Top >= Section.Top - NameHeight) then
          NameTop := Min(NameTop, Items[I].Top);
      for var Other in AImage.Sections do
        if (Other.Bottom <= Section.Top + Tolerance) and (Other.Bottom > NameTop + Tolerance) then
          NameTop := Place;
      for var I := 0 to Reach - 1 do
        if not Items[I].Divisible and (Items[I].Top < NameTop - Tolerance) and (Items[I].Bottom > NameTop + Tolerance) then
          NameTop := Place;
      if (NameTop >= 1) or not AtTop then
        Place := NameTop;
      Break;
    end;

  { a row between its lines only where no page can hold it, and with two lines of each cell }
  if not AtTop then
    for var I := 0 to Reach - 1 do
      if (Items[I].Box <> nil) and not Items[I].Box[0].Merged and (Items[I].Top < Place - Tolerance) and
        (Items[I].Bottom > Place + Tolerance) then
      begin
        if Items[I].Bottom - Items[I].Top <= PageRoom then
          Exit(nil);
        var Layout := Items[I].Box[0].Layout;
        if (Length(Layout.Lines) > 1) and
          (Layout.HeightOf(0) + Layout.HeightOf(1) + 2 * Items[I].Box[0].Padding > Place - Items[I].Top + 0.01) then
          Exit(nil);
      end;
  if Place < 1 then
  begin
    { not a line of it fits: all of it on the next page }
    if not AtTop then
      Exit(nil);
    { taller than the page itself: cut where the page ends }
    Place := ARoom;
  end;

  { a row cut between its lines: the rest needs its margins once more, and what is under it goes down }
  var Extra: Double := 0;
  for var I := 0 to Reach - 1 do
    if (Items[I].Box <> nil) and not Items[I].Box[0].Merged and (Items[I].Top < Place - Tolerance) and
      (Items[I].Bottom > Place + Tolerance) then
    begin
      var Mark := Items[I];
      var Upper := Mark;
      var Lower := Mark;
      Upper.Mark.Bounds.Height := Place - Mark.Top;
      SplitCellText(Upper, Lower);
      Extra := Max(Extra, Lower.Box[0].Layout.Height + 2 * Lower.Box[0].Padding - (Mark.Bottom - Place));
    end;

  Result := TBandImage.Create;
  Result.Height := AImage.Height - Place + Extra;
  var Shift := -Place;
  for var Section in AImage.Sections do
  begin
    if Section.Bottom <= Place + Tolerance then
      Continue;
    var Rest := Section;
    Rest.Breaks := nil;
    Rest.HeaderHeight := Section.HeaderHeight - Section.PageRows;
    Rest.PageRows := 0;
    var RecordsAbove := 0;
    { a header that would leave its rows no room is not repeated }
    if Rest.HeaderHeight > (FBottom - FTop) / 2 then
    begin
      Rest.HeaderHeight := 0;
      Rest.Header := nil;
    end;
    if Section.Top + Section.HeaderHeight <= Place + Tolerance then
    begin
      { the table goes on: its header first, and what the pages before say }
      if Section.Run <> nil then
      begin
        for var RowEnd in Section.Breaks do
          if RowEnd <= Place + Tolerance then
            Inc(RecordsAbove);
        RecordsAbove := Min(RecordsAbove, Section.Run.Records - Section.FirstRecord);
        Rest.FirstRecord := Section.FirstRecord + RecordsAbove;
        if (Section.Run.HeaderHeight > 0) and (Rest.FirstRecord < Section.Run.Records) then
        begin
          AddTableRows(Result, Section, rkPageHeader, Section.FirstRecord, Rest.FirstRecord - 1, Rest.HeaderHeight);
          Rest.PageRows := Section.Run.HeaderHeight;
        end;
      end;
      Rest.HeaderHeight := Rest.HeaderHeight + Rest.PageRows;
      Shift := Shift + Rest.HeaderHeight;
      Result.Height := Result.Height + Rest.HeaderHeight;
      for var Mark in Rest.Header do
      begin
        var Again := Mark;
        Again.Mark.Role := mrRepeated;
        Result.Marks.Add(Again);
      end;
      Rest.Top := 0;
      Rest.Bottom := Section.Bottom + Shift + Extra;
    end
    else
    begin
      Rest.Top := Section.Top + Shift + (if Section.Top > Place - Tolerance then Extra else 0);
      Rest.Bottom := Section.Bottom + Shift + Extra;
    end;
    var Ends: TArray<Double>;
    for var RowEnd in Section.Breaks do
      if RowEnd > Place + Tolerance then
      begin
        SetLength(Ends, Length(Section.Breaks));
        Break;
      end;
    var EndCount := 0;
    for var RowEnd in Section.Breaks do
      if RowEnd > Place + Tolerance then
      begin
        Ends[EndCount] := RowEnd + Shift + Extra;
        Inc(EndCount);
      end;
    SetLength(Ends, EndCount);
    Rest.Breaks := Ends;
    Rest.GroupEnds := nil;
    for var GroupEnd in Section.GroupEnds do
      if GroupEnd > Place + Tolerance then
        Rest.GroupEnds := Rest.GroupEnds + [GroupEnd + Shift + Extra];
    Rest.Held := nil;
    for var Span in Section.Held do
      if Span.Last > Place + Tolerance then
      begin
        var SpanBelow := Span;
        SpanBelow.First := Max(Span.First, Place) + Shift + Extra;
        SpanBelow.Last := Span.Last + Shift + Extra;
        Rest.Held := Rest.Held + [SpanBelow];
      end;
    if Section.Run <> nil then
    begin
      Rest.Slot := if (Section.Slot < 0) or (Rest.FirstRecord >= Section.Run.Records) and (RecordsAbove > 0) then -1 else
        Section.Slot + Shift + Extra;
      Rest.FillAt := Max(Section.FillAt + Shift + Extra, Rest.Top + Rest.HeaderHeight);
    end;
    Result.Sections := Result.Sections + [Rest];
  end;

  var Kept := TBandImage.Create;
  var Below := TBandImage.Create;
  var Parts := TBandImage.Create;
  try
    { from here on all are under the cut, clear of it (one that ends on it is kept): they stay where they are }
    Reach := UnderFrom(Place + 3 * Tolerance);
    for var I := 0 to Reach - 1 do
    begin
      var Mark := Items[I];
      if Mark.Bottom <= Place + Tolerance then
        Kept.Marks.Add(Mark)
      else if Mark.Top >= Place - Tolerance then
        Below.Marks.Add(Mark)
      else if not Mark.Divisible then
        Kept.Marks.Add(Mark)
      else
      begin
        var Upper := Mark;
        var Lower := Mark;
        Upper.Bottom := Place;
        Upper.Mark.Bounds.Top := Mark.Top;
        Upper.Mark.Bounds.Height := Place - Mark.Top;
        Lower.Top := Place;
        Lower.Mark.Bounds.Top := Place;
        Lower.Mark.Bounds.Height := Mark.Bottom - Place;
        if (Mark.Box <> nil) and not Mark.Box[0].Merged then
          SplitCellText(Upper, Lower)
        else if (Mark.Box = nil) and (Mark.Mark.Kind = rmCell) and (Mark.Mark.Cell <> nil) then
          ClearCellText(Lower);
        if Mark.Box <> nil then
        begin
          Lower.Bottom := Lower.Bottom + Extra;
          Lower.Mark.Bounds.Height := Lower.Mark.Bounds.Height + Extra;
        end;
        Kept.Marks.Add(Upper);
        Parts.Marks.Add(Lower);
      end;
    end;
    MoveMarks(Parts, Result, 0, Shift);
    MoveMarks(Below, Result, 0, Shift + Extra);

    { the rest: moved down in place, then the list itself changes hands - the repeated header, the lower parts
      and the few found under the cut before Reach go in front of it, as they were before }
    for var I := Reach to Count - 1 do
    begin
      var Mark: PBandMark := @Items[I];
      LowerMark(Mark^, Shift + Extra);
    end;
    Items := nil;
    var Rest := AImage.Marks;
    Rest.DeleteRange(0, Reach);
    Rest.InsertRange(0, Result.Marks.ToArray);
    AImage.Marks := Result.Marks;
    Result.Marks := Rest;
    AImage.Marks.Clear;
    AImage.Marks.AddRange(Kept.Marks);
    AImage.Height := Place;

    { the footer of this page, where the records go on on the next }
    for var I := 0 to High(AImage.Sections) do
    begin
      var Section := AImage.Sections[I];
      if (Section.Run = nil) or (Section.Slot < 0) or (Section.Slot + Section.Run.FooterHeight <= Place + Tolerance) then
        Continue;
      AImage.Sections[I].Slot := -1;
      if Section.Top + Section.HeaderHeight > Place + Tolerance then
        Continue;
      var RecordsAbove := 0;
      for var RowEnd in Section.Breaks do
        if RowEnd <= Place + Tolerance then
          Inc(RecordsAbove);
      AddTableRows(AImage, Section, rkPageFooter, Section.FirstRecord, Section.FirstRecord + RecordsAbove - 1, Place);
      AImage.Height := Max(AImage.Height, Place + Section.Run.FooterHeight);
    end;
  finally
    Parts.Free;
    Below.Free;
    Kept.Free;
  end;
end;

{ the band goes on paper at FRow: its line in the outline }
procedure TReportEngine.NoteOutline(ABand: TReportBand);
begin
  if (ABand.Outline = '') and (ABand.Kind <> rbGroupHeader) or
    (FContexts <> nil) and FContexts[High(FContexts)].Blank then
    Exit;

  var Entry: TReportOutlineEntry;
  var PrintingBefore := FPrinting;
  FPrinting := ABand;
  try
    Entry.Caption := Trim(if ABand.Outline <> '' then TemplateOf(ABand.Outline).Evaluate(Self, '') else
      FormatReportValue(ExpressionOf(ABand.Expression).Evaluate(Self), ''));
  finally
    FPrinting := PrintingBefore;
  end;
  if Entry.Caption = '' then
    Exit;

  { within the groups that are open and the rows that have a line }
  Entry.Level := 0;
  for var I := 0 to High(FContexts) do
  begin
    Entry.Level := Entry.Level + FContexts[I].OpenGroups;
    if (I < High(FContexts)) and (FContexts[I].Band <> nil) and (FContexts[I].Band.Outline <> '') then
      Inc(Entry.Level);
  end;
  var Deepest := if FPages.Outline.Count = 0 then 0 else FPages.Outline.Last.Level + 1;
  Entry.Level := Min(Entry.Level, Deepest);
  Entry.Page := FPages.Count - 1;
  Entry.Top := FRow;
  FPages.Outline.Add(Entry);
end;

{ what is left of a band that was cut has nothing to print: no page is begun for it }
function IsVoid(AImage: TBandImage): Boolean;
begin
  Result := AImage.Sections = nil;
  for var Mark in AImage.Marks do
    if Mark.Box <> nil then
      Result := Result and (Mark.Box[0].Layout.Lines = nil) and (Mark.Box[0].Look.Frame = []) and (Mark.Box[0].Look.Fill = 0)
    else
      Result := Result and (Mark.Mark.Kind = rmCell) and ((Mark.Mark.Cell = nil) or (Mark.Mark.Cell[0].Text = ''));
end;

procedure TReportEngine.PrintBand(ABand: TReportBand);
begin
  if (ABand = nil) or not Allowed(ABand) then
    Exit;
  FlushColumns;

  var IsNoted := False;
  { the summary is printed when the columns are done, as wide as the page }
  var Image := BuildBand(ABand, FlowWidth);
  try
    if (Image.Height > FBottom - FRow + Tolerance) and not AtTop and not ABand.CanSplit then
    begin
      { a table may begin here if its header and a row fit: it is made to be cut }
      var Tabular := (Length(Image.Sections) > 0) and (Image.Height > FBottom - FTop) and
        (FBottom - FRow > Image.Sections[0].Top + Image.Sections[0].HeaderHeight * 3) and
        ((Image.Sections[0].Breaks = nil) or (FBottom - FRow >= Image.Sections[0].Breaks[0]));
      if not Tabular then
      begin
        MoveOn;
        { again: the page's number, a value that was hidden as repeated }
        FreeAndNil(Image);
        Image := BuildBand(ABand, FlowWidth);
      end;
    end;

    while NeedsCut(Image, FBottom - FRow) do
    begin
      var Rest: TBandImage := nil;
      if (FBottom - FRow >= 1) or AtTop then
        Rest := Cut(Image, FBottom - FRow);
      if Rest = nil then
      begin
        MoveOn;
        Continue;
      end;
      if IsVoid(Rest) then
      begin
        Rest.Free;
        Break;
      end;
      try
        if not IsNoted then
          NoteOutline(ABand);
        Emit(Image, FlowLeft, FRow);
        if not IsNoted then
          AfterPrint(ABand);
        IsNoted := True;
        FRow := FBottom;
        MoveOn;
      except
        Rest.Free;
        raise;
      end;
      Image.Free;
      Image := Rest;
    end;
    FillTables(Image, FBottom - FRow);

    if not IsNoted then
      NoteOutline(ABand);
    Emit(Image, FlowLeft, FRow);
    if not IsNoted then
      AfterPrint(ABand);
    FRow := FRow + Image.Height;
  finally
    Image.Free;
  end;
end;

function TReportEngine.PageRoom: Double;
begin
  Result := FBottom - FTop;
end;

{ before any of the functions below, while the contexts are as they print }
procedure TReportEngine.LookAhead;
begin
  FNextRoom := FBottom - FPageTop;
  if AtTop then
  begin
    FNextRoom := PageRoom;
    Exit;
  end;
  for var Context in FContexts do
  begin
    if Context.Band = nil then
      Continue;
    if Context.HeaderShown then
      for var Band in Context.Band.Bands do
        if (Band.Kind = rbDataHeader) and Band.RepeatOnPage then
          FNextRoom := FNextRoom - BandHeight(Band);
    for var I := 0 to Context.OpenGroups - 1 do
      if Context.Groups[I].Header.RepeatOnPage then
        FNextRoom := FNextRoom - BandHeight(Context.Groups[I].Header);
  end;
end;

{ a band's height, or of one that will go on over pages its first piece }
function TReportEngine.LeadHeight(ABand: TReportBand; ABefore: Double; out AIsPart: Boolean): Double;
begin
  AIsPart := False;
  if (ABand = nil) or not Shown(ABand) then
    Exit(0);
  if HasFixedHeight(ABand) and (ABand.Height <= PageRoom) and
    (not ABand.CanSplit or (ABefore + ABand.Height <= FBottom - FRow + Tolerance)) then
    Exit(ABand.Height);
  var Image := BuildBand(ABand, ColumnWidth(ABand));
  try
    Result := Image.Height;
    if (Result <= PageRoom) and (not ABand.CanSplit or (ABefore + Result <= FBottom - FRow + Tolerance)) then
      Exit;

    var Piece := Result;
    if Image.Sections <> nil then
    begin
      if Image.Sections[0].Breaks <> nil then
        Piece := Max(Image.Sections[0].Breaks[0], Image.Sections[0].Top + Image.Sections[0].HeaderHeight * 3 + Tolerance);
    end
    else if ABand.CanSplit then
    begin
      { down to the first place where no line or picture is cut }
      Piece := 0;
      for var Mark in Image.Marks do
        if not Mark.Divisible and ((Piece = 0) or (Mark.Bottom < Piece)) then
          Piece := Mark.Bottom;
      var HasGrown := Piece > 0;
      while HasGrown do
      begin
        HasGrown := False;
        for var Mark in Image.Marks do
          if not Mark.Divisible and (Mark.Top < Piece - Tolerance) and (Mark.Bottom > Piece + Tolerance) then
          begin
            Piece := Mark.Bottom;
            HasGrown := True;
          end;
      end;
      if Piece = 0 then
        Piece := Result;
    end;
    AIsPart := Piece < Result - Tolerance;
    Result := Min(Result, Piece);
  finally
    Image.Free;
  end;
end;

{ What comes right after the current row with no other row between: the totals of the groups that end with it, of the
  data, of the rows it belongs to, the summary. From the group ALevel outwards; AIsFilled: the empty rows are there }
function TReportEngine.ClosingHeight(ABefore: Double; ALevel: Integer; AIsFilled: Boolean): Double;
var
  Total: Double;

  { False: no more after it }
  function Take(ABand: TReportBand): Boolean;
  begin
    var IsPart: Boolean;
    var Height := LeadHeight(ABand, ABefore + Total, IsPart);
    Result := ABefore + Total + Height <= FNextRoom + Tolerance;
    if Result then
      Total := Total + Height;
    Result := Result and not IsPart;
  end;

  { its totals, with the context as they are printed in; False: something else follows it, or no room }
  function TakeContext(AContext: TRowContext; AGroup: Integer; AIsDone: Boolean): Boolean;
  begin
    Result := False;
    for var I := AGroup downto 0 do
    begin
      if AContext.Groups[I].Last <> AContext.Current then
        Exit;
      AContext.OpenGroups := I + 1;
      if not Take(AContext.Groups[I].Footer) then
        Exit;
    end;
    if not AIsDone and ((AContext.Current < High(AContext.Rows)) or (AContext.Band.MinRows > Length(AContext.Rows))) then
      Exit;

    AContext.OpenGroups := 0;
    AContext.Current := Max(High(AContext.Rows), 0);
    for var Child in AContext.Band.Bands do
      if (Child.Kind = rbDataFooter) and not Take(Child) then
        Exit;

    { other rows beside these }
    var IsAfter := False;
    for var Band in (if AContext.Band.Parent = nil then FDocument.Bands else AContext.Band.Parent.Bands) do
      if Band = AContext.Band then
        IsAfter := True
      else if IsAfter and (Band.Kind = rbData) then
        Exit;
    Result := True;
  end;

begin
  Total := 0;
  var Before := FContexts;
  try
    for var I := High(Before) downto 0 do
    begin
      FContexts := Copy(Before, 0, I + 1);
      var Context := Before[I];
      if Context.Band = nil then
        Exit(Total);
      var OpenBefore := Context.OpenGroups;
      var CurrentBefore := Context.Current;
      var BlankBefore := Context.Blank;
      Context.Blank := False;
      try
        if not TakeContext(Context, if I = High(Before) then ALevel else High(Context.Groups),
          AIsFilled and (I = High(Before))) then
          Exit(Total);
      finally
        Context.OpenGroups := OpenBefore;
        Context.Current := CurrentBefore;
        Context.Blank := BlankBefore;
      end;
    end;

    FContexts := nil;
    { under columns the summary is not in the column of the last row: see MakeRoom }
    if FDown = nil then
      for var Band in FDocument.Bands do
        if (Band.Kind = rbSummary) and (Band.NewPage or not Take(Band)) then
          Break;
    Result := Total;
  finally
    FContexts := Before;
  end;
end;

{ of the rows from the current one to ALast, which are beside each other }
function TReportEngine.LineHeight(AContext: TRowContext; ALast: Integer): Double;
begin
  var Place := AContext.Current;
  Result := 0;
  for var I := Place to ALast do
  begin
    AContext.Current := I;
    Result := Max(Result, BandHeight(AContext.Band));
  end;
  AContext.Current := Place;
end;

{ the current row with the first of the rows below it, or with the totals it ends }
function TReportEngine.RowNeed(AContext: TRowContext; ABefore: Double): Double;
begin
  if IsAcross(AContext.Band) then
  begin
    { those beside each other; the last of them with the totals }
    var Inner := High(AContext.Groups);
    var LastRow := if Inner >= 0 then AContext.Groups[Inner].Last else High(AContext.Rows);
    Result := LineHeight(AContext, Min(LastRow, AContext.Current + AContext.Band.ColumnCount - 1));
    if LastRow - AContext.Current < AContext.Band.ColumnCount then
    begin
      var Place := AContext.Current;
      AContext.Current := LastRow;
      Result := Result + ClosingHeight(ABefore + Result, Inner, False);
      AContext.Current := Place;
    end;
    Exit;
  end;

  var IsPart: Boolean;
  Result := LeadHeight(AContext.Band, ABefore, IsPart);
  if IsPart then
    Exit;
  for var Child in AContext.Band.Bands do
    if Child.Kind = rbData then
    begin
      var Below := DataNeed(Child, ABefore + Result);
      if Below < 0 then
        Continue;
      if ABefore + Result + Below <= FNextRoom + Tolerance then
        Result := Result + Below;
      Exit;
    end;
  Result := Result + ClosingHeight(ABefore + Result, High(AContext.Groups), False);
end;

{ the headers of a data band, of the groups its first row begins, and that row }
function TReportEngine.StartNeed(AContext: TRowContext; ABefore: Double): Double;
begin
  var GroupsBefore := Copy(AContext.Groups);
  var OpenBefore := AContext.OpenGroups;
  Result := 0;
  try
    AContext.OpenGroups := 0;
    for var Child in AContext.Band.Bands do
      if Child.Kind = rbDataHeader then
        Result := Result + BandHeight(Child);

    { within its groups, as it will be printed }
    var InnerLast := High(AContext.Rows);
    for var I := 0 to High(AContext.Groups) do
    begin
      AContext.OpenGroups := I;
      InnerLast := GroupEnd(AContext, I, 0, InnerLast);
      AContext.Groups[I].First := 0;
      AContext.Groups[I].Last := InnerLast;
    end;
    var Whole: Double := 0;
    if (AContext.Groups <> nil) and AContext.Groups[0].Header.KeepTogether then
    begin
      AContext.OpenGroups := 0;
      Whole := Result + MeasureSpan(AContext, 0, 0, AContext.Groups[0].Last);
      if ABefore + Whole > FNextRoom then
        Whole := 0
      else
      begin
        { and with what comes after it, as PrintSpan asks }
        AContext.Current := AContext.Groups[0].Last;
        Whole := Whole + ClosingHeight(ABefore + Whole, -1, False);
        AContext.Current := 0;
      end;
    end;
    for var I := 0 to High(AContext.Groups) do
    begin
      AContext.OpenGroups := I;
      Result := Result + BandHeight(AContext.Groups[I].Header);
    end;
    AContext.OpenGroups := Length(AContext.Groups);
    Result := Max(Result + RowNeed(AContext, ABefore + Result), Whole);
  finally
    AContext.OpenGroups := OpenBefore;
    AContext.Groups := GroupsBefore;
  end;
end;

{ of the rows below the current one; -1: there is nothing to print }
function TReportEngine.DataNeed(ABand: TReportBand; ABefore: Double): Double;
begin
  var Context := NewContext(ABand, TableOf(ABand.Table, ABand));
  var Before := FContexts;
  try
    SelectRows(Context, ABand.Link, ABand.Filter, ABand.Sort);
    var HasEmpty := ABand.PrintIfEmpty or (ABand.MinRows > 0) or ABand.FillPage;
    if (Context.Rows = nil) and not HasEmpty then
      Exit(-1);
    if ABand.NewPage or (Context.Rows = nil) then
      Exit(0);
    FindGroups(Context);
    Push(Context);
    Result := StartNeed(Context, ABefore);
  finally
    FContexts := Before;
    Context.Free;
  end;
end;

{ its place is settled: the first of a group or of the data has been looked at with its header, a group that is kept
  together as a whole; one that has no room here goes to the next page anyway }
function TReportEngine.IsPlaced(AContext: TRowContext): Boolean;
begin
  var Inner := High(AContext.Groups);
  Result := AContext.Blank or AtPageTop or
    (AContext.Current = (if Inner >= 0 then AContext.Groups[Inner].First else 0)) or
    not AContext.Band.CanSplit and HasFixedHeight(AContext.Band) and
    (AContext.Band.Height > FBottom - FRow + Tolerance) and
    { the column after it may be too short for what comes after the row }
    ((FDown = nil) or (FDownColumn = FDown.ColumnCount - 1));
  for var Context in FContexts do
    for var Group in Context.Groups do
      Result := Result or Group.IsWhole;
end;

{ the row and every total there may be after it have room here, all of them of a height that is known: nothing has to be
  asked, not even whether they are shown }
function TReportEngine.SurelyFits(AContext: TRowContext): Boolean;
begin
  var Total: Double := AContext.Band.Height;
  Result := HasFixedHeight(AContext.Band);
  for var Context in FContexts do
    if Context.Band <> nil then
      for var Child in Context.Band.Bands do
        if Child.Kind in [rbGroupFooter, rbDataFooter] then
        begin
          Total := Total + Child.Height;
          Result := Result and HasFixedHeight(Child);
        end
        else if (Child.Kind = rbData) and (Context = AContext) then
          Result := False;
  for var Band in FDocument.Bands do
    if Band.Kind = rbSummary then
    begin
      Total := Total + Band.Height;
      Result := Result and HasFixedHeight(Band);
    end;
  Result := Result and (Total <= FBottom - FRow + Tolerance) and
    ((FDown = nil) or (FDownBottom + Total <= FBottom + Tolerance));
end;

{ A row that would be the last on the page while what belongs to it is on the next goes there with it }
procedure TReportEngine.KeepRow(AContext: TRowContext);
begin
  if IsPlaced(AContext) then
    Exit;

  var Inner := High(AContext.Groups);
  var IsAsked := AContext.Current = (if Inner >= 0 then AContext.Groups[Inner].Last else High(AContext.Rows));
  var HasBelow := False;
  for var Child in AContext.Band.Bands do
    HasBelow := HasBelow or (Child.Kind = rbData);
  if not IsAsked and not HasBelow or SurelyFits(AContext) then
    Exit;
  LookAhead;
  { rows below this one come after it: the summary is theirs to keep }
  var IsLast := EndsColumns(AContext, AContext.Current);
  if IsLast and HasBelow then
    for var Child in AContext.Band.Bands do
      if Child.Kind = rbData then
        IsLast := IsLast and (DataNeed(Child, 0) < 0);
  if not HasBelow and (ClosingHeight(0, Inner, False) = 0) and not (IsLast and (SummaryHeight > 0)) then
    Exit;
  MakeRoom(RowNeed(AContext, 0), IsLast);
end;

procedure TReportEngine.PrintRow(AContext: TRowContext);
begin
  var Band := AContext.Band;
  if IsAcross(Band) then
  begin
    if Allowed(Band) then
    begin
      var Width := ColumnWidth(Band);
      { the last ones beside each other, with the totals under them }
      if (FColumn = 0) and not IsPlaced(AContext) then
      begin
        var Inner := High(AContext.Groups);
        var LastRow := if Inner >= 0 then AContext.Groups[Inner].Last else High(AContext.Rows);
        if (LastRow - AContext.Current < Band.ColumnCount) and not SurelyFits(AContext) then
        begin
          LookAhead;
          var Needed := RowNeed(AContext, 0);
          if (Needed > FBottom - FRow + Tolerance) and (Needed <= FNextRoom + Tolerance) then
            MoveOn;
        end;
      end;

      var Image := BuildBand(Band, Width);
      try
        if (Image.Height > FBottom - FRow + Tolerance) and not (AtTop and (FColumn = 0)) then
        begin
          if FColumn > 0 then
            FlushColumns;
          MoveOn;
          FreeAndNil(Image);
          Image := BuildBand(Band, Width);
        end;
        NoteOutline(Band);
        var IsNoted := False;
        { taller than the page: it goes on in the first column of the next one, the rows after it beside its end }
        while Image.Height > FBottom - FRow + Tolerance do
        begin
          var Rest := Cut(Image, FBottom - FRow);
          if IsVoid(Rest) then
          begin
            Rest.Free;
            Break;
          end;
          try
            Emit(Image, FlowLeft, FRow);
            if not IsNoted then
              AfterPrint(Band);
            IsNoted := True;
            FRow := FBottom;
            MoveOn;
          except
            Rest.Free;
            raise;
          end;
          Image.Free;
          Image := Rest;
        end;
        Emit(Image, FlowLeft + FColumn * (Width + Band.ColumnGap), FRow);
        if not IsNoted then
          AfterPrint(Band);
        FColumnHeight := Max(FColumnHeight, Image.Height);
        Inc(FColumn);
        if FColumn = Band.ColumnCount then
          FlushColumns;
      finally
        Image.Free;
      end;
    end;
  end
  else
  begin
    KeepRow(AContext);
    PrintBand(Band);
  end;

  FDownHasRow := True;
  if AContext.Blank then
    Exit;
  if AContext.PageFirst < 0 then
    AContext.PageFirst := AContext.Current;
  AContext.PageLast := AContext.Current;
  AContext.LastPrinted := AContext.Current;

  for var Child in Band.Bands do
    if Child.Kind = rbData then
      PrintData(Child);
  if AContext.Groups = nil then
    ForgetAnswers(AContext);
end;

function TReportEngine.MeasureData(ABand: TReportBand): Double;
begin
  Result := 0;
  var Context := NewContext(ABand, TableOf(ABand.Table, ABand));
  var Before := FContexts;
  try
    SelectRows(Context, ABand.Link, ABand.Filter, ABand.Sort);
    if Context.Rows = nil then
      Exit;
    FindGroups(Context);
    Push(Context);
    for var Child in ABand.Bands do
      if Child.Kind in [rbDataHeader, rbDataFooter] then
        Result := Result + BandHeight(Child);
    Result := Result + MeasureSpan(Context, 0, 0, High(Context.Rows));
  finally
    FContexts := Before;
    Context.Free;
  end;
end;

function TReportEngine.MeasureSpan(AContext: TRowContext; ALevel, AFirst, ALast: Integer): Double;
begin
  Result := 0;
  var Place := AContext.Current;
  var OpenBefore := AContext.OpenGroups;
  var GroupsBefore := Copy(AContext.Groups);

  if ALevel >= Length(AContext.Groups) then
    for var I := AFirst to ALast do
    begin
      AContext.Current := I;
      var RowHeight := BandHeight(AContext.Band);
      if not IsAcross(AContext.Band) or ((I - AFirst) mod AContext.Band.ColumnCount = 0) then
        Result := Result + RowHeight;
      for var Child in AContext.Band.Bands do
        if Child.Kind = rbData then
          Result := Result + MeasureData(Child);
    end
  else
  begin
    var First := AFirst;
    while First <= ALast do
    begin
      var Last := GroupEnd(AContext, ALevel, First, ALast);
      AContext.Groups[ALevel].First := First;
      AContext.Groups[ALevel].Last := Last;
      { open as it is when the header is printed, and then the rows }
      AContext.OpenGroups := ALevel;
      AContext.Current := First;
      Result := Result + BandHeight(AContext.Groups[ALevel].Header);
      AContext.OpenGroups := ALevel + 1;
      Result := Result + MeasureSpan(AContext, ALevel + 1, First, Last);
      AContext.Current := Last;
      Result := Result + BandHeight(AContext.Groups[ALevel].Footer);
      First := Last + 1;
    end;
  end;

  AContext.Current := Place;
  AContext.OpenGroups := OpenBefore;
  AContext.Groups := GroupsBefore;
end;

procedure TReportEngine.PrintSpan(AContext: TRowContext; ALevel, AFirst, ALast: Integer);
begin
  if ALevel >= Length(AContext.Groups) then
  begin
    for var I := AFirst to ALast do
    begin
      AContext.Current := I;
      PrintRow(AContext);
    end;
    FlushColumns;
    Exit;
  end;

  var First := AFirst;
  while First <= ALast do
  begin
    AContext.Current := First;
    AContext.OpenGroups := ALevel;
    var Last := GroupEnd(AContext, ALevel, First, ALast);
    AContext.Groups[ALevel].First := First;
    AContext.Groups[ALevel].Last := Last;
    var Header := AContext.Groups[ALevel].Header;
    LookAhead;
    var Whole: Double := 0;
    if Header.KeepTogether then
      Whole := MeasureSpan(AContext, ALevel, First, Last);
    AContext.Groups[ALevel].IsWhole := Header.KeepTogether and (Whole <= FNextRoom + Tolerance);

    if Header.NewPage and (First > 0) and not AtTop then
      NewPage
    else if not AtPageTop then
    begin
      { the whole group on one page when asked; its header with the first row always }
      var Needed: Double := 0;
      var IsLast := EndsColumns(AContext, Last);
      if AContext.Groups[ALevel].IsWhole then
      begin
        { and with the totals that come after it }
        AContext.Current := Last;
        Needed := Whole + ClosingHeight(Whole, ALevel - 1, False);
        AContext.Current := First;
      end
      else
      begin
        { the groups as they will be when each band is printed: their totals may be in it }
        Needed := BandHeight(Header);
        var InnerLast := Last;
        for var Inner := ALevel + 1 to High(AContext.Groups) do
        begin
          AContext.OpenGroups := Inner;
          InnerLast := GroupEnd(AContext, Inner, First, InnerLast);
          AContext.Groups[Inner].First := First;
          AContext.Groups[Inner].Last := InnerLast;
          Needed := Needed + BandHeight(AContext.Groups[Inner].Header);
        end;
        AContext.OpenGroups := Length(AContext.Groups);
        Needed := Needed + RowNeed(AContext, Needed);
        AContext.OpenGroups := ALevel;
        IsLast := EndsColumns(AContext, First);
        { no page holds both: the header where it is }
        if Needed > FNextRoom + Tolerance then
          Needed := BandHeight(Header);
      end;
      if FDown <> nil then
        MakeRoom(Needed, IsLast)
      else if Needed > FBottom - FRow + Tolerance then
        NewPage;
    end;

    FRepeated.Clear;
    { printed within its own group; open for the pages to come only after it }
    PrintBand(Header);
    AContext.OpenGroups := ALevel + 1;
    PrintSpan(AContext, ALevel + 1, First, Last);

    AContext.OpenGroups := ALevel + 1;
    AContext.Current := Last;
    PrintBand(AContext.Groups[ALevel].Footer);
    AContext.OpenGroups := ALevel;
    if ALevel = 0 then
      ForgetAnswers(AContext);
    First := Last + 1;
  end;
end;

procedure TReportEngine.PrintBlankRows(AContext: TRowContext);
begin
  var Band := AContext.Band;
  var Missing := Band.MinRows - Length(AContext.Rows);
  if (Missing <= 0) and not Band.FillPage then
    Exit;

  var Place := AContext.Current;
  AContext.Blank := True;
  try
    AContext.Current := Length(AContext.Rows);
    while Missing > 0 do
    begin
      { the last one with the totals }
      if (Missing = 1) and not Band.FillPage and not IsAcross(Band) and not AtTop then
      begin
        LookAhead;
        var Needed := BandHeight(Band);
        Needed := Needed + ClosingHeight(Needed, -1, True);
        MakeRoom(Needed, FDown = Band);
      end;
      PrintRow(AContext);
      AContext.Current := AContext.Current + 1;
      Dec(Missing);
    end;

    if Band.FillPage then
    begin
      var RowHeight := Max(BandHeight(Band), 1);
      { room for all that comes after them: not a page for a total alone }
      LookAhead;
      var FooterHeight := ClosingHeight(RowHeight, -1, True);
      { columns filled downwards: each of those left, the totals under the last one and the summary under all }
      var Summary := if FDown = Band then SummaryHeight else 0;
      while True do
      begin
        var IsLastColumn := (FDown <> Band) or (FDownColumn = Band.ColumnCount - 1);
        var Under := Summary + (if IsLastColumn then FooterHeight else 0);
        while FRow + RowHeight + Under <= FBottom + Tolerance do
        begin
          PrintRow(AContext);
          AContext.Current := AContext.Current + 1;
        end;
        if IsLastColumn then
          Break;
        NextColumn;
      end;
    end;
  finally
    FlushColumns;
    AContext.Blank := False;
    AContext.Current := Place;
  end;
end;

procedure TReportEngine.PrintData(ABand: TReportBand);
begin
  var IsRoot := ABand.Parent = nil;
  var Context: TRowContext;
  if IsRoot then
    Context := RootContext(ABand)
  else
  begin
    Context := NewContext(ABand, TableOf(ABand.Table, ABand));
    try
      SelectRows(Context, ABand.Link, ABand.Filter, ABand.Sort);
      FindGroups(Context);
    except
      Context.Free;
      raise;
    end;
  end;

  var Before := FContexts;
  try
    if (Context.Rows = nil) and not ABand.PrintIfEmpty and (ABand.MinRows = 0) and not ABand.FillPage then
      Exit;
    if ABand.NewPage and not AtTop then
      NewPage;

    Push(Context);
    var IsDown := IsRoot and (ABand.ColumnCount > 1) and (ABand.ColumnOrder = coDown);
    { the headers with the first row }
    if not AtTop and (Context.Rows <> nil) then
    begin
      { the room of a new page, not of a second column; what is measured is a column wide }
      LookAhead;
      if IsDown then
        FDown := ABand;
      var Needed := StartNeed(Context, 0);
      if IsDown then
        FDown := nil;
      { a next column for rows below a row; the columns themselves begin on a page }
      MakeRoom(Needed, not IsRoot and EndsColumns(Context, 0));
    end;
    if IsDown then
    begin
      FDown := ABand;
      BeginColumns;
    end;
    for var Child in ABand.Bands do
      if Child.Kind = rbDataHeader then
        PrintBand(Child);
    Context.HeaderShown := True;

    PrintSpan(Context, 0, 0, High(Context.Rows));
    Context.OpenGroups := 0;
    PrintBlankRows(Context);
    Context.Current := Max(High(Context.Rows), 0);

    for var Child in ABand.Bands do
      if Child.Kind = rbDataFooter then
        PrintBand(Child);
    if IsRoot then
      EndColumns;
  finally
    if IsRoot then
      FDown := nil;
    Context.HeaderShown := False;
    FContexts := Before;
    if not IsRoot then
      Context.Free;
  end;
end;

procedure TReportEngine.Walk;
begin
  FContexts := nil;
  FDown := nil;
  FRoots.Clear;
  FTotals.Clear;
  FPrinting := nil;
  FAnswers.Clear;
  FDocument.GetPageSize(FPageWidth, FPageHeight);
  var NoValues: TArray<Variant> := nil;
  var Answer: Variant;
  Fire(FDocument.OnStart, nil, 0, NoValues, Answer);
  StartPage;

  for var Band in FDocument.Bands do
    if Band.Kind = rbData then
      PrintData(Band);
  for var Band in FDocument.Bands do
    if Band.Kind = rbSummary then
    begin
      if Band.NewPage and not AtTop then
        NewPage;
      PrintBand(Band);
    end;
  EndPage;
end;

procedure TReportEngine.DesignBand(ABand: TReportBand);
begin
  var Width := if ABand.Kind = rbBackground then FPageWidth else ColumnWidth(ABand);
  FPage := TReportPage.Create(Width, ABand.Height);
  FPages.Pages.Add(FPage);
  var Image := BuildBand(ABand, Width);
  try
    Emit(Image, 0, 0);
  finally
    Image.Free;
  end;
end;

function TReportEngine.RunDesign(AFonts: TReportFonts): TReportPages;
begin
  FPages := TReportPages.Create(AFonts);
  FDesigning := True;
  try
    FContexts := nil;
    FDocument.GetPageSize(FPageWidth, FPageHeight);
    FDocument.VisitBands(DesignBand);
    { after the bands a page of the paper with the number's code alone, then one with the signed code }
    if FDocument.SerialCode <> ecNone then
    begin
      FPage := TReportPage.Create(FPageWidth, FPageHeight);
      FPages.Pages.Add(FPage);
      FSerialHeight := AddSerial;
    end;
    if FDocument.SignatureCode <> scNone then
    begin
      FPage := TReportPage.Create(FPageWidth, FPageHeight);
      FPages.Pages.Add(FPage);
      FSigned := nil;
      FDocument.VisitSigned(
        procedure(AName, AText: string)
        begin
          NoteSigned(AName, AText);
        end);
      AddSignature;
    end;
    Result := FPages;
  except
    FreeAndNil(FPages);
    raise;
  end;
end;

{ a new one for each walk: what the script counted in the first is not there in the second }
procedure TReportEngine.OpenScript;
begin
  { behind what the queries' functions wrote }
  FLog.Assign(FData.Notes);
  FFormScripts.Clear;
  FreeAndNil(FScript);
  FScript := NewScript(FDocument);
end;

{ nil: the template has none }
function TReportEngine.NewScript(ADocument: TReportDocument): TReportScript;
begin
  Result := nil;
  var Source := ADocument.Script.Text;
  if Trim(Source) = '' then
    Exit;
  if not FRunScripts then
    raise EReportEngine.Create(SRes(@SReportScriptsOff));
  if not Assigned(ReportScriptFactory) then
    raise EReportEngine.Create(SRes(@SReportNoScript));

  Result := ReportScriptFactory(Source, TEngineHost.Create(Self), FSeed);
end;

function TReportEngine.FormScript(ADocument: TReportDocument): TReportScript;
begin
  if FFormScripts.TryGetValue(ADocument, Result) then
    Exit;
  Result := NewScript(ADocument);
  FFormScripts.Add(ADocument, Result);
end;

procedure TReportEngine.Cancel;
begin
  FIsCancelled := True;
end;

{ between the bands and the rows of a table, and before each function of the script }
procedure TReportEngine.CheckStop;
begin
  if FIsCancelled or Assigned(FShouldStop) and FShouldStop() then
    raise EReportCancelled.Create(SRes(@SReportCancelled));
end;

{ one function may call another through value(): the time is the outermost one's }
procedure TReportEngine.EnterScript;
begin
  CheckStop;
  if (ReportScriptTotalLimit > 0) and (FScriptTime > ReportScriptTotalLimit) then
    raise EReportScript.Create('', SRes(@SReportScriptTooLong, [ReportScriptTotalLimit]));
  Inc(FScriptDepth);
  if (FScriptDepth = 1) and (ReportScriptTotalLimit > 0) then
    FScriptWatch := TStopwatch.StartNew;
end;

procedure TReportEngine.LeaveScript;
begin
  Dec(FScriptDepth);
  if (FScriptDepth = 0) and (ReportScriptTotalLimit > 0) then
    FScriptTime := FScriptTime + FScriptWatch.Elapsed.TotalMilliseconds;
end;

function TReportEngine.CallScript(AScript: TReportScript; const AName: string; const AArguments: TArray<Variant>):
  Variant;
begin
  EnterScript;
  try
    Result := AScript.Call(AName, AArguments);
  finally
    LeaveScript;
  end;
end;

function TReportEngine.Fire(const AHandler: string; const ANames: TArray<string>; AFixed: Integer;
  var AValues: TArray<Variant>;
  out AAnswer: Variant): Boolean;
begin
  AAnswer := Null;
  var Name := Trim(AHandler);
  if (Name = '') or FDesigning then
    Exit(False);
  var Script := if FForms = nil then FScript else FormScript(FForms[High(FForms)].Document);
  if (Script = nil) or not Script.HasFunction(Name) then
    raise EReportEngine.Create(SRes(@SReportNoHandler, [Name]));
  EnterScript;
  try
    AAnswer := Script.CallWith(Name, ANames, AFixed, AValues);
  finally
    LeaveScript;
  end;
  Result := True;
end;

{ The element, the forms it is in and the rows under way. By the table's rows, not by the context: a band inside
  another has a context for its measuring and another one for its printing }
function TReportEngine.PlaceKey(AElement: TReportElement): string;
begin
  Result := IntToHex(Int64(NativeUInt(AElement)), 1);
  for var I := 0 to High(FForms) do
    Result := Result + '/' + IntToHex(Int64(NativeUInt(FForms[I].Item)), 1);
  for var Context in FContexts do
    if Context.Blank or (Context.Current < 0) or (Context.Current >= Length(Context.Rows)) then
      Result := Result + ':' + IntToHex(Int64(NativeUInt(Context.Band)), 1) + '-' + IntToStr(Context.Current)
    else
      Result := Result + ':' + IntToHex(Int64(NativeUInt(Context.Band)), 1) + '.' +
        IntToStr(Context.Rows[Context.Current]);
end;

{ the groups the band being made is in; those further in are still the ones of the rows before }
function TReportEngine.GroupsNow: string;
begin
  Result := '';
  for var Context in FContexts do
  begin
    Result := Result + ':' + IntToStr(Context.OpenGroups);
    for var I := 0 to High(Context.Groups) do
      if (I < Context.OpenGroups) or (FPrinting <> nil) and
        ((Context.Groups[I].Header = FPrinting) or (Context.Groups[I].Footer = FPrinting)) then
        Result := Result + ',' + IntToStr(Context.Groups[I].First) + '-' + IntToStr(Context.Groups[I].Last);
  end;
end;

{ the rows on paper: of the bands under way, and of the outermost ones, which a page's footer speaks of }
function TReportEngine.PrintedNow: string;

  function PlaceOf(AContext: TRowContext): string;
  begin
    Result := Format(':%d,%d,%d', [AContext.PageFirst, AContext.PageLast, AContext.LastPrinted]);
  end;

begin
  Result := '';
  for var Context in FContexts do
    Result := Result + PlaceOf(Context);
  for var Root in FRoots.Values do
    Result := Result + PlaceOf(Root);
end;

procedure TReportEngine.ForgetAnswers(AContext: TRowContext);
begin
  if (FAnswers.Count > 0) and (FContexts <> nil) and (FContexts[0] = AContext) then
    FAnswers.Clear;
end;

function SameVariant(const ALeft, ARight: Variant): Boolean;
begin
  if VarType(ALeft) <> VarType(ARight) then
    Exit(False);
  Result := ReportValueIsNull(ALeft) or (ALeft = ARight);
end;

function TReportEngine.Ask(AElement: TReportElement; const AHandler: string; const ANames: TArray<string>;
  AFixed: Integer;
  var AValues: TArray<Variant>; out AAnswer: Variant; AIsPlain: Boolean; const AWhere: string): Boolean;
begin
  AAnswer := Null;
  if (Trim(AHandler) = '') or FDesigning then
    Exit(False);

  var Key := PlaceKey(AElement) + (if AIsPlain then '!' else '') + AWhere;
  var Known: TEventAnswer;
  if FAnswers.TryGetValue(Key, Known) and (Known.Changes = FScriptChanges) and
    (Length(Known.Given) = Length(AValues)) then
  begin
    var Holds := (not (erPage in Known.Reads) or (Known.Page = FPages.Count)) and
      (not (erGroups in Known.Reads) or (Known.Groups = GroupsNow)) and
      (not (erPrinted in Known.Reads) or (Known.Printed = PrintedNow));
    for var I := 0 to High(AValues) do
      Holds := Holds and SameVariant(Known.Given[I], AValues[I]);
    if Holds then
    begin
      { who asks inside another function reads what this one read }
      FReads := FReads + Known.Reads;
      AValues := Copy(Known.Values);
      AAnswer := Known.Answer;
      Exit(True);
    end;
  end;

  Known := Default(TEventAnswer);
  Known.Given := Copy(AValues);
  var ReadsBefore := FReads;
  FReads := [];
  try
    if AIsPlain then
      AAnswer := CallScript(FScript, AHandler, AValues)
    else
      Fire(AHandler, ANames, AFixed, AValues, AAnswer);
    Known.Reads := FReads;
  finally
    FReads := FReads + ReadsBefore;
  end;
  Known.Values := Copy(AValues);
  Known.Answer := AAnswer;
  Known.Changes := FScriptChanges;
  Known.Page := FPages.Count;
  if erGroups in Known.Reads then
    Known.Groups := GroupsNow;
  if erPrinted in Known.Reads then
    Known.Printed := PrintedNow;
  FAnswers.AddOrSetValue(Key, Known);
  Result := True;
end;

function ColorText(AColor: TReportColor): string;
begin
  { AARRGGBB -> #RRGGBB, or #RRGGBBAA when it is not opaque }
  Result := '#' + IntToHex(AColor and $FFFFFF, 6);
  if AColor shr 24 <> $FF then
    Result := Result + IntToHex(AColor shr 24, 2);
end;

{ a colour the function may have set; of a fill null or '' is none at all }
function ColorSet(const AFunction, AProperty: string; const AValue: Variant): TReportColor;
begin
  var Written := if ReportValueIsNull(AValue) then '' else VarToStr(AValue);
  if (AProperty = 'fill') and (Written = '') then
    Exit(0);
  if not VarIsStr(AValue) or (Trim(Written) = '') or not TryReportColor(Written, 0, Result) then
    raise EReportScript.Create(AFunction, SRes(@SReportBadScriptValue, [AProperty, SaidValue(AValue)]));
end;

procedure TReportEngine.ItemBeforePrint(AItem: TReportItem; var AShown: Boolean; out AChange: TItemChange);
begin
  AChange := Default(TItemChange);
  if (Trim(AItem.OnBeforePrint) = '') or FDesigning then
    Exit;

  { its own, behind what every item has }
  var Names: TArray<string> := ['name', 'type', 'visible'];
  var Values: TArray<Variant> := [AItem.Name, AItem.TypeName, AShown];
  var Look := LookOf(AItem);
  if AItem is TReportBarcodeItem then
  begin
    Names := Names + ['text'];
    Values := Values + [TemplateOf(TReportBarcodeItem(AItem).Text).Evaluate(Self, '')];
  end
  else if AItem is TReportCheckItem then
  begin
    var Condition := TReportCheckItem(AItem).Value;
    Names := Names + ['checked'];
    Values := Values + [(Condition <> '') and IsTrue(Condition)];
  end
  else if (AItem is TReportLineItem) or (AItem is TReportShapeItem) then
  begin
    Names := Names + ['color', 'lineWidth'];
    Values := Values + [ColorText(Look.FrameColor), Look.FrameWidth];
    if AItem is TReportShapeItem then
    begin
      Names := Names + ['fill'];
      Values := Values + [ColorText(Look.Fill)];
    end;
  end;

  var Handler := Trim(AItem.OnBeforePrint);
  var Answer: Variant;
  if not Ask(AItem, Handler, Names, 2, Values, Answer) then
    Exit;
  AShown := Truth(Handler, 'visible', Values[2]) and not IsFalse(Answer);
  AChange.IsChanged := Length(Values) > 3;
  if AItem is TReportBarcodeItem then
    AChange.Text := if ReportValueIsNull(Values[3]) then '' else VarToStr(Values[3])
  else if AItem is TReportCheckItem then
    AChange.Checked := Truth(Handler, 'checked', Values[3])
  else if AChange.IsChanged then
  begin
    Look.FrameColor := ColorSet(Handler, 'color', Values[3]);
    if ReportValueIsNull(Values[4]) or not VarIsNumeric(Values[4]) or (VarType(Values[4]) = varBoolean) or
      not (Double(Values[4]) > 0) then
      raise EReportScript.Create(Handler, SRes(@SReportBadScriptValue, ['lineWidth', SaidValue(Values[4])]));
    Look.FrameWidth := Double(Values[4]);
    if AItem is TReportShapeItem then
      Look.Fill := ColorSet(Handler, 'fill', Values[5]);
    AChange.Look := Look;
  end;
end;

{ A file of cells takes the value where there is one, so what the function wrote must not leave the old one behind: a
  new text alone is a text there too, a new value alone is printed with the format, and with both the paper says the
  text and the cell has the value }
procedure TReportEngine.TextBeforePrint(const ASubject: TEventText; var AShown: Boolean; var AText: string;
  var AValue: Variant; var AFormat: string; var ALook: TTextLook; var AAlign: TReportHorzAlign);
const
  Changeable: TArray<string> = ('visible', 'text', 'value', 'format', 'color', 'fill', 'bold',
    'italic', 'underline', 'strikeout', 'fontSize', 'fontName', 'horzAlign');
  Aligns: array[TReportHorzAlign] of string = ('left', 'center', 'right', 'justify', 'distribute');
var
  Names: TArray<string>;
  { the changeable ones, in their order }
  Values: TArray<Variant>;

  procedure Refuse(APlace: Integer);
  begin
    raise EReportScript.Create(Trim(ASubject.Handler), SRes(@SReportBadScriptValue, [Changeable[APlace],
      SaidValue(Values[APlace])]));
  end;

  function TruthAt(APlace: Integer): Boolean;
  begin
    Result := Truth(Trim(ASubject.Handler), Changeable[APlace], Values[APlace]);
  end;

begin
  if Trim(ASubject.Handler) = '' then
    Exit;
  Values := [AShown, AText, AValue, AFormat, ColorText(ALook.Color), ColorText(ALook.Fill),
    ALook.Bold, ALook.Italic, ALook.Underline, ALook.Strikeout, ALook.FontSize, ALook.FontName, Aligns[AAlign]];
  var Told := 2 + Length(ASubject.TellNames);
  Names := ['name', 'type'] + ASubject.TellNames + Changeable;
  var Given: TArray<Variant> := [ASubject.Name, ASubject.TypeName];
  Given := Given + ASubject.TellValues + Values;
  var Answer: Variant;
  if not Ask(ASubject.Element, ASubject.Handler, Names, Told, Given, Answer, False, ASubject.Where) then
    Exit;
  Values := Copy(Given, Told, Length(Changeable));

  AShown := TruthAt(0) and not IsFalse(Answer);

  var Written := if ReportValueIsNull(Values[1]) then '' else VarToStr(Values[1]);
  var NewFormat := if ReportValueIsNull(Values[3]) then '' else VarToStr(Values[3]);
  var IsNewText := Written <> AText;
  var IsNewValue := not SameVariant(Values[2], AValue);
  var IsNewFormat := NewFormat <> AFormat;
  AFormat := NewFormat;
  if IsNewValue then
  begin
    { reckoned from one the script did not have whole }
    NoteInexact(ASubject.Name, AValue);
    AValue := Values[2];
  end
  else if IsNewText then
    AValue := Null;
  if not IsNewText and (IsNewValue or IsNewFormat and not ReportValueIsNull(AValue)) then
  begin
    Written := FormatReportValue(AValue, AFormat);
    { a value is no tags, as in the text as designed }
    if ASubject.IsHtml and not ASubject.TagsInData then
      Written := ReportHtmlEscape(Written);
  end;
  AText := Written;

  ALook.Color := ColorSet(Trim(ASubject.Handler), 'color', Values[4]);
  ALook.Fill := ColorSet(Trim(ASubject.Handler), 'fill', Values[5]);
  ALook.Bold := TruthAt(6);
  ALook.Italic := TruthAt(7);
  ALook.Underline := TruthAt(8);
  ALook.Strikeout := TruthAt(9);
  if ReportValueIsNull(Values[10]) or not VarIsNumeric(Values[10]) or (VarType(Values[10]) = varBoolean) or
    not (Double(Values[10]) > 0) then
    Refuse(10);
  ALook.FontSize := Double(Values[10]);
  if not VarIsStr(Values[11]) or (VarToStr(Values[11]) = '') then
    Refuse(11);
  ALook.FontName := VarToStr(Values[11]);
  ALook.Face := FPages.Fonts.Face(ALook.FontName, ALook.Bold, ALook.Italic);

  var IsAlign := False;
  for var Align := Low(TReportHorzAlign) to High(TReportHorzAlign) do
    if VarIsStr(Values[12]) and (Aligns[Align] = VarToStr(Values[12])) then
    begin
      AAlign := Align;
      IsAlign := True;
    end;
  if not IsAlign then
    Refuse(12);
end;

function TReportEngine.CallFunction(const AName: string; const AArguments: TArray<Variant>; out AValue: Variant): Boolean;
begin
  AValue := Null;
  { in a form its own script first, then the one of the form or report it is in }
  for var I := High(FForms) downto 0 do
  begin
    { nothing runs in the designer }
    var Script := if not FDesigning then FormScript(FForms[I].Document) else nil;
    if (Script <> nil) and Script.HasFunction(AName) then
    begin
      AValue := CallScript(Script, AName, AArguments);
      Exit(True);
    end;
  end;
  { a template without a script calls a function of a library }
  if (FScript = nil) and not FDesigning and Assigned(ReportScriptFactory) and (ReportScriptFunctions <> nil) then
    FScript := ReportScriptFactory('', TEngineHost.Create(Self), FSeed);
  Result := (FScript <> nil) and FScript.HasFunction(AName);
  if Result then
    AValue := CallScript(FScript, AName, AArguments);
end;

function TReportEngine.Run(AFonts: TReportFonts): TReportPages;
begin
  FPages := TReportPages.Create(AFonts);
  FCuts.Clear;
  FTableRuns.Clear;
  try
    FPages.Title := FDocument.Title;
    FPages.Author := FDocument.Author;
    FPages.Subject := FDocument.Description;
    FPages.Keywords := FDocument.Keywords;
    FStarted := Now;
    FSeed := Cardinal(TThread.GetTickCount64 and $FFFFFFFF);
    FTotalPages := 0;
    FTotalPagesUsed := False;
    FAsksBundle := False;
    FScriptTime := 0;
    RelateByLinks;
    OpenScript;
    Walk;

    { the count is known at the end: once more with it. A text that became longer may move a row, so until it holds }
    var Attempts := 0;
    while FTotalPagesUsed and (FTotalPages <> FPages.Count) and (Attempts < 3) do
    begin
      FTotalPages := FPages.Count;
      FPages.ClearPages;
      OpenScript;
      Walk;
      Inc(Attempts);
    end;

    for var Family in FPages.Fonts.Substituted do
      FPages.Warnings.Add(ReportFontReplaced(FPages.Fonts, Family));
    Result := FPages;
    ForgetLinks;
    SendLog;
  except
    ForgetLinks;
    { what it wrote before it failed is what is asked for }
    SendLog;
    FreeAndNil(FPages);
    raise;
  end;
end;

procedure TReportEngine.SendLog;
begin
  if Assigned(FOnScriptLog) then
    for var Line in FLog do
      FOnScriptLog(FEventSender, Line);
  FLog.Clear;
  FData.Notes.Clear;
end;
{$ENDREGION}

var
  ReportingEngineResStrings: array[0..31] of TResStringItem;

initialization
  ReportingEngineResStrings[0].Res := @SReportNoSuchTable; ReportingEngineResStrings[0].Name := 'SReportNoSuchTable';
  ReportingEngineResStrings[11].Res := @SReportTableNotSet; ReportingEngineResStrings[11].Name := 'SReportTableNotSet';
  ReportingEngineResStrings[1].Res := @SReportNoSuchRange; ReportingEngineResStrings[1].Name := 'SReportNoSuchRange';
  ReportingEngineResStrings[2].Res := @SReportNoRoom; ReportingEngineResStrings[2].Name := 'SReportNoRoom';
  ReportingEngineResStrings[3].Res := @SReportItemError; ReportingEngineResStrings[3].Name := 'SReportItemError';
  ReportingEngineResStrings[4].Res := @SReportFontReplaced; ReportingEngineResStrings[4].Name := 'SReportFontReplaced';
  ReportingEngineResStrings[5].Res := @SReportImageBad; ReportingEngineResStrings[5].Name := 'SReportImageBad';
  ReportingEngineResStrings[6].Res := @SReportNoBarcodes; ReportingEngineResStrings[6].Name := 'SReportNoBarcodes';
  ReportingEngineResStrings[12].Res := @SReportNoStamps; ReportingEngineResStrings[12].Name := 'SReportNoStamps';
  ReportingEngineResStrings[7].Res := @SReportNoCharts; ReportingEngineResStrings[7].Name := 'SReportNoCharts';
  ReportingEngineResStrings[8].Res := @SReportNoScript; ReportingEngineResStrings[8].Name := 'SReportNoScript';
  ReportingEngineResStrings[9].Res := @SReportFormDepth; ReportingEngineResStrings[9].Name := 'SReportFormDepth';
  ReportingEngineResStrings[10].Res := @SReportNoHandler; ReportingEngineResStrings[10].Name := 'SReportNoHandler';
  ReportingEngineResStrings[13].Res := @SReportNoSigningKey; ReportingEngineResStrings[13].Name := 'SReportNoSigningKey';
  ReportingEngineResStrings[14].Res := @SReportSmallCode; ReportingEngineResStrings[14].Name := 'SReportSmallCode';
  ReportingEngineResStrings[15].Res := @SReportScriptFailed; ReportingEngineResStrings[15].Name := 'SReportScriptFailed';
  ReportingEngineResStrings[16].Res := @SReportBadScriptValue; ReportingEngineResStrings[16].Name := 'SReportBadScriptValue';
  ReportingEngineResStrings[17].Res := @SReportAtLine; ReportingEngineResStrings[17].Name := 'SReportAtLine';
  ReportingEngineResStrings[18].Res := @SReportAtBand; ReportingEngineResStrings[18].Name := 'SReportAtBand';
  ReportingEngineResStrings[19].Res := @SReportAtItem; ReportingEngineResStrings[19].Name := 'SReportAtItem';
  ReportingEngineResStrings[20].Res := @SReportAtRow; ReportingEngineResStrings[20].Name := 'SReportAtRow';
  ReportingEngineResStrings[21].Res := @SReportAtPage; ReportingEngineResStrings[21].Name := 'SReportAtPage';
  ReportingEngineResStrings[22].Res := @SReportInexact; ReportingEngineResStrings[22].Name := 'SReportInexact';
  ReportingEngineResStrings[23].Res := @SReportLogCut; ReportingEngineResStrings[23].Name := 'SReportLogCut';
  ReportingEngineResStrings[24].Res := @SReportScriptsOff; ReportingEngineResStrings[24].Name := 'SReportScriptsOff';
  ReportingEngineResStrings[25].Res := @SReportCancelled; ReportingEngineResStrings[25].Name := 'SReportCancelled';
  ReportingEngineResStrings[26].Res := @SReportScriptTooLong; ReportingEngineResStrings[26].Name := 'SReportScriptTooLong';
  ReportingEngineResStrings[27].Res := @SReportTextCut; ReportingEngineResStrings[27].Name := 'SReportTextCut';
  ReportingEngineResStrings[28].Res := @SReportMoreCut; ReportingEngineResStrings[28].Name := 'SReportMoreCut';
  ReportingEngineResStrings[29].Res := @SReportSeveralMasters; ReportingEngineResStrings[29].Name := 'SReportSeveralMasters';
  ReportingEngineResStrings[30].Res := @SReportNoSvg; ReportingEngineResStrings[30].Name := 'SReportNoSvg';
  ReportingEngineResStrings[31].Res := @SReportSvgMissing; ReportingEngineResStrings[31].Name := 'SReportSvgMissing';
  RegisterLangStrings('Reporting.Engine', ReportingEngineResStrings);

finalization
  UnregisterLangStrings(ReportingEngineResStrings);

end.
