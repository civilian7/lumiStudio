unit IdeTaskStrings;

{ The texts of the task board (Project > Task Board) in Korean; the other languages are in lang\<code>.lang beside it. }

interface

resourcestring
  SBoardTitle = '작업 보드';
  SBoardNew = '새 작업';
  SBoardEdit = '작업 편집';
  SBoardOpenFile = '파일 열기';
  SBoardRefresh = '새로 고침';
  SBoardFinish = '검증하고 완료';
  SBoardSearch = '작업 찾기';
  SBoardNoProject = '열린 프로젝트가 없습니다.';
  SBoardCount = '작업 %d개 · %s';
  SBoardProblems = '읽지 못한 파일 %d개: %s';
  SBoardWaits = '대기: %s';
  SBoardFinished = '%s: 검증을 통과해 완료했습니다.';
  SBoardNotVerified = '%s: 검증에서 문제 %d개가 나와 완료하지 않았습니다.';
  SBoardFilesChanged = '다른 프로그램이 작업 파일을 바꿔 다시 읽었습니다. 한 번 더 옮기십시오.';
  SBoardApprove = '승인';
  SBoardReject = '반려';
  SBoardReason = '고칠 점:';
  SBoardFeature = '기능';
  SBoardProgress = '진척';
  SBoardAllTasks = '전체';
  SBoardNoFeature = '기능 없음';
  SBoardFeatureNew = '새 기능';
  SBoardFeatureEdit = '기능 편집';
  SBoardFeatureArchive = '기능 보관';
  SBoardMyTurn = '내 차례';
  SBoardAnswer = '질문에 답하기';
  SBoardQuestion = '질문: %s';
  SBoardArchived = '%s: 보관했습니다.';
  SBoardGoal = '프로젝트 목표';
  SBoardGuide = 'AGENTS.md에 AI 작업 순서 넣기';
  SBoardGuidePut = 'AGENTS.md에 AI 작업 순서를 넣었습니다.';
  SBoardGuideThere = 'AGENTS.md에 AI 작업 순서가 이미 있습니다.';
  SProblemNeedsTitle = '제목을 적으십시오.';
  SProblemNeedsSpec = '%s: 설명과 완료 조건을 먼저 적으십시오.';
  SProblemWaits = '%s: 먼저 끝나야 하는 작업이 있습니다: %s';
  SProblemOpenChecks = '%s: 남은 완료 조건이 있습니다: %s';
  SProblemChangedOutside = '%s: 다른 프로그램이 파일을 바꿨습니다. 새로 고치고 다시 하십시오.';
  SProblemUnknownTask = '%s 작업이 없습니다.';
  SProblemCircle = '%s: %s 작업이 이 작업을 기다리므로 선행 작업으로 지정할 수 없습니다.';
  SProblemUnknownFeature = '%s 기능이 없습니다.';
  SProblemFeatureThere = '%s: 같은 이름의 기능이 있습니다.';
  SProblemFeatureInUse = '%s: 끝나지 않은 작업이 있어 보관할 수 없습니다: %s';
  SProblemNeededByOthers = '%s: 이 작업을 기다리는 작업이 있어 보관할 수 없습니다: %s';
  STaskTitle = '제목';
  STaskStatus = '상태';
  STaskPriority = '우선순위';
  STaskAssignees = '담당';
  STaskLabels = '레이블';
  STaskDependencies = '선행 작업';
  STaskDescription = '설명';
  STaskCriteria = '완료 조건';
  STaskDoneDefinition = '공통 완료 조건';
  STaskPlan = '계획';
  STaskNotes = '메모';
  STaskQuestions = '질문과 답';
  STaskSummary = '결과';
  STaskCheckAdd = '조건 추가';
  STaskCheckEdit = '조건 편집';
  STaskCheckDelete = '조건 삭제';

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

var
  TaskStringItems: array[0..58] of TResStringItem = (
    (Res: @SBoardTitle; Name: 'SBoardTitle'),
    (Res: @SBoardNew; Name: 'SBoardNew'),
    (Res: @SBoardEdit; Name: 'SBoardEdit'),
    (Res: @SBoardOpenFile; Name: 'SBoardOpenFile'),
    (Res: @SBoardRefresh; Name: 'SBoardRefresh'),
    (Res: @SBoardFinish; Name: 'SBoardFinish'),
    (Res: @SBoardSearch; Name: 'SBoardSearch'),
    (Res: @SBoardNoProject; Name: 'SBoardNoProject'),
    (Res: @SBoardCount; Name: 'SBoardCount'),
    (Res: @SBoardProblems; Name: 'SBoardProblems'),
    (Res: @SBoardWaits; Name: 'SBoardWaits'),
    (Res: @SBoardFinished; Name: 'SBoardFinished'),
    (Res: @SBoardNotVerified; Name: 'SBoardNotVerified'),
    (Res: @SBoardFilesChanged; Name: 'SBoardFilesChanged'),
    (Res: @SBoardApprove; Name: 'SBoardApprove'),
    (Res: @SBoardReject; Name: 'SBoardReject'),
    (Res: @SBoardReason; Name: 'SBoardReason'),
    (Res: @SBoardFeature; Name: 'SBoardFeature'),
    (Res: @SBoardProgress; Name: 'SBoardProgress'),
    (Res: @SBoardAllTasks; Name: 'SBoardAllTasks'),
    (Res: @SBoardNoFeature; Name: 'SBoardNoFeature'),
    (Res: @SBoardFeatureNew; Name: 'SBoardFeatureNew'),
    (Res: @SBoardFeatureEdit; Name: 'SBoardFeatureEdit'),
    (Res: @SBoardFeatureArchive; Name: 'SBoardFeatureArchive'),
    (Res: @SBoardMyTurn; Name: 'SBoardMyTurn'),
    (Res: @SBoardAnswer; Name: 'SBoardAnswer'),
    (Res: @SBoardQuestion; Name: 'SBoardQuestion'),
    (Res: @SBoardArchived; Name: 'SBoardArchived'),
    (Res: @SBoardGoal; Name: 'SBoardGoal'),
    (Res: @SBoardGuide; Name: 'SBoardGuide'),
    (Res: @SBoardGuidePut; Name: 'SBoardGuidePut'),
    (Res: @SBoardGuideThere; Name: 'SBoardGuideThere'),
    (Res: @SProblemNeedsTitle; Name: 'SProblemNeedsTitle'),
    (Res: @SProblemNeedsSpec; Name: 'SProblemNeedsSpec'),
    (Res: @SProblemWaits; Name: 'SProblemWaits'),
    (Res: @SProblemOpenChecks; Name: 'SProblemOpenChecks'),
    (Res: @SProblemChangedOutside; Name: 'SProblemChangedOutside'),
    (Res: @SProblemUnknownTask; Name: 'SProblemUnknownTask'),
    (Res: @SProblemCircle; Name: 'SProblemCircle'),
    (Res: @SProblemUnknownFeature; Name: 'SProblemUnknownFeature'),
    (Res: @SProblemFeatureThere; Name: 'SProblemFeatureThere'),
    (Res: @SProblemFeatureInUse; Name: 'SProblemFeatureInUse'),
    (Res: @SProblemNeededByOthers; Name: 'SProblemNeededByOthers'),
    (Res: @STaskTitle; Name: 'STaskTitle'),
    (Res: @STaskStatus; Name: 'STaskStatus'),
    (Res: @STaskPriority; Name: 'STaskPriority'),
    (Res: @STaskAssignees; Name: 'STaskAssignees'),
    (Res: @STaskLabels; Name: 'STaskLabels'),
    (Res: @STaskDependencies; Name: 'STaskDependencies'),
    (Res: @STaskDescription; Name: 'STaskDescription'),
    (Res: @STaskCriteria; Name: 'STaskCriteria'),
    (Res: @STaskDoneDefinition; Name: 'STaskDoneDefinition'),
    (Res: @STaskPlan; Name: 'STaskPlan'),
    (Res: @STaskNotes; Name: 'STaskNotes'),
    (Res: @STaskQuestions; Name: 'STaskQuestions'),
    (Res: @STaskSummary; Name: 'STaskSummary'),
    (Res: @STaskCheckAdd; Name: 'STaskCheckAdd'),
    (Res: @STaskCheckEdit; Name: 'STaskCheckEdit'),
    (Res: @STaskCheckDelete; Name: 'STaskCheckDelete')
  );

initialization
  RegisterLangStrings('IdeTaskStrings', TaskStringItems);

finalization
  UnregisterLangStrings(TaskStringItems);

end.
