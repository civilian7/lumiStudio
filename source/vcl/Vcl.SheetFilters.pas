unit Vcl.SheetFilters;

{ What the filter list of a spreadsheet offers besides its values: the menu of conditions for texts, numbers or dates, the
  window for two conditions of one's own, and the one for the largest and smallest. All give a TFilterColumn. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Vcl.Controls,
  Vcl.WinControls,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.CheckControls,
  Vcl.ComboBox,
  Vcl.Samples.Spin,
  Vcl.DialogFooter,
  Vcl.Bar,
  Data.Sheet.Filters;
{$ENDREGION}

type
  TSheetColumnKind = (colTexts, colNumbers, colDates);

  { the column a condition is for }
  TSheetFilterSubject = record
    Kind: TSheetColumnKind;
    { what is asked of it now }
    Current: TFilterColumn;
    { '' takes the letter of the column }
    Heading: string;
    { of its dates }
    DateFormat: string;
    Values: TArray<string>;
  end;

  TSheetFilterEvent = reference to procedure(const AColumn: TFilterColumn);

  { two conditions of a column }
  TSheetFilterDialog = class(TReadyDialog)
  strict private
    FSubject: TSheetFilterSubject;
    FConditions: TArray<TFilterCondition>;
    FNeedsAll: Boolean;
    FTests: array[0..1] of TComboBox;
    FTexts: array[0..1] of TComboBox;
    FAndButton: TRadioButton;
    FOrButton: TRadioButton;
    FResult: TFilterColumn;
    procedure FooterClicked(AButton: TDialogButton);
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
  public
    constructor CreateFor(const ASubject: TSheetFilterSubject; const AConditions: TArray<TFilterCondition>; ANeedsAll: Boolean); reintroduce;
    { False when it was cancelled }
    class function Execute(const ASubject: TSheetFilterSubject; const AConditions: TArray<TFilterCondition>; ANeedsAll: Boolean;
      out AColumn: TFilterColumn): Boolean; static;
  end;

  { the largest or the smallest }
  TSheetTopDialog = class(TReadyDialog)
  strict private
    FCurrent: TFilterColumn;
    FEnd: TComboBox;
    FCount: TSpinEdit;
    FMeasure: TComboBox;
    procedure MeasureChanged(Sender: TObject);
    procedure FooterClicked(AButton: TDialogButton);
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
  public
    constructor CreateFor(const ACurrent: TFilterColumn); reintroduce;
    class function Execute(const ACurrent: TFilterColumn; out AColumn: TFilterColumn): Boolean; static;
  end;

var
  { an automatic test chooses in the menu itself; nil in an application }
  FilterMenuDriver: TProc<TPopupMenu>;

{ 'Text Filters' }
function FilterMenuName(AKind: TSheetColumnKind): string;
{ the conditions for such a column, with a mark at the one it has. False when none is marked }
function FillFilterMenu(AMenu: TPopupMenu; const ASubject: TSheetFilterSubject; const AOnChoice: TSheetFilterEvent): Boolean;
{ year, month, day and, when HasTime, hour, minute, second, as the list shows them }
function FilterDateNames(const ADate: TFilterDate; AHasTime: Boolean): TArray<string>;
function FilterHeading(const AHeading, AColumnName: string): string;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Lang,
  Vcl.StdCtrls,
  Vcl.ControlEvents;
{$ENDREGION}

resourcestring
  SFilterTexts = '텍스트 필터';
  SFilterNumbers = '숫자 필터';
  SFilterDates = '날짜 필터';
  SFilterEqual = '같음';
  SFilterNotEqual = '같지 않음';
  SFilterAbove = '보다 큼';
  SFilterAtLeast = '크거나 같음';
  SFilterBelow = '보다 작음';
  SFilterAtMost = '작거나 같음';
  SFilterBegins = '시작 문자';
  SFilterEnds = '끝 문자';
  SFilterContains = '포함';
  SFilterNotContains = '포함하지 않음';
  SFilterBetween = '해당 범위';
  SFilterBefore = '이전';
  SFilterAfter = '이후';
  SFilterTop = '상위 10';
  SFilterAboveAverage = '평균 초과';
  SFilterBelowAverage = '평균 미만';
  SFilterCustom = '사용자 지정 필터';
  SFilterTomorrow = '내일';
  SFilterToday = '오늘';
  SFilterYesterday = '어제';
  SFilterNextWeek = '다음 주';
  SFilterThisWeek = '이번 주';
  SFilterLastWeek = '지난 주';
  SFilterNextMonth = '다음 달';
  SFilterThisMonth = '이번 달';
  SFilterLastMonth = '지난 달';
  SFilterNextQuarter = '다음 분기';
  SFilterThisQuarter = '이번 분기';
  SFilterLastQuarter = '지난 분기';
  SFilterNextYear = '내년';
  SFilterThisYear = '올해';
  SFilterLastYear = '작년';
  SFilterYearToDate = '연간 누계';
  SFilterAllDates = '해당 기간의 모든 날짜';
  SFilterQuarter = '%d사분기';
  SFilterMonths = '1월,2월,3월,4월,5월,6월,7월,8월,9월,10월,11월,12월';
  SFilterYearName = '%d년';
  SFilterDayName = '%d일';
  SFilterHourName = '%d시';
  SFilterMinuteName = '%d분';
  SFilterSecondName = '%d초';
  SFilterNoHeading = '(열 %s)';
  SFilterDialog = '사용자 지정 자동 필터';
  SFilterRowsWhere = '찾을 조건:';
  SFilterAnd = '그리고';
  SFilterOr = '또는';
  SFilterOneSign = '? 기호를 사용하여 한 문자를 나타낼 수 있습니다.';
  SFilterManySign = '* 기호를 사용하여 여러 문자를 나타낼 수 있습니다.';
  SFilterTestEqual = '같음';
  SFilterTestNotEqual = '같지 않음';
  SFilterTestAbove = '보다 큼';
  SFilterTestAtLeast = '크거나 같음';
  SFilterTestBelow = '보다 작음';
  SFilterTestAtMost = '작거나 같음';
  SFilterTestAfter = '이후';
  SFilterTestNotBefore = '이후 또는 같음';
  SFilterTestBefore = '이전';
  SFilterTestNotAfter = '이전 또는 같음';
  SFilterTestBegins = '시작 문자';
  SFilterTestNotBegins = '제외할 시작 문자';
  SFilterTestEnds = '끝 문자';
  SFilterTestNotEnds = '제외할 끝 문자';
  SFilterTestContains = '포함';
  SFilterTestNotContains = '포함하지 않음';
  SFilterTopDialog = '상위 10 자동 필터';
  SFilterShow = '표시';
  SFilterLargest = '상위';
  SFilterSmallest = '하위';
  SFilterItems = '항목';
  SFilterPercent = '%';

const
  RowSize = 26;
  { as Excel limits it }
  MostItems = 500;

function FilterMenuName(AKind: TSheetColumnKind): string;
begin
  case AKind of
    colNumbers: Result := SRes(@SFilterNumbers);
    colDates: Result := SRes(@SFilterDates);
  else
    Result := SRes(@SFilterTexts);
  end;
end;

function FilterHeading(const AHeading, AColumnName: string): string;
begin
  Result := if AHeading = '' then Format(SRes(@SFilterNoHeading), [AColumnName]) else AHeading;
end;

function FilterDateNames(const ADate: TFilterDate; AHasTime: Boolean): TArray<string>;
begin
  Result := [Format(SRes(@SFilterYearName), [ADate.Year]), SRes(@SFilterMonths).Split([','])[ADate.Parts[0] - 1],
    Format(SRes(@SFilterDayName), [ADate.Parts[1]])];
  if AHasTime then
    Result := Result + [Format(SRes(@SFilterHourName), [ADate.Parts[2]]), Format(SRes(@SFilterMinuteName), [ADate.Parts[3]]),
      Format(SRes(@SFilterSecondName), [ADate.Parts[4]])];
end;

{ ---- the menu ---- }

type
  TFilterMenuMaker = class
  strict private
    FSubject: TSheetFilterSubject;
    FOnChoice: TSheetFilterEvent;
    FConditions: TArray<TFilterCondition>;
    FIsMarked: Boolean;
    function Mark(AItem: TMenuItem; AIsOn: Boolean): TMenuItem;
    procedure AddTest(AMenu: TPopupMenu; const ACaption: string; ATest: TFilterTest);
    procedure AddBetween(AMenu: TPopupMenu);
    procedure AddTop(AMenu: TPopupMenu);
    procedure AddCustom(AMenu: TPopupMenu);
    procedure AddDynamic(AMenu: TPopupMenu; const ACaption, AName: string);
    procedure AddPeriod(AParent: TMenuItem; const ACaption, AName: string);
    function DynamicAction(const AName: string): TMenuClickEvent;
    { the window for conditions: those there are when IsCurrent, else AFresh }
    function AskAction(AIsCurrent: Boolean; const AFresh: TArray<TFilterCondition>): TMenuClickEvent;
  public
    constructor Create(const ASubject: TSheetFilterSubject; const AOnChoice: TSheetFilterEvent);
    procedure Fill(AMenu: TPopupMenu);
    property IsMarked: Boolean read FIsMarked;
  end;

constructor TFilterMenuMaker.Create(const ASubject: TSheetFilterSubject; const AOnChoice: TSheetFilterEvent);
begin
  inherited Create;
  FSubject := ASubject;
  FOnChoice := AOnChoice;
  FConditions := ConditionsOf(ASubject.Current, ASubject.DateFormat);
end;

function TFilterMenuMaker.Mark(AItem: TMenuItem; AIsOn: Boolean): TMenuItem;
begin
  Result := AItem;
  Result.Checked := AIsOn;
  FIsMarked := FIsMarked or AIsOn;
end;

{ the menu outlives its maker: an action holds what it needs }
function TFilterMenuMaker.DynamicAction(const AName: string): TMenuClickEvent;
begin
  var OnChoice := FOnChoice;
  var Name := AName;
  var Col := FSubject.Current.Col;
  Result := procedure(ASender: TObject)
    begin
      OnChoice(TFilterColumn.OfDynamic(Col, Name));
    end;
end;

function TFilterMenuMaker.AskAction(AIsCurrent: Boolean; const AFresh: TArray<TFilterCondition>): TMenuClickEvent;
begin
  var OnChoice := FOnChoice;
  var Subject := FSubject;
  var Conditions := if AIsCurrent then FConditions else AFresh;
  var NeedsAll := not AIsCurrent or (Length(FConditions) < 2) or FSubject.Current.NeedsAll;
  Result := procedure(ASender: TObject)
    begin
      var Column: TFilterColumn;
      if TSheetFilterDialog.Execute(Subject, Conditions, NeedsAll, Column) then
        OnChoice(Column);
    end;
end;

procedure TFilterMenuMaker.AddTest(AMenu: TPopupMenu; const ACaption: string; ATest: TFilterTest);
begin
  var IsCurrent := (Length(FConditions) = 1) and (FConditions[0].Test = ATest);
  Mark(AMenu.AddItem(ACaption + '...', AskAction(IsCurrent, [TFilterCondition.Make(ATest, '')])), IsCurrent);
end;

procedure TFilterMenuMaker.AddBetween(AMenu: TPopupMenu);
begin
  var IsCurrent := (Length(FConditions) = 2) and FSubject.Current.NeedsAll and (FConditions[0].Test = ftAtLeast) and
    (FConditions[1].Test = ftAtMost);
  Mark(AMenu.AddItem(SRes(@SFilterBetween) + '...', AskAction(IsCurrent, [TFilterCondition.Make(ftAtLeast, ''),
    TFilterCondition.Make(ftAtMost, '')])), IsCurrent);
end;

procedure TFilterMenuMaker.AddTop(AMenu: TPopupMenu);
begin
  var OnChoice := FOnChoice;
  var Current := FSubject.Current;
  Mark(AMenu.AddItem(SRes(@SFilterTop) + '...',
    procedure(ASender: TObject)
    begin
      var Column: TFilterColumn;
      if TSheetTopDialog.Execute(Current, Column) then
        OnChoice(Column);
    end), Current.Kind = fkTop);
end;

{ marked when what there is has no line of its own }
procedure TFilterMenuMaker.AddCustom(AMenu: TPopupMenu);
begin
  AMenu.AddSeparator;
  var IsThere := FConditions <> nil;
  Mark(AMenu.AddItem(SRes(@SFilterCustom) + '...', AskAction(IsThere, [TFilterCondition.Make(ftEqual, '')])),
    IsThere and not FIsMarked);
end;

procedure TFilterMenuMaker.AddDynamic(AMenu: TPopupMenu; const ACaption, AName: string);
begin
  Mark(AMenu.AddItem(ACaption, DynamicAction(AName)), (FSubject.Current.Kind = fkDynamic) and SameText(FSubject.Current.Dynamic, AName));
end;

procedure TFilterMenuMaker.AddPeriod(AParent: TMenuItem; const ACaption, AName: string);
begin
  var IsCurrent := (FSubject.Current.Kind = fkDynamic) and SameText(FSubject.Current.Dynamic, AName);
  Mark(AParent.AddItem(ACaption, DynamicAction(AName)), IsCurrent);
  if IsCurrent then
    AParent.Checked := True;
end;

procedure TFilterMenuMaker.Fill(AMenu: TPopupMenu);
begin
  AddTest(AMenu, SRes(@SFilterEqual), ftEqual);
  if FSubject.Kind <> colDates then
    AddTest(AMenu, SRes(@SFilterNotEqual), ftNotEqual);
  AMenu.AddSeparator;
  case FSubject.Kind of
    colTexts:
      begin
        AddTest(AMenu, SRes(@SFilterBegins), ftBegins);
        AddTest(AMenu, SRes(@SFilterEnds), ftEnds);
        AMenu.AddSeparator;
        AddTest(AMenu, SRes(@SFilterContains), ftContains);
        AddTest(AMenu, SRes(@SFilterNotContains), ftNotContains);
      end;
    colNumbers:
      begin
        AddTest(AMenu, SRes(@SFilterAbove), ftAbove);
        AddTest(AMenu, SRes(@SFilterAtLeast), ftAtLeast);
        AddTest(AMenu, SRes(@SFilterBelow), ftBelow);
        AddTest(AMenu, SRes(@SFilterAtMost), ftAtMost);
        AddBetween(AMenu);
        AMenu.AddSeparator;
        AddTop(AMenu);
        AddDynamic(AMenu, SRes(@SFilterAboveAverage), 'aboveAverage');
        AddDynamic(AMenu, SRes(@SFilterBelowAverage), 'belowAverage');
      end;
    colDates:
      begin
        AddTest(AMenu, SRes(@SFilterBefore), ftBelow);
        AddTest(AMenu, SRes(@SFilterAfter), ftAbove);
        AddBetween(AMenu);
        AMenu.AddSeparator;
        AddDynamic(AMenu, SRes(@SFilterTomorrow), 'tomorrow');
        AddDynamic(AMenu, SRes(@SFilterToday), 'today');
        AddDynamic(AMenu, SRes(@SFilterYesterday), 'yesterday');
        AMenu.AddSeparator;
        AddDynamic(AMenu, SRes(@SFilterNextWeek), 'nextWeek');
        AddDynamic(AMenu, SRes(@SFilterThisWeek), 'thisWeek');
        AddDynamic(AMenu, SRes(@SFilterLastWeek), 'lastWeek');
        AMenu.AddSeparator;
        AddDynamic(AMenu, SRes(@SFilterNextMonth), 'nextMonth');
        AddDynamic(AMenu, SRes(@SFilterThisMonth), 'thisMonth');
        AddDynamic(AMenu, SRes(@SFilterLastMonth), 'lastMonth');
        AMenu.AddSeparator;
        AddDynamic(AMenu, SRes(@SFilterNextQuarter), 'nextQuarter');
        AddDynamic(AMenu, SRes(@SFilterThisQuarter), 'thisQuarter');
        AddDynamic(AMenu, SRes(@SFilterLastQuarter), 'lastQuarter');
        AMenu.AddSeparator;
        AddDynamic(AMenu, SRes(@SFilterNextYear), 'nextYear');
        AddDynamic(AMenu, SRes(@SFilterThisYear), 'thisYear');
        AddDynamic(AMenu, SRes(@SFilterLastYear), 'lastYear');
        AMenu.AddSeparator;
        AddDynamic(AMenu, SRes(@SFilterYearToDate), 'yearToDate');
        var Periods := AMenu.AddSubmenu(SRes(@SFilterAllDates));
        for var I := 1 to 4 do
          AddPeriod(Periods, Format(SRes(@SFilterQuarter), [I]), 'Q' + IntToStr(I));
        Periods.AddSeparator;
        var Months := SRes(@SFilterMonths).Split([',']);
        for var I := 1 to 12 do
          AddPeriod(Periods, Months[I - 1], 'M' + IntToStr(I));
      end;
  end;
  AddCustom(AMenu);
end;

function FillFilterMenu(AMenu: TPopupMenu; const ASubject: TSheetFilterSubject; const AOnChoice: TSheetFilterEvent): Boolean;
begin
  AMenu.Clear;
  var Maker := autofree TFilterMenuMaker.Create(ASubject, AOnChoice);
  Maker.Fill(AMenu);
  Result := Maker.IsMarked;
end;

{ ---- TSheetFilterDialog ---- }

constructor TSheetFilterDialog.CreateFor(const ASubject: TSheetFilterSubject; const AConditions: TArray<TFilterCondition>;
  ANeedsAll: Boolean);
begin
  FSubject := ASubject;
  FConditions := AConditions;
  FNeedsAll := ANeedsAll;
  inherited CreateNew(nil);
end;

class function TSheetFilterDialog.Execute(const ASubject: TSheetFilterSubject; const AConditions: TArray<TFilterCondition>;
  ANeedsAll: Boolean; out AColumn: TFilterColumn): Boolean;
begin
  var Dialog := autofree TSheetFilterDialog.CreateFor(ASubject, AConditions, ANeedsAll);
  Result := Dialog.ShowModal = mrOk;
  AColumn := Dialog.FResult;
end;

procedure TSheetFilterDialog.InitializeNewForm;
begin
  inherited;
  ContentPadding := 0;
  Caption := SRes(@SFilterDialog);
end;

procedure TSheetFilterDialog.CreateControls;

  procedure AddLabel(const ACaption: string; ATop: Integer);
  begin
    var Line := TLabel.Create(Self);
    Line.Parent := ContentPanel;
    Line.AutoSize := False;
    Line.Caption := ACaption;
    Line.SetBounds(ScaleValue(16), ScaleValue(ATop), ScaleValue(368), ScaleValue(RowSize));
  end;

  function AddRadio(const ACaption: string; ALeft: Integer; AIsOn: Boolean): TRadioButton;
  begin
    Result := TRadioButton.Create(Self);
    Result.Parent := ContentPanel;
    Result.Caption := ACaption;
    Result.Checked := AIsOn;
    Result.SetBounds(ScaleValue(ALeft), ScaleValue(100), ScaleValue(100), ScaleValue(RowSize));
  end;

begin
  Width := ScaleValue(400);
  Height := ScaleValue(276);
  var Footer := TDialogFooter.Create(ContentPanel, [dbOK, dbCancel]);
  Footer.OnClick := FooterClicked;
  Footer.BtnCancel.Default := False;
  Footer.BtnOK.Default := True;
  AddLabel(SRes(@SFilterRowsWhere), 8);
  AddLabel(FSubject.Heading, 34);
  var IsDate := FSubject.Kind = colDates;
  { in the order of TFilterTest }
  var Names: TArray<string> := ['', SRes(@SFilterTestEqual), SRes(@SFilterTestNotEqual), SRes(if IsDate then @SFilterTestAfter else @SFilterTestAbove),
    SRes(if IsDate then @SFilterTestNotBefore else @SFilterTestAtLeast), SRes(if IsDate then @SFilterTestBefore else @SFilterTestBelow),
    SRes(if IsDate then @SFilterTestNotAfter else @SFilterTestAtMost), SRes(@SFilterTestBegins), SRes(@SFilterTestNotBegins),
    SRes(@SFilterTestEnds), SRes(@SFilterTestNotEnds), SRes(@SFilterTestContains), SRes(@SFilterTestNotContains)];
  for var I := 0 to 1 do
  begin
    var Row := if I = 0 then 64 else 136;
    FTests[I] := TComboBox.Create(Self);
    FTests[I].Parent := ContentPanel;
    FTests[I].Style := cbsDropDownList;
    for var Name in Names do
      FTests[I].Items.Add(Name);
    FTests[I].SetBounds(ScaleValue(16), ScaleValue(Row), ScaleValue(168), ScaleValue(RowSize));
    FTexts[I] := TComboBox.Create(Self);
    FTexts[I].Parent := ContentPanel;
    FTexts[I].Style := cbsDropDown;
    for var Value in FSubject.Values do
      FTexts[I].Items.Add(Value);
    FTexts[I].SetBounds(ScaleValue(192), ScaleValue(Row), ScaleValue(192), ScaleValue(RowSize));
    FTests[I].ItemIndex := if I < Length(FConditions) then Ord(FConditions[I].Test) else 0;
    FTexts[I].Text := if I < Length(FConditions) then FConditions[I].Text else '';
  end;
  FAndButton := AddRadio(SRes(@SFilterAnd), 32, FNeedsAll);
  FOrButton := AddRadio(SRes(@SFilterOr), 140, not FNeedsAll);
  AddLabel(SRes(@SFilterOneSign), 172);
  AddLabel(SRes(@SFilterManySign), 196);
end;

procedure TSheetFilterDialog.FooterClicked(AButton: TDialogButton);
begin
  if AButton <> dbOK then
  begin
    ModalResult := mrCancel;
    Exit;
  end;
  var Conditions: TArray<TFilterCondition> := nil;
  for var I := 0 to 1 do
    Conditions := Conditions + [TFilterCondition.Make(TFilterTest(Max(0, FTests[I].ItemIndex)), FTexts[I].Text)];
  FResult := ConditionsFilter(FSubject.Current.Col, Conditions, FAndButton.Checked, FSubject.DateFormat);
  ModalResult := mrOk;
end;

{ ---- TSheetTopDialog ---- }

constructor TSheetTopDialog.CreateFor(const ACurrent: TFilterColumn);
begin
  FCurrent := ACurrent;
  inherited CreateNew(nil);
end;

class function TSheetTopDialog.Execute(const ACurrent: TFilterColumn; out AColumn: TFilterColumn): Boolean;
begin
  var Dialog := autofree TSheetTopDialog.CreateFor(ACurrent);
  Result := Dialog.ShowModal = mrOk;
  AColumn := TFilterColumn.OfTop(ACurrent.Col, Round(Dialog.FCount.Value), Dialog.FMeasure.ItemIndex = 1, Dialog.FEnd.ItemIndex = 1);
end;

procedure TSheetTopDialog.InitializeNewForm;
begin
  inherited;
  ContentPadding := 0;
  Caption := SRes(@SFilterTopDialog);
end;

procedure TSheetTopDialog.CreateControls;

  function AddCombo(const AFirst, ASecond: string; ALeft: Integer; AIsSecond: Boolean): TComboBox;
  begin
    Result := TComboBox.Create(Self);
    Result.Parent := ContentPanel;
    Result.Style := cbsDropDownList;
    Result.Items.Add(AFirst);
    Result.Items.Add(ASecond);
    Result.ItemIndex := Ord(AIsSecond);
    Result.SetBounds(ScaleValue(ALeft), ScaleValue(38), ScaleValue(130), ScaleValue(RowSize));
  end;

begin
  Width := ScaleValue(400);
  Height := ScaleValue(122);
  var Footer := TDialogFooter.Create(ContentPanel, [dbOK, dbCancel]);
  Footer.OnClick := FooterClicked;
  Footer.BtnCancel.Default := False;
  Footer.BtnOK.Default := True;
  var Prompt := TLabel.Create(Self);
  Prompt.Parent := ContentPanel;
  Prompt.AutoSize := False;
  Prompt.Caption := SRes(@SFilterShow);
  Prompt.SetBounds(ScaleValue(16), ScaleValue(10), ScaleValue(368), ScaleValue(RowSize));
  var IsThere := FCurrent.Kind = fkTop;
  FEnd := AddCombo(SRes(@SFilterLargest), SRes(@SFilterSmallest), 16, IsThere and FCurrent.IsBottom);
  FCount := TSpinEdit.Create(Self);
  FCount.Parent := ContentPanel;
  FCount.SetBounds(ScaleValue(154), ScaleValue(38), ScaleValue(92), ScaleValue(RowSize));
  FMeasure := AddCombo(SRes(@SFilterItems), SRes(@SFilterPercent), 254, IsThere and FCurrent.IsPercent);
  FCount.Min := 1;
  FCount.Max := MostItems;
  MeasureChanged(nil);
  FCount.Value := if IsThere then EnsureRange(Round(FCurrent.Count), 1, MostItems) else 10;
  FMeasure.OnChange := MeasureChanged;
end;

procedure TSheetTopDialog.MeasureChanged(Sender: TObject);
begin
  FCount.Max := if FMeasure.ItemIndex = 1 then 100 else MostItems;
  if FCount.Value > FCount.Max then
    FCount.Value := FCount.Max;
end;

procedure TSheetTopDialog.FooterClicked(AButton: TDialogButton);
begin
  ModalResult := if AButton = dbOK then mrOk else mrCancel;
end;

var
  FilterStrings: array[0..72] of TResStringItem;

initialization
  FilterStrings[0].Res := @SFilterTexts; FilterStrings[0].Name := 'SFilterTexts';
  FilterStrings[1].Res := @SFilterNumbers; FilterStrings[1].Name := 'SFilterNumbers';
  FilterStrings[2].Res := @SFilterDates; FilterStrings[2].Name := 'SFilterDates';
  FilterStrings[3].Res := @SFilterEqual; FilterStrings[3].Name := 'SFilterEqual';
  FilterStrings[4].Res := @SFilterNotEqual; FilterStrings[4].Name := 'SFilterNotEqual';
  FilterStrings[5].Res := @SFilterAbove; FilterStrings[5].Name := 'SFilterAbove';
  FilterStrings[6].Res := @SFilterAtLeast; FilterStrings[6].Name := 'SFilterAtLeast';
  FilterStrings[7].Res := @SFilterBelow; FilterStrings[7].Name := 'SFilterBelow';
  FilterStrings[8].Res := @SFilterAtMost; FilterStrings[8].Name := 'SFilterAtMost';
  FilterStrings[9].Res := @SFilterBegins; FilterStrings[9].Name := 'SFilterBegins';
  FilterStrings[10].Res := @SFilterEnds; FilterStrings[10].Name := 'SFilterEnds';
  FilterStrings[11].Res := @SFilterContains; FilterStrings[11].Name := 'SFilterContains';
  FilterStrings[12].Res := @SFilterNotContains; FilterStrings[12].Name := 'SFilterNotContains';
  FilterStrings[13].Res := @SFilterBetween; FilterStrings[13].Name := 'SFilterBetween';
  FilterStrings[14].Res := @SFilterBefore; FilterStrings[14].Name := 'SFilterBefore';
  FilterStrings[15].Res := @SFilterAfter; FilterStrings[15].Name := 'SFilterAfter';
  FilterStrings[16].Res := @SFilterTop; FilterStrings[16].Name := 'SFilterTop';
  FilterStrings[17].Res := @SFilterAboveAverage; FilterStrings[17].Name := 'SFilterAboveAverage';
  FilterStrings[18].Res := @SFilterBelowAverage; FilterStrings[18].Name := 'SFilterBelowAverage';
  FilterStrings[19].Res := @SFilterCustom; FilterStrings[19].Name := 'SFilterCustom';
  FilterStrings[20].Res := @SFilterTomorrow; FilterStrings[20].Name := 'SFilterTomorrow';
  FilterStrings[21].Res := @SFilterToday; FilterStrings[21].Name := 'SFilterToday';
  FilterStrings[22].Res := @SFilterYesterday; FilterStrings[22].Name := 'SFilterYesterday';
  FilterStrings[23].Res := @SFilterNextWeek; FilterStrings[23].Name := 'SFilterNextWeek';
  FilterStrings[24].Res := @SFilterThisWeek; FilterStrings[24].Name := 'SFilterThisWeek';
  FilterStrings[25].Res := @SFilterLastWeek; FilterStrings[25].Name := 'SFilterLastWeek';
  FilterStrings[26].Res := @SFilterNextMonth; FilterStrings[26].Name := 'SFilterNextMonth';
  FilterStrings[27].Res := @SFilterThisMonth; FilterStrings[27].Name := 'SFilterThisMonth';
  FilterStrings[28].Res := @SFilterLastMonth; FilterStrings[28].Name := 'SFilterLastMonth';
  FilterStrings[29].Res := @SFilterNextQuarter; FilterStrings[29].Name := 'SFilterNextQuarter';
  FilterStrings[30].Res := @SFilterThisQuarter; FilterStrings[30].Name := 'SFilterThisQuarter';
  FilterStrings[31].Res := @SFilterLastQuarter; FilterStrings[31].Name := 'SFilterLastQuarter';
  FilterStrings[32].Res := @SFilterNextYear; FilterStrings[32].Name := 'SFilterNextYear';
  FilterStrings[33].Res := @SFilterThisYear; FilterStrings[33].Name := 'SFilterThisYear';
  FilterStrings[34].Res := @SFilterLastYear; FilterStrings[34].Name := 'SFilterLastYear';
  FilterStrings[35].Res := @SFilterYearToDate; FilterStrings[35].Name := 'SFilterYearToDate';
  FilterStrings[36].Res := @SFilterAllDates; FilterStrings[36].Name := 'SFilterAllDates';
  FilterStrings[37].Res := @SFilterQuarter; FilterStrings[37].Name := 'SFilterQuarter';
  FilterStrings[38].Res := @SFilterMonths; FilterStrings[38].Name := 'SFilterMonths';
  FilterStrings[39].Res := @SFilterYearName; FilterStrings[39].Name := 'SFilterYearName';
  FilterStrings[40].Res := @SFilterDayName; FilterStrings[40].Name := 'SFilterDayName';
  FilterStrings[41].Res := @SFilterHourName; FilterStrings[41].Name := 'SFilterHourName';
  FilterStrings[42].Res := @SFilterMinuteName; FilterStrings[42].Name := 'SFilterMinuteName';
  FilterStrings[43].Res := @SFilterSecondName; FilterStrings[43].Name := 'SFilterSecondName';
  FilterStrings[44].Res := @SFilterNoHeading; FilterStrings[44].Name := 'SFilterNoHeading';
  FilterStrings[45].Res := @SFilterDialog; FilterStrings[45].Name := 'SFilterDialog';
  FilterStrings[46].Res := @SFilterRowsWhere; FilterStrings[46].Name := 'SFilterRowsWhere';
  FilterStrings[47].Res := @SFilterAnd; FilterStrings[47].Name := 'SFilterAnd';
  FilterStrings[48].Res := @SFilterOr; FilterStrings[48].Name := 'SFilterOr';
  FilterStrings[49].Res := @SFilterOneSign; FilterStrings[49].Name := 'SFilterOneSign';
  FilterStrings[50].Res := @SFilterManySign; FilterStrings[50].Name := 'SFilterManySign';
  FilterStrings[51].Res := @SFilterTestEqual; FilterStrings[51].Name := 'SFilterTestEqual';
  FilterStrings[52].Res := @SFilterTestNotEqual; FilterStrings[52].Name := 'SFilterTestNotEqual';
  FilterStrings[53].Res := @SFilterTestAbove; FilterStrings[53].Name := 'SFilterTestAbove';
  FilterStrings[54].Res := @SFilterTestAtLeast; FilterStrings[54].Name := 'SFilterTestAtLeast';
  FilterStrings[55].Res := @SFilterTestBelow; FilterStrings[55].Name := 'SFilterTestBelow';
  FilterStrings[56].Res := @SFilterTestAtMost; FilterStrings[56].Name := 'SFilterTestAtMost';
  FilterStrings[57].Res := @SFilterTestAfter; FilterStrings[57].Name := 'SFilterTestAfter';
  FilterStrings[58].Res := @SFilterTestNotBefore; FilterStrings[58].Name := 'SFilterTestNotBefore';
  FilterStrings[59].Res := @SFilterTestBefore; FilterStrings[59].Name := 'SFilterTestBefore';
  FilterStrings[60].Res := @SFilterTestNotAfter; FilterStrings[60].Name := 'SFilterTestNotAfter';
  FilterStrings[61].Res := @SFilterTestBegins; FilterStrings[61].Name := 'SFilterTestBegins';
  FilterStrings[62].Res := @SFilterTestNotBegins; FilterStrings[62].Name := 'SFilterTestNotBegins';
  FilterStrings[63].Res := @SFilterTestEnds; FilterStrings[63].Name := 'SFilterTestEnds';
  FilterStrings[64].Res := @SFilterTestNotEnds; FilterStrings[64].Name := 'SFilterTestNotEnds';
  FilterStrings[65].Res := @SFilterTestContains; FilterStrings[65].Name := 'SFilterTestContains';
  FilterStrings[66].Res := @SFilterTestNotContains; FilterStrings[66].Name := 'SFilterTestNotContains';
  FilterStrings[67].Res := @SFilterTopDialog; FilterStrings[67].Name := 'SFilterTopDialog';
  FilterStrings[68].Res := @SFilterShow; FilterStrings[68].Name := 'SFilterShow';
  FilterStrings[69].Res := @SFilterLargest; FilterStrings[69].Name := 'SFilterLargest';
  FilterStrings[70].Res := @SFilterSmallest; FilterStrings[70].Name := 'SFilterSmallest';
  FilterStrings[71].Res := @SFilterItems; FilterStrings[71].Name := 'SFilterItems';
  FilterStrings[72].Res := @SFilterPercent; FilterStrings[72].Name := 'SFilterPercent';
  RegisterLangStrings('Vcl.SheetFilters', FilterStrings);

finalization
  UnregisterLangStrings(FilterStrings);

end.
