{ TReport, its painter and printing, and the designer driven by the messages a mouse sends (2026-12-24).
  LUMI_REPORT_SHOTS: a folder for pictures of the page and of the designer. }
unit ReportScreenTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Zip,
  System.Classes,
  System.Types,
  System.Math,
  System.IOUtils,
  System.Variants,
  System.Lang,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.Direct2D,
  Vcl.Printers,
  Vcl.PrintExport,
  Vcl.PrintPreview,
  Vcl.Splitter,
  Vcl.Timers,
  Data.DB,
  Data.MemoryDataSet,
  Reporting.Data,
  Reporting.Model,
  Reporting.Pages,
  Reporting.Engine,
  Reporting.Pdf,
  Vcl.Report,
  Vcl.ReportPrompt,
  Vcl.Edit,
  Vcl.ComboBox,
  Vcl.CheckControls,
  Vcl.DateTimePicker,
  Vcl.ReportViewer,
  Vcl.ReportDesigner,
  Reporting.PdfCrypt,
  Reporting.Excel;
{$ENDREGION}

type
  TReportScreenTests = class(TTestCase)
  strict private
    FReport: TReport;
    FRows: TMemoryDataSet;
    FBandsSeen: Integer;
    FSender: TObject;
    FShown: TPrintPreviewForm;
    FPreviewed: Integer;
    procedure CloseShown(ASender: TObject);
    procedure BandPrinted(ASender: TObject; ABand: TReportBand; var APrint: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Painter_InkIsWhereTheEngineSays;
    procedure Painter_PictureOfAPage;
    procedure Barcodes_HaveBars;
    procedure Barcode_ThatCannotBe_SaysSo;
    procedure Report_PrintsItsDataSet;
    procedure Report_LeavesTheDataSetAsItWas;
    procedure Report_ForgetsAFreedDataSet;
    procedure Report_EventsNameTheComponent;
    procedure Report_WithoutTemplate_Raises;
    procedure Report_KeepsItsPropertiesInAStream;
    procedure Printable_StartsAtThePaperCorner;
    procedure Export_WholeAndPart;
    procedure Excel_BarsAndLines;
    procedure Charts_AreDrawn;
    procedure Preview_Opens;
  end;

  TReportDesignerTests = class(TTestCase)
  strict private
    FForm: TReportDesignerForm;
    FDots: Integer;
    { a point of a band, in millimetres from its left and top }
    function At(ABand: Integer; ALeft, ATop: Double): TPoint;
    procedure Send(AMessage: Cardinal; AKeys: WPARAM; const APoint: TPoint);
    procedure Drag(const AFrom, ATo: TPoint);
    procedure Click(const APoint: TPoint; AKeys: WPARAM = 0);
    procedure Key(AKey: Word);
    function Item(ABand, AItem: Integer): TReportItem;
    { a table of 3 by 3, 60 by 9 mm, on the band of the rows }
    function PlaceTable: TReportTableItem;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Click_SelectsTheItem;
    procedure Drag_MovesOnTheGrid;
    procedure Drag_At150Percent;
    procedure Drag_ToAnotherBand;
    procedure Drag_AHandleResizes;
    procedure Drag_ABandsEdge;
    procedure Rubber_SelectsWhatItTouches;
    procedure Insert_DrawsANewItem;
    procedure Escape_PutsBackADrag;
    procedure Keys_MoveAndResize;
    procedure Undo_AndRedo;
    procedure Copy_AndPaste;
    procedure Paste_OfSomethingElse_DoesNothing;
    procedure Delete_ItemAndBand;
    procedure Align_AndSameSize;
    procedure Bands_OfADataBand;
    procedure Field_BecomesAText;
    procedure Inspector_ChangeIsAStep;
    procedure Table_CellsByClickAndKeys;
    procedure Table_MergeRowsAndColumns;
    procedure Table_DragsItsBorders;
    procedure Table_FromFields;
    procedure Table_InsertAndUndo;
    procedure Chart_InsertShowsASample;
    procedure Text_SurvivesTheDesigner;
    procedure EmptyTemplate_StartsWithBands;
    procedure File_IsKeptAndSaved;
    procedure Embed_PutsThePartsInAnotherWindow;
    procedure PictureOfTheDesigner;
  end;

  TReportViewerTests = class(TTestCase)
  strict private
    FForm: TForm;
    FReport: TReport;
    FViewer: TReportViewer;
    FPageChanges: Integer;
    FTold: string;
    procedure LinkClicked(ASender: TObject; const ATarget: string);
    procedure Asked(ASender: TObject; ADocument: TReportDocument; var AAccepted, AHandled: Boolean);
    procedure PageChanged(ASender: TObject);
    procedure Send(AMessage: Cardinal; AKeys: WPARAM; AX, AY: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Empty_HasNoPages;
    procedure Load_ShowsThePages;
    procedure PageNumber_GoesAndStaysInRange;
    procedure Scroll_ChangesThePage;
    procedure Zoom_AndFitting;
    procedure Resize_KeepsThePage;
    procedure Reload_KeepsThePage;
    procedure Find_GoesRoundBothWays;
    procedure Drag_MovesTheSheet;
    procedure Select_ChoosesTheText;
    procedure Prompt_AsksTheParameters;
    procedure Prompt_ByTheApplication;
    procedure Keys_Turn;
    procedure FreedReport_LeavesThePages;
    procedure Export_WritesThePages;
    procedure Language_ChangesTheHints;
    procedure WithoutTheBar_AllIsPages;
    procedure Stream_KeepsTheProperties;
    procedure Links_AreToldToTheApplication;
    procedure Outline_GoesToItsPlace;
    procedure Thumbnails_GoToTheirPage;
    procedure PictureOfTheViewer;
  end;

implementation

const
  Template =
    '{"report":1,"title":"Sales","paper":"A4","marginLeft":10,"marginTop":10,"marginRight":10,"marginBottom":10,' +
    '"bands":[' +
    '{"type":"pageHeader","name":"head","height":14,"items":[' +
    '{"type":"text","name":"caption","left":0,"top":0,"width":80,"height":10,"text":"매출 현황 Sales","fontSize":18,"bold":true},' +
    '{"type":"barcode","name":"code","left":140,"top":0,"width":40,"height":12,"symbology":"Code128","text":"A-1024"}]},' +
    '{"type":"data","name":"rows","table":"sales","height":8,"items":[' +
    '{"type":"text","name":"product","left":0,"top":0,"width":60,"height":8,"text":"[product]"},' +
    '{"type":"text","name":"amount","left":60,"top":0,"width":40,"height":8,"horzAlign":"right","text":"[amount]"}]},' +
    '{"type":"pageFooter","name":"foot","height":10,"items":[]}],' +
    '"sampleData":{"sales":[{"product":"연필 pencil","amount":1200},{"product":"공책 notebook","amount":3500}]}}';

function ShotFolder: string;
begin
  Result := GetEnvironmentVariable('LUMI_REPORT_SHOTS');
end;

{ the pages of a template over its own sample }
function PagesOf(const ATemplate: string): TReportPages;
begin
  var Document := TReportDocument.Create;
  var Rows := TReportData.Create;
  try
    Document.LoadFromText(ATemplate);
    if Document.SampleData <> nil then
      Rows.AddJson(Document.SampleData);
    var Engine := TReportEngine.Create(Document, Rows);
    try
      Result := Engine.Run;
    finally
      Engine.Free;
    end;
  finally
    Rows.Free;
    Document.Free;
  end;
end;

function TextMark(APages: TReportPages; const AText: string; out AMark: TReportMark): Boolean;
begin
  for var Mark in APages[0].Marks do
    if (Mark.Kind = rmText) and Mark.Text.Contains(AText) then
    begin
      AMark := Mark;
      Exit(True);
    end;
  Result := False;
end;

{$REGION 'TReportScreenTests'}
procedure TReportScreenTests.SetUp;
begin
  inherited;
  FBandsSeen := 0;
  FSender := nil;
  FShown := nil;
  FPreviewed := 0;
  FRows := TMemoryDataSet.Create(nil);
  FRows.AddField('product', ftWideString, 40);
  FRows.AddField('amount', ftFloat);
  FRows.Open;
  FRows.AppendRecord(['지우개', 700]);
  FRows.AppendRecord(['eraser', 900]);
  FRows.First;
  FReport := TReport.Create(nil);
  FReport.Template.Text := Template;
  FReport.DataSets.Add(FRows, 'sales');
end;

procedure TReportScreenTests.TearDown;
begin
  FreeAndNil(FReport);
  FreeAndNil(FRows);
  inherited;
end;

procedure TReportScreenTests.BandPrinted(ASender: TObject; ABand: TReportBand; var APrint: Boolean);
begin
  Inc(FBandsSeen);
  FSender := ASender;
  APrint := ABand.Kind <> rbPageHeader;
end;

procedure TReportScreenTests.Painter_InkIsWhereTheEngineSays;
const
  PerMm = 8;
begin
  var Pages := PagesOf(Template);
  try
    var Mark: TReportMark;
    Chk.IsTrue(TextMark(Pages, 'Sales', Mark), 'the caption is on the page');

    var Canvas := TD2DBitmapCanvas.Create(210 * PerMm, 60 * PerMm);
    try
      Canvas.BeginDraw;
      Canvas.Clear(clWhite);
      var Painter := TReportPainter.Create(Pages);
      try
        Painter.Paint(Canvas, Pages[0], TPointF.Create(0, 0), PerMm);
      finally
        Painter.Free;
      end;
      Canvas.EndDraw;

      { the ink of the caption's row, left of the barcode }
      var Left := MaxInt;
      var Right := 0;
      var Bottom := 0;
      for var J := 10 * PerMm to 22 * PerMm do
        for var I := 0 to 140 * PerMm do
          if (Canvas.SnapshotPixel(I, J) and $FF) < 128 then
          begin
            Left := Min(Left, I);
            Right := Max(Right, I);
            Bottom := Max(Bottom, J);
          end;
      Chk.IsTrue(Right > 0, 'there is ink');
      Chk.AreEqual(Mark.Bounds.Left, Left / PerMm, 1.0, 'left of the text');
      Chk.AreEqual(Mark.Bounds.Right, Right / PerMm, 1.0, 'right of the text');
      { a line on its baseline; nothing in it hangs far below }
      Chk.AreEqual(Mark.Bounds.Top, Bottom / PerMm, 1.6, 'the baseline');
    finally
      Canvas.Free;
    end;
  finally
    Pages.Free;
  end;
end;

procedure TReportScreenTests.Painter_PictureOfAPage;
begin
  if ShotFolder = '' then
    Exit;
  var Pages := PagesOf(Template);
  var Canvas := TD2DBitmapCanvas.Create(1260, 480);
  var Painter := TReportPainter.Create(Pages);
  try
    Canvas.BeginDraw;
    Canvas.Clear(clWhite);
    Painter.Paint(Canvas, Pages[0], TPointF.Create(0, 0), 6);
    Canvas.EndDraw;
    Canvas.SaveToPng(TPath.Combine(ShotFolder, 'page.png'));
  finally
    Painter.Free;
    Canvas.Free;
    Pages.Free;
  end;
end;

function BarcodeTemplate(const ASymbology, AText: string): string;
begin
  Result := '{"report":1,"bands":[{"type":"title","height":40,"items":[{"type":"barcode","name":"code",' +
    '"left":10,"top":0,"width":30,"height":30,"symbology":"' + ASymbology + '","text":"' + AText + '"}]}]}';
end;

procedure TReportScreenTests.Barcodes_HaveBars;
begin
  for var Symbology in ['Code128', 'Code39', 'EAN13', 'QRCode', 'DataMatrix', 'Pdf417'] do
  begin
    var Pages := PagesOf(BarcodeTemplate(Symbology, if Symbology = 'EAN13' then '8801234567893' else 'LUMI2026'));
    try
      var Bars := 0;
      for var Mark in Pages[0].Marks do
        if Mark.Kind = rmBars then
        begin
          Bars := Length(Mark.Bars);
          Chk.IsTrue((Mark.Bounds.Width <= 30.01) and (Mark.Bounds.Height <= 30.01), Symbology + ' in its box');
          for var Bar in Mark.Bars do
            Chk.IsTrue((Bar.Left >= Mark.Bounds.Left - 0.01) and (Bar.Right <= Mark.Bounds.Right + 0.01),
              Symbology + ': a bar out of the box');
        end;
      Chk.IsTrue(Bars > 10, Symbology + ' has bars: ' + IntToStr(Bars) + ' ' + Pages.Warnings.Text);
    finally
      Pages.Free;
    end;
  end;
end;

procedure TReportScreenTests.Barcode_ThatCannotBe_SaysSo;
begin
  var Pages := PagesOf(BarcodeTemplate('EAN13', 'letters'));
  try
    var Bars := 0;
    for var Mark in Pages[0].Marks do
      if Mark.Kind = rmBars then
        Inc(Bars);
    Chk.AreEqual(0, Bars, 'no bars');
    Chk.AreEqual(1, Pages.Warnings.Count, 'the reason is in the warnings');
  finally
    Pages.Free;
  end;
end;

procedure TReportScreenTests.Report_PrintsItsDataSet;
begin
  var Pages := FReport.Prepare;
  try
    Chk.AreEqual(1, Pages.Count, 'pages');
    var Mark: TReportMark;
    Chk.IsTrue(TextMark(Pages, '지우개', Mark), 'a row of the dataset');
    Chk.IsTrue(TextMark(Pages, '900', Mark), 'another');
    Chk.IsFalse(TextMark(Pages, 'pencil', Mark), 'the sample is for the designer alone');
  finally
    Pages.Free;
  end;
end;

procedure TReportScreenTests.Report_LeavesTheDataSetAsItWas;
begin
  FRows.Last;
  var Before: string := FRows.FieldByName('product').AsString;
  FReport.Prepare.Free;
  Chk.IsTrue(FRows.Active, 'open');
  Chk.AreEqual(Before, FRows.FieldByName('product').AsString, 'on the row it was on');
end;

procedure TReportScreenTests.Report_ForgetsAFreedDataSet;
begin
  FreeAndNil(FRows);
  Chk.IsNull(FReport.DataSets[0].DataSet, 'the item lets go');
end;

procedure TReportScreenTests.Report_EventsNameTheComponent;
begin
  FReport.OnBandPrint := BandPrinted;
  var Pages := FReport.Prepare;
  try
    Chk.IsTrue(FBandsSeen >= 3, 'every band asked');
    Chk.IsTrue(FSender = FReport, 'the component is the sender');
    var Mark: TReportMark;
    Chk.IsFalse(TextMark(Pages, 'Sales', Mark), 'the header was refused');
  finally
    Pages.Free;
  end;
end;

procedure TReportScreenTests.Report_WithoutTemplate_Raises;
begin
  FReport.Template.Clear;
  Chk.WillRaise(
    procedure
    begin
      FReport.Prepare.Free;
    end, EReportTemplate);
end;

procedure TReportScreenTests.Report_KeepsItsPropertiesInAStream;
begin
  var Stream := TMemoryStream.Create;
  var Read := TReport.Create(nil);
  try
    FReport.ConfirmPrinter := False;
    Stream.WriteComponent(FReport);
    Stream.Position := 0;
    Stream.ReadComponent(Read);
    Chk.AreEqual(FReport.Template.Text, Read.Template.Text, 'the template');
    Chk.AreEqual(1, Read.DataSets.Count, 'the datasets');
    Chk.AreEqual('sales', Read.DataSets[0].TableName, 'the table name');
    Chk.IsFalse(Read.ConfirmPrinter, 'ConfirmPrinter');
  finally
    Read.Free;
    Stream.Free;
  end;
end;

{ a printer that cannot print 5 mm of the edge: its page starts there, and the report's 10 mm margin is 5 mm in }
procedure TReportScreenTests.Printable_StartsAtThePaperCorner;
const
  PerMm = 96 / 25.4;
begin
  var Pages := PagesOf('{"report":1,"marginLeft":10,"marginTop":10,"marginRight":10,"marginBottom":10,"bands":[' +
    '{"type":"title","height":20,"items":[{"type":"shape","left":0,"top":0,"width":20,"height":20,' +
    '"fill":"#000000"}]}]}');
  try
    var Printed := ReportPrintable(Pages);
    var Info := Default(TPrintPageInfo);
    Info.PageIndex := 1;
    Info.PageCount := 1;
    Info.PaperWidthMM := 210;
    Info.PaperHeightMM := 297;
    Info.PageRect := RectF(0, 0, 200 * PerMm, 287 * PerMm);
    Info.ContentRect := RectF(20 * PerMm, 20 * PerMm, 180 * PerMm, 267 * PerMm);
    Chk.AreEqual(1, Printed.PreparePrint(Info), 'one page');

    var Canvas := TD2DBitmapCanvas.Create(400, 400);
    try
      Canvas.BeginDraw;
      Canvas.Clear(clWhite);
      Printed.PrintPage(Canvas, Info);
      Canvas.EndDraw;
      var First := 0;
      while (First < 399) and ((Canvas.SnapshotPixel(First, 60) and $FF) > 128) do
        Inc(First);
      Chk.AreEqual(5.0, First / PerMm, 0.4, 'the box from the printable edge');
    finally
      Canvas.Free;
    end;
    Printed := nil;
  finally
    Pages.Free;
  end;
end;

procedure TReportScreenTests.Export_WholeAndPart;

  { how many pages the file says it has }
  function PagesIn(const AFileName: string): Integer;
  begin
    var Text := TEncoding.ANSI.GetString(TFile.ReadAllBytes(AFileName));
    Chk.AreEqual('%PDF', Copy(Text, 1, 4), 'a PDF file');
    var Place := Pos('/Count ', Text);
Result := StrToIntDef(Copy(Text, Place + 7, Pos('/Kids', Text) - Place - 7), -1);
  end;

begin
  FReport.Template.Text := '{"report":1,"title":"t","bands":[{"type":"data","table":"sales","height":8,' +
    '"items":[{"type":"text","left":0,"top":0,"width":60,"height":8,"text":"[product]"}],"bands":[' +
    '{"type":"groupHeader","expression":"product","newPage":true,"height":5}]}]}';
  FRows.AppendRecord(['third', 1]);
  var FileName := TPath.Combine(ExtractFilePath(ParamStr(0)), 'report-export.pdf');
  var Pages := FReport.Prepare;
  try
    var Filter := TPrintExport.IndexOfExtension('.pdf');
    Chk.IsTrue(Filter >= 0, 'a PDF filter');
    var Printed := ReportPrintable(Pages);
    var Options := ReportPrintOptions(Pages);
    Chk.AreEqual(1, TPrintExport.Execute(Filter, Printed, Options, FileName, 96), 'one file');
    Chk.AreEqual(3, PagesIn(FileName), 'every page');
    var WholeSize := TFile.GetSize(FileName);
    Chk.IsTrue(WholeSize > 1000, 'with something in it');

    { a page of them: as drawn }
    Options.FromPage := 2;
    Options.ToPage := 2;
    Chk.AreEqual(1, TPrintExport.Execute(Filter, Printed, Options, FileName, 96), 'one file again');
    Chk.AreEqual(1, PagesIn(FileName), 'the page asked for');

    { a workbook of a report; none of a control's print }
    var Workbook := ChangeFileExt(FileName, '.xlsx');
    Filter := TPrintExport.IndexOfExtension('.xlsx');
    Chk.IsTrue(Filter >= 0, 'an Excel filter');
    Chk.AreEqual(1, TPrintExport.Execute(Filter, Printed, Options, Workbook, 96), 'a workbook');
    Chk.IsTrue(TZipFile.IsValid(Workbook), 'a whole one');
    Chk.AreEqual(TPrintExport.Count, Integer(Length(TPrintExport.FiltersFor(Printed))), 'every filter for a report');
    Chk.AreEqual(TPrintExport.Count - 1, Integer(Length(TPrintExport.FiltersFor(nil))), 'not for others');
    System.SysUtils.DeleteFile(Workbook);
    Printed := nil;
  finally
    Pages.Free;
  end;

  FReport.ExportPdf(FileName, TReportPdfProtection.WithPassword('1234'));
  Chk.Contains(TEncoding.ANSI.GetString(TFile.ReadAllBytes(FileName)), '/Encrypt ', 'with a password');
  FReport.ExportPdf(FileName);
  Chk.AreEqual(3, PagesIn(FileName), 'by the component');
  var Stream := TMemoryStream.Create;
  try
    FReport.ExportPdf(Stream);
    Chk.IsTrue(Stream.Size > 1000, 'the same on a stream');
  finally
    Stream.Free;
  end;
  System.SysUtils.DeleteFile(FileName);
end;

procedure TReportScreenTests.Excel_BarsAndLines;
begin
  var Pages := PagesOf(Template.Replace('{"type":"pageFooter","name":"foot","height":10,"items":[]}',
    '{"type":"pageFooter","name":"foot","height":10,"items":[{"type":"line","left":0,"top":1,"width":190,"height":0,' +
    '"frameWidth":0.5},{"type":"barcode","left":0,"top":2,"width":8,"height":8,"symbology":"QRCode","text":"A"}]}'));
  var FileName := TPath.Combine(ExtractFilePath(ParamStr(0)), 'excel-bars.xlsx');
  var Workbook := TZipFile.Create;
  try
    TReportExcel.SaveToFile(Pages, FileName);
    Chk.AreEqual('', Pages.Warnings.Text, 'nothing left out');
    Workbook.Open(FileName, zmRead);
    Chk.IsTrue(Workbook.IndexOf('xl/media/image2.png') >= 0, 'both barcodes');
    var Bytes: TBytes;
    Workbook.Read('xl/media/image1.png', Bytes);
    Chk.AreEqual($89, Integer(Bytes[0]), 'a PNG');
    Workbook.Read('xl/worksheets/sheet1.xml', Bytes);
    Chk.Contains(TEncoding.UTF8.GetString(Bytes), '<drawing r:id="rId1"/>', 'on the sheet');
    Workbook.Read('xl/styles.xml', Bytes);
    Chk.Contains(TEncoding.UTF8.GetString(Bytes), 'style="medium"', 'the line');
    Workbook.Close;
    if ShotFolder <> '' then
      TFile.Copy(FileName, TPath.Combine(ShotFolder, 'report.xlsx'), True);
    System.SysUtils.DeleteFile(FileName);
  finally
    Workbook.Free;
    Pages.Free;
  end;
end;

procedure TReportScreenTests.Charts_AreDrawn;
const
  Kinds: array[0..7] of string = ('"kind":"column","showValues":true', '"kind":"column","stacked":true,"showValues":true',
    '"kind":"bar"', '"kind":"line"', '"kind":"area"', '"kind":"area","stacked":true', '"kind":"pie"', '"kind":"donut"');
begin
  var Items := '';
  for var I := 0 to High(Kinds) do
    Items := Items + (if I = 0 then '' else ',') + Format('{"type":"chart","left":%d,"top":%d,"width":90,"height":62,' +
      '"table":"t","category":"m","values":["a|매출","b|비용"],"format":"#,##0","title":"%d분기","fontSize":8,' +
      '"colors":["#1F6FEB"],"frame":["left","top","right","bottom"],%s}', [I mod 2 * 95, I div 2 * 66, I + 1, Kinds[I]]);
  var Pages := PagesOf('{"report":1,"bands":[{"type":"title","height":270,"items":[' + Items + ']}],"sampleData":{"t":[' +
    '{"m":"1월","a":1200,"b":-300},{"m":"2월","a":1900,"b":800},{"m":"3월","a":1500,"b":650},{"m":"4월","a":2300,"b":900}]}}');
  try
    Chk.AreEqual('', Pages.Warnings.Text, 'no warnings');
    var Pictures := 0;
    for var Mark in Pages[0].Marks do
      if Mark.Kind = rmImage then
      begin
        Inc(Pictures);
        var Width, Height: Integer;
        var Pixels: TArray<Cardinal>;
        Chk.IsTrue(DecodeImageToBuffer(Pages.Images[Mark.Image], Width, Height, Pixels), 'a picture');
        Chk.AreEqual(90 / 25.4 * 300, Width, 2, 'as fine as print');
        { its own blue: in the columns, the lines and the slices }
        var Blue := 0;
        for var Pixel in Pixels do
          if Pixel and $FFFFFF = $1F6FEB then
            Inc(Blue);
        Chk.IsTrue(Blue > 500, Format('chart %d is drawn: %d', [Pictures, Blue]));
      end;
    Chk.AreEqual(Length(Kinds), Pictures, 'one each');
    if ShotFolder <> '' then
      TReportPdf.SaveToFile(Pages, TPath.Combine(ShotFolder, 'charts.pdf'));
  finally
    Pages.Free;
  end;
end;

procedure TReportScreenTests.CloseShown(ASender: TObject);
begin
  if FShown = nil then
    Exit;
  TTimer(ASender).Enabled := False;
  FPreviewed := FShown.PageCount;
  if ShotFolder <> '' then
    FShown.SaveScreenshot(TPath.Combine(ShotFolder, 'preview.bmp'));
  FShown.ModalResult := mrCancel;
end;

procedure TReportScreenTests.Preview_Opens;
begin
  var Timer := TTimer.Create(nil);
  try
    Timer.Interval := 700;
    Timer.OnTimer := CloseShown;
    Timer.Enabled := True;
    RegisterPreviewExtender(
      procedure(AForm: TPrintPreviewForm)
      begin
        FShown := AForm;
      end);
    FReport.Preview;
    Chk.AreEqual(1, FPreviewed, 'the window with its page');
  finally
    RegisterPreviewExtender(nil);
    Timer.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TReportDesignerTests'}
procedure TReportDesignerTests.SetUp;
begin
  inherited;
  FForm := TReportDesignerForm.CreateNew(nil);
  FForm.Open(Template, nil);
  { shown, for the layout and the focus; no test run takes the foreground (LumiTests) }
  FForm.Show;
  Application.ProcessMessages;
  FForm.Surface.SetFocus;
  FDots := GetDpiForWindow(FForm.Handle);
end;

procedure TReportDesignerTests.TearDown;
begin
  FreeAndNil(FForm);
  inherited;
end;

function TReportDesignerTests.At(ABand: Integer; ALeft, ATop: Double): TPoint;
begin
  Result := FForm.Surface.PointOf(FForm.Document.Bands[ABand], ALeft, ATop);
end;

function TReportDesignerTests.Item(ABand, AItem: Integer): TReportItem;
begin
  Result := FForm.Document.Bands[ABand].Items[AItem];
end;

{ as the window gets them: the controls have no window of their own }
procedure TReportDesignerTests.Send(AMessage: Cardinal; AKeys: WPARAM; const APoint: TPoint);
begin
  var InForm := FForm.ScreenToClient(FForm.Surface.ClientToScreen(APoint));
  { a window's messages are in its device's dots }
  SendMessage(FForm.Handle, AMessage, AKeys, MakeLong(Word(MulDiv(InForm.X, FDots, 96)),
    Word(MulDiv(InForm.Y, FDots, 96))));
end;

procedure TReportDesignerTests.Drag(const AFrom, ATo: TPoint);
begin
  Send(WM_LBUTTONDOWN, MK_LBUTTON, AFrom);
  Send(WM_MOUSEMOVE, MK_LBUTTON, Point((AFrom.X + ATo.X) div 2, (AFrom.Y + ATo.Y) div 2));
  Send(WM_MOUSEMOVE, MK_LBUTTON, ATo);
  Send(WM_LBUTTONUP, 0, ATo);
end;

procedure TReportDesignerTests.Click(const APoint: TPoint; AKeys: WPARAM);
begin
  Send(WM_LBUTTONDOWN, MK_LBUTTON or AKeys, APoint);
  Send(WM_LBUTTONUP, AKeys, APoint);
end;

procedure TReportDesignerTests.Key(AKey: Word);
begin
  SendMessage(FForm.Handle, WM_KEYDOWN, AKey, 0);
  SendMessage(FForm.Handle, WM_KEYUP, AKey, 0);
end;

procedure TReportDesignerTests.Click_SelectsTheItem;
begin
  Click(At(0, 20, 5));
  Chk.IsTrue(FForm.Surface.Selected[0] = Item(0, 0), 'the caption');
  Chk.IsTrue(FForm.Inspector.Component = Item(0, 0), 'in the inspector');
  FForm.Surface.Select(Item(0, 1), True);
  Chk.AreEqual(2, FForm.Surface.Selected.Count, 'added: both');
  Click(At(1, 120, 5));
  Chk.IsTrue(FForm.Surface.Selected[0] = FForm.Document.Bands[1], 'nothing there: the band');
end;

procedure TReportDesignerTests.Drag_MovesOnTheGrid;
begin
  Drag(At(0, 20, 5), At(0, 32.3, 7.2));
  Chk.AreEqual(12, Item(0, 0).Left, 0.001, 'left');
  Chk.AreEqual(2, Item(0, 0).Top, 0.001, 'top');
end;

procedure TReportDesignerTests.Drag_At150Percent;
begin
  var Area := Rect(0, 0, 1650, 1080);
  SendMessage(FForm.Handle, WM_DPICHANGED, MakeWParam(144, 144), LPARAM(@Area));
  Application.ProcessMessages;
  FDots := 144;
  Drag(At(0, 20, 5), At(0, 30, 5));
  Chk.AreEqual(10, Item(0, 0).Left, 0.001, 'ten millimetres are ten');
end;

procedure TReportDesignerTests.Drag_ToAnotherBand;
begin
  var Moved := Item(0, 0);
  Moved.Height := 6;
  FForm.Surface.DocumentChanged;
  Drag(At(0, 20, 3), At(1, 125, 3));
  Chk.AreEqual(1, FForm.Document.Bands[0].Items.Count, 'gone from the header');
  Chk.IsTrue(FForm.Document.Bands[1].Items.Last = Moved, 'on the data band');
  Chk.AreEqual(0, Moved.Top, 1.01, 'at the place it was dropped');
end;

procedure TReportDesignerTests.Drag_AHandleResizes;
begin
  Click(At(0, 20, 5));
  Drag(At(0, 80, 10), At(0, 90, 12));
  Chk.AreEqual(90, Item(0, 0).Width, 0.001, 'width');
  Chk.AreEqual(12, Item(0, 0).Height, 0.001, 'height');
  Drag(At(0, 0, 6), At(0, 10, 6));
  Chk.AreEqual(10, Item(0, 0).Left, 0.001, 'the left side');
  Chk.AreEqual(80, Item(0, 0).Width, 0.001, 'the right one stays');
end;

procedure TReportDesignerTests.Drag_ABandsEdge;
begin
  Drag(At(1, 120, 8), At(1, 120, 15));
  Chk.AreEqual(15, FForm.Document.Bands[1].Height, 0.001, 'the band is higher');
end;

procedure TReportDesignerTests.Rubber_SelectsWhatItTouches;
begin
  Drag(At(1, 110, 4), At(1, 30, 6));
  Chk.AreEqual(2, FForm.Surface.Selected.Count, 'both texts');
end;

procedure TReportDesignerTests.Insert_DrawsANewItem;
begin
  FForm.Surface.InsertClass := TReportShapeItem;
  Drag(At(1, 120, 2), At(1, 140, 6));
  var Added := FForm.Document.Bands[1].Items.Last;
  Chk.IsTrue(Added is TReportShapeItem, 'a shape');
  Chk.AreEqual(120, Added.Left, 0.001, 'left');
  Chk.AreEqual(20, Added.Width, 0.001, 'width');
  Chk.AreEqual(4, Added.Height, 0.001, 'height');
  Chk.IsTrue(FForm.Surface.InsertClass = nil, 'one at a time');
  FForm.Undo;
  Chk.AreEqual(2, FForm.Document.Bands[1].Items.Count, 'one step to undo');
end;

procedure TReportDesignerTests.Escape_PutsBackADrag;
begin
  var From := At(0, 20, 5);
  Send(WM_LBUTTONDOWN, MK_LBUTTON, From);
  Send(WM_MOUSEMOVE, MK_LBUTTON, Point(From.X + 60, From.Y));
  Chk.IsTrue(Item(0, 0).Left > 0, 'on its way');
  Key(VK_ESCAPE);
  Chk.AreEqual(0, Item(0, 0).Left, 0.001, 'where it was');
  Send(WM_LBUTTONUP, 0, Point(From.X + 60, From.Y));
  Chk.AreEqual(0, Item(0, 0).Left, 0.001, 'and it stays');
end;

procedure TReportDesignerTests.Keys_MoveAndResize;
begin
  Click(At(0, 20, 5));
  Key(VK_RIGHT);
  Key(VK_DOWN);
  Chk.AreEqual(1, Item(0, 0).Left, 0.001, 'right');
  Chk.AreEqual(1, Item(0, 0).Top, 0.001, 'down');
  FForm.Surface.ResizeSelected(5, 0);
  Chk.AreEqual(85, Item(0, 0).Width, 0.001, 'wider');
end;

procedure TReportDesignerTests.Undo_AndRedo;
begin
  var Before := FForm.TemplateText;
  Drag(At(0, 20, 5), At(0, 40, 5));
  var After := FForm.TemplateText;
  Chk.AreNotEqual(Before, After, 'changed');
  FForm.Undo;
  Chk.AreEqual(Before, FForm.TemplateText, 'undone');
  Chk.IsTrue(FForm.Surface.Selected[0] = Item(0, 0), 'the same item is still chosen');
  Chk.IsFalse(FForm.Changed, 'nothing to lose');
  FForm.Redo;
  Chk.AreEqual(After, FForm.TemplateText, 'done again');
  FForm.Redo;
  Chk.AreEqual(After, FForm.TemplateText, 'nothing more');
end;

procedure TReportDesignerTests.Copy_AndPaste;
begin
  Click(At(0, 20, 5));
  var Text := FForm.SelectedText;
  FForm.PasteText(Text);
  Chk.AreEqual(3, FForm.Document.Bands[0].Items.Count, 'one more');
  var Added := FForm.Document.Bands[0].Items.Last;
  Chk.AreEqual('매출 현황 Sales', TReportTextItem(Added).Text, 'the same text');
  Chk.IsTrue(Added.Left > 0, 'beside the first');
  Chk.AreNotEqual('caption', Added.Name, 'a name of its own');
end;

procedure TReportDesignerTests.Paste_OfSomethingElse_DoesNothing;
begin
  var Before := FForm.TemplateText;
  FForm.PasteText('a sentence');
  FForm.PasteText('{"other": 1}');
  FForm.PasteText('"reportItems"');
  FForm.PasteText('{"reportItems": [broken');
  Chk.AreEqual(Before, FForm.TemplateText, 'unchanged');
end;

procedure TReportDesignerTests.Delete_ItemAndBand;
begin
  Click(At(0, 20, 5));
  FForm.DeleteSelected;
  Chk.AreEqual(1, FForm.Document.Bands[0].Items.Count, 'the item');
  FForm.Surface.Select(FForm.Document.Bands[1]);
  FForm.DeleteSelected;
  Chk.AreEqual(2, FForm.Document.Bands.Count, 'the band with its items');
  FForm.Surface.Select(FForm.Document);
  FForm.DeleteSelected;
  Chk.AreEqual(2, FForm.Document.Bands.Count, 'the report itself stays');
  FForm.Undo;
  FForm.Undo;
  Chk.AreEqual(2, FForm.Document.Bands[0].Items.Count, 'all back');
  Chk.AreEqual(3, FForm.Document.Bands.Count, 'the band too');
end;

procedure TReportDesignerTests.Align_AndSameSize;
begin
  Click(At(1, 20, 4));
  FForm.Surface.Select(Item(1, 1), True);
  FForm.AlignSelected(True, 1);
  Chk.AreEqual(20, Item(1, 1).Left, 0.001, 'right sides together');
  FForm.SameSize(True);
  Chk.AreEqual(60, Item(1, 1).Width, 0.001, 'as wide as the first');
end;

procedure TReportDesignerTests.Bands_OfADataBand;
begin
  FForm.Surface.Select(FForm.Document.Bands[1]);
  FForm.AddBand(rbGroupHeader);
  Chk.AreEqual(1, FForm.Document.Bands[1].Bands.Count, 'under the data band');
  Chk.AreEqual('product', FForm.Document.Bands[1].Bands[0].Expression, 'grouped by the first column');
  FForm.AddBand(rbSummary);
  Chk.AreEqual(4, FForm.Document.Bands.Count, 'a summary beside the others');
  FForm.Undo;
  FForm.Undo;
  Chk.AreEqual(0, FForm.Document.Bands[1].Bands.Count, 'undone');
end;

procedure TReportDesignerTests.Field_BecomesAText;
begin
  FForm.Surface.Select(FForm.Document.Bands[1]);
  FForm.AddField('amount');
  var Added := FForm.Document.Bands[1].Items.Last;
  Chk.AreEqual('[amount]', TReportTextItem(Added).Text, 'the field in brackets');
  Chk.AreEqual(100, Added.Left, 0.001, 'after the last one');
end;

procedure TReportDesignerTests.Inspector_ChangeIsAStep;
begin
  Click(At(0, 20, 5));
  Item(0, 0).Width := 50;
  FForm.Inspector.OnValueChanged(FForm.Inspector);
  Chk.IsTrue(FForm.Changed, 'a change');
  FForm.Undo;
  Chk.AreEqual(80, Item(0, 0).Width, 0.001, 'undone');
end;

function TReportDesignerTests.PlaceTable: TReportTableItem;
begin
  var Band := FForm.Document.Bands[1];
  Band.Height := 40;
  Result := TReportTableItem(Band.AddItem(TReportTableItem));
  Result.Top := 10;
  Result.Width := 60;
  Result.Height := 30;
  for var I := 0 to 2 do
  begin
    Result.Columns.Add(20);
    Result.AddRow(rkData, 10);
    for var J := 0 to 2 do
      Result.Rows[I].AddCell(Char(Ord('a') + I * 3 + J));
  end;
  FForm.Surface.DocumentChanged;
end;

procedure TReportDesignerTests.Table_CellsByClickAndKeys;
begin
  var Table := PlaceTable;
  Click(At(1, 10, 15));
  Chk.IsTrue(FForm.Surface.Selected[0] = Table, 'the table first');
  Click(At(1, 30, 25));
  Chk.IsTrue(FForm.Surface.Selected[0] = Table.Rows[1].Cells[1], 'then its cell');
  Chk.IsTrue(FForm.Inspector.Component = Table.Rows[1].Cells[1], 'in the inspector');
  Key(VK_RIGHT);
  Chk.IsTrue(FForm.Surface.Selected[0] = Table.Rows[1].Cells[2], 'to the right');
  Key(VK_DOWN);
  Chk.IsTrue(FForm.Surface.Selected[0] = Table.Rows[2].Cells[2], 'down');
  Key(VK_DOWN);
  Chk.IsTrue(FForm.Surface.Selected[0] = Table.Rows[2].Cells[2], 'no further');
  Key(VK_DELETE);
  Chk.AreEqual('', Table.Rows[2].Cells[2].Text, 'Delete empties the cell');
  Chk.AreEqual(3, Table.Rows[2].Cells.Count, 'and leaves it there');
  Click(At(1, 120, 5));
  Chk.IsTrue(FForm.Surface.Selected[0] = FForm.Document.Bands[1], 'outside: the band');
end;

procedure TReportDesignerTests.Table_MergeRowsAndColumns;
begin
  var Table := PlaceTable;
  Click(At(1, 10, 15));
  Click(At(1, 10, 15));
  { Shift is read from the keyboard: added as the click would }
  FForm.Surface.Select(Table.Rows[1].Cells[1], True);
  Chk.AreEqual(2, Integer(Length(FForm.Surface.SelectedCells)), 'two cells');
  FForm.MergeSelected;
  Chk.AreEqual(2, Table.Rows[0].Cells[0].RowSpan, 'over two rows');
  Chk.AreEqual(2, Table.Rows[0].Cells[0].ColumnSpan, 'over two columns');
  Chk.IsTrue(FForm.Surface.Selected[0] = Table.Rows[0].Cells[0], 'it stays selected');

  FForm.InsertTableRow(True);
  Chk.AreEqual(4, Table.Rows.Count, 'a row under it');
  FForm.InsertTableColumn(False);
  Chk.AreEqual(4, Table.Columns.Count, 'a column before it');
  FForm.SetRowKind(rkHeader);
  Chk.IsTrue((Table.Rows[0].Kind = rkHeader) and (Table.Rows[1].Kind = rkHeader) and (Table.Rows[2].Kind = rkData),
    'both of its rows');
  FForm.ToggleMergeSame;
  Chk.IsTrue(TReportTableCell(FForm.Surface.Selected[0]).MergeSame, 'equal values merged');

  FForm.Undo;
  FForm.Undo;
  FForm.Undo;
  Table := TReportTableItem(FForm.Document.Bands[1].Items.Last);
  Chk.AreEqual(3, Table.Columns.Count, 'undone');
  Chk.IsTrue(FForm.Surface.Selected[0] is TReportTableCell, 'a cell is selected still');
  FForm.SelectTableRow;
  Chk.IsTrue(FForm.Inspector.Component = Table.Rows[0], 'the row in the inspector');
  FForm.SplitSelected;
  Chk.AreEqual(2, Table.Rows[0].Cells[0].RowSpan, 'a row is not split');
  FForm.DeleteTableRow;
  Chk.AreEqual(3, Table.Rows.Count, 'the row gone');
  Chk.IsTrue(FForm.Surface.Selected[0] = Table, 'the table selected');
end;

procedure TReportDesignerTests.Table_DragsItsBorders;
begin
  var Table := PlaceTable;
  Click(At(1, 10, 15));
  Drag(At(1, 20, 15), At(1, 26, 15));
  Chk.AreEqual(26, Table.Columns[0], 0.05, 'the first column wider');
  Chk.AreEqual(14, Table.Columns[1], 0.05, 'the second narrower');
  Chk.AreEqual(60, Table.Width, 0.05, 'the table as it was');
  Drag(At(1, 10, 20), At(1, 10, 24));
  Chk.AreEqual(14, Table.Rows[0].Height, 0.05, 'the first row higher');
  Chk.AreEqual(34, Table.Height, 0.05, 'the table too');
  Drag(At(1, 10, 15), At(1, 15, 15));
  Chk.AreEqual(5, Table.Left, 0.05, 'by its inside it moves');
end;

procedure TReportDesignerTests.Table_FromFields;
begin
  FForm.Surface.Select(FForm.Document.Bands[1]);
  var Source := FForm.Document.Bands[1].Table;
  FForm.AddFieldTable(Source, ['product', 'amount']);
  var Table := FForm.Surface.SelectedTable;
  Chk.IsNotNull(Table, 'a table');
  Chk.AreEqual(Source, Table.Table, 'of the data');
  Chk.IsTrue(FForm.Surface.CurrentBand.Kind = rbSummary, 'after the rows of the same data');
  Chk.AreEqual('[amount]', Table.Rows[1].Cells[1].Text, 'the field');
  var Issues := TReportIssues.Create;
  try
    FForm.Document.Validate(Issues);
    Chk.AreEqual('', Issues.ToText, 'a good template');
  finally
    Issues.Free;
  end;
end;

procedure TReportDesignerTests.Table_InsertAndUndo;
begin
  FForm.Document.Bands[1].Height := 40;
  FForm.Surface.DocumentChanged;
  FForm.Surface.InsertClass := TReportTableItem;
  Drag(At(1, 10, 12), At(1, 70, 36));
  var Table := FForm.Surface.SelectedTable;
  Chk.IsNotNull(Table, 'inserted');
  Chk.AreEqual(9, Integer(Length(Table.Places)), 'three by three');
  Chk.AreEqual(60, Table.ColumnEdges[3], 0.05, 'as wide as drawn');
  if ShotFolder <> '' then
  begin
    FForm.Surface.Select(Table.MergeCells(Table.Rows[0].Cells[0], Table.Rows[1].Cells[1]));
    FForm.Surface.DocumentChanged;
    FForm.SaveScreenshot(TPath.Combine(ShotFolder, 'designer-table.bmp'));
  end;
  FForm.Undo;
  Chk.IsNull(FForm.Surface.SelectedTable, 'undone');
end;

procedure TReportDesignerTests.Chart_InsertShowsASample;
begin
  FForm.Document.Bands[1].Height := 60;
  FForm.Surface.DocumentChanged;
  FForm.Surface.InsertClass := TReportChartItem;
  Drag(At(1, 10, 12), At(1, 100, 56));
  Chk.IsTrue(FForm.Surface.Selected[0] is TReportChartItem, 'inserted');
  var Chart := TReportChartItem(FForm.Surface.Selected[0]);
  Chk.AreEqual('sales', Chart.Table, 'of the data its band has');
  FForm.AddField('product');
  FForm.AddField('amount');
  Chk.AreEqual('product', Chart.Category, 'the first field: its places');
  Chk.AreEqual('amount', Chart.Values.CommaText, 'then its values');
  if ShotFolder <> '' then
    FForm.SaveScreenshot(TPath.Combine(ShotFolder, 'designer-chart.bmp'));
end;

procedure TReportDesignerTests.Text_SurvivesTheDesigner;
begin
  var Document := TReportDocument.Create;
  try
    Document.LoadFromText(Template);
    Chk.AreEqual(Document.ToText, FForm.TemplateText, 'opened and read back');
  finally
    Document.Free;
  end;
end;

procedure TReportDesignerTests.EmptyTemplate_StartsWithBands;
begin
  FForm.Open('', nil);
  Chk.AreEqual(3, FForm.Document.Bands.Count, 'a header, rows, a footer');
end;

procedure TReportDesignerTests.Embed_PutsThePartsInAnotherWindow;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.Width := 900;
    Host.Height := 600;
    var Places: array[0..3] of TPanel;
    for var I := 0 to 3 do
    begin
      Places[I] := TPanel.Create(Host);
      Places[I].Parent := Host;
      Places[I].SetBounds(I * 220, 0, 210, 500);
    end;
    FForm.Hide;
    FForm.Embed(Places[0], Places[1], Places[2], Places[3]);
    Host.Show;
    Application.ProcessMessages;

    Chk.IsTrue(FForm.Surface.Parent = Places[0], 'the sheet is the host''s');
    Chk.IsTrue(FForm.Inspector.Parent = Places[3], 'and the properties');
    Chk.AreEqual(210, FForm.Surface.Width, 'filling its place');

    FForm.Surface.Select(FForm.Document.Bands[0].Items[0]);
    FForm.DeleteSelected;
    Chk.IsTrue(FForm.Changed, 'it works as before');
    FForm.PartsVisible := False;
    Chk.IsFalse(FForm.Inspector.Visible, 'another document''s turn');
    FForm.PartsVisible := True;

    { the parts go with the designer, not with the host }
    FreeAndNil(FForm);
    Chk.AreEqual(0, Places[0].ControlCount, 'nothing is left behind');
  finally
    Host.Free;
  end;
end;

procedure TReportDesignerTests.File_IsKeptAndSaved;
begin
  var Folder := TPath.Combine(TPath.GetTempPath, 'lumi-report-app-' + IntToStr(GetCurrentProcessId));
  ForceDirectories(Folder);
  try
    var FileName := TPath.Combine(Folder, 'one.lumireport');
    TFile.WriteAllText(FileName, Template, TEncoding.UTF8);

    FForm.LoadFile(FileName);
    Chk.AreEqual(FileName, FForm.FileName, 'the file is kept');
    Chk.IsFalse(FForm.Changed, 'as it was read');
    Chk.IsTrue(FForm.CanLeave, 'nothing to ask');
    Chk.AreEqual(IncludeTrailingPathDelimiter(Folder), FForm.Document.BaseFolder, 'forms and images are found beside it');

    FForm.Surface.Select(FForm.Document.Bands[0].Items[0]);
    FForm.DeleteSelected;
    Chk.IsTrue(FForm.Changed, 'changed');
    Chk.IsTrue(FForm.CanUndo, 'and can be taken back');

    Chk.IsTrue(FForm.Save, 'saved to its file, without a dialog');
    Chk.IsFalse(FForm.Changed, 'nothing left to save');
    var Again := TReportDocument.Create;
    try
      Again.LoadFromFile(FileName);
      Chk.AreEqual(FForm.Document.Bands[0].Items.Count, Again.Bands[0].Items.Count, 'the file has the change');
    finally
      Again.Free;
    end;

    FForm.Undo;
    Chk.IsTrue(FForm.Changed, 'a step back is a change too');
    FForm.Redo;
    Chk.IsFalse(FForm.Changed, 'and forward again is the saved one');
  finally
    TDirectory.Delete(Folder, True);
  end;
end;

procedure TReportDesignerTests.PictureOfTheDesigner;
begin
  if ShotFolder = '' then
    Exit;
  Click(At(0, 20, 5));
  FForm.SaveScreenshot(TPath.Combine(ShotFolder, 'designer.bmp'));
end;
{$ENDREGION}

{$REGION 'TReportViewerTests'}
procedure TReportViewerTests.SetUp;
begin
  inherited;
  FPageChanges := 0;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 900, 700);
  FReport := TReport.Create(nil);
  { 100 rows of 20 mm, 13 to a page }
  FReport.Template.Text := '{"report":1,"title":"rows","bands":[{"type":"data","table":"rows","height":20,"items":[' +
    '{"type":"text","left":0,"top":0,"width":90,"height":10,"text":"row [no] [word]","frame":["bottom"]}]}]}';
  var Rows := '';
  for var I := 1 to 100 do
    Rows := Rows + (if I = 1 then '' else ',') + Format('{"no":%d,"word":"%s"}', [I,
      if I mod 40 = 0 then 'Apple apple' else '사과']);
  FReport.JsonData.Text := '{"rows":[' + Rows + ']}';
  FViewer := TReportViewer.Create(FForm);
  FViewer.Parent := FForm;
  FViewer.Align := alClient;
  FViewer.Report := FReport;
  FForm.Show;
  Application.ProcessMessages;
  FViewer.LoadReport;
  FViewer.OnPageChange := PageChanged;
end;

procedure TReportViewerTests.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FReport);
  inherited;
end;

procedure TReportViewerTests.PageChanged(ASender: TObject);
begin
  Inc(FPageChanges);
end;

procedure TReportViewerTests.Send(AMessage: Cardinal; AKeys: WPARAM; AX, AY: Integer);
begin
  var InForm := FForm.ScreenToClient(FViewer.View.ClientToScreen(Point(AX, AY)));
  var Dots := GetDpiForWindow(FForm.Handle);
  SendMessage(FForm.Handle, AMessage, AKeys, MakeLong(Word(MulDiv(InForm.X, Dots, 96)),
    Word(MulDiv(InForm.Y, Dots, 96))));
end;

procedure TReportViewerTests.LinkClicked(ASender: TObject; const ATarget: string);
begin
  FTold := FTold + ATarget + ';';
end;

procedure TReportViewerTests.Links_AreToldToTheApplication;
begin
  FReport.Template.Text := '{"report":1,"bands":[{"type":"data","table":"rows","height":20,"items":[' +
    '{"type":"text","width":90,"height":10,"text":"row [no]","target":"row:[no]"}]}]}';
  FViewer.LoadReport;
  FViewer.Zoom := 1;
  FViewer.View.ScrollLeft := 0;
  Application.ProcessMessages;
  { the second row: 10 mm of margin, 20 to a row }
  var Link := FViewer.Pages[0].Links[1];
  var PerMm := 96 / 25.4;
  var PageLeft := Max((FViewer.View.ClientWidth - 8 - Round(210 * PerMm)) div 2, 0);
  var X := PageLeft + Round((Link.Bounds.Left + 20) * PerMm);
  var Y := 12 + Round((Link.Bounds.Top + 5) * PerMm);
  FTold := '';
  Send(WM_LBUTTONDOWN, MK_LBUTTON, X, Y);
  Send(WM_LBUTTONUP, 0, X, Y);
  Chk.AreEqual('', FTold, 'nobody listens');

  FViewer.OnLinkClick := LinkClicked;
  Send(WM_MOUSEMOVE, 0, X, Y);
  Chk.IsTrue(FViewer.View.Cursor = crHandPoint, 'a hand over it');
  Send(WM_LBUTTONDOWN, MK_LBUTTON, X, Y);
  Send(WM_LBUTTONUP, 0, X, Y);
  Chk.AreEqual('row:2;', FTold, 'pressed');
  Send(WM_LBUTTONDOWN, MK_LBUTTON, X, Y);
  Send(WM_MOUSEMOVE, MK_LBUTTON, X, Y - 30);
  Send(WM_LBUTTONUP, 0, X, Y - 30);
  Chk.AreEqual('row:2;', FTold, 'the page moved: not a press');
end;

procedure TReportViewerTests.Outline_GoesToItsPlace;
begin
  Chk.AreEqual(0, FViewer.Outline.RootNodes.Count, 'no groups, no outline');
  FReport.Template.Text := ('{"report":1,"bands":[{"type":"data","table":"rows","height":20,"items":[' +
    '{"type":"text","width":90,"height":10,"text":"row [no]"}],"bands":[{"type":"groupHeader","height":12,' +
    '"expression":"IF(no <= 30, `앞`, `뒤`)","outline":"[IF(no <= 30, `앞`, `뒤`)]","items":[{"type":"text","width":90,' +
    '"height":10,"bold":true,"text":"[IF(no <= 30, `앞`, `뒤`)]"}]}]}]}').Replace('`', '\u0027');
  FViewer.SidePane := spOutline;
  FViewer.LoadReport;
  Application.ProcessMessages;
  Chk.AreEqual(2, FViewer.Outline.RootNodes.Count, 'two groups');
  Chk.IsTrue(FViewer.Outline.Visible and (FViewer.View.Left >= FViewer.Outline.Width), 'beside the pages');
  Chk.AreEqual('앞', FViewer.Outline.SelectedNode.Text, 'the one that is open');

  { the second line, pressed }
  var Second := FViewer.Pages.Outline[1];
  Chk.IsTrue((Second.Page > 0) and (Second.Top > 20), 'within a page');
  FViewer.Outline.OnNodeSelected(FViewer.Outline.RootNodes[1]);
  Chk.AreEqual(Second.Page + 1, FViewer.PageNumber, 'its page');
  Chk.IsTrue(FViewer.View.ScrollTop > 0, 'and not its top');
  FViewer.PageNumber := 1;
  Chk.AreEqual('앞', FViewer.Outline.SelectedNode.Text, 'follows the pages');
  FViewer.PageNumber := FViewer.PageCount;
  Chk.AreEqual('뒤', FViewer.Outline.SelectedNode.Text, 'to the end');
  if ShotFolder <> '' then
    FForm.SaveScreenshot(TPath.Combine(ShotFolder, 'viewer-outline.bmp'));

  FViewer.Clear;
  Chk.AreEqual(0, FViewer.Outline.RootNodes.Count, 'gone with its pages');
end;

procedure TReportViewerTests.Thumbnails_GoToTheirPage;
begin
  FViewer.SidePane := spThumbnails;
  Application.ProcessMessages;
  var Side := FViewer.Thumbnails;
  Chk.IsTrue(Side.Visible and (Side.Width > 100), 'shown');
  Chk.IsFalse(FViewer.Outline.Visible, 'alone');

  var Second := Side.PageRect(1);
  var InForm := FForm.ScreenToClient(Side.ClientToScreen(Second.CenterPoint));
  var Dots := GetDpiForWindow(FForm.Handle);
  var Place := MakeLong(Word(MulDiv(InForm.X, Dots, 96)), Word(MulDiv(InForm.Y, Dots, 96)));
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Place);
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, Place);
  Chk.AreEqual(2, FViewer.PageNumber, 'the one pressed');

  FViewer.PageNumber := 8;
  Chk.AreEqual(8, Side.PageNumber, 'follows the pages');
  Chk.IsTrue(Side.PageRect(7).Top < Side.ClientHeight, 'and shows the one that is open');
  if ShotFolder <> '' then
    FForm.SaveScreenshot(TPath.Combine(ShotFolder, 'viewer-thumbnails.bmp'));

  var Before := FViewer.View.Left;
  FViewer.SideWidth := 260;
  Chk.IsTrue(FViewer.View.Left > Before, 'wider');

  { the line between, let go: it reads the real pointer, which stays where the user has it }
  for var I := 0 to FViewer.ControlCount - 1 do
    if FViewer.Controls[I] is TSplitter then
    begin
      var Between := TSplitter(FViewer.Controls[I]);
      Chk.IsTrue((Between.Align = alLeft) and (Between.LinkedControl = Side), 'moves the pane');
      Chk.AreEqual(Side.Width, Between.Left, 'stands beside it');
      Side.Width := Side.Width - 60;
      Between.OnMoved(Between);
    end;
  Chk.IsTrue(FViewer.SideWidth < 260, 'narrower by hand');
  Chk.AreEqual(Side.Width, FViewer.View.Left, 10, 'the pages beside it');

  { the button stays down while the pane is open }
  Chk.IsTrue(FViewer.ToolBar.Items[1].Checked, 'down');
  FViewer.SidePane := spNone;
  Chk.IsFalse(FViewer.ToolBar.Items[1].Checked, 'up');
  Chk.AreEqual(0, FViewer.View.Left, 'all for the pages');
  FViewer.SidePane := spThumbnails;
  FViewer.Clear;
  Application.ProcessMessages;
  Chk.AreEqual(0, FViewer.PageNumber, 'nothing left');
end;

procedure TReportViewerTests.Empty_HasNoPages;
begin
  FViewer.Clear;
  Chk.AreEqual(0, FViewer.PageCount, 'pages');
  Chk.AreEqual(0, FViewer.PageNumber, 'the page');
  FViewer.PageNumber := 3;
  FViewer.Zoom := 2;
  FViewer.ZoomMode := rzWholePage;
  Chk.IsFalse(FViewer.Find('row'), 'nothing to find');
  Chk.IsFalse(FViewer.Print, 'nothing to print');
end;

procedure TReportViewerTests.Load_ShowsThePages;
begin
  Chk.AreEqual(8, FViewer.PageCount, 'pages');
  Chk.AreEqual(1, FViewer.PageNumber, 'the first');
end;

procedure TReportViewerTests.PageNumber_GoesAndStaysInRange;
begin
  FViewer.PageNumber := 5;
  Chk.AreEqual(5, FViewer.PageNumber, 'the fifth');
  Chk.AreEqual(1, FPageChanges, 'told once');
  FViewer.PageNumber := 99;
  Chk.AreEqual(8, FViewer.PageNumber, 'the last');
  FViewer.PageNumber := -1;
  Chk.AreEqual(1, FViewer.PageNumber, 'the first');
end;

procedure TReportViewerTests.Scroll_ChangesThePage;
begin
  FViewer.View.ScrollTop := FViewer.View.MaxScrollTop;
  Chk.AreEqual(8, FViewer.PageNumber, 'at the end');
  FViewer.View.ScrollTop := 0;
  Chk.AreEqual(1, FViewer.PageNumber, 'at the start');
end;

procedure TReportViewerTests.Zoom_AndFitting;
begin
  var Fitting := FViewer.Zoom;
  Chk.IsTrue(Fitting > 1, 'an A4 is as wide as the view');
  FViewer.ZoomMode := rzWholePage;
  Chk.IsTrue(FViewer.Zoom < Fitting, 'a whole page is smaller');
  Chk.IsTrue(FViewer.Zoom * 297 * 96 / 25.4 <= FViewer.View.ClientHeight, 'and fits');
  FViewer.Zoom := 3;
  Chk.IsTrue(FViewer.ZoomMode = rzCustom, 'a size of its own');
  Chk.IsTrue(FViewer.View.MaxScrollLeft > 0, 'wider than the view');
  FViewer.Zoom := 1000;
  Chk.AreEqual(5, FViewer.Zoom, 0.001, 'no larger than it can be');
end;

procedure TReportViewerTests.Resize_KeepsThePage;
begin
  FViewer.PageNumber := 4;
  var Before := FViewer.Zoom;
  FForm.Width := 600;
  Application.ProcessMessages;
  Chk.IsTrue(FViewer.Zoom < Before, 'narrower');
  Chk.AreEqual(4, FViewer.PageNumber, 'the same page');
end;

procedure TReportViewerTests.Reload_KeepsThePage;
begin
  FViewer.PageNumber := 3;
  FViewer.LoadReport;
  Chk.AreEqual(3, FViewer.PageNumber, 'the same page');
  FReport.JsonData.Text := '{"rows":[{"no":1,"word":"one"}]}';
  FViewer.LoadReport;
  Chk.AreEqual(1, FViewer.PageCount, 'fewer now');
  Chk.AreEqual(1, FViewer.PageNumber, 'the one there is');
end;

procedure TReportViewerTests.Find_GoesRoundBothWays;
begin
  Chk.IsTrue(FViewer.Find('APPLE'), 'whatever the case');
  Chk.AreEqual(3, FViewer.View.Found.Page, 'row 40 is on the fourth page');
  var First := FViewer.View.Found;
  Chk.AreEqual(4, FViewer.PageNumber, 'and is shown');
  FViewer.Find('apple');
  Chk.AreEqual(First.Mark, FViewer.View.Found.Mark, 'twice in its line');
  Chk.IsTrue(FViewer.View.Found.Start > First.Start, 'the second');
  FViewer.Find('apple');
  Chk.AreEqual(6, FViewer.View.Found.Page, 'row 80');
  FViewer.Find('apple');
  FViewer.Find('apple');
  Chk.AreEqual(3, FViewer.View.Found.Page, 'round the end');
  Chk.AreEqual(First.Start, FViewer.View.Found.Start, 'to the first');
  FViewer.Find('apple', True);
  Chk.AreEqual(6, FViewer.View.Found.Page, 'and back round the start');
  Chk.IsTrue(FViewer.View.Found.Start > First.Start, 'to the last');
  Chk.IsFalse(FViewer.Find('pear'), 'not there');
  Chk.IsFalse(FViewer.View.Found.IsFound, 'nothing marked');
  { the only one: again and again }
  Chk.IsTrue(FViewer.Find('row 57'), 'one');
  Chk.IsTrue(FViewer.Find('row 57'), 'the same again');
end;

procedure TReportViewerTests.Drag_MovesTheSheet;
begin
  Send(WM_LBUTTONDOWN, MK_LBUTTON, 300, 400);
  Send(WM_MOUSEMOVE, MK_LBUTTON, 300, 250);
  Send(WM_LBUTTONUP, 0, 300, 250);
  Chk.AreEqual(150, FViewer.View.ScrollTop, 'up by as much');
  Send(WM_MOUSEMOVE, 0, 300, 100);
  Chk.AreEqual(150, FViewer.View.ScrollTop, 'let go');
end;

procedure TReportViewerTests.Select_ChoosesTheText;
begin
  var View := FViewer.View;
  Chk.IsFalse(View.HasSelection, 'nothing at first');
  View.SelectAll;
  var Lines := View.SelectedText.Split([sLineBreak]);
  Chk.AreEqual(13, Length(Lines), 'a line for each row of the page');
  Chk.AreEqual('row 1 사과', Lines[0], 'the first');
  Chk.AreEqual('row 13 사과', Lines[12], 'the last');

  { rows are 20 mm apart: the second and the third }
  var Page := FViewer.Pages[0];
  var Left := Page.Marks[0].Bounds.Left;
  var Second: Double := 0;
  var Seen := 0;
  for var Mark in Page.Marks do
    if Mark.Kind = rmText then
    begin
      Inc(Seen);
      if Seen = 2 then
        Second := Mark.Bounds.Top;
    end;
  View.SelectArea(0, RectF(Left, Second - 1, Left + 5, Second + 21));
  Chk.AreEqual('row 2 사과' + sLineBreak + 'row 3 사과', View.SelectedText, 'what the area touches');

  FViewer.SetFocus;
  SendMessage(FForm.Handle, WM_KEYDOWN, VK_ESCAPE, 0);
  Chk.IsFalse(View.HasSelection, 'Esc lets go');

  { once the viewer is told to, a drag chooses and leaves the sheet where it is }
  FViewer.SelectText := True;
  Send(WM_LBUTTONDOWN, MK_LBUTTON, 20, 20);
  Send(WM_MOUSEMOVE, MK_LBUTTON, 600, 300);
  Send(WM_LBUTTONUP, 0, 600, 300);
  Chk.AreEqual(0, View.ScrollTop, 'the sheet stays');
  Chk.IsTrue(View.SelectedText.StartsWith('row 1 '), 'the rows under the drag: ' + View.SelectedText);
  FViewer.SelectText := False;
  FViewer.LoadReport;
  Chk.IsFalse(View.HasSelection, 'new pages, nothing chosen');
end;

procedure TReportViewerTests.Prompt_AsksTheParameters;
const
  Template = '{"report":1,"parameters":[' +
    '{"name":"who","caption":"담당","prompt":true,"required":true},' +
    '{"name":"count","kind":"number","prompt":true,"value":"3"},' +
    '{"name":"from","kind":"date","prompt":true,"value":"2026-07-01"},' +
    '{"name":"until","kind":"date","prompt":true},' +
    '{"name":"total","kind":"check","prompt":true,"value":"true"},' +
    '{"name":"dept","kind":"choice","prompt":true,"choices":["10|영업"],"table":"depts","valueField":"code",' +
    '"captionField":"title"},' +
    '{"name":"hidden","value":"x"}],"bands":[]}';
begin
  var Document := TReportDocument.Create;
  var Data := TReportData.Create;
  var Values := TDictionary<string, Variant>.Create;
  var Dialog := TReportPromptDialog.CreateNew(nil);
  try
    Document.LoadFromText(Template);
    Data.AddJson('{"depts":[{"code":20,"title":"개발"},{"code":20,"title":"개발"},{"code":30,"title":"지원"}]}');
    Chk.IsTrue(ReportAsksParameters(Document), 'a template with prompts asks');
    Values.Add('dept', 30);
    Dialog.Fill(Document, Data, Values);

    Chk.IsNull(Dialog.EditorOf('hidden'), 'no row without prompt');
    Chk.AreEqual('3', TEdit(Dialog.EditorOf('count')).Text, 'the template`s value is there');
    Chk.IsTrue(EncodeDate(2026, 7, 1) = TDateTimePicker(Dialog.EditorOf('from')).Date, 'a date');
    Chk.IsTrue(TDateTimePicker(Dialog.EditorOf('until')).IsEmpty, 'a date that need not be');
    Chk.IsTrue(TCheckBox(Dialog.EditorOf('total')).Checked, 'a check');
    var Combo := TComboBox(Dialog.EditorOf('dept'));
    Chk.AreEqual(3, Combo.Items.Count, 'the fixed choice and each value of the table once');
    Chk.AreEqual('지원', Combo.Items[Combo.ItemIndex], 'what the application gave is chosen');

    var Problem: string;
    Chk.IsFalse(Dialog.Read(Values, Problem), 'a required one is empty');
    Chk.IsTrue(Problem.Contains('담당'), 'named by its caption: ' + Problem);
    Chk.IsFalse(Values.ContainsKey('who'), 'nothing answered yet');

    TEdit(Dialog.EditorOf('who')).Text := '김';
    TEdit(Dialog.EditorOf('count')).Text := 'many';
    Chk.IsFalse(Dialog.Read(Values, Problem), 'no number');

    TEdit(Dialog.EditorOf('count')).Text := '12';
    Combo.ItemIndex := 0;
    TCheckBox(Dialog.EditorOf('total')).Checked := False;
    Chk.IsTrue(Dialog.Read(Values, Problem), 'all good: ' + Problem);
    Chk.AreEqual('김', string(Values['who']), 'text');
    Chk.AreEqual(12, Integer(Values['count']), 'a number');
    Chk.IsTrue(EncodeDate(2026, 7, 1) = TDateTime(Values['from']), 'a date answered');
    Chk.IsTrue(VarIsNull(Values['until']), 'an empty one is null');
    Chk.IsFalse(Boolean(Values['total']), 'unchecked');
    Chk.AreEqual(10, Integer(Values['dept']), 'the value of the choice, not what was seen');

    if ShotFolder <> '' then
    begin
      Dialog.Show;
      Application.ProcessMessages;
      Dialog.SaveScreenshot(TPath.Combine(ShotFolder, 'prompt.bmp'));
    end;
  finally
    Dialog.Free;
    Values.Free;
    Data.Free;
    Document.Free;
  end;
end;

procedure TReportViewerTests.Asked(ASender: TObject; ADocument: TReportDocument; var AAccepted, AHandled: Boolean);
begin
  FTold := FTold + ADocument.Parameters[0].Name + ';';
  AHandled := True;
  AAccepted := FTold.CountChar(';') > 1;
  if AAccepted then
    TReport(ASender).Parameters['first'] := 90;
end;

procedure TReportViewerTests.Prompt_ByTheApplication;
begin
  Chk.IsTrue(FReport.AskParameters, 'nothing to ask');
  FReport.Template.Text := '{"report":1,"parameters":[{"name":"first","kind":"number","prompt":true}],"bands":[' +
    '{"type":"data","table":"rows","filter":"no > first","height":20,"items":[' +
    '{"type":"text","width":90,"height":10,"text":"row [no]"}]}]}';
  FReport.OnAskParameters := Asked;
  FTold := '';
  var Before := FViewer.Pages;
  FViewer.LoadReport;
  Chk.AreEqual('first;', FTold, 'the application is asked first');
  Chk.IsTrue(FViewer.Pages = Before, 'closed: the pages stay');
  FViewer.LoadReport;
  Chk.AreEqual(1, FViewer.PageCount, 'answered: the ten rows after 90');
  Chk.IsTrue(FViewer.Find('row 91'), 'by the answer');
end;

procedure TReportViewerTests.Keys_Turn;
begin
  FViewer.SetFocus;
  SendMessage(FForm.Handle, WM_KEYDOWN, VK_NEXT, 0);
  Chk.IsTrue(FViewer.View.ScrollTop > 100, 'a screen down');
  SendMessage(FForm.Handle, WM_KEYDOWN, VK_END, 0);
  Chk.AreEqual(8, FViewer.PageNumber, 'End');
  SendMessage(FForm.Handle, WM_KEYDOWN, VK_HOME, 0);
  Chk.AreEqual(1, FViewer.PageNumber, 'Home');
end;

procedure TReportViewerTests.FreedReport_LeavesThePages;
begin
  FreeAndNil(FReport);
  Chk.IsNull(FViewer.Report, 'let go');
  Chk.AreEqual(8, FViewer.PageCount, 'still to be read');
  FViewer.LoadReport;
  Chk.AreEqual(8, FViewer.PageCount, 'nothing to make them from');
end;

procedure TReportViewerTests.Export_WritesThePages;
begin
  var FileName := TPath.Combine(ExtractFilePath(ParamStr(0)), 'viewer-export.pdf');
  FViewer.ExportPdf(FileName);
  Chk.Contains(TEncoding.ANSI.GetString(TFile.ReadAllBytes(FileName)), '/Count 8', 'every page');
  FViewer.ExportExcel(FileName, xsPages);
  Chk.IsTrue(TZipFile.IsValid(FileName), 'a workbook');
  System.SysUtils.DeleteFile(FileName);
end;

procedure TReportViewerTests.Language_ChangesTheHints;
begin
  { the platform's texts, from out\tests\report\screen }
  var Folder := TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\..\..\..\source\vcl\lang'));
  TLang.Instance.AddFolder(Folder);
  try
    TLang.Instance.Change('en');
    var Viewer := TReportViewer.Create(FForm);
    Viewer.Parent := FForm;
    Chk.AreEqual('Outline', Viewer.ToolBar.Items[0].Hint, 'the viewer');
    var Designer := TReportDesignerForm.CreateNew(nil);
    try
      Chk.AreEqual('Report Designer', Designer.Caption, 'the designer');
    finally
      Designer.Free;
    end;
    FReport.Template.Text := '{"report":1,"bands":[{"type":"data","table":"nowhere","height":5}]}';
    try
      FReport.Prepare.Free;
      Chk.IsTrue(False, 'a table that is not there');
    except
      on Error: EReportEngine do
        Chk.Contains(Error.Message, 'The report data has no table', 'the engine');
    end;
  finally
    TLang.Instance.Change('ko');
    TLang.Instance.RemoveFolder(Folder);
  end;
end;

procedure TReportViewerTests.WithoutTheBar_AllIsPages;
begin
  Chk.IsTrue(FViewer.View.Top > 0, 'under the bar');
  FViewer.ShowToolBar := False;
  Chk.AreEqual(0, FViewer.View.Top, 'from the top');
  Chk.AreEqual(FViewer.ClientHeight, FViewer.View.Height, 'to the bottom');
end;

procedure TReportViewerTests.Stream_KeepsTheProperties;
begin
  var Stream := TMemoryStream.Create;
  var Read := TReportViewer.Create(nil);
  try
    FViewer.ShowToolBar := False;
    FViewer.Zoom := 1.5;
    Stream.WriteComponent(FViewer);
    Stream.Position := 0;
    Stream.ReadComponent(Read);
    Chk.IsFalse(Read.ShowToolBar, 'the bar');
    Chk.AreEqual(1.5, Read.Zoom, 0.001, 'the zoom');
    Chk.IsTrue(Read.ZoomMode = rzCustom, 'its mode');
  finally
    Read.Free;
    Stream.Free;
  end;
end;

procedure TReportViewerTests.PictureOfTheViewer;
begin
  if ShotFolder = '' then
    Exit;
  FViewer.Find('apple');
  Application.ProcessMessages;
  FForm.SaveScreenshot(TPath.Combine(ShotFolder, 'viewer.bmp'));
end;
{$ENDREGION}

initialization
  RegisterTest(TReportViewerTests);
  RegisterTest(TReportScreenTests);
  RegisterTest(TReportDesignerTests);

end.
