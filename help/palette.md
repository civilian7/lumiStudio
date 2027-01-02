# 컴포넌트 고르고 배치하기

폼을 연 뒤 **Ctrl+Alt+P**로 도구 팔레트를 엽니다. 먼저 사용자가 무엇을 입력하고 결과를 어디서 볼지 정합니다.

| 용도 | 컴포넌트 | 처음 확인할 항목 |
|---|---|---|
| 안내 문구 | TLabel | Caption, 연결할 FocusControl |
| 한 줄 입력 | TEdit | Text, ReadOnly |
| 동작 실행 | TButton | Caption, OnClick |
| 선택 여부 | TCheckBox | Checked |
| 관련 항목 묶기 | TPanel, TGroupBox | Parent와 자식의 위치 |
| 여러 행 표시 | TDBGrid | DataSource |
| 데이터 연결 | TDatabase, TQuery, TDataSource | 연결 순서와 DataSet |

## 입력 순서 맞추기

1. 빈 폼에 TPanel을 먼저 놓습니다. 패널 안을 클릭해 TLabel, TEdit, TButton을 차례로 놓습니다.
2. **보기 > 구조**에서 세 컨트롤이 패널 아래에 있는지 봅니다. 패널을 조금 옮겨 모두 함께 움직이는지 확인합니다.
3. 라벨의 Caption을 `Name`으로 정하고 FocusControl에 입력 칸을 지정합니다.
4. 폼의 **편집 > 탭 순서**에서 입력 칸이 버튼보다 앞에 오도록 정합니다. 실행 후 입력 칸에서 Tab을 눌러 버튼으로 이동하는지 확인합니다.

[![현재 Button1이 첫 번째입니다. Edit1을 선택하고 위쪽 화살표로 첫 번째로 옮기세요.](assets/tab-order.png)](assets/tab-order.png)

*현재 Button1이 첫 번째입니다. Edit1을 선택하고 위쪽 화살표로 첫 번째로 옮기세요.*

창 크기가 변할 때 입력 칸의 폭도 변하게 하려면 디자이너에서 입력 칸을 오른쪽 클릭해 앵커의 **폭 따라 늘이기**를 적용합니다. 폼만 늘고 입력 칸이 그대로면 부모 패널도 함께 늘어나는지 확인하세요.

[여러 컨트롤 정렬하기](form-designer.md) · [입력 폼 구성](fields.md) · [데이터 연결](database.md)
