# 객체를 JSON으로

`System.ObjectJson`은 객체의 published 속성을 JSON으로 쓰고, JSON에 적힌 값을 객체에 넣습니다. 설정 파일, 화면 구성 저장, 스크립트나 AI 도구에 컨트롤의 옵션을 넘기는 일에 같은 규칙을 씁니다.

```pascal
uses
  System.Json, System.ObjectJson;

var Json := TObjectJson.Save(Chart);              // 새 TChart와 다른 값만
var Problems := TObjectJson.Apply(Chart, Json);   // JSON에 적힌 키만 넣는다
var Schema := TObjectJson.Schema(Chart);          // 받는 키와 값의 종류
```

`Save`와 `Schema`가 돌려준 `TJsonObject`는 부른 쪽이 해제합니다.

## 값이 적히는 모양

키는 속성 이름 그대로입니다. 읽을 때는 대소문자를 가리지 않습니다.

| 속성의 타입 | JSON |
|---|---|
| 정수, `Int64` | 숫자 |
| `Single`, `Double`, `Currency` | 숫자. 다시 읽으면 같은 값이 됩니다. |
| `Boolean` | `true`, `false` |
| 문자열, `Char` | 문자열 |
| 열거형 | `"sckCandle"`. 읽을 때는 접두사를 뗀 `"candle"`도 받습니다. |
| 집합 | `["fsBold","fsItalic"]`. 읽을 때는 옛 표기 `"[fsBold,fsItalic]"`도 받습니다. |
| `TDateTime`, `TDate`, `TTime` | `"2026-12-25T09:30:00"`, `"2026-12-25"`, `"09:30:00"` |
| 안에 든 객체(`TFont` 등) | 객체 |
| `TStrings` | 문자열 배열. 문자열 하나를 주면 `Text`로 넣습니다. |
| 콤보 상자의 `Items` | 문자열 배열. 이름과 다른 값이나 아이콘이 있으면 `[{"Caption":"가","Value":"1"}]`처럼 목록 상자의 항목과 같은 객체 배열입니다. 읽을 때는 둘 다 받고, `Value`를 뺀 항목은 이름이 값입니다. |
| `TCollection` | 객체 배열. 배열이 항목 전체를 바꿉니다. |
| 다른 컴포넌트 | 그 컴포넌트의 `Name`. `null`은 `nil`입니다. |
| `TColor` | `"#RRGGBB"`. 시스템 색은 `"clBtnFace"`처럼 이름으로 적습니다. |

이벤트는 적지 않습니다. 레코드, 배열, `Variant`, 인터페이스 속성도 적지 않으며 스키마에는 `"kind": "other"`로 나옵니다.

날짜와 시간은 지역 시간이고 밀리초까지 적습니다. 읽을 때 끝에 `Z`나 `+09:00`이 붙어 있으면 지역 시간으로 바꿉니다.

색은 `#RGB`, `#RRGGBB`, `#AARRGGBB`, `clRed` 같은 식별자, `red`나 `rgb(64 128 192)` 같은 CSS 색, 정수를 모두 읽습니다. 색 변환은 `Vcl.Graphics`를 쓰는 프로그램에 자동으로 등록됩니다.

컬렉션의 항목은 언제나 그 컬렉션의 `ItemClass`로 만듭니다. JSON에 적힌 클래스 이름으로 객체를 만들지 않습니다.

컴포넌트 참조는 같은 `Owner` 아래에서만 찾습니다. 다른 폼이나 데이터 모듈의 컴포넌트를 가리키는 속성은 적지 않습니다.

## 저장 옵션

```pascal
TObjectJson.Save(Edit1);                                  // [ojSkipDefaults]
TObjectJson.Save(Edit1, []);                              // 모든 속성
TObjectJson.Save(Edit1, [ojSkipDefaults, ojSkipLayout]);  // 위치와 크기는 빼고
```

- `ojSkipDefaults`: 같은 클래스의 새 객체와 값이 같은 속성을 뺍니다. `stored False`인 속성도 뺍니다. 안에 든 객체가 모두 기본값이면 그 키도 빠집니다. 비교할 새 객체는 컴포넌트와 컬렉션 항목일 때만 만듭니다. 그 밖의 객체는 속성 선언의 `default`만 봅니다.
- `ojSkipLayout`: 컴포넌트의 `Left`, `Top`, `Width`, `Height`, `Align`, `AlignWithMargins`, `Anchors`, `Margins`, `Constraints`, `TabOrder`를 뺍니다. 뺄 이름은 `TObjectJson.RegisterLayoutProperty`로 늘립니다.
- `ojIncludeSecrets`: `[Secret]` 속성도 적고 읽습니다.

컴포넌트의 `Name`은 어느 옵션에서도 적지 않습니다.

## 적용과 문제 목록

`Apply`는 JSON에 적힌 키만, 적힌 순서대로 넣습니다. 하나가 실패해도 나머지는 계속 넣고 실패한 것을 목록으로 돌려줍니다. 이미 넣은 값은 되돌리지 않습니다.

```pascal
for var Problem in TObjectJson.Apply(Chart, Json) do
  Log.Warn($'{Problem.Path}: {Problem.Text}');
```

| `Code` | 뜻 |
|---|---|
| `unknownKey` | 그런 키가 없습니다. 비슷한 키가 있으면 `Expected`에 들어 있습니다. |
| `badValue` | 값의 종류가 맞지 않습니다. `Expected`에 받는 값이 적혀 있습니다(`one of sckCandle, sckBar`, `a number`). |
| `readOnly` | 읽기 전용 속성입니다. |
| `setterError` | 속성이 값을 거부했습니다. `Text`가 그 예외의 메시지입니다. |
| `noComponent` | 그 이름의 컴포넌트가 같은 `Owner` 아래에 없습니다. |
| `tooDeep` | 객체가 32단계보다 깊이 들어 있습니다. |

`Path`는 `Axes[1].Min`처럼 문제가 난 자리입니다.

`Position`을 `Max`보다 먼저 적은 JSON처럼 순서 때문에 들어가지 않은 값, 그리고 뒤에 온 키 때문에 바뀐 값은 나머지를 다 넣은 뒤에 한 번 더 넣습니다. 그래도 속성이 예외를 내면 `setterError`가 됩니다.

`$`로 시작하는 키(`$version`)는 건너뜁니다.

값을 넣지 않고 검사만 하려면 `ojCheckOnly`를 줍니다. 속성이 값을 거부하는지는 넣어 봐야 알 수 있으므로 `setterError`는 나오지 않습니다.

```pascal
var Problems := TObjectJson.Apply(Chart, Json, [ojCheckOnly]);
```

컨트롤(`TCustomControl`의 후손)에 적용할 때는 `BeginUpdate`와 `EndUpdate`로 묶어 화면을 한 번만 다시 그립니다. 다른 클래스도 `TObjectJson.RegisterUpdateScope`로 같은 일을 하게 할 수 있습니다.

## 특성

```pascal
type
  TServerOptions = class(TPersistent)
  published
    [Persistent('server_url')]   // 키를 바꾼다
    property Url: string read FUrl write FUrl;
    [Transient]                  // 적지도 읽지도 않는다
    property LastError: string read FLastError write FLastError;
    [Secret]                     // ojIncludeSecrets를 줄 때만
    property Token: string read FToken write FToken;
  end;
```

`System.Settings`의 특성과 같은 것입니다. `Application.LoadSettings`와 `Application.Config.ReadObject`도 값을 이 유닛으로 읽고 씁니다.

## 옛 키 읽기

속성 이름을 바꿨거나 예전에 다른 키로 저장했다면 옛 키를 등록합니다. 읽을 때만 쓰이고 쓸 때는 새 키로 적습니다.

```pascal
TObjectJson.RegisterAlias(TMyChart, 'log', 'LogScale');
```

## published가 아닌 키

객체가 속성이 아닌 내용도 함께 적어야 하면 `IJsonExtras`를 구현합니다. `Save`는 속성을 적은 뒤에 `SaveJsonExtras`를, `Apply`는 속성을 넣은 뒤에 `ApplyJsonExtras`를 부릅니다.

```pascal
type
  TMyChart = class(TCustomControl, IJsonExtras)
    procedure SaveJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions);
    procedure ApplyJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions; var AProblems: TJsonProblems;
      var AHandledKeys: TArray<string>);
  end;

procedure TMyChart.ApplyJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions; var AProblems: TJsonProblems;
  var AHandledKeys: TArray<string>);
begin
  if not AJson.Contains('indicators') then
    Exit;
  AHandledKeys := AHandledKeys + ['indicators'];
  if ojCheckOnly in AOptions then
    Exit;
  LoadIndicators(AJson.A['indicators']);
end;
```

`AHandledKeys`에 넣은 키는 `unknownKey`로 보고되지 않습니다. `AProblems`에 넣는 문제의 `Path`는 그 객체에서 시작하는 경로로 적습니다. `ojCheckOnly`가 들어 있으면 값을 바꾸지 말고 문제만 넣습니다.

## 스키마

`TObjectJson.Schema(클래스)`나 `TObjectJson.Schema(객체)`는 받는 키를 JSON으로 돌려줍니다. 객체를 주면 안에 든 객체와 컬렉션 항목의 키까지 나옵니다.

```json
{
  "class": "TSeriesOptions",
  "properties": {
    "Kind": { "kind": "enum", "values": ["sckCandle", "sckBar"], "default": "sckCandle" },
    "LineWidth": { "kind": "integer", "default": 1 },
    "Color": { "kind": "color" },
    "Font": { "kind": "object", "class": "TFont", "properties": { "Size": { "kind": "integer" } } },
    "Lines": { "kind": "strings", "class": "TStrings" },
    "Axes": { "kind": "collection", "class": "TAxes", "itemClass": "TAxis", "item": { "class": "TAxis", "properties": {} } },
    "Total": { "kind": "number", "readOnly": true }
  },
  "extras": true
}
```

`kind`는 `integer`, `number`, `boolean`, `string`, `char`, `enum`, `set`, `dateTime`, `date`, `time`, `object`, `strings`, `collection`, `component`, `other` 가운데 하나이거나 등록된 타입의 이름(`color`)입니다. `aliases`는 옛 키, `layout`은 배치 속성, `secret`은 `[Secret]` 속성, `extras`는 `IJsonExtras`를 구현한 객체라는 표시입니다.

## 타입 등록

이 유닛이 모르는 타입은 `TJsonTypeConverter`를 상속해 등록합니다. `TColor`가 이렇게 등록되어 있습니다(`Vcl.ObjectJsonTypes`).

```pascal
TObjectJson.RegisterType(TypeInfo(TPercent), PercentConverter);
```

변환기는 등록한 쪽이 갖고 있다가 `UnregisterType`으로 뺀 뒤에 해제합니다. 실행 중에 내려가는 패키지는 내려가기 전에 자기가 등록한 것을 `UnregisterType`과 `TObjectJson.Unregister(클래스)`로 거둬야 합니다.
