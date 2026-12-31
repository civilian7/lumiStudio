{ ============================================================================
  Vcl.Shell.pas — FFI bindings for lumishell.dll (Win64)
  ============================================================================ }
unit Vcl.Shell;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils;
{$ENDREGION}

const
  RATA_OK         = 0;
  RATA_ERR_INVALID = -1;
  RATA_ERR_ARG    = -2;
  RATA_ERR_STATE  = -3;
  RATA_ERR_OS     = -4;
  RATA_ERR_IO     = -5;
  RATA_ERR_PANIC  = -99;

  RATA_INIT_LOG_FILE  = $01;
  RATA_INIT_LOG_DEBUG = $02;

  RATA_MOD_SHIFT = $01;
  RATA_MOD_CTRL  = $02;
  RATA_MOD_ALT   = $04;
  RATA_MOD_WIN   = $08;

  RATA_ATTR_BOLD      = $0001;
  RATA_ATTR_DIM       = $0002;
  RATA_ATTR_ITALIC    = $0004;
  RATA_ATTR_UNDERLINE = $0008;
  RATA_ATTR_BLINK     = $0010;
  RATA_ATTR_REVERSE   = $0020;
  RATA_ATTR_HIDDEN    = $0040;
  RATA_ATTR_STRIKE    = $0080;

  RATA_DEFAULT_FLAG = $80000000;

  { TermMode bits: RataRenderEvent.ModeFlags / get_mode_flags return values. }
  RATA_MODE_ALT_SCREEN          = 1 shl 0;
  RATA_MODE_APP_CURSOR          = 1 shl 1;
  RATA_MODE_APP_KEYPAD          = 1 shl 2;
  RATA_MODE_BRACKETED_PASTE     = 1 shl 3;
  RATA_MODE_MOUSE_REPORT_CLICK  = 1 shl 4;
  RATA_MODE_MOUSE_DRAG          = 1 shl 5;
  RATA_MODE_MOUSE_MOTION        = 1 shl 6;
  RATA_MODE_SGR_MOUSE           = 1 shl 7;
  RATA_MODE_UTF8_MOUSE          = 1 shl 8;

  { VI motion kinds: arguments of rata_session_vi_motion. }
  RATA_VIM_UP                = 0;
  RATA_VIM_DOWN              = 1;
  RATA_VIM_LEFT              = 2;
  RATA_VIM_RIGHT             = 3;
  RATA_VIM_FIRST             = 4;
  RATA_VIM_LAST              = 5;
  RATA_VIM_FIRST_OCCUPIED    = 6;
  RATA_VIM_HIGH              = 7;
  RATA_VIM_MIDDLE            = 8;
  RATA_VIM_LOW               = 9;
  RATA_VIM_WORD_LEFT         = 10;
  RATA_VIM_WORD_RIGHT        = 11;
  RATA_VIM_WORD_LEFT_END     = 12;
  RATA_VIM_WORD_RIGHT_END    = 13;
  RATA_VIM_SEMANTIC_LEFT     = 14;
  RATA_VIM_SEMANTIC_RIGHT    = 15;
  RATA_VIM_SEMANTIC_LEFT_END = 16;
  RATA_VIM_SEMANTIC_RIGHT_END= 17;
  RATA_VIM_BRACKET           = 18;
  RATA_VIM_PARAGRAPH_UP      = 19;
  RATA_VIM_PARAGRAPH_DOWN    = 20;

  RATA_DLL = 'lumishell.dll';

type
  TRataResult = Integer;
  TRataSession = Pointer;

  /// <summary>Shell session creation options. Strings are passed as a UTF-8 byte pointer and length.</summary>
  TRataSpawnOptions = record
    ShellPathUtf8: PByte;
    ShellPathLen: NativeUInt;
    ShellArgsUtf8: PByte;
    ShellArgsLen: NativeUInt;
    CwdUtf8: PByte;
    CwdLen: NativeUInt;
    EnvUtf8: PByte;
    EnvLen: NativeUInt;
    Cols: UInt16;
    Rows: UInt16;
    Scrollback: UInt32;
    Flags: UInt32;
  end;
  PRataSpawnOptions = ^TRataSpawnOptions;

  /// <summary>Rectangle in cells (x, y, width, height).</summary>
  TRataRect = record
    X, Y, W, H: UInt16;
  end;
  PRataRect = ^TRataRect;

  /// <summary>One screen cell (character, foreground, background, attributes, hyperlink ID).</summary>
  TRataCell = record
    Ch: UInt32;
    Fg: UInt32;
    Bg: UInt32;
    Attrs: UInt16;
    Width: Byte;
    Pad: Byte;
    HyperlinkId: UInt32;  { 0 = no link, otherwise look up the URI with get_hyperlink }
  end;
  PRataCell = ^TRataCell;

  /// <summary>Render event. Holds cursor, changed area and a pointer to the cell array.</summary>
  TRataRenderEvent = record
    Cols: UInt16;
    Rows: UInt16;
    CursorX: UInt16;
    CursorY: UInt16;
    CursorVisible: Byte;
    CursorStyle: Byte;
    AltActive: Byte;
    Pad: Byte;
    DirtyRects: PRataRect;
    DirtyCount: NativeUInt;
    Cells: PRataCell;
    CellsLen: NativeUInt;
    ModeFlags: UInt32;
    Pad2: UInt32;
  end;
  PRataRenderEvent = ^TRataRenderEvent;

  TRataRenderCb    = procedure(AUser: Pointer; const AEvent: PRataRenderEvent); cdecl;
  TRataExitCb      = procedure(AUser: Pointer; AExitCode: Integer); cdecl;
  TRataBellCb      = procedure(AUser: Pointer); cdecl;
  TRataTitleCb     = procedure(AUser: Pointer; AUtf8: PByte; ALen: NativeUInt); cdecl;
  TRataClipboardCb = procedure(AUser: Pointer; AUtf8: PByte; ALen: NativeUInt); cdecl;

var
  rata_init: function(AFlags: UInt32): TRataResult; cdecl;
  rata_shutdown: procedure; cdecl;
  rata_version: function: PAnsiChar; cdecl;
  rata_last_error_message: function(ABuf: PByte; ACap: NativeUInt): NativeUInt; cdecl;

  rata_session_create: function(const AOpts: PRataSpawnOptions;
    out AHandle: TRataSession): TRataResult; cdecl;
  rata_session_destroy: function(AHandle: TRataSession): TRataResult; cdecl;
  rata_session_set_callbacks: function(AHandle: TRataSession;
    AOnRender: TRataRenderCb; AOnExit: TRataExitCb;
    AOnBell: TRataBellCb; AOnTitle: TRataTitleCb;
    AUser: Pointer): TRataResult; cdecl;
  rata_session_start: function(AHandle: TRataSession): TRataResult; cdecl;
  rata_session_resize: function(AHandle: TRataSession; ACols, ARows: UInt16): TRataResult; cdecl;
  rata_session_send_text: function(AHandle: TRataSession;
    AUtf8: PByte; ALen: NativeUInt): TRataResult; cdecl;
  rata_session_send_key: function(AHandle: TRataSession;
    AVk, AMods: UInt32): TRataResult; cdecl;
  rata_session_request_render: function(AHandle: TRataSession): TRataResult; cdecl;
  rata_session_terminate: function(AHandle: TRataSession; ATimeoutMs: UInt32): TRataResult; cdecl;
  rata_session_is_alive: function(AHandle: TRataSession): Integer; cdecl;
  rata_session_get_size: function(AHandle: TRataSession;
    out ACols, ARows: UInt16): TRataResult; cdecl;
  rata_session_get_title: function(AHandle: TRataSession;
    ABuf: PByte; ACap: NativeUInt): NativeUInt; cdecl;
  rata_session_scroll: function(AHandle: TRataSession; ALines: Integer): TRataResult; cdecl;
  rata_session_scroll_to_top: function(AHandle: TRataSession): TRataResult; cdecl;
  rata_session_scroll_to_bottom: function(AHandle: TRataSession): TRataResult; cdecl;
  rata_session_get_scroll_info: function(AHandle: TRataSession;
    out AOffset, AMax: UInt32): TRataResult; cdecl;
  rata_session_clear_history: function(AHandle: TRataSession): TRataResult; cdecl;
  rata_session_reset: function(AHandle: TRataSession): TRataResult; cdecl;
  rata_session_get_exit_code: function(AHandle: TRataSession): Integer; cdecl;
  rata_session_get_child_pid: function(AHandle: TRataSession): UInt32; cdecl;
  rata_session_get_mode_flags: function(AHandle: TRataSession): UInt32; cdecl;
  rata_session_set_clipboard_callback: function(AHandle: TRataSession;
    ACb: TRataClipboardCb; AUser: Pointer): TRataResult; cdecl;
  rata_session_selection_start: function(AHandle: TRataSession;
    ACol, ARow: UInt16; AKind: Byte): TRataResult; cdecl;
  rata_session_selection_extend: function(AHandle: TRataSession;
    ACol, ARow: UInt16): TRataResult; cdecl;
  rata_session_selection_clear: function(AHandle: TRataSession): TRataResult; cdecl;
  rata_session_selection_get_text: function(AHandle: TRataSession;
    ABuf: PByte; ACap: NativeUInt): NativeUInt; cdecl;
  rata_session_get_cwd: function(AHandle: TRataSession;
    ABuf: PByte; ACap: NativeUInt): NativeUInt; cdecl;
  rata_session_get_hyperlink: function(AHandle: TRataSession;
    AId: UInt32; ABuf: PByte; ACap: NativeUInt): NativeUInt; cdecl;
  rata_session_toggle_vi_mode: function(AHandle: TRataSession): TRataResult; cdecl;
  rata_session_vi_mode_active: function(AHandle: TRataSession): Integer; cdecl;
  rata_session_vi_motion: function(AHandle: TRataSession; AKind: Byte): TRataResult; cdecl;
  rata_session_search_next: function(AHandle: TRataSession;
    APattern: PByte; APatternLen: NativeUInt; AForward: Integer;
    out ACol, ARow, ALen: UInt16): TRataResult; cdecl;

/// <summary>
///   Loads lumishell.dll and binds its exports.
/// </summary>
/// <returns>True on success. False if loading, binding or init fails (all pointers restored to nil).</returns>
/// <param name="ADllPath">DLL path. If empty, 'lumishell.dll' is found by the standard search order.</param>
/// <param name="AInitFlags">
///   rata_init flags (RATA_INIT_LOG_FILE / RATA_INIT_LOG_DEBUG). Default 0: no logging.
///   Warning: previously LOG_FILE|LOG_DEBUG were always on. The Rust side opens rata_shell.log next to the DLL/EXE
///   in append mode with no rotation or size limit, so every app linking this component piled up debug logs in its
///   install folder without bound. Turn it on explicitly only during development.
/// </param>
function RataLoadLibrary(const ADllPath: string = ''; AInitFlags: UInt32 = 0): Boolean;

/// <summary>
///   Unloads the loaded DLL.
/// </summary>
procedure RataUnloadLibrary;

/// <summary>
///   Checks whether the DLL is loaded.
/// </summary>
function RataIsLoaded: Boolean;

/// <summary>
///   Returns the last error message converted UTF-8 → string.
/// </summary>
function RataLastError: string;

/// <summary>
///   Converts a RataResult into a human-readable string.
/// </summary>
function RataResultText(ACode: TRataResult): string;

implementation

{$REGION 'uses'}
uses
  System.DllLoader;
{$ENDREGION}

var
  GModule: HMODULE = 0;

function GetProcRequired(const AName: AnsiString): Pointer;
begin
  Result := GetProcAddress(GModule, PAnsiChar(AName));
  if Result = nil then
    raise Exception.CreateFmt('lumishell: missing export %s', [string(AName)]);
end;

/// <summary>
///   모든 함수 포인터를 nil 로 되돌린다.
/// </summary>
/// <remarks>
///   주의: 언로드/로드실패 후에도 포인터가 옛 주소를 그대로 들고 있으면, 소비처의 <c>Assigned(rata_x)</c>
///   가드가 전부 <b>True 를 반환하는 거짓말</b>이 된다 — 언매핑된 모듈로 점프한다. GModule 을 0 으로
///   되돌리는 것만으로는 부족하다.
/// </remarks>
procedure RataClearProcs;
begin
  rata_init := nil;
  rata_last_error_message := nil;
  rata_session_clear_history := nil;
  rata_session_create := nil;
  rata_session_destroy := nil;
  rata_session_get_child_pid := nil;
  rata_session_get_cwd := nil;
  rata_session_get_exit_code := nil;
  rata_session_get_hyperlink := nil;
  rata_session_get_mode_flags := nil;
  rata_session_get_scroll_info := nil;
  rata_session_get_size := nil;
  rata_session_get_title := nil;
  rata_session_is_alive := nil;
  rata_session_request_render := nil;
  rata_session_reset := nil;
  rata_session_resize := nil;
  rata_session_scroll := nil;
  rata_session_scroll_to_bottom := nil;
  rata_session_scroll_to_top := nil;
  rata_session_search_next := nil;
  rata_session_selection_clear := nil;
  rata_session_selection_extend := nil;
  rata_session_selection_get_text := nil;
  rata_session_selection_start := nil;
  rata_session_send_key := nil;
  rata_session_send_text := nil;
  rata_session_set_callbacks := nil;
  rata_session_set_clipboard_callback := nil;
  rata_session_start := nil;
  rata_session_terminate := nil;
  rata_session_toggle_vi_mode := nil;
  rata_session_vi_mode_active := nil;
  rata_session_vi_motion := nil;
  rata_shutdown := nil;
  rata_version := nil;
end;

function RataLoadLibrary(const ADllPath: string; AInitFlags: UInt32): Boolean;
var
  LPath: string;
begin
  if GModule <> 0 then
    Exit(True);

  if ADllPath = '' then
    GModule := TDllLoader.Load(RATA_DLL)
  else
  begin
    LPath := ADllPath;
    GModule := LoadLibrary(PChar(LPath));
  end;

  if GModule = 0 then
    Exit(False);

  { GetProcRequired 가 export 누락 시 Exception. 그 시점에 GModule 은 0 이 아니라
    부분 로드 상태로 남고 다음 RataLoadLibrary 호출이 `GModule <> 0` 분기로
    True 즉시 반환 → 함수 포인터 일부가 nil 인 채 호출되어 AV. FreeLibrary 로
    정리 후 GModule 0 복귀, 예외는 호출자로 전파. }
  try
  @rata_init                  := GetProcRequired('rata_init');
  @rata_shutdown              := GetProcRequired('rata_shutdown');
  @rata_version               := GetProcRequired('rata_version');
  @rata_last_error_message    := GetProcRequired('rata_last_error_message');
  @rata_session_create        := GetProcRequired('rata_session_create');
  @rata_session_destroy       := GetProcRequired('rata_session_destroy');
  @rata_session_set_callbacks := GetProcRequired('rata_session_set_callbacks');
  @rata_session_start         := GetProcRequired('rata_session_start');
  @rata_session_resize        := GetProcRequired('rata_session_resize');
  @rata_session_send_text     := GetProcRequired('rata_session_send_text');
  @rata_session_send_key      := GetProcRequired('rata_session_send_key');
  @rata_session_request_render:= GetProcRequired('rata_session_request_render');
  @rata_session_terminate     := GetProcRequired('rata_session_terminate');
  @rata_session_is_alive      := GetProcRequired('rata_session_is_alive');
  @rata_session_get_size      := GetProcRequired('rata_session_get_size');
  @rata_session_get_title     := GetProcRequired('rata_session_get_title');
  @rata_session_scroll          := GetProcRequired('rata_session_scroll');
  @rata_session_scroll_to_top   := GetProcRequired('rata_session_scroll_to_top');
  @rata_session_scroll_to_bottom:= GetProcRequired('rata_session_scroll_to_bottom');
  @rata_session_get_scroll_info := GetProcRequired('rata_session_get_scroll_info');
  @rata_session_clear_history   := GetProcRequired('rata_session_clear_history');
  @rata_session_reset           := GetProcRequired('rata_session_reset');
  @rata_session_get_exit_code   := GetProcRequired('rata_session_get_exit_code');
  @rata_session_get_child_pid   := GetProcRequired('rata_session_get_child_pid');
  @rata_session_get_mode_flags  := GetProcRequired('rata_session_get_mode_flags');
  @rata_session_set_clipboard_callback :=
    GetProcRequired('rata_session_set_clipboard_callback');
  @rata_session_selection_start    := GetProcRequired('rata_session_selection_start');
  @rata_session_selection_extend   := GetProcRequired('rata_session_selection_extend');
  @rata_session_selection_clear    := GetProcRequired('rata_session_selection_clear');
  @rata_session_selection_get_text := GetProcRequired('rata_session_selection_get_text');
  @rata_session_get_cwd            := GetProcRequired('rata_session_get_cwd');
  @rata_session_get_hyperlink      := GetProcRequired('rata_session_get_hyperlink');
  @rata_session_toggle_vi_mode     := GetProcRequired('rata_session_toggle_vi_mode');
  @rata_session_vi_mode_active     := GetProcRequired('rata_session_vi_mode_active');
  @rata_session_vi_motion          := GetProcRequired('rata_session_vi_motion');
  @rata_session_search_next        := GetProcRequired('rata_session_search_next');
  except
    RataClearProcs;   // 주의: 포인터도 함께 지운다 — 남기면 Assigned 가드가 거짓말한다.
    FreeLibrary(GModule);
    GModule := 0;
    raise;
  end;

  // 기본은 로깅 없음(AInitFlags = 0). 켜려면 호출자가 명시한다.
  if rata_init(AInitFlags) <> RATA_OK then
  begin
    RataClearProcs;
    FreeLibrary(GModule);
    GModule := 0;
    Exit(False);   // init 실패를 성공으로 보고하지 않는다(종전에는 반환값을 버렸다).
  end;

  Result := True;
end;

procedure RataUnloadLibrary;
begin
  if GModule = 0 then
  begin
    Exit;
  end;

  if Assigned(rata_shutdown) then
  begin
    rata_shutdown;
  end;

  // 주의: 포인터를 먼저 지운다 — FreeLibrary 뒤에도 남아 있으면 Assigned 가드를 통과해
  //   언매핑된 코드로 점프한다.
  RataClearProcs;

  FreeLibrary(GModule);
  GModule := 0;
end;

function RataIsLoaded: Boolean;
begin
  Result := GModule <> 0;
end;

function RataLastError: string;
var
  LLen: NativeUInt;
  LBuf: TBytes;
begin
  if not Assigned(rata_last_error_message) then
    Exit('');

  LLen := rata_last_error_message(nil, 0);
  if LLen = 0 then
    Exit('');

  SetLength(LBuf, LLen + 1);
  rata_last_error_message(@LBuf[0], Length(LBuf));
  Result := UTF8ToString(@LBuf[0]);
end;

function RataResultText(ACode: TRataResult): string;
begin
  case ACode of
    RATA_OK:          Result := 'OK';
    RATA_ERR_INVALID: Result := 'invalid handle';
    RATA_ERR_ARG:     Result := 'invalid argument';
    RATA_ERR_STATE:   Result := 'invalid state';
    RATA_ERR_OS:      Result := 'OS error';
    RATA_ERR_IO:      Result := 'I/O error';
    RATA_ERR_PANIC:   Result := 'panic';
  else
    Result := Format('error %d', [ACode]);
  end;

  if ACode <> RATA_OK then
  begin
    var LMsg := RataLastError;
    if LMsg <> '' then
      Result := Result + ': ' + LMsg;
  end;
end;

// 주의: finalization 에서 RataUnloadLibrary 를 부르지 않는다.
//
//   유닛 finalization 은 초기화 역순이다. 표준 .fpr 에서 Vcl.WinForms 가 가장 먼저 초기화되므로
//   가장 나중에 finalize 되고, 폼(과 그 위의 TTerminal)은 그 시점에야 소멸한다. 즉 여기서
//   FreeLibrary 를 부르면 순서가 이렇게 된다:
//
//     Vcl.Shell finalization → FreeLibrary(lumishell.dll)
//       → Vcl.WinForms → DoneApplication → TTerminal.Destroy → Stop → rata_session_*()
//
//   ① 아직 DLL 안에서 돌고 있는 pump/reader/watcher 스레드의 코드 페이지가 발밑에서 사라지고,
//   ② 그 뒤 Stop 이 (nil 로 지워지지 않은) 함수 포인터로 언매핑된 주소를 호출한다.
//   실행 중인 터미널을 폼에 둔 채 앱을 종료하는 '정상' 경로가 정확히 이것이다.
//
//   프로세스가 끝나면 OS 가 어차피 언로드한다. 명시적 언로드가 필요하면 호출자가 살아 있는
//   세션을 모두 정리한 뒤 RataUnloadLibrary 를 직접 부른다.

end.
