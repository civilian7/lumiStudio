# 정적 배열, 동적 배열과 복사

재고를 수정하기 전에 원본을 보관합니다. 배열을 다른 변수에 대입한 뒤 한쪽을 수정하면 어떤 값이 바뀌는지 비교합니다.

## 배열의 범위와 저장 방식

| 구문 | 의미 |
|---|---|
| `array[1..3] of Integer` | 인덱스가 1, 2, 3으로 고정된 정적 배열입니다. |
| `TArray<Integer>` | 길이가 바뀔 수 있는 동적 배열입니다. 첫 인덱스는 0입니다. |
| `Low(A), High(A)` | 첫 인덱스와 마지막 인덱스를 반환합니다. `Length`는 원소 개수입니다. |
| `Copy(Live, 0, Length(Live))` | 새 배열에 모든 원소를 복사합니다. 세 번째 인수는 복사할 개수입니다. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)의 프로그램 소스를 다음 코드로 교체하세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 155토큰**

```pascal
program Snapshots;
type
  TWeek = array[1..3] of Integer;
var
  A, B: TWeek;
  Live, AliasData, Snapshot: TArray<Integer>;
begin
  A[1] := 10;
  B := A;
  B[1] := 20;
  Live := TArray<Integer>.Create(10, 11, 12);
  AliasData := Live;
  Snapshot := Copy(Live, 0, Length(Live));
  AliasData[0] := 30;
  WriteLn(A[1], ' ', B[1]);
  WriteLn(Live[0], ' ', Snapshot[0]);
  WriteLn(Low(A), ' ', Low(Live));
end.
```

**lumiPascal · 150토큰**

```pascal
program Snapshots;
type
  TWeek = array[1..3] of Integer;
var
  A, B: TWeek;
  Live, AliasData, Snapshot: TArray<Integer>;
begin
  A[1] := 10;
  B := A;
  B[1] := 20;
  Live := [10, 11, 12];
  AliasData := Live;
  Snapshot := Copy(Live, 0, Length(Live));
  AliasData[0] := 30;
  WriteLn(A[1], ' ', B[1]);
  WriteLn(Live[0], ' ', Snapshot[0]);
  WriteLn(Low(A), ' ', Low(Live));
end.
```

**비교 포인트**　동적 배열 리터럴은 대입 대상에서 원소 타입을 추론합니다. 대입 시 저장 공간을 공유하는 동작은 그대로입니다.

**실행 결과**

```text
10 20
30 10
1 0
```

## 원본이 바뀌는 경우

`B := A`는 정적 배열의 원소를 복사합니다. `B[1]`을 바꿔도 `A[1]`은 10입니다. 반면 `AliasData := Live`는 같은 동적 배열을 참조합니다. `AliasData[0]`을 수정하면 `Live[0]`도 30이 됩니다.

`Snapshot`은 `Copy`로 분리했으므로 10이 남습니다. `Snapshot := Live`로 바꾸면 둘째 줄은 `30 30`이 됩니다. 원소가 객체라면 `Copy`도 객체 참조만 복사합니다. 객체 내부 상태까지 보존하려면 각 객체를 복제해야 합니다.

빈 동적 배열의 `High`는 -1입니다. 마지막 원소를 읽기 전에 `Length`가 0보다 큰지 확인하세요. `Live[0..1]`은 끝 인덱스를 포함하므로 `Copy(Live, 0, 2)`와 같은 두 원소를 선택합니다.

**관련 문서**　[목록, 사전, 배열과 문자열 자르기](pascal-sequences.md) · [lumiPascal 전체 목차](lumipascal.md)
