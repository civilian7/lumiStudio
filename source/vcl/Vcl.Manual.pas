/// <summary>
///   사용자 설명서 진입점 — <b>독립 뷰어(<c>SCHelpViewer.exe</c>)를 띄우는 런처</b>입니다.
/// </summary>
/// <remarks>
///   주의: <b>앱 안에서 웹뷰로 열지 않는다</b>. 까닭 셋:
///   <para>① 인프로세스로 열면 <c>ShowModal</c> 이라 <b>설명서를 여는 동안 앱이 멈춘다</b> —
///   보면서 따라 할 수 없다. 별 프로세스는 자연히 비모달이다.</para>
///   <para>② 인프로세스면 설명서를 품는 <b>모든 앱</b>이 <c>FBControls.Widgets</c> 와 WebView2
///   런타임을 끌어와야 한다. 이 유닛은 문자열과 <c>CreateProcess</c> 뿐이다.</para>
///   <para>③ 뷰어가 하나라 고치는 자리도 하나다. WebView2 가 죽어도 앱은 살아 있다.</para>
/// </remarks>
/// <remarks>
///   조각 도움말(<c>Vcl.Help</c>)과 역할이 다릅니다 — 그쪽은 「이 칸이 무엇인가」,
///   이쪽은 「이 일을 어떻게 하는가」입니다. <b>F1 이 이 창, Ctrl+F1 이 조각 도움말</b>입니다.
/// </remarks>
unit Vcl.Manual;

interface

{$REGION 'uses'}
uses
  Vcl.WinForms;
{$ENDREGION}

type
  /// <summary>뷰어에게 보내는 요청 한 건. 명령행과 프로세스 간 메시지가 <b>같은 이 표현</b>을 씁니다.</summary>
  /// <remarks>
  ///   주의: 런처(이 유닛)와 뷰어(<c>SCHelpViewer.exe</c>)가 같은 레코드를 쓰므로 <b>표현이
  ///   갈릴 수 없습니다</b>. 한쪽만 고쳐 조용히 어긋나는 것이 이런 짜임의 전형적 결함입니다.
  /// </remarks>
  TManualRequest = record
  private
    class function Unescape(const AText: string): string; static;
    class function Escape(const AText: string): string; static;
  public
    /// <summary>설명서 뿌리(<c>&lt;exe&gt;\data\manual</c>). 언어 폴더의 <b>부모</b>입니다.</summary>
    Dir: string;

    /// <summary>언어 폴더 이름. 기본 <c>'ko'</c>.</summary>
    Lang: string;

    /// <summary>열 자리. <c>'03-내보내기#pdf'</c> 꼴. 비우면 첫 장.</summary>
    Topic: string;

    /// <summary>찾을 낱말. 있으면 <see cref="Topic"/> 보다 <b>먼저</b> 쓰입니다.</summary>
    Keyword: string;

    /// <summary>테마 이름(<c>'light'</c>/<c>'dark'</c>). 창 테두리와 페이지 배색에 씁니다.</summary>
    Theme: string;

    /// <summary>창 제목에 붙일 제품 이름. 비우면 «사용 설명서».</summary>
    Title: string;

    /// <summary>부른 창의 핸들 — 뷰어가 그 창 가운데에 자리를 잡습니다. 0 이면 화면 가운데.</summary>
    Owner: UInt64;

    /// <summary>이 프로세스의 명령행에서 읽습니다.</summary>
    class function FromCommandLine: TManualRequest; static;

    /// <summary>프로세스 간 메시지로 받은 문자열에서 읽습니다.</summary>
    class function FromPayload(const APayload: string): TManualRequest; static;

    /// <summary>프로세스 간 메시지로 보낼 문자열로 만듭니다.</summary>
    function ToPayload: string;

    /// <summary>뷰어에 넘길 명령행 인자를 만듭니다.</summary>
    function ToCommandLine: string;

    /// <summary>
    ///   이 요청이 가리키는 설명서의 <b>인스턴스 열쇠</b>. 뷰어는 이 열쇠로 창 클래스를
    ///   만들어, 같은 설명서를 두 번 띄우지 않고 이미 뜬 창을 돌려 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: 열쇠에 <b>설명서 뿌리</b>가 들어간다. 앱마다 설명서가 다른데 창 하나를 함께 쓰면,
    ///   B 앱의 F1 이 A 앱의 설명서 창 내용을 <b>갈아 치운다</b>.
    /// </remarks>
    function InstanceKey: string;
  end;

  /// <summary>사용자 설명서 진입점.</summary>
  TManual = class
  strict private
    class var FBaseDir: string;
    class var FLang: string;
    class var FProductTitle: string;
    class var FViewerPath: string;
    class function GetBaseDir: string; static;
    class function GetLang: string; static;
    class function GetViewerPath: string; static;
    class procedure Send(const ARequest: TManualRequest); static;
  public
    /// <summary>설명서를 엽니다.</summary>
    /// <param name="AAnchor">
    ///   열 자리. <c>'03-내보내기#pdf'</c> 처럼 «파일이름#절제목». 비우면 첫 장을 엽니다.
    /// </param>
    /// <remarks>
    ///   가리키는 문서가 없으면 뷰어가 <b>조용히 첫 장을 엽니다</b> — 설명서가 아직 그 화면을
    ///   다루지 않는 것이지 오류가 아닙니다. 링크가 깨진 것은 빌드 게이트가 잡습니다.
    /// </remarks>
    class procedure Show(const AAnchor: string = '');

    /// <summary>낱말로 찾아 가장 맞는 항목을 엽니다.</summary>
    /// <param name="AKeyword">찾을 낱말(예: <c>'표 삽입'</c>).</param>
    /// <remarks>
    ///   뷰어가 빌드된 검색 색인(<c>search/search_index.json</c>)에서 고릅니다 —
    ///   제목 정확일치 → 제목 부분일치 → 본문 포함 순입니다.
    ///   주의: 맞는 것이 없으면 <b>검색 결과 화면</b>을 엽니다. 「아무 일도 안 일어남」이
    ///   가장 나쁜 결말이라서입니다.
    /// </remarks>
    class procedure ShowKeyword(const AKeyword: string);

    /// <summary>현재 폼에 대응하는 절을 엽니다. F1 의 기본 동작입니다.</summary>
    /// <param name="AForm">기준 폼. <c>nil</c> 이면 첫 장을 엽니다.</param>
    /// <remarks>
    ///   대응표는 <c>&lt;BaseDir&gt;\&lt;Lang&gt;\_forms.json</c> 입니다
    ///   (<c>{"TfrmMain": "02-문서-편집"}</c>). 주의: 그 파일은 <b>사람이 씁니다</b> —
    ///   어느 절이 어느 화면을 다루는지는 기계가 알 수 없습니다.
    /// </remarks>
    class procedure ShowForForm(AForm: TCustomWinForm);

    /// <summary>설명서 원본 뿌리. 기본은 <c>&lt;exe&gt;\data\manual</c>.</summary>
    class property BaseDir: string read GetBaseDir write FBaseDir;

    /// <summary>표시 언어 폴더 이름. 기본 <c>'ko'</c>.</summary>
    class property Lang: string read GetLang write FLang;

    /// <summary>창 제목에 붙일 제품 이름. 비우면 «사용 설명서» 만 나옵니다.</summary>
    class property ProductTitle: string read FProductTitle write FProductTitle;

    /// <summary>
    ///   뷰어 실행 파일 경로. 비우면 <c>&lt;exe&gt;\LumiHelpViewer.exe</c> →
    ///   <c>%FB_BIN%\LumiHelpViewer.exe</c> 순으로 찾습니다.
    /// </summary>
    class property ViewerPath: string read GetViewerPath write FViewerPath;
  end;

const
  /// <summary>뷰어 실행 파일 이름.</summary>
  /// <remarks>
  ///   주의: 제품 이름이 박힌 유일한 자리다. 다른 이름으로 배포하는 앱은
  ///   <see cref="TManual.ViewerPath"/> 로 직접 지정하면 된다.
  /// </remarks>
  MANUAL_VIEWER_EXE = 'LumiHelpViewer.exe';

  /// <summary>인스턴스 열쇠로 만드는 창 클래스 이름의 앞머리.</summary>
  /// <remarks>
  ///   주의: 뷰어 exe 이름과 같이 둔다 — 창 클래스는 사용자에게 안 보이지만, Spy++ 로 창을
  ///   뒤질 때 이름이 어긋나 있으면 <b>어느 프로세스의 창인지 헷갈린다</b>.
  /// </remarks>
  MANUAL_IPC_CLASS_PREFIX = 'LumiHelpViewerIPC_';

resourcestring
  SManualAnchorMapReadFailedFormat = '설명서 앵커 맵을 읽지 못했습니다: %s';
  SManualViewerLaunchFailedFormat = '설명서 뷰어를 띄우지 못했습니다: %s';
  SManualNotInstalledFormat = '설명서가 설치되지 않았습니다: %s';
  SManualNoViewerOpenBrowser = '설명서 뷰어가 없어 기본 브라우저로 엽니다.';
  SManualOpenFormat = '설명서 열기: «%s» (뿌리 %s\%s)';
  SManualFindFormat = '설명서 찾기: «%s»';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils,
  System.IOUtils,
  System.DialogOwner,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.ShellAPI,
  System.CommandLine,
  System.AppInfo,
  System.Json,
  System.JsonHelpers,
  System.Log,
  Vcl.Themes,
  System.Lang;
{$ENDREGION}

const
  MANUAL_ANCHOR_MAP = '_forms.json';

  { 요청 한 건을 한 줄로 적을 때 칸을 가르는 글자. 값에 나올 수 없는 것을 골랐다. }
  PAYLOAD_SEP = #9;

var
  GFormAnchors: TJsonObject = nil;
  { 대응표를 읽은 설명서 폴더(BaseDir + Lang) — 바뀌면 다시 읽는다. 빈 값이면 아직 읽지 않았다. }
  GFormAnchorsDir: string = '';

{ 뷰어에 넘길 배색 이름. 색 하나하나를 넘기지 않는다 — 페이지 쪽 배색은 material 의
  두 갈래(light/slate)뿐이고, 그 둘 중 어느 쪽인지만 알면 된다. }
function ManualThemeName: string;
begin
  if IsDarkTheme then
  begin
    Result := 'dark';
  end
  else
  begin
    Result := 'light';
  end;
end;

{ 폼 클래스 이름 -> 설명서 앵커. 없으면 빈 문자열(첫 장을 연다 — 오류가 아니다).
  주의: 파일이 없거나 깨져도 예외를 올리지 않는다. F1 이 눌린 자리에서 오류 창이 뜨는 것보다
  첫 장이라도 열리는 편이 낫다. }
function ManualAnchorForForm(const AFormClass: string): string;
begin
  Result := '';

  { 주의: 설명서 폴더(BaseDir·Lang)가 바뀌면 다시 읽는다 — 한 번만 읽으면 실행 중 언어를 바꾼 뒤에도 처음 언어의 앵커를
    새 설명서에 넘겨, 문서 이름이 다른 언어에서는 매번 조용히 첫 장이 열렸다. }
  var LDir := TPath.Combine(TManual.BaseDir, TManual.Lang);
  if not SameText(GFormAnchorsDir, LDir) then
  begin
    GFormAnchorsDir := LDir;
    FreeAndNil(GFormAnchors);

    var LPath := TPath.Combine(LDir, MANUAL_ANCHOR_MAP);

    if TFile.Exists(LPath) then
    begin
      { 주의: 손으로 try..except 를 적지 않는다 — System.JsonHelpers 가 실패를 nil 로 준다. }
      GFormAnchors := TJsonHelper.LoadObjectFromFile(LPath);

      if not Assigned(GFormAnchors) then
      begin
        TLog.Instance.Warn(SRes(@SManualAnchorMapReadFailedFormat, [LPath]), 'MANUAL');
      end;
    end;
  end;

  if not Assigned(GFormAnchors) then
  begin
    Exit;
  end;

  Result := GFormAnchors.Str(AFormClass, '');
end;

{$REGION 'TManualRequest'}
class function TManualRequest.Escape(const AText: string): string;
begin
  { 줄바꿈·칸 구분자만 피한다 — 값에 그것이 들어오면 요청이 쪼개진다. }
  Result := AText
    .Replace('\', '\\', [rfReplaceAll])
    .Replace(PAYLOAD_SEP, '\t', [rfReplaceAll])
    .Replace(#13, '\r', [rfReplaceAll])
    .Replace(#10, '\n', [rfReplaceAll]);
end;

class function TManualRequest.Unescape(const AText: string): string;
begin
  Result := '';

  var I := 1;

  while I <= Length(AText) do
  begin
    if (AText[I] = '\') and (I < Length(AText)) then
    begin
      case AText[I + 1] of
        't': Result := Result + PAYLOAD_SEP;
        'r': Result := Result + #13;
        'n': Result := Result + #10;
        '\': Result := Result + '\';
      else
        Result := Result + AText[I + 1];
      end;

      Inc(I, 2);
      Continue;
    end;

    Result := Result + AText[I];
    Inc(I);
  end;
end;

class function TManualRequest.FromCommandLine: TManualRequest;
begin
  Result := Default(TManualRequest);

  { 실행 인자 규약(System.CommandLine) — Windows 표준 나누기. 주의: FindCmdLineSwitch 는 «--이름=값» 을 읽지 못하고 조용히 False,
    ParamStr 는 따옴표·역슬래시를 표준과 다르게 나눈다. }
  for var LArg in TCommandLine.ProcessArgs do
  begin
    var LParam := LArg;

    while (LParam <> '') and (LParam[1] = '-') do
    begin
      LParam := LParam.Substring(1);
    end;

    var LEq := Pos('=', LParam);

    if LEq <= 1 then
    begin
      Continue;
    end;

    var LName := LowerCase(Copy(LParam, 1, LEq - 1));
    var LValue := Copy(LParam, LEq + 1, MaxInt);

    if LName = 'dir' then
    begin
      Result.Dir := LValue;
    end
    else
    if LName = 'lang' then
    begin
      Result.Lang := LValue;
    end
    else
    if LName = 'topic' then
    begin
      Result.Topic := LValue;
    end
    else
    if LName = 'keyword' then
    begin
      Result.Keyword := LValue;
    end
    else
    if LName = 'theme' then
    begin
      Result.Theme := LValue;
    end
    else
    if LName = 'title' then
    begin
      Result.Title := LValue;
    end
    else
    if LName = 'owner' then
    begin
      Result.Owner := StrToUInt64Def(LValue, 0);
    end;
  end;
end;

class function TManualRequest.FromPayload(const APayload: string): TManualRequest;
begin
  Result := Default(TManualRequest);

  for var LPart in APayload.Split([PAYLOAD_SEP]) do
  begin
    var LEq := Pos('=', LPart);

    if LEq <= 1 then
    begin
      Continue;
    end;

    var LName := LowerCase(Copy(LPart, 1, LEq - 1));
    var LValue := Unescape(Copy(LPart, LEq + 1, MaxInt));

    if LName = 'dir' then
    begin
      Result.Dir := LValue;
    end
    else
    if LName = 'lang' then
    begin
      Result.Lang := LValue;
    end
    else
    if LName = 'topic' then
    begin
      Result.Topic := LValue;
    end
    else
    if LName = 'keyword' then
    begin
      Result.Keyword := LValue;
    end
    else
    if LName = 'theme' then
    begin
      Result.Theme := LValue;
    end
    else
    if LName = 'title' then
    begin
      Result.Title := LValue;
    end
    else
    if LName = 'owner' then
    begin
      Result.Owner := StrToUInt64Def(LValue, 0);
    end;
  end;
end;

function TManualRequest.ToPayload: string;
begin
  Result :=
    'dir=' + Escape(Dir) + PAYLOAD_SEP +
    'lang=' + Escape(Lang) + PAYLOAD_SEP +
    'topic=' + Escape(Topic) + PAYLOAD_SEP +
    'keyword=' + Escape(Keyword) + PAYLOAD_SEP +
    'theme=' + Escape(Theme) + PAYLOAD_SEP +
    'title=' + Escape(Title) + PAYLOAD_SEP +
    'owner=' + UIntToStr(Owner);
end;

function TManualRequest.ToCommandLine: string;
begin
  { 주의: 값을 따옴표로 싼다 — 경로와 낱말에 <b>공백이 흔하다</b>. 싸지 않으면
    «--keyword=표 삽입» 이 두 인자로 쪼개져 뒷말이 조용히 사라진다. }
  Result := Format('--dir="%s" --lang="%s"', [Dir, Lang]);

  if Topic <> '' then
  begin
    Result := Result + Format(' --topic="%s"', [Topic]);
  end;

  if Keyword <> '' then
  begin
    Result := Result + Format(' --keyword="%s"', [Keyword]);
  end;

  if Theme <> '' then
  begin
    Result := Result + Format(' --theme="%s"', [Theme]);
  end;

  if Title <> '' then
  begin
    Result := Result + Format(' --title="%s"', [Title]);
  end;

  if Owner <> 0 then
  begin
    Result := Result + Format(' --owner=%u', [Owner]);
  end;
end;

function TManualRequest.InstanceKey: string;
begin
  { FNV-1a 32비트 — 열쇠는 <b>구별</b>만 하면 되므로 짧고 값싼 것으로 충분하다.
    (암호용이 아니다. 경로 문자열을 창 클래스 이름에 그대로 쓸 수 없어 줄이는 것이다.) }
  var LText := LowerCase(TPath.Combine(Dir, Lang));
  var LHash: UInt32 := 2166136261;

  for var I := 1 to Length(LText) do
  begin
    LHash := LHash xor UInt32(Ord(LText[I]));
    LHash := LHash * 16777619;
  end;

  Result := IntToHex(LHash, 8);
end;
{$ENDREGION}

{$REGION 'TManual'}
class function TManual.GetBaseDir: string;
begin
  if FBaseDir <> '' then
  begin
    Exit(FBaseDir);
  end;

  Result := TPath.Combine(TAppInfo.Paths.Resources, 'manual');
end;

class function TManual.GetLang: string;
begin
  Result := FLang;

  if Result = '' then
  begin
    Result := 'ko';
  end;
end;

class function TManual.GetViewerPath: string;
begin
  if FViewerPath <> '' then
  begin
    Exit(FViewerPath);
  end;

  { 주의: exe 옆을 먼저 본다 — 배포물은 거기 함께 놓인다(설명서 빌드가 복사한다).
    개발 기계에서는 라이브러리 출력 폴더에만 있을 수 있어 그다음으로 본다. }
  Result := TPath.Combine(ExtractFilePath(ParamStr(0)), MANUAL_VIEWER_EXE);

  if TFile.Exists(Result) then
  begin
    Exit;
  end;

  var LEnv := GetEnvironmentVariable('FB_BIN');

  if LEnv <> '' then
  begin
    Result := TPath.Combine(LEnv, MANUAL_VIEWER_EXE);

    if TFile.Exists(Result) then
    begin
      Exit;
    end;
  end;

  Result := '';
end;

{ 요청을 뷰어에 넘긴다. 이미 그 설명서를 띄운 뷰어가 있으면 그 창에 보내고,
  없으면 새로 띄운다. 뷰어가 아예 없으면 기본 브라우저로 물러선다. }
class procedure TManual.Send(const ARequest: TManualRequest);
begin
  { ①이미 뜬 뷰어가 있나 — 창 클래스에 인스턴스 열쇠가 박혀 있어 정확히 그것만 찾는다. }
  var LClass := MANUAL_IPC_CLASS_PREFIX + ARequest.InstanceKey;
  var LHwnd := Winapi.Windows.FindWindow(PChar(LClass), nil);

  if LHwnd <> 0 then
  begin
    var LPayload := ARequest.ToPayload;
    var LData: TCopyDataStruct;

    LData.dwData := 0;
    LData.cbData := Length(LPayload) * SizeOf(Char);
    LData.lpData := PChar(LPayload);

    { 주의: 보내고 기다린다(Post 가 아니다) — lpData 가 <b>이 스택의 문자열</b>을
      가리키므로, 돌아오기 전에 받는 쪽이 다 읽어야 한다.
      주의: 시간 제한을 둔다 — 뷰어가 멈춰 있으면(WebView2 가 굳은 경우) 제한 없는 SendMessage 는 F1 을 누른 앱의 UI
      스레드까지 묶었다. 응답이 없으면 포기한다(이 요청은 버린다). }
    var LResult: DWORD_PTR;
    Winapi.Windows.SendMessageTimeout(LHwnd, WM_COPYDATA, 0, LPARAM(@LData),
      SMTO_ABORTIFHUNG or SMTO_BLOCK, 5000, @LResult);
    Exit;
  end;

  { ②뷰어를 띄운다. }
  var LExe := ViewerPath;

  if LExe <> '' then
  begin
    var LArgs := ARequest.ToCommandLine;

    if Winapi.ShellAPI.ShellExecute(OwnerForDialog, 'open', PChar(LExe), PChar(LArgs),
      PChar(ExtractFileDir(LExe)), SW_SHOWNORMAL) > 32 then
    begin
      Exit;
    end;

    TLog.Instance.Warn(SRes(@SManualViewerLaunchFailedFormat, [LExe]), 'MANUAL');
  end;

  { ③퇴로 — 기본 브라우저로 그 문서를 연다.
    주의: 「예쁘게 실패하기」가 아니라 <b>도움말이 죽지 않게</b> 하는 것이다. 빌드된 HTML 은
    서버 없이도 열리게 지어 두었으므로(use_directory_urls: false) 이 길이 실제로 먹는다.
    검색 색인처럼 fetch 가 필요한 것만 브라우저의 file:// 제한에 걸린다. }
  var LDoc := ARequest.Topic;
  var LHashPos := Pos('#', LDoc);

  if LHashPos > 0 then
  begin
    LDoc := Copy(LDoc, 1, LHashPos - 1);
  end;

  if (LDoc = '') or SameText(LDoc, 'index') then
  begin
    LDoc := 'index';
  end;

  var LPath := TPath.Combine(TPath.Combine(ARequest.Dir, ARequest.Lang), LDoc + '.html');

  if not TFile.Exists(LPath) then
  begin
    TLog.Instance.Warn(SRes(@SManualNotInstalledFormat, [LPath]), 'MANUAL');
    Exit;
  end;

  TLog.Instance.Info(SRes(@SManualNoViewerOpenBrowser), 'MANUAL');
  Winapi.ShellAPI.ShellExecute(OwnerForDialog, 'open', PChar(LPath), nil, nil, SW_SHOWNORMAL);
end;

class procedure TManual.Show(const AAnchor: string);
begin
  { 주의: 여는 순간을 남긴다 — 「F1 을 눌렀는데 아무 일도 안 난다」를 신고받았을 때
    여기까지 왔는지 아닌지가 갈림길이고, 그것만 알아도 범위가 절반으로 준다. }
  TLog.Instance.Debug(SRes(@SManualOpenFormat, [AAnchor, BaseDir, Lang]), 'MANUAL');

  var LRequest := Default(TManualRequest);

  LRequest.Dir := BaseDir;
  LRequest.Lang := Lang;
  LRequest.Topic := AAnchor;
  LRequest.Title := ProductTitle;

  { 앱의 지금 배색을 그대로 물려준다 — 어두운 앱에서 흰 설명서가 튀어 나오지 않게. }
  LRequest.Theme := ManualThemeName;

  if Assigned(Application.MainForm) and Application.MainForm.HandleAllocated then
  begin
    LRequest.Owner := Application.MainForm.Handle;
  end;

  Send(LRequest);
end;

class procedure TManual.ShowKeyword(const AKeyword: string);
begin
  TLog.Instance.Debug(SRes(@SManualFindFormat, [AKeyword]), 'MANUAL');

  var LRequest := Default(TManualRequest);

  LRequest.Dir := BaseDir;
  LRequest.Lang := Lang;
  LRequest.Keyword := AKeyword;
  LRequest.Title := ProductTitle;
  LRequest.Theme := ManualThemeName;

  if Assigned(Application.MainForm) and Application.MainForm.HandleAllocated then
  begin
    LRequest.Owner := Application.MainForm.Handle;
  end;

  Send(LRequest);
end;

class procedure TManual.ShowForForm(AForm: TCustomWinForm);
begin
  if not Assigned(AForm) then
  begin
    Show('');
    Exit;
  end;

  Show(ManualAnchorForForm(AForm.ClassName));
end;
{$ENDREGION}

var
  ManualResStrings: array[0..5] of TResStringItem;

initialization
  ManualResStrings[0].Res := @SManualAnchorMapReadFailedFormat; ManualResStrings[0].Name := 'SManualAnchorMapReadFailedFormat';
  ManualResStrings[1].Res := @SManualViewerLaunchFailedFormat; ManualResStrings[1].Name := 'SManualViewerLaunchFailedFormat';
  ManualResStrings[2].Res := @SManualNotInstalledFormat; ManualResStrings[2].Name := 'SManualNotInstalledFormat';
  ManualResStrings[3].Res := @SManualNoViewerOpenBrowser; ManualResStrings[3].Name := 'SManualNoViewerOpenBrowser';
  ManualResStrings[4].Res := @SManualOpenFormat; ManualResStrings[4].Name := 'SManualOpenFormat';
  ManualResStrings[5].Res := @SManualFindFormat; ManualResStrings[5].Name := 'SManualFindFormat';
  RegisterLangStrings('Vcl.Manual', ManualResStrings);
  { 비어 있지만 지울 수 없다 — 델파이는 initialization 없는 finalization 을 거부한다. }

finalization
  FreeAndNil(GFormAnchors);
  UnregisterLangStrings(ManualResStrings);

end.
