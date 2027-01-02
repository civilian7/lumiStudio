# 오버로드, 기본값과 이름 있는 인수

상품 번호와 상품명에 같은 함수 이름을 사용합니다. 컴파일러가 어떤 함수를 선택하는지 인수의 타입과 개수로 확인합니다.

## 호출별 시그니처

| 구문 | 의미 |
|---|---|
| `LabelOf(7)` | 정수 인수 하나를 받는 첫 번째 함수를 호출합니다. |
| `LabelOf('Pen')` | 문자열을 받는 두 번째 함수를 호출합니다. `Qty`는 기본값 1입니다. |
| `LabelOf('Pen', 3)` | 두 번째 인수는 선언 순서에 따라 `Qty`에 전달됩니다. |
| `LabelOf('Pen', Qty := 3)` | 수량의 의미를 호출 지점에 표시합니다. 인수 이름은 함수 선언과 일치해야 합니다. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)의 프로그램 소스를 다음 코드로 교체하세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 104토큰**

```pascal
program Labels;
uses System.SysUtils;
function LabelOf(N: Integer): string; overload;
begin
  Result := 'ID ' + IntToStr(N);
end;

function LabelOf(const S: string; Qty: Integer = 1): string; overload;
begin
  Result := S + ' x ' + IntToStr(Qty);
end;

begin
  WriteLn(LabelOf(7));
  WriteLn(LabelOf('Pen'));
  WriteLn(LabelOf('Pen', 3));
end.
```

**lumiPascal · 96토큰**

```pascal
program Labels;
function LabelOf(N: Integer): string; overload;
begin
  Result := $'ID {N}';
end;

function LabelOf(const S: string; Qty: Integer = 1): string; overload;
begin
  Result := $'{S} x {Qty}';
end;

begin
  WriteLn(LabelOf(7));
  WriteLn(LabelOf('Pen'));
  WriteLn(LabelOf('Pen', Qty := 3));
end.
```

**비교 포인트**　문자열을 연결하면서 정수를 직접 변환하는 대신 문자열에 값을 삽입합니다. Qty라는 이름은 마지막 인수 3의 의미를 드러냅니다. 오버로드 선택은 같습니다.

**실행 결과**

```text
ID 7
Pen x 1
Pen x 3
```

## 함수 선택이 모호할 때

`overload`는 이름이 같은 여러 시그니처를 선언합니다. 반환 타입만 바꿔서는 호출을 구분할 수 없습니다. 정수 7과 문자열 `'007'`을 각각 넘기면 ID 7과 007 x 1로 출력됩니다.

기존 위치 인수는 짧지만 숫자가 여러 개면 각 숫자의 의미를 알기 어렵습니다. 이름 있는 인수는 단가와 수량을 구분하는 데 유용합니다. 공개 함수의 매개변수 이름을 바꾸면 그 이름을 사용한 코드도 수정해야 합니다.

문자열 하나만 받는 오버로드를 추가하기 전에 기본값을 생략한 호출과 겹치는지 확인하세요. 타입 추론이 모호하면 명시적으로 변환하거나 기능을 구분하는 이름을 사용합니다.

**관련 문서**　[제네릭 타입과 제네릭 함수](pascal-generics.md) · [lumiPascal 전체 목차](lumipascal.md)
