# 폼 파일(.form) 문법 요약

`.form` 은 폼의 선언입니다. 프로퍼티는 한 줄에 하나씩, 블록은 중괄호로 씁니다. 사람과 AI 가 같은 규칙으로 읽고 씁니다.

## 도구 (프로그램을 빌드하지 않아도 됨)

`lumi form check`는 폼에 `Connected = true`가 있어도 폼에 선언된 데이터베이스 연결을 열지 않습니다. 검사를 통과한 뒤에도 서버 주소, 인증 정보와 접속 권한은 별도로 확인하세요.

| 명령 | 하는 일 |
|---|---|
| `lumi form schema [TButton ...]` | 쓸 수 있는 클래스와 그 속성(형, 열거값, 이벤트)을 JSON 으로. 클래스를 지정하면 클래스와 속성의 설명(`description`)도 준다. 추측하지 말고 여기서 확인한다 |
| `lumi form check X.form [--json]` | 디자이너가 읽는 방식 그대로 검사. 문법·클래스·속성·값·참조 오류를 파일·줄·열·코드로 알려 준다 |
| `lumi form shot X.form [--out=폴더] [--size=가로x세로] [--dark]` | 프로그램을 실행하지 않고 폼을 PNG 그림으로 저장. 페이지 컨트롤은 페이지마다 한 장. `form layout`의 검사 결과도 함께 알린다. 코드에서 채우는 내용은 그림에 없다 |
| `lumi form layout X.form [--json]` | 폼을 숨긴 창에 띄워 화면을 검사. 잘리는 글자(LUMI1101), 부모를 벗어난 컨트롤(1102), 서로 겹치는 컨트롤(1103), 몇 픽셀 어긋난 정렬(1104). 글자 때문에 파일보다 크게 뜨는 컨트롤(1105). 프로그램의 CSS(`{$embedstr}`로 등록한 것)를 찾아 적용하고 그 오류(LUMI2001~2008)도 알린다. `.css` 파일을 따로 넘겨도 된다 코드로 바꾸는 값은 반영하지 않는다 |
| `lumi form fmt X.form [--write \| --check]` | 디자이너가 쓰는 한 가지 꼴로 다시 쓴다. 고친 뒤에는 `--write` 로 정규화한다 |

처리기 메서드와 필드는 프로그램 코드에 있으므로 `lumi check`(빌드 검사)가 확인합니다.

## 예

```
format 1

// 업무 입력 화면
form OrderForm: TOrderForm extends TBaseEditForm {
  Caption = "주문 입력"
  ClientSize = (720, 480)

  inherited SaveButton {
    Caption = "주문 저장"
  }

  Grid: TDBGrid {
    Align = alClient
    DataSource = OrderSource
  }

  Backend: TRestConnection {
    BaseUrl = "http://127.0.0.1:8080"
  }

  Orders: TRestDataSet {
    Connection = Backend
    SelectEndpoint = {
      Path = "/orders"
    }
  }

  OrderSource: TDataSource {
    DataSet = Orders
  }

  Notice: TLabel {
    Bounds = (8, 50, 400, 60)
    Anchors = [akLeft, akTop, akRight]
    Caption = """
      주문은 오후 3시까지 접수된 것만
      당일 출고됩니다.
      """
    OnClick = NoticeClick
  }
}
```

## 문법

```
파일        = "format" 정수 { 폼 }
폼          = "form" 이름 ":" 형 [ "extends" 형 ] 블록
블록        = "{" { 항목 } "}"
항목        = 프로퍼티 | 컴포넌트 | 상속-수정
컴포넌트    = 이름 ":" 형 블록                   // 새 컴포넌트 (이름은 유닛의 published 필드와 같아야 함)
상속-수정   = "inherited" 이름 블록               // 기준 폼에 있는 컴포넌트를 고침
프로퍼티    = 경로 "=" 값                         // 경로: Caption 또는 Margins.Left
값          = 문자열 | 숫자 | "true" | "false" | 식별자
            | "[" [ 값 { "," 값 } ] "]"           // 집합 [akLeft, akTop]
            | "[" { "{" { 프로퍼티 } "}" } "]"    // 컬렉션 항목들
            | "(" 값 { "," 값 } ")"               // 묶음: Bounds = (x, y, w, h), ClientSize = (w, h)
            | "{" { 프로퍼티 } "}"                // 객체 값
            | "file(" 문자열 ")"                  // 외부 파일(그림 등), 폼 파일 기준 경로(실행할 때는 폼이 든 .fpl 옆, 그다음 .exe 옆)
문자열      = '"' … '"' | '"""' 여러 줄 '"""'
주석        = "//" … 줄 끝 | "/*" … "*/"
```

## 규칙

| 항목 | 규칙 |
|---|---|
| 인코딩 | UTF-8. 한글 등 글자는 그대로 쓴다 |
| 문자열 이스케이프 | `\"` `\\` `\n` `\t` `\u{AC00}` 만 |
| 여러 줄 문자열 | `"""` 블록. 닫는 `"""` 의 들여쓰기만큼 각 줄 앞을 걷어낸다 |
| 식별자 값의 뜻 | 프로퍼티 형이 정한다: 열거값(`alClient`), 컴포넌트 참조(`Orders`), 이벤트 처리기(`SaveClick`), 없음(`nil`), 색·커서·글꼴 문자 집합의 이름(`clRed`·`clBtnFace`·`clWebOrange`, `crHourGlass`, `HANGEUL_CHARSET`). 색·커서·문자 집합은 숫자로도 적을 수 있고, 디자이너는 숫자로 저장한다 |
| 이름 | 프로퍼티·형·열거값은 코드에 선언된 그대로(`alClient`, `TButton`) |
| 묶음 | `Bounds`, `ClientSize` 같은 묶음 프로퍼티는 개별 프로퍼티(`Left`…)와 같이 쓰지 않는다 |
| 상속 | `extends` 한 폼 파일은 기준 폼과 **다른 것만** 쓴다. 기준 폼의 컴포넌트는 `inherited 이름 { }` 으로 고친다. 지우거나 이름을 바꿀 수 없다(숨기려면 `Visible = false`). 기준 폼이 정한 컴포넌트 참조와 이벤트 처리기를 비우려면 `DataSource = nil`, `OnClick = nil` 로 적는다 |
| 순서 | 컴포넌트는 둔 순서(= 겹칠 때 그리는 순서, 뒤에 적은 것이 앞에 보인다). 탭 순서도 이 순서이고, 다르면 `TabOrder` 로 적는다. 프로퍼티 순서는 `lumi form fmt` 가 정한다(선언 순, 이벤트는 끝) |
| 기본값 | 쓰지 않는다. `fmt` 가 지운다 |
| 주석 | `fmt` 와 디자이너 저장이 보존한다(바로 아래 항목에 붙은 것으로 본다) |

## 진단 코드 (자주 보는 것)

| 코드 | 뜻 |
|---|---|
| LUMI1001 | 알 수 없는 컴포넌트 클래스 |
| LUMI1002 | 그 클래스에 없는 프로퍼티 |
| LUMI1003 | 값의 꼴이 프로퍼티 형과 맞지 않음. `true`·`false` 는 소문자로만 적는다 |
| LUMI1004 | 열거·집합에 없는 값. 델파이 이름(`csDropDownList`)도 받지 않으며, 메시지가 적을 이름(`: write cbsDropDownList`)을 알려 준다. 없는 색·커서·문자 집합 이름도 같다 |
| LUMI1005 | 없는 이벤트 처리기(빌드 검사) |
| LUMI1021 | 이벤트 처리기의 매개변수가 이벤트와 다름(빌드 검사) |
| LUMI1022 | 자리를 스스로 정하는 컨테이너(`TFieldPanel`, `TFieldBox`) 안의 컨트롤에 `Bounds`·`Left`·`Top`·`Width`·`Height`·`Align` 이 있음(경고, 빌드는 됨) |
| LUMI1023 | 함께 보이는 두 캡션의 `&` 글자가 같음. Alt+글자는 하나로만 간다(경고, 빌드는 됨) |
| LUMI1024 | 라벨의 `&` 글자에 `FocusControl` 이 없어 Alt+글자가 아무 일도 하지 않음. 글자 & 를 보이려던 것이면 `&&` 로 적거나 `ShowAccelChar = false` 로 둔다(경고, 빌드는 됨) |
| LUMI1025 | 필드에 이은 `TDBCheckGroup` 이 항목의 자리를 비트로 저장하는데 `Sorted` 가 켜져 있음. 항목이 늘면 저장된 값의 뜻이 달라진다. `StoreValues = true` 로 두거나 `Sorted` 를 뺀다(경고, 빌드는 됨) |
| LUMI1026 | 폼 파일의 클래스가 같은 이름의 유닛에 없음. 폼 클래스의 이름을 한쪽만 바꾼 것이다(빌드 검사) |
| LUMI1006 | 없는 컴포넌트를 참조 |
| LUMI1007 | 이름 중복 |
| LUMI1008 | 문법 오류 |
| LUMI1009 | 폼 파일의 루트(form X: 형)가 프로그램의 폼 클래스와 맞지 않음(빌드 검사) |
| LUMI1012 | 컴포넌트에 해당하는 published 필드가 유닛에 없음(`lumi build --fix` 가 추가) |
| LUMI1013 | `file("...")` 의 파일이 없거나(찾아본 경로를 모두 적는다) 그 속성이 읽을 수 없는 파일 |

## AI 가 폼을 고칠 때의 순서

1. `lumi form schema 클래스` 로 쓸 속성·값을 확인한다.
2. `.form` 을 고친다. 한 줄에 프로퍼티 하나.
3. `lumi form check` 로 오류가 없을 때까지 고친다.
4. `lumi form fmt --write` 로 정규화한다.
5. 새 컴포넌트를 넣었으면 `lumi build --fix` 로 유닛의 필드를 맞춘다.
