# 값 매개변수와 const, var, out

재고 예약 함수에서 성공 여부는 반환값으로, 남은 수량은 `out` 매개변수로 전달합니다. 호출한 쪽의 재고를 수정하려면 `var`가 필요합니다.

## 매개변수 전달 방식

| 구문 | 의미 |
|---|---|
| `Qty: Integer` | 값을 전달합니다. 함수에서 `Qty`를 변경해도 호출한 쪽의 정수는 바뀌지 않습니다. |
| `const Qty: Integer` | 함수 안에서 `Qty`에 대입할 수 없습니다. 객체를 전달하면 객체의 내부 상태까지 보호되지는 않습니다. |
| `var Stock: Integer` | 호출한 쪽의 변수를 읽고 수정합니다. 상수나 계산식은 전달할 수 없습니다. |
| `out Remaining: Integer` | 호출 전 값에 의존하지 않습니다. 정상적으로 반환하는 모든 경로에서 결과를 대입하세요. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)의 프로그램 소스를 다음 코드로 교체하세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 127토큰**

```pascal
program Inventory;
function Reserve(var Stock: Integer; const Qty: Integer;
  out Remaining: Integer): Boolean;
begin
  Result := (Qty > 0) and (Qty <= Stock);
  if Result then Stock := Stock - Qty;
  Remaining := Stock;
end;

var
  Count, Left, Rest: Integer;
begin
  Count := 5;
  if Reserve(Count, 3, Left) then
    WriteLn('OK ', Left);
  if not Reserve(Count, 4, Rest) then
    WriteLn('NO ', Rest);
  WriteLn(Count);
end.
```

**lumiPascal · 117토큰**

```pascal
program Inventory;
function Reserve(var Stock: Integer; const Qty: Integer;
  out Remaining: Integer): Boolean;
begin
  Result := (Qty > 0) and (Qty <= Stock);
  if Result then Stock -= Qty;
  Remaining := Stock;
end;

begin
  var Count := 5;
  if Reserve(Count, 3, var Left) then
    WriteLn('OK ', Left);
  if not Reserve(Count, 4, var Rest) then
    WriteLn('NO ', Rest);
  WriteLn(Count);
end.
```

**비교 포인트**　델파이 버전은 출력 변수 두 개를 먼저 선언합니다. 호출 위치의 var는 out 매개변수에서 타입을 추론하므로 선언과 사용을 함께 볼 수 있습니다.

**실행 결과**

```text
OK 2
NO 2
2
```

## 두 가지 var 구분하기

함수 선언의 `var Stock`은 전달 방식을 지정합니다. 호출문의 `var Left`는 그 자리에서 결과 변수를 선언합니다. 기존 Pascal에서는 `Left: Integer`를 먼저 선언하고 `Reserve(Count, 3, Left)`를 호출합니다. 인라인 선언은 타입을 반복하지 않아도 됩니다.

첫 호출은 5개 중 3개를 예약해 `Count`가 2가 됩니다. 다음 요청은 4개라서 실패합니다. 이 함수는 실패해도 `Remaining`을 설정하므로 `Rest`를 출력할 수 있습니다. 다른 함수는 실패 시 출력값을 보장하는지 확인하세요.

`Stock`에서 `var`를 제거하면 첫 호출이 수정하는 것은 복사본입니다. 두 번째 호출도 재고 5개로 시작합니다. 마지막 출력이 5로 바뀌는 이유를 확인해 보세요.

**관련 문서**　[튜플, 이름 있는 인수와 람다](pascal-routines.md) · [lumiPascal 전체 목차](lumipascal.md)
