# 코드 토큰 수와 실행 시간 비교

같은 결과를 내는 콘솔 예제 22쌍에서 lumiPascal 코드의 토큰 수가 **24.5% 적었습니다**. 반면 정수를 세 구간으로 분류하는 실험에서 `match`는 `case`보다 **약 27% 더 오래** 걸렸습니다. 두 수치는 서로 다른 질문에 대한 답입니다.

## AI가 생성할 코드의 토큰 수

| 예제 | 델파이 호환 | lumiPascal | 감소량 |
|---|---:|---:|---:|
| [프로그램 구조와 첫 실행](pascal-basics.md) | 91 | 86 | 5 |
| [변수 선언, 타입 추론과 수명](pascal-variables.md) | 100 | 88 | 12 |
| [조건식, match와 반복 간격](pascal-choices.md) | 134 | 94 | 40 |
| [값 없음, nil과 안전한 멤버 접근](pascal-missing.md) | 177 | 92 | 85 |
| [목록, 사전, 배열과 문자열 자르기](pascal-sequences.md) | 211 | 100 | 111 |
| [튜플, 이름 있는 인수와 람다](pascal-routines.md) | 127 | 94 | 33 |
| [레코드 복사, 객체 초기화와 자동 속성](pascal-records.md) | 105 | 90 | 15 |
| [autofree와 defer로 자원 정리하기](pascal-cleanup.md) | 91 | 66 | 25 |
| [예외 필터와 호출 위치 기록하기](pascal-failures.md) | 97 | 92 | 5 |
| [yield로 필요한 행만 읽기](pascal-lazyrows.md) | 148 | 87 | 61 |
| [async와 await로 작업 결과 받기](pascal-tasks.md) | 101 | 53 | 48 |
| [병렬 반복과 공유 상태 보호하기](pascal-workers.md) | 95 | 77 | 18 |
| [문자열 리터럴, 문자열 보간과 여러 줄 문자열](pascal-strings.md) | 71 | 61 | 10 |
| [반복문, Break와 Continue](pascal-loops.md) | 139 | 131 | 8 |
| [값 매개변수와 const, var, out](pascal-params.md) | 127 | 117 | 10 |
| [오버로드, 기본값과 이름 있는 인수](pascal-overloads.md) | 104 | 96 | 8 |
| [클래스 상속과 가상 메서드](pascal-classes.md) | 135 | 128 | 7 |
| [인터페이스 구현과 참조 카운팅](pascal-interfaces.md) | 134 | 127 | 7 |
| [타입 패턴, 멤버 패턴과 when 조건](pascal-patterns.md) | 198 | 144 | 54 |
| [정적 배열, 동적 배열과 복사](pascal-arrays.md) | 155 | 150 | 5 |
| [제네릭 타입과 제네릭 함수](pascal-generics.md) | 181 | 137 | 44 |
| [lumiPascal 종합 실습 • 주문과 배송비](language-guide.md) | 432 | 269 | 163 |
| **합계** | **3,153** | **2,379** | **774** |

코드가 짧아지는 정도는 작업에 따라 다릅니다. 배열 초기화 한 줄만 달라진 예제는 5토큰 차이입니다. 주문 실습에서는 배열 복사 루프, 금액 상태 플래그, 리소스 정리 코드가 함께 줄어 163토큰 차이가 납니다. 예제 제목을 선택하면 두 소스를 비교할 수 있습니다.

각 프로그램을 개별 문자열로 읽고 줄 바꿈을 LF로 통일한 뒤 양끝 공백을 제거했습니다. 설명과 마크다운 코드 블록 표시는 제외했습니다. 같은 소스를 Python에서 `len(tiktoken.get_encoding("o200k_base").encode(source.strip()))`로 계산할 수 있습니다. 모델과 토크나이저, 코드 스타일에 따라 달라집니다.

**비용 계산**　출력 100만 토큰의 단가가 P라면 이 코드만 한 번씩 생성하는 데 드는 출력 비용 차이는 `774 × P / 1,000,000`입니다. 프롬프트, 추론, 설명, 재시도, 캐시 등은 포함하지 않았습니다. 실제 청구액은 모델의 사용량 기록으로 확인하세요.

## case와 match 실행 시간

두 함수가 같은 정수 입력을 0~9, 10~19, 나머지로 분류하고 각각 1, 2, 3을 반환합니다. 문자열 생성과 콘솔 출력은 측정 구간에서 제외했습니다. 두 문법 모두 같은 MoonCompiler로 컴파일했습니다. 델파이 컴파일러와의 속도 비교가 아닙니다.

| 함수 | 500만 회 평균 | 반복 1회 평균 |
|---|---:|---:|
| ClassicBand · case | 12.11 ms | 2.422 ns |
| LumiBand · match | 15.36 ms | 3.073 ns |

- Windows x64, AMD Ryzen Threadripper PRO 5945WX, lumi 0.7.0, MoonCompiler 3.3.1, 기본 콘솔 프로젝트에서 `lumi run`으로 실행했습니다.
- 먼저 0부터 29까지 모든 입력에서 두 반환값을 비교합니다. 두 함수 모두 두 차례 예열한 후 실행 순서를 번갈아 바꾸며 20회씩 측정합니다. 함수당 총 1억 회입니다.
- 매회 합계는 9,999,990입니다. 두 합계가 다르면 중단합니다. 각 행은 회차, case 틱, match 틱, 합계 순입니다. 마지막에 타이머 주파수와 두 평균을 출력합니다.
- 평균은 전체 틱을 타이머 주파수와 총 반복 횟수로 나눈 값입니다. 루프, 나머지 연산, 합산 비용도 포함합니다. 이 결과를 다른 패턴, CPU, 컴파일러 버전의 성능으로 일반화할 수 없습니다.

## 직접 측정하기

[콘솔 프로젝트](lumipascal.md)에 아래 코드를 넣고 디버거 없이 실행하세요. 백그라운드 작업을 줄이고 같은 빌드 설정을 사용하세요. 구간을 변경할 때는 두 함수에 같은 조건을 적용하고 검사하는 입력 범위도 조정합니다.

```pascal
program CompareBands;
uses System.Diagnostics;

const
  Calls = 5000000;
  Rounds = 20;

function ClassicBand(N: Integer): Integer;
begin
  case N of
    0..9: Result := 1;
    10..19: Result := 2;
    else Result := 3;
  end;
end;

function LumiBand(N: Integer): Integer;
begin
  Result := match N of
    0..9: 1;
    10..19: 2;
    else 3;
end;

function Measure(UseLumi: Boolean; out Check: Integer): Int64;
var
  Watch: TStopwatch;
  I, Sum: Integer;
begin
  Sum := 0;
  Watch := TStopwatch.StartNew;
  if UseLumi then
    for I := 0 to Calls - 1 do
      Sum := Sum + LumiBand(I mod 30)
  else
    for I := 0 to Calls - 1 do
      Sum := Sum + ClassicBand(I mod 30);
  Watch.Stop;
  Check := Sum;
  Result := Watch.ElapsedTicks;
end;

var
  I, A, B: Integer;
  T1, T2, Total1, Total2: Int64;
begin
  for I := 0 to 29 do
    if ClassicBand(I) <> LumiBand(I) then Halt(1);
  Total1 := 0;
  Total2 := 0;
  for I := -1 to Rounds do
  begin
    if Odd(I) then
    begin
      T1 := Measure(False, A);
      T2 := Measure(True, B);
    end
    else
    begin
      T2 := Measure(True, B);
      T1 := Measure(False, A);
    end;
    if A <> B then Halt(2);
    if I > 0 then
    begin
      Inc(Total1, T1);
      Inc(Total2, T2);
      WriteLn(I, ' ', T1, ' ', T2, ' ', A);
    end;
  end;
  WriteLn('Hz ', TStopwatch.Frequency);
  WriteLn('case ns ', Total1 * 1.0E9 / TStopwatch.Frequency / Rounds / Calls:0:3);
  WriteLn('match ns ', Total2 * 1.0E9 / TStopwatch.Frequency / Rounds / Calls:0:3);
end.
```
