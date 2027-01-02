# 유닛 구조와 uses, interface, implementation

주문 금액 계산을 Pricing 유닛으로 분리합니다. 호출하는 프로그램은 할인 기준을 몰라도 단가와 수량으로 결제 금액을 구할 수 있습니다.

## 유닛의 공개 범위

| 구문 | 의미 |
|---|---|
| `unit Pricing;` | 유닛 이름입니다. 파일 이름도 Pricing.pas로 지정합니다. |
| `interface` | 다른 유닛에서 사용할 타입, 상수, 함수 시그니처를 선언합니다. |
| `implementation` | 함수 본문과 내부 선언을 둡니다. 여기서 선언한 `Discount`는 외부에 공개되지 않습니다. |
| `uses Pricing;` | 공개된 이름을 현재 스코프에서 사용할 수 있습니다. 이름이 겹치면 `Pricing.NetPrice`로 지정합니다. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)를 만들고 프로젝트 소스와 같은 폴더에 `Pricing.pas`를 저장하세요.

```pascal
unit Pricing;

interface
function NetPrice(Price, Qty: Integer): Integer;

implementation
const Discount = 100;

function NetPrice(Price, Qty: Integer): Integer;
begin
  Result := Price * Qty;
  if Qty >= 3 then
    Result := Result - Discount;
end;

end.
```

프로젝트 소스를 다음 코드로 교체하세요.

```pascal
program Checkout;
uses Pricing;
begin
  WriteLn(NetPrice(1200, 3));
  WriteLn(NetPrice(1200, 2));
end.
```

**실행 결과**

```text
3500
2400
```

## 할인 정책 변경하기

첫 호출은 1200 × 3에서 100을 한 번 뺍니다. 두 번째 호출은 수량이 2이므로 할인하지 않습니다. `Discount`를 200으로 바꾸면 첫 줄만 3400으로 바뀝니다. 프로그램의 호출 코드는 그대로입니다.

공개 함수의 매개변수에 다른 유닛의 타입이 필요하면 `interface`의 `uses`에 추가합니다. 구현부에서만 쓰는 유닛은 `implementation`의 `uses`에 둡니다. 두 유닛의 `interface`가 서로를 참조하면 공통 타입을 별도 유닛으로 분리하세요.

유닛을 찾지 못하면 파일 이름과 프로젝트 검색 경로를 확인하세요. 선언과 구현의 매개변수 타입, 순서, 반환 타입도 일치해야 합니다. 유닛은 `end.`로 끝나고 프로그램의 실행문은 마지막 `begin`과 `end`. 사이에 둡니다.

**관련 문서**　[값 매개변수와 const, var, out](pascal-params.md) · [lumiPascal 전체 목차](lumipascal.md)
