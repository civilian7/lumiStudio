/// <summary>
///   캡션바의 로그인 항목 — 로그아웃 상태면 「로그인」 단추, 로그인하면 아바타(원 하나).
/// </summary>
/// <remarks>
///   <para>주의: <b>로그인 방식은 모른다.</b> 단추를 누르면 등록된 로그인 창 클래스(<see cref="TLoginDialogClass"/>)를
///   띄우고, 그 결과와 창 밖의 변화(<see cref="TLoginCaption.SignedIn"/>·<see cref="TLoginCaption.SignedOut"/>)를
///   단추에 옮긴다. 계정 서버 로그인 같은 방식은 그 창과 짝 객체가 이 두 메서드를 부른다.</para>
///   <para>주의: <b>아바타를 누르면 메뉴가 아니라 카드형 팝업이 뜬다</b>. 등록하지 않으면
///   기본 카드(큰 아바타 · 이름 · 이메일 · 동작 단추 · 로그아웃)를, 앱이 <see cref="TLoginCaption.PopupFactory"/> 를
///   등록하면 그 팝업을 띄운다. 한두 줄만 더하려면 <see cref="TLoginCaption.AddPopupAction"/>.</para>
///   <para>주의: 팝업은 <b>열 때마다 새로 짓는다</b> — 이름이 바뀐 뒤에도 옛 글이 남지 않게.</para>
///   <para>주의: 어느 SC 폼에나 놓인다(<c>TCustomForm</c>) — <c>TMainForm</c> 은 빌더의 <c>Caption.Login</c> 으로 이것을 만들 뿐이다.</para>
/// </remarks>
unit Vcl.ShellLogin.Caption;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  Vcl.WinControls,
  System.Async,
  Vcl.TitleBarCtrls,
  Vcl.Forms,
  Vcl.ShellLogin;
{$ENDREGION}

type
  /// <summary>아바타를 눌렀을 때 띄울 팝업의 내용을 짓는 앱의 손.</summary>
  /// <param name="AClose">팝업을 닫는 손 — 내용 안의 단추가 부른다.</param>
  /// <returns>팝업에 담을 컨트롤. <b>부모 없이</b> 만들어 넘긴다 — 팝업이 소유하고 닫을 때 푼다.
  ///   크기는 96DPI 기준으로 잡는다(팝업이 뜰 모니터의 배율로 맞춘다).</returns>
  TLoginPopupFactory = reference to function(const AClose: TProc): TWinControl;

  /// <summary>캡션바 로그인 항목을 소유한다. Owner 는 폼이다.</summary>
  TLoginCaption = class(TComponent)
  private type
    TPopupAction = record
      Caption: string;
      Proc: TProc;
    end;
  private
    FActions: TArray<TPopupAction>;
    FAuthenticate: TLoginAuthenticateFunc;
    FDialogClass: TLoginDialogClass;
    FEnabled: Boolean;
    FForm: TCustomForm;
    FItem: TCaptionButtonItem;
    FLive: IAliveToken;
    FManageUrl: string;
    FPopupFactory: TLoginPopupFactory;
    FSignedIn: Boolean;
    FSignInHint: string;
    FShowName: Boolean;
    FOnSignInRequest: TNotifyEvent;
    FUser: TLoginUser;
    FVisible: Boolean;

    FOnLogout: TNotifyEvent;
    FOnSignedIn: TNotifyEvent;
    FOnSignedOut: TNotifyEvent;
    procedure ItemClick(ASender: TObject);
    procedure SetEnabled(const AValue: Boolean);
    procedure SetSignInHint(const AValue: string);
    procedure SetVisible(const AValue: Boolean);
    procedure SetShowName(const AValue: Boolean);
    procedure SyncItem;
  public
    /// <summary>캡션바에 항목을 건다.</summary>
    /// <param name="AForm">항목을 걸 폼(Owner 가 된다).</param>
    /// <param name="ADialogClass">「로그인」을 눌렀을 때 띄울 창. nil 이면 기본 창(<see cref="TPasswordLoginDialog"/>).</param>
    /// <param name="AAuthenticate">기본 창의 확인 손. 다른 창을 등록했으면 비워도 된다.</param>
    /// <exception cref="EArgumentNilException">기본 창인데 확인 손이 없을 때 — 아무 이름이나 통과시키는 단추를 만들지 않는다.</exception>
    /// <remarks>주의: <c>cbaRight</c> 는 올린 차례의 반대로 쌓인다 — 폼에 이미 있는 항목(톱니·「?」)의 왼쪽에 선다.</remarks>
    constructor Create(AForm: TCustomForm; ADialogClass: TLoginDialogClass;
      const AAuthenticate: TLoginAuthenticateFunc); reintroduce;
    /// <summary>항목을 걷는다.</summary>
    destructor Destroy; override;

    /// <summary>기본 카드에 동작 단추를 하나 더한다 — 로그아웃 위, 계정 관리 아래에 선다.</summary>
    /// <param name="ACaption">단추 글자.</param>
    /// <param name="AProc">누르면 할 일 — 팝업이 닫힌 <b>뒤</b>에 불린다.</param>
    /// <remarks>주의: <see cref="PopupFactory"/> 를 등록하면 쓰이지 않는다.</remarks>
    procedure AddPopupAction(const ACaption: string; const AProc: TProc);
    /// <summary>기본 카드를 짓는다 — 등록한 팝업이 기본 카드를 감싸 쓰고 싶을 때도 부른다.</summary>
    /// <param name="AClose">카드 안의 단추가 팝업을 닫을 손.</param>
    /// <returns>부모 없이 만든 카드. 팝업이 소유한다.</returns>
    function  CreateDefaultPopup(const AClose: TProc): TWinControl;
    /// <summary>로그아웃을 요청한다 — 카드의 「로그아웃」이 부른다.</summary>
    /// <remarks><see cref="OnLogout"/> 이 걸려 있으면 그것만 부른다(그쪽이 실제로 로그아웃한 뒤 <see cref="SignedOut"/> 을 부른다).
    ///   없으면 곧바로 <see cref="SignedOut"/>.</remarks>
    procedure Logout;
    /// <summary>아바타 아래에 팝업을 띄운다 — 등록한 것이 있으면 그것, 없으면 기본 카드.</summary>
    procedure ShowPopup;
    /// <summary>등록된 로그인 창을 띄우고, 로그인이 되면 <see cref="SignedIn"/> 을 부른다.</summary>
    procedure SignIn;
    /// <summary>로그인 상태가 되었음을 알린다 — 단추가 아바타로 바뀐다.</summary>
    /// <param name="ADisplayName">표시 이름.</param>
    /// <param name="AEmail">이메일. 비어도 된다.</param>
    /// <remarks>주의: 여러 번 불러도 된다(이름만 다시 그린다). <see cref="OnSignedIn"/> 은 로그아웃 → 로그인으로 바뀔 때 한 번 발화한다.</remarks>
    procedure SignedIn(const ADisplayName, AEmail: string);
    /// <summary>로그아웃 상태가 되었음을 알린다 — 아바타가 「로그인」 단추로 돌아간다.</summary>
    /// <remarks>주의: <see cref="OnSignedOut"/> 은 로그인 → 로그아웃으로 바뀔 때만 발화한다.</remarks>
    procedure SignedOut;

    /// <summary>「로그인」을 눌렀을 때 띄울 창 클래스.</summary>
    property DialogClass: TLoginDialogClass read FDialogClass;
    /// <summary>캡션바 항목을 누를 수 있는가. 기본 True.</summary>
    /// <remarks>끄면 항목은 보이되 흐리게 그려지고 눌러도 창·팝업이 뜨지 않는다 — 기능이 있다는 것은 보여 주되
    ///   쓰지 못하게 할 때 쓴다. 로그인 상태가 바뀌어도 이 값은 그대로다.</remarks>
    property Enabled: Boolean read FEnabled write SetEnabled;
    /// <summary>로그인 상태인가.</summary>
    property IsSignedIn: Boolean read FSignedIn;
    /// <summary>캡션바 항목. 위치·모양을 더 바꿀 때만 쓴다.</summary>
    property Item: TCaptionButtonItem read FItem;
    /// <summary>계정 관리 웹 주소. 비면 기본 카드에서 「계정 관리」 단추가 빠진다.</summary>
    property ManageUrl: string read FManageUrl write FManageUrl;
    /// <summary>주의: 등록하면 아바타를 눌렀을 때 기본 카드 대신 이것이 지은 팝업이 뜬다.</summary>
    property PopupFactory: TLoginPopupFactory read FPopupFactory write FPopupFactory;
    /// <summary>로그아웃 상태 「로그인」 단추의 툴팁 설명 줄. 비면 제목만.</summary>
    property SignInHint: string read FSignInHint write SetSignInHint;
    /// <summary>로그인한 사용자. 로그아웃 상태면 빈 값.</summary>
    property User: TLoginUser read FUser;
    /// <summary>캡션바 항목을 보이는가. 기본 True.</summary>
    property Visible: Boolean read FVisible write SetVisible;

    /// <summary>카드의 「로그아웃」 — 걸면 실제 로그아웃을 그쪽이 하고 <see cref="SignedOut"/> 을 부른다.</summary>
    property OnLogout: TNotifyEvent read FOnLogout write FOnLogout;
    /// <summary>로그인 상태가 되었다.</summary>
    property OnSignedIn: TNotifyEvent read FOnSignedIn write FOnSignedIn;
    /// <summary>로그아웃 상태가 되었다.</summary>
    property OnSignedOut: TNotifyEvent read FOnSignedOut write FOnSignedOut;
    /// <summary>
    ///   「로그인」을 누르면 로그인 창 대신 부른다 — 앱(업무 셸)이 자기 로그인 창(<c>ILoginView</c>)을 띄울 때.
    ///   로그인되면 앱이 <see cref="SignedIn"/> 을 부른다.
    /// </summary>
    property OnSignInRequest: TNotifyEvent read FOnSignInRequest write FOnSignInRequest;
    /// <summary>
    ///   로그인한 뒤 아바타 옆에 이름과 ▾ 를 보일지. 기본 False(원 하나 — 이름은 툴팁과 카드). 업무 앱처럼
    ///   누가 쓰고 있는지 늘 보여야 하는 화면에서 켠다.
    /// </summary>
    property ShowName: Boolean read FShowName write SetShowName;
  end;

resourcestring
  SLoginCaptionSignInItem = '로그인';
  SLoginCaptionManageButton = '계정 관리';
  SLoginCaptionLogoutButton = '로그아웃';
  SLoginCaptionAccountKeyFormat = '계정: %s';

implementation

{$REGION 'uses'}
uses
  System.Character,
  System.UITypes,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.ButtonTypes,     { bvSubtle }
  Vcl.Direct2D,
  Vcl.HintWindow,      { SCHintText }
  Vcl.Labels,
  Vcl.Panel,
  Vcl.PopupControl,
  Vcl.Themes,
  System.Utils,           { SCShellExecute }
  System.Lang,
  Vcl.ControlEvents;
{$ENDREGION}

{ 아바타 머리글자 — 이름의 첫 글자. 주의: UTF-16 한 단위가 아니라 한 글자다 — 확장 한자·이모지로 시작하면 서로게이트
  반쪽이 깨진 글자로 그려졌다. 앞 공백은 건너뛴다(빈 원이 됐다). }
function AvatarInitial(const AName: string): string;
begin
  var LName := AName.Trim;
  if LName = '' then
  begin
    Exit('');
  end;

  if (Length(LName) >= 2) and LName.Chars[0].IsHighSurrogate and LName.Chars[1].IsLowSurrogate then
  begin
    Result := LName.Substring(0, 2);
  end
  else
  begin
    Result := LName.Substring(0, 1).ToUpper;
  end;
end;

const
  { 기본 카드 — 96DPI 기준 논리값(팝업이 뜰 모니터의 배율로 맞춘다). }
  CARD_W = 280;
  CARD_PAD = 16;
  AVATAR_SIZE = 56;
  AVATAR_FONT_SIZE = 20;
  NAME_H = 24;
  LINE_H = 20;
  ACTION_H = 32;
  ACTION_GAP = 6;

type
  { 기본 카드의 큰 아바타 — 캡션바와 같은 색·같은 머리글자. }
  TLoginAvatar = class(TCustomControl)
  private
    FKey: string;
    FText: string;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    procedure Setup(const AText, AKey: string);

  public
    function AutomationKind: TAutomationKind; override;
  end;

{$REGION 'TLoginAvatar'}

procedure TLoginAvatar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 원 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 귀퉁이에 직전 내용이 남는다. }
  ACanvas.Clear(ParentBgColor);
  ACanvas.FillEllipse(ClientRect, SCAvatarColor(FKey));

  if FText <> '' then
  begin
    ACanvas.SetFont(Font.Name, Font.Size, True, False);
    { 주의: 패딩 0·트리밍 끔 — 원 안이 좁아 기본값이면 머리글자가 「…」로 잘린다. }
    ACanvas.DrawTextRect(ClientRect, FText, taCenter, clWhite, 1.0, 0, False);
  end;
end;

procedure TLoginAvatar.Setup(const AText, AKey: string);
begin
  FText := AText;
  FKey := AKey;
  Invalidate;
end;

{$ENDREGION}

{$REGION 'TLoginCaption'}

constructor TLoginCaption.Create(AForm: TCustomForm; ADialogClass: TLoginDialogClass;
  const AAuthenticate: TLoginAuthenticateFunc);
begin
  if not Assigned(ADialogClass) then
  begin
    ADialogClass := TPasswordLoginDialog;
  end;

  { 주의: 기본 창에 확인 손이 없으면 단추를 만들지 않고 <b>멈춘다</b> — 비활성 단추로 두면 「왜 안 눌리지」를
    배포 뒤에야 알게 되고, 확인 없이 통과시키면 아무 이름이나 로그인된다. 빌더가 이 조합을 막지만
    컴포넌트를 직접 만드는 길도 같은 규칙이어야 한다. }
  if (ADialogClass = TPasswordLoginDialog) and not Assigned(AAuthenticate) then
  begin
    raise EArgumentNilException.Create(SRes(@SLoginAuthenticateMissing));
  end;

  inherited Create(AForm);

  FForm := AForm;
  FDialogClass := ADialogClass;
  FAuthenticate := AAuthenticate;
  FLive := TAsync.NewAliveToken;
  FEnabled := True;
  FVisible := True;

  FItem := FForm.CaptionButtons.Add(SRes(@SLoginCaptionSignInItem), 'user', caCustom);
  FItem.Align := cbaRight;
  FItem.OnClick := ItemClick;

  SyncItem;
end;

destructor TLoginCaption.Destroy;
begin
  FLive.Alive := False;

  { 주의: 항목이 이 객체의 메서드(OnClick)를 쥐고 있다 — 걷는다. 폼이 파괴 중이어도 된다: 폼은 캡션
    항목 컬렉션을 소유 컴포넌트보다 <b>뒤에</b> 풀고(Vcl.Forms 소멸자), 캡션바는 제 소멸자에서 컬렉션의
    변경 통지를 끊는다(Vcl.TitleBarCtrls 소멸자) — 어느 차례로 풀려도 해제된 것을 부르지 않는다. }
  if Assigned(FItem) then
  begin
    FItem.OnClick := nil;
    FItem.Free;
  end;

  FItem := nil;

  inherited;
end;

procedure TLoginCaption.AddPopupAction(const ACaption: string; const AProc: TProc);
begin
  var LAction: TPopupAction;
  LAction.Caption := ACaption;
  LAction.Proc := AProc;
  FActions := FActions + [LAction];
end;

function TLoginCaption.CreateDefaultPopup(const AClose: TProc): TWinControl;
{ 주의: 클로저가 캡처하므로 var 블록이다. }
var
  LClose: TProc;
  LLive: IAliveToken;
  LManageUrl: string;
  LSelf: TLoginCaption;

  { 단추 하나 — 누르면 팝업을 닫고, 닫힌 <b>뒤</b>에 할 일을 한다(팝업의 모달 고리가 풀린 다음).
    주의: 닫는 손·표식을 인자로 받는다 — 중첩 루틴 안의 익명 메서드는 바깥 루틴의 지역변수를 캡처하지
      못한다(E2555). 인자를 이 루틴의 지역변수로 옮겨 캡처한다. }
  function AddAction(AParent: TPanel; var AY: Integer; const AName, ACaption: string;
    AVariant: TButtonVariant; const AProc, ACloseProc: TProc; const AAlive: IAliveToken): TButton;
  var
    LCloseProc: TProc;
    LAlive: IAliveToken;
    LProc: TProc;
  begin
    LProc := AProc;
    LCloseProc := ACloseProc;
    LAlive := AAlive;
    Result := AParent.AddControl<TButton>(AName, ACaption, CARD_PAD, AY, CARD_W - CARD_PAD * 2, ACTION_H);
    Result.Variant := AVariant;
    Result.OnClick := SCEvent(Result,
      procedure(ASender: TObject)
      begin
        LCloseProc();
        TAsync.PostAlive(LAlive,
          procedure
          begin
            LProc();
          end);
      end);
    Inc(AY, ACTION_H + ACTION_GAP);
  end;

begin
  LSelf := Self;
  LClose := AClose;
  LLive := FLive;
  LManageUrl := FManageUrl;

  var LCard := TPanel.Create(nil);
  LCard.Border.Visible := True;
  LCard.Width := CARD_W;

  var LY := CARD_PAD;
  var LName := FUser.DisplayName;

  var LAvatar := LCard.AddControl<TLoginAvatar>('avAccount', '', (CARD_W - AVATAR_SIZE) div 2, LY,
    AVATAR_SIZE, AVATAR_SIZE);
  LAvatar.Font.Size := AVATAR_FONT_SIZE;
  LAvatar.Setup(AvatarInitial(LName), SRes(@SLoginCaptionAccountKeyFormat, [LName]));
  Inc(LY, AVATAR_SIZE + 8);

  var LLblName := LCard.AddControl<TLabel>('lblName', LName, CARD_PAD, LY, CARD_W - CARD_PAD * 2, NAME_H);
  LLblName.AutoSize := False;
  LLblName.Alignment := taCenter;
  LLblName.Font.Style := [fsBold];
  LLblName.SetBounds(CARD_PAD, LY, CARD_W - CARD_PAD * 2, NAME_H);
  Inc(LY, NAME_H);

  if FUser.Email <> '' then
  begin
    var LLblMail := LCard.AddControl<TLabel>('lblEmail', FUser.Email, CARD_PAD, LY,
      CARD_W - CARD_PAD * 2, LINE_H);
    LLblMail.AutoSize := False;
    LLblMail.Alignment := taCenter;
    LLblMail.TextColor := Theme('text.secondary');
    LLblMail.SetBounds(CARD_PAD, LY, CARD_W - CARD_PAD * 2, LINE_H);
    Inc(LY, LINE_H);
  end;

  Inc(LY, CARD_PAD);

  if LManageUrl <> '' then
  begin
    AddAction(LCard, LY, 'btnManage', SRes(@SLoginCaptionManageButton), bvSubtle,
      procedure
      begin
        SCShellExecute(LManageUrl);
      end, LClose, LLive);
  end;

  for var I := 0 to High(FActions) do
  begin
    AddAction(LCard, LY, Format('btnAction%d', [I]), FActions[I].Caption, bvSubtle, FActions[I].Proc, LClose, LLive);
  end;

  { 주의: 로그아웃은 늘 맨 아래 — 앱이 더한 단추가 그 아래로 가지 않게 마지막에 붙인다. 팝업이 닫힌 뒤에
    하므로(AddAction) 캡션 항목을 갈아 끼워도 팝업이 쥔 것을 건드리지 않는다. }
  AddAction(LCard, LY, 'btnLogout', SRes(@SLoginCaptionLogoutButton), bvDefault,
    procedure
    begin
      LSelf.Logout;
    end, LClose, LLive);

  LCard.Height := LY - ACTION_GAP + CARD_PAD;

  Result := LCard;
end;

procedure TLoginCaption.ItemClick(ASender: TObject);
begin
  if not FSignedIn then
  begin
    SignIn;

    Exit;
  end;

  ShowPopup;
end;

procedure TLoginCaption.Logout;
begin
  if Assigned(FOnLogout) then
  begin
    FOnLogout(Self);

    Exit;
  end;

  SignedOut;
end;

procedure TLoginCaption.SetEnabled(const AValue: Boolean);
begin
  FEnabled := AValue;

  if Assigned(FItem) then
  begin
    FItem.Enabled := AValue;
  end;
end;

procedure TLoginCaption.SetSignInHint(const AValue: string);
begin
  FSignInHint := AValue;
  SyncItem;
end;

procedure TLoginCaption.SetVisible(const AValue: Boolean);
begin
  FVisible := AValue;

  if Assigned(FItem) then
  begin
    FItem.Visible := AValue;
  end;
end;

procedure TLoginCaption.ShowPopup;
{ 주의: 클로저가 캡처하므로 var 블록이다 — 닫는 손이 팝업을 가리킨다. }
var
  LPopup: TPopupControl;
begin
  { 주의: 폼이 메뉴를 띄울 때 쓰는 바로 그 좌표 — 아바타 바로 아래 왼쪽 모서리다. }
  var LPt: TPoint;

  if not FForm.TryCaptionButtonScreenPos(FItem, LPt) then
  begin
    Exit;
  end;

  LPopup := nil;

  var LClose: TProc :=
    procedure
    begin
      if Assigned(LPopup) then
      begin
        LPopup.ClosePopup;
      end;
    end;

  var LContent: TWinControl;

  if Assigned(FPopupFactory) then
  begin
    LContent := FPopupFactory(LClose);
  end
  else
  begin
    LContent := CreateDefaultPopup(LClose);
  end;

  if not Assigned(LContent) then
  begin
    Exit;
  end;

  { 팝업이 내용을 부모로 품고, 풀릴 때 함께 푼다. ShowAt 은 닫힐 때까지 돈다(모달 고리). }
  LPopup := TPopupControl.CreatePopup(LContent);
  try
    LPopup.ShowAt(LPt.X, LPt.Y);
  finally
    FreeAndNil(LPopup);
  end;
end;

procedure TLoginCaption.SignedIn(const ADisplayName, AEmail: string);
begin
  var LWas := FSignedIn;

  FSignedIn := True;
  FUser.DisplayName := ADisplayName;
  FUser.Email := AEmail;
  SyncItem;

  if not LWas and Assigned(FOnSignedIn) then
  begin
    FOnSignedIn(Self);
  end;
end;

procedure TLoginCaption.SignedOut;
begin
  var LWas := FSignedIn;

  FSignedIn := False;
  FUser := Default(TLoginUser);
  SyncItem;

  if LWas and Assigned(FOnSignedOut) then
  begin
    FOnSignedOut(Self);
  end;
end;

procedure TLoginCaption.SignIn;
begin
  if Assigned(FOnSignInRequest) then
  begin
    FOnSignInRequest(Self);
    Exit;
  end;

  var LRequest: TLoginRequest;
  LRequest.Form := FForm;
  LRequest.Authenticate := FAuthenticate;

  var LUser: TLoginUser;

  if FDialogClass.Execute(LRequest, LUser) then
  begin
    SignedIn(LUser.DisplayName, LUser.Email);
  end;
end;

procedure TLoginCaption.SetShowName(const AValue: Boolean);
begin
  FShowName := AValue;
  SyncItem;
end;

procedure TLoginCaption.SyncItem;
begin
  if not Assigned(FItem) then
  begin
    Exit;
  end;

  if not FSignedIn then
  begin
    FItem.Style := cbsButton;
    FItem.IconName := 'user';
    FItem.AvatarText := '';
    FItem.Caption := SRes(@SLoginCaptionSignInItem);

    if FSignInHint <> '' then
    begin
      FItem.Hint := SCHintText(SRes(@SLoginCaptionSignInItem), FSignInHint);
    end
    else
    begin
      FItem.Hint := SRes(@SLoginCaptionSignInItem);
    end;

    FItem.AccessibleName := SRes(@SLoginCaptionSignInItem);

    Exit;
  end;

  { 주의: <b>로그인 단추처럼 원 하나만</b> —이름과 ▾ 를 캡션바에 늘어놓지 않는다.
    이름·이메일은 툴팁과 누르면 뜨는 카드가 보여 준다. 색은 접근성 이름(「계정: 이름」)에서 정해져
    카드의 큰 아바타와 같은 색이다. }
  var LName := FUser.DisplayName;

  FItem.Style := cbsAvatar;
  FItem.IconName := '';
  FItem.Caption := '';
  if FShowName then
  begin
    FItem.Caption := LName;
  end;

  // 이름을 옆에 보이면 머리글자는 겹친다 — 원 안에는 사람 아이콘(AvatarText 가 비면 그린다).
  if FShowName then
  begin
    FItem.AvatarText := '';
  end
  else
  begin
    FItem.AvatarText := AvatarInitial(LName);
  end;
  FItem.Hint := SCHintText(LName, FUser.Email);
  FItem.AccessibleName := SRes(@SLoginCaptionAccountKeyFormat, [LName]);
end;

{$ENDREGION}

function TLoginAvatar.AutomationKind: TAutomationKind;
begin
  Result := akImage;
end;

var
  CaptionResStrings: array[0..3] of TResStringItem;

initialization
  CaptionResStrings[0].Res := @SLoginCaptionSignInItem; CaptionResStrings[0].Name := 'SLoginCaptionSignInItem';
  CaptionResStrings[1].Res := @SLoginCaptionManageButton; CaptionResStrings[1].Name := 'SLoginCaptionManageButton';
  CaptionResStrings[2].Res := @SLoginCaptionLogoutButton; CaptionResStrings[2].Name := 'SLoginCaptionLogoutButton';
  CaptionResStrings[3].Res := @SLoginCaptionAccountKeyFormat; CaptionResStrings[3].Name := 'SLoginCaptionAccountKeyFormat';
  SCRegisterResStrings('Vcl.ShellLogin.Caption', CaptionResStrings);

finalization
  SCUnregisterResStrings(CaptionResStrings);

end.
