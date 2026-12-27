/// <summary>
///   Windows 의 COM 을 부르는 유닛들이 함께 쓰는 것. 앱이 직접 쓸 일은 거의 없습니다.
/// </summary>
unit System.ComCalls;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Win32.Foundation;
{$ENDREGION}

/// <summary>
///   COM 이 준비된 채로 부른다. 부른 스레드가 이미 준비했으면 어느 방식이든 그대로 쓴다.
/// </summary>
/// <remarks><c>AWork</c> 가 쥔 인터페이스는 거기서 나올 때 놓여야 한다: 바깥 변수에 담아 두지 않는다.</remarks>
procedure InCom(const AWork: TProc);

/// <summary>받은 BSTR 을 글로 옮기고 놓는다.</summary>
function TakeBstr(var ARaw: BSTR): string;

/// <summary>넘길 BSTR. 글이 살아 있는 동안만 쓴다.</summary>
function AsBstr(const AText: WideString): BSTR;

/// <summary>HRESULT 의 Windows 글과 번호.</summary>
function ComErrorText(ACode: HRESULT): string;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Win32.System.Com;
{$ENDREGION}

procedure InCom(const AWork: TProc);
begin
  { 이미 다른 방식으로 준비한 스레드면(RPC_E_CHANGED_MODE) 닫지 않는다 }
  var Opened := CoInitializeEx(nil, COINIT_MULTITHREADED) >= 0;
  try
    AWork();
  finally
    if Opened then
      CoUninitialize;
  end;
end;

function TakeBstr(var ARaw: BSTR): string;
begin
  Result := '';
  if ARaw <> nil then
    SetString(Result, PWideChar(ARaw), SysStringLen(ARaw));
  SysFreeString(ARaw);
  ARaw := nil;
end;

function AsBstr(const AText: WideString): BSTR;
begin
  Result := BSTR(Pointer(AText));
end;

function ComErrorText(ACode: HRESULT): string;
begin
  Result := (SysErrorMessage(Integer(ACode)).Trim + ' (0x' + IntToHex(Cardinal(ACode), 8) + ')').Trim;
end;

end.
