/// <summary>
///   애플리케이션 설정 통합 관리. YAML 파일로 저장/로드합니다.
///   데이터 기반: GetStr/GetInt/GetBool/GetFloat + SetStr/SetInt/SetBool/SetFloat.
/// </summary>
unit System.Settings;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Classes,
  System.IOUtils,
  System.Generics.Collections,
  Winapi.Windows,
  System.Yaml;
{$ENDREGION}

type
  /// <summary>
  ///   편집 확정(Enter) 후 커서 이동 방향
  /// </summary>
  TEditEnterAction = (eaNone, eaRight, eaDown);

const
  /// <summary>Enter 로 편집을 마쳤을 때의 기본 이동 — <b>아래 칸</b>.</summary>
  /// <remarks>
  ///   주의: 표는 세로로 채운다 — 같은 열을 사람마다 차례로 적는 것이 표를 쓰는
  ///   가장 흔한 모양이라, 제자리에 머무르면 매 줄 방향키를 한 번 더 눌러야 한다.
  ///   주의: 값을 저장한 적이 없는 사용자에게 적용된다. 설정에 적힌 값이 있으면 그것이 이긴다.
  /// </remarks>
  SC_DEFAULT_GRID_ENTER_ACTION = eaDown;

type

  /// <summary>
  ///   애플리케이션 설정 싱글톤. data/settings.yaml 파일로 저장/로드합니다.
  /// </summary>
  TSettings = class sealed
  strict private
    class var FInstance: TSettings;
  private
    FCmdOverrides: TDictionary<string, string>;
    FDirty: Boolean;
    FFilePath: string;
    FLoaded: Boolean;
    FLock: TObject;
    FYaml: TYaml;

    FOnChanged: TProc<string>;

    function  GetGridAutoCommit: Boolean;
    function  GetGridEditEnterAction: TEditEnterAction;
    procedure SetGridAutoCommit(AValue: Boolean);
    procedure SetGridEditEnterAction(AValue: TEditEnterAction);
  public
    class constructor Create;
    class destructor Destroy;

    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   설정 파일을 로드합니다. 앱 시작 시 스플래시 후 호출합니다.
    /// </summary>
    class procedure InitSettings;

    /// <summary>YAML 파일에서 설정을 읽습니다.</summary>
    /// <remarks>파일이 없으면 현재 값을 유지합니다. 읽기에 실패하면 파일을 백업 위치로 옮기려 시도하고 설정을 비웁니다.</remarks>
    procedure Load;
    /// <summary>메모리의 설정을 임시 YAML 파일에 쓴 뒤 설정 파일을 교체합니다.</summary>
    /// <remarks>주의: 설정을 로드하기 전에 호출하면 파일에 쓰지 않고 반환합니다.</remarks>
    procedure Save;

    /// <summary>
    ///   변경된 내용이 있으면 저장합니다. 앱 종료 시 호출합니다.
    /// </summary>
    procedure FlushIfDirty;

    { ---- 범용 접근 ---- }
    /// <summary>지정한 설정을 불리언으로 읽으며 커맨드라인 값을 우선합니다.</summary>
    /// <remarks>주의: 커맨드라인 값은 대소문자를 무시한 true 또는 1일 때만 True이며, 그 외에는 ADefault와 관계없이 False입니다.</remarks>
    function  GetBool(const ASection, AKey: string; ADefault: Boolean = False): Boolean;
    /// <summary>지정한 설정을 실수로 읽으며 커맨드라인 값을 우선합니다. 값이 없거나 변환할 수 없으면 ADefault를 반환합니다.</summary>
    /// <remarks>주의: YAML 값은 소수점으로 점을 사용하고, 커맨드라인 값은 현재 로캘의 소수점 구분자를 따릅니다.</remarks>
    function  GetFloat(const ASection, AKey: string; ADefault: Double = 0): Double;
    /// <summary>지정한 설정을 정수로 읽으며 커맨드라인 값을 우선합니다. 값이 없거나 변환할 수 없으면 ADefault를 반환합니다.</summary>
    function  GetInt(const ASection, AKey: string; ADefault: Integer = 0): Integer;
    /// <summary>지정한 설정을 문자열로 읽습니다. 커맨드라인 값이 있으면 빈 문자열도 그대로 반환하며, YAML 값이 없거나 비어 있으면 ADefault를 반환합니다.</summary>
    function  GetStr(const ASection, AKey: string; const ADefault: string = ''): string;
    /// <summary>지정한 섹션의 키에 불리언 값을 기록하고 저장이 필요한 상태로 표시합니다.</summary>
    procedure SetBool(const ASection, AKey: string; AValue: Boolean);
    /// <summary>지정한 섹션의 키에 점을 소수점으로 쓰는 실수 값을 기록하고 저장이 필요한 상태로 표시합니다.</summary>
    procedure SetFloat(const ASection, AKey: string; AValue: Double);
    /// <summary>지정한 섹션의 키에 정수 값을 기록하고 저장이 필요한 상태로 표시합니다.</summary>
    procedure SetInt(const ASection, AKey: string; AValue: Integer);
    /// <summary>지정한 섹션의 키에 문자열을 기록하고 저장이 필요한 상태로 표시합니다.</summary>
    procedure SetStr(const ASection, AKey, AValue: string);

    /// <summary>
    ///   섹션.키가 존재하는지.
    /// </summary>
    function Has(const ASection, AKey: string): Boolean;
    /// <summary>
    ///   섹션.키 삭제. 성공 시 True.
    /// </summary>
    function Delete(const ASection, AKey: string): Boolean;
    /// <summary>
    ///   모든 섹션 이름.
    /// </summary>
    function GetSections: TArray<string>;
    /// <summary>
    ///   지정 섹션의 키 이름 목록.
    /// </summary>
    function GetKeys(const ASection: string): TArray<string>;

    { ---- 직렬화 (설정 다이얼로그 통신용) ---- }

    /// <summary>
    ///   현재 설정을 JSON 문자열로 직렬화합니다.
    /// </summary>
    function ToJson: string;
    /// <summary>
    ///   JSON 문자열에서 설정을 역직렬화하고 저장합니다.
    /// </summary>
    procedure ApplyFromJson(const AJson: string);

    { ---- 편의 프로퍼티 (자주 사용하는 항목) ---- }

    /// <summary>그리드 편집 변경을 자동으로 커밋할지 정합니다. 기본값은 False입니다.</summary>
    property GridAutoCommit: Boolean read GetGridAutoCommit write SetGridAutoCommit;
    /// <summary>Enter로 그리드 편집을 확정한 뒤 커서를 어느 칸으로 옮길지 정합니다. 값이 없거나 범위를 벗어나면 아래 칸으로 이동합니다.</summary>
    property GridEditEnterAction: TEditEnterAction read GetGridEditEnterAction write SetGridEditEnterAction;

    /// <summary>
    ///   커맨드라인에서 --section.key=value 형태 파라미터를 파싱하여 오버라이드에 등록.
    /// </summary>
    procedure ParseCommandLine;
    /// <summary>
    ///   오버라이드 값이 있는지 확인합니다.
    /// </summary>
    function HasOverride(const ASection, AKey: string): Boolean;

    /// <summary>클래스 초기화 시 생성되는 애플리케이션 공용 설정 인스턴스를 반환합니다.</summary>
    class property Instance: TSettings read FInstance;

    /// <summary>설정 값을 쓰거나 키를 삭제한 뒤 섹션.키를 전달하는 콜백입니다. JSON 설정을 적용한 뒤에는 *를 전달합니다.</summary>
    property OnChanged: TProc<string> read FOnChanged write FOnChanged;
  end;

implementation

{$REGION 'uses'}
uses
  System.Global,
  System.JsonDataObjects,
  System.Lang,
  System.Log,
  System.Utils;
{$ENDREGION}

{$REGION 'TSettings'}

class constructor TSettings.Create;
begin
  FInstance := TSettings.Create;
end;

class destructor TSettings.Destroy;
begin
  FreeAndNil(FInstance);
end;

class procedure TSettings.InitSettings;
begin
  if (FInstance <> nil) and not FInstance.FLoaded then
    FInstance.Load;
end;

constructor TSettings.Create;
begin
  inherited;

  FFilePath := TGlobal.GetFullPath('config', 'settings.yaml');
  FLock := TObject.Create;
  FCmdOverrides := TDictionary<string, string>.Create;
  FYaml := TYaml.Create;

  FYaml.SetSectionComment('general', 'General settings');
  FYaml.SetSectionComment('editor', 'Editor settings');
  FYaml.SetSectionComment('grid', 'Grid settings');
  FYaml.SetSectionComment('sql', 'SQL settings');
  FYaml.SetSectionComment('terminal', 'Terminal settings');
  FYaml.SetSectionComment('history', 'History settings');
  FYaml.SetSectionComment('layout', 'Layout settings');
  FYaml.SetSectionComment('ai', 'AI settings');
  FYaml.SetSectionComment('erd', 'ERD viewer settings');
  FYaml.SetSectionComment('qb', 'Query builder settings');
  FYaml.SetSectionComment('git', 'Git settings');
  FYaml.SetSectionComment('email', 'Email settings');
end;

destructor TSettings.Destroy;
begin
  FCmdOverrides.Free;
  FYaml.Free;
  FLock.Free;

  inherited;
end;

procedure TSettings.Load;
begin
  if not TFile.Exists(FFilePath) then
  begin
    FLoaded := True;
    Exit;  { 첫 실행 — 기본값 유지 }
  end;

  { 파일을 읽지 못한 것(잠금·권한: 백신 검사, 백업 도구, 다른 인스턴스)은 손상이 아니다.
    잠깐 잠긴 경우를 위해 몇 번 다시 읽고, 끝내 못 읽으면 기본값으로 계속하되 FLoaded 를
    False 로 두어 Save 가 사용자의 파일을 기본값으로 덮어쓰지 못하게 한다 }
  for var Attempt := 1 to 5 do
  begin
    try
      FYaml.LoadFromFile(FFilePath);
      FLoaded := True;
      Exit;
    except
      on E: Exception do
      begin
        if (E is EStreamError) or (E is EInOutError) or (E is EOSError) then
        begin
          if Attempt < 5 then
          begin
            Sleep(100 * Attempt);
            Continue;
          end;
          ODS('[Settings] cannot read %s (%s), defaults used, the file is left as it is', [FFilePath, E.Message]);
          FYaml.Clear;
          Exit;
        end;

        { 읽었지만 해석하지 못함: 손상. .corrupted_yyyymmddhhnnss 로 옮기고 기본값으로 계속.
          옮기지 못하면 원본이 그대로 있으므로 저장하지 않는다(FLoaded = False) }
        var LBackup := FFilePath + '.corrupted_' + FormatDateTime('yyyymmddhhnnss', Now);
        FYaml.Clear;
        try
          TFile.Move(FFilePath, LBackup);
          ODS('[Settings] corrupt file moved: %s -> %s (%s)', [FFilePath, LBackup, E.Message]);
          FLoaded := True;
        except
          on E2: Exception do
            ODS('[Settings] cannot move corrupt file %s (%s), not saving over it', [FFilePath, E2.Message]);
        end;
        Exit;
      end;
    end;
  end;
end;

procedure TSettings.Save;
begin
  { 비정상 상태 감시 — Load 가 끝나지 않은 상태에서 Save 호출되면 settings.yaml
    이 빈 상태로 덮어써질 위험. 이전에 'dialect:' 만 남는 truncation 의 원인
    추정. 호출자 추적을 위해 경고 + 무시. }
  if not FLoaded then
  begin
    try
      System.Log.TLog.Instance.Warn(
        '[Settings.Save] called before Load — skipped to avoid truncation');
    except
    end;
    Exit;
  end;

  { Atomic 패턴: temp 파일에 쓴 후 원자적 교체. 쓰기 도중 크래시 / 정전 시
    기존 settings.yaml 이 부분 truncate 되어 다음 부팅 시 손상 복구 분기로
    빠지는 문제 방지. (System.AtomicFile 의존 회피 — core 유닛이므로 self-contained) }
  var LTmp := FFilePath + '.tmp';
  var LDir := TPath.GetDirectoryName(FFilePath);
  if LDir <> '' then
    TDirectory.CreateDirectory(LDir);

  { FYaml 읽기는 SetStr 등의 쓰기와 동일 락으로 보호 — 저장 중 동시 변경으로 인한 손상 방지 }
  System.TMonitor.Enter(FLock);
  try
    try
      FYaml.SaveToFile(LTmp);
    except
      { 쓰기 실패(디스크 풀/권한 등) — 부분 생성된 temp 를 정리 후 재전파. }
      try
        TFile.Delete(LTmp);
      except
        { 의도적 무시 — 청소일 뿐이다. 여기서 예외가 새면 아래 bare raise 가 실행되지 못해
          진짜 원인이 사라진다. }
      end;

      raise;
    end;
  finally
    System.TMonitor.Exit(FLock);
  end;

  { rename 전에 temp 파일 데이터를 디스크로 강제 플러시 — 크래시/정전 시 0바이트·부분
    파일이 남지 않도록 한다. MOVEFILE_WRITE_THROUGH 는 rename 메타데이터만 보장하므로
    SaveToFile 이 쓴 데이터의 내구성은 별도로 확보해야 한다. }
  var LHandle := Winapi.Windows.CreateFileW(PWideChar(LTmp),
    Winapi.Windows.GENERIC_WRITE, Winapi.Windows.FILE_SHARE_READ, nil,
    Winapi.Windows.OPEN_EXISTING, Winapi.Windows.FILE_ATTRIBUTE_NORMAL, 0);

  if LHandle <> Winapi.Windows.INVALID_HANDLE_VALUE then
  begin
    try
      Winapi.Windows.FlushFileBuffers(LHandle);
    finally
      Winapi.Windows.CloseHandle(LHandle);
    end;
  end;

  if not Winapi.Windows.MoveFileExW(PWideChar(LTmp), PWideChar(FFilePath),
    Winapi.Windows.MOVEFILE_REPLACE_EXISTING or
    Winapi.Windows.MOVEFILE_WRITE_THROUGH) then
  begin
    var LErr := Winapi.Windows.GetLastError;
    try
      TFile.Delete(LTmp);
    except
    end;

    RaiseLastOSError(LErr);
  end;
  FDirty := False;
end;

procedure TSettings.FlushIfDirty;
begin
  if not FDirty then
    Exit;

  { 종료 시 호출되는 fail-safe 훅 — 디스크 풀/파일 잠금 등으로 저장이 실패해도
    종료 시퀀스를 예외로 중단시키지 않도록 swallow 하고 진단 로그만 남긴다. }
  try
    Save;
  except
    on E: Exception do
      ODS('[Settings] FlushIfDirty save failed: %s', [E.Message]);
  end;
end;

procedure TSettings.ParseCommandLine;
begin
  FCmdOverrides.Clear;

  var I := 1;
  while I <= ParamCount do
  begin
    var LParam := ParamStr(I);

    { 단축 플래그 }
    if SameText(LParam, '--mcp') then
    begin
      FCmdOverrides.AddOrSetValue('general.mcpServer', 'true');
      Inc(I);
      Continue;
    end;

    { --config-file <filename>: 설정 파일 머지 (기존 값 위에 오버레이) }
    if SameText(LParam, '--config-file') and (I < ParamCount) then
    begin
      Inc(I);
      var LFile := ParamStr(I);
      if FileExists(LFile) then
      begin
        { 손상된 YAML 은 ScannerError 를 던진다 — 머지 실패가 앱 시작을
          죽이지 않도록 격리하고 진단 로그만 남긴다. }
        try
          FYaml.MergeFromFile(LFile);
        except
          on E: Exception do
            ODS('[Settings] --config-file merge failed (%s): %s', [LFile, E.Message]);
        end;
      end;
      Inc(I);
      Continue;
    end;

    { --section.key=value 형태 }
    if LParam.StartsWith('--') then
    begin
      var LBody := LParam.Substring(2);
      var LEq := LBody.IndexOf('=');
      if LEq > 0 then
        FCmdOverrides.AddOrSetValue(LBody.Substring(0, LEq), LBody.Substring(LEq + 1));
    end;

    Inc(I);
  end;
end;

{ ---- 범용 접근 ---- }

// 스레드 안전: FYaml/FCmdOverrides 공유 상태를 FLock(System.TMonitor, 재진입 가능)으로 보호한다.
// Set 계열의 FOnChanged 콜백은 락 밖에서 호출해 콜백-내-외부락 데드락을 피한다.

function TSettings.HasOverride(const ASection, AKey: string): Boolean;
begin
  System.TMonitor.Enter(FLock);
  try
    Result := FCmdOverrides.ContainsKey(ASection + '.' + AKey);
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

function TSettings.GetStr(const ASection, AKey: string; const ADefault: string): string;
begin
  System.TMonitor.Enter(FLock);
  try
    if FCmdOverrides.TryGetValue(ASection + '.' + AKey, Result) then
      Exit;

    Result := FYaml.GetStr(ASection, AKey, ADefault);
    if Result = '' then
      Result := ADefault;
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

function TSettings.GetInt(const ASection, AKey: string; ADefault: Integer): Integer;
begin
  System.TMonitor.Enter(FLock);
  try
    var LVal: string;
    if FCmdOverrides.TryGetValue(ASection + '.' + AKey, LVal) then
      Exit(StrToIntDef(LVal, ADefault));

    Result := FYaml.GetInt(ASection, AKey, ADefault);
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

function TSettings.GetBool(const ASection, AKey: string; ADefault: Boolean): Boolean;
begin
  System.TMonitor.Enter(FLock);
  try
    var LVal: string;
    if FCmdOverrides.TryGetValue(ASection + '.' + AKey, LVal) then
      Exit(SameText(LVal, 'true') or (LVal = '1'));

    Result := FYaml.GetBool(ASection, AKey, ADefault);
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

function TSettings.GetFloat(const ASection, AKey: string; ADefault: Double): Double;
begin
  System.TMonitor.Enter(FLock);
  try
    var LVal: string;
    if FCmdOverrides.TryGetValue(ASection + '.' + AKey, LVal) then
      Exit(StrToFloatDef(LVal, ADefault));

    Result := FYaml.GetFloat(ASection, AKey, ADefault);
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

procedure TSettings.SetStr(const ASection, AKey, AValue: string);
begin
  System.TMonitor.Enter(FLock);
  try
    FYaml.SetStr(ASection, AKey, AValue);
    FDirty := True;
  finally
    System.TMonitor.Exit(FLock);
  end;

  if Assigned(FOnChanged) then
    FOnChanged(ASection + '.' + AKey);
end;

procedure TSettings.SetInt(const ASection, AKey: string; AValue: Integer);
begin
  System.TMonitor.Enter(FLock);
  try
    FYaml.SetInt(ASection, AKey, AValue);
    FDirty := True;
  finally
    System.TMonitor.Exit(FLock);
  end;

  if Assigned(FOnChanged) then
    FOnChanged(ASection + '.' + AKey);
end;

procedure TSettings.SetBool(const ASection, AKey: string; AValue: Boolean);
begin
  System.TMonitor.Enter(FLock);
  try
    FYaml.SetBool(ASection, AKey, AValue);
    FDirty := True;
  finally
    System.TMonitor.Exit(FLock);
  end;

  if Assigned(FOnChanged) then
    FOnChanged(ASection + '.' + AKey);
end;

procedure TSettings.SetFloat(const ASection, AKey: string; AValue: Double);
begin
  System.TMonitor.Enter(FLock);
  try
    FYaml.SetFloat(ASection, AKey, AValue);
    FDirty := True;
  finally
    System.TMonitor.Exit(FLock);
  end;

  if Assigned(FOnChanged) then
    FOnChanged(ASection + '.' + AKey);
end;

function TSettings.Has(const ASection, AKey: string): Boolean;
begin
  System.TMonitor.Enter(FLock);
  try
    Result := FYaml.Has(ASection, AKey);
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

function TSettings.Delete(const ASection, AKey: string): Boolean;
begin
  System.TMonitor.Enter(FLock);
  try
    Result := FYaml.Delete(ASection, AKey);
    if Result then
    begin
      FDirty := True;
    end;
  finally
    System.TMonitor.Exit(FLock);
  end;

  if Result and Assigned(FOnChanged) then
    FOnChanged(ASection + '.' + AKey);
end;

function TSettings.GetSections: TArray<string>;
begin
  System.TMonitor.Enter(FLock);
  try
    Result := FYaml.GetSections;
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

function TSettings.GetKeys(const ASection: string): TArray<string>;
begin
  System.TMonitor.Enter(FLock);
  try
    Result := FYaml.GetKeys(ASection);
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

{ ---- 편의 프로퍼티 ---- }

function TSettings.GetGridAutoCommit: Boolean;
begin
  Result := GetBool('general', 'autoCommit', False);
end;

procedure TSettings.SetGridAutoCommit(AValue: Boolean);
begin
  SetBool('general', 'autoCommit', AValue);
end;

function TSettings.GetGridEditEnterAction: TEditEnterAction;
var
  LVal: Integer;
begin
  LVal := GetInt('grid', 'editEnterAction', Ord(SC_DEFAULT_GRID_ENTER_ACTION));

  if (LVal >= Ord(Low(TEditEnterAction))) and (LVal <= Ord(High(TEditEnterAction))) then
  begin
    Result := TEditEnterAction(LVal);
  end
  else
  begin
    // 설정 파일이 손상돼 범위 밖 숫자가 들어와도 기본 동작으로 되돌아간다.
    Result := SC_DEFAULT_GRID_ENTER_ACTION;
  end;
end;

procedure TSettings.SetGridEditEnterAction(AValue: TEditEnterAction);
begin
  SetInt('grid', 'editEnterAction', Ord(AValue));
end;

{ ---- 직렬화 ---- }

function TSettings.ToJson: string;
begin
Result := BuildJson(
  procedure(LJson: TJsonObject)
  begin
    { General }
    LJson.O['general'].S['theme'] := GetStr('general', 'theme', 'dark');
    LJson.O['general'].S['language'] := GetStr('general', 'language', 'ko');
    LJson.O['general'].S['uiFont'] := GetStr('general', 'uiFont', SLang('system.font'));
    LJson.O['general'].I['uiFontSize'] := GetInt('general', 'uiFontSize', 12);
    LJson.O['general'].B['checkUpdate'] := GetBool('general', 'checkUpdate', False);
    LJson.O['general'].B['autoCommit'] := GetBool('general', 'autoCommit', False);

    { Editor }
    LJson.O['editor'].S['fontName'] := GetStr('editor', 'fontName', 'Consolas');
    LJson.O['editor'].I['fontSize'] := GetInt('editor', 'fontSize', 14);
    LJson.O['editor'].I['tabSize'] := GetInt('editor', 'tabSize', 4);
    LJson.O['editor'].B['wordWrap'] := GetBool('editor', 'wordWrap', False);
    LJson.O['editor'].B['minimap'] := GetBool('editor', 'minimap', False);
    LJson.O['editor'].B['lineNumbers'] := GetBool('editor', 'lineNumbers', True);
    LJson.O['editor'].B['highlightCurrentLine'] := GetBool('editor', 'highlightCurrentLine', True);
    LJson.O['editor'].B['bracketMatching'] := GetBool('editor', 'bracketMatching', True);
    LJson.O['editor'].B['autoCloseBrackets'] := GetBool('editor', 'autoCloseBrackets', True);
    LJson.O['editor'].B['autoIndent'] := GetBool('editor', 'autoIndent', True);
    LJson.O['editor'].S['cursorStyle'] := GetStr('editor', 'cursorStyle', 'line');
    LJson.O['editor'].S['renderWhitespace'] := GetStr('editor', 'renderWhitespace', 'none');
    LJson.O['editor'].B['smoothScrolling'] := GetBool('editor', 'smoothScrolling', False);
    LJson.O['editor'].S['keymap'] := GetStr('editor', 'keymap', 'default');

    { Grid }
    LJson.O['grid'].I['autoFitMaxWidth'] := GetInt('grid', 'autoFitMaxWidth', 500);
    LJson.O['grid'].I['autoFitPadding'] := GetInt('grid', 'autoFitPadding', 12);
    LJson.O['grid'].I['editEnterAction'] := GetInt('grid', 'editEnterAction',
      Ord(SC_DEFAULT_GRID_ENTER_ACTION));
    LJson.O['grid'].I['nullStyle'] := GetInt('grid', 'nullStyle', 2);
    LJson.O['grid'].I['nullBgColor'] := GetInt('grid', 'nullBgColor', 0);
    LJson.O['grid'].I['resultHeightPct'] := GetInt('grid', 'resultHeightPct', 40);
    LJson.O['grid'].I['defaultLimit'] := GetInt('grid', 'defaultLimit', 1000);
    LJson.O['grid'].S['fontName'] := GetStr('grid', 'fontName', 'Consolas');
    LJson.O['grid'].I['fontSize'] := GetInt('grid', 'fontSize', 12);
    LJson.O['grid'].B['autoFitOnResult'] := GetBool('grid', 'autoFitOnResult', True);
    LJson.O['grid'].B['alternateRows'] := GetBool('grid', 'alternateRows', True);
    LJson.O['grid'].B['showSortButton'] := GetBool('grid', 'showSortButton', True);
    LJson.O['grid'].B['showFilterButton'] := GetBool('grid', 'showFilterButton', True);
    LJson.O['grid'].B['nullBgEnabled'] := GetBool('grid', 'nullBgEnabled', False);

    { SQL }
    LJson.O['sql'].B['autoAlias'] := GetBool('sql', 'autoAlias', True);
    LJson.O['sql'].S['columnListStyle'] := GetStr('sql', 'columnListStyle', 'trailingComma');
    LJson.O['sql'].B['warnNoWhere'] := GetBool('sql', 'warnNoWhere', True);
    LJson.O['sql'].B['diagnostics'] := GetBool('sql', 'diagnostics', True);
    LJson.O['sql'].B['codelens.run'] := GetBool('sql', 'codelens.run', True);
    LJson.O['sql'].B['codelens.explain'] := GetBool('sql', 'codelens.explain', True);
    LJson.O['sql'].B['codelens.chart'] := GetBool('sql', 'codelens.chart', True);
    LJson.O['sql'].B['codelens.findUsages'] := GetBool('sql', 'codelens.findUsages', True);
    LJson.O['sql'].B['codelens.columns'] := GetBool('sql', 'codelens.columns', True);
    LJson.O['sql'].B['codelens.aiGenerate'] := GetBool('sql', 'codelens.aiGenerate', True);
    LJson.O['sql'].B['codelens.copy'] := GetBool('sql', 'codelens.copy', True);
    LJson.O['sql'].B['codelens.ask'] := GetBool('sql', 'codelens.ask', True);
    LJson.O['sql'].B['codelens.risk'] := GetBool('sql', 'codelens.risk', True);
    LJson.O['sql'].B['codelens.snapshot'] := GetBool('sql', 'codelens.snapshot', True);
    LJson.O['sql'].B['help.aiFallback'] := GetBool('sql', 'help.aiFallback', False);
    LJson.O['sql'].S['quoteStyle'] := GetStr('sql', 'quoteStyle', 'bracket');
    LJson.O['sql'].I['maxStatements'] := GetInt('sql', 'maxStatements', 3);

    { Formatter }
    LJson.O['formatter'].S['keywordCase'] := GetStr('formatter', 'keywordCase', 'upper');
    LJson.O['formatter'].S['dataTypeCase'] := GetStr('formatter', 'dataTypeCase', 'preserve');
    LJson.O['formatter'].S['functionCase'] := GetStr('formatter', 'functionCase', 'preserve');
    LJson.O['formatter'].S['identifierCase'] := GetStr('formatter', 'identifierCase', 'preserve');
    LJson.O['formatter'].S['indentStyle'] := GetStr('formatter', 'indentStyle', 'standard');
    LJson.O['formatter'].I['tabWidth'] := GetInt('formatter', 'tabWidth', 2);
    LJson.O['formatter'].B['useTabs'] := GetBool('formatter', 'useTabs', False);
    LJson.O['formatter'].I['expressionWidth'] := GetInt('formatter', 'expressionWidth', 50);
    LJson.O['formatter'].I['linesBetweenQueries'] := GetInt('formatter', 'linesBetweenQueries', 1);
    LJson.O['formatter'].S['logicalOperatorNewline'] := GetStr('formatter', 'logicalOperatorNewline', 'before');
    LJson.O['formatter'].S['commaPosition'] := GetStr('formatter', 'commaPosition', 'after');
    LJson.O['formatter'].B['denseOperators'] := GetBool('formatter', 'denseOperators', False);
    LJson.O['formatter'].B['newlineBeforeSemicolon'] := GetBool('formatter', 'newlineBeforeSemicolon', False);
    LJson.O['formatter'].B['tabulateAlias'] := GetBool('formatter', 'tabulateAlias', False);

    { Editor - SQL 관련 }
    LJson.O['editor'].B['intelligentSQL'] := GetBool('editor', 'intelligentSQL', True);
    LJson.O['editor'].B['highlightExecBlock'] := GetBool('editor', 'highlightExecBlock', True);

    { Terminal }
    LJson.O['terminal'].S['fontName'] := GetStr('terminal', 'fontName', 'Consolas');
    LJson.O['terminal'].I['fontSize'] := GetInt('terminal', 'fontSize', 11);
    LJson.O['terminal'].I['scrollbackLines'] := GetInt('terminal', 'scrollbackLines', 2000);
    LJson.O['terminal'].B['cursorBlink'] := GetBool('terminal', 'cursorBlink', True);
    LJson.O['terminal'].S['shellPath'] := GetStr('terminal', 'shellPath', '');

    { History }
    LJson.O['history'].I['maxCount'] := GetInt('history', 'maxCount', 500);

    { AI }
    LJson.O['ai'].S['provider'] := GetStr('ai', 'provider', '');
    LJson.O['ai'].S['apiKey'] := GetStr('ai', 'apiKey', '');
    LJson.O['ai'].S['endpoint'] := GetStr('ai', 'endpoint', '');
    LJson.O['ai'].S['model'] := GetStr('ai', 'model', 'gpt-4o');
    LJson.O['ai'].I['maxTokens'] := GetInt('ai', 'maxTokens', 4096);
    LJson.O['ai'].F['temperature'] := GetFloat('ai', 'temperature', 0.3);
    LJson.O['ai'].S['language'] := GetStr('ai', 'language', 'ko');
    LJson.O['ai'].B['streaming'] := GetBool('ai', 'streaming', True);
    LJson.O['ai'].B['includeSchema'] := GetBool('ai', 'includeSchema', True);
    LJson.O['ai'].B['includeValues'] := GetBool('ai', 'includeValues', True);
    LJson.O['ai'].I['connectTimeout'] := GetInt('ai', 'connectTimeout', 10000);
    LJson.O['ai'].I['sendTimeout'] := GetInt('ai', 'sendTimeout', 30000);
    LJson.O['ai'].I['receiveTimeout'] := GetInt('ai', 'receiveTimeout', 180000);
    LJson.O['ai'].S['schemaDetail'] := GetStr('ai', 'schemaDetail', 'compact');

    { ERD }
    LJson.O['erd'].S['fontName'] := GetStr('erd', 'fontName', 'Consolas');
    LJson.O['erd'].I['fontSize'] := GetInt('erd', 'fontSize', 11);
    LJson.O['erd'].I['headerBg'] := GetInt('erd', 'headerBg', 0);
    LJson.O['erd'].I['nodeBg'] := GetInt('erd', 'nodeBg', 0);
    LJson.O['erd'].I['pkColor'] := GetInt('erd', 'pkColor', 0);
    LJson.O['erd'].I['fkColor'] := GetInt('erd', 'fkColor', 0);
    LJson.O['erd'].I['edgeColor'] := GetInt('erd', 'edgeColor', 0);

    { Query Builder }
    LJson.O['qb'].B['showGrid'] := GetBool('qb', 'showGrid', True);
    LJson.O['qb'].B['snapToGrid'] := GetBool('qb', 'snapToGrid', True);
    LJson.O['qb'].I['gridSize'] := GetInt('qb', 'gridSize', 8);
    LJson.O['qb'].S['defaultJoin'] := GetStr('qb', 'defaultJoin', 'INNER');
    LJson.O['qb'].B['autoSelectPK'] := GetBool('qb', 'autoSelectPK', True);
    LJson.O['qb'].I['headerColor'] := GetInt('qb', 'headerColor', 0);
    LJson.O['qb'].I['edgeColor'] := GetInt('qb', 'edgeColor', 0);

    { Email }
    LJson.O['email'].S['smtpHost'] := GetStr('email', 'smtpHost', '');
    LJson.O['email'].I['smtpPort'] := GetInt('email', 'smtpPort', 587);
    LJson.O['email'].S['smtpUser'] := GetStr('email', 'smtpUser', '');
    LJson.O['email'].S['smtpPass'] := GetStr('email', 'smtpPass', '');
    LJson.O['email'].I['smtpTls'] := GetInt('email', 'smtpTls', 1);
    LJson.O['email'].S['imapHost'] := GetStr('email', 'imapHost', '');
    LJson.O['email'].I['imapPort'] := GetInt('email', 'imapPort', 993);
    LJson.O['email'].S['imapUser'] := GetStr('email', 'imapUser', '');
    LJson.O['email'].S['imapPass'] := GetStr('email', 'imapPass', '');
    LJson.O['email'].I['imapTls'] := GetInt('email', 'imapTls', 2);
    LJson.O['email'].S['defaultFrom'] := GetStr('email', 'defaultFrom', '');

    { Layout }
    LJson.O['layout'].B['saveLayout'] := GetBool('layout', 'saveLayout', True);
    LJson.O['layout'].I['navigatorWidth'] := GetInt('layout', 'navigatorWidth', 220);

    { Keybindings (custom 키맵용) — FYaml.Data 열거는 쓰기와 동일 FLock 로 보호 }
    var LKB := LJson.O['keybindings'];
    System.TMonitor.Enter(FLock);
    try
      for var LPair in FYaml.Data do
      begin
        if LPair.Key.StartsWith('keybindings.') then
          LKB.S[Copy(LPair.Key, 13, MaxInt)] := LPair.Value;
      end;
    finally
      System.TMonitor.Exit(FLock);
    end;
  end);
end;

procedure TSettings.ApplyFromJson(const AJson: string);
var
  LJson: TJsonObject;

  procedure ApplyStr(const ASection, AKey: string; AObj: TJsonObject);
  begin
    if not AObj.IsNull(AKey) then
      FYaml.SetStr(ASection, AKey, AObj.S[AKey]);
  end;

  procedure ApplyInt(const ASection, AKey: string; AObj: TJsonObject);
  begin
    if not AObj.IsNull(AKey) then
      FYaml.SetInt(ASection, AKey, AObj.I[AKey]);
  end;

  procedure ApplyBool(const ASection, AKey: string; AObj: TJsonObject);
  begin
    if not AObj.IsNull(AKey) then
      FYaml.SetBool(ASection, AKey, AObj.B[AKey]);
  end;

  procedure ApplyFloat(const ASection, AKey: string; AObj: TJsonObject);
  begin
    if not AObj.IsNull(AKey) then
      FYaml.SetFloat(ASection, AKey, AObj.F[AKey]);
  end;

  procedure ApplySection(const ASection: string; AObj: TJsonObject);
  var
    LKey: string;
  begin
    { FYaml 쓰기 보호 — SetStr 등 다른 경로의 락과 동일 FLock(재진입 System.TMonitor) }
    System.TMonitor.Enter(FLock);
    try
      for var I := 0 to AObj.Count - 1 do
      begin
        LKey := AObj.Names[I];
        case AObj.Types[LKey] of
          jdtString:
            FYaml.SetStr(ASection, LKey, AObj.S[LKey]);
          jdtInt:
            FYaml.SetInt(ASection, LKey, AObj.I[LKey]);
          jdtLong:
            begin
              // System.Yaml 에는 64비트 setter 가 없다. Int32 범위면 SetInt, 벗어나면
              // 문자열로 저장하여 Integer 캐스트 절단(truncation)을 방지한다.
              var LLong := AObj.L[LKey];
              if (LLong >= Low(Integer)) and (LLong <= High(Integer)) then
              begin
                FYaml.SetInt(ASection, LKey, Integer(LLong));
              end
              else
              begin
                FYaml.SetStr(ASection, LKey, IntToStr(LLong));
              end;
            end;
          jdtFloat:
            FYaml.SetFloat(ASection, LKey, AObj.F[LKey]);
          jdtBool:
            FYaml.SetBool(ASection, LKey, AObj.B[LKey]);
        end;
      end;
    finally
      System.TMonitor.Exit(FLock);
    end;
  end;

begin
  LJson := nil;
  try
    { 외부 입력(플러그인/스크립트 등) JSON — 손상 시 예외가 호출자를
      죽이지 않도록 격리하고 진단 로그만 남긴다. }
    try
      LJson := TJsonObject.Parse(AJson) as TJsonObject;
    except
      on E: Exception do
      begin
        ODS('[Settings] ApplyFromJson parse failed: %s', [E.Message]);
        Exit;
      end;
    end;
    if LJson = nil then
      Exit;

    for var I := 0 to LJson.Count - 1 do
    begin
      var LSectionName := LJson.Names[I];
      if LJson.Types[LSectionName] = jdtObject then
        ApplySection(LSectionName, LJson.O[LSectionName]);
    end;

    Save;
    if Assigned(FOnChanged) then
      FOnChanged('*');
  finally
    LJson.Free;
  end;
end;
{$ENDREGION}

end.
