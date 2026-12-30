# 런처

앱을 GitHub 릴리스나 자체 서버에서 업데이트하는 작은 프로그램이다. 앱이 새 버전을 알리고, 사용자가 업데이트를 고르면 런처가 받아서 교체한 뒤 앱을 다시 띄운다. 앱마다 `RunLauncher`를 부르는 몇 줄짜리 런처를 따로 만들고 실제 동작은 라이브러리의 `vcllauncher` 패키지에 있는 유닛(소스는 `source\vcl\Launcher`)을 함께 쓴다. 런처는 DLL 없이 혼자 동작한다(약 2.4 MB).

## 앱에 붙이기

```
pwsh new-launcher.ps1 <앱 프로젝트 폴더> -Repository owner/repo [-TagPrefix myapp-v] [-Files a.dll,data] [-PublicKey ...]
pwsh new-launcher.ps1 <앱 프로젝트 폴더> -Server https://example.com/myapp/releases.json -PublicKey ...
```

받는 곳은 런처의 `Settings.Repository`(GitHub)와 `Settings.Server`(자체 서버) 가운데 하나 또는 둘 다이다. 자세한 내용은 아래 "자체 서버"에 있다.

앱 폴더에 `launcher\`가 생긴다. 런처 소스와 프로젝트, 배포할 파일 목록인 `publish.json`이 들어 있고 아이콘은 앱의 것을 쓴다. 앱의 `.lumiproj`에는 버전이 있어야 한다.

```json
"versionInfo": { "version": "1.0.0" }
```

앱에서 `Launcher.Prompt`를 쓴다. 유닛은 lumiStudio의 라이브러리에 들어 있어서 프로젝트의 `paths`에 더할 것이 없다. 예전에 적어 둔 `../lumi/tools/launcher/src`는 지워도 되고, 폴더가 없으면 그냥 지나친다.

```pascal
Chip := TUpdateChip.Create(Self);        // 원하는 자리에 둔다. 새 버전이 있을 때만 보인다
WatchForUpdate(Settings.CheckUpdates);   // 메인 창이 뜬 뒤 한 번
AskForUpdate;                            // 메뉴의 "업데이트 확인"
```

`UpdateParameters`에 함수를 넣으면 다시 시작할 때 그 결과를 명령줄로 넘긴다. 열어 둔 파일을 다시 열 때 쓴다. 적용 예는 `samples\lumiZip`이다.

### 프로그램 칩

캡션바에 프로그램 이름과 버전을 보이는 칩은 `Launcher.Chip`의 `TProgramChip`이다. 누르면 앱의 메뉴가 열리고 새 버전이 있으면 바탕이 깜박이며 힌트에 그 버전이 나온다. 런처 없이 실행하면 이름과 버전만 보인다.

```pascal
Chip := TProgramChip.Create(Self);
Chip.Menu := MoreMenu;                  // 또는 Chip.ShowCommands([ActHelp, ActUpdate, nil, ActAbout]);
Chip.PlaceOn(TitleBar);                 // 셸 창(TShellForm)은 Chip.PlaceOn(CaptionBar);
Chip.Watch(Settings.CheckUpdates);      // 창이 뜬 뒤 WatchForUpdate 를 부른다
```

- `PlaceOn`에 `TTitleBar`를 주면 창 아이콘 뒤에, 셸 창의 `CaptionBar`를 주면 오른쪽 버튼들 앞에 놓인다. 셸 창에서는 제목과 메뉴바가 칩 앞에서 끝나고, 창이 좁아지면 제목이 먼저 가려진다.
- 글자는 `ShowText`로 바꾼다. 주지 않으면 `Application.Title`과 프로그램의 버전이다.
- `Menu`는 누를 때 칩 아래에 열린다. 열기 전에 메뉴를 채우려면 `OnClick`에서 한다. `ShowCommands`는 액션 목록으로 메뉴를 만들고 `nil`은 구분선이다.
- `UpdateAction`에 앱의 "업데이트 확인" 액션을 주면 런처가 없을 때 그 액션을 끄고, `OnExecute`가 비어 있으면 `AskForUpdate`를 잇는다.
- 칩은 창이 주는 마우스 판정을 스스로 고친다. 앱이 칩 때문에 `WM_NCHITTEST`를 처리할 필요는 없다.
- 캡션바의 다른 자리에 두려면 `PlaceOn` 대신 `Parent`를 정하고 직접 `SetBounds` 한다.

칩 대신 앱의 화면에 새 버전을 보이려면 `UpdateVersion`(건너뛰지 않은 새 버전, 없으면 빈 문자열)을 `OnUpdateChange` 이벤트에서 읽는다.

화면을 직접 만들려면 `Launcher.Client`를 쓴다.

| 이름 | 하는 일 |
|---|---|
| `CheckForUpdate` | 릴리스를 확인하고 결과를 메인 스레드로 알린다. 받지는 않는다 |
| `SkipVersion` | 이 버전을 다시 알리지 않는다 |
| `TUpdateDownload` | 새 버전을 받아 준비한다. 진행률을 알 수 있고 멈출 수 있다 |
| `OthersRunning` | 이 설치의 `app\`에서 실행 중인 다른 프로그램의 이름. 하나라도 있으면 새 버전을 적용할 수 없으니 받기 전에 확인한다 |
| `RestartToUpdate` | 런처를 띄운다. 이어서 앱을 닫으면 새 버전으로 다시 시작한다 |
| `UpdateAfterExit` | 앱이 끝난 뒤 새 버전을 적용한다. 다시 시작하지는 않는다 |
| `DiscardReady` | 받아 둔 버전을 버린다 |
| `TakeUpdateResult` | 지난 업데이트가 어떻게 됐는지 한 번 알려 준다 |

문구는 한국어와 영어가 들어 있다. 앱 안의 화면은 앱의 언어(`ChangeLanguage`)를 따르고, 런처의 창은 앱이 뜨기 전이라 Windows 표시 언어를 따른다. 다른 말로 바꾸거나 다른 언어를 더하려면 앱의 언어 파일에 `Launcher.Texts.<이름>=`으로 적는다. 이름은 `Launcher.Texts.pas`에 있다.

런처 없이 실행하면(IDE에서 실행할 때 등) 아무 일도 하지 않는다.

앱 코드를 고칠 수 없으면 런처의 `Settings.Silent`를 켠다. 묻지 않고 받아 두었다가 다음 시작 때 바꾼다. 이때는 앱을 런처로 시작해야 한다.

### 언어·테마 버튼

메인 창의 제목 표시줄에서 최소화 버튼 왼쪽에 서는 버튼들은 `Launcher.TitleTools`의 `TTitleTools`이다. 언어 버튼, 테마 버튼, 후원 링크가 있고 앱이 준 것만 보인다.

```pascal
Tools := TTitleTools.Create(Self);
Tools.AddLanguage('ko', '한국어');
Tools.AddLanguage('en', 'English');
Tools.Language := Settings.Language;        // '' 이면 Windows 설정을 따른다
Tools.OnLanguageChange := LanguageChosen;   // 앱이 문구를 바꾸고 저장한다
Tools.OnThemeChange := ThemeChosen;         // Application.ColorScheme 은 이미 바뀌었다. 앱은 저장만 한다
Tools.SponsorUrl := SponsorPage;            // 주지 않으면 후원 링크가 없다
Tools.PlaceOn(TitleBar);                    // 셸 창은 Tools.PlaceOn(CaptionBar);
```

- 순서는 왼쪽부터 후원 링크, 언어, 테마이다. 셸 창의 `CaptionBar`에서는 `PlaceOn`을 부른 순서와 상관없이 프로그램 칩 다음에 선다. `TTitleBar`에서는 칩이 왼쪽(창 아이콘 뒤)에, 버튼들이 오른쪽에 선다.
- 자리는 제목 표시줄이 잡는다. 창 제목은 버튼들 앞에서 끝나고, 창이 아주 좁아지면 버튼들이 빠졌다가 넓어지면 돌아온다. 앱이 `OnResize`나 `WM_NCHITTEST`를 처리할 필요는 없다.
- 버튼은 포커스를 받지 않는다. 버튼 사이와 바깥은 창을 끄는 자리로 남는다.
- 언어 메뉴는 "Windows 설정에 따름", 구분선, `AddLanguage`로 준 언어 순서이다. 고르면 `Language`가 바뀌고 `OnLanguageChange`가 코드(`'ko'`, `'en'`, Windows 설정이면 `''`)를 넘긴다. 문구를 실제로 바꾸는 일과 저장은 앱이 한다. `Language`에 값을 넣는 것만으로는 이벤트가 나지 않는다.
- 테마 메뉴는 "Windows 설정에 따름", "밝게", "어둡게"이다. 고르면 `Application.ColorScheme`을 바꾼 뒤 `OnThemeChange`를 부른다. 앱의 옵션 창처럼 다른 곳에서 테마를 바꿔도 버튼의 그림은 따라간다.
- 테마 버튼이 필요 없으면 `ShowTheme := False`로 끈다.
- 버튼의 힌트와 메뉴 문구는 앱의 언어(`ChangeLanguage`)를 따른다. 언어 이름은 번역하지 않고 준 그대로 보인다.

### 후원 링크

후원 페이지로 가는 링크는 `Launcher.Sponsor`에 있다. 분홍 하트와 "후원"이라는 글자로 보이고, 힌트는 누르면 무엇이 열리는지 알려 준다. 글자는 평소에는 주변 글자색이고 마우스를 올리면 분홍이 된다. 주소는 앱이 준다. 이 유닛에는 기본 주소가 없다.

```pascal
AddSponsorPanel(StatusBar, SponsorPage);    // 상태 표시줄 오른쪽 끝의 패널
Tools.SponsorUrl := SponsorPage;            // 또는 제목 표시줄의 버튼(TTitleTools)
```

- `AddSponsorPanel`은 이름이 `sponsor`인 패널을 오른쪽 끝에 더하고 그 패널을 돌려준다. 폼에 같은 이름의 패널이 이미 있으면 새로 만들지 않고 그 자리의 패널을 쓴다. 다른 패널(홈페이지 링크 등)의 왼쪽에 두려면 폼에 그 순서로 넣어 두거나 돌려받은 패널의 `Index`를 바꾼다.
- 누르면 기본 브라우저로 주소를 연다. 상태 표시줄의 `OnPanelClick`에서 따로 처리할 필요는 없다.
- 제목 표시줄과 상태 표시줄이 아닌 곳(정보 창 등)에는 `TSponsorButton`을 직접 놓고 `Url`을 준다.
- 시험에서는 `OpenUrlProc`에 자기 프로시저를 넣는다. 그러면 브라우저가 열리지 않고 주소만 넘어온다.

## 배포

```
pwsh publish.ps1 <앱 프로젝트 폴더>            빌드해서 out\release 에 zip 을 만든다
pwsh publish.ps1 <앱 프로젝트 폴더> -Upload    게시한다: GitHub 릴리스(gh 로그인 필요), 자체 서버, 또는 둘 다
```

어디에 게시할지는 런처가 정한다. `Repository`가 있으면 GitHub 릴리스를 만들고, `Server`가 있으면 서버에 올린다.

`-Upload`는 커밋하지 않은 변경이 있거나, 커밋을 푸시하지 않았거나, 같은 태그가 이미 있으면 멈춘다. 만들어진 zip은 처음 받는 사람도 그대로 쓴다. 풀어서 맨 위의 exe를 실행하면 된다.

- 태그는 `<TagPrefix><버전>`, 파일은 `<AssetPrefix>-<버전>.zip`이다. 접두어가 앱마다 다르면 한 저장소에서 여러 앱을 배포할 수 있다.
- 초안과 시험판(pre-release), `1.2.0-beta` 같은 태그는 받지 않는다.
- 릴리스 목록은 최근 100개까지 본다.
- GitHub은 공개 저장소만 된다. 비공개 저장소의 앱은 자체 서버로 배포한다.
- 런타임 패키지를 쓰는 앱(`"runtimePackages": true`)은 실행에 필요한 `.fpl`과 DLL을 함께 담는다(`lumi package --dist`). `publish.json`에 `"dist": true`를 넣으면 다른 앱도 그렇게 모은다. 이때 `files`에는 거기서 빠진 것만 적는다.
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

### 자체 서버

서버에는 릴리스 목록(JSON) 하나와 zip만 있으면 된다. 파일을 내주기만 하는 웹 서버면 어디든 된다.

```pascal
Settings.Server := 'https://example.com/myapp/releases.json';   // 목록의 주소
Settings.PublicKey := '...';                                    // launchertool keygen 이 출력한 공개 키
```

`publish.ps1`은 `out\release\server`에 서버에 놓을 파일을 그대로 만든다. 목록의 이름은 `Server` 주소의 마지막 부분이다. `-Upload`로 올리는 방법은 `publish.json`에 적는다.

```json
"server": { "copyTo": "\\\\host\\share\\myapp" }
"server": { "command": "rclone copy {folder} remote:bucket/myapp" }
```

- `copyTo`는 웹 서버가 내주는 폴더다. zip을 먼저 복사하고 목록을 마지막에 바꾼다. 같은 버전의 zip이 이미 있으면 멈춘다. `keepReleases`가 있으면 이 앱의 옛 zip과 설치 파일을 그만큼만 남긴다.
- `command`는 PowerShell 명령이다. `{folder}`는 `out\release\server`, `{list}`는 목록 이름, `{version}`은 버전으로 바뀐다. 목록이 zip보다 먼저 올라가면 그 사이에 확인한 런처는 받지 못하고 다음 확인 때 다시 한다.
- `"page"`를 넣으면 카드의 "릴리스 노트 전체 보기"가 그 주소를 연다. `-NotesFile`의 내용은 목록의 `notes`에 들어간다.

목록의 형식은 이렇다.

```json
{
  "format": 1,
  "releases": [
    {
      "version": "1.2.0",
      "file": "MyApp-1.2.0.zip",
      "size": 4832112,
      "sha256": "9f2c…(64자)",
      "signature": "Base64(Ed25519)",
      "published": "2026-12-25T01:02:03Z",
      "notes": "## 바뀐 것\n- …",
      "page": "https://example.com/myapp/1.2.0"
    }
  ]
}
```

| 필드 | 뜻 |
|---|---|
| `format` | 1 |
| `version` | `1.2.0` 또는 `1.2.0.4`. 다른 모양(`1.2.0-beta`)은 건너뛴다. 여러 개면 가장 높은 버전을 쓴다 |
| `file` | zip의 주소. 목록 옆의 상대 경로(`MyApp-1.2.0.zip`, `files/MyApp-1.2.0.zip`), 서버의 절대 경로(`/files/…`), 같은 서버의 전체 주소. 파일 이름은 `<AssetPrefix>-<버전>.zip`이어야 한다 |
| `size` | zip의 바이트 수. 2 GB까지 |
| `sha256` | zip의 SHA-256(16진수 64자) |
| `signature` | `launchertool sign`이 만든 `.sig` 파일의 내용 |
| `published`, `notes`, `page` | 카드에 보이는 날짜(ISO 8601), 릴리스 노트(마크다운), 릴리스 페이지. 없어도 된다 |

채널은 없다. GitHub 쪽이 초안과 시험판을 받지 않는 것과 같게, 목록에는 정식 버전만 적는다. 목록은 1 MB까지다.

`Repository`와 `Server`를 둘 다 적으면 서버를 먼저 확인한다. 서버가 답하지 않거나 목록을 읽을 수 없을 때만 GitHub을 확인한다. 서버가 "새 버전 없음"이라고 답하면 GitHub은 보지 않는다. 이때는 GitHub 릴리스에도 같은 키의 서명이 있어야 한다. `publish.ps1 -Upload`는 두 곳에 모두 올린다.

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
3. **업데이트**를 누르면 먼저 `app\`의 다른 프로그램이 실행 중인지 본다. 있으면 닫으라고 알리고 **다시 확인**과 **취소**를 준다. 없으면 런처가 받아서 검증하고 `ready`에 푼다. 그동안 앱은 그대로 떠 있다.
4. 준비되면 **지금 다시 시작**, **종료할 때 적용**, **적용 취소**를 묻는다.
5. 앱이 끝나면 런처가 `app`을 `old`로, `ready\app`을 `app`으로 이름을 바꾼다. 런처도 새것으로 바뀐다. 앱이 다시 뜨면 결과를 알린다.

- **지금 다시 시작**을 골랐을 때도 다른 창이 있는지 다시 본다. 취소하면 종료할 때 적용한다. 그래도 교체하는 순간에 앱의 다른 창이 열려 있으면 바꾸지 않고 이전 버전으로 다시 시작한다. 받아 둔 버전은 남는다.
- 새 버전이 시작되지 않거나 10초 안에 시스템 오류로 죽으면 이전 버전으로 되돌리고 그 버전은 다시 받지 않는다. 시작한 뒤의 오동작은 알아채지 못한다.
- 교체 도중에 꺼져도 다음 시작 때 마저 하거나 되돌린다.
- `app\`이 없으면 진행 창을 띄우고 내려받는다. 그래서 런처 exe 하나만 배포해도 된다.
- 런처 폴더에 쓸 수 없으면(`Program Files` 등) `update\`의 기록과 받은 파일을 `%LOCALAPPDATA%\lumi-launcher\<폴더 이름>-<해시>\`에 둔다. 교체할 때만 런처가 관리자 권한으로 자신을 다시 띄운다. 이 런처는 받은 zip을 `Program Files` 안으로 복사한 뒤 릴리스의 해시(와 서명)를 다시 확인한다. 사용자가 권한을 거절하면 이전 버전으로 시작하고 받아 둔 버전은 남는다. `Silent`는 물을 수 없으므로 이런 폴더에서는 업데이트하지 않는다.
- 업데이트마다 전체 zip을 받는다.

## 보안

- HTTPS로만 받고 GitHub이 알려 주는 SHA-256과 크기가 맞아야 쓴다. 현재보다 낮은 버전은 받지 않는다.
- 압축 안의 경로가 폴더 밖을 가리키면 거부한다.
- GitHub 계정이나 토큰을 빼앗기는 경우까지 막으려면 서명을 쓴다. 공개 키를 넣은 런처는 서명이 없거나 맞지 않는 릴리스를 받지 않는다.
- 자체 서버에는 서명이 꼭 있어야 한다. 서버는 파일과 해시를 함께 주므로, 서버가 뚫리면 둘이 같이 바뀐다. `Server`만 있고 `PublicKey`가 없는 런처는 서버에 묻지 않고 로그에 설정 오류를 남긴다. `publish.ps1`도 그런 런처는 배포하지 않는다.
- 서명은 zip의 파일 이름과 SHA-256을 덮는다. 이름에 버전이 들어 있어서 옛 zip을 새 버전이라고 내놓으면 서명이 맞지 않는다. zip 안의 `release.json` 버전도 목록의 버전과 같아야 한다. 릴리스 노트와 페이지 주소는 서명에 들지 않는다. 노트는 글자로만 보이고 페이지는 `https://` 주소일 때만 연다.
- 목록이 가리키는 zip은 목록과 같은 서버(스킴, 호스트, 포트가 같은 곳)에 있어야 한다. 서명이 있어 다른 곳의 파일이라도 바뀌면 알 수 있지만, 목록 하나로 사용자를 게시자가 정하지 않은 서버로 보낼 수 없게 했다. `..`이 든 경로와 `?`가 붙은 주소도 받지 않는다.
- zip은 목록에 적힌 크기까지만 받는다. 리다이렉트는 따라가되 https에서 http로 내려가는 것은 거부한다.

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

로컬 서버가 GitHub과 자체 서버(`server_`로 시작하는 시험)를 대신한다. 서버 주소를 바꾸고 http를 받는 기능은 `LAUNCHER_TEST`로 빌드한 시험용 런처에만 있다. 그래서 이 두 프로젝트는 라이브러리의 유닛이 아니라 소스(`source\vcl\Launcher`)로 빌드한다.

제목 표시줄 버튼과 후원 링크의 시험은 따로 있다. 브라우저는 열리지 않는다.

```
lumi tests tests\titletools
```
