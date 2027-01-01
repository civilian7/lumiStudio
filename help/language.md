# 짧게 쓰는 문법

델파이 문법은 그대로 쓸 수 있습니다. 여기에는 같은 일을 더 짧게 쓰는 문법만 모았습니다. 만들어지는 기계어는 풀어 쓴 코드와 같거나 거의 같습니다.

## 만들면서 속성 정하기

```pascal
var Save := TButton.Create(Self) with (
  Parent := Panel,
  Caption := 'Save',
  Font.Size := 12,
  OnClick := Sender => Store);

var Next := Point with (X := Point.X + 1);
```

`with` 뒤 괄호에서 왼쪽 이름은 앞에 있는 값의 멤버이고, `:=` 오른쪽은 바깥에서 쓰던 뜻 그대로입니다. 객체는 그 객체가 결과이고, 레코드는 값을 바꾼 복사본이 나옵니다.

## 목록과 배열

```pascal
var Ids: TList<Integer> := autofree [1, 2, 3];
var All: TArray<Integer> := [0, ..Ids, 99];
var Ports: TDictionary<string, Integer> := ['http': 80, 'https': 443];

var Last := All[^1];
var Middle := All[1..3];
var Ext := FileName[^4..];
```

- 대괄호는 받는 변수의 타입으로 만들어집니다. `TList<T>`나 `TDictionary<K, V>`를 받으면 객체가 생기므로 `Free`하거나 `autofree`를 붙이십시오.
- `..A`는 `A`의 요소를 그 자리에 모두 넣습니다.
- `[1..3]`은 양쪽 끝을 포함합니다. `[^1]`은 마지막 요소입니다. 문자열은 1부터, 배열은 0부터 셉니다.

## 한 줄짜리 루틴

```pascal
function TOrder.Total: Currency => Price * Qty;
procedure TOrder.Add(N: Integer) => Inc(Qty, N);
```

구현부에만 씁니다. 클래스 선언은 `function Total: Currency;` 그대로입니다.

## 람다

```pascal
List.Sort(TComparer<TPerson>.Construct((A, B) => A.Age - B.Age));
Button.OnClick := () => {
  Save;
  Close;
};
```

`=>` 바로 뒤의 `{`는 `begin`입니다. 다른 곳의 `{ }`는 늘 주석입니다.

## 조건과 nil

```pascal
var Text := Count > 1 ? 'many' : 'one';
var Age: Integer? := nil;
Edit1.Text := Order?.Customer?.Name ?? '';
WriteLn(Age ?? 0);
```

`Integer?`는 숫자이거나 `nil`입니다. `HasValue`와 `Value`로 읽거나 `??`로 기본값을 줍니다.

## 타입과 멤버를 한 번에 검사

```pascal
if Sender is TEdit (Text: '', ReadOnly: False) var Edit then
  Edit.SetFocus;

var Kind := match Shape of
  nil: 'none';
  TCircle (Radius: > 100): 'big circle';
  TCircle (Radius: var R) when R > 50: 'circle';
  else 'other';
```

멤버는 앞의 조건이 맞을 때만 읽습니다.

## 하나씩 내주는 함수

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

`for`가 다음 값을 달라고 할 때마다 다음 `yield`까지 실행합니다. 위 예제는 첫 오류까지만 파일을 읽고, `Break`하면 파일을 닫습니다. 본문은 `for`가 시작할 때 실행되므로 본문의 예외도 `for`에서 납니다.

## 예외 여러 개를 한 번에

```pascal
try
  Load;
except
  on EFileNotFoundException, EPathNotFoundException do UseDefaults;
  on E: EDatabaseError when E.Message.Contains('deadlock') do Retry;
end;
```

## 부른 곳 알아내기

```pascal
procedure Log(const Msg: string; const Who: string = CallerMemberName;
  Line: Integer = CallerLineNumber);
```

부르는 쪽의 루틴 이름과 줄 번호가 기본값으로 들어갑니다. 파일 이름은 `CallerFileName`입니다.

## 그 밖에

- `A = B`로 레코드를 필드마다 비교합니다. 가변부가 있는 레코드는 연산자를 선언해야 합니다.
- `Draw('a', Height := 5)`처럼 매개변수 이름을 적어 넘길 수 있습니다.
- `T.Create(...) with (...)`나 대괄호 안에서 예외가 나면 그때 만든 객체를 해제하고 예외를 그대로 전달합니다. 전부터 있던 객체는 해제하지 않습니다.

## 새 객체를 넘길 때

새로 만든 객체를 가지고 있다가 해제할 곳(`TObjectList` 등)에는 `with (...)`가 끝난 뒤에 넘기십시오.

```pascal
var Foo := TFoo.Create with (Name := 'a', Size := 3);
Items.Add(Foo);
```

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
