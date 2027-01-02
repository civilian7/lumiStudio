# lumiPascal 종합 실습 • 주문과 배송비

[기존 Pascal과 비교해 장점과 주의점 보기](syntax-comparison.md)

주문 한 건으로 **값을 받아 계산하고, 미정인 배송비를 처리하고, 금액에 따라 주문을 분류하는 과정**을 따라갑니다. 기호만 빠르게 찾으려면 [짧게 쓰는 문법](language.md)을 여세요.

lumiPascal 예제는 MoonCompiler의 unleashed 모드와 lumi 기본 설정을 사용합니다. 플랫폼 소스에 별도의 모드 지시문을 넣지 마세요. 다른 Pascal 환경에서는 같은 코드가 지원되지 않을 수 있습니다.

## 실습용 콘솔 프로그램 실행하기

새 콘솔 프로젝트의 프로그램 소스에서 연습합니다. 기존 작업을 보존하려면 새 프로젝트를 사용하세요. 아래 두 예제 중 하나를 프로그램 소스로 넣고 **실행 > 디버깅 없이 실행**을 선택합니다.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 432토큰**

```pascal
program Delivery;
uses System.SysUtils, System.Generics.Collections;

function Total(Price, Qty: Integer): Integer;
begin
  Result := Price * Qty;
end;

procedure OrderInfo(out Price, Qty: Integer);
begin
  Price := 1200;
  Qty := 3;
end;

procedure Run;
var
  Price, Qty, Sum, Fee, I, N: Integer;
  HasFee: Boolean;
  Band: string;
  Ids: TList<Integer>;
  All, Middle: TArray<Integer>;
begin
  OrderInfo(Price, Qty);
  Sum := Total(Price, Qty);
  WriteLn('total=', Sum);
  HasFee := False;
  Fee := 0;
  if HasFee then WriteLn(Fee) else WriteLn(500);
  if not HasFee then
  begin
    Fee := 0;
    HasFee := True;
  end;
  if HasFee then WriteLn(Fee) else WriteLn(500);
  case Sum of
    0..2999: Band := 'small';
    3000..4999: Band := 'medium';
    else Band := 'large';
  end;
  WriteLn(Band);
  Ids := TList<Integer>.Create;
  try
    Ids.Add(10);
    Ids.Add(20);
    Ids.Add(30);
    SetLength(All, Ids.Count + 2);
    All[0] := 0;
    for I := 0 to Ids.Count - 1 do
      All[I + 1] := Ids[I];
    All[High(All)] := 99;
    Middle := Copy(All, 1, Length(All) - 2);
    WriteLn(All[High(All)], ' ', Length(Middle), ' ', Middle[0]);
    if TryStrToInt('42', N) then
      if N > 0 then WriteLn('positive') else WriteLn('other');
  finally
    Ids.Free;
  end;
end;

begin
  Run;
end.
```

**lumiPascal · 269토큰**

```pascal
program Delivery;
uses SysUtils, Generics.Collections;

function Total(Price, Qty: Integer): Integer => Price * Qty;

function OrderInfo: (Integer, Integer);
begin
  Result := (1200, 3);
end;

procedure Run;
begin
  var (Price, Qty) := OrderInfo;
  var Sum := Total(Qty := Qty, Price := Price);
  WriteLn($'total={Sum}');
  var Fee: Integer? := nil;
  WriteLn(Fee ?? 500);
  Fee ??= 0;
  WriteLn(Fee ?? 500);
  var Band := match Sum of
    0..2999: 'small';
    3000..4999: 'medium';
    else 'large';
  WriteLn(Band);
  var Ids: TList<Integer> := autofree [10, 20, 30];
  var All: TArray<Integer> := [0, ..Ids, 99];
  var Middle := All[1..^2];
  WriteLn(All[^1], ' ', Length(Middle), ' ', Middle[0]);
  if TryStrToInt('42', var N) then
    WriteLn(N > 0 ? 'positive' : 'other');
end;

begin
  Run;
end.
```

**비교 포인트**　배송비 상태를 별도로 관리하는 코드, 배열 복사 루프, 목록 정리 코드를 비교하세요. 두 프로그램의 출력은 같습니다. 이후 단계에서는 lumiPascal 버전을 수정합니다.

이렇게 여섯 줄이 출력됩니다.

```text
total=3600
500
0
medium
99 3 10
positive
```

## 1. 튜플로 단가와 수량 받기

`(Integer, Integer)`는 정수 두 개를 묶은 반환 타입입니다. `OrderInfo`가 반환한 `(1200, 3)`을 `var (Price, Qty)`로 풀면 첫 값은 단가, 둘째 값은 수량이 됩니다. 이름은 호출하는 쪽에서 붙입니다. 두 값의 타입이 같아서 순서를 바꿔도 컴파일러가 실수를 알아내기 어렵습니다.

`var Sum := ...`은 그 자리에서 변수를 선언합니다. 컴파일러는 오른쪽 식의 타입을 보고 `Sum`을 정수로 정합니다. 이미 선언한 변수의 값을 바꿀 때는 `var`를 빼고 `Sum := 0;`처럼 씁니다.

## 2. 짧은 함수와 이름을 붙인 인수 읽기

`Total`의 화살표 오른쪽은 함수가 돌려줄 값입니다. 일반적인 구현으로 풀면 다음과 같습니다.

```pascal
function Total(Price, Qty: Integer): Integer;
begin
  Result := Price * Qty;
end;
```

`Total(Qty := Qty, Price := Price)`에서 왼쪽은 함수 선언의 매개변수 이름이고 오른쪽은 현재 값을 읽을 변수입니다. 순서가 바뀌어도 `Total(1200, 3)`과 같습니다. 제네릭 함수에 이름을 붙여 전달할 때는 `Twice<Integer>(Value := 5)`처럼 타입을 명시합니다.

`$'total={Sum}'`은 중괄호 안의 식을 계산해 문자열에 넣습니다. 앞의 `$`를 빼면 `{Sum}`이라는 글자가 그대로 출력됩니다.

## 3. 배송비 미정과 무료 구별하기

| 코드 | 실행 후 Fee | 의미 |
|---|---|---|
| `var Fee: Integer? := nil;` | `nil` | 금액을 아직 모릅니다. |
| `WriteLn(Fee ?? 500);` | `nil` | 이번 출력에만 500을 씁니다. |
| `Fee ??= 0;` | `0` | 값이 없을 때만 0을 저장합니다. |
| `WriteLn(Fee ?? 500);` | `0` | 0도 정해진 값이므로 0을 출력합니다. |

첫 줄의 `nil`을 `200`으로 바꿔 다시 실행하세요. 두 번 모두 200이 나옵니다. `??`의 오른쪽 식은 대체값이 필요할 때만 계산합니다. 직접 값을 꺼낼 때는 `Fee.HasValue`가 참인지 확인한 뒤 `Fee.Value`를 읽습니다.

객체가 없을 수 있다면 `Order?.Customer?.Name ?? '(unknown)'`처럼 씁니다. 주문이나 고객이 없으면 뒤의 접근을 건너뜁니다. 고객이 있고 이름이 빈 문자열이면 빈 문자열을 유지합니다. 숫자 속성은 `Order?.Total`만 읽으면 주문이 없을 때도 0이 될 수 있습니다. 구별하려면 `Order?.Total ?? -1`처럼 대체값을 함께 지정하세요.

## 4. 여러 조건에서 하나 고르기

`match`는 위에서부터 검사해 처음 맞은 분기의 값을 돌려줍니다. 범위 양 끝을 포함하므로 2999는 `small`, 3000은 `medium`입니다. `OrderInfo`의 반환값을 `(1200, 5)`로 바꾸면 합계가 6000이 되어 `else`의 `large`가 나옵니다.

타입과 속성도 함께 검사할 수 있습니다. 다음은 폼 이벤트에서 `Sender`가 편집 칸이고, 비어 있으며, 입력할 수 있을 때만 포커스를 옮기는 예입니다.

**델파이 호환 문법**

```pascal
if Sender is TEdit then
begin
  Edit := TEdit(Sender);
  if (Edit.Text = '') and not Edit.ReadOnly then
    Edit.SetFocus;
end;
```

**lumiPascal**

```pascal
if Sender is TEdit (Text: '', ReadOnly: False) var Edit then
  Edit.SetFocus;
```

타입이 맞아야 속성을 읽습니다. `var Edit`은 검사에 성공한 대상을 가리킵니다. `match` 안에서는 `TCircle (Radius: var R) when R > 50`처럼 속성값에 이름을 붙이고 추가 조건을 검사할 수도 있습니다.

## 5. 목록을 펼치고 배열 일부 꺼내기

`[10, 20, 30]`을 받는 타입이 `TList<Integer>`이면 목록 객체가 만들어집니다. `autofree`를 붙인 이 목록은 `Run` 블록을 나갈 때 해제됩니다. 직접 다시 해제하거나 소유권을 다른 객체에 넘기지 마세요.

| 식 | 결과 | 읽는 방법 |
|---|---|---|
| `[0, ..Ids, 99]` | `[0, 10, 20, 30, 99]` | 목록의 요소를 그 자리에 펼칩니다. |
| `All[^1]` | `99` | 뒤에서 첫 번째 요소입니다. |
| `All[1..^2]` | `[10, 20, 30]` | 인덱스 1부터 뒤에서 두 번째까지 포함합니다. |
| `Middle[0]` | `10` | 잘라낸 동적 배열은 0부터 시작합니다. |

빈 배열에는 마지막 요소가 없습니다. 먼저 `Length(All) > 0`을 확인하세요. 함수 결과에 바로 `[^1]`을 붙이면 오류가 날 수 있으므로 변수에 받은 뒤 접근합니다. 문자열은 첫 위치가 1입니다. `FileName`이 `'bill.pdf'`이면 `FileName[^4..]`는 `'.pdf'`입니다.

## 6. 변환에 성공했을 때만 결과 사용하기

`TryStrToInt('42', var N)`은 결과를 받을 정수 변수까지 선언합니다. 변환에 성공하면 `N`이 42가 됩니다. `조건 ? 참일 때 값 : 거짓일 때 값`은 두 값 중 하나를 고릅니다. 입력을 `'0'`으로 바꾸면 마지막 줄은 `other`입니다. `'abc'`로 바꾸면 변환이 실패해 마지막 줄 자체가 나오지 않습니다.

## 7. 폼에 적용하기

델파이 예제의 `SaveOrderClick`은 `SaveOrder`를 호출하는 이벤트 핸들러입니다. 다음 조각은 폼에 `Panel`이 있고 `SaveOrder` 메서드가 있을 때 사용합니다. 콘솔 실습과 별도로 폼의 초기화 코드에 작성하세요.

**델파이 호환 문법**

```pascal
Btn := TButton.Create(Self);
try
  Btn.Parent := Panel;
  Btn.Caption := 'Save';
  Btn.OnClick := SaveOrderClick;
except
  Btn.Free;
  raise;
end;
```

**lumiPascal**

```pascal
var Btn := TButton.Create(Self) with (
  Parent := Panel,
  Caption := 'Save',
  OnClick := Sender => SaveOrder);
```

`with (...)` 안의 왼쪽 이름은 새 버튼의 멤버입니다. 오른쪽의 `Panel`은 바깥 코드에서 보이는 패널입니다. `Sender => SaveOrder`는 클릭할 때 실행할 동작을 등록합니다. 여러 문장은 `() => { SaveOrder; Close; }`처럼 묶습니다. 화살표 바로 뒤에서만 이 중괄호가 실행 블록입니다.

객체에 적용하면 같은 객체가 바뀝니다. 레코드에 `var Next := Point with (X := Point.X + 1);`을 적용하면 원본은 유지되고 복사본의 X만 바뀝니다. 새 객체 초기화 중 예외가 나면 생성한 객체가 해제되므로, 객체를 소유할 목록에는 초기화를 마친 뒤 추가하세요.

## 8. 필요한 만큼 읽고 예외 처리하기

[짧게 쓰는 문법](language.md)의 `Lines` 예제에서 함수 호출은 읽을 순서를 준비합니다. 반복문이 다음 값을 요구하면 `yield`까지 실행하고 멈춥니다. 다음 요청에는 멈춘 곳 다음부터 이어갑니다. 따라서 파일 열기 오류를 처리하려면 반복문 전체를 `try`로 감싸세요.

**델파이 호환 문법**

```pascal
try
  Reader := TStreamReader.Create('big.log');
  try
    while not Reader.EndOfStream do
    begin
      Line := Reader.ReadLine;
      if Line.Contains('ERROR') then
      begin
        WriteLn(Line);
        Break;
      end;
    end;
  finally
    Reader.Free;
  end;
except
  on EFileNotFoundException do WriteLn('Check the log path');
  on EPathNotFoundException do WriteLn('Check the log path');
end;
```

**lumiPascal**

```pascal
try
  for var Line in Lines('big.log') do
    if Line.Contains('ERROR') then
    begin
      WriteLn(Line);
      Break;
    end;
except
  on EFileNotFoundException, EPathNotFoundException do
    WriteLn('Check the log path');
end;
```

첫 오류 줄에서 반복을 끝내면 `Lines` 안의 `finally`가 파일을 닫습니다. `yield`는 `try..finally`의 `try` 부분에 둘 수 있습니다. `finally` 안이나 `try..except` 내부에서는 값을 변수에 담고 블록을 나온 뒤 내보내세요.

쉼표로 묶은 두 예외는 같은 처리를 공유합니다. `on E: EDatabaseError when E.Message.Contains('deadlock') do Retry;`처럼 조건을 붙이면 타입과 조건이 모두 맞아야 처리합니다. 조건이 거짓이면 다음 처리기를 찾습니다.

## 9. 호출 위치 기록과 레코드 비교

`procedure Log(const Msg: string; const Who: string = CallerMemberName; Line: Integer = CallerLineNumber);`처럼 선언하면 `Log('saved')`를 호출한 루틴 이름과 줄 번호가 자동으로 전달됩니다. 파일 경로가 필요하면 문자열 매개변수의 기본값으로 `CallerFileName`을 지정합니다. 로그를 외부로 내보낼 때는 경로에 개인 정보가 포함되는지 확인하세요.

일반 레코드의 `A = B`는 필드별로 비교합니다. 예를 들어 좌표의 X가 같아도 Y가 다르면 결과가 거짓입니다. 가변부가 있는 레코드는 어떤 필드를 비교할지 정해 직접 `operator =`를 선언해야 합니다.


## 폼 이벤트에서 인라인 변수 확인하기

[![버튼 클릭 처리기에서 var Who로 입력값을 받아 폼 제목에 사용하는 모습입니다. 콘솔과 달리 이 코드는 클릭할 때마다 실행됩니다.](assets/handler.png)](assets/handler.png)

*버튼 클릭 처리기에서 var Who로 입력값을 받아 폼 제목에 사용하는 모습입니다. 콘솔과 달리 이 코드는 클릭할 때마다 실행됩니다.*

[버튼을 직접 만들어 실행하기](button-event.md)
