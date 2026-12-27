# MDI

MDI는 메인 창 하나 안에 자식 창을 여러 개 띄우는 방식입니다. 자식 창마다 크기가 다르고 여러 개를 한꺼번에 봐야 하는 업무 화면에 씁니다. 이름과 동작은 델파이(Windows의 MDI)와 같아서 델파이의 MDI 코드를 그대로 옮길 수 있습니다.

## 만들기

1. 메인 폼의 `FormStyle`을 `fsMDIForm`으로 둡니다. 메뉴나 도구 모음처럼 가장자리에 붙인 컨트롤을 뺀 나머지가 자식 창이 놓이는 영역입니다.
2. 자식으로 띄울 폼의 `FormStyle`을 `fsMDIChild`로 둡니다.
3. 자식 폼은 만들면 바로 보입니다. `Show`를 부르지 않아도 됩니다.

```pascal
procedure TMainForm.NewOrderClick(Sender: TObject);
begin
  TOrderForm.Create(Application);
end;

procedure TOrderForm.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  Action := caFree;
end;
```

같은 폼을 여러 번 만들면 이름은 델파이처럼 `OrderForm`, `OrderForm_1`, `OrderForm_2`가 됩니다.

자식 창의 닫기 단추를 누르거나 `Close`를 부르면 `OnCloseQuery`를 거쳐 `OnClose`가 불립니다. `Action`의 기본값은 델파이와 같이 `caMinimize`입니다. 닫을 때 폼을 없애려면 위처럼 `caFree`를 줍니다.

| `Action` | 일어나는 일 |
|---|---|
| `caMinimize` | 최소화합니다. 기본값입니다. |
| `caFree` | 폼을 없앱니다. |
| `caHide` | 숨깁니다. `Show`를 부르면 다시 나옵니다. |
| `caNone` | 아무 일도 하지 않습니다. |

메인 폼을 닫을 때는 자식 폼의 `OnCloseQuery`를 먼저 하나씩 묻습니다. 하나라도 거절하면 메인 폼도 닫히지 않습니다.

## 메인 폼에서 쓰는 것

| 이름 | 하는 일 |
|---|---|
| `MDIChildCount` | 열려 있는 자식 창의 수 |
| `MDIChildren[I]` | 자식 창. `[0]`이 활성 창이고 그 뒤로 활성이었던 순서입니다. |
| `ActiveMDIChild` | 활성 자식 창. 없으면 `nil` |
| `Cascade` | 계단식으로 늘어놓습니다. |
| `Tile` | 겹치지 않게 나누어 놓습니다. 방향은 `TileMode`로 정합니다. |
| `TileMode` | `tbHorizontal`은 위아래로, `tbVertical`은 옆으로 나란히 |
| `ArrangeIcons` | 최소화한 창을 아래쪽에 가지런히 놓습니다. |
| `Next`, `Previous` | 다음, 이전 자식 창으로 갑니다. |
| `WindowMenu` | 이 메뉴 항목 아래에 열린 창의 목록을 붙입니다. |
| `MDIAreaRect` | 자식 창이 놓이는 영역. 폼 안의 좌표이고 `Left`, `Width`와 같은 단위입니다. |
| `MDIAreaScreenRect` | 같은 영역을 화면 좌표(모니터의 화소)로 |
| `MdiClient` | 그 영역을 맡는 컨트롤. MDI 메인 폼이 아니면 `nil` |
| `MDIOptions` | 아래 "델파이보다 나은 점"의 선택 사항 |
| `MDIBackground` | 자식 창 뒤에 깔리는 그림 |
| `MDIBackgroundStyle` | 그 그림을 넣는 방식 |
| `MDIBackgroundSaturation` | 그 그림의 채도. 0은 회색조, 100은 원래 색(기본값) |
| `MDIBackgroundOpacity` | 그 그림의 불투명도. 작을수록 배경색과 섞여 연해집니다. 0은 보이지 않고 100은 그대로(기본값) |

메인 폼이 아닌 곳에서는 `Application.MainForm`으로 같은 이름을 그대로 씁니다. 그 유닛의 `uses`에 `Vcl.Forms`가 있으면 됩니다. 메인 폼이 MDI 메인 폼이 아니면 자식이 없는 것으로 답합니다.

```pascal
for var I := Application.MainForm.MDIChildCount - 1 downto 0 do
  Application.MainForm.MDIChildren[I].Close;
```

`ActiveMDIChild`와 `MDIChildren[I]`의 타입은 `TCustomForm`입니다. `TForm` 변수에 넣으려면 `as TForm`을 붙입니다.

### 배경 그림

`MDIBackground`에 그림을 넣으면 자식 창 뒤의 영역에 보입니다. 인스펙터에서 `...` 단추로 파일을 고르면 디자인 화면에도 나타납니다. PNG, JPEG, BMP, GIF, ICO, TIFF와 SVG를 읽습니다. 델파이에는 없는 속성입니다.

| `MDIBackgroundStyle` | 보이는 모습 |
|---|---|
| `mdbTile` | 왼쪽 위부터 되풀이해 채웁니다. 기본값입니다. |
| `mdbStretch` | 늘려서 영역 전체를 채웁니다. 가로세로 비율은 지키지 않습니다. |
| `mdbCenter` | 제 크기로 가운데에 놓습니다. 영역보다 크면 가운데 부분만 보입니다. |

```pascal
MDIBackground.LoadFromFile('logo.png');
MDIBackgroundStyle := mdbCenter;
```

폼 파일에는 이렇게 적힙니다. 그림 파일을 폼과 같은 폴더나 그 아래에 두면 빌드할 때 실행 파일 옆으로 복사됩니다. 다른 곳의 그림은 전체 경로로 적히고 복사되지 않습니다.

```
MDIBackground = file("images/logo.png")
MDIBackgroundStyle = mdbCenter
```

그림이 덮지 않는 곳과 투명한 곳에는 원래 배경색이 보입니다. 화면 배율이 150%이면 그림도 1.5배로 커집니다. `TImage`와 같습니다. 그림이 자식 창보다 눈에 띄면 색과 세기를 낮춥니다. 예를 들어 `MDIBackgroundSaturation := 30`, `MDIBackgroundOpacity := 25`로 둡니다. 둘 다 0에서 100까지이고, 벗어난 값을 넣으면 `ERangeError`가 납니다.

코드에서 그림을 바꾸면 바로 다시 그리고, `MDIBackground.Clear`로 지웁니다.

## 자식 창

- 새 창은 Windows가 놓는 자리에 뜹니다. 앞 창보다 한 계단씩 오른쪽 아래입니다. 크기는 폼에 정한 크기입니다.
- `WindowState`를 `wsMaximized`로 두면 영역을 가득 채우고, `wsMinimized`로 두면 캡션만 남아 아래쪽에 놓입니다. `wsNormal`로 두면 원래 자리로 돌아옵니다.
- 최대화하면 메인 창의 제목이 `앱 제목 - [자식 제목]`이 되고, 자식 창의 캡션은 사라집니다. 메인 메뉴 줄의 맨 앞에 자식 창의 시스템 메뉴가, 맨 끝에 최소화, 이전 크기로, 닫기 단추가 놓입니다. 메인 폼에 메뉴 줄이 없으면 캡션이 영역 위쪽에 한 줄로 남습니다.
- 최대화한 창이 있을 때 다른 창으로 가면 그 창이 최대화됩니다. 최대화한 창을 닫으면 다음 창이 최대화됩니다. 새 창을 열면 최대화가 풀립니다.
- 창을 최소화하면 그 창은 맨 뒤로 가고 맨 위에 남은 창이 활성 창이 됩니다.
- 캡션을 두 번 누르면 최대화하거나 되돌립니다. 캡션을 끌면 옮기고 테두리를 끌면 크기를 바꿉니다.
- `BorderStyle`과 `BorderIcons`가 자식 창의 테두리와 단추를 정합니다. 최대화 단추가 없는 창은 최대화되지 않습니다.
- `Left`와 `Top`은 영역 안에서의 자리이고, `Width`와 `Height`는 캡션과 테두리를 뺀 폼 안쪽의 크기입니다.
- 창이 활성으로 바뀔 때 앞 창의 `OnDeactivate`가 먼저, 새 창의 `OnActivate`가 다음에 불립니다.
- 창마다 마지막에 포커스가 있던 컨트롤을 기억합니다. 그 창으로 돌아오면 포커스도 거기로 돌아옵니다. Tab은 활성 창 안에서만 돕니다.
- 창이 영역 밖으로 나가면 스크롤 막대가 나옵니다.
- 실행 중에 `FormStyle`을 `fsMDIChild`로 바꾸면 바로 자식 창으로 뜨고, 다른 값으로 바꾸면 영역을 떠나 제 창이 됩니다.

## 메뉴

### 창 메뉴

메뉴 항목 하나를 `WindowMenu`에 주면 그 항목 아래에 구분선과 열린 창의 목록이 번호와 함께 붙습니다. 활성 창에는 체크가 붙고, 항목을 고르면 그 창으로 갑니다. 창이 아홉을 넘으면 아홉까지만 나오고 그 아래에 "기타 창..."이 붙습니다. 이것을 고르면 모든 창의 목록에서 고를 수 있습니다.

```pascal
WindowMenu := MenuBar1.FindByName('Window1');
```

폼 파일에서는 메뉴 항목의 `Name`을 `WindowMenuName`에 씁니다.

### 자식 폼의 메뉴

자식 폼에 메뉴 줄이 있으면 자식 창 안에는 보이지 않고, 그 창이 활성일 때 메인 메뉴에 합쳐집니다. 규칙은 델파이와 같습니다. 맨 위 항목의 `GroupIndex`가 메인 메뉴 항목과 같으면 그 항목을 대신하고, 다르면 번호 순서에 맞는 자리에 끼어듭니다. 다른 창이 활성이 되면 메인 메뉴는 원래대로 돌아갑니다.

### 시스템 메뉴

자식 창의 캡션을 오른쪽 단추로 누르거나 Alt+-를 누르면 이전 크기로, 이동, 크기 조정, 최소화, 최대화, 닫기, 다음이 있는 메뉴가 나옵니다. 이동과 크기 조정은 화살표 키로 하고 Enter로 마칩니다. Esc는 처음 자리로 되돌립니다.

## 키보드

| 키 | 하는 일 |
|---|---|
| Ctrl+F6, Ctrl+Tab | 다음 창 |
| Ctrl+Shift+F6, Ctrl+Shift+Tab | 이전 창 |
| Ctrl+F4 | 활성 창 닫기 |
| Alt+- | 활성 창의 시스템 메뉴 |

## 델파이보다 나은 점

델파이 코드를 그대로 옮겼을 때 결과가 달라지지 않는 범위에서 고쳤습니다. 결과가 달라지는 것은 속성으로 고릅니다.

- **처음부터 정한 크기로 뜹니다.** 자식 창은 보이기 전에 자리와 크기가 정해집니다. 기본 크기로 떴다가 바뀌는 일이 없습니다.
- **자리를 정할 수 있습니다.** 폼 파일의 `StartPosition`이 `spDesigned`이면 `DesignedLeft`, `DesignedTop`에, `spScreenCenter`이면 영역의 가운데에 뜹니다. 코드에서는 `Position`을 씁니다. `poDesigned`는 정한 자리와 크기, `poDefault`는 Windows가 주는 자리와 크기, `poMainFormCenter` 같은 가운데 값은 영역의 가운데입니다.
- **숨긴 채 만들 수 있습니다.** `MDIAutoShow`를 `False`로 두면 `Show`를 부를 때까지 보이지 않습니다. 내용을 다 채운 뒤에 띄울 때 씁니다.
- **숨길 수 있습니다.** 델파이는 MDI 자식을 숨기면 예외를 냅니다. 여기서는 `Hide`와 `Show`가 됩니다.
- **`Constraints`를 지킵니다.** 코드로 크기를 바꿀 때도, 테두리를 끌 때도 지킵니다.
- **`MDIOptions`의 `mdoKeepMaximized`**(기본은 꺼짐): 켜면 최대화한 창이 있을 때 새 창이 최대화된 채로 열립니다. 작아졌다가 다시 커지는 모습이 없습니다.
- **`MDIOptions`의 `mdoIconsFollowResize`**(기본은 켜짐): 메인 창의 크기를 바꾸면 최소화한 창들이 아래쪽 가장자리를 따라갑니다. 끄면 Windows처럼 제자리에 남습니다.
- 화면 배율이 달라도 흐려지지 않고, 모양은 앱의 테마를 따릅니다.

## 델파이와 다른 점

- 자식 창은 제 창 핸들이 없고 메인 창 안에 그려집니다. 자식 폼의 `Handle`은 메인 창의 핸들입니다.
- 자식 창이 놓이는 영역에도 창 핸들이 없어서 `ClientHandle`이 없습니다. 대신 쓸 것은 아래 "`ClientHandle`을 쓰던 코드"에 있습니다.
- MDI 메인 폼이 없을 때 `fsMDIChild` 폼을 `Show`하면 예외가 나지 않고 제 창으로 뜹니다.
- 캡션 높이, 테두리 두께, 계단 간격은 Windows의 것이 아니라 앱 테마의 것입니다. 계단식 배치의 규칙은 같습니다.
- 이미 제 창으로 떠 있는 폼의 `FormStyle`을 `fsMDIChild`로 바꿔도 영역으로 들어가지 않습니다.
- ActiveX 컨트롤이나 웹 화면처럼 제 창을 가진 컨트롤은 겹친 자식 창 위로 비쳐 보입니다.

## `ClientHandle`을 쓰던 코드

| 델파이 코드 | 여기서 |
|---|---|
| `GetWindowRect(ClientHandle, R)` | `R := MDIAreaScreenRect` |
| `GetWindowRect`로 구한 크기에 자식 창 맞추기 | `R := MDIAreaRect`의 `R.Width`, `R.Height` |
| `Windows.GetClientRect(ClientHandle, R)` | `R := MdiClient.ClientRect` |
| `InvalidateRect(ClientHandle, nil, True)` | `MdiClient.Invalidate` |
| `LockWindowUpdate(ClientHandle)`와 `LockWindowUpdate(0)` | 두 줄 모두 지웁니다. |
| `SendMessage(ClientHandle, WM_MDICASCADE, 0, 0)` | `Cascade`. `WM_MDITILE`은 `Tile`, `WM_MDINEXT`는 `Next`, `WM_MDIICONARRANGE`는 `ArrangeIcons` |

- `MDIAreaRect`는 96 DPI 기준의 단위이고 `MDIAreaScreenRect`는 모니터의 화소입니다. 배율이 100%가 아니면 크기가 다릅니다. 컨트롤이나 폼의 크기를 정할 때는 `MDIAreaRect`를 쓰세요. `MDIAreaScreenRect`는 Windows 함수에 넘길 때 씁니다.
- 두 값은 스크롤 막대가 나와 있어도 영역 전체입니다. MDI 메인 폼이 아니면 빈 사각형입니다.
- 자식 폼의 `Width`와 `Height`는 테두리와 캡션을 뺀 안쪽 크기입니다. 영역을 가득 채우려면 크기를 계산하지 말고 `WindowState := wsMaximized`를 쓰세요.
- `LockWindowUpdate`가 필요 없는 까닭은 창을 여러 개 만들거나 옮기는 동안에는 그리지 않고, 처리기가 끝난 뒤 마지막 배치만 화면에 나오기 때문입니다. 남겨 두면 `ClientHandle`이 없어 컴파일되지 않습니다.

## 델파이 프로젝트 옮기기

`lumi migrate`는 `fsMDIForm`과 `fsMDIChild`를 그대로 둡니다. 폼의 `WindowMenu`는 `WindowMenuName`으로 옮깁니다. 메뉴 항목의 `GroupIndex`도 그대로 옮겨져 메뉴가 같은 규칙으로 합쳐집니다.
