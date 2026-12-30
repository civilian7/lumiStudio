# 리본

`TRibbon`은 Word나 Excel 위쪽에 있는 것과 같은 명령 영역입니다. 탭 안에 그룹이 있고 그룹 안에 버튼이 있습니다. `TBackstage`는 "파일"을 눌렀을 때 창을 덮는 화면입니다. 둘 다 팔레트의 **Ribbon Controls**에 있습니다.

## 폼에 놓기

1. 팔레트에서 `TRibbon`을 폼에 놓습니다. 폼 위쪽에 붙습니다.
2. 리본을 오른쪽 버튼으로 누르고 **새 탭**, **새 그룹**, **새 버튼**를 차례로 고릅니다. 새 그룹은 지금 고른 탭에, 새 버튼은 지금 고른 그룹에 들어갑니다.
3. 리본 안의 탭, 그룹, 버튼을 누르면 그것이 선택되고 개체 검사기에 속성이 나옵니다.
4. 버튼을 눌렀을 때 할 일은 리본의 `OnItemClick`에 한꺼번에 쓰거나, 버튼마다 `OnClick`이나 `Action`에 씁니다.

`TBackstage`를 폼에 놓고 리본의 `Backstage` 속성에 연결하면 "파일"을 눌렀을 때 열립니다. 디자인 화면에서는 늘 보이지만 프로그램은 닫힌 채로 시작합니다.

## 버튼의 종류

버튼의 `Kind` 속성으로 정합니다.

| 값 | 모양과 동작 |
|---|---|
| `rikButton` | 보통 버튼 |
| `rikToggle` | 눌린 상태가 유지되는 버튼. `Checked`로 읽습니다. |
| `rikDropdown` | 누르면 목록이 열립니다. 목록은 `Choices`에 한 줄씩 쓰거나 `DropdownMenu`에 메뉴를 연결합니다. |
| `rikSplit` | 버튼과 화살표가 나뉘어 있습니다. 버튼은 바로 실행하고 화살표는 목록을 엽니다. |
| `rikGallery` | 고를 것을 칸으로 늘어놓습니다. `Choices`에 한 줄씩 쓰고 고른 것은 `ChoiceIndex`로 읽습니다. |
| `rikControl` | 콤보 상자 같은 다른 컨트롤을 얹습니다. `Control`에 연결합니다. |
| `rikSeparator` | 구분선 |

갤러리의 칸 안을 직접 그리려면 리본의 `OnDrawGalleryCell`을 쓰고, 미리보기가 들어가도록 아이템의 `CellWidth`로 칸을 넓힙니다. Word의 스타일 갤러리처럼 이름을 그 서식으로 보여 줄 때 씁니다.

`Size`는 큰 버튼(`risLarge`), 보통(`risMedium`), 그림만(`risSmall`) 가운데 하나입니다.

## 아이콘

버튼과 그룹의 `IconName`에 등록된 아이콘 이름을 씁니다. 그림을 이미지 목록(`TImageList`)에 모아 두었다면 리본의 `Images`에 연결하고 버튼의 `ImageIndex`로 고릅니다.

Word처럼 여러 색이 들어간 아이콘은 SVG 파일로 준비합니다. 폴더에 모아 두고 프로그램이 시작할 때 한 번 등록하면 확장자를 뺀 파일 이름이 아이콘 이름이 됩니다.

```pascal
uses
  Vcl.Svg;

SvgIcons.RegisterFromFolder(IconFolder);              // paste.svg → 'paste'
SvgIcons.RegisterFromFile('paste', PasteFileName);    // 파일 하나
SvgIcons.AddSvg('paste', PasteSvg);                   // SVG 내용이 든 문자열
```

이미지 목록에서는 항목의 `SvgText`에 SVG 내용을 넣습니다. SVG에서 그려지는 요소는 [SVG 그림](svg.md)에 있습니다.

SVG에 적힌 색은 테마가 바뀌어도 그대로입니다. 어두운 테마에서 묻히는 윤곽선은 색 대신 `currentColor`로 적어 두면 그 부분만 글자색을 따라갑니다. 맨 바깥 `<svg>`에 `color`를 정해 두면 따라가지 않습니다.

```xml
<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
  <path d="M5 3h14v18H5z" fill="none" stroke="currentColor"/>
  <path d="M8 8h8v3H8z" fill="#2b7cd3"/>
</svg>
```

쓸 수 없는 버튼의 아이콘은 저절로 흐려지므로 흐린 그림을 따로 만들지 않아도 됩니다.

## 창이 좁아질 때

그룹이 다 들어가지 않으면 오른쪽 그룹부터 줄어듭니다. 한 그룹이 큰 버튼 → 보통 버튼 → 그림만 → 버튼 하나로 접힘까지 다 줄어든 다음에 그 왼쪽 그룹이 줄기 시작합니다. 접힌 그룹을 누르면 그 그룹이 판으로 펼쳐집니다.

먼저 줄어들 그룹을 정하려면 그룹의 `ShrinkPriority`에 큰 값을 줍니다. 값이 큰 그룹부터 줄어들고 값이 같으면 오른쪽 그룹부터 줄어듭니다. 접힌 그룹에 보일 그림은 그룹의 `IconName`입니다.

## 키보드

Alt를 누르면 탭마다 글자가 나타나고 그 글자를 누르면 그 탭의 버튼마다 글자가 나타납니다. 이 글자가 키팁입니다.

- 탭, 그룹, 버튼의 `KeyTip`에 글자를 씁니다. `ZF`처럼 두 글자도 됩니다.
- 그룹의 `LauncherKeyTip`은 그룹 오른쪽 아래의 작은 화살표(대화상자 런처)의 키팁입니다.
- "파일" 버튼의 키팁은 리본의 `ApplicationKeyTip`이고 빠른 실행 도구 모음의 버튼은 1, 2, 3… 숫자입니다.
- Esc는 한 단계 뒤로 갑니다. 화살표와 Tab으로 버튼 사이를 옮기고 Enter나 Space로 실행합니다.
- 리본 위에서 마우스 휠을 돌리면 탭이 바뀝니다. 갤러리 위에서는 갤러리가 한 줄씩 넘어갑니다.
- Ctrl+F1이나 탭을 두 번 누르면 리본이 접혀 탭만 남습니다. 접힌 상태에서 탭을 누르면 명령을 하나 고를 때까지만 펼쳐집니다.

## 빠른 실행 도구 모음

리본 맨 위의 작은 버튼 줄이고 `QuickAccess`에 버튼을 넣어 채웁니다. 프로그램을 쓰는 사람도 버튼을 오른쪽 버튼으로 눌러 여기에 넣거나 뺄 수 있습니다.

폼이 `TFramelessForm`이면 `QuickAccessInTitleBar`를 켜서 이 버튼들을 제목 표시줄로 올릴 수 있습니다. Word의 배치가 이렇습니다.

## 상황에 따라 나타나는 탭

표를 골랐을 때만 나오는 "표 도구" 같은 탭은 탭의 `ContextName`에 묶음 이름을 쓰고 `Visible`을 꺼 둡니다. 필요할 때 코드에서 `Visible`을 켭니다. `ContextColor`를 비워 두면 테마의 강조색을 씁니다.

## 색

리본은 테마를 따라가므로 밝은 테마와 어두운 테마를 바꾸면 리본도 함께 바뀝니다.

리본만 다르게 칠하려면 프로그램의 테마 파일에 `ribbon.`으로 시작하는 색을 넣습니다. 테마 파일은 `ScanThemeDirectory`로 읽고 `SetThemeByName`으로 고릅니다.

```json
{
  "name": "My Dark",
  "type": "dark",
  "colors": {
    "ribbon.bg": "#202020",
    "ribbon.card.bg": "#2f2f2f",
    "ribbon.tab.active.line": "#ff8c00"
  }
}
```

| 이름 | 칠하는 곳 |
|---|---|
| `ribbon.bg` | 탭 줄과 판 둘레의 바탕 |
| `ribbon.card.bg`, `ribbon.card.border` | 그룹이 놓이는 둥근 판과 그 테두리 |
| `ribbon.panel.border` | 펼친 판(접힌 그룹, 갤러리)의 테두리 |
| `ribbon.separator` | 그룹 사이의 선, 갤러리 칸의 테두리 |
| `ribbon.tab.fg`, `ribbon.tab.active.fg` | 탭 글자, 고른 탭의 글자 |
| `ribbon.tab.hover.bg` | 마우스가 올라간 탭의 바탕 |
| `ribbon.tab.active.line` | 고른 탭의 밑줄 |
| `ribbon.focus` | 키보드 포커스 표시 |
| `ribbon.item.fg`, `ribbon.item.disabled.fg` | 버튼의 글자와 그림, 쓸 수 없는 버튼 |
| `ribbon.item.hover.bg` | 마우스가 올라간 버튼, 켜진 토글의 바탕 |
| `ribbon.item.accent` | 눌린 버튼의 바탕과 강조 테두리 |
| `ribbon.glyph` | 작은 화살표, 대화상자 런처, 접는 꺾쇠 |
| `ribbon.group.caption.fg` | 그룹 이름 |
| `ribbon.gallery.bg`, `ribbon.gallery.cell.bg` | 갤러리의 바탕과 칸 |
| `ribbon.keytip.bg`, `ribbon.keytip.border`, `ribbon.keytip.fg` | 키팁 |
| `ribbon.backstage.bg`, `ribbon.backstage.menu.bg` | 백스테이지의 내용 쪽과 왼쪽 메뉴 |
| `ribbon.backstage.separator`, `ribbon.backstage.fg`, `ribbon.backstage.selection` | 백스테이지의 선, 글자, 고른 항목 |

테마가 정하지 않은 색은 공용 색(`bg`, `text`, `accent` 등)을 따릅니다. 키팁은 제목 표시줄로 올린 버튼에도 뜨므로, 리본과 제목 표시줄의 키팁 색을 함께 바꾸려면 `ribbon.keytip.*` 대신 공용 이름 `keytip.bg`, `keytip.border`, `keytip.fg`를 정합니다. 코드에서는 `Vcl.Ribbon.Theme` 유닛의 `RibbonColor`로 지금 색을 읽고 `SetThemeColor('ribbon.card.bg', …)`로 바꿉니다.

## 스타일시트

폼의 스타일시트로도 색과 글꼴을 바꿀 수 있습니다. 스타일시트가 정한 색이 테마보다 먼저입니다.

```css
TRibbon::tab          { color: #505050; font-size: 13px; }
TRibbon::tab:selected { color: #000000; border-color: #d83b01; }
TRibbon::card         { background-color: #fafafa; border-color: #d0d0d0; }
TRibbon::group        { color: #707070; }
TRibbon::item         { color: #202020; }
TRibbon::item:hover   { background-color: #e5f1fb; }
```

| 부분 | 바뀌는 것 |
|---|---|
| `::tab` | 탭 글자색(`color`), 탭 줄의 바탕(`background-color`), 탭 글꼴 |
| `::tab:hover` | 마우스가 올라간 탭의 바탕과 글자색 |
| `::tab:selected` | 고른 탭의 글자색, 밑줄(`border-color`) |
| `::card` | 판의 바탕과 테두리 |
| `::group` | 그룹 이름의 글자색, 구분선(`border-color`) |
| `::item` | 버튼의 글자색과 글꼴 |
| `::item:hover`, `::item:pressed` | 그 상태의 바탕 |
| `::item:disabled` | 쓸 수 없는 버튼의 글자색 |
