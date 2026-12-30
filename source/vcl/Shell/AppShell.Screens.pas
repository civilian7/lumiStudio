unit AppShell.Screens;

/// <summary>
///   Screen registry. Knows only what to create by screen code; <b>the app decides where to put it</b>.
/// </summary>
/// <remarks>
///   <para>Warning: <b>the time of opening is the real gate.</b> Hiding from the menu is UX, and <c>OpenScreen</c> is
///   also called from code, favorites, recent items and the command palette.</para>
///   <para>Warning: <b>does not track open instances</b>: handling duplicate opening is the app shell's job.</para>
///   <para>Warning: <b>does not use VCL</b>: since the app decides what to put where, this unit only hands over one
///   <c>TComponent</c> and steps out.</para>
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Factory that creates one screen instance.</summary>
  /// <remarks>
  ///   Warning: <b>always return an instance: <c>nil</c> is a contract violation.</b> If you want to decide by condition
  ///   whether to create, do not branch inside the factory but move the condition into the screen permission
  ///   (<c>OpenScreen</c> looks at <c>paView</c> before opening).
  /// </remarks>
  TScreenFactory = reference to function: TComponent;

  /// <summary>App hook that puts a screen instance on screen.</summary>
  /// <remarks>
  ///   Warning: whether to put it as an MDI child, tab dock or modal is decided by the app inside this hook: this unit
  ///   does not take part.
  /// </remarks>
  TScreenOpenProc = reference to procedure(const ACode: string; AInstance: TComponent);

  /// <summary>Holder of the global settings of the screen registry.</summary>
  TScreens = class
  strict private
    class var FOnOpen: TScreenOpenProc;
    class var FOwner: TComponent;
  public
    /// <summary>App hook that puts a screen instance on screen. If not set, <c>OpenScreen</c> creates
    ///   the instance, frees it right away and returns <c>False</c>.</summary>
    class property OnOpen: TScreenOpenProc read FOnOpen write FOnOpen;
    /// <summary><c>Owner</c> to pass when creating a screen registered with the class overload.
    ///   If not specified, <c>nil</c>: the app that received <c>OnOpen</c> is responsible for the lifetime.</summary>
    class property Owner: TComponent read FOwner write FOwner;
  end;

/// <summary>Registers a component class under a screen code.</summary>
/// <param name="ACode">Screen code. Case-insensitive.</param>
/// <param name="AClass">Class to create with <c>AClass.Create(TScreens.Owner)</c> when opening.</param>
procedure RegisterScreen(const ACode: string; AClass: TComponentClass); overload;

/// <summary>Registers a factory under a screen code. Used when the way of creating must be controlled
/// directly.</summary>
/// <param name="ACode">Screen code. Case-insensitive.</param>
/// <param name="AFactory">Function that creates and returns an instance.</param>
procedure RegisterScreen(const ACode: string; const AFactory: TScreenFactory); overload;

/// <summary>Whether the screen code is registered.</summary>
function  ScreenRegistered(const ACode: string): Boolean;

/// <summary>All registered screen codes.</summary>
function  ScreenCodes: TArray<string>;

/// <summary>Finds the factory of a screen code: when only creating without permission check or <c>OnOpen</c> (app
/// shell screen registry).</summary>
/// <param name="ACode">Screen code. Case-insensitive.</param>
/// <param name="AFactory">Found factory.</param>
/// <returns><c>True</c> if registered.</returns>
/// <remarks>Warning: does not look at permissions. The caller passes the opening gate (<c>paView</c>) first.</remarks>
function  TryScreenFactory(const ACode: string; out AFactory: TScreenFactory): Boolean;

/// <summary>Opens a screen.</summary>
/// <param name="ACode">Screen code to open.</param>
/// <returns><c>True</c> means the instance was created and handed to <c>TScreens.OnOpen</c>.</returns>
/// <remarks>
///   <para>The order is (1) check registration → (2) <c>Allowed(ACode, paView)</c> → (3) run the factory → (4) call
///   <c>OnOpen</c>. Warning: the reason (2) comes before (3) is that refusing after creating would make it unclear who
///   frees the instance.</para>
///   <para>If any step fails, returns <c>False</c> and leaves a warning. If the factory raises an exception, it is
///   caught and logged: so that one menu click does not kill the app.</para>
/// </remarks>
function  OpenScreen(const ACode: string): Boolean;

resourcestring
  SScreensText1 = '화면 %s 가 이미 등록돼 있습니다 — 나중 등록이 이깁니다.';
  SScreensText2 = '화면 "%s" 는 등록되지 않았습니다.';
  SScreensText3 = '화면 "%s" 를 열 권한이 없습니다.';
  SScreensText4 = '화면 "%s" 를 만드는 중 예외가 발생했습니다 (%s: %s).';
  SScreensText5 = '화면 "%s" 의 팩토리가 인스턴스를 만들지 않았습니다(nil) — 팩토리 계약 위반입니다.';
  SScreensText6 = '화면 "%s" 를 만들었지만 앱이 AppShell.Screens.OnOpen 을 걸지 않아 얹을 곳이 없습니다 — 해제합니다.';
  SScreensText7 = '화면 "%s" 를 여는 중 예외가 발생했습니다 (%s: %s).';

implementation

{$REGION 'uses'}
uses
  AppShell.Permissions,
  System.Log,
  System.Lang;
{$ENDREGION}

const
  LOG_TAG = 'AUTHZ';

var
  GScreens: TDictionary<string, TScreenFactory> = nil;

{ 화면코드는 대소문자를 가리지 않는다 — AppShell.Permissions.TPermissionSnapshot.NormScreen 과 같은
  규칙이다. 여기서 어긋나면 등록과 권한이 서로 다른 키를 보게 된다. }
function NormCode(const ACode: string): string;
begin
  { 주의: 규칙을 여기서 다시 쓰지 않는다 — 권한표(AppShell.Permissions)와 어긋나면 등록과 판정이 다른 키를
    보게 되고, 그러면 권한이 통째로 사라진다. }
  Result := NormScreenCode(ACode);
end;

procedure RegisterScreen(const ACode: string; AClass: TComponentClass);
var
  { 주의: 클로저가 캡처하므로 var 블록이다 — 인라인 변수를 캡처하면 컴파일 에러가 난다. }
  LClass: TComponentClass;
begin
  LClass := AClass;

  RegisterScreen(ACode,
    function: TComponent
    begin
      Result := LClass.Create(TScreens.Owner);
    end);
end;

procedure RegisterScreen(const ACode: string; const AFactory: TScreenFactory);
begin
  var LKey := NormCode(ACode);

  { 주의: <b>덮어쓰기를 조용히 하지 않는다.</b> 두 폼 유닛이 같은 화면코드로 등록하면 이기는
    쪽이 <b>링크 순서에 따라 갈리고</b> 아무 흔적도 남지 않는다 — 화면이 엉뚱하게 열리는데
    코드를 아무리 읽어도 이유가 없다. 이 유닛의 다른 실패는 전부 경고를 남긴다. }
  if GScreens.ContainsKey(LKey) then
  begin
    TLog.Instance.Warn(SRes(@SScreensText1, [LKey]), LOG_TAG);
  end;

  GScreens.AddOrSetValue(LKey, AFactory);
end;

function ScreenRegistered(const ACode: string): Boolean;
begin
  Result := GScreens.ContainsKey(NormCode(ACode));
end;

function ScreenCodes: TArray<string>;
begin
  Result := GScreens.Keys.ToArray;
end;

function TryScreenFactory(const ACode: string; out AFactory: TScreenFactory): Boolean;
begin
  Result := GScreens.TryGetValue(NormCode(ACode), AFactory);
end;

function OpenScreen(const ACode: string): Boolean;
begin
  Result := False;

  var LFactory: TScreenFactory;
  if not GScreens.TryGetValue(NormCode(ACode), LFactory) then
  begin
    TLog.Instance.Warn(SRes(@SScreensText2, [ACode]), LOG_TAG);
    Exit;
  end;

  if not Allowed(ACode, paView) then
  begin
    TLog.Instance.Warn(SRes(@SScreensText3, [ACode]), LOG_TAG);
    Exit;
  end;

  var LInstance: TComponent;
  try
    LInstance := LFactory();
  except
    on E: Exception do
    begin
      TLog.Instance.Error(
        SRes(@SScreensText4, [ACode, E.ClassName, E.Message]),
        LOG_TAG);
      Exit;
    end;
  end;

  { 주의: 계약상 여기 오면 안 된다(TScreenFactory 는 인스턴스를 돌려주기로 한다).
    그래도 막는 이유는, nil 을 앱 훅으로 그냥 흘려보내면 앱 코드 안에서 죽어 스택이
    앱을 가리키고 「팩토리가 nil 을 줬다」는 사실이 아무 데도 남지 않기 때문이다.
    여기서 걸러 경고를 남기면 원인이 로그에 남는다. }
  if not Assigned(LInstance) then
  begin
    TLog.Instance.Warn(SRes(@SScreensText5, [ACode]), LOG_TAG);
    Exit;
  end;

  if not Assigned(TScreens.OnOpen) then
  begin
    FreeAndNil(LInstance);
    TLog.Instance.Warn(
      SRes(@SScreensText6, [ACode]), LOG_TAG);
    Exit;
  end;

  { 주의: 앱 훅의 예외도 여기서 멈춘다 — 메뉴 클릭 하나가 앱을 죽이면 안 된다. 앱이 주인을 정하지 않았으면
    (Owner = nil) 아무도 해제하지 않으므로 여기서 해제한다. }
  try
    TScreens.OnOpen(ACode, LInstance);
  except
    on E: Exception do
    begin
      if LInstance.Owner = nil then
      begin
        FreeAndNil(LInstance);
      end;

      TLog.Instance.Error(
        SRes(@SScreensText7, [ACode, E.ClassName, E.Message]),
        LOG_TAG);
      Exit;
    end;
  end;

  Result := True;
end;

var
  ScreensResStrings: array[0..6] of TResStringItem;

initialization
  ScreensResStrings[0].Res := @SScreensText1; ScreensResStrings[0].Name := 'SScreensText1';
  ScreensResStrings[1].Res := @SScreensText2; ScreensResStrings[1].Name := 'SScreensText2';
  ScreensResStrings[2].Res := @SScreensText3; ScreensResStrings[2].Name := 'SScreensText3';
  ScreensResStrings[3].Res := @SScreensText4; ScreensResStrings[3].Name := 'SScreensText4';
  ScreensResStrings[4].Res := @SScreensText5; ScreensResStrings[4].Name := 'SScreensText5';
  ScreensResStrings[5].Res := @SScreensText6; ScreensResStrings[5].Name := 'SScreensText6';
  ScreensResStrings[6].Res := @SScreensText7; ScreensResStrings[6].Name := 'SScreensText7';
  RegisterLangStrings('AppShell.Screens', ScreensResStrings);
  GScreens := TDictionary<string, TScreenFactory>.Create;

finalization
  UnregisterLangStrings(ScreensResStrings);
  FreeAndNil(GScreens);

end.
