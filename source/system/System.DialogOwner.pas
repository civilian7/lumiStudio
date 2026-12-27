/// <summary>
///   화면을 그리지 않는 층(rtl 위, VCL 아래)이 Windows 의 창(메시지 상자, 자격 증명, Windows Hello, 셸)을 띄울 때 그 창의
///   주인을 고릅니다.
/// </summary>
/// <remarks>
///   <c>GetActiveWindow</c> 는 다른 프로그램이 앞에 있으면 0 입니다. 주인이 없는 창은 앱의 창 뒤로 갈 수 있고, 메시지 상자는
///   뒤의 창을 막지도 않습니다. VCL 이 있는 앱에서는 모달 폼과 같은 주인(<c>Vcl.Base.Forms.DialogOwnerWindow</c>)을 씁니다.
///   이 유닛에는 initialization 이 없습니다 — 실행 중에 적재한 패키지만 쓰는 유닛은 그것이 돌지 않을 수 있습니다.
/// </remarks>
unit System.DialogOwner;

interface

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

type
  /// <summary>지금 뜰 대화상자의 주인 창. 보이는 창이 없으면 0.</summary>
  TDialogOwnerFunc = function: HWND;

var
  /// <summary>주인을 고르는 함수. VCL 이 들어올 때 꽂고 내려갈 때 거둡니다. 없으면 활성 창입니다.</summary>
  DialogOwnerHook: TDialogOwnerFunc = nil;

/// <summary>이 스레드에서 뜰 대화상자의 주인 창을 고릅니다.</summary>
/// <param name="AWindow">부른 쪽이 정한 창. 0 이 아니면 그대로 돌려줍니다.</param>
/// <returns>주인 창. 고를 것이 없으면 0.</returns>
/// <remarks>
///   주의: 주 스레드가 아니면 훅을 부르지 않고 그 스레드의 활성 창(대개 0)입니다. 주 스레드의 창을 주인으로 쓰면
///   Windows 가 그 창을 막으려고 주 스레드의 응답을 기다립니다 — 주 스레드가 이 스레드를 기다리는 중이면 둘 다 멎는다.
/// </remarks>
function OwnerForDialog(AWindow: HWND = 0): HWND;

implementation

{$REGION 'uses'}
uses
  System.Classes;   // MainThreadID
{$ENDREGION}

function OwnerForDialog(AWindow: HWND): HWND;
begin
  Result := AWindow;
  if Result <> 0 then
  begin
    Exit;
  end;

  var LHook := DialogOwnerHook;
  Result := if Assigned(LHook) and (GetCurrentThreadId = MainThreadID) then LHook() else GetActiveWindow;
end;

end.
