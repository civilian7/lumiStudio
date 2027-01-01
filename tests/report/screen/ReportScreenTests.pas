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
  System.CommonStrings,
  System.UITypes,
  Vcl.Buttons,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.Graphics,
  Vcl.Direct2D,
  Vcl.Printers,
  Vcl.PrintDialog,
  Vcl.ReportBundle,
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
  Reporting.Signature,
  Reporting.Pdf,
  Vcl.Report,
  Vcl.ReportPrompt,
  Vcl.ReportPdfDialog,
  Vcl.Edit,
  Vcl.Labels,
  Vcl.RangeControls,
  Vcl.DialogFooter,
  Vcl.ComboBox,
  Vcl.CheckControls,
  Vcl.RadioGroup,
  Vcl.ListBox,
  Vcl.DateTimePicker,
  Vcl.ReportViewer,
  Reporting.PdfCrypt,
  Reporting.Excel,
  Reporting.Script,
  Vcl.Report.Design;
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
    FPageShown: string;
    FShownDialog: string;
    FHost: TForm;
    FHostSteps: Integer;
    FOwnedByHost: Boolean;
    FHostInFront: Boolean;
    FDialogStep: TProc<TCustomWinForm>;
    procedure StepHost(ASender: TObject);
    procedure AnswerPrintDialog(ASender: TObject);
    procedure StepPrintDialog(ASender: TObject);
    procedure CloseShown(ASender: TObject);
    procedure BandPrinted(ASender: TObject; ABand: TReportBand; var APrint: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure SignedCode_TakesTheReportsKey;
    procedure InkLevel_LightensAndDarkensThePaper;
    procedure Bundle_TurnsAPageOfTheOtherDirection;
    procedure InkLevel_IsAskedInTheDialog;
    procedure Range_IsAskedInTheDialog;
    procedure Export_OddOrEvenPages;
    procedure Painter_InkIsWhereTheEngineSays;
    procedure Painter_PictureOfAPage;
    procedure Barcodes_HaveBars;
    procedure Barcodes_FitThePrintersDots;
    procedure Barcode_ThatCannotBe_SaysSo;
    procedure Report_PrintsItsDataSet;
    procedure Design_ImportBindsDataSetsAndNamesUnits;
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
    { opened by Execute(document, title) from a modal dialog it belonged to no window, and the main form came to the
      front of the dialog when it closed (2026-12-26) }
    procedure Preview_BelongsToTheDialogItOpensFrom;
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
    procedure PdfOptions_AreAsked;
    procedure Hwpx_IsOffered;
    procedure Prompt_ShowsTheDesignedDialog;
    procedure Prompt_ButtonsOfItsOwn;
    procedure Prompt_EveryInputTellsItsChange;
    procedure Prompt_ScriptEvents;
    procedure Prompt_SeveralDialogs;
    procedure Prompt_ByTheApplication;
    procedure Keys_Turn;
    procedure FreedReport_LeavesThePages;
    procedure Export_WritesThePages;
    procedure Language_ChangesTheHints;
    procedure Stamp_LooksPressed;
    procedure Svg_IsDrawn;
    procedure ShowOn_IsKeptByThePainter;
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

procedure TReportScreenTests.SignedCode_TakesTheReportsKey;
begin
  FReport.Template.Text := '{"report":1,"signatureCode":"qrCode","bands":[{"type":"title","height":40,"items":[' +
    '{"type":"text","width":34,"height":8,"text":"[1+1]","signAs":"No"}]}]}';
  var Raised := False;
  try
    FReport.Prepare.Free;
  except
    on Error: EReportEngine do
      Raised := True;
  end;
  Chk.IsTrue(Raised, 'nothing goes out unsigned');

  var Key := autofree TReportSigningKey.Create;
  FReport.SigningKey := Key;
  var Pages := autofree FReport.Prepare;
  Chk.AreEqual('', Trim(Pages.Warnings.Text));
  Chk.IsTrue(Pages[0].Marks.Last.Kind = rmBars, 'the code');
end;

type
  { three grounds and a picture: black, half, white, and half again as dots }
  TInkSheet = class(TInterfacedObject, IPrintable)
    function PreparePrint(const APage: TPrintPageInfo): Integer;
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
  end;

function TInkSheet.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := 1;
end;

procedure TInkSheet.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
  ACanvas.FillRect(RectF(0, 0, 20, 20), TColorArgb.FromGray(0));
  ACanvas.FillRect(RectF(20, 0, 40, 20), TColorArgb.FromGray(128));
  ACanvas.FillRect(RectF(40, 0, 60, 20), TColorArgb.FromGray(255));

  { half clear: premultiplied 64 of 128 is the half grey itself }
  var Dots: array[0..7] of Byte := [128, 128, 128, 255, 64, 64, 64, 128];
  var Picture := ACanvas.CreateImage(1, 1, @Dots[0], 4, scpfPBgra32);
  ACanvas.DrawImage(Picture, RectF(60, 0, 80, 20));
  ACanvas.ReleaseImage(Picture);
  Picture := ACanvas.CreateImage(1, 1, @Dots[4], 4, scpfPBgra32);
  ACanvas.DrawImage(Picture, RectF(80, 0, 100, 20));
  ACanvas.ReleaseImage(Picture);
end;

procedure TReportScreenTests.Design_ImportBindsDataSetsAndNamesUnits;
begin
  var FileName := TPath.Combine(TPath.GetTempPath, 'lumi-import-test.lumireport');
  TFile.WriteAllText(FileName, '{"report":1,"script":"function one() { return 1; }",' +
    '"sampleData":{"rates":[{"rate":1}]},"bands":[' +
    '{"type":"data","table":"sales","height":8,"items":[{"type":"text","left":0,"top":0,"width":60,"height":8,' +
    '"text":"[product]"}]},' +
    '{"type":"data","table":"rates","height":8,"items":[]},' +
    '{"type":"data","table":"people","height":8,"items":[]}]}', TEncoding.UTF8);
  var Host := TComponent.Create(nil);
  var Notes := TStringList.Create;
  try
    var Sales := TMemoryDataSet.Create(Host);
    Sales.Name := 'sales';
    var Report := TReport.Create(Host);
    ImportReportTemplate(Report, FileName, Notes);
    CheckEquals(3, Report.DataSets.Count, 'an item for each table');
    CheckTrue(Report.DataSets[0].DataSet = Sales, 'bound by name');
    CheckEquals('rates', Report.DataSets[1].TableName);
    CheckNull(Report.DataSets[1].DataSet);
    CheckEquals(2, Notes.Count, 'one for each unbound table: ' + Notes.Text);
    CheckTrue(Report.Template.Count > 0, 'the template is in the component');

    ImportReportTemplate(Report, FileName, Notes);
    CheckEquals(3, Report.DataSets.Count, 'importing again adds nothing');

    var Editor := TReportComponentEditor.Create(Report, nil);
    var Units := TStringList.Create;
    try
      Editor.RequiresUnits(Units);
      CheckEquals('Reporting.Script', Trim(Units.Text));
    finally
      Units.Free;
      Editor.Free;
    end;
  finally
    Notes.Free;
    Host.Free;
    TFile.Delete(FileName);
  end;
end;

procedure TReportScreenTests.InkLevel_LightensAndDarkensThePaper;

  function Painted(ALevel: Integer; APurpose: TPrintPurpose = ppPrint): TArray<Integer>;
  begin
    var Options := TPrintOptions.Default;
    Options.InkLevel := ALevel;
    var Page := TPrintJob.PageInfoFromPaperMM(40, 40, Options);
    Page.Purpose := APurpose;
    var Paper := autofree TBitmap.Create;
    Paper.PixelFormat := pf32bit;
    Paper.SetSize(Ceil(Page.PageRect.Width), Ceil(Page.PageRect.Height));
    Chk.IsTrue(TPrintJob.RenderPageToDC(TInkSheet.Create, Page, Paper.Canvas.Handle, 96), 'drawn');
    Result := nil;
    for var I := 0 to 4 do
      Result := Result + [Integer(GetRValue(ColorToRGB(Paper.Canvas.Pixels[I * 20 + 10, 10])))];
  end;

  procedure Same(const AExpected, AFound: TArray<Integer>; const ACaption: string);
  begin
    for var I := 0 to High(AExpected) do
      Chk.IsTrue(Abs(AExpected[I] - AFound[I]) <= 2,
        Format('%s, square %d: %d, not %d', [ACaption, I, AFound[I], AExpected[I]]));
  end;

begin
  Same([0, 128, 255, 128, 192], Painted(100), 'as it is');
  Same([0, 128, 255, 128, 192], Painted(0), 'a record nobody filled');
  { half the ink; and half as much again, black staying black }
  Same([128, 191, 255, 191, 223], Painted(50), 'lighter');
  Same([0, 64, 255, 64, 160], Painted(150), 'darker');
  Same([128, 191, 255, 191, 223], Painted(1), 'no lighter than half');
  Same([128, 191, 255, 191, 223], Painted(50, ppPreview), 'the preview shows it');
  Same([0, 128, 255, 128, 192], Painted(50, ppExport), 'a file has none of it');
end;

{ an upright report and one that lies, each with a black square of 10 mm at 5 mm from its left and top }
procedure TReportScreenTests.Bundle_TurnsAPageOfTheOtherDirection;
const
  Square = '{"report":1,"paper":"custom","paperWidth":%d,"paperHeight":%d,"marginLeft":0,"marginTop":0,"marginRight":0,' +
    '"marginBottom":0,"bands":[{"type":"title","height":30,"items":[{"type":"shape","left":5,"top":5,"width":10,' +
    '"height":10,"fill":"#000000","frame":[]}]}]}';

  { is it black at a place of the paper, millimetres }
  function IsInk(ABitmap: TBitmap; ALeft, ATop: Double): Boolean;
  begin
    Result := GetRValue(ColorToRGB(ABitmap.Canvas.Pixels[Round(ALeft * 96 / 25.4), Round(ATop * 96 / 25.4)])) < 64;
  end;

begin
  var Upright := autofree TReport.Create(nil);
  Upright.Template.Text := Format(Square, [50, 80]);
  var Lying := autofree TReport.Create(nil);
  Lying.Template.Text := Format(Square, [80, 50]);
  var Bundle := autofree TReportBundle.Create(nil);
  Bundle.Reports.Add(Upright, 'one');
  Bundle.Reports.Add(Lying, 'two');
  var Pages := autofree Bundle.Prepare;
  Chk.AreEqual(2, Pages.Count, 'a page of each');

  var Document := ReportPrintable(Pages);
  var Info := TPrintJob.PageInfoFromPaperMM(50, 80, TPrintOptions.Default);
  for var Purpose in [ppPrint, ppPreview] do
  begin
    var Page := Info;
    Page.Purpose := Purpose;
    Page.PageIndex := 2;
    { the preview turns the sheet, a printer cannot }
    if Purpose = ppPreview then
      Page := TPrintJob.PageInfoForPage(Document, Page, 2);
    var Paper := autofree TBitmap.Create;
    Paper.PixelFormat := pf32bit;
    Paper.SetSize(Ceil(Page.PageRect.Width), Ceil(Page.PageRect.Height));
    Chk.IsTrue(TPrintJob.RenderPageToDC(Document, Page, Paper.Canvas.Handle, 96), 'drawn');
    if Purpose = ppPreview then
      Chk.IsTrue((Paper.Width > Paper.Height) and IsInk(Paper, 10, 10) and not IsInk(Paper, 10, 20), 'the sheet lies')
    else
      { its top is at the paper's left }
      Chk.IsTrue(IsInk(Paper, 10, 70) and IsInk(Paper, 6, 74) and IsInk(Paper, 14, 66) and not IsInk(Paper, 10, 10) and
        not IsInk(Paper, 20, 70) and not IsInk(Paper, 10, 60), 'turned on the paper');
  end;

  Chk.AreEqual(Info.PageRect.Width, TPrintJob.PageInfoForPage(Document, Info, 1).PageRect.Width, 0.01, 'the first is as the paper');

  var Gone := TReport.Create(nil);
  Bundle.Reports.Add(Gone);
  Gone.Free;
  Chk.IsTrue(Bundle.Reports[2].Report = nil, 'a report that is gone is forgotten');
end;

procedure TReportScreenTests.InkLevel_IsAskedInTheDialog;
begin
  FShownDialog := '';
  var Watch := autofree TTimer.Create(nil);
  Watch.Interval := 100;
  Watch.OnTimer := AnswerPrintDialog;
  var Choice := TPrintDialog.Execute(3, False, 0, False, 80);
  Chk.AreEqual('80%', FShownDialog, 'it begins with what the program says');
  Chk.IsTrue(Choice.Confirmed);
  Chk.AreEqual(120, Choice.InkLevel, 'what was chosen, in steps of five');
end;

{ the radio button, combo box or label with ACaption (any, when that is empty) }
function PartOf(AParent: TWinControl; AWanted: TControlClass; const ACaption: string): TControl;
begin
  Result := nil;
  for var I := 0 to AParent.ControlCount - 1 do
  begin
    var Child := AParent.Controls[I];
    if (Child is AWanted) and ((ACaption = '') or (Child is TRadioButton) and (TRadioButton(Child).Caption = ACaption)) then
      Exit(Child);
    if Child is TWinControl then
      Result := PartOf(TWinControl(Child), AWanted, ACaption);
    if Result <> nil then
      Exit;
  end;
end;

{ the combo box with the odd and even pages }
function PageSetBox(AParent: TWinControl): TComboBox;
begin
  Result := nil;
  for var I := 0 to AParent.ControlCount - 1 do
  begin
    var Child := AParent.Controls[I];
    if (Child is TComboBox) and (TComboBox(Child).Items.IndexOf(SLang('print.set.odd')) >= 0) then
      Exit(TComboBox(Child));
    if Child is TWinControl then
      Result := PageSetBox(TWinControl(Child));
    if Result <> nil then
      Exit;
  end;
end;

procedure TReportScreenTests.StepPrintDialog(ASender: TObject);
begin
  for var I := 0 to Screen.CustomFormCount - 1 do
    if Screen.CustomForms[I] is TPrintDialog then
    begin
      TTimer(ASender).Enabled := False;
      var Dialog := Screen.CustomForms[I];
      FDialogStep(Dialog);
      if ShotFolder <> '' then
      begin
        Application.ProcessMessages;
        var Picture := autofree TBitmap.Create;
        Picture.SetSize(Dialog.Width, Dialog.Height);
        PrintWindow(Dialog.Handle, Picture.Canvas.Handle, 2);
        Picture.SaveToFile(TPath.Combine(ShotFolder, Format('printdialog-%d.bmp', [TTimer(ASender).Tag])));
      end;
      TDialogFooter(PartOf(Dialog, TDialogFooter, '')).OnClick(dbOK);
      Exit;
    end;
end;

procedure TReportScreenTests.Range_IsAskedInTheDialog;

  function Asked(ACurrentPage: Integer; AFromCursor: Boolean; ATag: Integer; const AStep: TProc<TCustomWinForm>): TPrintResult;
  begin
    FDialogStep := AStep;
    var Watch := autofree TTimer.Create(nil);
    Watch.Tag := ATag;
    Watch.Interval := 100;
    Watch.OnTimer := StepPrintDialog;
    Result := TPrintDialog.Execute(9, False, ACurrentPage, AFromCursor);
  end;

begin
  { nobody said where the reader is: neither can be chosen }
  var Current := False;
  var FromCursor := False;
  var Choice := Asked(0, False, 1,
    procedure(ADialog: TCustomWinForm)
    begin
      Current := PartOf(ADialog, TRadioButton, SLang('print.range.current')).Enabled;
      FromCursor := PartOf(ADialog, TRadioButton, SLang('print.range.fromcursor')).Visible;
      PageSetBox(ADialog).ItemIndex := 2;
    end);
  Chk.IsFalse(Current, 'no current page');
  Chk.IsFalse(FromCursor, 'no line');
  Chk.IsTrue(Choice.Confirmed and (Choice.Range = prAllPages), 'all pages');
  Chk.IsTrue(Choice.PageSet = psEven, 'the even ones');

  { the current page alone: odd or even is nothing to ask then }
  var SetEnabled := True;
  Choice := Asked(4, False, 2,
    procedure(ADialog: TCustomWinForm)
    begin
      PageSetBox(ADialog).ItemIndex := 1;
      var Current := TRadioButton(PartOf(ADialog, TRadioButton, SLang('print.range.current')));
      Current.Checked := True;
      Current.OnClick(Current);
      SetEnabled := PageSetBox(ADialog).Enabled;
    end);
  Chk.IsFalse(SetEnabled, 'the odd and even pages');
  Chk.IsTrue(Choice.Range = prCurrentPage, 'the current page');
  Chk.AreEqual(4, Choice.PageFrom);
  Chk.AreEqual(4, Choice.PageTo);
  Chk.IsTrue(Choice.PageSet = psAll, 'page 4 is not lost to the odd ones');

  Choice := Asked(4, True, 3,
    procedure(ADialog: TCustomWinForm)
    begin
      TRadioButton(PartOf(ADialog, TRadioButton, SLang('print.range.fromcursor'))).Checked := True;
    end);
  Chk.IsTrue(Choice.Range = prFromCursor, 'from the line');
end;

procedure TReportScreenTests.Export_OddOrEvenPages;

  { all the text of a zip's parts }
  function TextOf(const AFileName: string): string;
  begin
    Result := '';
    var Zip := autofree TZipFile.Create;
    Zip.Open(AFileName, zmRead);
    for var I := 0 to Zip.FileCount - 1 do
      if Zip.FileNames[I].EndsWith('.xml') then
      begin
        var Bytes: TBytes;
        Zip.Read(I, Bytes);
        Result := Result + TEncoding.UTF8.GetString(Bytes);
      end;
    Zip.Close;
  end;

begin
  FReport.Template.Text := '{"report":1,"title":"t","bands":[{"type":"data","table":"sales","height":8,' +
    '"items":[{"type":"text","left":0,"top":0,"width":60,"height":8,"text":"[product]"}],"bands":[' +
    '{"type":"groupHeader","expression":"product","newPage":true,"height":5}]}]}';
  FRows.AppendRecord(['third', 1]);
  var Pages := autofree FReport.Prepare;
  Chk.AreEqual(3, Pages.Count);
  var Printed := ReportPrintable(Pages);
  for var Extension in TArray<string>.Create('.xlsx', '.hwpx') do
  begin
    var Options := ReportPrintOptions(Pages);
    var FileName := TPath.Combine(ExtractFilePath(ParamStr(0)), 'report-odd' + Extension);
    var Filter := TPrintExport.IndexOfExtension(Extension);
    Options.PageSet := psOdd;
    Chk.AreEqual(1, TPrintExport.Execute(Filter, Printed, Options, FileName, 96), Extension);
    var Text := TextOf(FileName);
    Chk.IsTrue((Pos('지우개', Text) > 0) and (Pos('third', Text) > 0), Extension + ': the first and the third');
    Chk.IsTrue(Pos('eraser', Text) = 0, Extension + ': not the second');
    Options.PageSet := psEven;
    TPrintExport.Execute(Filter, Printed, Options, FileName, 96);
    Text := TextOf(FileName);
    Chk.IsTrue((Pos('eraser', Text) > 0) and (Pos('third', Text) = 0), Extension + ': the second alone');
    System.SysUtils.DeleteFile(FileName);
  end;
  Printed := nil;
end;

procedure TReportScreenTests.AnswerPrintDialog(ASender: TObject);

  function Part(AParent: TWinControl; AWanted: TControlClass; const ACaption: string): TControl;
  begin
    Result := nil;
    for var I := 0 to AParent.ControlCount - 1 do
    begin
      var Child := AParent.Controls[I];
      if (Child is AWanted) and ((ACaption = '') or (Child is TLabel) and string(TLabel(Child).Caption).EndsWith(ACaption)) then
        Exit(Child);
      if Child is TWinControl then
        Result := Part(TWinControl(Child), AWanted, ACaption);
      if Result <> nil then
        Exit;
    end;
  end;

begin
  { CustomForms: a dialog is no TForm, and Screen.Forms holds TForms alone (Delphi's) }
  for var I := 0 to Screen.CustomFormCount - 1 do
    if Screen.CustomForms[I] is TPrintDialog then
    begin
      TTimer(ASender).Enabled := False;
      var Dialog := Screen.CustomForms[I];
      FShownDialog := TLabel(Part(Dialog, TLabel, '%')).Caption;
      if ShotFolder <> '' then
      begin
        var Picture := autofree TBitmap.Create;
        Picture.SetSize(Dialog.Width, Dialog.Height);
        PrintWindow(Dialog.Handle, Picture.Canvas.Handle, 2);
        Picture.SaveToFile(TPath.Combine(ShotFolder, 'printdialog.bmp'));
      end;
      TSlider(Part(Dialog, TSlider, '')).Position := 118;
      TDialogFooter(Part(Dialog, TDialogFooter, '')).OnClick(dbOK);
      Exit;
    end;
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

{ on paper every edge is on a dot, and a trimmed code has lost only the dots with a light one at their right or below }
procedure TReportScreenTests.Barcodes_FitThePrintersDots;
const
  CORNER_MM = 40;

  { the darkness of each dot at 600 dots an inch }
  function Dots(const ASymbology, AText: string; ASize: Double; ATrim: Integer; APurpose: TPrintPurpose; out ASide: Integer): TBytes;
  begin
    var Pages := PagesOf(Format('{"report":1,"paper":"A4","marginLeft":3.3,"marginTop":3.3,' +
      '"marginRight":3,"marginBottom":3,"bands":[{"type":"title","height":33,"items":[{"type":"barcode","left":0,"top":0,' +
      '"width":%0:s,"height":%0:s,"symbology":"%1:s","showText":false,"text":"%2:s"}]}]}',
      [FloatToStr(ASize, TFormatSettings.Invariant), ASymbology, AText]));
    try
      Chk.AreEqual(1, Pages.Count, 'a page');
      var Page := TPrintJob.PageInfoFromPaperMM(CORNER_MM, CORNER_MM, ReportPrintOptions(Pages), 600);
      Page.Purpose := APurpose;
      { the corner of an A4 }
      Page.PaperWidthMM := 210;
      Page.PaperHeightMM := 297;
      Page.ContentRect := Page.PageRect;
      ASide := Round(Page.PageRect.Width * 600 / 96);
      var Paper := autofree TBitmap.Create;
      Paper.PixelFormat := pf32bit;
      Paper.SetSize(ASide, ASide);
      Chk.IsTrue(TPrintJob.RenderPageToDC(ReportPrintable(Pages, ATrim), Page, Paper.Canvas.Handle), 'drawn');
      if (APurpose = ppPrint) and (GetEnvironmentVariable('LUMI_REPORT_SHOTS') <> '') then
        Paper.SaveToFile(Format('%s\print-%s-%.0f-%d.bmp', [GetEnvironmentVariable('LUMI_REPORT_SHOTS'), ASymbology, ASize * 10,
          ATrim]));
      SetLength(Result, ASide * ASide);
      for var I := 0 to ASide - 1 do
      begin
        var Line := PByte(Paper.ScanLine[I]);
        for var J := 0 to ASide - 1 do
          Result[I * ASide + J] := 255 - Line[J * 4];
      end;
    finally
      Pages.Free;
    end;
  end;

  procedure Check(const ASymbology, AText: string; ASize: Double; ATrim, ATrimDots: Integer; AIsMatrix: Boolean);
  begin
    var Side: Integer;
    var Whole := Dots(ASymbology, AText, ASize, 0, ppPrint, Side);
    var Trimmed := Dots(ASymbology, AText, ASize, ATrim, ppPrint, Side);
    var InkCount := 0;
    var GreyCount := 0;
    var WrongCount := 0;
    for var I := 0 to Side - 1 - ATrimDots do
      for var J := 0 to Side - 1 - ATrimDots do
      begin
        var Place := I * Side + J;
        if Whole[Place] in [8..247] then
          Inc(GreyCount);
        if Trimmed[Place] in [8..247] then
          Inc(GreyCount);
        var Stays := Whole[Place] > 128;
        if Stays then
          Inc(InkCount);
        for var K := 1 to ATrimDots do
          Stays := Stays and (Whole[Place + K] > 128) and (not AIsMatrix or (Whole[Place + K * Side] > 128));
        if Stays <> (Trimmed[Place] > 128) then
          Inc(WrongCount);
      end;
    Chk.IsTrue(InkCount > 1000, ASymbology + ': printed');
    Chk.AreEqual(0, GreyCount, ASymbology + ': dots half covered');
    Chk.AreEqual(0, WrongCount, Format('%s, %.1f mm, %d: dots that are not as they should be', [ASymbology, ASize, ATrim]));
  end;

begin
  var LongText := 'https://example.com/check#' + StringOfChar('A', 60) + StringOfChar('7', 60);
  Check('qrcode', LongText, 31.7, 40, 1, True);
  Check('qrcode', LongText, 31.7, 85, 2, True);
  { modules of about seven, five and three and a half dots: a third of one at the most }
  Check('qrcode', LongText, 15, 40, 1, True);
  Check('qrcode', LongText, 10.5, 40, 1, True);
  Check('qrcode', LongText, 7.5, 40, 1, True);
  Check('qrcode', LongText, 7.5, 85, 1, True);
  Check('pdf417', LongText, 31.7, 40, 1, True);
  Check('code128', 'LUMI-2026', 31.7, 40, 1, False);

  { the screen and a file have the code as it is }
  var Side: Integer;
  var Seen := Dots('qrcode', LongText, 31.7, 0, ppPreview, Side);
  Chk.IsTrue(CompareMem(@Seen[0], @Dots('qrcode', LongText, 31.7, 85, ppPreview, Side)[0], Length(Seen)), 'the preview');
  Seen := Dots('qrcode', LongText, 31.7, 0, ppExport, Side);
  Chk.IsTrue(CompareMem(@Seen[0], @Dots('qrcode', LongText, 31.7, 85, ppExport, Side)[0], Length(Seen)), 'a file');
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
    Chk.AreEqual(TPrintExport.Count - 2, Integer(Length(TPrintExport.FiltersFor(nil))), 'neither Excel nor Hangul for others');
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
  { between the buttons that turn the pages }
  for var I := 1 to FShown.ToolBar.Items.Count - 2 do
    if FShown.ToolBar.Items[I - 1].IconName = 'prev' then
      FPageShown := FShown.ToolBar.Items[I].Caption;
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
    Chk.AreEqual('1 / 1', FPageShown, 'the page and how many there are');
  finally
    RegisterPreviewExtender(nil);
    Timer.Free;
  end;
end;

procedure TReportScreenTests.StepHost(ASender: TObject);
begin
  Inc(FHostSteps);
  case FHostSteps of
    1:
      begin
        var Rows := TListBox.Create(FHost);
        Rows.Parent := FHost;
        Rows.Items.Add('one');
        var Document: IPrintable;
        Chk.IsTrue(Supports(Rows, IPrintable, Document), 'a list prints');
        TPrintPreviewForm.Execute(Document, 'rows');
        FShown := nil;
        { none is active while another program has the foreground (the user works beside the test) }
        FHostInFront := (GetActiveWindow = FHost.Handle) or (GetActiveWindow = 0);
        FHost.ModalResult := mrOk;
      end;
    3:
      if FShown <> nil then
        FOwnedByHost := GetWindow(FShown.Handle, GW_OWNER) = FHost.Handle;
    4:
      if FShown <> nil then
        PostMessage(FShown.Handle, WM_KEYDOWN, VK_ESCAPE, 1);
    20:
      if FShown <> nil then
        FShown.ModalResult := mrAbort;
  end;
end;

procedure TReportScreenTests.Preview_BelongsToTheDialogItOpensFrom;
begin
  FHostSteps := 0;
  FHost := TForm.CreateNew(nil);
  var Timer := TTimer.Create(nil);
  try
    FHost.SetBounds(0, 0, 400, 300);
    Timer.Interval := 200;
    Timer.OnTimer := StepHost;
    Timer.Enabled := True;
    RegisterPreviewExtender(
      procedure(AForm: TPrintPreviewForm)
      begin
        FShown := AForm;
      end);
    Chk.AreEqual(Integer(mrOk), FHost.ShowModal, 'the dialog goes on after the preview');
    Chk.IsTrue(FOwnedByHost, 'the preview belongs to the dialog');
    Chk.IsTrue(FHostInFront, 'and the dialog is the active one when it closes');
  finally
    RegisterPreviewExtender(nil);
    Timer.Free;
    FreeAndNil(FHost);
  end;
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

procedure TReportViewerTests.PdfOptions_AreAsked;
begin
  var Attached := TPath.Combine(TPath.GetTempPath, 'lumi-report-attached.txt');
  TFile.WriteAllText(Attached, 'hello');
  var Dialog := autofree TReportPdfDialog.CreateNew(nil);
  var Options: TReportPdfOptions;
  var Problem: string;
  Chk.IsTrue(Dialog.Read(Options, Problem), 'nothing said is fine: ' + Problem);
  Chk.IsFalse(Options.Protection.IsNeeded, 'and protects nothing');

  Dialog.Password.Text := '1234';
  Chk.IsFalse(Dialog.Read(Options, Problem), 'not said twice');
  Chk.IsTrue(Problem <> '', 'and why');
  Dialog.Repeated.Text := '1234';
  Dialog.AllowCopy.Checked := False;
  Dialog.AddFile(Attached);
  Dialog.AddFile(Attached);
  Chk.IsTrue(Dialog.Read(Options, Problem), 'said twice: ' + Problem);
  Chk.AreEqual('1234', Options.Protection.OpenPassword, 'the password');
  Chk.IsFalse(Options.Protection.AllowCopy, 'no copying');
  Chk.IsTrue(Options.Protection.AllowPrint, 'printing');
  Chk.AreEqual(1, Length(Options.Attachments), 'a file once');

  if ShotFolder <> '' then
  begin
    Dialog.Show;
    Application.ProcessMessages;
    Dialog.SaveScreenshot(TPath.Combine(ShotFolder, 'pdf-options.bmp'));
    Dialog.Hide;
  end;

  Dialog.Archive.Checked := True;
  Chk.IsFalse(Dialog.Password.Enabled, 'no password on one for keeping');
  Chk.IsTrue(Dialog.Read(Options, Problem), 'for keeping: ' + Problem);
  Chk.IsTrue(Options.Archive and not Options.Protection.IsNeeded, 'what was typed before does not count');
  TFile.Delete(Attached);
end;

procedure TReportViewerTests.Hwpx_IsOffered;
begin
  var Place := TPrintExport.IndexOfExtension('.hwpx');
  Chk.IsTrue(Place >= 0, 'the filter is there');
  var FileName := TPath.Combine(TPath.GetTempPath, 'lumi-report-test.hwpx');
  FViewer.ExportHwpx(FileName);
  Chk.IsTrue(TFile.Exists(FileName) and (TFile.GetSize(FileName) > 1000), 'the viewer writes one');
  TFile.Delete(FileName);
end;

procedure TReportViewerTests.Prompt_ShowsTheDesignedDialog;
const
  Template = '{"report":1,"parameters":[' +
    '{"name":"who","caption":"담당","prompt":true},' +
    '{"name":"from","kind":"date","value":"2026-07-01","required":true},' +
    '{"name":"dept","kind":"choice","choices":["10|영업","20|개발"],"value":"20"},' +
    '{"name":"total","kind":"check"},{"name":"year","kind":"number","value":"2026"},' +
    '{"name":"unit","kind":"choice","choices":["1|원","1000|천원","1000000|백만원"],"value":"1000"},' +
    '{"name":"region","kind":"choice","choices":["S|서울","B|부산","D|대구"]}],' +
    '"dialog":{"caption":"매출 조건","width":360,"height":290,"controls":[' +
    '{"name":"unitRadio","kind":"radio","left":10,"top":160,"width":160,"height":110,"caption":"단위","parameter":"unit"},' +
    '{"name":"regionList","kind":"list","left":180,"top":168,"width":170,"height":102,"parameter":"region"},' +
    '{"name":"frame","kind":"group","left":10,"top":8,"width":340,"height":110,"caption":"기간과 부서"},' +
    '{"name":"fromLabel","left":24,"top":34,"width":70,"caption":"시작일"},' +
    '{"name":"fromPick","kind":"date","left":100,"top":34,"width":150,"parameter":"from"},' +
    '{"name":"deptLabel","left":24,"top":72,"width":70,"caption":"부서"},' +
    '{"name":"deptPick","kind":"choice","left":100,"top":72,"width":150,"parameter":"dept"},' +
    '{"name":"yearEdit","kind":"edit","left":262,"top":34,"width":70,"parameter":"year"},' +
    '{"name":"totalCheck","kind":"check","left":24,"top":130,"width":200,"caption":"합계 표시","parameter":"total"},' +
    '{"name":"again","kind":"edit","left":262,"top":72,"width":70,"parameter":"year"}]},"bands":[]}';
begin
  var Document := TReportDocument.Create;
  var Values := TDictionary<string, Variant>.Create;
  var Dialog := TReportPromptDialog.CreateNew(nil);
  try
    Document.LoadFromText(Template);
    Chk.IsTrue(ReportAsksParameters(Document), 'a designed dialog asks');
    Dialog.Fill(Document, nil, Values);

    Chk.AreEqual('매출 조건', Dialog.Caption, 'its caption');
    Chk.AreEqual(Dialog.ScaleValue(360), Dialog.ClientWidth, 'its width');
    Chk.IsNull(Dialog.EditorOf('who'), 'a parameter with prompt but no control is not asked');

    var Picker := Dialog.EditorOf('from');
    Chk.IsTrue(Picker is TDateTimePicker, 'a date control');
    Chk.AreEqual(Dialog.ScaleValue(100), Picker.Left, 'where the designer put it');
    Chk.AreEqual(Dialog.ScaleValue(34), Picker.Top, 'and how far down');
    Chk.AreEqual(Dialog.ScaleValue(150), Picker.Width, 'as wide');
    Chk.AreEqual('개발', TComboBox(Dialog.EditorOf('dept')).Text, 'the template`s value is chosen');
    Chk.AreEqual('합계 표시', TCheckBox(Dialog.EditorOf('total')).Caption, 'a check has the control`s caption');
    Chk.AreEqual(Dialog.ScaleValue(34), Dialog.EditorOf('year').Top, 'the first control of a parameter is its editor');

    TEdit(Dialog.EditorOf('year')).Text := '2027';
    TCheckBox(Dialog.EditorOf('total')).Checked := True;
    TComboBox(Dialog.EditorOf('dept')).ItemIndex := 0;

    { the choices shown at once: radio buttons, a list }
    var Radio := Dialog.EditorOf('unit') as TRadioGroup;
    Chk.AreEqual('단위', Radio.Caption, 'the frame`s title is the control`s caption');
    Chk.AreEqual(3, Radio.Items.Count);
    Chk.AreEqual(1, Radio.ItemIndex, 'the template`s value is the button that is on');
    Radio.ItemIndex := 2;
    var Regions := Dialog.EditorOf('region') as TListBox;
    Chk.AreEqual(3, Regions.Items.Count);
    Chk.AreEqual(-1, Regions.SelectedIndex, 'nothing chosen without a value');
    Regions.SelectedIndex := 1;

    var Problem: string;
    Chk.IsTrue(Dialog.Read(Values, Problem), 'answered: ' + Problem);
    Chk.AreEqual(1000000, Integer(Values['unit']), 'the radio button`s value');
    Chk.AreEqual('B', VarToStr(Values['region']), 'the list`s');
    Chk.AreEqual(2027, Integer(Values['year']), 'a number from an edit');
    Chk.AreEqual(10, Integer(Values['dept']), 'the choice`s value');
    Chk.IsTrue(Boolean(Values['total']), 'checked');
    Chk.IsTrue(EncodeDate(2026, 7, 1) = TDateTime(Values['from']), 'the date');
    Chk.IsFalse(Values.ContainsKey('who'), 'what was not asked is not answered');

    if ShotFolder <> '' then
    begin
      Dialog.Show;
      Application.ProcessMessages;
      Dialog.SaveScreenshot(TPath.Combine(ShotFolder, 'prompt-designed.bmp'));
    end;
  finally
    Dialog.Free;
    Values.Free;
    Document.Free;
  end;
end;

procedure TReportViewerTests.Prompt_SeveralDialogs;
const
  Template = '{"report":1,"parameters":[{"name":"who","value":"kim"},{"name":"year","kind":"number","value":"2026"}],' +
    '"dialogs":[{"name":"first","caption":"누구","controls":[' +
    '{"name":"whoEdit","kind":"edit","left":16,"top":16,"width":200,"parameter":"who"}]},' +
    '{"name":"second","caption":"언제","controls":[' +
    '{"name":"yearEdit","kind":"edit","left":16,"top":16,"width":200,"parameter":"year"}]}],"bands":[]}';
begin
  var Document := TReportDocument.Create;
  var Values := TDictionary<string, Variant>.Create;
  try
    Document.LoadFromText(Template);
    Chk.AreEqual(2, Document.Dialogs.Count, 'both are read');
    Chk.AreEqual('second', Document.Dialogs[1].Name);
    Chk.AreEqual(2, Length(Document.AskedParameters), 'what all of them ask');

    var Again := TReportDocument.Create;
    try
      Again.LoadFromText(Document.ToXml);
      Chk.AreEqual(2, Again.Dialogs.Count, 'and kept in the file');
      Chk.IsTrue(Document.ToXml.Contains('<dialogs>'), 'as a list');
    finally
      Again.Free;
    end;

    for var I := 0 to 1 do
    begin
      var Dialog := TReportPromptDialog.CreateNew(nil);
      try
        Dialog.Fill(Document, nil, Values, Document.Dialogs[I]);
        Chk.AreEqual(Document.Dialogs[I].Caption, string(Dialog.Caption), 'each its own');
        Chk.IsTrue((Dialog.EditorOf('who') <> nil) = (I = 0), 'with its own controls');
        var Problem: string;
        Chk.IsTrue(Dialog.Read(Values, Problem), Problem);
      finally
        Dialog.Free;
      end;
    end;
    Chk.AreEqual('kim', string(Values['who']));
    Chk.AreEqual(2026, Integer(Values['year']), 'the answers of both');
  finally
    Values.Free;
    Document.Free;
  end;
end;

procedure TReportViewerTests.Prompt_ScriptEvents;
const
  Template = '{"report":1,"parameters":[{"name":"who","value":"kim"},{"name":"year","kind":"number","value":"2026"},' +
    '{"name":"kept","value":"7"}],' +
    '"script":["function opened(d) { d.who = d.who + \"!\"; }",' +
    '"function whoChanged(d) { d.year = d.who.length; }",' +
    '"function accepted(d) { if (d.year < 2000) return \"too early\"; d.who = d.sender; }",' +
    '"function pressed(d) { return d.year > 0; }",' +
    '"function told(d) { return params.who + \" \" + params.year + \" \" + params.kept; }",' +
    '"function total(d) { return value(\"SUM(amount)\"); }", "function field(d) { return row.amount; }",' +
    '"function typo(d) { d.yaer = 1; }"],' +
    '"dialog":{"name":"ask","caption":"조건","width":300,"height":120,"onShow":"opened","onAccept":"accepted",' +
    '"controls":[{"name":"whoEdit","kind":"edit","left":16,"top":16,"width":200,"parameter":"who","onChange":"whoChanged"},' +
    '{"name":"yearEdit","kind":"edit","left":16,"top":48,"width":200,"parameter":"year"},' +
    '{"name":"go","kind":"button","left":112,"top":84,"width":80,"onClick":"pressed"}]},"bands":[]}';
begin
  var Document := TReportDocument.Create;
  var Values := TDictionary<string, Variant>.Create;
  var Dialog := TReportPromptDialog.CreateNew(nil);
  try
    Document.LoadFromText(Template);
    Chk.IsTrue(Document.ToXml.Contains('onShow="opened"') and Document.ToXml.Contains('onChange="whoChanged"'),
      'the handlers are in the file');
    Dialog.Fill(Document, nil, Values);
    var Who := Dialog.EditorOf('who') as TEdit;
    var Year := Dialog.EditorOf('year') as TEdit;
    Chk.AreEqual('kim!', Who.Text, 'OnShow wrote into a parameter before the dialog is seen');

    Who.Text := 'park';
    Dialog.FireEvent('whoChanged', 'whoEdit');
    Chk.AreEqual('4', Year.Text, 'a control''s OnChange sets another');

    var Problem: string;
    Chk.IsFalse(Dialog.Accept(Values, Problem), 'OnAccept keeps the dialog open');
    Chk.AreEqual('too early', Problem, 'and says why');
    Chk.AreEqual(0, Values.Count, 'nothing is answered then');

    Year.Text := '2027';
    Chk.IsTrue(Dialog.Accept(Values, Problem), Problem);
    Chk.AreEqual('ask', string(Values['who']), 'the sender is the dialog; what the function wrote is answered');
    Chk.AreEqual(2027, Integer(Values['year']));

    Chk.IsTrue(Boolean(Dialog.FireEvent('pressed', 'go')), 'a button''s function says yes or no');
    Chk.WillRaise(
      procedure
      begin
        Dialog.FireEvent('nobody', 'go');
      end, EReportEngine, 'a handler the script does not have');

    Chk.AreEqual('ask 2027 7', string(Dialog.FireEvent('told', 'go')), 'params: as answered now, and what no editor has');
    for var Name in ['total', 'field', 'typo'] do
    begin
      var Said := '';
      try
        Dialog.FireEvent(Name, 'go');
      except
        on Error: EReportScript do
          Said := Error.Problem;
      end;
      Chk.IsTrue(Said.Contains(if Name = 'typo' then 'extensible' else '대화상자에서는'), Name + ': ' + Said);
    end;
  finally
    Dialog.Free;
    Values.Free;
    Document.Free;
  end;
end;

procedure TReportViewerTests.Prompt_EveryInputTellsItsChange;
const
  Kinds: array[0..5] of string = ('edit', 'date', 'check', 'choice', 'radio', 'list');
begin
  var Text := '{"report":1,"parameters":[{"name":"count","kind":"number","value":"0"}';
  for var Kind in Kinds do
    Text := Text + Format(',{"name":"p%s","kind":"%s","choices":["a=A","b=B"]}', [Kind,
      if Kind = 'date' then 'date' else if Kind = 'check' then 'check' else 'text']);
  Text := Text + '],"script":["function changed(d) { d.count = d.count + 1; }"],"dialog":{"width":300,"height":400,' +
    '"controls":[{"name":"countEdit","kind":"edit","left":8,"top":8,"parameter":"count"}';
  for var I := 0 to High(Kinds) do
    Text := Text + Format(',{"name":"c%s","kind":"%s","left":8,"top":%d,"width":200,"height":40,"parameter":"p%s",' +
      '"onChange":"changed"}', [Kinds[I], Kinds[I], 48 + I * 48, Kinds[I]]);
  Text := Text + ']},"bands":[]}';

  var Document := TReportDocument.Create;
  var Values := TDictionary<string, Variant>.Create;
  var Dialog := TReportPromptDialog.CreateNew(nil);
  try
    Document.LoadFromText(Text);
    Dialog.Fill(Document, nil, Values);
    var Count := Dialog.EditorOf('count') as TEdit;
    var Told := 0;
    var Silent := '';
    for var Kind in Kinds do
    begin
      var Editor := Dialog.EditorOf('p' + Kind);
      Chk.IsNotNull(Editor, Kind);
      { as the reader would: the control's own way of saying it changed }
      if Editor is TEdit then
        TEdit(Editor).Text := 'x'
      else if Editor is TDateTimePicker then
        TDateTimePicker(Editor).Date := EncodeDate(2026, 5, 1)
      else if Editor is TCheckBox then
        TCheckBox(Editor).Checked := True
      else if Editor is TComboBox then
        TComboBox(Editor).ItemIndex := 1
      else if Editor is TRadioGroup then
        TRadioGroup(Editor).ItemIndex := 1
      else
        TListBox(Editor).SelectedIndex := 1;
      if Count.Text = IntToStr(Told + 1) then
        Inc(Told)
      else
      begin
        { what the program sets is not told by these (as in Delphi): the reader's own change is, by this event }
        var Heard := (Editor is TDateTimePicker) and Assigned(TDateTimePicker(Editor).OnChange) or
          (Editor is TComboBox) and Assigned(TComboBox(Editor).OnChange) or
          (Editor is TRadioGroup) and Assigned(TRadioGroup(Editor).OnClick) or
          (Editor is TListBox) and Assigned(TListBox(Editor).OnSelect);
        if not Heard then
          Silent := Silent + Kind + ' ';
      end;
    end;
    Chk.AreEqual(2, Told, 'an edit and a check box tell what the program sets too');
    Chk.AreEqual('', Silent, 'every kind of input has its change heard');
  finally
    Dialog.Free;
    Values.Free;
    Document.Free;
  end;
end;

procedure TReportViewerTests.Prompt_ButtonsOfItsOwn;
const
  Template = '{"report":1,"parameters":[{"name":"who","value":"kim"}],' +
    '"dialog":{"caption":"조건","width":300,"height":120,"controls":[' +
    '{"name":"whoEdit","kind":"edit","left":16,"top":16,"width":200,"parameter":"who"},' +
    '{"name":"go","kind":"button","left":112,"top":76,"width":80,"caption":"조회"},' +
    '{"name":"stop","kind":"button","left":204,"top":76,"width":80,"role":"cancel"}]},"bands":[]}';
begin
  var Document := TReportDocument.Create;
  var Values := TDictionary<string, Variant>.Create;
  var Dialog := TReportPromptDialog.CreateNew(nil);
  try
    Document.LoadFromText(Template);
    Chk.IsTrue(Document.Dialog.HasButtons);
    Chk.IsTrue(Document.ToXml.Contains('role="cancel"'), 'the role is in the file');
    Dialog.Fill(Document, nil, Values);
    Chk.AreEqual(Dialog.ScaleValue(120), Dialog.ClientHeight, 'no room is added under its own buttons');
    Chk.IsNull(Dialog.FindComponent('btnOK'), 'and no buttons');

    var Go := Dialog.FindComponent('Buttongo') as TButton;
    var Stop := Dialog.FindComponent('Buttonstop') as TButton;
    Chk.AreEqual('조회', Go.Caption, 'its caption');
    Chk.IsTrue(Go.Default and (Go.ModalResult = mrOk), 'the first OK button is the default');
    Chk.AreEqual(SRes(@SCommonCancel), Stop.Caption, 'without one, the role`s word');
    Chk.IsTrue(Stop.Cancel and (Stop.ModalResult = mrCancel), 'Esc is the cancel button`s');
    Chk.AreEqual(Dialog.ScaleValue(204), Stop.Left, 'where the designer put it');
  finally
    Dialog.Free;
    Values.Free;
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

{ the pages of a template, one drawn at ADpi }
function DrawnPage(const ATemplate, AFileName: string; ADpi: Integer; AOutput: TReportOutput): Cardinal;
begin
  var Report := autofree TReport.Create(nil);
  Report.Template.Text := ATemplate.Replace('''', '"');
  var Pages := autofree Report.Prepare;
  if Pages.Warnings.Count > 0 then
    raise Exception.Create(Pages.Warnings.Text);
  var Painter := autofree TReportPainter.Create(Pages);
  var PerMm := 96 / 25.4;
  var Canvas := autofree TD2DBitmapCanvas.Create(Round(Pages[0].Width / 25.4 * ADpi), Round(Pages[0].Height / 25.4 * ADpi),
    ADpi);
  Canvas.BeginDraw;
  Canvas.FillRect(RectF(0, 0, Pages[0].Width * PerMm + 1, Pages[0].Height * PerMm + 1), TColorArgb.FromRGB(255, 255, 255));
  Painter.Paint(Canvas, Pages[0], TPointF.Create(0, 0), PerMm, AOutput);
  Canvas.EndDraw;
  if AFileName <> '' then
  begin
    Canvas.SaveToPng(ChangeFileExt(AFileName, '.png'));
    TReportPdf.SaveToFile(Pages, ChangeFileExt(AFileName, '.pdf'));
  end;
  { the middle of the page }
  Result := Canvas.SnapshotPixel(Round(Pages[0].Width / 50.8 * ADpi), Round(Pages[0].Height / 50.8 * ADpi));
end;

procedure TReportViewerTests.Stamp_LooksPressed;
const
  Sheet = '{''report'':1,''paper'':''custom'',''paperWidth'':150,''paperHeight'':100,''bands'':[{''type'':''title'',''height'':78,' +
    '''items'':[{''type'':''text'',''name'':''a'',''left'':5,''top'':8,''width'':60,''height'':8,''fontSize'':13,''text'':''대표이사  홍 길 동 (인)''},' +
    '{''type'':''stamp'',''left'':44,''top'':3,''width'':15,''height'':15,''text'':''홍길동'',''over'':''a''},' +
    '{''type'':''text'',''left'':5,''top'':32,''width'':60,''height'':8,''fontSize'':13,''text'':''담당자  남궁민수''},' +
    '{''type'':''stamp'',''kind'':''oval'',''left'':37,''top'':26,''width'':11,''height'':16,''text'':''남궁민수'',''wear'':70},' +
    '{''type'':''text'',''left'':5,''top'':58,''width'':60,''height'':8,''fontSize'':14,''bold'':true,''text'':''한빛산업협회장''},' +
    '{''type'':''stamp'',''kind'':''square'',''left'':34,''top'':48,''width'':24,''height'':24,''text'':''한빛산업협회장''},' +
    '{''type'':''text'',''left'':70,''top'':14,''width'':60,''height'':8,''fontSize'':14,''bold'':true,''text'':''주식회사 한빛상사''},' +
    '{''type'':''stamp'',''kind'':''company'',''left'':98,''top'':3,''width'':28,''height'':28,''text'':''주식회사 한빛상사''},' +
    '{''type'':''text'',''left'':70,''top'':55,''width'':60,''height'':8,''fontSize'':14,''text'':''인감 그대로 Lumi Inc.''},' +
    '{''type'':''stamp'',''left'':100,''top'':46,''width'':26,''height'':26,''text'':''이순신'',''tilt'':0,''wear'':0}]}]}';
begin
  var Folder := GetEnvironmentVariable('LUMI_REPORT_SHOTS');
  DrawnPage(Sheet, if Folder = '' then '' else TPath.Combine(Folder, 'stamps'), 300, roPrint);

  DrawnPage(Sheet, if Folder = '' then '' else TPath.Combine(Folder, 'stamps-screen'), 120, roPreview);

  { a scan on paper that is not quite white: the paper is taken out, the ink is not }
  var Scan := autofree TBitmap.Create;
  Scan.SetSize(200, 200);
  Scan.Canvas.Brush.Color := TColor($E8F0F2);
  Scan.Canvas.FillRect(Rect(0, 0, 200, 200));
  Scan.Canvas.Pen.Color := TColor($2030C0);
  Scan.Canvas.Pen.Width := 14;
  Scan.Canvas.Ellipse(20, 20, 180, 180);
  var Stream := autofree TBytesStream.Create;
  Scan.SaveToStream(Stream);
  var Scanned := '{''report'':1,''paper'':''custom'',''paperWidth'':40,''paperHeight'':40,''bands'':[{''type'':''background'',' +
    '''height'':40,''items'':[{''type'':''shape'',''width'':40,''height'':40,''fill'':''#A0C0FF''},{''type'':''stamp'',''left'':%d,' +
    '''width'':40,''height'':40,''tilt'':0,''wear'':0,''data'':''' + ReportBytesToText(Copy(Stream.Bytes, 0, Stream.Size)) + '''}]}]}';
  Chk.AreEqual(Integer($A0C0FF), Integer(DrawnPage(Format(Scanned, [0]), if Folder = '' then '' else
    TPath.Combine(Folder, 'stamp-scan'), 96, roPrint) and $FFFFFF), 'inside the ring there is the page');
  var OnRing := DrawnPage(Format(Scanned, [16]), '', 96, roPrint);
  Chk.IsTrue(((OnRing shr 16) and $FF > 150) and (OnRing and $FF < 130), 'and on it the ink: ' + IntToHex(OnRing, 8));

  { black under the ink stays darker than the ink alone, and neither is the paper }
  var Page := '{''report'':1,''paper'':''custom'',''paperWidth'':40,''paperHeight'':40,''bands'':[{''type'':''background'',''height'':40,' +
    '''items'':[%s{''type'':''stamp'',''kind'':''square'',''left'':-20,''top'':-20,''width'':80,''height'':80,''text'':''-'',''tilt'':0,''wear'':0}]}]}';
  var Black := '{''type'':''shape'',''width'':40,''height'':40,''fill'':''#000000''},';
  var OnPaper := DrawnPage(Page.Replace('%s', ''), '', 96, roPrint);
  var OnBlack := DrawnPage(Page.Replace('%s', Black), '', 96, roPrint);
  Chk.IsTrue((OnPaper shr 16) and $FF > 170, 'red: ' + IntToHex(OnPaper, 8));
  Chk.IsTrue((OnPaper shr 8) and $FF < 90, 'not pink: ' + IntToHex(OnPaper, 8));
  Chk.IsTrue((OnBlack shr 16) and $FF < (OnPaper shr 16) and $FF, 'what is under it shows: ' + IntToHex(OnBlack, 8));
end;

{ no width or height, and one of its own that is stretched with the frame }
procedure TReportViewerTests.Svg_IsDrawn;
const
  Drawing = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 10"><rect width="20" height="10" fill="#00f"/>' +
    '<rect x="8" y="3" width="4" height="4" fill="#0a0"/></svg>';
  Page = '{''report'':1,''paper'':''custom'',''paperWidth'':40,''paperHeight'':40,''bands'':[{''type'':''background'',''height'':40,' +
    '''items'':[{''type'':''image'',''left'':%d,''width'':40,''height'':40,''fit'':''%s'',''data'':''%s''}]}]}';
begin
  var Data := ReportBytesToText(TEncoding.UTF8.GetBytes(Drawing));
  Chk.AreEqual(Integer($00AA00), Integer(DrawnPage(Format(Page, [0, 'contain', Data]), '', 96, roPrint) and $FFFFFF), 'its middle');
  Chk.AreEqual(Integer($0000FF), Integer(DrawnPage(Format(Page, [12, 'contain', Data]), '', 96, roPrint) and $FFFFFF), 'its ground');
  Chk.AreEqual(Integer($FFFFFF), Integer(DrawnPage(Format(Page.Replace('''left''', '''top'''), [15, 'contain', Data]), '', 96, roPrint) and
    $FFFFFF), 'nothing over it: it keeps its shape');
  Chk.AreEqual(Integer($0000FF), Integer(DrawnPage(Format(Page.Replace('''left''', '''top'''), [15, 'stretch', Data]), '', 96, roPrint) and
    $FFFFFF), 'stretched it fills the frame');
end;

procedure TReportViewerTests.ShowOn_IsKeptByThePainter;
const
  Page = '{''report'':1,''paper'':''custom'',''paperWidth'':40,''paperHeight'':40,''bands'':[{''type'':''background'',''height'':40,' +
    '''items'':[{''type'':''shape'',''width'':40,''height'':40,''fill'':''#0000FF'',''showOn'':[''preview'']}]}]}';
begin
  Chk.AreEqual(Integer($0000FF), Integer(DrawnPage(Page, '', 96, roPreview) and $FFFFFF), 'on the screen');
  Chk.AreEqual(Integer($FFFFFF), Integer(DrawnPage(Page, '', 96, roPrint) and $FFFFFF), 'not on paper');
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

end.
