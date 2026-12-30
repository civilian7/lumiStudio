/// <summary>
///   Contract of the window shown by the caption bar "Log in", and the default window (ID and password).
/// </summary>
/// <remarks>
///   <para>Warning: the login method differs per app. So the shell does not pick the window directly; it only
///   calls <see cref="TLoginDialog.Execute"/> of the registered class (<see cref="TLoginDialogClass"/>).
///   Without registration the default window <see cref="TPasswordLoginDialog"/> appears, and verification is left
///   to the <see cref="TLoginAuthenticateFunc"/> given by the app.</para>
///   <para>Warning: the contract is one thing: "show it and return the result (display name and email, or
///   cancel)". State changes outside the window (refresh or expiry of a saved login, logout elsewhere) are reported
///   with <c>TLoginCaption.SignedIn</c>/<c>SignedOut</c>.</para>
///   <para>Warning: why <c>Execute</c> is a class method: an adapter wrapping another window (e.g. account
///   server login) need not create its own instance: no invisible form is built and thrown away.</para>
///   <para>Warning: why the unit is not named <c>SCLoginDialog</c>: <c>SCRest.Connection</c> has a function of the
///   same name (registering REST token login, a different job). Using both would hide the name.</para>
/// </remarks>
unit Vcl.ShellLogin;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.ButtonEdit,
  Vcl.DialogFooter,
  Vcl.Edit,
  Vcl.Forms,
  Vcl.Labels;
{$ENDREGION}

type
  /// <summary>Logged-in user: the values the shell shows on the caption bar and card.</summary>
  TLoginUser = record
    /// <summary>Display name. Used for avatar initials and tooltip.</summary>
    DisplayName: string;
    /// <summary>Email. May be empty.</summary>
    Email: string;
  end;

  /// <summary>The app's hand with which the default login window verifies ID and password.</summary>
  /// <param name="AUserId">Entered ID (with leading and trailing spaces removed).</param>
  /// <param name="APassword">Entered password.</param>
  /// <param name="AUser">User to fill on success.</param>
  /// <param name="AError">Text to show in the window on failure. If empty, the default text ('아이디 또는 비밀번호가 맞지 않습니다.',
  /// i.e. wrong ID or password).</param>
  /// <returns>True if logged in.</returns>
  TLoginAuthenticateFunc = reference to function(const AUserId, APassword: string; out AUser: TLoginUser;
    out AError: string): Boolean;

  /// <summary>What the shell passes to the login window.</summary>
  TLoginRequest = record
    /// <summary>Form with the "Log in" button: the window's owner, and where an adapter finds its companion.</summary>
    Form: TCustomForm;
    /// <summary>Verification hand of the default window. Adapters do not use it.</summary>
    Authenticate: TLoginAuthenticateFunc;
  end;

  /// <summary>Abstract base of the login window: the app derives and registers it.</summary>
  TLoginDialog = class(TDialog)
  public
    /// <summary>Shows the login window and returns the result.</summary>
    /// <param name="ARequest">Owner form and verification hand.</param>
    /// <param name="AUser">The user if login succeeded.</param>
    /// <returns>True if logged in, False if cancelled or failed.</returns>
    class function Execute(const ARequest: TLoginRequest; out AUser: TLoginUser): Boolean; virtual; abstract;
  end;

  /// <summary>Login window class to register.</summary>
  TLoginDialogClass = class of TLoginDialog;

  /// <summary>Default login window: ID and password cells with OK/Cancel.</summary>
  /// <remarks>Warning: if the verification hand rejects when OK is pressed, the window is not closed and the reason
  /// is written below the cells.</remarks>
  TPasswordLoginDialog = class(TLoginDialog)
  private
    FAuthenticate: TLoginAuthenticateFunc;
    FEdtPassword: TPasswordEdit;
    FEdtUserId: TEdit;
    FFooter: TDialogFooter;
    FLblError: TLabel;
    FUser: TLoginUser;
    procedure FooterClick(AButton: TDialogButton);
    procedure ShowError(const AText: string);
    function  TrySubmit: Boolean;
  protected
    procedure CreateControls; override;
    procedure DoStartUp; override;
  public
    /// <summary>Creates the window with a verification hand.</summary>
    /// <param name="AAuthenticate">Hand verifying ID and password. <c>EArgumentNilException</c> if missing.</param>
    constructor CreateFor(const AAuthenticate: TLoginAuthenticateFunc); reintroduce;

    /// <summary>Shows the default window.</summary>
    /// <param name="ARequest">Owner form and verification hand: <c>EArgumentNilException</c> without
    /// <c>Authenticate</c>.</param>
    /// <param name="AUser">User filled by the verification hand if logged in.</param>
    /// <returns>True if logged in.</returns>
    /// <exception cref="EArgumentNilException">When there is no verification hand: no name is let through at
    /// will.</exception>
    class function Execute(const ARequest: TLoginRequest; out AUser: TLoginUser): Boolean; override;
  end;

resourcestring
  SLoginDialogTitle = '로그인';
  SLoginDialogUserId = '아이디';
  SLoginDialogPassword = '비밀번호';
  SLoginDialogUserIdEmpty = '아이디를 입력하십시오.';
  SLoginDialogPasswordEmpty = '비밀번호를 입력하십시오.';
  SLoginDialogRejected = '아이디 또는 비밀번호가 맞지 않습니다.';
  SLoginAuthenticateMissing = '기본 로그인 창에는 아이디·비밀번호를 확인할 함수(Authenticate)가 필요합니다.';
  SLoginDialogClassMissing = '로그인 창 클래스가 지정되지 않았습니다.';

implementation

{$REGION 'uses'}
uses
  System.UITypes,
  Vcl.WinControls,
  Vcl.Themes,
  System.Lang;
{$ENDREGION}

const
  { 96DPI 기준 논리값 — AddControl 이 배율을 입힌다. }
  DLG_W = 360;
  DLG_H = 248;
  COL_X = 20;
  COL_W = 300;
  LABEL_H = 20;
  EDIT_H = 28;
  ERROR_H = 20;
  FIELD_GAP = 10;
  TOP_Y = 14;

{$REGION 'TPasswordLoginDialog'}

constructor TPasswordLoginDialog.CreateFor(const AAuthenticate: TLoginAuthenticateFunc);
begin
  if not Assigned(AAuthenticate) then
  begin
    raise EArgumentNilException.Create(SRes(@SLoginAuthenticateMissing));
  end;

  inherited CreateNew(nil);

  { Enter 는 바로 로그인이다 — 앱이 KeyEntry 를 켰어도 }
  KeyEntry := keOff;
  FAuthenticate := AAuthenticate;
  Width := ScaleValue(DLG_W);
  Height := ScaleValue(DLG_H);
  SetTitle(SRes(@SLoginDialogTitle));
end;

procedure TPasswordLoginDialog.CreateControls;
begin
  inherited CreateControls;

  { 주의: 단추 줄을 <b>먼저</b> — alBottom 이 자리를 떼어 간 뒤에 본문 칸이 선다. }
  FFooter := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  FFooter.OnClick := FooterClick;
  { 주의: 단추 줄의 기본 단추는 부정(취소)이다 — 그대로 두면 비밀번호를 치고 Enter 를 누를 때 취소가 눌려 창이 닫힌다
    (메인 폼 전 로그인이면 앱이 끝난다). 로그인 창은 Enter 가 「확인」이다. }
  FFooter.BtnCancel.Default := False;
  FFooter.BtnOK.Default := True;

  var LY := TOP_Y;

  ContentPanel.AddControl<TLabel>('lblUserId', SRes(@SLoginDialogUserId), COL_X, LY, COL_W, LABEL_H);
  Inc(LY, LABEL_H);
  FEdtUserId := ContentPanel.AddControl<TEdit>('edtUserId', '', COL_X, LY, COL_W, EDIT_H);
  FEdtUserId.TabOrder := 0;
  Inc(LY, EDIT_H + FIELD_GAP);

  ContentPanel.AddControl<TLabel>('lblPassword', SRes(@SLoginDialogPassword), COL_X, LY, COL_W, LABEL_H);
  Inc(LY, LABEL_H);
  FEdtPassword := ContentPanel.AddControl<TPasswordEdit>('edtPassword', '', COL_X, LY, COL_W, EDIT_H);
  FEdtPassword.TabOrder := 1;
  Inc(LY, EDIT_H + 4);

  FLblError := ContentPanel.AddControl<TLabel>('lblError', '', COL_X, LY, COL_W, ERROR_H);
  FLblError.AutoSize := False;
  FLblError.TextColor := Theme('status.danger');
  FLblError.SetBounds(FLblError.Left, FLblError.Top, Sc(COL_W), Sc(ERROR_H));
end;

procedure TPasswordLoginDialog.DoStartUp;
begin
  inherited;

  { 주의: DoShow 는 이르다 — 창이 화면에 서기 전이라 포커스가 먹지 않는다(Vcl.InputDialog 와 같은 까닭). }
  if FEdtUserId.CanFocus then
  begin
    FEdtUserId.SetFocus;
  end;
end;

class function TPasswordLoginDialog.Execute(const ARequest: TLoginRequest; out AUser: TLoginUser): Boolean;
begin
  AUser := Default(TLoginUser);

  var LDlg := TPasswordLoginDialog.CreateFor(ARequest.Authenticate);
  try
    LDlg.HostForm := ARequest.Form;
    Result := LDlg.ShowModal = mrOk;

    if Result then
    begin
      AUser := LDlg.FUser;
    end;
  finally
    LDlg.Free;
  end;
end;

procedure TPasswordLoginDialog.FooterClick(AButton: TDialogButton);
begin
  if AButton <> dbOK then
  begin
    Exit;
  end;

  { 주의: 푸터가 이미 mrOk 를 세웠다 — 먼저 거두고 통과했을 때만 다시 세운다. 거절일 때만 되돌리면, 앱의 인증 처리기가
    예외를 던질 때(네트워크 오류 등) mrOk 가 남아 창이 닫히고 빈 사용자로 로그인됐다. }
  ModalResult := mrNone;
  if TrySubmit then
  begin
    ModalResult := mrOk;
  end;
end;

procedure TPasswordLoginDialog.ShowError(const AText: string);
begin
  FLblError.Caption := AText;
end;

function TPasswordLoginDialog.TrySubmit: Boolean;
begin
  Result := False;
  var LUserId := FEdtUserId.Text.Trim;

  if LUserId = '' then
  begin
    ShowError(SRes(@SLoginDialogUserIdEmpty));
    FEdtUserId.SetFocus;

    Exit;
  end;

  if FEdtPassword.Text = '' then
  begin
    ShowError(SRes(@SLoginDialogPasswordEmpty));
    FEdtPassword.SetFocus;

    Exit;
  end;

  var LError := '';
  var LUser: TLoginUser;

  if not FAuthenticate(LUserId, FEdtPassword.Text, LUser, LError) then
  begin
    if LError = '' then
    begin
      LError := SRes(@SLoginDialogRejected);
    end;

    ShowError(LError);
    FEdtPassword.SetFocus;

    Exit;
  end;

  { 주의: 표시 이름이 비면 아이디로 — 캡션바 아바타에 머리글자가 없으면 빈 원이 된다. }
  if LUser.DisplayName.Trim = '' then
  begin
    LUser.DisplayName := LUserId;
  end;

  FUser := LUser;
  Result := True;
end;

{$ENDREGION}

var
  ShellLoginResStrings: array[0..7] of TResStringItem;

initialization
  ShellLoginResStrings[0].Res := @SLoginDialogTitle; ShellLoginResStrings[0].Name := 'SLoginDialogTitle';
  ShellLoginResStrings[1].Res := @SLoginDialogUserId; ShellLoginResStrings[1].Name := 'SLoginDialogUserId';
  ShellLoginResStrings[2].Res := @SLoginDialogPassword; ShellLoginResStrings[2].Name := 'SLoginDialogPassword';
  ShellLoginResStrings[3].Res := @SLoginDialogUserIdEmpty; ShellLoginResStrings[3].Name := 'SLoginDialogUserIdEmpty';
  ShellLoginResStrings[4].Res := @SLoginDialogPasswordEmpty; ShellLoginResStrings[4].Name := 'SLoginDialogPasswordEmpty';
  ShellLoginResStrings[5].Res := @SLoginDialogRejected; ShellLoginResStrings[5].Name := 'SLoginDialogRejected';
  ShellLoginResStrings[6].Res := @SLoginAuthenticateMissing; ShellLoginResStrings[6].Name := 'SLoginAuthenticateMissing';
  ShellLoginResStrings[7].Res := @SLoginDialogClassMissing; ShellLoginResStrings[7].Name := 'SLoginDialogClassMissing';
  RegisterLangStrings('Vcl.ShellLogin', ShellLoginResStrings);

finalization
  UnregisterLangStrings(ShellLoginResStrings);

end.
