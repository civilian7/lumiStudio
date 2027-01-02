# 기존 Pascal과 확장 문법 비교

기존 Pascal에서 자주 쓰던 표현과 lumiPascal에서 선택할 수 있는 표현을 같은 작업별로 비교합니다. 델파이 버전이나 컴파일 모드에 따라 일부 문법은 양쪽에서 지원합니다. 각 항목에서 델파이 호환 코드와 lumiPascal 코드를 차례로 읽고 차이를 확인하세요. 전체 프로그램은 각 절의 실습 링크에서 확인할 수 있습니다.

예를 들어 주문 배송비가 0원인 경우와 아직 입력되지 않은 경우를 구별해야 합니다. 아래 두 표현은 같은 결정을 내리지만, lumiPascal의 Integer?는 금액과 입력 여부가 서로 어긋날 가능성을 줄입니다.

[측정 기준과 실행 시간](pascal-measurements.md)

## 배송비 미정과 무료 구별하기

### 델파이 호환 문법

```pascal
program ClassicFee;
var
  HasFee: Boolean;
  Fee, Payable: Integer;
begin
  HasFee := False;
  Fee := 0;
  if HasFee then
    Payable := Fee
  else
    Payable := 500;
  WriteLn(Payable);
end.
```

### lumiPascal

```pascal
program OptionalFee;
begin
  var Fee: Integer? := nil;
  WriteLn(Fee ?? 500);
end.
```

두 예제 모두 500을 출력합니다. 첫 예제에서 HasFee를 True로 바꾸고 둘째 예제에서 nil을 0으로 바꾸면 둘 다 0을 출력합니다.

## 지역 변수와 문자열

### 출력 인수 선언

**델파이 호환 문법**

```pascal
var Qty: Integer; … TryStrToInt(S, Qty)
```

**lumiPascal**

```pascal
TryStrToInt(S, var Qty)
```

결과가 필요한 자리에서 타입을 추론합니다. 성공한 분기에서만 Qty를 읽으세요.

### 문자열에 값 삽입

**델파이 호환 문법**

```pascal
'Total = ' + IntToStr(Sum)
```

**lumiPascal**

```pascal
$'Total = {Sum}'
```

표시 순서대로 식을 읽을 수 있습니다. 통화 형식은 따로 지정해야 합니다.

[프로그램 구조와 첫 실행](pascal-basics.md)

## 타입과 수명

### 타입 추론

**델파이 호환 문법**

```pascal
var Price: Integer;
```

**lumiPascal**

```pascal
var Price := 1200;
```

선언과 초기화를 한곳에 둡니다. 저장 폭이 중요하면 Int64처럼 명시하세요.

### 같은 타입 유지

**델파이 호환 문법**

```pascal
B: Integer;
```

**lumiPascal**

```pascal
B: Type(A);
```

A의 타입을 바꿔도 B가 따라갑니다. 값은 복사하지 않습니다.

### 이름 얻기

**델파이 호환 문법**

```pascal
'Price'
```

**lumiPascal**

```pascal
NameOf(Price)
```

이름을 잘못 적으면 컴파일 단계에서 찾을 수 있습니다. 사용자에게 보여 줄 번역 문구는 별도로 둡니다.

### 값 교환

**델파이 호환 문법**

```pascal
Tmp := A; A := B; B := Tmp;
```

**lumiPascal**

```pascal
SwapValues(A, B);
```

임시 변수와 대입 순서 실수를 줄입니다. 두 변수의 타입은 같아야 합니다.

### 호출 간 값 유지

**델파이 호환 문법**

```pascal
var Ticket: Integer = 100;
```

**lumiPascal**

```pascal
static Ticket := 100;
```

호출 사이에 값을 유지하면서 접근 범위를 루틴으로 좁힙니다. 스레드 간에는 공유됩니다.

### 스레드별 상태

**델파이 호환 문법**

```pascal
threadvar Ticket: Integer;
```

**lumiPascal**

```pascal
threadstatic Ticket := 0;
```

스레드별 값을 사용하는 루틴 안에 선언합니다. 전체 스레드에서 고유한 번호를 만들지는 않습니다.

[변수 선언, 타입 추론과 수명](pascal-variables.md)

## 조건과 반복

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

[조건식, match와 반복 간격](pascal-choices.md)

## 값 없음과 기본값

### 값과 상태 보관

**델파이 호환 문법**

```pascal
Fee: Integer; HasFee: Boolean;
```

**lumiPascal**

```pascal
Fee: Integer?;
```

금액과 존재 여부를 한 변수에 담아 0원과 미정을 구별합니다.

### 객체 확인

**델파이 호환 문법**

```pascal
if Order = nil then N := 500 else N := Order.Fee;
```

**lumiPascal**

```pascal
N := Order?.Fee ?? 500;
```

객체를 반복해서 적지 않고 접근이 중단될 때의 값을 지정합니다. Fee가 0이면 0입니다.

### 기본값 읽기

**델파이 호환 문법**

```pascal
if HasFee then N := Fee else N := 500;
```

**lumiPascal**

```pascal
N := Fee ?? 500;
```

원래 변수를 바꾸지 않고 필요할 때만 대체값을 계산합니다.

### 미정일 때 저장

**델파이 호환 문법**

```pascal
if not HasFee then begin Fee := 500; HasFee := True; end;
```

**lumiPascal**

```pascal
Fee ??= 500;
```

값과 상태를 함께 갱신합니다. 이미 정해진 값은 유지합니다.

[값 없음, nil과 안전한 멤버 접근](pascal-missing.md)

## 컬렉션과 범위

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

[목록, 사전, 배열과 문자열 자르기](pascal-sequences.md)

## 루틴, 인수와 람다

### 값 두 개 반환

**델파이 호환 문법**

```pascal
ReadPair(P, N);
```

**lumiPascal**

```pascal
var (P, N) := Split;
```

두 out 인수를 받던 루틴을 튜플 반환 함수로 바꾸면 결과를 묶어 전달할 수 있습니다. 위치 순서는 지켜야 합니다.

### 이름 있는 인수

**델파이 호환 문법**

```pascal
Total(P, N)
```

**lumiPascal**

```pascal
Total(Qty := N, Price := P)
```

타입이 같은 단가와 수량을 바꿔 넣는 실수를 검토하기 쉽습니다.

### 한 줄 함수

**델파이 호환 문법**

```pascal
function Twice(X: Integer): Integer; begin Result := X * 2; end;
```

**lumiPascal**

```pascal
function Twice(X: Integer): Integer => X * 2;
```

계산식이 선언 바로 옆에 옵니다. 검증과 예외 처리가 길면 일반 본문을 씁니다.

### 익명 함수

**델파이 호환 문법**

```pascal
function(X: Integer): Integer begin Result := X - 100; end
```

**lumiPascal**

```pascal
X => X - 100
```

대상 함수 타입이 이미 정해져 있으면 인수와 결과 타입을 반복하지 않습니다.

[튜플, 이름 있는 인수와 람다](pascal-routines.md)

## 레코드와 객체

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

[레코드 복사, 객체 초기화와 자동 속성](pascal-records.md)

## 정리 순서

### 목록 수명

**델파이 호환 문법**

```pascal
L := TStringList.Create; try Use(L); finally L.Free; end;
```

**lumiPascal**

```pascal
var L := autofree TStringList.Create; Use(L);
```

획득 위치에 해제 방식을 명시합니다. 수명은 둘러싼 블록 끝까지입니다.

### 나중에 정리

**델파이 호환 문법**

```pascal
try Process; finally CloseFile(F); end;
```

**lumiPascal**

```pascal
defer CloseFile(F); Process;
```

정리할 동작을 파일을 연 직후 등록합니다. 여러 개면 역순이고 인수는 종료할 때 읽습니다.

[autofree와 defer로 자원 정리하기](pascal-cleanup.md)

## 예외와 진단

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

[예외 필터와 호출 위치 기록하기](pascal-failures.md)

## 필요한 만큼 읽기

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

[yield로 필요한 행만 읽기](pascal-lazyrows.md)

## 백그라운드 작업

### 결과 기다리기

**델파이 호환 문법**

```pascal
Job := TTask.Future<Integer>(function: Integer begin Result := Square(6); end); N := Job.Value;
```

**lumiPascal**

```pascal
var Job := async Square(6); N := await Job;
```

시작과 결과 수신 사이에 다른 작업을 넣을 수 있습니다. 곧바로 기다리면 스레드 비용이 추가됩니다.

[async와 await로 작업 결과 받기](pascal-tasks.md)

## 병렬 처리

### 독립 작업 분배

**델파이 호환 문법**

```pascal
TParallel.&For(1, 4, procedure(I: Integer) begin Slots[I] := I * I; end);
```

**lumiPascal**

```pascal
for parallel (2) var I := 1 to 4 do Slots[I] := I * I;
```

독립된 계산을 나눠 실행합니다. 순서는 보장되지 않으며 작은 반복은 일반 반복이 더 빠를 수 있습니다.

### 잠금 범위

**델파이 호환 문법**

```pascal
EnterCriticalSection(CS); try Inc(N); finally LeaveCriticalSection(CS); end;
```

**lumiPascal**

```pascal
lock(CS) do Inc(N);
```

초기화된 임계 구역의 진입과 해제를 짝지어 누락을 방지합니다. CS 자체의 초기화와 종료는 여전히 필요합니다.

[병렬 반복과 공유 상태 보호하기](pascal-workers.md)
