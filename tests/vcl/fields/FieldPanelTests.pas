{ TFieldPanel and TFieldBox: places, widths, hiding, the labels, Tab, another monitor's DPI, and how often it lays out. }
unit FieldPanelTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.Graphics,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.Buttons,
  Vcl.CheckControls,
  Vcl.Panel,
  Vcl.FieldPanel,
  Vcl.UIAProvider,
  Vcl.UIAutomation,
  Vcl.FormFile,
  Vcl.FormFile.Design,
  Vcl.FormFile.Surface,
  Vcl.Designer,
  Vcl.Forms,
  BaseDialog,
  WasteForm,
  WasteMoreForm,
  ProductForm;
{$ENDREGION}

type
  { counts its paints }
  TCountingForm = class(TForm)
  private
    FPaints: Integer;
  protected
    procedure WndProc(var AMessage: TMessage); override;
  end;

  TFieldPanelTests = class(TTestCase)
  private
    FForm: TCountingForm;
    FPanel: TFieldPanel;
    function  Field(const ACaption: string; ASize: TFieldSize = fsHalf): TFieldBox;
    function  EditField(const ACaption: string; ASize: TFieldSize = fsHalf): TFieldBox;
    function  EditIn(ABox: TFieldBox): TEdit;
    procedure Pump;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  public
    procedure RunBare; override;
  published
    procedure TwoColumns_ShareTheWidth;
    procedure Full_TakesARow_Short_IsShort;
    procedure Narrow_BecomesOneColumn;
    procedure Inputs_ShareWhatButtonsLeave;
    procedure TooWideForAColumn_KeepsTheInputs;
    procedure ShortInputs_AreEachShort;
    procedure RequiredMark_CanBeOff;
    procedure LabelText_StandsAtTheEdge;
    procedure NoCaption_KeepsTheLabelsPlace;
    procedure NewRow_StartsALine;
    procedure LabelWidth_FollowsTheLongestShown;
    procedure LabelGroup_IsAlike;
    procedure Baselines_AreOneLine;
    procedure Hidden_ClosesUp;
    procedure AllControlsHidden_HidesTheField;
    procedure OneControlHidden_SharesAgain;
    procedure Heading_HidesWithItsFields;
    procedure ManyChanges_LayOutOnce;
    procedure ShownForm_ComesToRest;
    procedure Tab_InTheWrittenOrder;
    procedure AccessKey_GoesToTheFirstInput;
    procedure ScreenReader_Names;
    procedure LineCount_And_FillHeight;
    procedure WrappedLabel_IsAsHighAsItsText;
    procedure ReserveText_HoldsTheInputStill;
    procedure Metrics_MoveAShownPanel;
    procedure Before_PutsItInFront;
    procedure ExtendedForm_AddsAmongTheBasesFields;
    procedure FitForm_KeepsTheFooter;
    procedure FitForm_IsFinalBeforeItShows;
    procedure FitForm_KeepsWhatTheUserAdded;
    procedure FitForm_BelowOtherParts;
    procedure FitForm_StopsAtTheScreen;
    procedure OtherMonitor_SamePlaces;
    procedure FormFile_PlacesAreWarnedAbout;
    procedure Designer_WritesNoPlaces;
    procedure Designer_PutsAFieldAround;
    procedure Designer_DragChangesTheOrder;
    procedure Designer_DroppedOutside_GoesBack;
    procedure Pictures;
  end;

implementation

const
  PW_CLIENTONLY = 1;
  PW_RENDERFULLCONTENT = 2;

type
  TWindowReach = class(Vcl.Base.Controls.TWinControl);

procedure TCountingForm.WndProc(var AMessage: TMessage);
begin
  { WM_UI_PAINT }
  if (AMessage.Msg = WM_PAINT) or (AMessage.Msg = WM_APP + 1) then
    Inc(FPaints);
  inherited;
end;

const
  { those that show a window; Pictures needs a desktop that is painted }
  SHOWN_TESTS = 'ManyChanges_LayOutOnce,ShownForm_ComesToRest,Tab_InTheWrittenOrder,AccessKey_GoesToTheFirstInput,' +
    'Metrics_MoveAShownPanel,FitForm_KeepsTheFooter,FitForm_IsFinalBeforeItShows,FitForm_KeepsWhatTheUserAdded,' +
    'FitForm_BelowOtherParts,FitForm_StopsAtTheScreen,OtherMonitor_SamePlaces';

procedure TFieldPanelTests.RunBare;
begin
  if not RanOnOwnDesktop(Self, SHOWN_TESTS) then
    inherited RunBare;
end;

procedure TFieldPanelTests.SetUp;
begin
  FForm := TCountingForm.CreateNew(nil);
  FForm.ClientWidth := 600;
  FForm.ClientHeight := 400;
  FPanel := TFieldPanel.Create(FForm);
  FPanel.Align := alTop;
  FPanel.Parent := FForm;
end;

procedure TFieldPanelTests.TearDown;
begin
  FreeAndNil(FForm);
end;

function TFieldPanelTests.Field(const ACaption: string; ASize: TFieldSize): TFieldBox;
begin
  Result := TFieldBox.Create(FForm);
  Result.Caption := ACaption;
  Result.Size := ASize;
  Result.Parent := FPanel;
end;

function TFieldPanelTests.EditField(const ACaption: string; ASize: TFieldSize): TFieldBox;
begin
  Result := Field(ACaption, ASize);
  var Edit := TEdit.Create(FForm);
  Edit.Parent := Result;
end;

function TFieldPanelTests.EditIn(ABox: TFieldBox): TEdit;
begin
  for var I := 0 to ABox.ControlCount - 1 do
    if ABox.Controls[I] is TEdit then
      Exit(TEdit(ABox.Controls[I]));
  Result := nil;
end;

procedure TFieldPanelTests.Pump;
begin
  for var I := 1 to 15 do
  begin
    Application.ProcessMessages;
    Sleep(10);
  end;
end;

procedure TFieldPanelTests.TwoColumns_ShareTheWidth;
begin
  var One := EditField('이름');
  var Two := EditField('전화');
  var Three := EditField('주소');
  FPanel.UpdateLayout;

  { 600 - 2 * 16, less the 24 between }
  Chk.AreEqual(16, One.Left);
  Chk.AreEqual(272, One.Width);
  Chk.AreEqual(16 + 272 + 24, Two.Left);
  Chk.AreEqual(272, Two.Width);
  Chk.AreEqual(One.Top, Two.Top);
  Chk.AreEqual(16, One.Top);
  Chk.AreEqual(16, Three.Left);
  Chk.AreEqual(One.Top + 32, Three.Top);
  Chk.AreEqual(24, EditIn(One).Height);
  Chk.AreEqual(272, EditIn(One).Left + EditIn(One).Width);
  Chk.AreEqual(16 + 24 + 8 + 24 + 16, FPanel.Height);
end;

procedure TFieldPanelTests.Full_TakesARow_Short_IsShort;
begin
  EditField('이름');
  var Whole := EditField('주소', fsFull);
  var Short := EditField('우편번호', fsShort);
  var Beside := EditField('전화');
  FPanel.UpdateLayout;

  Chk.AreEqual(568, Whole.Width);
  Chk.AreEqual(48, Whole.Top);
  Chk.AreEqual(96, EditIn(Short).Width);
  Chk.AreEqual(Short.Top, Beside.Top);
  Chk.AreEqual(16 + 272 + 24, Beside.Left);
end;

procedure TFieldPanelTests.Narrow_BecomesOneColumn;
begin
  var One := EditField('이름');
  var Two := EditField('전화');
  FPanel.UpdateLayout;
  Chk.AreEqual(2, FPanel.ShownColumns);

  FForm.ClientWidth := 320;
  FPanel.UpdateLayout;
  Chk.AreEqual(1, FPanel.ShownColumns);
  Chk.AreEqual(16, Two.Left);
  Chk.AreEqual(One.Top + 32, Two.Top);
  Chk.AreEqual(320 - 32, One.Width);

  FForm.ClientWidth := 600;
  FPanel.UpdateLayout;
  Chk.AreEqual(2, FPanel.ShownColumns);
  Chk.AreEqual(One.Top, Two.Top);
end;

procedure TFieldPanelTests.Inputs_ShareWhatButtonsLeave;
begin
  var Box := Field('사유', fsFull);
  var First := TEdit.Create(FForm);
  First.Parent := Box;
  var Second := TEdit.Create(FForm);
  Second.Parent := Box;
  var Button := TButton.Create(FForm);
  Button.Caption := '찾기...';
  Button.Parent := Box;
  FPanel.UpdateLayout;

  Chk.IsTrue(Abs(First.Width - Second.Width) <= 1, 'alike');
  Chk.AreEqual(Button.PreferredWidth, Button.Width);
  Chk.AreEqual(First.Left + First.Width + 8, Second.Left);
  Chk.AreEqual(Second.Left + Second.Width + 8, Button.Left);
  Chk.AreEqual(568, Button.Left + Button.Width);
  Chk.AreEqual(24, Button.Height, 'beside an input');

  var Alone := Field('');
  var Other := TButton.Create(FForm);
  Other.Caption := '불러오기...';
  Other.Parent := Alone;
  FPanel.UpdateLayout;
  Chk.AreEqual(28, Other.Height, 'by itself');
end;

{ a half field whose controls do not fit into a column: it takes the row, its input ends with the column's }
procedure TFieldPanelTests.TooWideForAColumn_KeepsTheInputs;
begin
  FPanel.LabelWidth := 90;
  FForm.ClientWidth := 560;
  var Above := EditField('이름');
  EditField('전화');
  var Box := EditField('우편번호');
  var Button := TButton.Create(FForm);
  Button.Caption := '주소 찾기 단추...';
  Button.Parent := Box;
  var Beside := EditField('팩스');
  FPanel.UpdateLayout;
  Chk.AreEqual(2, FPanel.ShownColumns);
  Chk.AreEqual(EditIn(Above).Left + EditIn(Above).Width, EditIn(Box).Left + EditIn(Box).Width);
  Chk.AreEqual(EditIn(Box).Left + EditIn(Box).Width + 8, Button.Left);
  Chk.IsTrue(Beside.Top > Box.Top, 'the row is taken');

  Box.Size := fsFull;
  FPanel.UpdateLayout;
  Chk.AreEqual(Box.Width, Button.Left + Button.Width, 'a full one reaches the end');

  { one column: as before, to the end }
  Box.Size := fsHalf;
  FPanel.ColumnCount := 1;
  FPanel.UpdateLayout;
  Chk.AreEqual(Box.Width, Button.Left + Button.Width);
end;

procedure TFieldPanelTests.ShortInputs_AreEachShort;
begin
  var Box := EditField('기간', fsShort);
  var Till := TEdit.Create(FForm);
  Till.Parent := Box;
  FPanel.UpdateLayout;
  Chk.AreEqual(96, EditIn(Box).Width);
  Chk.AreEqual(96, Till.Width);

  FPanel.LabelWidth := 90;
  FPanel.UpdateLayout;
  Chk.AreEqual(96, Till.Width, 'the field takes the row rather');
  Chk.AreEqual(568, Box.Width);
end;

procedure TFieldPanelTests.RequiredMark_CanBeOff;

  function ToldRequired(AEdit: TEdit): Boolean;
  begin
    var Provider: IRawElementProviderSimple := TUIAProvider.Create(AEdit);
    var Value: OleVariant;
    Provider.GetPropertyValue(UIA_IsRequiredForFormPropertyId, Value);
    Result := Value;
  end;

begin
  var Box := EditField('이름');
  FPanel.UpdateLayout;
  var Plain := FPanel.ShownLabelWidth;
  Chk.IsFalse(ToldRequired(EditIn(Box)));

  EditIn(Box).Required := True;
  FPanel.UpdateLayout;
  Chk.IsTrue(Box.CaptionLabel.Required);
  Chk.IsTrue(FPanel.ShownLabelWidth > Plain, 'room for the mark');
  FieldMetrics.ShowRequiredMark := False;
  try
    FPanel.UpdateLayout;
    Chk.IsFalse(Box.CaptionLabel.Required);
    Chk.AreEqual(Plain, FPanel.ShownLabelWidth);
    Chk.IsTrue(EditIn(Box).Required);
    Chk.IsTrue(ToldRequired(EditIn(Box)), 'a screen reader still hears it');
  finally
    FieldMetrics.ShowRequiredMark := True;
  end;
end;

{ the margin a label keeps beside its text is outside: the text starts where the inputs do }
procedure TFieldPanelTests.LabelText_StandsAtTheEdge;
begin
  var Box := EditField('이름', fsFull);
  var Note := Field('', fsFull);
  var Text := TLabel.Create(FForm);
  Text.Caption := '설명';
  Text.Parent := Note;
  FPanel.UpdateLayout;
  Chk.AreEqual(-4, Box.CaptionLabel.Left);
  Chk.AreEqual(EditIn(Box).Left, Text.Left + 4);
end;

procedure TFieldPanelTests.NoCaption_KeepsTheLabelsPlace;
begin
  FPanel.ColumnCount := 1;
  var Named := EditField('사업자등록번호');
  var Box := Field('');
  var Check := TCheckBox.Create(FForm);
  Check.Caption := '거래하지 않음';
  Check.Parent := Box;
  FPanel.UpdateLayout;

  Chk.AreEqual(EditIn(Named).Left, Check.Left);
  Chk.IsTrue(Check.Width < 200, 'as wide as its caption');
  Chk.IsFalse(Box.CaptionLabel.Visible);
end;

procedure TFieldPanelTests.NewRow_StartsALine;
begin
  var One := EditField('이름');
  var Two := EditField('전화');
  Two.NewRow := True;
  FPanel.UpdateLayout;
  Chk.AreEqual(16, Two.Left);
  Chk.AreEqual(One.Top + 32, Two.Top);
end;

procedure TFieldPanelTests.LabelWidth_FollowsTheLongestShown;
begin
  EditField('이름');
  var Long := EditField('Business registration number');
  FPanel.UpdateLayout;
  var Wide := FPanel.ShownLabelWidth;
  Chk.IsTrue(Wide > 100, 'the long one: ' + Wide.ToString);

  Long.Visible := False;
  FPanel.UpdateLayout;
  Chk.IsTrue(FPanel.ShownLabelWidth < 60, 'the short one: ' + FPanel.ShownLabelWidth.ToString);

  { another language }
  Long.Visible := True;
  Long.Caption := '번호';
  FPanel.UpdateLayout;
  Chk.IsTrue(FPanel.ShownLabelWidth < 60);

  FPanel.LabelWidth := 90;
  FPanel.UpdateLayout;
  Chk.AreEqual(98, EditIn(Long).Left);
end;

procedure TFieldPanelTests.LabelGroup_IsAlike;
begin
  EditField('이름');
  FPanel.LabelGroup := 'all';
  var Other := TFieldPanel.Create(FForm);
  Other.LabelGroup := 'all';
  Other.Align := alTop;
  Other.Parent := FForm;
  var Box := TFieldBox.Create(FForm);
  Box.Caption := '사업자등록번호';
  Box.Parent := Other;
  FPanel.UpdateLayout;
  Chk.AreEqual(Other.ShownLabelWidth, FPanel.ShownLabelWidth);

  Box.Caption := '가장 긴 이름의 사업자등록번호';
  FPanel.UpdateLayout;
  Chk.AreEqual(Other.ShownLabelWidth, FPanel.ShownLabelWidth);
  Chk.IsTrue(FPanel.ShownLabelWidth > 100);
end;

procedure TFieldPanelTests.Baselines_AreOneLine;
begin
  var Box := EditField('이름', fsFull);
  var Edit := EditIn(Box);
  Edit.Font.Size := 14;
  var Note := TLabel.Create(FForm);
  Note.Caption := '원';
  Note.Parent := Box;
  var Lines := Field('비고', fsFull);
  var Memo := TMemo.Create(FForm);
  Memo.Parent := Lines;
  FPanel.UpdateLayout;

  var Line := Edit.Top + Edit.TextBaseline;
  Chk.IsTrue(Abs(Box.CaptionLabel.Top + Box.CaptionLabel.TextBaseline - Line) <= 1, 'the caption');
  Chk.IsTrue(Abs(Note.Top + Note.TextBaseline - Line) <= 1, 'the label behind');
  Chk.IsTrue(Abs(Lines.CaptionLabel.Top + Lines.CaptionLabel.TextBaseline - Memo.Top - Memo.TextBaseline) <= 1, 'the first line');
  Chk.IsTrue(Edit.Height >= 24);
end;

procedure TFieldPanelTests.Hidden_ClosesUp;
begin
  FPanel.ColumnCount := 1;
  var One := EditField('하나');
  var Two := EditField('둘');
  var Three := EditField('셋');
  FPanel.UpdateLayout;
  var Height := FPanel.Height;

  Two.Visible := False;
  FPanel.UpdateLayout;
  Chk.AreEqual(One.Top + 32, Three.Top);
  Chk.AreEqual(Height - 32, FPanel.Height);

  Two.Visible := True;
  FPanel.UpdateLayout;
  Chk.AreEqual(One.Top + 32, Two.Top);
  Chk.AreEqual(One.Top + 64, Three.Top);
  Chk.AreEqual(Height, FPanel.Height);
end;

procedure TFieldPanelTests.AllControlsHidden_HidesTheField;
begin
  FPanel.ColumnCount := 1;
  var One := EditField('하나');
  var Two := EditField('둘');
  EditIn(One).Visible := False;
  FPanel.UpdateLayout;
  Chk.IsFalse(One.IsShown);
  Chk.IsTrue(One.Visible, 'its own Visible stays');
  Chk.AreEqual(16, Two.Top);
  Chk.AreEqual(0, One.Height);

  EditIn(One).Visible := True;
  FPanel.UpdateLayout;
  Chk.AreEqual(48, Two.Top);
end;

procedure TFieldPanelTests.OneControlHidden_SharesAgain;
begin
  var Box := EditField('사유', fsFull);
  var Second := TEdit.Create(FForm);
  Second.Parent := Box;
  FPanel.UpdateLayout;
  var Half := EditIn(Box).Width;
  Second.Visible := False;
  FPanel.UpdateLayout;
  Chk.IsTrue(EditIn(Box).Width >= 2 * Half + 8);
end;

procedure TFieldPanelTests.Heading_HidesWithItsFields;
begin
  FPanel.ColumnCount := 1;
  var First := EditField('하나');
  var Heading := TFieldHeading.Create(FForm);
  Heading.Caption := '단가';
  Heading.Parent := FPanel;
  var Under := EditField('둘');
  var Gap := TFieldHeading.Create(FForm);
  Gap.Parent := FPanel;
  var Last := EditField('셋');
  FPanel.UpdateLayout;
  Chk.AreEqual(First.Top + 32 + 12, Heading.Top);
  Chk.AreEqual(Heading.Top + 32, Under.Top);
  Chk.AreEqual(Under.Top + 32 + 12, Last.Top, 'without a caption only the gap');

  Under.Visible := False;
  FPanel.UpdateLayout;
  Chk.AreEqual(0, Heading.Height);
  Chk.AreEqual(First.Top + 32 + 12, Last.Top);
end;

procedure TFieldPanelTests.ManyChanges_LayOutOnce;
begin
  for var I := 1 to 40 do
    EditField('칸 ' + I.ToString);
  FForm.Show;
  Pump;
  var Before := FPanel.LayoutCount;
  for var I := 0 to FPanel.ControlCount - 1 do
    if (FPanel.Controls[I] is TFieldBox) and (I mod 2 = 0) then
      FPanel.Controls[I].Visible := False;
  Chk.AreEqual(Before, FPanel.LayoutCount, 'not yet');
  Pump;
  Chk.AreEqual(Before + 1, FPanel.LayoutCount);
end;

procedure TFieldPanelTests.ShownForm_ComesToRest;
begin
  for var I := 1 to 12 do
    EditField('칸 ' + I.ToString);
  var Wrapped := Field('', fsFull);
  var Note := TLabel.Create(FForm);
  Note.WordWrap := True;
  Note.Caption := '두 줄로 접히는 긴 설명 글자입니다. 두 줄로 접히는 긴 설명 글자입니다. 두 줄로 접히는 긴 설명 글자입니다.';
  Note.Parent := Wrapped;
  FPanel.FitForm := True;
  FForm.Show;
  Pump;
  var Layouts := FPanel.LayoutCount;
  Chk.IsTrue(Layouts <= 4, 'to show it: ' + Layouts.ToString);
  FForm.FPaints := 0;
  Pump;
  Chk.IsTrue(FForm.FPaints <= 1, 'paints at rest: ' + FForm.FPaints.ToString);
  Chk.AreEqual(Layouts, FPanel.LayoutCount);

  Note.Caption := '짧게';
  Pump;
  Chk.IsTrue(FPanel.LayoutCount - Layouts <= 2, 'one text: ' + (FPanel.LayoutCount - Layouts).ToString);
  FForm.FPaints := 0;
  Pump;
  Chk.IsTrue(FForm.FPaints <= 1, 'paints at rest after it: ' + FForm.FPaints.ToString);
end;

procedure TFieldPanelTests.Tab_InTheWrittenOrder;
begin
  var One := EditField('하나');
  var Two := EditField('둘');
  var Three := EditField('셋');
  FForm.Show;
  EditIn(One).SetFocus;
  Two.Visible := False;
  FPanel.UpdateLayout;
  FForm.SelectNext(EditIn(One), True, True);
  Chk.IsTrue(EditIn(Three).Focused, 'over the hidden one');
  Two.Visible := True;
  FPanel.UpdateLayout;
  EditIn(One).SetFocus;
  FForm.SelectNext(EditIn(One), True, True);
  Chk.IsTrue(EditIn(Two).Focused);
end;

procedure TFieldPanelTests.AccessKey_GoesToTheFirstInput;
begin
  EditField('이름(&N)');
  var Phone := EditField('전화(&P)');
  FForm.Show;
  FPanel.UpdateLayout;
  SendMessage(FForm.Handle, WM_SYSCHAR, Ord('p'), 1 shl 29);
  Chk.IsTrue(EditIn(Phone).Focused);

  Phone.Visible := False;
  FPanel.UpdateLayout;
  FForm.ActiveControl := nil;
  SendMessage(FForm.Handle, WM_SYSCHAR, Ord('p'), 1 shl 29);
  Chk.IsFalse(EditIn(Phone).Focused, 'hidden');
end;

procedure TFieldPanelTests.ScreenReader_Names;
begin
  var Box := EditField('기간(&T):', fsFull);
  var Till := TEdit.Create(FForm);
  Till.Hint := '끝';
  Till.Parent := Box;
  var Find := TButton.Create(FForm);
  Find.Caption := '찾기';
  Find.Parent := Box;
  FPanel.UpdateLayout;
  Chk.AreEqual('기간', UIALabelNameOf(EditIn(Box)));
  Chk.AreEqual('기간 끝', UIALabelNameOf(Till));
  Chk.AreEqual('', UIALabelNameOf(Find));
  Till.Hint := '';
  Chk.AreEqual('기간 2', UIALabelNameOf(Till));
  Chk.AreEqual('기간', TCustomLabel.CaptionFor(EditIn(Box)), 'a message about the input');
end;

procedure TFieldPanelTests.LineCount_And_FillHeight;
begin
  var Box := Field('메모', fsFull);
  var Memo := TMemo.Create(FForm);
  Memo.Parent := Box;
  FPanel.UpdateLayout;
  var Three := Memo.Height;
  Box.LineCount := 6;
  FPanel.UpdateLayout;
  Chk.IsTrue((Memo.Height > Three + 30) and (Memo.Height < Three * 2), 'six lines: ' + Memo.Height.ToString);

  Box.LineCount := 0;
  Box.FillHeight := True;
  var Below := EditField('전화');
  FPanel.Align := alClient;
  FPanel.UpdateLayout;
  Chk.AreEqual(400 - 16, Below.Top + Below.Height);
  Chk.AreEqual(Below.Top - 8, Box.Top + Memo.Top + Memo.Height);
end;

procedure TFieldPanelTests.WrappedLabel_IsAsHighAsItsText;
begin
  FPanel.ColumnCount := 1;
  FForm.ClientWidth := 400;
  EditField('상시 근로자');
  var Box := Field('');
  var Note := TLabel.Create(FForm);
  Note.WordWrap := True;
  Note.Caption := '파트타임도 한 사람으로 셉니다. 5명 이상이면 연장·야간·휴일근로 가산, 공휴일 유급, 연차가 적용됩니다.';
  Note.Parent := Box;
  var Below := EditField('계정');
  FPanel.UpdateLayout;
  Chk.IsTrue(Note.Height >= 28, 'two lines: ' + Note.Height.ToString);
  { the text ends at the field's edge, the label's own margin is outside }
  Chk.AreEqual(Box.Width, Note.Left + Note.Width - 4);
  Chk.AreEqual(Box.Top + Box.Height + 8, Below.Top);

  Note.Caption := '짧은 글';
  FPanel.UpdateLayout;
  Chk.AreEqual(Box.Top + 32, Below.Top, 'one line now');
end;

procedure TFieldPanelTests.ReserveText_HoldsTheInputStill;
begin
  var Box := EditField('수량', fsFull);
  Box.ReserveText := '남음 0,000개';
  var Rest := TLabel.Create(FForm);
  Rest.Parent := Box;
  FPanel.UpdateLayout;
  var Width := EditIn(Box).Width;
  for var Text in ['남음 1개', '남음 12개', '남음 1,234개'] do
  begin
    Rest.Caption := Text;
    FPanel.UpdateLayout;
    Chk.IsTrue(Abs(Width - EditIn(Box).Width) <= 1, Text);
  end;
  Rest.Caption := '남음 1,234,567개 (다른 창고 포함)';
  FPanel.UpdateLayout;
  Chk.IsTrue(EditIn(Box).Width < Width - 20, 'a longer one gets its width');
end;

procedure TFieldPanelTests.Metrics_MoveAShownPanel;
begin
  FPanel.ColumnCount := 1;
  var One := EditField('하나');
  var Two := EditField('둘');
  FForm.Show;
  Pump;
  FieldMetrics.RowPitch := 40;
  try
    Pump;
    Chk.AreEqual(One.Top + 40, Two.Top);
  finally
    FieldMetrics.RowPitch := 32;
  end;
  Pump;
  Chk.AreEqual(One.Top + 32, Two.Top);
end;

procedure TFieldPanelTests.Before_PutsItInFront;
begin
  FPanel.ColumnCount := 1;
  var One := EditField('하나');
  var Two := EditField('둘');
  var Added := EditField('더한 것');
  var Next := EditField('또 하나');
  Added.Before := Two;
  Next.Before := Two;
  FPanel.UpdateLayout;
  Chk.AreEqual(One.Top + 32, Added.Top);
  Chk.AreEqual(One.Top + 64, Next.Top);
  Chk.AreEqual(One.Top + 96, Two.Top);
  var Count := FPanel.LayoutCount;
  FPanel.UpdateLayout;
  Chk.AreEqual(Count, FPanel.LayoutCount, 'it stays so');
end;

procedure TFieldPanelTests.ExtendedForm_AddsAmongTheBasesFields;
begin
  var Form := TWasteMoreForm.Create(nil);
  try
    Form.Fields.UpdateLayout;
    Chk.AreEqual(Form.DayField.Top + 32, Form.PlaceField.Top);
    Chk.AreEqual(Form.PlaceField.Top + 32, Form.ReasonField.Top);
    Chk.AreEqual(Form.MemoField.Top + 32, Form.CheckedField.Top);
    { the window's height too }
    Chk.AreEqual(16 + 7 * 32 - 8 + 16 + 52, Form.ClientHeight);
  finally
    Form.Free;
  end;
end;

procedure TFieldPanelTests.FitForm_KeepsTheFooter;
begin
  var Form := TWasteForm.Create(nil);
  try
    { five lines, the strip }
    Chk.AreEqual(16 + 5 * 32 - 8 + 16 + 52, Form.ClientHeight, 'before it has a window');
    Form.Show;
    Pump;
    Chk.AreEqual(Form.Fields.Top + Form.Fields.Height, Form.Footer.Top);
    Form.MemoField.Visible := False;
    Pump;
    Chk.AreEqual(Form.Fields.Top + Form.Fields.Height, Form.Footer.Top);
    Chk.AreEqual(16 + 4 * 32 - 8 + 16, Form.Fields.Height);
  finally
    Form.Free;
  end;
end;

procedure TFieldPanelTests.FitForm_IsFinalBeforeItShows;
begin
  var Form := TWasteForm.Create(nil);
  try
    { the window is there already (its handle was asked for), then the program hides fields and shows it }
    Form.HandleNeeded;
    var Handle := Form.Handle;
    Form.MemoField.Visible := False;
    Form.ReasonField.Visible := False;
    Form.Show;
    var Client: TRect;
    GetClientRect(Handle, Client);
    var Scale := GetDpiForWindow(Handle) / 96;
    Chk.IsTrue(Abs(Client.Height / Scale - (Form.Fields.Top + Form.Fields.Height + 52)) <= 1, 'as Show returns: ' + Client.Height.ToString);
    Chk.AreEqual(16 + 3 * 32 - 8 + 16, Form.Fields.Height);
  finally
    Form.Free;
  end;
end;

procedure TFieldPanelTests.FitForm_KeepsWhatTheUserAdded;
begin
  var Form := TWasteForm.Create(nil);
  try
    Form.BorderStyle := bsSizeable;
    Form.Show;
    Pump;
    var Height := Form.ClientHeight;
    Form.ClientHeight := Height + 60;
    Pump;
    Chk.IsTrue(Abs(Form.ClientHeight - Height - 60) <= 1, 'stays as it was dragged');
    Form.MemoField.Visible := False;
    Pump;
    Chk.IsTrue(Abs(Form.ClientHeight - Height - 60 + 32) <= 1, 'less the line: ' + Form.ClientHeight.ToString);
  finally
    Form.Free;
  end;
end;

{ fields, a grid, a strip, fields again, the buttons: whichever changes, the form is as high as all of them }
procedure TFieldPanelTests.FitForm_BelowOtherParts;

  function Part(AAlign: TAlign; AHeight: Integer): TPanel;
  begin
    Result := TPanel.Create(FForm);
    Result.Height := AHeight;
    Result.Align := AAlign;
    Result.Parent := FForm;
  end;

begin
  FPanel.ColumnCount := 1;
  EditField('하나');
  var Above := EditField('둘');
  var Grid := Part(alTop, 100);
  Grid.Top := 1000;
  var Under := TFieldPanel.Create(FForm);
  Under.Top := 2000;
  Under.Align := alTop;
  Under.FitForm := True;
  Under.Parent := FForm;
  var Box := TFieldBox.Create(FForm);
  Box.Parent := Under;
  var Strip := Part(alBottom, 52);
  FForm.Show;
  Pump;
  Chk.AreEqual(88 + 100 + 56 + 52, FForm.ClientHeight);
  Chk.AreEqual(Under.Top + Under.Height, Strip.Top);

  Above.Visible := False;
  Pump;
  Chk.AreEqual(56 + 100 + 56 + 52, FForm.ClientHeight, 'the panel above changed');
  Grid.Height := 130;
  Pump;
  Chk.AreEqual(56 + 130 + 56 + 52, FForm.ClientHeight, 'the grid changed');
end;

procedure TFieldPanelTests.FitForm_StopsAtTheScreen;
begin
  FPanel.ColumnCount := 1;
  for var I := 1 to 100 do
    EditField('칸 ' + I.ToString);
  FPanel.FitForm := True;
  FForm.Show;
  Pump;
  Chk.IsTrue(FForm.ClientHeight * GetDpiForWindow(FForm.Handle) div 96 <= Screen.WorkAreaRect.Height, 'on the screen');
  Chk.IsTrue(FPanel.Height <= FForm.ClientHeight + 1);
  Chk.IsTrue(FPanel.NeededHeight > FPanel.Height, 'it scrolls');
  var Last := TFieldBox(FPanel.Controls[FPanel.ControlCount - 1]);
  if not (FPanel.Controls[FPanel.ControlCount - 1] is TFieldBox) then
    Last := TFieldBox(FPanel.Controls[FPanel.ControlCount - 2]);
  EditIn(Last).SetFocus;
  Pump;
  Chk.IsTrue(Last.Top + Last.Height <= FPanel.Height, 'the focused one is brought into view');
end;

procedure SetDpi(AForm: TCustomForm; ADpi: Integer);
begin
  var Place: TRect;
  GetWindowRect(AForm.Handle, Place);
  var Now := GetDpiForWindow(AForm.Handle);
  Place.Width := MulDiv(Place.Width, ADpi, Now);
  Place.Height := MulDiv(Place.Height, ADpi, Now);
  SendMessage(AForm.Handle, WM_DPICHANGED, MakeWParam(ADpi, ADpi), LPARAM(@Place));
end;

procedure TFieldPanelTests.OtherMonitor_SamePlaces;
begin
  var Form := TProductForm.Create(nil);
  try
    Form.Show;
    Pump;
    var Before: TArray<TRect> := nil;
    for var I := 0 to Form.Fields.ControlCount - 1 do
      Before := Before + [Form.Fields.Controls[I].BoundsRect];
    var Height := Form.ClientHeight;
    SetDpi(Form, 144);
    Pump;
    Chk.IsTrue(Abs(Form.ClientHeight - Height) <= 2, 'the form: ' + Form.ClientHeight.ToString);
    for var I := 0 to High(Before) do
    begin
      var After := Form.Fields.Controls[I].BoundsRect;
      Chk.IsTrue((Abs(After.Left - Before[I].Left) <= 2) and (Abs(After.Top - Before[I].Top) <= 2) and
        (Abs(After.Width - Before[I].Width) <= 2) and (Abs(After.Height - Before[I].Height) <= 2),
        Form.Fields.Controls[I].Name);
    end;
  finally
    Form.Free;
  end;
end;

const
  PLACED = 'format 1'#10#10'form FieldsDesign: TFieldsDesign {'#10'  Width = 400'#10'  Panel: TFieldPanel {'#10 +
    '    Align = alTop'#10'    One: TFieldBox {'#10'      Bounds = (1, 2, 3, 4)'#10'      Caption = "하나"'#10 +
    '      OneEdit: TEdit {'#10'        Width = 200'#10'        Align = alLeft'#10'      }'#10'    }'#10 +
    '    Two: TFieldBox {'#10'      Caption = "둘"'#10'      TwoEdit: TEdit {'#10'      }'#10'    }'#10'  }'#10'}'#10;

procedure TFieldPanelTests.FormFile_PlacesAreWarnedAbout;
begin
  var Root := TForm.CreateNew(nil);
  try
    var Design := TDesignedForm.Create(Root, PLACED, 'fields.form', []);
    try
      Chk.AreEqual(0, Length(Design.Diagnostics), 'the form is good');
      Chk.AreEqual(3, Length(Design.Warnings));
      Chk.AreEqual('LUMI1022', Design.Warnings[0].Code);
      Chk.AreEqual(8, Design.Warnings[0].Line);
      Chk.Contains(Design.Warnings[0].ToText, 'Warning');
      Chk.Contains(Design.Warnings[0].ToJson, '"severity":"warning"');
    finally
      Design.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure TFieldPanelTests.Designer_WritesNoPlaces;
begin
  var Root := TForm.CreateNew(nil);
  try
    var Design := TDesignedForm.Create(Root, PLACED, 'fields.form', []);
    try
      TWindowReach(Root).SettleLayouts;
      var Text := Design.Save;
      for var Word in ['Bounds', 'Height', 'Left', 'alLeft'] do
        Chk.IsTrue(Pos(Word, Text) = 0, Word + ' in ' + Text);
      Chk.Contains(Text, 'Align = alTop');
      Chk.Contains(Text, 'Width = 400');
    finally
      Design.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure TFieldPanelTests.Designer_PutsAFieldAround;
begin
  var Root := TForm.CreateNew(nil);
  try
    var Design := TDesignedForm.Create(Root, PLACED, 'fields.form', []);
    try
      var Designer := TFormDesigner.CreateDesigned(Design);
      try
        TWindowReach(Root).Designer := Designer;
        TWindowReach(Root).SettleLayouts;
        var Panel := Root.FindComponent('Panel') as TFieldPanel;
        var Added := Designer.AddControl(TEdit, Panel, 20, 200);
        Chk.IsTrue(Added.Parent is TFieldBox, 'a field around it');
        Chk.IsTrue(Added.Parent.Parent = Panel);
        Chk.IsTrue(Added.Parent.Owner = Root, 'the form file has it');
        { in front of the first }
        Designer.AddControl(TFieldBox, Panel, 18, 17);
        var Text := Designer.Save;
        Chk.IsTrue((Pos('FieldBox2: TFieldBox', Text) > 0) and (Pos('FieldBox2: TFieldBox', Text) < Pos('One: TFieldBox', Text)), Text);
        Chk.IsTrue(Pos('Two: TFieldBox', Text) < Pos('FieldBox1: TFieldBox', Text), Text);
      finally
        TWindowReach(Root).Designer := nil;
        Designer.Free;
      end;
    finally
      Design.Free;
    end;
  finally
    Root.Free;
  end;
end;

{ the second field dragged over the first one's left half: it comes before it }
procedure TFieldPanelTests.Designer_DragChangesTheOrder;
begin
  var Root := TForm.CreateNew(nil);
  try
    var Design := TDesignedForm.Create(Root, PLACED, 'fields.form', []);
    try
      var Designer := TFormDesigner.CreateDesigned(Design);
      try
        TWindowReach(Root).Designer := Designer;
        TWindowReach(Root).SettleLayouts;
        var Two := Root.FindComponent('Two') as TFieldBox;
        { on its label }
        var FromX := Two.Left + 3;
        var FromY := Two.Top + 8;
        Designer.IsDesignMsg(Root, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(FromX, FromY));
        Designer.IsDesignMsg(Root, WM_MOUSEMOVE, MK_LBUTTON, MakeLParam(19, 20));
        TWindowReach(Root).SettleLayouts;
        Chk.IsTrue(Two.Left < FromX - 3, 'it follows the mouse');
        Designer.IsDesignMsg(Root, WM_LBUTTONUP, 0, MakeLParam(19, 20));
        TWindowReach(Root).SettleLayouts;
        var Text := Designer.Save;
        Chk.IsTrue(Pos('Two: TFieldBox', Text) < Pos('One: TFieldBox', Text), Text);
        Chk.AreEqual(16, Two.Left);
        Chk.AreEqual(16, Two.Top);
      finally
        TWindowReach(Root).Designer := nil;
        Designer.Free;
      end;
    finally
      Design.Free;
    end;
  finally
    Root.Free;
  end;
end;

{ over the bare form: a field without its panel would be lost there }
procedure TFieldPanelTests.Designer_DroppedOutside_GoesBack;
begin
  var Root := TForm.CreateNew(nil);
  try
    var Design := TDesignedForm.Create(Root, PLACED, 'fields.form', []);
    try
      var Designer := TFormDesigner.CreateDesigned(Design);
      try
        TWindowReach(Root).Designer := Designer;
        TWindowReach(Root).SettleLayouts;
        var Two := Root.FindComponent('Two') as TFieldBox;
        var Before := Two.BoundsRect;
        Designer.IsDesignMsg(Root, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(Two.Left + 3, Two.Top + 8));
        Designer.IsDesignMsg(Root, WM_MOUSEMOVE, MK_LBUTTON, MakeLParam(30, 300));
        Designer.IsDesignMsg(Root, WM_LBUTTONUP, 0, MakeLParam(30, 300));
        TWindowReach(Root).SettleLayouts;
        Chk.IsTrue(Two.Parent is TFieldPanel, 'in its panel');
        Chk.IsTrue(Two.BoundsRect = Before, 'where it was');
        { an arrow key does not move what the panel places }
        Designer.MoveSelected(8, 0);
        Chk.IsTrue(Two.BoundsRect = Before, 'after a key');
      finally
        TWindowReach(Root).Designer := nil;
        Designer.Free;
      end;
    finally
      Design.Free;
    end;
  finally
    Root.Free;
  end;
end;

{ LUMI_FIELD_PICTURES=<folder>: the two example forms at 100 and 150 percent }
procedure TFieldPanelTests.Pictures;

  procedure Save(AForm: TCustomForm; const AName: string);
  begin
    var Client: TRect;
    GetClientRect(AForm.Handle, Client);
    var Shot := autofree TBitmap.Create;
    Shot.SetSize(Client.Width, Client.Height);
    PrintWindow(AForm.Handle, Shot.Canvas.Handle, PW_CLIENTONLY or PW_RENDERFULLCONTENT);
    Shot.SaveToFile(IncludeTrailingPathDelimiter(GetEnvironmentVariable('LUMI_FIELD_PICTURES')) + AName + '.bmp');
  end;

  procedure Shoot(AForm: TCustomForm; const AName: string);
  begin
    AForm.Show;
    for var Dpi in [96, 144] do
    begin
      SetDpi(AForm, Dpi);
      Pump;
      Save(AForm, AName + '-' + (Dpi * 100 div 96).ToString);
    end;
  end;

begin
  if GetEnvironmentVariable('LUMI_FIELD_PICTURES') = '' then
    Exit;
  var Waste := autofree TWasteForm.Create(nil);
  Shoot(Waste, 'waste');
  var Product := autofree TProductForm.Create(nil);
  Product.MemoEdit.Text := '첫 줄'#13#10'둘째 줄';
  Shoot(Product, 'product');

  { in a designer: a field selected, then on its way over the first one }
  var Root := TForm.CreateNew(nil);
  var Design := TDesignedForm.Create(Root, PLACED, 'fields.form', []);
  var Designer := TFormDesigner.CreateDesigned(Design);
  TWindowReach(Root).Designer := Designer;
  Root.Show;
  Pump;
  var Two := Root.FindComponent('Two') as TFieldBox;
  var Point := Two.ClientToParent(System.Types.Point(3, 8), Root);
  Designer.IsDesignMsg(Root, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(Point.X, Point.Y));
  Designer.IsDesignMsg(Root, WM_LBUTTONUP, 0, MakeLParam(Point.X, Point.Y));
  Pump;
  Save(Root, 'design-selected');
  Designer.IsDesignMsg(Root, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(Point.X, Point.Y));
  Designer.IsDesignMsg(Root, WM_MOUSEMOVE, MK_LBUTTON, MakeLParam(24, Point.Y + 4));
  Pump;
  Save(Root, 'design-dragging');
  Designer.IsDesignMsg(Root, WM_LBUTTONUP, 0, MakeLParam(24, Point.Y + 4));
  Pump;
  Save(Root, 'design-dropped');
  TWindowReach(Root).Designer := nil;
  Designer.Free;
  Design.Free;
  Root.Free;
end;

initialization
  RegisterTest(TFieldPanelTests);
end.
