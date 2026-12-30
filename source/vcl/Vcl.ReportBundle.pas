unit Vcl.ReportBundle;

{ TReportBundle: several reports previewed, printed and saved as one document, with a cover in front. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Reporting.Pages,
  Reporting.Engine,
  Reporting.PdfArchive,
  Reporting.Pdf,
  Reporting.Excel,
  Reporting.Signature,
  Reporting.Bundle,
  Vcl.Report;
{$ENDREGION}

type
  TReportBundleItem = class(TCollectionItem)
  private
    FReport: TReport;
    FOwnReport: TReport;
    FFileName: string;
    FTitle: string;
    FEnabled: Boolean;
    procedure SetReport(AValue: TReport);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
  published
    { the report; nil: made from FileName }
    property Report: TReport read FReport write SetReport;
    { a template's file }
    property FileName: string read FFileName write FFileName;
    { on the cover and in the outline; empty: the template's title }
    property Title: string read FTitle write FTitle;
    property Enabled: Boolean read FEnabled write FEnabled default True;
  end;

  /// <summary>The reports of a bundle, printed or previewed in this order.</summary>
  TReportBundleItems = class(TOwnedCollection)
  private
    function GetItem(AItem: Integer): TReportBundleItem;
  public
    function Add: TReportBundleItem; overload;
    function Add(AReport: TReport; const ATitle: string = ''): TReportBundleItem; overload;
    function Add(const AFileName: string; const ATitle: string = ''): TReportBundleItem; overload;
    property Items[AItem: Integer]: TReportBundleItem read GetItem; default;
  end;

  { a report the bundle made from a file, before it is used: its rows, its parameters }
  TReportBundleEvent = procedure(ASender: TObject; AReport: TReport) of object;

  /// <summary>Previews, prints and saves several reports, with a cover, as one document.</summary>
  TReportBundle = class(TComponent)
  private
    FTitle: string;
    FReports: TReportBundleItems;
    FCover: TReport;
    FOwnCover: TReport;
    FCoverFile: string;
    FNumbering: TReportBundleNumbering;
    FNewSheet: Boolean;
    FConfirmPrinter: Boolean;
    FInkLevel: Integer;
    FBarcodeTrim: Integer;
    FParameters: TDictionary<string, Variant>;
    FSigningKey: TReportSigningKey;
    FUseSampleData: Boolean;
    FOnLoadReport: TReportBundleEvent;
    function GetParameter(const AParameter: string): Variant;
    procedure SetParameter(const AParameter: string; const AValue: Variant);
    procedure SetReports(AValue: TReportBundleItems);
    procedure SetCover(AValue: TReport);
    { from its file, unless there is one }
    function Loaded(AReport: TReport; var AOwn: TReport; const AFileName: string): TReport;
    function CoverInUse: TReport;
    function ReportsInUse: TArray<TReport>;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { a bundle's file (.lumibundle): the templates' files, the cover and the rest }
    procedure LoadFromFile(const AFileName: string);
    procedure SaveToFile(const AFileName: string);
    { what the templates ask, one dialog after another; a parameter several have by the same name is asked once. False:
      the reader closed one. Preview and Print ask; Prepare and the exports do not }
    function AskParameters: Boolean;
    { the pages of all; the caller frees them }
    function Prepare: TReportPages;
    { from another thread or an event of a report: Prepare stops with EReportCancelled }
    procedure Cancel;
    procedure Preview;
    { False: nothing was printed }
    function Print: Boolean;
    procedure ExportPdf(const AFileName: string); overload;
    procedure ExportPdf(const AFileName: string; const AOptions: TReportPdfOptions); overload;
    procedure ExportPdf(AStream: TStream; const AOptions: TReportPdfOptions); overload;
    { a sheet for each report }
    procedure ExportExcel(const AFileName: string; ASheets: TReportExcelSheets = xsOne);
    procedure ExportHwpx(const AFileName: string);
    { given to every report }
    property Parameters[const AParameter: string]: Variant read GetParameter write SetParameter;
    { for the reports that have none of their own }
    property SigningKey: TReportSigningKey read FSigningKey write FSigningKey;
    { the templates' sample rows where there are no others: for a designer }
    property UseSampleData: Boolean read FUseSampleData write FUseSampleData;
  published
    { [BundleTitle] in the templates, the document's title in a file }
    property Title: string read FTitle write FTitle;
    property Reports: TReportBundleItems read FReports write SetReports;
    { its table "contents" lists the reports: number, title, page, pages. nil: made from CoverFile; without either the
      first report begins the document }
    property Cover: TReport read FCover write SetCover;
    property CoverFile: string read FCoverFile write FCoverFile;
    { what Page and TotalPages count; BundlePage and BundlePages always go through all the reports }
    property Numbering: TReportBundleNumbering read FNumbering write FNumbering default bnEach;
    { for both sides of the paper: a report begins on a new sheet }
    property NewSheet: Boolean read FNewSheet write FNewSheet default False;
    property ConfirmPrinter: Boolean read FConfirmPrinter write FConfirmPrinter default True;
    property InkLevel: Integer read FInkLevel write FInkLevel default 100;
    property BarcodeTrim: Integer read FBarcodeTrim write FBarcodeTrim default REPORT_BARCODE_TRIM;
    property OnLoadReport: TReportBundleEvent read FOnLoadReport write FOnLoadReport;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Variants,
  Reporting.Hwpx,
  Vcl.Printers;
{$ENDREGION}

{$REGION 'TReportBundleItem'}
constructor TReportBundleItem.Create(ACollection: TCollection);
begin
  inherited;
  FEnabled := True;
end;

destructor TReportBundleItem.Destroy;
begin
  FOwnReport.Free;
  inherited;
end;

procedure TReportBundleItem.Assign(ASource: TPersistent);
begin
  if ASource is TReportBundleItem then
  begin
    var Source := TReportBundleItem(ASource);
    Report := Source.Report;
    FileName := Source.FileName;
    Title := Source.Title;
    Enabled := Source.Enabled;
  end
  else
    inherited;
end;

procedure TReportBundleItem.SetReport(AValue: TReport);
begin
  FReport := AValue;
  var Bundle := Collection.Owner as TComponent;
  if (AValue <> nil) and (Bundle <> nil) then
    AValue.FreeNotification(Bundle);
end;

function TReportBundleItem.GetDisplayName: string;
begin
  Result := if FTitle <> '' then FTitle else if FReport <> nil then FReport.Name else if FFileName <> '' then
    ExtractFileName(FFileName) else inherited GetDisplayName;
end;

function TReportBundleItems.GetItem(AItem: Integer): TReportBundleItem;
begin
  Result := TReportBundleItem(inherited GetItem(AItem));
end;

function TReportBundleItems.Add: TReportBundleItem;
begin
  Result := TReportBundleItem(inherited Add);
end;

function TReportBundleItems.Add(AReport: TReport; const ATitle: string): TReportBundleItem;
begin
  Result := Add;
  Result.Report := AReport;
  Result.Title := ATitle;
end;

function TReportBundleItems.Add(const AFileName: string; const ATitle: string): TReportBundleItem;
begin
  Result := Add;
  Result.FileName := AFileName;
  Result.Title := ATitle;
end;
{$ENDREGION}

{$REGION 'TReportBundle'}
constructor TReportBundle.Create(AOwner: TComponent);
begin
  inherited;
  FReports := TReportBundleItems.Create(Self, TReportBundleItem);
  FParameters := TDictionary<string, Variant>.Create;
  FConfirmPrinter := True;
  FInkLevel := 100;
  FBarcodeTrim := REPORT_BARCODE_TRIM;
end;

destructor TReportBundle.Destroy;
begin
  FreeAndNil(FReports);
  FOwnCover.Free;
  FParameters.Free;
  inherited;
end;

procedure TReportBundle.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if AOperation <> opRemove then
    Exit;
  if AComponent = FCover then
    FCover := nil;
  if FReports <> nil then
    for var I := 0 to FReports.Count - 1 do
      if FReports[I].FReport = AComponent then
        FReports[I].FReport := nil;
end;

procedure TReportBundle.SetReports(AValue: TReportBundleItems);
begin
  FReports.Assign(AValue);
end;

procedure TReportBundle.SetCover(AValue: TReport);
begin
  FCover := AValue;
  if AValue <> nil then
    AValue.FreeNotification(Self);
end;

function TReportBundle.GetParameter(const AParameter: string): Variant;
begin
  if not FParameters.TryGetValue(LowerCase(AParameter), Result) then
    Result := Null;
end;

procedure TReportBundle.SetParameter(const AParameter: string; const AValue: Variant);
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
    FParameters.Remove(LowerCase(AParameter))
  else
    FParameters.AddOrSetValue(LowerCase(AParameter), AValue);
end;

procedure TReportBundle.LoadFromFile(const AFileName: string);
begin
  var Source: TReportBundleFile;
  Source.LoadFromFile(AFileName);
  FTitle := Source.Title;
  FNumbering := Source.Numbering;
  FNewSheet := Source.NewSheet;
  Cover := nil;
  FCoverFile := Source.Cover;
  FReports.Clear;
  for var Part in Source.Parts do
    FReports.Add(Part.FileName, Part.Title).Enabled := Part.Enabled;
end;

procedure TReportBundle.SaveToFile(const AFileName: string);
begin
  var Target := Default(TReportBundleFile);
  Target.Title := FTitle;
  Target.Numbering := FNumbering;
  Target.NewSheet := FNewSheet;
  Target.Cover := if FCover <> nil then FCover.FileName else FCoverFile;
  for var I := 0 to FReports.Count - 1 do
  begin
    var Part: TReportBundlePart;
    Part.FileName := if FReports[I].Report <> nil then FReports[I].Report.FileName else FReports[I].FileName;
    Part.Title := FReports[I].Title;
    Part.Enabled := FReports[I].Enabled;
    Target.Parts := Target.Parts + [Part];
  end;
  Target.SaveToFile(AFileName);
end;

function TReportBundle.Loaded(AReport: TReport; var AOwn: TReport; const AFileName: string): TReport;
begin
  Result := AReport;
  if (Result = nil) and (AFileName <> '') then
  begin
    { the same one until another file is named: it has the answers to what it asked }
    if (AOwn = nil) or (AOwn.FileName <> AFileName) then
    begin
      FreeAndNil(AOwn);
      AOwn := TReport.Create(nil);
      AOwn.FileName := AFileName;
      if Assigned(FOnLoadReport) then
        FOnLoadReport(Self, AOwn);
    end;
    Result := AOwn;
  end;
  if Result <> nil then
    for var Parameter in FParameters do
      Result.Parameters[Parameter.Key] := Parameter.Value;
end;

function TReportBundle.CoverInUse: TReport;
begin
  Result := Loaded(FCover, FOwnCover, FCoverFile);
end;

{ in the order printed; nil for an item without one }
function TReportBundle.ReportsInUse: TArray<TReport>;
begin
  Result := nil;
  for var I := 0 to FReports.Count - 1 do
    if FReports[I].Enabled then
      Result := Result + [Loaded(FReports[I].FReport, FReports[I].FOwnReport, FReports[I].FFileName)];
end;

function TReportBundle.AskParameters: Boolean;
begin
  Result := True;
  var Known := autofree TDictionary<string, Variant>.Create;
  for var Report in [CoverInUse] + ReportsInUse do
  begin
    if Report = nil then
      Continue;
    var Names: TArray<string> := nil;
    var Document := Report.CreateDocument;
    try
      for var Parameter in Document.AskedParameters do
        Names := Names + [LowerCase(Parameter.Name)];
    finally
      Document.Free;
    end;

    var IsAsked := False;
    for var Name in Names do
    begin
      var Answer: Variant;
      if Known.TryGetValue(Name, Answer) then
        Report.Parameters[Name] := Answer
      else
        IsAsked := True;
    end;
    if IsAsked and not Report.AskParameters then
      Exit(False);
    for var Name in Names do
      Known.AddOrSetValue(Name, Report.Parameters[Name]);
  end;
end;

function EngineMaker(ARun: TReportRun): TReportEngineMaker;
begin
  Result :=
    function: TReportEngine
    begin
      Result := ARun.NewEngine;
    end;
end;

function TReportBundle.Prepare: TReportPages;
begin
  var Runs := autofree TObjectList<TReportRun>.Create;
  var Maker := autofree TReportBundleMaker.Create(FTitle);
  Maker.Numbering := FNumbering;
  Maker.NewSheet := FNewSheet;

  var Front := CoverInUse;
  if Front <> nil then
  begin
    var Run := TReportRun.Create(Front, FSigningKey, FUseSampleData);
    Runs.Add(Run);
    Maker.SetCover(EngineMaker(Run), Run.Data);
  end;
  for var I := 0 to FReports.Count - 1 do
  begin
    var Item := FReports[I];
    if not Item.Enabled then
      Continue;
    var Report := Loaded(Item.FReport, Item.FOwnReport, Item.FFileName);
    if Report = nil then
      Continue;
    var Run := TReportRun.Create(Report, FSigningKey, FUseSampleData);
    Runs.Add(Run);
    Maker.Add(EngineMaker(Run), if Item.Title <> '' then Item.Title else if Run.Document.Title <> '' then
      Run.Document.Title else TPath.GetFileNameWithoutExtension(Report.FileName));
  end;
  Result := Maker.Run;
end;

procedure TReportBundle.Cancel;
begin
  for var Report in [CoverInUse] + ReportsInUse do
    if Report <> nil then
      Report.Cancel;
end;

procedure TReportBundle.Preview;
begin
  if not AskParameters then
    Exit;
  var Pages := autofree Prepare;
  PreviewReportPages(Pages, FInkLevel, FBarcodeTrim);
end;

function TReportBundle.Print: Boolean;
begin
  if not AskParameters then
    Exit(False);
  var Pages := autofree Prepare;
  var Options := ReportPrintOptions(Pages);
  Options.ConfirmPrinter := FConfirmPrinter;
  Options.InkLevel := FInkLevel;
  Result := TPrintJob.Print(ReportPrintable(Pages, FBarcodeTrim), Options) > 0;
end;

procedure TReportBundle.ExportPdf(const AFileName: string);
begin
  ExportPdf(AFileName, TReportPdfOptions.Default);
end;

procedure TReportBundle.ExportPdf(const AFileName: string; const AOptions: TReportPdfOptions);
begin
  var Pages := autofree Prepare;
  TReportPdf.SaveToFile(Pages, AFileName, AOptions);
end;

procedure TReportBundle.ExportPdf(AStream: TStream; const AOptions: TReportPdfOptions);
begin
  var Pages := autofree Prepare;
  TReportPdf.SaveToStream(Pages, AStream, AOptions);
end;

procedure TReportBundle.ExportExcel(const AFileName: string; ASheets: TReportExcelSheets);
begin
  var Pages := autofree Prepare;
  TReportExcel.SaveToFile(Pages, AFileName, ASheets);
end;

procedure TReportBundle.ExportHwpx(const AFileName: string);
begin
  var Pages := autofree Prepare;
  TReportHwpx.SaveToFile(Pages, AFileName);
end;
{$ENDREGION}

end.
