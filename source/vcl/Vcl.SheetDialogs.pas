unit Vcl.SheetDialogs;

{ The windows of a spreadsheet: find and replace, which stays open beside the cells, and the format of the selected cells
  (Ctrl+1). Where the cells differ the format window leaves a field open, and only what is chosen there is changed. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.Controls,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Direct2D,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Panel,
  Vcl.Buttons,
  Vcl.CheckControls,
  Vcl.ComboBox,
  Vcl.FontComboBox,
  Vcl.ListBox,
  Vcl.ColorButton,
  Vcl.PageControl,
  Vcl.Samples.Spin,
  Vcl.Tabs,
  Vcl.Grid,
  Vcl.DialogFooter,
  Vcl.SheetGrid,
  Data.Sheet.Types,
  Data.Sheet.FormatKinds,
  Data.Sheet.Book,
  Data.Sheet.Search;
{$ENDREGION}

type
  TSheetFindDialog = class(TReadyDialog)
  strict private
    FGrid: TSheetGrid;
    FTabs: TTabSet;
    FText: TEdit;
    FReplaceLabel: TLabel;
    FReplacement: TEdit;
    FWithin: TComboBox;
    FOrder: TComboBox;
    FLookIn: TComboBox;
    FCase: TCheckBox;
    FWhole: TCheckBox;
    FStatus: TLabel;
    FList: TGrid;
    FFooter: TDialogFooter;
    FReplaceAll: TButton;
    FReplace: TButton;
    FFindAll: TButton;
    FNext: TButton;
    FHits: TArray<TSheetHit>;
    FIsReplacing: Boolean;
    function AddLabel(const ACaption: string; ALeft, ATop, AWidth: Integer): TLabel;
    function AddCombo(const AItems: array of string; ALeft, ATop, AWidth: Integer): TComboBox;
    procedure Arrange;
    procedure TabChanges(Sender: TObject; NewTab: Integer; var AllowChange: Boolean);
    procedure LookInChanged(Sender: TObject);
    procedure HitTextWanted(Sender: TObject; ACol, ARow: Integer; var AText: string);
    procedure HitClicked(Sender: TObject; ACol, ARow: Integer);
    procedure NextClicked(Sender: TObject);
    procedure FindAllClicked(Sender: TObject);
    procedure ReplaceClicked(Sender: TObject);
    procedure ReplaceAllClicked(Sender: TObject);
    procedure FooterClicked(AButton: TDialogButton);
    procedure Say(const AText: string);
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
    procedure DoClose(var AAction: TCloseAction); override;
  public
    constructor CreateFor(AGrid: TSheetGrid); reintroduce;
    procedure ShowFor(AIsReplacing: Boolean);
    { False when nothing is searched yet }
    function Search(out ASearch: TSheetSearch): Boolean;
    procedure FindNext(AIsBack: Boolean);
    { the cells that were found are gone }
    procedure ForgetHits;
  end;

  { the lines a border can be of }
  TSheetLinePicker = class(TCustomControl)
  strict private
    FLine: TSheetBorderStyle;
    FColor: TColor;
    FOnChange: TNotifyEvent;
    function PlaceOf(ALine: TSheetBorderStyle): TRect;
    procedure SetLine(AValue: TSheetBorderStyle);
    procedure SetColor(AValue: TColor);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    function WantKeys: TWantKeys; override;
    property Line: TSheetBorderStyle read FLine write SetLine;
    property Color: TColor read FColor write SetColor;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  TSheetEdgeState = record
    Border: TSheetBorder;
    IsMixed: Boolean;
    IsTouched: Boolean;
  end;
  TSheetEdgeStates = array[TSheetEdge] of TSheetEdgeState;
  TSheetEdgeEvent = procedure(Sender: TObject; AEdge: TSheetEdge) of object;

  { the cells with their lines; a click at a line is for that one }
  TSheetEdgeView = class(TCustomControl)
  strict private
    FEdges: TSheetEdgeStates;
    FHasRows: Boolean;
    FHasCols: Boolean;
    FOnEdge: TSheetEdgeEvent;
    function Inside: TRect;
    function LineOf(AEdge: TSheetEdge; AWidth: Integer): TRect;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    procedure ShowEdges(const AEdges: TSheetEdgeStates; AHasRows, AHasCols: Boolean);
    property OnEdge: TSheetEdgeEvent read FOnEdge write FOnEdge;
  end;

  TSheetStyleField = (sfFormat, sfHAlign, sfVAlign, sfIndent, sfWrap, sfFontName, sfFontSize, sfFontStyle, sfUnderline,
    sfStrike, sfFontColor, sfFill);
  TSheetStyleFields = set of TSheetStyleField;

  TSheetFormatDialog = class(TReadyDialog)
  strict private
    FGrid: TSheetGrid;
    FStyle: TSheetStyle;
    { the cells differ there }
    FMixed: TSheetStyleFields;
    FTouched: TSheetStyleFields;
    FEdges: TSheetEdgeStates;
    FIsMerged: Boolean;
    FIsFilling: Boolean;
    FChoice: TFormatChoice;

    FPages: TPageControl;
    FKinds: TListBox;
    FSample: TLabel;
    FDecimalsLabel: TLabel;
    FDecimals: TSpinEdit;
    FCommas: TCheckBox;
    FSymbolLabel: TLabel;
    FSymbols: TComboBox;
    FListLabel: TLabel;
    FCustom: TEdit;
    FFormats: TListBox;
    FHAlign: TComboBox;
    FVAlign: TComboBox;
    FIndent: TSpinEdit;
    FWrap: TCheckBox;
    FMerge: TCheckBox;
    FFontName: TFontComboBox;
    FFontStyle: TComboBox;
    FFontSize: TFontSizeComboBox;
    FUnderline: TCheckBox;
    FStrike: TCheckBox;
    FFontColor: TColorButton;
    FFontSample: TPanel;
    FLines: TSheetLinePicker;
    FLineColor: TColorButton;
    FEdgeView: TSheetEdgeView;
    FFill: TColorPalette;
    FFillSample: TPanel;

    function Px(AValue: Integer): Integer;
    function AddLabel(AParent: TWinControl; const ACaption: string; ALeft, ATop, AWidth: Integer): TLabel;
    function AddCombo(AParent: TWinControl; const AItems: array of string; ALeft, ATop, AWidth: Integer): TComboBox;
    function AddCheck(AParent: TWinControl; const ACaption: string; ALeft, ATop, AWidth: Integer): TCheckBox;
    function AddButton(AParent: TWinControl; const ACaption, AIcon: string; ALeft, ATop, AWidth: Integer;
      const AAction: TProc): TButton;
    procedure ReadCells;
    procedure BuildNumbers(APage: TWinControl);
    procedure BuildAlignment(APage: TWinControl);
    procedure BuildFont(APage: TWinControl);
    procedure BuildBorders(APage: TWinControl);
    procedure BuildFill(APage: TWinControl);
    procedure ShowKind;
    procedure ShowSample;
    procedure FillNegatives;
    procedure KindPicked(ASender: TObject; AIndex: Integer);
    procedure FormatPicked(ASender: TObject; AIndex: Integer);
    procedure NumberChanged(Sender: TObject);
    procedure CustomChanged(Sender: TObject);
    procedure AlignmentChanged(Sender: TObject);
    procedure FontChanged(Sender: TObject);
    procedure FontNamed(Sender: TObject; const AName: string);
    procedure FontSized(Sender: TObject; ASize: Double);
    procedure PaintFontSample(Sender: TObject; AD2D: TD2DCanvas);
    procedure EdgeClicked(Sender: TObject; AEdge: TSheetEdge);
    procedure SetEdges(const AEdges: array of TSheetEdge; AIsOn: Boolean);
    procedure LineColorChanged(Sender: TObject);
    procedure FillPicked(ASender: TObject; AColor: TColor);
    procedure FooterClicked(AButton: TDialogButton);
    function Apply: Boolean;
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
  public
    constructor CreateFor(AGrid: TSheetGrid); reintroduce;
    { the selected cells of AGrid; False when it was cancelled }
    class function Execute(AGrid: TSheetGrid): Boolean; static;
  end;

  { which cells become a table }
  TSheetTableDialog = class(TReadyDialog)
  strict private
    FGrid: TSheetGrid;
    FPlace: TEdit;
    FHeader: TCheckBox;
    procedure FooterClicked(AButton: TDialogButton);
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
  public
    constructor CreateFor(AGrid: TSheetGrid); reintroduce;
    class function Execute(AGrid: TSheetGrid): Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Lang,
  Vcl.Dialogs,
  Vcl.StdCtrls,
  Vcl.ControlEvents,
  Vcl.Themes,
  Vcl.TabStyleRenderer,
  Vcl.Svg,
  Data.Sheet.Formats;
{$ENDREGION}

resourcestring
  SFindTitle = '찾기 및 바꾸기';
  SFindTab = '찾기';
  SReplaceTab = '바꾸기';
  SFindText = '찾을 내용';
  SReplaceText = '바꿀 내용';
  SFindWithin = '범위';
  SFindSheet = '시트';
  SFindBook = '통합 문서';
  SFindOrder = '검색';
  SFindRows = '행';
  SFindColumns = '열';
  SFindLookIn = '찾는 위치';
  SFindFormulas = '수식';
  SFindValues = '값';
  SFindCase = '대/소문자 구분';
  SFindWhole = '전체 셀 내용 일치';
  SFindReplaceAll = '모두 바꾸기';
  SFindReplace = '바꾸기';
  SFindAll = '모두 찾기';
  SFindNextOne = '다음 찾기';
  SFindNothing = '찾는 내용이 없습니다.';
  SFindCount = '%d개 셀을 찾았습니다.';
  SFindReplaced = '%d개 항목을 바꾸었습니다.';
  SFindCell = '셀';

  SFormatTitle = '셀 서식';
  SFormatNumbers = '표시 형식';
  SFormatAlignment = '맞춤';
  SFormatFont = '글꼴';
  SFormatBorders = '테두리';
  SFormatFill = '채우기';
  SFormatCategory = '범주';
  SFormatSample = '보기';
  SFormatGeneral = '일반';
  SFormatNumber = '숫자';
  SFormatCurrency = '통화';
  SFormatAccounting = '회계';
  SFormatDate = '날짜';
  SFormatTime = '시간';
  SFormatPercent = '백분율';
  SFormatFraction = '분수';
  SFormatScientific = '지수';
  SFormatText = '텍스트';
  SFormatSpecial = '기타';
  SFormatCustom = '사용자 지정';
  SFormatDecimals = '소수 자릿수';
  SFormatCommas = '1000 단위 구분 기호(,) 사용';
  SFormatSymbol = '기호';
  SFormatNoSymbol = '없음';
  SFormatNegatives = '음수';
  SFormatKindList = '형식';
  SFormatWrong = '입력한 표시 형식을 사용할 수 없습니다.';
  SSpecialPost6 = '우편 번호 (6자리)';
  SSpecialPost5 = '우편 번호 (5자리)';
  SSpecialPhone3 = '전화 번호 (국번 3자리)';
  SSpecialPhone4 = '전화 번호 (국번 4자리)';
  SSpecialResident = '주민등록번호';
  SSpecialHanja = '숫자(한자)';
  SSpecialFormalHanja = '숫자(한자-갖은자)';
  SSpecialHangul = '숫자(한글)';
  SAlignHorizontal = '가로';
  SAlignVertical = '세로';
  SAlignIndent = '들여쓰기';
  SAlignGeneral = '일반';
  SAlignLeft = '왼쪽(들여쓰기)';
  SAlignCenter = '가운데';
  SAlignRight = '오른쪽(들여쓰기)';
  SAlignJustify = '양쪽 맞춤';
  SAlignTop = '위쪽';
  SAlignBottom = '아래쪽';
  SAlignWrap = '자동 줄 바꿈';
  SAlignMerge = '셀 병합';
  SFontStyle = '글꼴 스타일';
  SFontSize = '크기';
  SFontRegular = '보통';
  SFontItalic = '기울임꼴';
  SFontBold = '굵게';
  SFontBoldItalic = '굵은 기울임꼴';
  SFontUnderline = '밑줄';
  SFontStrike = '취소선';
  SFontColor = '색';
  SBorderLine = '선 스타일';
  SBorderNone = '없음';
  SBorderOutline = '윤곽선';
  SBorderInside = '안쪽';
  SFillColor = '배경색';
  SFillNone = '색 없음';

  STableTitle = '표 만들기';
  STablePlace = '표에 사용할 데이터를 지정하십시오.';
  STableHeader = '머리글 포함';
  STableWrong = '참조가 잘못되었습니다.';

const
  RowSize = 26;
  LineStyles: array[0..7] of TSheetBorderStyle = (slNone, slHair, slDotted, slDashed, slThin, slMedium, slThick, slDouble);
  { shown for numbers below zero }
  NegativeSample = -1234;

{ ---- TSheetTableDialog ---- }

constructor TSheetTableDialog.CreateFor(AGrid: TSheetGrid);
begin
  FGrid := AGrid;
  inherited CreateNew(nil);
end;

class function TSheetTableDialog.Execute(AGrid: TSheetGrid): Boolean;
begin
  var Dialog := autofree TSheetTableDialog.CreateFor(AGrid);
  Result := Dialog.ShowModal = mrOk;
end;

procedure TSheetTableDialog.InitializeNewForm;
begin
  inherited;
  ContentPadding := 0;
  Caption := SRes(@STableTitle);
end;

procedure TSheetTableDialog.CreateControls;
begin
  Width := ScaleValue(400);
  Height := ScaleValue(190);
  var Footer := TDialogFooter.Create(ContentPanel, [dbOK, dbCancel]);
  Footer.OnClick := FooterClicked;
  Footer.BtnCancel.Default := False;
  Footer.BtnOK.Default := True;
  var Prompt := TLabel.Create(Self);
  Prompt.Parent := ContentPanel;
  Prompt.AutoSize := False;
  Prompt.Layout := svaCenter;
  Prompt.Caption := SRes(@STablePlace);
  Prompt.SetBounds(ScaleValue(16), ScaleValue(10), ScaleValue(368), ScaleValue(RowSize));
  var Area := FGrid.AreaForTable;
  FPlace := TEdit.Create(Self);
  FPlace.Parent := ContentPanel;
  FPlace.Text := '=' + '$' + ColumnName(Area.Left) + '$' + IntToStr(Area.Top + 1) + (if Area.IsCell then '' else ':$' + ColumnName(Area.Right) + '$' + IntToStr(Area.Bottom + 1));
  FPlace.SetBounds(ScaleValue(16), ScaleValue(38), ScaleValue(368), ScaleValue(RowSize));
  FHeader := TCheckBox.Create(Self);
  FHeader.Parent := ContentPanel;
  FHeader.Caption := SRes(@STableHeader);
  FHeader.Checked := FGrid.Book.HasHeading(FGrid.Sheet, Area);
  FHeader.SetBounds(ScaleValue(16), ScaleValue(74), ScaleValue(368), ScaleValue(RowSize));
end;

procedure TSheetTableDialog.FooterClicked(AButton: TDialogButton);
begin
  if AButton <> dbOK then
  begin
    ModalResult := mrCancel;
    Exit;
  end;
  var Text := StringReplace(StringReplace(Trim(FPlace.Text), '$', '', [rfReplaceAll]), '=', '', []);
  var Area: TSheetArea;
  if not TryArea(Text, Area) then
  begin
    MessageDlg(SRes(@STableWrong), mtWarning, [mbOK], 0);
    FPlace.SetFocus;
    Exit;
  end;
  if FGrid.MakeTable(Area, FHeader.Checked) then
    ModalResult := mrOk;
end;

{ ---- TSheetFindDialog ---- }

constructor TSheetFindDialog.CreateFor(AGrid: TSheetGrid);
begin
  FGrid := AGrid;
  inherited CreateNew(nil);
end;

procedure TSheetFindDialog.InitializeNewForm;
begin
  inherited;
  ContentPadding := 0;
  Caption := SRes(@SFindTitle);
end;

function TSheetFindDialog.AddLabel(const ACaption: string; ALeft, ATop, AWidth: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := ContentPanel;
  Result.AutoSize := False;
  Result.Layout := svaCenter;
  Result.Caption := ACaption;
  Result.SetBounds(ScaleValue(ALeft), ScaleValue(ATop), ScaleValue(AWidth), ScaleValue(RowSize));
end;

function TSheetFindDialog.AddCombo(const AItems: array of string; ALeft, ATop, AWidth: Integer): TComboBox;
begin
  Result := TComboBox.Create(Self);
  Result.Parent := ContentPanel;
  Result.Style := cbsDropDownList;
  for var Item in AItems do
    Result.Items.Add(Item);
  Result.ItemIndex := 0;
  Result.SetBounds(ScaleValue(ALeft), ScaleValue(ATop), ScaleValue(AWidth), ScaleValue(RowSize));
end;

procedure TSheetFindDialog.CreateControls;
begin
  Width := ScaleValue(590);
  Height := ScaleValue(300);
  FFooter := TDialogFooter.Create(ContentPanel, [dbClose]);
  FFooter.OnClick := FooterClicked;
  FReplaceAll := FFooter.AddLeftButton('ReplaceAllButton', SRes(@SFindReplaceAll), ReplaceAllClicked);
  FReplace := FFooter.AddLeftButton('ReplaceButton', SRes(@SFindReplace), ReplaceClicked);
  FFindAll := FFooter.AddLeftButton('FindAllButton', SRes(@SFindAll), FindAllClicked);
  FNext := FFooter.AddLeftButton('FindNextButton', SRes(@SFindNextOne), NextClicked);
  FFooter.BtnClose.Default := False;
  FNext.Default := True;

  FTabs := TTabSet.Create(Self);
  FTabs.Parent := ContentPanel;
  FTabs.TabStyle := tsLine;
  FTabs.Items.Add(SRes(@SFindTab));
  FTabs.Items.Add(SRes(@SReplaceTab));
  FTabs.TabIndex := 0;
  FTabs.OnChange := TabChanges;
  FTabs.SetBounds(0, 0, ContentPanel.ClientWidth, ScaleValue(30));

  AddLabel(SRes(@SFindText), 16, 40, 88);
  FText := TEdit.Create(Self);
  FText.Parent := ContentPanel;
  FText.SetBounds(ScaleValue(108), ScaleValue(40), ScaleValue(466), ScaleValue(RowSize));
  FReplaceLabel := AddLabel(SRes(@SReplaceText), 16, 72, 88);
  FReplacement := TEdit.Create(Self);
  FReplacement.Parent := ContentPanel;
  FReplacement.SetBounds(ScaleValue(108), ScaleValue(72), ScaleValue(466), ScaleValue(RowSize));

  AddLabel(SRes(@SFindWithin), 16, 112, 88);
  FWithin := AddCombo([SRes(@SFindSheet), SRes(@SFindBook)], 108, 112, 130);
  AddLabel(SRes(@SFindOrder), 16, 144, 88);
  FOrder := AddCombo([SRes(@SFindRows), SRes(@SFindColumns)], 108, 144, 130);
  AddLabel(SRes(@SFindLookIn), 16, 176, 88);
  FLookIn := AddCombo([SRes(@SFindFormulas), SRes(@SFindValues)], 108, 176, 130);
  FLookIn.OnChange := LookInChanged;
  FCase := TCheckBox.Create(Self);
  FCase.Parent := ContentPanel;
  FCase.Caption := SRes(@SFindCase);
  FCase.SetBounds(ScaleValue(266), ScaleValue(112), ScaleValue(280), ScaleValue(RowSize));
  FWhole := TCheckBox.Create(Self);
  FWhole.Parent := ContentPanel;
  FWhole.Caption := SRes(@SFindWhole);
  FWhole.SetBounds(ScaleValue(266), ScaleValue(144), ScaleValue(280), ScaleValue(RowSize));
  FStatus := AddLabel('', 266, 176, 294);

  FList := TGrid.Create(Self);
  FList.Parent := ContentPanel;
  FList.DataMode := gdmVirtual;
  FList.SelectionMode := smRow;
  FList.Options := [goReadOnly, goGridLines, goColResize];
  FList.DefaultPopupMenus := False;
  FList.Columns.AddColumn(SRes(@SFindSheet), ScaleValue(100));
  FList.Columns.AddColumn(SRes(@SFindCell), ScaleValue(70));
  FList.Columns.AddColumn(SRes(@SFindValues), ScaleValue(150));
  FList.Columns.AddColumn(SRes(@SFindFormulas), ScaleValue(218));
  FList.OnGetCellText := HitTextWanted;
  FList.OnCellClick := HitClicked;
  FList.SetBounds(ScaleValue(16), ScaleValue(214), ScaleValue(558), ScaleValue(160));
  FList.Visible := False;
  Arrange;
end;

{ what the tab has, and the list when something is in it }
procedure TSheetFindDialog.Arrange;
begin
  FReplaceLabel.Visible := FIsReplacing;
  FReplacement.Visible := FIsReplacing;
  FReplace.Visible := FIsReplacing;
  FReplaceAll.Visible := FIsReplacing;
  FReplace.Enabled := not FGrid.IsReadOnly;
  FReplaceAll.Enabled := not FGrid.IsReadOnly;
  FFooter.Relayout;
  { replacing changes what is in the cells: only that is searched }
  FLookIn.Enabled := not FIsReplacing;
  FList.Visible := FHits <> nil;
  ClientHeight := (if FList.Visible then FList.Top + FList.Height + ScaleValue(12) else ScaleValue(214)) + FFooter.Height +
    ClientHeight - ContentPanel.Height;
end;

procedure TSheetFindDialog.TabChanges(Sender: TObject; NewTab: Integer; var AllowChange: Boolean);
begin
  FIsReplacing := NewTab = 1;
  if FIsReplacing then
    FLookIn.ItemIndex := 0;
  Arrange;
end;

procedure TSheetFindDialog.LookInChanged(Sender: TObject);
begin
  Say('');
end;

procedure TSheetFindDialog.Say(const AText: string);
begin
  FStatus.Caption := AText;
end;

function TSheetFindDialog.Search(out ASearch: TSheetSearch): Boolean;
begin
  ASearch := Default(TSheetSearch);
  ASearch.Text := FText.Text;
  ASearch.Replacement := FReplacement.Text;
  ASearch.MatchesCase := FCase.Checked;
  ASearch.IsWholeCell := FWhole.Checked;
  ASearch.LooksAtValues := not FIsReplacing and (FLookIn.ItemIndex = 1);
  ASearch.ByColumns := FOrder.ItemIndex = 1;
  ASearch.IsWholeBook := FWithin.ItemIndex = 1;
  if not ASearch.IsWholeBook then
    ASearch.Areas := FGrid.SearchedAreas;
  Result := ASearch.Text <> '';
end;

procedure TSheetFindDialog.FindNext(AIsBack: Boolean);
begin
  var Wanted: TSheetSearch;
  if Search(Wanted) then
    Say(if FGrid.FindNext(Wanted, AIsBack) then '' else SRes(@SFindNothing));
end;

procedure TSheetFindDialog.NextClicked(Sender: TObject);
begin
  FindNext(GetKeyState(VK_SHIFT) < 0);
end;

procedure TSheetFindDialog.FindAllClicked(Sender: TObject);
begin
  var Wanted: TSheetSearch;
  if not Search(Wanted) or not FGrid.EndEdit(True) then
    Exit;
  FHits := FindAllHits(FGrid.Book, Wanted, FGrid.Sheet);
  FList.RowCount := Length(FHits);
  Say(if FHits = nil then SRes(@SFindNothing) else Format(SRes(@SFindCount), [Length(FHits)]));
  Arrange;
  FList.Invalidate;
  if FHits <> nil then
    FGrid.ActivateCell(FHits[0].Sheet, FHits[0].Row, FHits[0].Col);
end;

procedure TSheetFindDialog.ForgetHits;
begin
  if FHits = nil then
    Exit;
  FHits := nil;
  FList.RowCount := 0;
  Arrange;
end;

procedure TSheetFindDialog.HitTextWanted(Sender: TObject; ACol, ARow: Integer; var AText: string);
begin
  AText := '';
  if (ARow < 0) or (ARow > High(FHits)) then
    Exit;
  var Hit := FHits[ARow];
  case ACol of
    0: AText := Hit.Sheet.Name;
    1: AText := '$' + ColumnName(Hit.Col) + '$' + IntToStr(Hit.Row + 1);
    2: AText := Hit.Sheet.ShownText(Hit.Row, Hit.Col);
  else
    if Hit.Sheet.HasFormula(Hit.Row, Hit.Col) then
      AText := Hit.Sheet.Book.EditText(Hit.Sheet, Hit.Row, Hit.Col);
  end;
end;

procedure TSheetFindDialog.HitClicked(Sender: TObject; ACol, ARow: Integer);
begin
  if (ARow >= 0) and (ARow <= High(FHits)) then
    FGrid.ActivateCell(FHits[ARow].Sheet, FHits[ARow].Row, FHits[ARow].Col);
end;

{ the active cell when it is one, and on to the next }
procedure TSheetFindDialog.ReplaceClicked(Sender: TObject);
begin
  var Wanted: TSheetSearch;
  if not Search(Wanted) then
    Exit;
  FGrid.ReplaceHere(Wanted);
  FindNext(False);
end;

procedure TSheetFindDialog.ReplaceAllClicked(Sender: TObject);
begin
  var Wanted: TSheetSearch;
  if not Search(Wanted) then
    Exit;
  var Count := FGrid.ReplaceAll(Wanted);
  Say(if Count = 0 then SRes(@SFindNothing) else Format(SRes(@SFindReplaced), [Count]));
end;

procedure TSheetFindDialog.FooterClicked(AButton: TDialogButton);
begin
  Close;
end;

procedure TSheetFindDialog.DoClose(var AAction: TCloseAction);
begin
  { what was searched is there the next time }
  AAction := caHide;
  inherited;
  { back to the cells, before this goes away }
  var Host := GetParentForm(FGrid);
  if (Host <> nil) and Host.HandleAllocated and (GetActiveWindow = Handle) then
  begin
    SetActiveWindow(Host.Handle);
    if FGrid.CanFocus then
      FGrid.SetFocus;
  end;
end;

procedure TSheetFindDialog.ShowFor(AIsReplacing: Boolean);
begin
  FTabs.TabIndex := if AIsReplacing then 1 else 0;
  FIsReplacing := AIsReplacing;
  Say('');
  Arrange;
  if not Visible then
  begin
    HostForm := GetParentForm(FGrid);
    CenterOnHostForm;
    Show;
  end
  else
    BringToFront;
  if FText.CanFocus then
  begin
    FText.SetFocus;
    FText.SelectAll;
  end;
end;

{ ---- TSheetLinePicker ---- }

constructor TSheetLinePicker.Create(AOwner: TComponent);
begin
  inherited;
  TabStop := True;
  FLine := slThin;
  FColor := clNone;
end;

function TSheetLinePicker.WantKeys: TWantKeys;
begin
  Result := [wkArrows];
end;

{ two columns of four }
function TSheetLinePicker.PlaceOf(ALine: TSheetBorderStyle): TRect;
begin
  var At := 0;
  for var I := 0 to High(LineStyles) do
    if LineStyles[I] = ALine then
      At := I;
  var CellWidth := ClientWidth div 2;
  var CellHeight := ClientHeight div 4;
  Result := Bounds((At div 4) * CellWidth, (At mod 4) * CellHeight, CellWidth, CellHeight);
end;

procedure TSheetLinePicker.SetLine(AValue: TSheetBorderStyle);
begin
  if AValue = FLine then
    Exit;
  FLine := AValue;
  Invalidate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TSheetLinePicker.SetColor(AValue: TColor);
begin
  FColor := AValue;
  Invalidate;
end;

procedure TSheetLinePicker.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var Thick := Max(1, MulDiv(1, CurrentPPI, 96));
  ACanvas.FillRect(ClientRect, Theme('input.bg'));
  ACanvas.DrawRect(ClientRect, Theme('border'));
  for var Style in LineStyles do
  begin
    var Place := PlaceOf(Style);
    if Style = FLine then
    begin
      var Mark := Place;
      Mark.Inflate(-2 * Thick, -2 * Thick);
      ACanvas.DrawRect(Mark, Theme('accent'), 1, if Focused then 2 * Thick else Thick);
    end;
    if Style = slNone then
    begin
      ACanvas.SetFont(Font.Name, Font.Size);
      ACanvas.DrawTextRect(Place, SRes(@SBorderNone), taCenter, Theme('text'));
      Continue;
    end;
    var Height := SheetLineWidth(Style) * Thick;
    var Top := Place.CenterPoint.Y - Height div 2;
    DrawSheetLine(ACanvas, Rect(Place.Left + 10 * Thick, Top, Place.Right - 10 * Thick, Top + Height), Style,
      if FColor = clNone then Theme('text') else FColor, Thick);
  end;
end;

procedure TSheetLinePicker.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  if CanFocus then
    SetFocus;
  for var Style in LineStyles do
    if PlaceOf(Style).Contains(Point(X, Y)) then
      Line := Style;
end;

procedure TSheetLinePicker.KeyDown(var Key: Word; Shift: TShiftState);
begin
  var At := 0;
  for var I := 0 to High(LineStyles) do
    if LineStyles[I] = FLine then
      At := I;
  case Key of
    VK_UP: Dec(At);
    VK_DOWN: Inc(At);
    VK_LEFT: Dec(At, 4);
    VK_RIGHT: Inc(At, 4);
  else
    inherited;
    Exit;
  end;
  Key := 0;
  if (At >= 0) and (At <= High(LineStyles)) then
    Line := LineStyles[At];
end;

{ ---- TSheetEdgeView ---- }

procedure TSheetEdgeView.ShowEdges(const AEdges: TSheetEdgeStates; AHasRows, AHasCols: Boolean);
begin
  FEdges := AEdges;
  FHasRows := AHasRows;
  FHasCols := AHasCols;
  Invalidate;
end;

function TSheetEdgeView.Inside: TRect;
begin
  Result := ClientRect;
  Result.Inflate(-MulDiv(16, CurrentPPI, 96), -MulDiv(16, CurrentPPI, 96));
end;

function TSheetEdgeView.LineOf(AEdge: TSheetEdge; AWidth: Integer): TRect;
begin
  var Cells := Inside;
  var Half := AWidth div 2;
  case AEdge of
    seTop: Result := Bounds(Cells.Left, Cells.Top - Half, Cells.Width, AWidth);
    seBottom: Result := Bounds(Cells.Left, Cells.Bottom - Half, Cells.Width, AWidth);
    seInnerRows: Result := Bounds(Cells.Left, Cells.CenterPoint.Y - Half, Cells.Width, AWidth);
    seLeft: Result := Bounds(Cells.Left - Half, Cells.Top, AWidth, Cells.Height);
    seRight: Result := Bounds(Cells.Right - Half, Cells.Top, AWidth, Cells.Height);
  else
    Result := Bounds(Cells.CenterPoint.X - Half, Cells.Top, AWidth, Cells.Height);
  end;
end;

procedure TSheetEdgeView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var Thick := Max(1, MulDiv(1, CurrentPPI, 96));
  ACanvas.FillRect(ClientRect, Theme('input.bg'));
  ACanvas.DrawRect(ClientRect, Theme('border'));
  { texts where the cells are }
  var Cells := Inside;
  var Rows := if FHasRows then 2 else 1;
  var Cols := if FHasCols then 2 else 1;
  for var I := 0 to Rows - 1 do
    for var J := 0 to Cols - 1 do
    begin
      var Spot := Bounds(Cells.Left + J * Cells.Width div Cols, Cells.Top + I * Cells.Height div Rows, Cells.Width div Cols,
        Cells.Height div Rows);
      var Mark := Point(MulDiv(18, CurrentPPI, 96), 2 * Thick);
      for var K := -1 to 1 do
        ACanvas.FillRect(Bounds(Spot.CenterPoint.X - Mark.X, Spot.CenterPoint.Y + K * 6 * Thick, 2 * Mark.X, Mark.Y),
          Theme('border'));
    end;
  for var Edge := Low(TSheetEdge) to High(TSheetEdge) do
  begin
    if ((Edge = seInnerRows) and not FHasRows) or ((Edge = seInnerCols) and not FHasCols) then
      Continue;
    var State := FEdges[Edge];
    if State.IsMixed then
      ACanvas.FillRect(LineOf(Edge, 5 * Thick), Theme('border'))
    else if State.Border.Style = slNone then
      ACanvas.FillRect(LineOf(Edge, Thick), Theme('border'), 0.4)
    else
      DrawSheetLine(ACanvas, LineOf(Edge, SheetLineWidth(State.Border.Style) * Thick), State.Border.Style,
        ColorOfSheet(State.Border.Color, Theme('text')), Thick);
  end;
end;

procedure TSheetEdgeView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  var Reach := MulDiv(24, CurrentPPI, 96);
  for var Edge := Low(TSheetEdge) to High(TSheetEdge) do
    if (((Edge <> seInnerRows) or FHasRows) and ((Edge <> seInnerCols) or FHasCols)) and
      LineOf(Edge, Reach).Contains(Point(X, Y)) then
    begin
      if Assigned(FOnEdge) then
        FOnEdge(Self, Edge);
      Exit;
    end;
end;

{ ---- TSheetFormatDialog ---- }

constructor TSheetFormatDialog.CreateFor(AGrid: TSheetGrid);
begin
  FGrid := AGrid;
  ReadCells;
  inherited CreateNew(nil);
end;

class function TSheetFormatDialog.Execute(AGrid: TSheetGrid): Boolean;
begin
  var Dialog := autofree TSheetFormatDialog.CreateFor(AGrid);
  Result := Dialog.ShowModal = mrOk;
end;

procedure TSheetFormatDialog.InitializeNewForm;
begin
  inherited;
  ContentPadding := 0;
  Caption := SRes(@SFormatTitle);
end;

{ what the selected cells have, and where they differ }
procedure TSheetFormatDialog.ReadCells;
begin
  var Cells := FGrid.Sheet;
  FStyle := Cells.Style[FGrid.ActiveRow, FGrid.ActiveCol];
  FMixed := [];
  for var Area in FGrid.Areas do
    for var Index in FGrid.Book.StylesIn(Cells, Area) do
    begin
      var Other := FGrid.Book.StyleAt(Index);
      if Other.NumberFormat <> FStyle.NumberFormat then
        Include(FMixed, sfFormat);
      if Other.HAlign <> FStyle.HAlign then
        Include(FMixed, sfHAlign);
      if Other.VAlign <> FStyle.VAlign then
        Include(FMixed, sfVAlign);
      if Other.Indent <> FStyle.Indent then
        Include(FMixed, sfIndent);
      if Other.Wrap <> FStyle.Wrap then
        Include(FMixed, sfWrap);
      if Other.FontName <> FStyle.FontName then
        Include(FMixed, sfFontName);
      if Other.FontSize <> FStyle.FontSize then
        Include(FMixed, sfFontSize);
      if (Other.Bold <> FStyle.Bold) or (Other.Italic <> FStyle.Italic) then
        Include(FMixed, sfFontStyle);
      if Other.Underline <> FStyle.Underline then
        Include(FMixed, sfUnderline);
      if Other.Strike <> FStyle.Strike then
        Include(FMixed, sfStrike);
      if Other.FontColor <> FStyle.FontColor then
        Include(FMixed, sfFontColor);
      if Other.Fill <> FStyle.Fill then
        Include(FMixed, sfFill);
    end;
  for var Edge := Low(TSheetEdge) to High(TSheetEdge) do
  begin
    FEdges[Edge] := Default(TSheetEdgeState);
    for var I := 0 to High(FGrid.Areas) do
    begin
      var Border: TSheetBorder;
      var IsSame := FGrid.Book.EdgeOf(Cells, FGrid.Areas[I], Edge, Border);
      if I = 0 then
        FEdges[Edge].Border := Border
      else
        IsSame := IsSame and (Border.Style = FEdges[Edge].Border.Style) and (Border.Color = FEdges[Edge].Border.Color);
      FEdges[Edge].IsMixed := FEdges[Edge].IsMixed or not IsSame;
    end;
  end;
  FIsMerged := False;
  for var Merge in Cells.Layout.Merges do
    FIsMerged := FIsMerged or Merge.Meets(FGrid.CurrentArea);
  FChoice := ChoiceOf(FStyle.NumberFormat);
end;

function TSheetFormatDialog.Px(AValue: Integer): Integer;
begin
  Result := ScaleValue(AValue);
end;

function TSheetFormatDialog.AddLabel(AParent: TWinControl; const ACaption: string; ALeft, ATop, AWidth: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.Layout := svaCenter;
  Result.Caption := ACaption;
  Result.SetBounds(Px(ALeft), Px(ATop), Px(AWidth), Px(RowSize));
end;

function TSheetFormatDialog.AddCombo(AParent: TWinControl; const AItems: array of string; ALeft, ATop,
  AWidth: Integer): TComboBox;
begin
  Result := TComboBox.Create(Self);
  Result.Parent := AParent;
  Result.Style := cbsDropDownList;
  for var Item in AItems do
    Result.Items.Add(Item);
  Result.SetBounds(Px(ALeft), Px(ATop), Px(AWidth), Px(RowSize));
end;

function TSheetFormatDialog.AddCheck(AParent: TWinControl; const ACaption: string; ALeft, ATop, AWidth: Integer): TCheckBox;
begin
  Result := TCheckBox.Create(Self);
  Result.Parent := AParent;
  Result.Caption := ACaption;
  Result.SetBounds(Px(ALeft), Px(ATop), Px(AWidth), Px(RowSize));
end;

function TSheetFormatDialog.AddButton(AParent: TWinControl; const ACaption, AIcon: string; ALeft, ATop, AWidth: Integer;
  const AAction: TProc): TButton;
begin
  var Action := AAction;
  Result := TButton.Create(Self);
  Result.Parent := AParent;
  Result.Caption := ACaption;
  Result.IconName := AIcon;
  Result.SetBounds(Px(ALeft), Px(ATop), Px(AWidth), Px(28));
  Result.OnClick := MapEvent(Result, procedure(ASender: TObject) begin Action(); end);
end;

procedure TSheetFormatDialog.CreateControls;
begin
  Width := Px(560);
  Height := Px(470);
  var Footer := TDialogFooter.Create(ContentPanel, [dbOK, dbCancel]);
  Footer.OnClick := FooterClicked;
  Footer.BtnCancel.Default := False;
  Footer.BtnOK.Default := True;
  FPages := TPageControl.Create(Self);
  FPages.Parent := ContentPanel;
  FPages.TabStyle := tsLine;
  FPages.Align := alClient;
  FIsFilling := True;
  try
    BuildNumbers(FPages.AddTab(SRes(@SFormatNumbers)));
    BuildAlignment(FPages.AddTab(SRes(@SFormatAlignment)));
    BuildFont(FPages.AddTab(SRes(@SFormatFont)));
    BuildBorders(FPages.AddTab(SRes(@SFormatBorders)));
    BuildFill(FPages.AddTab(SRes(@SFormatFill)));
    FPages.TabIndex := 0;
  finally
    FIsFilling := False;
  end;
  ShowKind;
end;

{ ---- numbers ---- }

procedure TSheetFormatDialog.BuildNumbers(APage: TWinControl);
begin
  AddLabel(APage, SRes(@SFormatCategory), 16, 8, 140);
  FKinds := TListBox.Create(Self);
  FKinds.Parent := APage;
  FKinds.SetBounds(Px(16), Px(34), Px(140), Px(312));
  for var Name in [SRes(@SFormatGeneral), SRes(@SFormatNumber), SRes(@SFormatCurrency), SRes(@SFormatAccounting), SRes(@SFormatDate), SRes(@SFormatTime), SRes(@SFormatPercent),
    SRes(@SFormatFraction), SRes(@SFormatScientific), SRes(@SFormatText), SRes(@SFormatSpecial), SRes(@SFormatCustom)] do
    FKinds.Add(Name);
  FKinds.OnSelect := KindPicked;

  AddLabel(APage, SRes(@SFormatSample), 172, 8, 200);
  var Box := TPanel.Create(Self);
  Box.Parent := APage;
  Box.Caption := '';
  Box.Border.Visible := True;
  Box.SetBounds(Px(172), Px(34), Px(356), Px(34));
  FSample := TLabel.Create(Self);
  FSample.Parent := Box;
  FSample.AutoSize := False;
  FSample.Layout := svaCenter;
  FSample.SetBounds(Px(8), Px(2), Px(340), Px(30));

  FDecimalsLabel := AddLabel(APage, SRes(@SFormatDecimals), 172, 78, 90);
  FDecimals := TSpinEdit.Create(Self);
  FDecimals.Parent := APage;
  FDecimals.Min := 0;
  FDecimals.Max := MaxDecimals;
  FDecimals.SetBounds(Px(268), Px(78), Px(80), Px(RowSize));
  FDecimals.OnChange := NumberChanged;
  FCommas := AddCheck(APage, SRes(@SFormatCommas), 172, 110, 356);
  FCommas.OnClick := NumberChanged;
  FSymbolLabel := AddLabel(APage, SRes(@SFormatSymbol), 172, 110, 90);
  FSymbols := AddCombo(APage, [], 268, 110, 120);
  for var I := 0 to High(CurrencyNames) do
    FSymbols.Items.Add(if I = 0 then SRes(@SFormatNoSymbol) else CurrencyNames[I]);
  FSymbols.OnChange := NumberChanged;
  FListLabel := AddLabel(APage, SRes(@SFormatKindList), 172, 144, 200);
  FCustom := TEdit.Create(Self);
  FCustom.Parent := APage;
  FCustom.SetBounds(Px(172), Px(104), Px(356), Px(RowSize));
  FCustom.OnChange := CustomChanged;
  FFormats := TListBox.Create(Self);
  FFormats.Parent := APage;
  FFormats.OnSelect := FormatPicked;
end;

{ the fields of the chosen category }
procedure TSheetFormatDialog.ShowKind;
begin
  FIsFilling := True;
  try
    FKinds.SelectedIndex := if (sfFormat in FMixed) and not (sfFormat in FTouched) then -1 else Ord(FChoice.Kind);
    var Kind := FChoice.Kind;
    if FKinds.SelectedIndex < 0 then
      Kind := fkGeneral;
    var HasDecimals := Kind in [fkNumber, fkCurrency, fkAccounting, fkPercent, fkScientific];
    FDecimalsLabel.Visible := HasDecimals;
    FDecimals.Visible := HasDecimals;
    FCommas.Visible := Kind = fkNumber;
    FSymbolLabel.Visible := Kind in [fkCurrency, fkAccounting];
    FSymbols.Visible := FSymbolLabel.Visible;
    FCustom.Visible := Kind = fkCustom;
    FFormats.Visible := Kind in [fkNumber, fkCurrency, fkDate, fkTime, fkFraction, fkSpecial, fkCustom];
    FListLabel.Visible := FFormats.Visible;
    FListLabel.Caption := if Kind in [fkNumber, fkCurrency] then SRes(@SFormatNegatives) else SRes(@SFormatKindList);
    FDecimals.Value := FChoice.Decimals;
    FCommas.Checked := FChoice.HasCommas;
    FSymbols.ItemIndex := FChoice.Symbol;

    var Top := if Kind in [fkNumber, fkCurrency] then 170 else (if Kind = fkCustom then 138 else 104);
    FListLabel.Top := Px(if Kind in [fkNumber, fkCurrency] then 144 else 78);
    FFormats.SetBounds(Px(172), Px(Top), Px(356), Px(346 - Top));
    FFormats.Items.Clear;
    case Kind of
      fkNumber, fkCurrency: FillNegatives;
      fkDate, fkTime, fkFraction:
        begin
          { as in Excel: the same moment for all of them }
          var Example := if Kind = fkFraction then 0.3125 else 40982.5625;
          for var Offered in FormatsOf(Kind) do
            FFormats.Add(Trim(ShowValue(TSheetValue.OfNumber(Example), Offered)) +
              (if Kind = fkFraction then '   (' + Offered + ')' else ''));
        end;
      fkSpecial:
        for var Name in [SRes(@SSpecialPost6), SRes(@SSpecialPost5), SRes(@SSpecialPhone3), SRes(@SSpecialPhone4), SRes(@SSpecialResident), SRes(@SSpecialHanja),
          SRes(@SSpecialFormalHanja), SRes(@SSpecialHangul)] do
          FFormats.Add(Name);
      fkCustom:
        begin
          FCustom.Text := PlainFormat(FChoice.Text);
          for var Id in [0, 1, 2, 3, 4, 37, 38, 39, 40, 5, 6, 7, 8, 41, 42, 43, 44, 9, 10, 11, 48, 12, 13, 14, 15, 16, 17, 18, 19,
            20, 21, 22, 45, 47, 46, 49, 31, 32, 33] do
            FFormats.Add(BuiltInFormat(Id));
        end;
    end;
    if Kind in [fkDate, fkTime, fkFraction, fkSpecial] then
    begin
      var Offers := FormatsOf(Kind);
      for var I := 0 to High(Offers) do
        if Offers[I] = FChoice.Text then
          FFormats.SelectedIndex := I;
    end;
    FFormats.Invalidate;
  finally
    FIsFilling := False;
  end;
  ShowSample;
end;

procedure TSheetFormatDialog.FillNegatives;
begin
  FFormats.Items.Clear;
  for var Negative := Low(TNegativeKind) to High(TNegativeKind) do
  begin
    var Choice := FChoice;
    Choice.Negative := Negative;
    var Color: Integer;
    var Item := FFormats.Add(Trim(ShowValue(TSheetValue.OfNumber(NegativeSample), Choice.AsFormat, Color)));
    Item.Color := ColorOfSheet(Color, clNone);
  end;
  FFormats.SelectedIndex := Ord(FChoice.Negative);
  FFormats.Invalidate;
end;

procedure TSheetFormatDialog.ShowSample;
begin
  if (sfFormat in FMixed) and not (sfFormat in FTouched) then
  begin
    FSample.Caption := '';
    Exit;
  end;
  var Value := FGrid.Sheet.Value[FGrid.ActiveRow, FGrid.ActiveCol];
  var Format := FChoice.AsFormat;
  FSample.Caption := if IsUsableFormat(Format) then ShowValue(Value, Format) else '';
end;

procedure TSheetFormatDialog.KindPicked(ASender: TObject; AIndex: Integer);
begin
  if FIsFilling or (AIndex < 0) or (TFormatKind(AIndex) = FChoice.Kind) and not (sfFormat in FMixed) then
    Exit;
  var Before := FChoice;
  FChoice := ChoiceOf(FStyle.NumberFormat);
  if FChoice.Kind <> TFormatKind(AIndex) then
  begin
    FChoice := TFormatChoice.Make(TFormatKind(AIndex));
    { a custom one begins with the one that was chosen before it }
    if FChoice.Kind = fkCustom then
      FChoice.Text := Before.AsFormat;
  end;
  Include(FTouched, sfFormat);
  ShowKind;
end;

procedure TSheetFormatDialog.NumberChanged(Sender: TObject);
begin
  if FIsFilling then
    Exit;
  FChoice.Decimals := EnsureRange(Round(FDecimals.Value), 0, MaxDecimals);
  if FChoice.Kind = fkNumber then
    FChoice.HasCommas := FCommas.Checked;
  if FChoice.Kind in [fkCurrency, fkAccounting] then
    FChoice.Symbol := Max(0, FSymbols.ItemIndex);
  Include(FTouched, sfFormat);
  if FChoice.Kind in [fkNumber, fkCurrency] then
  begin
    FIsFilling := True;
    try
      FillNegatives;
    finally
      FIsFilling := False;
    end;
  end;
  ShowSample;
end;

procedure TSheetFormatDialog.FormatPicked(ASender: TObject; AIndex: Integer);
begin
  if FIsFilling or (AIndex < 0) then
    Exit;
  Include(FTouched, sfFormat);
  case FChoice.Kind of
    fkNumber, fkCurrency: FChoice.Negative := TNegativeKind(AIndex);
    fkCustom: FCustom.Text := FFormats.Items[AIndex].Caption;
  else
    FChoice.Text := FormatsOf(FChoice.Kind)[AIndex];
  end;
  ShowSample;
end;

procedure TSheetFormatDialog.CustomChanged(Sender: TObject);
begin
  if FIsFilling then
    Exit;
  FChoice.Text := PlainFormat(FCustom.Text);
  Include(FTouched, sfFormat);
  ShowSample;
end;

{ ---- alignment ---- }

procedure TSheetFormatDialog.BuildAlignment(APage: TWinControl);
begin
  AddLabel(APage, SRes(@SAlignHorizontal), 16, 16, 80);
  FHAlign := AddCombo(APage, [SRes(@SAlignGeneral), SRes(@SAlignLeft), SRes(@SAlignCenter), SRes(@SAlignRight), SRes(@SAlignJustify)], 100, 16, 180);
  FHAlign.ItemIndex := if sfHAlign in FMixed then -1 else Ord(FStyle.HAlign);
  FHAlign.OnChange := AlignmentChanged;
  AddLabel(APage, SRes(@SAlignIndent), 300, 16, 70);
  FIndent := TSpinEdit.Create(Self);
  FIndent.Parent := APage;
  FIndent.Min := 0;
  FIndent.Max := 250;
  FIndent.SetBounds(Px(374), Px(16), Px(80), Px(RowSize));
  FIndent.Value := FStyle.Indent;
  if sfIndent in FMixed then
    FIndent.Text := '';
  FIndent.OnChange := AlignmentChanged;
  AddLabel(APage, SRes(@SAlignVertical), 16, 50, 80);
  FVAlign := AddCombo(APage, [SRes(@SAlignTop), SRes(@SAlignCenter), SRes(@SAlignBottom)], 100, 50, 180);
  FVAlign.ItemIndex := if sfVAlign in FMixed then -1 else Ord(FStyle.VAlign);
  FVAlign.OnChange := AlignmentChanged;
  FWrap := AddCheck(APage, SRes(@SAlignWrap), 16, 96, 300);
  FWrap.State := if sfWrap in FMixed then cbGrayed else (if FStyle.Wrap then cbChecked else cbUnchecked);
  FWrap.OnClick := AlignmentChanged;
  FMerge := AddCheck(APage, SRes(@SAlignMerge), 16, 126, 300);
  FMerge.Checked := FIsMerged;
  FMerge.Enabled := (Length(FGrid.Areas) = 1) and (FIsMerged or not FGrid.CurrentArea.IsCell);
end;

procedure TSheetFormatDialog.AlignmentChanged(Sender: TObject);
begin
  if FIsFilling then
    Exit;
  if (Sender = FHAlign) and (FHAlign.ItemIndex >= 0) then
  begin
    FStyle.HAlign := TSheetHAlign(FHAlign.ItemIndex);
    Include(FTouched, sfHAlign);
    { only at a side }
    if not (FStyle.HAlign in [haLeft, haRight]) then
    begin
      FStyle.Indent := 0;
      Include(FTouched, sfIndent);
      FIsFilling := True;
      try
        FIndent.Value := 0;
      finally
        FIsFilling := False;
      end;
    end;
  end
  else if Sender = FIndent then
  begin
    FStyle.Indent := EnsureRange(Round(FIndent.Value), 0, 250);
    Include(FTouched, sfIndent);
    { an indent is from the left when nothing else is said }
    if (FStyle.Indent > 0) and not (FStyle.HAlign in [haLeft, haRight]) then
    begin
      FStyle.HAlign := haLeft;
      Include(FTouched, sfHAlign);
      FIsFilling := True;
      try
        FHAlign.ItemIndex := Ord(haLeft);
      finally
        FIsFilling := False;
      end;
    end;
  end
  else if (Sender = FVAlign) and (FVAlign.ItemIndex >= 0) then
  begin
    FStyle.VAlign := TSheetVAlign(FVAlign.ItemIndex);
    Include(FTouched, sfVAlign);
  end
  else if Sender = FWrap then
  begin
    FStyle.Wrap := FWrap.Checked;
    Include(FTouched, sfWrap);
  end;
end;

{ ---- the font ---- }

procedure TSheetFormatDialog.BuildFont(APage: TWinControl);
begin
  AddLabel(APage, SRes(@SFormatFont), 16, 8, 220);
  FFontName := TFontComboBox.Create(Self);
  FFontName.Parent := APage;
  FFontName.SetBounds(Px(16), Px(34), Px(240), Px(RowSize));
  AddLabel(APage, SRes(@SFontStyle), 268, 8, 140);
  FFontStyle := AddCombo(APage, [SRes(@SFontRegular), SRes(@SFontItalic), SRes(@SFontBold), SRes(@SFontBoldItalic)], 268, 34, 150);
  AddLabel(APage, SRes(@SFontSize), 430, 8, 98);
  FFontSize := TFontSizeComboBox.Create(Self);
  FFontSize.Parent := APage;
  FFontSize.SetBounds(Px(430), Px(34), Px(98), Px(RowSize));
  FUnderline := AddCheck(APage, SRes(@SFontUnderline), 16, 76, 200);
  FStrike := AddCheck(APage, SRes(@SFontStrike), 16, 106, 200);
  AddLabel(APage, SRes(@SFontColor), 268, 76, 60);
  FFontColor := TColorButton.Create(Self);
  FFontColor.Parent := APage;
  FFontColor.SetBounds(Px(332), Px(76), Px(196), Px(RowSize));
  AddLabel(APage, SRes(@SFormatSample), 16, 146, 200);
  FFontSample := TPanel.Create(Self);
  FFontSample.Parent := APage;
  FFontSample.Caption := '';
  FFontSample.Border.Visible := True;
  FFontSample.SetBounds(Px(16), Px(172), Px(512), Px(100));
  FFontSample.OnPaint := PaintFontSample;

  if not (sfFontName in FMixed) then
    FFontName.SelectedFont := FStyle.FontName;
  FFontStyle.ItemIndex := if sfFontStyle in FMixed then -1 else Ord(FStyle.Italic) + 2 * Ord(FStyle.Bold);
  if not (sfFontSize in FMixed) then
    FFontSize.SelectedSize := FStyle.FontSize;
  FUnderline.State := if sfUnderline in FMixed then cbGrayed else (if FStyle.Underline then cbChecked else cbUnchecked);
  FStrike.State := if sfStrike in FMixed then cbGrayed else (if FStyle.Strike then cbChecked else cbUnchecked);
  FFontColor.Color := ColorOfSheet(FStyle.FontColor, clBlack);
  FFontName.OnFontChange := FontNamed;
  FFontSize.OnSizeChange := FontSized;
  FFontStyle.OnChange := FontChanged;
  FUnderline.OnClick := FontChanged;
  FStrike.OnClick := FontChanged;
  FFontColor.OnChange := FontChanged;
end;

procedure TSheetFormatDialog.FontNamed(Sender: TObject; const AName: string);
begin
  if FIsFilling or (AName = '') then
    Exit;
  FStyle.FontName := AName;
  Include(FTouched, sfFontName);
  FFontSample.Invalidate;
end;

procedure TSheetFormatDialog.FontSized(Sender: TObject; ASize: Double);
begin
  if FIsFilling or (ASize < 1) then
    Exit;
  FStyle.FontSize := Min(409, ASize);
  Include(FTouched, sfFontSize);
  FFontSample.Invalidate;
end;

procedure TSheetFormatDialog.FontChanged(Sender: TObject);
begin
  if FIsFilling then
    Exit;
  if (Sender = FFontStyle) and (FFontStyle.ItemIndex >= 0) then
  begin
    FStyle.Italic := Odd(FFontStyle.ItemIndex);
    FStyle.Bold := FFontStyle.ItemIndex >= 2;
    Include(FTouched, sfFontStyle);
  end
  else if Sender = FUnderline then
  begin
    FStyle.Underline := FUnderline.Checked;
    Include(FTouched, sfUnderline);
  end
  else if Sender = FStrike then
  begin
    FStyle.Strike := FStrike.Checked;
    Include(FTouched, sfStrike);
  end
  else if Sender = FFontColor then
  begin
    FStyle.FontColor := SheetColorOf(FFontColor.Color);
    Include(FTouched, sfFontColor);
  end;
  FFontSample.Invalidate;
end;

procedure TSheetFormatDialog.PaintFontSample(Sender: TObject; AD2D: TD2DCanvas);
const
  Text = '가나다AaBbCc';
begin
  if AD2D = nil then
    Exit;
  { as large as the box allows }
  AD2D.SetFont(FStyle.FontName, Min(48, FStyle.FontSize), FStyle.Bold, FStyle.Italic);
  AD2D.DrawTextRect(FFontSample.ClientRect, Text, taCenter, ColorOfSheet(FStyle.FontColor, Theme('text')), 1.0, 0, False,
    FStyle.Underline, FStyle.Strike);
end;

{ ---- borders ---- }

{ the inner lines, which the platform has no picture of }
procedure AddLineIcons;

  procedure Add(const AName, APath: string);
  begin
    if TSvgIconRegistry.Contains(AName) then
      Exit;
    { the registry outlives this package: not its constants }
    var Name := AName;
    var Path := APath;
    UniqueString(Name);
    UniqueString(Path);
    TSvgIconRegistry.Add(Name, Path);
  end;

const
  Corners = 'M4 4h2v2H4z M4 18h2v2H4z M18 4h2v2h-2z M18 18h2v2h-2z ';
begin
  Add('border-horizontal', Corners + 'M11 4h2v2h-2z M11 18h2v2h-2z M4 10.5h16v3H4z');
  Add('border-vertical', Corners + 'M4 11h2v2H4z M18 11h2v2h-2z M10.5 4h3v16h-3z');
  Add('border-inner', Corners + 'M11 4h2v16h-2z M4 11h7v2H4z M13 11h7v2h-7z');
end;

procedure TSheetFormatDialog.BuildBorders(APage: TWinControl);
begin
  AddLineIcons;
  AddLabel(APage, SRes(@SBorderLine), 16, 8, 160);
  FLines := TSheetLinePicker.Create(Self);
  FLines.Parent := APage;
  FLines.SetBounds(Px(16), Px(34), Px(176), Px(136));
  AddLabel(APage, SRes(@SFontColor), 16, 180, 40);
  FLineColor := TColorButton.Create(Self);
  FLineColor.Parent := APage;
  FLineColor.Color := clBlack;
  FLineColor.SetBounds(Px(56), Px(180), Px(136), Px(RowSize));
  FLineColor.OnChange := LineColorChanged;

  AddButton(APage, SRes(@SBorderNone), 'border-none', 212, 34, 100,
    procedure
    begin
      SetEdges([seTop, seBottom, seLeft, seRight, seInnerRows, seInnerCols], False);
    end);
  AddButton(APage, SRes(@SBorderOutline), 'border-outer', 320, 34, 100,
    procedure
    begin
      SetEdges([seTop, seBottom, seLeft, seRight], True);
    end);
  var HasRows := False;
  var HasCols := False;
  for var Area in FGrid.Areas do
  begin
    HasRows := HasRows or (Area.RowCount > 1);
    HasCols := HasCols or (Area.ColCount > 1);
  end;
  AddButton(APage, SRes(@SBorderInside), 'border-inner', 428, 34, 100,
    procedure
    begin
      SetEdges([seInnerRows, seInnerCols], True);
    end).Enabled := HasRows or HasCols;
  FEdgeView := TSheetEdgeView.Create(Self);
  FEdgeView.Parent := APage;
  FEdgeView.SetBounds(Px(212), Px(74), Px(316), Px(170));
  FEdgeView.OnEdge := EdgeClicked;
  FEdgeView.ShowEdges(FEdges, HasRows, HasCols);
  { by the keyboard too }
  var Left := 212;
  var AddEdge := procedure(const AIcon: string; AEdge: TSheetEdge; AIsThere: Boolean)
    begin
      var Edge := AEdge;
      AddButton(APage, '', AIcon, Left, 252, 36, procedure begin EdgeClicked(nil, Edge); end).Enabled := AIsThere;
      Inc(Left, 42);
    end;
  AddEdge('border-top', seTop, True);
  AddEdge('border-horizontal', seInnerRows, HasRows);
  AddEdge('border-bottom', seBottom, True);
  AddEdge('border-left', seLeft, True);
  AddEdge('border-vertical', seInnerCols, HasCols);
  AddEdge('border-right', seRight, True);
end;

procedure TSheetFormatDialog.LineColorChanged(Sender: TObject);
begin
  FLines.Color := FLineColor.Color;
end;

procedure TSheetFormatDialog.SetEdges(const AEdges: array of TSheetEdge; AIsOn: Boolean);
begin
  var HasRows := False;
  var HasCols := False;
  for var Area in FGrid.Areas do
  begin
    HasRows := HasRows or (Area.RowCount > 1);
    HasCols := HasCols or (Area.ColCount > 1);
  end;
  for var Edge in AEdges do
  begin
    FEdges[Edge].Border.Style := if AIsOn then FLines.Line else slNone;
    FEdges[Edge].Border.Color := if FLines.Color = clNone then 0 else SheetColorOf(FLines.Color);
    FEdges[Edge].IsMixed := False;
    FEdges[Edge].IsTouched := True;
  end;
  FEdgeView.ShowEdges(FEdges, HasRows, HasCols);
end;

{ the same line once more takes it away }
procedure TSheetFormatDialog.EdgeClicked(Sender: TObject; AEdge: TSheetEdge);
begin
  var State := FEdges[AEdge];
  var Color := if FLines.Color = clNone then 0 else SheetColorOf(FLines.Color);
  var IsThere := not State.IsMixed and (State.Border.Style = FLines.Line) and
    ((State.Border.Color = Color) or ((State.Border.Color = NoColor) and (Color = 0)));
  SetEdges([AEdge], not IsThere);
end;

{ ---- the fill ---- }

procedure TSheetFormatDialog.BuildFill(APage: TWinControl);
begin
  AddLabel(APage, SRes(@SFillColor), 16, 8, 200);
  AddButton(APage, SRes(@SFillNone), '', 16, 34, 120, procedure begin FillPicked(nil, clNone); end);
  FFill := TColorPalette.Create(Self);
  FFill.Parent := APage;
  FFill.Left := Px(16);
  FFill.Top := Px(72);
  if not (sfFill in FMixed) then
    FFill.Selected := ColorOfSheet(FStyle.Fill, clNone);
  FFill.OnPick := FillPicked;
  AddLabel(APage, SRes(@SFormatSample), 340, 8, 180);
  FFillSample := TPanel.Create(Self);
  FFillSample.Parent := APage;
  FFillSample.Caption := '';
  FFillSample.Border.Visible := True;
  FFillSample.SetBounds(Px(340), Px(34), Px(188), Px(80));
  FFillSample.Color := ColorOfSheet(if sfFill in FMixed then NoColor else FStyle.Fill, Theme('input.bg'));
end;

procedure TSheetFormatDialog.FillPicked(ASender: TObject; AColor: TColor);
begin
  FStyle.Fill := SheetColorOf(AColor);
  Include(FTouched, sfFill);
  FFill.Selected := AColor;
  FFillSample.Color := ColorOfSheet(FStyle.Fill, Theme('input.bg'));
end;

{ ---- the end ---- }

function TSheetFormatDialog.Apply: Boolean;
begin
  if sfFormat in FTouched then
  begin
    FStyle.NumberFormat := FChoice.AsFormat;
    if not IsUsableFormat(FStyle.NumberFormat) then
    begin
      MessageDlg(SRes(@SFormatWrong), mtWarning, [mbOK], 0);
      Exit(False);
    end;
  end;
  Result := True;
  var Chosen := FStyle;
  var Fields := FTouched;
  FGrid.Book.BeginChange;
  try
    if Fields <> [] then
      FGrid.StyleSelected(
        procedure(var AStyle: TSheetStyle)
        begin
          if sfFormat in Fields then
            AStyle.NumberFormat := Chosen.NumberFormat;
          if sfHAlign in Fields then
            AStyle.HAlign := Chosen.HAlign;
          if sfVAlign in Fields then
            AStyle.VAlign := Chosen.VAlign;
          if sfIndent in Fields then
            AStyle.Indent := Chosen.Indent;
          if sfWrap in Fields then
            AStyle.Wrap := Chosen.Wrap;
          if sfFontName in Fields then
            AStyle.FontName := Chosen.FontName;
          if sfFontSize in Fields then
            AStyle.FontSize := Chosen.FontSize;
          if sfFontStyle in Fields then
          begin
            AStyle.Bold := Chosen.Bold;
            AStyle.Italic := Chosen.Italic;
          end;
          if sfUnderline in Fields then
            AStyle.Underline := Chosen.Underline;
          if sfStrike in Fields then
            AStyle.Strike := Chosen.Strike;
          if sfFontColor in Fields then
            AStyle.FontColor := Chosen.FontColor;
          if sfFill in Fields then
            AStyle.Fill := Chosen.Fill;
        end);
    for var Edge := Low(TSheetEdge) to High(TSheetEdge) do
      if FEdges[Edge].IsTouched then
        FGrid.EdgeSelected(Edge, FEdges[Edge].Border);
    if FMerge.Checked <> FIsMerged then
      FGrid.ToggleMerge(False);
  finally
    FGrid.Book.EndChange;
  end;
end;

procedure TSheetFormatDialog.FooterClicked(AButton: TDialogButton);
begin
  if AButton <> dbOK then
    ModalResult := mrCancel
  else if Apply then
    ModalResult := mrOk;
end;

var
  SheetDialogStrings: array[0..89] of TResStringItem;

initialization
  SheetDialogStrings[0].Res := @SFindTitle; SheetDialogStrings[0].Name := 'SFindTitle';
  SheetDialogStrings[1].Res := @SFindTab; SheetDialogStrings[1].Name := 'SFindTab';
  SheetDialogStrings[2].Res := @SReplaceTab; SheetDialogStrings[2].Name := 'SReplaceTab';
  SheetDialogStrings[3].Res := @SFindText; SheetDialogStrings[3].Name := 'SFindText';
  SheetDialogStrings[4].Res := @SReplaceText; SheetDialogStrings[4].Name := 'SReplaceText';
  SheetDialogStrings[5].Res := @SFindWithin; SheetDialogStrings[5].Name := 'SFindWithin';
  SheetDialogStrings[6].Res := @SFindSheet; SheetDialogStrings[6].Name := 'SFindSheet';
  SheetDialogStrings[7].Res := @SFindBook; SheetDialogStrings[7].Name := 'SFindBook';
  SheetDialogStrings[8].Res := @SFindOrder; SheetDialogStrings[8].Name := 'SFindOrder';
  SheetDialogStrings[9].Res := @SFindRows; SheetDialogStrings[9].Name := 'SFindRows';
  SheetDialogStrings[10].Res := @SFindColumns; SheetDialogStrings[10].Name := 'SFindColumns';
  SheetDialogStrings[11].Res := @SFindLookIn; SheetDialogStrings[11].Name := 'SFindLookIn';
  SheetDialogStrings[12].Res := @SFindFormulas; SheetDialogStrings[12].Name := 'SFindFormulas';
  SheetDialogStrings[13].Res := @SFindValues; SheetDialogStrings[13].Name := 'SFindValues';
  SheetDialogStrings[14].Res := @SFindCase; SheetDialogStrings[14].Name := 'SFindCase';
  SheetDialogStrings[15].Res := @SFindWhole; SheetDialogStrings[15].Name := 'SFindWhole';
  SheetDialogStrings[16].Res := @SFindReplaceAll; SheetDialogStrings[16].Name := 'SFindReplaceAll';
  SheetDialogStrings[17].Res := @SFindReplace; SheetDialogStrings[17].Name := 'SFindReplace';
  SheetDialogStrings[18].Res := @SFindAll; SheetDialogStrings[18].Name := 'SFindAll';
  SheetDialogStrings[19].Res := @SFindNextOne; SheetDialogStrings[19].Name := 'SFindNextOne';
  SheetDialogStrings[20].Res := @SFindNothing; SheetDialogStrings[20].Name := 'SFindNothing';
  SheetDialogStrings[21].Res := @SFindCount; SheetDialogStrings[21].Name := 'SFindCount';
  SheetDialogStrings[22].Res := @SFindReplaced; SheetDialogStrings[22].Name := 'SFindReplaced';
  SheetDialogStrings[23].Res := @SFindCell; SheetDialogStrings[23].Name := 'SFindCell';
  SheetDialogStrings[24].Res := @SFormatTitle; SheetDialogStrings[24].Name := 'SFormatTitle';
  SheetDialogStrings[25].Res := @SFormatNumbers; SheetDialogStrings[25].Name := 'SFormatNumbers';
  SheetDialogStrings[26].Res := @SFormatAlignment; SheetDialogStrings[26].Name := 'SFormatAlignment';
  SheetDialogStrings[27].Res := @SFormatFont; SheetDialogStrings[27].Name := 'SFormatFont';
  SheetDialogStrings[28].Res := @SFormatBorders; SheetDialogStrings[28].Name := 'SFormatBorders';
  SheetDialogStrings[29].Res := @SFormatFill; SheetDialogStrings[29].Name := 'SFormatFill';
  SheetDialogStrings[30].Res := @SFormatCategory; SheetDialogStrings[30].Name := 'SFormatCategory';
  SheetDialogStrings[31].Res := @SFormatSample; SheetDialogStrings[31].Name := 'SFormatSample';
  SheetDialogStrings[32].Res := @SFormatGeneral; SheetDialogStrings[32].Name := 'SFormatGeneral';
  SheetDialogStrings[33].Res := @SFormatNumber; SheetDialogStrings[33].Name := 'SFormatNumber';
  SheetDialogStrings[34].Res := @SFormatCurrency; SheetDialogStrings[34].Name := 'SFormatCurrency';
  SheetDialogStrings[35].Res := @SFormatAccounting; SheetDialogStrings[35].Name := 'SFormatAccounting';
  SheetDialogStrings[36].Res := @SFormatDate; SheetDialogStrings[36].Name := 'SFormatDate';
  SheetDialogStrings[37].Res := @SFormatTime; SheetDialogStrings[37].Name := 'SFormatTime';
  SheetDialogStrings[38].Res := @SFormatPercent; SheetDialogStrings[38].Name := 'SFormatPercent';
  SheetDialogStrings[39].Res := @SFormatFraction; SheetDialogStrings[39].Name := 'SFormatFraction';
  SheetDialogStrings[40].Res := @SFormatScientific; SheetDialogStrings[40].Name := 'SFormatScientific';
  SheetDialogStrings[41].Res := @SFormatText; SheetDialogStrings[41].Name := 'SFormatText';
  SheetDialogStrings[42].Res := @SFormatSpecial; SheetDialogStrings[42].Name := 'SFormatSpecial';
  SheetDialogStrings[43].Res := @SFormatCustom; SheetDialogStrings[43].Name := 'SFormatCustom';
  SheetDialogStrings[44].Res := @SFormatDecimals; SheetDialogStrings[44].Name := 'SFormatDecimals';
  SheetDialogStrings[45].Res := @SFormatCommas; SheetDialogStrings[45].Name := 'SFormatCommas';
  SheetDialogStrings[46].Res := @SFormatSymbol; SheetDialogStrings[46].Name := 'SFormatSymbol';
  SheetDialogStrings[47].Res := @SFormatNoSymbol; SheetDialogStrings[47].Name := 'SFormatNoSymbol';
  SheetDialogStrings[48].Res := @SFormatNegatives; SheetDialogStrings[48].Name := 'SFormatNegatives';
  SheetDialogStrings[49].Res := @SFormatKindList; SheetDialogStrings[49].Name := 'SFormatKindList';
  SheetDialogStrings[50].Res := @SFormatWrong; SheetDialogStrings[50].Name := 'SFormatWrong';
  SheetDialogStrings[51].Res := @SSpecialPost6; SheetDialogStrings[51].Name := 'SSpecialPost6';
  SheetDialogStrings[52].Res := @SSpecialPost5; SheetDialogStrings[52].Name := 'SSpecialPost5';
  SheetDialogStrings[53].Res := @SSpecialPhone3; SheetDialogStrings[53].Name := 'SSpecialPhone3';
  SheetDialogStrings[54].Res := @SSpecialPhone4; SheetDialogStrings[54].Name := 'SSpecialPhone4';
  SheetDialogStrings[55].Res := @SSpecialResident; SheetDialogStrings[55].Name := 'SSpecialResident';
  SheetDialogStrings[56].Res := @SSpecialHanja; SheetDialogStrings[56].Name := 'SSpecialHanja';
  SheetDialogStrings[57].Res := @SSpecialFormalHanja; SheetDialogStrings[57].Name := 'SSpecialFormalHanja';
  SheetDialogStrings[58].Res := @SSpecialHangul; SheetDialogStrings[58].Name := 'SSpecialHangul';
  SheetDialogStrings[59].Res := @SAlignHorizontal; SheetDialogStrings[59].Name := 'SAlignHorizontal';
  SheetDialogStrings[60].Res := @SAlignVertical; SheetDialogStrings[60].Name := 'SAlignVertical';
  SheetDialogStrings[61].Res := @SAlignIndent; SheetDialogStrings[61].Name := 'SAlignIndent';
  SheetDialogStrings[62].Res := @SAlignGeneral; SheetDialogStrings[62].Name := 'SAlignGeneral';
  SheetDialogStrings[63].Res := @SAlignLeft; SheetDialogStrings[63].Name := 'SAlignLeft';
  SheetDialogStrings[64].Res := @SAlignCenter; SheetDialogStrings[64].Name := 'SAlignCenter';
  SheetDialogStrings[65].Res := @SAlignRight; SheetDialogStrings[65].Name := 'SAlignRight';
  SheetDialogStrings[66].Res := @SAlignJustify; SheetDialogStrings[66].Name := 'SAlignJustify';
  SheetDialogStrings[67].Res := @SAlignTop; SheetDialogStrings[67].Name := 'SAlignTop';
  SheetDialogStrings[68].Res := @SAlignBottom; SheetDialogStrings[68].Name := 'SAlignBottom';
  SheetDialogStrings[69].Res := @SAlignWrap; SheetDialogStrings[69].Name := 'SAlignWrap';
  SheetDialogStrings[70].Res := @SAlignMerge; SheetDialogStrings[70].Name := 'SAlignMerge';
  SheetDialogStrings[71].Res := @SFontStyle; SheetDialogStrings[71].Name := 'SFontStyle';
  SheetDialogStrings[72].Res := @SFontSize; SheetDialogStrings[72].Name := 'SFontSize';
  SheetDialogStrings[73].Res := @SFontRegular; SheetDialogStrings[73].Name := 'SFontRegular';
  SheetDialogStrings[74].Res := @SFontItalic; SheetDialogStrings[74].Name := 'SFontItalic';
  SheetDialogStrings[75].Res := @SFontBold; SheetDialogStrings[75].Name := 'SFontBold';
  SheetDialogStrings[76].Res := @SFontBoldItalic; SheetDialogStrings[76].Name := 'SFontBoldItalic';
  SheetDialogStrings[77].Res := @SFontUnderline; SheetDialogStrings[77].Name := 'SFontUnderline';
  SheetDialogStrings[78].Res := @SFontStrike; SheetDialogStrings[78].Name := 'SFontStrike';
  SheetDialogStrings[79].Res := @SFontColor; SheetDialogStrings[79].Name := 'SFontColor';
  SheetDialogStrings[80].Res := @SBorderLine; SheetDialogStrings[80].Name := 'SBorderLine';
  SheetDialogStrings[81].Res := @SBorderNone; SheetDialogStrings[81].Name := 'SBorderNone';
  SheetDialogStrings[82].Res := @SBorderOutline; SheetDialogStrings[82].Name := 'SBorderOutline';
  SheetDialogStrings[83].Res := @SBorderInside; SheetDialogStrings[83].Name := 'SBorderInside';
  SheetDialogStrings[84].Res := @SFillColor; SheetDialogStrings[84].Name := 'SFillColor';
  SheetDialogStrings[85].Res := @SFillNone; SheetDialogStrings[85].Name := 'SFillNone';
  SheetDialogStrings[86].Res := @STableTitle; SheetDialogStrings[86].Name := 'STableTitle';
  SheetDialogStrings[87].Res := @STablePlace; SheetDialogStrings[87].Name := 'STablePlace';
  SheetDialogStrings[88].Res := @STableHeader; SheetDialogStrings[88].Name := 'STableHeader';
  SheetDialogStrings[89].Res := @STableWrong; SheetDialogStrings[89].Name := 'STableWrong';
  RegisterLangStrings('Vcl.SheetDialogs', SheetDialogStrings);

finalization
  UnregisterLangStrings(SheetDialogStrings);

end.
