# 값 없음, nil과 안전한 멤버 접근

주문이 없을 때는 기본 배송비를 쓰고, 배송비가 0으로 확정된 주문은 무료로 유지합니다.

## 기존 문법과 비교

### 값과 상태 보관

**델파이 호환 문법**

```pascal
Fee: Integer; HasFee: Boolean;
```

**lumiPascal**

```pascal
Fee: Integer?;
```

금액과 존재 여부를 한 변수에 담아 0원과 미정을 구별합니다.

### 객체 확인

**델파이 호환 문법**

```pascal
if Order = nil then N := 500 else N := Order.Fee;
```

**lumiPascal**

```pascal
N := Order?.Fee ?? 500;
```

객체를 반복해서 적지 않고 접근이 중단될 때의 값을 지정합니다. Fee가 0이면 0입니다.

### 기본값 읽기

**델파이 호환 문법**

```pascal
if HasFee then N := Fee else N := 500;
```

**lumiPascal**

```pascal
N := Fee ?? 500;
```

원래 변수를 바꾸지 않고 필요할 때만 대체값을 계산합니다.

### 미정일 때 저장

**델파이 호환 문법**

```pascal
if not HasFee then begin Fee := 500; HasFee := True; end;
```

**lumiPascal**

```pascal
Fee ??= 500;
```

값과 상태를 함께 갱신합니다. 이미 정해진 값은 유지합니다.

[전체 문법 비교](syntax-comparison.md)

## 실행할 코드

[콘솔 실습 준비](lumipascal.md)를 마친 뒤 프로그램 소스 전체를 다음 코드로 바꾸세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 177토큰**

```pascal
program Missing;
type
  TOrder = class
  private
    FFee: Integer;
  public
    property Fee: Integer read FFee write FFee;
  end;
var
  Order: TOrder;
  Cost: Integer;
  HasCost: Boolean;
begin
  Order := nil;
  HasCost := Assigned(Order);
  if HasCost then Cost := Order.Fee;
  if HasCost then WriteLn(Cost) else WriteLn(500);

  Order := TOrder.Create;
  try
    Order.Fee := 0;
    HasCost := Assigned(Order);
    if HasCost then Cost := Order.Fee;
    if not HasCost then
    begin
      Cost := 500;
      HasCost := True;
    end;
    WriteLn(Cost);
  finally
    Order.Free;
  end;
end.
```

**lumiPascal · 92토큰**

```pascal
program Missing;
type
  TOrder = class
    property Fee: Integer;
  end;

begin
  var Order: TOrder := nil;
  var Cost: Integer? := Order?.Fee;
  WriteLn(Cost ?? 500);
  var FreeOrder := autofree TOrder.Create with (Fee := 0);
  Cost := FreeOrder?.Fee;
  Cost ??= 500;
  WriteLn(Cost.Value);
end.
```

**비교 포인트**　HasCost와 Cost를 따로 갱신하면 둘이 어긋날 수 있습니다. Integer?는 값의 유무와 금액을 함께 관리하므로 무료인 0을 기본값 500으로 바꾸지 않습니다.

**실행 결과**

```text
500
0
```

## 물음표를 읽는 네 가지 방법

| 표기 | 이 코드에서 하는 일 |
|---|---|
| `Integer?` | 정수 또는 값 없음 상태를 보관합니다. |
| `Order?.Fee` | Order가 nil이면 멤버 접근을 생략합니다. |
| `Cost ?? 500` | 값이 없을 때만 500을 계산 결과로 씁니다. Cost는 바뀌지 않습니다. |
| `Cost ??= 500` | 값이 없을 때만 500을 저장합니다. |

**결과를 받을 타입에 주의하세요.** 첫 대입의 Cost는 Integer?이므로 접근이 중단됐다는 사실을 보존합니다. 일반 Integer로 받으면 0이 되어 무료와 구분할 수 없습니다. 즉시 기본값을 적용하려면 `Order?.Fee ?? 500`으로 씁니다.

클래스 변수 자체는 nil을 표현할 수 있어 TOrder?를 붙일 필요가 없고 이 표기는 허용되지 않습니다. 여러 객체를 거칠 때는 `Order?.Customer?.Name`처럼 끊길 수 있는 곳마다 표시합니다. 이름이 빈 문자열인 경우와 고객이 없는 경우도 구별됩니다.

마지막 Value는 앞에서 ??=로 값이 있음을 보장한 뒤 읽습니다. 값의 존재가 확실하지 않을 때는 HasValue를 먼저 검사하세요.

[lumiPascal 전체 목차](lumipascal.md)
