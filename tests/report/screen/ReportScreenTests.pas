{ TReport, its painter and printing, and the designer driven by the messages a mouse sends (2026-12-24).
  LUMI_REPORT_SHOTS: a folder for pictures of the page and of the designer. }
unit ReportScreenTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Math,
  System.IOUtils,
  System.Variants,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Direct2D,
  Vcl.Printers,
  Vcl.PrintExport,
  Vcl.PrintPreview,
  Vcl.Timers,
  Data.DB,
  Data.MemoryDataSet,
  Reporting.Data,
  Reporting.Model,
  Reporting.Pages,
  Reporting.Engine,
  Vcl.Report,
  Vcl.ReportDesigner;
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
    procedure Text_SurvivesTheDesigner;
    procedure EmptyTemplate_StartsWithBands;
    procedure PictureOfTheDesigner;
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
    Printed := nil;
  finally
    Pages.Free;
  end;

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

procedure TReportDesignerTests.PictureOfTheDesigner;
begin
  if ShotFolder = '' then
    Exit;
  Click(At(0, 20, 5));
  FForm.SaveScreenshot(TPath.Combine(ShotFolder, 'designer.bmp'));
end;
{$ENDREGION}

initialization
  RegisterTest(TReportScreenTests);
  RegisterTest(TReportDesignerTests);

end.
