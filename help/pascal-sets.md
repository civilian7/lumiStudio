# 열거형과 집합 연산

사용자 권한을 `Boolean` 변수 여러 개 대신 권한 집합 하나로 관리합니다. 권한 하나가 있는지 확인하는 경우와 필수 권한을 모두 갖췄는지 검사하는 경우를 구분합니다.

## 집합 연산

| 구문 | 의미 |
|---|---|
| `CanEdit in User` | 편집 권한이 있으면 참입니다. |
| `Required <= User` | 필수 권한이 모두 포함되어 있는지 확인합니다. 추가 권한은 허용합니다. |
| `A + B, A * B, A - B` | 각각 합집합, 교집합, 차집합을 반환합니다. 결과를 대입하기 전에는 A가 바뀌지 않습니다. |
| `Include(User, CanEdit)` | `User`에 권한을 추가합니다. `Exclude`는 해당 권한을 제거합니다. |

## 실행 예제

[콘솔 프로젝트](lumipascal.md)의 프로그램 소스를 다음 코드로 교체하세요.

```pascal
program Rights;
type
  TRight = (CanRead, CanEdit, CanPrint);
  TRights = set of TRight;
var
  User, Required: TRights;
begin
  User := [CanRead, CanPrint];
  Required := [CanRead, CanEdit];
  WriteLn(Ord(Required <= User));
  Include(User, CanEdit);
  WriteLn(Ord(Required <= User));
  User := User - [CanPrint];
  WriteLn(Ord(CanPrint in User));
end.
```

**실행 결과**

```text
0
1
0
```

## 집합과 배열의 차이

처음에는 `CanEdit`가 빠져 있어 0입니다. 편집 권한을 추가하면 출력 권한까지 있어도 부분집합 검사는 1입니다. 마지막에 출력 권한을 제거해도 필수 권한은 유지됩니다.

`Required <= User`를 `Required = User`로 바꿔 보세요. 두 번째 검사도 0이 됩니다. 등호는 양쪽 원소가 모두 같아야 참입니다. 빈 집합은 []로 표현하며 모든 집합의 부분집합입니다.

집합에는 순서와 중복이 없습니다. 상품별 주문 수량처럼 중복 횟수가 중요하면 배열이나 딕셔너리를 사용하세요. 열거형의 순번을 외부 파일에 저장했다면 선언 순서를 바꿀 때 기존 데이터의 의미도 확인하세요.

**관련 문서**　[정적 배열, 동적 배열과 복사](pascal-arrays.md) · [lumiPascal 전체 목차](lumipascal.md)
