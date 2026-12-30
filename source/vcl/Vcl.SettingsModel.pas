/// <summary>Native settings framework: declarative schema model.
///   The app writes the section/field schema with a fluent builder and supplies only an ISettingsStore adapter.
///   The rendering component (TSettingsForm) works independently of this schema and store, so all apps reuse it.
///   General purpose; to be moved to COMPONENT (FBControls) later.</summary>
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
  /// <summary>Kind of field input widget.</summary>
  TSettingKind = (
    skText,         { Single line text }
    skPassword,     { Masked text (eye toggle) }
    skNumber,       { Integer/real (min/max/step) }
    skCheckbox,     { Boolean toggle }
    skSelect,       { Drop-down (Options) }
    skRadio,        { Radio group (Options) }
    skColor,        { Color selection }
    skSlider,       { Slider (min/max/step) }
    skKeybinding,   { Shortcut capture }
    { Folder path: a pick button is attached to the right of the cell (<c>TDirectoryEdit</c>).
      Warning: left as <c>skText</c>, the user must type the path by hand: long and error prone. }
    skFolder,
    skCustom,       { Custom renderer registered by the app (CustomKind) }
    { A group header with no value: divides a section by nature.
      Warning: <c>Key</c> is not used: it is layout, not a value going in and out of the store. The paths
        reading and writing values (<c>LoadValues</c>, <c>SaveValues</c>) skip this kind.
      Warning: when a section exceeds twenty lines the eye cannot tell where one group starts and ends; a header
        line does that. }
    skGroupHeader
  );

  /// <summary>select/radio item: stored value and display caption.</summary>
  TSettingOption = record
    Value: string;
    Caption: string;
  end;

  /// <summary>One settings field (declarative).</summary>
  TSettingField = record
    Key: string;            { Logical key 'section.name' }
    StorageKey: string;     { Storage key override (for a tab differing from the storage section). Key is used if empty }
    Kind: TSettingKind;
    Caption: string;        { Label (filled by the app with SLang) }
    { Supplementary description: shown as a tooltip, not below the item (on hovering the item name or input cell). }
    Hint: string;
    DefaultValue: string;   { Default value (string) }
    Options: TArray<TSettingOption>; { select/radio only }
    Min: Double;
    Max: Double;
    Step: Double;
    VisibleIf: string;      { Conditional display 'otherKey=value' (optional) }
    CustomKind: string;     { skCustom only: registered renderer key }
    /// <summary>Whether the input cell is placed wide in one line below the label. Default False (label left,
/// cell right).</summary>
    /// <remarks>Warning: long values need a whole line: a path or URL at 45% width shows only the end or
    ///   is cut. Moving the label above lets the cell use the whole window width.</remarks>
    Wide: Boolean;
    /// <summary>Keeps <see cref="Hint"/> always visible right below the item instead of as a tooltip.
    ///   Default False.</summary>
    /// <remarks>Warning: use only for warnings that must be read (security, irreversible actions). A tooltip
    ///   shows only on hover, so it holds text that may be missed; turning this on for every item brings back a
    ///   description on every item and clutters the screen.</remarks>
    HintInline: Boolean;

    /// <summary>Actual storage key (StorageKey first, else Key).</summary>
    function EffectiveKey: string;
  end;

  /// <summary>One sidebar section.</summary>
  TSettingsSection = record
    Id: string;
    Caption: string;        { Sidebar item label }
    Group: string;          { Sidebar group header }
    { SVG icon name of the sidebar item (<c>SvgIcons</c> registry). If empty, only text appears.
      Warning: if any one has an icon, give all of them one: mixed, the text start positions are uneven and
      the list looks scattered. }
    IconName: string;
    CustomRender: string;   { If not empty, the app's registered custom section renderer is used (e.g. 'ai') }
    Fields: TArray<TSettingField>;
  end;

  TSettingsSchema = TArray<TSettingsSection>;

  /// <summary>Settings storage abstraction: the app implements an adapter with TSettings and the like.
  ///   The component reads and writes only through this interface, so it does not care about the store.</summary>
  ISettingsStore = interface
    ['{6F2A9C41-3B7D-4E58-9A1C-2D8E0F5B4A63}']
    /// <summary>Reads the string value of the given key. Returns <c>ADefault</c> if the key is absent.</summary>
    function GetValue(const AKey, ADefault: string): string;
    /// <summary>Stores a string value in the given key. Overwrites an existing value.</summary>
    procedure SetValue(const AKey, AValue: string);
  end;

  /// <summary>Schema fluent builder: the app defines the settings screen with minimal code.
  ///   E.g. Builder.Section('general','일반','워크스페이스').Checkbox('general.checkUpdate','업데이트 확인').Build</summary>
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

    { ── Sections ── }
    /// <summary>Adds the current section to the list and starts a new section shown in the sidebar.</summary>
    function Section(const AId, ACaption, AGroup: string;
      const AIconName: string = ''): TSettingsBuilder;
    /// <summary>Starts a new section and specifies the key of the section renderer registered by the app.</summary>
    function CustomSection(const AId, ACaption, AGroup, ARenderKey: string;
      const AIconName: string = ''): TSettingsBuilder;

    { ── Groups ── }
    /// <summary>A group header dividing a section. No value; used only for layout.</summary>
    /// <param name="ACaption">Header text (e.g. <c>'안내선'</c>).</param>
    /// <returns>The builder itself (chaining).</returns>
    /// <remarks>
    ///   Warning: call after <see cref="Section"/>: without a section it raises (same rule as fields).
    ///   Warning: drawn in the classic layout too (one header line). Adding a group does not break other
    ///   apps' screens, so it can be used regardless of layout mode.
    /// </remarks>
    function Group(const ACaption: string): TSettingsBuilder;

    { ── Fields ── }
    /// <summary>Adds a one-line text input field taking a string default.</summary>
    function Text(const AKey, ACaption: string; const ADefault: string = ''; const AHint: string = ''): TSettingsBuilder;
    /// <summary>Folder path: a pick button is attached to the right of the cell.</summary>
    function Folder(const AKey, ACaption: string; const ADefault: string = ''; const AHint: string = ''): TSettingsBuilder;
    /// <summary>Adds a field that masks typed characters. The default is an empty string.</summary>
    function Password(const AKey, ACaption: string; const AHint: string = ''): TSettingsBuilder;
    /// <summary>Adds a numeric input field with minimum, maximum and increment. The default is kept as a
/// string.</summary>
    function Number(const AKey, ACaption: string; ADefault, AMin, AMax: Double; AStep: Double = 1; const AHint: string = ''): TSettingsBuilder;
    /// <summary>Adds a checkbox choosing true or false. The default is recorded as <c>1</c> if true, <c>0</c> if
/// false.</summary>
    function Checkbox(const AKey, ACaption: string; ADefault: Boolean = False; const AHint: string = ''): TSettingsBuilder;
    /// <summary>Adds a drop-down selection field pairing display captions and stored values.</summary>
    function Select(const AKey, ACaption: string; const AOptions: TArray<TSettingOption>; const ADefault: string = ''; const AHint: string = ''): TSettingsBuilder;
    /// <summary>Adds a radio group choosing one of items pairing display captions and stored values.</summary>
    function Radio(const AKey, ACaption: string; const AOptions: TArray<TSettingOption>; const ADefault: string = ''; const AHint: string = ''): TSettingsBuilder;
    /// <summary>Adds a color selection field taking the default color as a <c>#RRGGBB</c> string.</summary>
    function Color(const AKey, ACaption: string; const ADefault: string = ''; const AHint: string = ''): TSettingsBuilder;
    /// <summary>Adds a slider field keeping the default as a string and specifying minimum, maximum and step.</summary>
    function Slider(const AKey, ACaption: string; ADefault, AMin, AMax: Double; AStep: Double = 1; const AHint: string = ''): TSettingsBuilder;
    /// <summary>Adds a field taking key input as a shortcut. The default is an empty string.</summary>
    function Keybinding(const AKey, ACaption: string; const AHint: string = ''): TSettingsBuilder;
    /// <summary>Adds a custom field specifying an app-registered renderer by key.</summary>
    function Custom(const AKey, ACaption, ACustomKind: string): TSettingsBuilder;

    { ── Modifiers of the previous field ── }
    /// <summary>Specifies a separate storage key for the last field of the current section. An empty key uses the
/// field's logical key.</summary>
    /// <remarks>Warning: the call is ignored if the current section has no field.</remarks>
    function Storage(const AStorageKey: string): TSettingsBuilder;
    /// <summary>If the current section has fields, records a display condition of the form <c>otherKey=value</c> on the
/// last field.</summary>
    /// <remarks>Warning: <c>TSettingsForm</c> does not evaluate this condition, so it does not affect field
    /// display.</remarks>
    function ShowIf(const ACond: string): TSettingsBuilder;
    /// <summary>Places the previous item's input cell wide in one line below the label.</summary>
    /// <returns>The builder itself (chaining).</returns>
    /// <remarks>Warning: use for cells holding long values such as paths or URLs: in the default layout
    ///   (label left, cell right) the width is half and only the end of the value shows.</remarks>
    function Wide: TSettingsBuilder;
    /// <summary>Keeps the previous item's description always visible below the item instead of as a
/// tooltip.</summary>
    /// <returns>The builder itself (chaining).</returns>
    /// <remarks>Warning: use only for text that must not be missed, like security warnings
    /// (<c>TSettingField.HintInline</c>).</remarks>
    function InlineHint: TSettingsBuilder;

    /// <summary>Closes the current section and returns the sections added so far as an array.</summary>
    function Build: TSettingsSchema;
  end;

/// <summary>Creates a select/radio item.</summary>
function Opt(const AValue, ACaption: string): TSettingOption;
/// <summary>Flat array [v1,c1, v2,c2, ...] to an option array.</summary>
function Opts(const APairs: array of string): TArray<TSettingOption>;

/// <summary>Converts a numeric setting value into the storage format (locale independent, '.' decimal
/// point).</summary>
/// <param name="AValue">Value.</param>
/// <returns>String to store.</returns>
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
