# 문자열 리터럴, 문자열 보간과 여러 줄 문자열

영수증에 상품명과 계산 결과를 표시하고 여러 줄의 SQL을 출력합니다. 이 예제는 데이터베이스에 연결하거나 쿼리를 실행하지 않습니다.

## 문자열 작성 방법

| 구문 | 의미 |
|---|---|
| `'Lee''s book'` | 일반 문자열 안에서 작은따옴표 두 개는 문자 하나를 나타냅니다. |
| `$'{Qty * 1200}'` | 중괄호 안의 식을 계산하고 결과를 문자열에 삽입합니다. |
| `'''` | 여러 줄 문자열의 시작과 끝을 별도 줄에 표시합니다. 내부의 작은따옴표는 그대로 둡니다. |
| `#13#10` | 캐리지 리턴과 줄 바꿈을 문자 코드로 지정합니다. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)의 프로그램 소스를 다음 코드로 교체하세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 71토큰**

```pascal
program Receipt;
const
  Query = 'SELECT ''book'''#13#10'FROM goods';
var
  Title: string;
  Qty: Integer;
begin
  Title := 'Lee''s book';
  Qty := 3;
  WriteLn(Title, ': ', Qty * 1200);
  WriteLn(Query);
end.
```

**lumiPascal · 61토큰**

```pascal
program Receipt;
const
  Query = '''
    SELECT 'book'
    FROM goods
    ''';
begin
  var Title := 'Lee''s book';
  var Qty := 3;
  WriteLn($'{Title}: {Qty * 1200}');
  WriteLn(Query);
end.
```

**비교 포인트**　작은따옴표 이스케이프와 줄 바꿈 코드를 줄이고 SQL 구조를 그대로 읽을 수 있습니다. 보간식은 계산 결과가 표시될 위치를 보여 줍니다.

**실행 결과**

```text
Lee's book: 3600
SELECT 'book'
FROM goods
```

## 출력에서 확인할 부분

첫 줄의 작은따옴표는 한 개입니다. `Qty`를 4로 바꾸면 가격만 4800으로 바뀝니다. 기존 Pascal에서 `Title + ': ' + IntToStr(Qty * 1200)`으로 연결하던 식을 출력 순서대로 읽을 수 있습니다.

닫는 따옴표 세 개의 들여쓰기가 기준입니다. FROM 앞에 공백 두 개를 더 넣으면 그 두 칸은 결과에 남습니다. 공백과 줄 바꿈을 확인할 때는 문자열 양끝에 구분 문자를 붙여 출력하세요.

보간은 표시용 텍스트를 만들 때 사용합니다. 사용자 입력으로 SQL을 만들 때는 쿼리 매개변수로 값을 전달하세요. 날짜나 금액에 정해진 표시 형식이 필요하면 먼저 형식을 지정한 뒤 삽입합니다.

## Variant 값과 Null 출력하기

`X`가 `Variant`이면 `$'{X}'`는 `X`에 들어 있는 값을 표시합니다. `Null`이면 아무 문자도 넣지 않습니다. 아래 예제에서는 빈 결과를 확인할 수 있도록 값 양쪽에 대괄호를 붙입니다.

**델파이 호환 문법**

```pascal
program ShowValue;
uses System.Variants;
var
  X: Variant;
begin
  X := 5;
  WriteLn('[', VarToStr(X), ']');
  X := Null;
  WriteLn('[', VarToStr(X), ']');
end.
```

**lumiPascal**

```pascal
program ShowValue;
uses System.Variants;
var
  X: Variant;
begin
  X := 5;
  WriteLn($'[{X}]');
  X := Null;
  WriteLn($'[{X}]');
end.
```

**두 프로그램의 실행 결과**

```text
[5]
[]
```

문자열 보간을 쓰면 `VarToStr`를 따로 호출하지 않아도 됩니다. `X`가 `Null`일 때 `WriteLn(X)`로 직접 출력하면 델파이에서는 예외가 발생하고 lumiPascal에서는 줄만 바뀝니다.

## Pos로 바이트 위치 찾기

`UTF8String`, `RawByteString`, `AnsiString`에서 유니코드 문자열을 찾을 때 lumiPascal의 `Pos`는 첫 바이트를 1로 세어 위치를 반환합니다. 검색 시작 위치인 세 번째 인수 `Offset`도 바이트 단위입니다. 찾지 못하면 0을 반환합니다.

```pascal
program FindByte;
var
  Data: UTF8String;
  Needle: UnicodeString;
  P: Integer;
begin
  Data := '가한A가';
  Needle := 'A';
  P := Pos(Needle, Data);
  WriteLn(P);
  if P > 0 then
    WriteLn(Copy(Data, P, 1));
end.
```

**lumiPascal**에서는 `7`과 `A`가 차례로 출력됩니다. UTF-8에서 ‘가’와 ‘한’이 각각 3바이트이므로 ‘A’는 7번째 바이트입니다. 같은 바이트 문자열에 `Copy`나 `Delete`를 적용할 때 이 위치를 그대로 사용할 수 있습니다.

**델파이**에서는 이 타입 조합으로 검색할 때 대상 문자열을 UTF-16으로 변환하므로 `Pos`가 `3`을 반환합니다. 원본의 3번째 바이트를 읽으면 ‘가’의 일부만 가져옵니다. lumiPascal에서도 UTF-16 기준 위치가 필요하면 `Pos(Needle, UnicodeString(Data))`로 검색하고 변환한 문자열에서 잘라내세요.

## ReadLn으로 UTF-8 파일 읽기

현재 작업 폴더에 `Café 한글`을 한 줄 입력한 `message.txt`를 UTF-8로 저장합니다. `Assign`으로 파일을 지정한 다음 `Reset`으로 열기 전에 코드 페이지를 설정합니다.

```pascal
program ReadMessage;
var
  F: Text;
  Line: string;
begin
  Assign(F, 'message.txt');
  SetTextCodePage(F, CP_UTF8);
  Reset(F);
  try
    if not Eof(F) then
    begin
      ReadLn(F, Line);
      WriteLn(Line);
    end;
  finally
    Close(F);
  end;
end.
```

`ReadLn(F, Line)`은 파일에 지정한 코드 페이지로 텍스트를 읽습니다. 시스템 코드 페이지로 표현할 수 없는 문자도 유니코드 문자열에 그대로 남습니다. 다른 인코딩으로 저장한 파일은 `CP_UTF8` 대신 해당 파일의 코드 페이지를 지정하세요.

**관련 문서**　[목록, 사전, 배열과 문자열 자르기](pascal-sequences.md) · [lumiPascal 전체 목차](lumipascal.md)
