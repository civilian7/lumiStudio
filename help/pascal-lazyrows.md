# yield로 필요한 행만 읽기

값 네 개를 만들 수 있는 함수에서 앞의 두 개만 사용합니다. 한꺼번에 목록을 만드는 방식과 비교하려면 실행이 멈추는 줄에 주목하세요.

## 기존 문법과 비교

### 행 생성

**델파이 호환 문법**

```pascal
for I := 1 to 4 do List.Add(I * 10);
```

**lumiPascal**

```pascal
for I := 1 to 4 do yield I * 10;
```

소비자가 중단하면 남은 값을 만들지 않습니다. 예외와 부수 효과도 반복 시점으로 옮겨집니다.

[전체 문법 비교](syntax-comparison.md)

## 실행할 코드

[콘솔 실습 준비](lumipascal.md)를 마친 뒤 프로그램 소스 전체를 다음 코드로 바꾸세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 148토큰**

```pascal
program LazyRows;
type
  TCodes = record
    Index: Integer;
    function MoveNext: Boolean;
    function Current: Integer;
  end;

function TCodes.MoveNext: Boolean;
begin
  Inc(Index);
  Result := Index <= 4;
end;

function TCodes.Current: Integer;
begin
  Result := Index * 10;
end;

var
  Codes: TCodes;
  Code: Integer;
begin
  Codes.Index := 0;
  try
    while Codes.MoveNext do
    begin
      Code := Codes.Current;
      WriteLn(Code);
      if Code = 20 then Break;
    end;
  finally
    WriteLn('closed');
  end;
end.
```

**lumiPascal · 87토큰**

```pascal
program LazyRows;
uses System.Generics.Collections;

function Codes: IEnumerable<Integer>;
begin
  try
    for var I := 1 to 4 do
      yield I * 10;
  finally
    WriteLn('closed');
  end;
end;

begin
  for var Code in Codes do
  begin
    WriteLn(Code);
    if Code = 20 then Break;
  end;
end.
```

**비교 포인트**　두 코드 모두 20에서 멈춥니다. yield를 사용하면 Index와 MoveNext를 직접 구현하지 않아도 다음에 실행할 위치가 유지됩니다.

**실행 결과**

```text
10
20
closed
```

## 호출과 실제 실행의 차이

Codes의 반환 타입은 Integer를 차례로 꺼낼 수 있다는 뜻입니다. 반복문에서 다음 값을 요청해야 함수 본문이 실행됩니다. 첫 요청에 10을 내주고 멈춥니다. 다음 요청에는 이어서 20을 내줍니다. 소비자가 Break로 종료하면 finally가 실행되어 closed가 출력됩니다.

종료 조건을 빼면 30과 40까지 나온 뒤 닫힙니다. [파일을 한 줄씩 읽는 예제](language.md)에서도 같은 원리로 파일 핸들을 정리합니다.

## 예외를 잡을 위치

파일을 여는 작업도 첫 요청까지 미뤄질 수 있습니다. 호출 결과를 변수에 넣는 줄만 감싸지 말고 실제 for 반복문을 try..except로 감싸세요. yield는 try..finally의 try 안에 둘 수 있습니다. finally, try..except 내부, 람다, 중첩 루틴에서는 값을 임시 변수에 담아 허용되는 위치에서 내보냅니다.

[lumiPascal 전체 목차](lumipascal.md)
