# 레코드 복사, 객체 초기화와 자동 속성

좌표를 오른쪽으로 한 칸 옮긴 뒤 원본과 새 좌표를 비교합니다. 같은 with 문법으로 객체의 속성을 지정할 때는 결과가 달라집니다.

## 기존 문법과 비교

### 레코드 복사

**델파이 호환 문법**

```pascal
Q := P; Q.X := P.X + 1;
```

**lumiPascal**

```pascal
Q := P with (X := P.X + 1);
```

원본에서 바꿀 필드가 드러납니다. 객체에 적용하면 같은 객체가 수정됩니다.

### 객체 초기화

**델파이 호환 문법**

```pascal
Btn := TButton.Create(Self); Btn.Parent := Panel; Btn.Caption := 'Save';
```

**lumiPascal**

```pascal
Btn := TButton.Create(Self) with (Parent := Panel, Caption := 'Save');
```

설정 대상을 반복하지 않습니다. 생성 직후 초기화 중 예외가 나면 새 객체를 정리합니다.

### 자동 속성

**델파이 호환 문법**

```pascal
FFee: Integer; property Fee: Integer read FFee write FFee;
```

**lumiPascal**

```pascal
property Fee: Integer;
```

단순 저장용 필드를 따로 관리하지 않습니다. 유효성 검사가 필요하면 setter를 둡니다.

### 레코드 비교

**델파이 호환 문법**

```pascal
(P.X = Q.X) and (P.Y = Q.Y)
```

**lumiPascal**

```pascal
P = Q
```

두 필드만 있는 좌표에서 같은 결과입니다. 필드를 추가하면 새 필드도 비교되므로 비교 기준을 확인합니다.

### 타입과 속성 검사

**델파이 호환 문법**

```pascal
if Sender is TEdit then if TEdit(Sender).Text = '' then TEdit(Sender).SetFocus;
```

**lumiPascal**

```pascal
if Sender is TEdit (Text: '') var E then E.SetFocus;
```

타입 검사를 통과한 객체를 E로 받아 반복 형변환을 줄입니다.

[전체 문법 비교](syntax-comparison.md)

## 실행할 코드

[콘솔 실습 준비](lumipascal.md)를 마친 뒤 프로그램 소스 전체를 다음 코드로 바꾸세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 105토큰**

```pascal
program Records;
type
  TPoint2D = record
    X, Y: Integer;
  end;

var
  P, Q: TPoint2D;
begin
  P.X := 3;
  P.Y := 4;
  Q := P;
  Q.X := P.X + 1;
  WriteLn(P.X, ' ', Q.X);
  if (P.X <> Q.X) or (P.Y <> Q.Y) then
    WriteLn('moved');
end.
```

**lumiPascal · 90토큰**

```pascal
program Records;
type
  TPoint2D = record
    X, Y: Integer;
  end;

begin
  var P: TPoint2D;
  P.X := 3;
  P.Y := 4;
  var Q := P with (X := P.X + 1);
  WriteLn(P.X, ' ', Q.X);
  if P <> Q then
    WriteLn('moved');
end.
```

**비교 포인트**　복사와 필드 수정을 한 식으로 묶습니다. 필드를 추가할 때 일반 레코드의 자동 비교는 새 필드도 검사합니다. 직접 작성한 조건식은 별도로 수정해야 합니다.

**실행 결과**

```text
3 4
moved
```

## 왼쪽 X와 오른쪽 X

Q를 만드는 식 안에서 왼쪽 X는 수정할 필드입니다. 오른쪽 P.X는 바깥의 P에서 읽습니다. 새 좌표는 (4, 4)이고 원래 좌표는 (3, 4)입니다. 일반 레코드 비교는 필드별로 이루어집니다. 가변부가 있는 레코드는 어떤 필드를 비교할지 직접 연산자로 정해야 합니다.

## 객체에 적용하면

[배송비 예제](pascal-missing.md)의 `TOrder.Create with (Fee := 0)`은 만들어진 객체 자체에 값을 씁니다. 이미 존재하는 객체에 적용하면 같은 객체를 참조하는 다른 변수에서도 바뀐 값을 봅니다.

`property Fee: Integer;`는 값을 보관할 필드와 읽기·쓰기를 컴파일러가 연결합니다. 값이 음수인지 검사하거나 변경 사실을 다른 컨트롤에 알리려면 직접 쓰기 메서드를 두세요.

**소유권을 넘기는 순서**가 중요합니다. 새 객체 초기화 중 예외가 발생하면 그때 만든 객체가 해제됩니다. 다른 목록이 이 객체를 소유해야 한다면 초기화를 마치고 목록에 추가합니다. 미리 등록하면 이미 해제된 객체를 참조할 수 있습니다.

[lumiPascal 전체 목차](lumipascal.md)
