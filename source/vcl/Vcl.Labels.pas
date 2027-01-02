{ The platform's text labels: TLabel (graphic control), TLinkLabel (windowed control) and the required mark position enumeration. }
unit Vcl.Labels;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.UITypes,
  Winapi.Messages,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Blink,
  Vcl.Canvas,       { TVertAlign: Layout. Warning: replaces TTextLayout of Vcl.StdCtrls }
  Vcl.UIAProvider,
  Vcl.UITypes;
{$ENDREGION}

const
  { Margin a label uses when drawing text (96 DPI logical). Warning: drawing and auto size calculation must see the
    same value — if they diverge, an auto-size label cuts its own text with an ellipsis (…). }
  CLabelTextPad = 4;        { DrawTextRect default padding: applies on both left and right }
  CLabelMarkPad = 9;        { left margin for the top left required (*) mark }
  CLabelMarkGap = 3;        { between the text and the asterisk }
  CLabelMarkRadius = 4;     { asterisk radius }

type
  /// <summary>
  ///   D2D label (based on TCustomWinControl, no HWND).
  ///   Supports the main TLabel features: Caption, Alignment, WordWrap, AutoSize, Layout, Transparent.
  /// </summary>
  TRequiredPosition = (
    rpLeftTop,
    rpRightTop
  );

  /// <summary>Where a label stands by its <c>FocusControl</c> (<c>TCustomLabel.LabelPosition</c>); lpNone: where it
  ///   is put.</summary>
  TLabelPosition = (
    lpNone,
    lpAbove,
    lpBelow,
    lpLeft,
    lpRight
  );

  /// <summary>How to shorten when the caption exceeds the width.</summary>
  /// <remarks>
  ///   Warning: if <c>WordWrap</c> is on, wrapping wins and this setting is not used.
  ///   With auto size (<c>AutoSize</c>) the label grows to fit the text, so nothing overflows and it does not show —
  ///   visible only on labels of fixed width (<c>Align</c>, <c>Anchors</c>, set directly).
  /// </remarks>
  TLabelEllipsis = (
    /// <summary>Not shortened. Overflowing text looks cut off.</summary>
    leNone,
    /// <summary>Shortens the end with '…' (default).</summary>
    leEnd,
    /// <summary>
    ///   Shortens the middle with '…', keeping the beginning and the last segment. Used for strings where the
    ///   end matters, such as paths and URLs (<c>C:\a\b\c\note.txt</c> → <c>C:\a\…\note.txt</c>).
    /// </summary>
    lePath
  );

  /// <summary>
  ///   Common ancestor of the windowed (HWND) label family. Provides caption, alignment, auto size and the
  ///   localization key.
  /// </summary>
  /// <remarks>
  ///   Warning: a twin with almost identical content of <see cref="TCustomGraphicLabel"/> — the label family
  ///   splits into those needing a window (links: they appear in the UIA tree only by receiving <c>WM_GETOBJECT</c>)
  ///   and those that must not have one (ordinary labels: true transparency showing the parent background), and Delphi
  ///   has single inheritance, so the two branches cannot share an ancestor. For the same reason
  ///   <c>TBorderedControl</c>/<c>TBorderedGraphicControl</c> exist as a pair — this follows that precedent.
  /// </remarks>
  TCustomWindowedLabel = class(TCustomControl)
  protected
    FAlignment: TAlignment;
    FAutoSize: Boolean;
    { SetBounds is calling AdjustBounds: so AdjustBounds' SetBounds does not come back. }
    FAutoSizing: Boolean;
    FLangKey: string;

    procedure SetAlignment(AValue: TAlignment); virtual;
    procedure SetAutoSz(AValue: Boolean); virtual;
    procedure SetLangKey(const AValue: string); virtual;

    /// <summary>When the font changes, re-measures the <see cref="AutoSize"/> width.</summary>
    procedure CMFontChanged(var AMsg: TMessage); message CM_FONTCHANGED;
    /// <summary>When the caption changes, re-adjusts auto size and drawing.</summary>
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;

    procedure StyleTextChanged; override;
    /// <summary>
    ///   If <see cref="AutoSize"/> is on, resets the bounds to fit the caption size. Does nothing while the form file
    ///   is read: an <c>AutoSize = false</c> may still follow.
    /// </summary>
    /// <remarks>
    ///   Warning: measuring is done with the same engine as drawing (the shared D2D measuring canvas) —
    ///   measuring with GDI comes out narrower than the actual render and the last letters are cut off.
    /// </remarks>
    procedure AdjustBounds; virtual;
    /// <summary>
    ///   Margin that must be added to the text width in auto size (as much as the drawing side reserves).
    /// </summary>
    /// <remarks>
    ///   Warning: the padding of <c>DrawTextRect</c> applies on both left and right. Leaving it out of the width
    ///   makes an auto-size label always short by twice the padding and it gets an ellipsis (…).
    /// </remarks>
    function  AutoSizePadWidth: Integer; virtual;
    /// <summary>After the window is created, performs the auto size fitting deferred from the constructor.</summary>
    procedure CreateWnd; override;
    /// <summary>Fits the label now that its form file is read: <see cref="AdjustBounds"/> does nothing before.</summary>
    procedure Loaded; override;
  public
    /// <summary>
    ///   During design, <see cref="AutoSize"/> is applied when changing bounds too — the size the designer shows must
    ///   equal the size when the form file is read again (<c>Loaded</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: not done at run time — the existing behavior of respecting a width set by code with <c>SetBounds</c>
    ///   until the next text change is not altered. Labels with alignment (<c>Align</c>) are not touched either — they
    ///   would overwrite the size set by alignment in turn and call each other back.
    /// </remarks>
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
  protected
    /// <summary>
    ///   Whether to write <c>Caption</c> to the form file. A caption filled by <see cref="LangKey"/> is not written.
    /// </summary>
    /// <returns>True if it is to be written.</returns>
    /// <remarks>
    ///   Warning: writing a caption filled by the language key would bake the saved language's text into the
    ///   form file. On reading, the key fills it again, so discarding it loses nothing.
    /// </remarks>
    function  IsLabelCaptionStored: Boolean; virtual;
    /// <summary>
    ///   Text used for auto size calculation. By default the caption as is; a descendant whose on-screen text differs
    ///   from the caption (e.g. a label stripping the <c>'&amp;'</c> mark) overrides it.
    /// </summary>
    function  MeasureCaption: string; virtual;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>The proper place of a label is <c>Caption</c>.</summary>
    function SetDisplayText(const AValue: string): Boolean; override;

    /// <summary>
    ///   Re-reads the caption with <see cref="LangKey"/> when the language changes.
    /// </summary>
    /// <remarks>Does nothing if the key is empty, so a caption set in code is preserved.</remarks>
    procedure ApplyLanguage; override;
  published
    /// <summary>Horizontal caption alignment.</summary>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary>Whether to fit the control bounds to the caption size automatically. The left edge stays; the right one
    ///   does when <c>Alignment</c> and the reading direction put the text there.</summary>
    property AutoSize: Boolean read FAutoSize write SetAutoSz default True;
    /// <summary>
    ///   Text to show. If <see cref="LangKey"/> is set, it is overwritten on language switch.
    /// </summary>
    property Caption stored IsLabelCaptionStored;
    /// <summary>
    ///   Localization resource key. When set, the caption is filled with <c>SLang(LangKey)</c> and read again
    ///   automatically when the language changes.
    /// </summary>
    property LangKey: string read FLangKey write SetLangKey;
  end;

  /// <summary>
  ///   Common ancestor of the windowless (graphic) label family. The members are the same as
  ///   <see cref="TCustomWindowedLabel"/> — see its description for why they are split.
  /// </summary>
  TCustomGraphicLabel = class(TGraphicControl)
  protected
    FAlignment: TAlignment;
    FAutoSize: Boolean;
    { SetBounds is calling AdjustBounds: so AdjustBounds' SetBounds does not come back. }
    FAutoSizing: Boolean;
    { Measuring was deferred because there is no window in the parent chain: fitted once when drawing. }
    FAutoSizePending: Boolean;
    { AuthoredStyleGeneration of the last measure: the application's CSS may set another font }
    FMeasuredStyles: Integer;
    FLangKey: string;

    procedure SetAlignment(AValue: TAlignment); virtual;
    procedure SetAutoSz(AValue: Boolean); virtual;
    procedure SetLangKey(const AValue: string); virtual;

    /// <summary>When the font changes, re-measures the <see cref="AutoSize"/> size.</summary>
    procedure CMFontChanged(var AMsg: TMessage); message CM_FONTCHANGED;
    /// <summary>When the caption changes, re-adjusts auto size and drawing.</summary>
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;

    procedure StyleTextChanged; override;
    /// <summary>Same as <see cref="TCustomWindowedLabel.AdjustBounds"/>.</summary>
    procedure AdjustBounds; virtual;
    /// <summary>Same as <see cref="TCustomWindowedLabel.AutoSizePadWidth"/>.</summary>
    function  AutoSizePadWidth: Integer; virtual;
    /// <summary>After the parent is attached, performs the auto size fitting deferred for lack of a parent.</summary>
    procedure SetParent(AParent: TWinControl); override;
    /// <summary>Same as <see cref="TCustomWindowedLabel.Loaded"/>.</summary>
    procedure Loaded; override;
  public
    /// <summary>
    ///   During design, <see cref="AutoSize"/> is applied when changing bounds too — the size the designer shows must
    ///   equal the size when the form file is read again (<c>Loaded</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: not done at run time — the existing behavior of respecting a width set by code with <c>SetBounds</c>
    ///   until the next text change is not altered. Labels with alignment (<c>Align</c>) are not touched either — they
    ///   would overwrite the size set by alignment in turn and call each other back.
    /// </remarks>
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
  protected
    /// <summary>
    ///   Whether to write <c>Caption</c> to the form file. A caption filled by <see cref="LangKey"/> is not written.
    /// </summary>
    /// <returns>True if it is to be written.</returns>
    /// <remarks>
    ///   Warning: writing a caption filled by the language key would bake the saved language's text into the
    ///   form file. On reading, the key fills it again, so discarding it loses nothing.
    /// </remarks>
    function  IsLabelCaptionStored: Boolean; virtual;
    /// <summary>Same as <see cref="TCustomWindowedLabel.MeasureCaption"/>.</summary>
    function  MeasureCaption: string; virtual;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>The proper place of a label is <c>Caption</c>.</summary>
    function SetDisplayText(const AValue: string): Boolean; override;

    /// <summary>
    ///   Re-reads the caption with <see cref="LangKey"/> when the language changes.
    /// </summary>
    /// <remarks>Does nothing if the key is empty, so a caption set in code is preserved.</remarks>
    procedure ApplyLanguage; override;
  published
    /// <summary>Horizontal caption alignment.</summary>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary>Whether to fit the control bounds to the caption size automatically. The left edge stays; the right one
    ///   does when <c>Alignment</c> and the reading direction put the text there.</summary>
    property AutoSize: Boolean read FAutoSize write SetAutoSz default True;
    /// <summary>
    ///   Text to show. If <see cref="LangKey"/> is set, it is overwritten on language switch.
    /// </summary>
    property Caption stored IsLabelCaptionStored;
    /// <summary>
    ///   Localization resource key. When set, the caption is filled with <c>SLang(LangKey)</c> and read again
    ///   automatically when the language changes.
    /// </summary>
    property LangKey: string read FLangKey write SetLangKey;
  end;

  /// <summary>
  ///   D2D text label. A graphic control without HWND, so it keeps true transparency with the parent background
  ///   showing as is (with a window it could only imitate the parent's solid color and would break over gradient or
  ///   image backgrounds). Instead the OS does not discover it by itself, so it is exposed to UIA as a fragment
  ///   of the parent platform control (<c>TUIAProvider.AppendGraphicChildren</c>) — the same way as grid cells.
  /// </summary>
  TCustomLabel = class(TCustomGraphicLabel, IAccessibleControl, IBlinkable, IUIALabelFor)
  private
    FLabelPosition: TLabelPosition;
    FLabelSpacing: Integer;
    FBlink: Boolean;
    FBlinkHidden: Boolean;
    FEllipsis: TLabelEllipsis;
    FGlowSize: Integer;   // Delphi compatibility - value only stored
    FFocusControl: TWinControl;
    FColor: TColor;
    FLayout: TVertAlign;
    FRequired: Boolean;
    FRequiredPosition: TRequiredPosition;
    FShowAccelChar: Boolean;
    { Font.Color is the application's: neither the default nor the theme's own text color. TextColor is clNone then }
    FFontColorChosen: Boolean;
    FLastFontColor: TColor;
    FTextColor: TColor;
    FTransparent: Boolean;
    FUseHtml: Boolean;
    FWordWrap: Boolean;

    { Font.Color set, or copied from another font: which of it and TextColor holds }
    function GetColor: TColor;
    function IsColorStored: Boolean;
    procedure TakeFontColor;
    procedure SetTextColor(AValue: TColor);
    { the text's color; False: a style sheet made it transparent }
    function  ShownTextColor(out AColor: TColor): Boolean;
    { DoDrawText is a descendant's: it draws and measures the text }
    function  DrawsItsText: Boolean;
    function  DrawTextFlags: Longint;
    procedure PrepareTextCanvas;
    procedure DrawOwnText;

    /// <summary>
    ///   Passes focus to <see cref="FocusControl"/> when the label's accelerator is pressed with Alt+letter.
    /// </summary>
    procedure CMDialogChar(var AMsg: TCMDialogChar); message CM_DIALOGCHAR;

    /// <summary>Caption to draw: if ShowAccelChar is False, escapes '&amp;' so it shows literally.</summary>
    function  DisplayCaption: string;
    /// <summary>Text actually left on screen: for AutoSize measuring (the '&amp;' mark excluded).</summary>
    function  RenderedCaption: string;
    /// <summary>
    ///   Returns the string shortened in the middle with '…'. The segment after the last separator (<c>\</c>,
    ///   <c>/</c>) is kept whole, and only as much of the beginning as fits is attached.
    /// </summary>
    /// <param name="AText">Original string.</param>
    /// <param name="AMaxWidth">Width available for drawing (pixels).</param>
    /// <returns>Shortened string. The original if it fits.</returns>
    /// <remarks>
    ///   Warning: measures with the current <c>D2D</c> font state — be sure to call after <c>SetFont</c>.
    ///   If there is no separator or even the last segment does not fit, returns an empty string so the caller
    ///   falls back to trailing ellipsis (DWrite).
    /// </remarks>
    procedure SetLabelPosition(AValue: TLabelPosition);
    procedure SetLabelSpacing(AValue: Integer);
    { where LabelPosition puts a label of this size; False: it stays where it is told }
    function  PlaceByFocusControl(var ALeft, ATop: Integer; AWidth, AHeight: Integer): Boolean;
    procedure PlaceByControl;
    function  PathEllipsisText(const AText: string; AMaxWidth: Integer): string;
    procedure SetFocusControl(AValue: TWinControl);
    procedure SetColor(AValue: TColor);
    procedure SetShowAccelChar(AValue: Boolean);

    procedure SetBlink(AValue: Boolean);
    procedure SetEllipsis(AValue: TLabelEllipsis);
    function  PlaceText(const ABox: TRect; ATextHeight: Integer): TRect;
    procedure SetLayout(AValue: TVertAlign);
    procedure SetRequired(AValue: Boolean);
    procedure SetRequiredPosition(AValue: TRequiredPosition);
    procedure SetTransparent(AValue: Boolean);
    procedure SetUseHtml(AValue: Boolean);
    procedure SetWordWrap(AValue: Boolean);
    function  GetEllipsisPosition: TEllipsisPosition;
    procedure SetEllipsisPosition(AValue: TEllipsisPosition);
    { IBlinkable }
    procedure BlinkTick(AVisible: Boolean);
  protected
    procedure FontApplied; override;
    procedure FontColorSetAgain; override;
    { ---- names of Delphi TLabel: migrated code republishes them with <c>property X;</c> ---- }
    /// <summary>
    ///   How to shorten overflowing text: the Delphi name of <see cref="Ellipsis"/>. <c>epPathEllipsis</c> is
    ///   <c>lePath</c>, <c>epEndEllipsis</c> and <c>epWordEllipsis</c> are <c>leEnd</c> (not cut at word boundaries),
    ///   <c>epNone</c> is <c>leNone</c>.
    /// </summary>
    property EllipsisPosition: TEllipsisPosition read GetEllipsisPosition write SetEllipsisPosition stored False;
    /// <summary>Only stores the value: it is the glow size of text on glass (Aero Glass), and the platform has no glass frame.</summary>
    property GlowSize: Integer read FGlowSize write FGlowSize default 0;
    procedure DoPaint; override;
    /// <summary>Text shown in the label: <c>Caption</c> by default. Override to show different text, as in Delphi.</summary>
    function  GetLabelText: string; virtual;
    /// <summary>
    ///   Delphi's text drawing: if overridden, this draws the text on <c>Canvas</c> (GDI). Labels not overriding it
    ///   draw with Direct2D.
    /// </summary>
    /// <param name="Rect">Text box. With <c>DT_CALCRECT</c> it is changed to the size the text takes.</param>
    /// <param name="Flags">Flags of <c>DrawText</c>.</param>
    /// <remarks>
    ///   Warning: called twice per paint (black background and white background) — the text transparency is
    ///   obtained from the difference of the two pictures, so what is behind the label shows through. So drawing that
    ///   reads or inverts the background color (<c>InvertRect</c>) does not fit.
    /// </remarks>
    procedure DoDrawText(var Rect: TRect; Flags: Longint); virtual;
    procedure Loaded; override;
    /// <summary>If FocusControl is destroyed first, drops the reference (prevents a dangling pointer).</summary>
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;

    { the font the text is drawn in, on a canvas that measures it }
    procedure SetDrawnFont(ACanvas: TD2DCanvas);
    /// <summary>HTML mode must measure by spans, so it replaces the ancestor's simple measuring.</summary>
    procedure AdjustBounds; override;
    /// <summary>When the width changes, the number of wrapped lines differs: a wrapping label re-measures the height then.</summary>
    /// <remarks>Warning: usually the width is set <u>after</u> the caption (create →
    ///   <c>SetBounds</c>). Without re-measuring there, <c>AutoSize</c> stays at the height measured with the width at
    ///   the time the caption was put in, and only one line shows.
    ///   Warning: there is no loop — <see cref="AdjustBounds"/> acts only when the height differs.</remarks>
    procedure Resize; override;
    procedure FollowedChanged(ASource: Vcl.Base.Controls.TControl); override;
    /// <summary>Adds the space of the required (*) mark too — otherwise the text is cut by that width.</summary>
    function  AutoSizePadWidth: Integer; override;
    /// <summary>Measuring uses only the text actually left on screen (the '&amp;' mark excluded).</summary>
    function  MeasureCaption: string; override;
  public
    function  WantsDesignFrame: Boolean; override;
    constructor Create(AOwner: TComponent); override;
    /// <summary>Text baseline (px from top): used by the platform designer to line up text. That of the first line placed in the middle, as in DoPaint.</summary>
    function TextBaseline: Single; override;
    /// <summary>
    ///   Caption of the label pointing to <paramref name="AControl"/> with <c>FocusControl</c>. Empty string if none.
    ///   The "item name" of validation messages comes from here — the text visible on screen is the name the user knows.
    /// </summary>
    /// <remarks>Looks only at labels of the same <c>Owner</c> (form, frame). The shortcut <c>&amp;</c> and trailing colon and asterisk are stripped.</remarks>
    /// <param name="AControl">Input control to find the name of.</param>
    /// <returns>Cleaned caption. Empty string if no label points to it.</returns>
    class function CaptionFor(AControl: TControl): string; static;
    /// <summary>
    ///   Must unregister if registered with the blink manager — <c>TComponent</c> has no reference counting, so without
    ///   unregistering here the manager would call <see cref="BlinkTick"/> on an already destroyed object and cause
    ///   an AV.
    /// </summary>
    destructor Destroy; override;
    { with a LabelPosition the place asked for gives way to the one by FocusControl }
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;

    { IUIALabelFor: becomes the name of the cell pointed to with <c>FocusControl</c>.
      Warning: nothing new to set in the designer — it is a value already connected for the Alt accelerator. }
    function  UIALabelTarget: TWinControl;
    function  UIALabelText: string;

    // IAccessibleControl: UIA text (role urText, no pattern).
    // A label is not an operation target but an element that is 'read'. The parent provider exposes this control as a
    // fragment and copies only Name/Value, so all the operation methods below do nothing.
    function  UIARole: TUIARole;
    /// <summary>UIA Name — caption (else Hint → component Name).</summary>
    function  UIAName: string;
    /// <summary>UIA Value — same as the caption (read-only).</summary>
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

  // Warning: the following must be published: in public there is no classic RTTI and DFM streaming fails, and a
  // TLabel (including derived TDBText) with Caption set in the form designer fails form creation with EReadError.
  published
    /// <summary>If True, blinks the caption in time with the global shared period of <see cref="TBlinkManager"/>.</summary>
    /// <remarks>
    ///   <para>There is no individual period: they share a single global timer,
    ///   <c>TBlinkManager.Instance</c>, so all controls with this property on (other <c>TLabel</c>s,
    ///   <c>TStatusPanel</c> etc.) blink in the same beat without phase drift.</para>
    ///   <para>At design time (<c>csDesigning</c>) only the value is stored and it is not registered with the manager —
    ///   constant blinking on the IDE form designer would get in the way.</para>
    ///   <para>Warning: accessibility: if the OS "reduce motion" setting (<see cref="TAnimEngine.ReducedMotion"/>) is on
    ///   or the global animation switch (<see cref="TAnimEngine.GetEnabled"/>) is off, it is not actually hidden even
    ///   with <c>Blink</c> True and stays always visible — a screen blinking several times a second can trigger
    ///   photosensitive seizures.</para>
    /// </remarks>
    property Blink: Boolean read FBlink write SetBlink default False;
    /// <summary>
    ///   How to shorten when the caption exceeds the width. Default <c>leEnd</c> (trailing '…').
    /// </summary>
    /// <remarks>
    ///   For strings where the end matters, such as paths and URLs, use <c>lePath</c> — shortening the end
    ///   removes the file name you need to see. See <see cref="TLabelEllipsis"/> for details.
    ///   Warning: if <c>WordWrap</c> is on, wrapping wins and this value is not used.
    /// </remarks>
    property Ellipsis: TLabelEllipsis read FEllipsis write SetEllipsis default leEnd;
    property Enabled;

    /// <summary>
    ///   Control that receives focus when the label's accelerator is pressed (counterpart of VCL <c>TLabel.FocusControl</c>).
    /// </summary>
    /// <remarks>
    ///   <para>Designate an accelerator with <c>&amp;</c> in the caption and connect an input control to this property;
    ///   <c>Alt+letter</c> then focuses that control — the label itself does not receive focus.</para>
    ///
    ///   <code>
    ///   lblName.Caption := '이름(&amp;N)';
    ///   lblName.FocusControl := edtName;   // Alt+N -> focus on edtName
    ///   </code>
    /// </remarks>
    property FocusControl: TWinControl read FFocusControl write SetFocusControl;
    /// <summary>
    ///   Places the label by <see cref="FocusControl"/> and keeps it there: <c>lpLeft</c>, <c>lpRight</c>,
    ///   <c>lpAbove</c> or <c>lpBelow</c> of it. <c>lpNone</c> (default): it stays where it is put.
    /// </summary>
    /// <remarks>
    ///   <para>Unlike Delphi: <c>TLabel</c> has this (Delphi's is on <c>TLabeledEdit</c>'s own label). The label
    ///   follows when the control moves or changes size, and is shown, hidden, enabled and disabled with it; moving
    ///   the label itself does nothing. Left and right of a control it is centred on it (at its top when the control
    ///   is tall); above and below it keeps to the edge <c>Alignment</c> names.</para>
    ///   <code>
    ///   lblName.FocusControl := edtName;
    ///   lblName.LabelPosition := lpLeft;
    ///   </code>
    /// </remarks>
    property LabelPosition: TLabelPosition read FLabelPosition write SetLabelPosition default lpNone;
    /// <summary>The gap between the label and <see cref="FocusControl"/> when <c>LabelPosition</c> places it, in
    ///   pixels at 96 DPI.</summary>
    property LabelSpacing: Integer read FLabelSpacing write SetLabelSpacing default 6;
    property Font;
    /// <summary>Vertical caption alignment (default middle).</summary>
    property Layout: TVertAlign read FLayout write SetLayout default svaCenter;
    /// <summary>If True, shows an asterisk (*) marking a required input item. The color is the theme token 'required.mark'.</summary>
    property Required: Boolean read FRequired write SetRequired default False;
    /// <summary>Position of the asterisk (*): top left (rpLeftTop) or top right (rpRightTop) relative to the text. Default top right.</summary>
    property RequiredPosition: TRequiredPosition read FRequiredPosition write SetRequiredPosition default rpRightTop;

    /// <summary>
    ///   If True (default), interprets <c>&amp;</c> in the caption as an accelerator.
    /// </summary>
    /// <remarks>
    ///   Warning: set False for labels showing data as is — otherwise 'Tom &amp; Jerry' comes out as 'Tom Jerry' with an
    ///   underline on the wrong letter.
    ///   (To use a literal <c>&amp;</c> while True, write <c>&amp;&amp;</c> — the same as VCL.)
    /// </remarks>
    property ShowAccelChar: Boolean read FShowAccelChar write SetShowAccelChar default True;
    /// <summary>
    ///   Background color to paint when opaque. With <c>clNone</c> (the initial state), the color set by style/theme is
    ///   used. Read while unset, it is the parent's color, as in Delphi.
    /// </summary>
    /// <remarks>
    ///   Warning: the theme comes first — leaving the default <c>clNone</c> makes the label follow theme changes.
    ///   Set it only where the color must be matched by hand with surrounding controls (e.g. a notice overlaid on a
    ///   tree background). It means nothing if <see cref="Transparent"/> is True.
    /// </remarks>
    property Color: TColor read GetColor write SetColor stored IsColorStored;
    /// <summary>Text color. With <c>clNone</c> (default), follows the stylesheet and theme.</summary>
    /// <remarks>
    ///   <c>Font.Color</c> may be set instead. Of the two, the one set later remains and the other returns to
    ///   default. Both come before the app's stylesheet. Against the label's own <c>Style</c>, the one set later wins.
    ///   The font's initial color (<c>clWindowText</c>), the theme's text color at that time, and a color received via
    ///   <c>ParentFont</c> count as not set — so the text follows theme changes. A label with <c>Enabled</c> False is
    ///   dimmed regardless of <c>Font.Color</c>.
    /// </remarks>
    property TextColor: TColor read FTextColor write SetTextColor default clNone;
    /// <summary>
    ///   If True (default), the background is not painted and what is behind shows through. If False, painted with
    ///   <see cref="Color"/>.
    /// </summary>
    property Transparent: Boolean read FTransparent write SetTransparent default True;
    /// <summary>
    ///   If True, renders simple HTML tags (&lt;b&gt;, &lt;i&gt;, &lt;code&gt;, &lt;br&gt;, &lt;span color&gt;).
    /// </summary>
    property UseHtml: Boolean read FUseHtml write SetUseHtml default False;
    /// <summary>
    ///   Whether to wrap into several lines to fit the width (default False).
    /// </summary>
    /// <remarks>
    ///   Warning: to wrap, turn off <see cref="TCustomWindowedLabel.AutoSize"/> and fix the width — with
    ///   AutoSize on, the control stretches to one line length and never wraps.
    /// </remarks>
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
  end;

  /// <summary>Static text: <c>Caption</c>; <c>WordWrap</c> for several lines; <c>FocusControl</c> names the input its accelerator goes to.</summary>
  [ComponentPlatforms(pfidWindows)]
  TLabel = class(TCustomLabel)
  end;

  /// <summary>
  ///   D2D hyperlink label. Opens a URL or runs OnClick on click.
  ///   <para>A windowed control with an HWND (based on TCustomControl) — because a graphic control cannot receive
  ///   WM_GETOBJECT and so does not appear in the UI Automation tree.
  ///   Exposed through <see cref="IAccessibleControl"/> as a button (urButton + Invoke). TUIARole has no hyperlink
  ///   role, so urButton is used.</para>
  /// </summary>
  TCustomLinkLabel = class(TCustomWindowedLabel, IAccessibleControl)
  public
    function WantsDesignFrame: Boolean; override;
    /// <summary>False: not a value entry field, so skipped when moving between fields with Enter.</summary>
    function TakesEntry: Boolean; override;
  private
    FHot: Boolean;
    FOnClick: TNotifyEvent;
    FURL: string;

    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    procedure Click; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    // IAccessibleControl: UIA link (role urButton + Invoke pattern).
    function  UIARole: TUIARole;
    /// <summary>UIA Name: the caption (failing that URL → Hint → component Name).</summary>
    function  UIAName: string;
    /// <summary>UIA Value: the link target URL.</summary>
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    /// <summary>UIA Invoke: dispatches the same way as the real click path (Click).</summary>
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
    /// <summary>Standard action to connect. Pressing executes it (also opening the address if any), and caption, enabled state and hint follow the action.</summary>
    property Action;
    { Alignment, AutoSize, Caption and LangKey come from TCustomWindowedLabel.
      Warning: AutoSize is especially useful for this control — the default width is 100, so without turning it on a
      long caption is silently cut, and links vary in length because they are worked into sentences. }
    /// <summary>
    ///   Address to open on press. If empty, only <see cref="OnClick"/> fires and nothing is opened.
    /// </summary>
    property URL: string read FURL write FURL;
    /// <summary>Mouse cursor. Hand by default: a link is a thing to press.</summary>
    property Cursor default crHandPoint;
    /// <summary>
    ///   Raised when the link is pressed. Called before the default action of opening <see cref="URL"/>.
    /// </summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  [ComponentPlatforms(pfidWindows)]
  TLinkLabel = class(TCustomLinkLabel)
  end;

  /// <summary>Kind of target a help label opens.</summary>
  THelpKind = (
    /// <summary>Address to the default browser (<c>URL</c>).</summary>
    hkUrl,
    /// <summary>Local file with the associated app (<c>FilePath</c>: PDF, HTML, MD etc. A relative path is relative to the executable).</summary>
    hkLocalFile,
    /// <summary>In-app help window (<c>Topic</c>, <c>FilePath</c>). Warning: the component only holds the place — the app shows the window in <c>OnBeforeOpen</c>.</summary>
    hkInternal,
    /// <summary>With a specified browser (passing <c>URL</c> as argument to the <c>Browser</c> executable. The default browser if empty).</summary>
    hkExternalBrowser
  );

  /// <summary>
  ///   Event that asks the app first, just before opening. If <c>ADone</c> is set True, the component does nothing.
  /// </summary>
  /// <param name="AKind">Kind of opening.</param>
  /// <param name="ATarget">Resolved target: a URL, an absolute path or a topic key.</param>
  /// <param name="ADone">True if the app handled it.</param>
  THelpOpenEvent = procedure(ASender: TObject; AKind: THelpKind; const ATarget: string;
    var ADone: Boolean) of object;

  /// <summary>
  ///   Help label: fill in properties and it opens by itself on press. Gathers it into one control so that a label +
  ///   click handler is not hand-written at every help spot.
  /// </summary>
  /// <remarks>
  ///   <para>Order of operation: <see cref="OnBeforeOpen"/> → (if <c>ADone</c> is False) the default action per
  ///   <see cref="HelpKind"/>. The app can intercept any kind with this one event — to log it, to turn a topic key to
  ///   its own window, or to switch to a local copy when offline.</para>
  ///   <para>Warning: <c>hkInternal</c> only holds the place — it has no default action. The app shows a window
  ///   in the event and sets <c>ADone := True</c>. A shared help window comes next.</para>
  ///   <para>The default caption is '도움말'. If left empty, <c>UIAName</c> falls back to the target, so keep a
  ///   caption.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  THelpLabel = class(TLinkLabel)
  private
    FBrowser: string;
    FFilePath: string;
    FHelpKind: THelpKind;
    FTopic: string;

    FOnBeforeOpen: THelpOpenEvent;

    /// <summary>Target by kind: a relative file path as an absolute path relative to the executable folder.</summary>
    function  ResolvedTarget: string;
  protected
    procedure Click; override;
    /// <summary>Not written if it is the '도움말' caption the constructor put in — it is screen text, refilled in that language when read.</summary>
    /// <returns>True if it is to be written.</returns>
    function  IsLabelCaptionStored: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>Browser executable to use with <c>hkExternalBrowser</c>. The default browser if empty.</summary>
    property Browser: string read FBrowser write FBrowser;
    /// <summary>File for <c>hkLocalFile</c> and <c>hkInternal</c>. A relative path is relative to the executable folder.</summary>
    property FilePath: string read FFilePath write FFilePath;
    /// <summary>How to open. Default <c>hkUrl</c>.</summary>
    property HelpKind: THelpKind read FHelpKind write FHelpKind default hkUrl;
    /// <summary>Topic key for <c>hkInternal</c>: interpreted by the app's help window.</summary>
    property Topic: string read FTopic write FTopic;
    /// <summary>Just before opening. With <c>ADone := True</c> the component does not touch it.</summary>
    property OnBeforeOpen: THelpOpenEvent read FOnBeforeOpen write FOnBeforeOpen;
  end;

/// <summary>Is this an address a link label may open? Only dangerous ones are blocked.</summary>
/// <param name="AUrl">Address to open.</param>
/// <returns>True if it may be opened.</returns>
/// <remarks>
///   Warning: a link label's address may come from outside the app (server response etc.), and ShellExecute runs
///   anything. So <c>file:</c>, UNC paths, executables and schemes known to be abused (<c>javascript:</c>,
///   <c>ms-msdt:</c>, <c>search-ms:</c> etc.) are not opened.
///   Other addresses (http, https, mailto, app-specific schemes, local paths that are not executables) open as usual.
/// </remarks>
function IsSafeLinkTarget(const AUrl: string): Boolean;

resourcestring
  SLabelsHelpKindInternalFormat = 'THelpLabel(%s): hkInternal 은 앱이 OnBeforeOpen 에서 처리해야 합니다 — 대상 %s';

implementation

{$REGION 'uses'}
uses
  Vcl.Styles,
  System.Types,
  System.SysUtils,
  System.IOUtils,
  Winapi.Windows,
  Vcl.WinForms,
  Vcl.Graphics,
  Vcl.ShortCuts,
  System.Log,
  Vcl.AnimEngine,
  System.CommonStrings,
  System.Lang,
  Vcl.RichText,        { 조각 렌더 계약 — FBHtml 이 있으면 litehtml, 없으면 경량 span }
  Vcl.Style,
  Vcl.StyleBridge,
  Vcl.Themes,
  System.Utils,
  System.ShellExecute;
{$ENDREGION}

/// <summary>창 없이 GDI 글자 높이를 잰다(화면 DC) — 창이 생긴 뒤 Canvas.TextHeight 와 같은 값.</summary>
/// <remarks>
///   자동 크기 라벨이 창(또는 부모 창)이 생기기 전에도 제 높이를 갖게 한다. 폼 파일에서 읽은 높이가
///   창이 생길 때까지 남던 것(델파이는 놓는 순간·읽는 순간 맞춘다).
/// </remarks>
function ScreenTextHeight(AFont: TFont; const AText: string): Integer;
begin
  var LDC := GetDC(0);
  try
    var LCanvas := TCanvas.Create;
    try
      LCanvas.Handle := LDC;
      LCanvas.Font.Assign(AFont);
      Result := LCanvas.TextHeight(AText);
      LCanvas.Handle := 0;
    finally
      LCanvas.Free;
    end;
  finally
    ReleaseDC(0, LDC);
  end;
end;

/// <summary>라벨이 실제로 그리는 글꼴(부른 쪽이 해제한다): 스타일시트·Style 의 글꼴이 컨트롤의 Font 를 이긴다.</summary>
/// <remarks>주의: <c>PrepareCanvasFont</c> 와 같은 규칙이다 — 다르면 잰 폭과 그린 폭이 어긋나 글자가 잘린다.</remarks>
function DrawnFont(const AStyle: TResolvedStyle; AFont: TFont): TFont;
begin
  Result := TFont.Create;
  Result.Assign(AFont);
  if AStyle.FontName <> '' then
    Result.Name := AStyle.FontName
  else if (SheetRootFontName <> '') and SameText(AFont.Name, SLang('system.font')) then
    Result.Name := SheetRootFontName;
  if AStyle.FontSize >= 0 then
    Result.Size := AStyle.FontSize
  else if (SheetRootFontSize > 0) and (AFont.Size = 9) then
    Result.Size := SheetRootFontSize;
  if AStyle.FontStyleSet then
    Result.Style := AStyle.FontStyle;
end;

/// <summary>링크 라벨의 상태별 글자색.</summary>
/// <remarks>
///   주의: 상태를 <b>인자로</b> 받는 것이 핵심이다 — 전환 애니메이션이 "이전 상태의 색"을
///   다시 얻어야 두 색을 섞을 수 있다. 분기를 Paint 안에 두면 그럴 수 없다.
/// </remarks>
function IsSafeLinkTarget(const AUrl: string): Boolean;
const
  BLOCKED_SCHEMES: array[0..9] of string = ('file:', 'javascript:', 'vbscript:', 'ms-msdt:', 'search-ms:',
    'search:', 'ms-officecmd:', 'ms-cxh:', 'ms-cxh-full:', 'shell:');
  BLOCKED_EXTS: array[0..17] of string = ('.exe', '.com', '.bat', '.cmd', '.scr', '.pif', '.msi', '.msp', '.ps1',
    '.vbs', '.vbe', '.js', '.jse', '.wsf', '.wsh', '.hta', '.lnk', '.cpl');
begin
  var LUrl := Trim(AUrl);
  if LUrl = '' then
  begin
    Exit(False);
  end;

  var LLower := LUrl.ToLower;
  // UNC(\\서버) — 남의 서버의 파일을 실행하거나 자격 증명을 흘린다.
  if LLower.StartsWith('\\') or LLower.StartsWith('//') then
  begin
    Exit(False);
  end;

  for var LScheme in BLOCKED_SCHEMES do
  begin
    if LLower.StartsWith(LScheme) then
    begin
      Exit(False);
    end;
  end;

  // 끝이 실행 파일이면 막는다 — 쿼리·조각은 떼고 본다(http://x/a.exe?dl=1).
  var LPath := LLower;
  var LCut := LPath.IndexOfAny(['?', '#']);
  if LCut >= 0 then
  begin
    LPath := LPath.Substring(0, LCut);
  end;

  for var LExt in BLOCKED_EXTS do
  begin
    if LPath.EndsWith(LExt) then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

function LinkColorForState(AState: TControlStyleState): TColor;
begin
  if AState = ssHover then
  begin
    Result := Theme('accent');
  end
  else
  if AState = ssDisabled then
  begin
    Result := Theme('text.secondary');
  end
  else
  begin
    { 링크는 마우스를 올리기 전에도 링크로 보여야 한다 }
    Result := Theme('text.link');
  end;
end;

{ the Left that keeps a label's edge in place when it becomes AWidth wide: the right edge if the text is at the right
  (right to left swaps the sides), else the left one - for centred text too }
function FittedLeft(ALabel: TCustomWinControl; AAlignment: TAlignment; ARightToLeft: Boolean; AWidth: Integer): Integer;
begin
  Result := ALabel.Left;
  var AtRight := if ARightToLeft then taLeftJustify else taRightJustify;
  if AAlignment = AtRight then
    Inc(Result, ALabel.Width - AWidth);
end;

{$REGION 'TCustomWindowedLabel'}

constructor TCustomWindowedLabel.Create(AOwner: TComponent);
begin
  inherited;

  FAlignment := taLeftJustify;

  { 주의: 기본 <b>켬</b>. VCL TLabel 이 그렇고, 옮겨 온 코드는 대부분 그것을 전제로
    SetBounds 폭을 대충 잡아 둔다 — 끄고 두면 그 폭에서 글자가 잘린다.
    폭을 고정해야 하는 자리(표 머리·정렬 맞춤)는 AutoSize := False 를 명시한다. }
  FAutoSize := True;
end;

procedure TCustomWindowedLabel.ApplyLanguage;
begin
  inherited;

  if FLangKey <> '' then
  begin
    Caption := SLang(FLangKey);
  end;
end;

function TCustomWindowedLabel.MeasureCaption: string;
begin
  Result := Caption;
end;

procedure TCustomWindowedLabel.StyleTextChanged;
begin
  inherited;

  if not (csLoading in ComponentState) then
  begin
    AdjustBounds;
  end;
end;

procedure TCustomWindowedLabel.AdjustBounds;
begin
  if not FAutoSize or (Caption = '') or (csLoading in ComponentState) then
  begin
    Exit;
  end;

  var LText := MeasureCaption;
  var LFont := DrawnFont(ResolvedStyle(ssNormal), Font);
  try
    { 폭은 창 없이도 되는 공용 D2D 측정으로 — 그리는 엔진과 같아야 잘리지 않는다
      (그래픽 쌍둥이 TCustomGraphicLabel.AdjustBounds 의 주석 참조). }
    var LWidth := D2DMeasureTextWidth(LFont, LText, CurrentPPI);
    if LWidth <= 0 then
    begin
      Exit;
    end;

    Inc(LWidth, AutoSizePadWidth);

    { 높이는 GDI 로 잰다 — 창이 있으면 그 Canvas, 없으면 화면 DC(창 없이 Canvas 를 만지면
      EInvalidOperation('has no parent window') 로 생성 자체가 실패한다). }
    var LHeight: Integer;
    if HandleAllocated then
    begin
      Canvas.Font.Assign(LFont);
      LHeight := Canvas.TextHeight(LText);
    end
    else
    begin
      LHeight := ScreenTextHeight(LFont, LText);
    end;

    SetBounds(FittedLeft(Self, FAlignment, UseRightToLeftAlignment, LWidth), Top, LWidth, LHeight);
  finally
    LFont.Free;
  end;
end;

function TCustomWindowedLabel.AutoSizePadWidth: Integer;
begin
  { DrawTextRect 기본 패딩(4)이 좌우 양쪽에 먹는다 + 반올림 여유 2. }
  Result := 2 * CLabelTextPad + 2;
end;

procedure TCustomWindowedLabel.CreateWnd;
begin
  inherited;

  { 생성자에서 미뤄 둔 자동 크기 맞춤 — 이제 창이 있어 측정할 수 있다. }
  AdjustBounds;
end;

procedure TCustomWindowedLabel.Loaded;
begin
  inherited;

  AdjustBounds;
end;

procedure TCustomWindowedLabel.CMFontChanged(var AMsg: TMessage);
begin
  inherited;

  AdjustBounds;
  Invalidate;
end;

procedure TCustomWindowedLabel.SetAlignment(AValue: TAlignment);
begin
  if FAlignment <> AValue then
  begin
    FAlignment := AValue;
    Invalidate;
  end;
end;

procedure TCustomWindowedLabel.SetAutoSz(AValue: Boolean);
begin
  if FAutoSize <> AValue then
  begin
    FAutoSize := AValue;
    if FAutoSize then
    begin
      AdjustBounds;
    end;

    Invalidate;
  end;
end;

function TCustomWindowedLabel.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TCustomWindowedLabel.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  if FAutoSize then
  begin
    AdjustBounds;
  end;

  Invalidate;
end;

procedure TCustomWindowedLabel.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  inherited;

  if FAutoSize and not FAutoSizing and (Align = alNone) and (csDesigning in ComponentState) and
     not (csLoading in ComponentState) then
  begin
    FAutoSizing := True;
    try
      AdjustBounds;
    finally
      FAutoSizing := False;
    end;
  end;
end;

function TCustomWindowedLabel.IsLabelCaptionStored: Boolean;
begin
  Result := (FLangKey = '') or (csAncestor in ComponentState);
end;

procedure TCustomWindowedLabel.SetLangKey(const AValue: string);
begin
  FLangKey := AValue;
  ApplyLanguage;
end;

{$ENDREGION}

{$REGION 'TCustomGraphicLabel'}

constructor TCustomGraphicLabel.Create(AOwner: TComponent);
begin
  inherited;

  FAlignment := taLeftJustify;

  { 주의: 기본 <b>켬</b>. VCL TLabel 이 그렇고, 옮겨 온 코드는 대부분 그것을 전제로
    SetBounds 폭을 대충 잡아 둔다 — 끄고 두면 그 폭에서 글자가 잘린다.
    폭을 고정해야 하는 자리(표 머리·정렬 맞춤)는 AutoSize := False 를 명시한다. }
  FAutoSize := True;
end;

procedure TCustomGraphicLabel.ApplyLanguage;
begin
  inherited;

  if FLangKey <> '' then
  begin
    Caption := SLang(FLangKey);
  end;
end;

function TCustomGraphicLabel.MeasureCaption: string;
begin
  Result := Caption;
end;

procedure TCustomGraphicLabel.StyleTextChanged;
begin
  inherited;

  if not (csLoading in ComponentState) then
  begin
    AdjustBounds;
  end;
end;

procedure TCustomGraphicLabel.AdjustBounds;
begin
  var LText := if FAutoSize and not (csLoading in ComponentState) then MeasureCaption else '';
  if LText = '' then
  begin
    Exit;
  end;

  var LFont := DrawnFont(ResolvedStyle(ssNormal), Font);
  try
    { 주의: 측정은 <b>창 없이도 되는</b> 공용 D2D 측정 캔버스로 한다(D2DMeasureTextWidth).
      그래픽 컨트롤은 HWND 가 없어 자기 D2D 캔버스를 갖지 못하므로 MeasureTextWidth 가
      <b>항상 0</b> 을 돌려주고, 그 0 을 폭으로 쓰면 라벨이 2px 로 줄어 글자가 통째로
      잘린다(다이얼로그 라벨이 전부 "이…" 로 보였다). GDI(Canvas)로 재는 것도
      실제 렌더(D2D)보다 좁게 나와 뒷글자가 잘린다 — 그리는 것과 같은 엔진으로 재야 한다. }
    var LWidth := D2DMeasureTextWidth(LFont, LText, CurrentPPI);
    if LWidth <= 0 then
    begin
      { 아직 못 잰다 — 지정된 폭을 그대로 둔다(잘리는 것보다 낫다). 그릴 때 다시 시도한다. }
      FAutoSizePending := True;
      Exit;
    end;

    FAutoSizePending := False;
    FMeasuredStyles := AuthoredStyleGeneration;
    Inc(LWidth, AutoSizePadWidth);

    { 높이는 부모 창이 있으면 그 캔버스(GDI)로, 없으면 화면 DC 로 잰다 — 같은 값이라 놓은 순간·읽는 순간의
      높이가 창이 생긴 뒤와 같다. }
    var LHeight: Integer;
    if (Parent <> nil) and Parent.HandleAllocated then
    begin
      Canvas.Font.Assign(LFont);
      LHeight := Canvas.TextHeight(LText);
    end
    else
    begin
      LHeight := ScreenTextHeight(LFont, LText);
    end;

    SetBounds(FittedLeft(Self, FAlignment, UseRightToLeftAlignment, LWidth), Top, LWidth, LHeight);
  finally
    LFont.Free;
  end;
end;

function TCustomGraphicLabel.AutoSizePadWidth: Integer;
begin
  { DrawTextRect 기본 패딩(4)이 좌우 양쪽에 먹는다 + 반올림 여유 2. }
  Result := 2 * CLabelTextPad + 2;
end;

procedure TCustomGraphicLabel.SetParent(AParent: TWinControl);
begin
  inherited;

  { 부모 없이 넣은 캡션·글꼴 때문에 미뤄 둔 측정을 이제 수행한다. }
  if AParent <> nil then
  begin
    AdjustBounds;
  end;
end;

procedure TCustomGraphicLabel.Loaded;
begin
  inherited;

  AdjustBounds;
end;

procedure TCustomGraphicLabel.CMFontChanged(var AMsg: TMessage);
begin
  inherited;

  AdjustBounds;
  Invalidate;
end;

procedure TCustomGraphicLabel.SetAlignment(AValue: TAlignment);
begin
  if FAlignment <> AValue then
  begin
    FAlignment := AValue;
    Invalidate;
  end;
end;

procedure TCustomGraphicLabel.SetAutoSz(AValue: Boolean);
begin
  if FAutoSize <> AValue then
  begin
    FAutoSize := AValue;
    if FAutoSize then
    begin
      AdjustBounds;
    end;

    Invalidate;
  end;
end;

function TCustomGraphicLabel.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TCustomGraphicLabel.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  if FAutoSize then
  begin
    AdjustBounds;
  end;

  Invalidate;
end;

procedure TCustomGraphicLabel.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  inherited;

  if FAutoSize and not FAutoSizing and (Align = alNone) and (csDesigning in ComponentState) and
     not (csLoading in ComponentState) then
  begin
    FAutoSizing := True;
    try
      AdjustBounds;
    finally
      FAutoSizing := False;
    end;
  end;
end;

function TCustomGraphicLabel.IsLabelCaptionStored: Boolean;
begin
  Result := (FLangKey = '') or (csAncestor in ComponentState);
end;

procedure TCustomGraphicLabel.SetLangKey(const AValue: string);
begin
  FLangKey := AValue;
  ApplyLanguage;
end;

{$ENDREGION}

{$REGION 'TLabel'}
constructor TCustomLabel.Create(AOwner: TComponent);
begin
  inherited;

  FEllipsis := leEnd;
  FLayout := svaCenter;
  FRequiredPosition := rpRightTop;
  FShowAccelChar := True;
  FLabelSpacing := 6;
  FColor := clNone;
  FTextColor := clNone;
  FLastFontColor := Font.Color;
  FTransparent := True;
  FWordWrap := False;
  ControlStyle := ControlStyle - [csOpaque]; { 기본 Transparent — 부모 배경 투과 }
  Width := 100;
  Height := 17;
end;

destructor TCustomLabel.Destroy;
begin
  { 매니저가 인터페이스를 계속 들고 있으면 이미 파괴된 객체의 BlinkTick 을 호출해 AV 가 난다 —
    TComponent 계열은 참조계수가 없으므로 반드시 여기서 직접 해제한다. }
  if (TBlinkManager.Instance <> nil) and TBlinkManager.Instance.IsRegistered(Self) then
  begin
    TBlinkManager.Instance.Unregister(Self);
  end;

  if Assigned(FFocusControl) then
    FFocusControl.RemoveFollower(Self);

  inherited;
end;

procedure TCustomLabel.Loaded;
begin
  inherited;

  { the control's place is known now }
  PlaceByControl;
end;

procedure TCustomLabel.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FFocusControl) then
  begin
    FFocusControl := nil;
  end;
end;

procedure TCustomLabel.CMDialogChar(var AMsg: TCMDialogChar);
begin
  { VCL TLabel 과 같은 계약 — 라벨 자신은 포커스를 받지 않고,
    캡션의 액셀러레이터가 눌리면 FocusControl 로 포커스를 넘긴다. }
  if not Assigned(FFocusControl) or not FShowAccelChar or not Enabled then
  begin
    inherited;
    Exit;
  end;

  if not IsAccel(AMsg.CharCode, Caption) then
  begin
    inherited;
    Exit;
  end;

  { 대상이 포커스를 못 받는 상태(숨김·비활성)면 처리하지 않고 넘긴다 —
    그래야 같은 문자를 가진 다른 컨트롤이 기회를 얻는다. }
  if not FFocusControl.CanFocus then
  begin
    inherited;
    Exit;
  end;

  FFocusControl.SetFocus;
  AMsg.Result := 1;
end;

function TCustomLabel.DisplayCaption: string;
begin
  if FShowAccelChar then
  begin
    Result := GetLabelText;
    Exit;
  end;

  { 액셀러레이터로 해석하지 않는다 — '&' 를 두 배로 늘려 캔버스가 문자 그대로 그리게 한다. }
  Result := StringReplace(GetLabelText, '&', '&&', [rfReplaceAll]);
end;

function TCustomLabel.PathEllipsisText(const AText: string; AMaxWidth: Integer): string;
begin
  { 로직은 Vcl.Controls 의 전역 함수에 있다 — 메뉴 부제(TMenuItem.SubCaption)도 같은 규칙으로
    경로를 줄여야 해서 올렸다. 두 벌을 두면 어느 날 한쪽만 고쳐진다. }
  Result := ShortenPathText(D2D, AText, AMaxWidth);
end;
function TCustomLabel.RenderedCaption: string;
begin
  var LText := GetLabelText;
  if not FShowAccelChar then
  begin
    Result := LText;
    Exit;
  end;

  { 실제 화면에 남는 글자만 — 단일 '&' 는 사라지고 '&&' 는 '&' 하나가 된다.
    AutoSize 폭을 이 기준으로 재야 '&' 만큼 넓어지지 않는다. }
  Result := '';
  var I := 1;
  while I <= Length(LText) do
  begin
    if LText[I] <> '&' then
    begin
      Result := Result + LText[I];
      Inc(I);
      Continue;
    end;

    if (I < Length(LText)) and (LText[I + 1] = '&') then
    begin
      Result := Result + '&';
      Inc(I, 2);
      Continue;
    end;

    Inc(I);
  end;
end;

class function TCustomLabel.CaptionFor(AControl: TControl): string;
begin
  Result := '';

  if not Assigned(AControl) or not Assigned(AControl.Owner) then
  begin
    Exit;
  end;

  { 입력 폼의 칸 안이면 그 칸의 라벨 }
  var LHost: IUIALabelHost;
  if Assigned(AControl.Parent) and Supports(AControl.Parent, IUIALabelHost, LHost) then
  begin
    Exit(LHost.UIALabelOf(AControl));
  end;

  var LOwner := AControl.Owner;
  for var I := 0 to LOwner.ComponentCount - 1 do
  begin
    var LComp := LOwner.Components[I];
    if (LComp is TCustomLabel) and (TCustomLabel(LComp).FocusControl = AControl) then
    begin
      Result := TCustomLabel(LComp).Caption;

      Break;
    end;
  end;

  if Result = '' then
  begin
    Exit;
  end;

  { 라벨 캡션의 장식을 걷어 낸다 — 단축키 &, 끝의 콜론·별표(필수 표시). }
  Result := StringReplace(Result, '&', '', [rfReplaceAll]);
  Result := Trim(Result).TrimRight([':', '：', '*', ' ']);
end;

procedure TCustomLabel.SetFocusControl(AValue: TWinControl);
begin
  if FFocusControl = AValue then
    Exit;

  { 대상이 먼저 파괴될 때 Notification 을 받도록 등록한다(허상 포인터 방지). }
  if Assigned(FFocusControl) then
  begin
    FFocusControl.RemoveFreeNotification(Self);
    FFocusControl.RemoveFollower(Self);
  end;

  FFocusControl := AValue;

  if Assigned(FFocusControl) then
  begin
    FFocusControl.FreeNotification(Self);
    FFocusControl.AddFollower(Self);
  end;
  PlaceByControl;
end;

function TCustomLabel.PlaceByFocusControl(var ALeft, ATop: Integer; AWidth, AHeight: Integer): Boolean;
begin
  Result := (FLabelPosition <> lpNone) and Assigned(FFocusControl) and (Align = alNone) and Assigned(Parent) and
    (FFocusControl.Parent = Parent) and not (csLoading in ComponentState);
  if not Result then
    Exit;
  var Target := FFocusControl;
  var Gap := Sc(FLabelSpacing);
  case FLabelPosition of
    lpLeft, lpRight:
      begin
        ALeft := if FLabelPosition = lpLeft then Target.Left - Gap - AWidth else Target.Left + Target.Width + Gap;
        { a tall one (a memo, a list): by its first line }
        ATop := if Target.Height > AHeight * 2 + Sc(8) then Target.Top + Sc(4)
          else Target.Top + (Target.Height - AHeight) div 2;
      end;
  else
    ALeft := case Alignment of
      taRightJustify: Target.Left + Target.Width - AWidth;
      taCenter: Target.Left + (Target.Width - AWidth) div 2;
      else Target.Left;
    ATop := if FLabelPosition = lpAbove then Target.Top - Gap - AHeight else Target.Top + Target.Height + Gap;
  end;
end;

procedure TCustomLabel.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  PlaceByFocusControl(ALeft, ATop, AWidth, AHeight);
  inherited SetBounds(ALeft, ATop, AWidth, AHeight);
end;

{ to its place by FocusControl, after what decides that changed }
procedure TCustomLabel.PlaceByControl;
begin
  var NewLeft := Left;
  var NewTop := Top;
  if PlaceByFocusControl(NewLeft, NewTop, Width, Height) then
    SetBounds(NewLeft, NewTop, Width, Height);
end;

procedure TCustomLabel.FollowedChanged(ASource: Vcl.Base.Controls.TControl);
begin
  if (ASource <> FFocusControl) or (FLabelPosition = lpNone) or (csDestroying in ComponentState) then
    Exit;
  Visible := FFocusControl.Visible;
  Enabled := FFocusControl.Enabled;
  PlaceByControl;
end;

procedure TCustomLabel.SetLabelPosition(AValue: TLabelPosition);
begin
  if FLabelPosition = AValue then
    Exit;
  FLabelPosition := AValue;
  PlaceByControl;
end;

procedure TCustomLabel.SetLabelSpacing(AValue: Integer);
begin
  if FLabelSpacing = AValue then
    Exit;
  FLabelSpacing := AValue;
  PlaceByControl;
end;

procedure TCustomLabel.SetColor(AValue: TColor);
begin
  if AValue = clDefault then
    AValue := clNone;
  ColorSetByProgram(Vcl.Styles.spBackground, AValue <> clNone);
  if FColor <> AValue then
  begin
    FColor := AValue;
    Invalidate;
  end;
end;

function TCustomLabel.GetColor: TColor;
begin
  Result := if FColor <> clNone then FColor else inherited Color;
end;

function TCustomLabel.IsColorStored: Boolean;
begin
  Result := FColor <> clNone;
end;

procedure TCustomLabel.TakeFontColor;
begin
  var Asked := Font.Color;
  if Asked = FLastFontColor then
    Exit;
  FLastFontColor := Asked;

  { 폼에서 받은 글꼴색은 라벨에 정한 TextColor 를 지우지 않는다 }
  FFontColorChosen := FontColorCounts and not (FontIsTaken and (FTextColor <> clNone)) and (Asked <> clNone) and (Asked <> clDefault) and (Asked <> clWindowText) and
    (Asked <> Theme('text'));
  if FFontColorChosen then
    FTextColor := clNone;
  ColorSetByProgram(Vcl.Styles.spColor, (FFontColorChosen and not FontIsTaken) or (FTextColor <> clNone));
end;

procedure TCustomLabel.FontColorSetAgain;
begin
  if FFontColorChosen and not FontIsTaken then
    ColorSetByProgram(Vcl.Styles.spColor, True);
end;

procedure TCustomLabel.FontApplied;
begin
  TakeFontColor;
  inherited;
end;

procedure TCustomLabel.SetTextColor(AValue: TColor);
begin
  { the later one holds: with the default in Font.Color, the same color set there again is seen }
  if (AValue <> clNone) and FFontColorChosen then
  begin
    if FontIsTaken then
      FFontColorChosen := False
    else
      Font.Color := clWindowText;
  end;

  if FTextColor <> AValue then
  begin
    FTextColor := AValue;
    Invalidate;
    if (AValue = clNone) and FontIsTaken then
    begin
      FLastFontColor := clNone;
      TakeFontColor;
    end;
  end;
  ColorSetByProgram(Vcl.Styles.spColor, (FFontColorChosen and not FontIsTaken) or (FTextColor <> clNone));
end;

procedure TCustomLabel.SetShowAccelChar(AValue: Boolean);
begin
  if FShowAccelChar <> AValue then
  begin
    FShowAccelChar := AValue;
    if FAutoSize then
      AdjustBounds;

    Invalidate;
  end;
end;

function TCustomLabel.MeasureCaption: string;
begin
  { 그리는 글을 그대로 준다 — 재는 쪽(D2DMeasureTextWidth)도 그리는 쪽처럼 단축키 '&' 를 뺀다. 이미 뺀 글을 주면 남아
    있어야 할 '&' 를 한 번 더 빼, 그만큼 좁아져 끝이 잘렸다(2026-12-24). }
  Result := DisplayCaption;
end;

procedure TCustomLabel.Resize;
begin
  inherited;

  if FAutoSize and FWordWrap then
  begin
    AdjustBounds;
  end;
end;

procedure TCustomLabel.SetDrawnFont(ACanvas: TD2DCanvas);
begin
  var LFont := DrawnFont(ResolvedStyle(ssNormal), Font);
  try
    ACanvas.SetFont(LFont.Name, LFont.Size, fsBold in LFont.Style, fsItalic in LFont.Style);
  finally
    LFont.Free;
  end;
end;

function TCustomLabel.TextBaseline: Single;
begin
  { HTML 은 렌더러가 줄을 놓는다 — 거기서는 기준선을 모른다. }
  if (GetLabelText = '') or FUseHtml then
  begin
    Exit(inherited TextBaseline);
  end;

  { 주의: 재기 전용 캔버스로 잰다 — AdjustBounds 와 같다. 핸들이 없어도(설계 중 읽어 들인 직후) 값이 나온다. }
  var LD2D := TD2DCanvas.Create;
  try
    LD2D.PPI := CurrentPPI;
    SetDrawnFont(LD2D);

    var LLineHeight, LBaseline: Single;
    LD2D.MeasureTextLine(LLineHeight, LBaseline);
    if LLineHeight <= 0 then
    begin
      Exit(inherited TextBaseline);
    end;

    { DoPaint 의 DrawTextRect 는 글 전체를 주어진 상자의 세로 가운데에 놓고 그 상자는 Layout 이 정한다 — 줄바꿈이면 접힌 높이가 기준이다. }
    var LTextHeight := LLineHeight;
    if FWordWrap then
    begin
      var LWrapped := LD2D.TextHeightForWidth(RenderedCaption, Width - 2 * Sc(CLabelTextPad));
      if LWrapped > 0 then
      begin
        LTextHeight := LWrapped;
      end;
    end;

    case FLayout of
      svaTop:    Result := LBaseline;
      svaBottom: Result := Height - LTextHeight + LBaseline;
    else
      Result := (Height - LTextHeight) / 2 + LBaseline;
    end;
  finally
    LD2D.Free;
  end;
end;

procedure TCustomLabel.AdjustBounds;
begin
  if not FAutoSize or (csLoading in ComponentState) then
    Exit;

  { the text is a descendant's to draw: so is its size (Delphi) }
  if DrawsItsText then
  begin
    if [csReading, csDestroying] * ComponentState <> [] then
      Exit;
    var Box := ClientRect;
    PrepareTextCanvas;
    DoDrawText(Box, DrawTextFlags or DT_CALCRECT);
    if not FWordWrap then
      SetBounds(FittedLeft(Self, FAlignment, UseRightToLeftAlignment, Box.Right), Top, Box.Right, Box.Bottom)
    else if not (Align in [alClient, alLeft, alRight]) then
      SetBounds(Left, Top, Width, Box.Bottom);
    Exit;
  end;

  if GetLabelText = '' then
  begin
    Exit;
  end;

  { 주의: 줄바꿈 라벨은 <b>폭을 건드리지 않는다</b> — 폭이 곧 줄을 접는 기준이라, 그것을
    글자 길이에 맞추면 여러 줄로 쓰라고 잡아 둔 상자가 한 줄로 오그라든다.
    VCL TLabel 도 WordWrap 이면 높이만 맞춘다. }
  if FWordWrap then
  begin
    { 높이를 부모가 정하는 정렬이면 건드리지 않는다 — 부모가 되돌리고 Resize 가 다시 맞추기를 되풀이해 스택이 넘쳤다(2026-12-27). }
    if Align in [alClient, alLeft, alRight] then
    begin
      Exit;
    end;

    { 주의: <b>부모 창을 기다리지 않는다</b> — 아래는 VCL <c>Canvas</c> 가 아니라 재기 전용
      <c>TD2DCanvas</c>·<c>RichTextSize</c> 라 핸들이 필요 없다. 기다리게 두면 화면을
      짓는 동안(부모 핸들이 아직 없다) 높이가 잡히지 않아 <b>한 줄만 보인다</b>. }
    if Width <= 0 then
    begin
      Exit;
    end;

    { 주의: <b>접힌 <u>뒤의</u> 높이를 잰다</b> — 글자 안의 <c>#10</c> 만 세면 자동 접힘이
      빠져, 글이 한 줄 늘거나 창이 좁아질 때 <b>마지막 줄이 잘린다</b>. Paint 시점의 엔진은
      필요 없다 — <c>TD2DCanvas</c> 는 재기 전용으로 따로 만들 수 있고(<c>DrawTextRect</c> 와
      같은 DirectWrite), HTML 은 <c>RichTextSize</c> 가 최대 폭을 받는다.
      주의: <b>폭은 건드리지 않는다</b> — 폭이 곧 줄을 접는 기준이다. VCL <c>TLabel</c> 도
      <c>WordWrap</c> 이면 높이만 맞춘다.
      주의: 재는 폭은 <b>그리는 폭과 같아야</b> 한다 — <c>DrawTextRect</c> 는 좌우 <b>양쪽</b>에
      패딩을 먹이므로 두 번 뺀다. }
    var LTextW := Width - 2 * Sc(CLabelTextPad);

    if LTextW <= 0 then
    begin
      Exit;
    end;

    var LNeedH: Integer;

    if FUseHtml then
    begin
      LNeedH := RichTextSize(GetLabelText, LTextW,
        RichTextStyle(Theme('text'), Font.Name, Font.Size, SLang('system.font.mono')),
        CurrentPPI).cy;
    end
    else
    begin
      var LD2D := TD2DCanvas.Create;
      try
        LD2D.PPI := CurrentPPI;
        SetDrawnFont(LD2D);
        LNeedH := LD2D.TextHeightForWidth(RenderedCaption, LTextW);
      finally
        LD2D.Free;
      end;
    end;

    { 재지 못했으면(렌더러 없음·빈 글자) 건드리지 않는다 — 0 으로 접으면 라벨이 사라진다. }
    if (LNeedH > 0) and (Height <> LNeedH) then
    begin
      SetBounds(Left, Top, Width, LNeedH);
    end;

    Exit;
  end;

  { HTML 모드만 조상과 다르다 — plain 측정은 태그를 글자로 세어 틀린다. }
  if not FUseHtml then
  begin
    inherited;

    Exit;
  end;

  Canvas.Font.Assign(Font);

  { 주의: 재는 것과 그리는 것이 <같은 엔진>이어야 한다 — 갈리면 AutoSize 상자가 실제 렌더보다
    작게 잡혀 우측이 잘리고 세로 가운데가 음수가 되어 위가 잘린다(GDI 측정이 그렇다). 계약을 거치므로 앱이 FBHtml 을 쓰면 그리기도 재기도 litehtml 이 한다. }
  var LSize := RichTextSize(GetLabelText, 0,
    RichTextStyle(Theme('text'), Font.Name, Font.Size, SLang('system.font.mono')),
    CurrentPPI);
  var LWidth := LSize.cx + 2;
  SetBounds(FittedLeft(Self, FAlignment, UseRightToLeftAlignment, LWidth), Top, LWidth, LSize.cy);
end;

function TCustomLabel.AutoSizePadWidth: Integer;
begin
  { DoPaint 가 쓰는 좌우 패딩과 <b>같은 값</b>이어야 한다. 필수(*) 가 좌상단이면
    왼쪽 여백이 넓어지고, 우상단이면 글자 오른쪽에 별표 자리가 더 필요하다. }
  // 주의: 여백·별표 치수는 96DPI 논리값이다 — DoPaint 가 Sc() 로 올리므로 여기도 같게 올린다.
  var LPad := Sc(CLabelTextPad);
  if FRequired and (FRequiredPosition = rpLeftTop) then
  begin
    LPad := Sc(CLabelMarkPad);
  end;

  Result := 2 * LPad + 2;

  if FRequired and (FRequiredPosition = rpRightTop) then
  begin
    Inc(Result, Sc(CLabelMarkGap) + 2 * Sc(CLabelMarkRadius));
  end;
end;

procedure TCustomLabel.SetBlink(AValue: Boolean);
begin
  if FBlink <> AValue then
  begin
    FBlink := AValue;

    { 디자인타임에는 매니저에 등록하지 않는다 — IDE 폼 디자이너 위에서 라벨이 계속
      깜빡이면 작업에 방해된다. Blink 값 자체는 그대로 저장되어 .dfm 에 남는다. }
    if not (csDesigning in ComponentState) then
    begin
      if FBlink then
      begin
        if TBlinkManager.Instance <> nil then
        begin
          TBlinkManager.Instance.Register(Self);
        end;
      end
      else
      begin
        { Unregister 는 내부에서 BlinkTick(True) 를 호출해 보이는 상태로 되돌린다 —
          여기서 FBlinkHidden 을 별도로 복구할 필요가 없다는 그 사실에 의존한다. }
        if (TBlinkManager.Instance <> nil) and TBlinkManager.Instance.IsRegistered(Self) then
        begin
          TBlinkManager.Instance.Unregister(Self);
        end;
      end;
    end;

    Invalidate;
  end;
end;

function TCustomLabel.GetEllipsisPosition: TEllipsisPosition;
begin
  case FEllipsis of
    leEnd: Result := epEndEllipsis;
    lePath: Result := epPathEllipsis;
  else
    Result := epNone;
  end;
end;

procedure TCustomLabel.SetEllipsisPosition(AValue: TEllipsisPosition);
begin
  case AValue of
    epPathEllipsis: SetEllipsis(lePath);
    epEndEllipsis, epWordEllipsis: SetEllipsis(leEnd);
  else
    SetEllipsis(leNone);
  end;
end;

procedure TCustomLabel.SetEllipsis(AValue: TLabelEllipsis);
begin
  if FEllipsis <> AValue then
  begin
    FEllipsis := AValue;
    Invalidate;
  end;
end;

{ 글이 설 상자 — 그리는 쪽은 받은 상자의 세로 가운데에 놓으므로, 위·아래로 붙일 때는 상자를 글 높이로 줄여 준다 }
function TCustomLabel.PlaceText(const ABox: TRect; ATextHeight: Integer): TRect;
begin
  Result := ABox;
  if (ATextHeight <= 0) or (ATextHeight >= ABox.Height) then
  begin
    Exit;
  end;

  case FLayout of
    svaTop:    Result.Bottom := ABox.Top + ATextHeight;
    svaBottom: Result.Top := ABox.Bottom - ATextHeight;
  end;
end;

procedure TCustomLabel.SetLayout(AValue: TVertAlign);
begin
  if FLayout <> AValue then
  begin
    FLayout := AValue;
    Invalidate;
  end;
end;

procedure TCustomLabel.SetRequired(AValue: Boolean);
begin
  if FRequired <> AValue then
  begin
    FRequired := AValue;
    // 자동 크기의 폭이 이것에 달려 있다(별표 자리·태그를 뺀 글·줄바꿈) — 다시 재지 않으면 잘린다.
    AdjustBounds;
    Invalidate;
  end;
end;

procedure TCustomLabel.SetRequiredPosition(AValue: TRequiredPosition);
begin
  if FRequiredPosition <> AValue then
  begin
    FRequiredPosition := AValue;
    // 자동 크기의 폭이 이것에 달려 있다(별표 자리·태그를 뺀 글·줄바꿈) — 다시 재지 않으면 잘린다.
    AdjustBounds;
    Invalidate;
  end;
end;

procedure TCustomLabel.SetTransparent(AValue: Boolean);
begin
  if FTransparent <> AValue then
  begin
    FTransparent := AValue;
    if FTransparent then
      ControlStyle := ControlStyle - [csOpaque]
    else
      ControlStyle := ControlStyle + [csOpaque];
    Invalidate;
  end;
end;

procedure TCustomLabel.SetUseHtml(AValue: Boolean);
begin
  if FUseHtml <> AValue then
  begin
    FUseHtml := AValue;
    // 자동 크기의 폭이 이것에 달려 있다(별표 자리·태그를 뺀 글·줄바꿈) — 다시 재지 않으면 잘린다.
    AdjustBounds;
    Invalidate;
  end;
end;

procedure TCustomLabel.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap <> AValue then
  begin
    FWordWrap := AValue;
    // 자동 크기의 폭이 이것에 달려 있다(별표 자리·태그를 뺀 글·줄바꿈) — 다시 재지 않으면 잘린다.
    AdjustBounds;
    Invalidate;
  end;
end;

procedure TCustomLabel.BlinkTick(AVisible: Boolean);
begin
  { 광과민성 발작 예방 — "동작 줄이기"나 애니메이션 전역 스위치가 꺼져 있으면 매니저가
    틱을 보내도 실제로 숨기지 않고 항상 보이는 상태로 둔다. }
  if TAnimEngine.ReducedMotion or not TAnimEngine.GetEnabled then
  begin
    FBlinkHidden := False;
  end
  else
  begin
    FBlinkHidden := not AVisible;
  end;

  Invalidate;
end;

function TCustomLabel.UIARole: TUIARole;
begin
  Result := urText;
end;

function TCustomLabel.UIALabelTarget: TWinControl;
begin
  Result := FFocusControl;
end;

{ 주의: 액셀러레이터 <c>&</c> 는 뺀다 — 「출력 장치(&D)」를 그대로 주면 스크린리더가
  「출력 장치 앰퍼샌드 디」라고 읽는다. <c>ShowAccelChar</c> 가 꺼져 있으면 <c>&</c> 는
  문자 그대로 보이는 글자이므로 건드리지 않는다. }
function TCustomLabel.UIALabelText: string;
begin
  Result := GetLabelText;
  if FShowAccelChar then
  begin
    Result := StripHotkey(Result);
  end;
end;

function TCustomLabel.UIAName: string;
begin
  // ShowAccelChar 가 꺼져 있으면 & 는 화면에 보이는 글자다(UIALabelText 와 같은 판단).
  Result := GetLabelText;
  if FShowAccelChar then
  begin
    Result := UIACaptionName(GetLabelText);
  end;

  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomLabel.UIAValue: string;
begin
  Result := GetLabelText;
end;

function TCustomLabel.UIAPatterns: TUIAPatterns;
begin
  // 패턴 없음 — 라벨은 조작 대상이 아니다. 텍스트는 Name/Value 로 읽는다.
  Result := [];
end;

function TCustomLabel.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomLabel.UIAInvoke;
begin
  // 라벨은 Invoke 패턴 미지원 — 무동작.
end;

function TCustomLabel.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomLabel.UIAToggle;
begin
  // 라벨은 Toggle 패턴 미지원 — 무동작.
end;

function TCustomLabel.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomLabel.UIASetValue(const AValue: string);
begin
  // 라벨은 Value 패턴 쓰기 미지원 — 무동작.
end;

function TCustomLabel.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TCustomLabel.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

procedure TCustomLabel.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

procedure TCustomLabel.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 내부 요소 없음 — 무동작.
end;

function TCustomLabel.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCustomLabel.UIASelectSelf;
begin
  // 라벨은 선택 항목이 아니다 — 무동작.
end;

procedure TCustomLabel.UIAElementToggle(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

function TCustomLabel.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCustomLabel.UIARangeSetValue(const AValue: Double);
begin
  // 라벨은 RangeValue 패턴 미지원 — 무동작.
end;

function TCustomLabel.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCustomLabel.UIAExpandSelf(const AExpand: Boolean);
begin
  // 라벨은 ExpandCollapse 패턴 미지원 — 무동작.
end;

function TCustomLabel.WantsDesignFrame: Boolean;
begin
  { 다른 컨트롤이 제 안에 만든 라벨은 이름이 없다 - 디자이너에서 고를 수 있는 것만 }
  Result := Name <> '';
end;

function TCustomLinkLabel.WantsDesignFrame: Boolean;
begin
  Result := Name <> '';
end;

function TCustomLabel.GetLabelText: string;
begin
  Result := Caption;
end;

function TCustomLabel.ShownTextColor(out AColor: TColor): Boolean;
begin
  var LStyle := ResolvedStyle(if Enabled then ssNormal else ssDisabled);
  if Enabled and FFontColorChosen and FontColorCounts and not LStyle.FgOverChosen then
  begin
    AColor := Font.Color;
    Exit(True);
  end;

  var LTextColorDefault: TColor;
  if Enabled then
  begin
    LTextColorDefault := Theme('text');
  end
  else
  begin
    LTextColorDefault := Theme('text.secondary');
  end;

  if Enabled and FTransparent then
  begin
    KeepTextReadable(LStyle, ParentBgColor);
  end
  else
  if Enabled and (FColor <> clNone) and not LStyle.BgOverChosen then
  begin
    KeepTextReadable(LStyle, FColor);
  end;

  { 지정한 글자색은 앱의 스타일시트보다 먼저, 라벨 자신의 Style 보다는 나중이다 }
  if FTextColor <> clNone then
  begin
    LTextColorDefault := FTextColor;
    if not LStyle.FgOverChosen then
    begin
      LStyle.Fg := clNone;
      LStyle.FgToken := '';
    end;
  end;

  Result := ResolveStyleColor(LStyle.Fg, LTextColorDefault, AColor);
end;

type
  TDrawTextHook = procedure(var ARect: TRect; AFlags: Longint) of object;

function TCustomLabel.DrawsItsText: Boolean;
begin
  var Hook: TDrawTextHook := DoDrawText;
  Result := RealCodeAddress(TMethod(Hook).Code) <> RealCodeAddress(@TCustomLabel.DoDrawText);
end;

function TCustomLabel.DrawTextFlags: Longint;
begin
  Result := DT_EXPANDTABS;
  case FAlignment of
    taCenter: Result := Result or DT_CENTER;
    taRightJustify: Result := Result or DT_RIGHT;
  end;
  if FWordWrap then
    Result := Result or DT_WORDBREAK
  else if FEllipsis = lePath then
    Result := Result or DT_PATH_ELLIPSIS
  else if FEllipsis <> leNone then
    Result := Result or DT_END_ELLIPSIS;
end;

{ the canvas for DoDrawText: the font and color the label draws in, no background behind the letters }
procedure TCustomLabel.PrepareTextCanvas;
begin
  var Style := ResolvedStyle(if Enabled then ssNormal else ssDisabled);
  var Drawn := DrawnFont(Style, Font);
  try
    var Shown: TColor;
    if ShownTextColor(Shown) then
      Drawn.Color := Shown;
    Canvas.Font := Drawn;
  finally
    Drawn.Free;
  end;
  Canvas.Brush.Style := bsClear;
end;

procedure TCustomLabel.DoDrawText(var Rect: TRect; Flags: Longint);
begin
  var Text := GetLabelText;
  { an empty label has the height of a line }
  if (Flags and DT_CALCRECT <> 0) and ((Text = '') or (FShowAccelChar and (Text = '&'))) then
    Text := Text + ' ';
  if not FShowAccelChar then
    Flags := Flags or DT_NOPREFIX;
  Flags := DrawTextBiDiModeFlags(Flags);

  PrepareTextCanvas;
  Winapi.Windows.DrawText(Canvas.Handle, PChar(Text), Length(Text), Rect, Flags);
end;

procedure TCustomLabel.DrawOwnText;
begin
  DrawGdiOnFrame(PaintTarget, Canvas, ClientRect, True, procedure
    begin
      PrepareTextCanvas;
      var Box := ClientRect;
      if FLayout <> svaTop then
      begin
        var Measured := Box;
        DoDrawText(Measured, DrawTextFlags or DT_CALCRECT);
        var Room := Box.Height - Measured.Height;
        Box.Offset(0, if FLayout = svaBottom then Room else Room div 2);
      end;
      DoDrawText(Box, DrawTextFlags);
    end);
end;

procedure TCustomLabel.DoPaint;
const
  LBL_LEFT_PAD = CLabelMarkPad;   { 좌상단 별표(*) 공간 확보용 기본 왼쪽 여백 }
  MARK_GAP = CLabelMarkGap;       { 텍스트와 별표 사이 여백 }
  MARK_R = CLabelMarkRadius;      { 별표 반경 }
var
  LRect: TRect;
  LColor: TColor;
begin
  { 부모 창이 없어 미뤄 둔 자동 크기 맞춤 — 그릴 수 있으면 창이 있다. }
  if FAutoSizePending or (FMeasuredStyles <> AuthoredStyleGeneration) then
  begin
    FMeasuredStyles := AuthoredStyleGeneration;
    AdjustBounds;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  { 상태 산정 — 비활성/일반 }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  { 배경 — transparent 스타일이면 채우지 않음(미설정이면 Theme 폴백 = 회귀 0) }
  if not FTransparent then
  begin
    { 손으로 지정한 색이 있으면 그것이 이긴다 — 없으면(clNone) 스타일·테마를 따른다. }
    if (FColor <> clNone) and not LStyle.BgOverChosen then
    begin
      D2D.Clear(FColor);
    end
    else
    begin
      var LBgColor: TColor;
      if ResolveStyleColor(LStyle.Bg, Theme('bg'), LBgColor) then
      begin
        D2D.Clear(LBgColor);
      end;
    end;
  end;

  { 좌상단(*) 모드일 때만 왼쪽 여백을 둔다. 우상단/일반은 기본 여백(텍스트 원위치). }
  var LLeftPad := Sc(CLabelTextPad);
  if FRequired and (FRequiredPosition = rpLeftTop) then
  begin
    LLeftPad := Sc(LBL_LEFT_PAD);
  end
  else if LStyle.PadLeft >= 0 then
  begin
    { 스타일시트의 padding(좌우; 위아래는 글이 세로로 가운데에 놓이므로 쓰지 않는다) }
    LLeftPad := Sc(LStyle.PadLeft);
  end;

  { text-align: 속성(Alignment)을 정하지 않았을 때(기본 왼쪽)만 스타일시트가 이긴다 }
  var LAlignment := FAlignment;
  if (LStyle.TextAlign >= 0) and (FAlignment = taLeftJustify) then
  begin
    case LStyle.TextAlign of
      1: LAlignment := taCenter;
      2: LAlignment := taRightJustify;
    end;
  end;

  { 블링크로 숨김 상태여도 배경·테두리·필수(*) 표시는 그대로 두고 텍스트만 안 그린다 —
    컨트롤 전체가 사라졌다 나타나면 주변 레이아웃이 흔들리는 것처럼 보인다. }
  if ((GetLabelText <> '') or DrawsItsText) and not FBlinkHidden then
  begin
    LRect := ClientRect;

    { 글꼴 — <b>언제나</b> 캔버스에 얹는다. 스타일이 지정한 값이 있으면 그것이 이기고,
      없으면 컨트롤의 Font 가 그대로 간다.

      주의: 캔버스에 남은 글꼴에 기대면 안 된다. 그 글꼴은 컨트롤을 만들 때(InitD2D) 한 번
      세팅된 값이라, 앱이 나중에 Font 를 바꿔도 화면은 옛 글꼴 그대로다. 그래서 캐시된
      상태에 기대지 않고 매 프레임 확정한다. }
    var LFontStyle := Font.Style;
    if LStyle.FontStyleSet then
    begin
      LFontStyle := LStyle.FontStyle;
    end;

    D2D.SetFont(
      PickStr(LStyle.FontName, Font.Name),
      PickInt(LStyle.FontSize, Font.Size),
      fsBold in LFontStyle,
      fsItalic in LFontStyle);

    { 투명(transparent) 글자색이면 텍스트를 그리지 않는다 }
    if ShownTextColor(LColor) then
    begin
      if DrawsItsText then
      begin
        DrawOwnText;
      end
      else
      if FUseHtml then
      begin
        var LRich := RichTextRenderer;
        if LRich <> nil then
        begin
          { 주의: <b>여백을 <c>DrawTextRect</c> 와 <u>똑같이</u> 먹인다.</b> 아래 plain 경로는
            <c>LLeftPad</c> 를 좌우 양쪽에 넣는다 — 이쪽이 <c>LRect</c> 를 그대로 넘기면
            <b>같은 라벨인데 마크업이 있으면 글자가 4px 왼쪽에서</b> 시작해, plain 항목 이름 아래의
            HTML 설명만 왼쪽으로 삐져나와 보인다.
            주의: 한쪽만 맞추면 안 된다 — 오른쪽도 같이 줄어야 줄바꿈 자리가 plain 과 같아진다. }
          var LRichRect := LRect;

          LRichRect.Left := LRichRect.Left + LLeftPad;
          LRichRect.Right := LRichRect.Right - LLeftPad;

          var LRichStyle := RichTextStyle(LColor, Font.Name, Font.Size, SLang('system.font.mono'));
          if FLayout <> svaCenter then
          begin
            LRichRect := PlaceText(LRichRect, RichTextSize(GetLabelText, LRichRect.Width, LRichStyle, CurrentPPI).cy);
          end;

          LRich.Draw(D2D, GetLabelText, LRichRect, LRichStyle);
        end;
      end
      else
      begin
        { 말줄임 — 줄바꿈이 켜져 있으면 그쪽이 이기므로 손대지 않는다.
          주의: 가운데 생략은 DWrite 에 없어 글자를 직접 줄인다. 못 줄이면(구분자 없음·너무 좁음)
            PathEllipsisText 가 빈 문자열을 돌려주고, 그때는 뒤쪽 말줄임으로 넘어간다. }
        var LText := DisplayCaption;
        var LTrim := not FWordWrap and (FEllipsis <> leNone);

        if LTrim and (FEllipsis = lePath) then
        begin
          { DrawTextRect 는 좌우 양쪽에 APadding 을 먹인다 — 잴 때도 같은 폭을 써야 한다. }
          var LPathText := PathEllipsisText(LText, LRect.Width - 2 * LLeftPad);
          if LPathText <> '' then
          begin
            LText := LPathText;
            LTrim := False;
          end;
        end;

        if FLayout <> svaCenter then
        begin
          var LTextHeight := if LTrim then D2D.TextHeight(LText) else
            D2D.TextHeightForWidth(LText, LRect.Width - 2 * LLeftPad);
          LRect := PlaceText(LRect, LTextHeight);
        end;

        D2D.DrawTextRect(LRect, LText, LAlignment, LColor, 1.0, LLeftPad, LTrim, fsUnderline in LFontStyle,
          fsStrikeOut in LFontStyle);
      end;
    end;
  end;

  { 필수 입력 표시 — 텍스트 기준 좌상단/우상단에 별표(*)를 도형으로 그린다.
    텍스트와 여백(MARK_GAP)을 두고, y 는 라벨 상단 기준(위첨자). 색은 테마 토큰. }
  if FRequired then
  begin
    var LMarkColor := Theme('required.mark');
    var LMarkCX: Integer;
    if FRequiredPosition = rpRightTop then
    begin
      { 주의: 그린 글을 그린 글꼴로 재고, 정렬에 맞춘 글의 끝에 붙인다 — 원문(& 포함)을 캔버스에 남은 글꼴로 재고
        왼쪽 기준으로만 놓으면 오른쪽·가운데 정렬에서 별표가 글 한가운데에 놓였고, 깜박여 글을 안 그리는 틈에는
        옛 글꼴로 재어 별표가 튀었다. }
      var LFontStyle := Font.Style;
      if LStyle.FontStyleSet then
      begin
        LFontStyle := LStyle.FontStyle;
      end;

      D2D.SetFont(PickStr(LStyle.FontName, Font.Name), PickInt(LStyle.FontSize, Font.Size),
        fsBold in LFontStyle, fsItalic in LFontStyle);
      var LTextW := D2D.TextWidth(DisplayCaption);
      if LTextW > ClientWidth - 2 * LLeftPad then
      begin
        LTextW := ClientWidth - 2 * LLeftPad;
      end;

      var LTextX := LLeftPad;
      case LAlignment of
        taRightJustify:
          LTextX := ClientWidth - LLeftPad - LTextW;
        taCenter:
          LTextX := (ClientWidth - LTextW) div 2;
      end;

      LMarkCX := LTextX + LTextW + Sc(MARK_GAP) + Sc(MARK_R);
    end
    else
    begin
      LMarkCX := Sc(MARK_R) + 1;
    end;
    D2D.DrawAsterisk(LMarkCX, Sc(MARK_R) + Sc(2), Sc(MARK_R), LMarkColor);
  end;

  D2D.EndDraw;
end;

{$ENDREGION}

{$REGION 'TLinkLabel'}

function TCustomLinkLabel.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TCustomLinkLabel.Create(AOwner: TComponent);
begin
  inherited;

  // 자식을 담지 않는 리프 컨트롤 — 컨테이너 취급(WS_EX_CONTROLPARENT) 방지.
  ControlStyle := ControlStyle - [csAcceptsControls];
  { 주의: <b>TabStop 을 켠다.</b> 링크는 <b>누르는 물건</b>이고 upInvoke 를 광고한다 — 끄면
    키보드만 쓰는 사용자가 링크를 한 개도 따라갈 수 없다. 웹의 <c>&lt;a&gt;</c> 도 탭으로 간다. }
  TabStop := True;
  Cursor := crHandPoint;
  Width := 100;
  Height := 17;
end;

procedure TCustomLinkLabel.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LColor: TColor;
begin
  { 상태 산정 — 비활성 > 호버 > 일반 }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if FHot then
  begin
    LState := ssHover;
  end;

  var LStyle := ResolvedStyle(LState);

  { 윈도우드 컨트롤은 자기 배경을 스스로 칠해야 한다(csOpaque → VCL 이 배경을 지우지 않음).
    그래픽 컨트롤 시절의 '부모가 비쳐 보이는' 외형을 부모 배경색으로 재현한다. }
  D2D.Clear(ParentBgColor);

  { 배경 — 스타일 미지정이면 채우지 않음(위의 부모색이 그대로 = 회귀 0) }
  StyleFillBox(ClientRect, LStyle, STYLE_TRANSPARENT);

  { 글자색 — 상태 전환 중이면 이전 상태 색과 섞는다(링크에 마우스를 올리면 색이 흐른다). }
  LColor := LinkColorForState(LState);
  if StateBlend < 1 then
  begin
    LColor := BlendStateColor(LinkColorForState(PrevVisualState), LColor);
  end;

  { 폰트/색 스타일 적용(미지정 시 기존 유지) }
  StyleApplyFont(LStyle);

  var LDraw: Boolean;
  var LTextCol := StyleTextColor(LStyle, LColor, LDraw);
  if LDraw then
  begin
    D2D.DrawTextRect(ClientRect, Caption, FAlignment, LTextCol);
  end;

  { 포커스 — 버튼과 같은 표시(글자색 점선). 탭으로 닿게 해 놓고 표시가 없으면
    어디에 있는지 알 수 없어 탭을 켠 뜻이 없다. }
  if Focused and Enabled then
  begin
    var LInset := MulDiv(1, CurrentPPI, 96);
    D2D.DrawFocusRect(Rect(ClientRect.Left + LInset, ClientRect.Top + LInset,
      ClientRect.Right - LInset, ClientRect.Bottom - LInset), LTextCol, 0.55);
  end;
end;

procedure TCustomLinkLabel.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  { 링크는 Enter·Space 로 따라간다 — 마우스 클릭과 같은 경로(Click)를 탄다. }
  if Enabled and ((AKey = VK_RETURN) or (AKey = VK_SPACE)) then
  begin
    AKey := 0;
    { 누르고 있는 키의 반복으로는 거듭 열지 않는다 }
    if not Vcl.Base.Controls.KeyIsRepeated then
    begin
      Click;
    end;
  end;
end;

procedure TCustomLinkLabel.Click;
begin
  { 주의: 문서대로 OnClick 을 먼저 부르고 주소도 연다 — 둘 중 하나만 하면 기록용으로 OnClick 을 단 앱에서 링크가
    더는 열리지 않았다. 열지 않으려면 URL 을 비운다. }
  DispatchControlClick(Self, FOnClick);

  if (FURL <> '') and IsSafeLinkTarget(FURL) then
  begin
    System.ShellExecute.ShellOpen(FURL);
  end;
end;

procedure TCustomLinkLabel.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  FHot := True;
  ChangeVisualState(ssHover);
  Invalidate;
end;

procedure TCustomLinkLabel.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  FHot := False;
  ChangeVisualState(ssNormal);
  Invalidate;
end;

function TCustomLinkLabel.UIARole: TUIARole;
begin
  // TUIARole 에 하이퍼링크 역할이 없어 버튼으로 노출한다(클릭 가능 = Invoke).
  Result := urButton;
end;

function TCustomLinkLabel.UIAName: string;
begin
  Result := Caption;

  if Result = '' then
  begin
    Result := FURL;
  end;

  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomLinkLabel.UIAValue: string;
begin
  Result := FURL;
end;

function TCustomLinkLabel.UIAPatterns: TUIAPatterns;
begin
  Result := [upInvoke];
end;

function TCustomLinkLabel.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomLinkLabel.UIAInvoke;
begin
  // 실제 클릭 경로(TControl.Click override)와 동일하게 디스패치.
  if Enabled then
  begin
    Click;
  end;
end;

function TCustomLinkLabel.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomLinkLabel.UIAToggle;
begin
  // 링크는 Toggle 패턴 미지원 — 무동작.
end;

function TCustomLinkLabel.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomLinkLabel.UIASetValue(const AValue: string);
begin
  // 링크는 Value 패턴 쓰기 미지원 — 무동작.
end;

function TCustomLinkLabel.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TCustomLinkLabel.UIAElementInvoke(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TCustomLinkLabel.UIAElementSelect(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TCustomLinkLabel.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TCustomLinkLabel.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCustomLinkLabel.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomLinkLabel.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCustomLinkLabel.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
  Result.ReadOnly := True;
end;

procedure TCustomLinkLabel.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCustomLinkLabel.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCustomLinkLabel.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'THelpLabel'}

constructor THelpLabel.Create(AOwner: TComponent);
begin
  inherited;

  FHelpKind := hkUrl;
  Caption := SRes(@SCommonHelp);
end;

function THelpLabel.IsLabelCaptionStored: Boolean;
begin
  Result := inherited IsLabelCaptionStored and ((Caption <> SRes(@SCommonHelp)) or (csAncestor in ComponentState));
end;

function THelpLabel.ResolvedTarget: string;
begin
  case FHelpKind of
    hkUrl, hkExternalBrowser:
      Result := URL;
    hkLocalFile:
      Result := FFilePath;
    hkInternal:
      begin
        Result := FTopic;
        if Result = '' then
        begin
          Result := FFilePath;
        end;
      end;
  else
    Result := '';
  end;

  { 상대 파일 경로는 실행 파일 폴더 기준 — 작업 폴더는 실행 방식에 따라 달라 믿을 수 없다. }
  if (FHelpKind in [hkLocalFile, hkInternal]) and (Result <> '') and (FTopic = '')
    and not TPath.IsPathRooted(Result) then
  begin
    Result := TPath.Combine(TPath.GetDirectoryName(ParamStr(0)), Result);
  end;
end;

procedure THelpLabel.Click;
begin
  var LTarget := ResolvedTarget;

  { 앱이 먼저다 — 처리했다고 하면 여기서 끝. }
  var LDone := False;
  if Assigned(FOnBeforeOpen) then
  begin
    FOnBeforeOpen(Self, FHelpKind, LTarget, LDone);
  end;

  if LDone then
  begin
    Exit;
  end;

  case FHelpKind of
    hkUrl:
      inherited;   // OnClick 을 부르고 URL 을 기본 브라우저로
    hkLocalFile:
      begin
        if LTarget <> '' then
        begin
          System.ShellExecute.ShellOpen(LTarget);
        end;
      end;
    hkExternalBrowser:
      begin
        if not IsSafeLinkTarget(LTarget) then
        begin
          Exit;
        end;

        { 주의: 주소는 따옴표로 싸서 인자 하나로 넘긴다 — 그대로 이어 붙이면 주소 안의 따옴표·빈칸이 브라우저 옵션으로
          읽힐 수 있다. }
        if FBrowser <> '' then
        begin
          System.ShellExecute.ShellOpen(FBrowser, '"' + LTarget.Replace('"', '%22') + '"');
        end
        else
        begin
          System.ShellExecute.ShellOpen(LTarget);
        end;
      end;
    hkInternal:
      begin
        { 주의: 자리만 둔다 — 앱이 OnBeforeOpen 에서 창을 띄운다. 조용히 아무 일도 안 하면 「눌렀는데 왜 안 열리나」가
          되므로 디버그 빌드에서는 알린다. }
        ODS(llDebug, SRes(@SLabelsHelpKindInternalFormat),
          [Name, LTarget]);
      end;
  end;
end;

{$ENDREGION}

var
  LabelsResStrings: array[0..0] of TResStringItem;

initialization
  LabelsResStrings[0].Res := @SLabelsHelpKindInternalFormat; LabelsResStrings[0].Name := 'SLabelsHelpKindInternalFormat';
  RegisterLangStrings('Vcl.Labels', LabelsResStrings);
  { 주의: <b>필드 없는 라벨을 <c>.dfm</c> 에서 되살리려면 등록이 필요하다.</b>
    <c>TReader</c> 는 컴포넌트 클래스를 두 갈래로 찾는다:
      ① 폼의 <b>published 필드 타입</b>(<c>lblTitle: TLabel</c>) — 이름표가 필요 없다
      ② <c>GetClass('TLabel')</c> — <c>RegisterClass</c> 로 등록된 것만
    장식용 라벨은 대개 필드를 두지 않으므로 ①이 없다. 그래도 <b>같은 폼에 TLabel
    필드가 하나라도 있으면</b> ①로 해결돼 문제가 드러나지 않는다 — 그래서 이 결함은
    <b>필드가 하나도 없는 폼에서만</b> 터진다.

    등록이 없으면 그런 폼은 만드는 순간 <c>EClassNotFound: Class TLabel not found</c> 로
    죽는다(예: <c>SCStockChart.UI.ChartConfigDlg.dfm</c>).

    주의: <c>RegisterComponents</c>(디자인타임 팔레트 등록)는 <c>RegisterClass</c> 를 부르지
    않는다 — 팔레트에 있다고 <c>GetClass</c> 로 찾히지 않는다. }
  RegisterClasses([TLabel, TLinkLabel, THelpLabel]);

finalization
  UnregisterLangStrings(LabelsResStrings);

end.
