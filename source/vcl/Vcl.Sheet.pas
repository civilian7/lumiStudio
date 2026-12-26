unit Vcl.Sheet;

{ A spreadsheet that works as Excel does: TSpreadsheet has a workbook (Data.Sheet.Book), its cells (Vcl.SheetGrid), the
  name box and the formula bar over them, the tabs of the sheets under them, and a tool bar. It reads and writes .xlsx. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.Controls,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.FontTypes,
  Vcl.Panel,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Buttons,
  Vcl.Tabs,
  Vcl.Bar,
  Vcl.SheetGrid,
  Vcl.SheetDialogs,
  Data.Sheet.Types,
  Data.Sheet.Book;
{$ENDREGION}

type
  { the name of the active cell; another one typed goes there }
  TSheetNameBox = class(TEdit)
  strict private
    FOnAccept: TNotifyEvent;
    FOnCancel: TNotifyEvent;
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
  public
    property OnAccept: TNotifyEvent read FOnAccept write FOnAccept;
    property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
  end;

  TSheetTabs = class(TTabSet)
  strict private
    FOnTabMenu: TNotifyEvent;
    FOnTabMoved: TNotifyEvent;
    FFrom: Integer;
    FTo: Integer;
  protected
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
  public
    function TabUnder(AX, AY: Integer): Integer;
    property MovedFrom: Integer read FFrom;
    property MovedTo: Integer read FTo;
    property OnTabMenu: TNotifyEvent read FOnTabMenu write FOnTabMenu;
    property OnTabMoved: TNotifyEvent read FOnTabMoved write FOnTabMoved;
  end;

  TSpreadsheet = class(TPanel)
  strict private
    FBook: TSheetBook;
    FGrid: TSheetGrid;
    FTools: TToolBar;
    FTop: TPanel;
    FNameBox: TSheetNameBox;
    FFormulaBar: TSheetInput;
    FBottom: TPanel;
    FTabs: TSheetTabs;
    FAddButton: TButton;
    FTotals: TLabel;
    FCellMenu: TPopupMenu;
    FTabMenu: TPopupMenu;
    FFileName: string;
    FFinder: TSheetFindDialog;
    FIsShowing: Boolean;
    FOnChange: TNotifyEvent;
    FOnSelectionChange: TNotifyEvent;
    FUndoItem: TToolItem;
    FRedoItem: TToolItem;

    function GetModified: Boolean;
    procedure SetModified(AValue: Boolean);
    function GetReadOnly: Boolean;
    procedure SetReadOnly(AValue: Boolean);
    function GetZoom: Integer;
    procedure SetZoom(AValue: Integer);
    function GetShowToolBar: Boolean;
    procedure SetShowToolBar(AValue: Boolean);
    function GetShowFormulaBar: Boolean;
    procedure SetShowFormulaBar(AValue: Boolean);
    function GetShowTabs: Boolean;
    procedure SetShowTabs(AValue: Boolean);
    function GetSheet: TSheet;
    procedure SetSheet(AValue: TSheet);

    procedure BookChanged(Sender: TObject);
    procedure CellsSelected(Sender: TObject);
    procedure EditGoesOn(Sender: TObject);
    procedure SayProblem(Sender: TObject; const AText: string);
    procedure ShowCellMenu(Sender: TObject);
    procedure ShowTabMenu(Sender: TObject);
    procedure SheetKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure TabChanges(Sender: TObject; NewTab: Integer; var AllowChange: Boolean);
    procedure TabDoubleClicked(Sender: TObject);
    procedure TabMoved(Sender: TObject);
    procedure AddClicked(Sender: TObject);
    procedure NameAccepted(Sender: TObject);
    procedure NameCancelled(Sender: TObject);
    procedure FontNamed(Sender: TObject; const AName: string);
    procedure FontSized(Sender: TObject; ASize: Double);
    procedure FeatureToggled(Sender: TObject; AFeature: TFontFeature; AOn: Boolean);
    procedure ColorPicked(Sender: TObject; AKind: TColorKind; AColor: TColor);

    procedure FillTools;
    procedure ShowState;
    procedure ShowTotals;
    procedure PlaceTabs;
    procedure ShowTabItems;
    procedure FormatAs(const AFormat: string);
    procedure ChangeDecimals(ABy: Integer);
    procedure Attempt(const AAction: TProc);
  protected
    procedure Resize; override;
    procedure DoEnter; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { an empty workbook }
    procedure NewBook;
    { .xlsx; what of it cannot be kept is in Book.Losses }
    procedure LoadFromFile(const AFileName: string);
    procedure SaveToFile(const AFileName: string);

    procedure AddNewSheet;
    procedure DeleteThisSheet;
    procedure RenameThisSheet;
    { 'B2', 'B2:C5', 'Sheet2!A1' or a name; False when there is no such place }
    function GoToPlace(const AText: string): Boolean;
    procedure AskFind(AIsReplacing: Boolean = False);
    { the format of the selected cells }
    procedure AskFormat;

    property Book: TSheetBook read FBook;
    property Grid: TSheetGrid read FGrid;
    property ToolBar: TToolBar read FTools;
    property Sheet: TSheet read GetSheet write SetSheet;
    property FileName: string read FFileName;
    property Modified: Boolean read GetModified write SetModified;
  published
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly default False;
    property ShowToolBar: Boolean read GetShowToolBar write SetShowToolBar default True;
    property ShowFormulaBar: Boolean read GetShowFormulaBar write SetShowFormulaBar default True;
    property ShowTabs: Boolean read GetShowTabs write SetShowTabs default True;
    { in percent }
    property Zoom: Integer read GetZoom write SetZoom default 100;
    { a cell, a style, a sheet: anything of the workbook }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnSelectionChange: TNotifyEvent read FOnSelectionChange write FOnSelectionChange;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.Math,
  System.StrUtils,
  Vcl.Dialogs,
  Vcl.InputDialog,
  Vcl.TabStyleRenderer,
  Vcl.Svg,
  Vcl.Canvas,
  Data.Sheet.Formats,
  Data.Sheet.Formulas,
  Data.Sheet.Xlsx;
{$ENDREGION}

resourcestring
  SSheetUndo = '실행 취소';
  SSheetRedo = '다시 실행';
  SSheetCut = '잘라내기';
  SSheetCopy = '복사';
  SSheetPaste = '붙여넣기';
  SSheetPasteValues = '값 붙여넣기';
  SSheetPasteFormulas = '수식 붙여넣기';
  SSheetPasteStyles = '서식 붙여넣기';
  SSheetInsert = '삽입';
  SSheetDelete = '삭제';
  SSheetInsertRows = '행 삽입';
  SSheetInsertCols = '열 삽입';
  SSheetDeleteRows = '행 삭제';
  SSheetDeleteCols = '열 삭제';
  SSheetClear = '내용 지우기';
  SSheetSort = '정렬';
  SSheetSortUp = '오름차순 정렬';
  SSheetSortDown = '내림차순 정렬';
  SSheetHide = '숨기기';
  SSheetShow = '숨기기 취소';
  SSheetFit = '자동 맞춤';
  SSheetFormat = '표시 형식';
  SSheetCellFormat = '셀 서식...';
  SSheetMoreFormats = '기타 표시 형식...';
  SSheetFreeze = '틀 고정';
  SSheetUnfreeze = '틀 고정 취소';
  SSheetMerge = '병합하고 가운데 맞춤';
  SSheetWrap = '자동 줄 바꿈';
  SSheetLeft = '왼쪽 맞춤';
  SSheetCenter = '가운데 맞춤';
  SSheetRight = '오른쪽 맞춤';
  SSheetTop = '위쪽 맞춤';
  SSheetMiddle = '세로 가운데 맞춤';
  SSheetBottom = '아래쪽 맞춤';
  SSheetBorders = '테두리';
  SSheetBorderAll = '모든 테두리';
  SSheetBorderOutline = '바깥쪽 테두리';
  SSheetBorderThick = '굵은 바깥쪽 테두리';
  SSheetBorderTop = '위쪽 테두리';
  SSheetBorderBottom = '아래쪽 테두리';
  SSheetBorderLeft = '왼쪽 테두리';
  SSheetBorderRight = '오른쪽 테두리';
  SSheetBorderNone = '테두리 없음';
  SSheetSum = '합계';
  SSheetAverage = '평균';
  SSheetCount = '개수';
  SSheetCountNumbers = '숫자 개수';
  SSheetMaximum = '최대값';
  SSheetMinimum = '최소값';
  SSheetNoPlace = '참조가 잘못되었습니다.';
  SSheetNewTab = '새 시트';
  SSheetRename = '이름 바꾸기';
  SSheetCopySheet = '복사본 만들기';
  SSheetSheetName = '시트 이름';
  SSheetDeleteAsk = '%s 시트를 영구적으로 삭제합니다. 계속하시겠습니까?';
  SSheetGeneral = '일반';
  SSheetNumber = '숫자';
  SSheetCurrency = '통화';
  SSheetDate = '날짜';
  SSheetLongDate = '자세한 날짜';
  SSheetTime = '시간';
  SSheetPercent = '백분율';
  SSheetFraction = '분수';
  SSheetScientific = '지수';
  SSheetText = '텍스트';
  SSheetMoreDecimals = '자릿수 늘림';
  SSheetLessDecimals = '자릿수 줄임';
  SSheetTotals = '평균: %s   개수: %d   합계: %s';
  SSheetOnlyCount = '개수: %d';

{ ---- TSheetNameBox ---- }

procedure TSheetNameBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and Assigned(FOnAccept) then
  begin
    Key := 0;
    FOnAccept(Self);
    Exit;
  end;
  if (Key = VK_ESCAPE) and Assigned(FOnCancel) then
  begin
    Key := 0;
    FOnCancel(Self);
    Exit;
  end;
  inherited;
end;

procedure TSheetNameBox.KeyPress(var Key: Char);
begin
  if (Key = #13) or (Key = #27) then
    Key := #0;
  inherited;
end;

{ ---- TSheetTabs ---- }

function TSheetTabs.TabUnder(AX, AY: Integer): Integer;
begin
  Result := -1;
  for var I := 0 to Items.Count - 1 do
    if TabClientRect(I).Contains(Point(AX, AY)) then
      Exit(I);
end;

procedure TSheetTabs.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  var At := TabUnder(AX, AY);
  FFrom := At;
  if AButton = mbRight then
  begin
    if At >= 0 then
    begin
      TabIndex := At;
      if Assigned(FOnTabMenu) then
        FOnTabMenu(Self);
    end;
    Exit;
  end;
  inherited;
end;

procedure TSheetTabs.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if (AButton <> mbLeft) or (FFrom < 0) then
    Exit;
  FTo := TabUnder(AX, AY);
  if (FTo >= 0) and (FTo <> FFrom) and Assigned(FOnTabMoved) then
    FOnTabMoved(Self);
  FFrom := -1;
end;

{ ---- TSpreadsheet ---- }

constructor TSpreadsheet.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 640;
  Height := 420;
  Caption := '';
  FBook := TSheetBook.Create;
  FBook.StartNew;

  FTools := TToolBar.Create(Self);
  FTools.Parent := Self;
  FTools.Align := alTop;

  FTop := TPanel.Create(Self);
  FTop.Parent := Self;
  FTop.Top := 100;
  FTop.Align := alTop;
  FTop.Height := 28;
  FTop.Caption := '';
  FNameBox := TSheetNameBox.Create(Self);
  FNameBox.Parent := FTop;
  FNameBox.Align := alLeft;
  FNameBox.AlignWithMargins := True;
  FNameBox.Margins.SetBounds(2, 2, 4, 2);
  FNameBox.Width := 110;
  FNameBox.OnAccept := NameAccepted;
  FNameBox.OnCancel := NameCancelled;
  FFormulaBar := TSheetInput.Create(Self);
  FFormulaBar.Parent := FTop;
  FFormulaBar.Align := alClient;
  FFormulaBar.AlignWithMargins := True;
  FFormulaBar.Margins.SetBounds(0, 2, 2, 2);
  FFormulaBar.ScrollBars := ssNone;

  FBottom := TPanel.Create(Self);
  FBottom.Parent := Self;
  FBottom.Align := alBottom;
  FBottom.Height := 28;
  FBottom.Caption := '';
  FTotals := TLabel.Create(Self);
  FTotals.Parent := FBottom;
  FTotals.Align := alRight;
  FTotals.AlignWithMargins := True;
  FTotals.Margins.SetBounds(8, 0, 8, 0);
  FTotals.Layout := svaCenter;
  FTabs := TSheetTabs.Create(Self);
  FTabs.Parent := FBottom;
  FTabs.Align := alLeft;
  FTabs.Left := 0;
  FTabs.Position := tbpBottom;
  FTabs.TabStop := False;
  FTabs.OnChange := TabChanges;
  FTabs.OnDblClick := TabDoubleClicked;
  FTabs.OnTabMenu := ShowTabMenu;
  FTabs.OnTabMoved := TabMoved;
  FAddButton := TButton.Create(Self);
  FAddButton.Parent := FBottom;
  FAddButton.Align := alLeft;
  FAddButton.Left := 1000;
  FAddButton.AlignWithMargins := True;
  FAddButton.Margins.SetBounds(2, 2, 2, 2);
  FAddButton.Width := 28;
  FAddButton.Caption := '+';
  FAddButton.Hint := SSheetNewTab;
  FAddButton.ShowHint := True;
  FAddButton.TabStop := False;
  FAddButton.OnClick := AddClicked;

  FGrid := TSheetGrid.Create(Self);
  FGrid.Parent := Self;
  FGrid.Align := alClient;
  FGrid.Bar := FFormulaBar;
  FGrid.OnSelect := CellsSelected;
  FGrid.OnEditing := EditGoesOn;
  FGrid.OnProblem := SayProblem;
  FGrid.OnMenu := ShowCellMenu;
  FGrid.OnSheetKey := SheetKey;
  FCellMenu := TPopupMenu.Create(Self);
  FTabMenu := TPopupMenu.Create(Self);
  FillTools;
  FBook.OnChange := BookChanged;
  ShowTabItems;
  FGrid.ShowBook(FBook);
end;

destructor TSpreadsheet.Destroy;
begin
  if FBook <> nil then
    FBook.OnChange := nil;
  FreeAndNil(FFinder);
  { the cells go first, then what they showed }
  FreeAndNil(FGrid);
  FBook.Free;
  inherited;
end;

procedure TSpreadsheet.DoEnter;
begin
  inherited;
  if Focused and FGrid.CanFocus then
    FGrid.SetFocus;
end;

procedure TSpreadsheet.Attempt(const AAction: TProc);
begin
  if ReadOnly then
    Exit;
  try
    AAction();
  except
    on E: ESpreadsheet do
      SayProblem(Self, E.Message);
  end;
end;

procedure TSpreadsheet.SayProblem(Sender: TObject; const AText: string);
begin
  MessageDlg(AText, mtWarning, [mbOK], 0);
end;

{ ---- files ---- }

procedure TSpreadsheet.NewBook;
begin
  FGrid.EndEdit(False);
  if FFinder <> nil then
    FFinder.ForgetHits;
  FGrid.ShowBook(nil);
  FBook.OnChange := nil;
  try
    FBook.StartNew;
  finally
    FBook.OnChange := BookChanged;
  end;
  FFileName := '';
  ShowTabItems;
  FGrid.ShowBook(FBook);
  ShowState;
end;

procedure TSpreadsheet.LoadFromFile(const AFileName: string);
begin
  FGrid.EndEdit(False);
  if FFinder <> nil then
    FFinder.ForgetHits;
  { the sheets it shows go away }
  FGrid.ShowBook(nil);
  FBook.OnChange := nil;
  try
    LoadXlsx(FBook, AFileName);
    FFileName := AFileName;
  finally
    FBook.OnChange := BookChanged;
    ShowTabItems;
    FGrid.ShowBook(FBook);
    ShowState;
  end;
end;

procedure TSpreadsheet.SaveToFile(const AFileName: string);
begin
  if not FGrid.EndEdit(True) then
    Abort;
  FBook.ActiveAt := FBook.IndexOf(FGrid.Sheet);
  FGrid.MeasureRows;
  SaveXlsx(FBook, AFileName);
  FFileName := AFileName;
  FBook.IsModified := False;
end;

{ ---- what is shown ---- }

procedure TSpreadsheet.BookChanged(Sender: TObject);
begin
  ShowTabItems;
  if FBook.IndexOf(FGrid.Sheet) < 0 then
  begin
    if FFinder <> nil then
      FFinder.ForgetHits;
    FGrid.ForgetSheet(FGrid.Sheet);
    FGrid.ShowSheet(FBook.Sheet(EnsureRange(FTabs.TabIndex, 0, FBook.SheetCount - 1)));
  end
  else
    FGrid.BookChanged;
  ShowState;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TSpreadsheet.CellsSelected(Sender: TObject);
begin
  ShowState;
  if Assigned(FOnSelectionChange) then
    FOnSelectionChange(Self);
end;

procedure TSpreadsheet.EditGoesOn(Sender: TObject);
begin
  if not FGrid.IsEditing then
    ShowState;
end;

{ as wide as they are, with the button for one more behind them }
procedure TSpreadsheet.PlaceTabs;
begin
  if (FTabs = nil) or (FAddButton = nil) then
    Exit;
  var Room := FBottom.Width - FAddButton.Width - FTotals.Width - MulDiv(24, CurrentPPI, 96);
  FTabs.Width := EnsureRange(FTabs.TotalWidth + 2, 20, Max(20, Room));
end;

procedure TSpreadsheet.Resize;
begin
  inherited;
  PlaceTabs;
end;

procedure TSpreadsheet.ShowTabItems;
begin
  FIsShowing := True;
  try
    var IsSame := FTabs.Items.Count = FBook.SheetCount;
    if IsSame then
      for var I := 0 to FBook.SheetCount - 1 do
        IsSame := IsSame and (FTabs.Items[I].Caption = FBook.Sheet(I).Name);
    if not IsSame then
    begin
      FTabs.Items.BeginUpdate;
      try
        FTabs.Items.Clear;
        for var I := 0 to FBook.SheetCount - 1 do
          FTabs.Items.Add(FBook.Sheet(I).Name);
      finally
        FTabs.Items.EndUpdate;
      end;
    end;
    var At := FBook.IndexOf(FGrid.Sheet);
    if At < 0 then
      At := EnsureRange(FBook.ActiveAt, 0, FBook.SheetCount - 1);
    if FTabs.TabIndex <> At then
      FTabs.TabIndex := At;
  finally
    FIsShowing := False;
  end;
  PlaceTabs;
end;

procedure TSpreadsheet.ShowState;
begin
  if (FGrid = nil) or (FGrid.Sheet = nil) or (csDestroying in ComponentState) then
    Exit;
  FIsShowing := True;
  try
    var At := FBook.IndexOf(FGrid.Sheet);
    if (At >= 0) and (FTabs.TabIndex <> At) then
      FTabs.TabIndex := At;
    FNameBox.Text := CellName(FGrid.ActiveRow, FGrid.ActiveCol);
    for var Item in FBook.Names do
    begin
      var Area: TSheetArea;
      var Mark := Item.Text.LastIndexOf('!');
      if Item.IsHidden or not TryArea(StringReplace(Copy(Item.Text, Mark + 2, MaxInt), '$', '', [rfReplaceAll]), Area) then
        Continue;
      if (Area.Address = FGrid.CurrentArea.Address) and (Mark > 0) and
        SameText(Copy(Item.Text, 1, Mark).TrimLeft(['=']), QuotedSheet(FGrid.Sheet.Name)) then
        FNameBox.Text := Item.Name;
    end;
    if not FGrid.IsEditing then
      FFormulaBar.Text := FBook.EditText(FGrid.Sheet, FGrid.ActiveRow, FGrid.ActiveCol);
    FFormulaBar.ReadOnly := ReadOnly;
    var Style := FGrid.Sheet.Style[FGrid.ActiveRow, FGrid.ActiveCol];
    FTools.SetFontName(Style.FontName);
    FTools.SetFontSize(Style.FontSize);
    var Features: TFontFeatures := [];
    if Style.Bold then
      Include(Features, ffBold);
    if Style.Italic then
      Include(Features, ffItalic);
    if Style.Underline then
      Include(Features, ffUnderline);
    if Style.Strike then
      Include(Features, ffStrikeout);
    FTools.SetFeatures(Features);
    FUndoItem.Enabled := FBook.CanUndo and not ReadOnly;
    FRedoItem.Enabled := FBook.CanRedo and not ReadOnly;
  finally
    FIsShowing := False;
  end;
  ShowTotals;
end;

{ of the selected cells, under them }
procedure TSpreadsheet.ShowTotals;
begin
  var Count := 0;
  var Numbers := 0;
  var Sum := 0.0;
  var Cells := FGrid.Sheet;
  for var Area in FGrid.Areas do
    for var I := Area.Top to Min(Area.Bottom, Cells.UsedRows - 1) do
      for var J := Area.Left to Min(Area.Right, Cells.UsedCols - 1) do
      begin
        var Value := Cells.ValueAt(I, J);
        if Value^.IsEmpty then
          Continue;
        Inc(Count);
        if Value^.Kind = svNumber then
        begin
          Inc(Numbers);
          Sum := Sum + Value^.Number;
        end;
      end;
  var Text := '';
  if (Count > 1) and (Numbers > 0) then
  begin
    { in the format of the active cell }
    var Format := Cells.Style[FGrid.ActiveRow, FGrid.ActiveCol].NumberFormat;
    Text := System.SysUtils.Format(SSheetTotals, [ShowValue(TSheetValue.OfNumber(Sum / Numbers), Format), Count,
      ShowValue(TSheetValue.OfNumber(Sum), Format)]);
  end
  else if Count > 1 then
    Text := System.SysUtils.Format(SSheetOnlyCount, [Count]);
  FTotals.Caption := Text;
  PlaceTabs;
end;

{ ---- the tool bar ---- }

procedure TSpreadsheet.FillTools;
begin
  FUndoItem := FTools.AddButton('undo', procedure begin FGrid.UndoLast; end);
  FUndoItem.Hint := SSheetUndo + ' (Ctrl+Z)';
  FRedoItem := FTools.AddButton('redo', procedure begin FGrid.RedoLast; end);
  FRedoItem.Hint := SSheetRedo + ' (Ctrl+Y)';
  FTools.AddSeparator;
  FTools.AddFontNameCombo;
  FTools.AddFontSizeCombo;
  FTools.AddFontFeatures([ffBold, ffItalic, ffUnderline, ffStrikeout]);
  FTools.AddColorPicker(ckBackground);
  FTools.AddColorPicker(ckForeground);
  FTools.OnFontNameChange := FontNamed;
  FTools.OnFontSizeChange := FontSized;
  FTools.OnFeatureToggle := FeatureToggled;
  FTools.OnColorChange := ColorPicked;

  var Borders := FTools.AddSplitButton('border-all', procedure begin FGrid.BorderSelected(bpAll); end);
  Borders.Hint := SSheetBorders;
  Borders.AddItem(SSheetBorderBottom, 'border-bottom', clNone, procedure begin FGrid.BorderSelected(bpBottom); end);
  Borders.AddItem(SSheetBorderTop, 'border-top', clNone, procedure begin FGrid.BorderSelected(bpTop); end);
  Borders.AddItem(SSheetBorderLeft, 'border-left', clNone, procedure begin FGrid.BorderSelected(bpLeft); end);
  Borders.AddItem(SSheetBorderRight, 'border-right', clNone, procedure begin FGrid.BorderSelected(bpRight); end);
  Borders.AddItem(SSheetBorderNone, 'border-none', clNone, procedure begin FGrid.BorderSelected(bpNone); end);
  Borders.AddItem(SSheetBorderAll, 'border-all', clNone, procedure begin FGrid.BorderSelected(bpAll); end);
  Borders.AddItem(SSheetBorderOutline, 'border-outer', clNone, procedure begin FGrid.BorderSelected(bpOutline); end);
  Borders.AddItem(SSheetBorderThick, 'border-outer', clNone, procedure begin FGrid.BorderSelected(bpOutline, slMedium); end);
  FTools.AddSeparator;

  var Side := procedure(const AIcon, AHint: string; ASide: TSheetHAlign)
    begin
      FTools.AddButton(AIcon,
        procedure
        begin
          { once more takes it back }
          var IsOn := FGrid.Sheet.Style[FGrid.ActiveRow, FGrid.ActiveCol].HAlign = ASide;
          FGrid.StyleSelected(
            procedure(var AStyle: TSheetStyle)
            begin
              AStyle.HAlign := if IsOn then haGeneral else ASide;
            end);
        end).Hint := AHint;
    end;
  Side('text-align-left', SSheetLeft, haLeft);
  Side('text-align-center', SSheetCenter, haCenter);
  Side('text-align-right', SSheetRight, haRight);
  var Upright := procedure(const AIcon, AHint: string; APlace: TSheetVAlign)
    begin
      FTools.AddButton(AIcon,
        procedure
        begin
          FGrid.StyleSelected(
            procedure(var AStyle: TSheetStyle)
            begin
              AStyle.VAlign := APlace;
            end);
        end).Hint := AHint;
    end;
  Upright('align-top', SSheetTop, vaTop);
  Upright('align-center-v', SSheetMiddle, vaMiddle);
  Upright('align-bottom', SSheetBottom, vaBottom);
  FTools.AddButton('wrap',
    procedure
    begin
      var IsOn := not FGrid.Sheet.Style[FGrid.ActiveRow, FGrid.ActiveCol].Wrap;
      FGrid.StyleSelected(
        procedure(var AStyle: TSheetStyle)
        begin
          AStyle.Wrap := IsOn;
        end);
    end).Hint := SSheetWrap;
  FTools.AddButton('table-merge', procedure begin FGrid.ToggleMerge; end).Hint := SSheetMerge;
  FTools.AddSeparator;

  var Formats := FTools.AddDropdown(SSheetFormat);
  var Offer := procedure(const ACaption, AFormat: string)
    begin
      Formats.AddItem(ACaption, '', clNone, procedure begin FormatAs(AFormat); end);
    end;
  Offer(SSheetGeneral, 'General');
  Offer(SSheetNumber, '#,##0');
  Offer(SSheetCurrency, '"₩"#,##0;[Red]-"₩"#,##0');
  Offer(SSheetDate, 'yyyy-mm-dd');
  Offer(SSheetLongDate, 'yyyy"년" m"월" d"일" dddd');
  Offer(SSheetTime, 'h:mm:ss');
  Offer(SSheetPercent, '0%');
  Offer(SSheetFraction, '# ?/?');
  Offer(SSheetScientific, '0.00E+00');
  Offer(SSheetText, '@');
  Formats.AddSeparator;
  Formats.AddItem(SSheetMoreDecimals, '', clNone, procedure begin ChangeDecimals(1); end);
  Formats.AddItem(SSheetLessDecimals, '', clNone, procedure begin ChangeDecimals(-1); end);
  Formats.AddItem(SSheetMoreFormats, '', clNone, procedure begin AskFormat; end);
  FTools.AddSeparator;

  TSvgIconRegistry.Add('sheet-sum', 'M18 7V4H6l7 8-7 8h12v-3', 24, 24, SVG_ICON_STROKE);
  var Sums := FTools.AddSplitButton('sheet-sum', procedure begin FGrid.AutoSum; end);
  Sums.Hint := SSheetSum + ' (Alt+=)';
  Sums.AddItem(SSheetSum, '', clNone, procedure begin FGrid.AutoSum; end);
  Sums.AddItem(SSheetAverage, '', clNone, procedure begin FGrid.AutoSum('AVERAGE'); end);
  Sums.AddItem(SSheetCountNumbers, '', clNone, procedure begin FGrid.AutoSum('COUNT'); end);
  Sums.AddItem(SSheetMaximum, '', clNone, procedure begin FGrid.AutoSum('MAX'); end);
  Sums.AddItem(SSheetMinimum, '', clNone, procedure begin FGrid.AutoSum('MIN'); end);
  var Sorts := FTools.AddSplitButton('sort', procedure begin FGrid.SortHere(False); end);
  Sorts.Hint := SSheetSort;
  Sorts.AddItem(SSheetSortUp, '', clNone, procedure begin FGrid.SortHere(False); end);
  Sorts.AddItem(SSheetSortDown, '', clNone, procedure begin FGrid.SortHere(True); end);
end;

procedure TSpreadsheet.FontNamed(Sender: TObject; const AName: string);
begin
  if FIsShowing then
    Exit;
  var Chosen := AName;
  FGrid.StyleSelected(
    procedure(var AStyle: TSheetStyle)
    begin
      AStyle.FontName := Chosen;
    end);
end;

procedure TSpreadsheet.FontSized(Sender: TObject; ASize: Double);
begin
  if FIsShowing or (ASize < 1) then
    Exit;
  var Chosen := Min(409, ASize);
  FGrid.StyleSelected(
    procedure(var AStyle: TSheetStyle)
    begin
      AStyle.FontSize := Chosen;
    end);
end;

procedure TSpreadsheet.FeatureToggled(Sender: TObject; AFeature: TFontFeature; AOn: Boolean);
begin
  if FIsShowing then
    Exit;
  var Feature := AFeature;
  var IsOn := AOn;
  FGrid.StyleSelected(
    procedure(var AStyle: TSheetStyle)
    begin
      case Feature of
        ffBold: AStyle.Bold := IsOn;
        ffItalic: AStyle.Italic := IsOn;
        ffUnderline: AStyle.Underline := IsOn;
        ffStrikeout: AStyle.Strike := IsOn;
      end;
    end);
end;

procedure TSpreadsheet.ColorPicked(Sender: TObject; AKind: TColorKind; AColor: TColor);
begin
  if FIsShowing then
    Exit;
  var Chosen := SheetColorOf(AColor);
  var IsFill := AKind = ckBackground;
  FGrid.StyleSelected(
    procedure(var AStyle: TSheetStyle)
    begin
      if IsFill then
        AStyle.Fill := Chosen
      else
        AStyle.FontColor := Chosen;
    end);
end;

procedure TSpreadsheet.FormatAs(const AFormat: string);
begin
  var Chosen := AFormat;
  FGrid.StyleSelected(
    procedure(var AStyle: TSheetStyle)
    begin
      AStyle.NumberFormat := Chosen;
    end);
end;

{ one digit more or less behind the point, in each part of the format }
procedure TSpreadsheet.ChangeDecimals(ABy: Integer);
begin
  var Format := FGrid.Sheet.Style[FGrid.ActiveRow, FGrid.ActiveCol].NumberFormat;
  if (Format = '') or SameText(Format, 'General') then
  begin
    { as many as are shown now }
    var Shown := FGrid.Sheet.ShownText(FGrid.ActiveRow, FGrid.ActiveCol);
    var Point := Pos('.', Shown);
    var Digits := if Point = 0 then 0 else Length(Shown) - Point;
    Format := if Digits = 0 then '0' else '0.' + StringOfChar('0', Digits);
  end;
  var Changed := '';
  var IsQuoted := False;
  var IsDone := False;
  var I := 1;
  while I <= Length(Format) do
  begin
    var Letter := Format[I];
    if Letter = '"' then
      IsQuoted := not IsQuoted;
    if Letter = ';' then
      IsDone := False;
    var IsLastDigit := not IsQuoted and not IsDone and CharInSet(Letter, ['0', '#', '?']) and
      ((I = Length(Format)) or not CharInSet(Format[I + 1], ['0', '#', '?', ',', '.']));
    if IsLastDigit then
    begin
      IsDone := True;
      var Point := Changed.LastIndexOf('.') + 1;
      var HasPoint := (Point > 0) and (Pos(';', Copy(Changed, Point, MaxInt)) = 0);
      if ABy > 0 then
        Changed := Changed + Letter + (if HasPoint then '0' else '.0')
      else if not HasPoint then
        Changed := Changed + Letter
      else if Changed.EndsWith('.') then
        Delete(Changed, Length(Changed), 1);
    end
    else
      Changed := Changed + Letter;
    Inc(I);
  end;
  FormatAs(Changed);
end;

procedure TSpreadsheet.AskFormat;
begin
  if not ReadOnly and FGrid.EndEdit(True) then
    TSheetFormatDialog.Execute(FGrid);
end;

{ ---- the menus ---- }

procedure TSpreadsheet.ShowCellMenu(Sender: TObject);
begin
  FCellMenu.Clear;
  var Area := FGrid.CurrentArea;
  var IsRows := Area.ColCount >= SheetColLimit;
  var IsCols := Area.RowCount >= SheetRowLimit;
  if not ReadOnly then
    FCellMenu.AddItem(SSheetCut, procedure(ASender: TObject) begin FGrid.CopySelection(True); end, 'Ctrl+X', 'cut');
  FCellMenu.AddItem(SSheetCopy, procedure(ASender: TObject) begin FGrid.CopySelection; end, 'Ctrl+C', 'copy');
  if not ReadOnly then
  begin
    FCellMenu.AddItem(SSheetPaste, procedure(ASender: TObject) begin FGrid.PasteHere; end, 'Ctrl+V', 'paste');
    FCellMenu.AddItem(SSheetPasteValues, procedure(ASender: TObject) begin FGrid.PasteHere(pkValues); end, 'Ctrl+Shift+V');
    FCellMenu.AddItem(SSheetPasteFormulas, procedure(ASender: TObject) begin FGrid.PasteHere(pkFormulas); end);
    FCellMenu.AddItem(SSheetPasteStyles, procedure(ASender: TObject) begin FGrid.PasteHere(pkStyles); end);
    FCellMenu.AddSeparator;
    if IsRows then
    begin
      FCellMenu.AddItem(SSheetInsert, procedure(ASender: TObject) begin FGrid.InsertRowsHere; end);
      FCellMenu.AddItem(SSheetDelete, procedure(ASender: TObject) begin FGrid.DeleteRowsHere; end);
    end
    else if IsCols then
    begin
      FCellMenu.AddItem(SSheetInsert, procedure(ASender: TObject) begin FGrid.InsertColsHere; end);
      FCellMenu.AddItem(SSheetDelete, procedure(ASender: TObject) begin FGrid.DeleteColsHere; end);
    end
    else
    begin
      FCellMenu.AddItem(SSheetInsertRows, procedure(ASender: TObject) begin FGrid.InsertRowsHere; end, '', 'table-row-above');
      FCellMenu.AddItem(SSheetInsertCols, procedure(ASender: TObject) begin FGrid.InsertColsHere; end, '', 'table-column-left');
      FCellMenu.AddItem(SSheetDeleteRows, procedure(ASender: TObject) begin FGrid.DeleteRowsHere; end, '', 'table-row-delete');
      FCellMenu.AddItem(SSheetDeleteCols, procedure(ASender: TObject) begin FGrid.DeleteColsHere; end, '', 'table-column-delete');
    end;
    FCellMenu.AddItem(SSheetClear, procedure(ASender: TObject) begin FGrid.ClearSelected; end, 'Del', 'eraser');
    FCellMenu.AddSeparator;
    if IsRows or IsCols then
    begin
      var OfRows := IsRows;
      FCellMenu.AddItem(SSheetHide, procedure(ASender: TObject) begin FGrid.HideHere(OfRows, True); end);
      FCellMenu.AddItem(SSheetShow, procedure(ASender: TObject) begin FGrid.HideHere(OfRows, False); end);
      FCellMenu.AddItem(SSheetFit,
        procedure(ASender: TObject)
        begin
          if OfRows then
            FGrid.FitRows
          else
            FGrid.FitCols;
        end);
      FCellMenu.AddSeparator;
    end;
    FCellMenu.AddItem(SSheetSortUp, procedure(ASender: TObject) begin FGrid.SortHere(False); end);
    FCellMenu.AddItem(SSheetSortDown, procedure(ASender: TObject) begin FGrid.SortHere(True); end);
    FCellMenu.AddSeparator;
    FCellMenu.AddItem(SSheetCellFormat, procedure(ASender: TObject) begin AskFormat; end, 'Ctrl+1');
    var IsFrozen := (FGrid.Sheet.Layout.FrozenRows > 0) or (FGrid.Sheet.Layout.FrozenCols > 0);
    FCellMenu.AddItem(if IsFrozen then SSheetUnfreeze else SSheetFreeze, procedure(ASender: TObject) begin FGrid.FreezeHere; end);
  end;
  var Spot := Mouse.CursorPos;
  FCellMenu.Popup(Spot.X, Spot.Y);
end;

procedure TSpreadsheet.ShowTabMenu(Sender: TObject);
begin
  if ReadOnly then
    Exit;
  FTabMenu.Clear;
  FTabMenu.AddItem(SSheetInsert, procedure(ASender: TObject) begin AddNewSheet; end);
  FTabMenu.AddItem(SSheetDelete, procedure(ASender: TObject) begin DeleteThisSheet; end);
  FTabMenu.AddItem(SSheetRename, procedure(ASender: TObject) begin RenameThisSheet; end);
  FTabMenu.AddItem(SSheetCopySheet,
    procedure(ASender: TObject)
    begin
      Attempt(
        procedure
        begin
          Sheet := FBook.CopySheet(Sheet);
        end);
    end);
  var Spot := Mouse.CursorPos;
  FTabMenu.Popup(Spot.X, Spot.Y);
end;

{ ---- the sheets ---- }

procedure TSpreadsheet.TabChanges(Sender: TObject; NewTab: Integer; var AllowChange: Boolean);
begin
  if FIsShowing or (NewTab < 0) or (NewTab >= FBook.SheetCount) then
    Exit;
  { a formula that is typed may point at another sheet }
  if FGrid.IsEditing and not FFormulaBar.Text.StartsWith('=') and not FGrid.EndEdit(True) then
  begin
    AllowChange := False;
    Exit;
  end;
  FIsShowing := True;
  try
    FGrid.ShowSheet(FBook.Sheet(NewTab));
  finally
    FIsShowing := False;
  end;
  FBook.ActiveAt := NewTab;
  if not FGrid.IsEditing and FGrid.CanFocus then
    FGrid.SetFocus;
end;

procedure TSpreadsheet.TabDoubleClicked(Sender: TObject);
begin
  RenameThisSheet;
end;

procedure TSpreadsheet.TabMoved(Sender: TObject);
begin
  Attempt(
    procedure
    begin
      FBook.MoveSheet(FBook.Sheet(FTabs.MovedFrom), FTabs.MovedTo);
    end);
end;

procedure TSpreadsheet.AddClicked(Sender: TObject);
begin
  AddNewSheet;
end;

procedure TSpreadsheet.AddNewSheet;
begin
  if not FGrid.EndEdit(True) then
    Exit;
  Attempt(
    procedure
    begin
      Sheet := FBook.AddSheet('', FBook.IndexOf(Sheet) + 1);
    end);
end;

procedure TSpreadsheet.DeleteThisSheet;
begin
  if not FGrid.EndEdit(True) then
    Exit;
  Attempt(
    procedure
    begin
      var Gone := Sheet;
      { an empty one goes without a question }
      if (Gone.UsedRows > 0) and
        (MessageDlg(Format(SSheetDeleteAsk, [Gone.Name]), mtConfirmation, [mbOK, mbCancel], 0) <> mrOk) then
        Exit;
      FBook.DeleteSheet(Gone);
    end);
end;

procedure TSpreadsheet.RenameThisSheet;
begin
  if ReadOnly or not FGrid.EndEdit(True) then
    Exit;
  var Name := Sheet.Name;
  if InputQuery(SSheetRename, SSheetSheetName, Name) then
    Attempt(
      procedure
      begin
        FBook.RenameSheet(Sheet, Name);
      end);
end;

function TSpreadsheet.GetSheet: TSheet;
begin
  Result := FGrid.Sheet;
end;

procedure TSpreadsheet.SetSheet(AValue: TSheet);
begin
  if AValue = nil then
    Exit;
  FGrid.ShowSheet(AValue);
  FBook.ActiveAt := FBook.IndexOf(AValue);
  ShowState;
end;

{ ---- going somewhere ---- }

function TSpreadsheet.GoToPlace(const AText: string): Boolean;
begin
  Result := False;
  var Text := Trim(AText);
  for var Item in FBook.Names do
    if SameText(Item.Name, Text) and ((Item.Sheet = nil) or (Item.Sheet = Sheet)) then
      Text := Item.Text;
  Text := Text.TrimLeft(['=']);
  var Target := Sheet;
  var Mark := Text.LastIndexOf('!');
  if Mark > 0 then
  begin
    var Name := Copy(Text, 1, Mark);
    if Name.StartsWith('''') then
      Name := StringReplace(Copy(Name, 2, Length(Name) - 2), '''''', '''', [rfReplaceAll]);
    Target := FBook.FindSheet(Name);
    Delete(Text, 1, Mark + 1);
  end;
  var Area: TSheetArea;
  if (Target = nil) or not TryArea(StringReplace(Text, '$', '', [rfReplaceAll]), Area) then
    Exit;
  Sheet := Target;
  FGrid.SelectArea(Area);
  FGrid.ShowCell(Area.Top, Area.Left);
  Result := True;
end;

procedure TSpreadsheet.NameAccepted(Sender: TObject);
begin
  var Text := Trim(FNameBox.Text);
  if (Text <> '') and not GoToPlace(Text) then
    { a new name for the selection }
    Attempt(
      procedure
      begin
        var Area := FGrid.CurrentArea;
        var First := '$' + ColumnName(Area.Left) + '$' + IntToStr(Area.Top + 1);
        var Last := '$' + ColumnName(Area.Right) + '$' + IntToStr(Area.Bottom + 1);
        FBook.SetName(Text, QuotedSheet(Sheet.Name) + '!' + First + (if Area.IsCell then '' else ':' + Last));
      end);
  NameCancelled(Sender);
end;

procedure TSpreadsheet.NameCancelled(Sender: TObject);
begin
  ShowState;
  if FGrid.CanFocus then
    FGrid.SetFocus;
end;

procedure TSpreadsheet.AskFind(AIsReplacing: Boolean);
begin
  if FFinder = nil then
    FFinder := TSheetFindDialog.CreateFor(FGrid);
  FFinder.ShowFor(AIsReplacing);
end;

procedure TSpreadsheet.SheetKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  var IsCtrl := ssCtrl in Shift;
  var IsShift := ssShift in Shift;
  if IsCtrl and (Key in [VK_NEXT, VK_PRIOR]) then
  begin
    var At := FBook.IndexOf(Sheet) + (if Key = VK_NEXT then 1 else -1);
    if (At >= 0) and (At < FBook.SheetCount) then
      Sheet := FBook.Sheet(At);
  end
  else if IsCtrl and (Key = Ord('F')) then
    AskFind
  else if IsCtrl and (Key = Ord('H')) then
    AskFind(True)
  else if (Key = VK_F4) and IsShift and (FFinder <> nil) then
    FFinder.FindNext(IsCtrl)
  else if (IsCtrl and (Key = Ord('G'))) or ((Key = VK_F5) and not IsCtrl) then
    FNameBox.SetFocus
  else if IsCtrl and (Key = Ord('1')) then
    AskFormat
  else if (Key = VK_F11) and IsShift then
    AddNewSheet
  else
    Exit;
  Key := 0;
end;

{ ---- properties ---- }

function TSpreadsheet.GetModified: Boolean;
begin
  Result := FBook.IsModified;
end;

procedure TSpreadsheet.SetModified(AValue: Boolean);
begin
  FBook.IsModified := AValue;
end;

function TSpreadsheet.GetReadOnly: Boolean;
begin
  Result := FGrid.IsReadOnly;
end;

procedure TSpreadsheet.SetReadOnly(AValue: Boolean);
begin
  if AValue = FGrid.IsReadOnly then
    Exit;
  if AValue then
    FGrid.EndEdit(False);
  FGrid.IsReadOnly := AValue;
  FTools.Enabled := not AValue;
  FAddButton.Enabled := not AValue;
  ShowState;
  FGrid.Invalidate;
end;

function TSpreadsheet.GetZoom: Integer;
begin
  Result := FGrid.Zoom;
end;

procedure TSpreadsheet.SetZoom(AValue: Integer);
begin
  FGrid.Zoom := AValue;
end;

function TSpreadsheet.GetShowToolBar: Boolean;
begin
  Result := FTools.Visible;
end;

procedure TSpreadsheet.SetShowToolBar(AValue: Boolean);
begin
  FTools.Visible := AValue;
end;

function TSpreadsheet.GetShowFormulaBar: Boolean;
begin
  Result := FTop.Visible;
end;

procedure TSpreadsheet.SetShowFormulaBar(AValue: Boolean);
begin
  FTop.Visible := AValue;
end;

function TSpreadsheet.GetShowTabs: Boolean;
begin
  Result := FBottom.Visible;
end;

procedure TSpreadsheet.SetShowTabs(AValue: Boolean);
begin
  FBottom.Visible := AValue;
end;

end.
