# 런처

앱을 GitHub 릴리스로 업데이트하는 작은 프로그램이다. 앱이 새 버전을 알리고, 사용자가 업데이트를 고르면 런처가 받아서 교체한 뒤 앱을 다시 띄운다. 앱마다 `RunLauncher`를 부르는 몇 줄짜리 런처를 따로 만들고 실제 동작은 `src`의 유닛을 함께 쓴다. 런처는 DLL 없이 혼자 동작한다(약 2.4 MB).

## 앱에 붙이기

```
pwsh new-launcher.ps1 <앱 프로젝트 폴더> -Repository owner/repo [-TagPrefix myapp-v] [-Files a.dll,data] [-PublicKey ...]
```

앱 폴더에 `launcher\`가 생긴다. 런처 소스와 프로젝트, 배포할 파일 목록인 `publish.json`이 들어 있고 아이콘은 앱의 것을 쓴다. 앱의 `.lumiproj`에는 버전이 있어야 한다.

```json
"versionInfo": { "version": "1.0.0" }
```

앱 프로젝트의 `paths`에 lumiStudio의 `tools/launcher/src`를 더하고 `Launcher.Prompt`를 쓴다.

```pascal
Chip := TUpdateChip.Create(Self);        // 원하는 자리에 둔다. 새 버전이 있을 때만 보인다
WatchForUpdate(Settings.CheckUpdates);   // 메인 창이 뜬 뒤 한 번
AskForUpdate;                            // 메뉴의 "업데이트 확인"
```

`UpdateParameters`에 함수를 넣으면 다시 시작할 때 그 결과를 명령줄로 넘긴다. 열어 둔 파일을 다시 열 때 쓴다. 적용 예는 `samples\lumiZip`이다.

칩 대신 앱의 화면에 새 버전을 보이려면 `UpdateVersion`(건너뛰지 않은 새 버전, 없으면 빈 문자열)을 `OnUpdateChange` 이벤트에서 읽는다.

화면을 직접 만들려면 `Launcher.Client`를 쓴다.

| 이름 | 하는 일 |
|---|---|
| `CheckForUpdate` | 릴리스를 확인하고 결과를 메인 스레드로 알린다. 받지는 않는다 |
| `SkipVersion` | 이 버전을 다시 알리지 않는다 |
| `TUpdateDownload` | 새 버전을 받아 준비한다. 진행률을 알 수 있고 멈출 수 있다 |
| `RestartToUpdate` | 런처를 띄운다. 이어서 앱을 닫으면 새 버전으로 다시 시작한다 |
| `UpdateAfterExit` | 앱이 끝난 뒤 새 버전을 적용한다. 다시 시작하지는 않는다 |
| `DiscardReady` | 받아 둔 버전을 버린다 |
| `TakeUpdateResult` | 지난 업데이트가 어떻게 됐는지 한 번 알려 준다 |

문구는 한국어와 영어가 들어 있다. 앱 안의 화면은 앱의 언어(`ChangeLanguage`)를 따르고, 런처의 창은 앱이 뜨기 전이라 Windows 표시 언어를 따른다. 다른 말로 바꾸거나 다른 언어를 더하려면 앱의 언어 파일에 `Launcher.Texts.<이름>=`으로 적는다. 이름은 `Launcher.Texts.pas`에 있다.

런처 없이 실행하면(IDE에서 실행할 때 등) 아무 일도 하지 않는다.

앱 코드를 고칠 수 없으면 런처의 `Settings.Silent`를 켠다. 묻지 않고 받아 두었다가 다음 시작 때 바꾼다. 이때는 앱을 런처로 시작해야 한다.

## 배포

```
pwsh publish.ps1 <앱 프로젝트 폴더>            빌드해서 out\release 에 zip 을 만든다
pwsh publish.ps1 <앱 프로젝트 폴더> -Upload    GitHub 릴리스까지 만든다 (gh 로그인 필요)
```

`-Upload`는 커밋하지 않은 변경이 있거나, 커밋을 푸시하지 않았거나, 같은 태그가 이미 있으면 멈춘다. 만들어진 zip은 처음 받는 사람도 그대로 쓴다. 풀어서 맨 위의 exe를 실행하면 된다.

- 태그는 `<TagPrefix><버전>`, 파일은 `<AssetPrefix>-<버전>.zip`이다. 접두어가 앱마다 다르면 한 저장소에서 여러 앱을 배포할 수 있다.
- 초안과 시험판(pre-release), `1.2.0-beta` 같은 태그는 받지 않는다.
- 릴리스 목록은 최근 100개까지 본다.
- 공개 저장소만 된다.
- `publish.json`의 `"prepare"`에는 빌드가 만들지 않는 파일(도움말 등)을 만드는 프로젝트의 PowerShell 스크립트를 적는다. 빌드한 뒤 `files`를 모으기 전에 실행한다.
- `publish.json`에 `"keepReleases": 2`를 넣으면 게시한 뒤 이 앱의 최신 릴리스 2개만 남기고 지운다. git 태그는 남는다. 다른 앱의 릴리스와 초안, 시험판은 건드리지 않는다.

### 설치 파일

`publish.json`에 `installer`를 넣으면 `<AssetPrefix>-setup-<버전>.exe`도 만든다. Inno Setup 6이 필요하다.

```json
"installer": { "id": "MyCompany.MyApp", "publisher": "MyCompany" }
```

- `id`는 제품마다 하나이고 나중에 바꾸지 않는다.
- 기본은 관리자 권한 없이 `%LOCALAPPDATA%\Programs`에 설치한다. 쓸 수 없는 폴더(`Program Files` 등)를 고르면 관리자 권한을 받아 모든 사용자용으로 설치한다. 업데이트는 그 뒤로 런처가 맡는다. 새 설치 파일을 덮어 설치해도 된다.
- 앱에 필요한 작업은 앱의 `launcher\installer.iss`에 쓴다. 공통 스크립트에 이어 붙는다. 예는 `samples\lumiZip`에 있다.
- 업데이트 뒤에도 Windows의 앱 목록에는 처음 설치한 버전이 보인다.
- `-TrialInstaller`는 시험용 설치 파일을 만든다. 파일만 복사하고 레지스트리와 시작 메뉴에는 아무것도 남기지 않는다.

## 설치 폴더

```
MyApp.exe            런처. 실행하면 앱을 시작한다
app\                 앱과 release.json(버전)
update\ready\        받아 둔 새 버전
update\old\          바로 전 버전
update\state.json    마지막 확인 시각, 시작되지 않아 되돌린 버전
update\newest.json   마지막으로 확인한 릴리스
update\skipped.txt   사용자가 건너뛴 버전
update\launcher.log  업데이트 기록과 오류
```

바로 가기와 파일 연결은 `app\`의 앱을 바로 가리켜도 된다. 경로는 업데이트해도 바뀌지 않는다. 업데이트하면 `app\`이 통째로 바뀌므로 설정이나 사용자 파일은 `%APPDATA%` 같은 다른 곳에 두어야 한다.

## 동작

1. 앱이 뜬 뒤 런처를 불러 릴리스를 확인한다. 앱을 켤 때마다, 켜 둔 동안에는 한 시간마다 확인한다. GitHub 조회 한도 때문에 확인 사이에는 적어도 5분(`CheckMinutes`)을 둔다. 자동 확인이 실패하면 로그에만 남긴다.
2. 새 버전이 있으면 칩이 나타난다. 누르면 버전과 릴리스 노트가 적힌 카드가 열리고 **업데이트**, **보류**, **건너뛰기** 가운데 고른다.
3. **업데이트**를 누르면 런처가 받아서 검증하고 `ready`에 푼다. 그동안 앱은 그대로 떠 있다.
4. 준비되면 **지금 다시 시작**, **종료할 때 적용**, **적용 취소**를 묻는다.
5. 앱이 끝나면 런처가 `app`을 `old`로, `ready\app`을 `app`으로 이름을 바꾼다. 런처도 새것으로 바뀐다. 앱이 다시 뜨면 결과를 알린다.

- 앱의 다른 창이 열려 있으면 바꾸지 않고 이전 버전으로 다시 시작한다. 받아 둔 버전은 남는다.
- 새 버전이 시작되지 않거나 10초 안에 시스템 오류로 죽으면 이전 버전으로 되돌리고 그 버전은 다시 받지 않는다. 시작한 뒤의 오동작은 알아채지 못한다.
- 교체 도중에 꺼져도 다음 시작 때 마저 하거나 되돌린다.
- `app\`이 없으면 진행 창을 띄우고 내려받는다. 그래서 런처 exe 하나만 배포해도 된다.
- 런처 폴더에 쓸 수 없으면(`Program Files` 등) `update\`의 기록과 받은 파일을 `%LOCALAPPDATA%\lumi-launcher\<폴더 이름>-<해시>\`에 둔다. 교체할 때만 런처가 관리자 권한으로 자신을 다시 띄운다. 이 런처는 받은 zip을 `Program Files` 안으로 복사한 뒤 릴리스의 해시(와 서명)를 다시 확인한다. 사용자가 권한을 거절하면 이전 버전으로 시작하고 받아 둔 버전은 남는다. `Silent`는 물을 수 없으므로 이런 폴더에서는 업데이트하지 않는다.
- 업데이트마다 전체 zip을 받는다.

## 보안

- HTTPS로만 받고 GitHub이 알려 주는 SHA-256과 크기가 맞아야 쓴다. 현재보다 낮은 버전은 받지 않는다.
- 압축 안의 경로가 폴더 밖을 가리키면 거부한다.
- GitHub 계정이나 토큰을 빼앗기는 경우까지 막으려면 서명을 쓴다. 공개 키를 넣은 런처는 서명이 없거나 맞지 않는 릴리스를 받지 않는다.

```
lumi build tool
bin\launchertool.exe keygen <키 파일>          공개 키를 출력한다. 런처의 PublicKey 에 넣는다
pwsh publish.ps1 <앱 폴더> -KeyFile <키 파일>   또는 환경 변수 LUMI_UPDATE_KEY
```

키 파일은 저장소에 넣지 말고 따로 백업한다. 잃어버리면 이미 배포한 런처에 업데이트를 보낼 수 없다.

## 시험

```
lumi build tool
lumi build tests\launcher
lumi build tests\app
python -I tests\run.py
```

로컬 서버가 GitHub을 대신한다. 서버 주소를 바꾸는 기능은 `LAUNCHER_TEST`로 빌드한 시험용 런처에만 있다.
