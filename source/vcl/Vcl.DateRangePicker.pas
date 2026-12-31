/// <summary>
///   Period (start~end) selection control — shows like "YYYY-MM-DD ~ YYYY-MM-DD" in one box, and pressing the button
///   opens a calendar to pick a range.
/// </summary>
/// <remarks>
///   Warning: <c>TDateTimePicker</c> is a year/month/day segment editor, so it has only one value — adding a period
///   would need two sets of segments, so it was not extended and this is a separate control.
///   Range selection itself is what <c>TMonthCalendar.SelectMode = csmRange</c> already did, so this control is the
///   container that holds it.
///   <para>It replaces the places on query screens where "from ~ to" was split into two controls.</para>
/// </remarks>
unit Vcl.DateRangePicker;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Vcl.WinControls,
  System.Async,
  Vcl.CalendarOptions,
  Vcl.ButtonEdit;
{$ENDREGION}

type
  /// <summary>Event fired when the period changed.</summary>
  /// <param name="ASender">Control that fired the event.</param>
  TDateRangeEvent = procedure(ASender: TObject) of object;

  /// <summary>Period (start~end) selection control.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDateRangePicker = class(TButtonEdit)
  private
    FAlive: IAliveToken;   { Marker to find out whether it was destroyed while the popup loop ran }
    FEndDate: TDate;
    FSeparator: string;
    FStartDate: TDate;
    FWeekOptions: TCalendarWeekOptions;

    FOnRangeChange: TDateRangeEvent;
    FCalendarPopup: TObject;   { TPopupControl — only while the calendar is up }
    FCalendarMoved: Boolean;   { Only moved by keys — discarded if closed as is }
    FCalendarChosen: Boolean;  { Picked by mouse or Enter }
    FCalendarToday: Boolean;   { The pick coming now is from the T key }
    procedure CalendarKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure CalendarSelect(ASender: TObject);
    procedure DoButtonClick(ASender: TObject);
    procedure SetEndDate(AValue: TDate);
    procedure SetSeparator(const AValue: string);
    procedure SetStartDate(AValue: TDate);
    procedure SetWeekOptions(AValue: TCalendarWeekOptions);
    /// <summary>Moves the current period into the box text.</summary>
    procedure UpdateText;
    function  RangeText: string;
    function  IsSeparatorStored: Boolean;
  protected
    /// <summary>Fires <see cref="OnRangeChange"/> after the period changed.</summary>
    procedure DoRangeChange; virtual;
    /// <summary>Always False — the text is <c>StartDate</c> and <c>EndDate</c> written in the regional format.</summary>
    /// <returns>False.</returns>
    function  IsTextStored: Boolean; override;
  public
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.KeyHints"/>.</summary>
    procedure KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc); override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Sets start and end at once — the event also fires only once.
    /// </summary>
    /// <param name="AStart">Start date.</param>
    /// <param name="AEnd">End date. If before the start, the two are swapped.</param>
    /// <remarks>Warning: assigning <c>StartDate</c> and <c>EndDate</c> separately creates a reversed period for a
    ///   moment and fires the event twice. Use this when changing both.</remarks>
    procedure SetRange(AStart, AEnd: TDate);
    /// <summary>True if at least one day of the period is set (False if both are 0).</summary>
    function  HasRange: Boolean;
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.InputUnread"/>.</summary>
    function InputUnread(out AReason: string): Boolean; override;
  published
    /// <summary>Last day of the period. Assigning a value before the start clamps it to the start.</summary>
    property EndDate: TDate read FEndDate write SetEndDate;
    /// <summary>First day of the period. Assigning a value after the end clamps it to the end.</summary>
    property StartDate: TDate read FStartDate write SetStartDate;
    /// <summary>Text put between start and end. Default <c>' ~ '</c>.</summary>
    property Separator: string read FSeparator write SetSeparator stored IsSeparatorStored;
    /// <summary>Week start day and weekend/holiday marking of the dropped calendar (same as <c>TMonthCalendar.WeekOptions</c>).</summary>
    property WeekOptions: TCalendarWeekOptions read FWeekOptions write SetWeekOptions;
    /// <summary>Read-only. Default True — the value is picked only with the calendar.</summary>
    property ReadOnly default True;
    /// <summary>Fired when the period changed (also when changed from code).</summary>
    property OnRangeChange: TDateRangeEvent read FOnRangeChange write FOnRangeChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.Forms,
  System.DateUtils,
  System.Types,
  Winapi.Windows,
  Vcl.MonthCalendar,
  Vcl.PopupControl;
{$ENDREGION}

const
  { 달력 팝업 크기(96DPI 논리값) — TDateTimePicker 가 쓰는 값과 같게 맞춘다. }
  DRP_CAL_W_96 = 240;
  DRP_CAL_H_96 = 250;

const
  { 두 날짜 사이 구분자의 기본값 — 이 값이면 .dfm 에 쓰지 않는다. }
  CDateRangeSeparator = ' ~ ';

procedure TDateRangePicker.KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc);
begin
  if not ReadOnly then
  begin
    AAdd(VK_F4, SLangDef('fieldkey.calendar', '달력'));
  end;
end;

constructor TDateRangePicker.Create(AOwner: TComponent);
begin
  inherited;

  FAlive := TAsync.NewAliveToken;
  FWeekOptions := TCalendarWeekOptions.Create(Self);
  FSeparator := CDateRangeSeparator;
  FStartDate := 0;
  FEndDate := 0;

  { 값은 달력으로만 고른다 — 자유 입력을 받으면 "YYYY-MM-DD ~ MM-DD" 같은 반쪽 문자열을
    되파싱해야 하고, 지역 서식까지 얽힌다. }
  ReadOnly := True;

  var LBtn := Buttons.Add('field-date', bpRight);
  LBtn.OnClick := DoButtonClick;

  UpdateText;
end;

destructor TDateRangePicker.Destroy;
begin
  if Assigned(FAlive) then
  begin
    FAlive.Alive := False;
  end;

  FreeAndNil(FWeekOptions);
  inherited;
end;

procedure TDateRangePicker.SetWeekOptions(AValue: TCalendarWeekOptions);
begin
  { 주의: 대입이 아니라 Assign — 참조를 바꾸면 남의 묶음을 해제하게 된다. }
  FWeekOptions.Assign(AValue);
end;

{ 마우스로 골랐다 }
procedure TDateRangePicker.CalendarSelect(ASender: TObject);
begin
  if FCalendarToday then
  begin
    FCalendarToday := False;

    Exit;
  end;

  FCalendarChosen := True;
  (ASender as TMonthCalendar).ExtendsByKeys := False;
end;

{ 화살표로 첫날에 가서 Enter, 끝날에 가서 Enter. Shift+화살표로 이미 늘려 놓았으면 Enter 한 번이다. }
procedure TDateRangePicker.CalendarKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  var LCal := ASender as TMonthCalendar;
  if (AKey <> VK_RETURN) or (LCal.View <> cvMonth) then
  begin
    FCalendarMoved := True;
    FCalendarChosen := False;
    FCalendarToday := (AKey = Ord('T')) and (LCal.View = cvMonth);

    Exit;
  end;

  AKey := 0;
  if Vcl.Base.Controls.KeyIsRepeated then
  begin
    Exit;
  end;

  if not LCal.ExtendsByKeys and (Length(LCal.SelectedDates) <= 1) then
  begin
    LCal.StartRange;
    FCalendarMoved := True;

    Exit;
  end;

  FCalendarChosen := True;
  TPopupControl(FCalendarPopup).ClosePopup;
end;

procedure TDateRangePicker.DoButtonClick(ASender: TObject);
begin
  if Assigned(FCalendarPopup) then
  begin
    Exit;
  end;

  { 주의: <c>ShowAt</c> 은 제 메시지 루프를 돈다. 그 사이 호스트 폼이 닫히면 이 컨트롤이 파괴된다 —
    루프가 끝난 뒤에는 표식부터 보고, 죽었으면 자신의 어떤 것도 만지지 않는다.
    달력과 팝업은 소유자가 없는 지역 객체라 그대로 해제한다. }
  var LAlive := FAlive;
  var LCal := TMonthCalendar.Create(nil);
  try
    LCal.Width := MulDiv(DRP_CAL_W_96, CurrentPPI, 96);
    LCal.Height := MulDiv(DRP_CAL_H_96, CurrentPPI, 96);

    { 주의: 범위 선택은 달력이 이미 하던 일이다 — 이 컨트롤이 하는 것은 담아 두고 보여 주는 것뿐. }
    LCal.SelectMode := csmRange;
    LCal.WeekOptions := FWeekOptions;

    if HasRange then
    begin
      LCal.Date := FStartDate;
      { 있던 기간을 그대로 보인다 — 첫날만 고른 채로 열리면 그냥 닫아도 하루로 줄었다 }
      if (FStartDate > 0) and (FEndDate > 0) then
      begin
        LCal.SelectRange(FStartDate, FEndDate);
      end;
    end;

    FCalendarToday := False;
    FCalendarMoved := False;
    FCalendarChosen := False;
    LCal.OnKeyDown := CalendarKeyDown;
    LCal.OnDateSelect := CalendarSelect;

    { 고르는 동안에는 닫지 않는다 — 시작을 누르고 Shift+끝을 눌러야 범위가 완성되므로,
      첫 클릭에 닫히면 기간을 고를 방법이 없다. 팝업은 바깥 클릭·ESC 로 닫는다. }
    var LPopup := TPopupControl.CreatePopup(LCal);
    FCalendarPopup := LPopup;
    try
      var LPt := ClientToScreen(Point(0, Height));
      LPopup.AnchorHeight := Height;
      LPopup.Opener := Self;   { 이 컨트롤의 창 안에 띄운다 }
      { 옮겨 두고 Tab 으로 떠나면 Enter 처럼 넣는다 }
      LPopup.OnTake :=
        procedure
        begin
          FCalendarChosen := True;
        end;
      LPopup.ShowAt(LPt.X, LPt.Y);   // 바깥 클릭/ESC 까지 블록

      { 팝업이 닫힌 뒤에 고른 것을 회수한다. KeyEntry 를 켠 폼에서 Esc 는 되돌리는 키다 — 키로 옮기다 Esc 로 닫은
        것은 고른 것이 아니다. 끈 폼에서는 전처럼 Esc 로 닫아도 들어간다. }
      var LDates := LCal.SelectedDates;
      if LAlive.Alive and not (LPopup.ClosedByEsc and FCalendarMoved and not FCalendarChosen and UsesKeyEntry(Self)) and
        (Length(LDates) > 0) then
      begin
        var LLo := LDates[0];
        var LHi := LDates[0];
        for var LDate in LDates do
        begin
          if LDate < LLo then
          begin
            LLo := LDate;
          end;

          if LDate > LHi then
          begin
            LHi := LDate;
          end;
        end;

        SetRange(LLo, LHi);
      end;
    finally
      { 팝업 해제 전에 콘텐츠를 분리한다 — 붙인 채로 해제하면 D2D 핸들을 가진 자식의
        해제 순서가 꼬여 AV 가 난다(Vcl.ColorButton·Vcl.DateTimePicker 와 같은 관용구). }
      LCal.Parent := nil;
      if LAlive.Alive then
      begin
        FCalendarPopup := nil;
      end;

      LPopup.Free;
    end;
  finally
    LCal.Free;
  end;
end;

procedure TDateRangePicker.DoRangeChange;
begin
  if Assigned(FOnRangeChange) then
  begin
    FOnRangeChange(Self);
  end;
end;

function TDateRangePicker.HasRange: Boolean;
begin
  Result := (FStartDate > 0) or (FEndDate > 0);
end;

procedure TDateRangePicker.SetEndDate(AValue: TDate);
begin
  if (AValue > 0) and (FStartDate > 0) and (AValue < FStartDate) then
  begin
    AValue := FStartDate;
  end;

  if FEndDate = AValue then
  begin
    Exit;
  end;

  FEndDate := AValue;
  UpdateText;
  DoRangeChange;
end;

procedure TDateRangePicker.SetRange(AStart, AEnd: TDate);
begin
  { 뒤집혀 들어오면 맞바꾼다 — 호출측이 순서를 헷갈렸다고 빈 기간을 돌려주지 않는다. }
  if (AStart > 0) and (AEnd > 0) and (AEnd < AStart) then
  begin
    var LTmp := AStart;
    AStart := AEnd;
    AEnd := LTmp;
  end;

  if (FStartDate = AStart) and (FEndDate = AEnd) then
  begin
    Exit;
  end;

  FStartDate := AStart;
  FEndDate := AEnd;

  UpdateText;
  DoRangeChange;
end;

procedure TDateRangePicker.SetSeparator(const AValue: string);
begin
  if FSeparator = AValue then
  begin
    Exit;
  end;

  FSeparator := AValue;
  UpdateText;
end;

procedure TDateRangePicker.SetStartDate(AValue: TDate);
begin
  if (AValue > 0) and (FEndDate > 0) and (AValue > FEndDate) then
  begin
    AValue := FEndDate;
  end;

  if FStartDate = AValue then
  begin
    Exit;
  end;

  FStartDate := AValue;
  UpdateText;
  DoRangeChange;
end;

function TDateRangePicker.IsSeparatorStored: Boolean;
begin
  Result := (csAncestor in ComponentState) or (FSeparator <> CDateRangeSeparator);
end;

function TDateRangePicker.IsTextStored: Boolean;
begin
  Result := False;
end;

procedure TDateRangePicker.UpdateText;
begin
  Text := RangeText;
end;

function TDateRangePicker.InputUnread(out AReason: string): Boolean;
begin
  { 친 글은 기간이 되지 않는다 }
  Result := not IsReadOnly and (Text.Trim <> RangeText.Trim);
  AReason := if Result then SLangDef('input.pattern', '형식이 맞지 않습니다.') else '';
end;

function TDateRangePicker.RangeText: string;
begin
  if not HasRange then
  begin
    Exit('');
  end;

  { 한쪽만 잡힌 상태도 그대로 보인다 — 비워 두면 사용자가 무엇을 골랐는지 알 수 없다. }
  var LStart := '';
  if FStartDate > 0 then
  begin
    LStart := DateToStr(FStartDate);
  end;

  var LEnd := '';
  if FEndDate > 0 then
  begin
    LEnd := DateToStr(FEndDate);
  end;

  Result := LStart + FSeparator + LEnd;
end;

end.
