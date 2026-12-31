/// <summary>
///   What the units that call Windows COM share. Apps rarely need to use it directly.
/// </summary>
unit System.ComCalls;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Win32.Foundation;
{$ENDREGION}

/// <summary>
///   Calls with COM ready. If the calling thread has already initialized it, it is used as is whatever the mode.
/// </summary>
/// <remarks>Interfaces held by <c>AWork</c> must be released when leaving it: do not keep them in outer variables.</remarks>
procedure InCom(const AWork: TProc);

/// <summary>Moves a received BSTR into a string and frees it.</summary>
function TakeBstr(var ARaw: BSTR): string;

/// <summary>BSTR to pass. Use only while the string is alive.</summary>
function AsBstr(const AText: WideString): BSTR;

/// <summary>Windows text and number of an HRESULT.</summary>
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
