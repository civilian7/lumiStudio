/// <summary>
///   Theme system. JSON-based key-value color map, RCDATA embedding + external override.
/// </summary>
unit Vcl.Themes;

{ merged (tools\vclport\merge_units.py): SCTheme, SCPlatformTheme }
{ the platform's theme follows the platform's style sheets.

  On the platform the application's CSS is where colors are decided (Vcl.Styles):
  light or dark (prefers-color-scheme, light-dark()), Windows' accent color
  (AccentColor), the application's own variables. SC draws with its own
  tokens (Vcl.Themes: 'bg', 'text', 'accent', ...). This unit keeps the two the
  same, so platform controls and SC controls look like one application:

  - the SC theme is Dark or Light as the platform's scheme is;
  - the SC tokens that mean what a platform variable means take its value
    (accent <- --accent, text <- --text, bg <- --window, ...);
  - any SC token can be set from CSS: --sc-<token, dots as dashes>
    (--sc-tab-active: #fafafa);
  - SC controls are styled in the application's CSS too: a rule for an SC type
    (a rule for SCButton:hover with var(--accent), say) goes to Vcl.Style's
    application sheet, with the platform's variables, light-dark(), color-mix()
    and AccentColor resolved (Vcl.Styles.ForeignStyleText);
  - again whenever the styles change (a sheet, the scheme, Windows' theme or
    accent color): Vcl.Styles' style listener.

  Which side the application is on is Application.ColorScheme, one place: SetTheme and SetThemeByName set it to the
  side of the theme they name (csLight or csDark), and the forms and the style sheets go with it. To follow Windows
  again: Application.ColorScheme := csSystem.

  FollowPlatformTheme := False leaves the SC theme to the application: SetTheme changes SC's controls only. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.UITypes,
  Winapi.UxTheme,
  Vcl.Styles,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.WinControls,
  Winapi.Messages,
  Winapi.Windows,
  System.SyncObjsExt;
{$ENDREGION}

{ ---- SCTheme ---- }


type
  /// <summary>
  ///   Interface that receives theme change notifications
  /// </summary>
  IThemeObserver = interface
    ['{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}']
    /// <summary>Callback that updates the screen state to the new theme when a theme change notification
/// arrives.</summary>
    procedure ThemeChanged;
  end;

  /// <summary>
  ///   [Deprecated] Record kept for backward compatibility. New code uses Theme(key).
  /// </summary>
  TThemeColors = record
    BG: TColor;
    CaptionBG: TColor;
    TabBar: TColor;
    TabActive: TColor;
    Nav: TColor;
    Border: TColor;
    DialogBorder: TColor;
    Text: TColor;
    TextDim: TColor;
    Accent: TColor;
    Control: TColor;
    ControlText: TColor;
    ButtonFace: TColor;
  end;

  /// <summary>Theme enumeration that tells dark from light.</summary>
  TThemeType = (ttDark, ttLight);

  /// <summary>Holds the name, dark flag, color tokens, metrics and shape preset of one theme.</summary>
  TThemeData = class
    Name: string;
    IsDark: Boolean;
    Colors: TDictionary<string, TColor>;
    /// <summary>
    ///   Metric value (font.size/spacing.md/radius.sm and so on). Integers use IntValue, strings use StrValue.
    ///   When the key is missing the caller falls back to a default.
    /// </summary>
    Metrics: TDictionary<string, string>;
    /// <summary>
    ///   Name of the shape preset this theme uses with it (a name registered in Vcl.Style). If empty, only colors
    ///   and metrics apply, without shape rules.
    /// </summary>
    /// <remarks>
    ///   Warning: how themes and presets are combined — what overlaps is not the concept but the scope.
    ///   Theme metrics (<c>radius.md</c> and so on) are global defaults, and preset CSS holds exceptions per type,
    ///   part and state. So a preset is not a replacement for a theme but a layer on top of it, bound in the
    ///   direction where the theme names its own layer.
    ///   As a result the list the user picks from has themes only — 'Windows 11 Dark' is a theme name that points
    ///   to the Dark palette + the win11 preset.
    ///
    ///   The opposite direction (a preset naming a theme) does not exist — with both directions you could not trace
    ///   which one won.
    /// </remarks>
    StylePreset: string;
    constructor Create;
    destructor Destroy; override;
  end;

  /// <summary>
  ///   Theme manager. Singleton pattern.
  /// </summary>
  TThemeManager = class
  strict private
    class var FInstance: TThemeManager;
    class constructor Create;
    class destructor Destroy;
  private
    FCacheLock: TLock;
    FCurrent: TThemeData;
    FCurrentName: string;
    FObservers: TList<IThemeObserver>;
    { Observers (addresses) unregistered while notification is in progress. Used only during it — see NotifyChanged. }
    FRemovedInNotify: TDictionary<Pointer, Boolean>;
    FNotifying: Integer;
    FResolvedCache: TDictionary<string, TColor>;
    FThemes: TObjectDictionary<string, TThemeData>;
    /// <summary>
    ///   Registered theme variant definitions (name → base theme name + preset name).
    ///   When an external theme file overwrites a base, variants are rebuilt from these definitions.
    /// </summary>
    FVariants: TDictionary<string, TPair<string, string>>;

    procedure ApplyBuiltinBase(AData: TThemeData; AIsDark: Boolean);
    procedure LoadBuiltinThemes;
    procedure LoadThemeFromFile(const APath: string);
    procedure ParseThemeJson(const AJsonStr: string; AData: TThemeData);
    /// <summary>
    ///   Resolves a token to the final color along the fallback chain (not cached — only for GetColor).
    /// </summary>
    function ResolveColor(const AKey: string): TColor;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Returns the registered theme names as a sorted array.</summary>
    function AvailableThemes: TArray<string>;
    /// <summary>
    ///   List (sorted) of color token keys defined in the current theme. For the color management UI.
    /// </summary>
    function ColorKeys: TArray<string>;
    /// <summary>Resolves a color token from the current theme and built-in defaults along the fallback chain and caches
/// the result.</summary>
    /// <returns>The built-in background color if the fallback chain finds no color.</returns>
    function GetColor(const AKey: string): TColor;
    function GetCurrent: TThemeData;
    /// <summary>Returns the name of the selected theme (an empty string before one is selected).</summary>
    function GetCurrentName: string;
    /// <summary>Returns JavaScript that sets the current theme's colors and system fonts as CSS variables on the
/// document root.</summary>
    /// <returns>An empty string if there is no current theme.</returns>
    function GetThemeCssJs: string;
    /// <summary>
    ///   Returns a CSS block to inject directly into HTML. :root selector + all theme variables.
    /// </summary>
    function GetThemeCssVariables: string;
    /// <summary>Registers the built-in themes and the JSON themes in <c>data/themes</c>, and selects the theme named in
/// the settings. If there is no such theme, selects <c>Light</c>.</summary>
    procedure Initialize;
    { the themes registered, AName the current one ('light', 'dark' or a registered theme's name): no setting read }
    procedure InitializeAs(const AName: string);
    /// <summary>Returns True if the current theme is dark (False when no theme is set).</summary>
    function IsDark: Boolean;
    /// <summary>
    ///   Loads and registers a theme from a JSON file and applies it as the current theme.
    ///   The return value is the loaded theme name (an empty string on failure).
    /// </summary>
    function LoadFromFile(const APath: string): string;
    /// <summary>Reads a theme from a stream (UTF-8 JSON), registers and applies it. LoadFromFile uses it
/// internally.</summary>
    /// <returns>The loaded theme name (an empty string on failure).</returns>
    function LoadFromStream(AStream: TStream): string;
    /// <summary>Returns Monaco Editor's <c>vs-dark</c> if the current theme is dark, otherwise <c>vs</c>.</summary>
    function MonacoName: string;
    /// <summary>Raises the palette generation, clears the color cache, notifies observers and repaints the visible
/// forms.</summary>
    procedure NotifyChanged;
    /// <summary>
    ///   Registers a variant that copies the colors and metrics of an existing theme and changes only the shape
    ///   preset.
    /// </summary>
    /// <param name="AName">New theme name.</param>
    /// <param name="ABaseName">Name of the existing theme to copy.</param>
    /// <param name="APresetName">Name of the preset this theme uses.</param>
    procedure RegisterVariant(const AName, ABaseName, APresetName: string);
    /// <summary>
    ///   Rebuilds the registered variants from the current colors and metrics of their base themes.
    /// </summary>
    /// <remarks>
    ///   Warning: a variant is a copy of values — if external JSON later overwrites the base ('Dark' and so on),
    ///   only the variant keeps the old colors. Rebuilding every time a theme file is read prevents that mismatch.
    /// </remarks>
    procedure RebuildVariants;
    /// <summary>Adds an observer that receives theme change notifications to the list.</summary>
    /// <remarks>Warning: registering the same observer several times duplicates the notifications.</remarks>
    procedure RegisterObserver(AObserver: IThemeObserver);
    /// <summary>
    ///   Saves the current theme colors to a JSON file (compatible with ParseThemeJson — can be reloaded).
    /// </summary>
    procedure SaveToFile(const APath: string);
    /// <summary>Writes the current theme colors to a stream as JSON (compatible with ParseThemeJson). SaveToFile uses
/// it internally.</summary>
    procedure SaveToStream(AStream: TStream);
    /// <summary>Reads and registers the JSON themes directly under the given directory and replaces themes of the same
/// name.</summary>
    procedure ScanDirectory(const ADir: string);
    /// <summary>
    ///   Selects the theme registered under the given name. <c>Application.ColorScheme</c> also changes to the side
    ///   of that theme (<c>csLight</c> or <c>csDark</c>) — the forms and style sheets go together, and the next
    ///   style change does not revert it.
    /// </summary>
    /// <remarks>
    ///   Warning: an app that was following Windows (<c>csSystem</c>) is pinned to that side. To follow again, set
    ///   <c>Application.ColorScheme := csSystem</c>.
    /// </remarks>
    procedure SetByName(const AName: string);
    /// <summary>Changes only the theme. <c>Application.ColorScheme</c> stays, so the next style change may go back to
/// its theme.</summary>
    /// <remarks>If the hook for applying shape presets is set, it is called before the change
    /// notification.</remarks>
    procedure UseTheme(const AName: string);
    /// <summary><c>ttDark</c> switches to the theme named <c>Dark</c>, <c>ttLight</c> to the one named
/// <c>Light</c>.</summary>
    procedure SetByType(AType: TThemeType);
    /// <summary>
    ///   Overrides a color token in the current theme and applies it immediately (live preview).
    /// </summary>
    procedure SetColor(const AKey: string; AColor: TColor);
    /// <summary>Returns whether the current theme is dark as <c>ttDark</c> or <c>ttLight</c> (<c>ttLight</c> when
/// unset).</summary>
    function ThemeType: TThemeType;
    /// <summary>
    ///   Resolves a color token from the theme of the given name (active or not) along the fallback chain.
    ///   ADefault if the theme or key is missing. For looking up colors of inactive themes, such as selector
    ///   previews.
    /// </summary>
    function ThemeColorOf(const AThemeName, AKey: string; ADefault: TColor): TColor;
    /// <summary>
    ///   Checks whether the loaded theme defines the key explicitly (no fallback).
    /// </summary>
    function TryGetThemeColor(const AKey: string; out AColor: TColor): Boolean;
    /// <summary>Removes the given observer once from the theme change observer list.</summary>
    procedure UnregisterObserver(AObserver: IThemeObserver);

    /// <summary>Accesses the shared theme manager created at class initialization.</summary>
    class property Instance: TThemeManager read FInstance;
  end;

/// <summary>
///   Returns a color from the current theme.
/// </summary>
function Theme(const AKey: string): TColor;

/// <summary>
///   Changes a system color into the color of the same meaning in the current theme — <c>clBtnFace</c> is the form
///   background (<c>panel.bg</c>), <c>clWindow</c> the content background (<c>bg</c>). A system color without a
///   theme counterpart gives the Windows RGB, and a color that is not a system color is returned unchanged.
/// </summary>
function ThemedColor(AColor: TColor): TColor;

/// <summary>Gives the color to paint (<see cref="ThemedColor"/>) in CSS form.</summary>
function StyleColorOfColor(AColor: TColor): Vcl.Styles.TStyleColor;

/// <summary>
///   Returns the color if the loaded theme defines the key explicitly, otherwise ADefault.
///   Used when a control keeps its own default palette while allowing theme overrides
///   (does not go through the fallback chain — only checks for an explicit definition).
/// </summary>
function ThemeColorOr(const AKey: string; ADefault: TColor): TColor;

type
  /// <summary>
  ///   A theme overlaid only while one form (the form designer surface) is drawn — the color tokens
  ///   (<c>--accent</c>, <c>--sc-*</c> …), corner radius and <c>:root</c> font set by the style sheet of the
  ///   application that form designs. The IDE's own theme stays, and only the controls inside the surface are drawn
  ///   as they look at run time.
  /// </summary>
  TThemeScope = class
  public
    Colors: TDictionary<string, TColor>;
    Metrics: TDictionary<string, string>;
    SquareCorners: Boolean;
    RootFontName: string;
    RootFontSize: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

  /// <summary>A form that has an overlay theme (implemented together with IStyleScope).</summary>
  IThemeScope = interface
    ['{7D3A5C2E-41B8-4E6F-A1D9-2C8B6E0F9A37}']
    function ThemeScope: TThemeScope;
  end;

var
  /// <summary>Number of forms with an overlay theme — if 0, controls do not look for a scope when drawing.</summary>
  ThemeScopesInUse: Integer = 0;

/// <summary>Makes an overlay theme from the tokens, radius and :root font set by the style sheets (text). The
/// caller frees it.</summary>
function BuildThemeScope(const ASheets: array of string): TThemeScope;

/// <summary>Overlays AScope from now until PopThemeScope (can nest; nil overlays nothing).</summary>
procedure PushThemeScope(AScope: TThemeScope);
procedure PopThemeScope;

/// <summary>Color token names — the base tokens, scope tokens (<c>menu.bg</c> …) and the keys defined by the
/// current theme, combined and sorted.</summary>
function ThemeColorTokenNames: TArray<string>;

/// <summary>Description of a token (in the current language). An empty string for base tokens and unknown
/// names.</summary>
function ThemeTokenDescription(const AKey: string): string;

/// <summary>Token from which a scope token inherits its value. An empty string for base tokens.</summary>
function ThemeTokenFallback(const AKey: string): string;

/// <summary>
///   Colors of all tokens the style sheets (text) give in the light (dark) configuration — resolved through the
///   fallbacks. Does not change the current theme (for editing or checking the theme of another configuration).
///   The caller frees it.
/// </summary>
function ThemeColorsOf(ADark: Boolean; const ASheets: array of string): TDictionary<string, TColor>;

/// <summary>
///   Resolves a color from the theme of the given name (active or not) along the fallback chain.
///   ADefault if the theme or key is missing. Used for things like the preview chips of inactive themes in a
///   selector.
/// </summary>
function ThemeColorOf(const AThemeName, AKey: string; ADefault: TColor): TColor;

/// <summary>
///   Returns a metric value of the current theme (font/spacing/radius).
///   Key examples: 'font.size', 'spacing.md', 'radius.sm'. ADefault is the fallback when the key is missing.
/// </summary>
function ThemeMetric(const AKey: string; ADefault: Integer = 0): Integer;
/// <summary>
///   String metric (font.family and so on). ADefault is the fallback when the key is missing.
/// </summary>
function ThemeMetricStr(const AKey, ADefault: string): string;

/// <summary>Text color to put on a background color. White if white reads (contrast ratio 4.5 or more), otherwise
/// whichever of white and dark gray shows better.</summary>
/// <param name="ABackground">Color the text goes on. The accent color follows the Windows setting, so it can be
///   light.</param>
function TextColorOn(ABackground: TColor): TColor;

/// <summary>AText as is if it reads on the background (contrast ratio 3 or more), otherwise the color of
/// <see cref="TextColorOn"/>.</summary>
/// <remarks>Used where the app sets only the background and leaves the text color to the theme — so that the light
///   text of a dark theme does not vanish on a yellow cell.</remarks>
function ReadableTextColor(AText, ABackground: TColor): TColor;

/// <summary>Blends two colors linearly.</summary>
/// <remarks>
///   Warning: used to make a color of your own that has no corresponding theme token (for example a chat bubble).
///   A hard-coded color breaks contrast in the light theme, so start from a base color such as <c>Theme('bg')</c>
///   and blend toward <c>accent</c> so that it follows the lightness of the theme.
/// </remarks>
/// <param name="AFrom">Base color (the result when AT=0).</param>
/// <param name="ATo">Color to blend in (the result when AT=1).</param>
/// <param name="AT">Blend ratio (0..1). Values outside are clipped.</param>
/// <returns>The blended color.</returns>
function BlendColor(AFrom, ATo: TColor; AT: Single): TColor;

/// <summary>
///   Returns the common corner radius (device px) of editor/input controls. All editors get the radius from this
///   function, so their corners are consistent with the global setting.
///   If AStyleRadius is 0 or more, that 96 DPI logical value (style override) is used; if negative (unspecified),
///   the global theme metric 'radius.md'; either is scaled by the current DPI (APPI).
/// </summary>
function ControlRadius(AStyleRadius, APPI: Integer): Integer;

/// <summary>
///   In a flat look (radius.md 0: GD2DSquareCorners) a control whose own style gives a border-radius is still drawn
///   round: its author asked for it. Call before painting with the style's Radius (negative: none given), and
///   <see cref="EndStyledCorners"/> with the result after.
/// </summary>
function BeginStyledCorners(AStyleRadius: Integer): Boolean;
procedure EndStyledCorners(ASavedSquareCorners: Boolean);

type
  /// <summary>Control height step.</summary>
  TControlSize = (
    csSmall,
    csMedium,
    csLarge
  );

  /// <summary>Windows 11 type ramp step.</summary>
  TTypeScale = (
    tsCaption,
    tsBody,
    tsBodyLarge,
    tsSubtitle,
    tsTitle,
    tsTitleLarge,
    tsDisplay
  );

  /// <summary>
  ///   Control density. <c>cdDefault</c> means "unspecified" — follow the parent scope or the global value.
  /// </summary>
  TDensity = (
    cdDefault,
    cdCompact,
    cdNormal,
    cdRelaxed
  );

  /// <summary>Density ↔ string conversion. Used by the settings file, registry and design time paths.</summary>
  TDensityHelper = record helper for TDensity
    /// <summary>Converts a density to a lowercase identifier ('default'/'compact'/'normal'/'relaxed').</summary>
    function ToString: string;
    /// <summary>Converts a string to a density (case insensitive). <c>cdDefault</c> if nothing matches.</summary>
    class function FromString(const AStr: string): TDensity; static;
  end;

  /// <summary>
  ///   Density scope. Controls, containers and forms implement it to pass density down to children.
  ///   <c>TCustomForm</c> inherits from <c>TWinForm</c>, so it is not a <c>TCustomControl</c> — that is why it is
  ///   asked for by interface, not by class.
  /// </summary>
  IDensityScope = interface
    ['{2F7A9C31-64B8-4E0D-9A5C-7B1E3D8F0A62}']
    /// <summary>Density set by this scope. <c>cdDefault</c> means "not set".</summary>
    function ScopeDensity: TDensity;
  end;

  /// <summary>Motion duration step.</summary>
  TMotionSpeed = (
    msFast,
    msNormal
  );

/// <summary>
///   Standard control height (device px). Scales the global metric <c>control.height.*</c> to the current DPI.
/// </summary>
/// <param name="AKind">Height step. The default is <c>csMedium</c> (32).</param>
/// <param name="APPI">Current DPI.</param>
/// <returns>Control height (device px).</returns>
function ControlHeightFor(AKind: TControlSize; APPI: Integer): Integer;

/// <summary>
///   Minimum side of the click target (device px). This value is for the hit area, not the visual size.
/// </summary>
/// <remarks>
///   Warning: do not enlarge the visual size to this value — making a spin button 40 eats into the text area.
///   Use it as "thin visual element + wide hit area", like <c>TSplitter.HotZone</c>.
/// </remarks>
/// <param name="APPI">Current DPI.</param>
/// <returns>Minimum side of the hit area (device px).</returns>
function HitMin(APPI: Integer): Integer;

/// <summary>
///   Type ramp font size (device px). To put it in VCL <c>Font.Size</c> (pt), multiply by 72/96.
/// </summary>
/// <param name="AKind">Ramp step.</param>
/// <param name="APPI">Current DPI.</param>
/// <returns>Font size (device px).</returns>
function TypeScaleSize(AKind: TTypeScale; APPI: Integer): Integer;

/// <summary>
///   Motion duration (milliseconds). Short transitions such as hover and focus use <c>msFast</c> (160), and
///   transitions with distance, such as unfolding a panel, use <c>msNormal</c> (200).
/// </summary>
/// <remarks>Warning: not scaled by DPI — time is unrelated to the screen scale.</remarks>
/// <param name="AKind">Duration step.</param>
/// <returns>Duration (milliseconds).</returns>
function MotionDuration(AKind: TMotionSpeed): Integer;

var
  /// <summary>
  ///   Global default density of the app. Used when no scope sets a density.
  /// </summary>
  /// <remarks>
  ///   <para>Warning: the default is <c>cdCompact</c> — the business screens this library targets have dozens of
  ///   input boxes in one window. With a roomy default all such screens would get scroll bars. It is better to
  ///   raise <c>Density</c> to <c>cdNormal</c>/<c>cdRelaxed</c> only on screens that need the room.</para>
  ///   <para>Warning: changing this value at run time does not update forms already created — it is a value set
  ///   once at app startup. To switch at run time, change the form's <c>Density</c>.</para>
  /// </remarks>
  ControlDensity: TDensity = cdCompact;

/// <summary>Maps a density to a height step. <c>cdDefault</c> falls to <c>csMedium</c>.</summary>
function DensityToSize(ADensity: TDensity): TControlSize;

/// <summary>
///   Resolves the density to apply to a control in three levels — itself → parent chain → global.
/// </summary>
/// <param name="AControl">Control to resolve. nil returns the global value.</param>
/// <param name="AExplicit">
///   Whether someone actually set it. False if nobody did and it fell to the global default.
///   Warning: the caller uses this to decide "whether to apply density" — if False, do not touch existing sizes.
/// </param>
/// <returns>Density to apply. Never returns <c>cdDefault</c>.</returns>
function ResolveDensity(AControl: TControl; out AExplicit: Boolean): TDensity;

/// <summary>Left and right inner padding of a control (device px). Scales metric <c>pad.control.*</c> by
/// DPI.</summary>
function ControlPadding(AKind: TControlSize; APPI: Integer): Integer;

/// <summary>
///   [Deprecated] The old record-based access. New code uses Theme(key).
/// </summary>
function ThemeColors: TThemeColors;

/// <summary>
///   Returns the current theme name.
/// </summary>
function ThemeName: string;

/// <summary>
///   Returns whether the current theme is dark mode.
/// </summary>
function IsDarkTheme: Boolean;

/// <summary>
///   Returns the current theme type.
/// </summary>
function ThemeType: TThemeType;

/// <summary>
///   Returns the Monaco Editor theme name.
/// </summary>
function MonacoThemeName: string;

/// <summary>
///   Returns the list of available theme names.
/// </summary>
function AvailableThemes: TArray<string>;

/// <summary>
///   Switches the theme by name. Light or dark is held in one place, <c>Application.ColorScheme</c>, and this call
///   sets that value to the side of the theme.
/// </summary>
/// <remarks>
///   Warning: an app that was following Windows (<c>csSystem</c>) is pinned to that side. To follow again, set
///   <c>Application.ColorScheme := csSystem</c>.
/// </remarks>
procedure SetThemeByName(const AName: string);

/// <summary>
///   Changes to the light or dark theme. The same as <c>Application.ColorScheme := csLight</c> or <c>csDark</c>.
/// </summary>
/// <remarks>To follow Windows again, set <c>Application.ColorScheme := csSystem</c>.</remarks>
procedure SetTheme(AType: TThemeType);

/// <summary>
///   Loads the default theme. Called after the splash screen at app startup. If a theme saved in the settings
///   (<c>ToggleTheme</c>) exists, it is pinned to that side.
/// </summary>
procedure InitTheme;

/// <summary>
///   Scans the external theme directory and loads additional themes.
/// </summary>
procedure ScanThemeDirectory(const ADir: string);

/// <summary>
///   Registers a theme variant that uses an existing theme (colors and metrics) as is but with only a different
///   shape preset.
/// </summary>
/// <remarks>
///   'Windows 11 Dark' = Dark palette + win11 preset — this makes an item the user picks in one line.
///   Does nothing if there is no base theme.
/// </remarks>
/// <param name="AName">New theme name (this name appears in the selection list).</param>
/// <param name="ABaseName">Name of the existing theme to copy colors and metrics from.</param>
/// <param name="APresetName">Preset name registered in Vcl.Style.</param>
procedure RegisterThemeVariant(const AName, ABaseName, APresetName: string);

/// <summary>
///   Hook that actually applies the shape preset named by a theme. `Vcl.Style` plugs it in during its own
///   initialization.
/// </summary>
/// <remarks>
///   Warning: <c>Vcl.Style</c> uses <c>Vcl.Themes</c>, so a call in the opposite direction would be circular.
///   So the theme only sends the signal "please apply this preset", and this procedure plugged in by Vcl.Style does
///   the actual application (the same late binding idiom as the infobar-HTML renderer).
///   An empty string means "release the preset".
/// </remarks>
var
  ThemeStylePresetApplier: TProc<string> = nil;

/// <summary>Registers an observer that receives theme change notifications with the shared theme manager.</summary>
/// <remarks>Warning: registering the same observer several times duplicates the notifications.</remarks>
procedure RegisterThemeObserver(AObserver: IThemeObserver);

/// <summary>
///   Unregisters a theme change observer.
/// </summary>
procedure UnregisterThemeObserver(AObserver: IThemeObserver);

/// <summary>
///   Notifies all registered observers of the theme change.
/// </summary>
procedure NotifyThemeChanged;

/// <summary>
///   Palette generation. Increases every time the theme or palette changes.
///   Caches that reference tokens put this value in their keys to invalidate.
/// </summary>
function ThemeGeneration: Integer;

/// <summary>
///   List (sorted) of color token keys defined in the current theme.
/// </summary>
function ThemeColorKeys: TArray<string>;
/// <summary>
///   Overrides a color token and applies it immediately (live preview).
/// </summary>
procedure SetThemeColor(const AKey: string; AColor: TColor);
/// <summary>
///   Saves the current theme colors to a JSON file (can be reloaded).
/// </summary>
procedure SaveThemeToFile(const APath: string);
/// <summary>
///   Writes the current theme colors to a stream as JSON (can be reloaded).
/// </summary>
procedure SaveThemeToStream(AStream: TStream);

/// <summary>
///   Converts a TColor ($BBGGRR) to a web hex string (#RRGGBB).
/// </summary>
function TColorToWebHex(AColor: TColor): string;

/// <summary>
///   Converts a #RRGGBB web hex to a TColor ($BBGGRR).
/// </summary>
function WebHexToTColor(const AHex: string): TColor;

/// <summary>
///   Returns JS code that sets the current theme as CSS custom properties.
/// </summary>
function ThemeCssJs: string;

resourcestring
  SThemeTokenCanvasBg = '디자인 지면 바깥(작업 영역) 배경 — 흰 지면이 종이처럼 도드라지게';
  SThemeTokenDiffAddedLine = '비교: 추가된 줄 배경';
  SThemeTokenDiffAddedText = '비교: 추가된 단어';
  SThemeTokenDiffChanged = '비교: 수정 표시(연결 띠·개요 막대)';
  SThemeTokenDiffHatch = '비교: 맞춤 빈 칸 빗금';
  SThemeTokenDiffMoved = '비교: 이동한 줄 배경·연결 표시';
  SThemeTokenDiffRemovedLine = '비교: 삭제된 줄 배경';
  SThemeTokenDiffRemovedText = '비교: 삭제된 단어';
  SThemeTokenEditorBg = '코드 편집기 배경';
  SThemeTokenEditorFg = '코드 편집기 글자';
  SThemeTokenEditorGutterBg = '코드 편집기 왼쪽 여백(줄 번호) 배경';
  SThemeTokenEditorGutterFg = '줄 번호 글자';
  SThemeTokenEditorLineActive = '현재 줄 배경';
  SThemeTokenEditorSelectionBg = '코드 편집기 선택 배경';
  SThemeTokenEditorSelectionFg = '코드 편집기 선택 글자';
  SThemeTokenSyntaxComment = '주석';
  SThemeTokenDockCaptionBg = '도크 패널 캡션(제목 띠) 배경 — 콘텐츠(흰 바탕)와 구분되는 띠';
  SThemeTokenCaptionBgInactive = '창이 포커스를 잃었을 때의 캡션바 배경 — Windows 처럼 활성 창과 구분된다';
  SThemeTokenGridBg = '그리드 배경';
  SThemeTokenGridRowAltBg = '교대 행 배경';
  SThemeTokenGridRowHoverBg = '호버 행 배경';
  SThemeTokenGridRowSelectedBg = '선택 행 배경';
  SThemeTokenGridRowSelectedFg = '선택 행 글자';
  SThemeTokenGridRowInsertedBg = '삽입 행 배경';
  SThemeTokenGridCellFg = '그리드 셀 글자';
  SThemeTokenGridCellDeletedFg = '삭제 셀 글자';
  SThemeTokenGridCellModifiedBg = '수정 셀 배경';
  SThemeTokenGridCellNullBg = 'NULL 셀 배경';
  SThemeTokenGridCellNullFg = 'NULL 셀 글자';
  SThemeTokenGridLine = '그리드 격자선';
  SThemeTokenGridHeaderBg = '그리드 헤더 배경';
  SThemeTokenGridHeaderFg = '그리드 헤더 글자';
  SThemeTokenGridHeaderLine = '헤더 구분선';
  SThemeTokenGridFocusBorder = '포커스 셀 테두리';
  SThemeTokenGridIndicatorModified = '수정 표시자';
  SThemeTokenGridEditorBg = '인라인 에디터 배경';
  SThemeTokenGridEditorFg = '인라인 에디터 글자';
  SThemeTokenGridNavbarBg = '네비바 배경';
  SThemeTokenGridNavbarBorder = '네비바 테두리';
  SThemeTokenGridNavbarFg = '네비바 글자';
  SThemeTokenNavBg = '네비게이터 배경';
  SThemeTokenNavItemFg = '네비게이터 항목 글자';
  SThemeTokenNavItemHoverBg = '항목 호버 배경';
  SThemeTokenNavItemSelectedBg = '선택 항목 배경';
  SThemeTokenNavItemSelectedFg = '선택 항목 글자';
  SThemeTokenNavGroupFg = '사이드 네비 섹션 헤더 글자';
  SThemeTokenNavAccent = '사이드 네비 선택 accent bar';
  SThemeTokenNavBadgeBg = '사이드 네비 배지 배경';
  SThemeTokenNavBadgeFg = '사이드 네비 배지 글자';
  SThemeTokenNavSearchBg = '사이드 네비 검색창 배경';
  SThemeTokenNavSearchMatch = '사이드 네비 검색 매칭 강조(빨강)';
  SThemeTokenNavResizeBar = '사이드 네비 리사이즈 드래그 막대(라이트=짙은 회색/다크=밝은 회색)';
  SThemeTokenTabActiveFg = '활성 탭 글자';
  SThemeTokenTabInactiveFg = '비활성 탭 글자';
  SThemeTokenTabBorder = '탭 테두리';
  SThemeTokenSplitterLine = '스플리터·리사이즈 그립 경계선';
  SThemeTokenSplitterHover = '스플리터 호버·드래그 표시(잡을 수 있는 경계에 뜨는 선)';
  SThemeTokenScrollbarTrack = '스크롤바 트랙';
  SThemeTokenScrollbarThumb = '스크롤바 thumb';
  SThemeTokenScrollbarThumbHover = 'thumb 호버';
  SThemeTokenScrollbarButton = '스크롤바 화살표 버튼 배경';
  SThemeTokenScrollbarThumbPressed = 'thumb/화살표 눌림·강조';
  SThemeTokenMenuBg = '메뉴 배경';
  SThemeTokenMenuItemFg = '메뉴 항목 글자';
  SThemeTokenMenuItemHoverBg = '메뉴 항목 호버 배경';
  SThemeTokenMenuItemDisabledFg = '비활성 메뉴 글자';
  SThemeTokenMenuSeparator = '메뉴 구분선';
  SThemeTokenInputBg = '입력 컨트롤 배경';
  SThemeTokenInputFg = '입력 글자';
  SThemeTokenInputBorder = '입력 테두리';
  SThemeTokenInputBorderFocus = '포커스 입력 테두리';
  SThemeTokenInputBorderHover = '호버 입력 테두리';
  SThemeTokenInputPlaceholder = '플레이스홀더 글자';
  SThemeTokenButtonFg = '버튼 글자';
  SThemeTokenButtonBorder = '버튼 테두리';
  SThemeTokenButtonDisabledBg = '비활성 버튼 배경';
  SThemeTokenButtonDisabledFg = '비활성 버튼 글자';
  SThemeTokenFocus = '포커스 표시 링';
  SThemeTokenRequiredMark = '필수 라벨 별표(*) 색';
  SThemeTokenRequiredBorder = '필수 입력 컨트롤 테두리';
  SThemeTokenStatusbarBg = '상태바 배경';
  SThemeTokenStatusbarFg = '상태바 글자';
  SThemeTokenStatusbarFgDim = '상태바 흐린 글자';
  SThemeTokenStatusbarBorder = '상태바 테두리';
  SThemeTokenTooltipBg = '툴팁 배경';
  SThemeTokenTooltipFg = '툴팁 글자';
  SThemeTokenTooltipBorder = '툴팁 테두리';
  SThemeTokenInspectorBg = '인스펙터 배경';
  SThemeTokenInspectorSplitter = '이름/값 스플리터';
  SThemeTokenInspectorGrid = '행 격자선';
  SThemeTokenInspectorGutter = '좌측 거터 배경';
  SThemeTokenInspectorGutterEdge = '거터 경계선';
  SThemeTokenInspectorHeaderBg = '헤더 배경';
  SThemeTokenInspectorHeaderFg = '헤더 글자';
  SThemeTokenInspectorCategory = '카테고리 행 배경';
  SThemeTokenInspectorSelected = '선택 행 강조색';
  SThemeTokenInspectorHot = '호버 행 강조색';
  SThemeTokenInspectorName = '프로퍼티 이름 글자';
  SThemeTokenInspectorReadonly = '읽기전용 이름 글자';
  SThemeTokenInspectorSubprop = '하위 프로퍼티 이름 글자';
  SThemeTokenInspectorValue = '값 글자';
  SThemeTokenInspectorValueNondefault = '기본값과 다른 값 글자';
  SThemeTokenInspectorChipBorder = '색상칩 테두리';
  SThemeTokenInspectorTabActive = '활성 탭 배경';
  SThemeTokenInspectorTabInactive = '비활성 탭 배경';
  SThemeTokenInspectorTabFg = '탭 글자';
  SThemeTokenChartPaperBg = '차트 전체 배경(용지)';
  SThemeTokenChartPlotBg = '플롯 영역 배경';
  SThemeTokenChartAxis = '축선';
  SThemeTokenChartGrid = '격자선';
  SThemeTokenChartLabel = '축 눈금 라벨';
  SThemeTokenChartTitle = '차트 제목';
  SThemeTokenChartSubtitle = '차트 부제';
  SThemeTokenChartBorder = '플롯 영역 테두리';
  SThemeTokenChartLegendFg = '범례 글자';
  SThemeTokenChartLegendBorder = '범례 테두리';
  SThemeTokenContentBg = '콘텐츠 패널 배경';
  SThemeTokenContentTitleBg = '콘텐츠 패널 헤더 제목 바 배경';
  SThemeTokenContentTitleFg = '콘텐츠 패널 헤더 제목 글자';
  SThemeTokenContentDescFg = '콘텐츠 패널 헤더 설명 글자(HTML 기본색)';
  SThemeTokenContentDivider = '콘텐츠 패널 헤더/본문 구분선';
  SThemeTokenToggleFg = '확장/축소 chevron 색';
  SThemeTokenToggleBorder = '확장/축소 원 테두리';
  SThemeTokenToggleHoverBg = '확장/축소 원 호버 배경';
  SThemeTokenSplitpanelHeaderBg = '분할 패널 헤더 스트립 배경';
  SThemeTokenSplitpanelHeaderFg = '분할 패널 헤더 캡션 글자';
  SThemeTokenSplitpanelFooterBg = '분할 패널 푸터 스트립 배경';
  SThemeTokenSplitpanelFooterFg = '분할 패널 푸터 캡션 글자';
  SThemeTokenSplitpanelDivider = '분할 패널 헤더/푸터 구분선';
  SThemeTokenSplitpanelPaneBg = '분할 패널 pane 배경';
  SThemeVariantRegisterFailedFormat = '[Theme] 테마 변형 등록 실패 — 베이스 테마 없음: %s';


{ ---- SCPlatformTheme ---- }


type
  { the classes of Windows' visual styles, and teGrid and tePanel: Windows has no picture for a grid or a panel, they are
    drawn here in the system colors. Delphi's list goes on with ones only a VCL style file has (teTextLabel, teCategoryButtons...): they
    are not here }
  TThemedElement = (
    teButton, teClock, teComboBox, teDatePicker, teEdit, teExplorerBar, teFlyOut, teHeader, teLink, teListView,
    teMenu, teMenuBand, teMonthCal, teNavigation, tePage, teProgress, teRebar, teScrollBar, teSpin, teStartPanel,
    teStatus, teTab, teTaskBand, teTaskBar, teTaskDialog, teTextStyle, teToolBar, teToolTip, teTrackBar,
    teTrayNotify, teTreeview, teWindow, teGrid, tePanel);

  { the parts of a button, a check box, a radio button and a group box }
  TThemedButton = (
    tbButtonDontCare, tbButtonRoot, tbPushButtonNormal, tbPushButtonHot, tbPushButtonPressed, tbPushButtonDisabled,
    tbPushButtonDefaulted, tbPushButtonDefaultedAnimating, tbRadioButtonUncheckedNormal, tbRadioButtonUncheckedHot,
    tbRadioButtonUncheckedPressed, tbRadioButtonUncheckedDisabled, tbRadioButtonCheckedNormal,
    tbRadioButtonCheckedHot, tbRadioButtonCheckedPressed, tbRadioButtonCheckedDisabled, tbCheckBoxUncheckedNormal,
    tbCheckBoxUncheckedHot, tbCheckBoxUncheckedPressed, tbCheckBoxUncheckedDisabled, tbCheckBoxCheckedNormal,
    tbCheckBoxCheckedHot, tbCheckBoxCheckedPressed, tbCheckBoxCheckedDisabled, tbCheckBoxMixedNormal,
    tbCheckBoxMixedHot, tbCheckBoxMixedPressed, tbCheckBoxMixedDisabled, tbCheckBoxImplicitNormal,
    tbCheckBoxImplicitHot, tbCheckBoxImplicitPressed, tbCheckBoxImplicitDisabled, tbCheckBoxExcludedNormal,
    tbCheckBoxExcludedHot, tbCheckBoxExcludedPressed, tbCheckBoxExcludedDisabled, tbGroupBoxNormal,
    tbGroupBoxDisabled, tbUserButton, tbCommandLinkNormal, tbCommandLinkHot, tbCommandLinkPressed,
    tbCommandLinkDisabled, tbCommandLinkDefaulted, tbCommandLinkDefaultedAnimating, tbCommandLinkGlyphNormal,
    tbCommandLinkGlyphHot, tbCommandLinkGlyphPressed, tbCommandLinkGlyphDisabled, tbCommandLinkGlyphDefaulted);

  { the parts of a combo box }
  TThemedComboBox = (
    tcComboBoxDontCare, tcComboBoxRoot, tcDropDownButtonNormal, tcDropDownButtonHot, tcDropDownButtonPressed,
    tcDropDownButtonDisabled, tcBackground, tcTransparentBackgroundNormal, tcTransparentBackgroundHot,
    tcTransparentBackgroundDisabled, tcTransparentBackgroundFocused, tcBorderNormal, tcBorderHot, tcBorderFocused,
    tcBorderDisabled, tcReadOnlyNormal, tcReadOnlyHot, tcReadOnlyPressed, tcReadOnlyDisabled,
    tcDropDownButtonRightNormal, tcDropDownButtonRightHot, tcDropDownButtonRightPressed,
    tcDropDownButtonRightDisabled, tcDropDownButtonLeftNormal, tcDropDownButtonLeftHot,
    tcDropDownButtonLeftPressed, tcDropDownButtonLeftDisabled, tcCueBannerNormal, tcCueBannerHot,
    tcCueBannerPressed, tcCueBannerDisabled);

  { the parts of an edit box }
  TThemedEdit = (
    teEditDontCare, teEditRoot, teEditTextNormal, teEditTextHot, teEditTextSelected, teEditTextDisabled,
    teEditTextFocused, teEditTextReadOnly, teEditTextAssist, teEditCaret, teBackgroundNormal, teBackgroundHot,
    teBackgroundDisabled, teBackgroundFocused, teBackgroundReadOnly, teBackgroundAssist, tePassword,
    teBackgroundWithBorderNormal, teBackgroundWithBorderHot, teBackgroundWithBorderDisabled,
    teBackgroundWithBorderFocused, teEditBorderNoScrollNormal, teEditBorderNoScrollHot,
    teEditBorderNoScrollFocused, teEditBorderNoScrollDisabled, teEditBorderHScrollNormal, teEditBorderHScrollHot,
    teEditBorderHScrollFocused, teEditBorderHScrollDisabled, teEditBorderVScrollNormal, teEditBorderVScrollHot,
    teEditBorderVScrollFocused, teEditBorderVScrollDisabled, teEditBorderHVScrollNormal, teEditBorderHVScrollHot,
    teEditBorderHVScrollFocused, teEditBorderHVScrollDisabled);

  { the parts of a task panel (the Explorer of Windows XP) }
  TThemedExplorerBar = (
    tebExplorerBarDontCare, tebExplorerBarRoot, tebHeaderBackgroundNormal, tebHeaderBackgroundHot,
    tebHeaderBackgroundPressed, tebHeaderCloseNormal, tebHeaderCloseHot, tebHeaderClosePressed, tebHeaderPinNormal,
    tebHeaderPinHot, tebHeaderPinPressed, tebHeaderPinSelectedNormal, tebHeaderPinSelectedHot,
    tebHeaderPinSelectedPressed, tebIEBarMenuNormal, tebIEBarMenuHot, tebIEBarMenuPressed,
    tebNormalGroupBackground, tebNormalGroupCollapseNormal, tebNormalGroupCollapseHot,
    tebNormalGroupCollapsePressed, tebNormalGroupExpandNormal, tebNormalGroupExpandHot,
    tebNormalGroupExpandPressed, tebNormalGroupHead, tebSpecialGroupBackground, tebSpecialGroupCollapseSpecial,
    tebSpecialGroupCollapseHot, tebSpecialGroupCollapsePressed, tebSpecialGroupExpandSpecial,
    tebSpecialGroupExpandHot, tebSpecialGroupExpandPressed, tebSpecialGroupHead);

  { the parts of a column header }
  TThemedHeader = (
    thHeaderDontCare, thHeaderRoot, thHeaderItemNormal, thHeaderItemHot, thHeaderItemPressed,
    thHeaderItemLeftNormal, thHeaderItemLeftHot, thHeaderItemLeftPressed, thHeaderItemRightNormal,
    thHeaderItemRightHot, thHeaderItemRightPressed, thHeaderSortArrowSortedUp, thHeaderSortArrowSortedDown);

  { the parts of a list view }
  TThemedListview = (
    tlListviewDontCare, tlListviewRoot, tlListItemNormal, tlListItemHot, tlListItemSelected, tlListItemDisabled,
    tlListItemSelectedNotFocus, tlListItemHotSelected, tlListGroup, tlListDetail, tlListSortDetail, tlEmptyText,
    tlGroupHeaderOpen, tlGroupHeaderOpenHot, tlGroupHeaderOpenSelected, tlGroupHeaderOpenSelectedHot,
    tlGroupHeaderOpenSelectedNotFocused, tlGroupHeaderOpenSelectedNotFocusedHot, tlGroupHeaderOpenMixedSelection,
    tlGroupHeaderOpenMixedSelectionHot, tlGroupHeaderClose, tlGroupHeaderCloseHot, tlGroupHeaderCloseSelected,
    tlGroupHeaderCloseSelectedHot, tlGroupHeaderCloseSelectedNotFocused, tlGroupHeaderCloseSelectedNotFocusedHot,
    tlGroupHeaderCloseMixedSelection, tlGroupHeaderCloseMixedSelectionHot, tlGroupHeaderLineOpen,
    tlGroupHeaderLineOpenHot, tlGroupHeaderLineOpenSelected, tlGroupHeaderLineOpenSelectedHot,
    tlGroupHeaderLineOpenSelectedNotFocused, tlGroupHeaderLineOpenSelectedNotFocusedHot,
    tlGroupHeaderLineOpenMixedSelection, tlGroupHeaderLineOpenMixedSelectionHot, tlGroupHeaderLineClose,
    tlGroupHeaderLineCloseHot, tlGroupHeaderLineCloseSelected, tlGroupHeaderLineCloseSelectedHot,
    tlGroupHeaderLineCloseSelectedNotFocused, tlGroupHeaderLineCloseSelectedNotFocusedHot,
    tlGroupHeaderLineCloseMixedSelection, tlGroupHeaderLineCloseMixedSelectionHot, tlExpandButtonNormal,
    tlExpandButtonHover, tlExpandButtonPushed, tlCollapseButtonNormal, tlCollapseButtonHover,
    tlCollapseButtonPushed, tlColumnDetail);

  { the parts of a menu bar and a popup menu }
  TThemedMenu = (
    tmMenuDontCare, tmMenuRoot, tmMenuItemNormal, tmMenuItemSelected, tmMenuItemDemoted, tmMenuDropDown,
    tmMenuBarItem, tmMenuBarDropDown, tmChevron, tmSeparator, tmMenuBarBackgroundActive,
    tmMenuBarBackgroundInactive, tmMenuBarItemNormal, tmMenuBarItemHot, tmMenuBarItemPushed, tmMenuBarItemDisabled,
    tmMenuBarItemDisabledHot, tmMenuBarItemDisabledPushed, tmPopupBackground, tmPopupBorders, tmPopupCheckNormal,
    tmPopupCheckDisabled, tmPopupBulletNormal, tmPopupBulletDisabled, tmPopupCheckBackgroundDisabled,
    tmPopupCheckBackgroundNormal, tmPopupCheckBackgroundBitmap, tmPopupGutter, tmPopupItemNormal, tmPopupItemHot,
    tmPopupItemDisabled, tmPopupItemDisabledHot, tmPopupSeparator, tmPopupSubMenuNormal, tmPopupSubMenuDisabled,
    tmSystemCloseNormal, tmSystemCloseDisabled, tmSystemMaximizeNormal, tmSystemMaximizeDisabled,
    tmSystemMinimizeNormal, tmSystemMinimizeDisabled, tmSystemRestoreNormal, tmSystemRestoreDisabled);

  { the parts of a progress bar }
  TThemedProgress = (
    tpProgressDontCare, tpProgressRoot, tpBar, tpBarVert, tpChunk, tpChunkVert, tpFill, tpFillVert, tpPulseOverlay,
    tpMoveOverlay, tpPulseOverlayVert, tpMoveOverlayVert, tpTransparentBarNormal, tpTransparentBarPartial,
    tpTransparentBarVertNormal, tpTransparentBarVertPartial);

  { the parts of a rebar }
  TThemedRebar = (
    trRebarDontCare, trRebarRoot, trGripper, trGripperVert, trBand, trChevronNormal, trChevronHot,
    trChevronPressed, trChevronVertNormal, trChevronVertHot, trChevronVertPressed);

  { the parts of a scroll bar }
  TThemedScrollBar = (
    tsScrollBarDontCare, tsScrollBarRoot, tsArrowBtnUpNormal, tsArrowBtnUpHot, tsArrowBtnUpPressed,
    tsArrowBtnUpDisabled, tsArrowBtnDownNormal, tsArrowBtnDownHot, tsArrowBtnDownPressed, tsArrowBtnDownDisabled,
    tsArrowBtnLeftNormal, tsArrowBtnLeftHot, tsArrowBtnLeftPressed, tsArrowBtnLeftDisabled, tsArrowBtnRightNormal,
    tsArrowBtnRightHot, tsArrowBtnRightPressed, tsArrowBtnRightDisabled, tsArrowBtnUpHover, tsArrowBtnDownHover,
    tsArrowBtnLeftHover, tsArrowBtnRightHover, tsThumbBtnHorzNormal, tsThumbBtnHorzHot, tsThumbBtnHorzPressed,
    tsThumbBtnHorzDisabled, tsThumbBtnHorzHover, tsThumbBtnVertNormal, tsThumbBtnVertHot, tsThumbBtnVertPressed,
    tsThumbBtnVertDisabled, tsThumbBtnVertHover, tsLowerTrackHorzNormal, tsLowerTrackHorzHot,
    tsLowerTrackHorzPressed, tsLowerTrackHorzDisabled, tsLowerTrackHorzHover, tsUpperTrackHorzNormal,
    tsUpperTrackHorzHot, tsUpperTrackHorzPressed, tsUpperTrackHorzDisabled, tsUpperTrackHorzHover,
    tsLowerTrackVertNormal, tsLowerTrackVertHot, tsLowerTrackVertPressed, tsLowerTrackVertDisabled,
    tsLowerTrackVertHover, tsUpperTrackVertNormal, tsUpperTrackVertHot, tsUpperTrackVertPressed,
    tsUpperTrackVertDisabled, tsUpperTrackVertHover, tsGripperHorzNormal, tsGripperHorzHot, tsGripperHorzPressed,
    tsGripperHorzDisabled, tsGripperHorzHover, tsGripperVertNormal, tsGripperVertHot, tsGripperVertPressed,
    tsGripperVertDisabled, tsGripperVertHover, tsSizeBoxRightAlign, tsSizeBoxLeftAlign, tsSizeBoxTopRightAlign,
    tsSizeBoxTopLeftAlign, tsSizeBoxHalfBottomRightAlign, tsSizeBoxHalfBottomLeftAlign, tsSizeBoxHalfTopRightAlign,
    tsSizeBoxHalfTopLeftAlign);

  { the parts of an up-down button }
  TThemedSpin = (
    tsSpinDontCare, tsSpinRoot, tsUpNormal, tsUpHot, tsUpPressed, tsUpDisabled, tsDownNormal, tsDownHot,
    tsDownPressed, tsDownDisabled, tsUpHorzNormal, tsUpHorzHot, tsUpHorzPressed, tsUpHorzDisabled,
    tsDownHorzNormal, tsDownHorzHot, tsDownHorzPressed, tsDownHorzDisabled);

  { the parts of a status bar }
  TThemedStatus = (
    tsStatusDontCare, tsStatusRoot, tsPane, tsGripperPane, tsGripper);

  { the parts of tabs }
  TThemedTab = (
    ttTabDontCare, ttTabRoot, ttTabItemNormal, ttTabItemHot, ttTabItemSelected, ttTabItemDisabled,
    ttTabItemFocused, ttTabItemLeftEdgeNormal, ttTabItemLeftEdgeHot, ttTabItemLeftEdgeSelected,
    ttTabItemLeftEdgeDisabled, ttTabItemLeftEdgeFocused, ttTabItemRightEdgeNormal, ttTabItemRightEdgeHot,
    ttTabItemRightEdgeSelected, ttTabItemRightEdgeDisabled, ttTabItemRightEdgeFocused, ttTabItemBothEdgeNormal,
    ttTabItemBothEdgeHot, ttTabItemBothEdgeSelected, ttTabItemBothEdgeDisabled, ttTabItemBothEdgeFocused,
    ttTopTabItemNormal, ttTopTabItemHot, ttTopTabItemSelected, ttTopTabItemDisabled, ttTopTabItemFocused,
    ttTopTabItemLeftEdgeNormal, ttTopTabItemLeftEdgeHot, ttTopTabItemLeftEdgeSelected,
    ttTopTabItemLeftEdgeDisabled, ttTopTabItemLeftEdgeFocused, ttTopTabItemRightEdgeNormal,
    ttTopTabItemRightEdgeHot, ttTopTabItemRightEdgeSelected, ttTopTabItemRightEdgeDisabled,
    ttTopTabItemRightEdgeFocused, ttTopTabItemBothEdgeNormal, ttTopTabItemBothEdgeHot,
    ttTopTabItemBothEdgeSelected, ttTopTabItemBothEdgeDisabled, ttTopTabItemBothEdgeFocused, ttPane, ttBody,
    ttAeroWizardBody);

  { the parts of a tool bar }
  TThemedToolBar = (
    ttbToolBarDontCare, ttbToolBarRoot, ttbButtonNormal, ttbButtonHot, ttbButtonPressed, ttbButtonDisabled,
    ttbButtonChecked, ttbButtonCheckedHot, ttbDropDownButtonNormal, ttbDropDownButtonHot, ttbDropDownButtonPressed,
    ttbDropDownButtonDisabled, ttbDropDownButtonChecked, ttbDropDownButtonCheckedHot, ttbSplitButtonNormal,
    ttbSplitButtonHot, ttbSplitButtonPressed, ttbSplitButtonDisabled, ttbSplitButtonChecked,
    ttbSplitButtonCheckedHot, ttbSplitButtonDropDownNormal, ttbSplitButtonDropDownHot,
    ttbSplitButtonDropDownPressed, ttbSplitButtonDropDownDisabled, ttbSplitButtonDropDownChecked,
    ttbSplitButtonDropDownCheckedHot, ttbSeparatorNormal, ttbSeparatorHot, ttbSeparatorPressed,
    ttbSeparatorDisabled, ttbSeparatorChecked, ttbSeparatorCheckedHot, ttbSeparatorVertNormal, ttbSeparatorVertHot,
    ttbSeparatorVertPressed, ttbSeparatorVertDisabled, ttbSeparatorVertChecked, ttbSeparatorVertCheckedHot);

  { the parts of a tool tip (Baloon is how Delphi spells it) }
  TThemedToolTip = (
    tttToolTipDontCare, tttToolTipRoot, tttStandardNormal, tttStandardLink, tttStandardTitleNormal,
    tttStandardTitleLink, tttBaloonNormal, tttBaloonLink, tttBaloonTitleNormal, tttBaloonTitleLink, tttCloseNormal,
    tttCloseHot, tttClosePressed);

  { the parts of a track bar }
  TThemedTrackBar = (
    ttbTrackBarDontCare, ttbTrackBarRoot, ttbTrack, ttbTrackVert, ttbThumbNormal, ttbThumbHot, ttbThumbPressed,
    ttbThumbFocused, ttbThumbDisabled, ttbThumbBottomNormal, ttbThumbBottomHot, ttbThumbBottomPressed,
    ttbThumbBottomFocused, ttbThumbBottomDisabled, ttbThumbTopNormal, ttbThumbTopHot, ttbThumbTopPressed,
    ttbThumbTopFocused, ttbThumbTopDisabled, ttbThumbVertNormal, ttbThumbVertHot, ttbThumbVertPressed,
    ttbThumbVertFocused, ttbThumbVertDisabled, ttbThumbLeftNormal, ttbThumbLeftHot, ttbThumbLeftPressed,
    ttbThumbLeftFocused, ttbThumbLeftDisabled, ttbThumbRightNormal, ttbThumbRightHot, ttbThumbRightPressed,
    ttbThumbRightFocused, ttbThumbRightDisabled, ttbThumbTics, ttbThumbTicsVert);

  { the parts of a tree view }
  TThemedTreeview = (
    ttTreeviewDontCare, ttTreeviewRoot, ttItemNormal, ttItemHot, ttItemSelected, ttItemDisabled,
    ttItemSelectedNotFocus, ttItemHotSelected, ttGlyphClosed, ttGlyphOpened, ttBranch, ttHotGlyphClosed,
    ttHotGlyphOpen);

  { the parts of a window frame }
  TThemedWindow = (
    twWindowDontCare, twWindowRoot, twCaptionActive, twCaptionInactive, twCaptionDisabled, twSmallCaptionActive,
    twSmallCaptionInactive, twSmallCaptionDisabled, twMinCaptionActive, twMinCaptionInactive, twMinCaptionDisabled,
    twSmallMinCaptionActive, twSmallMinCaptionInactive, twSmallMinCaptionDisabled, twMaxCaptionActive,
    twMaxCaptionInactive, twMaxCaptionDisabled, twSmallMaxCaptionActive, twSmallMaxCaptionInactive,
    twSmallMaxCaptionDisabled, twFrameLeftActive, twFrameLeftInactive, twFrameRightActive, twFrameRightInactive,
    twFrameBottomActive, twFrameBottomInactive, twSmallFrameLeftActive, twSmallFrameLeftInactive,
    twSmallFrameRightActive, twSmallFrameRightInactive, twSmallFrameBottomActive, twSmallFrameBottomInactive,
    twSysButtonNormal, twSysButtonHot, twSysButtonPushed, twSysButtonDisabled, twSysButtonInactive,
    twMDISysButtonNormal, twMDISysButtonHot, twMDISysButtonPushed, twMDISysButtonDisabled, twMDISysButtonInactive,
    twMinButtonNormal, twMinButtonHot, twMinButtonPushed, twMinButtonDisabled, twMinButtonInactive,
    twMDIMinButtonNormal, twMDIMinButtonHot, twMDIMinButtonPushed, twMDIMinButtonDisabled, twMDIMinButtonInactive,
    twMaxButtonNormal, twMaxButtonHot, twMaxButtonPushed, twMaxButtonDisabled, twMaxButtonInactive,
    twCloseButtonNormal, twCloseButtonHot, twCloseButtonPushed, twCloseButtonDisabled, twCloseButtonInactive,
    twSmallCloseButtonNormal, twSmallCloseButtonHot, twSmallCloseButtonPushed, twSmallCloseButtonDisabled,
    twSmallCloseButtonInactive, twMDICloseButtonNormal, twMDICloseButtonHot, twMDICloseButtonPushed,
    twMDICloseButtonDisabled, twMDICloseButtonInactive, twRestoreButtonNormal, twRestoreButtonHot,
    twRestoreButtonPushed, twRestoreButtonDisabled, twRestoreButtonInactive, twMDIRestoreButtonNormal,
    twMDIRestoreButtonHot, twMDIRestoreButtonPushed, twMDIRestoreButtonDisabled, twMDIRestoreButtonInactive,
    twHelpButtonNormal, twHelpButtonHot, twHelpButtonPushed, twHelpButtonDisabled, twHelpButtonInactive,
    twMDIHelpButtonNormal, twMDIHelpButtonHot, twMDIHelpButtonPushed, twMDIHelpButtonDisabled,
    twMDIHelpButtonInactive, twHorzScrollNormal, twHorzScrollHot, twHorzScrollPushed, twHorzScrollDisabled,
    twHorzThumbNormal, twHorzThumbHot, twHorzThumbPushed, twHorzThumbDisabled, twVertScrollNormal, twVertScrollHot,
    twVertScrollPushed, twVertScrollDisabled, twVertThumbNormal, twVertThumbHot, twVertThumbPushed,
    twVertThumbDisabled, twDialog, twCaptionSizingTemplate, twSmallCaptionSizingTemplate,
    twFrameLeftSizingTemplate, twSmallFrameLeftSizingTemplate, twFrameRightSizingTemplate,
    twSmallFrameRightSizingTemplate, twFrameBottomSizingTemplate, twSmallFrameBottomSizingTemplate);

  { a cell of a grid: GridCellColors has what each is drawn in. Gradient and Classic cells are drawn like the others.
    Delphi's buttons in a cell and its row indicators (tgDropDownButton..., tgEllipsisButton..., tgIndicator...) are
    pictures of a style file: they are not here }
  TThemedGrid = (
    tgGridDontCare, tgGridRoot,
    tgCellNormal, tgCellSelected, tgCellRowSelectedLeft, tgCellRowSelectedCenter, tgCellRowSelectedRight,
    tgFixedCellNormal, tgFixedCellHot, tgFixedCellPressed,
    tgGradientCellNormal, tgGradientCellSelected, tgGradientCellRowSelectedLeft, tgGradientCellRowSelectedCenter,
    tgGradientCellRowSelectedRight, tgGradientFixedCellNormal, tgGradientFixedCellHot, tgGradientFixedCellPressed,
    tgClassicCellNormal, tgClassicCellSelected, tgClassicCellRowSelectedLeft, tgClassicCellRowSelectedCenter,
    tgClassicCellRowSelectedRight, tgClassicFixedCellNormal, tgClassicFixedCellHot, tgClassicFixedCellPressed);

  { a panel's ground, and its edge: raised, one unit wide. The colors of the edge are ecEdgeHighLightColor and
    ecEdgeShadowColor }
  TThemedPanel = (tpPanelDontCare, tpPanelRoot, tpPanelBackground, tpPanelBevel);

  { the texts GetStyleFontColor knows (Catgeory is how Delphi spells it) }
  TStyleFont = (
    sfButtonTextDisabled, sfButtonTextFocused, sfButtonTextHot, sfButtonTextNormal, sfButtonTextPressed,
    sfCaptionTextInactive, sfCaptionTextNormal, sfCategoryPanelGroupHeaderHot, sfCategoryPanelGroupHeaderNormal,
    sfCatgeoryButtonsCategoryNormal, sfCatgeoryButtonsCategorySelected, sfCatgeoryButtonsHot,
    sfCatgeoryButtonsNormal, sfCatgeoryButtonsSelected, sfCheckBoxTextDisabled, sfCheckBoxTextFocused,
    sfCheckBoxTextHot, sfCheckBoxTextNormal, sfCheckBoxTextPressed, sfComboBoxItemDisabled, sfComboBoxItemFocused,
    sfComboBoxItemHot, sfComboBoxItemNormal, sfComboBoxItemSelected, sfEditBoxTextDisabled, sfEditBoxTextFocused,
    sfEditBoxTextHot, sfEditBoxTextNormal, sfEditBoxTextSelected, sfGridItemFixedHot, sfGridItemFixedNormal,
    sfGridItemFixedPressed, sfGridItemNormal, sfGridItemSelected, sfGroupBoxTextDisabled, sfGroupBoxTextNormal,
    sfHeaderSectionTextDisabled, sfHeaderSectionTextHot, sfHeaderSectionTextNormal, sfHeaderSectionTextPressed,
    sfListItemTextDisabled, sfListItemTextFocused, sfListItemTextHot, sfListItemTextNormal, sfListItemTextSelected,
    sfMenuItemTextDisabled, sfMenuItemTextHot, sfMenuItemTextNormal, sfMenuItemTextSelected, sfPanelTextDisabled,
    sfPanelTextNormal, sfPopupMenuItemTextDisabled, sfPopupMenuItemTextHot, sfPopupMenuItemTextNormal,
    sfPopupMenuItemTextSelected, sfRadioButtonTextDisabled, sfRadioButtonTextFocused, sfRadioButtonTextHot,
    sfRadioButtonTextNormal, sfRadioButtonTextPressed, sfSmCaptionTextInactive, sfSmCaptionTextNormal,
    sfStatusPanelTextDisabled, sfStatusPanelTextNormal, sfTabTextActiveDisabled, sfTabTextActiveHot,
    sfTabTextActiveNormal, sfTabTextInactiveDisabled, sfTabTextInactiveHot, sfTabTextInactiveNormal,
    sfTextLabelTextDisabled, sfTextLabelTextNormal, sfToolItemTextDisabled, sfToolItemTextHot,
    sfToolItemTextNormal, sfToolItemTextSelected, sfTreeItemTextDisabled, sfTreeItemTextFocused, sfTreeItemTextHot,
    sfTreeItemTextNormal, sfTreeItemTextSelected, sfWindowTextDisabled, sfWindowTextNormal);

  { the grounds GetStyleColor knows. Vcl.Styles, this platform's CSS, has another TStyleColor: a unit that uses both and
    declares a variable of the type says which (Vcl.Themes.TStyleColor); the names below are only here }
  TStyleColor = (
    scBorder, scButtonDisabled, scButtonFocused, scButtonHot, scButtonNormal, scButtonPressed, scCategoryButtons,
    scCategoryButtonsGradientBase, scCategoryButtonsGradientEnd, scCategoryPanelGroup, scComboBox,
    scComboBoxDisabled, scEdit, scEditDisabled, scGrid, scGenericBackground, scGenericGradientBase,
    scGenericGradientEnd, scHintGradientBase, scHintGradientEnd, scListBox, scListBoxDisabled, scListView, scPanel,
    scPanelDisabled, scSplitter, scToolBarGradientBase, scToolBarGradientEnd, scTreeView, scWindow);

  { one part of a class in one state: what GetElementDetails gives and the drawing takes }
  TThemedElementDetails = record
    Element: TThemedElement;
    Part: Integer;
    State: Integer;
  end;
  PThemedElementDetails = ^TThemedElementDetails;

  TElementColor = (ecBorderColor, ecFillColor, ecTextColor, ecEdgeLightColor, ecEdgeHighLightColor, ecEdgeShadowColor,
    ecEdgeDkShadowColor, ecEdgeFillColor, ecTransparentColor, ecGradientColor1, ecGradientColor2, ecGradientColor3,
    ecGradientColor4, ecGradientColor5, ecShadowColor, ecGlowColor, ecTextBorderColor, ecTextShadowColor,
    ecGlyphTextColor, ecGlyphTransparentColor, ecFillColorHint, ecBorderColorHint, ecAccentColorHint, ecTextColorHint,
    ecHeading1TextColor, ecHeading2TextColor, ecBodyTextColor);
  TElementSize = (esMinimum, esActual, esStretch);
  TElementMargin = (emSizing, emContent, emCaption);

  TStyleTextFlag = (stfTextColor, stfBorderColor, stfBorderSize, stfShadowColor, stfShadowOffset, stfGlowSize);
  TStyleTextFlags = set of TStyleTextFlag;

  { what DrawText changes of the part's own text: only the fields Flags names }
  TStyleTextOptions = record
    Flags: TStyleTextFlags;
    TextColor: TColor;
    BorderColor: TColor;
    BorderSize: Integer;
    ShadowColor: TColor;
    ShadowOffset: TPoint;
    GlowSize: Integer;
  end;

  { Delphi's way to the pictures of Windows' visual styles (uxtheme), for code that draws a control's parts itself with GDI.
    There are no VCL styles here - the platform's controls draw themselves, from the theme and the style sheets - so this
    is always the system style, and what only a style file has is left out. The cells of a grid (teGrid) and panels (tePanel) are
    the exception: drawn in the system colors, with the visual styles off too.

    Sizes: controls measure and paint in 96 to the inch here (the platform scales the picture), so a DPI of 0 is 96. Pass
    the DPI when drawing for something else, a bitmap in the monitor's pixels say.

    Dark scheme: the pictures stay the light ones. Windows has no documented dark variant of these classes.

    Every function answers False when it drew or found nothing: the visual styles are off, or the theme has no such part }
  TCustomStyleServices = class
  private
    function IsAlways: Boolean;
    function GetName: string;
    function GetEnabled: Boolean;
    function GetTheme(Element: TThemedElement): HTHEME;
    function GetThemeForDPI(Element: TThemedElement; DPI: Integer): HTHEME;
  public
    { an element, part and state by the name of the picture }
    function GetElementDetails(Detail: TThemedButton): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedComboBox): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedEdit): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedExplorerBar): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedGrid): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedHeader): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedListview): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedMenu): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedPanel): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedProgress): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedRebar): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedScrollBar): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedSpin): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedStatus): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedTab): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedToolBar): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedToolTip): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedTrackBar): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedTreeview): TThemedElementDetails; overload;
    function GetElementDetails(Detail: TThemedWindow): TThemedElementDetails; overload;
    function DrawElement(DC: HDC; const Details: TThemedElementDetails; const R: TRect; ClipRect: PRect = nil;
      DPI: Integer = 0): Boolean; overload;
    function DrawElement(DC: HDC; const Details: TThemedElementDetails; const R: TRect; const ClipRect: TRect;
      DPI: Integer = 0): Boolean; overload;
    function DrawEdge(DC: HDC; const Details: TThemedElementDetails; const R: TRect; Edge, Flags: Cardinal;
      ContentRect: PRect = nil; DPI: Integer = 0): Boolean;
    { the text in the part's font color. AColor other than clNone replaces it; tfCalcRect changes R only }
    function DrawText(DC: HDC; const Details: TThemedElementDetails; const S: string; var R: TRect; Flags: TTextFormat;
      AColor: TColor = clNone; DPI: Integer = 0): Boolean; overload;
    function DrawText(DC: HDC; const Details: TThemedElementDetails; const S: string; var R: TRect; Flags: TTextFormat;
      const Options: TStyleTextOptions; DPI: Integer = 0): Boolean; overload;
    { with DrawText's DT_ flags. Flags2 is Windows' DTT_GRAYED (1), which draws in clGrayText }
    function DrawText(DC: HDC; const Details: TThemedElementDetails; const S: string; const R: TRect;
      Flags, Flags2: Cardinal; DPI: Integer = 0): Boolean; overload;
    { the theme's color of the part; clNone and False where it has none }
    function GetElementColor(const Details: TThemedElementDetails; ElementColor: TElementColor;
      out AColor: TColor): Boolean;
    function GetElementSize(DC: HDC; const Details: TThemedElementDetails; ElementSize: TElementSize; out Size: TSize;
      DPI: Integer = 0): Boolean; overload;
    function GetElementSize(DC: HDC; const Details: TThemedElementDetails; const R: TRect; ElementSize: TElementSize;
      out Size: TSize; DPI: Integer = 0): Boolean; overload;
    function GetElementContentRect(DC: HDC; const Details: TThemedElementDetails; const BoundingRect: TRect;
      out AContentRect: TRect; DPI: Integer = 0): Boolean;
    { the same as an answer: the whole BoundingRect where the theme does not know }
    function ContentRect(DC: HDC; const Details: TThemedElementDetails; const BoundingRect: TRect): TRect;
    function GetElementMargins(DC: HDC; const Details: TThemedElementDetails; ElementMargin: TElementMargin;
      out Margins: Winapi.UxTheme.TMargins; DPI: Integer = 0): Boolean;
    { the outline as a region, which is the caller's to delete }
    function GetElementRegion(const Details: TThemedElementDetails; const Rect: TRect; out Region: HRGN): Boolean;
    function GetTextExtent(DC: HDC; const Details: TThemedElementDetails; const AText: string; Flags: TTextFormat;
      out ExtentRect: TRect; DPI: Integer = 0): Boolean;
    function HasTransparentParts(const Details: TThemedElementDetails): Boolean;
    { what is under a control, drawn on Target: for a control that lets its parent show through. Window is the control's
      Handle, Bounds the place in the control (nil: all of it), at the same place on Target. A control has no window to
      ask here: what the controls it is in paint is painted, without the other controls on them. Any other window is
      asked as Windows does. OnlyIfTransparent: only when the part of Details lets something through. False: nothing was
      drawn, also before the form has been painted once }
    function DrawParentBackground(Window: HWND; Target: HDC; const Details: TThemedElementDetails;
      OnlyIfTransparent: Boolean; const Bounds: TRect): Boolean; overload;
    function DrawParentBackground(Window: HWND; Target: HDC; const Details: TThemedElementDetails;
      OnlyIfTransparent: Boolean; Bounds: PRect = nil): Boolean; overload;
    { without a part (nil) it is always drawn }
    function DrawParentBackground(Window: HWND; Target: HDC; Details: PThemedElementDetails;
      OnlyIfTransparent: Boolean; Bounds: PRect = nil): Boolean; overload;
    { the system color such a ground has }
    function GetStyleColor(Color: TStyleColor): TColor;
    { the system color such a text has }
    function GetStyleFontColor(Font: TStyleFont): TColor;
    { the color itself: no style replaces the system's }
    function GetSystemColor(AColor: TColor): TColor;
    { uxtheme's handles, for a call that is not here. They are the services' to close: ask again each time, the ones from
      before are closed when the theme changes }
    property Theme[Element: TThemedElement]: HTHEME read GetTheme;
    property ThemeForDPI[Element: TThemedElement; DPI: Integer]: HTHEME read GetThemeForDPI;
    { whether Windows draws with visual styles }
    property Available: Boolean read GetEnabled;
    property Enabled: Boolean read GetEnabled;
    property IsSystemStyle: Boolean read IsAlways;
    property Name: string read GetName;
  end;

{ the same one for every control }
function StyleServices(AControl: TControl = nil): TCustomStyleServices;

var
  FollowPlatformTheme: Boolean = True;

{ Apply the platform's styles to the platform theme now (done at start and on every
  style change). }
procedure ApplyPlatformTheme;


implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Generics.Defaults,
  Vcl.Base.Forms,
  Vcl.Color,
  System.EncodingDetect,
  System.AppInfo,
  System.Json,
  System.Lang,
  Vcl.Palette,
  System.Settings,
  System.Utils,
  Win32.UI.HiDpi,
  Vcl.Style,
  Vcl.Canvas,
  Vcl.Direct2D;
{$ENDREGION}

{ ---- SCTheme ---- }


var
  { what ApplyPlatformTheme has put last }
  GLastApplied: string;
  // 팔레트 세대 카운터. TThemeManager.NotifyChanged 에서 증가.
  GThemeGen: Integer = 0;

type
  TThemeTokenDef = record
    Key: string;
    Hex: string;
  end;

  TThemeMetricDef = record
    Key: string;
    Value: string;
  end;

  /// <summary>
  ///   스코프 토큰 카탈로그 항목 — 토큰 키 + 폴백 부모 + 설명.
  ///   Fallback 은 베이스 토큰 또는 또 다른 카탈로그 토큰을 가리킨다.
  /// </summary>
  TThemeCatalogEntry = record
    Key: string;
    Fallback: string;
    Desc: PResStringRec;
  end;

const
  { 내장 기본 Dark 테마 — data/themes/dark.json 과 1:1 동일.
    외부 테마 파일이 없거나 일부 키를 누락해도 이 테이블이 색상을 보장한다. }
  CBuiltinDark: array[0..52] of TThemeTokenDef = (
    (Key: 'bg';              Hex: '#1E1E1E'),
    (Key: 'bg.secondary';    Hex: '#252526'),
    { 주의: 셋째 바탕은 <b>첫째·둘째 바탕 위의 호버</b>로도 쓰인다(행·토글·내비 항목). 플랫폼이 창 바탕을 #292929 로
      바꾸면 #2D2D2D 는 그 위에서 보이지 않는다 — Fluent 의 grey 20(#333333, 어두운 neutral background 2 hover). }
    (Key: 'bg.tertiary';     Hex: '#333333'),
    (Key: 'bg.card';         Hex: '#252526'),
    (Key: 'bg.input';        Hex: '#3C3C3C'),
    (Key: 'bg.disabled';     Hex: '#2D2D2D'),
    (Key: 'panel.bg';        Hex: '#252526'),
    (Key: 'selection';       Hex: '#264F78'),
    (Key: 'selection.text';  Hex: '#FFFFFF'),
    (Key: 'caption.bg';      Hex: '#1A1A1A'),
    (Key: 'tab.bar';         Hex: '#252526'),
    (Key: 'tab.active';      Hex: '#1E1E1E'),
    (Key: 'tab.inactive';    Hex: '#2D2D2D'),
    (Key: 'tab.hover';       Hex: '#37373D'),
    (Key: 'text';            Hex: '#D4D4D4'),
    (Key: 'text.secondary';  Hex: '#A0A0A0'),
    (Key: 'text.disabled';   Hex: '#5A5A5A'),
    (Key: 'text.inverse';    Hex: '#FFFFFF'),
    (Key: 'text.link';       Hex: '#479EF5'),
    (Key: 'border';          Hex: '#3C3C3C'),
    (Key: 'border.subtle';   Hex: '#2D2D2D'),
    (Key: 'border.strong';   Hex: '#444444'),
    (Key: 'border.focus';    Hex: '#2675C9'),
    (Key: 'border.emphasis'; Hex: '#9CA3AF'),   // 테마 무관 시각 강조용 회색(리사이즈 그립 등) — 어두운 배경에서 밝은 회색
    (Key: 'accent';          Hex: '#2675C9'),
    (Key: 'accent.hover';    Hex: '#1F63AB'),
    (Key: 'accent.pressed';  Hex: '#19528E'),
    (Key: 'accent.subtle';   Hex: '#0C3B5E'),
    (Key: 'control.bg';      Hex: '#3C3C3C'),
    (Key: 'control.text';    Hex: '#CCCCCC'),
    (Key: 'button.bg';       Hex: '#333333'),
    (Key: 'button.hover';    Hex: '#3E3E42'),
    (Key: 'button.pressed';  Hex: '#2A2A2E'),
    (Key: 'button.primary';  Hex: '#2675C9'),
    (Key: 'status.success';  Hex: '#4EC9B0'),
    (Key: 'status.warning';  Hex: '#CCA700'),
    (Key: 'status.danger';   Hex: '#DC626D'),
    (Key: 'scrollbar';       Hex: '#424242'),
    (Key: 'scrollbar.hover'; Hex: '#555555'),
    (Key: 'splitter';        Hex: '#1E1E1E'),
    // 주의: 호버·끌기 표시는 강조색(파랑)이 아니라 회색이다.
    (Key: 'splitter.hover';  Hex: '#7A7A7A'),
    (Key: 'shadow';          Hex: '#000000'),
    (Key: 'window.border';   Hex: '#555555'),
    (Key: 'syntax.keyword';      Hex: '#C678DD'),
    (Key: 'syntax.string';       Hex: '#98C379'),
    (Key: 'syntax.number';       Hex: '#D19A66'),
    (Key: 'syntax.function';     Hex: '#61AFEF'),
    (Key: 'syntax.type';         Hex: '#E5C07B'),
    (Key: 'syntax.operator';     Hex: '#56B6C2'),
    (Key: 'syntax.variable';     Hex: '#E06C75'),
    (Key: 'syntax.directive';    Hex: '#7F848E'),
    { 콘텐츠 패널 제목 바 — 패널(#252526)보다 한 톤 밝은 슬레이트 바 + 밝은 글자 }
    (Key: 'content.title.bg';    Hex: '#34383F'),
    (Key: 'content.title.fg';    Hex: '#F5F5F5')
  );

  { 내장 기본 Light 테마 — data/themes/light.json 과 1:1 동일. }
  CBuiltinLight: array[0..52] of TThemeTokenDef = (
    (Key: 'bg';              Hex: '#FFFFFF'),
    (Key: 'bg.secondary';    Hex: '#F5F5F5'),
    (Key: 'bg.tertiary';     Hex: '#EBEBEB'),
    (Key: 'bg.card';         Hex: '#FFFFFF'),
    (Key: 'bg.input';        Hex: '#FFFFFF'),
    (Key: 'bg.disabled';     Hex: '#F0F0F0'),
    (Key: 'panel.bg';        Hex: '#F5F5F5'),
    (Key: 'selection';       Hex: '#EBF3FC'),
    (Key: 'selection.text';  Hex: '#242424'),
    (Key: 'caption.bg';      Hex: '#F5F5F5'),
    (Key: 'tab.bar';         Hex: '#F5F5F5'),
    (Key: 'tab.active';      Hex: '#FFFFFF'),
    (Key: 'tab.inactive';    Hex: '#ECECEC'),
    (Key: 'tab.hover';       Hex: '#E8E8E8'),
    (Key: 'text';            Hex: '#242424'),
    (Key: 'text.secondary';  Hex: '#616161'),
    (Key: 'text.disabled';   Hex: '#A6A6A6'),
    (Key: 'text.inverse';    Hex: '#FFFFFF'),
    (Key: 'text.link';       Hex: '#115EA3'),
    { 주의: 테두리는 한 단계 옅게 둔다 — #BDBDBD·#D6D6D6 이면 탭·패널·분할선마다 선이 진하다. }
    (Key: 'border';          Hex: '#D1D1D1'),
    (Key: 'border.subtle';   Hex: '#E0E0E0'),
    (Key: 'border.strong';   Hex: '#616161'),
    (Key: 'border.focus';    Hex: '#0F6CBD'),
    (Key: 'border.emphasis'; Hex: '#4B5563'),   // 테마 무관 시각 강조용 회색(리사이즈 그립 등) — 밝은 배경에서 짙은 회색
    (Key: 'accent';          Hex: '#0F6CBD'),
    (Key: 'accent.hover';    Hex: '#115EA3'),
    (Key: 'accent.pressed';  Hex: '#0F548C'),
    (Key: 'accent.subtle';   Hex: '#EBF3FC'),
    (Key: 'control.bg';      Hex: '#FFFFFF'),
    (Key: 'control.text';    Hex: '#1E1E1E'),
    (Key: 'button.bg';       Hex: '#E1E1E1'),
    (Key: 'button.hover';    Hex: '#D4D4D4'),
    (Key: 'button.pressed';  Hex: '#C0C0C0'),
    (Key: 'button.primary';  Hex: '#0F6CBD'),
    (Key: 'status.success';  Hex: '#107C10'),
    (Key: 'status.warning';  Hex: '#BC4B09'),
    (Key: 'status.danger';   Hex: '#C50F1F'),
    (Key: 'scrollbar';       Hex: '#AEAEAE'),
    (Key: 'scrollbar.hover'; Hex: '#888888'),
    (Key: 'splitter';        Hex: '#C6C6C6'),
    (Key: 'splitter.hover';  Hex: '#666666'),
    (Key: 'shadow';          Hex: '#000000'),
    (Key: 'window.border';   Hex: '#6F6F6F'),
    (Key: 'syntax.keyword';      Hex: '#A626A4'),
    (Key: 'syntax.string';       Hex: '#50A14F'),
    (Key: 'syntax.number';       Hex: '#986801'),
    (Key: 'syntax.function';     Hex: '#4078F2'),
    (Key: 'syntax.type';         Hex: '#C18401'),
    (Key: 'syntax.operator';     Hex: '#0184BC'),
    (Key: 'syntax.variable';     Hex: '#E45649'),
    (Key: 'syntax.directive';    Hex: '#A0A1A7'),
    { 콘텐츠 패널 제목 바 — 짙은 슬레이트 그레이 바 + 흰색 글자(라이트 테마 대비 강조) }
    (Key: 'content.title.bg';    Hex: '#37414A'),
    (Key: 'content.title.fg';    Hex: '#FFFFFF')
  );

  { 내장 기본 metric — Dark/Light 공통. 준거: Windows 11 / WinUI. }
  CBuiltinMetrics: array[0..29] of TThemeMetricDef = (
    (Key: 'font.family';      Value: 'Segoe UI'),
    (Key: 'font.family.mono'; Value: 'Cascadia Mono, Consolas'),
    (Key: 'font.size';        Value: '9'),
    (Key: 'font.size.small';  Value: '8'),
    (Key: 'font.size.large';  Value: '11'),
    (Key: 'spacing.xs';       Value: '2'),
    (Key: 'spacing.sm';       Value: '4'),
    (Key: 'spacing.md';       Value: '8'),
    (Key: 'spacing.lg';       Value: '12'),
    (Key: 'spacing.xl';       Value: '16'),
    (Key: 'radius.sm';        Value: '2'),
    (Key: 'radius.md';        Value: '4'),
    (Key: 'radius.lg';        Value: '8'),
    (Key: 'radius.full';      Value: '9999'),
    { 컨트롤 높이 — WinUI 타깃 규칙: 최소 40x40, 단 폭 120 이상이면 높이 32 로 완화. }
    (Key: 'control.height.sm'; Value: '24'),
    (Key: 'control.height.md'; Value: '32'),
    (Key: 'control.height.lg'; Value: '40'),
    { 컨트롤 좌우 안쪽 여백 — 밀도 단계별. 지금까지 컨트롤마다 6/8 로 흩어져 있었다. }
    (Key: 'pad.control.sm';   Value: '6'),
    (Key: 'pad.control.md';   Value: '8'),
    (Key: 'pad.control.lg';   Value: '12'),
    { 클릭 판정 최소 변(px). 시각 크기와 별개 — 판정만 넓힌다. }
    (Key: 'hit.min';           Value: '40'),
    { 모션 — 현재 코드가 이미 쓰는 값을 성문화(접기 애니메이션 5곳이 160/200). }
    (Key: 'motion.duration.fast';   Value: '160'),
    (Key: 'motion.duration.normal'; Value: '200'),
    { 타입 램프(px). 주의: VCL Font.Size 는 pt 라 쓰는 자리에서 변환한다(pt = px * 72 / 96). }
    (Key: 'type.caption';      Value: '12'),
    (Key: 'type.body';         Value: '14'),
    (Key: 'type.body.large';   Value: '18'),
    (Key: 'type.subtitle';     Value: '20'),
    (Key: 'type.title';        Value: '28'),
    (Key: 'type.title.large';  Value: '40'),
    (Key: 'type.display';      Value: '68')
  );

  { 스코프 토큰 카탈로그 — 컨트롤·요소·상태 단위 세분화 토큰의 단일 소스.
    각 항목의 Fallback 은 베이스 토큰(내장 41) 또는 또 다른 카탈로그 토큰을
    가리킨다. 테마가 스코프 토큰을 정의하지 않으면 이 폴백을 따라 해석된다.
    Phase C(컨트롤 마이그레이션)에서 컨트롤이 채택하며 점진 확장된다. }
  CScopedTokens: array[0..131] of TThemeCatalogEntry = (
    { 디자인 지면 }
    (Key: 'canvas.bg'; Fallback: 'bg.tertiary'; Desc: @SThemeTokenCanvasBg),

    { 코드 편집기 — 화면의 색을 따르되, 테마가 편집기만 따로 정할 수 있다 }
    (Key: 'editor.bg'; Fallback: 'bg'; Desc: @SThemeTokenEditorBg),
    (Key: 'editor.fg'; Fallback: 'text'; Desc: @SThemeTokenEditorFg),
    (Key: 'editor.gutter.bg'; Fallback: 'bg.secondary'; Desc: @SThemeTokenEditorGutterBg),
    (Key: 'editor.gutter.fg'; Fallback: 'text.secondary'; Desc: @SThemeTokenEditorGutterFg),
    (Key: 'editor.line.active'; Fallback: 'bg.secondary'; Desc: @SThemeTokenEditorLineActive),
    (Key: 'editor.selection.bg'; Fallback: 'selection'; Desc: @SThemeTokenEditorSelectionBg),
    (Key: 'editor.selection.fg'; Fallback: 'selection.text'; Desc: @SThemeTokenEditorSelectionFg),
    (Key: 'syntax.comment'; Fallback: 'text.secondary'; Desc: @SThemeTokenSyntaxComment),

    { 도킹 패널 }
    (Key: 'dock.caption.bg'; Fallback: 'bg.tertiary'; Desc: @SThemeTokenDockCaptionBg),

    { 캡션바 — 비활성 창. 주의: 폴백은 'bg' — 밝음에선 흰색, 어둠에선 활성(#1A1A1A)보다 밝은 #1E1E1E 라 활성 창이 한눈에 갈린다. }
    (Key: 'caption.bg.inactive'; Fallback: 'bg'; Desc: @SThemeTokenCaptionBgInactive),

    { 그리드 (TGrid FColors 전체 매핑) }
    (Key: 'grid.bg'; Fallback: 'panel.bg'; Desc: @SThemeTokenGridBg),
    (Key: 'grid.row.alt.bg'; Fallback: 'grid.bg'; Desc: @SThemeTokenGridRowAltBg),
    (Key: 'grid.row.hover.bg'; Fallback: 'bg.tertiary'; Desc: @SThemeTokenGridRowHoverBg),
    (Key: 'grid.row.selected.bg'; Fallback: 'selection'; Desc: @SThemeTokenGridRowSelectedBg),
    (Key: 'grid.row.selected.fg'; Fallback: 'selection.text'; Desc: @SThemeTokenGridRowSelectedFg),
    (Key: 'grid.row.inserted.bg'; Fallback: 'status.success'; Desc: @SThemeTokenGridRowInsertedBg),
    (Key: 'grid.cell.fg'; Fallback: 'text'; Desc: @SThemeTokenGridCellFg),
    (Key: 'grid.cell.deleted.fg'; Fallback: 'text.disabled'; Desc: @SThemeTokenGridCellDeletedFg),
    (Key: 'grid.cell.modified.bg'; Fallback: 'accent.subtle'; Desc: @SThemeTokenGridCellModifiedBg),
    (Key: 'grid.cell.null.bg'; Fallback: 'accent'; Desc: @SThemeTokenGridCellNullBg),
    (Key: 'grid.cell.null.fg'; Fallback: 'accent.subtle'; Desc: @SThemeTokenGridCellNullFg),
    (Key: 'grid.line'; Fallback: 'border.subtle'; Desc: @SThemeTokenGridLine),
    (Key: 'grid.header.bg'; Fallback: 'grid.bg'; Desc: @SThemeTokenGridHeaderBg),
    (Key: 'grid.header.fg'; Fallback: 'text.secondary'; Desc: @SThemeTokenGridHeaderFg),
    (Key: 'grid.header.line'; Fallback: 'border'; Desc: @SThemeTokenGridHeaderLine),
    (Key: 'grid.focus.border'; Fallback: 'border.strong'; Desc: @SThemeTokenGridFocusBorder),
    (Key: 'grid.indicator.modified'; Fallback: 'accent'; Desc: @SThemeTokenGridIndicatorModified),
    (Key: 'grid.editor.bg'; Fallback: 'bg.input'; Desc: @SThemeTokenGridEditorBg),
    (Key: 'grid.editor.fg'; Fallback: 'text'; Desc: @SThemeTokenGridEditorFg),
    (Key: 'grid.navbar.bg'; Fallback: 'bg.tertiary'; Desc: @SThemeTokenGridNavbarBg),
    (Key: 'grid.navbar.border'; Fallback: 'border.strong'; Desc: @SThemeTokenGridNavbarBorder),
    (Key: 'grid.navbar.fg'; Fallback: 'text.secondary'; Desc: @SThemeTokenGridNavbarFg),
    { 네비게이터 / 트리 }
    (Key: 'nav.bg'; Fallback: 'panel.bg'; Desc: @SThemeTokenNavBg),
    (Key: 'nav.item.fg'; Fallback: 'text'; Desc: @SThemeTokenNavItemFg),
    (Key: 'nav.item.hover.bg'; Fallback: 'bg.tertiary'; Desc: @SThemeTokenNavItemHoverBg),
    (Key: 'nav.item.selected.bg'; Fallback: 'selection'; Desc: @SThemeTokenNavItemSelectedBg),
    (Key: 'nav.item.selected.fg'; Fallback: 'selection.text'; Desc: @SThemeTokenNavItemSelectedFg),
    (Key: 'nav.group.fg'; Fallback: 'text.secondary'; Desc: @SThemeTokenNavGroupFg),
    (Key: 'nav.accent'; Fallback: 'accent'; Desc: @SThemeTokenNavAccent),
    (Key: 'nav.badge.bg'; Fallback: 'bg.tertiary'; Desc: @SThemeTokenNavBadgeBg),
    (Key: 'nav.badge.fg'; Fallback: 'text.secondary'; Desc: @SThemeTokenNavBadgeFg),
    (Key: 'nav.search.bg'; Fallback: 'bg'; Desc: @SThemeTokenNavSearchBg),
    (Key: 'nav.search.match'; Fallback: 'status.danger'; Desc: @SThemeTokenNavSearchMatch),
    (Key: 'nav.resize.bar'; Fallback: 'border.emphasis'; Desc: @SThemeTokenNavResizeBar),
    { 탭 }
    (Key: 'tab.active.fg'; Fallback: 'text'; Desc: @SThemeTokenTabActiveFg),
    (Key: 'tab.inactive.fg'; Fallback: 'text.secondary'; Desc: @SThemeTokenTabInactiveFg),
    (Key: 'tab.border'; Fallback: 'border'; Desc: @SThemeTokenTabBorder),
    { 스플리터 }
    (Key: 'splitter.line'; Fallback: 'border'; Desc: @SThemeTokenSplitterLine),
    (Key: 'splitter.hover'; Fallback: 'border.emphasis'; Desc: @SThemeTokenSplitterHover),
    { 스크롤바 }
    (Key: 'scrollbar.track'; Fallback: 'bg.secondary'; Desc: @SThemeTokenScrollbarTrack),
    (Key: 'scrollbar.thumb'; Fallback: 'scrollbar'; Desc: @SThemeTokenScrollbarThumb),
    (Key: 'scrollbar.thumb.hover'; Fallback: 'scrollbar.hover'; Desc: @SThemeTokenScrollbarThumbHover),
    (Key: 'scrollbar.button'; Fallback: 'control.bg'; Desc: @SThemeTokenScrollbarButton),
    (Key: 'scrollbar.thumb.pressed'; Fallback: 'text.secondary'; Desc: @SThemeTokenScrollbarThumbPressed),
    { 메뉴 }
    (Key: 'menu.bg'; Fallback: 'bg.secondary'; Desc: @SThemeTokenMenuBg),
    (Key: 'menu.item.fg'; Fallback: 'text'; Desc: @SThemeTokenMenuItemFg),
    (Key: 'menu.item.hover.bg'; Fallback: 'accent.subtle'; Desc: @SThemeTokenMenuItemHoverBg),
    (Key: 'menu.item.disabled.fg'; Fallback: 'text.disabled'; Desc: @SThemeTokenMenuItemDisabledFg),
    (Key: 'menu.separator'; Fallback: 'border.subtle'; Desc: @SThemeTokenMenuSeparator),
    { 입력 컨트롤 }
    (Key: 'input.bg'; Fallback: 'bg.input'; Desc: @SThemeTokenInputBg),
    (Key: 'input.fg'; Fallback: 'text'; Desc: @SThemeTokenInputFg),
    (Key: 'input.border'; Fallback: 'border'; Desc: @SThemeTokenInputBorder),
    (Key: 'input.border.focus'; Fallback: 'border.focus'; Desc: @SThemeTokenInputBorderFocus),
    (Key: 'input.border.hover'; Fallback: 'border.strong'; Desc: @SThemeTokenInputBorderHover),
    (Key: 'input.placeholder'; Fallback: 'text.disabled'; Desc: @SThemeTokenInputPlaceholder),
    { 버튼 (button.bg/hover/pressed/primary 는 내장 베이스 토큰) }
    (Key: 'button.fg'; Fallback: 'control.text'; Desc: @SThemeTokenButtonFg),
    (Key: 'button.border'; Fallback: 'border'; Desc: @SThemeTokenButtonBorder),
    (Key: 'button.disabled.bg'; Fallback: 'bg.disabled'; Desc: @SThemeTokenButtonDisabledBg),
    (Key: 'button.disabled.fg'; Fallback: 'text.disabled'; Desc: @SThemeTokenButtonDisabledFg),
    { 포커스 }
    (Key: 'focus'; Fallback: 'border.focus'; Desc: @SThemeTokenFocus),
    { 필수 입력 강조 }
    (Key: 'required.mark'; Fallback: 'status.danger'; Desc: @SThemeTokenRequiredMark),
    (Key: 'required.border'; Fallback: 'status.danger'; Desc: @SThemeTokenRequiredBorder),
    { 상태바 }
    (Key: 'statusbar.bg'; Fallback: 'bg.secondary'; Desc: @SThemeTokenStatusbarBg),
    (Key: 'statusbar.fg'; Fallback: 'text'; Desc: @SThemeTokenStatusbarFg),
    (Key: 'statusbar.fg.dim'; Fallback: 'text.secondary'; Desc: @SThemeTokenStatusbarFgDim),
    (Key: 'statusbar.border'; Fallback: 'border'; Desc: @SThemeTokenStatusbarBorder),
    { 툴팁 }
    (Key: 'tooltip.bg'; Fallback: 'bg.card'; Desc: @SThemeTokenTooltipBg),
    (Key: 'tooltip.fg'; Fallback: 'text'; Desc: @SThemeTokenTooltipFg),
    (Key: 'tooltip.border'; Fallback: 'border.strong'; Desc: @SThemeTokenTooltipBorder),
    { 오브젝트 인스펙터 (TObjectInspector — 폴백은 컨트롤의 ThemeColorOr 기본값과 동일하다) }
    (Key: 'inspector.bg'; Fallback: 'bg'; Desc: @SThemeTokenInspectorBg),
    (Key: 'inspector.splitter'; Fallback: 'border'; Desc: @SThemeTokenInspectorSplitter),
    (Key: 'inspector.grid'; Fallback: 'border.subtle'; Desc: @SThemeTokenInspectorGrid),
    (Key: 'inspector.gutter'; Fallback: 'bg.secondary'; Desc: @SThemeTokenInspectorGutter),
    (Key: 'inspector.gutter.edge'; Fallback: 'border'; Desc: @SThemeTokenInspectorGutterEdge),
    (Key: 'inspector.header.bg'; Fallback: 'bg.secondary'; Desc: @SThemeTokenInspectorHeaderBg),
    (Key: 'inspector.header.fg'; Fallback: 'text.secondary'; Desc: @SThemeTokenInspectorHeaderFg),
    (Key: 'inspector.header.line'; Fallback: 'border'; Desc: @SThemeTokenGridHeaderLine),
    (Key: 'inspector.category'; Fallback: 'bg.tertiary'; Desc: @SThemeTokenInspectorCategory),
    (Key: 'inspector.selected'; Fallback: 'accent'; Desc: @SThemeTokenInspectorSelected),
    (Key: 'inspector.hot'; Fallback: 'border'; Desc: @SThemeTokenInspectorHot),
    (Key: 'inspector.name'; Fallback: 'text'; Desc: @SThemeTokenInspectorName),
    (Key: 'inspector.readonly'; Fallback: 'text.disabled'; Desc: @SThemeTokenInspectorReadonly),
    (Key: 'inspector.subprop'; Fallback: 'text.link'; Desc: @SThemeTokenInspectorSubprop),
    (Key: 'inspector.value'; Fallback: 'text'; Desc: @SThemeTokenInspectorValue),
    (Key: 'inspector.value.nondefault'; Fallback: 'text'; Desc: @SThemeTokenInspectorValueNondefault),
    (Key: 'inspector.chip.border'; Fallback: 'border.strong'; Desc: @SThemeTokenInspectorChipBorder),
    (Key: 'inspector.tab.active'; Fallback: 'bg'; Desc: @SThemeTokenInspectorTabActive),
    (Key: 'inspector.tab.inactive'; Fallback: 'tab.bar'; Desc: @SThemeTokenInspectorTabInactive),
    (Key: 'inspector.tab.fg'; Fallback: 'text'; Desc: @SThemeTokenInspectorTabFg),
    (Key: 'inspector.tab.border'; Fallback: 'border'; Desc: @SThemeTokenTabBorder),

    { 차트 (TCPChart 의 TCPLayout 색 매핑).
      주의: 데이터 계열 색(colorway)은 여기 없다 — 계열 구분은 테마가 아니라 데이터 표현의
      일부이고, 팔레트는 COLORWAY / Layout.Colorway 가 소유한다. 테마가 바꾸는 것은
      차트를 '감싸는' 색(배경·축·격자·라벨)뿐이다. }
    (Key: 'chart.paper.bg'; Fallback: 'panel.bg'; Desc: @SThemeTokenChartPaperBg),
    (Key: 'chart.plot.bg'; Fallback: 'chart.paper.bg'; Desc: @SThemeTokenChartPlotBg),
    (Key: 'chart.axis'; Fallback: 'border.strong'; Desc: @SThemeTokenChartAxis),
    (Key: 'chart.grid'; Fallback: 'border.subtle'; Desc: @SThemeTokenChartGrid),
    (Key: 'chart.label'; Fallback: 'text.secondary'; Desc: @SThemeTokenChartLabel),
    (Key: 'chart.title'; Fallback: 'text'; Desc: @SThemeTokenChartTitle),
    (Key: 'chart.subtitle'; Fallback: 'text.secondary'; Desc: @SThemeTokenChartSubtitle),
    (Key: 'chart.border'; Fallback: 'border'; Desc: @SThemeTokenChartBorder),
    (Key: 'chart.legend.fg'; Fallback: 'text'; Desc: @SThemeTokenChartLegendFg),
    (Key: 'chart.legend.border'; Fallback: 'border.subtle'; Desc: @SThemeTokenChartLegendBorder),

    { 콘텐츠 패널 (TContentPanel) }
    (Key: 'content.bg'; Fallback: 'panel.bg'; Desc: @SThemeTokenContentBg),
    (Key: 'content.title.bg'; Fallback: 'content.bg'; Desc: @SThemeTokenContentTitleBg),
    (Key: 'content.title.fg'; Fallback: 'text'; Desc: @SThemeTokenContentTitleFg),
    (Key: 'content.desc.fg'; Fallback: 'text.secondary'; Desc: @SThemeTokenContentDescFg),
    (Key: 'content.divider'; Fallback: 'border.subtle'; Desc: @SThemeTokenContentDivider),

    { 펼치기/접기 토글 (DrawExpandToggle — 원형 chevron 공유 헬퍼) }
    (Key: 'toggle.fg'; Fallback: 'text.secondary'; Desc: @SThemeTokenToggleFg),
    (Key: 'toggle.border'; Fallback: 'border.subtle'; Desc: @SThemeTokenToggleBorder),
    (Key: 'toggle.hover.bg'; Fallback: 'bg.tertiary'; Desc: @SThemeTokenToggleHoverBg),

    { 분할 패널 (TSplitPanel — 헤더/푸터 스트립 + 루트 2분할) }
    (Key: 'splitpanel.header.bg'; Fallback: 'bg.secondary'; Desc: @SThemeTokenSplitpanelHeaderBg),
    (Key: 'splitpanel.header.fg'; Fallback: 'text'; Desc: @SThemeTokenSplitpanelHeaderFg),
    (Key: 'splitpanel.footer.bg'; Fallback: 'bg.secondary'; Desc: @SThemeTokenSplitpanelFooterBg),
    (Key: 'splitpanel.footer.fg'; Fallback: 'text.secondary'; Desc: @SThemeTokenSplitpanelFooterFg),
    (Key: 'splitpanel.divider'; Fallback: 'border'; Desc: @SThemeTokenSplitpanelDivider),
    (Key: 'splitpanel.pane.bg'; Fallback: 'bg'; Desc: @SThemeTokenSplitpanelPaneBg),

    { 비교(diff) — TDiffViewer. 폴백은 진한 상태색이라 그대로 줄 배경에 쓰지 않는다
      (호출부가 'bg' 와 섞어 옅게 만든다 — SCDiffViewer 참조). }
    (Key: 'diff.added.line'; Fallback: 'status.success'; Desc: @SThemeTokenDiffAddedLine),
    (Key: 'diff.added.text'; Fallback: 'status.success'; Desc: @SThemeTokenDiffAddedText),
    (Key: 'diff.changed'; Fallback: 'status.warning'; Desc: @SThemeTokenDiffChanged),
    (Key: 'diff.hatch'; Fallback: 'border'; Desc: @SThemeTokenDiffHatch),
    { 이동한 줄 — 추가(녹)·삭제(적)·수정(황)과 겹치지 않고 선택(청)과도 갈리는 보라. 밝음·어둠 내장 테이블 모두에 있는 토큰이다. }
    (Key: 'diff.moved'; Fallback: 'syntax.keyword'; Desc: @SThemeTokenDiffMoved),
    (Key: 'diff.removed.line'; Fallback: 'status.danger'; Desc: @SThemeTokenDiffRemovedLine),
    (Key: 'diff.removed.text'; Fallback: 'status.danger'; Desc: @SThemeTokenDiffRemovedText)
  );

/// <summary>
///   내장 기본 테마 테이블에서 색상을 조회합니다.
/// </summary>
/// <param name="AKey">
///   색상 토큰 키
/// </param>
/// <param name="AIsDark">
///   True 면 Dark, False 면 Light 테이블 조회
/// </param>
/// <param name="AColor">
///   발견 시 색상 반환
/// </param>
/// <returns>
///   키가 내장 테이블에 있으면 True
/// </returns>
function BuiltinColorLookup(const AKey: string; AIsDark: Boolean;
  out AColor: TColor): Boolean;
begin
  if AIsDark then
  begin
    for var LDef in CBuiltinDark do
      if LDef.Key = AKey then
      begin
        AColor := WebHexToTColor(LDef.Hex);
        Exit(True);
      end;
  end
  else
  begin
    for var LDef in CBuiltinLight do
      if LDef.Key = AKey then
      begin
        AColor := WebHexToTColor(LDef.Hex);
        Exit(True);
      end;
  end;

  Result := False;
end;

/// <summary>
///   규칙 기반 폴백 체인 — 카탈로그 미등록 스코프 토큰에 적용.
///   원본 키부터 prefix 세그먼트를 오른쪽부터 제거하며 베이스 토큰으로 수렴.
///   예: 'grid.header.bg' -> ['grid.header.bg', 'grid.bg', 'bg'].
///   단일 세그먼트(기존 베이스 토큰)는 1-step 체인 -> 기존 동작 불변.
/// </summary>
function BuildRuleChain(const AKey: string): TArray<string>;
var
  LSegs: TArray<string>;
  LChain: TList<string>;
begin
  LSegs := AKey.Split(['.']);
  if Length(LSegs) <= 1 then
  begin
    Result := [AKey];
    Exit;
  end;

  LChain := TList<string>.Create;
  try
    var LProp := LSegs[High(LSegs)];

    { property -> 베이스 색상 토큰 매핑. fg 는 베이스 토큰 'text' 로,
      bg/border/accent 는 동명 베이스 토큰이 존재하므로 그대로. }
    var LBase := LProp;
    if LProp = 'fg' then
      LBase := 'text';

    { 1) 원본 키(정확 일치) }
    LChain.Add(AKey);

    { 2) prefix 세그먼트를 오른쪽부터 제거 — 'grid.header.bg' -> 'grid.bg' }
    for var K := High(LSegs) - 1 downto 1 do
    begin
      var LCand := LSegs[0];
      for var J := 1 to K - 1 do
        LCand := LCand + '.' + LSegs[J];
      LChain.Add(LCand + '.' + LProp);
    end;

    { 3) 말단 베이스 토큰 — 내장 기본 테마가 항상 보장 }
    LChain.Add(LBase);

    Result := LChain.ToArray;
  finally
    LChain.Free;
  end;
end;

/// <summary>
///   키가 내장 베이스 토큰(41) 인지 판정합니다.
/// </summary>
function IsBaseToken(const AKey: string): Boolean;
var
  LDummy: TColor;
begin
  Result := BuiltinColorLookup(AKey, True, LDummy);
end;

/// <summary>
///   스코프 토큰 카탈로그에서 폴백 부모를 조회합니다.
/// </summary>
function CatalogFallback(const AKey: string; out AFallback: string): Boolean;
begin
  for var LEntry in CScopedTokens do
    if LEntry.Key = AKey then
    begin
      AFallback := LEntry.Fallback;
      Exit(True);
    end;

  Result := False;
end;

/// <summary>
///   토큰의 폴백 체인을 생성합니다.
///   카탈로그에 등록된 토큰은 Fallback 포인터를 따라가고(사이클/깊이 가드),
///   미등록 토큰은 규칙 기반 체인(BuildRuleChain)으로 해석합니다.
/// </summary>
function BuildFallbackChain(const AKey: string): TArray<string>;
var
  LChain: TList<string>;
  LCur: string;
  LFallback: string;
  LDepth: Integer;
begin
  LChain := TList<string>.Create;
  try
    LChain.Add(AKey);
    LCur := AKey;
    LDepth := 0;

    { 카탈로그 폴백 포인터를 따라간다. }
    while CatalogFallback(LCur, LFallback) and (LDepth < 16) do
    begin
      if LChain.IndexOf(LFallback) >= 0 then
        Break;

      LChain.Add(LFallback);
      LCur := LFallback;
      Inc(LDepth);
    end;

    { 카탈로그 체인이 베이스 토큰에서 끝나지 않으면(미등록 스코프 토큰 등)
      규칙 기반 체인으로 보강. }
    if not IsBaseToken(LCur) then
    begin
      for var LRule in BuildRuleChain(LCur) do
        if LChain.IndexOf(LRule) < 0 then
          LChain.Add(LRule);
    end;

    Result := LChain.ToArray;
  finally
    LChain.Free;
  end;
end;

{ TThemeData }

constructor TThemeData.Create;
begin
  inherited;
  Colors := TDictionary<string, TColor>.Create;
  Metrics := TDictionary<string, string>.Create;
end;

destructor TThemeData.Destroy;
begin
  Colors.Free;
  Metrics.Free;
  inherited;
end;

{ TThemeManager }

class constructor TThemeManager.Create;
begin
  FInstance := TThemeManager.Create;
end;

class destructor TThemeManager.Destroy;
begin
  { finalization 단계 dangling IInterface ref 의 _Release 가 stale 객체 destroy
    → cascade exception → RTE 217. Clear 로 명시 해제 + try/except 로 swallow. }
  try
    if FInstance <> nil then
    begin
      try
        FInstance.FObservers.Clear;
      except
        { 주의: 삼키는 것이 의도다 — finalization 중이라 여기서 예외가 새면 RTE 217 로 이어진다.
          로깅도 하지 않는다: 로거 자신이 이미 정리됐을 수 있다(위 주석 참조). }
      end;

      FreeAndNil(FInstance);
    end;
  except
  end;
end;

constructor TThemeManager.Create;
begin
  inherited;
  FThemes := TObjectDictionary<string, TThemeData>.Create([doOwnsValues]);
  FVariants := TDictionary<string, TPair<string, string>>.Create;
  FObservers := TList<IThemeObserver>.Create;
  FRemovedInNotify := TDictionary<Pointer, Boolean>.Create;
  FResolvedCache := TDictionary<string, TColor>.Create;
end;

destructor TThemeManager.Destroy;
begin
  FObservers.Free;
  FRemovedInNotify.Free;
  FCurrent := nil;
  FVariants.Free;
  FThemes.Free;
  FResolvedCache.Free;
  inherited;
end;

function TThemeManager.AvailableThemes: TArray<string>;
begin
  Result := FThemes.Keys.ToArray;
  TArray.Sort<string>(Result);
end;

function TThemeManager.ResolveColor(const AKey: string): TColor;
var
  LDark: Boolean;
begin
  // 테마가 아직 없으면(InitTheme 미호출) Light 로 본다 — 델파이로 새 앱을 만들면 폼이 Light 라,
  // 아무것도 설정하지 않은 상태의 기본이 Dark 면 SC 컨트롤만 검게 떠서 화면이 깨져 보인다.
  LDark := (FCurrent <> nil) and FCurrent.IsDark;

  { 폴백 체인 — 가장 구체적인 키부터 베이스 토큰까지. 각 후보를
    로드된 테마에서 먼저, 없으면 내장 기본 테마에서 조회한다. }
  for var LCandidate in BuildFallbackChain(AKey) do
  begin
    if (FCurrent <> nil) and FCurrent.Colors.TryGetValue(LCandidate, Result) then
      Exit;

    if BuiltinColorLookup(LCandidate, LDark, Result) then
      Exit;
  end;

  { 체인 어디에도 없음 = 코드 측 오타/누락 (테마 파일 문제 아님).
    진단 로그 + 안전하게 bg 로 폴백. }
  ODS('[Vcl.Themes] Missing key: ' + AKey);
  if not BuiltinColorLookup('bg', LDark, Result) then
    Result := clFuchsia;
end;

function TThemeManager.GetColor(const AKey: string): TColor;
begin
  { 해석값 캐시 — Theme() 는 페인트마다 호출되므로 폴백 체인 walk 결과를
    캐싱한다. 테마 전환 시 NotifyChanged 가 캐시를 비운다. }
  FCacheLock.Enter;
  try
    if FResolvedCache.TryGetValue(AKey, Result) then
      Exit;

    Result := ResolveColor(AKey);
    FResolvedCache.AddOrSetValue(AKey, Result);
  finally
    FCacheLock.Leave;
  end;
end;

function TThemeManager.TryGetThemeColor(const AKey: string;
  out AColor: TColor): Boolean;
begin
  { 로드된 테마(내장 베이스 + JSON 오버레이)가 키를 명시적으로 가진 경우만 True.
    폴백 체인은 거치지 않는다 — 컨트롤의 ThemeColorOr 기본값 판정용. }
  Result := (FCurrent <> nil) and FCurrent.Colors.TryGetValue(AKey, AColor);
end;

function TThemeManager.ThemeColorOf(const AThemeName, AKey: string;
  ADefault: TColor): TColor;
var
  LData: TThemeData;
begin
  { 지정 테마를 활성화하지 않고 색을 해석한다. ResolveColor 와 동일한 폴백
    체인 로직을 쓰되 FCurrent 대신 명명된 테마를 대상으로 한다. }
  if (FThemes = nil) or not FThemes.TryGetValue(AThemeName, LData) or (LData = nil) then
  begin
    Result := ADefault;
    Exit;
  end;

  for var LCandidate in BuildFallbackChain(AKey) do
  begin
    if LData.Colors.TryGetValue(LCandidate, Result) then
      Exit;

    if BuiltinColorLookup(LCandidate, LData.IsDark, Result) then
      Exit;
  end;

  Result := ADefault;
end;

function TThemeManager.GetCurrent: TThemeData;
begin
  Result := FCurrent;
end;

function TThemeManager.GetCurrentName: string;
begin
  Result := FCurrentName;
end;

function TThemeManager.GetThemeCssJs: string;
var
  LSB: TStringBuilder;
  LKeys: TArray<string>;
begin
  if FCurrent = nil then
    Exit('');

  LSB := TStringBuilder.Create(1024);
  try
    LSB.Append('(function(){var r=document.documentElement.style;');

    LKeys := FCurrent.Colors.Keys.ToArray;
    TArray.Sort<string>(LKeys);

    for var I := 0 to High(LKeys) do
    begin
      var LCssName := '--sc-' + StringReplace(LKeys[I], '.', '-', [rfReplaceAll]);
      LSB.Append('r.setProperty(''').Append(LCssName).Append(''',''')
         .Append(TColorToWebHex(FCurrent.Colors[LKeys[I]])).Append(''');');
    end;

    LSB.Append('r.setProperty(''--sc-font'',''').Append(SLang('system.font')).Append(''');');
    LSB.Append('r.setProperty(''--sc-font-mono'',''').Append(SLang('system.font.mono')).Append(''');');
    LSB.Append('})()');
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function TThemeManager.GetThemeCssVariables: string;
var
  LSB: TStringBuilder;
  LKeys: TArray<string>;
begin
  if FCurrent = nil then
  begin
    Exit('');
  end;

  LSB := TStringBuilder.Create(1024);
  try
    LSB.Append(':root{');
    LKeys := FCurrent.Colors.Keys.ToArray;
    TArray.Sort<string>(LKeys);
    for var I := 0 to High(LKeys) do
    begin
      LSB.Append('--sc-')
         .Append(StringReplace(LKeys[I], '.', '-', [rfReplaceAll]))
         .Append(':')
         .Append(TColorToWebHex(FCurrent.Colors[LKeys[I]]))
         .Append(';');
    end;
    LSB.Append('--sc-font:''').Append(SLang('system.font')).Append(''';');
    LSB.Append('--sc-font-mono:''').Append(SLang('system.font.mono')).Append(''';');
    LSB.Append('}');

    { mkdocs Material 스타일 단축키 표시 — 모든 WebView2 페이지에서 <kbd>X</kbd> 사용 시
      자동으로 일관된 키 캡 스타일이 적용된다. }
    LSB.Append('kbd{display:inline-block;padding:1px 7px;');
    LSB.Append('font-family:var(--sc-font-mono);font-size:0.85em;line-height:1.4;');
    LSB.Append('color:var(--sc-text);background:var(--sc-bg-secondary);');
    LSB.Append('border:1px solid var(--sc-border);border-bottom-width:2px;');
    LSB.Append('border-radius:4px;box-shadow:0 1px 0 rgba(0,0,0,0.25);');
    LSB.Append('white-space:nowrap;vertical-align:middle;min-width:1em;text-align:center;}');
    LSB.Append('kbd+kbd{margin-left:2px;}');
    LSB.Append('kbd+kbd::before{content:''+'';display:inline-block;margin:0 4px 0 -2px;');
    LSB.Append('color:var(--sc-text-dim);font-family:var(--sc-font);font-weight:normal;}');

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

{ the side the application is on is Application.ColorScheme: the forms, the style sheets and SC's theme follow it }
procedure PinColorScheme(ADark: Boolean);
begin
  var Scheme := if ADark then Vcl.Styles.csDark else Vcl.Styles.csLight;
  if Vcl.Styles.ColorScheme = Scheme then
    Exit;
  if Assigned(Vcl.Base.Forms.Application) then
    Vcl.Base.Forms.Application.ColorScheme := Scheme
  else
    Vcl.Styles.SetColorScheme(Scheme);
end;

procedure TThemeManager.Initialize;
begin
  InitializeAs(TAppConfig.Default.ReadString('app.theme', 'light'));
end;

procedure TThemeManager.InitializeAs(const AName: string);
var
  LName: string;
begin
  { 내장 기본 테마(Dark/Light)를 먼저 등록 — data/themes 폴더가 없거나
    비어 있어도 항상 완전한 테마가 보장된다. 외부 JSON 은 그 위에 오버레이. }
  LoadBuiltinThemes;

  ScanDirectory(
    TPath.Combine(TAppInfo.Paths.Resources, 'themes'));

  { 기본은 Light — 델파이로 새 앱을 만들면 폼이 Light 이므로, 아무 설정도 하지 않은
    상태에서 SC 컨트롤만 검게 뜨지 않도록 한다. Dark 나 커스텀 테마는 설정 또는
    SetTheme/UseTheme 로 명시 선택한다. }
  LName := AName;

  { 'dark'/'light' 는 대소문자 무관하게 내장 테마로, 그 외 이름은 등록된 테마
    (data/themes 의 JSON, 코어 팔레트 테마 등)에서 그대로 찾는다.
    종전에는 'light' 가 아닌 모든 이름을 Dark 로 뭉개서 커스텀 테마 설정이 무시됐다. }
  if SameText(LName, 'dark') then
  begin
    LName := 'Dark';
  end
  else
  if SameText(LName, 'light') then
  begin
    LName := 'Light';
  end;

  if not FThemes.ContainsKey(LName) then
  begin
    LName := 'Light';   // 설정에 적힌 테마가 없으면 Light 로 폴백
  end;

  FCurrentName := LName;
  FThemes.TryGetValue(LName, FCurrent);
end;

function TThemeManager.IsDark: Boolean;
begin
  if FCurrent <> nil then
    Result := FCurrent.IsDark
  else
    Result := False;   // 테마 미설정 = Light (ResolveColor 의 폴백과 동일 기준)
end;

procedure TThemeManager.ApplyBuiltinBase(AData: TThemeData; AIsDark: Boolean);
begin
  if AIsDark then
  begin
    for var LDef in CBuiltinDark do
      AData.Colors.AddOrSetValue(LDef.Key, WebHexToTColor(LDef.Hex));
  end
  else
  begin
    for var LDef in CBuiltinLight do
      AData.Colors.AddOrSetValue(LDef.Key, WebHexToTColor(LDef.Hex));
  end;

  for var LMet in CBuiltinMetrics do
    AData.Metrics.AddOrSetValue(LMet.Key, LMet.Value);
end;

procedure TThemeManager.LoadBuiltinThemes;

  function BuildBuiltin(const AName: string; AIsDark: Boolean): TThemeData;
  begin
    Result := TThemeData.Create;
    Result.Name := AName;
    Result.IsDark := AIsDark;
    ApplyBuiltinBase(Result, AIsDark);
  end;

begin
  { 내장은 Dark/Light 둘뿐이다. 외부 JSON 이 같은 이름으로 로드되면
    완전한(내장 베이스 + 파일 오버레이) 테마로 교체된다. 다른 테마·변형은 앱이 JSON 이나
    RegisterThemeVariant 로 더한다. }
  FThemes.AddOrSetValue('Dark', BuildBuiltin('Dark', True));
  FThemes.AddOrSetValue('Light', BuildBuiltin('Light', False));
end;

procedure TThemeManager.LoadThemeFromFile(const APath: string);
var
  LSL: TStringList;
  LData: TThemeData;
  LIsCurrent: Boolean;
begin
  if not TFile.Exists(APath) then
    Exit;

  LSL := TStringList.Create;
  try
    LSL.LoadFromFile(APath, TEncoding.UTF8);

    LData := TThemeData.Create;
    try
      { 새 TThemeData 를 로컬에 완전히 빌드한 뒤에야 FThemes/FCurrent 를 갱신한다.
        파싱이 실패하면 기존 테마(FCurrent)는 그대로 유지된다. }
      ParseThemeJson(LSL.Text, LData);
    except
      LData.Free;
      raise;
    end;

    { 현재 테마를 재로드하는 경우인지 미리 판정. AddOrSetValue 는 doOwnsValues
      때문에 기존 객체를 해제하므로, FCurrent 가 그 사이 stale 포인터/nil 을
      가리키지 않도록 갱신 후 단일 문장으로 재할당한다.
      재할당 대상: 이름이 현재 테마와 같고, 기존에 FCurrent 가 그 테마를
      가리켰거나 아직 nil(최초 로드) 인 경우. }
    LIsCurrent := (FCurrentName = LData.Name) and
      ((FCurrent = nil) or
       (FThemes.ContainsKey(LData.Name) and (FCurrent = FThemes[LData.Name])));
    FThemes.AddOrSetValue(LData.Name, LData);

    { 이 파일이 어떤 변형의 베이스일 수 있다 — 변형을 새 색으로 다시 만든다. }
    RebuildVariants;

    if LIsCurrent then
    begin
      FCurrent := LData;

      { 주의: 캐시를 직접 비우지 않고 NotifyChanged 를 부른다. 여기서 현재 팔레트가
        통째로 바뀌는데, 직접 비우면 (a) 옵저버가 ThemeChanged 를 못 받고
        (b) 팔레트 세대가 안 올라 Vcl.Style 의 해석 캐시가 옛 색을 계속 돌려준다.
        NotifyChanged 가 세대 증가와 캐시 비우기를 함께 한다. }
      NotifyChanged;
    end;
  finally
    LSL.Free;
  end;
end;

function TThemeManager.LoadFromFile(const APath: string): string;
begin
  Result := '';
  if not TFile.Exists(APath) then
    Exit;

  var LStream := TFileStream.Create(APath, fmOpenRead or fmShareDenyWrite);
  try
    Result := LoadFromStream(LStream);
  finally
    LStream.Free;
  end;
end;

function TThemeManager.LoadFromStream(AStream: TStream): string;
var
  LSL: TStringList;
  LData: TThemeData;
begin
  Result := '';

  LSL := TStringList.Create;
  try
    LSL.LoadFromStream(AStream, TEncoding.UTF8);
    LData := TThemeData.Create;
    try
      ParseThemeJson(LSL.Text, LData);
    except
      LData.Free;
      raise;
    end;

    Result := LData.Name;
    FThemes.AddOrSetValue(LData.Name, LData);
  finally
    LSL.Free;
  end;

  if Result <> '' then
  begin
    FCurrentName := Result;
    FCurrent := FThemes[Result];
    if FollowPlatformTheme then
      PinColorScheme(FCurrent.IsDark);
    NotifyChanged;   { 이름 동일 재로드여도 강제 반영 }
  end;
end;

function TThemeManager.MonacoName: string;
begin
  if IsDark then
    Result := 'vs-dark'
  else
    Result := 'vs';
end;

procedure TThemeManager.NotifyChanged;
var
  LFormHandles: TArray<HWND>;
begin
  { 팔레트 세대 증가 — Vcl.Style 의 해석 캐시가 이 값을 키에 넣어 무효화한다.
    ThemeGeneration() 은 이 세대를 읽기만 한다. }
  Inc(GThemeGen);

  { 테마가 바뀌었으므로 해석값 캐시를 무효화 — 옵저버가 ThemeChanged 에서
    Theme() 를 호출하기 전에 비워야 새 테마 색이 반영된다. }
  FCacheLock.Enter;
  try
    FResolvedCache.Clear;
  finally
    FCacheLock.Leave;
  end;

  { 모든 보이는 최상위 폼의 페인트 일시정지 — 옵저버가 N회 Invalidate 해도
    화면에는 단일 commit. 마지막에 RDW_UPDATENOW 로 한 번에 그림. }
  SetLength(LFormHandles, 0);
  if Application <> nil then
  begin
    for var I := 0 to Screen.WinFormCount - 1 do
    begin
      var LForm := Screen.WinForms[I];
      if (LForm <> nil) and LForm.HandleAllocated and LForm.Visible then
      begin
        LFormHandles := LFormHandles + [LForm.Handle];
        SendMessage(LForm.Handle, WM_SETREDRAW, 0, 0);
      end;
    end;
  end;

  try
    // 옵저버 통지 중 한 옵저버가 다른 옵저버를 Unregister 하면 라이브 리스트의 인덱스가 밀려
    // 중복/스킵 통지가 발생한다. 스냅샷(인터페이스라 RC로 생존)으로 순회 집합을 고정하고,
    // 매 통지 직전 여전히 등록돼 있는지 재확인해 도중 제거된 옵저버는 건너뛴다.
    { 주의: 「아직 등록돼 있는가」를 목록을 훑어 확인하면 관찰자 수의 제곱이 든다(컨트롤 5,000개 화면에서 테마를
      바꾸면 비교 2,500만 번). 도는 동안 등록을 푼 것만 따로 적어 두고 그것을 본다. }
    var LSnapshot := FObservers.ToArray;
    Inc(FNotifying);
    try
      for var LObs in LSnapshot do
      begin
        if FRemovedInNotify.ContainsKey(Pointer(LObs)) then
        begin
          Continue;
        end;

        try
          LObs.ThemeChanged;
        except
          on E: Exception do
            ODS('[Theme] Observer ERR: %s', [E.Message]);
        end;
      end;
    finally
      Dec(FNotifying);
      if FNotifying = 0 then
      begin
        FRemovedInNotify.Clear;
      end;
    end;
  finally
    for var H in LFormHandles do
    begin
      SendMessage(H, WM_SETREDRAW, 1, 0);

      { ApplyDwmTheme 의 SetWindowPos(SWP_FRAMECHANGED) 는 WM_SETREDRAW=0 동안
        억제됐다. RedrawWindow(RDW_FRAME) 만으로는 NC 영역만 무효화될 뿐
        DWM 이 DWMWA_BORDER_COLOR 로 테두리를 재합성하지 않는다 — 프레임 변경을
        재발행해야 새 테두리색이 화면에 반영된다. }
      SetWindowPos(H, 0, 0, 0, 0, 0,
        SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);

      RedrawWindow(H, nil, 0,
        RDW_INVALIDATE or RDW_ALLCHILDREN or RDW_FRAME or RDW_UPDATENOW or RDW_ERASE);
    end;
  end;
end;

function TThemeManager.ColorKeys: TArray<string>;
begin
  if FCurrent = nil then
  begin
    Exit(nil);
  end;

  Result := FCurrent.Colors.Keys.ToArray;
  TArray.Sort<string>(Result);
end;

procedure TThemeManager.SetColor(const AKey: string; AColor: TColor);
begin
  if FCurrent = nil then
  begin
    Exit;
  end;

  FCurrent.Colors.AddOrSetValue(AKey, AColor);
  NotifyChanged;   { 해석 캐시 무효화 + 옵저버 ThemeChanged + 재그리기(라이브 프리뷰) }
end;

procedure TThemeManager.SaveToFile(const APath: string);
begin
  var LStream := TFileStream.Create(APath, fmCreate);
  try
    SaveToStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TThemeManager.SaveToStream(AStream: TStream);
var
  LObj, LColors: TJsonObject;
begin
  if FCurrent = nil then
  begin
    Exit;
  end;

  LObj := TJsonObject.Create;
  try
    LObj.S['name'] := FCurrent.Name;
    if FCurrent.IsDark then
    begin
      LObj.S['type'] := 'dark';
    end
    else
    begin
      LObj.S['type'] := 'light';
    end;

    LColors := LObj.O['colors'];
    for var LKey in ColorKeys do
      LColors.S[LKey] := TColorToWebHex(FCurrent.Colors[LKey]);
    LObj.SaveToStream(AStream, False);
  finally
    LObj.Free;
  end;
end;

procedure TThemeManager.ParseThemeJson(const AJsonStr: string; AData: TThemeData);
var
  LObj, LColors: TJsonObject;
begin
  LObj := TJsonObject.Parse(AJsonStr) as TJsonObject;
  try
    AData.Name := LObj.S['name'];
    AData.IsDark := LObj.S['type'] = 'dark';

    { 내장 기본값으로 먼저 채운다 — 파일이 일부 토큰만 정의해도 완전한
      테마가 된다. 파일 값은 아래에서 오버레이(override). }
    ApplyBuiltinBase(AData, AData.IsDark);

    { core 섹션이 있으면 코어 팔레트 → 파생으로 채운다 (colors 오버레이보다 먼저). }
    if LObj.Contains('core') then
    begin
      var LCoreObj := LObj.O['core'];
      var LCore := TDictionary<string, TColor>.Create;
      try
        for var I := 0 to LCoreObj.Count - 1 do
        begin
          LCore.AddOrSetValue(LCoreObj.Names[I], WebHexToTColor(LCoreObj.S[LCoreObj.Names[I]]));
        end;

        var LDerived := DeriveFromCore(LCore, AData.IsDark);
        try
          for var LKey in LDerived.Keys do
          begin
            AData.Colors.AddOrSetValue(LKey, LDerived[LKey]);
          end;
        finally
          LDerived.Free;
        end;
      finally
        LCore.Free;
      end;
    end;

    LColors := LObj.O['colors'];
    for var I := 0 to LColors.Count - 1 do
    begin
      var LKey := LColors.Names[I];
      AData.Colors.AddOrSetValue(LKey, WebHexToTColor(LColors.S[LKey]));
    end;

    { preset 섹션 — 옵셔널. 이 테마가 함께 쓸 모양 프리셋 이름(Vcl.Style 등록명). }
    if LObj.Contains('preset') then
    begin
      AData.StylePreset := LObj.S['preset'];
    end;

    { metrics 섹션 — 옵셔널. 정수/문자열 모두 string 으로 저장, 사용자 측에서 변환. }
    if LObj.Contains('metrics') then
    begin
      var LMetrics := LObj.O['metrics'];
      for var I := 0 to LMetrics.Count - 1 do
      begin
        var LKey := LMetrics.Names[I];
        AData.Metrics.AddOrSetValue(LKey, LMetrics.S[LKey]);
      end;
    end;
  finally
    LObj.Free;
  end;
end;

procedure TThemeManager.RebuildVariants;
begin
  if (FVariants = nil) or (FVariants.Count = 0) then
  begin
    Exit;
  end;

  { 스냅샷을 뜬 뒤 순회한다 — RegisterVariant 가 FVariants 를 갱신한다. }
  var LNames := FVariants.Keys.ToArray;
  for var LName in LNames do
  begin
    var LDef := FVariants[LName];
    RegisterVariant(LName, LDef.Key, LDef.Value);
  end;
end;

procedure TThemeManager.RegisterVariant(const AName, ABaseName, APresetName: string);
begin
  var LBase: TThemeData;
  if not FThemes.TryGetValue(ABaseName, LBase) then
  begin
    { System.Log 를 끌어오면 core→controls 의존이 생긴다 — 디버그 출력으로 남긴다. }
    ODS(SRes(@SThemeVariantRegisterFailedFormat, [ABaseName]));
    Exit;
  end;

  var LData := TThemeData.Create;
  LData.Name := AName;
  LData.IsDark := LBase.IsDark;
  LData.StylePreset := APresetName;

  { 색·metric 은 값 복사다 — 베이스 테마가 나중에 파일로 교체돼도 변형은 흔들리지 않는다. }
  for var LKey in LBase.Colors.Keys do
  begin
    LData.Colors.AddOrSetValue(LKey, LBase.Colors[LKey]);
  end;

  for var LKey in LBase.Metrics.Keys do
  begin
    LData.Metrics.AddOrSetValue(LKey, LBase.Metrics[LKey]);
  end;

  { 주의: 현재 보고 있는 테마를 다시 만든 경우 FCurrent 가 해제된 객체를 가리키게 된다
    (FThemes 가 doOwnsValues). 같은 문장 안에서 새 인스턴스로 옮겨 준다. }
  var LWasCurrent := (FCurrentName = AName) and (FCurrent <> nil);
  FThemes.AddOrSetValue(AName, LData);
  if LWasCurrent then
  begin
    FCurrent := LData;
  end;

  FVariants.AddOrSetValue(AName, TPair<string, string>.Create(ABaseName, APresetName));
end;

procedure TThemeManager.RegisterObserver(AObserver: IThemeObserver);
begin
  FObservers.Add(AObserver);
end;

procedure TThemeManager.ScanDirectory(const ADir: string);
begin
  if not TDirectory.Exists(ADir) then
    Exit;

  var LFiles := TDirectory.GetFiles(ADir, '*.json');
  for var I := 0 to High(LFiles) do
    LoadThemeFromFile(LFiles[I]);
end;

procedure TThemeManager.SetByName(const AName: string);
begin
  var Data: TThemeData;
  if not FThemes.TryGetValue(AName, Data) then
    Exit;
  if FollowPlatformTheme then
    PinColorScheme(Data.IsDark);
  UseTheme(AName);
  if FollowPlatformTheme then
    ApplyPlatformTheme;
end;

procedure TThemeManager.UseTheme(const AName: string);
var
  LData: TThemeData;
begin
  if FThemes.TryGetValue(AName, LData) then
  begin
    if FCurrentName <> AName then
    begin
      FCurrentName := AName;
      FCurrent := LData;

      { 테마가 지목한 모양 프리셋을 함께 적용한다 — 색과 모양이 한 벌로 움직인다.
        주의: NotifyChanged <b>앞</b>에서 바꿔야 한다. 관찰자들이 그 통지를 받아 다시 그리는데,
          그때 스타일 시트가 아직 옛 프리셋이면 한 프레임 동안 색만 바뀐 화면이 보인다. }
      if Assigned(ThemeStylePresetApplier) then
      begin
        ThemeStylePresetApplier(LData.StylePreset);
      end;

      NotifyChanged;
    end;
  end;
end;

procedure TThemeManager.SetByType(AType: TThemeType);
begin
  case AType of
    ttDark:  SetByName('Dark');
    ttLight: SetByName('Light');
  end;
end;

function TThemeManager.ThemeType: TThemeType;
begin
  if IsDark then
    Result := ttDark
  else
    Result := ttLight;
end;

procedure TThemeManager.UnregisterObserver(AObserver: IThemeObserver);
begin
  FObservers.Remove(AObserver);

  if FNotifying > 0 then
  begin
    FRemovedInNotify.AddOrSetValue(Pointer(AObserver), True);
  end;
end;

{ ---- 겹치는 테마(폼 디자이너) ---- }

type
  TScopeSaved = record
    Scope: TThemeScope;
    SquareCorners: Boolean;
    RootFontName: string;
    RootFontSize: Integer;
  end;

var
  GScope: TThemeScope;
  GScopeSaved: TArray<TScopeSaved>;

constructor TThemeScope.Create;
begin
  inherited Create;
  Colors := TDictionary<string, TColor>.Create;
  Metrics := TDictionary<string, string>.Create;
  RootFontSize := -1;
end;

destructor TThemeScope.Destroy;
begin
  if GScope = Self then
    GScope := nil;
  Colors.Free;
  Metrics.Free;
  inherited Destroy;
end;

procedure PushThemeScope(AScope: TThemeScope);
begin
  var Saved: TScopeSaved;
  Saved.Scope := GScope;
  Saved.SquareCorners := GD2DSquareCorners;
  Saved.RootFontName := SheetRootFontName;
  Saved.RootFontSize := SheetRootFontSize;
  GScopeSaved := GScopeSaved + [Saved];
  if AScope = nil then
    Exit;
  GScope := AScope;
  GD2DSquareCorners := AScope.SquareCorners;
  SheetRootFontName := AScope.RootFontName;
  SheetRootFontSize := AScope.RootFontSize;
end;

procedure PopThemeScope;
begin
  if Length(GScopeSaved) = 0 then
    Exit;
  var Saved := GScopeSaved[High(GScopeSaved)];
  SetLength(GScopeSaved, Length(GScopeSaved) - 1);
  GScope := Saved.Scope;
  GD2DSquareCorners := Saved.SquareCorners;
  SheetRootFontName := Saved.RootFontName;
  SheetRootFontSize := Saved.RootFontSize;
end;

{ ---- Public wrapper functions (하위 호환) ---- }

function Theme(const AKey: string): TColor;
begin
  if (GScope <> nil) and GScope.Colors.TryGetValue(AKey, Result) then
    Exit;
  var LManager := TThemeManager.Instance;
  if LManager = nil then
  begin
    Exit(clNone);
  end;

  Result := LManager.GetColor(AKey);
end;

function ThemedColor(AColor: TColor): TColor;
begin
  Result := case AColor of
    clBtnFace, clMenu, clMenuBar, cl3DLight: Theme('panel.bg');
    clWindow, clBtnHighlight: Theme('bg');
    clWindowText, clBtnText, clMenuText, clCaptionText: Theme('text');
    clGrayText, clInactiveCaptionText: Theme('text.disabled');
    clHighlight, clMenuHighlight: Theme('selection');
    clHighlightText: Theme('selection.text');
    clBtnShadow, clWindowFrame, clActiveBorder, clInactiveBorder: Theme('border');
    cl3DDkShadow: Theme('border.strong');
    clHotLight: Theme('text.link');
    clAppWorkSpace: Theme('bg.tertiary');
    clScrollBar: Theme('scrollbar.track');
  else
    TColor(ColorToRGB(AColor));
end;

function StyleColorOfColor(AColor: TColor): Vcl.Styles.TStyleColor;
begin
  var Rgb := Cardinal(ThemedColor(AColor));
  Result := StyleColorOf(((Rgb and $FF) shl 16) or (Rgb and $FF00) or ((Rgb shr 16) and $FF));
end;

function ThemeColorTokenNames: TArray<string>;
begin
  var LSet := TDictionary<string, Boolean>.Create;
  try
    for var LDef in CBuiltinLight do
    begin
      LSet.AddOrSetValue(LDef.Key, True);
    end;

    for var LEntry in CScopedTokens do
    begin
      LSet.AddOrSetValue(LEntry.Key, True);
    end;

    for var K in TThemeManager.Instance.ColorKeys do
    begin
      LSet.AddOrSetValue(K, True);
    end;

    Result := LSet.Keys.ToArray;
    TArray.Sort<string>(Result);
  finally
    LSet.Free;
  end;
end;

function ThemeTokenDescription(const AKey: string): string;
begin
  for var LEntry in CScopedTokens do
  begin
    if LEntry.Key = AKey then
    begin
      Exit(SRes(LEntry.Desc));
    end;
  end;

  Result := '';
end;

function ThemeTokenFallback(const AKey: string): string;
begin
  { 기본 토큰(content.title.bg 처럼 카탈로그에도 있는 것)은 제 값을 갖는다 }
  if IsBaseToken(AKey) or not CatalogFallback(AKey, Result) then
  begin
    Result := '';
  end;
end;

function ThemeColorOr(const AKey: string; ADefault: TColor): TColor;
begin
  if (GScope <> nil) and GScope.Colors.TryGetValue(AKey, Result) then
    Exit;
  if not TThemeManager.Instance.TryGetThemeColor(AKey, Result) then
    Result := ADefault;
end;

function ThemeColorOf(const AThemeName, AKey: string; ADefault: TColor): TColor;
begin
  Result := TThemeManager.Instance.ThemeColorOf(AThemeName, AKey, ADefault);
end;

// 구현은 Vcl.Color 에 있다. 부르던 코드가 깨지지 않게 여기서 다시 열어 둘 뿐이다 —
// 주의: 새 코드는 Vcl.Color 를 직접 uses 한다. 그리고 유닛 한정이 없으면 자기를 불러 스택이 터진다.
function TextColorOn(ABackground: TColor): TColor;
const
  Dark = TColor($00242424);
begin
  var Ground := TColorArgb.FromColor(ABackground);
  var OfWhite := Ground.ContrastRatio(TColorArgb.FromColor(clWhite));
  Result := if (OfWhite >= 4.5) or (OfWhite >= Ground.ContrastRatio(TColorArgb.FromColor(Dark))) then clWhite else Dark;
end;

function ReadableTextColor(AText, ABackground: TColor): TColor;
begin
  if (ABackground = clNone) or (ABackground = clDefault) then
  begin
    Exit(AText);
  end;

  Result := if TColorArgb.FromColor(AText).ContrastRatio(TColorArgb.FromColor(ABackground)) >= 3 then AText
    else TextColorOn(ABackground);
end;

function BlendColor(AFrom, ATo: TColor; AT: Single): TColor;
begin
  Result := Vcl.Color.BlendColor(AFrom, ATo, AT);
end;


function ThemeMetricStr(const AKey, ADefault: string): string;
var
  LMgr: TThemeManager;
  LData: TThemeData;
begin
  Result := ADefault;
  if (GScope <> nil) and GScope.Metrics.TryGetValue(AKey, Result) then
    Exit;
  LMgr := TThemeManager.Instance;
  if LMgr = nil then
  begin
    Exit;
  end;

  LData := LMgr.GetCurrent;
  if (LData = nil) or (LData.Metrics = nil) then
  begin
    Exit;
  end;

  if not LData.Metrics.TryGetValue(AKey, Result) then
    Result := ADefault;
end;

function ThemeMetric(const AKey: string; ADefault: Integer): Integer;
var
  LStr: string;
begin
  LStr := ThemeMetricStr(AKey, '');
  if LStr = '' then
  begin
    Exit(ADefault);
  end;

  Result := StrToIntDef(LStr, ADefault);
end;

function TDensityHelper.ToString: string;
begin
  case Self of
    cdCompact:
      begin
        Result := 'compact';
      end;

    cdNormal:
      begin
        Result := 'normal';
      end;

    cdRelaxed:
      begin
        Result := 'relaxed';
      end;
  else
    Result := 'default';
  end;
end;

class function TDensityHelper.FromString(const AStr: string): TDensity;
begin
  if SameText(AStr, 'compact') then
  begin
    Result := cdCompact;
  end
  else
  if SameText(AStr, 'normal') then
  begin
    Result := cdNormal;
  end
  else
  if SameText(AStr, 'relaxed') then
  begin
    Result := cdRelaxed;
  end
  else
  begin
    Result := cdDefault;
  end;
end;

function ControlRadius(AStyleRadius, APPI: Integer): Integer;
begin
  var LLogical := AStyleRadius;
  if LLogical < 0 then
  begin
    // 스타일 미지정 — 전역 테마 metric 을 따른다(모든 에디터 동일)
    LLogical := ThemeMetric('radius.md', 4);
  end;

  Result := MulDiv(LLogical, APPI, 96);
end;

function BeginStyledCorners(AStyleRadius: Integer): Boolean;
begin
  Result := GD2DSquareCorners;
  if AStyleRadius > 0 then
    GD2DSquareCorners := False;
end;

procedure EndStyledCorners(ASavedSquareCorners: Boolean);
begin
  GD2DSquareCorners := ASavedSquareCorners;
end;

function ControlHeightFor(AKind: TControlSize; APPI: Integer): Integer;
begin
  var LKey := 'control.height.md';
  var LDefault := 32;

  case AKind of
    csSmall:
    begin
      LKey := 'control.height.sm';
      LDefault := 24;
    end;

    csLarge:
    begin
      LKey := 'control.height.lg';
      LDefault := 40;
    end;
  end;

  Result := MulDiv(ThemeMetric(LKey, LDefault), APPI, 96);
end;

function HitMin(APPI: Integer): Integer;
begin
  Result := MulDiv(ThemeMetric('hit.min', 40), APPI, 96);
end;

function TypeScaleSize(AKind: TTypeScale; APPI: Integer): Integer;
begin
  var LKey := 'type.body';
  var LDefault := 14;

  case AKind of
    tsCaption:
    begin
      LKey := 'type.caption';
      LDefault := 12;
    end;

    tsBodyLarge:
    begin
      LKey := 'type.body.large';
      LDefault := 18;
    end;

    tsSubtitle:
    begin
      LKey := 'type.subtitle';
      LDefault := 20;
    end;

    tsTitle:
    begin
      LKey := 'type.title';
      LDefault := 28;
    end;

    tsTitleLarge:
    begin
      LKey := 'type.title.large';
      LDefault := 40;
    end;

    tsDisplay:
    begin
      LKey := 'type.display';
      LDefault := 68;
    end;
  end;

  Result := MulDiv(ThemeMetric(LKey, LDefault), APPI, 96);
end;

function MotionDuration(AKind: TMotionSpeed): Integer;
begin
  var LKey := 'motion.duration.normal';
  var LDefault := 200;

  if AKind = msFast then
  begin
    LKey := 'motion.duration.fast';
    LDefault := 160;
  end;

  Result := ThemeMetric(LKey, LDefault);
end;

function DensityToSize(ADensity: TDensity): TControlSize;
begin
  case ADensity of
    cdCompact:
    begin
      Result := csSmall;
    end;

    cdRelaxed:
    begin
      Result := csLarge;
    end;
  else
    Result := csMedium;
  end;
end;

function ResolveDensity(AControl: TControl; out AExplicit: Boolean): TDensity;
begin
  AExplicit := False;
  Result := ControlDensity;

  var LNode: TControl := AControl;
  while Assigned(LNode) do
  begin
    var LScope: IDensityScope;
    if Supports(LNode, IDensityScope, LScope) and (LScope.ScopeDensity <> cdDefault) then
    begin
      AExplicit := True;
      Result := LScope.ScopeDensity;

      Exit;
    end;

    LNode := LNode.Parent;
  end;

  { 컨트롤 체인 끝 — 폼도 스코프일 수 있다. Parent 가 nil 이 되는 지점이 폼이므로
    위 루프가 폼까지 이미 훑는다(TCustomWinForm 도 TControl 이다). 여기 오면 지정 없음. }
  if Result = cdDefault then
  begin
    Result := cdNormal;
  end;
end;

function ControlPadding(AKind: TControlSize; APPI: Integer): Integer;
begin
  var LKey := 'pad.control.md';
  var LDefault := 8;

  case AKind of
    csSmall:
    begin
      LKey := 'pad.control.sm';
      LDefault := 6;
    end;

    csLarge:
    begin
      LKey := 'pad.control.lg';
      LDefault := 12;
    end;
  end;

  Result := MulDiv(ThemeMetric(LKey, LDefault), APPI, 96);
end;

function ThemeColors: TThemeColors;
begin
  Result.BG          := Theme('bg');
  Result.CaptionBG   := Theme('caption.bg');
  Result.TabBar      := Theme('tab.bar');
  Result.TabActive   := Theme('tab.active');
  Result.Nav         := Theme('bg.secondary');
  Result.Border      := Theme('border');
  Result.DialogBorder := Theme('border.strong');
  Result.Text        := Theme('text');
  Result.TextDim     := Theme('text.secondary');
  Result.Accent      := Theme('accent');
  Result.Control     := Theme('control.bg');
  Result.ControlText := Theme('control.text');
  Result.ButtonFace  := Theme('button.bg');
end;

function ThemeName: string;
begin
  Result := TThemeManager.Instance.GetCurrentName;
end;

function IsDarkTheme: Boolean;
begin
  Result := TThemeManager.Instance.IsDark;
end;

function ThemeType: TThemeType;
begin
  Result := TThemeManager.Instance.ThemeType;
end;

function MonacoThemeName: string;
begin
  Result := TThemeManager.Instance.MonacoName;
end;

function AvailableThemes: TArray<string>;
begin
  Result := TThemeManager.Instance.AvailableThemes;
end;

procedure SetThemeByName(const AName: string);
begin
  TThemeManager.Instance.SetByName(AName);
end;

procedure SetTheme(AType: TThemeType);
begin
  TThemeManager.Instance.SetByType(AType);
end;

procedure InitTheme;
begin
  TThemeManager.Instance.Initialize;

  { saved by the user's choice: it holds, as SetTheme does }
  if FollowPlatformTheme and (TAppConfig.Default.ReadString('app.theme', '') <> '') then
  begin
    GLastApplied := '';
    PinColorScheme(TThemeManager.Instance.IsDark);
    ApplyPlatformTheme;
  end;
end;

procedure ScanThemeDirectory(const ADir: string);
begin
  TThemeManager.Instance.ScanDirectory(ADir);
end;

procedure RegisterThemeVariant(const AName, ABaseName, APresetName: string);
begin
  TThemeManager.Instance.RegisterVariant(AName, ABaseName, APresetName);
end;

{ 주의: 아래 넷은 관리자가 없으면 조용히 물러난다. Application.Run 을 타지 않는 프로세스(폼을 띄우는 DLL·도구·
  테스트 러너)에서는 폼이 Vcl.WinForms 의 finalization 에서 해제되는데, 그것은 이 유닛의 정리보다 <b>뒤</b>다.
  그때 파괴되는 컨트롤이 관찰자 등록을 풀려다 nil 을 따라가면 종료 중에 AV 가 난다. }
procedure RegisterThemeObserver(AObserver: IThemeObserver);
begin
  var LManager := TThemeManager.Instance;
  if LManager <> nil then
  begin
    LManager.RegisterObserver(AObserver);
  end;
end;

procedure UnregisterThemeObserver(AObserver: IThemeObserver);
begin
  var LManager := TThemeManager.Instance;
  if LManager <> nil then
  begin
    LManager.UnregisterObserver(AObserver);
  end;
end;

procedure NotifyThemeChanged;
begin
  var LManager := TThemeManager.Instance;
  if LManager <> nil then
  begin
    LManager.NotifyChanged;
  end;
end;

function ThemeGeneration: Integer;
begin
  Result := GThemeGen;
end;

function ThemeColorKeys: TArray<string>;
begin
  Result := TThemeManager.Instance.ColorKeys;
end;

procedure SetThemeColor(const AKey: string; AColor: TColor);
begin
  TThemeManager.Instance.SetColor(AKey, AColor);
end;

procedure SaveThemeToFile(const APath: string);
begin
  TThemeManager.Instance.SaveToFile(APath);
end;

procedure SaveThemeToStream(AStream: TStream);
begin
  TThemeManager.Instance.SaveToStream(AStream);
end;

function TColorToWebHex(AColor: TColor): string;
begin
  Result := Vcl.Color.TColorToWebHex(AColor);
end;

function WebHexToTColor(const AHex: string): TColor;
begin
  Result := Vcl.Color.WebHexToTColor(AHex);
end;

function ThemeCssJs: string;
begin
  Result := TThemeManager.Instance.GetThemeCssJs;
end;


{ ---- SCPlatformTheme ---- }


{ StyleTypeNames: generated from SC's sources (tools\screname\styletypes.py) }
{$I Vcl.StyleTypes.inc}

type
  TTokenSource = record
    Token, Variable: string;
  end;

const
  { SC token <- the platform variable that means the same }
  SharedTokens: array[0..20] of TTokenSource = (
    (Token: 'accent';         Variable: '--accent'),
    (Token: 'border.focus';   Variable: '--accent'),
    (Token: 'button.primary'; Variable: '--accent'),
    (Token: 'text';           Variable: '--text'),
    (Token: 'control.text';   Variable: '--text'),
    (Token: 'selection.text'; Variable: '--text'),
    (Token: 'text.disabled';  Variable: '--muted'),
    (Token: 'bg';             Variable: '--window'),
    (Token: 'bg.card';        Variable: '--window'),
    (Token: 'bg.input';       Variable: '--window'),
    (Token: 'tab.active';     Variable: '--window'),
    (Token: 'bg.secondary';   Variable: '--face'),
    (Token: 'panel.bg';       Variable: '--face'),
    (Token: 'caption.bg';     Variable: '--face'),
    (Token: 'tab.bar';        Variable: '--face'),
    (Token: 'border';         Variable: '--border'),
    (Token: 'control.bg';     Variable: '--control'),
    (Token: 'button.bg';      Variable: '--control'),
    (Token: 'button.hover';   Variable: '--control-hover'),
    (Token: 'tab.hover';      Variable: '--control-hover'),
    (Token: 'button.pressed'; Variable: '--control-active'));

  { SC tokens derived from the accent, as CSS }
  AccentShades: array[0..2] of TTokenSource = (
    (Token: 'accent.hover';   Variable: 'color-mix(in oklch, %s 85%%, black)'),
    (Token: 'accent.pressed'; Variable: 'color-mix(in oklch, %s 70%%, black)'),
    (Token: 'accent.subtle';  Variable: 'color-mix(in srgb, %s 22%%, %s)'));

var
  { the SC rules last given to Vcl.Style (none: Vcl.Style's sheet is left alone) }
  GLastRules: string;

{ $RRGGBB (CSS) to a VCL TColor ($00BBGGRR) }
function ToTColor(const AColor: Vcl.Styles.TStyleColor): TColor;
begin
  var Rgb := AColor.Rgb;
  Result := TColor(((Rgb and $FF) shl 16) or (Rgb and $FF00) or ((Rgb shr 16) and $FF));
end;

type
  { a color the sheets put into a theme, and what the theme had there }
  TPlatformColor = record
    ThemeName, Token: string;
    Had: Boolean;
    Own, Put: TColor;
  end;

  { the same for a metric }
  TPlatformMetric = record
    ThemeName, Key: string;
    Had: Boolean;
    Own, Put: string;
  end;

var
  GPlatformColors: TArray<TPlatformColor>;
  GPlatformMetrics: TArray<TPlatformMetric>;

{ The themes' own colors back where the sheets had put theirs: a variable the sheets no longer set leaves nothing behind.
  A color changed since (SetThemeColor) stays. }
procedure TakeBackPlatformColors(AManager: TThemeManager);
begin
  for var Entry in GPlatformColors do
  begin
    var Data: TThemeData;
    var Now_: TColor;
    if not AManager.FThemes.TryGetValue(Entry.ThemeName, Data) or not Data.Colors.TryGetValue(Entry.Token, Now_) or
      (Now_ <> Entry.Put) then
      Continue;
    if Entry.Had then
      Data.Colors.AddOrSetValue(Entry.Token, Entry.Own)
    else
      Data.Colors.Remove(Entry.Token);
  end;
  GPlatformColors := nil;
end;

{ TakeBackPlatformColors for the metrics: a --sc-radius-* the sheets no longer set gives the theme's own corners back. }
procedure TakeBackPlatformMetrics(AManager: TThemeManager);
begin
  for var Entry in GPlatformMetrics do
  begin
    var Data: TThemeData;
    var Now_: string;
    if not AManager.FThemes.TryGetValue(Entry.ThemeName, Data) or not Data.Metrics.TryGetValue(Entry.Key, Now_) or
      (Now_ <> Entry.Put) then
      Continue;
    if Entry.Had then
      Data.Metrics.AddOrSetValue(Entry.Key, Entry.Own)
    else
      Data.Metrics.Remove(Entry.Key);
  end;
  GPlatformMetrics := nil;
end;

procedure PutPlatformMetric(AData: TThemeData; const AThemeName, AKey, AValue: string);
begin
  var Entry := Default(TPlatformMetric);
  Entry.ThemeName := AThemeName;
  Entry.Key := AKey;
  Entry.Had := AData.Metrics.TryGetValue(AKey, Entry.Own);
  Entry.Put := AValue;
  GPlatformMetrics := GPlatformMetrics + [Entry];
  AData.Metrics.AddOrSetValue(AKey, AValue);
end;

procedure PutPlatformColor(AData: TThemeData; const AThemeName, AToken: string; AColor: TColor);
begin
  var Entry := Default(TPlatformColor);
  Entry.ThemeName := AThemeName;
  Entry.Token := AToken;
  Entry.Had := AData.Colors.TryGetValue(AToken, Entry.Own);
  Entry.Put := AColor;
  GPlatformColors := GPlatformColors + [Entry];
  AData.Colors.AddOrSetValue(AToken, AColor);
end;

{ the tokens' names among AVariables (--sc-<token, dots as dashes>) }
function TokensAmong(const AVariables: TArray<string>): TArray<string>;
begin
  Result := nil;
  for var Token in ThemeColorTokenNames do
  begin
    var Variable := '--sc-' + Token.Replace('.', '-');
    for var Name in AVariables do
      if Name = Variable then
      begin
        Result := Result + [Token];
        Break;
      end;
  end;
end;

procedure ApplyPlatformTheme;
begin
  if not FollowPlatformTheme then
    Exit;
  var Manager := TThemeManager.Instance;
  if Manager = nil then
    Exit;
  { an SC program calls InitTheme at start; on the platform this is that start }
  { not the saved theme: the platform's scheme replaces it below, and this runs as the unit starts - the settings made
    then would be in a folder named before the program sets Application.Title and Company }
  if Manager.GetCurrentName = '' then
    Manager.InitializeAs('light');
  var Wanted := if DarkScheme then 'Dark' else 'Light';
  { a theme of the application's own (SetThemeByName) stays while its side is the scheme's. It keeps its own colors:
    only the --sc- variables, which name SC's tokens, go over them }
  var OwnTheme := not SameText(Manager.GetCurrentName, 'Dark') and not SameText(Manager.GetCurrentName, 'Light') and
    (Manager.IsDark = DarkScheme);
  { the scheme first: then the tokens are the ones that theme has }
  if not OwnTheme and (Manager.GetCurrentName <> Wanted) then
  begin
    TakeBackPlatformColors(Manager);
    Manager.UseTheme(Wanted);
  end;
  var Values := TStringList.Create;
  try
    var Color: Vcl.Styles.TStyleColor;
    for var Source in SharedTokens do
      if not OwnTheme and TryStyleVariableColor(Source.Variable, Color) then
        Values.Values[Source.Token] := IntToStr(ToTColor(Color));
    var Accent := StyleVariable('--accent');
    var Window := StyleVariable('--window');
    if not OwnTheme and (Accent <> '') and (Window <> '') then
      for var Shade in AccentShades do
        try
          Values.Values[Shade.Token] := IntToStr(ToTColor(CssColor(Format(Shade.Variable, [Accent, Window]))));
        except
          on EConvertError do
            ;
        end;
    { the application's own: --sc-<token> }
    var Variables: TArray<string> := nil;
    for var Name in StyleVariableNames do
      if Name.StartsWith('--sc-') then
        Variables := Variables + [Name];
    for var Key in TokensAmong(Variables) do
      if TryStyleVariableColor('--sc-' + Key.Replace('.', '-'), Color) then
        Values.Values[Key] := IntToStr(ToTColor(Color));
    { the application's metrics: --sc-radius-sm|md|lg (a flat look: 0) - the corners SC's controls round }
    var Metrics := TStringList.Create;
    for var MetricKey in ['radius.sm', 'radius.md', 'radius.lg'] do
    begin
      var MetricText := Trim(StyleVariable('--sc-' + MetricKey.Replace('.', '-')));
      if MetricText.EndsWith('px') then
        MetricText := Trim(Copy(MetricText, 1, Length(MetricText) - 2));
      var MetricValue: Integer;
      if (MetricText <> '') and TryStrToInt(MetricText, MetricValue) then
        Metrics.Values[MetricKey] := IntToStr(MetricValue);
    end;
    { the application's rules for SC types }
    var Rules := ForeignStyleText('SC');
    { the application's :root font: SC controls whose Font is untouched follow it }
    var RootFamily, RootSize: string;
    AppRootFont(RootFamily, RootSize);
    SetRootFont(RootFamily, RootSize);
    Rules := Rules + '/*root-font ' + RootFamily + '|' + RootSize + '*/';
    { nothing to do when the values are what was set last }
    var Signature := Manager.GetCurrentName + '|' + Values.CommaText + '|' + Metrics.CommaText + '|' + Rules;
    if Signature = GLastApplied then
    begin
      Metrics.Free;
      Exit;
    end;
    GLastApplied := Signature;
    { into the theme's colors, then one notification: SetColor would notify
      (and repaint) once per token }
    var Current := Manager.GetCurrent;
    if Current = nil then
    begin
      Metrics.Free;
      Exit;
    end;
    TakeBackPlatformColors(Manager);
    TakeBackPlatformMetrics(Manager);
    for var Index := 0 to Values.Count - 1 do
      PutPlatformColor(Current, Manager.GetCurrentName, Values.Names[Index], TColor(StrToInt(Values.ValueFromIndex[Index])));
    for var Index := 0 to Metrics.Count - 1 do
      PutPlatformMetric(Current, Manager.GetCurrentName, Metrics.Names[Index], Metrics.ValueFromIndex[Index]);
    { a flat look (the controls' radius 0): every rounded rectangle SC draws gets square corners, also the ones
      with their own numbers }
    GD2DSquareCorners := Metrics.Values['radius.md'] = '0';
    Metrics.Free;
    if Rules <> GLastRules then
    begin
      GLastRules := Rules;
      TStyleManager.Instance.LoadFromText(Rules);
    end;
    Manager.NotifyChanged;
  finally
    Values.Free;
  end;end;


function BuildThemeScope(const ASheets: array of string): TThemeScope;
var
  Vars: TStringArray;

  function VariableOf(const AName: string): string;
  begin
    Result := '';
    for var Index := High(Vars) downto 0 do
      if Copy(Vars[Index], 1, Length(AName) + 1) = AName + '=' then
        Exit(Copy(Vars[Index], Length(AName) + 2, MaxInt));
  end;

  function TryColorOf(const AText: string; out AColor: TColor): Boolean;
  begin
    Result := False;
    if AText = '' then
      Exit;
    try
      AColor := ToTColor(CssColor(AText));
      Result := True;
    except
      on EConvertError do
        ;
    end;
  end;

begin
  Result := TThemeScope.Create;
  var Family, Size: string;
  SheetVariablesOf(ASheets, Vars, Family, Size);
  var Color: TColor;
  for var Source in SharedTokens do
    if TryColorOf(VariableOf(Source.Variable), Color) then
      Result.Colors.AddOrSetValue(Source.Token, Color);
  var Accent := VariableOf('--accent');
  var Window := VariableOf('--window');
  if (Accent <> '') and (Window <> '') then
    for var Shade in AccentShades do
      if TryColorOf(Format(Shade.Variable, [Accent, Window]), Color) then
        Result.Colors.AddOrSetValue(Shade.Token, Color);
  { the application's own: --sc-<token> }
  var Named: TArray<string> := nil;
  for var Entry in Vars do
    if Entry.StartsWith('--sc-') then
      Named := Named + [Copy(Entry, 1, Pos('=', Entry) - 1)];
  for var Key in TokensAmong(Named) do
    if TryColorOf(VariableOf('--sc-' + Key.Replace('.', '-')), Color) then
      Result.Colors.AddOrSetValue(Key, Color);
  for var MetricKey in ['radius.sm', 'radius.md', 'radius.lg'] do
  begin
    var MetricText := Trim(VariableOf('--sc-' + MetricKey.Replace('.', '-')));
    if MetricText.EndsWith('px') then
      MetricText := Trim(Copy(MetricText, 1, Length(MetricText) - 2));
    var MetricValue: Integer;
    if (MetricText <> '') and TryStrToInt(MetricText, MetricValue) then
      Result.Metrics.AddOrSetValue(MetricKey, IntToStr(MetricValue));
  end;
  var RadiusMd: string;
  Result.SquareCorners := Result.Metrics.TryGetValue('radius.md', RadiusMd) and (RadiusMd = '0');
  { the :root font, parsed as SetRootFont does; what was set is put back }
  var SavedName := SheetRootFontName;
  var SavedSize := SheetRootFontSize;
  SetRootFont(Family, Size);
  Result.RootFontName := SheetRootFontName;
  Result.RootFontSize := SheetRootFontSize;
  SheetRootFontName := SavedName;
  SheetRootFontSize := SavedSize;
end;

function ThemeColorsOf(ADark: Boolean; const ASheets: array of string): TDictionary<string, TColor>;
begin
  Result := TDictionary<string, TColor>.Create;
  var Saved := BeginSchemeView(ADark);
  try
    var Scope := BuildThemeScope(ASheets);
    try
      for var Key in ThemeColorTokenNames do
        for var Candidate in BuildFallbackChain(Key) do
        begin
          var Color: TColor;
          if Scope.Colors.TryGetValue(Candidate, Color) or BuiltinColorLookup(Candidate, ADark, Color) then
          begin
            Result.AddOrSetValue(Key, Color);
            Break;
          end;
        end;
    finally
      Scope.Free;
    end;
  finally
    EndSchemeView(Saved);
  end;
end;

var
  ThemesResStrings: array[0..130] of TResStringItem;

{ ---- StyleServices ---- }

type
  { a run of an enumeration's values: they are the states of one part, one after another from State on }
  TThemePartRow = record
    First: Integer;
    Part: Integer;
    State: Integer;
  end;

  TOpenTheme = record
    Element: TThemedElement;
    DPI: Integer;
    Handle: HTHEME;
  end;

const
  { parts and states are the ones of the Windows SDK's vsstyle.h }
  ButtonParts: array[0..6] of TThemePartRow = (
    (First: Ord(tbPushButtonNormal); Part: 1; State: 1),
    (First: Ord(tbRadioButtonUncheckedNormal); Part: 2; State: 1),
    (First: Ord(tbCheckBoxUncheckedNormal); Part: 3; State: 1),
    (First: Ord(tbGroupBoxNormal); Part: 4; State: 1),
    (First: Ord(tbUserButton); Part: 5; State: 0),
    (First: Ord(tbCommandLinkNormal); Part: 6; State: 1),
    (First: Ord(tbCommandLinkGlyphNormal); Part: 7; State: 1));
  ComboBoxParts: array[0..7] of TThemePartRow = (
    (First: Ord(tcDropDownButtonNormal); Part: 1; State: 1),
    (First: Ord(tcBackground); Part: 2; State: 0),
    (First: Ord(tcTransparentBackgroundNormal); Part: 3; State: 1),
    (First: Ord(tcBorderNormal); Part: 4; State: 1),
    (First: Ord(tcReadOnlyNormal); Part: 5; State: 1),
    (First: Ord(tcDropDownButtonRightNormal); Part: 6; State: 1),
    (First: Ord(tcDropDownButtonLeftNormal); Part: 7; State: 1),
    (First: Ord(tcCueBannerNormal); Part: 8; State: 1));
  EditParts: array[0..8] of TThemePartRow = (
    (First: Ord(teEditTextNormal); Part: 1; State: 1),
    (First: Ord(teEditCaret); Part: 2; State: 0),
    (First: Ord(teBackgroundNormal); Part: 3; State: 1),
    (First: Ord(tePassword); Part: 4; State: 0),
    (First: Ord(teBackgroundWithBorderNormal); Part: 5; State: 1),
    (First: Ord(teEditBorderNoScrollNormal); Part: 6; State: 1),
    (First: Ord(teEditBorderHScrollNormal); Part: 7; State: 1),
    (First: Ord(teEditBorderVScrollNormal); Part: 8; State: 1),
    (First: Ord(teEditBorderHVScrollNormal); Part: 9; State: 1));
  ExplorerBarParts: array[0..11] of TThemePartRow = (
    (First: Ord(tebHeaderBackgroundNormal); Part: 1; State: 1),
    (First: Ord(tebHeaderCloseNormal); Part: 2; State: 1),
    (First: Ord(tebHeaderPinNormal); Part: 3; State: 1),
    (First: Ord(tebIEBarMenuNormal); Part: 4; State: 1),
    (First: Ord(tebNormalGroupBackground); Part: 5; State: 0),
    (First: Ord(tebNormalGroupCollapseNormal); Part: 6; State: 1),
    (First: Ord(tebNormalGroupExpandNormal); Part: 7; State: 1),
    (First: Ord(tebNormalGroupHead); Part: 8; State: 0),
    (First: Ord(tebSpecialGroupBackground); Part: 9; State: 0),
    (First: Ord(tebSpecialGroupCollapseSpecial); Part: 10; State: 1),
    (First: Ord(tebSpecialGroupExpandSpecial); Part: 11; State: 1),
    (First: Ord(tebSpecialGroupHead); Part: 12; State: 0));
  HeaderParts: array[0..3] of TThemePartRow = (
    (First: Ord(thHeaderItemNormal); Part: 1; State: 1),
    (First: Ord(thHeaderItemLeftNormal); Part: 2; State: 1),
    (First: Ord(thHeaderItemRightNormal); Part: 3; State: 1),
    (First: Ord(thHeaderSortArrowSortedUp); Part: 4; State: 1));
  ListviewParts: array[0..9] of TThemePartRow = (
    (First: Ord(tlListItemNormal); Part: 1; State: 1),
    (First: Ord(tlListGroup); Part: 2; State: 0),
    (First: Ord(tlListDetail); Part: 3; State: 0),
    (First: Ord(tlListSortDetail); Part: 4; State: 0),
    (First: Ord(tlEmptyText); Part: 5; State: 0),
    (First: Ord(tlGroupHeaderOpen); Part: 6; State: 1),
    (First: Ord(tlGroupHeaderLineOpen); Part: 7; State: 1),
    (First: Ord(tlExpandButtonNormal); Part: 8; State: 1),
    (First: Ord(tlCollapseButtonNormal); Part: 9; State: 1),
    (First: Ord(tlColumnDetail); Part: 10; State: 0));
  MenuParts: array[0..20] of TThemePartRow = (
    (First: Ord(tmMenuItemNormal); Part: 1; State: 1),
    (First: Ord(tmMenuDropDown); Part: 2; State: 0),
    (First: Ord(tmMenuBarItem); Part: 3; State: 0),
    (First: Ord(tmMenuBarDropDown); Part: 4; State: 0),
    (First: Ord(tmChevron); Part: 5; State: 0),
    (First: Ord(tmSeparator); Part: 6; State: 0),
    (First: Ord(tmMenuBarBackgroundActive); Part: 7; State: 1),
    (First: Ord(tmMenuBarItemNormal); Part: 8; State: 1),
    (First: Ord(tmPopupBackground); Part: 9; State: 0),
    (First: Ord(tmPopupBorders); Part: 10; State: 0),
    (First: Ord(tmPopupCheckNormal); Part: 11; State: 1),
    (First: Ord(tmPopupBulletNormal); Part: 11; State: 3),
    (First: Ord(tmPopupCheckBackgroundDisabled); Part: 12; State: 1),
    (First: Ord(tmPopupGutter); Part: 13; State: 0),
    (First: Ord(tmPopupItemNormal); Part: 14; State: 1),
    (First: Ord(tmPopupSeparator); Part: 15; State: 0),
    (First: Ord(tmPopupSubMenuNormal); Part: 16; State: 1),
    (First: Ord(tmSystemCloseNormal); Part: 17; State: 1),
    (First: Ord(tmSystemMaximizeNormal); Part: 18; State: 1),
    (First: Ord(tmSystemMinimizeNormal); Part: 19; State: 1),
    (First: Ord(tmSystemRestoreNormal); Part: 20; State: 1));
  ProgressParts: array[0..11] of TThemePartRow = (
    (First: Ord(tpBar); Part: 1; State: 0),
    (First: Ord(tpBarVert); Part: 2; State: 0),
    (First: Ord(tpChunk); Part: 3; State: 0),
    (First: Ord(tpChunkVert); Part: 4; State: 0),
    (First: Ord(tpFill); Part: 5; State: 1),
    (First: Ord(tpFillVert); Part: 6; State: 1),
    (First: Ord(tpPulseOverlay); Part: 7; State: 0),
    (First: Ord(tpMoveOverlay); Part: 8; State: 0),
    (First: Ord(tpPulseOverlayVert); Part: 9; State: 0),
    (First: Ord(tpMoveOverlayVert); Part: 10; State: 0),
    (First: Ord(tpTransparentBarNormal); Part: 11; State: 1),
    (First: Ord(tpTransparentBarVertNormal); Part: 12; State: 1));
  RebarParts: array[0..4] of TThemePartRow = (
    (First: Ord(trGripper); Part: 1; State: 0),
    (First: Ord(trGripperVert); Part: 2; State: 0),
    (First: Ord(trBand); Part: 3; State: 0),
    (First: Ord(trChevronNormal); Part: 4; State: 1),
    (First: Ord(trChevronVertNormal); Part: 5; State: 1));
  ScrollBarParts: array[0..16] of TThemePartRow = (
    (First: Ord(tsArrowBtnUpNormal); Part: 1; State: 1),
    (First: Ord(tsArrowBtnDownNormal); Part: 1; State: 5),
    (First: Ord(tsArrowBtnLeftNormal); Part: 1; State: 9),
    (First: Ord(tsArrowBtnRightNormal); Part: 1; State: 13),
    (First: Ord(tsArrowBtnUpHover); Part: 1; State: 17),
    (First: Ord(tsArrowBtnDownHover); Part: 1; State: 18),
    (First: Ord(tsArrowBtnLeftHover); Part: 1; State: 19),
    (First: Ord(tsArrowBtnRightHover); Part: 1; State: 20),
    (First: Ord(tsThumbBtnHorzNormal); Part: 2; State: 1),
    (First: Ord(tsThumbBtnVertNormal); Part: 3; State: 1),
    (First: Ord(tsLowerTrackHorzNormal); Part: 4; State: 1),
    (First: Ord(tsUpperTrackHorzNormal); Part: 5; State: 1),
    (First: Ord(tsLowerTrackVertNormal); Part: 6; State: 1),
    (First: Ord(tsUpperTrackVertNormal); Part: 7; State: 1),
    (First: Ord(tsGripperHorzNormal); Part: 8; State: 1),
    (First: Ord(tsGripperVertNormal); Part: 9; State: 1),
    (First: Ord(tsSizeBoxRightAlign); Part: 10; State: 1));
  SpinParts: array[0..3] of TThemePartRow = (
    (First: Ord(tsUpNormal); Part: 1; State: 1),
    (First: Ord(tsDownNormal); Part: 2; State: 1),
    (First: Ord(tsUpHorzNormal); Part: 3; State: 1),
    (First: Ord(tsDownHorzNormal); Part: 4; State: 1));
  StatusParts: array[0..2] of TThemePartRow = (
    (First: Ord(tsPane); Part: 1; State: 0),
    (First: Ord(tsGripperPane); Part: 2; State: 0),
    (First: Ord(tsGripper); Part: 3; State: 0));
  TabParts: array[0..10] of TThemePartRow = (
    (First: Ord(ttTabItemNormal); Part: 1; State: 1),
    (First: Ord(ttTabItemLeftEdgeNormal); Part: 2; State: 1),
    (First: Ord(ttTabItemRightEdgeNormal); Part: 3; State: 1),
    (First: Ord(ttTabItemBothEdgeNormal); Part: 4; State: 1),
    (First: Ord(ttTopTabItemNormal); Part: 5; State: 1),
    (First: Ord(ttTopTabItemLeftEdgeNormal); Part: 6; State: 1),
    (First: Ord(ttTopTabItemRightEdgeNormal); Part: 7; State: 1),
    (First: Ord(ttTopTabItemBothEdgeNormal); Part: 8; State: 1),
    (First: Ord(ttPane); Part: 9; State: 0),
    (First: Ord(ttBody); Part: 10; State: 0),
    (First: Ord(ttAeroWizardBody); Part: 11; State: 0));
  ToolBarParts: array[0..5] of TThemePartRow = (
    (First: Ord(ttbButtonNormal); Part: 1; State: 1),
    (First: Ord(ttbDropDownButtonNormal); Part: 2; State: 1),
    (First: Ord(ttbSplitButtonNormal); Part: 3; State: 1),
    (First: Ord(ttbSplitButtonDropDownNormal); Part: 4; State: 1),
    (First: Ord(ttbSeparatorNormal); Part: 5; State: 1),
    (First: Ord(ttbSeparatorVertNormal); Part: 6; State: 1));
  ToolTipParts: array[0..4] of TThemePartRow = (
    (First: Ord(tttStandardNormal); Part: 1; State: 1),
    (First: Ord(tttStandardTitleNormal); Part: 2; State: 1),
    (First: Ord(tttBaloonNormal); Part: 3; State: 1),
    (First: Ord(tttBaloonTitleNormal); Part: 4; State: 1),
    (First: Ord(tttCloseNormal); Part: 5; State: 1));
  TrackBarParts: array[0..9] of TThemePartRow = (
    (First: Ord(ttbTrack); Part: 1; State: 1),
    (First: Ord(ttbTrackVert); Part: 2; State: 1),
    (First: Ord(ttbThumbNormal); Part: 3; State: 1),
    (First: Ord(ttbThumbBottomNormal); Part: 4; State: 1),
    (First: Ord(ttbThumbTopNormal); Part: 5; State: 1),
    (First: Ord(ttbThumbVertNormal); Part: 6; State: 1),
    (First: Ord(ttbThumbLeftNormal); Part: 7; State: 1),
    (First: Ord(ttbThumbRightNormal); Part: 8; State: 1),
    (First: Ord(ttbThumbTics); Part: 9; State: 1),
    (First: Ord(ttbThumbTicsVert); Part: 10; State: 1));
  TreeviewParts: array[0..3] of TThemePartRow = (
    (First: Ord(ttItemNormal); Part: 1; State: 1),
    (First: Ord(ttGlyphClosed); Part: 2; State: 1),
    (First: Ord(ttBranch); Part: 3; State: 0),
    (First: Ord(ttHotGlyphClosed); Part: 4; State: 1));
  WindowParts: array[0..36] of TThemePartRow = (
    (First: Ord(twCaptionActive); Part: 1; State: 1),
    (First: Ord(twSmallCaptionActive); Part: 2; State: 1),
    (First: Ord(twMinCaptionActive); Part: 3; State: 1),
    (First: Ord(twSmallMinCaptionActive); Part: 4; State: 1),
    (First: Ord(twMaxCaptionActive); Part: 5; State: 1),
    (First: Ord(twSmallMaxCaptionActive); Part: 6; State: 1),
    (First: Ord(twFrameLeftActive); Part: 7; State: 1),
    (First: Ord(twFrameRightActive); Part: 8; State: 1),
    (First: Ord(twFrameBottomActive); Part: 9; State: 1),
    (First: Ord(twSmallFrameLeftActive); Part: 10; State: 1),
    (First: Ord(twSmallFrameRightActive); Part: 11; State: 1),
    (First: Ord(twSmallFrameBottomActive); Part: 12; State: 1),
    (First: Ord(twSysButtonNormal); Part: 13; State: 1),
    (First: Ord(twMDISysButtonNormal); Part: 14; State: 1),
    (First: Ord(twMinButtonNormal); Part: 15; State: 1),
    (First: Ord(twMDIMinButtonNormal); Part: 16; State: 1),
    (First: Ord(twMaxButtonNormal); Part: 17; State: 1),
    (First: Ord(twCloseButtonNormal); Part: 18; State: 1),
    (First: Ord(twSmallCloseButtonNormal); Part: 19; State: 1),
    (First: Ord(twMDICloseButtonNormal); Part: 20; State: 1),
    (First: Ord(twRestoreButtonNormal); Part: 21; State: 1),
    (First: Ord(twMDIRestoreButtonNormal); Part: 22; State: 1),
    (First: Ord(twHelpButtonNormal); Part: 23; State: 1),
    (First: Ord(twMDIHelpButtonNormal); Part: 24; State: 1),
    (First: Ord(twHorzScrollNormal); Part: 25; State: 1),
    (First: Ord(twHorzThumbNormal); Part: 26; State: 1),
    (First: Ord(twVertScrollNormal); Part: 27; State: 1),
    (First: Ord(twVertThumbNormal); Part: 28; State: 1),
    (First: Ord(twDialog); Part: 29; State: 0),
    (First: Ord(twCaptionSizingTemplate); Part: 30; State: 0),
    (First: Ord(twSmallCaptionSizingTemplate); Part: 31; State: 0),
    (First: Ord(twFrameLeftSizingTemplate); Part: 32; State: 0),
    (First: Ord(twSmallFrameLeftSizingTemplate); Part: 33; State: 0),
    (First: Ord(twFrameRightSizingTemplate); Part: 34; State: 0),
    (First: Ord(twSmallFrameRightSizingTemplate); Part: 35; State: 0),
    (First: Ord(twFrameBottomSizingTemplate); Part: 36; State: 0),
    (First: Ord(twSmallFrameBottomSizingTemplate); Part: 37; State: 0));
  ThemeClasses: array[TThemedElement] of PWideChar = (
    'BUTTON', 'CLOCK', 'COMBOBOX', 'DATEPICKER', 'EDIT', 'EXPLORERBAR', 'FLYOUT', 'HEADER', 'LINK', 'LISTVIEW',
    'MENU', 'MENUBAND', 'MONTHCAL', 'NAVIGATION', 'PAGE', 'PROGRESS', 'REBAR', 'SCROLLBAR', 'SPIN', 'STARTPANEL',
    'STATUS', 'TAB', 'TASKBAND', 'TASKBAR', 'TASKDIALOG', 'TEXTSTYLE', 'TOOLBAR', 'TOOLTIP', 'TRACKBAR',
    'TRAYNOTIFY', 'TREEVIEW', 'WINDOW', '', '');

  { teGrid's own parts: a cell and a fixed one }
  GridCellPart = 1;
  GridFixedCellPart = 2;
  GridParts: array[0..6] of TThemePartRow = (
    (First: Ord(tgGridDontCare); Part: 0; State: 0),
    (First: Ord(tgCellNormal); Part: GridCellPart; State: 1),
    (First: Ord(tgFixedCellNormal); Part: GridFixedCellPart; State: 1),
    (First: Ord(tgGradientCellNormal); Part: GridCellPart; State: 1),
    (First: Ord(tgGradientFixedCellNormal); Part: GridFixedCellPart; State: 1),
    (First: Ord(tgClassicCellNormal); Part: GridCellPart; State: 1),
    (First: Ord(tgClassicFixedCellNormal); Part: GridFixedCellPart; State: 1));
  { tePanel's }
  PanelGroundPart = 1;
  PanelEdgePart = 2;
  PanelParts: array[0..2] of TThemePartRow = (
    (First: Ord(tpPanelDontCare); Part: 0; State: 0),
    (First: Ord(tpPanelBackground); Part: PanelGroundPart; State: 1),
    (First: Ord(tpPanelBevel); Part: PanelEdgePart; State: 1));
  { Windows has no color for each of these: chosen here, as the system draws such a thing without visual styles }
  StyleGroundColors: array[TStyleColor] of TColor = (
    clBtnShadow, clBtnFace, clBtnFace, clBtnFace, clBtnFace, clBtnFace, clWindow, clBtnFace, clBtnFace, clBtnFace,
    clWindow, clBtnFace, clWindow, clBtnFace, clWindow, clBtnFace, clBtnFace, clBtnFace, clInfoBk, clInfoBk,
    clWindow, clBtnFace, clWindow, clBtnFace, clBtnFace, clBtnFace, clBtnFace, clBtnFace, clWindow, clBtnFace);
  StyleFontColors: array[TStyleFont] of TColor = (
    clGrayText, clBtnText, clBtnText, clBtnText, clBtnText, clInactiveCaptionText, clCaptionText, clBtnText,
    clBtnText, clWindowText, clWindowText, clBtnText, clBtnText, clBtnText, clGrayText, clWindowText, clWindowText,
    clWindowText, clWindowText, clGrayText, clHighlightText, clHighlightText, clWindowText, clHighlightText,
    clGrayText, clWindowText, clWindowText, clWindowText, clHighlightText, clBtnText, clBtnText, clBtnText,
    clWindowText, clHighlightText, clGrayText, clWindowText, clGrayText, clBtnText, clBtnText, clBtnText,
    clGrayText, clHighlightText, clWindowText, clWindowText, clHighlightText, clGrayText, clHighlightText,
    clMenuText, clHighlightText, clGrayText, clBtnText, clGrayText, clHighlightText, clMenuText, clHighlightText,
    clGrayText, clWindowText, clWindowText, clWindowText, clWindowText, clInactiveCaptionText, clCaptionText,
    clGrayText, clBtnText, clGrayText, clBtnText, clBtnText, clGrayText, clBtnText, clBtnText, clGrayText,
    clWindowText, clGrayText, clBtnText, clBtnText, clBtnText, clGrayText, clHighlightText, clWindowText,
    clWindowText, clHighlightText, clGrayText, clWindowText);

  { the properties of vssym32.h: TMT_BORDERCOLOR is the first color, the rest follow as TElementColor does }
  FirstThemeColor = 3801;
  ThemeMargins: array[TElementMargin] of Integer = (3601, 3602, 3603);

type
  { ecBorderColor, ecFillColor, ecTextColor }
  TGridCellColors = array[ecBorderColor..ecTextColor] of TColor;

const
  { Delphi's documents do not say which colors its system style gives these states, and Windows has no such class: all of
    them are chosen here, as a grid without a style looks. The line around a cell stays the same when it is selected. }
  GridCellColors: array[1..5] of TGridCellColors = (
    { normal } (clBtnFace, clWindow, clWindowText),
    { selected } (clBtnFace, clHighlight, clHighlightText),
    { selected with its row: left, center, right } (clBtnFace, clHighlight, clHighlightText),
    (clBtnFace, clHighlight, clHighlightText),
    (clBtnFace, clHighlight, clHighlightText));
  GridFixedCellColors: array[1..3] of TGridCellColors = (
    { normal } (clBtnShadow, clBtnFace, clBtnText),
    { hot: brighter } (clBtnShadow, clBtnHighlight, clBtnText),
    { pressed: darker } (clBtnShadow, cl3DLight, clBtnText));

var
  SystemStyle: TCustomStyleServices;
  { old code draws bitmaps in threads too }
  OpenThemesLock: TRTLCriticalSection;
  { also the ones that did not open (Handle 0), not to ask again at every paint }
  OpenThemes: array of TOpenTheme;

function StyleServices(AControl: TControl): TCustomStyleServices;
begin
  if SystemStyle = nil then
    SystemStyle := TCustomStyleServices.Create;
  Result := SystemStyle;
end;

{ the theme changed (Vcl.Styles' listener): the next drawing opens the new one's }
procedure CloseOpenThemes;
begin
  EnterCriticalSection(OpenThemesLock);
  try
    for var Theme in OpenThemes do
      if Theme.Handle <> 0 then
        CloseThemeData(Theme.Handle);
    OpenThemes := nil;
  finally
    LeaveCriticalSection(OpenThemesLock);
  end;
end;

function PartDetails(AElement: TThemedElement; ADetail: Integer; const ARows: array of TThemePartRow): TThemedElementDetails;
begin
  Result.Element := AElement;
  Result.Part := 0;
  Result.State := 0;
  for var I := High(ARows) downto 0 do
    if ADetail >= ARows[I].First then
    begin
      Result.Part := ARows[I].Part;
      Result.State := ARows[I].State + ADetail - ARows[I].First;
      Break;
    end;
end;

{ a cell of teGrid: False for what is none (tgGridRoot) }
function FindGridCell(const ADetails: TThemedElementDetails; out AColors: TGridCellColors): Boolean;
begin
  Result := False;
  if ADetails.Element <> teGrid then
    Exit;
  if (ADetails.Part = GridCellPart) and (ADetails.State >= Low(GridCellColors)) and
    (ADetails.State <= High(GridCellColors)) then
  begin
    AColors := GridCellColors[ADetails.State];
    Result := True;
  end
  else if (ADetails.Part = GridFixedCellPart) and (ADetails.State >= Low(GridFixedCellColors)) and
    (ADetails.State <= High(GridFixedCellColors)) then
  begin
    AColors := GridFixedCellColors[ADetails.State];
    Result := True;
  end;
end;

{ the ground, and the line right of it and below: the next cells bring theirs }
function DrawGridCell(ADC: HDC; const ADetails: TThemedElementDetails; const R: TRect; AClipRect: PRect): Boolean;

  procedure Fill(const AArea: TRect; AColor: TColor);
  begin
    var Shown := AArea;
    if Assigned(AClipRect) then
      Shown.Intersect(AClipRect^);
    if Shown.IsEmpty then
      Exit;
    var Brush := CreateSolidBrush(ColorToRGB(AColor));
    Winapi.Windows.FillRect(ADC, Shown, Brush);
    DeleteObject(Brush);
  end;

begin
  var Colors: TGridCellColors;
  Result := FindGridCell(ADetails, Colors);
  if not Result then
    Exit;
  Fill(Rect(R.Left, R.Top, R.Right - 1, R.Bottom - 1), Colors[ecFillColor]);
  Fill(Rect(R.Right - 1, R.Top, R.Right, R.Bottom), Colors[ecBorderColor]);
  Fill(Rect(R.Left, R.Bottom - 1, R.Right - 1, R.Bottom), Colors[ecBorderColor]);
end;

{ a color of tePanel: False for what is none }
function FindPanelColor(const ADetails: TThemedElementDetails; AElementColor: TElementColor; out AColor: TColor): Boolean;
begin
  Result := False;
  if ADetails.Element <> tePanel then
    Exit;
  Result := True;
  if (ADetails.Part = PanelGroundPart) and (AElementColor = ecFillColor) then
    AColor := clBtnFace
  else if (ADetails.Part = PanelGroundPart) and (AElementColor = ecTextColor) then
    AColor := clBtnText
  else if (ADetails.Part = PanelEdgePart) and (AElementColor = ecEdgeHighLightColor) then
    AColor := clBtnHighlight
  else if (ADetails.Part = PanelEdgePart) and (AElementColor = ecEdgeShadowColor) then
    AColor := clBtnShadow
  else
    Result := False;
end;

function DrawPanel(ADC: HDC; const ADetails: TThemedElementDetails; const R: TRect; AClipRect: PRect): Boolean;
begin
  Result := ADetails.Part in [PanelGroundPart, PanelEdgePart];
  if not Result then
    Exit;
  var Saved := SaveDC(ADC);
  try
    if Assigned(AClipRect) then
      IntersectClipRect(ADC, AClipRect^.Left, AClipRect^.Top, AClipRect^.Right, AClipRect^.Bottom);
    var Area := R;
    if ADetails.Part = PanelGroundPart then
      Winapi.Windows.FillRect(ADC, Area, GetSysColorBrush(COLOR_BTNFACE))
    else
      Winapi.Windows.DrawEdge(ADC, Area, BDR_RAISEDINNER, BF_RECT);
  finally
    RestoreDC(ADC, Saved);
  end;
end;

{ the text of a grid's cell or a panel, which have no picture of Windows'. Of the options the color; a shadow, a border and
  a glow are the visual styles' }
function DrawOwnText(ADC: HDC; const ADetails: TThemedElementDetails; const AText: string; var R: TRect;
  AFlags: Cardinal; const AOptions: TStyleTextOptions): Boolean;
begin
  var Colors: TGridCellColors;
  Result := FindGridCell(ADetails, Colors) or FindPanelColor(ADetails, ecTextColor, Colors[ecTextColor]);
  if not Result then
    Exit;
  var Before := SetTextColor(ADC,
    ColorToRGB(if stfTextColor in AOptions.Flags then AOptions.TextColor else Colors[ecTextColor]));
  var BeforeMode := SetBkMode(ADC, TRANSPARENT);
  var Area := R;
  Winapi.Windows.DrawText(ADC, PWideChar(AText), Length(AText), Area, AFlags and not DT_MODIFYSTRING);
  SetBkMode(ADC, BeforeMode);
  SetTextColor(ADC, Before);
  if AFlags and DT_CALCRECT <> 0 then
    R := Area;
end;

function TCustomStyleServices.IsAlways: Boolean;
begin
  Result := True;
end;

function TCustomStyleServices.GetName: string;
begin
  Result := 'Windows';
end;

function TCustomStyleServices.GetEnabled: Boolean;
begin
  Result := IsThemeActive and IsAppThemed;
end;

function TCustomStyleServices.GetTheme(Element: TThemedElement): HTHEME;
begin
  Result := GetThemeForDPI(Element, 0);
end;

function TCustomStyleServices.GetThemeForDPI(Element: TThemedElement; DPI: Integer): HTHEME;
begin
  if DPI <= 0 then
    DPI := USER_DEFAULT_SCREEN_DPI;
  { a grid and a panel have no class of Windows' }
  if Element in [teGrid, tePanel] then
    Exit(0);
  EnterCriticalSection(OpenThemesLock);
  try
    for var Theme in OpenThemes do
      if (Theme.Element = Element) and (Theme.DPI = DPI) then
        Exit(Theme.Handle);
    var Added: TOpenTheme;
    Added.Element := Element;
    Added.DPI := DPI;
    Added.Handle := OpenThemeDataForDpi(0, ThemeClasses[Element], DPI);
    OpenThemes := OpenThemes + [Added];
    Result := Added.Handle;
  finally
    LeaveCriticalSection(OpenThemesLock);
  end;
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedButton): TThemedElementDetails;
begin
  Result := PartDetails(teButton, Ord(Detail), ButtonParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedComboBox): TThemedElementDetails;
begin
  Result := PartDetails(teComboBox, Ord(Detail), ComboBoxParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedEdit): TThemedElementDetails;
begin
  Result := PartDetails(teEdit, Ord(Detail), EditParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedExplorerBar): TThemedElementDetails;
begin
  Result := PartDetails(teExplorerBar, Ord(Detail), ExplorerBarParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedGrid): TThemedElementDetails;
begin
  Result := PartDetails(teGrid, Ord(Detail), GridParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedHeader): TThemedElementDetails;
begin
  Result := PartDetails(teHeader, Ord(Detail), HeaderParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedListview): TThemedElementDetails;
begin
  Result := PartDetails(teListView, Ord(Detail), ListviewParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedMenu): TThemedElementDetails;
begin
  Result := PartDetails(teMenu, Ord(Detail), MenuParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedPanel): TThemedElementDetails;
begin
  Result := PartDetails(tePanel, Ord(Detail), PanelParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedProgress): TThemedElementDetails;
begin
  Result := PartDetails(teProgress, Ord(Detail), ProgressParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedRebar): TThemedElementDetails;
begin
  Result := PartDetails(teRebar, Ord(Detail), RebarParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedScrollBar): TThemedElementDetails;
begin
  Result := PartDetails(teScrollBar, Ord(Detail), ScrollBarParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedSpin): TThemedElementDetails;
begin
  Result := PartDetails(teSpin, Ord(Detail), SpinParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedStatus): TThemedElementDetails;
begin
  Result := PartDetails(teStatus, Ord(Detail), StatusParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedTab): TThemedElementDetails;
begin
  Result := PartDetails(teTab, Ord(Detail), TabParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedToolBar): TThemedElementDetails;
begin
  Result := PartDetails(teToolBar, Ord(Detail), ToolBarParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedToolTip): TThemedElementDetails;
begin
  Result := PartDetails(teToolTip, Ord(Detail), ToolTipParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedTrackBar): TThemedElementDetails;
begin
  Result := PartDetails(teTrackBar, Ord(Detail), TrackBarParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedTreeview): TThemedElementDetails;
begin
  Result := PartDetails(teTreeview, Ord(Detail), TreeviewParts);
end;

function TCustomStyleServices.GetElementDetails(Detail: TThemedWindow): TThemedElementDetails;
begin
  Result := PartDetails(teWindow, Ord(Detail), WindowParts);
end;

function TCustomStyleServices.DrawElement(DC: HDC; const Details: TThemedElementDetails; const R: TRect; ClipRect: PRect;
  DPI: Integer): Boolean;
begin
  if Details.Element = teGrid then
    Exit(DrawGridCell(DC, Details, R, ClipRect));
  if Details.Element = tePanel then
    Exit(DrawPanel(DC, Details, R, ClipRect));
  var Handle := ThemeForDPI[Details.Element, DPI];
  Result := (Handle <> 0) and Succeeded(DrawThemeBackground(Handle, DC, Details.Part, Details.State, R, ClipRect));
end;

function TCustomStyleServices.DrawElement(DC: HDC; const Details: TThemedElementDetails; const R: TRect;
  const ClipRect: TRect; DPI: Integer): Boolean;
begin
  Result := DrawElement(DC, Details, R, PRect(@ClipRect), DPI);
end;

function TCustomStyleServices.DrawEdge(DC: HDC; const Details: TThemedElementDetails; const R: TRect;
  Edge, Flags: Cardinal; ContentRect: PRect; DPI: Integer): Boolean;
begin
  var Handle := ThemeForDPI[Details.Element, DPI];
  Result := (Handle <> 0) and Succeeded(DrawThemeEdge(Handle, DC, Details.Part, Details.State, R, DRAWEDGE_FLAGS(Edge),
    DRAW_EDGE_FLAGS(Flags), ContentRect));
end;

{ R changes only when the text is measured (DT_CALCRECT) }
function DrawPartText(AHandle: HTHEME; ADC: HDC; const ADetails: TThemedElementDetails; const AText: string;
  var R: TRect; AFlags: Cardinal; const AOptions: TStyleTextOptions): Boolean;
begin
  if ADetails.Element in [teGrid, tePanel] then
    Exit(DrawOwnText(ADC, ADetails, AText, R, AFlags, AOptions));
  if AHandle = 0 then
    Exit(False);
  var Drawn := Default(DTTOPTS);
  Drawn.dwSize := SizeOf(Drawn);
  var Given: Cardinal := 0;
  if stfTextColor in AOptions.Flags then
  begin
    Given := Given or Cardinal(DTT_TEXTCOLOR);
    Drawn.crText := ColorToRGB(AOptions.TextColor);
  end;
  if stfBorderColor in AOptions.Flags then
  begin
    Given := Given or Cardinal(DTT_BORDERCOLOR);
    Drawn.crBorder := ColorToRGB(AOptions.BorderColor);
  end;
  if stfBorderSize in AOptions.Flags then
  begin
    Given := Given or Cardinal(DTT_BORDERSIZE);
    Drawn.iBorderSize := AOptions.BorderSize;
  end;
  if stfShadowColor in AOptions.Flags then
  begin
    Given := Given or Cardinal(DTT_SHADOWCOLOR);
    Drawn.crShadow := ColorToRGB(AOptions.ShadowColor);
  end;
  if stfShadowOffset in AOptions.Flags then
  begin
    { an offset shows nothing without a kind of shadow }
    Given := Given or Cardinal(DTT_SHADOWOFFSET) or Cardinal(DTT_SHADOWTYPE);
    Drawn.ptShadowOffset := AOptions.ShadowOffset;
    Drawn.iTextShadowType := 1 { TST_SINGLE };
  end;
  if stfGlowSize in AOptions.Flags then
  begin
    Given := Given or Cardinal(DTT_GLOWSIZE);
    Drawn.iGlowSize := AOptions.GlowSize;
  end;
  var Area := R;
  if AFlags and DT_CALCRECT <> 0 then
    Given := Given or Cardinal(DTT_CALCRECT);
  Drawn.dwFlags := DTTOPTS_FLAGS(Given);
  Result := Succeeded(DrawThemeTextEx(AHandle, ADC, ADetails.Part, ADetails.State, PWideChar(AText), Length(AText),
    DRAW_TEXT_FORMAT(AFlags), Area, @Drawn));
  if Result and (AFlags and DT_CALCRECT <> 0) then
    R := Area;
end;

function TCustomStyleServices.DrawText(DC: HDC; const Details: TThemedElementDetails; const S: string; var R: TRect;
  Flags: TTextFormat; AColor: TColor; DPI: Integer): Boolean;
begin
  var Options := Default(TStyleTextOptions);
  if AColor <> clNone then
  begin
    Options.Flags := [stfTextColor];
    Options.TextColor := AColor;
  end;
  Result := DrawPartText(ThemeForDPI[Details.Element, DPI], DC, Details, S, R, TextFormatFlags(Flags), Options);
end;

function TCustomStyleServices.DrawText(DC: HDC; const Details: TThemedElementDetails; const S: string; var R: TRect;
  Flags: TTextFormat; const Options: TStyleTextOptions; DPI: Integer): Boolean;
begin
  Result := DrawPartText(ThemeForDPI[Details.Element, DPI], DC, Details, S, R, TextFormatFlags(Flags), Options);
end;

function TCustomStyleServices.DrawText(DC: HDC; const Details: TThemedElementDetails; const S: string; const R: TRect;
  Flags, Flags2: Cardinal; DPI: Integer): Boolean;
begin
  var Options := Default(TStyleTextOptions);
  if Flags2 and 1 <> 0 then
  begin
    Options.Flags := [stfTextColor];
    Options.TextColor := clGrayText;
  end;
  var Area := R;
  Result := DrawPartText(ThemeForDPI[Details.Element, DPI], DC, Details, S, Area, Flags, Options);
end;

function TCustomStyleServices.GetElementColor(const Details: TThemedElementDetails; ElementColor: TElementColor;
  out AColor: TColor): Boolean;
begin
  AColor := clNone;
  var Colors: TGridCellColors;
  if FindGridCell(Details, Colors) and (ElementColor in [ecBorderColor..ecTextColor]) then
  begin
    AColor := ColorToRGB(Colors[ElementColor]);
    Exit(True);
  end;
  if FindPanelColor(Details, ElementColor, AColor) then
  begin
    AColor := ColorToRGB(AColor);
    Exit(True);
  end;
  var Handle := Theme[Details.Element];
  var Found: COLORREF;
  Result := (Handle <> 0) and
    Succeeded(GetThemeColor(Handle, Details.Part, Details.State, FirstThemeColor + Ord(ElementColor), Found));
  if Result then
    AColor := TColor(Found);
end;

function TCustomStyleServices.GetElementSize(DC: HDC; const Details: TThemedElementDetails; ElementSize: TElementSize;
  out Size: TSize; DPI: Integer): Boolean;
begin
  Size := Default(TSize);
  var Handle := ThemeForDPI[Details.Element, DPI];
  Result := (Handle <> 0) and
    Succeeded(GetThemePartSize(Handle, DC, Details.Part, Details.State, nil, THEMESIZE(Ord(ElementSize)), Size));
end;

function TCustomStyleServices.GetElementSize(DC: HDC; const Details: TThemedElementDetails; const R: TRect;
  ElementSize: TElementSize; out Size: TSize; DPI: Integer): Boolean;
begin
  Size := Default(TSize);
  var Handle := ThemeForDPI[Details.Element, DPI];
  Result := (Handle <> 0) and
    Succeeded(GetThemePartSize(Handle, DC, Details.Part, Details.State, @R, THEMESIZE(Ord(ElementSize)), Size));
end;

function TCustomStyleServices.GetElementContentRect(DC: HDC; const Details: TThemedElementDetails;
  const BoundingRect: TRect; out AContentRect: TRect; DPI: Integer): Boolean;
begin
  AContentRect := Default(TRect);
  var Handle := ThemeForDPI[Details.Element, DPI];
  Result := (Handle <> 0) and
    Succeeded(GetThemeBackgroundContentRect(Handle, DC, Details.Part, Details.State, BoundingRect, AContentRect));
end;

function TCustomStyleServices.ContentRect(DC: HDC; const Details: TThemedElementDetails; const BoundingRect: TRect): TRect;
begin
  if not GetElementContentRect(DC, Details, BoundingRect, Result) then
    Result := BoundingRect;
end;

function TCustomStyleServices.GetElementMargins(DC: HDC; const Details: TThemedElementDetails;
  ElementMargin: TElementMargin; out Margins: Winapi.UxTheme.TMargins; DPI: Integer): Boolean;
begin
  Margins := Default(Winapi.UxTheme.TMargins);
  var Handle := ThemeForDPI[Details.Element, DPI];
  Result := (Handle <> 0) and Succeeded(GetThemeMargins(Handle, DC, Details.Part, Details.State,
    ThemeMargins[ElementMargin], nil, Margins));
end;

function TCustomStyleServices.GetElementRegion(const Details: TThemedElementDetails; const Rect: TRect;
  out Region: HRGN): Boolean;
begin
  Region := 0;
  var Handle := Theme[Details.Element];
  Result := (Handle <> 0) and
    Succeeded(GetThemeBackgroundRegion(Handle, 0, Details.Part, Details.State, Rect, Region));
end;

function TCustomStyleServices.GetTextExtent(DC: HDC; const Details: TThemedElementDetails; const AText: string;
  Flags: TTextFormat; out ExtentRect: TRect; DPI: Integer): Boolean;
begin
  ExtentRect := Default(TRect);
  if Details.Element in [teGrid, tePanel] then
    Exit(DrawOwnText(DC, Details, AText, ExtentRect, TextFormatFlags(Flags) or DT_CALCRECT,
      Default(TStyleTextOptions)));
  var Handle := ThemeForDPI[Details.Element, DPI];
  Result := (Handle <> 0) and Succeeded(GetThemeTextExtent(Handle, DC, Details.Part, Details.State, PWideChar(AText),
    Length(AText), DRAW_TEXT_FORMAT(TextFormatFlags(Flags)), nil, ExtentRect));
end;

function TCustomStyleServices.HasTransparentParts(const Details: TThemedElementDetails): Boolean;
begin
  var Handle := Theme[Details.Element];
  Result := (Handle <> 0) and IsThemeBackgroundPartiallyTransparent(Handle, Details.Part, Details.State);
end;

function TCustomStyleServices.DrawParentBackground(Window: HWND; Target: HDC; const Details: TThemedElementDetails;
  OnlyIfTransparent: Boolean; const Bounds: TRect): Boolean;
begin
  Result := DrawParentBackground(Window, Target, @Details, OnlyIfTransparent, @Bounds);
end;

function TCustomStyleServices.DrawParentBackground(Window: HWND; Target: HDC; const Details: TThemedElementDetails;
  OnlyIfTransparent: Boolean; Bounds: PRect): Boolean;
begin
  Result := DrawParentBackground(Window, Target, @Details, OnlyIfTransparent, Bounds);
end;

function TCustomStyleServices.DrawParentBackground(Window: HWND; Target: HDC; Details: PThemedElementDetails;
  OnlyIfTransparent: Boolean; Bounds: PRect): Boolean;
begin
  if OnlyIfTransparent and Assigned(Details) and not HasTransparentParts(Details^) then
    Exit(False);
  var Control := FindControl(Window);
  if Assigned(Control) and Assigned(Control.WindowControl) and (Control.WindowControl <> Control) then
  begin
    var Place := if Assigned(Bounds) then Bounds^ else Control.ClientRect;
    Exit(Control.WindowControl.PaintGroundTo(Control, Target, Place));
  end;
  Result := (Window <> 0) and Succeeded(DrawThemeParentBackground(Window, Target, Bounds));
end;

function TCustomStyleServices.GetStyleColor(Color: TStyleColor): TColor;
begin
  Result := StyleGroundColors[Color];
end;

function TCustomStyleServices.GetStyleFontColor(Font: TStyleFont): TColor;
begin
  Result := StyleFontColors[Font];
end;

function TCustomStyleServices.GetSystemColor(AColor: TColor): TColor;
begin
  Result := AColor;
end;

initialization
  ThemesResStrings[0].Res := @SThemeTokenCanvasBg; ThemesResStrings[0].Name := 'SThemeTokenCanvasBg';
  ThemesResStrings[1].Res := @SThemeTokenDiffAddedLine; ThemesResStrings[1].Name := 'SThemeTokenDiffAddedLine';
  ThemesResStrings[2].Res := @SThemeTokenDiffAddedText; ThemesResStrings[2].Name := 'SThemeTokenDiffAddedText';
  ThemesResStrings[3].Res := @SThemeTokenDiffChanged; ThemesResStrings[3].Name := 'SThemeTokenDiffChanged';
  ThemesResStrings[4].Res := @SThemeTokenDiffHatch; ThemesResStrings[4].Name := 'SThemeTokenDiffHatch';
  ThemesResStrings[5].Res := @SThemeTokenDiffMoved; ThemesResStrings[5].Name := 'SThemeTokenDiffMoved';
  ThemesResStrings[6].Res := @SThemeTokenDiffRemovedLine; ThemesResStrings[6].Name := 'SThemeTokenDiffRemovedLine';
  ThemesResStrings[7].Res := @SThemeTokenDiffRemovedText; ThemesResStrings[7].Name := 'SThemeTokenDiffRemovedText';
  ThemesResStrings[8].Res := @SThemeTokenDockCaptionBg; ThemesResStrings[8].Name := 'SThemeTokenDockCaptionBg';
  ThemesResStrings[9].Res := @SThemeTokenCaptionBgInactive; ThemesResStrings[9].Name := 'SThemeTokenCaptionBgInactive';
  ThemesResStrings[10].Res := @SThemeTokenGridBg; ThemesResStrings[10].Name := 'SThemeTokenGridBg';
  ThemesResStrings[11].Res := @SThemeTokenGridRowAltBg; ThemesResStrings[11].Name := 'SThemeTokenGridRowAltBg';
  ThemesResStrings[12].Res := @SThemeTokenGridRowHoverBg; ThemesResStrings[12].Name := 'SThemeTokenGridRowHoverBg';
  ThemesResStrings[13].Res := @SThemeTokenGridRowSelectedBg; ThemesResStrings[13].Name := 'SThemeTokenGridRowSelectedBg';
  ThemesResStrings[14].Res := @SThemeTokenGridRowSelectedFg; ThemesResStrings[14].Name := 'SThemeTokenGridRowSelectedFg';
  ThemesResStrings[15].Res := @SThemeTokenGridRowInsertedBg; ThemesResStrings[15].Name := 'SThemeTokenGridRowInsertedBg';
  ThemesResStrings[16].Res := @SThemeTokenGridCellFg; ThemesResStrings[16].Name := 'SThemeTokenGridCellFg';
  ThemesResStrings[17].Res := @SThemeTokenGridCellDeletedFg; ThemesResStrings[17].Name := 'SThemeTokenGridCellDeletedFg';
  ThemesResStrings[18].Res := @SThemeTokenGridCellModifiedBg; ThemesResStrings[18].Name := 'SThemeTokenGridCellModifiedBg';
  ThemesResStrings[19].Res := @SThemeTokenGridCellNullBg; ThemesResStrings[19].Name := 'SThemeTokenGridCellNullBg';
  ThemesResStrings[20].Res := @SThemeTokenGridCellNullFg; ThemesResStrings[20].Name := 'SThemeTokenGridCellNullFg';
  ThemesResStrings[21].Res := @SThemeTokenGridLine; ThemesResStrings[21].Name := 'SThemeTokenGridLine';
  ThemesResStrings[22].Res := @SThemeTokenGridHeaderBg; ThemesResStrings[22].Name := 'SThemeTokenGridHeaderBg';
  ThemesResStrings[23].Res := @SThemeTokenGridHeaderFg; ThemesResStrings[23].Name := 'SThemeTokenGridHeaderFg';
  ThemesResStrings[24].Res := @SThemeTokenGridHeaderLine; ThemesResStrings[24].Name := 'SThemeTokenGridHeaderLine';
  ThemesResStrings[25].Res := @SThemeTokenGridFocusBorder; ThemesResStrings[25].Name := 'SThemeTokenGridFocusBorder';
  ThemesResStrings[26].Res := @SThemeTokenGridIndicatorModified; ThemesResStrings[26].Name := 'SThemeTokenGridIndicatorModified';
  ThemesResStrings[27].Res := @SThemeTokenGridEditorBg; ThemesResStrings[27].Name := 'SThemeTokenGridEditorBg';
  ThemesResStrings[28].Res := @SThemeTokenGridEditorFg; ThemesResStrings[28].Name := 'SThemeTokenGridEditorFg';
  ThemesResStrings[29].Res := @SThemeTokenGridNavbarBg; ThemesResStrings[29].Name := 'SThemeTokenGridNavbarBg';
  ThemesResStrings[30].Res := @SThemeTokenGridNavbarBorder; ThemesResStrings[30].Name := 'SThemeTokenGridNavbarBorder';
  ThemesResStrings[31].Res := @SThemeTokenGridNavbarFg; ThemesResStrings[31].Name := 'SThemeTokenGridNavbarFg';
  ThemesResStrings[32].Res := @SThemeTokenNavBg; ThemesResStrings[32].Name := 'SThemeTokenNavBg';
  ThemesResStrings[33].Res := @SThemeTokenNavItemFg; ThemesResStrings[33].Name := 'SThemeTokenNavItemFg';
  ThemesResStrings[34].Res := @SThemeTokenNavItemHoverBg; ThemesResStrings[34].Name := 'SThemeTokenNavItemHoverBg';
  ThemesResStrings[35].Res := @SThemeTokenNavItemSelectedBg; ThemesResStrings[35].Name := 'SThemeTokenNavItemSelectedBg';
  ThemesResStrings[36].Res := @SThemeTokenNavItemSelectedFg; ThemesResStrings[36].Name := 'SThemeTokenNavItemSelectedFg';
  ThemesResStrings[37].Res := @SThemeTokenNavGroupFg; ThemesResStrings[37].Name := 'SThemeTokenNavGroupFg';
  ThemesResStrings[38].Res := @SThemeTokenNavAccent; ThemesResStrings[38].Name := 'SThemeTokenNavAccent';
  ThemesResStrings[39].Res := @SThemeTokenNavBadgeBg; ThemesResStrings[39].Name := 'SThemeTokenNavBadgeBg';
  ThemesResStrings[40].Res := @SThemeTokenNavBadgeFg; ThemesResStrings[40].Name := 'SThemeTokenNavBadgeFg';
  ThemesResStrings[41].Res := @SThemeTokenNavSearchBg; ThemesResStrings[41].Name := 'SThemeTokenNavSearchBg';
  ThemesResStrings[42].Res := @SThemeTokenNavSearchMatch; ThemesResStrings[42].Name := 'SThemeTokenNavSearchMatch';
  ThemesResStrings[43].Res := @SThemeTokenNavResizeBar; ThemesResStrings[43].Name := 'SThemeTokenNavResizeBar';
  ThemesResStrings[44].Res := @SThemeTokenTabActiveFg; ThemesResStrings[44].Name := 'SThemeTokenTabActiveFg';
  ThemesResStrings[45].Res := @SThemeTokenTabInactiveFg; ThemesResStrings[45].Name := 'SThemeTokenTabInactiveFg';
  ThemesResStrings[46].Res := @SThemeTokenTabBorder; ThemesResStrings[46].Name := 'SThemeTokenTabBorder';
  ThemesResStrings[47].Res := @SThemeTokenSplitterLine; ThemesResStrings[47].Name := 'SThemeTokenSplitterLine';
  ThemesResStrings[48].Res := @SThemeTokenSplitterHover; ThemesResStrings[48].Name := 'SThemeTokenSplitterHover';
  ThemesResStrings[49].Res := @SThemeTokenScrollbarTrack; ThemesResStrings[49].Name := 'SThemeTokenScrollbarTrack';
  ThemesResStrings[50].Res := @SThemeTokenScrollbarThumb; ThemesResStrings[50].Name := 'SThemeTokenScrollbarThumb';
  ThemesResStrings[51].Res := @SThemeTokenScrollbarThumbHover; ThemesResStrings[51].Name := 'SThemeTokenScrollbarThumbHover';
  ThemesResStrings[52].Res := @SThemeTokenScrollbarButton; ThemesResStrings[52].Name := 'SThemeTokenScrollbarButton';
  ThemesResStrings[53].Res := @SThemeTokenScrollbarThumbPressed; ThemesResStrings[53].Name := 'SThemeTokenScrollbarThumbPressed';
  ThemesResStrings[54].Res := @SThemeTokenMenuBg; ThemesResStrings[54].Name := 'SThemeTokenMenuBg';
  ThemesResStrings[55].Res := @SThemeTokenMenuItemFg; ThemesResStrings[55].Name := 'SThemeTokenMenuItemFg';
  ThemesResStrings[56].Res := @SThemeTokenMenuItemHoverBg; ThemesResStrings[56].Name := 'SThemeTokenMenuItemHoverBg';
  ThemesResStrings[57].Res := @SThemeTokenMenuItemDisabledFg; ThemesResStrings[57].Name := 'SThemeTokenMenuItemDisabledFg';
  ThemesResStrings[58].Res := @SThemeTokenMenuSeparator; ThemesResStrings[58].Name := 'SThemeTokenMenuSeparator';
  ThemesResStrings[59].Res := @SThemeTokenInputBg; ThemesResStrings[59].Name := 'SThemeTokenInputBg';
  ThemesResStrings[60].Res := @SThemeTokenInputFg; ThemesResStrings[60].Name := 'SThemeTokenInputFg';
  ThemesResStrings[61].Res := @SThemeTokenInputBorder; ThemesResStrings[61].Name := 'SThemeTokenInputBorder';
  ThemesResStrings[62].Res := @SThemeTokenInputBorderFocus; ThemesResStrings[62].Name := 'SThemeTokenInputBorderFocus';
  ThemesResStrings[63].Res := @SThemeTokenInputBorderHover; ThemesResStrings[63].Name := 'SThemeTokenInputBorderHover';
  ThemesResStrings[64].Res := @SThemeTokenInputPlaceholder; ThemesResStrings[64].Name := 'SThemeTokenInputPlaceholder';
  ThemesResStrings[65].Res := @SThemeTokenButtonFg; ThemesResStrings[65].Name := 'SThemeTokenButtonFg';
  ThemesResStrings[66].Res := @SThemeTokenButtonBorder; ThemesResStrings[66].Name := 'SThemeTokenButtonBorder';
  ThemesResStrings[67].Res := @SThemeTokenButtonDisabledBg; ThemesResStrings[67].Name := 'SThemeTokenButtonDisabledBg';
  ThemesResStrings[68].Res := @SThemeTokenButtonDisabledFg; ThemesResStrings[68].Name := 'SThemeTokenButtonDisabledFg';
  ThemesResStrings[69].Res := @SThemeTokenFocus; ThemesResStrings[69].Name := 'SThemeTokenFocus';
  ThemesResStrings[70].Res := @SThemeTokenRequiredMark; ThemesResStrings[70].Name := 'SThemeTokenRequiredMark';
  ThemesResStrings[71].Res := @SThemeTokenRequiredBorder; ThemesResStrings[71].Name := 'SThemeTokenRequiredBorder';
  ThemesResStrings[72].Res := @SThemeTokenStatusbarBg; ThemesResStrings[72].Name := 'SThemeTokenStatusbarBg';
  ThemesResStrings[73].Res := @SThemeTokenStatusbarFg; ThemesResStrings[73].Name := 'SThemeTokenStatusbarFg';
  ThemesResStrings[74].Res := @SThemeTokenStatusbarFgDim; ThemesResStrings[74].Name := 'SThemeTokenStatusbarFgDim';
  ThemesResStrings[75].Res := @SThemeTokenStatusbarBorder; ThemesResStrings[75].Name := 'SThemeTokenStatusbarBorder';
  ThemesResStrings[76].Res := @SThemeTokenTooltipBg; ThemesResStrings[76].Name := 'SThemeTokenTooltipBg';
  ThemesResStrings[77].Res := @SThemeTokenTooltipFg; ThemesResStrings[77].Name := 'SThemeTokenTooltipFg';
  ThemesResStrings[78].Res := @SThemeTokenTooltipBorder; ThemesResStrings[78].Name := 'SThemeTokenTooltipBorder';
  ThemesResStrings[79].Res := @SThemeTokenInspectorBg; ThemesResStrings[79].Name := 'SThemeTokenInspectorBg';
  ThemesResStrings[80].Res := @SThemeTokenInspectorSplitter; ThemesResStrings[80].Name := 'SThemeTokenInspectorSplitter';
  ThemesResStrings[81].Res := @SThemeTokenInspectorGrid; ThemesResStrings[81].Name := 'SThemeTokenInspectorGrid';
  ThemesResStrings[82].Res := @SThemeTokenInspectorGutter; ThemesResStrings[82].Name := 'SThemeTokenInspectorGutter';
  ThemesResStrings[83].Res := @SThemeTokenInspectorGutterEdge; ThemesResStrings[83].Name := 'SThemeTokenInspectorGutterEdge';
  ThemesResStrings[84].Res := @SThemeTokenInspectorHeaderBg; ThemesResStrings[84].Name := 'SThemeTokenInspectorHeaderBg';
  ThemesResStrings[85].Res := @SThemeTokenInspectorHeaderFg; ThemesResStrings[85].Name := 'SThemeTokenInspectorHeaderFg';
  ThemesResStrings[86].Res := @SThemeTokenInspectorCategory; ThemesResStrings[86].Name := 'SThemeTokenInspectorCategory';
  ThemesResStrings[87].Res := @SThemeTokenInspectorSelected; ThemesResStrings[87].Name := 'SThemeTokenInspectorSelected';
  ThemesResStrings[88].Res := @SThemeTokenInspectorHot; ThemesResStrings[88].Name := 'SThemeTokenInspectorHot';
  ThemesResStrings[89].Res := @SThemeTokenInspectorName; ThemesResStrings[89].Name := 'SThemeTokenInspectorName';
  ThemesResStrings[90].Res := @SThemeTokenInspectorReadonly; ThemesResStrings[90].Name := 'SThemeTokenInspectorReadonly';
  ThemesResStrings[91].Res := @SThemeTokenInspectorSubprop; ThemesResStrings[91].Name := 'SThemeTokenInspectorSubprop';
  ThemesResStrings[92].Res := @SThemeTokenInspectorValue; ThemesResStrings[92].Name := 'SThemeTokenInspectorValue';
  ThemesResStrings[93].Res := @SThemeTokenInspectorValueNondefault; ThemesResStrings[93].Name := 'SThemeTokenInspectorValueNondefault';
  ThemesResStrings[94].Res := @SThemeTokenInspectorChipBorder; ThemesResStrings[94].Name := 'SThemeTokenInspectorChipBorder';
  ThemesResStrings[95].Res := @SThemeTokenInspectorTabActive; ThemesResStrings[95].Name := 'SThemeTokenInspectorTabActive';
  ThemesResStrings[96].Res := @SThemeTokenInspectorTabInactive; ThemesResStrings[96].Name := 'SThemeTokenInspectorTabInactive';
  ThemesResStrings[97].Res := @SThemeTokenInspectorTabFg; ThemesResStrings[97].Name := 'SThemeTokenInspectorTabFg';
  ThemesResStrings[98].Res := @SThemeTokenChartPaperBg; ThemesResStrings[98].Name := 'SThemeTokenChartPaperBg';
  ThemesResStrings[99].Res := @SThemeTokenChartPlotBg; ThemesResStrings[99].Name := 'SThemeTokenChartPlotBg';
  ThemesResStrings[100].Res := @SThemeTokenChartAxis; ThemesResStrings[100].Name := 'SThemeTokenChartAxis';
  ThemesResStrings[101].Res := @SThemeTokenChartGrid; ThemesResStrings[101].Name := 'SThemeTokenChartGrid';
  ThemesResStrings[102].Res := @SThemeTokenChartLabel; ThemesResStrings[102].Name := 'SThemeTokenChartLabel';
  ThemesResStrings[103].Res := @SThemeTokenChartTitle; ThemesResStrings[103].Name := 'SThemeTokenChartTitle';
  ThemesResStrings[104].Res := @SThemeTokenChartSubtitle; ThemesResStrings[104].Name := 'SThemeTokenChartSubtitle';
  ThemesResStrings[105].Res := @SThemeTokenChartBorder; ThemesResStrings[105].Name := 'SThemeTokenChartBorder';
  ThemesResStrings[106].Res := @SThemeTokenChartLegendFg; ThemesResStrings[106].Name := 'SThemeTokenChartLegendFg';
  ThemesResStrings[107].Res := @SThemeTokenChartLegendBorder; ThemesResStrings[107].Name := 'SThemeTokenChartLegendBorder';
  ThemesResStrings[108].Res := @SThemeTokenContentBg; ThemesResStrings[108].Name := 'SThemeTokenContentBg';
  ThemesResStrings[109].Res := @SThemeTokenContentTitleBg; ThemesResStrings[109].Name := 'SThemeTokenContentTitleBg';
  ThemesResStrings[110].Res := @SThemeTokenContentTitleFg; ThemesResStrings[110].Name := 'SThemeTokenContentTitleFg';
  ThemesResStrings[111].Res := @SThemeTokenContentDescFg; ThemesResStrings[111].Name := 'SThemeTokenContentDescFg';
  ThemesResStrings[112].Res := @SThemeTokenContentDivider; ThemesResStrings[112].Name := 'SThemeTokenContentDivider';
  ThemesResStrings[113].Res := @SThemeTokenToggleFg; ThemesResStrings[113].Name := 'SThemeTokenToggleFg';
  ThemesResStrings[114].Res := @SThemeTokenToggleBorder; ThemesResStrings[114].Name := 'SThemeTokenToggleBorder';
  ThemesResStrings[115].Res := @SThemeTokenToggleHoverBg; ThemesResStrings[115].Name := 'SThemeTokenToggleHoverBg';
  ThemesResStrings[116].Res := @SThemeTokenSplitpanelHeaderBg; ThemesResStrings[116].Name := 'SThemeTokenSplitpanelHeaderBg';
  ThemesResStrings[117].Res := @SThemeTokenSplitpanelHeaderFg; ThemesResStrings[117].Name := 'SThemeTokenSplitpanelHeaderFg';
  ThemesResStrings[118].Res := @SThemeTokenSplitpanelFooterBg; ThemesResStrings[118].Name := 'SThemeTokenSplitpanelFooterBg';
  ThemesResStrings[119].Res := @SThemeTokenSplitpanelFooterFg; ThemesResStrings[119].Name := 'SThemeTokenSplitpanelFooterFg';
  ThemesResStrings[120].Res := @SThemeTokenSplitpanelDivider; ThemesResStrings[120].Name := 'SThemeTokenSplitpanelDivider';
  ThemesResStrings[121].Res := @SThemeTokenSplitpanelPaneBg; ThemesResStrings[121].Name := 'SThemeTokenSplitpanelPaneBg';
  ThemesResStrings[122].Res := @SThemeVariantRegisterFailedFormat; ThemesResStrings[122].Name := 'SThemeVariantRegisterFailedFormat';
  ThemesResStrings[123].Res := @SThemeTokenEditorBg; ThemesResStrings[123].Name := 'SThemeTokenEditorBg';
  ThemesResStrings[124].Res := @SThemeTokenEditorFg; ThemesResStrings[124].Name := 'SThemeTokenEditorFg';
  ThemesResStrings[125].Res := @SThemeTokenEditorGutterBg; ThemesResStrings[125].Name := 'SThemeTokenEditorGutterBg';
  ThemesResStrings[126].Res := @SThemeTokenEditorGutterFg; ThemesResStrings[126].Name := 'SThemeTokenEditorGutterFg';
  ThemesResStrings[127].Res := @SThemeTokenEditorLineActive; ThemesResStrings[127].Name := 'SThemeTokenEditorLineActive';
  ThemesResStrings[128].Res := @SThemeTokenEditorSelectionBg; ThemesResStrings[128].Name := 'SThemeTokenEditorSelectionBg';
  ThemesResStrings[129].Res := @SThemeTokenEditorSelectionFg; ThemesResStrings[129].Name := 'SThemeTokenEditorSelectionFg';
  ThemesResStrings[130].Res := @SThemeTokenSyntaxComment; ThemesResStrings[130].Name := 'SThemeTokenSyntaxComment';
  RegisterLangStrings('Vcl.Themes', ThemesResStrings);
  { Vcl.Themes }

  { SC types in the application's CSS are Vcl.Style's: the build check leaves them to it }
  RegisterForeignStyleTypes('SC');
  { and by name: with 'SC' dropped from most names (TBevel) a prefix no longer tells them apart }
  RegisterForeignStyleTypeNames('SC', StyleTypeNames);
  RegisterForeignStyleProperties('SC', StylePropertyNames, StyleValueReads);
  AddStyleListener(ApplyPlatformTheme);
  InitializeCriticalSection(OpenThemesLock);
  AddStyleListener(CloseOpenThemes);
  ApplyPlatformTheme;


finalization
  { Vcl.Themes }

  RemoveStyleListener(ApplyPlatformTheme);
  RemoveStyleListener(CloseOpenThemes);
  CloseOpenThemes;
  DeleteCriticalSection(OpenThemesLock);
  UnregisterLangStrings(ThemesResStrings);
  FreeAndNil(SystemStyle);

end.
