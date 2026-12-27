/// <summary>
///   PIN 하나를 묻는 다이얼로그. 마지막 자리를 치면 저절로 확인하고, 틀리면 칸을 비우고 창을 흔듭니다.
/// </summary>
unit Vcl.PinDialog;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Labels,
  Vcl.OtpInput,
  Vcl.Buttons,
  Vcl.DialogFooter,
  Vcl.Timers,
  Vcl.Forms;
{$ENDREGION}

type
  /// <summary>PIN 을 확인합니다. 맞으면 빈 글, 틀리면 보여 줄 오류 글을 돌려줍니다.</summary>
  TPinCheckFunc = reference to function(const APin: string): string;

  /// <summary>입력을 막을 남은 초. 0 이하면 막지 않습니다.</summary>
  TPinBlockFunc = reference to function: Integer;

  /// <summary>
  ///   <see cref="TPinDialog.Execute"/> 에 한 번에 넘기는 설정. 채우지 않은 것은 <c>TPinDialog</c> 의 기본값입니다.
  /// </summary>
  TPinRequest = record
    Caption: string;
    Heading: string;
    PinLabel: string;
    Note: string;
    ErrorText: string;
    OptionCaption: string;
    Digits: Integer;
    CharKind: TPinCharKind;
    CaseSensitive: Boolean;
    ExcludeLookalikes: Boolean;
    OnCheck: TPinCheckFunc;
    OnBlockSeconds: TPinBlockFunc;
  end;

  /// <summary>
  ///   PIN 입력 다이얼로그. <c>ShowModal</c> 은 통과하면 <c>mrOk</c>, 왼쪽 선택 단추면 <c>mrNo</c>, 취소와 Esc 면
  ///   <c>mrCancel</c> 을 돌려줍니다.
  /// </summary>
  /// <remarks>
  ///   확인 단추는 없습니다. 자리가 덜 찬 채 Enter 를 눌러도 아무 일도 하지 않습니다.
  ///   PIN 은 이 창이 해제될 때까지만 메모리에 있고 어디에도 저장하지 않습니다.
  /// </remarks>
  /// <example>
  ///   <code>
  ///   var Dialog := autofree TPinDialog.Create(nil);
  ///   Dialog.Caption := '장부 열기';
  ///   Dialog.OnCheck := function(const APin: string): string
  ///     begin
  ///       Result := if Store.Unlock(APin) then '' else 'PIN이 맞지 않습니다';
  ///     end;
  ///   if Dialog.ShowModal = mrOk then ...
  ///   </code>
  /// </example>
  TPinDialog = class(TReadyDialog)
  private
    FLblHeading: TLabel;
    FLblPin: TLabel;
    FLblError: TLabel;
    FLblNote: TLabel;
    FPinInput: TOtpInput;
    FFooter: TDialogFooter;
    FBtnOption: TButton;
    FBlockTimer: TTimer;
    FBlockText: string;
    FBlockedUntil: UInt64;
    { 직전에 잡은 본문 높이. }
    FArrangedHeight: Integer;
    FOnBlockSeconds: TPinBlockFunc;
    FOnCheck: TPinCheckFunc;
    FPin: string;
    { 보이기 전에 정한 오류 글 — 창이 뜬 뒤 흔든다. }
    FShakeAtStart: Boolean;

    procedure Arrange;
    procedure AskBlock;
    procedure DoPinChange(ASender: TObject);
    procedure DoPinComplete(ASender: TObject);
    procedure DoFooterClick(AButton: TDialogButton);
    procedure DoOptionClick(ASender: TObject);
    procedure DoBlockTimer(ASender: TObject);
    function  GetBlocked: Boolean;
    function  GetCaseSensitive: Boolean;
    function  GetCharKind: TPinCharKind;
    function  GetDigits: Integer;
    function  GetErrorText: string;
    function  GetExcludeLookalikes: Boolean;
    function  GetHeading: string;
    function  GetNote: string;
    function  GetOptionCaption: string;
    function  GetPasswordChar: Char;
    function  GetPinLabel: string;
    procedure SetCaseSensitive(AValue: Boolean);
    procedure SetCharKind(AValue: TPinCharKind);
    procedure SetDigits(AValue: Integer);
    procedure SetErrorText(const AValue: string);
    procedure SetExcludeLookalikes(AValue: Boolean);
    procedure SetHeading(const AValue: string);
    procedure SetNote(const AValue: string);
    procedure SetOptionCaption(const AValue: string);
    procedure SetPasswordChar(AValue: Char);
    procedure SetPinLabel(const AValue: string);
    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
  protected
    procedure CreateControls; override;
    procedure DoStartUp; override;
    procedure InitializeNewForm; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>PIN 하나를 묻습니다.</summary>
    /// <param name="APin">통과한 PIN. 결과가 <c>mrOk</c> 가 아니면 빈 글입니다.</param>
    /// <param name="ACheck">확인하는 함수. nil 이면 자리가 다 차는 대로 통과합니다.</param>
    /// <returns><c>mrOk</c> 또는 <c>mrCancel</c>.</returns>
    class function Execute(const ACaption, APinLabel: string; out APin: string; const ACheck: TPinCheckFunc = nil;
      const ANote: string = ''): TModalResult; overload; static;
    /// <summary>설정을 레코드로 받아 PIN 하나를 묻습니다.</summary>
    /// <param name="APin">통과한 PIN. 결과가 <c>mrOk</c> 가 아니면 빈 글입니다.</param>
    /// <returns><c>mrOk</c>, <c>mrNo</c>(선택 단추), <c>mrCancel</c>.</returns>
    class function Execute(const ARequest: TPinRequest; out APin: string): TModalResult; overload; static;

    /// <summary>칸을 비우고 오류 글을 보이며 창을 흔듭니다.</summary>
    procedure ShowError(const AText: string);
    /// <summary>
    ///   <paramref name="ASeconds"/> 초 동안 입력을 막고 남은 초를 보입니다. 취소와 선택 단추는 쓸 수 있습니다. 0 이면 풉니다.
    /// </summary>
    procedure Block(ASeconds: Integer);

    /// <summary>입력을 막고 있는가(<see cref="Block"/>).</summary>
    property Blocked: Boolean read GetBlocked;
    /// <summary>맨 위의 글(예: 파일 이름). 비면 자리를 차지하지 않습니다.</summary>
    property Heading: string read GetHeading write SetHeading;
    /// <summary>칸 위의 이름표. 비면 자리를 차지하지 않습니다.</summary>
    property PinLabel: string read GetPinLabel write SetPinLabel;
    /// <summary>맨 아래의 참고 글. 비면 자리를 차지하지 않습니다.</summary>
    property Note: string read GetNote write SetNote;
    /// <summary>
    ///   오류 글. 보이기 전에 정하면 열자마자 그 글을 보이고 흔듭니다. 다시 치기 시작하면 지워집니다.
    /// </summary>
    property ErrorText: string read GetErrorText write SetErrorText;
    /// <summary>막는 동안 보이는 글. <c>%d</c> 는 남은 초입니다.</summary>
    property BlockText: string read FBlockText write FBlockText;
    /// <summary>왼쪽 아래 선택 단추의 글(누르면 <c>mrNo</c>). 비면(기본) 단추가 없습니다.</summary>
    property OptionCaption: string read GetOptionCaption write SetOptionCaption;
    /// <summary>자릿수(기본 6).</summary>
    property Digits: Integer read GetDigits write SetDigits;
    /// <summary>받을 문자(기본 숫자만).</summary>
    property CharKind: TPinCharKind read GetCharKind write SetCharKind;
    /// <summary>대문자와 소문자를 구별하는가. 기본 False — 대문자로 바꿔 받습니다.</summary>
    property CaseSensitive: Boolean read GetCaseSensitive write SetCaseSensitive;
    /// <summary>서로 헷갈리는 0 O 1 I L 을 받지 않는가. 숫자만 받을 때는 무시합니다.</summary>
    property ExcludeLookalikes: Boolean read GetExcludeLookalikes write SetExcludeLookalikes;
    /// <summary>가림 글자(기본 ●). #0 이면 글자를 그대로 보입니다.</summary>
    property PasswordChar: Char read GetPasswordChar write SetPasswordChar;
    /// <summary>자리가 다 차면 불립니다. 없으면 바로 통과합니다.</summary>
    property OnCheck: TPinCheckFunc read FOnCheck write FOnCheck;
    /// <summary>
    ///   창이 뜰 때와 틀릴 때마다 물어보는 남은 초 — 0 보다 크면 그만큼 막습니다(<see cref="Block"/>).
    /// </summary>
    property OnBlockSeconds: TPinBlockFunc read FOnBlockSeconds write FOnBlockSeconds;
    /// <summary>통과한 PIN. 통과하지 않았으면 빈 글입니다.</summary>
    property Pin: string read FPin;
  end;

resourcestring
  SPinDialogTitle = 'PIN 입력';
  SPinDialogBlocked = '%d초 뒤에 다시 입력할 수 있습니다';

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Lang,
  Vcl.Direct2D,
  Vcl.Themes;
{$ENDREGION}

const
  DLG_WIDTH = 400;
  MARGIN = 16;
  ROW_HEIGHT = 18;
  ROW_GAP = 8;
  FOOTER_GAP = 16;
  MASK_CHAR = Char($25CF);

{ 글자를 메모리에서 지운다 — 다른 문자열이 함께 쥔 사본은 그쪽의 것이다. }
procedure WipeText(var AText: string);
begin
  if AText <> '' then
  begin
    UniqueString(AText);
    FillChar(AText[1], Length(AText) * SizeOf(Char), 0);
  end;
  AText := '';
end;

{$REGION 'TPinDialog'}

class function TPinDialog.Execute(const ACaption, APinLabel: string; out APin: string; const ACheck: TPinCheckFunc;
  const ANote: string): TModalResult;
begin
  var LRequest := Default(TPinRequest);
  LRequest.Caption := ACaption;
  LRequest.PinLabel := APinLabel;
  LRequest.Note := ANote;
  LRequest.OnCheck := ACheck;
  Result := Execute(LRequest, APin);
end;

class function TPinDialog.Execute(const ARequest: TPinRequest; out APin: string): TModalResult;
begin
  APin := '';
  var LDialog := TPinDialog.Create(Application);
  try
    if ARequest.Caption <> '' then
      LDialog.SetTitle(ARequest.Caption);
    LDialog.Heading := ARequest.Heading;
    LDialog.PinLabel := ARequest.PinLabel;
    LDialog.Note := ARequest.Note;
    LDialog.OptionCaption := ARequest.OptionCaption;
    if ARequest.Digits > 0 then
      LDialog.Digits := ARequest.Digits;
    LDialog.CharKind := ARequest.CharKind;
    LDialog.CaseSensitive := ARequest.CaseSensitive;
    LDialog.ExcludeLookalikes := ARequest.ExcludeLookalikes;
    LDialog.OnCheck := ARequest.OnCheck;
    LDialog.OnBlockSeconds := ARequest.OnBlockSeconds;
    LDialog.ErrorText := ARequest.ErrorText;

    Result := LDialog.ShowModal;
    if Result = mrOk then
      APin := LDialog.Pin;
  finally
    LDialog.Free;
  end;
end;

constructor TPinDialog.Create(AOwner: TComponent);
begin
  { 폼 파일이 없는 창이다. }
  inherited CreateNew(AOwner);
end;

destructor TPinDialog.Destroy;
begin
  WipeText(FPin);
  inherited;
end;

procedure TPinDialog.InitializeNewForm;
begin
  inherited;
  ContentPadding := 0;
end;

procedure TPinDialog.CreateControls;

  function NewLabel: TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := ContentPanel;
    Result.AutoSize := False;
    Result.WordWrap := True;
    Result.Alignment := taCenter;
  end;

begin
  SetTitle(SRes(@SPinDialogTitle));
  FBlockText := SRes(@SPinDialogBlocked);

  FFooter := TDialogFooter.Create(ContentPanel, [dbCancel]);
  FFooter.OnClick := DoFooterClick;
  { 주의: 바닥 줄은 취소를 기본 단추로 둔다 — 그대로면 자리가 덜 찬 채 누른 Enter 가 취소가 된다. }
  FFooter.BtnCancel.Default := False;
  FBtnOption := FFooter.AddLeftButton('', DoOptionClick);
  FBtnOption.Visible := False;

  FLblHeading := NewLabel;
  FLblPin := NewLabel;
  FPinInput := TOtpInput.Create(Self);
  FPinInput.Parent := ContentPanel;
  FPinInput.PasswordChar := MASK_CHAR;
  FPinInput.OnChange := DoPinChange;
  FPinInput.OnComplete := DoPinComplete;
  FPinInput.TabOrder := 0;
  FLblError := NewLabel;
  FLblError.TextColor := Theme('status.danger');
  FLblNote := NewLabel;
  FLblNote.TextColor := Theme('text.secondary');

  FBlockTimer := TTimer.Create(Self);
  FBlockTimer.Enabled := False;
  FBlockTimer.Interval := 200;
  FBlockTimer.OnTimer := DoBlockTimer;

  Arrange;
end;

procedure TPinDialog.Arrange;
begin
  ClientWidth := Max(Sc(DLG_WIDTH), FPinInput.Width + Sc(MARGIN) * 2);
  var LWidth := ContentPanel.ClientWidth;
  var LInner := LWidth - Sc(MARGIN) * 2;
  var LTop := Sc(MARGIN);

  { 글이 없는 줄은 자리를 차지하지 않는다. 긴 글은 접히는 줄 수만큼 높다. }
  var LPlace := procedure(ALabel: TLabel; AAlways: Boolean)
    begin
      ALabel.Visible := AAlways or (ALabel.Caption <> '');
      if not ALabel.Visible then
        Exit;
      var LLines := Max(1, Ceil(D2DMeasureTextWidth(ALabel.Font, ALabel.Caption, CurrentPPI) * 1.1 / LInner));
      ALabel.SetBounds(Sc(MARGIN), LTop, LInner, Sc(ROW_HEIGHT) * LLines);
      Inc(LTop, ALabel.Height + Sc(ROW_GAP));
    end;

  LPlace(FLblHeading, False);
  LPlace(FLblPin, False);
  FPinInput.SetBounds((LWidth - FPinInput.Width) div 2, LTop, FPinInput.Width, FPinInput.Height);
  Inc(LTop, FPinInput.Height + Sc(ROW_GAP));
  { 오류 줄은 늘 비워 둔다 — 틀렸을 때 창의 크기가 바뀌면 흔들림과 겹쳐 튄다. }
  LPlace(FLblError, True);
  LPlace(FLblNote, False);

  { 주의: 바뀐 만큼만 더한다 — 창이 뜨면 높이에 제목 줄이 들어가, 본문 높이를 그대로 넣으면 단추 줄이 글을 덮는다. }
  var LHeight := LTop - Sc(ROW_GAP) + Sc(FOOTER_GAP) + FFooter.Height;
  if FArrangedHeight = 0 then
    ClientHeight := LHeight
  else if LHeight <> FArrangedHeight then
    Height := Height + LHeight - FArrangedHeight;
  FArrangedHeight := LHeight;
end;

procedure TPinDialog.DoStartUp;
begin
  inherited;

  AskBlock;
  if FPinInput.Enabled and FPinInput.CanFocus then
    FPinInput.SetFocus
  else if FFooter.BtnCancel.CanFocus then
    FFooter.BtnCancel.SetFocus;
  if FShakeAtStart then
  begin
    FShakeAtStart := False;
    ShakeForm(Self);
  end;
end;

procedure TPinDialog.CMDialogKey(var AMsg: TCMDialogKey);
begin
  { 자리가 덜 찼을 때의 Enter 는 아무 일도 하지 않는다 — 단추에 포커스가 있을 때만 그 단추의 것이다. 막힌 동안은
    포커스가 저절로 단추로 가 있으므로 단추에서도 받지 않는다. }
  if (AMsg.CharCode = VK_RETURN) and (Blocked or not (ActiveControl is TCustomButton)) then
  begin
    AMsg.Result := 1;
    Exit;
  end;

  inherited;
end;

procedure TPinDialog.DoPinChange(ASender: TObject);
begin
  { 다시 치기 시작하면 앞의 오류를 거둔다. }
  if (FPinInput.Text <> '') and FPinInput.ShowError then
  begin
    FPinInput.ShowError := False;
    FLblError.Caption := '';
  end;
end;

procedure TPinDialog.DoPinComplete(ASender: TObject);
begin
  var LPin := FPinInput.Text;
  var LProblem := '';
  try
    if Assigned(FOnCheck) then
      LProblem := FOnCheck(LPin);
  except
    { 칸이 찬 채로 남으면 다시 확인할 길이 없다. }
    FPinInput.Text := '';
    raise;
  end;

  if LProblem = '' then
  begin
    FPin := LPin;
    ModalResult := mrOk;
  end
  else
  begin
    AskBlock;
    ShowError(LProblem);
  end;
end;

procedure TPinDialog.AskBlock;
begin
  if Blocked or not Assigned(FOnBlockSeconds) then
    Exit;

  var LSeconds := FOnBlockSeconds();
  if LSeconds > 0 then
    Block(LSeconds);
end;

procedure TPinDialog.ShowError(const AText: string);
begin
  FPinInput.Text := '';
  FPinInput.ShowError := True;

  { 확인하는 쪽이 막기까지 했으면 남은 초를 알리는 글이 먼저다. }
  if not Blocked then
  begin
    FLblError.Caption := AText;
    Arrange;
  end;

  if Visible then
    ShakeForm(Self)
  else
    FShakeAtStart := True;
end;

procedure TPinDialog.Block(ASeconds: Integer);
begin
  if ASeconds <= 0 then
  begin
    FBlockedUntil := 0;
    FBlockTimer.Enabled := False;
    FLblError.Caption := '';
    FPinInput.ShowError := False;
    FPinInput.Enabled := True;
    if Visible and FPinInput.CanFocus then
      FPinInput.SetFocus;
    Exit;
  end;

  FBlockedUntil := GetTickCount64 + UInt64(ASeconds) * 1000;
  FPinInput.Text := '';
  FPinInput.Enabled := False;
  if Visible and FFooter.BtnCancel.CanFocus then
    FFooter.BtnCancel.SetFocus;
  FBlockTimer.Enabled := True;
  DoBlockTimer(nil);
  Arrange;
end;

procedure TPinDialog.DoBlockTimer(ASender: TObject);
begin
  var LNow := GetTickCount64;
  if LNow >= FBlockedUntil then
  begin
    Block(0);
    Exit;
  end;

  var LText := Format(FBlockText, [Integer((FBlockedUntil - LNow + 999) div 1000)]);
  if FLblError.Caption <> LText then
    FLblError.Caption := LText;
end;

procedure TPinDialog.DoFooterClick(AButton: TDialogButton);
begin
  ModalResult := mrCancel;
end;

procedure TPinDialog.DoOptionClick(ASender: TObject);
begin
  ModalResult := mrNo;
end;

function TPinDialog.GetBlocked: Boolean;
begin
  Result := FBlockedUntil <> 0;
end;

function TPinDialog.GetCaseSensitive: Boolean;
begin
  Result := FPinInput.CaseSensitive;
end;

function TPinDialog.GetCharKind: TPinCharKind;
begin
  Result := FPinInput.CharKind;
end;

function TPinDialog.GetExcludeLookalikes: Boolean;
begin
  Result := FPinInput.ExcludeLookalikes;
end;

function TPinDialog.GetDigits: Integer;
begin
  Result := FPinInput.Digits;
end;

function TPinDialog.GetErrorText: string;
begin
  Result := FLblError.Caption;
end;

function TPinDialog.GetHeading: string;
begin
  Result := FLblHeading.Caption;
end;

function TPinDialog.GetNote: string;
begin
  Result := FLblNote.Caption;
end;

function TPinDialog.GetOptionCaption: string;
begin
  Result := FBtnOption.Caption;
end;

function TPinDialog.GetPasswordChar: Char;
begin
  Result := FPinInput.PasswordChar;
end;

function TPinDialog.GetPinLabel: string;
begin
  Result := FLblPin.Caption;
end;

procedure TPinDialog.SetCaseSensitive(AValue: Boolean);
begin
  FPinInput.CaseSensitive := AValue;
end;

procedure TPinDialog.SetCharKind(AValue: TPinCharKind);
begin
  FPinInput.CharKind := AValue;
end;

procedure TPinDialog.SetExcludeLookalikes(AValue: Boolean);
begin
  FPinInput.ExcludeLookalikes := AValue;
end;

procedure TPinDialog.SetDigits(AValue: Integer);
begin
  FPinInput.Digits := AValue;
  Arrange;
end;

procedure TPinDialog.SetErrorText(const AValue: string);
begin
  if AValue <> '' then
    ShowError(AValue)
  else if not Blocked then
  begin
    FLblError.Caption := '';
    FPinInput.ShowError := False;
    FShakeAtStart := False;
  end;
end;

procedure TPinDialog.SetHeading(const AValue: string);
begin
  FLblHeading.Caption := AValue;
  Arrange;
end;

procedure TPinDialog.SetNote(const AValue: string);
begin
  FLblNote.Caption := AValue;
  Arrange;
end;

procedure TPinDialog.SetOptionCaption(const AValue: string);
begin
  FBtnOption.Caption := AValue;
  FBtnOption.Visible := AValue <> '';
  FFooter.Relayout;
end;

procedure TPinDialog.SetPasswordChar(AValue: Char);
begin
  FPinInput.PasswordChar := AValue;
end;

procedure TPinDialog.SetPinLabel(const AValue: string);
begin
  FLblPin.Caption := AValue;
  Arrange;
end;

{$ENDREGION}

var
  PinDialogResStrings: array[0..1] of TResStringItem;

initialization
  PinDialogResStrings[0].Res := @SPinDialogTitle; PinDialogResStrings[0].Name := 'SPinDialogTitle';
  PinDialogResStrings[1].Res := @SPinDialogBlocked; PinDialogResStrings[1].Name := 'SPinDialogBlocked';
  RegisterLangStrings('Vcl.PinDialog', PinDialogResStrings);

finalization
  UnregisterLangStrings(PinDialogResStrings);

end.
