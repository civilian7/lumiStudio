# 연산자 우선순위와 논리식

결제한 고객이나 직원에게 접근 권한을 주되 차단된 사용자는 제외합니다. 괄호 위치가 달라지면 차단된 고객에게도 접근 권한을 줄 수 있습니다.

## 우선순위가 높은 순서

| 구문 | 의미 |
|---|---|
| `not, 단항 +와 -` | 값 하나에 적용합니다. `not Blocked`는 차단 여부를 반대로 바꿉니다. |
| `*, /, div, mod, and, shl, shr` | 곱셈 그룹입니다. `and`가 `or`보다 먼저 적용됩니다. |
| `+, -, or, xor` | 덧셈 그룹입니다. 같은 우선순위의 이항 연산은 일반적으로 왼쪽부터 묶입니다. |
| `=, <>, <, <=, >, >=, in, is` | 비교 결과는 `Boolean`입니다. 범위 검사는 `(N >= 1) and (N <= 9)`로 작성하세요. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)의 프로그램 소스를 다음 코드로 교체하세요.

```pascal
program Eligibility;
var
  Paid, Staff, Blocked: Boolean;
begin
  Paid := True;
  Staff := False;
  Blocked := True;
  WriteLn(Ord(Paid or Staff and not Blocked));
  WriteLn(Ord((Paid or Staff) and not Blocked));
  WriteLn(2 + 3 * 4, ' ', (2 + 3) * 4);
end.
```

**실행 결과**

```text
1
0
14 20
```

## 차단 조건이 적용되는 범위

`Ord`는 `False`를 0, `True`를 1로 출력할 수 있게 변환합니다. 첫 식은 `Paid or (Staff and not Blocked)`로 해석합니다. `Paid`가 참이므로 차단 여부와 관계없이 1입니다.

둘째 식은 고객과 직원을 먼저 묶고 두 그룹 모두에 차단 조건을 적용합니다. `Blocked`를 `False`로 바꾸면 두 식 모두 1입니다. 마지막 줄의 14와 20도 같은 원리로 계산 순서가 바뀐 결과입니다.

괄호는 연산을 묶습니다. 두 함수의 실행 순서까지 제어해야 한다면 호출 결과를 각각 별도 문장에서 변수에 저장하세요. 정수에 적용한 `and`와 `or`는 비트 연산이므로 `Boolean` 조건과 구분합니다.

**관련 문서**　[조건식, match와 반복 간격](pascal-choices.md) · [lumiPascal 전체 목차](lumipascal.md)
