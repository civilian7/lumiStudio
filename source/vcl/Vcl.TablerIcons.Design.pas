unit Vcl.TablerIcons.Design;

{ TImageList's editor: the list's pictures, removed and moved there; its button opens the icon explorer
  (Vcl.TablerIcons.Browser in a window of its own), and what is taken there is added as items holding their SVG
  (currentColor: drawn in the list's colour). It works on a copy: OK puts it back into the component, Cancel leaves
  the component as it was. In the design package dclvcltabler. }

interface

{$REGION 'uses'}
uses
  System.Classes, Vcl.Designer;
{$ENDREGION}

type
  { TImageList's: one verb, the editor, a double click too }
  TTablerImageListEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils, System.Types, System.UITypes, System.Math, System.Lang,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.Panel, Vcl.Labels, Vcl.Buttons, Vcl.ButtonTypes,
  Vcl.Themes, Vcl.ImgList, Vcl.RangeControls, Vcl.Svg, Vcl.Menus, Vcl.Clipbrd,
  Vcl.TablerIcons, Vcl.TablerIcons.Paint, Vcl.TablerIcons.Browser;
{$ENDREGION}

resourcestring
  SMenuAdd = '가져오기';
  SMenuCopyName = '이름 복사';
  SMenuCopySvg = 'SVG 복사';
  SVerbDesigner = 'ImageList 편집기(&D)...';
  STitle = 'ImageList 편집기 — %s';
  SAdd = '아이콘 추가...';
  SRemove = '삭제';
  SLeft = '◀';
  SRight = '▶';
  SClear = '모두 삭제';
  SOk = '확인';
  SCancel = '취소';
  SEmptyList = '「아이콘 추가」를 눌러 아이콘을 가져오세요.';
  SImageCount = '%d개';
  SPickTitle = '아이콘 탐색기';
  STake = '가져오기';
  SClose = '닫기';
  SNoDatabase = '아이콘 데이터베이스가 없습니다: %s';

var
  { read once, kept while the IDE runs }
  GCatalog: TTablerCatalog;

function Catalog: TTablerCatalog;
begin
  if GCatalog = nil then
  begin
    var Loaded := TTablerCatalog.Create;
    try
      Loaded.Load(TablerDatabaseFile);
    except
      Loaded.Free;
      raise;
    end;
    GCatalog := Loaded;
  end;
  Result := GCatalog;
end;

type
  { the list's pictures in rows, one of them selected }
  TImageGrid = class(TCustomControl)
  private
    FImages: TImageList;
    FSelected: Integer;
    { the row at the top }
    FFirst: Integer;
    FScroll: TScrollBar;
    FOnChange: TNotifyEvent;
    function CellWidth: Integer;
    function CellHeight: Integer;
    function Columns: Integer;
    function VisibleRows: Integer;
    function LastFirst: Integer;
    procedure SetFirst(AValue: Integer);
    procedure SetSelected(AValue: Integer);
    procedure ScrollChange(Sender: TObject);
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    property Images: TImageList read FImages write FImages;
    property Selected: Integer read FSelected write SetSelected;
    property ScrollBar: TScrollBar read FScroll write FScroll;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  { the icon explorer as a window: what is chosen there is taken into the list }
  TIconPickDialog = class(TForm)
  private
    FBrowser: TTablerBrowser;
    FStatus: TLabel;
    FTake: TButton;
    procedure TakeClick(Sender: TObject);
    procedure BrowserActivate(Sender: TObject; AIcon: TTablerIcon);
    procedure BrowserMenu(Sender: TObject; AMenu: TPopupMenu; const AIcons: TArray<TTablerIcon>);
    procedure CopyNameClick(Sender: TObject);
    procedure CopySvgClick(Sender: TObject);
    procedure ShowState(Sender: TObject);
  public
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;
    procedure BuildControls;
  end;

  TImageListDialog = class(TForm)
  private
    FImages: TImageList;
    FGrid: TImageGrid;
    FStatus: TLabel;
    FAdd: TButton;
    FRemove: TButton;
    FLeft: TButton;
    FRight: TButton;
    FClear: TButton;
    function MakeButton(AParent: TWinControl; const ACaption: string; ALeft, ATop, AWidth: Integer;
      AClick: TNotifyEvent): TButton;
    procedure Append(AIcon: TTablerIcon; AStroke: Single);
    procedure AddClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure MoveClick(Sender: TObject);
    procedure ClearClick(Sender: TObject);
    procedure ShowState(Sender: TObject);
  public
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;
    procedure BuildControls;
  end;

{$REGION 'TImageGrid'}
constructor TImageGrid.Create(AOwner: TComponent);
begin
  inherited;
  FSelected := -1;
  TabStop := True;
  DoubleBuffered := True;
end;

function TImageGrid.CellWidth: Integer;
begin
  Result := MulDiv(56, CurrentPPI, 96);
end;

function TImageGrid.CellHeight: Integer;
begin
  Result := MulDiv(62, CurrentPPI, 96);
end;

function TImageGrid.Columns: Integer;
begin
  Result := Max(1, ClientWidth div CellWidth);
end;

function TImageGrid.VisibleRows: Integer;
begin
  Result := Max(1, ClientHeight div CellHeight);
end;

function TImageGrid.LastFirst: Integer;
begin
  if FImages = nil then
    Exit(0);
  Result := Max(0, (FImages.Count + Columns - 1) div Columns - VisibleRows);
end;

procedure TImageGrid.SetFirst(AValue: Integer);
begin
  FFirst := EnsureRange(AValue, 0, LastFirst);
  if FScroll <> nil then
  begin
    FScroll.OnChange := nil;
    FScroll.Position := 0;
    FScroll.Max := LastFirst + VisibleRows - 1;
    FScroll.PageSize := VisibleRows;
    FScroll.LargeChange := VisibleRows;
    FScroll.Position := FFirst;
    FScroll.Visible := LastFirst > 0;
    FScroll.OnChange := ScrollChange;
  end;
  Invalidate;
end;

procedure TImageGrid.ScrollChange(Sender: TObject);
begin
  SetFirst(FScroll.Position);
end;

{ the selected one is kept in sight }
procedure TImageGrid.SetSelected(AValue: Integer);
begin
  FSelected := Max(-1, Min(AValue, FImages.Count - 1));
  var First := FFirst;
  if FSelected >= 0 then
    First := EnsureRange(First, FSelected div Columns - VisibleRows + 1, FSelected div Columns);
  SetFirst(First);
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TImageGrid.Resize;
begin
  inherited;
  SetFirst(FFirst);
end;

procedure TImageGrid.Paint;
begin
  Canvas.Brush.Color := Theme('bg');
  Canvas.FillRect(ClientRect);
  if FImages = nil then
    Exit;
  if FImages.Count = 0 then
  begin
    Canvas.Font.Color := Theme('text.secondary');
    Canvas.TextOut(MulDiv(12, CurrentPPI, 96), MulDiv(20, CurrentPPI, 96), SRes(@SEmptyList));
    Exit;
  end;
  var Side := MulDiv(32, CurrentPPI, 96);
  for var I := FFirst * Columns to FImages.Count - 1 do
  begin
    var X := (I mod Columns) * CellWidth;
    var Y := (I div Columns - FFirst) * CellHeight;
    if Y >= VisibleRows * CellHeight then
      Break;
    if I = FSelected then
    begin
      Canvas.Brush.Color := Theme('accent');
      Canvas.FillRect(Rect(X + 2, Y + 2, X + CellWidth - 2, Y + CellHeight - 2));
    end;
    var Icon := FImages.GetIcon(I);
    var Pixels: TArray<Cardinal>;
    if (Icon <> nil) and Icon.RenderBuffer(Side, Theme(if I = FSelected then 'text.inverse' else 'text'), Pixels) then
      TablerDrawPixels(Canvas, Pixels, Side, X + (CellWidth - Side) div 2, Y + MulDiv(8, CurrentPPI, 96), Side);
    Canvas.Brush.Style := bsClear;
    Canvas.Font.Color := Theme(if I = FSelected then 'text.inverse' else 'text.secondary');
    var Number := IntToStr(I);
    Canvas.TextOut(X + (CellWidth - Canvas.TextWidth(Number)) div 2, Y + MulDiv(44, CurrentPPI, 96), Number);
    Canvas.Brush.Style := bsSolid;
  end;
end;

procedure TImageGrid.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  if CanFocus then
    SetFocus;
  var Column := X div CellWidth;
  var Index := (FFirst + Y div CellHeight) * Columns + Column;
  if (FImages <> nil) and (Column < Columns) and (Index < FImages.Count) then
    Selected := Index;
end;

function TImageGrid.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  SetFirst(FFirst - Sign(WheelDelta));
  Result := True;
end;
{$ENDREGION}

{$REGION 'TIconPickDialog'}
constructor TIconPickDialog.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited CreateNew(AOwner, ADummy);
  ScaleForCurrentDPI;
end;

procedure TIconPickDialog.BuildControls;
begin
  Caption := SRes(@SPickTitle);
  ClientWidth := ScaleValue(1120);
  ClientHeight := ScaleValue(720);
  Position := poScreenCenter;
  BorderStyle := bsSizeable;
  Constraints.MinWidth := ScaleValue(960);
  Constraints.MinHeight := ScaleValue(700);

  var Foot := TPanel.Create(Self);
  Foot.Parent := Self;
  Foot.Align := alBottom;
  Foot.Height := ScaleValue(48);
  Foot.BevelOuter := bvNone;

  var Close := TButton.Create(Self);
  Close.Parent := Foot;
  Close.Caption := SRes(@SClose);
  Close.SetBounds(ClientWidth - ScaleValue(98), ScaleValue(9), ScaleValue(90), ScaleValue(30));
  Close.Anchors := [akTop, akRight];
  Close.Cancel := True;
  Close.ModalResult := mrCancel;
  FTake := TButton.Create(Self);
  FTake.Parent := Foot;
  FTake.Caption := SRes(@STake);
  FTake.SetBounds(ClientWidth - ScaleValue(196), ScaleValue(9), ScaleValue(90), ScaleValue(30));
  FTake.Anchors := [akTop, akRight];
  FTake.Variant := bvPrimary;
  FTake.OnClick := TakeClick;

  FStatus := TLabel.Create(Self);
  FStatus.Parent := Foot;
  FStatus.AutoSize := False;
  FStatus.SetBounds(ScaleValue(10), ScaleValue(15), ClientWidth - ScaleValue(220), ScaleValue(20));
  FStatus.Anchors := [akLeft, akTop, akRight];

  FBrowser := TTablerBrowser.Create(Self);
  FBrowser.Parent := Self;
  FBrowser.SetBounds(0, 0, ClientWidth, ClientHeight - Foot.Height);
  FBrowser.Align := alClient;
  FBrowser.Build(Catalog);
  { nothing shows the focus at the start: no caret, and the search box shows its hint. The pictures
    take it, which draw none }
  ActiveControl := FBrowser.Grid;
  FBrowser.OnChange := ShowState;
  FBrowser.OnActivate := BrowserActivate;
  FBrowser.OnMenu := BrowserMenu;
  ShowState(nil);
end;

procedure TIconPickDialog.TakeClick(Sender: TObject);
begin
  if Length(FBrowser.Chosen) > 0 then
    ModalResult := mrOk;
end;

{ a double click or Enter in the search box: that one is taken }
procedure TIconPickDialog.BrowserActivate(Sender: TObject; AIcon: TTablerIcon);
begin
  ModalResult := mrOk;
end;

procedure TIconPickDialog.BrowserMenu(Sender: TObject; AMenu: TPopupMenu; const AIcons: TArray<TTablerIcon>);
begin
  if Length(AIcons) = 0 then
    Exit;
  var Take := AMenu.AddItem(SRes(@SMenuAdd));
  Take.Default := True;
  Take.OnClick := TakeClick;
  AMenu.AddItem(SRes(@SMenuCopyName)).OnClick := CopyNameClick;
  AMenu.AddItem(SRes(@SMenuCopySvg)).OnClick := CopySvgClick;
end;

procedure TIconPickDialog.CopyNameClick(Sender: TObject);
begin
  var Text := '';
  for var Icon in FBrowser.Chosen do
    Text := Text + (if Text = '' then '' else sLineBreak) + Icon.ItemName;
  Clipboard.AsText := Text;
end;

procedure TIconPickDialog.CopySvgClick(Sender: TObject);
begin
  var Text := '';
  for var Icon in FBrowser.Chosen do
    Text := Text + (if Text = '' then '' else sLineBreak) + Icon.Svg(FBrowser.Stroke);
  Clipboard.AsText := Text;
end;

procedure TIconPickDialog.ShowState(Sender: TObject);
begin
  FStatus.Caption := FBrowser.StatusText;
  FTake.Enabled := Length(FBrowser.Chosen) > 0;
end;
{$ENDREGION}

{$REGION 'TImageListDialog'}
constructor TImageListDialog.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited CreateNew(AOwner, ADummy);
  ScaleForCurrentDPI;
  FImages := TImageList.Create(Self);
end;

function TImageListDialog.MakeButton(AParent: TWinControl; const ACaption: string; ALeft, ATop, AWidth: Integer;
  AClick: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := AParent;
  Result.Caption := ACaption;
  Result.SetBounds(ALeft, ATop, AWidth, ScaleValue(30));
  Result.OnClick := AClick;
end;

procedure TImageListDialog.BuildControls;
begin
  ClientWidth := ScaleValue(660);
  ClientHeight := ScaleValue(420);
  Position := poScreenCenter;
  BorderStyle := bsSizeable;
  Constraints.MinWidth := ScaleValue(600);
  Constraints.MinHeight := ScaleValue(320);

  var Top := TPanel.Create(Self);
  Top.Parent := Self;
  Top.Align := alTop;
  Top.Height := ScaleValue(46);
  Top.BevelOuter := bvNone;

  var Add := MakeButton(Top, SRes(@SAdd), ScaleValue(8), ScaleValue(8), ScaleValue(130), AddClick);
  Add.Variant := bvPrimary;
  FLeft := MakeButton(Top, SRes(@SLeft), ScaleValue(150), ScaleValue(8), ScaleValue(44), MoveClick);
  FRight := MakeButton(Top, SRes(@SRight), ScaleValue(198), ScaleValue(8), ScaleValue(44), MoveClick);
  FRemove := MakeButton(Top, SRes(@SRemove), ScaleValue(250), ScaleValue(8), ScaleValue(80), RemoveClick);
  FClear := MakeButton(Top, SRes(@SClear), ScaleValue(338), ScaleValue(8), ScaleValue(100), ClearClick);

  var Foot := TPanel.Create(Self);
  Foot.Parent := Self;
  Foot.Align := alBottom;
  Foot.Height := ScaleValue(48);
  Foot.BevelOuter := bvNone;

  var Cancel := MakeButton(Foot, SRes(@SCancel), ClientWidth - ScaleValue(98), ScaleValue(9), ScaleValue(90), nil);
  Cancel.Cancel := True;
  Cancel.ModalResult := mrCancel;
  Cancel.Anchors := [akTop, akRight];
  var Ok := MakeButton(Foot, SRes(@SOk), ClientWidth - ScaleValue(196), ScaleValue(9), ScaleValue(90), nil);
  Ok.ModalResult := mrOk;
  Ok.Anchors := [akTop, akRight];

  FStatus := TLabel.Create(Self);
  FStatus.Parent := Foot;
  FStatus.AutoSize := False;
  FStatus.SetBounds(ScaleValue(10), ScaleValue(15), ClientWidth - ScaleValue(220), ScaleValue(20));
  FStatus.Anchors := [akLeft, akTop, akRight];

  var Middle := TPanel.Create(Self);
  Middle.Parent := Self;
  Middle.SetBounds(0, Top.Height, ClientWidth, ClientHeight - Top.Height - Foot.Height);
  Middle.Align := alClient;
  Middle.BevelOuter := bvNone;

  var Scroll := TScrollBar.Create(Self);
  Scroll.Parent := Middle;
  Scroll.Kind := sbVertical;
  Scroll.Width := ScaleValue(16);
  Scroll.Align := alRight;

  FGrid := TImageGrid.Create(Self);
  FGrid.Parent := Middle;
  FGrid.Align := alClient;
  FGrid.Images := FImages;
  FGrid.ScrollBar := Scroll;
  FGrid.OnChange := ShowState;
  ActiveControl := FGrid;
  FGrid.Selected := if FImages.Count > 0 then 0 else -1;
end;

procedure TImageListDialog.Append(AIcon: TTablerIcon; AStroke: Single);
begin
  var Item := FImages.Items.Add;
  Item.Name := AIcon.ItemName;
  Item.SvgText := AIcon.Svg(AStroke);
  FGrid.Selected := FImages.Count - 1;
end;

procedure TImageListDialog.AddClick(Sender: TObject);
begin
  if not FileExists(TablerDatabaseFile) then
  begin
    MessageDlg(SRes(@SNoDatabase, [TablerDatabaseFile]), mtError, [mbOK], 0);
    Exit;
  end;
  var Dialog := TIconPickDialog.CreateNew(nil);
  try
    Dialog.BuildControls;
    var Answer := Dialog.ShowModal;
    { the user's tags and memo are kept whatever the answer: they are not the component's }
    Dialog.FBrowser.Flush;
    if Answer = mrOk then
      for var Icon in Dialog.FBrowser.Chosen do
        Append(Icon, Dialog.FBrowser.Stroke);
  finally
    Dialog.Free;
  end;
end;

procedure TImageListDialog.RemoveClick(Sender: TObject);
begin
  var Index := FGrid.Selected;
  if Index < 0 then
    Exit;
  FImages.Items.Delete(Index);
  FGrid.Selected := Min(Index, FImages.Count - 1);
end;

procedure TImageListDialog.MoveClick(Sender: TObject);
begin
  var Index := FGrid.Selected;
  var Wanted := Index + (if Sender = FLeft then -1 else 1);
  if (Index < 0) or (Wanted < 0) or (Wanted >= FImages.Count) then
    Exit;
  FImages.Items[Index].Index := Wanted;
  FGrid.Selected := Wanted;
end;

procedure TImageListDialog.ClearClick(Sender: TObject);
begin
  FImages.Items.Clear;
  FGrid.Selected := -1;
end;

procedure TImageListDialog.ShowState(Sender: TObject);
begin
  FStatus.Caption := SRes(@SImageCount, [FImages.Count]);
  FRemove.Enabled := FGrid.Selected >= 0;
  FLeft.Enabled := FGrid.Selected > 0;
  FRight.Enabled := (FGrid.Selected >= 0) and (FGrid.Selected < FImages.Count - 1);
  FClear.Enabled := FImages.Count > 0;
end;
{$ENDREGION}

{$REGION 'TTablerImageListEditor'}
function TTablerImageListEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TTablerImageListEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbDesigner);
end;

function TTablerImageListEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'edit';
end;

procedure TTablerImageListEditor.ExecuteVerb(AIndex: Integer);
begin
  var Images := Component as TImageList;
  var Dialog := TImageListDialog.CreateNew(nil);
  try
    Dialog.FImages.Items.Assign(Images.Items);
    Dialog.Caption := SRes(@STitle, [Images.Name]);
    Dialog.BuildControls;
    if Dialog.ShowModal <> mrOk then
      Exit;
    Images.Items.Assign(Dialog.FImages.Items);
    if Designer <> nil then
      Designer.Modified;
  finally
    Dialog.Free;
  end;
end;
{$ENDREGION}

finalization
  FreeAndNil(GCatalog);
end.
