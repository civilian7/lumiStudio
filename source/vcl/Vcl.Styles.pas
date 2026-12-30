unit Vcl.Styles;

{ CSS for the platform's controls: the look of every control, form and
  part (a grid's header, a form's title bar) comes from style sheets, in this
  cascade, later winning:

    1. the default sheet (built in, below)
    2. the application's sheets   RegisterAppStyle
    3. the form's sheets          RegisterFormStyle (apply inside that form only)
    4. the control's own Style    (inline declarations, like style="...")

  Within one level: specificity, then order, as in CSS.

  Selectors: type (the control's class or an ancestor class, without the T:
  Button, Form, CustomerForm), #name (the component name), .class (the
  control's StyleClass words), :hover :active :focus :disabled, :root (the
  form), descendant (space) and child (>) combinators, and ::part for the
  parts of a control (Grid::header, Form::titlebar).

  Properties: color, background(-color), border, border-color, border-width,
  border-radius, font-family, font-size, font-weight, text-align, padding,
  height, caret-color, and custom properties (--name) with var(--name,
  fallback). color, font-*, text-align, caret-color and custom properties are
  inherited. Lengths are px (device independent).

  This unit knows nothing about controls: a control describes itself as a
  chain of TStyleNode (form ... itself) and gets a TStyle back. The same
  parser checks the sheets at build time (CheckStyles). }

interface

uses
  SysUtils, Classes, Math;

type
  { :checked - a check box, a toggle, a radio item that is on; :selected - an
    item, a tab, a row that is chosen (a control sets them in StyleStates) }
  TStyleState = (ssHover, ssActive, ssFocus, ssDisabled, ssChecked, ssSelected);
  TStyleStates = set of TStyleState;

  { $RRGGBB and an opacity; A = 0 is transparent (not drawn) }
  TStyleColor = record
    Rgb: Cardinal;
    A: Single;
  end;

  TTextAlign = (txStart, txCenter, txEnd);
  TGridAlign = (gaUnset, gaStretch, gaStart, gaCenter, gaEnd);

  { computed values of one element or part }
  TStyle = record
    Color, Background, BorderColor, CaretColor: TStyleColor;
    BorderWidth, BorderRadius, Padding, FontSize, Height: Single;
    FontFamily: string;
    FontWeight: Integer;
    TextAlign: TTextAlign;
    { FontFamily: the family list, comma-separated, first installed one wins }
    { custom properties, name=value, inherited }
    Vars: TStringArray;
    { transition: seconds over which a change of the color, background or
      border color is blended in (0: at once); not inherited }
    TransitionColor, TransitionBackground, TransitionBorder: Single;
    { grid layout (Vcl.LayoutForm), not inherited. The tracks as written ('' : not said); Gap -1: not said;
      a line number from 1 (0: not said) and a span; an alignment (gaUnset: not said) }
    GridTemplateColumns, GridTemplateRows, GridTemplateAreas: string;
    Gap: Single;
    GridColumn, GridColumnSpan, GridRow, GridRowSpan: Integer;
    JustifySelf, AlignSelf: TGridAlign;
  end;

  TGridTrackKind = (gtFixed, gtAuto, gtFraction);
  TGridTrack = record
    Kind: TGridTrackKind;
    { gtFixed: the length; gtFraction: the weight }
    Value: Single;
  end;
  TGridTracks = array of TGridTrack;

  { one name of grid-template-areas and the cells it covers (from 0) }
  TGridArea = record
    Name: string;
    Column, Row, ColumnSpan, RowSpan: Integer;
  end;
  TGridAreas = array of TGridArea;

  { the properties of a TStyle, for which of them the application said something (ComputeAuthoredStyle) }
  TStyleProp = (spColor, spBackground, spBorderColor, spBorderWidth, spBorderRadius, spPadding, spFontFamily,
    spFontSize, spFontWeight, spTextAlign);
  TStyleProps = set of TStyleProp;
  PStyleProps = ^TStyleProps;

  { what a selector sees of one element }
  TStyleNode = record
    Types: TStringArray;     // own class first, then its ancestors (no T)
    Id: string;
    Classes: TStringArray;
    States: TStyleStates;
    InlineStyle: string;
    { of InlineStyle: these say nothing, a value set after it holds instead }
    InlineLeftOut: TStyleProps;
  end;

  TStyleDiagnostic = record
    FileName: string;
    Line, Col: Integer;
    Code, Message: string;
  end;
  TStyleDiagnostics = array of TStyleDiagnostic;

{ grid-template-areas: '"NameLabel NameEdit" ". OkButton"' - a quoted string for a row, a name or . for a cell (none:
  no areas). False: not that, rows of different length, or a name whose cells are no rectangle }
function ParseGridAreas(const AValue: string; out AAreas: TGridAreas): Boolean;

{ grid-template-columns / -rows: "auto 1fr 120px 2fr", repeat(3, 1fr) (none: no tracks). False: not such a list }
function ParseGridTracks(const AValue: string; out ATracks: TGridTracks): Boolean;

{ Sheets. AEmbedded is the file's bytes as $embedstr gives them (UTF-8, one
  character per byte); AFileName names it in diagnostics. }
procedure RegisterAppStyle(const AEmbedded, AFileName: string);
procedure RegisterFormStyle(AFormClass: TClass; const AEmbedded, AFileName: string);
{ Drop AFormClass' own sheets (a tool that checks one form after another). }
procedure UnregisterFormStyles(AFormClass: TClass);
{ Replace the application's sheets at run time (themes): plain text. }
procedure SetAppStyleText(const AText, AFileName: string);

{ The computed style of AChain's last element (or of its part APart).
  AFormClass selects the form sheets. }
function ComputeStyle(const AChain: array of TStyleNode; const APart: string; AFormClass: TClass): TStyle;
{ The same, and AAuthored: the properties that the application's sheets, the form's sheets or the element's own Style
  declare for the element (or its part) itself - not the default sheet, not what is inherited. For a control that
  draws with another library's style system: it takes these over its own. }
function ComputeAuthoredStyle(const AChain: array of TStyleNode; const APart: string; AFormClass: TClass;
  out AAuthored: TStyleProps): TStyle; overload;
{ The same, and AOverChosen: those of them that go over a color the program set (Color, Font.Color). The element's own
  Style does, as an inline style does over a style sheet, and a rule for a state (:disabled, :focus, :checked, ...),
  which tells the user something the color would hide. The sheets' other rules do not. }
function ComputeAuthoredStyle(const AChain: array of TStyleNode; const APart: string; AFormClass: TClass;
  out AAuthored, AOverChosen: TStyleProps): TStyle; overload;

{ Bumped whenever a sheet changes: cached styles older than this are stale. }
function StyleGeneration: Integer;
procedure StylesChanged;

{ Called after every StylesChanged (a sheet, the color scheme, Windows' theme
  or accent color changed): for what draws with colors the cascade does not
  reach - another component library's theme, for one. }
type
  TStyleListener = procedure;
procedure AddStyleListener(AListener: TStyleListener);
procedure RemoveStyleListener(AListener: TStyleListener);

{ A custom property (--name) as the root sees it, var() resolved; '' when no
  sheet defines it. AFormClass adds that form's sheets. }
function StyleVariable(const AName: string; AFormClass: TClass = nil): string;
{ The same, as a color: False when it is not defined or not a color. }
function TryStyleVariableColor(const AName: string; out AColor: TStyleColor; AFormClass: TClass = nil): Boolean;
{ The names of the custom properties the root has (each once). }
function StyleVariableNames(AFormClass: TClass = nil): TStringArray;

type
  { light or dark: what light-dark(a, b) picks and which
    @media (prefers-color-scheme: ...) rules apply. csSystem follows the
    user's Windows setting (apps: light / dark). }
  TColorScheme = (csSystem, csLight, csDark);

procedure SetColorScheme(AScheme: TColorScheme);
function ColorScheme: TColorScheme;
{ the scheme in effect: csSystem resolved }
function DarkScheme: Boolean;
{ from here to EndSchemeView this thread computes styles as if ADark were the scheme (what a sheet would look like in the
  other one): the application's scheme stays, nothing is redrawn. Returns what EndSchemeView is given. }
function BeginSchemeView(ADark: Boolean): Integer;
procedure EndSchemeView(ASaved: Integer);

{ Build-time check of every registered sheet. AKnownType tells whether a type
  selector names a control class; AFormNames gives the component names of a
  form class (for #name in its sheets). }
type
  TKnownType = function(const AName: string): Boolean;
  TFormNames = function(AFormClass: TClass): TStringArray;
function CheckStyles(AKnownType: TKnownType; AFormNames: TFormNames): TStyleDiagnostics;

{ Another control library styled from the application's sheets (one place for
  an application's look). RegisterForeignStyleTypes('SC'): a rule whose type
  starts with SC is that library's - the build check leaves its type, parts
  and - unless it registers them (RegisterForeignStyleProperties) - property
  names to it (variables must still be defined), and
  ForeignStyleText('SC') gives those rules in the library's own syntax:
  T<type>[.class][::part][:state] (one compound, one class, one state; :active
  as :pressed), variables resolved, colors as #rrggbb or transparent (so
  light-dark(), color-mix(), AccentColor work for it), in the current scheme.
  Only the application sheets (RegisterAppStyle, SetAppStyleText). A rule of
  one class and no type (.primary) is the library's too: .primary.
  ForeignStyleTextOf: the same for style sheets given as text (a form
  designer's: the sheets of the application it designs, not its own), with the
  default sheet's variables under them. }
procedure RegisterForeignStyleTypes(const APrefix: string);
{ Another library's types by name (its controls' class names without the T: Bevel for TBevel), for when no
  prefix tells them apart; AOwner is what ForeignStyleText is asked with. }
procedure RegisterForeignStyleTypeNames(const AOwner: string; const ANames: array of string);
{ The properties AOwner's rules may set, and whether it reads a value (as ForeignStyleText gives it): another property is
  LUMI2002 in the build check, a value it does not read LUMI2003, as in the platform's own rules. }
type
  TStyleValueReads = function(const AName, AValue: string): Boolean;

procedure RegisterForeignStyleProperties(const AOwner: string; const ANames: array of string;
  AReads: TStyleValueReads = nil);
function ForeignStyleText(const APrefix: string): string;
{ The application's :root font (font-family, font-size as written; '' when it sets none) - not the built-in sheet's. }
procedure AppRootFont(out AFamily, ASize: string);
function ForeignStyleTextOf(const ASheets: array of string; const APrefix: string): string;
{ The variables (--name) of style sheets given as text, the default sheet's under them, each as 'name=value' with its
  var() resolved in the current scheme, and the :root font of ASheets (as written; '' none) - a form designer's
  tokens for the application it designs. }
procedure SheetVariablesOf(const ASheets: array of string; out AVariables: TStringArray; out AFamily, ASize: string);

{ AFrom blended toward ATo: AProgress 0 is AFrom, 1 is ATo (channels and opacity). }
function MixColor(const AFrom, ATo: TStyleColor; AProgress: Single): TStyleColor;

var
  { milliseconds, for transitions (GetTickCount64; tests set their own) }
  StyleClock: function: QWord;

{ Values a control draws with. }
function StyleColorOf(ARgb: Cardinal; AAlpha: Single = 1): TStyleColor;

{ A color in any CSS form, for code: CssColor('oklch(0.62 0.16 250)'),
  CssColor('color-mix(in oklch, AccentColor 70%, white)'). EConvertError when
  it is not one. }
function CssColor(const AText: string): TStyleColor;

var
  { Windows' system colors for AccentColor, Canvas, ...: set by Vcl.Base.Forms;
    ARgb holds the default and receives the current value ($RRGGBB). }
  SystemColorHook: procedure(const AName: string; var ARgb: Cardinal);
  { Windows' app theme: True when the user chose dark (set by Vcl.Base.Forms) }
  SystemDarkHook: function: Boolean;

implementation

const
  DefaultSheet =
    ':root {' + LineEnding +
    { Office's (Fluent 2) colors. The accent is Office's blue, not Windows' accent color: a strong system accent
      made every primary button, selection and focus border as loud as the user's wallpaper color. An application
      that wants the system's writes --accent: AccentColor in its own sheet. }
    '  --accent: light-dark(#0f6cbd, #2675c9);' + LineEnding +
    '  --text: light-dark(#242424, #f5f5f5); --muted: light-dark(#a6a6a6, #7c7c7c);' + LineEnding +
    '  --border: light-dark(#d1d1d1, #525252); --window: light-dark(#ffffff, #292929);' + LineEnding +
    '  --face: light-dark(#f5f5f5, #1f1f1f); --control: light-dark(#ffffff, #2e2e2e);' + LineEnding +
    { hover and pressed are seen on the control's color, on the window's and on the face's alike: a tool bar's item,
      a tab, a status panel lie on the face with no color of their own. Fluent's steps for the face (light: neutral
      background 3 hover / pressed, grey 92 / 84) and, in the dark, the hover of the window (background 1 hover, grey
      24) with the pressed of the face (background 2 pressed, grey 8). #f5f5f5 / #1f1f1f here were the face itself. }
    '  --control-hover: light-dark(#ebebeb, #3d3d3d); --control-active: light-dark(#d6d6d6, #141414);' + LineEnding +
    '  background-color: var(--face); color: var(--text);' + LineEnding +
    '  font-family: "Malgun Gothic", "Segoe UI"; font-size: 13px;' + LineEnding +
    '}' + LineEnding +
    'TitleBar { height: 32px; background-color: var(--face); color: var(--text); }' + LineEnding +
    'TitleBar::caption { padding: 12px; font-size: 12px; }' + LineEnding +
    'CaptionButton { font-family: "Segoe Fluent Icons", "Segoe MDL2 Assets"; font-size: 10px; text-align: center;' +
      ' transition: background-color 120ms, color 120ms; }' + LineEnding +
    'CaptionButton:hover { background-color: light-dark(rgb(0 0 0 / 6%), rgb(255 255 255 / 8%)); }' + LineEnding +
    'CaptionButton:active { background-color: light-dark(rgb(0 0 0 / 12%), rgb(255 255 255 / 14%)); }' + LineEnding +
    'CaptionButton.close:hover { background-color: #c42b1c; color: #ffffff; }' + LineEnding +
    'CaptionButton.close:active { background-color: color-mix(in srgb, #c42b1c 80%, black); color: #ffffff; }' + LineEnding +
    'Button { background-color: var(--control); border: 1px solid var(--border); border-radius: 4px; text-align: center; }' + LineEnding +
    'Button:hover { background-color: var(--control-hover); }' + LineEnding +
    'Button:active { background-color: var(--control-active); }' + LineEnding +
    'Button:focus { border-color: var(--accent); }' + LineEnding +
    'Button:disabled { color: var(--muted); }' + LineEnding +
    'Button::icon { font-family: "Segoe Fluent Icons", "Segoe MDL2 Assets"; font-size: 14px; text-align: start; }' + LineEnding +
    'Edit { background-color: var(--window); border: 1px solid var(--border); border-radius: 4px; padding: 6px; }' + LineEnding +
    'Edit:focus { border-color: var(--accent); }' + LineEnding +
    'CheckBox::box { background-color: var(--window); border: 1px solid var(--muted); border-radius: 3px; }' + LineEnding +
    'CheckBox:checked::box { background-color: var(--accent); border-color: var(--accent); }' + LineEnding +
    'CheckBox::mark { font-family: "Segoe Fluent Icons", "Segoe MDL2 Assets"; font-size: 11px; color: #ffffff; text-align: center; }' + LineEnding +
    'CheckBox:focus::box { border-color: var(--accent); }' + LineEnding +
    'RadioButton::box { background-color: var(--window); border: 1px solid var(--muted); border-radius: 8px; }' + LineEnding +
    'RadioButton:checked::box { background-color: var(--window); border-color: var(--accent); }' + LineEnding +
    'RadioButton::mark { color: var(--accent); }' + LineEnding +
    'GroupBox { border: 1px solid var(--border); border-radius: 4px; }' + LineEnding +
    'GroupBox::caption { background-color: var(--face); padding: 4px; }' + LineEnding +
    'Panel { background-color: var(--face); border: 1px solid var(--border); text-align: center; padding: 4px; }' + LineEnding +
    'Grid { background-color: var(--window); border: 1px solid var(--border); }' + LineEnding +
    'Grid::header { background-color: light-dark(#f5f5f5, #262626); font-weight: bold; border-color: var(--border); }' + LineEnding +
    'Grid::gridline { border-color: light-dark(#ececec, #333333); }' + LineEnding +
    'Grid::row-selected { background-color: light-dark(#ebf3fc, #0c3b5e); }' + LineEnding +
    'Grid::row-modified { background-color: light-dark(#fff8e6, #3b331f); }' + LineEnding +
    'Grid::indicator { color: var(--accent); }' + LineEnding +
    'Grid::indicator-modified { color: light-dark(#b07000, #e2a33a); font-weight: bold; }' + LineEnding +
    'Grid::cell-focus { border-color: var(--accent); }' + LineEnding;

type
  TCompound = record
    TypeName, Id, Part: string;
    Classes: TStringArray;
    States: TStyleStates;
    Root: Boolean;
    Combinator: Char;   // how it relates to the compound before it: ' ' or '>' (#0 for the first)
  end;

  TDecl = record
    Name, Value: string;
    Line, Col: Integer;
  end;

  { the rules of an @media (prefers-color-scheme: ...) block apply in that
    scheme only; rsNever: an @-rule that is not supported }
  TRuleScheme = (rsAny, rsLight, rsDark, rsNever);

  TRule = class
    Compounds: array of TCompound;
    Decls: array of TDecl;
    Specificity: Integer;   // ids * 10000 + classes/states * 100 + types
    Line, Col: Integer;
    { inside @media (prefers-color-scheme: ...): which scheme it applies in }
    Scheme: TRuleScheme;
  end;

  TSheet = class
    FileName: string;
    FormClass: TClass;   // nil: default or application level
    Rules: TList;
    Errors: TStyleDiagnostics;
    constructor Create(const AText, AFileName: string);
    destructor Destroy; override;
  end;

var
  GLock: TRTLCriticalSection;
  GDefault: TSheet;
  GApp, GForm: TList;
  GGeneration: Integer = 1;

function StyleColorOf(ARgb: Cardinal; AAlpha: Single): TStyleColor;
begin
  Result.Rgb := ARgb and $FFFFFF;
  Result.A := AAlpha;
end;

function MixColor(const AFrom, ATo: TStyleColor; AProgress: Single): TStyleColor;
begin
  if AProgress <= 0 then
    Exit(AFrom);
  if AProgress >= 1 then
    Exit(ATo);
  Result.Rgb := 0;
  for var Shift in [0, 8, 16] do
  begin
    var FromChannel := (AFrom.Rgb shr Shift) and $FF;
    var ToChannel := (ATo.Rgb shr Shift) and $FF;
    Result.Rgb := Result.Rgb or (Cardinal(Round(FromChannel + (Integer(ToChannel) - Integer(FromChannel)) * AProgress)) shl Shift);
  end;
  Result.A := AFrom.A + (ATo.A - AFrom.A) * AProgress;
end;

function DefaultStyleClock: QWord;
begin
  Result := GetTickCount64;
end;

function StyleGeneration: Integer;
begin
  Result := GGeneration;
end;

var
  GScheme: TColorScheme = csSystem;
  GSystemDark: Boolean;
  GSystemDarkGeneration: Integer;

threadvar
  { BeginSchemeView's: 0 none, 1 light, 2 dark }
  GSchemeView: Integer;

var
  GListeners: array of TStyleListener;

procedure StylesChanged;
begin
  AtomicIncrement(GGeneration);
  for var Listener in Copy(GListeners) do
    Listener();
end;

procedure AddStyleListener(AListener: TStyleListener);
begin
  GListeners := GListeners + [AListener];
end;

procedure RemoveStyleListener(AListener: TStyleListener);
begin
  for var Index := High(GListeners) downto 0 do
    if @GListeners[Index] = @AListener then
      Delete(GListeners, Index, 1);
end;

procedure SetColorScheme(AScheme: TColorScheme);
begin
  if AScheme = GScheme then
    Exit;
  GScheme := AScheme;
  StylesChanged;
end;

function ColorScheme: TColorScheme;
begin
  Result := GScheme;
end;

function BeginSchemeView(ADark: Boolean): Integer;
begin
  Result := GSchemeView;
  GSchemeView := if ADark then 2 else 1;
end;

procedure EndSchemeView(ASaved: Integer);
begin
  GSchemeView := ASaved;
end;

function DarkScheme: Boolean;
begin
  if GSchemeView <> 0 then
    Exit(GSchemeView = 2);
  case GScheme of
    csLight: Exit(False);
    csDark: Exit(True);
  end;
  { the Windows setting, read again when the styles change (WM_SETTINGCHANGE) }
  if GSystemDarkGeneration <> GGeneration then
  begin
    GSystemDark := Assigned(SystemDarkHook) and SystemDarkHook();
    GSystemDarkGeneration := GGeneration;
  end;
  Result := GSystemDark;
end;

function SchemeApplies(ARule: TRule): Boolean;
begin
  Result := case ARule.Scheme of
    rsAny: True;
    rsLight: not DarkScheme;
    rsDark: DarkScheme;
  else
    False;
end;

function DecodeEmbedded(const S: string): string;
var
  B: TBytes;
  I: Integer;
begin
  SetLength(B, Length(S));
  for I := 1 to Length(S) do
    B[I - 1] := Byte(Ord(S[I]));
  Result := TEncoding.UTF8.GetString(B);
  if (Result <> '') and (Result[1] = #$FEFF) then
    Delete(Result, 1, 1);
end;

{ ---- parsing ---- }

procedure AddError(var AErrors: TStyleDiagnostics; const AFile: string; ALine, ACol: Integer; const ACode, AMsg: string);
begin
  SetLength(AErrors, Length(AErrors) + 1);
  with AErrors[High(AErrors)] do
  begin
    FileName := AFile;
    Line := ALine;
    Col := ACol;
    Code := ACode;
    Message := AMsg;
  end;
end;

procedure PushStr(var A: TStringArray; const S: string);
begin
  SetLength(A, Length(A) + 1);
  A[High(A)] := S;
end;

function StateCount(S: TStyleStates): Integer;
var
  X: TStyleState;
begin
  Result := 0;
  for X in S do Inc(Result);
end;

function IsIdentChar(C: Char): Boolean;
begin
  Result := CharInSet(C, ['a'..'z', 'A'..'Z', '0'..'9', '_', '-']) or (Ord(C) > 127);
end;

{ One selector (no commas) into compounds; False with a message. }
function ParseSelector(const S: string; out ARule: TRule; out AError: string): Boolean;
var
  I, N: Integer;
  C: TCompound;
  Comb: Char;
  Have: Boolean;

  function Ident: string;
  var
    J: Integer;
  begin
    J := I;
    while (I <= N) and IsIdentChar(S[I]) do Inc(I);
    Result := Copy(S, J, I - J);
  end;

  procedure Flush;
  begin
    if not Have then
      Exit;
    C.Combinator := Comb;
    SetLength(ARule.Compounds, Length(ARule.Compounds) + 1);
    ARule.Compounds[High(ARule.Compounds)] := C;
    Have := False;
    Comb := ' ';
    C := Default(TCompound);
  end;

var
  W: string;
begin
  ARule := TRule.Create;
  AError := '';
  N := Length(S);
  I := 1;
  C := Default(TCompound);
  Comb := #0;
  Have := False;
  while I <= N do
  begin
    case S[I] of
      ' ', #9, #10, #13:
        begin
          Flush;
          Inc(I);
        end;
      '>':
        begin
          Flush;
          if Length(ARule.Compounds) = 0 then begin AError := '">" needs an element before it'; Exit(False); end;
          Comb := '>';
          Inc(I);
        end;
      '*':
        begin
          Have := True;
          Inc(I);
        end;
      '#':
        begin
          Inc(I);
          C.Id := Ident;
          if C.Id = '' then begin AError := 'a name is expected after #'; Exit(False); end;
          Have := True;
        end;
      '.':
        begin
          Inc(I);
          W := Ident;
          if W = '' then begin AError := 'a class is expected after .'; Exit(False); end;
          PushStr(C.Classes, W);
          Have := True;
        end;
      ':':
        begin
          Inc(I);
          if (I <= N) and (S[I] = ':') then
          begin
            Inc(I);
            C.Part := LowerCase(Ident);
            if C.Part = '' then begin AError := 'a part name is expected after ::'; Exit(False); end;
          end
          else
          begin
            W := LowerCase(Ident);
            if W = 'hover' then Include(C.States, ssHover)
            else if (W = 'active') or (W = 'pressed') then Include(C.States, ssActive)
            else if W = 'focus' then Include(C.States, ssFocus)
            else if W = 'disabled' then Include(C.States, ssDisabled)
            else if W = 'checked' then Include(C.States, ssChecked)
            else if W = 'selected' then Include(C.States, ssSelected)
            else if W = 'root' then C.Root := True
            else begin AError := 'LUMI2006:unknown pseudo-class :' + W; Exit(False); end;
          end;
          Have := True;
        end;
    else
      if IsIdentChar(S[I]) then
      begin
        C.TypeName := Ident;
        Have := True;
      end
      else
      begin
        AError := 'unexpected "' + S[I] + '" in the selector';
        Exit(False);
      end;
    end;
  end;
  Flush;
  if Length(ARule.Compounds) = 0 then begin AError := 'empty selector'; Exit(False); end;
  { a part belongs to the last element only }
  for I := 0 to High(ARule.Compounds) - 1 do
    if ARule.Compounds[I].Part <> '' then begin AError := 'a ::part can only end a selector'; Exit(False); end;
  for C in ARule.Compounds do
  begin
    Inc(ARule.Specificity, Ord(C.Id <> '') * 10000 + (Length(C.Classes) + StateCount(C.States) + Ord(C.Root) +
      Ord(C.Part <> '')) * 100 + Ord(C.TypeName <> ''));
  end;
  Result := True;
end;

procedure BlankComments(var S: string);
var
  I: Integer;
  InComment: Boolean;
begin
  InComment := False;
  I := 1;
  while I <= Length(S) do
  begin
    if not InComment and (S[I] = '/') and (I < Length(S)) and (S[I + 1] = '*') then
      InComment := True;
    if InComment then
    begin
      if (S[I] = '*') and (I < Length(S)) and (S[I + 1] = '/') then
      begin
        S[I] := ' ';
        S[I + 1] := ' ';
        InComment := False;
        Inc(I, 2);
        Continue;
      end;
      if not CharInSet(S[I], [#10, #13]) then
        S[I] := ' ';
    end;
    Inc(I);
  end;
end;

constructor TSheet.Create(const AText, AFileName: string);
var
  I, N, Line, Col, SelLine, SelCol: Integer;
  Sel, Body: string;

  procedure Advance;
  begin
    if AText[I] = #10 then begin Inc(Line); Col := 1; end else Inc(Col);
    Inc(I);
  end;

  procedure SkipSpaceAndComments;
  begin
    while I <= N do
      if CharInSet(AText[I], [' ', #9, #10, #13]) then
        Advance
      else if (AText[I] = '/') and (I < N) and (AText[I + 1] = '*') then
      begin
        Advance; Advance;
        while (I <= N) and not ((AText[I] = '*') and (I < N) and (AText[I + 1] = '/')) do Advance;
        if I > N then
        begin
          AddError(Errors, FileName, Line, Col, 'LUMI2001', 'unterminated comment');
          Exit;
        end;
        Advance; Advance;
      end
      else
        Break;
  end;

  procedure ParseBody(const ARules: array of TRule; ALine, ACol: Integer);
  var
    J, DLine, DCol, P: Integer;
    D: TDecl;
    Part: string;
    R: TRule;
  begin
    { declarations "name: value;" with positions }
    J := 1;
    DLine := ALine;
    DCol := ACol;
    while J <= Length(Body) do
    begin
      while (J <= Length(Body)) and CharInSet(Body[J], [' ', #9, #10, #13, ';']) do
      begin
        if Body[J] = #10 then begin Inc(DLine); DCol := 1; end else Inc(DCol);
        Inc(J);
      end;
      if J > Length(Body) then
        Break;
      P := J;
      D.Line := DLine;
      D.Col := DCol;
      while (J <= Length(Body)) and (Body[J] <> ';') do
      begin
        if Body[J] = #10 then begin Inc(DLine); DCol := 1; end else Inc(DCol);
        Inc(J);
      end;
      Part := Copy(Body, P, J - P);
      if Pos(':', Part) = 0 then
      begin
        AddError(Errors, FileName, D.Line, D.Col, 'LUMI2001', '"name: value" expected, found "' + Trim(Part) + '"');
        Continue;
      end;
      D.Name := LowerCase(Trim(Copy(Part, 1, Pos(':', Part) - 1)));
      if Copy(D.Name, 1, 2) = '--' then
        D.Name := Trim(Copy(Part, 1, Pos(':', Part) - 1));   // custom properties keep their case
      D.Value := Trim(Copy(Part, Pos(':', Part) + 1, MaxInt));
      for R in ARules do
      begin
        SetLength(R.Decls, Length(R.Decls) + 1);
        R.Decls[High(R.Decls)] := D;
      end;
    end;
  end;

var
  Sels: TStringArray;
  Made: array of TRule;
  R: TRule;
  Err, S1: string;
  BodyLine, BodyCol: Integer;
  InMedia: Boolean;
  MediaScheme: TRuleScheme;
  MediaLine, MediaCol: Integer;
begin
  inherited Create;
  FileName := AFileName;
  Rules := TList.Create;
  N := Length(AText);
  I := 1;
  Line := 1;
  Col := 1;
  InMedia := False;
  MediaScheme := rsAny;
  MediaLine := 0;
  MediaCol := 0;
  while True do
  begin
    SkipSpaceAndComments;
    if I > N then
      Break;
    { the end of an @media block }
    if InMedia and (AText[I] = '}') then
    begin
      Advance;
      InMedia := False;
      MediaScheme := rsAny;
      Continue;
    end;
    SelLine := Line;
    SelCol := Col;
    Sel := '';
    while (I <= N) and (AText[I] <> '{') and (AText[I] <> '}') do
    begin
      Sel := Sel + AText[I];
      Advance;
    end;
    if (I > N) or (AText[I] = '}') then
    begin
      AddError(Errors, FileName, SelLine, SelCol, 'LUMI2001', '"{" expected after "' + Trim(Sel) + '"');
      if I <= N then Advance;
      Continue;
    end;
    Advance;   // {
    // @media (prefers-color-scheme: light | dark) { rules }
    if Trim(Sel).StartsWith('@') then
    begin
      var Condition := LowerCase(StringReplace(Trim(Sel), ' ', '', [rfReplaceAll]));
      MediaScheme := rsNever;
      if InMedia then
        AddError(Errors, FileName, SelLine, SelCol, 'LUMI2001', 'an @-rule inside @media')
      else if Condition = '@media(prefers-color-scheme:dark)' then
        MediaScheme := rsDark
      else if Condition = '@media(prefers-color-scheme:light)' then
        MediaScheme := rsLight
      else
        AddError(Errors, FileName, SelLine, SelCol, 'LUMI2001',
          '"' + Trim(Sel) + '": only @media (prefers-color-scheme: light) and (prefers-color-scheme: dark) are supported');
      InMedia := True;
      MediaLine := SelLine;
      MediaCol := SelCol;
      Continue;
    end;
    BodyLine := Line;
    BodyCol := Col;
    Body := '';
    while (I <= N) and (AText[I] <> '}') do
    begin
      if AText[I] = '{' then
      begin
        AddError(Errors, FileName, Line, Col, 'LUMI2001', 'nested "{" (no closing "}" before it?)');
        Break;
      end;
      Body := Body + AText[I];
      Advance;
    end;
    if I > N then
      AddError(Errors, FileName, SelLine, SelCol, 'LUMI2001', 'the rule is not closed with "}"')
    else if AText[I] = '}' then
      Advance;
    { comments in the body become blanks: positions and line breaks stay }
    BlankComments(Body);
    Made := nil;
    Sels := Trim(Sel).Split([',']);
    for S1 in Sels do
    begin
      if not ParseSelector(Trim(S1), R, Err) then
      begin
        R.Free;
        if Copy(Err, 1, 9) = 'LUMI2006:' then
          AddError(Errors, FileName, SelLine, SelCol, 'LUMI2006', Copy(Err, 10, MaxInt))
        else
          AddError(Errors, FileName, SelLine, SelCol, 'LUMI2001', 'selector "' + Trim(S1) + '": ' + Err);
        Continue;
      end;
      R.Line := SelLine;
      R.Col := SelCol;
      R.Scheme := MediaScheme;
      SetLength(Made, Length(Made) + 1);
      Made[High(Made)] := R;
      Rules.Add(R);
    end;
    ParseBody(Made, BodyLine, BodyCol);
  end;
  if InMedia then
    AddError(Errors, FileName, MediaLine, MediaCol, 'LUMI2001', 'the @media block is not closed with "}"');
end;

destructor TSheet.Destroy;
var
  I: Integer;
begin
  for I := 0 to Rules.Count - 1 do
    TRule(Rules[I]).Free;
  Rules.Free;
  inherited Destroy;
end;

{ ---- registration ---- }

procedure RegisterAppStyle(const AEmbedded, AFileName: string);
begin
  EnterCriticalSection(GLock);
  try
    GApp.Add(TSheet.Create(DecodeEmbedded(AEmbedded), AFileName));
  finally
    LeaveCriticalSection(GLock);
  end;
  StylesChanged;
end;

procedure SetAppStyleText(const AText, AFileName: string);
var
  I: Integer;
begin
  EnterCriticalSection(GLock);
  try
    for I := 0 to GApp.Count - 1 do
      TSheet(GApp[I]).Free;
    GApp.Clear;
    GApp.Add(TSheet.Create(AText, AFileName));
  finally
    LeaveCriticalSection(GLock);
  end;
  StylesChanged;
end;

procedure UnregisterFormStyles(AFormClass: TClass);
begin
  EnterCriticalSection(GLock);
  try
    for var I := GForm.Count - 1 downto 0 do
      if TSheet(GForm[I]).FormClass = AFormClass then
      begin
        TSheet(GForm[I]).Free;
        GForm.Delete(I);
      end;
  finally
    LeaveCriticalSection(GLock);
  end;
  StylesChanged;
end;

procedure RegisterFormStyle(AFormClass: TClass; const AEmbedded, AFileName: string);
var
  S: TSheet;
begin
  S := TSheet.Create(DecodeEmbedded(AEmbedded), AFileName);
  S.FormClass := AFormClass;
  EnterCriticalSection(GLock);
  try
    GForm.Add(S);
  finally
    LeaveCriticalSection(GLock);
  end;
  StylesChanged;
end;

{ ---- values ---- }

{ ---- colors: CSS Color 4/5 ----

  #rgb #rgba #rrggbb #rrggbbaa, the 148 named colors, transparent,
  currentColor, system colors (AccentColor, AccentColorText, Canvas,
  CanvasText, ...: Windows' settings through SystemColorHook),
  rgb() rgba() hsl() hsla() hwb() lab() lch() oklab() oklch() in the modern
  space-separated form ("oklch(0.6 0.15 250 / 80%)") and, for rgb/hsl, the
  legacy comma form; color-mix(in srgb|srgb-linear|oklab|oklch|lab|lch|hsl, a p%, b p%).
  Results are sRGB, clipped to the gamut. }

const
  NamedColors =
    'aliceblue:f0f8ff antiquewhite:faebd7 aqua:00ffff aquamarine:7fffd4 azure:f0ffff beige:f5f5dc ' +
    'bisque:ffe4c4 black:000000 blanchedalmond:ffebcd blue:0000ff blueviolet:8a2be2 brown:a52a2a ' +
    'burlywood:deb887 cadetblue:5f9ea0 chartreuse:7fff00 chocolate:d2691e coral:ff7f50 cornflowerblue:6495ed ' +
    'cornsilk:fff8dc crimson:dc143c cyan:00ffff darkblue:00008b darkcyan:008b8b darkgoldenrod:b8860b ' +
    'darkgray:a9a9a9 darkgreen:006400 darkgrey:a9a9a9 darkkhaki:bdb76b darkmagenta:8b008b ' +
    'darkolivegreen:556b2f darkorange:ff8c00 darkorchid:9932cc darkred:8b0000 darksalmon:e9967a ' +
    'darkseagreen:8fbc8f darkslateblue:483d8b darkslategray:2f4f4f darkslategrey:2f4f4f darkturquoise:00ced1 ' +
    'darkviolet:9400d3 deeppink:ff1493 deepskyblue:00bfff dimgray:696969 dimgrey:696969 dodgerblue:1e90ff ' +
    'firebrick:b22222 floralwhite:fffaf0 forestgreen:228b22 fuchsia:ff00ff gainsboro:dcdcdc ghostwhite:f8f8ff ' +
    'gold:ffd700 goldenrod:daa520 gray:808080 green:008000 greenyellow:adff2f grey:808080 honeydew:f0fff0 ' +
    'hotpink:ff69b4 indianred:cd5c5c indigo:4b0082 ivory:fffff0 khaki:f0e68c lavender:e6e6fa ' +
    'lavenderblush:fff0f5 lawngreen:7cfc00 lemonchiffon:fffacd lightblue:add8e6 lightcoral:f08080 ' +
    'lightcyan:e0ffff lightgoldenrodyellow:fafad2 lightgray:d3d3d3 lightgreen:90ee90 lightgrey:d3d3d3 ' +
    'lightpink:ffb6c1 lightsalmon:ffa07a lightseagreen:20b2aa lightskyblue:87cefa lightslategray:778899 ' +
    'lightslategrey:778899 lightsteelblue:b0c4de lightyellow:ffffe0 lime:00ff00 limegreen:32cd32 linen:faf0e6 ' +
    'magenta:ff00ff maroon:800000 mediumaquamarine:66cdaa mediumblue:0000cd mediumorchid:ba55d3 ' +
    'mediumpurple:9370db mediumseagreen:3cb371 mediumslateblue:7b68ee mediumspringgreen:00fa9a ' +
    'mediumturquoise:48d1cc mediumvioletred:c71585 midnightblue:191970 mintcream:f5fffa mistyrose:ffe4e1 ' +
    'moccasin:ffe4b5 navajowhite:ffdead navy:000080 oldlace:fdf5e6 olive:808000 olivedrab:6b8e23 ' +
    'orange:ffa500 orangered:ff4500 orchid:da70d6 palegoldenrod:eee8aa palegreen:98fb98 ' +
    'paleturquoise:afeeee palevioletred:db7093 papayawhip:ffefd5 peachpuff:ffdab9 peru:cd853f pink:ffc0cb ' +
    'plum:dda0dd powderblue:b0e0e6 purple:800080 rebeccapurple:663399 red:ff0000 rosybrown:bc8f8f ' +
    'royalblue:4169e1 saddlebrown:8b4513 salmon:fa8072 sandybrown:f4a460 seagreen:2e8b57 seashell:fff5ee ' +
    'sienna:a0522d silver:c0c0c0 skyblue:87ceeb slateblue:6a5acd slategray:708090 slategrey:708090 ' +
    'snow:fffafa springgreen:00ff7f steelblue:4682b4 tan:d2b48c teal:008080 thistle:d8bfd8 tomato:ff6347 ' +
    'turquoise:40e0d0 violet:ee82ee wheat:f5deb3 white:ffffff whitesmoke:f5f5f5 yellow:ffff00 yellowgreen:9acd32';

type
  TRgbF = record R, G, B, A: Double; end;   // sRGB, 0..1 (may be out of gamut before clipping)

function NamedColor(const S: string; out C: TStyleColor): Boolean;
var
  P: Integer;
  Key: string;
begin
  Result := False;
  if SameText(S, 'transparent') then
  begin
    C.Rgb := 0;
    C.A := 0;
    Exit(True);
  end;
  Key := ' ' + LowerCase(S) + ':';
  P := Pos(Key, ' ' + NamedColors + ' ');
  if P = 0 then
    Exit;
  C.Rgb := StrToInt('$' + Copy(' ' + NamedColors + ' ', P + Length(Key), 6));
  C.A := 1;
  Result := True;
end;

{ system colors: Windows' own (accent, contrast themes) when a hook is set }
function SystemColor(const S: string; out C: TStyleColor): Boolean;
const
  Names: array[0..12] of string = ('accentcolor', 'accentcolortext', 'canvas', 'canvastext', 'field', 'fieldtext',
    'buttonface', 'buttontext', 'buttonborder', 'highlight', 'highlighttext', 'graytext', 'linktext');
  Defaults: array[0..12] of Cardinal = ($0067C0, $FFFFFF, $FFFFFF, $000000, $FFFFFF, $000000,
    $F0F0F0, $000000, $767676, $0078D7, $FFFFFF, $6D6D6D, $0066CC);
var
  I: Integer;
  V: Cardinal;
begin
  for I := 0 to High(Names) do
    if SameText(S, Names[I]) then
    begin
      V := Defaults[I];
      if Assigned(SystemColorHook) then
        SystemColorHook(Names[I], V);
      C.Rgb := V and $FFFFFF;
      C.A := 1;
      Exit(True);
    end;
  Result := False;
end;

function ToF(const C: TStyleColor): TRgbF;
begin
  Result.R := ((C.Rgb shr 16) and $FF) / 255;
  Result.G := ((C.Rgb shr 8) and $FF) / 255;
  Result.B := (C.Rgb and $FF) / 255;
  Result.A := C.A;
end;

function Clip01(X: Double): Double;
begin
  if X < 0 then Result := 0 else if X > 1 then Result := 1 else Result := X;
end;

function FromF(const F: TRgbF): TStyleColor;
begin
  Result.Rgb := Cardinal(Round(Clip01(F.R) * 255)) shl 16 or Cardinal(Round(Clip01(F.G) * 255)) shl 8 or
    Cardinal(Round(Clip01(F.B) * 255));
  Result.A := Clip01(F.A);
end;

function ToLinear(C: Double): Double;
begin
  if Abs(C) <= 0.04045 then Result := C / 12.92
  else Result := Sign(C) * Power((Abs(C) + 0.055) / 1.055, 2.4);
end;

function FromLinear(C: Double): Double;
begin
  if Abs(C) <= 0.0031308 then Result := 12.92 * C
  else Result := Sign(C) * (1.055 * Power(Abs(C), 1 / 2.4) - 0.055);
end;

function HueToRgb(H, S, L: Double): TRgbF;
  function F(N: Double): Double;
  var
    K, A: Double;
  begin
    K := N + H / 30;
    K := K - 12 * Floor(K / 12);
    A := S * Min(L, 1 - L);
    Result := L - A * Max(-1, Min(Min(K - 3, 9 - K), 1));
  end;
begin
  Result.R := F(0);
  Result.G := F(8);
  Result.B := F(4);
  Result.A := 1;
end;

procedure RgbToHsl(const C: TRgbF; out H, S, L: Double);
var
  Mx, Mn, D: Double;
begin
  Mx := Max(C.R, Max(C.G, C.B));
  Mn := Min(C.R, Min(C.G, C.B));
  L := (Mx + Mn) / 2;
  D := Mx - Mn;
  H := 0;
  S := 0;
  if D > 0 then
  begin
    if (L = 0) or (L = 1) then S := 0 else S := (Mx - L) / Min(L, 1 - L);
    if Mx = C.R then H := (C.G - C.B) / D + 6 * Ord(C.G < C.B)
    else if Mx = C.G then H := (C.B - C.R) / D + 2
    else H := (C.R - C.G) / D + 4;
    H := H * 60;
  end;
end;

function OklabToRgb(L, A, B: Double): TRgbF;
var
  L_, M_, S_, LL, MM, SS: Double;
begin
  L_ := L + 0.3963377774 * A + 0.2158037573 * B;
  M_ := L - 0.1055613458 * A - 0.0638541728 * B;
  S_ := L - 0.0894841775 * A - 1.2914855480 * B;
  LL := L_ * L_ * L_;
  MM := M_ * M_ * M_;
  SS := S_ * S_ * S_;
  Result.R := FromLinear(4.0767416621 * LL - 3.3077115913 * MM + 0.2309699292 * SS);
  Result.G := FromLinear(-1.2684380046 * LL + 2.6097574011 * MM - 0.3413193965 * SS);
  Result.B := FromLinear(-0.0041960863 * LL - 0.7034186147 * MM + 1.7076147010 * SS);
  Result.A := 1;
end;

procedure RgbToOklab(const C: TRgbF; out L, A, B: Double);
var
  R, G, Bl, LL, MM, SS: Double;
begin
  R := ToLinear(C.R); G := ToLinear(C.G); Bl := ToLinear(C.B);
  LL := Power(0.4122214708 * R + 0.5363325363 * G + 0.0514459929 * Bl, 1 / 3);
  MM := Power(0.2119034982 * R + 0.6806995451 * G + 0.1073969566 * Bl, 1 / 3);
  SS := Power(0.0883024619 * R + 0.2817188376 * G + 0.6299787005 * Bl, 1 / 3);
  L := 0.2104542553 * LL + 0.7936177850 * MM - 0.0040720468 * SS;
  A := 1.9779984951 * LL - 2.4285922050 * MM + 0.4505937099 * SS;
  B := 0.0259040371 * LL + 0.7827717662 * MM - 0.8086757660 * SS;
end;

{ CIE Lab (D50) -> sRGB, through XYZ D50 -> D65 (Bradford) }
function LabToRgb(L, A, B: Double): TRgbF;
const
  Eps = 216 / 24389;
  Kappa = 24389 / 27;
var
  Fx, Fy, Fz, X, Y, Z, X6, Y6, Z6: Double;
begin
  Fy := (L + 16) / 116;
  Fx := Fy + A / 500;
  Fz := Fy - B / 200;
  if Fx * Fx * Fx > Eps then X := Fx * Fx * Fx else X := (116 * Fx - 16) / Kappa;
  if L > Kappa * Eps then Y := Fy * Fy * Fy else Y := L / Kappa;
  if Fz * Fz * Fz > Eps then Z := Fz * Fz * Fz else Z := (116 * Fz - 16) / Kappa;
  X := X * 0.3457 / 0.3585;
  Z := Z * (1 - 0.3457 - 0.3585) / 0.3585;
  X6 := 0.9554734527042182 * X - 0.023098536874261423 * Y + 0.0632593086610217 * Z;
  Y6 := -0.028369706963208136 * X + 1.0099954580058226 * Y + 0.021041398966943008 * Z;
  Z6 := 0.012314001688319899 * X - 0.020507696433477912 * Y + 1.3303659366080753 * Z;
  Result.R := FromLinear(3.2409699419045226 * X6 - 1.537383177570094 * Y6 - 0.4986107602930034 * Z6);
  Result.G := FromLinear(-0.9692436362808796 * X6 + 1.8759675015077202 * Y6 + 0.04155505740717559 * Z6);
  Result.B := FromLinear(0.05563007969699366 * X6 - 0.20397695888897652 * Y6 + 1.0569715142428786 * Z6);
  Result.A := 1;
end;

{ one component: a number, a percentage of APercentOf, an angle (deg, rad,
  grad, turn) for hues, or none (0) }
function Component(const S: string; APercentOf: Double; AIsHue: Boolean; out V: Double): Boolean;
var
  T: string;
  FS: TFormatSettings;
  Mul: Double;
begin
  T := LowerCase(Trim(S));
  if T = 'none' then
  begin
    V := 0;
    Exit(True);
  end;
  Mul := 1;
  if (T <> '') and (T[Length(T)] = '%') then
  begin
    Delete(T, Length(T), 1);
    Mul := APercentOf / 100;
  end
  else if AIsHue and (Copy(T, Length(T) - 2, 3) = 'deg') then Delete(T, Length(T) - 2, 3)
  else if AIsHue and (Copy(T, Length(T) - 3, 4) = 'turn') then begin Delete(T, Length(T) - 3, 4); Mul := 360; end
  else if AIsHue and (Copy(T, Length(T) - 3, 4) = 'grad') then begin Delete(T, Length(T) - 3, 4); Mul := 0.9; end
  else if AIsHue and (Copy(T, Length(T) - 2, 3) = 'rad') then begin Delete(T, Length(T) - 2, 3); Mul := 180 / Pi; end;
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := TryStrToFloat(T, V, FS);
  if Result then V := V * Mul;
end;

{ "a b c / alpha" or "a, b, c, alpha" -> three components and alpha text }
function SplitArgs(const AArgs: string; out P: TStringArray; out AAlpha: string): Boolean;
var
  S: string;
  Slash: Integer;
begin
  S := Trim(AArgs);
  AAlpha := '';
  if Pos(',', S) > 0 then
  begin
    P := S.Split([',']);
    if Length(P) = 4 then
    begin
      AAlpha := Trim(P[3]);
      SetLength(P, 3);
    end;
  end
  else
  begin
    Slash := Pos('/', S);
    if Slash > 0 then
    begin
      AAlpha := Trim(Copy(S, Slash + 1, MaxInt));
      S := Trim(Copy(S, 1, Slash - 1));
    end;
    P := S.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
  end;
  Result := Length(P) = 3;
end;

function ParseColor(const AValue: string; out C: TStyleColor): Boolean; forward;

{ the arguments of a function, split on its top-level commas }
function TopSplit(const S: string): TStringArray;
begin
  Result := nil;
  var Depth := 0;
  var Start := 1;
  for var Index := 1 to Length(S) do
    if S[Index] = '(' then Inc(Depth)
    else if S[Index] = ')' then Dec(Depth)
    else if (S[Index] = ',') and (Depth = 0) then
    begin
      PushStr(Result, Copy(S, Start, Index - Start));
      Start := Index + 1;
    end;
  PushStr(Result, Copy(S, Start, MaxInt));
end;

{ color-mix(in <space> [shorter|longer hue], <color> [p%], <color> [p%]) }
function ColorMix(const AArgs: string; out C: TStyleColor): Boolean;
var
  Parts: TStringArray;
  Space: string;
  C1, C2: TStyleColor;
  P1, P2, Sum, W, Alpha: Double;
  F1, F2, F: TRgbF;
  L1, A1, B1, L2, A2, B2, H1, H2, Ch1, Ch2, S1, S2, Li1, Li2, DH: Double;

  { "<color> [p%]" }
  function Side(const S: string; out AColor: TStyleColor; out APct: Double): Boolean;
  var
    T: string;
    K: Integer;
  begin
    T := Trim(S);
    APct := -1;
    K := LastDelimiter(' ', T);
    if (K > 0) and (Copy(T, Length(T), 1) = '%') and (Pos(')', Copy(T, K, MaxInt)) = 0) then
    begin
      if not Component(Copy(T, K + 1, MaxInt), 100, False, APct) then Exit(False);
      T := Trim(Copy(T, 1, K - 1));
    end;
    Result := ParseColor(T, AColor);
  end;

begin
  Result := False;
  Parts := TopSplit(AArgs);
  if (Length(Parts) <> 3) or (LowerCase(Copy(Trim(Parts[0]), 1, 3)) <> 'in ') then Exit;
  Space := LowerCase(Trim(Copy(Trim(Parts[0]), 4, MaxInt)));
  Space := Trim(StringReplace(StringReplace(Space, 'shorter hue', '', []), 'longer hue', '', []));
  if not (Side(Parts[1], C1, P1) and Side(Parts[2], C2, P2)) then Exit;
  if (P1 < 0) and (P2 < 0) then begin P1 := 50; P2 := 50; end
  else if P1 < 0 then P1 := 100 - P2
  else if P2 < 0 then P2 := 100 - P1;
  Sum := P1 + P2;
  if Sum <= 0 then Exit;
  W := P2 / Sum;   // weight of the second color
  F1 := ToF(C1);
  F2 := ToF(C2);
  Alpha := F1.A * (1 - W) + F2.A * W;
  if (Space = 'srgb') then
  begin
    F.R := F1.R * (1 - W) + F2.R * W;
    F.G := F1.G * (1 - W) + F2.G * W;
    F.B := F1.B * (1 - W) + F2.B * W;
  end
  else if Space = 'srgb-linear' then
  begin
    F.R := FromLinear(ToLinear(F1.R) * (1 - W) + ToLinear(F2.R) * W);
    F.G := FromLinear(ToLinear(F1.G) * (1 - W) + ToLinear(F2.G) * W);
    F.B := FromLinear(ToLinear(F1.B) * (1 - W) + ToLinear(F2.B) * W);
  end
  else if (Space = 'oklab') or (Space = 'oklch') or (Space = 'lab') or (Space = 'lch') then
  begin
    { mixed in Oklab / OkLCh (lab and lch mix there too: close, and in gamut) }
    RgbToOklab(F1, L1, A1, B1);
    RgbToOklab(F2, L2, A2, B2);
    if (Space = 'oklab') or (Space = 'lab') then
      F := OklabToRgb(L1 * (1 - W) + L2 * W, A1 * (1 - W) + A2 * W, B1 * (1 - W) + B2 * W)
    else
    begin
      Ch1 := Sqrt(A1 * A1 + B1 * B1); Ch2 := Sqrt(A2 * A2 + B2 * B2);
      H1 := ArcTan2(B1, A1) * 180 / Pi; H2 := ArcTan2(B2, A2) * 180 / Pi;
      DH := H2 - H1;
      if DH > 180 then DH := DH - 360 else if DH < -180 then DH := DH + 360;
      H1 := (H1 + DH * W) * Pi / 180;
      Ch1 := Ch1 * (1 - W) + Ch2 * W;
      F := OklabToRgb(L1 * (1 - W) + L2 * W, Ch1 * Cos(H1), Ch1 * Sin(H1));
    end;
  end
  else if Space = 'hsl' then
  begin
    RgbToHsl(F1, H1, S1, Li1);
    RgbToHsl(F2, H2, S2, Li2);
    DH := H2 - H1;
    if DH > 180 then DH := DH - 360 else if DH < -180 then DH := DH + 360;
    F := HueToRgb(H1 + DH * W, S1 * (1 - W) + S2 * W, Li1 * (1 - W) + Li2 * W);
  end
  else
    Exit;
  F.A := Alpha;
  C := FromF(F);
  Result := True;
end;

function ParseColor(const AValue: string; out C: TStyleColor): Boolean;
var
  S, Fn, Args, AlphaText: string;
  V: Cardinal;
  P: TStringArray;
  X, Y, Z, A: Double;
  F: TRgbF;
  Open: Integer;

  function Hex(const H: string; out X: Cardinal): Boolean;
  var
    Code: Integer;
  begin
    Val('$' + H, X, Code);
    Result := (Code = 0) and (H <> '');
  end;

  function Alpha(out AA: Double): Boolean;
  begin
    if AlphaText = '' then begin AA := 1; Exit(True); end;
    Result := Component(AlphaText, 1, False, AA) and (AA >= 0) and (AA <= 1);
  end;

begin
  S := Trim(AValue);
  Result := False;
  if S = '' then
    Exit;
  if S[1] = '#' then
  begin
    S := Copy(S, 2, MaxInt);
    if not Hex(S, V) then Exit;
    case Length(S) of
      3: begin C.Rgb := ((V shr 8) and $F) * $110000 + ((V shr 4) and $F) * $1100 + (V and $F) * $11; C.A := 1; end;
      4: begin C.Rgb := ((V shr 12) and $F) * $110000 + ((V shr 8) and $F) * $1100 + ((V shr 4) and $F) * $11;
           C.A := (V and $F) * 17 / 255; end;
      6: begin C.Rgb := V; C.A := 1; end;
      8: begin C.Rgb := V shr 8; C.A := (V and $FF) / 255; end;
    else
      Exit;
    end;
    Exit(True);
  end;
  Open := Pos('(', S);
  if Open = 0 then
    Exit(NamedColor(S, C) or SystemColor(S, C));
  if S[Length(S)] <> ')' then Exit;
  Fn := LowerCase(Trim(Copy(S, 1, Open - 1)));
  Args := Copy(S, Open + 1, Length(S) - Open - 1);
  if Fn = 'color-mix' then
    Exit(ColorMix(Args, C));
  if Fn = 'light-dark' then
  begin
    { light-dark(<light>, <dark>): both must be colors; the scheme picks }
    P := TopSplit(Args);
    if (Length(P) <> 2) or not ParseColor(P[0], C) then Exit;
    var Dark: TStyleColor;
    if not ParseColor(P[1], Dark) then Exit;
    if DarkScheme then
      C := Dark;
    Exit(True);
  end;
  if not SplitArgs(Args, P, AlphaText) or not Alpha(A) then Exit;
  if (Fn = 'rgb') or (Fn = 'rgba') then
  begin
    if not (Component(P[0], 255, False, X) and Component(P[1], 255, False, Y) and Component(P[2], 255, False, Z)) then Exit;
    F.R := X / 255; F.G := Y / 255; F.B := Z / 255;
  end
  else if (Fn = 'hsl') or (Fn = 'hsla') then
  begin
    if not (Component(P[0], 360, True, X) and Component(P[1], 100, False, Y) and Component(P[2], 100, False, Z)) then Exit;
    F := HueToRgb(X, Y / 100, Z / 100);
  end
  else if Fn = 'hwb' then
  begin
    if not (Component(P[0], 360, True, X) and Component(P[1], 100, False, Y) and Component(P[2], 100, False, Z)) then Exit;
    Y := Y / 100; Z := Z / 100;
    if Y + Z >= 1 then
    begin
      F.R := Y / (Y + Z); F.G := F.R; F.B := F.R;
    end
    else
    begin
      F := HueToRgb(X, 1, 0.5);
      F.R := F.R * (1 - Y - Z) + Y; F.G := F.G * (1 - Y - Z) + Y; F.B := F.B * (1 - Y - Z) + Y;
    end;
  end
  else if Fn = 'oklab' then
  begin
    if not (Component(P[0], 1, False, X) and Component(P[1], 0.4, False, Y) and Component(P[2], 0.4, False, Z)) then Exit;
    F := OklabToRgb(X, Y, Z);
  end
  else if Fn = 'oklch' then
  begin
    if not (Component(P[0], 1, False, X) and Component(P[1], 0.4, False, Y) and Component(P[2], 360, True, Z)) then Exit;
    F := OklabToRgb(X, Y * Cos(Z * Pi / 180), Y * Sin(Z * Pi / 180));
  end
  else if Fn = 'lab' then
  begin
    if not (Component(P[0], 100, False, X) and Component(P[1], 125, False, Y) and Component(P[2], 125, False, Z)) then Exit;
    F := LabToRgb(X, Y, Z);
  end
  else if Fn = 'lch' then
  begin
    if not (Component(P[0], 100, False, X) and Component(P[1], 150, False, Y) and Component(P[2], 360, True, Z)) then Exit;
    F := LabToRgb(X, Y * Cos(Z * Pi / 180), Y * Sin(Z * Pi / 180));
  end
  else
    Exit;
  F.A := A;
  C := FromF(F);
  Result := True;
end;

function CssColor(const AText: string): TStyleColor;
begin
  if not ParseColor(AText, Result) then
    raise EConvertError.CreateFmt('not a CSS color: %s', [AText]);
end;

{ V split at the spaces outside parentheses }
function SplitOutsideParens(const V: string): TArray<string>;
begin
  Result := nil;
  var Depth := 0;
  var Part := '';
  for var Ch in V do
  begin
    if Ch = '(' then
      Inc(Depth)
    else if (Ch = ')') and (Depth > 0) then
      Dec(Depth);
    if (Ch = ' ') and (Depth = 0) then
    begin
      if Part <> '' then
        Result := Result + [Part];
      Part := '';
    end
    else
      Part := Part + Ch;
  end;
  if Part <> '' then
    Result := Result + [Part];
end;

function ParseLength(const AValue: string; out L: Single): Boolean;
var
  S: string;
  D: Double;
  FS: TFormatSettings;
begin
  S := LowerCase(Trim(AValue));
  if (Length(S) > 2) and (Copy(S, Length(S) - 1, 2) = 'px') then
    S := Copy(S, 1, Length(S) - 2)
  else if S <> '0' then
    Exit(False);
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := TryStrToFloat(S, D, FS) and (D >= 0);
  if Result then L := D;
end;

function VarValue(const AVars: TStringArray; const AName: string; out AValue: string): Boolean;
var
  I: Integer;
begin
  for I := High(AVars) downto 0 do
    if Copy(AVars[I], 1, Length(AName) + 1) = AName + '=' then
    begin
      AValue := Copy(AVars[I], Length(AName) + 2, MaxInt);
      Exit(True);
    end;
  Result := False;
end;

{ var(--x) and var(--x, fallback), textually. False when a variable is
  undefined and has no fallback (AMissing names it). }
function ResolveVars(const AValue: string; const AVars: TStringArray; out AResult, AMissing: string): Boolean;
var
  P, Q, Depth, Guard: Integer;
  Inner, Name, Fallback, V: string;
begin
  AResult := AValue;
  AMissing := '';
  Guard := 0;
  while True do
  begin
    P := Pos('var(', AResult);
    if (P = 0) or (Guard > 32) then
      Break;
    Inc(Guard);
    Q := P + 4;
    Depth := 1;
    while (Q <= Length(AResult)) and (Depth > 0) do
    begin
      if AResult[Q] = '(' then Inc(Depth) else if AResult[Q] = ')' then Dec(Depth);
      Inc(Q);
    end;
    Inner := Copy(AResult, P + 4, Q - P - 5);
    if Pos(',', Inner) > 0 then
    begin
      Name := Trim(Copy(Inner, 1, Pos(',', Inner) - 1));
      Fallback := Trim(Copy(Inner, Pos(',', Inner) + 1, MaxInt));
    end
    else
    begin
      Name := Trim(Inner);
      Fallback := #0;
    end;
    if not VarValue(AVars, Name, V) then
    begin
      if Fallback = #0 then
      begin
        AMissing := Name;
        Exit(False);
      end;
      V := Fallback;
    end;
    AResult := Copy(AResult, 1, P - 1) + V + Copy(AResult, Q, MaxInt);
  end;
  Result := True;
end;

const
  KnownProps: array[0..25] of string = ('color', 'background', 'background-color', 'border', 'border-color',
    'border-width', 'border-radius', 'font-family', 'font-size', 'font-weight', 'text-align', 'padding', 'height',
    'caret-color', 'border-style', 'opacity', 'transition', 'grid-template-columns', 'grid-template-rows', 'gap',
    'grid-column', 'grid-row', 'justify-self', 'align-self', 'grid-template-areas', 'display');

function KnownProperty(const AName: string): Boolean;
var
  S: string;
begin
  if Copy(AName, 1, 2) = '--' then
    Exit(True);
  for S in KnownProps do
    if S = AName then
      Exit(True);
  Result := False;
end;

function ParseGridTracks(const AValue: string; out ATracks: TGridTracks): Boolean;
begin
  ATracks := nil;
  Result := True;
  var Value := LowerCase(Trim(AValue));
  if Value = 'none' then
    Exit;

  { repeat(n, list) is the list n times }
  repeat
    var Start := Pos('repeat(', Value);
    if Start = 0 then
      Break;
    var Comma := Pos(',', Value, Start);
    var Close := Pos(')', Value, Start);
    var Times: Integer;
    if (Comma = 0) or (Close < Comma) or not TryStrToInt(Trim(Copy(Value, Start + 7, Comma - Start - 7)), Times) or
      (Times < 1) or (Times > 100) then
      Exit(False);
    var List := Trim(Copy(Value, Comma + 1, Close - Comma - 1));
    var Expanded := '';
    for var N := 1 to Times do
      Expanded := Expanded + ' ' + List;
    Value := Copy(Value, 1, Start - 1) + Expanded + ' ' + Copy(Value, Close + 1, MaxInt);
  until False;

  for var Token in Value.Split([' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty) do
  begin
    var Track := Default(TGridTrack);
    var Weight: Double;
    if Token = 'auto' then
      Track.Kind := gtAuto
    else if Token.EndsWith('fr') then
    begin
      Track.Kind := gtFraction;
      if not TryStrToFloat(Token.Substring(0, Token.Length - 2), Weight, TFormatSettings.Invariant) or (Weight <= 0) then
        Exit(False);
      Track.Value := Weight;
    end
    else
    begin
      Track.Kind := gtFixed;
      if not ParseLength(Token, Track.Value) then
        Exit(False);
    end;
    ATracks := ATracks + [Track];
  end;
  Result := Length(ATracks) > 0;
end;

function ParseGridAreas(const AValue: string; out AAreas: TGridAreas): Boolean;
begin
  AAreas := nil;
  var Value := Trim(AValue);
  if SameText(Value, 'none') then
    Exit(True);

  { between the quotes: the rows; outside them: blanks only }
  var Parts := Value.Replace('''', '"').Split(['"']);
  if (Length(Parts) < 3) or not Odd(Length(Parts)) then
    Exit(False);

  var Width := 0;
  var Cells: Integer := 0;
  var Counts: TArray<Integer> := nil;
  for var I := 0 to High(Parts) do
  begin
    if not Odd(I) then
    begin
      if Trim(Parts[I]) <> '' then
        Exit(False);
      Continue;
    end;

    var Row := I div 2;
    var Names := Parts[I].Split([' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty);
    if (Length(Names) = 0) or ((Row > 0) and (Length(Names) <> Width)) then
      Exit(False);
    Width := Length(Names);

    for var Column := 0 to High(Names) do
    begin
      if Names[Column].Replace('.', '') = '' then
        Continue;
      var At := High(AAreas);
      while (At >= 0) and not SameText(AAreas[At].Name, Names[Column]) do
        Dec(At);
      if At < 0 then
      begin
        var Area := Default(TGridArea);
        Area.Name := Names[Column];
        Area.Column := Column;
        Area.Row := Row;
        Area.ColumnSpan := 1;
        Area.RowSpan := 1;
        AAreas := AAreas + [Area];
        Counts := Counts + [1];
      end
      else
      begin
        if (Column < AAreas[At].Column) or (Row > AAreas[At].Row + AAreas[At].RowSpan) then
          Exit(False);
        AAreas[At].ColumnSpan := Max(AAreas[At].ColumnSpan, Column - AAreas[At].Column + 1);
        AAreas[At].RowSpan := Row - AAreas[At].Row + 1;
        Inc(Counts[At]);
      end;
    end;
  end;

  { a rectangle has exactly its cells }
  for var I := 0 to High(AAreas) do
    if Counts[I] <> AAreas[I].ColumnSpan * AAreas[I].RowSpan then
      Exit(False);
  Result := True;
end;

{ what a grid property takes, for the diagnostic of a value it does not }
function ValueHint(const AName: string): string;
begin
  if (AName = 'grid-template-columns') or (AName = 'grid-template-rows') then
    Result := ' (tracks: auto, 1fr, 120px, repeat(3, 1fr); no %, minmax() or em)'
  else if AName = 'grid-template-areas' then
    Result := ' (a quoted string for each row, component names or . , the same count in each, a name''s cells a rectangle)'
  else if AName = 'gap' then
    Result := ' (one length for rows and columns, such as 8px)'
  else if (AName = 'grid-column') or (AName = 'grid-row') then
    Result := ' (lines from 1: 2, 2 / span 3, 1 / 4; no negative lines)'
  else if (AName = 'justify-self') or (AName = 'align-self') then
    Result := ' (stretch, start, center, end)'
  else if AName = 'display' then
    Result := ' (only grid: a TLayoutForm is one)'
  else
    Result := '';
end;

{ "2", "2 / span 3", "1 / 4" (lines from 1) }
function ParseGridLine(const AValue: string; out AStart, ASpan: Integer): Boolean;
begin
  AStart := 0;
  ASpan := 1;
  var Parts := LowerCase(AValue).Split(['/']);
  Result := (Length(Parts) in [1, 2]) and TryStrToInt(Trim(Parts[0]), AStart) and (AStart >= 1);
  if not Result or (Length(Parts) = 1) then
    Exit;

  var Last := Trim(Parts[1]);
  if Last.StartsWith('span ') then
    Result := TryStrToInt(Trim(Last.Substring(5)), ASpan) and (ASpan >= 1)
  else
  begin
    var Line: Integer;
    Result := TryStrToInt(Last, Line) and (Line > AStart);
    if Result then
      ASpan := Line - AStart;
  end;
end;

function ParseGridAlign(const AValue: string; out AAlign: TGridAlign): Boolean;
begin
  Result := True;
  var Value := LowerCase(AValue);
  if Value = 'stretch' then
    AAlign := gaStretch
  else if (Value = 'start') or (Value = 'left') then
    AAlign := gaStart
  else if Value = 'center' then
    AAlign := gaCenter
  else if (Value = 'end') or (Value = 'right') then
    AAlign := gaEnd
  else
    Result := False;
end;

{ Apply one declaration (variables resolved). False: the value is invalid. }
function Apply(var S: TStyle; const AName, AValue: string): Boolean;
var
  L: Single;
  C: TStyleColor;
  Tok: TStringArray;
  T, V, Fam, Item: string;
  W: Integer;
begin
  Result := True;
  V := Trim(AValue);
  { currentColor: the element's color (for color itself: the inherited one) }
  if SameText(V, 'currentcolor') then
  begin
    if AName = 'color' then Exit(True);
    V := Format('rgb(%d %d %d / %s)', [(S.Color.Rgb shr 16) and $FF, (S.Color.Rgb shr 8) and $FF, S.Color.Rgb and $FF,
      FloatToStr(S.Color.A, TFormatSettings.Invariant)]);
  end;
  if AName = 'color' then begin Result := ParseColor(V, C); if Result then S.Color := C; end
  else if (AName = 'background-color') or (AName = 'background') then begin Result := ParseColor(V, C); if Result then S.Background := C; end
  else if AName = 'border-color' then begin Result := ParseColor(V, C); if Result then S.BorderColor := C; end
  else if AName = 'caret-color' then begin Result := ParseColor(V, C); if Result then S.CaretColor := C; end
  else if AName = 'border-width' then begin Result := ParseLength(V, L); if Result then S.BorderWidth := L; end
  else if AName = 'border-radius' then begin Result := ParseLength(V, L); if Result then S.BorderRadius := L; end
  else if AName = 'padding' then begin Result := ParseLength(Trim(V.Split([' '])[0]), L); if Result then S.Padding := L; end
  else if AName = 'height' then begin Result := ParseLength(V, L); if Result then S.Height := L; end
  else if AName = 'font-size' then begin Result := ParseLength(V, L) and (L > 0); if Result then S.FontSize := L; end
  else if AName = 'border-style' then
  begin
    Result := SameText(V, 'solid') or SameText(V, 'none');
    if Result and SameText(V, 'none') then S.BorderWidth := 0;
  end
  else if AName = 'opacity' then Result := True   { accepted, not drawn yet }
  else if (AName = 'grid-template-columns') or (AName = 'grid-template-rows') then
  begin
    var Tracks: TGridTracks;
    Result := ParseGridTracks(V, Tracks);
    if Result then
      if AName = 'grid-template-columns' then
        S.GridTemplateColumns := V
      else
        S.GridTemplateRows := V;
  end
  else if AName = 'grid-template-areas' then
  begin
    var Areas: TGridAreas;
    Result := ParseGridAreas(V, Areas);
    if Result then
      S.GridTemplateAreas := V;
  end
  else if AName = 'display' then Result := SameText(V, 'grid')
  else if AName = 'gap' then begin Result := ParseLength(V, L); if Result then S.Gap := L; end
  else if (AName = 'grid-column') or (AName = 'grid-row') then
  begin
    var Line, Span: Integer;
    Result := ParseGridLine(V, Line, Span);
    if Result then
      if AName = 'grid-column' then
      begin
        S.GridColumn := Line;
        S.GridColumnSpan := Span;
      end
      else
      begin
        S.GridRow := Line;
        S.GridRowSpan := Span;
      end;
  end
  else if (AName = 'justify-self') or (AName = 'align-self') then
  begin
    var Align: TGridAlign;
    Result := ParseGridAlign(V, Align);
    if Result then
      if AName = 'justify-self' then
        S.JustifySelf := Align
      else
        S.AlignSelf := Align;
  end
  else if AName = 'transition' then
  begin
    { <property> <duration> [timing, delay: ignored], ... ; none }
    S.TransitionColor := 0;
    S.TransitionBackground := 0;
    S.TransitionBorder := 0;
    if SameText(V, 'none') then
      Exit(True);
    for Item in V.Split([',']) do
    begin
      Tok := Trim(Item).Split([' '], TStringSplitOptions.ExcludeEmpty);
      if Length(Tok) < 2 then
        Exit(False);
      var Seconds: Double;
      var Invariant := TFormatSettings.Invariant;
      T := LowerCase(Tok[1]);
      if T.EndsWith('ms') and TryStrToFloat(Copy(T, 1, Length(T) - 2), Seconds, Invariant) then
        Seconds := Seconds / 1000
      else if not (T.EndsWith('s') and TryStrToFloat(Copy(T, 1, Length(T) - 1), Seconds, Invariant)) then
        Exit(False);
      if Seconds < 0 then
        Exit(False);
      T := LowerCase(Tok[0]);
      if (T = 'all') or (T = 'color') then S.TransitionColor := Seconds;
      if (T = 'all') or (T = 'background-color') or (T = 'background') then S.TransitionBackground := Seconds;
      if (T = 'all') or (T = 'border-color') then S.TransitionBorder := Seconds;
      { other properties are not animated: accepted, ignored }
    end;
  end
  else if AName = 'font-weight' then
  begin
    if SameText(V, 'normal') then S.FontWeight := 400
    else if SameText(V, 'bold') then S.FontWeight := 700
    else if TryStrToInt(V, W) and (W >= 100) and (W <= 900) then S.FontWeight := W
    else Result := False;
  end
  else if AName = 'font-family' then
  begin
    { the whole list, unquoted: the canvas takes the first installed family }
    T := '';
    for Fam in V.Split([',']) do
    begin
      Item := Trim(StringReplace(StringReplace(Fam, '"', '', [rfReplaceAll]), '''', '', [rfReplaceAll]));
      if Item = '' then
        Continue;
      if T <> '' then T := T + ',';
      T := T + Item;
    end;
    Result := T <> '';
    if Result then S.FontFamily := T;
  end
  else if AName = 'text-align' then
  begin
    T := LowerCase(V);
    if (T = 'left') or (T = 'start') then S.TextAlign := txStart
    else if T = 'center' then S.TextAlign := txCenter
    else if (T = 'right') or (T = 'end') then S.TextAlign := txEnd
    else Result := False;
  end
  else if AName = 'border' then
  begin
    { width, style and color in any order; a color function (light-dark(#c8c8c8, #474747), rgb(0 0 0 / 6%))
      is one part however many spaces it has }
    for T in SplitOutsideParens(V) do
      if ParseLength(T, L) then S.BorderWidth := L
      else if SameText(T, 'solid') then
      else if SameText(T, 'none') then S.BorderWidth := 0
      else if ParseColor(T, C) then S.BorderColor := C
      else Result := False;
  end
  else
    Result := False;
end;

{ ---- matching ---- }

function HasType(const ANode: TStyleNode; const AType: string): Boolean;
var
  T: string;
begin
  for T in ANode.Types do
    if SameText(T, AType) then
      Exit(True);
  Result := False;
end;

function HasClass(const ANode: TStyleNode; const AClass: string): Boolean;
var
  T: string;
begin
  for T in ANode.Classes do
    if T = AClass then
      Exit(True);
  Result := False;
end;

function CompoundMatches(const C: TCompound; const AChain: array of TStyleNode; AIndex: Integer): Boolean;
var
  K: string;
begin
  Result := False;
  if (C.TypeName <> '') and not HasType(AChain[AIndex], C.TypeName) then Exit;
  if (C.Id <> '') and not SameText(C.Id, AChain[AIndex].Id) then Exit;
  for K in C.Classes do
    if not HasClass(AChain[AIndex], K) then Exit;
  if not (C.States <= AChain[AIndex].States) then Exit;
  if C.Root and (AIndex <> 0) then Exit;
  Result := True;
end;

{ Does the rule select element ALast of AChain (with part APart)? }
function RuleMatches(R: TRule; const AChain: array of TStyleNode; ALast: Integer; const APart: string): Boolean;
var
  Ci, Ei: Integer;
begin
  Ci := High(R.Compounds);
  if not SameText(R.Compounds[Ci].Part, APart) then
    Exit(False);
  if not CompoundMatches(R.Compounds[Ci], AChain, ALast) then
    Exit(False);
  Ei := ALast;
  while Ci > 0 do
  begin
    if R.Compounds[Ci].Combinator = '>' then
    begin
      Dec(Ei);
      if (Ei < 0) or not CompoundMatches(R.Compounds[Ci - 1], AChain, Ei) then
        Exit(False);
    end
    else
    begin
      repeat
        Dec(Ei);
      until (Ei < 0) or CompoundMatches(R.Compounds[Ci - 1], AChain, Ei);
      if Ei < 0 then
        Exit(False);
    end;
    Dec(Ci);
  end;
  Result := True;
end;

function InitialStyle: TStyle;
begin
  Result := Default(TStyle);
  Result.Color := StyleColorOf($000000);
  { Korean first: the family list is taken in order, the first installed one is drawn }
  Result.FontFamily := 'Malgun Gothic, Segoe UI';
  Result.FontSize := 13;
  Result.FontWeight := 400;
  Result.Gap := -1;
end;

function Inherit(const AParent: TStyle): TStyle;
begin
  Result := InitialStyle;
  Result.Color := AParent.Color;
  Result.CaretColor := AParent.CaretColor;
  Result.FontFamily := AParent.FontFamily;
  Result.FontSize := AParent.FontSize;
  Result.FontWeight := AParent.FontWeight;
  Result.TextAlign := AParent.TextAlign;
  Result.Vars := Copy(AParent.Vars);
end;

type
  TMatched = record
    Decl: TDecl;
    Level, Spec, Order: Integer;
    { of a rule for a state of the element }
    OfState: Boolean;
  end;

{ The cascade for one element (or part): declarations of matching rules,
  ordered by level, specificity, order; inline style last. }
{ the properties a declaration sets: applied to a style of marks, what changed (a shorthand sets several) }
function DeclaredProps(const AName, AValue: string): TStyleProps;
begin
  Result := [];
  if AName = 'text-align' then
    Exit([spTextAlign]);
  var Mark := Default(TStyle);
  Mark.Color.A := -1;
  Mark.Background.A := -1;
  Mark.BorderColor.A := -1;
  Mark.BorderWidth := -1;
  Mark.BorderRadius := -1;
  Mark.Padding := -1;
  Mark.FontSize := -1;
  Mark.FontWeight := -1;
  Mark.FontFamily := #0;
  var Probe := Mark;
  if not Apply(Probe, AName, AValue) then
    Exit;
  if Probe.Color.A <> Mark.Color.A then Include(Result, spColor);
  if Probe.Background.A <> Mark.Background.A then Include(Result, spBackground);
  if Probe.BorderColor.A <> Mark.BorderColor.A then Include(Result, spBorderColor);
  if Probe.BorderWidth <> Mark.BorderWidth then Include(Result, spBorderWidth);
  if Probe.BorderRadius <> Mark.BorderRadius then Include(Result, spBorderRadius);
  if Probe.Padding <> Mark.Padding then Include(Result, spPadding);
  if Probe.FontSize <> Mark.FontSize then Include(Result, spFontSize);
  if Probe.FontWeight <> Mark.FontWeight then Include(Result, spFontWeight);
  if Probe.FontFamily <> Mark.FontFamily then Include(Result, spFontFamily);
end;

procedure Cascade(var S: TStyle; const AChain: array of TStyleNode; ALast: Integer; const APart: string;
  AFormClass: TClass; AAuthored: PStyleProps = nil; AOverChosen: PStyleProps = nil);
var
  M: array of TMatched;
  Order: Integer;

  procedure Collect(ASheet: TSheet; ALevel: Integer);
  var
    I: Integer;
    R: TRule;
    D: TDecl;
  begin
    for I := 0 to ASheet.Rules.Count - 1 do
    begin
      R := TRule(ASheet.Rules[I]);
      Inc(Order);
      if SchemeApplies(R) and RuleMatches(R, AChain, ALast, APart) then
        for D in R.Decls do
        begin
          SetLength(M, Length(M) + 1);
          M[High(M)].Decl := D;
          M[High(M)].Level := ALevel;
          M[High(M)].Spec := R.Specificity;
          M[High(M)].OfState := R.Compounds[High(R.Compounds)].States <> [];
          M[High(M)].Order := Order;
        end;
    end;
  end;

  function Before(const A, B: TMatched): Boolean;
  begin
    if A.Level <> B.Level then Exit(A.Level < B.Level);
    if A.Spec <> B.Spec then Exit(A.Spec < B.Spec);
    Result := A.Order < B.Order;
  end;

var
  I, J: Integer;
  X: TMatched;
  Sheet, Own: TSheet;
  D: TDecl;
  V, Missing: string;
begin
  M := nil;
  Order := 0;
  Collect(GDefault, 0);
  for I := 0 to GApp.Count - 1 do
    Collect(TSheet(GApp[I]), 1);
  for I := 0 to GForm.Count - 1 do
  begin
    Sheet := TSheet(GForm[I]);
    if Assigned(AFormClass) and AFormClass.InheritsFrom(Sheet.FormClass) then
      Collect(Sheet, 2);
  end;
  { the element's own declarations }
  if (APart = '') and (AChain[ALast].InlineStyle <> '') then
  begin
    Own := TSheet.Create('* {' + AChain[ALast].InlineStyle + '}', '');
    try
      for I := 0 to Own.Rules.Count - 1 do
        for D in TRule(Own.Rules[I]).Decls do
        begin
          Inc(Order);
          if (AChain[ALast].InlineLeftOut <> []) and ResolveVars(D.Value, S.Vars, V, Missing) and
            (DeclaredProps(D.Name, V) * AChain[ALast].InlineLeftOut <> []) then
            Continue;
          SetLength(M, Length(M) + 1);
          M[High(M)].Decl := D;
          M[High(M)].Level := 3;
          M[High(M)].Spec := 0;
          M[High(M)].OfState := False;
          M[High(M)].Order := Order;
        end;
    finally
      Own.Free;
    end;
  end;
  { stable insertion sort: few declarations }
  for I := 1 to High(M) do
  begin
    X := M[I];
    J := I - 1;
    while (J >= 0) and Before(X, M[J]) do
    begin
      M[J + 1] := M[J];
      Dec(J);
    end;
    M[J + 1] := X;
  end;
  { custom properties first (all of them), then the rest with var() resolved }
  for X in M do
    if Copy(X.Decl.Name, 1, 2) = '--' then
      PushStr(S.Vars, X.Decl.Name + '=' + X.Decl.Value);
  for X in M do
    if (Copy(X.Decl.Name, 1, 2) <> '--') and ResolveVars(X.Decl.Value, S.Vars, V, Missing) then
      if Apply(S, X.Decl.Name, V) and Assigned(AAuthored) and (X.Level >= 1) then
      begin
        var Declared := DeclaredProps(X.Decl.Name, V);
        AAuthored^ := AAuthored^ + Declared;
        if Assigned(AOverChosen) then
          { the declaration that holds decides: the later ones are above }
          AOverChosen^ := if (X.Level = 3) or X.OfState then AOverChosen^ + Declared else AOverChosen^ - Declared;
      end;
end;

function ComputeStyle(const AChain: array of TStyleNode; const APart: string; AFormClass: TClass): TStyle;
var
  I: Integer;
begin
  EnterCriticalSection(GLock);
  try
    Result := InitialStyle;
    for I := 0 to High(AChain) do
    begin
      if I > 0 then
        Result := Inherit(Result);
      Cascade(Result, AChain, I, '', AFormClass);
    end;
    if APart <> '' then
    begin
      Result := Inherit(Result);
      Cascade(Result, AChain, High(AChain), APart, AFormClass);
    end;
  finally
    LeaveCriticalSection(GLock);
  end;
end;

function ComputeAuthoredStyle(const AChain: array of TStyleNode; const APart: string; AFormClass: TClass;
  out AAuthored: TStyleProps): TStyle;
begin
  var OverChosen: TStyleProps;
  Result := ComputeAuthoredStyle(AChain, APart, AFormClass, AAuthored, OverChosen);
end;

function ComputeAuthoredStyle(const AChain: array of TStyleNode; const APart: string; AFormClass: TClass;
  out AAuthored, AOverChosen: TStyleProps): TStyle;
var
  I: Integer;
begin
  AAuthored := [];
  AOverChosen := [];
  EnterCriticalSection(GLock);
  try
    Result := InitialStyle;
    for I := 0 to High(AChain) do
    begin
      if I > 0 then
        Result := Inherit(Result);
      { what is said of the element itself: its own step (the part's, when it is a part) }
      if (I = High(AChain)) and (APart = '') then
        Cascade(Result, AChain, I, '', AFormClass, @AAuthored, @AOverChosen)
      else
        Cascade(Result, AChain, I, '', AFormClass);
    end;
    if APart <> '' then
    begin
      Result := Inherit(Result);
      Cascade(Result, AChain, High(AChain), APart, AFormClass, @AAuthored, @AOverChosen);
    end;
  finally
    LeaveCriticalSection(GLock);
  end;
end;

function StyleVariable(const AName: string; AFormClass: TClass): string;
begin
  Result := '';
  var Node: TStyleNode := Default(TStyleNode);
  Node.Types := ['Form'];
  var Style := ComputeStyle([Node], '', AFormClass);
  var Raw, Missing: string;
  if VarValue(Style.Vars, AName, Raw) and not ResolveVars(Raw, Style.Vars, Result, Missing) then
    Result := '';
end;

function StyleVariableNames(AFormClass: TClass): TStringArray;
begin
  Result := nil;
  var Node: TStyleNode := Default(TStyleNode);
  Node.Types := ['Form'];
  for var Entry in ComputeStyle([Node], '', AFormClass).Vars do
  begin
    var Name := Copy(Entry, 1, Pos('=', Entry) - 1);
    var Seen := False;
    for var Known in Result do
      Seen := Seen or (Known = Name);
    if not Seen then
      PushStr(Result, Name);
  end;
end;

function TryStyleVariableColor(const AName: string; out AColor: TStyleColor; AFormClass: TClass): Boolean;
begin
  var Value := StyleVariable(AName, AFormClass);
  Result := (Value <> '') and ParseColor(Value, AColor);
end;

{ ---- build-time check ---- }

var
  GForeignPrefixes: TStringArray;
  { owner:property }
  GForeignProperties: TStringArray;
  { who reads the values of an owner's rules, and the owner of each }
  GForeignReaders: array of TStyleValueReads;
  GForeignReaderOwners: TStringArray;
  { name=owner, for the types registered by name }
  GForeignNames: TStringList;

procedure RegisterForeignStyleTypes(const APrefix: string);
begin
  for var Prefix in GForeignPrefixes do
    if Prefix = APrefix then
      Exit;
  GForeignPrefixes := GForeignPrefixes + [APrefix];
end;

procedure RegisterForeignStyleTypeNames(const AOwner: string; const ANames: array of string);
begin
  EnterCriticalSection(GLock);
  try
    if not Assigned(GForeignNames) then
    begin
      GForeignNames := TStringList.Create;
      GForeignNames.CaseSensitive := False;
      GForeignNames.Sorted := True;
      GForeignNames.Duplicates := dupIgnore;
    end;
    for var Name in ANames do
      GForeignNames.Values[Name] := AOwner;
  finally
    LeaveCriticalSection(GLock);
  end;
end;

procedure RegisterForeignStyleProperties(const AOwner: string; const ANames: array of string; AReads: TStyleValueReads);
begin
  if Assigned(AReads) then
  begin
    GForeignReaders := GForeignReaders + [AReads];
    PushStr(GForeignReaderOwners, AOwner);
  end;
  for var Name in ANames do
    PushStr(GForeignProperties, AOwner + ':' + Name);
end;

{ True too when AOwner did not say which it knows }
function KnownForeignProperty(const AOwner, AName: string): Boolean;
begin
  Result := True;
  for var Known in GForeignProperties do
    if Known.StartsWith(AOwner + ':') then
    begin
      if SameText(Known, AOwner + ':' + AName) then
        Exit(True);
      Result := False;
    end;
end;

{ the library a type belongs to: by its name, else by its prefix; '' for the platform's }
function ForeignPrefixOf(const ATypeName: string): string;
begin
  if Assigned(GForeignNames) then
  begin
    var Index := GForeignNames.IndexOfName(ATypeName);
    if Index >= 0 then
      Exit(GForeignNames.ValueFromIndex[Index]);
  end;
  for var Prefix in GForeignPrefixes do
    if (Length(ATypeName) > Length(Prefix)) and (Copy(ATypeName, 1, Length(Prefix)) = Prefix) then
      Exit(Prefix);
  Result := '';
end;

function IsColorProperty(const AName: string): Boolean;
begin
  Result := (AName = 'color') or (AName = 'fg') or (AName = 'background') or (AName = 'background-color') or
    (AName = 'bg') or (AName = 'border-color');
end;

{ a value as another library is given it: a color it may not know the form of as #rrggbb }
function ForeignValueOf(const AName, AValue: string): string;

  function Plain(const AWord: string): string;
  begin
    Result := AWord;
    var Color: TStyleColor;
    if ParseColor(AWord, Color) then
      Result := if Color.A <= 0 then 'transparent' else '#' + IntToHex(Color.Rgb and $FFFFFF, 6);
  end;

begin
  Result := AValue;
  if IsColorProperty(AName) or (AName = 'caret-color') then
    Result := Plain(AValue)
  else if AName = 'border' then
  begin
    { its color is one of its words: 1px solid var(--border) }
    var Words := SplitOutsideParens(AValue);
    for var I := 0 to High(Words) do
      Words[I] := Plain(Words[I]);
    Result := string.Join(' ', Words);
  end;
end;

function ForeignValueReads(const AOwner, AName, AValue: string): Boolean;
begin
  Result := True;
  for var I := 0 to High(GForeignReaders) do
    if GForeignReaderOwners[I] = AOwner then
      Exit(GForeignReaders[I](AName, ForeignValueOf(AName, AValue)));
end;

{ the rules of ASheets for the library APrefix, with the variables of the default sheet and ASheets }
function ForeignRulesOf(ASheets: TList; const APrefix: string): string;
begin
  Result := '';
  { the variables every application rule can use }
  var Vars: TStringArray := nil;
  for var SheetIndex := -1 to ASheets.Count - 1 do
  begin
    var Sheet := if SheetIndex < 0 then GDefault else TSheet(ASheets[SheetIndex]);
    for var RuleIndex := 0 to Sheet.Rules.Count - 1 do
      if SchemeApplies(TRule(Sheet.Rules[RuleIndex])) then
        for var Decl in TRule(Sheet.Rules[RuleIndex]).Decls do
          if Copy(Decl.Name, 1, 2) = '--' then
            PushStr(Vars, Decl.Name + '=' + Decl.Value);
  end;
  for var SheetIndex := 0 to ASheets.Count - 1 do
  begin
    var Sheet := TSheet(ASheets[SheetIndex]);
    for var RuleIndex := 0 to Sheet.Rules.Count - 1 do
    begin
      var Rule := TRule(Sheet.Rules[RuleIndex]);
      if (Length(Rule.Compounds) <> 1) or not SchemeApplies(Rule) then
        Continue;
      var Compound := Rule.Compounds[0];
      { a class alone (.primary) is every library's; a type is the library's when its name says so }
      var ClassOnly := (Compound.TypeName = '') and not Compound.Root and (Length(Compound.Classes) = 1);
      if (not ClassOnly and (ForeignPrefixOf(Compound.TypeName) <> APrefix)) or (Length(Compound.Classes) > 1) or
        (StateCount(Compound.States) > 1) or (Compound.Id <> '') then
        Continue;
      var Selector := if ClassOnly then '' else 'T' + Compound.TypeName;
      if Length(Compound.Classes) = 1 then
        Selector := Selector + '.' + Compound.Classes[0];
      if Compound.Part <> '' then
        Selector := Selector + '::' + Compound.Part;
      for var State in Compound.States do
        Selector := Selector + ':' + (case State of
          ssHover: 'hover'; ssActive: 'pressed'; ssFocus: 'focus'; ssDisabled: 'disabled';
          ssChecked: 'checked'; ssSelected: 'selected'; end);
      var Body := '';
      for var Decl in Rule.Decls do
      begin
        if Copy(Decl.Name, 1, 2) = '--' then
          Continue;
        var Value, Missing: string;
        if not ResolveVars(Decl.Value, Vars, Value, Missing) then
          Continue;
        Body := Body + ' ' + Decl.Name + ': ' + ForeignValueOf(Decl.Name, Value) + ';';
      end;
      if Body <> '' then
        Result := Result + Selector + ' {' + Body + ' }' + LineEnding;
    end;
  end;
end;

function ForeignStyleText(const APrefix: string): string;
begin
  EnterCriticalSection(GLock);
  try
    Result := ForeignRulesOf(GApp, APrefix);
  finally
    LeaveCriticalSection(GLock);
  end;
end;

procedure AppRootFont(out AFamily, ASize: string);
begin
  AFamily := '';
  ASize := '';
  EnterCriticalSection(GLock);
  try
    for var SheetIndex := 0 to GApp.Count - 1 do
    begin
      var Sheet := TSheet(GApp[SheetIndex]);
      for var RuleIndex := 0 to Sheet.Rules.Count - 1 do
      begin
        var Rule := TRule(Sheet.Rules[RuleIndex]);
        if (Length(Rule.Compounds) <> 1) or not Rule.Compounds[0].Root or not SchemeApplies(Rule) then
          Continue;
        for var Decl in Rule.Decls do
          if SameText(Decl.Name, 'font-family') then
            AFamily := Decl.Value
          else if SameText(Decl.Name, 'font-size') then
            ASize := Decl.Value;
      end;
    end;
  finally
    LeaveCriticalSection(GLock);
  end;
end;

function ForeignStyleTextOf(const ASheets: array of string; const APrefix: string): string;
begin
  var Sheets := TList.Create;
  try
    for var Text in ASheets do
      Sheets.Add(TSheet.Create(Text, ''));
    EnterCriticalSection(GLock);
    try
      Result := ForeignRulesOf(Sheets, APrefix);
    finally
      LeaveCriticalSection(GLock);
    end;
  finally
    for var Index := 0 to Sheets.Count - 1 do
      TSheet(Sheets[Index]).Free;
    Sheets.Free;
  end;
end;

procedure SheetVariablesOf(const ASheets: array of string; out AVariables: TStringArray; out AFamily, ASize: string);
begin
  AVariables := nil;
  AFamily := '';
  ASize := '';
  var Sheets := TList.Create;
  try
    for var Text in ASheets do
      Sheets.Add(TSheet.Create(Text, ''));
    EnterCriticalSection(GLock);
    try
      var Raw: TStringArray := nil;
      for var SheetIndex := -1 to Sheets.Count - 1 do
      begin
        var Sheet := if SheetIndex < 0 then GDefault else TSheet(Sheets[SheetIndex]);
        for var RuleIndex := 0 to Sheet.Rules.Count - 1 do
        begin
          var Rule := TRule(Sheet.Rules[RuleIndex]);
          if not SchemeApplies(Rule) then
            Continue;
          for var Decl in Rule.Decls do
            if Copy(Decl.Name, 1, 2) = '--' then
              PushStr(Raw, Decl.Name + '=' + Decl.Value)
            else if (SheetIndex >= 0) and (Length(Rule.Compounds) = 1) and Rule.Compounds[0].Root then
              if SameText(Decl.Name, 'font-family') then
                AFamily := Decl.Value
              else if SameText(Decl.Name, 'font-size') then
                ASize := Decl.Value;
        end;
      end;
      { each name once, the last declaration's }
      for var Index := High(Raw) downto 0 do
      begin
        var Name := Copy(Raw[Index], 1, Pos('=', Raw[Index]) - 1);
        var Seen := False;
        for var Done in AVariables do
          if Copy(Done, 1, Length(Name) + 1) = Name + '=' then
            Seen := True;
        if Seen then
          Continue;
        var Written, Resolved, Missing: string;
        if VarValue(Raw, Name, Written) and ResolveVars(Written, Raw, Resolved, Missing) then
          PushStr(AVariables, Name + '=' + Resolved);
      end;
    finally
      LeaveCriticalSection(GLock);
    end;
  finally
    for var Index := 0 to Sheets.Count - 1 do
      TSheet(Sheets[Index]).Free;
    Sheets.Free;
  end;
end;

function CheckStyles(AKnownType: TKnownType; AFormNames: TFormNames): TStyleDiagnostics;
const
  KnownParts: array[0..9] of string = ('caption', 'header', 'gridline', 'row-selected', 'row-modified', 'indicator',
    'indicator-modified', 'cell-focus', 'icon', 'placeholder');
var
  AllVars: TStringArray;

  procedure CollectVars(ASheet: TSheet);
  var
    I: Integer;
    D: TDecl;
  begin
    for I := 0 to ASheet.Rules.Count - 1 do
      for D in TRule(ASheet.Rules[I]).Decls do
        if Copy(D.Name, 1, 2) = '--' then
          PushStr(AllVars, D.Name + '=' + D.Value);
  end;

  function KnownPart(const P: string): Boolean;
  var
    K: string;
  begin
    for K in KnownParts do
      if K = P then Exit(True);
    Result := False;
  end;

  procedure Check(ASheet: TSheet);
  var
    I: Integer;
    R: TRule;
    C: TCompound;
    D: TDecl;
    Names: TStringArray;
    N, V, Missing: string;
    Found: Boolean;
    Scratch: TStyle;
  begin
    for I := 0 to High(ASheet.Errors) do
      AddError(Result, ASheet.Errors[I].FileName, ASheet.Errors[I].Line, ASheet.Errors[I].Col, ASheet.Errors[I].Code,
        ASheet.Errors[I].Message);
    Names := nil;
    if Assigned(ASheet.FormClass) and Assigned(AFormNames) then
      Names := AFormNames(ASheet.FormClass);
    for I := 0 to ASheet.Rules.Count - 1 do
    begin
      R := TRule(ASheet.Rules[I]);
      { another library's rule: its own type, parts and properties; one compound,
        one class, one state; its variables must be defined }
      if (Length(R.Compounds) > 0) and (ForeignPrefixOf(R.Compounds[High(R.Compounds)].TypeName) <> '') then
      begin
        C := R.Compounds[High(R.Compounds)];
        if (Length(R.Compounds) > 1) or (Length(C.Classes) > 1) or (StateCount(C.States) > 1) or (C.Id <> '') then
          AddError(Result, ASheet.FileName, R.Line, R.Col, 'LUMI2008', Format('a rule for %s (another library''s ' +
            'control) is one type with at most one class, part and state', [C.TypeName]));
        for D in R.Decls do
          if (Copy(D.Name, 1, 2) <> '--') and not KnownForeignProperty(ForeignPrefixOf(C.TypeName), D.Name) then
            AddError(Result, ASheet.FileName, D.Line, D.Col, 'LUMI2002', 'unknown property ' + D.Name)
          else if (Copy(D.Name, 1, 2) <> '--') and not ResolveVars(D.Value, AllVars, V, Missing) then
            AddError(Result, ASheet.FileName, D.Line, D.Col, 'LUMI2007', 'undefined variable ' + Missing)
          else if (Copy(D.Name, 1, 2) <> '--') and not ForeignValueReads(ForeignPrefixOf(C.TypeName), D.Name, V) then
            AddError(Result, ASheet.FileName, D.Line, D.Col, 'LUMI2003',
              Format('invalid value for %s: %s', [D.Name, D.Value]));
        Continue;
      end;
      for C in R.Compounds do
      begin
        if (C.TypeName <> '') and Assigned(AKnownType) and not AKnownType(C.TypeName) then
          AddError(Result, ASheet.FileName, R.Line, R.Col, 'LUMI2004', 'no control type ' + C.TypeName +
            ' (a form made in code: register its sheet with RegisterFormStyle and select it with :root)');
        if (C.Part <> '') and not KnownPart(C.Part) then
          AddError(Result, ASheet.FileName, R.Line, R.Col, 'LUMI2006', 'no part ::' + C.Part);
        if (C.Id <> '') and Assigned(ASheet.FormClass) then
        begin
          Found := False;
          for N in Names do
            if SameText(N, C.Id) then Found := True;
          { a form made in code has no file that names its components: nothing to check against }
          if not Found and (Length(Names) > 0) then
            AddError(Result, ASheet.FileName, R.Line, R.Col, 'LUMI2005',
              Format('no component %s in %s', [C.Id, ASheet.FormClass.ClassName]));
        end;
      end;
      for D in R.Decls do
      begin
        if not KnownProperty(D.Name) then
        begin
          AddError(Result, ASheet.FileName, D.Line, D.Col, 'LUMI2002', 'unknown property ' + D.Name);
          Continue;
        end;
        if Copy(D.Name, 1, 2) = '--' then
          Continue;
        if not ResolveVars(D.Value, AllVars, V, Missing) then
        begin
          AddError(Result, ASheet.FileName, D.Line, D.Col, 'LUMI2007', 'undefined variable ' + Missing);
          Continue;
        end;
        Scratch := InitialStyle;
        if not Apply(Scratch, D.Name, V) then
          AddError(Result, ASheet.FileName, D.Line, D.Col, 'LUMI2003',
            Format('invalid value for %s: %s', [D.Name, D.Value]) + ValueHint(D.Name));
      end;
    end;
  end;

var
  I: Integer;
begin
  Result := nil;
  EnterCriticalSection(GLock);
  try
    AllVars := nil;
    CollectVars(GDefault);
    for I := 0 to GApp.Count - 1 do CollectVars(TSheet(GApp[I]));
    for I := 0 to GForm.Count - 1 do CollectVars(TSheet(GForm[I]));
    for I := 0 to GApp.Count - 1 do Check(TSheet(GApp[I]));
    for I := 0 to GForm.Count - 1 do Check(TSheet(GForm[I]));
  finally
    LeaveCriticalSection(GLock);
  end;
end;

procedure FreeSheets(AList: TList);
var
  I: Integer;
begin
  for I := 0 to AList.Count - 1 do
    TSheet(AList[I]).Free;
  AList.Free;
end;

initialization
  StyleClock := DefaultStyleClock;
  InitCriticalSection(GLock);
  GDefault := TSheet.Create(DefaultSheet, 'default.css');
  GApp := TList.Create;
  GForm := TList.Create;

finalization
  FreeSheets(GApp);
  FreeSheets(GForm);
  GDefault.Free;
  FreeAndNil(GForeignNames);
  DoneCriticalSection(GLock);

end.
