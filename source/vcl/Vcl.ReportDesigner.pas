unit Vcl.ReportDesigner;

{ The report designer: the template's bands on a sheet with their items as they will print, the data to place, the
  properties. In the IDE from a TReport's menu, and in an application (EditReportTemplate, DesignReport) for its users.
  What it edits is the document (Reporting.Model); each step is kept as the template's text, which is the undo. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Direct2D,
  Vcl.ScrollControl,
  Vcl.Bar,
  Vcl.TreeView,
  Vcl.Inspector,
  Vcl.Memo,
  Reporting.Data,
  Reporting.Model,
  Reporting.Fonts,
  Reporting.Pages,
  Vcl.Report;
{$ENDREGION}

type
  { the rows to design and preview with; the caller frees them }
  TReportDataLoader = reference to function(ADocument: TReportDocument): TReportData;
  TReportDesignerMessage = procedure(ASender: TObject; const AText: string; AIsProblem: Boolean) of object;

  TReportDragMode = (dmNone, dmMove, dmResize, dmBandHeight, dmRubber, dmInsert, dmColumnEdge,
    dmRowEdge);
  { which sides follow the mouse }
  TReportHandle = record
    Horizontal, Vertical: Integer;
  end;

  TReportSurface = class(TScrollControl)
  private type
    TBandRow = record
      Band: TReportBand;
      Look: Integer;
      { of the caption strip and of the band under it, in the control's units from the sheet's top }
      StripTop, Top: Integer;
      Depth: Integer;
    end;
  private
    FDocument: TReportDocument;
    FFonts: TReportFonts;
    FLook: TReportPages;
    FPainter: TReportPainter;
    FRows: TArray<TBandRow>;
    FSelected: TList<TReportElement>;
    FZoom: Double;
    FGrid: Double;
    FInsertClass: TReportItemClass;
    FMode: TReportDragMode;
    FHandle: TReportHandle;
    FDownAt, FLastAt: TPoint;
    FStartBounds: TArray<TReportRect>;
    FDragBand: TReportBand;
    FMoved: Boolean;
    { a table's border under the mouse, and the table as it was when the drag began }
    FEdge: Integer;
    FStartTable: TReportTableItem;
    FOnSelect: TNotifyEvent;
    FOnModified: TNotifyEvent;
    FOnEditItem: TNotifyEvent;
    FOnInserted: TNotifyEvent;
    procedure SetZoom(AValue: Double);
    procedure SetInsertClass(AValue: TReportItemClass);
    procedure Rebuild;
    procedure PlaceBands;
    function UnitsPerMm: Double;
    function Units(AMillimetres: Double): Integer;
    function SheetLeft: Integer;
    function BandLeft(ABand: TReportBand): Integer;
    function RowOf(ABand: TReportBand): Integer;
    function RowAt(AY: Integer): Integer;
    function BandOf(AItem: TReportItem): TReportBand;
    function ItemRect(AItem: TReportItem): TRect;
    function ItemAt(AX, AY: Integer): TReportItem;
    function HandleAt(AX, AY: Integer; out AHandle: TReportHandle): Boolean;
    function BandEdgeAt(AX, AY: Integer): TReportBand;
    { the selected table's border between two columns or under a row }
    function TableEdgeAt(AX, AY: Integer; out AMode: TReportDragMode; out AEdge: Integer): Boolean;
    function CellUnder(ATable: TReportTableItem; AX, AY: Integer): TReportTableCell;
    procedure MoveCell(AColumns, ARows: Integer);
    function Snap(AValue: Double): Double;
    procedure DragTo(AX, AY: Integer);
    procedure FinishMove;
    procedure FinishRubber(AX, AY: Integer; AAdd: Boolean);
    procedure FinishInsert(AX, AY: Integer);
    procedure CancelDrag;
    procedure WMCancelMode(var AMessage: TMessage); message WM_CANCELMODE;
    procedure CMDialogKey(var AMessage: TCMDialogKey); message CM_DIALOGKEY;
  protected
    function WantKeyDlgCode: Word; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DblClick; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { after the document changed outside the surface }
    procedure DocumentChanged;
    procedure Select(AElement: TReportElement; AAdd: Boolean = False);
    procedure ClearSelection;
    function SelectedItems: TArray<TReportItem>;
    { the cells selected, all of one table }
    function SelectedCells: TArray<TReportTableCell>;
    { the table selected, or the one whose cell or row is }
    function SelectedTable: TReportTableItem;
    function CellRect(ATable: TReportTableItem; ACell: TReportTableCell): TRect;
    { where a band's point is on the control, in millimetres from the band's corner }
    function PointOf(ABand: TReportBand; ALeft, ATop: Double): TPoint;
    { the band the next item goes on }
    function CurrentBand: TReportBand;
    procedure MoveSelected(ADeltaX, ADeltaY: Double);
    procedure ResizeSelected(ADeltaX, ADeltaY: Double);
    property Document: TReportDocument read FDocument write FDocument;
    property Selected: TList<TReportElement> read FSelected;
    property InsertClass: TReportItemClass read FInsertClass write SetInsertClass;
    { 1: the size on paper }
    property Zoom: Double read FZoom write SetZoom;
    { millimetres; Alt while dragging leaves it }
    property Grid: Double read FGrid write FGrid;
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
    property OnModified: TNotifyEvent read FOnModified write FOnModified;
    property OnEditItem: TNotifyEvent read FOnEditItem write FOnEditItem;
    property OnInserted: TNotifyEvent read FOnInserted write FOnInserted;
  end;

  TReportDesignerForm = class(TForm)
  private
    FDocument: TReportDocument;
    FData: TReportData;
    FLoader: TReportDataLoader;
    FSurface: TReportSurface;
    FInspector: TObjectInspector;
    FStructure: TTreeView;
    FFields: TTreeView;
    FMenu: TPopupMenu;
    FTableMenu: TMenuItem;
    FCurrent: string;
    FOpened: string;
    FUndo: TList<string>;
    FRedo: TList<string>;
    FFilling: Boolean;
    FFileName: string;
    FHosted: Boolean;
    FOnChange: TNotifyEvent;
    FOnMessage: TReportDesignerMessage;
    procedure Changing;
    procedure SetPartsVisible(AValue: Boolean);
    function GetPartsVisible: Boolean;
    procedure BuildControls;
    procedure BuildToolBar;
    procedure BuildMenu;
    procedure AddInsertButton(ABar: TToolBar; const AIcon, AHint: string; AClass: TReportItemClass);
    procedure AddBandChoice(AMenu: TBarDropdownItem; const AText: string; AKind: TReportBandKind);
    procedure LoadData;
    procedure FillFields;
    procedure FillStructure;
    procedure SurfaceSelect(ASender: TObject);
    procedure SurfaceModified(ASender: TObject);
    procedure SurfaceEditItem(ASender: TObject);
    procedure SurfaceInserted(ASender: TObject);
    procedure SurfaceMenu(ASender: TObject; AMousePos: TPoint; var AHandled: Boolean);
    procedure StructureSelected(ANode: TTreeNode);
    procedure FieldChosen(ANode: TTreeNode);
    procedure InspectorChanged(ASender: TObject);
    procedure AddTableChoice(AMenu: TMenuItem; const AText, AIcon: string; const ACommand: TProc);
    procedure MenuPopup(ASender: TObject);
    { the text dialog; False: closed without OK }
    function AskText(var AText: string): Boolean;
    procedure TableChanged(ASelect: TReportElement);
    procedure FormKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    { the document's text taken as a step, when it differs from the last }
    procedure Commit;
    procedure Restore(const AText: string);
    procedure ShowProblem(const AText: string);
  public
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;
    destructor Destroy; override;
    procedure Open(const ATemplate: string; const ALoader: TReportDataLoader);
    procedure Undo;
    procedure Redo;
    procedure CopySelected;
    procedure CutSelected;
    procedure Paste;
    { what copying puts on the clipboard, and what pasting takes from it }
    function SelectedText: string;
    procedure PasteText(const AText: string);
    procedure DeleteSelected;
    procedure SelectAll;
    { ASide: -1 left/top, 0 middle, 1 right/bottom of the first selected }
    procedure AlignSelected(AHorizontal: Boolean; ASide: Integer);
    procedure SameSize(AWidth: Boolean);
    procedure AddBand(AKind: TReportBandKind);
    { a text of the field on the current band }
    procedure AddField(const AField: string);
    { a table of the data table's fields, below what the current band has }
    procedure AddFieldTable(const ATable: string; const AFields: TArray<string>);

    { the selected cells' }
    procedure MergeSelected;
    procedure SplitSelected;
    procedure InsertTableRow(ABelow: Boolean);
    procedure InsertTableColumn(ARight: Boolean);
    procedure DeleteTableRow;
    procedure DeleteTableColumn;
    procedure SetRowKind(AKind: TReportRowKind);
    procedure ToggleMergeSame;
    procedure SelectTableRow;
    procedure EditSelected;
    procedure CheckTemplate;
    procedure PreviewTemplate;
    procedure OpenFile;
    procedure SaveFile;
    { In a window of the application's own (a program that is a designer): the sheet, the fields, the structure and
      the properties go into the four places given, and this form is never shown. The application has the menus and
      the bars, and calls the designer's methods; a key of the sheet it passes to HandleKey }
    procedure Embed(ASheet, AFields, AStructure, AProperties: TWinControl);
    { of an embedded designer: one of several documents shows its parts }
    property PartsVisible: Boolean read GetPartsVisible write SetPartsVisible;
    procedure HandleKey(var AKey: Word; AShift: TShiftState);
    function CanUndo: Boolean;
    function CanRedo: Boolean;
    { the template or what is saved of it changed, or another file }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { what the designer has to say (a check's findings, a preview's warnings, an error); without it, a message box }
    property OnMessage: TReportDesignerMessage read FOnMessage write FOnMessage;
    { the file that is open; empty: a new template }
    property FileName: string read FFileName;
    procedure LoadFile(const AFileName: string);
    { False: not saved (the dialog closed) }
    function Save: Boolean;
    function SaveAs: Boolean;
    { True: nothing changed, saved, or the reader lets the changes go }
    function CanLeave: Boolean;
    { a JSON file becomes the template's sampleData: the fields to design with }
    procedure LoadSampleData;
    function TemplateText: string;
    { since Open }
    function Changed: Boolean;
    property Document: TReportDocument read FDocument;
    property Surface: TReportSurface read FSurface;
    property Inspector: TObjectInspector read FInspector;
  end;

{ True: ATemplate is the edited one. An empty template starts with a header, a data band and a footer }
{ AFolder: where the template's forms and images are }
function EditReportTemplate(var ATemplate: string; const ALoader: TReportDataLoader = nil;
  const AFolder: string = ''): Boolean;
{ the report's own template, with its data }
function DesignReport(AReport: TReport): Boolean;

{ the band kind's name in the language of the program }
function BandCaption(AKind: TReportBandKind): string;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Math,
  System.Variants,
  System.IOUtils,
  System.Json,
  Vcl.Canvas,
  Vcl.Themes,
  Vcl.Panel,
  Vcl.Labels,
  Vcl.Splitter,
  Vcl.Dialogs,
  Vcl.DialogFooter,
  Vcl.MessageDialog,
  Vcl.Clipbrd,
  Reporting.Expressions,
  Reporting.Engine;
{$ENDREGION}

resourcestring
  SDesignerCaption = '리포트 디자이너';
  SDesignerOpen = '열기';
  SDesignerSave = '다른 이름으로 저장';
  SDesignerFilter = '리포트 템플릿 (*.lumireport)|*.lumireport|모든 파일 (*.*)|*.*';
  SDesignerUndo = '실행 취소';
  SDesignerRedo = '다시 실행';
  SDesignerCut = '잘라내기';
  SDesignerCopy = '복사';
  SDesignerPaste = '붙여넣기';
  SDesignerDelete = '삭제';
  SDesignerSelectAll = '모두 선택';
  SDesignerPointer = '선택';
  SDesignerText = '텍스트';
  SDesignerLine = '선';
  SDesignerShape = '도형';
  SDesignerImage = '그림';
  SDesignerBarcode = '바코드';
  SDesignerCheck = '체크';
  SDesignerCrossTab = '교차표';
  SDesignerChart = '차트';
  SDesignerForm = '공통 서식';
  SDesignerSampleData = '예시 데이터 불러오기';
  SDesignerJsonFilter = 'JSON (*.json)|*.json|모든 파일 (*.*)|*.*';
  SDesignerSaveChanges = '바꾼 내용을 저장할까요?';
  SDesignerTable = '표';
  SDesignerMerge = '셀 병합';
  SDesignerSplit = '셀 나누기';
  SDesignerRowAbove = '위에 행 삽입';
  SDesignerRowBelow = '아래에 행 삽입';
  SDesignerRowDelete = '행 삭제';
  SDesignerColumnLeft = '왼쪽에 열 삽입';
  SDesignerColumnRight = '오른쪽에 열 삽입';
  SDesignerColumnDelete = '열 삭제';
  SDesignerRowHeader = '머리글 행';
  SDesignerRowData = '데이터 행';
  SDesignerRowFooter = '바닥글 행';
  SDesignerMergeSame = '같은 값 병합';
  SDesignerRowSelect = '행 선택';
  SDesignerFields = '필드 선택';
  SDesignerBand = '밴드';
  SDesignerAlignLeft = '왼쪽 맞춤';
  SDesignerAlignCenter = '가운데 맞춤';
  SDesignerAlignRight = '오른쪽 맞춤';
  SDesignerAlignTop = '위쪽 맞춤';
  SDesignerAlignBottom = '아래쪽 맞춤';
  SDesignerSameWidth = '같은 너비';
  SDesignerSameHeight = '같은 높이';
  SDesignerZoomIn = '확대';
  SDesignerZoomOut = '축소';
  SDesignerPreview = '미리보기';
  SDesignerValidate = '템플릿 검사';
  SDesignerValid = '문제가 없습니다';
  SDesignerEdit = '편집...';
  SDesignerData = '데이터';
  SDesignerStructure = '구조';
  SDesignerProperties = '속성';
  SDesignerReport = '리포트';
  SDesignerValues = '값';
  SDesignerParameters = '매개변수';
  SDesignerSystem = '시스템';
  SDesignerDiscard = '바꾼 내용을 버릴까요?';
  SDesignerTextCaption = '텍스트 편집';
  SBandTitle = '제목';
  SBandPageHeader = '페이지 머리글';
  SBandPageFooter = '페이지 바닥글';
  SBandData = '데이터';
  SBandDataHeader = '데이터 머리글';
  SBandDataFooter = '데이터 바닥글';
  SBandGroupHeader = '그룹 머리글';
  SBandGroupFooter = '그룹 바닥글';
  SBandSummary = '요약';
  SBandBackground = '배경';

const
  { at 96 dots an inch }
  SheetMargin = 12;
  StripHeight = 18;
  HandleSize = 7;

function BandCaption(AKind: TReportBandKind): string;
begin
  case AKind of
    rbTitle: Result := SRes(@SBandTitle);
    rbPageHeader: Result := SRes(@SBandPageHeader);
    rbPageFooter: Result := SRes(@SBandPageFooter);
    rbData: Result := SRes(@SBandData);
    rbDataHeader: Result := SRes(@SBandDataHeader);
    rbDataFooter: Result := SRes(@SBandDataFooter);
    rbGroupHeader: Result := SRes(@SBandGroupHeader);
    rbGroupFooter: Result := SRes(@SBandGroupFooter);
    rbSummary: Result := SRes(@SBandSummary);
  else
    Result := SRes(@SBandBackground);
  end;
end;

{ data: orders; group: dept }
function BandText(ABand: TReportBand): string;
begin
  Result := BandCaption(ABand.Kind);
  var Detail := if ABand.Kind = rbData then ABand.Table else if ABand.Kind = rbGroupHeader then ABand.Expression
    else ABand.Name;
  if Detail <> '' then
    Result := Result + ': ' + Detail;
end;

function RowText(ARow: TReportTableRow): string;
begin
  case ARow.Kind of
    rkHeader: Result := SRes(@SDesignerRowHeader);
    rkData: Result := SRes(@SDesignerRowData);
  else
    Result := SRes(@SDesignerRowFooter);
  end;
end;

{$REGION 'TReportSurface'}
constructor TReportSurface.Create(AOwner: TComponent);
begin
  inherited;
  FFonts := TReportFonts.Create;
  FSelected := TList<TReportElement>.Create;
  FZoom := 1;
  FGrid := 1;
  TabStop := True;
  ScrollBarVisible := sbvBoth;
end;

destructor TReportSurface.Destroy;
begin
  FStartTable.Free;
  FPainter.Free;
  FLook.Free;
  FSelected.Free;
  FFonts.Free;
  inherited;
end;

function TReportSurface.UnitsPerMm: Double;
begin
  Result := FZoom * Sc(96) / 25.4;
end;

function TReportSurface.Units(AMillimetres: Double): Integer;
begin
  Result := Round(AMillimetres * UnitsPerMm);
end;

function TReportSurface.SheetLeft: Integer;
begin
  Result := Sc(SheetMargin) - ScrollLeft;
end;

function TReportSurface.BandLeft(ABand: TReportBand): Integer;
begin
  Result := SheetLeft;
  if ABand.Kind <> rbBackground then
    Inc(Result, Units(FDocument.MarginLeft));
end;

{ as the pages read: a data band's headers above it, its footers below }
procedure TReportSurface.PlaceBands;
const
  Order: array[0..5] of TReportBandKind = (rbTitle, rbPageHeader, rbData, rbSummary, rbPageFooter, rbBackground);
begin
  var Looks := TDictionary<TReportBand, Integer>.Create;
  var Placed := TList<TBandRow>.Create;
  try
    FDocument.VisitBands(
      procedure(ABand: TReportBand)
      begin
        Looks.Add(ABand, Looks.Count);
      end);

    var Place := Sc(SheetMargin);
    var AddRow: TProc<TReportBand, Integer> :=
      procedure(ABand: TReportBand; ADepth: Integer)
      begin
        var Row: TBandRow;
        Row.Band := ABand;
        Row.Look := Looks[ABand];
        Row.Depth := ADepth;
        Row.StripTop := Place;
        Row.Top := Place + Sc(StripHeight);
        Placed.Add(Row);
        Place := Row.Top + Units(ABand.Height);
      end;

    var AddData: TProc<TReportBand, Integer>;
    AddData :=
      procedure(ABand: TReportBand; ADepth: Integer)
      begin
        for var Child in ABand.Bands do
          if Child.Kind = rbDataHeader then
            AddRow(Child, ADepth + 1);
        for var Child in ABand.Bands do
          if Child.Kind = rbGroupHeader then
            AddRow(Child, ADepth + 1);
        AddRow(ABand, ADepth);
        for var Child in ABand.Bands do
          if Child.Kind = rbData then
            AddData(Child, ADepth + 1);
        for var Child in ABand.Bands do
          if Child.Kind = rbGroupFooter then
            AddRow(Child, ADepth + 1);
        for var Child in ABand.Bands do
          if Child.Kind = rbDataFooter then
            AddRow(Child, ADepth + 1);
      end;

    for var Kind in Order do
      for var Band in FDocument.Bands do
        if Band.Kind = Kind then
          if Kind = rbData then
            AddData(Band, 0)
          else
            AddRow(Band, 0);
    { the closure holds itself }
    AddData := nil;

    FRows := Placed.ToArray;
    var PageWidth, PageHeight: Double;
    FDocument.GetPageSize(PageWidth, PageHeight);
    SetContentSize(Units(PageWidth) + 2 * Sc(SheetMargin), Place + Sc(SheetMargin));
  finally
    Placed.Free;
    Looks.Free;
  end;
end;

procedure TReportSurface.Rebuild;
begin
  FreeAndNil(FPainter);
  FreeAndNil(FLook);
  FRows := nil;
  if FDocument = nil then
    Exit;

  { no rows: nothing is evaluated }
  var Data := TReportData.Create;
  var Engine := TReportEngine.Create(FDocument, Data);
  try
    FLook := Engine.RunDesign(FFonts);
    FPainter := TReportPainter.Create(FLook);
  finally
    Engine.Free;
    Data.Free;
  end;
  PlaceBands;
end;

procedure TReportSurface.DocumentChanged;
begin
  Rebuild;
  Invalidate;
end;

procedure TReportSurface.SetZoom(AValue: Double);
begin
  AValue := EnsureRange(AValue, 0.25, 4);
  if SameValue(AValue, FZoom) then
    Exit;
  FZoom := AValue;
  if FDocument <> nil then
    PlaceBands;
  Invalidate;
end;

procedure TReportSurface.SetInsertClass(AValue: TReportItemClass);
begin
  FInsertClass := AValue;
  Cursor := if AValue = nil then crDefault else crCross;
end;

procedure TReportSurface.Resize;
begin
  inherited;
  if FDocument <> nil then
    PlaceBands;
end;

function TReportSurface.RowOf(ABand: TReportBand): Integer;
begin
  for var I := 0 to High(FRows) do
    if FRows[I].Band = ABand then
      Exit(I);
  Result := -1;
end;

{ the band under the point, its strip included }
function TReportSurface.RowAt(AY: Integer): Integer;
begin
  Inc(AY, ScrollTop);
  for var I := 0 to High(FRows) do
    if (AY >= FRows[I].StripTop) and (AY < FRows[I].Top + Units(FRows[I].Band.Height)) then
      Exit(I);
  Result := -1;
end;

function TReportSurface.BandOf(AItem: TReportItem): TReportBand;
begin
  for var Row in FRows do
    if Row.Band.Items.IndexOf(AItem) >= 0 then
      Exit(Row.Band);
  Result := nil;
end;

function TReportSurface.ItemRect(AItem: TReportItem): TRect;
begin
  Result := Default(TRect);
  var Band := BandOf(AItem);
  if Band = nil then
    Exit;
  var RowTop := FRows[RowOf(Band)].Top - ScrollTop;
  Result.Left := BandLeft(Band) + Units(AItem.Left);
  Result.Top := RowTop + Units(AItem.Top);
  Result.Right := BandLeft(Band) + Units(AItem.Left + AItem.Width);
  Result.Bottom := RowTop + Units(AItem.Top + AItem.Height);
end;

function TReportSurface.PointOf(ABand: TReportBand; ALeft, ATop: Double): TPoint;
begin
  Result := Point(BandLeft(ABand) + Units(ALeft), FRows[RowOf(ABand)].Top - ScrollTop + Units(ATop));
end;

function TReportSurface.ItemAt(AX, AY: Integer): TReportItem;
begin
  Result := nil;
  for var Row in FRows do
    for var I := Row.Band.Items.Count - 1 downto 0 do
    begin
      var Area := ItemRect(Row.Band.Items[I]);
      { a line has no height to hit }
      if Area.Height < Sc(5) then
        Area.Inflate(0, Sc(3));
      if Area.Width < Sc(5) then
        Area.Inflate(Sc(3), 0);
      if Area.Contains(Point(AX, AY)) then
        Exit(Row.Band.Items[I]);
    end;
end;

function TReportSurface.HandleAt(AX, AY: Integer; out AHandle: TReportHandle): Boolean;
begin
  Result := False;
  var Items := SelectedItems;
  if Length(Items) <> 1 then
    Exit;

  var Area := ItemRect(Items[0]);
  var Reach := Sc(HandleSize) div 2 + 1;
  for var Horizontal := -1 to 1 do
    for var Vertical := -1 to 1 do
    begin
      if (Horizontal = 0) and (Vertical = 0) then
        Continue;
      var HandleX := if Horizontal < 0 then Area.Left else if Horizontal > 0 then Area.Right else Area.CenterPoint.X;
      var HandleY := if Vertical < 0 then Area.Top else if Vertical > 0 then Area.Bottom else Area.CenterPoint.Y;
      if (Abs(AX - HandleX) <= Reach) and (Abs(AY - HandleY) <= Reach) then
      begin
        AHandle.Horizontal := Horizontal;
        AHandle.Vertical := Vertical;
        Result := True;
      end;
    end;
end;

function TReportSurface.BandEdgeAt(AX, AY: Integer): TReportBand;
begin
  for var Row in FRows do
    if Abs(AY + ScrollTop - Row.Top - Units(Row.Band.Height)) <= Sc(3) then
      Exit(Row.Band);
  Result := nil;
end;

function TReportSurface.SelectedItems: TArray<TReportItem>;
begin
  Result := nil;
  for var Element in FSelected do
    if Element is TReportItem then
      Result := Result + [TReportItem(Element)];
end;

function TReportSurface.SelectedCells: TArray<TReportTableCell>;
begin
  Result := nil;
  for var Element in FSelected do
    if Element is TReportTableCell then
      Result := Result + [TReportTableCell(Element)];
end;

function TReportSurface.SelectedTable: TReportTableItem;
begin
  Result := nil;
  if FSelected.Count = 0 then
    Exit;
  if FSelected[0] is TReportTableItem then
    Exit(if FSelected.Count = 1 then TReportTableItem(FSelected[0]) else nil);
  if not (FSelected[0] is TReportTableCell) and not (FSelected[0] is TReportTableRow) then
    Exit;
  for var Row in FRows do
    for var Item in Row.Band.Items do
      if Item is TReportTableItem then
        for var TableRow in TReportTableItem(Item).Rows do
          if (TableRow = FSelected[0]) or (FSelected[0] is TReportTableCell) and
            (TableRow.Cells.IndexOf(TReportTableCell(FSelected[0])) >= 0) then
            Exit(TReportTableItem(Item));
end;

function TReportSurface.CellRect(ATable: TReportTableItem; ACell: TReportTableCell): TRect;
begin
  Result := Default(TRect);
  var Place: TReportCellPlace;
  if not ATable.PlaceOf(ACell, Place) then
    Exit;
  var Area := ItemRect(ATable);
  var Across := ATable.ColumnEdges;
  var Down := ATable.RowEdges;
  Result := Rect(Area.Left + Units(Across[Place.Column]), Area.Top + Units(Down[Place.Row]),
    Area.Left + Units(Across[Place.Column + Place.ColumnSpan]), Area.Top + Units(Down[Place.Row + Place.RowSpan]));
end;

function TReportSurface.CellUnder(ATable: TReportTableItem; AX, AY: Integer): TReportTableCell;
begin
  var Area := ItemRect(ATable);
  Result := ATable.CellAt((AX - Area.Left) / UnitsPerMm, (AY - Area.Top) / UnitsPerMm);
end;

function TReportSurface.TableEdgeAt(AX, AY: Integer; out AMode: TReportDragMode; out AEdge: Integer): Boolean;
begin
  AMode := dmNone;
  AEdge := 0;
  var Table := SelectedTable;
  if Table = nil then
    Exit(False);
  var Area := ItemRect(Table);
  if not Area.Contains(Point(AX, AY)) then
    Exit(False);

  var Across := Table.ColumnEdges;
  for var I := 1 to High(Across) - 1 do
    if Abs(AX - Area.Left - Units(Across[I])) <= Sc(2) then
    begin
      AMode := dmColumnEdge;
      AEdge := I;
      Exit(True);
    end;
  var Down := Table.RowEdges;
  for var I := 1 to High(Down) - 1 do
    if Abs(AY - Area.Top - Units(Down[I])) <= Sc(2) then
    begin
      AMode := dmRowEdge;
      AEdge := I - 1;
      Exit(True);
    end;
  Result := False;
end;

{ to the cell beside the selected one }
procedure TReportSurface.MoveCell(AColumns, ARows: Integer);
begin
  var Table := SelectedTable;
  var Cells := SelectedCells;
  var Place: TReportCellPlace;
  if (Table = nil) or (Cells = nil) or not Table.PlaceOf(Cells[High(Cells)], Place) then
    Exit;
  var Row := if ARows > 0 then Place.Row + Place.RowSpan else Place.Row + ARows;
  var Column := if AColumns > 0 then Place.Column + Place.ColumnSpan else Place.Column + AColumns;
  for var Other in Table.Places do
    if (Row >= Other.Row) and (Row < Other.Row + Other.RowSpan) and (Column >= Other.Column) and
      (Column < Other.Column + Other.ColumnSpan) then
    begin
      Select(Other.Cell);
      Exit;
    end;
end;

function TReportSurface.CurrentBand: TReportBand;
begin
  Result := nil;
  if FSelected.Count > 0 then
  begin
    if FSelected[0] is TReportBand then
      Result := TReportBand(FSelected[0])
    else if FSelected[0] is TReportItem then
      Result := BandOf(TReportItem(FSelected[0]))
    else if SelectedTable <> nil then
      Result := BandOf(SelectedTable);
  end;
  if (Result = nil) and (Length(FRows) > 0) then
    Result := FRows[0].Band;
end;

procedure TReportSurface.Select(AElement: TReportElement; AAdd: Boolean);
begin
  { several: items alone }
  if AAdd and (FSelected.Count > 0) and ((AElement is TReportItem) and (FSelected[0] is TReportItem) or
    (AElement is TReportTableCell) and (FSelected[0] is TReportTableCell)) then
  begin
    if FSelected.Remove(AElement) < 0 then
      FSelected.Add(AElement);
  end
  else
  begin
    FSelected.Clear;
    if AElement <> nil then
      FSelected.Add(AElement);
  end;
  Invalidate;
  if Assigned(FOnSelect) then
    FOnSelect(Self);
end;

procedure TReportSurface.ClearSelection;
begin
  FSelected.Clear;
  Invalidate;
end;

function TReportSurface.Snap(AValue: Double): Double;
begin
  Result := if (FGrid <= 0) or (GetKeyState(VK_MENU) < 0) then RoundTo(AValue, -1) else Round(AValue / FGrid) * FGrid;
end;

procedure TReportSurface.MoveSelected(ADeltaX, ADeltaY: Double);
begin
  for var Item in SelectedItems do
  begin
    Item.Left := RoundTo(Max(Item.Left + ADeltaX, 0), -2);
    Item.Top := RoundTo(Max(Item.Top + ADeltaY, 0), -2);
  end;
  DocumentChanged;
  if Assigned(FOnModified) then
    FOnModified(Self);
end;

procedure TReportSurface.ResizeSelected(ADeltaX, ADeltaY: Double);
begin
  for var Item in SelectedItems do
  begin
    Item.Width := RoundTo(Max(Item.Width + ADeltaX, 0), -2);
    Item.Height := RoundTo(Max(Item.Height + ADeltaY, 0), -2);
  end;
  DocumentChanged;
  if Assigned(FOnModified) then
    FOnModified(Self);
end;

procedure TReportSurface.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ACanvas.Clear(Theme('canvas.bg'));
  if (FDocument = nil) or (FPainter = nil) then
    Exit;

  var PageWidth, PageHeight: Double;
  FDocument.GetPageSize(PageWidth, PageHeight);
  var Accent := TColorArgb.FromColor(Theme('accent'));
  var SheetRight := SheetLeft + Units(PageWidth);
  { the sheet is paper, whatever the theme }
  var Paper := TColorArgb.FromRGB(255, 255, 255);
  var Guide := TColorArgb.FromRGB(208, 214, 222);

  for var Row in FRows do
  begin
    var StripTop := Row.StripTop - ScrollTop;
    var RowTop := Row.Top - ScrollTop;
    var RowBottom := RowTop + Units(Row.Band.Height);
    if (RowBottom < 0) or (StripTop > ClientHeight) then
      Continue;

    var IsCurrent := FSelected.Contains(Row.Band);
    var Strip := Rect(SheetLeft, StripTop, SheetRight, RowTop);
    ACanvas.FillRect(Strip, if IsCurrent then Theme('accent') else Theme('bg.secondary'));
    ACanvas.SetFont(Font.Name, 8.5);
    ACanvas.DrawTextRect(Rect(SheetLeft + Sc(6 + Row.Depth * 14), StripTop, SheetRight, RowTop), BandText(Row.Band),
      taLeftJustify, if IsCurrent then Theme('text.inverse') else Theme('text'));

    ACanvas.FillRect(RectF(SheetLeft, RowTop, SheetRight, RowBottom), Paper);
    ACanvas.PushClip(RectF(SheetLeft, RowTop, SheetRight, RowBottom));
    try
      if Row.Band.Kind <> rbBackground then
      begin
        { the margins }
        ACanvas.DrawLine(BandLeft(Row.Band), RowTop, BandLeft(Row.Band), RowBottom, Guide, 1);
        var RightEdge := SheetRight - Units(FDocument.MarginRight);
        ACanvas.DrawLine(RightEdge, RowTop, RightEdge, RowBottom, Guide, 1);
      end;
      FPainter.Paint(ACanvas, FLook[Row.Look], TPointF.Create(BandLeft(Row.Band), RowTop), UnitsPerMm);
      { where an item without a frame is }
      for var Item in Row.Band.Items do
        ACanvas.DrawRect(TRectF.Create(ItemRect(Item)), Guide, 1);
    finally
      ACanvas.PopClip;
    end;
    ACanvas.DrawLine(SheetLeft, RowBottom, SheetRight, RowBottom, Guide, 1);
  end;

  for var Item in SelectedItems do
  begin
    var Area := ItemRect(Item);
    ACanvas.DrawRect(TRectF.Create(Area), Accent, 1.5);
    if FSelected.Count > 1 then
      Continue;
    for var Horizontal := -1 to 1 do
      for var Vertical := -1 to 1 do
      begin
        if (Horizontal = 0) and (Vertical = 0) then
          Continue;
        var HandleX := if Horizontal < 0 then Area.Left else if Horizontal > 0 then Area.Right else Area.CenterPoint.X;
        var HandleY := if Vertical < 0 then Area.Top else if Vertical > 0 then Area.Bottom else Area.CenterPoint.Y;
        var Half := Sc(HandleSize) / 2;
        var Knob := RectF(HandleX - Half, HandleY - Half, HandleX + Half, HandleY + Half);
        ACanvas.FillRect(Knob, Paper);
        ACanvas.DrawRect(Knob, Accent, 1);
      end;
  end;

  { cells and a row of a table }
  var Table := SelectedTable;
  if (Table <> nil) and (FSelected[0] <> Table) then
  begin
    ACanvas.DrawRect(TRectF.Create(ItemRect(Table)), Accent, 1);
    for var Element in FSelected do
      if Element is TReportTableCell then
        ACanvas.DrawRect(TRectF.Create(CellRect(Table, TReportTableCell(Element))), Accent, 2)
      else if Element is TReportTableRow then
      begin
        var Area := ItemRect(Table);
        var Down := Table.RowEdges;
        var RowNumber := Table.Rows.IndexOf(TReportTableRow(Element));
        ACanvas.DrawRect(RectF(Area.Left, Area.Top + Units(Down[RowNumber]), Area.Right,
          Area.Top + Units(Down[RowNumber + 1])), Accent, 2);
      end;
  end;

  if (FMode in [dmRubber, dmInsert]) and FMoved then
    ACanvas.DrawRect(RectF(Min(FDownAt.X, FLastAt.X), Min(FDownAt.Y, FLastAt.Y), Max(FDownAt.X, FLastAt.X),
      Max(FDownAt.Y, FLastAt.Y)), Accent, 1);
  PaintScrollBars(ACanvas);
end;

procedure TReportSurface.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if IsScrollDragging or IsScrollBarHit(AX, AY) or (FDocument = nil) then
    Exit;
  if CanFocus and not Focused then
    SetFocus;

  if AButton <> mbLeft then
  begin
    { the menu speaks of what is under the mouse }
    var Under := ItemAt(AX, AY);
    if (AButton = mbRight) and (Under <> nil) and not FSelected.Contains(Under) then
      if Under <> SelectedTable then
        Select(Under)
      else
      begin
        var Cell := CellUnder(TReportTableItem(Under), AX, AY);
        if (Cell <> nil) and not FSelected.Contains(Cell) then
          Select(Cell);
      end;
    Exit;
  end;

  FDownAt := Point(AX, AY);
  FLastAt := FDownAt;
  FMoved := False;
  FStartBounds := nil;
  if FInsertClass <> nil then
  begin
    if RowAt(AY) >= 0 then
      FMode := dmInsert;
    Exit;
  end;

  if HandleAt(AX, AY, FHandle) then
    FMode := dmResize
  else if TableEdgeAt(AX, AY, FMode, FEdge) then
  begin
    FreeAndNil(FStartTable);
    FStartTable := TReportTableItem.Create;
    FStartTable.Assign(SelectedTable);
    Exit;
  end
  else
  begin
    var Item := ItemAt(AX, AY);
    if (Item <> nil) and (Item = SelectedTable) and not FSelected.Contains(Item) then
    begin
      { inside a table whose cells are being chosen }
      var Cell := CellUnder(TReportTableItem(Item), AX, AY);
      if Cell <> nil then
        Select(Cell, (ssShift in AShift) or (ssCtrl in AShift));
      Exit;
    end;
    if Item <> nil then
    begin
      if (Item = SelectedTable) and (AShift * [ssShift, ssCtrl, ssDouble] = []) then
        { chosen already: a click without a move goes on to its cell }
        FEdge := -1
      else
        FEdge := 0;
      if (ssShift in AShift) or (ssCtrl in AShift) then
      begin
        Select(Item, True);
        Exit;
      end;
      if not FSelected.Contains(Item) then
        Select(Item);
      FMode := dmMove;
    end
    else
    begin
      FDragBand := BandEdgeAt(AX, AY);
      if FDragBand <> nil then
        FMode := dmBandHeight
      else
      begin
        var RowNumber := RowAt(AY);
        if (RowNumber >= 0) and (AY + ScrollTop < FRows[RowNumber].Top) then
        begin
          Select(FRows[RowNumber].Band);
          Exit;
        end;
        FMode := dmRubber;
      end;
    end;
  end;

  for var Item in SelectedItems do
    FStartBounds := FStartBounds + [TReportRect.Make(Item.Left, Item.Top, Item.Width, Item.Height)];
end;

{ the sizes alone: the cells stay the objects that are selected }
procedure TakeSizes(AFrom, AInto: TReportTableItem);
begin
  AInto.Height := AFrom.Height;
  for var I := 0 to AInto.Columns.Count - 1 do
    AInto.Columns[I] := AFrom.Columns[I];
  for var I := 0 to AInto.Rows.Count - 1 do
    AInto.Rows[I].Height := AFrom.Rows[I].Height;
end;

procedure TReportSurface.DragTo(AX, AY: Integer);
begin
  var DeltaX := (AX - FDownAt.X) / UnitsPerMm;
  var DeltaY := (AY - FDownAt.Y) / UnitsPerMm;
  var Items := SelectedItems;

  case FMode of
    dmMove:
      begin
        if Length(Items) = 0 then
          Exit;
        { the first one on the grid, the others as far from it as they were }
        var StepX := Snap(FStartBounds[0].Left + DeltaX) - FStartBounds[0].Left;
        var StepY := Snap(FStartBounds[0].Top + DeltaY) - FStartBounds[0].Top;
        for var I := 0 to High(Items) do
        begin
          Items[I].Left := RoundTo(FStartBounds[I].Left + StepX, -2);
          Items[I].Top := RoundTo(FStartBounds[I].Top + StepY, -2);
        end;
      end;

    dmResize:
      begin
        var Start := FStartBounds[0];
        if FHandle.Horizontal < 0 then
        begin
          Items[0].Left := RoundTo(Min(Max(Snap(Start.Left + DeltaX), 0), Start.Right), -2);
          Items[0].Width := RoundTo(Start.Right - Items[0].Left, -2);
        end
        else if FHandle.Horizontal > 0 then
          Items[0].Width := RoundTo(Max(Snap(Start.Right + DeltaX) - Start.Left, 0), -2);
        if FHandle.Vertical < 0 then
        begin
          Items[0].Top := RoundTo(Min(Max(Snap(Start.Top + DeltaY), 0), Start.Bottom), -2);
          Items[0].Height := RoundTo(Start.Bottom - Items[0].Top, -2);
        end
        else if FHandle.Vertical > 0 then
          Items[0].Height := RoundTo(Max(Snap(Start.Bottom + DeltaY) - Start.Top, 0), -2);
      end;

    dmBandHeight:
      begin
        var Row := FRows[RowOf(FDragBand)];
        FDragBand.Height := RoundTo(Max(Snap((AY + ScrollTop - Row.Top) / UnitsPerMm), 0), -2);
      end;

    dmColumnEdge, dmRowEdge:
      begin
        var Table := SelectedTable;
        TakeSizes(FStartTable, Table);
        if FMode = dmColumnEdge then
        begin
          var Edge := FStartTable.ColumnEdges[FEdge];
          Table.MoveColumnEdge(FEdge, Snap(Edge + DeltaX) - Edge);
        end
        else
        begin
          var Edge := FStartTable.RowEdges[FEdge + 1];
          Table.MoveRowEdge(FEdge, Snap(Edge + DeltaY) - Edge);
        end;
      end;
  end;
  DocumentChanged;
end;

procedure TReportSurface.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if IsScrollDragging then
    Exit;

  if FMode = dmNone then
  begin
    if FInsertClass <> nil then
      Exit;
    var Handle: TReportHandle;
    var EdgeMode: TReportDragMode;
    var Edge: Integer;
    if HandleAt(AX, AY, Handle) then
    begin
      if Handle.Horizontal = 0 then
        Cursor := crSizeNS
      else if Handle.Vertical = 0 then
        Cursor := crSizeWE
      else
        Cursor := if Handle.Horizontal = Handle.Vertical then crSizeNWSE else crSizeNESW;
    end
    else if TableEdgeAt(AX, AY, EdgeMode, Edge) then
      Cursor := if EdgeMode = dmColumnEdge then crSizeWE else crSizeNS
    else if (SelectedTable <> nil) and (ItemAt(AX, AY) = SelectedTable) and not FSelected.Contains(SelectedTable) then
      Cursor := crDefault
    else if ItemAt(AX, AY) <> nil then
      Cursor := crSizeAll
    else
      Cursor := if BandEdgeAt(AX, AY) <> nil then crSizeNS else crDefault;
    Exit;
  end;

  { a click that trembled moves nothing }
  if not FMoved and (Abs(AX - FDownAt.X) < Sc(3)) and (Abs(AY - FDownAt.Y) < Sc(3)) then
    Exit;
  FMoved := True;
  FLastAt := Point(AX, AY);
  if FMode in [dmRubber, dmInsert] then
    Invalidate
  else
    DragTo(AX, AY);
end;

{ over another band: there it goes }
procedure TReportSurface.FinishMove;
begin
  for var Item in SelectedItems do
  begin
    var Source := BandOf(Item);
    var SourceRow := FRows[RowOf(Source)];
    var Middle := SourceRow.Top + Units(Item.Top + Item.Height / 2) - ScrollTop;
    var TargetNumber := RowAt(Middle);
    if (TargetNumber >= 0) and (FRows[TargetNumber].Band <> Source) then
    begin
      var Target := FRows[TargetNumber];
      Source.Items.Extract(Item);
      Target.Band.Items.Add(Item);
      Item.Top := Max(Snap(Item.Top + (SourceRow.Top - Target.Top) / UnitsPerMm), 0);
    end;
    Item.Left := Max(Item.Left, 0);
    Item.Top := Max(Item.Top, 0);
  end;
end;

procedure TReportSurface.FinishRubber(AX, AY: Integer; AAdd: Boolean);
begin
  if not AAdd then
    FSelected.Clear;
  if FMoved then
  begin
    var Area := Rect(Min(FDownAt.X, AX), Min(FDownAt.Y, AY), Max(FDownAt.X, AX), Max(FDownAt.Y, AY));
    for var Row in FRows do
      for var Item in Row.Band.Items do
        if Area.IntersectsWith(ItemRect(Item)) and not FSelected.Contains(Item) then
          FSelected.Add(Item);
  end;
  if FSelected.Count = 0 then
  begin
    var RowNumber := RowAt(AY);
    if RowNumber >= 0 then
      FSelected.Add(FRows[RowNumber].Band)
    else
      FSelected.Add(FDocument);
  end;
  Invalidate;
  if Assigned(FOnSelect) then
    FOnSelect(Self);
end;

procedure TReportSurface.FinishInsert(AX, AY: Integer);
begin
  var Row := FRows[RowAt(FDownAt.Y)];
  var Item := Row.Band.AddItem(FInsertClass);
  Item.Name := FDocument.UniqueName(FInsertClass.TypeName);
  Item.Left := Max(Snap((Min(FDownAt.X, AX) - BandLeft(Row.Band)) / UnitsPerMm), 0);
  Item.Top := Max(Snap((Min(FDownAt.Y, AY) + ScrollTop - Row.Top) / UnitsPerMm), 0);
  if FMoved then
  begin
    Item.Width := Max(Snap(Abs(AX - FDownAt.X) / UnitsPerMm), 1);
    Item.Height := Snap(Abs(AY - FDownAt.Y) / UnitsPerMm);
    if (Item.Height < 1) and not (Item is TReportLineItem) then
      Item.Height := 1;
  end;
  if (Item is TReportTextItem) and (TReportTextItem(Item).Text = '') then
    TReportTextItem(Item).Text := SRes(@SDesignerText);
  if Item is TReportBarcodeItem then
    TReportBarcodeItem(Item).Text := '1234567890';
  if Item is TReportChartItem then
    { the rows the report is of }
    for var Band in FDocument.Bands do
      if (Band.Kind = rbData) and (Band.Table <> '') then
      begin
        TReportChartItem(Item).Table := Band.Table;
        Break;
      end;
  if Item is TReportTableItem then
  begin
    { three by three, on the size drawn }
    var Table := TReportTableItem(Item);
    for var I := 0 to 2 do
    begin
      Table.Columns.Add(RoundTo(Table.Width / 3, -2));
      Table.AddRow(rkData, RoundTo(Table.Height / 3, -2));
      for var J := 0 to 2 do
        Table.Rows[I].AddCell;
    end;
  end;
  InsertClass := nil;
  Rebuild;
  Select(Item);
  if Assigned(FOnInserted) then
    FOnInserted(Self);
end;

procedure TReportSurface.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if (AButton <> mbLeft) or (FMode = dmNone) then
    Exit;

  var Mode := FMode;
  FMode := dmNone;
  case Mode of
    dmInsert:
      FinishInsert(AX, AY);
    dmRubber:
      FinishRubber(AX, AY, ssShift in AShift);
    dmMove:
      if FMoved then
        FinishMove
      else if (FEdge < 0) and (SelectedTable <> nil) and (CellUnder(SelectedTable, AX, AY) <> nil) then
        Select(CellUnder(SelectedTable, AX, AY));
  end;
  if (Mode in [dmMove, dmResize, dmBandHeight, dmInsert, dmColumnEdge, dmRowEdge]) and (FMoved or (Mode = dmInsert)) then
  begin
    DocumentChanged;
    if Assigned(FOnModified) then
      FOnModified(Self);
  end;
  FMoved := False;
end;

procedure TReportSurface.CancelDrag;
begin
  if FMode in [dmMove, dmResize] then
  begin
    var Items := SelectedItems;
    for var I := 0 to Min(High(Items), High(FStartBounds)) do
    begin
      Items[I].Left := FStartBounds[I].Left;
      Items[I].Top := FStartBounds[I].Top;
      Items[I].Width := FStartBounds[I].Width;
      Items[I].Height := FStartBounds[I].Height;
    end;
  end;
  if (FMode in [dmColumnEdge, dmRowEdge]) and (SelectedTable <> nil) then
    TakeSizes(FStartTable, SelectedTable);
  FMode := dmNone;
  FMoved := False;
  InsertClass := nil;
  if FDocument <> nil then
    DocumentChanged;
end;

procedure TReportSurface.WMCancelMode(var AMessage: TMessage);
begin
  inherited;
  if FMode <> dmNone then
    CancelDrag;
end;

{ Esc is the sheet's while there is something to put back, the dialog's otherwise }
function TReportSurface.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode;
  if (FMode <> dmNone) or (FInsertClass <> nil) then
    Result := Result or DLGC_WANTALLKEYS;
end;

{ Enter on the sheet edits; it does not press OK }
procedure TReportSurface.CMDialogKey(var AMessage: TCMDialogKey);
begin
  if (AMessage.CharCode = VK_RETURN) and Focused then
  begin
    if (FSelected.Count = 1) and ((FSelected[0] is TReportItem) or (FSelected[0] is TReportTableCell)) and
      Assigned(FOnEditItem) then
      FOnEditItem(Self);
    AMessage.Result := 1;
  end
  else
    inherited;
end;

procedure TReportSurface.DblClick;
begin
  inherited;
  { the second press began a move }
  FMode := dmNone;
  if (FSelected.Count = 1) and ((FSelected[0] is TReportItem) or (FSelected[0] is TReportTableCell)) and
      Assigned(FOnEditItem) then
    FOnEditItem(Self);
end;

procedure TReportSurface.KeyDown(var Key: Word; Shift: TShiftState);
begin
  var Step := if ssCtrl in Shift then 0.1 else Max(FGrid, 0.1);
  var DeltaX: Double := 0;
  var DeltaY: Double := 0;
  case Key of
    VK_LEFT: DeltaX := -Step;
    VK_RIGHT: DeltaX := Step;
    VK_UP: DeltaY := -Step;
    VK_DOWN: DeltaY := Step;
    VK_ESCAPE:
      if (FMode <> dmNone) or (FInsertClass <> nil) then
      begin
        CancelDrag;
        Key := 0;
        Exit;
      end;
  end;

  if ((DeltaX <> 0) or (DeltaY <> 0)) and (SelectedCells <> nil) then
  begin
    MoveCell(Sign(DeltaX), Sign(DeltaY));
    Key := 0;
    Exit;
  end;
  if ((DeltaX <> 0) or (DeltaY <> 0)) and (Length(SelectedItems) > 0) then
  begin
    if ssShift in Shift then
      ResizeSelected(DeltaX, DeltaY)
    else
      MoveSelected(DeltaX, DeltaY);
    Key := 0;
    Exit;
  end;
  inherited;
end;

function TReportSurface.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  if ssCtrl in AShift then
  begin
    Zoom := if AWheelDelta > 0 then FZoom * 1.1 else FZoom / 1.1;
    Exit(True);
  end;
  Result := inherited;
end;
{$ENDREGION}

{$REGION 'the text dialog'}
type
  { the text with the data beside it: a double click writes the name in }
  TReportTextDialog = class(TForm)
  private
    FMemo: TMemo;
    FFields: TTreeView;
    procedure FieldChosen(ANode: TTreeNode);
  public
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;
  end;

  { what a tree's node stands for }
  TFieldName = class
    Text: string;
    constructor Create(const AText: string);
  end;

constructor TFieldName.Create(const AText: string);
begin
  inherited Create;
  Text := AText;
end;

procedure AddFieldNode(AParent: TTreeNode; const ACaption, AField: string);
begin
  var Node := AParent.AddChild(ACaption);
  Node.Data := TFieldName.Create(AField);
  Node.OwnsData := True;
end;

{ a name an expression can hold as it is, or in braces }
function FieldExpression(const AField: string): string;
begin
  Result := AField;
  for var Letter in AField do
    if CharInSet(Letter, [' ', '-', '+', '*', '/', '(', ')', '&', '%', '#', '$', '!', '?', ',', ':', ';']) then
      Exit('{' + AField + '}');
end;

procedure FillFieldTree(ATree: TTreeView; ADocument: TReportDocument; AData: TReportData);
begin
  ATree.Clear;
  if AData <> nil then
  begin
    for var Table in AData.Tables do
    begin
      var Node := ATree.AddNode(Table.Caption);
      Node.IconName := 'table';
      for var Column in Table.Columns do
        AddFieldNode(Node, Column, FieldExpression(Column));
      Node.Expanded := True;
    end;
    if AData.Values.Count > 0 then
    begin
      var Node := ATree.AddNode(SRes(@SDesignerValues));
      var Names := AData.Values.Keys.ToArray;
      TArray.Sort<string>(Names);
      for var ValueName in Names do
        AddFieldNode(Node, ValueName, FieldExpression(ValueName));
      Node.Expanded := True;
    end;
  end;

  if ADocument.Parameters.Count > 0 then
  begin
    var Node := ATree.AddNode(SRes(@SDesignerParameters));
    for var Parameter in ADocument.Parameters do
      AddFieldNode(Node, Parameter.Name, FieldExpression(Parameter.Name));
    Node.Expanded := True;
  end;
  var SystemNode := ATree.AddNode(SRes(@SDesignerSystem));
  for var SystemName in ReportSystemNames do
    AddFieldNode(SystemNode, SystemName, SystemName);
  ATree.BuildFlatList;
end;

constructor TReportTextDialog.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited CreateNew(AOwner, ADummy);
  ScaleForCurrentDPI;
  Caption := SRes(@SDesignerTextCaption);
  Width := ScaleValue(560);
  Height := ScaleValue(420);
  Position := poScreenCenter;
  BorderStyle := bsSizeable;
  TDialogFooter.Create(Self, [dbOK, dbCancel]);

  FFields := TTreeView.Create(Self);
  FFields.Parent := Self;
  FFields.Align := alRight;
  FFields.Width := ScaleValue(200);
  FFields.OnNodeDblClick := FieldChosen;

  FMemo := TMemo.Create(Self);
  FMemo.Parent := Self;
  FMemo.Align := alClient;
  FMemo.ScrollBars := System.UITypes.TScrollStyle.ssVertical;
end;

procedure TReportTextDialog.FieldChosen(ANode: TTreeNode);
begin
  if ANode.Data is TFieldName then
  begin
    FMemo.SelText := '[' + TFieldName(ANode.Data).Text + ']';
    FMemo.SetFocus;
  end;
end;
{$ENDREGION}

{$REGION 'the fields dialog'}
type
  { which fields of a data table go into a table }
  TReportFieldsDialog = class(TForm)
  private
    FFields: TTreeView;
  public
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;
    procedure Fill(ATable: TReportTable);
    function Chosen: TArray<string>;
  end;

constructor TReportFieldsDialog.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited CreateNew(AOwner, ADummy);
  ScaleForCurrentDPI;
  Caption := SRes(@SDesignerFields);
  Width := ScaleValue(400);
  Height := ScaleValue(420);
  Position := poScreenCenter;
  BorderStyle := bsSizeable;
  TDialogFooter.Create(Self, [dbOK, dbCancel]);

  FFields := TTreeView.Create(Self);
  FFields.Parent := Self;
  FFields.Align := alClient;
  FFields.ShowCheckBoxes := True;
end;

procedure TReportFieldsDialog.Fill(ATable: TReportTable);
begin
  for var Column in ATable.Columns do
  begin
    var Node := FFields.AddNode(Column);
    Node.Data := TFieldName.Create(FieldExpression(Column));
    Node.OwnsData := True;
    Node.Checked := True;
  end;
end;

function TReportFieldsDialog.Chosen: TArray<string>;
begin
  Result := nil;
  for var I := 0 to FFields.RootNodes.Count - 1 do
    if FFields.RootNodes[I].Checked then
      Result := Result + [TFieldName(FFields.RootNodes[I].Data).Text];
end;
{$ENDREGION}

{$REGION 'TReportDesignerForm'}
constructor TReportDesignerForm.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited CreateNew(AOwner, ADummy);
  ScaleForCurrentDPI;
  FDocument := TReportDocument.Create;
  FUndo := TList<string>.Create;
  FRedo := TList<string>.Create;
  BuildControls;
end;

destructor TReportDesignerForm.Destroy;
begin
  { the controls hold elements of the document: they let go first }
  if FInspector <> nil then
    FInspector.Component := nil;
  if FSurface <> nil then
  begin
    FSurface.ClearSelection;
    FSurface.Document := nil;
  end;
  inherited;
  FRedo.Free;
  FUndo.Free;
  FData.Free;
  FDocument.Free;
end;

procedure TReportDesignerForm.BuildControls;

  function Headed(AParent: TWinControl; const ACaption: string; AAlign: TAlign; ASize: Integer): TPanel;
  begin
    Result := TPanel.Create(Self);
    Result.Parent := AParent;
    Result.Align := AAlign;
    if AAlign in [alLeft, alRight] then
      Result.Width := ScaleValue(ASize)
    else if AAlign <> alClient then
      Result.Height := ScaleValue(ASize);
    var Title := TLabel.Create(Self);
    Title.Parent := Result;
    Title.AutoSize := False;
    Title.Align := alTop;
    Title.Height := ScaleValue(26);
    Title.Caption := '  ' + ACaption;
  end;

begin
  Caption := SRes(@SDesignerCaption);
  Width := ScaleValue(1100);
  Height := ScaleValue(720);
  Position := poScreenCenter;
  BorderStyle := bsSizeable;
  KeyPreview := True;
  OnKeyDown := FormKeyDown;

  TDialogFooter.Create(Self, [dbOK, dbCancel]);
  BuildToolBar;
  BuildMenu;

  var LeftSide := Headed(Self, SRes(@SDesignerData), alLeft, 220);
  var StructurePanel := Headed(LeftSide, SRes(@SDesignerStructure), alBottom, 260);
  var LeftSplitter := TSplitter.Create(Self);
  LeftSplitter.Parent := LeftSide;
  LeftSplitter.Align := alBottom;
  FStructure := TTreeView.Create(Self);
  FStructure.Parent := StructurePanel;
  FStructure.Align := alClient;
  FStructure.OnNodeSelected := StructureSelected;
  FFields := TTreeView.Create(Self);
  FFields.Parent := LeftSide;
  FFields.Align := alClient;
  FFields.OnNodeDblClick := FieldChosen;
  var Splitter := TSplitter.Create(Self);
  Splitter.Parent := Self;
  Splitter.Align := alLeft;

  var RightSide := Headed(Self, SRes(@SDesignerProperties), alRight, 270);
  FInspector := TObjectInspector.Create(Self);
  FInspector.Parent := RightSide;
  FInspector.Align := alClient;
  FInspector.OnValueChanged := InspectorChanged;
  Splitter := TSplitter.Create(Self);
  Splitter.Parent := Self;
  Splitter.Align := alRight;

  FSurface := TReportSurface.Create(Self);
  FSurface.Parent := Self;
  FSurface.Align := alClient;
  FSurface.OnSelect := SurfaceSelect;
  FSurface.OnModified := SurfaceModified;
  FSurface.OnEditItem := SurfaceEditItem;
  FSurface.OnInserted := SurfaceInserted;
  FSurface.OnContextPopup := SurfaceMenu;
end;

{ a closure of its own for each button }
procedure TReportDesignerForm.AddInsertButton(ABar: TToolBar; const AIcon, AHint: string; AClass: TReportItemClass);
begin
  ABar.AddButton(AIcon,
    procedure
    begin
      FSurface.InsertClass := AClass;
    end).Hint := AHint;
end;

procedure TReportDesignerForm.AddBandChoice(AMenu: TBarDropdownItem; const AText: string; AKind: TReportBandKind);
begin
  AMenu.SubItems.Add(AText,
    procedure
    begin
      AddBand(AKind);
    end);
end;

procedure TReportDesignerForm.BuildToolBar;
begin
  var Bar := TToolBar.Create(Self);
  Bar.Parent := Self;
  Bar.Align := alTop;
  Bar.ShowHint := True;

  Bar.AddButton('file-open', OpenFile).Hint := SRes(@SDesignerOpen);
  Bar.AddButton('file-saveas', SaveFile).Hint := SRes(@SDesignerSave);
  Bar.AddButton('database-add', LoadSampleData).Hint := SRes(@SDesignerSampleData);
  Bar.AddSeparator;
  Bar.AddButton('undo', Undo).Hint := SRes(@SDesignerUndo);
  Bar.AddButton('redo', Redo).Hint := SRes(@SDesignerRedo);
  Bar.AddSeparator;
  Bar.AddButton('cut', CutSelected).Hint := SRes(@SDesignerCut);
  Bar.AddButton('copy', CopySelected).Hint := SRes(@SDesignerCopy);
  Bar.AddButton('paste', Paste).Hint := SRes(@SDesignerPaste);
  Bar.AddButton('trash', DeleteSelected).Hint := SRes(@SDesignerDelete);
  Bar.AddSeparator;
  AddInsertButton(Bar, 'cursor', SRes(@SDesignerPointer), nil);
  AddInsertButton(Bar, 'field-text', SRes(@SDesignerText), TReportTextItem);
  AddInsertButton(Bar, 'line', SRes(@SDesignerLine), TReportLineItem);
  AddInsertButton(Bar, 'rect', SRes(@SDesignerShape), TReportShapeItem);
  AddInsertButton(Bar, 'image', SRes(@SDesignerImage), TReportImageItem);
  AddInsertButton(Bar, 'columns', SRes(@SDesignerBarcode), TReportBarcodeItem);
  AddInsertButton(Bar, 'field-checkbox', SRes(@SDesignerCheck), TReportCheckItem);
  AddInsertButton(Bar, 'table', SRes(@SDesignerTable), TReportTableItem);
  AddInsertButton(Bar, 'grid', SRes(@SDesignerCrossTab), TReportCrossTabItem);
  AddInsertButton(Bar, 'chart', SRes(@SDesignerChart), TReportChartItem);
  AddInsertButton(Bar, 'file-template', SRes(@SDesignerForm), TReportFormItem);

  var Bands := Bar.AddDropdown(SRes(@SDesignerBand));
  for var Kind := Low(TReportBandKind) to High(TReportBandKind) do
    AddBandChoice(Bands, BandCaption(Kind), Kind);
  Bar.AddSeparator;

  Bar.AddButton('align-left', procedure begin AlignSelected(True, -1); end).Hint := SRes(@SDesignerAlignLeft);
  Bar.AddButton('align-center-h', procedure begin AlignSelected(True, 0); end).Hint := SRes(@SDesignerAlignCenter);
  Bar.AddButton('align-right', procedure begin AlignSelected(True, 1); end).Hint := SRes(@SDesignerAlignRight);
  Bar.AddButton('align-top', procedure begin AlignSelected(False, -1); end).Hint := SRes(@SDesignerAlignTop);
  Bar.AddButton('align-bottom', procedure begin AlignSelected(False, 1); end).Hint := SRes(@SDesignerAlignBottom);
  Bar.AddButton('same-width', procedure begin SameSize(True); end).Hint := SRes(@SDesignerSameWidth);
  Bar.AddButton('same-height', procedure begin SameSize(False); end).Hint := SRes(@SDesignerSameHeight);
  Bar.AddSeparator;
  Bar.AddButton('zoom-out', procedure begin FSurface.Zoom := FSurface.Zoom / 1.25; end).Hint := SRes(@SDesignerZoomOut);
  Bar.AddButton('zoom-in', procedure begin FSurface.Zoom := FSurface.Zoom * 1.25; end).Hint := SRes(@SDesignerZoomIn);
  Bar.AddSeparator;
  Bar.AddButton('check', CheckTemplate).Hint := SRes(@SDesignerValidate);
  Bar.AddButton('eye', PreviewTemplate).Hint := SRes(@SDesignerPreview);
end;

procedure TReportDesignerForm.AddTableChoice(AMenu: TMenuItem; const AText, AIcon: string; const ACommand: TProc);
begin
  AMenu.AddItem(AText, procedure(ASender: TObject) begin ACommand(); end, '', AIcon);
end;

procedure TReportDesignerForm.MenuPopup(ASender: TObject);
begin
  FTableMenu.Enabled := (FSurface.SelectedCells <> nil) or
    (FSurface.SelectedTable <> nil) and (FSurface.Selected[0] is TReportTableRow);
end;

procedure TReportDesignerForm.BuildMenu;
begin
  FMenu := TPopupMenu.Create(Self);
  FMenu.AddItem(SRes(@SDesignerEdit), procedure(ASender: TObject) begin EditSelected; end);
  FTableMenu := FMenu.AddItem(SRes(@SDesignerTable), nil, '', 'table');
  AddTableChoice(FTableMenu, SRes(@SDesignerMerge), 'table-merge', MergeSelected);
  AddTableChoice(FTableMenu, SRes(@SDesignerSplit), 'table-unmerge', SplitSelected);
  AddTableChoice(FTableMenu, SRes(@SDesignerMergeSame), '', ToggleMergeSame);
  FTableMenu.AddSeparator;
  AddTableChoice(FTableMenu, SRes(@SDesignerRowAbove), 'table-row-above', procedure begin InsertTableRow(False); end);
  AddTableChoice(FTableMenu, SRes(@SDesignerRowBelow), 'table-row-below', procedure begin InsertTableRow(True); end);
  AddTableChoice(FTableMenu, SRes(@SDesignerRowDelete), 'table-row-delete', DeleteTableRow);
  FTableMenu.AddSeparator;
  AddTableChoice(FTableMenu, SRes(@SDesignerColumnLeft), 'table-column-left', procedure begin InsertTableColumn(False); end);
  AddTableChoice(FTableMenu, SRes(@SDesignerColumnRight), 'table-column-right', procedure begin InsertTableColumn(True); end);
  AddTableChoice(FTableMenu, SRes(@SDesignerColumnDelete), 'table-column-delete', DeleteTableColumn);
  FTableMenu.AddSeparator;
  AddTableChoice(FTableMenu, SRes(@SDesignerRowSelect), '', SelectTableRow);
  AddTableChoice(FTableMenu, SRes(@SDesignerRowHeader), '', procedure begin SetRowKind(rkHeader); end);
  AddTableChoice(FTableMenu, SRes(@SDesignerRowData), '', procedure begin SetRowKind(rkData); end);
  AddTableChoice(FTableMenu, SRes(@SDesignerRowFooter), '', procedure begin SetRowKind(rkFooter); end);
  FMenu.OnPopup := MenuPopup;
  FMenu.AddSeparator;
  FMenu.AddItem(SRes(@SDesignerCut), procedure(ASender: TObject) begin CutSelected; end, 'Ctrl+X', 'cut');
  FMenu.AddItem(SRes(@SDesignerCopy), procedure(ASender: TObject) begin CopySelected; end, 'Ctrl+C', 'copy');
  FMenu.AddItem(SRes(@SDesignerPaste), procedure(ASender: TObject) begin Paste; end, 'Ctrl+V', 'paste');
  FMenu.AddItem(SRes(@SDesignerDelete), procedure(ASender: TObject) begin DeleteSelected; end, 'Del', 'trash');
  FMenu.AddSeparator;
  FMenu.AddItem(SRes(@SDesignerSelectAll), procedure(ASender: TObject) begin SelectAll; end, 'Ctrl+A');
end;

procedure TReportDesignerForm.SurfaceMenu(ASender: TObject; AMousePos: TPoint; var AHandled: Boolean);
begin
  AHandled := True;
  { from the keyboard: at the surface's corner }
  if AMousePos.X < 0 then
    AMousePos := Point(ScaleValue(20), ScaleValue(20));
  var ScreenPoint := FSurface.ClientToScreen(AMousePos);
  FMenu.Popup(ScreenPoint.X, ScreenPoint.Y);
end;

procedure TReportDesignerForm.ShowProblem(const AText: string);
begin
  if Assigned(FOnMessage) then
    FOnMessage(Self, AText, True)
  else
    TMessageDialog.Error(AText);
end;

procedure TReportDesignerForm.LoadData;
begin
  FreeAndNil(FData);
  if Assigned(FLoader) then
    try
      FData := FLoader(FDocument);
      Exit;
    except
      { a database that is not there: the template's own sample still is }
      on Error: Exception do
        FreeAndNil(FData);
    end;
  FData := TReportData.Create;
  if FDocument.SampleData <> nil then
    FData.AddJson(FDocument.SampleData);
end;

procedure TReportDesignerForm.Open(const ATemplate: string; const ALoader: TReportDataLoader);
begin
  FLoader := ALoader;
  if Trim(ATemplate) = '' then
  begin
    FDocument.Clear;
    FDocument.AddBand(rbPageHeader).Height := 15;
    FDocument.AddBand(rbData).Height := 8;
    FDocument.AddBand(rbPageFooter).Height := 10;
    LoadData;
    if FData.Tables.Count > 0 then
      FDocument.Bands[1].Table := FData.Tables[0].Caption;
  end
  else
  begin
    var Issues := TReportIssues.Create;
    try
      { what it can read it shows; the rest is said }
      FDocument.LoadFromText(ATemplate, Issues);
      if Issues.HasErrors then
        ShowProblem(Issues.ToText);
    finally
      Issues.Free;
    end;
    LoadData;
  end;

  FCurrent := FDocument.ToText;
  FOpened := FCurrent;
  FUndo.Clear;
  FRedo.Clear;
  FSurface.Document := FDocument;
  FSurface.DocumentChanged;
  FillFields;
  FillStructure;
  FSurface.Select(FDocument);
end;

function TReportDesignerForm.TemplateText: string;
begin
  Result := FDocument.ToText;
end;

function TReportDesignerForm.Changed: Boolean;
begin
  Result := FCurrent <> FOpened;
end;

procedure TReportDesignerForm.FillFields;
begin
  FillFieldTree(FFields, FDocument, FData);
end;

procedure TReportDesignerForm.FillStructure;

  procedure AddBandNode(AParent: TTreeNode; ABand: TReportBand);
  begin
    var Node := AParent.AddChild(BandText(ABand));
    Node.Data := ABand;
    for var Item in ABand.Items do
    begin
      var ItemText := if Item.Name <> '' then Item.Name else Item.TypeName;
      var ItemNode := Node.AddChild(ItemText);
      ItemNode.Data := Item;
      if Item is TReportTableItem then
        for var Row in TReportTableItem(Item).Rows do
          ItemNode.AddChild(RowText(Row)).Data := Row;
    end;
    for var Child in ABand.Bands do
      AddBandNode(Node, Child);
    Node.Expanded := True;
  end;

begin
  FFilling := True;
  try
    FStructure.Clear;
    var Root := FStructure.AddNode(SRes(@SDesignerReport));
    Root.Data := FDocument;
    for var Band in FDocument.Bands do
      AddBandNode(Root, Band);
    Root.Expanded := True;
    FStructure.BuildFlatList;
  finally
    FFilling := False;
  end;
end;

procedure TReportDesignerForm.StructureSelected(ANode: TTreeNode);
begin
  if not FFilling and (ANode <> nil) and (ANode.Data is TReportElement) then
    FSurface.Select(TReportElement(ANode.Data));
end;

procedure TReportDesignerForm.SurfaceSelect(ASender: TObject);
begin
  if FSurface.Selected.Count = 0 then
    FInspector.Component := FDocument
  else if FSurface.Selected.Count = 1 then
    FInspector.Component := FSurface.Selected[0]
  else
  begin
    var Objects: TArray<TObject>;
    for var Element in FSurface.Selected do
      Objects := Objects + [Element];
    FInspector.SetObjects(Objects);
  end;
end;

procedure TReportDesignerForm.Commit;
begin
  var Text := FDocument.ToText;
  if Text = FCurrent then
    Exit;
  FUndo.Add(FCurrent);
  if FUndo.Count > 200 then
    FUndo.Delete(0);
  FRedo.Clear;
  FCurrent := Text;
  FillStructure;
  Changing;
end;

procedure TReportDesignerForm.SurfaceModified(ASender: TObject);
begin
  Commit;
  FInspector.Invalidate;
end;

procedure TReportDesignerForm.SurfaceInserted(ASender: TObject);
begin
  Commit;
  if FSurface.Selected[0] is TReportTextItem then
    EditSelected;
end;

procedure TReportDesignerForm.InspectorChanged(ASender: TObject);
begin
  FSurface.DocumentChanged;
  Commit;
end;

{ the document read again: every element is a new object, chosen again by where it stood }
procedure TReportDesignerForm.Restore(const AText: string);
type
  TPlace = record
    Band, Item: Integer;
    { of a table; -1: the table itself, the row itself }
    Row, Column: Integer;
  end;
begin
  var Places: TArray<TPlace>;
  var Table := FSurface.SelectedTable;
  for var Element in FSurface.Selected do
  begin
    var Number := 0;
    FDocument.VisitBands(
      procedure(ABand: TReportBand)
      begin
        var Place: TPlace;
        Place.Band := Number;
        Place.Item := -1;
        Place.Row := -1;
        Place.Column := -1;
        if Element is TReportItem then
          Place.Item := ABand.Items.IndexOf(TReportItem(Element))
        else if Table <> nil then
        begin
          Place.Item := ABand.Items.IndexOf(Table);
          var Cell: TReportCellPlace;
          if Element is TReportTableRow then
            Place.Row := Table.Rows.IndexOf(TReportTableRow(Element))
          else if (Element is TReportTableCell) and Table.PlaceOf(TReportTableCell(Element), Cell) then
          begin
            Place.Row := Cell.Row;
            Place.Column := Cell.Column;
          end;
        end;
        if (Element = ABand) or (Place.Item >= 0) then
          Places := Places + [Place];
        Inc(Number);
      end);
  end;

  FInspector.Component := nil;
  FSurface.ClearSelection;
  FFilling := True;
  FStructure.Clear;
  FFilling := False;
  FDocument.LoadFromText(AText);
  FCurrent := AText;
  FSurface.DocumentChanged;
  FillStructure;

  var Position := 0;
  FDocument.VisitBands(
    procedure(ABand: TReportBand)
    begin
      for var Place in Places do
        if Place.Band = Position then
        begin
          if Place.Item < 0 then
            FSurface.Selected.Add(ABand)
          else if Place.Item < ABand.Items.Count then
          begin
            var Item := ABand.Items[Place.Item];
            var Found: TReportElement := Item;
            if (Place.Row >= 0) and (Item is TReportTableItem) then
              if (Place.Column < 0) and (Place.Row < TReportTableItem(Item).Rows.Count) then
                Found := TReportTableItem(Item).Rows[Place.Row]
              else
                for var Cell in TReportTableItem(Item).Places do
                  { a merged one by any of its places }
                  if (Place.Row >= Cell.Row) and (Place.Row < Cell.Row + Cell.RowSpan) and (Place.Column >= Cell.Column)
                    and (Place.Column < Cell.Column + Cell.ColumnSpan) then
                    Found := Cell.Cell;
            { the table itself does not go with its cells }
            if (FSurface.Selected.Count = 0) or (Found.ClassType = FSurface.Selected[0].ClassType) or
              (Found is TReportItem) and (FSurface.Selected[0] is TReportItem) then
              FSurface.Selected.Add(Found);
          end;
        end;
      Inc(Position);
    end);
  if FSurface.Selected.Count = 0 then
    FSurface.Selected.Add(FDocument);
  SurfaceSelect(nil);
  FSurface.Invalidate;
  Changing;
end;

procedure TReportDesignerForm.Undo;
begin
  if FUndo.Count = 0 then
    Exit;
  FRedo.Add(FCurrent);
  var Text := FUndo.Last;
  FUndo.Delete(FUndo.Count - 1);
  Restore(Text);
end;

procedure TReportDesignerForm.Redo;
begin
  if FRedo.Count = 0 then
    Exit;
  FUndo.Add(FCurrent);
  var Text := FRedo.Last;
  FRedo.Delete(FRedo.Count - 1);
  Restore(Text);
end;

const
  { on the clipboard: a document of one band with the items }
  ClipboardMark = '"reportItems"';

function TReportDesignerForm.SelectedText: string;
begin
  Result := '';
  var Items := FSurface.SelectedItems;
  if Length(Items) = 0 then
    Exit;

  var Root := TJsonObject.Create;
  try
    var Target := Root.A['reportItems'];
    for var Item in Items do
      Item.SaveToJson(Target.AddObject);
    Result := Root.ToJSON;
  finally
    Root.Free;
  end;
end;

procedure TReportDesignerForm.CopySelected;
begin
  var Text := SelectedText;
  if Text <> '' then
    Clipboard.AsText := Text;
end;

procedure TReportDesignerForm.CutSelected;
begin
  CopySelected;
  if Length(FSurface.SelectedItems) > 0 then
    DeleteSelected;
end;

procedure TReportDesignerForm.Paste;
begin
  PasteText(Clipboard.AsText);
end;

procedure TReportDesignerForm.PasteText(const AText: string);
begin
  var Band := FSurface.CurrentBand;
  if (Pos(ClipboardMark, AText) = 0) or (Band = nil) then
    Exit;

  { through a band that is no part of the document: the items' own reading, and what is no item is dropped }
  var Root: TJsonBaseObject := nil;
  try
    Root := TJsonBaseObject.Parse(AText);
  except
    { a text of someone else's that only looks like it }
    on Error: EJsonException do
      Exit;
  end;
  var Carrier := TReportBand.Create;
  var Issues := TReportIssues.Create;
  try
    if not (Root is TJsonObject) then
      Exit;
    var Wrapped := TJsonObject.Create;
    try
      Wrapped.A['items'].Assign(TJsonObject(Root).A['reportItems']);
      Carrier.LoadFromJson(Wrapped, '', Issues);
    finally
      Wrapped.Free;
    end;

    FSurface.Selected.Clear;
    while Carrier.Items.Count > 0 do
    begin
      var Item := Carrier.Items.Extract(Carrier.Items[0]);
      Item.Name := FDocument.UniqueName(Item.TypeName);
      { beside the one it was copied from }
      for var Other in Band.Items do
        if SameValue(Other.Left, Item.Left, 0.01) and SameValue(Other.Top, Item.Top, 0.01) then
        begin
          Item.Left := Item.Left + FSurface.Grid * 2;
          Item.Top := Item.Top + FSurface.Grid * 2;
        end;
      Band.Items.Add(Item);
      FSurface.Selected.Add(Item);
    end;
  finally
    Issues.Free;
    Carrier.Free;
    Root.Free;
  end;
  FSurface.DocumentChanged;
  SurfaceSelect(nil);
  Commit;
end;

procedure TReportDesignerForm.DeleteSelected;
begin
  if FSurface.Selected.Count = 0 then
    Exit;

  if FSurface.SelectedCells <> nil then
  begin
    { what a cell says; the row or the column goes by the menu }
    for var Cell in FSurface.SelectedCells do
      Cell.Text := '';
    FSurface.DocumentChanged;
    SurfaceModified(nil);
    Exit;
  end;
  if FSurface.Selected[0] is TReportTableRow then
  begin
    DeleteTableRow;
    Exit;
  end;

  var Doomed := FSurface.Selected.ToArray;
  if Doomed[0] = FDocument then
    Exit;
  FInspector.Component := nil;
  FSurface.ClearSelection;
  FFilling := True;
  FStructure.Clear;
  FFilling := False;

  for var Element in Doomed do
  begin
    if Element is TReportBand then
    begin
      var Band := TReportBand(Element);
      if Band.Parent <> nil then
        Band.Parent.Bands.Remove(Band)
      else
        FDocument.Bands.Remove(Band);
      Continue;
    end;
    { the item's band, found before it goes }
    var Owner: TReportBand := nil;
    FDocument.VisitBands(
      procedure(ABand: TReportBand)
      begin
        if ABand.Items.IndexOf(TReportItem(Element)) >= 0 then
          Owner := ABand;
      end);
    if Owner <> nil then
      Owner.Items.Remove(TReportItem(Element));
  end;

  FSurface.DocumentChanged;
  FSurface.Select(FDocument);
  FillStructure;
  Commit;
end;

procedure TReportDesignerForm.SelectAll;
begin
  FSurface.Selected.Clear;
  FDocument.VisitBands(
    procedure(ABand: TReportBand)
    begin
      for var Item in ABand.Items do
        FSurface.Selected.Add(Item);
    end);
  FSurface.Invalidate;
  SurfaceSelect(nil);
end;

procedure TReportDesignerForm.AlignSelected(AHorizontal: Boolean; ASide: Integer);
begin
  var Items := FSurface.SelectedItems;
  if Length(Items) < 2 then
    Exit;
  var Model := Items[0];
  for var I := 1 to High(Items) do
    if AHorizontal then
      Items[I].Left := Max(Model.Left + (Model.Width - Items[I].Width) * (ASide + 1) / 2, 0)
    else
      Items[I].Top := Max(Model.Top + (Model.Height - Items[I].Height) * (ASide + 1) / 2, 0);
  FSurface.DocumentChanged;
  SurfaceModified(nil);
end;

procedure TReportDesignerForm.SameSize(AWidth: Boolean);
begin
  var Items := FSurface.SelectedItems;
  for var I := 1 to High(Items) do
    if AWidth then
      Items[I].Width := Items[0].Width
    else
      Items[I].Height := Items[0].Height;
  FSurface.DocumentChanged;
  SurfaceModified(nil);
end;

procedure TReportDesignerForm.AddBand(AKind: TReportBandKind);
begin
  var Current := FSurface.CurrentBand;
  { the data band the new one belongs to }
  var Holder := Current;
  while (Holder <> nil) and (Holder.Kind <> rbData) do
    Holder := Holder.Parent;
  if Holder = nil then
    for var Band in FDocument.Bands do
      if (Holder = nil) and (Band.Kind = rbData) then
        Holder := Band;

  var Added: TReportBand;
  if AKind in [rbDataHeader, rbDataFooter, rbGroupHeader, rbGroupFooter] then
  begin
    if Holder = nil then
      Exit;
    Added := Holder.AddBand(AKind);
  end
  else if (AKind = rbData) and (Current <> nil) and (Current.Kind = rbData) and (FSurface.Selected[0] = Current) then
    { on a data band: the rows under each of its rows }
    Added := Current.AddBand(AKind)
  else
    Added := FDocument.AddBand(AKind);

  if AKind = rbData then
  begin
    { a table under the holder's, else the first }
    for var Table in FData.Tables do
      if (Added.Table = '') and ((Added.Parent = nil) or (Table.Parent <> nil) and
        (Table.Parent = FData.FindTable(Added.Parent.Table))) then
        Added.Table := Table.Caption;
  end
  else if AKind = rbGroupHeader then
  begin
    var Table := FData.FindTable(Holder.Table);
    if (Table <> nil) and (Table.Columns.Count > 0) then
      Added.Expression := FieldExpression(Table.Columns[0]);
  end;
  if AKind = rbBackground then
    Added.Height := 100;
  Added.Name := FDocument.UniqueName('band');

  FSurface.DocumentChanged;
  FSurface.Select(Added);
  Commit;
end;

procedure TReportDesignerForm.AddField(const AField: string);
begin
  var Band := FSurface.CurrentBand;
  if Band = nil then
    Exit;

  { of a chart: its places first, then its values }
  if (FSurface.Selected.Count = 1) and (FSurface.Selected[0] is TReportChartItem) then
  begin
    var Chart := TReportChartItem(FSurface.Selected[0]);
    if Chart.Category = '' then
      Chart.Category := AField
    else
      Chart.Values.Add(AField);
    FSurface.DocumentChanged;
    FSurface.Select(Chart);
    Commit;
    Exit;
  end;

  { after the last one of the row }
  var Place: Double := 0;
  for var Item in Band.Items do
    Place := Max(Place, Item.Left + Item.Width);
  var Added := TReportTextItem(Band.AddItem(TReportTextItem));
  if Place + Added.Width > FDocument.ContentWidth then
    Place := 0;
  Added.Name := FDocument.UniqueName('text');
  Added.Left := Place;
  Added.Text := '[' + AField + ']';
  Added.Height := Min(Added.Height, Max(Band.Height, 1));
  FSurface.DocumentChanged;
  FSurface.Select(Added);
  Commit;
end;

procedure TReportDesignerForm.AddFieldTable(const ATable: string; const AFields: TArray<string>);
begin
  var Source := FData.FindTable(ATable);
  var Band := FSurface.CurrentBand;
  if (Source = nil) or (AFields = nil) then
    Exit;
  { not on the rows of the same table: once, after them }
  while (Band <> nil) and (Band.Parent <> nil) do
    Band := Band.Parent;
  if (Band = nil) or not (Band.Kind in [rbTitle, rbSummary]) and not ((Band.Kind = rbData) and
    (Source.Parent <> nil) and (Source.Parent = FData.FindTable(Band.Table))) then
  begin
    Band := nil;
    for var Candidate in FDocument.Bands do
      if Candidate.Kind = rbSummary then
        Band := Candidate;
    if Band = nil then
    begin
      Band := FDocument.AddBand(rbSummary);
      Band.Name := FDocument.UniqueName('band');
      Band.Height := 0;
    end;
  end;

  var Numbers: TArray<Boolean>;
  for var Field in AFields do
  begin
    var Column := Source.ColumnOf(Field.Trim(['{', '}']));
    var AllNumbers := False;
    if Column >= 0 then
      for var I := 0 to Min(Source.RowCount, 50) - 1 do
        if not ReportValueIsNull(Source[I, Column]) then
        begin
          AllNumbers := VarIsNumeric(Source[I, Column]) and (VarType(Source[I, Column]) <> varBoolean);
          if not AllNumbers then
            Break;
        end;
    Numbers := Numbers + [AllNumbers];
  end;

  var Place: Double := 0;
  for var Item in Band.Items do
    Place := Max(Place, Item.Top + Item.Height);
  var Table := TReportTableItem(Band.AddItem(TReportTableItem));
  Table.Name := FDocument.UniqueName('table');
  Table.Top := Place;
  Table.Width := FDocument.ContentWidth;
  Table.SetFields(ATable, AFields, Numbers);
  Band.Height := Max(Band.Height, Table.Top + Table.Height);
  FSurface.DocumentChanged;
  FSurface.Select(Table);
  Commit;
end;

procedure TReportDesignerForm.FieldChosen(ANode: TTreeNode);
begin
  if ANode.Data is TFieldName then
  begin
    var Field := TFieldName(ANode.Data).Text;
    var Cells := FSurface.SelectedCells;
    if Length(Cells) <> 1 then
      AddField(Field)
    else
    begin
      Cells[0].Text := '[' + Field + ']';
      TableChanged(Cells[0]);
    end;
    Exit;
  end;

  { a table's own node: which of its fields }
  if (ANode.Parent <> nil) or (FData.FindTable(ANode.Text) = nil) then
    Exit;
  var Dialog := TReportFieldsDialog.CreateNew(Self);
  try
    Dialog.Fill(FData.FindTable(ANode.Text));
    if Dialog.ShowModal = mrOk then
      AddFieldTable(ANode.Text, Dialog.Chosen);
  finally
    Dialog.Free;
  end;
end;

{$REGION 'the table'}
procedure TReportDesignerForm.TableChanged(ASelect: TReportElement);
begin
  FSurface.DocumentChanged;
  FSurface.Select(ASelect);
  Commit;
end;

procedure TReportDesignerForm.MergeSelected;
begin
  var Table := FSurface.SelectedTable;
  var Cells := FSurface.SelectedCells;
  if Length(Cells) < 2 then
    Exit;
  { cells of the table go: nothing may hold them }
  FInspector.Component := nil;
  FSurface.ClearSelection;
  var Merged := Cells[0];
  for var I := 1 to High(Cells) do
  begin
    var Ignored: TReportCellPlace;
    { gone already with an earlier rectangle }
    if (Merged <> nil) and Table.PlaceOf(Cells[I], Ignored) then
      Merged := Table.MergeCells(Merged, Cells[I]);
  end;
  TableChanged(if Merged <> nil then TReportElement(Merged) else Table);
end;

procedure TReportDesignerForm.SplitSelected;
begin
  var Table := FSurface.SelectedTable;
  var Cells := FSurface.SelectedCells;
  if Cells = nil then
    Exit;
  for var Cell in Cells do
    Table.SplitCell(Cell);
  TableChanged(Cells[0]);
end;

{ the rows and the columns the selection covers }
function SelectedSpan(ASurface: TReportSurface; out ASpan: TReportCellPlace): Boolean;
begin
  Result := False;
  ASpan := Default(TReportCellPlace);
  var Table := ASurface.SelectedTable;
  if Table = nil then
    Exit;
  if ASurface.Selected[0] is TReportTableRow then
  begin
    ASpan.Row := Table.Rows.IndexOf(TReportTableRow(ASurface.Selected[0]));
    ASpan.RowSpan := 1;
    ASpan.ColumnSpan := Table.Columns.Count;
    Exit(True);
  end;

  for var Cell in ASurface.SelectedCells do
  begin
    var Place: TReportCellPlace;
    if not Table.PlaceOf(Cell, Place) then
      Continue;
    if not Result then
      ASpan := Place
    else
    begin
      var Bottom := Max(ASpan.Row + ASpan.RowSpan, Place.Row + Place.RowSpan);
      var Right := Max(ASpan.Column + ASpan.ColumnSpan, Place.Column + Place.ColumnSpan);
      ASpan.Row := Min(ASpan.Row, Place.Row);
      ASpan.Column := Min(ASpan.Column, Place.Column);
      ASpan.RowSpan := Bottom - ASpan.Row;
      ASpan.ColumnSpan := Right - ASpan.Column;
    end;
    Result := True;
  end;
end;

procedure TReportDesignerForm.InsertTableRow(ABelow: Boolean);
begin
  var Span: TReportCellPlace;
  if not SelectedSpan(FSurface, Span) then
    Exit;
  var Table := FSurface.SelectedTable;
  var Kind := Table.Rows[Span.Row].Kind;
  var Position := if ABelow then Span.Row + Span.RowSpan else Span.Row;
  Table.InsertRow(Position);
  { of the kind of the row it was asked at, not of the next one's }
  Table.Rows[Position].Kind := Kind;
  TableChanged(FSurface.Selected[0]);
end;

procedure TReportDesignerForm.InsertTableColumn(ARight: Boolean);
begin
  var Span: TReportCellPlace;
  if not SelectedSpan(FSurface, Span) then
    Exit;
  FSurface.SelectedTable.InsertColumn(if ARight then Span.Column + Span.ColumnSpan else Span.Column);
  TableChanged(FSurface.Selected[0]);
end;

procedure TReportDesignerForm.DeleteTableRow;
begin
  var Span: TReportCellPlace;
  if not SelectedSpan(FSurface, Span) then
    Exit;
  var Table := FSurface.SelectedTable;
  FInspector.Component := nil;
  FSurface.ClearSelection;
  for var I := 1 to Span.RowSpan do
    Table.DeleteRow(Span.Row);
  TableChanged(Table);
end;

procedure TReportDesignerForm.DeleteTableColumn;
begin
  var Span: TReportCellPlace;
  if not SelectedSpan(FSurface, Span) then
    Exit;
  var Table := FSurface.SelectedTable;
  FInspector.Component := nil;
  FSurface.ClearSelection;
  for var I := 1 to Span.ColumnSpan do
    Table.DeleteColumn(Span.Column);
  TableChanged(Table);
end;

procedure TReportDesignerForm.SetRowKind(AKind: TReportRowKind);
begin
  var Span: TReportCellPlace;
  if not SelectedSpan(FSurface, Span) then
    Exit;
  for var I := Span.Row to Span.Row + Span.RowSpan - 1 do
    FSurface.SelectedTable.Rows[I].Kind := AKind;
  TableChanged(FSurface.Selected[0]);
end;

procedure TReportDesignerForm.ToggleMergeSame;
begin
  var Cells := FSurface.SelectedCells;
  if Cells = nil then
    Exit;
  var Wanted := not Cells[0].MergeSame;
  for var Cell in Cells do
    Cell.MergeSame := Wanted;
  TableChanged(Cells[0]);
end;

procedure TReportDesignerForm.SelectTableRow;
begin
  var Span: TReportCellPlace;
  if SelectedSpan(FSurface, Span) then
    FSurface.Select(FSurface.SelectedTable.Rows[Span.Row]);
end;
{$ENDREGION}

function TReportDesignerForm.AskText(var AText: string): Boolean;
begin
  var Dialog := TReportTextDialog.CreateNew(Self);
  try
    FillFieldTree(Dialog.FFields, FDocument, FData);
    Dialog.FMemo.Text := AText.Replace(#13, '').Replace(#10, sLineBreak);
    Result := Dialog.ShowModal = mrOk;
    if Result then
      AText := Dialog.FMemo.Text.Replace(#13, '');
  finally
    Dialog.Free;
  end;
end;

procedure TReportDesignerForm.EditSelected;
begin
  var Cells := FSurface.SelectedCells;
  if Length(Cells) = 1 then
  begin
    var Text := Cells[0].Text;
    if AskText(Text) then
    begin
      Cells[0].Text := Text;
      TableChanged(Cells[0]);
    end;
    Exit;
  end;
  var Items := FSurface.SelectedItems;
  if Length(Items) <> 1 then
    Exit;

  if (Items[0] is TReportTextItem) or (Items[0] is TReportBarcodeItem) then
  begin
    var Text := if Items[0] is TReportTextItem then TReportTextItem(Items[0]).Text else
      TReportBarcodeItem(Items[0]).Text;
    if not AskText(Text) then
      Exit;
    if Items[0] is TReportTextItem then
      TReportTextItem(Items[0]).Text := Text
    else
      TReportBarcodeItem(Items[0]).Text := Text;
  end
  else if Items[0] is TReportImageItem then
  begin
    var Dialog := TOpenDialog.Create(Self);
    try
      Dialog.Filter := '*.png;*.jpg;*.jpeg;*.gif;*.bmp|*.png;*.jpg;*.jpeg;*.gif;*.bmp';
      if not Dialog.Execute then
        Exit;
      { in the template: it goes where the template goes }
      TReportImageItem(Items[0]).Data := ReportBytesToText(TFile.ReadAllBytes(Dialog.FileName));
    finally
      Dialog.Free;
    end;
  end
  else
    Exit;
  FSurface.DocumentChanged;
  SurfaceModified(nil);
end;

procedure TReportDesignerForm.SurfaceEditItem(ASender: TObject);
begin
  EditSelected;
end;

procedure TReportDesignerForm.CheckTemplate;
begin
  var Issues := TReportIssues.Create;
  try
    FDocument.Validate(Issues, if FData.Tables.Count > 0 then FData else nil);
    if Assigned(FOnMessage) then
      FOnMessage(Self, if Issues.Count = 0 then SRes(@SDesignerValid) else Issues.ToText, Issues.Count > 0)
    else if Issues.Count = 0 then
      TMessageDialog.Info(SRes(@SDesignerValid))
    else
      TMessageDialog.Warning(Issues.ToText);
  finally
    Issues.Free;
  end;
end;

procedure TReportDesignerForm.PreviewTemplate;
begin
  var Pages: TReportPages := nil;
  try
    var Engine := TReportEngine.Create(FDocument, FData);
    try
      Pages := Engine.Run;
    finally
      Engine.Free;
    end;
    if Assigned(FOnMessage) then
      FOnMessage(Self, Pages.Warnings.Text, Pages.Warnings.Count > 0)
    else if Pages.Warnings.Count > 0 then
      TMessageDialog.Warning(Pages.Warnings.Text);
    PreviewReportPages(Pages);
  except
    { the template under work may be half done: said, not raised }
    on Error: Exception do
      ShowProblem(Error.Message);
  end;
  Pages.Free;
end;

procedure TReportDesignerForm.Changing;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TReportDesignerForm.Embed(ASheet, AFields, AStructure, AProperties: TWinControl);
begin
  FHosted := True;
  FSurface.Parent := ASheet;
  FFields.Parent := AFields;
  FStructure.Parent := AStructure;
  FInspector.Parent := AProperties;
  for var Part in [TControl(FSurface), FFields, FStructure, FInspector] do
    Part.Align := alClient;
end;

function TReportDesignerForm.GetPartsVisible: Boolean;
begin
  Result := FSurface.Visible;
end;

procedure TReportDesignerForm.SetPartsVisible(AValue: Boolean);
begin
  for var Part in [TControl(FSurface), FFields, FStructure, FInspector] do
    Part.Visible := AValue;
end;

function TReportDesignerForm.CanUndo: Boolean;
begin
  Result := FUndo.Count > 0;
end;

function TReportDesignerForm.CanRedo: Boolean;
begin
  Result := FRedo.Count > 0;
end;

function TReportDesignerForm.CanLeave: Boolean;
begin
  if not Changed then
    Exit(True);
  case TMessageDialog.YesNoCancel(SRes(@SDesignerSaveChanges)) of
    mrYes: Result := Save;
    mrNo: Result := True;
  else
    Result := False;
  end;
end;

procedure TReportDesignerForm.LoadFile(const AFileName: string);
begin
  var Full := ExpandFileName(AFileName);
  var Text := TFile.ReadAllText(Full, TEncoding.UTF8);
  FDocument.BaseFolder := ExtractFilePath(Full);
  FFileName := Full;
  Open(Text, FLoader);
  Changing;
end;

function TReportDesignerForm.Save: Boolean;
begin
  if FFileName = '' then
    Exit(SaveAs);
  Commit;
  FDocument.SaveToFile(FFileName);
  FOpened := FCurrent;
  Changing;
  Result := True;
end;

function TReportDesignerForm.SaveAs: Boolean;
begin
  var Dialog := TSaveDialog.Create(Self);
  try
    Dialog.Filter := SRes(@SDesignerFilter);
    Dialog.DefaultExt := Copy(ReportFileExtension, 2, MaxInt);
    Dialog.FileName := FFileName;
    Result := Dialog.Execute;
    if not Result then
      Exit;
    FFileName := ExpandFileName(Dialog.FileName);
    FDocument.BaseFolder := ExtractFilePath(FFileName);
    Result := Save;
  finally
    Dialog.Free;
  end;
end;

procedure TReportDesignerForm.LoadSampleData;
begin
  var Dialog := TOpenDialog.Create(Self);
  try
    Dialog.Filter := SRes(@SDesignerJsonFilter);
    if not Dialog.Execute then
      Exit;
    try
      FDocument.SetSampleData(TFile.ReadAllText(Dialog.FileName, TEncoding.UTF8));
      Commit;
      LoadData;
      FillFields;
    except
      on Error: Exception do
        ShowProblem(Error.Message);
    end;
  finally
    Dialog.Free;
  end;
end;

procedure TReportDesignerForm.OpenFile;
begin
  var Dialog := TOpenDialog.Create(Self);
  try
    Dialog.Filter := SRes(@SDesignerFilter);
    if not Dialog.Execute then
      Exit;
    try
      { read apart first: a file that is no template leaves the one on the sheet }
      var Read := TReportDocument.Create;
      try
        Read.LoadFromFile(Dialog.FileName);
        FDocument.BaseFolder := Read.BaseFolder;
        FUndo.Add(FCurrent);
        FRedo.Clear;
        Restore(Read.ToText);
        LoadData;
        FillFields;
      finally
        Read.Free;
      end;
    except
      on Error: Exception do
        ShowProblem(Error.Message);
    end;
  finally
    Dialog.Free;
  end;
end;

procedure TReportDesignerForm.SaveFile;
begin
  var Dialog := TSaveDialog.Create(Self);
  try
    Dialog.Filter := SRes(@SDesignerFilter);
    Dialog.DefaultExt := Copy(ReportFileExtension, 2, MaxInt);
    if Dialog.Execute then
      FDocument.SaveToFile(Dialog.FileName);
  finally
    Dialog.Free;
  end;
end;

procedure TReportDesignerForm.FormKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  HandleKey(AKey, AShift);
end;

procedure TReportDesignerForm.HandleKey(var AKey: Word; AShift: TShiftState);
begin
  { the keys of the sheet; an edit box of the inspector keeps its own }
  if not FSurface.Focused then
    Exit;
  var Handled := True;
  if AShift = [ssCtrl] then
    case AKey of
      Ord('Z'): Undo;
      Ord('Y'): Redo;
      Ord('X'): CutSelected;
      Ord('C'): CopySelected;
      Ord('V'): Paste;
      Ord('A'): SelectAll;
    else
      Handled := False;
    end
  else if (AShift = []) and (AKey = VK_DELETE) then
    DeleteSelected
  else if (AShift = []) and (AKey = VK_F2) then
    EditSelected
  else
    Handled := False;
  if Handled then
    AKey := 0;
end;
{$ENDREGION}

function EditReportTemplate(var ATemplate: string; const ALoader: TReportDataLoader; const AFolder: string): Boolean;
begin
  var Designer := TReportDesignerForm.CreateNew(nil);
  try
    Designer.FDocument.BaseFolder := AFolder;
    Designer.Open(ATemplate, ALoader);
    repeat
      Result := Designer.ShowModal = mrOk;
    until Result or not Designer.Changed or TMessageDialog.Confirm(SRes(@SDesignerDiscard));
    if Result then
      ATemplate := Designer.TemplateText;
  finally
    Designer.Free;
  end;
end;

function DesignReport(AReport: TReport): Boolean;
begin
  var Text := AReport.Template.Text;
  if (Trim(Text) = '') and (AReport.FileName <> '') then
  begin
    var Document := AReport.CreateDocument;
    try
      Text := Document.ToText;
    finally
      Document.Free;
    end;
  end;

  Result := EditReportTemplate(Text,
    function(ADocument: TReportDocument): TReportData
    begin
      Result := AReport.CreateData(ADocument);
    end, AReport.FormFolder);
  if Result then
    AReport.Template.Text := Text;
end;

var
  ReportDesignerResStrings: array[0..71] of TResStringItem;

initialization
  ReportDesignerResStrings[0].Res := @SDesignerCaption; ReportDesignerResStrings[0].Name := 'SDesignerCaption';
  ReportDesignerResStrings[1].Res := @SDesignerOpen; ReportDesignerResStrings[1].Name := 'SDesignerOpen';
  ReportDesignerResStrings[2].Res := @SDesignerSave; ReportDesignerResStrings[2].Name := 'SDesignerSave';
  ReportDesignerResStrings[3].Res := @SDesignerFilter; ReportDesignerResStrings[3].Name := 'SDesignerFilter';
  ReportDesignerResStrings[4].Res := @SDesignerUndo; ReportDesignerResStrings[4].Name := 'SDesignerUndo';
  ReportDesignerResStrings[5].Res := @SDesignerRedo; ReportDesignerResStrings[5].Name := 'SDesignerRedo';
  ReportDesignerResStrings[6].Res := @SDesignerCut; ReportDesignerResStrings[6].Name := 'SDesignerCut';
  ReportDesignerResStrings[7].Res := @SDesignerCopy; ReportDesignerResStrings[7].Name := 'SDesignerCopy';
  ReportDesignerResStrings[8].Res := @SDesignerPaste; ReportDesignerResStrings[8].Name := 'SDesignerPaste';
  ReportDesignerResStrings[9].Res := @SDesignerDelete; ReportDesignerResStrings[9].Name := 'SDesignerDelete';
  ReportDesignerResStrings[10].Res := @SDesignerSelectAll; ReportDesignerResStrings[10].Name := 'SDesignerSelectAll';
  ReportDesignerResStrings[11].Res := @SDesignerPointer; ReportDesignerResStrings[11].Name := 'SDesignerPointer';
  ReportDesignerResStrings[12].Res := @SDesignerText; ReportDesignerResStrings[12].Name := 'SDesignerText';
  ReportDesignerResStrings[13].Res := @SDesignerLine; ReportDesignerResStrings[13].Name := 'SDesignerLine';
  ReportDesignerResStrings[14].Res := @SDesignerShape; ReportDesignerResStrings[14].Name := 'SDesignerShape';
  ReportDesignerResStrings[15].Res := @SDesignerImage; ReportDesignerResStrings[15].Name := 'SDesignerImage';
  ReportDesignerResStrings[16].Res := @SDesignerBarcode; ReportDesignerResStrings[16].Name := 'SDesignerBarcode';
  ReportDesignerResStrings[17].Res := @SDesignerCheck; ReportDesignerResStrings[17].Name := 'SDesignerCheck';
  ReportDesignerResStrings[18].Res := @SDesignerCrossTab; ReportDesignerResStrings[18].Name := 'SDesignerCrossTab';
  ReportDesignerResStrings[19].Res := @SDesignerBand; ReportDesignerResStrings[19].Name := 'SDesignerBand';
  ReportDesignerResStrings[20].Res := @SDesignerAlignLeft; ReportDesignerResStrings[20].Name := 'SDesignerAlignLeft';
  ReportDesignerResStrings[21].Res := @SDesignerAlignCenter; ReportDesignerResStrings[21].Name := 'SDesignerAlignCenter';
  ReportDesignerResStrings[22].Res := @SDesignerAlignRight; ReportDesignerResStrings[22].Name := 'SDesignerAlignRight';
  ReportDesignerResStrings[23].Res := @SDesignerAlignTop; ReportDesignerResStrings[23].Name := 'SDesignerAlignTop';
  ReportDesignerResStrings[24].Res := @SDesignerAlignBottom; ReportDesignerResStrings[24].Name := 'SDesignerAlignBottom';
  ReportDesignerResStrings[25].Res := @SDesignerSameWidth; ReportDesignerResStrings[25].Name := 'SDesignerSameWidth';
  ReportDesignerResStrings[26].Res := @SDesignerSameHeight; ReportDesignerResStrings[26].Name := 'SDesignerSameHeight';
  ReportDesignerResStrings[27].Res := @SDesignerZoomIn; ReportDesignerResStrings[27].Name := 'SDesignerZoomIn';
  ReportDesignerResStrings[28].Res := @SDesignerZoomOut; ReportDesignerResStrings[28].Name := 'SDesignerZoomOut';
  ReportDesignerResStrings[29].Res := @SDesignerPreview; ReportDesignerResStrings[29].Name := 'SDesignerPreview';
  ReportDesignerResStrings[30].Res := @SDesignerValidate; ReportDesignerResStrings[30].Name := 'SDesignerValidate';
  ReportDesignerResStrings[31].Res := @SDesignerValid; ReportDesignerResStrings[31].Name := 'SDesignerValid';
  ReportDesignerResStrings[32].Res := @SDesignerEdit; ReportDesignerResStrings[32].Name := 'SDesignerEdit';
  ReportDesignerResStrings[33].Res := @SDesignerData; ReportDesignerResStrings[33].Name := 'SDesignerData';
  ReportDesignerResStrings[34].Res := @SDesignerStructure; ReportDesignerResStrings[34].Name := 'SDesignerStructure';
  ReportDesignerResStrings[35].Res := @SDesignerProperties; ReportDesignerResStrings[35].Name := 'SDesignerProperties';
  ReportDesignerResStrings[36].Res := @SDesignerReport; ReportDesignerResStrings[36].Name := 'SDesignerReport';
  ReportDesignerResStrings[37].Res := @SDesignerValues; ReportDesignerResStrings[37].Name := 'SDesignerValues';
  ReportDesignerResStrings[38].Res := @SDesignerParameters; ReportDesignerResStrings[38].Name := 'SDesignerParameters';
  ReportDesignerResStrings[39].Res := @SDesignerSystem; ReportDesignerResStrings[39].Name := 'SDesignerSystem';
  ReportDesignerResStrings[40].Res := @SDesignerDiscard; ReportDesignerResStrings[40].Name := 'SDesignerDiscard';
  ReportDesignerResStrings[41].Res := @SDesignerTextCaption; ReportDesignerResStrings[41].Name := 'SDesignerTextCaption';
  ReportDesignerResStrings[42].Res := @SBandTitle; ReportDesignerResStrings[42].Name := 'SBandTitle';
  ReportDesignerResStrings[43].Res := @SBandPageHeader; ReportDesignerResStrings[43].Name := 'SBandPageHeader';
  ReportDesignerResStrings[44].Res := @SBandPageFooter; ReportDesignerResStrings[44].Name := 'SBandPageFooter';
  ReportDesignerResStrings[45].Res := @SBandData; ReportDesignerResStrings[45].Name := 'SBandData';
  ReportDesignerResStrings[46].Res := @SBandDataHeader; ReportDesignerResStrings[46].Name := 'SBandDataHeader';
  ReportDesignerResStrings[47].Res := @SBandDataFooter; ReportDesignerResStrings[47].Name := 'SBandDataFooter';
  ReportDesignerResStrings[48].Res := @SBandGroupHeader; ReportDesignerResStrings[48].Name := 'SBandGroupHeader';
  ReportDesignerResStrings[49].Res := @SBandGroupFooter; ReportDesignerResStrings[49].Name := 'SBandGroupFooter';
  ReportDesignerResStrings[50].Res := @SBandSummary; ReportDesignerResStrings[50].Name := 'SBandSummary';
  ReportDesignerResStrings[51].Res := @SBandBackground; ReportDesignerResStrings[51].Name := 'SBandBackground';
  ReportDesignerResStrings[52].Res := @SDesignerTable; ReportDesignerResStrings[52].Name := 'SDesignerTable';
  ReportDesignerResStrings[53].Res := @SDesignerMerge; ReportDesignerResStrings[53].Name := 'SDesignerMerge';
  ReportDesignerResStrings[54].Res := @SDesignerSplit; ReportDesignerResStrings[54].Name := 'SDesignerSplit';
  ReportDesignerResStrings[55].Res := @SDesignerRowAbove; ReportDesignerResStrings[55].Name := 'SDesignerRowAbove';
  ReportDesignerResStrings[56].Res := @SDesignerRowBelow; ReportDesignerResStrings[56].Name := 'SDesignerRowBelow';
  ReportDesignerResStrings[57].Res := @SDesignerRowDelete; ReportDesignerResStrings[57].Name := 'SDesignerRowDelete';
  ReportDesignerResStrings[58].Res := @SDesignerColumnLeft; ReportDesignerResStrings[58].Name := 'SDesignerColumnLeft';
  ReportDesignerResStrings[59].Res := @SDesignerColumnRight; ReportDesignerResStrings[59].Name := 'SDesignerColumnRight';
  ReportDesignerResStrings[60].Res := @SDesignerColumnDelete; ReportDesignerResStrings[60].Name := 'SDesignerColumnDelete';
  ReportDesignerResStrings[61].Res := @SDesignerRowHeader; ReportDesignerResStrings[61].Name := 'SDesignerRowHeader';
  ReportDesignerResStrings[62].Res := @SDesignerRowData; ReportDesignerResStrings[62].Name := 'SDesignerRowData';
  ReportDesignerResStrings[63].Res := @SDesignerRowFooter; ReportDesignerResStrings[63].Name := 'SDesignerRowFooter';
  ReportDesignerResStrings[64].Res := @SDesignerMergeSame; ReportDesignerResStrings[64].Name := 'SDesignerMergeSame';
  ReportDesignerResStrings[65].Res := @SDesignerRowSelect; ReportDesignerResStrings[65].Name := 'SDesignerRowSelect';
  ReportDesignerResStrings[66].Res := @SDesignerFields; ReportDesignerResStrings[66].Name := 'SDesignerFields';
  ReportDesignerResStrings[67].Res := @SDesignerChart; ReportDesignerResStrings[67].Name := 'SDesignerChart';
  ReportDesignerResStrings[68].Res := @SDesignerForm; ReportDesignerResStrings[68].Name := 'SDesignerForm';
  ReportDesignerResStrings[69].Res := @SDesignerSampleData; ReportDesignerResStrings[69].Name := 'SDesignerSampleData';
  ReportDesignerResStrings[70].Res := @SDesignerJsonFilter; ReportDesignerResStrings[70].Name := 'SDesignerJsonFilter';
  ReportDesignerResStrings[71].Res := @SDesignerSaveChanges; ReportDesignerResStrings[71].Name := 'SDesignerSaveChanges';
  RegisterLangStrings('Vcl.ReportDesigner', ReportDesignerResStrings);

finalization
  UnregisterLangStrings(ReportDesignerResStrings);

end.
