unit Vcl.GridEditors;

// A collection of in-place editors for TGrid cells.
// Split out to keep Vcl.Grid.pas from bloating. Editors couple to the grid only through IGridInplaceEditor,
// so a pure extraction is possible (the grid creates the concrete types only in implementation).
// Circular reference: this unit's interface uses Vcl.Grid (TGridColumn/IGridInplaceEditor), and
// Vcl.Grid uses this unit in implementation (a legal Delphi cycle).

interface

{$REGION 'uses'}
uses
  System.Types,
  System.Classes,
  System.Decimals,
  Vcl.UIAProvider,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.ComboBox,
  Vcl.DateTimePicker,
  Vcl.Mask,
  Vcl.Memo,
  Vcl.Samples.Spin,
  Vcl.Grid;
{$ENDREGION}

type
  /// <summary>In-place editor that edits a cell's single line of text with an input mask.</summary>
  TGridTextEdit = class(TMaskEdit, IGridInplaceEditor)
  public
    /// <summary>Shows the initial text in the cell, selects all of it and focuses. A date column with no mask set picks the mask by text length.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>Showing and focusing are done at activation, so this returns with no further work.</summary>
    procedure PostActivate;
    /// <summary>Returns the current text and always sets <c>AAccepted</c> to <c>True</c>.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>Hides the text input over the cell.</summary>
    procedure Deactivate;
    /// <summary>Always returns <c>False</c> because it has no popup of its own.</summary>
    function  IsModalActive: Boolean;
  end;

  /// <summary>The numbers a numeric cell accepts: range and decimal places. Used for both typed and pasted values.</summary>
  TSpinCellRule = record
    HasHighest: Boolean;
    HasLowest: Boolean;
    Highest: TDecimal;
    Lowest: TDecimal;
    Places: Integer;
    procedure Take(const AContext: TInplaceEditContext);
    function  NumberText(const AValue: TDecimal): string;
    /// <summary>The reason if out of range, otherwise an empty string.</summary>
    function  RangeError(const AValue: TDecimal): string;
    /// <summary>The reason the text cannot go into this cell. An empty string can always go in.</summary>
    function  TextError(const AText: string): string;
  end;

  /// <summary>In-place editor that adjusts a number in a cell with up/down buttons.</summary>
  /// <remarks>
  ///   A number beyond the range the app set (column or field) is not clipped; like <c>TNumberEdit</c>, the typed text
  ///   is left in place and the reason is shown. Stepping stops at the range ends. With no range set, any integer stays
  ///   intact to its last digit.
  /// </remarks>
  TGridSpinInplaceEdit = class(TSpinEdit, IGridInplaceEditor, IGridCellRule)
  private
    { the text of the opened cell, and the text shown in the input when it opened }
    FCellText: string;
    FShownText: string;
    { the numbers the opened cell accepts }
    FRule: TSpinCellRule;
    { text written in the form this box shows }
    function  NumberText(const AValue: TDecimal): string;
    procedure ShowNumber(const AValue: TDecimal);
  protected
    procedure FinishInput; override;
    { TypedError checks the range: the value is not clamped while typing }
    function  LowerLimit: Double; override;
    function  UpperLimit: Double; override;
    procedure StepBy(ADelta: Double); override;
    function  TypedError: string; override;
  public
    function  UIARange: TUIARange; override;
    /// <summary>Applies the column's range and step, shows the number input and focuses it. If the initial value cannot be read as a number, uses the set minimum,
    ///   or 0 if there is none.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>Number setup and focusing are done at activation, so this returns with no further work.</summary>
    procedure PostActivate;
    /// <summary>Returns the current numeric value as a string. If cleared, the cell's text is returned as is. <c>AAccepted</c> is <c>False</c> if the typed text does not fit the column or is a number out of range.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>Judges with the same range and decimal places as typed text. Numbers are read by the rule the grid uses to read cells ("1,234" is 1234 too).</summary>
    function  CellError(const AContext: TInplaceEditContext; const AText: string): string;
    /// <summary>Hides the number input over the cell.</summary>
    procedure Deactivate;
    /// <summary>Always returns <c>False</c> because it has no popup of its own.</summary>
    function  IsModalActive: Boolean;
  end;

  /// <summary>In-place editor that picks from a list in a cell or, depending on settings, accepts directly typed text.</summary>
  TGridComboInplaceEdit = class(TComboBox, IGridInplaceEditor)
  private
    FSelectionOnly: Boolean;
    { whether this edit's column is "commit on pick" (TGridColumn.CommitOnPick) }
    FCommitOnPick: Boolean;
    { whether a deferred commit is already queued, so that one Enter does not queue two }
    FCommitQueued: Boolean;
    { whether the deferred commit belongs to Enter; if so, move as Enter does during editing }
    FCommitByEnter: Boolean;
    { handling Enter of the open list: the "picked" inside it is left to the Enter side }
    FEnterPicking: Boolean;
    procedure SetSelectionOnly(AValue: Boolean);
    procedure QueueCommit(AByEnter: Boolean);
    procedure CommitPicked;
  protected
    procedure DoListPicked; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    /// <summary>Fills the list, preferring lookup names, and uses the pick list if there are no lookup items. Shows the initial text and focuses.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>Opens the drop-down list after the combo receives focus.</summary>
    procedure PostActivate;
    /// <summary>Returns the current text. In select-only mode, rejects the commit if a non-empty value is not in the list.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>Closes the drop-down list and hides the combo.</summary>
    procedure Deactivate;
    /// <summary>Returns <c>True</c> if the drop-down list is open.</summary>
    function  IsModalActive: Boolean;
    function LeaveByKey: Boolean; override;

    /// <summary>Whether to accept only values in the list.</summary>
    /// <remarks>
    ///   Warning: when on, the combo is changed to <c>cbsDropDownList</c>, which blocks typing itself.
    ///   If free input were accepted and reverted at commit, the text would vanish only after being typed and
    ///   confirmed, and there would be no telling why it did not go in. The rejection in <c>GetValue</c> remains
    ///   as the last net that also stops pasting and programmatic assignment.
    /// </remarks>
    property SelectionOnly: Boolean read FSelectionOnly write SetSelectionOnly;
  end;

  /// <summary>In-place editor that lets a cell's date be picked from a calendar.</summary>
  TGridDateInplaceEdit = class(TDateTimePicker, IGridInplaceEditor)
  private
    /// <summary>
    ///   The display format at the start of editing.
    /// </summary>
    /// <remarks>
    ///   Warning: it is kept as a copy of the value. <c>GetValue</c> is called when editing ends, and the
    ///   reference-type members of the context are not guaranteed to stay valid until then. Of the five, this
    ///   editor is the only one that uses a context value after <c>Activate</c>.
    /// </remarks>
    FDisplayFormat: string;
    { Whether the value at open was in ISO form, and its time part. See Activate. }
    FIsoStored: Boolean;
    FTimeSuffix: string;
    { The value was read with the locale format: return it in the same format. If it had a time, that time too. }
    FLocaleStored: Boolean;
    FLocaleTime: TDateTime;
  public
    /// <summary>Keeps the display format, reads the initial date, shows the input and focuses it. Uses today's date if the date cannot be read.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>Does not open the calendar automatically right after activation.</summary>
    procedure PostActivate;
    /// <summary>Returns the date in the kept display format. Uses the default date format if it is empty, and always sets <c>AAccepted</c> to <c>True</c>.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>Hides the date input over the cell.</summary>
    procedure Deactivate;
    /// <summary>Returns <c>True</c> if the calendar popup is open.</summary>
    function  IsModalActive: Boolean;
  end;

  /// <summary>In-place editor that unfolds below a cell to edit multi-line text.</summary>
  TGridMemoInplaceEdit = class(TMemo, IGridInplaceEditor)
  public
    /// <summary>Puts in the initial text, unfolds a memo 2 to 5 rows high to fit the height left below the cell, and focuses it.</summary>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>Showing and focusing the memo are done at activation, so this returns with no further work.</summary>
    procedure PostActivate;
    /// <summary>Returns the current text including line breaks and always sets <c>AAccepted</c> to <c>True</c>.</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>Hides the memo unfolded below the cell.</summary>
    procedure Deactivate;
    /// <summary>Always returns <c>False</c> because it has no popup of its own.</summary>
    function  IsModalActive: Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Async,
  System.Lang,
  Winapi.Windows,
  Vcl.Edit;
{$ENDREGION}

{ ISO 꼴 날짜(YYYY-MM-DD, 뒤에 시각이 붙을 수 있다)를 읽는다. 시각 부분은 구분 문자까지 그대로 ASuffix 로 돌려준다. }
function TryReadIsoDate(const AText: string; out ADate: TDateTime; out ASuffix: string): Boolean;
begin
  Result := False;
  ADate := 0;
  ASuffix := '';

  if (Length(AText) < 10) or (AText[5] <> '-') or (AText[8] <> '-') then
  begin
    Exit;
  end;

  var LYear, LMonth, LDay: Integer;
  if not (TryStrToInt(Copy(AText, 1, 4), LYear) and TryStrToInt(Copy(AText, 6, 2), LMonth) and
          TryStrToInt(Copy(AText, 9, 2), LDay)) then
  begin
    Exit;
  end;

  // 날짜 뒤에는 아무것도 없거나 시각 구분(공백·T)이 온다.
  if (Length(AText) > 10) and not CharInSet(AText[11], [' ', 'T']) then
  begin
    Exit;
  end;

  if not TryEncodeDate(LYear, LMonth, LDay, ADate) then
  begin
    Exit;
  end;

  ASuffix := Copy(AText, 11, MaxInt);
  Result := True;
end;

// SQLite 날짜 문자열 길이로 편집 마스크를 추정하는 순수 유틸(그리드 상태 비의존).
function DetectDateMask(const AValue: string): string;
begin
  { SQLite 날짜 패턴 감지:
    YYYY-MM-DD           (10자) → 날짜 마스크
    YYYY-MM-DD HH:MM:SS  (19자) → 날짜+시간 마스크
    YYYY-MM-DD HH:MM     (16자) → 날짜+시분 마스크
    빈값/기타             → 마스크 없음 }
  case Length(AValue) of
    10: Result := '0000-00-00;1;_';
    16: Result := '0000-00-00 00:00;1;_';
    19: Result := '0000-00-00 00:00:00;1;_';
  else
    Result := '';
  end;
end;

{$REGION 'TGridTextEdit'}
procedure TGridTextEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  Font.Assign(TCustomControl(Parent).Font);
  BaseFontSize := Font.Size;   // 부모(그리드)가 대입한 폰트를 기준값으로 재씨앗(밀도 오인 방지)
  Alignment := AContext.Alignment;

  if AContext.EditMask <> '' then
  begin
    EditMask := AContext.EditMask;
  end
  else
  if AContext.ColumnType = ctDate then
  begin
    EditMask := DetectDateMask(AText);
  end
  else
  begin
    EditMask := '';
  end;

  SetBounds(ACellRect.Left, ACellRect.Top, ACellRect.Width + 1, ACellRect.Height + 1);
  Text := AText;
  SelectAll;
  Visible := True;
  SetFocus;
end;

procedure TGridTextEdit.PostActivate;
begin
end;

function TGridTextEdit.GetValue(out AAccepted: Boolean): string;
begin
  AAccepted := True;
  Result := Text;
end;

procedure TGridTextEdit.Deactivate;
begin
  Visible := False;
end;

function TGridTextEdit.IsModalActive: Boolean;
begin
  Result := False;
end;
{$ENDREGION}

{$REGION 'TSpinCellRule'}
procedure TSpinCellRule.Take(const AContext: TInplaceEditContext);
begin
  HasLowest := AContext.HasMinValue;
  HasHighest := AContext.HasMaxValue;
  Lowest := if HasLowest then TDecimal.FromDouble(AContext.MinValue) else 0;
  Highest := if HasHighest then TDecimal.FromDouble(AContext.MaxValue) else 0;
  Places := if Lowest.IsInteger and Highest.IsInteger and (Frac(AContext.Increment) = 0) then 0 else 2;
end;

function TSpinCellRule.NumberText(const AValue: TDecimal): string;
begin
  Result := AValue.Round(Places).ToText(Places, FormatSettings.DecimalSeparator);
end;

function TSpinCellRule.RangeError(const AValue: TDecimal): string;
begin
  Result := if (HasLowest and (AValue < Lowest)) or (HasHighest and (AValue > Highest)) then
    OutsideRange((if HasLowest then NumberText(Lowest) else ''), (if HasHighest then NumberText(Highest) else ''))
    else '';
end;

function TSpinCellRule.TextError(const AText: string): string;
begin
  var LNumber: TDecimal;
  Result := if Trim(AText) = '' then ''
    else if not TryReadNumber(AText, LNumber) then SLangDef('input.pattern', '형식이 맞지 않습니다.')
    else if LNumber.Decimals > Places then TooManyDecimals(Places)
    else RangeError(LNumber);
end;
{$ENDREGION}

{$REGION 'TGridSpinInplaceEdit'}
const
  { Double 이 정확히 담는 유효 숫자 }
  CDoubleDigits = 15;

procedure TGridSpinInplaceEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  Font.Assign(TCustomControl(Parent).Font);
  BaseFontSize := Font.Size;   // 부모(그리드)가 대입한 폰트를 기준값으로 재씨앗(밀도 오인 방지)

  FRule.Take(AContext);

  { DecimalPlaces 를 먼저 — SetDecimalPlaces 가 Increment/PageIncrement 를 리셋하므로 }
  DecimalPlaces := FRule.Places;
  Alignment := AContext.Alignment;
  Increment := AContext.Increment;

  { 주의: 셀 값은 그리드가 숫자로 판정하는 규칙(천 단위 쉼표·점 소수)으로도 읽는다 — 로캘로만 읽으면 「1,234.5」 를
    못 읽어 최소값으로 열렸다. 범위 밖 값도 그대로 연다. }
  var LInit: TDecimal;
  if not TryReadNumber(AText, LInit) then
  begin
    LInit := FRule.Lowest;
  end;

  ShowNumber(LInit);
  ClearRuleError;
  FCellText := AText;
  FShownText := Text;

  SetBounds(ACellRect.Left, ACellRect.Top, ACellRect.Width + 1, ACellRect.Height + 1);
  Visible := True;
  SetFocus;
end;

procedure TGridSpinInplaceEdit.PostActivate;
begin
end;

function TGridSpinInplaceEdit.NumberText(const AValue: TDecimal): string;
begin
  Result := FRule.NumberText(AValue);
end;

procedure TGridSpinInplaceEdit.ShowNumber(const AValue: TDecimal);
begin
  var LValue: Double;
  if AValue.TryToDouble(LValue) then
  begin
    SyncValue(LValue);
  end;

  { 글은 값이 아니라 수에서 적는다 — Double 은 열여섯 자리부터 끝자리가 달라진다 }
  Text := NumberText(AValue);
end;

function TGridSpinInplaceEdit.LowerLimit: Double;
begin
  Result := -MaxDouble;
end;

function TGridSpinInplaceEdit.UpperLimit: Double;
begin
  Result := MaxDouble;
end;

function TGridSpinInplaceEdit.UIARange: TUIARange;
begin
  Result := inherited UIARange;
  if FRule.HasLowest then
  begin
    Result.Min := FRule.Lowest.ToDouble;
  end;

  if FRule.HasHighest then
  begin
    Result.Max := FRule.Highest.ToDouble;
  end;
end;

function TGridSpinInplaceEdit.TypedError: string;
begin
  { 손대지 않은 셀은 범위 밖의 값이어도 그대로 둔다 }
  var LNumber: TDecimal;
  if (Text = FShownText) or not ReadTypedDecimal(LNumber, Result) then
  begin
    Exit(if Text = FShownText then '' else Result);
  end;

  Result := FRule.RangeError(LNumber);
end;

function TGridSpinInplaceEdit.CellError(const AContext: TInplaceEditContext; const AText: string): string;
begin
  { 열려 있는 셀의 규칙(FRule)이 아니라 물은 셀의 것이다 }
  var LRule: TSpinCellRule;
  LRule.Take(AContext);
  Result := LRule.TextError(AText);
end;

procedure TGridSpinInplaceEdit.StepBy(ADelta: Double);
begin
  var LNumber: TDecimal;
  var LError: string;
  if not ReadTypedDecimal(LNumber, LError) then
  begin
    if LError <> '' then
    begin
      SetRuleError(LError);
      TellReason(LError);

      Exit;
    end;

    { 비운 칸은 지금 값에서 센다 }
    LNumber := TDecimal.FromDouble(Value);
  end;

  LNumber := LNumber + TDecimal.FromDouble(ADelta);
  if FRule.HasLowest and (LNumber < FRule.Lowest) then
  begin
    LNumber := FRule.Lowest;
  end;

  if FRule.HasHighest and (LNumber > FRule.Highest) then
  begin
    LNumber := FRule.Highest;
  end;

  if NumberText(LNumber) = Text then
  begin
    Exit;
  end;

  BeginUserChange;
  try
    ShowNumber(LNumber);
  finally
    EndUserChange;
  end;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TGridSpinInplaceEdit.FinishInput;
begin
  { 비운 셀은 값이 아니다. 지운 숫자가 남아 저장되지 않게 셀의 글을 다시 보인다 }
  if IsBlankText then
  begin
    ForgetTyped;
    Text := FShownText;

    Exit;
  end;

  { 조상은 글을 Double 에서 다시 적는다 }
  var LNumber: TDecimal;
  var LError: string;
  if ReadTypedDecimal(LNumber, LError) and (LNumber.SignificantDigits > CDoubleDigits) then
  begin
    CheckTyped(False);

    Exit;
  end;

  inherited;
end;

function TGridSpinInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  { 고치지 않은 셀은 그대로 둔다 — 읽지 못한 글(1,5)이 최솟값으로, 12.5 가 자릿수에 맞춰 바뀌지 않게 }
  if (Text = FShownText) or IsBlankText then
  begin
    AAccepted := True;

    Exit(FCellText);
  end;

  AAccepted := CheckTyped(False);

  var LNumber: TDecimal;
  var LError: string;
  Result := if ReadTypedDecimal(LNumber, LError) and (LNumber.IsInteger or (LNumber.SignificantDigits > CDoubleDigits))
    then LNumber.ToString else FloatToStr(Value);
end;

procedure TGridSpinInplaceEdit.Deactivate;
begin
  Visible := False;
end;

function TGridSpinInplaceEdit.IsModalActive: Boolean;
begin
  Result := False;
end;
{$ENDREGION}

{$REGION 'TGridComboInplaceEdit'}
procedure TGridComboInplaceEdit.SetSelectionOnly(AValue: Boolean);
begin
  FSelectionOnly := AValue;

  if AValue then
  begin
    Style := cbsDropDownList;
  end
  else
  begin
    Style := cbsDropDown;
  end;
end;

procedure TGridComboInplaceEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  Font.Assign(TCustomControl(Parent).Font);
  BaseFontSize := Font.Size;   // 부모(그리드)가 대입한 폰트를 기준값으로 재씨앗(밀도 오인 방지)

  Alignment := AContext.Alignment;

  { 룩업 컬럼은 목록에 <b>명칭</b>을 띄운다 — 코드를 보여 주면 고를 수가 없다.
    고른 명칭은 그리드가 HideEditor 에서 코드로 되돌린다. }
  if (AContext.LookupList <> nil) and (AContext.LookupList.Count > 0) then
  begin
    Items.BeginUpdate;
    try
      Items.Clear;
      for var I := 0 to AContext.LookupList.Count - 1 do
      begin
        Items.Add(AContext.LookupList.ValueFromIndex[I]);
      end;
    finally
      Items.EndUpdate;
    end;
  end
  else
  if AContext.PickList <> nil then
  begin
    Items.Assign(AContext.PickList);
  end
  else
  begin
    Items.Clear;
  end;
  FCommitOnPick := AContext.CommitOnPick;
  SetBounds(ACellRect.Left, ACellRect.Top, ACellRect.Width + 1, ACellRect.Height + 1);
  Text := AText;
  Visible := True;
  SetFocus;
end;

procedure TGridComboInplaceEdit.PostActivate;
begin
  ShowDropdown;
end;

procedure TGridComboInplaceEdit.DoListPicked;
begin
  inherited;

  { 마우스로 줄을 눌렀다 — 확정하고 그 칸에 머문다. Enter 로 고른 것은 KeyDown 이 맡는다. }
  if FCommitOnPick and not FEnterPicking then
  begin
    QueueCommit(False);
  end;
end;

procedure TGridComboInplaceEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 열린 목록의 Enter: 조상이 고른 줄을 넣고(없으면 친 글자 그대로) 목록을 닫는다. 「고르면 확정」인 열은 그 Enter 가
    편집까지 끝낸다 — 이름을 치고 Enter 한 번이다. }
  var LEnterOnList := FCommitOnPick and (Key = VK_RETURN) and (Shift = []) and IsDropdownOpen;
  if not LEnterOnList then
  begin
    inherited;

    Exit;
  end;

  FEnterPicking := True;
  try
    inherited;
  finally
    FEnterPicking := False;
  end;

  Key := 0;
  QueueCommit(True);
end;

function TGridComboInplaceEdit.LeaveByKey: Boolean;
begin
  { 그 키가 확정까지 한다 — 「골랐다」 쪽이 한 번 더 확정하지 않는다 }
  FEnterPicking := True;
  try
    Result := inherited LeaveByKey;
  finally
    FEnterPicking := False;
  end;
end;

procedure TGridComboInplaceEdit.QueueCommit(AByEnter: Boolean);
begin
  if FCommitQueued then
  begin
    Exit;
  end;

  FCommitQueued := True;
  FCommitByEnter := AByEnter;

  { 주의: 지금은 목록의 처리기 안이다 — 목록은 제 메시지 루프를 돌고 있고, 그것이 끝나야 그리드가 편집을 닫을 수 있다
    (열려 있는 동안 그리드는 Enter·포커스 이탈을 목록의 것으로 보고 넘긴다). 다음 메시지로 미룬다.
    주의: 그 사이 그리드가 사라질 수 있다 — 표식을 함께 넘겨 그때는 아무것도 하지 않는다. }
  TAsync.PostAlive(FAlive,
    procedure
    begin
      CommitPicked;
    end);
end;

procedure TGridComboInplaceEdit.CommitPicked;
begin
  FCommitQueued := False;

  { 그 사이 편집이 끝났거나(Esc·다른 곳 누름) 목록이 다시 열렸으면 할 일이 없다. }
  if (not Visible) or IsDropdownOpen or not (Parent is TCustomGrid) then
  begin
    Exit;
  end;

  var LGrid := TCustomGrid(Parent);
  if not LGrid.EditorMode then
  begin
    Exit;
  end;

  { Enter: 그리드가 편집 중 Enter 에 하는 일(확정·설정에 따른 이동·선택 알림)을 그대로 시킨다 — 그 처리기가
    이 편집기의 OnKeyDown 에 걸려 있다. }
  if FCommitByEnter and Assigned(OnKeyDown) then
  begin
    var LKey: Word := VK_RETURN;
    OnKeyDown(Self, LKey, []);

    Exit;
  end;

  LGrid.CloseEdit(True);
end;

function TGridComboInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  Result := Text;
  AAccepted := True;
  { 선택 전용(ekDropDown): 목록에 없는 자유입력은 커밋 거부 }
  if FSelectionOnly and (Result <> '') and (Items.IndexOf(Result) < 0) then
  begin
    AAccepted := False;
  end;
end;

procedure TGridComboInplaceEdit.Deactivate;
begin
  CloseDropdown;
  Visible := False;
end;

function TGridComboInplaceEdit.IsModalActive: Boolean;
begin
  { 목록이 떠 있는 동안은 포커스도 Enter/Esc 도 목록의 것이다. }
  Result := IsDropdownOpen;
end;
{$ENDREGION}

{$REGION 'TGridDateInplaceEdit'}
procedure TGridDateInplaceEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  FDisplayFormat := AContext.DisplayFormat;

  { 주의: 저장된 날짜는 대개 ISO 꼴(YYYY-MM-DD, 시각이 붙기도 한다)이다. PC 의 날짜 형식으로만 읽으면 형식이 다른
    PC 에서는 읽지 못해 오늘 날짜로 열린다 — ISO 꼴을 먼저 읽는다. 시각 부분은 달력이 다루지 않으니 따로 들고
    있다가 돌려줄 때 그대로 붙인다. }
  FIsoStored := False;
  FTimeSuffix := '';
  FLocaleStored := False;
  FLocaleTime := 0;

  { 주의: 로캘 꼴은 시각까지 읽는다 — 날짜만 읽으면 「1/5/2024 3:30:00 PM」 을 못 읽어 오늘로 열고, 고르면 시각이
    사라졌다. 읽었으면 돌려줄 때도 같은 로캘 꼴로 쓴다(표시 서식으로 쓰면 다음에 다시 못 읽고 DB 매핑이 실패한다). }
  var LDate: TDateTime;
  var LLocale: TDateTime;
  if TryReadIsoDate(AText, LDate, FTimeSuffix) then
  begin
    FIsoStored := True;
  end
  else
  if (Trim(AText) <> '') and TryStrToDateTime(Trim(AText), LLocale) then
  begin
    FLocaleStored := True;
    FLocaleTime := Frac(LLocale);
    LDate := Trunc(LLocale);
  end
  else
  if not TryStrToDate(AText, LDate) then
  begin
    LDate := System.SysUtils.Date;
    // 빈 칸에서 고른 날짜는 ISO 꼴로 저장한다(표시 서식은 보여 주는 모양일 뿐이다).
    FIsoStored := Trim(AText) = '';
  end;
  Date := LDate;

  SetBounds(ACellRect.Left, ACellRect.Top, ACellRect.Width + 1, ACellRect.Height + 1);
  Visible := True;
  SetFocus;
end;

procedure TGridDateInplaceEdit.PostActivate;
begin
end;

function TGridDateInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  { 치던 숫자까지가 이 칸의 값이다. 없는 날짜면 까닭을 적고 열어 둔다 }
  var LReason: string;
  AAccepted := not InputUnread(LReason);
  ErrorText := LReason;
  if not AAccepted then
  begin
    Exit('');
  end;

  if FIsoStored then
  begin
    Result := FormatDateTime('yyyy"-"mm"-"dd', Date) + FTimeSuffix;
  end
  else
  if FLocaleStored then
  begin
    if FLocaleTime <> 0 then
    begin
      Result := DateTimeToStr(Trunc(Date) + FLocaleTime);
    end
    else
    begin
      Result := DateToStr(Date);
    end;
  end
  else
  if FDisplayFormat <> '' then
  begin
    Result := FormatDateTime(FDisplayFormat, Date);
  end
  else
  begin
    Result := DateToStr(Date);
  end;
end;

procedure TGridDateInplaceEdit.Deactivate;
begin
  { 버린 편집(Esc)의 숫자가 감춰지며 확정되지 않게 }
  DropTyped;
  Visible := False;
end;

function TGridDateInplaceEdit.IsModalActive: Boolean;
begin
  Result := IsDropdownOpen;
end;
{$ENDREGION}

{$REGION 'TGridMemoInplaceEdit'}
procedure TGridMemoInplaceEdit.Activate(const ACellRect: TRect;
  const AContext: TInplaceEditContext; const AText: string);
begin
  Font.Assign(TCustomControl(Parent).Font);
  BaseFontSize := Font.Size;   // 부모(그리드)가 대입한 폰트를 기준값으로 재씨앗(밀도 오인 방지)
  Text := AText;

  { 셀 아래로 펼침 — 최대 5행, 최소 2행 높이 }
  var LMemoH := System.Math.Min(5 * ACellRect.Height, TWinControl(Parent).ClientHeight - ACellRect.Bottom);
  if LMemoH < 2 * ACellRect.Height then
  begin
    LMemoH := 2 * ACellRect.Height;
  end;

  SetBounds(ACellRect.Left, ACellRect.Bottom, ACellRect.Width + 1, LMemoH);
  Visible := True;
  SetFocus;
end;

procedure TGridMemoInplaceEdit.PostActivate;
begin
end;

function TGridMemoInplaceEdit.GetValue(out AAccepted: Boolean): string;
begin
  AAccepted := True;
  Result := Text;
end;

procedure TGridMemoInplaceEdit.Deactivate;
begin
  Visible := False;
end;

function TGridMemoInplaceEdit.IsModalActive: Boolean;
begin
  Result := False;
end;
{$ENDREGION}

end.
