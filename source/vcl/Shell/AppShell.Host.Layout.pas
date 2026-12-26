/// <summary>
///   셸 배치 문서 — 창 자리·워크벤치·바 밴드·사이드바 줄의 접힘을 <c>Settings</c> 한 곳에 판을 붙여 적는다.
/// </summary>
/// <remarks>
///   <para>절은 <see cref="TShellLayout.Section"/>(기본 <c>shell</c>), 열쇠는 로그인 전 <c>anon</c>, 로그인 뒤
///   사용자 ID 의 해시(<see cref="TShellLayout.KeyForUser"/>)다. 값은 JSON 문서 하나다:</para>
///   <code>{"version":1,"window":"main","workbench":"…","bars":"…","areas":{"left":{"collapsed":false},…},"workspaces":"…"}</code>
///   <para>워크벤치·바는 그 컨트롤의 <c>SaveLayout</c>/<c>LoadLayout</c> 이 내는 글을 그대로 싣는다 — 형식을 두 곳에서
///   알지 않게 한다. 창 자리는 폼의 <c>PositionKey</c> 기구(<c>windows.&lt;키&gt;</c> 절)가 그대로 맡고 문서에는 그 키만
///   적는다. 워크스페이스(떠 있는 창·배치 나무·화면)도 워크스페이스가 내는 글을 그대로 싣는다
///   (<see cref="TShellLayout.OnSaveWorkspaces"/>·<see cref="TShellLayout.Workspaces"/>).</para>
///   <para>주의: <c>Enabled = False</c> 면 읽지도 쓰지도 않는다(<c>PersistLayout</c>). 저장본을 읽으면 끈 뒤에도 옛
///   배치가 돌아온다.</para>
///   <para>주의: 설정 열쇠에 점(<c>.</c>)을 넣지 않는다 — YAML 로 쓸 때 점 있는 열쇠는 건너뛴다. 사용자 열쇠가 해시인
///   까닭이기도 하다(이메일 주소 같은 ID 를 그대로 쓰지 않는다).</para>
/// </remarks>
unit AppShell.Host.Layout;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.BarContainer,
  Vcl.Workbench,
  AppShell.Host.Rail;
{$ENDREGION}

const
  /// <summary>배치 문서의 판. 이보다 큰 판은 읽지 않고 기본 배치로 연다.</summary>
  SHELL_LAYOUT_VERSION = 1;
  /// <summary>배치 문서의 기본 설정 절.</summary>
  SHELL_LAYOUT_SECTION = 'shell';
  /// <summary>로그인 전 열쇠.</summary>
  SHELL_LAYOUT_ANON = 'anon';

type
  /// <summary>셸 배치 문서를 읽고 쓴다.</summary>
  TShellLayout = class
  private
    FBars: TBarContainer;
    FDefaultBars: string;
    FEnabled: Boolean;
    FForm: TCustomForm;
    FLoading: Integer;
    FRails: array[TWorkbenchArea] of TShellRail;
    FSection: string;
    FTimer: TTimer;
    FUserKey: string;
    FWorkbench: TWorkbench;
    FWorkspaces: string;
    FOnSaveWorkspaces: TFunc<string>;
    procedure ApplyDocument(const AText: string);
    function  GetCollapsed(AArea: TWorkbenchArea): Boolean;
    function  GetRail(AArea: TWorkbenchArea): TShellRail;
    function  ScratchSection: string;
    procedure SetRail(AArea: TWorkbenchArea; AValue: TShellRail);
    procedure TimerFired(ASender: TObject);
  public
    /// <summary>문서를 만든다. 아무것도 읽지 않는다.</summary>
    /// <param name="AForm">창 자리를 맡는 폼(<c>PositionKey</c>).</param>
    /// <param name="AWorkbench">워크벤치. nil 이면 건너뛴다.</param>
    /// <param name="ABars">바 밴드 그릇. nil 이면 건너뛴다.</param>
    constructor Create(AForm: TCustomForm; AWorkbench: TWorkbench; ABars: TBarContainer);
    destructor Destroy; override;

    /// <summary>사용자 ID 의 열쇠. 빈 ID 면 <c>anon</c>.</summary>
    class function KeyForUser(const AUserId: string): string; static;

    /// <summary>지금 바 밴드 모습을 「배치 초기화」가 되돌릴 기본으로 기억한다. 저장본을 읽기 전에 부른다.</summary>
    procedure CaptureDefaults;
    /// <summary>
    ///   저장본을 읽어 적용한다. 없거나 깨졌으면 기본 배치. 창 자리도 읽는다.
    /// </summary>
    /// <returns>저장본을 적용했으면 True. <c>Enabled = False</c> 면 아무것도 하지 않고 False.</returns>
    function  Load: Boolean;
    /// <summary>
    ///   워크벤치 배치를 한 번 적고 되읽는다 — 실행 중에 더한 판을 기본 영역에 붙인다(<c>AddPanel</c> 은 배치하지 않는다).
    /// </summary>
    procedure Reapply;
    /// <summary>기본 배치로 되돌린다 — 워크벤치·바 밴드·줄 접힘.</summary>
    procedure Reset;
    /// <summary>문서를 적는다. 창 자리도 적는다. <c>Enabled = False</c> 면 아무것도 하지 않는다.</summary>
    procedure Save;
    /// <summary>잠시 뒤 한 번 저장한다(배치가 잇달아 바뀌는 동안 한 번만 쓴다).</summary>
    procedure ScheduleSave;
    /// <summary>지금 사용자의 배치를 적고, 열쇠를 바꿔 그 사용자의 배치를 읽는다.</summary>
    /// <param name="AUserId">새 사용자 ID. 빈 문자열이면 로그인 전.</param>
    procedure SwitchUser(const AUserId: string);
    /// <summary>지금 모습을 배치 문서 JSON 으로.</summary>
    function  ToJson: string;

    /// <summary>그 영역을 접었는가(줄이 없으면 False).</summary>
    property Collapsed[AArea: TWorkbenchArea]: Boolean read GetCollapsed;
    /// <summary>읽고 쓸 것인가(셸 옵션 <c>PersistLayout</c>).</summary>
    property Enabled: Boolean read FEnabled write FEnabled;
    /// <summary>영역의 줄. 없으면 nil.</summary>
    property Rails[AArea: TWorkbenchArea]: TShellRail read GetRail write SetRail;
    /// <summary>설정 절.</summary>
    property Section: string read FSection write FSection;
    /// <summary>지금 열쇠(<c>anon</c> 또는 사용자 해시).</summary>
    property UserKey: string read FUserKey;
    /// <summary>마지막으로 읽은 문서의 워크스페이스 글. 없으면 빈다 — 셸이 화면을 다시 열 때 쓴다.</summary>
    property Workspaces: string read FWorkspaces;
    /// <summary>적을 때 워크스페이스 글을 받는 손. 비면 적지 않는다.</summary>
    property OnSaveWorkspaces: TFunc<string> read FOnSaveWorkspaces write FOnSaveWorkspaces;
  end;

resourcestring
  SShellLayoutText1 = '셸 배치를 읽지 못해 기본 배치로 엽니다: %s';
  SShellLayoutText2 = '셸 배치 문서의 버전(%d)이 이 셸(%d)보다 새로워 기본 배치로 엽니다';

implementation

{$REGION 'uses'}
uses
  System.Hash.Crypto,
  System.Hash.IO,
  System.Json,
  System.JsonHelpers,
  System.Lang,
  System.Log,
  System.Settings;
{$ENDREGION}

const
  LOG_TAG = 'SHELL';
  SAVE_DELAY_MS = 750;
  SCRATCH_SUFFIX = '.scratch';

{$REGION 'TShellLayout'}
constructor TShellLayout.Create(AForm: TCustomForm; AWorkbench: TWorkbench; ABars: TBarContainer);
begin
  inherited Create;
  FForm := AForm;
  FWorkbench := AWorkbench;
  FBars := ABars;
  FEnabled := True;
  FSection := SHELL_LAYOUT_SECTION;
  FUserKey := SHELL_LAYOUT_ANON;
  FTimer := TTimer.Create(nil);
  FTimer.Enabled := False;
  FTimer.Interval := SAVE_DELAY_MS;
  FTimer.OnTimer := TimerFired;
end;

destructor TShellLayout.Destroy;
begin
  FTimer.Free;
  inherited;
end;

class function TShellLayout.KeyForUser(const AUserId: string): string;
begin
  if AUserId = '' then
  begin
    Exit(SHELL_LAYOUT_ANON);
  end;

  Result := 'u' + Copy(THashIO.DigestStringHex(daSHA256, AnsiLowerCase(AUserId)), 1, 16);
end;

function TShellLayout.GetRail(AArea: TWorkbenchArea): TShellRail;
begin
  Result := FRails[AArea];
end;

procedure TShellLayout.SetRail(AArea: TWorkbenchArea; AValue: TShellRail);
begin
  FRails[AArea] := AValue;
end;

function TShellLayout.GetCollapsed(AArea: TWorkbenchArea): Boolean;
begin
  Result := Assigned(FRails[AArea]) and FRails[AArea].Collapsed;
end;

function TShellLayout.ScratchSection: string;
begin
  Result := FSection + SCRATCH_SUFFIX;
end;

procedure TShellLayout.CaptureDefaults;
begin
  if Assigned(FBars) then
  begin
    FBars.CaptureDefaultLayout;
    FDefaultBars := FBars.SaveLayout;
  end;
end;

function TShellLayout.ToJson: string;
begin
  var LRoot := TJsonObject.Create;
  try
    LRoot.I['version'] := SHELL_LAYOUT_VERSION;
    if Assigned(FForm) then
    begin
      LRoot.S['window'] := FForm.PositionKey;
    end;

    if Assigned(FWorkbench) then
    begin
      { 주의: 워크벤치는 제 설정 절에만 쓸 줄 안다 — 잠깐 빌린 절에 쓰게 하고 곧바로 지운다. 형식을 여기서 다시
        만들면 워크벤치가 판을 올릴 때 이 문서만 낡는다. }
      var LOld := FWorkbench.SettingsSection;
      FWorkbench.SettingsSection := ScratchSection;
      try
        FWorkbench.SaveLayout;
        LRoot.S['workbench'] := TAppConfig.Default.ReadString(ScratchSection + '.' + WB_SETTINGS_KEY, '');
      finally
        TAppConfig.Default.Delete(ScratchSection + '.' + WB_SETTINGS_KEY);
        FWorkbench.SettingsSection := LOld;
      end;
    end;

    if Assigned(FBars) then
    begin
      LRoot.S['bars'] := FBars.SaveLayout;
    end;

    var LAreas := LRoot.O['areas'];
    for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
    begin
      if Assigned(FRails[LArea]) then
      begin
        LAreas.O[LArea.ToString].B['collapsed'] := FRails[LArea].Collapsed;
      end;
    end;

    if Assigned(FOnSaveWorkspaces) then
    begin
      LRoot.S['workspaces'] := FOnSaveWorkspaces();
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TShellLayout.ApplyDocument(const AText: string);
var
  LWorkbench: string;
  LBars: string;
  LRoot: TJsonObject;
begin
  LWorkbench := '';
  LBars := '';
  LRoot := nil;
  if AText <> '' then
  begin
    LRoot := TJsonHelper.TryParseObj(AText);
    if not Assigned(LRoot) then
    begin
      TLog.Instance.Warn(SRes(@SShellLayoutText1, ['JSON']), LOG_TAG);
    end;
  end;

  try
    if Assigned(LRoot) and (LRoot.I['version'] > SHELL_LAYOUT_VERSION) then
    begin
      TLog.Instance.Warn(SRes(@SShellLayoutText2, [LRoot.I['version'], SHELL_LAYOUT_VERSION]), LOG_TAG);
      FreeAndNil(LRoot);
    end;

    FWorkspaces := '';
    if Assigned(LRoot) then
    begin
      LWorkbench := LRoot.S['workbench'];
      LBars := LRoot.S['bars'];
      FWorkspaces := LRoot.S['workspaces'];
    end;

    if Assigned(FWorkbench) then
    begin
      var LOld := FWorkbench.SettingsSection;
      FWorkbench.SettingsSection := ScratchSection;
      try
        if LWorkbench <> '' then
        begin
          TAppConfig.Default.WriteString(ScratchSection + '.' + WB_SETTINGS_KEY, LWorkbench);
        end
        else
        begin
          TAppConfig.Default.Delete(ScratchSection + '.' + WB_SETTINGS_KEY);
        end;

        // 저장본이 없으면 워크벤치가 기본 배치 뒤 OnLegacyLayout 을 한 번 부른다(옛 설정을 옮겨 올 자리).
        FWorkbench.LoadLayout;
      finally
        TAppConfig.Default.Delete(ScratchSection + '.' + WB_SETTINGS_KEY);
        FWorkbench.SettingsSection := LOld;
      end;
    end;

    if Assigned(FBars) then
    begin
      if LBars <> '' then
      begin
        FBars.LoadLayout(LBars);
      end
      else
      if FDefaultBars <> '' then
      begin
        FBars.LoadLayout(FDefaultBars);
      end;
    end;

    for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
    begin
      if not Assigned(FRails[LArea]) then
      begin
        Continue;
      end;

      var LCollapsed := False;
      if Assigned(LRoot) then
      begin
        LCollapsed := LRoot.O['areas'].O[LArea.ToString].B['collapsed'];
      end;

      FRails[LArea].Collapsed := LCollapsed;
    end;
  finally
    LRoot.Free;
  end;
end;

function TShellLayout.Load: Boolean;
begin
  Result := False;
  if not FEnabled then
  begin
    Exit;
  end;

  // 주의: 설정은 스스로 읽히지 않는다 — 읽기 전에 부르지 않으면 빈 값을 읽고, 쓸 때 파일의 다른 절을 날린다.

  Inc(FLoading);
  try
    if Assigned(FForm) and (FForm.PositionKey <> '') then
    begin
      FForm.LoadWindowPosition;
    end;

    var LText := TAppConfig.Default.ReadString(FSection + '.' + FUserKey, '');
    ApplyDocument(LText);
    Result := LText <> '';
  finally
    Dec(FLoading);
  end;
end;

procedure TShellLayout.Reapply;
begin
  if not Assigned(FWorkbench) then
  begin
    Exit;
  end;

  Inc(FLoading);
  try
    // 접힘은 그대로 둔다 — 워크벤치만 되읽으면 접힌 영역의 보임(감춤)도 저장본 그대로 돌아온다.
    var LOld := FWorkbench.SettingsSection;
    FWorkbench.SettingsSection := ScratchSection;
    try
      FWorkbench.SaveLayout;
      FWorkbench.LoadLayout;
    finally
      TAppConfig.Default.Delete(ScratchSection + '.' + WB_SETTINGS_KEY);
      FWorkbench.SettingsSection := LOld;
    end;
  finally
    Dec(FLoading);
  end;
end;

procedure TShellLayout.Reset;
begin
  Inc(FLoading);
  try
    if Assigned(FWorkbench) then
    begin
      FWorkbench.HiddenAll := False;
      FWorkbench.ResetLayout;
    end;

    if Assigned(FBars) then
    begin
      FBars.RestoreDefaultLayout;
    end;

    for var LArea := Low(TWorkbenchArea) to High(TWorkbenchArea) do
    begin
      if Assigned(FRails[LArea]) then
      begin
        FRails[LArea].Collapsed := False;
      end;
    end;

    // 기본 배치는 아래 영역을 감춘다 — 줄의 접힘을 그것에 맞추지 않으면 줄은 펼쳤다고 그린다.
    if Assigned(FWorkbench) and Assigned(FRails[waBottom]) and not FWorkbench.AreaVisible[waBottom] then
    begin
      FRails[waBottom].Collapsed := True;
    end;
  finally
    Dec(FLoading);
  end;

  ScheduleSave;
end;

procedure TShellLayout.Save;
begin
  FTimer.Enabled := False;
  if not FEnabled then
  begin
    Exit;
  end;

  TAppConfig.Default.WriteString(FSection + '.' + FUserKey, ToJson);
  if Assigned(FForm) and (FForm.PositionKey <> '') and FForm.HandleAllocated then
  begin
    FForm.SaveWindowPosition;
  end;
end;

procedure TShellLayout.ScheduleSave;
begin
  if not FEnabled or (FLoading > 0) then
  begin
    Exit;
  end;

  FTimer.Enabled := False;
  FTimer.Enabled := True;
end;

procedure TShellLayout.SwitchUser(const AUserId: string);
begin
  var LKey := KeyForUser(AUserId);
  if LKey = FUserKey then
  begin
    Exit;
  end;

  Save;
  FUserKey := LKey;
  Load;
end;

procedure TShellLayout.TimerFired(ASender: TObject);
begin
  FTimer.Enabled := False;
  Save;
end;
{$ENDREGION}

var
  HostLayoutResStrings: array[0..1] of TResStringItem;

initialization
  HostLayoutResStrings[0].Res := @SShellLayoutText1; HostLayoutResStrings[0].Name := 'SShellLayoutText1';
  HostLayoutResStrings[1].Res := @SShellLayoutText2; HostLayoutResStrings[1].Name := 'SShellLayoutText2';
  RegisterLangStrings('AppShell.Host.Layout', HostLayoutResStrings);

finalization
  UnregisterLangStrings(HostLayoutResStrings);

end.
