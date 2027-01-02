# 병렬 반복과 공유 상태 보호하기

네 수의 제곱을 두 작업 스레드로 계산합니다. 각 반복은 자기 칸에만 쓰고, 모든 계산이 끝난 뒤 한 곳에서 더합니다.

## 기존 문법과 비교

### 독립 작업 분배

**델파이 호환 문법**

```pascal
TParallel.&For(1, 4, procedure(I: Integer) begin Slots[I] := I * I; end);
```

**lumiPascal**

```pascal
for parallel (2) var I := 1 to 4 do Slots[I] := I * I;
```

독립된 계산을 나눠 실행합니다. 순서는 보장되지 않으며 작은 반복은 일반 반복이 더 빠를 수 있습니다.

### 잠금 범위

**델파이 호환 문법**

```pascal
EnterCriticalSection(CS); try Inc(N); finally LeaveCriticalSection(CS); end;
```

**lumiPascal**

```pascal
lock(CS) do Inc(N);
```

초기화된 임계 구역의 진입과 해제를 짝지어 누락을 방지합니다. CS 자체의 초기화와 종료는 여전히 필요합니다.

[전체 문법 비교](syntax-comparison.md)

## 실행할 코드

[콘솔 실습 준비](lumipascal.md)를 마친 뒤 프로그램 소스 전체를 다음 코드로 바꾸세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 95토큰**

```pascal
program Workers;
uses System.Threading;
var
  Slots: array[1..4] of Integer;
  Sum, I: Integer;
begin
  TParallel.&For(1, 4,
    procedure(Index: Integer)
    begin
      Slots[Index] := Index * Index;
    end);
  Sum := 0;
  for I := 1 to 4 do
    Sum := Sum + Slots[I];
  WriteLn(Sum);
end.
```

**lumiPascal · 77토큰**

```pascal
program Workers;
var
  Slots: array[1..4] of Integer;
begin
  for parallel (2) var I := 1 to 4 do
    Slots[I] := I * I;
  var Sum := 0;
  for var I := 1 to 4 do
    Sum += Slots[I];
  WriteLn(Sum);
end.
```

**비교 포인트**　TParallel.For에 익명 프로시저를 전달하는 대신 반복문에 병렬 실행과 동시 작업 수를 표시합니다. 두 코드의 스케줄링은 다를 수 있습니다. 네 번의 계산은 성능 측정용이 아닙니다.

**실행 결과**

```text
30
```

## 결과가 일정한 이유

실행 순서는 정해져 있지 않습니다. 각 반복의 I는 작업자마다 따로 관리되며 Slots의 서로 다른 칸을 가리킵니다. 병렬 반복이 끝난 뒤에야 다음 문장으로 넘어가므로 순서대로 1, 4, 9, 16을 읽을 수 있습니다. 합은 30입니다.

공유 변수에 `Sum += I * I`를 동시에 실행하면 두 작업자가 같은 이전 값을 읽을 수 있습니다. 예제처럼 결과를 분리하거나 전역 변수나 클래스 변수에 대한 공유 갱신을 `lock(Sum) do Sum += I * I;`로 감싸고 같은 값을 다루는 코드가 같은 잠금을 사용하게 하세요. 위 코드의 Sum처럼 지역 변수에는 이 자동 잠금 형식을 쓸 수 없습니다.

## 병렬화를 피할 때

앞 행을 계산해야 다음 행을 계산할 수 있거나 출력 순서가 중요하다면 일반 반복이 단순합니다. 이 예제처럼 작업량이 작으면 스레드 비용이 더 클 수 있습니다. 실제 데이터로 시간을 비교하고, 결과가 같은지도 먼저 검사하세요. Unix 계열의 독립 프로그램은 스레드 드라이버 구성이 필요합니다.

[lumiPascal 전체 목차](lumipascal.md)
