# RTL/VCL 레퍼런스 자동 생성

저장소 루트에서 실행한다. Python 3.10 이상과 MoonCompiler Win64 툴체인이 필요하다. `out/tools/tools.cfg`가 없으면 먼저 `.\build-tools.ps1 -SkipLib`를 실행한다.

```powershell
# Generate once
pwsh -File tools/help/reference/build.ps1
# Rebuild after source changes until Ctrl+C
pwsh -File tools/help/reference/build.ps1 -Watch
# Verify the generated site without writing pages
pwsh -File tools/help/reference/build.ps1 -Check
# Run after the first build
python -B tools/help/reference/test_reference.py
```

결과는 `out/reference/site/index.html`이다. 배포용 도움말과 수기로 작성한 가이드는 변경하지 않는다.

## 목차와 검색

유닛 화면은 종류별로 이름과 요약을 보여 준다. 타입을 선택하면 전체 이름, 상위 문서, 멤버 종류, 상속 계층, 선언 요약, 소스 정보, 주석이 한 화면에 표시된다. 메서드·속성·이벤트·필드 목록은 URL의 멤버 종류로 구분한다. 예를 들어 `u-vcl.buttons.html#tbutton:event`는 TButton의 이벤트 목록이다. 상속 멤버와 protected 표시 여부를 각각 선택할 수 있다. 멤버를 선택하면 해당 선언과 오버로드만 표시된다.

- 왼쪽 목차에서 네임스페이스 → 유닛 → 타입 → 멤버 순으로 펼친다. 유닛이 48개를 넘으면 첫 글자로 한 번 더 묶는다. 화살표는 하위 항목을 펼치고 이름은 본문으로 이동한다. 좁은 화면에서는 상단 목차 버튼으로 연다.
- `/`로 검색창에 포커스를 옮긴다. 유닛, 타입, 멤버 이름을 대소문자 구분 없이 검색한다. `TStrings.Add`처럼 범위를 좁히거나 `TButton.OnClick`처럼 상속받은 멤버를 검색할 수 있다. 정확히 일치하는 이름을 우선해 최대 100건을 표시한다.
- Enter는 첫 결과를 열고 Esc는 검색을 취소한다. 검색 결과를 열면 목차에서 선언 위치가 자동으로 펼쳐진다.

## 생성과 갱신

- `ExtractReference.pas`는 IDE의 Insight.Outline과 Insight.Docs로 소스의 interface 영역을 읽는다. private과 strict private 멤버는 제외한다. 선언 요약, 접근 수준, 주석, 소스 행 번호를 추출한다. 이벤트는 IDE와 같은 On 접두사 규칙으로 분류한다.
- `generate.py`는 source 아래 rtl, system, data, vcl, report의 .pas 파일을 순회한다. linux와 tools 폴더는 제외한다. 본문은 소스 주석의 언어를 유지한다. 조건부 컴파일과 include를 완전히 해석하지 않으므로 설치 버전의 API와 다를 수 있다.
- 유닛별 HTML에서 클래스와 멤버로 이동한다. 같은 이름의 오버로드는 한 위치에 모은다. 같은 유닛 또는 이름이 유일한 기본 클래스에서 상속 계층을 연결한다. 이름이 모호하거나 제네릭 타입을 해석할 수 없으면 연결을 중단한다.
- 감시 모드는 3초마다 파일 목록과 수정 시각을 확인한다. 변경을 감지하면 상속 관계를 포함해 전체를 다시 분석하고, 결과가 바뀐 파일만 교체한다. 브라우저에서 새로 고침하면 변경을 확인할 수 있다.
- generated.json에 직전 생성 파일의 해시를 기록한다. 사라진 유닛은 이전 생성본과 동일할 때만 정리한다. 직접 수정한 파일과 충돌하면 갱신을 중단한다. 수정 내용을 별도로 보관한 뒤 원문 주석이나 가이드에 반영한다. -Check는 결과가 오래되었거나 충돌하면 실패한다.
- 기존 preview.py와 preview.html.j2는 개별 CLI 조회를 시험한 초기 시안이다. 자동 생성에는 사용하지 않는다.

## 제안 목차

- RTL/VCL 레퍼런스
  - API 인덱스
    - 네임스페이스별 유닛 목록
    - 타입과 전역 함수 알파벳 인덱스
    - 클래스 상속 계층
  - 사용 가이드
    - RTL 기본 기능, VCL 폼과 컨트롤
    - 리본, 차트, 리포트, 데이터베이스, 바코드 등 기존 주제별 문서

목차에서는 유닛까지 탐색한다. 클래스와 멤버는 본문 링크, 검색, F1으로 찾는다. 기존 가이드의 파일명과 링크를 유지하고 관련 API와 양방향으로 연결한다. lumiStudio, lumiPascal, 서드파티 목차는 변경하지 않는다.

## 페이지 템플릿

Embarcadero RAD Studio Athens의 탐색 구조를 참고한다. 설명과 코드는 lumi 소스에서 가져온다.

| 공식 문서에서 확인한 형식 | lumi 적용 순서 |
|---|---|
| [유닛](https://docwiki.embarcadero.com/Libraries/Athens/en/Vcl.StdCtrls) | 상위 네임스페이스, 유닛명, 용도, 패키지, 클래스·인터페이스·레코드·타입·루틴·상수별 이름과 요약 |
| [클래스](https://docwiki.embarcadero.com/Libraries/Athens/en/Vcl.StdCtrls.TButton) | 상위 유닛, 전체 이름, 멤버 종류별 링크, Pascal 선언, 상속 계층, 설명, 관련 가이드 |
| [멤버 목록](https://docwiki.embarcadero.com/Libraries/Athens/en/Vcl.StdCtrls.TButton_Properties) | 상속 멤버와 protected 멤버 표시 옵션, 이름, 접근 수준, 선언 클래스, 한 줄 요약. 긴 설명은 다음 줄에 표시 |
| [메서드](https://docwiki.embarcadero.com/Libraries/Athens/en/System.Classes.TStrings.Add) | 상위 타입, 이름, 오버로드별 선언, 매개변수, 반환값, 예외, 리소스 소유권, 스레드 제약, 예제, 관련 API |
| [이벤트](https://docwiki.embarcadero.com/Libraries/Athens/en/Vcl.Controls.TControl.OnClick) | 선언 타입, 이벤트 타입, 발생 조건과 순서, 핸들러 인수, 취소 가능 여부, 사용 예제 |

속성은 타입, 읽기·쓰기 가능 여부, 기본값과 저장 조건을 표시한다. 전역 루틴은 타입 대신 유닛으로 돌아간다. 빈 항목은 생략한다. Delphi와 다른 동작과 주의 사항은 본문에서 별도로 강조한다. 문법 비교가 필요하면 각 언어의 코드 블록을 세로로 배치한다.

## 배포 도움말 통합 전 확인할 사항

빌드 프로필별 유닛·패키지 필터, 선언 원문, 재공개와 오버라이드 구분, 번역 검토, 예제 검증을 추가한다. F1과 도움말 검색에 같은 문서 키를 사용하고, 한국어 및 영어 가이드에서 생성된 문서로 연결한다. 기존 가이드의 이미지와 링크는 유지한다.
