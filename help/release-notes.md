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

### 패키지와 DLL의 `HInstance`가 그 모듈의 핸들입니다

델파이와 같습니다. 전에는 언제나 실행 파일의 핸들이었습니다. 이제 패키지 안의 코드가 `HInstance`로 자기 리소스를 읽습니다. 실행 파일의 리소스를 읽던 코드(`LoadIcon(HInstance, 'MAINICON')`)가 패키지나 DLL에 있다면 바꿔야 합니다.

- `MainInstance`: 실행 파일의 핸들입니다. 자체 RTL을 가진 DLL에서는 0입니다.
- `ProgramInstance`(`System.SysUtils`): 실행 파일의 핸들이며, 자체 RTL을 가진 DLL에서는 그 DLL의 핸들입니다.

## 새 기능

### 설치한 lumiStudio에서 플랫폼 소스를 봅니다

설치 파일에 플랫폼 소스와 줄 정보가 들어 있습니다. Ctrl+클릭으로 플랫폼 유닛이 열리고, 완성 목록에 빠지던 멤버가 나오며, 오류 보고서에 파일과 줄 번호가 나옵니다. 소스는 읽기 위한 것이라 고쳐도 빌드에 반영되지 않습니다.

### 데이터베이스 연결 창에서 암호화를 고릅니다

연결 창의 드라이버 옵션에서 MySQL은 `sslmode`와 `sslca`, SQL Server는 `encrypt`, `trustservercertificate`, `driver`를 고를 수 있습니다. 연결 테스트가 실패하면 오류 전체가 표시되고 바꿀 옵션이 선택됩니다.

값 목록(`TValueListEditor`)도 고쳤습니다. 값을 고치다 Esc를 누르면 창이 닫히지 않고 그 값만 취소됩니다. Enter는 창의 기본 버튼을 누르지 않고 고른 행을 열며, 값을 확정할 때 다음 행의 체크가 뒤집히지 않습니다. 콤보, 스핀, 체크 행은 화살표로 지나가도 값이 바뀌지 않습니다.

### IP 주소를 받는 `TIPEdit`를 더했습니다

IPv4 주소를 네 칸으로 나누어 받는 컨트롤입니다. 팔레트의 **Additional**에 있습니다. 점이나 스페이스로 다음 칸에 가고, 주소 전체를 한 번에 붙여 넣을 수 있습니다. 255보다 큰 수는 다른 값으로 바꾸지 않고 오류로 보입니다. 자세한 것은 데이터 입력 도움말의 "IP 주소 입력 칸"에 있습니다.

### 설치한 lumiStudio만으로 lumiZip과 lumiLog가 빌드됩니다

0.4.0에서는 업데이트 런처 유닛(`Launcher.*`)이 설치 파일에 없어서, 두 예제를 빌드하려면 lumi 저장소를 옆에 받아 두어야 했습니다. 이제 이 유닛은 라이브러리의 `vcllauncher` 패키지에 들어 있습니다. 프로젝트의 `paths`에 적은 `../lumi/tools/launcher/src`는 지워도 되고 그대로 두어도 됩니다. lumi 저장소에서 이 소스의 자리는 `source/vcl/Launcher`로 바뀌었습니다.

### 업데이트를 받기 전에 다른 창이 열려 있는지 확인합니다

업데이트 런처를 쓰는 앱에서 **업데이트**를 누르면 같은 프로그램의 다른 창이 있는지 먼저 봅니다. 있으면 닫으라고 알리고 **다시 확인**과 **취소**를 줍니다. 전에는 모두 내려받은 뒤에야 적용하지 못했다고 알렸습니다. 직접 만든 업데이트 화면에서는 `Launcher.Client`의 `OthersRunning`을 쓰십시오.

### 창이 뜨자마자 연 그리드 편집이 저절로 끝나지 않습니다

`OnShow`처럼 그리드가 처음 그려지기 전에 `EditorMode`를 켜면, 첫 그리기가 편집을 끝내 그때까지 친 앞부분만 칸에 들어갈 수 있었습니다. `TListView`의 항목 이름 편집도 같았고, 둘 다 고쳤습니다.

### 입력 칸을 두 번 누르면 낱말이 선택됩니다

`TEdit`와 `TMaskEdit` 등에서 두 번 눌러도 아무것도 선택되지 않던 것을 고쳤습니다. `TNumberEdit`에서는 수 전체가, `TIPEdit`에서는 누른 칸이 선택됩니다. 암호 칸에서는 전체가 선택됩니다.

### `Winapi.Windows`에 HRESULT 함수를 더했습니다

`MakeResult`, `IsError`, `HResultCode`, `HResultFacility`, `HResultSeverity`, `HResultFromWin32`, `HResultFromNT`를 쓸 수 있습니다. 값은 델파이와 같습니다. 다만 `HResultFromWin32`에 이미 HRESULT인 음수를 넘기면 Windows SDK처럼 그대로 돌려줍니다.

### Windows API 이름과 매개변수를 델파이에 더 맞췄습니다

`_OVERLAPPED`, `_SECURITY_ATTRIBUTES`, `tagVARIANT`처럼 C 구조체 태그에서 온 이름을 700개 넘게 더했습니다. `ACCESS_MASK`, `FOURCC`, `TBStr`, `PBStr`, `TCAGUID`, `CLSCTX_INPROC`, `varObject`도 쓸 수 있습니다. `TCanvas.LockCount`를 더했고, `TCanvas.Lock`은 이제 `Unlock`할 때까지 다른 스레드를 실제로 기다리게 합니다.

COM 인터페이스 몇 개의 매개변수가 델파이와 같아졌습니다. 이 인터페이스를 구현하거나 부르는 코드는 고쳐야 할 수 있습니다.

- `IEnumMoniker`, `IEnumString`, `IEnumUnknown`, `IEnumSTATDATA`, `IEnumSTATSTG`, `IEnumOLEVERB`, `IEnumConnections`, `IEnumConnectionPoints`, `IEnumSTATPROPSTG`, `IEnumSTATPROPSETSTG`, `IEnumShellItems`의 `Next`는 요소를 주소가 아니라 변수로 받습니다. `Next(1, @Item, @Fetched)`는 `Next(1, Item, @Fetched)`로 고칩니다. 포인터 변수 `P`를 넘기던 코드는 `P^`로 고쳐야 합니다. 그대로 두어도 컴파일되지만 `P` 자체를 덮어씁니다.
- 개수의 타입도 바뀌었습니다. `IEnumSTATPROPSTG`와 `IEnumSTATPROPSETSTG`는 `Cardinal` 그대로이고, `IEnumShellItems`는 받은 개수만, 나머지는 달라는 개수까지 `Longint`입니다.
- `IEnumIDList`, `IEnumFullIDList`, `IEnumGUID`, `IEnumAssocHandlers`, `IEnumExplorerCommand`, `IEnumObjects`, `IEnumResources`의 `Next`는 요소와 받은 개수를 모두 변수로 받습니다(`Next(1, Item, Fetched)`). 개수 자리에 `nil`을 넘길 수 없습니다. `IEnumOleDocumentViews`의 개수는 `Longint`입니다.
- `IEnumVARIANT.Next`, `IPropertyBag.Read`, `IPropertyBag.Write`의 값은 `OleVariant`입니다.
- `IPersistPropertyBag.Load`와 `Save`의 인터페이스 매개변수에는 `const`가 붙고, `IErrorLog.AddError`는 `PExcepInfo`를 받습니다.

`OleCreatePropertyFrame`은 주소를 받는 델파이 꼴을 더했고, 전에 쓰던 꼴도 그대로 됩니다.

### `lumi form schema`가 속성의 설명도 알려 줍니다

`lumi form schema TButton`처럼 클래스를 지정하면 클래스와 속성마다 무엇에 쓰는지를 `description`으로 함께 줍니다. AI가 이름과 종류만 보고 짐작하지 않아도 됩니다. 설명은 라이브러리 소스의 주석에서 가져옵니다.

### 안내 글이 글을 칠 때까지 보입니다

`TEdit`, `TComboBox` 등의 안내 글(`Placeholder`)이 포커스를 받으면 사라지던 것을, 글을 치기 시작할 때 사라지게 했습니다. 델파이의 `TextHint`와 다른 점입니다.

### 설정에 넣은 목록이 저장됩니다

`Application.SaveSettings`로 저장하는 객체에 `TCollection`이나 `TStrings` 속성이 있으면 말없이 빠져서, 프로그램을 다시 켜면 목록이 비어 있었습니다. 이제 JSON 배열로 저장하고 읽습니다. `Application.Config`와 `ObjectToJson`도 같습니다. 목록 항목 안의 `[Secret]` 속성은 저장하지 않으니, 비밀번호는 설정 객체의 속성으로 두십시오.

### 체크박스의 초점 표시가 글자 길이에 맞습니다

`TCheckBox`와 `TRadioButton`의 점선 초점 표시가 컨트롤 폭 전체가 아니라 글자가 끝나는 곳까지만 그려집니다.

### 창을 쓴 DLL을 내릴 때 멈추지 않습니다

lumi로 만든 DLL이 창을 한 번이라도 만들었으면, 다른 프로그램이 그 DLL을 `FreeLibrary`로 내릴 때 프로그램이 멈췄습니다. 이제 정상으로 내려갑니다.

### ZIP 작업의 진행률을 알 수 있습니다

`TZipFile.OnProgress`가 파일을 넣고 읽고 푸는 동안 처리한 바이트 수를 알려 줍니다. `ExtractZipFile`과 `ZipDirectoryContents`에도 마지막 인자로 넘길 수 있습니다. 이벤트 안에서 예외를 일으키면 작업을 멈추며, 만들던 압축 파일은 그 전까지 넣은 것을 그대로 담고 있습니다.

`TDBGrid`의 열은 델파이처럼 `Columns[I].FieldName`으로도 쓸 수 있습니다. `TDatabase`에는 `Open`과 `Close`가 생겼고, `Connected`를 바꾸는 것과 같습니다.

### Windows 열거형의 크기를 바로잡았습니다

`AsyncStatus`, `TrustLevel`, `NotificationSetting`, `UI_UserConsentVerificationResult`, `JOBOBJECTINFOCLASS` 등이 1바이트여서, 바코드 스캐너와 Windows Hello 확인에서 Windows가 옆 변수의 메모리까지 쓸 수 있었습니다. 이제 Windows와 같은 4바이트입니다. 이 타입을 레코드에 넣어 파일로 저장했다면 크기가 달라집니다.

### 설치하면 바탕 화면에 바로 가기가 생깁니다

설치할 때 "바탕 화면에 바로 가기 만들기"가 처음부터 선택되어 있습니다. 필요 없으면 끄십시오. 0.4.0에서 업데이트하면 그때 고른 대로 합니다.

### 설치할 때 파일 연결을 고릅니다

설치 화면에서 lumiStudio 파일(`.lumiproj`, `.lumigroup`, `.fpr`, `.fpk`, `.form`)과 파스칼 유닛(`.pas`)을 lumiStudio로 열지 고릅니다. `.pas`는 이미 다른 앱에 연결되어 있으면 처음에는 꺼져 있습니다. IDE 안에서 업데이트하면 파일 연결을 바꾸지 않습니다. 연결을 끄거나 lumiStudio를 제거하면 그 전에 열던 앱으로 되돌립니다.

도구 > 옵션의 "파일 연결"은 이제 Windows가 실제로 여는 앱을 봅니다. 연결을 켰는데도 lumiStudio로 열리지 않는 형식이 있으면 바꾸는 방법과 함께 목록 아래에 알립니다. 코드에서는 `TFileAssoc.State`로 확인합니다. `TFileAssoc.IsRegistered`도 실제로 이 프로그램으로 열릴 때만 `True`입니다.

### 데이터 그리드에 여러 행을 붙여넣습니다

엑셀에서 복사한 여러 행을 `TDBGrid`와 `TDBBandGrid`의 기존 행 위에 붙여넣을 수 있습니다. 저장할 행 수와 들어가지 못할 셀을 먼저 보여 주고, "예"를 누르면 트랜잭션 하나로 저장합니다. 한 행이라도 실패하면 모두 되돌립니다. REST 데이터처럼 되돌릴 수 없는 자료에는 여러 행을 넣지 않고 까닭을 알립니다.

코드에서 부른 `PasteFromClipboard`는 묻는 창을 띄우지 않습니다. 여러 행을 저장하려면 `OnConfirmSaveRows`에서 허락해야 하고, 처리기가 없으면 아무것도 바꾸지 않은 채 `EGridRowsNotSaved` 예외가 납니다.

### 델파이의 그리드와 스크롤 막대 이벤트를 그대로 씁니다

`TDBGrid`에 델파이와 같은 `OnCellClick`, `OnTitleClick`, `OnDrawColumnCell`이 있고, `DefaultDrawColumnCell`과 `DefaultDrawing`도 쓸 수 있습니다. `TScrollBar`에는 `OnScroll`이 생겼습니다. 델파이에서 쓰던 처리기를 고치지 않고 연결할 수 있습니다.

**`TDBGrid.OnCellClick`의 매개변수가 바뀌었습니다.** 이제 `(Column: TColumn)`을 받으므로, 전에 `(Sender, ACol, ARow)`로 쓴 처리기는 고쳐야 합니다. `TGrid`의 이벤트는 그대로입니다.

### 레코드 하나를 세로로 보는 그리드를 폼에 올립니다

`TDBVerticalGrid`가 팔레트의 Data Controls에 있습니다. 현재 레코드를 필드마다 한 행으로 보여 주고 편집합니다. 행을 정하지 않으면 데이터셋의 필드를 따라갑니다.

### 저장한 실수가 끝자리까지 같습니다

설정, INI, YAML, 레지스트리, 폼 파일, 메모리 데이터셋의 XML과 CSV에 저장한 `Double`을 다시 읽으면 값이 똑같습니다. 전에는 유효 숫자가 15자리까지만 남았습니다. 옛 파일은 그대로 읽습니다.

### 그리드에 붙여넣은 값도 검사합니다

붙여넣은 값도 셀에 친 값과 같은 범위로 검사합니다. 받을 수 없는 셀은 그대로 두고 나머지를 붙인 뒤, 어느 셀이 왜 안 들어갔는지 한 번에 알립니다. 코드에서 `PasteFromClipboard`를 부르면 `EGridPasteRefused` 예외가 날 수 있습니다.

### 컴파일러가 위험한 코드를 경고합니다

경고 4144, 4145, 4146이 생겼습니다. 4144는 `LdExp(1, 1015)`처럼 정수를 넘겨 `Single`로 계산되는 호출을 알려 줍니다. 필요 없으면 `{$WARN 이름 OFF}`로 끕니다.

### 제네릭을 더 넓게 씁니다

- 제네릭 타입 안에 선언한 제네릭 타입을 메서드의 매개변수와 결과, 다른 유닛, 식 안에서 쓸 수 있습니다. 전에는 컴파일러가 비정상으로 끝나기도 했습니다.
- 제네릭 `reference to function`이 다른 제네릭 `reference to function`을 돌려줄 수 있습니다.
- `T: constructor`에 `Integer`, `string` 같은 타입을 넣을 수 있습니다. 그때 `T.Create`는 그 타입의 기본값입니다.
- 제네릭 배열과 열린 배열을 받는 오버로드를 함께 둘 수 있습니다.
- 제네릭 메서드 안에서 선언한 타입이 클래스의 타입 매개변수를 쓸 수 있습니다.
- `TTypeKind`에 `tkMRecord`가 생겼습니다. 관리 레코드의 종류는 그대로 `tkRecord`입니다.

## 주요 고침

- 디스플레이 배율이 100%가 아닐 때, 코드 편집기가 보이면 창의 나머지가 100% 크기로 그려지던 것을 고쳤습니다. lumiStudio와 코드 편집기를 쓰는 앱이 모두 해당합니다.
- 폼의 `WindowProc`을 바꿔도 아무 일도 일어나지 않던 것을 고쳤습니다. `TTrayIcon`의 `CloseToTray`와 `MinimizeToTray`도 이 때문에 듣지 않았습니다.
- 업데이트를 설치한 뒤 lumiStudio가 다시 켜지지 않던 것을 고쳤습니다. 0.4.0에서 0.5.0으로 올릴 때부터 적용됩니다. 저장하지 않은 파일이 있거나 설치할 파일을 다른 프로그램이 쓰고 있으면, 설치를 시작하지 않고 까닭을 알립니다.
- 업데이트한 lumiStudio와 맞지 않는 디자인 패키지가 말없이 사라지던 것을 고쳤습니다. 이제 목록에 남고, 소스가 있으면 다시 빌드해서 설치할지 묻습니다.
- 실행용 패키지가 따로 있는 디자인 패키지를 IDE에 설치하지 못하던 것을 고쳤습니다. 필요한 패키지를 같은 폴더에서도 찾습니다.
- 첨자나 식 안에서 부른 함수가 배열이나 문자열의 길이를 바꾸면 바뀌기 전의 내용을 읽거나 쓰던 것을 고쳤습니다.
- 인라인된 호출의 인자를 오른쪽부터 계산하던 것을 고쳤습니다. 이제 언제나 왼쪽부터 계산합니다.
- 최적화 `-O3`에서 `Double` 값이 레코드 복사에 덮어써지던 것을 고쳤습니다.
- 큰 레코드를 값으로 넘기면서 뒤의 인자가 그 레코드를 바꾸면, 넘어가는 값이 인라인 여부에 따라 달랐습니다. 이제 언제나 바뀐 값이 넘어갑니다.
- `SetString(S, @Source[I], N)`에서 글자가 깨지던 것을 고쳤습니다.
- 중첩 프로시저가 바깥 루틴의 `var ShortString`이나 열린 배열 매개변수를 쓸 때 나던 내부 오류 200409241을 고쳤습니다.
- 설정에 NaN이나 무한대를 저장하면 설정 파일 전체를 읽지 못하던 것을 고쳤습니다.
- `TRegIniFile`로 실수, 날짜, 시각을 쓴 뒤의 값이 저장되지 않던 것을 고쳤습니다.
- 폼 파일에 적힌 `1.5E-7` 같은 수를 읽지 못하던 것을 고쳤습니다.
- 데이터 그리드에 여러 행을 붙여넣어 첫 행만 들어가면 나머지 셀을 알려 줍니다. 전에는 말없이 빠졌습니다.
- `THttpServer.OnRequest`를 지정하면 경로에 정한 `MaxBodyBytes`가 적용되지 않던 것을 고쳤습니다. 본문이 있는 HEAD 요청도 GET 경로의 한도를 따릅니다. 한도를 넘는 요청에는 본문을 받기 전에 413으로 답합니다.

## 알려진 문제

아직 고치지 못한 문제와 피하는 방법은 [알려진 문제](known-issues.md) 문서에 있습니다.
