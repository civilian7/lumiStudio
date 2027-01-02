# 예외 필터와 호출 위치 기록하기

빈 문자열과 숫자가 아닌 입력은 같은 종류의 변환 예외를 일으킵니다. 필터를 사용해 원인별로 다른 안내를 표시합니다.

## 기존 문법과 비교

### 같은 처리 묶기

**델파이 호환 문법**

```pascal
on EFirst do Recover; on ESecond do Recover;
```

**lumiPascal**

```pascal
on EFirst, ESecond do Recover;
```

공통 처리 코드를 한 번만 고치면 됩니다.

### 예외 필터

**델파이 호환 문법**

```pascal
on E: EConvertError do if Text = '' then EmptyInput else raise;
```

**lumiPascal**

```pascal
on E: EConvertError when Text = '' do EmptyInput;
```

조건이 거짓이면 다음 처리기를 검사합니다. 기존 raise는 바깥으로 전달하므로 같은 블록에 다른 처리기가 있으면 동작이 달라집니다.

### 호출 정보

**델파이 호환 문법**

```pascal
Trace('saved', 'Store', 42);
```

**lumiPascal**

```pascal
Trace('saved');
```

기본 인수에 CallerMemberName과 CallerLineNumber를 쓰면 코드 이동 뒤에도 호출 위치가 갱신됩니다.

[전체 문법 비교](syntax-comparison.md)

## 실행할 코드

[콘솔 실습 준비](lumipascal.md)를 마친 뒤 프로그램 소스 전체를 다음 코드로 바꾸세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 97토큰**

```pascal
program Failures;
uses System.SysUtils;

procedure ReadNumber(const Text: string);
var
  N: Integer;
begin
  try
    N := StrToInt(Text);
    WriteLn(N);
  except
    on E: EConvertError do
      if Text = '' then WriteLn('empty')
      else WriteLn('invalid');
  end;
end;

begin
  ReadNumber('');
  ReadNumber('ABC');
  ReadNumber('42');
end.
```

**lumiPascal · 92토큰**

```pascal
program Failures;
uses System.SysUtils;

procedure ReadNumber(const Text: string);
begin
  try
    var N := StrToInt(Text);
    WriteLn(N);
  except
    on E: EConvertError when Text = '' do WriteLn('empty');
    on EConvertError do WriteLn('invalid');
  end;
end;

begin
  ReadNumber('');
  ReadNumber('ABC');
  ReadNumber('42');
end.
```

**비교 포인트**　델파이에서는 한 핸들러 안에서 입력값을 다시 검사합니다. when 조건이 거짓이면 다음 핸들러로 넘어가므로 빈 입력과 잘못된 숫자를 각각 처리할 수 있습니다.

**실행 결과**

```text
empty
invalid
42
```

## 처리 순서

- 첫 호출에서는 예외 타입이 맞고 Text도 비어 있어 empty를 출력합니다.
- 둘째 호출에서는 when 조건이 거짓이므로 다음 EConvertError 처리기가 invalid를 출력합니다.
- 마지막 호출은 변환에 성공하므로 어떤 처리기도 거치지 않습니다.

일반 처리기를 위에 두면 구체적인 조건을 검사할 기회가 사라집니다. 처리하지 못한 다른 종류의 예외는 호출 쪽으로 전달됩니다. 단순히 입력 형식을 확인할 때는 [TryStrToInt](pascal-basics.md)를 사용하면 변환 실패를 반환값으로 처리할 수 있습니다.

## 어느 줄에서 요청했는지 남기기

아래 선언은 로그 메서드를 설계할 때 쓰는 예입니다.

```pascal
procedure Trace(const Text: string;
  const Member: string = CallerMemberName;
  Line: Integer = CallerLineNumber);
```

Trace를 호출할 때 첫 인수만 넘기면 호출자 이름과 줄 번호가 기본값으로 전달됩니다. CallerFileName으로 파일 경로도 얻을 수 있습니다. 외부로 보낼 기록에는 사용자 폴더나 고객 정보가 남지 않도록 확인합니다. IDE에서 같은 위치를 보고 싶으면 [중단점과 호출 스택](debugging.md)을 사용하세요.

[lumiPascal 전체 목차](lumipascal.md)
