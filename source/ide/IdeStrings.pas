unit IdeStrings;

{ The IDE shell's screen text: Korean originals here, other languages in
  data\lang\<code>\ide.lang (key IdeStrings.<name>; an empty or missing value
  falls back to the original). Read through SRes(@SName) so a language change
  shows at once. }

interface


const
  { the product and its codename (not translated) }
  ProductName = 'lumiStudio';
  ProductCodename = 'hanyang';

resourcestring
  SOutsideReviewRevert = '밖의 프로그램이 바뀐 내용을 되돌리려 합니다: %s';
  SOutsideReviewBaseline = '밖의 프로그램이 변경 검토의 기준점을 새로 잡으려 합니다.';
  SModuleFindNone = '없음';
  SReviewTitle = '변경 검토';
  SReviewBaselineAt = '기준점 %s';
  SReviewOpenOnly = '기준점 %s (git 저장소가 아니라 그때 열려 있던 파일만)';
  SReviewNow = '지금';
  SReviewNewBaseline = '기준점 새로 잡기';
  SReviewRevertFile = '파일 되돌리기';
  SReviewRevert = '되돌리기';
  SReviewNoChanges = '변경 없음';
  SReviewAdded = '새 파일';
  SReviewDeleted = '삭제됨';
  SReviewRenamed = '이전 이름 %s';
  SReviewBinary = '바이너리';
  SReviewAskRevert = '%s 파일을 기준점으로 되돌릴까요?';
  SReviewAskRevertAdded = '%s 파일은 기준점에 없던 파일입니다. 휴지통으로 보낼까요?';
  SReviewBlocked = '%s: 편집기에 저장하지 않은 변경이 있고 파일도 바뀌어 되돌릴 수 없습니다';
  SReviewReadOnly = '%s: 읽기 전용이라 되돌릴 수 없습니다';
  SReviewUnsaved = '%s: 저장하지 않은 변경이 있어 지우지 않습니다';
  SReviewNotDeleted = '%s 파일을 휴지통으로 보내지 못했습니다';
  SReviewNotKept = '%s: 기준점에 없어 되돌릴 수 없습니다';
  SReviewChanged = '그사이 파일이 바뀌어 다시 비교했습니다';
  SReviewReverted = '되돌림: %s';
  SReviewNotSaved = '되돌림(저장하지 않음): %s';
  SReviewNoFolder = '열린 프로젝트 폴더가 없습니다';
  SReviewFailed = '기준점을 만들지 못했습니다: %s';
  SArrangeComponents = '컴포넌트 정리';
  SShellCaption = 'lumiStudio';
  SPanelProject = '프로젝트';
  SPanelEditors = '편집기';
  SBuildCurrent = '컴파일 중: %s';
  SBuildDone = '완료';
  SBuildFailed = '실패';
  SBuildCancelled = '빌드 취소됨';
  SBuildUnits = '유닛';
  SBuildLines = '전체 줄';
  SBuildHints = '힌트';
  SBuildWarnings = '경고';
  SBuildErrors = '오류';
  SBuildElapsed = '시간';
  SBuildCloseOnSuccess = '성공하면 자동으로 닫기(&A)';
  SBuildFailedCount = '실패: 오류 %d개';
  SSplashBuild = '빌드 %s';
  SSplashStarting = '시작하는 중...';
  SSplashOptions = '설정 읽는 중...';
  SSplashProject = '프로젝트 여는 중... %s';
  SSplashPlugins = '플러그인 불러오는 중...';
  SSplashWindows = '화면 만드는 중...';
  SSplashPackage = '패키지 불러오는 중: %s';
  SSplashRegister = '컴포넌트 등록하는 중: %s';
  SSplashPalette = '도구 팔레트 채우는 중...';
  SSplashDesktop = '레이아웃 불러오는 중...';
  SSplashFile = '파일 여는 중: %s';
  SSplashPlugin = '플러그인 불러오는 중: %s';
  SSplashServices = '외부 연결 준비하는 중...';
  SSplashFinishing = '프로젝트 검사하는 중...';
  SInsightTitle = 'IDE 인사이트';
  SInsightCommand = '명령';
  SInsightFile = '파일';
  SInsightComponent = '컴포넌트';
  SCodeTemplates = '코드 템플릿';
  SStatusErrors = '오류 %d';
  SStatusWarnings = '경고 %d';
  SStatusRunning = '실행 중';
  SStatusDebugging = '디버그 중';
  SStatusDebugPaused = '디버그 중지됨';
  SStatusSelected = '%d개 선택';
  SStatusSelectedText = '%d자 선택';
  SStatusSelectedLines = '%d줄, %d자 선택';
  SInsightSetting = '설정';
  SFindDeclaration = '선언 찾기';
  SPeekDefinition = '정의 엿보기';
  SInspectWith = 'with 문';
  SInspectExcept = '빈 except 블록';
  SInspectFinallyExit = 'finally 안의 Exit';
  SInspectDestroy = 'Destroy 직접 호출';
  SInspectBoolean = 'Boolean 을 True/False 와 비교';
  SInspectEmpty = '빈 문장';
  SInspectRaiseCast = '타입 변환을 raise';
  SInspectSelf = '자기 자신에 대입';
  SInspectFormat = 'Format 인자의 수와 타입';
  SInspectResult = 'Result 를 정하지 않는 함수';
  SInspectInherited = 'inherited 없는 재정의';
  SInspectLoopCapture = '반복문의 변수를 쓰는 익명 함수';
  SInspectSameCondition = 'else if 에서 되풀이한 조건';
  SInspectSameBranches = 'then 과 else 가 같음';
  SInspectNotRaised = '만들고 raise 하지 않은 예외';
  SInspectRaiseAgain = '예외를 다시 일으킬 때 raise E';
  SInspectUnguarded = 'finally 없이 푸는 잠금';
  SInspectFreedUse = 'Free, FreeAndNil 한 뒤에 쓰는 객체';
  SInspectUnreachable = '실행되지 않는 문장';
  SInspectJosa = '값 뒤에 한쪽만 적은 조사(을/를, 이/가)';
  SFilesNewFile = '새 파일(&N)...';
  SFilesNewFolder = '새 폴더(&F)...';
  SFilesRename = '이름 바꾸기(&M)...';
  SFilesDelete = '지우기(&D)';
  SFilesDeleteAsk = '%s 을(를) 휴지통으로 옮길까요?';
  SFilesExplorer = '탐색기에서 열기(&E)';
  SFilesCommandPrompt = '명령 프롬프트(&C)';
  SFilesFindInFolder = '폴더에서 찾기(&I)...';
  SFilesLocate = '활성 파일 찾기(&L)';
  SGitShowCommit = '변경 보기(&S)';
  SGitCopyHash = '해시 복사(&H)';
  SGitFileHistory = '활성 파일의 기록(&F)';
  SGitAllHistory = '전체 기록(&A)';
  SProjectLeakReport = '종료할 때 메모리 누수 보고';
  SOptionsUIFont = '화면 글꼴';
  SOptionsUIFontSize = '크기';
  SMetricsUnit = '%s — %d줄, 루틴 %d, 복잡도 합 %d, 유지보수성 평균 %d, 사용 %d, 사용됨 %d';
  SMetricsClass = '%s — 메서드 %d, WMC %d, 최대 복잡도 %d, 상속 깊이 %d, 자식 %d';
  SMetricsRoutine = '%s — 복잡도 %d, 중첩 %d, %d줄(코드 %d, 주석 %d), 매개변수 %d, 볼륨 %d, 난이도 %.1f, 유지보수성 %d';
  SMetricsOutsideOnly = '한도를 넘는 것만(&O)';
  SMetricsExport = 'CSV로 내보내기(&E)...';
  SDockBottomFullWidth = '아래에 도킹(전체 폭)(&W)';
  SDockTabs = '탭(&T)';
  SDockTabsTop = '위(&T)';
  SDockTabsBottom = '아래(&B)';
  SDockTabsLeft = '왼쪽(&L)';
  SDockTabsRight = '오른쪽(&R)';
  SMenuSelection = '선택(&E)';
  SSelectNextOccurrence = '다음 같은 것 선택(&N)';
  SExpandSelection = '선택 넓히기(&X)';
  SShrinkSelection = '선택 좁히기(&K)';
  SSelectAllOccurrences = '같은 것 모두 선택(&A)';
  SAddCaretAbove = '위에 캐럿 추가(&U)';
  SAddCaretBelow = '아래에 캐럿 추가(&D)';
  SFilesShow = '보기(&S)';
  SFilesSourceOnly = '소스 파일만(&S)';
  SFilesBuildOutput = '빌드 결과(&B)';
  SFilesHidden = '숨김 파일(&H)';
  SFilesPin = '폴더 고정(&P)...';
  SFilesUnpin = '고정 풀기(&U)';
  SFilesFollow = '편집기 따라가기(&W)';
  SPackagesInUse = '디자인 중인 폼이 쓰고 있어 내리지 못했습니다: %s';
  SPackagesNextStart = '다음에 IDE 를 시작할 때부터 싣지 않습니다: %s';
  SPackagesDesign = '디자인 패키지(&D)';
  SPackagesAdd = '추가(&A)...';
  SPackagesRemove = '제거(&R)';
  SPackagesEdit = '편집(&E)';
  SPackagesComponents = '컴포넌트(&C)';
  SPackagesComponentsOf = '%s 컴포넌트';
  SPackagesNoSource = '패키지 소스(.fpk)를 찾지 못했습니다: %s';
  SLogPackageInstaller = '설치 파일: %s';
  SLogPackageSigned = '서명한 파일: %d개';
  SLogManualMade = '매뉴얼: %s (설명이 없는 항목 %d개)';
  SLogManualFailed = '매뉴얼을 만들지 못했습니다';
  SLogManualChecked = '매뉴얼 검사: 메시지 %d개';
  SOptionsProjectsFolder = '기본 프로젝트 폴더';
  SNewProjectStyle = '스타일';
  SStyleApplied = '스타일을 적용했습니다: %s (%s, 전에 있던 것은 app.css.bak)';
  SStyleAppliedOnly = '스타일을 적용했습니다: %s (%s)';
  SOptionsWorkingFolder = '기본 작업 폴더 (프로젝트의 작업 폴더가 있으면 그 값, 상대 경로는 프로젝트 폴더 기준)';
  SNewProjectCaption = '새 프로젝트';
  SRepositoryPlace = '위치';
  SRepositoryShipped = '기본 제공';
  SRepositoryOwn = '내 저장소';
  SRepositoryAdd = '추가(&A)...';
  SRepositoryEdit = '편집(&E)...';
  SRepositoryRemove = '삭제(&D)';
  SRepositoryName = '이름(&N)';
  SRepositoryDescription = '설명(&S)';
  SRepositoryNoUnit = '폼과 같은 이름의 유닛(.pas)이 없습니다: %s';
  SRepositoryFormFiles = '폼 파일';
  SLibraryAdd = '폴더 추가(&A)...';
  SLibraryRemove = '제거(&R)';
  SLibraryName = '라이브러리';
  SLibraryForms = '폼';
  SLibraryMissing = '폴더 없음';
  SStatusBuildOk = '빌드 성공 · %s초';
  SStatusBuildFailed = '빌드 실패 · 오류 %d개';
  SScalePercent = '배율(%)';
  SNoWordAtCaret = '커서 위치에 식별자가 없습니다';
  SAskReplaceFiles = '"%s" 폴더에 같은 이름의 파일이 %d개 있습니다. 바꿀까요?';
  SSaveAsOpen = '열려 있는 파일의 이름으로는 저장할 수 없습니다: %s';
  SSaveProjectInside = '프로젝트 폴더 안에는 저장할 수 없습니다: %s';
  SFilterSourceFiles = '소스 파일';
  SFilterProjectFiles = '프로젝트 파일';
  SFilterAllFiles = '모든 파일';
  SFileSetReplaceAsk = '워크스페이스 %s 이(가) 이미 있습니다. 바꿀까요?';
  SToolFolder = '작업 폴더';
  SToolMacros = '매크로(&M)';
  SToolProgramFilter = '프로그램 (*.exe;*.cmd;*.bat)|*.exe;*.cmd;*.bat|모든 파일 (*.*)|*.*';
  SToolIncomplete = '%s 의 제목과 프로그램을 입력하세요.';
  SToolFailed = '%s 을(를) 실행하지 못했습니다: %s';
  SRepositoryNameInvalid = '저장소 항목의 이름으로 쓸 수 없습니다: %s';
  SNewAboutDialog = '템플릿을 골라 만드는 대화상자';
  SNewDialogCaption = '새 대화상자';
  SNewDialogUnit = '유닛(&U)';
  SNewDialogTitle = '제목(&T)';
  SNewDialogNameInvalid = '폼 이름이 올바르지 않습니다: %s';
  SNewDialogNameUsed = '이미 있는 이름입니다: %s';
  SNewDialogSameNames = '폼과 유닛의 이름이 같습니다.';
  SRepositoryReplace = '저장소에 같은 이름의 항목이 있습니다: %s. 이 폼으로 바꾸시겠습니까?';
  SRepositoryNameUsed = '저장소에 같은 이름의 항목이 있습니다: %s';
  SOptionsImportFailed = 'lumiStudio 설정 파일이 아닙니다: %s';
  SImportNoneChosen = '가져올 타입 라이브러리를 고르세요.';
  SUnitNameInvalid = '유닛 이름이 올바르지 않습니다: %s';
  SPackageInstalled = '%s 패키지를 설치했습니다.';
  SPackageInstalledComponents = '%s 패키지를 설치했습니다. 등록된 컴포넌트:';
  SPackageBuildFailed = '%s 패키지를 빌드하지 못해 설치하지 않았습니다.';
  SPackageRequiresAdded = '%s 의 requires 에 넣었습니다: %s';
  SUnitFileMissing = '유닛 파일이 없습니다: %s';
  STemplateNameInvalid = '템플릿 이름이 올바르지 않습니다: %s';
  SEvaluateExpression = '식(&X)';
  SEvaluateResult = '결과(&R)';
  SEvaluateNewValue = '새 값(&N)';
  SEvaluateButton = '평가(&E)';
  SEvaluateModify = '수정(&M)';
  SDebugDetached = '%s 에서 분리했습니다. 프로그램은 계속 실행됩니다.';
  SRunNoWsl = 'Linux 프로그램을 실행하려면 WSL이 필요합니다. 터미널에서 wsl --install을 실행해 배포판을 설치하세요.';
  SRunWslFailed = 'WSL에서 실행하지 못했습니다: %s';
  SDebugNoLinuxDebugger = 'Linux용 디버거가 없습니다. 터미널에서 lumi lib --target=linux64를 실행하세요.';
  SRunNeedsHost = '%s 파일은 직접 실행할 수 없습니다. 프로젝트 옵션의 디버거 페이지에서 호스트 애플리케이션을 지정하세요.';
  SLanguageAddTitle = '언어 추가';
  SLanguageRemoveTitle = '언어 제거';
  SLanguageRemoveAsk = '''%s'' 언어의 번역 파일을 지울까요?';
  SRemoveFromProjectAsk = '%s 파일을 프로젝트에서 제거할까요?';
  SRemoveFromGroupAsk = '%s 프로젝트를 그룹에서 제거할까요?';
  SAlreadyInGroup = '%s 프로젝트는 이미 그룹에 있습니다.';
  SLanguageNotAdded = '''%s'' 언어를 추가할 수 없습니다. 이미 있거나 코드가 올바르지 않습니다.';
  SNotALibrary = '라이브러리 프로젝트가 아닙니다';
  SNoLibraryExports = '내보내는 함수가 없습니다';
  SApiPascalUnit = 'Pascal 유닛';
  SApiCHeader = 'C 헤더(.h, .def)';
  SApiCSharpClass = 'C# 클래스';
  SNoUnusedUnits = '사용하지 않는 유닛이 없습니다';
  SNoMissingUnits = '누락된 유닛이 없습니다';
  SProjectFileExists = '같은 이름의 파일이 프로젝트에 있어 추가하지 않았습니다: %s';
  SProjectFileAdded = '프로젝트에 추가했습니다: %s';
  SRenameConflict = '%s 은(는) 이미 쓰이고 있습니다: %s. 그래도 바꾸시겠습니까?';
  SExtractInterfaceNoCounting = '%s 의 상위 클래스 %s 은(는) TInterfacedObject 를 이어받지 않습니다. QueryInterface, _AddRef, _Release 가 필요합니다';
  SRefactorNeedsSelection = '%s: 코드를 먼저 선택하십시오';
  SRefactorNeedsLiteral = '%s: 캐럿이 문자열 위에 있지 않습니다';
  SRefactorNeedsClass = '%s: 캐럿이 클래스 안에 있지 않습니다';
  SRefactorNeedsRoutine = '%s: 캐럿이 루틴 이름 위에 있지 않습니다';
  SRefactorNeedsName = '%s: 캐럿이 이름 위에 있지 않습니다';
  SRefactorNotHere = '%s: 이 자리에는 적용할 수 없습니다';
  SRefactorBadName = '쓸 수 없는 이름입니다: %s';
  SMoveMemberNeeds = '%s 을(를) 옮기지 않았습니다. %s 에 없는 멤버를 씁니다: %s';
  SMoveMemberUsed = '%s 을(를) 옮기지 않았습니다. %s 에서 씁니다: %s';
  SMoveMemberOverload = '%s 은(는) 오버로드되어 있어 옮기지 않았습니다';
  SExtractSuperclassStays = '%s 에 남은 멤버: %s';
  SUnitAlreadyUsed = '%s 은(는) 이미 uses 에 있습니다';
  SNoUnitToUse = '더 추가할 프로젝트 유닛이 없습니다';
  STargetUnitNotFound = '대상 유닛을 찾지 못했습니다: %s';
  SBuildStepCompile = '컴파일';
  SBuildStepLink = '링크';
  SBuildLinking = '링크 중: %s';
  SRuntimeModule = '모듈';
  SRuntimeStatus = '상태';
  SRuntimeSize = '크기';
  SRuntimePlace = '위치';
  SRuntimeNeededBy = '필요로 하는 모듈';
  SRuntimeKindNative = '외부 DLL';
  SRuntimeFound = '있음';
  SRuntimeNotFound = '찾지 못함';
  SRuntimeOnDemand = '있음(사용할 때 로드)';
  SRuntimeMismatch = '버전 불일치(%d)';
  SRuntimeSomeWindows = '일부 Windows에 없음';
  SRuntimeShowWindows = 'Windows 시스템 DLL 표시';
  SRuntimeWithPackages = '런타임 패키지로 빌드';
  SRuntimeStatic = '패키지 없이 빌드';
  SRuntimeSummary = '%s · 패키지 %d개, 외부 DLL %d개, %s · 문제 %d개';
  SInfoSectionProject = '프로젝트';
  SInfoSectionSource = '소스';
  SInfoSectionProgram = '빌드 결과';
  SInfoFolder = '폴더';
  SInfoKind = '종류';
  SInfoKindGui = '창 프로그램';
  SInfoKindConsole = '콘솔 프로그램';
  SInfoKindLibrary = '라이브러리(DLL)';
  SInfoKindPackage = '패키지';
  SInfoVersion = '버전';
  SInfoConfiguration = '빌드 구성';
  SInfoForms = '폼';
  SInfoNotBuilt = '빌드하지 않음';
  SInfoOutdated = '성공, 이후 소스가 바뀜';
  SInfoMessages = '경고 / 힌트';
  SInfoBuiltAt = '빌드 시각';
  SInfoCodeSize = '코드 크기';
  SInfoDataSize = '데이터 크기';
  SInfoDebugSize = '디버그 정보';
  SInfoStackSize = '스택 크기';
  SInfoPackages = '사용 패키지';
  SInfoNoPackages = '없음(실행 파일에 포함)';
  SOptionsSectionAllLanguages = '모든 언어';
  SOptionsAutoIndent = '자동 들여쓰기(&A)';
  SOptionsGroupUndo = '그룹 실행 취소(&G)';
  SOptionsUndoAfterSave = '저장 뒤 실행 취소(&V)';
  SOptionsBracePairs = '괄호 짝 강조(&B)';
  SOptionsKeepTrailingBlanks = '줄 끝 공백 유지(&K)';
  SOptionsShowSpaces = '공백·탭 문자 보이기(&P)';
  SOptionsSectionErrorInsight = '오류 인사이트';
  SOptionsSectionFont = '글꼴';
  SOptionsSectionGrid = '격자 옵션';
  SOptionsSectionIdeFont = 'IDE 글꼴';
  SOptionsCustomizeUIFont = 'IDE 글꼴 직접 지정(&C)';
  SOptionsSectionGeneral = '일반';
  SOptionsSectionMessages = '메시지';
  SOptionsSectionVisualizers = '등록된 시각화기(&R)';
  SOptionsAddException = '추가(&A)...';
  SOptionsRemoveException = '제거(&R)';
  SOptionsExceptionType = '예외 타입';
  SOptionsSectionAutosave = '자동 저장';
  SOptionsReopenLastProject = '시작할 때 마지막 프로젝트 다시 열기(&R)';
  SOptionsOpenMainForm = '프로젝트를 열 때 메인 폼도 열기(&M)';
  SOptionsMinimapShade = '미니맵의 현재 위치를 회색으로 강조';
  SOptionsMinimapMarks = '미니맵에 선택, 검색 결과, 오류 표시';
  SOptionsSectionDesktop = '레이아웃';
  SOptionsStartupDesktop = '시작(&S)';
  SOptionsDebugDesktop = '디버그(&D)';
  SOptionsWelcomeCloseOnNew = '새 프로젝트를 열면 시작 페이지 닫기(&C)';
  SOptionsSectionCapacity = '용량';
  SOptionsRecentProjects = '프로젝트 수(&P)';
  SOptionsRecentFiles = '파일 수(&F)';
  SOptionsSectionReopenItems = '다시 열기 항목';
  SOptionsReopenColumnPath = '경로';
  SOptionsReopenColumnKind = '종류';
  SOptionsReopenProject = '프로젝트';
  SOptionsReopenFile = '파일';
  SOptionsReopenDeleteMissing = '없는 파일 삭제(&N)';
  SOptionsReopenClear = '지우기(&C)';
  SOptionsSectionFileTypes = '파일 형식(&T)';
  SOptionsSelectAll = '모두 선택(&A)';
  SOptionsDeselectAll = '모두 선택 해제(&L)';
  SAssocColumnName = '이름';
  SAssocColumnDescription = '설명';
  SAssocOverridden = '%s 파일은 lumiStudio로 열리지 않습니다. 바꾸려면 탐색기에서 파일을 오른쪽 클릭하고 연결 프로그램 > 다른 앱 선택을 고르십시오.';
  SOptionsSectionOptions = '옵션';
  SOptionsInspectorSearch = '필터 상자 보이기(&F)';
  SOptionsInspectorBold = '기본값이 아닌 값 굵게(&O)';
  SOptionsDefaultFolders = '기본 폴더';
  SOptionsFileAssociationPage = '파일 연결';
  SOptionsDesktopLayout = '창 레이아웃';
  SOptionsWelcomePage = '시작 페이지';
  SOptionsReopenMenu = '다시 열기 메뉴';
  SOptionsSelectLeft = '왼쪽에서 옵션을 선택하십시오.';
  SOptionsSectionCompiling = '컴파일';
  SOptionsSectionRunning = '실행';
  SOptionsShowCommandLine = '명령줄 표시(&S)';
  SOptionsMinimizeOnRun = '실행할 때 최소화(&M)';
  SOptionsLinuxDistribution = 'Linux용 WSL 배포판(&W)';
  SOptionsDefaultDistribution = 'WSL 기본 배포판';
  SOptionsSectionSystemVariables = '시스템 변수(&S)';
  SOptionsSystemVariables = '시스템 변수';
  SEnvColumnVariable = '변수';
  SEnvColumnValue = '값';
  SEnvAddOverride = '시스템 재정의 추가(&A)';
  SEnvNew = '새로 만들기(&N)...';
  SEnvEdit = '편집(&E)...';
  SEnvDelete = '삭제(&D)';
  SEnvNewTitle = '새 사용자 변수';
  SEnvEditTitle = '사용자 변수 편집';
  SEnvName = '변수 이름(&N)';
  SEnvValue = '변수 값(&V)';
  SOptionsCatIde = 'IDE';
  SOptionsCatPascal = 'Pascal';
  SOptionsCatLanguage = '언어';
  SOptionsCatUserInterface = '사용자 인터페이스';
  SOptionsCatThirdParty = '타사';
  SOptionsSaving = '저장과 복구';
  SOptionsDisplayLanguage = '표시 언어';
  SOptionsDisplay = '표시';
  SOptionsSearchHint = '검색';
  SOptionsSave = '저장';
  SOptionsHelp = '도움말';
  STemplateReplaceAsk = '같은 이름의 템플릿이 있습니다. 바꿀까요?' + sLineBreak + '%s';
  SLogTemplateSaved = '템플릿으로 저장했습니다: %s';
  SNewProjectKinds = '프로젝트 종류';
  SNewProjectUserTemplates = '템플릿';
  SProjectKindVclApp = '폼 하나로 시작하는 Windows 데스크톱 프로그램. app.css 스타일과 아이콘이 함께 들어갑니다.';
  SProjectKindConsoleApp = '창 없이 명령줄에서 도는 프로그램.';
  SProjectKindLibrary = '다른 프로그램이 불러 쓰는 함수를 담는 DLL.';
  SProjectKindActiveX = '다른 프로그램의 창에 넣어 쓰는 폼(.ocx). 64비트 프로그램에서만 쓸 수 있습니다.';
  SProjectKindPackage = '프로그램과 IDE 가 함께 쓰는 런타임·디자인타임 패키지(.fpl).';
  SProjectKindTestProject = 'LumiTests 로 단위 시험을 돌리는 콘솔 프로그램. 그룹에 넣으면 활성 프로젝트의 유닛을 경로에 넣습니다.';
  SNewProjectName = '이름(&N)';
  SNewProjectTitle = '제목(&T)';
  SNewProjectDescription = '설명(&D)';
  SNewProjectCompany = '회사(&C)';
  SNewProjectVersion = '버전(&V)';
  SNewProjectLocation = '위치(&L)';
  SNewProjectAddToGroup = '프로젝트 그룹에 추가(&G)';
  SNewProjectFolder = '만들 폴더: %s';
  SNewProjectBadName = '프로젝트 이름은 식별자여야 합니다: %s';
  SNewProjectExists = '이미 있는 폴더입니다: %s';
  SProjectDocumentsNode = '문서';
  SProjectTestScriptsNode = '테스트 스크립트';
  SProjectCodeNode = '코드';
  { File > New > Other: the plugins' category, then what each item makes }
  SNewItemsPlugins = '플러그인';
  SNewAboutVclApp = '폼이 있는 Windows 프로그램';
  SNewAboutConsoleApp = '창 없이 콘솔에서 실행하는 프로그램';
  SNewAboutLibrary = '다른 프로그램이 불러 쓰는 DLL';
  SNewAboutActiveX = 'Excel 같은 프로그램에 넣는 ActiveX 컨트롤(OCX)';
  SNewAboutPackage = '컴포넌트와 유닛을 묶어 IDE에 설치하는 패키지';
  SNewAboutTestProject = '단위 테스트를 실행하는 프로젝트';
  SNewAboutForm = '새 창 하나: 유닛과 폼 파일';
  SNewAboutUnit = '빈 Pascal 유닛';
  SNewAboutFrame = '여러 폼에 넣어 쓰는 컨트롤 묶음';
  SNewAboutDataModule = '데이터베이스 연결처럼 화면에 없는 컴포넌트를 모아 두는 곳';
  SNewAboutTestCase = '테스트 프로젝트에 넣는 테스트 클래스';
  SNewDocumentName = '파일 이름';
  SNewDocumentExists = '이미 있는 파일입니다: %s';
  SDocTemplateBlank = '빈 문서';
  SDocTemplateReadme = 'README';
  SDocTemplateChangelog = '변경 기록';
  SDocTemplateDesign = '설계 메모';
  SPromptFileName = '이름';
  SDeclarationNotFound = '선언을 찾지 못했습니다';
  SParameterHint = '매개변수 힌트';
  SUnitAdded = 'uses 에 %s 추가';
  SRenameNewName = '새 이름(&N)';
  SRenamed = '%s → %s, %d곳';
  SToggleDeclaration = '선언/구현 전환';
  SCompleteClass = '클래스 완성';
  SNavigateBack = '뒤로';
  SNavigateForward = '앞으로';
  SRevertToInherited = '상속으로 되돌리기(&I)';
  SDebugStarted = '디버깅: %s';
  SDebugStopped = '멈춤: %s(%d)';
  SDebugException = '예외 %s, 주소 %s';
  SDebugStoppedException = '프로그램에서 예외가 났습니다';
  SDebugPaused = '일시 정지';
  SPromptExpression = '식';
  SPromptCondition = '조건';
  SGitChanges = '변경 사항';
  SGitCommit = '커밋...';
  SGitRefresh = '새로 고침';
  SGitBranches = '브랜치(&B)';
  SGitNewBranch = '새 브랜치(&N)...';
  SGitBranchName = '브랜치 이름';
  SGitPull = '가져오기(pull)(&L)';
  SGitPush = '올리기(push)(&U)';
  SGitCheckAll = '모두 고르기(&A)';
  SGitUncheckAll = '모두 해제(&E)';
  SGitBlame = '이 줄의 변경 기록(&H)';
  SPanelPositioner = '폼 위치 지정기';
  SRefactorPreview = '리팩터링 미리 보기';
  SMenuEncoding = '인코딩(&N)';
  SPromptStyle = '선언(한 줄에 하나)';
  SCodeLensReferences = '참조 %d개';
  SPromptRunParameters = '명령줄 인자';
  SPromptTemplateName = '템플릿 이름';
  SPromptRepositoryTitle = '제목';
  SPromptCloneUrl = 'URL';
  SCloning = 'git clone %s';
  SDiagramClasses = '클래스';
  SDiagramUnits = '유닛';
  SDiagramExpandAll = '모두 펼치기';
  SDiagramCollapseAll = '모두 접기';
  SDiagramThisUnit = '현재 유닛';
  SDiagramWholeProject = '프로젝트 전체';
  SDiagramProject = '프로젝트';
  SDiagramGroup = '그룹';
  SDiagramFit = '창에 맞춤';
  SDiagramResetLayout = '배치 초기화';
  STabOrderUp = '위로';
  STabOrderDown = '아래로';
  STabOrderByPosition = '컨트롤 위치로 자동 정렬 (위에서 아래, 왼쪽에서 오른쪽)';
  SPromptClassName = '클래스 이름';
  SPromptPalettePage = '팔레트 페이지';
  SPromptLanguageCode = '언어 코드(en, ja, zh-CN ...):';
  SPromptAncestor = '상위 타입';
  SImportLibraries = '등록된 타입 라이브러리';
  SImportColumnName = '이름';
  SImportColumnVersion = '버전';
  SImportColumnFile = '파일';
  SImportAddLibrary = '추가(&A)...';
  SImportFind = '찾기';
  SPromptUnitFolder = '유닛 폴더';
  SPromptUnitFile = '유닛 파일';
  SPromptPackage = '패키지';
  SPromptTemplateIcon = '아이콘';
  SPackageNone = '(패키지에 넣지 않음)';
  SPackageNew = '(새 패키지)';
  SImportOverwrite = '%s 이(가) 이미 있습니다. 덮어쓸까요?';
  SImportFailed = '타입 라이브러리를 가져오지 못했습니다: %s';
  STypeLibraryFiles = '타입 라이브러리';
  SComponentClassInvalid = '클래스 이름이 올바르지 않습니다: %s';
  SComponentAncestorUnknown = '팔레트에 없는 상위 타입입니다: %s';
  SUpdateLatest = '최신 버전입니다(%s).';
  SUpdateAvailable = '새 버전 %s 이 있습니다(지금 %s).';
  SUpdateFailed = '업데이트를 확인하지 못했습니다: %s';
  SUpdateDownload = '새 버전 %s 이 있습니다(지금 %s). %s 을(를) 내려받을까요?';
  SUpdateRunInstaller = '%s 을(를) 내려받았습니다. 설치 프로그램을 실행할까요? lumiStudio 가 닫힙니다.';
  SUpdateDownloading = '%s 을(를) 내려받는 중입니다...';
  SUpdateHashMismatch = '내려받은 %s 이(가) 릴리스에 적힌 해시와 다릅니다. 설치하지 않고 지웠습니다.';
  SUpdateDownloaded = '%s 을(를) 내려받았습니다.';
  SUpdateTitle = '새 버전이 있습니다';
  SUpdateNotes = '업데이트 내용';
  SUpdateFullNotes = 'GitHub에서 전체 보기';
  SUpdateNow = '지금 업데이트';
  SUpdateOpenPage = '릴리스 페이지 열기';
  SUpdateLater = '나중에';
  SGitMessage = '커밋 메시지';
  SGitCommitted = '커밋함: %s';
  SReloadTitle = '밖에서 바뀐 파일';
  SReloadNotice = '다시 읽음: %s';
  SReloadLeftAlone = '고친 내용이 있어 다시 읽지 않음: %s';
  SReloadAndMore = '%s 외 %d개';
  SReloadNoticeOff = '알림 끄기';
  SOptionsSectionOutside = '밖에서 바뀐 파일';
  SOptionsNotifyReloads = '다시 읽으면 알림';
  SAskOverwriteChanged = '%s 이(가) IDE 밖에서 바뀌었습니다. 덮어쓸까요?';
  SGitConflictLeft = '%s 에 해결하지 않은 충돌이 있습니다.';
  SGitStagedInPart = '%s 은(는) 일부만 스테이지되어 있습니다. 고르지 않은 스테이지된 파일도 있어 따로 커밋할 수 없습니다.';
  SOutsideTitle = '외부 프로그램과 AI';
  SOutsideWorks = '커밋, 브랜치 전환, 외부 도구, 설치, 삭제';
  SOutsideRights = '권한:';
  SOutsideAskChoice = '항상 묻기';
  SOutsideAllowChoice = '모두 허용';
  SOutsideQuestion = '외부 프로그램이 다음 작업을 하려고 합니다. 허용할까요?';
  SOutsideCommit = '커밋: %s';
  SOutsideSwitch = '브랜치 전환: %s';
  SOutsideTool = '외부 도구 실행: %s';
  SOutsideInstall = '설치: %s';
  SOutsideDelete = '삭제: %s';
  SLogOutsideAllowed = '외부 프로그램에 허용함 - %s';
  SLogOutsideRefused = '외부 프로그램에 거절함 - %s';
  SOptionsShowNonVisual = '비시각 컴포넌트 표시(&N)';
  SOptionsLinkMode = '데이터 연결선(&L)';
  SLinkModeNone = '안 그림';
  SLinkModeAlways = '항상';
  SLinkHintDatabase = '%s → %s: 데이터베이스 연결(Database)입니다. 쿼리/테이블이 이 데이터베이스에서 읽고 씁니다.';
  SLinkHintDataSet = '%s → %s: 데이터 소스의 DataSet입니다. 쿼리/테이블의 데이터가 이 데이터 소스를 거쳐 화면 컨트롤로 갑니다.';
  SLinkHintMaster = '%s → %s: 마스터-상세(MasterSource)입니다. 마스터의 현재 행 값이 상세 쿼리의 파라미터로 전달되고, 마스터 행이 바뀌면 상세가 다시 조회됩니다.';
  SLinkModeSelected = '쿼리/테이블/데이터 소스 선택 시';
  SOptionsDesignStyleSheet = '디자인 스타일 시트(&D)';
  SOptionsEditor = '편집기';
  SOptionsEditorFont = '편집기 글꼴(&F)';
  SOptionsEditorFontSize = '크기(&S)';
  SOptionsTabWidth = '탭 간격(&T)';
  SOptionsAutoCompletion = '자동 코드 완성(&A)';
  SOptionsFadeUnused = '안 쓰는 코드 흐리게(&U)';
  SOptionsInspections = '코드 검사(&I)';
  SFixRemoveUnit = '%s 을(를) uses 에서 지우기';
  SFixRemoveAllUnits = '안 쓰는 유닛 모두 지우기';
  SFixRemoveDeclaration = '선언 지우기';
  SFixBoolean = 'Boolean 그대로 쓰기';
  SFixFree = 'Free 로 바꾸기';
  SFixCreate = '%s.Create 로 만들기';
  SFixRemoveStatement = '문장 지우기';
  SFixInsert = '%s 넣기';
  SFixSimilarName = '%s 로 고치기';
  SRefactorings = '리팩터링';
  SRefactorApply = '적용(&A)';
  SRefactorDiscard = '버리기(&D)';
  SRefactorApplied = '바꿈: %d개';
  SOptionsFormatter = '포맷터';
  SOptionsDebugger = '디버거';
  SOptionsNotifyExceptions = '언어 예외 알림(&N)';
  SOptionsIgnoredExceptions = '무시할 예외 타입(&I)';
  SDebugLanguageException = '%s 예외: %s';
  SDebugExceptionIgnored = '예외를 무시하고 계속합니다: %s';
  SFormatIndent = '들여쓰기 칸 수';
  SFormatBlankLines = '이어지는 빈 줄 최대';
  SFormatCommaSpace = '쉼표 뒤 공백';
  SFormatAssignSpace = ':= 앞뒤 공백';
  SFormatKeywords = '예약어';
  SFormatKeywordsAsIs = '그대로';
  SFormatKeywordsLower = '소문자';
  SFormatKeywordsUpper = '대문자';
  SFormatOnSave = '저장할 때 서식(&S)';
  SFormatPreview = '미리보기';
  SHierarchyCallers = '호출하는 쪽(&R)';
  SHierarchyCallees = '호출되는 쪽(&E)';
  SXmlDocReturns = '반환값';
  SXmlDocRemarks = '설명';
  SXmlDocParameters = '매개변수';
  SOverridesMethod = '재정의: %s';
  SOverriddenIn = '재정의한 곳: %s';
  SImplementsMethod = '구현: %s';
  SImplementedIn = '구현한 곳: %s';
  SInterfaceGaps = '%s 에 없거나 다른 인터페이스 멤버: %s';
  SInterfaceMemberDifferent = '%s(시그니처 다름)';
  SInterfaceImplementersBehind = '이 인터페이스를 구현하는 클래스 중 맞지 않는 것: %s';
  SFixImplementInterface = '인터페이스 멤버 구현';
  SFixImplementInterfaceProperties = '인터페이스 멤버와 프로퍼티 구현';
  SFixUpdateImplementers = '구현 클래스 모두 맞추기';
  SPromptInterfaceName = '인터페이스 이름';
  SOptionsTheme = '테마';
  SHideNonVisual = '비시각 컴포넌트 숨기기';
  SPromptMethodName = '메서드 이름';
  SExtractMethodExit = '선택한 줄에 Exit 나 Result 가 있어 메서드로 추출할 수 없습니다';
  SPromptResourceName = '리소스 문자열 이름';
  SPromptConstantName = '상수 이름';
  SPromptUnitName = '유닛 이름';
  SPromptVariableName = '변수 이름';
  SSafeDeleteUsed = '%s 은(는) %d곳에서 쓰여 지우지 않았습니다(처음: %s)';
  SSafeDeleted = '%s 을(를) 지웠습니다';
  SIntroduceFieldNoType = '%s 의 타입을 알 수 없어 필드를 만들지 않았습니다';
  SMoveMemberOverride = '%s 은(는) override 라 상위 클래스로 올릴 수 없습니다';
  SMoveMemberNoTarget = '%s 을(를) 옮길 클래스가 이 유닛에 없습니다';
  SPromptParameters = '매개변수';
  SChangeParamsNoDefault = '새 매개변수 %s 에 기본값이 없어 호출을 고칠 수 없습니다';
  SPromptTargetUnit = '옮길 유닛';
  SMoveRoutineElsewhere = '%s 을(를) 쓰는 유닛(%s)의 uses 에 %s 을(를) 더하세요';
  SPromptDesktopName = '레이아웃 이름';
  SPaletteSortPalette = '팔레트 순서';
  SPaletteSortName = '이름순';
  SPaletteSortRecent = '최근 쓴 순';
  SPaletteSortMostUsed = '많이 쓴 순';
  SDuplicateLine = '줄 복제';
  SSurroundWith = '둘러싸기:';
  SMacroRecord = '매크로 기록 시작/끝 (Shift+Ctrl+R)';
  SMacroPlay = '매크로 재생 (Shift+Ctrl+P)';
  SMacroLibraryPlay = '재생(&P)';
  SMacroLibraryRepeat = '여러 번 재생(&T)...';
  SMacroLibrarySave = '기록한 매크로 저장(&S)...';
  SMacroLibraryRename = '이름 바꾸기(&N)...';
  SMacroLibraryMoveUp = '위로(&U)';
  SMacroLibraryMoveDown = '아래로(&W)';
  SMacroLibraryImport = '가져오기(&I)...';
  SMacroLibraryExport = '내보내기(&E)...';
  SPromptMacroName = '매크로 이름';
  SPromptMacroCount = '재생 횟수';
  SPackageEditorAddUnit = '유닛 추가(&A)...';
  SPackageEditorAddRequires = '필요 패키지 추가(&R)...';
  SPackageEditorNone = '열린 패키지(.fpk)가 없습니다.';
  SQuickFix = '빠른 수정(&Q)';
  SQuickFixUses = 'uses 에 %s 넣기';
  SPanelErrorCounts = ' (오류 %d, 경고 %d)';
  SToolTitle = '제목';
  SToolProgram = '프로그램';
  SToolParameters = '매개변수';
  SToolAdd = '추가';
  SToolRemove = '삭제';
  SViewCode = '코드';
  SViewDesign = '디자인';
  SViewModel = '모델';
  SViewSource = '소스';
  SViewPreview = '미리보기';
  SFlowVariable = '변수';
  SFlowNone = '(선택 안 함)';
  SFlowShowData = '데이터 표시';
  SFlowNoRoutine = '순서도: 캐럿이 루틴 안에 있지 않습니다';
  SDockLeft = '왼쪽에 도킹(&L)';
  SDockRight = '오른쪽에 도킹(&R)';
  SDockBottom = '아래에 도킹(&B)';
  SDockFloat = '떠 있게(&F)';
  SDockAutoHide = '자동 숨김(&H)';
  SDocking = '도킹(&K)';
  SPaletteSort = '정렬(&S)';
  SVerbLoadPicture = '그림 불러오기...';
  SQuickEdit = '빠른 편집';
  SMenuBarAddChild = '하위 메뉴 추가';
  SMenuBarAddSeparator = '구분선 추가';
  SMenuBarTemplateOpen = '메뉴 템플릿 불러오기';
  SMenuBarTemplateSave = '메뉴 템플릿 저장';
  SMenuBarTemplateFilter = '메뉴 템플릿 (*.json)|*.json';
  SMenuBarTemplateInvalid = '지원되는 메뉴 템플릿 JSON 파일이 아닙니다.';
  SMenuBarNewItem = '새 메뉴 항목';
  SVerbMenuDesigner = '메뉴 디자이너...';
  SVerbActionListEditor = '액션 목록 편집기...';
  SColumnName = '이름';
  SColumnCaption = '캡션';
  SColumnShortCut = '단축키';
  SColumnType = '타입';
  SColumnKind = '종류';
  SColumnFile = '파일';
  SAlignBarLefts = '왼쪽 가장자리 맞춤';
  SAlignBarCenters = '가로 가운데 맞춤';
  SAlignBarCenterAcross = '창에서 가로 가운데';
  SAlignBarSpaceAcross = '가로 같은 간격';
  SImportFigma = 'Figma에서 가져오기...';
  SImportFigmaNothing = '바꿀 것이 없습니다.';
  SExportFigma = 'Figma로 내보내기...';
  SExportFigmaDone = 'Figma용 파일을 저장했습니다: %s. Figma 데스크톱에서 Plugins > Development > Import plugin from manifest 로 %s 를 한 번 등록한 뒤, 플러그인에서 이 파일을 여세요.';
  SLayoutAcrossMore = '가로 간격 늘리기';
  SLayoutAcrossLess = '가로 간격 줄이기';
  SLayoutAcrossNone = '가로 간격 없애기';
  SLayoutDownMore = '세로 간격 늘리기';
  SLayoutDownLess = '세로 간격 줄이기';
  SLayoutDownNone = '세로 간격 없애기';
  SLayoutSameWidth = '첫 선택과 같은 폭';
  SLayoutSameHeight = '첫 선택과 같은 높이';
  SLayoutSameClass = '같은 클래스 모두 선택';
  SLayoutSiblings = '형제 모두 선택';
  SLayoutChildren = '자식 모두 선택';
  SLayoutAttachLabels = '라벨을 입력 칸에 연결';
  SLayoutTabOrder = '위치순으로 탭 순서';
  SLayoutWrapPanel = 'Panel로 감싸기';
  SLayoutWrapGroupBox = 'GroupBox로 감싸기';
  SLayoutFit = '내용에 맞춰 크기 조절';
  SLayoutCopyBounds = '위치·크기 복사';
  SLayoutPasteSize = '크기 붙여넣기';
  SLayoutPastePosition = '위치 붙여넣기';
  SLayoutAnchorAcross = '폭 따라 늘이기';
  SLayoutAnchorBoth = '사방 따라 늘이기';
  SLayoutAnchorRight = '오른쪽 따라가기';
  SLayoutAnchorBottom = '아래 따라가기';
  SLayoutAnchorReset = '앵커 기본값';
  SLayoutMenuSpacing = '간격';
  SLayoutMenuSelect = '선택';
  SLayoutMenuAnchor = '앵커';
  SLayoutMenuArrange = '정리';
  SAlignBarRights = '오른쪽 가장자리 맞춤';
  SAlignBarTops = '위쪽 가장자리 맞춤';
  SAlignBarMiddles = '세로 가운데 맞춤';
  SAlignBarCenterDown = '창에서 세로 가운데';
  SAlignBarSpaceDown = '세로 같은 간격';
  SAlignBarBottoms = '아래쪽 가장자리 맞춤';
  SProjectDefines = '조건부 정의(&D)';
  SProjectOptimize = '최적화(&O)';
  SProjectDebugInfo = '디버그 정보(&B)';
  SInfoUnits = '유닛';
  SInfoLines = '소스 줄';
  SInfoState = '마지막 컴파일';
  SInfoFileSize = '파일 크기';
  SInfoOutput = '출력 파일';
  SInfoSucceeded = '성공';
  SInfoFailed = '실패';
  SBuildCompiling = '컴파일 중';
  SBuildProject = '프로젝트';
  SFindRegex = '정규식(&X)';
  SFindReplaceWith = '바꿀 문자열(&P)';
  SProjectMain = '주 프로그램(&M)';
  SProjectPaths = '유닛 경로(&P)';
  SProjectScopes = '유닛 범위 이름(&S)';
  SOptionsDesigner = '폼 디자이너';
  SOptionsLanguage = '언어';
  SOptionsGridSize = '격자 크기(&G)';
  SOptionsShowGrid = '격자 표시(&D)';
  SOptionsShowDesignNavigator = '네비게이터 표시(&N)';
  SOptionsSnapLines = '스냅 선 사용(&S)';
  SFindText = '찾을 문자열(&T)';
  SFindMask = '파일 마스크(&M)';
  SFindCase = '대소문자 구분(&C)';
  SPanelSearchResults = '검색 결과';
  SViewAsText = '텍스트로 보기(&X)';
  SMenuControl = '컨트롤(&C)';
  SMenuPosition = '위치(&P)';
  SMenuGoTo = '이동(&T)';
  SMenuSurround = '둘러싸기(&W)';
  SMenuViewSource = '소스 보기(&V)';
  SMenuCopyItem = '복사(&C)';
  SStringsVisualizer = 'TStrings 시각화기(&V)...';
  SMenuCopyAll = '모두 복사(&A)';
  SMenuClearList = '지우기(&L)';
  SMenuOpenItem = '열기(&O)';
  SMenuOpenInFolder = '폴더에서 열기(&O)';
  SMenuCopyPath = '경로 복사(&P)';
  SMenuArrange = '정렬(&A)';
  SMenuByCategory = '분류별(&C)';
  SMenuByName = '이름순(&N)';
  SMenuExpand = '펼치기(&X)';
  SMenuCollapse = '접기(&O)';
  SMenuEditWatch = '조사식 편집(&E)...';
  SMenuDeleteItem = '삭제(&D)';
  SMenuDeleteAll = '모두 삭제(&L)';
  SMenuItemProperties = '속성(&R)...';
  SMenuAddToForm = '폼에 추가(&A)';
  SMenuPages = '페이지(&P)';
  SMenuToggleBookmarks = '북마크 설정(&T)';
  SMenuGotoBookmarks = '북마크로 이동(&G)';
  SMenuBookmarkN = '북마크 &%d';
  SMenuFolding = '코드 접기(&F)';
  SMenuFoldAll = '모두 접기(&A)';
  SMenuUnfoldAll = '모두 펼치기(&N)';
  SMenuFoldCurrent = '현재 블록 접기(&C)';
  SMenuUnfoldCurrent = '현재 블록 펼치기(&U)';
  SMenuFoldMethods = '메서드 접기(&M)';
  SMenuFoldTypes = '타입 접기(&T)';
  SMenuFoldRegions = '영역 접기(&R)';
  SEditJoinLines = '줄 합치기';
  SEditSortLines = '줄 정렬';
  STestsRunAll = '모두 실행(&A)';
  SNewTestProject = '테스트 프로젝트';
  SNewTestCase = '테스트 케이스';
  SLeaksFound = '메모리 누수: %d개, %d바이트';
  SLeakGroup = '%s: %d개, %d바이트';
  SLeakBlock = '메모리 블록';
  STestsRunFailed = '실패한 것 실행(&F)';
  STestsRunSelected = '선택한 것 실행(&R)';
  STestsDebugSelected = '선택한 것 디버그(&D)';
  STestsCoverage = '커버리지와 함께 모두 실행(&C)';
  STestsCoverageClear = '커버리지 지우기(&L)';
  SCoverageFile = '커버리지: %s %d/%d줄(%d%%)';
  STestsRefresh = '새로 고침(&H)';
  STestPassed = '통과';
  STestFailed = '실패';
  STestError = '오류';
  STestIgnored = '건너뜀';
  STestsSummary = '테스트: %d개 실행, 실패 %d, 오류 %d';
  STestsNoProject = '테스트 프로젝트가 없습니다(LumiTests 를 쓰는 프로그램)';
  STestNotWritten = '작성 안 됨';
  STestExpectedActual = '%s 이어야 하는데 %s';
  STestExpected = '기대값';
  STestActual = '실제값';
  STestCompare = '비교(&C)';
  STestRun = '테스트 실행(&R)';
  STestDebug = '테스트 디버그(&D)';
  STestSetExpected = '기대값 바꾸기: %s';
  STestsStop = '중지';
  STestsFailedOnly = '실패한 것만';
  STestsSlowest = '느린 순서로';
  STestsRunOnSave = '저장할 때 실행';
  STestsBuildFailed = '빌드 실패';
  STestNothingToTest = '커서 위치에 테스트할 루틴이 없습니다';
  SFixRegisterTests = 'RegisterTests 에 추가';
  SMenuAddToDo = '할 일 추가(&T)...';
  SMenuEditItem = '편집(&E)...';
  SPromptToDo = '할 일:';
  SMenuShowDiff = '차이 보기(&D)';
  SMenuPaste = '붙여넣기(&P)';
  SMenuBreakEnabled = '사용(&N)';
  SMenuEnableAll = '모두 켜기(&E)';
  SMenuDisableAll = '모두 끄기(&I)';
  SMenuViewCategories = '보기(&V)';
  SMenuShowAll = '모두(&A)';
  SMenuShowNone = '없음(&N)';
  SMenuJumpToCategory = '분류로 이동(&J)';
  SMenuAddFavorite = '즐겨찾기에 추가(&F)';
  SMenuRemoveFavorite = '즐겨찾기에서 빼기(&F)';
  SMenuSaveList = '저장(&S)...';
  SPaletteArrow = '선택 모드(Esc)';
  SMenuConfigurePalette = '팔레트 구성(&C)...';
  SDialogOk = '확인';
  SDialogCancel = '취소';
  SAlignAcross = '가로';
  SAlignDown = '세로';
  SNoChange = '변경 없음';
  SAlignLefts = '왼쪽';
  SAlignCenters = '가운데';
  SAlignRights = '오른쪽';
  SAlignTops = '위쪽';
  SAlignBottoms = '아래쪽';
  SSpaceEqually = '같은 간격';
  SCenterInWindow = '창 가운데';
  SSizeWidth = '너비';
  SSizeHeight = '높이';
  SShrinkToSmallest = '가장 작은 것에 맞춤';
  SGrowToLargest = '가장 큰 것에 맞춤';
  SSizeValue = '값';
  SWelcomeTab = '시작 페이지';
  SWelcomeNew = '새로 만들기';
  SWelcomeOpen = '열기';
  SWelcomeRecent = '최근 프로젝트';
  SPanelInspector = '속성';
  SOutputTime = '시간';
  SOutputType = '유형';
  SOutputMessage = '메시지';
  SOutputPlace = '위치';
  SOutputInfo = '정보';
  SOutputWarning = '경고';
  SOutputError = '오류';
  SOutputClearAll = '모두 지우기(&L)';
  SPanelOutput = '출력';
  SPanelErrors = '오류 목록';
  SLogFolder = '폴더: %s';
  SLogOpen = '열기: %s';
  SLogSave = '저장: %s';
  SLogFormReloaded = '다시 읽음: %s (밖에서 바뀜)';
  SFormOpenedAsText = '%s 에 오류가 있어 텍스트로 열었습니다. 고친 뒤 Alt+F12 로 디자인으로 돌아갑니다.';
  SLogFormChangedOutside = '밖에서 바뀌었으나 고친 내용이 있어 다시 읽지 않음: %s';
  SLogBuild = '빌드: %s';
  SLogBuildOk = '빌드 성공';
  SLogBuildFailed = '빌드 실패: 진단 %d개';
  SLogBuildUnreadable = '빌드 결과를 읽지 못했습니다: %s';
  SLogLanguage = '언어: %s';
  STitleSearch = '명령 찾기';
  SOptionsInspector = '오브젝트 인스펙터';
  SOptionsInspectorInstances = '인스턴스 목록 보이기';
  SOptionsInspectorStatusBar = '상태 표시줄 보이기';
  SOptionsInspectorGridLines = '배경 격자 그리기';
  SOptionsInspectorGutter = '거터 보이기';
  SOptionsInspectorHints = '항목 힌트 보이기';
  SOptionsAutoRecover = '자동 복구';
  SOptionsAutoRecoverEnabled = '저장하지 않은 편집 자동 보관';
  SOptionsAutoRecoverMinutes = '보관 간격(분)';
  SAskRecover = '지난번에 IDE 가 정상적으로 끝나지 않았습니다. 저장하지 않은 편집 %d개를 복구할까요?';
  SLogRecovered = '복구함: %s';
  SOptionsEditorDisplay = '편집기 표시';
  SOptionsTabsToSpaces = 'Tab 키로 공백 넣기';
  SOptionsSmartTabs = '스마트 탭(앞 줄 들여쓰기에 맞춤)';
  SOptionsPastEndOfLine = '줄 끝 너머로 커서 이동';
  SOptionsRightMargin = '오른쪽 여백 보이기';
  SOptionsRightMarginColumn = '오른쪽 여백 위치';
  SOptionsActiveLine = '현재 줄 강조';
  SOptionsKeyMappings = '키 매핑';
  SOptionsIdeEnvironment = 'IDE 환경';
  SOptionsWelcomeAtStart = '시작할 때 시작 페이지 열기';
  SOptionsAutoCheckUpdates = '시작할 때 업데이트 확인';
  SProjectOptionsFor = '프로젝트 옵션 - %s';
  SProjectPageGeneral = '일반';
  SProjectPageCompiler = '컴파일러';
  SProjectPageHints = '힌트와 경고';
  SProjectPageLinker = '링커';
  SProjectPageRun = '실행';
  SOptionsProjectDesktop = '프로젝트마다 창 레이아웃 기억(&P)';
  SOptionsDesignTabFirst = 'Design 탭을 Code 앞에(&F)';
  SHeapBusy = '멈춘 스레드가 메모리 관리자를 쥐고 있어 스냅샷을 찍지 못했습니다.';
  SHeapByLine = '할당한 줄별';
  SHeapByKind = '종류별';
  SPackageCloseForms = '%s 패키지를 디자인 중인 폼이 쓰고 있습니다. 그 폼들을 닫고 패키지를 내릴까요?' + sLineBreak + '' + sLineBreak + '%s';
  SPanelHeapSnapshots = '힙 스냅샷';
  SHeapTake = '스냅샷 찍기';
  SHeapSave = '저장...';
  SHeapOpen = '열기...';
  SHeapClear = '지우기';
  SHeapTitle = '스냅샷 %d (%s)';
  SHeapGroup = '%s: %d개, %d바이트';
  SHeapChange = '(%s개, %s바이트)';
  SHeapNew = '(새로 생김)';
  SHeapNoProgram = '힙 스냅샷: 실행 중인 프로그램이 없거나 메모리 누수 보고가 꺼져 있습니다';
  SHeapNoAnswer = '힙 스냅샷: 프로그램이 답하지 않습니다';
  SStructSave = '저장';
  SStructDelete = '삭제';
  SStructImport = '가져오기...';
  SStructExport = '내보내기...';
  SStructAsInspection = '코드 검사로 쓰기';
  SStructInspectionMessage = '패턴과 일치: %s';
  SStructInspectionFix = '바꾸기: %s';
  SStructPattern = '패턴';
  SStructReplacement = '바꿀 코드';
  SStructSaved = '저장한 패턴';
  SStructFound = '구조 검색: %d곳';
  SStructBadPattern = '패턴을 읽을 수 없음: %s';
  SPanelDiagnostics = '진단 도구';
  SDiagStarted = '시작: %s (%d)';
  SDiagEnded = '끝: 종료 코드 %d';
  SDiagException = '예외: %s';
  SDiagCounters = 'CPU %.0f%%   메모리 %.1f MB (작업 집합 %.1f MB)   스레드 %d   핸들 %d   GDI %d   USER %d   읽기 %.1f MB   쓰기 %.1f MB';
  SDiagMemory = '메모리';
  SDiagPause = '일시 정지';
  SDiagResume = '계속';
  SDiagClear = '지우기';
  SDiagCopy = '복사';
  SDiagExport = 'CSV 내보내기';
  SProjectReportExceptions = '처리하지 않은 예외 보고';
  SSpellUnknown = '사전에 없는 단어: %s';
  SSpellAdd = '사전에 추가';
  SSpellIgnore = '무시';
  STermIgnoreProject = '이 프로젝트에서 "%s" 검사 안 함';
  STermIgnoreUser = '모든 프로젝트에서 "%s" 검사 안 함';
  STermIgnoreHere = '이 줄만 용어 검사 안 함';
  STermReplace = '"%s"으로 바꾸기';
  STermReplaceAll = '이 파일의 같은 것 모두 "%s": %d개';
  STermChanged = '내용이 바뀌어 건너뜀: %s(%d)';
  STermTwice = '바꿀 말을 둘 이상 선택해 건너뜀: %s(%d)';
  STermNotUtf8 = 'UTF-8이 아니라 건너뜀: %s';
  STermNone = '교정할 용어 없음';
  STermHereFailed = '주석을 넣을 수 없는 줄: %s(%d)';
  STermDoubtMeaning = '뜻 확인 필요';
  STermDoubtChoice = '후보가 둘 이상';
  STermDoubtLiteral = '소스의 문자열';
  STermDoubtValue = '값으로 쓰임: %s';
  STermDoubtBoth = '두 용어가 함께 있음';
  STermDoubtParticle = '조사 확인 필요';
  STermDoubtAgain = '바꾼 뒤에도 용어 검사에 걸림';
  SPhraseText = '문구';
  SPhraseUsage = '쓰는 때';
  SPhraseDomain = '분야';
  SPhraseProject = '이 프로젝트';
  SPhraseFormal = '업무용';
  SPhraseFriendly = '일반 사용자용';
  SPhraseBrief = '현장 단말용';
  SPhraseInsert = '넣기(&I)';
  SPhraseSetTone = '프로젝트 어투로 지정(&T)';
  SDictionaryTitle = '용어와 문구 사전';
  SGlossaryWord = '용어';
  SGlossaryEnglish = '영어';
  SGlossaryAlso = '뜻에 따라 쓰는 말';
  SGlossaryAvoid = '쓰지 않는 말';
  SGlossaryNote = '참고';
  SGlossarySource = '출처';
  SGlossaryIgnored = '검사하지 않는 말';
  SGlossaryWithin = '이 구절 안에서만';
  SGlossaryAllProjects = '모든 프로젝트';
  SGlossaryWords = '%s(쉼표로 구분)';
  SGlossaryRemoveAsk = '"{word}"{을|를} 용어 사전에서 삭제하시겠습니까?';
  SGlossaryAvoidsItself = '"{word}"{은|는} 용어이므로 쓰지 않는 말에 넣을 수 없습니다.';
  SSpellFound = '맞춤법 검사: %d개';
  SSpellUnavailable = '맞춤법 검사기를 쓸 수 없습니다: %s';
  SOptionsSpelling = '맞춤법 검사(&S)';
  SOptionsSpellLanguages = '맞춤법 언어';
  SFormFindClass = '클래스';
  SFormFindDescendants = '하위 클래스 포함';
  SFormFindName = '이름';
  SFormFindProperty = '속성';
  SFormFindValue = '값';
  SFormFindMode = '값 비교';
  SFormFindModeContains = '포함';
  SFormFindModeWhole = '전체 값';
  SFormFindModeRegex = '정규식';
  SFormFindScope = '범위';
  SFormFindScopeProject = '활성 프로젝트';
  SFormFindScopeGroup = '프로젝트 그룹';
  SFormFindScopeOpen = '열린 폼';
  SFormFindScopeFolder = '폴더';
  SFormReplaceAction = '작업';
  SFormReplaceSet = '속성 값 설정';
  SFormReplaceRemove = '속성 제거';
  SFormReplaceClass = '클래스 바꾸기';
  SFormReplaceRename = '이름 바꾸기';
  SFormReplaceWith = '새 값';
  SFormFound = '폼에서 찾기: %d개';
  SProjectPageApplication = '애플리케이션';
  SProjectPageVersionInfo = '버전 정보';
  SProjectTitle = '제목';
  SProjectIcon = '아이콘';
  SProjectOutputDir = '출력 폴더';
  SProjectManifest = '매니페스트';
  SProjectManifestAuto = '자동 생성';
  SProjectManifestNone = '없음';
  SProjectManifestCustom = '사용자 지정 파일';
  SProjectExecutionLevel = '실행 수준';
  SProjectLevelInvoker = '호출자 권한(asInvoker)';
  SProjectLevelHighest = '가능한 최고 권한(highestAvailable)';
  SProjectLevelAdmin = '관리자 권한 필요(requireAdministrator)';
  SProjectIncludeVersion = '버전 정보 포함';
  SProjectVersion = '주 버전';
  SProjectVersionMinor = '부 버전';
  SProjectVersionRelease = '릴리스';
  SProjectVersionBuild = '빌드 번호';
  SProjectVersionAuto = '빌드할 때마다 빌드 번호 올리기';
  SProjectVersionLanguage = '언어';
  SProjectCompany = '회사';
  SProjectFileDescription = '파일 설명';
  SProjectProductName = '제품 이름';
  SProjectCopyright = '저작권';
  SProjectPageDebugger = '디버거';
  SProjectHost = '호스트 애플리케이션';
  SProjectRunFolder = '작업 폴더';
  SProjectEnvironment = '환경 변수(이름=값, 한 줄에 하나)';
  SLogRunHostMissing = '실행할 프로그램이 없습니다: %s';
  SProjectMessages = '컴파일러 메시지';
  SProjectMessageDefault = '기본';
  SProjectMessageOff = '끔';
  SProjectMessageError = '오류';
  SProjectWarningsAsErrors = '오류로 볼 메시지 번호';
  SProjectWritableConstants = '쓰기 가능한 타입 상수';
  SProjectImageBase = '이미지 베이스(16진수)';
  SProjectAppType = '애플리케이션 타입';
  SProjectAppTypeSource = '소스의 $APPTYPE';
  SProjectAppTypeConsole = '콘솔';
  SProjectPageForms = '폼';
  SProjectMainForm = '주 폼';
  SProjectAutoCreateForms = '자동 생성할 폼';
  SProjectPageBuildEvents = '빌드 이벤트';
  SProjectPreBuild = '빌드 전 명령';
  SProjectPostBuild = '빌드 후 명령';
  SProjectBuildEventUse = '사용';
  SProjectBuildMacros = '매크로';
  SProjectOptimizationLevel = '최적화 수준';
  SProjectOptimizationOff = '끔';
  SProjectRuntimeChecks = '런타임 오류';
  SProjectRangeChecks = '범위 검사';
  SProjectOverflowChecks = '오버플로 검사';
  SProjectIOChecks = '입출력 검사';
  SProjectStackChecks = '스택 검사';
  SProjectAssertions = '어설션';
  SProjectShowHints = '힌트 보이기';
  SProjectShowWarnings = '경고 보이기';
  SProjectDisabledMessages = '끌 메시지 번호';
  SProjectMapFile = '맵 파일';
  SProjectDebugMap = '디버그 맵';
  SProjectDebugMapInside = '결과 파일 안에 (압축)';
  SProjectDebugFile = '별도 파일로 (.dbg)';
  SProjectDebugMapNone = '넣지 않음';
  SProjectCompression = '실행 파일 압축 (UPX)';
  SProjectCompressionNone = '사용 안 함';
  SProjectCompressionFast = '빠르게';
  SProjectCompressionNormal = '보통';
  SProjectCompressionBest = '최대 (시작이 느려짐)';
  SProjectRtti = 'RTTI';
  SProjectRttiUsed = '자동 (프로그램이 쓸 때만)';
  SProjectRttiNone = 'published 멤버만';
  SProjectRuntimePackages = '런타임 패키지로 링크';
  SPackageAbiMismatch = '%s 패키지는 지금과 다른 %s 패키지에 맞춰 빌드되었습니다. 다시 빌드하세요.';
  SPackageNotLoaded = '%s 패키지를 불러오지 못했습니다: %s';
  SPackageFileMissing = '파일이 없습니다';
  SPackagesNotLoaded = '불러오지 못한 디자인 패키지가 있습니다. 컴포넌트 > 패키지 설치에서 확인하세요.';
  SPackagesRebuildAsk = '지금 lumiStudio와 맞지 않아 불러오지 못한 디자인 패키지입니다.'#10#10'%s'#10'다시 빌드해서 설치하시겠습니까?';
  SPackageStaticIde = '이 IDE 는 패키지 없이 빌드되어 패키지를 설치할 수 없습니다(build-studio.ps1 -Packages).';
  SPackageCoreConflict = '%s 패키지에 IDE 핵심 패키지의 유닛이 들어 있습니다: %s. 그 패키지를 requires 에 넣어 다시 빌드하세요.';
  SProjectStackSize = '스택 크기(KB)';
  SProjectConfiguration = '빌드 구성';
  SProjectConfigurationBase = '기본(모든 구성)';
  SProjectTarget = '대상';
  SProjectTargetDefaults = '새 프로젝트 기본값';
  SLogConfiguration = '빌드 구성: %s';
  SLogTarget = '대상 플랫폼: %s';
  SConfigActive = '활성 구성';
  SConfigMakeActive = '활성으로(&A)';
  SConfigNew = '새로 만들기(&N)...';
  SConfigAskDelete = '%s 구성을 지웁니까?';
  SConfigName = '구성 이름';
  SConfigManager = '구성 관리자(&M)...';
  SConfigActiveShort = '활성';
  SProjectGroupCodeGeneration = '코드 생성';
  SProjectGroupDebugging = '디버깅';
  SProjectGroupSyntax = '구문 옵션';
  SProjectGroupOutput = '출력';
  SProjectGroupModule = '모듈';
  SProjectGroupKeys = '키';
  SProjectManifestFile = '매니페스트 파일';
  SLogConfigsBuilt = '모든 구성 빌드: %d개 중 %d개 성공';
  SRepositoryAskDelete = '저장소 항목 %s 을(를) 지울까요?';
  SMenuLineEnding = '줄 끝(&L)';
  SOptionsLineEndings = '줄 끝';
  SOptionsNewFileLineEnding = '새 파일의 줄 끝';
  SOptionsUnifyLineEndings = '섞인 줄 끝은 열 때 맞춤';
  SOptionsSourceOptions = '원본 옵션';
  SOptionsUseTabCharacter = '탭 문자 사용';
  SOptionsSearch = '찾기';
  SOptionsHighlightMatches = '찾은 것 모두 칠하기';
  SOptionsStatusBar = '상태 표시줄';
  SStatusPartPosition = '위치';
  SStatusPartErrors = '오류 수';
  SStatusPartZoom = '배율';
  SStatusPartFormat = '인코딩과 줄 끝을 항상 표시';
  SOptionsZenMode = 'Zen 모드';
  SOptionsZenHideMenu = '메뉴 감추기';
  SOptionsZenHideTools = '도구 막대 감추기';
  SOptionsZenHideStatus = '상태 표시줄 감추기';
  SOptionsZenMaximize = '창 최대화';
  SOptionsInsightRecentFirst = '최근에 고른 것 먼저';
  SInsightOptionsPage = '옵션 페이지';
  SOptionsEventLog = '이벤트 기록';
  SOptionsEventClearOnRun = '실행할 때 지우기';
  SOptionsEventUnlimited = '길이 제한 없음';
  SOptionsEventLength = '길이(줄)';
  SOptionsEventBreakpoints = '중단점 메시지';
  SOptionsEventProcess = '프로세스 메시지';
  SOptionsEventThread = '스레드 메시지';
  SOptionsEventModule = '모듈 메시지';
  SOptionsEventOutput = '출력 메시지';
  SOptionsVisualizers = '시각화기';
  SOptionsSymbolTables = '기호 표';
  SOptionsLoadAllSymbols = '모든 기호 읽기';
  SOptionsSymbolPath = '디버그 기호 찾는 경로';
  SCallStackViewLocals = '지역 변수 보기(&L)';
  SBreakpointProperties = '중단점 속성';
  SBreakpointPassCount = '통과 횟수';
  SBreakpointGroup = '그룹';
  SBreakpointBreak = '멈춤';
  SBreakpointLogMessage = '메시지 기록';
  SBreakpointEvalExpression = '식 평가';
  SBreakpointFileName = '파일 이름';
  SBreakpointLine = '줄 번호';
  SBreakpointAddress = '주소';
  SMenuEnableGroup = '그룹 켜기(&G)';
  SMenuDisableGroup = '그룹 끄기(&R)';
  SModuleBreakOnLoad = '로드 시 중단(&B)';
  SPromptModuleName = '모듈 이름';
  SWatchCopyName = '조사식 이름 복사(&Y)';
  SWatchCopyValue = '조사식 값 복사(&V)';
  SWatchBreakWhenChanged = '바뀌면 중단(&C)';
  SWatchDisabled = '<사용 안 함>';
  SWatchGroupDefault = '조사식';
  SWatchMoveToGroup = '조사식 그룹으로 옮기기(&M)...';
  SPromptWatchGroup = '그룹 이름';
  SOptionsDebugChildren = '자식 프로세스 디버그(&S)';
  SAboutLoadedPackages = '불러온 패키지';
  SFileNotJson = '%s 파일이 JSON 형식에 맞지 않아 고치지 않았습니다. 파일을 먼저 바로잡으십시오.';
  SActionVirtualList = '목록 채우기 (이벤트에서 항목 제공)';
  SActionStaticList = '목록 채우기 (항목 직접 입력)';
  SActionsSheet = '스프레드시트';
  SActionsPivot = '피벗 그리드';
  SActionsVerticalGrid = '세로 그리드';
  SActionsBandGrid = '밴드 그리드';
  SActionsTreeList = '트리 리스트';
  SActionsMedia = '미디어';
  SActionsHelp = '도움말';
  SActionsInternet = '인터넷';
  SActionsWindow = '창';
  SActionsTab = '탭';
  SActionsList = '목록';
  SActionsFormat = '서식';
  SActionsDialog = '대화상자';
  SActionsFile = '파일';
  SActionsDataSet = '데이터셋';
  SActionsGrid = '그리드';
  SActionsExport = '내보내기';
  SActionsPrint = '인쇄';
  SActionsContent = '내용';
  SActionsScroll = '스크롤';
  SActionsNavigate = '이동';
  SActionsView = '보기';
  SActionsFind = '찾기';
  SActionsEdit = '편집';
  SActionsCategory = '분류';
  SActionsAdd = '표준 액션 추가...';
  SBugReportSend = 'GitHub에 신고하기';
  SBugReportCopied = '내용이 길어 앞부분만 넘어갔습니다. 전체 내용은 클립보드에 있으니 GitHub 입력란에 붙여 넣으십시오.';
  SBugReportPublic = '아래 내용이 GitHub 이슈로 공개됩니다. 읽어 보고 빼거나 덧붙일 것을 고친 다음 버튼을 누르십시오. GitHub에서 한 번 더 확인하고 등록합니다.';
  SBugReportSteps = '무엇을 하고 있었습니까';
  SBugReportButton = '버그 신고';
  SHelpNotMade = '도움말 페이지가 없습니다. 소스에서 빌드했다면 build-help.ps1을 실행하십시오.';
  SHelpPrint = '인쇄';
  SHelpHome = '첫 페이지';
  SHelpForward = '앞으로 (Alt+Right)';
  SMarkdownColumn = '제목';
  SSafeDeleteOverload = '%s 은(는) 오버로드되어 있어 지우지 않았습니다';
  SChangeParamsNoCall = '%s(%d): %s 을(를) 호출하지 않고 참조하거나 인수를 알 수 없어 매개변수를 바꾸지 않았습니다';
  SChangeParamsOverload = '%s 은(는) 오버로드되어 있거나 조상 클래스에도 있어 매개변수를 바꾸지 않았습니다';
  SIntroduceNoPlace = '선택한 식의 줄 바로 위에 문장을 넣으면 뜻이 달라집니다. 조건, 반복 또는 이어진 줄 안의 식은 옮기지 않습니다';
  SRenameUnitFailed = '%s 파일의 이름을 바꿀 수 없어 아무것도 고치지 않았습니다: %s';
  SRemoveWithUnsure = 'with 를 없애지 않았습니다. with 와 do 사이에 이름 하나만 있고, 그 타입과 조상 클래스를 모두 알 수 있고, 안에 다른 with 가 없어야 합니다';
  SFindBadRegex = '정규식을 읽을 수 없습니다: %s';
  SPasteReferencesDropped = '붙여넣은 컴포넌트가 가리키던 것이 이 폼에 없어 연결하지 않았습니다: %s';
  SDebugLost = '디버거가 예기치 않게 종료되었습니다';
  SAskReplaceForm = '%s 폼 파일이 이미 있습니다. 덮어쓸까요?';
  SLogSavedAsUtf8 = '%s 의 인코딩을 UTF-8로 바꾸었습니다.';
  SAskSaveAsUtf8 = '%s 에 %s 인코딩으로 저장할 수 없는 글자가 있습니다. UTF-8로 저장할까요?';
  SLogRecoverKept = '되살리지 못한 내용이 있습니다. %s 파일에 남겨 두었습니다.';
  SBuildRunning = '빌드하는 중입니다. 빌드가 끝난 뒤 다시 하십시오.';
  SNewProjectBadLocation = '프로젝트를 만들 수 없는 위치입니다: %s';
  SInspectLoopEnd = '끝을 넘어 읽는 반복문';
  SInspectLoopChange = '돌고 있는 목록을 바꾸는 반복문';
  SInspectCreateInTry = 'try 안에서 만들고 finally 에서 해제하는 객체';
  SInspectOwnProperty = '자기 자신을 다시 부르는 속성 읽기·쓰기';
  SInspectSqlName = 'SQL 에 없는 매개변수·열 이름';
  SInspectNotFreed = '해제하지 않는 객체';
  SInspectTestData = '매개변수와 맞지 않는 테스트 데이터';
  SInspectTestNotRun = '실행되지 않는 테스트';
  SOptionsDamaged = '옵션 파일이 손상되어 %s 파일로 따로 보관했습니다. 옵션을 확인하십시오.';
  SHelpBack = '뒤로 (Alt+Left)';
  SBugReportTitle = '버그 보고서';
  SBugReportEnvironment = '환경';
  SBugReportItem = '항목';
  SBugReportValue = '값';
  SBugReportVersion = '버전';
  SBugReportBuild = '빌드';
  SBugReportProgram = '프로그램';
  SBugReportPlugin = '플러그인';
  SBugReportName = '이름';
  SBugReportDescription = '설명';
  SBugReportErrors = '오류 기록';
  SBugReportLast = '마지막 시각';
  SBugReportCount = '횟수';
  SBugReportError = '오류';
  SBugReportPlace = '위치';
  SAboutCopy = '복사(&C)';
  SAboutVersionInfo = '버전 정보(&V)...';
  SAboutContributors = '후원·기여';
  SAboutOwner = '프로젝트 오너';
  SAboutLicenses = '오픈소스 라이선스(&O)';
  { the edition (10, 11), its version (26H2), the build and its update number }
  SAboutWindows = 'Windows %s (버전 %s, OS 빌드 %d.%d, 64비트)';
  SAboutMemory = 'Windows 가 쓸 수 있는 메모리: %s KB';
  SPromptErrorAddress = '오류 주소';
  SFindErrorNotFound = '%s: 소스 줄을 찾지 못했습니다';
  SOpenFileAtCursor = '커서의 파일 열기(&F)';
  SFileAtCursorNotFound = '%s: 파일을 찾지 못했습니다';
  SToggleCase = '대소문자 바꾸기(&C)';
  SEditorNextChange = '다음 변경 줄';
  SEditorPreviousChange = '이전 변경 줄';
  SMessagesNext = '다음 메시지';
  SMessagesPrevious = '이전 메시지';
  SEditorAlignLines = '줄 맞추기';
  SFormCheck = '폼 검사';
  SFormCheckFound = '폼 검사: %s - %d건을 찾았습니다. 오류 목록에서 두 번 누르면 그 자리로 갑니다';
  SFormCheckNone = '폼 검사: %s - 고칠 것이 없습니다';
  SFormFix = '폼 검사 결과 고치기';
  SFormNamingRules = '컴포넌트 이름 규칙';
  SFormRenameComponent = '컴포넌트 이름 바꾸기';
  SEditorGoToUses = 'uses 절로 가기';
  SEditorGoToVar = 'var 절로 가기';
  SEditorCopyStringsText = '문자열 리터럴의 텍스트 복사';
  SEditorPasteAsStrings = '문자열 리터럴로 붙여넣기';
  SEditorPasteJson = 'JSON을 타입으로 붙여넣기';
  SPasteJsonName = '타입 이름:';
  SPasteJsonNone = '클립보드의 글을 JSON으로 읽을 수 없습니다: %s';
  SPasteJsonDone = '%d개 타입을 넣었습니다: %s';
  SEditorShowInDesigner = '디자이너에서 보기';
  SShowInDesignerNone = '커서 위치에 이 폼의 컴포넌트가 없습니다';
  SEditorInsertGuid = 'GUID 넣기';
  SEditorInsertSqlId = 'SQL-ID 넣기';
  SEditorNoSqlHere = '커서 위치에 SQL 문이 없습니다.';
  SProjectDefaultOptions = '기본 옵션';
  SProjectBuildAllConfigurations = '모든 구성 빌드';
  SFileCompare = '디스크 파일과 비교';
  SFileCompareWith = '다른 파일과 비교...';
  SCompareSaved = '%s (저장된 파일)';
  SCompareEditing = '%s (편집 중)';
  SDialogClose = '닫기';
  SFindSkipComments = '주석 제외';
  SFindSkipStrings = '문자열 제외';
  SFindWholeWord = '단어 단위(&W)';
  SFindFollowIgnore = '.gitignore 따르기';
  SFindFolder = '폴더(&D)';
  SFindSubfolders = '하위 폴더 포함(&U)';
  SFindNoFolder = '폴더가 없습니다: %s';
  SFindSummary = '"%s" — %d건, %d개 파일';
  SBrowseButton = '찾아보기';
  SFindEngineFailed = '파일에서 찾기 실패: %s';
  SFindStoppedAt = '결과가 %d건이 되어 찾기를 멈췄습니다';
  SSearchEarlier = '이전 검색 결과';
  SSearchPrevious = '이전 결과';
  SSearchNext = '다음 결과';
  SSearchRerun = '다시 검색';
  SSearchShowEarlier = '이전 검색 결과 보기';
  SExceptionNoticeTitle = '디버거 예외 알림';
  SExceptionNoticeText = '프로젝트 %s 에서 예외 클래스 %s 가 발생했습니다.' + sLineBreak + '메시지: ''%s''';
  SExceptionIgnoreType = '이 예외 타입 무시(&I)';
  SExceptionIgnoreMessage = '이 메시지일 때 무시(&M)';
  SExceptionBreak = '중단(&B)';
  SExceptionContinue = '계속(&C)';
  SExceptionRules = '예외 무시 규칙';
  SReplaceClassMenu = '클래스 바꾸기...';
  SReplaceClassTitle = '컴포넌트 클래스 바꾸기';
  SReplaceClassPrompt = '%s (%s) 의 새 클래스:';
  SReplaceClassDropped = '새 클래스에 없는 속성을 뺐습니다: %s';
  SExtractStringsTitle = '문자열 모두 추출';
  SExtractStringsMenu = '문자열 모두 추출...';
  SExtractStringsPrompt = '리소스 문자열로 옮길 문자열:';
  SExtractStringsNone = '옮길 문자열이 없습니다';
  SProgramLogConnected = '프로그램 로그 연결: %s (%d)';
  SMenuToggleFold = '접기 토글(&G)';
  SMenuFoldUnit = '유닛 접기(&U)';
  SMenuFoldNested = '중첩 루틴 접기(&N)';
  SEventAddComment = '설명 넣기(&M)...';
  SPromptEventComment = '설명';
  SClearAllMessages = '모든 메시지 지우기(&L)';
  SMenuReopenEncoding = '인코딩으로 다시 열기(&W)';
  SReopenModified = '%s: 저장하지 않은 변경이 있어 다시 열지 않았습니다';
  SOptionsCompiling = '컴파일과 실행';
  SOptionsShowBuildProgress = '컴파일 진행 창 보이기';
  SOptionsEnvironment = '환경 변수';
  SOptionsUserOverrides = '사용자 시스템 재정의(&U)';
  SOptionsCodeInsight = '코드 인사이트';
  SOptionsCompletionDelay = '자동 완성 지연(ms)';
  SOptionsAutoParameterHints = '매개변수 힌트 자동으로';
  SProjectCleaned = '지웠습니다: %s';
  SProjectNothingToClean = '지울 것이 없습니다: %s';
  SDesktopLastSession = '마지막 상태';
  SDesktopNone = '<없음>';
  SMarkdownOpenLink = '링크 열기(&O)';
  SMarkdownCopyLink = '링크 주소 복사(&C)';
  SMarkdownShowCode = '코드 보기(&S)';
  SImportDelphiNone = '설치된 델파이 설정을 찾지 못했습니다(HKEY_CURRENT_USER\Software\Embarcadero\BDS).';
  SImportDelphiFrom = '델파이(BDS %s)의 설정에서 가져올 것';
  SImportDelphiEditor = '편집기: 글꼴 %s %d, 탭 간격 %d';
  SImportDelphiDesigner = '폼 디자이너: 격자 %d, 격자 표시 %s, 스냅 선 %s, 비시각 컴포넌트 %s';
  SImportDelphiTheme = '테마: %s, 화면 글꼴 %s %d';
  SImportDelphiTools = '도구 메뉴 항목 %d개';
  SImportDelphiProjects = '최근 프로젝트 %d개';
  SImportDelphiOn = '켬';
  SImportDelphiOff = '끔';
  SImportDelphiDone = '델파이(BDS %s)의 설정을 가져왔습니다.';
  SNotices = '알림';
  SNoticesNone = '알림 없음';
  SNoticesClear = '모두 지우기(&C)';
  SFormatUnsafe = '서식을 적용하지 않았습니다 - 코드가 달라집니다: %s';
  SFormatNotText = '%s: UTF-8 이 아니어서 그대로 둡니다';
  SFormatProjectConfirm = '프로젝트의 소스 %d개를 서식 정리합니다. 열려 있지 않은 파일은 바로 저장됩니다. 계속할까요?';
  SFormatProjectDone = '서식 정리: 바뀜 %d, 그대로 %d, 건너뜀(코드가 달라짐) %d';
  SFormatProfile = '프로필';
  SFormatProfileDefault = '기본';
  SFormatImport = '가져오기(&I)...';
  SFormatExport = '내보내기(&E)...';
  SPanelTerminal = '터미널';
  SPanelProgramRun = '실행';
  SRunPanelEnded = '종료 코드 %d';
  SRunPanelStopped = 'Ctrl+C로 끝남';
  SPanelAssistant = 'AI 도우미';
  SSendToAssistant = 'AI 도우미로 보내기';
  SAssistantCommand = '명령:';
  SAssistantError = '오류';
  SAssistantWarning = '경고';
  SAssistantHint = '힌트';
  SAssistantOfForm = '%s 의 %s';
  SAssistantStopped = '%s 에서 멈춤(debug_locals, debug_callStack)';
  SPanelStructure = '구조';
  SPanelPalette = '도구 팔레트';
  SPanelProfiler = '프로파일러';
  SProfileRoutine = '%s — %.1f%%(표본 %d)';
  SLogNotYet = '%s: 아직 지원하지 않습니다';
  SLogNoMessageToGo = '이동할 메시지가 없습니다';
  SLogNoTargetHere = '갈 곳을 찾지 못했습니다';
  SLogXmlDocNoDeclaration = '설명을 달 선언 위에서 실행하세요';
  SServiceRoutesTab = '서비스 경로';
  SServiceRoutesSource = '소스로 이동';
  SServiceRoutesClient = 'API 클라이언트로 열기';
  SServiceRoutesMethod = '메서드';
  SServiceRoutesPath = '경로';
  SServiceRoutesInput = '입력';
  SServiceRoutesAnswer = '응답';
  SServiceRoutesRoles = '역할';
  SServiceRoutesDescription = '설명';
  SServiceRoutesAnyone = '누구나';
  SServiceRoutesNoClient = 'API 클라이언트가 꺼져 있습니다. 컴포넌트 > 패키지 설치에서 켤 수 있습니다';
  SServiceRoutesNotFound = '%s 을(를) 등록한 곳을 찾지 못했습니다';
  SServiceRoutesNoService = '서비스 프로젝트가 아닙니다(프로젝트 파일에 "server" 가 없습니다)';
  SProjectCleanFailed = '%s 을(를) 지우지 못했습니다: %s';
  SLogRunNoOutput = '빌드는 됐지만 실행할 파일이 없습니다';
  SLogNoExecutionSource = '실행 지점의 소스를 찾을 수 없습니다: %s';
  SFileSetNoName = '워크스페이스에는 이름이 필요합니다';
  SFileSetNoProject = '열린 프로젝트가 없습니다';
  SFileSetUnknown = '그런 워크스페이스가 없습니다: %s';
  SLogFileSetNone = '저장한 워크스페이스가 없습니다';
  SLogFileSetSaved = '워크스페이스 %s: 파일 %d개를 저장했습니다 (저장하지 않은 새 파일은 빼고)';
  SStatusInsert = '삽입';
  SStatusOverwrite = '덮어쓰기';
  SStructureUses = '사용 유닛';
  SStructureTypes = '타입';
  SStructureRoutines = '프로시저';
  SLogRun = '실행: %s';
  SLogRunEnded = '%s 끝남 (종료 코드 %d)';
  SLogRunBusy = '%s 이(가) 아직 실행 중입니다 (Ctrl+F2 로 끝내기)';
  SLogReset = '%s 끝냄';
  SPromptLineNumber = '줄 번호';
  SAskSave = '%s 의 바뀐 내용을 저장할까요?';
  SMenuFile = '파일';
  SMenuOpenFolder = '폴더 열기...';
  SMenuSave = '저장';
  SMenuExit = '끝내기';
  SMenuBuild = '빌드';
  SMenuBuildProject = '프로젝트 빌드';
  SMenuView = '보기';
  SMenuTerminal = '터미널';
  SMenuLanguage = '언어';
  SMenuKorean = '한국어';
  SMenuEnglish = 'English';
  SLogTerminalMissing = '터미널을 열 수 없습니다: lumishell.dll 이 없습니다';
  SElevateDebug = '%s 은(는) 관리자 권한이 필요합니다. 관리자 권한으로 디버그할까요?';
  SElevateAttach = '%s 은(는) 관리자 권한으로 실행 중입니다. 관리자 권한으로 붙일까요?';
  SElevateRun = '%s 은(는) 관리자 권한이 필요합니다. 관리자 권한으로 실행할까요? 프로그램 로그는 받지 못합니다.';
  SElevateSave = '%s 에 쓸 권한이 없습니다. 관리자 권한으로 저장할까요?';
  SElevateRestart = 'lumiStudio 를 관리자 권한으로 다시 시작할까요? 바뀐 파일은 저장합니다.';
  SElevateCancelled = '관리자 권한을 받지 못해 취소했습니다';
  SElevateFailed = '관리자 권한으로 하지 못했습니다: %s';
  SElevateNoDebugger = '관리자 권한의 디버거가 연결되지 않았습니다';
  SShellCaptionAdmin = ' (관리자)';
  SEditorSwapAssignment = '대입 뒤집기';
  SEditorCopyAsHtml = 'HTML 로 복사';
  SFixWarnOff = '이 줄에서 %s 끄기';
  SDesignerCopyNames = '이름 복사';
  SDesignerFindReferences = '코드에서 참조 찾기';
  SDesignerCopyAsCode = '코드로 복사';
  SSurroundTemplate = '템플릿...';
  SProjectPeInfo = 'PE 정보';
  SPeInfoHeader = '%s: 가져오는 DLL %d개, 내보내는 이름 %d개';
  SPeInfoMissing = '  찾지 못함: %s (%d개 이름)';
  SPeInfoModule = '  %s (%d개 이름): %s';
  SProjectArchive = '프로젝트 압축(git 추적 파일)';
  SProjectArchived = '프로젝트를 압축했습니다: %s (파일 %d개)';
  SOptionsExport = '설정 내보내기...';
  SOptionsImport = '설정 가져오기...';
  SOptionsExported = '설정을 내보냈습니다: %s';
  SOptionsImported = '설정을 가져왔습니다: %s';
  SFileSetSave = '워크스페이스 저장...';
  SFileSetOpen = '워크스페이스 열기...';
  SPromptFileSetName = '워크스페이스 이름:';
  SProjectConfigurationsNode = '빌드 구성';
  SProjectPlatformsNode = '대상 플랫폼';
  SProjectPlatformWin64 = 'Windows 64비트';
  SProjectPlatformLinux64 = 'Linux 64비트';
  SFileTypeProject = 'lumiStudio 프로젝트';
  SFileTypeGroup = 'lumiStudio 프로젝트 그룹';
  SFileTypeProgram = '프로그램 소스';
  SFileTypePackage = '패키지 소스';
  SFileTypeUnit = '파스칼 유닛';
  SFileTypeForm = '폼';
  SLogFileAssociationFailed = '파일 연결을 바꾸지 못했습니다.';
  SLanguageEditorNew = '새 언어(&N)...';
  SLanguageEditorCode = '언어 코드:';
  SLanguageEditorName = '언어 이름:';
  SLanguageEditorAllParts = '모든 부분';
  SLanguageEditorMenus = '메뉴';
  SLanguageEditorControls = '컨트롤';
  SLanguageEditorAllTexts = '모두';
  SLanguageEditorUntranslated = '번역 안 됨';
  SLanguageEditorProblems = '문제 있음';
  SLanguageEditorSearch = '검색';
  SLanguageEditorKey = '키';
  SLanguageEditorTranslation = '번역';
  SLanguageEditorProblem = '문제';
  SLanguageEditorProgress = '%d / %d 번역됨(%d%%), 문제 %d개';
  SLanguageEditorImport = '가져오기(&I)...';
  SLanguageEditorExport = '내보내기(&E)...';
  SLanguageEditorSave = '저장(&S)';
  SLanguageEditorApply = '적용(&A)';
  SLanguageEditorImported = '번역 %d개를 가져왔습니다. 문제가 있는 것은 %d개입니다.';
  SLanguageEditorPlaceholders = '서식 지정자가 원문과 다름';
  SLanguageEditorLineBreaks = '줄 바꿈 수가 다름';
  SLanguageEditorSpaces = '앞뒤 공백이 다름';
  SLanguageEditorAccessKey = '액세스 키가 없거나 둘 이상';
  SLanguageEditorAccessKeyTwice = '같은 메뉴에 같은 액세스 키';
  SLanguageEditorUnknownKey = 'IDE에 없는 키';
  SLanguageEditorTerms = '용어집과 다름';

{ an IDE screen text by its name (SWelcomeNew), in the current language; '' when there is none }
function IdeText(const AName: string): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Winapi.Windows, System.Lang;
{$ENDREGION}

const
  IdeStringItems: array[0..1482] of TResStringItem = (
    (Res: @SOutsideReviewRevert; Name: 'SOutsideReviewRevert'),
    (Res: @SOutsideReviewBaseline; Name: 'SOutsideReviewBaseline'),
    (Res: @SRepositoryPlace; Name: 'SRepositoryPlace'),
    (Res: @SRepositoryShipped; Name: 'SRepositoryShipped'),
    (Res: @SRepositoryOwn; Name: 'SRepositoryOwn'),
    (Res: @SRepositoryAdd; Name: 'SRepositoryAdd'),
    (Res: @SRepositoryEdit; Name: 'SRepositoryEdit'),
    (Res: @SRepositoryRemove; Name: 'SRepositoryRemove'),
    (Res: @SRepositoryName; Name: 'SRepositoryName'),
    (Res: @SRepositoryDescription; Name: 'SRepositoryDescription'),
    (Res: @SRepositoryNoUnit; Name: 'SRepositoryNoUnit'),
    (Res: @SRepositoryFormFiles; Name: 'SRepositoryFormFiles'),
    (Res: @SLibraryAdd; Name: 'SLibraryAdd'),
    (Res: @SLibraryRemove; Name: 'SLibraryRemove'),
    (Res: @SLibraryName; Name: 'SLibraryName'),
    (Res: @SLibraryForms; Name: 'SLibraryForms'),
    (Res: @SLibraryMissing; Name: 'SLibraryMissing'),
    (Res: @SStatusBuildOk; Name: 'SStatusBuildOk'),
    (Res: @SStatusBuildFailed; Name: 'SStatusBuildFailed'),
    (Res: @SLanguageEditorNew; Name: 'SLanguageEditorNew'),
    (Res: @SLanguageEditorCode; Name: 'SLanguageEditorCode'),
    (Res: @SLanguageEditorName; Name: 'SLanguageEditorName'),
    (Res: @SLanguageEditorAllParts; Name: 'SLanguageEditorAllParts'),
    (Res: @SLanguageEditorMenus; Name: 'SLanguageEditorMenus'),
    (Res: @SLanguageEditorControls; Name: 'SLanguageEditorControls'),
    (Res: @SLanguageEditorAllTexts; Name: 'SLanguageEditorAllTexts'),
    (Res: @SLanguageEditorUntranslated; Name: 'SLanguageEditorUntranslated'),
    (Res: @SLanguageEditorProblems; Name: 'SLanguageEditorProblems'),
    (Res: @SLanguageEditorSearch; Name: 'SLanguageEditorSearch'),
    (Res: @SLanguageEditorKey; Name: 'SLanguageEditorKey'),
    (Res: @SLanguageEditorTranslation; Name: 'SLanguageEditorTranslation'),
    (Res: @SLanguageEditorProblem; Name: 'SLanguageEditorProblem'),
    (Res: @SLanguageEditorProgress; Name: 'SLanguageEditorProgress'),
    (Res: @SLanguageEditorImport; Name: 'SLanguageEditorImport'),
    (Res: @SLanguageEditorExport; Name: 'SLanguageEditorExport'),
    (Res: @SLanguageEditorSave; Name: 'SLanguageEditorSave'),
    (Res: @SLanguageEditorApply; Name: 'SLanguageEditorApply'),
    (Res: @SLanguageEditorImported; Name: 'SLanguageEditorImported'),
    (Res: @SLanguageEditorPlaceholders; Name: 'SLanguageEditorPlaceholders'),
    (Res: @SLanguageEditorLineBreaks; Name: 'SLanguageEditorLineBreaks'),
    (Res: @SLanguageEditorSpaces; Name: 'SLanguageEditorSpaces'),
    (Res: @SLanguageEditorAccessKey; Name: 'SLanguageEditorAccessKey'),
    (Res: @SLanguageEditorAccessKeyTwice; Name: 'SLanguageEditorAccessKeyTwice'),
    (Res: @SLanguageEditorUnknownKey; Name: 'SLanguageEditorUnknownKey'),
    (Res: @SLanguageEditorTerms; Name: 'SLanguageEditorTerms'),
    (Res: @SScalePercent; Name: 'SScalePercent'),
    (Res: @SNoWordAtCaret; Name: 'SNoWordAtCaret'),
    (Res: @SAskReplaceFiles; Name: 'SAskReplaceFiles'),
    (Res: @SSaveAsOpen; Name: 'SSaveAsOpen'),
    (Res: @SSaveProjectInside; Name: 'SSaveProjectInside'),
    (Res: @SFilterSourceFiles; Name: 'SFilterSourceFiles'),
    (Res: @SFilterProjectFiles; Name: 'SFilterProjectFiles'),
    (Res: @SFilterAllFiles; Name: 'SFilterAllFiles'),
    (Res: @SFileSetReplaceAsk; Name: 'SFileSetReplaceAsk'),
    (Res: @SToolFolder; Name: 'SToolFolder'),
    (Res: @SToolMacros; Name: 'SToolMacros'),
    (Res: @SToolProgramFilter; Name: 'SToolProgramFilter'),
    (Res: @SToolIncomplete; Name: 'SToolIncomplete'),
    (Res: @SToolFailed; Name: 'SToolFailed'),
    (Res: @SRepositoryNameInvalid; Name: 'SRepositoryNameInvalid'),
    (Res: @SRepositoryNameUsed; Name: 'SRepositoryNameUsed'),
    (Res: @SRepositoryReplace; Name: 'SRepositoryReplace'),
    (Res: @SNewAboutDialog; Name: 'SNewAboutDialog'),
    (Res: @SNewDialogCaption; Name: 'SNewDialogCaption'),
    (Res: @SNewDialogUnit; Name: 'SNewDialogUnit'),
    (Res: @SNewDialogTitle; Name: 'SNewDialogTitle'),
    (Res: @SNewDialogNameInvalid; Name: 'SNewDialogNameInvalid'),
    (Res: @SNewDialogNameUsed; Name: 'SNewDialogNameUsed'),
    (Res: @SNewDialogSameNames; Name: 'SNewDialogSameNames'),
    (Res: @SOptionsImportFailed; Name: 'SOptionsImportFailed'),
    (Res: @SImportNoneChosen; Name: 'SImportNoneChosen'),
    (Res: @SUnitNameInvalid; Name: 'SUnitNameInvalid'),
    (Res: @SPackageInstalled; Name: 'SPackageInstalled'),
    (Res: @SPackageInstalledComponents; Name: 'SPackageInstalledComponents'),
    (Res: @SPackageBuildFailed; Name: 'SPackageBuildFailed'),
    (Res: @SPackageRequiresAdded; Name: 'SPackageRequiresAdded'),
    (Res: @SUnitFileMissing; Name: 'SUnitFileMissing'),
    (Res: @STemplateNameInvalid; Name: 'STemplateNameInvalid'),
    (Res: @SEvaluateExpression; Name: 'SEvaluateExpression'),
    (Res: @SEvaluateResult; Name: 'SEvaluateResult'),
    (Res: @SEvaluateNewValue; Name: 'SEvaluateNewValue'),
    (Res: @SEvaluateButton; Name: 'SEvaluateButton'),
    (Res: @SEvaluateModify; Name: 'SEvaluateModify'),
    (Res: @SDebugDetached; Name: 'SDebugDetached'),
    (Res: @SRunNoWsl; Name: 'SRunNoWsl'),
    (Res: @SRunWslFailed; Name: 'SRunWslFailed'),
    (Res: @SDebugNoLinuxDebugger; Name: 'SDebugNoLinuxDebugger'),
    (Res: @SRunNeedsHost; Name: 'SRunNeedsHost'),
    (Res: @SLanguageAddTitle; Name: 'SLanguageAddTitle'),
    (Res: @SLanguageRemoveTitle; Name: 'SLanguageRemoveTitle'),
    (Res: @SLanguageRemoveAsk; Name: 'SLanguageRemoveAsk'),
    (Res: @SRemoveFromProjectAsk; Name: 'SRemoveFromProjectAsk'),
    (Res: @SRemoveFromGroupAsk; Name: 'SRemoveFromGroupAsk'),
    (Res: @SAlreadyInGroup; Name: 'SAlreadyInGroup'),
    (Res: @SLanguageNotAdded; Name: 'SLanguageNotAdded'),
    (Res: @SNotALibrary; Name: 'SNotALibrary'),
    (Res: @SNoLibraryExports; Name: 'SNoLibraryExports'),
    (Res: @SApiPascalUnit; Name: 'SApiPascalUnit'),
    (Res: @SApiCHeader; Name: 'SApiCHeader'),
    (Res: @SApiCSharpClass; Name: 'SApiCSharpClass'),
    (Res: @SNoUnusedUnits; Name: 'SNoUnusedUnits'),
    (Res: @SNoMissingUnits; Name: 'SNoMissingUnits'),
    (Res: @SProjectFileExists; Name: 'SProjectFileExists'),
    (Res: @SProjectFileAdded; Name: 'SProjectFileAdded'),
    (Res: @SRenameConflict; Name: 'SRenameConflict'),
    (Res: @SExtractInterfaceNoCounting; Name: 'SExtractInterfaceNoCounting'),
    (Res: @SRefactorNeedsSelection; Name: 'SRefactorNeedsSelection'),
    (Res: @SRefactorNeedsLiteral; Name: 'SRefactorNeedsLiteral'),
    (Res: @SRefactorNeedsClass; Name: 'SRefactorNeedsClass'),
    (Res: @SRefactorNeedsRoutine; Name: 'SRefactorNeedsRoutine'),
    (Res: @SRefactorNeedsName; Name: 'SRefactorNeedsName'),
    (Res: @SRefactorNotHere; Name: 'SRefactorNotHere'),
    (Res: @SRefactorBadName; Name: 'SRefactorBadName'),
    (Res: @SMoveMemberNeeds; Name: 'SMoveMemberNeeds'),
    (Res: @SMoveMemberUsed; Name: 'SMoveMemberUsed'),
    (Res: @SMoveMemberOverload; Name: 'SMoveMemberOverload'),
    (Res: @SExtractSuperclassStays; Name: 'SExtractSuperclassStays'),
    (Res: @SUnitAlreadyUsed; Name: 'SUnitAlreadyUsed'),
    (Res: @SNoUnitToUse; Name: 'SNoUnitToUse'),
    (Res: @STargetUnitNotFound; Name: 'STargetUnitNotFound'),
    (Res: @SBuildStepCompile; Name: 'SBuildStepCompile'),
    (Res: @SBuildStepLink; Name: 'SBuildStepLink'),
    (Res: @SBuildLinking; Name: 'SBuildLinking'),
    (Res: @SRuntimeModule; Name: 'SRuntimeModule'),
    (Res: @SRuntimeStatus; Name: 'SRuntimeStatus'),
    (Res: @SRuntimeSize; Name: 'SRuntimeSize'),
    (Res: @SRuntimePlace; Name: 'SRuntimePlace'),
    (Res: @SRuntimeNeededBy; Name: 'SRuntimeNeededBy'),
    (Res: @SRuntimeKindNative; Name: 'SRuntimeKindNative'),
    (Res: @SRuntimeFound; Name: 'SRuntimeFound'),
    (Res: @SRuntimeNotFound; Name: 'SRuntimeNotFound'),
    (Res: @SRuntimeOnDemand; Name: 'SRuntimeOnDemand'),
    (Res: @SRuntimeMismatch; Name: 'SRuntimeMismatch'),
    (Res: @SRuntimeSomeWindows; Name: 'SRuntimeSomeWindows'),
    (Res: @SRuntimeShowWindows; Name: 'SRuntimeShowWindows'),
    (Res: @SRuntimeWithPackages; Name: 'SRuntimeWithPackages'),
    (Res: @SRuntimeStatic; Name: 'SRuntimeStatic'),
    (Res: @SRuntimeSummary; Name: 'SRuntimeSummary'),
    (Res: @SInfoSectionProject; Name: 'SInfoSectionProject'),
    (Res: @SInfoSectionSource; Name: 'SInfoSectionSource'),
    (Res: @SInfoSectionProgram; Name: 'SInfoSectionProgram'),
    (Res: @SInfoFolder; Name: 'SInfoFolder'),
    (Res: @SInfoKind; Name: 'SInfoKind'),
    (Res: @SInfoKindGui; Name: 'SInfoKindGui'),
    (Res: @SInfoKindConsole; Name: 'SInfoKindConsole'),
    (Res: @SInfoKindLibrary; Name: 'SInfoKindLibrary'),
    (Res: @SInfoKindPackage; Name: 'SInfoKindPackage'),
    (Res: @SInfoVersion; Name: 'SInfoVersion'),
    (Res: @SInfoConfiguration; Name: 'SInfoConfiguration'),
    (Res: @SInfoForms; Name: 'SInfoForms'),
    (Res: @SInfoNotBuilt; Name: 'SInfoNotBuilt'),
    (Res: @SInfoOutdated; Name: 'SInfoOutdated'),
    (Res: @SInfoMessages; Name: 'SInfoMessages'),
    (Res: @SInfoBuiltAt; Name: 'SInfoBuiltAt'),
    (Res: @SInfoCodeSize; Name: 'SInfoCodeSize'),
    (Res: @SInfoDataSize; Name: 'SInfoDataSize'),
    (Res: @SInfoDebugSize; Name: 'SInfoDebugSize'),
    (Res: @SInfoStackSize; Name: 'SInfoStackSize'),
    (Res: @SInfoPackages; Name: 'SInfoPackages'),
    (Res: @SInfoNoPackages; Name: 'SInfoNoPackages'),
    (Res: @SOptionsSectionAllLanguages; Name: 'SOptionsSectionAllLanguages'),
    (Res: @SOptionsAutoIndent; Name: 'SOptionsAutoIndent'),
    (Res: @SOptionsGroupUndo; Name: 'SOptionsGroupUndo'),
    (Res: @SOptionsUndoAfterSave; Name: 'SOptionsUndoAfterSave'),
    (Res: @SOptionsBracePairs; Name: 'SOptionsBracePairs'),
    (Res: @SOptionsKeepTrailingBlanks; Name: 'SOptionsKeepTrailingBlanks'),
    (Res: @SOptionsShowSpaces; Name: 'SOptionsShowSpaces'),
    (Res: @SOptionsSectionErrorInsight; Name: 'SOptionsSectionErrorInsight'),
    (Res: @SOptionsSectionFont; Name: 'SOptionsSectionFont'),
    (Res: @SOptionsSectionGrid; Name: 'SOptionsSectionGrid'),
    (Res: @SOptionsSectionIdeFont; Name: 'SOptionsSectionIdeFont'),
    (Res: @SOptionsCustomizeUIFont; Name: 'SOptionsCustomizeUIFont'),
    (Res: @SOptionsSectionGeneral; Name: 'SOptionsSectionGeneral'),
    (Res: @SOptionsSectionMessages; Name: 'SOptionsSectionMessages'),
    (Res: @SOptionsSectionVisualizers; Name: 'SOptionsSectionVisualizers'),
    (Res: @SOptionsAddException; Name: 'SOptionsAddException'),
    (Res: @SOptionsRemoveException; Name: 'SOptionsRemoveException'),
    (Res: @SOptionsExceptionType; Name: 'SOptionsExceptionType'),
    (Res: @SOptionsSectionAutosave; Name: 'SOptionsSectionAutosave'),
    (Res: @SOptionsReopenLastProject; Name: 'SOptionsReopenLastProject'),
    (Res: @SOptionsOpenMainForm; Name: 'SOptionsOpenMainForm'),
    (Res: @SOptionsMinimapShade; Name: 'SOptionsMinimapShade'),
    (Res: @SOptionsMinimapMarks; Name: 'SOptionsMinimapMarks'),
    (Res: @SOptionsSectionDesktop; Name: 'SOptionsSectionDesktop'),
    (Res: @SOptionsStartupDesktop; Name: 'SOptionsStartupDesktop'),
    (Res: @SOptionsDebugDesktop; Name: 'SOptionsDebugDesktop'),
    (Res: @SOptionsWelcomeCloseOnNew; Name: 'SOptionsWelcomeCloseOnNew'),
    (Res: @SOptionsSectionCapacity; Name: 'SOptionsSectionCapacity'),
    (Res: @SOptionsRecentProjects; Name: 'SOptionsRecentProjects'),
    (Res: @SOptionsRecentFiles; Name: 'SOptionsRecentFiles'),
    (Res: @SOptionsSectionReopenItems; Name: 'SOptionsSectionReopenItems'),
    (Res: @SOptionsReopenColumnPath; Name: 'SOptionsReopenColumnPath'),
    (Res: @SOptionsReopenColumnKind; Name: 'SOptionsReopenColumnKind'),
    (Res: @SOptionsReopenProject; Name: 'SOptionsReopenProject'),
    (Res: @SOptionsReopenFile; Name: 'SOptionsReopenFile'),
    (Res: @SOptionsReopenDeleteMissing; Name: 'SOptionsReopenDeleteMissing'),
    (Res: @SOptionsReopenClear; Name: 'SOptionsReopenClear'),
    (Res: @SOptionsSectionFileTypes; Name: 'SOptionsSectionFileTypes'),
    (Res: @SOptionsSelectAll; Name: 'SOptionsSelectAll'),
    (Res: @SOptionsDeselectAll; Name: 'SOptionsDeselectAll'),
    (Res: @SAssocColumnName; Name: 'SAssocColumnName'),
    (Res: @SAssocColumnDescription; Name: 'SAssocColumnDescription'),
    (Res: @SAssocOverridden; Name: 'SAssocOverridden'),
    (Res: @SOptionsSectionOptions; Name: 'SOptionsSectionOptions'),
    (Res: @SOptionsInspectorSearch; Name: 'SOptionsInspectorSearch'),
    (Res: @SOptionsInspectorBold; Name: 'SOptionsInspectorBold'),
    (Res: @SShellCaption; Name: 'SShellCaption'),
    (Res: @SModuleFindNone; Name: 'SModuleFindNone'),
    (Res: @SArrangeComponents; Name: 'SArrangeComponents'),
    (Res: @SPanelProject; Name: 'SPanelProject'),
    (Res: @SPanelEditors; Name: 'SPanelEditors'),
    (Res: @SBuildCurrent; Name: 'SBuildCurrent'),
    (Res: @SBuildDone; Name: 'SBuildDone'),
    (Res: @SBuildFailed; Name: 'SBuildFailed'),
    (Res: @SBuildCancelled; Name: 'SBuildCancelled'),
    (Res: @SBuildUnits; Name: 'SBuildUnits'),
    (Res: @SBuildLines; Name: 'SBuildLines'),
    (Res: @SBuildHints; Name: 'SBuildHints'),
    (Res: @SBuildWarnings; Name: 'SBuildWarnings'),
    (Res: @SBuildErrors; Name: 'SBuildErrors'),
    (Res: @SBuildElapsed; Name: 'SBuildElapsed'),
    (Res: @SBuildCloseOnSuccess; Name: 'SBuildCloseOnSuccess'),
    (Res: @SBuildFailedCount; Name: 'SBuildFailedCount'),
    (Res: @SSplashBuild; Name: 'SSplashBuild'),
    (Res: @SSplashStarting; Name: 'SSplashStarting'),
    (Res: @SSplashOptions; Name: 'SSplashOptions'),
    (Res: @SSplashProject; Name: 'SSplashProject'),
    (Res: @SSplashPlugins; Name: 'SSplashPlugins'),
    (Res: @SSplashWindows; Name: 'SSplashWindows'),
    (Res: @SSplashPackage; Name: 'SSplashPackage'),
    (Res: @SSplashRegister; Name: 'SSplashRegister'),
    (Res: @SSplashPalette; Name: 'SSplashPalette'),
    (Res: @SSplashDesktop; Name: 'SSplashDesktop'),
    (Res: @SSplashFile; Name: 'SSplashFile'),
    (Res: @SSplashPlugin; Name: 'SSplashPlugin'),
    (Res: @SSplashServices; Name: 'SSplashServices'),
    (Res: @SSplashFinishing; Name: 'SSplashFinishing'),
    (Res: @SInsightTitle; Name: 'SInsightTitle'),
    (Res: @SInsightCommand; Name: 'SInsightCommand'),
    (Res: @SInsightFile; Name: 'SInsightFile'),
    (Res: @SInsightComponent; Name: 'SInsightComponent'),
    (Res: @SCodeTemplates; Name: 'SCodeTemplates'),
    (Res: @SStatusErrors; Name: 'SStatusErrors'),
    (Res: @SStatusWarnings; Name: 'SStatusWarnings'),
    (Res: @SStatusRunning; Name: 'SStatusRunning'),
    (Res: @SStatusDebugging; Name: 'SStatusDebugging'),
    (Res: @SStatusDebugPaused; Name: 'SStatusDebugPaused'),
    (Res: @SStatusSelected; Name: 'SStatusSelected'),
    (Res: @SStatusSelectedText; Name: 'SStatusSelectedText'),
    (Res: @SStatusSelectedLines; Name: 'SStatusSelectedLines'),
    (Res: @SInsightSetting; Name: 'SInsightSetting'),
    (Res: @SFindDeclaration; Name: 'SFindDeclaration'),
    (Res: @SPeekDefinition; Name: 'SPeekDefinition'),
    (Res: @SInspectWith; Name: 'SInspectWith'),
    (Res: @SInspectExcept; Name: 'SInspectExcept'),
    (Res: @SInspectFinallyExit; Name: 'SInspectFinallyExit'),
    (Res: @SInspectDestroy; Name: 'SInspectDestroy'),
    (Res: @SInspectBoolean; Name: 'SInspectBoolean'),
    (Res: @SInspectEmpty; Name: 'SInspectEmpty'),
    (Res: @SInspectRaiseCast; Name: 'SInspectRaiseCast'),
    (Res: @SInspectSelf; Name: 'SInspectSelf'),
    (Res: @SInspectFormat; Name: 'SInspectFormat'),
    (Res: @SInspectResult; Name: 'SInspectResult'),
    (Res: @SInspectInherited; Name: 'SInspectInherited'),
    (Res: @SInspectLoopCapture; Name: 'SInspectLoopCapture'),
    (Res: @SInspectSameCondition; Name: 'SInspectSameCondition'),
    (Res: @SInspectSameBranches; Name: 'SInspectSameBranches'),
    (Res: @SInspectNotRaised; Name: 'SInspectNotRaised'),
    (Res: @SInspectRaiseAgain; Name: 'SInspectRaiseAgain'),
    (Res: @SInspectUnguarded; Name: 'SInspectUnguarded'),
    (Res: @SInspectFreedUse; Name: 'SInspectFreedUse'),
    (Res: @SInspectUnreachable; Name: 'SInspectUnreachable'),
    (Res: @SInspectJosa; Name: 'SInspectJosa'),
    (Res: @SFilesNewFile; Name: 'SFilesNewFile'),
    (Res: @SFilesNewFolder; Name: 'SFilesNewFolder'),
    (Res: @SFilesRename; Name: 'SFilesRename'),
    (Res: @SFilesDelete; Name: 'SFilesDelete'),
    (Res: @SFilesDeleteAsk; Name: 'SFilesDeleteAsk'),
    (Res: @SFilesExplorer; Name: 'SFilesExplorer'),
    (Res: @SFilesCommandPrompt; Name: 'SFilesCommandPrompt'),
    (Res: @SFilesFindInFolder; Name: 'SFilesFindInFolder'),
    (Res: @SFilesLocate; Name: 'SFilesLocate'),
    (Res: @SGitShowCommit; Name: 'SGitShowCommit'),
    (Res: @SGitCopyHash; Name: 'SGitCopyHash'),
    (Res: @SGitFileHistory; Name: 'SGitFileHistory'),
    (Res: @SGitAllHistory; Name: 'SGitAllHistory'),
    (Res: @SProjectLeakReport; Name: 'SProjectLeakReport'),
    (Res: @SOptionsUIFont; Name: 'SOptionsUIFont'),
    (Res: @SOptionsUIFontSize; Name: 'SOptionsUIFontSize'),
    (Res: @SMetricsUnit; Name: 'SMetricsUnit'),
    (Res: @SMetricsClass; Name: 'SMetricsClass'),
    (Res: @SMetricsRoutine; Name: 'SMetricsRoutine'),
    (Res: @SMetricsOutsideOnly; Name: 'SMetricsOutsideOnly'),
    (Res: @SMetricsExport; Name: 'SMetricsExport'),
    (Res: @SDockBottomFullWidth; Name: 'SDockBottomFullWidth'),
    (Res: @SDockTabs; Name: 'SDockTabs'),
    (Res: @SDockTabsTop; Name: 'SDockTabsTop'),
    (Res: @SDockTabsBottom; Name: 'SDockTabsBottom'),
    (Res: @SDockTabsLeft; Name: 'SDockTabsLeft'),
    (Res: @SDockTabsRight; Name: 'SDockTabsRight'),
    (Res: @SMenuSelection; Name: 'SMenuSelection'),
    (Res: @SSelectNextOccurrence; Name: 'SSelectNextOccurrence'),
    (Res: @SExpandSelection; Name: 'SExpandSelection'),
    (Res: @SShrinkSelection; Name: 'SShrinkSelection'),
    (Res: @SSelectAllOccurrences; Name: 'SSelectAllOccurrences'),
    (Res: @SAddCaretAbove; Name: 'SAddCaretAbove'),
    (Res: @SAddCaretBelow; Name: 'SAddCaretBelow'),
    (Res: @SFilesShow; Name: 'SFilesShow'),
    (Res: @SFilesSourceOnly; Name: 'SFilesSourceOnly'),
    (Res: @SFilesBuildOutput; Name: 'SFilesBuildOutput'),
    (Res: @SFilesHidden; Name: 'SFilesHidden'),
    (Res: @SFilesPin; Name: 'SFilesPin'),
    (Res: @SFilesUnpin; Name: 'SFilesUnpin'),
    (Res: @SFilesFollow; Name: 'SFilesFollow'),
    (Res: @SPackagesInUse; Name: 'SPackagesInUse'),
    (Res: @SPackagesNextStart; Name: 'SPackagesNextStart'),
    (Res: @SPackagesDesign; Name: 'SPackagesDesign'),
    (Res: @SPackagesAdd; Name: 'SPackagesAdd'),
    (Res: @SPackagesRemove; Name: 'SPackagesRemove'),
    (Res: @SPackagesEdit; Name: 'SPackagesEdit'),
    (Res: @SPackagesComponents; Name: 'SPackagesComponents'),
    (Res: @SPackagesComponentsOf; Name: 'SPackagesComponentsOf'),
    (Res: @SPackagesNoSource; Name: 'SPackagesNoSource'),
    (Res: @SLogPackageInstaller; Name: 'SLogPackageInstaller'),
    (Res: @SLogPackageSigned; Name: 'SLogPackageSigned'),
    (Res: @SLogManualMade; Name: 'SLogManualMade'),
    (Res: @SLogManualFailed; Name: 'SLogManualFailed'),
    (Res: @SLogManualChecked; Name: 'SLogManualChecked'),
    (Res: @SOptionsProjectsFolder; Name: 'SOptionsProjectsFolder'),
    (Res: @SOptionsWorkingFolder; Name: 'SOptionsWorkingFolder'),
    (Res: @SNewProjectStyle; Name: 'SNewProjectStyle'),
    (Res: @SStyleApplied; Name: 'SStyleApplied'),
    (Res: @SStyleAppliedOnly; Name: 'SStyleAppliedOnly'),
    (Res: @SNewProjectCaption; Name: 'SNewProjectCaption'),
    (Res: @SOptionsDefaultFolders; Name: 'SOptionsDefaultFolders'),
    (Res: @SOptionsFileAssociationPage; Name: 'SOptionsFileAssociationPage'),
    (Res: @SOptionsDesktopLayout; Name: 'SOptionsDesktopLayout'),
    (Res: @SOptionsWelcomePage; Name: 'SOptionsWelcomePage'),
    (Res: @SOptionsReopenMenu; Name: 'SOptionsReopenMenu'),
    (Res: @SOptionsSelectLeft; Name: 'SOptionsSelectLeft'),
    (Res: @SOptionsSectionCompiling; Name: 'SOptionsSectionCompiling'),
    (Res: @SOptionsSectionRunning; Name: 'SOptionsSectionRunning'),
    (Res: @SOptionsShowCommandLine; Name: 'SOptionsShowCommandLine'),
    (Res: @SOptionsMinimizeOnRun; Name: 'SOptionsMinimizeOnRun'),
    (Res: @SOptionsLinuxDistribution; Name: 'SOptionsLinuxDistribution'),
    (Res: @SOptionsDefaultDistribution; Name: 'SOptionsDefaultDistribution'),
    (Res: @SOptionsSectionSystemVariables; Name: 'SOptionsSectionSystemVariables'),
    (Res: @SOptionsSystemVariables; Name: 'SOptionsSystemVariables'),
    (Res: @SEnvColumnVariable; Name: 'SEnvColumnVariable'),
    (Res: @SEnvColumnValue; Name: 'SEnvColumnValue'),
    (Res: @SEnvAddOverride; Name: 'SEnvAddOverride'),
    (Res: @SEnvNew; Name: 'SEnvNew'),
    (Res: @SEnvEdit; Name: 'SEnvEdit'),
    (Res: @SEnvDelete; Name: 'SEnvDelete'),
    (Res: @SEnvNewTitle; Name: 'SEnvNewTitle'),
    (Res: @SEnvEditTitle; Name: 'SEnvEditTitle'),
    (Res: @SEnvName; Name: 'SEnvName'),
    (Res: @SEnvValue; Name: 'SEnvValue'),
    (Res: @SOptionsCatIde; Name: 'SOptionsCatIde'),
    (Res: @SOptionsCatPascal; Name: 'SOptionsCatPascal'),
    (Res: @SOptionsCatLanguage; Name: 'SOptionsCatLanguage'),
    (Res: @SOptionsCatUserInterface; Name: 'SOptionsCatUserInterface'),
    (Res: @SOptionsCatThirdParty; Name: 'SOptionsCatThirdParty'),
    (Res: @SOptionsSaving; Name: 'SOptionsSaving'),
    (Res: @SOptionsDisplayLanguage; Name: 'SOptionsDisplayLanguage'),
    (Res: @SOptionsDisplay; Name: 'SOptionsDisplay'),
    (Res: @SOptionsSearchHint; Name: 'SOptionsSearchHint'),
    (Res: @SOptionsSave; Name: 'SOptionsSave'),
    (Res: @SOptionsHelp; Name: 'SOptionsHelp'),
    (Res: @STemplateReplaceAsk; Name: 'STemplateReplaceAsk'),
    (Res: @SLogTemplateSaved; Name: 'SLogTemplateSaved'),
    (Res: @SNewProjectKinds; Name: 'SNewProjectKinds'),
    (Res: @SNewProjectUserTemplates; Name: 'SNewProjectUserTemplates'),
    (Res: @SProjectKindVclApp; Name: 'SProjectKindVclApp'),
    (Res: @SProjectKindConsoleApp; Name: 'SProjectKindConsoleApp'),
    (Res: @SProjectKindLibrary; Name: 'SProjectKindLibrary'),
    (Res: @SProjectKindActiveX; Name: 'SProjectKindActiveX'),
    (Res: @SProjectKindPackage; Name: 'SProjectKindPackage'),
    (Res: @SProjectKindTestProject; Name: 'SProjectKindTestProject'),
    (Res: @SNewProjectName; Name: 'SNewProjectName'),
    (Res: @SNewProjectTitle; Name: 'SNewProjectTitle'),
    (Res: @SNewProjectDescription; Name: 'SNewProjectDescription'),
    (Res: @SNewProjectCompany; Name: 'SNewProjectCompany'),
    (Res: @SNewProjectVersion; Name: 'SNewProjectVersion'),
    (Res: @SNewProjectLocation; Name: 'SNewProjectLocation'),
    (Res: @SNewProjectAddToGroup; Name: 'SNewProjectAddToGroup'),
    (Res: @SNewProjectFolder; Name: 'SNewProjectFolder'),
    (Res: @SNewProjectBadName; Name: 'SNewProjectBadName'),
    (Res: @SNewProjectExists; Name: 'SNewProjectExists'),
    (Res: @SProjectDocumentsNode; Name: 'SProjectDocumentsNode'),
    (Res: @SProjectTestScriptsNode; Name: 'SProjectTestScriptsNode'),
    (Res: @SProjectCodeNode; Name: 'SProjectCodeNode'),
    (Res: @SNewItemsPlugins; Name: 'SNewItemsPlugins'),
    (Res: @SNewAboutVclApp; Name: 'SNewAboutVclApp'),
    (Res: @SNewAboutConsoleApp; Name: 'SNewAboutConsoleApp'),
    (Res: @SNewAboutLibrary; Name: 'SNewAboutLibrary'),
    (Res: @SNewAboutActiveX; Name: 'SNewAboutActiveX'),
    (Res: @SNewAboutPackage; Name: 'SNewAboutPackage'),
    (Res: @SNewAboutTestProject; Name: 'SNewAboutTestProject'),
    (Res: @SNewAboutForm; Name: 'SNewAboutForm'),
    (Res: @SNewAboutUnit; Name: 'SNewAboutUnit'),
    (Res: @SNewAboutFrame; Name: 'SNewAboutFrame'),
    (Res: @SNewAboutDataModule; Name: 'SNewAboutDataModule'),
    (Res: @SNewAboutTestCase; Name: 'SNewAboutTestCase'),
    (Res: @SNewDocumentName; Name: 'SNewDocumentName'),
    (Res: @SNewDocumentExists; Name: 'SNewDocumentExists'),
    (Res: @SDocTemplateBlank; Name: 'SDocTemplateBlank'),
    (Res: @SDocTemplateReadme; Name: 'SDocTemplateReadme'),
    (Res: @SDocTemplateChangelog; Name: 'SDocTemplateChangelog'),
    (Res: @SDocTemplateDesign; Name: 'SDocTemplateDesign'),
    (Res: @SPromptFileName; Name: 'SPromptFileName'),
    (Res: @SDeclarationNotFound; Name: 'SDeclarationNotFound'),
    (Res: @SParameterHint; Name: 'SParameterHint'),
    (Res: @SUnitAdded; Name: 'SUnitAdded'),
    (Res: @SRenameNewName; Name: 'SRenameNewName'),
    (Res: @SRenamed; Name: 'SRenamed'),
    (Res: @SToggleDeclaration; Name: 'SToggleDeclaration'),
    (Res: @SCompleteClass; Name: 'SCompleteClass'),
    (Res: @SNavigateBack; Name: 'SNavigateBack'),
    (Res: @SNavigateForward; Name: 'SNavigateForward'),
    (Res: @SRevertToInherited; Name: 'SRevertToInherited'),
    (Res: @SDebugStarted; Name: 'SDebugStarted'),
    (Res: @SDebugStopped; Name: 'SDebugStopped'),
    (Res: @SDebugException; Name: 'SDebugException'),
    (Res: @SDebugStoppedException; Name: 'SDebugStoppedException'),
    (Res: @SDebugPaused; Name: 'SDebugPaused'),
    (Res: @SPromptExpression; Name: 'SPromptExpression'),
    (Res: @SPromptCondition; Name: 'SPromptCondition'),
    (Res: @SGitChanges; Name: 'SGitChanges'),
    (Res: @SGitCommit; Name: 'SGitCommit'),
    (Res: @SGitRefresh; Name: 'SGitRefresh'),
    (Res: @SGitBranches; Name: 'SGitBranches'),
    (Res: @SGitNewBranch; Name: 'SGitNewBranch'),
    (Res: @SGitBranchName; Name: 'SGitBranchName'),
    (Res: @SGitPull; Name: 'SGitPull'),
    (Res: @SGitPush; Name: 'SGitPush'),
    (Res: @SGitCheckAll; Name: 'SGitCheckAll'),
    (Res: @SGitUncheckAll; Name: 'SGitUncheckAll'),
    (Res: @SGitBlame; Name: 'SGitBlame'),
    (Res: @SPanelPositioner; Name: 'SPanelPositioner'),
    (Res: @SRefactorPreview; Name: 'SRefactorPreview'),
    (Res: @SMenuEncoding; Name: 'SMenuEncoding'),
    (Res: @SPromptStyle; Name: 'SPromptStyle'),
    (Res: @SCodeLensReferences; Name: 'SCodeLensReferences'),
    (Res: @SPromptRunParameters; Name: 'SPromptRunParameters'),
    (Res: @SPromptTemplateName; Name: 'SPromptTemplateName'),
    (Res: @SPromptRepositoryTitle; Name: 'SPromptRepositoryTitle'),
    (Res: @SPromptCloneUrl; Name: 'SPromptCloneUrl'),
    (Res: @SCloning; Name: 'SCloning'),
    (Res: @SDiagramClasses; Name: 'SDiagramClasses'),
    (Res: @SDiagramUnits; Name: 'SDiagramUnits'),
    (Res: @SDiagramExpandAll; Name: 'SDiagramExpandAll'),
    (Res: @SDiagramCollapseAll; Name: 'SDiagramCollapseAll'),
    (Res: @SDiagramThisUnit; Name: 'SDiagramThisUnit'),
    (Res: @SDiagramWholeProject; Name: 'SDiagramWholeProject'),
    (Res: @SDiagramProject; Name: 'SDiagramProject'),
    (Res: @SDiagramGroup; Name: 'SDiagramGroup'),
    (Res: @SDiagramFit; Name: 'SDiagramFit'),
    (Res: @SDiagramResetLayout; Name: 'SDiagramResetLayout'),
    (Res: @STabOrderUp; Name: 'STabOrderUp'),
    (Res: @STabOrderDown; Name: 'STabOrderDown'),
    (Res: @STabOrderByPosition; Name: 'STabOrderByPosition'),
    (Res: @SPromptClassName; Name: 'SPromptClassName'),
    (Res: @SPromptPalettePage; Name: 'SPromptPalettePage'),
    (Res: @SPromptLanguageCode; Name: 'SPromptLanguageCode'),
    (Res: @SPromptAncestor; Name: 'SPromptAncestor'),
    (Res: @SImportLibraries; Name: 'SImportLibraries'),
    (Res: @SImportColumnName; Name: 'SImportColumnName'),
    (Res: @SImportColumnVersion; Name: 'SImportColumnVersion'),
    (Res: @SImportColumnFile; Name: 'SImportColumnFile'),
    (Res: @SImportAddLibrary; Name: 'SImportAddLibrary'),
    (Res: @SImportFind; Name: 'SImportFind'),
    (Res: @SPromptUnitFolder; Name: 'SPromptUnitFolder'),
    (Res: @SPromptUnitFile; Name: 'SPromptUnitFile'),
    (Res: @SPromptPackage; Name: 'SPromptPackage'),
    (Res: @SPromptTemplateIcon; Name: 'SPromptTemplateIcon'),
    (Res: @SPackageNone; Name: 'SPackageNone'),
    (Res: @SPackageNew; Name: 'SPackageNew'),
    (Res: @SImportOverwrite; Name: 'SImportOverwrite'),
    (Res: @SImportFailed; Name: 'SImportFailed'),
    (Res: @STypeLibraryFiles; Name: 'STypeLibraryFiles'),
    (Res: @SComponentClassInvalid; Name: 'SComponentClassInvalid'),
    (Res: @SComponentAncestorUnknown; Name: 'SComponentAncestorUnknown'),
    (Res: @SUpdateLatest; Name: 'SUpdateLatest'),
    (Res: @SUpdateHashMismatch; Name: 'SUpdateHashMismatch'),
    (Res: @SUpdateDownloading; Name: 'SUpdateDownloading'),
    (Res: @SUpdateAvailable; Name: 'SUpdateAvailable'),
    (Res: @SUpdateFailed; Name: 'SUpdateFailed'),
    (Res: @SUpdateDownload; Name: 'SUpdateDownload'),
    (Res: @SUpdateRunInstaller; Name: 'SUpdateRunInstaller'),
    (Res: @SUpdateDownloaded; Name: 'SUpdateDownloaded'),
    (Res: @SUpdateTitle; Name: 'SUpdateTitle'),
    (Res: @SUpdateNotes; Name: 'SUpdateNotes'),
    (Res: @SUpdateFullNotes; Name: 'SUpdateFullNotes'),
    (Res: @SUpdateNow; Name: 'SUpdateNow'),
    (Res: @SUpdateOpenPage; Name: 'SUpdateOpenPage'),
    (Res: @SUpdateLater; Name: 'SUpdateLater'),
    (Res: @SGitMessage; Name: 'SGitMessage'),
    (Res: @SGitCommitted; Name: 'SGitCommitted'),
    (Res: @SReloadTitle; Name: 'SReloadTitle'),
    (Res: @SReloadNotice; Name: 'SReloadNotice'),
    (Res: @SReloadLeftAlone; Name: 'SReloadLeftAlone'),
    (Res: @SReloadAndMore; Name: 'SReloadAndMore'),
    (Res: @SReloadNoticeOff; Name: 'SReloadNoticeOff'),
    (Res: @SOptionsSectionOutside; Name: 'SOptionsSectionOutside'),
    (Res: @SOptionsNotifyReloads; Name: 'SOptionsNotifyReloads'),
    (Res: @SAskOverwriteChanged; Name: 'SAskOverwriteChanged'),
    (Res: @SGitConflictLeft; Name: 'SGitConflictLeft'),
    (Res: @SGitStagedInPart; Name: 'SGitStagedInPart'),
    (Res: @SOutsideTitle; Name: 'SOutsideTitle'),
    (Res: @SOutsideWorks; Name: 'SOutsideWorks'),
    (Res: @SOutsideRights; Name: 'SOutsideRights'),
    (Res: @SOutsideAskChoice; Name: 'SOutsideAskChoice'),
    (Res: @SOutsideAllowChoice; Name: 'SOutsideAllowChoice'),
    (Res: @SOutsideQuestion; Name: 'SOutsideQuestion'),
    (Res: @SOutsideCommit; Name: 'SOutsideCommit'),
    (Res: @SOutsideSwitch; Name: 'SOutsideSwitch'),
    (Res: @SOutsideTool; Name: 'SOutsideTool'),
    (Res: @SOutsideInstall; Name: 'SOutsideInstall'),
    (Res: @SOutsideDelete; Name: 'SOutsideDelete'),
    (Res: @SLogOutsideAllowed; Name: 'SLogOutsideAllowed'),
    (Res: @SLogOutsideRefused; Name: 'SLogOutsideRefused'),
    (Res: @SOptionsShowNonVisual; Name: 'SOptionsShowNonVisual'),
    (Res: @SOptionsLinkMode; Name: 'SOptionsLinkMode'),
    (Res: @SLinkModeNone; Name: 'SLinkModeNone'),
    (Res: @SLinkHintDatabase; Name: 'SLinkHintDatabase'),
    (Res: @SLinkHintDataSet; Name: 'SLinkHintDataSet'),
    (Res: @SLinkHintMaster; Name: 'SLinkHintMaster'),
    (Res: @SLinkModeAlways; Name: 'SLinkModeAlways'),
    (Res: @SLinkModeSelected; Name: 'SLinkModeSelected'),
    (Res: @SOptionsDesignStyleSheet; Name: 'SOptionsDesignStyleSheet'),
    (Res: @SOptionsEditor; Name: 'SOptionsEditor'),
    (Res: @SOptionsEditorFont; Name: 'SOptionsEditorFont'),
    (Res: @SOptionsEditorFontSize; Name: 'SOptionsEditorFontSize'),
    (Res: @SOptionsTabWidth; Name: 'SOptionsTabWidth'),
    (Res: @SOptionsAutoCompletion; Name: 'SOptionsAutoCompletion'),
    (Res: @SOptionsFadeUnused; Name: 'SOptionsFadeUnused'),
    (Res: @SOptionsInspections; Name: 'SOptionsInspections'),
    (Res: @SFixRemoveUnit; Name: 'SFixRemoveUnit'),
    (Res: @SFixRemoveAllUnits; Name: 'SFixRemoveAllUnits'),
    (Res: @SFixRemoveDeclaration; Name: 'SFixRemoveDeclaration'),
    (Res: @SFixBoolean; Name: 'SFixBoolean'),
    (Res: @SFixFree; Name: 'SFixFree'),
    (Res: @SFixCreate; Name: 'SFixCreate'),
    (Res: @SFixRemoveStatement; Name: 'SFixRemoveStatement'),
    (Res: @SFixInsert; Name: 'SFixInsert'),
    (Res: @SFixSimilarName; Name: 'SFixSimilarName'),
    (Res: @SRefactorings; Name: 'SRefactorings'),
    (Res: @SRefactorApply; Name: 'SRefactorApply'),
    (Res: @SRefactorDiscard; Name: 'SRefactorDiscard'),
    (Res: @SRefactorApplied; Name: 'SRefactorApplied'),
    (Res: @SOptionsFormatter; Name: 'SOptionsFormatter'),
    (Res: @SOptionsDebugger; Name: 'SOptionsDebugger'),
    (Res: @SOptionsNotifyExceptions; Name: 'SOptionsNotifyExceptions'),
    (Res: @SOptionsIgnoredExceptions; Name: 'SOptionsIgnoredExceptions'),
    (Res: @SDebugLanguageException; Name: 'SDebugLanguageException'),
    (Res: @SDebugExceptionIgnored; Name: 'SDebugExceptionIgnored'),
    (Res: @SFormatIndent; Name: 'SFormatIndent'),
    (Res: @SFormatBlankLines; Name: 'SFormatBlankLines'),
    (Res: @SFormatCommaSpace; Name: 'SFormatCommaSpace'),
    (Res: @SFormatAssignSpace; Name: 'SFormatAssignSpace'),
    (Res: @SFormatKeywords; Name: 'SFormatKeywords'),
    (Res: @SFormatKeywordsAsIs; Name: 'SFormatKeywordsAsIs'),
    (Res: @SFormatKeywordsLower; Name: 'SFormatKeywordsLower'),
    (Res: @SFormatKeywordsUpper; Name: 'SFormatKeywordsUpper'),
    (Res: @SFormatOnSave; Name: 'SFormatOnSave'),
    (Res: @SFormatPreview; Name: 'SFormatPreview'),
    (Res: @SHierarchyCallers; Name: 'SHierarchyCallers'),
    (Res: @SHierarchyCallees; Name: 'SHierarchyCallees'),
    (Res: @SXmlDocReturns; Name: 'SXmlDocReturns'),
    (Res: @SXmlDocRemarks; Name: 'SXmlDocRemarks'),
    (Res: @SXmlDocParameters; Name: 'SXmlDocParameters'),
    (Res: @SOverridesMethod; Name: 'SOverridesMethod'),
    (Res: @SOverriddenIn; Name: 'SOverriddenIn'),
    (Res: @SImplementsMethod; Name: 'SImplementsMethod'),
    (Res: @SImplementedIn; Name: 'SImplementedIn'),
    (Res: @SInterfaceGaps; Name: 'SInterfaceGaps'),
    (Res: @SInterfaceMemberDifferent; Name: 'SInterfaceMemberDifferent'),
    (Res: @SInterfaceImplementersBehind; Name: 'SInterfaceImplementersBehind'),
    (Res: @SFixImplementInterface; Name: 'SFixImplementInterface'),
    (Res: @SFixImplementInterfaceProperties; Name: 'SFixImplementInterfaceProperties'),
    (Res: @SFixUpdateImplementers; Name: 'SFixUpdateImplementers'),
    (Res: @SPromptInterfaceName; Name: 'SPromptInterfaceName'),
    (Res: @SOptionsTheme; Name: 'SOptionsTheme'),
    (Res: @SHideNonVisual; Name: 'SHideNonVisual'),
    (Res: @SPromptMethodName; Name: 'SPromptMethodName'),
    (Res: @SExtractMethodExit; Name: 'SExtractMethodExit'),
    (Res: @SPromptResourceName; Name: 'SPromptResourceName'),
    (Res: @SPromptConstantName; Name: 'SPromptConstantName'),
    (Res: @SPromptUnitName; Name: 'SPromptUnitName'),
    (Res: @SPromptVariableName; Name: 'SPromptVariableName'),
    (Res: @SSafeDeleteUsed; Name: 'SSafeDeleteUsed'),
    (Res: @SSafeDeleted; Name: 'SSafeDeleted'),
    (Res: @SIntroduceFieldNoType; Name: 'SIntroduceFieldNoType'),
    (Res: @SMoveMemberOverride; Name: 'SMoveMemberOverride'),
    (Res: @SMoveMemberNoTarget; Name: 'SMoveMemberNoTarget'),
    (Res: @SPromptParameters; Name: 'SPromptParameters'),
    (Res: @SChangeParamsNoDefault; Name: 'SChangeParamsNoDefault'),
    (Res: @SPromptTargetUnit; Name: 'SPromptTargetUnit'),
    (Res: @SMoveRoutineElsewhere; Name: 'SMoveRoutineElsewhere'),
    (Res: @SPromptDesktopName; Name: 'SPromptDesktopName'),
    (Res: @SPaletteSortPalette; Name: 'SPaletteSortPalette'),
    (Res: @SPaletteSortName; Name: 'SPaletteSortName'),
    (Res: @SPaletteSortRecent; Name: 'SPaletteSortRecent'),
    (Res: @SPaletteSortMostUsed; Name: 'SPaletteSortMostUsed'),
    (Res: @SDuplicateLine; Name: 'SDuplicateLine'),
    (Res: @SSurroundWith; Name: 'SSurroundWith'),
    (Res: @SMacroRecord; Name: 'SMacroRecord'),
    (Res: @SMacroPlay; Name: 'SMacroPlay'),
    (Res: @SMacroLibraryPlay; Name: 'SMacroLibraryPlay'),
    (Res: @SMacroLibraryRepeat; Name: 'SMacroLibraryRepeat'),
    (Res: @SMacroLibrarySave; Name: 'SMacroLibrarySave'),
    (Res: @SMacroLibraryRename; Name: 'SMacroLibraryRename'),
    (Res: @SMacroLibraryMoveUp; Name: 'SMacroLibraryMoveUp'),
    (Res: @SMacroLibraryMoveDown; Name: 'SMacroLibraryMoveDown'),
    (Res: @SMacroLibraryImport; Name: 'SMacroLibraryImport'),
    (Res: @SMacroLibraryExport; Name: 'SMacroLibraryExport'),
    (Res: @SPromptMacroName; Name: 'SPromptMacroName'),
    (Res: @SPromptMacroCount; Name: 'SPromptMacroCount'),
    (Res: @SPackageEditorAddUnit; Name: 'SPackageEditorAddUnit'),
    (Res: @SPackageEditorAddRequires; Name: 'SPackageEditorAddRequires'),
    (Res: @SPackageEditorNone; Name: 'SPackageEditorNone'),
    (Res: @SQuickFix; Name: 'SQuickFix'),
    (Res: @SQuickFixUses; Name: 'SQuickFixUses'),
    (Res: @SPanelErrorCounts; Name: 'SPanelErrorCounts'),
    (Res: @SToolTitle; Name: 'SToolTitle'),
    (Res: @SToolProgram; Name: 'SToolProgram'),
    (Res: @SToolParameters; Name: 'SToolParameters'),
    (Res: @SToolAdd; Name: 'SToolAdd'),
    (Res: @SToolRemove; Name: 'SToolRemove'),
    (Res: @SViewCode; Name: 'SViewCode'),
    (Res: @SViewDesign; Name: 'SViewDesign'),
    (Res: @SViewModel; Name: 'SViewModel'),
    (Res: @SViewSource; Name: 'SViewSource'),
    (Res: @SViewPreview; Name: 'SViewPreview'),
    (Res: @SFlowVariable; Name: 'SFlowVariable'),
    (Res: @SFlowNone; Name: 'SFlowNone'),
    (Res: @SFlowShowData; Name: 'SFlowShowData'),
    (Res: @SFlowNoRoutine; Name: 'SFlowNoRoutine'),
    (Res: @SDockLeft; Name: 'SDockLeft'),
    (Res: @SDockRight; Name: 'SDockRight'),
    (Res: @SDockBottom; Name: 'SDockBottom'),
    (Res: @SDockFloat; Name: 'SDockFloat'),
    (Res: @SDockAutoHide; Name: 'SDockAutoHide'),
    (Res: @SDocking; Name: 'SDocking'),
    (Res: @SPaletteSort; Name: 'SPaletteSort'),
    (Res: @SVerbLoadPicture; Name: 'SVerbLoadPicture'),
    (Res: @SQuickEdit; Name: 'SQuickEdit'),
    (Res: @SMenuBarAddChild; Name: 'SMenuBarAddChild'),
    (Res: @SMenuBarAddSeparator; Name: 'SMenuBarAddSeparator'),
    (Res: @SMenuBarTemplateOpen; Name: 'SMenuBarTemplateOpen'),
    (Res: @SMenuBarTemplateSave; Name: 'SMenuBarTemplateSave'),
    (Res: @SMenuBarTemplateFilter; Name: 'SMenuBarTemplateFilter'),
    (Res: @SMenuBarTemplateInvalid; Name: 'SMenuBarTemplateInvalid'),
    (Res: @SMenuBarNewItem; Name: 'SMenuBarNewItem'),
    (Res: @SVerbMenuDesigner; Name: 'SVerbMenuDesigner'),
    (Res: @SVerbActionListEditor; Name: 'SVerbActionListEditor'),
    (Res: @SColumnName; Name: 'SColumnName'),
    (Res: @SColumnCaption; Name: 'SColumnCaption'),
    (Res: @SColumnShortCut; Name: 'SColumnShortCut'),
    (Res: @SColumnType; Name: 'SColumnType'),
    (Res: @SColumnKind; Name: 'SColumnKind'),
    (Res: @SColumnFile; Name: 'SColumnFile'),
    (Res: @SAlignBarLefts; Name: 'SAlignBarLefts'),
    (Res: @SAlignBarCenters; Name: 'SAlignBarCenters'),
    (Res: @SAlignBarCenterAcross; Name: 'SAlignBarCenterAcross'),
    (Res: @SAlignBarSpaceAcross; Name: 'SAlignBarSpaceAcross'),
    (Res: @SImportFigma; Name: 'SImportFigma'),
    (Res: @SImportFigmaNothing; Name: 'SImportFigmaNothing'),
    (Res: @SExportFigma; Name: 'SExportFigma'),
    (Res: @SExportFigmaDone; Name: 'SExportFigmaDone'),
    (Res: @SLayoutAcrossMore; Name: 'SLayoutAcrossMore'),
    (Res: @SLayoutAcrossLess; Name: 'SLayoutAcrossLess'),
    (Res: @SLayoutAcrossNone; Name: 'SLayoutAcrossNone'),
    (Res: @SLayoutDownMore; Name: 'SLayoutDownMore'),
    (Res: @SLayoutDownLess; Name: 'SLayoutDownLess'),
    (Res: @SLayoutDownNone; Name: 'SLayoutDownNone'),
    (Res: @SLayoutSameWidth; Name: 'SLayoutSameWidth'),
    (Res: @SLayoutSameHeight; Name: 'SLayoutSameHeight'),
    (Res: @SLayoutSameClass; Name: 'SLayoutSameClass'),
    (Res: @SLayoutSiblings; Name: 'SLayoutSiblings'),
    (Res: @SLayoutChildren; Name: 'SLayoutChildren'),
    (Res: @SLayoutAttachLabels; Name: 'SLayoutAttachLabels'),
    (Res: @SLayoutTabOrder; Name: 'SLayoutTabOrder'),
    (Res: @SLayoutWrapPanel; Name: 'SLayoutWrapPanel'),
    (Res: @SLayoutWrapGroupBox; Name: 'SLayoutWrapGroupBox'),
    (Res: @SLayoutFit; Name: 'SLayoutFit'),
    (Res: @SLayoutCopyBounds; Name: 'SLayoutCopyBounds'),
    (Res: @SLayoutPasteSize; Name: 'SLayoutPasteSize'),
    (Res: @SLayoutPastePosition; Name: 'SLayoutPastePosition'),
    (Res: @SLayoutAnchorAcross; Name: 'SLayoutAnchorAcross'),
    (Res: @SLayoutAnchorBoth; Name: 'SLayoutAnchorBoth'),
    (Res: @SLayoutAnchorRight; Name: 'SLayoutAnchorRight'),
    (Res: @SLayoutAnchorBottom; Name: 'SLayoutAnchorBottom'),
    (Res: @SLayoutAnchorReset; Name: 'SLayoutAnchorReset'),
    (Res: @SLayoutMenuSpacing; Name: 'SLayoutMenuSpacing'),
    (Res: @SLayoutMenuSelect; Name: 'SLayoutMenuSelect'),
    (Res: @SLayoutMenuAnchor; Name: 'SLayoutMenuAnchor'),
    (Res: @SLayoutMenuArrange; Name: 'SLayoutMenuArrange'),
    (Res: @SAlignBarRights; Name: 'SAlignBarRights'),
    (Res: @SAlignBarTops; Name: 'SAlignBarTops'),
    (Res: @SAlignBarMiddles; Name: 'SAlignBarMiddles'),
    (Res: @SAlignBarCenterDown; Name: 'SAlignBarCenterDown'),
    (Res: @SAlignBarSpaceDown; Name: 'SAlignBarSpaceDown'),
    (Res: @SAlignBarBottoms; Name: 'SAlignBarBottoms'),
    (Res: @SProjectDefines; Name: 'SProjectDefines'),
    (Res: @SProjectOptimize; Name: 'SProjectOptimize'),
    (Res: @SProjectDebugInfo; Name: 'SProjectDebugInfo'),
    (Res: @SInfoUnits; Name: 'SInfoUnits'),
    (Res: @SInfoLines; Name: 'SInfoLines'),
    (Res: @SInfoState; Name: 'SInfoState'),
    (Res: @SInfoFileSize; Name: 'SInfoFileSize'),
    (Res: @SInfoOutput; Name: 'SInfoOutput'),
    (Res: @SInfoSucceeded; Name: 'SInfoSucceeded'),
    (Res: @SInfoFailed; Name: 'SInfoFailed'),
    (Res: @SBuildCompiling; Name: 'SBuildCompiling'),
    (Res: @SBuildProject; Name: 'SBuildProject'),
    (Res: @SFindRegex; Name: 'SFindRegex'),
    (Res: @SFindReplaceWith; Name: 'SFindReplaceWith'),
    (Res: @SProjectMain; Name: 'SProjectMain'),
    (Res: @SProjectPaths; Name: 'SProjectPaths'),
    (Res: @SProjectScopes; Name: 'SProjectScopes'),
    (Res: @SOptionsDesigner; Name: 'SOptionsDesigner'),
    (Res: @SOptionsLanguage; Name: 'SOptionsLanguage'),
    (Res: @SOptionsGridSize; Name: 'SOptionsGridSize'),
    (Res: @SOptionsShowGrid; Name: 'SOptionsShowGrid'),
    (Res: @SOptionsShowDesignNavigator; Name: 'SOptionsShowDesignNavigator'),
    (Res: @SOptionsSnapLines; Name: 'SOptionsSnapLines'),
    (Res: @SFindText; Name: 'SFindText'),
    (Res: @SFindMask; Name: 'SFindMask'),
    (Res: @SFindCase; Name: 'SFindCase'),
    (Res: @SPanelSearchResults; Name: 'SPanelSearchResults'),
    (Res: @SViewAsText; Name: 'SViewAsText'),
    (Res: @SMenuControl; Name: 'SMenuControl'),
    (Res: @SMenuPosition; Name: 'SMenuPosition'),
    (Res: @SMenuGoTo; Name: 'SMenuGoTo'),
    (Res: @SMenuSurround; Name: 'SMenuSurround'),
    (Res: @SMenuViewSource; Name: 'SMenuViewSource'),
    (Res: @SMenuCopyItem; Name: 'SMenuCopyItem'),
    (Res: @SStringsVisualizer; Name: 'SStringsVisualizer'),
    (Res: @SMenuCopyAll; Name: 'SMenuCopyAll'),
    (Res: @SMenuClearList; Name: 'SMenuClearList'),
    (Res: @SMenuOpenItem; Name: 'SMenuOpenItem'),
    (Res: @SMenuOpenInFolder; Name: 'SMenuOpenInFolder'),
    (Res: @SMenuCopyPath; Name: 'SMenuCopyPath'),
    (Res: @SMenuArrange; Name: 'SMenuArrange'),
    (Res: @SMenuByCategory; Name: 'SMenuByCategory'),
    (Res: @SMenuByName; Name: 'SMenuByName'),
    (Res: @SMenuExpand; Name: 'SMenuExpand'),
    (Res: @SMenuCollapse; Name: 'SMenuCollapse'),
    (Res: @SMenuEditWatch; Name: 'SMenuEditWatch'),
    (Res: @SMenuDeleteItem; Name: 'SMenuDeleteItem'),
    (Res: @SMenuDeleteAll; Name: 'SMenuDeleteAll'),
    (Res: @SMenuItemProperties; Name: 'SMenuItemProperties'),
    (Res: @SMenuAddToForm; Name: 'SMenuAddToForm'),
    (Res: @SMenuPages; Name: 'SMenuPages'),
    (Res: @SMenuToggleBookmarks; Name: 'SMenuToggleBookmarks'),
    (Res: @SMenuGotoBookmarks; Name: 'SMenuGotoBookmarks'),
    (Res: @SMenuBookmarkN; Name: 'SMenuBookmarkN'),
    (Res: @SMenuFolding; Name: 'SMenuFolding'),
    (Res: @SMenuFoldAll; Name: 'SMenuFoldAll'),
    (Res: @SMenuUnfoldAll; Name: 'SMenuUnfoldAll'),
    (Res: @SMenuFoldCurrent; Name: 'SMenuFoldCurrent'),
    (Res: @SMenuUnfoldCurrent; Name: 'SMenuUnfoldCurrent'),
    (Res: @SMenuFoldMethods; Name: 'SMenuFoldMethods'),
    (Res: @SMenuFoldTypes; Name: 'SMenuFoldTypes'),
    (Res: @SMenuFoldRegions; Name: 'SMenuFoldRegions'),
    (Res: @SEditJoinLines; Name: 'SEditJoinLines'),
    (Res: @SEditSortLines; Name: 'SEditSortLines'),
    (Res: @STestsRunAll; Name: 'STestsRunAll'),
    (Res: @SNewTestProject; Name: 'SNewTestProject'),
    (Res: @SNewTestCase; Name: 'SNewTestCase'),
    (Res: @SLeaksFound; Name: 'SLeaksFound'),
    (Res: @SLeakGroup; Name: 'SLeakGroup'),
    (Res: @SLeakBlock; Name: 'SLeakBlock'),
    (Res: @STestsRunFailed; Name: 'STestsRunFailed'),
    (Res: @STestsRunSelected; Name: 'STestsRunSelected'),
    (Res: @STestsDebugSelected; Name: 'STestsDebugSelected'),
    (Res: @STestsCoverage; Name: 'STestsCoverage'),
    (Res: @STestsCoverageClear; Name: 'STestsCoverageClear'),
    (Res: @SCoverageFile; Name: 'SCoverageFile'),
    (Res: @STestsRefresh; Name: 'STestsRefresh'),
    (Res: @STestPassed; Name: 'STestPassed'),
    (Res: @STestFailed; Name: 'STestFailed'),
    (Res: @STestError; Name: 'STestError'),
    (Res: @STestIgnored; Name: 'STestIgnored'),
    (Res: @STestsSummary; Name: 'STestsSummary'),
    (Res: @STestsNoProject; Name: 'STestsNoProject'),
    (Res: @STestNotWritten; Name: 'STestNotWritten'),
    (Res: @STestExpectedActual; Name: 'STestExpectedActual'),
    (Res: @STestExpected; Name: 'STestExpected'),
    (Res: @STestActual; Name: 'STestActual'),
    (Res: @STestCompare; Name: 'STestCompare'),
    (Res: @STestRun; Name: 'STestRun'),
    (Res: @STestDebug; Name: 'STestDebug'),
    (Res: @STestSetExpected; Name: 'STestSetExpected'),
    (Res: @STestsStop; Name: 'STestsStop'),
    (Res: @STestsFailedOnly; Name: 'STestsFailedOnly'),
    (Res: @STestsSlowest; Name: 'STestsSlowest'),
    (Res: @STestsRunOnSave; Name: 'STestsRunOnSave'),
    (Res: @STestsBuildFailed; Name: 'STestsBuildFailed'),
    (Res: @STestNothingToTest; Name: 'STestNothingToTest'),
    (Res: @SFixRegisterTests; Name: 'SFixRegisterTests'),
    (Res: @SMenuAddToDo; Name: 'SMenuAddToDo'),
    (Res: @SMenuEditItem; Name: 'SMenuEditItem'),
    (Res: @SPromptToDo; Name: 'SPromptToDo'),
    (Res: @SMenuShowDiff; Name: 'SMenuShowDiff'),
    (Res: @SMenuPaste; Name: 'SMenuPaste'),
    (Res: @SMenuBreakEnabled; Name: 'SMenuBreakEnabled'),
    (Res: @SMenuEnableAll; Name: 'SMenuEnableAll'),
    (Res: @SMenuDisableAll; Name: 'SMenuDisableAll'),
    (Res: @SMenuViewCategories; Name: 'SMenuViewCategories'),
    (Res: @SMenuShowAll; Name: 'SMenuShowAll'),
    (Res: @SMenuShowNone; Name: 'SMenuShowNone'),
    (Res: @SMenuJumpToCategory; Name: 'SMenuJumpToCategory'),
    (Res: @SMenuAddFavorite; Name: 'SMenuAddFavorite'),
    (Res: @SMenuRemoveFavorite; Name: 'SMenuRemoveFavorite'),
    (Res: @SMenuSaveList; Name: 'SMenuSaveList'),
    (Res: @SPaletteArrow; Name: 'SPaletteArrow'),
    (Res: @SMenuConfigurePalette; Name: 'SMenuConfigurePalette'),
    (Res: @SDialogOk; Name: 'SDialogOk'),
    (Res: @SDialogCancel; Name: 'SDialogCancel'),
    (Res: @SAlignAcross; Name: 'SAlignAcross'),
    (Res: @SAlignDown; Name: 'SAlignDown'),
    (Res: @SNoChange; Name: 'SNoChange'),
    (Res: @SAlignLefts; Name: 'SAlignLefts'),
    (Res: @SAlignCenters; Name: 'SAlignCenters'),
    (Res: @SAlignRights; Name: 'SAlignRights'),
    (Res: @SAlignTops; Name: 'SAlignTops'),
    (Res: @SAlignBottoms; Name: 'SAlignBottoms'),
    (Res: @SSpaceEqually; Name: 'SSpaceEqually'),
    (Res: @SCenterInWindow; Name: 'SCenterInWindow'),
    (Res: @SSizeWidth; Name: 'SSizeWidth'),
    (Res: @SSizeHeight; Name: 'SSizeHeight'),
    (Res: @SShrinkToSmallest; Name: 'SShrinkToSmallest'),
    (Res: @SGrowToLargest; Name: 'SGrowToLargest'),
    (Res: @SSizeValue; Name: 'SSizeValue'),
    (Res: @SWelcomeTab; Name: 'SWelcomeTab'),
    (Res: @SWelcomeNew; Name: 'SWelcomeNew'),
    (Res: @SWelcomeOpen; Name: 'SWelcomeOpen'),
    (Res: @SWelcomeRecent; Name: 'SWelcomeRecent'),
    (Res: @SPanelInspector; Name: 'SPanelInspector'),
    (Res: @SOutputTime; Name: 'SOutputTime'),
    (Res: @SOutputType; Name: 'SOutputType'),
    (Res: @SOutputMessage; Name: 'SOutputMessage'),
    (Res: @SOutputPlace; Name: 'SOutputPlace'),
    (Res: @SOutputInfo; Name: 'SOutputInfo'),
    (Res: @SOutputWarning; Name: 'SOutputWarning'),
    (Res: @SOutputError; Name: 'SOutputError'),
    (Res: @SOutputClearAll; Name: 'SOutputClearAll'),
    (Res: @SPanelOutput; Name: 'SPanelOutput'),
    (Res: @SPanelErrors; Name: 'SPanelErrors'),
    (Res: @SLogFolder; Name: 'SLogFolder'),
    (Res: @SLogOpen; Name: 'SLogOpen'),
    (Res: @SLogSave; Name: 'SLogSave'),
    (Res: @SLogFormReloaded; Name: 'SLogFormReloaded'),
    (Res: @SFormOpenedAsText; Name: 'SFormOpenedAsText'),
    (Res: @SLogFormChangedOutside; Name: 'SLogFormChangedOutside'),
    (Res: @SLogBuild; Name: 'SLogBuild'),
    (Res: @SLogBuildOk; Name: 'SLogBuildOk'),
    (Res: @SLogBuildFailed; Name: 'SLogBuildFailed'),
    (Res: @SLogBuildUnreadable; Name: 'SLogBuildUnreadable'),
    (Res: @SLogLanguage; Name: 'SLogLanguage'),
    (Res: @STitleSearch; Name: 'STitleSearch'),
    (Res: @SOptionsInspector; Name: 'SOptionsInspector'),
    (Res: @SOptionsInspectorInstances; Name: 'SOptionsInspectorInstances'),
    (Res: @SOptionsInspectorStatusBar; Name: 'SOptionsInspectorStatusBar'),
    (Res: @SOptionsInspectorGridLines; Name: 'SOptionsInspectorGridLines'),
    (Res: @SOptionsInspectorGutter; Name: 'SOptionsInspectorGutter'),
    (Res: @SOptionsInspectorHints; Name: 'SOptionsInspectorHints'),
    (Res: @SOptionsAutoRecover; Name: 'SOptionsAutoRecover'),
    (Res: @SOptionsAutoRecoverEnabled; Name: 'SOptionsAutoRecoverEnabled'),
    (Res: @SOptionsAutoRecoverMinutes; Name: 'SOptionsAutoRecoverMinutes'),
    (Res: @SAskRecover; Name: 'SAskRecover'),
    (Res: @SLogRecovered; Name: 'SLogRecovered'),
    (Res: @SOptionsEditorDisplay; Name: 'SOptionsEditorDisplay'),
    (Res: @SOptionsTabsToSpaces; Name: 'SOptionsTabsToSpaces'),
    (Res: @SOptionsSmartTabs; Name: 'SOptionsSmartTabs'),
    (Res: @SOptionsPastEndOfLine; Name: 'SOptionsPastEndOfLine'),
    (Res: @SOptionsRightMargin; Name: 'SOptionsRightMargin'),
    (Res: @SOptionsRightMarginColumn; Name: 'SOptionsRightMarginColumn'),
    (Res: @SOptionsActiveLine; Name: 'SOptionsActiveLine'),
    (Res: @SOptionsKeyMappings; Name: 'SOptionsKeyMappings'),
    (Res: @SOptionsIdeEnvironment; Name: 'SOptionsIdeEnvironment'),
    (Res: @SOptionsWelcomeAtStart; Name: 'SOptionsWelcomeAtStart'),
    (Res: @SOptionsAutoCheckUpdates; Name: 'SOptionsAutoCheckUpdates'),
    (Res: @SProjectOptionsFor; Name: 'SProjectOptionsFor'),
    (Res: @SProjectPageGeneral; Name: 'SProjectPageGeneral'),
    (Res: @SProjectPageCompiler; Name: 'SProjectPageCompiler'),
    (Res: @SProjectPageHints; Name: 'SProjectPageHints'),
    (Res: @SProjectPageLinker; Name: 'SProjectPageLinker'),
    (Res: @SProjectPageRun; Name: 'SProjectPageRun'),
    (Res: @SOptionsProjectDesktop; Name: 'SOptionsProjectDesktop'),
    (Res: @SOptionsDesignTabFirst; Name: 'SOptionsDesignTabFirst'),
    (Res: @SHeapBusy; Name: 'SHeapBusy'),
    (Res: @SHeapByLine; Name: 'SHeapByLine'),
    (Res: @SHeapByKind; Name: 'SHeapByKind'),
    (Res: @SPackageCloseForms; Name: 'SPackageCloseForms'),
    (Res: @SPanelHeapSnapshots; Name: 'SPanelHeapSnapshots'),
    (Res: @SHeapTake; Name: 'SHeapTake'),
    (Res: @SHeapSave; Name: 'SHeapSave'),
    (Res: @SHeapOpen; Name: 'SHeapOpen'),
    (Res: @SHeapClear; Name: 'SHeapClear'),
    (Res: @SHeapTitle; Name: 'SHeapTitle'),
    (Res: @SHeapGroup; Name: 'SHeapGroup'),
    (Res: @SHeapChange; Name: 'SHeapChange'),
    (Res: @SHeapNew; Name: 'SHeapNew'),
    (Res: @SHeapNoProgram; Name: 'SHeapNoProgram'),
    (Res: @SHeapNoAnswer; Name: 'SHeapNoAnswer'),
    (Res: @SStructSave; Name: 'SStructSave'),
    (Res: @SStructDelete; Name: 'SStructDelete'),
    (Res: @SStructImport; Name: 'SStructImport'),
    (Res: @SStructExport; Name: 'SStructExport'),
    (Res: @SStructAsInspection; Name: 'SStructAsInspection'),
    (Res: @SStructInspectionMessage; Name: 'SStructInspectionMessage'),
    (Res: @SStructInspectionFix; Name: 'SStructInspectionFix'),
    (Res: @SStructPattern; Name: 'SStructPattern'),
    (Res: @SStructReplacement; Name: 'SStructReplacement'),
    (Res: @SStructSaved; Name: 'SStructSaved'),
    (Res: @SStructFound; Name: 'SStructFound'),
    (Res: @SStructBadPattern; Name: 'SStructBadPattern'),
    (Res: @SPanelDiagnostics; Name: 'SPanelDiagnostics'),
    (Res: @SDiagStarted; Name: 'SDiagStarted'),
    (Res: @SDiagEnded; Name: 'SDiagEnded'),
    (Res: @SDiagException; Name: 'SDiagException'),
    (Res: @SDiagCounters; Name: 'SDiagCounters'),
    (Res: @SDiagMemory; Name: 'SDiagMemory'),
    (Res: @SDiagPause; Name: 'SDiagPause'),
    (Res: @SDiagResume; Name: 'SDiagResume'),
    (Res: @SDiagClear; Name: 'SDiagClear'),
    (Res: @SDiagCopy; Name: 'SDiagCopy'),
    (Res: @SDiagExport; Name: 'SDiagExport'),
    (Res: @SProjectReportExceptions; Name: 'SProjectReportExceptions'),
    (Res: @SSpellUnknown; Name: 'SSpellUnknown'),
    (Res: @SSpellAdd; Name: 'SSpellAdd'),
    (Res: @SSpellIgnore; Name: 'SSpellIgnore'),
    (Res: @STermIgnoreProject; Name: 'STermIgnoreProject'),
    (Res: @STermIgnoreUser; Name: 'STermIgnoreUser'),
    (Res: @STermIgnoreHere; Name: 'STermIgnoreHere'),
    (Res: @STermReplace; Name: 'STermReplace'),
    (Res: @STermReplaceAll; Name: 'STermReplaceAll'),
    (Res: @STermChanged; Name: 'STermChanged'),
    (Res: @STermTwice; Name: 'STermTwice'),
    (Res: @STermNotUtf8; Name: 'STermNotUtf8'),
    (Res: @STermNone; Name: 'STermNone'),
    (Res: @STermHereFailed; Name: 'STermHereFailed'),
    (Res: @STermDoubtMeaning; Name: 'STermDoubtMeaning'),
    (Res: @STermDoubtChoice; Name: 'STermDoubtChoice'),
    (Res: @STermDoubtLiteral; Name: 'STermDoubtLiteral'),
    (Res: @STermDoubtValue; Name: 'STermDoubtValue'),
    (Res: @STermDoubtBoth; Name: 'STermDoubtBoth'),
    (Res: @STermDoubtParticle; Name: 'STermDoubtParticle'),
    (Res: @STermDoubtAgain; Name: 'STermDoubtAgain'),
    (Res: @SPhraseText; Name: 'SPhraseText'),
    (Res: @SPhraseUsage; Name: 'SPhraseUsage'),
    (Res: @SPhraseDomain; Name: 'SPhraseDomain'),
    (Res: @SPhraseProject; Name: 'SPhraseProject'),
    (Res: @SPhraseFormal; Name: 'SPhraseFormal'),
    (Res: @SPhraseFriendly; Name: 'SPhraseFriendly'),
    (Res: @SPhraseBrief; Name: 'SPhraseBrief'),
    (Res: @SPhraseInsert; Name: 'SPhraseInsert'),
    (Res: @SPhraseSetTone; Name: 'SPhraseSetTone'),
    (Res: @SDictionaryTitle; Name: 'SDictionaryTitle'),
    (Res: @SGlossaryWord; Name: 'SGlossaryWord'),
    (Res: @SGlossaryEnglish; Name: 'SGlossaryEnglish'),
    (Res: @SGlossaryAlso; Name: 'SGlossaryAlso'),
    (Res: @SGlossaryAvoid; Name: 'SGlossaryAvoid'),
    (Res: @SGlossaryNote; Name: 'SGlossaryNote'),
    (Res: @SGlossarySource; Name: 'SGlossarySource'),
    (Res: @SGlossaryIgnored; Name: 'SGlossaryIgnored'),
    (Res: @SGlossaryWithin; Name: 'SGlossaryWithin'),
    (Res: @SGlossaryAllProjects; Name: 'SGlossaryAllProjects'),
    (Res: @SGlossaryWords; Name: 'SGlossaryWords'),
    (Res: @SGlossaryRemoveAsk; Name: 'SGlossaryRemoveAsk'),
    (Res: @SGlossaryAvoidsItself; Name: 'SGlossaryAvoidsItself'),
    (Res: @SSpellFound; Name: 'SSpellFound'),
    (Res: @SSpellUnavailable; Name: 'SSpellUnavailable'),
    (Res: @SOptionsSpelling; Name: 'SOptionsSpelling'),
    (Res: @SOptionsSpellLanguages; Name: 'SOptionsSpellLanguages'),
    (Res: @SFormFindClass; Name: 'SFormFindClass'),
    (Res: @SFormFindDescendants; Name: 'SFormFindDescendants'),
    (Res: @SFormFindName; Name: 'SFormFindName'),
    (Res: @SFormFindProperty; Name: 'SFormFindProperty'),
    (Res: @SFormFindValue; Name: 'SFormFindValue'),
    (Res: @SFormFindMode; Name: 'SFormFindMode'),
    (Res: @SFormFindModeContains; Name: 'SFormFindModeContains'),
    (Res: @SFormFindModeWhole; Name: 'SFormFindModeWhole'),
    (Res: @SFormFindModeRegex; Name: 'SFormFindModeRegex'),
    (Res: @SFormFindScope; Name: 'SFormFindScope'),
    (Res: @SFormFindScopeProject; Name: 'SFormFindScopeProject'),
    (Res: @SFormFindScopeGroup; Name: 'SFormFindScopeGroup'),
    (Res: @SFormFindScopeOpen; Name: 'SFormFindScopeOpen'),
    (Res: @SFormFindScopeFolder; Name: 'SFormFindScopeFolder'),
    (Res: @SFormReplaceAction; Name: 'SFormReplaceAction'),
    (Res: @SFormReplaceSet; Name: 'SFormReplaceSet'),
    (Res: @SFormReplaceRemove; Name: 'SFormReplaceRemove'),
    (Res: @SFormReplaceClass; Name: 'SFormReplaceClass'),
    (Res: @SFormReplaceRename; Name: 'SFormReplaceRename'),
    (Res: @SFormReplaceWith; Name: 'SFormReplaceWith'),
    (Res: @SFormFound; Name: 'SFormFound'),
    (Res: @SConfigActive; Name: 'SConfigActive'),
    (Res: @SConfigMakeActive; Name: 'SConfigMakeActive'),
    (Res: @SConfigNew; Name: 'SConfigNew'),
    (Res: @SConfigAskDelete; Name: 'SConfigAskDelete'),
    (Res: @SConfigName; Name: 'SConfigName'),
    (Res: @SConfigManager; Name: 'SConfigManager'),
    (Res: @SConfigActiveShort; Name: 'SConfigActiveShort'),
    (Res: @SProjectGroupCodeGeneration; Name: 'SProjectGroupCodeGeneration'),
    (Res: @SProjectGroupDebugging; Name: 'SProjectGroupDebugging'),
    (Res: @SProjectGroupSyntax; Name: 'SProjectGroupSyntax'),
    (Res: @SProjectGroupOutput; Name: 'SProjectGroupOutput'),
    (Res: @SProjectGroupModule; Name: 'SProjectGroupModule'),
    (Res: @SProjectGroupKeys; Name: 'SProjectGroupKeys'),
    (Res: @SProjectManifestFile; Name: 'SProjectManifestFile'),
    (Res: @SLogConfigsBuilt; Name: 'SLogConfigsBuilt'),
    (Res: @SProjectPageApplication; Name: 'SProjectPageApplication'),
    (Res: @SProjectPageVersionInfo; Name: 'SProjectPageVersionInfo'),
    (Res: @SProjectTitle; Name: 'SProjectTitle'),
    (Res: @SProjectIcon; Name: 'SProjectIcon'),
    (Res: @SProjectOutputDir; Name: 'SProjectOutputDir'),
    (Res: @SProjectManifest; Name: 'SProjectManifest'),
    (Res: @SProjectManifestAuto; Name: 'SProjectManifestAuto'),
    (Res: @SProjectManifestNone; Name: 'SProjectManifestNone'),
    (Res: @SProjectManifestCustom; Name: 'SProjectManifestCustom'),
    (Res: @SProjectExecutionLevel; Name: 'SProjectExecutionLevel'),
    (Res: @SProjectLevelInvoker; Name: 'SProjectLevelInvoker'),
    (Res: @SProjectLevelHighest; Name: 'SProjectLevelHighest'),
    (Res: @SProjectLevelAdmin; Name: 'SProjectLevelAdmin'),
    (Res: @SProjectIncludeVersion; Name: 'SProjectIncludeVersion'),
    (Res: @SProjectVersion; Name: 'SProjectVersion'),
    (Res: @SProjectVersionLanguage; Name: 'SProjectVersionLanguage'),
    (Res: @SProjectCompany; Name: 'SProjectCompany'),
    (Res: @SProjectFileDescription; Name: 'SProjectFileDescription'),
    (Res: @SProjectProductName; Name: 'SProjectProductName'),
    (Res: @SProjectCopyright; Name: 'SProjectCopyright'),
    (Res: @SProjectPageDebugger; Name: 'SProjectPageDebugger'),
    (Res: @SProjectHost; Name: 'SProjectHost'),
    (Res: @SProjectRunFolder; Name: 'SProjectRunFolder'),
    (Res: @SProjectEnvironment; Name: 'SProjectEnvironment'),
    (Res: @SLogRunHostMissing; Name: 'SLogRunHostMissing'),
    (Res: @SProjectMessages; Name: 'SProjectMessages'),
    (Res: @SProjectMessageDefault; Name: 'SProjectMessageDefault'),
    (Res: @SProjectMessageOff; Name: 'SProjectMessageOff'),
    (Res: @SProjectMessageError; Name: 'SProjectMessageError'),
    (Res: @SProjectWarningsAsErrors; Name: 'SProjectWarningsAsErrors'),
    (Res: @SProjectWritableConstants; Name: 'SProjectWritableConstants'),
    (Res: @SProjectImageBase; Name: 'SProjectImageBase'),
    (Res: @SProjectAppType; Name: 'SProjectAppType'),
    (Res: @SProjectAppTypeSource; Name: 'SProjectAppTypeSource'),
    (Res: @SProjectAppTypeConsole; Name: 'SProjectAppTypeConsole'),
    (Res: @SProjectPageForms; Name: 'SProjectPageForms'),
    (Res: @SProjectMainForm; Name: 'SProjectMainForm'),
    (Res: @SProjectAutoCreateForms; Name: 'SProjectAutoCreateForms'),
    (Res: @SProjectPageBuildEvents; Name: 'SProjectPageBuildEvents'),
    (Res: @SProjectPreBuild; Name: 'SProjectPreBuild'),
    (Res: @SProjectPostBuild; Name: 'SProjectPostBuild'),
    (Res: @SProjectBuildEventUse; Name: 'SProjectBuildEventUse'),
    (Res: @SProjectBuildMacros; Name: 'SProjectBuildMacros'),
    (Res: @SProjectOptimizationLevel; Name: 'SProjectOptimizationLevel'),
    (Res: @SProjectOptimizationOff; Name: 'SProjectOptimizationOff'),
    (Res: @SProjectRuntimeChecks; Name: 'SProjectRuntimeChecks'),
    (Res: @SProjectRangeChecks; Name: 'SProjectRangeChecks'),
    (Res: @SProjectOverflowChecks; Name: 'SProjectOverflowChecks'),
    (Res: @SProjectIOChecks; Name: 'SProjectIOChecks'),
    (Res: @SProjectStackChecks; Name: 'SProjectStackChecks'),
    (Res: @SProjectAssertions; Name: 'SProjectAssertions'),
    (Res: @SProjectShowHints; Name: 'SProjectShowHints'),
    (Res: @SProjectShowWarnings; Name: 'SProjectShowWarnings'),
    (Res: @SProjectDisabledMessages; Name: 'SProjectDisabledMessages'),
    (Res: @SProjectMapFile; Name: 'SProjectMapFile'),
    (Res: @SProjectDebugMap; Name: 'SProjectDebugMap'),
    (Res: @SProjectDebugMapInside; Name: 'SProjectDebugMapInside'),
    (Res: @SProjectDebugFile; Name: 'SProjectDebugFile'),
    (Res: @SProjectDebugMapNone; Name: 'SProjectDebugMapNone'),
    (Res: @SProjectCompression; Name: 'SProjectCompression'),
    (Res: @SProjectCompressionNone; Name: 'SProjectCompressionNone'),
    (Res: @SProjectCompressionFast; Name: 'SProjectCompressionFast'),
    (Res: @SProjectCompressionNormal; Name: 'SProjectCompressionNormal'),
    (Res: @SProjectCompressionBest; Name: 'SProjectCompressionBest'),
    (Res: @SProjectRtti; Name: 'SProjectRtti'),
    (Res: @SProjectRttiUsed; Name: 'SProjectRttiUsed'),
    (Res: @SProjectRttiNone; Name: 'SProjectRttiNone'),
    (Res: @SProjectRuntimePackages; Name: 'SProjectRuntimePackages'),
    (Res: @SPackageAbiMismatch; Name: 'SPackageAbiMismatch'),
    (Res: @SPackageNotLoaded; Name: 'SPackageNotLoaded'),
    (Res: @SPackageFileMissing; Name: 'SPackageFileMissing'),
    (Res: @SPackagesNotLoaded; Name: 'SPackagesNotLoaded'),
    (Res: @SPackagesRebuildAsk; Name: 'SPackagesRebuildAsk'),
    (Res: @SPackageCoreConflict; Name: 'SPackageCoreConflict'),
    (Res: @SPackageStaticIde; Name: 'SPackageStaticIde'),
    (Res: @SProjectStackSize; Name: 'SProjectStackSize'),
    (Res: @SProjectConfiguration; Name: 'SProjectConfiguration'),
    (Res: @SProjectConfigurationBase; Name: 'SProjectConfigurationBase'),
    (Res: @SProjectTarget; Name: 'SProjectTarget'),
    (Res: @SProjectTargetDefaults; Name: 'SProjectTargetDefaults'),
    (Res: @SLogConfiguration; Name: 'SLogConfiguration'),
    (Res: @SLogTarget; Name: 'SLogTarget'),
    (Res: @SRepositoryAskDelete; Name: 'SRepositoryAskDelete'),
    (Res: @SMenuLineEnding; Name: 'SMenuLineEnding'),
    (Res: @SOptionsLineEndings; Name: 'SOptionsLineEndings'),
    (Res: @SOptionsNewFileLineEnding; Name: 'SOptionsNewFileLineEnding'),
    (Res: @SOptionsUnifyLineEndings; Name: 'SOptionsUnifyLineEndings'),
    (Res: @SOptionsSourceOptions; Name: 'SOptionsSourceOptions'),
    (Res: @SOptionsUseTabCharacter; Name: 'SOptionsUseTabCharacter'),
    (Res: @SOptionsSearch; Name: 'SOptionsSearch'),
    (Res: @SOptionsHighlightMatches; Name: 'SOptionsHighlightMatches'),
    (Res: @SOptionsStatusBar; Name: 'SOptionsStatusBar'),
    (Res: @SStatusPartPosition; Name: 'SStatusPartPosition'),
    (Res: @SStatusPartErrors; Name: 'SStatusPartErrors'),
    (Res: @SStatusPartZoom; Name: 'SStatusPartZoom'),
    (Res: @SStatusPartFormat; Name: 'SStatusPartFormat'),
    (Res: @SOptionsZenMode; Name: 'SOptionsZenMode'),
    (Res: @SOptionsZenHideMenu; Name: 'SOptionsZenHideMenu'),
    (Res: @SOptionsZenHideTools; Name: 'SOptionsZenHideTools'),
    (Res: @SOptionsZenHideStatus; Name: 'SOptionsZenHideStatus'),
    (Res: @SOptionsZenMaximize; Name: 'SOptionsZenMaximize'),
    (Res: @SOptionsInsightRecentFirst; Name: 'SOptionsInsightRecentFirst'),
    (Res: @SInsightOptionsPage; Name: 'SInsightOptionsPage'),
    (Res: @SOptionsEventLog; Name: 'SOptionsEventLog'),
    (Res: @SOptionsEventClearOnRun; Name: 'SOptionsEventClearOnRun'),
    (Res: @SOptionsEventUnlimited; Name: 'SOptionsEventUnlimited'),
    (Res: @SOptionsEventLength; Name: 'SOptionsEventLength'),
    (Res: @SOptionsEventBreakpoints; Name: 'SOptionsEventBreakpoints'),
    (Res: @SOptionsEventProcess; Name: 'SOptionsEventProcess'),
    (Res: @SOptionsEventThread; Name: 'SOptionsEventThread'),
    (Res: @SOptionsEventModule; Name: 'SOptionsEventModule'),
    (Res: @SOptionsEventOutput; Name: 'SOptionsEventOutput'),
    (Res: @SOptionsVisualizers; Name: 'SOptionsVisualizers'),
    (Res: @SOptionsSymbolTables; Name: 'SOptionsSymbolTables'),
    (Res: @SOptionsLoadAllSymbols; Name: 'SOptionsLoadAllSymbols'),
    (Res: @SOptionsSymbolPath; Name: 'SOptionsSymbolPath'),
    (Res: @SCallStackViewLocals; Name: 'SCallStackViewLocals'),
    (Res: @SBreakpointProperties; Name: 'SBreakpointProperties'),
    (Res: @SBreakpointPassCount; Name: 'SBreakpointPassCount'),
    (Res: @SBreakpointFileName; Name: 'SBreakpointFileName'),
    (Res: @SBreakpointLine; Name: 'SBreakpointLine'),
    (Res: @SBreakpointAddress; Name: 'SBreakpointAddress'),
    (Res: @SBreakpointGroup; Name: 'SBreakpointGroup'),
    (Res: @SBreakpointBreak; Name: 'SBreakpointBreak'),
    (Res: @SBreakpointLogMessage; Name: 'SBreakpointLogMessage'),
    (Res: @SBreakpointEvalExpression; Name: 'SBreakpointEvalExpression'),
    (Res: @SMenuEnableGroup; Name: 'SMenuEnableGroup'),
    (Res: @SMenuDisableGroup; Name: 'SMenuDisableGroup'),
    (Res: @SModuleBreakOnLoad; Name: 'SModuleBreakOnLoad'),
    (Res: @SPromptModuleName; Name: 'SPromptModuleName'),
    (Res: @SWatchCopyName; Name: 'SWatchCopyName'),
    (Res: @SWatchCopyValue; Name: 'SWatchCopyValue'),
    (Res: @SWatchBreakWhenChanged; Name: 'SWatchBreakWhenChanged'),
    (Res: @SWatchDisabled; Name: 'SWatchDisabled'),
    (Res: @SWatchGroupDefault; Name: 'SWatchGroupDefault'),
    (Res: @SWatchMoveToGroup; Name: 'SWatchMoveToGroup'),
    (Res: @SPromptWatchGroup; Name: 'SPromptWatchGroup'),
    (Res: @SOptionsDebugChildren; Name: 'SOptionsDebugChildren'),
    (Res: @SAboutLoadedPackages; Name: 'SAboutLoadedPackages'),
    (Res: @SFileNotJson; Name: 'SFileNotJson'),
    (Res: @SActionVirtualList; Name: 'SActionVirtualList'),
    (Res: @SActionStaticList; Name: 'SActionStaticList'),
    (Res: @SActionsSheet; Name: 'SActionsSheet'),
    (Res: @SActionsPivot; Name: 'SActionsPivot'),
    (Res: @SActionsVerticalGrid; Name: 'SActionsVerticalGrid'),
    (Res: @SActionsBandGrid; Name: 'SActionsBandGrid'),
    (Res: @SActionsTreeList; Name: 'SActionsTreeList'),
    (Res: @SActionsMedia; Name: 'SActionsMedia'),
    (Res: @SActionsHelp; Name: 'SActionsHelp'),
    (Res: @SActionsInternet; Name: 'SActionsInternet'),
    (Res: @SActionsWindow; Name: 'SActionsWindow'),
    (Res: @SActionsTab; Name: 'SActionsTab'),
    (Res: @SActionsList; Name: 'SActionsList'),
    (Res: @SActionsFormat; Name: 'SActionsFormat'),
    (Res: @SActionsDialog; Name: 'SActionsDialog'),
    (Res: @SActionsFile; Name: 'SActionsFile'),
    (Res: @SActionsDataSet; Name: 'SActionsDataSet'),
    (Res: @SActionsGrid; Name: 'SActionsGrid'),
    (Res: @SActionsExport; Name: 'SActionsExport'),
    (Res: @SActionsPrint; Name: 'SActionsPrint'),
    (Res: @SActionsContent; Name: 'SActionsContent'),
    (Res: @SActionsScroll; Name: 'SActionsScroll'),
    (Res: @SActionsNavigate; Name: 'SActionsNavigate'),
    (Res: @SActionsView; Name: 'SActionsView'),
    (Res: @SActionsFind; Name: 'SActionsFind'),
    (Res: @SActionsEdit; Name: 'SActionsEdit'),
    (Res: @SActionsCategory; Name: 'SActionsCategory'),
    (Res: @SActionsAdd; Name: 'SActionsAdd'),
    (Res: @SBugReportSend; Name: 'SBugReportSend'),
    (Res: @SBugReportCopied; Name: 'SBugReportCopied'),
    (Res: @SBugReportPublic; Name: 'SBugReportPublic'),
    (Res: @SBugReportSteps; Name: 'SBugReportSteps'),
    (Res: @SBugReportButton; Name: 'SBugReportButton'),
    (Res: @SHelpNotMade; Name: 'SHelpNotMade'),
    (Res: @SHelpPrint; Name: 'SHelpPrint'),
    (Res: @SHelpHome; Name: 'SHelpHome'),
    (Res: @SHelpForward; Name: 'SHelpForward'),
    (Res: @SMarkdownColumn; Name: 'SMarkdownColumn'),
    (Res: @SSafeDeleteOverload; Name: 'SSafeDeleteOverload'),
    (Res: @SChangeParamsNoCall; Name: 'SChangeParamsNoCall'),
    (Res: @SChangeParamsOverload; Name: 'SChangeParamsOverload'),
    (Res: @SIntroduceNoPlace; Name: 'SIntroduceNoPlace'),
    (Res: @SRenameUnitFailed; Name: 'SRenameUnitFailed'),
    (Res: @SRemoveWithUnsure; Name: 'SRemoveWithUnsure'),
    (Res: @SFindBadRegex; Name: 'SFindBadRegex'),
    (Res: @SPasteReferencesDropped; Name: 'SPasteReferencesDropped'),
    (Res: @SDebugLost; Name: 'SDebugLost'),
    (Res: @SAskReplaceForm; Name: 'SAskReplaceForm'),
    (Res: @SLogSavedAsUtf8; Name: 'SLogSavedAsUtf8'),
    (Res: @SAskSaveAsUtf8; Name: 'SAskSaveAsUtf8'),
    (Res: @SLogRecoverKept; Name: 'SLogRecoverKept'),
    (Res: @SBuildRunning; Name: 'SBuildRunning'),
    (Res: @SNewProjectBadLocation; Name: 'SNewProjectBadLocation'),
    (Res: @SInspectLoopEnd; Name: 'SInspectLoopEnd'),
    (Res: @SInspectLoopChange; Name: 'SInspectLoopChange'),
    (Res: @SInspectCreateInTry; Name: 'SInspectCreateInTry'),
    (Res: @SInspectOwnProperty; Name: 'SInspectOwnProperty'),
    (Res: @SInspectSqlName; Name: 'SInspectSqlName'),
    (Res: @SInspectNotFreed; Name: 'SInspectNotFreed'),
    (Res: @SInspectTestData; Name: 'SInspectTestData'),
    (Res: @SInspectTestNotRun; Name: 'SInspectTestNotRun'),
    (Res: @SOptionsDamaged; Name: 'SOptionsDamaged'),
    (Res: @SHelpBack; Name: 'SHelpBack'),
    (Res: @SBugReportTitle; Name: 'SBugReportTitle'),
    (Res: @SBugReportEnvironment; Name: 'SBugReportEnvironment'),
    (Res: @SBugReportItem; Name: 'SBugReportItem'),
    (Res: @SBugReportValue; Name: 'SBugReportValue'),
    (Res: @SBugReportVersion; Name: 'SBugReportVersion'),
    (Res: @SBugReportBuild; Name: 'SBugReportBuild'),
    (Res: @SBugReportProgram; Name: 'SBugReportProgram'),
    (Res: @SBugReportPlugin; Name: 'SBugReportPlugin'),
    (Res: @SBugReportName; Name: 'SBugReportName'),
    (Res: @SBugReportDescription; Name: 'SBugReportDescription'),
    (Res: @SBugReportErrors; Name: 'SBugReportErrors'),
    (Res: @SBugReportLast; Name: 'SBugReportLast'),
    (Res: @SBugReportCount; Name: 'SBugReportCount'),
    (Res: @SBugReportError; Name: 'SBugReportError'),
    (Res: @SBugReportPlace; Name: 'SBugReportPlace'),
    (Res: @SAboutCopy; Name: 'SAboutCopy'),
    (Res: @SAboutVersionInfo; Name: 'SAboutVersionInfo'),
    (Res: @SAboutContributors; Name: 'SAboutContributors'),
    (Res: @SAboutOwner; Name: 'SAboutOwner'),
    (Res: @SAboutLicenses; Name: 'SAboutLicenses'),
    (Res: @SAboutWindows; Name: 'SAboutWindows'),
    (Res: @SAboutMemory; Name: 'SAboutMemory'),
    (Res: @SPromptErrorAddress; Name: 'SPromptErrorAddress'),
    (Res: @SFindErrorNotFound; Name: 'SFindErrorNotFound'),
    (Res: @SOpenFileAtCursor; Name: 'SOpenFileAtCursor'),
    (Res: @SFileAtCursorNotFound; Name: 'SFileAtCursorNotFound'),
    (Res: @SToggleCase; Name: 'SToggleCase'),
    (Res: @SEditorNextChange; Name: 'SEditorNextChange'),
    (Res: @SEditorPreviousChange; Name: 'SEditorPreviousChange'),
    (Res: @SMessagesNext; Name: 'SMessagesNext'),
    (Res: @SMessagesPrevious; Name: 'SMessagesPrevious'),
    (Res: @SEditorAlignLines; Name: 'SEditorAlignLines'),
    (Res: @SFormCheck; Name: 'SFormCheck'),
    (Res: @SFormFix; Name: 'SFormFix'),
    (Res: @SFormNamingRules; Name: 'SFormNamingRules'),
    (Res: @SFormRenameComponent; Name: 'SFormRenameComponent'),
    (Res: @SEditorGoToUses; Name: 'SEditorGoToUses'),
    (Res: @SEditorGoToVar; Name: 'SEditorGoToVar'),
    (Res: @SEditorCopyStringsText; Name: 'SEditorCopyStringsText'),
    (Res: @SEditorPasteAsStrings; Name: 'SEditorPasteAsStrings'),
    (Res: @SEditorPasteJson; Name: 'SEditorPasteJson'),
    (Res: @SPasteJsonName; Name: 'SPasteJsonName'),
    (Res: @SPasteJsonNone; Name: 'SPasteJsonNone'),
    (Res: @SPasteJsonDone; Name: 'SPasteJsonDone'),
    (Res: @SEditorShowInDesigner; Name: 'SEditorShowInDesigner'),
    (Res: @SShowInDesignerNone; Name: 'SShowInDesignerNone'),
    (Res: @SEditorInsertGuid; Name: 'SEditorInsertGuid'),
    (Res: @SEditorInsertSqlId; Name: 'SEditorInsertSqlId'),
    (Res: @SEditorNoSqlHere; Name: 'SEditorNoSqlHere'),
    (Res: @SProjectDefaultOptions; Name: 'SProjectDefaultOptions'),
    (Res: @SProjectBuildAllConfigurations; Name: 'SProjectBuildAllConfigurations'),
    (Res: @SFileCompare; Name: 'SFileCompare'),
    (Res: @SFileCompareWith; Name: 'SFileCompareWith'),
    (Res: @SCompareSaved; Name: 'SCompareSaved'),
    (Res: @SCompareEditing; Name: 'SCompareEditing'),
    (Res: @SDialogClose; Name: 'SDialogClose'),
    (Res: @SFindSkipComments; Name: 'SFindSkipComments'),
    (Res: @SFindSkipStrings; Name: 'SFindSkipStrings'),
    (Res: @SFindWholeWord; Name: 'SFindWholeWord'),
    (Res: @SFindFollowIgnore; Name: 'SFindFollowIgnore'),
    (Res: @SFindFolder; Name: 'SFindFolder'),
    (Res: @SFindSubfolders; Name: 'SFindSubfolders'),
    (Res: @SFindNoFolder; Name: 'SFindNoFolder'),
    (Res: @SFindSummary; Name: 'SFindSummary'),
    (Res: @SBrowseButton; Name: 'SBrowseButton'),
    (Res: @SFindEngineFailed; Name: 'SFindEngineFailed'),
    (Res: @SFindStoppedAt; Name: 'SFindStoppedAt'),
    (Res: @SSearchEarlier; Name: 'SSearchEarlier'),
    (Res: @SSearchPrevious; Name: 'SSearchPrevious'),
    (Res: @SSearchNext; Name: 'SSearchNext'),
    (Res: @SSearchRerun; Name: 'SSearchRerun'),
    (Res: @SSearchShowEarlier; Name: 'SSearchShowEarlier'),
    (Res: @SExceptionNoticeTitle; Name: 'SExceptionNoticeTitle'),
    (Res: @SExceptionNoticeText; Name: 'SExceptionNoticeText'),
    (Res: @SExceptionIgnoreType; Name: 'SExceptionIgnoreType'),
    (Res: @SExceptionIgnoreMessage; Name: 'SExceptionIgnoreMessage'),
    (Res: @SExceptionBreak; Name: 'SExceptionBreak'),
    (Res: @SExceptionContinue; Name: 'SExceptionContinue'),
    (Res: @SExceptionRules; Name: 'SExceptionRules'),
    (Res: @SReplaceClassMenu; Name: 'SReplaceClassMenu'),
    (Res: @SReplaceClassTitle; Name: 'SReplaceClassTitle'),
    (Res: @SReplaceClassPrompt; Name: 'SReplaceClassPrompt'),
    (Res: @SReplaceClassDropped; Name: 'SReplaceClassDropped'),
    (Res: @SExtractStringsTitle; Name: 'SExtractStringsTitle'),
    (Res: @SExtractStringsMenu; Name: 'SExtractStringsMenu'),
    (Res: @SExtractStringsPrompt; Name: 'SExtractStringsPrompt'),
    (Res: @SExtractStringsNone; Name: 'SExtractStringsNone'),
    (Res: @SProgramLogConnected; Name: 'SProgramLogConnected'),
    (Res: @SMenuToggleFold; Name: 'SMenuToggleFold'),
    (Res: @SMenuFoldUnit; Name: 'SMenuFoldUnit'),
    (Res: @SMenuFoldNested; Name: 'SMenuFoldNested'),
    (Res: @SEventAddComment; Name: 'SEventAddComment'),
    (Res: @SPromptEventComment; Name: 'SPromptEventComment'),
    (Res: @SClearAllMessages; Name: 'SClearAllMessages'),
    (Res: @SMenuReopenEncoding; Name: 'SMenuReopenEncoding'),
    (Res: @SReopenModified; Name: 'SReopenModified'),
    (Res: @SOptionsCompiling; Name: 'SOptionsCompiling'),
    (Res: @SOptionsShowBuildProgress; Name: 'SOptionsShowBuildProgress'),
    (Res: @SOptionsEnvironment; Name: 'SOptionsEnvironment'),
    (Res: @SOptionsUserOverrides; Name: 'SOptionsUserOverrides'),
    (Res: @SOptionsCodeInsight; Name: 'SOptionsCodeInsight'),
    (Res: @SOptionsCompletionDelay; Name: 'SOptionsCompletionDelay'),
    (Res: @SOptionsAutoParameterHints; Name: 'SOptionsAutoParameterHints'),
    (Res: @SProjectCleaned; Name: 'SProjectCleaned'),
    (Res: @SProjectNothingToClean; Name: 'SProjectNothingToClean'),
    (Res: @SDesktopLastSession; Name: 'SDesktopLastSession'),
    (Res: @SDesktopNone; Name: 'SDesktopNone'),
    (Res: @SMarkdownOpenLink; Name: 'SMarkdownOpenLink'),
    (Res: @SMarkdownCopyLink; Name: 'SMarkdownCopyLink'),
    (Res: @SMarkdownShowCode; Name: 'SMarkdownShowCode'),
    (Res: @SImportDelphiNone; Name: 'SImportDelphiNone'),
    (Res: @SImportDelphiFrom; Name: 'SImportDelphiFrom'),
    (Res: @SImportDelphiEditor; Name: 'SImportDelphiEditor'),
    (Res: @SImportDelphiDesigner; Name: 'SImportDelphiDesigner'),
    (Res: @SImportDelphiTheme; Name: 'SImportDelphiTheme'),
    (Res: @SImportDelphiTools; Name: 'SImportDelphiTools'),
    (Res: @SImportDelphiProjects; Name: 'SImportDelphiProjects'),
    (Res: @SImportDelphiOn; Name: 'SImportDelphiOn'),
    (Res: @SImportDelphiOff; Name: 'SImportDelphiOff'),
    (Res: @SImportDelphiDone; Name: 'SImportDelphiDone'),
    (Res: @SNotices; Name: 'SNotices'),
    (Res: @SNoticesNone; Name: 'SNoticesNone'),
    (Res: @SNoticesClear; Name: 'SNoticesClear'),
    (Res: @SFormatUnsafe; Name: 'SFormatUnsafe'),
    (Res: @SFormatNotText; Name: 'SFormatNotText'),
    (Res: @SFormatProjectConfirm; Name: 'SFormatProjectConfirm'),
    (Res: @SFormatProjectDone; Name: 'SFormatProjectDone'),
    (Res: @SFormatProfile; Name: 'SFormatProfile'),
    (Res: @SFormatProfileDefault; Name: 'SFormatProfileDefault'),
    (Res: @SFormatImport; Name: 'SFormatImport'),
    (Res: @SFormatExport; Name: 'SFormatExport'),
    (Res: @SPanelTerminal; Name: 'SPanelTerminal'),
    (Res: @SPanelProgramRun; Name: 'SPanelProgramRun'),
    (Res: @SRunPanelEnded; Name: 'SRunPanelEnded'),
    (Res: @SRunPanelStopped; Name: 'SRunPanelStopped'),
    (Res: @SPanelAssistant; Name: 'SPanelAssistant'),
    (Res: @SSendToAssistant; Name: 'SSendToAssistant'),
    (Res: @SAssistantCommand; Name: 'SAssistantCommand'),
    (Res: @SAssistantError; Name: 'SAssistantError'),
    (Res: @SAssistantWarning; Name: 'SAssistantWarning'),
    (Res: @SAssistantHint; Name: 'SAssistantHint'),
    (Res: @SAssistantOfForm; Name: 'SAssistantOfForm'),
    (Res: @SAssistantStopped; Name: 'SAssistantStopped'),
    (Res: @SMenuFile; Name: 'SMenuFile'),
    (Res: @SMenuOpenFolder; Name: 'SMenuOpenFolder'),
    (Res: @SMenuSave; Name: 'SMenuSave'),
    (Res: @SMenuExit; Name: 'SMenuExit'),
    (Res: @SMenuBuild; Name: 'SMenuBuild'),
    (Res: @SMenuBuildProject; Name: 'SMenuBuildProject'),
    (Res: @SMenuView; Name: 'SMenuView'),
    (Res: @SMenuTerminal; Name: 'SMenuTerminal'),
    (Res: @SMenuLanguage; Name: 'SMenuLanguage'),
    (Res: @SMenuKorean; Name: 'SMenuKorean'),
    (Res: @SMenuEnglish; Name: 'SMenuEnglish'),
    (Res: @SLogTerminalMissing; Name: 'SLogTerminalMissing'),
    (Res: @SPanelStructure; Name: 'SPanelStructure'),
    (Res: @SPanelPalette; Name: 'SPanelPalette'),
    (Res: @SPanelProfiler; Name: 'SPanelProfiler'),
    (Res: @SProfileRoutine; Name: 'SProfileRoutine'),
    (Res: @SLogNotYet; Name: 'SLogNotYet'),
    (Res: @SLogNoMessageToGo; Name: 'SLogNoMessageToGo'),
    (Res: @SLogNoTargetHere; Name: 'SLogNoTargetHere'),
    (Res: @SLogXmlDocNoDeclaration; Name: 'SLogXmlDocNoDeclaration'),
    (Res: @SServiceRoutesTab; Name: 'SServiceRoutesTab'),
    (Res: @SServiceRoutesSource; Name: 'SServiceRoutesSource'),
    (Res: @SServiceRoutesClient; Name: 'SServiceRoutesClient'),
    (Res: @SServiceRoutesMethod; Name: 'SServiceRoutesMethod'),
    (Res: @SServiceRoutesPath; Name: 'SServiceRoutesPath'),
    (Res: @SServiceRoutesInput; Name: 'SServiceRoutesInput'),
    (Res: @SServiceRoutesAnswer; Name: 'SServiceRoutesAnswer'),
    (Res: @SServiceRoutesRoles; Name: 'SServiceRoutesRoles'),
    (Res: @SServiceRoutesDescription; Name: 'SServiceRoutesDescription'),
    (Res: @SServiceRoutesAnyone; Name: 'SServiceRoutesAnyone'),
    (Res: @SServiceRoutesNoClient; Name: 'SServiceRoutesNoClient'),
    (Res: @SServiceRoutesNotFound; Name: 'SServiceRoutesNotFound'),
    (Res: @SServiceRoutesNoService; Name: 'SServiceRoutesNoService'),
    (Res: @SProjectCleanFailed; Name: 'SProjectCleanFailed'),
    (Res: @SLogRunNoOutput; Name: 'SLogRunNoOutput'),
    (Res: @SLogNoExecutionSource; Name: 'SLogNoExecutionSource'),
    (Res: @SFileSetNoName; Name: 'SFileSetNoName'),
    (Res: @SFileSetNoProject; Name: 'SFileSetNoProject'),
    (Res: @SFileSetUnknown; Name: 'SFileSetUnknown'),
    (Res: @SLogFileSetNone; Name: 'SLogFileSetNone'),
    (Res: @SLogFileSetSaved; Name: 'SLogFileSetSaved'),
    (Res: @SStatusInsert; Name: 'SStatusInsert'),
    (Res: @SStatusOverwrite; Name: 'SStatusOverwrite'),
    (Res: @SStructureUses; Name: 'SStructureUses'),
    (Res: @SStructureTypes; Name: 'SStructureTypes'),
    (Res: @SStructureRoutines; Name: 'SStructureRoutines'),
    (Res: @SLogRun; Name: 'SLogRun'),
    (Res: @SLogRunEnded; Name: 'SLogRunEnded'),
    (Res: @SLogRunBusy; Name: 'SLogRunBusy'),
    (Res: @SLogReset; Name: 'SLogReset'),
    (Res: @SPromptLineNumber; Name: 'SPromptLineNumber'),
    (Res: @SAskSave; Name: 'SAskSave'),
    (Res: @SElevateDebug; Name: 'SElevateDebug'),
    (Res: @SElevateAttach; Name: 'SElevateAttach'),
    (Res: @SElevateRun; Name: 'SElevateRun'),
    (Res: @SElevateSave; Name: 'SElevateSave'),
    (Res: @SElevateRestart; Name: 'SElevateRestart'),
    (Res: @SElevateCancelled; Name: 'SElevateCancelled'),
    (Res: @SElevateFailed; Name: 'SElevateFailed'),
    (Res: @SElevateNoDebugger; Name: 'SElevateNoDebugger'),
    (Res: @SShellCaptionAdmin; Name: 'SShellCaptionAdmin'),
    (Res: @SEditorSwapAssignment; Name: 'SEditorSwapAssignment'),
    (Res: @SEditorCopyAsHtml; Name: 'SEditorCopyAsHtml'),
    (Res: @SFixWarnOff; Name: 'SFixWarnOff'),
    (Res: @SDesignerCopyNames; Name: 'SDesignerCopyNames'),
    (Res: @SDesignerFindReferences; Name: 'SDesignerFindReferences'),
    (Res: @SDesignerCopyAsCode; Name: 'SDesignerCopyAsCode'),
    (Res: @SSurroundTemplate; Name: 'SSurroundTemplate'),
    (Res: @SProjectPeInfo; Name: 'SProjectPeInfo'),
    (Res: @SPeInfoHeader; Name: 'SPeInfoHeader'),
    (Res: @SPeInfoMissing; Name: 'SPeInfoMissing'),
    (Res: @SPeInfoModule; Name: 'SPeInfoModule'),
    (Res: @SProjectArchive; Name: 'SProjectArchive'),
    (Res: @SProjectArchived; Name: 'SProjectArchived'),
    (Res: @SOptionsExport; Name: 'SOptionsExport'),
    (Res: @SOptionsImport; Name: 'SOptionsImport'),
    (Res: @SOptionsExported; Name: 'SOptionsExported'),
    (Res: @SOptionsImported; Name: 'SOptionsImported'),
    (Res: @SFileSetSave; Name: 'SFileSetSave'),
    (Res: @SReviewTitle; Name: 'SReviewTitle'),
    (Res: @SReviewBaselineAt; Name: 'SReviewBaselineAt'),
    (Res: @SReviewOpenOnly; Name: 'SReviewOpenOnly'),
    (Res: @SReviewNow; Name: 'SReviewNow'),
    (Res: @SReviewNewBaseline; Name: 'SReviewNewBaseline'),
    (Res: @SReviewRevertFile; Name: 'SReviewRevertFile'),
    (Res: @SReviewRevert; Name: 'SReviewRevert'),
    (Res: @SReviewNoChanges; Name: 'SReviewNoChanges'),
    (Res: @SReviewAdded; Name: 'SReviewAdded'),
    (Res: @SReviewDeleted; Name: 'SReviewDeleted'),
    (Res: @SReviewRenamed; Name: 'SReviewRenamed'),
    (Res: @SReviewBinary; Name: 'SReviewBinary'),
    (Res: @SReviewAskRevert; Name: 'SReviewAskRevert'),
    (Res: @SReviewAskRevertAdded; Name: 'SReviewAskRevertAdded'),
    (Res: @SReviewBlocked; Name: 'SReviewBlocked'),
    (Res: @SReviewReadOnly; Name: 'SReviewReadOnly'),
    (Res: @SReviewUnsaved; Name: 'SReviewUnsaved'),
    (Res: @SReviewNotDeleted; Name: 'SReviewNotDeleted'),
    (Res: @SReviewNotKept; Name: 'SReviewNotKept'),
    (Res: @SReviewChanged; Name: 'SReviewChanged'),
    (Res: @SReviewReverted; Name: 'SReviewReverted'),
    (Res: @SReviewNotSaved; Name: 'SReviewNotSaved'),
    (Res: @SReviewNoFolder; Name: 'SReviewNoFolder'),
    (Res: @SReviewFailed; Name: 'SReviewFailed'),
    (Res: @SFileSetOpen; Name: 'SFileSetOpen'),
    (Res: @SPromptFileSetName; Name: 'SPromptFileSetName'),
    (Res: @SProjectConfigurationsNode; Name: 'SProjectConfigurationsNode'),
    (Res: @SProjectPlatformsNode; Name: 'SProjectPlatformsNode'),
    (Res: @SProjectPlatformWin64; Name: 'SProjectPlatformWin64'),
    (Res: @SProjectPlatformLinux64; Name: 'SProjectPlatformLinux64'),
    (Res: @SFileTypeProject; Name: 'SFileTypeProject'),
    (Res: @SFileTypeGroup; Name: 'SFileTypeGroup'),
    (Res: @SFileTypeProgram; Name: 'SFileTypeProgram'),
    (Res: @SFileTypePackage; Name: 'SFileTypePackage'),
    (Res: @SFileTypeUnit; Name: 'SFileTypeUnit'),
    (Res: @SFileTypeForm; Name: 'SFileTypeForm'),
    (Res: @SLogFileAssociationFailed; Name: 'SLogFileAssociationFailed'),
    (Res: @SFormCheckFound; Name: 'SFormCheckFound'),
    (Res: @SFormCheckNone; Name: 'SFormCheckNone'),
    (Res: @SProjectVersionMinor; Name: 'SProjectVersionMinor'),
    (Res: @SProjectVersionRelease; Name: 'SProjectVersionRelease'),
    (Res: @SProjectVersionBuild; Name: 'SProjectVersionBuild'),
    (Res: @SProjectVersionAuto; Name: 'SProjectVersionAuto'));

function IdeText(const AName: string): string;
begin
  Result := '';
  for var Item in IdeStringItems do
    if CompareText(Item.Name, AName) = 0 then
      Exit(SRes(Item.Res));
end;

initialization
  RegisterLangStrings('IdeStrings', IdeStringItems);
end.
