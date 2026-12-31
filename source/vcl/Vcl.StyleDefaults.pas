/// <summary>
///   Built-in default style sheet: CSS-like text loaded once at creation by the lowest layer of the Vcl.Style
///   cascade (TStyleManager.FBaseSheet). It holds only what reproduces the result of direct Theme() calls
///   (the standard being that the screen does not change).
/// </summary>
unit Vcl.StyleDefaults;

interface

/// <summary>
///   Returns the CSS-like text of the built-in default style sheet. TStyleManager.Create passes it as is to
///   FBaseSheet.Parse and loads it once.
/// </summary>
/// <returns>Parsable CSS-like text.</returns>
function DefaultStyleSheetCss: string;

/// <summary>
///   CSS-like text of the built-in preset 'win11' (default look). TStyleManager.Instance passes it as is when it
///   registers it with RegisterPreset('win11', ...) right after first creation.
///   The radius values below are exactly the current defaults of <c>ControlRadius</c> (radius.md=4): applying it
///   does not change the screen (no regression, §5). The target types are those confirmed directly in code to read
///   <c>ResolvedStyle(...).Radius</c> exactly once, via <c>ControlRadius</c>
///   (TButton is excluded: it uses FRadius and size presets and does not read the cascade's Radius).
/// </summary>
/// <returns>Parsable CSS-like text.</returns>
function Win11PresetCss: string;

/// <summary>
///   CSS-like text of the built-in preset 'flat' (no rounding, no borders). The character of this preset is that
///   separation is made by background contrast, not borders, so no background (bg) rules are newly added here: the
///   existing bg rules (built-in default sheet, app sheet) still handle it.
/// </summary>
/// <returns>Parsable CSS-like text.</returns>
function FlatPresetCss: string;

implementation

function DefaultStyleSheetCss: string;
begin
  // 주의: 왜 TCustomControl 같은 포괄 셀렉터가 아니라 타입별로 좁게 나열하는가.
  // 브리핑 예시(모든 컨트롤에 bg/fg/border-color 를 한 번에 거는 셀렉터)를 문자 그대로
  // 넣으면 화면이 바뀐다 — 실제 컨트롤을 하나씩 읽어 확인했다:
  // - Bg 는 위험하다: 버튼(TButton/TIconButton)은 상태별 variant 색(LColors.Bg/BtnBgColor)을
  //   쓰고, 컨테이너(TPanel/TContentPanel/TPageControl)는 Color 프로퍼티(사용자가 커스텀할 수 있다)로
  //   폴백하며, 다수 컨트롤(Vcl.Grid·Vcl.ListBox·Vcl.LogViewer·Vcl.TreeView 등)은 기본값이
  //   STYLE_TRANSPARENT(의도적으로 안 그림)다. 게다가 같은 LStyle.Bg 필드를 한 Paint 안에서
  //   "본체 배경"과 "상태색 오버레이"처럼 서로 다른 의미로 두 번 읽는 컨트롤이 흔하다
  //   (TSwitch: 전체 박스=Theme('bg'), 트랙 pill=상태색 / TIconButton: 기본 배경=Theme('bg'),
  //   hover 오버레이=BtnBgColor). 이런 컨트롤에 bg 규칙을 걸면 두 번째 읽기가 첫 번째 값으로
  //   오염된다 — 상태색이 사라지거나 캡처된 배경이 지워진다.
  // - Fg 도 같은 함정이 있다: 버튼 bvDefault variant 는 Theme('button.fg')(폴백 'control.text',
  //   'text' 와는 다른 명시적 색)를 쓴다.
  // - BorderColor 는 FBorder.Color 프로퍼티(디자인타임에 사용자가 지정할 수 있다)로 폴백하는
  //   컨트롤이 많다.
  // 그래서 여기 실린 규칙은 전부 "그 필드를 오직 한 번, 리터럴 토큰으로만 읽는다"고 코드에서
  // 직접 확인한 타입 + 필드 조합뿐이다(하위 클래스가 Paint/ResolvedStyle 을 독자적으로 건드리지
  // 않는 것도 확인했다). bg/border-color 가 함께 안전한 타입만 한 규칙에 묶었고, 그렇지 않으면
  // 필드별로 나눴다. accent·text.secondary 는 이런 식으로 안전을 확인한 프레임 용례를 찾지
  // 못해 넣지 않았다 — 나머지 85개 부분 토큰과 함께 전환 태스크가 채운다.
  Result := '''
    /* bg: token(bg) 만 안전한 타입 — 리터럴 Theme('bg') 를 단 한 번만 읽는다 */
    TRating, TSplitter, TScrollBar,
    TCheckBox, TRadioButton, TLabel {
      bg: token(bg);
    }

    /* bg + border-color 모두 안전한 타입 */
    TColorPalette {
      bg: token(bg);
      border-color: token(border);
    }

    /* 그룹 상자 둘과 구분선은 bg 를 정하지 않는다 — 부모가 칠한 색을 따른다(TCustomGroupBox·TCustomItemGroup 의 Paint,
       TDivider.DoPaint) */
    TDivider, TGroupBox {
      border-color: token(border);
    }

    /* TRadioGroup — fg/border-color 둘 다 Paint 앞머리에서 한 번만 해석해
       재사용한다(Vcl.RadioGroup.pas). 이름이 같은 TRadioButtonGroup(Vcl.CheckControls,
       TGroupBox 상속)과는 다른 클래스이며 그쪽은 위 TGroupBox 규칙이 덮는다. */
    TRadioGroup {
      fg: token(text);
      border-color: token(border);
    }

    /* border-color: token(border) 만 안전한 타입(bg 는 variant/오버레이라 제외) */
    TColorButton, TIconButton {
      border-color: token(border);
    }

    /* TSearchBox 본체 테두리 — 입력 계열이라 <b>에디트·콤보와 같은 토큰</b>을 쓴다.
       ★호버가 <c>border.strong</c>(input.border.hover 의 폴백)으로 올라간다. */
    TSearchBox {
      border-color: token(input.border);
    }
    TSearchBox:hover {
      border-color: token(input.border.hover);
    }

    /* fg: token(text) 만 안전한 타입(TCustomEdit 은 input.fg 경유 — Fallback 이 'text' 라
       값은 같다. TPanel/TCaptionBar 는 캡션 글자색이 리터럴 Theme('text')) */
    TCaptionBar, TPanel, TCustomEdit {
      fg: token(text);
    }
    /* 주의: 위 규칙은 상태를 가리지 않아 꺼진 편집 칸도 글자가 또렷했다 — 배경·테두리만 흐려져 쓸 수 있어 보였다. */
    TCustomEdit:disabled {
      fg: token(text.disabled);
    }

    /* ─────────────────────────────────────────────────────────────────────
       Task 5 — 전환 1파(에디터 계열): Vcl.Edit·Vcl.ComboBox·Vcl.Samples.Spin·Vcl.WinXCtrls·
       Vcl.ButtonEdit·Vcl.DateTimePicker·Vcl.KeyCaptureEdit. 값 대응표 전체는
       .superpowers/sdd/2026-07-28-lookandfeel/task-5-report.md 참조.
       ★이 블록을 쓰기 전 Vcl.Style.pas 의 ParseDeclarations 가 'bg'/'fg' 속성명을
       인식하지 못하는 결함을 먼저 고쳤다(별칭 'background'/'color' 만 있었음) —
       안 고쳤으면 위 블록들(TRating 등)의 bg 규칙도 지금까지 전부 무시되고
       있었을 것이다(경고 로그만 남기고 조용히 skip). */

    /* TCustomEdit 부분(part) — Vcl.Edit/Vcl.Samples.Spin/Vcl.ButtonEdit 이 상속해서 쓴다.
       본체 Bg/BorderColor 는 여기서 다루지 않는다 — ResolveInputVisual 이 상태
       (hover/focus)×Required 2차원 규칙으로 결정하므로 캐스케이드 단일 필드로
       옮기면 필수 입력 표시가 사라진다(Vcl.Edit.pas 참조). */
    TCustomEdit::placeholder {
      fg: token(input.placeholder);
    }
    TCustomEdit::selection {
      bg: token(input.border.focus);
    }
    TCustomEdit::clearbutton {
      bg: token(text.secondary);
      fg: token(input.fg);
    }

    /* TSpinEdit — 위/아래 스핀 버튼 칸(PaintOverlay). */
    TSpinEdit::spinbutton {
      fg: token(text);
      border-color: token(border);
    }
    TSpinEdit::spinbutton:hover {
      bg: token(button.hover);
    }
    TSpinEdit::spinbutton:pressed {
      bg: token(button.pressed);
    }

    /* TButtonEdit — 우측 버튼 칸(PaintButton). TDropdownEdit·TFileEdit·
       TDirectoryEdit 는 조상 체인으로 그대로 물려받는다. */
    TButtonEdit::button {
      fg: token(text);
    }
    TButtonEdit::button:disabled {
      fg: token(text.disabled);
    }
    TButtonEdit::button:hover {
      bg: token(button.hover);
    }
    TButtonEdit::button:pressed {
      bg: token(button.pressed);
    }
    /* TPasswordEdit — 같은 부분 이름(button)이지만 눈(eye) 아이콘은 평소엔 흐리게,
       hover 시에만 또렷해진다(disabled 변형 없음) — 타입이 더 구체적이라 위 규칙을 이긴다. */
    TPasswordEdit::button {
      fg: token(text.secondary);
    }
    TPasswordEdit::button:hover {
      fg: token(text);
    }

    /* TComboBox — 본체. FColors(Colors 프로퍼티, 팝업 폼)는 캐스케이드가 닿지
       않는 별도 경로라 그대로 둔다(리포트 참조).
       ★★<b>border-color 를 여기서 못 박지 않는다</b>(실측 2026-09-04 — 사용자 신고
         「호버 시 테두리색이 안 바뀐다」). 위 <c>TCustomEdit</c> 블록의 주석이 이미
         「본체 BorderColor 는 여기서 다루지 않는다」고 적어 두었는데 <b>이 블록만 어기고
         있었다</b> — <c>Vcl.Edit.Paint</c> 가 <c>ResolveStyleColor(LStyle.BorderColor, …)</c> 로
         시트 값을 먼저 보므로, 시트에 값이 있으면 <c>ResolveInputVisual</c> 이 낸
         상태색(보통·호버·포커스·비활성 × 필수)이 <b>통째로 막힌다</b>.
         실측: 에디트는 #BDBDBD→#888888 로 바뀌는데 콤보는 #BDBDBD 그대로였다.
       ★<b><c>:hover</c>·<c>:focus</c> 규칙도 함께 걷었다 — 애초에 <u>죽은 규칙</u>이었다</b>:
         <c>Vcl.Edit.Paint</c> 의 상태 산정은 <c>ssNormal</c>·<c>ssFocus</c>·<c>ssDisabled</c>
         셋뿐이라 <c>ResolvedStyle</c> 에 <c>ssHover</c> 가 들어갈 일이 없다. 남겨 두면
         나중에 그 셋에 호버가 더해지는 순간 <b>콤보만 파란 테두리</b>가 되어 갈린다. */
    TComboBox {
      bg: token(control.bg);
      fg: token(text);
    }
    TComboBox:disabled {
      fg: token(text.secondary);
    }

    /* TSearchBox — 본체(border-color 는 위 블록에 이미 있음) + 부분 3종. */
    TSearchBox {
      bg: token(bg.secondary);
      fg: token(text);
    }
    TSearchBox::icon {
      fg: token(text.secondary);
    }
    TSearchBox::placeholder {
      fg: token(text.secondary);
    }
    TSearchBox::clearbutton {
      bg: token(button.bg);
      fg: token(text.secondary);
    }

    /* TDateTimePicker — 본체(세그먼트 텍스트 포함) + 부분 3종(literal/selection/button).
       ★<b>hover 규칙이 생겼다</b>(2026-09-04) — 예전에는 「오늘 코드가 hover 를 border
       색에 반영하지 않는다」고 적혀 있었는데, 그 말대로 <c>Paint</c> 의 상태 산정에
       <c>ssHover</c> 가 없어서였다. 상태를 넣었으므로 이 규칙이 이제 실제로 걸린다. */
    TDateTimePicker {
      bg: token(bg.input);
      border-color: token(input.border);
      fg: token(input.fg);
    }
    TDateTimePicker:hover {
      border-color: token(input.border.hover);
    }
    TDateTimePicker:focus {
      border-color: token(input.border.focus);
    }
    TDateTimePicker:disabled {
      bg: token(bg.disabled);
      fg: token(text.disabled);
    }
    TDateTimePicker::literal {
      fg: token(text.secondary);
    }
    TDateTimePicker::literal:disabled {
      fg: token(text.disabled);
    }
    TDateTimePicker::selection {
      bg: token(input.border.focus);
    }
    TDateTimePicker::button {
      fg: token(text);
      border-color: token(border);
    }
    TDateTimePicker::button:disabled {
      fg: token(text.disabled);
    }
    TDateTimePicker::button:hover {
      bg: token(button.hover);
    }
    TDateTimePicker::button:pressed {
      bg: token(button.pressed);
    }

    /* TKeyCaptureEdit — border-color(상태별) + box 배경. 본체 bg 는 옮기지 않았다 —
       backdrop(둥근 모서리 바깥, Theme('bg'))과 box 배경이 원래 같은 LStyle.Bg 필드를
       서로 다른 토큰으로 두 번 읽는 구조라, 본체에 bg 규칙을 걸면 첫 번째 읽기(backdrop)가
       두 번째 값(box)으로 오염된다(Vcl.StyleDefaults 상단 주석과 같은 함정) — 그래서 box 쪽만
       별도 부분(::box)으로 떼어 냈다. fg(문자열 색)도 옮기지 않았다 — "값 없음(em dash)"
       분기는 상태가 아니라 데이터(FShortcut='')라 캐스케이드로 표현할 수 없다(리포트 참조). */
    TKeyCaptureEdit {
      border-color: token(border);
    }
    TKeyCaptureEdit:hover {
      border-color: token(text.secondary);
    }
    TKeyCaptureEdit:focus {
      border-color: token(accent);
    }
    TKeyCaptureEdit::box {
      bg: token(control.bg);
    }

    /* ─────────────────────────────────────────────────────────────────────
       Task 6 — 전환 2파(버튼·선택): Vcl.Buttons·Vcl.ButtonTypes·Vcl.ButtonRender·
       Vcl.CheckControls·Vcl.ColorButton·Vcl.DropDownButton. 값 대응표 전체는
       .superpowers/sdd/2026-07-28-lookandfeel/task-6-report.md 참조.
       ★Vcl.ButtonTypes.ButtonColors(variant×상태 2차원 색 로직)는 옮기지 않았다 —
       TButton/TDropDownButton(TCustomDropDownButton)이 이미 Task4 에서
       ResolvedStyle 로 읽은 LStyle.Bg/Fg/BorderColor 를 ResolveStyleColor/
       StyleTextColor 로 우선하고 ButtonColors 결과는 그 안전망 기본값으로만
       쓴다 — variant(Primary/Danger/Success)마다 다른 색이라 본체에 단일
       bg/fg 규칙을 걸면 그 순간 모든 variant 가 같은 색으로 뭉개진다
       (Vcl.Edit L1314 의 "이미 채워짐, 코드 변경 불필요"와 같은 부류).
       Vcl.ButtonRender.BarSegmentColors 도 같은 이유로 리터럴 그대로 둔다 —
       유일한 소비처 Vcl.Bar.pas(이번 파 범위 밖)가 아직 인스턴스 캐스케이드를
       넘기지 않는다. */

    /* TCheckBox/TRadioButton/TGroupBox — fg 만 신규(bg/border-color 는
       위쪽 "안전 타입" 블록에 이미 있다: TCheckBox·TRadioButton 는 bg,
       TGroupBox 는 bg+border-color). 셋 다 Fg 를 정확히 한 번만 읽는다.
       TRadioButtonGroup(Vcl.CheckControls)은 TGroupBox 를 상속해 캡션 렌더를 그대로
       물려받으므로 같이 적용된다(자체 Paint 없음).
       ★이름이 비슷한 TRadioGroup(Vcl.RadioGroup.pas)은 <b>다른 클래스</b>다 —
       TCustomContainer 를 상속하고 자체 Paint 를 가지므로 이 규칙이 닿지 않는다.
       그쪽은 위에 전용 규칙을 따로 뒀다. */
    TCheckBox, TRadioButton, TGroupBox {
      fg: token(text);
    }

    /* TToggleButton — 상태 4종(기본/hover/checked/disabled) 모두 평탄한
       단일 토큰이라 전부 표현 가능(런타임 연산 없음). */
    TToggleButton {
      bg: token(button.bg);
      border-color: token(border);
      fg: token(text);
    }
    TToggleButton:hover {
      bg: token(button.hover);
    }
    TToggleButton:checked {
      bg: token(accent);
      border-color: token(accent);
      fg: token(text.inverse);
    }
    TToggleButton:disabled {
      fg: token(text.disabled);
      border-color: token(border.subtle);
    }

    /* TImageButton/TMenuButton/TSplitButton — fg 는 BtnFgColor(평탄:
       enabled?text:text.secondary)라 표현 가능. bg 는 BtnBgColor 가 hover/
       pressed 에서 AdjustBrightness 런타임 연산(±12~18%)을 하므로 flat 토큰
       하나로 못 옮긴다 — 코드는 캐스케이드를 읽도록 배선했지만(Vcl.Buttons.pas)
       기본 시트엔 bg 규칙을 올리지 않는다(SCSpeedButton/TIconButton 의
       "박스+오버레이 이중 Bg 읽기"와 같은 함정이라 이 셋에도 안 올린다). */
    TImageButton, TMenuButton {
      fg: token(text);
    }
    TImageButton:disabled, TMenuButton:disabled, TSplitButton:disabled {
      fg: token(text.secondary);
    }
    /* TSplitButton 은 기본 박스 배경을 오버레이와 별도로 한 번만 읽어(구역
       하이라이트는 BtnBgColor 리터럴 그대로) bg/border-color 를 안전하게 올릴 수 있다. */
    TSplitButton {
      bg: token(bg);
      border-color: token(border);
      fg: token(text);
    }

    /* TSegmentedButton — box 레벨만(항목별 루프는 핫패스라 그대로 리터럴 —
       "루프 밖에서 상태당 1회만 해석" 주석 참조). 선택 항목 채움은 ButtonColors
       (bvPrimary, ssSelected) 의 안전망 기본값 accent 와 동일하다. */
    TSegmentedButton {
      bg: token(bg);
      border-color: token(border);
    }
    TSegmentedButton:selected {
      bg: token(accent);
    }

    /* TButton/TIconButton — 설명(description, bdIconTextDesc) 보조텍스트.
       둘 다 같은 토큰이라 셀렉터를 묶었다(값 재사용이지 시각적 통일이 아니다 —
       오늘도 이미 같은 text.secondary 리터럴). */
    TButton::description, TIconButton::description {
      fg: token(text.secondary);
    }

    /* TColorButton — 본체(backdrop 은 제외 — box 와 같은 LStyle.Bg 필드를
       다른 토큰으로 두 번 읽는 구조라 KeyCaptureEdit 함정과 동일, 옮기지 않음). */
    TColorButton {
      bg: token(button.bg);
      border-color: token(border);
      fg: token(button.fg);
    }
    TColorButton:hover {
      bg: token(button.hover);
    }

    /* TColorPalette — 컨테이너 box 만(스와치/슬라이더는 데이터라 기존 코드
       주석 "스와치/슬라이더 콘텐츠는 데이터이므로 스타일 미적용" 대로 제외). */
    TColorPalette {
      bg: token(bg);
      border-color: token(border);
    }

    /* Vcl.DropDownButton — 팝업 콘텐츠 4종(TDropDownList/TMultiColumnList/
       TTreeDropContent/TCheckDropList). 전부 TCustomControl 파생이라
       (TCustomForm 아님) 캐스케이드가 닿는다 — Vcl.ComboBox 팝업과 다르다.
       menu.* 토큰은 네 타입이 오늘도 동일하게 쓰던 값이라 셀렉터를 묶었다. */
    TDropDownList, TMultiColumnList, TTreeDropContent, TCheckDropList {
      bg: token(menu.bg);
      border-color: token(border);
    }
    TDropDownList::item, TCheckDropList::item, TMultiColumnList::item {
      fg: token(menu.item.fg);
    }
    TDropDownList::item:disabled, TCheckDropList::item:disabled {
      fg: token(menu.item.disabled.fg);
    }
    TDropDownList::item:hover, TMultiColumnList::item:hover, TCheckDropList::item:hover {
      bg: token(menu.item.hover.bg);
    }
    TMultiColumnList::header {
      fg: token(text.secondary);
    }

    /* ─────────────────────────────────────────────────────────────────────
       Task 7 — 전환 3파(목록·그리드): Vcl.ListBox·SCCheckListBox·Vcl.ListView·
       Vcl.TreeView·Vcl.GridFilter·Vcl.ValEdit·Vcl.Grid. 값 대응표 전체는
       .superpowers/sdd/2026-07-28-lookandfeel/task-7-report.md 참조.
       ★Vcl.Grid.FColors(ThemeColorOr 로 채워지는 published Colors 레코드, 44곳)는
       옮기지 않았다 — Vcl.ComboBox(wave1)와 같은 사용자 escape hatch 이고, ThemeColorOr
       (테마가 명시 정의한 값만·폴백 체인 없음)를 token()(항상 폴백 체인을 타는 Theme())로
       바꾸면 오늘과 다른 색이 나올 위험을 실행 없이 검증할 수 없다(리포트 §Vcl.Grid 참조).
       ★TTreeView 본체 bg 도 규칙을 걸지 않았다 — Paint 가 캐스케이드 미지정 시
       Color 프로퍼티로, 그마저 없으면 Theme('bg') 로 떨어지는 3단 폴백이라
       (Vcl.Grid.Colors 와 같은 종류의 escape hatch) 본체 규칙을 걸면 Color 분기가 죽는다. */

    /* 목록 계열 공용 — altrow/item:selected 는 여러 유닛이 오늘도 동일 토큰이라
       값 재사용(시각적 통일 아님). item:hover 는 유닛별로 실제로 다른 토큰을 쓴다
       (ListBox/ListView=accent, TreeView/ValueListEditor=border) — 구분해서 남긴다. */
    TListBox, TListView {
      bg: token(bg);
    }
    TListBox {
      border-color: token(border);
    }
    TListBox::altrow, TListView::altrow {
      bg: token(grid.row.alt.bg);
    }
    TListBox::item, TListView::item, TCustomTreeView::item {
      fg: token(text);
    }
    TListBox::item:disabled {
      fg: token(text.secondary);
    }
    TListBox::item:selected, TListView::item:selected,
    TCustomTreeView::item:selected, TValueListEditor::item:selected {
      bg: token(accent);
    }
    TListBox::item:hover, TListView::item:hover {
      bg: token(accent);
    }
    TCustomTreeView::item:hover, TValueListEditor::item:hover {
      bg: token(border);
    }
    TListBox::separator {
      border-color: token(border);
    }
    /* TListBox — 전체선택 머리글(ShowHeader). 사용자 버튼(HeaderButtons)은 Paint 안에서
       직접 그리는 미니위젯이라 캐스케이드 대상에서 보류한다. */
    TListBox::header {
      bg: token(grid.header.bg);
      fg: token(text);
      border-color: token(border);
    }
    /* TListBox — 상태 띠(ShowFooter). 글자는 부연이라 한 단계 흐린 토큰. */
    TListBox::footer {
      bg: token(grid.header.bg);
      fg: token(text.secondary);
      border-color: token(border);
    }

    /* TListView — 헤더(리포트 뷰 전용) + 행 구분선. */
    TListView::header {
      bg: token(bg.input);
      fg: token(text);
      border-color: token(border);
    }
    TListView::line {
      border-color: token(border);
    }

    /* TTreeView — 노드 텍스트/보조 아이콘(토글·리프 파일 아이콘) + 헤더/상태바(같은
       "테마 스트립" 부분을 공유 — 오늘도 둘 다 tab.bar/border 리터럴). 본체 bg 는
       위 주석대로 Color 폴백 보존을 위해 규칙을 걸지 않는다.
       ★셀렉터는 TTreeView 가 아니라 공통 조상 TCustomTreeView 로 건다 — PaintNode/
       PaintHeader/PaintStatusBar 가 전부 TCustomTreeView 자체에 구현돼 있고
       TShellTreeView(형제 서브클래스, Vcl.Shell.ShellCtrls.pas)가 오버라이드 없이 그대로
       공유하므로, 리프 타입 TTreeView 로 좁히면 TShellTreeView 인스턴스는 영원히
       매칭되지 않는다(BuildAncestorNames 는 실제 인스턴스의 조상 체인만 훑는다 — 형제는
       서로의 조상이 아니다). 오늘 TCustomTreeView 의 직계 서브클래스는 이 둘뿐이고
       painter 를 공유하므로 조상에 걸어도 시각적 차이가 없다(리뷰 지적 #2). */
    TCustomTreeView::accessory {
      fg: token(text.secondary);
    }
    TCustomTreeView::header {
      bg: token(tab.bar);
      border-color: token(border);
    }

    /* TGridFilter — 콘텐츠(체크리스트 팝업) + 푸터(적용/초기화/취소). */
    TGridFilterContent {
      bg: token(bg);
      border-color: token(border);
      fg: token(text);
    }
    TGridFilterContent::placeholder {
      fg: token(text.secondary);
    }
    TGridFilterContent::check {
      bg: token(accent);
    }
    TGridFilterContent::item:hover {
      bg: token(bg.tertiary);
    }
    TGridFilterContent::search {
      bg: token(bg.input);
    }
    TGridFilterFooter {
      bg: token(bg);
      border-color: token(border);
      fg: token(text);
    }
    TGridFilterFooter::primary {
      bg: token(accent);
    }
    TGridFilterFooter::primary:hover {
      bg: token(accent.hover);
    }
    TGridFilterFooter::secondary {
      bg: token(button.bg);
    }
    TGridFilterFooter::secondary:hover {
      bg: token(button.hover);
    }

    /* TValueListEditor — 헤더(#/파라미터/값 3열) + 행(순번·Key·Value 열이 각각 다른
       색). 본체 bg/border-color 는 StyleFillBox/LStyle 이 안전하게 읽는다(Color 폴백
       없음 — TreeView 와 달리 규칙을 걸어도 무방). */
    TValueListEditor {
      bg: token(bg);
      border-color: token(border);
    }
    TValueListEditor::header {
      bg: token(tab.bar);
      fg: token(text.secondary);
      border-color: token(border);
    }
    TValueListEditor::line {
      border-color: token(border);
    }
    TValueListEditor::key {
      fg: token(text.secondary);
    }
    TValueListEditor::value {
      fg: token(text);
    }
    TValueListEditor::editor {
      bg: token(control.bg);
      fg: token(control.text);
    }

    /* TGrid — FColors 밖의 유일한 안전 지점(TCustomHintWindow, escape hatch 없음).
       나머지는 위 주석대로 이번 파에서 옮기지 않는다. */
    TGrid::hint {
      bg: token(bg);
    }

    /* ─────────────────────────────────────────────────────────────────────
       Task 8 — 전환 4파(컨테이너·네비): Vcl.Panel·Vcl.ContentPanel·Vcl.SplitPanel·
       Vcl.NavView·Vcl.PageControl·Vcl.TabControl·Vcl.TabStyleRenderer·Vcl.Bar. 값
       대응표 전체는 .superpowers/sdd/2026-07-28-lookandfeel/task-8-report.md
       참조. */

    /* TPanel — 테두리만. 본체 bg 는 규칙을 두지 않는다: Color 의 기본값이 이미 Theme('bg') 이고, 규칙이 있으면
       사용자가 정한 Color 를 언제나 이긴다. fg 는 이미 위쪽 안전 블록에 있다(중복 방지). */
    TPanel {
      border-color: token(border);
    }

    /* TContentPanel — 본체(Color 기본값과 같은 값) + 헤더(제목 바)/설명/구분선/푸터.
       설명(::description) 은 wave2 가 만든 부분(버튼 부제)을 재사용 — 부제 텍스트라는
       개념이 같다. */
    TContentPanel {
      bg: token(content.bg);
    }
    TContentPanel::header {
      bg: token(content.title.bg);
      fg: token(content.title.fg);
    }
    TContentPanel::description {
      fg: token(content.desc.fg);
    }
    TContentPanel::separator {
      border-color: token(content.divider);
    }
    TContentPanel::footer {
      bg: token(bg.secondary);
      fg: token(content.desc.fg);
    }

    /* TSplitPanel — 헤더/푸터 스트립 + 구분선. 본체 bg 는 자식 pane 이 WS_CLIPCHILDREN 으로
       항상 덮어(코드 주석 "부모 렌더는 헤더/푸터 스트립에만 표시된다") 보이지 않으므로 규칙을
       걸지 않는다. 자식 pane(TPanel 재사용, splitpanel.pane.bg)은 함께 걸면 일반 TPanel
       인스턴스까지 오염되므로(타입 셀렉터가 인스턴스를 구분 못함) 유지(리포트 참조). */
    TSplitPanel::header {
      bg: token(splitpanel.header.bg);
      fg: token(splitpanel.header.fg);
    }
    TSplitPanel::footer {
      bg: token(splitpanel.footer.bg);
      fg: token(splitpanel.footer.fg);
    }
    TSplitPanel::separator {
      border-color: token(splitpanel.divider);
    }

    /* TNavView — 본체 + 항목(::item)/그룹 헤더(::group)/구분선(::separator)/배지(::chip 재사용)/
       헤더 스트립(::header). 액센트 바·검색 하이라이트·리사이즈 드래그 막대는 일시적/장식적
       요소라 유지(리포트 §3). */
    TNavView {
      bg: token(nav.bg);
    }
    TNavView::item:selected {
      bg: token(nav.item.selected.bg);
      fg: token(nav.item.selected.fg);
    }
    TNavView::item:hover {
      bg: token(nav.item.hover.bg);
    }
    TNavView::item {
      fg: token(nav.item.fg);
    }
    TNavView::group {
      fg: token(nav.group.fg);
    }
    TNavView::separator {
      border-color: token(border.subtle);
    }
    TNavView::chip {
      bg: token(nav.badge.bg);
      fg: token(nav.badge.fg);
    }
    TNavView::header {
      bg: token(nav.bg);
      fg: token(nav.item.fg);
    }

    /* TNavFlyoutContent — 접힌 그룹의 플라이아웃 팝업(TCustomControl 파생이라 캐스케이드가
       닿는다). TNavView 와 같은 부분 이름을 쓰되 값은 메뉴 팔레트(menu.*) 쪽이다. */
    TNavFlyoutContent {
      bg: token(menu.bg);
      border-color: token(border);
    }
    TNavFlyoutContent::item:selected {
      bg: token(nav.item.selected.bg);
      fg: token(nav.item.selected.fg);
    }
    TNavFlyoutContent::item:hover {
      bg: token(nav.item.hover.bg);
    }
    TNavFlyoutContent::item {
      fg: token(nav.item.fg);
    }
    TNavFlyoutContent::item:disabled {
      fg: token(menu.item.disabled.fg);
    }
    TNavFlyoutContent::group {
      fg: token(nav.group.fg);
    }
    TNavFlyoutContent::separator {
      border-color: token(border.subtle);
    }

    /* TTabControl — 본체 bg(기배선) + 탭 바(::bar) + 선택 탭 글자색. 평시 글자색(fg, 상태 없음)은
       추가하지 않는다 — 호버 중인 비활성 탭도 같은 ssNormal 키로 다시 읽는 이중 읽기 구조라
       규칙을 걸면 호버 글자색까지 평시색으로 덮인다(리포트 §2 "이중 읽기" 참조). */
    TTabControl {
      bg: token(bg);
    }
    TTabControl::bar {
      bg: token(tab.bar);
      border-color: token(border);
    }
    TTabControl:selected {
      fg: token(text);
    }

    /* TPageControl — 탭 바/도구 영역(::bar) + 탭 글자색(::tab, fg 만). ::tab 의 bg/border-color 는
       11개 탭 모양(tsFlat/tsRounded/tsPill/…)이 서로 다른 리터럴 토큰(tab.active/accent/
       control.bg 등)을 같은 상태 키로 읽어 규칙 하나로 덮으면 모양별 차이가 사라지므로
       추가하지 않는다(Vcl.Grid.InitThemeColors 와 같은 이유, task-7-fix-report.md §1 참조).
       ::button/::separator 도 같은 이유로 보류(호출부마다 원래 토큰이 다름, 리포트 참조). */
    TPageControl::bar {
      bg: token(tab.bar);
      border-color: token(border);
      fg: token(text.secondary);
    }
    TPageControl::tab:selected,
    TPageControl::tab:hover {
      fg: token(text);
    }
    TPageControl::tab {
      fg: token(text.secondary);
    }

    /* TMenuBar — 본체 바탕은 규칙을 두지 않는다. 미지정이면 Color(= ThemeChanged 의 caption.bg)를 칠하고,
       캡션바 안에서는 캡션바가 활성/비활성에 따라 Color 를 바꿔 준다(TCaptionBar.ApplyChildColors).
       ★여기 token(caption.bg) 를 박으면 창이 포커스를 잃어도 메뉴바만 활성 색으로 남는다. */

    /* TToolBar — 아이템(::item, BarSegmentColors 오버레이) + 구분선(::separator).
       DrawMenuBarItem/DrawMenuItem 계열(메뉴바 텍스트·드롭다운 팝업)은 이번 파 범위 밖
       (팝업 소비처가 Vcl.Bar.Popup.pas, 리포트 참조)이라 옮기지 않았다. */
    TToolBar::item:pressed,
    TToolBar::item:checked {
      bg: token(button.pressed);
    }
    TToolBar::item:hover {
      bg: token(button.hover);
    }
    TToolBar::item {
      fg: token(text);
    }
    TToolBar::item:disabled {
      fg: token(text.secondary);
    }
    TToolBar::separator {
      border-color: token(text.secondary);
    }
    ''';
end;

function Win11PresetCss: string;
begin
  // 주의: 대상은 전부 "ResolvedStyle(...).Radius 를 ControlRadius 경유로 정확히 한 번만
  // 읽는다"(Vcl.Edit.pas/Vcl.ComboBox.pas/Vcl.WinXCtrls.pas/Vcl.KeyCaptureEdit.pas/
  // Vcl.Buttons.pas의 TSpeedButton·TIconButton/Vcl.ColorButton.pas/Vcl.DateTimePicker.pas).
  // border-radius 값(4px)은 ControlRadius 내부 폴백(radius.md, 기본 4)과 같아
  // 이 프리셋을 적용해도 이 타입들의 화면은 달라지지 않는다 — 값을 "명시적으로 고정"할
  // 뿐이다. 얇은 테두리는 각 컨트롤의 기본 두께(1px)가 그대로라 규칙이 필요 없다.
  Result := '''
    TCustomEdit, TComboBox, TSearchBox, TKeyCaptureEdit,
    TSpeedButton, TIconButton, TColorButton, TDateTimePicker, TSegmentedButton {
      border-radius: 4px;
    }
    ''';
end;

function FlatPresetCss: string;
begin
  // 라디우스 0 — win11 프리셋과 같은 이유로 안전이 확인된 동일 9종(TSegmentedButton·TDateTimePicker 포함).
  // 테두리 제거 — 위 9종에, 내장 기본 시트에서 이미 border-color 를 안전하게 읽는다고
  // 확인해 둔 컨테이너 3종(TDivider/TGroupBox/TColorPalette)을 더했다.
  // 'transparent' 는 ParseColorValue 가 STYLE_TRANSPARENT 센티넬로 해석해
  // ResolveStyleColor 가 "그리지 않음"으로 처리한다 — 실제로 테두리가 사라진다.
  Result := '''
    TCustomEdit, TComboBox, TSearchBox, TKeyCaptureEdit,
    TSpeedButton, TIconButton, TColorButton, TDateTimePicker, TSegmentedButton {
      border-radius: 0px;
    }

    TCustomEdit, TComboBox, TSearchBox, TKeyCaptureEdit,
    TSpeedButton, TIconButton, TColorButton, TDateTimePicker, TSegmentedButton,
    TDivider, TGroupBox, TColorPalette {
      border-color: transparent;
    }
    ''';
end;

end.
