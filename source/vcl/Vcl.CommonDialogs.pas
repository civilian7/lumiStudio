/// <summary>
///   Shows the OS file dialog matched to the brightness of the current platform theme.
/// </summary>
/// <remarks>
///   <para>Warning: calls go through <c>TDialogService</c> (Vcl.DialogService): the classes here are one of its
///   implementations. The file dialog is used as it is because the OS window (IFileDialog) follows the theme
///   properly.</para>
///
///   <para>Warning: only the file dialogs remain in this unit. Color, font, print and printer setup have their own
///   implementations (<c>Vcl.ColorDialog</c>, <c>Vcl.FontDialog</c>, <c>Vcl.PrintDialog</c>,
///   <c>Vcl.PrinterSetupDialog</c>, all <c>TDialog</c> descendants). Those match the theme fully, so there is no
///   reason to keep alongside an OS window that only matches brightness: with two things doing the same job, the user
///   cannot tell which is right.</para>
///
///   <para>So no OS dialog wrappers for color, font, print and printer setup are kept.</para>
///
///   <para>Warning: the reason only file dialogs remain is different: we cannot draw the shell view (file list,
///   address bar). It is not something that can be replaced by our own implementation, so the OS window is used and
///   only the brightness matched.</para>
/// </remarks>
unit Vcl.CommonDialogs;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Dialogs,
  Vcl.Themes;
{$ENDREGION}

/// <summary>
///   <c>Execute</c> of <c>TOpenDialog</c>/<c>TSaveDialog</c>: shows the OS file dialog (IFileDialog) matched to the
///   brightness of the current theme.
/// </summary>
function RunThemedFileDialog(ADialog: TOpenDialog; ASave: Boolean): Boolean;

/// <summary>
///   Turns on app-wide dark mode. Call once at app startup.
///   Applies the dark theme to common dialogs, scroll bars, context menus and so on.
/// </summary>
procedure InitDarkMode;

/// <summary>
///   Matches the brightness of OS common dialogs to the current platform theme.
/// </summary>
/// <remarks>
///   <para>Call just before opening a dialog. Instead of <c>pamAllowDark</c>, which follows the system setting, it
///   uses <c>pamForceDark</c>/<c>pamForceLight</c> so that the app theme is the reference: this prevents a light
///   theme app from showing a black file dialog on a dark mode PC.</para>
///
///   <para>This applies to the whole process, so even the stock VCL <c>TOpenDialog</c> that does not go through this
///   unit follows the brightness too.</para>
/// </remarks>
procedure ApplyAppMode;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  Winapi.CommDlg,
  Winapi.CommCtrl,
  Winapi.UxTheme,
  Vcl.Color;
{$ENDREGION}

{ ---- Windows Dark Mode API (uxtheme.dll undocumented) ---- }

type
  TPreferredAppMode = (pamDefault, pamAllowDark, pamForceDark, pamForceLight, pamMax);

var
  GCbtHook: HHOOK = 0;
  GCbtDepth: Integer = 0;
  GTintDialog: Boolean = False;        { 지금 띄우는 창을 우리 팔레트로 칠할지 }
  GTintBrush: HBRUSH = 0;              { 배경 브러시 캐시 }
  GTintBrushColor: TColor = clNone;
  GDarkModeInitialized: Boolean = False;
  { 이 유닛이 프로세스 앱 모드를 한 번이라도 정했는가 — 정한 뒤에만 테마 변경을 따라간다. }
  GAppModeApplied: Boolean = False;
  SetPreferredAppMode: function(AMode: TPreferredAppMode): TPreferredAppMode; stdcall = nil;
  AllowDarkModeForWindow: function(AHwnd: HWND; AAllow: BOOL): BOOL; stdcall = nil;
  RefreshImmersiveColorPolicyState: procedure; stdcall = nil;

procedure LoadDarkModeAPIs;
var
  LLib: HMODULE;
begin
  if GDarkModeInitialized then
    Exit;

  GDarkModeInitialized := True;

  LLib := GetModuleHandle('uxtheme.dll');
  if LLib = 0 then
    LLib := LoadLibrary('uxtheme.dll');
  if LLib = 0 then
    Exit;

  @SetPreferredAppMode := GetProcAddress(LLib, MAKEINTRESOURCEA(135));
  @AllowDarkModeForWindow := GetProcAddress(LLib, MAKEINTRESOURCEA(133));
  @RefreshImmersiveColorPolicyState := GetProcAddress(LLib, MAKEINTRESOURCEA(104));
end;

procedure InitDarkMode;
begin
  LoadDarkModeAPIs;

  if Assigned(SetPreferredAppMode) then
    SetPreferredAppMode(pamAllowDark);

  if Assigned(RefreshImmersiveColorPolicyState) then
    RefreshImmersiveColorPolicyState;
end;

procedure ApplyAppMode;
begin
  LoadDarkModeAPIs;

  if not Assigned(SetPreferredAppMode) then
  begin
    Exit;
  end;

  if IsDarkTheme then
  begin
    SetPreferredAppMode(pamForceDark);
  end
  else
  begin
    SetPreferredAppMode(pamForceLight);
  end;

  GAppModeApplied := True;

  if Assigned(RefreshImmersiveColorPolicyState) then
  begin
    RefreshImmersiveColorPolicyState;
  end;
end;

procedure ApplyDarkModeToDialog(AHandle: HWND);
begin
  if not IsDarkTheme then
    Exit;

  LoadDarkModeAPIs;
  if Assigned(AllowDarkModeForWindow) then
    AllowDarkModeForWindow(AHandle, True);
end;

{ ---- 창 단위 다크 적용 ----

  주의: 프로세스 앱 모드(SetPreferredAppMode)만으로는 파일 다이얼로그가 절반만 어두워진다.
  창 하나하나에 AllowDarkModeForWindow + SetWindowTheme 을 걸어야 목록·주소줄·콤보
  안쪽까지 실제로 바뀐다.

  주의: 창 핸들을 잡는 데 OnShow 를 쓰면 안 된다 — VCL 은 OnShow 가 할당돼 있으면 최신
  IFileDialog 경로를 포기하고 조용히 구형 다이얼로그로 내려간다(Vcl.Dialogs 의
  UseLatestCommonDialogs 분기 조건). 그래서 WH_CBT 훅으로 창 생성을 잡는다. }

procedure ApplyDarkToWindow(AWnd: HWND);
var
  LClass: array[0..63] of Char;
begin
  if Assigned(AllowDarkModeForWindow) then
  begin
    AllowDarkModeForWindow(AWnd, True);
  end;

  GetClassName(AWnd, LClass, Length(LClass));

  { 입력 계열(에디트·콤보)은 전용 테마 이름을 써야 안쪽 배경까지 어두워진다. }
  if SameText(LClass, 'Edit') or SameText(LClass, 'ComboBox') or
     SameText(LClass, 'ComboBoxEx32') then
  begin
    SetWindowTheme(AWnd, 'DarkMode_CFD', nil);
  end
  else
  begin
    SetWindowTheme(AWnd, 'DarkMode_Explorer', nil);
  end;
end;

function DarkThemeChildProc(AWnd: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  ApplyDarkToWindow(AWnd);

  Result := True;
end;

{ ---- comdlg32 대화상자에 우리 팔레트 입히기 ----

  주의: 글꼴·색·인쇄 대화상자는 안이 전부 표준 Win32 컨트롤(스태틱·에디트·리스트·콤보)이라
  WM_CTLCOLOR* 를 가로채면 배경·글자·입력칸을 우리 색으로 칠할 수 있다. 창 구조와 조작은
  OS 그대로이므로 '모양이 다르다' 는 문제가 생기지 않는다.

  주의: 파일 대화상자(IFileDialog)에는 걸지 않는다 — 가운데 파일 목록·주소줄은 셸이 직접 그려서
  우리 색을 못 받는다. 크롬만 칠하면 한 창 안에서 색이 갈라져 오히려 더 어긋난다.
  거기서는 밝게/어둡게까지가 상한이다.

  주의: 버튼은 uxtheme 이 그리므로 WM_CTLCOLORBTN 으로 색이 바뀌지 않는다 — 시스템 색으로 남는다.
  버튼까지 맞추려면 BS_OWNERDRAW 로 바꿔야 하는데, 그건 OS 동작을 건드리는 일이라 하지 않는다. }

function DialogBrush(AColor: TColor): HBRUSH;
begin
  { 색이 그대로면 만들어 둔 브러시를 재사용한다(칠할 때마다 GDI 객체를 만들지 않게). }
  if (GTintBrush <> 0) and (GTintBrushColor = AColor) then
  begin
    Exit(GTintBrush);
  end;

  if GTintBrush <> 0 then
  begin
    DeleteObject(GTintBrush);
  end;

  GTintBrushColor := AColor;
  GTintBrush := CreateSolidBrush(ColorToRGB(AColor));
  Result := GTintBrush;
end;

function TintSubclassProc(AWnd: HWND; AMsg: UINT; AWParam: WPARAM; ALParam: LPARAM;
  AIdSubclass: UINT_PTR; ARefData: DWORD_PTR): LRESULT; stdcall;
begin
  case AMsg of
    WM_CTLCOLORDLG, WM_CTLCOLORSTATIC, WM_CTLCOLORBTN:
      begin
        SetBkMode(HDC(AWParam), TRANSPARENT);
        SetTextColor(HDC(AWParam), ColorToRGB(Theme('text')));
        SetBkColor(HDC(AWParam), ColorToRGB(Theme('bg')));

        Exit(LRESULT(DialogBrush(Theme('bg'))));
      end;

    WM_CTLCOLOREDIT, WM_CTLCOLORLISTBOX:
      begin
        SetTextColor(HDC(AWParam), ColorToRGB(Theme('text')));
        SetBkColor(HDC(AWParam), ColorToRGB(Theme('bg.input')));

        Exit(LRESULT(DialogBrush(Theme('bg.input'))));
      end;

    WM_NCDESTROY:
      begin
        RemoveWindowSubclass(AWnd, @TintSubclassProc, AIdSubclass);
      end;
  end;

  Result := DefSubclassProc(AWnd, AMsg, AWParam, ALParam);
end;

function DialogCbtProc(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
var
  LClass: array[0..63] of Char;
begin
  if ACode = HCBT_ACTIVATE then
  begin
    var LWnd := HWND(AWParam);

    { 대상은 진짜 대화상자(#32770)뿐이다 — 우리 VCL 폼까지 건드리지 않는다.
      IFileDialog(Vista+) 도 최상위 창 클래스는 #32770 이다. }
    GetClassName(LWnd, LClass, Length(LClass));
    if not SameText(LClass, '#32770') then
    begin
      Exit(CallNextHookEx(GCbtHook, ACode, AWParam, ALParam));
    end;

    ApplyDarkToWindow(LWnd);
    EnumChildWindows(LWnd, @DarkThemeChildProc, 0);

    { comdlg32 계열이면 우리 팔레트로 칠한다(파일 대화상자는 제외 — 아래 주석). }
    if GTintDialog then
    begin
      SetWindowSubclass(LWnd, @TintSubclassProc, 1, 0);
    end;

    { 이미 그려진 부분을 새 테마로 다시 그리게 한다. }
    SendMessage(LWnd, WM_THEMECHANGED, 0, 0);
    RedrawWindow(LWnd, nil, 0, RDW_INVALIDATE or RDW_ALLCHILDREN or RDW_UPDATENOW);
  end;

  Result := CallNextHookEx(GCbtHook, ACode, AWParam, ALParam);
end;

procedure BeginNativeDialogTheming(ATint: Boolean);
begin
  // 다이얼로그를 열기 직전 — 프로세스 앱 모드를 지금 테마에 맞추는 자리가 여기다(initialization 이 아니다).
  ApplyAppMode;

  Inc(GCbtDepth);

  if (GCbtDepth > 1) or (GCbtHook <> 0) then
  begin
    Exit;
  end;

  GTintDialog := ATint;

  { 라이트 테마이고 칠하지도 않을 거면 훅을 걸 이유가 없다(OS 기본이 이미 밝다). }
  if not IsDarkTheme and not ATint then
  begin
    Exit;
  end;

  LoadDarkModeAPIs;
  GCbtHook := SetWindowsHookEx(WH_CBT, @DialogCbtProc, 0, GetCurrentThreadId);
end;

procedure EndNativeDialogTheming;
begin
  if GCbtDepth > 0 then
  begin
    Dec(GCbtDepth);
  end;

  if (GCbtDepth = 0) and (GCbtHook <> 0) then
  begin
    UnhookWindowsHookEx(GCbtHook);
    GCbtHook := 0;
  end;
end;

{ ---- 테마 관찰자: 테마가 바뀌면 OS 앱 모드도 함께 바꾼다 ---- }

type
  /// <summary>
  ///   테마 변경을 받아 OS 공통 다이얼로그의 밝기를 맞추는 관찰자.
  /// </summary>
  /// <remarks>
  ///   <c>SetPreferredAppMode</c> 는 <b>프로세스 전역</b>이라, 여기 한 번 걸어 두면 호출부를
  ///   고치지 않아도 VCL 의 <c>TOpenDialog</c> 까지 전부 현재 테마의 밝기를 따른다.
  /// </remarks>
  TDialogThemeObserver = class(TInterfacedObject, IThemeObserver)
  public
    procedure ThemeChanged;
  end;

var
  GThemeObserver: IThemeObserver = nil;

procedure TDialogThemeObserver.ThemeChanged;
begin
  // 한 번도 정한 적 없으면 건드리지 않는다 — 대화상자를 쓰지 않는 앱의 앱 모드는 앱의 것이다.
  if GAppModeApplied then
  begin
    ApplyAppMode;
  end;
end;

{ ---- Hook: 다이얼로그 핸들 획득 후 다크 모드 적용 ---- }

type
  TDialogHook = class
    class function HookProc(Wnd: HWND; Msg: UINT; wParam: WPARAM; lParam: LPARAM): UINT_PTR; stdcall; static;
  end;

{$REGION 'TDialogHook'}
class function TDialogHook.HookProc(Wnd: HWND; Msg: UINT; wParam: WPARAM; lParam: LPARAM): UINT_PTR;
begin
  Result := 0;
  if Msg = WM_INITDIALOG then
    ApplyDarkModeToDialog(Wnd);
end;

{$ENDREGION}

{$REGION 'Native file dialog'}

{ 주의: TOpenDialog/TSaveDialog 의 Execute 에 맡기지 않고 IFileDialog(TFileOpenDialog/
  TFileSaveDialog)를 직접 띄운다.

  VCL 은 아래 조건이 모두 맞을 때만 최신 대화상자를 쓰고, 하나라도 어긋나면
  <b>조용히 구형(Windows 3.x 형태)</b> 으로 내려간다(Vcl.Dialogs 의 분기):
    Win32MajorVersion >= 6, UseLatestCommonDialogs, 커스텀 스타일 미적용,
    IsNewCommonCtrl(comctl32 v6), Template = '', IsAppThemed,
    OnShow/OnClose/OnIncludeItem 미할당

  이 중 IsNewCommonCtrl·IsAppThemed 는 <b>앱 매니페스트</b>에 달려 있다. 매니페스트가
  없는 실행 파일에서는 최신 대화상자를 요청해도 옛 창이 뜬다 — 실제로 그렇게 떴다.
  IFileDialog 는 셸 COM 객체라 매니페스트와 무관하게 최신 창을 준다.
  (같은 이유로 TFileEdit·Vcl.SelectDirectory 도 이미 이 방식을 쓴다.) }
{ VCL 형식 필터('설명|마스크|...')를 IFileDialog 의 FileTypes 로 옮긴다.
  주의: Vcl.ButtonEdit 에 같은 함수가 있지만 그 유닛은 interface 에서 이 유닛을 쓰므로
  여기서 불러 쓰면 순환이 된다(E2003). 짧은 함수라 이쪽에 따로 둔다. }
procedure ApplyFilterToFileDialog(ADialog: TCustomFileDialog; const AFilter: string);
begin
  ADialog.FileTypes.Clear;

  if AFilter = '' then
  begin
    Exit;
  end;

  var LParts := AFilter.Split(['|']);
  var I := 0;
  while I + 1 < Length(LParts) do
  begin
    var LItem := ADialog.FileTypes.Add;
    LItem.DisplayName := LParts[I];
    LItem.FileMask := LParts[I + 1];
    Inc(I, 2);
  end;
end;

function RunNativeFileDialog(ADialog: TOpenDialog; ASave: Boolean): Boolean;
begin
  var LDlg: TCustomFileDialog;
  if ASave then
  begin
    LDlg := TFileSaveDialog.Create(nil);
  end
  else
  begin
    LDlg := TFileOpenDialog.Create(nil);
  end;

  try
    if ADialog.Title <> '' then
    begin
      LDlg.Title := ADialog.Title;
    end;

    ApplyFilterToFileDialog(LDlg, ADialog.Filter);
    LDlg.DefaultExtension := ADialog.DefaultExt;

    { 주의: 고를 형식(필터 번호)을 넘기고 되읽는다 — 넘기지 않으면 첫 필터로 뜨고, 되읽지 않으면 사용자가 고른 형식과 다른
      형식으로 저장된다(이름은 a.png 인데 내용은 PDF). 둘 다 1 부터 센다. }
    if (ADialog.FilterIndex >= 1) and (ADialog.Filter <> '') then
    begin
      LDlg.FileTypeIndex := ADialog.FilterIndex;
    end;

    { 전체 경로를 통째로 넣으면 파일명 칸에 경로가 그대로 보인다 — 이름과 폴더를 나눈다. }
    if ADialog.FileName <> '' then
    begin
      LDlg.FileName := TPath.GetFileName(ADialog.FileName);

      var LDir := TPath.GetDirectoryName(ADialog.FileName);
      if (LDir <> '') and TDirectory.Exists(LDir) then
      begin
        LDlg.DefaultFolder := LDir;
      end;
    end;

    if (ADialog.InitialDir <> '') and TDirectory.Exists(ADialog.InitialDir) then
    begin
      LDlg.DefaultFolder := ADialog.InitialDir;
    end;

    if ASave then
    begin
      LDlg.Options := [fdoOverWritePrompt, fdoPathMustExist, fdoNoReadOnlyReturn];
    end
    else
    begin
      LDlg.Options := [fdoFileMustExist, fdoPathMustExist];

      if ofAllowMultiSelect in ADialog.Options then
      begin
        LDlg.Options := LDlg.Options + [fdoAllowMultiSelect];
      end;
    end;

    Result := LDlg.Execute;
    if not Result then
    begin
      Exit;
    end;

    ADialog.Files.Clear;
    for var I := 0 to LDlg.Files.Count - 1 do
    begin
      ADialog.Files.Add(LDlg.Files[I]);
    end;

    ADialog.FileName := LDlg.FileName;

    if LDlg.FileTypeIndex >= 1 then
    begin
      ADialog.FilterIndex := LDlg.FileTypeIndex;
    end;
  finally
    LDlg.Free;
  end;
end;

{$ENDREGION}

function RunThemedFileDialog(ADialog: TOpenDialog; ASave: Boolean): Boolean;
begin
  { 주의: 파일 대화상자는 칠하지 않는다(ATint=False) — 셸 뷰가 우리 색을 못 받아
    한 창 안에서 색이 갈라진다. 여기서는 밝게/어둡게까지가 상한이다. }
  BeginNativeDialogTheming(False);
  try
    Result := RunNativeFileDialog(ADialog, ASave);
  finally
    EndNativeDialogTheming;
  end;
end;


initialization
  { 주의: 클래스 등록은 없다 — 이 래퍼들은 더 이상 폼에 얹히지 않는다. 호출부는 전부
    TDialogService 를 거치고, 여기 있는 클래스는 그 서비스가 만들어 쓰고 버린다. }

  { 주의: 여기서 앱 모드를 정하지 않는다 — SetPreferredAppMode 는 프로세스 전역(메뉴·스크롤바까지)인데
    이 유닛은 Vcl.Grid 를 비롯해 40여 유닛이 물고 있어, 링크만 해도 모든 SC 앱과 디자인 패키지를
    올린 IDE 의 앱 모드가 바뀌었다. 게다가 이 시점엔 InitTheme 전이라 늘 Light 로 정해졌다.
    대화상자를 열기 직전(BeginNativeDialogTheming)에 정하고, 그 뒤로는 관찰자가 따라간다. }
  GThemeObserver := TDialogThemeObserver.Create;
  RegisterThemeObserver(GThemeObserver);

finalization
  if Assigned(GThemeObserver) then
  begin
    UnregisterThemeObserver(GThemeObserver);
    GThemeObserver := nil;
  end;

  if GTintBrush <> 0 then
  begin
    DeleteObject(GTintBrush);
    GTintBrush := 0;
  end;

end.
