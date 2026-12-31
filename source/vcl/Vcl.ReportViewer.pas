unit Vcl.ReportViewer;

{ TReportViewer: a report's pages on a form, one under the other, with a bar to turn, zoom, search, print and export.
  The preview window (TReport.Preview) is a window of its own; this is a control that stands beside others. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ScrollControl,
  Vcl.Bar,
  Vcl.Edit,
  Vcl.TreeView,
  Vcl.Splitter,
  Reporting.Model,
  Reporting.Pages,
  Vcl.Report,
  Reporting.PdfCrypt,
  Reporting.Pdf,
  Reporting.Excel;
{$ENDREGION}

type
  TReportZoomMode = (rzCustom, rzPageWidth, rzWholePage);

  { what stands to the left of the pages }
  TReportSidePane = (spNone, spOutline, spThumbnails);

  { a text found: a part of one line of a page }
  TReportFound = record
    { from 0; -1: nothing found }
    Page: Integer;
    Mark: Integer;
    { from 1, in the line's text }
    Start, Count: Integer;
    class function None: TReportFound; static;
    function IsFound: Boolean;
  end;

  { the reader pressed an item or a cell with a Target }
  TReportLinkEvent = procedure(ASender: TObject; const ATarget: string) of object;

  { the pages alone. TReportViewer has one; it can be used without the bar }
  TReportPageView = class(TScrollControl)
  strict private
    FPages: TReportPages;
    FPainter: TReportPainter;
    { of each page, in the content's units }
    FTops: TArray<Integer>;
    FZoom: Double;
    FZoomMode: TReportZoomMode;
    FPageNumber: Integer;
    FFound: TReportFound;
    FIsDragging: Boolean;
    FDragFrom: TPoint;
    FDragScroll: TPoint;
    FOnPageChange: TNotifyEvent;
    FOnZoomChange: TNotifyEvent;
    FOnLinkClick: TReportLinkEvent;
    FSelectText: Boolean;
    { the lines chosen: a page and its text marks, in the order they are read; -1: none }
    FChosenPage: Integer;
    FChosen: TArray<Integer>;
    { the drag that chooses: its page and its two corners, millimetres }
    FIsChoosing: Boolean;
    FChooseFrom, FChooseTo: TPointF;
    FOnSelectionChange: TNotifyEvent;
    procedure Arrange;
    function PageUnder(AX, AY: Integer): Integer;
    procedure Choose(APage: Integer; const AArea: TRectF);
    procedure Chosen(APage: Integer; const AMarks: TArray<Integer>);
    procedure SetSelectText(AValue: Boolean);
    function LinkUnder(AX, AY: Integer; out ALink: TReportLink): Boolean;
    function UnitsPerMm: Double;
    function PageCount: Integer;
    function PageRect(APage: Integer): TRect;
    { of a part of a line, in millimetres on its page, the line lying flat }
    function PartRect(const AMark: TReportMark; AStart, ACount: Integer): TRectF;
    procedure SetPageNumber(AValue: Integer);
    procedure SetCurrent(APage: Integer);
    procedure SetZoom(AValue: Double);
    procedure SetZoomMode(AValue: TReportZoomMode);
    procedure WMCancelMode(var AMessage: TMessage); message WM_CANCELMODE;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure Resize; override;
    procedure Scrolled; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { the caller's: they stay until other pages or nil are shown }
    procedure ShowPages(APages: TReportPages);
    { the next place of AText after the last one found, round the end; the case does not matter }
    function Find(const AText: string; ABackward: Boolean = False): Boolean;
    procedure ClearFound;
    { a height on a page, millimetres, at the top of the view; the page from 1 }
    procedure ShowPlace(APage: Integer; ATop: Double);
    { the texts of a page the area touches, millimetres from the page's corner }
    procedure SelectArea(APage: Integer; const AArea: TRectF);
    { all the text of the page that is open }
    procedure SelectAll;
    procedure ClearSelection;
    function HasSelection: Boolean;
    { a line of the page a line, what stands side by side parted by tabs: as a sheet takes it }
    function SelectedText: string;
    procedure CopySelection;
    { a drag chooses text and does not move the sheet. Without it, a drag with Shift does }
    property SelectText: Boolean read FSelectText write SetSelectText;
    property OnSelectionChange: TNotifyEvent read FOnSelectionChange write FOnSelectionChange;
    property Found: TReportFound read FFound;
    { from 1; 0: no pages }
    property PageNumber: Integer read FPageNumber write SetPageNumber;
    { 1: the size on paper }
    property Zoom: Double read FZoom write SetZoom;
    property ZoomMode: TReportZoomMode read FZoomMode write SetZoomMode;
    property OnPageChange: TNotifyEvent read FOnPageChange write FOnPageChange;
    property OnZoomChange: TNotifyEvent read FOnZoomChange write FOnZoomChange;
    property OnLinkClick: TReportLinkEvent read FOnLinkClick write FOnLinkClick;
  end;

  { the pages small, one under the other; a press goes to one }
  TReportThumbnails = class(TScrollControl)
  strict private
    FPages: TReportPages;
    FPainter: TReportPainter;
    { of each page, in the content's units }
    FTops: TArray<Integer>;
    FPerMm: Double;
    FPageNumber: Integer;
    FOnChoose: TNotifyEvent;
    procedure Arrange;
    procedure Choose(APage: Integer);
    procedure SetPageNumber(AValue: Integer);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Resize; override;
    procedure Scrolled; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { the caller's, as the view's }
    procedure ShowPages(APages: TReportPages);
    function HasPages(APages: TReportPages): Boolean;
    { the picture of a page, from 0, on the control }
    function PageRect(APage: Integer): TRect;
    { from 1: the one that is open, kept in sight }
    property PageNumber: Integer read FPageNumber write SetPageNumber;
    { the reader chose PageNumber }
    property OnChoose: TNotifyEvent read FOnChoose write FOnChoose;
  end;

  /// <summary>A report viewer placed on a form: shows the pages of <c>Report</c>, searches, prints and exports them.</summary>
  TReportViewer = class(TCustomControl)
  strict private
    FOutline: TTreeView;
    FThumbnails: TReportThumbnails;
    FSplitter: TSplitter;
    FSidePane: TReportSidePane;
    FSideWidth: Integer;
    { the lines of the tree, as the pages' Outline }
    FOutlineNodes: TArray<TTreeNode>;
    { the outline moves the pages: they do not move it }
    FIsGoing: Boolean;
    FReport: TReport;
    FPages: TReportPages;
    FView: TReportPageView;
    FBar: TToolBar;
    FSearch: TEdit;
    FPageText: TToolItem;
    FZoomText: TToolItem;
    FShowToolBar: Boolean;
    FConfirmPrinter: Boolean;
    FInkLevel: Integer;
    FBarcodeTrim: Integer;
    FOnPageChange: TNotifyEvent;
    FOnLinkClick: TReportLinkEvent;
    procedure SetOnLinkClick(AValue: TReportLinkEvent);
    procedure ViewLinkClick(ASender: TObject; const ATarget: string);
    procedure Arrange;
    procedure BuildBar;
    procedure FillBar;
    procedure FindNext;
    procedure FindBefore;
    function GetPageCount: Integer;
    function GetPageNumber: Integer;
    function GetZoom: Double;
    function GetZoomMode: TReportZoomMode;
    function IsZoomStored: Boolean;
    function SideControl: TControl;
    procedure FillOutline;
    procedure MarkOutline;
    procedure OutlineSelected(ANode: TTreeNode);
    procedure SplitterMoved(ASender: TObject);
    procedure ThumbnailChosen(ASender: TObject);
    procedure ToggleSide(APane: TReportSidePane);
    procedure SetSidePane(AValue: TReportSidePane);
    procedure SetSideWidth(AValue: Integer);
    procedure SetPageNumber(AValue: Integer);
    procedure SetReport(AValue: TReport);
    procedure SetShowToolBar(AValue: Boolean);
    procedure SetZoom(AValue: Double);
    procedure SetZoomMode(AValue: TReportZoomMode);
    function GetSelectText: Boolean;
    procedure SetSelectText(AValue: Boolean);
    procedure SearchKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure ViewChanged(ASender: TObject);
    procedure ViewPageChanged(ASender: TObject);
    procedure Told(const AAction: TProc);
  protected
    procedure ApplyLanguage; override;
    procedure CreateWnd; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetFocus; override;
    { Report's pages, made again from its data now; the page and the zoom stay }
    procedure LoadReport;
    { pages made elsewhere (TReport.Prepare, TReportEngine.Run); they are the viewer's from here }
    procedure LoadPages(APages: TReportPages);
    procedure Clear;
    function Find(const AText: string; ABackward: Boolean = False): Boolean;
    { False: nothing was printed }
    function Print: Boolean;
    procedure ExportPdf(const AFileName: string); overload;
    { with a password, or with what a reader allows (Reporting.PdfCrypt) }
    procedure ExportPdf(const AFileName: string; const AProtection: TReportPdfProtection); overload;
    { with a password, as a PDF/A, with files in it }
    procedure ExportPdf(const AFileName: string; const AOptions: TReportPdfOptions); overload;
    procedure ExportExcel(const AFileName: string; ASheets: TReportExcelSheets = xsOne);
    procedure ExportHwpx(const AFileName: string);
    { asks for the file; the formats are the preview's (PDF, Excel, Hangul, PNG) }
    procedure ExportWithDialog;
    { nil: nothing loaded }
    property Pages: TReportPages read FPages;
    property PageCount: Integer read GetPageCount;
    { from 1; 0: nothing loaded }
    property PageNumber: Integer read GetPageNumber write SetPageNumber;
    property View: TReportPageView read FView;
    property ToolBar: TToolBar read FBar;
    property Outline: TTreeView read FOutline;
    property Thumbnails: TReportThumbnails read FThumbnails;
  published
    property Report: TReport read FReport write SetReport;
    property ShowToolBar: Boolean read FShowToolBar write SetShowToolBar default True;
    property SidePane: TReportSidePane read FSidePane write SetSidePane default spNone;
    { at 96 dots an inch }
    property SideWidth: Integer read FSideWidth write SetSideWidth default 180;
    property ZoomMode: TReportZoomMode read GetZoomMode write SetZoomMode default rzPageWidth;
    { 1: the size on paper; setting it makes ZoomMode rzCustom }
    property Zoom: Double read GetZoom write SetZoom stored IsZoomStored;
    property ConfirmPrinter: Boolean read FConfirmPrinter write FConfirmPrinter default True;
    { how dark it prints, in percent (50 to 150); 100: as it is. The printer dialog begins with it }
    property InkLevel: Integer read FInkLevel write FInkLevel default 100;
    { how much narrower the dark parts of a barcode are printed: TReport.BarcodeTrim }
    property BarcodeTrim: Integer read FBarcodeTrim write FBarcodeTrim default REPORT_BARCODE_TRIM;
    { a drag chooses text (Ctrl+C copies it) and does not move the sheet. Without it, a drag with Shift does }
    property SelectText: Boolean read GetSelectText write SetSelectText default False;
    property Align;
    property Anchors;
    property Enabled;
    property Font;
    property ParentFont;
    property TabOrder;
    property Visible;
    property OnPageChange: TNotifyEvent read FOnPageChange write FOnPageChange;
    { an item or a cell with a Target was pressed }
    property OnLinkClick: TReportLinkEvent read FOnLinkClick write SetOnLinkClick;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Lang,
  Vcl.Canvas,
  Vcl.Clipbrd,
  Vcl.Graphics,
  Vcl.Themes,
  Vcl.TaskDialog,
  Vcl.Printers,
  Vcl.PrintPreview,
  Reporting.Hwpx;
{$ENDREGION}

resourcestring
  SViewerPrint = '인쇄';
  SViewerExport = '파일로 내보내기';
  SViewerReload = '새로 고침';
  SViewerFirst = '첫 페이지';
  SViewerBefore = '이전 페이지';
  SViewerNext = '다음 페이지';
  SViewerLast = '마지막 페이지';
  SViewerZoomOut = '축소';
  SViewerZoomIn = '확대';
  SViewerActualSize = '실제 크기';
  SViewerWholePage = '페이지 맞춤';
  SViewerPageWidth = '폭 맞춤';
  SViewerSearch = '찾기';
  SViewerFindBefore = '이전 찾기';
  SViewerFindNext = '다음 찾기';
  SViewerOutline = '목차';
  SViewerThumbnails = '축소판';
  SViewerSelectText = '글 선택';
  SViewerCopy = '복사';

const
  { at 96 dots an inch }
  PageGap = 12;
  SearchWidth = 160;
  SplitterWidth = 5;
  SmallestSide = 80;
  { under a thumbnail }
  NumberHeight = 20;
  SmallestZoom = 0.1;
  { baselines this near are one line, millimetres }
  SameLine = 0.5;
  LargestZoom = 5;

{$REGION 'TReportFound'}
class function TReportFound.None: TReportFound;
begin
  Result := Default(TReportFound);
  Result.Page := -1;
end;

function TReportFound.IsFound: Boolean;
begin
  Result := Page >= 0;
end;
{$ENDREGION}

{$REGION 'TReportPageView'}
constructor TReportPageView.Create(AOwner: TComponent);
begin
  inherited;
  FZoom := 1;
  FZoomMode := rzPageWidth;
  FFound := TReportFound.None;
  FChosenPage := -1;
  TabStop := True;
  ScrollBarVisible := sbvBoth;
end;

destructor TReportPageView.Destroy;
begin
  FPainter.Free;
  inherited;
end;

procedure TReportPageView.ShowPages(APages: TReportPages);
begin
  FreeAndNil(FPainter);
  FFound := TReportFound.None;
  FIsDragging := False;
  FIsChoosing := False;
  FChosenPage := -1;
  FChosen := nil;
  FPages := APages;
  if FPages <> nil then
    FPainter := TReportPainter.Create(FPages);
  FPageNumber := Min(Max(FPageNumber, 1), PageCount);
  Arrange;
  { the page that was open, from its top }
  if FPageNumber > 0 then
    ScrollTop := FTops[FPageNumber - 1] - Sc(PageGap)
  else
    ScrollTop := 0;
  Invalidate;
  if Assigned(FOnPageChange) then
    FOnPageChange(Self);
end;

function TReportPageView.PageCount: Integer;
begin
  Result := if FPages = nil then 0 else FPages.Count;
end;

function TReportPageView.UnitsPerMm: Double;
begin
  Result := FZoom * Sc(96) / 25.4;
end;

procedure TReportPageView.Arrange;
begin
  FTops := nil;
  if PageCount = 0 then
  begin
    SetContentSize(0, 0);
    Exit;
  end;

  { the widest and the highest page fit, whatever the others are; room for the bars, shown or not, so that they
    do not come and go with the size }
  var Widest: Double := 1;
  var Highest: Double := 1;
  for var Page in FPages.Pages do
  begin
    Widest := Max(Widest, Page.Width);
    Highest := Max(Highest, Page.Height);
  end;
  if FZoomMode <> rzCustom then
  begin
    var RoomX: Double := Max(ClientWidth - EffectiveScrollBarWidth - 2 * Sc(PageGap), 1);
    var RoomY: Double := Max(ClientHeight - 2 * Sc(PageGap), 1);
    var Fitting := RoomX / (Widest * Sc(96) / 25.4);
    if FZoomMode = rzWholePage then
      Fitting := Min(Fitting, RoomY / (Highest * Sc(96) / 25.4));
    Fitting := EnsureRange(Fitting, SmallestZoom, LargestZoom);
    if not SameValue(Fitting, FZoom, 0.0001) then
    begin
      FZoom := Fitting;
      if Assigned(FOnZoomChange) then
        FOnZoomChange(Self);
    end;
  end;

  SetLength(FTops, PageCount);
  var Place := Sc(PageGap);
  for var I := 0 to PageCount - 1 do
  begin
    FTops[I] := Place;
    Place := Place + Round(FPages[I].Height * UnitsPerMm) + Sc(PageGap);
  end;
  var ContentRight := Round(Widest * UnitsPerMm) + 2 * Sc(PageGap);
  if FZoomMode <> rzCustom then
    ContentRight := Min(ContentRight, ClientWidth);
  SetContentSize(ContentRight, Place);
end;

{ on the control }
function TReportPageView.PageRect(APage: Integer): TRect;
begin
  var PageWidth := Round(FPages[APage].Width * UnitsPerMm);
  var PageHeight := Round(FPages[APage].Height * UnitsPerMm);
  var RoomX := ClientWidth - EffectiveScrollBarWidth;
  Result.Left := if ContentWidth > ClientWidth then (ContentWidth - PageWidth) div 2 - ScrollLeft
    else Max((RoomX - PageWidth) div 2, 0);
  Result.Top := FTops[APage] - ScrollTop;
  Result.Right := Result.Left + PageWidth;
  Result.Bottom := Result.Top + PageHeight;
end;

procedure TReportPageView.SetZoom(AValue: Double);
begin
  AValue := EnsureRange(AValue, SmallestZoom, LargestZoom);
  var WasFitting := FZoomMode <> rzCustom;
  FZoomMode := rzCustom;
  if SameValue(AValue, FZoom, 0.0001) and not WasFitting then
    Exit;

  { what is in the middle stays there }
  var MiddleX: Double := (ScrollLeft + ClientWidth / 2) / FZoom;
  var MiddleY: Double := (ScrollTop + ClientHeight / 2) / FZoom;
  FZoom := AValue;
  Arrange;
  ScrollLeft := Round(MiddleX * FZoom - ClientWidth / 2);
  ScrollTop := Round(MiddleY * FZoom - ClientHeight / 2);
  Invalidate;
  if Assigned(FOnZoomChange) then
    FOnZoomChange(Self);
end;

procedure TReportPageView.SetZoomMode(AValue: TReportZoomMode);
begin
  if FZoomMode = AValue then
    Exit;
  FZoomMode := AValue;
  var Page := FPageNumber;
  Arrange;
  if Page > 0 then
    SetPageNumber(Page);
  Invalidate;
  if Assigned(FOnZoomChange) then
    FOnZoomChange(Self);
end;

procedure TReportPageView.SetPageNumber(AValue: Integer);
begin
  if PageCount = 0 then
    Exit;
  AValue := EnsureRange(AValue, 1, PageCount);
  ScrollTop := FTops[AValue - 1] - Sc(PageGap);
  { the last pages may be too short to come to the top: the one asked for is the one }
  SetCurrent(AValue);
  Invalidate;
end;

{ the page across the middle of the view }
procedure TReportPageView.Scrolled;
begin
  inherited;
  if Length(FTops) <> PageCount then
    Exit;
  var Current := 0;
  for var I := 0 to PageCount - 1 do
    if FTops[I] <= ScrollTop + ClientHeight div 2 then
      Current := I + 1;
  SetCurrent(Current);
  Invalidate;
end;

procedure TReportPageView.Resize;
begin
  inherited;
  if FPages = nil then
    Exit;
  { a page that fits another width: the same one stays open }
  var Page := FPageNumber;
  var Before := FZoom;
  Arrange;
  if not SameValue(Before, FZoom, 0.0001) then
    SetPageNumber(Page);
end;

procedure TReportPageView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ACanvas.Clear(Theme('canvas.bg'));
  if FPainter <> nil then
    for var I := 0 to PageCount - 1 do
    begin
      var Area := PageRect(I);
      if (Area.Bottom < 0) or (Area.Top > ClientHeight) then
        Continue;

      ACanvas.FillRect(TRectF.Create(Area), TColorArgb.FromRGB(255, 255, 255));
      ACanvas.PushClip(TRectF.Create(Area));
      try
        if FFound.Page = I then
        begin
          { under the text, as a marker pen }
          var Mark := FPages[I].Marks[FFound.Mark];
          ACanvas.TranslateBy(Area.Left, Area.Top);
          ACanvas.ScaleBy(UnitsPerMm, UnitsPerMm);
          if Mark.Angle <> 0 then
            ACanvas.RotateAround(Mark.PivotX, Mark.PivotY, Mark.Angle);
          ACanvas.FillRect(PartRect(Mark, FFound.Start, FFound.Count), TColorArgb.FromRGB(255, 214, 0));
          if Mark.Angle <> 0 then
            ACanvas.PopTransform;
          ACanvas.PopTransform;
          ACanvas.PopTransform;
        end;
        if FChosenPage = I then
        begin
          ACanvas.TranslateBy(Area.Left, Area.Top);
          ACanvas.ScaleBy(UnitsPerMm, UnitsPerMm);
          for var Chosen in FChosen do
          begin
            var Mark := FPages[I].Marks[Chosen];
            if Mark.Angle <> 0 then
              ACanvas.RotateAround(Mark.PivotX, Mark.PivotY, Mark.Angle);
            ACanvas.FillRect(PartRect(Mark, 1, Length(Mark.Text)), TColorArgb.FromRGB(181, 213, 255));
            if Mark.Angle <> 0 then
              ACanvas.PopTransform;
          end;
          ACanvas.PopTransform;
          ACanvas.PopTransform;
        end;
        FPainter.Paint(ACanvas, FPages[I], TPointF.Create(Area.Left, Area.Top), UnitsPerMm);
        if FIsChoosing and (FChosenPage = I) then
        begin
          var Band := RectF(Area.Left + Min(FChooseFrom.X, FChooseTo.X) * UnitsPerMm,
            Area.Top + Min(FChooseFrom.Y, FChooseTo.Y) * UnitsPerMm,
            Area.Left + Max(FChooseFrom.X, FChooseTo.X) * UnitsPerMm,
            Area.Top + Max(FChooseFrom.Y, FChooseTo.Y) * UnitsPerMm);
          ACanvas.DrawRect(Band, TColorArgb.FromRGB(0, 103, 192), 1);
        end;
      finally
        ACanvas.PopClip;
      end;
      ACanvas.DrawRect(TRectF.Create(Area), TColorArgb.FromColor(Theme('border')), 1);
    end;
  PaintScrollBars(ACanvas);
end;

function TReportPageView.PartRect(const AMark: TReportMark; AStart, ACount: Integer): TRectF;
begin
  var PerThousand := AMark.FontSize / 1000 * MillimetresPerPoint * ReportStretch(AMark.Stretch);
  var Place: Double := AMark.Bounds.Left;
  var PartLeft := Place;
  var Position := 1;
  while (Position <= Length(AMark.Text)) and (Position < AStart + ACount) do
  begin
    if Position = AStart then
      PartLeft := Place;
    var Code: Cardinal := Ord(AMark.Text[Position]);
    var Units := 1;
    if (Code >= $D800) and (Code <= $DBFF) and (Position < Length(AMark.Text)) then
    begin
      Units := 2;
      Code := $10000 + ((Code - $D800) shl 10) + (Cardinal(Ord(AMark.Text[Position + 1])) - $DC00);
    end;
    Place := Place + AMark.Face.GlyphWidth(AMark.Face.GlyphOf(Code)) * PerThousand;
    if Code = Ord(' ') then
      Place := Place + AMark.SpaceExtra;
    Inc(Position, Units);
  end;

  { Top is the baseline }
  var Size := AMark.FontSize * MillimetresPerPoint;
  Result := RectF(PartLeft, AMark.Bounds.Top - Size, Place, AMark.Bounds.Top + Size * 0.25);
end;

procedure TReportPageView.ShowPlace(APage: Integer; ATop: Double);
begin
  if (APage < 1) or (APage > PageCount) then
    Exit;
  SetPageNumber(APage);
  ScrollTop := FTops[APage - 1] + Round(ATop * UnitsPerMm) - Sc(PageGap);
  { a place low on a page has the next one in the middle: the page asked for is the one }
  SetCurrent(APage);
end;

procedure TReportPageView.SetCurrent(APage: Integer);
begin
  if FPageNumber = APage then
    Exit;
  FPageNumber := APage;
  if Assigned(FOnPageChange) then
    FOnPageChange(Self);
end;

procedure TReportPageView.ClearFound;
begin
  FFound := TReportFound.None;
  Invalidate;
end;

function TReportPageView.Find(const AText: string; ABackward: Boolean): Boolean;

  { the first place in the line after AAfter, or the last before it; 0: none }
  function PlaceIn(const ALine, AWanted: string; AAfter: Integer): Integer;
  begin
    if not ABackward then
      Exit(Pos(AWanted, ALine, AAfter + 1));
    Result := 0;
    var Place := Pos(AWanted, ALine);
    while (Place > 0) and (Place < AAfter) do
    begin
      Result := Place;
      Place := Pos(AWanted, ALine, Place + 1);
    end;
  end;

begin
  Result := False;
  if (AText = '') or (PageCount = 0) then
  begin
    ClearFound;
    Exit;
  end;

  var Wanted := AText.ToLower;
  var Step := if ABackward then -1 else 1;
  var From := FFound;
  if not From.IsFound then
  begin
    { from the page that is open }
    From.Page := Max(FPageNumber - 1, 0);
    From.Mark := if ABackward then FPages[From.Page].Marks.Count else -1;
  end;

  { the line of the last one, the rest of its page, the other pages, and at the end its page again }
  for var Turn := 0 to PageCount do
  begin
    var Page := (From.Page + Step * Turn + PageCount * 2) mod PageCount;
    var Marks := FPages[Page].Marks;
    var Mark := if Turn = 0 then From.Mark else if ABackward then Marks.Count - 1 else 0;
    if Mark < 0 then
      Mark := if ABackward then Marks.Count else 0;
    while (Mark >= 0) and (Mark < Marks.Count) do
    begin
      if (Marks[Mark].Kind = rmText) and not (roPreview in Marks[Mark].HiddenOn) then
      begin
        var IsLast := (Turn = 0) and FFound.IsFound and (Mark = FFound.Mark);
        var Place := PlaceIn(Marks[Mark].Text.ToLower, Wanted, if IsLast then FFound.Start else if ABackward then MaxInt
          else 0);
        if Place > 0 then
        begin
          FFound.Page := Page;
          FFound.Mark := Mark;
          FFound.Start := Place;
          FFound.Count := Length(AText);

          { seen, with something around it }
          var Part := PartRect(Marks[Mark], Place, FFound.Count);
          var PartTop := FTops[Page] + Round(Part.Top * UnitsPerMm);
          if (PartTop < ScrollTop + Sc(PageGap)) or (PartTop > ScrollTop + ClientHeight - Sc(PageGap * 4)) then
            ScrollTop := PartTop - ClientHeight div 3;
          var PageLeft := PageRect(Page).Left;
          var PartLeft := PageLeft + Round(Part.Left * UnitsPerMm);
          var PartRight := PageLeft + Round(Part.Right * UnitsPerMm);
          if (PartLeft < 0) or (PartRight > ClientWidth) then
            ScrollLeft := ScrollLeft + PartLeft - ClientWidth div 3;
          Invalidate;
          Exit(True);
        end;
      end;
      Inc(Mark, Step);
    end;
    if ABackward and (Marks.Count = 0) then
      Continue;
  end;
  ClearFound;
end;

procedure TReportPageView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  var Handled := True;
  if (Shift = [ssCtrl]) and (Key = Ord('C')) and HasSelection then
    CopySelection
  else if (Shift = [ssCtrl]) and (Key = Ord('A')) and (PageCount > 0) then
    SelectAll
  else if (Key = VK_ESCAPE) and HasSelection then
    ClearSelection
  else
  case Key of
    VK_PRIOR: ScrollTop := ScrollTop - ClientHeight * 9 div 10;
    VK_NEXT, VK_SPACE: ScrollTop := ScrollTop + ClientHeight * 9 div 10;
    VK_HOME: PageNumber := 1;
    VK_END: PageNumber := PageCount;
    VK_UP: ScrollTop := ScrollTop - Sc(40);
    VK_DOWN: ScrollTop := ScrollTop + Sc(40);
    VK_LEFT: ScrollLeft := ScrollLeft - Sc(40);
    VK_RIGHT: ScrollLeft := ScrollLeft + Sc(40);
    VK_ADD, VK_OEM_PLUS:
      if ssCtrl in Shift then
        Zoom := FZoom * 1.25
      else
        Handled := False;
    VK_SUBTRACT, VK_OEM_MINUS:
      if ssCtrl in Shift then
        Zoom := FZoom / 1.25
      else
        Handled := False;
  else
    Handled := False;
  end;
  if Handled then
    Key := 0
  else
    inherited;
end;

procedure TReportPageView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if IsScrollDragging or IsScrollBarHit(AX, AY) then
    Exit;
  if CanFocus and not Focused then
    SetFocus;
  if (AButton = mbLeft) and (FSelectText or (ssShift in AShift)) then
  begin
    var Page := PageUnder(AX, AY);
    ClearSelection;
    if Page < 0 then
      Exit;
    var Area := PageRect(Page);
    FIsChoosing := True;
    FChosenPage := Page;
    FChooseFrom := TPointF.Create((AX - Area.Left) / UnitsPerMm, (AY - Area.Top) / UnitsPerMm);
    FChooseTo := FChooseFrom;
  end
  else if AButton = mbLeft then
  begin
    FIsDragging := True;
    FDragFrom := Point(AX, AY);
    FDragScroll := Point(ScrollLeft, ScrollTop);
  end;
end;

function TReportPageView.PageUnder(AX, AY: Integer): Integer;
begin
  for var I := 0 to PageCount - 1 do
    if PageRect(I).Contains(Point(AX, AY)) then
      Exit(I);
  Result := -1;
end;

procedure TReportPageView.Chosen(APage: Integer; const AMarks: TArray<Integer>);
begin
  var Changed := (Length(AMarks) <> Length(FChosen)) or (AMarks <> nil) and (APage <> FChosenPage);
  for var I := 0 to Min(High(AMarks), High(FChosen)) do
    Changed := Changed or (AMarks[I] <> FChosen[I]);
  FChosen := AMarks;
  if (AMarks <> nil) or not FIsChoosing then
    FChosenPage := if AMarks <> nil then APage else -1;
  Invalidate;
  if Changed and Assigned(FOnSelectionChange) then
    FOnSelectionChange(Self);
end;

{ as they are read: a line under a line, in a line from the left }
procedure TReportPageView.Choose(APage: Integer; const AArea: TRectF);
begin
  var Marks: TArray<Integer> := nil;
  var Page := FPages[APage];
  for var I := 0 to Page.Marks.Count - 1 do
  begin
    var Mark := Page.Marks[I];
    if (Mark.Kind <> rmText) or (Mark.Text = '') or (roPreview in Mark.HiddenOn) then
      Continue;
    var Place := PartRect(Mark, 1, Length(Mark.Text));
    if (Place.Left <= AArea.Right) and (Place.Right >= AArea.Left) and (Place.Top <= AArea.Bottom) and
      (Place.Bottom >= AArea.Top) then
      Marks := Marks + [I];
  end;

  TArray.Sort<Integer>(Marks, TComparer<Integer>.Construct(
    function(const AOne, AOther: Integer): Integer
    begin
      var One := Page.Marks[AOne];
      var Other := Page.Marks[AOther];
      if Abs(One.Bounds.Top - Other.Bounds.Top) > SameLine then
        Result := CompareValue(One.Bounds.Top, Other.Bounds.Top)
      else
        Result := CompareValue(One.Bounds.Left, Other.Bounds.Left);
      if Result = 0 then
        Result := AOne - AOther;
    end));
  Chosen(APage, Marks);
end;

procedure TReportPageView.SelectArea(APage: Integer; const AArea: TRectF);
begin
  if (APage < 0) or (APage >= PageCount) then
    ClearSelection
  else
    Choose(APage, AArea);
end;

procedure TReportPageView.SelectAll;
begin
  if FPageNumber > 0 then
    Choose(FPageNumber - 1, RectF(0, 0, FPages[FPageNumber - 1].Width, FPages[FPageNumber - 1].Height));
end;

procedure TReportPageView.ClearSelection;
begin
  FIsChoosing := False;
  Chosen(-1, nil);
end;

function TReportPageView.HasSelection: Boolean;
begin
  Result := FChosen <> nil;
end;

function TReportPageView.SelectedText: string;
begin
  Result := '';
  if not HasSelection then
    Exit;
  var Page := FPages[FChosenPage];
  for var I := 0 to High(FChosen) do
  begin
    var Mark := Page.Marks[FChosen[I]];
    if I > 0 then
      Result := Result + (if Abs(Mark.Bounds.Top - Page.Marks[FChosen[I - 1]].Bounds.Top) > SameLine then sLineBreak
        else #9);
    Result := Result + Mark.Text;
  end;
end;

procedure TReportPageView.CopySelection;
begin
  if HasSelection then
    Clipboard.AsText := SelectedText;
end;

procedure TReportPageView.SetSelectText(AValue: Boolean);
begin
  if FSelectText = AValue then
    Exit;
  FSelectText := AValue;
  FIsChoosing := False;
  Cursor := if FSelectText then crIBeam else crDefault;
end;

function TReportPageView.LinkUnder(AX, AY: Integer; out ALink: TReportLink): Boolean;
begin
  Result := False;
  for var I := 0 to PageCount - 1 do
  begin
    var Area := PageRect(I);
    if Area.Contains(Point(AX, AY)) then
      Exit(FPages[I].LinkAt((AX - Area.Left) / UnitsPerMm, (AY - Area.Top) / UnitsPerMm, ALink));
  end;
end;

procedure TReportPageView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if FIsChoosing then
  begin
    var Area := PageRect(FChosenPage);
    FChooseTo := TPointF.Create((AX - Area.Left) / UnitsPerMm, (AY - Area.Top) / UnitsPerMm);
    Choose(FChosenPage, RectF(Min(FChooseFrom.X, FChooseTo.X), Min(FChooseFrom.Y, FChooseTo.Y),
      Max(FChooseFrom.X, FChooseTo.X), Max(FChooseFrom.Y, FChooseTo.Y)));
    Exit;
  end;
  if not FIsDragging then
  begin
    var Link: TReportLink;
    Cursor := if Assigned(FOnLinkClick) and not IsScrollBarHit(AX, AY) and LinkUnder(AX, AY, Link) then crHandPoint
      else if FSelectText then crIBeam else crDefault;
  end;
  if not FIsDragging or IsScrollDragging then
    Exit;
  ScrollLeft := FDragScroll.X - (AX - FDragFrom.X);
  ScrollTop := FDragScroll.Y - (AY - FDragFrom.Y);
end;

procedure TReportPageView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if FIsChoosing then
  begin
    FIsChoosing := False;
    if FChosen = nil then
      FChosenPage := -1;
    Invalidate;
    Exit;
  end;
  var WasPressed := FIsDragging and (AButton = mbLeft);
  FIsDragging := False;
  { pressed and let go in one place: more is moving the page }
  var Link: TReportLink;
  if WasPressed and Assigned(FOnLinkClick) and (Abs(AX - FDragFrom.X) < Sc(4)) and (Abs(AY - FDragFrom.Y) < Sc(4)) and
    LinkUnder(AX, AY, Link) then
    FOnLinkClick(Self, Link.Target);
end;

procedure TReportPageView.WMCancelMode(var AMessage: TMessage);
begin
  inherited;
  FIsDragging := False;
  FIsChoosing := False;
end;

function TReportPageView.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  if ssCtrl in AShift then
  begin
    Zoom := if AWheelDelta > 0 then FZoom * 1.1 else FZoom / 1.1;
    Exit(True);
  end;
  Result := inherited;
end;
{$ENDREGION}

{$REGION 'TReportThumbnails'}
constructor TReportThumbnails.Create(AOwner: TComponent);
begin
  inherited;
  TabStop := True;
end;

destructor TReportThumbnails.Destroy;
begin
  FPainter.Free;
  inherited;
end;

procedure TReportThumbnails.ShowPages(APages: TReportPages);
begin
  FreeAndNil(FPainter);
  FPages := APages;
  if FPages <> nil then
    FPainter := TReportPainter.Create(FPages);
  FPageNumber := 0;
  Arrange;
  ScrollTop := 0;
  Invalidate;
end;

function TReportThumbnails.HasPages(APages: TReportPages): Boolean;
begin
  Result := FPages = APages;
end;

{ all at one scale, the widest over the pane }
procedure TReportThumbnails.Arrange;
begin
  FTops := nil;
  if (FPages = nil) or (FPages.Count = 0) then
  begin
    SetContentSize(0, 0);
    Exit;
  end;

  var Widest: Double := 1;
  for var Page in FPages.Pages do
    Widest := Max(Widest, Page.Width);
  FPerMm := Max(ClientWidth - EffectiveScrollBarWidth - 2 * Sc(PageGap), 8) / Widest;

  SetLength(FTops, FPages.Count);
  var Place := Sc(PageGap);
  for var I := 0 to High(FTops) do
  begin
    FTops[I] := Place;
    Place := Place + Round(FPages[I].Height * FPerMm) + Sc(NumberHeight) + Sc(PageGap);
  end;
  SetContentSize(ClientWidth, Place);
end;

function TReportThumbnails.PageRect(APage: Integer): TRect;
begin
  var PageWidth := Round(FPages[APage].Width * FPerMm);
  Result.Left := Max((ClientWidth - EffectiveScrollBarWidth - PageWidth) div 2, 0);
  Result.Top := FTops[APage] - ScrollTop;
  Result.Right := Result.Left + PageWidth;
  Result.Bottom := Result.Top + Round(FPages[APage].Height * FPerMm);
end;

procedure TReportThumbnails.SetPageNumber(AValue: Integer);
begin
  if (AValue = FPageNumber) or (AValue < 1) or (AValue > Length(FTops)) then
    Exit;
  FPageNumber := AValue;
  var Area := PageRect(AValue - 1);
  if Area.Top < Sc(PageGap) then
    ScrollTop := ScrollTop + Area.Top - Sc(PageGap)
  else if Area.Bottom + Sc(NumberHeight) > ClientHeight then
    ScrollTop := ScrollTop + Min(Area.Bottom + Sc(NumberHeight) - ClientHeight, Area.Top - Sc(PageGap));
  Invalidate;
end;

procedure TReportThumbnails.Choose(APage: Integer);
begin
  if Length(FTops) = 0 then
    Exit;
  PageNumber := EnsureRange(APage, 1, Length(FTops));
  if Assigned(FOnChoose) then
    FOnChoose(Self);
end;

procedure TReportThumbnails.Scrolled;
begin
  inherited;
  Invalidate;
end;

procedure TReportThumbnails.Resize;
begin
  inherited;
  Arrange;
  Invalidate;
end;

procedure TReportThumbnails.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ACanvas.Clear(Theme('canvas.bg'));
  ACanvas.SetFont(Font.Name, Font.Size);
  for var I := 0 to High(FTops) do
  begin
    var Area := PageRect(I);
    if (Area.Bottom + Sc(NumberHeight) < 0) or (Area.Top > ClientHeight) then
      Continue;

    var Paper := TRectF.Create(Area);
    ACanvas.FillRect(Paper, TColorArgb.FromRGB(255, 255, 255));
    ACanvas.PushClip(Paper);
    try
      FPainter.Paint(ACanvas, FPages[I], Paper.TopLeft, FPerMm);
    finally
      ACanvas.PopClip;
    end;
    var IsOpen := I + 1 = FPageNumber;
    if IsOpen then
      ACanvas.DrawRect(RectF(Paper.Left - 1, Paper.Top - 1, Paper.Right + 1, Paper.Bottom + 1), TColorArgb.FromColor(Theme('accent')), 2)
    else
      ACanvas.DrawRect(Paper, TColorArgb.FromColor(Theme('border')), 1);
    ACanvas.DrawText(IntToStr(I + 1), (Area.Left + Area.Right) / 2, Area.Bottom + Sc(3),
      TColorArgb.FromColor(Theme(if IsOpen then 'accent' else 'text')), System.Classes.taCenter);
  end;
  PaintScrollBars(ACanvas);
end;

procedure TReportThumbnails.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_UP, VK_LEFT: Choose(FPageNumber - 1);
    VK_DOWN, VK_RIGHT: Choose(FPageNumber + 1);
    VK_HOME: Choose(1);
    VK_END: Choose(Length(FTops));
    VK_PRIOR: ScrollTop := ScrollTop - ClientHeight * 9 div 10;
    VK_NEXT: ScrollTop := ScrollTop + ClientHeight * 9 div 10;
  else
    inherited;
    Exit;
  end;
  Key := 0;
end;

procedure TReportThumbnails.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if IsScrollDragging or IsScrollBarHit(AX, AY) then
    Exit;
  if CanFocus and not Focused then
    SetFocus;
  if AButton = mbLeft then
    for var I := 0 to High(FTops) do
    begin
      var Area := PageRect(I);
      Area.Bottom := Area.Bottom + Sc(NumberHeight);
      if Area.Contains(Point(AX, AY)) then
      begin
        Choose(I + 1);
        Break;
      end;
    end;
end;
{$ENDREGION}

{$REGION 'TReportViewer'}
constructor TReportViewer.Create(AOwner: TComponent);
begin
  inherited;
  FShowToolBar := True;
  FConfirmPrinter := True;
  FInkLevel := 100;
  FBarcodeTrim := REPORT_BARCODE_TRIM;

  FBar := TToolBar.Create(Self);
  FBar.Parent := Self;
  FBar.Align := alTop;
  FBar.ShowHint := True;
  FSearch := TEdit.Create(Self);
  FSearch.Width := SearchWidth;
  FSearch.SearchIcon := True;
  FSearch.OnKeyDown := SearchKeyDown;

  FSideWidth := 180;
  FOutline := TTreeView.Create(Self);
  FOutline.Parent := Self;
  FOutline.Align := alLeft;
  FOutline.Visible := False;
  FOutline.OnNodeSelected := OutlineSelected;
  FThumbnails := TReportThumbnails.Create(Self);
  FThumbnails.Parent := Self;
  FThumbnails.Align := alLeft;
  FThumbnails.Visible := False;
  FThumbnails.OnChoose := ThumbnailChosen;
  FSplitter := TSplitter.Create(Self);
  FSplitter.Parent := Self;
  FSplitter.Visible := False;
  FSplitter.Align := alLeft;
  FSplitter.Width := SplitterWidth;
  FSplitter.OnMoved := SplitterMoved;

  FView := TReportPageView.Create(Self);
  FView.Parent := Self;
  FView.Align := alClient;
  FView.OnPageChange := ViewPageChanged;
  FView.OnZoomChange := ViewChanged;
  FView.OnSelectionChange := ViewChanged;
  BuildBar;
  ApplyLanguage;

  Width := 640;
  Height := 480;
end;

destructor TReportViewer.Destroy;
begin
  FView.OnPageChange := nil;
  FView.OnZoomChange := nil;
  FView.OnSelectionChange := nil;
  FView.ShowPages(nil);
  FThumbnails.ShowPages(nil);
  FPages.Free;
  inherited;
end;

procedure TReportViewer.CreateWnd;
begin
  inherited;
  Arrange;
end;

procedure TReportViewer.Resize;
begin
  inherited;
  Arrange;
end;

procedure TReportViewer.Arrange;
begin
  if FView = nil then
    Exit;
  DisableAlign;
  try
    FBar.Visible := FShowToolBar;
    FOutline.Visible := FSidePane = spOutline;
    FThumbnails.Visible := FSidePane = spThumbnails;
    FSplitter.Visible := FSidePane <> spNone;
    if FSidePane <> spNone then
    begin
      { the pages keep a half at least }
      var Side := SideControl;
      Side.Left := 0;
      Side.Width := Min(Sc(FSideWidth), ClientWidth div 2);
      FSplitter.LinkedControl := Side;
      FSplitter.MinSize := Sc(SmallestSide);
      FSplitter.MaxSize := Max(ClientWidth div 2, FSplitter.MinSize);
      { to the right of it }
      FSplitter.Left := Side.Width;
    end;
  finally
    EnableAlign;
  end;
end;

function TReportViewer.SideControl: TControl;
begin
  Result := FThumbnails;
  if FSidePane = spOutline then
    Result := FOutline;
end;

procedure TReportViewer.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ACanvas.Clear(Theme('canvas.bg'));
end;

procedure TReportViewer.SetFocus;
begin
  if FView.CanFocus then
    FView.SetFocus
  else
    inherited;
end;

{ what a press on the bar raises is said here, not left to the application's last resort }
procedure TReportViewer.Told(const AAction: TProc);
begin
  try
    AAction();
  except
    on EAbort do
      ;
    on Error: Exception do
      ShowErrorMessage(Error.Message, '', Self);
  end;
end;

{ without a handler the pages show no hand }
procedure TReportViewer.SetOnLinkClick(AValue: TReportLinkEvent);
begin
  FOnLinkClick := AValue;
  if Assigned(FOnLinkClick) then
    FView.OnLinkClick := ViewLinkClick
  else
    FView.OnLinkClick := nil;
end;

procedure TReportViewer.ViewLinkClick(ASender: TObject; const ATarget: string);
begin
  if Assigned(FOnLinkClick) then
    FOnLinkClick(Self, ATarget);
end;

procedure TReportViewer.SetSidePane(AValue: TReportSidePane);
begin
  if FSidePane = AValue then
    Exit;
  FSidePane := AValue;
  Arrange;
  MarkOutline;
  FThumbnails.PageNumber := PageNumber;
  FillBar;
end;

procedure TReportViewer.SetSideWidth(AValue: Integer);
begin
  AValue := Max(AValue, SmallestSide);
  if FSideWidth = AValue then
    Exit;
  FSideWidth := AValue;
  Arrange;
end;

procedure TReportViewer.ToggleSide(APane: TReportSidePane);
begin
  SidePane := if FSidePane = APane then spNone else APane;
end;

procedure TReportViewer.SplitterMoved(ASender: TObject);
begin
  if FSidePane = spNone then
    Exit;
  FSideWidth := Max(MulDiv(SideControl.Width, 100, Sc(100)), SmallestSide);
  Arrange;
end;

procedure TReportViewer.FillOutline;
begin
  FOutline.Clear;
  FOutlineNodes := nil;
  if FPages = nil then
    Exit;
  { the last one of each level }
  var Open := TList<TTreeNode>.Create;
  try
    for var Entry in FPages.Outline do
    begin
      var Node := if Entry.Level = 0 then FOutline.AddNode(Entry.Caption) else Open[Entry.Level - 1].AddChild(Entry.Caption);
      Node.Tag := Length(FOutlineNodes);
      FOutlineNodes := FOutlineNodes + [Node];
      Open.Count := Entry.Level;
      Open.Add(Node);
    end;
  finally
    Open.Free;
  end;
  FOutline.BuildFlatList;
  MarkOutline;
end;

{ the line the open page is in }
procedure TReportViewer.MarkOutline;
begin
  if FIsGoing or (FSidePane <> spOutline) or (FOutlineNodes = nil) then
    Exit;
  var Current := 0;
  for var I := 0 to High(FOutlineNodes) do
    if FPages.Outline[I].Page < PageNumber then
      Current := I;
  { a line that begins the page before one further down on it }
  while (Current > 0) and (FPages.Outline[Current - 1].Page = PageNumber - 1) do
    Dec(Current);
  { a closed one: the line it is in }
  var Node := FOutlineNodes[Current];
  while (Node.Parent <> nil) and not Node.Parent.Expanded do
    Node := Node.Parent;
  FOutline.SelectNode(Node);
end;

procedure TReportViewer.OutlineSelected(ANode: TTreeNode);
begin
  if (ANode = nil) or (FPages = nil) or (ANode.Tag >= FPages.Outline.Count) then
    Exit;
  var Entry := FPages.Outline[ANode.Tag];
  FIsGoing := True;
  try
    FView.ShowPlace(Entry.Page + 1, Entry.Top);
  finally
    FIsGoing := False;
  end;
end;

procedure TReportViewer.ThumbnailChosen(ASender: TObject);
begin
  PageNumber := FThumbnails.PageNumber;
end;

procedure TReportViewer.BuildBar;
begin
  FBar.AddButton('list-bullet-outline', procedure begin ToggleSide(spOutline); end).ButtonStyle := bbsCheck;
  FBar.AddButton('sidebar', procedure begin ToggleSide(spThumbnails); end).ButtonStyle := bbsCheck;
  FBar.AddSeparator;
  FBar.AddButton('printer', procedure begin Told(procedure begin Print; end); end);
  FBar.AddButton('export', procedure begin Told(ExportWithDialog); end);
  FBar.AddButton('refresh', procedure begin Told(LoadReport); end);
  FBar.AddSeparator;
  FBar.AddButton('first', procedure begin PageNumber := 1; end);
  FBar.AddButton('prev', procedure begin PageNumber := PageNumber - 1; end);
  FPageText := FBar.AddText('');
  FBar.AddButton('next', procedure begin PageNumber := PageNumber + 1; end);
  FBar.AddButton('last', procedure begin PageNumber := PageCount; end);
  FBar.AddSeparator;
  FBar.AddButton('zoom-out', procedure begin Zoom := Zoom / 1.25; end);
  FZoomText := FBar.AddText('');
  FBar.AddButton('zoom-in', procedure begin Zoom := Zoom * 1.25; end);
  FBar.AddButton('zoom-actual', procedure begin Zoom := 1; end);
  FBar.AddButton('expand', procedure begin ZoomMode := rzWholePage; end);
  FBar.AddButton('same-width', procedure begin ZoomMode := rzPageWidth; end);
  FBar.AddSeparator;
  FBar.AddControlHost(FSearch, SearchWidth);
  FBar.AddButton('arrow-up', FindBefore);
  FBar.AddButton('arrow-down', FindNext);
  FBar.AddSeparator;
  FBar.AddButton('field-text', procedure begin SelectText := not SelectText; end).ButtonStyle := bbsCheck;
  FBar.AddButton('copy', procedure begin FView.CopySelection; end);
end;

{ the hints by the buttons' icons, in the language of now }
procedure TReportViewer.ApplyLanguage;
begin
  inherited;
  if (FBar = nil) or (FPageText = nil) then
    Exit;
  for var I := 0 to FBar.Items.Count - 1 do
  begin
    var Item := FBar.Items[I];
    if Item.IconName = 'printer' then Item.Hint := SRes(@SViewerPrint)
    else if Item.IconName = 'list-bullet-outline' then Item.Hint := SRes(@SViewerOutline)
    else if Item.IconName = 'sidebar' then Item.Hint := SRes(@SViewerThumbnails)
    else if Item.IconName = 'export' then Item.Hint := SRes(@SViewerExport)
    else if Item.IconName = 'refresh' then Item.Hint := SRes(@SViewerReload)
    else if Item.IconName = 'first' then Item.Hint := SRes(@SViewerFirst)
    else if Item.IconName = 'prev' then Item.Hint := SRes(@SViewerBefore)
    else if Item.IconName = 'next' then Item.Hint := SRes(@SViewerNext)
    else if Item.IconName = 'last' then Item.Hint := SRes(@SViewerLast)
    else if Item.IconName = 'zoom-out' then Item.Hint := SRes(@SViewerZoomOut)
    else if Item.IconName = 'zoom-in' then Item.Hint := SRes(@SViewerZoomIn)
    else if Item.IconName = 'zoom-actual' then Item.Hint := SRes(@SViewerActualSize)
    else if Item.IconName = 'expand' then Item.Hint := SRes(@SViewerWholePage)
    else if Item.IconName = 'same-width' then Item.Hint := SRes(@SViewerPageWidth)
    else if Item.IconName = 'arrow-up' then Item.Hint := SRes(@SViewerFindBefore)
    else if Item.IconName = 'arrow-down' then Item.Hint := SRes(@SViewerFindNext)
    else if Item.IconName = 'field-text' then Item.Hint := SRes(@SViewerSelectText)
    else if Item.IconName = 'copy' then Item.Hint := SRes(@SViewerCopy);
  end;
  FSearch.TextHint := SRes(@SViewerSearch);
  FillBar;
end;

{ where the reader is, and what can be pressed }
procedure TReportViewer.FillBar;
begin
  if FPageText = nil then
    Exit;
  FPageText.Caption := Format('%d / %d', [PageNumber, PageCount]);
  FZoomText.Caption := Format('%.0f%%', [Zoom * 100]);
  for var I := 0 to FBar.Items.Count - 1 do
  begin
    var Item := FBar.Items[I];
    if (Item.IconName = 'first') or (Item.IconName = 'prev') then
      Item.Enabled := PageNumber > 1
    else if (Item.IconName = 'next') or (Item.IconName = 'last') then
      Item.Enabled := PageNumber < PageCount
    else if Item.IconName = 'refresh' then
      Item.Enabled := FReport <> nil
    else if Item.IconName = 'list-bullet-outline' then
    begin
      Item.Checked := FSidePane = spOutline;
      Item.Enabled := Item.Checked or (FPages <> nil) and (FPages.Outline.Count > 0);
    end
    else if Item.IconName = 'sidebar' then
    begin
      Item.Checked := FSidePane = spThumbnails;
      Item.Enabled := Item.Checked or (PageCount > 0);
    end
    else if Item.IconName = 'field-text' then
    begin
      Item.Checked := SelectText;
      Item.Enabled := PageCount > 0;
    end
    else if Item.IconName = 'copy' then
      Item.Enabled := FView.HasSelection
    else if Item.IconName <> '' then
      Item.Enabled := PageCount > 0;
  end;
end;

procedure TReportViewer.ViewChanged(ASender: TObject);
begin
  FillBar;
end;

procedure TReportViewer.ViewPageChanged(ASender: TObject);
begin
  FillBar;
  { not while the pages are changed for others }
  if FThumbnails.HasPages(FPages) then
  begin
    FThumbnails.PageNumber := PageNumber;
    MarkOutline;
  end;
  if Assigned(FOnPageChange) then
    FOnPageChange(Self);
end;

function TReportViewer.GetSelectText: Boolean;
begin
  Result := FView.SelectText;
end;

procedure TReportViewer.SetSelectText(AValue: Boolean);
begin
  FView.SelectText := AValue;
  FillBar;
end;

procedure TReportViewer.FindNext;
begin
  Find(FSearch.Text);
end;

procedure TReportViewer.FindBefore;
begin
  Find(FSearch.Text, True);
end;

procedure TReportViewer.SearchKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if AKey = VK_RETURN then
  begin
    Find(FSearch.Text, ssShift in AShift);
    AKey := 0;
  end
  else if (AKey = VK_ESCAPE) and FView.Found.IsFound then
  begin
    FView.ClearFound;
    AKey := 0;
  end;
end;

function TReportViewer.Find(const AText: string; ABackward: Boolean): Boolean;
begin
  Result := FView.Find(AText, ABackward);
end;

procedure TReportViewer.SetReport(AValue: TReport);
begin
  if FReport = AValue then
    Exit;
  if FReport <> nil then
    FReport.RemoveFreeNotification(Self);
  FReport := AValue;
  if FReport <> nil then
    FReport.FreeNotification(Self);
  FillBar;
end;

procedure TReportViewer.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (AComponent = FReport) then
  begin
    { the pages made from it stay to be read }
    FReport := nil;
    if not (csDestroying in ComponentState) then
      FillBar;
  end;
end;

procedure TReportViewer.LoadReport;
begin
  { the reader closed the report's dialog: what is shown stays }
  if (FReport <> nil) and FReport.AskParameters then
    LoadPages(FReport.Prepare);
end;

procedure TReportViewer.LoadPages(APages: TReportPages);
begin
  if APages = FPages then
    Exit;
  var Before := FPages;
  FPages := APages;
  FView.ShowPages(FPages);
  FThumbnails.ShowPages(FPages);
  FThumbnails.PageNumber := PageNumber;
  FillOutline;
  Before.Free;
  FillBar;
end;

procedure TReportViewer.Clear;
begin
  LoadPages(nil);
end;

function TReportViewer.Print: Boolean;
begin
  if PageCount = 0 then
    Exit(False);
  var Options := ReportPrintOptions(FPages);
  Options.ConfirmPrinter := FConfirmPrinter;
  Options.InkLevel := FInkLevel;
  Options.CurrentPage := PageNumber;
  Result := TPrintJob.Print(ReportPrintable(FPages, FBarcodeTrim), Options) > 0;
end;

procedure TReportViewer.ExportPdf(const AFileName: string);
begin
  if PageCount > 0 then
    TReportPdf.SaveToFile(FPages, AFileName);
end;

procedure TReportViewer.ExportPdf(const AFileName: string; const AProtection: TReportPdfProtection);
begin
  if PageCount > 0 then
    TReportPdf.SaveToFile(FPages, AFileName, AProtection);
end;

procedure TReportViewer.ExportPdf(const AFileName: string; const AOptions: TReportPdfOptions);
begin
  if PageCount > 0 then
    TReportPdf.SaveToFile(FPages, AFileName, AOptions);
end;

procedure TReportViewer.ExportHwpx(const AFileName: string);
begin
  if PageCount > 0 then
    TReportHwpx.SaveToFile(FPages, AFileName);
end;

procedure TReportViewer.ExportExcel(const AFileName: string; ASheets: TReportExcelSheets);
begin
  if PageCount > 0 then
    TReportExcel.SaveToFile(FPages, AFileName, ASheets);
end;

procedure TReportViewer.ExportWithDialog;
begin
  if PageCount > 0 then
    ExportPrintable(ReportPrintable(FPages), ReportPrintOptions(FPages), Self);
end;

function TReportViewer.GetPageCount: Integer;
begin
  Result := if FPages = nil then 0 else FPages.Count;
end;

function TReportViewer.GetPageNumber: Integer;
begin
  Result := FView.PageNumber;
end;

procedure TReportViewer.SetPageNumber(AValue: Integer);
begin
  FView.PageNumber := AValue;
end;

function TReportViewer.GetZoom: Double;
begin
  Result := FView.Zoom;
end;

procedure TReportViewer.SetZoom(AValue: Double);
begin
  FView.Zoom := AValue;
end;

function TReportViewer.GetZoomMode: TReportZoomMode;
begin
  Result := FView.ZoomMode;
end;

procedure TReportViewer.SetZoomMode(AValue: TReportZoomMode);
begin
  FView.ZoomMode := AValue;
end;

function TReportViewer.IsZoomStored: Boolean;
begin
  Result := ZoomMode = rzCustom;
end;

procedure TReportViewer.SetShowToolBar(AValue: Boolean);
begin
  if FShowToolBar = AValue then
    Exit;
  FShowToolBar := AValue;
  Arrange;
end;
{$ENDREGION}

var
  ReportViewerResStrings: array[0..18] of TResStringItem;

initialization
  ReportViewerResStrings[0].Res := @SViewerPrint; ReportViewerResStrings[0].Name := 'SViewerPrint';
  ReportViewerResStrings[1].Res := @SViewerExport; ReportViewerResStrings[1].Name := 'SViewerExport';
  ReportViewerResStrings[2].Res := @SViewerReload; ReportViewerResStrings[2].Name := 'SViewerReload';
  ReportViewerResStrings[3].Res := @SViewerFirst; ReportViewerResStrings[3].Name := 'SViewerFirst';
  ReportViewerResStrings[4].Res := @SViewerBefore; ReportViewerResStrings[4].Name := 'SViewerBefore';
  ReportViewerResStrings[5].Res := @SViewerNext; ReportViewerResStrings[5].Name := 'SViewerNext';
  ReportViewerResStrings[6].Res := @SViewerLast; ReportViewerResStrings[6].Name := 'SViewerLast';
  ReportViewerResStrings[7].Res := @SViewerZoomOut; ReportViewerResStrings[7].Name := 'SViewerZoomOut';
  ReportViewerResStrings[8].Res := @SViewerZoomIn; ReportViewerResStrings[8].Name := 'SViewerZoomIn';
  ReportViewerResStrings[9].Res := @SViewerActualSize; ReportViewerResStrings[9].Name := 'SViewerActualSize';
  ReportViewerResStrings[10].Res := @SViewerWholePage; ReportViewerResStrings[10].Name := 'SViewerWholePage';
  ReportViewerResStrings[11].Res := @SViewerPageWidth; ReportViewerResStrings[11].Name := 'SViewerPageWidth';
  ReportViewerResStrings[12].Res := @SViewerSearch; ReportViewerResStrings[12].Name := 'SViewerSearch';
  ReportViewerResStrings[13].Res := @SViewerFindBefore; ReportViewerResStrings[13].Name := 'SViewerFindBefore';
  ReportViewerResStrings[14].Res := @SViewerFindNext; ReportViewerResStrings[14].Name := 'SViewerFindNext';
  ReportViewerResStrings[15].Res := @SViewerOutline; ReportViewerResStrings[15].Name := 'SViewerOutline';
  ReportViewerResStrings[16].Res := @SViewerThumbnails; ReportViewerResStrings[16].Name := 'SViewerThumbnails';
  ReportViewerResStrings[17].Res := @SViewerSelectText; ReportViewerResStrings[17].Name := 'SViewerSelectText';
  ReportViewerResStrings[18].Res := @SViewerCopy; ReportViewerResStrings[18].Name := 'SViewerCopy';
  RegisterLangStrings('Vcl.ReportViewer', ReportViewerResStrings);

finalization
  UnregisterLangStrings(ReportViewerResStrings);

end.
