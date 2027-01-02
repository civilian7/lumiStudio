# 조건식, match와 반복 간격

홀수 네 개를 합산한 뒤 합계의 구간과 짝수를 판정합니다. 하나의 값을 정할 때는 조건식이, 여러 구간에 이름을 붙일 때는 match가 편리합니다.

## 기존 문법과 비교

### 조건에 따른 대입

**델파이 호환 문법**

```pascal
if Ok then N := 1 else N := 0;
```

**lumiPascal**

```pascal
N := if Ok then 1 else 0;
```

대입 대상을 한 번만 써서 두 분기가 같은 변수에 값을 넣는다는 뜻이 분명해집니다.

### 두 값 중 선택

**델파이 호환 문법**

```pascal
if Ok then N := 1 else N := 0;
```

**lumiPascal**

```pascal
N := Ok ? 1 : 0;
```

짧은 기본값 선택에 알맞습니다. 중첩이 길어지면 if나 match가 읽기 쉽습니다.

### 범위와 조건

**델파이 호환 문법**

```pascal
if (N >= 10) and (N <= 19) then S := 'M' else S := '-';
```

**lumiPascal**

```pascal
S := match N of 10..19: 'M'; else '-';
```

범위를 한곳에서 읽고 when으로 조건을 추가할 수 있습니다. 겹치면 처음 맞는 분기가 우선합니다.

### 간격 반복

**델파이 호환 문법**

```pascal
I := 1; while I <= 7 do begin Add(I); Inc(I, 2); end;
```

**lumiPascal**

```pascal
for I := 1 to 7 step 2 do Add(I);
```

증가 코드를 빠뜨릴 위험이 줄어듭니다. 루프 종료 후 I 값에 의존하지 마세요.

### 누적

**델파이 호환 문법**

```pascal
Sum := Sum + I;
```

**lumiPascal**

```pascal
Sum += I;
```

누적 대상을 한 번만 적습니다. 공유 변수의 동시 변경은 별도로 보호해야 합니다.

[전체 문법 비교](syntax-comparison.md)

## 실행할 코드

[콘솔 실습 준비](lumipascal.md)를 마친 뒤 프로그램 소스 전체를 다음 코드로 바꾸세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 134토큰**

```pascal
program Choices;
var
  Sum, I: Integer;
  Band: string;
begin
  Sum := 0;
  I := 1;
  while I <= 7 do
  begin
    Sum := Sum + I;
    Inc(I, 2);
  end;
  case Sum of
    0..9: Band := 'small';
    10..19: Band := 'medium';
    else Band := 'large';
  end;
  WriteLn(Sum, ' ', Band);
  if Sum mod 2 = 0 then
    WriteLn('even')
  else
    WriteLn('odd');
end.
```

**lumiPascal · 94토큰**

```pascal
program Choices;
begin
  var Sum := 0;
  for var I := 1 to 7 step 2 do
    Sum += I;
  var Band := match Sum of
    0..9: 'small';
    10..19: 'medium';
    else 'large';
  WriteLn(Sum, ' ', Band);
  WriteLn(if Sum mod 2 = 0 then 'even' else 'odd');
end.
```

**비교 포인트**　step은 반복 간격을 루프 헤더에 표시합니다. match는 분기마다 Band에 대입하지 않고 선택한 값 하나를 반환합니다. 성능 비교 문서에서 두 분기 방식의 비용도 확인하세요.

**실행 결과**

```text
16 medium
even
```

## 반복을 따라가기

| I | 더하기 전 | Sum += I 실행 후 |
|---|---|---|
| 1 | 0 | 1 |
| 3 | 1 | 4 |
| 5 | 4 | 9 |
| 7 | 9 | 16 |

**step 2**는 한 번에 2씩 이동합니다. 역순은 `7 downto 1 step 2`입니다. 간격은 항상 양수이고 시작할 때 한 번 계산됩니다. `+=`는 현재 값에 오른쪽을 더해 저장합니다. 정수 나눗셈에는 `div=`, 나머지에는 `mod=`를 붙여 씁니다.

## 분기 선택하기

match는 위에서부터 처음 맞은 분기를 고릅니다. 10..19는 양 끝을 포함합니다. 먼저 0..99를 놓으면 16도 그곳에서 선택되므로 구체적인 조건부터 적으세요. 식 형태에서는 else로 나머지 결과를 정합니다.

마지막 줄의 if 식은 `Sum mod 2 = 0 ? 'even' : 'odd'`와 같은 결과입니다. 선택된 식만 계산합니다. 반복의 끝을 5로 바꾸면 9 small과 odd가 나옵니다. 멤버를 검사하고 when으로 조건을 덧붙이는 예는 [주문 계산 실습](language-guide.md)에 있습니다.

[lumiPascal 전체 목차](lumipascal.md)
