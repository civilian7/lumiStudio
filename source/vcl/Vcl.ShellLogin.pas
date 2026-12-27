/// <summary>
///   캡션바 「로그인」이 띄우는 창의 계약과 기본 창(아이디·비밀번호).
/// </summary>
/// <remarks>
///   <para>주의: <b>로그인 방식은 앱마다 다르다</b>. 그래서 셸은 창을 직접 고르지 않고
///   <b>등록된 클래스</b>(<see cref="TLoginDialogClass"/>)의 <see cref="TLoginDialog.Execute"/> 를 부를 뿐이다.
///   등록하지 않으면 기본 창 <see cref="TPasswordLoginDialog"/> 가 뜨고, 확인은 앱이 준
///   <see cref="TLoginAuthenticateFunc"/> 에 맡긴다.</para>
///   <para>주의: 계약은 「띄우고 결과(표시 이름·이메일 또는 취소)를 돌려준다」 하나다. 창 밖에서 상태가 바뀌는 방식
///   (저장된 로그인 갱신·만료·다른 곳의 로그아웃)은 <c>TLoginCaption.SignedIn</c>/<c>SignedOut</c> 으로 알린다.</para>
///   <para>주의: <c>Execute</c> 가 <b>클래스 메서드</b>인 까닭: 다른 창을 감싸는 어댑터(예: 계정 서버 로그인)는
///   자기 인스턴스를 만들 필요가 없다 — 보이지 않는 폼을 하나 지었다 버리지 않는다.</para>
///   <para>주의: 유닛 이름이 <c>SCLoginDialog</c> 가 아닌 까닭: <c>SCRest.Connection</c> 에 같은 이름의 함수가 있다
///   (REST 토큰 로그인 등록 — 이것과 다른 일). 둘을 함께 uses 하면 이름이 가려진다.</para>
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
  /// <summary>로그인한 사용자 — 셸이 캡션바·카드에 보이는 값.</summary>
  TLoginUser = record
    /// <summary>표시 이름. 아바타 머리글자와 툴팁에 쓴다.</summary>
    DisplayName: string;
    /// <summary>이메일. 비어도 된다.</summary>
    Email: string;
  end;

  /// <summary>기본 로그인 창이 아이디·비밀번호를 확인하는 앱의 손.</summary>
  /// <param name="AUserId">입력한 아이디(앞뒤 공백을 걷어 낸 값).</param>
  /// <param name="APassword">입력한 비밀번호.</param>
  /// <param name="AUser">성공하면 채울 사용자.</param>
  /// <param name="AError">실패하면 창에 보일 문구. 비우면 기본 문구(「아이디 또는 비밀번호가 맞지 않습니다.」).</param>
  /// <returns>로그인이 되었으면 True.</returns>
  TLoginAuthenticateFunc = reference to function(const AUserId, APassword: string; out AUser: TLoginUser;
    out AError: string): Boolean;

  /// <summary>셸이 로그인 창에 넘기는 것.</summary>
  TLoginRequest = record
    /// <summary>「로그인」 단추가 있는 폼 — 창의 주인이자, 어댑터가 제 짝을 찾는 자리.</summary>
    Form: TCustomForm;
    /// <summary>기본 창의 확인 손. 어댑터는 쓰지 않는다.</summary>
    Authenticate: TLoginAuthenticateFunc;
  end;

  /// <summary>로그인 창의 추상 바탕 — 앱은 이것을 파생해 등록한다.</summary>
  TLoginDialog = class(TDialog)
  public
    /// <summary>로그인 창을 띄우고 결과를 돌려준다.</summary>
    /// <param name="ARequest">주인 폼과 확인 손.</param>
    /// <param name="AUser">로그인이 되었으면 그 사용자.</param>
    /// <returns>로그인이 되었으면 True, 취소·실패면 False.</returns>
    class function Execute(const ARequest: TLoginRequest; out AUser: TLoginUser): Boolean; virtual; abstract;
  end;

  /// <summary>등록할 로그인 창 클래스.</summary>
  TLoginDialogClass = class of TLoginDialog;

  /// <summary>기본 로그인 창 — 아이디·비밀번호 두 칸과 확인/취소.</summary>
  /// <remarks>주의: 확인을 눌렀을 때 확인 손이 거절하면 창을 닫지 않고 칸 아래에 까닭을 적는다.</remarks>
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
    /// <summary>확인 손을 받아 창을 만든다.</summary>
    /// <param name="AAuthenticate">아이디·비밀번호를 확인할 손. 없으면 <c>EArgumentNilException</c>.</param>
    constructor CreateFor(const AAuthenticate: TLoginAuthenticateFunc); reintroduce;

    /// <summary>기본 창을 띄운다.</summary>
    /// <param name="ARequest">주인 폼과 확인 손 — <c>Authenticate</c> 가 없으면 <c>EArgumentNilException</c>.</param>
    /// <param name="AUser">로그인이 되었으면 확인 손이 채운 사용자.</param>
    /// <returns>로그인이 되었으면 True.</returns>
    /// <exception cref="EArgumentNilException">확인 손이 없을 때 — 아무 이름이나 통과시키지 않는다.</exception>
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
