# 클래스 상속과 가상 메서드

기본 배송비는 500원이고 특급 배송에는 300원이 추가됩니다. 기본 클래스 타입의 변수로 특급 배송 객체를 참조할 때 어떤 메서드가 호출되는지 확인합니다.

## 선언과 호출

| 구문 | 의미 |
|---|---|
| `class(TDelivery)` | `TDelivery`의 멤버를 상속합니다. 자식 클래스에서 동작을 확장할 수 있습니다. |
| `virtual` | 실제 객체의 클래스에 따라 메서드 구현을 선택할 수 있게 합니다. |
| `override` | 부모 클래스의 가상 메서드를 같은 시그니처로 재정의합니다. |
| `inherited Fee` | 부모 클래스의 `Fee` 구현을 호출합니다. 현재 메서드를 재귀 호출하지 않습니다. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)의 프로그램 소스를 다음 코드로 교체하세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 135토큰**

```pascal
program Shipping;
type
  TDelivery = class
  public
    function Fee: Integer; virtual;
  end;
  TExpress = class(TDelivery)
  public
    function Fee: Integer; override;
  end;

function TDelivery.Fee: Integer;
begin
  Result := 500;
end;

function TExpress.Fee: Integer;
begin
  Result := inherited Fee + 300;
end;

var
  Service: TDelivery;
begin
  Service := TExpress.Create;
  try
    WriteLn(Service.Fee);
    WriteLn(Ord(Service is TExpress));
  finally
    Service.Free;
  end;
end.
```

**lumiPascal · 128토큰**

```pascal
program Shipping;
type
  TDelivery = class
  public
    function Fee: Integer; virtual;
  end;
  TExpress = class(TDelivery)
  public
    function Fee: Integer; override;
  end;

function TDelivery.Fee: Integer => 500;

function TExpress.Fee: Integer;
begin
  Result := inherited Fee + 300;
end;

var
  Service: TDelivery;
begin
  Service := TExpress.Create;
  try
    WriteLn(Service.Fee);
    WriteLn(Ord(Service is TExpress));
  finally
    Service.Free;
  end;
end.
```

**비교 포인트**　기본 배송비 함수의 본문만 한 줄로 줄였습니다. virtual과 override의 동작은 같으며 특급 배송의 계산 과정은 그대로입니다.

**실행 결과**

```text
800
1
```

## 변수 타입과 실제 객체

`Service`의 선언 타입은 `TDelivery`지만 `TExpress.Create`로 만든 객체를 참조합니다. `Service.Fee`는 `TExpress.Fee`를 실행합니다. `inherited Fee`의 결과 500에 300을 더해 800이 됩니다.

생성자를 `TDelivery.Create`로 바꾸면 500과 0이 출력됩니다. `is`는 타입이 호환되는지 검사합니다. 자식 클래스에만 있는 멤버를 사용하려면 먼저 타입을 확인하세요. 일반적인 가상 메서드 호출에는 타입 변환이 필요 없습니다.

생성에 성공한 뒤 `try` 블록에 들어갑니다. `Service.Free`는 `finally`에서 한 번 호출합니다. 다른 변수에 `Service`를 대입해도 새 객체가 생성되지 않으므로 양쪽에서 각각 해제하면 안 됩니다.

**관련 문서**　[인터페이스 구현과 참조 카운팅](pascal-interfaces.md) · [lumiPascal 전체 목차](lumipascal.md)
