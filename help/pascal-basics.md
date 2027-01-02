# 프로그램 구조와 첫 실행

**lumiPascal**은 lumiStudio에서 사용하는 확장 Pascal의 이름입니다. 소스는 MoonCompiler가 컴파일합니다. 새 콘솔 프로젝트에서 단가 1200과 수량 3을 받아 합계를 출력하면서 프로그램의 실행 순서를 살펴봅니다.

## 기존 문법과 비교

### 출력 인수 선언

**델파이 호환 문법**

```pascal
var Qty: Integer; … TryStrToInt(S, Qty)
```

**lumiPascal**

```pascal
TryStrToInt(S, var Qty)
```

결과가 필요한 자리에서 타입을 추론합니다. 성공한 분기에서만 Qty를 읽으세요.

### 문자열에 값 삽입

**델파이 호환 문법**

```pascal
'Total = ' + IntToStr(Sum)
```

**lumiPascal**

```pascal
$'Total = {Sum}'
```

표시 순서대로 식을 읽을 수 있습니다. 통화 형식은 따로 지정해야 합니다.

[전체 문법 비교](syntax-comparison.md)

## 실행할 코드

[콘솔 실습 준비](lumipascal.md)를 마친 뒤 프로그램 소스 전체를 다음 코드로 바꾸세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 91토큰**

```pascal
program Basics;
uses System.SysUtils;

function Amount(Price, Qty: Integer): Int64;
begin
  Result := Int64(Price) * Qty;
end;

var
  Price, Qty: Integer;
begin
  Price := 1200;
  if TryStrToInt('3', Qty) then
    WriteLn('Total = ', Amount(Price, Qty))
  else
    WriteLn('Invalid quantity');
end.
```

**lumiPascal · 86토큰**

```pascal
program Basics;
uses System.SysUtils;

function Amount(Price, Qty: Integer): Int64;
begin
  Result := Int64(Price) * Qty;
end;

begin
  var Price := 1200;
  if TryStrToInt('3', var Qty) then
    WriteLn($'Total = {Amount(Price, Qty)}')
  else
    WriteLn('Invalid quantity');
end.
```

**비교 포인트**　델파이에서는 Qty를 미리 선언합니다. lumiPascal에서는 변환하는 줄에서 Qty를 선언하고 계산식을 출력 문자열 안에 넣습니다.

**실행 결과**

```text
Total = 3600
```

## 소스 읽는 순서

1. **program**은 프로그램 이름을 정합니다. **uses**는 사용할 유닛을 가져옵니다. 여기서는 System.SysUtils의 TryStrToInt를 사용합니다.
2. **function**은 값을 돌려주는 루틴입니다. 매개변수 두 개는 Integer이고 반환값은 Int64입니다. 곱하기 전에 단가를 Int64로 바꿔 중간 결과도 64비트로 계산합니다.
3. 실행은 맨 아래 **begin**에서 시작합니다. 수량을 읽을 수 있을 때만 Amount가 호출됩니다. 함수 안에서 Result에 대입한 값이 호출 위치로 돌아갑니다.
4. **$'…'** 안의 중괄호는 식을 계산해 문자열에 삽입합니다. 마지막 **end.**의 마침표는 프로그램 끝을 뜻합니다.

## 한 줄씩 바꿔 보기

'3'을 'three'로 바꾸면 변환이 실패해 Invalid quantity가 출력됩니다. 숫자로 읽을 수 있다는 사실만 검사하므로 '-1'은 변환에 성공합니다. 실제 주문에서는 [수량 범위를 따로 검사](order-form.md)합니다.

**유닛과의 차이**도 알아두세요. 폼 유닛은 unit으로 시작하고 interface에 공개 선언을, implementation에 실제 처리 코드를 둡니다. 폼의 버튼을 두 번 클릭했을 때는 생성된 메서드 안에 필요한 문장만 넣습니다. 이 페이지의 program 전체를 그 자리에 붙여 넣으면 안 됩니다.

[lumiPascal 전체 목차](lumipascal.md)

## 콘솔의 계산을 폼에서 사용하기

[주문 계산기](order-form.md)에서는 WriteLn 대신 Label1.Caption에 결과를 넣습니다. 입력값을 읽고 곱하는 과정은 같습니다.

[![단가 1200과 수량 3을 입력하면 결과 라벨에 Total = 3600이 표시됩니다.](assets/order.png)](assets/order.png)

*단가 1200과 수량 3을 입력하면 결과 라벨에 Total = 3600이 표시됩니다.*
