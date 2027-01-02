# Linux 프로그램 빌드하기

콘솔 프로그램, 서버 프로그램, 서비스, 라이브러리, 패키지는 Windows에서 Linux용(x86-64)으로 빌드할 수 있습니다. 화면이 있는 앱은 Windows용으로만 빌드됩니다.

## 대상 고르기

IDE에서는 상태 표시줄 오른쪽 끝의 프로젝트 칸(`Project1 · Debug · Win64`)을 눌러 `Linux 64비트`를 고릅니다. 프로젝트 관리자의 대상 플랫폼 아래에서 두 번 클릭해도 됩니다. 고른 값은 프로젝트 파일에 저장됩니다. VCL 앱처럼 화면이 있는 프로젝트에는 `Linux 64비트`가 나오지 않습니다.

```json
{ "main": "OrderServer.fpr", "target": "linux64" }
```

`target`은 `win64`나 `linux64`이고, 없으면 Windows입니다. 구성(configuration) 안에 적으면 그 구성에만 적용됩니다. 명령줄에서 `--target`을 쓰면 프로젝트 파일보다 먼저입니다.

```text
lumi build OrderServer --target=linux64
```

## 플랫폼 라이브러리

설치한 lumiStudio에는 Linux용 라이브러리가 들어 있어 따로 할 일이 없습니다. 저장소의 소스로 lumi를 빌드해 쓸 때만 직접 빌드합니다.

```text
lumi lib --target=linux64
```

들어 있는 패키지는 `rtl`, `dbrtl`, `dbsql`, `compress`, `net`, `nettls`, `nethttp`, `netserver`, `dbrest`, `dataexport`, `dataexcel`, `sheet`, `report`, `reportdata`, `ai`, `testing`과 이 패키지들이 쓰는 것입니다.

## 결과 파일

Linux 빌드 결과는 `out\<구성>\linux64`에 저장됩니다. Debug 구성은 `out\debug\linux64`, Release 구성은 `out\release\linux64`를 사용합니다. 구성이 없으면 Debug와 같은 경로를 사용합니다. 프로젝트에 `outputDir`을 지정하면 해당 폴더 아래의 `linux64`에 실행 파일과 라이브러리가 저장됩니다.

| 프로젝트 | Windows | Linux |
|---|---|---|
| 프로그램 | `Shop.exe` | `Shop` |
| 라이브러리 | `Adder.dll` | `libAdder.so` |
| 패키지 | `core.fpl` | `libcore.so` |

`"runtimePackages": true`이면 필요한 플랫폼 패키지(`.so`)도 실행 파일과 같은 폴더에 저장됩니다. Linux 빌드 폴더에서 실행 파일과 필요한 라이브러리, 데이터 파일을 한 폴더로 복사하세요. 중간 파일이 있는 `dcu`와 `dcu-debug`는 제외합니다. Windows에서 복사한 파일에는 실행 권한이 없을 수 있습니다.

```sh
chmod +x Shop
./Shop
```

glibc 2.34 이상인 배포판(Rocky Linux 9, Ubuntu 22.04 이후)이 필요합니다.

`lumi tests`는 Windows용만 됩니다. `lumi package`는 서비스 프로젝트만 Linux용으로 만듭니다.

## 실행과 디버깅

Linux 프로그램은 이 PC의 WSL에서 실행하고 디버깅합니다. WSL이 없으면 터미널에서 배포판을 하나 설치하세요.

```text
wsl --install
```

IDE에서는 Windows 프로그램과 같은 메뉴와 단축키를 씁니다. 중단점, 한 단계씩 실행, 호출 스택, 지역 변수, 조사식, 프로파일러가 됩니다. 서비스 프로젝트는 Linux용 `lumiserver`로 실행됩니다.

프로그램은 IDE 아래쪽의 `실행` 패널에서 돕니다. 출력이 그대로 보이고, 키보드로 입력하거나 Ctrl+C로 끝낼 수 있습니다. 끝난 뒤에도 출력이 남고, 탭에 종료 코드가 나옵니다. Windows의 콘솔 프로그램도 같은 패널에서 실행됩니다.

명령줄에서는 `lumi run`을 씁니다. `--` 뒤의 인자가 프로그램에 전달됩니다.

```text
lumi run OrderServer --target=linux64 -- --port 8080
```

배포판이 여러 개면 WSL의 기본 배포판을 씁니다. 다른 배포판은 `도구 > 옵션`의 `컴파일과 실행` 페이지에서 고르거나, 환경 변수 `LUMI_WSL`에 이름을 적습니다.

- 프로그램에는 프로젝트 옵션의 환경 변수와 IDE 옵션의 환경 변수만 전달됩니다. Windows의 다른 환경 변수를 `lumi run`으로 전달하려면 이름을 WSL의 변수 `WSLENV`에 적습니다(`set WSLENV=ORDER_SECRET`).
- `프로세스에 연결`, 프로그램 로그, 메모리 누수 보고, 진단 도구, 힙 스냅샷은 Windows 프로그램에서만 됩니다.
- 터미널에서 직접 실행한 프로그램이 아직 돌고 있으면, 다시 빌드해도 WSL이 이전 내용을 실행할 수 있습니다. 먼저 끝내세요.

## 데이터베이스

`dbsql`을 쓰는 프로그램 옆에는 SQLite와 PostgreSQL 드라이버(`liblumisqlite.so`, `liblumipgsql.so`)도 놓입니다. PostgreSQL에 접속하려면 Linux에 배포판의 `libpq` 패키지(Ubuntu는 `libpq5`)를 설치하세요. 다른 데이터베이스는 아직 Linux에서 쓸 수 없습니다.

## 보고서와 엑셀

보고서 엔진(`Reporting.Engine`)으로 PDF, 엑셀, 한글 파일을 만들 수 있습니다. 같은 글꼴이 있으면 PDF의 줄바꿈과 쪽 나눔은 Windows에서 만든 것과 같습니다.

글꼴은 파일을 직접 읽습니다. 프로그램 옆의 `fonts` 폴더, `~/.local/share/fonts`, `~/.fonts`, `/usr/local/share/fonts`, `/usr/share/fonts`에서 찾습니다. 서버에는 맑은 고딕이 없으므로 한글이 들어 있는 TrueType 글꼴을 설치하세요. Ubuntu에서는 `fonts-nanum` 패키지입니다. 배포판의 Noto Sans CJK는 PDF에 넣을 수 없는 형식(CFF)이라 쓰지 않습니다. 대신 쓴 글꼴은 `TReportFonts.Substituted`에 원래 이름으로 남습니다.

- 보고서의 스크립트와 바코드(`reportscript`, `reportbarcode`)는 Linux에서 쓸 수 없습니다.
- 그림은 PNG, JPEG, GIF, BMP, SVG만 읽습니다. WebP와 TIFF 자리에는 경고가 남습니다.
- 암호를 건 PDF와 서명에는 OpenSSL 3(`libcrypto.so.3`)이 필요합니다.
- 엑셀의 열 너비는 맑은 고딕, 굴림, Calibri처럼 자주 쓰는 글꼴이면 글꼴이 설치되어 있지 않아도 엑셀과 같게 계산합니다.

## 서비스 프로젝트

lumiServer의 서비스도 Windows에서 빌드해 Linux에 올릴 수 있습니다. 서버를 Linux용 라이브러리에 한 번 추가합니다.

```text
lumi lib add <lumiServer 폴더> --target=linux64
```

그다음 서비스 프로젝트의 폴더에서 패키지를 만듭니다.

```text
lumi package --target=linux64
```

`out\linux64\Orders-1.0.0-linux64.tar.gz`에 서버, 서비스, 필요한 패키지와 드라이버, 설정이 모두 들어 있습니다. 실행 권한도 담겨 있어서 `chmod`가 필요 없습니다. Linux에서 풀어 실행합니다.

```sh
mkdir -p /opt/lumi
tar -C /opt/lumi -xzf Orders-1.0.0-linux64.tar.gz
/opt/lumi/releases/1.0.0/lumiserver supervise /opt/lumi/config/server.json --installation /opt/lumi
```

새 버전은 프로젝트의 `versionInfo.version`을 올려 만들고, 설정과 `current.txt`를 빼고 풉니다. 이어서 `release use`를 실행하면 서버가 처리 중인 요청을 마치고 새 버전으로 바뀝니다.

```sh
tar -C /opt/lumi -xzf Orders-1.1.0-linux64.tar.gz --exclude=config --exclude=current.txt
/opt/lumi/releases/1.0.0/lumiserverctl release use 1.1.0 --config /opt/lumi/config/server.json
```

systemd로 운영하는 방법은 lumiServer의 `templates/systemd/README.md`에 있습니다. 서비스의 경로 검사와 `openapi.json` 비교는 Windows용으로 빌드할 때 합니다.

## 두 시스템에서 쓰는 소스

Windows API를 쓰는 코드는 조건부 컴파일로 나눕니다.

```pascal
uses
  System.SysUtils{$IFDEF MSWINDOWS}, Winapi.Windows{$ENDIF};

function ConfigFolder: string;
begin
  {$IFDEF LINUX}
  Result := '/etc/shop/';
  {$ELSE}
  Result := ExtractFilePath(ParamStr(0));
  {$ENDIF}
end;
```

패키지 소스(`.fpk`)의 `contains`에도 같은 조건을 쓸 수 있습니다. `requires`에는 두 시스템 모두 `rtlwin`이라고 적으면 됩니다. Linux용으로 빌드할 때는 `rtllinux`로 읽습니다.

## 오류

| 코드 | 뜻 |
|---|---|
| `LUMI0084` | Linux용 라이브러리에 서버가 없습니다. `lumi lib add <lumiServer 폴더> --target=linux64`로 추가하세요. |
| `LUMI0101` | 툴체인에 Linux용 유닛이나 링커가 없습니다. |
| `LUMI0102` | Linux용으로 빌드할 수 없습니다. 화면이 있는 앱이거나, Windows API를 쓰는 유닛이 있습니다. 메시지에 유닛 이름이 나옵니다. |
| `LUMI0002` `link: undefined reference to ...` | 링커가 외부 함수를 찾지 못했습니다. |
