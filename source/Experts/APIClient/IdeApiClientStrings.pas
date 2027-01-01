unit IdeApiClientStrings;

{ The texts of the API client (Tools > API Client) in Korean; the other languages are in lang\<code>.lang beside it. }

interface

resourcestring
  SApiViewEnv = '환경';
  SApiViewNoEnv = '(환경 없음)';
  SApiViewCollections = '컬렉션';
  SApiViewHistory = '기록';
  SApiViewUrl = 'URL';
  SApiViewSend = '보내기';
  SApiViewCancel = '취소';
  SApiViewQuery = '쿼리';
  SApiViewHeaders = '헤더';
  SApiViewBody = '본문';
  SApiViewAuth = '인증';
  SApiViewChecks = '검사';
  SApiViewCaptures = '추출';
  SApiViewVariables = '변수';
  SApiViewCookies = '쿠키';
  SApiViewResults = '검사 결과';
  SApiViewImage = '이미지';
  SApiViewOptions = '옵션';
  SApiViewContentType = 'Content-Type';
  SApiViewNewRequest = '새 요청';
  SApiViewNewFolder = '새 폴더';
  SApiViewNewCollection = '새 컬렉션';
  SApiViewNewEnvironment = '새 환경';
  SApiViewEditEnvironments = '환경 편집';
  SApiViewRename = '이름 변경';
  SApiViewDuplicate = '복제';
  SApiViewDelete = '삭제';
  SApiViewOpenItem = '열기';
  SApiViewRunAll = '실행';
  SApiViewStop = '중지';
  SApiViewCopyOf = '%s 복사본';
  SApiViewCopyBody = '본문 복사';
  SApiViewSaveBody = '본문을 파일로 저장';
  SApiViewFind = '찾기';
  SApiViewRawBody = '원문 보기';
  SApiViewCopyAs = '다른 형식으로 복사';
  SApiViewCopyCurl = 'curl 로 복사';
  SApiViewCopyPascal = 'Pascal 코드로 복사';
  SApiViewLogs = '이 요청의 서버 로그 보기';
  SApiViewAsText = '텍스트로 편집';
  SApiViewSending = '보내는 중… %s %s';
  SApiViewSent = '%d %s · %d ms · %s';
  SApiViewFirstByte = '첫 바이트 %d ms';
  SApiViewHops = '리다이렉트 %d번';
  SApiViewCut = '앞 %s 만 표시';
  SApiViewFailed = '보내지 못했습니다: %s';
  SApiViewMissing = '값이 없는 변수: %s';
  SApiViewCurlImported = 'curl 을 가져왔습니다: %s';
  SApiViewCurlFailed = 'curl 을 읽지 못했습니다: %s';
  SApiViewCurlCopied = 'curl 명령을 복사했습니다.';
  SApiViewPascalCopied = 'Pascal 코드를 복사했습니다.';
  SApiViewSaved = '저장했습니다: %s';
  SApiViewOpened = '열었습니다: %s (환경 %d개)';
  SApiViewImported = '가져왔습니다: %s (요청 %d개)';
  SApiViewEnvImported = '환경을 가져왔습니다: %s';
  SApiViewImportFailed = '가져오지 못했습니다: %s';
  SApiViewSecret = '주의: %s';
  SApiViewExposed = '%s 이 .gitignore 에 없습니다. 비밀 값이 저장소에 들어갈 수 있습니다.';
  SApiViewNoRequest = '요청을 고르십시오.';
  SApiViewAuthToken = '토큰';
  SApiViewAuthUser = '사용자';
  SApiViewAuthPassword = '비밀번호';
  SApiViewAuthTokenUrl = '토큰 URL';
  SApiViewAuthClientId = '클라이언트 ID';
  SApiViewAuthClientSecret = '클라이언트 비밀';
  SApiViewAuthScope = '범위';
  SApiViewAuthKeyName = '키 이름';
  SApiViewAuthKey = '키';
  SApiViewAuthPlace = '위치';
  SApiViewAuthInHeader = '헤더';
  SApiViewAuthInQuery = '쿼리';
  SApiViewAuthInherit = '상속';
  SApiViewAuthNone = '없음';
  SApiViewAuthApiKey = 'API 키';
  SApiViewAuthFrom = '%s: %s';
  SApiViewBodyNone = '없음';
  SApiViewBodyForm = '폼';
  SApiViewBodyRaw = '텍스트';
  SApiViewBodyFile = '파일';
  SApiViewFormat = 'JSON 정리';
  SApiViewChooseFile = '파일 선택';
  SApiViewName = '이름';
  SApiViewValue = '값';
  SApiViewKind = '종류';
  SApiViewIsText = '텍스트';
  SApiViewIsFile = '파일';
  SApiViewIsSecret = '비밀';
  SApiViewOrigin = '출처';
  SApiViewOriginNone = '없음';
  SApiViewOriginDynamic = '동적';
  SApiViewOriginCaptured = '추출한 값';
  SApiViewOriginEnv = '환경';
  SApiViewOriginCollection = '컬렉션';
  SApiViewSubject = '대상';
  SApiViewPath = '경로·이름';
  SApiViewTest = '조건';
  SApiViewStatus = '상태';
  SApiViewTime = '시간(ms)';
  SApiViewHeader = '헤더';
  SApiViewCookie = '쿠키';
  SApiViewPattern = '본문 정규식';
  SApiViewContains = '포함';
  SApiViewMatches = '정규식';
  SApiViewExists = '있음';
  SApiViewIsMissing = '없음';
  SApiViewSaveAs = '변수';
  SApiViewActual = '실제 값';
  SApiViewResult = '결과';
  SApiViewPassed = '통과';
  SApiViewNotPassed = '실패';
  SApiViewDomain = '도메인';
  SApiViewCookiePath = '경로';
  SApiViewExpires = '만료';
  SApiViewSession = '세션';
  SApiViewRequest = '요청';
  SApiViewMessage = '메시지';
  SApiViewStopOnFailure = '실패하면 중지';
  SApiViewRunning = '%d / %d';
  SApiViewRunDone = '통과 %d, 실패 %d · %d ms';
  SApiViewRunTitle = '실행: %s';
  SApiViewTimeout = '시간 제한(초)';
  SApiViewRedirects = '리다이렉트 따라가기';
  SApiViewKeepCookies = '쿠키 보관';
  SApiViewClearCookies = '쿠키 지우기';
  SApiViewVerify = '인증서 검증';
  SApiViewNoVerify = '인증서 검증 꺼짐';
  SApiViewProxy = '프록시';
  SApiViewProxyDefault = '기본';
  SApiViewProxyNone = '없음';
  SApiViewProxyCustom = '직접 지정';
  SApiViewAuthority = '인증 기관(PEM)';
  SApiViewClearHistory = '기록 지우기';
  SApiViewAskDelete = '«%s» 을(를) 삭제할까요?';
  SApiViewAskClearHistory = '기록을 모두 지울까요?';
  SApiViewNameTaken = '이미 있거나 쓸 수 없는 이름입니다: %s';
  SApiViewNotSaved = '저장하지 못했습니다: %s';
  SApiViewFileSaved = '파일로 저장했습니다: %s';
  SApiViewMoveTo = '폴더로 이동';
  SApiViewRunResults = '실행 결과';
  SApiViewMethod = '메서드';
  SApiViewGraphQLVariables = 'GraphQL 변수(JSON)';
  SApiWindowTitle = 'API 클라이언트';
  SApiWindowNew = '새 컬렉션';
  SApiWindowOpen = '컬렉션 열기';
  SApiWindowSave = '저장';
  SApiWindowSaveAs = '다른 이름으로 저장';
  SApiWindowImportFile = 'Postman·OpenAPI 파일 가져오기';
  SApiWindowImportCurl = '클립보드의 curl 가져오기';
  SApiWindowFilter = 'API 컬렉션 (*.lumiapi)|*.lumiapi';
  SApiWindowImportFilter = 'Postman, OpenAPI (*.json;*.yaml;*.yml)|*.json;*.yaml;*.yml';
  SApiWindowNotImported = 'Postman 이나 OpenAPI 3 파일로 읽지 못했습니다: %s';
  SApiWindowNoCurl = '클립보드에 curl 명령이 없습니다';
  SApiWindowAskSave = '%s 의 바뀐 내용을 저장할까요?';

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

var
  ApiViewStringItems: array[0..152] of TResStringItem = (
    (Res: @SApiViewEnv; Name: 'SApiViewEnv'),
    (Res: @SApiViewNoEnv; Name: 'SApiViewNoEnv'),
    (Res: @SApiViewCollections; Name: 'SApiViewCollections'),
    (Res: @SApiViewHistory; Name: 'SApiViewHistory'),
    (Res: @SApiViewUrl; Name: 'SApiViewUrl'),
    (Res: @SApiViewSend; Name: 'SApiViewSend'),
    (Res: @SApiViewCancel; Name: 'SApiViewCancel'),
    (Res: @SApiViewQuery; Name: 'SApiViewQuery'),
    (Res: @SApiViewHeaders; Name: 'SApiViewHeaders'),
    (Res: @SApiViewBody; Name: 'SApiViewBody'),
    (Res: @SApiViewAuth; Name: 'SApiViewAuth'),
    (Res: @SApiViewChecks; Name: 'SApiViewChecks'),
    (Res: @SApiViewCaptures; Name: 'SApiViewCaptures'),
    (Res: @SApiViewVariables; Name: 'SApiViewVariables'),
    (Res: @SApiViewCookies; Name: 'SApiViewCookies'),
    (Res: @SApiViewResults; Name: 'SApiViewResults'),
    (Res: @SApiViewImage; Name: 'SApiViewImage'),
    (Res: @SApiViewOptions; Name: 'SApiViewOptions'),
    (Res: @SApiViewContentType; Name: 'SApiViewContentType'),
    (Res: @SApiViewNewRequest; Name: 'SApiViewNewRequest'),
    (Res: @SApiViewNewFolder; Name: 'SApiViewNewFolder'),
    (Res: @SApiViewNewCollection; Name: 'SApiViewNewCollection'),
    (Res: @SApiViewNewEnvironment; Name: 'SApiViewNewEnvironment'),
    (Res: @SApiViewEditEnvironments; Name: 'SApiViewEditEnvironments'),
    (Res: @SApiViewRename; Name: 'SApiViewRename'),
    (Res: @SApiViewDuplicate; Name: 'SApiViewDuplicate'),
    (Res: @SApiViewDelete; Name: 'SApiViewDelete'),
    (Res: @SApiViewOpenItem; Name: 'SApiViewOpenItem'),
    (Res: @SApiViewRunAll; Name: 'SApiViewRunAll'),
    (Res: @SApiViewStop; Name: 'SApiViewStop'),
    (Res: @SApiViewCopyOf; Name: 'SApiViewCopyOf'),
    (Res: @SApiViewCopyBody; Name: 'SApiViewCopyBody'),
    (Res: @SApiViewSaveBody; Name: 'SApiViewSaveBody'),
    (Res: @SApiViewFind; Name: 'SApiViewFind'),
    (Res: @SApiViewRawBody; Name: 'SApiViewRawBody'),
    (Res: @SApiViewCopyAs; Name: 'SApiViewCopyAs'),
    (Res: @SApiViewCopyCurl; Name: 'SApiViewCopyCurl'),
    (Res: @SApiViewCopyPascal; Name: 'SApiViewCopyPascal'),
    (Res: @SApiViewLogs; Name: 'SApiViewLogs'),
    (Res: @SApiViewAsText; Name: 'SApiViewAsText'),
    (Res: @SApiViewSending; Name: 'SApiViewSending'),
    (Res: @SApiViewSent; Name: 'SApiViewSent'),
    (Res: @SApiViewFirstByte; Name: 'SApiViewFirstByte'),
    (Res: @SApiViewHops; Name: 'SApiViewHops'),
    (Res: @SApiViewCut; Name: 'SApiViewCut'),
    (Res: @SApiViewFailed; Name: 'SApiViewFailed'),
    (Res: @SApiViewMissing; Name: 'SApiViewMissing'),
    (Res: @SApiViewCurlImported; Name: 'SApiViewCurlImported'),
    (Res: @SApiViewCurlFailed; Name: 'SApiViewCurlFailed'),
    (Res: @SApiViewCurlCopied; Name: 'SApiViewCurlCopied'),
    (Res: @SApiViewPascalCopied; Name: 'SApiViewPascalCopied'),
    (Res: @SApiViewSaved; Name: 'SApiViewSaved'),
    (Res: @SApiViewOpened; Name: 'SApiViewOpened'),
    (Res: @SApiViewImported; Name: 'SApiViewImported'),
    (Res: @SApiViewEnvImported; Name: 'SApiViewEnvImported'),
    (Res: @SApiViewImportFailed; Name: 'SApiViewImportFailed'),
    (Res: @SApiViewSecret; Name: 'SApiViewSecret'),
    (Res: @SApiViewExposed; Name: 'SApiViewExposed'),
    (Res: @SApiViewNoRequest; Name: 'SApiViewNoRequest'),
    (Res: @SApiViewAuthToken; Name: 'SApiViewAuthToken'),
    (Res: @SApiViewAuthUser; Name: 'SApiViewAuthUser'),
    (Res: @SApiViewAuthPassword; Name: 'SApiViewAuthPassword'),
    (Res: @SApiViewAuthTokenUrl; Name: 'SApiViewAuthTokenUrl'),
    (Res: @SApiViewAuthClientId; Name: 'SApiViewAuthClientId'),
    (Res: @SApiViewAuthClientSecret; Name: 'SApiViewAuthClientSecret'),
    (Res: @SApiViewAuthScope; Name: 'SApiViewAuthScope'),
    (Res: @SApiViewAuthKeyName; Name: 'SApiViewAuthKeyName'),
    (Res: @SApiViewAuthKey; Name: 'SApiViewAuthKey'),
    (Res: @SApiViewAuthPlace; Name: 'SApiViewAuthPlace'),
    (Res: @SApiViewAuthInHeader; Name: 'SApiViewAuthInHeader'),
    (Res: @SApiViewAuthInQuery; Name: 'SApiViewAuthInQuery'),
    (Res: @SApiViewAuthInherit; Name: 'SApiViewAuthInherit'),
    (Res: @SApiViewAuthNone; Name: 'SApiViewAuthNone'),
    (Res: @SApiViewAuthApiKey; Name: 'SApiViewAuthApiKey'),
    (Res: @SApiViewAuthFrom; Name: 'SApiViewAuthFrom'),
    (Res: @SApiViewBodyNone; Name: 'SApiViewBodyNone'),
    (Res: @SApiViewBodyForm; Name: 'SApiViewBodyForm'),
    (Res: @SApiViewBodyRaw; Name: 'SApiViewBodyRaw'),
    (Res: @SApiViewBodyFile; Name: 'SApiViewBodyFile'),
    (Res: @SApiViewFormat; Name: 'SApiViewFormat'),
    (Res: @SApiViewChooseFile; Name: 'SApiViewChooseFile'),
    (Res: @SApiViewName; Name: 'SApiViewName'),
    (Res: @SApiViewValue; Name: 'SApiViewValue'),
    (Res: @SApiViewKind; Name: 'SApiViewKind'),
    (Res: @SApiViewIsText; Name: 'SApiViewIsText'),
    (Res: @SApiViewIsFile; Name: 'SApiViewIsFile'),
    (Res: @SApiViewIsSecret; Name: 'SApiViewIsSecret'),
    (Res: @SApiViewOrigin; Name: 'SApiViewOrigin'),
    (Res: @SApiViewOriginNone; Name: 'SApiViewOriginNone'),
    (Res: @SApiViewOriginDynamic; Name: 'SApiViewOriginDynamic'),
    (Res: @SApiViewOriginCaptured; Name: 'SApiViewOriginCaptured'),
    (Res: @SApiViewOriginEnv; Name: 'SApiViewOriginEnv'),
    (Res: @SApiViewOriginCollection; Name: 'SApiViewOriginCollection'),
    (Res: @SApiViewSubject; Name: 'SApiViewSubject'),
    (Res: @SApiViewPath; Name: 'SApiViewPath'),
    (Res: @SApiViewTest; Name: 'SApiViewTest'),
    (Res: @SApiViewStatus; Name: 'SApiViewStatus'),
    (Res: @SApiViewTime; Name: 'SApiViewTime'),
    (Res: @SApiViewHeader; Name: 'SApiViewHeader'),
    (Res: @SApiViewCookie; Name: 'SApiViewCookie'),
    (Res: @SApiViewPattern; Name: 'SApiViewPattern'),
    (Res: @SApiViewContains; Name: 'SApiViewContains'),
    (Res: @SApiViewMatches; Name: 'SApiViewMatches'),
    (Res: @SApiViewExists; Name: 'SApiViewExists'),
    (Res: @SApiViewIsMissing; Name: 'SApiViewIsMissing'),
    (Res: @SApiViewSaveAs; Name: 'SApiViewSaveAs'),
    (Res: @SApiViewActual; Name: 'SApiViewActual'),
    (Res: @SApiViewResult; Name: 'SApiViewResult'),
    (Res: @SApiViewPassed; Name: 'SApiViewPassed'),
    (Res: @SApiViewNotPassed; Name: 'SApiViewNotPassed'),
    (Res: @SApiViewDomain; Name: 'SApiViewDomain'),
    (Res: @SApiViewCookiePath; Name: 'SApiViewCookiePath'),
    (Res: @SApiViewExpires; Name: 'SApiViewExpires'),
    (Res: @SApiViewSession; Name: 'SApiViewSession'),
    (Res: @SApiViewRequest; Name: 'SApiViewRequest'),
    (Res: @SApiViewMessage; Name: 'SApiViewMessage'),
    (Res: @SApiViewStopOnFailure; Name: 'SApiViewStopOnFailure'),
    (Res: @SApiViewRunning; Name: 'SApiViewRunning'),
    (Res: @SApiViewRunDone; Name: 'SApiViewRunDone'),
    (Res: @SApiViewRunTitle; Name: 'SApiViewRunTitle'),
    (Res: @SApiViewTimeout; Name: 'SApiViewTimeout'),
    (Res: @SApiViewRedirects; Name: 'SApiViewRedirects'),
    (Res: @SApiViewKeepCookies; Name: 'SApiViewKeepCookies'),
    (Res: @SApiViewClearCookies; Name: 'SApiViewClearCookies'),
    (Res: @SApiViewVerify; Name: 'SApiViewVerify'),
    (Res: @SApiViewNoVerify; Name: 'SApiViewNoVerify'),
    (Res: @SApiViewProxy; Name: 'SApiViewProxy'),
    (Res: @SApiViewProxyDefault; Name: 'SApiViewProxyDefault'),
    (Res: @SApiViewProxyNone; Name: 'SApiViewProxyNone'),
    (Res: @SApiViewProxyCustom; Name: 'SApiViewProxyCustom'),
    (Res: @SApiViewAuthority; Name: 'SApiViewAuthority'),
    (Res: @SApiViewClearHistory; Name: 'SApiViewClearHistory'),
    (Res: @SApiViewAskDelete; Name: 'SApiViewAskDelete'),
    (Res: @SApiViewAskClearHistory; Name: 'SApiViewAskClearHistory'),
    (Res: @SApiViewNameTaken; Name: 'SApiViewNameTaken'),
    (Res: @SApiViewNotSaved; Name: 'SApiViewNotSaved'),
    (Res: @SApiViewFileSaved; Name: 'SApiViewFileSaved'),
    (Res: @SApiViewMoveTo; Name: 'SApiViewMoveTo'),
    (Res: @SApiViewRunResults; Name: 'SApiViewRunResults'),
    (Res: @SApiViewMethod; Name: 'SApiViewMethod'),
    (Res: @SApiViewGraphQLVariables; Name: 'SApiViewGraphQLVariables'),
    (Res: @SApiWindowTitle; Name: 'SApiWindowTitle'),
    (Res: @SApiWindowNew; Name: 'SApiWindowNew'),
    (Res: @SApiWindowOpen; Name: 'SApiWindowOpen'),
    (Res: @SApiWindowSave; Name: 'SApiWindowSave'),
    (Res: @SApiWindowSaveAs; Name: 'SApiWindowSaveAs'),
    (Res: @SApiWindowImportFile; Name: 'SApiWindowImportFile'),
    (Res: @SApiWindowImportCurl; Name: 'SApiWindowImportCurl'),
    (Res: @SApiWindowFilter; Name: 'SApiWindowFilter'),
    (Res: @SApiWindowImportFilter; Name: 'SApiWindowImportFilter'),
    (Res: @SApiWindowNotImported; Name: 'SApiWindowNotImported'),
    (Res: @SApiWindowNoCurl; Name: 'SApiWindowNoCurl'),
    (Res: @SApiWindowAskSave; Name: 'SApiWindowAskSave')
  );

initialization
  RegisterLangStrings('IdeApiClientStrings', ApiViewStringItems);

finalization
  UnregisterLangStrings(ApiViewStringItems);

end.
