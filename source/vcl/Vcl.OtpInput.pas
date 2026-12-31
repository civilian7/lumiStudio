unit Vcl.OtpInput;

// TOtpInput: mobile style verification code (OTP/PIN) input control.
//   Places rounded boxes, one per digit, horizontally as on phone two-step verification screens,
//   and takes one digit at a time. The number of digits (Digits) can be 2..12, such as 4/6.
//   D2D direct rendering (theme and DPI aware) + keyboard/paste + masking (PasswordChar) +
//   OnComplete on completion (for auto submit). Based on the platform common TCustomControl.

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.Imm,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

{ Default box dimensions at 96DPI: kept in the interface because the default clauses of published properties refer to them.
  Warning: the const block is placed <c>before</c> the type clause. Putting it in the middle of type breaks forward declarations. }
const
  BOX_W_LOGICAL = 44;   // Box width
  BOX_H_LOGICAL = 52;   // Box height
  GAP_LOGICAL   = 10;   // Gap between boxes

type
  /// <summary>Characters accepted. Letters are A~Z only; full-width characters and symbols are not accepted.</summary>
  TPinCharKind = (
    pcDigits,         // Digits only
    pcAlphaNumeric,   // Digits and letters
    pcLetters         // Letters only
  );

  /// <summary>
  ///   OTP box row layout (device px values scaled to the current DPI). Computed once and returned by GetLayout; the
  ///   caller receives it in an inline single variable and accesses the fields.
  /// </summary>
  TOtpLayout = record
    StartX: Integer;
    Top: Integer;
    BoxW: Integer;
    BoxH: Integer;
    Gap: Integer;
    Radius: Integer;
    BorderNormal: Integer;
    BorderThick: Integer;
  end;

  /// <summary>
  ///   Mobile style verification code (OTP/PIN) input control. Places boxes, one per digit, horizontally and takes
  ///   digits (and letters, by <c>CharKind</c>) one at a time. When the last box is filled OnComplete fires, usable
  ///   for auto submit etc.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TOtpInput = class(TCustomControl, IAccessibleControl)
  private
    FActiveIndex: Integer;
    { Previous value for the UIA value change notification: the baseline for not sending the same value again. }
    FUIAValueLast: string;
    FBoxGap: Integer;      // Gap between boxes (96DPI logical px)
    FBoxHeight: Integer;   // Box height (96DPI logical px)
    FBoxWidth: Integer;    // Box width (96DPI logical px)
    FCaretOn: Boolean;
    FCaseSensitive: Boolean;
    FCharKind: TPinCharKind;
    FDigits: Integer;
    FExcludeLookalikes: Boolean;
    /// <summary>Box under the mouse (-1 = none). Used only for hover display.</summary>
    FHotIndex: Integer;
    { Input method context detached while focused: letters come in as is even in Korean input mode. }
    FImeSavedContext: HIMC;
    FPasswordChar: Char;
    FReadOnly: Boolean;
    FShowError: Boolean;
    FText: string;

    FOnChange: TNotifyEvent;
    FOnComplete: TNotifyEvent;

    function  AcceptChar(var AChar: Char): Boolean;
    procedure ApplyDigit(ADigit: Char);
    function  BoxAtPoint(AX, AY: Integer): Integer;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure DoBackspace;
    procedure DoDelete;
    function  FilterText(const AText: string): string;
    function  GetLayout: TOtpLayout;
    procedure PasteFromClipboard;
    procedure SetActiveIndex(AValue: Integer);
    procedure SetBoxGap(AValue: Integer);
    procedure SetBoxHeight(AValue: Integer);
    procedure SetBoxMetric(var AField: Integer; AValue, AMin: Integer);
    procedure SetBoxWidth(AValue: Integer);
    procedure SetCaseSensitive(AValue: Boolean);
    procedure SetCharKind(AValue: TPinCharKind);
    procedure SetDigits(AValue: Integer);
    procedure SetExcludeLookalikes(AValue: Boolean);
    procedure SetHotIndex(AValue: Integer);
    procedure SetPasswordChar(AValue: Char);
    procedure SetReadOnly(AValue: Boolean);
    procedure SetShowError(AValue: Boolean);
    procedure SetText(const AValue: string);
    procedure UpdatePreferredSize;
    procedure WMKillFocus(var AMsg: TWMKillFocus); message WM_KILLFOCUS;
    procedure WMSetFocus(var AMsg: TWMSetFocus); message WM_SETFOCUS;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
    function  IsTextStored: Boolean;
  protected
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
    /// <summary>OnChange event dispatcher. Called every time a digit changes.</summary>
    procedure DoChange; virtual;
    /// <summary>OnComplete event dispatcher. Called when the last empty box is filled and everything is entered.</summary>
    procedure DoComplete; virtual;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    /// <summary>Returns DLGC_WANTARROWS or DLGC_WANTCHARS so arrow/character keys are not taken by form
/// navigation.</summary>
    function  WantKeyDlgCode: Word; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Whether all boxes are filled (Length(Text) = Digits).</summary>
    function IsComplete: Boolean;

    // IAccessibleControl: UIA edit control (urEdit + Value pattern). Reads and writes the code string as the value.
    /// <summary>UIA role. OTP is an edit control taking keyboard input, so urEdit.</summary>
    function  UIARole: TUIARole;
    /// <summary>UIA name. Hint first, otherwise falls back to the component Name.</summary>
    function  UIAName: string;
    /// <summary>UIA value. The currently entered verification code string (the actual Text regardless of masking).</summary>
    function  UIAValue: string;
    /// <summary>Supported patterns. Advertises only the Value pattern.</summary>
    function  UIAPatterns: TUIAPatterns;
    /// <summary>UIA enabled state (Enabled).</summary>
    function  UIAEnabled: Boolean;
    /// <summary>Invoke pattern not advertised: does nothing.</summary>
    procedure UIAInvoke;
    /// <summary>Toggle pattern not advertised: always utOff.</summary>
    function  UIAToggleState: TUIAToggle;
    /// <summary>Toggle pattern not advertised: does nothing.</summary>
    procedure UIAToggle;
    /// <summary>Whether read-only. True if ReadOnly or disabled.</summary>
    function  UIAReadOnly: Boolean;
    /// <summary>Sets the UIA value. Delegates to the Text property, so unaccepted characters are removed and it is cut to
/// the Digits length.</summary>
    /// <param name="AValue">Verification code string to set.</param>
    procedure UIASetValue(const AValue: string);
    /// <summary>No internal sub-elements: empty array.</summary>
    function  UIAElements: TUIAElements;
    /// <summary>No internal elements: does nothing.</summary>
    procedure UIAElementInvoke(const AId: Integer);
    /// <summary>No internal elements: does nothing.</summary>
    procedure UIAElementSelect(const AId: Integer);
    /// <summary>No internal elements: does nothing.</summary>
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    /// <summary>Not a selection-item control: False.</summary>
    function  UIASelected: Boolean;
    /// <summary>Not a selection-item control: does nothing.</summary>
    procedure UIASelectSelf;
    /// <summary>No toggleable internal element: does nothing.</summary>
    procedure UIAElementToggle(const AId: Integer);
    /// <summary>RangeValue pattern not advertised: returns the default.</summary>
    function  UIARange: TUIARange;
    /// <summary>RangeValue pattern not advertised: does nothing.</summary>
    procedure UIARangeSetValue(const AValue: Double);
    /// <summary>ExpandCollapse pattern not advertised: False.</summary>
    function  UIAExpanded: Boolean;
    /// <summary>ExpandCollapse pattern not advertised: does nothing.</summary>
    procedure UIAExpandSelf(const AExpand: Boolean);
  published
    /// <summary>Gap between boxes (96DPI logical px, default 10). 0 or more.</summary>
    property BoxGap: Integer read FBoxGap write SetBoxGap default GAP_LOGICAL;
    /// <summary>Input box height (96DPI logical px, default 52). Minimum 8.</summary>
    property BoxHeight: Integer read FBoxHeight write SetBoxHeight default BOX_H_LOGICAL;
    /// <summary>
    ///   Input box width (96DPI logical px, default 44). Minimum 8.
    ///   Warning: changing the value recalculates the control width based on <c>Digits</c>.
    /// </summary>
    property BoxWidth: Integer read FBoxWidth write SetBoxWidth default BOX_W_LOGICAL;
    /// <summary>
    ///   If True, upper and lower case are distinguished and taken as typed. Default False: lower case is converted to
    ///   upper case.
    /// </summary>
    property CaseSensitive: Boolean read FCaseSensitive write SetCaseSensitive default False;
    /// <summary>Characters accepted (digits only by default).</summary>
    { Warning: put the property deciding accepted characters before Text: if Text comes first when reading the form, letters are filtered out. }
    property CharKind: TPinCharKind read FCharKind write SetCharKind default pcDigits;
    /// <summary>Number of input boxes (default 6). Match the verification code length.</summary>
    property Digits: Integer read FDigits write SetDigits default 6;
    /// <summary>If True, the confusable 0 O 1 I L are not accepted. Ignored when only digits are accepted. Default
/// False.</summary>
    property ExcludeLookalikes: Boolean read FExcludeLookalikes write SetExcludeLookalikes default False;
    /// <summary>Masking character. With #0 (default) the typed characters show as is,
    /// otherwise each box shows this character (PIN mode).</summary>
    property PasswordChar: Char read FPasswordChar write SetPasswordChar default #0;
    /// <summary>If True, takes no input (read-only). Default False.</summary>
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    /// <summary>If True, all boxes show an error (red) border. Default False.</summary>
    property ShowError: Boolean read FShowError write SetShowError default False;
    /// <summary>Entered verification code. When set, unaccepted characters are removed and it is cut to the
    /// Digits length. On change OnChange fires, and OnComplete when fully filled.</summary>
    /// <remarks>
    ///   Warning: this property <c>hides</c> <c>TControl.Text</c>: the reason and cost are the same as
    ///   <see cref="Vcl.Edit.TCustomEdit.Text"/> (the edit path changes one digit at a time with <c>Delete</c>/
    ///   in-place assignment, so going back to window text would overwrite the state during input).
    ///   These two are the only ones hiding <c>Text</c>/<c>Caption</c> among platform controls.
    /// </remarks>
    property Text: string read FText write SetText stored IsTextStored;

    /// <summary>Fires every time any digit changes.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>Fires once at the moment the last empty box is filled and all Digits are entered. Auto submit hook.</summary>
    property OnComplete: TNotifyEvent read FOnComplete write FOnComplete;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Vcl.Clipbrd,
  Vcl.Ime,
  Vcl.Style,
  Vcl.Themes,
  Vcl.UIAutomation;   { UIA_ValueValuePropertyId }
{$ENDREGION}

const
  // 96DPI 기준 논리 메트릭 — 사용 시점에 현재 DPI 로 스케일한다.
  { BOX_W/H_LOGICAL·GAP_LOGICAL 은 published 프로퍼티의 default 절에서 참조하므로
    interface 절로 올렸다(B 축). }
  RADIUS_LOGICAL = 8;
  BORDER_NORMAL_LOGICAL = 1;
  BORDER_THICK_LOGICAL = 2;
  CARET_WIDTH_LOGICAL = 2;

{$REGION 'TOtpInput'}

/// <summary>컨트롤을 생성하고 기본값(6자리, 마스킹 없음, 읽기 전용 아님)으로 초기화한다.
/// 폰트 크기를 16 으로 키우고 자릿수에 맞춰 선호 크기를 계산한다.</summary>
function TOtpInput.IsTextStored: Boolean;
begin
  Result := (csAncestor in ComponentState) or (FText <> '');
end;

constructor TOtpInput.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  ControlStyle := ControlStyle + [csOpaque];
  TabStop := True;
  FActiveIndex := 0;
  FCaretOn := True;
  FDigits := 6;
  FHotIndex := -1;
  FBoxWidth := BOX_W_LOGICAL;
  FBoxHeight := BOX_H_LOGICAL;
  FBoxGap := GAP_LOGICAL;
  FPasswordChar := #0;
  FReadOnly := False;
  FShowError := False;
  FText := '';
  Font.Size := 16;
  UpdatePreferredSize;
end;

/// <summary>컨트롤을 파괴한다. 별도로 해제할 소유 자원은 없으며 캐럿 타이머는
/// DestroyWnd 에서 이미 정리된다.</summary>
destructor TOtpInput.Destroy;
begin
  { 포커스를 쥔 채 파괴되는 경우가 있다. }
  ImeRestore(WindowHandle, FImeSavedContext);

  inherited;
end;

function TOtpInput.AcceptChar(var AChar: Char): Boolean;
begin
  if not FCaseSensitive and CharInSet(AChar, ['a'..'z']) then
    AChar := Char(Ord(AChar) - 32);

  Result := case FCharKind of
    pcDigits: CharInSet(AChar, ['0'..'9']);
    pcLetters: CharInSet(AChar, ['A'..'Z', 'a'..'z']);
    else CharInSet(AChar, ['0'..'9', 'A'..'Z', 'a'..'z']);

  if FExcludeLookalikes and (FCharKind <> pcDigits) and
    CharInSet(AChar, ['0', '1', 'O', 'I', 'L', 'o', 'i', 'l']) then
    Result := False;
end;

{ 받는 문자만 남긴 문자열. }
function TOtpInput.FilterText(const AText: string): string;
begin
  Result := '';
  for var Letter in AText do
  begin
    var Accepted := Letter;
    if AcceptChar(Accepted) then
      Result := Result + Accepted;
  end;
end;

procedure TOtpInput.ApplyDigit(ADigit: Char);
begin
  if FReadOnly then
  begin
    Exit;
  end;

  var LActive := FActiveIndex;
  if LActive > Length(FText) then
  begin
    LActive := Length(FText);
  end;

  var LOld := FText;
  if LActive < Length(FText) then
  begin
    // 기존 자리 덮어쓰기
    FText[LActive + 1] := ADigit;
  end
  else
  begin
    if Length(FText) >= FDigits then
    begin
      Exit;
    end;

    FText := FText + ADigit;
  end;

  if FActiveIndex < FDigits then
  begin
    Inc(FActiveIndex);
  end;

  FCaretOn := True;
  Invalidate;

  if FText <> LOld then
  begin
    DoChange;
    if (Length(FText) = FDigits) and (Length(LOld) < FDigits) then
    begin
      DoComplete;
    end;
  end;
end;

function TOtpInput.BoxAtPoint(AX, AY: Integer): Integer;
begin
  var LLayout := GetLayout;

  // 모든 박스가 한 행에 나란히 배치되므로 세로 거리는 박스마다 동일하다.
  // AY 는 박스 행의 세로 밴드(Top..Top+BoxH) 안쪽 클릭인지 참고하는 용도로만
  // 받고, 밴드 밖(위/아래 여백)을 클릭해도 죽은 클릭으로 두지 않는다 —
  // 아래에서 가로 거리 기준 최근접 박스를 찾아 항상 그 박스에 포커스를
  // 맺는다(간격을 클릭해도 더 가까운 쪽 박스로 스냅).
  var LBestIndex := 0;
  var LBestDist := MaxInt;
  for var I := 0 to FDigits - 1 do
  begin
    var LBoxLeft := LLayout.StartX + I * (LLayout.BoxW + LLayout.Gap);
    var LBoxRight := LBoxLeft + LLayout.BoxW;

    var LDist := 0;
    if AX < LBoxLeft then
    begin
      LDist := LBoxLeft - AX;
    end
    else
    if AX > LBoxRight then
    begin
      LDist := AX - LBoxRight;
    end;

    if LDist < LBestDist then
    begin
      LBestDist := LDist;
      LBestIndex := I;
    end;
  end;

  // 채워진 접두부 뒤(빈 칸)까지만 포커스 가능하도록 클램프.
  Result := Min(LBestIndex, Length(FText));
end;

procedure TOtpInput.CreateWnd;
begin
  inherited CreateWnd;

  SetTimer(Handle, 1, 500, nil);
end;

procedure TOtpInput.DestroyWnd;
begin
  KillTimer(Handle, 1);
  ImeRestore(WindowHandle, FImeSavedContext);

  inherited DestroyWnd;
end;

procedure TOtpInput.DoEnter;
begin
  inherited;

  ImeApply(Handle, imDisable, FImeSavedContext);
end;

procedure TOtpInput.DoExit;
begin
  inherited;

  ImeRestore(WindowHandle, FImeSavedContext);
end;

procedure TOtpInput.DoBackspace;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  if FActiveIndex <= 0 then
  begin
    Exit;
  end;

  var LOld := FText;
  if FActiveIndex <= Length(FText) then
  begin
    // 캐럿 왼쪽 글자 삭제
    Delete(FText, FActiveIndex, 1);
  end;

  Dec(FActiveIndex);
  FCaretOn := True;
  Invalidate;

  if FText <> LOld then
  begin
    DoChange;
  end;
end;

procedure TOtpInput.DoChange;
begin
  { 주의: 한 칸씩 채워질 때마다 값이 바뀌지만 포커스는 칸 사이만 옮겨 다닌다 —
    보내지 않으면 스크린리더가 입력이 들어갔는지 알리지 못한다. }
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, UIAValue);
  FUIAValueLast := UIAValue;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TOtpInput.DoComplete;
begin
  if Assigned(FOnComplete) then
  begin
    FOnComplete(Self);
  end;
end;

procedure TOtpInput.DoDelete;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  if FActiveIndex >= Length(FText) then
  begin
    Exit;
  end;

  var LOld := FText;
  Delete(FText, FActiveIndex + 1, 1);
  FCaretOn := True;
  Invalidate;

  if FText <> LOld then
  begin
    DoChange;
  end;
end;

function TOtpInput.GetLayout: TOtpLayout;
begin
  { 상자 치수는 프로퍼티(96DPI 논리값)를 현재 DPI 로 스케일한다 — 상수를 직접 쓰면 밖에서
    조절할 수 없다. }
  Result.BoxW := MulDiv(FBoxWidth, CurrentPPI, 96);
  Result.BoxH := MulDiv(FBoxHeight, CurrentPPI, 96);
  Result.Gap := MulDiv(FBoxGap, CurrentPPI, 96);
  Result.Radius := MulDiv(RADIUS_LOGICAL, CurrentPPI, 96);
  Result.BorderNormal := Max(1, MulDiv(BORDER_NORMAL_LOGICAL, CurrentPPI, 96));
  Result.BorderThick := Max(2, MulDiv(BORDER_THICK_LOGICAL, CurrentPPI, 96));

  var LRowW := FDigits * Result.BoxW + (FDigits - 1) * Result.Gap;
  Result.StartX := (ClientWidth - LRowW) div 2;
  if Result.StartX < 0 then
  begin
    Result.StartX := 0;
  end;

  Result.Top := (ClientHeight - Result.BoxH) div 2;
  if Result.Top < 0 then
  begin
    Result.Top := 0;
  end;
end;

function TOtpInput.IsComplete: Boolean;
begin
  Result := (FDigits > 0) and (Length(FText) = FDigits);
end;

procedure TOtpInput.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_LEFT:
      begin
        if FActiveIndex > 0 then
        begin
          SetActiveIndex(FActiveIndex - 1);
        end;

        Key := 0;
        Exit;
      end;
    VK_RIGHT:
      begin
        if FActiveIndex < Length(FText) then
        begin
          SetActiveIndex(FActiveIndex + 1);
        end;

        Key := 0;
        Exit;
      end;
    VK_HOME:
      begin
        SetActiveIndex(0);
        Key := 0;
        Exit;
      end;
    VK_END:
      begin
        SetActiveIndex(Length(FText));
        Key := 0;
        Exit;
      end;
    VK_BACK:
      begin
        DoBackspace;
        Key := 0;
        Exit;
      end;
    VK_DELETE:
      begin
        DoDelete;
        Key := 0;
        Exit;
      end;
  end;

  if (ssCtrl in Shift) and (Key = Ord('V')) then
  begin
    PasteFromClipboard;
    Key := 0;
    Exit;
  end;

  inherited KeyDown(Key, Shift);
end;

procedure TOtpInput.KeyPress(var Key: Char);
begin
  if AcceptChar(Key) then
  begin
    ApplyDigit(Key);
  end;

  // 비프 방지 — 처리 여부와 무관하게 문자를 소거
  Key := #0;
end;

procedure TOtpInput.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseDown(AButton, AShift, AX, AY);

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if not Focused and CanFocus then
  begin
    SetFocus;
  end;

  SetActiveIndex(BoxAtPoint(AX, AY));
end;

procedure TOtpInput.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseMove(AShift, AX, AY);

  { 강조 대상은 MouseDown 과 <b>같은 함수</b>로 고른다 — 「눌리면 여기가 활성이 된다」를
    미리 보여 주는 것이므로, 판정이 갈리면 예고가 틀린 셈이 된다. }
  SetHotIndex(BoxAtPoint(AX, AY));
end;

procedure TOtpInput.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  SetHotIndex(-1);
end;

procedure TOtpInput.SetHotIndex(AValue: Integer);
begin
  if FHotIndex <> AValue then
  begin
    FHotIndex := AValue;
    Invalidate;
  end;
end;

procedure TOtpInput.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // 박스 주변을 부모색으로 채워 자연스럽게 블렌드
  D2D.FillRect(ClientRect, ParentBgColor);

  var LLayout := GetLayout;

  { 박스 하나하나가 항목(::item)이라는 개념이라 그리드·리스트 계열과 같은 파트 이름을
    재사용한다. 루프 밖에서 상태별로 1회씩만 해석해 재사용(핫패스 반복 조회 방지). }
  var LItemNormal := ResolvedPartStyle('item', ssNormal);
  var LItemDisabled := ResolvedPartStyle('item', ssDisabled);
  var LItemFocusStyle := ResolvedPartStyle('item', ssFocus);
  var LItemHoverStyle := ResolvedPartStyle('item', ssHover);

  var LFgColor: TColor;
  if Enabled then
  begin
    ResolveStyleColor(LItemNormal.Fg, Theme('input.fg'), LFgColor);
  end
  else
  begin
    ResolveStyleColor(LItemDisabled.Fg, Theme('text.disabled'), LFgColor);
  end;

  for var I := 0 to FDigits - 1 do
  begin
    var LBoxLeft := LLayout.StartX + I * (LLayout.BoxW + LLayout.Gap);
    var LBox := Rect(LBoxLeft, LLayout.Top, LBoxLeft + LLayout.BoxW, LLayout.Top + LLayout.BoxH);

    { 호버는 <b>지금 포커스가 맺힌 칸을 비켜</b> 준다 — 그 칸은 이미 굵은 포커스
      테두리로 자기를 알리고 있어, 덧칠하면 어느 칸이 활성인지가 흐려진다. }
    var LHot := Enabled and (I = FHotIndex) and not (Focused and (I = FActiveIndex));

    // 배경 — 비활성 시 무딘 배경(bg.disabled), 호버는 한 단계 밝게, 그 외 일반 control.bg
    var LBoxBg: TColor;
    if not Enabled then
    begin
      ResolveStyleColor(LItemDisabled.Bg, Theme('bg.disabled'), LBoxBg);
    end
    else
    if LHot then
    begin
      ResolveStyleColor(LItemHoverStyle.Bg, Theme('button.hover'), LBoxBg);
    end
    else
    begin
      ResolveStyleColor(LItemNormal.Bg, Theme('control.bg'), LBoxBg);
    end;

    D2D.FillRoundRect(LBox, LLayout.Radius, LBoxBg);

    // 테두리 — 비활성 > 오류 > (포커스 시)활성 > 일반. 오류(danger)는 상태 축(7종)에
    // 없는 의미색이라 캐스케이드로 표현할 수 없어 리터럴 그대로 둔다.
    var LBorderColor: TColor;
    var LBorderWidth := LLayout.BorderNormal;
    if not Enabled then
    begin
      // 비활성은 글자와 동일한 톤(text.disabled)의 테두리로 전체를 무디게
      ResolveStyleColor(LItemDisabled.BorderColor, Theme('text.disabled'), LBorderColor);
    end
    else
    if FShowError then
    begin
      LBorderColor := Theme('status.danger');
      LBorderWidth := LLayout.BorderThick;
    end
    else
    if Focused and (I = FActiveIndex) then
    begin
      ResolveStyleColor(LItemFocusStyle.BorderColor, Theme('input.border.focus'), LBorderColor);
      LBorderWidth := LLayout.BorderThick;
    end
    else
    if LHot then
    begin
      ResolveStyleColor(LItemHoverStyle.BorderColor, Theme('input.border.hover'), LBorderColor);
    end
    else
    begin
      ResolveStyleColor(LItemNormal.BorderColor, Theme('input.border'), LBorderColor);
    end;

    D2D.DrawRoundRectOutline(LBox, LLayout.Radius, LBorderColor, 1.0, LBorderWidth);

    // 입력된 자리 — 숫자 또는 마스킹 문자 중앙 배치
    if I < Length(FText) then
    begin
      var LChar := FText[I + 1];
      if FPasswordChar <> #0 then
      begin
        LChar := FPasswordChar;
      end;

      var LGlyph := string(LChar);
      var LTextW := D2D.TextWidth(LGlyph);
      var LTextH := D2D.TextHeight(LGlyph);
      D2D.DrawText(LGlyph, LBox.Left + (LLayout.BoxW - LTextW) div 2, LBox.Top + (LLayout.BoxH - LTextH) div 2, LFgColor);
    end;

    // 활성 박스 캐럿 — 활성화 + 포커스 + 편집 가능 + 깜빡임 ON
    if Enabled and Focused and (not FReadOnly) and (I = FActiveIndex) and FCaretOn then
    begin
      var LCaretH := (LLayout.BoxH * 55) div 100;
      var LCaretY := LBox.Top + (LLayout.BoxH - LCaretH) div 2;
      var LCaretW := Max(2, MulDiv(CARET_WIDTH_LOGICAL, CurrentPPI, 96));
      var LCaretX := (LBox.Left + LBox.Right - LCaretW) div 2;
      var LCaretColor: TColor;
      ResolveStyleColor(LItemFocusStyle.BorderColor, Theme('input.border.focus'), LCaretColor);
      D2D.FillRect(Rect(LCaretX, LCaretY, LCaretX + LCaretW, LCaretY + LCaretH), LCaretColor);
    end;
  end;
end;

procedure TOtpInput.PasteFromClipboard;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  var LDigits := FilterText(Clipboard.AsText);
  if LDigits = '' then
  begin
    Exit;
  end;

  var LOld := FText;
  FText := Copy(LDigits, 1, FDigits);
  FActiveIndex := Length(FText);
  if FActiveIndex > FDigits then
  begin
    FActiveIndex := FDigits;
  end;

  FCaretOn := True;
  Invalidate;

  if FText <> LOld then
  begin
    DoChange;
    if (Length(FText) = FDigits) and (Length(LOld) < FDigits) then
    begin
      DoComplete;
    end;
  end;
end;

procedure TOtpInput.Resize;
begin
  inherited Resize;

  Invalidate;
end;

procedure TOtpInput.SetActiveIndex(AValue: Integer);
begin
  var LValue := AValue;
  if LValue < 0 then
  begin
    LValue := 0;
  end;

  if LValue > Length(FText) then
  begin
    LValue := Length(FText);
  end;

  if LValue = FActiveIndex then
  begin
    FCaretOn := True;
    Invalidate;
    Exit;
  end;

  FActiveIndex := LValue;
  FCaretOn := True;
  Invalidate;
end;

procedure TOtpInput.SetBoxMetric(var AField: Integer; AValue, AMin: Integer);
begin
  { 세 상자 치수의 공통 세터 — 하한 클램프 + 선호 크기 재계산 + 리페인트.
    주의: UpdatePreferredSize 를 반드시 불러야 한다. 상자가 커졌는데 컨트롤 폭이 그대로면
      마지막 칸이 잘린다. }
  if AValue < AMin then
  begin
    AValue := AMin;
  end;

  if AField = AValue then
  begin
    Exit;
  end;

  AField := AValue;
  UpdatePreferredSize;
  Invalidate;
end;

procedure TOtpInput.SetBoxGap(AValue: Integer);
begin
  SetBoxMetric(FBoxGap, AValue, 0);
end;

procedure TOtpInput.SetBoxHeight(AValue: Integer);
begin
  SetBoxMetric(FBoxHeight, AValue, 8);
end;

procedure TOtpInput.SetBoxWidth(AValue: Integer);
begin
  SetBoxMetric(FBoxWidth, AValue, 8);
end;

procedure TOtpInput.SetCaseSensitive(AValue: Boolean);
begin
  FCaseSensitive := AValue;
  { 이미 든 글도 새 규칙을 따른다. }
  Text := FText;
end;

procedure TOtpInput.SetCharKind(AValue: TPinCharKind);
begin
  FCharKind := AValue;
  Text := FText;
end;

procedure TOtpInput.SetExcludeLookalikes(AValue: Boolean);
begin
  FExcludeLookalikes := AValue;
  Text := FText;
end;

procedure TOtpInput.SetDigits(AValue: Integer);
begin
  var LValue := AValue;
  if LValue < 2 then
  begin
    LValue := 2;
  end;

  if LValue > 12 then
  begin
    LValue := 12;
  end;

  if LValue = FDigits then
  begin
    Exit;
  end;

  var LOldText := FText;
  var LWasComplete := (FText <> '') and (Length(FText) = FDigits);

  FDigits := LValue;
  if Length(FText) > FDigits then
  begin
    FText := Copy(FText, 1, FDigits);
  end;

  if FActiveIndex > Length(FText) then
  begin
    FActiveIndex := Length(FText);
  end;

  UpdatePreferredSize;
  Invalidate;

  if FText <> LOldText then
  begin
    DoChange;
    if (not LWasComplete) and (Length(FText) = FDigits) then
    begin
      DoComplete;
    end;
  end;
end;

procedure TOtpInput.SetPasswordChar(AValue: Char);
begin
  if AValue = FPasswordChar then
  begin
    Exit;
  end;

  FPasswordChar := AValue;
  Invalidate;
end;

procedure TOtpInput.SetReadOnly(AValue: Boolean);
begin
  if AValue = FReadOnly then
  begin
    Exit;
  end;

  FReadOnly := AValue;
  Invalidate;
end;

procedure TOtpInput.SetShowError(AValue: Boolean);
begin
  if AValue = FShowError then
  begin
    Exit;
  end;

  FShowError := AValue;
  Invalidate;
end;

procedure TOtpInput.SetText(const AValue: string);
begin
  var LNew := FilterText(AValue);
  LNew := Copy(LNew, 1, FDigits);
  if LNew = FText then
  begin
    Exit;
  end;

  var LWasFull := Length(FText) = FDigits;
  FText := LNew;
  FActiveIndex := Length(FText);
  FCaretOn := True;
  Invalidate;

  DoChange;
  if (Length(FText) = FDigits) and (not LWasFull) then
  begin
    DoComplete;
  end;
end;

function TOtpInput.UIAElements: TUIAElements;
begin
  // 각 자리 박스는 자체 UIA 요소로 노출하지 않는다(값 하나로 충분).
  Result := nil;
end;

procedure TOtpInput.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 내부 요소 없음(no-op).
end;

procedure TOtpInput.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TOtpInput.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TOtpInput.UIAElementToggle(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

function TOtpInput.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

function TOtpInput.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미광고.
  Result := False;
end;

procedure TOtpInput.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미광고(no-op).
end;

procedure TOtpInput.UIAInvoke;
begin
  // Invoke 패턴 미광고(no-op).
end;

function TOtpInput.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TOtpInput.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TOtpInput.UIARange: TUIARange;
begin
  // RangeValue 패턴 미광고 — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TOtpInput.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미광고(no-op).
end;

function TOtpInput.UIAReadOnly: Boolean;
begin
  Result := FReadOnly or (not Enabled);
end;

function TOtpInput.UIARole: TUIARole;
begin
  Result := urEdit;
end;

function TOtpInput.UIASelected: Boolean;
begin
  // 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TOtpInput.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TOtpInput.UIASetValue(const AValue: string);
begin
  if UIAReadOnly then
  begin
    Exit;
  end;

  // Text 세터가 받는 문자만 남기고 Digits 길이로 클램프하며 OnChange/OnComplete 도 발생시킨다.
  Text := AValue;
end;

procedure TOtpInput.UIAToggle;
begin
  // Toggle 패턴 미광고(no-op).
end;

function TOtpInput.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

function TOtpInput.UIAValue: string;
begin
  // 가린 값(PIN)은 다른 프로그램에도 내주지 않는다 — TCustomEdit 와 같은 규칙.
  Result := if FPasswordChar <> #0 then StringOfChar(FPasswordChar, Length(FText)) else FText;
end;

procedure TOtpInput.UpdatePreferredSize;
begin
  var LBoxW := MulDiv(FBoxWidth, CurrentPPI, 96);
  var LBoxH := MulDiv(FBoxHeight, CurrentPPI, 96);
  var LGap := MulDiv(FBoxGap, CurrentPPI, 96);

  SetBounds(Left, Top, FDigits * LBoxW + (FDigits - 1) * LGap, LBoxH);
end;

procedure TOtpInput.WMKillFocus(var AMsg: TWMKillFocus);
begin
  inherited;

  Invalidate;
end;

procedure TOtpInput.WMSetFocus(var AMsg: TWMSetFocus);
begin
  inherited;

  FCaretOn := True;
  Invalidate;
end;

procedure TOtpInput.WMTimer(var AMsg: TWMTimer);
begin
  if Focused then
  begin
    FCaretOn := not FCaretOn;
    Invalidate;
  end;
end;

function TOtpInput.WantKeyDlgCode: Word;
begin
  Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
end;
{$ENDREGION}

end.
