# 인터페이스 구현과 참조 카운팅

청구서 출력 함수는 수량에 따른 금액만 필요합니다. 가격 정책을 인터페이스로 선언하면 계산 방식을 바꿔도 출력 함수를 수정할 필요가 없습니다.

## 선언 읽기

| 구문 | 의미 |
|---|---|
| `IPricing = interface` | 호출할 수 있는 메서드와 시그니처를 정의합니다. 유닛의 공개 영역을 표시하는 `interface`와 구분하세요. |
| `class(TInterfacedObject, IPricing)` | 앞은 부모 클래스, 뒤는 구현할 인터페이스입니다. |
| `const Price: IPricing` | 구체적인 클래스에 의존하지 않고 인터페이스를 통해 호출합니다. |
| `Rate := nil` | 이 변수에 저장한 인터페이스 참조를 해제합니다. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)의 프로그램 소스를 다음 코드로 교체하세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 134토큰**

```pascal
program Payment;
type
  IPricing = interface
    function Total(Qty: Integer): Integer;
  end;
  TStandard = class(TInterfacedObject, IPricing)
  public
    function Total(Qty: Integer): Integer;
  end;

function TStandard.Total(Qty: Integer): Integer;
begin
  Result := Qty * 1200;
end;

procedure PrintBill(const Price: IPricing);
begin
  WriteLn(Price.Total(3));
end;

var
  Rate: IPricing;
begin
  Rate := TStandard.Create;
  PrintBill(Rate);
  Rate := nil;
end.
```

**lumiPascal · 127토큰**

```pascal
program Payment;
type
  IPricing = interface
    function Total(Qty: Integer): Integer;
  end;
  TStandard = class(TInterfacedObject, IPricing)
  public
    function Total(Qty: Integer): Integer;
  end;

function TStandard.Total(Qty: Integer): Integer => Qty * 1200;

procedure PrintBill(const Price: IPricing);
begin
  WriteLn(Price.Total(3));
end;

var
  Rate: IPricing;
begin
  Rate := TStandard.Create;
  PrintBill(Rate);
  Rate := nil;
end.
```

**비교 포인트**　Total의 계산식을 시그니처 옆에 표시합니다. 인터페이스 선언과 참조 카운팅 방식은 달라지지 않습니다.

**실행 결과**

```text
3600
```

## 마지막 참조가 사라지는 시점

`Rate`에 `TStandard` 객체의 인터페이스를 대입합니다. `PrintBill`은 `Total(3)`을 호출해 3600을 출력합니다. 단가를 1500으로 변경하면 `PrintBill`을 수정하지 않아도 4500이 출력됩니다.

이 예제의 `TInterfacedObject`는 참조 카운팅을 사용합니다. 다른 `IPricing` 변수에 `Rate`를 복사하면 `Rate`를 `nil`로 바꿔도 다른 참조가 남아 있는 동안 객체가 유지됩니다. 직접 `Free`를 호출하지 마세요.

모든 인터페이스 구현이 같은 수명 정책을 따르지는 않습니다. 두 객체가 서로에 대한 인터페이스 참조를 유지하면 참조 카운트가 0이 되지 않을 수 있습니다. 종료 시 어느 쪽에서 연결을 해제할지 정하세요.

**관련 문서**　[autofree와 defer로 자원 정리하기](pascal-cleanup.md) · [lumiPascal 전체 목차](lumipascal.md)
