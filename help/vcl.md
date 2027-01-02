# VCL 주요 컴포넌트와 이벤트

[폼 디자이너](palette.md)에서 컨트롤을 배치한 뒤 코드를 작성할 때, 객체 인스펙터의 **Name**으로 대상을 찾고 해당 대상의 속성을 읽거나 변경합니다.

## TForm, TEdit, TMemo, TButton, TLabel

| 대상 | 멤버 | 언제 쓰나 |
|---|---|---|
| TForm | Caption, Close | 창 제목을 변경하거나 닫기를 요청합니다. |
| TEdit | Text, ReadOnly, SetFocus | 현재 문자열을 읽고 편집을 제한하거나 입력 위치를 옮깁니다. |
| TMemo | Text, Enabled | 여러 줄의 텍스트를 표시합니다. Enabled를 False로 설정하면 TEdit처럼 흐린 색으로 표시됩니다. |
| TButton | Caption, OnClick, Click | 버튼 문구를 지정하고 클릭 동작을 연결하거나 코드에서 호출합니다. |
| TLabel | Caption, FocusControl | 안내 문구나 계산 결과를 표시하고 입력 칸을 연결합니다. |

## 같은 Caption도 대상에 따라 달라집니다

폼 메서드에서 `Caption := 'Hello';`는 폼 제목을 바꿉니다. `Button1.Caption`은 버튼에, `Label1.Caption`은 라벨에 표시됩니다. 아래 예제의 Sender는 이벤트를 보낸 객체입니다.

```pascal
procedure TForm1.Button1Click(Sender: TObject);
begin
  Self.Caption := 'Hello ' + Edit1.Text;
end;
```

[![실행한 폼에서 제목은 Hello Mina이고 버튼에는 Hello가 표시됩니다.](assets/hello.png)](assets/hello.png)

*Edit1.Text가 Mina이면 폼 제목은 Hello Mina가 됩니다. 버튼의 글자는 그대로입니다.*

[버튼 실습](button-event.md)에서 OnClick을 연결할 수 있습니다. 버튼을 눌러도 반응이 없다면 이벤트에 연결한 메서드와 현재 실행 중인 폼부터 확인하세요.

## 소유자와 화면상의 부모

`TButton.Create(Self)`에서 Self가 폼이라면 폼은 버튼의 소유자가 됩니다. `Button.Parent := Panel1;`은 화면에서 버튼을 담을 컨테이너를 지정합니다. 폼에 계속 표시할 컨트롤을 메서드 끝에서 해제하면 사라집니다.

## 데이터와 그리기

- 조회 결과는 TQuery에서 TDataSource의 DataSet으로, 다시 TDBGrid의 DataSource로 연결합니다. [실행 화면과 코드](database.md)
- 다시 그릴 때 필요한 내용은 [Paint에서 Canvas로 그리기](canvas-painting.md)를 참고하세요.
- 폼의 색과 창 제목 영역은 [스타일](platform-reference.md#styles-css) 및 [제목 표시줄](platform-reference.md#title-bar)에서 확인합니다.

## 선택한 탭의 강조선 숨기기

`TTabControl`과 `TPageControl`은 기본적으로 선택한 탭에 강조선을 표시합니다. 선만 숨기려면 폼 디자이너에서 탭 컨트롤을 선택하고 객체 인스펙터에서 **ShowActiveAccent**를 기본값 `True`에서 `False`로 바꾸세요.

선택한 탭의 배경은 그대로 유지됩니다. `TTabControl`은 글자색도 유지하고, `TPageControl`은 글자 굵기도 유지합니다.

## TMenuItem의 체크 상태와 Click

하위 메뉴가 있는 항목에 마우스 포인터를 올리면 Windows에 설정된 메뉴 표시 지연 시간이 지난 뒤 하위 메뉴가 열립니다. 항목을 클릭하면 바로 열립니다.

`Vcl.Bar`의 `TMenuItem`에서 `AutoCheck`의 기본값은 `False`입니다. 예를 들어 액션이나 명령에 연결되지 않은 메뉴 항목 `ShowGrid`의 체크 상태를 코드에서 전환하려면 다음과 같이 호출합니다.

```pascal
ShowGrid.AutoCheck := True;
ShowGrid.Click;
```

`Click`은 항목이 활성화되어 있을 때만 동작합니다. `GroupIndex`가 0이면 `OnClick`이 실행되기 전에 `Checked`가 바뀝니다. 이벤트 핸들러에서 다시 반전하지 마세요. 같은 양수 `GroupIndex`로 묶은 항목은 하나만 선택되며 선택한 항목을 다시 클릭해도 해제되지 않습니다. 액션이나 명령을 연결했다면 해당 액션이나 명령에서 체크 상태를 관리하세요.

[RTL/VCL 레퍼런스](rtl-vcl.md)
