# 튜플, 이름 있는 인수와 람다

단가와 수량을 한 번에 받아 총액을 구하고 100을 할인합니다. 같은 화살표가 함수 구현과 변수에 넣을 동작에서 어떻게 쓰이는지 비교합니다.

## 기존 문법과 비교

### 값 두 개 반환

**델파이 호환 문법**

```pascal
ReadPair(P, N);
```

**lumiPascal**

```pascal
var (P, N) := Split;
```

두 out 인수를 받던 루틴을 튜플 반환 함수로 바꾸면 결과를 묶어 전달할 수 있습니다. 위치 순서는 지켜야 합니다.

### 이름 있는 인수

**델파이 호환 문법**

```pascal
Total(P, N)
```

**lumiPascal**

```pascal
Total(Qty := N, Price := P)
```

타입이 같은 단가와 수량을 바꿔 넣는 실수를 검토하기 쉽습니다.

### 한 줄 함수

**델파이 호환 문법**

```pascal
function Twice(X: Integer): Integer; begin Result := X * 2; end;
```

**lumiPascal**

```pascal
function Twice(X: Integer): Integer => X * 2;
```

계산식이 선언 바로 옆에 옵니다. 검증과 예외 처리가 길면 일반 본문을 씁니다.

### 익명 함수

**델파이 호환 문법**

```pascal
function(X: Integer): Integer begin Result := X - 100; end
```

**lumiPascal**

```pascal
X => X - 100
```

대상 함수 타입이 이미 정해져 있으면 인수와 결과 타입을 반복하지 않습니다.

[전체 문법 비교](syntax-comparison.md)

## 실행할 코드

[콘솔 실습 준비](lumipascal.md)를 마친 뒤 프로그램 소스 전체를 다음 코드로 바꾸세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 127토큰**

```pascal
program Routines;
type
  TAdjust = reference to function(X: Integer): Integer;

procedure Split(out Price, Qty: Integer);
begin
  Price := 1200;
  Qty := 3;
end;

function Total(Price, Qty: Integer): Integer;
begin
  Result := Price * Qty;
end;

var
  P, N: Integer;
  Discount: TAdjust;
begin
  Split(P, N);
  Discount := function(X: Integer): Integer
    begin
      Result := X - 100;
    end;
  WriteLn(Discount(Total(P, N)));
end.
```

**lumiPascal · 94토큰**

```pascal
program Routines;
type
  TAdjust = reference to function(X: Integer): Integer;

function Split: (Integer, Integer) => (1200, 3);
function Total(Price, Qty: Integer): Integer => Price * Qty;

begin
  var (P, N) := Split;
  var Discount: TAdjust := X => X - 100;
  WriteLn(Discount(Total(Qty := N, Price := P)));
end.
```

**비교 포인트**　두 out 매개변수는 튜플 반환값으로 바뀝니다. 이름 있는 인수는 정수 두 개의 역할을 보여 주고 람다는 이미 선언한 함수 타입을 반복하지 않습니다.

**실행 결과**

```text
3500
```

## 값과 동작 전달하기

1. Split이 두 정수를 튜플로 반환합니다. `var (P, N)`은 첫 값을 P에, 둘째 값을 N에 받습니다. 사용하지 않는 자리는 `_`로 버릴 수 있습니다.
2. Total은 한 줄 함수입니다. `=> Price * Qty`가 `begin Result := Price * Qty; end;`에 해당합니다. 클래스 선언부에는 메서드 시그니처를 쓰고 구현부에 화살표를 둡니다.
3. `Qty := N`에서 Qty는 선언에 있는 매개변수이고 N은 호출하는 곳의 변수입니다. 제네릭 루틴에 이름 있는 인수를 쓰면 타입도 명시하세요.
4. TAdjust는 정수 하나를 받아 정수를 반환하는 동작의 타입입니다. Discount에 람다를 넣고 계산한 3600을 전달하면 3500이 됩니다.

**직접 바꿔 보기**. 할인을 10%로 바꾸려면 람다 본문을 `X - X div 10`으로 바꿉니다. 결과는 3240입니다. 정수 나눗셈의 나머지는 버려집니다.

폼에서는 `Button.OnClick := Sender => SaveOrder;`처럼 나중에 호출할 동작을 등록합니다. 여러 문장을 실행하려면 `() => { SaveOrder; Close; }`처럼 묶습니다. 일반 위치의 중괄호는 주석입니다.

[lumiPascal 전체 목차](lumipascal.md)
