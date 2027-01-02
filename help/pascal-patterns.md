# 타입 패턴, 멤버 패턴과 when 조건

택배 객체의 유무, 타입, 무게를 검사해 배송 등급을 결정합니다. 무게가 정확히 20인 경우와 0인 경우를 별도로 확인합니다.

## 패턴을 읽는 순서

| 구문 | 의미 |
|---|---|
| `nil` | 객체가 없을 때 선택합니다. 무게가 0인 객체와 구분합니다. |
| `TParcel (Weight: > 20)` | 객체가 `TParcel`과 호환되고 `Weight`가 20보다 커야 합니다. |
| `TParcel (Weight: var W) when W > 0` | 멤버 값을 `W`에 바인딩하고 조건을 평가합니다. 조건이 거짓이면 다음 분기를 검사합니다. |
| `else` | 다른 타입의 객체와 조건에 맞지 않는 무게를 처리합니다. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)의 프로그램 소스를 다음 코드로 교체하세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 198토큰**

```pascal
program Parcels;
type
  TParcel = class
    Weight: Integer;
  end;

function Rate(Item: TObject): string;
var
  W: Integer;
begin
  if Item = nil then
    Result := 'missing'
  else if Item is TParcel then
  begin
    W := TParcel(Item).Weight;
    if W > 20 then Result := 'heavy'
    else if W > 0 then Result := 'standard'
    else Result := 'check';
  end
  else
    Result := 'check';
end;

var
  P: TParcel;
begin
  P := TParcel.Create;
  try
    WriteLn(Rate(nil));
    P.Weight := 21;
    WriteLn(Rate(P));
    P.Weight := 20;
    WriteLn(Rate(P));
    P.Weight := 0;
    WriteLn(Rate(P));
  finally
    P.Free;
  end;
end.
```

**lumiPascal · 144토큰**

```pascal
program Parcels;
type
  TParcel = class
    Weight: Integer;
  end;

function Rate(Item: TObject): string;
begin
  Result := match Item of
    nil: 'missing';
    TParcel (Weight: > 20): 'heavy';
    TParcel (Weight: var W) when W > 0: 'standard';
    else 'check';
end;

begin
  var P := autofree TParcel.Create;
  WriteLn(Rate(nil));
  P.Weight := 21;
  WriteLn(Rate(P));
  P.Weight := 20;
  WriteLn(Rate(P));
  P.Weight := 0;
  WriteLn(Rate(P));
end.
```

**비교 포인트**　타입을 검사한 뒤 캐스팅하고 중첩 조건문을 작성하는 대신 패턴에 타입과 무게 조건을 함께 표시합니다. 먼저 일치하는 분기가 선택됩니다.

**실행 결과**

```text
missing
heavy
standard
check
```

## 기존 Pascal과 비교

기존 Pascal에서는 `Item is TParcel`을 검사하고 `TParcel(Item).Weight`로 타입을 변환해 값을 읽습니다. 멤버 패턴은 타입 검사와 값 비교를 한 분기에 묶어 같은 타입 변환을 반복할 필요가 없습니다.

21은 두 무게 조건에 모두 맞지만 먼저 일치한 `heavy`가 선택됩니다. 20은 첫 조건에서 제외되므로 `standard`입니다. 0은 객체가 존재하지만 양수가 아니므로 `check`입니다. 두 `TParcel` 분기를 바꾸면 21도 `standard`가 됩니다.

한 가지 조건만 검사하려면 `if Item is TParcel (Weight: > 20) var P then` 형태로 작성할 수 있습니다. 속성의 게터가 데이터를 변경한다면 분기 순서에 따라 결과가 달라질 수 있으므로 먼저 값을 읽어 두세요.

**관련 문서**　[조건식, match와 반복 간격](pascal-choices.md) · [lumiPascal 전체 목차](lumipascal.md)
