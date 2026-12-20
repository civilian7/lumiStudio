# 표준 컨트롤: SC 를 기본으로, 이름은 델파이, 구조는 새로

사용자 결정(2026-12-01):
- SC 는 델파이 기본 컨트롤을 대체할 수 없어 만든 세트였다. 이제 바닥부터 우리가 만드니 SC 가 기본 컨트롤이 된다.
- 접두어를 뗀다(`TSCButton` → `TButton`). 유닛 묶음과 속성·이벤트 이름은 델파이 기준으로 맞춘다.
- 단순히 옮기는 데 그치지 않고, 델파이의 낡은 아키텍처는 개선한다.

대응표(자동 생성): [standard-controls-map.md](standard-controls-map.md), `python tools\screname\inventory.py`.
SC 클래스는 847개이고, 그중 84개가 델파이 VCL 에 같은 이름이 있다. 대응표는 델파이 소스의 클래스 이름과 published 속성
이름만 읽는다(구현은 읽지도 옮기지도 않음).

## 원칙 갱신 (2026-12-01): 델파이 호환은 우선순위가 낮다

사용자: "굳이 델파이와의 호환성을 너무 따질 필요는 없을 것 같아 - 규칙만 잘 만들면 AI로 일괄 작업하는게 훨씬 쉽고 편해보임".

- 이름·속성·이벤트는 **좋은 설계가 먼저**다. 델파이 이름은 개념이 같고 손해가 없을 때만 따른다(익숙함의 이점).
- 델파이 코드를 가져오는 일은 **변환 규칙 문서 + AI 일괄 작업**으로 한다. 규칙은 대응표(standard-controls-map.md),
  개념 대응, 바꾸는 예로 이루어진다. 실행 시간 호환층도, 정교한 변환 프로그램도 만들지 않는다.
- 아래 원칙 중 "델파이와 같은 이름, 같은 동작"은 이 갱신을 따른다.

## 원칙: 겉은 델파이, 속은 새 구조, 호환 짐은 지지 않는다

델파이 코드를 가져올 때 손이 덜 가야 한다. 그러나 델파이처럼 30년 전 버전까지 끌어안느라 비대해지고 쓰기 어려워지면
안 된다(사용자: "30년전 버전까지 지원하기 위해 현재 너무 비대해졌고, 그것 때문에 사용성이 너무 떨어짐").

| 층 | 무엇 | 기준 |
|---|---|---|
| 표면 | 클래스 이름, 유닛 묶음, 개념이 지금도 맞는 속성·이벤트(`Text`·`ReadOnly`·`OnChange`·`Items`·`Align`) | 델파이와 같은 이름, 같은 동작 |
| 낡은 것 | 색·테두리 속성, owner-draw 이벤트, 노드 객체 목록, Windows 95 시절 것(Ctl3D·Bevel·BiDi·VCL 스타일·VCL 도킹·IME 이름·DoubleBuffered·Touch) | **라이브러리에 두지 않는다.** 가져올 때 변환 도구가 새 구조로 바꾼다 |

- 호환은 실행 시간 어댑터가 아니라 **가져오기 도구**(`lumi migrate`, 계획)로 한다.
  - 델파이 코드와 .dfm 을 읽는다.
  - 낡은 속성은 스타일로, owner-draw 는 렌더러로, TDB* 는 바인딩으로 바꾼다.
  - 바꾸지 못한 곳은 줄 단위 보고로 남긴다.
  - 그래서 라이브러리는 한 벌의 새 구조만 지닌다.
- 도구는 텍스트를 넣으면 텍스트가 나온다. 명령줄로 돌리고 결과를 검증할 수 있다(AI 친화 원칙). 사람도 AI 도 같은 도구로 이식한다.

### 변환기가 무엇을 덜어 주는가

사용자: "컨버터가 훌륭하면 uses 절 및 dfm 등은 어느정도 해소될 것 같음".

- **변환기가 맡는 것**
  - uses 절: 델파이 유닛을 우리 유닛으로.
  - .dfm: .form 으로, 낡은 속성은 스타일로.
  - 클래스 이름 바꾸기.
  - 기계적으로 대응하는 속성·이벤트 이름.
  - 그래서 유닛 이름·묶음은 델파이에 묶이지 않고 우리 설계대로 정해도 된다.
- **변환기로 어려운 것: 코드 본문이 API 를 쓰는 방식**
  - 예: `Node.Parent.Items[i]`, `Canvas.TextOut`, `Perform(WM_..)`, `Items.Objects[i]`.
  - 이벤트 핸들러 안의 로직은 의미를 알아야 바꿀 수 있다.
  - 그래서 이름 맞추기의 우선순위는 **코드에서 부르는 API**(메서드·속성·이벤트 시그니처)다. 디자이너에서만 쓰는 속성은 그다음이다.
- 이름을 맞추면 변환기 말고도 좋은 점이 있다.
  - 새 코드를 쓰는 사람과 AI 가 아는 델파이 지식이 그대로 통한다.
  - 수천 화면 업무 앱을 만들 개발자는 대부분 델파이 경험자다.

## 개선할 낡은 구조 (제안)

1. **컨트롤마다 창(HWND)** → 창 없는 컨트롤. **이미 되어 있다**(아래 「창 없는 구조 검토」). 남은 것은 팝업 창과 메시지 창이다.
2. **컨트롤마다 색·글꼴·테두리 속성**(Color·ParentColor·Font·BorderStyle) → 스타일 시트(UI.Styles, CSS). 가져오기 도구가 인라인 스타일로 바꾼다.
3. **DB 컨트롤 두 벌**(TEdit 와 TDBEdit, SC 도 SCDb*) → 컨트롤 하나에 데이터 바인딩(SCDataSetBinding 방향). 가져오기 도구가 TDB* 를 컨트롤 + 바인딩으로 바꾼다.
4. **owner-draw 이벤트**(OnDrawItem·OnCustomDraw*) → 항목 템플릿과 셀 렌더러. 가져오기 도구가 이벤트를 렌더러로 옮기거나 보고한다.
5. **노드·항목 객체 목록**(TTreeNodes·TListItems 가 데이터를 복사해 보관) → 데이터 소스(가상) 모델. `Items` 는 메모리 데이터 소스로 제공한다.
6. **ImageList + ImageIndex** → 이름 있는 이미지(SVG). 델파이 10.4 의 `ImageName` 과 같은 방향.
7. **TAction** → 명령(SCCommand). 가져오기 도구가 바꾼다.
8. **CM_*/WM_* 메시지로 하는 내부 통지** → 형이 있는 가상 메서드. 메시지 처리 코드는 가져오기 도구가 보고한다.
9. **배치: 픽셀 좌표 + Align/Anchors** → 이것은 유지하고 흐름·격자 배치를 더한다. 단위는 DPI 와 무관하게.
10. **전역 싱글턴**(Application·Screen·Clipboard) → 서비스. 이름은 남긴다.
11. **화면 갱신은 메인 스레드에서만**(델파이는 `Synchronize`/`Queue` 를 잊으면 가끔 죽고, Synchronize 는 교착을 부른다)
    → 어느 스레드에서든 `Edit1.Text := S`.
    - 동작: 설정자가 UI 스레드가 아니면 **잠금 없는 큐**(MPSC)에 넣고 UI 스레드를 깨운다. UI 스레드가 다음 프레임 전에 적용하고,
      같은 속성의 연속 쓰기는 마지막 값만 남긴다. 이벤트는 늘 UI 스레드에서 일어난다.
    - 작업 스레드에서 읽으면 대기 중이거나 마지막으로 적용된 값을 돌려준다. 여러 속성을 함께 바꾸는 묶음은
      `Control.Update(procedure ...)` 로 한다.
    - 지금 UI.Controls 의 전역 잠금(`UILock`)도 이 큐로 바꾼다. 잠금 경쟁과 교착이 함께 사라진다.
    - 업무 앱의 흔한 경우(작업 스레드가 데이터를 받아 화면에 반영)는 데이터 바인딩이 이 큐를 쓴다. 작업 스레드는 데이터만 바꾼다.
    - 설정자 수천 개에 넣는 방법: 바닥의 공통 장치와 도구로 일괄 변환한다. 컴파일러 자동 생성은 작업 공간의 `docs\compiler-backlog.md`
      「UI 스레드 속성 설정자 자동 생성」. 바닥을 옮길 때 같이 한다.

## 진행 순서 (제안)

1. 대응표 확정: 클래스 → 표준 이름 → 유닛. SC 고유 컨트롤의 유닛 이름도 정한다.
2. 기계적 이름 바꾸기: 도구로 일괄 치환한다. 옛 SC 이름은 별칭으로 두지 않고 도구가 쓰는 쪽(IDE·시범)까지 함께 바꾼다. 시범과 IDE 자체 검사로 확인한다.
3. 컨트롤별로 표면 맞추기와 개선: 자주 쓰는 것부터(StdCtrls → ExtCtrls → ComCtrls → Grids).
4. 가져오기 도구(`lumi migrate`): **나중에**(사용자: "변환기는 나중에 만들어도 된다. 지금은 우리것 구현이 먼저다"). 대응표와 변환 규칙을 데이터로 두고 시범 델파이 프로젝트로 검증한다.
5. 바닥 옮기기: vclcompat 를 UI.Controls 로 대체. IDE 를 완성한 뒤에 한다.

## 창 없는 구조 검토 (GPUI 와 비교, 2026-12-01)

사용자: "rust의 gpui처럼, 각 컨트롤이 핸들을 하나씩 가지지 않는 방법으로 전환 가능한지 검토".

### 실측: 컨트롤은 이미 창이 없다

- vclcompat 에서 `TWinControl = UI.Controls.TControl` 이다. `TCustomControl = class(UI.Controls.TControl)` 이고, SC 컨트롤 89개가 그
  위에 있다. 모두 폼의 Direct2D 표면 하나에 그린다. 창은 **폼마다 하나**다(UI.Forms, `ID2D1HwndRenderTarget`).
- `Handle` 을 물으면 그때 창이 생긴다. 다만 화면에 없는 **메시지 전용 창**(HWND_MESSAGE)이다. SC 코드가
  `SetTimer(Handle…)`·`PostMessage(Handle…)` 를 쓰기 때문이다(60곳).
- 진짜 창을 따로 갖는 것은 다음뿐이다.
  - 팝업: 메뉴 `TPopupWindow`, 드롭다운 `TPopupControl`, 힌트·풍선 도움말, 토스트, 떠 있는 도구 막대. 모두 `TCustomForm` 기반의 최상위 창이다.
  - 끌기 중의 표시 창: SCGhostWindow, SCResizeGrip 의 선.
- 정정: 패키지판 IDE 흰 캡처를 "SC 자식 창이 늦게 그려서"라고 설명했는데, 자식 창은 없다. 실제 원인은 폼 표면이
  합성되기 전에 PrintWindow 가 찍은 것이다. 고친 방법(다시 그리기·DwmFlush·한 가지 색이면 다시)은 그대로 맞다.

### GPUI 와 같은 점, 다른 점

| | GPUI | 우리 |
|---|---|---|
| 창 | 창마다 표면 하나 | 같음 (폼마다 HWND 하나) |
| 그리기 | 자체 GPU 렌더러(Windows 는 DirectX 11), 기본 도형 일괄 처리 | Direct2D(GPU), `ID2D1HwndRenderTarget` |
| 상태와 트리 | 엔티티(상태)는 유지, 요소 트리는 매 프레임 다시 만듦(즉시 모드에 가까움) | 컴포넌트 트리 유지(retained). 델파이식 RAD·디자이너·.form 과 맞음 |
| 배치 | Taffy(flexbox) | Align/Anchors + 픽셀. 흐름·격자는 계획 |
| 팝오버·메뉴 | 대부분 창 안 오버레이(지연 그리기) | 별도 최상위 창. 그래서 활성화가 바뀌고 깜빡였음 |
| 입력·명령 | 액션 + 키 바인딩 문맥(포커스 경로를 따라 디스패치) | 이벤트 + TAction/명령. 키맵은 TextEditor 에 따로 있음 |
| 비동기 | UI 스레드와 묶인 실행기(spawn) | Queue/타이머(메시지 창) |

### 결론과 권고

1. **전환은 이미 대부분 되어 있다.** 남은 일은 "핸들을 없애는 것"보다 VCL 모양의 잔재를 걷는 것이다.
   - SC 에 `message WM_*` 처리 204줄, `message CM_*` 196줄, `CreateParams` 109줄, `.Handle` 215줄이 있다.
   - vclcompat 가 이것들을 흉내 내 준다. 낡은 구조 개선 항목 8(형이 있는 가상 메서드)이 이것이다.
2. **메시지 전용 창을 없앤다.** `SetTimer(Handle)`·`PostMessage(Handle)` 대신 플랫폼 타이머(UI.Timers, 창 하나 공유)와
   `Queue` 를 쓰면 컨트롤마다 생기던 USER 객체가 사라진다. 기계적으로 바꿀 수 있다(60곳).
3. **팝업을 창 안 오버레이로.** 폼 안에 들어가는 메뉴·드롭다운·힌트는 폼 표면 위 오버레이 층에 그린다.
   - 활성화 이동이 없어지므로 깜빡임·포커스 문제가 근본적으로 사라진다. 가드(RegisterPopupOpenQuery)는 필요 없어진다.
   - 폼 밖으로 나가야 하는 경우(창 가장자리의 메뉴·작은 대화상자 옆 드롭다운)에만 활성화되지 않는 최상위 창을 쓴다.
   - 가장 큰 효과가 있는 항목이다.
4. **표면을 DXGI 스왑 체인 + DirectComposition 으로**(선택). 크기 바꿀 때 번쩍임이 없어지고 투명·애니메이션이 매끄러워진다.
   PrintWindow 대신 표면을 직접 읽어 캡처하므로 합성 경합도 없다.
5. **유지할 것:** retained 컴포넌트 트리. 수천 화면 업무 앱, RAD 디자이너, .form 직렬화에는 즉시 모드보다 맞다.
   GPUI 에서 가져올 것은 위 2~4와 배치(flex)·키 바인딩 문맥이다.

### 진행 (2026-12-01)

| 항목 | 상태 |
|---|---|
| 오버레이 층(UI.Controls.TWinControl.AddOverlay, 바깥 누름 OverlayOutsidePress, 그림자) | 됨 |
| 힌트(THintWindow·TSCHintWindow) | 됨 — 폼 안에 들어가면 그 폼에 그림 |
| 창 없는 폼 TForm.ShowInside(바깥 창이 그림·입력·배율·포커스를 맡음, MessageHandle 로 타이머) | 됨 |
| 메뉴(TPopupWindow) | 됨 — 연 쪽 창 안, 폼에 맞춤, 자체 검사 'menu inside the window' |
| 드롭다운(TPopupControl: 콤보·날짜·색) | 됨 — Opener 의 창 안, 자체 검사 'drop-down inside the window' |
| 폼 디자이너(자식 창 두 겹 → 탭 페이지의 컨트롤 + 창 없는 폼, 디자이너 메시지 전달, 확대 변환) | 됨 — IDE 에 자식 창 없음 |
| 대화상자 | 됨 — 사용자 결정(2026-12-20, 앞선 결정을 바꿈): 모두 별도 창(델파이처럼). 크기로 갈리던 창 안 모달(480×320 이하)은 같은 종류가 두 모양으로 보여 걷음. 창 안 모달(덮개·제목 줄·끌기·×)은 TForm.ModalInside = miInside 로 청한 폼만. Enter·Esc 는 VCL 처럼 폼 → 포커스 컨트롤 → 자식들(CM_DIALOGKEY) |
| 메시지 전용 창 걷기(SetTimer(Handle)·PostMessage(Handle) → UI.Timers·Queue) | 남음 |
| 고DPI(125%·150%)에서 오버레이 자리·크기 | 확인 못 함(이 기계 96 DPI) |

## 이름 바꾸기와 패키지 나누기 (2026-12-05)

사용자 결정: 팔레트를 채우기 전에 이름부터 바꾼다(TSC* → T*, UI.* 와 겹치는 것 정리). 앱이 링크하는 가벼운 controls 패키지를
따로 두고, 편집기·인스펙터 같은 나머지는 IDE 에만 둔다.

| 항목 | 상태 |
|---|---|
| 패키지: sc(바탕 57유닛) · controls(표준 컨트롤·그리드, Lumi 포함) · sceditor · scextra(IDE 전용). `tools\splitsc\layers.py` 가 의존으로 나눔 | 됨 |
| 이름: TSCButton·TSCCheckBox·TSCEdit·TSCGrid·TSCGroupBox·TSCLabel·TSCPanel·TSCRadioButton → T* | 됨 |
| UI.StdCtrls 는 TImage 만, UI.ExtCtrls 는 TFrame·TDataModule, 캡션 단추는 UI.Forms.TTitleBarButton | 됨 |
| 그리드 바인딩: UI.Grids 는 TGridSource·IGridSourceListener 만, SC TGrid 의 DataSource 가 받음 | 됨 |
| 팔레트(UI.Icons): Standard·Additional·Win32·Windows 10·Dialogs·Data Access·Data Controls 에 SC 컨트롤 | 됨 |
| SC 표준 컨트롤 유닛이 RegisterClasses(폼 파일이 GetClass 로 찾음), lumi 기호 색인에 sc·controls 유닛 | 됨 |
| IDE 설계 표면은 csDesigning(델파이처럼 소유자가 넘김): SC TEdit 글꼴이 밀도로 바뀌지 않음 | 됨 |
| 폼 쓰기가 stored 지정자를 따름(IsStoredProp) | 됨 |
| vclcompat: csAcceptsControls → AcceptsControls(디자이너가 SC 패널·그룹 상자에 넣음) | 됨 |
| SC D2D 캔버스: 타깃이 바뀌면 타깃 소속 캐시를 버림(줌·DPI 로 창 타깃을 새로 만들면 프레임이 통째로 버려지던 것) | 됨 |
| SC 컨트롤의 TextBaseline(디자이너 기준선 맞춤) | TLabel·TEdit·TButton·TCheckBox·TRadioButton·TMemo(첫 줄)·TComboBox(TCustomEdit 것) 됨 — 캡처로 글자 맨 아래 행 일치 확인(outaseline) |
| 자동 크기 라벨의 높이: 창(메시지 전용)이 생길 때까지 파일 값으로 남음(폭은 곧바로 맞춤) | 남음 — PilotDemo11 고정값은 라벨 제 크기(34×15) |
| TSCImage(보기 컨트롤) 이름: UI 의 TImage 와 겹치지 않게 | 남음 |
| 팔레트 더 채우기 | 됨(2026-12-05): Additional·Win32·Windows 10·Dialogs(controls 에 13유닛), 메뉴(TMenuBar·TPopupMenu, SC 메뉴가 표준 — TSCMenuItem/TSCPopupMenu → TMenuItem/TPopupMenu, 메뉴 디자이너·항목 OnClick), TActionList(본체 SCActionList, Vcl.ActnList 는 별칭, 액션 목록 편집기), Data Access(TDataSource·TMemDataset)·Data Controls(SC DB 컨트롤 20종·TDbNavigator, Data.DB 그대로 — 2026-12-05 결정) |
| 메뉴 디자이너·액션 목록 편집기가 모달 창 | 남음 — 처리기를 만들면 코드 편집기가 창 뒤에 있음(델파이는 모달 아님) |
| TMemDataset 의 행을 폼 파일에 저장(설계 때 넣은 데이터) | 남음 |
