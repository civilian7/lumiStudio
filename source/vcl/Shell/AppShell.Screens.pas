unit AppShell.Screens;

/// <summary>
///   화면 레지스트리. 화면코드로 무엇을 만들지만 알고, <b>어디에 얹을지는 앱이 정한다</b>.
/// </summary>
/// <remarks>
///   <para>주의: <b>여는 시점이 진짜 관문이다.</b> 메뉴에서 숨기는 것은 UX이고
///   <c>OpenScreen</c> 은 코드·즐겨찾기·최근 항목·명령 팔레트에서도 불린다.</para>
///   <para>주의: <b>열린 인스턴스를 추적하지 않는다</b> — 중복 열기 처리는 앱 셸의 일이다.</para>
///   <para>주의: <b>VCL 을 uses 하지 않는다</b> — 무엇을 어디에 얹을지는 앱이 정하므로, 이 유닛은
///   <c>TComponent</c> 한 장만 넘겨주고 빠진다.</para>
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>화면 인스턴스 하나를 만드는 팩토리.</summary>
  /// <remarks>
  ///   주의: <b>반드시 인스턴스를 돌려준다 — <c>nil</c> 은 계약 위반이다.</b> 조건에 따라
  ///   만들지 말지를 정하고 싶다면 팩토리 안에서 가르지 말고, 그 조건을 화면 권한으로
  ///   옮긴다(<c>OpenScreen</c> 이 열기 전에 <c>paView</c> 를 본다).
  /// </remarks>
  TScreenFactory = reference to function: TComponent;

  /// <summary>화면 인스턴스를 화면에 얹는 앱 훅.</summary>
  /// <remarks>
  ///   주의: MDI 자식·탭 도킹·모달 중 무엇으로 얹을지는 이 훅 안에서 앱이 정한다 — 이 유닛은
  ///   관여하지 않는다.
  /// </remarks>
  TScreenOpenProc = reference to procedure(const ACode: string; AInstance: TComponent);

  /// <summary>화면 레지스트리의 전역 설정 홀더.</summary>
  TScreens = class
  strict private
    class var FOnOpen: TScreenOpenProc;
    class var FOwner: TComponent;
  public
    /// <summary>화면 인스턴스를 화면에 얹는 앱 훅. 걸지 않으면 <c>OpenScreen</c> 은
    ///   인스턴스를 만든 뒤 곧바로 해제하고 <c>False</c> 를 돌려준다.</summary>
    class property OnOpen: TScreenOpenProc read FOnOpen write FOnOpen;
    /// <summary>클래스 오버로드로 등록한 화면을 생성할 때 넘길 <c>Owner</c>.
    ///   지정하지 않으면 <c>nil</c> — 수명은 <c>OnOpen</c> 을 받은 앱이 진다.</summary>
    class property Owner: TComponent read FOwner write FOwner;
  end;

/// <summary>화면코드에 컴포넌트 클래스를 등록한다.</summary>
/// <param name="ACode">화면코드. 대소문자를 가리지 않는다.</param>
/// <param name="AClass">열 때 <c>AClass.Create(TScreens.Owner)</c> 로 생성할 클래스.</param>
procedure RegisterScreen(const ACode: string; AClass: TComponentClass); overload;

/// <summary>화면코드에 팩토리를 등록한다. 생성 방식을 직접 통제해야 할 때 쓴다.</summary>
/// <param name="ACode">화면코드. 대소문자를 가리지 않는다.</param>
/// <param name="AFactory">인스턴스를 만들어 돌려주는 함수.</param>
procedure RegisterScreen(const ACode: string; const AFactory: TScreenFactory); overload;

/// <summary>화면코드가 등록돼 있는가.</summary>
function  ScreenRegistered(const ACode: string): Boolean;

/// <summary>등록된 모든 화면코드.</summary>
function  ScreenCodes: TArray<string>;

/// <summary>화면코드의 팩토리를 찾는다 — 권한 검사·<c>OnOpen</c> 없이 만들기만 할 때(앱 셸 화면 레지스트리).</summary>
/// <param name="ACode">화면코드. 대소문자를 가리지 않는다.</param>
/// <param name="AFactory">찾은 팩토리.</param>
/// <returns>등록돼 있으면 <c>True</c>.</returns>
/// <remarks>주의: 권한을 보지 않는다. 여는 관문(<c>paView</c>)은 부르는 쪽이 먼저 지난다.</remarks>
function  TryScreenFactory(const ACode: string; out AFactory: TScreenFactory): Boolean;

/// <summary>화면을 연다.</summary>
/// <param name="ACode">열 화면코드.</param>
/// <returns><c>True</c> 면 인스턴스를 만들어 <c>TScreens.OnOpen</c> 에 넘겼다.</returns>
/// <remarks>
///   <para>순서는 ①등록 확인 → ②<c>Allowed(ACode, paView)</c> → ③팩토리 실행 →
///   ④<c>OnOpen</c> 호출이다. 주의: ②가 ③보다 먼저인 이유는, 만들고 나서 거부하면 그
///   인스턴스를 누가 해제할지가 애매해지기 때문이다.</para>
///   <para>어느 단계든 실패하면 <c>False</c> 를 돌려주고 경고를 남긴다. 팩토리가 예외를
///   던지면 잡아 로그에 남긴다 — 메뉴 클릭 한 번이 앱을 죽이지 않게 한다.</para>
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
