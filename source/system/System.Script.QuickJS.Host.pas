unit System.Script.QuickJS.Host;

/// <summary>
///   Installs the host (Delphi app) integration API as the JS global object <c>host</c>.
/// </summary>
/// <remarks>
///   Does not change lumiquickjs.dll (C). Works without VCL dependency using only pure RTL/Winapi/System.Log (the
///   FBScript package requires only rtl + FBCore).
///   Provides:
///   <code>
///     host.log.info('msg'); host.log.error('err');  // recorded with System.Log TLog.Instance
///     host.clipboard.writeText('x'); host.clipboard.readText();
///     host.store.set('k','v'); host.store.get('k'); host.store.has('k'); host.store.delete('k');
///     host.alert('message'); const yes = host.confirm('ok?');
///   </code>
///   host.store is an in-memory KV kept for the process lifetime (not persistent).
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.Script.QuickJS.Api;
{$ENDREGION}

/// <summary>
///   Installs the global <c>host</c> object into the given context.
/// </summary>
/// <param name="ACtx">Target QuickJS context</param>
procedure InstallHost(ACtx: PJSContext);

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.DialogOwner,
  Winapi.Windows,
  Win32.System.Ole,   // CF_UNICODETEXT
  System.Log;
{$ENDREGION}

var
  { 주의: 프로세스 하나에 하나다 — 여러 스레드의 엔진이 함께 쓰므로 TMonitor 로 잠근다. }
  GStore: TDictionary<string, string>;

// ---------------------------------------------------------------------------
//  내부 헬퍼
// ---------------------------------------------------------------------------

{ JS 값을 문자열로. 변환이 던지면(toString 이 throw) False — 그때 예외는 컨텍스트에 걸려 있으므로
  호출측은 JS_EXCEPTION 을 돌려 그대로 올려야 한다.
  주의: 길이를 받아 자른다 — PAnsiChar 로 읽으면 첫 NUL 에서 끊긴다. }
function TryArgStr(ACtx: PJSContext; AVal: JSValueConst; out AText: string): Boolean;
var
  LPtr: PAnsiChar;
  LLen: NativeUInt;
  LUtf8: UTF8String;
begin
  LPtr := JS_ToCStringLen(ACtx, @LLen, AVal);
  if LPtr = nil then
  begin
    AText := '';
    Exit(False);
  end;

  try
    SetString(LUtf8, LPtr, LLen);
    AText := UTF8ToString(LUtf8);
  finally
    JS_FreeCString(ACtx, LPtr);
  end;

  Result := True;
end;

function NewStr(ACtx: PJSContext; const AStr: string): JSValue;
var
  LUtf8: UTF8String;
begin
  LUtf8 := UTF8String(AStr);
  Result := JS_NewStringLen(ACtx, PAnsiChar(LUtf8), NativeUInt(Length(LUtf8)));
end;

function ArgAt(AArgv: PJSValueConst; AIndex: Integer): JSValue; inline;
type
  PJSValueItem = ^JSValue;
begin
  // 포인터 산술 — PJSValueArray[0..0] 인덱싱의 range check(ERangeError) 회피
  Result := PJSValueItem(PByte(AArgv) + AIndex * SizeOf(JSValue))^;
end;

// ---------------------------------------------------------------------------
//  클립보드 (Winapi 직접 — VCL 의존 회피)
// ---------------------------------------------------------------------------

function ClipboardGetText: string;
var
  LHandle: THandle;
  LPtr: Pointer;
begin
  Result := '';
  if not OpenClipboard(0) then
    Exit;

  try
    LHandle := GetClipboardData(CF_UNICODETEXT);
    if LHandle <> 0 then
    begin
      LPtr := GlobalLock(LHandle);
      if LPtr <> nil then
      begin
        try
          Result := PWideChar(LPtr);
        finally
          GlobalUnlock(LHandle);
        end;
      end;
    end;
  finally
    CloseClipboard;
  end;
end;

procedure ClipboardSetText(const AText: string);
var
  LHandle: THandle;
  LPtr: Pointer;
  LSize: Integer;
begin
  if not OpenClipboard(0) then
    Exit;

  try
    EmptyClipboard;
    LSize := (Length(AText) + 1) * SizeOf(WideChar);
    LHandle := GlobalAlloc(GMEM_MOVEABLE, LSize);
    if LHandle <> 0 then
    begin
      LPtr := GlobalLock(LHandle);
      if LPtr <> nil then
      begin
        Move(PWideChar(AText)^, LPtr^, LSize);
        GlobalUnlock(LHandle);
        SetClipboardData(CF_UNICODETEXT, LHandle);
      end;
    end;
  finally
    CloseClipboard;
  end;
end;

// ---------------------------------------------------------------------------
//  host.log.* (magic = 레벨) → System.Log
// ---------------------------------------------------------------------------

function HostLog(ctx: PJSContext; this_val: JSValueConst; argc: Integer;
  argv: PJSValueConst; magic: Integer): JSValue; cdecl;
var
  LText: string;
begin
  LText := '';
  if (argc >= 1) and not TryArgStr(ctx, ArgAt(argv, 0), LText) then
    Exit(JS_EXCEPTION);

  case magic of
    0: TLog.Instance.Trace(LText, 'JS');
    1: TLog.Instance.Debug(LText, 'JS');
    2: TLog.Instance.Info(LText, 'JS');
    3: TLog.Instance.Warn(LText, 'JS');
    4: TLog.Instance.Error(LText, 'JS');
    5: TLog.Instance.Fatal(LText, 'JS');
  end;

  Result := JS_UNDEFINED;
end;

// ---------------------------------------------------------------------------
//  host.clipboard.*
// ---------------------------------------------------------------------------

function HostClipRead(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
begin
  Result := NewStr(ctx, ClipboardGetText);
end;

function HostClipWrite(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
var
  LText: string;
begin
  if argc >= 1 then
  begin
    if not TryArgStr(ctx, ArgAt(argv, 0), LText) then
      Exit(JS_EXCEPTION);

    ClipboardSetText(LText);
  end;

  Result := JS_UNDEFINED;
end;

// ---------------------------------------------------------------------------
//  host.store.* (메모리 KV)
// ---------------------------------------------------------------------------

function HostStoreGet(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
var
  LKey: string;
  LVal: string;
begin
  if argc < 1 then
  begin
    Result := JS_NULL;
    Exit;
  end;

  if not TryArgStr(ctx, ArgAt(argv, 0), LKey) then
    Exit(JS_EXCEPTION);

  TMonitor.Enter(GStore);
  try
    if not GStore.TryGetValue(LKey, LVal) then
      Exit(JS_NULL);
  finally
    TMonitor.Exit(GStore);
  end;

  Result := NewStr(ctx, LVal);
end;

function HostStoreSet(ctx: PJSContext; this_val: JSValueConst; argc: Integer;
  argv: PJSValueConst): JSValue; cdecl;
var
  LKey, LVal: string;
begin
  if argc >= 2 then
  begin
    if not TryArgStr(ctx, ArgAt(argv, 0), LKey) or not TryArgStr(ctx, ArgAt(argv, 1), LVal) then
      Exit(JS_EXCEPTION);

    TMonitor.Enter(GStore);
    try
      GStore.AddOrSetValue(LKey, LVal);
    finally
      TMonitor.Exit(GStore);
    end;
  end;

  Result := JS_UNDEFINED;
end;

function HostStoreDelete(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
var
  LKey: string;
begin
  if argc >= 1 then
  begin
    if not TryArgStr(ctx, ArgAt(argv, 0), LKey) then
      Exit(JS_EXCEPTION);

    TMonitor.Enter(GStore);
    try
      GStore.Remove(LKey);
    finally
      TMonitor.Exit(GStore);
    end;
  end;

  Result := JS_UNDEFINED;
end;

function HostStoreHas(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
var
  LKey: string;
  LHas: Boolean;
begin
  if argc < 1 then
    Exit(JS_NewBool(ctx, False));

  if not TryArgStr(ctx, ArgAt(argv, 0), LKey) then
    Exit(JS_EXCEPTION);

  TMonitor.Enter(GStore);
  try
    LHas := GStore.ContainsKey(LKey);
  finally
    TMonitor.Exit(GStore);
  end;

  Result := JS_NewBool(ctx, LHas);
end;

// ---------------------------------------------------------------------------
//  host.alert / host.confirm
// ---------------------------------------------------------------------------

function HostAlert(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
var
  LMsg: string;
begin
  LMsg := '';
  if (argc >= 1) and not TryArgStr(ctx, ArgAt(argv, 0), LMsg) then
    Exit(JS_EXCEPTION);

  MessageBoxW(OwnerForDialog, PWideChar(LMsg), 'Script', MB_OK or MB_ICONINFORMATION);
  Result := JS_UNDEFINED;
end;

function HostConfirm(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
var
  LMsg: string;
begin
  LMsg := '';
  if (argc >= 1) and not TryArgStr(ctx, ArgAt(argv, 0), LMsg) then
    Exit(JS_EXCEPTION);

  Result := JS_NewBool(ctx, MessageBoxW(OwnerForDialog, PWideChar(LMsg), 'Script', MB_YESNO or MB_ICONQUESTION) = IDYES);
end;

// ---------------------------------------------------------------------------
//  InstallHost
// ---------------------------------------------------------------------------

procedure InstallHost(ACtx: PJSContext);
var
  LGlobal: JSValue;
  LHost: JSValue;
  LLog: JSValue;
  LClip: JSValue;
  LStore: JSValue;
begin
  LGlobal := JS_GetGlobalObject(ACtx);
  LHost := JS_NewObject(ACtx);

  // host.log.*
  LLog := JS_NewObject(ACtx);
  JS_SetPropertyStr(ACtx, LLog, 'trace', JS_NewCFunction2(ACtx, TJSCFunction(@HostLog), 'trace', 1, JS_CFUNC_generic_magic, 0));
  JS_SetPropertyStr(ACtx, LLog, 'debug', JS_NewCFunction2(ACtx, TJSCFunction(@HostLog), 'debug', 1, JS_CFUNC_generic_magic, 1));
  JS_SetPropertyStr(ACtx, LLog, 'info',  JS_NewCFunction2(ACtx, TJSCFunction(@HostLog), 'info',  1, JS_CFUNC_generic_magic, 2));
  JS_SetPropertyStr(ACtx, LLog, 'warn',  JS_NewCFunction2(ACtx, TJSCFunction(@HostLog), 'warn',  1, JS_CFUNC_generic_magic, 3));
  JS_SetPropertyStr(ACtx, LLog, 'error', JS_NewCFunction2(ACtx, TJSCFunction(@HostLog), 'error', 1, JS_CFUNC_generic_magic, 4));
  JS_SetPropertyStr(ACtx, LLog, 'fatal', JS_NewCFunction2(ACtx, TJSCFunction(@HostLog), 'fatal', 1, JS_CFUNC_generic_magic, 5));
  JS_SetPropertyStr(ACtx, LHost, 'log', LLog);

  // host.clipboard.*
  LClip := JS_NewObject(ACtx);
  JS_SetPropertyStr(ACtx, LClip, 'readText',  JS_NewCFunction(ACtx, @HostClipRead,  'readText',  0));
  JS_SetPropertyStr(ACtx, LClip, 'writeText', JS_NewCFunction(ACtx, @HostClipWrite, 'writeText', 1));
  JS_SetPropertyStr(ACtx, LHost, 'clipboard', LClip);

  // host.store.*
  LStore := JS_NewObject(ACtx);
  JS_SetPropertyStr(ACtx, LStore, 'get',    JS_NewCFunction(ACtx, @HostStoreGet,    'get',    1));
  JS_SetPropertyStr(ACtx, LStore, 'set',    JS_NewCFunction(ACtx, @HostStoreSet,    'set',    2));
  JS_SetPropertyStr(ACtx, LStore, 'delete', JS_NewCFunction(ACtx, @HostStoreDelete, 'delete', 1));
  JS_SetPropertyStr(ACtx, LStore, 'has',    JS_NewCFunction(ACtx, @HostStoreHas,    'has',    1));
  JS_SetPropertyStr(ACtx, LHost, 'store', LStore);

  // host.alert / host.confirm
  JS_SetPropertyStr(ACtx, LHost, 'alert',   JS_NewCFunction(ACtx, @HostAlert,   'alert',   1));
  JS_SetPropertyStr(ACtx, LHost, 'confirm', JS_NewCFunction(ACtx, @HostConfirm, 'confirm', 1));

  JS_SetPropertyStr(ACtx, LGlobal, 'host', LHost);
  JS_FreeValue(ACtx, LGlobal);
end;

initialization
  GStore := TDictionary<string, string>.Create;

finalization
  FreeAndNil(GStore);

end.
