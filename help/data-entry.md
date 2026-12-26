# 입력 화면

전표나 명세를 입력하는 화면에서 자주 쓰는 부품입니다. 금액 입력 칸, 고르면 바로 확정되는 그리드 콤보, 다시 조회해도 남는 그리드 체크, 확인 단추를 누를 때의 검증을 다룹니다.

## 금액 입력 칸

`TAmountEdit`는 정수 금액을 받습니다. 팔레트의 **Additional**에 있습니다. 숫자만 받고 천 단위마다 쉼표를 넣어 오른쪽에 붙여 보입니다. 쉼표는 치는 동안에도 붙어 있고 캐럿은 같은 숫자 뒤에 머뭅니다.

```pascal
edtAmount.Value := 1234567;              // 1,234,567
if edtAmount.IsEmpty then                // 빈 칸. 0을 넣은 칸과 다릅니다.
  ShowMessage('금액을 넣으십시오');
Total := Total + edtAmount.ValueOr(0);   // 빈 칸이면 0
```

| 속성과 메서드 | 뜻 |
|---|---|
| `Value` | 금액(`Int64`). 빈 칸은 0으로 읽힙니다. |
| `IsEmpty` | 숫자가 하나도 없으면 True. `0`을 넣은 칸은 False입니다. |
| `ValueOr(AEmpty)` | 빈 칸이면 `AEmpty`, 아니면 `Value` |
| `AllowNegative` | 사용자가 음수를 넣을 수 있는지 정합니다. 기본은 False입니다. 켜면 `-`를 칠 때마다 부호가 바뀝니다. 꺼져 있어도 코드로 넣은 음수는 그대로 보이고 읽힙니다. |
| `Clear` | 칸을 비웁니다. `Value := 0`은 `0`을 넣습니다. |

붙여 넣은 글에서는 숫자만 남깁니다. 쉼표, 공백, 통화 글자는 버리고 소수점 아래는 자릅니다. `Text`에는 쉼표가 들어 있으므로 값은 `Value`로 읽습니다. 18자리까지 받습니다.

`TDbAmountEdit`는 같은 칸을 필드에 연결한 것입니다. 팔레트의 **Data Controls**에 있고 `DataSource`와 `DataField`를 정합니다. 빈 칸은 NULL로 저장합니다.

소수나 범위, 증감 단추가 필요하면 `TSpinEdit`를 씁니다.

## 그리드 콤보: 고르면 확정

콤보 칸(`ekCombo`, `ekDropDown`)은 목록에서 고른 뒤 Enter를 한 번 더 눌러야 확정됩니다. 컬럼의 `CommitOnPick`을 켜면 고르는 것으로 편집이 끝납니다.

```pascal
Grid1.Columns[2].EditorKind := ekCombo;
Grid1.Columns[2].CommitOnPick := True;
```

- 목록의 줄을 마우스로 누르면 그 값으로 확정하고 그 칸에 머뭅니다.
- 목록이 열린 채 Enter를 누르면 목록을 닫고 확정한 뒤 다음 칸으로 옮깁니다. 이름을 쳐 넣고 Enter 한 번이면 됩니다.

목록이 닫힌 채 방향키로 값을 넘기는 것은 확정이 아닙니다.

## 그리드 체크를 키로 기억

체크 열(`ekCheckBox`)의 체크는 셀 값이라 다시 조회하면 사라집니다. 컬럼의 `CheckKeyColumn`에 키가 든 컬럼의 번호를 주면 체크를 그 행의 키로 기억합니다. 행을 모두 다시 채워도 같은 키의 행은 체크된 채 나옵니다.

```pascal
var Check := Grid1.Columns[0];
Check.EditorKind := ekCheckBox;
Check.CheckMode := cmAlways;          // 조회 전용 그리드에서도 체크
Check.ShowHeaderCheckBox := True;     // 머리글의 전체 선택
Check.CheckKeyColumn := 1;            // 1번 컬럼의 값이 키
Check.CheckOnSpace := True;           // 어느 칸에서든 Space로 체크

for var Key in Check.CheckedKeys do   // 체크된 행의 키
  DeleteEntry(Key);
Check.ClearCheckedKeys;
```

| 컬럼의 속성과 메서드 | 뜻 |
|---|---|
| `CheckKeyColumn` | 키가 든 컬럼의 번호. 기본은 -1(기억하지 않음)입니다. |
| `CheckOnSpace` | 다른 열에 포커스가 있어도 Space로 그 행을 체크합니다. 기본은 False입니다. |
| `CheckedKeys` | 체크된 행의 키. 지금 그리드에 있는 행만 행 순서대로 돌려줍니다. |
| `SetCheckedKeys(AKeys)` | 체크를 이 키들로 바꿉니다. |
| `ClearCheckedKeys` | 체크를 모두 지웁니다. |
| `KeyChecked[AKey]` | 키 하나의 체크를 읽고 씁니다. |
| `ForgetAbsentCheckedKeys` | 지금 그리드에 없는 키의 체크를 잊습니다. |

키가 빈 행은 체크할 수 없습니다. 합계 행의 키를 비워 두면 머리글의 전체 선택에서도 빠집니다. 키가 있는 행을 막으려면 그리드의 `OnCanCheck`를 씁니다.

조회 조건을 바꿔 목록에서 사라진 행의 체크는 기억은 하지만 `CheckedKeys`에는 나오지 않습니다. 그 행이 다시 나오면 체크도 돌아옵니다. 이것을 바라지 않으면 조회한 뒤 `ForgetAbsentCheckedKeys`를 부릅니다.

사용자가 체크를 바꾸면 그리드의 `OnCheckChange`가 한 번 옵니다. 머리글로 전체를 바꿔도 한 번입니다. 고른 건수를 보이거나 단추를 켜고 끄는 데 씁니다. 코드로 바꾼 것은 알리지 않습니다.

키로 기억하는 체크는 실행 취소와 변경 추적에 남지 않습니다.

## 날짜가 없을 수 있는 칸

`TDateTimePicker`의 `ShowCheckbox`를 켜면 날짜 앞에 체크 상자가 생깁니다. 끈 상자는 값이 없다는 뜻이고, `Checked`는 언제나 `IsEmpty`의 반대입니다.

```pascal
dtpDue.ShowCheckbox := True;
dtpDue.Checked := False;                // 날짜 없음. dtpDue.IsEmpty = True
```

상자는 클릭이나 Space로 켜고 끕니다. 꺼져 있는 동안 날짜는 흐리게 보이고 키, 휠, 위/아래 단추로 바뀌지 않습니다. 달력에서 날짜를 고르거나 코드로 날짜를 넣으면 켜집니다. 사용자가 바꾸면 `OnChange`가 나고, 코드로 바꾸면 나지 않습니다.

`TDbDateTimePicker`에서는 끈 상자가 필드의 NULL입니다. NULL인 레코드에서는 상자가 꺼지고 칸이 줄표로 보입니다.

`DateMode`가 `dmUpDown`이면 달력 단추 대신 위/아래 단추로 고른 칸(연, 월, 일)을 올리고 내립니다. `Kind`가 `dtkTime`이면 원래 달력이 없으므로 `DateMode`는 아무것도 바꾸지 않습니다.

## 확인 전에 검증

모달 폼의 `OnValidate`에 규칙을 쓰면 확인이나 예로 닫히기 직전에 불립니다. `AError`를 채우면 폼이 닫히지 않고 그 글을 `AFocus` 칸의 말풍선으로 보인 뒤 그 칸에 포커스를 줍니다. `AFocus`를 주지 않으면 경고 상자로 알립니다.

```pascal
procedure TEntryDialog.FormValidate(Sender: TObject; var AError: string; var AFocus: TWinControl);
begin
  if edtAmount.IsEmpty then
  begin
    AError := '금액을 넣으십시오';
    AFocus := edtAmount;
  end;
end;
```

`TDialogFooter`의 확인 단추, 기본 단추의 Enter, 코드의 `ModalResult := mrOk`가 모두 이 검증을 지납니다. 취소, 닫기(X), Esc는 묻지 않습니다.

칸 하나의 규칙(`Required`, `Rule`, 칸의 `OnValidate`)이 먼저 평가되고 모두 통과했을 때 폼의 `OnValidate`가 불립니다. 칸의 규칙만 있으면 `OnValidate` 없이 단추의 `Validates`를 켭니다.

`Required`를 켠 칸(`TEdit`, `TComboBox`, `TMemo`, `TDateTimePicker` 등)은 테두리가 필수 색(테마 토큰 `required.border`)이 됩니다. 값이 있어도, 포커스 중에도 그대로이고, 검증에 걸린 칸은 오류 색이 대신하며, 비활성 칸에는 표시하지 않습니다. 날짜 칸은 값을 비웠을 때(`IsEmpty`) 필수 검증에 걸립니다.

```pascal
Footer.BtnOK.Validates := True;
```

닫지 않고 저장만 하는 단추에서는 `ValidateAccept`를 직접 부릅니다. 같은 검증을 하고 통과하면 True를 돌려줍니다.

## 금액 계산에서 1원이 틀리는 까닭

금액이 1원씩 어긋나는 일은 대개 아래 다섯 가지 중 하나다. 셈은 `System.Decimals` 의 `TDecimal` 로 하면 자릿수를 잃지 않지만,
어디에서 단수를 처리할지는 여전히 업무가 정한다. 아래 요율은 셈을 보이려는 예일 뿐이다.

**요율을 `Currency` 에 담았다.** `Currency` 는 소수 넷째 자리까지다. 요율 0.12345 는 0.1235 가 되고, 천만 원에 곱하면
1,234,500 이 아니라 1,235,000 이 나온다. 요율은 `TDecimal` 에 담고, DB 에서는 소수 자리가 넉넉한 열에 둔다.

**먼저 나누고 나중에 곱했다.** 나눗셈은 끝나지 않을 수 있어 그 자리에서 잘린다. 곱셈을 먼저 하고 나눗셈은 한 번만 마지막에 한다.

```pascal
Amount := Base * Days / 31;          // Base / 31 * Days 가 아니다
```

**중간마다 단수를 처리했다.** 단수 처리는 법령이나 업무가 정한 자리에서만 한다. 규칙은 코드 곳곳에 `Round(…)` 로 흩어 놓지 말고
이름을 붙여 한 곳에 둔다. 환급처럼 음수가 되는 금액은 버림이 0 쪽(`drDown`)인지 작은 쪽(`drFloor`)인지도 정해야 한다.

```pascal
const
  // 규칙의 이름만 여기저기서 쓴다
  TaxRuleText = '10 Down';           // 10원 미만 버림(0 쪽)
...
TaxRule := TRoundingRule.Parse(TaxRuleText);
Tax := (Base * Rate).Round(TaxRule);
```

**항목마다 처리한 값의 합과, 합을 처리한 값을 견주었다.** 1,000원을 셋으로 나눠 원 미만을 버리면 333원씩, 합은 999원이다.
합이 맞아야 하는 자리에서는 나눠 갖게 한다. 남는 단수를 어느 몫에 붙일지도 고를 수 있다.

```pascal
Shares := Total.Allocate([1, 1, 1], TRoundingRule.WonDown);           // 334, 333, 333
Shares := Total.Allocate([1, 1, 1], TRoundingRule.WonDown, arLast);   // 333, 333, 334
Total.SplitVat(Supply, Tax);                                          // 공급가액 + 세액 = 합계
```

**화면에 보이는 값과 든 값이 달랐다.** 서식이 1,234.4 를 1,234 로 보이면, 화면의 수를 더한 값과 저장된 수를 더한 값이 다르다.
화면에 보일 값으로 셈해야 한다면 먼저 `Round` 하고 그 값을 저장한다. DB 도 열의 자릿수에 맞춰 말없이 반올림하므로,
`NUMERIC(15,2)` 에 그대로 들어가는지 `Value.Fits(15, 2)` 로 묻거나 `CheckFits` 로 막는다.
