/// <summary>
///   Direct2D 기반 세그먼트 날짜/시간 선택 컨트롤.
///   포맷 문자열을 토큰 세그먼트로 파싱하여 D2D로 직접 렌더링합니다.
/// </summary>
unit Vcl.DateTimePicker;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.DateUtils,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.PopupControl,
  Vcl.ScrollController,   // TScrollRepeater — 스핀 버튼 연속 눌림
  Vcl.UIAProvider,
  Vcl.CalendarOptions,
  Vcl.Color;
{$ENDREGION}

const
  /// <summary>세그먼트 영역 상하 여백 (96DPI 논리 px).</summary>
  DTP_PAD_Y_96 = 4;

  /// <summary>
  ///   UIA ExpandCollapse 패턴의 비동기 오픈/클로즈 트리거 메시지.
  ///   UIAExpandSelf 가 블로킹 드롭다운(ToggleDropdown → ShowAt 의 자체 메시지 루프)을 직접 호출하면
  ///   RunMain(TThread.Synchronize) 안에서 UIA 스레드가 팝업이 닫힐 때까지 hang 되므로,
  ///   PostMessage 로 메인 스레드에 위임하고 즉시 반환한다. WParam &lt;&gt; 0 = Expand, 0 = Collapse.
  /// </summary>
  CM_SCUIA_EXPAND = WM_APP + 218;

type
  /// <summary>날짜/시간 선택기 종류.</summary>
  TDtKind = (
    dtkDate,
    dtkTime,
    dtkDateTime
  );

  /// <summary>날짜를 고르는 방법(델파이의 같은 이름) — 달력을 펼치거나, 위/아래 단추로 칸을 올리고 내린다.</summary>
  TDTDateMode = (
    dmComboBox,
    dmUpDown
  );

  /// <summary>세그먼트 종류.</summary>
  TDtSegmentKind = (
    skYear,
    skMonth,
    skDay,
    skHour,
    skMinute,
    skSecond,
    skLiteral
  );

  /// <summary>포맷 문자열 하나의 토큰(세그먼트) 정보를 담는 레코드.</summary>
  TDtSegment = record
    /// <summary>세그먼트 종류(년/월/일/시/분/초/리터럴).</summary>
    Kind:  TDtSegmentKind;
    /// <summary>화면에 표시되는 텍스트 (zero-pad 포함).</summary>
    Text:  string;
    /// <summary>편집 가능한 최솟값. 리터럴이면 의미 없음.</summary>
    Min:   Integer;
    /// <summary>편집 가능한 최댓값. 리터럴이면 의미 없음.</summary>
    Max:   Integer;
    /// <summary>포맷 문자 수 (zero-pad 기준, 예: yyyy=4, MM=2).</summary>
    Width: Integer;
  end;

  /// <summary>
  ///   Direct2D 기반 날짜/시간 선택 컨트롤.
  ///   포맷 문자열을 세그먼트로 파싱하고 D2D로 직접 렌더링합니다.
  ///   dtkDate/dtkDateTime 에서 ▼ 버튼 또는 Alt+아래로 달력 드롭다운을 엽니다.
  ///   ESC/외부 클릭으로 팝업을 닫습니다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDateTimePicker = class(TCustomControl, IAccessibleControl, IErrorState, IValidatable)
  private
    FAliveFlag:   PBoolean;          // ToggleDropdown 모달 루프 중 본체 파괴 감지용 스택 생존 플래그(nil=루프 밖)
    { 달력에서 누른 Tab 이 곧 온다. 달력은 날짜 전체를 고르므로 그 Tab 은 칸 사이를 돌지 않고 이 컨트롤을 떠난다 }
    FLeavingCalendar: Boolean;
    FCalPopup:    TPopupControl;   // 달력 드롭다운 팝업 (ShowAt 블록 중에만 유효)
    FDateTime:    TDateTime;
    { 값을 누가 대입했는가 — 아니면 생성자가 넣은 「지금」이라 .dfm 에 쓰지 않는다. }
    FDateTimeAssigned: Boolean;
    FIsEmpty:     Boolean;   // 값이 없다 — Checked 는 이것의 반대로, 따로 두지 않는다
    { Checked 를 꺼서 비운 것이라 체크 상자가 있으면 마지막 날짜를 흐리게 보인다. 아니면 칸을 줄표로 보인다. }
    FShowsLastValue: Boolean;
    { 이 칸에 왔을 때, 또는 프로그램이 마지막으로 넣은 값 — UndoEdit 가 되돌린다 }
    FBeforeDateTime: TDateTime;
    FBeforeEmpty: Boolean;
    FBeforeShowsLastValue: Boolean;
    { 폼 파일이 Checked 를 껐다 — 뒤이어 읽는 날짜가 다시 켜지 않는다. }
    FIsUncheckedInFile: Boolean;
    FShowCheckbox: Boolean;
    FDateMode:    TDTDateMode;
    FAllowEmpty:  Boolean;
    FFocusedSeg:  Integer;
    FAutoTab:     Boolean;
    FFormat:      string;
    { 검증 — 사유가 있으면 테두리를 status.danger 로 그리고 힌트로 보인다. }
    FErrorText:   string;
    FLeftUnread:  Boolean;   { 버린 숫자가 있다고 아직 말하지 않았다 — 칸을 떠나며, 또는 Enter 를 받아 버렸다 }
    FRefusedNow:  Boolean;   { 지금 눌린 키가 값이 되지 않은 숫자에 막혔다 }
    FSavedHint:   TSavedHint;
    FOnValidate:  TValidateInputEvent;
    FRequired:    Boolean;   // 필수 입력 — 테두리를 required.border 색으로, 비었으면 검증 실패
    procedure SetRequired(AValue: Boolean);
  private
    { IErrorState · IValidatable 구현 — 인터페이스로만 불리므로 private 이면 된다. }
    procedure SetErrorText(const AValue: string);
    { 앱이 정한 오류, 없으면 버린 숫자의 까닭 }
    function  ShownError: string;
    function  UnreadReason: string;
    procedure SetLeftUnread(AValue: Boolean);
    function  GetErrorText: string;
    function  ValidateInput(out AError: string): Boolean;
  private
    FKind:        TDtKind;
    FMaxDate:     TDate;
    FPageStep:    Integer;
    FTabMovesSegments: Boolean;
    FMinDate:     TDate;
    FOnChange:    TNotifyEvent;
    FOnCloseUp:   TNotifyEvent;
    FOnDropDown:  TNotifyEvent;
    FReadOnly:    Boolean;
    FRepeatDir:   Integer;           // 반복 중 StepSegment 에 넘길 방향(+1/-1)
    FRepeater:    TScrollRepeater; // 스핀 버튼 연속 눌림
    FSegments:    TList<TDtSegment>;
    FShowBorder:  Boolean;
    FShowSpinButtons: Boolean;
    /// <summary>마우스가 이 컨트롤 안에 있는지 — <b>호버 테두리</b>에 쓴다.</summary>
    /// <remarks>
    ///   주의: <c>CM_MOUSEENTER</c>·<c>CM_MOUSELEAVE</c> 로만 갱신한다. 내부에 늘 떠 있는 자식이
    ///   없으므로(편집칸은 편집 중에만 보이고, 그때는 <c>ssFocus</c> 가 이긴다) 부모가
    ///   받는 enter/leave 가 그대로 맞는다.
    /// </remarks>
    FMouseInside: Boolean;
    FHotPart:     Integer;  // 호버 부위(0=없음, 1=스핀 위, 2=스핀 아래, 3=드롭다운, 4=체크 상자)
    FPressedPart: Integer;  // 버튼 눌림 부위(값 의미는 FHotPart 와 동일)
    FTypeBuf:     string;
    FCalColors: TMonthCalColors;          // 펼친 달력에 넘길 색
    FWeekOptions: TCalendarWeekOptions;   // 펼친 달력에 넘길 설정
    { UIA 값 변경 통지의 직전 값 — 같은 값을 되풀이해 보내지 않기 위한 기준선. }
    FUIAValueLast: string;
    procedure SetShowBorder(AValue: Boolean);
    procedure SetShowSpinButtons(AValue: Boolean);   // 숫자 누적 입력 버퍼

    function  GetChecked: Boolean;
    procedure SetChecked(AValue: Boolean);
    procedure SetShowCheckbox(AValue: Boolean);
    procedure SetDateMode(AValue: TDTDateMode);
    { 체크 상자가 꺼져 있다 — 켤 때까지 칸을 고를 수도 고칠 수도 없다. }
    function  IsLocked: Boolean;
    function  CanEditFields: Boolean;
    { 달력 단추가 있다. 시간에는 달력이 없다. }
    function  HasDropdown: Boolean;
    { 위/아래 단추가 있다. }
    function  HasSpin: Boolean;
    function  ButtonCount: Integer;
    { 포커스가 처음·마지막에 서는 자리. 체크 상자가 있으면 그것이 첫 자리다(CHECKBOX_STOP). }
    function  FirstStop: Integer;
    function  LastStop: Integer;
    { 사용자가 체크 상자를 켜거나 끈다. OnChange 를 낸다. }
    procedure ToggleChecked;
    procedure ShowState(AWasChecked, AUser: Boolean);
    function  ClampDateTime(AValue: TDateTime): TDateTime;
    /// <summary>스핀 버튼을 누르고 있는 동안 반복 발화되는 핸들러.</summary>
    procedure DoSpinRepeat(ASender: TObject);
    function  DefaultFormat: string;
    procedure DoCalendarSelect(Sender: TObject);
    function  EffectiveFormat: string;
    function  FirstEditableSeg: Integer;
    function  GetDate: TDate;
    function  GetTime: TTime;
    function  LastEditableSeg: Integer;
    function  NextEditableSeg(AFromIdx: Integer): Integer;
    function  PrevEditableSeg(AFromIdx: Integer): Integer;
    function  SegValue(AIdx: Integer): Word;
    procedure SetDate(AValue: TDate);
    procedure SetDateTime(AValue: TDateTime);
    procedure SetFormat(const AValue: string);
    procedure SetKind(AValue: TDtKind);
    procedure SetSegValue(AIdx: Integer; AValue: Word);
    procedure SetTime(AValue: TTime);
    procedure SetDroppedDown(AValue: Boolean);
    procedure SetCalColors(AValue: TMonthCalColors);
    procedure SetWeekOptions(AValue: TCalendarWeekOptions);
    procedure StepSegment(ADelta: Integer);
    procedure ToggleDropdown;
    procedure TypeDigit(ACh: Char);
    { 친 숫자가 지금 칸에 설 수 있는 값인가. 연도는 자리를 다 채워야 한다 — 「20」 은 20년이 아니라 치다 만 것이다. }
    function  IsTypedValue(AValue, ADigits: Integer): Boolean;
    { 지금 치는 것이 줄여 친 날짜일 수 있는가 — KeyEntry 를 켠 폼에서, 네 자리 연도로 시작하는 날짜의 연도 칸 }
    function  TakesShortDate: Boolean;
    function  SegOf(AKind: TDtSegmentKind): Integer;
    { 달과 날만, 또는 날만 바꾼다. 없는 날이면 소리를 내고 False }
    function  ApplyShort(AYear, AMonth, ADay, ANextSeg: Integer): Boolean;
    { 비었으면 오늘 }
    function  DateToStepFrom: TDate;
    procedure SetToday;
    { 연도 칸에 네 자리를 다 쳤다. True: 월일이거나 연월이라 여기서 끝났다 }
    function  TakeFourDigits: Boolean;
    procedure CMSCUIAExpand(var AMessage: TMessage); message CM_SCUIA_EXPAND;
  protected
    function  PaintsChosenColor: Boolean; override;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    /// <summary>다음 숫자를 기다리던 숫자를 값으로 확정한다. 칸을 떠나는 길은 모두 이것을 먼저 부른다.</summary>
    /// <returns>
    ///   False 면 친 대로 되지 않았다 — 없는 값(0월, 두 자리 연도)이라 앞의 값으로 되돌렸거나, 범위 때문에 다른 날짜가
    ///   되었다. 없는 값이면 소리를 낸다.
    /// </returns>
    function  FinishTyping: Boolean;
    /// <summary>다음 숫자를 기다리던 숫자를 버린다.</summary>
    procedure DropTyped;
    /// <summary>숫자 하나를 받기 직전. 데이터에 이은 칸이 레코드의 편집을 시작한다.</summary>
    procedure TypingDigit; virtual;
    /// <summary><see cref="DateTime"/> 을 <c>.dfm</c> 에 쓸지 — 누가 대입한 값일 때만.</summary>
    /// <returns>쓸 것이면 True.</returns>
    function  IsDateTimeStored: Boolean; virtual;
    /// <summary><see cref="Checked"/> 를 <c>.dfm</c> 에 쓸지.</summary>
    /// <returns>쓸 것이면 True.</returns>
    function  IsCheckedStored: Boolean; virtual;
    /// <summary>값을 비우고, 다시 고르기 시작할 날짜를 정한다(OnChange 없음).</summary>
    /// <param name="AStart">칸을 다시 채울 때 출발하는 값.</param>
    procedure ClearTo(AStart: TDateTime);
    /// <summary>체크 상자의 사각형. 없으면 빈 사각형.</summary>
    function  CheckBoxRect: TRect;
    // IAccessibleControl — UIA(DateTimePicker: Value + 캘린더 드롭다운 ExpandCollapse) 노출.
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
    /// <summary>스핀/드롭다운 버튼 하나의 너비. TSpinEdit 과 같은 산식(높이의 절반 + 하한·상한).</summary>
    function  ButtonWidth: Integer;
    /// <summary>우측 버튼 영역 전체 사각형.</summary>
    function  ButtonsRect: TRect;
    /// <summary>버튼 영역의 클릭 판정 사각형(device px). 그리기 영역(<see cref="ButtonsRect"/>)은
    ///   그대로 두고 판정만 왼쪽으로 넓힌다(TSplitter.HotZone 과 같은 패턴). 버튼이 오른쪽
    ///   정렬이므로 왼쪽 변만 밀면 되고, 텍스트 영역 침범을 막으려 폭의 절반으로 클램프한다.</summary>
    function  ButtonsHitRect: TRect;
    /// <summary>구분선을 외곽 테두리 안쪽으로 들여 놓을 두께(px). 테두리 미표시면 0.</summary>
    function  FrameInset: Integer;
    /// <summary>좌표가 어느 버튼 칸인지 판정한다(0=버튼 밖, 1=스핀 위, 2=스핀 아래, 3=드롭다운).</summary>
    function  ButtonPartAt(AX, AY: Integer): Integer;
    /// <summary>호버 부위를 갱신하고 바뀌었으면 다시 그린다.</summary>
    procedure SetHotPart(AValue: Integer);
    /// <summary>세그먼트 텍스트 영역(버튼 좌측, 가로 패딩 적용).</summary>
    function  FieldRect: TRect;
    /// <summary>AIdx 번째 세그먼트의 화면 사각형을 반환합니다.</summary>
    /// <param name="AIdx">세그먼트 인덱스 (0-based).</param>
    function  SegmentRect(AIdx: Integer): TRect;
    /// <summary>FDateTime + EffectiveFormat → FSegments 재생성.</summary>
    procedure RebuildSegments;
    /// <summary>
    ///   값을 [MinDate, MaxDate]로 클램프 후 세그먼트 재생성 + Invalidate.
    ///   AUser=True이면 DoChange를 추가 호출합니다.
    /// </summary>
    procedure ApplyDateTime(AValue: TDateTime; AUser: Boolean);
    procedure KeepInRange;
    procedure SetMaxDate(AValue: TDate);
    procedure SetMinDate(AValue: TDate);
    /// <summary>값을 비운다. <c>AUser</c> 가 True 면 OnChange 를 낸다.</summary>
    /// <param name="AShowsLastValue">True 면 체크 상자를 끈 것 — 날짜를 흐리게 남겨 보인다.</param>
    procedure ClearValue(AUser: Boolean; AShowsLastValue: Boolean = False);
    /// <summary>OnChange 이벤트를 발생시킵니다.</summary>
    procedure DoChange; virtual;
    /// <summary>델파이의 <c>Change</c> — 값이 바뀌었다. OnChange 를 낸다. 옮겨 온 컨트롤이 재정의한다.</summary>
    procedure Change; virtual;
    procedure ApplyDensity(ADensity: TDensity); override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    { 휠: 포커스를 가진 채로 굴리면 고른 칸의 값을 바꾼다(커서만 얹은 것으로는 바뀌지 않는다) }
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure KeyPress(var Key: Char); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CMMouseEnter(var AMessage: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintPickerD2D(ACanvas: TD2DCanvas);
    procedure Resize; override;
    function  WantKeyDlgCode: Word; override;
    /// <summary>
    ///   값이 바뀌기 직전에 부른다(코드·키·휠·달력 모두) — 델파이의 같은 이름. False 를 돌려주면 바꾸지 않는다.
    ///   옮긴 코드가 재정의한다.
    /// </summary>
    function  MsgSetDateTime(Value: TSystemTime): Boolean; virtual;
  public
    /// <summary><see cref="Vcl.Base.Controls.TControl.KeyHints"/> 참조.</summary>
    procedure KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc); override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>달력 드롭다운이 열려 있는지.</summary>
    /// <remarks>
    ///   주의: 팝업이 열리면 <c>TPopupControl.ShowAt</c> 이 포커스를 그쪽으로 옮긴다. 이 컨트롤을
    ///   호스팅하는 쪽(예: 그리드 인플레이스 편집)은 그 포커스 상실을 "편집 끝"으로 오해하지
    ///   않도록 이 값을 확인해야 한다.
    /// </remarks>
    /// <returns>달력이 떠 있으면 True.</returns>
    function IsDropdownOpen: Boolean;
    /// <summary>달력이 열려 있는가. False 를 넣으면 닫고, True 를 넣으면 연다(DTM_CLOSEMONTHCAL).</summary>
    /// <remarks>주의: 여는 것은 <b>지금 하던 일이 끝난 뒤</b>다 — 넣은 직후에 읽으면 아직 False 다.</remarks>
    property DroppedDown: Boolean read IsDropdownOpen write SetDroppedDown;
    /// <summary>치던 숫자를 값으로 확정한다. False 면 값이 되지 않아 앞의 값으로 되돌렸다.</summary>
    function FinishEdit: Boolean; override;
    /// <summary><see cref="Vcl.Base.Controls.TControl.InputUnread"/> 참조.</summary>
    function InputUnread(out AReason: string): Boolean; override;
    /// <summary>열린 달력에서 날을 옮겨 두었으면 그 날을 넣고 달력을 닫는다.</summary>
    function LeaveByKey: Boolean; override;
    /// <summary>이 칸에 온 뒤 고친 것을 고치기 전의 값(빈 칸이었으면 빈 칸)으로 되돌린다.</summary>
    function UndoEdit: Boolean; override;
    procedure KeepEdit; override;
    /// <summary>값을 비운다(OnChange 없음). 날짜를 다시 넣으면 채워진다.</summary>
    procedure Clear;
    /// <summary>값이 비어 있는지. 비어 있는 동안 <c>DateTime</c> 은 마지막 값을 그대로 돌려준다.</summary>
    property IsEmpty: Boolean read FIsEmpty;
  published
    /// <summary>바탕색. 정하지 않으면 테마의 것이고 폼 파일에 적히지 않는다. <c>clDefault</c> 는 되돌린다.</summary>
    /// <remarks><c>Style</c>·CSS 와의 차례는 <see cref="TCustomControl.ChosenBackground"/> 에 있다.</remarks>
    property Color;
    /// <summary>현재 날짜/시간 값. 기본은 만들어진 때의 지금 — 대입하지 않았으면 <c>.dfm</c> 에 쓰지 않는다.</summary>
    /// <remarks>
    ///   주의: 생성자의 「지금」을 쓰면 폼을 디자인한 시각이 박혀, 실행할 때마다 그날로 뜬다. 쓰지 않으면
    ///   읽을 때 다시 그 시각의 「지금」이 된다.
    /// </remarks>
    property DateTime: TDateTime read FDateTime write SetDateTime stored IsDateTimeStored;
    /// <summary>
    ///   검증 실패 사유(<c>IErrorState</c>). 비어 있지 않으면 테두리가 오류색이 되고 힌트로 사유가 뜹니다.
    ///   지우는 것은 검증기 몫입니다.
    /// </summary>
    property ErrorText: string read FErrorText write SetErrorText;
    /// <summary>
    ///   저장 시점 앱 규칙(<c>IValidatable</c>). 「시작일은 오늘 이후」 같은 것. <c>AError</c> 를 채우면
    ///   실패입니다. <c>Required</c> 를 통과한 뒤에 불립니다.
    /// </summary>
    property OnValidate: TValidateInputEvent read FOnValidate write FOnValidate;
    /// <summary>
    ///   True 면 필수 입력 항목 — 테두리를 테마 토큰 'required.border' 색으로 표시하고(값이 있어도,
    ///   포커스 중에도 유지), 비어 있으면(<see cref="IsEmpty"/>) 검증이 실패합니다.
    /// </summary>
    /// <remarks>
    ///   <c>TCustomEdit.Required</c> 와 같은 뜻입니다. 오류(<see cref="ErrorText"/>)가 있으면 오류색이
    ///   이기고, 비활성이면 표시하지 않습니다. 값은 <see cref="Clear"/> 나 <see cref="AllowEmpty"/> 의
    ///   Delete 로 비워집니다.
    /// </remarks>
    property Required: Boolean read FRequired write SetRequired default False;
    /// <summary>날짜 부분. 시간은 기존 값을 유지합니다.</summary>
    /// <remarks><c>.dfm</c> 에는 쓰지 않는다 — <see cref="DateTime"/> 이 같은 값을 들고 있다.</remarks>
    property Date: TDate read GetDate write SetDate stored False;
    /// <summary>시간 부분. 날짜는 기존 값을 유지합니다.</summary>
    /// <remarks><c>.dfm</c> 에는 쓰지 않는다 — <see cref="DateTime"/> 이 같은 값을 들고 있다.</remarks>
    property Time: TTime read GetTime write SetTime stored False;
    /// <summary>날짜 앞에 체크 상자를 둔다 — 끄면 「값 없음」이다. 기본 False.</summary>
    /// <remarks>
    ///   꺼져 있는 동안 날짜는 흐리게 보이고 키·휠·위/아래 단추로 고칠 수 없습니다. 상자는 클릭이나 Space 로
    ///   켜고 끄며, 달력에서 날짜를 고르면 켜집니다.
    /// </remarks>
    property ShowCheckbox: Boolean read FShowCheckbox write SetShowCheckbox default False;
    /// <summary>값이 있는가 — 언제나 <see cref="IsEmpty"/> 의 반대다. 기본 True.</summary>
    /// <remarks>
    ///   코드로 바꾸면 <c>OnChange</c> 가 나지 않습니다. 날짜를 대입하면 켜집니다. <c>DateTime</c> 은 꺼져 있는
    ///   동안에도 마지막 값을 돌려줍니다.
    ///   주의: 체크 상자 없이 끄면 칸이 줄표로 보입니다(델파이는 날짜를 그대로 보여 값이 있는지 알 수 없다).
    /// </remarks>
    property Checked: Boolean read GetChecked write SetChecked stored IsCheckedStored default True;
    /// <summary>날짜를 달력으로 고를지(<c>dmComboBox</c>), 위/아래 단추로 고를지(<c>dmUpDown</c>). 기본 dmComboBox.</summary>
    /// <remarks>
    ///   <c>dmUpDown</c> 은 달력 단추를 없애고 <see cref="ShowSpinButtons"/> 와 관계없이 위/아래 단추를 둡니다.
    ///   <c>Kind = dtkTime</c> 이면 달력이 없으므로 이 속성은 아무것도 바꾸지 않습니다.
    /// </remarks>
    property DateMode: TDTDateMode read FDateMode write SetDateMode default dmComboBox;
    /// <summary>날짜/시간/복합 종류. 변경 시 포맷과 버튼 구성이 갱신됩니다.</summary>
    property Kind: TDtKind read FKind write SetKind default dtkDate;
    /// <summary>표시 포맷. 빈 문자열이면 Kind에 따른 기본 포맷을 사용합니다.</summary>
    property Format: string read FFormat write SetFormat;
    /// <summary>최소 날짜. 0이면 제한 없음.</summary>
    property MinDate: TDate read FMinDate write SetMinDate;
    /// <summary>최대 날짜. 0이면 제한 없음.</summary>
    property MaxDate: TDate read FMaxDate write SetMaxDate;
    /// <summary>펼친 달력의 주 시작 요일과 주말·공휴일 표시(<c>TMonthCalendar.WeekOptions</c> 와 같음).</summary>
    property WeekOptions: TCalendarWeekOptions read FWeekOptions write SetWeekOptions;
    /// <summary>펼친 달력의 색(<c>TMonthCalendar.CalColors</c> 와 같음). 델파이의 이름이다.</summary>
    property CalColors: TMonthCalColors read FCalColors write SetCalColors;
    /// <summary>PgUp/PgDn 이 한 번에 옮기는 폭. 기본 10.</summary>
    /// <remarks>
    ///   화살표(위/아래)는 1 씩, PgUp/PgDn 은 이 값만큼 <b>지금 선택된 칸</b>을 옮깁니다 —
    ///   스핀·슬라이더·스테퍼의 Increment/PageIncrement 와 같은 규칙입니다.
    ///   주의: 날짜 칸에서 한 주씩 넘기고 싶으면 7 로 두십시오.
    /// </remarks>
    property PageStep: Integer read FPageStep write FPageStep default 10;
    /// <summary>Tab/Shift+Tab 으로 년·월·일·시·분 칸 사이를 옮길지 여부. 기본 True.</summary>
    /// <remarks>
    ///   날짜를 이어서 칠 때 손이 왼쪽/오른쪽 화살표까지 가지 않아도 됩니다.
    ///   주의: <b>끝 칸에서는 폼의 다음 컨트롤로 나갑니다</b> — 그렇지 않으면 Tab 으로는
    ///     이 칸을 빠져나갈 수 없게 됩니다.
    ///   주의: 끄면 Tab 은 평소대로 폼 이동만 하고, 칸 이동은 좌우 화살표로 합니다.
    ///     한 화면에 입력 칸이 많아 Tab 을 여러 번 눌러야 하는 폼에서는 끄는 편이 낫습니다.
    /// </remarks>
    property TabMovesSegments: Boolean read FTabMovesSegments write FTabMovesSegments default True;
    /// <summary>마지막 조각까지 다 치면 Enter 없이 다음 입력 칸으로 간다. 기본은 False.</summary>
    property AutoTab: Boolean read FAutoTab write FAutoTab default False;
    /// <summary>읽기 전용. True이면 키보드/마우스 편집 불가.</summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    /// <summary>True 면 Delete 키로 값을 비울 수 있다.</summary>
    property AllowEmpty: Boolean read FAllowEmpty write FAllowEmpty default False;
    /// <summary>테두리 표시 여부. False면 embedded(그리드 셀 등)용으로 테두리를 그리지 않습니다.</summary>
    property ShowBorder: Boolean read FShowBorder write SetShowBorder default True;
    /// <summary>세그먼트 증감 스핀 버튼(▲▼) 표시 여부. False면 달력 드롭다운(▼)만 남습니다(키보드 증감은 유지).</summary>
    property ShowSpinButtons: Boolean read FShowSpinButtons write SetShowSpinButtons default True;
    property Align;
    property Anchors;
    property Font;
    property EnterAction;
    property TabOrder;
    property TabStop default True;
    /// <summary>값이 사용자 입력으로 변경될 때 발생합니다.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>
    ///   달력을 닫을 때 한 번 발생합니다 — 날짜를 골랐든, Esc·바깥 클릭으로 닫았든(델파이 <c>OnCloseUp</c>).
    /// </summary>
    /// <remarks>날짜를 골라 닫으면 <c>OnChange</c> 가 먼저, 이 이벤트가 그 뒤에 옵니다. 달력은 이미 닫힌 뒤입니다.</remarks>
    property OnCloseUp: TNotifyEvent read FOnCloseUp write FOnCloseUp;
    /// <summary>달력을 펼치기 직전에 발생합니다(델파이 <c>OnDropDown</c>).</summary>
    property OnDropDown: TNotifyEvent read FOnDropDown write FOnDropDown;
  end;

resourcestring
  { UIA(화면 읽어주기)가 세그먼트를 알릴 때 쓰는 이름. }
  SDateTimePickerSegYear = '년';
  SDateTimePickerSegMonth = '월';
  SDateTimePickerSegDay = '일';
  SDateTimePickerSegHour = '시';
  SDateTimePickerSegMinute = '분';
  SDateTimePickerSegSecond = '초';

implementation

{$REGION 'uses'}
uses
  Vcl.Forms,          { UsesKeyEntry }
  System.Math,
  Vcl.ButtonRender,   { DrawDropChevronAt — 드롭다운 꺾쇠 공용 글리프 }
  Vcl.Style,          { PickFloat — 테두리 두께 해석(FrameInset) }
  Vcl.UIAutomation,   { UIA_ValueValuePropertyId }
  Vcl.MonthCalendar,
  Vcl.Glyphs,         { TGlyphs.DrawCheckBox — 체크 상자 공용 글리프 }
  Vcl.InputStyle,     { InputMarkedBorderColor — 오류·필수 테두리색(에디트·메모와 같은 규칙) }
  Vcl.Labels,         { TLabel.CaptionFor — 검증 문구의 항목 이름 }
  System.Lang;
{$ENDREGION}

type
  { SelectNext 는 protected 다 — 폼 이동을 우리가 대신하려면 이 통로가 필요하다.
    (같은 저장소의 Vcl.WinXCtrls·Vcl.TitleBarCtrls 도 같은 방식으로 부모 속성에 닿는다.) }
  TWinControlAccess = class(TWinControl);

const
  { FFocusedSeg 가 이 값이면 체크 상자에 서 있다 }
  CHECKBOX_STOP = -1;
  { TCheckBox 의 상자·글자 사이와 같은 크기 (96DPI) }
  CHECKBOX_SIZE_96 = 16;
  CHECKBOX_GAP_96 = 6;
  PART_CHECKBOX = 4;

{$REGION 'TDateTimePicker'}

function TDateTimePicker.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = clWindow);
end;

function TDateTimePicker.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

procedure TDateTimePicker.SetShowBorder(AValue: Boolean);
begin
  if FShowBorder <> AValue then
  begin
    FShowBorder := AValue;

    { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리. }
    Invalidate;
  end;
end;

procedure TDateTimePicker.SetShowSpinButtons(AValue: Boolean);
begin
  if FShowSpinButtons <> AValue then
  begin
    FShowSpinButtons := AValue;

    { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리. }
    Invalidate;
  end;
end;

procedure TDateTimePicker.SetShowCheckbox(AValue: Boolean);
begin
  if FShowCheckbox = AValue then
    Exit;

  FShowCheckbox := AValue;
  RebuildSegments;
  FFocusedSeg := FirstStop;
  FTypeBuf := '';
  Invalidate;
end;

procedure TDateTimePicker.SetDateMode(AValue: TDTDateMode);
begin
  if FDateMode = AValue then
    Exit;

  FDateMode := AValue;
  if IsDropdownOpen and not HasDropdown then
    FCalPopup.ClosePopup;
  Invalidate;
end;

function TDateTimePicker.GetChecked: Boolean;
begin
  Result := not FIsEmpty;
end;

procedure TDateTimePicker.SetChecked(AValue: Boolean);
begin
  if csLoading in ComponentState then
    FIsUncheckedInFile := not AValue;
  if AValue = Checked then
    Exit;

  if AValue then
    ApplyDateTime(FDateTime, False)
  else
    ClearValue(False, True);
end;

procedure TDateTimePicker.ToggleChecked;
begin
  if FReadOnly then
    Exit;

  if Checked then
    ClearValue(True, True)
  else
    ApplyDateTime(FDateTime, True);
end;

function TDateTimePicker.IsCheckedStored: Boolean;
begin
  Result := True;
end;

function TDateTimePicker.IsLocked: Boolean;
begin
  Result := FShowCheckbox and FIsEmpty;
end;

function TDateTimePicker.CanEditFields: Boolean;
begin
  Result := not FReadOnly and not IsLocked;
end;

function TDateTimePicker.HasDropdown: Boolean;
begin
  Result := (FKind <> dtkTime) and (FDateMode = dmComboBox);
end;

function TDateTimePicker.HasSpin: Boolean;
begin
  Result := FShowSpinButtons or (FKind <> dtkTime) and (FDateMode = dmUpDown);
end;

function TDateTimePicker.ButtonCount: Integer;
begin
  Result := Ord(HasSpin) + Ord(HasDropdown);
end;

function TDateTimePicker.FirstStop: Integer;
begin
  Result := if FShowCheckbox then CHECKBOX_STOP else FirstEditableSeg;
end;

function TDateTimePicker.LastStop: Integer;
begin
  Result := if IsLocked then CHECKBOX_STOP else LastEditableSeg;
end;

function TDateTimePicker.CheckBoxRect: TRect;
begin
  if not FShowCheckbox then
    Exit(TRect.Empty);

  var LSize := MulDiv(CHECKBOX_SIZE_96, CurrentPPI, 96);
  var LLeft := ControlPadding(DensityToSize(ResolvedDensity), CurrentPPI);
  var LTop := (Height - LSize) div 2;
  Result := Rect(LLeft, LTop, LLeft + LSize, LTop + LSize);
end;

constructor TDateTimePicker.Create(AOwner: TComponent);
begin
  inherited;

  FSegments    := TList<TDtSegment>.Create;
  FCalColors   := TMonthCalColors.Create(Self);
  FWeekOptions := TCalendarWeekOptions.Create(Self);
  FKind        := dtkDate;
  FFormat      := '';
  FMinDate     := 0;
  FMaxDate     := 0;
  FPageStep    := 10;
  FTabMovesSegments := True;
  FFocusedSeg  := -1;
  FReadOnly    := False;
  FShowBorder  := True;
  FShowSpinButtons := True;
  FTypeBuf     := '';
  FCalPopup    := nil;

  { 스핀 버튼 연속 눌림 — 스크롤바 화살표·Vcl.Samples.Spin 과 같은 리피터를 재사용한다. }
  FRepeater    := TScrollRepeater.Create(Self);
  FRepeater.OnRepeat := DoSpinRepeat;
  TabStop      := True;
  Width        := 160;
  Height       := ControlHeightFor(csMedium, ControlPPI);   // TCustomEdit 기본 높이와 동일하게(다른 에디터와 높이 일치)
  FDateTime    := System.SysUtils.Now;
  RebuildSegments;
  FFocusedSeg := FirstEditableSeg;
end;

destructor TDateTimePicker.Destroy;
begin
  { 타이머가 도는 중에 컨트롤이 사라지면 콜백이 죽은 객체를 건드린다 — 가장 먼저 멈춘다. }
  FreeAndNil(FRepeater);

  { ToggleDropdown 모달 루프 도중 호스트 폼이 닫혀 본체가 파괴되면 스택의 생존 플래그를 끈다 —
    루프 복귀 후 finally 가 이미 해제된 Self 필드(FCalPopup)를 만지지 않도록. }
  if FAliveFlag <> nil then
  begin
    FAliveFlag^ := False;
  end;

  if Assigned(FCalPopup) then
  begin
    FCalPopup.ClosePopup;
  end;

  FreeAndNil(FSegments);
  FreeAndNil(FWeekOptions);
  FreeAndNil(FCalColors);
  inherited;
end;

procedure TDateTimePicker.SetCalColors(AValue: TMonthCalColors);
begin
  FCalColors.Assign(AValue);
end;

procedure TDateTimePicker.SetWeekOptions(AValue: TCalendarWeekOptions);
begin
  { 주의: 대입이 아니라 Assign — 참조를 바꾸면 남의 묶음을 해제하게 된다. }
  FWeekOptions.Assign(AValue);
end;

// ── 내부 헬퍼 ──────────────────────────────────────────────────────────────

function TDateTimePicker.DefaultFormat: string;
begin
  case FKind of
    dtkDate:
    begin
      Result := 'yyyy-MM-dd';
    end;
    dtkTime:
    begin
      Result := 'HH:mm';
    end;
    dtkDateTime:
    begin
      Result := 'yyyy-MM-dd HH:mm';
    end;
  else
    begin
      Result := 'yyyy-MM-dd';
    end;
  end;
end;

function TDateTimePicker.EffectiveFormat: string;
begin
  if FFormat <> '' then
  begin
    Result := FFormat;
  end
  else
  begin
    Result := DefaultFormat;
  end;
end;

procedure TDateTimePicker.RebuildSegments;
var
  LY:  Word;
  LMo: Word;
  LD:  Word;
  LH:  Word;
  LMi: Word;
  LS:  Word;
  LMs: Word;
begin
  FSegments.Clear;

  var LFmt := EffectiveFormat;
  System.DateUtils.DecodeDateTime(FDateTime, LY, LMo, LD, LH, LMi, LS, LMs);

  var I := 1;
  while I <= Length(LFmt) do
  begin
    var LCh := LFmt[I];

    // 같은 문자 연속 길이 측정
    var LRun := 1;
    while (I + LRun <= Length(LFmt)) and (LFmt[I + LRun] = LCh) do
    begin
      Inc(LRun);
    end;

    var LSeg: TDtSegment;
    LSeg.Width := LRun;
    LSeg.Min   := 0;
    LSeg.Max   := 0;

    case LCh of
      'y':
      begin
        LSeg.Kind  := skYear;
        LSeg.Min   := 1;
        LSeg.Max   := 9999;
        LSeg.Width := System.Math.Max(LRun, 4);
        LSeg.Text  := System.SysUtils.Format('%.4d', [LY]);
      end;
      'M':
      begin
        LSeg.Kind  := skMonth;
        LSeg.Min   := 1;
        LSeg.Max   := 12;
        LSeg.Width := 2;
        LSeg.Text  := System.SysUtils.Format('%.2d', [LMo]);
      end;
      'd':
      begin
        LSeg.Kind  := skDay;
        LSeg.Min   := 1;
        LSeg.Max   := 31;
        LSeg.Width := 2;
        LSeg.Text  := System.SysUtils.Format('%.2d', [LD]);
      end;
      'H':
      begin
        LSeg.Kind  := skHour;
        LSeg.Min   := 0;
        LSeg.Max   := 23;
        LSeg.Width := 2;
        LSeg.Text  := System.SysUtils.Format('%.2d', [LH]);
      end;
      'm':
      begin
        LSeg.Kind  := skMinute;
        LSeg.Min   := 0;
        LSeg.Max   := 59;
        LSeg.Width := 2;
        LSeg.Text  := System.SysUtils.Format('%.2d', [LMi]);
      end;
      's':
      begin
        LSeg.Kind  := skSecond;
        LSeg.Min   := 0;
        LSeg.Max   := 59;
        LSeg.Width := 2;
        LSeg.Text  := System.SysUtils.Format('%.2d', [LS]);
      end;
    else
      begin
        LSeg.Kind  := skLiteral;
        LSeg.Text  := Copy(LFmt, I, LRun);
      end;
    end;

    { 값이 없으면 숫자 자리를 줄표로 보인다 — 폭은 그대로라 배치가 흔들리지 않는다. }
    if FIsEmpty and not (FShowCheckbox and FShowsLastValue) and (LSeg.Kind <> skLiteral) then
    begin
      LSeg.Text := StringOfChar('-', Length(LSeg.Text));
    end;

    FSegments.Add(LSeg);
    Inc(I, LRun);
  end;
end;

procedure TDateTimePicker.Clear;
begin
  DropTyped;
  ClearValue(False);
  KeepEdit;
end;

procedure TDateTimePicker.ClearTo(AStart: TDateTime);
begin
  DropTyped;
  FDateTime := ClampDateTime(AStart);
  ClearValue(False);
  KeepEdit;
end;

procedure TDateTimePicker.ClearValue(AUser, AShowsLastValue: Boolean);
begin
  if FIsEmpty and (FShowsLastValue = AShowsLastValue) then
  begin
    Exit;
  end;

  var LWasChecked := Checked;
  FIsEmpty := True;
  FShowsLastValue := AShowsLastValue;
  FTypeBuf := '';
  if FShowCheckbox then
  begin
    FFocusedSeg := CHECKBOX_STOP;
  end;

  ShowState(LWasChecked, AUser);
end;

{ 값이나 체크가 바뀐 뒤 — 칸을 다시 만들고 화면과 화면 읽기 프로그램, 필요하면 OnChange 에 알린다. }
procedure TDateTimePicker.ShowState(AWasChecked, AUser: Boolean);
begin
  SetLeftUnread(False);
  RebuildSegments;

  { 주의: 키·휠·스핀이 전부 여기로 모인다 — 세터에 걸면 사용자 입력을 놓친다. }
  var LUIANew := UIAValue;
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LUIANew);
  FUIAValueLast := LUIANew;
  if FShowCheckbox and (AWasChecked <> Checked) then
  begin
    NotifyUIAProperty(UIA_ToggleToggleStatePropertyId, Ord(if AWasChecked then utOn else utOff), Ord(UIAToggleState));
  end;

  Invalidate;

  if AUser then
  begin
    DoChange;
  end;
end;

function TDateTimePicker.FirstEditableSeg: Integer;
begin
  Result := -1;
  for var I := 0 to FSegments.Count - 1 do
  begin
    if FSegments[I].Kind <> skLiteral then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TDateTimePicker.LastEditableSeg: Integer;
begin
  Result := -1;
  for var I := FSegments.Count - 1 downto 0 do
  begin
    if FSegments[I].Kind <> skLiteral then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TDateTimePicker.NextEditableSeg(AFromIdx: Integer): Integer;
begin
  // 다음 편집 가능 세그먼트. 없으면 현재 인덱스 유지
  Result := AFromIdx;
  if IsLocked then
  begin
    Exit;
  end;

  for var I := AFromIdx + 1 to FSegments.Count - 1 do
  begin
    if FSegments[I].Kind <> skLiteral then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TDateTimePicker.PrevEditableSeg(AFromIdx: Integer): Integer;
begin
  // 이전 편집 가능 세그먼트. 없으면 체크 상자, 그것도 없으면 현재 인덱스 유지
  Result := if FShowCheckbox then CHECKBOX_STOP else AFromIdx;
  for var I := AFromIdx - 1 downto 0 do
  begin
    if FSegments[I].Kind <> skLiteral then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TDateTimePicker.ButtonWidth: Integer;
begin
  { TSpinEdit.SpinButtonWidth 와 <b>같은 산식</b>을 쓴다 — 두 컨트롤을 폼에 나란히 놓았을 때
    인라인 버튼 폭이 어긋나지 않아야 한다. 고정 폭(20px)이면 흔한 높이 26 에서 SpinEdit(16)
    보다 4px 넓어 보인다. 하한·상한의 근거는 Vcl.Controls 의 상수 주석 참조. }
  Result := EnsureRange(Height div 2,
    MulDiv(SPIN_BUTTON_MIN_W, CurrentPPI, 96),
    MulDiv(SPIN_BUTTON_MAX_W, CurrentPPI, 96));
end;

function TDateTimePicker.FrameInset: Integer;
begin
  if not FShowBorder then
  begin
    Result := 0;

    Exit;
  end;

  { 구분선이 외곽 테두리 선을 가로지르지 않도록 들여 놓을 두께.
    TCustomEdit.FrameInset 과 같은 규칙 — 스타일이 지정한 테두리 두께를 따르므로
    두꺼운 테두리 스타일이나 고DPI 에서도 침범하지 않는다. }
  Result := Ceil(PickFloat(ResolvedStyle(ssNormal).BorderWidth, 1.0));
end;

function TDateTimePicker.ButtonsRect: TRect;
begin
  Result := Rect(Width - ButtonCount * ButtonWidth, 0, Width, Height);
end;

function TDateTimePicker.ButtonsHitRect: TRect;
begin
  { 그리기 영역은 그대로 두고 판정만 왼쪽으로 넓힌다. 버튼은 오른쪽 정렬이므로
    왼쪽 변만 밀면 된다. 주의: 두 요구를 동시에 만족시킨다.
      ① 그려진 버튼보다 좁아지지 않는다 — Result 는 항상 ButtonsRect 이상(Left 는
        ButtonsRect.Left 를 넘어가지 않는다).
      ② 그려진 세그먼트 텍스트를 덮지 않는다 — SegmentRect 가 쓰는 것과 같은 측정 수단
        (MeasureTextWidth)으로 텍스트 오른쪽 끝을 구해 그 지점까지만 넓힌다.
    버튼 개수는 ButtonsRect 와 같은 기준(ButtonCount)으로 센다. }
  Result := ButtonsRect;

  var LCount := ButtonCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LWant := System.Math.Max(Result.Width, HitMin(CurrentPPI) * LCount);

  // 세그먼트 텍스트의 실제 오른쪽 끝(SegmentRect 와 동일한 누적 측정)
  var LTextRight := FieldRect.Left;
  for var I := 0 to FSegments.Count - 1 do
  begin
    Inc(LTextRight, MeasureTextWidth(FSegments[I].Text));
  end;

  if LTextRight > FieldRect.Left then
  begin
    // 측정 성공 — 텍스트 오른쪽 끝을 넘지 않는 선에서만 왼쪽으로 넓히되, 그려진 버튼보다
    // 좁아지지는 않는다(Result.Left 는 ButtonsRect.Left 를 넘어가지 않음).
    Result.Left := System.Math.Min(Result.Left,
      System.Math.Max(Result.Right - LWant, LTextRight));
  end
  else
  begin
    // 측정 불가(D2D 핸들 미초기화 등) — 기존 Width div 2 클램프를 유지하되 하한을 건다.
    LWant := System.Math.Max(Result.Width, System.Math.Min(LWant, Width div 2));
    Result.Left := Result.Right - LWant;
  end;
end;

function TDateTimePicker.FieldRect: TRect;
var
  LPadX: Integer;
begin
  // 좌우 여백은 밀도를 따른다(ControlPadding 은 이미 device px 를 반환하므로 다시 스케일하지 않는다).
  LPadX  := ControlPadding(DensityToSize(ResolvedDensity), CurrentPPI);
  Result := Rect(LPadX, 0, ButtonsRect.Left - LPadX, Height);
  if FShowCheckbox then
  begin
    Inc(Result.Left, MulDiv(CHECKBOX_SIZE_96 + CHECKBOX_GAP_96, CurrentPPI, 96));
  end;
end;

function TDateTimePicker.SegmentRect(AIdx: Integer): TRect;
var
  LFR: TRect;
  LX:  Integer;
begin
  if (AIdx < 0) or (AIdx >= FSegments.Count) then
  begin
    Result := TRect.Empty;
    Exit;
  end;

  LFR := FieldRect;
  LX  := LFR.Left;

  // 앞쪽 세그먼트들의 텍스트 너비 누적
  for var I := 0 to AIdx - 1 do
  begin
    Inc(LX, MeasureTextWidth(FSegments[I].Text));
  end;

  var LW := MeasureTextWidth(FSegments[AIdx].Text);
  Result := Rect(LX, LFR.Top, LX + LW, LFR.Bottom);
end;

function TDateTimePicker.ClampDateTime(AValue: TDateTime): TDateTime;
var
  LDate: TDate;
  LTime: TTime;
begin
  Result := AValue;
  LDate  := System.DateUtils.DateOf(AValue);
  LTime  := System.DateUtils.TimeOf(AValue);

  if (FMinDate > 0) and (LDate < FMinDate) then
  begin
    Result := FMinDate + LTime;
  end;

  if (FMaxDate > 0) and (LDate > FMaxDate) then
  begin
    Result := FMaxDate + LTime;
  end;
end;

{ 범위를 좁히면 지금 날짜도 그 안으로 온다. 비운 칸은 빈 채로, 폼을 읽는 동안은 파일의 날짜를 둔다 }
procedure TDateTimePicker.KeepInRange;
begin
  if not (csLoading in ComponentState) and Checked and (ClampDateTime(FDateTime) <> FDateTime) then
    ApplyDateTime(FDateTime, False);
end;

procedure TDateTimePicker.SetMinDate(AValue: TDate);
begin
  FMinDate := AValue;
  KeepInRange;
end;

procedure TDateTimePicker.SetMaxDate(AValue: TDate);
begin
  FMaxDate := AValue;
  KeepInRange;
end;

function TDateTimePicker.MsgSetDateTime(Value: TSystemTime): Boolean;
begin
  Result := True;
end;

procedure TDateTimePicker.ApplyDateTime(AValue: TDateTime; AUser: Boolean);
begin
  var LSystemTime: TSystemTime;
  DateTimeToSystemTime(ClampDateTime(AValue), LSystemTime);
  if not MsgSetDateTime(LSystemTime) then
  begin
    Exit;
  end;

  var LWasChecked := Checked;
  FDateTime := ClampDateTime(AValue);
  if not (FIsUncheckedInFile and (csLoading in ComponentState)) then
  begin
    FIsEmpty := False;
    FShowsLastValue := False;
  end;

  ShowState(LWasChecked, AUser);
end;

procedure TDateTimePicker.ApplyDensity(ADensity: TDensity);
begin
  inherited;

  var LSize := DensityToSize(ADensity);
  Height := ControlHeightFor(LSize, ControlPPI);

  { 주의: 현재 크기가 라이브러리가 정한 값과 다르면 개발자가 손댄 것이다. 비켜준다. }
  if Font.Size <> BaseFontSize then
  begin
    Exit;
  end;

  { compact 는 caption(12px=9pt), 나머지는 body(14px=10pt). 되돌릴 수도 있어야 하므로
    normal/relaxed 에서도 대입한다 — 기준값을 같이 갱신하므로 불변식은 유지된다. }
  var LScale := tsBody;
  if LSize = csSmall then
  begin
    LScale := tsCaption;
  end;

  { 토큰은 px, VCL Font.Size 는 pt. 96DPI 기준으로 환산한다(DPI 스케일은 VCL 몫). }
  { 주의: 줌만 곱한다 — pt→px 는 캔버스가 PPI 로 하므로 DPI 를 여기서 또 곱하면 두 배다.
    이 곱을 빠뜨리면 ApplyDensity 가 줌으로 커진 글꼴을 <b>원래 크기로 되돌린다</b>. }
  var LPt := Round(MulDiv(TypeScaleSize(LScale, 96), 72, 96) * ZoomFactor);
  if Font.Size <> LPt then
  begin
    GiveFontSize(LPt);
    AdoptFontSizeAsDefault;
  end;
end;

procedure TDateTimePicker.DoChange;
begin
  Change;
end;

procedure TDateTimePicker.Change;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

function TDateTimePicker.IsDropdownOpen: Boolean;
begin
  { FCalPopup 은 ToggleDropdown 의 모달 루프 안에서만 유효하다. }
  Result := Assigned(FCalPopup);
end;

procedure TDateTimePicker.DoCalendarSelect(Sender: TObject);
begin
  // 달력에서 날짜를 선택했을 때 호출됨. 기존 시간 성분을 유지한 채 날짜만 교체
  var LCal := Sender as TMonthCalendar;
  var LNew := System.DateUtils.EncodeDateTime(
    System.DateUtils.YearOf(LCal.Date),
    System.DateUtils.MonthOf(LCal.Date),
    System.DateUtils.DayOf(LCal.Date),
    System.DateUtils.HourOf(FDateTime),
    System.DateUtils.MinuteOf(FDateTime),
    System.DateUtils.SecondOf(FDateTime),
    0);

  { 읽기 전용이면 달력은 보기만 한다 }
  if not FReadOnly then
  begin
    ApplyDateTime(LNew, True);   // 사용자 변경 → OnChange. 체크 상자가 꺼져 있었으면 켜진다
  end;

  // 팝업 루프 종료 요청 — FCalPopup 은 ToggleDropdown의 finally 에서 해제
  if Assigned(FCalPopup) then
  begin
    FCalPopup.ClosePopup;
  end;
end;

// ── 세그먼트 값 읽기/쓰기 ─────────────────────────────────────────────────

function TDateTimePicker.SegValue(AIdx: Integer): Word;
var
  LY:  Word;
  LMo: Word;
  LD:  Word;
  LH:  Word;
  LMi: Word;
  LS:  Word;
  LMs: Word;
begin
  if (AIdx < 0) or (AIdx >= FSegments.Count) then
  begin
    Result := 0;
    Exit;
  end;

  System.DateUtils.DecodeDateTime(FDateTime, LY, LMo, LD, LH, LMi, LS, LMs);
  case FSegments[AIdx].Kind of
    skYear:
    begin
      Result := LY;
    end;
    skMonth:
    begin
      Result := LMo;
    end;
    skDay:
    begin
      Result := LD;
    end;
    skHour:
    begin
      Result := LH;
    end;
    skMinute:
    begin
      Result := LMi;
    end;
    skSecond:
    begin
      Result := LS;
    end;
  else
    begin
      Result := 0;
    end;
  end;
end;

procedure TDateTimePicker.SetSegValue(AIdx: Integer; AValue: Word);
var
  LY:  Word;
  LMo: Word;
  LD:  Word;
  LH:  Word;
  LMi: Word;
  LS:  Word;
  LMs: Word;
begin
  if (AIdx < 0) or (AIdx >= FSegments.Count) then
  begin
    Exit;
  end;

  System.DateUtils.DecodeDateTime(FDateTime, LY, LMo, LD, LH, LMi, LS, LMs);

  case FSegments[AIdx].Kind of
    skYear:
    begin
      LY := AValue;
    end;
    skMonth:
    begin
      LMo := AValue;
    end;
    skDay:
    begin
      LD := AValue;
    end;
    skHour:
    begin
      LH := AValue;
    end;
    skMinute:
    begin
      LMi := AValue;
    end;
    skSecond:
    begin
      LS := AValue;
    end;
  end;

  // 월/연 변경 시 해당 월의 최대 일수로 일 클램프
  var LMaxDay := System.DateUtils.DaysInAMonth(LY, LMo);
  if LD > LMaxDay then
  begin
    LD := LMaxDay;
  end;

  ApplyDateTime(System.DateUtils.EncodeDateTime(LY, LMo, LD, LH, LMi, LS, LMs), True);
end;

// ── 증감 ─────────────────────────────────────────────────────────────────

procedure TDateTimePicker.StepSegment(ADelta: Integer);
begin
  if not CanEditFields then
  begin
    Exit;
  end;

  if FFocusedSeg < 0 then
  begin
    Exit;
  end;

  var LSeg := FSegments[FFocusedSeg];
  if LSeg.Kind = skLiteral then
  begin
    Exit;
  end;

  var LV := Integer(SegValue(FFocusedSeg)) + ADelta;

  // year 는 wrap 없이 1..9999 클램프, 나머지는 경계에서 wrap
  if LSeg.Kind = skYear then
  begin
    LV := System.Math.EnsureRange(LV, LSeg.Min, LSeg.Max);
  end
  else
  begin
    if LV > LSeg.Max then
    begin
      LV := LSeg.Min;
    end;

    if LV < LSeg.Min then
    begin
      LV := LSeg.Max;
    end;
  end;

  SetSegValue(FFocusedSeg, Word(LV));
end;

procedure TDateTimePicker.SetDroppedDown(AValue: Boolean);
begin
  if AValue = IsDropdownOpen then
  begin
    Exit;
  end;

  if AValue then
  begin
    PostMessage(Handle, CM_SCUIA_EXPAND, 1, 0);
  end
  else
  begin
    FCalPopup.ClosePopup;
  end;
end;

procedure TDateTimePicker.ToggleDropdown;
begin
  // dtkTime 과 dmUpDown 은 달력 없음
  if not HasDropdown then
  begin
    Exit;
  end;

  FinishTyping;

  { 재진입 가드: 팝업이 이미 열려(ShowAt 모달 루프 진행 중) 있으면 중첩 오픈을 막는다.
    중첩되면 단독 생존 플래그(FAliveFlag)가 최심 프레임만 커버해 바깥 finally 가 파괴된 Self 를
    만지는 UAF 가 생긴다. 닫기는 ESC/외부클릭/날짜선택의 팝업 비활성화 경로로 처리되므로
    여기서 Exit 해도 정상 토글 동작은 유지된다. }
  if Assigned(FCalPopup) then
  begin
    Exit;
  end;

  if Assigned(FOnDropDown) then
  begin
    FOnDropDown(Self);
  end;

  { 달력이 닫힌 뒤(팝업·달력을 다 푼 뒤)에 OnCloseUp 을 부른다 — 그 사이 Self 가 풀렸으면 부르지 않는다 }
  var LClosedAlive := False;

  var LCal := TMonthCalendar.Create(nil);
  try
    LCal.Width    := MulDiv(240, CurrentPPI, 96);
    { 그리드 220 + 하단 "오늘" 스트립. 스트립 높이를 빼먹으면 마지막 주가 눌린다. }
    LCal.Height   := MulDiv(220 + CAL_TODAY_H_96, CurrentPPI, 96);
    LCal.Date     := System.DateUtils.DateOf(FDateTime);
    LCal.MinDate  := FMinDate;
    LCal.MaxDate  := FMaxDate;
    LCal.WeekOptions := FWeekOptions;
    LCal.CalColors := FCalColors;
    LCal.OnDateSelect := DoCalendarSelect;

    // 팝업 생성 — CreatePopup이 Parent/Align 을 설정해 LCal 을 호스팅함.
    // 지역 참조도 함께 보유 — 모달 루프 도중 Self 가 파괴돼도 팝업(Owner=nil)을 해제할 수 있도록.
    var LPopup := TPopupControl.CreatePopup(LCal);
    FCalPopup := LPopup;

    { ShowAt 은 자체 메시지 루프를 돈다. 그 도중 호스트 폼이 닫히면 본체(Self)가 파괴될 수
      있으므로 스택 지역 생존 플래그로 감지한다. 파괴되면 Self 필드(FCalPopup)는 이미 해제됐으니
      만지지 않는다. LPopup(Owner=nil)은 지역 참조이므로 항상 해제해 누수를 막는다.
      재진입 대비 이전 플래그 저장/복원. }
    var LPrevFlag := FAliveFlag;
    var LAlive := True;
    FAliveFlag := @LAlive;
    try
      var LPt := ClientToScreen(Point(0, Height));
      LPopup.AnchorHeight := Height;
      LPopup.Opener := Self;   { 이 컨트롤의 창 안에 띄운다 }
      { 달력에서 날을 옮겨 두고 Tab 으로 떠나면 그 날이다 — Enter 와 같게 }
      var LShown := LCal.Date;
      LPopup.OnTake :=
        procedure
        begin
          if not SameDate(LCal.Date, LShown) then
          begin
            DoCalendarSelect(LCal);
          end;

          FLeavingCalendar := True;
        end;
      LPopup.ShowAt(LPt.X, LPt.Y);   // ESC/외부클릭/날짜선택 때까지 블록
    finally
      // 팝업 해제 전 콘텐츠를 분리 — D2D 핸들 해제 순서 안전 보장(Vcl.ColorButton 패턴)
      LCal.Parent := nil;

      if LAlive then
      begin
        FAliveFlag := LPrevFlag;
        FCalPopup := nil;
        LClosedAlive := True;
      end;

      LPopup.Free;
    end;
  finally
    LCal.Free;
  end;

  if LClosedAlive and Assigned(FOnCloseUp) then
  begin
    FOnCloseUp(Self);
  end;
end;

// ── 숫자 직접 입력 ────────────────────────────────────────────────────────

function TDateTimePicker.IsTypedValue(AValue, ADigits: Integer): Boolean;
begin
  var LSeg := FSegments[FFocusedSeg];
  if (LSeg.Kind = skYear) and (ADigits < LSeg.Width) then
  begin
    Exit(False);
  end;

  var LMax := LSeg.Max;
  if LSeg.Kind = skDay then
  begin
    LMax := System.DateUtils.DaysInAMonth(System.DateUtils.YearOf(FDateTime), System.DateUtils.MonthOf(FDateTime));
  end;

  Result := (AValue >= LSeg.Min) and (AValue <= LMax);
end;

function TDateTimePicker.SegOf(AKind: TDtSegmentKind): Integer;
begin
  for var I := 0 to FSegments.Count - 1 do
  begin
    if FSegments[I].Kind = AKind then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TDateTimePicker.TakesShortDate: Boolean;
begin
  Result := (FFocusedSeg >= 0) and (FFocusedSeg < FSegments.Count) and (FFocusedSeg = FirstEditableSeg) and
    (FSegments[FFocusedSeg].Kind = skYear) and (FSegments[FFocusedSeg].Width = 4) and
    (SegOf(skMonth) >= 0) and (SegOf(skDay) >= 0) and UsesKeyEntry(Self);
end;

function TDateTimePicker.DateToStepFrom: TDate;
begin
  Result := if FIsEmpty then System.SysUtils.Date else System.DateUtils.DateOf(FDateTime);
end;

function TDateTimePicker.ApplyShort(AYear, AMonth, ADay, ANextSeg: Integer): Boolean;
begin
  DropTyped;

  var LDate: TDateTime;
  Result := System.SysUtils.TryEncodeDate(AYear, AMonth, ADay, LDate);
  if not Result then
  begin
    MessageBeep(MB_ICONWARNING);

    Exit;
  end;

  if FIsEmpty or (System.DateUtils.DateOf(FDateTime) <> LDate) then
  begin
    ApplyDateTime(LDate + System.DateUtils.TimeOf(FDateTime), True);
    { 범위(MinDate·MaxDate) 때문에 다른 날이 되었으면 친 대로가 아니다 }
    Result := System.DateUtils.DateOf(FDateTime) = LDate;
  end;

  FFocusedSeg := ANextSeg;
  Invalidate;
end;

function TDateTimePicker.TakeFourDigits: Boolean;
const
  { 그 뒤의 해는 치다 만 여섯 자리 날짜로 본다 }
  LAST_YEAR = 2100;
  { 두 자리 연도가 이만큼 앞까지면 2000년대, 더 앞이면 1900년대(생년월일)다 }
  YEARS_AHEAD = 20;
begin
  var LHigh := System.SysUtils.StrToInt(Copy(FTypeBuf, 1, 2));
  var LLow := System.SysUtils.StrToInt(Copy(FTypeBuf, 3, 2));

  { 0315 — 13세기까지의 해를 치는 일은 없으니 3월 15일이다 }
  if LHigh <= 12 then
  begin
    if ApplyShort(System.DateUtils.YearOf(DateToStepFrom), LHigh, LLow, SegOf(skDay)) and FAutoTab and
      (NextEditableSeg(FFocusedSeg) = FFocusedSeg) then
    begin
      LeaveFull;
    end;

    Exit(True);
  end;

  { 2603.. — 26년 3월. 이어서 날을 친다 }
  Result := (LHigh * 100 + LLow > LAST_YEAR) and (LLow >= 1) and (LLow <= 12);
  if Result then
  begin
    var LYear := 2000 + LHigh;
    if LYear > System.DateUtils.YearOf(System.SysUtils.Date) + YEARS_AHEAD then
    begin
      Dec(LYear, 100);
    end;

    ApplyShort(LYear, LLow, System.Math.Min(System.DateUtils.DayOf(DateToStepFrom),
      System.DateUtils.DaysInAMonth(LYear, LLow)), SegOf(skDay));
  end;
end;

procedure TDateTimePicker.SetToday;
begin
  DropTyped;
  if FKind = dtkTime then
  begin
    ApplyDateTime(System.DateUtils.DateOf(FDateTime) + System.DateUtils.TimeOf(System.SysUtils.Now), True);

    Exit;
  end;

  ApplyDateTime(System.SysUtils.Date + System.DateUtils.TimeOf(FDateTime), True);
end;

procedure TDateTimePicker.KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc);
begin
  if (FKind <> dtkTime) and (FDateMode = dmComboBox) and CanEditFields then
  begin
    AAdd(VK_F4, SLangDef('fieldkey.calendar', '달력'));
  end;
end;

procedure TDateTimePicker.DropTyped;
begin
  if FTypeBuf <> '' then
  begin
    FTypeBuf := '';
    Invalidate;
  end;
end;

function TDateTimePicker.FinishTyping: Boolean;
begin
  Result := True;
  if FTypeBuf = '' then
  begin
    Exit;
  end;

  var LDigits := Length(FTypeBuf);
  var LTyped := System.SysUtils.StrToInt(FTypeBuf);

  { 5 — 보이는 달의 5일 }
  if (LDigits <= 2) and not (csDestroying in ComponentState) and CanEditFields and TakesShortDate then
  begin
    var LFrom := DateToStepFrom;

    Exit(ApplyShort(System.DateUtils.YearOf(LFrom), System.DateUtils.MonthOf(LFrom), LTyped, SegOf(skDay)));
  end;

  DropTyped;

  if (csDestroying in ComponentState) or not CanEditFields or (FFocusedSeg < 0) or
    (FFocusedSeg >= FSegments.Count) or (FSegments[FFocusedSeg].Kind = skLiteral) then
  begin
    Exit;
  end;

  if not IsTypedValue(LTyped, LDigits) then
  begin
    MessageBeep(MB_ICONWARNING);
    Exit(False);
  end;

  { 이미 그 값이면 바뀐 것이 없다 — 알리지 않는다 }
  var LSeg := FFocusedSeg;
  if FIsEmpty or (SegValue(LSeg) <> LTyped) then
  begin
    SetSegValue(LSeg, Word(LTyped));
    Result := SegValue(LSeg) = LTyped;
  end;
end;

function TDateTimePicker.LeaveByKey: Boolean;
begin
  if Assigned(FCalPopup) then
  begin
    FCalPopup.LeaveByKey;
  end;

  Result := inherited LeaveByKey and not FRefusedNow;
end;

procedure TDateTimePicker.KeyUp(var Key: Word; Shift: TShiftState);
begin
  FRefusedNow := False;
  inherited;
end;

procedure TDateTimePicker.KeepEdit;
begin
  FBeforeDateTime := FDateTime;
  FBeforeEmpty := FIsEmpty;
  FBeforeShowsLastValue := FShowsLastValue;
end;

function TDateTimePicker.UndoEdit: Boolean;
begin
  Result := FTypeBuf <> '';
  DropTyped;
  var LMoved := FFocusedSeg <> CHECKBOX_STOP;

  if (FDateTime = FBeforeDateTime) and (FIsEmpty = FBeforeEmpty) and (FShowsLastValue = FBeforeShowsLastValue) then
  begin
    Exit;
  end;

  Result := True;
  if FBeforeEmpty then
  begin
    FDateTime := FBeforeDateTime;
    ClearValue(True, FBeforeShowsLastValue);
  end
  else
  begin
    ApplyDateTime(FBeforeDateTime, True);
  end;

  { 되돌린 칸은 처음부터 다시 친다 — 마지막 조각에 서 있으면 연도가 날짜로 들어간다 }
  if LMoved then
  begin
    FFocusedSeg := FirstEditableSeg;
    Invalidate;
  end;
end;

function TDateTimePicker.InputUnread(out AReason: string): Boolean;
begin
  Result := CanEditFields and (not FinishTyping or FLeftUnread);
  { 이제 말한다. 다른 칸에 있으면 돌아올 때 지운다(DoEnter) }
  if Focused then
  begin
    SetLeftUnread(False);
  end;

  AReason := if Result then UnreadReason else '';
end;

function TDateTimePicker.UnreadReason: string;
begin
  Result := if FKind = dtkTime then SLangDef('input.time', '시각이 맞지 않습니다. 다시 입력하십시오.')
    else SLangDef('input.date', '날짜가 맞지 않습니다. 다시 입력하십시오.');
end;

function TDateTimePicker.ShownError: string;
begin
  Result := if (FErrorText = '') and FLeftUnread then UnreadReason else FErrorText;
end;

procedure TDateTimePicker.SetLeftUnread(AValue: Boolean);
begin
  if FLeftUnread = AValue then
  begin
    Exit;
  end;

  FLeftUnread := AValue;
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 칸을 떠난 뒤에도 앞의 날짜로 돌아간 것을 알 수 있게 테두리와 힌트로 보인다 }
  ApplyErrorHint(Self, ShownError, FSavedHint);
  Invalidate;
end;

function TDateTimePicker.FinishEdit: Boolean;
begin
  Result := FinishTyping and inherited FinishEdit;
end;

procedure TDateTimePicker.TypingDigit;
begin
end;

procedure TDateTimePicker.TypeDigit(ACh: Char);
begin
  if FFocusedSeg < 0 then
  begin
    Exit;
  end;

  var LSeg := FSegments[FFocusedSeg];
  if LSeg.Kind = skLiteral then
  begin
    Exit;
  end;

  TypingDigit;
  SetLeftUnread(False);
  FTypeBuf := FTypeBuf + ACh;
  var LN   := System.SysUtils.StrToInt(FTypeBuf);

  // 확정 조건: 다음 자릿수 입력 시 Max 초과 OR 자릿수 꽉 참
  var LNeedCommit := (LN * 10 > LSeg.Max) or (Length(FTypeBuf) >= LSeg.Width);

  if LNeedCommit and (Length(FTypeBuf) = 4) and TakesShortDate and TakeFourDigits then
  begin
    Exit;
  end;

  if LNeedCommit then
  begin
    { 주의: 없는 값(13월, 2월 30일)을 가까운 값으로 바꾸지 않는다 — 잘못 친 날짜가 멀쩡한 다른 날짜로 남는다.
      그 칸에 머물러 다시 치게 한다. }
    if not IsTypedValue(LN, Length(FTypeBuf)) then
    begin
      DropTyped;
      MessageBeep(MB_ICONWARNING);

      Exit;
    end;

    FTypeBuf := '';
    SetSegValue(FFocusedSeg, Word(LN));

    // 다음 편집 가능 세그먼트로 이동
    var LNext := NextEditableSeg(FFocusedSeg);
    if LNext <> FFocusedSeg then
    begin
      FFocusedSeg := LNext;
      Invalidate;
    end
    else
    if FAutoTab then
    begin
      LeaveFull;
    end;
  end
  else
  begin
    // 아직 확정 전 — 입력 중인 값을 세그먼트에 시각적으로 반영
    Invalidate;
  end;
end;

// ── Getter / Setter ────────────────────────────────────────────────────────

function TDateTimePicker.GetDate: TDate;
begin
  Result := System.DateUtils.DateOf(FDateTime);
end;

function TDateTimePicker.GetTime: TTime;
begin
  Result := System.DateUtils.TimeOf(FDateTime);
end;

procedure TDateTimePicker.SetDate(AValue: TDate);
begin
  FDateTimeAssigned := True;
  DropTyped;
  ApplyDateTime(System.DateUtils.DateOf(AValue) + System.DateUtils.TimeOf(FDateTime), False);
end;

procedure TDateTimePicker.SetTime(AValue: TTime);
begin
  FDateTimeAssigned := True;
  DropTyped;
  ApplyDateTime(System.DateUtils.DateOf(FDateTime) + System.DateUtils.TimeOf(AValue), False);
end;

procedure TDateTimePicker.SetDateTime(AValue: TDateTime);
begin
  FDateTimeAssigned := True;
  { 치던 숫자는 앞 날짜에 대고 친 것이다 }
  if AValue <> FDateTime then
  begin
    DropTyped;
  end;

  ApplyDateTime(AValue, False);
  KeepEdit;
end;

function TDateTimePicker.IsDateTimeStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, not FDateTimeAssigned);
end;

procedure TDateTimePicker.SetKind(AValue: TDtKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    RebuildSegments;
    FFocusedSeg := FirstStop;
    Invalidate;
  end;
end;

procedure TDateTimePicker.SetFormat(const AValue: string);
begin
  if FFormat <> AValue then
  begin
    FFormat := AValue;
    RebuildSegments;
    FFocusedSeg := FirstStop;
    Invalidate;
  end;
end;

// ── 포커스 + 윈도우 스타일 ──────────────────────────────────────────────────

procedure TDateTimePicker.CreateParams(var AParams: TCreateParams);
begin
  inherited;

  // Tab 키로 포커스를 받을 수 있도록 WS_TABSTOP 추가
  AParams.Style := AParams.Style or WS_TABSTOP;
end;

function TDateTimePicker.WantKeyDlgCode: Word;
begin
  // 화살표 키와 문자 키를 이 컨트롤이 직접 받음 — 폼 포커스 네비게이션에 뺏기지 않도록
  Result := DLGC_WANTARROWS or DLGC_WANTCHARS;

  { 주의: Tab 을 받으려면 여기서 요청해야 한다. 받는 순간 <b>폼 이동은 우리 책임</b>이 되므로,
    KeyDown 이 끝 칸에서 Parent.SelectNext 로 반드시 내보낸다. }
  if FTabMovesSegments then
  begin
    Result := Result or DLGC_WANTTAB;
  end;
end;

procedure TDateTimePicker.DoEnter;
begin
  { 보이는 날짜를 보고 있다 }
  SetLeftUnread(False);

  { 달력에서 돌아온 것은 새로 온 것이 아니다 }
  if not IsDropdownOpen then
  begin
    KeepEdit;
  end;

  inherited;

  { 어느 칸부터 시작할지 — <b>들어온 방향</b>을 따른다.
    앞으로(Tab) 들어오면 첫 칸, 뒤로(Shift+Tab) 들어오면 마지막 칸.
    주의: 진입 시 칸을 정하지 않으면 <b>나갈 때의 칸이 그대로 남는다</b>. Tab 으로
      나가면 마지막 칸에서 나가므로, 다시 앞으로 들어와도 마지막 칸에 서 있게 된다.
    주의: VCL 은 진입 방향을 알려 주지 않아 Shift 키 상태를 직접 본다. 마우스로 들어온
      경우에도 값이 정해지지만, 곧이어 MouseDown 이 누른 칸으로 덮어쓴다
      (SetFocus 가 칸 판정보다 먼저라 순서가 어긋나지 않는다). }
  if GetKeyState(VK_SHIFT) < 0 then
  begin
    FFocusedSeg := LastStop;
  end
  else
  begin
    FFocusedSeg := FirstStop;
  end;

  FTypeBuf := '';

  // 포커스 진입 시 세그먼트 하이라이트 표시
  Invalidate;
end;

procedure TDateTimePicker.DoExit;
begin
  { OnExit 가 읽는 날짜에 친 숫자가 들어 있도록 먼저. 값이 되지 않은 숫자는 화면에서 사라지므로 적어 둔다 }
  SetLeftUnread((not FinishTyping or FLeftUnread) and CanEditFields);
  FRefusedNow := False;

  inherited;

  // 포커스 해제 시 하이라이트 제거
  Invalidate;
end;

// ── 키보드 처리 ────────────────────────────────────────────────────────────

procedure TDateTimePicker.KeyDown(var Key: Word; Shift: TShiftState);
begin
  FRefusedNow := False;
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { Alt+F4 는 폼을 닫는 키다. 치던 숫자가 날짜가 되지 않아도 }
  if (Key = VK_F4) and (ssAlt in Shift) then
  begin
    Exit;
  end;

  var LLeaving := FLeavingCalendar;
  FLeavingCalendar := False;

  { 달력이 제 창으로 떴는데 활성화를 받지 못하면(다른 앱이 앞에 있음) 키가 여기로 온다 }
  if (Key = VK_TAB) and IsDropdownOpen then
  begin
    LeaveByKey;
    LLeaving := True;
  end;

  { 숫자 말고 이 컨트롤이 쓰는 키는 치던 숫자부터 확정한다. 값이 되지 않으면(두 자리 연도, 0월) 그 칸에 머문다 —
    되돌아온 앞의 값을 보고 다시 치거나, 한 번 더 눌러 지나간다. }
  if (Key in [VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_HOME, VK_END, VK_F4, VK_RETURN]) or
    ((Key = VK_TAB) and FTabMovesSegments) or ((Key = VK_SPACE) and FShowCheckbox) then
  begin
    if not FinishTyping then
    begin
      { 폼의 OnKeyPress 가 같은 Enter 로 다음 칸으로 보내려 한다 — 이 키로는 떠나지 않는다(LeaveByKey) }
      FRefusedNow := True;
      SetLeftUnread(FLeftUnread or (Key = VK_RETURN));
      Key := 0;

      Exit;
    end;
  end;

  { Tab 은 칸 사이 이동으로도 쓴다 — 날짜를 이어서 칠 때 손이 왼쪽 화살표까지 가지 않아도
    된다. 주의: 단 <b>끝 칸에서는 반드시 폼으로 내보내야</b> 한다. DLGC_WANTTAB 을 켜는 순간
    VCL 의 기본 Tab 처리가 오지 않으므로, 여기서 삼키면 이 컨트롤에 영영 갇힌다. }
  if (Key = VK_TAB) and FTabMovesSegments then
  begin
    { 아래 if/else 가 <b>두 갈래 모두에서</b> 대입한다 — 초기값은 죽은 값이다(H2077). }
    var LTarget: Integer;
    if ssShift in Shift then
    begin
      LTarget := PrevEditableSeg(FFocusedSeg);
    end
    else
    begin
      LTarget := NextEditableSeg(FFocusedSeg);
    end;

    if (LTarget <> FFocusedSeg) and not LLeaving then
    begin
      FFocusedSeg := LTarget;
      Invalidate;
    end
    else
    if Parent <> nil then
    begin
      { 더 갈 칸이 없다 — VCL 이 했을 일을 대신한다. }
      TWinControlAccess(Parent).SelectNext(Self, not (ssShift in Shift), True);
    end;

    Key := 0;

    Exit;
  end;

  if (Key = VK_SPACE) and FShowCheckbox and (Shift = []) then
  begin
    ToggleChecked;
    Key := 0;

    Exit;
  end;

  { Ctrl+; 오늘 — 엑셀의 키. 입력기가 한글이어도 된다 }
  if (Key = VK_OEM_1) and (Shift * [ssShift, ssCtrl, ssAlt] = [ssCtrl]) and CanEditFields and UsesKeyEntry(Self) then
  begin
    SetToday;
    Key := 0;

    Exit;
  end;

  // Delete — 값을 비운다(AllowEmpty 일 때만. 입력 중인 숫자가 있으면 그것부터 버린다). 체크 상자가 있으면 그것을 끈다.
  if (Key = VK_DELETE) and FAllowEmpty and CanEditFields and (FTypeBuf = '') then
  begin
    ClearValue(True, True);
    Key := 0;

    Exit;
  end;

  case Key of
    VK_LEFT:
    begin
      FFocusedSeg := PrevEditableSeg(FFocusedSeg);
      Invalidate;
      Key := 0;
    end;
    VK_RIGHT:
    begin
      FFocusedSeg := NextEditableSeg(FFocusedSeg);
      Invalidate;
      Key := 0;
    end;
    VK_UP:
    begin
      StepSegment(+1);
      Key := 0;
    end;
    VK_DOWN:
    begin
      if ssAlt in Shift then
      begin
        // Alt+아래: 드롭다운 달력 열기 (날짜 포함 종류에서만 동작)
        ToggleDropdown;
        Key := 0;
      end
      else
      begin
        StepSegment(-1);
        Key := 0;
      end;
    end;
    VK_F4:
    begin
      // F4: 드롭다운 달력 열기/닫기(날짜 포함 종류에서만)
      ToggleDropdown;
      Key := 0;
    end;
    VK_PRIOR:
    begin
      { 큰 폭 증가 — 화살표가 1 이면 이쪽은 PageStep(기본 10). 스핀·슬라이더·스테퍼가
        모두 화살표=작게 / PgUp·PgDn=크게 규칙을 쓰므로 여기도 맞춘다. }
      StepSegment(FPageStep);
      Key := 0;
    end;
    VK_NEXT:
    begin
      StepSegment(-FPageStep);
      Key := 0;
    end;
    VK_HOME:
    begin
      { 주의: 한계가 지정돼 있으면 <b>그 값으로</b> 간다(스핀의 Home/End 와 같은 뜻).
        지정되지 않았으면 갈 곳이 없으므로 첫 칸으로 포커스를 옮긴다. }
      if (FMinDate > 0) and CanEditFields then
      begin
        ApplyDateTime(FMinDate + System.DateUtils.TimeOf(FDateTime), True);
      end
      else
      begin
        FFocusedSeg := FirstStop;
      end;

      Invalidate;
      Key := 0;
    end;
    VK_END:
    begin
      if (FMaxDate > 0) and CanEditFields then
      begin
        ApplyDateTime(FMaxDate + System.DateUtils.TimeOf(FDateTime), True);
      end
      else
      begin
        FFocusedSeg := LastStop;
      end;

      Invalidate;
      Key := 0;
    end;
  end;
end;

function TDateTimePicker.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  if (not Focused) or (not CanEditFields) or (not Enabled) then
  begin
    Exit(inherited DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  FinishTyping;
  if AWheelDelta > 0 then
  begin
    StepSegment(1);
  end
  else
  begin
    StepSegment(-1);
  end;

  Result := True;
end;

procedure TDateTimePicker.KeyPress(var Key: Char);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if not CanEditFields then
  begin
    Exit;
  end;

  if (Key >= '0') and (Key <= '9') then
  begin
    TypeDigit(Key);
    Key := #0;

    Exit;
  end;

  if (FFocusedSeg = CHECKBOX_STOP) or not UsesKeyEntry(Self) then
  begin
    Exit;
  end;

  { 치던 숫자 뒤의 구분 글자 — 3-15, 3/15, 3.15 }
  if (FTypeBuf <> '') and CharInSet(Key, ['-', '/', '.']) then
  begin
    Key := #0;
    if TakesShortDate and (Length(FTypeBuf) <= 2) then
    begin
      var LFrom := DateToStepFrom;
      var LMonth := System.SysUtils.StrToInt(FTypeBuf);
      if (LMonth < 1) or (LMonth > 12) then
      begin
        DropTyped;
        MessageBeep(MB_ICONWARNING);

        Exit;
      end;

      ApplyShort(System.DateUtils.YearOf(LFrom), LMonth, System.Math.Min(System.DateUtils.DayOf(LFrom),
        System.DateUtils.DaysInAMonth(System.DateUtils.YearOf(LFrom), LMonth)), SegOf(skDay));
    end
    else
    if FinishTyping then
    begin
      FFocusedSeg := NextEditableSeg(FFocusedSeg);
      Invalidate;
    end;

    Exit;
  end;

  { + 다음 날, - 앞 날 }
  if CharInSet(Key, ['+', '-']) and (SegOf(skDay) >= 0) then
  begin
    var LStep := if Key = '+' then 1 else -1;
    Key := #0;
    if not FinishTyping then
    begin
      Exit;
    end;

    if FIsEmpty then
    begin
      SetToday;
    end
    else
    begin
      ApplyDateTime(System.DateUtils.IncDay(FDateTime, LStep), True);
    end;

    Exit;
  end;

  { 오늘 — 펼친 달력의 T 와 같다 }
  if CharInSet(Key, ['t', 'T']) then
  begin
    Key := #0;
    SetToday;
  end;
end;

// ── 마우스 처리 ────────────────────────────────────────────────────────────

function TDateTimePicker.ButtonPartAt(AX, AY: Integer): Integer;
begin
  Result := 0;

  if FShowCheckbox then
  begin
    { 상자는 작다 — 판정은 앞쪽 여백과 뒤쪽 틈까지, 높이 전체로 넓힌다. }
    if (AX >= 0) and (AX < FieldRect.Left) and (AY >= 0) and (AY < Height) then
    begin
      Exit(PART_CHECKBOX);
    end;
  end;

  var LBR := ButtonsHitRect;
  if (AX < LBR.Left) or (AX >= LBR.Right) then
  begin
    Exit;
  end;

  { 주의: 버튼 사이 경계는 <b>그려진</b> 폭(ButtonWidth)으로 잡는다.
    넓힌 판정 폭(ButtonsHitRect.Width)을 버튼 수로 균등 분할하면, 그 사각형은
    왼쪽으로만 넓어지므로 경계가 통째로 왼쪽으로 밀린다 — 그러면 <b>그려진 스핀 버튼을
    눌러도 드롭다운으로 판정</b>돼 달력 팝업이 뜬다.
    넓힌 몫은 맨 왼쪽 버튼에만 준다. }
  var LHasDrop := HasDropdown;
  if not (LHasDrop or HasSpin) then
  begin
    Exit;
  end;

  if LHasDrop then
  begin
    { 드롭다운은 항상 오른쪽 끝 버튼이다. 스핀이 없으면 넓힌 영역 전체가 드롭다운 몫. }
    var LDropLeft := LBR.Left;
    if HasSpin then
    begin
      LDropLeft := LBR.Right - ButtonWidth;
    end;

    if AX >= LDropLeft then
    begin
      Result := 3;
      Exit;
    end;
  end;

  if HasSpin then
  begin
    if AY < Height div 2 then
    begin
      Result := 1;
    end
    else
    begin
      Result := 2;
    end;
  end;
end;

procedure TDateTimePicker.SetHotPart(AValue: Integer);
begin
  if FHotPart = AValue then
  begin
    Exit;
  end;

  FHotPart := AValue;
  Invalidate;
end;

procedure TDateTimePicker.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  SetHotPart(ButtonPartAt(AX, AY));
end;

procedure TDateTimePicker.CMMouseEnter(var AMessage: TMessage);
begin
  inherited;

  if not FMouseInside then
  begin
    FMouseInside := True;
    Invalidate;
  end;
end;

procedure TDateTimePicker.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  SetHotPart(0);

  if FMouseInside then
  begin
    FMouseInside := False;
    Invalidate;
  end;
end;

procedure TDateTimePicker.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 버튼에서 손을 떼면 반복 종료. 커서가 버튼 밖에서 떼져도 반드시 멈춰야 하므로 좌표는 보지 않는다. }
  FRepeater.Stop;

  if FPressedPart <> 0 then
  begin
    FPressedPart := 0;
    Invalidate;
  end;

  inherited;
end;

procedure TDateTimePicker.DoSpinRepeat(ASender: TObject);
begin
  { 읽기 전용으로 바뀌었거나 체크가 꺼졌으면 반복을 멈춘다. }
  if not CanEditFields then
  begin
    FRepeater.Stop;
    Exit;
  end;

  StepSegment(FRepeatDir);
end;

procedure TDateTimePicker.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  // 클릭 시 포커스 획득
  if CanFocus then
  begin
    SetFocus;
  end;

  { ButtonPartAt 이 판정(hit) 사각형을 쓰므로, 여기서 별도로 사각형을 다시 계산하지 않고
    그 결과를 그대로 쓴다 — 두 곳이 각자 계산하면 판정 확대분이 어긋날 수 있다. }
  var LPart := ButtonPartAt(AX, AY);

  if LPart = PART_CHECKBOX then
  begin
    FinishTyping;
    FFocusedSeg := CHECKBOX_STOP;
    ToggleChecked;
    Invalidate;

    Exit;
  end;

  if LPart in [1, 2] then
  begin
    { 체크 상자에 서 있었으면 첫 칸을 올리고 내린다 }
    if CanEditFields and (FFocusedSeg < 0) then
    begin
      FFocusedSeg := FirstEditableSeg;
    end;

    { 상반부 = +1(↑), 하반부 = -1(↓). 누른 즉시 1회 반영하고 누르고 있는 동안 반복한다.
      주의: 스크롤바 화살표·Vcl.Samples.Spin 과 같은 TScrollRepeater 를 재사용해 조작감을 맞춘다. }
    FinishTyping;
    if LPart = 1 then
    begin
      FRepeatDir := +1;
      FPressedPart := 1;
    end
    else
    begin
      FRepeatDir := -1;
      FPressedPart := 2;
    end;

    Invalidate;   // 눌린 칸 배경 표시
    StepSegment(FRepeatDir);
    FRepeater.Start;

    Exit;
  end;

  if LPart = 3 then
  begin
    { 드롭다운은 ShowAt 이 자체 메시지 루프를 도는 블로킹 호출이라, 눌림 표시를 먼저
      그려 두지 않으면 팝업이 열려 있는 동안 버튼이 눌리지 않은 것처럼 보인다. }
    FPressedPart := 3;
    Invalidate;
    Update;
    try
      ToggleDropdown;
    finally
      FPressedPart := 0;
      Invalidate;
    end;

    Exit;
  end;

  if IsLocked then
  begin
    Exit;
  end;

  // 세그먼트 클릭 선택
  for var I := 0 to FSegments.Count - 1 do
  begin
    if FSegments[I].Kind = skLiteral then
    begin
      Continue;
    end;

    if SegmentRect(I).Contains(Point(AX, AY)) then
    begin
      if FFocusedSeg <> I then
      begin
        FinishTyping;
        FFocusedSeg := I;
        Invalidate;
      end;

      Break;
    end;
  end;
end;

// ── 레이아웃 + 렌더 ────────────────────────────────────────────────────────

procedure TDateTimePicker.Resize;
begin
  inherited;
  Invalidate;
end;

procedure TDateTimePicker.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  Invalidate;
end;

procedure TDateTimePicker.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // a flat look keeps its corners square, except where this picker's own style asks for round ones
  var LSquare := BeginStyledCorners(ResolvedStyle(ssNormal).Radius);
  try
    PaintPickerD2D(ACanvas);
  finally
    EndStyledCorners(LSquare);
  end;
end;

procedure TDateTimePicker.PaintPickerD2D(ACanvas: TD2DCanvas);
var
  LRadius:      Integer;
  LBW:          Integer;
  LBR:          TRect;
  LFR:          TRect;
  LBorderColor: TColor;
  LInset:       Integer;
  LSpinLeft:    Integer;
  LMidY:        Integer;
  LCX:          Integer;

  { 버튼 칸 하나의 호버·눌림 배경 — 부분(part) 스타일 'button'. 칠할 색이 없으면 아무것도
    하지 않는다. }
  procedure PaintButtonBg(APart: Integer; const ARect: TRect; ARadius: Integer;
    ACorners: TCornerFlags);
  begin
    var LPartState := ssNormal;
    if FPressedPart = APart then
    begin
      LPartState := ssPressed;
    end
    else
    if (FHotPart = APart) and (FPressedPart = 0) then
    begin
      LPartState := ssHover;
    end;

    if LPartState = ssNormal then
    begin
      Exit;
    end;

    var LDefault := Theme('button.hover');
    if LPartState = ssPressed then
    begin
      LDefault := Theme('button.pressed');
    end;

    var LColor: TColor;
    if ResolveStyleColor(ResolvedPartStyle('button', LPartState).Bg, LDefault, LColor) then
    begin
      D2D.FillRoundRectCorners(ARect, ARadius, ACorners, LColor);
    end;
  end;

begin
  { 상태 산정 — 비활성 > 포커스 > 호버 > 보통.
    주의: <b>호버를 빼면 시트의 <c>:hover</c> 규칙이 영영 안 걸린다</b>(콤보와 같다).
      <c>ResolvedStyle</c> 에 <c>ssHover</c> 가 들어갈 일이 없으면
      테두리 색이 <b>보통 상태 그대로</b>라 마우스를 올려도 아무 반응이 없다. }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if Focused then
  begin
    LState := ssFocus;
  end
  else
  if FMouseInside then
  begin
    LState := ssHover;
  end;

  var LStyle := ResolvedStyle(LState);

  LRadius := ControlRadius(LStyle.Radius, CurrentPPI);
  LBW     := ButtonWidth;
  LBR     := ButtonsRect;
  LFR     := FieldRect;

  // 1. 배경 채우기 — 둥근 모서리면 부모색으로 코너 삼각 메움 후 라운드 채우기
  var LBg: TColor;
  ResolveStyleColor(LStyle.Bg, if Enabled then Theme('bg.input') else Theme('bg.disabled'), LBg);
  if LRadius > 0 then
  begin
    D2D.FillRect(ClientRect, ParentBgColor);
    D2D.FillRoundRect(ClientRect, LRadius, LBg);
  end
  else
  begin
    D2D.FillRect(ClientRect, LBg);
  end;

  // 2. 테두리 — 포커스 여부에 따라 색 결정(상태 캐스케이드의 :focus 규칙이 이미 반영한다.
  // 여기 기본값은 그 규칙과 동일한 값으로, 시트가 없어도 회귀가 없게 하는 안전망이다)
  var LBorderDefault := Theme('input.border');
  if Focused then
  begin
    LBorderDefault := Theme('input.border.focus');
  end;
  ResolveStyleColor(LStyle.BorderColor, LBorderDefault, LBorderColor);

  { 오류 > 필수 > 상태색 — 색 자체를 바꾼다. 예전에는 오류를 네모로 덧그려서 둥근 모서리와 어긋났다. }
  LBorderColor := InputMarkedBorderColor(LBorderColor, Enabled, FRequired, ShownError <> '');

  if FShowBorder then
  begin
    if LRadius > 0 then
    begin
      D2D.DrawRoundRectOutline(ClientRect, LRadius, LBorderColor);
    end
    else
    begin
      D2D.DrawRect(ClientRect, LBorderColor);
    end;
  end;

  if FShowCheckbox then
  begin
    var LBox := CheckBoxRect;
    TGlyphs.DrawCheckBox(D2D, LBox, if Checked then cgsChecked else cgsUnchecked, FHotPart = PART_CHECKBOX, Enabled, CurrentPPI);
    if Checked and not Enabled then
    begin
      { 비활성 상자의 채움은 비활성 칸의 바탕과 같은 색이다 — 테두리가 없으면 표식만 떠 보인다 }
      D2D.DrawRoundRectOutline(LBox, MulDiv(3, CurrentPPI, 96), Theme('border'));
    end;

    if Focused and (FFocusedSeg = CHECKBOX_STOP) then
    begin
      LBox.Inflate(MulDiv(2, CurrentPPI, 96), MulDiv(2, CurrentPPI, 96));
      D2D.DrawRoundRectOutline(LBox, MulDiv(3, CurrentPPI, 96), Theme('input.border.focus'));
    end;
  end;

  // 3. 세그먼트 텍스트 렌더링
  D2D.PushClip(LFR);

  { 포커스 강조 배경/리터럴(구분자) 색 — 부분(part) 스타일. 편집 가능 세그먼트는 본체 Fg. }
  var LSelectionColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('selection', LState).Bg, Theme('input.border.focus'), LSelectionColor);
  var LLiteralColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('literal', LState).Fg,
    if Enabled then Theme('text.secondary') else Theme('text.disabled'), LLiteralColor);
  var LEditableColor: TColor;
  ResolveStyleColor(LStyle.Fg, if Enabled then Theme('input.fg') else Theme('text.disabled'), LEditableColor);
  if IsLocked then
  begin
    { 체크가 꺼졌다 — 글자만 비활성 색으로 }
    ResolveStyleColor(ResolvedStyle(ssDisabled).Fg, Theme('text.disabled'), LEditableColor);
    LLiteralColor := LEditableColor;
  end;

  var LX := LFR.Left;
  for var I := 0 to FSegments.Count - 1 do
  begin
    var LSeg := FSegments[I];
    var LW   := D2D.TextWidth(LSeg.Text);
    var LSegRect := Rect(LX, LFR.Top, LX + LW, LFR.Bottom);

    // 포커스된 편집 세그먼트 반투명 강조 배경 — 포커스가 있을 때만 표시
    if (I = FFocusedSeg) and (LSeg.Kind <> skLiteral) and Focused then
    begin
      D2D.FillRect(LSegRect, LSelectionColor, 0.25);
    end;

    // 텍스트 색: 리터럴(구분자)은 흐리게, 편집 가능 세그먼트는 일반 입력 색
    var LFgColor: TColor;
    if LSeg.Kind = skLiteral then
    begin
      LFgColor := LLiteralColor;
    end
    else
    begin
      LFgColor := LEditableColor;
    end;

    // 포커스된 세그먼트에 입력 중인 값이 있으면 버퍼 내용 표시
    var LText := LSeg.Text;
    if (I = FFocusedSeg) and (FTypeBuf <> '') and Focused then
    begin
      LText := FTypeBuf;
    end;

    D2D.DrawTextRect(LSegRect, LText, taLeftJustify, LFgColor, 1.0, 0, False);
    Inc(LX, LW);
  end;

  D2D.PopClip;

  { 4. 버튼 영역 구분선 + 스핀 화살표 + 드롭다운 화살표 — 부분(part) 스타일 'button'.

    화살표 규격(삼각형 밑변 8 / 높이 4, 96DPI)·중심 산정은 모두
    TSpinEdit.PaintOverlay 와 같다 — 두 컨트롤을 나란히 놓았을 때 달라 보이면 안 된다. }
  LInset    := FrameInset;
  LSpinLeft := LBR.Left;
  LMidY     := Height div 2;

  var LButtonPartStyle := ResolvedPartStyle('button', if Enabled then ssNormal else ssDisabled);
  var LButtonBorderColor: TColor;
  ResolveStyleColor(LButtonPartStyle.BorderColor, Theme('border'), LButtonBorderColor);
  var LButtonGlyphColor: TColor;
  ResolveStyleColor(LButtonPartStyle.Fg, if Enabled then Theme('text') else Theme('text.disabled'), LButtonGlyphColor);

  { 버튼의 오른쪽 경계 — 마지막 버튼은 컨트롤 가장자리라 테두리만큼 안쪽이 실제 영역이다.
    이걸 빼고 폭의 절반으로만 중심을 잡으면 화살표가 인셋의 절반만큼 오른쪽으로 치우친다
    (버튼 폭이 좁을수록 눈에 띈다 — SpinEdit 이 같은 이유로 보정한다). }
  var LDropLeft := LBR.Left;
  if HasSpin and HasDropdown then
  begin
    LDropLeft := LSpinLeft + LBW;
  end;

  { 호버/눌림 배경 — 글리프보다 먼저 깔아 화살표가 위에 얹히게 한다.
    주의: TSpinEdit·TButtonEdit 과 같은 캔버스 메서드(FillRoundRectCorners)를 쓴다. }
  var LRad := ControlRadius(LStyle.Radius, CurrentPPI);
  if HasSpin then
  begin
    var LSpinBgRight := LSpinLeft + LBW;
    var LTopCorner: TCornerFlags := [];
    var LBotCorner: TCornerFlags := [];
    if not HasDropdown then
    begin
      { 스핀이 마지막 버튼이면 컨트롤 오른쪽 모서리에 접한다 }
      LSpinBgRight := Width - LInset;
      LTopCorner := [cfTopRight];
      LBotCorner := [cfBottomRight];
    end;

    PaintButtonBg(1, Rect(LSpinLeft, LInset, LSpinBgRight, LMidY), LRad, LTopCorner);
    PaintButtonBg(2, Rect(LSpinLeft, LMidY, LSpinBgRight, Height - LInset), LRad, LBotCorner);
  end;

  if HasDropdown then
  begin
    PaintButtonBg(3, Rect(LDropLeft, LInset, Width - LInset, Height - LInset), LRad,
      [cfTopRight, cfBottomRight]);
  end;

  // 스피너(옵션) — 세로 구분선 + 공용 글리프(가로 구분선 + ▲▼)
  if HasSpin then
  begin
    { 스핀 오른쪽에 드롭다운이 있으면 그 구분선이 경계, 없으면 컨트롤 가장자리(인셋 적용) }
    var LSpinRight := LSpinLeft + LBW;
    if not HasDropdown then
    begin
      LSpinRight := Width - LInset;
    end;

    D2D.DrawVLine(LSpinLeft, LInset, Height - LInset, LButtonBorderColor);

    { 주의: 버튼 내부는 TSpinEdit 과 <b>같은 함수</b>를 거친다 — 손으로 삼각형을 찍으면
      한쪽만 손댔을 때 바로 어긋난다(실제로 그랬다). }
    D2D.DrawSpinButtons(Rect(LSpinLeft, LInset, LSpinRight, Height - LInset),
      LButtonGlyphColor, LButtonBorderColor, CurrentPPI);
  end;

  // 드롭다운 버튼 — 날짜가 포함된 종류(dtkDate, dtkDateTime)에만 표시(dmUpDown 이면 없다).
  // 스핀이 없으면 버튼 영역 맨 왼쪽에, 있으면 스핀 오른쪽에 배치.
  if HasDropdown then
  begin
    D2D.DrawVLine(LDropLeft, LInset, Height - LInset, LButtonBorderColor);

    { 드롭다운 표시 — 공용 꺾쇠 글리프. 스핀 ▲▼ 는 방향 표시라 삼각형이 맞지만,
      "펼침"을 뜻하는 이 표시는 다른 드롭다운 컨트롤과 같은 꺾쇠여야 한다. }
    LCX := (LDropLeft + (Width - LInset)) div 2;
    DrawDropChevronAt(D2D, LCX, LMidY, LButtonGlyphColor, CurrentPPI);
  end;
end;

procedure TDateTimePicker.SetRequired(AValue: Boolean);
begin
  if FRequired <> AValue then
  begin
    FRequired := AValue;
    Invalidate;
  end;
end;

procedure TDateTimePicker.SetErrorText(const AValue: string);
begin
  if FErrorText = AValue then
  begin
    Exit;
  end;

  FErrorText := AValue;
  ApplyErrorHint(Self, ShownError, FSavedHint);
  Invalidate;
end;

function TDateTimePicker.GetErrorText: string;
begin
  Result := ShownError;
end;

function TDateTimePicker.ValidateInput(out AError: string): Boolean;
begin
  AError := '';

  if FRequired and FIsEmpty then
  begin
    { 문구와 이름 붙이는 법은 TCustomEdit·TCustomMemo 와 같다 — 라벨 캡션, 없으면 컴포넌트 이름. }
    AError := SLangDef('input.required', '필수 입력 항목입니다.');

    var LName := TLabel.CaptionFor(Self);
    if LName = '' then
    begin
      LName := Name;
    end;

    if LName <> '' then
    begin
      AError := LName + ': ' + AError;
    end;
  end;

  if (AError = '') and Assigned(FOnValidate) then
  begin
    FOnValidate(Self, AError);
  end;

  Result := AError = '';
end;

{$ENDREGION}

{$REGION 'TDateTimePicker UIA'}

function TDateTimePicker.UIARole: TUIARole;
begin
  // 날짜 종류는 캘린더 드롭다운이 있어 콤보박스로, 시간 전용은 에디트로 노출.
  if HasDropdown then
  begin
    Result := urComboBox;
  end
  else
  begin
    Result := urEdit;
  end;
end;

function TDateTimePicker.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TDateTimePicker.UIAValue: string;
begin
  if FIsEmpty then
  begin
    Exit('');
  end;

  // 현재 값을 표시 포맷으로 문자열화.
  Result := System.SysUtils.FormatDateTime(EffectiveFormat, FDateTime);
end;

function TDateTimePicker.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
  // 날짜 종류에만 캘린더 드롭다운 → ExpandCollapse 패턴 추가.
  if HasDropdown then
  begin
    Include(Result, upExpandCollapse);
  end;

  if FShowCheckbox then
  begin
    Include(Result, upToggle);
  end;
end;

function TDateTimePicker.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TDateTimePicker.UIAInvoke;
begin
  // 루트는 Invoke 대상 아님(no-op).
end;

function TDateTimePicker.UIAToggleState: TUIAToggle;
begin
  Result := if FShowCheckbox and Checked then utOn else utOff;
end;

procedure TDateTimePicker.UIAToggle;
begin
  if FShowCheckbox and Enabled then
  begin
    ToggleChecked;
  end;
end;

function TDateTimePicker.UIAReadOnly: Boolean;
begin
  Result := not CanEditFields;
end;

procedure TDateTimePicker.UIASetValue(const AValue: string);
begin
  // 읽기 전용이거나 체크가 꺼져 있으면 변경 불가.
  if not CanEditFields then
  begin
    Exit;
  end;

  // UIAValue 가 EffectiveFormat(커스텀 FFormat 가능)으로 문자열화하므로, 파싱도 시스템
  // 로케일이 아니라 EffectiveFormat 기반 TFormatSettings 로 왕복 일관성을 맞춘다.
  var LFmt := EffectiveFormat;
  var LSettings := System.SysUtils.TFormatSettings.Create;
  var LDateTime: TDateTime;
  var LParsed: Boolean;

  case FKind of
    dtkDate:
    begin
      LSettings.ShortDateFormat := LFmt;
      LParsed := System.SysUtils.TryStrToDate(AValue, LDateTime, LSettings);
    end;
    dtkTime:
    begin
      LSettings.ShortTimeFormat := LFmt;
      LSettings.LongTimeFormat := LFmt;
      LParsed := System.SysUtils.TryStrToTime(AValue, LDateTime, LSettings);
    end;
  else
    begin
      // dtkDateTime — DefaultFormat/RebuildSegments 와 동일하게 "날짜부 + 공백 + 시간부"
      // 구성을 가정해 분리 파싱한다.
      var LSpacePos := Pos(' ', LFmt);
      if LSpacePos > 0 then
      begin
        LSettings.ShortDateFormat := Copy(LFmt, 1, LSpacePos - 1);
        LSettings.ShortTimeFormat := Copy(LFmt, LSpacePos + 1, MaxInt);
        LSettings.LongTimeFormat := LSettings.ShortTimeFormat;
      end
      else
      begin
        LSettings.ShortDateFormat := LFmt;
      end;

      LParsed := System.SysUtils.TryStrToDateTime(AValue, LDateTime, LSettings);
    end;
  end;

  // 파싱 성공 시에만 반영(실패는 조용히 무시 — 잘못된 입력). AUser=True 로 실제
  // 사용자 입력(달력 선택 등)과 동일하게 OnChange 를 발생시킨다.
  if LParsed then
  begin
    ApplyDateTime(LDateTime, True);
  end;
end;

function TDateTimePicker.UIAElements: TUIAElements;
const
  { 세그먼트 종류별 이름 — 화면에는 숫자만 보이므로 "무엇의 숫자인지"를 이름으로 준다.
    리터럴(구분자)은 요소로 내지 않는다. }
  CSegNames: array[TDtSegmentKind] of PResStringRec =
    (@SDateTimePickerSegYear, @SDateTimePickerSegMonth, @SDateTimePickerSegDay,
     @SDateTimePickerSegHour, @SDateTimePickerSegMinute, @SDateTimePickerSegSecond, nil);
begin
  Result := nil;
  if FSegments.Count = 0 then
  begin
    Exit;
  end;

  var LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FSegments.Count - 1 do
    begin
      var LSeg := FSegments[I];

      { 구분자('-', ':' 등)는 조작 대상이 아니다 — 요소로 내면 자동화가 훑을 때 잡음만 는다. }
      if LSeg.Kind = skLiteral then
      begin
        Continue;
      end;

      var LRect := SegmentRect(I);
      var LTopLeft := ClientToScreen(LRect.TopLeft);
      var LBotRight := ClientToScreen(LRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;          { FSegments 인덱스 — MouseDown 의 FFocusedSeg 와 같은 좌표계 }
      LElement.ParentId := -1;
      LElement.Role := urEdit;
      LElement.Name := SRes(CSegNames[LSeg.Kind]);
      LElement.Value := LSeg.Text;
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Level := 0;
      LElement.Selected := (I = FFocusedSeg);
      LElement.Enabled := Enabled and not IsLocked;
      LElement.Patterns := [upSelectionItem];
      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TDateTimePicker.UIAElementInvoke(const AId: Integer);
begin
  // 내부 항목 없음(no-op).
end;

procedure TDateTimePicker.UIAElementSelect(const AId: Integer);
begin
  { 주의: 세그먼트 클릭(MouseDown)과 같은 경로 — 포커스 칸을 옮기고 타이핑 버퍼를 비운다.
    버퍼를 안 비우면 이전 칸에서 치던 숫자가 새 칸에 이어 붙는다. }
  if not Enabled or IsLocked then
  begin
    Exit;
  end;

  if (AId < 0) or (AId >= FSegments.Count) then
  begin
    Exit;
  end;

  if FSegments[AId].Kind = skLiteral then
  begin
    Exit;
  end;

  if FFocusedSeg <> AId then
  begin
    FinishTyping;
    FFocusedSeg := AId;
    Invalidate;
  end;
end;

procedure TDateTimePicker.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 내부 항목 없음(no-op).
end;

function TDateTimePicker.UIASelected: Boolean;
begin
  // 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TDateTimePicker.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TDateTimePicker.UIAElementToggle(const AId: Integer);
begin
  // 내부 항목 없음(no-op).
end;

function TDateTimePicker.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값 반환.
  Result := Default(TUIARange);
end;

procedure TDateTimePicker.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TDateTimePicker.UIAExpanded: Boolean;
begin
  // 캘린더 팝업은 모달 루프 중에만 FCalPopup 이 유효 → 그 여부가 확장 상태.
  Result := Assigned(FCalPopup);
end;

procedure TDateTimePicker.UIAExpandSelf(const AExpand: Boolean);
begin
  // 시간 전용과 dmUpDown 은 드롭다운 없음.
  if not HasDropdown then
  begin
    Exit;
  end;

  // 주의: 블로킹 금지: ToggleDropdown → ShowAt 은 Vcl.PopupControl 의 자체 메시지 루프로 팝업이 닫힐 때까지
  // 반환하지 않는다. UIAExpandSelf 는 RunMain(TThread.Synchronize) 안에서 실행되므로 여기서 직접
  // 열면 UIA 스레드가 hang 된다. PostMessage 로 메인 스레드에 위임하고 즉시 반환한다.
  if not HandleAllocated then
  begin
    Exit;
  end;

  PostMessage(Handle, CM_SCUIA_EXPAND, WPARAM(Ord(AExpand)), 0);
end;

procedure TDateTimePicker.CMSCUIAExpand(var AMessage: TMessage);
begin
  // UIAExpandSelf 가 PostMessage 로 위임한 지연 오픈/클로즈 처리(메인 스레드에서 실행).
  // ToggleDropdown 의 모달 루프는 메인 스레드 소유이므로 UIA 스레드와 무관하다.
  if not HasDropdown then
  begin
    Exit;
  end;

  if AMessage.WParam <> 0 then
  begin
    // Expand: 이미 열려 있으면 no-op(중복 방지).
    if not Assigned(FCalPopup) then
    begin
      ToggleDropdown;
    end;
  end
  else
  begin
    // Collapse: 열려 있을 때만 닫는다.
    if Assigned(FCalPopup) then
    begin
      FCalPopup.ClosePopup;
    end;
  end;
end;

{$ENDREGION}

var
  DateTimePickerResStrings: array[0..5] of TResStringItem;

initialization
  DateTimePickerResStrings[0].Res := @SDateTimePickerSegYear; DateTimePickerResStrings[0].Name := 'SDateTimePickerSegYear';
  DateTimePickerResStrings[1].Res := @SDateTimePickerSegMonth; DateTimePickerResStrings[1].Name := 'SDateTimePickerSegMonth';
  DateTimePickerResStrings[2].Res := @SDateTimePickerSegDay; DateTimePickerResStrings[2].Name := 'SDateTimePickerSegDay';
  DateTimePickerResStrings[3].Res := @SDateTimePickerSegHour; DateTimePickerResStrings[3].Name := 'SDateTimePickerSegHour';
  DateTimePickerResStrings[4].Res := @SDateTimePickerSegMinute; DateTimePickerResStrings[4].Name := 'SDateTimePickerSegMinute';
  DateTimePickerResStrings[5].Res := @SDateTimePickerSegSecond; DateTimePickerResStrings[5].Name := 'SDateTimePickerSegSecond';
  RegisterLangStrings('Vcl.DateTimePicker', DateTimePickerResStrings);
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TDateTimePicker]);

finalization
  UnregisterLangStrings(DateTimePickerResStrings);

end.
