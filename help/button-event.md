# 입력 칸과 버튼으로 첫 이벤트 만들기

[첫 프로젝트](first-project.md)의 빈 폼에서 시작합니다. 이름을 입력하고 버튼을 누르면 실행 중인 창의 제목이 바뀌는 실습입니다.

## 폼에 컨트롤 놓기

1. **보기 > 도구 팔레트**(Ctrl+Alt+P)에서 `TEdit`을 선택하고 폼 왼쪽 위를 클릭합니다.
2. 같은 방법으로 `TButton`을 입력 칸 오른쪽에 놓습니다.
3. 버튼을 선택하고 **F11**로 객체 인스펙터를 엽니다. **Name**은 `Button1`로 두고 **Caption**을 `Hello`로 바꿉니다. 폼의 버튼 글자가 바뀌는지 봅니다.
4. 입력 칸을 선택하고 **Name**이 `Edit1`인지 확인합니다. 이미 다른 입력 칸이 있어서 이름이 다르면 아래 코드의 Edit1을 실제 이름으로 바꿉니다.

## 클릭할 때 실행할 코드 넣기

버튼을 두 번 클릭하면 코드 편집기가 열립니다. 생성된 `Button1Click`의 **begin과 end 사이에 다음 두 줄만** 넣으세요.

```pascal
  var Who := Edit1.Text;
  Caption := 'Hello ' + Who;
```

[![왼쪽 구조 창에서 Button1Click을 선택하면 가운데에서 선언과 구현을 대조할 수 있습니다. 이 화면의 예제 프로젝트 이름은 FlowApp입니다.](assets/handler.png)](assets/handler.png)

*왼쪽 구조 창에서 Button1Click을 선택하면 가운데에서 선언과 구현을 대조할 수 있습니다. 이 화면의 예제 프로젝트 이름은 FlowApp입니다.*

1. **Ctrl+Shift+S**로 모두 저장하고 **Ctrl+Shift+F9**로 실행합니다.
2. 입력 칸의 기존 글자를 지우고 `Mina`를 입력합니다. 아직 제목은 그대로입니다.
3. **Hello**를 누릅니다. 창 제목이 **Hello Mina**로 바뀌면 성공입니다.

[![Mina를 입력하고 Hello를 누른 뒤 창 제목이 Hello Mina로 바뀐 모습입니다.](assets/hello.png)](assets/hello.png)

*Mina를 입력하고 Hello를 누른 뒤 창 제목이 Hello Mina로 바뀐 모습입니다.*

버튼에 표시할 글자는 `Button1.Caption`입니다. 위 코드의 `Caption`은 이 메서드가 속한 폼의 제목입니다. 클릭해도 반응이 없으면 버튼의 OnClick이 Button1Click에 연결되어 있는지 확인합니다. 실행 창을 닫고 [중단점으로 확인하기](debugging.md)를 진행하세요.
