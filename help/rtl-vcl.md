# RTL/VCL 레퍼런스

함수와 클래스가 속한 유닛, 자주 쓰는 속성과 메서드, 응용 예제를 찾습니다.

**RTL**은 문자열, 숫자 변환, 목록 등 화면 없이 쓸 수 있는 기본 기능을 제공합니다. **VCL**은 폼과 컨트롤을 만들고 이벤트를 처리합니다. 데이터베이스처럼 두 영역을 함께 쓰는 작업은 데이터 조회와 화면 표시를 나누어 살펴보세요.

## 이름으로 찾기

| 찾는 이름 | 유닛 | 관련 설명 |
|---|---|---|
| `TryStrToInt, IntToStr` | `System.SysUtils` | [RTL 주요 타입과 함수](rtl.md) |
| `TStringList` | `System.Classes` | [RTL 주요 타입과 함수](rtl.md) |
| `TObjectJson` | `System.ObjectJson` | [객체를 JSON으로](object-json.md) |
| `TForm` | `Vcl.Forms` | [VCL 주요 컴포넌트와 이벤트](vcl.md) |
| `TEdit` | `Vcl.Edit` | [VCL 주요 컴포넌트와 이벤트](vcl.md) |
| `TButton` | `Vcl.Buttons` | [VCL 주요 컴포넌트와 이벤트](vcl.md) |
| `TMenuItem.AutoCheck`, `Click` | `Vcl.Bar` | [메뉴 항목의 체크 상태](vcl.md#tmenuitem의-체크-상태와-click) |
| `TLabel` | `Vcl.Labels` | [VCL 주요 컴포넌트와 이벤트](vcl.md) |
| `TCanvas` | `Vcl.Graphics` | [Paint에서 Canvas로 그리기](canvas-painting.md) |
| `TDatabase, TQuery` | `Data.Sql.Components` | [SQLite 조회와 그리드 연결하기](database.md) |
| `ExecSQL`, `ExecSQLScalar`, `Open` | `Data.Sql.Components` | [SQL 실행과 결과 읽기](database.md#sql-실행과-결과-읽기) |
| `TField.CalcExpression` | `Data.DB` | [계산식 지정하기](memory-tables.md#식으로-필드-값-계산하기) |
| `TMemoryTable` (별칭 `TMemTable`, `TMemoryDataSet`) | `Data.MemoryDataSet` (`dbrtl`) | [메모리 테이블과 변경 저장](memory-tables.md) |
| `TDataSource` | `Data.DB` | [SQLite 조회와 그리드 연결하기](database.md) |
| `TDBGrid` | `Vcl.DBGrids` | [SQLite 조회와 그리드 연결하기](database.md) |
| `TDBGrid.SelectedField`, `ReadOnly` | `Vcl.DBGrids` | [그리드의 포커스와 편집 제한](database.md#그리드의-포커스와-편집-제한) |

## 설치된 버전에서 선언 확인하기

PATH에 lumi가 등록된 터미널에서 다음 명령을 한 줄씩 실행하세요. 첫 명령은 클래스의 멤버를 훑어보고, 둘째는 이벤트 하나를 지정하며, 마지막은 이름의 일부로 선언을 찾습니다.

```powershell
lumi api TButton --brief
lumi api TButton.OnClick
lumi api --search TryStrToInt
```

### 상속 관계와 메서드 재정의 확인하기

프로젝트 폴더에서 다음 명령을 실행하면 현재 프로젝트와 플랫폼의 타입을 함께 검색합니다.

```powershell
lumi hierarchy TButton --depth=1
lumi hierarchy TControl.Paint
lumi hierarchy TButton --depth=1 --json
```

- 첫 번째 명령은 `TButton`의 상위 타입과 `TCalculatorKey`처럼 바로 아래 단계의 하위 타입을 보여 줍니다. 인터페이스 이름을 지정하면 이를 구현한 클래스를 트리로 볼 수 있습니다.
- 두 번째 명령은 타입별로 `Paint`의 선언 위치, 공개 범위, `virtual`·`override`·`reintroduce` 등의 지시어와 `inherited` 호출 여부를 보여 줍니다. 예를 들어 `TControl.Paint`는 `protected` 범위의 가상 메서드입니다. `TCaptionButton.Paint`는 이 메서드를 재정의하고 `inherited`를 호출하지 않습니다.
- 세 번째 명령은 첫 번째 결과를 JSON으로 출력합니다. MCP 도구 이름은 `lumi_hierarchy`입니다.

`--depth`를 생략하면 하위 타입이 총 150개를 넘지 않는 단계까지만 표시합니다. 더 깊이 보려면 `--depth=n`으로 하위 단계 수를 지정하세요. 유닛 내부에서만 쓰는 빈 클래스는 개수만 표시합니다.

이 편은 주요 API와 예제를 묶은 안내입니다. 전체 선언은 설치 버전의 lumi api로 확인하세요. [폼에 놓는 방법](palette.md)과 [코드에서 쓰는 문법](lumipascal.md)도 함께 볼 수 있습니다.

## RTL 기본 라이브러리

- [RTL 주요 타입과 함수](rtl.md)
- [객체를 JSON으로](object-json.md)

## VCL 폼과 컨트롤

- [VCL 주요 컴포넌트와 이벤트](vcl.md)

## 화면 프로그래밍

- [입력 화면](data-entry.md)
- [입력 폼의 칸 배치](fields.md)
- [저절로 닫히는 대화상자](dialogs.md)
- [MDI](mdi.md)
- [리본](ribbon.md)
- [Paint에서 Canvas로 그리기](canvas-painting.md)
- [SVG 그림](svg.md)

## 데이터, 차트와 리포트

- [SQLite 조회와 그리드 연결하기](database.md)
- [메모리 테이블과 변경 저장](memory-tables.md)
- [차트: 사용자 안내서](charts-user.md)
- [차트: 프로그래머 안내서](charts.md)
- [리포트](reports.md)

## 장치와 시스템

- [바코드 스캐너](barcode-scanning.md)
- [바코드 읽기](barcode-reading.md)
- [휴대폰과 주고받기](phone-link.md)
- [예약 작업과 시스템 감시](system-monitoring.md)

## 호환성과 참고서

- [델파이 컴포넌트와 lumi 컴포넌트](delphi-components.md)
- [플랫폼 참고서 (영어)](platform-reference.md)
