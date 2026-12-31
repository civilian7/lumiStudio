/// <summary>
///   TSystemToast — a system toast that appears in the Windows notification center.
///   In an environment where it cannot be shown, it falls back to <see cref="Vcl.Toast.TToast"/> drawn inside the
///   app.
/// </summary>
unit Vcl.Toast.Native;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.Toast;
{$ENDREGION}

type
  /// <summary>Result of trying to show a system toast.</summary>
  TSystemToastResult = (
    /// <summary>Shown in the notification center.</summary>
    strShown,
    /// <summary>This Windows does not support WinRT notifications.</summary>
    strUnsupported,
    /// <summary>
    ///   The app is not registered with an AUMID. A Start menu shortcut or a package manifest is needed.
    /// </summary>
    strNotRegistered,
    /// <summary>The user or a policy turned off notifications of this app.</summary>
    strDisabled,
    /// <summary>Other failure (XML construction, COM error and so on).</summary>
    strFailed
  );

  /// <summary>
  ///   System toast that appears in the Windows notification center.
  /// </summary>
  /// <remarks>
  ///   <para>
  ///     Warning: a system toast is not complete with the component alone. Windows identifies the app that sends a
  ///     notification by its AUMID (Application User Model ID), and registering it is the installer's job
  ///     (embed the AUMID in the Start menu shortcut or declare it in the package manifest).
  ///     A notification from an unregistered app silently disappears.
  ///   </para>
  ///   <para>
  ///     So before showing, this class checks the state with <see cref="CanShow"/>, and if it cannot show, it falls
  ///     back to a toast drawn inside the app, because a notification seen somewhere is better than one that
  ///     disappears.
  ///   </para>
  /// </remarks>
  TSystemToast = class
  strict private
    class var FAppUserModelId: string;
    class var FFallbackToAppToast: Boolean;

    class constructor Create;
  private
    class function ShowNative(const ATitle, AText: string): TSystemToastResult; static;
  public
    /// <summary>
    ///   Sets the AUMID of this process and tells Windows too (<c>SetCurrentProcessExplicitAppUserModelID</c>).
    ///   Must be called once before showing a toast.
    /// </summary>
    /// <param name="AId">Must be exactly the same string the installer embedded in the shortcut.</param>
    class procedure Register(const AId: string); static;

    /// <summary>
    ///   Checks whether a system toast can be shown now. Does not actually show one.
    /// </summary>
    /// <returns><c>strShown</c> if it can be shown, otherwise the reason it cannot.</returns>
    class function CanShow: TSystemToastResult; static;

    /// <summary>
    ///   Shows a system toast. If it cannot be shown and <see cref="FallbackToAppToast"/> is on, an in-app toast is
    ///   shown instead.
    /// </summary>
    /// <param name="ATitle">First line, in bold. If empty, only the body appears.</param>
    /// <param name="AText">Body.</param>
    /// <param name="AKind">Kind used for the in-app toast when falling back.</param>
    /// <returns>How it was actually handled. Even when it fell back, the original failure reason is
    ///   returned.</returns>
    class function Show(const ATitle, AText: string;
      AKind: TToastKind = tkInfo): TSystemToastResult; static;

    /// <summary>
    ///   AUMID of this process. Set with <see cref="Register"/>.
    /// </summary>
    class property AppUserModelId: string read FAppUserModelId;

    /// <summary>
    ///   Whether to substitute an in-app toast when a system toast cannot be shown (default True).
    ///   Warning: if off, the notification appears nowhere.
    /// </summary>
    class property FallbackToAppToast: Boolean read FFallbackToAppToast write FFallbackToAppToast;
  end;

implementation

{$REGION 'uses'}
uses
  System.Win.ComObj,
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.Winrt,
  Winapi.CommonTypes,
  Winapi.DataRT,
  Winapi.UI.Notifications,
  System.Log;
{$ENDREGION}

const
  RT_TOAST_MANAGER = 'Windows.UI.Notifications.ToastNotificationManager';
  RT_TOAST_NOTIFICATION = 'Windows.UI.Notifications.ToastNotification';
  RT_XML_DOCUMENT = 'Windows.Data.Xml.Dom.XmlDocument';

function SetCurrentProcessExplicitAppUserModelID(AppID: PWideChar): HRESULT; stdcall;
  external 'shell32.dll' name 'SetCurrentProcessExplicitAppUserModelID';

{ 문자열을 WinRT HSTRING 으로. 반환된 핸들은 호출자가 WindowsDeleteString 으로 지운다.
  주의: RTL 에 TWindowsString 같은 래퍼가 없어 직접 만든다. 지우지 않으면 그대로 샌다. }
function MakeHString(const AText: string): HSTRING;
begin
  Result := 0;
  WindowsCreateString(PWideChar(AText), Length(AText), Result);
end;

{ XML 특수문자를 escape 한다. 제목·본문은 사용자 데이터라 그대로 넣으면 &, < 하나로
  토스트 XML 전체가 깨진다. }
function XmlEscape(const AText: string): string;
begin
  Result := AText
    .Replace('&', '&amp;', [rfReplaceAll])
    .Replace('<', '&lt;', [rfReplaceAll])
    .Replace('>', '&gt;', [rfReplaceAll])
    .Replace('"', '&quot;', [rfReplaceAll]);
end;

{$REGION 'TSystemToast'}

class constructor TSystemToast.Create;
begin
  FFallbackToAppToast := True;
end;

class procedure TSystemToast.Register(const AId: string);
begin
  FAppUserModelId := AId;

  if AId = '' then
  begin
    Exit;
  end;

  { 프로세스에 AUMID 를 박아 둬야 윈도우가 알림을 이 앱의 것으로 인식한다.
    실패해도 치명적이지 않다 — 아래 CanShow 가 어차피 상태를 다시 확인한다. }
  if Failed(SetCurrentProcessExplicitAppUserModelID(PWideChar(AId))) then
  begin
    TLog.Instance.Warn(Format('AUMID 설정 실패: %s', [AId]), 'Toast');
  end;
end;

class function TSystemToast.CanShow: TSystemToastResult;
var
  LStatics: IToastNotificationManagerStatics;
begin
  if FAppUserModelId = '' then
  begin
    Exit(strNotRegistered);
  end;

  try
    var LClassId := MakeHString(RT_TOAST_MANAGER);
    try
      { 주의: RoGetActivationFactory 의 out 은 IInspectable 이다(var 파라미터라 타입이 정확히
        같아야 한다). 받은 뒤 Supports 로 원하는 인터페이스를 얻는다. }
      var LFactoryUnk: IInspectable := nil;
      if not Succeeded(RoGetActivationFactory(LClassId,
        IToastNotificationManagerStatics, LFactoryUnk)) or (LFactoryUnk = nil) or
         not Supports(LFactoryUnk, IToastNotificationManagerStatics, LStatics) then
      begin
        Exit(strUnsupported);
      end;
    finally
      WindowsDeleteString(LClassId);
    end;

    var LAumid := MakeHString(FAppUserModelId);
    var LNotifier: IToastNotifier := nil;
    try
      LNotifier := LStatics.CreateToastNotifier(LAumid);
    finally
      WindowsDeleteString(LAumid);
    end;

    if LNotifier = nil then
    begin
      Exit(strNotRegistered);
    end;

    { 주의: 여기가 핵심이다. Setting 을 보면 "보내도 뜨는가"를 추측이 아니라 확인할 수 있다.
      등록되지 않았거나 사용자가 껐으면 여기서 걸러진다. }
    case LNotifier.Setting of
      NotificationSetting.Enabled:
        begin
          Result := strShown;
        end;

      NotificationSetting.DisabledForApplication,
      NotificationSetting.DisabledForUser,
      NotificationSetting.DisabledByGroupPolicy:
        begin
          Result := strDisabled;
        end;

      else
        begin
          { DisabledByManifest — 매니페스트에 알림 선언이 없다. 등록 문제로 본다. }
          Result := strNotRegistered;
        end;
    end;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('시스템 토스트 확인 실패 (%s: %s)',
        [E.ClassName, E.Message]), 'Toast');
      { what Windows answers when no shortcut and no package of the user has the id }
      Result := if (E is EOleSysError) and (EOleSysError(E).ErrorCode = HRESULT_FROM_WIN32(ERROR_NOT_FOUND)) then strNotRegistered
        else strUnsupported;
    end;
  end;
end;

class function TSystemToast.ShowNative(const ATitle, AText: string): TSystemToastResult;
var
  LStatics: IToastNotificationManagerStatics;
  LFactory: IToastNotificationFactory;
  LInspectable: IInspectable;
  LDoc: Xml_Dom_IXmlDocument;
  LDocIO: Xml_Dom_IXmlDocumentIO;
begin

  try
    var LClassId := MakeHString(RT_TOAST_MANAGER);
    try
      { 주의: RoGetActivationFactory 의 out 은 IInspectable 이다(var 파라미터라 타입이 정확히
        같아야 한다). 받은 뒤 Supports 로 원하는 인터페이스를 얻는다. }
      var LFactoryUnk: IInspectable := nil;
      if not Succeeded(RoGetActivationFactory(LClassId,
        IToastNotificationManagerStatics, LFactoryUnk)) or (LFactoryUnk = nil) or
         not Supports(LFactoryUnk, IToastNotificationManagerStatics, LStatics) then
      begin
        Exit(strUnsupported);
      end;
    finally
      WindowsDeleteString(LClassId);
    end;

    { 템플릿 XML 을 직접 만든다 — GetTemplateContent 로 받아 노드를 찾아 채우는 것보다
      짧고, 제목 유무에 따라 줄 수를 바꾸기도 쉽다. }
    var LXml := '<toast><visual><binding template="ToastGeneric">';
    if ATitle <> '' then
    begin
      LXml := LXml + '<text>' + XmlEscape(ATitle) + '</text>';
    end;

    LXml := LXml + '<text>' + XmlEscape(AText) + '</text>';
    LXml := LXml + '</binding></visual></toast>';

    var LDocId := MakeHString(RT_XML_DOCUMENT);
    try
      if not Succeeded(RoActivateInstance(LDocId, LInspectable)) or (LInspectable = nil) then
      begin
        Exit(strUnsupported);
      end;
    finally
      WindowsDeleteString(LDocId);
    end;

    if not Supports(LInspectable, Xml_Dom_IXmlDocument, LDoc) then
    begin
      Exit(strFailed);
    end;

    if not Supports(LInspectable, Xml_Dom_IXmlDocumentIO, LDocIO) then
    begin
      Exit(strFailed);
    end;

    var LXmlH := MakeHString(LXml);
    try
      LDocIO.LoadXml(LXmlH);
    finally
      WindowsDeleteString(LXmlH);
    end;

    var LNotifId := MakeHString(RT_TOAST_NOTIFICATION);
    try
      var LNotifUnk: IInspectable := nil;
      if not Succeeded(RoGetActivationFactory(LNotifId,
        IToastNotificationFactory, LNotifUnk)) or (LNotifUnk = nil) or
         not Supports(LNotifUnk, IToastNotificationFactory, LFactory) then
      begin
        Exit(strUnsupported);
      end;
    finally
      WindowsDeleteString(LNotifId);
    end;

    var LToast := LFactory.CreateToastNotification(LDoc);
    if LToast = nil then
    begin
      Exit(strFailed);
    end;

    var LAumid := MakeHString(FAppUserModelId);
    var LNotifier: IToastNotifier := nil;
    try
      LNotifier := LStatics.CreateToastNotifier(LAumid);
    finally
      WindowsDeleteString(LAumid);
    end;

    if LNotifier = nil then
    begin
      Exit(strNotRegistered);
    end;

    LNotifier.Show(LToast);
    Result := strShown;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('시스템 토스트 표시 실패 (%s: %s)',
        [E.ClassName, E.Message]), 'Toast');
      Result := strFailed;
    end;
  end;
end;

class function TSystemToast.Show(const ATitle, AText: string;
  AKind: TToastKind): TSystemToastResult;
begin
  Result := CanShow;

  if Result = strShown then
  begin
    Result := ShowNative(ATitle, AText);
  end;

  if Result = strShown then
  begin
    Exit;
  end;

  { 띄우지 못했다 — 알림이 사라지는 것보다 앱 안에서라도 보이는 편이 낫다. }
  if not FFallbackToAppToast then
  begin
    Exit;
  end;

  var LInfo := TToastInfo.Create(AText);
  LInfo.Title := ATitle;
  LInfo.Kind := AKind;

  { 주의: 앱 안 토스트는 창이라 메인 스레드에서 만든다 — 작업 스레드(다운로드를 마친 TTask 등)에서 부르면 메시지
    루프 없는 스레드에 창이 생겨 닫히지도 사라지지도 않고, 토스트 목록을 메인 스레드와 동시에 건드린다. 작업 스레드는 COM
    초기화가 없어 시스템 토스트가 실패하므로 이 길로 오기 쉽다. }
  if TThread.CurrentThread.ThreadID <> MainThreadID then
  begin
    TThread.Queue(nil,
      procedure
      begin
        TToast.Show(LInfo);
      end);

    Exit;
  end;

  TToast.Show(LInfo);
end;

{$ENDREGION}

end.
