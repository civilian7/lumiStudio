unit Vcl.GridPanel.Design;

{ TGridPanel's component editor, in the design package dclvclctrls: the table editor (how many columns and rows, cells
  merged and split, what a cell shows and how) - a double click opens it - and the same steps for the cell selected in
  the designer. The editor works on a copy of the panel's collections; OK puts them into the panel. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Designer,
  Vcl.Designer.Editors,
  Vcl.GridPanel;
{$ENDREGION}

type
  TGridPanelEditor = class(TGridBandsEditor)
  private
    function Grid: TCustomGridPanel;
    { the cell selected in the designer (nil: none) }
    function Cell: TGridPlacementItem;
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure PrepareItem(AIndex: Integer; AItem: TVerbItem); override;
    procedure ExecuteVerb(AIndex: Integer); override;
    procedure Edit; override;
  end;

{ the table editor on AGrid; True: OK, and AGrid is changed. ASnapshot (tests): the window's picture goes there and it
  closes by itself }
function EditTable(AGrid: TGridPanel; const ASnapshot: string = ''): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.UITypes,
  System.Math,
  System.Lang,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.Graphics,
  Vcl.Forms,
  Vcl.Dialogs,
  Vcl.DialogFooter,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.Panel,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.ComboBox,
  Vcl.Buttons,
  Vcl.CheckControls,
  Vcl.ColorButton,
  Vcl.Memo,
  Vcl.Samples.Spin,
  Vcl.WinControls;
{$ENDREGION}

resourcestring
  SVerbTable = '표 편집기...';
  SVerbMergeRight = '오른쪽 칸과 합치기';
  SVerbMergeDown = '아래 칸과 합치기';
  SVerbUnmerge = '칸 나누기';
  SVerbAddColumn = '열 추가';
  SVerbAddRow = '행 추가';
  STableTitle = '표 편집기 - %s';
  SColumns = '열';
  SRows = '행';
  SColumnLeft = '왼쪽에 열 삽입';
  SColumnRight = '오른쪽에 열 삽입';
  SColumnDelete = '열 삭제';
  SRowAbove = '위에 행 삽입';
  SRowBelow = '아래에 행 삽입';
  SRowDelete = '행 삭제';
  SMerge = '칸 합치기';
  SSplit = '칸 나누기';
  SText = '글자';
  SKind = '종류';
  SKindText = '글자';
  SKindValue = '수치와 단위';
  SUnits = '단위';
  SAlignment = '정렬';
  SLeft = '왼쪽';
  SCenter = '가운데';
  SRight = '오른쪽';
  STextColor = '글자색';
  SBackColor = '바탕색';
  SBold = '굵게';
  SItalic = '기울임';
  SFontSize = '글자 크기';
  SControl = '컨트롤';
  SNoControl = '(없음)';
  SEditClass = '편집기';
  SPickList = '고를 값';
  SPlace = '컨트롤 자리';
  SMarginsStart = '여백 왼쪽·위';
  SMarginsEnd = '오른쪽·아래';
  SMarginLeft = '왼쪽 여백';
  SMarginTop = '위 여백';
  SMarginRight = '오른쪽 여백';
  SMarginBottom = '아래 여백';
  SFill = '칸 채우기';
  SFillWidth = '폭만 채우기';
  SColumnWidth = '열 너비';
  SRowHeight = '행 높이';
  SPercent = '비율';
  SPixels = '픽셀';
  SAuto = '자동';
  SGridLines = '칸 경계선';
  SOneControl = '컨트롤이 둘 이상 든 칸은 합칠 수 없습니다.';

var
  Texts: array[0..50] of TResStringItem;

const
  VERB_COUNT = 6;
  { the property panel, in 96 DPI pixels }
  SIDE_WIDTH = 300;
  LABEL_WIDTH = 84;
  ROW_HEIGHT = 32;
  { TAlignment in the order it is offered }
  ALIGNMENTS: array[0..2] of TAlignment = (taLeftJustify, taCenter, taRightJustify);

type
  { the table on the left: the copy that is edited, its cells chosen with the mouse (dragged, or Shift) and the arrows }
  TTableView = class(TGridPanel)
  private
    FAnchor, FCurrent: TPoint;
    FDragging: Boolean;
    FOnSelect: TNotifyEvent;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure Choose(ACol, ARow: Integer; AExtend: Boolean);
    function CellAt(AX, AY: Integer; out ACol, ARow: Integer): Boolean;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    function CanEdit(AItem: TGridPlacementItem): Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
  public
    { the chosen range, whole merged cells }
    function Selection: TRect;
    { the items of the chosen cells, made where there is none }
    function SelectedItems: TArray<TGridPlacementItem>;
    { one cell chosen: a merged one is one }
    function IsSingle: Boolean;
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
  end;

  TTableDialog = class(TForm)
  private
    FView: TTableView;
    FSide: TPanel;
    FTop: Integer;
    FLoading: Boolean;
    FControls: TStringList;

    FColumnCount, FRowCount: TSpinEdit;
    FLines: TCheckBox;
    FMergeButton, FSplitButton: TButton;
    FText, FUnits: TEdit;
    FKind, FAlignment, FControl, FPlace, FColumnStyle, FRowStyle: TComboBox;
    FOwnTextColor, FOwnBackColor, FBold, FItalic: TCheckBox;
    FTextColor, FBackColor: TColorButton;
    FFontSize, FColumnSize, FRowSize: TSpinEdit;
    { left, top, right, bottom }
    FMargins: array[0..3] of TSpinEdit;
    { the class of the editor made when the cell is edited, and a combo's items }
    FEditClass: TComboBox;
    FPickList: TMemo;

    procedure Build;
    procedure AddLabel(const AText: string);
    procedure Place(AControl: TControl; AX, AWidth: Integer);
    function AddCombo(const AItems: array of string; AX, AWidth: Integer): TComboBox;
    function AddSpin(AMax: Double; AX, AWidth: Integer): TSpinEdit;
    function AddCheck(const AText: string; AX, AWidth: Integer): TCheckBox;
    function AddTool(AParent: TPanel; var AX: Integer; const AIcon, AHint: string; AOnClick: TNotifyEvent): TButton;

    { the panel shows what is chosen }
    procedure ShowSelection(ASender: TObject);
    procedure CountChange(ASender: TObject);
    procedure CellChange(ASender: TObject);
    procedure ControlChange(ASender: TObject);
    procedure BandChange(ASender: TObject);
    procedure LinesClick(ASender: TObject);
    procedure ColumnLeftClick(ASender: TObject);
    procedure ColumnRightClick(ASender: TObject);
    procedure ColumnDeleteClick(ASender: TObject);
    procedure RowAboveClick(ASender: TObject);
    procedure RowBelowClick(ASender: TObject);
    procedure RowDeleteClick(ASender: TObject);
    procedure MergeClick(ASender: TObject);
    procedure SplitClick(ASender: TObject);
    { columns or rows went or came: the choice inside the table, everything shown again }
    procedure Reshaped;
  public
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;
    destructor Destroy; override;
    procedure LoadFrom(AGrid: TGridPanel);
    procedure SaveTo(AGrid: TGridPanel);
  end;

{$REGION 'TTableView'}
function HasControl(AItem: TGridPlacementItem): Boolean;
begin
  Result := AItem.ControlName <> '';
end;

{ a control in it, or an editor when it is edited: the margins and the place are theirs }
function TakesMargins(AItem: TGridPlacementItem): Boolean;
begin
  Result := HasControl(AItem) or (AItem.EditClass <> '');
end;

{ clicks and keys choose cells here }
function TTableView.CanEdit(AItem: TGridPlacementItem): Boolean;
begin
  Result := False;
end;

function TTableView.CellAt(AX, AY: Integer; out ACol, ARow: Integer): Boolean;
begin
  for var C := 0 to ColumnCollection.Count - 1 do
    for var R := 0 to RowCollection.Count - 1 do
      if PtInRect(CellRect(C, R), Point(AX, AY)) then
      begin
        ACol := C;
        ARow := R;
        Exit(True);
      end;
  ACol := -1;
  ARow := -1;
  Result := False;
end;

function TTableView.Selection: TRect;
begin
  var Col := Min(FAnchor.X, FCurrent.X);
  var Row := Min(FAnchor.Y, FCurrent.Y);
  var ColSpan := Abs(FAnchor.X - FCurrent.X) + 1;
  var RowSpan := Abs(FAnchor.Y - FCurrent.Y) + 1;
  ExpandRange(Col, Row, ColSpan, RowSpan);
  Result := Rect(Col, Row, Col + ColSpan, Row + RowSpan);
end;

function TTableView.IsSingle: Boolean;
begin
  var Chosen := Selection;
  var Item := CellItemAt(Chosen.Left, Chosen.Top);
  if Item = nil then
    Result := (Chosen.Width = 1) and (Chosen.Height = 1)
  else
    Result := (Item.ColSpan >= Chosen.Width) and (Item.RowSpan >= Chosen.Height);
end;

function TTableView.SelectedItems: TArray<TGridPlacementItem>;
begin
  Result := nil;
  var Chosen := Selection;
  for var R := Chosen.Top to Chosen.Bottom - 1 do
    for var C := Chosen.Left to Chosen.Right - 1 do
    begin
      var Item := CellItemAt(C, R);
      if Item = nil then
        Item := ControlCollection.AddText(C, R, '');
      { a merged cell once: at its own corner }
      if (Item.Col = C) and (Item.Row = R) then
        Result := Result + [Item];
    end;
end;

procedure TTableView.Choose(ACol, ARow: Integer; AExtend: Boolean);
begin
  FCurrent := Point(EnsureRange(ACol, 0, ColumnCollection.Count - 1), EnsureRange(ARow, 0, RowCollection.Count - 1));
  if not AExtend then
    FAnchor := FCurrent;
  Invalidate;
  if Assigned(FOnSelect) then
    FOnSelect(Self);
end;

procedure TTableView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  inherited DoPaintD2D(ACanvas);

  { the cells are seen without their borders too }
  if not GridLines then
    for var C := 0 to ColumnCollection.Count - 1 do
      for var R := 0 to RowCollection.Count - 1 do
      begin
        var Item := CellItemAt(C, R);
        if Item = nil then
          D2D.DrawRect(CellRect(C, R), Theme('border'), 1.0, 0.6)
        else if (Item.Col = C) and (Item.Row = R) then
          D2D.DrawRect(CellRect(C, R, Item.ColSpan, Item.RowSpan), Theme('border'), 1.0, 0.6);
      end;

  { a control's cell: its name }
  D2D.SetFont(Font.Name, Font.Size, False, True);
  for var I := 0 to ControlCollection.Count - 1 do
  begin
    var Item := ControlCollection[I];
    var Shown := if HasControl(Item) then Item.ControlName else if Item.Caption = '' then Item.EditClass else '';
    if (Shown = '') or (Item.Col < 0) or (Item.Row < 0) then
      Continue;
    var Area := CellRect(Item.Col, Item.Row, Item.ColSpan, Item.RowSpan);
    var NameAt: TAlignment := taCenter;
    if Item.ControlAlign = gcaLeft then
      NameAt := taLeftJustify
    else if Item.ControlAlign = gcaRight then
      NameAt := taRightJustify;
    D2D.DrawTextRect(Area, '[' + Shown + ']', NameAt, Theme('text.secondary'), 1.0, 6);
  end;

  var Chosen := Selection;
  var Area := CellRect(Chosen.Left, Chosen.Top, Chosen.Width, Chosen.Height);
  D2D.FillRect(Area, Theme('accent'), 0.18);
  D2D.DrawRect(Area, Theme('accent'), 2.0, 1.0);
end;

procedure TTableView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  SetFocus;
  var Col, Row: Integer;
  if (AButton <> mbLeft) or not CellAt(AX, AY, Col, Row) then
    Exit;
  FDragging := True;
  MouseCapture := True;
  Choose(Col, Row, ssShift in AShift);
end;

procedure TTableView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  var Col, Row: Integer;
  if FDragging and CellAt(AX, AY, Col, Row) and ((Col <> FCurrent.X) or (Row <> FCurrent.Y)) then
    Choose(Col, Row, True);
end;

procedure TTableView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  FDragging := False;
  MouseCapture := False;
end;

procedure TTableView.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  inherited;
  { the arrows go from cell to cell, not from control to control }
  AMsg.Result := AMsg.Result or DLGC_WANTARROWS;
end;

procedure TTableView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;
  { from a merged cell's far side, not its corner }
  var Chosen := Selection;
  var Extend := ssShift in AShift;
  case AKey of
    VK_LEFT: Choose((if Extend then FCurrent.X else Chosen.Left) - 1, FCurrent.Y, Extend);
    VK_RIGHT: Choose(if Extend then FCurrent.X + 1 else Chosen.Right, FCurrent.Y, Extend);
    VK_UP: Choose(FCurrent.X, (if Extend then FCurrent.Y else Chosen.Top) - 1, Extend);
    VK_DOWN: Choose(FCurrent.X, if Extend then FCurrent.Y + 1 else Chosen.Bottom, Extend);
  else
    Exit;
  end;
  AKey := 0;
end;
{$ENDREGION}

{$REGION 'TTableDialog'}
constructor TTableDialog.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited CreateNew(AOwner, ADummy);
  FControls := TStringList.Create;
  { CreateNew leaves the form at 96 DPI (only the font follows the screen): scaled before the controls }
  ScaleForCurrentDPI;
  Build;
end;

destructor TTableDialog.Destroy;
begin
  FreeAndNil(FControls);
  inherited Destroy;
end;

procedure TTableDialog.Place(AControl: TControl; AX, AWidth: Integer);
begin
  AControl.Parent := FSide;
  AControl.SetBounds(ScaleValue(AX), ScaleValue(FTop), ScaleValue(AWidth), ScaleValue(26));
end;

procedure TTableDialog.AddLabel(const AText: string);
begin
  var Caption := TLabel.Create(Self);
  Place(Caption, 12, LABEL_WIDTH);
  Caption.Top := ScaleValue(FTop + 5);
  Caption.Caption := AText;
end;

function TTableDialog.AddCombo(const AItems: array of string; AX, AWidth: Integer): TComboBox;
begin
  Result := TComboBox.Create(Self);
  Place(Result, AX, AWidth);
  for var Item in AItems do
    Result.Items.Add(Item);
end;

function TTableDialog.AddSpin(AMax: Double; AX, AWidth: Integer): TSpinEdit;
begin
  Result := TSpinEdit.Create(Self);
  Place(Result, AX, AWidth);
  Result.Min := 0;
  Result.Max := AMax;
end;

function TTableDialog.AddCheck(const AText: string; AX, AWidth: Integer): TCheckBox;
begin
  Result := TCheckBox.Create(Self);
  Place(Result, AX, AWidth);
  Result.Caption := AText;
  Result.OnClick := CellChange;
end;

function TTableDialog.AddTool(AParent: TPanel; var AX: Integer; const AIcon, AHint: string;
  AOnClick: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(ScaleValue(AX), ScaleValue(8), ScaleValue(30), ScaleValue(28));
  Result.IconName := AIcon;
  Result.Hint := AHint;
  Result.ShowHint := True;
  Result.OnClick := AOnClick;
  Inc(AX, 34);
end;

procedure TTableDialog.Build;
const
  FIELD_X = 12 + LABEL_WIDTH;
  FIELD_W = SIDE_WIDTH - FIELD_X - 12;
begin
  Width := ScaleValue(1100);
  Height := ScaleValue(720);
  Position := poScreenCenter;
  BorderStyle := bsSizeable;
  TDialogFooter.Create(Self, [dbOK, dbCancel]).BtnOK.Default := True;

  var Bar := TPanel.Create(Self);
  Bar.Parent := Self;
  Bar.Align := alTop;
  Bar.Height := ScaleValue(44);

  { how many }
  var X := 12;
  for var I := 0 to 1 do
  begin
    var Caption := TLabel.Create(Self);
    Caption.Parent := Bar;
    Caption.Caption := if I = 0 then SRes(@SColumns) else SRes(@SRows);
    Caption.SetBounds(ScaleValue(X), ScaleValue(14), ScaleValue(54), ScaleValue(18));
    var Count := TSpinEdit.Create(Self);
    Count.Parent := Bar;
    Count.SetBounds(ScaleValue(X + 56), ScaleValue(9), ScaleValue(64), ScaleValue(26));
    Count.Min := 1;
    Count.Max := 100;
    Count.OnChange := CountChange;
    if I = 0 then
      FColumnCount := Count
    else
      FRowCount := Count;
    Inc(X, 132);
  end;

  Inc(X, 8);
  AddTool(Bar, X, 'table-column-left', SRes(@SColumnLeft), ColumnLeftClick);
  AddTool(Bar, X, 'table-column-right', SRes(@SColumnRight), ColumnRightClick);
  AddTool(Bar, X, 'table-column-delete', SRes(@SColumnDelete), ColumnDeleteClick);
  Inc(X, 10);
  AddTool(Bar, X, 'table-row-above', SRes(@SRowAbove), RowAboveClick);
  AddTool(Bar, X, 'table-row-below', SRes(@SRowBelow), RowBelowClick);
  AddTool(Bar, X, 'table-row-delete', SRes(@SRowDelete), RowDeleteClick);
  Inc(X, 10);
  FMergeButton := AddTool(Bar, X, 'table-merge', SRes(@SMerge), MergeClick);
  FSplitButton := AddTool(Bar, X, 'table-unmerge', SRes(@SSplit), SplitClick);
  Inc(X, 10);
  FLines := TCheckBox.Create(Self);
  FLines.Parent := Bar;
  FLines.Caption := SRes(@SGridLines);
  FLines.SetBounds(ScaleValue(X), ScaleValue(11), ScaleValue(140), ScaleValue(22));
  FLines.OnClick := LinesClick;

  FSide := TPanel.Create(Self);
  FSide.Parent := Self;
  FSide.Align := alRight;
  FSide.Width := ScaleValue(SIDE_WIDTH);
  FTop := 12;

  AddLabel(SRes(@SText));
  FText := TEdit.Create(Self);
  Place(FText, FIELD_X, FIELD_W);
  FText.OnChange := CellChange;
  Inc(FTop, ROW_HEIGHT);

  AddLabel(SRes(@SKind));
  FKind := AddCombo([SRes(@SKindText), SRes(@SKindValue)], FIELD_X, FIELD_W);
  FKind.OnChange := CellChange;
  Inc(FTop, ROW_HEIGHT);

  AddLabel(SRes(@SUnits));
  FUnits := TEdit.Create(Self);
  Place(FUnits, FIELD_X, FIELD_W);
  FUnits.OnChange := CellChange;
  Inc(FTop, ROW_HEIGHT);

  AddLabel(SRes(@SAlignment));
  FAlignment := AddCombo([SRes(@SLeft), SRes(@SCenter), SRes(@SRight)], FIELD_X, FIELD_W);
  FAlignment.OnChange := CellChange;
  Inc(FTop, ROW_HEIGHT);

  AddLabel(SRes(@SFontSize));
  FFontSize := AddSpin(96, FIELD_X, 72);
  FFontSize.OnChange := CellChange;
  Inc(FTop, ROW_HEIGHT);
  FBold := AddCheck(SRes(@SBold), FIELD_X, 80);
  FItalic := AddCheck(SRes(@SItalic), FIELD_X + 88, 90);
  Inc(FTop, ROW_HEIGHT);

  FOwnTextColor := AddCheck(SRes(@STextColor), 12, LABEL_WIDTH + 12);
  FTextColor := TColorButton.Create(Self);
  Place(FTextColor, FIELD_X + 16, FIELD_W - 16);
  FTextColor.OnChange := CellChange;
  Inc(FTop, ROW_HEIGHT);

  FOwnBackColor := AddCheck(SRes(@SBackColor), 12, LABEL_WIDTH + 12);
  FBackColor := TColorButton.Create(Self);
  Place(FBackColor, FIELD_X + 16, FIELD_W - 16);
  FBackColor.OnChange := CellChange;
  Inc(FTop, ROW_HEIGHT + 12);

  AddLabel(SRes(@SControl));
  FControl := AddCombo([], FIELD_X, FIELD_W);
  FControl.OnChange := ControlChange;
  Inc(FTop, ROW_HEIGHT);

  { an own class may be typed }
  AddLabel(SRes(@SEditClass));
  FEditClass := AddCombo([], FIELD_X, FIELD_W);
  for var EditorName in GridCellEditClasses do
    FEditClass.Items.Add(EditorName);
  FEditClass.OnChange := CellChange;
  Inc(FTop, ROW_HEIGHT);

  AddLabel(SRes(@SPickList));
  FPickList := TMemo.Create(Self);
  Place(FPickList, FIELD_X, FIELD_W);
  FPickList.Height := ScaleValue(56);
  FPickList.OnChange := CellChange;
  Inc(FTop, ROW_HEIGHT + 30);

  AddLabel(SRes(@SPlace));
  { TGridContentAlign's order }
  FPlace := AddCombo([SRes(@SFill), SRes(@SFillWidth), SRes(@SLeft), SRes(@SCenter), SRes(@SRight)], FIELD_X, FIELD_W);
  FPlace.OnChange := CellChange;
  Inc(FTop, ROW_HEIGHT);

  AddLabel(SRes(@SMarginsStart));
  for var I := 0 to 3 do
  begin
    FMargins[I] := AddSpin(1000, FIELD_X + (I mod 2) * (FIELD_W div 2 + 3), FIELD_W div 2 - 3);
    FMargins[I].ShowHint := True;
    FMargins[I].OnChange := CellChange;
    if I = 1 then
    begin
      Inc(FTop, ROW_HEIGHT);
      AddLabel(SRes(@SMarginsEnd));
    end;
  end;
  FMargins[0].Hint := SRes(@SMarginLeft);
  FMargins[1].Hint := SRes(@SMarginTop);
  FMargins[2].Hint := SRes(@SMarginRight);
  FMargins[3].Hint := SRes(@SMarginBottom);
  Inc(FTop, ROW_HEIGHT + 12);

  { TGridSizeStyle's order }
  for var I := 0 to 1 do
  begin
    AddLabel(if I = 0 then SRes(@SColumnWidth) else SRes(@SRowHeight));
    var Style := AddCombo([], FIELD_X, 88);
    for var Kind := Low(TGridSizeStyle) to High(TGridSizeStyle) do
      case Kind of
        gssPercent: Style.Items.Add(SRes(@SPercent));
        gssAbsolute: Style.Items.Add(SRes(@SPixels));
        gssAuto: Style.Items.Add(SRes(@SAuto));
      end;
    var Size := AddSpin(10000, FIELD_X + 96, FIELD_W - 96);
    Size.DecimalPlaces := 1;
    Style.OnChange := BandChange;
    Size.OnChange := BandChange;
    if I = 0 then
    begin
      FColumnStyle := Style;
      FColumnSize := Size;
    end
    else
    begin
      FRowStyle := Style;
      FRowSize := Size;
    end;
    Inc(FTop, ROW_HEIGHT);
  end;

  { last: alClient takes what the others leave }
  FView := TTableView.Create(Self);
  FView.Parent := Self;
  FView.AlignWithMargins := True;
  FView.Margins.SetBounds(ScaleValue(12), ScaleValue(12), ScaleValue(12), ScaleValue(12));
  FView.Align := alClient;
  FView.TabStop := True;
  FView.OnSelect := ShowSelection;
  ActiveControl := FView;
end;

procedure TTableDialog.LoadFrom(AGrid: TGridPanel);
begin
  Caption := SRes(@STableTitle, [AGrid.Name]);
  FControls.Clear;
  for var I := 0 to AGrid.ControlCount - 1 do
    if AGrid.Controls[I].Name <> '' then
      FControls.Add(AGrid.Controls[I].Name);
  FControl.Items.Add(SRes(@SNoControl));
  FControl.Items.AddStrings(FControls);

  FView.Font.Assign(AGrid.Font);
  FView.Color := AGrid.Color;
  FView.CellPadding := AGrid.CellPadding;
  FView.UnitWidth := AGrid.UnitWidth;
  FView.GridLineColor := AGrid.GridLineColor;
  FView.GridLines := AGrid.GridLines;
  FView.ColumnCollection.Assign(AGrid.ColumnCollection);
  FView.RowCollection.Assign(AGrid.RowCollection);
  FView.ControlCollection.Assign(AGrid.ControlCollection);
  { the copy has the controls' names, not the controls: they stay where they are }
  for var I := 0 to FView.ControlCollection.Count - 1 do
    FView.ControlCollection[I].Control := nil;
  FLoading := True;
  FLines.Checked := AGrid.GridLines;
  FLoading := False;
  Reshaped;
end;

procedure TTableDialog.SaveTo(AGrid: TGridPanel);
begin
  { cells that were only chosen }
  for var I := FView.ControlCollection.Count - 1 downto 0 do
  begin
    var Item := FView.ControlCollection[I];
    if not HasControl(Item) and (Item.Caption = '') and (Item.EditClass = '') and (Item.Units = '') and (Item.BackColor = clNone) and
      (Item.ColSpan = 1) and (Item.RowSpan = 1) then
      Item.Free;
  end;

  AGrid.ControlCollection.BeginUpdate;
  try
    AGrid.ColumnCollection.Assign(FView.ColumnCollection);
    AGrid.RowCollection.Assign(FView.RowCollection);
    AGrid.ControlCollection.Assign(FView.ControlCollection);
    for var I := 0 to AGrid.ControlCollection.Count - 1 do
    begin
      var Item := AGrid.ControlCollection[I];
      for var K := 0 to AGrid.ControlCount - 1 do
        if HasControl(Item) and SameText(AGrid.Controls[K].Name, Item.ControlName) then
          Item.Control := AGrid.Controls[K];
    end;
  finally
    AGrid.ControlCollection.EndUpdate;
  end;
  AGrid.GridLines := FView.GridLines;
end;

procedure TTableDialog.Reshaped;
begin
  FLoading := True;
  try
    FColumnCount.Value := FView.ColumnCollection.Count;
    FRowCount.Value := FView.RowCollection.Count;
  finally
    FLoading := False;
  end;
  FView.Choose(FView.FCurrent.X, FView.FCurrent.Y, False);
end;

procedure TTableDialog.ShowSelection(ASender: TObject);
begin
  FLoading := True;
  try
    var Chosen := FView.Selection;
    var Item := FView.CellItemAt(Chosen.Left, Chosen.Top);
    var Single := FView.IsSingle;
    var Blank: TGridPlacements := nil;
    try
      if Item = nil then
      begin
        { a blank cell shows what a new one has }
        Blank := TGridPlacements.Create(nil);
        Item := Blank.Add;
      end;
      FText.Enabled := Single;
      FText.Text := if Single then Item.Caption else '';
      FKind.ItemIndex := Ord(Item.CellKind);
      FUnits.Text := Item.Units;
      FUnits.Enabled := Item.CellKind = gckValue;
      FAlignment.Enabled := Item.CellKind = gckText;
      for var I := 0 to High(ALIGNMENTS) do
        if ALIGNMENTS[I] = Item.Alignment then
          FAlignment.ItemIndex := I;
      FFontSize.Value := Item.FontSize;
      FBold.Checked := fsBold in Item.FontStyle;
      FItalic.Checked := fsItalic in Item.FontStyle;
      FOwnTextColor.Checked := Item.TextColor <> clNone;
      FTextColor.Enabled := FOwnTextColor.Checked;
      FTextColor.Color := if Item.TextColor = clNone then Theme('text') else Item.TextColor;
      FOwnBackColor.Checked := Item.BackColor <> clNone;
      FBackColor.Enabled := FOwnBackColor.Checked;
      FBackColor.Color := if Item.BackColor = clNone then Theme('bg.panel') else Item.BackColor;
      FControl.Enabled := Single;
      FControl.ItemIndex := if Item.ControlName = '' then 0 else FControls.IndexOf(Item.ControlName) + 1;
      { a cell holds a control all the time or makes an editor when it is edited, not both }
      FEditClass.Enabled := not HasControl(Item);
      FEditClass.Text := Item.EditClass;
      FPickList.Enabled := FEditClass.Enabled and SameText(Item.EditClass, 'TComboBox');
      FPickList.Lines.Assign(Item.PickList);
      FPlace.Enabled := TakesMargins(Item);
      FPlace.ItemIndex := Ord(Item.ControlAlign);
      FMargins[0].Value := Item.Margins.Left;
      FMargins[1].Value := Item.Margins.Top;
      FMargins[2].Value := Item.Margins.Right;
      FMargins[3].Value := Item.Margins.Bottom;
      for var Margin in FMargins do
        Margin.Enabled := TakesMargins(Item);
      FMergeButton.Enabled := not Single;
      FSplitButton.Enabled := (Item.ColSpan > 1) or (Item.RowSpan > 1);
    finally
      Blank.Free;
    end;

    var Column := FView.ColumnCollection[Chosen.Left];
    FColumnStyle.ItemIndex := Ord(Column.SizeStyle);
    FColumnSize.Value := Column.Value;
    FColumnSize.Enabled := Column.SizeStyle <> gssAuto;
    var Row := FView.RowCollection[Chosen.Top];
    FRowStyle.ItemIndex := Ord(Row.SizeStyle);
    FRowSize.Value := Row.Value;
    FRowSize.Enabled := Row.SizeStyle <> gssAuto;
  finally
    FLoading := False;
  end;
end;

procedure TTableDialog.CellChange(ASender: TObject);
begin
  if FLoading then
    Exit;
  { only what was changed goes to every chosen cell: they may differ in the rest }
  for var Item in FView.SelectedItems do
    if ASender = FText then
      Item.Caption := FText.Text
    else if ASender = FKind then
      Item.CellKind := TGridCellKind(FKind.ItemIndex)
    else if ASender = FUnits then
      Item.Units := FUnits.Text
    else if ASender = FAlignment then
      Item.Alignment := ALIGNMENTS[FAlignment.ItemIndex]
    else if ASender = FFontSize then
      Item.FontSize := Round(FFontSize.Value)
    else if ASender = FBold then
      Item.FontStyle := if FBold.Checked then Item.FontStyle + [fsBold] else Item.FontStyle - [fsBold]
    else if ASender = FItalic then
      Item.FontStyle := if FItalic.Checked then Item.FontStyle + [fsItalic] else Item.FontStyle - [fsItalic]
    else if (ASender = FOwnTextColor) or (ASender = FTextColor) then
      Item.TextColor := if FOwnTextColor.Checked then FTextColor.Color else clNone
    else if (ASender = FOwnBackColor) or (ASender = FBackColor) then
      Item.BackColor := if FOwnBackColor.Checked then FBackColor.Color else clNone
    else if ASender = FEditClass then
      Item.EditClass := Trim(FEditClass.Text)
    else if ASender = FPickList then
      Item.PickList := FPickList.Lines
    else if (ASender = FPlace) and TakesMargins(Item) then
      Item.ControlAlign := TGridContentAlign(FPlace.ItemIndex)
    else if TakesMargins(Item) and not (ASender = FPlace) then
      Item.Margins.SetBounds(Round(FMargins[0].Value), Round(FMargins[1].Value), Round(FMargins[2].Value),
        Round(FMargins[3].Value));
  { a text box is being typed in: its text stays as it is }
  if ASender = FEditClass then
  begin
    var Edited := FView.SelectedItems[0];
    FPickList.Enabled := SameText(Edited.EditClass, 'TComboBox');
    FPlace.Enabled := TakesMargins(Edited);
    for var Margin in FMargins do
      Margin.Enabled := FPlace.Enabled;
  end
  else if (not (ASender is TCustomEdit) or (ASender is TComboBox)) and (ASender <> FPickList) then
    ShowSelection(nil);
end;

procedure TTableDialog.ControlChange(ASender: TObject);
begin
  if FLoading then
    Exit;
  var Cell := FView.SelectedItems[0];
  var ChosenName := if FControl.ItemIndex > 0 then FControls[FControl.ItemIndex - 1] else '';
  if SameText(ChosenName, Cell.ControlName) then
    Exit;

  FView.ControlCollection.BeginUpdate;
  try
    { the control that was here goes where there is room }
    if HasControl(Cell) then
    begin
      var Moved := FView.ControlCollection.Add;
      Moved.ControlName := Cell.ControlName;
      Moved.ControlAlign := Cell.ControlAlign;
      Moved.Margins := Cell.Margins;
    end;
    { the one chosen comes from its cell, which keeps its text and color }
    var Before := FView.ControlCollection.FindByName(ChosenName);
    Cell.ControlName := ChosenName;
    if Assigned(Before) and (Before <> Cell) then
    begin
      Cell.ControlAlign := Before.ControlAlign;
      Cell.Margins := Before.Margins;
      if Before.Col < 0 then
        Before.Free
      else
        Before.ControlName := '';
    end;
  finally
    FView.ControlCollection.EndUpdate;
  end;
  ShowSelection(nil);
end;

procedure TTableDialog.BandChange(ASender: TObject);
begin
  if FLoading then
    Exit;
  var Chosen := FView.Selection;
  if (ASender = FColumnStyle) or (ASender = FColumnSize) then
    for var I := Chosen.Left to Chosen.Right - 1 do
    begin
      FView.ColumnCollection[I].SizeStyle := TGridSizeStyle(FColumnStyle.ItemIndex);
      FView.ColumnCollection[I].Value := FColumnSize.Value;
    end
  else
    for var I := Chosen.Top to Chosen.Bottom - 1 do
    begin
      FView.RowCollection[I].SizeStyle := TGridSizeStyle(FRowStyle.ItemIndex);
      FView.RowCollection[I].Value := FRowSize.Value;
    end;
  FColumnSize.Enabled := TGridSizeStyle(FColumnStyle.ItemIndex) <> gssAuto;
  FRowSize.Enabled := TGridSizeStyle(FRowStyle.ItemIndex) <> gssAuto;
end;

procedure TTableDialog.CountChange(ASender: TObject);
begin
  if FLoading or (FColumnCount.Value < 1) or (FRowCount.Value < 1) then
    Exit;
  FView.SetGridSize(Round(FColumnCount.Value), Round(FRowCount.Value));
  FView.Choose(FView.FCurrent.X, FView.FCurrent.Y, False);
end;

procedure TTableDialog.LinesClick(ASender: TObject);
begin
  if not FLoading then
    FView.GridLines := FLines.Checked;
end;

procedure TTableDialog.ColumnLeftClick(ASender: TObject);
begin
  FView.InsertColumn(FView.Selection.Left);
  Reshaped;
end;

procedure TTableDialog.ColumnRightClick(ASender: TObject);
begin
  FView.InsertColumn(FView.Selection.Right);
  Reshaped;
end;

procedure TTableDialog.ColumnDeleteClick(ASender: TObject);
begin
  var Chosen := FView.Selection;
  for var I := Chosen.Right - 1 downto Chosen.Left do
    FView.DeleteColumn(I);
  Reshaped;
end;

procedure TTableDialog.RowAboveClick(ASender: TObject);
begin
  FView.InsertRow(FView.Selection.Top);
  Reshaped;
end;

procedure TTableDialog.RowBelowClick(ASender: TObject);
begin
  FView.InsertRow(FView.Selection.Bottom);
  Reshaped;
end;

procedure TTableDialog.RowDeleteClick(ASender: TObject);
begin
  var Chosen := FView.Selection;
  for var I := Chosen.Bottom - 1 downto Chosen.Top do
    FView.DeleteRow(I);
  Reshaped;
end;

procedure TTableDialog.MergeClick(ASender: TObject);
begin
  var Chosen := FView.Selection;
  if FView.MergeCells(Chosen.Left, Chosen.Top, Chosen.Width, Chosen.Height) = nil then
    ShowMessage(SRes(@SOneControl))
  else
    FView.Choose(Chosen.Left, Chosen.Top, False);
end;

procedure TTableDialog.SplitClick(ASender: TObject);
begin
  var Chosen := FView.Selection;
  for var R := Chosen.Top to Chosen.Bottom - 1 do
    for var C := Chosen.Left to Chosen.Right - 1 do
      FView.UnmergeCells(C, R);
  FView.Choose(Chosen.Left, Chosen.Top, False);
end;
{$ENDREGION}

function EditTable(AGrid: TGridPanel; const ASnapshot: string): Boolean;
begin
  var Dialog := TTableDialog.CreateNew(nil);
  try
    Dialog.LoadFrom(AGrid);
    if ASnapshot <> '' then
    begin
      Dialog.Position := poDesigned;
      Dialog.Left := -20000;
      Dialog.Show;
      Application.ProcessMessages;
      Dialog.SaveScreenshot(ASnapshot);
      Result := True;
    end
    else
      Result := Dialog.ShowModal = mrOk;
    if Result then
      Dialog.SaveTo(AGrid);
  finally
    Dialog.Free;
  end;
end;

{$REGION 'TGridPanelEditor'}
function TGridPanelEditor.Grid: TCustomGridPanel;
begin
  Result := Component as TCustomGridPanel;
end;

function TGridPanelEditor.Cell: TGridPlacementItem;
begin
  Result := nil;
  if Assigned(Designer) and (Designer.SelectedItem is TGridPlacementItem) and
    (TGridPlacementItem(Designer.SelectedItem).Collection = Grid.ControlCollection) then
    Result := TGridPlacementItem(Designer.SelectedItem);
end;

function TGridPanelEditor.GetVerbCount: Integer;
begin
  Result := VERB_COUNT + inherited GetVerbCount;
end;

function TGridPanelEditor.GetVerb(AIndex: Integer): string;
begin
  case AIndex of
    0: Result := SRes(@SVerbTable);
    1: Result := SRes(@SVerbMergeRight);
    2: Result := SRes(@SVerbMergeDown);
    3: Result := SRes(@SVerbUnmerge);
    4: Result := SRes(@SVerbAddColumn);
    5: Result := SRes(@SVerbAddRow);
  else
    Result := inherited GetVerb(AIndex - VERB_COUNT);
  end;
end;

function TGridPanelEditor.GetVerbIcon(AIndex: Integer): string;
begin
  case AIndex of
    0: Result := 'table';
    1, 2: Result := 'table-merge';
    3: Result := 'table-unmerge';
    4: Result := 'table-column-right';
    5: Result := 'table-row-below';
  else
    Result := inherited GetVerbIcon(AIndex - VERB_COUNT);
  end;
end;

procedure TGridPanelEditor.PrepareItem(AIndex: Integer; AItem: TVerbItem);
begin
  case AIndex of
    0: AItem.Enabled := Component is TGridPanel;
    1: AItem.Enabled := Assigned(Cell) and (Cell.Col + Cell.ColSpan < Grid.ColumnCollection.Count);
    2: AItem.Enabled := Assigned(Cell) and (Cell.Row + Cell.RowSpan < Grid.RowCollection.Count);
    3: AItem.Enabled := Assigned(Cell) and ((Cell.ColSpan > 1) or (Cell.RowSpan > 1));
  end;
end;

procedure TGridPanelEditor.Edit;
begin
  ExecuteVerb(0);
end;

procedure TGridPanelEditor.ExecuteVerb(AIndex: Integer);
begin
  if AIndex >= VERB_COUNT then
  begin
    inherited ExecuteVerb(AIndex - VERB_COUNT);
    Exit;
  end;

  var Chosen := Cell;
  if (AIndex in [1..3]) and (Chosen = nil) then
    Exit;

  case AIndex of
    0:
      if not (Component is TGridPanel) or not EditTable(TGridPanel(Component)) then
        Exit;
    1, 2:
      if Grid.MergeCells(Chosen.Col, Chosen.Row, Chosen.ColSpan + Ord(AIndex = 1),
        Chosen.RowSpan + Ord(AIndex = 2)) = nil then
      begin
        ShowMessage(SRes(@SOneControl));
        Exit;
      end;
    3: Grid.UnmergeCells(Chosen.Col, Chosen.Row);
    4: Grid.InsertColumn(Grid.ColumnCollection.Count);
    5: Grid.InsertRow(Grid.RowCollection.Count);
  end;
  Designer.Modified;
end;
{$ENDREGION}

initialization
  Texts[0].Res := @SVerbTable; Texts[0].Name := 'SVerbTable';
  Texts[1].Res := @SVerbMergeRight; Texts[1].Name := 'SVerbMergeRight';
  Texts[2].Res := @SVerbMergeDown; Texts[2].Name := 'SVerbMergeDown';
  Texts[3].Res := @SVerbUnmerge; Texts[3].Name := 'SVerbUnmerge';
  Texts[4].Res := @SVerbAddColumn; Texts[4].Name := 'SVerbAddColumn';
  Texts[5].Res := @SVerbAddRow; Texts[5].Name := 'SVerbAddRow';
  Texts[6].Res := @STableTitle; Texts[6].Name := 'STableTitle';
  Texts[7].Res := @SColumns; Texts[7].Name := 'SColumns';
  Texts[8].Res := @SRows; Texts[8].Name := 'SRows';
  Texts[9].Res := @SColumnLeft; Texts[9].Name := 'SColumnLeft';
  Texts[10].Res := @SColumnRight; Texts[10].Name := 'SColumnRight';
  Texts[11].Res := @SColumnDelete; Texts[11].Name := 'SColumnDelete';
  Texts[12].Res := @SRowAbove; Texts[12].Name := 'SRowAbove';
  Texts[13].Res := @SRowBelow; Texts[13].Name := 'SRowBelow';
  Texts[14].Res := @SRowDelete; Texts[14].Name := 'SRowDelete';
  Texts[15].Res := @SMerge; Texts[15].Name := 'SMerge';
  Texts[16].Res := @SSplit; Texts[16].Name := 'SSplit';
  Texts[17].Res := @SText; Texts[17].Name := 'SText';
  Texts[18].Res := @SKind; Texts[18].Name := 'SKind';
  Texts[19].Res := @SKindText; Texts[19].Name := 'SKindText';
  Texts[20].Res := @SKindValue; Texts[20].Name := 'SKindValue';
  Texts[21].Res := @SUnits; Texts[21].Name := 'SUnits';
  Texts[22].Res := @SAlignment; Texts[22].Name := 'SAlignment';
  Texts[23].Res := @SLeft; Texts[23].Name := 'SLeft';
  Texts[24].Res := @SCenter; Texts[24].Name := 'SCenter';
  Texts[25].Res := @SRight; Texts[25].Name := 'SRight';
  Texts[26].Res := @STextColor; Texts[26].Name := 'STextColor';
  Texts[27].Res := @SBackColor; Texts[27].Name := 'SBackColor';
  Texts[28].Res := @SBold; Texts[28].Name := 'SBold';
  Texts[29].Res := @SItalic; Texts[29].Name := 'SItalic';
  Texts[30].Res := @SFontSize; Texts[30].Name := 'SFontSize';
  Texts[31].Res := @SControl; Texts[31].Name := 'SControl';
  Texts[32].Res := @SNoControl; Texts[32].Name := 'SNoControl';
  Texts[33].Res := @SEditClass; Texts[33].Name := 'SEditClass';
  Texts[34].Res := @SPickList; Texts[34].Name := 'SPickList';
  Texts[35].Res := @SPlace; Texts[35].Name := 'SPlace';
  Texts[36].Res := @SMarginsStart; Texts[36].Name := 'SMarginsStart';
  Texts[37].Res := @SMarginsEnd; Texts[37].Name := 'SMarginsEnd';
  Texts[38].Res := @SMarginLeft; Texts[38].Name := 'SMarginLeft';
  Texts[39].Res := @SMarginTop; Texts[39].Name := 'SMarginTop';
  Texts[40].Res := @SMarginRight; Texts[40].Name := 'SMarginRight';
  Texts[41].Res := @SMarginBottom; Texts[41].Name := 'SMarginBottom';
  Texts[42].Res := @SFill; Texts[42].Name := 'SFill';
  Texts[43].Res := @SFillWidth; Texts[43].Name := 'SFillWidth';
  Texts[44].Res := @SColumnWidth; Texts[44].Name := 'SColumnWidth';
  Texts[45].Res := @SRowHeight; Texts[45].Name := 'SRowHeight';
  Texts[46].Res := @SPercent; Texts[46].Name := 'SPercent';
  Texts[47].Res := @SPixels; Texts[47].Name := 'SPixels';
  Texts[48].Res := @SAuto; Texts[48].Name := 'SAuto';
  Texts[49].Res := @SGridLines; Texts[49].Name := 'SGridLines';
  Texts[50].Res := @SOneControl; Texts[50].Name := 'SOneControl';
  RegisterLangStrings('Vcl.GridPanel.Design', Texts);

finalization
  { the strings live in this package: off the registry before it is unloaded }
  UnregisterLangStrings(Texts);

end.
