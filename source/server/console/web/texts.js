'use strict';
// key: [Korean, English]. What the server says of a fault stays as it is, like in its log.
const TEXTS = {
  overview: ['개요', 'Overview'], services: ['서비스', 'Services'], databases: ['데이터베이스', 'Databases'],
  access: ['접속·인증', 'Access'], log: ['로그', 'Log'], history: ['변경 기록', 'History'],

  starting: ['시작하는 중', 'Starting'], running: ['실행 중', 'Running'], stopping: ['멈추는 중', 'Stopping'],
  stopped: ['멈춤', 'Stopped'], waiting: ['다시 시작을 기다리는 중', 'Waiting to start again'], notReady: ['준비되지 않음', 'Not ready'],
  start: ['시작', 'Start'], stop: ['멈춤', 'Stop'], restart: ['다시 시작', 'Restart'], leave: ['나가기', 'Leave'],
  uptime: ['켜진 지', 'Up for'], requests: ['요청', 'Requests'], clientErrors: ['4xx', '4xx'], failures: ['5xx', '5xx'],
  average: ['평균', 'Average'], longest: ['최대', 'Longest'], underWay: ['진행 중', 'Under way'], perMinute: ['최근 1분 요청', 'Requests, last minute'],
  pools: ['연결 풀', 'Connection pools'], warnings: ['경고', 'Warnings'], restarts: ['죽어서 다시 띄운 수', 'Restarts after a failure'],
  lastExit: ['마지막 종료 코드', 'Last exit code'], days: ['일', 'd'], hours: ['시간', 'h'], minutes: ['분', 'min'],

  name: ['이름', 'Name'], package: ['패키지', 'Package'], state: ['상태', 'State'], enabled: ['켜짐', 'On'], disabled: ['꺼짐', 'Off'],
  pending: ['적용 전', 'Not applied'], register: ['등록·바꾸기…', 'Add or replace…'], enable: ['켜기', 'Turn on'], disable: ['끄기', 'Turn off'],
  remove: ['제거', 'Remove'], routes: ['경로', 'Routes'], settings: ['설정', 'Settings'], method: ['메서드', 'Method'], address: ['주소', 'Address'],
  input: ['입력', 'Input'], answer: ['응답', 'Answer'], who: ['권한', 'Access'], anonymous: ['누구나', 'Anyone'], anyUser: ['로그인한 사용자', 'Signed in'],
  noServices: ['서비스가 없습니다', 'No services'], noSettings: ['이 서비스는 설정이 없습니다', 'This service has no settings'],
  noShape: ['설정의 모양을 알 수 없습니다', 'The shape of the settings is not known'], usesDatabase: ['쓰는 데이터베이스', 'Databases it uses'],
  incoming: ['새 패키지', 'New package'], shared: ['함께 둘 공유 패키지', 'Shared packages that go with it'], noIncoming: ['이 폴더에 .fpl 파일이 없습니다', 'There is no .fpl file in this folder'],
  size: ['크기', 'Size'], time: ['시각', 'Time'], addToDraft: ['등록', 'Add'], confirmRemove: ['제거할까요?', 'Remove it?'],

  kind: ['종류', 'Kind'], host: ['서버', 'Host'], port: ['포트', 'Port'], database: ['데이터베이스', 'Database'], file: ['파일', 'File'], user: ['사용자', 'User'],
  password: ['비밀번호', 'Password'], uri: ['주소', 'Address'], maxPool: ['풀 최대 수', 'Pool size'], waitSeconds: ['대기 시간(초)', 'Wait (s)'], initSql: ['연결할 때 실행할 SQL', 'SQL for a new connection'],
  add: ['추가…', 'Add…'], edit: ['고치기…', 'Edit…'], test: ['연결 확인', 'Test connections'], pool: ['사용 / 유휴 / 최대', 'In use / idle / size'], queue: ['대기', 'Waiting'],
  noDatabases: ['데이터베이스가 없습니다', 'No databases'], reached: ['연결됨', 'Connected'], notReached: ['연결 안 됨', 'Not connected'], other: ['직접 입력', 'Other'],
  usedBy: ['쓰는 서비스', 'Used by'], nameTaken: ['이미 있는 이름입니다', 'The name is there already'],

  listen: ['접속', 'Listening'], auth: ['토큰 검사', 'Tokens'], limits: ['제한', 'Limits'], cors: ['CORS', 'CORS'], jwks: ['JWKS 주소', 'JWKS address'],
  secret: ['서명 비밀', 'Signing secret'], issuer: ['발급자', 'Issuer'], audience: ['대상', 'Audience'], origins: ['허용할 출처', 'Allowed origins'], folder: ['로그 폴더', 'Log folder'],
  bodyBytes: ['본문 크기(바이트)', 'Body size (bytes)'], headerBytes: ['머리글 크기(바이트)', 'Header size (bytes)'], concurrentRequests: ['동시 요청 수', 'Requests at a time'],
  readSeconds: ['요청 수신 시간(초)', 'Time to receive a request (s)'], commandSeconds: ['DB 명령 시간(초)', 'Database command (s)'], pageRows: ['목록 최대 줄 수', 'Rows of a list'], drainSeconds: ['멈출 때 기다리는 시간(초)', 'Wait at a stop (s)'],
  secretSet: ['설정됨', 'Set'], keep: ['저장', 'Save'], toSecret: ['비밀로 옮기기', 'Move to secrets'], plainSecret: ['설정 파일에 그대로 적힌 비밀', 'Secrets written in the file itself'],

  search: ['요청 번호, 경로', 'Request number, path'], allLevels: ['모든 수준', 'All levels'], anyTime: ['전체 기간', 'Any time'], show: ['찾기', 'Find'],
  noLines: ['해당하는 줄이 없습니다', 'No lines'], noLogFolder: ['로그 폴더가 설정되지 않았습니다', 'No log folder is set'],
  lastMinutes: ['최근 10분', 'Last 10 minutes'], lastHour: ['최근 1시간', 'Last hour'], lastDay: ['최근 하루', 'Last day'], lastWeek: ['최근 7일', 'Last 7 days'],

  action: ['작업', 'Action'], changed: ['바뀐 항목', 'Changed'], result: ['결과', 'Result'], noHistory: ['아직 바꾼 것이 없습니다', 'No changes yet'],
  releases: ['판', 'Releases'], useRelease: ['이 판으로', 'Use this one'], noManifest: ['배포 목록 없음', 'No manifest'],
  undoLast: ['마지막 변경 되돌리기', 'Undo the last change'], backBefore: ['이 변경 전 설정으로', 'Back to before this'],
  done: ['적용됨', 'Applied'], checked: ['이상 없음', 'In order'], refused: ['거절됨', 'Refused'], 'taken back': ['되돌림', 'Taken back'], broken: ['되돌리지 못함', 'Not taken back'], failed: ['실패', 'Failed'],

  notApplied: ['적용 안 한 변경', 'Changes not applied'], view: ['변경 보기', 'View'], discard: ['버리기', 'Discard'], check: ['검사', 'Check'], apply: ['적용…', 'Apply…'], applyNow: ['적용하고 다시 시작', 'Apply and restart'],
  outdated: ['설정 파일이 밖에서 바뀌었습니다. 이 변경은 적용할 수 없습니다.', 'The file was changed elsewhere. These changes cannot be applied.'],
  item: ['항목', 'Item'], before: ['전', 'Before'], after: ['후', 'After'], cancel: ['취소', 'Cancel'], close: ['닫기', 'Close'], confirmDiscard: ['변경을 모두 버릴까요?', 'Discard all changes?'],
  working: ['처리하는 중', 'Working'], errors: ['오류', 'Errors'],

  door: ['서버 PC 에서 아래 명령으로 여십시오.', 'Open it with this command on the server.'], lost: ['감독이 응답하지 않습니다', 'The supervisor does not answer'],
};
