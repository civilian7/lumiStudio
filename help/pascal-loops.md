# 반복문, Break와 Continue

센서 데이터에서 음수는 무시하고 0을 만나면 집계를 종료합니다. 값만 필요한 반복과 중단 위치까지 필요한 반복을 비교합니다.

## 반복문 선택

| 구문 | 의미 |
|---|---|
| `for I := Low(A) to High(A) do` | 인덱스로 원소를 읽거나 수정할 때 사용합니다. 역순은 `downto`입니다. |
| `for var N in Values do` | 원소를 순서대로 읽습니다. 인덱스를 관리할 필요가 없습니다. |
| `while 조건 do` | 반복 전에 검사하므로 한 번도 실행하지 않을 수 있습니다. |
| `repeat … until 조건` | 본문을 한 번 실행한 후 조건이 참이면 종료합니다. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)의 프로그램 소스를 다음 코드로 교체하세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 139토큰**

```pascal
program Batch;
var
  Values: TArray<Integer>;
  I, Sum, N: Integer;
begin
  Values := TArray<Integer>.Create(3, -1, 4, 0, 9);
  Sum := 0;
  for N in Values do
  begin
    if N = 0 then Break;
    if N < 0 then Continue;
    Sum := Sum + N;
  end;
  I := 0;
  while I < Length(Values) do
  begin
    if Values[I] = 0 then Break;
    Inc(I);
  end;
  WriteLn(Sum, ' ', I);
end.
```

**lumiPascal · 131토큰**

```pascal
program Batch;
var
  Values: TArray<Integer>;
  I, Sum: Integer;
begin
  Values := [3, -1, 4, 0, 9];
  Sum := 0;
  for var N in Values do
  begin
    if N = 0 then Break;
    if N < 0 then Continue;
    Sum += N;
  end;
  I := 0;
  while I < Length(Values) do
  begin
    if Values[I] = 0 then Break;
    Inc(I);
  end;
  WriteLn(Sum, ' ', I);
end.
```

**비교 포인트**　반복 변수 N을 사용하는 루프에서 선언하고 누적 대상을 한 번만 씁니다. Break와 Continue의 동작은 같습니다.

**실행 결과**

```text
7 3
```

## 중단 위치 확인

첫 반복에서 3을 더합니다. -1은 `Continue`로 건너뛰고 4를 더합니다. 0에서 `Break`가 실행되므로 뒤의 9는 합계에 포함되지 않습니다. `Break`는 가장 안쪽 반복문만 종료합니다.

두 번째 반복의 `I`는 배열 인덱스입니다. 0은 네 번째 원소이므로 `I`는 3입니다. 배열에서 0을 삭제하면 합계는 16, `I`는 4입니다. 이때 `I`는 배열 길이와 같아서 `Values[I]`를 읽을 수 없습니다.

`while`에서 `Continue`를 사용할 때는 인덱스 갱신을 건너뛰지 않도록 주의하세요. 일정 간격으로 순회한다면 기존의 `Inc(I, 2)` 대신 `for var I := 0 to High(Values) step 2 do`를 사용해 증가 폭을 한곳에 지정할 수 있습니다.

**관련 문서**　[조건식, match와 반복 간격](pascal-choices.md) · [lumiPascal 전체 목차](lumipascal.md)
