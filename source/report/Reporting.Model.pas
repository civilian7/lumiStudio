unit Reporting.Model;

{ A report's template: its paper, styles, parameters, bands and the items on them. The published properties are the one
  source of the file (camelCase JSON, a default not written), of the designer's inspector and of the check: a property
  added here is in all three. Lengths are millimetres, type sizes points, colours #RRGGBB (or #RRGGBBAA). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,
  Reporting.Data;
{$ENDREGION}

const
  ReportFileExtension = '.lumireport';
  ReportFormatVersion = 1;

type
  EReportTemplate = class(Exception);

  TReportIssue = record
    { bands[2].items[0].text }
    Place: string;
    Text: string;
    IsWarning: Boolean;
    function ToString: string;
  end;

  TReportIssues = class(TList<TReportIssue>)
  public
    procedure Report(const APlace, AText: string; AWarning: Boolean = False);
    function HasErrors: Boolean;
    function ToText: string;
  end;

  { haDistribute: the letters of each line over the whole width }
  TReportHorzAlign = (haLeft, haCenter, haRight, haJustify, haDistribute);
  TReportVertAlign = (vaTop, vaMiddle, vaBottom);
  { wrWord keeps a Korean word whole, wrLetter breaks between its syllables as a browser does }
  TReportWrap = (wrWord, wrLetter, wrNone);
  { a text that is longer than its place: its last lines are left out, or its letters made smaller }
  { ofShrink: smaller letters; ofNarrow: as high, but narrower }
  TReportOverflow = (ofCut, ofShrink, ofNarrow);
  TReportLineStyle = (lsSolid, lsDash, lsDot, lsDouble);
  { from the upper left to the lower right corner, from the lower left to the upper right one }
  TReportDiagonal = (dgNone, dgDown, dgUp, dgBoth);
  TReportSide = (rsLeft, rsTop, rsRight, rsBottom);
  TReportSides = set of TReportSide;
  TReportShape = (rshRectangle, rshRoundRect, rshEllipse);
  TReportImageFit = (ifContain, ifStretch, ifCenter);
  { where a report goes: the screen, a printer, a file (PDF, Excel, a picture) }
  TReportOutput = (roPreview, roPrint, roExport);
  TReportOutputs = set of TReportOutput;
  { a person's round or oval seal, an office's square one, a company's with its name around }
  { the signed code of a page: none, a square, or a strip along the page's foot }
  TReportSignatureCode = (scNone, scQrCode, scPdf417);
  { the report's number as a code at the top of each page; the names are the symbologies' }
  TReportSerialCode = (ecNone, ecCode128, ecCode39, ecQrCode, ecDataMatrix);
  TReportSerialPlace = (epLeft, epCenter, epRight);
  { a square one's place; spCustom: SignatureLeft and SignatureTop, from the paper's corner }
  TReportSignaturePlace = (spBottomLeft, spBottomCenter, spBottomRight, spTopLeft, spTopCenter, spTopRight, spCustom);
  TReportStampKind = (skRound, skOval, skSquare, skCompany);
  TReportChartKind = (ckColumn, ckBar, ckLine, ckArea, ckPie, ckDonut);
  TReportTotalKind = (tkSum, tkAvg, tkMin, tkMax, tkCount);
  TReportBandKind = (rbTitle, rbPageHeader, rbPageFooter, rbData, rbDataHeader, rbDataFooter, rbGroupHeader,
    rbGroupFooter, rbSummary, rbBackground);
  { how the rows of a data band with columns fill them: coAcross, beside each other and then the next line; coDown,
    down one column to the end of the page and then the next one }
  TReportColumnOrder = (coAcross, coDown);

  { What a template is made of: streamed by its published properties }
  TReportElement = class(TPersistent)
  private
    FName: string;
  public
    constructor Create; virtual;
    procedure LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues); virtual;
    procedure SaveToJson(AObject: TJsonObject); virtual;
    procedure Assign(ASource: TPersistent); override;
  published
    property Name: string read FName write FName;
  end;

  TReportElementClass = class of TReportElement;

  TReportStyle = class;

  { A font as one thing, for an inspector: a view on the element's own FontName, FontSize ..., which are what a template
    has. Empty and 0: the document's }
  TReportFont = class(TPersistent)
  protected
    function GetName: string; virtual; abstract;
    procedure SetName(const AValue: string); virtual; abstract;
    function GetSize: Double; virtual; abstract;
    procedure SetSize(AValue: Double); virtual; abstract;
  published
    property Name: string read GetName write SetName;
    { points }
    property Size: Double read GetSize write SetSize;
  end;

  TReportStyleFont = class(TReportFont)
  private
    FStyle: TReportStyle;
    function GetFlag(AIndex: Integer): Boolean;
    procedure SetFlag(AIndex: Integer; AValue: Boolean);
  protected
    function GetName: string; override;
    procedure SetName(const AValue: string); override;
    function GetSize: Double; override;
    procedure SetSize(AValue: Double); override;
  public
    constructor Create(AStyle: TReportStyle);
  published
    property Bold: Boolean index 0 read GetFlag write SetFlag stored False;
    property Italic: Boolean index 1 read GetFlag write SetFlag stored False;
    property Underline: Boolean index 2 read GetFlag write SetFlag stored False;
    property Strikeout: Boolean index 3 read GetFlag write SetFlag stored False;
  end;

  { The look of a text: an item's own, or a named style that items share }
  TReportStyle = class(TReportElement)
  private
    FFont: TReportStyleFont;
    function GetFont: TReportStyleFont;
  private
    FFontName: string;
    FFontSize: Double;
    FBold: Boolean;
    FItalic: Boolean;
    FUnderline: Boolean;
    FStrikeout: Boolean;
    FColor: string;
    FFill: string;
    FFrame: TReportSides;
    FFrameColor: string;
    FFrameWidth: Double;
    FFrameStyle: TReportLineStyle;
  public
    constructor Create; override;
    destructor Destroy; override;
  published
    { the six below as one; not in a template }
    property Font: TReportStyleFont read GetFont;
    { empty and 0: the document's }
    property FontName: string read FFontName write FFontName;
    property FontSize: Double read FFontSize write FFontSize;
    property Bold: Boolean read FBold write FBold default False;
    property Italic: Boolean read FItalic write FItalic default False;
    property Underline: Boolean read FUnderline write FUnderline default False;
    property Strikeout: Boolean read FStrikeout write FStrikeout default False;
    { empty: black }
    property Color: string read FColor write FColor;
    { empty: none }
    property Fill: string read FFill write FFill;
    property Frame: TReportSides read FFrame write FFrame default [];
    property FrameColor: string read FFrameColor write FFrameColor;
    { millimetres; 0: no line on any side }
    property FrameWidth: Double read FFrameWidth write FFrameWidth;
    property FrameStyle: TReportLineStyle read FFrameStyle write FFrameStyle default lsSolid;
  end;

  { how a parameter is asked of the reader }
  TReportParamKind = (pkText, pkNumber, pkDate, pkCheck, pkChoice);

  TReportParam = class(TReportElement)
  private
    FCaption: string;
    FValue: string;
    FKind: TReportParamKind;
    FPrompt: Boolean;
    FRequired: Boolean;
    FChoices: TStrings;
    FTable: string;
    FValueField: string;
    FCaptionField: string;
    procedure SetChoices(AValue: TStrings);
  public
    constructor Create; override;
    destructor Destroy; override;
    { what a choice parameter offers: Choices, then the rows of Table (each value once) }
    procedure ChoiceList(AData: TReportData; out AValues, ACaptions: TArray<string>);
  published
    property Caption: string read FCaption write FCaption;
    { the value when the application gives none: a number and an ISO date are those, the rest text }
    property Value: string read FValue write FValue;
    property Kind: TReportParamKind read FKind write FKind default pkText;
    { asked of the reader in a dialog before the report is shown or printed }
    property Prompt: Boolean read FPrompt write FPrompt default False;
    { the dialog does not close while it is empty }
    property Required: Boolean read FRequired write FRequired default False;
    { of a choice: "value" or "value|what the reader sees", a line each }
    property Choices: TStrings read FChoices write SetChoices;
    { of a choice: a table of the data, the column that is the value and the one the reader sees }
    property Table: string read FTable write FTable;
    property ValueField: string read FValueField write FValueField;
    property CaptionField: string read FCaptionField write FCaptionField;
  end;

  { where a query's rows come from }
  TReportConnectionKind = (rcDatabase, rcRest);
  { the names a template has for the drivers; Reporting.Sources gives TDatabase's for each }
  TReportDriver = (rdSqlite, rdPostgresql, rdMysql, rdOracle, rdSqlserver, rdOdbc);
  TReportRestAuth = (rhNone, rhBearer, rhApiKey, rhBasic);

  (* A database or a REST service of the template's data module. Its texts may hold ${parameter}: "${dbPassword}"
    keeps a password out of the file, the application gives it as a parameter *)
  TReportConnection = class(TReportElement)
  private
    FKind: TReportConnectionKind;
    FOnServer: Boolean;
    FLeft: Integer;
    FTop: Integer;
    FDriver: TReportDriver;
    FServer: string;
    FPort: Integer;
    FDatabase: string;
    FUserName: string;
    FPassword: string;
    FOptions: TStrings;
    FBaseUrl: string;
    FAuth: TReportRestAuth;
    FToken: string;
    FApiKeyHeader: string;
    FHeaders: TStrings;
    FTimeout: Integer;
    procedure SetOptions(AValue: TStrings);
    procedure SetHeaders(AValue: TStrings);
  public
    constructor Create; override;
    destructor Destroy; override;
    { OnServer from now on, and what says where the data is and how to get in is gone. False: it was so before }
    function MoveToServer: Boolean;
  published
    property Kind: TReportConnectionKind read FKind write FKind default rcDatabase;
    { the report server has the connection under this one's Name: address, user and password are there alone }
    property OnServer: Boolean read FOnServer write FOnServer default False;
    { where it stands in the designer's data module, pixels at 96 dots an inch; nothing to a report }
    property Left: Integer read FLeft write FLeft default 0;
    property Top: Integer read FTop write FTop default 0;
    { a database's }
    property Driver: TReportDriver read FDriver write FDriver default rdSQLite;
    property Server: string read FServer write FServer;
    { 0: the driver's own }
    property Port: Integer read FPort write FPort default 0;
    { the database's name; SQLite: its file, from the template's folder }
    property Database: string read FDatabase write FDatabase;
    property UserName: string read FUserName write FUserName;
    property Password: string read FPassword write FPassword;
    { "name=value" a line: what the driver takes besides }
    property Options: TStrings read FOptions write SetOptions;
    { a REST service's: the queries' paths follow it }
    property BaseUrl: string read FBaseUrl write FBaseUrl;
    { bearer: Token; apiKey: Token under ApiKeyHeader; basic: UserName and Password }
    property Auth: TReportRestAuth read FAuth write FAuth default rhNone;
    property Token: string read FToken write FToken;
    property ApiKeyHeader: string read FApiKeyHeader write FApiKeyHeader;
    { "Name: value" a line }
    property Headers: TStrings read FHeaders write SetHeaders;
    { seconds to wait for an answer }
    property Timeout: Integer read FTimeout write FTimeout default 30;
  end;

  (* Rows of the data module: a table of the report's data under the query's name. A database's: Sql, its :names
    the parameters of the report. A REST service's: Method, Path and Body with ${parameter} in them, the rows at
    RowsPath of the JSON that comes back *)
  TReportQuery = class(TReportElement)
  private
    FConnection: string;
    FLeft: Integer;
    FTop: Integer;
    FSql: TStrings;
    FMethod: string;
    FPath: string;
    FBody: TStrings;
    FRowsPath: string;
    FMaxRows: Integer;
    FOnBeforeQuery: string;
    FMaster: string;
    FLink: string;
    procedure SetSql(AValue: TStrings);
    procedure SetBody(AValue: TStrings);
  public
    constructor Create; override;
    destructor Destroy; override;
    { the :names of Sql, each once, as written first; those inside quotes and comments are not names }
    function SqlParameters: TArray<string>;
  published
    property Connection: string read FConnection write FConnection;
    { where it stands in the designer's data module }
    property Left: Integer read FLeft write FLeft default 0;
    property Top: Integer read FTop write FTop default 0;
    property Sql: TStrings read FSql write SetSql;
    property Method: string read FMethod write FMethod;
    (* after the connection's BaseUrl: "/orders?from=${from}" *)
    property Path: string read FPath write FPath;
    { what is sent, JSON }
    property Body: TStrings read FBody write SetBody;
    { "data.items": where the array of rows is in the answer; empty: the answer is the array, or the first array
      in it }
    property RowsPath: string read FRowsPath write FRowsPath;
    { 0: all }
    property MaxRows: Integer read FMaxRows write FMaxRows default 0;
    { a function of the script, called before the query runs, with the parameters: what it sets is this query's alone;
      false leaves the query out, and its table is empty }
    property OnBeforeQuery: string read FOnBeforeQuery write FOnBeforeQuery;
    { Master and detail: the query whose rows have these under them. A band, a table, a chart or a total inside a row of
      the master's then has that row's own ones, without a Link of its own }
    property Master: string read FMaster write FMaster;
    { "OrderNo=No": this query's column = the master's; more with commas }
    property Link: string read FLink write FLink;
  end;

  { what a control of the dialog is }
  { dkRadio, dkList: the choices of dkChoice shown at once - as radio buttons in a frame, as a list }
  { dkButton: a button that ends the dialog (Role). A dialog without one gets OK and Cancel under its controls }
  TReportDialogControlKind = (dkLabel, dkEdit, dkDate, dkCheck, dkChoice, dkGroup, dkRadio, dkList, dkButton);
  { what a button of the dialog does: brOk reads the answers and goes on, brCancel gives up }
  TReportDialogButtonRole = (brOk, brCancel);

  { A control of the designed dialog. Pixels at 96 dots an inch, from the dialog's top left. An edit, a date, a
    check and a choice ask a parameter }
  TReportDialogControl = class(TReportElement)
  private
    FKind: TReportDialogControlKind;
    FLeft: Integer;
    FTop: Integer;
    FWidth: Integer;
    FHeight: Integer;
    FCaption: string;
    FParameter: string;
    FRole: TReportDialogButtonRole;
    FOnChange: string;
    FOnClick: string;
  public
    constructor Create; override;
    { asks a parameter }
    function IsInput: Boolean;
  published
    property Kind: TReportDialogControlKind read FKind write FKind default dkLabel;
    property Left: Integer read FLeft write FLeft default 0;
    property Top: Integer read FTop write FTop default 0;
    property Width: Integer read FWidth write FWidth default 120;
    property Height: Integer read FHeight write FHeight default 28;
    { a label's, a check's and a group's text }
    property Caption: string read FCaption write FCaption;
    property Parameter: string read FParameter write FParameter;
    { a button's: without a caption it says what its role does, in the reader's language }
    property Role: TReportDialogButtonRole read FRole write FRole default brOk;
    { Functions of the template's script. They are called with one object that has the dialog's parameters as its
      properties, and "sender", the control's name; what the function writes into a parameter is shown in its control.
      OnChange: the reader changed the control's answer. OnClick: a button was pressed; false, or a text to tell the
      reader, keeps the dialog open }
    property OnChange: string read FOnChange write FOnChange;
    property OnClick: string read FOnClick write FOnClick;
  end;

  { The dialog shown before the report: laid out in the designer. Without controls the parameters that have Prompt
    are asked in rows, one under the other }
  TReportDialog = class(TReportElement)
  private
    FCaption: string;
    FWidth: Integer;
    FHeight: Integer;
    FControls: TObjectList<TReportDialogControl>;
    FOnShow: string;
    FOnAccept: string;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues); override;
    procedure SaveToJson(AObject: TJsonObject); override;
    function AddControl(AKind: TReportDialogControlKind): TReportDialogControl;
    function IsDesigned: Boolean;
    { it has buttons of its own: none are added under it }
    function HasButtons: Boolean;
    { where the strip under its buttons begins: buttons of its own that stand below all else have one, as the buttons
      it is given do. Height: there is none }
    function FooterTop: Integer;
    property Controls: TObjectList<TReportDialogControl> read FControls;
  published
    { script functions, called as a control's are. OnShow: before the dialog is shown. OnAccept: the reader said OK
      and the answers can be read; false, or a text to tell the reader, keeps the dialog open }
    property OnShow: string read FOnShow write FOnShow;
    property OnAccept: string read FOnAccept write FOnAccept;
    property Caption: string read FCaption write FCaption;
    { the room of the controls; the buttons stand under it }
    property Width: Integer read FWidth write FWidth default 400;
    property Height: Integer read FHeight write FHeight default 200;
  end;

  TReportItem = class(TReportStyle)
  private
    FLeft: Double;
    FTop: Double;
    FWidth: Double;
    FHeight: Double;
    FVisibleIf: string;
    FTarget: string;
    FStretch: Boolean;
    FOnBeforePrint: string;
    FShowOn: TReportOutputs;
  public
    constructor Create; override;
    class function TypeName: string; virtual; abstract;
    procedure SaveToJson(AObject: TJsonObject); override;
  published
    property Left: Double read FLeft write FLeft;
    property Top: Double read FTop write FTop;
    property Width: Double read FWidth write FWidth;
    property Height: Double read FHeight write FHeight;
    property VisibleIf: string read FVisibleIf write FVisibleIf;
    { on which it is drawn; its room is kept on the others, so the pages are the same everywhere }
    property ShowOn: TReportOutputs read FShowOn write FShowOn default [roPreview, roPrint, roExport];
    { An event: the name of a function of the report's script, called with the item before it is laid out
      (function amountBeforePrint(item), which may say item.color = '#C00000'). item has name and visible, and a text item's text, value, color, fill, bold, italic, underline, fontSize and
      fontName; what the function sets is printed, and false as its answer hides the item. It is called once for
      a row, and again when what it read of the page has changed: to count is a band's OnAfterPrint }
    property OnBeforePrint: string read FOnBeforePrint write FOnBeforePrint;
    { a text with [expression]: what a press on it says to the application (TReportViewer.OnLinkClick); a web address is
      a link in a PDF too }
    property Target: string read FTarget write FTarget;
    { to the bottom of the band as printed: a table's cells beside one that grew }
    property Stretch: Boolean read FStretch write FStretch default False;
  end;

  TReportItemClass = class of TReportItem;

  TReportTextItem = class(TReportItem)
  private
    FText: string;
    FStyle: string;
    FFormat: string;
    FHorzAlign: TReportHorzAlign;
    FVertAlign: TReportVertAlign;
    FWrap: TReportWrap;
    FPadding: Double;
    FLineSpacing: Double;
    FAngle: Double;
    FOverflow: TReportOverflow;
    FCanGrow: Boolean;
    FCanShrink: Boolean;
    FHideRepeated: Boolean;
    FHideZero: Boolean;
    FSigned: Boolean;
    FSignAs: string;
    FConditions: TStrings;
    procedure SetConditions(AValue: TStrings);
  public
    constructor Create; override;
    destructor Destroy; override;
    class function TypeName: string; override;
  published
    { with [expression] or [expression|format] in it }
    property Text: string read FText write FText;
    property Style: string read FStyle write FStyle;
    property Format: string read FFormat write FFormat;
    property HorzAlign: TReportHorzAlign read FHorzAlign write FHorzAlign default haLeft;
    property VertAlign: TReportVertAlign read FVertAlign write FVertAlign default vaTop;
    property Wrap: TReportWrap read FWrap write FWrap default wrWord;
    property Padding: Double read FPadding write FPadding;
    { times the font's own line }
    property LineSpacing: Double read FLineSpacing write FLineSpacing;
    { degrees, clockwise }
    property Angle: Double read FAngle write FAngle;
    { of one that can not grow; what is left out all the same is a warning }
    property Overflow: TReportOverflow read FOverflow write FOverflow default ofCut;
    property CanGrow: Boolean read FCanGrow write FCanGrow default False;
    property CanShrink: Boolean read FCanShrink write FCanShrink default False;
    { blank when the row before on the page printed the same }
    property HideRepeated: Boolean read FHideRepeated write FHideRepeated default False;
    property HideZero: Boolean read FHideZero write FHideZero default False;
    { its printed text is in the page's signed code (SignatureCode) }
    property Signed: Boolean read FSigned write FSigned default False;
    { the name it has there; one with a name is in it, Signed or not. Empty: the caption left of the cell, else the field, else
      the item's name }
    property SignAs: string read FSignAs write FSignAs;
    { a line each: Amount < 0 => color:#C00000; bold:true }
    property Conditions: TStrings read FConditions write SetConditions;
  end;

  { From the corner Left, Top to the opposite one; Descending False: from the bottom left up }

  { a text with the basic tags of HTML in it: <b>, <i>, <u>, <font>, <span style>, <p>, <br>, <ul>, <a> ... (Reporting.Html) }
  TReportHtmlItem = class(TReportTextItem)
  private
    FTagsInData: Boolean;
  public
    class function TypeName: string; override;
  published
    { a value of the data may have tags too; else it is printed as it is }
    property TagsInData: Boolean read FTagsInData write FTagsInData default False;
  end;

  TReportLineItem = class(TReportItem)
  private
    FDescending: Boolean;
  public
    constructor Create; override;
    class function TypeName: string; override;
  published
    property Descending: Boolean read FDescending write FDescending default True;
  end;

  TReportShapeItem = class(TReportItem)
  private
    FShape: TReportShape;
    FRadius: Double;
  public
    constructor Create; override;
    class function TypeName: string; override;
  published
    property Shape: TReportShape read FShape write FShape default rshRectangle;
    property Radius: Double read FRadius write FRadius;
  end;

  TReportImageItem = class(TReportItem)
  private
    FValue: string;
    FData: string;
    FFileName: string;
    FFit: TReportImageFit;
  public
    class function TypeName: string; override;
  published
    { an expression: a blob field, or base64 text }
    property Value: string read FValue write FValue;
    { the picture itself, base64 }
    property Data: string read FData write FData;
    { beside the template, when it is a file }
    property FileName: string read FFileName write FFileName;
    property Fit: TReportImageFit read FFit write FFit default ifContain;
  end;

  TReportBarcodeItem = class(TReportItem)
  private
    FText: string;
    FSymbology: string;
    FShowText: Boolean;
  public
    constructor Create; override;
    class function TypeName: string; override;
  published
    property Text: string read FText write FText;
    { code128, ean13, qrcode ...: the platform's barcode names, lower case (TBarcodeSymbology without bcs) }
    property Symbology: string read FSymbology write FSymbology;
    property ShowText: Boolean read FShowText write FShowText default True;
  end;

  TReportCheckItem = class(TReportItem)
  private
    FValue: string;
  public
    constructor Create; override;
    class function TypeName: string; override;
  published
    property Value: string read FValue write FValue;
  end;

  { A seal, as pressed on the paper by hand: drawn from its letters, or a scanned one whose paper is taken out.
    Drawn by Vcl.Report.Stamp. Color: the ink's, empty a seal's red }
  TReportStampItem = class(TReportItem)
  private
    FKind: TReportStampKind;
    FText: string;
    FTitle: string;
    FValue: string;
    FData: string;
    FOver: string;
    FTilt: Double;
    FWear: Integer;
  public
    constructor Create; override;
    class function TypeName: string; override;
  published
    property Kind: TReportStampKind read FKind write FKind default skRound;
    { a text with [expression]: the name on it; empty when printed, there is no seal. Hangul a letter or two short of a
      full seal gets the seal's own ending }
    property Text: string read FText write FText;
    { in the middle of a company's }
    property Title: string read FTitle write FTitle;
    { a scanned seal in place of the letters: an expression (a blob field, or base64 text), or the picture itself }
    property Value: string read FValue write FValue;
    property Data: string read FData write FData;
    { the text item of the band it is pressed on: it keeps its place from that text's end, whatever the text is }
    property Over: string read FOver write FOver;
    { clockwise degrees, a little more or less with each name; 0: straight }
    property Tilt: Double read FTilt write FTilt;
    { how uneven the ink is, 0 to 100 }
    property Wear: Integer read FWear write FWear default 45;
  end;

  { The rows of a table as a chart: a place for each category, a series for each value. Rows of one category are totalled.
    Drawn by Vcl.Report.Chart }
  TReportChartItem = class(TReportItem)
  private
    FKind: TReportChartKind;
    FTitle: string;
    FTable: string;
    FLink: string;
    FFilter: string;
    FSort: string;
    FCategory: string;
    FValues: TStrings;
    FSeriesBy: string;
    FTotal: TReportTotalKind;
    FStacked: Boolean;
    FShowValues: Boolean;
    FShowLegend: Boolean;
    FFormat: string;
    FColors: TStrings;
    procedure SetValues(AValue: TStrings);
    procedure SetColors(AValue: TStrings);
  public
    constructor Create; override;
    destructor Destroy; override;
    class function TypeName: string; override;
    { a line of Values: the expression, and what the legend calls it }
    class procedure SplitValue(const ALine: string; out AExpression, ACaption: string); static;
  published
    property Kind: TReportChartKind read FKind write FKind default ckColumn;
    property Title: string read FTitle write FTitle;
    property Table: string read FTable write FTable;
    { as a data band's }
    property Link: string read FLink write FLink;
    property Filter: string read FFilter write FFilter;
    property Sort: string read FSort write FSort;
    { an expression: a place on the axis, a slice of a pie }
    property Category: string read FCategory write FCategory;
    { an expression a line, "amount" or "amount|Sales". A pie draws the first }
    property Values: TStrings read FValues write SetValues;
    { an expression: a series for each of its values, of the first line of Values }
    property SeriesBy: string read FSeriesBy write FSeriesBy;
    property Total: TReportTotalKind read FTotal write FTotal default tkSum;
    { columns, bars and areas on top of one another }
    property Stacked: Boolean read FStacked write FStacked default False;
    { on columns and bars; a pie names its slices always }
    property ShowValues: Boolean read FShowValues write FShowValues default False;
    property ShowLegend: Boolean read FShowLegend write FShowLegend default True;
    { the axis' and the values' }
    property Format: string read FFormat write FFormat;
    { a color a line, in the series' order; those that lack one get the platform's }
    property Colors: TStrings read FColors write SetColors;
  end;

  { A band of another template, drawn here: a company's heading, an approval box that many reports share. Its names are
    read from this report, after those Values gives }
  TReportFormItem = class(TReportItem)
  private
    FSource: string;
    FBand: string;
    FValues: TStrings;
    procedure SetValues(AValue: TStrings);
  public
    constructor Create; override;
    destructor Destroy; override;
    class function TypeName: string; override;
    { a line of Values: the name inside the form, and the expression of this report that gives it }
    class function SplitValue(const ALine: string; out AName, AExpression: string): Boolean; static;
  published
    { the other template's file, from this template's folder }
    property Source: string read FSource write FSource;
    { the band's name in it; empty: its first band }
    property Band: string read FBand write FBand;
    { "name=expression", a line each }
    property Values: TStrings read FValues write SetValues;
  end;

  { Rows by columns with a total in each cell }
  TReportCrossTabItem = class(TReportItem)
  private
    FTable: string;
    FLink: string;
    FRowFields: TStrings;
    FColumnFields: TStrings;
    FValue: string;
    FTotal: TReportTotalKind;
    FFormat: string;
    FFilter: string;
    FRowHeaderWidth: Double;
    FCellWidth: Double;
    FRowHeight: Double;
    FHeaderFill: string;
    FRowTotals: Boolean;
    FColumnTotals: Boolean;
    FTotalCaption: string;
    FSorted: Boolean;
    FOnCellPrint: string;
    procedure SetRowFields(AValue: TStrings);
    procedure SetColumnFields(AValue: TStrings);
  public
    constructor Create; override;
    destructor Destroy; override;
    class function TypeName: string; override;
  published
    property Table: string read FTable write FTable;
    { as a data band's }
    property Link: string read FLink write FLink;
    property Filter: string read FFilter write FFilter;
    { an expression a line }
    property RowFields: TStrings read FRowFields write SetRowFields;
    property ColumnFields: TStrings read FColumnFields write SetColumnFields;
    property Value: string read FValue write FValue;
    property Total: TReportTotalKind read FTotal write FTotal default tkSum;
    property Format: string read FFormat write FFormat;
    property RowHeaderWidth: Double read FRowHeaderWidth write FRowHeaderWidth;
    property CellWidth: Double read FCellWidth write FCellWidth;
    property RowHeight: Double read FRowHeight write FRowHeight;
    property HeaderFill: string read FHeaderFill write FHeaderFill;
    { the column of the rows' totals, the row of the columns' }
    property RowTotals: Boolean read FRowTotals write FRowTotals default True;
    property ColumnTotals: Boolean read FColumnTotals write FColumnTotals default True;
    property TotalCaption: string read FTotalCaption write FTotalCaption;
    { False: in the order the rows bring them }
    property Sorted: Boolean read FSorted write FSorted default True;
    { a function of the script, called for every cell, the headers' and the totals' too }
    property OnCellPrint: string read FOnCellPrint write FOnCellPrint;
  end;

  { in the order they stand in a table }
  TReportRowKind = (rkHeader, rkPageHeader, rkGroupHeader, rkData, rkGroupFooter, rkPageFooter, rkFooter);

  TReportBand = class;

  { A table's cell. It stands in the first free column of its row, as in HTML: what a merged cell covers is left out }
  TReportTableCell = class(TReportStyle)
  private
    FText: string;
    FStyle: string;
    FFormat: string;
    FHorzAlign: TReportHorzAlign;
    FVertAlign: TReportVertAlign;
    FWrap: TReportWrap;
    FPadding: Double;
    FLineSpacing: Double;
    FAngle: Double;
    FHideZero: Boolean;
    FHtml: Boolean;
    FTagsInData: Boolean;
    FMergeSame: Boolean;
    FMergeBy: string;
    FOverflow: TReportOverflow;
    FTarget: string;
    FColumnSpan: Integer;
    FRowSpan: Integer;
    FSigned: Boolean;
    FSignAs: string;
    FConditions: TStrings;
    FOnBeforePrint: string;
    FBorders: TStrings;
    FDiagonal: TReportDiagonal;
    FVertical: Boolean;
    FDigits: Integer;
    FItem: TReportItem;
    FContent: TReportBand;
    procedure SetConditions(AValue: TStrings);
    procedure SetBorders(AValue: TStrings);
    procedure SetItem(AValue: TReportItem);
    function GetContent: TReportBand;
    { the text of AFrom, which is going, after its own }
    procedure TakeText(AFrom: TReportTableCell);
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues); override;
    procedure SaveToJson(AObject: TJsonObject); override;
    procedure Assign(ASource: TPersistent); override;
    { a new one of a class of ReportCellItemClasses, as large as the cell lets it be }
    function AddItem(AClass: TReportItemClass): TReportItem;
    { What is in the cell besides its text, or nil: an image, a barcode, a check box or a seal. It is the cell's. Its
      Width and Height are what it takes of the cell, 0: what there is (a check box and a seal no more than they
      usually are); it stands where HorzAlign and VertAlign put it, Left and Top further. A check box stands before
      the text, a seal is on the end of it }
    property Item: TReportItem read FItem write SetItem;
    { What stands in the cell wherever it was put, as on a band: Left and Top are from the cell's corner. Of the
      classes of ReportCellContentClasses, any number of them, over the text and Item. The row grows for what does
      not fit under the others }
    property Content: TReportBand read GetContent;
    { Item, then those of Content }
    function EveryItem: TArray<TReportItem>;
    function HasItems: Boolean;
    { the item, which the cell has, is no longer in it and is freed }
    procedure RemoveItem(AItem: TReportItem);
    procedure ClearItems;
  published
    { sides unlike the frame, a line each: "top:double 0.4 #000", "left,right:none" (ParseReportBorder). Where two cells
      that touch differ the thicker line is drawn; of two as thick the lower or the right cell's }
    property Borders: TStrings read FBorders write SetBorders;
    { in the frame's look }
    property Diagonal: TReportDiagonal read FDiagonal write FDiagonal default dgNone;
    { the letters under one another, a paragraph a column from the right. Not of an Html cell }
    property Vertical: Boolean read FVertical write FVertical default False;
    { so many places in the cell, a character in each from the right: the amount of a tax invoice. 0: none }
    property Digits: Integer read FDigits write FDigits default 0;
    { a function of the script, called before the cell is printed, as an item's }
    property OnBeforePrint: string read FOnBeforePrint write FOnBeforePrint;
    property Text: string read FText write FText;
    property Style: string read FStyle write FStyle;
    property Format: string read FFormat write FFormat;
    property HorzAlign: TReportHorzAlign read FHorzAlign write FHorzAlign default haLeft;
    property VertAlign: TReportVertAlign read FVertAlign write FVertAlign default vaMiddle;
    property Wrap: TReportWrap read FWrap write FWrap default wrWord;
    property Padding: Double read FPadding write FPadding;
    property LineSpacing: Double read FLineSpacing write FLineSpacing;
    property Angle: Double read FAngle write FAngle;
    property HideZero: Boolean read FHideZero write FHideZero default False;
    { its text has the basic tags of HTML, as an html item's }
    property Html: Boolean read FHtml write FHtml default False;
    { of an Html cell: a value of the data may have tags too; else it is printed as it is }
    property TagsInData: Boolean read FTagsInData write FTagsInData default False;
    { one cell with those of the rows above that say the same, as long as the mergeSame cells left of it do too }
    property MergeSame: Boolean read FMergeSame write FMergeSame default False;
    { an expression that has to stay the same too: two buyers of one name are not one }
    property MergeBy: string read FMergeBy write FMergeBy;
    { as an item's, in a row that can not grow }
    property Overflow: TReportOverflow read FOverflow write FOverflow default ofCut;
    { as an item's }
    property Target: string read FTarget write FTarget;
    property ColumnSpan: Integer read FColumnSpan write FColumnSpan default 1;
    property RowSpan: Integer read FRowSpan write FRowSpan default 1;
    { its printed text is in the page's signed code (SignatureCode) }
    property Signed: Boolean read FSigned write FSigned default False;
    { the name it has there; one with a name is in it, Signed or not. Empty: the caption left of the cell, else the field, else
      the item's name }
    property SignAs: string read FSignAs write FSignAs;
    property Conditions: TStrings read FConditions write SetConditions;
  end;

  { A column. Its look is its cells', under that of their row }
  TReportTableColumn = class(TReportStyle)
  private
    FWidth: Double;
    FVisibleIf: string;
    FStyle: string;
    FFormat: string;
    FRepeatBy: string;
    FRepeatSort: string;
  public
    constructor Create; override;
  published
    property Width: Double read FWidth write FWidth;
    { asked once, before the table: the others share the width of one that is not there }
    property VisibleIf: string read FVisibleIf write FVisibleIf;
    property Style: string read FStyle write FStyle;
    { of its cells without one of their own }
    property Format: string read FFormat write FFormat;
    { An expression: the column comes once for each of its values in the rows, its cells with the rows of that value
      alone. Columns side by side with the same one come together. Those that are too many for the page go under it,
      with the columns before them }
    property RepeatBy: string read FRepeatBy write FRepeatBy;
    { what they are in the order of; empty: the values }
    property RepeatSort: string read FRepeatSort write FRepeatSort;
  end;

  { Its look is its cells', under their own }
  TReportTableRow = class(TReportStyle)
  private
    FKind: TReportRowKind;
    FGroup: Integer;
    FHeight: Double;
    FCanGrow: Boolean;
    FVisibleIf: string;
    FCells: TObjectList<TReportTableCell>;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues); override;
    procedure SaveToJson(AObject: TJsonObject); override;
    procedure Assign(ASource: TPersistent); override;
    function AddCell(const AText: string = ''): TReportTableCell;
    property Cells: TObjectList<TReportTableCell> read FCells;
  published
    { header: again on each page the table goes on to; data: for each row of the table's data; footer: once.
      groupHeader, groupFooter: where a value of Groups changes. pageFooter: under the rows of each page; pageHeader:
      from the second page on, under the header - its totals are of the pages before. The page's do not grow }
    property Kind: TReportRowKind read FKind write FKind default rkData;
    { of a group's row: which of the table's Groups, from 1 }
    property Group: Integer read FGroup write FGroup default 1;
    property Height: Double read FHeight write FHeight;
    property CanGrow: Boolean read FCanGrow write FCanGrow default True;
    property VisibleIf: string read FVisibleIf write FVisibleIf;
  end;

  { where a cell is on the grid, its spans held to what there is }
  TReportCellPlace = record
    Cell: TReportTableCell;
    Row, Column, RowSpan, ColumnSpan: Integer;
  end;

  { Rows and columns with merged cells, over the rows of Table or, without one, as they stand }
  TReportTableItem = class(TReportItem)
  private
    FTable: string;
    FLink: string;
    FFilter: string;
    FSort: string;
    FAlternateFill: string;
    FMinRows: Integer;
    FGroups: TStrings;
    FKeepTogether: Boolean;
    FFillPage: Boolean;
    FRowsPerPage: Integer;
    FRowBy: string;
    FColumns: TObjectList<TReportTableColumn>;
    FRows: TObjectList<TReportTableRow>;
    procedure Rebuild(const APlaces: TArray<TReportCellPlace>);
    procedure SetGroups(AValue: TStrings);
  public
    constructor Create; override;
    destructor Destroy; override;
    class function TypeName: string; override;
    procedure LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues); override;
    procedure SaveToJson(AObject: TJsonObject); override;
    procedure Assign(ASource: TPersistent); override;
    function AddRow(AKind: TReportRowKind; AHeight: Double = 7): TReportTableRow;
    function AddColumn(AWidth: Double = 20): TReportTableColumn;
    { the grid. AExtra: how many cells found no free column }
    function Places(out AExtra: Integer): TArray<TReportCellPlace>; overload;
    function Places: TArray<TReportCellPlace>; overload;
    function PlaceOf(ACell: TReportTableCell; out APlace: TReportCellPlace): Boolean;
    { from the item's corner, millimetres: Columns.Count + 1 and Rows.Count + 1 of them }
    function ColumnEdges: TArray<Double>; overload;
    { without the width of the columns that are False in AShown }
    function ColumnEdges(const AShown: TArray<Boolean>): TArray<Double>; overload;
    function RowEdges: TArray<Double>;
    { the cell at the point, nil }
    function CellAt(ALeft, ATop: Double): TReportTableCell;

    { edits; the grid stays whole }
    { a table of these fields: their names over them; the numbers to the right }
    procedure SetFields(const ATable: string; const AFields: TArray<string>; ANumbers: TArray<Boolean> = nil);
    { The cells of the rectangle that two of them span, as one: their texts under one another, the item one of them has,
      the look of the first that has something. Two items stand where they stood. nil, and nothing changed: not within
      rows of one kind }
    function MergeCells(AOne, AOther: TReportTableCell): TReportTableCell;
    procedure SplitCell(ACell: TReportTableCell);
    { the cell's Item goes to its Content, where it is printed now: to put more beside it }
    procedure FreeItem(ACell: TReportTableCell);
    procedure InsertRow(APosition: Integer);
    procedure DeleteRow(APosition: Integer);
    procedure InsertColumn(APosition: Integer);
    procedure DeleteColumn(APosition: Integer);
    { the border before column APosition moved: what one side gives the other gets }
    procedure MoveColumnEdge(APosition: Integer; ADelta: Double);
    { the border under row APosition: the table grows }
    procedure MoveRowEdge(APosition: Integer; ADelta: Double);

    { "columns" in the file: a number is the width alone. They share the item's Width, the rows' heights its Height }
    property Columns: TObjectList<TReportTableColumn> read FColumns;
    property Rows: TObjectList<TReportTableRow> read FRows;
  published
    property Table: string read FTable write FTable;
    { as a data band's }
    property Link: string read FLink write FLink;
    property Filter: string read FFilter write FFilter;
    property Sort: string read FSort write FSort;
    { every other data row's }
    property AlternateFill: string read FAlternateFill write FAlternateFill;
    { empty rows up to this many }
    property MinRows: Integer read FMinRows write FMinRows default 0;
    { expressions, the widest first: where one changes its groupFooter and groupHeader rows are printed. The rows are
      to be sorted by them }
    property Groups: TStrings read FGroups write SetGroups;
    { an expression: the rows of the data that have the same one are one row of the table, and SUM in it is theirs }
    property RowBy: string read FRowBy write FRowBy;
    { a page ends between groups of the first of them, unless one is longer than a page }
    property KeepTogether: Boolean read FKeepTogether write FKeepTogether default False;
    { empty rows on the last page, so that the table ends where the page does, or has RowsPerPage of them }
    property FillPage: Boolean read FFillPage write FFillPage default False;
    { 0: as many as there is room for }
    property RowsPerPage: Integer read FRowsPerPage write FRowsPerPage default 0;
  end;

  TReportBand = class(TReportElement)
  private
    FKind: TReportBandKind;
    FHeight: Double;
    FTable: string;
    FLink: string;
    FFilter: string;
    FSort: string;
    FExpression: string;
    FGroup: string;
    FOutline: string;
    FVisibleIf: string;
    FOnBeforePrint: string;
    FOnAfterPrint: string;
    FFill: string;
    FAlternateFill: string;
    FNewPage: Boolean;
    FKeepTogether: Boolean;
    FRepeatOnPage: Boolean;
    FCanShrink: Boolean;
    FCanSplit: Boolean;
    FFillPage: Boolean;
    FMinRows: Integer;
    FPrintIfEmpty: Boolean;
    FColumnCount: Integer;
    FColumnGap: Double;
    FColumnOrder: TReportColumnOrder;
    FItems: TObjectList<TReportItem>;
    FBands: TObjectList<TReportBand>;
    FParent: TReportBand;
    function IsRepeatStored: Boolean;
    procedure SetKind(AValue: TReportBandKind);
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues); override;
    procedure SaveToJson(AObject: TJsonObject); override;
    procedure Assign(ASource: TPersistent); override;
    function AddBand(AKind: TReportBandKind): TReportBand;
    function AddItem(AClass: TReportItemClass): TReportItem;
    { those in the cells of its tables too }
    function EveryItem: TArray<TReportItem>;
    { the first band of the kind right inside; nil }
    function ChildOf(AKind: TReportBandKind): TReportBand;
    property Kind: TReportBandKind read FKind write SetKind;
    property Items: TObjectList<TReportItem> read FItems;
    { inside a data band: its headers, footers, groups and the data bands of the rows below each row }
    property Bands: TObjectList<TReportBand> read FBands;
    property Parent: TReportBand read FParent;
  published
    property Height: Double read FHeight write FHeight;
    { a data band's rows }
    property Table: string read FTable write FTable;
    { "OrderNo=No": this table's column = one of the row above; more with commas. Nested JSON needs none }
    property Link: string read FLink write FLink;
    property Filter: string read FFilter write FFilter;
    { "Dept, Amount desc" }
    property Sort: string read FSort write FSort;
    { a group header's: a new group where its value changes }
    property Expression: string read FExpression write FExpression;
    { a group footer's: the name of its header; empty: the nearest without a footer }
    property Group: string read FGroup write FGroup;
    { a text as an item's: its line in the outline. Empty: a group header has its value, other bands none }
    property Outline: string read FOutline write FOutline;
    property VisibleIf: string read FVisibleIf write FVisibleIf;
    { An event: a function of the report's script, called with the band (name, kind, visible) before it is printed;
      false as its answer, or visible set to false, leaves the band out }
    property OnBeforePrint: string read FOnBeforePrint write FOnBeforePrint;
    { called once for each time the band is on paper, with name, kind, page and repeated (a header that comes again on
      the next page): the place to count and to add up }
    property OnAfterPrint: string read FOnAfterPrint write FOnAfterPrint;
    property Fill: string read FFill write FFill;
    { every other row's }
    property AlternateFill: string read FAlternateFill write FAlternateFill;
    property NewPage: Boolean read FNewPage write FNewPage default False;
    { a group header's: the whole group on one page, if a page can hold it }
    property KeepTogether: Boolean read FKeepTogether write FKeepTogether default False;
    { again at the top of each page the rows go on to }
    property RepeatOnPage: Boolean read FRepeatOnPage write FRepeatOnPage stored IsRepeatStored;
    property CanShrink: Boolean read FCanShrink write FCanShrink default False;
    { over two pages even when the next one could hold it whole }
    property CanSplit: Boolean read FCanSplit write FCanSplit default False;
    { empty rows to the bottom of the last page: a form's ruled lines }
    property FillPage: Boolean read FFillPage write FFillPage default False;
    { empty rows up to this many }
    property MinRows: Integer read FMinRows write FMinRows default 0;
    property PrintIfEmpty: Boolean read FPrintIfEmpty write FPrintIfEmpty default False;
    { a data band's columns on the page, such as labels: this many }
    property ColumnCount: Integer read FColumnCount write FColumnCount default 1;
    property ColumnGap: Double read FColumnGap write FColumnGap;
    { coDown: a top-level data band's only. Its headers, groups, footers and rows below go in the columns too, each
      column as wide as a row; the last page is not balanced, and the summary is under the longest column }
    property ColumnOrder: TReportColumnOrder read FColumnOrder write FColumnOrder default coAcross;
  end;

  { a form's text by its name, for templates that are not files; False: read from the folder }
  TReportFormLoad = reference to function(const ASource: string; out AText: string): Boolean;

  { A template's script as Validate looks at it. What loads it is the application's, as what runs it is
    (Reporting.Script) }
  TReportScriptProbe = class
  public
    function HasFunction(const AName: string): Boolean; virtual; abstract;
  end;
  { nil: it does not load, and why; ALine from 1, 0: not known }
  TReportScriptProbeFactory = function(const ASource: string; out AMessage: string; out ALine: Integer):
    TReportScriptProbe;

  TReportDocument = class;

  TReportDocumentFont = class(TReportFont)
  private
    FDocument: TReportDocument;
  protected
    function GetName: string; override;
    procedure SetName(const AValue: string); override;
    function GetSize: Double; override;
    procedure SetSize(AValue: Double); override;
  public
    constructor Create(ADocument: TReportDocument);
  end;

  TReportDocument = class(TReportElement)
  private
    FTitle: string;
    FAuthor: string;
    FCompany: string;
    FDescription: string;
    FKeywords: string;
    FCreated: string;
    FModified: string;
    FGenerator: string;
    FRevision: Integer;
    FPaper: string;
    FPaperWidth: Double;
    FPaperHeight: Double;
    FLandscape: Boolean;
    FMarginLeft: Double;
    FMarginTop: Double;
    FMarginRight: Double;
    FMarginBottom: Double;
    FFontName: string;
    FFontSize: Double;
    FFont: TReportDocumentFont;
    FWatermark: string;
    FSignatureCode: TReportSignatureCode;
    FSignaturePlace: TReportSignaturePlace;
    FSignatureSize: Double;
    FSignatureLeft: Double;
    FSignatureTop: Double;
    FSignatureAddress: string;
    FSignatureOn: TReportOutputs;
    FSerialCode: TReportSerialCode;
    FSerialNumber: string;
    FSerialPlace: TReportSerialPlace;
    FSerialSize: Double;
    FSerialText: Boolean;
    FStyles: TObjectList<TReportStyle>;
    FParameters: TObjectList<TReportParam>;
    FConnections: TObjectList<TReportConnection>;
    FQueries: TObjectList<TReportQuery>;
    FDialogs: TObjectList<TReportDialog>;
    FBands: TObjectList<TReportBand>;
    FSampleData: TJsonObject;
    FBaseFolder: string;
    { while Validate looks: the script, loaded; nil: none, or it does not load here }
    FProbe: TReportScriptProbe;
    FScript: TStrings;
    FOnStart: string;
    FOnStartPage: string;
    FForms: TObjectDictionary<string, TReportDocument>;
    FOnLoadForm: TReportFormLoad;
    FReadsFiles: Boolean;
    procedure SetScript(AValue: TStrings);
    function GetDialog: TReportDialog;
    procedure CheckScript(AData: TReportData; AIssues: TReportIssues);
    { a function an event names }
    procedure CheckHandler(const AHandler, APlace: string; AIssues: TReportIssues);
    procedure CheckBands(ABands: TObjectList<TReportBand>; const APlace: string; AData: TReportData;
      AIssues: TReportIssues);
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Clear;
    procedure LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues); override;
    procedure SaveToJson(AObject: TJsonObject); override;
    { a template with errors raises EReportTemplate and names them, unless AIssues takes them }
    procedure LoadFromText(const AText: string; AIssues: TReportIssues = nil);
    procedure LoadFromFile(const AFileName: string; AIssues: TReportIssues = nil);
    { the JSON form: what the designer keeps as a step and a form's Template holds }
    function ToText: string;
    { the XML document: the form of a template's file (Reporting.Xml) }
    function ToXml: string;
    { as an XML document; as JSON when the file's name ends in .json }
    procedure SaveToFile(const AFileName: string);
    { before a save: Modified is now, Created too when it is empty, the revision one more, the generator as given }
    procedure Stamp(const AGenerator: string);
    { names, expressions, styles, places on the paper. With data, the fields too }
    procedure Validate(AIssues: TReportIssues; AData: TReportData = nil);
    { the paper as it lies, millimetres }
    procedure GetPageSize(out AWidth, AHeight: Double);
    function ContentWidth: Double;
    { every item and cell with SignAs, in the template's order: its name and its text }
    procedure VisitSigned(const AVisit: TProc<string, string>);
    function FindStyle(const AStyleName: string): TReportStyle;
    function AddBand(AKind: TReportBandKind): TReportBand;
    { a name no element has yet: text1, text2 ... }
    function UniqueName(const APrefix: string): string;
    procedure VisitBands(const AVisit: TProc<TReportBand>);
    { the template a form item names, read once and kept; nil: AError says why }
    function FormOf(const ASource: string; out AError: string): TReportDocument;
    { the band a form item draws, and the template it is in }
    function FormBand(AItem: TReportFormItem; out AForm: TReportDocument; out AError: string): TReportBand;
    property OnLoadForm: TReportFormLoad read FOnLoadForm write FOnLoadForm;
    { False: the pictures and forms the template names are not read from the disk (a form still comes from OnLoadForm);
      for a program that makes the templates of others, a server. Its forms are the same }
    property ReadsFiles: Boolean read FReadsFiles write FReadsFiles;
    { a file the template names, from BaseFolder }
    function ReadFile(const AFileName: string): TBytes;
    property Styles: TObjectList<TReportStyle> read FStyles;
    property Parameters: TObjectList<TReportParam> read FParameters;
    function FindParameter(const AParameter: string): TReportParam;
    { the data module: "connections" and "queries" in the file }
    property Connections: TObjectList<TReportConnection> read FConnections;
    property Queries: TObjectList<TReportQuery> read FQueries;
    function FindConnection(const AConnection: string): TReportConnection;
    (* Every connection becomes the report server's of the same name, without address, user, password, token and
      headers; a parameter that is a password in one of them ("${dbPassword}") loses its value and is not asked for.
      False: there was nothing to change *)
    function MoveConnectionsToServer: Boolean;
    function FindQuery(const AQuery: string): TReportQuery;
    { the tables of the queries that have a Master put under it, where both are there. ADesigning: one whose columns do not
      fit is left on its own; else it raises }
    procedure RelateTables(AData: TReportData; ADesigning: Boolean = False);
    { the rows of ATable that a row of AMaster has under it are known without a link: nested, or of a query with that
      Master. AData may be nil }
    function IsDetailOf(const ATable, AMaster: string; AData: TReportData): Boolean;
    { "dialog" in the file }
    { the first dialog; there is always one, with or without controls }
    property Dialog: TReportDialog read GetDialog;
    { the dialogs shown before the report, one after another in this order; those without controls are not shown }
    property Dialogs: TObjectList<TReportDialog> read FDialogs;
    function AddDialog: TReportDialog;
    { those with controls }
    function DesignedDialogs: TArray<TReportDialog>;
    { the parameters the reader is asked: the designed dialog's, or without one those that have Prompt }
    function AskedParameters: TArray<TReportParam>;
    property Bands: TObjectList<TReportBand> read FBands;
    { "sampleData" in the file: what the designer and a check show without the application's; nil: none }
    property SampleData: TJsonObject read FSampleData;
    procedure SetSampleData(const AText: string);
    { where an image's file name starts }
    property BaseFolder: string read FBaseFolder write FBaseFolder;
  published
    { The meta information: "meta" in the XML document. Created and Modified are moments as ISO 8601 has them
      (2026-12-25T09:30:00+09:00); Generator the program that wrote the file; Revision how many times it was saved }
    property Title: string read FTitle write FTitle;
    property Author: string read FAuthor write FAuthor;
    property Company: string read FCompany write FCompany;
    property Description: string read FDescription write FDescription;
    property Keywords: string read FKeywords write FKeywords;
    property Created: string read FCreated write FCreated;
    property Modified: string read FModified write FModified;
    property Generator: string read FGenerator write FGenerator;
    property Revision: Integer read FRevision write FRevision default 0;
    { A3 A4 A5 B4 B5 Letter Legal, or custom with the two below }
    property Paper: string read FPaper write FPaper;
    property PaperWidth: Double read FPaperWidth write FPaperWidth;
    property PaperHeight: Double read FPaperHeight write FPaperHeight;
    property Landscape: Boolean read FLandscape write FLandscape default False;
    property MarginLeft: Double read FMarginLeft write FMarginLeft;
    property MarginTop: Double read FMarginTop write FMarginTop;
    property MarginRight: Double read FMarginRight write FMarginRight;
    property MarginBottom: Double read FMarginBottom write FMarginBottom;
    { the two below as one; not in a template }
    property Font: TReportDocumentFont read FFont;
    property FontName: string read FFontName write FFontName;
    property FontSize: Double read FFontSize write FFontSize;
    property Watermark: string read FWatermark write FWatermark;
    { The signed code of each page: what the items and cells with SignAs printed on it. The application gives the key
      (SigningKey). A page without such an item has none }
    property SignatureCode: TReportSignatureCode read FSignatureCode write FSignatureCode default scNone;
    { of the QR code; a PDF417 is always the last thing on the page, as wide as the margins leave }
    property SignaturePlace: TReportSignaturePlace read FSignaturePlace write FSignaturePlace default spBottomLeft;
    { millimetres: the side of a QR code, the height of a PDF417; 0: 30 and 14 }
    property SignatureSize: Double read FSignatureSize write FSignatureSize;
    property SignatureLeft: Double read FSignatureLeft write FSignatureLeft;
    property SignatureTop: Double read FSignatureTop write FSignatureTop;
    { the web address of the page that checks (Reporting.SignaturePage), before the signed values; may be empty }
    property SignatureAddress: string read FSignatureAddress write FSignatureAddress;
    { where the code is seen: on paper alone unless it says more. Its room is left everywhere, the pages are the same }
    property SignatureOn: TReportOutputs read FSignatureOn write FSignatureOn default [roPrint];
    { The report's number as a code above all that is on a page. SerialNumber is a text, with [expression] in it }
    property SerialCode: TReportSerialCode read FSerialCode write FSerialCode default ecNone;
    property SerialNumber: string read FSerialNumber write FSerialNumber;
    property SerialPlace: TReportSerialPlace read FSerialPlace write FSerialPlace default epRight;
    { millimetres: the height of the bars, the side of a square code; 0: 8 and 15 }
    property SerialSize: Double read FSerialSize write FSerialSize;
    { the number in letters under the code }
    property SerialText: Boolean read FSerialText write FSerialText default True;
    { JavaScript, a line each: its functions answer the expressions' calls, onBand(name, kind) a band before it is
      printed. Run where the application has Reporting.Script; elsewhere the report does not print }
    property Script: TStrings read FScript write SetScript;
    { Events: functions of the script. OnStart() before the first band, again each time the report is walked (to count
      its pages); OnStartPage(page) as a page begins }
    property OnStart: string read FOnStart write FOnStart;
    property OnStartPage: string read FOnStartPage write FOnStartPage;
  end;

  { the page as printed: $AARRGGBB }
  TReportColor = Cardinal;

const
  ReportItemClasses: array[0..11] of TReportItemClass = (TReportTextItem, TReportLineItem, TReportShapeItem,
    TReportImageItem, TReportBarcodeItem, TReportCheckItem, TReportCrossTabItem, TReportTableItem,
    TReportChartItem, TReportFormItem, TReportStampItem, TReportHtmlItem);
  { what a table's cell may have in it }
  ReportCellItemClasses: array[0..3] of TReportItemClass = (TReportImageItem, TReportBarcodeItem, TReportCheckItem,
    TReportStampItem);
  ReportCellContentClasses: array[0..8] of TReportItemClass = (TReportImageItem, TReportBarcodeItem, TReportCheckItem,
    TReportStampItem, TReportTextItem, TReportHtmlItem, TReportLineItem, TReportShapeItem, TReportChartItem);
  ReportPaperNames: array[0..6] of string = ('A3', 'A4', 'A5', 'B4', 'B5', 'Letter', 'Legal');
  { names every expression knows }
  ReportSystemNames: array[0..10] of string = ('Page', 'TotalPages', 'Row', 'GroupRow', 'RowCount', 'Now', 'Today',
    'ReportTitle', 'BundlePage', 'BundlePages', 'BundleTitle');

type
  { Fills AData with the rows of the template's queries. AParameters: the answers by the lower-case name; a
    parameter without one has its Value. AOnly: these queries alone, nil all }
  TReportSourceLoad = procedure(ADocument: TReportDocument; AData: TReportData;
    AParameters: TDictionary<string, Variant>; const AOnly: TArray<string>);

var
  { nil: Reporting.Sources is not in the program, and a template with queries does not run there }
  ReportSourceLoad: TReportSourceLoad;

{ The XSD of a template's XML document, made from the classes: every element, its attributes with their types and
  the values an enumeration takes. What a template's file is checked against }
function ReportXmlSchema: string;

{ the template's queries into AData; nothing for a template without them }
procedure LoadReportSources(ADocument: TReportDocument; AData: TReportData; AParameters: TDictionary<string, Variant>;
  const AOnly: TArray<string> = nil);

{ what the text of an item or a cell is called in the signed code; empty: it is not in it }
function ReportSignedName(AItem: TReportTextItem): string; overload;
function ReportSignedName(ACell: TReportTableCell; ARow: TReportTableRow): string; overload;

{ a template as a report server keeps it (MoveConnectionsToServer): the text itself when nothing in it has to go }
function ReportTemplateForServer(const AText: string): string;

function BandKindName(AKind: TReportBandKind): string;
{ False: not a colour. An empty text gives ADefault }
function TryReportColor(const AText: string; ADefault: TReportColor; out AColor: TReportColor): Boolean;
function ReportColorOf(const AText: string; ADefault: TReportColor): TReportColor;
{ A line of a cell's Borders, "top:double 0.4 #000": sides (left, top, right, bottom, all; several with commas), then a
  style, a width and a colour, or none. What it does not say stays as it was; none is a width of 0. False: it can not be read }
function ParseReportBorder(const ALine: string; out ASides: TReportSides; var AStyle: TReportLineStyle;
  var AWidth: Double; var AColor: TReportColor): Boolean;
{ "Amount < 0 => color:#C00000; bold:true" applied over a style; the condition's part alone }
function SplitReportCondition(const ALine: string; out ACondition: string; AStyle: TReportStyle): Boolean;
{ the text of a parameter's default as a value }
function ReportParameterValue(const AText: string): Variant;

var
  ReportScriptProbeFactory: TReportScriptProbeFactory;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.TypInfo,
  System.Variants,
  System.Math,
  System.StrUtils,
  System.IOUtils,
  System.DateUtils,
  Reporting.Xml,
  Reporting.Html,
  Reporting.Expressions;
{$ENDREGION}

resourcestring
  SReportUnknownProperty = '모르는 속성입니다';
  SReportUnknownHandler = '스크립트에 %s 함수가 없습니다';
  SReportScriptNotChecked = '이 프로그램에는 스크립트 엔진이 없어 스크립트를 검사하지 않았습니다';
  SReportNoName = '이름이 없습니다';
  SReportNoBaseUrl = '주소(baseUrl)가 없습니다';
  SReportNoDatabase = '데이터베이스 이름이 없습니다';
  SReportUnknownConnection = '모르는 연결입니다: %s';
  SReportNoSql = 'SQL 이 없습니다';
  SReportUnknownParameter = '모르는 매개변수입니다: %s';
  SReportNoParameter = '묻는 매개변수가 없습니다';
  SReportNoSources = '이 프로그램에는 리포트의 데이터 모듈을 실행하는 패키지(reportdata)가 없습니다';
  SReportBadValue = '값이 맞지 않습니다: %s';
  SReportUnknownType = '모르는 종류입니다: %s';
  SReportNotTemplate = '리포트 템플릿이 아닙니다 ("report": 1 이 없습니다)';
  SReportNewer = '더 새로운 버전의 템플릿입니다: %d';
  SReportUnknownPaper = '모르는 용지입니다: %s';
  SReportUnknownStyle = '모르는 스타일입니다: %s';
  SReportUnknownTable = '데이터에 없는 표입니다: %s';
  SReportUnknownField = '데이터에 없는 이름입니다: %s';
  SReportNoTable = 'data 밴드에 table 이 없습니다';
  SReportNoExpression = 'groupHeader 밴드에 expression 이 없습니다';
  SReportNoGroup = '짝이 되는 groupHeader 가 없습니다';
  SReportColumnsDown = 'columnOrder 의 down 은 맨 위 data 밴드에만 쓸 수 있습니다';
  SReportBandPlace = '%s 밴드는 이 자리에 둘 수 없습니다';
  SReportDuplicate = '이름이 겹칩니다: %s';
  SReportUnknownTag = '모르는 태그입니다: <%s>';
  SReportNoOver = '같은 밴드에 없는 글 항목입니다: %s';
  SReportOutside = '용지의 인쇄 영역을 벗어납니다';
  SReportBadColor = '색이 아닙니다: %s';
  SReportBadCondition = '"조건 => 속성:값" 모양이 아닙니다: %s';
  SReportBadLink = '"열=위 행의 열" 모양이 아닙니다: %s';
  SReportNoLink = '%s 의 행이 %s 의 행마다 모두 나옵니다. link 나 쿼리의 master 를 적으십시오';
  SReportUnknownMaster = '모르는 쿼리입니다: %s';
  SReportMasterCircle = 'master 가 돌아서 자기 자신으로 옵니다: %s';
  SReportMasterNoLink = 'master 가 있으면 link 도 있어야 합니다';
  SReportLinkColumn = '데이터에 없는 열입니다: %s';
  SReportMargins = '여백이 용지보다 큽니다';
  SReportTableEmpty = '표에 columns 와 rows 가 있어야 합니다';
  SReportTableCells = '열보다 셀이 많습니다';
  SReportCellItem = '셀에 넣을 수 없는 항목입니다: %s';
  SReportRowsWanted = '표에 되풀이할 데이터(table)가 있어야 합니다';
  SReportRowByWanted = '값마다 생기는 열(repeatBy)이 있는 표에는 한 행으로 묶을 식(rowBy)이 있어야 합니다';
  SReportRepeatApart = 'repeatBy 가 있는 열은 이웃해 있고 식이 같아야 합니다';
  SReportTableRows = '행은 header, pageHeader, groupHeader, data, groupFooter, pageFooter, footer 차례로 둡니다';
  SReportTableGroup = '표의 groups 에 %d 번째 그룹이 없습니다';
  SReportBadBorder = '"변:모양 굵기 색"이 아닙니다: %s';
  SReportFormNoSource = 'form 에 source 가 없습니다';
  SReportFormNotRead = '템플릿을 읽지 못했습니다: %s (%s)';
  SReportNoFiles = '이 프로그램은 템플릿이 가리키는 파일을 읽지 않습니다';
  SReportFormNoBand = '템플릿 %s 에 없는 밴드입니다: %s';
  SReportNothingSigned = '서명 코드에 넣을 항목이 없습니다. 항목의 Signed를 켜십시오';
  SReportNoSerialNumber = 'SerialCode를 켰지만 SerialNumber가 비어 있습니다';
  SReportNoSignatureCode = 'Signed를 켠 항목이 있지만 리포트의 SignatureCode가 없음이라 서명 코드를 찍지 않습니다';
  SReportFormBadValue = '"이름=식" 모양이 아닙니다: %s';
  SReportParamNoChoices = 'choice 매개변수에 choices 나 table 과 valueField 가 있어야 합니다';

{$REGION 'helpers'}
function CamelCase(const AText: string): string;
begin
  Result := AText;
  if Result <> '' then
    Result := LowerCase(Result[1]) + Copy(Result, 2, MaxInt);
end;

{ haRight -> right, rbPageHeader -> pageHeader: without the lower-case prefix }
function EnumToText(const AEnumName: string): string;
begin
  var Start := 1;
  while (Start <= Length(AEnumName)) and CharInSet(AEnumName[Start], ['a'..'z']) do
    Inc(Start);
  Result := CamelCase(Copy(AEnumName, Start, MaxInt));
end;

function TextToEnum(AType: PTypeInfo; const AText: string): Integer;
begin
  var Data := GetTypeData(AType);
  for var I := Data.MinValue to Data.MaxValue do
    if SameText(EnumToText(GetEnumName(AType, I)), AText) then
      Exit(I);
  Result := -1;
end;

function ReportTemplateForServer(const AText: string): string;
begin
  var Document := autofree TReportDocument.Create;
  Document.ReadsFiles := False;
  Document.LoadFromText(AText);
  Result := if Document.MoveConnectionsToServer then Document.ToXml else AText;
end;

function BandKindName(AKind: TReportBandKind): string;
begin
  Result := EnumToText(GetEnumName(TypeInfo(TReportBandKind), Ord(AKind)));
end;

function TryReportColor(const AText: string; ADefault: TReportColor; out AColor: TReportColor): Boolean;
begin
  AColor := ADefault;
  var Text := Trim(AText);
  if Text = '' then
    Exit(True);
  if Text[1] <> '#' then
    Exit(False);

  Delete(Text, 1, 1);
  if Length(Text) = 3 then
    Text := Text[1] + Text[1] + Text[2] + Text[2] + Text[3] + Text[3];
  if Length(Text) = 6 then
    Text := Text + 'FF';

  var Number: Int64;
  Result := (Length(Text) = 8) and TryStrToInt64('$' + Text, Number);
  if Result then
    { RRGGBBAA -> AARRGGBB }
    AColor := Cardinal(Number shr 8) or (Cardinal(Number and $FF) shl 24);
end;

function ReportColorOf(const AText: string; ADefault: TReportColor): TReportColor;
begin
  if not TryReportColor(AText, ADefault, Result) then
    Result := ADefault;
end;

function ParseReportBorder(const ALine: string; out ASides: TReportSides; var AStyle: TReportLineStyle;
  var AWidth: Double; var AColor: TReportColor): Boolean;
begin
  ASides := [];
  var Colon := Pos(':', ALine);
  if Colon = 0 then
    Exit(False);
  for var Name in Copy(ALine, 1, Colon - 1).Split([',']) do
    if SameText(Trim(Name), 'all') then
      ASides := [rsLeft .. rsBottom]
    else
    begin
      var Side := TextToEnum(TypeInfo(TReportSide), Trim(Name));
      if Side < 0 then
        Exit(False);
      Include(ASides, TReportSide(Side));
    end;

  var IsSaid := False;
  for var Word in Copy(ALine, Colon + 1, MaxInt).Split([' ']) do
  begin
    if Word = '' then
      Continue;
    IsSaid := True;
    if SameText(Word, 'none') then
    begin
      AWidth := 0;
      Continue;
    end;
    if Word[1] = '#' then
    begin
      if not TryReportColor(Word, AColor, AColor) then
        Exit(False);
      Continue;
    end;
    var Style := TextToEnum(TypeInfo(TReportLineStyle), Word);
    if Style >= 0 then
    begin
      AStyle := TReportLineStyle(Style);
      Continue;
    end;
    var Width: Double;
    if not TryStrToFloat(Word, Width, TFormatSettings.Invariant) or not (Width >= 0) then
      Exit(False);
    AWidth := Width;
  end;
  Result := IsSaid and (ASides <> []);
end;

function ReportParameterValue(const AText: string): Variant;
begin
  if AText = '' then
    Exit(Null);

  var Number: Double;
  { 010-1234 and 007 are texts }
  if TryStrToFloat(AText, Number, TFormatSettings.Invariant) and
    ((AText[1] <> '0') or (Length(AText) = 1) or (AText[2] = '.')) then
    Exit(if Frac(Number) = 0 then Variant(Trunc(Number)) else Variant(Number));

  var YearPart, MonthPart, DayPart: Integer;
  var Day: TDateTime;
  if (Length(AText) = 10) and (AText[5] = '-') and (AText[8] = '-') and TryStrToInt(Copy(AText, 1, 4), YearPart) and
    TryStrToInt(Copy(AText, 6, 2), MonthPart) and TryStrToInt(Copy(AText, 9, 2), DayPart) and
    TryEncodeDate(YearPart, MonthPart, DayPart, Day) then
    Exit(VarFromDateTime(Day));

  Result := AText;
end;

{ One published property from a JSON value; False: the value does not fit it }
function SetFromJson(AElement: TPersistent; AProperty: PPropInfo; AItem: PJsonDataValue): Boolean;
begin
  Result := True;
  case AProperty.PropType^.Kind of
    { a number and a truth may come as their text: an XML attribute is one }
    tkFloat:
      begin
        var Number: Double;
        if AItem.Typ in [jdtInt, jdtLong, jdtULong, jdtFloat] then
          Number := AItem.FloatValue
        else if (AItem.Typ <> jdtString) or not TryStrToFloat(Trim(AItem.Value), Number, TFormatSettings.Invariant) then
          Exit(False);
        SetFloatProp(AElement, AProperty, Number);
      end;

    tkInteger:
      begin
        var Whole: Integer;
        if AItem.Typ = jdtInt then
          Whole := AItem.IntValue
        else if (AItem.Typ <> jdtString) or not TryStrToInt(Trim(AItem.Value), Whole) then
          Exit(False);
        SetOrdProp(AElement, AProperty, Whole);
      end;

    tkBool:
      begin
        var Truth: Boolean;
        if AItem.Typ = jdtBool then
          Truth := AItem.BoolValue
        else if (AItem.Typ = jdtString) and (SameText(AItem.Value, 'true') or SameText(AItem.Value, 'false')) then
          Truth := SameText(AItem.Value, 'true')
        else
          Exit(False);
        SetOrdProp(AElement, AProperty, Ord(Truth));
      end;

    tkEnumeration:
      begin
        var Ordinal := if AItem.Typ = jdtString then TextToEnum(AProperty.PropType, AItem.Value) else -1;
        if Ordinal < 0 then
          Exit(False);
        SetOrdProp(AElement, AProperty, Ordinal);
      end;

    tkSet:
      begin
        var Bits := 0;
        var ElementType: PTypeInfo := GetTypeData(AProperty.PropType).CompType;
        if (AItem.Typ = jdtString) and SameText(AItem.Value, 'all') then
          Bits := (1 shl (GetTypeData(ElementType).MaxValue + 1)) - 1
        else if AItem.Typ = jdtString then
        begin
          { "left top": the members with spaces or commas between, as an XML attribute has them }
          for var Member in AItem.Value.Split([' ', ','], TStringSplitOptions.ExcludeEmpty) do
          begin
            var Ordinal := TextToEnum(ElementType, Member);
            if Ordinal < 0 then
              Exit(False);
            Bits := Bits or (1 shl Ordinal);
          end;
        end
        else if AItem.Typ = jdtArray then
        begin
          for var I := 0 to AItem.ArrayValue.Count - 1 do
          begin
            var Ordinal := TextToEnum(ElementType, AItem.ArrayValue.S[I]);
            if Ordinal < 0 then
              Exit(False);
            Bits := Bits or (1 shl Ordinal);
          end;
        end
        else
          Exit(False);
        SetOrdProp(AElement, AProperty, Bits);
      end;

    tkClass:
      begin
        var Lines := GetObjectProp(AElement, AProperty) as TStrings;
        Lines.Clear;
        if AItem.Typ = jdtString then
          Lines.Add(AItem.Value)
        else if AItem.Typ = jdtArray then
          for var I := 0 to AItem.ArrayValue.Count - 1 do
            Lines.Add(AItem.ArrayValue.S[I])
        else
          Exit(False);
      end;
  else
    { a text; a number written without quotes is taken as one }
    if AItem.Typ in [jdtArray, jdtObject] then
      Exit(False);
    SetUnicodeStrProp(AElement, AProperty, AItem.Value);
  end;
end;

procedure AddToJson(AElement, ADefault: TPersistent; AProperty: PPropInfo; AObject: TJsonObject);
begin
  if (AProperty.SetProc = nil) or not IsStoredProp(AElement, AProperty) then
    Exit;

  var Key := CamelCase(string(AProperty.Name));
  case AProperty.PropType^.Kind of
    tkFloat:
      begin
        var Number: Double := GetFloatProp(AElement, AProperty);
        if SameValue(Number, Double(GetFloatProp(ADefault, AProperty)), 1E-9) then
          Exit;
        { a dragged item's 12.300000001 is 12.3 }
        Number := RoundTo(Number, -4);
        if Frac(Number) = 0 then
          AObject.I[Key] := Trunc(Number)
        else
          AObject.F[Key] := Number;
      end;

    tkInteger:
      if GetOrdProp(AElement, AProperty) <> GetOrdProp(ADefault, AProperty) then
        AObject.I[Key] := GetOrdProp(AElement, AProperty);

    tkBool:
      if GetOrdProp(AElement, AProperty) <> GetOrdProp(ADefault, AProperty) then
        AObject.B[Key] := GetOrdProp(AElement, AProperty) <> 0;

    tkEnumeration:
      if GetOrdProp(AElement, AProperty) <> GetOrdProp(ADefault, AProperty) then
        AObject.S[Key] := EnumToText(GetEnumName(AProperty.PropType, GetOrdProp(AElement, AProperty)));

    tkSet:
      begin
        var Bits := GetOrdProp(AElement, AProperty);
        if Bits = GetOrdProp(ADefault, AProperty) then
          Exit;
        var ElementType: PTypeInfo := GetTypeData(AProperty.PropType).CompType;
        var Highest := GetTypeData(ElementType).MaxValue;
        if Bits = (1 shl (Highest + 1)) - 1 then
          AObject.S[Key] := 'all'
        else
        begin
          var Members := AObject.A[Key];
          for var I := 0 to Highest do
            if Bits and (1 shl I) <> 0 then
              Members.Add(EnumToText(GetEnumName(ElementType, I)));
        end;
      end;

    tkClass:
      begin
        var Lines := GetObjectProp(AElement, AProperty) as TStrings;
        if Lines.Count = 0 then
          Exit;
        var Members := AObject.A[Key];
        for var Line in Lines do
          Members.Add(Line);
      end;
  else
    if GetUnicodeStrProp(AElement, AProperty) <> GetUnicodeStrProp(ADefault, AProperty) then
      AObject.S[Key] := GetUnicodeStrProp(AElement, AProperty);
  end;
end;

function SplitReportCondition(const ALine: string; out ACondition: string; AStyle: TReportStyle): Boolean;
begin
  var Arrow := Pos('=>', ALine);
  if Arrow = 0 then
    Exit(False);

  ACondition := Trim(Copy(ALine, 1, Arrow - 1));
  for var Setting in Copy(ALine, Arrow + 2, MaxInt).Split([';']) do
  begin
    if Trim(Setting) = '' then
      Continue;
    var Colon := Pos(':', Setting);
    if Colon = 0 then
      Exit(False);

    var Prop := GetPropInfo(TReportStyle, Trim(Copy(Setting, 1, Colon - 1)));
    var Value := Trim(Copy(Setting, Colon + 1, MaxInt));
    if (Prop = nil) or (Prop.SetProc = nil) then
      Exit(False);
    case Prop.PropType^.Kind of
      tkBool:
        SetOrdProp(AStyle, Prop, Ord(SameText(Value, 'true')));
      tkFloat:
        begin
          var Number: Double;
          if not TryStrToFloat(Value, Number, TFormatSettings.Invariant) then
            Exit(False);
          SetFloatProp(AStyle, Prop, Number);
        end;
      tkEnumeration:
        begin
          var Ordinal := TextToEnum(Prop.PropType, Value);
          if Ordinal < 0 then
            Exit(False);
          SetOrdProp(AStyle, Prop, Ordinal);
        end;
      tkSet:
        begin
          if not SameText(Value, 'all') and not SameText(Value, 'none') then
            Exit(False);
          SetOrdProp(AStyle, Prop, if SameText(Value, 'all') then 15 else 0);
        end;
    else
      SetUnicodeStrProp(AStyle, Prop, Value);
    end;
  end;
  Result := ACondition <> '';
end;
{$ENDREGION}

{$REGION 'TReportIssues'}
function TReportIssue.ToString: string;
begin
  Result := if Place = '' then Text else Place + ': ' + Text;
end;

procedure TReportIssues.Report(const APlace, AText: string; AWarning: Boolean);
begin
  var Issue: TReportIssue;
  Issue.Place := APlace;
  Issue.Text := AText;
  Issue.IsWarning := AWarning;
  Add(Issue);
end;

function TReportIssues.HasErrors: Boolean;
begin
  Result := False;
  for var Issue in Self do
    if not Issue.IsWarning then
      Exit(True);
end;

function TReportIssues.ToText: string;
begin
  Result := '';
  for var Issue in Self do
    Result := Result + (if Result = '' then '' else sLineBreak) + Issue.ToString;
end;
{$ENDREGION}

{$REGION 'TReportElement'}
constructor TReportElement.Create;
begin
  inherited Create;
end;

procedure TReportElement.LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues);
begin
  for var I := 0 to AObject.Count - 1 do
  begin
    var Key := AObject.Names[I];
    { the kind, and what a class reads itself }
    if (Key = 'type') or (Key = 'items') or (Key = 'bands') or (Key.StartsWith('$')) or
      ((Self is TReportTableItem) and ((Key = 'columns') or (Key = 'rows'))) or
      ((Self is TReportTableRow) and (Key = 'cells')) or
      ((Self is TReportTableCell) and (Key = 'item')) or
      ((Self is TReportDialog) and (Key = 'controls')) or
      ((Self is TReportDocument) and ((Key = 'report') or (Key = 'styles') or (Key = 'parameters') or
      (Key = 'connections') or (Key = 'queries') or (Key = 'dialog') or (Key = 'dialogs') or (Key = 'sampleData'))) then
      Continue;

    var Prop := GetPropInfo(ClassType, Key);
    { one without a setter is a view on others }
    if (Prop = nil) or (Prop.SetProc = nil) then
      AIssues.Report(APlace + '.' + Key, SRes(@SReportUnknownProperty))
    else if not SetFromJson(Self, Prop, AObject.Items[I]) then
      AIssues.Report(APlace + '.' + Key, SRes(@SReportBadValue, [Key]));
  end;
end;

procedure TReportElement.SaveToJson(AObject: TJsonObject);
begin
  var Defaults := TReportElementClass(ClassType).Create;
  try
    { a band's defaults follow its kind }
    if Self is TReportBand then
      TReportBand(Defaults).Kind := TReportBand(Self).Kind;

    var Properties: PPropList;
    var Count := GetPropList(PTypeInfo(ClassInfo), Properties);
    try
      { as declared: the name first, then the class's own }
      for var I := 0 to Count - 1 do
        AddToJson(Self, Defaults, Properties[I], AObject);
    finally
      FreeMem(Properties);
    end;
  finally
    Defaults.Free;
  end;
end;

procedure TReportElement.Assign(ASource: TPersistent);
begin
  if not (ASource is TReportElement) then
  begin
    inherited;
    Exit;
  end;

  var Carrier := TJsonObject.Create;
  var Issues := TReportIssues.Create;
  try
    TReportElement(ASource).SaveToJson(Carrier);
    LoadFromJson(Carrier, '', Issues);
  finally
    Issues.Free;
    Carrier.Free;
  end;
end;
{$ENDREGION}

{$REGION 'styles and items'}
constructor TReportStyle.Create;
begin
  inherited;
  FFrameWidth := 0.2;
end;

destructor TReportStyle.Destroy;
begin
  FFont.Free;
  inherited;
end;

{ made when it is asked for: a table has many cells }
function TReportStyle.GetFont: TReportStyleFont;
begin
  if FFont = nil then
    FFont := TReportStyleFont.Create(Self);
  Result := FFont;
end;

{$REGION 'fonts'}
constructor TReportStyleFont.Create(AStyle: TReportStyle);
begin
  inherited Create;
  FStyle := AStyle;
end;

function TReportStyleFont.GetName: string;
begin
  Result := FStyle.FontName;
end;

procedure TReportStyleFont.SetName(const AValue: string);
begin
  FStyle.FontName := AValue;
end;

function TReportStyleFont.GetSize: Double;
begin
  Result := FStyle.FontSize;
end;

procedure TReportStyleFont.SetSize(AValue: Double);
begin
  FStyle.FontSize := AValue;
end;

function TReportStyleFont.GetFlag(AIndex: Integer): Boolean;
begin
  case AIndex of
    0: Result := FStyle.Bold;
    1: Result := FStyle.Italic;
    2: Result := FStyle.Underline;
  else
    Result := FStyle.Strikeout;
  end;
end;

procedure TReportStyleFont.SetFlag(AIndex: Integer; AValue: Boolean);
begin
  case AIndex of
    0: FStyle.Bold := AValue;
    1: FStyle.Italic := AValue;
    2: FStyle.Underline := AValue;
  else
    FStyle.Strikeout := AValue;
  end;
end;

constructor TReportDocumentFont.Create(ADocument: TReportDocument);
begin
  inherited Create;
  FDocument := ADocument;
end;

function TReportDocumentFont.GetName: string;
begin
  Result := FDocument.FontName;
end;

procedure TReportDocumentFont.SetName(const AValue: string);
begin
  FDocument.FontName := AValue;
end;

function TReportDocumentFont.GetSize: Double;
begin
  Result := FDocument.FontSize;
end;

procedure TReportDocumentFont.SetSize(AValue: Double);
begin
  FDocument.FontSize := AValue;
end;
{$ENDREGION}

constructor TReportConnection.Create;
begin
  inherited;
  FOptions := TStringList.Create;
  FHeaders := TStringList.Create;
  FTimeout := 30;
end;

destructor TReportConnection.Destroy;
begin
  FHeaders.Free;
  FOptions.Free;
  inherited;
end;

function TReportConnection.MoveToServer: Boolean;
begin
  Result := not FOnServer or (FServer <> '') or (FPort <> 0) or (FDatabase <> '') or (FUserName <> '') or
    (FPassword <> '') or (FOptions.Count > 0) or (FBaseUrl <> '') or (FAuth <> rhNone) or (FToken <> '') or
    (FApiKeyHeader <> '') or (FHeaders.Count > 0);
  FOnServer := True;
  FServer := '';
  FPort := 0;
  FDatabase := '';
  FUserName := '';
  FPassword := '';
  FOptions.Clear;
  FBaseUrl := '';
  FAuth := rhNone;
  FToken := '';
  FApiKeyHeader := '';
  FHeaders.Clear;
end;

procedure TReportConnection.SetOptions(AValue: TStrings);
begin
  FOptions.Assign(AValue);
end;

procedure TReportConnection.SetHeaders(AValue: TStrings);
begin
  FHeaders.Assign(AValue);
end;

constructor TReportQuery.Create;
begin
  inherited;
  FSql := TStringList.Create;
  FBody := TStringList.Create;
end;

destructor TReportQuery.Destroy;
begin
  FBody.Free;
  FSql.Free;
  inherited;
end;

procedure TReportQuery.SetSql(AValue: TStrings);
begin
  FSql.Assign(AValue);
end;

procedure TReportQuery.SetBody(AValue: TStrings);
begin
  FBody.Assign(AValue);
end;

{ a letter of a parameter's name: Latin, the underscore, what is past ASCII; a digit after the first }
function IsNameLetter(ALetter: Char; AWithDigits: Boolean): Boolean;
begin
  Result := CharInSet(ALetter, ['A'..'Z', 'a'..'z', '_']) or (ALetter > #127) or
    AWithDigits and CharInSet(ALetter, ['0'..'9']);
end;

function TReportQuery.SqlParameters: TArray<string>;
begin
  Result := nil;
  var Text := FSql.Text;
  var Position := 1;
  var Size := Length(Text);

  while Position <= Size do
  begin
    var Letter := Text[Position];
    if (Letter = '''') or (Letter = '"') then
    begin
      { a text or a quoted name, to its closing quote }
      Inc(Position);
      while (Position <= Size) and (Text[Position] <> Letter) do
        Inc(Position);
    end
    else if (Letter = '-') and (Position < Size) and (Text[Position + 1] = '-') then
      while (Position <= Size) and (Text[Position] <> #10) do
        Inc(Position)
    else if (Letter = '/') and (Position < Size) and (Text[Position + 1] = '*') then
    begin
      Inc(Position, 2);
      while (Position < Size) and not ((Text[Position] = '*') and (Text[Position + 1] = '/')) do
        Inc(Position);
      Inc(Position);
    end
    else if (Letter = ':') and (Position < Size) and (Text[Position + 1] = ':') then
      { PostgreSQL's cast }
      Inc(Position)
    else if (Letter = ':') and (Position < Size) and IsNameLetter(Text[Position + 1], False) then
    begin
      var First := Position + 1;
      Position := First;
      while (Position <= Size) and IsNameLetter(Text[Position], True) do
        Inc(Position);
      var Found := Copy(Text, First, Position - First);
      var Known := False;
      for var Earlier in Result do
        Known := Known or SameText(Earlier, Found);
      if not Known then
        Result := Result + [Found];
      Continue;
    end;
    Inc(Position);
  end;
end;

constructor TReportDialogControl.Create;
begin
  inherited;
  FWidth := 120;
  FHeight := 28;
end;

function TReportDialogControl.IsInput: Boolean;
begin
  Result := FKind in [dkEdit, dkDate, dkCheck, dkChoice, dkRadio, dkList];
end;

constructor TReportDialog.Create;
begin
  inherited;
  FControls := TObjectList<TReportDialogControl>.Create;
  FWidth := 400;
  FHeight := 200;
end;

destructor TReportDialog.Destroy;
begin
  FControls.Free;
  inherited;
end;

procedure TReportDialog.LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues);
begin
  FControls.Clear;
  inherited;
  if AObject.Contains('controls') then
    for var I := 0 to AObject.A['controls'].Count - 1 do
    begin
      var Control := TReportDialogControl.Create;
      FControls.Add(Control);
      Control.LoadFromJson(AObject.A['controls'].O[I], SysUtils.Format('%s.controls[%d]', [APlace, I]), AIssues);
    end;
end;

procedure TReportDialog.SaveToJson(AObject: TJsonObject);
begin
  inherited;
  for var Control in FControls do
    Control.SaveToJson(AObject.A['controls'].AddObject);
end;

function TReportDialog.AddControl(AKind: TReportDialogControlKind): TReportDialogControl;
begin
  Result := TReportDialogControl.Create;
  Result.Kind := AKind;
  FControls.Add(Result);
end;

function TReportDialog.IsDesigned: Boolean;
begin
  Result := FControls.Count > 0;
end;

function TReportDialog.FooterTop: Integer;
const
  AboveButtons = 12;
begin
  var Lowest := 0;
  for var Control in FControls do
    if Control.Kind <> dkButton then
      Lowest := Max(Lowest, Control.Top + Control.Height);
  Result := FHeight;
  for var Control in FControls do
    if (Control.Kind = dkButton) and (Control.Top >= Lowest) then
      Result := Min(Result, Max(Control.Top - AboveButtons, Lowest));
end;

function TReportDialog.HasButtons: Boolean;
begin
  Result := False;
  for var Control in FControls do
    Result := Result or (Control.Kind = dkButton);
end;

constructor TReportParam.Create;
begin
  inherited;
  FChoices := TStringList.Create;
end;

destructor TReportParam.Destroy;
begin
  FChoices.Free;
  inherited;
end;

procedure TReportParam.SetChoices(AValue: TStrings);
begin
  FChoices.Assign(AValue);
end;

procedure TReportParam.ChoiceList(AData: TReportData; out AValues, ACaptions: TArray<string>);
begin
  AValues := nil;
  ACaptions := nil;
  for var Line in FChoices do
  begin
    var Bar := Pos('|', Line);
    AValues := AValues + [if Bar > 0 then Copy(Line, 1, Bar - 1) else Line];
    ACaptions := ACaptions + [if Bar > 0 then Copy(Line, Bar + 1) else Line];
  end;

  var Rows := if (AData <> nil) and (FTable <> '') then AData.FindTable(FTable) else nil;
  if Rows = nil then
    Exit;
  var ValueColumn := Rows.ColumnOf(FValueField);
  var CaptionColumn := if FCaptionField <> '' then Rows.ColumnOf(FCaptionField) else ValueColumn;
  if (ValueColumn < 0) or (CaptionColumn < 0) then
    Exit;

  var Seen := TDictionary<string, Boolean>.Create;
  try
    for var Known in AValues do
      Seen.AddOrSetValue(Known, True);
    for var I := 0 to Rows.RowCount - 1 do
    begin
      if VarIsNull(Rows[I, ValueColumn]) then
        Continue;
      var Value := VarToStr(Rows[I, ValueColumn]);
      if Seen.ContainsKey(Value) then
        Continue;
      Seen.Add(Value, True);
      AValues := AValues + [Value];
      ACaptions := ACaptions + [VarToStr(Rows[I, CaptionColumn])];
    end;
  finally
    Seen.Free;
  end;
end;

constructor TReportItem.Create;
begin
  inherited;
  FWidth := 30;
  FHeight := 6;
  FShowOn := [roPreview, roPrint, roExport];
end;

procedure TReportItem.SaveToJson(AObject: TJsonObject);
begin
  AObject.S['type'] := TypeName;
  inherited;
end;

constructor TReportTextItem.Create;
begin
  inherited;
  FConditions := TStringList.Create;
  FPadding := 0.5;
  FLineSpacing := 1;
end;

destructor TReportTextItem.Destroy;
begin
  FConditions.Free;
  inherited;
end;

procedure TReportTextItem.SetConditions(AValue: TStrings);
begin
  FConditions.Assign(AValue);
end;

class function TReportTextItem.TypeName: string;
begin
  Result := 'text';
end;

class function TReportHtmlItem.TypeName: string;
begin
  Result := 'html';
end;

constructor TReportLineItem.Create;
begin
  inherited;
  FDescending := True;
  FHeight := 0;
end;

class function TReportLineItem.TypeName: string;
begin
  Result := 'line';
end;

constructor TReportShapeItem.Create;
begin
  inherited;
  FRadius := 2;
  FFrame := [rsLeft, rsTop, rsRight, rsBottom];
  FHeight := 20;
end;

class function TReportShapeItem.TypeName: string;
begin
  Result := 'shape';
end;

class function TReportImageItem.TypeName: string;
begin
  Result := 'image';
end;

constructor TReportBarcodeItem.Create;
begin
  inherited;
  FSymbology := 'code128';
  FShowText := True;
  FHeight := 15;
end;

class function TReportBarcodeItem.TypeName: string;
begin
  Result := 'barcode';
end;

constructor TReportCheckItem.Create;
begin
  inherited;
  FWidth := 5;
  FHeight := 5;
end;

class function TReportCheckItem.TypeName: string;
begin
  Result := 'check';
end;

constructor TReportStampItem.Create;
begin
  inherited;
  FWidth := 16;
  FHeight := 16;
  FTitle := '대표이사의인';
  FTilt := -5;
  FWear := 45;
end;

class function TReportStampItem.TypeName: string;
begin
  Result := 'stamp';
end;

constructor TReportChartItem.Create;
begin
  inherited;
  FValues := TStringList.Create;
  FColors := TStringList.Create;
  FWidth := 120;
  FHeight := 60;
  FShowLegend := True;
end;

destructor TReportChartItem.Destroy;
begin
  FColors.Free;
  FValues.Free;
  inherited;
end;

procedure TReportChartItem.SetValues(AValue: TStrings);
begin
  FValues.Assign(AValue);
end;

procedure TReportChartItem.SetColors(AValue: TStrings);
begin
  FColors.Assign(AValue);
end;

class function TReportChartItem.TypeName: string;
begin
  Result := 'chart';
end;

constructor TReportFormItem.Create;
begin
  inherited;
  FValues := TStringList.Create;
  FWidth := 60;
  FHeight := 20;
end;

destructor TReportFormItem.Destroy;
begin
  FValues.Free;
  inherited;
end;

procedure TReportFormItem.SetValues(AValue: TStrings);
begin
  FValues.Assign(AValue);
end;

class function TReportFormItem.TypeName: string;
begin
  Result := 'form';
end;

class function TReportFormItem.SplitValue(const ALine: string; out AName, AExpression: string): Boolean;
begin
  var Equals := Pos('=', ALine);
  AName := Trim(Copy(ALine, 1, Equals - 1));
  AExpression := Trim(Copy(ALine, Equals + 1));
  Result := (Equals > 1) and IsValidIdent(AName) and (AExpression <> '');
end;

class procedure TReportChartItem.SplitValue(const ALine: string; out AExpression, ACaption: string);
begin
  { a bar within quotes is the expression's own }
  var Place := 0;
  var Quote: Char := #0;
  for var I := 1 to Length(ALine) do
    if Quote <> #0 then
    begin
      if ALine[I] = Quote then
        Quote := #0;
    end
    else if CharInSet(ALine[I], ['''', '"']) then
      Quote := ALine[I]
    else if ALine[I] = '|' then
    begin
      Place := I;
      Break;
    end;
  AExpression := Trim(if Place = 0 then ALine else Copy(ALine, 1, Place - 1));
  ACaption := if Place = 0 then AExpression else Trim(Copy(ALine, Place + 1, MaxInt));
end;

constructor TReportCrossTabItem.Create;
begin
  inherited;
  FRowFields := TStringList.Create;
  FColumnFields := TStringList.Create;
  FWidth := 190;
  FHeight := 24;
  FRowHeaderWidth := 30;
  FCellWidth := 22;
  FRowHeight := 6;
  FHeaderFill := '#EEEEEE';
  FRowTotals := True;
  FColumnTotals := True;
  FTotalCaption := '합계';
  FSorted := True;
end;

destructor TReportCrossTabItem.Destroy;
begin
  FColumnFields.Free;
  FRowFields.Free;
  inherited;
end;

procedure TReportCrossTabItem.SetRowFields(AValue: TStrings);
begin
  FRowFields.Assign(AValue);
end;

procedure TReportCrossTabItem.SetColumnFields(AValue: TStrings);
begin
  FColumnFields.Assign(AValue);
end;

class function TReportCrossTabItem.TypeName: string;
begin
  Result := 'crosstab';
end;
{$ENDREGION}

{$REGION 'the table'}
constructor TReportTableCell.Create;
begin
  inherited;
  FConditions := TStringList.Create;
  FBorders := TStringList.Create;
  FVertAlign := vaMiddle;
  FPadding := 0.8;
  FLineSpacing := 1;
  FColumnSpan := 1;
  FRowSpan := 1;
end;

destructor TReportTableCell.Destroy;
begin
  FItem.Free;
  FContent.Free;
  FBorders.Free;
  FConditions.Free;
  inherited;
end;

procedure TReportTableCell.SetConditions(AValue: TStrings);
begin
  FConditions.Assign(AValue);
end;

procedure TReportTableCell.SetBorders(AValue: TStrings);
begin
  FBorders.Assign(AValue);
end;

procedure TReportTableCell.SetItem(AValue: TReportItem);
begin
  if AValue = FItem then
    Exit;
  FItem.Free;
  FItem := AValue;
end;

function TReportTableCell.AddItem(AClass: TReportItemClass): TReportItem;
begin
  Result := AClass.Create;
  Result.Width := 0;
  Result.Height := 0;
  Item := Result;
end;

function TReportTableCell.GetContent: TReportBand;
begin
  if FContent = nil then
  begin
    FContent := TReportBand.Create;
    FContent.Height := 0;
  end;
  Result := FContent;
end;

function TReportTableCell.EveryItem: TArray<TReportItem>;
begin
  Result := if FItem = nil then nil else [FItem];
  if FContent <> nil then
    Result := Result + FContent.Items.ToArray;
end;

function TReportTableCell.HasItems: Boolean;
begin
  Result := (FItem <> nil) or (FContent <> nil) and (FContent.Items.Count > 0);
end;

procedure TReportTableCell.RemoveItem(AItem: TReportItem);
begin
  if AItem = FItem then
    Item := nil
  else if FContent <> nil then
    FContent.Items.Remove(AItem);
end;

procedure TReportTableCell.ClearItems;
begin
  Item := nil;
  FreeAndNil(FContent);
end;

procedure TReportTableCell.LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues);
begin
  inherited;
  if AObject.Contains('items') then
  begin
    var Sources := AObject.A['items'];
    for var I := 0 to Sources.Count - 1 do
    begin
      var ItemPlace := SysUtils.Format('%s.items[%d]', [APlace, I]);
      if Sources.Types[I] <> jdtObject then
      begin
        AIssues.Report(ItemPlace, SRes(@SReportBadValue, ['items']));
        Continue;
      end;
      var ItemClass: TReportItemClass := nil;
      for var Candidate in ReportCellContentClasses do
        if SameText(Candidate.TypeName, Sources.O[I].S['type']) then
          ItemClass := Candidate;
      if ItemClass = nil then
        AIssues.Report(ItemPlace + '.type', SRes(@SReportCellItem, [Sources.O[I].S['type']]))
      else
        Content.AddItem(ItemClass).LoadFromJson(Sources.O[I], ItemPlace, AIssues);
    end;
  end;
  if not AObject.Contains('item') then
    Exit;
  if AObject.Types['item'] <> jdtObject then
  begin
    AIssues.Report(APlace + '.item', SRes(@SReportBadValue, ['item']));
    Exit;
  end;

  var Source := AObject.O['item'];
  for var Candidate in ReportCellItemClasses do
    if SameText(Candidate.TypeName, Source.S['type']) then
    begin
      AddItem(Candidate).LoadFromJson(Source, APlace + '.item', AIssues);
      Exit;
    end;
  AIssues.Report(APlace + '.item.type', SRes(@SReportCellItem, [Source.S['type']]));
end;

procedure TReportTableCell.SaveToJson(AObject: TJsonObject);
begin
  inherited;
  if (FContent <> nil) and (FContent.Items.Count > 0) then
  begin
    var Placed := AObject.A['items'];
    for var One in FContent.Items do
      One.SaveToJson(Placed.AddObject);
  end;
  if FItem = nil then
    Exit;
  var Target := AObject.O['item'];
  FItem.SaveToJson(Target);
  { not said is the cell's, not the size an item on a band has }
  Target.Remove('width');
  Target.Remove('height');
  if FItem.Width > 0 then
    Target.F['width'] := RoundTo(FItem.Width, -4);
  if FItem.Height > 0 then
    Target.F['height'] := RoundTo(FItem.Height, -4);
end;

procedure TReportTableCell.TakeText(AFrom: TReportTableCell);
begin
  if AFrom.Text = '' then
    Exit;

  if FFormat = '' then
    FFormat := AFrom.Format;
  FHtml := FHtml or AFrom.Html;
  FTagsInData := FTagsInData or AFrom.TagsInData;
  if FText <> '' then
    FText := FText + (if FHtml then '<br>' else #10);
  FText := FText + AFrom.Text;
end;

procedure TReportTableCell.Assign(ASource: TPersistent);
begin
  if ASource is TReportTableCell then
    ClearItems;
  inherited;
end;

constructor TReportTableColumn.Create;
begin
  inherited;
  FWidth := 20;
end;

constructor TReportTableRow.Create;
begin
  inherited;
  FCells := TObjectList<TReportTableCell>.Create;
  FKind := rkData;
  FGroup := 1;
  FHeight := 7;
  FCanGrow := True;
end;

destructor TReportTableRow.Destroy;
begin
  FCells.Free;
  inherited;
end;

function TReportTableRow.AddCell(const AText: string): TReportTableCell;
begin
  Result := TReportTableCell.Create;
  Result.Text := AText;
  FCells.Add(Result);
end;

procedure TReportTableRow.LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues);
begin
  inherited;
  if not AObject.Contains('cells') then
    Exit;
  if AObject.Types['cells'] <> jdtArray then
  begin
    AIssues.Report(APlace + '.cells', SRes(@SReportBadValue, ['cells']));
    Exit;
  end;

  var Sources := AObject.A['cells'];
  for var I := 0 to Sources.Count - 1 do
    if Sources.Types[I] = jdtObject then
      AddCell.LoadFromJson(Sources.O[I], SysUtils.Format('%s.cells[%d]', [APlace, I]), AIssues)
    else if Sources.Types[I] = jdtArray then
      AIssues.Report(SysUtils.Format('%s.cells[%d]', [APlace, I]), SRes(@SReportBadValue, ['cells']))
    else
      { a text alone }
      AddCell(Sources.S[I]);
end;

procedure TReportTableRow.SaveToJson(AObject: TJsonObject);
begin
  inherited;
  if FCells.Count = 0 then
    Exit;
  var Target := AObject.A['cells'];
  for var Cell in FCells do
    Cell.SaveToJson(Target.AddObject);
end;

procedure TReportTableRow.Assign(ASource: TPersistent);
begin
  if ASource is TReportTableRow then
    FCells.Clear;
  inherited;
end;

constructor TReportTableItem.Create;
begin
  inherited;
  FGroups := TStringList.Create;
  FColumns := TObjectList<TReportTableColumn>.Create;
  FRows := TObjectList<TReportTableRow>.Create;
  FFrame := [rsLeft, rsTop, rsRight, rsBottom];
  FWidth := 90;
  FHeight := 21;
end;

destructor TReportTableItem.Destroy;
begin
  FGroups.Free;
  FRows.Free;
  FColumns.Free;
  inherited;
end;

class function TReportTableItem.TypeName: string;
begin
  Result := 'table';
end;

procedure TReportTableItem.LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues);
begin
  inherited;

  if AObject.Contains('columns') then
    if AObject.Types['columns'] <> jdtArray then
      AIssues.Report(APlace + '.columns', SRes(@SReportBadValue, ['columns']))
    else
      for var I := 0 to AObject.A['columns'].Count - 1 do
      begin
        var Sources := AObject.A['columns'];
        var ColumnPlace := SysUtils.Format('%s.columns[%d]', [APlace, I]);
        var Column := AddColumn;
        if Sources.Types[I] = jdtObject then
          Column.LoadFromJson(Sources.O[I], ColumnPlace, AIssues)
        else
          Column.Width := if Sources.Types[I] in [jdtInt, jdtLong, jdtULong, jdtFloat] then Sources.F[I] else 0;
        if Column.Width <= 0 then
        begin
          AIssues.Report(ColumnPlace, SRes(@SReportBadValue, ['columns']));
          Column.Width := 20;
        end;
      end;

  if AObject.Contains('rows') then
    if AObject.Types['rows'] <> jdtArray then
      AIssues.Report(APlace + '.rows', SRes(@SReportBadValue, ['rows']))
    else
      for var I := 0 to AObject.A['rows'].Count - 1 do
      begin
        var RowPlace := SysUtils.Format('%s.rows[%d]', [APlace, I]);
        if AObject.A['rows'].Types[I] = jdtObject then
          AddRow(rkData).LoadFromJson(AObject.A['rows'].O[I], RowPlace, AIssues)
        else
          AIssues.Report(RowPlace, SRes(@SReportBadValue, ['rows']));
      end;

  { not said: what the columns and the rows add up to }
  if not AObject.Contains('width') and (FColumns.Count > 0) then
  begin
    FWidth := 0;
    for var Column in FColumns do
      FWidth := FWidth + Column.Width;
  end;
  if not AObject.Contains('height') and (FRows.Count > 0) then
  begin
    FHeight := 0;
    for var Row in FRows do
      FHeight := FHeight + Row.Height;
  end;
end;

procedure TReportTableItem.SaveToJson(AObject: TJsonObject);
begin
  inherited;
  { always: without them they would be the sums }
  AObject.F['width'] := RoundTo(FWidth, -4);
  AObject.F['height'] := RoundTo(FHeight, -4);
  if FColumns.Count > 0 then
  begin
    var Target := AObject.A['columns'];
    for var Column in FColumns do
    begin
      var Whole := TJsonObject.Create;
      try
        Column.SaveToJson(Whole);
        Whole.Remove('width');
        { its width alone is a number }
        if Whole.Count = 0 then
        begin
          Target.Add(RoundTo(Column.Width, -4));
          Continue;
        end;
      finally
        Whole.Free;
      end;
      var Written := Target.AddObject;
      Written.F['width'] := RoundTo(Column.Width, -4);
      Column.SaveToJson(Written);
    end;
  end;
  if FRows.Count > 0 then
  begin
    var Target := AObject.A['rows'];
    for var Row in FRows do
      Row.SaveToJson(Target.AddObject);
  end;
end;

procedure TReportTableItem.Assign(ASource: TPersistent);
begin
  if ASource is TReportTableItem then
  begin
    FColumns.Clear;
    FRows.Clear;
  end;
  inherited;
end;

function TReportTableItem.AddRow(AKind: TReportRowKind; AHeight: Double): TReportTableRow;
begin
  Result := TReportTableRow.Create;
  Result.Kind := AKind;
  Result.Height := AHeight;
  FRows.Add(Result);
end;

function TReportTableItem.AddColumn(AWidth: Double): TReportTableColumn;
begin
  Result := TReportTableColumn.Create;
  Result.Width := AWidth;
  FColumns.Add(Result);
end;

function TReportTableItem.Places(out AExtra: Integer): TArray<TReportCellPlace>;
begin
  AExtra := 0;
  Result := nil;
  var Taken: TArray<TArray<Boolean>>;
  SetLength(Taken, FRows.Count, FColumns.Count);
  var Found := TList<TReportCellPlace>.Create;
  try
    for var I := 0 to FRows.Count - 1 do
    begin
      { a merged cell ends where the kind of row does }
      var BlockEnd := I;
      while (BlockEnd < FRows.Count - 1) and (FRows[BlockEnd + 1].Kind = FRows[I].Kind) do
        Inc(BlockEnd);

      var Column := 0;
      for var Cell in FRows[I].Cells do
      begin
        while (Column < FColumns.Count) and Taken[I, Column] do
          Inc(Column);
        if Column >= FColumns.Count then
        begin
          Inc(AExtra);
          Continue;
        end;

        var Place: TReportCellPlace;
        Place.Cell := Cell;
        Place.Row := I;
        Place.Column := Column;
        Place.RowSpan := EnsureRange(Cell.RowSpan, 1, BlockEnd - I + 1);
        Place.ColumnSpan := 1;
        while (Place.ColumnSpan < Cell.ColumnSpan) and (Column + Place.ColumnSpan < FColumns.Count) and
          not Taken[I, Column + Place.ColumnSpan] do
          Inc(Place.ColumnSpan);
        for var J := I to I + Place.RowSpan - 1 do
          for var K := Column to Column + Place.ColumnSpan - 1 do
            Taken[J, K] := True;
        Found.Add(Place);
        Inc(Column, Place.ColumnSpan);
      end;
    end;
    Result := Found.ToArray;
  finally
    Found.Free;
  end;
end;

function TReportTableItem.Places: TArray<TReportCellPlace>;
begin
  var Ignored: Integer;
  Result := Places(Ignored);
end;

function TReportTableItem.PlaceOf(ACell: TReportTableCell; out APlace: TReportCellPlace): Boolean;
begin
  APlace := Default(TReportCellPlace);
  for var Place in Places do
    if Place.Cell = ACell then
    begin
      APlace := Place;
      Exit(True);
    end;
  Result := False;
end;

{ the running sums of the shares, stretched to the whole }
function EdgesOf(const AShares: TArray<Double>; AWhole: Double): TArray<Double>;
begin
  var Sum: Double := 0;
  for var Share in AShares do
    Sum := Sum + Max(Share, 0);
  SetLength(Result, Length(AShares) + 1);
  Result[0] := 0;
  var Place: Double := 0;
  for var I := 0 to High(AShares) do
  begin
    Place := Place + Max(AShares[I], 0);
    Result[I + 1] := if Sum > 0 then AWhole * Place / Sum else AWhole * (I + 1) / Length(AShares);
  end;
end;

function TReportTableItem.ColumnEdges: TArray<Double>;
begin
  Result := ColumnEdges(nil);
end;

function TReportTableItem.ColumnEdges(const AShown: TArray<Boolean>): TArray<Double>;
begin
  var Widths: TArray<Double>;
  SetLength(Widths, FColumns.Count);
  for var I := 0 to High(Widths) do
    if (AShown = nil) or AShown[I] then
      Widths[I] := FColumns[I].Width;
  Result := EdgesOf(Widths, FWidth);
end;

function TReportTableItem.RowEdges: TArray<Double>;
begin
  var Heights: TArray<Double>;
  SetLength(Heights, FRows.Count);
  for var I := 0 to High(Heights) do
    Heights[I] := FRows[I].Height;
  Result := EdgesOf(Heights, FHeight);
end;

function TReportTableItem.CellAt(ALeft, ATop: Double): TReportTableCell;
begin
  Result := nil;
  var Across := ColumnEdges;
  var Down := RowEdges;
  for var Place in Places do
    if (ALeft >= Across[Place.Column]) and (ALeft < Across[Place.Column + Place.ColumnSpan]) and
      (ATop >= Down[Place.Row]) and (ATop < Down[Place.Row + Place.RowSpan]) then
      Exit(Place.Cell);
end;

{ the cells to where APlaces has them, what is free filled; a cell that is not in it goes }
procedure TReportTableItem.Rebuild(const APlaces: TArray<TReportCellPlace>);
begin
  var Grid: TArray<TArray<Integer>>;
  SetLength(Grid, FRows.Count, FColumns.Count);
  for var I := 0 to High(APlaces) do
    for var J := APlaces[I].Row to APlaces[I].Row + APlaces[I].RowSpan - 1 do
      for var K := APlaces[I].Column to APlaces[I].Column + APlaces[I].ColumnSpan - 1 do
        Grid[J, K] := I + 1;

  var Kept := TList<TReportTableCell>.Create;
  try
    for var Place in APlaces do
      Kept.Add(Place.Cell);
    for var Row in FRows do
      for var I := Row.Cells.Count - 1 downto 0 do
        if Kept.Contains(Row.Cells[I]) then
          Row.Cells.Extract(Row.Cells[I])
        else
          Row.Cells.Delete(I);
  finally
    Kept.Free;
  end;

  { a new cell does with a long text as the others do }
  var Overflow := if APlaces = nil then ofCut else APlaces[0].Cell.Overflow;
  for var I := 0 to FRows.Count - 1 do
    for var J := 0 to FColumns.Count - 1 do
      if Grid[I, J] = 0 then
        FRows[I].AddCell.Overflow := Overflow
      else
      begin
        var Place := APlaces[Grid[I, J] - 1];
        if (Place.Row <> I) or (Place.Column <> J) then
          Continue;
        Place.Cell.RowSpan := Place.RowSpan;
        Place.Cell.ColumnSpan := Place.ColumnSpan;
        FRows[I].Cells.Add(Place.Cell);
      end;
end;

procedure TReportTableItem.SetFields(const ATable: string; const AFields: TArray<string>; ANumbers: TArray<Boolean>);
begin
  FTable := ATable;
  FColumns.Clear;
  FRows.Clear;
  if AFields = nil then
    Exit;

  var Header := AddRow(rkHeader);
  Header.Bold := True;
  Header.Fill := '#EEEEEE';
  var Body := AddRow(rkData);
  for var I := 0 to High(AFields) do
  begin
    AddColumn(RoundTo(FWidth / Length(AFields), -2));
    Header.AddCell(AFields[I].Trim(['{', '}'])).HorzAlign := haCenter;
    var Cell := Body.AddCell(ReportFieldText(AFields[I]));
    if (I <= High(ANumbers)) and ANumbers[I] then
    begin
      Cell.HorzAlign := haRight;
      Cell.Format := '#,##0.##';
    end;
  end;
  FHeight := Header.Height + Body.Height;
end;

function TReportTableItem.MergeCells(AOne, AOther: TReportTableCell): TReportTableCell;
begin
  Result := nil;
  var First, Last: TReportCellPlace;
  if not PlaceOf(AOne, First) or not PlaceOf(AOther, Last) then
    Exit;

  var Top := Min(First.Row, Last.Row);
  var Left := Min(First.Column, Last.Column);
  var Bottom := Max(First.Row + First.RowSpan, Last.Row + Last.RowSpan);
  var Right := Max(First.Column + First.ColumnSpan, Last.Column + Last.ColumnSpan);
  var All := Places;
  { a merged cell that sticks out takes the rectangle with it }
  var Grown: Boolean;
  repeat
    Grown := False;
    for var Place in All do
      if (Place.Row < Bottom) and (Place.Row + Place.RowSpan > Top) and (Place.Column < Right) and
        (Place.Column + Place.ColumnSpan > Left) and ((Place.Row < Top) or (Place.Column < Left) or
        (Place.Row + Place.RowSpan > Bottom) or (Place.Column + Place.ColumnSpan > Right)) then
      begin
        Top := Min(Top, Place.Row);
        Left := Min(Left, Place.Column);
        Bottom := Max(Bottom, Place.Row + Place.RowSpan);
        Right := Max(Right, Place.Column + Place.ColumnSpan);
        Grown := True;
      end;
  until not Grown;
  for var I := Top to Bottom - 1 do
    if FRows[I].Kind <> FRows[Top].Kind then
      Exit;

  var Kept, Inside: TArray<TReportCellPlace>;
  for var Place in All do
  begin
    if (Place.Row < Top) or (Place.Row >= Bottom) or (Place.Column < Left) or (Place.Column >= Right) then
      Kept := Kept + [Place]
    else
      Inside := Inside + [Place];
  end;

  { the first one that has something, with its look; what the others have goes into it }
  var Whole := Inside[0];
  var ItemCount := 0;
  for var I := High(Inside) downto 0 do
  begin
    Inc(ItemCount, Length(Inside[I].Cell.EveryItem));
    if Inside[I].Cell.HasItems or (Inside[I].Cell.Text <> '') then
      Whole := Inside[I];
  end;

  Result := Whole.Cell;
  var Across := ColumnEdges;
  var Down := RowEdges;
  for var Place in Inside do
  begin
    { one alone is the whole cell's as it was the one's; more stay where they are }
    if (ItemCount = 1) and (Place.Cell.Item <> nil) then
    begin
      if Place.Cell <> Result then
      begin
        Result.Item := Place.Cell.Item;
        Place.Cell.FItem := nil;
      end;
    end
    else if Place.Cell.HasItems then
    begin
      FreeItem(Place.Cell);
      for var Moved in Place.Cell.Content.Items do
      begin
        Moved.Left := RoundTo(Moved.Left + Across[Place.Column] - Across[Left], -2);
        Moved.Top := RoundTo(Moved.Top + Down[Place.Row] - Down[Top], -2);
      end;
      if Place.Cell <> Result then
        while Place.Cell.Content.Items.Count > 0 do
          Result.Content.Items.Add(Place.Cell.Content.Items.ExtractAt(0));
    end;
    if Place.Cell <> Result then
      Result.TakeText(Place.Cell);
  end;
  Whole.Row := Top;
  Whole.Column := Left;
  Whole.RowSpan := Bottom - Top;
  Whole.ColumnSpan := Right - Left;
  Rebuild(Kept + [Whole]);
end;

procedure TReportTableItem.FreeItem(ACell: TReportTableCell);
const
  UsualCheck = 5;
  UsualSeal = 16;
begin
  var Place: TReportCellPlace;
  if (ACell.Item = nil) or not PlaceOf(ACell, Place) then
    Exit;

  var Across := ColumnEdges;
  var Down := RowEdges;
  var RoomWidth := Max(Across[Place.Column + Place.ColumnSpan] - Across[Place.Column] - 2 * ACell.Padding, 1);
  var RoomHeight := Max(Down[Place.Row + Place.RowSpan] - Down[Place.Row] - 2 * ACell.Padding, 1);
  var Moved := ACell.FItem;
  ACell.FItem := nil;
  if (Moved is TReportCheckItem) or (Moved is TReportStampItem) then
  begin
    var Side: Double := if Moved is TReportCheckItem then UsualCheck else UsualSeal;
    Side := Min(Side, Min(RoomWidth, RoomHeight));
    if Moved.Width <= 0 then
      Moved.Width := if Moved.Height > 0 then Moved.Height else Side;
    if Moved.Height <= 0 then
      Moved.Height := Moved.Width;
  end;
  Moved.Width := RoundTo(if Moved.Width > 0 then Min(Moved.Width, RoomWidth) else RoomWidth, -2);
  Moved.Height := RoundTo(if Moved.Height > 0 then Min(Moved.Height, RoomHeight) else RoomHeight, -2);

  var Free := RoomWidth - Moved.Width;
  Moved.Left := RoundTo(Moved.Left + ACell.Padding + (if ACell.HorzAlign in [haCenter, haDistribute] then Free / 2 else
    if ACell.HorzAlign = haRight then Free else 0), -2);
  Free := RoomHeight - Moved.Height;
  Moved.Top := RoundTo(Moved.Top + ACell.Padding + (if ACell.VertAlign = vaMiddle then Free / 2 else
    if ACell.VertAlign = vaBottom then Free else 0), -2);
  ACell.Content.Items.Insert(0, Moved);
end;

procedure TReportTableItem.SetGroups(AValue: TStrings);
begin
  FGroups.Assign(AValue);
end;

procedure TReportTableItem.SplitCell(ACell: TReportTableCell);
begin
  var All := Places;
  for var I := 0 to High(All) do
    if All[I].Cell = ACell then
    begin
      All[I].RowSpan := 1;
      All[I].ColumnSpan := 1;
    end;
  Rebuild(All);
end;

procedure TReportTableItem.InsertRow(APosition: Integer);
begin
  var All := Places;
  { like the one it goes before, or after at the end }
  var Model := if FRows.Count = 0 then nil else FRows[Min(APosition, FRows.Count - 1)];
  var Row := TReportTableRow.Create;
  if Model <> nil then
  begin
    Row.Assign(Model);
    Row.Cells.Clear;
    FHeight := FHeight + RowEdges[Min(APosition, FRows.Count - 1) + 1] - RowEdges[Min(APosition, FRows.Count - 1)];
  end;
  FRows.Insert(APosition, Row);
  for var I := 0 to High(All) do
    if All[I].Row >= APosition then
      Inc(All[I].Row)
    else if All[I].Row + All[I].RowSpan > APosition then
      Inc(All[I].RowSpan);
  Rebuild(All);
end;

procedure TReportTableItem.DeleteRow(APosition: Integer);
begin
  if FRows.Count <= 1 then
    Exit;
  var Kept: TArray<TReportCellPlace>;
  for var Place in Places do
  begin
    var Moved := Place;
    if (Place.Row <= APosition) and (Place.Row + Place.RowSpan > APosition) then
      Dec(Moved.RowSpan)
    else if Place.Row > APosition then
      Dec(Moved.Row);
    if Moved.RowSpan = 0 then
      Continue;
    Kept := Kept + [Moved];
    if Place.Row = APosition then
    begin
      { goes on below: its cell must not go with the row }
      FRows[APosition].Cells.Extract(Place.Cell);
      FRows[APosition + 1].Cells.Add(Place.Cell);
    end;
  end;
  var Edges := RowEdges;
  FHeight := FHeight - (Edges[APosition + 1] - Edges[APosition]);
  FRows.Delete(APosition);
  Rebuild(Kept);
end;

procedure TReportTableItem.InsertColumn(APosition: Integer);
begin
  var All := Places;
  { half of the neighbour: the table stays as wide as it is }
  var Neighbour := Min(APosition, FColumns.Count - 1);
  if Neighbour < 0 then
    AddColumn
  else
  begin
    var Fresh := TReportTableColumn.Create;
    { looks like it, and is there whatever the neighbour asks }
    Fresh.Assign(FColumns[Neighbour]);
    Fresh.VisibleIf := '';
    Fresh.Width := FColumns[Neighbour].Width / 2;
    FColumns[Neighbour].Width := Fresh.Width;
    FColumns.Insert(APosition, Fresh);
  end;
  for var I := 0 to High(All) do
    if All[I].Column >= APosition then
      Inc(All[I].Column)
    else if All[I].Column + All[I].ColumnSpan > APosition then
      Inc(All[I].ColumnSpan);
  Rebuild(All);
end;

procedure TReportTableItem.DeleteColumn(APosition: Integer);
begin
  if FColumns.Count <= 1 then
    Exit;
  var Kept: TArray<TReportCellPlace>;
  for var Place in Places do
  begin
    var Moved := Place;
    if (Place.Column <= APosition) and (Place.Column + Place.ColumnSpan > APosition) then
      Dec(Moved.ColumnSpan)
    else if Place.Column > APosition then
      Dec(Moved.Column);
    if Moved.ColumnSpan > 0 then
      Kept := Kept + [Moved];
  end;
  var Edges := ColumnEdges;
  FWidth := FWidth - (Edges[APosition + 1] - Edges[APosition]);
  FColumns.Delete(APosition);
  Rebuild(Kept);
end;

procedure TReportTableItem.MoveColumnEdge(APosition: Integer; ADelta: Double);
const
  Least = 1;
begin
  var Edges := ColumnEdges;
  if (APosition < 1) or (APosition >= FColumns.Count) then
    Exit;
  ADelta := EnsureRange(ADelta, Least - (Edges[APosition] - Edges[APosition - 1]),
    Edges[APosition + 1] - Edges[APosition] - Least);
  { in millimetres from here on }
  for var I := 0 to FColumns.Count - 1 do
    FColumns[I].Width := RoundTo(Edges[I + 1] - Edges[I], -2);
  FColumns[APosition - 1].Width := RoundTo(FColumns[APosition - 1].Width + ADelta, -2);
  FColumns[APosition].Width := RoundTo(FColumns[APosition].Width - ADelta, -2);
end;

procedure TReportTableItem.MoveRowEdge(APosition: Integer; ADelta: Double);
const
  Least = 1;
begin
  if (APosition < 0) or (APosition >= FRows.Count) then
    Exit;
  var Edges := RowEdges;
  FHeight := 0;
  for var I := 0 to FRows.Count - 1 do
  begin
    var RowHeight := Edges[I + 1] - Edges[I];
    if I = APosition then
      RowHeight := Max(RowHeight + ADelta, Least);
    FRows[I].Height := RoundTo(RowHeight, -2);
    FHeight := FHeight + FRows[I].Height;
  end;
end;
{$ENDREGION}

{$REGION 'TReportBand'}
constructor TReportBand.Create;
begin
  inherited;
  FItems := TObjectList<TReportItem>.Create;
  FBands := TObjectList<TReportBand>.Create;
  FColumnCount := 1;
  FHeight := 10;
end;

destructor TReportBand.Destroy;
begin
  FBands.Free;
  FItems.Free;
  inherited;
end;

procedure TReportBand.SetKind(AValue: TReportBandKind);
begin
  FKind := AValue;
  FRepeatOnPage := AValue = rbDataHeader;
end;

function TReportBand.IsRepeatStored: Boolean;
begin
  Result := FRepeatOnPage <> (FKind = rbDataHeader);
end;

function TReportBand.AddBand(AKind: TReportBandKind): TReportBand;
begin
  Result := TReportBand.Create;
  Result.Kind := AKind;
  Result.FParent := Self;
  FBands.Add(Result);
end;

function TReportBand.AddItem(AClass: TReportItemClass): TReportItem;
begin
  Result := AClass.Create;
  FItems.Add(Result);
end;

function TReportBand.EveryItem: TArray<TReportItem>;
begin
  Result := FItems.ToArray;
  for var Item in FItems do
    if Item is TReportTableItem then
      for var Row in TReportTableItem(Item).Rows do
        for var Cell in Row.Cells do
          Result := Result + Cell.EveryItem;
end;

function TReportBand.ChildOf(AKind: TReportBandKind): TReportBand;
begin
  for var Band in FBands do
    if Band.Kind = AKind then
      Exit(Band);
  Result := nil;
end;

procedure LoadBands(ABands: TJsonArray; AParent: TReportBand; ATarget: TObjectList<TReportBand>; const APlace: string;
  AIssues: TReportIssues);
begin
  for var I := 0 to ABands.Count - 1 do
  begin
    var Place := SysUtils.Format('%sbands[%d]', [if APlace = '' then '' else APlace + '.', I]);
    if ABands.Types[I] <> jdtObject then
    begin
      AIssues.Report(Place, SRes(@SReportBadValue, ['bands']));
      Continue;
    end;

    var Source := ABands.O[I];
    var Ordinal := TextToEnum(TypeInfo(TReportBandKind), Source.S['type']);
    if Ordinal < 0 then
    begin
      AIssues.Report(Place + '.type', SRes(@SReportUnknownType, [Source.S['type']]));
      Continue;
    end;

    var Band := TReportBand.Create;
    Band.Kind := TReportBandKind(Ordinal);
    Band.FParent := AParent;
    ATarget.Add(Band);
    Band.LoadFromJson(Source, Place, AIssues);
  end;
end;

procedure TReportBand.LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues);
begin
  inherited;

  if AObject.Contains('items') then
  begin
    var Sources := AObject.A['items'];
    for var I := 0 to Sources.Count - 1 do
    begin
      var Place := SysUtils.Format('%s.items[%d]', [APlace, I]);
      if Sources.Types[I] <> jdtObject then
      begin
        AIssues.Report(Place, SRes(@SReportBadValue, ['items']));
        Continue;
      end;

      var Source := Sources.O[I];
      var ItemClass: TReportItemClass := nil;
      for var Candidate in ReportItemClasses do
        if SameText(Candidate.TypeName, Source.S['type']) then
          ItemClass := Candidate;
      if ItemClass = nil then
        AIssues.Report(Place + '.type', SRes(@SReportUnknownType, [Source.S['type']]))
      else
        AddItem(ItemClass).LoadFromJson(Source, Place, AIssues);
    end;
  end;

  if AObject.Contains('bands') then
    LoadBands(AObject.A['bands'], Self, FBands, APlace, AIssues);
end;

procedure TReportBand.SaveToJson(AObject: TJsonObject);
begin
  AObject.S['type'] := BandKindName(FKind);
  inherited;
  if FItems.Count > 0 then
  begin
    var Target := AObject.A['items'];
    for var Item in FItems do
      Item.SaveToJson(Target.AddObject);
  end;
  if FBands.Count > 0 then
  begin
    var Target := AObject.A['bands'];
    for var Band in FBands do
      Band.SaveToJson(Target.AddObject);
  end;
end;

procedure TReportBand.Assign(ASource: TPersistent);
begin
  if ASource is TReportBand then
  begin
    FItems.Clear;
    FBands.Clear;
    Kind := TReportBand(ASource).Kind;
  end;
  inherited;
end;
{$ENDREGION}

{$REGION 'TReportDocument'}
constructor TReportDocument.Create;
begin
  inherited;
  FStyles := TObjectList<TReportStyle>.Create;
  FParameters := TObjectList<TReportParam>.Create;
  FConnections := TObjectList<TReportConnection>.Create;
  FQueries := TObjectList<TReportQuery>.Create;
  FDialogs := TObjectList<TReportDialog>.Create;
  FDialogs.Add(TReportDialog.Create);
  FBands := TObjectList<TReportBand>.Create;
  FScript := TStringList.Create;
  FForms := TObjectDictionary<string, TReportDocument>.Create([doOwnsValues]);
  FPaper := 'A4';
  FPaperWidth := 210;
  FPaperHeight := 297;
  FMarginLeft := 10;
  FMarginTop := 10;
  FMarginRight := 10;
  FMarginBottom := 10;
  FReadsFiles := True;
  FSignatureOn := [roPrint];
  FSerialPlace := epRight;
  FSerialText := True;
  FFont := TReportDocumentFont.Create(Self);
  FFontName := '맑은 고딕';
  FFontSize := 10;
end;

procedure TReportDocument.SetScript(AValue: TStrings);
begin
  FScript.Assign(AValue);
end;

destructor TReportDocument.Destroy;
begin
  FFont.Free;
  FScript.Free;
  FSampleData.Free;
  FForms.Free;
  FBands.Free;
  FDialogs.Free;
  FQueries.Free;
  FConnections.Free;
  FParameters.Free;
  FStyles.Free;
  inherited;
end;

function TReportDocument.FindParameter(const AParameter: string): TReportParam;
begin
  for var Parameter in FParameters do
    if SameText(Parameter.Name, AParameter) then
      Exit(Parameter);
  Result := nil;
end;

function TReportDocument.MoveConnectionsToServer: Boolean;
begin
  Result := False;
  for var Connection in FConnections do
  begin
    var Secrets := Connection.Password + #10 + Connection.Token + #10 + Connection.Headers.Text + #10 +
      Connection.Options.Text;
    // ${ name } is a name as well
    Secrets := Secrets.Replace(' ', '');
    for var Parameter in FParameters do
      if Secrets.ToLower.Contains('${' + Parameter.Name.ToLower + '}') then
      begin
        Parameter.Value := '';
        Parameter.Prompt := False;
        Parameter.Required := False;
      end;
    if Connection.MoveToServer then
      Result := True;
  end;
end;

function TReportDocument.FindConnection(const AConnection: string): TReportConnection;
begin
  for var Connection in FConnections do
    if SameText(Connection.Name, AConnection) then
      Exit(Connection);
  Result := nil;
end;

function TReportDocument.FindQuery(const AQuery: string): TReportQuery;
begin
  for var Query in FQueries do
    if SameText(Query.Name, AQuery) then
      Exit(Query);
  Result := nil;
end;

function TReportDocument.GetDialog: TReportDialog;
begin
  Result := FDialogs[0];
end;

function TReportDocument.AddDialog: TReportDialog;
begin
  Result := TReportDialog.Create;
  FDialogs.Add(Result);
end;

function TReportDocument.DesignedDialogs: TArray<TReportDialog>;
begin
  Result := nil;
  for var Layout in FDialogs do
    if Layout.IsDesigned then
      Result := Result + [Layout];
end;

function TReportDocument.AskedParameters: TArray<TReportParam>;
begin
  Result := nil;
  var Designed := DesignedDialogs;
  if Length(Designed) > 0 then
  begin
    { in the order of the dialogs and their controls, each once }
    for var Layout in Designed do
      for var Control in Layout.Controls do
      begin
        var Parameter := if Control.IsInput then FindParameter(Control.Parameter) else nil;
        var Known := Parameter = nil;
        for var Earlier in Result do
          Known := Known or (Earlier = Parameter);
        if not Known then
          Result := Result + [Parameter];
      end;
    Exit;
  end;

  for var Parameter in FParameters do
    if Parameter.Prompt then
      Result := Result + [Parameter];
end;

procedure TReportDocument.Clear;
begin
  FBands.Clear;
  FDialogs.Clear;
  FDialogs.Add(TReportDialog.Create);
  FQueries.Clear;
  FConnections.Clear;
  FParameters.Clear;
  FStyles.Clear;
  FreeAndNil(FSampleData);
  FScript.Clear;
  FForms.Clear;

  { the properties back to a new document's }
  var Fresh := TReportDocument.Create;
  try
    var Properties: PPropList;
    var Count := GetPropList(PTypeInfo(ClassInfo), Properties);
    try
      for var I := 0 to Count - 1 do
        if Properties[I]^.PropType^.Kind <> tkClass then
          SetPropValue(Self, Properties[I], GetPropValue(Fresh, Properties[I], False));
    finally
      FreeMem(Properties);
    end;
  finally
    Fresh.Free;
  end;
end;

procedure TReportDocument.LoadFromJson(AObject: TJsonObject; const APlace: string; AIssues: TReportIssues);
begin
  Clear;
  if not AObject.Contains('report') then
  begin
    AIssues.Report('', SRes(@SReportNotTemplate));
    Exit;
  end;
  if AObject.I['report'] > ReportFormatVersion then
  begin
    AIssues.Report('report', SRes(@SReportNewer, [AObject.I['report']]));
    Exit;
  end;

  inherited LoadFromJson(AObject, 'report', AIssues);

  if AObject.Contains('styles') then
    for var I := 0 to AObject.A['styles'].Count - 1 do
    begin
      var Style := TReportStyle.Create;
      FStyles.Add(Style);
      Style.LoadFromJson(AObject.A['styles'].O[I], SysUtils.Format('styles[%d]', [I]), AIssues);
    end;

  if AObject.Contains('parameters') then
    for var I := 0 to AObject.A['parameters'].Count - 1 do
    begin
      var Parameter := TReportParam.Create;
      FParameters.Add(Parameter);
      Parameter.LoadFromJson(AObject.A['parameters'].O[I], SysUtils.Format('parameters[%d]', [I]), AIssues);
    end;

  if AObject.Contains('connections') then
    for var I := 0 to AObject.A['connections'].Count - 1 do
    begin
      var Connection := TReportConnection.Create;
      FConnections.Add(Connection);
      Connection.LoadFromJson(AObject.A['connections'].O[I], SysUtils.Format('connections[%d]', [I]), AIssues);
    end;

  if AObject.Contains('queries') then
    for var I := 0 to AObject.A['queries'].Count - 1 do
    begin
      var Query := TReportQuery.Create;
      FQueries.Add(Query);
      Query.LoadFromJson(AObject.A['queries'].O[I], SysUtils.Format('queries[%d]', [I]), AIssues);
    end;

  { one dialog is "dialog"; several are the list "dialogs" }
  if AObject.Contains('dialog') and (AObject.Types['dialog'] = jdtObject) then
    FDialogs[0].LoadFromJson(AObject.O['dialog'], 'dialog', AIssues);
  if AObject.Contains('dialogs') and (AObject.Types['dialogs'] = jdtArray) then
  begin
    var Several := AObject.A['dialogs'];
    if (Several.Count > 0) and not FDialogs[0].IsDesigned then
      FDialogs.Clear;
    for var I := 0 to Several.Count - 1 do
    begin
      var Layout := TReportDialog.Create;
      FDialogs.Add(Layout);
      Layout.LoadFromJson(Several.O[I], SysUtils.Format('dialogs[%d]', [I]), AIssues);
    end;
  end;

  if AObject.Contains('bands') then
    LoadBands(AObject.A['bands'], nil, FBands, '', AIssues);
  if AObject.Contains('sampleData') and (AObject.Types['sampleData'] = jdtObject) then
    SetSampleData(AObject.O['sampleData'].ToJSON);
end;

procedure TReportDocument.SaveToJson(AObject: TJsonObject);
begin
  AObject.I['report'] := ReportFormatVersion;
  inherited;
  if FParameters.Count > 0 then
    for var Parameter in FParameters do
      Parameter.SaveToJson(AObject.A['parameters'].AddObject);
  for var Connection in FConnections do
  begin
    { its address and password were typed before it became the server's }
    if Connection.OnServer then
      Connection.MoveToServer;
    Connection.SaveToJson(AObject.A['connections'].AddObject);
  end;
  for var Query in FQueries do
    Query.SaveToJson(AObject.A['queries'].AddObject);
  var Designed := DesignedDialogs;
  if Length(Designed) = 1 then
    Designed[0].SaveToJson(AObject.O['dialog'])
  else
    for var Layout in Designed do
      Layout.SaveToJson(AObject.A['dialogs'].AddObject);
  if FStyles.Count > 0 then
    for var Style in FStyles do
      Style.SaveToJson(AObject.A['styles'].AddObject);
  for var Band in FBands do
    Band.SaveToJson(AObject.A['bands'].AddObject);
  if FSampleData <> nil then
    AObject.O['sampleData'].Assign(FSampleData);
end;

procedure TReportDocument.SetSampleData(const AText: string);
begin
  FreeAndNil(FSampleData);
  if Trim(AText) = '' then
    Exit;
  var Root := TJsonBaseObject.Parse(AText);
  if Root is TJsonObject then
    FSampleData := TJsonObject(Root)
  else
  begin
    Root.Free;
    raise EReportTemplate.CreateFmt(SRes(@SReportBadValue), ['sampleData']);
  end;
end;

procedure TReportDocument.LoadFromText(const AText: string; AIssues: TReportIssues);
begin
  var Issues := if AIssues <> nil then AIssues else TReportIssues.Create;
  try
    { an XML document, or the same in JSON }
    var Root: TJsonBaseObject;
    if IsReportXml(AText) then
      Root := ReportXmlToJson(AText)
    else
      Root := TJsonBaseObject.Parse(AText);
    try
      if Root is TJsonObject then
        LoadFromJson(TJsonObject(Root), '', Issues)
      else
        Issues.Report('', SRes(@SReportNotTemplate));
    finally
      Root.Free;
    end;

    if (AIssues = nil) and Issues.HasErrors then
      raise EReportTemplate.Create(Issues.ToText);
  finally
    if AIssues = nil then
      Issues.Free;
  end;
end;

function TReportDocument.ReadFile(const AFileName: string): TBytes;
begin
  if not FReadsFiles then
    raise EReportTemplate.Create(AFileName + ': ' + SRes(@SReportNoFiles));
  Result := TFile.ReadAllBytes(TPath.Combine(FBaseFolder, AFileName));
end;

procedure TReportDocument.LoadFromFile(const AFileName: string; AIssues: TReportIssues);
begin
  LoadFromText(TFile.ReadAllText(AFileName, TEncoding.UTF8), AIssues);
  FBaseFolder := ExtractFilePath(ExpandFileName(AFileName));
end;

function TReportDocument.ToText: string;
begin
  var Root := TJsonObject.Create;
  try
    SaveToJson(Root);
    Result := Root.ToJSON(False);
  finally
    Root.Free;
  end;
end;

function TReportDocument.ToXml: string;
begin
  var Root := TJsonObject.Create;
  try
    SaveToJson(Root);
    Result := ReportJsonToXml(Root);
  finally
    Root.Free;
  end;
end;

{ now as ISO 8601 has it, with the distance to UTC: 2026-12-25T09:30:00+09:00 }
function MomentText: string;
begin
  var Now := TDateTime.Now;
  var Minutes := Round(TTimeZone.Local.GetUtcOffset(Now).TotalMinutes);
  Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Now) + (if Minutes < 0 then '-' else '+') +
    SysUtils.Format('%.2d:%.2d', [Abs(Minutes) div 60, Abs(Minutes) mod 60]);
end;

procedure TReportDocument.Stamp(const AGenerator: string);
begin
  FModified := MomentText;
  if FCreated = '' then
    FCreated := FModified;
  Inc(FRevision);
  if AGenerator <> '' then
    FGenerator := AGenerator;
end;

procedure TReportDocument.SaveToFile(const AFileName: string);
begin
  { no byte order mark: git and other tools read it as plain UTF-8 }
  var Encoding := TUTF8Encoding.Create(False);
  try
    TFile.WriteAllText(AFileName, if SameText(ExtractFileExt(AFileName), '.json') then ToText else ToXml, Encoding);
  finally
    Encoding.Free;
  end;
end;

procedure TReportDocument.GetPageSize(out AWidth, AHeight: Double);
const
  Sizes: array[0..6, 0..1] of Double = ((297, 420), (210, 297), (148, 210), (257, 364), (182, 257), (215.9, 279.4),
    (215.9, 355.6));
begin
  AWidth := FPaperWidth;
  AHeight := FPaperHeight;
  for var I := Low(ReportPaperNames) to High(ReportPaperNames) do
    if SameText(ReportPaperNames[I], FPaper) then
    begin
      AWidth := Sizes[I, 0];
      AHeight := Sizes[I, 1];
    end;

  if FLandscape then
  begin
    var Swapped := AWidth;
    AWidth := AHeight;
    AHeight := Swapped;
  end;
end;

function TReportDocument.ContentWidth: Double;
begin
  var PageHeight: Double;
  GetPageSize(Result, PageHeight);
  Result := Result - FMarginLeft - FMarginRight;
end;

{ [amount|#,##0]: amount. Empty: there is none, or it is more than a name }
function OnlyFieldOf(const AText: string): string;
begin
  Result := '';
  try
    var Template := autofree TReportTextTemplate.Create(AText);
    for var Part in Template.Parts do
      if Part.Expression <> nil then
      begin
        var Names := autofree TStringList.Create;
        Part.Expression.Root.CollectNames(Names);
        if Names.Count > 0 then
          Exit(Names[0].Substring(Names[0].LastIndexOf('.') + 1));
      end;
  except
    on Error: EReportExpression do
      Result := '';
  end;
end;

function ReportSignedName(AItem: TReportTextItem): string;
begin
  if (AItem.SignAs <> '') or not AItem.Signed then
    Exit(AItem.SignAs);
  Result := OnlyFieldOf(AItem.Text);
  if Result = '' then
    Result := if AItem.Name <> '' then AItem.Name else AItem.TypeName;
end;

function ReportSignedName(ACell: TReportTableCell; ARow: TReportTableRow): string;
begin
  if (ACell.SignAs <> '') or not ACell.Signed then
    Exit(ACell.SignAs);

  { its caption, without the spaces that stretch it }
  Result := '';
  var Place := ARow.Cells.IndexOf(ACell);
  if (Place > 0) and not ReportTextHasField(ARow.Cells[Place - 1].Text) then
    Result := ARow.Cells[Place - 1].Text.Replace(' ', '').Replace(#13, '').Replace(#10, '').TrimRight([':', '：']);
  if Result = '' then
    Result := OnlyFieldOf(ACell.Text);
  if Result = '' then
    Result := Format('%d', [Place + 1]);
end;

procedure TReportDocument.VisitSigned(const AVisit: TProc<string, string>);
begin
  VisitBands(
    procedure(ABand: TReportBand)
    begin
      for var Item in ABand.Items do
        if Item is TReportTextItem then
        begin
          var SignedName := ReportSignedName(TReportTextItem(Item));
          if SignedName <> '' then
            AVisit(SignedName, TReportTextItem(Item).Text);
        end
        else if Item is TReportTableItem then
          for var Row in TReportTableItem(Item).Rows do
            for var Cell in Row.Cells do
            begin
              var SignedName := ReportSignedName(Cell, Row);
              if SignedName <> '' then
                AVisit(SignedName, Cell.Text);
              for var Inside in Cell.EveryItem do
                if (Inside is TReportTextItem) and (ReportSignedName(TReportTextItem(Inside)) <> '') then
                  AVisit(ReportSignedName(TReportTextItem(Inside)), TReportTextItem(Inside).Text);
            end;
    end);
end;

function TReportDocument.FindStyle(const AStyleName: string): TReportStyle;
begin
  if AStyleName <> '' then
    for var Style in FStyles do
      if SameText(Style.Name, AStyleName) then
        Exit(Style);
  Result := nil;
end;

function TReportDocument.AddBand(AKind: TReportBandKind): TReportBand;
begin
  Result := TReportBand.Create;
  Result.Kind := AKind;
  FBands.Add(Result);
end;

procedure TReportDocument.VisitBands(const AVisit: TProc<TReportBand>);

  procedure Walk(ABands: TObjectList<TReportBand>);
  begin
    for var Band in ABands do
    begin
      AVisit(Band);
      Walk(Band.Bands);
    end;
  end;

begin
  Walk(FBands);
end;

function TReportDocument.FormOf(const ASource: string; out AError: string): TReportDocument;
begin
  AError := '';
  var Key := LowerCase(ASource);
  if FForms.TryGetValue(Key, Result) then
    Exit;

  Result := TReportDocument.Create;
  try
    Result.OnLoadForm := FOnLoadForm;
    Result.ReadsFiles := FReadsFiles;
    Result.BaseFolder := FBaseFolder;
    var Text: string;
    if Assigned(FOnLoadForm) and FOnLoadForm(ASource, Text) then
      Result.LoadFromText(Text)
    else if not FReadsFiles then
      raise EReportTemplate.Create(SRes(@SReportNoFiles))
    else
      Result.LoadFromFile(TPath.Combine(FBaseFolder, ASource));
  except
    on Error: Exception do
    begin
      AError := SRes(@SReportFormNotRead, [ASource, Error.Message]);
      FreeAndNil(Result);
      Exit;
    end;
  end;
  FForms.Add(Key, Result);
end;

function TReportDocument.FormBand(AItem: TReportFormItem; out AForm: TReportDocument; out AError: string): TReportBand;
begin
  Result := nil;
  AForm := nil;
  if AItem.Source = '' then
  begin
    AError := SRes(@SReportFormNoSource);
    Exit;
  end;

  AForm := FormOf(AItem.Source, AError);
  if AForm = nil then
    Exit;

  var Found: TReportBand := nil;
  var Wanted := AItem.Band;
  AForm.VisitBands(
    procedure(ABand: TReportBand)
    begin
      if (Found = nil) and ((Wanted = '') or SameText(ABand.Name, Wanted)) then
        Found := ABand;
    end);
  Result := Found;
  if Result = nil then
    AError := SRes(@SReportFormNoBand, [AItem.Source, AItem.Band]);
end;

function TReportDocument.UniqueName(const APrefix: string): string;
begin
  var Taken := TStringList.Create;
  try
    VisitBands(
      procedure(ABand: TReportBand)
      begin
        Taken.Add(ABand.Name);
        for var Item in ABand.EveryItem do
          Taken.Add(Item.Name);
      end);
    for var Parameter in FParameters do
      Taken.Add(Parameter.Name);
    for var Connection in FConnections do
      Taken.Add(Connection.Name);
    for var Query in FQueries do
      Taken.Add(Query.Name);
    for var Layout in FDialogs do
    begin
      Taken.Add(Layout.Name);
      for var Control in Layout.Controls do
        Taken.Add(Control.Name);
    end;
    var Number := 0;
    repeat
      Inc(Number);
      Result := APrefix + IntToStr(Number);
    until Taken.IndexOf(Result) < 0;
  finally
    Taken.Free;
  end;
end;

{ the names of an expression against the data's }
procedure CheckNames(ANames: TStrings; ADocument: TReportDocument; AData: TReportData; const APlace: string;
  AIssues: TReportIssues);
begin
  for var NameText in ANames do
  begin
    var Known := AData.Values.ContainsKey(LowerCase(NameText)) or (AData.FindTable(NameText) <> nil);
    for var SystemName in ReportSystemNames do
      Known := Known or SameText(SystemName, NameText);
    for var Parameter in ADocument.Parameters do
      Known := Known or SameText(Parameter.Name, NameText);
    for var Table in AData.Tables do
    begin
      Known := Known or (Table.ColumnOf(NameText) >= 0);
      { orders.items.qty: every split into a table and a column }
      for var I := 1 to Length(NameText) do
        if (NameText[I] = '.') and not Known then
        begin
          var TableName := Copy(NameText, 1, I - 1);
          Known := (SameText(Table.Caption, TableName) or Table.Caption.EndsWith('.' + TableName, True)) and
            (Table.ColumnOf(Copy(NameText, I + 1, MaxInt)) >= 0);
        end;
    end;
    if not Known then
      AIssues.Report(APlace, SRes(@SReportUnknownField, [NameText]));
  end;
end;

{ What a script says of the report by name: value("SUM(amount)"), row.amount, row["unit price"], params.closing. A name
  that is put together, or a row and params of the script's own, is not looked at }
type
  TScriptNameKind = (snValue, snRow, snParams);
  TScriptName = record
    Kind: TScriptNameKind;
    Name: string;
    Line: Integer;
  end;

function ScriptNames(const ASource: string): TArray<TScriptName>;
const
  Words: array[TScriptNameKind] of string = ('value', 'row', 'params');
begin
  Result := nil;
  var Own: set of TScriptNameKind := [];
  var Line := 1;
  var Position := 1;
  var Before: Char := #0;

  var IsLetter :=
    function(AChar: Char): Boolean
    begin
      Result := CharInSet(AChar, ['A'..'Z', 'a'..'z', '0'..'9', '_', '$']) or (AChar > #127);
    end;
  var CharAt :=
    function(APlace: Integer): Char
    begin
      Result := if (APlace >= 1) and (APlace <= Length(ASource)) then ASource[APlace] else #0;
    end;
  var AfterBlanks :=
    function(APlace: Integer): Integer
    begin
      while CharInSet(CharAt(APlace), [' ', #9]) do
        Inc(APlace);
      Result := APlace;
    end;
  { behind the closing quote; 0: not closed. AText: what is between }
  var EndOfText :=
    function(APlace: Integer; out AText: string): Integer
    begin
      AText := '';
      var Quote := ASource[APlace];
      Inc(APlace);
      while (APlace <= Length(ASource)) and (ASource[APlace] <> Quote) do
      begin
        if ASource[APlace] = '\' then
          Inc(APlace);
        AText := AText + CharAt(APlace);
        Inc(APlace);
      end;
      Result := if APlace <= Length(ASource) then APlace + 1 else 0;
    end;

  while Position <= Length(ASource) do
  begin
    var Letter := ASource[Position];
    if Letter = #10 then
      Inc(Line);
    if (Letter = '/') and (CharAt(Position + 1) = '/') then
    begin
      while (Position <= Length(ASource)) and (ASource[Position] <> #10) do
        Inc(Position);
      Continue;
    end;
    if (Letter = '/') and (CharAt(Position + 1) = '*') then
    begin
      var Closing := PosEx('*/', ASource, Position + 2);
      if Closing = 0 then
        Break;
      for var I := Position to Closing do
        if ASource[I] = #10 then
          Inc(Line);
      Position := Closing + 2;
      Continue;
    end;
    if CharInSet(Letter, ['"', '''', '`']) then
    begin
      var Ignored: string;
      var Behind := EndOfText(Position, Ignored);
      if Behind = 0 then
        Break;
      for var I := Position to Behind - 1 do
        if ASource[I] = #10 then
          Inc(Line);
      Position := Behind;
      Before := Letter;
      Continue;
    end;

    if IsLetter(Letter) then
    begin
      var Start := Position;
      while IsLetter(CharAt(Position)) do
        Inc(Position);
      var Word := Copy(ASource, Start, Position - Start);
      if Before <> '.' then
        for var Kind := Low(TScriptNameKind) to High(TScriptNameKind) do
          if Word = Words[Kind] then
          begin
            var Found: TScriptName;
            Found.Kind := Kind;
            Found.Name := '';
            Found.Line := Line;
            var Next := AfterBlanks(Position);
            if (Kind <> snValue) and (CharAt(Next) = '.') then
            begin
              var First := Next + 1;
              var Last := First;
              while IsLetter(CharAt(Last)) do
                Inc(Last);
              Found.Name := Copy(ASource, First, Last - First);
            end
            else if CharAt(Next) = (if Kind = snValue then '(' else '[') then
            begin
              Next := AfterBlanks(Next + 1);
              if CharInSet(CharAt(Next), ['"', '''']) then
              begin
                var Behind := EndOfText(Next, Found.Name);
                if (Behind = 0) or (CharAt(AfterBlanks(Behind)) <> (if Kind = snValue then ')' else ']')) then
                  Found.Name := '';
              end;
            end
            else
              Include(Own, Kind);
            if Found.Name <> '' then
              Result := Result + [Found];
          end;
      Before := 'a';
      Continue;
    end;

    if not CharInSet(Letter, [' ', #9, #10, #13]) then
      Before := Letter;
    Inc(Position);
  end;

  for var I := High(Result) downto 0 do
    if Result[I].Kind in Own then
      Delete(Result, I, 1);
end;

procedure TReportDocument.RelateTables(AData: TReportData; ADesigning: Boolean);
begin
  for var Query in FQueries do
  begin
    var Detail := AData.FindTable(Query.Name);
    if Detail = nil then
      Continue;
    Detail.Unrelate;
    var Master := if Trim(Query.Master) = '' then nil else AData.FindTable(Trim(Query.Master));
    if (Master = nil) or (Master = Detail) then
      Continue;
    var Problem: string;
    if not Detail.Relate(Master, Query.Link, Problem) and not ADesigning then
      raise EReportTemplate.Create(Query.Name + '.link: ' + SRes(@SReportLinkColumn, [Problem]));
  end;
end;

function TReportDocument.IsDetailOf(const ATable, AMaster: string; AData: TReportData): Boolean;
begin
  if (Trim(ATable) = '') or (Trim(AMaster) = '') then
    Exit(False);
  var Query := FindQuery(ATable);
  if (Query <> nil) and SameText(Trim(Query.Master), Trim(AMaster)) then
    Exit(True);
  if AData = nil then
    Exit(ATable.StartsWith(AMaster + '.', True));
  var Detail := AData.FindTable(ATable);
  Result := (Detail <> nil) and (Detail.Parent <> nil) and (Detail.Parent = AData.FindTable(AMaster));
end;

procedure TReportDocument.CheckHandler(const AHandler, APlace: string; AIssues: TReportIssues);
begin
  var Named := Trim(AHandler);
  if Named = '' then
    Exit;
  { of a script that does not load only this is known: the name is nowhere in it }
  var IsThere := if FProbe <> nil then FProbe.HasFunction(Named) else FScript.Text.Contains(Named);
  if not IsThere then
    AIssues.Report(APlace, SRes(@SReportUnknownHandler, [Named]));
end;

{ the script loads, and the report has what it names. FProbe stays for the bands' expressions }
procedure TReportDocument.CheckScript(AData: TReportData; AIssues: TReportIssues);
begin
  if Trim(FScript.Text) <> '' then
    if not Assigned(ReportScriptProbeFactory) then
      AIssues.Report('script', SRes(@SReportScriptNotChecked), True)
    else
    begin
      var Problem: string;
      var Line: Integer;
      FProbe := ReportScriptProbeFactory(FScript.Text, Problem, Line);
      if FProbe = nil then
        AIssues.Report(if Line > 0 then SysUtils.Format('script:%d', [Line]) else 'script', Problem);
    end;

  CheckHandler(FOnStart, 'report.onStart', AIssues);
  CheckHandler(FOnStartPage, 'report.onStartPage', AIssues);
  for var I := 0 to FQueries.Count - 1 do
    CheckHandler(FQueries[I].OnBeforeQuery, SysUtils.Format('queries[%d].onBeforeQuery', [I]), AIssues);
  for var I := 0 to FDialogs.Count - 1 do
  begin
    var DialogPlace := if FDialogs.Count = 1 then 'dialog' else SysUtils.Format('dialogs[%d]', [I]);
    CheckHandler(FDialogs[I].OnShow, DialogPlace + '.onShow', AIssues);
    CheckHandler(FDialogs[I].OnAccept, DialogPlace + '.onAccept', AIssues);
    for var J := 0 to FDialogs[I].Controls.Count - 1 do
    begin
      var Control := FDialogs[I].Controls[J];
      CheckHandler(Control.OnChange, SysUtils.Format('%s.controls[%d].onChange', [DialogPlace, J]), AIssues);
      CheckHandler(Control.OnClick, SysUtils.Format('%s.controls[%d].onClick', [DialogPlace, J]), AIssues);
    end;
  end;

  if FProbe = nil then
    Exit;
  for var Named in ScriptNames(FScript.Text) do
  begin
    var Place := SysUtils.Format('script:%d', [Named.Line]);
    case Named.Kind of
      snValue:
        try
          var Expression := TReportExpression.Create(Named.Name);
          var Names := TStringList.Create;
          try
            Expression.Root.CheckCalls(FProbe.HasFunction);
            Expression.Root.CollectNames(Names);
            if AData <> nil then
              CheckNames(Names, Self, AData, Place, AIssues);
          finally
            Names.Free;
            Expression.Free;
          end;
        except
          on Error: EReportExpression do
            AIssues.Report(Place, Error.Message);
        end;
      { which row it is depends on the band: a field no table has is wrong in any }
      snRow:
        if AData <> nil then
        begin
          var IsKnown := Pos('.', Named.Name) > 0;
          for var Table in AData.Tables do
            IsKnown := IsKnown or (Table.ColumnOf(Named.Name) >= 0);
          if not IsKnown then
            AIssues.Report(Place, SRes(@SReportUnknownField, [Named.Name]), True);
        end;
      snParams:
        if (FindParameter(Named.Name) = nil) and
          not ((AData <> nil) and AData.Values.ContainsKey(LowerCase(Named.Name))) then
          AIssues.Report(Place, SRes(@SReportUnknownParameter, [Named.Name]), True);
    end;
  end;
end;

procedure TReportDocument.CheckBands(ABands: TObjectList<TReportBand>; const APlace: string; AData: TReportData;
  AIssues: TReportIssues);

  procedure CheckExpression(const AText, APlaceOf: string);
  begin
    if AText = '' then
      Exit;
    try
      var Expression := TReportExpression.Create(AText);
      var Names := TStringList.Create;
      try
        { a script that does not load is an error of its own }
        if FProbe <> nil then
          Expression.Root.CheckCalls(FProbe.HasFunction)
        else if Trim(FScript.Text) = '' then
          Expression.Root.CheckCalls;
        if AData <> nil then
        begin
          Expression.Root.CollectNames(Names);
          CheckNames(Names, Self, AData, APlaceOf, AIssues);
        end;
      finally
        Names.Free;
        Expression.Free;
      end;
    except
      on Error: EReportExpression do
        AIssues.Report(APlaceOf, Error.Message);
    end;
  end;

  procedure CheckText(const AText, APlaceOf: string);
  begin
    try
      var Template := TReportTextTemplate.Create(AText);
      var Names := TStringList.Create;
      try
        for var Part in Template.Parts do
          if Part.Expression <> nil then
            if FProbe <> nil then
              Part.Expression.Root.CheckCalls(FProbe.HasFunction)
            else if Trim(FScript.Text) = '' then
              Part.Expression.Root.CheckCalls;
        if AData <> nil then
          for var Part in Template.Parts do
            if Part.Expression <> nil then
            begin
              Names.Clear;
              Part.Expression.Root.CollectNames(Names);
              CheckNames(Names, Self, AData, APlaceOf, AIssues);
            end;
      finally
        Names.Free;
        Template.Free;
      end;
    except
      on Error: EReportExpression do
        AIssues.Report(APlaceOf, Error.Message);
    end;
  end;

  procedure CheckColor(const AText, APlaceOf: string);
  begin
    var Ignored: TReportColor;
    if not TryReportColor(AText, 0, Ignored) then
      AIssues.Report(APlaceOf, SRes(@SReportBadColor, [AText]));
  end;

  procedure CheckColors(ALook: TReportStyle; const APlaceOf: string);
  begin
    CheckColor(ALook.Color, APlaceOf + '.color');
    CheckColor(ALook.Fill, APlaceOf + '.fill');
    CheckColor(ALook.FrameColor, APlaceOf + '.frameColor');
  end;

  procedure CheckStyleName(const AStyleName, APlaceOf: string);
  begin
    if (AStyleName <> '') and (FindStyle(AStyleName) = nil) then
      AIssues.Report(APlaceOf + '.style', SRes(@SReportUnknownStyle, [AStyleName]));
  end;

  procedure CheckLink(const ALink, ATable, APlaceOf: string);
  begin
    if Trim(ALink) = '' then
      Exit;
    var Rows := if AData <> nil then AData.FindTable(ATable) else nil;
    for var Pair in ALink.Split([',']) do
    begin
      var Sides := Pair.Split(['=']);
      if Length(Sides) <> 2 then
      begin
        AIssues.Report(APlaceOf + '.link', SRes(@SReportBadLink, [Pair]));
        Continue;
      end;
      if (Rows <> nil) and (Rows.Columns.Count > 0) and (Rows.ColumnOf(Trim(Sides[0])) < 0) then
        AIssues.Report(APlaceOf + '.link', SRes(@SReportLinkColumn, [ATable + '.' + Trim(Sides[0])]));
      CheckExpression(Trim(Sides[1]), APlaceOf + '.link');
    end;
  end;

  procedure CheckChart(AChart: TReportChartItem; const APlaceOf: string);
  begin
    if AChart.Table = '' then
      AIssues.Report(APlaceOf + '.table', SRes(@SReportNoTable))
    else if (AData <> nil) and (AData.FindTable(AChart.Table) = nil) then
      AIssues.Report(APlaceOf + '.table', SRes(@SReportUnknownTable, [AChart.Table]));
    CheckLink(AChart.Link, AChart.Table, APlaceOf);
    CheckExpression(AChart.Filter, APlaceOf + '.filter');
    CheckExpression(AChart.Category, APlaceOf + '.category');
    CheckExpression(AChart.SeriesBy, APlaceOf + '.seriesBy');
    if AChart.Values.Count = 0 then
      AIssues.Report(APlaceOf + '.values', SRes(@SReportNoExpression));
    for var I := 0 to AChart.Values.Count - 1 do
    begin
      var Expression, Caption: string;
      TReportChartItem.SplitValue(AChart.Values[I], Expression, Caption);
      CheckExpression(Expression, SysUtils.Format('%s.values[%d]', [APlaceOf, I]));
    end;
    for var I := 0 to AChart.Colors.Count - 1 do
      CheckColor(AChart.Colors[I], SysUtils.Format('%s.colors[%d]', [APlaceOf, I]));
  end;

  procedure CheckConditions(AConditions: TStrings; const APlaceOf: string);
  begin
    for var I := 0 to AConditions.Count - 1 do
    begin
      var ConditionPlace := SysUtils.Format('%s.conditions[%d]', [APlaceOf, I]);
      var Condition: string;
      var Look := TReportStyle.Create;
      try
        if SplitReportCondition(AConditions[I], Condition, Look) then
          CheckExpression(Condition, ConditionPlace)
        else
          AIssues.Report(ConditionPlace, SRes(@SReportBadCondition, [AConditions[I]]));
      finally
        Look.Free;
      end;
    end;
  end;

  { what is of an image, a barcode, a check box and a seal, on a band or in a cell }
  procedure CheckSmallItem(AItem: TReportItem; const APlaceOf: string);
  begin
    if AItem is TReportStampItem then
    begin
      CheckText(TReportStampItem(AItem).Text, APlaceOf + '.text');
      CheckText(TReportStampItem(AItem).Title, APlaceOf + '.title');
      CheckExpression(TReportStampItem(AItem).Value, APlaceOf + '.value');
    end
    else if AItem is TReportBarcodeItem then
      CheckText(TReportBarcodeItem(AItem).Text, APlaceOf + '.text')
    else if AItem is TReportImageItem then
      CheckExpression(TReportImageItem(AItem).Value, APlaceOf + '.value')
    else if AItem is TReportCheckItem then
      CheckExpression(TReportCheckItem(AItem).Value, APlaceOf + '.value');
  end;

  { ARoom: how wide it is; 0: a background, which may stick out }
  procedure CheckItems(ABand: TReportBand; const APlaceOf: string; ARoom: Double); forward;

  procedure CheckTable(ATable: TReportTableItem; const APlaceOf: string);
  begin
    if (ATable.Columns.Count = 0) or (ATable.Rows.Count = 0) then
      AIssues.Report(APlaceOf, SRes(@SReportTableEmpty));
    var Extra: Integer;
    ATable.Places(Extra);
    if Extra > 0 then
      AIssues.Report(APlaceOf + '.rows', SRes(@SReportTableCells));
    if (ATable.Table <> '') and (AData <> nil) and (AData.FindTable(ATable.Table) = nil) then
      AIssues.Report(APlaceOf + '.table', SRes(@SReportUnknownTable, [ATable.Table]));
    CheckExpression(ATable.Filter, APlaceOf + '.filter');
    for var I := 0 to ATable.Groups.Count - 1 do
      CheckExpression(ATable.Groups[I], SysUtils.Format('%s.groups[%d]', [APlaceOf, I]));
    CheckLink(ATable.Link, ATable.Table, APlaceOf);
    CheckColor(ATable.AlternateFill, APlaceOf + '.alternateFill');
    CheckExpression(ATable.RowBy, APlaceOf + '.rowBy');
    if (Trim(ATable.RowBy) <> '') and (ATable.Table = '') then
      AIssues.Report(APlaceOf + '.rowBy', SRes(@SReportRowsWanted));
    { those that repeat stand together }
    var Repeated := -1;
    for var I := 0 to ATable.Columns.Count - 1 do
    begin
      if Trim(ATable.Columns[I].RepeatBy) = '' then
        Continue;
      if (Repeated >= 0) and ((Repeated <> I - 1) or
        not SameText(Trim(ATable.Columns[I].RepeatBy), Trim(ATable.Columns[Repeated].RepeatBy))) then
        AIssues.Report(SysUtils.Format('%s.columns[%d].repeatBy', [APlaceOf, I]), SRes(@SReportRepeatApart));
      if Repeated < 0 then
        if ATable.Table = '' then
          AIssues.Report(SysUtils.Format('%s.columns[%d].repeatBy', [APlaceOf, I]), SRes(@SReportRowsWanted))
        else if Trim(ATable.RowBy) = '' then
          AIssues.Report(APlaceOf + '.rowBy', SRes(@SReportRowByWanted));
      Repeated := I;
    end;
    for var I := 0 to ATable.Columns.Count - 1 do
    begin
      var ColumnPlace := SysUtils.Format('%s.columns[%d]', [APlaceOf, I]);
      CheckColors(ATable.Columns[I], ColumnPlace);
      CheckStyleName(ATable.Columns[I].Style, ColumnPlace);
      CheckExpression(ATable.Columns[I].VisibleIf, ColumnPlace + '.visibleIf');
      CheckExpression(ATable.Columns[I].RepeatBy, ColumnPlace + '.repeatBy');
      CheckExpression(ATable.Columns[I].RepeatSort, ColumnPlace + '.repeatSort');
    end;

    for var I := 0 to ATable.Rows.Count - 1 do
    begin
      var Row := ATable.Rows[I];
      var RowPlace := SysUtils.Format('%s.rows[%d]', [APlaceOf, I]);
      if (I > 0) and (Row.Kind < ATable.Rows[I - 1].Kind) then
        AIssues.Report(RowPlace + '.kind', SRes(@SReportTableRows));
      if (Row.Kind in [rkGroupHeader, rkGroupFooter]) and ((Row.Group < 1) or (Row.Group > ATable.Groups.Count)) then
        AIssues.Report(RowPlace + '.group', SRes(@SReportTableGroup, [Row.Group]));
      CheckColors(Row, RowPlace);
      CheckExpression(Row.VisibleIf, RowPlace + '.visibleIf');
      for var J := 0 to Row.Cells.Count - 1 do
      begin
        var Cell := Row.Cells[J];
        var CellPlace := SysUtils.Format('%s.cells[%d]', [RowPlace, J]);
        CheckColors(Cell, CellPlace);
        CheckText(Cell.Text, CellPlace + '.text');
        CheckHandler(Cell.OnBeforePrint, CellPlace + '.onBeforePrint', AIssues);
        if Cell.Html then
          for var Tag in ReportHtmlUnknownTags(Cell.Text) do
            AIssues.Report(CellPlace + '.text', SysUtils.Format(SRes(@SReportUnknownTag), [Tag]), True);
        CheckText(Cell.Target, CellPlace + '.target');
        CheckExpression(Cell.MergeBy, CellPlace + '.mergeBy');
        for var K := 0 to Cell.Borders.Count - 1 do
        begin
          var Sides: TReportSides;
          var LineStyle := lsSolid;
          var LineWidth: Double := 0;
          var LineColor: TReportColor := 0;
          if not ParseReportBorder(Cell.Borders[K], Sides, LineStyle, LineWidth, LineColor) then
            AIssues.Report(SysUtils.Format('%s.borders[%d]', [CellPlace, K]), SRes(@SReportBadBorder, [Cell.Borders[K]]));
        end;
        CheckStyleName(Cell.Style, CellPlace);
        CheckConditions(Cell.Conditions, CellPlace);
        if Cell.Item <> nil then
        begin
          CheckColors(Cell.Item, CellPlace + '.item');
          CheckExpression(Cell.Item.VisibleIf, CellPlace + '.item.visibleIf');
          CheckHandler(Cell.Item.OnBeforePrint, CellPlace + '.item.onBeforePrint', AIssues);
          CheckSmallItem(Cell.Item, CellPlace + '.item');
        end;
        var Spot: TReportCellPlace;
        if (Length(Cell.EveryItem) > Ord(Cell.Item <> nil)) and ATable.PlaceOf(Cell, Spot) then
        begin
          var Edges := ATable.ColumnEdges;
          CheckItems(Cell.Content, CellPlace, Edges[Spot.Column + Spot.ColumnSpan] - Edges[Spot.Column]);
        end;
      end;
    end;
  end;

  procedure CheckItems(ABand: TReportBand; const APlaceOf: string; ARoom: Double);
  begin
  for var J := 0 to ABand.Items.Count - 1 do
  begin
    var Item := ABand.Items[J];
    var ItemPlace := SysUtils.Format('%s.items[%d]', [APlaceOf, J]);
    CheckExpression(Item.VisibleIf, ItemPlace + '.visibleIf');
    CheckHandler(Item.OnBeforePrint, ItemPlace + '.onBeforePrint', AIssues);
    CheckText(Item.Target, ItemPlace + '.target');
    CheckColors(Item, ItemPlace);
    if (ARoom > 0) and ((Item.Left < -0.01) or (Item.Left + Item.Width > ARoom + 0.01)) then
      AIssues.Report(ItemPlace, SRes(@SReportOutside), True);

    if Item is TReportTextItem then
    begin
      var TextItem := TReportTextItem(Item);
      CheckText(TextItem.Text, ItemPlace + '.text');
      CheckStyleName(TextItem.Style, ItemPlace);
      CheckConditions(TextItem.Conditions, ItemPlace);
      if Item is TReportHtmlItem then
        for var Tag in ReportHtmlUnknownTags(TextItem.Text) do
          AIssues.Report(ItemPlace + '.text', SysUtils.Format(SRes(@SReportUnknownTag), [Tag]), True);
    end
    else if Item is TReportStampItem then
    begin
      var Stamp := TReportStampItem(Item);
      CheckSmallItem(Stamp, ItemPlace);
      var Found := Stamp.Over = '';
      for var Other in ABand.Items do
        Found := Found or (Other is TReportTextItem) and SameText(Other.Name, Stamp.Over);
      if not Found then
        AIssues.Report(ItemPlace + '.over', SRes(@SReportNoOver, [Stamp.Over]));
    end
    else if (Item is TReportBarcodeItem) or (Item is TReportImageItem) or (Item is TReportCheckItem) then
      CheckSmallItem(Item, ItemPlace)
    else if Item is TReportCrossTabItem then
    begin
      var CrossTab := TReportCrossTabItem(Item);
      if (AData <> nil) and (AData.FindTable(CrossTab.Table) = nil) then
        AIssues.Report(ItemPlace + '.table', SRes(@SReportUnknownTable, [CrossTab.Table]));
      for var Field in CrossTab.RowFields do
        CheckExpression(Field, ItemPlace + '.rowFields');
      for var Field in CrossTab.ColumnFields do
        CheckExpression(Field, ItemPlace + '.columnFields');
      CheckExpression(CrossTab.Value, ItemPlace + '.value');
      CheckHandler(CrossTab.OnCellPrint, ItemPlace + '.onCellPrint', AIssues);
      CheckExpression(CrossTab.Filter, ItemPlace + '.filter');
      CheckLink(CrossTab.Link, CrossTab.Table, ItemPlace);
    end
    else if Item is TReportTableItem then
      CheckTable(TReportTableItem(Item), ItemPlace)
    else if Item is TReportChartItem then
      CheckChart(TReportChartItem(Item), ItemPlace)
    else if Item is TReportFormItem then
    begin
      var FormItem := TReportFormItem(Item);
      var Form: TReportDocument;
      var Problem: string;
      if FormBand(FormItem, Form, Problem) = nil then
        AIssues.Report(ItemPlace + (if Form = nil then '.source' else '.band'), Problem);
      for var Line in FormItem.Values do
      begin
        var ValueName, ValueExpression: string;
        if TReportFormItem.SplitValue(Line, ValueName, ValueExpression) then
          CheckExpression(ValueExpression, ItemPlace + '.values')
        else
          AIssues.Report(ItemPlace + '.values', SRes(@SReportFormBadValue, [Line]));
      end;
    end;
  end;
  end;

begin
  var Room := ContentWidth;
  for var I := 0 to ABands.Count - 1 do
  begin
    var Band := ABands[I];
    var Place := SysUtils.Format('%sbands[%d]', [if APlace = '' then '' else APlace + '.', I]);

    { what stands where: rows' bands inside a data band, the page's outside }
    var Inside := Band.Parent <> nil;
    if (Band.Kind in [rbDataHeader, rbDataFooter, rbGroupHeader, rbGroupFooter]) and not Inside or
      (Band.Kind in [rbTitle, rbPageHeader, rbPageFooter, rbSummary, rbBackground]) and Inside or
      Inside and (Band.Parent.Kind <> rbData) then
      AIssues.Report(Place, SRes(@SReportBandPlace, [BandKindName(Band.Kind)]));

    if Band.Kind = rbData then
    begin
      if Band.Table = '' then
        AIssues.Report(Place + '.table', SRes(@SReportNoTable))
      else if (AData <> nil) and (AData.FindTable(Band.Table) = nil) then
        AIssues.Report(Place + '.table', SRes(@SReportUnknownTable, [Band.Table]));
    end;
    if (Band.Kind = rbGroupHeader) and (Band.Expression = '') then
      AIssues.Report(Place + '.expression', SRes(@SReportNoExpression));
    if (Band.Kind = rbGroupFooter) and Inside then
    begin
      var Found := False;
      for var Sibling in ABands do
        Found := Found or (Sibling.Kind = rbGroupHeader) and ((Band.Group = '') or SameText(Sibling.Name, Band.Group));
      if not Found then
        AIssues.Report(Place + '.group', SRes(@SReportNoGroup));
    end;
    CheckLink(Band.Link, Band.Table, Place);
    if (Band.ColumnOrder = coDown) and ((Band.Kind <> rbData) or Inside) then
      AIssues.Report(Place + '.columnOrder', SRes(@SReportColumnsDown));
    { every row under every row: hardly ever what is wanted. Without the data only a query is known not to be nested }
    if (Band.Kind = rbData) and Inside and ((FindQuery(Band.Table) <> nil) or
      (AData <> nil) and (AData.FindTable(Band.Table) <> nil)) and (Trim(Band.Link) = '') and (Trim(Band.Filter) = '') then
    begin
      var IsTied := False;
      var Above := Band.Parent;
      while Above <> nil do
      begin
        IsTied := IsTied or IsDetailOf(Band.Table, Above.Table, AData);
        Above := Above.Parent;
      end;
      if not IsTied then
        AIssues.Report(Place + '.link', SRes(@SReportNoLink, [Band.Table, Band.Parent.Table]), True);
    end;

    CheckExpression(Band.Expression, Place + '.expression');
    CheckExpression(Band.VisibleIf, Place + '.visibleIf');
    CheckText(Band.Outline, Place + '.outline');
    if (Band = FBands[0]) and (FSerialCode <> ecNone) then
      CheckText(FSerialNumber, 'report.serialNumber');
    CheckExpression(Band.Filter, Place + '.filter');
    CheckColor(Band.Fill, Place + '.fill');
    CheckColor(Band.AlternateFill, Place + '.alternateFill');
    CheckHandler(Band.OnBeforePrint, Place + '.onBeforePrint', AIssues);
    CheckHandler(Band.OnAfterPrint, Place + '.onAfterPrint', AIssues);

    var BandRoom := if Band.ColumnCount > 1 then (Room - (Band.ColumnCount - 1) * Band.ColumnGap) / Band.ColumnCount
      else Room;
    CheckItems(Band, Place, if Band.Kind = rbBackground then 0 else BandRoom);

    CheckBands(Band.Bands, Place, AData, AIssues);
  end;
end;

procedure TReportDocument.Validate(AIssues: TReportIssues; AData: TReportData);
begin
  var KnownPaper := SameText(FPaper, 'custom');
  for var PaperName in ReportPaperNames do
    KnownPaper := KnownPaper or SameText(PaperName, FPaper);
  if not KnownPaper then
    AIssues.Report('report.paper', SRes(@SReportUnknownPaper, [FPaper]));

  var PageWidth, PageHeight: Double;
  GetPageSize(PageWidth, PageHeight);
  if (PageWidth - FMarginLeft - FMarginRight < 1) or (PageHeight - FMarginTop - FMarginBottom < 1) then
    AIssues.Report('report', SRes(@SReportMargins));

  var HasSigned := False;
  VisitSigned(
    procedure(AName, AText: string)
    begin
      HasSigned := True;
    end);
  { another template's items count too: they are seen when it prints }
  var HasForms := False;
  VisitBands(
    procedure(ABand: TReportBand)
    begin
      for var Item in ABand.Items do
        HasForms := HasForms or (Item is TReportFormItem);
    end);
  if (FSignatureCode <> scNone) and not HasSigned and not HasForms then
    AIssues.Report('report.signatureCode', SRes(@SReportNothingSigned), True);
  if (FSignatureCode = scNone) and HasSigned then
    AIssues.Report('report.signatureCode', SRes(@SReportNoSignatureCode), True);
  if (FSerialCode <> ecNone) and (Trim(FSerialNumber) = '') then
    AIssues.Report('report.serialNumber', SRes(@SReportNoSerialNumber));

  var Names := TStringList.Create;
  try
    Names.CaseSensitive := False;
    VisitBands(
      procedure(ABand: TReportBand)
      begin
        if ABand.Name <> '' then
        begin
          if Names.IndexOf(ABand.Name) >= 0 then
            AIssues.Report('', SRes(@SReportDuplicate, [ABand.Name]));
          Names.Add(ABand.Name);
        end;
        for var Item in ABand.EveryItem do
          if Item.Name <> '' then
          begin
            if Names.IndexOf(Item.Name) >= 0 then
              AIssues.Report('', SRes(@SReportDuplicate, [Item.Name]), True);
            Names.Add(Item.Name);
          end;
      end);
  finally
    Names.Free;
  end;

  for var I := 0 to FParameters.Count - 1 do
  begin
    var Parameter := FParameters[I];
    var ParameterPlace := SysUtils.Format('parameters[%d]', [I]);
    if Parameter.Kind <> pkChoice then
      Continue;
    if (Parameter.Choices.Count = 0) and ((Parameter.Table = '') or (Parameter.ValueField = '')) then
      AIssues.Report(ParameterPlace, SRes(@SReportParamNoChoices));
    if (AData = nil) or (Parameter.Table = '') then
      Continue;
    var Rows := AData.FindTable(Parameter.Table);
    if Rows = nil then
      AIssues.Report(ParameterPlace + '.table', SRes(@SReportUnknownTable, [Parameter.Table]))
    else
    begin
      if Rows.ColumnOf(Parameter.ValueField) < 0 then
        AIssues.Report(ParameterPlace + '.valueField', SRes(@SReportUnknownField, [Parameter.ValueField]));
      if (Parameter.CaptionField <> '') and (Rows.ColumnOf(Parameter.CaptionField) < 0) then
        AIssues.Report(ParameterPlace + '.captionField', SRes(@SReportUnknownField, [Parameter.CaptionField]));
    end;
  end;

  { the data module }
  for var I := 0 to FConnections.Count - 1 do
  begin
    var Connection := FConnections[I];
    var ConnectionPlace := SysUtils.Format('connections[%d]', [I]);
    if Connection.Name = '' then
      AIssues.Report(ConnectionPlace, SRes(@SReportNoName))
    else if FindConnection(Connection.Name) <> Connection then
      AIssues.Report(ConnectionPlace, SRes(@SReportDuplicate, [Connection.Name]));
    if not Connection.OnServer and (Connection.Kind = rcRest) and (Trim(Connection.BaseUrl) = '') then
      AIssues.Report(ConnectionPlace + '.baseUrl', SRes(@SReportNoBaseUrl));
    if not Connection.OnServer and (Connection.Kind = rcDatabase) and (Trim(Connection.Database) = '') and
      (Connection.Driver <> rdODBC) then
      AIssues.Report(ConnectionPlace + '.database', SRes(@SReportNoDatabase));
  end;

  for var I := 0 to FQueries.Count - 1 do
  begin
    var Query := FQueries[I];
    var QueryPlace := SysUtils.Format('queries[%d]', [I]);
    if Query.Name = '' then
      AIssues.Report(QueryPlace, SRes(@SReportNoName))
    else if FindQuery(Query.Name) <> Query then
      AIssues.Report(QueryPlace, SRes(@SReportDuplicate, [Query.Name]));

    var Connection := FindConnection(Query.Connection);
    if Connection = nil then
      AIssues.Report(QueryPlace + '.connection', SRes(@SReportUnknownConnection, [Query.Connection]))
    else if (Connection.Kind = rcDatabase) and (Trim(Query.Sql.Text) = '') then
      AIssues.Report(QueryPlace + '.sql', SRes(@SReportNoSql))
    else if Connection.Kind = rcDatabase then
      for var Wanted in Query.SqlParameters do
        if FindParameter(Wanted) = nil then
          AIssues.Report(QueryPlace + '.sql', SRes(@SReportUnknownParameter, [Wanted]));

    if Trim(Query.Master) = '' then
      Continue;
    if FindQuery(Query.Master) = nil then
      AIssues.Report(QueryPlace + '.master', SRes(@SReportUnknownMaster, [Query.Master]))
    else
    begin
      var Above := FindQuery(Query.Master);
      var Steps := 0;
      while (Above <> nil) and (Above <> Query) and (Steps < FQueries.Count) do
      begin
        Above := FindQuery(Above.Master);
        Inc(Steps);
      end;
      if Above = Query then
        AIssues.Report(QueryPlace + '.master', SRes(@SReportMasterCircle, [Query.Name]));
    end;
    if Trim(Query.Link) = '' then
      AIssues.Report(QueryPlace + '.link', SRes(@SReportMasterNoLink))
    else
      for var Pair in Query.Link.Split([',']) do
      begin
        var Sides := Pair.Split(['=']);
        if (Length(Sides) <> 2) or (Trim(Sides[0]) = '') or (Trim(Sides[1]) = '') then
          AIssues.Report(QueryPlace + '.link', SRes(@SReportBadLink, [Pair]))
        else
          for var J := 0 to 1 do
          begin
            var Side := if J = 0 then Query.Name else Query.Master;
            var Rows := if AData <> nil then AData.FindTable(Side) else nil;
            if (Rows <> nil) and (Rows.Columns.Count > 0) and (Rows.ColumnOf(Trim(Sides[J])) < 0) then
              AIssues.Report(QueryPlace + '.link', SRes(@SReportLinkColumn, [Side + '.' + Trim(Sides[J])]));
          end;
      end;
  end;

  { the dialogs: a parameter is asked once, whichever dialog asks it }
  var Designed := DesignedDialogs;
  var Asked := TStringList.Create;
  try
    Asked.CaseSensitive := False;
    for var I := 0 to High(Designed) do
      for var J := 0 to Designed[I].Controls.Count - 1 do
      begin
        var Control := Designed[I].Controls[J];
        var ControlPlace := if Length(Designed) = 1 then SysUtils.Format('dialog.controls[%d]', [J]) else
          SysUtils.Format('dialogs[%d].controls[%d]', [I, J]);
        if not Control.IsInput then
          Continue;
        if Control.Parameter = '' then
          AIssues.Report(ControlPlace + '.parameter', SRes(@SReportNoParameter))
        else if FindParameter(Control.Parameter) = nil then
          AIssues.Report(ControlPlace + '.parameter', SRes(@SReportUnknownParameter, [Control.Parameter]))
        else if Asked.IndexOf(Control.Parameter) >= 0 then
          AIssues.Report(ControlPlace + '.parameter', SRes(@SReportDuplicate, [Control.Parameter]), True)
        else
          Asked.Add(Control.Parameter);
      end;
  finally
    Asked.Free;
  end;

  try
    CheckScript(AData, AIssues);
    CheckBands(FBands, '', AData, AIssues);
  finally
    FreeAndNil(FProbe);
  end;
end;

{$REGION 'schema'}
function ReportXmlSchema: string;
var
  Lines: TStringList;
  { the enumerations met, to be written once each after the elements }
  Enums: TList<PTypeInfo>;

  function EnumTypeName(AType: PTypeInfo): string;
  begin
    { TReportHorzAlign -> horzAlign }
    var Plain := string(AType.Name);
    if Plain.StartsWith('TReport') then
      Plain := Copy(Plain, 8, MaxInt)
    else if Plain.StartsWith('T') then
      Plain := Copy(Plain, 2, MaxInt);
    Result := CamelCase(Plain);
    if not Enums.Contains(AType) then
      Enums.Add(AType);
  end;

  { the attributes and the children of lines that the classes' properties give, each name once }
  procedure Properties(const AClasses: array of TClass; const ASkip: array of string; AAttributes, AChildren: TStrings);
  begin
    for var Each in AClasses do
    begin
      var List: PPropList;
      var Count := GetPropList(PTypeInfo(Each.ClassInfo), List);
      try
        for var I := 0 to Count - 1 do
        begin
          var Prop := List[I];
          var Key := CamelCase(string(Prop.Name));
          var Skipped := Prop.SetProc = nil;
          for var Name in ASkip do
            Skipped := Skipped or (Name = Key);
          if Skipped or (AAttributes.IndexOfName(Key) >= 0) or (AChildren.IndexOf(Key) >= 0) then
            Continue;

          case Prop.PropType^.Kind of
            tkFloat: AAttributes.Add(Key + '=xs:decimal');
            tkInteger: AAttributes.Add(Key + '=xs:integer');
            tkBool: AAttributes.Add(Key + '=xs:boolean');
            tkEnumeration: AAttributes.Add(Key + '=' + EnumTypeName(Prop.PropType));
            tkClass: AChildren.Add(Key);
          else
            AAttributes.Add(Key + '=xs:string');
          end;
        end;
      finally
        FreeMem(List);
      end;
    end;
  end;

  { a complex type: AMore are attributes besides the properties' ("name=type"), ALists the lists of elements
    ("plural=typeOfEach"), AParts single elements ("name=type") }
  procedure ElementType(const ATypeName, ANote: string; const AClasses: array of TClass;
    const ASkip, AMore, ALists, AParts: array of string);
  begin
    var Attributes := TStringList.Create;
    var Children := TStringList.Create;
    try
      Properties(AClasses, ASkip, Attributes, Children);
      for var Extra in AMore do
        Attributes.Add(Extra);

      Lines.Add(SysUtils.Format('  <xs:complexType name="%s">', [ATypeName]));
      Lines.Add(SysUtils.Format('    <xs:annotation><xs:documentation>%s</xs:documentation></xs:annotation>', [ANote]));
      if Children.Count + Length(ALists) + Length(AParts) > 0 then
      begin
        { in any order, each once at most }
        Lines.Add('    <xs:all>');
        for var Part in AParts do
          Lines.Add(SysUtils.Format('      <xs:element name="%s" type="%s" minOccurs="0"/>',
            [Part.Split(['='])[0], Part.Split(['='])[1]]));
        for var List in ALists do
        begin
          var Plural := List.Split(['='])[0];
          { parameters -> parameter, queries -> query }
          var Singular := if Plural = 'queries' then 'query' else Copy(Plural, 1, Length(Plural) - 1);
          Lines.Add(SysUtils.Format('      <xs:element name="%s" minOccurs="0">', [Plural]));
          Lines.Add('        <xs:complexType><xs:sequence>');
          Lines.Add(SysUtils.Format('          <xs:element name="%s" type="%s" minOccurs="0" maxOccurs="unbounded"/>',
            [Singular, List.Split(['='])[1]]));
          Lines.Add('        </xs:sequence></xs:complexType>');
          Lines.Add('      </xs:element>');
        end;
        for var Child in Children do
          Lines.Add(SysUtils.Format('      <xs:element name="%s" type="xs:string" minOccurs="0"/>', [Child]));
        Lines.Add('    </xs:all>');
      end;
      for var I := 0 to Attributes.Count - 1 do
        Lines.Add(SysUtils.Format('    <xs:attribute name="%s" type="%s"/>',
          [Attributes.Names[I], Attributes.ValueFromIndex[I]]));
      Lines.Add('  </xs:complexType>');
    finally
      Children.Free;
      Attributes.Free;
    end;
  end;

begin
  Lines := TStringList.Create;
  Enums := TList<PTypeInfo>.Create;
  try
    Lines.Add('<?xml version="1.0" encoding="UTF-8"?>');
    Lines.Add(SysUtils.Format('<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns="%s" targetNamespace="%s" ' +
      'elementFormDefault="qualified" version="%d">', [ReportXmlNamespace, ReportXmlNamespace, ReportFormatVersion]));
    Lines.Add('  <xs:annotation><xs:documentation>A lumi report template: one document holds the meta information, ' +
      'the parameters, the data module (connections and queries), the dialog, the styles, the script, the bands and ' +
      'the sample data.</xs:documentation></xs:annotation>');
    Lines.Add('  <xs:element name="report" type="report"/>');

    ElementType('report', 'The template. version: the format''s.', [TReportDocument], ReportMetaNames,
      ['version=xs:integer'], ['parameters=parameter', 'connections=connection', 'queries=query', 'styles=style',
      'bands=band', 'dialogs=dialog'], ['meta=meta', 'dialog=dialog', 'sampleData=sampleData']);

    Lines.Add('  <xs:complexType name="meta">');
    Lines.Add('    <xs:annotation><xs:documentation>The meta information. created and modified: ISO 8601 moments. ' +
      'generator: the program that wrote the file. revision: how many times it was saved.' +
      '</xs:documentation></xs:annotation>');
    Lines.Add('    <xs:all>');
    for var Piece in ReportMetaNames do
      Lines.Add(SysUtils.Format('      <xs:element name="%s" type="%s" minOccurs="0"/>', [Piece,
        if (Piece = 'created') or (Piece = 'modified') then 'xs:dateTime' else if Piece = 'revision' then 'xs:integer'
        else 'xs:string']));
    Lines.Add('    </xs:all>');
    Lines.Add('  </xs:complexType>');

    Lines.Add('  <xs:complexType name="sampleData">');
    Lines.Add('    <xs:annotation><xs:documentation>Rows to design with, as a JSON object in a CDATA section.' +
      '</xs:documentation></xs:annotation>');
    Lines.Add('    <xs:simpleContent><xs:extension base="xs:string"><xs:attribute name="format" type="xs:string"/>' +
      '</xs:extension></xs:simpleContent>');
    Lines.Add('  </xs:complexType>');

    ElementType('parameter', 'A value the application or the reader gives.', [TReportParam], [], [], [], []);
    ElementType('connection', 'A database or a REST service of the data module.', [TReportConnection], [], [], [], []);
    ElementType('query', 'Rows of the data module: a table of the report under the query''s name.', [TReportQuery], [],
      [], [], []);
    ElementType('dialog', 'The dialog shown before the report.', [TReportDialog], [], [], ['controls=control'], []);
    ElementType('control', 'A control of the dialog; pixels at 96 dots an inch.', [TReportDialogControl], [], [], [],
      []);
    ElementType('style', 'A look that items share by its name.', [TReportStyle], [], [], [], []);
    ElementType('band', 'A band. type: what it is.', [TReportBand], [], ['type=bandKind'],
      ['items=item', 'bands=band'], []);

    var ItemClasses: array of TClass;
    for var ItemClass in ReportItemClasses do
      ItemClasses := ItemClasses + [ItemClass];
    ElementType('item', 'An item of a band. type: text, line, shape, image, barcode, check, crossTab, table, chart, ' +
      'form or stamp; the attributes are those of its type. Millimetres.', ItemClasses, [],
      ['type=xs:string', 'columns=xs:string'], ['columns=column', 'rows=row'], []);
    ElementType('column', 'A column of a table item. A table whose columns have a width alone says the widths in its ' +
      'attribute columns.', [TReportTableColumn], [], [], [], []);
    ElementType('row', 'A row of a table item.', [TReportTableRow], [], [], ['cells=cell'], []);
    ElementType('cell', 'A cell of a table''s row. item: an image, a barcode, a check or a stamp in it.',
      [TReportTableCell], [], [], [], ['item=item']);

    EnumTypeName(TypeInfo(TReportBandKind));
    for var EnumType in Enums do
    begin
      Lines.Add(SysUtils.Format('  <xs:simpleType name="%s">', [EnumTypeName(EnumType)]));
      Lines.Add('    <xs:restriction base="xs:string">');
      var Data := GetTypeData(EnumType);
      for var I := Data.MinValue to Data.MaxValue do
        Lines.Add(SysUtils.Format('      <xs:enumeration value="%s"/>', [EnumToText(GetEnumName(EnumType, I))]));
      Lines.Add('    </xs:restriction>');
      Lines.Add('  </xs:simpleType>');
    end;
    Lines.Add('</xs:schema>');
    Lines.LineBreak := #10;
    Result := Lines.Text;
  finally
    Enums.Free;
    Lines.Free;
  end;
end;
{$ENDREGION}

procedure LoadReportSources(ADocument: TReportDocument; AData: TReportData; AParameters: TDictionary<string, Variant>;
  const AOnly: TArray<string>);
begin
  if ADocument.Queries.Count = 0 then
    Exit;
  if not Assigned(ReportSourceLoad) then
    raise EReportTemplate.Create(SRes(@SReportNoSources));
  ReportSourceLoad(ADocument, AData, AParameters, AOnly);
end;
{$ENDREGION}

var
  ReportingModelResStrings: array[0..53] of TResStringItem;

initialization
  ReportingModelResStrings[0].Res := @SReportUnknownProperty; ReportingModelResStrings[0].Name := 'SReportUnknownProperty';
  ReportingModelResStrings[1].Res := @SReportBadValue; ReportingModelResStrings[1].Name := 'SReportBadValue';
  ReportingModelResStrings[2].Res := @SReportUnknownType; ReportingModelResStrings[2].Name := 'SReportUnknownType';
  ReportingModelResStrings[3].Res := @SReportNotTemplate; ReportingModelResStrings[3].Name := 'SReportNotTemplate';
  ReportingModelResStrings[4].Res := @SReportNewer; ReportingModelResStrings[4].Name := 'SReportNewer';
  ReportingModelResStrings[5].Res := @SReportUnknownPaper; ReportingModelResStrings[5].Name := 'SReportUnknownPaper';
  ReportingModelResStrings[6].Res := @SReportUnknownStyle; ReportingModelResStrings[6].Name := 'SReportUnknownStyle';
  ReportingModelResStrings[7].Res := @SReportUnknownTable; ReportingModelResStrings[7].Name := 'SReportUnknownTable';
  ReportingModelResStrings[8].Res := @SReportUnknownField; ReportingModelResStrings[8].Name := 'SReportUnknownField';
  ReportingModelResStrings[9].Res := @SReportNoTable; ReportingModelResStrings[9].Name := 'SReportNoTable';
  ReportingModelResStrings[10].Res := @SReportNoExpression; ReportingModelResStrings[10].Name := 'SReportNoExpression';
  ReportingModelResStrings[11].Res := @SReportNoGroup; ReportingModelResStrings[11].Name := 'SReportNoGroup';
  ReportingModelResStrings[12].Res := @SReportBandPlace; ReportingModelResStrings[12].Name := 'SReportBandPlace';
  ReportingModelResStrings[13].Res := @SReportDuplicate; ReportingModelResStrings[13].Name := 'SReportDuplicate';
  ReportingModelResStrings[14].Res := @SReportOutside; ReportingModelResStrings[14].Name := 'SReportOutside';
  ReportingModelResStrings[15].Res := @SReportBadColor; ReportingModelResStrings[15].Name := 'SReportBadColor';
  ReportingModelResStrings[16].Res := @SReportBadCondition; ReportingModelResStrings[16].Name := 'SReportBadCondition';
  ReportingModelResStrings[17].Res := @SReportBadLink; ReportingModelResStrings[17].Name := 'SReportBadLink';
  ReportingModelResStrings[18].Res := @SReportMargins; ReportingModelResStrings[18].Name := 'SReportMargins';
  ReportingModelResStrings[19].Res := @SReportTableEmpty; ReportingModelResStrings[19].Name := 'SReportTableEmpty';
  ReportingModelResStrings[20].Res := @SReportTableCells; ReportingModelResStrings[20].Name := 'SReportTableCells';
  ReportingModelResStrings[21].Res := @SReportTableRows; ReportingModelResStrings[21].Name := 'SReportTableRows';
  ReportingModelResStrings[22].Res := @SReportFormNoSource; ReportingModelResStrings[22].Name := 'SReportFormNoSource';
  ReportingModelResStrings[23].Res := @SReportFormNotRead; ReportingModelResStrings[23].Name := 'SReportFormNotRead';
  ReportingModelResStrings[24].Res := @SReportFormNoBand; ReportingModelResStrings[24].Name := 'SReportFormNoBand';
  ReportingModelResStrings[25].Res := @SReportFormBadValue; ReportingModelResStrings[25].Name := 'SReportFormBadValue';
  ReportingModelResStrings[26].Res := @SReportParamNoChoices; ReportingModelResStrings[26].Name := 'SReportParamNoChoices';
  ReportingModelResStrings[27].Res := @SReportNoName; ReportingModelResStrings[27].Name := 'SReportNoName';
  ReportingModelResStrings[28].Res := @SReportNoBaseUrl; ReportingModelResStrings[28].Name := 'SReportNoBaseUrl';
  ReportingModelResStrings[29].Res := @SReportNoDatabase; ReportingModelResStrings[29].Name := 'SReportNoDatabase';
  ReportingModelResStrings[30].Res := @SReportUnknownConnection; ReportingModelResStrings[30].Name := 'SReportUnknownConnection';
  ReportingModelResStrings[31].Res := @SReportNoSql; ReportingModelResStrings[31].Name := 'SReportNoSql';
  ReportingModelResStrings[32].Res := @SReportUnknownParameter; ReportingModelResStrings[32].Name := 'SReportUnknownParameter';
  ReportingModelResStrings[33].Res := @SReportNoParameter; ReportingModelResStrings[33].Name := 'SReportNoParameter';
  ReportingModelResStrings[34].Res := @SReportNoSources; ReportingModelResStrings[34].Name := 'SReportNoSources';
  ReportingModelResStrings[35].Res := @SReportNoOver; ReportingModelResStrings[35].Name := 'SReportNoOver';
  ReportingModelResStrings[36].Res := @SReportNothingSigned; ReportingModelResStrings[36].Name := 'SReportNothingSigned';
  ReportingModelResStrings[37].Res := @SReportNoSignatureCode; ReportingModelResStrings[37].Name := 'SReportNoSignatureCode';
  ReportingModelResStrings[38].Res := @SReportUnknownHandler; ReportingModelResStrings[38].Name := 'SReportUnknownHandler';
  ReportingModelResStrings[39].Res := @SReportScriptNotChecked; ReportingModelResStrings[39].Name := 'SReportScriptNotChecked';
  ReportingModelResStrings[40].Res := @SReportNoLink; ReportingModelResStrings[40].Name := 'SReportNoLink';
  ReportingModelResStrings[41].Res := @SReportUnknownMaster; ReportingModelResStrings[41].Name := 'SReportUnknownMaster';
  ReportingModelResStrings[42].Res := @SReportMasterCircle; ReportingModelResStrings[42].Name := 'SReportMasterCircle';
  ReportingModelResStrings[43].Res := @SReportMasterNoLink; ReportingModelResStrings[43].Name := 'SReportMasterNoLink';
  ReportingModelResStrings[44].Res := @SReportLinkColumn; ReportingModelResStrings[44].Name := 'SReportLinkColumn';
  ReportingModelResStrings[45].Res := @SReportTableGroup; ReportingModelResStrings[45].Name := 'SReportTableGroup';
  ReportingModelResStrings[46].Res := @SReportBadBorder; ReportingModelResStrings[46].Name := 'SReportBadBorder';
  ReportingModelResStrings[47].Res := @SReportCellItem; ReportingModelResStrings[47].Name := 'SReportCellItem';
  ReportingModelResStrings[48].Res := @SReportRowsWanted; ReportingModelResStrings[48].Name := 'SReportRowsWanted';
  ReportingModelResStrings[49].Res := @SReportRowByWanted; ReportingModelResStrings[49].Name := 'SReportRowByWanted';
  ReportingModelResStrings[50].Res := @SReportRepeatApart; ReportingModelResStrings[50].Name := 'SReportRepeatApart';
  ReportingModelResStrings[51].Res := @SReportNoSerialNumber; ReportingModelResStrings[51].Name := 'SReportNoSerialNumber';
  ReportingModelResStrings[52].Res := @SReportNoFiles; ReportingModelResStrings[52].Name := 'SReportNoFiles';
  ReportingModelResStrings[53].Res := @SReportColumnsDown; ReportingModelResStrings[53].Name := 'SReportColumnsDown';
  RegisterLangStrings('Reporting.Model', ReportingModelResStrings);

finalization
  UnregisterLangStrings(ReportingModelResStrings);

end.
