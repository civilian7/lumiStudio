# 변수 선언, 타입 추론과 수명

값을 어디에서 읽을 수 있는지와 그 값이 언제까지 남는지는 별개입니다. 아래에서는 두 값을 교환한 뒤 번호를 발급하는 함수를 두 번 호출합니다.

## 기존 문법과 비교

### 타입 추론

**델파이 호환 문법**

```pascal
var Price: Integer;
```

**lumiPascal**

```pascal
var Price := 1200;
```

선언과 초기화를 한곳에 둡니다. 저장 폭이 중요하면 Int64처럼 명시하세요.

### 같은 타입 유지

**델파이 호환 문법**

```pascal
B: Integer;
```

**lumiPascal**

```pascal
B: Type(A);
```

A의 타입을 바꿔도 B가 따라갑니다. 값은 복사하지 않습니다.

### 이름 얻기

**델파이 호환 문법**

```pascal
'Price'
```

**lumiPascal**

```pascal
NameOf(Price)
```

이름을 잘못 적으면 컴파일 단계에서 찾을 수 있습니다. 사용자에게 보여 줄 번역 문구는 별도로 둡니다.

### 값 교환

**델파이 호환 문법**

```pascal
Tmp := A; A := B; B := Tmp;
```

**lumiPascal**

```pascal
SwapValues(A, B);
```

임시 변수와 대입 순서 실수를 줄입니다. 두 변수의 타입은 같아야 합니다.

### 호출 간 값 유지

**델파이 호환 문법**

```pascal
var Ticket: Integer = 100;
```

**lumiPascal**

```pascal
static Ticket := 100;
```

호출 사이에 값을 유지하면서 접근 범위를 루틴으로 좁힙니다. 스레드 간에는 공유됩니다.

### 스레드별 상태

**델파이 호환 문법**

```pascal
threadvar Ticket: Integer;
```

**lumiPascal**

```pascal
threadstatic Ticket := 0;
```

스레드별 값을 사용하는 루틴 안에 선언합니다. 전체 스레드에서 고유한 번호를 만들지는 않습니다.

[전체 문법 비교](syntax-comparison.md)

## 실행할 코드

[콘솔 실습 준비](lumipascal.md)를 마친 뒤 프로그램 소스 전체를 다음 코드로 바꾸세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 100토큰**

```pascal
program Variables;
var
  Ticket: Integer = 100;
  A, B, Temp: Integer;

function NextTicket: Integer;
begin
  Inc(Ticket);
  Result := Ticket;
end;

begin
  A := 7;
  B := 3;
  Temp := A;
  A := B;
  B := Temp;
  WriteLn('A=', A, ' B=', B);
  WriteLn(NextTicket);
  WriteLn(NextTicket);
end.
```

**lumiPascal · 88토큰**

```pascal
program Variables;
function NextTicket: Integer;
begin
  static Ticket := 100;
  Inc(Ticket);
  Result := Ticket;
end;

begin
  var A := 7;
  var B: Type(A) := 3;
  SwapValues(A, B);
  WriteLn(NameOf(A), '=', A, ' B=', B);
  WriteLn(NextTicket);
  WriteLn(NextTicket);
end.
```

**비교 포인트**　Ticket을 전역에서 함수 내부로 옮겨 다른 루틴이 변경할 수 없게 합니다. SwapValues는 임시 변수를 없애고 NameOf는 식별자 변경을 컴파일 단계에서 확인합니다.

**실행 결과**

```text
A=3 B=7
101
102
```

## 선언과 대입

| 표기 | 의미 |
|---|---|
| `var A := 7;` | 이 블록에서 새 변수를 만들고 초깃값으로 타입을 추론합니다. |
| `A := 8;` | 이미 선언한 변수의 값을 바꿉니다. |
| `var B: Type(A) := 3;` | A의 정적 타입을 가져옵니다. A의 값은 복사하지 않습니다. |
| `NameOf(A)` | 선언 이름을 문자열로 얻습니다. 선언을 찾지 못하면 컴파일에 실패합니다. |
| `SwapValues(A, B)` | 같은 타입의 두 변수 값을 맞바꿉니다. |

여러 변수가 같은 타입이어도 각각에 넣을 값은 명확하게 정하세요. 정수의 폭이 결과에 영향을 주는 금액 계산에는 Int64처럼 타입을 직접 적습니다. lumi 플랫폼 설정에서 실수 리터럴 1.0은 Double로 취급합니다.

## 호출이 끝난 뒤의 값

NextTicket 안의 **static** 변수는 함수 밖에서 보이지 않지만 다음 호출에도 남습니다. static을 var로 바꾸면 매번 100에서 출발해 101이 두 번 나옵니다. 여러 스레드가 동일한 static을 변경한다면 동기화가 필요합니다.

스레드마다 독립적인 카운터가 필요하면 `threadstatic Ticket := 100;`을 사용합니다. 스레드마다 같은 번호를 만들 수 있으므로 전체 주문 번호 발급에는 적합하지 않습니다. [병렬 반복과 공유 상태](pascal-workers.md)를 함께 보세요.

[lumiPascal 전체 목차](lumipascal.md)
