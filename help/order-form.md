# 실전 예제 • 주문 금액 계산기 만들기

단가와 수량으로 주문 금액을 계산합니다. [첫 프로젝트](first-project.md)와 같은 방법으로 `OrderDemo`라는 새 VCL 폼 애플리케이션을 만듭니다. 실습 데이터는 저장하지 않습니다.

## 화면 구성

1. 폼에 TEdit 두 개를 위아래로 놓습니다. 위 칸은 단가(Edit1), 아래 칸은 수량(Edit2)입니다. 각 Text를 비웁니다.
2. TButton 하나와 TLabel 하나를 놓습니다. Button1.Caption을 `Calculate`, Label1.Caption을 `Total`로 정합니다. 결과가 길어질 수 있으므로 라벨 오른쪽에 여백을 둡니다.
3. 입력 칸 왼쪽에 안내 라벨 두 개를 추가해 Caption을 각각 `Price`, `Quantity`로 설정합니다. 결과 라벨의 Name이 Label1인지 다시 확인합니다.
4. 버튼을 두 번 클릭합니다. 유닛의 uses에 System.SysUtils가 없다면 추가합니다. 생성된 클릭 처리기의 begin과 end 사이에 아래 코드를 넣습니다.

```pascal
  var Price, Qty: Integer;
  if not TryStrToInt(Edit1.Text, Price) or
     not TryStrToInt(Edit2.Text, Qty) then
  begin
    Label1.Caption := 'Enter whole numbers';
    Exit;
  end;
  if (Price < 0) or (Qty < 1) then
  begin
    Label1.Caption := 'Check price and quantity';
    Exit;
  end;
  Label1.Caption := 'Total = ' + IntToStr(Int64(Price) * Qty);
```

정수로 읽을 수 없는 값은 첫 검사에서 걸러냅니다. 가격이 음수이거나 수량이 1보다 작으면 계산하지 않습니다. 곱하기 전에 단가를 Int64로 변환하므로 두 32비트 정수의 곱이 큰 경우도 처리합니다.

## 결과 검증

**Ctrl+Shift+F9**로 실행해 각 행을 차례로 입력하고 매번 Calculate를 누릅니다.

| 단가 | 수량 | 기대하는 표시 |
|---|---|---|
| 1200 | 3 | Total = 3600 |
| 0 | 1 | Total = 0 |
| 5 | 0 | Check price and quantity |
| 빈 칸 | 3 | Enter whole numbers |
| 100000 | 100000 | Total = 10000000000 |

[![단가 1200과 수량 3을 입력하면 결과 라벨에 Total = 3600이 표시됩니다.](assets/order.png)](assets/order.png)

*단가 1200과 수량 3을 입력하면 결과 라벨에 Total = 3600이 표시됩니다.*

[![수량을 0으로 바꾸면 이전 합계가 사라지고 입력 확인 문구가 나옵니다.](assets/invalid.png)](assets/invalid.png)

*수량을 0으로 바꾸면 이전 합계가 사라지고 입력 확인 문구가 나옵니다.*

오류 뒤 정상 값을 넣어 결과가 다시 금액으로 바뀌는지도 확인합니다. 이전 금액이 남으면 두 Exit 앞에 라벨을 갱신하는 줄이 있는지 봅니다. [디버깅](debugging.md)으로 Price와 Qty를 확인하거나 [단위 테스트](unit-testing.md)로 계산 규칙을 검증하세요.
