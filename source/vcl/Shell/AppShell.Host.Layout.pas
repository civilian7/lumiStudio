/// <summary>
///   Shell layout document: writes window position, workbench, bar bands and collapsed state of the sidebar strips in
///   one place in <c>Settings</c>, with a version.
/// </summary>
/// <remarks>
///   <para>The section is <see cref="TShellLayout.Section"/> (default <c>shell</c>) and the key is <c>anon</c> before
///   login, and after login a hash of the user ID (<see cref="TShellLayout.KeyForUser"/>). The value is one JSON
///   document:</para>
///   <code>{"version":1,"window":"main","workbench":"…","bars":"…","areas":{"left":{"collapsed":false},…},"workspaces":"…"}</code>
///   <para>Workbench and bars carry the text their <c>SaveLayout</c>/<c>LoadLayout</c> produces as is: so that the
///   format is not known in two places. The window position is handled by the form's <c>PositionKey</c> mechanism
///   (the <c>windows.&lt;key&gt;</c> section) and only the key is written in the document. The workspace (floating
///   windows, layout tree, screens) also carries the text the workspace produces
///   (<see cref="TShellLayout.OnSaveWorkspaces"/>, <see cref="TShellLayout.Workspaces"/>).</para>
///   <para>Warning: if <c>Enabled = False</c>, neither reads nor writes (<c>PersistLayout</c>). Reading a saved copy
///   would bring back the old layout even after turning it off.</para>
///   <para>Warning: do not put a dot (<c>.</c>) in a settings key: a dotted key is skipped when writing YAML. That is
///   also why the user key is a hash (an ID such as an email address is not used as is).</para>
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
  /// <summary>Version of the layout document. A higher version is not read, and it opens with the default
/// layout.</summary>
  SHELL_LAYOUT_VERSION = 1;
  /// <summary>Default settings section of the layout document.</summary>
  SHELL_LAYOUT_SECTION = 'shell';
  /// <summary>Key before login.</summary>
  SHELL_LAYOUT_ANON = 'anon';

type
  /// <summary>Reads and writes the shell layout document.</summary>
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
    /// <summary>Creates the document. Reads nothing.</summary>
    /// <param name="AForm">Form that handles the window position (<c>PositionKey</c>).</param>
    /// <param name="AWorkbench">Workbench. Skipped if nil.</param>
    /// <param name="ABars">Bar band container. Skipped if nil.</param>
    constructor Create(AForm: TCustomForm; AWorkbench: TWorkbench; ABars: TBarContainer);
    destructor Destroy; override;

    /// <summary>Key of a user ID. <c>anon</c> for an empty ID.</summary>
    class function KeyForUser(const AUserId: string): string; static;

    /// <summary>Remembers the current look of the bar bands as the default "reset layout" returns to. Call before reading
/// the saved copy.</summary>
    procedure CaptureDefaults;
    /// <summary>
    ///   Reads the saved copy and applies it. If missing or broken, the default layout. Also reads the window position.
    /// </summary>
    /// <returns>True if the saved copy was applied. If <c>Enabled = False</c>, does nothing and returns False.</returns>
    function  Load: Boolean;
    /// <summary>
    ///   Writes the workbench layout once and reads it back: attaches panes added during the run to their default area
    ///   (<c>AddPanel</c> does not lay them out).
    /// </summary>
    procedure Reapply;
    /// <summary>Returns to the default layout: workbench, bar bands, strip collapsing.</summary>
    procedure Reset;
    /// <summary>Writes the document. Also writes the window position. Does nothing if <c>Enabled = False</c>.</summary>
    procedure Save;
    /// <summary>Saves once a little later (writes only once while the layout keeps changing).</summary>
    procedure ScheduleSave;
    /// <summary>Writes the current user's layout, changes the key and reads that user's layout.</summary>
    /// <param name="AUserId">New user ID. An empty string means before login.</param>
    procedure SwitchUser(const AUserId: string);
    /// <summary>The current look as layout document JSON.</summary>
    function  ToJson: string;

    /// <summary>Whether that area is collapsed (False if there is no strip).</summary>
    property Collapsed[AArea: TWorkbenchArea]: Boolean read GetCollapsed;
    /// <summary>Whether to read and write (shell option <c>PersistLayout</c>).</summary>
    property Enabled: Boolean read FEnabled write FEnabled;
    /// <summary>The strip of an area. nil if none.</summary>
    property Rails[AArea: TWorkbenchArea]: TShellRail read GetRail write SetRail;
    /// <summary>Settings section.</summary>
    property Section: string read FSection write FSection;
    /// <summary>Current key (<c>anon</c> or the user hash).</summary>
    property UserKey: string read FUserKey;
    /// <summary>Workspace text of the last read document. Empty if none: the shell uses it when reopening
/// screens.</summary>
    property Workspaces: string read FWorkspaces;
    /// <summary>Handler that receives the workspace text when writing. If empty, it is not written.</summary>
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
