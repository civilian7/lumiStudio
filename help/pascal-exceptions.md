# 예외 발생, 처리와 다시 전달하기

주문 수량을 검증하면서 오류가 발생해도 종료 처리를 실행합니다. 예외가 발생한 함수와 예외를 처리하는 호출자 사이에서 실행 순서를 추적합니다.

## 예외 처리 구문

| 구문 | 의미 |
|---|---|
| `raise EArgumentException.Create(...)` | 예외 객체를 생성해 현재 실행 흐름을 중단합니다. |
| `try … finally … end` | 정상 종료와 예외 발생 모두에서 정리 코드를 실행합니다. |
| `try … except … end` | 일치하는 예외를 처리합니다. 처리되지 않은 예외는 호출 스택을 따라 전달됩니다. |
| `raise;` | 예외 처리 블록 안에서 현재 예외를 다시 전달합니다. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)의 프로그램 소스를 다음 코드로 교체하세요.

```pascal
program Validation;
uses System.SysUtils;

procedure Check(Qty: Integer);
begin
  try
    if Qty <= 0 then
      raise EArgumentException.Create('invalid quantity');
    WriteLn('accepted');
  finally
    WriteLn('finished');
  end;
end;

begin
  try
    Check(0);
  except
    on E: EArgumentException do WriteLn(E.Message);
  end;
  Check(1);
end.
```

**실행 결과**

```text
finished
invalid quantity
accepted
finished
```

## finished가 먼저 출력되는 이유

`Check(0)`은 `accepted`를 출력하기 전에 예외를 발생시킵니다. 함수의 `finally`가 먼저 `finished`를 출력합니다. 그다음 호출자의 on E 절에서 예외 메시지를 출력합니다. `Check(1)`은 정상 경로로 진행해 `accepted`와 `finished`를 차례로 출력합니다.

첫 호출을 `Check(2)`로 바꿔 보세요. 두 번 모두 `accepted`와 `finished`가 출력됩니다. 예외 처리와 정리를 한 루틴에서 모두 해야 하면 `try … finally`를 안쪽에 두고 `try … except`로 감싸면 정리한 뒤 예외를 처리할 수 있습니다.

처리할 수 있는 예외만 선택하세요. 로그만 기록하고 상위 호출자가 실패를 알아야 한다면 처리 블록에서 `raise;`를 실행합니다. `finally`에서 새 예외를 발생시키면 원래 오류가 가려질 수 있습니다.

**관련 문서**　[예외 필터와 호출 위치 기록하기](pascal-failures.md) · [lumiPascal 전체 목차](lumipascal.md)
