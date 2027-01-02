# 앱을 패키지로 나누기

앱을 여러 패키지(`.fpl`)로 나누어 빌드할 수 있습니다. 공통 코드와 업무별 코드를 별도 패키지로 관리하면 변경된 패키지와 이에 의존하는 패키지, 앱만 다시 빌드합니다. 자주 사용하지 않는 패키지는 앱 실행 중에 필요할 때 로드할 수 있습니다.

## 폴더와 프로젝트 파일

패키지마다 폴더 하나, 프로젝트 파일(`.lumiproj`) 하나를 둡니다.

```text
app\Shop.lumiproj          Shop.fpr
packages\core\CorePkg.lumiproj      CorePkg.fpk
packages\sales\SalesPkg.lumiproj    SalesPkg.fpk
packages\reports\ReportsPkg.lumiproj  ReportsPkg.fpk
```

앱의 프로젝트 파일에 패키지 폴더를 적습니다.

```json
{
  "main": "Shop.fpr",
  "runtimePackages": true,
  "packages": ["../packages/core", "../packages/sales"],
  "loadedPackages": ["../packages/reports"]
}
```

| 키 | 뜻 |
|---|---|
| `packages` | 앱에 링크합니다. 앱이 이 패키지의 유닛을 `uses`에 적어 쓸 수 있습니다. |
| `loadedPackages` | 앱과 함께 빌드하지만 링크하지 않습니다. 실행 중에 `LoadPackage`로 로드합니다. |

`paths`와 마찬가지로 패키지 경로는 프로젝트 파일을 기준으로 지정합니다. `$(LUMI)`는 플랫폼 폴더입니다. `rtl`, `vcl` 같은 플랫폼 패키지는 목록에서 제외합니다. 앱에서 사용할 빌드 구성에 `"runtimePackages": true`를 설정하세요.

패키지를 독립적으로 빌드하려면 패키지 프로젝트 파일에도 같은 키를 설정하세요.

```json
{ "main": "SalesPkg.fpk", "packages": ["../core"] }
```

패키지의 `requires`에 지정한 종속 패키지는 앱 프로젝트에 다시 등록할 필요가 없습니다. 패키지를 링크하면 종속 패키지도 함께 링크됩니다.

## 패키지 소스

```pascal
package SalesPkg;

requires
  rtl,
  vcl,
  vclctrls,
  CorePkg;

contains
  SalesForm;

end.
```

- 다른 패키지의 유닛을 쓰면 그 패키지를 `requires`에 적습니다.
- 패키지에 들어갈 유닛은 모두 `contains`에 적습니다.
- 한 유닛은 한 패키지에만 둡니다. 두 곳에 있으면 클래스와 전역 변수가 둘이 됩니다.
- 패키지 이름은 플랫폼 패키지와 겹치면 안 됩니다.

## 패키지 빌드

`lumi build`, `run`, `test`, `tests`, `package` 명령은 앱을 빌드하기 전에 `requires`에 지정한 의존 관계에 따라 패키지를 빌드합니다. 변경 사항이 없는 패키지는 건너뜁니다. 패키지를 수정하면 해당 패키지와 이 패키지에 의존하는 패키지, 앱을 다시 빌드합니다.

- `.fpl`은 앱의 출력 폴더에, 앱 옆에 놓입니다. 유닛과 `.fcp`는 그 아래 `dcu\packages\<패키지>\`(디버그 정보가 있으면 `dcu-debug\packages\<패키지>\`)에 놓입니다. 패키지의 소스 폴더와 플랫폼 폴더에는 아무것도 쓰지 않습니다.
- 플랫폼의 `.fpl`은 복사하지 않고 `bin`의 것을 씁니다.
- 컴파일러 옵션, `paths`, `resources`, 빌드 이벤트는 패키지 자신의 프로젝트 파일을 따릅니다. 출력 폴더(`outputDir`)만 앱의 것을 씁니다.
- 구성은 앱과 같은 이름이 패키지에 있으면 그것을, 없으면 패키지의 기본 구성을 씁니다.
- 목록에서 뺀 패키지의 `.fpl`은 다음 빌드에서 지워집니다.
- `lumi package`는 앱 옆의 `.fpl`과 그것이 쓰는 플랫폼 패키지를 배포 폴더에 담습니다. `requires`에 적은 패키지는 그 패키지의 `requires`까지 모두 담고, 찾지 못한 패키지가 있으면 `LUMI0040` 오류로 멈춥니다. 외부 DLL이 쓰는 Visual C++ 런타임(`vcruntime140.dll` 등)이 앱과 함께 들어가지 않을 때도 같은 오류가 나고, 일부 Windows에만 있는 DLL을 시작할 때 가져오면 `LUMI0044` 경고가 나옵니다.

## 실행 중에 불러오기

```pascal
var Module := LoadPackage('ReportsPkg.fpl');
var FormClass := GetClass('TReportForm');
```

앱을 빌드할 때 `"runtimePackages": true`를 설정하세요. 런타임 라이브러리를 실행 파일에 포함한 앱에서 `LoadPackage`를 호출하면 `EPackageError` 예외가 발생합니다. 필요한 파일이나 심벌을 찾을 수 없으면 오류 메시지에서 누락된 항목을 확인하세요.

패키지의 폼은 불러올 때 이름으로 등록되므로 `GetClass`로 찾을 수 있습니다. 링크한 패키지의 폼은 앱이 시작할 때 등록됩니다. `UnloadPackage`를 부르기 전에 그 패키지의 폼과 객체를 모두 없애야 합니다.

## 리소스

폼 파일(`.form`)과 프로젝트 파일의 `resources`는 그 패키지의 `.fpl`에 들어갑니다. 패키지 안의 코드에서 `HInstance`는 그 패키지의 것이므로, 델파이처럼 제 리소스를 그대로 읽습니다. 앱의 리소스는 `MainInstance`로 읽고, 다른 패키지의 리소스는 그 패키지 클래스의 모듈(`FindClassHInstance(TReportForm)`)에서 읽습니다.

```pascal
var Stream := TResourceStream.Create(HInstance, 'LAYOUT', RT_RCDATA);
```

### 폼이 읽는 파일

폼 파일의 `file("...")`가 가리키는 그림이나 글 파일은 `.fpl`에 들어가지 않습니다. 빌드가 출력 폴더로 복사하고, 실행할 때 다음 차례로 찾습니다.

1. 그 폼 파일을 가진 클래스의 패키지(`.fpl`)가 있는 폴더
2. 앱의 실행 파일이 있는 폴더

기준 폼이 다른 패키지에 있으면 기준 폼의 파일은 기준 폼의 패키지 옆에서 찾습니다. 프레임도 같습니다. 두 곳에 모두 없으면 찾아본 경로를 모두 적은 `LUMI1013` 오류가 납니다. 패키지를 앱과 다른 폴더에 두면 그림도 패키지 옆에 함께 두세요. `lumi package`의 배포 폴더에는 이미 그렇게 담깁니다.

앱과 패키지의 빌드 출력 폴더가 같으면 이름이 같은 파일은 하나만 남습니다. 패키지별로 다른 이미지를 사용한다면 `images/sales/logo.png`처럼 경로나 파일 이름을 구분하세요.

## 오류

| 경우 | 번호 |
|---|---|
| 한 유닛이 두 패키지에, 또는 앱과 패키지에 있습니다. | `LUMI0021` |
| `requires`에 없는 패키지의 유닛을 씁니다. `contains`에 없는 유닛을 씁니다. 불러오기만 하는 패키지의 유닛을 앱이 씁니다. | `LUMI0087` |
| 목록이 잘못됐습니다. 폴더에 패키지 프로젝트가 없거나, 이름이 겹치거나, `requires`가 서로 맞물리거나, 필요한 패키지가 없습니다. 앱이 플랫폼 패키지를 쓰지 않습니다. | `LUMI0088` |

## IDE

IDE에서 앱을 빌드하거나 실행하면 패키지도 함께 빌드됩니다. 패키지 목록은 프로젝트 파일에서 직접 편집하세요. 코드 편집기에서 링크된 패키지의 유닛으로 이동하려면 앱의 `paths`에도 해당 패키지 폴더를 추가하세요. 컴파일할 때는 패키지의 유닛을 사용합니다.

`loadedPackages`에 지정한 폴더는 `paths`에 추가하지 마세요. 패키지의 폼이 앱에도 포함되어 `LUMI0021` 오류가 발생합니다.
