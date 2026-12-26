# 입력 폼의 칸 배치

`TFieldPanel`은 입력 폼의 칸을 줄과 단에 맞춰 놓습니다. 폼 파일에는 무엇이 있는지만 적습니다. 자리와 크기는 패널이 정합니다.

```
form WasteForm: TWasteForm {
  Width = 400
  Fields: TFieldPanel {
    Align = alTop
    FitForm = true
    ColumnCount = 1
    ProductField: TFieldBox {
      Caption = "상품(&P)"
      ProductCombo: TComboBox { }
    }
    QuantityField: TFieldBox {
      Caption = "수량(&Q)"
      ReserveText = "남음 0,000개"
      QuantityEdit: TEdit { }
      LeftLabel: TLabel { }
    }
  }
}
```

세 부품은 팔레트의 **Additional**에 있습니다. 디자이너에서 입력 컨트롤을 패널에 바로 놓으면 칸(`TFieldBox`)이 함께 생깁니다. 칸은 끌어서 순서를 바꿉니다.

## TFieldPanel

| 속성 | 뜻 |
|---|---|
| `ColumnCount` | 단 수. 기본은 2입니다. 칸이 최소 폭보다 좁아지면 스스로 한 단이 됩니다. |
| `LabelWidth` | 라벨 폭. 0이면 보이는 칸 가운데 가장 긴 라벨에 맞춥니다. |
| `LabelGroup` | 같은 폼에서 이름이 같은 패널끼리 라벨 폭을 맞춥니다. |
| `AutoSize` | 높이가 내용을 따릅니다. 기본은 True입니다. `alClient`처럼 바깥이 높이를 정하면 쓰이지 않습니다. |
| `FitForm` | 폼의 높이도 내용을 따릅니다. 기본은 False입니다. |

`FitForm`을 켜면 폼은 위아래로 정렬된 다른 부분(표, 단추 띠)의 높이를 지키고 그만큼 높아지거나 낮아집니다. 처음 보일 때는 최종 높이로 가운데에 놓입니다. 화면의 작업 영역보다 커지면 거기서 멈추고 패널이 스크롤됩니다. 사용자가 폼을 늘렸으면 칸이 숨거나 보여도 늘린 만큼은 남습니다. 한 폼에서 한 패널에만 켭니다.

## TFieldBox

| 속성 | 뜻 |
|---|---|
| `Caption` | 라벨. `&` 글쇠는 칸의 첫 입력으로 갑니다. 비우면 라벨 자리를 비워 두고 줄을 맞춥니다. |
| `Size` | `fsHalf`(한 단), `fsFull`(한 줄 전체), `fsShort`(한 단을 차지하고 입력마다 짧은 폭) |
| `NewRow` | 앞 칸 옆에 자리가 있어도 새 줄에서 시작합니다. |
| `LineCount` | 메모와 표의 높이를 줄 수로 정합니다. |
| `FillHeight` | 패널에 남는 높이를 차지합니다. |
| `ReserveText` | 실행 중에 바뀌는 라벨을 위해 비워 둘 폭을 견본 글자로 적습니다. 글자가 바뀌어도 앞의 입력 폭이 그대로입니다. 견본보다 길 때만 넓어집니다. |
| `Before` | 이 칸을 다른 칸 앞에 놓습니다. 상속한 폼이 기준 폼의 칸 사이에 끼울 때 씁니다. 없으면 기준 폼의 칸 뒤에 적은 순서대로 놓입니다. |

한 칸에 컨트롤을 여럿 두면 단추, 라벨, 체크박스는 제 글자만큼 쓰고 나머지 폭을 입력이 똑같이 나눕니다. 입력은 글자가 보일 만큼의 최소 폭보다 좁아지지 않습니다. 컨트롤이 한 단에 다 들어가지 않는 칸은 한 줄을 차지하되, 입력은 한 단의 폭까지만 쓰고 단추와 라벨이 바로 뒤에 붙습니다. `WordWrap`을 켠 라벨은 칸 폭을 다 쓰고 줄 수만큼 높아집니다.

칸을 숨기면 아래 칸이 당겨집니다. 칸 안의 컨트롤을 모두 숨겨도 같습니다. 글자가 빈 라벨만 있는 칸은 줄을 지킵니다. 실행 중에 글자가 생겨도 폼 높이가 바뀌지 않습니다. 줄을 없애려면 칸을 숨깁니다.

```pascal
ReasonField.Visible := IsWaste;
DiscountEdit.Visible := False;   // 그 칸 안에서만 폭을 다시 나눕니다
```

여러 개를 바꿔도 배치는 그리기 전에 한 번만 합니다. 바꾼 직후의 자리를 코드에서 읽으려면 `Fields.UpdateLayout`을 먼저 부릅니다.

## TFieldHeading

칸들을 구역으로 나누는 제목입니다. 다음 제목까지의 칸이 모두 숨으면 함께 숨습니다. `Caption`을 비우면 간격만 둡니다.

## 공통 치수

여백, 줄 간격, 입력 높이는 `FieldMetrics` 한 곳에 있습니다. 앱을 시작할 때 바꾸면 모든 폼에 적용됩니다. 떠 있는 폼도 다시 배치합니다.

```pascal
FieldMetrics.RowPitch := 30;      // 기본 32
FieldMetrics.InputHeight := 22;   // 기본 24
```

그 밖의 이름은 `Padding`, `ButtonHeight`, `GroupGap`, `ColumnGap`, `LabelGap`, `ControlGap`, `ShortWidth`, `MinInputWidth`입니다. 값은 100% 배율 기준입니다.

`Required`를 켠 입력은 라벨 옆에 별표가 붙습니다. `FieldMetrics.ShowRequiredMark := False`로 모든 폼에서 끕니다. 그러면 입력의 테두리색만 남습니다. 화면 낭독기에는 그대로 필수라고 알립니다.

## 적지 않는 것

패널과 칸 안의 컨트롤에 `Bounds`, `Left`, `Top`, `Width`, `Height`, `Align`을 적으면 빌드가 `LUMI1022`로 경고합니다. 적어도 배치에 쓰이지 않습니다. 디자이너는 이 값을 저장하지 않습니다.
