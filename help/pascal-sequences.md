# 목록, 사전, 배열과 문자열 자르기

목록 양쪽에 표식 0과 99를 붙여 배열을 만든 다음, 두 표식을 제외한 값만 읽습니다. 같은 대괄호 안에서도 점 두 개의 위치에 따라 역할이 달라집니다.

## 기존 문법과 비교

### 목록 초기화

**델파이 호환 문법**

```pascal
L := TList<Integer>.Create; L.Add(1); L.Add(2);
```

**lumiPascal**

```pascal
var L: TList<Integer> := [1, 2];
```

초기 원소를 한눈에 봅니다. 두 경우 모두 성공 후 소유자가 해제해야 합니다.

### 키와 값

**델파이 호환 문법**

```pascal
D := TDictionary<string, Integer>.Create; D.Add('http', 80);
```

**lumiPascal**

```pascal
var D: TDictionary<string, Integer> := ['http': 80];
```

키와 값의 대응이 뚜렷합니다. 객체 수명은 별도로 관리합니다.

### 펼치기

**델파이 호환 문법**

```pascal
SetLength(B, Length(A)+1); B[0] := 0; for I := 0 to High(A) do B[I+1] := A[I];
```

**lumiPascal**

```pascal
var B: TArray<Integer> := [0, ..A];
```

크기 계산과 인덱스 보정을 없앱니다. 새 배열을 만들므로 복사 비용은 남습니다.

### 뒤에서 찾기

**델파이 호환 문법**

```pascal
A[High(A)]
```

**lumiPascal**

```pascal
A[^1]
```

마지막에서 몇 번째인지 바로 읽습니다. 두 방식 모두 빈 배열은 먼저 검사합니다.

### 구간 자르기

**델파이 호환 문법**

```pascal
Copy(A, 1, 3)
```

**lumiPascal**

```pascal
A[1..3]
```

동적 배열의 시작과 끝을 직접 지정합니다. 오른쪽 끝도 포함됩니다.

[전체 문법 비교](syntax-comparison.md)

## 실행할 코드

[콘솔 실습 준비](lumipascal.md)를 마친 뒤 프로그램 소스 전체를 다음 코드로 바꾸세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 211토큰**

```pascal
program Sequences;
uses System.SysUtils, System.Generics.Collections;
var
  Ids: TList<Integer>;
  Items, Core: TArray<Integer>;
  I, Id: Integer;
  FileName: string;
begin
  Ids := TList<Integer>.Create;
  try
    Ids.Add(10);
    Ids.Add(20);
    Ids.Add(30);
    SetLength(Items, Ids.Count + 2);
    Items[0] := 0;
    for I := 0 to Ids.Count - 1 do
      Items[I + 1] := Ids[I];
    Items[High(Items)] := 99;
    Core := Copy(Items, 1, Length(Items) - 2);
    for Id in Core do WriteLn(Id);
    FileName := 'bill.pdf';
    WriteLn(Copy(FileName, Length(FileName) - 3, 4));
  finally
    Ids.Free;
  end;
end.
```

**lumiPascal · 100토큰**

```pascal
program Sequences;
uses System.SysUtils, System.Generics.Collections;

begin
  var Ids: TList<Integer> := autofree [10, 20, 30];
  var Items: TArray<Integer> := [0, ..Ids, 99];
  var Core := Items[1..^2];
  for var Id in Core do
    WriteLn(Id);
  var FileName := 'bill.pdf';
  WriteLn(FileName[^4..]);
end.
```

**비교 포인트**　배열 크기와 복사 위치를 직접 계산하는 대신 펼치기와 슬라이스로 필요한 구간을 지정합니다. 새 배열을 만드는 비용은 남습니다.

**실행 결과**

```text
10
20
30
.pdf
```

## 자료구조 선택하기

- **TList**는 요소를 추가하거나 제거할 때 사용합니다. 목록 객체를 이 블록에서만 쓰므로 autofree로 정리합니다.
- **TArray**는 순서와 인덱스로 접근합니다. 예제에서 Items는 0, 10, 20, 30, 99의 다섯 값입니다.
- **TDictionary**는 키로 값을 찾습니다. 예를 들어 `var Ports: TDictionary<string, Integer> := autofree ['http': 80, 'https': 443];`처럼 키와 값을 짝지어 초기화합니다.

## 인덱스 계산하기

`..Ids`는 각 요소를 그 자리에 펼칩니다. `1..^2`는 인덱스 1부터 뒤에서 두 번째까지 잘라냅니다. 동적 배열에서 1은 두 번째 요소입니다. 끝을 포함하므로 Core의 길이는 3입니다.

문자열의 첫 위치는 1입니다. `[^4..]`는 끝에서 네 자리를 꺼냅니다. 파일 이름 길이가 4보다 작을 때는 먼저 길이를 확인하세요. 이 예제는 확장자 길이가 일정할 때만 쓰세요. 여러 길이의 확장자는 System.SysUtils의 ExtractFileExt가 적합합니다.

[lumiPascal 전체 목차](lumipascal.md)
