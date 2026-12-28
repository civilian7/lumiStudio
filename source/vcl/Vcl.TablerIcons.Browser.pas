unit Vcl.TablerIcons.Browser;

{ The search of the Tabler icons as one panel: the search box, the style, the size of the pictures and the width of
  their lines on top; the groups and categories (and the favorites) on the left, the pictures in the middle, and on
  the right the properties of the clicked icon: large, its title, name, category, description and tags, and the
  user's own tags and memo, which are kept in a file and searched as the rest is. Splitters between the three.
  Selecting is as in Windows' lists (click, Ctrl, Shift, dragging a rectangle); a double click or Enter activates an
  icon, the right button shows a menu for what is selected;
  Ctrl and the wheel change the size.
  TImageList's designer (Vcl.TablerIcons.Design) and the program lumiIcons are built on it. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils, System.Classes, System.Types, System.UITypes, System.Math, System.Generics.Collections,
  Vcl.Graphics, Vcl.Controls, Vcl.Panel, Vcl.Labels, Vcl.Edit, Vcl.Memo, Vcl.ComboBox, Vcl.ListBox, Vcl.RangeControls,
  Vcl.Buttons, Vcl.Splitter, Vcl.Menus,
  Vcl.TablerIcons, Vcl.TablerIcons.Tree;
{$ENDREGION}

type
  TTablerIconEvent = procedure(Sender: TObject; AIcon: TTablerIcon) of object;

  { AStep: 1 larger, -1 smaller }
  TTablerZoomEvent = procedure(Sender: TObject; AStep: Integer) of object;
  { the right button came up: the menu for what is selected, at that point of the screen }
  TTablerContextEvent = procedure(Sender: TObject; const APoint: TPoint) of object;
  { the program adds its commands, which come first; AIcons is what they work on (none: empty) }
  TTablerMenuEvent = procedure(Sender: TObject; AMenu: TPopupMenu; const AIcons: TArray<TTablerIcon>) of object;

  TTablerGrid = class(TCustomControl)
  private
    FFound: TArray<TTablerIcon>;
    FPicked: TList<TTablerIcon>;
    FScroll: TScrollBar;
    FTop: Integer;
    { the row height FTop was counted in }
    FPitch: Integer;
    FHover: Integer;
    FSize: Integer;
    FStroke: Single;
    { drawn for this size and width }
    FCache: TDictionary<TTablerIcon, TBytes>;
    FCacheSide: Integer;
    { where the button went down and where the mouse is, in the pictures' coordinates }
    FFrom: TPoint;
    FTo: TPoint;
    FDown: Boolean;
    FDragging: Boolean;
    FCollapse: Integer;
    { selected before the drag (Ctrl) }
    FBase: TList<TTablerIcon>;
    { Shift selects from here }
    FAnchor: TTablerIcon;
    FOnZoom: TTablerZoomEvent;
    FOnChange: TNotifyEvent;
    FOnClicked: TTablerIconEvent;
    FOnActivate: TTablerIconEvent;
    FOnContext: TTablerContextEvent;
    function CellSize: Integer;
    { only whole rows are shown: the height is shared out between the rows that fit }
    function VisibleRows: Integer;
    function RowHeight: Integer;
    function MaxTop: Integer;
    function Columns: Integer;
    function ContentHeight: Integer;
    function IndexAt(AX, AY: Integer): Integer;
    procedure ScrollChange(Sender: TObject);
    procedure ScrollTo(ATop: Integer);
    procedure UpdateScroll;
    procedure DrawPicture(AIcon: TTablerIcon; AX, AY, ASide: Integer; AColor: TColor);
    procedure SetSize(AValue: Integer);
    procedure SetStroke(AValue: Single);
    procedure SelectBand;
    procedure SelectAll;
    procedure SelectNone;
    { a new list starts with its first one selected: what the properties show is what a command works on }
    procedure PickFirst;
    procedure Changed;
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { AKeepPlace: the scroll position stays (the same icons, one fewer) }
    procedure Display(const AFound: TArray<TTablerIcon>; AKeepPlace: Boolean);
    function Hover: TTablerIcon;
    property Found: TArray<TTablerIcon> read FFound;
    property Picked: TList<TTablerIcon> read FPicked;
    { the side of a picture at 96 dpi }
    property Size: Integer read FSize write SetSize;
    { the width of an outline icon's lines in the 24 x 24 box }
    property Stroke: Single read FStroke write SetStroke;
    { Ctrl and the wheel }
    property OnZoom: TTablerZoomEvent read FOnZoom write FOnZoom;
    property ScrollBar: TScrollBar read FScroll write FScroll;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnClicked: TTablerIconEvent read FOnClicked write FOnClicked;
    property OnActivate: TTablerIconEvent read FOnActivate write FOnActivate;
    property OnContext: TTablerContextEvent read FOnContext write FOnContext;
  end;

  { a line across the whole browser, above and below what is between the top bar and the window's foot }
  TTablerLine = class(TCustomControl)
  protected
    procedure Paint; override;
  end;

  { one icon, large }
  TTablerPreview = class(TCustomControl)
  private
    FIcon: TTablerIcon;
    FStroke: Single;
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Display(AIcon: TTablerIcon);
    procedure SetStroke(AValue: Single);
  end;

  { the pictures and their scroll bar with a line above, at the right and below (the splitter is at the left) }
  TTablerFrame = class(TCustomControl)
  private
    FTopLine: Boolean;
    FGrid: TControl;
    FScroll: TScrollBar;
  protected
    procedure Paint; override;
    procedure Resize; override;
  public
    procedure Arrange;
  end;

  { the tags as links, on as many lines as they need }
  TTablerTags = class(TCustomControl)
  private
    FLinks: TObjectList<TLinkLabel>;
    FOnTag: TNotifyEvent;
    procedure Arrange;
  protected
    procedure Paint; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Display(const ATags: TArray<string>);
    { the Sender's Hint is what to search for }
    property OnTag: TNotifyEvent read FOnTag write FOnTag;
  end;

  TTablerBrowser = class(TPanel)
  private
    FCatalog: TTablerCatalog;
    FSearch: TEdit;
    FStyle: TComboBox;
    FSizes: TComboBox;
    FStrokes: TComboBox;
    FTree: TTablerTree;
    FGrid: TTablerGrid;
    FDetail: TPanel;
    FPreview: TTablerPreview;
    FFields: TPanel;
    FMany: TLabel;
    { the selected ones, in place of the properties when there are several }
    FManyFrame: TTablerFrame;
    FManyGrid: TTablerGrid;
    FTitle: TEdit;
    FName: TEdit;
    FCategory: TEdit;
    FDescription: TMemo;
    FStar: TButton;
    FTags: TTablerTags;
    FMyTags: TEdit;
    FMyMemo: TMemo;
    FMySave: TButton;
    { what the right end of the top bar holds, left to right }
    FHead: TPanel;
    { the icon whose tags and memo the two show }
    FMine: TTablerIcon;
    FShown: TTablerIcon;
    FOnChange: TNotifyEvent;
    FOnActivate: TTablerIconEvent;
    FOnMenu: TTablerMenuEvent;
    FMenu: TPopupMenu;
    { what the menu was made for }
    FMenuIcons: TArray<TTablerIcon>;
    procedure MineChange(Sender: TObject);
    procedure MineSave(Sender: TObject);
    function MineTags: TArray<string>;
    procedure MineKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure LoadMine(AIcon: TTablerIcon);
    procedure GridContext(Sender: TObject; const APoint: TPoint);
    procedure FavoriteClick(Sender: TObject);
    procedure MenuTagClick(Sender: TObject);
    procedure CategoryClick(Sender: TObject);
    procedure SelectAllClick(Sender: TObject);
    procedure SelectNoneClick(Sender: TObject);
    procedure Mark(const AIcons: TArray<TTablerIcon>; AFavorite: Boolean);
    procedure SizeChange(Sender: TObject);
    procedure StrokeChange(Sender: TObject);
    procedure GridZoom(Sender: TObject; AStep: Integer);
    function GetStroke: Single;
    function Search: TArray<TTablerIcon>;
    procedure Refilter(Sender: TObject);
    procedure PlaceChange(Sender: TObject);
    procedure SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure GridChange(Sender: TObject);
    procedure GridClicked(Sender: TObject; AIcon: TTablerIcon);
    procedure GridActivate(Sender: TObject; AIcon: TTablerIcon);
    procedure StarClick(Sender: TObject);
    procedure TagClick(Sender: TObject);
    procedure ShowDetail(AIcon: TTablerIcon);
    procedure ShowMany;
    procedure BuildProperties;
    procedure ShowStar;
  public
    destructor Destroy; override;
    { the width of lines chosen: what an added or copied icon gets }
    property Stroke: Single read GetStroke;
    { makes the controls; after Parent and the bounds are set }
    procedure Build(ACatalog: TTablerCatalog);
    { how many are found and picked, and the name of the one under the mouse }
    function StatusText: string;
    { its two halves: how many are found and picked, and the icon under the mouse ('' when none) }
    function CountText: string;
    function HoverText: string;
    { a program's own control at the right end of the top bar, after Build; the search box gives up the room }
    procedure AddTool(AControl: TControl; AWidth: Integer);
    procedure ClearPicked;
    { writes the tags and the memo being typed, if they changed; before the window goes }
    procedure Flush;
    { the picked ones, or the clicked one when none is picked }
    function Chosen: TArray<TTablerIcon>;
    property SearchBox: TEdit read FSearch;
    property Grid: TTablerGrid read FGrid;
    { the pictures picked, the search or the mouse's icon changed }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { a double click, or Enter in the search box (the first found) }
    property OnActivate: TTablerIconEvent read FOnActivate write FOnActivate;
    property OnMenu: TTablerMenuEvent read FOnMenu write FOnMenu;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang, Vcl.ButtonTypes, Vcl.Themes, Vcl.TablerIcons.Paint;
{$ENDREGION}

resourcestring
  SSearchHint = '단어, #태그, -빼기 (예: 저장, #삭제, 화살표 -원)';
  SStyleAll = '모든 모양';
  SStyleOutline = '선';
  SStyleFilled = '채움';
  SAllCategories = '전체';
  SFavorites = '즐겨찾기';
  SFound = '%d개';
  SPicked = '%d개 고름';
  SAddFavorite = '☆ 즐겨찾기';
  SInFavorites = '★ 즐겨찾기';
  SSizeItem = '크기 %d';
  SStrokeItem = '굵기 %s';
  SMenuFavoriteAdd = '즐겨찾기에 넣기';
  SMenuFavoriteRemove = '즐겨찾기에서 빼기';
  SMenuTags = '태그로 찾기';
  SMenuCategory = '같은 분류 보기';
  SMenuSelectAll = '모두 선택';
  SMenuSelectNone = '선택 해제';
  SProperties = '속성';
  STitleRow = '제목';
  SNameRow = '이름';
  SCategoryRow = '분류';
  SDescriptionRow = '설명';
  STagsRow = '태그';
  SManyPicked = '%d개 선택';
  SMyTagsRow = '내 태그';
  SMyMemoRow = '내 메모';
  SSaveMine = '저장';
  SMyTagsHint = '쉼표로 구분';

const
  CSizes: array[0..5] of Integer = (24, 32, 40, 48, 64, 96);
  CStrokes: array[0..6] of Single = (1, 1.25, 1.5, 1.75, 2, 2.5, 3);
  CDefaultSize = 3;
  CDefaultStroke = 0;

{$REGION 'TTablerGrid'}
constructor TTablerGrid.Create(AOwner: TComponent);
begin
  inherited;
  TabStop := True;
  FPicked := TList<TTablerIcon>.Create;
  FBase := TList<TTablerIcon>.Create;
  FHover := -1;
  FSize := CSizes[CDefaultSize];
  FStroke := CStrokes[CDefaultStroke];
  FCache := TDictionary<TTablerIcon, TBytes>.Create;
  DoubleBuffered := True;
end;

destructor TTablerGrid.Destroy;
begin
  FCache.Free;
  FPicked.Free;
  FBase.Free;
  inherited;
end;

function TTablerGrid.CellSize: Integer;
begin
  Result := MulDiv(FSize + 16, CurrentPPI, 96);
end;

function TTablerGrid.VisibleRows: Integer;
begin
  Result := Max(1, ClientHeight div CellSize);
end;

function TTablerGrid.RowHeight: Integer;
begin
  Result := Max(CellSize, ClientHeight div VisibleRows);
end;

function TTablerGrid.MaxTop: Integer;
begin
  Result := Max(0, ContentHeight - VisibleRows * RowHeight);
end;

function TTablerGrid.Columns: Integer;
begin
  Result := Max(1, ClientWidth div CellSize);
end;

function TTablerGrid.ContentHeight: Integer;
begin
  Result := ((Length(FFound) + Columns - 1) div Columns) * RowHeight;
end;

procedure TTablerGrid.Display(const AFound: TArray<TTablerIcon>; AKeepPlace: Boolean);
begin
  FFound := AFound;
  FHover := -1;
  if not AKeepPlace then
    FTop := 0;
  UpdateScroll;
  Invalidate;
  Changed;
end;

procedure TTablerGrid.PickFirst;
begin
  FPicked.Clear;
  FAnchor := nil;
  if Length(FFound) > 0 then
  begin
    FPicked.Add(FFound[0]);
    FAnchor := FFound[0];
  end;
  Invalidate;
  Changed;
end;

function TTablerGrid.Hover: TTablerIcon;
begin
  Result := if (FHover >= 0) and (FHover < Length(FFound)) then FFound[FHover] else nil;
end;

procedure TTablerGrid.Changed;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTablerGrid.UpdateScroll;
begin
  if FScroll = nil then
    Exit;
  { the row at the top stays there when the rows change height }
  if (FPitch > 0) and (FPitch <> RowHeight) then
    FTop := FTop div FPitch * RowHeight;
  FPitch := RowHeight;
  var Height := ContentHeight;
  var Page := VisibleRows * RowHeight;
  FScroll.OnChange := nil;
  FScroll.Position := 0;
  FScroll.Max := Max(0, Height - 1);
  FScroll.PageSize := Min(Page, Max(1, Height));
  FScroll.SmallChange := RowHeight;
  FScroll.LargeChange := Max(RowHeight, Page - RowHeight);
  FScroll.Enabled := Height > Page;
  { no bar when there is nothing to scroll }
  FScroll.Visible := Height > Page;
  FTop := EnsureRange(FTop, 0, MaxTop);
  FScroll.Position := FTop;
  FScroll.OnChange := ScrollChange;
end;

procedure TTablerGrid.ScrollTo(ATop: Integer);
begin
  { a row at a time }
  ATop := EnsureRange((ATop + RowHeight div 2) div RowHeight * RowHeight, 0, MaxTop);
  if ATop = FTop then
    Exit;
  FTop := ATop;
  if FScroll <> nil then
    FScroll.Position := FTop;
  Invalidate;
end;

procedure TTablerGrid.ScrollChange(Sender: TObject);
begin
  ScrollTo(FScroll.Position);
end;

procedure TTablerGrid.Resize;
begin
  inherited;
  UpdateScroll;
  Invalidate;
end;

function TTablerGrid.IndexAt(AX, AY: Integer): Integer;
begin
  var Column := AX div CellSize;
  if (Column >= Columns) or (AY >= VisibleRows * RowHeight) then
    Exit(-1);
  Result := ((AY + FTop) div RowHeight) * Columns + Column;
  if Result >= Length(FFound) then
    Result := -1;
end;

procedure TTablerGrid.SetSize(AValue: Integer);
begin
  if AValue = FSize then
    Exit;
  { the icon at the top stays there }
  var First := (FTop div RowHeight) * Columns;
  FSize := AValue;
  FCache.Clear;
  FTop := (First div Columns) * RowHeight;
  FPitch := RowHeight;
  UpdateScroll;
  Invalidate;
end;

procedure TTablerGrid.SetStroke(AValue: Single);
begin
  if AValue = FStroke then
    Exit;
  FStroke := AValue;
  FCache.Clear;
  Invalidate;
end;

{ the stored picture when it serves (lines of 2, no larger than it was made), otherwise drawn now and kept }
procedure TTablerGrid.DrawPicture(AIcon: TTablerIcon; AX, AY, ASide: Integer; AColor: TColor);
begin
  if (ASide <= TablerThumbSize) and (FStroke = 2) then
  begin
    TablerDrawCoverage(Canvas, AIcon.Coverage, TablerThumbSize, AX, AY, ASide, AColor);
    Exit;
  end;
  if ASide <> FCacheSide then
  begin
    FCache.Clear;
    FCacheSide := ASide;
  end;
  var Coverage: TBytes;
  if not FCache.TryGetValue(AIcon, Coverage) then
  begin
    Coverage := TablerRender(AIcon, ASide, FStroke);
    FCache.Add(AIcon, Coverage);
  end;
  TablerDrawCoverage(Canvas, Coverage, ASide, AX, AY, ASide, AColor);
end;

procedure TTablerGrid.Paint;
begin
  Canvas.Brush.Color := Theme('bg');
  Canvas.FillRect(ClientRect);
  var Cell := CellSize;
  var Side := MulDiv(FSize, CurrentPPI, 96);
  var Row := RowHeight;
  var I := (FTop div Row) * Columns;
  while I < Length(FFound) do
  begin
    var X := (I mod Columns) * Cell;
    var Y := (I div Columns) * Row - FTop;
    { a row that would be cut off is left for the next page }
    if Y >= VisibleRows * Row then
      Break;
    Inc(Y, (Row - Cell) div 2);
    var Area := Rect(X + 2, Y + 2, X + Cell - 2, Y + Cell - 2);
    var Marked := FPicked.Contains(FFound[I]);
    if Marked or (I = FHover) then
    begin
      Canvas.Brush.Color := if Marked then Theme('accent') else Theme('button.hover');
      Canvas.FillRect(Area);
    end;
    DrawPicture(FFound[I], X + (Cell - Side) div 2, Y + (Cell - Side) div 2, Side,
      if Marked then Theme('text.inverse') else Theme('text'));
    if FFound[I].Favorite then
    begin
      { a small square in the corner }
      Canvas.Brush.Color := if Marked then Theme('text.inverse') else Theme('accent');
      var Dot := MulDiv(6, CurrentPPI, 96);
      Canvas.FillRect(Rect(Area.Right - Dot - 2, Area.Top + 2, Area.Right - 2, Area.Top + 2 + Dot));
    end;
    Inc(I);
  end;
  if FDragging then
  begin
    Canvas.Brush.Style := bsClear;
    Canvas.Pen.Color := Theme('accent');
    Canvas.Rectangle(Min(FFrom.X, FTo.X), Min(FFrom.Y, FTo.Y) - FTop, Max(FFrom.X, FTo.X) + 1,
      Max(FFrom.Y, FTo.Y) - FTop + 1);
    Canvas.Brush.Style := bsSolid;
  end;
end;

{ as in Windows' lists: a click selects that one, Ctrl adds or takes one away, Shift selects from the one clicked before,
  and dragging selects what the rectangle touches }
procedure TTablerGrid.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  { the caret leaves the box that was being typed in }
  if CanFocus then
    SetFocus;
  var Index := IndexAt(X, Y);
  if Button = mbRight then
  begin
    { on one that is not selected: it alone; on a selected one the selection stays; beside them: none }
    if Index < 0 then
      SelectNone
    else if not FPicked.Contains(FFound[Index]) then
    begin
      FPicked.Clear;
      FPicked.Add(FFound[Index]);
      FAnchor := FFound[Index];
      Invalidate;
      if Assigned(FOnClicked) then
        FOnClicked(Self, FFound[Index]);
      Changed;
    end;
    Exit;
  end;
  if Button <> mbLeft then
    Exit;
  if (ssDouble in Shift) and (Index >= 0) then
  begin
    FDown := False;
    if Assigned(FOnActivate) then
      FOnActivate(Self, FFound[Index]);
    Exit;
  end;
  FDown := True;
  FDragging := False;
  { in the pictures' own coordinates, so that it stays where it was when they scroll }
  FFrom := Point(X, Y + FTop);
  FTo := FFrom;
  FCollapse := -1;
  FBase.Clear;
  if ssCtrl in Shift then
    FBase.AddRange(FPicked.ToArray);
  if Index < 0 then
  begin
    if not (ssCtrl in Shift) and not (ssShift in Shift) then
      FPicked.Clear;
    Invalidate;
    Changed;
    Exit;
  end;
  var Icon := FFound[Index];
  var From := -1;
  if ssShift in Shift then
    for var I := 0 to High(FFound) do
      if FFound[I] = FAnchor then
      begin
        From := I;
        Break;
      end;
  if From >= 0 then
  begin
    if not (ssCtrl in Shift) then
      FPicked.Clear;
    for var I := Min(From, Index) to Max(From, Index) do
      if not FPicked.Contains(FFound[I]) then
        FPicked.Add(FFound[I]);
  end
  else
  begin
    FAnchor := Icon;
    if ssCtrl in Shift then
    begin
      if FPicked.Contains(Icon) then
        FPicked.Remove(Icon)
      else
        FPicked.Add(Icon);
    end
    else if FPicked.Contains(Icon) then
      { one of several: the others go when the button comes up without a drag }
      FCollapse := Index
    else
    begin
      FPicked.Clear;
      FPicked.Add(Icon);
    end;
  end;
  Invalidate;
  if Assigned(FOnClicked) then
    FOnClicked(Self, Icon);
  Changed;
end;

procedure TTablerGrid.SelectAll;
begin
  FPicked.Clear;
  FPicked.AddRange(FFound);
  Invalidate;
  Changed;
end;

procedure TTablerGrid.SelectNone;
begin
  FPicked.Clear;
  Invalidate;
  Changed;
end;

procedure TTablerGrid.SelectBand;
begin
  FPicked.Clear;
  FPicked.AddRange(FBase.ToArray);
  var Cell := CellSize;
  var Height := RowHeight;
  var Band := Rect(Min(FFrom.X, FTo.X), Min(FFrom.Y, FTo.Y), Max(FFrom.X, FTo.X), Max(FFrom.Y, FTo.Y));
  for var Row := Max(0, Band.Top div Height) to Band.Bottom div Height do
    for var Column := Max(0, Band.Left div Cell) to Min(Columns - 1, Band.Right div Cell) do
    begin
      var Index := Row * Columns + Column;
      var Top := Row * Height + (Height - Cell) div 2;
      { the picture's square, without the gap around it }
      if (Index >= Length(FFound)) or (Band.Right < Column * Cell + 2) or (Band.Left > (Column + 1) * Cell - 3) or
        (Band.Bottom < Top + 2) or (Band.Top > Top + Cell - 3) then
        Continue;
      if not FPicked.Contains(FFound[Index]) then
        FPicked.Add(FFound[Index]);
    end;
end;

procedure TTablerGrid.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  if FDown and (ssLeft in Shift) then
  begin
    if not FDragging and (Abs(X - FFrom.X) < 5) and (Abs(Y + FTop - FFrom.Y) < 5) then
      Exit;
    FDragging := True;
    FCollapse := -1;
    { beyond an edge: the pictures move under the rectangle }
    if Y < 0 then
      ScrollTo(FTop - RowHeight)
    else if Y > ClientHeight then
      ScrollTo(FTop + RowHeight);
    FTo := Point(EnsureRange(X, 0, ClientWidth - 1), EnsureRange(Y, 0, Min(ClientHeight, VisibleRows * RowHeight) - 1) + FTop);
    FHover := -1;
    SelectBand;
    Invalidate;
    Changed;
    Exit;
  end;
  var Index := IndexAt(X, Y);
  if Index = FHover then
    Exit;
  FHover := Index;
  Invalidate;
  Changed;
end;

procedure TTablerGrid.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  if (Button = mbRight) and Assigned(FOnContext) then
  begin
    FOnContext(Self, ClientToScreen(Point(X, Y)));
    Exit;
  end;
  if (Button <> mbLeft) or not FDown then
    Exit;
  FDown := False;
  if FDragging then
  begin
    FDragging := False;
    Invalidate;
  end
  else if (FCollapse >= 0) and (FCollapse < Length(FFound)) then
  begin
    FPicked.Clear;
    FPicked.Add(FFound[FCollapse]);
    Invalidate;
    Changed;
  end;
  FCollapse := -1;
end;

function TTablerGrid.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  if (ssCtrl in Shift) and Assigned(FOnZoom) then
  begin
    FOnZoom(Self, Sign(WheelDelta));
    Exit(True);
  end;
  ScrollTo(FTop - Sign(WheelDelta) * Max(1, Abs(WheelDelta) div WHEEL_DELTA) * RowHeight);
  Result := True;
end;
{$ENDREGION}

procedure TTablerLine.Paint;
begin
  Canvas.Brush.Color := Theme('border');
  Canvas.FillRect(ClientRect);
end;

{$REGION 'TTablerFrame'}
procedure TTablerFrame.Arrange;
begin
  if (FGrid = nil) or (FScroll = nil) then
    Exit;
  var Bar := FScroll.Width;
  var Top := Ord(FTopLine);
  FScroll.SetBounds(ClientWidth - Bar - 1, Top, Bar, Max(0, ClientHeight - Top));
  FGrid.SetBounds(0, Top, Max(0, ClientWidth - Bar - 1), Max(0, ClientHeight - Top));
end;

procedure TTablerFrame.Resize;
begin
  inherited;
  Arrange;
  Invalidate;
end;

procedure TTablerFrame.Paint;
begin
  Canvas.Brush.Color := Theme('bg');
  Canvas.FillRect(ClientRect);
  Canvas.Brush.Color := Theme('border');
  { the browser's own lines are above and below; one inside it asks for a line above itself }
  if FTopLine then
    Canvas.FillRect(Rect(0, 0, ClientWidth, 1));
  Canvas.FillRect(Rect(ClientWidth - 1, 0, ClientWidth, ClientHeight));
end;
{$ENDREGION}

{$REGION 'TTablerPreview'}
constructor TTablerPreview.Create(AOwner: TComponent);
begin
  inherited;
  FStroke := CStrokes[CDefaultStroke];
end;

procedure TTablerPreview.SetStroke(AValue: Single);
begin
  FStroke := AValue;
  Invalidate;
end;

procedure TTablerPreview.Display(AIcon: TTablerIcon);
begin
  FIcon := AIcon;
  Invalidate;
end;

procedure TTablerPreview.Paint;
begin
  Canvas.Brush.Color := Theme('bg');
  Canvas.FillRect(ClientRect);
  if FIcon = nil then
    Exit;
  var Side := Min(ClientWidth, ClientHeight);
  TablerDrawCoverage(Canvas, TablerRender(FIcon, Side, FStroke), Side, (ClientWidth - Side) div 2,
    (ClientHeight - Side) div 2, Side, Theme('text'));
end;
{$ENDREGION}

{$REGION 'TTablerTags'}
constructor TTablerTags.Create(AOwner: TComponent);
begin
  inherited;
  FLinks := TObjectList<TLinkLabel>.Create;
  { what the links paint around their words }
  Color := Theme('bg');
end;

destructor TTablerTags.Destroy;
begin
  { the links are freed by the list, before the control frees its children }
  FLinks.Free;
  inherited;
end;

procedure TTablerTags.Display(const ATags: TArray<string>);
begin
  FLinks.Clear;
  for var Tag in ATags do
  begin
    var Link := TLinkLabel.Create(nil);
    Link.Parent := Self;
    Link.Caption := '#' + Tag;
    { what the click searches for }
    Link.Hint := '#' + TablerKey(Tag);
    Link.OnClick := FOnTag;
    FLinks.Add(Link);
  end;
  Arrange;
end;

procedure TTablerTags.Arrange;
begin
  if FLinks = nil then
    Exit;
  var Left := 0;
  var Top := 0;
  var Line := MulDiv(22, CurrentPPI, 96);
  var Gap := MulDiv(10, CurrentPPI, 96);
  for var Link in FLinks do
  begin
    var Width := Round(Link.Width);
    if (Left > 0) and (Left + Width > ClientWidth) then
    begin
      Left := 0;
      Inc(Top, Line);
    end;
    Link.SetBounds(Left, Top, Width, Line);
    Inc(Left, Width + Gap);
  end;
end;

procedure TTablerTags.Resize;
begin
  inherited;
  Arrange;
  Invalidate;
end;

procedure TTablerTags.Paint;
begin
  Canvas.Brush.Color := Theme('bg');
  Canvas.FillRect(ClientRect);
end;
{$ENDREGION}

{$REGION 'TTablerBrowser'}
destructor TTablerBrowser.Destroy;
begin
  inherited;
end;

{ the panel at the right, as in a picture viewer: the icon, then a row for each thing known of it }
procedure TTablerBrowser.BuildProperties;
var
  Wide, Left: Integer;

  procedure Caption(const AText: string; ATop: Integer);
  begin
    var Text := TLabel.Create(Self);
    Text.Parent := FFields;
    Text.Caption := AText;
    Text.SetBounds(ScaleValue(10), ATop + ScaleValue(5), Left - ScaleValue(12), ScaleValue(20));
  end;

  function Field(const AText: string; ATop: Integer): TEdit;
  begin
    Caption(AText, ATop);
    Result := TEdit.Create(Self);
    Result.Parent := FFields;
    Result.ReadOnly := True;
    Result.ShowClearButton := False;
    Result.SetBounds(Left, ATop, Wide, ScaleValue(28));
    Result.Anchors := [akLeft, akTop, akRight];
  end;

begin
  var PanelWidth := ScaleValue(280);
  Left := ScaleValue(68);
  Wide := PanelWidth - Left - ScaleValue(10);

  FDetail := TPanel.Create(Self);
  FDetail.Parent := Self;
  FDetail.BevelOuter := bvNone;
  FDetail.SetBounds(Width - PanelWidth, ScaleValue(44), PanelWidth, Height - ScaleValue(44));
  FDetail.Align := alRight;

  var Split := TSplitter.Create(Self);
  Split.Parent := Self;
  Split.Kind := skVertical;
  Split.Left := FDetail.Left - ScaleValue(6);
  Split.Width := ScaleValue(6);
  Split.Align := alRight;
  Split.LinkedControl := FDetail;
  Split.MinSize := ScaleValue(220);
  Split.MaxSize := ScaleValue(480);
  Split.DeferResize := False;

  var Head := TLabel.Create(Self);
  Head.Parent := FDetail;
  Head.Caption := SRes(@SProperties);
  Head.Font.Style := [fsBold];
  Head.SetBounds(ScaleValue(10), ScaleValue(6), PanelWidth - ScaleValue(20), ScaleValue(20));

  FMany := TLabel.Create(Self);
  FMany.Parent := FDetail;
  FMany.AutoSize := False;
  FMany.Alignment := taCenter;
  FMany.SetBounds(0, ScaleValue(32), PanelWidth, ScaleValue(22));
  FMany.Anchors := [akLeft, akTop, akRight];
  FMany.Visible := False;

  FManyFrame := TTablerFrame.Create(Self);
  FManyFrame.FTopLine := True;
  FManyFrame.Parent := FDetail;
  FManyFrame.SetBounds(0, ScaleValue(58), PanelWidth, Max(0, FDetail.Height - ScaleValue(58)));
  FManyFrame.Anchors := [akLeft, akTop, akRight, akBottom];
  var ManyScroll := TScrollBar.Create(Self);
  ManyScroll.Parent := FManyFrame;
  ManyScroll.Kind := sbVertical;
  ManyScroll.Width := ScaleValue(16);
  FManyGrid := TTablerGrid.Create(Self);
  FManyGrid.Parent := FManyFrame;
  FManyGrid.ScrollBar := ManyScroll;
  FManyGrid.Size := 32;
  FManyFrame.FGrid := FManyGrid;
  FManyFrame.FScroll := ManyScroll;
  FManyFrame.Arrange;
  FManyFrame.Visible := False;

  FFields := TPanel.Create(Self);
  FFields.Parent := FDetail;
  FFields.BevelOuter := bvNone;
  FFields.SetBounds(0, ScaleValue(28), PanelWidth, FDetail.Height - ScaleValue(28));
  FFields.Anchors := [akLeft, akTop, akRight, akBottom];

  FPreview := TTablerPreview.Create(Self);
  FPreview.Parent := FFields;
  FPreview.SetBounds(0, ScaleValue(4), PanelWidth, ScaleValue(80));
  FPreview.Anchors := [akLeft, akTop, akRight];

  FStar := TButton.Create(Self);
  FStar.Parent := FFields;
  FStar.SetBounds(ScaleValue(10), ScaleValue(90), PanelWidth - ScaleValue(20), ScaleValue(28));
  FStar.Anchors := [akLeft, akTop, akRight];
  FStar.OnClick := StarClick;

  FTitle := Field(SRes(@STitleRow), ScaleValue(124));
  FName := Field(SRes(@SNameRow), ScaleValue(156));
  FCategory := Field(SRes(@SCategoryRow), ScaleValue(188));

  Caption(SRes(@SDescriptionRow), ScaleValue(220));
  FDescription := TMemo.Create(Self);
  FDescription.Parent := FFields;
  FDescription.ReadOnly := True;
  FDescription.WordWrap := True;
  FDescription.SetBounds(Left, ScaleValue(220), Wide, ScaleValue(64));
  FDescription.Anchors := [akLeft, akTop, akRight];

  Caption(SRes(@STagsRow), ScaleValue(290));
  FTags := TTablerTags.Create(Self);
  FTags.Parent := FFields;
  FTags.SetBounds(Left, ScaleValue(295), Wide, ScaleValue(66));
  FTags.Anchors := [akLeft, akTop, akRight];
  FTags.OnTag := TagClick;

  Caption(SRes(@SMyTagsRow), ScaleValue(366));
  FMyTags := TEdit.Create(Self);
  FMyTags.Parent := FFields;
  FMyTags.TextHint := SRes(@SMyTagsHint);
  FMyTags.SetBounds(Left, ScaleValue(366), Wide, ScaleValue(28));
  FMyTags.Anchors := [akLeft, akTop, akRight];
  FMyTags.OnChange := MineChange;
  FMyTags.OnKeyDown := MineKeyDown;

  Caption(SRes(@SMyMemoRow), ScaleValue(400));
  FMyMemo := TMemo.Create(Self);
  FMyMemo.Parent := FFields;
  FMyMemo.WordWrap := True;
  FMyMemo.SetBounds(Left, ScaleValue(400), Wide, Max(ScaleValue(56), FFields.Height - ScaleValue(442)));
  FMyMemo.Anchors := [akLeft, akTop, akRight, akBottom];
  FMyMemo.OnChange := MineChange;

  FMySave := TButton.Create(Self);
  FMySave.Parent := FFields;
  FMySave.Caption := SRes(@SSaveMine);
  FMySave.SetBounds(Left, ScaleValue(400) + FMyMemo.Height + ScaleValue(6), Wide, ScaleValue(30));
  FMySave.Anchors := [akLeft, akRight, akBottom];
  FMySave.Enabled := False;
  FMySave.OnClick := MineSave;
end;

procedure TTablerBrowser.Build(ACatalog: TTablerCatalog);
begin
  FCatalog := ACatalog;
  FCatalog.ReadFavorites;
  FCatalog.ReadUser;
  BevelOuter := bvNone;

  var Head := TPanel.Create(Self);
  FHead := Head;
  Head.Parent := Self;
  Head.Align := alTop;
  Head.Height := ScaleValue(44);
  Head.BevelOuter := bvNone;

  FSearch := TEdit.Create(Self);
  FSearch.Parent := Head;
  FSearch.SetBounds(ScaleValue(8), ScaleValue(8), Width - ScaleValue(346), ScaleValue(28));
  FSearch.Anchors := [akLeft, akTop, akRight];
  FSearch.TextHint := SRes(@SSearchHint);
  FSearch.SearchIcon := True;
  FSearch.OnChange := Refilter;
  FSearch.OnKeyDown := SearchKeyDown;

  FStyle := TComboBox.Create(Self);
  FStyle.Parent := Head;
  FStyle.SetBounds(Width - ScaleValue(330), ScaleValue(8), ScaleValue(120), ScaleValue(28));
  FStyle.Anchors := [akTop, akRight];
  FStyle.Items.Add(SRes(@SStyleAll));
  FStyle.Items.Add(SRes(@SStyleOutline));
  FStyle.Items.Add(SRes(@SStyleFilled));
  FStyle.ItemIndex := Ord(sfOutline);
  FStyle.OnChange := Refilter;

  FSizes := TComboBox.Create(Self);
  FSizes.Parent := Head;
  FSizes.SetBounds(Width - ScaleValue(202), ScaleValue(8), ScaleValue(94), ScaleValue(28));
  FSizes.Anchors := [akTop, akRight];
  for var Side in CSizes do
    FSizes.Items.Add(SRes(@SSizeItem, [Side]));
  FSizes.ItemIndex := CDefaultSize;
  FSizes.OnChange := SizeChange;

  FStrokes := TComboBox.Create(Self);
  FStrokes.Parent := Head;
  FStrokes.SetBounds(Width - ScaleValue(102), ScaleValue(8), ScaleValue(94), ScaleValue(28));
  FStrokes.Anchors := [akTop, akRight];
  for var Line in CStrokes do
    FStrokes.Items.Add(SRes(@SStrokeItem, [FloatToStr(Line, TFormatSettings.Invariant)]));
  FStrokes.ItemIndex := CDefaultStroke;
  FStrokes.OnChange := StrokeChange;

  var Above := TTablerLine.Create(Self);
  Above.Parent := Self;
  Above.SetBounds(0, Head.Height, Width, 1);
  Above.Align := alTop;

  var Below := TTablerLine.Create(Self);
  Below.Parent := Self;
  Below.SetBounds(0, Height - 1, Width, 1);
  Below.Align := alBottom;

  FTree := TTablerTree.Create(Self);
  FTree.Parent := Self;
  FTree.Width := ScaleValue(200);
  FTree.Align := alLeft;
  FTree.Fill(FCatalog, SRes(@SAllCategories), SRes(@SFavorites));
  FTree.OnChange := PlaceChange;

  var Split := TSplitter.Create(Self);
  Split.Parent := Self;
  Split.Kind := skVertical;
  Split.Left := FTree.Width;
  Split.Width := ScaleValue(6);
  Split.Align := alLeft;
  Split.LinkedControl := FTree;
  Split.MinSize := ScaleValue(150);
  Split.MaxSize := ScaleValue(420);
  Split.DeferResize := False;

  BuildProperties;

  var Frame := TTablerFrame.Create(Self);
  Frame.Parent := Self;
  Frame.Align := alClient;

  var Scroll := TScrollBar.Create(Self);
  Scroll.Parent := Frame;
  Scroll.Kind := sbVertical;
  Scroll.Width := ScaleValue(16);

  FGrid := TTablerGrid.Create(Self);
  FGrid.Parent := Frame;
  FGrid.ScrollBar := Scroll;
  FGrid.OnChange := GridChange;
  FGrid.OnClicked := GridClicked;
  FGrid.OnActivate := GridActivate;
  FGrid.OnContext := GridContext;
  FGrid.OnZoom := GridZoom;
  Frame.FGrid := FGrid;
  Frame.FScroll := Scroll;
  Frame.Arrange;

  Refilter(nil);
end;

function TTablerBrowser.Search: TArray<TTablerIcon>;
begin
  { one search over every place, for the numbers of the tree; then the chosen place's, in the same order }
  var All := FCatalog.Search(FSearch.Text, TTablerStyleFilter(Max(0, FStyle.ItemIndex)));
  var Marked := 0;
  for var Icon in FCatalog.Icons do
    if Icon.Favorite then
      Inc(Marked);
  FTree.Count(All, Marked);
  var Place := FTree.Current;
  var Found := TList<TTablerIcon>.Create;
  try
    for var Icon in All do
      if (not Place.Favorites or Icon.Favorite) and ((Place.Group = '') or (Icon.Group = Place.Group)) and
        ((Place.Category = '') or (Icon.CategoryTitle = Place.Category)) then
        Found.Add(Icon);
    Result := Found.ToArray;
  finally
    Found.Free;
  end;
end;

procedure TTablerBrowser.Refilter(Sender: TObject);
begin
  if FGrid = nil then
    Exit;
  FGrid.Display(Search, False);
  FGrid.PickFirst;
  ShowStar;
end;

{ the favorites are of both styles: the style goes to all }
procedure TTablerBrowser.PlaceChange(Sender: TObject);
begin
  if FTree.Current.Favorites then
    FStyle.ItemIndex := Ord(sfAll);
  Refilter(Sender);
end;

procedure TTablerBrowser.SizeChange(Sender: TObject);
begin
  FGrid.Size := CSizes[Max(0, FSizes.ItemIndex)];
end;

procedure TTablerBrowser.StrokeChange(Sender: TObject);
begin
  FGrid.Stroke := GetStroke;
  FPreview.SetStroke(GetStroke);
end;

procedure TTablerBrowser.GridZoom(Sender: TObject; AStep: Integer);
begin
  FSizes.ItemIndex := EnsureRange(FSizes.ItemIndex + AStep, 0, High(CSizes));
  SizeChange(Sender);
end;

function TTablerBrowser.GetStroke: Single;
begin
  Result := CStrokes[Max(0, FStrokes.ItemIndex)];
end;

procedure TTablerBrowser.SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key <> VK_RETURN) or (Length(FGrid.Found) = 0) then
    Exit;
  Key := 0;
  if Assigned(FOnActivate) then
    FOnActivate(Self, FGrid.Found[0]);
end;

{ several selected: how many, and their pictures }
procedure TTablerBrowser.ShowMany;
begin
  if (FFields = nil) or (FGrid = nil) then
    Exit;
  var Many := FGrid.Picked.Count > 1;
  if Many then
    Flush;
  if Many then
  begin
    FMany.Caption := SRes(@SManyPicked, [FGrid.Picked.Count]);
    FManyGrid.Stroke := FGrid.Stroke;
  end
  else if FGrid.Picked.Count = 1 then
    ShowDetail(FGrid.Picked[0]);
  FFields.Visible := not Many;
  FMany.Visible := Many;
  FManyFrame.Visible := Many;
  if Many then
  begin
    FManyFrame.Arrange;
    FManyGrid.Display(FGrid.Picked.ToArray, True);
  end;
end;

procedure TTablerBrowser.GridChange(Sender: TObject);
begin
  ShowMany;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTablerBrowser.GridClicked(Sender: TObject; AIcon: TTablerIcon);
begin
  ShowDetail(AIcon);
end;

procedure TTablerBrowser.GridActivate(Sender: TObject; AIcon: TTablerIcon);
begin
  ShowDetail(AIcon);
  if Assigned(FOnActivate) then
    FOnActivate(Self, AIcon);
end;

procedure TTablerBrowser.GridContext(Sender: TObject; const APoint: TPoint);
begin
  { kept, and filled again: a menu is not freed while its item's click runs }
  if FMenu = nil then
    FMenu := TPopupMenu.Create(Self);
  FMenu.Items.Clear;
  FMenuIcons := FGrid.Picked.ToArray;
  if Assigned(FOnMenu) then
    FOnMenu(Self, FMenu, FMenuIcons);
  if Length(FMenuIcons) > 0 then
  begin
    if FMenu.Items.Count > 0 then
      FMenu.AddSeparator;
    var All := True;
    for var Icon in FMenuIcons do
      All := All and Icon.Favorite;
    FMenu.AddItem(SRes(if All then @SMenuFavoriteRemove else @SMenuFavoriteAdd)).OnClick := FavoriteClick;
    if Length(FMenuIcons) = 1 then
    begin
      var Tags := FMenu.AddSubmenu(SRes(@SMenuTags));
      for var Tag in FMenuIcons[0].Keywords + FMenuIcons[0].UserTags do
      begin
        var Item := Tags.AddItem('#' + Tag);
        Item.Tag := Tags.Count - 1;
        Item.OnClick := MenuTagClick;
      end;
      FMenu.AddItem(SRes(@SMenuCategory)).OnClick := CategoryClick;
    end;
  end;
  if FMenu.Items.Count > 0 then
    FMenu.AddSeparator;
  var SelectAll := FMenu.AddItem(SRes(@SMenuSelectAll));
  SelectAll.OnClick := SelectAllClick;
  SelectAll.Enabled := Length(FGrid.Found) > 0;
  var SelectNone := FMenu.AddItem(SRes(@SMenuSelectNone));
  SelectNone.OnClick := SelectNoneClick;
  SelectNone.Enabled := FGrid.Picked.Count > 0;
  FMenu.Popup(APoint.X, APoint.Y);
end;

procedure TTablerBrowser.FavoriteClick(Sender: TObject);
begin
  var All := True;
  for var Icon in FMenuIcons do
    All := All and Icon.Favorite;
  Mark(FMenuIcons, not All);
end;

procedure TTablerBrowser.MenuTagClick(Sender: TObject);
begin
  var Tags := FMenuIcons[0].Keywords + FMenuIcons[0].UserTags;
  FSearch.Text := '#' + TablerKey(Tags[TMenuItem(Sender).Tag]);
end;

procedure TTablerBrowser.CategoryClick(Sender: TObject);
begin
  FSearch.Text := '';
  FTree.Choose(FMenuIcons[0].Group, FMenuIcons[0].CategoryTitle);
end;

procedure TTablerBrowser.SelectAllClick(Sender: TObject);
begin
  FGrid.SelectAll;
end;

procedure TTablerBrowser.SelectNoneClick(Sender: TObject);
begin
  FGrid.SelectNone;
end;

procedure TTablerBrowser.Mark(const AIcons: TArray<TTablerIcon>; AFavorite: Boolean);
begin
  FCatalog.Mark(AIcons, AFavorite);
  ShowStar;
  var Found := Search;
  if FTree.Current.Favorites then
  begin
    FGrid.Display(Found, True);
    { the ones no longer among them are not selected any more }
    var Kept := 0;
    for var Icon in Found do
      if FGrid.Picked.Contains(Icon) then
        Inc(Kept);
    if Kept < FGrid.Picked.Count then
      FGrid.PickFirst;
  end
  else
    FGrid.Invalidate;
end;

procedure TTablerBrowser.StarClick(Sender: TObject);
begin
  if FShown <> nil then
    Mark([FShown], not FShown.Favorite);
end;

procedure TTablerBrowser.ShowStar;
begin
  FStar.Visible := FShown <> nil;
  if FShown <> nil then
    FStar.Caption := SRes(if FShown.Favorite then @SInFavorites else @SAddFavorite);
end;

procedure TTablerBrowser.ShowDetail(AIcon: TTablerIcon);
begin
  if AIcon = FShown then
    Exit;
  Flush;
  FShown := AIcon;
  LoadMine(AIcon);
  FPreview.Display(AIcon);
  FTitle.Text := AIcon.Title;
  FName.Text := AIcon.ItemName;
  FCategory.Text := AIcon.Group + ' › ' + AIcon.CategoryTitle;
  FDescription.Text := AIcon.Description;
  FTags.Display(AIcon.Keywords);
  ShowStar;
end;

procedure TTablerBrowser.TagClick(Sender: TObject);
begin
  FSearch.Text := TLinkLabel(Sender).Hint;
end;

procedure TTablerBrowser.LoadMine(AIcon: TTablerIcon);
begin
  FMine := AIcon;
  FMyTags.Text := string.Join(', ', AIcon.UserTags);
  FMyMemo.Text := AIcon.Memo;
  MineChange(nil);
end;

procedure TTablerBrowser.AddTool(AControl: TControl; AWidth: Integer);
begin
  var Room := AWidth + ScaleValue(8);
  FSearch.Width := FSearch.Width - Room;
  for var I := 0 to FHead.ControlCount - 1 do
    if FHead.Controls[I] <> FSearch then
      FHead.Controls[I].Left := FHead.Controls[I].Left - Room;
  AControl.Parent := FHead;
  AControl.SetBounds(FHead.Width - AWidth - ScaleValue(8), ScaleValue(8), AWidth, ScaleValue(28));
  AControl.Anchors := [akTop, akRight];
end;

function TTablerBrowser.MineTags: TArray<string>;
begin
  Result := nil;
  for var Part in FMyTags.Text.Split([',', '#'], TStringSplitOptions.ExcludeEmpty) do
    if Trim(Part) <> '' then
      Result := Result + [Trim(Part)];
end;

procedure TTablerBrowser.MineChange(Sender: TObject);
begin
  if FMine <> nil then
    FMySave.Enabled := (string.Join(',', MineTags) <> string.Join(',', FMine.UserTags)) or
      (Trim(FMyMemo.Text) <> FMine.Memo);
end;

procedure TTablerBrowser.MineSave(Sender: TObject);
begin
  Flush;
  if FMine <> nil then
    LoadMine(FMine);
end;

procedure TTablerBrowser.Flush;
begin
  if FMine = nil then
    Exit;
  var Tags := MineTags;
  { a memo's lines are kept as the box gives them }
  var Memo := Trim(FMyMemo.Text);
  if (string.Join(',', Tags) <> string.Join(',', FMine.UserTags)) or (Memo <> FMine.Memo) then
    FCatalog.SetUser(FMine, Tags, Memo);
end;

procedure TTablerBrowser.MineKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key <> VK_RETURN then
    Exit;
  Key := 0;
  MineSave(nil);
end;

function TTablerBrowser.CountText: string;
begin
  Result := SRes(@SFound, [Length(FGrid.Found)]);
  if FGrid.Picked.Count > 0 then
    Result := Result + ' · ' + SRes(@SPicked, [FGrid.Picked.Count]);
end;

function TTablerBrowser.HoverText: string;
begin
  var Icon := FGrid.Hover;
  Result := if Icon <> nil then Icon.Title + ' (' + Icon.ItemName + ')' else '';
end;

function TTablerBrowser.StatusText: string;
begin
  Result := CountText;
  if HoverText <> '' then
    Result := Result + ' · ' + HoverText;
end;

procedure TTablerBrowser.ClearPicked;
begin
  FGrid.Picked.Clear;
  FGrid.Invalidate;
  GridChange(nil);
end;

function TTablerBrowser.Chosen: TArray<TTablerIcon>;
begin
  if FGrid.Picked.Count > 0 then
    Exit(FGrid.Picked.ToArray);
  if FShown <> nil then
    Exit([FShown]);
  Result := nil;
end;
{$ENDREGION}

end.
