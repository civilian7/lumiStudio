# RTL/VCL API 레퍼런스 설계

이 폴더는 0.7.0 이후 소스 주석 기반 자동 생성을 준비하는 시안이다. 배포 도움말과 분리한다. 클래스별 문서를 수기로 관리하지 않는다.

## 미리보기

lumi 저장소 루트에서 도움말 빌드로 만든 Python 환경과 설치된 lumi CLI를 사용한다.

```powershell
.\out\help\venv\Scripts\python.exe -B tools\help\reference\preview.py
```

결과는 `out/scratch/rtl-vcl-reference/index.html`이다. 인터넷 연결 없이 열린다. 소스 주석과 시그니처는 실행 시점의 `lumi api --json --examples=0`에서 읽는다. 번역하지 않은 영문 주석을 그대로 표시한다. 시안은 선택한 클래스만 상속 목록에 포함하며 상세 링크는 세 가지 조회 사례에만 제공한다.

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

## 정식 생성 전 확인할 사항

1. 전체 유닛과 공개 심벌을 일괄 추출한다. 현재 CLI의 개별 조회만으로 전체 목록을 확정할 수 없다. 접근 수준, 패키지, 필드, 선언 원문과 재공개 여부를 추출기에 추가한다. 축약 시그니처에서 누락된 정보를 추측하지 않는다.
2. 정식 문서 키는 유닛을 포함한 전체 이름으로 만든다. Pascal 식별자는 대소문자를 구분하지 않는다. 제네릭 인수 개수와 멤버 종류를 구분하고 오버로드는 한 페이지 안에 시그니처별 앵커를 둔다. 소스 줄 번호는 문서 키에 넣지 않는다.
3. 상속 멤버는 최초 선언과 재정의·재공개를 구분한다. TButton.OnClick 조회 결과에는 여러 클래스가 있다. 시안은 TButtonControl의 설명을 보여 준다. 정식 F1에서는 현재 타입과 선언 위치를 함께 표시한다.
4. 한영 템플릿과 번역 데이터를 분리한다. 소스 주석 변경 시 번역 검토 대상을 표시한다. 검토된 예제만 연결한다. 번역 누락과 주석 누락은 빌드 보고서에서 구분한다.
5. 생성 파일은 out/help 아래 언어별 스테이징 폴더에 넣고 기존 MkDocs 빌드에 연결한다. API 인덱스, 검색, F1에서 같은 문서 키를 사용한다. 생성 전후 일반 가이드 링크와 오프라인 검색을 검사한다.
6. 최소 검증 사례는 TStrings.Add의 두 시그니처, TButton에서 상속 이벤트로 이동, System.SysUtils.TryStrToInt의 유닛 복귀다. 중복 ID, 깨진 링크, 절대 소스 경로 노출을 검사한다.
