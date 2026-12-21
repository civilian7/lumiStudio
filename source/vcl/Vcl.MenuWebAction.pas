(******************************************************************************
  Vcl.MenuWebAction — 메뉴 항목이 눌렸을 때 <b>내장 브라우저(WebView2)</b>로 주소를 여는 동작.

  <c>uses Vcl.MenuWebAction</c> 만으로 <c>"action": "url"</c> 이 켜진다.

    { "id": "groupware", "caption": "그룹웨어", "action": "url", "url": "https://gw.example.com/home",
      "auth": "sso", "title": "그룹웨어", "mode": "modeless" }

  키: <c>url</c>(필수, http/https 만) · <c>target</c>: <c>window</c>(기본, 내장 브라우저 창) / <c>external</c>(기본 브라우저) ·
  <c>title</c> · <c>mode</c>: <c>modeless</c>(기본) / <c>modal</c> · <c>multiple</c> · <c>width</c>/<c>height</c>(기본 1100×760) ·
  <c>auth</c>: 로그인 처리기 이름(아래) · <c>script</c>: 페이지가 열릴 때마다 실행할 JS(로그인 화면 채우기 등).

  <b>로그인</b>: <c>auth</c> 의 이름으로 <see cref="TMenuWebAction.RegisterAuthenticator"/> 한 처리기가 첫 이동 <b>전에</b> 불린다.
  처리기는 <see cref="IMenuWebRequest"/> 로 쿠키를 넣고(<c>Web.AddCookie</c>), 요청 머리말·주소를 바꾸고, 필요하면 비동기로
  토큰을 받은 뒤 <c>Proceed</c> 를 불러 이동을 시작한다(<c>Fail</c> 이면 창을 닫는다). 자격 증명은 메뉴 JSON 에 두지 않는다 —
  처리기가 앱의 로그인 정보에서 가져온다. <c>auth</c> 가 없으면 곧바로 이동한다.

  WebView2 런타임이 없으면 <c>external</c> 이 아닌 한 오류다(<see cref="TWebView.IsRuntimeInstalled"/>).
*****************************************************************************)
unit Vcl.MenuWebAction;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Vcl.Edge,
  Vcl.MenuManager;
{$ENDREGION}

resourcestring
  SMenuWebUrlMissingFormat = '메뉴 "%s": action "url" 에는 "url" 키가 필요합니다.';
  SMenuWebUrlSchemeFormat = '메뉴 "%s": 주소 "%s" 는 http 또는 https 여야 합니다.';
  SMenuWebTargetFormat = '메뉴 "%s": 알 수 없는 target "%s" (window, external).';
  SMenuWebNoRuntimeFormat = '메뉴 "%s": WebView2 런타임이 없어 내장 브라우저를 열 수 없습니다.';
  SMenuWebAuthUnknownFormat = '메뉴 "%s": 등록되지 않은 로그인 처리기 "%s" 입니다.';
  SMenuWebExternalFailedFormat = '메뉴 "%s": 기본 브라우저로 "%s" 를 열지 못했습니다.';

type
  /// <summary>
  ///   로그인 처리기가 받는 요청 — 첫 이동 전에 쿠키·머리말·주소를 정하고 <see cref="Proceed"/> 로 이동을 시작한다.
  ///   비동기로 쥐고 있어도 된다(창이 먼저 닫히면 <c>Proceed</c>/<c>Fail</c> 은 아무 일도 하지 않는다).
  /// </summary>
  IMenuWebRequest = interface
    ['{4C9E7B20-5D13-4A86-B0F2-7E3A91C6D548}']
    function  GetHeaders: string;
    function  GetInfo: TMenuInfo;
    function  GetUrl: string;
    function  GetWeb: TWebView;
    procedure SetHeaders(const AValue: string);
    procedure SetUrl(const AValue: string);
    /// <summary>로그인이 끝났다 — 정한 주소(와 머리말)로 이동을 시작한다.</summary>
    procedure Proceed;
    /// <summary>로그인에 실패했다 — 창을 닫는다. <paramref name="AReason"/> 은 모달이면 예외로 올라간다(모델리스는 버린다).</summary>
    procedure Fail;
    /// <summary>"이름: 값" 줄을 CRLF 로 이은 첫 요청 머리말(예: <c>Authorization: Bearer …</c>). 비면 일반 이동.</summary>
    property Headers: string read GetHeaders write SetHeaders;
    /// <summary>눌린 메뉴 항목의 정보(자유 키 포함). 창이 열려 있는 동안만 유효하다고 보고 값을 복사해 쓴다.</summary>
    property Info: TMenuInfo read GetInfo;
    /// <summary>이동할 주소. 처리기가 바꿀 수 있다(http/https 만).</summary>
    property Url: string read GetUrl write SetUrl;
    /// <summary>창의 웹뷰 — 준비된 뒤에 불리므로 <c>AddCookie</c> 가 바로 된다.</summary>
    property Web: TWebView read GetWeb;
  end;

  /// <summary>메뉴의 <c>auth</c> 이름으로 등록하는 로그인 처리기.</summary>
  TMenuWebAuthenticator = reference to procedure(const ARequest: IMenuWebRequest);

  /// <summary>내장 브라우저 동작. 정적 클래스 — 직접 만들지 않는다.</summary>
  TMenuWebAction = class sealed
  strict private
    class var FAuthenticators: TDictionary<string, TMenuWebAuthenticator>;
    class constructor Create;
    class destructor Destroy;
    class procedure OpenUrl(const AInfo: TMenuInfo; ASource: TObject); static;
  public
    /// <summary>로그인 처리기를 이름으로 등록한다(같은 이름은 바꿔 쥔다).</summary>
    class procedure RegisterAuthenticator(const AName: string; const AHandler: TMenuWebAuthenticator); static;
    /// <summary>등록한 로그인 처리기를 뺀다.</summary>
    class procedure UnregisterAuthenticator(const AName: string); static;
    /// <summary>주소가 열 수 있는 것인지(http/https). 다른 방식(<c>javascript:</c>·<c>file:</c> …)은 거른다.</summary>
    class function  IsAllowedUrl(const AUrl: string): Boolean; static;
    /// <summary><c>url</c> 동작을 <c>TMenuManager</c> 에 등록한다(initialization 이 이미 부른다).</summary>
    class procedure Install; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Utils,
  System.ShellExecute,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.WinControls,
  Vcl.MenuForms;
{$ENDREGION}

type
  TMenuWebForm = class;

  { 요청 구현 — 창이 먼저 사라질 수 있어 약한 끈(Detach)을 둔다. }
  TWebRequest = class(TInterfacedObject, IMenuWebRequest)
  strict private
    FForm: TMenuWebForm;
    FHeaders: string;
    FInfoId: string;
    FUrl: string;
    function  GetHeaders: string;
    function  GetInfo: TMenuInfo;
    function  GetUrl: string;
    function  GetWeb: TWebView;
    procedure SetHeaders(const AValue: string);
    procedure SetUrl(const AValue: string);
  public
    constructor Create(AForm: TMenuWebForm; const AInfoId, AUrl: string);
    procedure Detach;
    procedure Proceed;
    procedure Fail;
  end;

  { 내장 브라우저 창 — 웹뷰 하나가 창을 채운다. }
  TMenuWebForm = class(TForm)
  strict private
    FRequest: TWebRequest;
    FScript: string;
    FStartUrl: string;
    FWeb: TWebView;
    FAuth: TMenuWebAuthenticator;
    FInfoId: string;
    procedure WebNavigationCompleted(ASender: TObject; ASuccess: Boolean; AStatusCode: Integer);
    procedure WebReady(ASender: TObject);
    procedure WebTitleChanged(ASender: TObject; const ATitle: string);
  public
    constructor CreateFor(const AInfo: TMenuInfo; const AUrl: string; const AAuth: TMenuWebAuthenticator);
    destructor Destroy; override;
    /// <summary>머리말이 있으면 그것으로, 없으면 일반 이동.</summary>
    procedure Go(const AUrl, AHeaders: string);
    property Web: TWebView read FWeb;
  end;

{$REGION 'TWebRequest'}

constructor TWebRequest.Create(AForm: TMenuWebForm; const AInfoId, AUrl: string);
begin
  inherited Create;

  FForm := AForm;
  FInfoId := AInfoId;
  FUrl := AUrl;
end;

procedure TWebRequest.Detach;
begin
  FForm := nil;
end;

function TWebRequest.GetHeaders: string;
begin
  Result := FHeaders;
end;

function TWebRequest.GetInfo: TMenuInfo;
begin
  { 정의가 다시 읽혔을 수 있어 매번 찾는다. 없어졌다면 예외 — 처리기가 오래 쥐고 있을 때의 정직한 신호다. }
  Result := TMenuManager.Instance.Find(FInfoId);
end;

function TWebRequest.GetUrl: string;
begin
  Result := FUrl;
end;

function TWebRequest.GetWeb: TWebView;
begin
  Result := nil;
  if FForm <> nil then
  begin
    Result := FForm.Web;
  end;
end;

procedure TWebRequest.SetHeaders(const AValue: string);
begin
  FHeaders := AValue;
end;

procedure TWebRequest.SetUrl(const AValue: string);
begin
  if not TMenuWebAction.IsAllowedUrl(AValue) then
  begin
    raise EMenuError.Create(SRes(@SMenuWebUrlSchemeFormat, [FInfoId, AValue]));
  end;

  FUrl := AValue;
end;

procedure TWebRequest.Proceed;
begin
  if FForm <> nil then
  begin
    FForm.Go(FUrl, FHeaders);
  end;
end;

procedure TWebRequest.Fail;
begin
  if FForm <> nil then
  begin
    var LForm := FForm;
    FForm := nil;
    LForm.Close;
  end;
end;
{$ENDREGION}

{$REGION 'TMenuWebForm'}

constructor TMenuWebForm.CreateFor(const AInfo: TMenuInfo; const AUrl: string; const AAuth: TMenuWebAuthenticator);
begin
  inherited CreateNew(nil);

  FInfoId := AInfo.Id;
  FStartUrl := AUrl;
  FAuth := AAuth;
  FScript := AInfo.Str('script');

  Width := AInfo.Int('width', 1100);
  Height := AInfo.Int('height', 760);
  Position := poScreenCenter;

  var LTitle := AInfo.Str('title');
  if LTitle = '' then
  begin
    LTitle := StringReplace(AInfo.Caption, '&', '', [rfReplaceAll]);
  end;

  Caption := LTitle;

  FWeb := TWebView.Create(Self);
  FWeb.Parent := Self;
  FWeb.Align := alClient;
  FWeb.OnReady := WebReady;
  FWeb.OnDocumentTitleChanged := WebTitleChanged;
  FWeb.OnNavigationCompleted := WebNavigationCompleted;
end;

destructor TMenuWebForm.Destroy;
begin
  if FRequest <> nil then
  begin
    FRequest.Detach;
    FRequest := nil;
  end;

  inherited Destroy;
end;

procedure TMenuWebForm.WebReady(ASender: TObject);
begin
  { 웹뷰가 준비된 뒤라야 쿠키를 넣을 수 있다 — 로그인 처리기는 여기서 부른다. }
  if Assigned(FAuth) then
  begin
    var LRequest := TWebRequest.Create(Self, FInfoId, FStartUrl);
    FRequest := LRequest;
    var LHandle: IMenuWebRequest := LRequest;
    FAuth(LHandle);
  end
  else
  begin
    Go(FStartUrl, '');
  end;
end;

procedure TMenuWebForm.Go(const AUrl, AHeaders: string);
begin
  if AHeaders = '' then
  begin
    FWeb.Navigate(AUrl);
  end
  else
  begin
    FWeb.NavigateWithRequest(AUrl, 'GET', AHeaders, nil);
  end;
end;

procedure TMenuWebForm.WebTitleChanged(ASender: TObject; const ATitle: string);
begin
  { 문서 제목을 창 제목으로 — 메뉴가 title 을 정했으면 그대로 둔다. }
  var LInfo: TMenuInfo;
  if (ATitle <> '') and TMenuManager.Instance.TryFind(FInfoId, LInfo) and (LInfo.Str('title') = '') then
  begin
    Caption := ATitle;
  end;
end;

procedure TMenuWebForm.WebNavigationCompleted(ASender: TObject; ASuccess: Boolean; AStatusCode: Integer);
begin
  if ASuccess and (FScript <> '') then
  begin
    FWeb.ExecuteScript(FScript);
  end;
end;
{$ENDREGION}

{$REGION 'TMenuWebAction'}

class constructor TMenuWebAction.Create;
begin
  FAuthenticators := TDictionary<string, TMenuWebAuthenticator>.Create;
end;

class destructor TMenuWebAction.Destroy;
begin
  FreeAndNil(FAuthenticators);
end;

class procedure TMenuWebAction.RegisterAuthenticator(const AName: string; const AHandler: TMenuWebAuthenticator);
begin
  FAuthenticators.AddOrSetValue(LowerCase(AName), AHandler);
end;

class procedure TMenuWebAction.UnregisterAuthenticator(const AName: string);
begin
  FAuthenticators.Remove(LowerCase(AName));
end;

class function TMenuWebAction.IsAllowedUrl(const AUrl: string): Boolean;
begin
  var LUrl := LowerCase(Trim(AUrl));
  Result := LUrl.StartsWith('http://') or LUrl.StartsWith('https://');
end;

class procedure TMenuWebAction.Install;
begin
  TMenuManager.Instance.RegisterAction('url', OpenUrl);
end;

class procedure TMenuWebAction.OpenUrl(const AInfo: TMenuInfo; ASource: TObject);
var
  LAuth: TMenuWebAuthenticator;
begin
  var LUrl := Trim(AInfo.Str('url'));
  if LUrl = '' then
  begin
    raise EMenuError.Create(SRes(@SMenuWebUrlMissingFormat, [AInfo.Id]));
  end;

  if not IsAllowedUrl(LUrl) then
  begin
    raise EMenuError.Create(SRes(@SMenuWebUrlSchemeFormat, [AInfo.Id, LUrl]));
  end;

  var LTarget := LowerCase(AInfo.Str('target', 'window'));
  if LTarget = 'external' then
  begin
    if not SCShellExecute(LUrl) then
    begin
      raise EMenuError.Create(SRes(@SMenuWebExternalFailedFormat, [AInfo.Id, LUrl]));
    end;

    Exit;
  end;

  if LTarget <> 'window' then
  begin
    raise EMenuError.Create(SRes(@SMenuWebTargetFormat, [AInfo.Id, AInfo.Str('target')]));
  end;

  if not TWebView.IsRuntimeInstalled then
  begin
    raise EMenuError.Create(SRes(@SMenuWebNoRuntimeFormat, [AInfo.Id]));
  end;

  { 이미 떠 있으면 앞으로(같은 메뉴, multiple 아님). }
  if TMenuForms.BringExisting(AInfo) then
  begin
    Exit;
  end;

  LAuth := nil;
  var LAuthName := AInfo.Str('auth');
  if LAuthName <> '' then
  begin
    if not FAuthenticators.TryGetValue(LowerCase(LAuthName), LAuth) then
    begin
      raise EMenuError.Create(SRes(@SMenuWebAuthUnknownFormat, [AInfo.Id, LAuthName]));
    end;
  end;

  TMenuForms.Present(AInfo, TMenuWebForm.CreateFor(AInfo, LUrl, LAuth));
end;
{$ENDREGION}

initialization
  TMenuWebAction.Install;

finalization
  { 이 패키지가 내려가기 전에 등록을 뺀다(Vcl.MenuActions 의 같은 주석 참조). }
  if TMenuManager.Instance <> nil then
  begin
    TMenuManager.Instance.UnregisterAction('url');
  end;

end.
