# lumiPascal 확장 문법 빠른 찾기

[기존 Pascal과 비교해 장점과 주의점 보기](syntax-comparison.md)

[lumiPascal 종합 실습 • 주문과 배송비](language-guide.md)

델파이 코드를 읽을 줄 아는 독자를 위한 확장 문법 요약입니다. 실행 예제와 지원 범위는 [lumiPascal 안내](lumipascal.md)에서 확인하세요.

[문자열 리터럴, 문자열 보간과 여러 줄 문자열](pascal-strings.md) · [값 매개변수와 const, var, out](pascal-params.md) · [타입 패턴, 멤버 패턴과 when 조건](pascal-patterns.md)

아래 코드는 문법 비교용 조각입니다. 델파이 예제에서는 변수와 폼 메서드를 미리 선언했다고 가정합니다.

## 만들면서 속성 정하기

**델파이 호환 문법**

```pascal
Save := TButton.Create(Self);
try
  Save.Parent := Panel;
  Save.Caption := 'Save';
  Save.Font.Size := 12;
  Save.OnClick := StoreClick;
except
  Save.Free;
  raise;
end;
Next := Point;
Next.X := Point.X + 1;
```

**lumiPascal**

```pascal
var Save := TButton.Create(Self) with (
  Parent := Panel,
  Caption := 'Save',
  Font.Size := 12,
  OnClick := Sender => Store);

var Next := Point with (X := Point.X + 1);
```

델파이의 StoreClick은 Store를 호출하는 이벤트 핸들러입니다. 초기화 도중 예외가 발생하면 새 객체를 해제해야 합니다. lumiPascal은 이 정리 코드와 핸들러 선언을 줄입니다.

`with` 뒤 괄호에서 왼쪽 이름은 앞에 있는 값의 멤버이고, `:=` 오른쪽은 바깥에서 쓰던 뜻 그대로입니다. 객체는 그 객체가 결과이고, 레코드는 값을 바꾼 복사본이 나옵니다.

## 목록과 배열

**델파이 호환 문법**

```pascal
Ids := TList<Integer>.Create;
try
  Ids.Add(1);
  Ids.Add(2);
  Ids.Add(3);
  SetLength(All, Ids.Count + 2);
  All[0] := 0;
  for I := 0 to Ids.Count - 1 do
    All[I + 1] := Ids[I];
  All[High(All)] := 99;
finally
  Ids.Free;
end;
Ports := TDictionary<string, Integer>.Create;
Ports.Add('http', 80);
Ports.Add('https', 443);
Last := All[High(All)];
Middle := Copy(All, 1, 3);
Ext := Copy(FileName, Length(FileName) - 3, 4);
```

**lumiPascal**

```pascal
var Ids: TList<Integer> := autofree [1, 2, 3];
var All: TArray<Integer> := [0, ..Ids, 99];
var Ports: TDictionary<string, Integer> := ['http': 80, 'https': 443];

var Last := All[^1];
var Middle := All[1..3];
var Ext := FileName[^4..];
```

펼치기는 배열의 크기와 복사 위치를 직접 계산할 필요가 없습니다. 두 예제 모두 Ports 사용 후 직접 해제해야 합니다. 파일 이름은 네 글자 이상이라고 가정합니다.

- 대괄호는 받는 변수의 타입으로 만들어집니다. `TList<T>`나 `TDictionary<K, V>`를 받으면 객체가 생기므로 `Free`하거나 `autofree`를 붙이십시오.
- `..A`는 `A`의 요소를 그 자리에 모두 넣습니다.
- `[1..3]`은 양쪽 끝을 포함합니다. `[^1]`은 마지막 요소입니다. 문자열은 1부터, 배열은 0부터 셉니다.

## 한 줄짜리 루틴

**델파이 호환 문법**

```pascal
function TOrder.Total: Currency;
begin
  Result := Price * Qty;
end;

procedure TOrder.Add(N: Integer);
begin
  Inc(Qty, N);
end;
```

**lumiPascal**

```pascal
function TOrder.Total: Currency => Price * Qty;
procedure TOrder.Add(N: Integer) => Inc(Qty, N);
```

반환값이나 호출 하나로 끝나는 메서드는 구현을 한 줄로 표현할 수 있습니다.

구현부에만 씁니다. 클래스 선언은 `function Total: Currency;` 그대로입니다.

## 람다

**델파이 호환 문법**

```pascal
procedure TForm1.SaveClick(Sender: TObject);
begin
  Save;
  Close;
end;

procedure TForm1.Setup;
begin
  List.Sort(TComparer<TPerson>.Construct(
    function(const A, B: TPerson): Integer
    begin
      Result := A.Age - B.Age;
    end));
  Button.OnClick := SaveClick;
end;
```

**lumiPascal**

```pascal
List.Sort(TComparer<TPerson>.Construct((A, B) => A.Age - B.Age));
Button.OnClick := () => {
  Save;
  Close;
};
```

델파이 폼에서는 SaveClick을 메서드로 선언합니다. 람다는 이벤트를 연결하는 위치에 동작을 직접 작성할 수 있습니다.

`=>` 바로 뒤의 `{`는 `begin`입니다. 다른 곳의 `{ }`는 늘 주석입니다.

## 조건과 nil

**델파이 호환 문법**

```pascal
if Count > 1 then Text := 'many'
else Text := 'one';
HasAge := False;
Edit1.Text := '';
if Assigned(Order) then
  if Assigned(Order.Customer) then
    Edit1.Text := Order.Customer.Name;
if HasAge then WriteLn(Age)
else WriteLn(0);
```

**lumiPascal**

```pascal
var Text := Count > 1 ? 'many' : 'one';
var Age: Integer? := nil;
Edit1.Text := Order?.Customer?.Name ?? '';
WriteLn(Age ?? 0);
```

객체마다 nil을 검사하는 중첩 조건과 나이 입력 여부를 관리하는 플래그를 줄입니다.

`Integer?`는 숫자이거나 `nil`입니다. `HasValue`와 `Value`로 읽거나 `??`로 기본값을 줍니다.

## 타입과 멤버를 한 번에 검사

**델파이 호환 문법**

```pascal
if Sender is TEdit then
begin
  Edit := TEdit(Sender);
  if (Edit.Text = '') and not Edit.ReadOnly then
    Edit.SetFocus;
end;

Kind := 'other';
if Shape = nil then Kind := 'none'
else if Shape is TCircle then
begin
  R := TCircle(Shape).Radius;
  if R > 100 then Kind := 'big circle'
  else if R > 50 then Kind := 'circle';
end;
```

**lumiPascal**

```pascal
if Sender is TEdit (Text: '', ReadOnly: False) var Edit then
  Edit.SetFocus;

var Kind := match Shape of
  nil: 'none';
  TCircle (Radius: > 100): 'big circle';
  TCircle (Radius: var R) when R > 50: 'circle';
  else 'other';
```

타입 검사와 멤버 조건을 묶어 캐스팅을 줄입니다. 속성이 값을 읽을 때마다 달라진다면 먼저 지역 변수에 저장하세요.

멤버는 앞의 조건이 맞을 때만 읽습니다.

## yield로 구현하는 이터레이터

**델파이 호환 문법**

```pascal
Reader := TStreamReader.Create('big.log');
try
  while not Reader.EndOfStream do
  begin
    Line := Reader.ReadLine;
    if Line.Contains('ERROR') then Break;
  end;
finally
  Reader.Free;
end;
```

**lumiPascal**

```pascal
function Lines(const FileName: string): IEnumerable<string>;
begin
  var Reader := TStreamReader.Create(FileName);
  try
    while not Reader.EndOfStream do
      yield Reader.ReadLine;
  finally
    Reader.Free;
  end;
end;

for var Line in Lines('big.log') do
  if Line.Contains('ERROR') then
    Break;
```

두 코드 모두 첫 오류에서 읽기를 중지합니다. yield를 사용하면 파일을 읽는 함수와 중단 조건을 분리해 다른 검색에도 같은 함수를 사용할 수 있습니다.

`for`가 다음 값을 달라고 할 때마다 다음 `yield`까지 실행합니다. 위 예제는 첫 오류까지만 파일을 읽고, `Break`하면 파일을 닫습니다. 본문은 `for`가 시작할 때 실행되므로 본문의 예외도 `for`에서 납니다.

## 예외 여러 개를 한 번에

**델파이 호환 문법**

```pascal
try
  Load;
except
  on EFileNotFoundException do UseDefaults;
  on EPathNotFoundException do UseDefaults;
  on E: EDatabaseError do
    if E.Message.Contains('deadlock') then
      Retry
    else
      raise;
end;
```

**lumiPascal**

```pascal
try
  Load;
except
  on EFileNotFoundException, EPathNotFoundException do UseDefaults;
  on E: EDatabaseError when E.Message.Contains('deadlock') do Retry;
end;
```

예외 두 개의 처리를 한 줄로 묶습니다. 조건이 거짓이면 when은 다음 핸들러를 검사하지만 raise는 현재 핸들러 목록을 벗어납니다.

## 호출 위치 기록하기

**델파이 호환 문법**

```pascal
procedure Log(const Msg, Who: string;
  Line: Integer);

// In Store, at line 42:
Log('saved', 'Store', 42);
```

**lumiPascal**

```pascal
procedure Log(const Msg: string; const Who: string = CallerMemberName;
  Line: Integer = CallerLineNumber);

// In Store:
Log('saved');
```

호출 위치가 바뀌어도 함수 이름과 줄 번호를 직접 수정할 필요가 없습니다.

부르는 쪽의 루틴 이름과 줄 번호가 기본값으로 들어갑니다. 파일 이름은 `CallerFileName`입니다.

## 그 밖에

- `A = B`로 레코드를 필드마다 비교합니다. 가변부가 있는 레코드는 연산자를 선언해야 합니다.
- `Draw('a', Height := 5)`처럼 매개변수 이름을 적어 넘길 수 있습니다.
- `T.Create(...) with (...)`나 대괄호 안에서 예외가 나면 그때 만든 객체를 해제하고 예외를 그대로 전달합니다. 전부터 있던 객체는 해제하지 않습니다.

## 새 객체를 넘길 때

새로 만든 객체를 가지고 있다가 해제할 곳(`TObjectList` 등)에는 `with (...)`가 끝난 뒤에 넘기십시오.

**델파이 호환 문법**

```pascal
Foo := TFoo.Create;
try
  Foo.Name := 'a';
  Foo.Size := 3;
except
  Foo.Free;
  raise;
end;
Items.Add(Foo);
```

**lumiPascal**

```pascal
var Foo := TFoo.Create with (Name := 'a', Size := 3);
Items.Add(Foo);
```

초기화 중 예외가 발생하면 새 객체를 자동으로 해제합니다. 소유권을 넘기는 Add는 초기화에 성공한 뒤 호출합니다.

`with (Register(Items), Size := 3)`처럼 괄호 안의 메서드가 객체를 목록에 넣고 그다음 항목에서 예외가 나면, 객체는 해제되고 목록에는 해제된 객체가 남습니다. 컴파일러는 이것을 알려 주지 않습니다.

## 아직 안 되는 것

아래는 모두 컴파일 오류가 납니다.

| 안 되는 것 | 대신 쓰는 방법 |
|---|---|
| `[1, 2] with (Add(3))` | 목록을 변수에 받은 뒤 `L.Add(3)` |
| `GetList()[^1]` | `var A := GetList;` 다음에 `A[^1]` |
| `try..except`, `finally` 부분, 람다, 중첩 루틴 안의 `yield` | 값을 변수에 담고 블록 밖에서 `yield`. `try..finally`의 `try` 부분에서는 됩니다. |
| 가변부가 있는 레코드의 `=` | `operator =`를 선언 |
| `Twice(Value := 5)`처럼 제네릭 루틴의 타입을 생략하고 매개변수 이름 적기 | `Twice<Integer>(Value := 5)` |
