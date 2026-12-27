/// <summary>
///   숫자 입력 칸 <see cref="TNumberEdit"/>: 정수, 실수, 통화, 자릿수가 많은 십진수.
/// </summary>
/// <remarks>
///   치는 동안 천 단위 구분 기호가 들어가고, 값은 십진수(<c>TDecimal</c>)로 오감에 오차가 없습니다. 빈 칸과 0 을 가르고,
///   계산기, 증감, 범위, 앞뒤 글, 붙여넣기를 갖추고 있습니다.
///   <para>기능은 모두 <see cref="TCustomNumberEdit"/> 에 있고 <see cref="TNumberEdit"/> 는 속성을 내보이기만 합니다.</para>
/// </remarks>
unit Vcl.NumberEdit;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Decimals,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.ButtonEdit,
  Vcl.Direct2D,       // Vcl.CalcEngine 앞 — TClipKind 의 ck* 가 TCalcKey 의 ck* 를 가린다
  Vcl.CalcEngine,
  Vcl.Calculator,
  Vcl.Edit,
  Vcl.Labels,
  Vcl.PopupControl,
  Vcl.ScrollController,
  Vcl.Style,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>칸이 담는 수의 종류.</summary>
  TNumberKind = (
    /// <summary>정수. <c>Int64</c> 의 범위 전부(19자리).</summary>
    nkInteger,
    /// <summary>실수. <c>Double</c> 이 정확히 담는 유효 숫자 15자리까지 칠 수 있습니다.</summary>
    nkFloat,
    /// <summary>통화. 소수 넷째 자리까지, <c>Currency</c> 의 범위 전부.</summary>
    nkCurrency,
    /// <summary>자릿수가 많은 십진수. 정수와 소수를 합쳐 64자리까지(<c>TBcd</c> 와 같습니다).</summary>
    nkDecimal
  );

  /// <summary>칸을 떠날 때 값이 범위를 벗어났으면 할 일.</summary>
  TNumberRangeAction = (
    /// <summary>값을 그대로 두고 오류로 보입니다(<c>ErrorText</c>).</summary>
    raShowError,
    /// <summary>가까운 끝값으로 바꿉니다. 코드가 넣는 값도 맞춥니다.</summary>
    raClamp
  );

  /// <summary>포커스가 없을 때 음수를 보이는 꼴.</summary>
  TNegativeStyle = (
    /// <summary><c>-1,234</c></summary>
    nsMinus,
    /// <summary><c>(1,234)</c></summary>
    nsParentheses
  );

  /// <summary>포커스가 없을 때 0 을 보이는 꼴.</summary>
  TZeroDisplay = (
    /// <summary>0</summary>
    zdZero,
    /// <summary>아무것도 보이지 않습니다. 값은 0 이고 빈 칸이 아닙니다.</summary>
    zdBlank,
    /// <summary><c>-</c></summary>
    zdDash
  );

  /// <summary>글자 하나로 큰 단위를 곱하는 키.</summary>
  TNumberUnitKeys = (
    /// <summary>없음.</summary>
    ukNone,
    /// <summary><c>k</c> 는 천, <c>m</c> 은 백만.</summary>
    ukThousands,
    /// <summary>천·만·억의 첫 자음 키(<c>c</c>, <c>a</c>, <c>d</c>). 한글 상태에서 치는 그 글자도 받습니다.</summary>
    ukKorean
  );

  /// <summary>복사한 글의 꼴.</summary>
  TNumberCopyFormat = (
    /// <summary>천 단위 구분 기호를 뺍니다: <c>1234.5</c>. 다른 프로그램이 수로 읽습니다.</summary>
    ncPlain,
    /// <summary>칸에 보이는 대로: <c>1,234.5</c>.</summary>
    ncAsShown
  );

  /// <summary>
  ///   숫자 입력 칸의 바탕. 기능은 모두 여기에 있고 속성은 <c>protected</c> 입니다.
  /// </summary>
  TCustomNumberEdit = class(TCustomEdit, IDropdownHost)
  private
    type
      TPart = (ptNone, ptUp, ptDown, ptCalculator);
      { nfDecimals: 소수가 많다, nfSize: 숫자가 많다, nfGroup: 천 단위 자리가 맞지 않다, nfForm: 수의 꼴이 아니다 }
      TFault = (nfNone, nfDecimals, nfSize, nfGroup, nfForm);
  private
    FAllowCalculator: Boolean;
    FAllowEmpty: Boolean;
    FAllowExpression: Boolean;
    { 마지막 알림 때 칸에 식이 들어 있었다 }
    FExpressionShown: Boolean;
    FAllowNegative: Boolean;
    FCalculator: TCalculator;
    FCopyFormat: TNumberCopyFormat;
    FDecimalPlaces: Integer;
    { 코드가 넣은 값과, 그것을 보이는 글. 글이 그대로인 동안 값은 이것이다 — 보이는 자릿수보다 소수가 많을 수 있다. }
    FExact: TDecimal;
    FExactText: string;
    FGroupChar: Char;
    FPointChar: Char;
    FHotPart: TPart;
    FPressedPart: TPart;
    FIncrement: Double;
    FPageIncrement: Double;
    FKeypadPoint: Boolean;      { 방금 눌린 키가 숫자 키패드의 소수점 }
    FLoadedValue: string;       { 폼을 읽는 동안의 ValueText }
    FLoadedValueSet: Boolean;
    FMax: TDecimal;
    FMaxText: string;
    FMin: TDecimal;
    FMinText: string;
    FNegativeStyle: TNegativeStyle;
    FNumberKind: TNumberKind;
    FPadDecimals: Boolean;
    FPlacing: Boolean;          { PutText 가 글을 넣는 중 — 다시 읽지 않는다 }
    FPrefix: string;
    FRangeAction: TNumberRangeAction;
    FReadingLabel: TCustomLabel;
    FReadingHint: Boolean;
    FRepeater: TScrollRepeater;
    FRepeatStep: Double;
    FRounding: TDecimalRounding;
    FShowCalculator: Boolean;
    { 이번에 연 계산기에서 무엇이든 눌렀는가 — 아니면 떠날 때 넣을 것이 없다(빈 칸이 0 이 되지 않는다) }
    FCalculatorUsed: Boolean;
    FShowSpinButtons: Boolean;
    { 고치기 전의 수 }
    FBeforeNumber: TDecimal;
    FStandingText: string;      { 마지막으로 받아들인 글 }
    { 칸의 글이 받을 수 없는 수일 때 그 까닭. 친 글은 그대로 두고, 값은 고칠 때까지 앞의 것이다 }
    FFault: TFault;
    { 천 단위 구분 기호를 사람이 쳤다 — 자리가 맞는지 본다. 1,5 는 15 가 아니다 }
    FOwnGroups: Boolean;
    FOwnCaret: Integer;
    FTyping: Boolean;           { ApplyTyped 가 DoChange 를 부른다 }
    { 숫자 뒤에 쳤지만 넣지 않은 기호와 그때의 글. 바로 숫자가 이어지면 함께 넣는다 — 12*3 이 123 이 되지 않게 }
    FHeld: Char;
    FHeldCaret: Integer;
    FHeldText: string;
    FHeldShown: string;
    FHeldShownCaret: Integer;
    FSuffix: string;
    FThousandSeparator: Boolean;
    FUnitKeys: TNumberUnitKeys;
    FUseCurrencySymbol: Boolean;
    FUseMouseWheel: Boolean;
    FUseNegativeColor: Boolean;
    FZeroDisplay: TZeroDisplay;

    { 글 ↔ 값 }
    function  Arrange(const AText: string; var ACaret: Integer): string;
    function  CanType(const AValue: TDecimal): Boolean;
    function  FitsKind(const AValue: TDecimal): Boolean;
    { 칸의 자릿수로 반올림해 적은 글 }
    function  FormatValue(const AValue: TDecimal): string;
    function  Shortened(const AValue: TDecimal): TDecimal;
    function  IsDigitChar(AChar: Char): Boolean; inline;
    function  PadPlaces: Integer;
    function  ReadShown(const AText: string; out AValue: TDecimal): Boolean;
    procedure SyncSeparators;

    { 식: = 로 시작하는 글. 값은 다 셈할 때까지 치기 전의 것이다 }
    function  InExpression: Boolean;
    function  ValueShown: string;
    function  ReadExpression(out AValue: TDecimal; out AError: string; out APosition: Integer): Boolean;
    procedure TypeExpression(const AText: string);
    procedure DropExpression;
    function  EnterFinishesExpression: Boolean;

    { 사람의 입력 }
    procedure ApplyTyped(AChar: Char);
    { 이 글을 수로 받지 못할 까닭 }
    function  FaultOf(const AText: string; AOwnGroups: Boolean; out AError: string): TFault;
    { 칸의 글이 아직 값이 아니다: 식이거나 받을 수 없는 수 }
    function  Unfinished: Boolean;
    procedure DropTyped;
    { 받지 않은 기호를 적어 둔다 }
    procedure Hold(AChar: Char; const AText: string; ACaret: Integer);
    { 사람이 준 수를 그대로 넣는다: 칸에 담기지 않으면 반올림하지 않고 틀린 채로 보인다. False: 넣지 않았다 }
    function  TakeNumber(const AValue: TDecimal): Boolean;
    procedure CloseCalculator;
    procedure CalculatorChanged(ASender: TObject);
    procedure Reformat;
    { 값은 그대로 두고 글의 꼴만 바꾼다 — 알리지 않고 실행 취소에도 남기지 않는다 }
    procedure Relabel(const AText: string);
    procedure PlaceValue(const AValue: TDecimal);
    function  Clamped(const AValue: TDecimal): TDecimal;
    procedure ToggleSign;
    procedure TypeChar(AChar: Char);
    procedure TypeSeparator(AChar: Char);
    function  TypeUnit(AChar: Char): Boolean;

    { 단추 }
    function  CalculatorButtonWidth: Integer;
    procedure DoRepeat(ASender: TObject);
    procedure PaintPartBackground(AD2D: TD2DCanvas; APart: TPart; const ARect: TRect; ACorners: TCornerFlags);
    function  PartAt(AX, AY: Integer): TPart;
    function  PartRect(APart: TPart): TRect;
    procedure SetHotPart(AValue: TPart);
    function  SpinButtonsWidth: Integer;

    { 앞뒤 글 }
    function  AffixWidth(const AText: string): Integer;
    procedure CurrencyAffixes(out APrefix, ASuffix: string);
    function  ShownPrefix: string;
    function  ShownSuffix: string;

    procedure UpdateReading;

    function  GetAsCurrency: Currency;
    function  GetAsFloat: Double;
    function  GetAsInteger: Int64;
    function  GetAsVariant: Variant;
    function  GetHasHiddenDecimals: Boolean;
    function  GetIsEmpty: Boolean;
    function  GetNumber: TDecimal;
    function  GetReading: string;
    function  GetValueText: string;
    function  IsIncrementStored: Boolean;
    function  IsPageIncrementStored: Boolean;
    procedure SetAllowEmpty(AValue: Boolean);
    procedure SetAllowExpression(AValue: Boolean);
    procedure SetAsCurrency(AValue: Currency);
    procedure SetAsFloat(const AValue: Double);
    procedure SetAsInteger(AValue: Int64);
    procedure SetAsVariant(const AValue: Variant);
    procedure SetDecimalPlaces(AValue: Integer);
    procedure SetMaxValue(const AValue: string);
    procedure SetMinValue(const AValue: string);
    procedure SetNegativeStyle(AValue: TNegativeStyle);
    procedure SetNumber(const AValue: TDecimal);
    procedure SetNumberKind(AValue: TNumberKind);
    procedure SetPadDecimals(AValue: Boolean);
    procedure SetPrefix(const AValue: string);
    procedure SetReadingHint(AValue: Boolean);
    procedure SetReadingLabel(AValue: TCustomLabel);
    procedure SetAllowCalculator(AValue: Boolean);
    procedure SetShowCalculator(AValue: Boolean);
    procedure SetShowSpinButtons(AValue: Boolean);
    procedure SetSuffix(const AValue: string);
    procedure SetThousandSeparator(AValue: Boolean);
    procedure SetUseCurrencySymbol(AValue: Boolean);
    procedure SetUseNegativeColor(AValue: Boolean);
    procedure SetValueText(const AValue: string);
    procedure SetZeroDisplay(AValue: TZeroDisplay);

    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure CMSCUIAExpand(var AMsg: TMessage); message CM_SCUIA_EXPAND;
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;
    function EnterIsForOpenList: Boolean; override;
  protected
    { 실제로 쓰는 종류·자릿수·범위. DB 판은 직접 준 것이 없으면 필드의 것을 준다. }
    function  EffectiveKind: TNumberKind; virtual;
    /// <summary>정해 준 소수 자릿수. 없으면 -1.</summary>
    function  DefinedPlaces: Integer; virtual;
    /// <summary>받는 소수 자릿수. <see cref="DecimalPlaces"/> 가 -1 이면 종류가 담는 만큼.</summary>
    function  EffectivePlaces: Integer;
    function  LowerBound(out AValue: TDecimal): Boolean; virtual;
    function  UpperBound(out AValue: TDecimal): Boolean; virtual;
    { 종류·자릿수가 바뀌었다 — 든 값을 새 규칙으로 다시 보인다. }
    procedure RulesChanged;
    function  IsValueTextStored: Boolean; virtual;

    { 코드가 값을 넣는 길: 글을 세우고 TextAssigned 와 같은 규칙으로 알린다 }
    procedure PutText(const AText: string);
    { 데이터에서 온 값을 보인다: 자릿수에 맞춰 보이되 범위로 바꾸지 않는다 }
    procedure LoadValue(const AValue: TDecimal);
    { 사람이 값을 바꾼 길: 실행 취소에 남기고 DoChange 를 거친다 }
    function  ChangeByUser(const AValue: TDecimal): Boolean;
    { 입력을 마무리한다: 꼴을 다듬고 범위를 본다. 칸을 떠날 때 부르고, 여러 번 불러도 같다 }
    procedure FinishInput;
    { 친 것을 값으로 한다: 식은 셈하고, 받을 수 없는 수는 False. 그때는 값과 글을 그대로 두고 까닭을 ErrorText 에
      적는다. ATell: 틀린 자리에 캐럿을 두고 말풍선으로도 알린다 }
    function  FinishTyped(ATell: Boolean): Boolean;
    { 사람이 넣는 값을 칸의 자릿수로 반올림한다. 담을 수 없으면 False }
    function  Accept(var AValue: TDecimal): Boolean;
    { 사람이 보는 글(붙여넣기, 보조기술, WM_SETTEXT)을 읽는다 }
    function  ReadText(const AText: string; out AValue: TDecimal): Boolean;
    function  RangeError: string;

    procedure AdjustTextColor(AState: TControlStyleState; var AColor: TColor); override;
    function  ClearButtonOnLeft: Boolean; override;
    function  ClipboardText: string; override;
    procedure Change; override;
    procedure DoChange; override;
    procedure DoEnter; override;
    procedure RememberBefore; override;
    procedure DoExit; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    function  GetEditContentRect: TRect; override;
    function  IsTextStored: Boolean; override;
    function  IsFilled: Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure PasteText(const AText: string); override;
    procedure PaintOverlay(AD2D: TD2DCanvas); override;
    function  RightReservedWidth: Integer; override;
    procedure SetMessageText(const AValue: string); override;
    function  ShownText: string; override;
    procedure TextAssigned; override;

    {$REGION 'IDropdownHost'}
    procedure AcceptDropdownValue(const AValue: string);
    procedure CloseDropdown;
    {$ENDREGION}

    /// <summary>계산기를 쓸지. 끄면 F4, Alt+아래, 단추 모두 없습니다. 단추만 숨기려면 <see cref="ShowCalculator"/> 를
    ///   끕니다.</summary>
    property AllowCalculator: Boolean read FAllowCalculator write SetAllowCalculator default True;
    /// <summary>빈 칸을 둘 수 있는지. 끄면 비워도 떠날 때 0 이 됩니다.</summary>
    property AllowEmpty: Boolean read FAllowEmpty write SetAllowEmpty default True;
    /// <summary>칸에 식을 칠 수 있는지. 빈 칸이나 전체를 고른 칸에서 <c>=</c> 를 치면 식이 되고(<c>=1200*3+500</c>),
    ///   Enter 나 Tab 을 누르거나 칸을 떠날 때 값이 됩니다.</summary>
    /// <remarks>셈은 <c>TMathExpression</c> 이 십진으로 합니다. 다 셈할 때까지 <see cref="Value"/> 는 치기 전의 값이고
    ///   <c>OnChange</c> 는 나지 않습니다. 틀린 식이면 값이 바뀌지 않고 까닭이 <c>ErrorText</c> 에 적힙니다. Esc 는 식을
    ///   버립니다.</remarks>
    property AllowExpression: Boolean read FAllowExpression write SetAllowExpression default True;
    /// <summary>사람이 음수를 넣을 수 있는지. 켜져 있으면 <c>-</c> 를 칠 때마다 부호가 뒤집힙니다. 꺼져 있으면 음수를 붙여
    ///   넣어도 받지 않습니다. 코드가 넣은 음수는 언제나 담깁니다.</summary>
    property AllowNegative: Boolean read FAllowNegative write FAllowNegative default True;
    /// <summary>복사한 글의 꼴. 기본은 천 단위 구분 기호를 뺀 글.</summary>
    property CopyFormat: TNumberCopyFormat read FCopyFormat write FCopyFormat default ncPlain;
    /// <summary>
    ///   소수 자릿수. -1(기본)이면 정하지 않습니다: 정수는 0, 통화는 4, 나머지는 종류가 담는 만큼 칠 수 있습니다.
    /// </summary>
    /// <remarks>사람이 이보다 긴 소수를 치거나 붙여 넣으면 그대로 두고 오류로 보이며, 고칠 때까지 값은 앞의 것입니다. 셈한 값은
    ///   <see cref="Rounding"/> 대로 반올림합니다. 코드나 데이터가 넣은 값은 줄여 보이기만 하고 그대로 담습니다(<see cref="HasHiddenDecimals"/>).</remarks>
    property DecimalPlaces: Integer read FDecimalPlaces write SetDecimalPlaces default -1;
    /// <summary>증감 단추와 Ctrl+위·아래가 바꾸는 크기. 0 이면 바꾸지 않습니다. 빈 칸은 0 에서 시작합니다.</summary>
    /// <remarks>Ctrl 없는 위·아래 화살표는 증감 단추(<see cref="ShowSpinButtons"/>)가 보이는 칸에서만 값을 바꿉니다. 다음 칸으로
    ///   가려고 누른 화살표가 금액을 바꾸지 않도록, 단추가 없는 칸은 그 키를 쓰지 않고 폼에 넘깁니다.</remarks>
    property Increment: Double read FIncrement write FIncrement stored IsIncrementStored;
    /// <summary>PageUp·PageDown 이 바꾸는 크기. 화살표처럼 증감 단추가 보이는 칸에서만 듣습니다.</summary>
    property PageIncrement: Double read FPageIncrement write FPageIncrement stored IsPageIncrementStored;
    /// <summary>가장 큰 값. 비우면 한도가 없습니다. 소수점은 로캘과 상관없이 <c>.</c> 입니다.</summary>
    property MaxValue: string read FMaxText write SetMaxValue;
    /// <summary>가장 작은 값. 비우면 한도가 없습니다. 소수점은 로캘과 상관없이 <c>.</c> 입니다.</summary>
    property MinValue: string read FMinText write SetMinValue;
    /// <summary>포커스가 없을 때 음수를 보이는 꼴.</summary>
    property NegativeStyle: TNegativeStyle read FNegativeStyle write SetNegativeStyle default nsMinus;
    /// <summary>담는 수의 종류.</summary>
    property NumberKind: TNumberKind read FNumberKind write SetNumberKind default nkInteger;
    /// <summary>모자란 소수 자리를 0 으로 채울지. <see cref="DecimalPlaces"/> 를 정한 칸과, 통화 칸의 로캘 자릿수에 듣습니다.</summary>
    property PadDecimals: Boolean read FPadDecimals write SetPadDecimals default True;
    /// <summary>수 앞에 보이는 글(<c>₩</c>, <c>$</c>). 값과 복사한 글에는 들지 않습니다.</summary>
    property Prefix: string read FPrefix write SetPrefix;
    /// <summary>칸을 떠날 때 값이 범위를 벗어났으면 할 일. 기본은 오류로 보이기.</summary>
    property RangeAction: TNumberRangeAction read FRangeAction write FRangeAction default raShowError;
    /// <summary>금액을 한글로 읽은 글(<see cref="Reading"/>)을 힌트로 보일지.</summary>
    property ReadingHint: Boolean read FReadingHint write SetReadingHint default False;
    /// <summary>금액을 한글로 읽은 글을 적어 둘 라벨.</summary>
    property ReadingLabel: TCustomLabel read FReadingLabel write SetReadingLabel;
    /// <summary>식과 계산기가 셈한 값이 자릿수를 넘을 때의 반올림 방식. 기본은 사사오입. 친 수는 반올림하지 않습니다.</summary>
    property Rounding: TDecimalRounding read FRounding write FRounding default drHalfUp;
    /// <summary>계산기를 여는 단추를 보일지. 꺼도 F4 와 Alt+아래로는 열립니다. 계산기를 아예 없애려면
    ///   <see cref="AllowCalculator"/> 를 끕니다.</summary>
    property ShowCalculator: Boolean read FShowCalculator write SetShowCalculator default True;
    /// <summary>위·아래 증감 단추. 켜면 위·아래 화살표와 PageUp·PageDown 도 값을 바꿉니다.</summary>
    property ShowSpinButtons: Boolean read FShowSpinButtons write SetShowSpinButtons default False;
    /// <summary>
    ///   수 뒤에 보이는 글(<c>원</c>, <c>%</c>, <c>kg</c>). 값과 복사한 글에는 들지 않습니다.
    /// </summary>
    /// <remarks><c>%</c> 도 보이기만 합니다: 10 을 친 칸은 10% 로 보이고 값은 10 입니다(0.1 이 아닙니다).</remarks>
    property Suffix: string read FSuffix write SetSuffix;
    /// <summary>천 단위 구분 기호를 넣을지. 기호는 로캘의 것입니다.</summary>
    property ThousandSeparator: Boolean read FThousandSeparator write SetThousandSeparator default True;
    /// <summary>글자 하나로 큰 단위를 곱하는 키. 1.5 를 치고 만 키를 누르면 15,000 입니다.</summary>
    property UnitKeys: TNumberUnitKeys read FUnitKeys write FUnitKeys default ukNone;
    /// <summary>로캘의 통화 기호를 로캘이 정한 자리에 보일지. <see cref="Prefix"/> 나 <see cref="Suffix"/> 를 주면 그것이
    ///   우선합니다.</summary>
    property UseCurrencySymbol: Boolean read FUseCurrencySymbol write SetUseCurrencySymbol default False;
    /// <summary>포커스가 있을 때 마우스 휠로 값을 바꿀지. 스크롤하다 값이 바뀌지 않도록 기본은 끔.</summary>
    property UseMouseWheel: Boolean read FUseMouseWheel write FUseMouseWheel default False;
    /// <summary>음수를 테마의 오류 색으로 보일지. 스타일시트의 <c>negative</c> 부분에 색이 있으면 그 색이고, 그때는 이 속성이
    ///   꺼져 있어도 듣습니다.</summary>
    property UseNegativeColor: Boolean read FUseNegativeColor write SetUseNegativeColor default False;
    /// <summary>포커스가 없을 때 0 을 보이는 꼴.</summary>
    property ZeroDisplay: TZeroDisplay read FZeroDisplay write SetZeroDisplay default zdZero;
    /// <summary>폼 파일에 담기는 값. 로캘과 상관없는 글(<c>-1234.5</c>)이고, 비우면 빈 칸입니다.</summary>
    property ValueText: string read GetValueText write SetValueText stored IsValueTextStored;
  public
    /// <summary><see cref="Vcl.Base.Controls.TControl.KeyHints"/> 참조.</summary>
    procedure KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc); override;
    /// <summary>치던 것을 값으로 확정한다(OnExit 없이). <see cref="TControl.FinishEdit"/> 참조.</summary>
    function FinishEdit: Boolean; override;
    /// <summary><see cref="Vcl.Base.Controls.TControl.InputUnread"/> 참조.</summary>
    function InputUnread(out AReason: string): Boolean; override;
    /// <summary>열린 계산기에서 친 것은 Enter 처럼 셈해 넣고 닫는다. 이 칸에 담기지 않는 값이면 머문다.</summary>
    function LeaveByKey: Boolean; override;
    /// <summary>증감 단추(<see cref="ShowSpinButtons"/>)가 없는 칸의 위·아래 화살표만 칸을 옮긴다.</summary>
    function ArrowsLeave: Boolean; override;
    /// <summary>고치기 전의 수로 되돌린다 — 보이지 않는 소수까지. <see cref="TControl.UndoEdit"/> 참조.</summary>
    function UndoEdit: Boolean; override;
    /// <summary><see cref="TControl.KeepEdit"/> 참조. 틀린 식이 남은 칸은 식을 치기 전을 그대로 기억한다.</summary>
    procedure KeepEdit; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>칸을 비웁니다. 빈 칸을 두지 않는 칸이면 0 이 됩니다.</summary>
    procedure Clear; override;
    /// <summary>글을 캐럿 자리에 넣습니다. 한 글자면 친 것처럼, 여러 글자면 붙여 넣은 것처럼 다룹니다. 수로 읽을 수 없으면
    ///   아무것도 하지 않습니다.</summary>
    procedure InsertText(const AStr: string); override;
    /// <summary>값을 <paramref name="ADelta"/> 만큼 바꿉니다(증감 단추와 같습니다). 범위를 넘지 않습니다.</summary>
    procedure Step(const ADelta: TDecimal);
    /// <summary>범위를 한 번에 정합니다. 한쪽만 정하려면 <c>MinValue</c> 나 <c>MaxValue</c> 를 씁니다.</summary>
    /// <exception cref="EArgumentException"><paramref name="AMin"/> 이 <paramref name="AMax"/> 보다 클 때.</exception>
    procedure SetRange(const AMin, AMax: TDecimal);
    /// <summary>범위를 없앱니다.</summary>
    procedure ClearRange;
    /// <summary>계산기를 엽니다. 읽기 전용이거나 <c>AllowCalculator</c> 가 꺼져 있으면 아무것도 하지 않습니다.</summary>
    procedure OpenCalculator;
    /// <summary>계산기가 열려 있는지.</summary>
    function  CalculatorOpen: Boolean;
    /// <summary>빈 칸이면 <paramref name="AEmpty"/>, 아니면 <see cref="Value"/>.</summary>
    function  ValueOr(const AEmpty: TDecimal): TDecimal;
    function  ValidateInput(out AError: string): Boolean; override;

    function  UIAPatterns: TUIAPatterns; override;
    function  UIAExpanded: Boolean; override;
    procedure UIAExpandSelf(const AExpand: Boolean); override;
    function  UIARange: TUIARange; override;
    procedure UIARangeSetValue(const AValue: Double); override;
    procedure UIASetValue(const AValue: string); override;

    /// <summary>숫자가 하나도 없는 칸인지. 0 을 넣은 칸은 비지 않았습니다.</summary>
    property IsEmpty: Boolean read GetIsEmpty;
    /// <summary>
    ///   값. 정수, <c>Currency</c>, <c>Double</c> 을 그대로 넣을 수 있고, 다른 타입으로 읽을 때는 <c>Value.ToCurrency</c> 나
    ///   <see cref="AsCurrency"/> 처럼 적습니다. 빈 칸은 0 으로 읽힙니다(가르려면 <see cref="IsEmpty"/>).
    /// </summary>
    /// <remarks>
    ///   넣은 값은 반올림하지 않습니다. 칸의 소수 자릿수보다 길면 줄여 보이고 <see cref="HasHiddenDecimals"/> 로 알리며, 사람이
    ///   고치지 않는 한 읽는 값도 그대로입니다. 비우려면 <see cref="Clear"/> 를 부릅니다.
    ///   <para>주의: 칸의 종류가 담을 수 없는 값(정수 칸에 소수, 범위 넘음)은 잘라 넣지 않고 예외를 낸다.</para>
    /// </remarks>
    /// <exception cref="ERangeError">칸의 종류가 담을 수 없을 때.</exception>
    property Value: TDecimal read GetNumber write SetNumber;
    /// <summary>
    ///   값에 칸이 보이지 않는 소수가 있는지. 1,234 로 보이는데 값은 1234.4 인 칸입니다.
    /// </summary>
    /// <remarks>보이는 대로 셈해야 하는 화면이면 <c>Edit.Value := Edit.Value.Round(0)</c> 로 맞춥니다.</remarks>
    property HasHiddenDecimals: Boolean read GetHasHiddenDecimals;
    /// <summary>정수로 읽고 씁니다.</summary>
    /// <exception cref="ERangeError">값에 소수가 있거나 <c>Int64</c> 의 범위를 넘을 때.</exception>
    property AsInteger: Int64 read GetAsInteger write SetAsInteger;
    /// <summary>실수로 읽고 씁니다. 넣을 때는 유효 숫자 15자리로 읽습니다.</summary>
    property AsFloat: Double read GetAsFloat write SetAsFloat;
    /// <summary>통화로 읽고 씁니다.</summary>
    /// <exception cref="ERangeError">소수가 넷째 자리를 넘거나 범위를 넘을 때.</exception>
    property AsCurrency: Currency read GetAsCurrency write SetAsCurrency;
    /// <summary>빈 칸은 <c>Null</c>. 정수는 <c>Int64</c>, 통화는 <c>Currency</c>, 실수는 <c>Double</c>, 십진수는 로캘과
    ///   상관없는 글입니다(<c>TBcd</c> 는 <c>Vcl.DbNumberEdit</c> 의 <c>AsBcd</c>).</summary>
    property AsVariant: Variant read GetAsVariant write SetAsVariant;
    /// <summary>값을 한글로 읽은 글: <c>일백이십삼만 사천오백</c>. 앞뒤 글이 원이나 ₩ 이면 뒤에 원이 붙습니다. 빈 칸이면 빈
    ///   글.</summary>
    property Reading: string read GetReading;
  end;

  /// <summary>
  ///   숫자 입력 칸. 정수가 기본이고, 실수나 통화는 <c>NumberKind</c> 만 고르면 됩니다.
  /// </summary>
  /// <remarks>
  ///   <code>
  ///   PriceEdit.NumberKind := nkCurrency;
  ///   PriceEdit.MinValue := '0';
  ///   PriceEdit.Value := 1234567;          // 1,234,567
  ///   if not PriceEdit.IsEmpty then
  ///     Total := PriceEdit.AsCurrency * Count;
  ///   </code>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TNumberEdit = class(TCustomNumberEdit)
  published
    property NumberKind;

    property Alignment default taRightJustify;
    property AllowCalculator;
    property AllowExpression;
    property AllowNegative;
    property CopyFormat;
    property DecimalPlaces;
    property ImeMode default imDisable;
    property Increment;
    property MaxValue;
    property MinValue;
    property NegativeStyle;
    property PadDecimals;
    property PageIncrement;
    property Prefix;
    property RangeAction;
    property ReadingHint;
    property ReadingLabel;
    property Rounding;
    property ShowCalculator;
    property ShowSpinButtons;
    property Suffix;
    property TabOrder;
    property TabStop;
    property ThousandSeparator;
    property UnitKeys;
    property UseCurrencySymbol;
    property UseMouseWheel;
    property UseNegativeColor;
    property ZeroDisplay;
    property ValueText;

    property OnChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.Hangul,
  System.Lang,
  System.Math,
  System.MathExpression,
  System.Variants,
  Vcl.Color,
  Vcl.Controls,
  Vcl.Forms,          { UsesKeyEntry }
  Vcl.Svg,
  Vcl.Themes;
{$ENDREGION}

resourcestring
  SNumberEditNoNumber = '"%s" is not a number';
  SNumberEditDoesNotFit = '%s does not fit in this field';
  SNumberEditBadRange = 'The lowest value is greater than the highest';

const
  { 생성자 기본값 — 이 값이면 폼 파일에 쓰지 않는다. 실수는 default 를 달 수 없어 stored 로 가른다. }
  CDefaultIncrement = 1;
  CDefaultPageIncrement = 10;
  { 계산기 그림의 크기(96DPI) }
  CCalculatorIcon = 16;

  { 종류마다의 자릿수 한도(정수와 소수를 합쳐) }
  CIntegerDigits = 19;
  CFloatDigits = 15;
  CCurrencyPlaces = 4;
  CDecimalDigits = 64;

  { 실수 칸에 자릿수를 정하지 않았을 때의 소수 자리 — 유효 숫자 한도가 먼저 걸린다 }
  CFloatPlaces = 300;

  { 통화 기호로 보고 떼는 글자들. 전각 달러·파운드·엔은 먼저 반각이 된다. }
  CCurrencySigns = '₩$€£¥￦￡￥원';

  { 숫자 사이에 오면 수가 아니게 되는 기호 }
  CHeldSigns = '+-*/×÷,.';

  { 나눗셈의 몫은 이 자릿수에서 끊긴다 }
  CQuotientDigits = 40;
  { 끊긴 몫이 든 셈을 맞추는 유효 숫자. 1/3*3 이 1 이 된다. }
  CShownDigits = 28;

  { 앞뒤 글과 수 사이의 틈(96DPI) }
  CAffixGap = 3;

{ 빈칸으로 보는 글자. 천 단위를 줄바꿈 없는 빈칸으로 가르는 로캘이 있다. }
function IsBlank(AChar: Char): Boolean;
begin
  Result := (AChar <= ' ') or (AChar = #$00A0) or (AChar = #$202F) or (AChar = #$2009) or (AChar = #$3000) or
    (AChar = #$FEFF) or (AChar = #$200B);
end;

{ 전각 글자는 반각으로, 유니코드의 뺄셈 기호는 '-' 로. }
function HalfWidth(AChar: Char): Char;
begin
  Result := AChar;
  if (AChar >= #$FF01) and (AChar <= #$FF5E) then
  begin
    Result := Char(Ord(AChar) - $FEE0);
  end
  else
  if AChar = #$2212 then
  begin
    Result := '-';
  end;
end;

{$REGION 'TCustomNumberEdit: 생성'}

constructor TCustomNumberEdit.Create(AOwner: TComponent);
begin
  inherited;

  FAllowEmpty := True;
  FAllowExpression := True;
  FAllowNegative := True;
  FDecimalPlaces := -1;
  FIncrement := CDefaultIncrement;
  FPageIncrement := CDefaultPageIncrement;
  FPadDecimals := True;
  FRounding := drHalfUp;
  FAllowCalculator := True;
  FShowCalculator := True;
  FThousandSeparator := True;

  SyncSeparators;

  Alignment := taRightJustify;
  ImeMode := imDisable;

  FRepeater := TScrollRepeater.Create(Self);
  FRepeater.OnRepeat := DoRepeat;
end;

destructor TCustomNumberEdit.Destroy;
begin
  { 타이머가 도는 중에 컨트롤이 사라지면 콜백이 죽은 객체를 건드린다 — inherited 보다 먼저 멈춘다. }
  FreeAndNil(FRepeater);

  inherited;
end;

procedure TCustomNumberEdit.Loaded;
begin
  inherited;

  if FLoadedValueSet then
  begin
    FLoadedValueSet := False;
    SetValueText(FLoadedValue);
  end
  else
  if not FAllowEmpty and GetIsEmpty then
  begin
    SetNumber(0);
  end;

  UpdateReading;
end;

procedure TCustomNumberEdit.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FReadingLabel) then
  begin
    FReadingLabel := nil;
  end;
end;

{$ENDREGION}

{$REGION 'TCustomNumberEdit: 규칙'}

function TCustomNumberEdit.EffectiveKind: TNumberKind;
begin
  Result := FNumberKind;
end;

function TCustomNumberEdit.DefinedPlaces: Integer;
begin
  Result := FDecimalPlaces;
end;

function TCustomNumberEdit.EffectivePlaces: Integer;
begin
  case EffectiveKind of
    nkInteger:
      Result := 0;

    nkCurrency:
      Result := CCurrencyPlaces;

    nkFloat:
      Result := CFloatPlaces;
  else
    Result := CDecimalDigits;
  end;

  var LDefined := DefinedPlaces;
  if LDefined >= 0 then
  begin
    Result := System.Math.Min(Result, LDefined);
  end;
end;

function TCustomNumberEdit.PadPlaces: Integer;
begin
  Result := 0;
  if not FPadDecimals then
  begin
    Exit;
  end;

  if DefinedPlaces >= 0 then
  begin
    Result := EffectivePlaces;
  end
  else
  if EffectiveKind = nkCurrency then
  begin
    { 통화 칸은 로캘의 자릿수까지 채운다: 원은 0, 달러는 2 }
    Result := System.Math.Min(FormatSettings.CurrencyDecimals, CCurrencyPlaces);
  end;
end;

function TCustomNumberEdit.FitsKind(const AValue: TDecimal): Boolean;
begin
  var LWhole: Int64;
  var LAmount: Currency;

  case EffectiveKind of
    nkInteger:
      Result := AValue.TryToInt64(LWhole);

    nkCurrency:
      Result := AValue.TryToCurrency(LAmount);

    nkFloat:
      Result := AValue.IntegerDigits <= CFloatPlaces;
  else
    Result := AValue.IntegerDigits + AValue.Decimals <= CDecimalDigits;
  end;
end;

function TCustomNumberEdit.CanType(const AValue: TDecimal): Boolean;
begin
  { 실수는 Double 이 정확히 담는 자릿수까지만 치게 한다 }
  Result := FitsKind(AValue) and ((EffectiveKind <> nkFloat) or (AValue.SignificantDigits <= CFloatDigits));
end;

function TCustomNumberEdit.Shortened(const AValue: TDecimal): TDecimal;
begin
  { 소수가 자릿수나 유효 숫자의 한도를 넘으면 그만큼 반올림한다. 정수 부분은 줄이지 않는다 — 다른 수가 된다. }
  var LPlaces := EffectivePlaces;
  var LKind := EffectiveKind;
  if (LKind = nkFloat) and (AValue.SignificantDigits > CFloatDigits) then
  begin
    LPlaces := System.Math.Min(LPlaces, AValue.Decimals - (AValue.SignificantDigits - CFloatDigits));
  end
  else
  if LKind = nkDecimal then
  begin
    LPlaces := System.Math.Min(LPlaces, CDecimalDigits - AValue.IntegerDigits);
  end;

  LPlaces := System.Math.Max(LPlaces, 0);
  Result := if AValue.Decimals > LPlaces then AValue.Round(LPlaces, FRounding) else AValue;
end;

function TCustomNumberEdit.Accept(var AValue: TDecimal): Boolean;
begin
  AValue := Shortened(AValue);
  Result := CanType(AValue);
end;

function TCustomNumberEdit.LowerBound(out AValue: TDecimal): Boolean;
begin
  AValue := FMin;
  Result := FMinText <> '';
end;

function TCustomNumberEdit.UpperBound(out AValue: TDecimal): Boolean;
begin
  AValue := FMax;
  Result := FMaxText <> '';
end;

function TCustomNumberEdit.Clamped(const AValue: TDecimal): TDecimal;
begin
  Result := AValue;

  var LBound: TDecimal;
  if LowerBound(LBound) and (Result < LBound) then
  begin
    Result := LBound;
  end;

  if UpperBound(LBound) and (Result > LBound) then
  begin
    Result := LBound;
  end;
end;

function TCustomNumberEdit.RangeError: string;
begin
  Result := '';
  if GetIsEmpty then
  begin
    Exit;
  end;

  var LMin, LMax: TDecimal;
  var LHasMin := LowerBound(LMin);
  var LHasMax := UpperBound(LMax);
  var LValue := GetNumber;
  if not ((LHasMin and (LValue < LMin)) or (LHasMax and (LValue > LMax))) then
  begin
    Exit;
  end;

  if LHasMin and LHasMax then
  begin
    Result := Format(SLangDef('input.range', '%s 이상 %s 이하로 입력하십시오.'), [FormatValue(LMin), FormatValue(LMax)]);
  end
  else
  if LHasMin then
  begin
    Result := Format(SLangDef('input.range.min', '%s 이상으로 입력하십시오.'), [FormatValue(LMin)]);
  end
  else
  begin
    Result := Format(SLangDef('input.range.max', '%s 이하로 입력하십시오.'), [FormatValue(LMax)]);
  end;
end;

procedure TCustomNumberEdit.RulesChanged;
begin
  if [csLoading, csDestroying] * ComponentState <> [] then
  begin
    Exit;
  end;

  if not GetIsEmpty then
  begin
    var LValue := GetNumber;
    if not FitsKind(LValue) then
    begin
      raise ERangeError.CreateFmt(SNumberEditDoesNotFit, [LValue.ToString]);
    end;

    if FRangeAction = raClamp then
    begin
      LValue := Clamped(LValue);
    end;

    PlaceValue(LValue);
  end;

  ClearRuleError;
  UpdateReading;
  Invalidate;
end;

{$ENDREGION}

{$REGION 'TCustomNumberEdit: 글과 값'}

function TCustomNumberEdit.IsDigitChar(AChar: Char): Boolean;
begin
  Result := (AChar >= '0') and (AChar <= '9');
end;

procedure TCustomNumberEdit.SyncSeparators;
begin
  var LPoint := FormatSettings.DecimalSeparator;
  if (LPoint < ' ') or IsDigitChar(LPoint) or (LPoint = '-') then
  begin
    LPoint := '.';
  end;

  var LGroup := FormatSettings.ThousandSeparator;
  if (LGroup < ' ') or IsDigitChar(LGroup) or (LGroup = '-') or (LGroup = LPoint) then
  begin
    LGroup := if LPoint = ',' then '.' else ',';
  end;

  if (LPoint = FPointChar) and (LGroup = FGroupChar) then
  begin
    Exit;
  end;

  { 옛 기호로 치던 것은 새 기호로 읽으면 다른 수가 된다 }
  DropTyped;

  { 이미 든 글은 옛 기호로 읽고 새 기호로 쓴다 }
  var LText := '';
  for var I := 1 to Length(FText) do
  begin
    if FText[I] = FPointChar then
    begin
      LText := LText + LPoint;
    end
    else
    if FText[I] <> FGroupChar then
    begin
      LText := LText + FText[I];
    end;
  end;

  FPointChar := LPoint;
  FGroupChar := LGroup;

  if LText <> '' then
  begin
    var LCaret := FCaret;
    var LExact := (FExactText <> '') and (FText = FExactText);
    Relabel(Arrange(LText, LCaret));
    if LExact then
    begin
      FExactText := FText;
    end;
  end;
end;

function TCustomNumberEdit.FormatValue(const AValue: TDecimal): string;
begin
  Result := Shortened(AValue).ToText(PadPlaces, FPointChar, if FThousandSeparator then FGroupChar else #0);
end;

function TCustomNumberEdit.ReadShown(const AText: string; out AValue: TDecimal): Boolean;
begin
  var LPlain := '';
  for var I := 1 to Length(AText) do
  begin
    if AText[I] = FPointChar then
    begin
      LPlain := LPlain + '.';
    end
    else
    if AText[I] <> FGroupChar then
    begin
      LPlain := LPlain + AText[I];
    end;
  end;

  { 치는 중의 글: '12.' 은 12, '-' 는 아직 수가 아니다 }
  if LPlain.EndsWith('.') then
  begin
    SetLength(LPlain, Length(LPlain) - 1);
  end;

  Result := TDecimal.TryParse(LPlain, AValue);
end;

function TCustomNumberEdit.Arrange(const AText: string; var ACaret: Integer): string;
begin
  { 부호, 정수 부분, 소수 부분으로 가르면서 캐럿 왼쪽에 각각 몇 자가 있는지 센다 }
  var LNegative := False;
  var LPoint := False;
  var LWhole := '';
  var LFraction := '';
  var LWholeLeft := 0;
  var LFractionLeft := 0;
  var LPointLeft := False;
  var LSignLeft := False;

  for var I := 1 to Length(AText) do
  begin
    var LChar := AText[I];
    var LLeft := I <= ACaret;

    if LChar = '-' then
    begin
      LNegative := True;
      LSignLeft := LSignLeft or LLeft;
    end
    else
    if (LChar = FPointChar) and not LPoint then
    begin
      LPoint := True;
      LPointLeft := LLeft;
    end
    else
    if IsDigitChar(LChar) then
    begin
      if LPoint then
      begin
        LFraction := LFraction + LChar;
        LFractionLeft := LFractionLeft + Ord(LLeft);
      end
      else
      begin
        LWhole := LWhole + LChar;
        LWholeLeft := LWholeLeft + Ord(LLeft);
      end;
    end;
  end;

  { 앞의 0 은 뗀다(007 은 7). 정수 부분이 없는 소수에는 0 을 붙인다(.5 는 0.5). }
  while (Length(LWhole) > 1) and (LWhole[1] = '0') do
  begin
    Delete(LWhole, 1, 1);
    LWholeLeft := System.Math.Max(0, LWholeLeft - 1);
  end;

  if (LWhole = '') and LPoint then
  begin
    LWhole := '0';
    LWholeLeft := 1;
  end;

  Result := if LNegative then '-' else '';
  ACaret := if LSignLeft or (LWholeLeft > 0) then Length(Result) else 0;

  for var I := 1 to Length(LWhole) do
  begin
    if FThousandSeparator and (I > 1) and ((Length(LWhole) - I + 1) mod 3 = 0) then
    begin
      Result := Result + FGroupChar;
    end;

    Result := Result + LWhole[I];
    if I = LWholeLeft then
    begin
      ACaret := Length(Result);
    end;
  end;

  if LPoint then
  begin
    Result := Result + FPointChar;
    if LPointLeft then
    begin
      ACaret := Length(Result) + LFractionLeft;
    end;

    Result := Result + LFraction;
  end;
end;

procedure TCustomNumberEdit.Reformat;
begin
  var LCaret := FCaret;
  var LArranged := Arrange(FText, LCaret);
  if LArranged = FText then
  begin
    Exit;
  end;

  FText := LArranged;
  FCaret := LCaret;
  Deselect;
  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomNumberEdit.Relabel(const AText: string);
begin
  FFault := nfNone;
  FOwnGroups := False;
  FStandingText := AText;
  if FText = AText then
  begin
    Exit;
  end;

  FText := AText;
  FCaret := EnsureRange(FCaret, 0, Length(FText));
  Deselect;
  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomNumberEdit.PutText(const AText: string);
begin
  ClearRuleError;

  var LOuter := FPlacing;
  FPlacing := True;
  try
    FFault := nfNone;
    FOwnGroups := False;
    FStandingText := AText;
    Text := AText;
  finally
    FPlacing := LOuter;
  end;
end;

procedure TCustomNumberEdit.PlaceValue(const AValue: TDecimal);
begin
  var LText := FormatValue(AValue);
  if InExpression then
  begin
    ClearRuleError;
    FExpressionShown := False;
  end
  else
  if FFault <> nfNone then
  begin
    ClearRuleError;
    Relabel(FStandingText);
  end;

  { 값은 그대로이고 꼴만 바뀌면(0 채우기, 구분 기호) 알리지 않는다 }
  if not GetIsEmpty and (GetNumber = AValue) then
  begin
    Relabel(LText);
    FExact := AValue;
    FExactText := LText;

    Exit;
  end;

  { 알리기 전에 적어 둔다 — OnChange 의 처리기가 정확한 값을 읽는다 }
  FExact := AValue;
  FExactText := LText;

  if FText = LText then
  begin
    { 보이지 않는 소수만 바뀌었다. 값은 바뀌었으니 알린다. }
    ClearRuleError;
    inherited TextAssigned;
  end
  else
  begin
    PutText(LText);
  end;
end;

procedure TCustomNumberEdit.TextAssigned;
begin
  if FPlacing or (csDestroying in ComponentState) then
  begin
    inherited;

    Exit;
  end;

  { 코드가 Text 에 직접 넣은 글. 수가 아니면 원래 글로 되돌리고 알린다. }
  var LText := FText;
  FText := FStandingText;
  FCaret := EnsureRange(FCaret, 0, Length(FText));

  if LText.Trim = '' then
  begin
    if FAllowEmpty then
    begin
      PutText('');
    end
    else
    begin
      SetNumber(0);
    end;

    Exit;
  end;

  var LValue: TDecimal;
  if not ReadText(LText, LValue) then
  begin
    raise EConvertError.CreateFmt(SNumberEditNoNumber, [LText]);
  end;

  SetNumber(LValue);
end;

function TCustomNumberEdit.ReadText(const AText: string; out AValue: TDecimal): Boolean;

  { 앞이나 뒤의 글을 뗀다 }
  procedure Strip(var AFrom: string; const AWhat: string);
  begin
    if AWhat = '' then
    begin
      Exit;
    end;

    if AFrom.StartsWith(AWhat, True) then
    begin
      AFrom := AFrom.Substring(Length(AWhat)).Trim;
    end;

    if AFrom.EndsWith(AWhat, True) then
    begin
      AFrom := AFrom.Substring(0, Length(AFrom) - Length(AWhat)).Trim;
    end;
  end;

  procedure StripSigns(var AFrom: string);
  begin
    while (AFrom <> '') and (Pos(AFrom[1], CCurrencySigns) > 0) do
    begin
      AFrom := AFrom.Substring(1).Trim;
    end;

    while (AFrom <> '') and (Pos(AFrom[Length(AFrom)], CCurrencySigns) > 0) do
    begin
      AFrom := AFrom.Substring(0, Length(AFrom) - 1).Trim;
    end;
  end;

begin
  AValue := 0;
  SyncSeparators;

  { 전각은 반각으로, 온갖 빈칸은 빈칸 하나로 }
  var LText := '';
  for var I := 1 to Length(AText) do
  begin
    LText := LText + (if IsBlank(AText[I]) then ' ' else HalfWidth(AText[I]));
  end;

  LText := LText.Trim;

  { 부호와 괄호와 통화 기호는 순서가 섞여 온다: -₩1,234  ₩-1,234  (₩1,234)  ₩(1,234)원 }
  var LNegative := False;
  for var LPass := 1 to 2 do
  begin
    Strip(LText, ShownPrefix.Trim);
    Strip(LText, ShownSuffix.Trim);
    Strip(LText, FormatSettings.CurrencyString.Trim);
    StripSigns(LText);

    if LNegative then
    begin
      Break;
    end;

    if (Length(LText) > 2) and (LText[1] = '(') and (LText[Length(LText)] = ')') then
    begin
      LNegative := True;
      LText := LText.Substring(1, Length(LText) - 2).Trim;
    end
    else
    if LText.StartsWith('-') then
    begin
      LNegative := True;
      LText := LText.Substring(1).Trim;
    end
    else
    if LText.EndsWith('-') then
    begin
      LNegative := True;
      LText := LText.Substring(0, Length(LText) - 1).Trim;
    end;
  end;

  { 남은 글은 숫자로 시작해 숫자로 끝나야 한다. 부호가 또 있으면 수가 아니다. }
  if (LText = '') or (LText[1] = '-') or (LText[1] = '+') and (Length(LText) = 1) then
  begin
    Exit(False);
  end;

  { 천 단위를 빈칸으로 가르는 로캘: 온갖 빈칸이 구분 기호로 온다 }
  if IsBlank(FGroupChar) then
  begin
    LText := LText.Replace(' ', FGroupChar);
  end;

  var LSettings := FormatSettings;
  LSettings.DecimalSeparator := FPointChar;
  LSettings.ThousandSeparator := FGroupChar;
  Result := TDecimal.TryParse(LText, AValue, LSettings);

  if Result and LNegative then
  begin
    AValue := -AValue;
  end;
end;

function TCustomNumberEdit.GetIsEmpty: Boolean;
begin
  Result := True;

  var LText := ValueShown;
  for var I := 1 to Length(LText) do
  begin
    if IsDigitChar(LText[I]) then
    begin
      Exit(False);
    end;
  end;
end;

function TCustomNumberEdit.GetHasHiddenDecimals: Boolean;
begin
  var LValue := GetNumber;
  Result := LValue <> Shortened(LValue);
end;

function TCustomNumberEdit.GetNumber: TDecimal;
begin
  var LText := ValueShown;
  if (FExactText <> '') and (LText = FExactText) then
  begin
    Exit(FExact);
  end;

  if not ReadShown(LText, Result) then
  begin
    Result := 0;
  end;
end;

procedure TCustomNumberEdit.SetNumber(const AValue: TDecimal);
begin
  SyncSeparators;

  { 정수 칸에 소수를 넣는 것은 자릿수를 다듬는 일이 아니라 틀린 대입이다 }
  if not FitsKind(AValue) then
  begin
    raise ERangeError.CreateFmt(SNumberEditDoesNotFit, [AValue.ToString]);
  end;

  var LValue := AValue;
  if FRangeAction = raClamp then
  begin
    LValue := Clamped(LValue);
  end;

  PlaceValue(LValue);
end;

procedure TCustomNumberEdit.LoadValue(const AValue: TDecimal);
begin
  SyncSeparators;
  ClearRuleError;

  { 칸의 종류와 맞지 않는 데이터도 그대로 들고 있는다 — 보여 주다 예외를 내거나 값을 바꾸지 않는다 }
  PlaceValue(AValue);
end;

function TCustomNumberEdit.GetAsInteger: Int64;
begin
  Result := GetNumber.ToInt64;
end;

procedure TCustomNumberEdit.SetAsInteger(AValue: Int64);
begin
  SetNumber(AValue);
end;

function TCustomNumberEdit.GetAsFloat: Double;
begin
  Result := GetNumber.ToDouble;
end;

procedure TCustomNumberEdit.SetAsFloat(const AValue: Double);
begin
  SetNumber(AValue);
end;

function TCustomNumberEdit.GetAsCurrency: Currency;
begin
  Result := GetNumber.ToCurrency;
end;

procedure TCustomNumberEdit.SetAsCurrency(AValue: Currency);
begin
  SetNumber(AValue);
end;

function TCustomNumberEdit.GetAsVariant: Variant;
begin
  if GetIsEmpty then
  begin
    Exit(Null);
  end;

  case EffectiveKind of
    nkInteger:
      Result := GetAsInteger;

    nkFloat:
      Result := GetAsFloat;

    nkCurrency:
      Result := GetAsCurrency;
  else
    Result := GetNumber.ToString;
  end;
end;

procedure TCustomNumberEdit.SetAsVariant(const AValue: Variant);
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    SetValueText('');

    Exit;
  end;

  case VarType(AValue) and varTypeMask of
    varSmallint, varInteger, varShortInt, varByte, varWord, varLongWord, varInt64:
      SetNumber(Int64(AValue));

    varUInt64:
      SetNumber(UInt64(AValue));

    varCurrency:
      SetNumber(Currency(AValue));

    varSingle, varDouble:
      SetNumber(Double(AValue));
  else
    { 글과, TBcd 를 담은 배리언트 }
    SetValueText(VarToStr(AValue));
  end;
end;

function TCustomNumberEdit.GetValueText: string;
begin
  if FLoadedValueSet then
  begin
    Exit(FLoadedValue);
  end;

  Result := if GetIsEmpty then '' else GetNumber.ToString;
end;

procedure TCustomNumberEdit.SetValueText(const AValue: string);
begin
  { 폼을 읽는 동안에는 종류와 자릿수가 아직 다 오지 않았다 }
  if csLoading in ComponentState then
  begin
    FLoadedValue := AValue;
    FLoadedValueSet := True;

    Exit;
  end;

  if AValue.Trim <> '' then
  begin
    SetNumber(TDecimal.Parse(AValue.Trim));
  end
  else
  if FAllowEmpty then
  begin
    PutText('');
  end
  else
  begin
    SetNumber(0);
  end;
end;

function TCustomNumberEdit.IsValueTextStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, GetValueText = '');
end;

function TCustomNumberEdit.IsTextStored: Boolean;
begin
  Result := False;
end;

function TCustomNumberEdit.ValueOr(const AEmpty: TDecimal): TDecimal;
begin
  Result := if GetIsEmpty then AEmpty else GetNumber;
end;

{$ENDREGION}

{$REGION 'TCustomNumberEdit: 식'}

function TCustomNumberEdit.InExpression: Boolean;
begin
  Result := FText.StartsWith('=');
end;

function TCustomNumberEdit.ValueShown: string;
begin
  Result := if Unfinished then FStandingText else FText;
end;

function TCustomNumberEdit.Unfinished: Boolean;
begin
  Result := InExpression or (FFault <> nfNone);
end;

function TCustomNumberEdit.FaultOf(const AText: string; AOwnGroups: Boolean; out AError: string): TFault;
begin
  AError := '';
  Result := nfNone;

  var LPoint := False;
  var LDigits := False;
  var LGrouped := False;
  var LMisplaced := False;
  var LRun := 0;    { 정수 부분에서 마지막 구분 기호 뒤의 숫자 }

  for var I := (if AText.StartsWith('-') then 2 else 1) to Length(AText) do
  begin
    var LChar := AText[I];
    if IsDigitChar(LChar) then
    begin
      LDigits := True;
      LRun := LRun + Ord(not LPoint);
    end
    else
    if (LChar = FPointChar) and not LPoint then
    begin
      LPoint := True;
    end
    else
    if (LChar = FGroupChar) and not LPoint then
    begin
      LMisplaced := LMisplaced or (LGrouped and (LRun <> 3)) or (LRun < 1) or (LRun > 3);
      LGrouped := True;
      LRun := 0;
    end
    else
    { 우리가 넣은 쉼표 앞에 소수점을 쳤으면 다듬을 때 없어진다 }
    if (LChar <> FGroupChar) or AOwnGroups then
    begin
      Result := nfForm;
    end;
  end;

  if (Result = nfNone) and AOwnGroups and (LMisplaced or (LGrouped and (LRun <> 3))) then
  begin
    Result := nfGroup;
  end;

  if Result <> nfNone then
  begin
    AError := SLangDef('input.pattern', '형식이 맞지 않습니다.');

    Exit;
  end;

  { 부호나 소수점만 있는 글은 아직 빈 칸이다 }
  if not LDigits then
  begin
    Exit;
  end;

  var LValue: TDecimal;
  var LRead := ReadShown(AText, LValue);
  if LRead and (LValue.Decimals > EffectivePlaces) then
  begin
    AError := TooManyDecimals(EffectivePlaces);

    Exit(nfDecimals);
  end;

  if LRead and CanType(LValue) then
  begin
    Exit;
  end;

  Result := nfSize;
  if EffectiveKind in [nkFloat, nkDecimal] then
  begin
    AError := Format(SLangDef('input.digits', '숫자는 %d자리까지 입력하십시오.'),
      [if EffectiveKind = nkFloat then CFloatDigits else CDecimalDigits]);
  end
  else
  begin
    AError := SLangDef('input.toolarge', '값이 너무 큽니다.');
  end;
end;

function TCustomNumberEdit.ReadExpression(out AValue: TDecimal; out AError: string; out APosition: Integer): Boolean;
begin
  AError := '';
  APosition := 0;

  var LSettings := FormatSettings;
  LSettings.DecimalSeparator := FPointChar;
  LSettings.ThousandSeparator := FGroupChar;

  { = 자리를 빈칸으로 둔다 — 오류가 말하는 자리가 칸에 보이는 글의 자리다 }
  var LError: TMathError;
  Result := TMathExpression.TryEvaluate(' ' + FText.Substring(1), LSettings, AValue, LError);
  if not Result then
  begin
    AError := LError.Text;
    APosition := LError.Position;

    Exit;
  end;

  if (AValue.SignificantDigits >= CQuotientDigits) and ((Pos('/', FText) > 0) or (Pos('÷', FText) > 0)) then
  begin
    AValue := AValue.RoundSignificant(CShownDigits);
  end;

  { 셈하지 않고 적기만 한 수는 친 수다 — 반올림하지 않는다 }
  var LPlain: TDecimal;
  if ReadText(FText.Substring(1), LPlain) and (LPlain.Decimals > EffectivePlaces) then
  begin
    AError := TooManyDecimals(EffectivePlaces);

    Exit(False);
  end;

  { 친 수와 같은 차례: 칸의 자릿수로 반올림하고, 담기는지와 부호를 본다. 범위는 칸을 떠날 때 본다. }
  if not Accept(AValue) then
  begin
    AError := SLangDef('input.toolarge', '값이 너무 큽니다.');
  end
  else
  if AValue.IsNegative and not FAllowNegative then
  begin
    AError := Format(SLangDef('input.range.min', '%s 이상으로 입력하십시오.'), [FormatValue(0)]);
  end;

  Result := AError = '';
end;

procedure TCustomNumberEdit.DropExpression;
begin
  if InExpression then
  begin
    DropTyped;
  end;
end;

procedure TCustomNumberEdit.DropTyped;
begin
  if not Unfinished then
  begin
    Exit;
  end;

  { 값은 그대로였다 — 알리지 않는다. Ctrl+Z 로는 치던 것이 돌아온다. }
  ClearRuleError;
  HideRequiredWarning;
  PushUndo(0);
  FExpressionShown := False;
  Relabel(FStandingText);
end;

function TCustomNumberEdit.FinishTyped(ATell: Boolean): Boolean;
begin
  Result := True;
  if FFault <> nfNone then
  begin
    { 끝에 친 쉼표 뒤에 아무것도 없으면 그 앞이 수다 }
    var LError: string;
    var LText := FText;
    if (FFault = nfGroup) and LText.EndsWith(FGroupChar) then
    begin
      SetLength(LText, Length(LText) - 1);
    end;

    var LFault := FaultOf(LText, FOwnGroups, LError);
    if LFault = nfNone then
    begin
      ReplaceTextByUser(LText);

      Exit;
    end;

    SetRuleError(LError);
    if ATell then
    begin
      MoveCaret(Length(FText), False);
      TellReason(LError);
    end;

    Exit(False);
  end;

  if not InExpression then
  begin
    Exit;
  end;

  { = 만 친 것은 아직 아무것도 하지 않은 것이다 }
  if FText.Substring(1).Trim = '' then
  begin
    DropExpression;

    Exit;
  end;

  var LValue: TDecimal;
  var LError: string;
  var LPosition: Integer;
  if not ReadExpression(LValue, LError, LPosition) then
  begin
    SetRuleError(LError);

    if ATell then
    begin
      if LPosition > 0 then
      begin
        MoveCaret(LPosition - 1, False);
      end;

      TellReason(LError);
    end;

    Exit(False);
  end;

  if not GetIsEmpty and (GetNumber = LValue) then
  begin
    DropExpression;
  end
  else
  begin
    ReplaceTextByUser(FormatValue(LValue));
  end;

  MoveCaret(Length(FText), False);
end;

procedure TCustomNumberEdit.TypeExpression(const AText: string);
begin
  var LText := FText;
  var LCaret := FCaret;
  if HasSel then
  begin
    LCaret := SelLo;
    Delete(LText, SelLo + 1, SelHi - SelLo);
  end;

  { = 는 식의 맨 앞에 남는다 }
  if InExpression and not AText.StartsWith('=') then
  begin
    if not LText.StartsWith('=') then
    begin
      LText := '=' + LText;
    end;

    LCaret := System.Math.Max(LCaret, 1);
  end;

  Insert(AText, LText, LCaret + 1);
  if (Length(LText) > MathMaxLength) or not LText.StartsWith('=') then
  begin
    Exit;
  end;

  PushUndo(if HasSel or (Length(AText) > 1) then 0 else 1);
  FText := LText;
  FCaret := LCaret + Length(AText);
  Deselect;
  EnsureCaretVisible;
  Invalidate;
  DoChange;
end;

function TCustomNumberEdit.EnterFinishesExpression: Boolean;
begin
  { KeyEntry 를 켠 폼은 Enter 와 Esc 로 FinishEdit 와 UndoEdit 를 부르고, 격자는 제 편집기의 키를 스스로 본다 }
  Result := InExpression and FStandalone and not UsesKeyEntry(Self);

  var LAround: Vcl.Base.Controls.TControl := Self;
  while Result and (LAround <> nil) do
  begin
    Result := not (LAround is TCustomControl) or (TCustomControl(LAround).EnterAction <> eaNext);
    LAround := LAround.Parent;
  end;
end;

procedure TCustomNumberEdit.KeepEdit;
begin
  if not Unfinished then
  begin
    inherited;
  end;
end;

function TCustomNumberEdit.IsFilled: Boolean;
begin
  Result := not Unfinished and inherited IsFilled;
end;

{$ENDREGION}

{$REGION 'TCustomNumberEdit: 입력'}

procedure TCustomNumberEdit.InsertText(const AStr: string);
begin
  if IsReadOnly or (AStr = '') then
  begin
    Exit;
  end;

  SyncSeparators;

  if Length(AStr) = 1 then
  begin
    TypeChar(HalfWidth(AStr[1]));
  end
  else
  begin
    PasteText(AStr);
  end;
end;

procedure TCustomNumberEdit.TypeChar(AChar: Char);
begin
  { 전체를 고른 채 치면 새로 시작한다 }
  var LWhole := HasSel and (SelHi - SelLo = Length(FText));
  if InExpression and not LWhole then
  begin
    { 소수점의 규칙은 수를 칠 때와 같다 }
    if (FKeypadPoint and ((AChar = '.') or (AChar = ','))) or ((AChar = '.') and (FGroupChar <> '.')) then
    begin
      AChar := FPointChar;
    end;

    FKeypadPoint := False;
    TypeExpression(AChar);

    Exit;
  end;

  if (AChar = '=') and FAllowExpression and (LWhole or not HasSel and (FCaret = 0)) then
  begin
    TypeExpression(AChar);

    Exit;
  end;

  if IsDigitChar(AChar) then
  begin
    ApplyTyped(AChar);

    Exit;
  end;

  if (AChar = '-') and (FFault <> nfForm) then
  begin
    ToggleSign;

    Exit;
  end;

  if FFault = nfForm then
  begin
    { 이미 수의 꼴이 아니다 — 고칠 때까지 친 대로 적는다 }
    if (AChar = FPointChar) or (AChar = FGroupChar) or (Pos(AChar, CHeldSigns) > 0) then
    begin
      ApplyTyped(AChar);
    end;

    Exit;
  end;

  { 소수점: 로캘의 글자, 숫자 키패드의 점, 그리고 이 로캘에서 다른 뜻이 없는 '.' }
  var LKeypad := FKeypadPoint;
  FKeypadPoint := False;
  if (AChar = FPointChar) or (LKeypad and ((AChar = '.') or (AChar = ','))) or
    ((AChar = '.') and (FGroupChar <> '.')) then
  begin
    TypeSeparator(FPointChar);

    Exit;
  end;

  if AChar = FGroupChar then
  begin
    TypeSeparator(FGroupChar);

    Exit;
  end;

  if TypeUnit(AChar) then
  begin
    Exit;
  end;

  if not HasSel and (Pos(AChar, CHeldSigns) > 0) then
  begin
    Hold(AChar, FText, FCaret);
  end;
end;

procedure TCustomNumberEdit.TypeSeparator(AChar: Char);
begin
  { 이미 있는 기호 앞에서 치면 그 뒤로 넘어가고, 바로 뒤에서 또 치면 한 번 친 것이다 }
  if not HasSel and (FCaret < Length(FText)) and (FText[FCaret + 1] = AChar) then
  begin
    MoveCaret(FCaret + 1, False);
  end
  else
  if HasSel or (FCaret = 0) or (FText[FCaret] <> AChar) then
  begin
    { 숫자 앞의 천 단위 구분 기호는 뜻이 없다 }
    if (AChar = FPointChar) or not HasSel and (FCaret > 0) and IsDigitChar(FText[FCaret]) then
    begin
      ApplyTyped(AChar);
    end;
  end;
end;

procedure TCustomNumberEdit.Hold(AChar: Char; const AText: string; ACaret: Integer);
begin
  if (ACaret = 0) or not IsDigitChar(AText[ACaret]) then
  begin
    Exit;
  end;

  FHeld := AChar;
  FHeldText := AText;
  FHeldCaret := ACaret;
  FHeldShown := FText;
  FHeldShownCaret := FCaret;
end;

procedure TCustomNumberEdit.ApplyTyped(AChar: Char);
begin
  var LText := FText;
  var LCaret := FCaret;
  if (FHeld <> #0) and not HasSel and (FText = FHeldShown) and (FCaret = FHeldShownCaret) then
  begin
    LText := FHeldText;
    LCaret := FHeldCaret + 1;
    Insert(FHeld, LText, LCaret);
  end;

  FHeld := #0;

  { 구분 기호를 친 뒤 다른 곳으로 옮겨 고치면 자리를 다시 우리가 맞춘다 }
  var LOwnGroups := FOwnGroups and ((FFault <> nfNone) or not HasSel and (FCaret = FOwnCaret));
  if HasSel then
  begin
    LOwnGroups := LOwnGroups and (SelHi - SelLo < Length(FText));
    LCaret := SelLo;
    Delete(LText, SelLo + 1, SelHi - SelLo);
  end;

  { 부호 앞에는 아무것도 들어갈 수 없다 }
  if LText.StartsWith('-') then
  begin
    LCaret := System.Math.Max(LCaret, 1);
  end;

  Insert(AChar, LText, LCaret + 1);
  Inc(LCaret);
  if Length(LText) > MathMaxLength then
  begin
    Exit;
  end;

  LOwnGroups := LOwnGroups or (AChar = FGroupChar);
  var LError: string;
  if not LOwnGroups and (FaultOf(LText, False, LError) <> nfForm) then
  begin
    LText := Arrange(LText, LCaret);
  end;

  if LText = FText then
  begin
    { '0' 앞에 친 0 같은 것 — 바뀌지 않았다 }
    MoveCaret(LCaret, False);

    Exit;
  end;

  PushUndo(if HasSel then 0 else 1);
  FText := LText;
  FCaret := LCaret;
  Deselect;
  EnsureCaretVisible;
  Invalidate;
  FOwnGroups := LOwnGroups;
  FOwnCaret := LCaret;
  FTyping := True;
  DoChange;
end;

function TCustomNumberEdit.TakeNumber(const AValue: TDecimal): Boolean;
begin
  if AValue.IsNegative and not FAllowNegative then
  begin
    Exit(False);
  end;

  if (AValue.Decimals <= EffectivePlaces) and CanType(AValue) then
  begin
    Exit(ChangeByUser(AValue));
  end;

  Result := True;
  var LCaret := 0;
  FOwnGroups := False;
  ReplaceTextByUser(Arrange(AValue.ToText(0, FPointChar), LCaret));
  MoveCaret(Length(FText), False);
end;

procedure TCustomNumberEdit.ToggleSign;
begin
  { 숫자 끝에 친 - 는 부호를 바꾸지만, 숫자가 이어지면 부호가 아니었다: 12-5 는 -125 가 아니다 }
  var LTyped := FText;
  var LTypedCaret := FCaret;
  var LAtEnd := not HasSel and (FCaret = Length(FText));

  if not FAllowNegative then
  begin
    TellReason(Format(SLangDef('input.range.min', '%s 이상으로 입력하십시오.'), [FormatValue(0)]));
    if LAtEnd then
    begin
      Hold('-', LTyped, LTypedCaret);
    end;

    Exit;
  end;

  { 전체를 고른 채 치면 새로 시작한다 — 포커스를 받자마자 -5 를 치는 사람이 있다 }
  var LFresh := HasSel and (SelHi - SelLo = Length(FText));
  if not LFresh and FText.StartsWith('-') then
  begin
    var LCaret := System.Math.Max(0, FCaret - 1);
    PushUndo(0);
    FText := FText.Substring(1);
    FCaret := LCaret;
  end
  else
  begin
    PushUndo(0);
    if LFresh then
    begin
      DeleteSelection;
    end;

    FText := '-' + FText;
    Inc(FCaret);
  end;

  Deselect;
  EnsureCaretVisible;
  Invalidate;

  { OnChange 의 처리기가 이 칸을 없앨 수 있다 }
  var LAlive := FAlive;
  DoChange;

  if LAlive.Alive and LAtEnd then
  begin
    Hold('-', LTyped, LTypedCaret);
  end;
end;

function TCustomNumberEdit.TypeUnit(AChar: Char): Boolean;
begin
  var LFactor: Int64 := 0;

  case FUnitKeys of
    ukThousands:
      begin
        if (AChar = 'k') or (AChar = 'K') then
        begin
          LFactor := 1000;
        end
        else
        if (AChar = 'm') or (AChar = 'M') then
        begin
          LFactor := 1000000;
        end;
      end;

    ukKorean:
      begin
        if (AChar = 'c') or (AChar = 'C') or (AChar = 'ㅊ') or (AChar = '천') then
        begin
          LFactor := 1000;
        end
        else
        if (AChar = 'a') or (AChar = 'A') or (AChar = 'ㅁ') or (AChar = '만') then
        begin
          LFactor := 10000;
        end
        else
        if (AChar = 'd') or (AChar = 'D') or (AChar = 'ㅇ') or (AChar = '억') then
        begin
          LFactor := 100000000;
        end;
      end;
  end;

  { 정수 칸에서도 1.5만 은 15000 이다 }
  var LNumber: TDecimal := 0;
  if FFault = nfDecimals then
  begin
    Result := (LFactor > 0) and ReadShown(FText, LNumber);
  end
  else
  begin
    Result := (LFactor > 0) and not GetIsEmpty and not Unfinished;
    LNumber := Shortened(GetNumber);
  end;

  if Result then
  begin
    TakeNumber(LNumber * LFactor);
  end;
end;

function TCustomNumberEdit.ChangeByUser(const AValue: TDecimal): Boolean;
begin
  var LValue := AValue;
  if (LValue.IsNegative and not FAllowNegative) or not Accept(LValue) then
  begin
    Exit(False);
  end;

  Result := True;
  if (FText = FormatValue(LValue)) and (FFault = nfNone) then
  begin
    { 보이는 그 수를 넣었다 — 숨은 소수가 있었으면 이제 없다 }
    if GetNumber <> LValue then
    begin
      PushUndo(0);
      DoChange;
    end;
  end
  else
  begin
    ReplaceTextByUser(FormatValue(LValue));
  end;

  MoveCaret(Length(FText), False);
end;

procedure TCustomNumberEdit.PasteText(const AText: string);
begin
  if IsReadOnly then
  begin
    Exit;
  end;

  { 식의 가운데에 붙이거나, 식을 칸 전체에 붙인다. 붙인 식도 Enter 나 Tab 을 눌러야 셈한다. }
  var LWhole := (FText = '') or HasSel and (SelHi - SelLo = Length(FText));
  if FAllowExpression and (InExpression and not LWhole or LWhole and AText.Trim.StartsWith('=')) then
  begin
    var LPart := '';
    for var I := 1 to Length(AText) do
    begin
      LPart := LPart + (if IsBlank(AText[I]) then ' ' else HalfWidth(AText[I]));
    end;

    if LPart.Trim <> '' then
    begin
      TypeExpression(LPart.Trim);
    end;

    Exit;
  end;

  if AText.Trim = '' then
  begin
    Exit;
  end;

  { 받지 않은 까닭을 알린다 — 앞의 값이 남은 줄 모르고 지나가지 않게 }
  var LValue: TDecimal;
  if not ReadText(AText, LValue) then
  begin
    TellReason(SLangDef('input.pattern', '형식이 맞지 않습니다.'));

    Exit;
  end;

  if LValue.IsNegative and not FAllowNegative then
  begin
    TellReason(Format(SLangDef('input.range.min', '%s 이상으로 입력하십시오.'), [FormatValue(0)]));

    Exit;
  end;

  var LCaret := if HasSel then SelLo else FCaret;
  var LRest := FText;
  if HasSel then
  begin
    Delete(LRest, SelLo + 1, SelHi - SelLo);
  end;

  { 남는 숫자가 없으면 붙인 수가 곧 값이다 }
  var LKept := False;
  for var I := 1 to Length(LRest) do
  begin
    LKept := LKept or IsDigitChar(LRest[I]);
  end;

  if not LKept then
  begin
    { 반올림하지 않는다: 자릿수를 넘으면 붙인 그대로 보이고 떠날 때 막는다 }
    TakeNumber(LValue);

    Exit;
  end;

  { 가운데에 끼웠다: 이어 붙인 글이 여전히 수일 때만 받는다 }
  var LPiece := LValue.ToText(0, FPointChar);
  var LText := LRest.Substring(0, LCaret) + LPiece + LRest.Substring(LCaret);
  if (LPiece.StartsWith('-') and ((LCaret > 0) or LRest.StartsWith('-'))) or
    (not LPiece.StartsWith('-') and (LCaret = 0) and LRest.StartsWith('-')) or
    ((Pos(FPointChar, LPiece) > 0) and (Pos(FPointChar, LRest) > 0)) then
  begin
    TellReason(SLangDef('input.pattern', '형식이 맞지 않습니다.'));

    Exit;
  end;

  Inc(LCaret, Length(LPiece));
  var LOwnGroups := FOwnGroups and (FFault <> nfNone);
  var LError: string;
  if not LOwnGroups and (FaultOf(LText, False, LError) <> nfForm) then
  begin
    LText := Arrange(LText, LCaret);
  end;

  if (LText = FText) or (Length(LText) > MathMaxLength) then
  begin
    Exit;
  end;

  PushUndo(0);
  FText := LText;
  FCaret := LCaret;
  Deselect;
  EnsureCaretVisible;
  Invalidate;
  DoChange;
end;

procedure TCustomNumberEdit.DoChange;
begin
  HideRequiredWarning;
  FHeld := #0;

  { 되돌린 글이 우리가 적는 꼴이 아니면 사람이 구분 기호를 친 글이었다 }
  var LCaret := 0;
  var LOwnGroups := FOwnGroups and (FTyping or (FFault <> nfNone)) or
    Restoring and (Arrange(FText, LCaret) <> FText);
  var LFaultBefore := FFault;
  FTyping := False;
  FFault := nfNone;

  if FExpressionShown and not InExpression and (FText <> '') and (FText <> FStandingText) then
  begin
    { = 를 지웠다. 남은 글이 수가 아니면 = 를 되돌린다 }
    var LReason: string;
    if FaultOf(FText, True, LReason) <> nfNone then
    begin
      FText := '=' + FText;
      Inc(FCaret);
    end;
  end;

  if InExpression then
  begin
    { 값은 아직 그대로다 — OnChange 의 처리기가 식을 수로 읽지 않게 알리지 않는다 }
    FOwnGroups := False;
    FExpressionShown := True;
    ClearRuleError;
    Invalidate;

    Exit;
  end;

  if FExpressionShown then
  begin
    FExpressionShown := False;
    if FText = FStandingText then
    begin
      { 실행 취소로 식을 치기 전에 돌아왔다 — 셈한 값이 같은 글로 보이는 것은 숨은 소수가 없어진 것이라 알린다 }
      if CanRedo or (FExactText <> FText) then
      begin
        ClearRuleError;

        Exit;
      end;
    end;
  end;

  { 지우기·잘라내기·실행 취소가 모두 이 한 곳을 지난다. 받을 수 없는 수는 친 그대로 두고 값은 바꾸지 않는다 — 숫자를
    버리면 남은 숫자의 자리가 바뀐다. 까닭은 바로 보이고, 칸을 떠나려 할 때 막는다. }
  var LError: string;
  FFault := FaultOf(FText, LOwnGroups, LError);
  FOwnGroups := LOwnGroups and (FOwnGroups or (FFault <> nfNone));

  { 알리기 전에 다듬는다 — OnChange 의 처리기가 읽을 때 이미 온전한 글이어야 한다 }
  if not LOwnGroups and (FFault <> nfForm) then
  begin
    Reformat;
  end;

  if FFault <> nfNone then
  begin
    FModified := True;

    { 쉼표 뒤의 세 자리를 치는 중일 수 있다 — 떠날 때 본다 }
    if FFault = nfGroup then
    begin
      ClearRuleError;
    end
    else
    begin
      SetRuleError(LError);
      if LFaultBefore in [nfNone, nfGroup] then
      begin
        MessageBeep(MB_ICONWARNING);
      end;
    end;

    Invalidate;

    Exit;
  end;

  { 사람이 같은 글을 다시 쳤다면 보이는 그 수를 넣은 것이다. 실행 취소로 돌아온 글이면(다시 실행할 것이 남는다) 원래
    값도 함께 돌아온 것이다. }
  if (FText = FExactText) and not CanRedo then
  begin
    FExactText := '';
  end;

  FStandingText := FText;
  ClearRuleError;

  inherited;
end;

procedure TCustomNumberEdit.Change;
begin
  UpdateReading;

  inherited;
end;

procedure TCustomNumberEdit.Clear;
begin
  inherited;

  if not FAllowEmpty then
  begin
    ReplaceTextByUser(FormatValue(Clamped(0)));
  end;
end;

procedure TCustomNumberEdit.FinishInput;
begin
  if [csLoading, csDestroying] * ComponentState <> [] then
  begin
    Exit;
  end;

  SyncSeparators;

  if not FinishTyped(False) then
  begin
    Exit;
  end;

  if GetIsEmpty then
  begin
    { 부호나 소수점만 남은 칸은 값이 아니다 }
    if not FAllowEmpty then
    begin
      ReplaceTextByUser(FormatValue(Clamped(0)));
    end
    else
    if FText <> '' then
    begin
      ReplaceTextByUser('');
    end;

    Exit;
  end;

  var LValue := GetNumber;
  if (FRangeAction = raClamp) and not IsReadOnly then
  begin
    var LInside := Clamped(LValue);
    if LInside <> LValue then
    begin
      LValue := LInside;
      ReplaceTextByUser(FormatValue(LValue));
    end;
  end;

  { 0 채우기, -0 다듬기는 값이 그대로다 — 알리지 않는다 }
  PlaceValue(LValue);

  if (FRangeAction = raShowError) and ((ErrorText = '') or (ErrorText = RuleError)) then
  begin
    SetRuleError(RangeError);
  end;
end;

function TCustomNumberEdit.ValidateInput(out AError: string): Boolean;
begin
  if not FinishTyped(False) then
  begin
    var LExpressionName := ValidationDisplayName;
    AError := if LExpressionName = '' then RuleError else LExpressionName + ': ' + RuleError;

    Exit(False);
  end;

  { 부호만 친 칸은 빈 칸이다 }
  if (FText <> '') and GetIsEmpty then
  begin
    FinishInput;
  end;

  Result := inherited ValidateInput(AError);
  if not Result then
  begin
    Exit;
  end;

  var LRangeError := RangeError;
  if LRangeError <> '' then
  begin
    var LName := ValidationDisplayName;
    AError := if LName = '' then LRangeError else LName + ': ' + LRangeError;
    Result := False;
  end;
end;

procedure TCustomNumberEdit.DoEnter;
begin
  SyncSeparators;

  inherited;
end;

function TCustomNumberEdit.FinishEdit: Boolean;
begin
  { 손대지 않은 칸은 범위 밖의 값이어도 그대로 둔다 }
  if Vcl.Base.Controls.FinishingInPlace and not BeforeKept and not Unfinished and not CalculatorOpen then
  begin
    Exit(inherited FinishEdit);
  end;

  Result := LeaveByKey;
  if Result then
  begin
    FinishInput;
    Result := inherited FinishEdit;
  end;
end;

function TCustomNumberEdit.InputUnread(out AReason: string): Boolean;
begin
  Result := not IsReadOnly and not FinishTyped(False);
  AReason := if Result then RuleError else '';
end;

function TCustomNumberEdit.ArrowsLeave: Boolean;
begin
  Result := not FShowSpinButtons and not CalculatorOpen;
end;

procedure TCustomNumberEdit.RememberBefore;
begin
  if not BeforeKept then
  begin
    FBeforeNumber := GetNumber;
  end;

  inherited;
end;

function TCustomNumberEdit.UndoEdit: Boolean;
begin
  if InExpression then
  begin
    DropExpression;
    SelectAll;

    Exit(True);
  end;

  var LNumber := FBeforeNumber;
  Result := inherited UndoEdit;

  if Result and not GetIsEmpty and (GetNumber <> LNumber) and (FormatValue(LNumber) = FText) then
  begin
    FExact := LNumber;
    FExactText := FText;
  end;
end;

function TCustomNumberEdit.LeaveByKey: Boolean;
begin
  if CalculatorOpen then
  begin
    var LPopup := FCalculator.Parent as TPopupControl;
    if FCalculatorUsed then
    begin
      FCalculator.TypeKey(#13);
      if not LPopup.Closing then
      begin
        Exit(False);
      end;
    end;

    LPopup.CloseAtOnce;
  end;

  Result := FinishTyped(True) and inherited LeaveByKey;
end;

procedure TCustomNumberEdit.CalculatorChanged(ASender: TObject);
begin
  FCalculatorUsed := True;
end;

procedure TCustomNumberEdit.DoExit;
begin
  FinishInput;

  inherited;
end;

procedure TCustomNumberEdit.SetMessageText(const AValue: string);
begin
  var LValue: TDecimal;
  if AValue.Trim = '' then
  begin
    inherited SetMessageText('');
  end
  else
  if ReadText(AValue, LValue) then
  begin
    { 칸에 담기지 않는 수는 친 것처럼 그대로 보인다 }
    var LCaret := 0;
    inherited SetMessageText(if (LValue.Decimals <= EffectivePlaces) and CanType(LValue) then FormatValue(LValue)
      else Arrange(LValue.ToText(0, FPointChar), LCaret));
  end;
end;

procedure TCustomNumberEdit.KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc);
begin
  if FAllowCalculator and not IsReadOnly then
  begin
    AAdd(VK_F4, SLangDef('fieldkey.calculator', '계산기'));
  end;
end;

function TCustomNumberEdit.EnterIsForOpenList: Boolean;
begin
  Result := CalculatorOpen;
end;

procedure TCustomNumberEdit.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;

  { 계산기가 열려 있는 동안 Enter 와 Esc 는 폼의 기본·취소 단추가 아니라 계산기의 것이다 }
  if ((AMsg.CharCode = VK_RETURN) or (AMsg.CharCode = VK_ESCAPE)) and (CalculatorOpen or EnterFinishesExpression) then
  begin
    AMsg.Result := 1;
  end;
end;

procedure TCustomNumberEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  FKeypadPoint := Key = VK_DECIMAL;
  if (Key >= VK_PRIOR) and (Key <= VK_DOWN) then
  begin
    FHeld := #0;
  end;

  if CalculatorOpen then
  begin
    { 글자는 KeyPress 가 계산기로 넘긴다 }
    if (Key = VK_ESCAPE) or (Key = VK_F4) then
    begin
      CloseCalculator;
      Key := 0;
    end
    else
    if Key = VK_DELETE then
    begin
      FCalculator.PressKey(ckClearEntry);
      Key := 0;
    end
    else
    if (Key <> VK_TAB) and ([ssCtrl, ssAlt] * Shift = []) then
    begin
      Key := 0;
    end;

    if Key = 0 then
    begin
      Exit;
    end;
  end;

  if InExpression and ((Key = VK_RETURN) or (Key = VK_ESCAPE)) and EnterFinishesExpression then
  begin
    { 값만 보인다. 저장이나 닫기는 한 번 더 눌러야 한다. }
    if Key = VK_ESCAPE then
    begin
      TakeBackEdit;
    end
    else
    if FinishTyped(True) then
    begin
      SelectAll;
    end;

    Key := 0;

    Exit;
  end;

  if FAllowCalculator and not IsReadOnly and
    (((Key = VK_F4) and (Shift = [])) or ((Key = VK_DOWN) and (Shift = [ssAlt]))) then
  begin
    Key := 0;
    OpenCalculator;

    Exit;
  end;

  { 증감 단추가 없는 칸의 화살표는 칸을 옮기려는 손이다 — 값을 바꾸지 않고 폼에 넘긴다. Ctrl 은 바꾸겠다는 뜻이 분명하다. }
  var LPlainStep := (Shift = []) and FShowSpinButtons;
  if (LPlainStep or (Shift = [ssCtrl])) and not IsReadOnly then
  begin
    var LStep := 0.0;
    case Key of
      VK_UP:
        LStep := FIncrement;

      VK_DOWN:
        LStep := -FIncrement;

      VK_PRIOR:
        LStep := if LPlainStep then FPageIncrement else 0;

      VK_NEXT:
        LStep := if LPlainStep then -FPageIncrement else 0;
    end;

    if LStep <> 0 then
    begin
      Key := 0;
      Step(LStep);

      Exit;
    end;
  end;

  { Delete 가 구분 기호를 만나면 그 뒤의 숫자를 지운다 — 기호만 지우면 다시 생겨 아무 일도 없는 것처럼 보인다.
    소수점은 뒤에 숫자가 있으면 지우지 않고 넘어간다: 12.34 가 말없이 1,234 가 되지 않게. }
  if (Key = VK_DELETE) and (Shift = []) and not IsReadOnly and not HasSel and (FCaret < Length(FText)) and
    not InExpression and not (FFault in [nfGroup, nfForm]) then
  begin
    if FText[FCaret + 1] = FGroupChar then
    begin
      Inc(FCaret);
    end
    else
    if (FText[FCaret + 1] = FPointChar) and (FCaret + 1 < Length(FText)) then
    begin
      MoveCaret(FCaret + 1, False);
      Key := 0;

      Exit;
    end;
  end;

  inherited;
end;

procedure TCustomNumberEdit.KeyPress(var Key: Char);
begin
  if CalculatorOpen then
  begin
    FCalculator.TypeKey(HalfWidth(Key));
    Key := #0;

    Exit;
  end;

  if (Key = #8) and not IsReadOnly and not HasSel and (FCaret > 0) and (FCaret <= Length(FText)) and not InExpression and
    not (FFault in [nfGroup, nfForm]) then
  begin
    if FText[FCaret] = FGroupChar then
    begin
      Dec(FCaret);
    end
    else
    if (FText[FCaret] = FPointChar) and (FCaret < Length(FText)) then
    begin
      MoveCaret(FCaret - 1, False);
      Key := #0;

      Exit;
    end;
  end;

  inherited;
end;

{$ENDREGION}

{$REGION 'TCustomNumberEdit: 증감'}

procedure TCustomNumberEdit.Step(const ADelta: TDecimal);
begin
  if IsReadOnly or not FinishTyped(True) then
  begin
    Exit;
  end;

  var LOld := GetNumber;
  var LNew := Clamped(LOld + ADelta);
  if LNew.IsNegative and not FAllowNegative and not LOld.IsNegative then
  begin
    LNew := 0;
  end;

  if (LNew = LOld) and not GetIsEmpty then
  begin
    Exit;
  end;

  if Accept(LNew) then
  begin
    ReplaceTextByUser(FormatValue(LNew));
    MoveCaret(Length(FText), False);
  end;
end;

procedure TCustomNumberEdit.DoRepeat(ASender: TObject);
begin
  var LBefore := FText;
  Step(FRepeatStep);

  { 범위 끝에 닿으면 더 돌 이유가 없다 }
  if FText = LBefore then
  begin
    FRepeater.Stop;
  end;
end;

function TCustomNumberEdit.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  if not FUseMouseWheel or not Focused or IsReadOnly or not Enabled or CalculatorOpen then
  begin
    Exit(inherited DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  Result := True;
  Step(if AWheelDelta > 0 then FIncrement else -FIncrement);
end;

{$ENDREGION}

{$REGION 'TCustomNumberEdit: 단추'}

function TCustomNumberEdit.SpinButtonsWidth: Integer;
begin
  { TSpinEdit 와 같은 폭 }
  Result := if FShowSpinButtons then
    EnsureRange(Height div 2, MulDiv(SPIN_BUTTON_MIN_W, CurrentPPI, 96), MulDiv(SPIN_BUTTON_MAX_W, CurrentPPI, 96))
    else 0;
end;

function TCustomNumberEdit.CalculatorButtonWidth: Integer;
begin
  { TDropdownEdit 의 단추와 같은 폭 }
  Result := if FShowCalculator and FAllowCalculator then Height else 0;
end;

function TCustomNumberEdit.RightReservedWidth: Integer;
begin
  Result := SpinButtonsWidth + CalculatorButtonWidth;
end;

function TCustomNumberEdit.ClearButtonOnLeft: Boolean;
begin
  Result := Alignment = taRightJustify;
end;

function TCustomNumberEdit.PartRect(APart: TPart): TRect;
begin
  var LInset := FrameInset;
  var LSpinLeft := Width - SpinButtonsWidth;

  case APart of
    ptUp:
      Result := Rect(LSpinLeft, LInset, Width - LInset, Height div 2);

    ptDown:
      Result := Rect(LSpinLeft, Height div 2, Width - LInset, Height - LInset);

    ptCalculator:
      Result := Rect(LSpinLeft - CalculatorButtonWidth, LInset,
        if FShowSpinButtons then LSpinLeft else Width - LInset, Height - LInset);
  else
    Result := Rect(0, 0, 0, 0);
  end;
end;

function TCustomNumberEdit.PartAt(AX, AY: Integer): TPart;
begin
  Result := ptNone;
  if (AX < 0) or (AX >= Width) or (AY < 0) or (AY >= Height) then
  begin
    Exit;
  end;

  if AX >= Width - SpinButtonsWidth then
  begin
    Result := if AY < Height div 2 then ptUp else ptDown;
  end
  else
  if AX >= Width - RightReservedWidth then
  begin
    Result := ptCalculator;
  end;
end;

procedure TCustomNumberEdit.SetHotPart(AValue: TPart);
begin
  if FHotPart = AValue then
  begin
    Exit;
  end;

  FHotPart := AValue;
  Invalidate;
end;

procedure TCustomNumberEdit.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  var LPart := if AButton = mbLeft then PartAt(AX, AY) else ptNone;
  if LPart = ptNone then
  begin
    inherited;

    Exit;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  if IsReadOnly then
  begin
    Exit;
  end;

  FPressedPart := LPart;
  Invalidate;

  if LPart = ptCalculator then
  begin
    { 팝업은 닫힐 때까지 돌아오지 않는다 — 눌린 표시를 먼저 푼다 }
    FPressedPart := ptNone;
    OpenCalculator;

    Exit;
  end;

  FRepeatStep := if LPart = ptUp then FIncrement else -FIncrement;
  Step(FRepeatStep);
  FRepeater.Start;
end;

procedure TCustomNumberEdit.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  SetHotPart(PartAt(AX, AY));
end;

procedure TCustomNumberEdit.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 단추 밖에서 떼도 멈춘다 }
  FRepeater.Stop;

  if FPressedPart <> ptNone then
  begin
    FPressedPart := ptNone;
    Invalidate;
  end;

  inherited;
end;

procedure TCustomNumberEdit.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  SetHotPart(ptNone);
end;

{$ENDREGION}

{$REGION 'TCustomNumberEdit: 그리기'}

function TCustomNumberEdit.ShownText: string;
begin
  Result := inherited ShownText;
  if Focused or GetIsEmpty or Unfinished then
  begin
    Exit;
  end;

  if (FZeroDisplay <> zdZero) and GetNumber.IsZero then
  begin
    Exit(if FZeroDisplay = zdDash then '-' else '');
  end;

  if (FNegativeStyle = nsParentheses) and Result.StartsWith('-') then
  begin
    Result := '(' + Result.Substring(1) + ')';
  end;
end;

procedure TCustomNumberEdit.AdjustTextColor(AState: TControlStyleState; var AColor: TColor);
begin
  inherited;

  if not FText.StartsWith('-') or not Enabled then
  begin
    Exit;
  end;

  var LDefault := if FUseNegativeColor then Theme('status.danger') else AColor;
  ResolveStyleColor(ResolvedPartStyle('negative', AState).Fg, LDefault, AColor);
end;

procedure TCustomNumberEdit.CurrencyAffixes(out APrefix, ASuffix: string);
begin
  APrefix := '';
  ASuffix := '';

  { CurrencyFormat: 0 '₩1', 1 '1₩', 2 '₩ 1', 3 '1 ₩' }
  case FormatSettings.CurrencyFormat of
    0:
      APrefix := FormatSettings.CurrencyString;

    1:
      ASuffix := FormatSettings.CurrencyString;

    2:
      APrefix := FormatSettings.CurrencyString + ' ';
  else
    ASuffix := ' ' + FormatSettings.CurrencyString;
  end;
end;

function TCustomNumberEdit.ShownPrefix: string;
begin
  Result := FPrefix;
  if FUseCurrencySymbol and (FPrefix = '') and (FSuffix = '') then
  begin
    var LSuffix: string;
    CurrencyAffixes(Result, LSuffix);
  end;
end;

function TCustomNumberEdit.ShownSuffix: string;
begin
  Result := FSuffix;
  if FUseCurrencySymbol and (FPrefix = '') and (FSuffix = '') then
  begin
    var LPrefix: string;
    CurrencyAffixes(LPrefix, Result);
  end;
end;

function TCustomNumberEdit.AffixWidth(const AText: string): Integer;
begin
  Result := 0;
  if AText = '' then
  begin
    Exit;
  end;

  PrepareMeasuring;
  if D2D <> nil then
  begin
    Result := D2D.TextWidth(AText) + MulDiv(CAffixGap, CurrentPPI, 96);
  end;
end;

function TCustomNumberEdit.GetEditContentRect: TRect;
begin
  Result := inherited GetEditContentRect;

  Inc(Result.Left, AffixWidth(ShownPrefix));
  Dec(Result.Right, AffixWidth(ShownSuffix));
end;

procedure TCustomNumberEdit.PaintPartBackground(AD2D: TD2DCanvas; APart: TPart; const ARect: TRect;
  ACorners: TCornerFlags);
begin
  var LState := ssNormal;
  if FPressedPart = APart then
  begin
    LState := ssPressed;
  end
  else
  if (FHotPart = APart) and (FPressedPart = ptNone) and Enabled then
  begin
    LState := ssHover;
  end;

  if LState = ssNormal then
  begin
    Exit;
  end;

  var LPartName := if APart = ptCalculator then 'button' else 'spinbutton';
  var LDefault := Theme(if LState = ssPressed then 'button.pressed' else 'button.hover');
  var LColor: TColor;
  if ResolveStyleColor(ResolvedPartStyle(LPartName, LState).Bg, LDefault, LColor) then
  begin
    AD2D.FillRoundRectCorners(ARect, FrameRadius, ACorners, LColor);
  end;
end;

procedure TCustomNumberEdit.PaintOverlay(AD2D: TD2DCanvas);
begin
  { 앞뒤 글 — 수 바로 옆에 붙인다. 보이는 수가 없으면 그리지 않는다. }
  if (ShownText <> '') or Focused then
  begin
    var LState := if not Enabled then ssDisabled else (if Focused then ssFocus else ssNormal);
    var LColor: TColor;
    if ResolveStyleColor(ResolvedPartStyle('affix', LState).Fg,
      Theme(if Enabled then 'text.secondary' else 'text.disabled'), LColor) then
    begin
      var LContent := GetEditContentRect;
      var LTop := (Height - TextLineHeight) div 2;
      var LTextLeft := System.Math.Max(Round(TextLeft), LContent.Left);
      var LTextRight := System.Math.Min(Round(TextLeft + MeasureUpTo(DisplayText, Length(DisplayText))), LContent.Right);
      var LGap := MulDiv(CAffixGap, CurrentPPI, 96);

      var LAffix := ShownPrefix;
      if LAffix <> '' then
      begin
        AD2D.DrawText(LAffix, LTextLeft - AffixWidth(LAffix), LTop, LColor);
      end;

      LAffix := ShownSuffix;
      if LAffix <> '' then
      begin
        AD2D.DrawText(LAffix, LTextRight + LGap, LTop, LColor);
      end;
    end;
  end;

  var LInset := FrameInset;

  if CalculatorButtonWidth > 0 then
  begin
    var LRect := PartRect(ptCalculator);
    var LCorners: TCornerFlags := if FShowSpinButtons then [] else [cfTopRight, cfBottomRight];
    PaintPartBackground(AD2D, ptCalculator, LRect, LCorners);

    var LGlyph: TColor;
    if ResolveStyleColor(ResolvedPartStyle('button', if Enabled then ssNormal else ssDisabled).Fg,
      Theme(if Enabled then 'text' else 'text.disabled'), LGlyph) then
    begin
      { 꺾쇠는 고르는 칸으로 보인다 }
      var LSize := MulDiv(CCalculatorIcon, CurrentPPI, 96);
      SvgIcons.Draw('calculator', AD2D, (LRect.Left + LRect.Right - LSize) div 2, (Height - LSize) div 2, LSize, LGlyph);
    end;
  end;

  if not FShowSpinButtons then
  begin
    Exit;
  end;

  PaintPartBackground(AD2D, ptUp, PartRect(ptUp), [cfTopRight]);
  PaintPartBackground(AD2D, ptDown, PartRect(ptDown), [cfBottomRight]);

  var LSpinStyle := ResolvedPartStyle('spinbutton', ssNormal);
  var LDivider, LArrow: TColor;
  ResolveStyleColor(LSpinStyle.BorderColor, Theme('border'), LDivider);
  ResolveStyleColor(LSpinStyle.Fg, Theme('text'), LArrow);

  var LLeft := Width - SpinButtonsWidth;
  AD2D.DrawVLine(LLeft, LInset, Height - LInset, LDivider);
  AD2D.DrawSpinButtons(Rect(LLeft, LInset, Width - LInset, Height - LInset), LArrow, LDivider, CurrentPPI);
end;

function TCustomNumberEdit.ClipboardText: string;
begin
  Result := inherited ClipboardText;
  if (FCopyFormat = ncPlain) and not Unfinished then
  begin
    Result := Result.Replace(FGroupChar, '');
  end;
end;

{$ENDREGION}

{$REGION 'TCustomNumberEdit: 계산기'}

function TCustomNumberEdit.CalculatorOpen: Boolean;
begin
  { 닫히는 중의 팝업은 열린 것이 아니다 — '=' 바로 뒤에 친 키는 칸의 것이다 }
  Result := (FCalculator <> nil) and (FCalculator.Parent is TPopupControl) and
    not TPopupControl(FCalculator.Parent).Closing;
end;

procedure TCustomNumberEdit.CloseCalculator;
begin
  if CalculatorOpen then
  begin
    TPopupControl(FCalculator.Parent).ClosePopup;
  end;
end;

procedure TCustomNumberEdit.CloseDropdown;
begin
  CloseCalculator;
end;

procedure TCustomNumberEdit.AcceptDropdownValue(const AValue: string);
begin
  { 화면 글이 아니라 정확한 값을 받는다. 끝나지 않는 몫(1 ÷ 3 × 3)은 먼저 28자리로 맞춘다. }
  var LValue := FCalculator.Number.RoundSignificant(28);
  if not FCalculator.Calculated and (FAllowNegative or not LValue.IsNegative) and (LValue.Decimals > EffectivePlaces) then
  begin
    { 셈하지 않고 치기만 한 수는 칸에 친 수와 같다 — 반올림하지 않는다 }
    CloseCalculator;
    if TakeNumber(LValue) then
    begin
      FinishTyped(True);
    end;

    Exit;
  end;

  if not ChangeByUser(LValue) then
  begin
    { 이 칸에 담기지 않는 값 — 계산기를 열어 둔 채 고치게 한다 }
    Exit;
  end;

  CloseCalculator;
  SelectAll;
end;

procedure TCustomNumberEdit.OpenCalculator;
begin
  if IsReadOnly or not FAllowCalculator or not HandleAllocated or
    ((FCalculator <> nil) and (FCalculator.Parent <> nil)) then
  begin
    Exit;
  end;

  { 치던 식은 셈해서 그 값에서 시작한다. 받을 수 없는 수는 먼저 고쳐야 한다 }
  if not FinishTyped(True) then
  begin
    Exit;
  end;

  if FCalculator = nil then
  begin
    FCalculator := TCalculator.Create(Self);
    FCalculator.Visible := False;
    FCalculator.PercentOfBase := True;
  end;

  { 드롭다운은 한 번에 하나 }
  CloseUnrelatedPopups(Self);

  FCalculator.ValueKind := if EffectiveKind = nkCurrency then cvkCurrency else cvkFloat;
  FCalculator.Number := ValueOr(0);

  var LContent: IDropdownContent := FCalculator;
  LContent.SetDropdownHost(Self);
  FCalculatorUsed := False;
  FCalculator.OnValueChanged := CalculatorChanged;

  { ShowAt 은 닫힐 때까지 메시지를 돌린다. 그동안 폼이 닫혀 이 컨트롤이 사라질 수 있다. }
  var LAlive := FAlive;
  var LPopup := TPopupControl.CreatePopup(nil);
  try
    LPopup.Width := FCalculator.PreferredWidth;
    LPopup.Height := LContent.DropdownPreferredHeight;
    FCalculator.Parent := LPopup;
    FCalculator.Align := alClient;
    FCalculator.Visible := True;

    LPopup.AnchorHeight := Height;
    LPopup.Opener := Self;
    LPopup.FocusStays := True;

    var LPoint := ClientToScreen(Point(0, Height));
    LPopup.ShowAt(LPoint.X, LPoint.Y);
  finally
    if LAlive.Alive then
    begin
      FCalculator.Visible := False;
      FCalculator.Parent := nil;
      FCalculator.Align := alNone;
      LContent.SetDropdownHost(nil);
    end;

    LPopup.Free;
  end;
end;

procedure TCustomNumberEdit.CMSCUIAExpand(var AMsg: TMessage);
begin
  if AMsg.WParam <> 0 then
  begin
    OpenCalculator;
  end
  else
  begin
    CloseCalculator;
  end;
end;

{$ENDREGION}

{$REGION 'TCustomNumberEdit: 한글 읽기'}

function TCustomNumberEdit.GetReading: string;
begin
  if GetIsEmpty then
  begin
    Exit('');
  end;

  Result := HangulNumber(GetNumber.ToString);

  var LAffixes := ShownPrefix + ShownSuffix;
  if (Pos('원', LAffixes) > 0) or (Pos('₩', LAffixes) > 0) or (Pos('￦', LAffixes) > 0) then
  begin
    Result := Result + '원';
  end;
end;

procedure TCustomNumberEdit.UpdateReading;
begin
  if (FReadingLabel <> nil) and ([csLoading, csDestroying] * ComponentState = []) then
  begin
    FReadingLabel.Caption := GetReading;
  end;
end;

procedure TCustomNumberEdit.CMHintShow(var AMsg: TCMHintShow);
begin
  { 오류 사유가 먼저다 }
  if FReadingHint and (ErrorText = '') and not GetIsEmpty then
  begin
    AnswerPartHint(AMsg, GetReading, ClientRect);

    Exit;
  end;

  inherited;
end;

{$ENDREGION}

{$REGION 'TCustomNumberEdit: 접근성'}

function TCustomNumberEdit.UIAPatterns: TUIAPatterns;
begin
  Result := inherited UIAPatterns + [upRangeValue];
  if FAllowCalculator then
  begin
    Include(Result, upExpandCollapse);
  end;
end;

function TCustomNumberEdit.UIAExpanded: Boolean;
begin
  Result := CalculatorOpen;
end;

procedure TCustomNumberEdit.UIAExpandSelf(const AExpand: Boolean);
begin
  { 직접 부르면 계산기가 닫힐 때까지 보조기술의 스레드가 멈춘다 }
  if HandleAllocated then
  begin
    PostMessage(Handle, CM_SCUIA_EXPAND, WPARAM(Ord(AExpand)), 0);
  end;
end;

function TCustomNumberEdit.UIARange: TUIARange;
begin
  if not GetNumber.TryToDouble(Result.Value) then
  begin
    Result.Value := 0;
  end;

  var LBound: TDecimal;
  if not LowerBound(LBound) or not LBound.TryToDouble(Result.Min) then
  begin
    Result.Min := -MaxDouble;
  end;

  if not UpperBound(LBound) or not LBound.TryToDouble(Result.Max) then
  begin
    Result.Max := MaxDouble;
  end;

  Result.SmallChange := FIncrement;
  Result.LargeChange := FPageIncrement;
  Result.ReadOnly := IsReadOnly;
end;

procedure TCustomNumberEdit.UIARangeSetValue(const AValue: Double);
begin
  if IsReadOnly or IsNan(AValue) or IsInfinite(AValue) then
  begin
    Exit;
  end;

  ChangeByUser(Clamped(AValue));
end;

procedure TCustomNumberEdit.UIASetValue(const AValue: string);
begin
  if IsReadOnly then
  begin
    Exit;
  end;

  var LValue: TDecimal;
  if AValue.Trim = '' then
  begin
    Clear;
  end
  else
  if ReadText(AValue, LValue) then
  begin
    TakeNumber(LValue);
  end;
end;

{$ENDREGION}

{$REGION 'TCustomNumberEdit: 속성'}

function TCustomNumberEdit.IsIncrementStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FIncrement = CDefaultIncrement);
end;

function TCustomNumberEdit.IsPageIncrementStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FPageIncrement = CDefaultPageIncrement);
end;

procedure TCustomNumberEdit.SetAllowEmpty(AValue: Boolean);
begin
  FAllowEmpty := AValue;
  if not AValue and GetIsEmpty and not (csLoading in ComponentState) then
  begin
    SetNumber(0);
  end;
end;

procedure TCustomNumberEdit.SetAllowExpression(AValue: Boolean);
begin
  FAllowExpression := AValue;
  if not AValue then
  begin
    DropExpression;
  end;
end;

procedure TCustomNumberEdit.SetDecimalPlaces(AValue: Integer);
begin
  AValue := EnsureRange(AValue, -1, CDecimalDigits);
  if FDecimalPlaces = AValue then
  begin
    Exit;
  end;

  FDecimalPlaces := AValue;
  RulesChanged;
end;

procedure TCustomNumberEdit.SetNumberKind(AValue: TNumberKind);
begin
  if FNumberKind = AValue then
  begin
    Exit;
  end;

  var LOld := FNumberKind;
  FNumberKind := AValue;
  try
    RulesChanged;
  except
    { 든 값이 새 종류에 담기지 않는다 — 종류를 되돌려 값과 어긋나지 않게 한다 }
    FNumberKind := LOld;
    raise;
  end;
end;

procedure TCustomNumberEdit.SetPadDecimals(AValue: Boolean);
begin
  if FPadDecimals = AValue then
  begin
    Exit;
  end;

  FPadDecimals := AValue;
  RulesChanged;
end;

procedure TCustomNumberEdit.SetThousandSeparator(AValue: Boolean);
begin
  if FThousandSeparator = AValue then
  begin
    Exit;
  end;

  FThousandSeparator := AValue;
  RulesChanged;
end;

procedure TCustomNumberEdit.SetMinValue(const AValue: string);
begin
  FMin := if AValue.Trim = '' then TDecimal.Zero else TDecimal.Parse(AValue.Trim);
  FMinText := if AValue.Trim = '' then '' else FMin.ToString;
  RulesChanged;
end;

procedure TCustomNumberEdit.SetMaxValue(const AValue: string);
begin
  FMax := if AValue.Trim = '' then TDecimal.Zero else TDecimal.Parse(AValue.Trim);
  FMaxText := if AValue.Trim = '' then '' else FMax.ToString;
  RulesChanged;
end;

procedure TCustomNumberEdit.SetRange(const AMin, AMax: TDecimal);
begin
  if AMin > AMax then
  begin
    raise EArgumentException.Create(SNumberEditBadRange);
  end;

  FMin := AMin;
  FMinText := AMin.ToString;
  FMax := AMax;
  FMaxText := AMax.ToString;
  RulesChanged;
end;

procedure TCustomNumberEdit.ClearRange;
begin
  FMinText := '';
  FMaxText := '';
  RulesChanged;
end;

procedure TCustomNumberEdit.SetNegativeStyle(AValue: TNegativeStyle);
begin
  FNegativeStyle := AValue;
  Invalidate;
end;

procedure TCustomNumberEdit.SetPrefix(const AValue: string);
begin
  FPrefix := AValue;
  UpdateReading;
  Invalidate;
end;

procedure TCustomNumberEdit.SetSuffix(const AValue: string);
begin
  FSuffix := AValue;
  UpdateReading;
  Invalidate;
end;

procedure TCustomNumberEdit.SetUseCurrencySymbol(AValue: Boolean);
begin
  FUseCurrencySymbol := AValue;
  UpdateReading;
  Invalidate;
end;

procedure TCustomNumberEdit.SetUseNegativeColor(AValue: Boolean);
begin
  FUseNegativeColor := AValue;
  Invalidate;
end;

procedure TCustomNumberEdit.SetZeroDisplay(AValue: TZeroDisplay);
begin
  FZeroDisplay := AValue;
  Invalidate;
end;

procedure TCustomNumberEdit.SetAllowCalculator(AValue: Boolean);
begin
  if not AValue then
  begin
    CloseCalculator;
  end;

  FAllowCalculator := AValue;
  Invalidate;
end;

procedure TCustomNumberEdit.SetShowCalculator(AValue: Boolean);
begin
  FShowCalculator := AValue;
  Invalidate;
end;

procedure TCustomNumberEdit.SetShowSpinButtons(AValue: Boolean);
begin
  FShowSpinButtons := AValue;
  Invalidate;
end;

procedure TCustomNumberEdit.SetReadingHint(AValue: Boolean);
begin
  FReadingHint := AValue;

  { 힌트가 꺼진 컨트롤에는 힌트 창이 묻지 않는다 }
  if AValue then
  begin
    ShowHint := True;
  end;
end;

procedure TCustomNumberEdit.SetReadingLabel(AValue: TCustomLabel);
begin
  if FReadingLabel = AValue then
  begin
    Exit;
  end;

  if FReadingLabel <> nil then
  begin
    FReadingLabel.RemoveFreeNotification(Self);
  end;

  FReadingLabel := AValue;
  if FReadingLabel <> nil then
  begin
    FReadingLabel.FreeNotification(Self);
  end;

  UpdateReading;
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TNumberEdit]);

end.
