# 프로그램, 유닛과 폼 파일 연결하기

폼 하나에 코드와 디자인이 따로 있는 이유를 [첫 버튼 실습](button-event.md)의 구조로 알아봅니다. 새 창을 만들 때는 IDE에서 폼을 추가해 선언과 디자인을 함께 만드는 것이 편리합니다.

| 파일 | 담당하는 일 | 확인할 위치 |
|---|---|---|
| .lumiproj | 주 프로그램과 빌드 설정 선택 | 프로젝트 > 옵션 |
| .fpr 또는 .dpr | 프로그램 시작과 폼 생성 | 프로젝트 > 소스 보기 |
| .pas | 폼 클래스, 필드, 메서드 선언과 구현 | 폼에서 F12 |
| .form | 컨트롤 계층, 속성, 이벤트 이름 | 유닛에서 F12 |

[![왼쪽 구조 창에서 Button1Click을 선택하면 가운데에서 선언과 구현을 대조할 수 있습니다. 이 화면의 예제 프로젝트 이름은 FlowApp입니다.](assets/handler.png)](assets/handler.png)

*왼쪽 구조 창에서 Button1Click을 선택하면 가운데에서 선언과 구현을 대조할 수 있습니다. 이 화면의 예제 프로젝트 이름은 FlowApp입니다.*

## 선언을 따라 구현 찾기

1. 왼쪽 구조 창에서 TForm1의 Button1Click을 찾습니다. 클래스 안의 `procedure Button1Click(Sender: TObject);`는 매개변수와 이름을 알려 줍니다.
2. implementation 아래의 `procedure TForm1.Button1Click(Sender: TObject);`가 실제 동작입니다. TForm1은 이 메서드가 어느 클래스에 속하는지 나타냅니다.
3. `{$R *.form}`은 폼 리소스를 연결합니다. 폼의 OnClick에는 메서드 이름이 연결됩니다. 선언만 만들면 클릭 시 자동으로 호출되는 것은 아닙니다.
4. `Edit1.Text`는 입력 칸의 현재 값입니다. 처리기의 `Caption`은 현재 폼의 `Self.Caption`을 뜻합니다. 두 줄을 실행한 결과는 [버튼 실습](button-event.md)에서 확인합니다.

## 다른 유닛의 기능 쓰기

공개 선언에서 필요한 타입을 정의하는 유닛은 interface의 uses에 둡니다. 메서드 본문에서만 필요한 유닛은 implementation의 uses에 추가할 수 있습니다. 공개 영역끼리 서로를 참조하면 공통 타입을 별도 유닛으로 분리하세요.

lumiPascal에서는 `uses export UI.Forms, UI.Grids;`처럼 인터페이스에서 의존 유닛을 다시 공개할 수도 있습니다. 여기의 이름은 예시입니다. 공용 유닛을 사용하는 곳까지 이름이 보이므로 공개할 범위를 작게 유지합니다. 폼 파일 자체의 속성 규칙은 [폼 파일 문법](form-syntax.md)을 참고하세요.
