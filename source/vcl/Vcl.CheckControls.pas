/// <summary>
///   체크박스/라디오버튼/그룹박스/라디오그룹 — TRadioButtonGroup 이 TGroupBox 를 상속하며
///   TRadioButton 을 직접 관리하므로 네 클래스가 한 유닛을 공유한다.
/// </summary>
unit Vcl.CheckControls;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Messages,
  Vcl.ActnList,   { TCustomAction — ActionChange 재정의 }
  Vcl.WinControls,
  Vcl.Graphics,   { TFont/TColor — 헤더 글꼴·색 프로퍼티 }
  Vcl.StdCtrls,   { TCheckBoxState — .dfm 이 쓰는 cbUnchecked/cbChecked/cbGrayed 를 그대로 받기 위해 }
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Buttons,
  Vcl.GroupTitleRenderer,
  Vcl.Items,
  Vcl.UIAProvider,
  Vcl.UIAutomation;
{$ENDREGION}

type
  /// <summary>
  ///   테마 적용 체크박스. TCustomControl 기반 D2D 렌더링.
  /// </summary>
  TCustomCheckBox = class(TButtonControl, IAccessibleControl, IErrorState, IValidatable)
  private
    FAllowGrayed: Boolean;
    FAlignment: TLeftRight;
    FWordWrap: Boolean;
    FFocusBorder: TBorder;
    FLangKey: string;
    FState: TCheckBoxState;
    { Toggle 이 이번 누름의 OnClick 을 이미 냈는가 — DoClick 참조 }
    FIsClickTold: Boolean;
    { 검증 — Required 면 「동의」처럼 켜져 있어야 통과다. }
    FErrorText: string;
    FSavedHint: TSavedHint;
    FRequired: Boolean;
    FOnValidate: TValidateInputEvent;
  private
    { IErrorState · IValidatable 구현 — 인터페이스로만 불리므로 private 이면 된다. }
    procedure SetErrorText(const AValue: string);
    function  GetErrorText: string;
    function  ValidateInput(out AError: string): Boolean;
  private
    FOnChange: TNotifyEvent;
    FOnClick: TNotifyEvent;

    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure FocusBorderChanged(ASender: TObject);
    procedure SetAlignment(AValue: TLeftRight);
    procedure SetWordWrap(AValue: Boolean);
    function  GetChecked: Boolean;
    function  GetShowFocusRect: Boolean;
    procedure SetChecked(AValue: Boolean);
    procedure SetState(AValue: TCheckBoxState);
    procedure SetFocusBorder(const AValue: TBorder);
    procedure SetLangKey(const AValue: string);
    procedure SetShowFocusRect(AValue: Boolean);
  protected
    function  PaintsFormFontColor: Boolean; override;
    /// <summary>
    ///   다음 상태로 넘기고 <c>OnClick</c>(또는 액션)을 낸다. 델파이의 <c>Toggle</c> 이다.
    ///   마우스·스페이스·UIA 가 모두 이것을 부르고, 파생 클래스가 직접 불러도 된다.
    /// </summary>
    /// <remarks>
    ///   차례는 델파이와 같다: 해제 → (<see cref="AllowGrayed"/> 면 부분 선택) → 체크 → 해제.
    ///   재정의해 <c>inherited</c> 를 부르지 않으면 누름을 막고, 대신 <c>State</c> 를 바꾸면 그 누름의
    ///   <c>OnClick</c> 은 그대로 난다.
    /// </remarks>
    procedure Toggle; virtual;
    /// <summary>
    ///   <c>State</c> 가 실제로 바뀐 뒤 불린다 — 누름·코드·액션·필드 어느 쪽이 바꿨든. 기본은 아무 일도 하지 않는다.
    /// </summary>
    /// <returns>
    ///   이 변화의 <c>OnClick</c> 을 파생 클래스가 맡았으면 True — 누름이 다시 내지 않는다.
    ///   값이 바뀔 때마다 <c>OnClick</c> 을 내는 델파이식 체크박스를 만드는 자리다(lumi migrate 의 DelphiCheckBox).
    /// </returns>
    function  CheckedChanged: Boolean; virtual;
    /// <summary>연결된 액션의 <c>Checked</c> 를 이 체크박스로 옮깁니다.</summary>
    /// <param name="Sender">값을 공급하는 액션.</param>
    /// <param name="CheckDefaults">True 면 이미 값이 설정된 프로퍼티는 건드리지 않습니다.</param>
    /// <remarks>
    ///   캡션·활성·힌트·표시는 <c>TControl.ActionChange</c> 가 이미 처리한다.
    ///   체크 상태만 액션 링크가 모르므로 여기서 옮긴다.
    /// </remarks>
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    /// <summary>Windows 처럼 마우스를 <b>안에서 떼는</b> 때와 Space 의 KeyUp 에서 토글한다(끌어서 벗어나면 취소). Enter 는 토글하지 않는다.</summary>
    procedure DoClick; override;
    function  PressesOnEnter: Boolean; override;
    function  PaintsChosenColor: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
  public
    /// <summary>위·아래 화살표를 쓰지 않는다. <see cref="TControl.ArrowsLeave"/> 참조.</summary>
    function ArrowsLeave: Boolean; override;
    /// <summary>OnClick without changing the state, as Delphi's check box and radio button do (a press, which
    /// toggles, is the mouse's and the keyboard's).</summary>
    procedure Click; override;
    /// <summary>글자 기준선(위에서 px) — 플랫폼 디자이너가 글자 줄을 맞출 때 쓴다. 캡션은 세로 가운데 한 줄이다.</summary>
    function TextBaseline: Single; override;
    /// <summary>표시와 캡션이 한 줄에 다 보이는 폭.</summary>
    function PreferredWidth: Integer;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>언어가 바뀔 때 <c>LangKey</c> 로 캡션을 다시 읽습니다.</summary>
    procedure ApplyLanguage; override;

    // IAccessibleControl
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

  published
    /// <summary>바탕색. 정하지 않으면 비쳐 보이고 폼 파일에 적히지 않는다. <c>clDefault</c> 는 되돌린다.</summary>
    /// <remarks><c>Style</c>·CSS 와의 차례는 <see cref="TCustomControl.ChosenBackground"/> 에 있다.</remarks>
    property Color;
    /// <summary>
    ///   연결할 액션. 캡션·힌트·활성·표시를 액션에서 끌어오고, 클릭하면 액션을 실행합니다.
    /// </summary>
    property Action;
    /// <summary>
    ///   옆에 표시할 텍스트. <c>LangKey</c> 를 지정하면 언어 전환 때 덮어쓰입니다.
    /// </summary>
    property Caption;
    /// <summary>글자를 표식의 어느 쪽에 둘지. 기본 <c>taRightJustify</c>(글자가 오른쪽) — 델파이와 같다.</summary>
    property Alignment: TLeftRight read FAlignment write SetAlignment default taRightJustify;
    /// <summary>긴 글자를 여러 줄로 그릴지. 높이는 저절로 늘지 않는다 — <c>Height</c> 를 넉넉히 준다.</summary>
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
    /// <summary>
    ///   부분 선택(<c>cbGrayed</c>)을 허용할지. <c>True</c> 면 클릭이 3단으로 순환합니다.
    /// </summary>
    property AllowGrayed: Boolean read FAllowGrayed write FAllowGrayed default False;
    /// <summary>
    ///   <c>FocusBorder.Visible</c> 의 별칭 — 켜면 키보드 포커스가 왔을 때 캡션 둘레에 <b>가는 점선</b>이
    ///   그려진다(<c>TRadioButton.ShowFocusRect</c> 와 같다). 색·모양·굵기까지 바꾸려면
    ///   <see cref="FocusBorder"/> 를 쓴다.
    /// </summary>
    /// <remarks>주의: 기본 False 라 Tab 으로 체크박스에 왔을 때 아무 표시가 없다 — 키보드로 쓰는 폼은 켠다.</remarks>
    property ShowFocusRect: Boolean read GetShowFocusRect write SetShowFocusRect stored False;
    /// <summary>
    ///   체크 여부. <see cref="State"/> 가 <c>cbChecked</c> 인 것과 같습니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>부분 선택은 체크가 아니다</b> — <c>cbGrayed</c> 일 때 이 값은 <c>False</c> 다.
    ///   세 상태를 구분해야 하면 <see cref="State"/> 를 본다.
    /// </remarks>
    property Checked: Boolean read GetChecked write SetChecked default False;
    /// <summary>검증 실패 사유(<c>IErrorState</c>). 비어 있지 않으면 테두리가 오류색이 되고 힌트로 사유가 뜹니다.</summary>
    property ErrorText: string read FErrorText write SetErrorText;
    /// <summary>True 면 켜져 있어야 합니다 — 약관 동의처럼 확인이 필요한 항목. 저장 시점 검증에 걸립니다.</summary>
    property Required: Boolean read FRequired write FRequired default False;
    /// <summary>앱 규칙(<c>IValidatable</c>). <c>Required</c> 를 통과한 뒤 불리며 <c>AError</c> 를 채우면 실패입니다.</summary>
    property OnValidate: TValidateInputEvent read FOnValidate write FOnValidate;
    property Enabled;
    /// <summary>
    ///   세 갈래 상태 — 해제 / 체크 / 부분 선택.
    /// </summary>
    /// <remarks>
    ///   부분 선택은 "자식 일부만 체크"를 뜻하는 표시로, 가운데 가로 막대로 그려집니다.
    ///   사용자가 클릭으로 이 상태에 들어가려면 <see cref="AllowGrayed"/> 가 켜져 있어야 합니다.
    /// </remarks>
    property State: TCheckBoxState read FState write SetState default cbUnchecked;
    /// <summary>
    ///   포커스 표시 테두리(캡션 영역 외곽). <see cref="TBorder"/> 를 그대로 쓰므로
    ///   <b>보이기 여부·색·선 모양(11종)·굵기·모서리</b>를 모두 지정할 수 있다.
    ///   Color=clNone 이면 Theme('accent') 로 폴백한다.
    ///   주의: 새 렌더러를 만들지 않고 기존 TBorder + RenderBorderStyle 을 재사용한다 —
    ///   TCheckBox 와 TRadioButton 이 같은 규격을 갖게 하기 위해서다.
    /// </summary>
    /// <remarks>
    ///   기본값은 <c>Visible = True</c> — Tab 으로 왔을 때 화면이 바뀌어야 한다.
    ///   끄려면 <c>FocusBorder.Visible := False</c>.
    /// </remarks>
    property FocusBorder: TBorder read FFocusBorder write SetFocusBorder;
    /// <summary>
    ///   다국어 리소스 키. 지정하면 캡션을 <c>SLang(LangKey)</c> 로 채우고 언어가 바뀔 때
    ///   자동으로 다시 읽습니다.
    /// </summary>
    property LangKey: string read FLangKey write SetLangKey;
    /// <summary>
    ///   Checked 값 변경 시 발생 (프로그래밍/사용자 모두).
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>클릭했을 때 발생합니다. <c>OnChange</c> 보다 <b>뒤에</b> 옵니다.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
    /// <summary>주의: <b>기본이 True 다</b> — 체크박스는 <b>바탕 위에 얹히는 것</b>이지
    ///   바탕이 아니다. 조상의 기본값(False)을 그대로 두면 부모가 <c>Theme('bg')</c> 가 아닌
    ///   토큰으로 칠할 때마다 <b>체크박스 자리에만 색이 다른 네모</b>가 남는다.</summary>
    property Transparent default True;
    property TabOrder;
    property TabStop;
  end;

  [ComponentPlatforms(pfidWindows)]
  TCheckBox = class(TCustomCheckBox)
  end;

  /// <summary>
  ///   D2D 라디오버튼. 그룹 내 단일 선택.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TRadioButton = class(TButtonControl, IAccessibleControl)
  private
    FChecked: Boolean;
    FAlignment: TLeftRight;
    FWordWrap: Boolean;
    FFocusBorder: TBorder;
    FGroupIndex: Integer;
    FLangKey: string;
    { CheckedChanged 가 이번 누름의 OnClick 을 맡았는가 — DoClick 참조 }
    FIsClickTold: Boolean;
    FOnClick: TNotifyEvent;

    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure FocusBorderChanged(ASender: TObject);
    procedure SetAlignment(AValue: TLeftRight);
    procedure SetWordWrap(AValue: Boolean);
    function  GetShowFocusRect: Boolean;
    procedure SetChecked(AValue: Boolean);
    procedure SetFocusBorder(const AValue: TBorder);
    procedure SetLangKey(const AValue: string);
    procedure SetShowFocusRect(AValue: Boolean);
  protected
    function  PaintsFormFontColor: Boolean; override;
    /// <summary>
    ///   <c>Checked</c> 가 실제로 바뀐 뒤 불린다. 켜질 때는 같은 그룹의 다른 라디오가 이미 꺼져 있고, 함께 꺼지는
    ///   라디오에서도 각자 불린다. 기본은 아무 일도 하지 않는다.
    /// </summary>
    /// <returns>
    ///   이 변화의 <c>OnClick</c> 을 파생 클래스가 맡았으면 True — <see cref="TCustomCheckBox.CheckedChanged"/> 와 같다.
    /// </returns>
    function  CheckedChanged: Boolean; virtual;
    /// <summary>연결된 액션의 <c>Checked</c> 를 이 라디오버튼으로 옮깁니다.</summary>
    /// <param name="Sender">값을 공급하는 액션.</param>
    /// <param name="CheckDefaults">True 면 이미 값이 설정된 프로퍼티는 건드리지 않습니다.</param>
    /// <remarks>캡션·활성·힌트·표시는 <c>TControl.ActionChange</c> 가 이미 처리한다.</remarks>
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    /// <summary>Windows 처럼 마우스를 <b>안에서 떼는</b> 때와 Space 의 KeyUp 에서 토글한다(끌어서 벗어나면 취소). Enter 는 토글하지 않는다.</summary>
    procedure DoClick; override;
    function  PressesOnEnter: Boolean; override;
    function  PaintsChosenColor: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>방향키로 같은 그룹의 이웃 라디오로 옮기며 <b>곧바로 선택</b>한다(끝에서 순환, 비활성·숨김은 건너뜀) — Windows 라디오 그룹과 같다.</summary>
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function  WantKeyDlgCode: Word; override;
    procedure ThemeChanged; override;
  public
    /// <summary>OnClick without changing the state, as Delphi's check box and radio button do (a press, which
    /// toggles, is the mouse's and the keyboard's).</summary>
    procedure Click; override;
    /// <summary>글자 기준선(위에서 px) — 플랫폼 디자이너가 글자 줄을 맞출 때 쓴다. 캡션은 세로 가운데 한 줄이다.</summary>
    function TextBaseline: Single; override;
    /// <summary>표시와 캡션이 한 줄에 다 보이는 폭.</summary>
    function PreferredWidth: Integer;
    /// <summary>같은 부모, 같은 <c>GroupIndex</c> 의 라디오인가 — Enter 로 옮길 때 그룹을 한 칸으로 친다.</summary>
    function SharesStop(AOther: TControl): Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>언어가 바뀔 때 <c>LangKey</c> 로 캡션을 다시 읽습니다.</summary>
    procedure ApplyLanguage; override;

    // IAccessibleControl — UIA 라디오버튼(SelectionItem 항목 자체).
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

  published
    /// <summary>바탕색. 정하지 않으면 비쳐 보이고 폼 파일에 적히지 않는다. <c>clDefault</c> 는 되돌린다.</summary>
    /// <remarks><c>Style</c>·CSS 와의 차례는 <see cref="TCustomControl.ChosenBackground"/> 에 있다.</remarks>
    property Color;
    { 주의: GroupIndex 를 Checked 보다 <b>먼저</b> 선언한다.
      Checked 세터가 같은 GroupIndex 의 형제를 해제하므로, 그룹이 정해지기 전에 Checked 가
      스트리밍되면 엉뚱한 형제가 꺼진다(선언 순서 = .dfm 기록/읽기 순서). }
    /// <summary>
    ///   배타 선택 그룹 번호. 같은 <c>Parent</c> 안에서 같은 번호끼리 하나만 켜집니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>.dfm</c> 은 선언 순서대로 읽으므로 이 프로퍼티는 <see cref="Checked"/> <b>앞에</b>
    ///   선언돼야 합니다 — 그룹이 정해지기 전에 Checked 가 흐르면 엉뚱한 형제가 꺼집니다.
    /// </remarks>
    property GroupIndex: Integer read FGroupIndex write FGroupIndex default 0;
    /// <summary>
    ///   연결할 액션. 캡션·힌트·활성·표시를 액션에서 끌어오고, 클릭하면 액션을 실행합니다.
    /// </summary>
    property Action;
    /// <summary>
    ///   옆에 표시할 텍스트. <c>LangKey</c> 를 지정하면 언어 전환 때 덮어쓰입니다.
    /// </summary>
    property Caption;
    /// <summary>글자를 표식의 어느 쪽에 둘지. 기본 <c>taRightJustify</c>(글자가 오른쪽) — 델파이와 같다.</summary>
    property Alignment: TLeftRight read FAlignment write SetAlignment default taRightJustify;
    /// <summary>긴 글자를 여러 줄로 그릴지. 높이는 저절로 늘지 않는다 — <c>Height</c> 를 넉넉히 준다.</summary>
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
    /// <summary>
    ///   선택 상태. True 로 만들면 같은 <see cref="GroupIndex"/> 의 형제가 모두 꺼집니다.
    /// </summary>
    property Checked: Boolean read FChecked write SetChecked default False;
    property Enabled;
    /// <summary>
    ///   포커스 표시 테두리(캡션 영역 외곽). <see cref="TBorder"/> 를 그대로 쓰므로
    ///   <b>보이기 여부·색·선 모양(11종)·굵기·모서리</b>를 모두 지정할 수 있다.
    ///   Color=clNone 이면 Theme('accent') 로 폴백한다.
    ///   주의: 새 렌더러를 만들지 않고 기존 TBorder + RenderBorderStyle 을 재사용한다 —
    ///   TCheckBox 와 TRadioButton 이 같은 규격을 갖게 하기 위해서다.
    /// </summary>
    /// <remarks>
    ///   기본값은 <c>Visible = True</c> — Tab 으로 왔을 때 화면이 바뀌어야 한다.
    ///   끄려면 <c>FocusBorder.Visible := False</c>.
    /// </remarks>
    property FocusBorder: TBorder read FFocusBorder write SetFocusBorder;
    /// <summary>
    ///   다국어 리소스 키. 지정하면 캡션을 <c>SLang(LangKey)</c> 로 채우고 언어가 바뀔 때
    ///   자동으로 다시 읽습니다.
    /// </summary>
    property LangKey: string read FLangKey write SetLangKey;
    /// <summary>
    ///   [하위호환] <c>FocusBorder.Visible</c> 의 별칭. 이 이름을 쓰는 코드가 계속 컴파일되도록 둔다.
    ///   새 코드는 <see cref="FocusBorder"/> 를 쓴다(색·모양·굵기까지 지정 가능).
    /// </summary>
    property ShowFocusRect: Boolean read GetShowFocusRect write SetShowFocusRect stored False;

    /// <summary>클릭했을 때 발생합니다.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;

    // inherited
    /// <summary>주의: 기본이 True — 이유는 <see cref="TCheckBox.Transparent"/> 와 같다.</summary>
    property Transparent default True;
    property TabOrder;
    property TabStop;
  end;

  /// <summary>
  ///   D2D 그룹박스. 테두리 + 캡션.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  /// <summary>그룹 상자의 안쪽 여백 — 기본 10(96DPI 논리 px). 6 이하면 테두리에 붙어 보인다.</summary>
  TGroupBoxPadding = class(TPadding)
  protected
    class procedure InitDefaults(Margins: TMargins); override;
  published
    property Left default 10;
    property Top default 10;
    property Right default 10;
    property Bottom default 10;
  end;

  TCustomGroupBox = class(TCustomControl, IAccessibleControl)
  private
    FBorder: TBorder;
    FCaptionAlignment: TAlignment;
    FCaptionHeight: Integer;
    FContentPadding: TPadding;
    FHeaderColor: TColor;
    FHeaderFont: TFont;
    FHeaderHeight: Integer;
    FLangKey: string;
    FTitleStyle: TGroupTitleStyle;

    procedure BorderChanged(ASender: TObject);
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure RecalcCaptionHeight;
    procedure SetBorder(const AValue: TBorder);
    procedure HeaderFontChanged(ASender: TObject);
    procedure SetCaptionAlignment(AValue: TAlignment);
    procedure ContentPaddingChanged(ASender: TObject);
    procedure SetHeaderColor(AValue: TColor);
    procedure SetHeaderFont(AValue: TFont);
    function  IsHeaderFontStored: Boolean;
    procedure SetHeaderHeight(AValue: Integer);
    /// <summary>변별 여백을 현재 DPI 픽셀로 환산한다(−1 이면 균일값 All).</summary>
    /// <param name="AIndex">0=Left, 1=Top, 2=Right, 3=Bottom.</param>
    function  PaddingOf(AIndex: Integer): Integer;
    procedure SetContentPadding(const AValue: TPadding);
    procedure SetLangKey(const AValue: string);
    procedure SetTitleStyle(AValue: TGroupTitleStyle);
    /// <summary>현재 상태를 공통 렌더러 파라미터로 옮긴다(색은 호출측이 덮어쓴다).</summary>
    function  TitleParams: TGroupTitleParams;
  protected
    procedure MetricsChanged; override;
    procedure AdjustClientRect(var Rect: TRect); override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>주의: <b>자식이 둥근 모서리 바깥을 메울 때 묻는 색</b>입니다. <c>Paint</c> 와
    ///   같은 규칙(스타일 <c>Bg</c> → <c>Theme('bg')</c>)을 돌려줍니다.</summary>
    /// <remarks>주의: 기본 구현은 VCL <c>Color</c> 를 돌려주는데, 이 컨트롤은 <c>Color</c> 를
    ///   놔둔 채 <b>테마색을 칠한다</b> — 그래서 override 하지 않으면 그룹박스 안의
    ///   에디터·콤보가 모서리 삼각형을 <b>엉뚱한 색</b>으로 메워 <b>라운드가 각져 보인다</b>.
    ///   반지름은 그대로라 <c>FrameRadius</c> 를 재도 값이 같아 <b>실측으로는 잡히지 않는다</b>
    ///   — 목측으로만 드러난다(<c>TScrollBox</c> 도 같은 이유로 재정의한다).</remarks>
    function  PaintedBgColor: TColor; override;
    function  PaintsChosenColor: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>그룹 상자의 제자리는 <c>Caption</c> 이다.</summary>
    function SetDisplayText(const AValue: string): Boolean; override;

    /// <summary>언어가 바뀔 때 <c>LangKey</c> 로 캡션을 다시 읽습니다.</summary>
    procedure ApplyLanguage; override;

    // IAccessibleControl — UIA 그룹 컨테이너(캡션을 Name 으로 노출).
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

  published
    /// <summary>바탕색. 정하지 않으면 비쳐 보이고 폼 파일에 적히지 않는다. <c>clDefault</c> 는 되돌린다.</summary>
    /// <remarks><c>Style</c>·CSS 와의 차례는 <see cref="TCustomControl.ChosenBackground"/> 에 있다.</remarks>
    property Color;
    { CaptionHeight 는 읽기 전용이라 스트리밍 대상이 아니다 — 아래 public 에 남긴다. }
    /// <summary>
    ///   옆에 표시할 텍스트. <c>LangKey</c> 를 지정하면 언어 전환 때 덮어쓰입니다.
    /// </summary>
    property Caption;
    /// <summary>
    ///   자식 컨트롤 배치 영역의 안쪽 여백(96DPI 논리 px). <c>All</c> 기본 10 이 네 변에
    ///   적용되고(위쪽은 캡션 높이에 더해진다), 변별로 덮어쓰려면 그 변만 지정한다.
    ///   6 이하면 테두리에 자식이 붙어 보인다.
    /// </summary>
    property ContentPadding: TPadding read FContentPadding write SetContentPadding;
    /// <summary>제목 띠 높이(96DPI 논리 px). <b>0(기본)이면 글꼴에서 자동 계산</b>.</summary>
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default 0;
    /// <summary>제목 띠 배경색. <c>clNone</c>(기본)이면 테마를 따릅니다.</summary>
    property HeaderColor: TColor read FHeaderColor write SetHeaderColor default clNone;
    /// <summary>
    ///   제목 글꼴. 이름이 비어 있으면 컨트롤 <c>Font</c> 를 그대로 씁니다. 손대지 않은 값은 <c>.dfm</c> 에 쓰지 않습니다.
    /// </summary>
    property HeaderFont: TFont read FHeaderFont write SetHeaderFont stored IsHeaderFontStored;
  public
    /// <summary>
    ///   제목 줄이 차지하는 높이(px). 자식을 코드로 배치할 때 이 값만큼 아래에서 시작하십시오.
    /// </summary>
    property CaptionHeight: Integer read FCaptionHeight;
  published
    /// <summary>
    ///   다국어 리소스 키. 지정하면 캡션을 <c>SLang(LangKey)</c> 로 채우고 언어가 바뀔 때
    ///   자동으로 다시 읽습니다.
    /// </summary>
    property LangKey: string read FLangKey write SetLangKey;
    /// <summary>
    ///   캡션 가로 위치(왼쪽/가운데/오른쪽). 기본 taLeftJustify.
    /// </summary>
    property CaptionAlignment: TAlignment read FCaptionAlignment write SetCaptionAlignment default taLeftJustify;
    /// <summary>
    ///   제목 표시 방식. 기본 <c>gtsEmbedded</c>(캡션이 상단 테두리를 끊는 전통 그룹 상자)로
    ///   <b>기존 외형과 동일</b>하다. <c>gtsHeaderBar</c> 는 카드형 띠, <c>gtsPlain</c> 은
    ///   캡션만, <c>gtsNone</c> 은 캡션 없음. <c>gtsDivider</c> 는 <b>캡션 + 가는 선</b>이고 사각
    ///   테두리가 없다 — 입력칸처럼 제 테두리를 가진 자식을 묶을 때(선이 두 겹이 되지 않고, 여러
    ///   그룹을 세로로 쌓아도 자식의 열이 맞는다). 그때는 <c>ContentPadding</c> 을 0 으로 두는 것이
    ///   보통이다.
    ///   렌더는 <see cref="TGroupTitleRenderer"/> 가 담당하므로 TRadioButtonGroup 과 모양이 같다.
    /// </summary>
    property TitleStyle: TGroupTitleStyle read FTitleStyle write SetTitleStyle default gtsEmbedded;
    /// <summary>
    ///   테두리 서술자 — 표시 여부·모양(사각/둥근)·모서리 반지름·굵기·색·선 종류(실선/파선/점선/
    ///   이중선/홈/그림자 …). 다른 SC 컨트롤의 <c>Border</c> 와 같은 <see cref="TBorder"/> 다.
    ///   <c>TitleStyle = gtsNone</c> + <c>Border.Style = blsDashed</c> + <c>Border.Shape = bscRounded</c>
    ///   이면 제목 없는 둥근 점선 상자가 된다. <c>gtsEmbedded</c> 에서는 캡션이 윗선을 끊는 자리가
    ///   유지되고, <c>gtsDivider</c> 에서는 테두리를 그리지 않는다(<c>Visible</c> 과 무관).
    ///   색이 <c>clNone</c>(기본)이면 스타일시트·테마 <c>border</c> 를 따른다.
    /// </summary>
    property Border: TBorder read FBorder write SetBorder;
  end;

  TGroupBox = class(TCustomGroupBox)
  end;

  /// <summary>
  ///   라디오 그룹. <see cref="TGroupBox"/> 안에 실제 <see cref="TRadioButton"/> 자식
  ///   컨트롤을 만들어 배치·관리합니다. 항목은 아이콘을 가질 수 있는 컬렉션(<c>TItems</c>)이고,
  ///   선택 변경은 <c>OnChange</c> 로 알립니다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>Vcl.RadioGroup.pas</c> 의 <c>TRadioGroup</c> 과 혼동하지 말 것 — 그쪽은 자식 컨트롤
  ///   없이 D2D 로 항목을 직접 그리고 항목이 <c>TStrings</c>, 이벤트가 <c>OnClick</c> 이며
  ///   컴포넌트 팔레트에 등록된 쪽이다.
  ///   자식을 실제 컨트롤로 두어야 하거나 항목 아이콘이 필요하면 이 클래스를 쓴다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TRadioButtonGroup = class(TGroupBox, IAccessibleControl)
  private
    FButtons: TObjectList<TRadioButton>;
    FColumns: Integer;
    FItems: TItems;

    FOnChange: TNotifyEvent;

    procedure ArrangeButtons;
    procedure ButtonClick(Sender: TObject);
    procedure SetColumns(AValue: Integer);
    procedure SetItems(AValue: TItems);
    function  IsItemsStored: Boolean;
    function  GetItemIndex: Integer;
    procedure SetItemIndex(AValue: Integer);
    procedure UpdateButtons;
  protected
    { items came, went, moved or changed; ItemIndex is right already }
    procedure ItemsChanged(Sender: TObject; AItem: TCollectionItem); virtual;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // IAccessibleControl — UIA 그룹 컨테이너(자식 라디오는 각자 프로바이더로 노출).
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIASelectionKey: NativeInt; override;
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

  published
    { 주의: Items 를 ItemIndex 보다 <b>먼저</b> 선언한다. ItemIndex 는 항목 수로 클램프되므로
      항목이 채워지기 전에 흐르면 잘린다(알파벳 순이면 반대가 되어 틀린다).
      Items 는 TItems(TOwnedCollection)라 세터가 있어야 스트리밍된다. }
    /// <summary>선택 항목. 폼 디자이너의 컬렉션 편집기에서 편집합니다.</summary>
    /// <remarks>
    ///   주의: <c>.dfm</c> 은 선언 순서대로 읽으므로 이 프로퍼티는 <see cref="ItemIndex"/> <b>앞에</b>
    ///   선언돼야 합니다 — 항목이 채워지기 전에 인덱스가 흐르면 잘립니다.
    /// </remarks>
    property Items: TItems read FItems write SetItems stored IsItemsStored;
    /// <summary>컬럼 수(기본 1). 2 이상이면 항목을 가로로 나눠 배열합니다.</summary>
    property Columns: Integer read FColumns write SetColumns default 1;
    /// <summary>
    ///   선택된 항목 인덱스 (-1이면 선택 없음)
    /// </summary>
    property ItemIndex: Integer read GetItemIndex write SetItemIndex default -1;

    /// <summary>
    ///   선택이 바뀔 때 발생합니다. <see cref="ItemIndex"/> 는 이미 새 값입니다.
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows,
  Vcl.ButtonTypes,   { Vcl.Graphics 는 interface 절로 올라갔다(헤더 글꼴 프로퍼티) }
  Vcl.Glyphs,
  System.Lang,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

/// <summary>글꼴이 새로 만든 <c>TFont</c> 와 같은지 — 제목 글꼴의 <c>.dfm</c> 저장 판정.</summary>
function FontIsFresh(AFont: TFont; ALookAtColor: Boolean = True): Boolean;
begin
  var LFresh := TFont.Create;
  try
    Result := SameText(AFont.Name, LFresh.Name) and (AFont.Height = LFresh.Height)
      and (AFont.Style = LFresh.Style) and (not ALookAtColor or (AFont.Color = LFresh.Color))
      and (AFont.Charset = LFresh.Charset) and (AFont.Pitch = LFresh.Pitch)
      and (AFont.Orientation = LFresh.Orientation) and (AFont.Quality = LFresh.Quality);
  finally
    LFresh.Free;
  end;
end;

{$REGION 'TCheckBox'}

const
  CHK_BOX_SIZE = 14;
  CHK_TEXT_GAP = 6;
  { 캡션을 그리는 DrawTextRect 가 양쪽에 두는 여백 }
  CAPTION_PAD = 4;

function TCustomCheckBox.PaintsFormFontColor: Boolean;
begin
  Result := True;
end;

function TCustomCheckBox.TextBaseline: Single;
begin
  if Caption = '' then
  begin
    Exit(inherited TextBaseline);
  end;

  Result := CenteredTextBaseline(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style, CurrentPPI, Height);
end;

function TCustomCheckBox.PreferredWidth: Integer;
begin
  Result := CHK_BOX_SIZE;
  if Size <> bsCustom then
  begin
    Result := ButtonMetrics(Size).IconSize;
  end;

  Result := MulDiv(Result, FCurrentPPI, 96);
  if Caption <> '' then
  begin
    { 가속키 표시는 그려지지 않는다. 한 픽셀은 잰 폭과 그린 폭의 반올림 차이다. }
    var LPosition: Integer;
    Result := Result + MulDiv(CHK_TEXT_GAP + 2 * CAPTION_PAD, FCurrentPPI, 96) + D2DMeasureTextWidth(Font, StripAccelerator(Caption, LPosition), CurrentPPI) + 1;
  end;
end;

constructor TCustomCheckBox.Create(AOwner: TComponent);
begin
  inherited;
  TabStop := True;

  { 주의: 기본이 투명 — 선언부 Transparent 의 설명 참조. 필드는 조상의 private 이라 세터로 준다. }
  Transparent := True;

  { 포커스 테두리 — <see cref="FocusBorder"/> 로 모양·표시 여부를 바꿀 수 있다. }
  FFocusBorder := TBorder.Create(Self);
  FAlignment := taRightJustify;
  { 주의: <b>키보드 포커스 표시는 기본으로 켠다</b>. 꺼 두면 Tab 으로 와도
    <b>화면이 한 점도 안 바뀌어</b> 「탭스톱이 안 된다」로 오해된다 — 포커스는 정상적으로
    오는데 보이지만 않는 것이다. 눈에 안 보이는 포커스는 키보드로 쓰는 사람에게 없는 것과 같다.
    주의: 끄는 길은 있다(<c>FocusBorder.Visible := False</c>). }
  FFocusBorder.InitDefaults(True, bscRectangle, clNone, 0);
  FFocusBorder.OnChange := FocusBorderChanged;

  Width := 120;
  Height := 20;
end;

destructor TCustomCheckBox.Destroy;
begin
  inherited;

  { inherited 소멸 중 FFocusBorder 접근 가능성에 대비해 inherited 이후에 해제한다
    (TBorderedControl 과 같은 순서). }
  FreeAndNil(FFocusBorder);
end;

procedure TCustomCheckBox.SetAlignment(AValue: TLeftRight);
begin
  if FAlignment = AValue then
    Exit;

  FAlignment := AValue;
  Invalidate;
end;

procedure TCustomCheckBox.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap = AValue then
    Exit;

  FWordWrap := AValue;
  Invalidate;
end;

procedure TCustomCheckBox.FocusBorderChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TCustomCheckBox.SetFocusBorder(const AValue: TBorder);
begin
  FFocusBorder.Assign(AValue);
end;

function TCustomCheckBox.GetShowFocusRect: Boolean;
begin
  Result := FFocusBorder.Visible;
end;

procedure TCustomCheckBox.SetShowFocusRect(AValue: Boolean);
begin
  FFocusBorder.Visible := AValue;
end;

procedure TCustomCheckBox.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited;

  if not (Sender is TCustomAction) then
  begin
    Exit;
  end;

  var LAct := TCustomAction(Sender);

  { 주의: 체크 상태는 TControl.ActionChange 가 다루지 않는다 — 토글 컨트롤이라 직접 옮긴다. }
  if not CheckDefaults or (FState = cbUnchecked) then
  begin
    Checked := LAct.Checked;
  end;
end;

procedure TCustomCheckBox.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

function TCustomCheckBox.GetChecked: Boolean;
begin
  Result := FState = cbChecked;
end;

procedure TCustomCheckBox.SetChecked(AValue: Boolean);
begin
  if AValue then
  begin
    SetState(cbChecked);
  end
  else
  begin
    SetState(cbUnchecked);
  end;
end;

procedure TCustomCheckBox.SetState(AValue: TCheckBoxState);
begin
  if FState <> AValue then
  begin
    var LOld := Ord(UIAToggleState);

    FState := AValue;
    Invalidate;

    { 주의: 스페이스로 켜면 <b>포커스는 움직이지 않는다</b> — 이것을 보내지 않으면 스크린리더가
      아무 일도 없었다고 여긴다. 값이 실제로 바뀐 이 자리에서만 보낸다. }
    NotifyUIAProperty(UIA_ToggleToggleStatePropertyId, LOld, Ord(UIAToggleState));
    if Assigned(FOnChange) then
      FOnChange(Self);

    if CheckedChanged then
      FIsClickTold := True;
  end;
end;

function TCustomCheckBox.CheckedChanged: Boolean;
begin
  Result := False;
end;

procedure TCustomCheckBox.Toggle;
begin
  FIsClickTold := False;

  { 부분 선택에서는 AllowGrayed 와 무관하게 체크로 간다 — 여러 값이 섞인 자리의 첫 누름이 「모두 켬」이다. }
  case FState of
    cbUnchecked:
      if FAllowGrayed then
      begin
        SetState(cbGrayed);
      end
      else
      begin
        SetState(cbChecked);
      end;
    cbChecked:
      SetState(cbUnchecked);
  else
    SetState(cbChecked);
  end;

  if not FIsClickTold then
  begin
    FIsClickTold := True;
    Click;
  end;
end;

procedure TCustomCheckBox.SetLangKey(const AValue: string);
begin
  FLangKey := AValue;
  ApplyLanguage;
end;

procedure TCustomCheckBox.ApplyLanguage;
begin
  if FLangKey <> '' then
    Caption := SLang(FLangKey);
end;

procedure TCustomCheckBox.ThemeChanged;
begin
  Invalidate;
end;

function TCustomCheckBox.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

procedure TCustomCheckBox.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LBoxX, LBoxY: Integer;
  LBoxRect, LTextRect: TRect;
begin
  { 상태 산정 — 비활성 > 체크 > 호버 > 포커스 > 일반.
    체크 상태는 ssChecked 로 스타일 해석(체크마크 글리프 자체는 기존 유지). }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if FState <> cbUnchecked then
  begin
    LState := ssChecked;
  end
  else
  if Hot then
  begin
    LState := ssHover;
  end
  else
  if Focused then
  begin
    LState := ssFocus;
  end;

  var LStyle := ResolvedStyle(LState);

  { 배경 — 컨트롤 전체 box(미지정 시 Theme('bg') 폴백 = 회귀 0)
    주의: Transparent 면 부모가 그 자리에 칠한 색을 쓴다. }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, Theme('bg'), LBgCol) then
  begin
    { 앱의 CSS 가 준 바탕은 투명보다 먼저다 }
    if not LStyle.BgAuthored then
    begin
      LBgCol := BackgroundColor(LBgCol);
    end;
    D2D.Clear(LBgCol);
  end
  else
  if Transparent then
  begin
    { 스타일이 배경을 지정하지 않아도 <b>투명은 지켜야 한다</b> — 안 그러면
      「스타일을 안 준 컨트롤에서만 투명이 안 먹는」 조용한 예외가 생긴다. }
    D2D.Clear(ParentBgColor);
  end;

  { 체크박스 박스 (수직 중앙) — Size·DPI 비례 }
  var LGlyphBase: Integer;
  if Size = bsCustom then
  begin
    LGlyphBase := CHK_BOX_SIZE;
  end
  else
  begin
    LGlyphBase := ButtonMetrics(Size).IconSize;
  end;

  var LBox := MulDiv(LGlyphBase, FCurrentPPI, 96);
  var LGap := MulDiv(CHK_TEXT_GAP, FCurrentPPI, 96);

  LBoxX := if FAlignment = taLeftJustify then Width - LBox else 0;
  LBoxY := (Height - LBox) div 2;
  LBoxRect := Rect(LBoxX, LBoxY, LBoxX + LBox, LBoxY + LBox);

  { 주의: 글리프는 Vcl.Glyphs 가 단일 출처다 — 여기서 직접 그리지 않는다. 따로 그리면
    목록의 체크 상자와 모양이 갈려 같은 체크박스가 화면마다 달라 보인다. 체크마크는 두 직선이
    아니라 폴리곤이라 크기·DPI 와 무관하게 굵기가 균일하다. }
  var LGlyphState := cgsUnchecked;
  case FState of
    cbChecked:
      LGlyphState := cgsChecked;
    cbGrayed:
      LGlyphState := cgsIndeterminate;
  end;

  TGlyphs.DrawCheckBox(D2D, LBoxRect, LGlyphState, Hot, Enabled, FCurrentPPI);

  { 캡션 텍스트 — 폰트/색 스타일 적용(미지정 시 기존 유지) }
  if Caption <> '' then
  begin
    StyleApplyFont(LStyle);
    LTextRect := if FAlignment = taLeftJustify then Rect(0, 0, Width - LBox - LGap, Height) else Rect(LBox + LGap, 0, Width, Height);

    var LTextDraw: Boolean;
    var LTextCol := StyleTextColor(LStyle, Theme('text'), LTextDraw);
    if LTextDraw then
    begin
      D2D.DrawTextRect(LTextRect, Caption, taLeftJustify, LTextCol, 1.0, 4, not FWordWrap);
    end;
  end;

  { 포커스 — 캡션이 있을 때만 텍스트 영역 외곽 표시. 캡션 없으면 박스만 강조. }
  if Focused and FFocusBorder.Visible then
  begin
  { 포커스 테두리 — FocusBorder(TBorder)의 색·모양·굵기를 그대로 반영한다.
    Color=clNone 이면 accent 폴백. 알파 0.85 는 기존 렌더값을 유지한 것. }
  var LFbCol := FFocusBorder.Color;
  if LFbCol = clNone then
  begin
    LFbCol := Theme('accent');
  end;

  var LFbW := MulDiv(FFocusBorder.Width, FCurrentPPI, 96);
  var LFbR := 0;
  if FFocusBorder.Shape = bscRounded then
  begin
    LFbR := MulDiv(FFocusBorder.CornerRadius, FCurrentPPI, 96);
  end;

    if Caption <> '' then
    begin
      { 초점 사각은 캡션이 끝나는 데까지다 — 폼에서 넉넉히 잡은 폭까지 두르지 않는다 }
      var LEnd := Width - 1;
      var LUsed := PreferredWidth;
      if (LUsed < Width) and not FWordWrap then
        LEnd := LUsed;
      var LFocusRect := if FAlignment = taLeftJustify then
          Rect(1, 1, Min(Width - LBox - LGap + 2, LEnd - LBox - LGap + 1), Height - 1)
        else Rect(LBox + LGap - 2, 1, LEnd, Height - 1);
      { 주의: 기본(실선 1px)이면 가는 점선 초점 사각으로 그린다 — 키보드로 옮겨 다닐 때 "여기"임을 알리는
        표식이지 테두리가 아니다. 실선은 입력칸 테두리와 같은 무게라 눈에 띄지 않는다.
        앱이 FocusBorder.Style 을 바꿨으면 그대로 따른다. }
      if (FFocusBorder.Style = blsSolid) and (FFocusBorder.Width <= 1) then
      begin
        D2D.DrawFocusRect(LFocusRect, LFbCol, 0.85);
      end
      else
      begin
        RenderBorderStyle(D2D, LFocusRect, FFocusBorder.Style, LFbCol, LFbW, LFbR,
          FCurrentPPI, True, 0.85);
      end;
    end
    else
    begin
      D2D.DrawRect(LBoxRect, Theme('accent'), 1.0, 1.5);
    end;
  end;

  { 검증 실패 — 테두리를 오류색으로 덧그린다. }
  if (FErrorText <> '') and Enabled then
  begin
    D2D.DrawRect(Rect(0, 0, Width, Height), Theme('status.danger'), 1.0, 1.5);
  end;
end;

procedure TCustomCheckBox.SetErrorText(const AValue: string);
begin
  if FErrorText = AValue then
  begin
    Exit;
  end;

  FErrorText := AValue;
  ApplyErrorHint(Self, FErrorText, FSavedHint);
  Invalidate;
end;

function TCustomCheckBox.GetErrorText: string;
begin
  Result := FErrorText;
end;

function TCustomCheckBox.ValidateInput(out AError: string): Boolean;
begin
  AError := '';

  if FRequired and not Checked then
  begin
    var LName := StringReplace(Caption, '&', '', [rfReplaceAll]);
    if LName = '' then
    begin
      LName := Name;
    end;

    AError := LName + ': ' + SLangDef('input.check', '확인이 필요합니다.');
  end;

  if (AError = '') and Assigned(FOnValidate) then
  begin
    FOnValidate(Self, AError);
  end;

  Result := AError = '';
end;

procedure TCustomCheckBox.Click;
begin
  if Enabled then
    DispatchControlClick(Self, OnClick);
end;

procedure TCustomCheckBox.DoClick;
begin
  var LBefore := FState;
  FIsClickTold := False;
  Toggle;

  { 재정의한 Toggle 이 inherited 없이 State 를 바꿨다 — 바뀌었으니 누름을 알린다(바뀌지 않았으면 막은 것이다). }
  if not FIsClickTold and (FState <> LBefore) then
  begin
    Click;
  end;
end;

function TCustomCheckBox.PressesOnEnter: Boolean;
begin
  Result := False;
end;

function TCustomCheckBox.UIARole: TUIARole;
begin
  Result := urCheckBox;
end;

function TCustomCheckBox.UIAName: string;
begin
  Result := UIACaptionName(Caption);
end;

function TCustomCheckBox.UIAValue: string;
begin
  Result := '';
end;

function TCustomCheckBox.UIAPatterns: TUIAPatterns;
begin
  Result := [upToggle];
end;

function TCustomCheckBox.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomCheckBox.UIAInvoke;
begin
  // 체크박스는 Invoke 패턴 미지원 — 무동작.
end;

function TCustomCheckBox.UIAToggleState: TUIAToggle;
begin
  { 부분 선택은 UIA 에도 그대로 전한다 — 스크린리더가 "일부 선택"으로 읽는다. }
  if FState = cbGrayed then
  begin
    Result := utIndeterminate;
  end
  else
  if FState = cbChecked then
  begin
    Result := utOn;
  end
  else
  begin
    Result := utOff;
  end;
end;

procedure TCustomCheckBox.UIAToggle;
begin
  // 실제 클릭 경로(MouseDown/KeyDown)와 동일하게 Enabled 가드 + OnClick 발화.
  if Enabled then
  begin
    DoClick;
  end;
end;

function TCustomCheckBox.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomCheckBox.UIASetValue(const AValue: string);
begin
  // 체크박스는 Value 패턴 미지원 — 무동작.
end;

function TCustomCheckBox.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TCustomCheckBox.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TCustomCheckBox.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TCustomCheckBox.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TCustomCheckBox.UIASelected: Boolean;
begin
  // 체크박스는 선택 항목형 컨트롤 아님(Toggle 패턴으로 노출).
  Result := False;
end;

procedure TCustomCheckBox.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomCheckBox.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCustomCheckBox.UIARange: TUIARange;
begin
  // 체크박스는 RangeValue 패턴 미지원 — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TCustomCheckBox.UIARangeSetValue(const AValue: Double);
begin
  // 체크박스는 RangeValue 패턴 미지원 — 무동작.
end;

function TCustomCheckBox.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TCustomCheckBox.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

const
  RB_CIRCLE_SIZE = 14;
  RB_TEXT_GAP    = 6;

{$ENDREGION}

{$REGION 'TRadioButton'}
function TRadioButton.PaintsFormFontColor: Boolean;
begin
  Result := True;
end;

function TRadioButton.TextBaseline: Single;
begin
  if Caption = '' then
  begin
    Exit(inherited TextBaseline);
  end;

  Result := CenteredTextBaseline(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style, CurrentPPI, Height);
end;

function TRadioButton.PreferredWidth: Integer;
begin
  Result := RB_CIRCLE_SIZE;
  if Size <> bsCustom then
  begin
    Result := ButtonMetrics(Size).IconSize;
  end;

  Result := MulDiv(Result, FCurrentPPI, 96);
  if Caption <> '' then
  begin
    { 가속키 표시는 그려지지 않는다. 한 픽셀은 잰 폭과 그린 폭의 반올림 차이다. }
    var LPosition: Integer;
    Result := Result + MulDiv(RB_TEXT_GAP + 2 * CAPTION_PAD, FCurrentPPI, 96) + D2DMeasureTextWidth(Font, StripAccelerator(Caption, LPosition), CurrentPPI) + 1;
  end;
end;

constructor TRadioButton.Create(AOwner: TComponent);
begin
  inherited;

  TabStop := True;

  { 주의: 기본이 투명 — 선언부 Transparent 의 설명 참조. 필드는 조상의 private 이라 세터로 준다. }
  Transparent := True;

  { 포커스 테두리 — <see cref="FocusBorder"/> 로 모양·표시 여부를 바꿀 수 있다. }
  FFocusBorder := TBorder.Create(Self);
  FAlignment := taRightJustify;
  { 주의: <b>키보드 포커스 표시는 기본으로 켠다</b>. 꺼 두면 Tab 으로 와도
    <b>화면이 한 점도 안 바뀌어</b> 「탭스톱이 안 된다」로 오해된다 — 포커스는 정상적으로
    오는데 보이지만 않는 것이다. 눈에 안 보이는 포커스는 키보드로 쓰는 사람에게 없는 것과 같다.
    주의: 끄는 길은 있다(<c>FocusBorder.Visible := False</c>). }
  FFocusBorder.InitDefaults(True, bscRectangle, clNone, 0);
  FFocusBorder.OnChange := FocusBorderChanged;

  Width := 120;
  Height := 20;
end;

destructor TRadioButton.Destroy;
begin
  inherited;
  FreeAndNil(FFocusBorder);
end;

function TRadioButton.GetShowFocusRect: Boolean;
begin
  Result := FFocusBorder.Visible;
end;

procedure TRadioButton.SetShowFocusRect(AValue: Boolean);
begin
  FFocusBorder.Visible := AValue;
end;

procedure TRadioButton.SetAlignment(AValue: TLeftRight);
begin
  if FAlignment = AValue then
    Exit;

  FAlignment := AValue;
  Invalidate;
end;

procedure TRadioButton.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap = AValue then
    Exit;

  FWordWrap := AValue;
  Invalidate;
end;

procedure TRadioButton.FocusBorderChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TRadioButton.SetFocusBorder(const AValue: TBorder);
begin
  FFocusBorder.Assign(AValue);
end;

procedure TRadioButton.ApplyLanguage;
begin
  if FLangKey <> '' then
    Caption := SLang(FLangKey);
end;

procedure TRadioButton.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited;

  if not (Sender is TCustomAction) then
  begin
    Exit;
  end;

  var LAct := TCustomAction(Sender);

  { 주의: 체크 상태는 TControl.ActionChange 가 다루지 않는다 — 토글 컨트롤이라 직접 옮긴다. }
  if not CheckDefaults or not FChecked then
  begin
    Checked := LAct.Checked;
  end;
end;

procedure TRadioButton.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

procedure TRadioButton.SetChecked(AValue: Boolean);
begin
  if FChecked <> AValue then
  begin
    var LUIAOld := FChecked;
    FChecked := AValue;
    { 주의: 같은 그룹의 다른 라디오는 아래 루프가 세터로 끄므로 각자 제 통지를 보낸다. }
    NotifyUIAProperty(UIA_SelectionItemIsSelectedPropertyId, LUIAOld, FChecked);

    { True 설정 시: 같은 Parent + 같은 GroupIndex의 다른 라디오버튼 해제 }
    if FChecked and (Parent <> nil) then
    begin
      for var I := 0 to Parent.ControlCount - 1 do
      begin
        var LCtrl := Parent.Controls[I];
        if (LCtrl <> Self) and (LCtrl is TRadioButton) then
        begin
          var LRB := TRadioButton(LCtrl);
          if LRB.GroupIndex = FGroupIndex then
          begin
            LRB.Checked := False;
            { Tab 은 그룹에서 고른 라디오에만 선다 — 나머지는 방향키로 간다(윈도우 라디오 그룹) }
            LRB.TabStop := False;
          end;
        end;
      end;

      TabStop := True;
    end;

    Invalidate;

    if CheckedChanged then
      FIsClickTold := True;
  end;
end;

function TRadioButton.CheckedChanged: Boolean;
begin
  Result := False;
end;

procedure TRadioButton.SetLangKey(const AValue: string);
begin
  FLangKey := AValue;
  ApplyLanguage;
end;

procedure TRadioButton.ThemeChanged;
begin
  Invalidate;
end;

function TRadioButton.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

procedure TRadioButton.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LCX, LCY, LR: Integer;
  LTextRect: TRect;
begin
  { 상태 산정 — 비활성 > 체크 > 호버 > 포커스 > 일반.
    체크 상태는 ssChecked 로 스타일 해석(라디오 원 글리프 자체는 기존 유지). }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if FChecked then
  begin
    LState := ssChecked;
  end
  else
  if Hot then
  begin
    LState := ssHover;
  end
  else
  if Focused then
  begin
    LState := ssFocus;
  end;

  var LStyle := ResolvedStyle(LState);

  { 배경 — 컨트롤 전체 box(미지정 시 Theme('bg') 폴백).
    도넛 가운데 구멍도 동일 배경색으로 뚫어야 하므로 한 번 해석해 재사용.
    주의: <b>체크박스와 같은 길을 탄다</b>(<c>Transparent</c> 를 본다) — 나란히 놓인
    둘이 서로 다른 바탕을 그리는 것이 가장 눈에 띄는 어긋남이다. }
  var LBgCol: TColor;
  var LBgDraw := ResolveStyleColor(LStyle.Bg, Theme('bg'), LBgCol);

  if LBgDraw then
  begin
    if not LStyle.BgAuthored then
    begin
      LBgCol := BackgroundColor(LBgCol);
    end;

    D2D.Clear(LBgCol);
  end
  else
  if Transparent then
  begin
    { 스타일이 배경을 지정하지 않아도 투명은 지켜야 한다 — 안 그러면 「스타일을 안 준
      컨트롤에서만 투명이 안 먹는」 조용한 예외가 생긴다(체크박스에 적힌 것과 같은 이유). }
    LBgCol := ParentBgColor;

    D2D.Clear(LBgCol);
  end;

  { 원 (수직 중앙) — Size·DPI 비례 }
  var LGlyphBase: Integer;
  if Size = bsCustom then
  begin
    LGlyphBase := RB_CIRCLE_SIZE;
  end
  else
  begin
    LGlyphBase := ButtonMetrics(Size).IconSize;
  end;

  var LCircle := MulDiv(LGlyphBase, FCurrentPPI, 96);
  var LGap := MulDiv(RB_TEXT_GAP, FCurrentPPI, 96);

  LR := LCircle div 2;
  LCX := if FAlignment = taLeftJustify then Width - LCircle + LR else LR;
  LCY := Height div 2;

  { 주의: 글리프는 Vcl.Glyphs 가 단일 출처다 — 체크박스와 같은 규칙(채움 + 흰 표식)을 따른다. }
  TGlyphs.DrawRadio(D2D, Rect(LCX - LR, LCY - LR, LCX + LR, LCY + LR),
    FChecked, Hot, Enabled, FCurrentPPI);

  { 캡션 텍스트 — 폰트/색 스타일 적용(미지정 시 기존 유지) }
  if Caption <> '' then
  begin
    StyleApplyFont(LStyle);
    LTextRect := if FAlignment = taLeftJustify then Rect(0, 0, Width - LCircle - LGap, Height) else Rect(LCircle + LGap, 0, Width, Height);

    var LTextDraw: Boolean;
    var LTextCol := StyleTextColor(LStyle, Theme('text'), LTextDraw);
    if LTextDraw then
    begin
      D2D.DrawTextRect(LTextRect, Caption, taLeftJustify, LTextCol, 1.0, 4, not FWordWrap);
    end;
  end;

  { 포커스 }
  { 포커스 테두리 — FocusBorder(TBorder)의 색·모양·굵기를 그대로 반영한다.
    Color=clNone 이면 accent 폴백. 알파 0.85 는 기존 렌더값 유지. }
  if FFocusBorder.Visible and Focused then
  begin
    var LFbCol := FFocusBorder.Color;
    if LFbCol = clNone then
    begin
      LFbCol := Theme('accent');
    end;

    var LFbR := 0;
    if FFocusBorder.Shape = bscRounded then
    begin
      LFbR := MulDiv(FFocusBorder.CornerRadius, FCurrentPPI, 96);
    end;

    { 초점 사각은 캡션이 끝나는 데까지다 — 폼에서 넉넉히 잡은 폭까지 두르지 않는다 }
    var LEnd := Width - 1;
    var LUsed := PreferredWidth;
    if LUsed < Width then
      LEnd := LUsed;
    var LFocusRect := if FAlignment = taLeftJustify then
        Rect(1, 1, Min(Width - LCircle - LGap + 2, LEnd - LCircle - LGap + 1), Height - 1)
      else Rect(LCircle + LGap - 2, 1, LEnd, Height - 1);
    { 기본(실선 1px)이면 가는 점선 초점 사각 — 체크박스와 같은 규칙(그쪽 주석 참조). }
    if (FFocusBorder.Style = blsSolid) and (FFocusBorder.Width <= 1) then
    begin
      D2D.DrawFocusRect(LFocusRect, LFbCol, 0.85);
    end
    else
    begin
      RenderBorderStyle(D2D, LFocusRect, FFocusBorder.Style, LFbCol,
        MulDiv(FFocusBorder.Width, FCurrentPPI, 96), LFbR, FCurrentPPI, True, 0.85);
    end;
  end;
end;

procedure TRadioButton.Click;
begin
  if Enabled then
    DispatchControlClick(Self, OnClick);
end;

procedure TRadioButton.DoClick;
begin
  if not FChecked then
  begin
    FIsClickTold := False;
    Checked := True;
    if not FIsClickTold then
    begin
      Click;
    end;
  end;
end;

function TCustomCheckBox.ArrowsLeave: Boolean;
begin
  Result := True;
end;

function TRadioButton.PressesOnEnter: Boolean;
begin
  Result := False;
end;

function TRadioButton.SharesStop(AOther: TControl): Boolean;
begin
  Result := (AOther is TRadioButton) and (AOther.Parent = Parent) and
    (TRadioButton(AOther).FGroupIndex = FGroupIndex);
end;

function TRadioButton.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TRadioButton.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  if (not (Key in [VK_LEFT, VK_UP, VK_RIGHT, VK_DOWN])) or (Parent = nil) then
  begin
    Exit;
  end;

  var LStep := 1;
  if Key in [VK_LEFT, VK_UP] then
  begin
    LStep := -1;
  end;

  { 같은 부모·같은 그룹의 라디오를 자식 순서대로 모은다. }
  var LGroup := TList<TRadioButton>.Create;
  try
    for var I := 0 to Parent.ControlCount - 1 do
    begin
      if (Parent.Controls[I] is TRadioButton) and (TRadioButton(Parent.Controls[I]).GroupIndex = FGroupIndex) then
      begin
        LGroup.Add(TRadioButton(Parent.Controls[I]));
      end;
    end;

    var LAt := LGroup.IndexOf(Self);
    for var I := 1 to LGroup.Count - 1 do
    begin
      var LNext := LGroup[(LAt + LStep * I + LGroup.Count * I) mod LGroup.Count];
      if LNext.Enabled and LNext.Visible then
      begin
        if LNext.CanFocus then
        begin
          LNext.SetFocus;
        end;
        LNext.DoClick;
        Key := 0;

        Break;
      end;
    end;
  finally
    LGroup.Free;
  end;
end;

function TRadioButton.UIARole: TUIARole;
begin
  Result := urRadioButton;
end;

function TRadioButton.UIAName: string;
begin
  Result := UIACaptionName(Caption);
end;

function TRadioButton.UIAValue: string;
begin
  Result := '';
end;

function TRadioButton.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelectionItem];
end;

function TRadioButton.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TRadioButton.UIAInvoke;
begin
  // 라디오버튼은 SelectionItem 으로 선택한다(Invoke 패턴 미광고).
end;

function TRadioButton.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TRadioButton.UIAToggle;
begin
  // Toggle 패턴 미광고 — no-op.
end;

function TRadioButton.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TRadioButton.UIASetValue(const AValue: string);
begin
  // Value 패턴 미광고 — no-op.
end;

function TRadioButton.UIAElements: TUIAElements;
begin
  // 단일요소 — 내부 요소 없음.
  Result := nil;
end;

procedure TRadioButton.UIAElementInvoke(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음(no-op).
end;

procedure TRadioButton.UIAElementSelect(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음(no-op).
end;

procedure TRadioButton.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TRadioButton.UIASelected: Boolean;
begin
  Result := FChecked;
end;

procedure TRadioButton.UIASelectSelf;
begin
  // 실제 클릭 경로(MouseDown/KeyDown)와 동일하게 Enabled 가드 + OnClick 발화.
  if Enabled then
  begin
    DoClick;
  end;
end;

procedure TRadioButton.UIAElementToggle(const AId: Integer);
begin
  // 단일요소 — 토글 가능한 내부 요소 없음(no-op).
end;

function TRadioButton.UIARange: TUIARange;
begin
  // 라디오버튼은 RangeValue 패턴 미지원 — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TRadioButton.UIARangeSetValue(const AValue: Double);
begin
  // 라디오버튼은 RangeValue 패턴 미지원 — 무동작.
end;

function TRadioButton.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TRadioButton.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

const
  GRP_CAPTION_OFFSET = 8;
  GRP_CAPTION_PAD    = 6;  { 캡션 상하 여백 }
  GRP_CAPTION_MIN    = 20; { 캡션 최소 높이 }

{$ENDREGION}

class procedure TGroupBoxPadding.InitDefaults(Margins: TMargins);
begin
  Margins.SetBounds(10, 10, 10, 10);
end;

{$REGION 'TGroupBox'}
constructor TCustomGroupBox.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csAcceptsControls];
  { 기본 여백은 10(96DPI 논리 px) — 6 이하면 테두리에 붙어 보인다.
    데모(Gallery.Frame.GroupBox.dfm)가 이미 10 으로 명시 오버라이드해 온 값과 맞춘다. }
  FContentPadding := TGroupBoxPadding.Create(Self);
  FContentPadding.OnChange := ContentPaddingChanged;
  FHeaderColor := clNone;
  FHeaderHeight := 0;
  FHeaderFont := TFont.Create;
  FHeaderFont.OnChange := HeaderFontChanged;
  FCaptionAlignment := taLeftJustify;
  FTitleStyle := gtsEmbedded;
  { 테두리 서술자 — 기본은 기존 외형 그대로(1px 실선 사각, 테마색). 소유자별 기본값을 함께 세워
    디자이너가 손대지 않은 값이 .dfm 에 실리지 않게 한다. }
  FBorder := TBorder.Create(Self);
  FBorder.InitDefaults(True, bscRectangle, clNone, 0);
  FBorder.OnChange := BorderChanged;
  { RecalcCaptionHeight 가 단일 공식 원본 — Font.Height + 패딩을 DPI 반영해 계산 }
  RecalcCaptionHeight;
  Width := 200;
  Height := 100;
end;

procedure TCustomGroupBox.ApplyLanguage;
begin
  if FLangKey <> '' then
    Caption := SLang(FLangKey);
end;

destructor TCustomGroupBox.Destroy;
begin
  FreeAndNil(FContentPadding);
  FreeAndNil(FHeaderFont);

  inherited;

  { inherited 소멸 중 자식 파괴가 Paint 를 부를 수 있어 FBorder 는 그 뒤에 해제한다(TBorderedControl 과 같다). }
  FreeAndNil(FBorder);
end;

procedure TCustomGroupBox.AdjustClientRect(var Rect: TRect);
var
  LInset: Integer;
begin
  inherited;

  { 변별로 따로 줄 수 있다 — 내부 항목 정렬을 맞추려면 좌/우가 달라야 하는 경우가 있다.
    값은 ContentPadding. }
  LInset := PaddingOf(1);   // Top

  { 주의: <b>비울 높이는 <u>테두리 아래에 실제로 놓인 띠</u>만큼이다.</b> 방식과
    무관하게 <c>FCaptionHeight</c> 를 통째로 비우면 안 된다 — 전통 그룹 상자(<c>gtsEmbedded</c>)는
    캡션이 <b>테두리를 끊는</b> 모양이라 렌더러가 테두리를 <c>Top + 띠높이 div 2</c> 에서
    시작한다(<c>TGroupTitleRenderer.PaintFrame</c>). 즉 띠의 절반은 테두리 <b>위</b>에
    있는데 그만큼을 또 비우면 첫 항목이 띠 절반(≈10~12px)만큼 더 내려가 위쪽이 허전해 보인다.
    주의: <b>캡션이 없으면 띠도 없다.</b> 렌더러의 <c>BandHeight</c> 는 <c>Text = ''</c> 이거나
    <c>gtsNone</c> 이면 0 을 준다 — 글자와 무관하게 폰트 높이로 비우면 캡션 없는 그룹 상자도
    위가 한 줄 빈다.
    주의: <b>이 세 갈래는 렌더러의 세 갈래와 짝이다.</b> 한쪽만 고치면 그리는 자리와 비우는
    자리가 갈려, 캡션을 좁히면 아래가 비고 넓히면 자식이 캡션에 물린다
    (RecalcCaptionHeight 설명 참고).
    카드형(<c>gtsHeaderBar</c>)·캡션만(<c>gtsPlain</c>)은 띠가 테두리 <b>안</b>에 온전히
    들어가므로 통째로 비우는 것이 맞다. }
  var LBand := FCaptionHeight;

  if (FTitleStyle = gtsNone) or (Caption = '') then
  begin
    LBand := 0;
  end
  else
  if FTitleStyle = gtsEmbedded then
  begin
    LBand := FCaptionHeight div 2;
  end;

  Inc(Rect.Top, LBand + LInset);   // 캡션 바로 아래에도 같은 간격을 둔다
  Inc(Rect.Left, PaddingOf(0));
  Dec(Rect.Right, PaddingOf(2));
  Dec(Rect.Bottom, PaddingOf(3));
end;

function TCustomGroupBox.PaintedBgColor: TColor;
begin
  { Paint 와 <b>같은 규칙</b>이어야 한다 — 여기가 어긋나면 자식의 둥근 모서리가 깨진다. }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  if not ResolveStyleColor(ResolvedStyle(LState).Bg, ParentBgColor, Result) then
  begin
    { 투명 — 내가 칠하지 않으니 내 부모가 칠한 색이 그대로 보인다. }
    Result := ParentBgColor;
  end;
end;

function TCustomGroupBox.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

procedure TCustomGroupBox.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 비활성 > 일반 }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  D2D.SetFont(Font.Name, Font.Size);

  { 배경 — 컨트롤 전체 box. 스타일이 정하지 않으면 부모가 칠한 색(VCL 의 그룹 상자처럼): 테마색으로 칠하면
    테마색이 아닌 창에서 제목 줄 위쪽까지 상자 밖으로 비어져 나온다. }
  var LBgCol: TColor;
  var LBgDraw := ResolveStyleColor(LStyle.Bg, ParentBgColor, LBgCol);
  var LCaptionBg := ParentBgColor;
  if LBgDraw then
  begin
    D2D.Clear(LBgCol);
    LCaptionBg := LBgCol;
  end;

  { 테두리 + 제목 — 공통 렌더러(TGroupTitleRenderer)에 위임한다. TRadioButtonGroup 과 같은
    코드를 쓰므로 두 컨트롤의 제목 모양이 어긋나지 않는다(A3 공통 규격). }
  var LParams := TitleParams;
  LParams.BgColor := LCaptionBg;
  if FHeaderColor <> clNone then
  begin
    { 앱이 직접 지정한 색이 시트·테마보다 우선한다(프로퍼티 > 시트 > 테마).
      gtsHeaderBar 에서는 띠 배경, gtsEmbedded 에서는 테두리를 끊는 색이다. }
    LParams.BgColor := FHeaderColor;
  end;

  { 테두리 색 — Border.Color 우선, clNone 이면 테마. 스타일시트는 StyleDrawBorder 안에서 다시 덮는다. }
  var LBorderDef := FBorder.Color;
  if LBorderDef = clNone then
  begin
    LBorderDef := Theme('border');
  end;

  var LBorderCol: TColor;
  if ResolveStyleColor(LStyle.BorderColor, LBorderDef, LBorderCol) then
  begin
    LParams.BorderColor := LBorderCol;   // gtsDivider 의 선·gtsHeaderBar 의 띠 밑선이 쓴다
    { 사각 테두리는 렌더러가 자리(gtsEmbedded 면 띠 중앙부터)만 주고, 그리기는 Border 서술자대로
      StyleDrawBorder 가 한다 — 파선·점선·둥근 모서리·이중선이 다른 컨트롤과 같은 규칙으로 나온다. }
    var LFrame := TGroupTitleRenderer.FrameRect(D2D, ClientRect, LParams);
    if FBorder.Visible and not LFrame.IsEmpty then
    begin
      var LRadius := 0;
      if FBorder.Shape = bscRounded then
      begin
        LRadius := MulDiv(FBorder.CornerRadius, FCurrentPPI, 96);
      end;

      { 스트로크는 경계 중심에 그려진다 — 두께 절반만큼 안으로 들여 바깥 절반이 잘리지 않게 한다. }
      var LW := MulDiv(FBorder.Width, FCurrentPPI, 96);
      var LHalf := Round(LW / 2);
      LFrame.Inflate(-LHalf, -LHalf);
      StyleDrawBorder(LFrame, LStyle, LBorderDef, LW, LRadius, FBorder.Style);
    end;
  end;

  { 캡션 텍스트 — 폰트/색 스타일 적용 후 공통 렌더러로 }
  if Caption <> '' then
  begin
    StyleApplyFont(LStyle);

    var LOwnText: TColor;
    if ChosenTextColor(LState, LOwnText) then
    begin
      LStyle.Fg := LOwnText;
    end
    else
    if Enabled then
    begin
      KeepTextReadable(LStyle, LParams.BgColor);
    end;

    { 제목에만 준 색 — 상자의 Font.Color 와 앱의 CSS 보다 먼저, 자신의 Style 보다는 나중이다 }
    if Enabled and not LStyle.FgOverChosen and (FHeaderFont.Color <> clNone) and (FHeaderFont.Color <> clDefault) and
      (FHeaderFont.Color <> clWindowText) then
    begin
      LStyle.Fg := ThemedColor(FHeaderFont.Color);
    end;

    var LTextDraw: Boolean;
    var LTextCol := StyleTextColor(LStyle, Theme('text'), LTextDraw);
    if LTextDraw then
    begin
      LParams.TextColor := LTextCol;
      TGroupTitleRenderer.PaintTitle(D2D, ClientRect, LParams);
    end;
  end;
end;

function TCustomGroupBox.TitleParams: TGroupTitleParams;
begin
  Result := Default(TGroupTitleParams);
  Result.Text := Caption;
  Result.Style := FTitleStyle;
  Result.Alignment := FCaptionAlignment;

  { 주의: 아무도 정하지 않은 제목은 HeaderFont 의 처음 값으로 그린다 — 컨트롤의 글꼴(system.font)과 다르다.
    색만 정했으면 글꼴은 상자의 것이다. }
  if not FontIsFresh(FHeaderFont, False) or not FontIsChosen then
  begin
    Result.FontName := FHeaderFont.Name;
    Result.FontSize := FHeaderFont.Size;
    Result.Bold := fsBold in FHeaderFont.Style;
  end
  else
  begin
    Result.FontName := Font.Name;
    Result.FontSize := Font.Size;
    Result.Bold := fsBold in Font.Style;
  end;

  Result.PPI := FCurrentPPI;

  if FHeaderHeight > 0 then
  begin
    Result.BandHeightPx := MulDiv(FHeaderHeight, FCurrentPPI, 96);
  end;
end;

function TCustomGroupBox.PaddingOf(AIndex: Integer): Integer;
begin
  { 값은 96DPI 논리라 여기서 스케일. }
  var LValue := case AIndex of
    0: FContentPadding.Left;
    1: FContentPadding.Top;
    2: FContentPadding.Right;
    else FContentPadding.Bottom;
  Result := MulDiv(LValue, FCurrentPPI, 96);
end;

procedure TCustomGroupBox.HeaderFontChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TCustomGroupBox.ContentPaddingChanged(ASender: TObject);
begin
  Realign;      // 자식 배치 영역이 바뀌므로 재배치
  Invalidate;
end;

procedure TCustomGroupBox.SetHeaderColor(AValue: TColor);
begin
  if FHeaderColor <> AValue then
  begin
    FHeaderColor := AValue;
    Invalidate;
  end;
end;

function TCustomGroupBox.IsHeaderFontStored: Boolean;
begin
  Result := not FontIsFresh(FHeaderFont);
end;

procedure TCustomGroupBox.SetHeaderFont(AValue: TFont);
begin
  FHeaderFont.Assign(AValue);
end;

procedure TCustomGroupBox.SetHeaderHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHeaderHeight <> AValue then
  begin
    FHeaderHeight := AValue;
    RecalcCaptionHeight;   { 띠와 클라이언트 여백을 같은 값으로 맞춘다 }
    Realign;
    Invalidate;
  end;
end;

procedure TCustomGroupBox.SetCaptionAlignment(AValue: TAlignment);
begin
  if FCaptionAlignment <> AValue then
  begin
    FCaptionAlignment := AValue;
    Invalidate;
  end;
end;

procedure TCustomGroupBox.BorderChanged(ASender: TObject);
begin
  { 굵기·표시가 바뀌어도 자식 배치 영역은 ContentPadding 이 정한다 — 다시 그리기만 한다. }
  Invalidate;
end;

procedure TCustomGroupBox.SetBorder(const AValue: TBorder);
begin
  FBorder.Assign(AValue);
end;

procedure TCustomGroupBox.SetTitleStyle(AValue: TGroupTitleStyle);
begin
  if FTitleStyle <> AValue then
  begin
    FTitleStyle := AValue;
    { 캡션 밴드 높이/자식 인셋이 달라질 수 있으므로 재계산 후 재배치한다. }
    RecalcCaptionHeight;
    Realign;
    Invalidate;
  end;
end;

function TCustomGroupBox.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TCustomGroupBox.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

procedure TCustomGroupBox.SetContentPadding(const AValue: TPadding);
begin
  FContentPadding.Assign(AValue);
end;

procedure TCustomGroupBox.SetLangKey(const AValue: string);
begin
  FLangKey := AValue;
  ApplyLanguage;
end;

procedure TCustomGroupBox.ThemeChanged;
begin
  Invalidate;
end;

procedure TCustomGroupBox.RecalcCaptionHeight;
begin
  { 주의: HeaderHeight 를 정했으면 그것이 캡션 높이다 — 그리는 띠(TitleParams.BandHeightPx)와
    자리를 비우는 높이(AdjustClientRect)가 <b>같은 값을 봐야</b> 한다. HeaderHeight 가
    띠만 바꾸고 클라이언트 여백은 자동 계산을 그대로 쓰면, 캡션을 좁혔을 때 그 아래가
    비어 보이고 넓혔을 때 자식이 캡션에 물린다. }
  if FHeaderHeight > 0 then
  begin
    var LFixed := MulDiv(FHeaderHeight, FCurrentPPI, 96);
    if LFixed <> FCaptionHeight then
    begin
      FCaptionHeight := LFixed;
      Realign;
      Invalidate;
    end;

    Exit;
  end;

  { Abs(Font.Height) 로 캡션 높이 추정 — Paint 시점과 동일 공식 }
  var LPad := MulDiv(GRP_CAPTION_PAD, FCurrentPPI, 96);
  var LNewH := Abs(Font.Height) + LPad * 2;
  var LMin := MulDiv(GRP_CAPTION_MIN, FCurrentPPI, 96);
  if LNewH < LMin then
  begin
    LNewH := LMin;
  end;

  if LNewH <> FCaptionHeight then
  begin
    FCaptionHeight := LNewH;
    Realign;
    Invalidate;
  end;
end;

procedure TCustomGroupBox.MetricsChanged;
begin
  inherited;
  RecalcCaptionHeight;
end;

procedure TCustomGroupBox.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  RecalcCaptionHeight;
end;

procedure TCustomGroupBox.Resize;
begin
  inherited;
  RecalcCaptionHeight;
end;

function TCustomGroupBox.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TCustomGroupBox.UIAName: string;
begin
  Result := UIACaptionName(Caption);
  if Result = '' then
  begin
    Result := Hint;
  end;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomGroupBox.UIAValue: string;
begin
  Result := '';
end;

function TCustomGroupBox.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TCustomGroupBox.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomGroupBox.UIAInvoke;
begin
  // 그룹박스는 Invoke 패턴 미지원 — 무동작.
end;

function TCustomGroupBox.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomGroupBox.UIAToggle;
begin
  // 그룹박스는 Toggle 패턴 미지원 — 무동작.
end;

function TCustomGroupBox.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomGroupBox.UIASetValue(const AValue: string);
begin
  // 그룹박스는 Value 패턴 미지원 — 무동작.
end;

function TCustomGroupBox.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TCustomGroupBox.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TCustomGroupBox.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TCustomGroupBox.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TCustomGroupBox.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCustomGroupBox.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomGroupBox.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCustomGroupBox.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCustomGroupBox.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCustomGroupBox.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCustomGroupBox.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

const
  CRadioItemH = 22;
  CRadioPadX = 8;
  { 주의: 더 이상 쓰지 않는다 — AdjustClientRect 의 위쪽 여백과 겹쳐 첫 항목만 밀려났다.
    상수를 지우지 않는 것은 밖에서 참조할 수 있어서다(값의 뜻만 여기 남긴다). }
  CRadioPadTop = 4;

{$ENDREGION}

{$REGION 'TRadioButtonGroup'}

constructor TRadioButtonGroup.Create(AOwner: TComponent);
begin
  inherited;

  FButtons := TObjectList<TRadioButton>.Create(False);
  FColumns := 1;
  FItems := TItems.Create(Self, TItem);
  FItems.OnChange := ItemsChanged;
  Width := 200;
  Height := 100;
end;

destructor TRadioButtonGroup.Destroy;
begin
  FButtons.Free;
  FreeAndNil(FItems);

  inherited;
end;

procedure TRadioButtonGroup.SetColumns(AValue: Integer);
begin
  if AValue < 1 then
    AValue := 1;

  if FColumns <> AValue then
  begin
    FColumns := AValue;
    ArrangeButtons;
  end;
end;

{ DFM 스트리밍용 Items 세터 — Assign 으로 컬렉션 내용을 복사한다.
  세터가 없으면 TWriter 가 tkClass 프로퍼티를 읽기 전용으로 보고 건너뛴다. }
function TRadioButtonGroup.IsItemsStored: Boolean;
begin
  Result := FItems.Count > 0;
end;

procedure TRadioButtonGroup.SetItems(AValue: TItems);
begin
  FItems.Assign(AValue);
end;

function TRadioButtonGroup.GetItemIndex: Integer;
begin
  Result := if Assigned(FItems) then FItems.FollowedIndex else -1;
end;

procedure TRadioButtonGroup.SetItemIndex(AValue: Integer);
begin
  if AValue < -1 then
    AValue := -1;

  if AValue >= FItems.Count then
    AValue := FItems.Count - 1;

  if GetItemIndex <> AValue then
  begin
    FItems.FollowedIndex := AValue;
    for var I := 0 to FButtons.Count - 1 do
      FButtons[I].Checked := (I = GetItemIndex);
  end;
end;

procedure TRadioButtonGroup.ItemsChanged(Sender: TObject; AItem: TCollectionItem);
begin
  UpdateButtons;
end;

procedure TRadioButtonGroup.UpdateButtons;
var
  LBtn: TRadioButton;
begin
  { 기존 버튼 제거 — OwnsObjects=False 이므로 명시 해제 }
  for var I := FButtons.Count - 1 downto 0 do
    FButtons[I].Free;
  FButtons.Clear;

  { 새 버튼 생성 }
  for var I := 0 to FItems.Count - 1 do
  begin
    LBtn := TRadioButton.Create(Self);
    LBtn.Parent := Self;
    LBtn.Caption := FItems[I].Caption;
    LBtn.Enabled := FItems[I].Enabled;
    LBtn.GroupIndex := 0;
    LBtn.Checked := (I = GetItemIndex);
    LBtn.Tag := I;
    LBtn.OnClick := ButtonClick;
    FButtons.Add(LBtn);
  end;

  ArrangeButtons;
end;

procedure TRadioButtonGroup.ArrangeButtons;
var
  LClientRect: TRect;
  LColW, LRow, LCol, LX, LY: Integer;
begin
  LClientRect := ClientRect;
  AdjustClientRect(LClientRect);

  var LItemH := MulDiv(CRadioItemH, FCurrentPPI, 96);
  var LPadX := MulDiv(CRadioPadX, FCurrentPPI, 96);

  LColW := LClientRect.Width div FColumns;

  { 주의: 위쪽에 여백을 <b>또</b> 더하지 않는다 — AdjustClientRect 가 이미 캡션 높이 + 안쪽
    여백만큼 Top 을 내려놓았다. 거기에 CRadioPadTop 을 얹으면 첫 항목만 유독 아래로
    밀려 위가 허전해 보인다. }

  { 주의: 줄 수가 많으면 마지막 줄이 그룹 아래 선을 넘어간다 — 아래쪽도 본다. 남은 높이에 맞춰 줄 높이를 줄여 안에 담는다(그래도 못 담을 만큼
    작으면 최소 높이에서 멈춘다 — 겹치더라도 테두리 밖으로는 나가지 않는다). }
  var LRows := (FButtons.Count + FColumns - 1) div FColumns;
  if (LRows > 0) and (LRows * LItemH > LClientRect.Height) then
  begin
    LItemH := LClientRect.Height div LRows;

    var LMinH := MulDiv(14, FCurrentPPI, 96);
    if LItemH < LMinH then
    begin
      LItemH := LMinH;
    end;
  end;

  for var I := 0 to FButtons.Count - 1 do
  begin
    LCol := I mod FColumns;
    LRow := I div FColumns;
    LX := LClientRect.Left + LCol * LColW + LPadX;
    LY := LClientRect.Top + LRow * LItemH;

    FButtons[I].SetBounds(LX, LY, LColW - LPadX * 2, LItemH);
  end;
end;

procedure TRadioButtonGroup.ButtonClick(Sender: TObject);
var
  LNewIndex: Integer;
begin
  LNewIndex := (Sender as TRadioButton).Tag;
  if GetItemIndex <> LNewIndex then
  begin
    FItems.FollowedIndex := LNewIndex;
    if Assigned(FOnChange) then
      FOnChange(Self);
  end;
end;

procedure TRadioButtonGroup.Resize;
begin
  inherited;
  ArrangeButtons;
end;

function TRadioButtonGroup.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TRadioButtonGroup.UIAName: string;
begin
  Result := UIACaptionName(Caption);
end;

function TRadioButtonGroup.UIAValue: string;
begin
  Result := '';
end;

function TRadioButtonGroup.UIASelectionKey: NativeInt;
begin
  Result := GetItemIndex;
end;

function TRadioButtonGroup.UIAPatterns: TUIAPatterns;
begin
  // 그룹 컨테이너 자체는 패턴 없음 — 자식 라디오가 SelectionItem 을 노출한다.
  Result := [];
end;

function TRadioButtonGroup.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TRadioButtonGroup.UIAInvoke;
begin
  // 컨테이너 — Invoke 대상 아님(no-op).
end;

function TRadioButtonGroup.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TRadioButtonGroup.UIAToggle;
begin
  // no-op.
end;

function TRadioButtonGroup.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TRadioButtonGroup.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TRadioButtonGroup.UIAElements: TUIAElements;
begin
  // 자식 라디오버튼(TRadioButton)이 각자 프로바이더로 노출되므로 내부 요소 스냅샷 불요.
  Result := nil;
end;

procedure TRadioButtonGroup.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TRadioButtonGroup.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TRadioButtonGroup.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TRadioButtonGroup.UIASelected: Boolean;
begin
  // 그룹 컨테이너는 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TRadioButtonGroup.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TRadioButtonGroup.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TRadioButtonGroup.UIARange: TUIARange;
begin
  // 라디오 그룹은 RangeValue 패턴 미지원 — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TRadioButtonGroup.UIARangeSetValue(const AValue: Double);
begin
  // 라디오 그룹은 RangeValue 패턴 미지원 — 무동작.
end;

function TRadioButtonGroup.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TRadioButtonGroup.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TCheckBox, TRadioButton, TGroupBox]);

end.
