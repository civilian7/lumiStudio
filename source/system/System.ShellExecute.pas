/// <summary>
///   문서·URL·실행 파일을 셸에 넘겨 연결된 프로그램으로 엽니다(<c>ShellOpen</c>).
/// </summary>
/// <remarks>
///   Windows 셸의 것(동사·<c>SW_*</c>·소유 창)이라 rtl 이 아니라 rtlwinx 에 있습니다 — rtl 은 어느 OS 에서나 같은 소스다
///   (docs\design\rtl-layering.md).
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
  /// <summary>셸 「열기」 요청의 결과 구분.</summary>
  TShellExecuteStatus = (
    sesOK,
    sesEmptyTarget,
    sesVirtualFolder,
    sesFailed
  );

  /// <summary><c>TShellExecuteStatus</c> 를 사람이 읽을 문구로 바꿉니다.</summary>
  TShellExecuteStatusHelper = record helper for TShellExecuteStatus
    /// <summary>상태를 설명하는 한 줄 문구를 반환합니다.</summary>
    /// <returns>UI·로그에 그대로 실을 수 있는 문장.</returns>
    function ToString: string;
  end;

  /// <summary>
  ///   <c>ShellOpen</c> 의 상세 결과. 성공 여부뿐 아니라 <b>왜 실패했는지</b>와
  ///   셸이 돌려준 원시 코드를 함께 담습니다.
  /// </summary>
  TShellExecuteResult = record
    /// <summary>결과 구분.</summary>
    Status: TShellExecuteStatus;
    /// <summary>
    ///   <c>ShellExecute</c> 가 돌려준 원시 값. 셸을 부르기도 전에 걸러진 경우(빈 대상·가상 폴더)는 0.
    /// </summary>
    Code: NativeUInt;
    /// <summary>성공 여부(<c>Status = sesOK</c>).</summary>
    function IsOK: Boolean;
    /// <summary>실패 사유 문구. 셸이 실패한 경우 원시 코드를 덧붙입니다.</summary>
    function ToString: string;
  end;

/// <summary>
///   문서·URL·실행 파일을 셸에 넘겨 연결된 프로그램으로 엽니다.
///   저장소 전체의 「열기」는 이 함수 하나를 거칩니다 — 동작을 바꿀 일이 생기면 여기만 고칩니다.
/// </summary>
/// <param name="ATarget">열 대상(파일 경로·URL·<c>mailto:</c> 등). 빈 문자열이면 아무 일도 하지 않고 False.</param>
/// <param name="AParams">대상이 실행 파일일 때 넘길 인자. 빈 문자열이면 넘기지 않습니다.</param>
/// <param name="ADirectory">작업 디렉터리. 빈 문자열이면 셸이 정합니다.</param>
/// <param name="AVerb">동사. 기본은 <c>'open'</c>. 빈 문자열이면 <b>대상의 기본 동사</b>를 씁니다.</param>
/// <param name="AShowCmd">창 표시 방식(<c>SW_*</c>).</param>
/// <param name="AOwner">오류 상자의 소유 창. 0 이면 대화상자의 주인 창(System.DialogOwner).</param>
/// <returns>열기에 성공했으면 True.</returns>
/// <remarks>
///   <para>주의: <b>가상 폴더(<c>::{GUID}</c>)는 경로가 아니므로 조용히 실패시킵니다.</b>
///   「내 PC」같은 셸 항목을 그대로 넘기면 셸이 엉뚱한 이름의 파일을 찾다 오류 상자를 띄운다.</para>
///
///   <para>주의: <b><c>ShellExecute</c> 는 32 이하를 오류 코드로 돌려준다</b>(레거시 규약 —
///   성공하면 32 를 넘는 인스턴스 핸들이다). 그 판정이 호출부마다 흩어져 있었고
///   더러는 아예 없었다. 이제 여기 한 곳에만 있다.</para>
/// </remarks>
function ShellOpen(const ATarget: string; const AParams: string = '';
  const ADirectory: string = ''; const AVerb: string = 'open';
  AShowCmd: Integer = SW_SHOWNORMAL; AOwner: HWND = 0): Boolean; overload;

/// <summary>
///   <c>ShellOpen</c> 와 같되 <b>실패 사유</b>를 함께 돌려줍니다.
/// </summary>
/// <param name="ATarget">열 대상(파일 경로·URL 등).</param>
/// <param name="AResult">결과 구분과 셸 원시 코드.</param>
/// <param name="AParams">대상이 실행 파일일 때 넘길 인자.</param>
/// <param name="ADirectory">작업 디렉터리.</param>
/// <param name="AVerb">동사. 빈 문자열이면 기본 동사.</param>
/// <param name="AShowCmd">창 표시 방식(<c>SW_*</c>).</param>
/// <param name="AOwner">오류 상자의 소유 창.</param>
/// <returns>열기에 성공했으면 True.</returns>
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
