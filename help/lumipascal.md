# lumiPascal 레퍼런스

lumiPascal 예제를 실행하고 기존 Pascal 코드와 비교해 확장 문법의 쓰임을 익힙니다.

이 도움말에서는 lumi가 확장한 Pascal 언어를 **lumiPascal**이라고 부릅니다. 컴파일러 이름은 **MoonCompiler**입니다. 기본 프로필은 unleashed 모드, UTF-8 소스, Double 실수 리터럴을 사용합니다. 설정 이름은 그대로 유지합니다. 일반 델파이 컴파일러에서는 일부 확장 문법을 사용할 수 없습니다.

## 콘솔 실습 준비

1. **파일 > 새로 만들기 > 콘솔 애플리케이션**을 선택하고 빈 실습용 프로젝트를 만듭니다.
2. **프로젝트 > 소스 보기**를 엽니다. 아래 예제 중 하나를 골라 program부터 마지막 end.까지 새 프로젝트에 넣습니다. 플랫폼 소스에는 별도 모드 지시문을 넣지 마세요.
3. **Ctrl+Shift+S**로 저장하고 **Ctrl+Shift+F9**로 실행합니다. 창이 바로 닫히면 프로젝트 폴더에서 PowerShell로 `lumi run .`을 실행합니다.
4. 본문의 출력과 비교하고 입력값 하나만 바꿔 다시 실행합니다. 오류 줄을 찾으려면 [빌드와 실행](build-run.md)을 보세요.

**단계별 학습**

[프로그램 구조와 첫 실행](pascal-basics.md) → [조건식, match와 반복 간격](pascal-choices.md) → [값 없음, nil과 안전한 멤버 접근](pascal-missing.md) → [lumiPascal 종합 실습 • 주문과 배송비](language-guide.md)

델파이에 익숙하다면 [기존 문법 비교](syntax-comparison.md)부터 읽으세요. 폼과 데이터베이스의 클래스는 [RTL/VCL 레퍼런스](rtl-vcl.md), 메뉴와 디버거는 [lumiStudio 사용법](ide.md)에서 찾을 수 있습니다.

## 시작하기

- [프로그램 구조와 첫 실행](pascal-basics.md)
- [기존 Pascal과 확장 문법 비교](syntax-comparison.md)
- [코드 토큰 수와 실행 시간 비교](pascal-measurements.md)
- [lumiPascal 확장 문법 빠른 찾기](language.md)
- [lumiPascal 종합 실습 • 주문과 배송비](language-guide.md)

## 언어 기본 구조와 타입

- [유닛 구조와 uses, interface, implementation](pascal-units.md)
- [변수 선언, 타입 추론과 수명](pascal-variables.md)
- [숫자 타입, 타입 변환과 나눗셈](pascal-numbers.md)
- [연산자 우선순위와 논리식](pascal-operators.md)
- [문자열 리터럴, 문자열 보간과 여러 줄 문자열](pascal-strings.md)
- [열거형과 집합 연산](pascal-sets.md)

## 조건과 반복

- [조건식, match와 반복 간격](pascal-choices.md)
- [반복문, Break와 Continue](pascal-loops.md)
- [값 없음, nil과 안전한 멤버 접근](pascal-missing.md)
- [타입 패턴, 멤버 패턴과 when 조건](pascal-patterns.md)

## 배열과 컬렉션

- [정적 배열, 동적 배열과 복사](pascal-arrays.md)
- [목록, 사전, 배열과 문자열 자르기](pascal-sequences.md)

## 함수와 매개변수

- [값 매개변수와 const, var, out](pascal-params.md)
- [오버로드, 기본값과 이름 있는 인수](pascal-overloads.md)
- [튜플, 이름 있는 인수와 람다](pascal-routines.md)

## 객체 지향 프로그래밍과 제네릭

- [레코드 복사, 객체 초기화와 자동 속성](pascal-records.md)
- [클래스 상속과 가상 메서드](pascal-classes.md)
- [인터페이스 구현과 참조 카운팅](pascal-interfaces.md)
- [제네릭 타입과 제네릭 함수](pascal-generics.md)

## 리소스 관리와 예외 처리

- [autofree와 defer로 자원 정리하기](pascal-cleanup.md)
- [예외 발생, 처리와 다시 전달하기](pascal-exceptions.md)
- [예외 필터와 호출 위치 기록하기](pascal-failures.md)

## 이터레이터와 동시성

- [yield로 필요한 행만 읽기](pascal-lazyrows.md)
- [async와 await로 작업 결과 받기](pascal-tasks.md)
- [병렬 반복과 공유 상태 보호하기](pascal-workers.md)
