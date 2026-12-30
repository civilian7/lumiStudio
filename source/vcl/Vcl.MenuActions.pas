(******************************************************************************
  Vcl.MenuActions: default actions that <c>show a form</c> when a menu item is clicked.

  <c>TMenuManager</c> runs the action registered under an item's <c>"action"</c> key. Among them, this unit registers the
  two that show forms (turned on just by <c>uses Vcl.MenuActions</c>):

    package: loads a package (.fpl), creates a form in it and shows it (<c>TFormManager</c>).
      { "id": "orders", "caption": "주문", "action": "package", "package": "OrderPkg", "form": "OrderScreen" }
      "mode": "modeless" (default) | "modal" · "title": window title · "multiple": if true, opens again even if open
      Using "screen": "screenID" instead of <c>package</c>/<c>form</c> opens a screen registered with
      <c>TFormManager.RegisterScreen</c>.

    form: creates a form built into the exe and shows it.
      { "id": "settings", "caption": "설정", "action": "form", "form": "TSettingsForm", "mode": "modal" }
      The form is a class name registered with <c>RegisterClass</c> or a name registered with
      <see cref="TMenuActions.RegisterForm"/>.

  If the shown form implements <see cref="IMenuTarget"/> (<c>Vcl.MenuForms</c>), just before showing it receives the
  clicked item's information (including free keys) through <c>MenuOpened</c>: this is how a form reads its parameters
  from the item JSON.
*****************************************************************************)
unit Vcl.MenuActions;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Vcl.WinForms,
  Vcl.MenuManager,
  Vcl.MenuForms;
{$ENDREGION}

resourcestring
  SMenuActionKeyMissingFormat = '메뉴 "%s": action "%s" 에는 "%s" 키가 필요합니다.';
  SMenuActionFormUnknownFormat = '메뉴 "%s": 내장 폼 "%s" 을(를) 찾을 수 없습니다(RegisterClass 또는 RegisterForm).';

type
  /// <summary>Factory that creates a built-in form.</summary>
  TMenuFormFactory = reference to function: TWinForm;

  /// <summary>
  ///   Package form and built-in form actions. A static class: do not create it.
  /// </summary>
  TMenuActions = class sealed
  strict private
    class var FFactories: TDictionary<string, TMenuFormFactory>;
    class constructor Create;
    class destructor Destroy;
    class procedure OpenPackage(const AInfo: TMenuInfo; ASource: TObject); static;
    class procedure OpenBuiltIn(const AInfo: TMenuInfo; ASource: TObject); static;
    class function  CreateBuiltIn(const AInfo: TMenuInfo): TWinForm; static;
  public
    /// <summary>
    ///   Registers a built-in form factory by name (the <c>form</c> value of <c>action: "form"</c>). Without
    ///   registering, form classes registered with <c>RegisterClass</c> are found by class name (also the name without
    ///   the <c>T</c>).
    /// </summary>
    class procedure RegisterForm(const AName: string; const AFactory: TMenuFormFactory); static;
    /// <summary>
    ///   Registers the <c>package</c> and <c>form</c> actions with <c>TMenuManager</c>. The initialization of this unit
    ///   already calls it, so normally there is no need.
    /// </summary>
    class procedure Install; static;
    /// <summary>Removes the registered actions (called on unit finalization).</summary>
    class procedure Uninstall; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.ModuleManager;
{$ENDREGION}

{$REGION 'TMenuActions'}

class constructor TMenuActions.Create;
begin
  FFactories := TDictionary<string, TMenuFormFactory>.Create;
end;

class destructor TMenuActions.Destroy;
begin
  FreeAndNil(FFactories);
end;

class procedure TMenuActions.RegisterForm(const AName: string; const AFactory: TMenuFormFactory);
begin
  FFactories.AddOrSetValue(LowerCase(AName), AFactory);
end;

class procedure TMenuActions.Install;
begin
  TMenuManager.Instance.RegisterAction('package', OpenPackage);
  TMenuManager.Instance.RegisterAction('form', OpenBuiltIn);
end;

class procedure TMenuActions.Uninstall;
begin
  if TMenuManager.Instance <> nil then
  begin
    TMenuManager.Instance.UnregisterAction('package');
    TMenuManager.Instance.UnregisterAction('form');
  end;
end;

class procedure TMenuActions.OpenPackage(const AInfo: TMenuInfo; ASource: TObject);
begin
  var LScreen := AInfo.Str('screen');
  var LPackage := AInfo.Str('package');
  var LFormName := AInfo.Str('form');
  if (LScreen = '') and (LPackage = '') then
  begin
    raise EMenuError.Create(SRes(@SMenuActionKeyMissingFormat, [AInfo.Id, 'package', 'package']));
  end;

  if (LScreen = '') and (LFormName = '') then
  begin
    raise EMenuError.Create(SRes(@SMenuActionKeyMissingFormat, [AInfo.Id, 'package', 'form']));
  end;

  { 이미 떠 있으면 앞으로 — 새로 만들지 않는다. }
  if TMenuForms.BringExisting(AInfo) then
  begin
    Exit;
  end;

  if TMenuForms.IsModal(AInfo) then
  begin
    if LScreen <> '' then
    begin
      var LResolved := TFormManager.Instance.GetScreenInfo(LScreen);
      LPackage := LResolved.PackageName;
      LFormName := LResolved.FormName;
    end;

    var LInfo := AInfo;
    TFormManager.Instance.ShowModalForm(LPackage, LFormName,
      procedure(AForm: TWinForm)
      begin
        TMenuForms.Prepare(LInfo, AForm);
      end);
    Exit;
  end;

  var LForm: TWinForm;
  if LScreen <> '' then
  begin
    LForm := TFormManager.Instance.OpenScreen(LScreen);
  end
  else
  begin
    LForm := TFormManager.Instance.Open(LPackage, LFormName);
  end;

  TMenuForms.Present(AInfo, LForm);
end;

class function TMenuActions.CreateBuiltIn(const AInfo: TMenuInfo): TWinForm;
var
  LFactory: TMenuFormFactory;
begin
  var LName := AInfo.Str('form');
  if LName = '' then
  begin
    raise EMenuError.Create(SRes(@SMenuActionKeyMissingFormat, [AInfo.Id, 'form', 'form']));
  end;

  if FFactories.TryGetValue(LowerCase(LName), LFactory) then
  begin
    Exit(LFactory());
  end;

  { 등록된 클래스 — 'TSettingsForm' 도 'SettingsForm' 도 받는다. }
  var LClass := GetClass(LName);
  if LClass = nil then
  begin
    LClass := GetClass('T' + LName);
  end;

  if (LClass = nil) or not LClass.InheritsFrom(TWinForm) then
  begin
    raise EMenuError.Create(SRes(@SMenuActionFormUnknownFormat, [AInfo.Id, LName]));
  end;

  Result := TWinFormClass(LClass).Create(nil);
end;

class procedure TMenuActions.OpenBuiltIn(const AInfo: TMenuInfo; ASource: TObject);
begin
  if TMenuForms.BringExisting(AInfo) then
  begin
    Exit;
  end;

  TMenuForms.Present(AInfo, CreateBuiltIn(AInfo));
end;
{$ENDREGION}

initialization
  TMenuActions.Install;

finalization
  { 주의: 이 패키지가 내려가기 전에 등록을 뺀다 — 처리기의 해제 코드는 이 패키지 안에 있어, 관리자(vclctrls)가 나중에
    사전을 비우다 사라진 코드를 부르면 접근 위반이다(디자인 호스트가 패키지를 내릴 때 죽던 원인). }
  TMenuActions.Uninstall;

end.
