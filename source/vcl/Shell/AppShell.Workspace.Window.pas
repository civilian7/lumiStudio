/// <summary>
///   떠 있는 워크스페이스 호스트 창 — 얇은 캡션바(활성 화면 제목·「메인으로」·「핀」·팔레트)와 선택적인 한 줄 상태줄을 가진
///   소유 창 없는 최상위 창.
/// </summary>
/// <remarks>
///   <para>창 자체는 그릇이다. 닫기·메인으로·핀·Alt/F10·옮기기 끝은 사건으로 내보내고, 정책은 워크스페이스
///   (<c>AppShell.Workspace</c>)가 정한다.</para>
///   <para>주의: 소유 창이 없다(<c>WndParent = 0</c>, <c>WS_EX_APPWINDOW</c>) — 매인 창은 늘 주인 위에 떠서 메인을 앞으로
///   가져올 수 없고, 작업 표시줄·Alt+Tab 에도 따로 서지 않는다.</para>
///   <para>주의: 명령 범위는 메인 폼에 맡긴다 — <c>ICommandScope</c> 가 메인 폼의 관리자를 돌려주고, 이 창이 받은 단축키는
///   메인 폼(<c>ShortCutForm</c>)으로도 흘려보낸다. 그래서 떠 있는 창에서도 셸 명령의 단축키가 그대로 듣는다.</para>
///   <para>주의: 「핀」은 <c>FormStyle</c> 을 바꾸지 않고 <c>SetWindowPos(HWND_TOPMOST)</c> 로 한다 — <c>FormStyle</c> 을
///   바꾸면 창 핸들을 다시 만들어 안의 화면이 흔들린다.</para>
/// </remarks>
unit AppShell.Workspace.Window;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Base.Forms,
  Vcl.Commands,
  Vcl.CommandManager,
  Vcl.TitleBarCtrls,
  Vcl.Forms,
  Vcl.StatusBar;
{$ENDREGION}

type
  TWorkspaceWindow = class;

  /// <summary>떠 있는 창을 끄는 동안의 알림. <c>ACursor</c> 는 화면 좌표.</summary>
  TWorkspaceWindowMoveEvent = procedure(ASender: TWorkspaceWindow; const ACursor: TPoint) of object;
  /// <summary>떠 있는 창 끌기가 끝났다. <c>ACancelled</c> 면 제자리로 돌아왔다(Esc).</summary>
  TWorkspaceWindowMoveEndEvent = procedure(ASender: TWorkspaceWindow; const ACursor: TPoint;
    ACancelled: Boolean) of object;

  /// <summary>떠 있는 워크스페이스 호스트 창(유닛 머리 참조).</summary>
  TWorkspaceWindow = class(TFramelessForm, ICommandScope)
  private
    FBtnMain: TCaptionButtonItem;
    FBtnPin: TCaptionButtonItem;
    FHostId: Integer;
    FMainForm: TCustomWinForm;
    FModalOwner: TCustomWinForm;
    FMoved: Boolean;
    FMoveStart: TRect;
    FPinned: Boolean;
    FSingleScreen: Boolean;
    FPaletteBox: Boolean;
    FSizing: Boolean;
    FStatus: TStatusBar;
    FOnActivated: TNotifyEvent;
    FOnCloseRequest: TNotifyEvent;
    FOnKeyMenu: TNotifyEvent;
    FOnMoveEnd: TWorkspaceWindowMoveEndEvent;
    FOnMoveToMain: TNotifyEvent;
    FOnMoving: TWorkspaceWindowMoveEvent;
    procedure ButtonMainClick(ASender: TObject);
    procedure ButtonPinClick(ASender: TObject);
    function  GetStatusVisible: Boolean;
    function  MainCommandScope: TCommandManager;
    procedure SetModalOwner(AValue: TCustomWinForm);
    procedure SetPinned(AValue: Boolean);
    procedure SetSingleScreen(AValue: Boolean);
    procedure SetPaletteBox(AValue: Boolean);
    procedure SetStatusVisible(AValue: Boolean);
    procedure WMActivate(var AMessage: TWMActivate); message WM_ACTIVATE;
    procedure WMEnterSizeMove(var AMessage: TMessage); message WM_ENTERSIZEMOVE;
    procedure WMExitSizeMove(var AMessage: TMessage); message WM_EXITSIZEMOVE;
    procedure WMMoving(var AMessage: TMessage); message WM_MOVING;
    procedure WMSizing(var AMessage: TMessage); message WM_SIZING;
    procedure WMSysCommand(var AMessage: TWMSysCommand); message WM_SYSCOMMAND;

    /// <summary>명령 범위는 메인 폼의 것이다(유닛 머리 참조).</summary>
    function  ICommandScope.CommandScope = MainCommandScope;
  protected
    /// <summary>소유 창 없는 최상위 창으로 만든다.</summary>
    procedure CreateParams(var AParams: TCreateParams); override;
    /// <summary>이 창의 단축키가 없으면 메인 폼의 단축키로 넘긴다.</summary>
    function  ShortCutForm: Vcl.Base.Forms.TForm; override;
  public
    /// <summary>빈 창을 만든다. 보이지 않은 채로 둔다 — 자리를 잡은 뒤 워크스페이스가 띄운다.</summary>
    /// <param name="AHostId">호스트 ID(= 셸 코어의 작업 창 ID).</param>
    /// <param name="AMainForm">명령 범위·단축키를 맡길 메인 폼.</param>
    constructor CreateHost(AHostId: Integer; AMainForm: TCustomWinForm);
    /// <summary>닫기 요청을 사건으로 넘긴다 — 정책(돌려보내기·함께 닫기)은 워크스페이스가 정하고 창을 직접 푼다.</summary>
    function  CloseQuery: Boolean; override;
    /// <summary>캡션 단추의 풍선 도움말을 지금 언어로 다시 단다.</summary>
    procedure ApplyLanguage;
    /// <summary>상태줄 문구를 바꾼다.</summary>
    procedure SetStatusText(const AText: string);
    /// <summary>상태줄 문구.</summary>
    function  StatusText: string;
    /// <summary>포커스를 빼앗지 않고 띄운다. 폼의 보이기 처리(활성화·자리 보정)는 하지 않는다.</summary>
    procedure ShowInactive;

    /// <summary>호스트 ID.</summary>
    property HostId: Integer read FHostId;
    /// <summary>캡션바에 명령 팔레트 검색 상자를 둔다(기본 False) — 팔레트를 붙이는 쪽이 켠다.</summary>
    property PaletteBox: Boolean read FPaletteBox write SetPaletteBox;
    /// <summary>메인 폼.</summary>
    property MainForm: TCustomWinForm read FMainForm;
    /// <summary>
    ///   모달로 띄울 때 주인 창. 정하면 작업 표시줄에 따로 서지 않고 그 창 위에 뜬다. nil 이면 소유 창 없는 최상위 창.
    /// </summary>
    property ModalOwner: TCustomWinForm read FModalOwner write SetModalOwner;
    /// <summary>
    ///   화면 하나만 담는 창(일반 창·모달) — 메인으로 보내기·고정·검색 단추를 감춘다. 탭 줄은 호스트 뷰가 감춘다.
    /// </summary>
    property SingleScreen: Boolean read FSingleScreen write SetSingleScreen;
    /// <summary>항상 위에 둘 것인가(「핀」).</summary>
    property Pinned: Boolean read FPinned write SetPinned;
    /// <summary>한 줄 상태줄을 보일 것인가.</summary>
    property StatusVisible: Boolean read GetStatusVisible write SetStatusVisible;
    /// <summary>창이 활성화됐다(<c>WM_ACTIVATE</c>).</summary>
    property OnActivated: TNotifyEvent read FOnActivated write FOnActivated;
    /// <summary>닫기를 요청받았다(닫기 단추·Alt+F4).</summary>
    property OnCloseRequest: TNotifyEvent read FOnCloseRequest write FOnCloseRequest;
    /// <summary>Alt 나 F10 을 눌렀다 — 팔레트를 메뉴 모드로 연다.</summary>
    property OnKeyMenu: TNotifyEvent read FOnKeyMenu write FOnKeyMenu;
    /// <summary>캡션을 끌어 옮기기를 끝냈다.</summary>
    property OnMoveEnd: TWorkspaceWindowMoveEndEvent read FOnMoveEnd write FOnMoveEnd;
    /// <summary>「메인으로」 단추를 눌렀다.</summary>
    property OnMoveToMain: TNotifyEvent read FOnMoveToMain write FOnMoveToMain;
    /// <summary>캡션을 끌어 옮기는 중이다.</summary>
    property OnMoving: TWorkspaceWindowMoveEvent read FOnMoving write FOnMoving;
  end;

resourcestring
  SWorkspaceWindowToMain = '메인 창으로';
  SWorkspaceWindowPin = '항상 위에';

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

const
  // 96dpi 논리값
  STATUS_HEIGHT_96 = 22;
  CAPTION_BUTTON_W_96 = 34;

{$REGION 'TWorkspaceWindow'}
constructor TWorkspaceWindow.CreateHost(AHostId: Integer; AMainForm: TCustomWinForm);
begin
  inherited CreateNew(nil);
  FHostId := AHostId;
  FMainForm := AMainForm;
  Position := poDesigned;
  KeyPreview := True;

  // 떠 있는 창의 최소화는 이 창만 — 조상은 앱 전체를 내린다.
  CaptionBar.BtnMinimize.OnAction :=
    procedure
    begin
      WindowState := wsMinimized;
    end;

  FBtnMain := CaptionButtons.Add('', 'arrow-left');
  FBtnMain.OnClick := ButtonMainClick;
  FBtnPin := CaptionButtons.Add('', 'pin');
  FBtnPin.OnClick := ButtonPinClick;
  CaptionBar.SearchBox.Visible := False;
  ApplyLanguage;

  FStatus := TStatusBar.Create(Self);
  FStatus.Parent := Self;
  FStatus.Align := alBottom;
  FStatus.Height := MulDiv(STATUS_HEIGHT_96, CurrentPPI, 96);
  FStatus.SizeGrip := False;
  var LPanel := FStatus.Panels.Add('message');
  LPanel.Kind := spkMessage;
  LPanel.AutoWidth := True;
end;

procedure TWorkspaceWindow.CreateParams(var AParams: TCreateParams);
begin
  inherited;

  { 주의: 모달이면 주인 창을 둔다 — 주인 없는 모달은 다른 창 뒤로 숨을 수 있고, 작업 표시줄에 따로 서서 막힌 메인을
    누르면 아무 반응이 없는 것처럼 보인다. }
  if Assigned(FModalOwner) and FModalOwner.HandleAllocated then
  begin
    AParams.ExStyle := AParams.ExStyle and not WS_EX_APPWINDOW;
    AParams.WndParent := FModalOwner.Handle;
    Exit;
  end;

  AParams.ExStyle := AParams.ExStyle or WS_EX_APPWINDOW;
  AParams.WndParent := 0;
end;

procedure TWorkspaceWindow.ShowInactive;
begin
  HandleNeeded;
  LayoutChildren;
  ShowWindow(Handle, SW_SHOWNOACTIVATE);
end;

procedure TWorkspaceWindow.SetModalOwner(AValue: TCustomWinForm);
begin
  if FModalOwner = AValue then
  begin
    Exit;
  end;

  FModalOwner := AValue;
  if HandleAllocated then
  begin
    RecreateWnd;
  end;
end;

procedure TWorkspaceWindow.SetSingleScreen(AValue: Boolean);
begin
  FSingleScreen := AValue;
  FBtnMain.Visible := not AValue;
  FBtnPin.Visible := not AValue;
  CaptionBar.SearchBox.Visible := FPaletteBox and not AValue;
end;

procedure TWorkspaceWindow.SetPaletteBox(AValue: Boolean);
begin
  FPaletteBox := AValue;
  CaptionBar.SearchBox.Visible := AValue and not FSingleScreen;
end;

procedure TWorkspaceWindow.ApplyLanguage;
begin
  FBtnMain.Hint := SRes(@SWorkspaceWindowToMain);
  FBtnMain.AccessibleName := FBtnMain.Hint;
  FBtnPin.Hint := SRes(@SWorkspaceWindowPin);
  FBtnPin.AccessibleName := FBtnPin.Hint;
end;

function TWorkspaceWindow.MainCommandScope: TCommandManager;
var
  LScope: ICommandScope;
begin
  Result := nil;
  if Assigned(FMainForm) and Supports(FMainForm, ICommandScope, LScope) then
  begin
    Result := LScope.CommandScope;
  end;

  if not Assigned(Result) then
  begin
    Result := Commands;
  end;
end;

function TWorkspaceWindow.CloseQuery: Boolean;
begin
  if Assigned(FOnCloseRequest) then
  begin
    FOnCloseRequest(Self);
    Exit(False);
  end;

  Result := inherited CloseQuery;
end;

function TWorkspaceWindow.ShortCutForm: Vcl.Base.Forms.TForm;
begin
  Result := FMainForm;
end;

procedure TWorkspaceWindow.ButtonMainClick(ASender: TObject);
begin
  if Assigned(FOnMoveToMain) then
  begin
    FOnMoveToMain(Self);
  end;
end;

procedure TWorkspaceWindow.ButtonPinClick(ASender: TObject);
begin
  Pinned := not Pinned;
end;

procedure TWorkspaceWindow.SetPinned(AValue: Boolean);
const
  ORDER: array[Boolean] of HWND = (HWND_NOTOPMOST, HWND_TOPMOST);
begin
  FPinned := AValue;
  FBtnPin.FPressed := AValue;
  CaptionBar.Invalidate;
  if HandleAllocated then
  begin
    SetWindowPos(Handle, ORDER[AValue], 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
  end;
end;

function TWorkspaceWindow.GetStatusVisible: Boolean;
begin
  Result := FStatus.Visible;
end;

procedure TWorkspaceWindow.SetStatusVisible(AValue: Boolean);
begin
  FStatus.Visible := AValue;
end;

procedure TWorkspaceWindow.SetStatusText(const AText: string);
begin
  FStatus.Panels[0].Text := AText;
end;

function TWorkspaceWindow.StatusText: string;
begin
  Result := FStatus.Panels[0].Text;
end;

procedure TWorkspaceWindow.WMActivate(var AMessage: TWMActivate);
begin
  inherited;

  if (AMessage.Active <> WA_INACTIVE) and Assigned(FOnActivated) then
  begin
    FOnActivated(Self);
  end;
end;

procedure TWorkspaceWindow.WMSysCommand(var AMessage: TWMSysCommand);
begin
  // 주의: 하위 4비트는 시스템 내부 플래그라 $FFF0 으로 가린다. 글자가 붙은 것(Alt+Space 의 시스템 메뉴)은 그대로 둔다.
  if ((AMessage.CmdType and $FFF0) = SC_KEYMENU) and (AMessage.Key = 0) and Assigned(FOnKeyMenu) then
  begin
    FOnKeyMenu(Self);
    AMessage.Result := 0;
    Exit;
  end;

  inherited;
end;

procedure TWorkspaceWindow.WMEnterSizeMove(var AMessage: TMessage);
begin
  inherited;

  FMoveStart := BoundsRect;
  FMoved := False;
  FSizing := False;
end;

procedure TWorkspaceWindow.WMSizing(var AMessage: TMessage);
begin
  inherited;

  FSizing := True;
end;

procedure TWorkspaceWindow.WMMoving(var AMessage: TMessage);
begin
  inherited;

  if FSizing then
  begin
    Exit;
  end;

  FMoved := True;
  if Assigned(FOnMoving) then
  begin
    FOnMoving(Self, Mouse.CursorPos);
  end;
end;

procedure TWorkspaceWindow.WMExitSizeMove(var AMessage: TMessage);
begin
  inherited;

  if not FMoved then
  begin
    Exit;
  end;

  FMoved := False;
  if Assigned(FOnMoveEnd) then
  begin
    // Esc 로 끌기를 접으면 시스템이 창을 처음 자리로 되돌린다 — 그것을 취소로 본다.
    FOnMoveEnd(Self, Mouse.CursorPos, BoundsRect = FMoveStart);
  end;
end;
{$ENDREGION}

var
  WorkspaceWindowResStrings: array[0..1] of TResStringItem;

initialization
  WorkspaceWindowResStrings[0].Res := @SWorkspaceWindowToMain; WorkspaceWindowResStrings[0].Name := 'SWorkspaceWindowToMain';
  WorkspaceWindowResStrings[1].Res := @SWorkspaceWindowPin; WorkspaceWindowResStrings[1].Name := 'SWorkspaceWindowPin';
  RegisterLangStrings('AppShell.Workspace.Window', WorkspaceWindowResStrings);

finalization
  UnregisterLangStrings(WorkspaceWindowResStrings);

end.
