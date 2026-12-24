# 리포트

`TReport`는 템플릿과 데이터셋으로 쪽을 만들어 미리 보고, 인쇄하고, PDF로 저장합니다. 쪽의 배치는 한 번만 정하므로 화면, 종이, PDF의 줄바꿈과 위치가 같습니다.

## 시작하기

1. 팔레트의 Report 페이지에서 `TReport`를 폼에 놓습니다.
2. `DataSets`에 항목을 더하고 `DataSet`과 `TableName`을 정합니다. `TableName`은 템플릿에서 쓰는 표 이름이며, 비우면 데이터셋의 이름을 씁니다.
3. 컴포넌트를 두 번 눌러 디자이너를 엽니다.

```pascal
Report1.Parameters['from'] := EncodeDate(2026, 12, 1);
Report1.Preview;
Report1.Print;
Report1.ExportPdf('C:\work\ledger.pdf');
```

데이터셋이 아닌 자료는 `JsonData`에 JSON으로 넣거나 `OnGetData`에서 더합니다. 템플릿을 파일로 두려면 `Template`을 비우고 `FileName`에 `.lumireport` 파일을 적습니다. 상대 경로는 실행 파일의 폴더에서 찾습니다.

화면이 없는 프로그램에서는 `Vcl.Report` 대신 `Reporting.Engine`과 `Reporting.Pdf`를 씁니다. 바코드는 `Vcl.Report`가 있을 때만 그려집니다.

## 폼에 뷰어 놓기

`TReportViewer`는 폼의 한 자리에서 리포트를 보여 줍니다. `Report`에 `TReport`를 정하고 `LoadReport`를 부릅니다. 데이터가 바뀌면 다시 부르면 되고, 보던 쪽과 배율은 그대로입니다.

```pascal
ReportViewer1.Report := Report1;
ReportViewer1.LoadReport;
ReportViewer1.Find('합계');
```

도구 모음에서 인쇄, 파일로 내보내기, 쪽 이동, 배율, 찾기를 합니다. 도구 모음을 직접 만들려면 `ShowToolBar`를 끄고 `PageNumber`, `Zoom`, `ZoomMode`, `Find`, `Print`, `ExportPdf`를 씁니다. 따로 만든 쪽은 `LoadPages`로 넘기며, 넘긴 쪽은 뷰어가 해제합니다.

| 동작 | 방법 |
|---|---|
| 옮기기 | 끌기, 휠, 화살표, Page Up, Page Down |
| 처음, 끝 | Home, End |
| 확대, 축소 | Ctrl+휠, Ctrl++, Ctrl+- |
| 다음, 이전 찾기 | 찾기 칸에서 Enter, Shift+Enter |

## 디자이너

앱의 사용자에게 디자이너를 열어 줄 수도 있습니다. `Vcl.ReportDesigner`의 `DesignReport(Report1)`을 부르면 되고, 확인을 누르면 `True`를 돌려줍니다.

| 동작 | 방법 |
|---|---|
| 항목 넣기 | 도구 모음에서 종류를 고르고 밴드 위에서 끕니다 |
| 필드 넣기 | 데이터 목록의 필드를 두 번 누릅니다 |
| 글 고치기 | 항목을 두 번 누르거나 Enter, F2 |
| 옮기기 | 끌기, 화살표. Ctrl+화살표는 0.1 mm씩 |
| 크기 바꾸기 | 테두리의 점 끌기, Shift+화살표 |
| 여러 개 고르기 | Shift나 Ctrl을 누르고 클릭, 빈 곳에서 끌기 |
| 눈금을 무시하고 끌기 | Alt |
| 밴드 높이 | 밴드의 아래 가장자리 끌기 |
| 확대, 축소 | Ctrl+휠 |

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

## 식

글 안에 `[식]`이나 `[식|서식]`을 씁니다.

```text
[product]
[amount * qty|#,##0]
[SUM(amount)|#,##0]
[IF(amount < 0, '환불', '')]
[Page] / [Pages]
```

| 함수 | |
|---|---|
| 조건 | `IF` `IIF` `ISNULL` `NVL` |
| 숫자 | `ABS` `ROUND` `TRUNC` `KOREAN` |
| 글자 | `UPPER` `LOWER` `TRIM` `LENGTH` `SUBSTR` `REPLACE` `CONTAINS` `FORMAT` |
| 날짜 | `DATE` `YEAR` `MONTH` `DAY` `ADDDAYS` |
| 집계 | `SUM` `AVG` `MIN` `MAX` `COUNT` |

집계의 범위는 놓인 밴드가 정합니다. 그룹 바닥글이면 그 그룹, 쪽 바닥글이면 그 쪽입니다. 둘째 인자로 `page`, `running`, `group`, `all`을 적어 바꿀 수 있습니다. 머리글에서도 합계를 쓸 수 있습니다.

## 템플릿 파일

`.lumireport`는 JSON입니다. 길이는 mm, 글자 크기는 pt, 색은 `#RRGGBB`로 적습니다. `sampleData`는 디자이너에서만 쓰는 견본입니다.

```json
{
  "report": 1,
  "title": "매출 현황",
  "paper": "A4",
  "bands": [
    {"type": "pageHeader", "height": 14, "items": [
      {"type": "text", "width": 100, "height": 10, "text": "매출 현황", "fontSize": 18, "bold": true}
    ]},
    {"type": "data", "table": "sales", "height": 7, "items": [
      {"type": "text", "width": 80, "height": 7, "text": "[product]", "frame": ["bottom"]},
      {"type": "text", "left": 80, "width": 40, "height": 7, "text": "[amount|#,##0]", "horzAlign": "right", "frame": ["bottom"]}
    ], "bands": [
      {"type": "dataFooter", "height": 8, "items": [
        {"type": "text", "width": 120, "height": 8, "text": "합계 [SUM(amount)|#,##0]", "horzAlign": "right", "bold": true}
      ]}
    ]}
  ],
  "sampleData": {"sales": [{"product": "연필", "amount": 1200}, {"product": "공책", "amount": 3500}]}
}
```

모르는 속성이나 틀린 값이 있으면 읽을 때 자리(`bands[1].items[0].text`)를 붙여 알려 줍니다. 디자이너에서는 **템플릿 검사**로 필드 이름까지 확인합니다.

## 제약

- 남은 자리에 들어가지 않는 밴드는 다음 쪽으로 넘어갑니다. 한 쪽보다 높은 밴드와 `canSplit`을 켠 밴드는 글의 줄 사이에서 나뉩니다.
- 다른 리포트 도구의 템플릿(`.fr3`, `.frx`, `.rpt` 등)은 읽지 않습니다.
