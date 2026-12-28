/// <summary>네이티브 설정 프레임워크 — 선언적 스키마 모델.
///   앱은 fluent 빌더로 섹션/필드 스키마를 작성하고 ISettingsStore 어댑터만 제공한다.
///   렌더링 컴포넌트(TSettingsForm)는 이 스키마와 저장소에 무관하게 동작 → 전 앱 재사용.
///   범용 — 향후 COMPONENT(FBControls) 이관 예정.</summary>
unit Vcl.SettingsModel;

{$REGION 'uses'}
interface

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

resourcestring
  SSettingsBuilderSectionRequiredBeforeField = 'TSettingsBuilder: 필드 추가 전에 Section() 호출 필요';

type
  /// <summary>필드 입력 위젯 종류.</summary>
  TSettingKind = (
    skText,         { 단일 라인 텍스트 }
    skPassword,     { 마스킹 텍스트 (눈 토글) }
    skNumber,       { 정수/실수 (min/max/step) }
    skCheckbox,     { 불리언 토글 }
    skSelect,       { 드롭다운 (Options) }
    skRadio,        { 라디오 그룹 (Options) }
    skColor,        { 색상 선택 }
    skSlider,       { 슬라이더 (min/max/step) }
    skKeybinding,   { 단축키 캡처 }
    { 폴더 경로 — 칸 오른쪽에 <b>고르기 단추</b>가 붙는다(<c>TDirectoryEdit</c>).
      주의: <c>skText</c> 로 두면 사용자가 <b>경로를 손으로 쳐야</b> 한다 — 길고 틀리기 쉽다. }
    skFolder,
    skCustom,       { 앱이 등록한 커스텀 렌더러 (CustomKind) }
    { 값이 없는 <b>묶음 머리</b> — 한 섹션 안을 성격별로 가른다.
      주의: <c>Key</c> 를 쓰지 않는다: 저장소에 드나드는 값이 아니라 <b>배치</b>다. 값을 읽고
        쓰는 경로(<c>LoadValues</c>·<c>SaveValues</c>)는 이 종류를 건너뛴다.
      주의: 한 섹션이 스무 줄을 넘어가면 어디서 어디까지가 한 묶음인지 눈이 짚지 못한다 —
        머리 한 줄이 그 일을 한다. }
    skGroupHeader
  );

  /// <summary>select/radio 항목 — 저장 값과 표시 캡션.</summary>
  TSettingOption = record
    Value: string;
    Caption: string;
  end;

  /// <summary>설정 필드 1개 (선언적).</summary>
  TSettingField = record
    Key: string;            { 논리 키 'section.name' }
    StorageKey: string;     { 저장 키 오버라이드 (탭≠저장섹션 불일치 대응). 빈 값이면 Key 사용 }
    Kind: TSettingKind;
    Caption: string;        { 라벨 (앱이 SLang 으로 채움) }
    { 보조 설명 — 항목 아래가 아니라 <b>툴팁</b>으로 뜬다(항목 이름·입력 칸에 마우스를 올릴 때). }
    Hint: string;
    DefaultValue: string;   { 기본값 (문자열) }
    Options: TArray<TSettingOption>; { select/radio 전용 }
    Min: Double;
    Max: Double;
    Step: Double;
    VisibleIf: string;      { 조건부 표시 'otherKey=value' (선택) }
    CustomKind: string;     { skCustom 전용 — 등록된 렌더러 키 }
    /// <summary>입력 칸을 <b>라벨 아래 한 줄로 넓게</b> 놓는가. 기본 False(라벨 왼쪽·칸 오른쪽).</summary>
    /// <remarks>주의: <b>담는 값이 길면 한 줄을 통째로 줘야 한다</b> — 경로·URL 은 45% 폭에서
    ///   <b>끝만 보이거나 잘린다</b>. 라벨을 위로 올리면 칸이 창 너비를 다 쓴다.</remarks>
    Wide: Boolean;
    /// <summary><see cref="Hint"/> 를 툴팁이 아니라 <b>항목 바로 아래</b>에 늘 보이게 둔다.
    ///   기본 False.</summary>
    /// <remarks>주의: <b>꼭 읽혀야 하는 경고에만</b> 쓴다(보안·되돌릴 수 없는 동작). 툴팁은
    ///   마우스를 올려야 보이므로 놓쳐도 되는 글만 담는다 — 모든 항목에 켜면 다시 항목마다
    ///   설명이 붙어 화면이 혼잡해진다.</remarks>
    HintInline: Boolean;

    /// <summary>실제 저장 키 (StorageKey 우선, 없으면 Key).</summary>
    function EffectiveKey: string;
  end;

  /// <summary>사이드바 섹션 1개.</summary>
  TSettingsSection = record
    Id: string;
    Caption: string;        { 사이드바 항목 라벨 }
    Group: string;          { 사이드바 그룹 헤더 }
    { 사이드바 항목의 SVG 아이콘 이름(<c>SvgIcons</c> 레지스트리). 비우면 글자만 나온다.
      주의: 한 칸이라도 아이콘을 주면 <b>전부 주는 편이 낫다</b> — 섞이면 글자 시작 자리가
      들쭉날쭉해 목록이 흐트러져 보인다. }
    IconName: string;
    CustomRender: string;   { 비어있지 않으면 앱 등록 커스텀 섹션 렌더러 사용 (예: 'ai') }
    Fields: TArray<TSettingField>;
  end;

  TSettingsSchema = TArray<TSettingsSection>;

  /// <summary>설정 저장소 추상화 — 앱이 TSettings 등으로 어댑터 구현.
  ///   컴포넌트는 이 인터페이스로만 읽기/쓰기 → 저장소 무관.</summary>
  ISettingsStore = interface
    ['{6F2A9C41-3B7D-4E58-9A1C-2D8E0F5B4A63}']
    /// <summary>지정한 키의 문자열 값을 읽는다. 키가 없으면 <c>ADefault</c>를 반환한다.</summary>
    function GetValue(const AKey, ADefault: string): string;
    /// <summary>지정한 키에 문자열 값을 저장한다. 이미 값이 있으면 덮어쓴다.</summary>
    procedure SetValue(const AKey, AValue: string);
  end;

  /// <summary>스키마 fluent 빌더 — 앱이 최소 코드로 설정 화면을 정의.
  ///   예: Builder.Section('general','일반','워크스페이스').Checkbox('general.checkUpdate','업데이트 확인').Build</summary>
  TSettingsBuilder = class
  private
    FCur: TSettingsSection;
    FHasCur: Boolean;
    FSections: TList<TSettingsSection>;

    procedure AddField(const AField: TSettingField);
    procedure FlushCurrent;
  public
    constructor Create;
    destructor Destroy; override;

    { ── 섹션 ── }
    /// <summary>현재 섹션을 목록에 넣고, 사이드바에 표시할 새 섹션을 시작한다.</summary>
    function Section(const AId, ACaption, AGroup: string;
      const AIconName: string = ''): TSettingsBuilder;
    /// <summary>새 섹션을 시작하고 앱이 등록한 섹션 렌더러의 키를 지정한다.</summary>
    function CustomSection(const AId, ACaption, AGroup, ARenderKey: string;
      const AIconName: string = ''): TSettingsBuilder;

    { ── 묶음 ── }
    /// <summary>한 섹션 안을 가르는 <b>묶음 머리</b>. 값이 없고 배치에만 쓰인다.</summary>
    /// <param name="ACaption">머리글(예: <c>'안내선'</c>).</param>
    /// <returns>빌더 자신(연결 호출).</returns>
    /// <remarks>
    ///   주의: <see cref="Section"/> 뒤에 부른다 — 섹션이 없으면 예외다(필드와 같은 규칙).
    ///   주의: <b>고전 배치에서도 그려진다</b>(머리글 한 줄). 묶음을 넣었다고 다른 앱의 화면이
    ///   깨지지 않으므로, 배치 모드와 무관하게 쓸 수 있다.
    /// </remarks>
    function Group(const ACaption: string): TSettingsBuilder;

    { ── 필드 ── }
    /// <summary>문자열 기본값을 받는 한 줄 텍스트 입력 필드를 추가한다.</summary>
    function Text(const AKey, ACaption: string; const ADefault: string = ''; const AHint: string = ''): TSettingsBuilder;
    /// <summary>폴더 경로 — 칸 오른쪽에 <b>고르기 단추</b>가 붙습니다.</summary>
    function Folder(const AKey, ACaption: string; const ADefault: string = ''; const AHint: string = ''): TSettingsBuilder;
    /// <summary>입력한 문자를 가리는 필드를 추가한다. 기본값은 빈 문자열이다.</summary>
    function Password(const AKey, ACaption: string; const AHint: string = ''): TSettingsBuilder;
    /// <summary>최솟값·최댓값과 증감 간격을 지정하는 숫자 입력 필드를 추가한다. 기본값은 문자열로 보관한다.</summary>
    function Number(const AKey, ACaption: string; ADefault, AMin, AMax: Double; AStep: Double = 1; const AHint: string = ''): TSettingsBuilder;
    /// <summary>참·거짓을 고르는 체크박스를 추가한다. 기본값은 참이면 <c>1</c>, 거짓이면 <c>0</c>으로 기록한다.</summary>
    function Checkbox(const AKey, ACaption: string; ADefault: Boolean = False; const AHint: string = ''): TSettingsBuilder;
    /// <summary>표시 캡션과 저장 값이 짝을 이루는 드롭다운 선택 필드를 추가한다.</summary>
    function Select(const AKey, ACaption: string; const AOptions: TArray<TSettingOption>; const ADefault: string = ''; const AHint: string = ''): TSettingsBuilder;
    /// <summary>표시 캡션과 저장 값이 짝을 이루는 항목 중 하나를 고르는 라디오 그룹을 추가한다.</summary>
    function Radio(const AKey, ACaption: string; const AOptions: TArray<TSettingOption>; const ADefault: string = ''; const AHint: string = ''): TSettingsBuilder;
    /// <summary>기본 색상을 <c>#RRGGBB</c> 문자열로 받는 색상 선택 필드를 추가한다.</summary>
    function Color(const AKey, ACaption: string; const ADefault: string = ''; const AHint: string = ''): TSettingsBuilder;
    /// <summary>기본값을 문자열로 보관하고 최솟값·최댓값과 이동 간격을 지정하는 슬라이더 필드를 추가한다.</summary>
    function Slider(const AKey, ACaption: string; ADefault, AMin, AMax: Double; AStep: Double = 1; const AHint: string = ''): TSettingsBuilder;
    /// <summary>키 입력을 단축키로 받는 필드를 추가한다. 기본값은 빈 문자열이다.</summary>
    function Keybinding(const AKey, ACaption: string; const AHint: string = ''): TSettingsBuilder;
    /// <summary>앱이 등록한 렌더러를 키로 지정하는 커스텀 필드를 추가한다.</summary>
    function Custom(const AKey, ACaption, ACustomKind: string): TSettingsBuilder;

    { ── 직전 필드 수식자 ── }
    /// <summary>현재 섹션의 마지막 필드에 별도 저장 키를 지정한다. 빈 키를 주면 필드의 논리 키를 쓴다.</summary>
    /// <remarks>주의: 현재 섹션에 필드가 없으면 호출이 무시된다.</remarks>
    function Storage(const AStorageKey: string): TSettingsBuilder;
    /// <summary>현재 섹션에 필드가 있으면 마지막 필드에 <c>otherKey=value</c> 형식의 표시 조건을 기록한다.</summary>
    /// <remarks>주의: <c>TSettingsForm</c>은 이 조건을 평가하지 않으므로 필드 표시에는 영향이 없다.</remarks>
    function ShowIf(const ACond: string): TSettingsBuilder;
    /// <summary>직전 항목의 입력 칸을 <b>라벨 아래 한 줄로 넓게</b> 놓는다.</summary>
    /// <returns>빌더 자신(연결 호출).</returns>
    /// <remarks>주의: 경로·URL 처럼 <b>긴 값</b>을 담는 칸에 쓴다 — 기본 배치(라벨 왼쪽·칸 오른쪽)
    ///   에서는 폭이 절반이라 값의 끝만 보인다.</remarks>
    function Wide: TSettingsBuilder;
    /// <summary>직전 항목의 설명을 툴팁이 아니라 <b>항목 아래</b>에 늘 보이게 둔다.</summary>
    /// <returns>빌더 자신(연결 호출).</returns>
    /// <remarks>주의: 보안 경고처럼 <b>놓치면 안 되는 글</b>에만 쓴다(<c>TSettingField.HintInline</c>).</remarks>
    function InlineHint: TSettingsBuilder;

    /// <summary>현재 섹션을 마감하고 지금까지 추가한 섹션을 배열로 반환한다.</summary>
    function Build: TSettingsSchema;
  end;

/// <summary>select/radio 항목 생성.</summary>
function Opt(const AValue, ACaption: string): TSettingOption;
/// <summary>[v1,c1, v2,c2, ...] 평면 배열 → 옵션 배열.</summary>
function Opts(const APairs: array of string): TArray<TSettingOption>;

/// <summary>숫자 설정 값을 저장 형식(로캘 무관, '.' 소수점)으로 바꾼다.</summary>
/// <param name="AValue">값.</param>
/// <returns>저장할 문자열.</returns>
function SettingFloatStr(AValue: Double): string;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{ TSettingField }

function TSettingField.EffectiveKey: string;
begin
  if StorageKey = '' then
    Result := Key
  else
    Result := StorageKey;
end;

{ helpers }

function Opt(const AValue, ACaption: string): TSettingOption;
begin
  Result.Value := AValue;
  Result.Caption := ACaption;
end;

function Opts(const APairs: array of string): TArray<TSettingOption>;
begin
  var LCount := Length(APairs) div 2;
  SetLength(Result, LCount);
  for var I := 0 to LCount - 1 do
  begin
    Result[I].Value := APairs[I * 2];
    Result[I].Caption := APairs[I * 2 + 1];
  end;
end;

{ TSettingsBuilder }

constructor TSettingsBuilder.Create;
begin
  inherited;
  FSections := TList<TSettingsSection>.Create;
  FHasCur := False;
end;

destructor TSettingsBuilder.Destroy;
begin
  FSections.Free;
  inherited;
end;

procedure TSettingsBuilder.FlushCurrent;
begin
  if FHasCur then
    FSections.Add(FCur);
end;

function TSettingsBuilder.Section(const AId, ACaption, AGroup: string;
  const AIconName: string): TSettingsBuilder;
begin
  FlushCurrent;
  FCur := Default(TSettingsSection);
  FCur.Id := AId;
  FCur.Caption := ACaption;
  FCur.Group := AGroup;
  FCur.IconName := AIconName;
  FHasCur := True;
  Result := Self;
end;

function TSettingsBuilder.CustomSection(const AId, ACaption, AGroup,
  ARenderKey: string; const AIconName: string): TSettingsBuilder;
begin
  Section(AId, ACaption, AGroup, AIconName);
  FCur.CustomRender := ARenderKey;
  Result := Self;
end;

procedure TSettingsBuilder.AddField(const AField: TSettingField);
begin
  if not FHasCur then
    raise Exception.Create(SRes(@SSettingsBuilderSectionRequiredBeforeField));

  FCur.Fields := FCur.Fields + [AField];
end;

function TSettingsBuilder.Group(const ACaption: string): TSettingsBuilder;
begin
  var LF := Default(TSettingField);
  { 주의: <c>Key</c> 를 비워 둔다 — 저장소에 드나들 값이 없다(선언부 주석). }
  LF.Kind := skGroupHeader;
  LF.Caption := ACaption;
  AddField(LF);
  Result := Self;
end;

function TSettingsBuilder.Folder(const AKey, ACaption, ADefault,
  AHint: string): TSettingsBuilder;
begin
  var LF := Default(TSettingField);
  LF.Key := AKey;
  LF.Kind := skFolder;
  LF.Caption := ACaption;
  LF.DefaultValue := ADefault;
  LF.Hint := AHint;
  AddField(LF);
  Result := Self;
end;

function TSettingsBuilder.Text(const AKey, ACaption, ADefault,
  AHint: string): TSettingsBuilder;
begin
  var LF := Default(TSettingField);
  LF.Key := AKey;
  LF.Kind := skText;
  LF.Caption := ACaption;
  LF.DefaultValue := ADefault;
  LF.Hint := AHint;
  AddField(LF);
  Result := Self;
end;

function TSettingsBuilder.Password(const AKey, ACaption,
  AHint: string): TSettingsBuilder;
begin
  var LF := Default(TSettingField);
  LF.Key := AKey;
  LF.Kind := skPassword;
  LF.Caption := ACaption;
  LF.Hint := AHint;
  AddField(LF);
  Result := Self;
end;

function SettingFloatStr(AValue: Double): string;
begin
  { 주의: 로캘과 무관하게 '.' 소수점으로 쓴다 — FloatToStr 은 쉼표 로캘에서 "1,5" 를 만들어, 다른 로캘에서 읽거나
    Invariant 로 읽으면 깨졌다. }
  Result := FloatToStoredStr(AValue, TFormatSettings.Invariant);
end;

function TSettingsBuilder.Number(const AKey, ACaption: string; ADefault, AMin,
  AMax, AStep: Double; const AHint: string): TSettingsBuilder;
begin
  var LF := Default(TSettingField);
  LF.Key := AKey;
  LF.Kind := skNumber;
  LF.Caption := ACaption;
  LF.DefaultValue := SettingFloatStr(ADefault);
  LF.Min := AMin;
  LF.Max := AMax;
  LF.Step := AStep;
  LF.Hint := AHint;
  AddField(LF);
  Result := Self;
end;

function TSettingsBuilder.Checkbox(const AKey, ACaption: string;
  ADefault: Boolean; const AHint: string): TSettingsBuilder;
begin
  var LF := Default(TSettingField);
  LF.Key := AKey;
  LF.Kind := skCheckbox;
  LF.Caption := ACaption;
  if ADefault then
    LF.DefaultValue := '1'
  else
    LF.DefaultValue := '0';
  LF.Hint := AHint;
  AddField(LF);
  Result := Self;
end;

function TSettingsBuilder.Select(const AKey, ACaption: string;
  const AOptions: TArray<TSettingOption>; const ADefault,
  AHint: string): TSettingsBuilder;
begin
  var LF := Default(TSettingField);
  LF.Key := AKey;
  LF.Kind := skSelect;
  LF.Caption := ACaption;
  LF.Options := AOptions;
  LF.DefaultValue := ADefault;
  LF.Hint := AHint;
  AddField(LF);
  Result := Self;
end;

function TSettingsBuilder.Radio(const AKey, ACaption: string;
  const AOptions: TArray<TSettingOption>; const ADefault,
  AHint: string): TSettingsBuilder;
begin
  var LF := Default(TSettingField);
  LF.Key := AKey;
  LF.Kind := skRadio;
  LF.Caption := ACaption;
  LF.Options := AOptions;
  LF.DefaultValue := ADefault;
  LF.Hint := AHint;
  AddField(LF);
  Result := Self;
end;

function TSettingsBuilder.Color(const AKey, ACaption, ADefault,
  AHint: string): TSettingsBuilder;
begin
  var LF := Default(TSettingField);
  LF.Key := AKey;
  LF.Kind := skColor;
  LF.Caption := ACaption;
  LF.DefaultValue := ADefault;
  LF.Hint := AHint;
  AddField(LF);
  Result := Self;
end;

function TSettingsBuilder.Slider(const AKey, ACaption: string; ADefault, AMin,
  AMax, AStep: Double; const AHint: string): TSettingsBuilder;
begin
  var LF := Default(TSettingField);
  LF.Key := AKey;
  LF.Kind := skSlider;
  LF.Caption := ACaption;
  LF.DefaultValue := SettingFloatStr(ADefault);
  LF.Min := AMin;
  LF.Max := AMax;
  LF.Step := AStep;
  LF.Hint := AHint;
  AddField(LF);
  Result := Self;
end;

function TSettingsBuilder.Keybinding(const AKey, ACaption,
  AHint: string): TSettingsBuilder;
begin
  var LF := Default(TSettingField);
  LF.Key := AKey;
  LF.Kind := skKeybinding;
  LF.Caption := ACaption;
  LF.Hint := AHint;
  AddField(LF);
  Result := Self;
end;

function TSettingsBuilder.Custom(const AKey, ACaption,
  ACustomKind: string): TSettingsBuilder;
begin
  var LF := Default(TSettingField);
  LF.Key := AKey;
  LF.Kind := skCustom;
  LF.Caption := ACaption;
  LF.CustomKind := ACustomKind;
  AddField(LF);
  Result := Self;
end;

function TSettingsBuilder.Storage(
  const AStorageKey: string): TSettingsBuilder;
begin
  var LHigh := High(FCur.Fields);
  if LHigh >= 0 then
    FCur.Fields[LHigh].StorageKey := AStorageKey;
  Result := Self;
end;

function TSettingsBuilder.ShowIf(const ACond: string): TSettingsBuilder;
begin
  var LHigh := High(FCur.Fields);
  if LHigh >= 0 then
    FCur.Fields[LHigh].VisibleIf := ACond;
  Result := Self;
end;

function TSettingsBuilder.Wide: TSettingsBuilder;
begin
  var LHigh := High(FCur.Fields);
  if LHigh >= 0 then
    FCur.Fields[LHigh].Wide := True;
  Result := Self;
end;

function TSettingsBuilder.InlineHint: TSettingsBuilder;
begin
  var LHigh := High(FCur.Fields);
  if LHigh >= 0 then
  begin
    FCur.Fields[LHigh].HintInline := True;
  end;

  Result := Self;
end;

function TSettingsBuilder.Build: TSettingsSchema;
begin
  FlushCurrent;
  FHasCur := False;
  Result := FSections.ToArray;
end;

var
  SettingsModelResStrings: array[0..0] of TResStringItem;

initialization
  SettingsModelResStrings[0].Res := @SSettingsBuilderSectionRequiredBeforeField; SettingsModelResStrings[0].Name := 'SSettingsBuilderSectionRequiredBeforeField';
  RegisterLangStrings('Vcl.SettingsModel', SettingsModelResStrings);

finalization
  UnregisterLangStrings(SettingsModelResStrings);

end.
