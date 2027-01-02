# 제네릭 타입과 제네릭 함수

정수 배열과 문자열 배열에서 첫 번째 값을 가져옵니다. 배열이 비어 있으면 호출할 때 지정한 기본값을 반환합니다. 타입별로 함수를 복사할 필요가 없습니다.

## 타입 매개변수의 역할

| 구문 | 의미 |
|---|---|
| `TBox<T>` | `T`를 타입 매개변수로 선언합니다. Value 필드의 타입은 사용할 때 결정됩니다. |
| `TBox<Integer>` | Value에 `Integer`를 저장하는 구체적인 레코드 타입입니다. |
| `First<T>` | 배열의 원소 타입, 기본값 타입, 반환 타입에 같은 `T`를 사용합니다. |
| `First<string>(Names, 'unknown')` | 문자열 배열과 문자열 기본값을 전달하고 문자열을 반환합니다. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)의 프로그램 소스를 다음 코드로 교체하세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 181토큰**

```pascal
program Containers;
type
  TBox<T> = record
    Value: T;
  end;

type
  TLookup = class
    class function First<T>(const A: TArray<T>; Fallback: T): T; static;
  end;

class function TLookup.First<T>(const A: TArray<T>; Fallback: T): T;
begin
  if Length(A) = 0 then
    Result := Fallback
  else
    Result := A[0];
end;

var
  Box: TBox<Integer>;
  Ids: TArray<Integer>;
  Names: TArray<string>;
begin
  Ids := TArray<Integer>.Create(42, 55);
  Box.Value := TLookup.First<Integer>(Ids, -1);
  WriteLn(Box.Value);
  WriteLn(TLookup.First<string>(Names, 'unknown'));
end.
```

**lumiPascal · 137토큰**

```pascal
program Containers;
type
  TBox<T> = record
    Value: T;
  end;

function First<T>(const A: TArray<T>; Fallback: T): T;
begin
  if Length(A) = 0 then
    Result := Fallback
  else
    Result := A[0];
end;

var
  Box: TBox<Integer>;
  Ids: TArray<Integer>;
  Names: TArray<string>;
begin
  Ids := [42, 55];
  Box.Value := First<Integer>(Ids, -1);
  WriteLn(Box.Value);
  WriteLn(First<string>(Names, 'unknown'));
end.
```

**비교 포인트**　델파이에서는 제네릭 메서드를 클래스에 선언합니다. 독립 제네릭 함수는 메서드를 담기 위한 클래스 없이 호출할 수 있습니다.

**실행 결과**

```text
42
unknown
```

## 빈 배열을 처리하는 이유

Ids에는 두 값이 있어 첫 번째 원소 42가 반환됩니다. `Names`는 초기화되지 않은 전역 동적 배열이므로 길이는 0입니다. 첫 원소를 읽기 전에 길이를 검사해 `unknown`을 반환합니다.

마지막 호출 전에 `Names := ['Mina'];`를 추가하면 두 번째 줄에 Mina가 표시됩니다. `First<Integer>`의 기본값을 문자열로 바꾸면 타입이 맞지 않습니다. 이때 반환 변수보다 먼저 `T`가 무엇으로 지정됐는지 확인하세요.

제약 조건이 없는 `T`에 특정 클래스의 메서드가 있다고 가정하면 안 됩니다. 이 함수는 길이 검사, 인덱스 접근, 대입만 사용합니다. 이름 있는 인수를 사용할 때는 `First<Integer>(Ids, Fallback := -1)`처럼 타입을 명시하세요.

**관련 문서**　[정적 배열, 동적 배열과 복사](pascal-arrays.md) · [lumiPascal 전체 목차](lumipascal.md)
