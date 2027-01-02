# 리포트

`TReport`는 템플릿과 데이터셋으로 쪽을 만들어 미리 보고, 인쇄하고, PDF와 Excel 파일로 저장합니다. 쪽의 배치는 한 번만 정하므로 화면, 종이, PDF의 줄바꿈과 위치가 같습니다.

## 시작하기

1. 팔레트의 Report 페이지에서 `TReport`를 폼에 놓습니다.
2. `DataSets`에 항목을 더하고 `DataSet`과 `TableName`을 정합니다. `TableName`은 템플릿에서 쓰는 표 이름이며, 비우면 데이터셋의 이름을 씁니다.
3. 템플릿 파일을 `FileName`에 적습니다. 컴포넌트를 두 번 누르면 미리보기가 열립니다.

### IDE에서 템플릿 가져오기

디자이너에서 만든 템플릿은 폼의 `TReport`를 오른쪽 클릭하고 **템플릿 가져오기**를 골라 넣습니다. 템플릿이 아직 없는 `TReport`는 두 번 눌러도 됩니다.

- 템플릿은 폼 파일의 `Template`에 담깁니다. 디자이너에서 고친 뒤에는 다시 가져옵니다.
- 밴드가 읽는 표마다 `DataSets` 항목이 생깁니다. 폼에 같은 이름의 데이터셋이 있으면 바로 이어집니다. 템플릿의 쿼리가 주는 표는 항목을 만들지 않습니다.
- 템플릿에 스크립트가 있으면 폼 유닛의 uses에 `Reporting.Script`가, 쿼리가 있으면 `Reporting.Sources`가 더해집니다.
- 디자인타임 미리보기는 데이터셋이 없는 표를 템플릿의 샘플 데이터(`sampleData`)로 보여 줍니다. 실행 중에는 샘플 데이터를 쓰지 않습니다.
- 템플릿이 그림이나 공통 템플릿 파일을 읽으면 가져올 때 알려 줍니다. 그 파일은 실행 파일 폴더에 두어야 합니다.

```pascal
Report1.Parameters['from'] := EncodeDate(2026, 12, 1);
Report1.Preview;
Report1.Print;
Report1.ExportPdf('C:\work\ledger.pdf');
Report1.ExportExcel('C:\work\ledger.xlsx');
```

데이터셋이 아닌 자료는 `JsonData`에 JSON으로 넣거나 `OnGetData`에서 더합니다. 템플릿을 파일로 두려면 `Template`을 비우고 `FileName`에 `.lumireport` 파일을 적습니다. 상대 경로는 실행 파일의 폴더에서 찾습니다.

### 앱이 값을 정하기

식에 나온 이름의 값을 코드로 주려면 `OnGetValue`를 씁니다. FastReport의 `OnGetValue`와 같은 일을 합니다.

```pascal
procedure TForm1.Report1GetValue(ASender: TObject; const AName: string; var AValue: Variant; var AHandled: Boolean);
begin
  if SameText(AName, 'company') then
  begin
    AValue := Settings.CompanyName;
    AHandled := True;
  end;
end;
```

- 이름을 찾을 때마다 데이터보다 먼저 부릅니다. `AHandled`를 켜면 데이터에 같은 이름이 있어도 그 값을 쓰고, 켜지 않으면 데이터에서 찾습니다.
- 행마다 여러 번 불리므로 오래 걸리는 일은 미리 해 둡니다. 인쇄하는 동안 바뀌지 않는 값은 `Parameters`에 넣는 편이 간단합니다.
- 앱의 코드이므로 그 앱 밖에서 같은 템플릿을 쓸 때는 불리지 않습니다. 밖에서도 써야 하는 값은 매개변수나 쿼리로 줍니다.

화면이 없는 프로그램에서는 `Vcl.Report` 대신 `Reporting.Engine`과 `Reporting.Pdf`, `Reporting.Excel`을 씁니다. 바코드를 그리려면 `Reporting.Barcode` 유닛을 uses에 넣습니다. 이 유닛은 `reportbarcode` 패키지에 있고 `lumibarcode.dll`이 필요합니다.

## 폼에 뷰어 놓기

`TReportViewer`는 폼의 한 자리에서 리포트를 보여 줍니다. `Report`에 `TReport`를 정하고 `LoadReport`를 부릅니다. 데이터가 바뀌면 다시 부르면 되고, 보던 쪽과 배율은 그대로입니다.

```pascal
ReportViewer1.Report := Report1;
ReportViewer1.LoadReport;
ReportViewer1.Find('합계');
```

툴바에서 인쇄, 파일로 내보내기, 쪽 이동, 배율, 찾기를 합니다. 툴바를 직접 만들려면 `ShowToolBar`를 끄고 `PageNumber`, `Zoom`, `ZoomMode`, `Find`, `Print`, `ExportPdf`, `ExportExcel`을 씁니다. 따로 만든 쪽은 `LoadPages`로 넘기며, 넘긴 쪽은 뷰어가 해제합니다.

| 동작 | 방법 |
|---|---|
| 옮기기 | 끌기, 휠, 화살표, Page Up, Page Down |
| 처음, 끝 | Home, End |
| 확대, 축소 | Ctrl+휠, Ctrl++, Ctrl+- |
| 다음, 이전 찾기 | 찾기 칸에서 Enter, Shift+Enter |
| 글 고르기 | Shift를 누르고 끌기. 툴바의 글 선택을 켜면 그냥 끌기 |
| 쪽의 글 모두 고르기, 복사, 풀기 | Ctrl+A, Ctrl+C, Esc |

고른 글은 줄마다 한 줄로, 나란히 놓인 글은 탭으로 나누어 복사하므로 Excel에 붙이면 칸에 맞게 들어갑니다. 코드에서는 `SelectText`, `View.SelectedText`, `View.CopySelection`을 씁니다. 한 번에 한 쪽 안에서만 고릅니다.

`SidePane`을 `spOutline`이나 `spThumbnails`로 정하면 왼쪽에 목차나 축소판이 나옵니다. 툴바에서도 켜고 끕니다. 누르면 그 자리로 갑니다. 목차는 그룹 머리글에서 만들고, PDF로 저장하면 책갈피가 됩니다. 목차의 글을 바꾸거나 다른 밴드도 넣으려면 밴드의 `outline`에 `[dept] ([COUNT()]건)`처럼 적습니다.

### 누르면 상세 화면 열기

항목이나 표 셀의 `target`에 `order:[OrderNo]`처럼 적습니다. 뷰어에서 누르면 `OnLinkClick`이 식을 계산한 글(`order:1024`)을 알려 줍니다. `https://`, `http://`, `mailto:`로 시작하면 PDF에서도 링크가 됩니다.

```pascal
procedure TMainForm.ReportViewer1LinkClick(ASender: TObject; const ATarget: string);
begin
  if ATarget.StartsWith('order:') then
    ShowOrder(ATarget.Substring(6).ToInteger);
end;
```

## 템플릿

템플릿(`.lumireport`)은 XML 파일이고, 마우스로 그리는 디자이너는 lumiStudio에 들어 있지 않습니다. 아래 "템플릿 파일" 절의 형식대로 편집기에서 적거나 코드로 만듭니다. 프로그램은 그 파일을 `FileName`으로 불러 데이터를 잇기만 하면 됩니다. 폼에 놓은 `TReport`를 두 번 누르면 폼의 데이터로 미리보기가 열립니다.


## 밴드

| 종류 | 나오는 때 |
|---|---|
| `title` | 처음 한 번 |
| `pageHeader`, `pageFooter` | 쪽마다 |
| `data` | `table`의 행마다 |
| `dataHeader`, `dataFooter` | `data` 밴드의 앞과 뒤 |
| `groupHeader`, `groupFooter` | `expression`의 값이 바뀔 때 |
| `summary` | 끝에 한 번 |
| `background` | 쪽마다, 다른 내용의 뒤 |

머리글, 바닥글, 그룹, 하위 `data`는 `data` 밴드의 `bands`에 넣습니다. 하위 `data`는 `link`(`"OrderNo=No"`)로 위쪽 행과 잇습니다.

### 여러 열

`data` 밴드의 `columnCount`를 2 이상으로 하면 행을 여러 열에 놓습니다. `columnGap`은 열 사이의 간격(mm)이고, 항목의 자리는 한 열 안에서 잽니다. 채우는 차례는 `columnOrder`로 정합니다.

| `columnOrder` | 채우는 차례 |
|---|---|
| `across` (기본값) | 왼쪽에서 오른쪽으로 놓고 다음 줄로. 라벨처럼 행만 되풀이하는 서식에 맞습니다 |
| `down` | 한 열을 쪽의 끝까지 채우고 다음 열로, 마지막 열 다음에 다음 쪽으로. 주소록, 가격표처럼 위에서 아래로 읽는 목록에 맞습니다 |

```xml
<band type="data" table="members" height="7" columnCount="3" columnGap="5" columnOrder="down">
```

`down`은 맨 위의 `data` 밴드에만 씁니다. 그 밴드의 `bands`에 넣은 것(`dataHeader`, `dataFooter`, 그룹 머리글과 바닥글, 하위 `data`)도 모두 열 안에서 열 너비로 나옵니다.

- `repeatOnPage`를 켠 머리글은 열마다 처음에 다시 나옵니다. 열 제목은 이 속성을 켠 `dataHeader`로 만듭니다.
- [쪽을 나누는 규칙](#쪽을-나누는-규칙)이 열의 끝에도 적용됩니다. 머리글만 열의 끝에 남지 않고, 바닥글은 마지막 행과 같은 열에 나옵니다.
- 그룹 머리글의 `newPage`는 다음 열이 아니라 다음 쪽에서 시작합니다.
- 마지막 쪽의 열 높이는 맞추지 않습니다. 첫 열부터 차례로 채웁니다.
- `summary`와 뒤따르는 밴드는 가장 긴 열 아래에 쪽 너비로 나옵니다. `summary`가 들어갈 자리가 없으면 마지막 행과 함께 다음 쪽으로 넘어갑니다.
- `fillPage`는 남은 열까지 빈 행으로 채웁니다.

### 마스터와 디테일

거래처마다 주문을, 주문마다 품목을 찍으려면 아래 자료를 위쪽 행에 이어야 합니다. 잇는 방법은 셋이고, 어느 것이든 위쪽 행에는 그 행에 딸린 자료만 나옵니다.

- JSON이 이미 중첩되어 있으면(`orders` 안의 `items`) 적을 것이 없습니다.
- 데이터 모듈의 쿼리에는 `master`와 `link`를 적습니다. 한 번 적으면 그 쿼리를 쓰는 하위 밴드, 표, 차트, 교차표가 모두 따릅니다.
- 앱이 준 데이터는 밴드나 항목의 `link`로 잇습니다. 쿼리에도 `link`가 있으면 밴드나 항목에 적은 것이 앞섭니다.

```text
"queries": [
  {"name": "orders", "connection": "db", "sql": ["select no, buyer from orders"]},
  {"name": "items", "connection": "db", "sql": ["select order_no, item, qty, price from items"],
   "master": "orders", "link": "order_no=no"}]
```

- `link`는 `아래 열=위 열`입니다. 열이 둘 이상이면 쉼표로 나눕니다. 값이 비어 있는 행은 어디에도 딸리지 않습니다.
- 위쪽 행에서 `SUM(qty * price)`나 `COUNT(items)`를 쓰면 그 행에 딸린 자료만 집계합니다. 아래 자료를 밴드가 아니라 표나 차트로 찍어도 됩니다. 이때 표에 `filter`가 있고 `link`로만 이었으면 집계하지 못합니다.
- 디테일 쿼리는 행마다 다시 실행하지 않고 한 번에 읽어 나눕니다. 마스터에 조건을 걸었으면 디테일의 SQL에도 같은 조건을 거는 것이 빠릅니다.
- 하위 밴드에 `link`도 `filter`도 없고 관계도 없으면 위쪽 행마다 모든 행이 나옵니다. `Validate`가 경고합니다.

- 거래처나 직원마다 새 쪽에서 시작하려면 `groupHeader`에 `newPage`를 켭니다. `data` 밴드의 `newPage`는 그 데이터가 시작되기 전에 한 번만 쪽을 넘깁니다.
- 표나 글이 데이터에 따라 늘어나면 같은 밴드에서 그 아래에 있는 항목이 늘어난 만큼 내려갑니다. 디자인할 때는 늘어나기 전의 높이에 맞춰 놓습니다.

## 표

`table` 항목은 열과 행으로 된 표입니다. `columns`에 열의 너비를, `rows`에 행을 적습니다. 셀은 글만 적거나, 병합과 모양을 함께 적습니다.

```json
{"type": "table", "table": "sales", "width": 120, "columns": [60, 30, 30], "rows": [
  {"kind": "header", "bold": true, "fill": "#EEF3F8", "cells": ["품명", {"text": "수량과 금액", "columnSpan": 2}]},
  {"cells": [{"text": "[product]", "mergeSame": true}, "[qty]", {"text": "[amount]", "format": "#,##0", "horzAlign": "right"}]},
  {"kind": "footer", "cells": [{"text": "합계", "columnSpan": 2}, {"text": "[SUM(amount)]", "format": "#,##0", "horzAlign": "right"}]}
]}
```

| 속성 | |
|---|---|
| `table` | 행을 되풀이할 데이터. 비우면 적은 행만 나옵니다 |
| `kind` | `header`는 다음 쪽에서도 되풀이하고, `data`는 데이터의 행마다, `footer`는 끝에 한 번 나옵니다 |
| `columnSpan`, `rowSpan` | 셀 병합. 덮인 자리의 셀은 적지 않습니다. 디자이너에서 병합하면 셀마다 있던 글이 줄을 바꿔 이어집니다 |
| `mergeSame` | 위아래로 값이 같은 셀을 하나로 합칩니다. 왼쪽 열이 바뀌면 끊깁니다 |
| `mergeBy` | 합칠 때 함께 비교할 식입니다. 이름이 같은 두 거래처를 나누려면 `"mergeBy": "buyer_code"`로 적습니다 |
| `overflow` | 높이가 늘지 않는 행(`"canGrow": false`)에서 글이 넘칠 때: `cut`은 남는 줄을 버리고, `shrink`는 글자를 60%까지 줄이고, `narrow`는 글자 높이를 두고 너비만 60%까지 좁힙니다(장평). Excel에는 장평이 없어 글자가 작아집니다 |
| `minRows` | 데이터가 모자라면 빈 행으로 채웁니다 |
| `frame`, `frameWidth` | 표, 행, 셀의 선. 셀에 적지 않으면 네 변에 선이 있습니다. `frameWidth`가 `0`이면 선이 없습니다. `frameStyle`은 `solid`, `dash`, `dot`, `double` |
| `borders` | 한 변만 다른 셀의 선. `["top:double 0.4 #000", "left,right:none"]`처럼 변, 모양, 굵기, 색을 적습니다. 맞닿은 두 셀이 다르면 굵은 쪽을, 굵기가 같으면 아래쪽이나 오른쪽 셀의 것을 긋습니다 |
| `diagonal` | 셀의 사선. `down`은 왼쪽 위에서, `up`은 왼쪽 아래에서 긋고 `both`는 둘 다 긋습니다 |
| `horzAlign` | `left`, `center`, `right`, `justify`. `distribute`는 줄마다 글자를 너비 전체에 벌립니다(균등 배분) |
| `vertical` | `true`면 글자를 위에서 아래로 씁니다. 줄을 바꾸면 왼쪽에 새 줄이 섭니다 |
| `digits` | 셀을 그 수만큼 나눠 오른쪽부터 한 자리씩 찍습니다. 쉼표는 뺍니다. 자리가 모자라면 보통 글로 찍고 `Warnings`에 남깁니다 |
| `groups` | 소계를 낼 식의 목록입니다. 넓은 것부터 적습니다. 데이터는 `sort`로 같은 차례가 되게 합니다 |
| `keepTogether` | 첫째 그룹을 쪽 사이에서 나누지 않습니다. 한 쪽보다 긴 그룹은 나눕니다 |
| `rowsPerPage` | 한 쪽에 넣을 데이터의 행 수 |
| `fillPage` | 마지막 쪽을 빈 행으로 채워 합계를 쪽의 끝에 둡니다. `rowsPerPage`가 있으면 그 수까지 채웁니다 |
| `html` | 셀의 글에서 [HTML 태그](#html-글)를 씁니다. 데이터 값의 태그까지 쓰려면 셀의 `tagsInData`도 `true`로 둡니다 |

디테일 데이터의 표에는 마스터의 필드도 적을 수 있습니다. 품목 표에서 `[buyer]`를 쓰면 그 품목이 딸린 주문의 값이 나옵니다.

글이 잘리면 결과의 `Warnings`에 항목의 이름과 글이 남습니다. `overflow`는 `text`와 `html` 항목에도 있습니다.

### 셀 안의 항목과 열

셀의 `item`에 `image`, `barcode`, `check`, `stamp` 중 하나를 넣습니다. 행이 늘거나 다음 쪽으로 가면 항목도 셀과 함께 움직입니다. 모든 행이 쓰는 서식은 열에 적습니다.

```json
{"type": "table", "table": "items", "columns": [45, {"width": 60}, {"width": 30, "format": "#,##0", "visibleIf": "showPrice"}, 15], "rows": [
  {"height": 12, "cells": [
    {"item": {"type": "barcode", "text": "{{code}}"}},
    "{{name}}",
    {"text": "{{price}}", "horzAlign": "right"},
    {"horzAlign": "center", "item": {"type": "check", "value": "checked"}}
  ]}
]}
```

| 항목 | 셀에서의 자리 |
|---|---|
| `image`, `barcode` | 셀을 채웁니다. `width`와 `height`를 적으면 그 크기로 찍습니다 |
| `check` | 셀의 글 앞. 글이 없으면 셀의 정렬을 따릅니다 |
| `stamp` | 셀의 글 끝에 겹칩니다. 누구의 도장인지 적은 `text`가 비면 찍지 않습니다 |

- 항목의 `left`와 `top`은 그 자리에서 옮길 거리입니다.

한 셀에 여러 항목을 두려면 `items`에 적습니다. `left`와 `top`은 셀의 왼쪽 위 모서리에서 잰 거리입니다. `image`, `barcode`, `check`, `stamp`, `text`, `html`, `line`, `shape`, `chart`를 넣을 수 있고, 셀의 글이나 `item`과 함께 써도 됩니다.

```json
{"type": "table", "table": "items", "width": 60, "height": 32, "columns": [30, 30], "rows": [
  {"height": 32, "cells": [
    {"items": [
      {"type": "image", "left": 1, "top": 1, "width": 28, "height": 18, "value": "photo"},
      {"type": "text", "left": 1, "top": 20, "width": 28, "height": 5, "text": "{{name}}", "canGrow": true},
      {"type": "barcode", "left": 1, "top": 26, "width": 28, "height": 5, "text": "{{code}}"}
    ]},
    "{{price}}"
  ]}
]}
```

- 항목이 행보다 아래로 내려가면 행이 그만큼 높아집니다. 글이 늘어나면 그 아래 항목도 내려갑니다.
- Excel과 한글 파일에서 글과 체크 표시는 셀의 글로 들어가고, 그림·바코드·도장·차트는 셀 위에 놓입니다. 셀 안의 선과 도형은 들어가지 않습니다.
- 표는 셀에 넣을 수 없습니다. 셀을 병합하거나 나누어 만듭니다.
- 열에는 `width`, `visibleIf`, `format`, `style`과 글꼴·색·선을 적습니다. 행과 셀에 적은 것이 열보다 앞섭니다.
- `visibleIf`가 거짓인 열은 빠지고, 남은 열이 표의 너비를 비율대로 나눠 갖습니다. 식은 표를 시작할 때 한 번 계산합니다.
- Excel과 한글에서 체크 상자는 ☑와 ☐ 글자로 들어갑니다.

### 값마다 생기는 열

열에 `repeatBy`를 적으면 데이터에 있는 값마다 열이 하나씩 생깁니다. 품명 같은 고정 열과 월별 열을 한 표에 넣을 때 씁니다.

```json
{"type": "table", "table": "sales", "rowBy": "name", "sort": "name",
 "columns": [40, {"width": 20, "repeatBy": "MONTH(day)", "format": "#,##0"}, {"width": 25, "format": "#,##0"}], "rows": [
  {"kind": "header", "height": 7, "cells": ["품명", "{{MONTH(day)}}월", "합계"]},
  {"height": 7, "cells": ["{{name}}", "{{SUM(amount)}}", "{{SUM(amount)}}"]},
  {"kind": "footer", "height": 7, "cells": ["합계", "{{SUM(amount)}}", "{{SUM(amount)}}"]}
]}
```

- `rowBy`가 같은 데이터가 표의 한 행이 됩니다. 데이터에서 떨어져 있어도 한 행입니다.
- 생긴 열의 집계는 그 열의 값에 해당하는 데이터만, 다른 열의 집계는 행 전체를 셉니다. 해당하는 데이터가 없는 셀은 비어 있습니다.
- 열은 값의 차례로 섭니다. 다른 차례로 세우려면 `repeatSort`에 식을 적습니다.
- 이웃한 열에 같은 `repeatBy`를 적으면 한 값에 열이 여럿 생깁니다(수량과 금액).
- 머리글 셀에 `mergeSame`을 켜면 글이 같은 옆 셀과 합칩니다. 위 줄에 연도, 아래 줄에 월을 적을 때 씁니다.
- 열이 너비를 넘으면 나머지는 표 아래에 이어서 나옵니다. 앞쪽 고정 열은 되풀이하고, 뒤쪽 열은 마지막에 한 번 나옵니다.

### 소계와 쪽 계

그룹의 행과 쪽의 행은 `kind`로 적습니다. 행은 아래 차례로 둡니다.

| `kind` | 나오는 자리 |
|---|---|
| `header` | 표의 처음과 다음 쪽의 처음 |
| `pageHeader` | 둘째 쪽부터 머리글 다음. 이월 |
| `groupHeader` | 그룹이 시작할 때 |
| `data` | 데이터의 행마다 |
| `groupFooter` | 그룹이 끝날 때. 소계 |
| `pageFooter` | 쪽마다 그 쪽에 나온 행의 끝. 쪽 계 |
| `footer` | 끝에 한 번. 합계 |

```json
{"type": "table", "table": "payroll", "columns": [30, 30, 30], "groups": ["dept"], "fillPage": true, "rows": [
  {"kind": "header", "cells": ["부서", "성명", "지급액"]},
  {"kind": "pageHeader", "cells": [{"text": "앞 쪽까지", "columnSpan": 2}, "{{SUM(pay, running)|#,##0}}"]},
  {"cells": [{"text": "{{dept}}", "mergeSame": true}, "{{name}}", "{{pay|#,##0}}"]},
  {"kind": "groupFooter", "cells": [{"text": "{{dept}} 소계", "columnSpan": 2}, "{{SUM(pay)|#,##0}}"]},
  {"kind": "pageFooter", "cells": [{"text": "쪽 계", "columnSpan": 2}, "{{SUM(pay)|#,##0}}"]},
  {"kind": "footer", "cells": [{"text": "합계", "columnSpan": 2}, "{{SUM(pay)|#,##0}}"]}
]}
```

- `SUM(pay)`는 행의 종류에 따라 그 그룹, 그 쪽, 전체를 더합니다. `SUM(pay, running)`은 처음부터 그 자리까지입니다. `pageHeader`에서는 앞 쪽까지의 누계가 됩니다.
- 그룹이 둘 이상이면 그룹의 행에 `group`을 적습니다. `1`이 `groups`의 첫째입니다.
- `pageHeader`와 `pageFooter`는 적은 높이 그대로 나옵니다. 긴 글은 `overflow`로 맞춥니다.
- `fillPage`인 표는 쪽을 끝까지 쓰므로 그 뒤의 밴드는 다음 쪽에 나옵니다.
- 한 시트로 저장한 Excel 파일에는 `pageHeader`와 `pageFooter`가 없습니다.

쪽을 넘는 표는 행 사이에서 나뉩니다. 병합한 셀이 나뉘면 글을 양쪽에 모두 씁니다. 합계 행은 마지막 행과 함께 다음 쪽으로 가고, 표 바로 위의 제목 글도 표의 첫 행과 떨어지지 않습니다.

## 차트

`chart` 항목은 데이터의 행을 차트로 그립니다. `category`가 같은 행은 `total`에 따라 하나로 집계합니다.

```json
{"type": "chart", "kind": "column", "width": 120, "height": 60, "table": "sales", "title": "월별 매출",
  "category": "month", "values": ["amount|매출", "cost|비용"], "format": "#,##0"}
```

| 속성 | |
|---|---|
| `kind` | `column`(세로 막대), `bar`(가로 막대), `line`(꺾은선), `area`(영역), `pie`(원형), `donut`(도넛) |
| `category` | 가로축의 자리, 원형에서는 조각이 되는 식 |
| `values` | 계열마다 한 줄. `식` 또는 `식\|이름`. 원형은 첫 줄만 그립니다 |
| `seriesBy` | 값마다 계열을 하나씩 만드는 식. `values`는 첫 줄만 씁니다 |
| `total` | `sum`, `avg`, `min`, `max`, `count` |
| `link`, `filter`, `sort` | `data` 밴드와 같습니다. `link`를 적으면 차트가 놓인 밴드의 행에 딸린 행만 그립니다 |
| `stacked` | 막대와 영역을 쌓습니다 |
| `showValues`, `showLegend` | 막대에 값 쓰기, 범례 |
| `colors` | 계열 순서대로 쓸 색. 원형은 조각 순서입니다 |

차트는 전체 데이터를 그리므로 보통 `title`이나 `summary` 밴드에 놓습니다. `data` 밴드에 놓으면 행마다 나옵니다. 인쇄, PDF, Excel에는 300 dpi 그림으로 들어갑니다. 아주 큰 차트는 해상도를 낮춥니다.

## HTML 글

`html` 항목은 글 항목과 같고, 글 안에서 기본 HTML 태그를 씁니다. 자동 높이, 스타일, 조건 서식도 그대로 됩니다.

```text
{"type": "html", "width": 90, "height": 20, "canGrow": true,
 "text": "<b>[name]</b> 님께 <font color=\"#C00000\">[amount|#,##0]원</font>을 청구합니다.<ul><li>납기 [due]</li></ul>"}
```

| 태그 | |
|---|---|
| `b` `strong` `i` `em` `u` `ins` `s` `strike` `del` | 굵게, 기울임, 밑줄, 취소선 |
| `sub` `sup` `small` `big` `mark` `code` | 아래 첨자, 위 첨자, 작게, 크게, 형광, 고정 폭 |
| `font` | `color`, `size`(1~7 또는 `14pt`), `face` |
| `span`과 모든 태그의 `style` | `color`, `background-color`, `font-size`, `font-family`, `font-weight`, `font-style`, `text-decoration`, `text-align` |
| `br` `p` `div` `center` `h1`~`h6` `hr` | 줄과 문단. `align`으로 정렬합니다 |
| `ul` `ol` `li` | 목록 |
| `a href` | 링크. PDF에서도 눌립니다 |

- 글에서 줄을 바꾸면 인쇄에서도 줄이 바뀝니다.
- 데이터 값에 든 `<`는 글자로 나옵니다. 값의 태그를 쓰려면 `tagsInData`를 `true`로 둡니다.
- 모르는 태그는 빼고 내용만 인쇄하며, 템플릿 검사에서 알려 줍니다. 표와 그림은 `table`, `image` 항목을 쓰세요.
- 90도 단위가 아닌 각도로 돌린 글에는 배경색, `hr`, 링크가 나오지 않습니다.

## 도장

`stamp` 항목은 이름이나 단체명 위에 도장을 찍습니다. 인주 아래로 글자가 비치고, 농도가 고르지 않으며, 조금 기울어집니다. 화면, 인쇄, PDF, Excel에 같은 모양으로 나옵니다.

```text
{"type": "text", "name": "signer", "left": 0, "width": 60, "height": 8, "text": "대표 [ceo] (인)"},
{"type": "stamp", "over": "signer", "left": 24, "top": -4, "width": 15, "height": 15, "text": "[ceo]"}
```

| 속성 | |
|---|---|
| `kind` | `round`(둥근 개인 도장), `oval`(타원), `square`(네모 직인), `company`(법인 도장) |
| `text` | 새길 글. 비면 찍지 않습니다. 한글이 한두 자 모자라면 끝에 "인"이나 "의인"을 채웁니다(`oval` 제외) |
| `title` | 법인 도장의 가운데 글. 처음 값은 "대표이사의인"입니다 |
| `over` | 같은 밴드의 글 항목 이름. 글이 길어지거나 짧아져도 끝에서 같은 거리에 찍고, 글이 비면 찍지 않습니다 |
| `value`, `data` | 스캔한 도장. `value`는 그림 필드의 식, `data`는 base64 그림입니다. 종이 바탕은 빼고 인주만 찍습니다 |
| `color` | 인주 색. 비우면 붉은색이고, 스캔한 도장은 제 색입니다 |
| `tilt` | 기울기(도). 이름마다 조금씩 다릅니다. 0이면 똑바로 찍습니다 |
| `wear` | 인주가 고르지 않은 정도, 0~100 |

## 서명 코드

발급번호, 이름, 금액 같은 값을 발급자의 전자서명과 함께 QR 코드나 PDF417로 찍습니다. 공개 키를 가진 사람은 그 값이 발급한 그대로인지 확인할 수 있습니다. 서명할 글 항목이나 표의 칸에서 `signed`를 켜고, 리포트의 `signatureCode`로 코드의 종류를 정합니다. 코드는 쪽의 아래에 저절로 놓이고 종이에 인쇄할 때만 나옵니다.

```json
{"report": 1, "signatureCode": "qrCode", "signaturePlace": "bottomLeft",
 "bands": [{"type": "data", "table": "doc", "height": 40, "items": [
   {"type": "text", "width": 80, "height": 8, "text": "제 [no] 호", "signAs": "발급번호"},
   {"type": "text", "top": 10, "width": 80, "height": 8, "text": "[amount|#,##0]원", "signAs": "금액"}]}]}
```

| 리포트의 속성 | 뜻 |
|---|---|
| `signatureCode` | `none`(없음), `qrCode`, `pdf417`(쪽 맨 아래에 여백 안쪽 폭만큼 긴 띠) |
| `signaturePlace` | QR 코드의 자리. `bottomLeft`, `bottomCenter`, `bottomRight`, `topLeft`, `topCenter`, `topRight`, `custom` |
| `signatureLeft`, `signatureTop` | `custom`일 때 용지 모서리에서의 자리(mm). 이때는 자리를 비워 두지 않습니다 |
| `signatureSize` | QR 코드의 한 변, PDF417의 높이(mm). 0이면 30과 14 |
| `signatureAddress` | 확인하는 웹 페이지의 주소. 비워도 됩니다 |
| `signatureOn` | 코드가 보이는 곳. 기본은 `["print"]`. PDF로 발급하는 문서는 `["print", "export"]`로 적습니다 |

코드가 보이지 않는 미리보기와 PDF에서도 자리는 비워 두므로 쪽 나누기는 인쇄와 같습니다.

값의 이름은 `signAs`에 적습니다. 비워 두면 표에서는 왼쪽 칸의 글(`성명`), 그 밖에는 글에 든 필드의 이름이 됩니다. `signAs`만 적고 `signed`를 켜지 않은 항목도 코드에 들어갑니다.

코드에는 그 쪽에 인쇄된 글이 그대로 들어갑니다. 여러 사람의 증명서를 한 번에 인쇄하면 쪽마다 그 사람의 값에 따로 서명합니다. 한 쪽에 이름이 같고 글이 다른 값이 있으면 `금액 2`처럼 번호가 붙고, 서명할 값이 없는 쪽에는 코드가 없습니다. 코드의 자리만큼 본문이 짧아집니다.

서명하는 키는 템플릿에 넣지 않고 프로그램이 줍니다. 키 파일은 `TReportSigningKey.Create`로 만들어 `ToPem(암호)`로 저장합니다.

```pascal
uses Reporting.Signature;

FKey := TReportSigningKey.CreateFromFile('C:\keys\company.key.pem', Password);
Report1.SigningKey := FKey;
Report1.Print;
```

`SigningKey`에 넣은 키는 리포트가 없애지 않으므로 프로그램이 해제합니다. 키가 없거나 값이 코드에 다 들어가지 않으면 예외가 나고 리포트를 만들지 않습니다. 서명이 빠진 문서가 나가지 않게 하려는 것입니다. 코드의 한 칸이 0.25 mm보다 작으면 `Pages.Warnings`에 남으니 `signatureSize`를 키우거나 값을 줄이십시오. 코드 둘레는 네 칸 넘게 비워 둡니다.

PDF417은 스캐너용입니다. 휴대 전화의 기본 카메라는 대개 QR 코드만 읽으니 휴대 전화로 확인하게 하려면 QR 코드를 쓰십시오. 바코드 항목으로 놓는 PDF417도 항목을 가로로 길게 그리면 띠가 됩니다.

받은 쪽에서는 코드를 읽은 글과 공개 키로 확인합니다.

```pascal
var Found := TReportSignature.Check(CodeText, [TReportPublicKey.FromFile('company.pub.pem')]);
if Found.State = ssGenuine then
  for var Field in Found.Fields do
    Memo1.Lines.Add(Field.Name + ': ' + Field.Value);
```

`State`는 `ssGenuine`(서명이 맞음), `ssAltered`(값이 바뀜), `ssUnknownKey`(그 키의 공개 키가 없음), `ssUnreadable`(서명된 코드가 아님)입니다. 서명이 맞을 때만 `Fields`에 값이 들어 있습니다. 이 값을 화면에 보여 주고 사람이 종이와 비교하게 하십시오. 통째로 복사한 문서와 서명하지 않은 부분이 바뀐 것은 가려내지 못합니다. 코드를 다른 문서에 옮겨 붙여도 비교하면 드러나도록 문서 번호, 이름, 발급일에는 꼭 `signAs`를 지정하십시오.

코드의 내용은 표준 JWS(RFC 7515, ES256)이고 키는 OpenSSL과 같은 PEM 파일이라서 다른 언어나 웹 페이지에서도 확인할 수 있습니다. 리포트의 `signatureAddress`에 주소를 적으면 `주소#서명된 값` 모양이 되어 휴대 전화로 읽었을 때 그 주소가 열립니다.

확인하는 웹 페이지는 `Reporting.SignaturePage` 유닛으로 만듭니다. 공개 키가 들어 있는 HTML 파일 하나이고, 브라우저가 직접 서명을 확인하므로 서버 프로그램이 필요 없습니다. 코드의 값은 주소의 `#` 뒤에 있어 서버로 가지 않습니다.

```pascal
SaveReportSignaturePage('check.html', '한빛상사 증명서 확인', [PublicKey, OldPublicKey]);
```

파일은 https 주소에 올려야 합니다. http 주소에서는 브라우저가 서명 확인 기능을 막습니다. 위조한 종이의 코드는 가짜 페이지로 이어질 수 있으니, 확인하는 주소를 홈페이지에 알려 두십시오. lumi를 새 판으로 올린 뒤에는 페이지를 다시 만들어 올리십시오.

## 일련번호 바코드

문서 번호를 쪽마다 맨 위에 바코드로 찍습니다. 항목을 놓지 않고 리포트의 속성만 정합니다.

```json
{"report": 1, "serialCode": "code128", "serialNumber": "[no]", "bands": []}
```

| 리포트의 속성 | 뜻 |
|---|---|
| `serialCode` | `none`(없음), `code128`, `code39`, `qrCode`, `dataMatrix` |
| `serialNumber` | 찍을 번호. `발급-[no]`처럼 식을 넣을 수 있습니다 |
| `serialPlace` | `left`, `center`, `right`(기본) |
| `serialSize` | 막대의 높이나 정사각형 코드의 한 변(mm). 0이면 8과 15 |
| `serialText` | 코드 아래에 번호를 글자로도 찍습니다. 기본은 켜짐 |

코드의 자리만큼 본문이 아래에서 시작하므로 다른 항목과 겹치지 않습니다. 번호는 그 쪽이 시작할 때의 행에서 읽습니다. `code39`와 `code128`에는 한글을 넣을 수 없습니다. 넣을 수 없는 번호는 글자로만 찍고 `Pages.Warnings`에 남깁니다.

## 인쇄 농도

프린터 대화상자의 **농도**에서 50%(연하게)부터 150%(진하게)까지 고릅니다. 처음 값은 `InkLevel`로 정하고, 미리보기도 이 농도로 보입니다.

```pascal
Report1.InkLevel := 130;
Report1.Print;
```

글자, 선, 그림에 모두 적용되고 흰 바탕은 그대로입니다. 이미 검은 글자는 더 진해지지 않습니다. 회색 글자, 연한 색, 사진, 도장이 진해집니다. 연하게 하면 검은 글자도 회색이 되어 토너를 덜 씁니다. 바코드와 QR 코드도 함께 연해지므로 읽히는지 먼저 확인하십시오. PDF와 Excel 같은 파일에는 적용하지 않습니다. 리포트가 아닌 인쇄(그리드 등)는 `TPrintOptions.InkLevel`을 씁니다.

## 바코드 번짐 보정

레이저 프린터의 토너는 조금 번져서 바코드의 흰 칸을 메웁니다. 인쇄할 때는 바코드 모서리를 프린터의 점에 맞추고, 검은 칸의 오른쪽과 아래쪽을 `BarcodeTrim`만큼 줄여 찍습니다. 단위는 1/1000 mm이고 처음 값은 40입니다(600 dpi에서 한 점). 프린터의 점 단위로 반올림하며, 한 칸의 1/3을 넘게 줄이지는 않습니다. 해상도는 프린터 드라이버가 알려 주는 값을 씁니다. 300 dpi 드라이버에서는 한 점이 85이므로 40은 0점이 되어 줄이지 않습니다. 작은 코드를 찍으려면 600 dpi를 지원하는 드라이버를 쓰십시오.

```pascal
Report1.BarcodeTrim := 80;
Report1.Print;
```

작은 코드가 뭉개져 나오는 프린터에서는 값을 키우고, 선이 가늘게 나오는 프린터에서는 0으로 두십시오. 1차원 바코드는 막대의 폭만 줄입니다. 미리보기와 PDF, Excel 같은 파일에는 적용하지 않습니다. 리포트 뷰어에도 같은 속성이 있습니다.

## 용도별 표시

항목의 `showOn`에 `preview`(미리보기), `print`(인쇄), `export`(PDF, Excel, 그림 파일) 가운데 보일 곳을 적습니다. 적지 않으면 모두 보입니다. 빠진 곳에서도 자리는 남으므로 쪽 나눔은 어디서나 같습니다.

```text
{"type": "image", "data": "...", "showOn": ["preview", "export"]}
```

인쇄된 양식 용지에 값만 찍을 때 양식 그림을 이렇게 두면 종이에는 값만 나옵니다. PDF로 저장할 때 빠진 그림은 파일에도 들어가지 않습니다.

PNG, JPEG, GIF, BMP 그림은 그대로 넣습니다. WebP, TIFF, 아이콘처럼 Windows가 읽을 수 있는 다른 형식은 PNG로 바꿔 넣습니다. 읽을 수 없는 그림은 빼고 결과의 `Warnings`에 항목의 이름과 형식을 남깁니다.

SVG는 인쇄할 크기에 맞춰 600 dpi로 그려 넣으므로 크게 찍어도 거칠지 않습니다. `Vcl.Report`를 쓰는 프로그램에서만 나옵니다. 그리지 못하는 요소(`filter`, `textPath` 등)가 있으면 `Warnings`에 그 이름을 남깁니다. 그릴 수 있는 것은 [SVG](svg.md)에 있습니다.

## 공통 템플릿

`form` 항목은 다른 템플릿의 밴드 하나를 그 자리에 그립니다. 회사 머리글이나 결재란을 파일 하나에 두고 여러 리포트가 함께 씁니다.

```text
{"type": "form", "left": 120, "top": 0, "width": 60, "source": "common.lumireport", "band": "approval",
  "values": ["drafter=[writer]"]}
```

| 속성 | |
|---|---|
| `source` | 공통 템플릿 파일. 이 템플릿이 있는 폴더에서 찾습니다 |
| `band` | 그 템플릿에서 그릴 밴드의 `name`. 비우면 첫 밴드입니다 |
| `values` | 공통 템플릿에 넘길 값. `이름=식`을 한 줄에 하나씩 적습니다 |

공통 템플릿 안의 식은 이 리포트의 필드와 매개변수를 읽습니다. `values`에 적은 이름이 있으면 그것을 먼저 씁니다. 스타일은 공통 템플릿의 것을 먼저 찾고, 그림 파일은 공통 템플릿의 폴더에서 찾습니다. 항목의 높이는 공통 템플릿 밴드의 높이를 따릅니다. 공통 템플릿의 항목 이벤트는 공통 템플릿의 `script`에 있는 함수를 부릅니다. 식에서 부른 함수는 공통 템플릿의 `script`에서 먼저 찾고, 없으면 이 리포트의 것을 씁니다.

템플릿을 폼에 넣어 둔 `TReport`는 공통 템플릿을 실행 파일 폴더에서 찾습니다. 공통 템플릿이 파일이 아니면 `OnLoadForm`에서 템플릿 글을 줍니다.

```pascal
procedure TMainForm.Report1LoadForm(ASender: TObject; const ASource: string; var AText: string;
  var AHandled: Boolean);
begin
  AText := Forms.TemplateOf(ASource);
  AHandled := True;
end;
```

## 여러 서식 묶기

`TReportBundle`은 여러 리포트를 문서 하나로 이어 미리 보고, 인쇄하고, 저장합니다. 맨 앞에 표지를 둘 수 있습니다.

```pascal
ReportBundle1.Title := '2026년 12월 거래 서류';
ReportBundle1.Cover := CoverReport;
ReportBundle1.Reports.Add(QuoteReport);
ReportBundle1.Reports.Add(LedgerReport, '거래명세서');
ReportBundle1.Reports.Add('C:\work\terms.lumireport');
ReportBundle1.Print;
ReportBundle1.ExportPdf('C:\work\december.pdf');
```

| 속성 | |
|---|---|
| `Reports` | 묶을 리포트. `Report`나 `FileName` 가운데 하나를 적습니다. `Title`은 표지의 목록과 목차에 나오고, 비우면 템플릿의 제목을 씁니다. `Enabled`를 끄면 빠집니다 |
| `Cover`, `CoverFile` | 표지로 쓸 리포트나 템플릿 파일. 비우면 표지가 없습니다 |
| `Numbering` | `bnEach`는 리포트마다 1쪽부터, `bnThrough`는 `Page`와 `TotalPages`를 전체에 이어서 셉니다 |
| `NewSheet` | 양면으로 인쇄할 때 리포트마다 새 종이에서 시작합니다. 홀수 쪽으로 끝나면 빈 쪽을 하나 넣습니다 |

표지도 보통 템플릿입니다. 묶음이 `contents` 표에 리포트의 목록을 넣어 주므로 데이터 밴드 하나로 목차를 만듭니다. 열은 `number`(순서), `title`(제목), `page`(시작하는 쪽), `pages`(쪽수)입니다. 쪽은 표지를 빼고 셉니다.

어느 템플릿에서나 `[BundleTitle]`은 묶음의 제목, `[BundlePage]`와 `[BundlePages]`는 묶음 전체에서의 쪽 번호와 쪽수입니다. 묶지 않은 리포트에서는 그 리포트의 제목과 쪽을 냅니다.

- 용지의 크기와 방향은 리포트마다 달라도 됩니다. 종이에 인쇄할 때는 방향이 다른 쪽을 돌려 찍습니다.
- `Preview`와 `Print`는 템플릿이 묻는 조건을 차례로 묻습니다. 이름이 같은 매개변수는 한 번만 묻습니다. 코드에서는 `Parameters`가 모든 리포트에 값을 줍니다.
- PDF의 책갈피에는 리포트가 한 줄씩 들어가고 각 리포트의 목차는 그 아래에 놓입니다. Excel은 리포트마다 시트 하나, 한글 문서는 구역 하나가 됩니다.
- 파일에서 읽는 리포트에 데이터를 주려면 `OnLoadReport`를 씁니다.
- 폼의 뷰어에서 보려면 `ReportViewer1.LoadPages(ReportBundle1.Prepare)`를 부릅니다.
- `LoadFromFile`과 `SaveToFile`은 묶음을 `.lumibundle` 파일로 주고받습니다.

화면이 없는 프로그램에서는 `Reporting.Bundle`의 `TReportBundleMaker`를 씁니다.

## 조건 묻기

매개변수에 `prompt`를 켜면 리포트를 보여 주거나 인쇄하기 전에 대화상자로 값을 묻습니다. 사용자가 취소하면 아무것도 찍지 않습니다.

```text
"parameters": [
  {"name": "from", "caption": "시작일", "kind": "date", "prompt": true, "required": true},
  {"name": "dept", "caption": "부서", "kind": "choice", "prompt": true,
   "table": "depts", "valueField": "code", "captionField": "title"},
  {"name": "withTotal", "caption": "합계 포함", "kind": "check", "prompt": true, "value": "true"}
]
```

| 속성 | |
|---|---|
| `kind` | `text`(글), `number`(숫자), `date`(날짜), `check`(체크), `choice`(목록에서 고르기) |
| `prompt` | 대화상자에서 묻습니다 |
| `required` | 비워 두면 대화상자가 닫히지 않습니다 |
| `value` | 처음에 들어 있는 값 |
| `choices` | 고를 값. `값` 또는 `값\|보이는 글`을 한 줄에 하나씩 적습니다 |
| `table`, `valueField`, `captionField` | 고를 값을 데이터의 표에서 읽습니다. 같은 값은 한 번만 나옵니다 |

답은 `TReport.Parameters`에 들어가므로 식에서 `[from]`처럼 쓰고, 밴드의 `filter`에도 씁니다. 다시 물을 때는 지난번 답이 들어 있습니다. `Preview`, `Print`, 뷰어의 `LoadReport`가 묻고, `Prepare`와 `ExportPdf`, `ExportExcel`은 묻지 않습니다. 코드에서 직접 물으려면 `AskParameters`를 부릅니다.

```pascal
if Report1.AskParameters then
  Report1.ExportPdf('ledger.pdf');
```

앱의 대화상자를 쓰려면 `OnAskParameters`에서 값을 받아 `Parameters`에 넣고 `AHandled`를 켭니다. 사용자가 닫았으면 `AAccepted`를 끕니다.

### 대화상자 디자인

묻는 화면을 직접 꾸미려면 템플릿의 `dialog`에 컨트롤을 적습니다. 컨트롤이 하나라도 있으면 `prompt`로 만든 화면 대신 그 화면이 뜨고, 컨트롤의 `parameter`에 적은 매개변수가 답을 받습니다. 값의 종류와 처음 값, 고를 목록은 매개변수에 적은 것을 그대로 씁니다.

```text
<dialog caption="조회 조건" width="360" height="170">
  <controls>
    <control name="period" kind="group" left="12" top="8" width="336" height="112" caption="기간과 금액" />
    <control name="fromLabel" left="28" top="36" width="80" caption="시작일" />
    <control name="fromEdit" kind="date" left="112" top="36" width="140" parameter="from" />
    <control name="withTotal" kind="check" left="12" top="130" width="188" caption="합계 줄 인쇄" parameter="withTotal" />
  </controls>
</dialog>
```

대화상자가 여러 개면 `<dialogs>` 안에 `<dialog name="..">`를 차례로 둡니다. 적힌 순서대로 하나씩 뜨고, 어느 하나를 닫으면 리포트를 만들지 않습니다. 한 매개변수는 한 대화상자에서만 묻습니다.

대화상자와 컨트롤에는 스크립트 함수를 붙일 수 있습니다.

| 속성 | 어디에 | 불리는 때 |
|---|---|---|
| `onShow` | `dialog` | 대화상자가 뜨기 전 |
| `onAccept` | `dialog` | 확인을 눌러 답을 읽은 뒤 |
| `onChange` | 입력 컨트롤 | 답이 바뀌었을 때 |
| `onClick` | `button` | 버튼을 눌렀을 때 |

함수는 객체 하나를 받습니다. 그 대화상자가 묻는 매개변수가 속성으로 들어 있고 `sender`는 컨트롤(또는 대화상자)의 이름입니다. 속성에 값을 넣으면 그 컨트롤에 나타납니다. `onAccept`와 `onClick`이 `false`나 글을 돌려주면 대화상자가 닫히지 않으며, 글은 메시지로 보입니다.

```text
function periodAccept(dialog) {
  if (dialog.from > dialog.to) return "기간을 확인하십시오";
}
```

| `kind` | |
|---|---|
| `label` | 글 |
| `edit` | 입력란. 매개변수가 숫자면 확인을 누를 때 숫자인지 봅니다 |
| `date` | 날짜 |
| `check` | 체크 상자 |
| `choice` | 목록에서 고르기. 목록은 매개변수의 `choices`나 `table`에서 옵니다 |
| `radio` | 라디오 버튼 묶음. `choice`와 같은 목록을 한꺼번에 보여 주고 `caption`이 테두리의 제목입니다 |
| `list` | 목록 상자. `choice`와 같은 목록을 펼쳐 놓습니다 |
| `group` | 다른 컨트롤을 둘러싸는 테두리 |
| `button` | 대화상자를 끝내는 버튼. `role`이 `ok`면 답을 읽고 진행하고 `cancel`이면 그만둡니다. `caption`을 비우면 확인, 취소로 나옵니다 |

자리와 크기는 96 DPI 기준 픽셀이고 화면 배율에 맞춰 커집니다. `button`이 하나도 없으면 확인과 취소 버튼이 대화상자 아래에 저절로 붙습니다. 하나라도 있으면 붙지 않으므로 `height`에 버튼 자리까지 넣습니다.

## 데이터 모듈

템플릿이 데이터를 스스로 가져오게 할 수 있습니다. 연결과 쿼리를 템플릿에 적어 두면 리포트를 준비할 때 쿼리가 돌고, 그 결과가 쿼리 이름의 표가 되어 밴드의 `table`에 쓰입니다.

```text
<connections>
  <connection name="main" driver="postgresql" server="db.example.com" database="shop"
    userName="report" password="${dbPassword}" />
  <connection name="api" kind="rest" baseUrl="https://api.example.com" auth="bearer" token="${apiToken}" />
</connections>
<queries>
  <query name="sales" connection="main">
    <sql><![CDATA[select product, amount from sales
where day >= :from
order by amount desc]]></sql>
  </query>
  <query name="orders" connection="api" path="/orders?from=${from}" rowsPath="data.items" />
</queries>
```

프로그램에서는 uses에 `Reporting.Sources`를 넣는데(패키지 `reportdata`) 이 유닛이 없으면 쿼리가 있는 템플릿은 준비할 때 오류를 냅니다. 쿼리와 같은 이름의 표를 프로그램이 `DataSets`로 이미 주었다면 쿼리 결과가 그 자리를 차지합니다.

| 연결의 속성 | |
|---|---|
| `kind` | `database`(기본), `rest` |
| `driver` | `sqlite`(기본), `postgresql`, `mysql`, `oracle`, `sqlserver`, `odbc`, `firebird` |
| `server`, `port`, `database`, `userName`, `password` | DB 접속 정보. SQLite는 `database`에 파일을 적고 상대 경로면 템플릿이 있는 폴더에서 찾습니다 |
| `options` | 드라이버에 넘길 `이름=값`을 한 줄에 하나씩. MySQL·MariaDB의 암호화는 `sslmode`로 정합니다(아래 표). SQL Server는 설치된 ODBC Driver 18, 17, Windows에 딸린 옛 드라이버 순으로 골라 씁니다. 옛 드라이버만 있으면 `date`·`datetime2` 열이 글자로 옵니다. Oracle의 `INTEGER`는 자릿수가 38이라 십진수로 오므로 정수로 받으려면 `NUMBER(10)`처럼 자릿수를 적습니다 |
| `onServer` | 켜면 리포트 서버에 있는 같은 이름의 연결. 주소와 암호는 저장하지 않습니다 |
| `baseUrl` | REST 서비스의 주소. 쿼리의 `path`가 뒤에 붙습니다 |
| `auth` | `none`, `bearer`(`token`), `apiKey`(`apiKeyHeader`와 `token`), `basic`(`userName`과 `password`) |
| `headers` | 함께 보낼 헤더를 `이름: 값`으로 한 줄에 하나씩 |
| `timeout` | 기다리는 시간(초). 기본 30 |

MySQL·MariaDB 연결의 암호화(TLS)는 `options`의 `sslmode`가 정합니다. 주소(`mysql://…?sslmode=require`)와 `TDatabase.Params`에도 똑같이 적습니다.

| `sslmode` | 암호화 | 서버 인증서 | 서버가 TLS를 못 하면 |
|---|---|---|---|
| `disable` | 안 함 | | 평문으로 접속 |
| `prefer` | 서버가 하면 함 | 확인 안 함 | 평문으로 접속 |
| `require` | 꼭 함 | 확인 안 함 | 실패 |
| `verify-full` | 꼭 함 | 인증서와 호스트 이름 확인 | 실패 |
| 적지 않음 | 꼭 함 | 인증서와 호스트 이름 확인 | 실패 |

- 적지 않으면 `verify-full`과 같습니다. 이 둘과 `require`는 서버가 TLS를 못 하면 계정 이름과 비밀번호 응답을 보내기 전에 끊고 "TLS is required but the server does not offer it"로 실패합니다. 평문으로 내려가지 않습니다.
- 믿지 못하는 망을 지나는 연결에는 `verify-full`을 쓰십시오. 서버가 자체 서명 인증서를 쓰면 `sslca=PEM 파일`로 그 CA를 함께 적습니다. `require`는 엿듣는 것만 막고 서버인 척 끼어드는 쪽은 막지 못합니다.
- **TLS를 끈 서버**에 접속하려면 서버에 TLS를 켜거나 `sslmode=disable`을 적으십시오. 0.4.0까지는 `sslmode`를 적지 않아도 이런 서버에 평문으로 접속했습니다.
- `prefer`로 적은 연결이 TLS를 끈 서버에 평문으로 붙으면 로그에 경고가 서버(호스트:포트)마다 한 번 남습니다.
- 연결이 실제로 암호화됐는지는 `TMySQLDatabase`의 `Encrypted`와 `CipherName`으로 확인합니다.
- 서버 주소가 `localhost`나 `127.0.0.1`이면 `sslca`를 주지 않는 한 인증서를 확인하지 않습니다.
- `verify-ca`(호스트 이름은 빼고 CA만 확인)는 없습니다. 적으면 오류입니다.
- 옛 표기도 그대로 듣습니다. `sslverify=0`은 `require`, `ssl=1`과 `sslca=PEM 파일`은 `verify-full`입니다. `sslmode`와 뜻이 어긋나게 함께 적으면 오류입니다.

SQL Server 연결의 암호화는 `encrypt`와 `trustservercertificate`가 정합니다.

- 아무것도 적지 않으면 `encrypt=yes`와 같습니다. 연결을 암호화하고 서버의 인증서를 확인합니다.
- 자체 서명 인증서를 쓰는 서버에는 `trustservercertificate=yes`를 적습니다. SQL Server를 설치하고 인증서를 따로 넣지 않았다면 대개 여기에 해당합니다. 이때는 엿듣는 것만 막고 서버인 척 끼어드는 쪽은 막지 못합니다.
- 암호화하지 않고 접속하려면 `encrypt=no`를 적습니다. 0.4.0까지는 `encrypt`를 적지 않으면 이렇게 접속했습니다.
- Windows에 딸린 옛 드라이버(`SQL Server`)에는 `trustservercertificate`가 듣지 않습니다. 자체 서명 인증서를 쓰는 서버라면 Microsoft ODBC Driver 18을 설치하십시오.
- `dsn`으로 접속하거나 다른 데이터베이스의 ODBC 드라이버를 쓰면 옵션에 적은 것만 넘깁니다. 암호화는 그 DSN과 드라이버의 설정을 따릅니다.

| 쿼리의 속성 | |
|---|---|
| `connection` | 쓸 연결의 이름 |
| `left`, `top` | 디자이너의 데이터 모듈에서 놓인 자리. 연결에도 있으며 리포트를 만드는 데는 쓰이지 않습니다 |
| `sql` | DB 쿼리. `:이름`은 같은 이름의 매개변수 값으로 묶입니다 |
| `method`, `path`, `body` | REST 호출. `method`를 비우면 `body`가 없을 때 GET, 있을 때 POST입니다. `body`는 JSON으로 보냅니다 |
| `rowsPath` | 응답 JSON에서 행 배열이 있는 자리(`data.items`). 비우면 응답이 배열일 때 그 배열을, 객체일 때 처음 나오는 배열을 씁니다. 배열이 없는 객체는 한 행이 됩니다 |
| `maxRows` | 읽을 행 수의 한도. 0이면 모두 읽습니다 |

REST의 `path`와 `body`, 헤더, 그리고 연결의 모든 글에는 `${이름}`으로 매개변수 값을 넣습니다. 주소에 들어가는 값은 URL 인코딩됩니다. 암호와 토큰은 파일에 적지 말고 `${dbPassword}`처럼 매개변수로 두었다가 프로그램이 `Parameters`에 넣어 주는 편이 안전합니다. 템플릿 파일은 누구나 열어 볼 수 있는 글이기 때문입니다.

조건을 묻는 리포트는 답을 받은 뒤에 쿼리를 돌리므로 사용자가 고른 기간이 `:from`에 들어갑니다. 목록 매개변수의 `table`이 쿼리 이름이면 그 쿼리만 대화상자를 띄우기 전에 먼저 돕니다.

## Excel로 저장

셀에는 글이 아니라 값이 들어갑니다. 숫자와 날짜는 서식과 함께 그대로 저장하므로 Excel에서 계산할 수 있습니다. 모든 쪽을 한 시트에 잇고, 쪽마다 되풀이하는 머리글은 한 번만 넣습니다. 쪽을 시트 하나씩으로 나누려면 `xsPages`를 넘깁니다.

Excel의 숫자는 15자리까지만 정확합니다. 그보다 긴 숫자는 끝자리가 바뀌지 않도록 리포트에 찍힌 글로 넣습니다.

```pascal
Report1.ExportExcel('C:\work\ledger.xlsx', xsPages);
```

여러 줄인 글이 인쇄할 때 잘리지 않도록 그 행은 리포트보다 조금 높아질 수 있습니다. HTML 글의 굵기, 색, 첨자는 그대로 들어가지만 글자 뒤의 형광색은 Excel 셀에 넣을 수 없어 빠집니다.

타원과 비스듬한 선, 배경과 워터마크는 넣지 않습니다. 다른 글과 완전히 겹친 글은 빠지고 `Pages.Warnings`에 남습니다.

## 한글 문서로 저장

한글에서 열어 고칠 수 있는 HWPX 파일로 저장합니다. 한글 프로그램이 없는 컴퓨터에서도 저장됩니다.

```pascal
Report1.ExportHwpx('C:\work\ledger.hwpx');
```

테두리나 배경색이 있는 글은 표가 되고 홀로 있는 글은 문단이 되므로, 내용을 늘리면 아래가 따라 내려갑니다. 리포트의 쪽이 바뀌는 곳에서 한글 문서도 쪽이 바뀝니다. 그림, 도장, 차트, 바코드와 선은 종이 위의 같은 자리에 놓입니다. 다른 글과 겹친 글도 그 자리에 뜬 표로 들어갑니다.

90도와 270도로 돌린 글은 세로쓰기가 되고, 다른 각도의 글은 돌리지 않고 넣습니다. 링크와 워터마크는 넣지 않습니다. 용지의 크기나 방향이 바뀌는 곳에서 구역을 나눕니다.

## PDF 암호

여는 암호를 걸거나 인쇄, 복사, 수정을 막습니다. AES-256으로 암호화합니다.

```pascal
var Protection := TReportPdfProtection.WithPassword('1234');
Protection.AllowCopy := False;
Report1.ExportPdf('C:\work\ledger.pdf', Protection);
```

인쇄와 복사 제한은 PDF 뷰어가 지키는 약속입니다. 내용을 감추려면 여는 암호를 거십시오. 툴바와 미리보기에서 PDF로 내보내면 파일 이름을 정한 뒤에 암호, 허용할 일, PDF/A, 첨부 파일을 묻는 대화상자가 나옵니다.

## PDF/A와 첨부 파일

PDF/A는 오래 보관할 문서의 규격입니다. 글꼴과 색 정보를 모두 파일에 넣어서 다른 컴퓨터에서 나중에 열어도 같게 보입니다.

```pascal
var Options := TReportPdfOptions.Default;
Options.Archive := True;
Options.Attachments := [TReportPdfAttachment.FromFile('C:\work\invoice.xml')];
Report1.ExportPdf('C:\work\invoice.pdf', Options);
```

첨부 파일이 없으면 PDF/A-2b, 있으면 PDF/A-3b로 저장합니다. PDF/A에는 암호나 제한을 걸 수 없어서 `Options.Protection`과 함께 쓰면 `EReportPdf` 예외가 납니다.

첨부 파일은 PDF/A가 아닌 PDF에도 넣을 수 있습니다. 메모리에 있는 내용은 `TReportPdfAttachment.FromBytes('data.csv', Bytes)`로 넣고, 설명은 `Description`에, 문서와의 관계는 `Relation`에 적습니다. 암호를 건 PDF에서는 첨부 파일도 암호화합니다.

## 그리드와 컨트롤을 PDF로 저장

`SavePrintableToPdf`는 인쇄할 수 있는 것(그리드 같은 컨트롤, 리포트)을 대화상자 없이 PDF 파일로 저장합니다. 프린터를 거치지 않으므로 프린터가 없는 컴퓨터에서도 같은 파일이 나옵니다.

```pascal
var Options := TPrintOptions.Default;
Options.Title := '거래 내역';
Options.MarginMM := 10;
if not SavePrintableToPdf(Grid1, 'C:\work\ledger.pdf', Options, True) then   // True: 가로
  ShowMessage('저장하지 못했습니다');
```

용지는 A4입니다. 다른 크기는 그 뒤의 인자에 너비와 높이를 mm로 줍니다. 쪽 범위는 `Options.FromPage`와 `Options.ToPage`로 정합니다.

쪽은 화면에 그리는 그대로 들어갑니다. 글자는 글자로 들어가서 PDF에서 찾고 복사할 수 있고 선과 면은 확대해도 선명합니다. 글꼴은 쓴 글자만 추려 넣고 같은 그림은 여러 번 그려도 파일에 한 번만 들어갑니다. 줄바꿈과 쪽 나눔은 미리보기와 같습니다.

PDF로 옮길 수 없는 것은 그 부분만 그림으로 들어갑니다. 그림 붓으로 칠한 면, 이모지 같은 색 글리프, 가변 글꼴이나 OpenType(CFF) 글꼴의 글자(도형으로 들어가 찾기와 복사가 안 됩니다)가 그렇습니다. 마지막 인자(기본 150 dpi)가 이런 그림의 해상도입니다. 무엇이 바뀌었는지는 저장한 뒤 `TPrintPdf.LastResult`(`Vcl.PrintPdf`)의 `Notes`에 쪽 번호와 함께 남고 로그의 `PRINT` 태그에도 나옵니다.

```pascal
if not TPrintPdf.LastResult.IsVector then
  ShowMessage(string.Join(#13#10, TPrintPdf.LastResult.Notes));
```

쪽마다 그림 한 장으로 넣으려면(글자를 고를 수 없게 하려는 경우) `Options.ExportOptions := [peoRasterPages]`로 정합니다. 그때는 마지막 인자가 쪽 그림의 해상도입니다. 미리보기 창의 PDF 저장도 같은 방식으로 글자와 선을 넣습니다.

암호를 걸거나 만든 이를 적으려면 `TPrintPdf.SaveToFile`을 씁니다.

```pascal
var Settings := TPrintPdfSettings.Default;
Settings.Protection := TReportPdfProtection.WithPassword('1234');
Settings.Author := '한빛상사';
if TPrintPdf.SaveToFile(Grid1, 'C:\work\ledger.pdf', Options, Settings).Pages = 0 then
  ShowMessage('저장하지 못했습니다');
```

`Settings.Created`에 시각을 정해 두면 같은 내용은 언제 저장해도 같은 파일이 됩니다(암호를 건 파일은 저장할 때마다 다릅니다).

PNG 같은 다른 형식은 `TPrintExport.SaveToFile`(`Vcl.PrintExport`)을 씁니다. 파일의 확장자로 형식을 고릅니다.

## 식

글, HTML 글, 표의 셀 안에 `{{필드}}`나 `{{식|서식}}`을 씁니다. 이름에 빈칸이 있어도 `{{주문 번호}}`처럼 그대로 씁니다. 대괄호로 쓴 `[식]`과 `[식|서식]`도 같습니다. 대괄호 안에서는 빈칸이 있는 이름을 `[{주문 번호}]`로 씁니다. 글자 `[`는 `[[`로 적습니다.

```text
[product]
[amount * qty|#,##0]
[SUM(amount)|#,##0]
[IF(amount < 0, '환불', '')]
[Page] / [TotalPages]
```

| 함수 | |
|---|---|
| 조건 | `IF` `IIF` `ISNULL` `NVL` `COALESCE` `NULLIF` `CHOOSE` `SWITCH` `DECODE` `BETWEEN` `INLIST` `ISEMPTY` `ISNUMBER` `ISDATE` `ALLOF` `ANYOF` |
| 숫자 | `ABS` `ROUND` `ROUNDUP` `ROUNDDOWN` `TRUNC` `INT` `CEILING` `FLOOR` `SIGN` `MOD` `DIV` `SAFEDIV` `PERCENT` `POWER` `SQRT` `EXP` `LN` `LOG` `LOG10` `PI` `SIN` `COS` `TAN` `ASIN` `ACOS` `ATAN` `DEGREES` `RADIANS` `MAXIMUM` `MINIMUM` |
| 글자 | `UPPER` `LOWER` `PROPER` `TRIM` `LTRIM` `RTRIM` `LENGTH` `SUBSTR` `LEFT` `RIGHT` `MID` `INSTR` `CONTAINS` `STARTSWITH` `ENDSWITH` `OCCURS` `WORD` `REPLACE` `INSERT` `REMOVE` `MASK` `LPAD` `RPAD` `REPEAT` `SPACE` `CONCAT` `JOIN` `REVERSE` `ASC` `CHR` `NEWLINE` |
| 날짜 | `DATE` `TIME` `YEAR` `MONTH` `DAY` `HOUR` `MINUTE` `SECOND` `QUARTER` `WEEK` `DAYOFWEEK` `DAYOFYEAR` `DAYSINMONTH` `ISLEAPYEAR` `MONTHNAME` `DAYNAME` `KOREANDAY` `ADDDAYS` `ADDWEEKS` `ADDMONTHS` `ADDYEARS` `ADDHOURS` `ADDMINUTES` `ADDSECONDS` `DATEDIFF` `DAYSBETWEEN` `MONTHSBETWEEN` `YEARSBETWEEN` `AGE` `FIRSTDAY` `LASTDAY` `EOMONTH` `FIRSTDAYOFYEAR` `LASTDAYOFYEAR` `DATEONLY` `TIMEONLY` |
| 서식 | `FORMAT` `FORMATNUMBER` `FORMATCURRENCY` `FORMATPERCENT` `FORMATDATE` |
| 변환 | `TONUMBER` `TOINT` `TOTEXT` `TOBOOL` `TODATE` `TOROMAN` `TOLETTERS` `TOWORDS` `HEX` `KOREAN` `HANJA` `KOREANWON` `KOREANMONEY` `HANJAMONEY` `KOREANUNIT` `WON` `WONSIGN` `MONEYWORDS` |
| 집계 | `SUM` `AVG` `MIN` `MAX` `COUNT` |
```text
[SWITCH(amount >= 1000, '우수', amount >= 0, '보통', '환불')]
[SAFEDIV(amount, qty, 0)|#,##0.0]
[MASK(resident_no, 9)]
[JOIN(' ', city, district, street)]
[AGE(birthday)]세
[KOREANWON(total)]
```

- 인자가 비어 있으면(null) 결과도 비어 있습니다. `NVL`, `COALESCE`, `ISEMPTY`, `SAFEDIV`처럼 빈 값을 다루려고 있는 함수는 예외입니다.
- 0으로 나누는 `MOD`, `DIV`, `PERCENT`는 오류 대신 빈 값을 냅니다. `SAFEDIV`는 셋째 인자를 대신 냅니다.
- 템플릿의 쿼리로 읽은 금액과 데이터셋의 십진수 필드(`ftFMTBcd`, `ftCurrency`)는 15자리를 넘어도 합계, 반올림, `KOREAN` 같은 함수에서 끝자리까지 맞습니다.
- `CEILING`, `FLOOR`, `ROUNDUP`, `ROUNDDOWN`의 둘째 인자는 소수 자릿수입니다. `-2`면 백 단위입니다.
- `DATEDIFF(시작, 끝, 단위)`의 단위는 `y` `m` `w` `d` `h` `n` `s`이고 생략하면 일수입니다. 달과 해는 달력으로 셉니다. 24일에서 다음 달 24일이 한 달입니다.
- `DAYOFWEEK`는 일요일이 1입니다. `WEEK`는 ISO 8601 주차입니다. `MONTHNAME`과 `DAYNAME`은 Windows에 설정된 언어로 나옵니다.
- `MASK(글, 첫 자리, 글자 수, 가릴 글자)`는 그 자리부터 가립니다. 글자 수를 빼면 끝까지입니다.
- 금액: `KOREANMONEY(12000)`은 `일금일만이천원정`, `HANJAMONEY`는 `金壹萬貳阡원整`, `KOREANUNIT(123456789)`는 `1억2345만6789`, `WON(12000)`은 `12,000원`, `WONSIGN(1230000)`은 `₩1,230,000.-`, `MONEYWORDS(12.5)`는 `twelve dollars and fifty cents`입니다. 앞뒤에 붙는 말과 화폐 단위는 인자로 바꿉니다. 한글·한자 금액은 숫자를 끼워 넣지 못하게 빈칸 없이 붙여 씁니다.
- `TOWORDS`는 영어로, `KOREAN`은 한글로, `HANJA`는 壹貳參 갖은자로 수를 적습니다.
- `MAXIMUM`과 `MINIMUM`은 인자들 가운데에서 고릅니다. `MAX`와 `MIN`은 행들의 집계입니다.
- 함수의 목록과 부르는 형태(`ROUND(number, digits)`)는 코드에서 `ReportFunctions`로 읽습니다.

### 함수 라이브러리

함수의 설명과 직접 만든 함수는 XML 파일에 적어 두고 `LoadReportFunctionLibraryFile`로 읽습니다(`Reporting.FunctionLibrary`). 폴더의 `*.xml`을 한꺼번에 읽을 때는 `LoadReportFunctionLibraries`를 씁니다.

```text
<functions xmlns="https://lumistudio.dev/schema/report-functions/1" version="1">
  <function name="ROUND">
    <description lang="ko">소수 자릿수에서 반올림</description>
    <description lang="en">Rounds at a number of decimals</description>
  </function>
  <function name="VAT" kind="number" parameters="amount, rate" expression="ROUND(amount * NVL(rate, 0.1), 0)">
    <description lang="ko">부가세</description>
  </function>
</functions>
```

- `expression`이 없는 줄은 이미 있는 함수에 설명만 붙입니다. 설명은 `ReportFunctions`의 `Description`으로 나오고, 앱의 언어에 맞는 줄이 없으면 영어 줄을 씁니다.
- `expression` 대신 `<script>`를 두면 자바스크립트로 적은 함수가 됩니다. 함수의 중괄호 안에 들어갈 문장만 적습니다. `<script>return amount &lt; 0 ? "환불" : "판매";</script>`처럼 쓰고 결과는 `return`으로 돌려줍니다. 리포트의 스크립트 안에서 실행되므로 `row`와 `params`도 쓸 수 있습니다. 템플릿의 스크립트에 같은 이름의 함수가 있으면 그 함수가 불립니다.
- `expression`이 있으면 새 함수가 됩니다. `parameters`에 적은 이름을 식 안에서 쓰고 `[VAT(amount)]`처럼 부릅니다. 빼고 부른 인자는 비어 있는 값(null)입니다.
- `kind`는 `logic`, `number`, `text`, `date`, `format`, `convert`, `other` 가운데 하나이고 목록에서 묶이는 자리를 정합니다.
- 같은 이름을 다시 등록하면 나중 것이 남습니다. 식을 읽지 못하면 함수 이름과 함께 오류가 납니다.
- 파일을 코드에서 고칠 때는 `TReportFunctionLibrary`를 씁니다. `LoadFromFile`로 읽어 `Functions`를 고친 뒤 `SaveToFile`로 쓰고, `Register`와 `Unregister`로 등록하거나 거둡니다. 함수 하나는 `Problem`으로 잘못된 곳을 묻고 `EvaluateText('200, 150')`로 등록하기 전에 돌려 봅니다.

집계의 범위는 놓인 밴드가 정합니다. 그룹 바닥글이면 그 그룹, 쪽 바닥글이면 그 쪽입니다. 둘째 인자로 `page`, `running`, `group`, `all`을 적어 바꿀 수 있습니다. 머리글에서도 합계를 쓸 수 있습니다.

## 스크립트

식으로 안 되는 계산은 템플릿의 `script`에 자바스크립트 함수로 적고, 식에서 그 함수를 부릅니다.

```text
"script": [
  "function grade(amount) {",
  "  return amount >= 1000 ? '우수' : amount >= 0 ? '보통' : '환불';",
  "}"
]
```

```text
[name] [grade(amount)]
```

- `value("식")`은 리포트의 값을 읽습니다. `value("amount")`, `value("SUM(amount)")`, `value("Page")`처럼 식에 쓰는 것은 모두 됩니다.
- `row.amount`는 지금 행의 필드, `params.closing`은 매개변수입니다. 이름에 빈칸이 있으면 `row["unit price"]`로 적습니다. 둘 다 읽기 전용이고 없는 이름을 읽으면 오류입니다.
- 금액은 `value("price * qty")`처럼 식으로 계산하는 편이 정확합니다. 스크립트의 숫자는 15자리까지만 정확합니다. 그보다 긴 값을 스크립트가 읽으면 미리보기에 경고가 나옵니다.
- 자릿수 구분은 `FORMAT(n, "#,##0")`으로 합니다. `toLocaleString()`은 쉼표를 넣지 않습니다.
- `rows("sales")`는 표의 모든 행을 객체 배열로 줍니다. `rows("sales").filter(r => r.amount < 0).length`처럼 씁니다. 읽기 전용이고 없는 표나 필드는 오류입니다. 표 전체를 스크립트로 옮기므로 합계만 필요하면 `value("SUM(amount)")`가 빠릅니다.
- `log(값, …)`은 확인용 기록을 남깁니다. 앱에서는 `TReport.OnScriptLog`로 받습니다.
- HTML 항목에 넣을 글은 `escapeHtml(text)`로 바꿔서 넣습니다.
- 스크립트는 엄격 모드(strict)로 실행됩니다. 선언하지 않은 변수에 값을 넣으면 오류입니다.
- `onBand(name, kind)` 함수를 두면 밴드를 찍기 전에 부릅니다. `false`를 돌려주면 그 밴드는 찍지 않습니다. `kind`는 `title`, `data`, `groupHeader`처럼 템플릿에 적는 이름입니다.
- 식의 함수는 스크립트에서도 그대로 부릅니다. `KOREANMONEY(ABS(n))`, `ROUND(n / 7, 1)`처럼 대문자 이름으로 적습니다. 집계는 `value("SUM(amount)")`로 읽습니다. 스크립트에 같은 이름의 함수를 적으면 스크립트 안에서는 그 함수가 불립니다.
- 날짜는 `Date`로 주고받습니다.
- 스크립트는 파일, 네트워크, 타이머를 쓸 수 없습니다. 함수 하나가 5초를 넘기면 멈추고 오류가 됩니다(`ReportScriptTimeLimit`). 남이 만든 템플릿을 찍는 서버에서는 `ReportScriptTotalLimit`에 리포트 하나의 스크립트가 모두 합쳐 쓸 수 있는 밀리초를 정합니다. 0이면 제한이 없습니다.
- 중단점과 한 줄씩 실행을 프로그램에 넣으려면 `Reporting.ScriptDebug`의 `TReportScriptDebugger`를 스크립트의 글로 만들고, `Breakpoints`와 `OnPause`를 정한 뒤 리포트를 만드는 동안 `ReportScriptDebugger`에 둡니다.
- 스크립트가 있는 템플릿을 아예 받지 않으려면 `TReport.RunScripts`를 `False`로 둡니다. 만드는 중에 그만두려면 `TReport.Cancel`을 부릅니다. 다음 밴드에서 멈추고 `EReportCancelled`가 납니다.

### 이벤트

항목과 밴드의 `onBeforePrint`, 밴드의 `onAfterPrint`, 리포트의 `onStart`와 `onStartPage`에는 스크립트 함수 이름을 적습니다. 엔진은 그때마다 그 함수를 부릅니다.

```text
"script": [
  "function amountBeforePrint(item) {",
  "  if (item.value < 0) { item.color = '#C00000'; item.bold = true; }",
  "}"
],
"bands": [{"type": "data", "table": "sales", "items": [
  {"type": "text", "name": "amount", "text": "[amount]", "onBeforePrint": "amountBeforePrint"}
]}]
```

- 항목의 함수는 `item`을 받습니다. `name`, `type`, `visible`이 있고 글 항목은 `text`, `value`, `format`, `color`, `fill`, `bold`, `italic`, `underline`, `strikeout`, `fontSize`, `fontName`, `horzAlign`(`left` `center` `right` `justify` `distribute`)도 있습니다. 함수가 바꾼 값대로 찍습니다.
- `name`, `type`, `kind`, `page`, `repeated`, `sender`는 읽기 전용입니다. 여기에 값을 넣거나 `item.colour`처럼 없는 속성에 값을 넣으면 오류입니다. `color`에 `red`, `bold`에 `1`을 넣는 것처럼 맞지 않는 값도 오류입니다.
- `value`만 바꾸면 항목의 서식을 입혀 찍고 Excel 파일에도 새 값이 들어갑니다. `text`만 바꾸면 Excel에도 그 글이 들어갑니다. 둘 다 바꾸면 종이에는 `text`, Excel에는 `value`가 들어갑니다.
- 다른 항목에는 저마다의 속성이 있습니다. 바코드는 `text`, 체크 상자는 `checked`, 선은 `color`와 `lineWidth`, 도형은 `color`, `lineWidth`, `fill`입니다.
- 표의 칸에도 `onBeforePrint`를 적습니다. 글 항목과 같은 속성에 칸의 자리인 `row`와 `column`(1부터)이 더 있고 `name`은 표의 이름입니다. 지금 행의 값은 `item.row`가 아니라 `row.amount`로 읽습니다.
- 교차표의 `onCellPrint`는 모든 칸에서 부릅니다. `kind`가 `corner`, `column`, `row`, `value`, `total` 가운데 하나이고 `row`와 `column`은 그 칸이 놓인 행과 열의 제목입니다.
- 밴드의 `onBeforePrint` 함수는 `name`, `kind`, `visible`을 받습니다.
- `false`를 돌려주거나 `visible`을 `false`로 두면 그 항목이나 밴드는 찍지 않습니다.
- `onStart`는 첫 밴드 앞에서 인자 없이 부르고 `onStartPage`는 쪽이 시작될 때 `page`(쪽 번호)를 넘겨 부릅니다.
- `onAfterPrint`는 밴드가 종이에 놓일 때마다 한 번 부르고 `name`, `kind`, `page`, `repeated`를 넘깁니다. 다음 쪽에 되풀이한 머리글이면 `repeated`가 `true`입니다. 이미 찍은 뒤라 값을 바꿀 수 없습니다.
- 횟수를 세거나 더하는 일은 `onAfterPrint`에서 하세요. `onBeforePrint`는 한 행에 한 번 부르지만, 쪽 번호처럼 달라진 값을 읽었거나 그사이 `onStartPage`나 `onAfterPrint`가 실행됐으면 다시 부릅니다.
- `Math.random()`은 쪽수를 세느라 리포트를 두 번 만들어도 같은 순서로 나옵니다.
- 이벤트에 적은 함수가 스크립트에 없으면 오류입니다.
- 데이터 모듈의 쿼리에는 `onBeforeQuery`를 적습니다. 함수가 받는 것은 매개변수와 쿼리 이름 `sender`입니다. 매개변수를 바꾸면 그 쿼리에만 쓰이고, `false`를 돌려주면 쿼리를 실행하지 않아 표가 비어 있습니다. 행을 읽기 전이라 `row`, `rows()`, `value()`는 오류입니다.
- 대화상자의 함수에서는 매개변수만 읽습니다. 아직 행이 없어 `row`와 `value()`는 오류입니다.

스크립트 오류는 `EReportScript`입니다. `FunctionName`, `Line`, `BandName`, `ItemName`, `Row`, `Page`에 자리가 있고 메시지에도 `스크립트 3번째 줄, 밴드 rows, 항목 amount, 12번째 행`처럼 나옵니다. `Validate`는 인쇄하기 전에 스크립트를 읽어 보고 없는 함수와 필드를 찾습니다.

스크립트는 앱이 `Reporting.Script` 유닛을 쓸 때만 실행됩니다. 이 유닛은 `reportscript` 패키지에 있고 `lumiquickjs.dll`이 필요합니다. 쓰지 않는 앱은 스크립트가 있는 템플릿을 인쇄하지 않고 오류를 냅니다.

모르는 사람이 준 템플릿은 데이터 모듈부터 확인하십시오. 스크립트는 파일과 네트워크를 쓰지 못하지만, 데이터 모듈의 연결과 쿼리는 앱의 권한으로 실행됩니다.

```pascal
uses
  Reporting.Script;
```

## 템플릿 파일

`.lumireport`는 XML 문서 하나입니다. 용지와 밴드, 스타일, 매개변수, 스크립트, 대화상자, 데이터 모듈, 견본 데이터가 모두 이 파일에 들어가므로 파일 하나만 옮기면 리포트가 따라옵니다. 길이는 mm, 글자 크기는 pt, 색은 `#RRGGBB`로 적습니다.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<report xmlns="https://lumistudio.dev/schema/report/1" version="1" paper="A4">
  <meta>
    <title>매출 현황</title>
    <author>홍길동</author>
    <company>루미상사</company>
    <description>제품별 매출과 합계</description>
    <keywords>매출, 월간</keywords>
    <created>2026-12-25T10:00:00+09:00</created>
    <modified>2026-12-25T15:30:00+09:00</modified>
    <generator>MyApp 1.0</generator>
    <revision>3</revision>
  </meta>
  <bands>
    <band type="pageHeader" height="14">
      <items>
        <item type="text" width="100" height="10" text="매출 현황" fontSize="18" bold="true" />
      </items>
    </band>
    <band type="data" table="sales" height="7">
      <items>
        <item type="text" width="80" height="7" text="[product]" frame="bottom" />
        <item type="text" left="80" width="40" height="7" text="[amount|#,##0]" horzAlign="right" frame="bottom" />
      </items>
      <bands>
        <band type="dataFooter" height="8">
          <items>
            <item type="text" width="120" height="8" text="합계 [SUM(amount)|#,##0]" horzAlign="right" bold="true" />
          </items>
        </band>
      </bands>
    </band>
  </bands>
  <sampleData format="json"><![CDATA[{"sales": [{"product": "연필", "amount": 1200}, {"product": "공책", "amount": 3500}]}]]></sampleData>
</report>
```

- 속성 하나가 XML 특성 하나입니다. 이름은 인스펙터에 보이는 속성 이름을 소문자로 시작해 적습니다.
- 여러 개인 것은 묶는 요소 안에 하나씩 둡니다: `parameters`/`parameter`, `connections`/`connection`, `queries`/`query`, `styles`/`style`, `bands`/`band`, `items`/`item`, `rows`/`row`, `cells`/`cell`, `controls`/`control`.
- 여러 줄인 글(`script`, `sql`, `body`, `choices`, `conditions` 등)은 자식 요소의 CDATA에 적습니다.
- `frame`과 표의 `columns`처럼 값이 여럿인 속성은 빈칸으로 띄워 한 특성에 적습니다(`frame="left bottom"`).
- `meta`는 문서 정보입니다. `created`와 `modified`는 시간대가 붙은 ISO 8601 시각입니다. `generator`는 파일을 만든 프로그램, `revision`은 고친 횟수입니다. 인쇄 결과에는 영향이 없고 PDF로 저장하면 `title`, `author`, `description`, `keywords`가 문서 정보(제목, 작성자, 주제, 키워드)로 들어갑니다.
- `sampleData`는 디자이너에서만 쓰는 견본으로, JSON을 그대로 담습니다.

문서의 스키마(XSD)는 `Reporting.Model`의 `ReportXmlSchema`가 돌려줍니다. 파일로 적어 두면 XML 편집기나 다른 도구에서 템플릿을 검증할 수 있습니다.

```pascal
TFile.WriteAllText('lumireport.xsd', ReportXmlSchema, TEncoding.UTF8);
```

이 도움말의 다른 절에 있는 예제는 같은 내용을 JSON으로 적은 것입니다. 키 이름이 XML의 특성·요소 이름과 같고, JSON으로 된 템플릿도 그대로 읽습니다. 이름이 `.json`으로 끝나는 파일로 저장하면 JSON으로 적습니다.

모르는 속성이나 틀린 값이 있으면 읽을 때 자리(`bands[1].items[0].text`)를 붙여 알려 줍니다. 디자이너에서는 **템플릿 검사**로 필드 이름까지 확인합니다.

## 만든 페이지를 파일로 저장

`TReportPageFile`은 다 만든 리포트를 파일 하나(`.lumipages`)로 저장한다. 데이터와 템플릿 없이도 그대로 다시 보고, 인쇄하고, PDF로 저장할 수 있다.

```pascal
uses
  Reporting.PageFile;

TReportPageFile.SaveToFile(Report.Pages, 'invoice.lumipages');

var Pages := autofree TReportPageFile.LoadFromFile('invoice.lumipages');
```

스트림(`SaveToStream`, `LoadFromStream`)과 바이트(`ToBytes`, `FromBytes`)도 된다. 읽을 수 없는 파일은 `EReportPageFile`이다. 한 쪽을 PNG로 만들 때는 `Vcl.Report`의 `ReportPagePng(Pages, 0, 150)`을 쓴다.

남이 보낸 템플릿을 읽을 때는 불러오기 전에 `Document.ReadsFiles := False`로 둔다. 그러면 템플릿에 적힌 경로의 그림과 서식 파일을 읽지 않는다.

## 여러 스레드에서 만들기

리포트는 여러 스레드에서 동시에 만들 수 있다. 스레드마다 `TReportDocument`, `TReportData`, `TReportEngine`을 따로 만들고, 다른 스레드의 것을 함께 쓰지 않는다. 만드는 동안 창에 기대지 않으므로 메인 스레드를 기다리지 않는다. `TReport` 컴포넌트와 미리보기, 인쇄 대화상자는 메인 스레드에서 쓴다.

## 리포트 서버에서 받기

리포트 서버는 템플릿과 DB 연결을 서버에 두고, 다 만든 페이지를 REST로 보낸다. 앱에는 DB 드라이버도 템플릿도 필요하지 않다. `Reporting.Server`의 `TReportServer`가 그 클라이언트다.

```pascal
uses
  Reporting.Server;

var Server := autofree TReportServer.Create('https://reports.example.com', ApiKey);
Server.Parameters['orderNo'] := 1024;

var Pages := autofree Server.LoadPages('invoice');
TFile.WriteAllBytes('invoice.pdf', Server.LoadFile('invoice', 'pdf'));
```

`LoadFile`의 형식은 `pages`, `pdf`, `png`(한 쪽), `xlsx`, `hwpx`다. 템플릿이 읽는 사람에게 묻는 값이 있으면 `LoadQuestions`로 받아 같은 대화상자를 띄운다.

```pascal
var Questions := autofree Server.LoadQuestions('invoice');
if AskReportParameters(Questions, nil, Server.Values) then
  Pages := Server.LoadPages('invoice');
```

서버가 거절하면 `EReportServer`가 나고 `Status`가 HTTP 상태 코드다. 0이면 서버에 닿지 못한 것이다. 호출은 답을 기다리므로 창이 멈추면 안 되는 곳에서는 스레드에서 부른다. API 키는 소스에 적지 않는다.

템플릿의 연결에 `onServer`를 켜면 그 연결은 같은 이름의 서버 연결을 뜻하고, 템플릿에는 주소도 암호도 남지 않는다. `UploadTemplate`은 보내기 전에 모든 연결을 이렇게 바꾼다. 이런 템플릿을 앱에서 직접 만들려면 `TReportSources.OnConnect`로 DB를 넘기거나, 템플릿을 고칠 수 있는 키로 `UseReportServer(주소, 키)`를 한 번 불러 둔다. 출력만 하는 키로는 쿼리를 보낼 수 없으므로 그때는 `LoadPages`를 쓴다.

## 쪽을 나누는 규칙

따로 정하지 않아도 다음은 쪽 사이에서 갈라지지 않습니다.

- 데이터와 그룹의 머리글은 첫 행과 같은 쪽에 나옵니다. 하위 데이터가 있는 행은 하위의 첫 행과 함께 있습니다.
- 그룹과 데이터의 바닥글, `summary` 밴드는 마지막 행과 같은 쪽에 나옵니다. 합계만 남은 쪽이 생기지 않습니다.
- 여러 줄의 글은 쪽의 끝과 다음 쪽의 처음에 두 줄 이상씩 남습니다. 세 줄까지는 나누지 않습니다.
- 글자, 그림, 바코드는 가운데에서 잘리지 않습니다. 한 쪽보다 높은 것만 자릅니다.
- 줄의 처음에 닫는 괄호나 마침표가, 줄의 끝에 여는 괄호나 `₩`이 오지 않습니다. 숫자는 한 줄에 들어가면 나누지 않습니다.

함께 두려는 것이 한 쪽보다 높으면 들어가는 데까지만 함께 둡니다. 그룹 전체를 한 쪽에 두려면 그룹 머리글의 `keepTogether`를 켭니다. 쪽을 새로 시작하게 하는 `newPage`는 이 규칙보다 앞섭니다.

## 템플릿 확인하기

```
lumi report check ledger.lumireport [--json]
lumi report shot ledger.lumireport --out=shots
```

`check`는 템플릿의 오류와 경고를 표시합니다. `shot`은 각 페이지를 PNG 이미지로 저장합니다. 두 명령 모두 프로그램을 빌드하거나 데이터 모듈의 쿼리를 실행하지 않습니다. 표에는 `sampleData`의 데이터를 사용합니다. AI 에이전트는 `lumi mcp`의 `lumi_report_check`와 `lumi_report_shot`으로 같은 작업을 수행할 수 있습니다.

## 제약

- 제목 밴드가 한 쪽을 다 차지하면 표지가 되고, 나머지는 다음 쪽에서 시작합니다.
- 남은 자리에 들어가지 않는 밴드는 다음 쪽으로 넘어갑니다. 한 쪽보다 높은 밴드와 `canSplit`을 켠 밴드는 글의 줄 사이에서 나뉩니다.
- 다른 리포트 도구의 템플릿(`.fr3`, `.frx`, `.rpt` 등)은 읽지 않습니다.
