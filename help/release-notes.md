# lumiStudio 0.4.0

0.4.0은 값을 정확히 다루는 일과 입력 화면에 가장 많은 공을 들였습니다. 금액은 십진수로 계산하고 저장하며, 읽지 못한 입력이 저장으로 넘어가지 않습니다. 마우스 없이 칸을 채우는 방식도 새로 생겼습니다. 리포트, 스프레드시트, 리본, MDI, 바코드 읽기가 새로 들어왔고, 델파이 프로젝트를 옮기는 `lumi migrate`가 생겼습니다.

0.3.1에서 올린다면 프로젝트를 모두 다시 빌드해야 하고, 이름이 바뀐 유닛과 타입이 많습니다. 숫자나 BLOB을 틀리게 저장하던 결함도 고쳤으니 아래 두 절은 꼭 읽어 주십시오.

- [저장된 자료를 확인하십시오](#저장된-자료를-확인하십시오)
- [올리기 전에 볼 것](#올리기-전에-볼-것)

## 저장된 자료를 확인하십시오

0.3.1까지는 아래 경우에 값이 틀리게 읽히거나 저장될 수 있었습니다. 해당하는 화면이 있으면 그 화면으로 고친 행을 확인하십시오. 0.4.0으로 올려도 이미 저장된 값은 바뀌지 않습니다.

| 0.3.1에서 이렇게 썼다면 | 생길 수 있었던 일 |
|---|---|
| 폼에 `TBCDField`, `TFMTBCDField`, `TLargeintField`, `TFloatField`를 만들어 두고 `TQuery`로 읽음 | 전혀 다른 값을 읽고 저장했습니다. `NUMERIC(12,2)`의 -1.25가 -461506371814791.5776이 되는 식입니다. |
| `BIGINT`처럼 큰 정수 열을 `TIntegerField`나 `TSmallintField`로 읽음 | 6000000000을 1705032704로 읽고, -7을 4294967289로 저장했습니다. |
| BLOB 열이 있는 행을 `TQuery`나 `TTable`로 고침 | 다른 열만 고쳐도 BLOB에 `(BLOB 300 bytes)` 같은 글이 저장되었습니다. |
| 큰 BLOB을 나누어 읽음 | 다른 행이나 다른 열의 내용을 읽을 수 있었습니다. |
| 자릿수가 많은 금액을 다루거나 `BCDDivide`로 나눔 | `Double`을 거치며 끝자리를 잃었습니다. 1000000 ÷ 1.1이 909091이 되었고 메모리 데이터셋의 식도 같았습니다. |
| 스핀, 검색, 태그, 글꼴 크기, 기간 입력 칸에서 포커스를 옮기지 않고 저장 | 마지막에 친 값이 빠졌습니다. |
| 값을 넣지 않은 열이 있는 새 행을 저장 | 데이터베이스의 기본값 대신 NULL이 들어갔습니다. |
| 필터를 건 메모리 데이터셋을 파일로 저장 | 필터에 가려진 행이 파일에 없습니다. |
| "1,234"처럼 쉼표가 든 칸이 있는 그리드나 피벗의 합계 | 그 칸을 빼고 더해 합계가 작았습니다. |
| 엑셀 파일로 표를 바꾸는 가져오기가 도중에 실패 | 표가 빈 채로 남았습니다. |
| 키를 정하지 않고 `GenerateDelete`로 만든 문장을 실행 | 첫 열을 조건으로 써서 다른 행까지 지울 수 있었습니다. |
| 설정 파일이 다른 프로그램에 잠긴 동안 앱을 실행 | 설정이 기본값으로 덮였습니다. |

글을 실수로 바꿀 때 마지막 비트가 어긋나던 것도 고쳤습니다. 정확한 비교에 쓰는 실수 값은 다시 계산해 보십시오.

## 올리기 전에 볼 것

### 빌드와 이름

- **모두 다시 빌드합니다.** 컴파일된 유닛의 형식이 바뀌었습니다. 프로젝트와 직접 만든 패키지를 처음부터 빌드하십시오.
- **`System.JsonDataObjects`는 `System.Json`이 되었습니다.** 옛 이름은 남기지 않았습니다. `uses`를 고칩니다.
- **`SC` 접두어를 뗐습니다.** 약 800개 이름이 바뀌었습니다. `SCInputQuery`는 `InputQuery`입니다. 접두어만 떼서 안 되는 것도 있습니다. `SCShellExecute`는 `ShellOpen`입니다.
- **`TDb…`는 `TDB…`로 적습니다.** 대소문자만 바뀌었으므로 옛 코드도 그대로 빌드됩니다.
- **옮긴 유닛이 있습니다.** `Vcl.Settings`는 `System.Settings`, `Vcl.CommandLine`은 `System.CommandLine`, `Vcl.Rtti`는 `System.TypInfoExt`, `Data.MemDS`는 `Data.MemoryDataSet`입니다. `Vcl.PaintBox.Script`는 없어졌고 `Vcl.Script`의 `TFormScript`를 씁니다.
- **없어진 유닛이 있습니다.** 주로 다른 유닛과 하는 일이 겹치거나 쓰이지 않던 것들입니다.

  | 없어진 유닛 | 대신 쓸 것 |
  |---|---|
  | `System.FileWatcher` | `TFolderMonitor` |
  | `System.TaskScheduler` | `TScheduledTasks` |
  | `System.PerfMonitor` | `TPerfCounters` |
  | `System.ShellExec` | `TProcess`(`System.Process`) |
  | `System.IOUtilsExt`, `System.RegExExt` | `System.IOUtils`, `System.RegularExpressions` |
  | `System.Service`와 딸린 유닛, `System.EventBus`, `System.Concurrent`, `System.AutoStart`, `System.Elevate`, `System.Storage` | 없습니다. 쓰고 있다면 0.3.1의 소스를 프로젝트로 가져오십시오 |

- **`TDataWindow`와 `TGridSource`를 뺐습니다.** REST 서버의 자료는 `TRestConnection`, `TRestDataSet`, `TDataSource`, `TDBGrid`를 이어서 보여 줍니다.
- **차트 종류가 줄었습니다.** `TChart`는 선, 영역, 막대, 범위, 산점도, 캔들, OHLC, 원 차트를 그립니다. 0.3.1에 있던 3D, 히트맵, 게이지, 산키, 지도, ECharts 옵션은 이 릴리스에 없습니다. 이런 차트를 쓰는 앱은 올리기 전에 대안을 정하십시오. 없는 종류를 더하면 그려지지 않고 디버그 출력에 경고가 남습니다. 엔진 유닛의 이름은 `Vcl.Chart.*`에서 `Charting.*`로 바뀌었습니다.
- **패키지를 기능별로 나눴습니다.** 피벗, 바코드, 도킹, 엑셀 내보내기 등이 제 패키지를 갖습니다. 프로그램은 고칠 것이 없습니다. 직접 만든 패키지는 `requires`에 필요한 패키지를 더하십시오.
- **`TCalcEdit`와 `TDBCalcEdit` 대신 `TNumberEdit`와 `TDBNumberEdit`를 쓰십시오.** 옛 컴포넌트는 아직 있지만 앞으로 없앨 예정입니다.

컴파일 오류로 드러나는 변경은 다음과 같습니다.

| 멤버 | 0.4.0 |
|---|---|
| `TEdit.BorderStyle` | 델파이의 `TBorderStyle`(`bsNone`, `bsSingle`)입니다. 선 모양은 `BorderLine`으로 정합니다. |
| `TComboBox.OnDropDown` | `TNotifyEvent`입니다. 항목은 `OnFillItems`에서 채웁니다. |
| 목록과 콤보의 `OnDrawItem`, 탭의 `OnDrawTab` | 델파이와 같은 이벤트입니다. Direct2D로 그리던 코드는 `OnPaintItem`, `OnPaintTab`으로 옮깁니다. |
| `TListBox.Style`, `TProgressBar.Style` | 델파이의 속성입니다. CSS 클래스는 `StyleClass`에 적습니다. |
| 폼의 `OnClose` | `var Action: TCloseAction`을 받습니다. |
| `ToggleState` | `Toggle`로 바뀌었습니다. |

### 입력 화면의 동작

- **읽지 못한 입력이 있으면 저장되지 않습니다.** 날짜나 숫자로 읽을 수 없는 글이 남아 있으면 기본 단추와 `mrOk` 같은 `ModalResult` 단추가 눌리지 않습니다. 그 밖의 저장 단추에서는 `FinishInputs`를 부르십시오. 남은 글을 직접 처리하던 폼은 `AllowsUnreadInput`을 켭니다.
- **메뉴, 도구 단추, 단축키가 치던 값을 먼저 확정합니다.** 포커스를 받지 않는 명령을 누르면 값이 필드에 들어간 뒤 `OnClick`이 불립니다. 직접 만든 취소 단추는 `FinishesEdit := False`로 두십시오. 앱 전체에서 끄려면 `Application.FinishBeforeCommands := False`로 둡니다.
- **키 이벤트가 델파이와 같아졌습니다.** `KeyPreview`는 기본이 꺼짐이고, 켜면 폼이 먼저 키를 받습니다. 폼의 `OnKeyDown`에 기대던 코드는 `KeyPreview`를 켜십시오.
- **`EnterMovesFocus`는 새 `KeyEntry`를 켜고 끄는 다른 이름입니다.** 켜면 Enter와 함께 화살표와 Esc의 동작도 바뀝니다.
- **코드로 `TEdit.Text`를 바꿔도 `OnChange`가 납니다.** 사용자의 입력과 구분해야 하면 플래그를 두십시오. `TPageControl.OnChange`는 사용자가 탭을 옮길 때만 납니다.
- **모달 폼은 어떻게 닫아도 `OnCloseQuery`를 한 번 묻습니다.** 거기서 저장 여부를 물으면 확인 단추로 닫을 때도 묻게 됩니다. `ModalResult`를 보고 가르십시오.
- **폼의 생성자에서 `inherited` 뒤에 넣은 값이 폼 파일의 값을 이깁니다.** `CreateNew`는 폼 파일을 읽지 않습니다.
- **`Color`와 `Font.Color`가 실제로 그려집니다.** 전에는 효과가 없어 남겨 둔 색이 화면에 나타날 수 있습니다. 폼 파일에서 필요 없는 색을 지우십시오.
- **폼과 프레임의 `Font`가 자기 글꼴을 정하지 않은 컨트롤에 적용됩니다.** 옛 폼 파일에 글꼴이 적혀 있으면 화면이 달라질 수 있습니다.
- **`TSpinEdit`에 기본 한계가 없습니다.** 전에는 정하지 않아도 0과 100에서 멈췄습니다. 그 한계가 필요하면 `Max`를 100으로 적으십시오. `Min`과 `Max`가 같으면 한계가 없다는 뜻입니다.
- **실수를 화면에 보일 때 반올림이 한 규칙으로 통일됩니다.** 1.005를 소수 둘째 자리로 보이면 어디서나 1.01입니다. 전에는 `FormatFloat`와 `DisplayFormat`을 쓰는 그리드가 1.00으로 보였습니다.

### 데이터베이스

- **MySQL 연결은 서버가 TLS를 지원하면 인증서와 호스트 이름까지 확인합니다.** 자체 서명 인증서를 쓰는 서버에는 접속하지 못합니다. `sslca`에 인증 기관 파일을 적거나, 확인 없이 암호화만 하려면 `sslmode=require`로 두십시오. TLS가 없는 서버에는 평문으로 접속하고 로그에 경고를 남깁니다.
- **예고: 0.5.0부터 MySQL 연결은 TLS가 기본입니다.** `sslmode`를 적지 않으면 TLS가 없는 서버에 접속하지 못합니다. 그런 서버를 계속 쓴다면 지금 `sslmode=disable`을 적어 두십시오. 연결이 암호화되었는지는 `TMySQLDatabase.Encrypted`로 볼 수 있습니다.
- **예고: 0.5.0부터 SQL Server 연결도 암호화가 기본입니다.** 지금은 `encrypt`를 적지 않으면 암호화를 요구하지 않고 접속하며 로그에 경고를 남깁니다. `encrypt=yes`를 적어 두십시오. 자체 서명 인증서를 쓰는 서버에는 `trustservercertificate=yes`도 적습니다. 암호화하지 않고 계속 쓰려면 `encrypt=no`를 적습니다.
- **INSERT가 값을 넣지 않은 열을 뺍니다.** 데이터베이스의 기본값이 들어갑니다. NULL을 넣으려면 그 필드의 `Clear`를 부르십시오.
- **`Required`, `OnValidate`, `CustomConstraint`를 실제로 검사합니다.** 전에는 저장되던 값이 이제 예외를 낼 수 있습니다.
- **실패를 감추지 않습니다.** 연결이 끊긴 것, 커밋 실패, 여러 문장 가운데 뒤 문장의 오류가 예외로 올라옵니다. 결과가 없는 문장을 `Open`하면 `ENoResultSet`이 납니다.
- **키 없는 UPDATE와 DELETE를 만들지 않습니다.** `GenerateUpdate`와 `GenerateDelete`는 키를 모르면 예외를 냅니다. `KeyFields`를 비우면 기본 키를 찾아 씁니다. MyBatis에서 조건이 모두 빠진 update와 delete도 `EMyBatisError`로 막습니다. 표 전체를 고치려면 `TMyBatis.AllowsAllRows`를 켜십시오.
- **보내지 않은 변경이 있으면 `Refresh`와 다시 불러오기가 예외를 냅니다.** 먼저 `ApplyUpdates`로 보내거나 변경을 취소하십시오.
- **일부 열의 필드 타입이 바뀌었습니다.** SQLite의 정수 열과 MySQL의 `INT UNSIGNED`는 `TLargeintField`입니다. 폼에 만들어 둔 필드가 있으면 바꾸십시오. 범위를 넘는 값을 `TIntegerField`에 넣으면 예외가 납니다.
- **SQLite 암호화가 엄격해졌습니다.** 암호화하지 않은 파일에 비밀번호를 주면 오류이고 새 파일은 처음부터 암호화됩니다.
- **그리드에서 복사하거나 내보내면 보이는 글이 아니라 값이 나갑니다.** 날짜는 `yyyy-mm-dd`이고, 15자리를 넘는 수는 엑셀에 글자로 들어갑니다. 이 파일을 읽는 프로그램이 있으면 확인하십시오.

### 실행과 명령줄

- **프로그램이 끝날 때 `TTask` 작업을 10초까지만 기다립니다.** 끊기면 안 되는 작업은 끝나기 전에 `ITask.Wait`로 기다리십시오. 시간은 `TThreadPool.ExitTimeout`으로 바꿉니다.
- **`lumi`는 모르는 명령이나 옵션을 받으면 아무 일도 하지 않고 종료 코드 2로 끝납니다.** 빌드 스크립트에 틀린 옵션이 있었다면 이제 드러납니다. `lumi tests`는 테스트 프로그램이 비정상으로 끝나도 실패로 봅니다.

### 네트워크

- **서버와 저수준 네트워크 유닛이 바뀌었습니다.** `THttpRequest`와 `TRestClient`로 요청만 보내는 코드는 대부분 그대로 컴파일됩니다.
- **서버의 처리기는 `THttpContext` 하나만 받습니다.** 요청은 `AContext.Request`에서 읽고 응답은 `AContext.Reply`로 보냅니다. `AHandled`는 없어졌으므로 지웁니다.
- **`THttpServer`는 클래스입니다.** 만든 쪽에서 해제합니다. `Start`는 예외를 던지지 않으므로 돌려받은 `TNetError`의 `Ok`를 확인하십시오.
- **`System.Utils`의 `TUtils`가 없어졌습니다.** 유닛의 다른 함수는 그대로입니다.

  | 0.3 | 0.4 |
  |---|---|
  | `BytesToHex`, `BinToHex` | `THashIO.ToHex`(`System.Hash.IO`). 전과 같이 소문자입니다 |
  | `HexCharToByte` | `THashIO.FromHex`. 글 전체를 한 번에 바꿉니다 |
  | `GetString(bytes)` | `TEncodingDetector.DecodeToString`(`System.EncodingDetect`) |
  | `GetString(bytes, encoding)` | `encoding.GetString`. BOM은 빼 주지 않습니다 |
  | `GetGUID` | `TGUID.NewGuid.ToString`. 중괄호와 하이픈이 들어 있습니다 |
  | `RandomStr` | 토큰과 비밀번호는 `TCrypt.RandomBytes`(`System.Crypt`), 임시 이름은 `THash.GetRandomString`(`System.Hash`) |
  | `CompareStringIncludeNumber` | `TStringsExt.NaturalCompare`(`System.StringsExt`) |

유닛 대응표와 예제는 아래 "네트워크 라이브러리에서 바뀐 것"에 있습니다.

## 새 기능

### 입력 화면

- **`TNumberEdit`, `TDBNumberEdit`**: 금액과 수량을 십진수로 받습니다. 칸에 `=1200*3+500`을 치면 4,100이 되고, F4로 계산기를 엽니다.
- **키보드로 채우는 화면**: `KeyEntry`를 켜면 Enter와 화살표로 칸을 옮깁니다. 짧게 친 날짜를 읽고, 콤보에서는 초성이나 코드로 항목을 찾습니다. IDE로 만든 새 프로젝트에는 켜져 있습니다.
- **`TFieldPanel`**: 이름표와 입력 칸을 줄 맞춰 놓습니다. 좌표를 하나씩 적지 않아도 됩니다.
- 콤보 상자와 목록 상자를 JSON으로 채울 수 있고, 대화상자에 저절로 닫히는 시간을 정할 수 있습니다.

### 금액과 데이터

- **`TDecimal`**: 오차 없이 계산하는 십진수 타입입니다. 글로 쓴 식은 `TMathExpression`이 십진수로 셈합니다.
- **`RaiseOnDecimalLoss`**: 열의 소수 자리를 넘는 값을 넣으면 반올림하지 않고 예외를 냅니다. 디자이너에서 새로 놓는 `TDatabase`에는 켜져 있습니다.
- **`TMemTable`의 변경 저장**: 고친 내용을 모아 `ApplyUpdates`로 보냅니다. 그 사이 다른 사람이 고친 행은 `EUpdateConflict`로 알립니다. 합계와 그룹, 커서 복제, 파일과 JSON 저장도 됩니다.
- **`CommandTimeoutMs`**로 오래 걸리는 문장을 끊고, 실행한 SQL을 추적합니다.
- 옛 엑셀 파일(`.xls`)을 읽습니다. MyBatis 매퍼에서 파스칼 유닛을 만들고, 잘못된 매퍼는 빌드할 때 알립니다.

### 리포트와 스프레드시트

- **`TReport`, `TReportViewer`**: 밴드, 표, 차트, 바코드, 스크립트를 쓴 리포트를 미리 보고 인쇄합니다. PDF(PDF/A와 암호 포함), Excel, HWPX로 내보냅니다. 템플릿은 `.lumireport` XML 파일입니다. 화면에서 그리는 디자이너는 이 릴리스에 들어 있지 않습니다.
- **`TSpreadsheet`**: 폼에서 `.xlsx` 파일을 열어 고치고 저장합니다. 수식, 필터, 표, 셀 스타일을 다룹니다. 차트, 그림, 조건부 서식, 매크로는 다루지 않으며 **저장하면 파일에서 없어집니다**. 원본에 이런 것이 있었는지는 `Book.Losses`로 미리 확인하십시오.

### 화면

- 델파이와 같은 이름과 방식으로 MDI를 만듭니다. Office 모양의 리본과 Backstage도 들어왔습니다.
- 컨트롤 사이의 끌어다 놓기, 폼의 인쇄와 그림 저장, 폼의 `AutoScroll`이 됩니다. `AutoScroll`은 디자이너에서도 동작합니다.
- `OnPaint`에서 `Canvas`로 그리던 델파이 코드를 그대로 쓸 수 있습니다.
- SVG가 더 많은 요소를 그리고, 그리지 못한 것은 `SvgNotDrawn`으로 알려 줍니다. AVIF 그림을 읽습니다.
- 스크린 리더 같은 보조 기술이 더 많은 컨트롤을 읽고 조작합니다.
- 슬라이드 쇼, 정보 대화상자, PIN 입력, 전역 단축키가 있습니다. AI 모델과 대화하는 `TAiChat`도 새로 생겼습니다.

### 장치와 윈도우

- **바코드**: `TBarcodeReader`가 그림에서 바코드를 찾습니다. `TBarcodeScanner`는 키보드, COM, HID, 네트워크 방식의 스캐너를 받고, `TPhoneScanner`는 휴대폰 카메라를 스캐너로 씁니다.
- **시스템 감시**: 폴더, 서비스, 이벤트 로그, 예약 작업, 네트워크, 장치, 프로세스, 성능 카운터를 컴포넌트로 다룹니다. 진단 자료는 `TSysInfo.ToJson`으로 모읍니다.
- 글을 소리로 읽거나 WAV로 저장하고, 소리를 재생합니다.

### 델파이에서 옮기기

`lumi migrate`가 델파이의 폼, 유닛, 프로젝트 파일을 새 폴더에 변환합니다. 원본은 고치지 않습니다. 델파이에 들어 있는 표준 컴포넌트를 다루며, 바꾸지 못한 것은 폼에 주석으로 남기고 보고서에 적습니다. `--check`를 붙이면 파일을 만들지 않고 결과만 보여 줍니다.

### 명령줄 도구

| 명령 | 하는 일 |
|---|---|
| `lumi lint` | 컴파일은 되지만 틀렸을 법한 코드를 찾습니다 |
| `lumi format`, `lumi uses` | 소스를 정리하고, 유닛이 서로 물린 곳을 보여 줍니다 |
| `lumi tests` | 바뀐 것만(`--changed`), 실패한 것만(`--failed`), 여러 프로젝트를 나란히(`--jobs`) 돌립니다 |
| `lumi package` | 설치 파일을 만듭니다. Inno Setup이 필요합니다 |
| `lumi ci init` | GitHub Actions 워크플로를 만듭니다 |
| `lumi client` | 서비스의 라우트나 OpenAPI 문서에서 호출하는 유닛을 만듭니다 |
| `lumi manual` | 앱의 사용자 매뉴얼을 만듭니다 |
| `lumi terms`, `lumi phrases` | 화면에 쓴 용어와 문구를 사전에 맞춰 봅니다 |
| `lumi lib add` | 컴포넌트 패키지를 플랫폼에 더합니다 |

`lumi lib`는 바뀐 패키지만 다시 빌드합니다.

### IDE

- 옵션 창을 델파이처럼 다시 꾸몄고, 새 프로젝트 템플릿과 테마 편집기, 언어 편집기를 넣었습니다.
- 편집기 여백에서 테스트를 바로 실행합니다. 파일에서 찾기는 ripgrep을 써서 빨라졌습니다.
- 유닛의 클래스 관계와 루틴의 흐름을 그림으로 봅니다.
- 디버거에서 식을 계산하고, 바깥에서 바뀐 파일을 다시 읽습니다.

## 네트워크 라이브러리에서 바뀐 것

네트워크 계층을 새로 썼습니다. 이제 Delphi-Cross-Socket 코드는 들어 있지 않습니다. `THttpRequest.New(...)`로 요청을 보내던 코드는 대부분 그대로 컴파일되지만, 서버와 저수준 유닛을 직접 쓰던 코드는 고쳐야 합니다.

### 없어진 유닛과 대신 쓸 것

| 0.3 | 0.4 |
|---|---|
| `Net.HttpServer`, `Net.HttpRouter` | `Net.Http.Server`, `Net.Http.Router`, `Net.Http.Exchange`(요청과 응답) |
| `Net.HttpClient`(`IHttpClient`) | `Net.Http.Client`(`THttpClient`) |
| `Net.HttpMiddleware` | `Net.HttpFilters`(`THttpFilters`) |
| `Net.HttpParams`, `Net.HttpUtils` | `Net.Http.Headers`, `Net.Http.Cookies`, `Net.Http.Multipart`, `Net.Url` |
| `Net.WebSocketServer`, `Net.WebSocketClient` | `Net.WebSocket.Server`, `Net.WebSocket.Client` |
| `Net.Socket`, `Net.Server`, `Net.TcpClient` | `Net.Links`, `Net.Listener` |
| `Net.SslSocket`, `Net.OpenSSL` | `Net.Tls`, `Net.Tls.Link` |
| `Net.UdpSocket`, `Net.RawSocket` | 없음. `Winapi.Winsock2`를 직접 씁니다 |

다음 기능은 없어졌습니다.

- 라우트 안의 정규식(`:id(\d+)`). 값은 처리기에서 확인합니다.
- 디렉터리 목록 보기와, 모든 WebSocket 연결에 한꺼번에 보내기. 필요하면 연결 목록을 직접 두고 하나씩 보냅니다.
- 미들웨어 가운데 `ForwardedHeaders`, `ClientAddr`, `Vhost`, `Paginate`, `SlowDown`, `HealthCheck`, `Metrics`, `MethodOverride`, `Favicon`, `CacheControl`, `LastModified`, `ContentNegotiation`, `AcceptLanguage`, `Logger`, `Timeout`, `TraceContext`. `BodyLimit`은 `Server.Options.MaxBodyBytes`로, `AccessLog`는 `Net.HttpAccessLog`로 바꿉니다.

패키지도 `netbase`, `tlsbase`, `httpbase`, `httptls`, `httpserver` 등으로 나뉘었습니다. 프로그램은 고칠 것이 없습니다. 직접 만든 패키지는 `uses`에 적은 유닛이 든 패키지를 `requires`에 넣고 다시 빌드합니다.

### 서버: 처리기의 새 모양

처리기는 이제 `THttpContext` 하나만 받습니다. 요청은 `AContext.Request`, 응답은 `AContext.Reply`입니다. `AHandled`는 없어졌고, 응답을 보내면 처리한 것으로 봅니다.

```pascal
program Orders;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.Json, Net.Types, Net.Http.Exchange, Net.Http.Server;

begin
  var Server := THttpServer.Create;
  try
    Server.Router.Get('/hello/:name',
      procedure(AContext: THttpContext)
      begin
        AContext.Reply.Text('Hello, ' + AContext.Path['name']);
      end);

    Server.Router.Post('/orders',
      procedure(AContext: THttpContext)
      begin
        var Order := autofree ParseJsonObject(AContext.Request.BodyText);
        if Order = nil then
          raise EHttpStatus.Create('A JSON object is expected', 400);

        AContext.Reply.Status := 201;
        AContext.Reply.Json(Order.ToJSON);
      end);

    var Started := Server.Start('localhost', 8080);
    if not Started.Ok then
      raise Exception.Create(Started.Text);

    WriteLn('http://localhost:8080/hello/lumi (Enter: stop)');
    ReadLn;
  finally
    Server.Free;
  end;
end.
```

- `THttpServer`는 인터페이스가 아니라 클래스이므로 만든 쪽에서 해제합니다.
- `Start`는 예외를 던지지 않고 `TNetError`를 돌려줍니다. 주소에 `'localhost'`를 주면 이 컴퓨터의 접속만, 빈 문자열을 주면 모든 주소의 접속을 받습니다.
- 한도와 제한 시간은 `Server.Options`에 모았습니다. 시작하기 전에 정합니다. 요청 본문은 기본으로 64MB까지 받고, 넘으면 413으로 답합니다.
- https는 서버를 시작하기 전에 켭니다. `Acceptor`는 서버를 해제한 뒤에 해제합니다.

```pascal
{ uses Net.Tls, Net.Tls.Link }
var Tls := TTlsServerOptions.Create;
Tls.Identity := TTlsIdentity.FromFiles('chain.pem', 'key.pem');
var Acceptor := TTlsAcceptor.Create(TTlsServerSettings.Create(Tls));
Tls.Free;
Server.OnLowerProtocol := Acceptor.NewProtocol;
```

### 클라이언트

`THttpRequest`, `TRestClient`는 쓰는 방법이 그대로입니다. `IHttpClient`를 넘기던 자리에는 `THttpClient`를 넘기고, 요청이 모두 끝난 뒤 직접 해제합니다. `THttpClient`만 쓸 때는 https를 한 번 켜야 합니다.

```pascal
{ uses Net.Http.Client, Net.Http.Client.Tls }
THttpClient.DefaultTlsFactory := OpenSslTls;

var Client := THttpClient.Create;
try
  var Reply := Client.Get('https://example.com/');
  if Reply.StatusCode = 0 then
    WriteLn('No answer: ', Reply.Failure.Text)
  else
    WriteLn(Reply.StatusCode, ' ', Reply.Text);
finally
  Client.Free;
end;
```

`TWebSocketClient.Open`은 접속을 시작만 하고 바로 돌아옵니다. 첫 메시지는 `Handlers.OnOpened`에서 보냅니다.

### 컴파일은 되지만 동작이 달라진 것

- 이름이 CN에만 있고 SAN에 없는 인증서는 거절합니다.
- `https`에서 `http`로 가는 리다이렉트는 따라가지 않습니다. `user:password@`가 든 주소도 거절합니다.
- `THttpClient`는 `UseCookies`를 켜야 쿠키를 기억합니다.
- 메모리로 받는 응답은 256MB까지입니다. 더 큰 것은 파일이나 스트림으로 받습니다.
- 서버는 응답을 gzip이나 deflate로만 압축합니다. gzip으로 온 요청 본문은 풀지 않고 그대로 넘깁니다.
- 서버는 `X-Forwarded-For`를 읽지 않습니다. 리버스 프록시 뒤에서는 요청 수 제한과 접속 기록에 프록시의 주소가 쓰입니다.
- 요청이 남은 채 프로그램이 끝나면 그 요청은 취소로 끝납니다. 기다리던 스레드도 풀려납니다.

## 주요 고침

- 0.3.1은 한글이 든 폴더에 설치하거나 다른 PC에 설치하면 프로젝트를 빌드하지 못할 수 있었습니다. 고쳤습니다.
- 설치한 lumiStudio에서 컴포넌트 패키지가 빌드되지 않았습니다. 이제 만들고 설치할 수 있습니다.
- 한글이 든 폴더의 프로젝트에서도 테스트 커버리지가 표시됩니다.
- 터미널이 화면에 나타나기 전에 셸이 끝나면 계속 실행 중인 것으로 남았습니다. 이제 끝난 것과 종료 코드를 알립니다.
- Visual C++ 런타임이 없는 새 윈도우에서도 데이터베이스와 바코드 같은 기능의 DLL이 모두 실행됩니다.
- 글과 숫자를 서로 바꾸는 함수가 값에 따라 1.5배에서 30배 빨라졌습니다.
- 지우거나 이름을 바꾼 유닛의 컴파일된 파일이 빌드에 계속 쓰이던 것을 고쳤습니다.
- 다른 스레드가 도는 동안 프로그램이 끝나거나 `TTask` 작업 안에서 `Halt`를 부르면 접근 위반이 나거나 멈출 수 있던 것을 고쳤습니다.
- 컨트롤을 자기 마우스나 키 이벤트 안에서 해제하거나 `TWebView`를 준비가 끝나기 전에 해제하면 나던 접근 위반을 고쳤습니다.

## 알려진 문제

- 앱 설정(`System.Settings`)과 INI, YAML 파일에 실수를 저장하면 유효 숫자가 15자리까지만 남습니다. 모든 자리가 필요하면 `Value.ToString`으로 바꾼 글을 저장하십시오.
- 열의 소수 자리를 넘는 값은 데이터베이스가 오류 없이 반올림해 저장합니다. 예외로 알고 싶으면 `RaiseOnDecimalLoss`를 켜십시오.
- 그리드에 붙여넣은 값은 열의 최솟값과 최댓값을 검사하지 않습니다. `OnValidateEdit`에서 검사하십시오.
- 중첩된 제네릭 타입을 제네릭 메서드의 매개변수로 쓰면 컴파일러가 비정상으로 끝날 수 있습니다. 그 타입을 밖으로 빼십시오.

나머지와 피하는 방법은 [알려진 문제](known-issues.md) 문서에 있습니다.
