# 입력 화면

전표나 명세를 입력하는 화면에서 자주 쓰는 부품입니다. 금액 입력 칸, JSON으로 채우는 콤보 상자와 목록 상자, 고르면 바로 확정되는 그리드 콤보, 다시 조회해도 남는 그리드 체크, 확인 버튼을 누를 때의 검증을 다룹니다.

## 숫자 입력 칸

`TNumberEdit`는 정수, 실수, 통화를 받습니다. 팔레트의 **Additional**에 있습니다. 치는 동안 천 단위마다 쉼표가 붙고 캐럿은 같은 숫자 뒤에 머뭅니다. 값은 십진수 그대로 들고 있어서 19자리 정수도, 0.1을 여러 번 더한 값도 틀리지 않습니다.

```pascal
edtPrice.NumberKind := nkCurrency;
edtPrice.MinValue := '0';                // 비우면 한도가 없습니다. '0'은 0이 한도입니다.
edtPrice.Value := 1234567;               // 1,234,567
if not edtPrice.IsEmpty then             // 빈 칸은 0을 넣은 칸과 다릅니다.
  Total := Total + edtPrice.AsCurrency * Count;
```

| `NumberKind` | 받는 수 |
|---|---|
| `nkInteger` | 정수. `Int64`의 범위 전부(19자리). 기본입니다. |
| `nkFloat` | 실수. 유효 숫자 15자리까지 |
| `nkCurrency` | 소수 넷째 자리까지, `Currency`의 범위 전부 |
| `nkDecimal` | 정수와 소수를 합쳐 64자리까지 |

**값 읽기.** `Value`는 `TDecimal`입니다. 다른 타입이 필요하면 `AsInteger`, `AsFloat`, `AsCurrency`, `AsVariant`(빈 칸은 `Null`)를 씁니다. 그 타입에 담기지 않는 값을 읽으면 자르지 않고 예외가 납니다. 빈 칸에 다른 값을 쓰려면 `ValueOr(…)`를 부릅니다.

**소수.** 정수 칸에 친 `1234.5`나 `DecimalPlaces`보다 긴 소수는 반올림하거나 버리지 않고 친 그대로 둡니다. 까닭을 바로 보이고, 고칠 때까지 Tab이나 Enter로 칸을 떠날 수 없습니다. 그동안 `Value`는 마지막으로 맞았던 값이고 `ValidateInput`은 False입니다. 끝의 0은 세지 않으므로 `1234.00`은 1,234입니다. 붙여 넣은 수도 같습니다. 식과 계산기가 셈한 결과만 `Rounding`대로 반올림합니다. 칸을 떠나면 모자란 자리를 0으로 채우고, `PadDecimals`를 끄면 채우지 않습니다. 코드나 데이터가 넣은 값은 반올림하지 않습니다. 보이는 자릿수보다 소수가 많으면 줄여 보이고 `HasHiddenDecimals`가 True가 됩니다. 사용자가 고치지 않고 지나간 칸의 값은 바뀌지 않습니다.

**잘못 친 기호.** `1,5`나 `12-5`, `1.2.5`처럼 수가 아닌 것도 친 그대로 두고 칸을 떠날 때 알립니다. 쉼표는 직접 쳐도 되지만 세 자리마다 있어야 합니다. 칸에 담기지 않게 긴 수도 뒷자리를 버리지 않고 오류로 보입니다.

**음수.** `-`를 칠 때마다 부호가 바뀝니다. 칸 전체를 고른 채로 치면 새로 시작합니다. `AllowNegative`를 끄면 음수를 치거나 붙여 넣을 수 없습니다. `NegativeStyle`은 칸을 떠난 뒤 `(1,234)`로 보이게 하고, `UseNegativeColor`는 오류 색으로 보이게 합니다. 색은 스타일시트의 `TNumberEdit::negative`로 바꿀 수 있습니다.

**범위.** 치는 동안에는 막지 않습니다. 칸을 떠날 때 범위 밖이면 값은 그대로 두고 오류로 보입니다. `RangeAction := raClamp`이면 가까운 끝값으로 바꿉니다.

**앞뒤 글.** `Prefix`와 `Suffix`(`₩`, `원`, `%`, `kg`)는 보이기만 합니다. 캐럿이 들어가지 않고 값과 복사한 글에도 들지 않습니다. `UseCurrencySymbol`은 로캘의 통화 기호를 씁니다. `%`도 보이기만 합니다. 10을 친 칸은 `10%`로 보이고 값은 10입니다. 0.1이 아닙니다.

**붙여 넣기와 복사.** `₩1,234,500원`, `(1,234.50)`, 전각 숫자, 앞뒤의 공백과 줄바꿈을 읽습니다. 수로 읽을 수 없으면 원래 값을 두고 까닭을 보입니다. 복사한 글에는 쉼표가 없어 엑셀에 붙이면 수가 됩니다. 보이는 대로 복사하려면 `CopyFormat := ncAsShown`으로 바꿉니다.

**식.** 빈 칸이나 전체를 고른 칸에서 `=`로 시작하면 식을 칩니다. `=1200*3+500`을 치고 Enter나 Tab을 누르거나 칸을 떠나면 4,100이 됩니다. 셈은 `TMathExpression`이 십진으로 하고, 결과는 `DecimalPlaces`로 반올림한 뒤 친 수처럼 범위를 봅니다. 다 셈할 때까지 `Value`는 치기 전의 값이고 `OnChange`도 나지 않습니다. 틀린 식이면 값을 그대로 두고 칸에 머물며 까닭을 보입니다. 마우스로는 칸을 떠날 수 있지만 식과 오류가 남고 `ValidateInput`이 False입니다. Esc는 식을 버립니다. `KeyEntry`를 끈 폼에서는 첫 Enter로 값을 보이고 다음 Enter로 기본 버튼을 누릅니다. 식을 받지 않으려면 `AllowExpression`을 끕니다.

**계산기.** 계산기 버튼이나 F4, Alt+아래로 엽니다. `ShowCalculator`를 끄면 버튼만 없어지고 두 키로는 그대로 열립니다. 계산기를 아예 쓰지 않으려면 `AllowCalculator`를 끕니다. 지금 값에서 시작하고 `=`이나 Enter로 칸에 넣으며, Esc를 누르면 원래 값이 남습니다. 판에 버튼이 없는 `%`도 자판으로 칠 수 있습니다. `1200+10%=`은 1320입니다.

**키.** Ctrl+위와 Ctrl+아래는 값을 `Increment`만큼 바꿉니다. Ctrl 없는 위아래 화살표와 PageUp, PageDown은 값을 바꾸지 않고 폼에 넘깁니다. 다음 칸으로 가려다 금액을 바꾸는 일을 막기 위해서입니다. 증감 버튼(`ShowSpinButtons`)를 켠 칸에서는 화살표가 `Increment`만큼, PageUp과 PageDown이 `PageIncrement`만큼 바꿉니다. 빈 칸은 0에서 시작하므로 처음 Ctrl+위를 누르면 1, Ctrl+아래를 누르면 -1이 되고, `AllowNegative`를 끈 칸에서는 0이 됩니다. 범위가 있으면 그 안으로 맞춥니다. 증감 버튼과 마우스 휠(`UseMouseWheel`)은 기본으로 꺼져 있습니다. `UnitKeys`를 켜면 `1.5`를 치고 만 키를 눌러 15,000을 넣습니다.

**읽은 글.** `ReadingLabel`에 라벨을 정하면 금액을 `일백이십삼만 사천오백원`으로 적어 줍니다. `ReadingHint`는 힌트로 보입니다.

`TDBNumberEdit`는 같은 칸을 필드에 연결한 것입니다. 팔레트의 **Data Controls**에 있습니다. 종류와 소수 자릿수, 범위를 필드에서 가져오고, 칸에 직접 정한 것이 있으면 그것을 씁니다. NULL은 빈 칸입니다.

숫자를 받는 컨트롤은 여럿입니다. 새 화면에는 `TNumberEdit`를 쓰십시오.

| 컨트롤 | 다른 점 |
|---|---|
| `TNumberEdit` | 정수, 실수, 통화. 빈 칸과 0을 가르고, 범위 밖 값을 오류로 보입니다. |
| `TSpinEdit` | 증감 버튼이 있는 작은 수. 비우면 0이고, 범위 밖 값은 끝값으로 바꿉니다. 범위는 델파이처럼 `Min`과 `Max`가 같으면 없고, 처음에는 둘 다 0입니다. 하나만 정하면 다른 쪽은 0입니다. 다만 0보다 큰 `Min`만 정하면 위쪽 한계가 없습니다(델파이는 모든 값을 0으로 만듭니다). 0에서 멈추게 하려면 `Max`도 정합니다(예: `Max = 100`). `DecimalPlaces`보다 긴 소수는 `TNumberEdit`처럼 떠날 때 막습니다. 값은 `Double`입니다. |
| `TCalcEdit` | 계산기가 있는 옛 칸. 쓰면 컴파일러가 `TNumberEdit`를 권합니다. 빈 칸이 없고 치는 동안 쉼표가 붙지 않습니다. 값은 `Double`입니다. |
| `NumbersOnly`를 켠 `TEdit` | 우편번호, 전화번호처럼 셈하지 않는 번호. 글입니다. 붙여 넣은 `010-1234-5678`은 구분 글자를 떼고, `1234.50`이나 `-5`처럼 떼면 다른 수가 되는 글은 받지 않고 까닭을 보입니다. |

## IP 주소 입력 칸

`TIPEdit`는 IPv4 주소를 네 칸으로 나누어 받습니다. 팔레트의 **Additional**에 있습니다.

**치기.** 점이나 스페이스를 치면 다음 칸으로 가고 그 칸이 모두 선택됩니다. 세 자리를 채우거나 `26`처럼 더 칠 수 없는 값이 되면 저절로 넘어갑니다. 이때 습관으로 점을 이어 쳐도 한 칸을 더 건너뛰지 않습니다. 화살표와 Backspace, Delete는 칸의 경계를 넘고, Home과 End, Ctrl+왼쪽과 Ctrl+오른쪽은 주소의 처음과 끝으로 갑니다. Tab은 다음 컨트롤로 갑니다. 한글 입력 상태에서도 숫자가 들어갑니다.

**255보다 큰 수.** 255로 바꾸지 않습니다. 친 그대로 두고 바로 오류로 보이며, 고칠 때까지 Tab이나 Enter로 떠날 수 없습니다.

**일부만 찬 주소.** 칸을 떠날 수는 있지만 오류로 보이고 `ValidateInput`이 False입니다. 폼의 기본 버튼도 눌리지 않습니다. `Text`는 `192.168..`처럼 점을 그대로 둔 글이어서 주소로 읽히지 않습니다. 네 칸이 모두 비면 `Text`는 빈 문자열입니다.

**앞의 0.** `010`은 `10`이 됩니다. 0으로 시작하는 수를 8진수로 읽는 프로그램이 있기 때문입니다.

**붙여 넣기와 복사.** `192.168.0.1` 같은 주소 전체를 붙이면 네 칸이 모두 바뀝니다. 앞뒤의 공백은 무시합니다. 세 자리까지의 수는 지금 칸에만 들어갑니다. 포트나 `/24`가 붙은 글처럼 주소가 아닌 것은 받지 않고 까닭을 보입니다. 복사와 잘라내기는 따로 고른 글이 없으면 주소 전체를 가져갑니다.

```pascal
if IPEdit1.IsEmpty then                    // 네 칸이 모두 비었다. 0.0.0.0은 빈 것이 아니다
  UseDefault
else if IPEdit1.TryGetAddress(Address) then  // Cardinal. 192.168.0.1은 $C0A80001
  Connect(TIpAddress.FromUInt32(Address));   // Net.IpUtils

IPEdit1.Text := '10.0.0.1';
IPEdit1.Octets[3] := 20;                   // 10.0.0.20
```

`Address`도 같은 값이지만 주소가 다 차지 않았으면 `EConvertError`가 납니다. `Text`에 주소가 아닌 글을 넣어도 같은 예외가 나고 원래 값이 남습니다. IPv6 주소는 받지 않습니다.

## 콤보 상자와 목록 상자를 JSON으로 채우기

서버가 준 코드 목록을 `LoadFromJson` 한 번으로 넣습니다. `TComboBox`, `TListBox`와 그 데이터 판이 같은 규칙을 씁니다.

```pascal
Combo1.LoadFromJson('["서울","부산"]');
Combo1.LoadFromJson('[{"name":"서울","value":"02"},{"name":"부산","value":"051","icon":"star"}]');
Combo1.LoadFromJson(Response, 'codeName', 'id');        // 이름 키와 값 키. 넷째 인자는 아이콘 키
ListBox1.LoadFromJson(Reply.A['codes'], 'codeName', 'id');  // 이미 읽은 TJsonArray

Combo1.SelectedValue := '051';                          // 값으로 고르기
Code := Combo1.SelectedValue;
```

| JSON | 들어가는 것 |
|---|---|
| 문자열만 있는 항목 | 이름과 값이 모두 그 문자열 |
| 이름 | 문자열이나 숫자. 키가 없거나 `null`이면 몇 번째 항목인지 알리는 예외 |
| 값 | 문자열, 숫자, `true`와 `false`. `null`은 빈 문자열 |
| 값 키가 없는 항목 | 이름이 값입니다. `value`가 아닌 값 키를 정했을 때는 예외입니다. |
| 아이콘 | 등록된 아이콘의 이름. 없거나 `null`이면 아이콘이 없습니다. |

키는 대소문자를 가리고, 다른 키는 보지 않습니다. JSON 글에서 읽은 숫자는 적힌 그대로 들어갑니다(`1.50`, 스무 자리 정수). `TJsonArray`에는 적힌 글자가 남아 있지 않아 `1.50`은 `1.5`가 되고, 정확히 담지 못하는 큰 수는 예외입니다.

JSON이 틀렸거나 모양이 다르면 `EJsonException`이 나고 있던 목록과 선택은 그대로 남습니다.

목록을 바꿔도 고른 항목의 **값**이 새 목록에 있으면 그 항목이 골라져 있습니다. 없으면 선택이 풀립니다. 목록 상자에서 여럿 고른 항목과 체크한 항목도 값으로 다시 찾습니다. `OnChange`, `OnSelect`, `OnCheckClick`은 나지 않습니다. `csDropDown` 콤보에 직접 친 글은 그대로 둡니다.

`SelectedValue`에 없는 값을 넣으면 선택이 풀리고 콤보의 글도 비워집니다. 전 선택을 지키려면 `SelectByValue`를 쓰고 결과가 False인지 봅니다. 데이터 콤보에서 코드로 고른 값은 필드에 쓰이지 않습니다.

폼 파일에는 콤보의 이름만 적힙니다. 값은 코드에서 넣습니다.

## Enter와 Esc

Enter와 Esc는 입력 칸이 먼저 받고, 그 칸에서 할 일이 없으면 폼의 기본 버튼과 취소 버튼으로 갑니다.

| 있는 곳 | Enter | Esc |
|---|---|---|
| 날짜 칸 | 치던 숫자를 값으로 넣고 기본 버튼으로 갑니다. 없는 날짜나 네 자리가 안 되는 연도면 소리를 내고 앞의 값으로 되돌리며, 버튼은 누르지 않습니다. | 취소 버튼 |
| 편집 중인 그리드 칸(날짜와 체크 포함) | 확정 | 그 칸의 편집만 취소 |
| 검색 칸 | 글자가 있고 `OnSearch`나 `OnSearchKeyDown`이 있으면 검색 | 취소 버튼. 폼에 없으면 글자 지우기(`EscClears`) |
| 태그 칸 | 글자가 있으면 태그로 확정. 칸을 떠나도 확정됩니다. | 취소 버튼 |
| 메모 | 줄바꿈. `WantReturns`를 끄면 기본 버튼으로 가고 줄은 Ctrl+Enter로 바꿉니다. | 취소 버튼 |
| 목록이 열린 콤보 | 화살표로 고른 줄을 넣습니다. 직접 입력하는 콤보에서 화살표를 쓰지 않았으면 친 글자를 그대로 둡니다. 친 글자가 항목과 똑같으면 그 항목을 고른 것입니다. | 목록 닫기 |

기본 버튼을 Enter나 Alt+글자로 누르면 `OnClick`보다 먼저 치던 칸을 확정합니다. 공백 다듬기, `raClamp`의 범위 맞춤, 데이터 칸의 필드 쓰기가 여기에 듭니다. 포커스는 옮기지 않으므로 `OnExit`는 나지 않습니다. 툴바, 메뉴, 단축키의 명령도 실행하기 전에 치던 칸을 확정합니다([포커스를 받지 않는 명령](#포커스를-받지-않는-명령)). 폼의 다른 칸까지 보려면 `FinishInputs`를 부르고, False이면 저장하지 않습니다([저장 버튼](#저장-버튼)). 확정만 하려면 `FinishFocusedEdit`를 씁니다.

콤보의 목록, 달력, 계산기가 열린 채 Tab, Shift+Tab, Alt+글자를 누르면 Enter처럼 고른 것을 넣고 닫은 뒤 그 칸으로 갑니다. 움직이지 않은 달력과 아무것도 누르지 않은 계산기는 값을 바꾸지 않습니다. 계산 결과를 그 칸에 넣을 수 없으면 계산기가 열린 채 남습니다.

Enter를 누르고 있어도 버튼은 거듭 눌리지 않습니다.

## 저장 버튼

정수 칸의 `1234.5`, 숫자 칸의 `12-5`, 없는 날짜, 치다 만 마스크처럼 값으로 읽지 못한 글이 칸에 남아 있으면 그 칸의 `Value`는 앞서 맞았던 값입니다. 그대로 저장되지 않게 하는 방법은 버튼에 따라 다릅니다.

| 버튼 | 하는 일 |
|---|---|
| 기본 버튼(`Default`)와 `ModalResult`가 `mrOk`, `mrYes`, `mrAll`, `mrYesToAll`, `mrContinue`인 버튼 | 저절로 막습니다. Enter, Alt+글자, 마우스, 코드의 `Click`이 모두 같습니다. `OnClick`은 불리지 않고, 그 칸으로 포커스가 가며 까닭이 보입니다. 다른 탭에 있으면 그 탭을 엽니다. |
| 필수(`Required`)와 규칙(`Rule`, `OnValidate`)까지 볼 버튼 | 버튼의 `Validates`를 켭니다. |
| 그 밖의 저장(보통 버튼, 도구 막대, 메뉴, 액션) | 저장하기 전에 `FinishInputs`를 부릅니다. |
| 취소, 닫기, 아니요, 중단, 무시 | 막지 않습니다. |

```pascal
procedure TOrderForm.SaveClick(Sender: TObject);
begin
  if not FinishInputs then
    Exit;

  Orders.Post;
end;
```

- `FinishInputs`는 치던 칸을 확정하고 폼의 모든 칸을 봅니다. 패널이나 프레임만 보려면 `Vcl.Validator`의 `FinishInputsIn(패널)`을 씁니다. MDI에서는 자식 폼의 것을 부릅니다.
- 숨긴 칸, 끈 칸, 읽기 전용 칸은 보지 않습니다.
- 모달 폼은 코드에서 `ModalResult := mrOk`로 닫을 때도 같은 검사를 합니다.
- 데이터에 이은 칸과 격자의 셀은 `Post` 때 한 번 더 봅니다. 읽지 못한 글이 남아 있으면 `EDatabaseError`가 나고 레코드는 편집 상태로 남습니다. 편집 중이 아닌 레코드의 셀에 치던 글은 `Post`나 `ApplyUpdates`가 알지 못하므로 `FinishInputs`를 먼저 부릅니다.
- 필드의 `OnValidate`나 `CustomConstraint`가 받지 않은 값도 같습니다. `FinishInputs`가 그 칸과 까닭을 보이고 False를 돌려줍니다. 다른 칸을 고쳐 받을 수 있게 되었으면 통과합니다.
- 남은 글을 `OnClick`에서 직접 다루던 폼은 `AllowsUnreadInput`을 켭니다. 켜면 버튼과 `ModalResult`가 막지 않습니다.

### 취소와 닫기

취소하는 버튼(`Cancel`을 켰거나 `ModalResult`가 `mrCancel`, `mrClose`, `mrAbort`)와 창의 X는 치던 데이터 칸을 확인하지도 필드에 쓰지도 않습니다. 필드가 받지 않는 값이 들어 있어도 눌립니다.

| 경우 | 치던 칸 |
|---|---|
| 폼이 닫힘 | 버립니다. 닫힌 뒤에 `Post`해도 들어가지 않습니다. |
| 닫히지 않음(`OnCloseQuery`가 False, 폼을 닫지 않는 처리기) | 친 글과 포커스가 그대로입니다. 필드에는 아직 앞의 값이 있고, 저장 버튼은 예전처럼 막힙니다. |
| 처리기가 `DataSet.Cancel`을 부름 | 필드의 값을 다시 보입니다. 치던 그리드 칸은 닫힙니다. |
| 처리기나 `OnCloseQuery`가 `Post`를 부름("저장할까요?"에 예) | 친 값이 들어갑니다. 필드가 받지 않으면 예외가 납니다. |

- 이 버튼을 마우스로 눌러도 포커스는 치던 데이터 칸에 있습니다. 버튼의 `OnClick`에서 `OnExit`가 이미 났다고 보지 마세요.
- 레코드의 편집 상태는 바꾸지 않습니다. 취소 처리기에서 `DataSet.Cancel`을 부르세요.

### 포커스를 받지 않는 명령

`TSpeedButton`, `TToolButton`, `TabStop`을 끈 버튼, 툴바와 메뉴와 리본의 항목, 단축키는 치던 칸을 떠나지 않습니다. 그래도 `OnClick`은 화면에 보이는 값을 봅니다. 실행하기 전에 치던 칸을 필드에 쓰고, 값이 될 수 없거나 필드가 받지 않으면 까닭을 보이고 실행하지 않습니다. 델파이에서는 필드에 옛 값이 남아 있습니다.

- 포커스와 선택과 커서는 그대로이고 `OnExit`는 나지 않습니다. 고치던 그리드 칸은 값만 쓰고 열어 둡니다. `KeyEntry`를 켠 폼에서는 그 칸을 닫습니다.
- 고친 것이 없으면 아무것도 하지 않습니다. 레코드가 편집 상태가 되지 않습니다.
- 취소하는 버튼(`Cancel`, `mrCancel`)와 `TDBNavigator`의 취소와 삭제, 잘라내기, 복사, 붙여넣기, 실행 취소, 찾기, 스크롤, 확대 액션은 확정하지 않습니다.
- `DataSet.Cancel`을 부르는 `TSpeedButton`처럼 직접 만든 취소에서는 버튼이나 항목의 `FinishesEdit`를 끄세요. 라이브러리는 그것이 취소인지 알지 못하므로, 끄지 않으면 필드가 받지 않는 값을 치던 중에는 눌리지 않습니다. 액션과 명령에도 `FinishesEdit`가 있습니다.
- 값이 막혀 명령이 돌지 않았으면 Esc가 그 칸을 앞의 값으로 되돌리고, 그 뒤에는 명령이 돕니다. `KeyEntry`를 켜지 않은 폼과 취소 버튼(`Cancel`)가 있는 폼에서도 첫 Esc는 칸의 것입니다. 까닭 옆에 이 방법이 함께 보입니다. `OnException`에서 직접 창을 띄우면 `Vcl.Base.Forms`의 `RefusalHint(E)`로 같은 글을 얻습니다. 막힌 값이 있어도 X, Alt+F4, `Close`로 폼을 닫을 수 있습니다.
- 앱 전체에서 끄려면 `Application.FinishBeforeCommands := False`로 둡니다.
- 타이머가 부른 `Click`은 확정하지 않습니다. 사용자는 아직 치는 중입니다.
- `TDBTextEditor`는 이때 필드에 쓰지 않습니다. 떠날 때와 `Post` 때 씁니다.

## 키보드로 채우는 화면

`KeyEntry`를 켜면 마우스 없이 칸을 채웁니다. 앱 전체는 `Application.KeyEntry := True`, 폼 하나는 폼의 `KeyEntry`(`keOn`, `keOff`, 앱을 따르는 `keApplication`)로 정합니다. IDE로 새로 만든 프로젝트는 켜져 있고, 있던 앱은 꺼져 있습니다.

| 키 | 하는 일 |
|---|---|
| Enter | 치던 것을 확정하고 다음 칸으로 갑니다. 값이 될 수 없으면 머뭅니다. 버튼, 탭, 링크는 지나치고 라디오 그룹은 한 칸으로 칩니다. |
| 마지막 칸의 Enter | 기본 버튼으로 포커스만 옮깁니다. 한 번 더 눌러야 버튼이 눌립니다. |
| Shift+Enter | 앞 칸으로 갑니다. |
| Ctrl+Enter | 어느 칸에서나 기본 버튼을 누릅니다. `WantReturns`를 끈 메모에서는 줄을 바꿉니다. |
| 위, 아래 | 바로 위나 아래에 놓인 칸으로 갑니다. 없으면 머뭅니다. 콤보, 날짜, 메모, 목록, 격자, 증감 버튼이 있는 숫자 칸에서는 그 칸이 씁니다. |
| F4, Alt+아래 | 칸 안의 첫 버튼을 누르거나 목록, 달력, 계산기, 색상표를 폅니다. 격자에서는 지금 칸의 목록이나 달력을 폅니다. `KeyEntry`와 상관없습니다. |
| Ctrl+Tab | 격자와 탭 문자를 치는 메모에서 다음 칸으로 나갑니다. Shift와 함께면 앞 칸입니다. `KeyEntry`와 상관없습니다. |
| Esc | 이 칸에서 고친 것을 되돌립니다. 고친 것이 없으면 취소 버튼으로 갑니다. 검색 칸은 `EscClears`이면 글자를 먼저 지웁니다. |

- 칸 하나만 달리 하려면 `EnterAction`을 씁니다. `eaButton`은 Enter로 바로 기본 버튼을 누르고(코드를 치고 조회하는 칸), `eaNext`는 `KeyEntry`를 끈 폼에서도 다음 칸으로 갑니다.
- `SpecialKeys`에 `eskReturn`을 넣은 칸은 `OnKeyDown`이 Enter를 먼저 받습니다. 처리기가 `Key := 0`으로 끝내거나 포커스를 옮기면 거기서 끝나고, 둘 다 하지 않으면 여느 칸처럼 다음 칸으로 갑니다. 틀린 코드에서 머물게 하려면 `Key := 0`을 씁니다. `eskEscape`도 같습니다.
- 기준 폼의 `.form`에 `KeyEntry = keOn`을 적으면 상속한 폼에도 이어지고, 상속한 폼에서 `keOff`로 바꿀 수 있습니다.
- 숨은 칸, 비활성 칸, 그런 `TFieldBox` 안의 칸, `TabStop`을 끈 칸은 Tab처럼 Enter도 지나칩니다.
- 데이터 칸에서 고친 값은 칸을 떠날 때 필드에 들어갑니다. 레코드 저장(`Post`)은 따로입니다.
- 단축키, 툴바, 메뉴, 리본의 명령은 치던 칸을 확정한 뒤에 돕니다. 값이 될 수 없으면 돌지 않습니다. `KeyEntry`를 켜지 않은 폼도 같습니다([포커스를 받지 않는 명령](#포커스를-받지-않는-명령)).
- 끝에 Enter를 보내는 바코드 스캐너가 마지막 칸이나 기본 버튼에 대고 읽어도 버튼은 눌리지 않습니다. 글자가 이어진 뒤 1초 안의 Enter와, Enter로 버튼에 온 뒤 0.1초 안의 Enter는 버립니다.
- `TReadyDialog`에서 나온 대화상자(글 묻기, 글꼴, 인쇄)는 `KeyEntry`를 따르지 않고 Enter로 확인합니다.
- `TButtonEdit`의 다른 버튼은 `Buttons[I].ShortCut`에 키를 줍니다. 비밀번호 칸의 보기 버튼은 F4로 눌리지 않습니다.
- `TDateRangePicker`는 F4로 달력을 열고, 화살표로 첫날에 가서 Enter, 끝날에 가서 Enter를 누릅니다. Shift+화살표로 늘린 뒤 Enter를 한 번 눌러도 됩니다. Esc는 고치던 것을 버립니다.
- 격자의 마지막 칸에서 Tab은 다음 입력 칸으로, 첫 칸에서 Shift+Tab은 앞 입력 칸으로 나갑니다.
- 전의 `EnterMovesFocus`는 `KeyEntry`를 켜고 끄는 다른 이름입니다.

### 폼이 먼저 보는 키

폼의 `KeyPreview`를 켜면 `OnKeyDown`, `OnKeyPress`, `OnKeyUp`을 칸보다 폼이 먼저 받고, `Key`를 0(`#0`)으로 만들면 칸에 가지 않습니다. 키는 단축키, `KeyEntry`와 기본 버튼과 취소 버튼, 폼, 칸 순서로 가고 먼저 쓴 곳에서 끝납니다. 그래서 `KeyEntry`를 켠 폼의 `FormKeyPress`에 다음 칸으로 가는 코드가 남아 있어도 한 칸만 갑니다. 그 코드가 `Perform(WM_NEXTDLGCTL, 0, 0)`이면 값으로 읽지 못한 글이 남은 칸에서는 Tab처럼 머뭅니다. `SelectNext`는 옮기지만 친 글과 오류 표시가 남습니다. 어느 쪽이든 [저장 버튼](#저장-버튼)가 막습니다. 자세한 순서는 델파이 컴포넌트 문서에 있습니다.

### 날짜를 짧게 치기

`KeyEntry`를 켠 폼의 날짜 칸은 다음과 같이 받습니다. 연도 네 자리로 시작하는 형식에서입니다. 비어 있던 칸은 오늘이 기준입니다.

| 치는 것 | 들어가는 값 |
|---|---|
| `5` Enter | 보이는 달의 5일 |
| `0315`, `3-15` | 보이는 해의 3월 15일 |
| `260315` | 2026년 3월 15일. 20년 뒤까지는 2000년대, 그보다 뒤이면 1900년대입니다. |
| `+`, `-` | 다음 날, 앞 날 |
| `T`, Ctrl+; | 오늘 |

없는 날짜면 소리를 내고 앞의 값으로 되돌립니다.

### 한글이나 영문으로 시작하는 칸

`ImeMode`를 정해 두면 칸이 포커스를 받을 때 입력 상태가 바뀝니다. 이름 칸은 한글로, 코드 칸은 영문으로 시작하게 할 수 있습니다. `TEdit`, `TMemo`, `TComboBox`, `TTextEditor`처럼 글자를 치는 컨트롤에 모두 있습니다.

| 값 | 포커스를 받았을 때 |
|---|---|
| `imDontCare` | 그대로 둡니다(기본값) |
| `imHanguel` | 한글 |
| `imAlpha` | 영문 |
| `imDisable` | 입력기를 끕니다. 한/영 키도 듣지 않습니다 |

```pascal
EditName.ImeMode := imHanguel;
EditCode.ImeMode := imAlpha;
```

사용자는 그 칸에서 한/영 키로 언제든 바꿀 수 있습니다. 영문만 받아야 하는 칸은 `imDisable`로 둡니다. 칸을 떠날 때 앞의 상태로 되돌리지는 않습니다. 암호 칸(`PasswordChar`)과 `NumbersOnly`를 켠 칸, 숫자 필드에 이은 칸은 정하지 않아도 입력기가 꺼집니다.

일본어 입력기에서는 `imHira`, `imKata`, `imSKata`, `imAlpha`가 각각 히라가나, 전각과 반각 가타카나, 전각 영문이고 `imClose`가 입력기를 끕니다.

편집할 수 있는 그리드에서는 칸에 맞춰 바뀝니다. 글자 칸에서는 한글이나 일본어, 중국어를 치면 첫 글자부터 편집이 시작되고, 숫자와 날짜, 체크 칸으로 옮기면 입력기가 꺼져 숫자와 Space가 그대로 들어갑니다. 글자 칸으로 돌아오면 앞의 입력 상태로 돌아갑니다.

그리드에서는 열마다 정합니다. 이름 열은 한글로, 코드 열은 영문으로 시작하게 하려면 이렇게 둡니다.

```pascal
Grid1.Columns[0].ImeMode := imHanguel;
Grid1.Columns[1].ImeMode := imSAlpha;
```

열에 정하지 않으면(`imDontCare`) `TDBGrid`는 그리드의 `ImeMode`를 따릅니다. 고칠 수 없는 열에서는 입력 상태를 바꾸지 않습니다. 칸에서 한/영 키로 바꾼 상태는 그 칸을 편집하는 동안 그대로입니다.

입력기로 친 글자도 확정될 때 한 글자씩 `OnKeyPress`와 폼의 `KeyPreview`를 거칩니다. `Key`를 `#0`으로 바꾸면 들어가지 않습니다.

### 콤보에서 찾기

직접 입력하는 콤보의 목록은 초성으로도 걸러집니다(`ㅂㅌ`은 보통예금). 고르기만 하는 콤보도 친 글자와 초성으로 항목을 찾아갑니다. 잘못 친 글자는 Backspace로 지우고 이어 칩니다. `FindByValue`를 켜면 저장값(코드)으로도 찾습니다. 코드를 다 치고 Enter나 Tab으로 떠나면 그 항목이 골라집니다. 같은 이름이 있으면 이름이 먼저이고, 코드가 같은 항목이 둘이면 친 글이 그대로 남습니다.

### 다 차면 다음 칸

칸의 `AutoTab`을 켜면 `MaxLength`까지, 마스크 칸은 틀을, 날짜 칸은 마지막 자리를 다 쳤을 때 Enter 없이 다음 칸으로 갑니다. 처음에는 꺼져 있습니다. 가운데를 고칠 때와 붙여 넣을 때는 넘어가지 않습니다. 한글을 치는 칸과, 끝에 Enter를 보내는 스캐너로 읽는 칸에는 켜지 마십시오.

### 격자의 다음 칸

그리드의 `OnNextCell`은 Tab이나 편집을 마친 Enter로 옮기기 직전에 옵니다. `ACol`과 `ARow`를 바꾸면 그 칸으로 갑니다. -1이면 그리드를 떠나 다음 입력 칸으로 갑니다. Tab이 칸을 옮기는 그리드(`TabNavigatesOut = False`)에서만 Tab에 대해 옵니다.

```pascal
procedure TEntryForm.GridNextCell(Sender: TObject; AFromCol, AFromRow: Integer; ABackwards: Boolean;
  var ACol, ARow: Integer);
begin
  if not ABackwards and (ACol = COL_AMOUNT) then
    ACol := COL_NOTE;                    // 금액은 저절로 계산되므로 지나친다
end;
```

## 업무 키

코드 도움이나 윗줄 복사처럼 앱이 뜻을 정하는 키는 화면마다 `OnKeyDown`에 적지 않고 `Application.FieldKeys`에 한 번 적습니다. 한 폼에서만 쓰는 것은 폼의 `FieldKeys`에 적고, 폼의 것이 먼저입니다. `KeyEntry`를 끈 폼에서도 됩니다.

```pascal
Application.FieldKeys.Add(ShortCut(VK_F2, []), '거래처 찾기',
  procedure(AField: TControl; var AHandled: Boolean)
  begin
    PickCustomer(AField as TEdit);
  end,
  function(AField: TControl): Boolean          // 이 키를 쓰는 칸. 빼면 모든 칸입니다.
  begin
    Result := AField.Name.StartsWith('CustomerCode');
  end);

Application.FieldKeys.Add(ShortCut(VK_F8, []), '윗줄 복사',
  procedure(AField: TControl; var AHandled: Boolean)
  begin
    AHandled := (AField is TCustomGrid) and TCustomGrid(AField).CopyFromAbove;
  end);
```

- 칸보다도, 같은 키를 쓰는 액션보다도 먼저입니다. `AHandled := False`로 두면 키는 다음 것으로 넘어갑니다.
- `AField`는 채우고 있는 칸입니다. 격자의 칸을 고치는 중이면 그 격자입니다.
- 버튼에 포커스가 있거나 목록, 메뉴가 열려 있으면 돌지 않습니다. 글자를 고치는 키(Delete, Ctrl+C)는 칸의 것입니다.

상태 표시줄의 `ShowFieldKeys`를 켜면 메시지가 없는 동안 지금 칸에서 쓸 키가 보입니다(`F2 거래처 찾기   F4 목록`). 글은 `FieldKeys`에 적은 이름, 칸 안 버튼의 `Hint`, F4로 펴는 것에서 옵니다. 다른 곳에 보이려면 `FieldKeyHints(AControl)`이나 `FieldKeyHintText(AControl)`을 부릅니다.

라벨의 `&` 글자는 빌드가 검사합니다. 함께 보이는 두 캡션의 글자가 같으면 `LUMI1023`, 라벨에 `FocusControl`이 없으면 `LUMI1024`로 경고합니다. 함께 보이는 것이 확실할 때만입니다. 메뉴는 같은 목록 안에서 견주고, 액션은 놓인 버튼이나 메뉴 항목의 글자로 견줍니다. 다른 탭에 있거나, 같은 자리에 겹쳐 두고 번갈아 보이는 컨트롤이거나, `Visible = False`인 것은 견주지 않습니다.

## 라벨을 입력 칸에 붙여 두기

`TLabel` 에 `FocusControl` 을 지정하고 `LabelPosition` 을 고르면 라벨이 그 컨트롤 곁에 자리를 잡는다.

| `LabelPosition` | 자리 |
|---|---|
| `lpNone` (기본) | 놓은 자리 그대로 |
| `lpLeft`, `lpRight` | 왼쪽·오른쪽, 세로는 가운데(높은 컨트롤은 위쪽) |
| `lpAbove`, `lpBelow` | 위·아래, 가로는 `Alignment` 가 가리키는 쪽에 맞춤 |

- 컨트롤을 옮기거나 크기를 바꾸면 라벨이 따라간다. 숨기거나 끄면 라벨도 숨거나 꺼진다.
- 간격은 `LabelSpacing`(96 DPI 픽셀, 기본 6)이다.
- `Alt+글자` 단축키는 그대로다. 캡션을 `이름(&N)` 으로 적으면 `Alt+N` 이 그 컨트롤로 포커스를 옮긴다.
- 왼쪽에 둔 라벨들의 시작 자리를 맞추려면 `AutoSize` 를 끄고 폭을 같게 둔다.

```pascal
lblName.FocusControl := edtName;
lblName.LabelPosition := lpLeft;
```

## 데이터소스에서 화면 만들기

폼 디자이너에서 `TDataSource` 를 오른쪽 클릭하고 **화면 만들기...** 를 고른다. 데이터셋은 폼에 있어도 되고 데이터모듈에 있어도
된다(`DataSet = ShopModule.qryCustomer`).

| 화면 틀 | 놓이는 것 |
|---|---|
| 목록 | 폼을 채우는 그리드 |
| 입력 폼 | 필드마다 라벨과 입력 칸 |
| 목록 위, 입력 아래 | 그리드, 스플리터, 입력 칸 |
| 목록 왼쪽, 입력 오른쪽 | 위와 같고 좌우로 |
| 탭(목록 / 상세) | `TPageControl` 의 두 페이지 |

- 대화상자에서 넣을 필드를 고르고, 순서를 바꾸고, 이름을 적는다. 이름은 라벨과 그리드의 열 제목이 된다.
- 입력 칸은 1~3열로 놓는다. 틀에 필요하면 폼이 넓어지고 높아진다.
- 닫혀 있고 필드가 정의되지 않은 쿼리는 필드를 읽는 동안만 연다. `select` 나 `with` 로 시작하는 SQL 만 연다.
- 만든 것은 보통 컨트롤이다. 디자이너에서 옮기고 고치면 된다.

## 필드에 이은 목록, 라디오, 체크 묶음

`TDBListBox`, `TDBRadioGroup`, `TDBComboBox`는 필드의 값을 항목의 저장값(`Value`)과 견주어 고른 항목을 보입니다. 저장값을 주지 않은 항목은 글이 곧 값입니다.

"없음"처럼 값이 없다는 항목은 저장값을 빈 글로 줍니다. 필드가 NULL이면 그 항목이 골라져 보이고, 그런 항목이 없으면 아무것도 고르지 않습니다. 빈 글을 NULL로 돌려주는 데이터베이스(Oracle)에서도 고른 것이 그대로 보입니다.

```pascal
cboGrade.AddItem('없음', '');
cboGrade.AddItem('우수', 'A');
```

그 항목을 고르면 문자열 필드에는 빈 글이, 숫자와 날짜 필드에는 NULL이 들어갑니다. 보이는 것만으로는 필드가 바뀌지 않습니다. 직접 입력하는 콤보(`cbsDropDown`)는 NULL이면 비어 보입니다.

### 체크 묶음이 저장하는 것

`TDBCheckGroup`은 켜진 항목의 자리를 비트로 정수 필드에 씁니다. 첫 항목이 1, 다음이 2, 그다음이 4입니다. 이 방식에서는 항목을 **끝에만** 더하십시오. 가운데에 넣거나 옮기거나 정렬하면 이미 저장된 값이 다른 항목을 뜻하게 됩니다. 폼 파일에서 `Sorted`를 함께 켜면 빌드가 `LUMI1025`로 경고합니다.

`StoreValues`를 켜면 켜진 항목의 저장값을 문자열 필드에 씁니다(`A,C`). 항목의 자리가 바뀌어도 뜻이 그대로입니다.

- 가르는 글자는 `Delimiter`입니다. 저장값에 그 글자가 있거나 저장값이 빈 항목을 켜면 저장할 때 오류가 납니다.
- 켜진 것이 없으면 NULL을 씁니다.
- 필드에는 있는데 항목에 없는 값은 보이지 않지만 저장해도 지워지지 않습니다.
- 목록이 필드보다 길면 자르지 않고 오류를 냅니다. 필드의 길이는 모두 켰을 때에 맞추십시오.
- 이미 저장된 비트 값은 바꿔 주지 않습니다. 쓰던 필드라면 자료를 먼저 옮기십시오.

## 그리드 콤보: 고르면 확정

콤보 칸(`ekCombo`, `ekDropDown`)은 목록에서 고른 뒤 Enter를 한 번 더 눌러야 확정됩니다. 컬럼의 `CommitOnPick`을 켜면 고르는 것으로 편집이 끝납니다.

```pascal
Grid1.Columns[2].EditorKind := ekCombo;
Grid1.Columns[2].CommitOnPick := True;
```

- 목록의 줄을 마우스로 누르면 그 값으로 확정하고 그 칸에 머뭅니다.
- 목록이 열린 채 Enter를 누르면 목록을 닫고 확정한 뒤 다음 칸으로 옮깁니다. 이름을 쳐 넣고 Enter 한 번이면 됩니다.

목록이 닫힌 채 방향키로 값을 넘기는 것은 확정이 아닙니다.

## 열을 편집하는 컨트롤

컬럼의 `EditorName`에 컨트롤의 클래스 이름을 적으면 그 컨트롤로 고칩니다. 디자이너에서는 속성 창의 목록에서 고릅니다.

```pascal
Grid1.Columns[0].EditorName := 'TComboBox';     // 목록은 PickList
Grid1.Columns[1].EditorName := 'TCheckBox';
Grid1.Columns[2].EditorName := 'TFileEdit';
Grid1.Columns[3].ReadOnly := True;              // 고칠 수 없는 열
```

- 바로 쓸 수 있는 이름: `TEdit`, `TMaskEdit`, `TMemo`, `TComboBox`, `TCheckBox`, `TSpinEdit`, `TNumberEdit`, `TDateTimePicker`, `TButtonEdit`, `TFileEdit`, `TDirectoryEdit`, `TIPEdit`, `TColorButton`, `TFontComboBox`, `TFontSizeComboBox`. 코드에서는 `GridEditorNames`가 목록을 줍니다.
- 직접 만든 컨트롤은 `RegisterClass`로 등록하면 쓸 수 있습니다. 모르는 이름이면 `EditorKind`를 따릅니다.
- 컨트롤을 꾸미는 것은 그리드의 `OnPrepareEditor`에서 합니다. 편집기가 열릴 때마다 불립니다. 같은 컨트롤을 쓰는 열들은 컨트롤 하나를 같이 씁니다.

```pascal
procedure TForm1.Grid1PrepareEditor(Sender: TObject; ACol, ARow: Integer; AEditor: TControl);
begin
  if AEditor is TFileEdit then
    TFileEdit(AEditor).Filter := 'PDF|*.pdf';
end;
```

열을 지금 고칠 수 있는지는 `Columns[I].Editable`로 봅니다. 그리드나 열이 읽기 전용이면 False입니다. `TDBGrid`에서는 필드가 읽기 전용이거나 계산, 조회 필드일 때도 False이고, 그런 칸에는 편집기가 열리지 않습니다.

## 그리드의 숫자 칸

컬럼의 `EditorName`을 `'TNumberEdit'`로 두면 그 열을 `TNumberEdit`로 고칩니다. 치는 동안 쉼표가 붙고 `=1200*3` 같은 식을 받으며 F4가 계산기를 엽니다. Enter, Tab, Esc, 화살표는 글자 칸과 같습니다.

```pascal
Grid1.Columns[3].EditorName := 'TNumberEdit';
Grid1.Columns[3].DisplayFormat := '#,##0.00';   // 소수는 두 자리까지
```

- 소수 자릿수는 `DisplayFormat`을 따릅니다. 비어 있으면 막지 않습니다.
- 셀에는 쉼표 없이 `1234.5`처럼 적힙니다. 숫자가 아닌 셀은 빈 칸으로 열리고, 고치지 않으면 그대로입니다.
- 틀린 식이나 자릿수를 넘은 수는 다른 칸을 눌러도 닫히지 않고 까닭을 보입니다. Esc로 버립니다.
- `MinValue`와 `MaxValue`는 보지 않습니다. 범위는 `OnValidateEdit`에서 봅니다.

정수 필드의 열은 증감 버튼이 있는 칸(`ekSpin`)으로 고칩니다. 열의 `MinValue`와 `MaxValue`, 없으면 필드의 것을 정한 때에만 막습니다. 넘는 수를 치면 칸이 열린 채 까닭을 보이고, 증감 버튼은 끝에서 멈춥니다. 셀을 열지 않고 붙여넣은 값도 같습니다. 넘는 수와 숫자가 아닌 글은 넣지 않고, 나머지를 붙인 뒤 들어가지 못한 셀과 까닭을 한 번에 알립니다. 정하지 않으면 범위가 없습니다. `MaxValue`가 100으로 읽혀도 정한 것이 아니면 막지 않습니다. 행이 필드인 `TDBVerticalGrid`도 같습니다.

바닥글과 그룹의 합계, 평균, 최대, 최소는 `1,234`처럼 쉼표가 든 글도 1,234로 셉니다. 정렬, 조건부 서식, 진행 칸도 같습니다. 바닥글은 그룹을 접어도 모든 행의 값입니다. 숫자 열에서 숫자로 읽지 못한 글은 집계에서 빠지고, 정렬하면 숫자 뒤에 모입니다. 빠진 셀이 있는지는 `FooterUnreadCount`로 봅니다. 빈 셀은 세지 않습니다.

```pascal
if Grid1.FooterUnreadCount(3) > 0 then
  ShowMessage('금액 열에 숫자가 아닌 값이 있습니다.');
```

### 데이터 그리드의 여러 행에 붙여넣기

`TDBGrid`와 `TDBBandGrid`에서 붙인 값이 둘 이상의 행을 바꾸면 "12개 행을 수정해 저장합니다. 계속하시겠습니까?"라고 묻습니다. 받을 수 없는 셀과 행이 모자라 남는 줄도 그 창에 보입니다. 처음 고른 버튼은 "아니요"이고, 그만두면 아무것도 바뀌지 않습니다.

- 모든 행을 트랜잭션 하나로 저장합니다. 한 행이라도 실패하면 모두 되돌리고 어느 행이 왜 실패했는지 알립니다.
- 프로그램이 이미 시작한 트랜잭션 안이면 savepoint로 묶고, 확정은 프로그램에 맡깁니다. ODBC 연결에서는 이때 여러 행을 저장하지 않습니다.
- `CachedUpdates`를 켠 쿼리와 메모리 표는 메모리의 행만 바꿉니다. 실패하면 똑같이 모두 되돌립니다.
- `TRestDataSet`처럼 되돌릴 수 없는 데이터셋은 여러 행을 바꾸지 않고 까닭을 알립니다.
- 새 행은 만들지 않습니다. 편집 중이던 행은 확인한 뒤 먼저 저장하므로, 다른 행이 실패해도 그 행은 저장된 채 남습니다.
- 바뀌는 행이 하나면 묻지도 저장하지도 않습니다. 칸에 친 것과 같이 행을 떠날 때 저장합니다.

잘라내기로 여러 행의 칸을 비울 때와 머리글의 체크로 모든 행을 바꿀 때도 같습니다.

코드에서 부른 `PasteFromClipboard`는 창을 띄우지 않습니다. 여러 행에 닿으면 `OnConfirmSaveRows`에 묻고, 처리기가 없으면 아무것도 바꾸지 않고 `EGridRowsNotSaved` 예외를 냅니다. 처리기가 있으면 사용자가 붙여넣을 때도 확인 창 대신 처리기에 묻습니다.

```pascal
procedure TForm1.DBGrid1ConfirmSaveRows(ASender: TObject; ARowCount: Integer;
  const ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer; var ASave: Boolean);
begin
  ASave := (ARefused = nil) and (ADroppedLines = 0);
end;
```

저장하는 동안 `BeforePost`와 `AfterPost` 같은 처리기는 행마다 불립니다. 거기서 `Commit`이나 `Refresh`를 부르면 예외가 나고 모두 되돌립니다. 다른 곳에 보낸 요청이나 파일처럼 데이터베이스 밖에서 한 일은 되돌리지 못합니다. MySQL의 MyISAM처럼 트랜잭션이 없는 테이블도 되돌리지 못합니다.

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

사용자가 체크를 바꾸면 그리드의 `OnCheckChange`가 한 번 옵니다. 머리글로 전체를 바꿔도 한 번입니다. 고른 건수를 보이거나 버튼을 켜고 끄는 데 씁니다. 코드로 바꾼 것은 알리지 않습니다.

키로 기억하는 체크는 실행 취소와 변경 추적에 남지 않습니다.

## 날짜가 없을 수 있는 칸

`TDateTimePicker`의 `ShowCheckbox`를 켜면 날짜 앞에 체크 상자가 생깁니다. 끈 상자는 값이 없다는 뜻이고, `Checked`는 언제나 `IsEmpty`의 반대입니다.

```pascal
dtpDue.ShowCheckbox := True;
dtpDue.Checked := False;                // 날짜 없음. dtpDue.IsEmpty = True
```

상자는 클릭이나 Space로 켜고 끕니다. 꺼져 있는 동안 날짜는 흐리게 보이고 키, 휠, 위/아래 버튼으로 바뀌지 않습니다. 달력에서 날짜를 고르거나 코드로 날짜를 넣으면 켜집니다. 사용자가 바꾸면 `OnChange`가 나고, 코드로 바꾸면 나지 않습니다.

`TDBDateTimePicker`에서는 끈 상자가 필드의 NULL입니다. NULL인 레코드에서는 상자가 꺼지고 칸이 줄표로 보입니다.

`DateMode`가 `dmUpDown`이면 달력 버튼 대신 위/아래 버튼으로 고른 칸(연, 월, 일)을 올리고 내립니다. `Kind`가 `dtkTime`이면 원래 달력이 없으므로 `DateMode`는 아무것도 바꾸지 않습니다.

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

`TDialogFooter`의 확인 버튼, 기본 버튼의 Enter, 코드의 `ModalResult := mrOk`가 모두 이 검증을 지납니다. 취소, 닫기(X), Esc는 묻지 않습니다.

칸 하나의 규칙(`Required`, `Rule`, 칸의 `OnValidate`)이 먼저 평가되고 모두 통과했을 때 폼의 `OnValidate`가 불립니다. 칸의 규칙만 있으면 `OnValidate` 없이 버튼의 `Validates`를 켭니다.

`Required`를 켠 칸(`TEdit`, `TComboBox`, `TMemo`, `TDateTimePicker` 등)은 테두리가 필수 색(테마 토큰 `required.border`)이 됩니다. 값이 있어도, 포커스 중에도 그대로이고, 검증에 걸린 칸은 오류 색이 대신하며, 비활성 칸에는 표시하지 않습니다. 날짜 칸은 값을 비웠을 때(`IsEmpty`) 필수 검증에 걸립니다.

```pascal
Footer.BtnOK.Validates := True;
```

닫지 않고 저장만 하는 버튼에서는 `ValidateAccept`를 직접 부릅니다. 같은 검증을 하고 통과하면 True를 돌려줍니다.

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

## `ExecSQL` 이 바꾼 행 수

`RowsAffected` 는 가장 최근 `ExecSQL` 이 바꾼 행 수다. `TMyBatis.Execute` 가 돌려주는 값도 같다.

| 문장 | 값 |
|---|---|
| `INSERT`, `UPDATE`, `DELETE`, `MERGE` 하나 | 그 문장이 바꾼 행 수. `RETURNING` 이 붙어도 같다 |
| 행을 읽기만 하는 문장 (`SELECT`, `WITH … SELECT`, `VALUES`, `SHOW`, `FETCH`, `EXPLAIN` 등) | 어느 DB 에서나 -1 |
| `SELECT … INTO 새표`, `CREATE TABLE … AS SELECT` | 서버가 알려 준 수. PostgreSQL 은 새 표에 넣은 행 수, SQLite 는 0 |
| 여러 문장, 프로시저 | 서버가 알려 준 수. 무엇의 수인지는 DB 와 문장에 따라 다르다 |

`WITH` 안에서 행을 바꾸고 바깥에서 `SELECT` 하는 PostgreSQL 문장도 -1 이다. 바꾼 행 수가 필요하면
바깥 문장을 `INSERT` 나 `UPDATE` 로 쓴다. 읽은 행 수는 `Open` 한 뒤의 `RecordCount` 로 안다.

## DB 에 저장하면서 달라지는 금액

DB 는 열의 소수 자리를 넘는 값을 오류 없이 반올림해 저장한다. 프로그램이 셈한 값과 저장된 값이 달라지고, 다음에 그 값을 읽어
셈한 합계가 1원씩 어긋난다.

| DB | 소수 자리를 넘으면 | 정수 자리를 넘으면 |
|---|---|---|
| SQL Server, PostgreSQL, Oracle | 알리지 않고 반올림: `numeric(12,2)` 에 0.125 → 0.13 | 오류 |
| MySQL, MariaDB | 알리지 않고 반올림 | 오류. `sql_mode` 가 비어 있으면 열의 최댓값을 저장 |
| SQLite | 선언한 자리를 지키지 않고 그대로 저장 | 그대로 저장 |

반올림하는 방식도 다르다. DB 는 5 를 0 에서 먼 쪽으로 올리고, 파스칼의 `Round` 함수는 짝수 쪽으로 보낸다. `TDecimal` 의 `Round` 는
따로 적지 않으면 DB 와 같다.

| 값 | DB, `Value.Round` | 함수 `Round(Value)` |
|---|---|---|
| 0.5 | 1 | 0 |
| 1.5 | 2 | 2 |
| 2.5 | 3 | 2 |
| -2.5 | -3 | -2 |

### 값을 잃는 저장을 예외로

열의 소수 자리를 넘는 값을 넣으면 그 순간 `EDecimalLoss` 예외가 난다. 예외는 필드 이름과 값, 자릿수를 알린다. 서버의
반올림에 맡기려면 `TDatabase.RaiseOnDecimalLoss` 를 끈다. 0.6.0 까지는 이 속성이 처음에 꺼져 있었다. 이 속성을 `True` 로 직접 정하면
읽을 때 필드에 다 들어가지 않는 숫자도 예외로 알린다. 디자이너에서 새로 놓은 `TDatabase` 는 그렇게 시작한다.

```pascal
...
Query.Edit;
Query.FieldByName('tax').AsDecimal := Amount * Rate;              // 12.345: numeric(12,2) 열이면 예외
Query.FieldByName('tax').AsDecimal := (Amount * Rate).Round(2);   // 반올림을 어디서 했는지 코드에 남는다
```

- 필드에 넣을 때와 `ApplyUpdates` 가 저장할 때 본다. 정수 열에 소수를 넣어도 예외다.
- 12.500 처럼 끝이 0 인 자리는 세지 않는다. `Double` 은 유효 숫자 15자리로 본다. `0.1 + 0.2` 는 0.3 이다.
- `Double`·`Single` 셈의 오차는 예외가 아니다. 0.1 을 천 번 더한 99.9999999999986 은 `numeric(12,2)` 열에 100 으로 들어간다. 오차보다 큰
  소수 셋째 자리는 예외다. `TDecimal`, `Currency`, 글자로 준 값은 적힌 그대로 본다.
- 소수 자리를 알 수 없는 열은 보지 않는다. 실수 열, 자릿수 없는 `NUMERIC`, `amount * 1.1` 같은 식의 결과가 그렇다. 열이 지키는
  자리는 `Field.ColumnDecimals` 로 본다(-1 은 모름). Oracle 의 `cast(amount as number(12,3))` 는 식이어도 서버가 자릿수를 알려 주어
  3 이다.
- PostgreSQL 의 `numeric(5,-2)` 와 Oracle 의 `number(5,-2)` 는 1234 를 1200 으로 저장한다. 이것도 예외로 알린다.
  `Field.ColumnRoundedDigits` 가 2 이고 `ColumnDecimals` 는 0 이다.
- 조회할 때도 본다. `DECIMAL`·`NUMERIC` 값의 숫자가 필드에 다 들어가지 않으면 `Open` 에서 필드 이름과 값을 알리는 예외가 난다.
  아래의 `EnableBCD` 를 켜면 나지 않는다. 자릿수를 모르는 열과 식은 소수 넷째 자리까지가 달라질 때만 알린다. `1/3` 은 끝이 없는
  소수라 끝자리까지 견주면 나눗셈이 든 조회마다 예외가 나기 때문이다.
- `TDatabase` 없이 쓰는 메모리 데이터셋은 `DataSet.RaiseOnDecimalLoss` 를 켠다. `TBCDField` 와 `TFMTBCDField` 의 `Size` 와 견준다.
- 입력 칸에서 친 값이 예외를 내면 친 글은 그대로 남고, 포커스가 그 칸으로 돌아가 글 전체가 선택된다.
  격자(`TDBGrid`)의 셀에서 친 값은 취소되고 셀이 앞의 값으로 돌아간다.

`ExecSQL` 의 파라미터는 어느 열에 들어가는지 알 수 없다. 자릿수를 적은 것만 본다.

```pascal
Query.SQL.Text := 'update pay set tax = :tax where id = :id';
Query.ParamByName('tax').NumericScale := 2;
Query.ParamByName('tax').AsDecimal := Tax;      // 소수 셋째 자리가 있으면 ExecSQL 에서 예외
```

**서버가 셈한 값은 잡지 못한다.** `update pay set tax = amount * 0.033` 은 셈도 반올림도 서버가 한다. 반올림할 자리를 SQL 에
적는다. 버림이면 `trunc`(SQL Server 는 `round(x, 0, 1)`, MySQL 은 `truncate(x, 0)`)를 쓴다.

```sql
update pay set tax = round(amount * 0.033, 0) where id = :id
```

### 자릿수를 잃지 않고 주고받기

`AsDecimal` 은 필드와 파라미터에서 `TDecimal` 을 바로 읽고 쓴다. `AsCurrency` 와 `AsBCD` 파라미터는 소수 넷째 자리에서 한 번
반올림되고 서버에서 또 반올림될 수 있다. `AsFloat` 는 16자리쯤부터 끝자리가 어긋난다.

```pascal
Query.ParamByName('rate').AsDecimal := TDecimal.Parse('0.12345');
Rate := Query.FieldByName('rate').AsDecimal;
```

필드가 그 값을 그대로 담지 못하면 설정과 상관없이 예외가 난다. 정수 필드의 소수, `TBCDField` 의 소수 다섯째 자리가 그렇다.

`TQuery` 는 `NUMERIC` 열을 `TFloatField` 로 만든다. `Currency` 의 범위(정수 15자리, 소수 넷째 자리) 안이면 그대로 읽힌다. 그보다 긴
값은 `TDatabase.EnableBCD` 를 켜야 끝자리까지 읽힌다.

```pascal
Database.EnableBCD := True;
Query.Open;
Total := Query.FieldByName('total').AsDecimal;   // sum(amount): 123456789012345678.91
```

| 열 | 꺼짐 | 켜짐 |
|---|---|---|
| `numeric(12,2)` 처럼 15자리까지 | `TFloatField` | `TFloatField` |
| `numeric(20,2)` 처럼 16자리부터 | `TFloatField` | `TFMTBCDField` |
| 자릿수 없는 `numeric`, 자릿수를 모르는 식(`sum`, `avg`) | `TFloatField` | `TFMTBCDField` |
| `real`, `double` | `TFloatField` | `TFloatField` |
| 필드 편집기나 코드로 만들어 둔 필드 | 그 필드 | 그 필드 |

- 있던 프로그램이 달라지지 않게 처음에는 꺼져 있다. 디자이너에서 폼에 새로 놓은 `TDatabase` 는 켜진 채로 시작한다. 폼 파일에
  `EnableBCD = true` 로 적힌다.
- 켜면 `TFloatField(Field)` 로 형을 바꾸는 코드는 고쳐야 한다. 값은 `AsDecimal`, `AsFloat`, `AsString` 으로 읽는다.
- 디자이너의 필드 목록과 화면 만들기도 이 설정을 따른다.
- Oracle 의 `count(*)` 와 `number` 열은 서버가 자릿수를 알리지 않아 `TFMTBCDField` 가 된다. `AsInteger` 로 읽으면 된다.
- 이름은 델파이 ADO 데이터셋의 `EnableBCD` 와 같다. 델파이에서는 처음부터 켜져 있고 소수 넷째 자리까지인 `TBCDField` 를 만든다.
- 드라이버 DLL 이 옛것이면 자릿수를 알 수 없어, 짧은 열도 `TFMTBCDField` 가 된다. 값은 정확하다.

열 하나만 바꾸려면 필드 편집기에서 `TFMTBCDField` 를 만들어 둔다. MySQL 의 `BIGINT UNSIGNED` 도 `Int64` 를 넘는 값
(9223372036854775807 초과)이 있으면 오류가 나고 `TFMTBCDField` 를 쓰라고 알린다. 그 열에 만들어 두면 읽힌다.

SQLite 에는 십진수가 없다. 64비트 정수에 드는 수는 그대로 저장되지만, 유효 숫자가 15자리를 넘는 소수는 실수로 바뀌며 끝자리를 잃는다.
`RaiseOnDecimalLoss` 를 켜면 이것도 예외로 알린다. 그런 값은 `TEXT` 열에 `AsString` 으로 저장한다.

### 십진수 필드의 값으로 셈하기

`TFMTBCDField` 의 `Value` 는 십진수가 든 `Variant` 다. 그대로 셈해도 숫자를 잃지 않는다. 형을 정해 두고 셈하려면 `AsDecimal` 이 낫다.

```pascal
Query['total'] := 2 * Query['total'] + 1;
Total := Query.FieldByName('total').AsDecimal * 2 + 1;   // TDecimal
```

| 식 | 결과 |
|---|---|
| 정수, `Currency`, `Double`, 숫자로 읽히는 글자와의 `+` `-` `*` `/` (어느 쪽에 있어도) | 십진수 |
| `Null` 과의 셈 | `Null` |
| 날짜와의 셈 | 날짜 |
| `div` `mod` `and` `or` `xor` `not` `shl` `shr` | `Int64` |
| `-Value` | 십진수 |
| `TDecimal` 과의 셈 | 컴파일 오류. `AsDecimal` 로 읽어 셈한다 |

- `Double` 은 보이는 값(유효 숫자 15자리)으로 셈한다. 1.1 은 1.1 이다.
- 나눗셈은 64자리까지 구하고 반올림한다. 0 으로 나누면 `EBCDException` 이다. `Double` 처럼 무한대가 되지 않는다.
- 정수 변수에 넣으면 `Double` 과 같이 반올림한다. 딱 절반이면 짝수 쪽이다: 1.5 는 2, 2.5 도 2, -1.5 는 -2 다. 사사오입하려면
  `AsDecimal.Round` 를 쓴다. `Integer` 나 `Int64` 에 들어가지 않는 수는 예외가 난다.
- `VarIsNumeric` 은 True, `VarIsFloat` 는 False 다.

### `Variant` 를 정수로 바꾸기

`VarAsType` 과 `VarCast` 는 그 타입에 들어가지 않는 값에 `EVariantOverflowError` 를 낸다. 델파이와 같다.

```pascal
Level := VarAsType(Query['level'], varByte);   // 256 이나 -1 이면 예외
Level := Query['level'];                       // 256 은 0, -1 은 255 가 된다
```

**짧은 정수 변수에 바로 넣으면 아래 자리만 남는다.** `Byte`, `ShortInt`, `Word`, `SmallInt` 변수에 넣을 때, 매개변수로 넘길 때,
`Byte(Value)` 로 적을 때가 그렇다. 델파이도 같다. 값이 넘칠 수 있으면 위처럼 `VarAsType` 을 쓰거나 `Integer` 로 받아 견준다.

| 받는 타입 | 들어가지 않는 값 |
|---|---|
| `Byte` `ShortInt` `Word` `SmallInt` | `VarAsType`, `VarCast` 는 예외. 변수에 바로 넣으면 아래 자리만 남는다 |
| `Integer` | 예외 |
| `Cardinal` | 32비트를 넘으면 예외. `Integer` 범위의 음수는 비트를 그대로 받는다: -1 은 4294967295 |
| `Int64` | `Double` 이 넘치면 예외. `UInt64` 는 비트를 그대로 받는다 |
| `UInt64` | 음수는 예외 |

- `Cardinal` 이 음수를 받는 것은 OLE 가 색과 `HRESULT` 를 `Integer` 로 주기 때문이다. 델파이는 변수에 넣을 때만 받고 `VarAsType` 에서는
  예외를 낸다. 5000000000 처럼 32비트를 넘는 값은 델파이에서 변수에 넣으면 잘리고, 여기서는 예외다.
- 소수는 반올림한 뒤에 본다. 255.4 는 `Byte` 에 들어가고 255.5 는 256 이 되어 넘친다.
- `True` 는 모든 비트가 1 이다. `Byte` 로 255, `Integer` 로 -1 이다.
- `Param.DataType := ftSmallint` 처럼 파라미터의 타입을 바꿀 때도 값이 넘치면 예외가 난다. 숫자가 아닌 글자는 전과 같이 `Null` 이 된다.

### 긴 숫자의 표시 형식

필드의 `DisplayFormat`, `FormatBCD`, `FormatCurr`, `TDecimal.Format` 은 `FormatFloat` 의 서식을 끝자리까지 그대로 쓴다.

```pascal
Text := Total.Format('"일금" #,##0 "원"');       // 일금 12,345,678,901,234,567,890 원
Text := Total.Format('#,##0.00;(#,##0.00);-');   // 양수;음수;0
```

- 사사오입한다. 1.005 를 `0.00` 으로 쓰면 1.01 이다. `Double` 을 받는 `FormatFloat` 도 같다.
- 구역은 반올림하기 전의 값으로 고른다. -0.004 를 `0.00;(0.00)` 으로 쓰면 (0.00) 이다.
- 음수 구역이 없을 때 반올림해서 0 이 되면 부호가 없다. -0.004 는 0.00 이다. `FormatFloat` 도 같다.
- 빈 구역은 없는 것으로 보고 첫 구역을 쓴다. 빈 서식은 모든 자리를 지수 없이 쓴다.

### 실수를 표시할 때의 반올림

`Double` 과 `Single` 을 자릿수를 정해 글로 바꾸면 눈에 보이는 숫자 그대로 사사오입한다. `FloatToStrF`, `Format`, `FormatFloat`,
`ToString(ffFixed, …)`, 실수 필드의 `DisplayFormat` 이 모두 같다.

| 값 | 소수 둘째 자리까지 | 델파이 |
|---|---|---|
| 1.005 | 1.01 | 1.00 |
| -1.005 | -1.01 | -1.00 |
| 50.894999999999996 | 50.89 | 50.89 |

델파이는 저장된 이진값을 보고 반올림한다. 1.005 는 실제로 1.00499999999999989… 로 저장되므로 1.00 이 된다.

- 15자리 이상을 달라고 하면 저장된 값의 숫자를 보인다. `Format('%.17g', [0.1])` 은 0.10000000000000001 이다. 17자리 뒤는 0 으로 채운다.
- `Format` 과 `FormatFloat` 에 넘긴 `Single` 은 먼저 `Double` 이 된다. `Single` 의 1.005 는 1.00499999523… 이라 1.00 이 된다.
  `FloatToStrF` 와 `ToString` 은 `Single` 을 그대로 받아 1.01 이다.
- 표시만 그렇다. 값은 바뀌지 않고, `Round`, `RoundTo`, `SimpleRoundTo` 의 결과도 전과 같다. 금액은 십진 타입으로 셈한다.

### 그리드의 합계와 표시

그리드의 바닥글과 묶음 소계는 십진수로 더해 끝자리까지 맞다. `TDBGrid` 는 보이는 글이 아니라 필드의 값을 더한다. 합계는 그 열의
`DisplayFormat` 으로 보인다. 1.4 두 개를 `#,##0` 으로 보이면 칸은 1 과 1 이고 합계는 2.8 을 반올림한 3 이다. 서식이 없으면 소수 둘째
자리까지 보인다. `OnGetCellText` 로 글을 따로 주는 그리드는 그 글을 더한다.

`TFloatField` 같은 실수 필드는 `Double` 로 더하되 떨어져 나가는 끝자리를 따로 모아 돌려준다. 많이 더해도 오차가 쌓이지 않지만 값
자체가 15자리까지다. 금액은 십진 필드로 받는다.

`TDBGrid`, `TDBTreeList` 의 정렬, 필터, 조건부 서식도 필드의 값으로 한다. 복사, CSV, 엑셀에도 서식 없는 값이 간다. `1,234,567` 로
보이는 칸을 복사하면 `1234567` 이고, 날짜는 `2026-12-28` 꼴이다. HTML 에는 보이는 글이 간다. 필드의 `OnGetText` 로 글을 정하는 열은
그 글로 정렬하고 내보낸다.

메모리 데이터셋에서 금액과 십진 필드의 평균(`akAvg`)은 `Double` 이 아니라 십진수다. 유효 숫자 15자리까지, 합의 소수가 더 길면 그
자리까지 남긴다.

### 엑셀과 피벗에서의 자릿수

엑셀의 숫자 셀은 `Double` 이고 15자리까지만 보여 준다. 20자리 숫자를 치면 뒤의 다섯 자리가 0 이 된다. 그래서 `TXLReport` 는 유효 숫자가
15자리를 넘는 십진수와 정수를 **글자 셀**로 적는다. 숫자는 그대로 보이지만 `SUM` 은 글자 셀을 더하지 않는다. 합계가 필요하면
데이터에서 셈해 넣는다. 15자리까지는 숫자 셀이다. `TDataExport` 의 엑셀 내보내기도 같다.

피벗 그리드는 `TFMTBCDField` 의 합계·최솟값·최댓값·누계를 끝자리까지 셈한다. 평균은 15자리까지, 값의 소수 자리가 더 길면 그 자리까지다.
정수 필드의 합계·최솟값·최댓값·누계도 끝자리까지 맞다. `Int64` 에 담기지 않는 합(약 922경)부터는 15자리까지다.
