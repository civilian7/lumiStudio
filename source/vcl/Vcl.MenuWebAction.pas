(******************************************************************************
  Vcl.MenuWebAction: an action that opens an address in the <c>built-in browser (WebView2)</c> when a menu item is
  clicked.

  Just <c>uses Vcl.MenuWebAction</c> turns on <c>"action": "url"</c>.

    { "id": "groupware", "caption": "그룹웨어", "action": "url", "url": "https://gw.example.com/home",
      "auth": "sso", "title": "그룹웨어", "mode": "modeless" }

  Keys: <c>url</c> (required, http/https only) · <c>target</c>: <c>window</c> (default, built-in browser window) /
  <c>external</c> (default browser) · <c>title</c> · <c>mode</c>: <c>modeless</c> (default) / <c>modal</c> ·
  <c>multiple</c> · <c>width</c>/<c>height</c> (default 1100×760) · <c>auth</c>: login handler name (below) ·
  <c>script</c>: JS to run every time a page opens (filling a login screen etc.).

  <c>Login</c>: the handler registered with <see cref="TMenuWebAction.RegisterAuthenticator"/> under the <c>auth</c>
  name is called <c>before</c> the first navigation. The handler puts cookies (<c>Web.AddCookie</c>) and changes
  request headers and the address through <see cref="IMenuWebRequest"/>, gets a token asynchronously if needed, and
  then calls <c>Proceed</c> to start navigating (<c>Fail</c> closes the window). Credentials are not kept in the menu
  JSON: the handler gets them from the app's login information. Without <c>auth</c> it navigates at once.

  Without the WebView2 runtime it is an error unless <c>external</c> (<see cref="TWebView.IsRuntimeInstalled"/>).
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
  ///   Request a login handler receives: set cookies, headers and the address before the first navigation and start it
  ///   with <see cref="Proceed"/>. It may be held asynchronously (if the window closes first, <c>Proceed</c>/<c>Fail</c>
  ///   do nothing).
  /// </summary>
  IMenuWebRequest = interface
    ['{4C9E7B20-5D13-4A86-B0F2-7E3A91C6D548}']
    function  GetHeaders: string;
    function  GetInfo: TMenuInfo;
    function  GetUrl: string;
    function  GetWeb: TWebView;
    procedure SetHeaders(const AValue: string);
    procedure SetUrl(const AValue: string);
    /// <summary>Login is done: starts navigating to the set address (and headers).</summary>
    procedure Proceed;
    /// <summary>Login failed: closes the window. <paramref name="AReason"/> is raised as an exception if modal (discarded
/// if modeless).</summary>
    procedure Fail;
    /// <summary>First request headers as "name: value" lines joined with CRLF (e.g. <c>Authorization: Bearer …</c>). If
/// empty, ordinary navigation.</summary>
    property Headers: string read GetHeaders write SetHeaders;
    /// <summary>Information of the clicked menu item (including free keys). Treat it as valid only while the window is
/// open and copy values to use.</summary>
    property Info: TMenuInfo read GetInfo;
    /// <summary>Address to navigate to. The handler may change it (http/https only).</summary>
    property Url: string read GetUrl write SetUrl;
    /// <summary>The window's web view: called after it is ready, so <c>AddCookie</c> works at once.</summary>
    property Web: TWebView read GetWeb;
  end;

  /// <summary>Login handler registered under the menu's <c>auth</c> name.</summary>
  TMenuWebAuthenticator = reference to procedure(const ARequest: IMenuWebRequest);

  /// <summary>Built-in browser action. A static class: do not create it.</summary>
  TMenuWebAction = class sealed
  strict private
    class var FAuthenticators: TDictionary<string, TMenuWebAuthenticator>;
    class constructor Create;
    class destructor Destroy;
    class procedure OpenUrl(const AInfo: TMenuInfo; ASource: TObject); static;
  public
    /// <summary>Registers a login handler by name (the same name replaces).</summary>
    class procedure RegisterAuthenticator(const AName: string; const AHandler: TMenuWebAuthenticator); static;
    /// <summary>Removes a registered login handler.</summary>
    class procedure UnregisterAuthenticator(const AName: string); static;
    /// <summary>Whether the address can be opened (http/https). Other schemes (<c>javascript:</c>, <c>file:</c> …) are
/// filtered out.</summary>
    class function  IsAllowedUrl(const AUrl: string): Boolean; static;
    /// <summary>Registers the <c>url</c> action with <c>TMenuManager</c> (the initialization already calls it).</summary>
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
    if not ShellOpen(LUrl) then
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
