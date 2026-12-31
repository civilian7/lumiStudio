/// <summary>
///   Picks the owner window when a layer that does not draw screens (above rtl, below VCL) opens Windows windows
///   (message box, credentials, Windows Hello, shell).
/// </summary>
/// <remarks>
///   <c>GetActiveWindow</c> is 0 when another program is in front. A window without an owner can go behind the app's
///   window, and a message box does not block the windows behind it either. In apps with VCL, the same owner as modal
///   forms (<c>Vcl.Base.Forms.DialogOwnerWindow</c>) is used.
///   This unit has no initialization section: units used only by packages loaded at run time might not run it.
/// </remarks>
unit System.DialogOwner;

interface

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

type
  /// <summary>Owner window of the dialog about to appear. 0 if there is no visible window.</summary>
  TDialogOwnerFunc = function: HWND;

var
  /// <summary>Function that picks the owner. VCL installs it when loaded and removes it when unloaded. Without it, the
///   active window.</summary>
  DialogOwnerHook: TDialogOwnerFunc = nil;

/// <summary>Picks the owner window of a dialog about to appear on this thread.</summary>
/// <param name="AWindow">Window chosen by the caller. Returned as is if not 0.</param>
/// <returns>Owner window. 0 if there is nothing to pick.</returns>
/// <remarks>
///   Warning: off the main thread the hook is not called and the thread's active window (usually 0) is used. If a main
///   thread window is made the owner, Windows waits for the main thread to respond so it can block that window. If the
///   main thread is waiting for this thread, both hang.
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
