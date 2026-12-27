/// <summary>
///   계산기 판(<see cref="TCalculator"/>)과 그것을 드롭다운으로 단 숫자 입력 칸
///   (<see cref="TCalcEdit"/>).
/// </summary>
/// <remarks>
///   주의: <b>판을 따로 둔 이유</b>: 폼에 그냥 얹어 쓸 자리가 있다(POS·정산 화면). 드롭다운
///   전용으로 묻어 두면 그때 같은 것을 다시 만들게 된다.
///
///   셈은 <see cref="Vcl.CalcEngine"/> 에 있다 — 계산기의 버그는 「7 을 눌렀는데 다른 수가
///   나온다」가 아니라 <b>연산자를 잇달아 눌렀을 때·= 를 두 번 눌렀을 때·0 으로 나눈 뒤</b>
///   같은 순서에서 나는데, 그것은 화면으로 확인할 수 없다.
/// </remarks>
unit Vcl.Calculator;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Decimals,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.ButtonEdit,
  Vcl.Buttons,
  Vcl.Direct2D,       // 주의: Vcl.CalcEngine 앞 — TClipKind 의 ck* 멤버가 TCalcKey 의 ck* 를 가린다
  Vcl.CalcEngine,
  Vcl.Labels,
  Vcl.Panel;
{$ENDREGION}

type
  /// <summary>
  ///   계산기 판. 폼에 그냥 얹어도 되고, <see cref="TCalcEdit"/> 의 드롭다운으로도 쓰인다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>IDropdownContent</c> 를 구현하므로 드롭다운에 얹으면 <b>열 때 현재 값을 받고
  ///   스스로 닫는다</b>. 얹지 않고 쓰면 그 계약은 잠자코 있는다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TCalculator = class(TPanel, IDropdownContent)
  private
    FButtons: TArray<TButton>;
    FDisplay: TLabel;
    FEngine: TCalcEngine;
    FHost: IDropdownHost;

    FOnValueChanged: TNotifyEvent;

    function  GetDisplayText: string;
    function  GetNumber: TDecimal;
    function  GetPercentOfBase: Boolean;
    function  GetValue: Double;
    function  GetValueKind: TCalcValueKind;
    procedure SetNumber(const AValue: TDecimal);
    procedure SetPercentOfBase(AValue: Boolean);
    procedure SetValue(const AValue: Double);
    procedure SetValueKind(const AValue: TCalcValueKind);

    /// <summary>버튼 하나를 만든다. <c>Tag</c> 가 곧 <see cref="TCalcKey"/> 다.</summary>
    function  AddKey(const ACaption: string; AKey: TCalcKey): TButton;
    procedure BuildKeys;
    procedure KeyClick(ASender: TObject);
    /// <summary>화면 글자와 유효 상태를 지금 엔진에 맞춘다.</summary>
    procedure SyncDisplay;
  protected
    procedure CreateWnd; override;
    /// <summary>패널을 그린 뒤 포커스 링을 얹는다.</summary>
    /// <remarks>
    ///   주의: 이 컨트롤은 <c>TabStop</c> 이 켜져 있어 탭이 여기 한 번 선다 — 자식 컨트롤이
    ///   전부 <c>TabStop = False</c> 라 포커스가 <b>이 컨테이너 자신</b>에 머물므로, 링이
    ///   없으면 화면이 전혀 바뀌지 않는다.
    /// </remarks>
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary><see cref="OnValueChanged"/> 를 발생시킵니다.</summary>
    procedure DoValueChanged; virtual;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure Resize; override;

    {$REGION 'IDropdownContent'}
    procedure SetDropdownHost(const AHost: IDropdownHost);
    procedure PrepareDropdown(const AValue: string);
    function  DropdownPreferredHeight: Integer;
    {$ENDREGION}
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>키 하나를 넣습니다(버튼을 누른 것과 같습니다).</summary>
    /// <param name="AKey">누를 키.</param>
    procedure PressKey(AKey: TCalcKey);

    /// <summary>키를 본래 크기로 놓는 폭. 새로 만든 판의 폭이다.</summary>
    function  PreferredWidth: Integer;

    /// <summary>글자 하나를 단추를 누른 것처럼 넣습니다. <c>=</c> 과 Enter 는 드롭다운을 확정합니다.</summary>
    /// <returns>계산기가 아는 글자면 True.</returns>
    /// <remarks>포커스가 입력 칸에 남아 있는 드롭다운이 친 글자를 넘길 때 씁니다.</remarks>
    function  TypeKey(AChar: Char): Boolean;

    /// <summary>전부 지웁니다.</summary>
    procedure Clear;

    /// <summary>화면에 보이는 문자열.</summary>
    property DisplayText: string read GetDisplayText;

    /// <summary><see cref="Number"/> 가 셈한 결과인지. 치기만 한 수에 <c>=</c> 를 누르면 False 입니다.</summary>
    function  Calculated: Boolean;

    /// <summary>지금 값, 정확히.</summary>
    property Number: TDecimal read GetNumber write SetNumber;

    /// <summary><c>1200 + 10 % =</c> 을 1320 으로 셈할지. <c>TCalcEngine.PercentOfBase</c> 와 같습니다.</summary>
    property PercentOfBase: Boolean read GetPercentOfBase write SetPercentOfBase;
  published
    /// <summary>지금 값.</summary>
    property Value: Double read GetValue write SetValue;

    /// <summary>
    ///   값을 어떤 수로 다룰지. <c>cvkCurrency</c> 면 연산마다 소수 넷째 자리로 맞춰
    ///   <b>오차가 쌓이지 않습니다</b>.
    /// </summary>
    property ValueKind: TCalcValueKind read GetValueKind write SetValueKind default cvkFloat;

    /// <summary>값이 바뀌었을 때 발생합니다.</summary>
    property OnValueChanged: TNotifyEvent read FOnValueChanged write FOnValueChanged;
  end;

  /// <summary>
  ///   계산기가 달린 숫자 입력 칸. 드롭다운 단추를 누르면 계산기가 열린다.
  /// </summary>
  /// <example>
  ///   <code>
  ///   edtAmount.ValueKind := cvkCurrency;   // 금액 칸 — 오차가 쌓이지 않는다
  ///   edtAmount.Value := 12500;
  ///   </code>
  /// </example>
  /// <remarks>
  ///   주의: <b>드롭다운을 열지 않고 그냥 칠 수도 있다</b> — 계산기는 거들 뿐이고, 숫자 칸으로서
  ///   먼저 성립해야 한다. 계산기로만 넣게 하면 키보드로 빠르게 치는 사람이 느려진다.
  ///   <para>주의: 새 화면에는 <c>TNumberEdit</c>(<c>Vcl.NumberEdit</c>)를 쓴다. 같은 계산기가 달려 있고, 값이 정확하며,
  ///   빈 칸과 0 을 가르고, 치는 동안 천 단위 구분 기호가 붙는다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TCalcEdit = class(TDropdownEdit)
  private
    FCalculator: TCalculator;
    { 생성자가 계산기 크기에서 정한 드롭다운 크기 — 이 값이면 .dfm 에 쓰지 않는다. }
    FDefaultDropdownHeight: Integer;
    FDefaultDropdownWidth: Integer;
    FDecimalPlaces: Integer;
    FMax: Double;
    FMin: Double;
    FValueKind: TCalcValueKind;

    function  GetValue: Double;
    procedure SetDecimalPlaces(const AValue: Integer);
    procedure SetMax(const AValue: Double);
    procedure SetMin(const AValue: Double);
    procedure SetValue(const AValue: Double);
    procedure SetValueKind(const AValue: TCalcValueKind);
    function  IsDropdownHeightStored: Boolean;
    function  IsDropdownWidthStored: Boolean;

    /// <summary>지금 글자를 수로 읽고 범위·자릿수로 다듬어 다시 적는다.</summary>
    procedure NormalizeText;
  protected
    { 친 글이 이 칸에 담기는 수인지. 아니면 글을 그대로 두고 까닭을 ErrorText 에 적는다 }
    function  CheckTyped(ATell: Boolean): Boolean;
    procedure DoChange; override;
    procedure TextAssigned; override;
    /// <summary>True — 연 계산기로 셈하려고 연 것이다. 숫자를 그냥 치려면 열지 않는다.</summary>
    function  KeysGoToDropdown: Boolean; override;
    procedure DoExit; override;
    procedure KeyPress(var Key: Char); override;
  public
    /// <summary><see cref="Vcl.Base.Controls.TControl.KeyHints"/> 참조.</summary>
    procedure KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc); override;
    /// <summary>계산기의 값을 받습니다. 셈한 값은 <see cref="DecimalPlaces"/> 로 반올림합니다.</summary>
    procedure AcceptDropdownValue(const AValue: string); override;
    /// <summary>치던 것을 값으로 확정한다(OnExit 없이). <see cref="TControl.FinishEdit"/> 참조.</summary>
    function FinishEdit: Boolean; override;
    /// <summary><see cref="Vcl.Base.Controls.TControl.InputUnread"/> 참조.</summary>
    function InputUnread(out AReason: string): Boolean; override;
    function LeaveByKey: Boolean; override;
    function ValidateInput(out AError: string): Boolean; override;
    constructor Create(AOwner: TComponent); override;

    /// <summary>드롭다운에 얹힌 계산기 판.</summary>
    property Calculator: TCalculator read FCalculator;
  published
    /// <summary>소수점 이하 자릿수. <c>cvkCurrency</c> 에서는 4를 넘지 못합니다.</summary>
    property DecimalPlaces: Integer read FDecimalPlaces write SetDecimalPlaces default 2;

    /// <summary>허용 최댓값. <see cref="Min"/> 과 같으면 범위를 보지 않습니다.</summary>
    property Max: Double read FMax write SetMax;

    /// <summary>허용 최솟값.</summary>
    property Min: Double read FMin write SetMin;

    /// <summary>현재 값. <see cref="Min"/>~<see cref="Max"/> 로 보정해 담습니다.</summary>
    property Value: Double read GetValue write SetValue;

    /// <summary>
    ///   값을 어떤 수로 다룰지 — 계산기와 이 칸이 <b>같은 규칙</b>을 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>금액 칸이면 <c>cvkCurrency</c> 로 둔다.</b> 저장소 규칙이 「돈을 <c>Double</c> 로
    ///   계산하지 말 것」인데 계산기는 나눗셈을 하므로, 그 규칙을 지키는 길이 이 프로퍼티다 —
    ///   연산마다 소수 넷째 자리(<c>Currency</c> 의 정의값)로 맞춰 <b>먼지가 쌓이지 않는다</b>.
    ///   <para>주의: 대신 나눗셈이 그 자리에서 잘린다(1÷3 = 0.3333). 일반 수치 계산에는
    ///   <c>cvkFloat</c> 를 쓴다.</para>
    /// </remarks>
    property ValueKind: TCalcValueKind read FValueKind write SetValueKind default cvkFloat;
    /// <summary>드롭다운 높이. 기본은 계산기가 바라는 높이 — 그대로면 <c>.dfm</c> 에 쓰지 않는다.</summary>
    property DropdownHeight stored IsDropdownHeightStored nodefault;
    /// <summary>드롭다운 폭. 기본은 계산기 폭 — 그대로면 <c>.dfm</c> 에 쓰지 않는다.</summary>
    property DropdownWidth stored IsDropdownWidthStored nodefault;
  end deprecated 'TNumberEdit 를 쓰십시오';

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Lang,
  Vcl.Edit,
  Vcl.Themes;
{$ENDREGION}

const
  { 96DPI 기준 논리값 }
  KEY_W = 44;
  KEY_H = 32;
  KEY_GAP = 4;
  PAD = 8;
  DISPLAY_H = 30;

  KEY_COLS = 4;
  KEY_ROWS = 5;

  /// <summary>자판 배열 — 왼쪽 위부터 행 우선. <c>ckNone</c> 은 빈칸이다.</summary>
  KEY_LAYOUT: array[0..KEY_ROWS * KEY_COLS - 1] of TCalcKey = (
    ckClear,      ckClearEntry, ckBack,    ckDiv,
    ck7,          ck8,          ck9,       ckMul,
    ck4,          ck5,          ck6,       ckSub,
    ck1,          ck2,          ck3,       ckAdd,
    ckSign,       ck0,          ckDot,     ckEquals
  );

/// <summary>키의 화면 글자.</summary>
type
  { 판의 키 }
  TCalculatorKey = class(TButton)
  protected
    function ContentPadding: TRect; override;
  end;

function KeyCaption(AKey: TCalcKey): string;
begin
  case AKey of
    ck0..ck9:
      Result := IntToStr(Ord(AKey) - Ord(ck0));

    ckDot:
      Result := System.SysUtils.FormatSettings.DecimalSeparator;

    ckAdd:
      Result := '+';

    ckSub:
      Result := '−';

    ckMul:
      Result := '×';

    ckDiv:
      Result := '÷';

    ckEquals:
      Result := '=';

    ckClear:
      Result := 'C';

    ckClearEntry:
      Result := 'CE';

    ckSign:
      Result := '±';

    ckPercent:
      Result := '%';

    ckBack:
      Result := '⌫';
  else
    Result := '';
  end;
end;

{$REGION 'TCalculator'}
procedure TCalculator.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  inherited DoPaintD2D(ACanvas);

  { 패널을 그린 뒤 같은 프레임에 얹는다 — 컨테이너 자신이 포커스를 갖는 컨트롤이라
    여기 말고는 표시할 자리가 없다(선언부 주석 참조). }
  if not (Focused and Enabled) then
  begin
    Exit;
  end;

  ACanvas.DrawRect(ClientRect, Theme('border.focus'), 1.0, Sc(1.5));
end;

function TCalculatorKey.ContentPadding: TRect;
begin
  { 글자 하나둘이 좁은 키를 채운다. 대화상자 단추의 여백을 두면 CE 가 들어가지 않는다. }
  Result := TRect.Empty;
end;

constructor TCalculator.Create(AOwner: TComponent);
begin
  inherited;

  FEngine := TCalcEngine.Create;

  { 키보드를 받아야 한다 — 드롭다운으로 열렸을 때 손이 자판에 있다. }
  TabStop := True;

  Width := PreferredWidth;
  Height := DropdownPreferredHeight;
end;

destructor TCalculator.Destroy;
begin
  { 주의: 호스트 참조를 먼저 끊는다 — 드롭다운이 살아 있는 채로 내용이 사라지면
    닫히면서 죽은 인터페이스를 부른다. }
  FHost := nil;
  FreeAndNil(FEngine);

  inherited;
end;

function TCalculator.AddKey(const ACaption: string; AKey: TCalcKey): TButton;
begin
  Result := TCalculatorKey.Create(Self);
  Result.Parent := Self;              { 주의: Parent 먼저 — 핸들이 있어야 배치가 선다 }
  Result.Caption := ACaption;
  Result.Tag := Ord(AKey);
  Result.OnClick := KeyClick;

  { 주의: 버튼이 포커스를 가져가면 자판 입력이 판으로 오지 않는다 — 눌러도 포커스는 판에 둔다. }
  Result.TabStop := False;

  FButtons := FButtons + [Result];
end;

procedure TCalculator.BuildKeys;
begin
  if FDisplay <> nil then
  begin
    Exit;
  end;

  FDisplay := TLabel.Create(Self);
  FDisplay.Parent := Self;
  FDisplay.AutoSize := False;
  FDisplay.Alignment := taRightJustify;

  for var I := Low(KEY_LAYOUT) to High(KEY_LAYOUT) do
  begin
    if KEY_LAYOUT[I] = ckNone then
    begin
      Continue;
    end;

    AddKey(KeyCaption(KEY_LAYOUT[I]), KEY_LAYOUT[I]);
  end;

  SyncDisplay;
end;

procedure TCalculator.Clear;
begin
  FEngine.Reset;
  SyncDisplay;
  DoValueChanged;
end;

procedure TCalculator.CreateWnd;
begin
  inherited;

  { 핸들이 생긴 뒤에 만든다 — 버튼이 Parent 를 요구한다. }
  BuildKeys;
  Resize;
end;

procedure TCalculator.DoValueChanged;
begin
  if Assigned(FOnValueChanged) then
  begin
    FOnValueChanged(Self);
  end;
end;

function TCalculator.PreferredWidth: Integer;
begin
  Result := ScaleValue(PAD * 2 + KEY_COLS * KEY_W + (KEY_COLS - 1) * KEY_GAP);
end;

function TCalculator.DropdownPreferredHeight: Integer;
begin
  Result := ScaleValue(PAD * 2 + DISPLAY_H + KEY_GAP + KEY_ROWS * KEY_H + (KEY_ROWS - 1) * KEY_GAP);
end;

function TCalculator.GetDisplayText: string;
begin
  Result := FEngine.Display;
end;

function TCalculator.Calculated: Boolean;
begin
  Result := FEngine.Calculated;
end;

function TCalculator.GetNumber: TDecimal;
begin
  Result := FEngine.Number;
end;

function TCalculator.GetPercentOfBase: Boolean;
begin
  Result := FEngine.PercentOfBase;
end;

function TCalculator.GetValue: Double;
begin
  Result := FEngine.Value;
end;

function TCalculator.GetValueKind: TCalcValueKind;
begin
  Result := FEngine.ValueKind;
end;

procedure TCalculator.KeyClick(ASender: TObject);
begin
  { 주의: 캡션이 아니라 <b>Tag</b> 로 판별한다 — 캡션은 소수점 기호처럼 지역 설정에 따라
    달라지고, 번역되면 비교가 조용히 깨진다. }
  PressKey(TCalcKey((ASender as TButton).Tag));
end;

procedure TCalculator.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 칸에 포커스가 남아 있을 때와 같은 키 }
  if (Key = VK_DELETE) and (Shift = []) then
  begin
    PressKey(ckClearEntry);
    Key := 0;
  end
  else
  if (Key = VK_F4) and (Shift = []) and Assigned(FHost) then
  begin
    FHost.CloseDropdown;
    Key := 0;
  end;

  if Key <> 0 then
  begin
    inherited;
  end;
end;

procedure TCalculator.KeyPress(var Key: Char);
begin
  { '=' 과 Enter 는 단추와 같이 값을 넘긴다 — 작은 폼에서는 계산기가 제 창으로 떠 포커스가 여기 온다 }
  if TypeKey(Key) then
  begin
    { 계산기가 먹은 글자는 위로 올리지 않는다. }
    Key := #0;

    Exit;
  end;

  inherited;
end;

procedure TCalculator.PrepareDropdown(const AValue: string);
begin
  { 열릴 때 에디트의 값을 이어받는다 — 다시 치게 하지 않는다. }
  FEngine.Number := AValue.ToDecimal(TDecimal.Zero);
  SyncDisplay;
end;

procedure TCalculator.PressKey(AKey: TCalcKey);
begin
  FEngine.Press(AKey);
  SyncDisplay;
  DoValueChanged;

  { '=' 은 값을 확정한다 — 드롭다운으로 열려 있으면 그 자리에서 닫고 넘긴다. }
  if (AKey = ckEquals) and (not FEngine.HasError) and Assigned(FHost) then
  begin
    FHost.AcceptDropdownValue(FEngine.Display);
  end;
end;

procedure TCalculator.Resize;
begin
  inherited;

  if FDisplay = nil then
  begin
    Exit;
  end;

  var LPad := ScaleValue(PAD);
  var LGap := ScaleValue(KEY_GAP);
  var LDispH := ScaleValue(DISPLAY_H);

  FDisplay.SetBounds(LPad, LPad, System.Math.Max(0, ClientWidth - LPad * 2), LDispH);

  { 남은 자리를 격자로 나눈다 — 고정 px 로 박으면 폼에 얹어 늘렸을 때 따라오지 않는다. }
  var LGridTop := LPad + LDispH + LGap;
  var LGridW := System.Math.Max(0, ClientWidth - LPad * 2);
  var LGridH := System.Math.Max(0, ClientHeight - LGridTop - LPad);

  var LKeyW := (LGridW - (KEY_COLS - 1) * LGap) div KEY_COLS;
  var LKeyH := (LGridH - (KEY_ROWS - 1) * LGap) div KEY_ROWS;

  for var I := 0 to High(FButtons) do
  begin
    var LRow := I div KEY_COLS;
    var LCol := I mod KEY_COLS;

    FButtons[I].SetBounds(LPad + LCol * (LKeyW + LGap), LGridTop + LRow * (LKeyH + LGap),
      LKeyW, LKeyH);
  end;
end;

procedure TCalculator.SetDropdownHost(const AHost: IDropdownHost);
begin
  FHost := AHost;
end;

procedure TCalculator.SetNumber(const AValue: TDecimal);
begin
  FEngine.Number := AValue;
  SyncDisplay;
end;

procedure TCalculator.SetPercentOfBase(AValue: Boolean);
begin
  FEngine.PercentOfBase := AValue;
end;

function TCalculator.TypeKey(AChar: Char): Boolean;
begin
  if (AChar = '=') or (AChar = #13) then
  begin
    PressKey(ckEquals);

    Exit(True);
  end;

  Result := FEngine.PressChar(AChar);
  if Result then
  begin
    SyncDisplay;
    DoValueChanged;
  end;
end;

procedure TCalculator.SetValue(const AValue: Double);
begin
  FEngine.Value := AValue;
  SyncDisplay;
end;

procedure TCalculator.SetValueKind(const AValue: TCalcValueKind);
begin
  FEngine.ValueKind := AValue;
  SyncDisplay;
end;

procedure TCalculator.SyncDisplay;
begin
  if FDisplay = nil then
  begin
    Exit;
  end;

  FDisplay.Caption := FEngine.Display;

  { 오류는 색으로도 알린다 — 글자만으로는 눈에 안 들어온다. }
  if FEngine.HasError then
  begin
    FDisplay.Font.Color := Theme('status.danger');
  end
  else
  begin
    FDisplay.Font.Color := Theme('text');
  end;
end;
{$ENDREGION}

{$REGION 'TCalcEdit'}
constructor TCalcEdit.Create(AOwner: TComponent);
begin
  inherited;

  FDecimalPlaces := 2;

  FCalculator := TCalculator.Create(Self);
  FCalculator.Visible := False;      { 드롭다운이 띄우기 전까지는 보이지 않는다 }
  DropdownControl := FCalculator;
  DropdownHeight := FCalculator.DropdownPreferredHeight;
  DropdownWidth := FCalculator.Width;
  FDefaultDropdownHeight := DropdownHeight;
  FDefaultDropdownWidth := DropdownWidth;
end;

function TCalcEdit.IsDropdownHeightStored: Boolean;
begin
  Result := (csAncestor in ComponentState) or (DropdownHeight <> FDefaultDropdownHeight);
end;

function TCalcEdit.IsDropdownWidthStored: Boolean;
begin
  Result := (csAncestor in ComponentState) or (DropdownWidth <> FDefaultDropdownWidth);
end;

function TCalcEdit.CheckTyped(ATell: Boolean): Boolean;
begin
  Result := True;
  if (Text = '') or (Text = '-') then
  begin
    Exit;
  end;

  var LValue: TDecimal;
  var LError: string;
  Result := ReadTypedNumber(Text, FDecimalPlaces, LValue, LError);
  if not Result then
  begin
    SetRuleError(LError);
    if ATell then
    begin
      TellReason(LError);
    end;
  end;
end;

procedure TCalcEdit.DoChange;
begin
  ClearRuleError;

  inherited;
end;

procedure TCalcEdit.TextAssigned;
begin
  ClearRuleError;

  inherited;
end;

procedure TCalcEdit.AcceptDropdownValue(const AValue: string);
begin
  inherited;

  { 치기만 한 수는 칸에 친 수와 같다 — 반올림하지 않고 떠날 때 본다 }
  if FCalculator.Calculated then
  begin
    NormalizeText;
    SelectAll;
  end;
end;

function TCalcEdit.LeaveByKey: Boolean;
begin
  Result := inherited LeaveByKey and CheckTyped(True);
end;

function TCalcEdit.FinishEdit: Boolean;
begin
  if not CheckTyped(True) then
  begin
    Exit(False);
  end;

  NormalizeText;
  Result := inherited FinishEdit;
end;

function TCalcEdit.ValidateInput(out AError: string): Boolean;
begin
  if not CheckTyped(False) then
  begin
    var LName := ValidationDisplayName;
    AError := if LName = '' then RuleError else LName + ': ' + RuleError;

    Exit(False);
  end;

  Result := inherited ValidateInput(AError);
end;

procedure TCalcEdit.KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc);
begin
  if not ReadOnly then
  begin
    AAdd(VK_F4, SLangDef('fieldkey.calculator', '계산기'));
  end;
end;

function TCalcEdit.KeysGoToDropdown: Boolean;
begin
  Result := True;
end;

function TCalcEdit.InputUnread(out AReason: string): Boolean;
begin
  Result := not IsReadOnly and not CheckTyped(False);
  AReason := if Result then RuleError else '';
end;

procedure TCalcEdit.DoExit;
begin
  if CheckTyped(False) then
  begin
    NormalizeText;
  end;

  inherited;
end;

function TCalcEdit.GetValue: Double;
begin
  var LValue: TDecimal;
  var LError: string;
  if not ReadTypedNumber(Text, MaxInt, LValue, LError) or not LValue.TryToDouble(Result) then
  begin
    Result := 0;
  end;
end;

procedure TCalcEdit.KeyPress(var Key: Char);
begin
  { 숫자 사이에 뜻이 있는 기호는 받는다 — 버리면 1234,5 가 12345 가 된다. 수가 아니면 떠날 때 알린다. }
  if (Key >= #32) and not CharInSet(Key, ['0'..'9', '-', '+', '*', '/', ',', '.']) and
     (Key <> System.SysUtils.FormatSettings.DecimalSeparator) and
     (Key <> System.SysUtils.FormatSettings.ThousandSeparator) then
  begin
    Key := #0;

    Exit;
  end;

  inherited;
end;

procedure TCalcEdit.NormalizeText;
begin
  if Text = '' then
  begin
    Exit;
  end;

  var LValue := GetValue;

  { Min = Max 면 범위를 보지 않는다 — 둘 다 0 인 기본 상태에서 값이 0 으로 묶이면 안 된다. }
  if not SameValue(FMin, FMax) then
  begin
    LValue := EnsureRange(LValue, FMin, FMax);
  end;

  var LAmount: Currency;
  if (FValueKind = cvkCurrency) and TryFloatToCurr(LValue, LAmount) then
  begin
    LValue := CurrToFloat(LAmount);
  end;

  Text := System.SysUtils.Format('%.*f', [FDecimalPlaces, LValue]);
end;

procedure TCalcEdit.SetDecimalPlaces(const AValue: Integer);
begin
  var LValue := EnsureRange(AValue, 0, 15);

  { 주의: 통화는 소수 넷째 자리가 정의값이다 — 그보다 많이 보여 주면 없는 정밀도를 약속한다. }
  if FValueKind = cvkCurrency then
  begin
    LValue := System.Math.Min(LValue, 4);
  end;

  if FDecimalPlaces = LValue then
  begin
    Exit;
  end;

  FDecimalPlaces := LValue;
  NormalizeText;
end;

procedure TCalcEdit.SetMax(const AValue: Double);
begin
  FMax := AValue;
  NormalizeText;
end;

procedure TCalcEdit.SetMin(const AValue: Double);
begin
  FMin := AValue;
  NormalizeText;
end;

procedure TCalcEdit.SetValue(const AValue: Double);
begin
  Text := System.SysUtils.Format('%.*f', [FDecimalPlaces, AValue]);
  NormalizeText;
end;

procedure TCalcEdit.SetValueKind(const AValue: TCalcValueKind);
begin
  if FValueKind = AValue then
  begin
    Exit;
  end;

  FValueKind := AValue;

  { 계산기와 <b>같은 규칙</b>을 쓴다 — 갈라지면 드롭다운에서 넣은 값과 칸의 값이 달라진다. }
  if Assigned(FCalculator) then
  begin
    FCalculator.ValueKind := AValue;
  end;

  if FValueKind = cvkCurrency then
  begin
    SetDecimalPlaces(FDecimalPlaces);   { 4 를 넘으면 여기서 잘린다 }
  end;

  NormalizeText;
end;
{$ENDREGION}

end.
