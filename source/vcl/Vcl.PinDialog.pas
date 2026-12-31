/// <summary>
///   Dialog that asks for one PIN. Typing the last digit confirms by itself, and if wrong it empties the boxes and
///   shakes the window.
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
  /// <summary>Checks the PIN. Returns an empty string if right, or the error text to show if wrong.</summary>
  TPinCheckFunc = reference to function(const APin: string): string;

  /// <summary>Remaining seconds to block input. 0 or less does not block.</summary>
  TPinBlockFunc = reference to function: Integer;

  /// <summary>
  ///   Settings passed at once to <see cref="TPinDialog.Execute"/>. Unfilled ones are the defaults of
  ///   <c>TPinDialog</c>.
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
  ///   PIN entry dialog. <c>ShowModal</c> returns <c>mrOk</c> if passed, <c>mrNo</c> for the left optional button, and
  ///   <c>mrCancel</c> for cancel or Esc.
  /// </summary>
  /// <remarks>
  ///   There is no OK button. Pressing Enter with digits missing does nothing.
  ///   The PIN is in memory only until this window is freed and is not saved anywhere.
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
    { Body height taken just before. }
    FArrangedHeight: Integer;
    FOnBlockSeconds: TPinBlockFunc;
    FOnCheck: TPinCheckFunc;
    FPin: string;
    { Error text set before showing: shakes after the window appears. }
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

    /// <summary>Asks for one PIN.</summary>
    /// <param name="APin">PIN that passed. An empty string if the result is not <c>mrOk</c>.</param>
    /// <param name="ACheck">Function that checks. If nil, passes as soon as all digits are filled.</param>
    /// <returns><c>mrOk</c> or <c>mrCancel</c>.</returns>
    class function Execute(const ACaption, APinLabel: string; out APin: string; const ACheck: TPinCheckFunc = nil;
      const ANote: string = ''): TModalResult; overload; static;
    /// <summary>Takes settings as a record and asks for one PIN.</summary>
    /// <param name="APin">PIN that passed. An empty string if the result is not <c>mrOk</c>.</param>
    /// <returns><c>mrOk</c>, <c>mrNo</c> (optional button), <c>mrCancel</c>.</returns>
    class function Execute(const ARequest: TPinRequest; out APin: string): TModalResult; overload; static;

    /// <summary>Empties the boxes, shows the error text and shakes the window.</summary>
    procedure ShowError(const AText: string);
    /// <summary>
    ///   Blocks input for <paramref name="ASeconds"/> seconds and shows the remaining seconds. Cancel and the optional
    ///   button stay usable. 0 releases.
    /// </summary>
    procedure Block(ASeconds: Integer);

    /// <summary>Whether input is blocked (<see cref="Block"/>).</summary>
    property Blocked: Boolean read GetBlocked;
    /// <summary>Text at the very top (e.g. file name). If empty, takes no room.</summary>
    property Heading: string read GetHeading write SetHeading;
    /// <summary>Label above the boxes. If empty, takes no room.</summary>
    property PinLabel: string read GetPinLabel write SetPinLabel;
    /// <summary>Note text at the very bottom. If empty, takes no room.</summary>
    property Note: string read GetNote write SetNote;
    /// <summary>
    ///   Error text. If set before showing, it is shown and the window shakes as soon as it opens. Cleared when typing
    ///   starts again.
    /// </summary>
    property ErrorText: string read GetErrorText write SetErrorText;
    /// <summary>Text shown while blocking. <c>%d</c> is the remaining seconds.</summary>
    property BlockText: string read FBlockText write FBlockText;
    /// <summary>Text of the optional button at the bottom left (pressing gives <c>mrNo</c>). Empty (default) means no
/// button.</summary>
    property OptionCaption: string read GetOptionCaption write SetOptionCaption;
    /// <summary>Number of digits (default 6).</summary>
    property Digits: Integer read GetDigits write SetDigits;
    /// <summary>Characters accepted (digits only by default).</summary>
    property CharKind: TPinCharKind read GetCharKind write SetCharKind;
    /// <summary>Whether upper and lower case are distinguished. Default False: converted to upper case.</summary>
    property CaseSensitive: Boolean read GetCaseSensitive write SetCaseSensitive;
    /// <summary>Whether the confusable 0 O 1 I L are not accepted. Ignored when only digits are accepted.</summary>
    property ExcludeLookalikes: Boolean read GetExcludeLookalikes write SetExcludeLookalikes;
    /// <summary>Masking character (default ●). With #0 the characters show as is.</summary>
    property PasswordChar: Char read GetPasswordChar write SetPasswordChar;
    /// <summary>Called when all digits are filled. Without it, passes at once.</summary>
    property OnCheck: TPinCheckFunc read FOnCheck write FOnCheck;
    /// <summary>
    ///   Remaining seconds asked when the window appears and on every wrong entry: if greater than 0, blocks that long
    ///   (<see cref="Block"/>).
    /// </summary>
    property OnBlockSeconds: TPinBlockFunc read FOnBlockSeconds write FOnBlockSeconds;
    /// <summary>PIN that passed. An empty string if not passed.</summary>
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
