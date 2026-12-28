# lumiStudio 0.5.0

0.5.0에서는 데이터베이스 연결의 암호화가 기본이 되었습니다. MySQL이나 SQL Server에 접속하는 프로그램이 있으면 아래를 먼저 확인하십시오.

0.4.0에서 바뀐 것은 [0.4.0 릴리스 노트](https://github.com/civilian7/lumiStudio/releases/tag/v0.4.0)에 있습니다.

## 올리기 전에 볼 것

옵션은 `TDatabase.Params`에 한 줄씩 적거나 접속 주소 끝에 `?이름=값`으로 붙입니다.

### MySQL과 MariaDB: TLS가 꼭 있어야 합니다

`sslmode`를 적지 않으면 TLS로만 접속하고 인증서와 호스트 이름을 확인합니다. 전에는 서버에 TLS가 없으면 평문으로 접속했습니다. 서버가 TLS를 지원한다면 달라지는 것이 없습니다.

TLS가 없는 서버에 접속하면 "TLS is required but the server does not offer it" 오류가 납니다. 계정 이름과 비밀번호는 보내지 않습니다. 이때는 다음 가운데 하나를 고르십시오.

- 서버에 TLS를 켭니다. 자체 서명 인증서라면 `sslca`에 인증 기관 파일을 적거나, 확인 없이 암호화만 하도록 `sslmode=require`를 적습니다.
- 암호화하지 않고 계속 쓰려면 `sslmode=disable`을 적습니다. `sslmode=prefer`는 서버가 TLS를 지원할 때만 암호화합니다.

### SQL Server: 암호화하고 인증서를 확인합니다

`encrypt`를 적지 않으면 연결을 암호화하고 서버의 인증서를 확인합니다. 전에는 암호화를 요구하지 않았습니다. **SQL Server에 인증서를 따로 설치하지 않았다면 자체 서명 인증서를 쓰므로 접속이 실패합니다.** 이때는 다음 가운데 하나를 고르십시오.

- 이 PC가 믿는 기관의 인증서를 서버에 설치합니다.
- 인증서를 확인하지 않고 암호화만 하려면 `trustservercertificate=yes`를 적습니다.
- 암호화하지 않으려면 `encrypt=no`를 적습니다.

Windows에 딸린 옛 드라이버(`SQL Server`)만 있는 PC에서는 `trustservercertificate`가 듣지 않습니다. Microsoft ODBC Driver 18을 설치하십시오.

DSN으로 접속하거나 다른 데이터베이스의 ODBC 드라이버를 쓰는 연결은 바뀌지 않습니다.

## 새 기능

### 설치한 lumiStudio에서 플랫폼 소스를 봅니다

설치 파일에 플랫폼 소스와 줄 정보가 들어 있습니다. Ctrl+클릭으로 플랫폼 유닛이 열리고, 완성 목록에 빠지던 멤버가 나오며, 오류 보고서에 파일과 줄 번호가 나옵니다. 소스는 읽기 위한 것이라 고쳐도 빌드에 반영되지 않습니다.

### 데이터베이스 연결 창에서 암호화를 고릅니다

연결 창의 드라이버 옵션에서 MySQL은 `sslmode`와 `sslca`, SQL Server는 `encrypt`, `trustservercertificate`, `driver`를 고를 수 있습니다. 연결 테스트가 실패하면 오류 전체가 표시되고 바꿀 옵션이 선택됩니다.

값 목록(`TValueListEditor`)도 고쳤습니다. 값을 고치다 Esc를 누르면 창이 닫히지 않고 그 값만 취소됩니다. Enter는 창의 기본 단추를 누르지 않고 고른 행을 열며, 값을 확정할 때 다음 행의 체크가 뒤집히지 않습니다. 콤보, 스핀, 체크 행은 화살표로 지나가도 값이 바뀌지 않습니다.

### 델파이의 그리드와 스크롤 막대 이벤트를 그대로 씁니다

`TDBGrid`에 델파이와 같은 `OnCellClick`, `OnTitleClick`, `OnDrawColumnCell`이 있고, `DefaultDrawColumnCell`과 `DefaultDrawing`도 쓸 수 있습니다. `TScrollBar`에는 `OnScroll`이 생겼습니다. 델파이에서 쓰던 처리기를 고치지 않고 연결할 수 있습니다.

**`TDBGrid.OnCellClick`의 매개변수가 바뀌었습니다.** 이제 `(Column: TColumn)`을 받으므로, 전에 `(Sender, ACol, ARow)`로 쓴 처리기는 고쳐야 합니다. `TGrid`의 이벤트는 그대로입니다.

### 레코드 하나를 세로로 보는 그리드를 폼에 올립니다

`TDBVerticalGrid`가 팔레트의 Data Controls에 있습니다. 현재 레코드를 필드마다 한 행으로 보여 주고 편집합니다. 행을 정하지 않으면 데이터셋의 필드를 따라갑니다.

### 저장한 실수가 끝자리까지 같습니다

설정, INI, YAML, 레지스트리, 폼 파일, 메모리 데이터셋의 XML과 CSV에 저장한 `Double`을 다시 읽으면 값이 똑같습니다. 전에는 유효 숫자가 15자리까지만 남았습니다. 옛 파일은 그대로 읽습니다.

### 그리드에 붙여넣은 값도 검사합니다

붙여넣은 값도 셀에 친 값과 같은 범위로 검사합니다. 받을 수 없는 셀은 그대로 두고 나머지를 붙인 뒤, 어느 셀이 왜 안 들어갔는지 한 번에 알립니다. 코드에서 `PasteFromClipboard`를 부르면 `EGridPasteRefused` 예외가 날 수 있습니다.

## 주요 고침

- 설정에 NaN이나 무한대를 저장하면 설정 파일 전체를 읽지 못하던 것을 고쳤습니다.
- `TRegIniFile`로 실수, 날짜, 시각을 쓴 뒤의 값이 저장되지 않던 것을 고쳤습니다.
- 폼 파일에 적힌 `1.5E-7` 같은 수를 읽지 못하던 것을 고쳤습니다.
- 데이터 그리드에 여러 행을 붙여넣어 첫 행만 들어가면 나머지 셀을 알려 줍니다. 전에는 말없이 빠졌습니다.

## 알려진 문제

아직 고치지 못한 문제와 피하는 방법은 [알려진 문제](known-issues.md) 문서에 있습니다.
