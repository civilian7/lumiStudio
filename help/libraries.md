# DLL과 ActiveX 컨트롤 만들기

파일 > 새로 만들기에서 `DLL`이나 `ActiveX 컨트롤`을 고릅니다. 둘 다 64비트로 빌드되므로 32비트 프로그램(VB6, 32비트 Office)에서는 불러올 수 없습니다.

## DLL

내보낼 함수를 유닛에 쓰고 프로젝트 소스의 `exports`에 이름을 적습니다.

```pascal
library Shapes;

uses
  ShapeApi;

exports
  AddNumbers, ScaleShape;

begin
end.
```

다른 언어에서도 부를 함수라면 문자열은 `PChar`로 주고받습니다. `string`, 동적 배열, 클래스는 다른 언어에서 쓸 수 없습니다.

배포할 파일은 Release 구성으로 빌드합니다. DLL은 플랫폼의 유닛을 모두 안에 담으므로 다른 파일이 필요 없습니다. 프로젝트 옵션의 런타임 패키지 설정은 라이브러리에 쓰이지 않습니다.

## 불러 쓸 쪽의 선언 만들기

프로젝트 > 라이브러리 인터페이스 만들기에서 언어를 고르면 프로젝트의 `out\sdk` 폴더에 파일이 생깁니다. 다시 만들면 덮어쓰므로 고친 내용은 다른 파일에 두십시오.

| 언어 | 파일 |
|---|---|
| Pascal | `ShapesImport.pas` |
| C, C++ | `Shapes.h`, `Shapes.def` |
| C# | `Shapes.cs` |

명령 줄에서도 만들 수 있습니다.

```text
lumi header <프로젝트> --lang=pascal,c,csharp [--out=폴더]
```

`--lang`을 적지 않으면 세 가지를 모두 만듭니다. 다른 언어에서 부를 수 없는 함수가 있으면 `LUMI0045` 경고로 이름과 까닭을 알려 줍니다.

C에서 쓰려면 먼저 `.def`로 가져오기 라이브러리를 만듭니다. Visual C++는 `lib /def:Shapes.def /machine:x64`, MinGW는 `dlltool -d Shapes.def -l libShapes.a`입니다.

## ActiveX 컨트롤

ActiveX 컨트롤은 폼 하나입니다. 새 프로젝트를 만들면 폼이 디자이너에 열리고 여기에 컨트롤을 놓습니다. 컨테이너에서 쓸 메서드와 속성에는 `OleMember`를, 이벤트에는 `OleEvent`를 붙이고 번호를 매깁니다.

```pascal
type
  TOrderForm = class(TForm)
  public
    [OleMember(1)] function Add(ACount: Integer; APrice: Double): Double;
    [OleMember(2)] property Customer: string read GetCustomer write SetCustomer;
    [OleEvent(1)] procedure Added(ACount: Integer);
  end;

procedure TOrderForm.Added(ACount: Integer);
begin
  FireOleEvent(Self, 1, [ACount]);
end;

initialization
  RegisterActiveForm(TOrderForm, '{...}', 'Order');
```

- 번호와 GUID는 배포한 뒤에 바꾸지 마십시오. 이 컨트롤을 쓰는 프로그램이 번호와 GUID로 찾습니다.
- 매개변수와 결과에는 정수, 실수, `Currency`, `TDateTime`, `Boolean`, `string`, `Variant`를 쓸 수 있습니다. `var`와 `out` 매개변수는 쓸 수 없습니다.
- `OleMember`를 붙인 속성 가운데 읽고 쓸 수 있는 것은 컨테이너의 문서와 함께 저장됩니다.
- 메서드에서 난 예외는 메시지와 함께 컨테이너에 전달됩니다.

### 등록

```text
regsvr32 Orders.ocx                  모든 사용자(관리자 권한이 필요합니다)
regsvr32 /n /i:user Orders.ocx       지금 사용자만
regsvr32 /u /n /i:user Orders.ocx    지금 사용자의 등록 지우기
```

등록하면 형식 라이브러리(`.tlb`)가 `.ocx` 옆에 생깁니다. 이 폴더에 쓸 수 있어야 합니다.

이 플랫폼의 `TOleControl`에 넣어 속성, 메서드, 이벤트, 저장을 확인했습니다. Excel 같은 다른 프로그램에서는 아직 확인하지 않았습니다.
