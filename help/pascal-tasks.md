# async와 await로 작업 결과 받기

시간이 걸리는 계산을 별도 스레드에서 시작하고 결과를 읽습니다. 이 예제는 전달한 인수와 이후에 바꾼 변수가 어떻게 구분되는지 보여 줍니다.

## 기존 문법과 비교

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

[전체 문법 비교](syntax-comparison.md)

## 실행할 코드

[콘솔 실습 준비](lumipascal.md)를 마친 뒤 프로그램 소스 전체를 다음 코드로 바꾸세요.

두 프로그램을 **한 번에 하나씩** 실행하세요. [측정 기준과 실행 시간](pascal-measurements.md)

**델파이 호환 문법 · 101토큰**

```pascal
program Tasks;
uses System.Threading;

function Square(N: Integer): Integer;
begin
  Result := N * N;
end;

var
  N, Input: Integer;
  Job: IFuture<Integer>;
begin
  N := 6;
  Input := N;
  Job := TTask.Future<Integer>(
    function: Integer
    begin
      Result := Square(Input);
    end);
  N := 7;
  WriteLn(Job.Value);
  WriteLn(Square(N));
end.
```

**lumiPascal · 53토큰**

```pascal
program Tasks;
function Square(N: Integer): Integer => N * N;

begin
  var N := 6;
  var Job := async Square(N);
  N := 7;
  WriteLn(await Job);
  WriteLn(Square(N));
end.
```

**비교 포인트**　두 코드 모두 6을 작업에 전달합니다. 델파이에서는 별도 변수 Input에 값을 보존합니다. async 호출식은 인수를 호출 시점에 평가합니다. 스레드 풀과 개별 스레드의 비용은 다릅니다.

**실행 결과**

```text
36
49
```

## 36이 먼저 나오는 이유

`async Square(N)`은 호출 시점의 인수 6을 넘겨 작업을 시작합니다. Job은 나중에 결과를 받을 future입니다. 본문에서 N을 7로 바꿔도 이미 전달한 인수는 바뀌지 않습니다. await가 결과 36을 읽은 뒤 현재 N을 직접 계산하므로 다음 줄에 49가 나옵니다.

블록 형식인 `async begin ... end`는 바깥 지역 변수를 참조로 잡습니다. 두 스레드가 같은 값을 변경할 수 있으므로 호출 형식과 같은 결과를 기대하면 안 됩니다.

## 폼에서 쓸 때

- await는 기다리는 동안 현재 스레드를 멈춥니다. 버튼 이벤트 안에서 오래 기다리면 창도 응답하지 않습니다.
- 작업 스레드에서 폼의 컨트롤을 직접 수정하지 마세요. 주 스레드로 보내는 sync 작업과 주 스레드의 대기가 서로를 기다리지 않도록 설계합니다.
- 작업에서 발생한 예외는 await에서 전달되므로 결과를 읽는 부분도 예외 처리 범위에 넣습니다.
- async마다 작업 스레드가 생깁니다. 작은 계산을 대량으로 처리할 때는 [병렬 반복](pascal-workers.md)을 검토하세요. 이 실습은 Windows용입니다.

[lumiPascal 전체 목차](lumipascal.md)
