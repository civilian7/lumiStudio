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

## 알려진 문제

아직 고치지 못한 문제와 피하는 방법은 [알려진 문제](known-issues.md) 문서에 있습니다.
