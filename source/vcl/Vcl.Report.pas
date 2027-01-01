unit Vcl.Report;

{ TReport: a report template on a form, with its datasets. It shows the pages, prints them and writes the PDF; the
  engine under it is Reporting.*, which needs no screen. The preview and the printer draw the same marks at the same
  places: what is seen is what is printed. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Vcl.Canvas,
  Vcl.Printers,
  Data.DB,
  Reporting.Data,
  Reporting.Model,
  Reporting.Pages,
  Reporting.Engine,
  Reporting.PdfCrypt,
  Reporting.PdfArchive,
  Reporting.Pdf,
  Reporting.Excel,
  Reporting.Signature;
{$ENDREGION}

const
  { what a printer's toner spreads, in thousandths of a millimetre: a dot at 600 dots an inch }
  REPORT_BARCODE_TRIM = 40;

type
  TReport = class;

  { A page on a canvas. The pictures decoded once are kept: one painter for all the pages of a run }
  TReportPainter = class
  private type
    TPicture = record
      Width, Height: Integer;
      Pixels: TArray<Cardinal>;
    end;
  private
    FPages: TReportPages;
    FPictures: TDictionary<Integer, TPicture>;
    FPrinterDpi: Integer;
    FBarcodeTrim: Integer;
    { while it paints: a printer's dots in a millimetre of the page, and where the page begins in them }
    FDotsPerMm: Double;
    FFirstDotX, FFirstDotY: Double;
    function PrintedBars(const AMark: TReportMark): TArray<TReportRect>;
    procedure PaintText(ACanvas: TCanvasBase; const AMark: TReportMark);
    procedure PaintImage(ACanvas: TCanvasBase; const AMark: TReportMark);
    procedure PaintMark(ACanvas: TCanvasBase; const AMark: TReportMark);
  public
    constructor Create(APages: TReportPages);
    destructor Destroy; override;
    { the paper's corner at AOrigin; APerMm: the canvas' units in a millimetre }
    { AOutput: what is not for it is left out }
    procedure Paint(ACanvas: TCanvasBase; APage: TReportPage; const AOrigin: TPointF; APerMm: Double;
      AOutput: TReportOutput = roPreview);
    property Pages: TReportPages read FPages;
    { on paper (roPrint) a barcode's edges are on the printer's dots, and its dark modules lose BarcodeTrim at the right
      and below, where a light one follows: the toner fills it again. PrinterDpi 0: neither }
    property PrinterDpi: Integer read FPrinterDpi write FPrinterDpi;
    property BarcodeTrim: Integer read FBarcodeTrim write FBarcodeTrim;
  end;

  { A report's template and rows, ready to be made as often as it is wanted: the queries are run once }
  TReportRun = class
  private
    FReport: TReport;
    FDocument: TReportDocument;
    FData: TReportData;
    FSigningKey: TReportSigningKey;
  public
    { ASigningKey: for a report without one. AUseSampleData: the template's sample rows where there are no others }
    constructor Create(AReport: TReport; ASigningKey: TReportSigningKey = nil; AUseSampleData: Boolean = False);
    destructor Destroy; override;
    { over the document and the rows; the caller frees it before this }
    function NewEngine: TReportEngine;
    property Document: TReportDocument read FDocument;
    property Data: TReportData read FData;
  end;

  { The pages as something to print: for TPrintPreviewForm, TPrintJob and TPrintExport }
  IReportPrintable = interface(IPrintable)
    ['{0C3B6E4D-51A7-4B0E-9C55-6B0D3FD0A2E1}']
    function Pages: TReportPages;
  end;

  TReportDataSetItem = class(TCollectionItem)
  private
    FDataSet: TDataSet;
    FTableName: string;
    procedure SetDataSet(AValue: TDataSet);
  protected
    function GetDisplayName: string; override;
  public
    procedure Assign(ASource: TPersistent); override;
    { the name a template's bands use: TableName, else the dataset's }
    function EffectiveName: string;
  published
    property DataSet: TDataSet read FDataSet write SetDataSet;
    property TableName: string read FTableName write FTableName;
  end;

  /// <summary>The datasets a report reads, each under the name the report knows it by.</summary>
  TReportDataSets = class(TOwnedCollection)
  private
    function GetItem(AItem: Integer): TReportDataSetItem;
  public
    function Add: TReportDataSetItem; overload;
    function Add(ADataSet: TDataSet; const ATableName: string = ''): TReportDataSetItem; overload;
    property Items[AItem: Integer]: TReportDataSetItem read GetItem; default;
  end;

  TReportDataEvent = procedure(ASender: TObject; AData: TReportData) of object;
  { a form item's template by its source, where the forms are no files; not handled: read from the folder }
  { before the report asks its parameters: an application with a dialog of its own shows it, puts the answers into
    Parameters and sets AHandled; AAccepted False: the reader closed it, and nothing is shown or printed }
  TReportAskEvent = procedure(ASender: TObject; ADocument: TReportDocument; var AAccepted, AHandled: Boolean) of object;
  TReportFormEvent = procedure(ASender: TObject; const ASource: string; var AText: string; var AHandled: Boolean)
    of object;

  /// <summary>A report: makes pages from a template and datasets, to preview, print or save as PDF.</summary>
  TReport = class(TComponent)
  private
    FTemplate: TStrings;
    FFileName: string;
    FDataSets: TReportDataSets;
    FJsonData: TStrings;
    FParameters: TDictionary<string, Variant>;
    FConfirmPrinter: Boolean;
    FInkLevel: Integer;
    FBarcodeTrim: Integer;
    FOnGetData: TReportDataEvent;
    FOnGetValue: TReportValueEvent;
    FOnBandPrint: TReportBandEvent;
    FOnScriptLog: TReportLogEvent;
    FRunScripts: Boolean;
    FIsCancelled: Boolean;
    FOnLoadForm: TReportFormEvent;
    FOnAskParameters: TReportAskEvent;
    FFormFolder: string;
    FSigningKey: TReportSigningKey;
    function GetFormFolder: string;
    procedure SetTemplate(AValue: TStrings);
    procedure SetDataSets(AValue: TReportDataSets);
    procedure SetJsonData(AValue: TStrings);
    function GetParameter(const AParameter: string): Variant;
    procedure SetParameter(const AParameter: string; const AValue: Variant);
    { the template, when its script may run }
    function RunnableDocument: TReportDocument;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { the template read, from Template or FileName; the caller frees it }
    function CreateDocument: TReportDocument;
    { where a template that is in the form finds its forms and images; empty: beside the program }
    property FormFolder: string read GetFormFolder write FFormFolder;
    { the datasets' rows, JsonData and OnGetData's; the caller frees it. ASampleIfEmpty: the template's sampleData for
      what has no table }
    function CreateData(ADocument: TReportDocument = nil): TReportData;
    { the template's parameters with "prompt", asked in a dialog; the answers go into Parameters. True: nothing to ask,
      or answered. False: the reader closed the dialog. Preview, Print and a viewer's LoadReport ask; Prepare and the
      exports do not }
    function AskParameters: Boolean;
    { the pages; the caller frees them }
    function Prepare: TReportPages;
    { from an event of the report, or from another thread when Prepare runs in one: Prepare stops at the next band with
      EReportCancelled, which an application passes over in silence. A later Prepare begins anew }
    procedure Cancel;
    procedure Preview;
    { False: nothing was printed (the printer dialog closed, no pages) }
    function Print: Boolean;
    procedure ExportPdf(const AFileName: string); overload;
    procedure ExportPdf(AStream: TStream); overload;
    { with a password, or with what a reader allows (Reporting.PdfCrypt) }
    procedure ExportPdf(const AFileName: string; const AProtection: TReportPdfProtection); overload;
    procedure ExportPdf(AStream: TStream; const AProtection: TReportPdfProtection); overload;
    { with a password, as a PDF/A, with files in it }
    procedure ExportPdf(const AFileName: string; const AOptions: TReportPdfOptions); overload;
    procedure ExportPdf(AStream: TStream; const AOptions: TReportPdfOptions); overload;
    { a Hangul document (HWPX) }
    procedure ExportHwpx(const AFileName: string); overload;
    procedure ExportHwpx(AStream: TStream); overload;
    { a workbook (xlsx): all the rows on one sheet, or a sheet for each page }
    procedure ExportExcel(const AFileName: string; ASheets: TReportExcelSheets = xsOne); overload;
    procedure ExportExcel(AStream: TStream; ASheets: TReportExcelSheets = xsOne); overload;
    { what signs the pages of a template with SignatureCode (Reporting.Signature); the application's, which frees it after
      the report }
    property SigningKey: TReportSigningKey read FSigningKey write FSigningKey;
    { a template's parameter; Null forgets it }
    property Parameters[const AParameter: string]: Variant read GetParameter write SetParameter;
  published
    { the template itself (.lumireport, JSON); empty: read from FileName when it prints }
    property Template: TStrings read FTemplate write SetTemplate;
    property FileName: string read FFileName write FFileName;
    property DataSets: TReportDataSets read FDataSets write SetDataSets;
    { rows that are no dataset: a JSON object }
    property JsonData: TStrings read FJsonData write SetJsonData;
    property ConfirmPrinter: Boolean read FConfirmPrinter write FConfirmPrinter default True;
    { how dark it prints, in percent (50 to 150); 100: as it is. The printer dialog begins with it }
    property InkLevel: Integer read FInkLevel write FInkLevel default 100;
    { how much narrower the dark parts of a barcode are printed, in thousandths of a millimetre, in whole dots of the
      printer; 0: as they are. More for a printer whose codes come out fat, less for one with fine lines }
    property BarcodeTrim: Integer read FBarcodeTrim write FBarcodeTrim default REPORT_BARCODE_TRIM;
    property OnGetData: TReportDataEvent read FOnGetData write FOnGetData;
    property OnGetValue: TReportValueEvent read FOnGetValue write FOnGetValue;
    property OnBandPrint: TReportBandEvent read FOnBandPrint write FOnBandPrint;
    { False: a template with a script is an error; for an application that prints templates of others }
    property RunScripts: Boolean read FRunScripts write FRunScripts default True;
    { a line the template's script wrote with log(): the band and the row first }
    property OnScriptLog: TReportLogEvent read FOnScriptLog write FOnScriptLog;
    property OnLoadForm: TReportFormEvent read FOnLoadForm write FOnLoadForm;
    property OnAskParameters: TReportAskEvent read FOnAskParameters write FOnAskParameters;
  end;

{ the pages in the platform's preview window: print, PDF. They stay the caller's }
procedure PreviewReportPages(APages: TReportPages; AInkLevel: Integer = 100;
  ABarcodeTrim: Integer = REPORT_BARCODE_TRIM);
{ a page as a PNG picture, for a program without a window as well (a server); from any thread. APage: from 0. ADpi: 24 to
  600, less where the picture would be larger than 36 million dots }
function ReportPagePng(APages: TReportPages; APage: Integer; ADpi: Integer = 150; AOutput: TReportOutput = roExport): TBytes;
{ APages are not freed before the interface goes. ABarcodeTrim: TReport.BarcodeTrim }
function ReportPrintable(APages: TReportPages; ABarcodeTrim: Integer = REPORT_BARCODE_TRIM): IPrintable;
{ the options that place a report on the paper: a report has its margins in itself }
function ReportPrintOptions(APages: TReportPages): TPrintOptions;
{ anything that prints (a grid, a control, a report) as one PDF file: no dialog, and no printer is read. The
  paper is the one given, else the document's own, else A4; ALandscape lays its long side down. The pages go in as
  they are drawn: text as text (found, copied), lines and fills as shapes, a picture once however often it is drawn.
  What a PDF cannot say goes in as a picture of ADpi, that part alone; TPrintPdf.LastResult (Vcl.PrintPdf) names it.
  AOptions.ExportOptions with peoRasterPages: every page as one picture of ADpi, as it was before. For a password,
  the author or a fixed date: TPrintPdf.SaveToFile. False: nothing was written }
function SavePrintableToPdf(const ADocument: IPrintable; const AFileName: string; const AOptions: TPrintOptions;
  ALandscape: Boolean = False; APaperWidthMM: Single = 0; APaperHeightMM: Single = 0; ADpi: Integer = 150): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Variants,
  System.Math,
  System.TypInfo,
  System.IOUtils,
  Vcl.Graphics,
  Vcl.Direct2D,
  Vcl.Wic,
  Vcl.PrintPreview,
  Vcl.PrintExport,
  Vcl.PrintPdf,
  Vcl.ReportPrompt,
  { gives the engine the barcodes }
  Reporting.Barcode,
  { draws the charts }
  Vcl.Report.Chart,
  { and the seals }
  Vcl.Report.Stamp,
  Vcl.Report.Svg,
  Vcl.ReportPdfDialog,
  Reporting.Hwpx;
{$ENDREGION}

resourcestring
  SReportNoScripts = '이 프로그램은 스크립트가 있는 템플릿을 실행하지 않습니다';
  SReportNoTemplate = '리포트에 템플릿이 없습니다: %s';
  SReportPdfCaption = 'PDF 문서';
  SReportPdfFilter = 'PDF 문서 (*.pdf)|*.pdf';
  SReportExcelCaption = 'Excel 통합 문서';
  SReportExcelFilter = 'Excel 통합 문서 (*.xlsx)|*.xlsx';
  SReportHwpxCaption = '한글 문서';
  SReportHwpxFilter = '한글 문서 (*.hwpx)|*.hwpx';

const
  { the print pipeline's canvas: 96 units an inch }
  UnitsPerMm = 96 / 25.4;
  { any margin wider than a printer's own: the paper's corner is found from it (see TPagesPrintable.PrintPage) }
  ProbeMarginMm = 25;

{$REGION 'TReportPainter'}
constructor TReportPainter.Create(APages: TReportPages);
begin
  inherited Create;
  FPages := APages;
  FPictures := TDictionary<Integer, TPicture>.Create;
end;

destructor TReportPainter.Destroy;
begin
  FPictures.Free;
  inherited;
end;

procedure TReportPainter.Paint(ACanvas: TCanvasBase; APage: TReportPage; const AOrigin: TPointF; APerMm: Double;
  AOutput: TReportOutput);
begin
  FDotsPerMm := if AOutput = roPrint then APerMm / UnitsPerMm * FPrinterDpi / 25.4 else 0;
  FFirstDotX := AOrigin.X / 96 * FPrinterDpi;
  FFirstDotY := AOrigin.Y / 96 * FPrinterDpi;

  { everything below is in millimetres }
  ACanvas.TranslateBy(AOrigin.X, AOrigin.Y);
  ACanvas.ScaleBy(APerMm, APerMm);
  try
    for var Mark in APage.Marks do
      if not (AOutput in Mark.HiddenOn) then
        PaintMark(ACanvas, Mark);
  finally
    ACanvas.PopTransform;
    ACanvas.PopTransform;
  end;
end;

function RectOf(const ABounds: TReportRect): TRectF;
begin
  Result := RectF(ABounds.Left, ABounds.Top, ABounds.Right, ABounds.Bottom);
end;

procedure TReportPainter.PaintText(ACanvas: TCanvasBase; const AMark: TReportMark);
begin
  var Color := TColorArgb.FromValue(AMark.Color);
  if AMark.Clipped then
    ACanvas.PushClip(RectOf(AMark.Clip));
  if AMark.Angle <> 0 then
    ACanvas.RotateAround(AMark.PivotX, AMark.PivotY, AMark.Angle);
  try
    { a word at a time, each where the engine's measure puts it: the screen's own spacing cannot add up over a line }
    var Stretch := ReportStretch(AMark.Stretch);
    var PerThousand := AMark.FontSize / 1000 * MillimetresPerPoint * Stretch;
    var Place := AMark.Bounds.Left;
    var WordStart := Place;
    var Word := '';
    var Position := 1;
    while Position <= Length(AMark.Text) + 1 do
    begin
      var Letter := if Position <= Length(AMark.Text) then AMark.Text[Position] else ' ';
      if (Letter = ' ') and (Word <> '') then
      begin
        var Layout := TD2DTextLayout.Create(Word, AMark.Face.Family, AMark.FontSize, if AMark.Face.Bold then 700 else 400,
          AMark.Face.Italic);
        try
          Layout.SetWordWrap(False);
          var Lines := Layout.LineMetrics;
          if Length(Lines) > 0 then
          begin
            { the layout is in the canvas' 96ths of an inch: from there to millimetres }
            ACanvas.TranslateBy(WordStart, AMark.Bounds.Top - Lines[0].Baseline / UnitsPerMm);
            ACanvas.ScaleBy(Stretch / UnitsPerMm, 1 / UnitsPerMm);
            try
              Layout.DrawTo(ACanvas, 0, 0, Color);
            finally
              ACanvas.PopTransform;
              ACanvas.PopTransform;
            end;
          end;
        finally
          Layout.Free;
        end;
        Word := '';
      end;
      if Position > Length(AMark.Text) then
        Break;

      var Code: Cardinal := Ord(Letter);
      var Units := 1;
      if (Code >= $D800) and (Code <= $DBFF) and (Position < Length(AMark.Text)) then
      begin
        Units := 2;
        Code := $10000 + ((Code - $D800) shl 10) + (Cardinal(Ord(AMark.Text[Position + 1])) - $DC00);
      end;
      var Advance := AMark.Face.GlyphWidth(AMark.Face.GlyphOf(Code)) * PerThousand;
      if Letter = ' ' then
        Advance := Advance + AMark.SpaceExtra
      else
      begin
        if Word = '' then
          WordStart := Place;
        Word := Word + Copy(AMark.Text, Position, Units);
      end;
      Place := Place + Advance;
      Inc(Position, Units);
    end;

    { where the PDF has them }
    var Size := AMark.FontSize * MillimetresPerPoint;
    if AMark.Underline then
      ACanvas.FillRect(RectF(AMark.Bounds.Left, AMark.Bounds.Top + Size * 0.1, Place, AMark.Bounds.Top + Size * 0.16),
        Color);
    if AMark.Strikeout then
      ACanvas.FillRect(RectF(AMark.Bounds.Left, AMark.Bounds.Top - Size * 0.32, Place, AMark.Bounds.Top - Size * 0.26),
        Color);
  finally
    if AMark.Angle <> 0 then
      ACanvas.PopTransform;
    if AMark.Clipped then
      ACanvas.PopClip;
  end;
end;

procedure TReportPainter.PaintImage(ACanvas: TCanvasBase; const AMark: TReportMark);
begin
  var Picture: TPicture;
  if not FPictures.TryGetValue(AMark.Image, Picture) then
  begin
    if not DecodeImageToBuffer(FPages.Images[AMark.Image], Picture.Width, Picture.Height, Picture.Pixels) then
      Picture.Width := 0;
    FPictures.Add(AMark.Image, Picture);
  end;
  if Picture.Width = 0 then
    Exit;

  var Image := ACanvas.CreateImage(Picture.Width, Picture.Height, PByte(@Picture.Pixels[0]), Picture.Width * 4,
    scpfPBgra32);
  try
    ACanvas.DrawImage(Image, RectOf(AMark.Bounds));
  finally
    ACanvas.ReleaseImage(Image);
  end;
end;

function TReportPainter.PrintedBars(const AMark: TReportMark): TArray<TReportRect>;
const
  DUST = 0.01;
begin
  Result := AMark.Bars;
  var ModuleDots := AMark.ModuleWidth * FDotsPerMm;
  { finer than the printer's dots: nothing to put on them }
  if ModuleDots < 1 then
    Exit;

  { never more than a third of a module }
  var Trim := EnsureRange(Round(FBarcodeTrim * FPrinterDpi / 25400), 0, Floor(ModuleDots / 3 + DUST));
  var FirstX := FFirstDotX + AMark.Bounds.Left * FDotsPerMm;
  var FirstY := FFirstDotY + AMark.Bounds.Top * FDotsPerMm;

  var Printed: TArray<TReportRect> := nil;
  var Count := 0;

  { in the printer's dots }
  var Add: TProc<Integer, Integer, Integer, Integer> :=
    procedure(ALeft, ATop, ARight, ABottom: Integer)
    begin
      if (ARight <= ALeft) or (ABottom <= ATop) then
        Exit;
      if Count = Length(Printed) then
        SetLength(Printed, Max(64, Count * 2));
      Printed[Count] := TReportRect.Make((ALeft - FFirstDotX) / FDotsPerMm, (ATop - FFirstDotY) / FDotsPerMm,
        (ARight - ALeft) / FDotsPerMm, (ABottom - ATop) / FDotsPerMm);
      Inc(Count);
    end;

  if AMark.ModuleHeight = 0 then
  begin
    { bars side by side, never touching }
    for var Bar in AMark.Bars do
      Add(Round(FFirstDotX + Bar.Left * FDotsPerMm), Round(FFirstDotY + Bar.Top * FDotsPerMm),
        Round(FFirstDotX + Bar.Right * FDotsPerMm) - Trim, Round(FFirstDotY + Bar.Bottom * FDotsPerMm));
    SetLength(Printed, Count);
    Exit(Printed);
  end;

  { which modules are dark, with a light column and row after the last }
  var ColumnCount := Round(AMark.Bounds.Width / AMark.ModuleWidth);
  var RowCount := Round(AMark.Bounds.Height / AMark.ModuleHeight);
  var Dark: TArray<Boolean>;
  SetLength(Dark, (ColumnCount + 1) * (RowCount + 1));
  for var Bar in AMark.Bars do
  begin
    var Left := (Bar.Left - AMark.Bounds.Left) / AMark.ModuleWidth;
    var Top := (Bar.Top - AMark.Bounds.Top) / AMark.ModuleHeight;
    var Right := Left + Bar.Width / AMark.ModuleWidth;
    var Bottom := Top + Bar.Height / AMark.ModuleHeight;
    { a code with parts of modules stays as it is }
    if (Abs(Frac(Left + 0.5) - 0.5) > DUST) or (Abs(Frac(Top + 0.5) - 0.5) > DUST) or
      (Abs(Frac(Right + 0.5) - 0.5) > DUST) or (Abs(Frac(Bottom + 0.5) - 0.5) > DUST) then
      Exit;
    for var I := Max(Round(Top), 0) to Min(Round(Bottom), RowCount) - 1 do
      for var J := Max(Round(Left), 0) to Min(Round(Right), ColumnCount) - 1 do
        Dark[I * (ColumnCount + 1) + J] := True;
  end;

  for var I := 0 to RowCount - 1 do
  begin
    var RowStart := I * (ColumnCount + 1);
    var RowTop := Round(FirstY + I * ModuleDots);
    var RowBottom := Round(FirstY + (I + 1) * ModuleDots);
    var RunStart := -1;
    { the part of the row that goes on below }
    var LowerStart := -1;
    for var J := 0 to ColumnCount do
    begin
      var IsDark := Dark[RowStart + J];
      var GoesOn := IsDark and Dark[RowStart + ColumnCount + 1 + J];
      var Edge := Round(FirstX + J * ModuleDots);
      if IsDark and (RunStart < 0) then
        RunStart := Edge;
      if GoesOn and (LowerStart < 0) then
        LowerStart := Edge;
      if not GoesOn and (LowerStart >= 0) then
      begin
        Add(LowerStart, RowBottom - Trim, if IsDark then Edge else Edge - Trim, RowBottom);
        LowerStart := -1;
      end;
      if not IsDark and (RunStart >= 0) then
      begin
        Add(RunStart, RowTop, Edge - Trim, RowBottom - Trim);
        RunStart := -1;
      end;
    end;
  end;
  SetLength(Printed, Count);
  Result := Printed;
end;

procedure TReportPainter.PaintMark(ACanvas: TCanvasBase; const AMark: TReportMark);

  procedure StrokePath;
  begin
    var Stroke: TStrokeStyle;
    { a pattern is counted in the line's own width, as in the PDF }
    if AMark.LineStyle = lsDash then
      Stroke.DashPattern := [4, 3]
    else if AMark.LineStyle = lsDot then
      Stroke.DashPattern := [1, 2];
    if AMark.LineStyle in [lsSolid, lsDouble] then
    begin
      { the corners of a frame closed }
      Stroke.StartCap := csSquare;
      Stroke.EndCap := csSquare;
    end;
    ACanvas.StrokePathEx(TColorArgb.FromValue(AMark.Color), AMark.LineWidth, Stroke);
  end;

  procedure Rounded(ARadiusX, ARadiusY: Single);
  const
    Bend = 0.5523;
  begin
    var Area := RectOf(AMark.Bounds);
    var CurveX := ARadiusX * (1 - Bend);
    var CurveY := ARadiusY * (1 - Bend);
    ACanvas.BeginPath;
    ACanvas.MoveTo(Area.Left + ARadiusX, Area.Top);
    ACanvas.LineTo(Area.Right - ARadiusX, Area.Top);
    ACanvas.BezierTo(Area.Right - CurveX, Area.Top, Area.Right, Area.Top + CurveY, Area.Right, Area.Top + ARadiusY);
    ACanvas.LineTo(Area.Right, Area.Bottom - ARadiusY);
    ACanvas.BezierTo(Area.Right, Area.Bottom - CurveY, Area.Right - CurveX, Area.Bottom, Area.Right - ARadiusX,
      Area.Bottom);
    ACanvas.LineTo(Area.Left + ARadiusX, Area.Bottom);
    ACanvas.BezierTo(Area.Left + CurveX, Area.Bottom, Area.Left, Area.Bottom - CurveY, Area.Left,
      Area.Bottom - ARadiusY);
    ACanvas.LineTo(Area.Left, Area.Top + ARadiusY);
    ACanvas.BezierTo(Area.Left, Area.Top + CurveY, Area.Left + CurveX, Area.Top, Area.Left + ARadiusX, Area.Top);
    ACanvas.ClosePath;
  end;

begin
  case AMark.Kind of
    rmFill:
      ACanvas.FillRect(RectOf(AMark.Bounds), TColorArgb.FromValue(AMark.Fill));

    rmFrame, rmRoundRect, rmEllipse:
      begin
        var RadiusX := if AMark.Kind = rmEllipse then AMark.Bounds.Width / 2 else AMark.Radius;
        var RadiusY := if AMark.Kind = rmEllipse then AMark.Bounds.Height / 2 else AMark.Radius;
        if AMark.Fill shr 24 <> 0 then
        begin
          Rounded(RadiusX, RadiusY);
          ACanvas.FillPath(TColorArgb.FromValue(AMark.Fill));
        end;
        if (AMark.Color shr 24 <> 0) and (AMark.LineWidth > 0) then
        begin
          Rounded(RadiusX, RadiusY);
          StrokePath;
        end;
      end;

    rmLine:
      if (AMark.LineWidth > 0) and (AMark.LineStyle = lsDouble) then
      begin
        for var Line in ReportDoubleLines(AMark) do
          PaintMark(ACanvas, Line);
      end
      else if AMark.LineWidth > 0 then
      begin
        ACanvas.BeginPath;
        ACanvas.MoveTo(AMark.Bounds.Left, AMark.Bounds.Top);
        ACanvas.LineTo(AMark.Bounds.Right, AMark.Bounds.Bottom);
        StrokePath;
      end;

    rmText:
      PaintText(ACanvas, AMark);

    rmImage:
      PaintImage(ACanvas, AMark);

    rmBars:
      if AMark.Bars <> nil then
      begin
        { one path: no hair lines between the squares of a code }
        ACanvas.BeginPath;
        var Bars := if FDotsPerMm > 0 then PrintedBars(AMark) else AMark.Bars;
        for var Bar in Bars do
        begin
          ACanvas.MoveTo(Bar.Left, Bar.Top);
          ACanvas.LineTo(Bar.Right, Bar.Top);
          ACanvas.LineTo(Bar.Right, Bar.Bottom);
          ACanvas.LineTo(Bar.Left, Bar.Bottom);
          ACanvas.ClosePath;
        end;
        ACanvas.FillPath(TColorArgb.FromValue(AMark.Fill));
      end;
  end;
end;
{$ENDREGION}

{$REGION 'printing'}
type
  TPagesPrintable = class(TInterfacedObject, IPrintable, IReportPrintable, IPrintPaper, IPrintPagePaper)
  private
    FPages: TReportPages;
    FPainter: TReportPainter;
  public
    constructor Create(APages: TReportPages; ABarcodeTrim: Integer);
    destructor Destroy; override;
    function PreparePrint(const APage: TPrintPageInfo): Integer;
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
    function GetPaperSizeMM(out AWidthMM, AHeightMM: Single): Boolean;
    function GetPageSizeMM(APageNo: Integer; out AWidthMM, AHeightMM: Single): Boolean;
    function Pages: TReportPages;
  end;

  TPdfExportFilter = class(TInterfacedObject, IPrintExportFilter, IPrintExportAskFilter)
  private
    FOptions: TReportPdfOptions;
  public
    constructor Create(const AOptions: TReportPdfOptions);
    function Ask(AOwner: TComponent): IPrintExportFilter;
    function Caption: string;
    function Extension: string;
    function DialogFilter: string;
    function Execute(const AContext: TPrintExportContext): Integer;
  end;

  { a report alone: what is only drawn has no cells }
  TExcelExportFilter = class(TInterfacedObject, IPrintExportFilter, IPrintExportDocumentFilter)
  public
    function Caption: string;
    function Extension: string;
    function DialogFilter: string;
    function Accepts(const ADoc: IPrintable): Boolean;
    function Execute(const AContext: TPrintExportContext): Integer;
  end;

  { a report alone, as with cells }
  THwpxExportFilter = class(TInterfacedObject, IPrintExportFilter, IPrintExportDocumentFilter)
  public
    function Caption: string;
    function Extension: string;
    function DialogFilter: string;
    function Accepts(const ADoc: IPrintable): Boolean;
    function Execute(const AContext: TPrintExportContext): Integer;
  end;

constructor TPagesPrintable.Create(APages: TReportPages; ABarcodeTrim: Integer);
begin
  inherited Create;
  FPages := APages;
  FPainter := TReportPainter.Create(APages);
  FPainter.BarcodeTrim := ABarcodeTrim;
end;

destructor TPagesPrintable.Destroy;
begin
  FPainter.Free;
  inherited;
end;

function TPagesPrintable.Pages: TReportPages;
begin
  Result := FPages;
end;

function TPagesPrintable.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := FPages.Count;
end;

function TPagesPrintable.GetPaperSizeMM(out AWidthMM, AHeightMM: Single): Boolean;
begin
  Result := FPages.Count > 0;
  if Result then
  begin
    AWidthMM := FPages[0].Width;
    AHeightMM := FPages[0].Height;
  end;
end;

function TPagesPrintable.GetPageSizeMM(APageNo: Integer; out AWidthMM, AHeightMM: Single): Boolean;
begin
  Result := (APageNo >= 1) and (APageNo <= FPages.Count);
  if Result then
  begin
    AWidthMM := FPages[APageNo - 1].Width;
    AHeightMM := FPages[APageNo - 1].Height;
  end;
end;

procedure TPagesPrintable.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
  if (APage.PageIndex < 1) or (APage.PageIndex > FPages.Count) then
    Exit;

  var Page := FPages[APage.PageIndex - 1];
  var Origin := APage.PageRect.TopLeft;
  var PaperWidth: Double := APage.PageRect.Width / UnitsPerMm;
  var PaperHeight: Double := APage.PageRect.Height / UnitsPerMm;
  if (APage.PaperWidthMM > 0) and (APage.PaperHeightMM > 0) then
  begin
    { a printer's page begins where it can print, not at the paper's corner: how far in is what the margin lost }
    PaperWidth := APage.PaperWidthMM;
    PaperHeight := APage.PaperHeightMM;
    var Margin := Min(ProbeMarginMm, Min(PaperWidth, PaperHeight) / 3) * UnitsPerMm;
    if APage.ContentRect.Left > APage.PageRect.Left then
      Origin.X := APage.ContentRect.Left - Margin;
    if APage.ContentRect.Top > APage.PageRect.Top then
      Origin.Y := APage.ContentRect.Top - Margin;
  end;

  { a page that lies among upright ones, or the other way: a job has one paper, so it is turned on it }
  var IsTurned := (APage.Purpose = ppPrint) and not SameValue(PaperWidth, PaperHeight, 1) and
    not SameValue(Page.Width, Page.Height, 1) and ((PaperWidth > PaperHeight) <> (Page.Width > Page.Height));
  { a report larger than the paper in the printer: all of it, smaller }
  var Scale := if IsTurned then Min(PaperHeight / Page.Width, PaperWidth / Page.Height) else
    Min(PaperWidth / Page.Width, PaperHeight / Page.Height);
  if Scale > 0.99 then
    Scale := 1;
  FPainter.PrinterDpi := APage.PPI;
  var Output := if APage.Purpose = ppPreview then roPreview else if APage.Purpose = ppExport then roExport else roPrint;
  if not IsTurned then
  begin
    FPainter.Paint(ACanvas, Page, Origin, UnitsPerMm * Scale, Output);
    Exit;
  end;

  { its top at the paper's left, where a sheaf is bound. From dot to dot, so a barcode's edges stay on the dots }
  var Dot := 96 / Max(APage.PPI, 1);
  var Turned := TMatrix.Identity;
  Turned.M11 := 0;
  Turned.M12 := -1;
  Turned.M21 := 1;
  Turned.M22 := 0;
  Turned.DX := Round(Origin.X / Dot) * Dot;
  Turned.DY := Round((Origin.Y + PaperHeight * UnitsPerMm) / Dot) * Dot;
  ACanvas.PushTransform(Turned);
  try
    FPainter.Paint(ACanvas, Page, TPointF.Create(0, 0), UnitsPerMm * Scale, Output);
  finally
    ACanvas.PopTransform;
  end;
end;

function ReportPrintable(APages: TReportPages; ABarcodeTrim: Integer): IPrintable;
begin
  Result := TPagesPrintable.Create(APages, ABarcodeTrim);
end;

function ReportPrintOptions(APages: TReportPages): TPrintOptions;
begin
  Result := TPrintOptions.Default;
  Result.Title := APages.Title;
  Result.MarginMM := ProbeMarginMm;
end;

function SavePrintableToPdf(const ADocument: IPrintable; const AFileName: string; const AOptions: TPrintOptions;
  ALandscape: Boolean; APaperWidthMM, APaperHeightMM: Single; ADpi: Integer): Boolean;
begin
  var WidthMM := APaperWidthMM;
  var HeightMM := APaperHeightMM;
  if ((WidthMM <= 0) or (HeightMM <= 0)) and not TPrintJob.DocPaper(ADocument, WidthMM, HeightMM) then
  begin
    WidthMM := PAPER_A4_WIDTH_MM;
    HeightMM := PAPER_A4_HEIGHT_MM;
  end;

  if ALandscape and (WidthMM < HeightMM) then
  begin
    var Longer := HeightMM;
    HeightMM := WidthMM;
    WidthMM := Longer;
  end;

  { the PDF writer whatever the file is called }
  Result := TPrintExport.SaveToFile(TPrintExport.IndexOfExtension('.pdf'), ADocument, AFileName, AOptions,
    WidthMM, HeightMM, ADpi) > 0;
end;

procedure PreviewReportPages(APages: TReportPages; AInkLevel, ABarcodeTrim: Integer);
begin
  var Options := ReportPrintOptions(APages);
  Options.InkLevel := AInkLevel;
  TPrintPreviewForm.Execute(ReportPrintable(APages, ABarcodeTrim), Options);
end;

function ReportPagePng(APages: TReportPages; APage: Integer; ADpi: Integer; AOutput: TReportOutput): TBytes;
const
  MaxDots = 36000000;
begin
  var Page := APages[APage];
  var Dpi: Double := EnsureRange(ADpi, 24, 600);
  var Dots := Page.Width * Page.Height * Sqr(Dpi / 25.4);
  if Dots > MaxDots then
    Dpi := Dpi * Sqrt(MaxDots / Dots);

  var Canvas := autofree TD2DBitmapCanvas.Create(Max(Round(Page.Width * Dpi / 25.4), 1),
    Max(Round(Page.Height * Dpi / 25.4), 1), Dpi);
  Canvas.BeginDraw;
  try
    Canvas.FillRect(RectF(0, 0, Page.Width * UnitsPerMm + 1, Page.Height * UnitsPerMm + 1), TColorArgb.FromValue($FFFFFFFF));
    var Painter := autofree TReportPainter.Create(APages);
    Painter.Paint(Canvas, Page, TPointF.Create(0, 0), UnitsPerMm, AOutput);
  finally
    Canvas.EndDraw;
  end;
  Result := Canvas.ToPngBytes;
end;

constructor TPdfExportFilter.Create(const AOptions: TReportPdfOptions);
begin
  inherited Create;
  FOptions := AOptions;
end;

{ the one that is registered stays as it is: what is said is for this file }
function TPdfExportFilter.Ask(AOwner: TComponent): IPrintExportFilter;
begin
  var Options: TReportPdfOptions;
  Result := if AskReportPdfOptions(AOwner, Options) then TPdfExportFilter.Create(Options) as IPrintExportFilter else nil;
end;

function TPdfExportFilter.Caption: string;
begin
  Result := SRes(@SReportPdfCaption);
end;

function TPdfExportFilter.Extension: string;
begin
  Result := '.pdf';
end;

function TPdfExportFilter.DialogFilter: string;
begin
  Result := SRes(@SReportPdfFilter);
end;

{ the pages asked for as they are drawn, a picture each: the stamp over them included }
function PagesAsPictures(const AContext: TPrintExportContext): TReportPages;
begin
  Result := TReportPages.Create;
  try
    Result.Title := AContext.Options.Title;
    for var I := AContext.FromPage to AContext.ToPage do
    begin
      if not AContext.HasPage(I) then
        Continue;
      var Bitmap := TPrintExport.RenderPage(AContext, I);
      if Bitmap = nil then
        Continue;
      var Stream := TBytesStream.Create;
      try
        TWic.SaveToStream(Bitmap, Stream, wfPng);
        var Width := AContext.PageInfo.PageRect.Width / UnitsPerMm;
        var Height := AContext.PageInfo.PageRect.Height / UnitsPerMm;
        var Page := TReportPage.Create(Width, Height);
        Result.Pages.Add(Page);
        var Mark := Default(TReportMark);
        Mark.Kind := rmImage;
        Mark.Bounds := TReportRect.Make(0, 0, Width, Height);
        Mark.Image := Result.AddImage(Copy(Stream.Bytes, 0, Stream.Size));
        Page.Marks.Add(Mark);
      finally
        Stream.Free;
        Bitmap.Free;
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

{ the odd or the even pages of a report, as they are; the pages, the pictures' bytes and the faces stay the report's own }
function PagesInSet(ASource: TReportPages; const AContext: TPrintExportContext): TReportPages;
begin
  Result := TReportPages.Create(ASource.Fonts);
  try
    Result.Pages.OwnsObjects := False;
    Result.Title := ASource.Title;
    Result.Author := ASource.Author;
    Result.Subject := ASource.Subject;
    Result.Keywords := ASource.Keywords;
    Result.Images.AddRange(ASource.Images);
    for var I := AContext.FromPage to AContext.ToPage do
      if AContext.HasPage(I) then
        Result.Pages.Add(ASource[I - 1]);
  except
    Result.Free;
    raise;
  end;
end;

function TPdfExportFilter.Execute(const AContext: TPrintExportContext): Integer;
begin
  var Whole := (AContext.FromPage <= 1) and (AContext.ToPage >= AContext.PageCount) and
    (AContext.Options.PageSet = psAll) and AContext.PageInfo.Watermark.IsEmpty;
  var Report: IReportPrintable;
  if Whole and Supports(AContext.Doc, IReportPrintable, Report) then
  begin
    TReportPdf.SaveToFile(Report.Pages, AContext.FileName, FOptions);
    Exit(1);
  end;

  { some of the pages, a stamp over them, or a control's print: as they are drawn, text as text (Vcl.PrintPdf).
    Pictures of the pages where the options ask for them, or where there is no device to draw into }
  var Settings := TPrintPdfSettings.Default;
  Settings.Protection := FOptions.Protection;
  Settings.Archive := FOptions.Archive;
  Settings.Attachments := FOptions.Attachments;
  var Buffer := TMemoryStream.Create;
  try
    if TPrintPdf.Write(AContext, Buffer, Settings).Pages = 0 then
      Exit(0);
    Buffer.SaveToFile(AContext.FileName);
    Result := 1;
  finally
    Buffer.Free;
  end;
end;

function TExcelExportFilter.Caption: string;
begin
  Result := SRes(@SReportExcelCaption);
end;

function TExcelExportFilter.Extension: string;
begin
  Result := '.xlsx';
end;

function TExcelExportFilter.DialogFilter: string;
begin
  Result := SRes(@SReportExcelFilter);
end;

function TExcelExportFilter.Accepts(const ADoc: IPrintable): Boolean;
begin
  Result := Supports(ADoc, IReportPrintable);
end;

function TExcelExportFilter.Execute(const AContext: TPrintExportContext): Integer;
begin
  var Report: IReportPrintable;
  if AContext.PageInfo.Watermark.IsEmpty and Supports(AContext.Doc, IReportPrintable, Report) then
  begin
    if AContext.Options.PageSet = psAll then
      TReportExcel.SaveToFile(Report.Pages, AContext.FileName, xsOne, AContext.FromPage, AContext.ToPage)
    else
    begin
      var Chosen := autofree PagesInSet(Report.Pages, AContext);
      TReportExcel.SaveToFile(Chosen, AContext.FileName, xsOne);
    end;
    Exit(1);
  end;

  { cells cannot carry the stamp: pictures that do }
  var Pictures := PagesAsPictures(AContext);
  try
    if Pictures.Count = 0 then
      Exit(0);
    TReportExcel.SaveToFile(Pictures, AContext.FileName, xsPages);
    Result := 1;
  finally
    Pictures.Free;
  end;
end;

function THwpxExportFilter.Caption: string;
begin
  Result := SRes(@SReportHwpxCaption);
end;

function THwpxExportFilter.Extension: string;
begin
  Result := '.hwpx';
end;

function THwpxExportFilter.DialogFilter: string;
begin
  Result := SRes(@SReportHwpxFilter);
end;

function THwpxExportFilter.Accepts(const ADoc: IPrintable): Boolean;
begin
  Result := Supports(ADoc, IReportPrintable);
end;

function THwpxExportFilter.Execute(const AContext: TPrintExportContext): Integer;
begin
  var Report: IReportPrintable;
  if AContext.PageInfo.Watermark.IsEmpty and Supports(AContext.Doc, IReportPrintable, Report) then
  begin
    if AContext.Options.PageSet = psAll then
      TReportHwpx.SaveToFile(Report.Pages, AContext.FileName, AContext.FromPage, AContext.ToPage)
    else
    begin
      var Chosen := autofree PagesInSet(Report.Pages, AContext);
      TReportHwpx.SaveToFile(Chosen, AContext.FileName);
    end;
    Exit(1);
  end;

  var Pictures := PagesAsPictures(AContext);
  try
    if Pictures.Count = 0 then
      Exit(0);
    TReportHwpx.SaveToFile(Pictures, AContext.FileName);
    Result := 1;
  finally
    Pictures.Free;
  end;
end;
{$ENDREGION}

{$REGION 'the datasets'}
procedure TReportDataSetItem.SetDataSet(AValue: TDataSet);
begin
  if FDataSet = AValue then
    Exit;

  FDataSet := AValue;
  var Report := Collection.Owner as TReport;
  if (AValue <> nil) and (Report <> nil) then
    AValue.FreeNotification(Report);
  Changed(False);
end;

function TReportDataSetItem.EffectiveName: string;
begin
  Result := FTableName;
  if (Result = '') and (FDataSet <> nil) then
    Result := FDataSet.Name;
end;

function TReportDataSetItem.GetDisplayName: string;
begin
  Result := EffectiveName;
  if Result = '' then
    Result := inherited GetDisplayName;
end;

procedure TReportDataSetItem.Assign(ASource: TPersistent);
begin
  if ASource is TReportDataSetItem then
  begin
    DataSet := TReportDataSetItem(ASource).DataSet;
    TableName := TReportDataSetItem(ASource).TableName;
  end
  else
    inherited;
end;

function TReportDataSets.GetItem(AItem: Integer): TReportDataSetItem;
begin
  Result := TReportDataSetItem(inherited Items[AItem]);
end;

function TReportDataSets.Add: TReportDataSetItem;
begin
  Result := TReportDataSetItem(inherited Add);
end;

function TReportDataSets.Add(ADataSet: TDataSet; const ATableName: string): TReportDataSetItem;
begin
  Result := Add;
  Result.DataSet := ADataSet;
  Result.TableName := ATableName;
end;
{$ENDREGION}

{$REGION 'TReport'}
constructor TReport.Create(AOwner: TComponent);
begin
  inherited;
  FTemplate := TStringList.Create;
  FJsonData := TStringList.Create;
  FDataSets := TReportDataSets.Create(Self, TReportDataSetItem);
  FParameters := TDictionary<string, Variant>.Create;
  FConfirmPrinter := True;
  FRunScripts := True;
  FInkLevel := 100;
  FBarcodeTrim := REPORT_BARCODE_TRIM;
end;

destructor TReport.Destroy;
begin
  FParameters.Free;
  FreeAndNil(FDataSets);
  FJsonData.Free;
  FTemplate.Free;
  inherited;
end;

procedure TReport.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (FDataSets <> nil) then
    for var I := 0 to FDataSets.Count - 1 do
      if FDataSets[I].FDataSet = AComponent then
        FDataSets[I].FDataSet := nil;
end;

procedure TReport.SetTemplate(AValue: TStrings);
begin
  FTemplate.Assign(AValue);
end;

procedure TReport.SetDataSets(AValue: TReportDataSets);
begin
  FDataSets.Assign(AValue);
end;

procedure TReport.SetJsonData(AValue: TStrings);
begin
  FJsonData.Assign(AValue);
end;

function TReport.GetParameter(const AParameter: string): Variant;
begin
  if not FParameters.TryGetValue(LowerCase(AParameter), Result) then
    Result := Null;
end;

procedure TReport.SetParameter(const AParameter: string; const AValue: Variant);
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
    FParameters.Remove(LowerCase(AParameter))
  else
    FParameters.AddOrSetValue(LowerCase(AParameter), AValue);
end;

function TReport.GetFormFolder: string;
begin
  Result := if FFormFolder <> '' then FFormFolder else ExtractFilePath(ParamStr(0));
end;

function TReport.CreateDocument: TReportDocument;
begin
  Result := TReportDocument.Create;
  try
    Result.OnLoadForm :=
      function(const ASource: string; out AText: string): Boolean
      begin
        Result := False;
        AText := '';
        if Assigned(FOnLoadForm) then
          FOnLoadForm(Self, ASource, AText, Result);
      end;

    if Trim(FTemplate.Text) <> '' then
    begin
      Result.LoadFromText(FTemplate.Text);
      Result.BaseFolder := FormFolder;
    end
    else if FFileName <> '' then
    begin
      { beside the program; not there, in FormFolder (a design host's project folder) }
      var Source := TPath.Combine(ExtractFilePath(ParamStr(0)), FFileName);
      if not FileExists(Source) and (FFormFolder <> '') then
        Source := TPath.Combine(FFormFolder, FFileName);
      Result.LoadFromFile(Source);
    end
    else
      raise EReportTemplate.CreateFmt(SRes(@SReportNoTemplate), [Name]);
  except
    Result.Free;
    raise;
  end;
end;

function TReport.CreateData(ADocument: TReportDocument): TReportData;
begin
  Result := TReportData.Create;
  try
    { the template's sample first: what the application gives takes its place }
    if (ADocument <> nil) and (ADocument.SampleData <> nil) then
      Result.AddJson(ADocument.SampleData);
    if Trim(FJsonData.Text) <> '' then
      Result.AddJson(FJsonData.Text);
    for var I := 0 to FDataSets.Count - 1 do
    begin
      var Item := FDataSets[I];
      if Item.DataSet = nil then
        Continue;
      var WasOpen := Item.DataSet.Active;
      Item.DataSet.Active := True;
      try
        Result.AddDataSet(Item.EffectiveName, Item.DataSet);
      finally
        { as it was found }
        Item.DataSet.Active := WasOpen;
      end;
    end;
    if Assigned(FOnGetData) then
      FOnGetData(Self, Result);
  except
    Result.Free;
    raise;
  end;
end;

function TReport.RunnableDocument: TReportDocument;
begin
  Result := CreateDocument;
  if not FRunScripts and (Trim(Result.Script.Text) <> '') then
  begin
    Result.Free;
    raise EReportEngine.Create(SRes(@SReportNoScripts));
  end;
end;

procedure TReport.Cancel;
begin
  FIsCancelled := True;
end;

function TReport.AskParameters: Boolean;
begin
  var Document := RunnableDocument;
  var Data: TReportData := nil;
  try
    if not ReportAsksParameters(Document) then
      Exit(True);

    Result := True;
    var Handled := False;
    if Assigned(FOnAskParameters) then
      FOnAskParameters(Self, Document, Result, Handled);
    if Handled then
      Exit;

    { the rows only where a choice is read from them; of the template's queries those the choices name, with the
      parameters as they stand before the reader answers }
    var Wanted: TArray<string> := nil;
    for var Parameter in Document.AskedParameters do
      if (Parameter.Kind = pkChoice) and (Parameter.Table <> '') then
      begin
        if Data = nil then
          Data := CreateData(Document);
        if Document.FindQuery(Parameter.Table) <> nil then
          Wanted := Wanted + [Parameter.Table];
      end;
    if Length(Wanted) > 0 then
      LoadReportSources(Document, Data, FParameters, Wanted);
    Result := AskReportParameters(Document, Data, FParameters);
  finally
    Data.Free;
    Document.Free;
  end;
end;

constructor TReportRun.Create(AReport: TReport; ASigningKey: TReportSigningKey; AUseSampleData: Boolean);
begin
  inherited Create;
  FReport := AReport;
  AReport.FIsCancelled := False;
  FSigningKey := if AReport.FSigningKey <> nil then AReport.FSigningKey else ASigningKey;
  FDocument := AReport.RunnableDocument;
  FData := AReport.CreateData(if AUseSampleData then FDocument else nil);
  { the template's own queries, with what the reader and the application answered }
  LoadReportSources(FDocument, FData, AReport.FParameters);
end;

destructor TReportRun.Destroy;
begin
  FData.Free;
  FDocument.Free;
  inherited;
end;

function TReportRun.NewEngine: TReportEngine;
begin
  Result := TReportEngine.Create(FDocument, FData);
  for var Pair in FReport.FParameters do
    Result.SetParameter(Pair.Key, Pair.Value);
  { the application's handler sees the report, not the engine }
  Result.OnGetValue := FReport.FOnGetValue;
  Result.OnBandPrint := FReport.FOnBandPrint;
  Result.OnScriptLog := FReport.FOnScriptLog;
  Result.RunScripts := FReport.FRunScripts;
  var Report := FReport;
  Result.ShouldStop :=
    function: Boolean
    begin
      Result := Report.FIsCancelled;
    end;
  Result.EventSender := FReport;
  Result.SigningKey := FSigningKey;
end;

function TReport.Prepare: TReportPages;
begin
  var Run := TReportRun.Create(Self);
  var Engine: TReportEngine := nil;
  try
    Engine := Run.NewEngine;
    Result := Engine.Run;
  finally
    Engine.Free;
    Run.Free;
  end;
end;

procedure TReport.Preview;
begin
  if not AskParameters then
    Exit;
  var Pages := Prepare;
  try
    PreviewReportPages(Pages, FInkLevel, FBarcodeTrim);
  finally
    Pages.Free;
  end;
end;

function TReport.Print: Boolean;
begin
  if not AskParameters then
    Exit(False);
  var Pages := Prepare;
  try
    var Options := ReportPrintOptions(Pages);
    Options.ConfirmPrinter := FConfirmPrinter;
    Options.InkLevel := FInkLevel;
    Result := TPrintJob.Print(ReportPrintable(Pages, FBarcodeTrim), Options) > 0;
  finally
    Pages.Free;
  end;
end;

procedure TReport.ExportPdf(const AFileName: string);
begin
  ExportPdf(AFileName, TReportPdfOptions.Default);
end;

procedure TReport.ExportPdf(AStream: TStream);
begin
  ExportPdf(AStream, TReportPdfOptions.Default);
end;

procedure TReport.ExportPdf(const AFileName: string; const AProtection: TReportPdfProtection);
begin
  var Options := TReportPdfOptions.Default;
  Options.Protection := AProtection;
  ExportPdf(AFileName, Options);
end;

procedure TReport.ExportPdf(const AFileName: string; const AOptions: TReportPdfOptions);
begin
  var Pages := Prepare;
  try
    TReportPdf.SaveToFile(Pages, AFileName, AOptions);
  finally
    Pages.Free;
  end;
end;

procedure TReport.ExportPdf(AStream: TStream; const AProtection: TReportPdfProtection);
begin
  var Options := TReportPdfOptions.Default;
  Options.Protection := AProtection;
  ExportPdf(AStream, Options);
end;

procedure TReport.ExportPdf(AStream: TStream; const AOptions: TReportPdfOptions);
begin
  var Pages := Prepare;
  try
    TReportPdf.SaveToStream(Pages, AStream, AOptions);
  finally
    Pages.Free;
  end;
end;

procedure TReport.ExportHwpx(const AFileName: string);
begin
  var Pages := Prepare;
  try
    TReportHwpx.SaveToFile(Pages, AFileName);
  finally
    Pages.Free;
  end;
end;

procedure TReport.ExportHwpx(AStream: TStream);
begin
  var Pages := Prepare;
  try
    TReportHwpx.SaveToStream(Pages, AStream);
  finally
    Pages.Free;
  end;
end;

procedure TReport.ExportExcel(const AFileName: string; ASheets: TReportExcelSheets);
begin
  var Pages := Prepare;
  try
    TReportExcel.SaveToFile(Pages, AFileName, ASheets);
  finally
    Pages.Free;
  end;
end;

procedure TReport.ExportExcel(AStream: TStream; ASheets: TReportExcelSheets);
begin
  var Pages := Prepare;
  try
    TReportExcel.SaveToStream(Pages, AStream, ASheets);
  finally
    Pages.Free;
  end;
end;
{$ENDREGION}

var
  PdfFilter, ExcelFilter, HwpxFilter: IPrintExportFilter;

var
  ReportResStrings: array[0..7] of TResStringItem;

initialization
  ReportResStrings[0].Res := @SReportNoTemplate; ReportResStrings[0].Name := 'SReportNoTemplate';
  ReportResStrings[1].Res := @SReportPdfCaption; ReportResStrings[1].Name := 'SReportPdfCaption';
  ReportResStrings[2].Res := @SReportPdfFilter; ReportResStrings[2].Name := 'SReportPdfFilter';
  ReportResStrings[3].Res := @SReportExcelCaption; ReportResStrings[3].Name := 'SReportExcelCaption';
  ReportResStrings[4].Res := @SReportExcelFilter; ReportResStrings[4].Name := 'SReportExcelFilter';
  ReportResStrings[5].Res := @SReportHwpxCaption; ReportResStrings[5].Name := 'SReportHwpxCaption';
  ReportResStrings[6].Res := @SReportHwpxFilter; ReportResStrings[6].Name := 'SReportHwpxFilter';
  ReportResStrings[7].Res := @SReportNoScripts; ReportResStrings[7].Name := 'SReportNoScripts';
  RegisterLangStrings('Vcl.Report', ReportResStrings);
  { another PDF writer stays }
  if TPrintExport.IndexOfExtension('.pdf') < 0 then
  begin
    PdfFilter := TPdfExportFilter.Create(TReportPdfOptions.Default);
    TPrintExport.RegisterFilter(PdfFilter);
  end;
  if TPrintExport.IndexOfExtension('.xlsx') < 0 then
  begin
    ExcelFilter := TExcelExportFilter.Create;
    TPrintExport.RegisterFilter(ExcelFilter);
  end;
  if TPrintExport.IndexOfExtension('.hwpx') < 0 then
  begin
    HwpxFilter := THwpxExportFilter.Create;
    TPrintExport.RegisterFilter(HwpxFilter);
  end;

finalization
  UnregisterLangStrings(ReportResStrings);
  { this package may go before the one that keeps them }
  TPrintExport.UnregisterFilter(PdfFilter);
  PdfFilter := nil;
  TPrintExport.UnregisterFilter(ExcelFilter);
  ExcelFilter := nil;
  TPrintExport.UnregisterFilter(HwpxFilter);
  HwpxFilter := nil;

end.
