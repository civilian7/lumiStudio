/// <summary>
///   Hands documents, URLs and executables to the shell to open with the associated program (<c>ShellOpen</c>).
/// </summary>
/// <remarks>
///   Being Windows shell things (verbs, <c>SW_*</c>, owner windows), it is in rtlwinx rather than rtl: rtl is the same
///   source on every OS (docs\design\rtl-layering.md).
/// </remarks>
unit System.ShellExecute;

interface

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

resourcestring
  SShellExecOK = '열었습니다';
  SShellExecEmptyTarget = '열 대상이 비어 있습니다';
  SShellExecVirtualFolder = '가상 폴더는 경로가 아니라 열 수 없습니다';
  SShellExecFailed = '셸이 열지 못했습니다';
  SUtilsShellExecuteCodeFormat = '%s(코드 %d)';

type
  /// <summary>Result classification of a shell "open" request.</summary>
  TShellExecuteStatus = (
    sesOK,
    sesEmptyTarget,
    sesVirtualFolder,
    sesFailed
  );

  /// <summary>Turns <c>TShellExecuteStatus</c> into human-readable text.</summary>
  TShellExecuteStatusHelper = record helper for TShellExecuteStatus
    /// <summary>Returns a one-line text describing the status.</summary>
    /// <returns>A sentence that can be put in the UI or log as is.</returns>
    function ToString: string;
  end;

  /// <summary>
  ///   Detailed result of <c>ShellOpen</c>. Holds not only success but why it failed and the raw code the shell
  ///   returned.
  /// </summary>
  TShellExecuteResult = record
    /// <summary>Result classification.</summary>
    Status: TShellExecuteStatus;
    /// <summary>
    ///   Raw value returned by <c>ShellExecute</c>. 0 if filtered out before calling the shell (empty target, virtual
    ///   folder).
    /// </summary>
    Code: NativeUInt;
    /// <summary>Success (<c>Status = sesOK</c>).</summary>
    function IsOK: Boolean;
    /// <summary>Failure reason text. Appends the raw code when the shell failed.</summary>
    function ToString: string;
  end;

/// <summary>
///   Passes a document, URL or executable to the shell, which opens it with the associated program.
///   Every "open" in the repository goes through this one function: if the behavior ever has to change, change it here.
/// </summary>
/// <param name="ATarget">What to open (file path, URL, <c>mailto:</c> and so on). If empty, does nothing and returns False.</param>
/// <param name="AParams">Arguments to pass when the target is an executable. Not passed if empty.</param>
/// <param name="ADirectory">Working directory. If empty, the shell decides.</param>
/// <param name="AVerb">Verb. The default is <c>'open'</c>. An empty string uses the target's default verb.</param>
/// <param name="AShowCmd">How the window is shown (<c>SW_*</c>).</param>
/// <param name="AOwner">Owner window of the error box. 0 means the dialog owner window (System.DialogOwner).</param>
/// <returns>True if opening succeeded.</returns>
/// <remarks>
///   <para>Warning: a virtual folder (<c>::{GUID}</c>) is not a path, so it is made to fail silently.
///   Passing a shell item such as "This PC" as it is makes the shell look for a file with a wrong name and show
///   an error box.</para>
///
///   <para>Warning: <c>ShellExecute</c> returns 32 or less as an error code (a legacy convention:
///   on success it is an instance handle greater than 32). That test used to be scattered over the callers,
///   and some had none at all. Now it is only here.</para>
/// </remarks>
function ShellOpen(const ATarget: string; const AParams: string = '';
  const ADirectory: string = ''; const AVerb: string = 'open';
  AShowCmd: Integer = SW_SHOWNORMAL; AOwner: HWND = 0): Boolean; overload;

/// <summary>
///   Same as <c>ShellOpen</c> but also returns the reason for failure.
/// </summary>
/// <param name="ATarget">What to open (file path, URL and so on).</param>
/// <param name="AResult">Result category and the raw shell code.</param>
/// <param name="AParams">Arguments to pass when the target is an executable.</param>
/// <param name="ADirectory">Working directory.</param>
/// <param name="AVerb">Verb. An empty string means the default verb.</param>
/// <param name="AShowCmd">How the window is shown (<c>SW_*</c>).</param>
/// <param name="AOwner">Owner window of the error box.</param>
/// <returns>True if opening succeeded.</returns>
function ShellOpen(const ATarget: string; out AResult: TShellExecuteResult;
  const AParams: string = ''; const ADirectory: string = ''; const AVerb: string = 'open';
  AShowCmd: Integer = SW_SHOWNORMAL; AOwner: HWND = 0): Boolean; overload;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DialogOwner,
  Winapi.ShellAPI,
  System.Lang;
{$ENDREGION}

function TShellExecuteStatusHelper.ToString: string;
begin
  case Self of
    sesOK:
      begin
        Result := SShellExecOK;
      end;
    sesEmptyTarget:
      begin
        Result := SShellExecEmptyTarget;
      end;
    sesVirtualFolder:
      begin
        Result := SShellExecVirtualFolder;
      end;
  else
    begin
      Result := SShellExecFailed;
    end;
  end;
end;

function TShellExecuteResult.IsOK: Boolean;
begin
  Result := Status = sesOK;
end;

function TShellExecuteResult.ToString: string;
begin
  Result := Status.ToString;
  if Status = sesFailed then
  begin
    Result := Format(SUtilsShellExecuteCodeFormat, [Result, Code]);
  end;
end;

function ShellOpen(const ATarget: string; const AParams: string;
  const ADirectory: string; const AVerb: string;
  AShowCmd: Integer; AOwner: HWND): Boolean;
var
  LResult: TShellExecuteResult;
begin
  Result := ShellOpen(ATarget, LResult, AParams, ADirectory, AVerb, AShowCmd, AOwner);
end;

function ShellOpen(const ATarget: string; out AResult: TShellExecuteResult;
  const AParams: string; const ADirectory: string; const AVerb: string;
  AShowCmd: Integer; AOwner: HWND): Boolean;

  // 빈 문자열은 nil 로 넘긴다 — 셸은 «없음»과 «빈 문자열»을 같게 다루지 않는다.
  function PCharOrNil(const AValue: string): PChar;
  begin
    if AValue = '' then
    begin
      Result := nil;
    end
    else
    begin
      Result := PChar(AValue);
    end;
  end;

begin
  AResult.Code := 0;

  if ATarget = '' then
  begin
    AResult.Status := sesEmptyTarget;
    Result := False;
    Exit;
  end;

  // 주의: 가상 폴더(::{GUID})는 경로가 아니므로 ShellExecute 로 열 수 없다 — 조용히 실패시킨다.
  //   그대로 넘기면 셸이 그 이름의 파일을 찾다 오류 상자를 띄운다.
  if ATarget.StartsWith('::') then
  begin
    AResult.Status := sesVirtualFolder;
    Result := False;
    Exit;
  end;

  AResult.Code := Winapi.ShellAPI.ShellExecute(OwnerForDialog(AOwner), PCharOrNil(AVerb), PChar(ATarget),
    PCharOrNil(AParams), PCharOrNil(ADirectory), AShowCmd);

  { 주의: 32 이하는 오류 코드다(ShellExecute 의 레거시 규약). 이 판정은 여기에만 둔다. }
  Result := AResult.Code > 32;

  if Result then
  begin
    AResult.Status := sesOK;
  end
  else
  begin
    AResult.Status := sesFailed;
  end;
end;

{ the messages in the current language }
var
  ShellExecuteResStrings: array[0..4] of TResStringItem;

initialization
  ShellExecuteResStrings[0].Res := @SShellExecOK; ShellExecuteResStrings[0].Name := 'SShellExecOK';
  ShellExecuteResStrings[1].Res := @SShellExecEmptyTarget; ShellExecuteResStrings[1].Name := 'SShellExecEmptyTarget';
  ShellExecuteResStrings[2].Res := @SShellExecVirtualFolder; ShellExecuteResStrings[2].Name := 'SShellExecVirtualFolder';
  ShellExecuteResStrings[3].Res := @SShellExecFailed; ShellExecuteResStrings[3].Name := 'SShellExecFailed';
  ShellExecuteResStrings[4].Res := @SUtilsShellExecuteCodeFormat; ShellExecuteResStrings[4].Name := 'SUtilsShellExecuteCodeFormat';
  RegisterLangStrings('System.ShellExecute', ShellExecuteResStrings);

finalization
  UnregisterLangStrings(ShellExecuteResStrings);

end.
