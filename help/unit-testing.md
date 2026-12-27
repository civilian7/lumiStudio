# 단위 테스트

테스트 프로젝트는 테스트 클래스를 모아 실행하는 콘솔 프로그램입니다. `파일 > 새로 만들기 > 테스트 프로젝트`로 만들고, 유닛에서 `LumiTests` 하나만 `uses`에 적으면 특성과 `Check`를 모두 쓸 수 있습니다.

```pascal
unit PriceTests;

interface

uses
  LumiTests, Prices;

type
  [Tests]
  TPriceTests = class
  public
    [TestData(10000, 10, 9000)]
    [TestData(10000, 0, 10000)]
    procedure Discounts(AAmount, ARate, AExpected: Integer);

    [Test('할인율이 100을 넘으면 예외')]
    procedure RefusesRateOver100;
  end;

implementation

procedure TPriceTests.Discounts(AAmount, ARate, AExpected: Integer);
begin
  Check.Equal(AExpected, Discounted(AAmount, ARate));
end;

procedure TPriceTests.RefusesRateOver100;
begin
  Check.Raises<EPriceError>(
    procedure
    begin
      Discounted(10000, 110);
    end);
end;

initialization
  RegisterTests([TPriceTests]);
end.
```

프로그램은 테스트 유닛을 `uses`에 넣고 `RunTests`를 부릅니다.

```pascal
program PriceTest;

{$APPTYPE CONSOLE}

uses
  LumiTests, PriceTests;

begin
  RunTests;
end.
```

`lumi tests <프로젝트 폴더>`로 빌드하고 실행합니다. IDE에서는 테스트 탐색기를 씁니다.

## 특성

| 특성 | 붙이는 곳 | 하는 일 |
|---|---|---|
| `[Tests]` | 클래스 | 테스트 클래스입니다. `RegisterTests`로 등록해야 실행됩니다. |
| `[Test]`, `[Test('설명')]` | `public` 메서드 | 테스트입니다. |
| `[TestData(...)]` | `public` 메서드 | 매개변수에 줄 값 한 줄입니다. 줄마다 테스트 하나가 됩니다. |
| `[TestDataFrom('함수')]` | `public` 메서드 | `TArray<string>`을 돌려주는 `class function`이 줄을 만듭니다. |
| `[TestDataFile('파일')]` | `public` 메서드 | 텍스트 파일의 줄을 씁니다. 빈 줄과 `#`으로 시작하는 줄은 건너뜁니다. |
| `[Setup]`, `[TearDown]` | `public` 메서드 | 테스트마다 앞뒤에 부릅니다. |
| `[SetupAll]`, `[TearDownAll]` | `class procedure` | 클래스의 첫 테스트 앞과 마지막 테스트 뒤에 한 번 부릅니다. |
| `[Ignore('이유')]` | 클래스, 메서드 | 실행하지 않고 무시한 것으로 셉니다. |
| `[MayLeak('이유')]` | 클래스, 메서드 | 메모리가 남아도 알리지 않습니다. |

테스트마다 객체를 새로 만들고 끝나면 해제합니다. 앞 테스트가 필드에 남긴 값은 다음 테스트에 보이지 않습니다.

메모리를 남긴 테스트는 모든 테스트가 끝난 뒤 한 번 더 실행합니다. 처음 한 번만 만들어 계속 쓰는 것과 실행할 때마다 새는 것을 가리기 위해서입니다. 두 번 실행하면 안 되는 테스트에는 `[MayLeak]`을 붙입니다.

### 데이터 줄

`[TestData]`에는 상수를 여덟 개까지 적습니다. 네 개까지는 정수, 실수, 문자열, `Boolean`을 섞어 쓸 수 있습니다. 다섯 개부터는 모두 같은 종류여야 합니다. 더 길거나 섞인 줄은 문자열 하나로 적고 쉼표로 나눕니다.

```pascal
[TestData('shMiddle, 12.34, 2026-12-27, "a, b", true, 7')]
```

파일과 함수의 줄도 이 모양입니다. 열거형은 이름으로, 날짜는 `2026-12-27`이나 `2026-12-27 13:30`으로 적습니다. 값의 수가 매개변수와 다르거나 타입에 맞지 않으면 그 줄은 실패입니다. 300을 `Byte`로 자르거나 소수를 반올림하지 않습니다.

## Check

| 메서드 | 확인하는 것 |
|---|---|
| `Equal(기대값, 실제값)`, `NotEqual` | 정수, 문자열, `Boolean`, 실수, `Currency` |
| `Equal<T>(기대값, 실제값)` | 그 밖의 타입. 배열은 항목마다, 레코드는 필드마다 견줍니다. |
| `Near(기대값, 실제값, 오차)` | 계산한 실수 |
| `IsTrue`, `IsFalse`, `IsNil`, `NotNil` | 조건과 객체 |
| `Contains(부분, 전체)` | 문자열에 들어 있는지 |
| `Raises<E>(동작)`, `Raises<E>(동작, '메시지 일부')` | 예외가 나는지 |
| `NoError(동작)` | 예외 없이 끝나는지 |
| `Fail('메시지')` | 언제나 실패 |
| `All(동작)` | 안에서 하나가 실패해도 나머지를 마저 확인하고 모두 알립니다. |

마지막 인수로 메시지를 덧붙일 수 있습니다. 여러 줄의 텍스트가 다르면 달라진 줄부터 보여 줍니다.

한 테스트를 여러 부분으로 나눌 때는 `Test.Run`을 씁니다. 한 부분이 실패해도 다음 부분은 실행합니다.

```pascal
for var Name in ['a.xml', 'b.xml'] do
  Test.Run(Name,
    procedure
    begin
      Check.IsTrue(CanRead(Name));
    end);
```

익명 메서드는 반복 변수를 값이 아니라 변수로 붙잡지만, `Test.Run`은 바로 실행하므로 이 코드는 안전합니다. `Test.Skip('이유')`는 실행하다가 그 테스트를 무시한 것으로 끝냅니다.

`TTestCase`에서 물려받은 테스트도 같은 프로그램에서 그대로 실행됩니다. 그 안에서는 `Check`가 DUnit의 메서드 이름이므로 `TCheck.Equal`처럼 씁니다.

## 실행하지 않은 테스트

통과한 것처럼 보이지만 실제로는 확인하지 않은 테스트를 `lumi tests`가 알립니다.

| 무엇 | 결과 |
|---|---|
| 등록하지 않은 테스트 클래스, `public`이 아닌 `[Test]`, `[Test]`가 없는 `TestXxx` | 경고 `LUMI4021` |
| `Check`를 한 번도 부르지 않은 테스트 | 경고 `LUMI0097` |
| 실행할 때마다 메모리를 남기는 테스트 | 경고 `LUMI0098` |
| 폴더에 있지만 프로그램이 쓰지 않는 테스트 유닛 | 경고 `LUMI0099` |
| 테스트가 하나도 없는 등록된 클래스, 맞지 않는 데이터 줄 | 실패 |
| 실행된 테스트가 없음, `--only`에 없는 이름 | 실패 |
| 테스트 중이거나 끝난 뒤에 프로그램이 비정상으로 끝남 | 실패 |
| 실패한 `Check`의 예외를 코드가 삼킴 | 실패 |

경고를 오류로 바꾸려면 프로젝트 파일에 `"warningsAsErrors": ["LUMI0097", "LUMI0099"]`처럼 코드를 적습니다. `LUMI4021`은 `"lint": {"errors": ["testNotRun"]}`로 적습니다. 힌트와 경고를 숨긴 프로젝트에서도 이 네 경고는 보입니다. 다른 유닛에서 등록하는 클래스는 그 줄에 `// lumi:ignore LUMI4021 이유`를 답니다.

## 창을 여는 테스트

폼의 이벤트에서 처리하지 않은 예외가 나면 오류 창을 띄우지 않고 실행 중인 테스트의 오류로 기록합니다. 모달 폼이 떠 있으면 닫고 다음 테스트로 넘어갑니다. 테스트가 `Application.OnException`을 지정했으면 그 이벤트를 부르고, 오류 창 자체를 테스트할 때는 `Test.ExpectErrorWindow`를 먼저 부릅니다.

`--hidden`을 주면 테스트의 창을 따로 만든 데스크톱에 띄웁니다. 작업 중인 화면을 가리지 않고 입력 중인 키도 가져가지 않습니다. 기본으로 켜져 있지 않은 이유는 다음과 같은 한계 때문입니다.

- 보이지 않는 데스크톱에는 화면이 그려지지 않습니다. 화면을 캡처해 픽셀을 비교하는 테스트는 빈 그림을 받습니다.
- 실제 마우스와 키보드 입력을 보내는 테스트(`SendInput`)는 입력이 닿지 않습니다.
- 데스크톱을 만들 수 없으면 보이는 화면으로 바꾸어 실행하지 않고 오류로 끝납니다.

## 여러 프로젝트를 빠르게 실행하기

폴더를 주면 그 아래의 테스트 프로젝트를 모두 찾아 나란히 실행합니다.

```console
lumi tests tests
lumi tests tests --changed
lumi tests tests --failed
lumi tests tests --watch
```

| 옵션 | 하는 일 |
|---|---|
| `--changed` | 마지막 커밋 뒤에 바뀐 유닛을 쓰는 프로젝트만 실행합니다. `--changed=main`은 `main`에서 갈라진 뒤에 바뀐 것을 봅니다. |
| `--failed` | 지난번에 실패한 테스트만 실행합니다. 실행한 적이 없거나 끝까지 실행되지 않은 프로젝트는 모두 실행합니다. |
| `--watch` | 한 번 실행한 뒤 파일이 저장될 때마다 그 파일을 쓰는 프로젝트를 다시 실행합니다. `Ctrl+C`로 끝냅니다. |
| `--jobs=4` | 동시에 실행할 프로젝트 수입니다. 적지 않으면 프로세서 수의 절반이고 최대 4입니다. |
| `--only=TPriceTests.Discounts` | 이름을 적은 클래스와 테스트만 실행합니다. 프로젝트 하나에만 씁니다. |
| `--shuffle`, `--shuffle=7` | 순서를 섞어 다른 테스트에 기대는 테스트를 찾습니다. 출력된 숫자를 주면 같은 순서로 다시 실행합니다. |

같은 창이나 포트, 파일을 쓰는 프로젝트는 프로젝트 파일에 `"parallel": false`를 적습니다. 다른 프로젝트가 모두 끝난 뒤 하나씩 실행합니다. 자체 패키지를 쓰는 프로젝트도 이렇게 실행합니다.

`--changed`는 `uses`를 따라가며 고르고, 고른 이유를 프로젝트마다 알려 줍니다. `uses`로 알 수 없으면 모두 실행합니다.

- 폼, 리소스, 데이터처럼 유닛이 아닌 파일이 바뀌었을 때
- 유닛이 지워졌거나 이름이 바뀌었을 때
- Git 저장소가 아닐 때

저장소 밖의 폴더를 `paths`에 넣은 프로젝트는 언제나 실행합니다. 테스트가 다른 프로그램을 실행한다면 그 프로그램의 변경은 알 수 없습니다. 배포하기 전에는 옵션 없이 모두 실행하세요. `lumi ci run`과 GitHub Actions는 언제나 모두 실행합니다.
