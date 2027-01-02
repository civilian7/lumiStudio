unit Vcl.Edit;

// TCustomEdit - abstract base of the single-line edit rendered directly with D2D. It implements IAccessibleControl to
//   provide UIA Value/Edit semantics to the whole edit family (TEdit/MaskEdit/SpinEdit/ButtonEdit and so on)
//   (virtual methods - descendants specialize them with override as needed).
// TEdit - the concrete descendant of TCustomEdit (no extra behavior).
// Supports caret/selection/clipboard/inline Korean IME composition/horizontal scrolling/MaxLength/ReadOnly/
// PasswordChar/Placeholder. Based on the platform common TCustomControl + TD2DCanvas + Theme.

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.Imm,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Color,
  Vcl.StdCtrls,
  Vcl.Controls,
  Vcl.Ime,
  Vcl.Direct2D,
  Vcl.EditMenu,
  Vcl.ControlEvents,
  Vcl.InputStyle,
  Vcl.Style,
  System.Decimals,
  System.Async,          { IAliveToken - UAF guard for scheduled callbacks }
  Vcl.BalloonTip,
  Vcl.Themes,
  Vcl.EditMessages,   { Messages of the Win32 edit (EM_SETSEL ...) }
  Vcl.EditTarget,     { IEditTarget - so that standard editing can be commanded from outside }
  Vcl.UIAProvider,
  Vcl.UITypes;
{$ENDREGION}

type
  /// <summary>Requirements to pass when showing the virtual keyboard.</summary>
  /// <remarks>
  ///   Warning: holds only primitive values, not the keyboard component's types (layout and language enumerations).
  ///   Those types are in an upper package (FBControls.Widgets), so referencing them here would make the lower
  ///   package pull in the upper one and invert the package hierarchy (the build then fails with
  ///   "FBControls already contains unit 'System.Hangul'").
  /// </remarks>
  TVirtualKeyboardOptions = record
    /// <summary>Maximum number of characters that can be entered. 0 means unlimited.</summary>
    MaxLength: Integer;
    /// <summary>Password character. #0 shows the text normally.</summary>
    PasswordChar: Char;
    /// <summary>Whether the field takes only numbers. If true the keyboard opens as a number pad.</summary>
    NumbersOnly: Boolean;
    /// <summary>Keyboard window width (logical). 0 means the keyboard's default.</summary>
    Width: Integer;
    /// <summary>Keyboard window height (logical). 0 means the keyboard's default.</summary>
    Height: Integer;
  end;

  /// <summary>Function that shows the virtual keyboard modally to edit a string.</summary>
  /// <returns>True if confirmed, and <paramref name="AText"/> is updated. False if cancelled.</returns>
  TVirtualKeyboardShowProc = function(var AText: string;
    const AOptions: TVirtualKeyboardOptions): Boolean;

/// <summary>Registers the virtual keyboard implementation. The keyboard unit calls it in its own
/// <c>initialization</c>.</summary>
/// <param name="AProc">Function that shows the modal keyboard. nil unregisters.</param>
/// <remarks>
///   Warning: this exists to invert the dependency direction. If the edit (lower package) called the keyboard
///   (upper package) directly, the upper units would be dragged into the lower package and break the package layout.
///   Instead the upper one registers itself, and the lower one uses it only when something is registered.
///   With nothing registered, <c>ShowKeyboard</c> silently returns False.
/// </remarks>
procedure RegisterVirtualKeyboard(AProc: TVirtualKeyboardShowProc);

type
  /// <summary>When to show the virtual keyboard.</summary>
  TEditKeyboardMode = (
    /// <summary>Not used (default). Existing behavior unchanged.</summary>
    ekmNone,
    /// <summary>Shown only when the keyboard button inside the control is pressed.</summary>
    ekmButton,
    /// <summary>Shown as soon as focus is received (kiosks, touch terminals).</summary>
    ekmFocus
  );

  /// <summary>Special keys the edit takes for itself.</summary>
  /// <remarks>
  ///   Warning: the VCL sends Enter and Esc to the form's default/cancel button first (<c>CM_DIALOGKEY</c>).
  ///   So those keys never arrive at the edit's <c>OnKeyDown</c> - a handler is set and nothing happens, and the
  ///   cause is hard to find. Putting a key here blocks that interception and lets it come down to <c>KeyDown</c>.
  /// </remarks>
  TEditSpecialKey = (
    /// <summary>The edit handles Enter (it is not sent to the form's default button).</summary>
    eskReturn,
    /// <summary>The edit handles Esc (it is not sent to the form's cancel button).</summary>
    eskEscape,
    /// <summary>The edit handles Tab (it is not sent to the form's next control) - for places such as cell editors where
/// Tab means "next cell".</summary>
    eskTab
  );
  /// <summary>Special keys the edit handles itself instead of the form (set of <see cref="TEditSpecialKey"/>).</summary>
  TEditSpecialKeys = set of TEditSpecialKey;

  /// <summary>When and how far to trim the leading and trailing spaces of the input field.</summary>
  /// <remarks>
  ///   Warning: trimming happens when focus is lost (<c>DoExit</c>). Touching the text while typing makes the
  ///   cursor jump and intercepts the input of someone who typed a space and is about to type the next character.
  ///   <para>Warning: why it is needed: leading and trailing spaces that came in by pasting or typing are invisible
  ///   but make a different value in comparison, search and saving. They are a common cause of "I entered the same
  ///   thing but it is not found", and looking at the screen never reveals it.</para>
  ///   <para>Warning: the default is <c>etrNone</c> - behavior is unchanged. Some fields give spaces meaning
  ///   (format strings, separator input), so turning it on is the user's decision.</para>
  /// </remarks>
  TEditTrim = (
    /// <summary>No trimming (default). Left as typed.</summary>
    etrNone,
    /// <summary>Removes leading spaces only.</summary>
    etrLeft,
    /// <summary>Removes trailing spaces only.</summary>
    etrRight,
    /// <summary>Removes both.</summary>
    etrAll
  );

  /// <summary>
  ///   Common base of the single-line editor drawn with D2D. What goes on the palette is <see cref="TEdit"/>, and
  ///   the descendants (spin, mask, button edit, search box) share this class.
  /// </summary>
  /// <remarks>
  ///   <para>Handles IME composition directly - to see characters not yet committed, look at
  ///   <c>TextWithComposition</c> instead of <c>Text</c>.</para>
  ///   <para>Background and text colors come from the theme. If <c>Color</c> or <c>Font.Color</c> is set it is drawn
  ///   in that color (same as Delphi), and if the app's CSS gives a color, that one wins. <c>clWindow</c> and
  ///   <c>clWindowText</c> are Delphi's defaults, so they count as not set.</para>
  /// </remarks>
  TCustomEdit = class(TCustomControl, IAccessibleControl, IErrorState, IEditTarget, IEditMessageTarget, IUndoTarget, IValidatable)
  private
    type
      TEditUndoRec = record
        FBefore: string;
        FCaretBefore: Integer;
        FAnchorBefore: Integer;   { The other end of the selected position - restored together with the selection on undo. -1 if none }
      end;
  protected
    { Warning: code scheduled on the queue may run after this control is destroyed - pass the token along
      (TAsync.PostAlive) so that it then touches nothing. }
    FAlive: IAliveToken;
    FText: string;
    FCaret: Integer;          // caret position (0..Length(FText))
    FSelAnchor: Integer;      // selection anchor (-1=none)
    FScrollX: Single;         // horizontal scroll (px)
    FCaretOn: Boolean;        // blink display state
    FReadOnly: Boolean;
    FByProgram: Boolean;       { SelText or EM_REPLACESEL is changing the text - allowed even when read only }
    FMaxLength: Integer;      // 0=unlimited
    FAutoTab: Boolean;
    FPasswordChar: Char;      // #0=normal

    { Virtual keyboard }
    FKeyboardMode: TEditKeyboardMode;
    FKeyboardWidth: Integer;
    FKeyboardHeight: Integer;
    FKeyboardHover: Boolean;
    { Warning: reentrancy guard. ekmFocus shows a modal when focus is received, and when the modal closes, focus
      returns and it opens again - it would open endlessly. }
    FKeyboardShowing: Boolean;
    FPlaceholder: string;
    { Placeholder after the constructor chain ends (AfterConstruction) - with this value it is not written to the form file. }
    FDefaultPlaceholder: string;
    FRestoring: Boolean;
    FRuleError: string;       // what SetRuleError wrote into ErrorText
    FErrorText: string;       // error state if not empty - border in the error color + reason shown as a hint
    { The app's original hint, kept while the error overwrites the hint - restored when the error is cleared. }
    FSavedHint: string;
    FSavedParentShowHint: Boolean;
    FSavedShowHint: Boolean;
    FHintSaved: Boolean;
    FRequired: Boolean;       // required input - border in the required.border color
    FMinLength: Integer;      // 0=no limit. Checked only when not empty
    FPattern: string;         // regular expression. Checked only when not empty
    FPatternError: string;    // reason for a Pattern violation. Empty uses the default text
    FRule: string;            // named rule (System.ValidationRules). Checked only when not empty
    FOnValidate: TValidateInputEvent;
    FStandalone: Boolean;     // draws the outline when used standalone
    FBorderLine: TBorderLineStyle;   // outline style (default blsSolid)
    FLineBefore: TBorderLineStyle;   // what BorderStyle := bsNone removed
    FOEMConvert: Boolean;     // Delphi compatibility - value only stored
    FMouseSel: Boolean;       // selecting by mouse drag
    FImeComp: string;         // string being composed (GCS_COMPSTR)
    { in FImeComp: the input method's cursor, and the part being converted }
    FImeCursor: Integer;
    FImeTarget: Integer;
    FImeTargetLength: Integer;
    FLangKey: string;         // localization key (when set, Placeholder is filled with SLang)
    FLeftMargin: Integer;     // extra margin left of the text (96 DPI logical value)
    FModified: Boolean;       // whether a user edit happened
    { Previous value of the UIA value change notification - the baseline to avoid sending the same value again.
      Warning: holds UIAValue, not Text (follows the hidden value of password descendants as is). }
    FUIAValueLast: string;
    FRightMargin: Integer;    // extra margin right of the text (96 DPI logical value)
    FShowClearButton: Boolean;
    FSearchIcon: Boolean;
    FSpecialKeys: TEditSpecialKeys;   // keys handled directly without losing them to the form (Enter, Esc)
    FTrim: TEditTrim;        // how far to trim leading and trailing spaces when focus is lost
    FAutoPopupMenu: Boolean;   // whether to show the standard edit menu when PopupMenu is not assigned
    FClearHover: Boolean;      // whether the mouse is over the clear (X) button - for the background hover effect
    FMouseInside: Boolean;     // whether the mouse is inside the control area - condition for showing the clear button
    FBalloon: TBalloonTip;   // warning balloon for missing required input (D2D layered, non-intrusive)
    FCharCase: TEditCharCase;
    FNumbersOnly: Boolean;
    { Position where a decimal point or a leading sign was typed into a numbers-only field. Digits typed on from there
      are not accepted }
    FRefused: Boolean;
    FRefusedText: string;
    FRefusedCaret: Integer;
    FUndoStack: TList<TEditUndoRec>;
    { The text UndoEdit restores. Recorded when the person starts editing }
    FBeforeText: string;
    FBeforeKept: Boolean;
    FBeforeModified: Boolean;
    FUserChanges: Integer;
    FRedoStack: TList<TEditUndoRec>;
    FLastUndoWasSingleChar: Boolean;
    FLastUndoCaretAfter: Integer;
    FAlignment: TAlignment;
    FAutoSelect: Boolean;
    FImeMode: TImeMode;
    /// Input context detached by imDisable (for restoring). 0 means nothing was detached.
    FImeSavedContext: HIMC;
    FHideSelection: Boolean;

    FOnChange: TNotifyEvent;
    FOnCompositionChange: TNotifyEvent;
    FOnSelect: TNotifyEvent;

    /// <summary>
    ///   Called when the IME composition string changes (and when composition ends).
    ///   Raises <see cref="OnCompositionChange"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: descendant controls should override this method rather than intercept the event - assigning the
    ///   published event in the constructor keeps the app from using it.
    ///   When overriding, be sure to call <c>inherited</c> so the app's handler still works.
    /// </remarks>
    procedure DoCompositionChange; virtual;
    /// <summary>Whether there is no more room to type - asked by <see cref="AutoTab"/>.</summary>
    function IsFilled: Boolean; virtual;
    /// <summary>The characters the input method is composing. Empty string if none.</summary>
    property Composition: string read FImeComp;

    function  GetImeComposing: Boolean;
    function  GetTextWithComposition: string;
    { Overridden by descendants that look different without focus (negative numbers in parentheses and so on) }
    function  ShownText: string; virtual;
    { The text copy and cut put on the clipboard. By default the selected text as is }
    function  ClipboardText: string; virtual;
    { Adjusts the text color last (negative number color and so on). By default unchanged }
    procedure AdjustTextColor(AState: TControlStyleState; var AColor: TColor); virtual;
    { Inserts text that came from the clipboard. A numbers-only field does not accept text that would become a
      different number, and tells why }
    procedure PasteText(const AText: string); virtual;
    { Whether a character typed into a numbers-only field was rejected - decimal point and sign, and digits typed
      after them }
    function  RefuseTyped(AChar: Char): Boolean;
    { X where a position in the text lands (from the start of the text). Descendants that lay out characters to fit
      cells override it together with PosAtX, TextLeft and DrawShownText }
    function  MeasureUpTo(const AStr: string; ACount: Integer): Single; virtual;
    procedure DrawShownText(const AText: string; AX, AY: Single; const AColor: TColorArgb); virtual;
    /// <summary>
    ///   Position of the caret moved one character to the left. Skips emoji (surrogate pairs) and combining
    ///   characters as a whole.
    /// </summary>
    /// <param name="APos">Current caret position (0-based).</param>
    /// <returns>New caret position. 0 if already at the start.</returns>
    /// <remarks>
    ///   Warning: stepping back one UTF-16 code unit with <c>Dec(FCaret)</c> puts the caret in the middle of an
    ///   emoji. Pressing Backspace then deletes only half and leaves a broken character.
    /// </remarks>
    function  PrevCaretPos(APos: Integer): Integer;
    /// <summary>Position of the caret moved one character to the right (the opposite direction of
/// <see cref="PrevCaretPos"/>).</summary>
    function  NextCaretPos(APos: Integer): Integer;
    function  DisplayText: string;       // for display, with the composition string inserted at the caret position
    function  DisplayCaret: Integer;     // caret position in the display string
    function  EffectiveAlignment: TAlignment;
    function  TextLeft: Single; virtual; // text start X (scroll applied)
    function  PosAtX(X: Single): Integer; virtual;
    function  SelLo: Integer;
    function  SelHi: Integer;
    function  HasSel: Boolean;
    { Only deletes the selected text - the undo record and notifications are the caller's job }
    procedure DeleteSelection; virtual;
    /// <summary>
    ///   The value of <see cref="Text"/>. Overridden only by editors where it differs from the visible text
    ///   (<c>FText</c>) (blank positions of a mask) - then the caret and selection are positions in the visible text.
    /// </summary>
    function  GetTextValue: string; virtual;
    /// <summary>The text to show when a value is set - the opposite of <see cref="GetTextValue"/>.</summary>
    function  ShownTextOf(const AValue: string): string; virtual;
    /// <summary>The position to continue typing from after a value is set.</summary>
    function  TypingEnd: Integer; virtual;
    /// <summary>Without a selection, deletes from the caret to the previous (next) word start. With a selection,
/// deletes the selection (Ctrl+Backspace/Delete).</summary>
    procedure DeleteWord(AForward: Boolean);
    procedure InsertStr(const AStr: string);
    procedure PushUndo(ALenInserted: Integer);
    { Replaces the whole text by a user action (clear button, trimming spaces on leave) - records it for undo, sets
      the modified flag and goes through DoChange. Differs from assigning Text in code (which raises only OnChange
      and empties undo). }
    procedure ReplaceTextByUser(const AValue: string);
    function  ProcessChar(var AChar: Char; APos: Integer): Boolean; virtual;
    procedure Deselect;
    { IEditMessageTarget: the messages of Win32's edit control (Vcl.EditMessages) }
    function  MessageText: string; virtual;
    procedure SetMessageText(const AValue: string); virtual;
    function  GetModified: Boolean;
    procedure SetModified(AValue: Boolean);
    function  GetMaxLength: Integer;
    procedure SetMaxLength(AValue: Integer);
    function  GetPasswordChar: Char;
    procedure SetPasswordChar(AValue: Char);
    function  GetTextHint: string;
    procedure SetTextHint(const AValue: string);
    function  GetMargins: TPoint;
    procedure SetMargins(ALeft, ARight: Integer);
    function  IsMultiLine: Boolean;
    function  RowCount: Integer;
    function  RowStart(ARow: Integer): Integer;
    function  RowLength(ARow: Integer): Integer;
    function  RowOfOffset(AOffset: Integer): Integer;
    procedure ScrollRows(AColumns, ARows: Integer);
    function  RowsInView: Integer;
    procedure PrepareMeasuring;
    procedure MoveCaret(ANew: Integer; AExtend: Boolean);
    procedure EnsureCaretVisible;
    procedure DoChange; virtual;
    { Writes a fault the field found itself (range, expression, digit count) into ErrorText. Does not overwrite an
      error the app wrote }
    procedure SetRuleError(const AError: string);
    procedure ClearRuleError;
    { Tells why with a sound and a balloon. Does not stop the user's hands }
    procedure TellReason(const AText: string);
    property Balloon: TBalloonTip read FBalloon;
    property  RuleError: string read FRuleError;
    { Undo or Redo is restoring the text }
    property  Restoring: Boolean read FRestoring;
    { Delphi's: the text changed - fires OnChange. A ported edit overrides it. }
    procedure Change; virtual;
    { Only changes the text on screen - notifying is the caller's job }
    procedure AssignText(const AValue: string);
    { Called right before the person edits: if this is the first edit since arriving at this field, records the current
      text as what UndoEdit restores }
    procedure RememberBefore; virtual;
    { Wraps places where the person changes the value but Text is assigned, such as picking from a list - so that the
      text to restore is not forgotten }
    procedure BeginUserChange;
    procedure EndUserChange;
    property BeforeKept: Boolean read FBeforeKept;
    property BeforeText: string read FBeforeText;
    { The program changed Text. Unlike a person's edit (DoChange), Modified is not set }
    procedure TextAssigned; virtual;
    procedure NotifyChange;
    procedure DoSelect; virtual;
    /// <summary>Height of a text line used for vertical centering. Independent of the content and never returns 0.</summary>
    /// <remarks>The purpose is that drawing and the IME composition position use the same value.</remarks>
    function  TextLineHeight: Integer;
    procedure UpdateImePosition;
    function  GetImeStr(AType: DWORD): string; virtual;
    function  GetSelStart: Integer;
    function  GetSelLength: Integer;
    procedure SetText(const AValue: string);
    procedure SetReadOnly(AValue: Boolean);
    procedure SetSelText(const AValue: string);
    procedure SetPlaceholder(const AValue: string);
    procedure SetSelStart(AValue: Integer);
    procedure SetSelLength(AValue: Integer);
    procedure SetLangKey(const AValue: string);
    procedure SetErrorText(const AValue: string);
    procedure ChangeRestored;
    { IErrorState - the setters already exist, so only the getters are added. }
    function  GetErrorText: string;
  public
    /// <summary>False for a password, <c>NumbersOnly</c> and <c>imDisable</c>; the input method is off while such a
    /// field has the focus.</summary>
    function TakesComposedText: Boolean; override;
    procedure EndComposition(AKeeps: Boolean); override;
    procedure DefaultHandler(var AMessage); override;
    /// <summary>Commits what was being typed as a value (without OnExit). See
/// <see cref="TControl.FinishEdit"/>.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>Reverts what was edited since arriving at this field to how it was before. See
/// <see cref="TControl.UndoEdit"/>.</summary>
    function UndoEdit: Boolean; override;
    function TellWayBack(const AHint: string): Boolean; override;
    procedure KeepEdit; override;
    function ArrowsLeave: Boolean; override;
    /// <summary>Gives Enter and Esc received through <see cref="SpecialKeys"/> back to the form if nobody used them.</summary>
    function GivesKeyBack(AKey: Word): Boolean; override;
    function  EditsWithKey(AKey: Word; AShift: TShiftState): Boolean; override;
    /// <summary>
    ///   Evaluates the declared rules (<c>Required</c>, <c>MinLength</c>, <c>Pattern</c>) and <c>OnValidate</c> in
    ///   turn (<c>IValidatable</c>). Does not show an error - only judges.
    /// </summary>
    /// <param name="AError">Reason for failure. A complete sentence with the item name in front.</param>
    /// <returns>True if it passes.</returns>
    function  ValidateInput(out AError: string): Boolean; virtual;
  protected
    /// <summary>
    ///   Delphi <c>OEMConvert</c> - the value is only stored. It is an old setting that round-trips typed characters
    ///   through the OEM code page, and a Unicode input field has no counterpart.
    /// </summary>
    property OEMConvert: Boolean read FOEMConvert write FOEMConvert default False;
    /// <summary>The selected text - read by <see cref="SelText"/> and <see cref="GetSelTextBuf"/>. Descendants may
/// override it to change it (same as Delphi).</summary>
    /// <remarks>Copy and cut use the field's text as is, not this.</remarks>
    function  GetSelText: string; virtual;
    procedure SetRequired(AValue: Boolean);
    /// <summary>Decides the item name put in front of validation messages. In order: label, Placeholder, Name.</summary>
    function  ValidationDisplayName: string;
    procedure SetStandalone(AValue: Boolean);
    procedure SetBorderLine(const AValue: TBorderLineStyle);
    function  GetBorderStyle: TBorderStyle;
    procedure SetBorderStyle(const AValue: TBorderStyle);
    procedure SetLeftMargin(AValue: Integer);
    procedure SetRightMargin(AValue: Integer);
    procedure SetAlignment(AValue: TAlignment);
    procedure SetShowClearButton(AValue: Boolean);
    procedure SetSearchIcon(AValue: Boolean);
    procedure SetKeyboardMode(AValue: TEditKeyboardMode);
    { A balloon pointing at this field. Does not move focus and disappears by itself after AMilliseconds }
    procedure ShowWarning(const AText: string; AMilliseconds: Integer);
    procedure HideRequiredWarning;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;
    procedure WMSetFocus(var AMsg: TWMSetFocus); message WM_SETFOCUS;
    procedure WMKillFocus(var AMsg: TWMKillFocus); message WM_KILLFOCUS;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoubleClick(X, Y: Single); override;
    { Selects the word at the double-clicked position. Fields where one value looks like several words override it }
    procedure SelectWordAt(APos: Integer); virtual;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
    procedure WMSize(var AMsg: TWMSize); message WM_SIZE;
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>Applies the mode again when the user changes the keyboard layout.</summary>
    /// <remarks>
    ///   Warning: without this, the state this field requires is lost after a Korean-to-English switch (when the
    ///   input method changes, the conversion state also switches to that of the new one).
    /// </remarks>
    procedure WMInputLangChange(var AMsg: TMessage); message WM_INPUTLANGCHANGE;
    procedure WMImeStartComposition(var AMsg: TMessage); message WM_IME_STARTCOMPOSITION;
    procedure WMImeComposition(var AMsg: TMessage); message WM_IME_COMPOSITION;
    procedure WMImeEndComposition(var AMsg: TMessage); message WM_IME_ENDCOMPOSITION;
    procedure WMImeChar(var AMsg: TMessage); message WM_IME_CHAR;
    procedure WMImeRequest(var AMsg: TMessage); message WM_IME_REQUEST;
    procedure WMContextMenu(var AMsg: TWMContextMenu); message WM_CONTEXTMENU;

    /// <summary>Whether the user can edit the content now - the single source of the edit prohibition check.</summary>
    /// <remarks>
    ///   Warning: typing, pasting, deleting, caret display, the clear button and the edit menu all look at this one.
    ///   A descendant that has a "cannot edit now" state besides <c>ReadOnly</c> only needs to override this and
    ///   everything follows (for example a combo that only picks from a list). If each checked <c>ReadOnly</c>
    ///   separately, some path would be missed and leave a hole where editing works only there.
    /// </remarks>
    function  IsReadOnly: Boolean; virtual;

    /// <summary>The commands to enable now in the standard edit menu.</summary>
    /// <remarks>
    ///   Descendants override it to remove or add commands (for example to forbid pasting in a value based editor).
    /// </remarks>
    function  EditMenuCommands: TEditMenuCommands; virtual;
    /// <summary>Executes the command chosen in the standard edit menu.</summary>
    procedure ExecEditMenuCommand(ACommand: TEditMenuCommand); virtual;

    function  GetEditContentRect: TRect; virtual;   // extension point for the text/caret content area
    /// <summary>Rectangle of the clear (X) button. Hit testing, hover and rendering all use this one.</summary>
    function  ClearButtonRect: TRect;
    /// <summary>
    ///   Whether to place the clear (X) button on the left. Default False (right).
    ///   Descendants whose value is right aligned (TSpinEdit and so on) return True so the X does not cover numbers.
    /// </summary>
    function  ClearButtonOnLeft: Boolean; virtual;
    /// <summary>Whether the virtual keyboard button should be shown now.</summary>
    function  CanShowKeyboardButton: Boolean; virtual;
    /// <summary>Rectangle of the virtual keyboard button (left of the clear button).</summary>
    function  KeyboardButtonRect: TRect;
    /// <summary>Width the keyboard button takes from the content area. 0 if not visible.</summary>
    function  KeyboardButtonWidth: Integer;
    /// <summary>Condition for showing the clear button (enabled, has text, not read only or disabled).</summary>
    function  CanShowClearButton: Boolean; virtual;
    /// <summary>Width of the control's own button reserved on the right (px). Default 0. Descendants with their own
    /// right button (ButtonEdit/SpinEdit and so on) override it. The clear button is placed left of this area.</summary>
    function  RightReservedWidth: Integer; virtual;
    /// <summary>
    ///   The right edge of the selection background that paints the whole field (<see cref="SelectionFillsField"/>).
    /// </summary>
    /// <remarks>
    ///   Warning: do not use <c>RightReservedWidth</c> as is - it includes the margin between the text and the
    ///   button, so a band that wide is left unpainted.
    ///   Warning: the default is the reserved width as is. Descendants with a button override it to subtract only
    ///   the button width.
    /// </remarks>
    function  SelectionRightEdge: Integer; virtual;
    /// <summary>Number of pixels (device px at the current DPI) that overlays (button backgrounds, separators and so on)
    ///   must be inset so they do not cover the border line when the standalone outer border is drawn. Returns 0
    ///   when the border is not shown (Standalone=False).</summary>
    function  FrameInset: Integer;
    function ColorGoesOverStyle: Boolean; override;
    function IsDefaultColor(AValue: TColor): Boolean; override;
    function PaintsChosenText: Boolean; override;
    { Puts the given Color and Font.Color into the theme color slots }
    procedure ApplyOwnColors(AState: TControlStyleState; var AStyle: TResolvedStyle);
    /// <summary>Thickness of the outer border to be drawn now (device px). 0 when the border is not shown.</summary>
    /// <remarks>
    ///   Warning: this is the single source that makes <c>Paint</c> and <see cref="FrameInset"/> see the same value.
    ///   The focus border is thicker (1 to 2 px), so computing only the inset thinner would let the button
    ///   background cover the border.
    /// </remarks>
    function  FrameBorderWidth: Single;
    /// <summary>Corner radius of the standalone outer border (device px). Returns 0 when the border is not shown or
    ///   is rectangular (radius 0).</summary>
    function  FrameRadius: Integer;
    /// <summary>Called at the end of DoPaintD2D (right before the frame closes). Override it when a subclass draws
    ///   overlays such as buttons or spins within the same D2D session. The default does nothing.</summary>
    procedure PaintOverlay(AD2D: TD2DCanvas); virtual;
    /// <summary>
    ///   Whether to paint the selection background over the whole input field instead of the text width. Default
    ///   False.
    /// </summary>
    /// <remarks>
    ///   Warning: a hook for controls without typing (list-only combos). In such a control a selection does not mean
    ///   "part of the text is selected" but "this field is the current target", so Windows also inverts the whole
    ///   field. Painting only the text width makes it look like an editable field.
    /// </remarks>
    function  SelectionFillsField: Boolean; virtual;
    /// <summary>
    ///   Whether to draw the basic text (including placeholder, selection and caret) in the field. Default True.
    /// </summary>
    /// <remarks>
    ///   Warning: a hook for controls that show the field content as a picture (color swatch or line style combos
    ///   and so on). When it returns False, <see cref="DoPaintD2D"/> skips the text section entirely and only calls
    ///   <see cref="PaintOverlay"/> - draw there directly in the same D2D session.
    ///   Covering the text after drawing it lets the text underneath peek out if the covering rectangle is even
    ///   slightly off.
    /// </remarks>
    function  PaintsText: Boolean; virtual;
    /// <summary>Whether to draw the selection background. Default <c>True</c>.</summary>
    /// <remarks>
    ///   Warning: a control without typing has no such thing as "selected characters". A list-only combo does
    ///   <c>SelectAll</c> on every value change (because of the caret and type-ahead), and that selection shows on
    ///   screen as a blue word, looking as if the user had selected text - meaningless in a field that cannot be
    ///   edited.
    ///   Warning: this does not remove the selection itself - caret position and type-ahead use that value.
    ///   It only turns off what is visible.
    /// </remarks>
    function  ShowsSelectionBg: Boolean; virtual;
    /// <summary>
    ///   Whether to write <see cref="Text"/> to the form file. By default only when not empty.
    /// </summary>
    /// <returns>True if it is to be written.</returns>
    /// <remarks>
    ///   Descendants whose text comes from another property (a spin's <c>Value</c>, the items of a fixed list combo)
    ///   override it to False - writing the same value twice lets one overwrite the other depending on read order.
    /// </remarks>
    function  IsTextStored: Boolean; virtual;
    /// <summary>
    ///   Whether to write <see cref="Placeholder"/> to the form file - not written if it is the text set by the
    ///   constructor or filled by <see cref="LangKey"/>.
    /// </summary>
    /// <returns>True if it is to be written.</returns>
    /// <remarks>
    ///   Warning: placeholders are screen text. Saving what the constructor put in would bake the text of the
    ///   language at save time into the form file, and it would stay even after changing the language.
    /// </remarks>
    function  IsPlaceholderStored: Boolean;
    procedure ApplyDensity(ADensity: TDensity); override;
    procedure ApplyLanguage; override;
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintEditD2D(ACanvas: TD2DCanvas);
    /// <summary>Applies the current <see cref="ImeMode"/> to the window (on focus entry and layout change).</summary>
    procedure CommitVisibleComposition;
    { Trims leading and trailing spaces according to TrimMode }
    procedure TrimText;
    procedure ApplyImeMode;
    procedure SetImeMode(AValue: TImeMode);
    procedure SetIme(AWindow: HWND); overload; override;
    procedure ResetIme(AWindow: HWND); overload; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>Text baseline (px from the top) - used by the platform designer to align text lines. It is that of the
/// vertically centered line, as in Paint.</summary>
    function TextBaseline: Single; override;
    /// <summary>Records the placeholder after the constructor chain ends as the default - see
/// <see cref="IsPlaceholderStored"/>.</summary>
    procedure AfterConstruction; override;
    destructor Destroy; override;

    /// <summary>The input field's proper place is <c>Text</c>.</summary>
    function SetDisplayText(const AValue: string): Boolean; override;

    /// <summary>Whether an IME composition is in progress. While composing there are characters not yet reflected in
    ///   <see cref="Text"/>.</summary>
    property ImeComposing: Boolean read GetImeComposing;
    /// <summary>
    ///   Cancels the IME composition in progress and empties the composition string. Call it right before hiding or
    ///   reusing the editor mid composition.
    /// </summary>
    /// <remarks>
    ///   Warning: if you hide it with <c>Visible := False</c> without calling this, <c>WM_IME_ENDCOMPOSITION</c> does
    ///   not arrive, the composition string remains, and a reused editor draws it again as an afterimage in the next
    ///   session. If you need the committed text, read <c>TextWithComposition</c> before this call.
    /// </remarks>
    procedure CancelComposition;
    /// <summary>
    ///   The committed text with the IME composition string in progress added. Exactly what is visible on screen.
    /// </summary>
    property TextWithComposition: string read GetTextWithComposition;

    /// <summary>Shows the virtual keyboard now. Works regardless of <c>KeyboardMode</c>.</summary>
    /// <returns>True if confirmed with Enter and <c>Text</c> was updated.</returns>
    /// <remarks>
    ///   Use it to open the keyboard from outside the control, such as from a menu or toolbar button.
    ///   If <c>ReadOnly</c>, disabled or already shown, does nothing and returns False.
    /// </remarks>
    function ShowKeyboard: Boolean;
    /// <summary>Shows the standard edit menu (cut, copy, paste...) at screen coordinates.</summary>
    /// <param name="AScreenPos">Screen coordinates where the menu is placed.</param>
    /// <remarks>
    ///   Works regardless of <c>AutoPopupMenu</c> - use it to open the same menu from outside the control, such as
    ///   from a toolbar button.
    /// </remarks>
    procedure ShowEditMenu(const AScreenPos: TPoint);
    /// <summary>
    ///   Raised when the IME composition string changes. Also raised once when composition ends.
    /// </summary>
    /// <remarks>
    ///   Warning: the meaning of <c>OnChange</c> was deliberately not changed - raising <c>OnChange</c> during
    ///   composition would make every consumer (filters, validation, DB updates) react to uncommitted characters.
    ///   Only those that must react to composition subscribe to this event.
    /// </remarks>
    property OnCompositionChange: TNotifyEvent read FOnCompositionChange write FOnCompositionChange;

    /// <summary>Area where the text and caret are actually drawn (control local coordinates).</summary>
    /// <remarks>
    ///   Warning: use it when a control containing this edit must draw text in the same place (for example TSearchBox
    ///   draws it itself when not editing). Recomputing the margins outside drifts silently when density, DPI or the
    ///   presence of buttons changes.
    /// </remarks>
    function ContentRect: TRect;
    { where the search icon is drawn (empty when SearchIcon is off) }
    function SearchIconRect: TRect;
    /// <summary>Public wrapper of GetEditContentRect for tests.</summary>
    function TestContentRect: TRect;
    /// <summary>Public wrapper of TextLeft for tests.</summary>
    function TestTextLeft: Single;

    /// <summary>
    ///   Clears all the text (same as SetText('')). Value based descendants (TSpinEdit and so on) override it to
    ///   return to the default value, because an "empty string" is not a valid state for them.
    /// </summary>
    procedure Clear; virtual;
    /// <summary>Selects all the text.</summary>
    procedure SelectAll;
    /// <summary>Copies the selection to the clipboard. Does nothing without a selection.</summary>
    procedure CopyToClipboard; virtual;
    /// <summary>
    ///   Cuts the selection to the clipboard. If <c>ReadOnly</c>, only copies.
    /// </summary>
    procedure CutToClipboard; virtual;
    /// <summary>
    ///   Inserts the clipboard text at the caret position. Does nothing if <c>ReadOnly</c>.
    /// </summary>
    /// <remarks>Line breaks and <c>MaxLength</c> cut what goes in.</remarks>
    procedure PasteFromClipboard;
    // IEditTarget - used when toolbars and menus command standard editing on the focused control.
    /// <summary>True when there is selected text and not <c>ReadOnly</c>.</summary>
    function  CanCut: Boolean;
    /// <summary>True if there is selected text.</summary>
    function  CanCopy: Boolean;
    /// <summary>True when not <c>ReadOnly</c> and the clipboard has Unicode text.</summary>
    function  CanPaste: Boolean;
    /// <summary>True when there is selected text and not <c>ReadOnly</c>.</summary>
    function  CanDelete: Boolean;
    /// <summary>True if there is at least one character.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Calls <see cref="CutToClipboard"/>.</summary>
    procedure EditCut;
    /// <summary>Calls <see cref="CopyToClipboard"/>.</summary>
    procedure EditCopy;
    /// <summary>Calls <see cref="PasteFromClipboard"/>.</summary>
    procedure EditPaste;
    /// <summary>Deletes the selected characters (the clipboard is not touched).</summary>
    procedure EditDelete;
    /// <summary>Calls <c>SelectAll</c>.</summary>
    procedure EditSelectAll;

    /// <summary>Deletes the selected text (same as the VCL). Does nothing if nothing is selected.</summary>
    procedure ClearSelection;
    /// <summary>Puts the selected text into <c>ABuffer</c> (<c>ABufSize</c> characters including the final #0). Returns
/// the number of characters put.</summary>
    function  GetSelTextBuf(ABuffer: PChar; ABufSize: Integer): Integer;
    procedure SetSelTextBuf(ABuffer: PChar);
    /// <summary>Selects from <c>AStart</c> to <c>AEnd</c>. The caret is at <c>AEnd</c> - to have it in front, pass them
/// reversed. If the two are equal only the caret moves (EM_SETSEL).</summary>
    procedure SelectRange(AStart, AEnd: Integer);
    /// <summary>Replaces the selected text with <c>AText</c>. Without a selection inserts at the caret position. Changes
/// even when read only, and can be undone (EM_REPLACESEL).</summary>
    procedure ReplaceSelection(const AText: string);
    /// <summary>Position of the first visible character (EM_GETFIRSTVISIBLELINE).</summary>
    function  FirstVisible: Integer;
    /// <summary>Scrolls so that the caret is visible (EM_SCROLLCARET).</summary>
    procedure ScrollCaretIntoView;
    /// <summary>Top left point of a character position, relative to the control (EM_POSFROMCHAR).</summary>
    function  OffsetToPoint(AOffset: Integer): TPoint;
    /// <summary>Character position closest to the point (EM_CHARFROMPOS).</summary>
    function  PointToOffset(const APoint: TPoint): Integer;
    /// <summary>Area where the text is visible, relative to the control (EM_GETRECT).</summary>
    function  TextArea: TRect;
    /// <summary>Passes the string through the ProcessChar filter one character at a time and inserts it at the current
/// caret position. Ignored when ReadOnly. The common input path of pasting, IME commit and tests.</summary>
    procedure InsertText(const AStr: string); virtual;
    /// <summary>Recomputes the editing area. Because it is D2D's own layout, what it actually does is make the caret
/// visible and invalidate; it exists for Win32 EM_SETRECT compatibility.</summary>
    procedure UpdateEditRect;
    /// <summary>Undoes the last edit action. Does nothing if there is no step to undo.</summary>
    procedure Undo;
    /// <summary>Redoes the undone action. Does nothing if there is no step to redo.</summary>
    procedure Redo;
    /// <summary>True if Undo is possible.</summary>
    function  CanUndo: Boolean;
    /// <summary>True if Redo is possible.</summary>
    function  CanRedo: Boolean;
    /// <summary>Calls <see cref="Undo"/> (<c>IUndoTarget</c>).</summary>
    procedure EditUndo;
    /// <summary>Calls <see cref="Redo"/> (<c>IUndoTarget</c>).</summary>
    procedure EditRedo;
    /// <summary>Resets both the undo and redo stacks.</summary>
    procedure ClearUndo;

    /// <summary>Shows a short warning balloon when a required input is empty. A validation API that the form or dialog
    ///   calls explicitly at submit (confirm) time, not on focus leaving.</summary>
    procedure ShowRequiredWarning;

    // IAccessibleControl - inherited in common by the edit family (TEdit/MaskEdit/SpinEdit/ButtonEdit and so on).
    // Being virtual, descendants can specialize role, value and patterns with override as needed.
    function  UIARole: TUIARole; virtual;
    function  UIAName: string; virtual;
    function  UIAValue: string; virtual;
    function  UIAPatterns: TUIAPatterns; virtual;
    function  UIAEnabled: Boolean; virtual;
    procedure UIAInvoke; virtual;
    function  UIAToggleState: TUIAToggle; virtual;
    procedure UIAToggle; virtual;
    function  UIAReadOnly: Boolean; virtual;
    procedure UIASetValue(const AValue: string); virtual;
    function  UIAElements: TUIAElements; virtual;
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean); virtual;
    function  UIASelected: Boolean; virtual;
    procedure UIASelectSelf; virtual;
    procedure UIAElementToggle(const AId: Integer); virtual;
    function  UIARange: TUIARange; virtual;
    procedure UIARangeSetValue(const AValue: Double); virtual;
    function  UIAExpanded: Boolean; virtual;
    procedure UIAExpandSelf(const AExpand: Boolean); virtual;

    /// <summary>Selection start position (0-based character index). Setting it clears the selection and moves the
/// caret.</summary>
    property SelStart: Integer read GetSelStart write SetSelStart;
    /// <summary>Selection length (number of characters). 0 or less clears the selection; a positive value extends the
/// selection from SelStart.</summary>
    property SelLength: Integer read GetSelLength write SetSelLength;
    /// <summary>The selected text. Setting a value replaces the selection (without one, inserts at the caret
    /// position).</summary>
    property SelText: string read GetSelText write SetSelText;
    /// <summary>Currently selected text (alias of SelText, Win32 TEdit compatibility).</summary>
    property SelectedText: string read GetSelText;
    /// <summary>Whether a user edit happened. True on edit, reset to False when SetText replaces the text.
    ///   It is pure runtime state, so it stays public.</summary>
    property Modified: Boolean read FModified write FModified;
    /// <summary>Placeholder text (alias of Placeholder, Win32 TEdit compatibility). Since it shares the same field as
    ///   Placeholder, it stays public to avoid streaming it twice.</summary>
    /// <remarks>
    ///   Warning: this name cannot be used in the form file - use <c>Placeholder</c>.
    ///   It is not published, so streaming does not find it, and the symptom is not "Property does not exist" but an
    ///   Access violation while creating the form, so which property caused it does not show (it is hard to narrow
    ///   down without removing properties one by one).
    ///   Assigning it in code works, of course.
    /// </remarks>
    property TextHint: string read FPlaceholder write SetPlaceholder;
  published
    property EnterAction;
    /// <summary>
    ///   The text being edited. Assigning it returns <see cref="Modified"/> to False.
    /// </summary>
    /// <remarks>
    ///   Warning: during IME composition it holds only the committed part. If you need exactly what is visible, see
    ///   <see cref="TextWithComposition"/>.
    ///   <para>Warning: this property hides <c>TControl.Text</c> - rare among platform controls (other controls use
    ///   <c>CMTextChanged</c>). The reason for hiding here is that this is an editor: there are twenty-odd places
    ///   where caret, selection and undo modify <c>FText</c> in place with <c>Delete</c>/<c>Insert</c>, and turning
    ///   those into window text (<c>WM_SETTEXT</c>) would bring <c>CM_TEXTCHANGED</c> back on every typed
    ///   character, with the risk of overwriting the caret, selection and undo record being edited. What would be
    ///   gained (action captions, the <c>AddControl</c> path) is not used by an editor, so it is not worth the
    ///   cost.</para>
    ///   <para>Know the price: this text cannot be read or written through <c>TControl(X).Text</c>. Always handle it
    ///   through <c>TCustomEdit.Text</c>.</para>
    /// </remarks>
    property Text: string read GetTextValue write SetText stored IsTextStored;
    /// <summary>If True, read only - caret, selection and copy work, but typing and pasting are blocked.</summary>
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    /// <summary>Maximum number of characters that can be entered. 0 (default) means no limit.</summary>
    property MaxLength: Integer read FMaxLength write FMaxLength default 0;
    /// <summary>
    ///   Goes to the next input field without Enter once <c>MaxLength</c> is typed (for a masked field, once the
    ///   whole mask is filled). Default False.
    /// </summary>
    /// <remarks>Only when digits and Latin letters are typed. For Korean it does not move on, because it cannot be
    /// known whether the last character is still composing or finished.</remarks>
    property AutoTab: Boolean read FAutoTab write FAutoTab default False;
    /// <summary>
    ///   Password masking character. <c>#0</c> (default) does not mask.
    /// </summary>
    /// <remarks>Even when masked, <see cref="Text"/> returns the original as it is.</remarks>
    property PasswordChar: Char read FPasswordChar write SetPasswordChar default #0;
    /// <summary>Placeholder shown in faint text when empty. Visible even with focus until text is typed.</summary>
    property Placeholder: string read FPlaceholder write SetPlaceholder stored IsPlaceholderStored;
    /// <summary>
    ///   Reason for a validation failure. If not empty this field is in the error state: the border turns the error
    ///   color and hovering the mouse shows this text as a hint.
    /// </summary>
    /// <remarks>
    ///   Warning: the point is that the state stays on screen. The <c>TValidator</c> balloon shows once and
    ///   disappears, so a user who looked at another field and came back cannot tell which field was the problem.
    ///   <para>Clearing it is the caller's job - it is not emptied automatically because the value was fixed.
    ///   Usually all are emptied when validating again and only the failed fields are filled.</para>
    ///   <para>Warning: when on together with <see cref="Required"/>, the error wins - both speak through the border
    ///   color, and what the user needs to know now is not "required" but "what is wrong".</para>
    /// </remarks>
    property ErrorText: string read FErrorText write SetErrorText;
    /// <summary>If True, a required input item - the border is shown in the theme token 'required.border' color (kept
/// even with a value and while focused - focus shows through thickness).</summary>
    /// <remarks>
    ///   <c>TCustomForm.ValidateInputs</c> reads this value at save time to catch blank fields.
    ///   The item name in the message comes from the caption of the <c>TLabel</c> that points to this field with
    ///   <c>FocusControl</c>, otherwise from <c>Placeholder</c>, otherwise from the component name.
    /// </remarks>
    property Required: Boolean read FRequired write SetRequired default False;
    /// <summary>Minimum number of characters required when not empty. 0 (default) means no check.</summary>
    /// <remarks>An empty value is <see cref="Required"/>'s job - with only this on an optional field, it can be left
    /// blank.</remarks>
    property MinLength: Integer read FMinLength write FMinLength default 0;
    /// <summary>Regular expression the value must match when not empty (a containment test, not a full match - write the
/// anchors <c>^…$</c> yourself).</summary>
    /// <remarks>Warning: if the expression is wrong, validation is treated as failed and the reason carries the
    /// expression error - passing silently would leave you unaware that the rule is dead.</remarks>
    property Pattern: string read FPattern write FPattern;
    /// <summary>Reason shown when <see cref="Pattern"/> is violated. Empty shows "형식이 맞지 않습니다".</summary>
    property PatternError: string read FPatternError write FPatternError;
    /// <summary>
    ///   Named validation rule - built in <c>email</c>, <c>url</c>, <c>digits</c>, <c>integer</c>, <c>number</c>;
    ///   business numbers (<c>bizno</c>, <c>resident</c>, <c>phone</c>...) are added when
    ///   <c>SCBusiness.Validate</c> is in uses.
    ///   A range is appended like <c>integer:1..100</c>.
    /// </summary>
    /// <remarks>Empty values are not judged (<see cref="Required"/>'s job). An unknown name is treated as a
    /// failure.</remarks>
    property Rule: string read FRule write FRule;
    /// <summary>
    ///   App rule. Called after the declared rules (<c>Required</c>, <c>MinLength</c>, <c>Pattern</c>) pass.
    ///   Filling <c>AError</c> means failure.
    /// </summary>
    property OnValidate: TValidateInputEvent read FOnValidate write FOnValidate;
    /// <summary>Whether it is used standalone. If True it draws its own outline (False when embedded in a
/// container).</summary>
    property Standalone: Boolean read FStandalone write SetStandalone default True;
    /// <summary>Extra margin left of the text (logical value at 96 DPI). On screen it grows by the current
/// scale.</summary>
    property LeftMargin: Integer read FLeftMargin write SetLeftMargin default 0;
    /// <summary>Extra margin right of the text (logical value at 96 DPI). On screen it grows by the current
/// scale.</summary>
    property RightMargin: Integer read FRightMargin write SetRightMargin default 0;
    /// <summary>Localization key. When set, Placeholder is filled with the SLang(key) result and updated automatically
/// when the language changes.</summary>
    property LangKey: string read FLangKey write SetLangKey;
    /// <summary>Whether to force typed characters to upper or lower case. By default left as is.</summary>
    property CharCase: TEditCharCase read FCharCase write FCharCase default ecNormal;
    /// <summary>If True only digits are accepted. Used for numbers you do not calculate with, such as postal codes and
    ///   phone numbers. For amounts and quantities <c>TNumberEdit</c> is the right one.</summary>
    /// <remarks>Separators of pasted numbers (010-1234-5678, 123-45-67890) and thousands commas are removed. Text that
    ///   would become a different number if removed (1234.50, -5) is not accepted at all, and the reason is shown in
    ///   a balloon.</remarks>
    property NumbersOnly: Boolean read FNumbersOnly write FNumbersOnly default False;
    /// <summary>Text alignment. taLeftJustify (default)/taRightJustify/taCenter. When the full text width exceeds the
/// content width it behaves like left alignment (the caret is followed by scrolling).</summary>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary>Selects all the text when focus enters (default True). Entering by mouse press puts the caret where
/// pressed.</summary>
    property AutoSelect: Boolean read FAutoSelect write FAutoSelect default True;

    /// <summary>
    ///   Input method state to set when focus is received. Default <c>imDontCare</c> (not touched).
    /// </summary>
    /// <remarks>
    ///   Set <c>imDisable</c> for fields where composed characters never come in, such as IDs and emails, and
    ///   <c>imOpen</c> for fields where native language input is natural, such as names and addresses.
    ///
    ///   Warning: <c>imOpen</c> applies only when a CJK input method is active - on English Windows it does nothing
    ///   (see <see cref="Vcl.Ime"/>).
    /// </remarks>
    property ImeMode: TImeMode read FImeMode write SetImeMode default imDontCare;
    /// <summary>If True (default), the selection is hidden without focus.</summary>
    property HideSelection: Boolean read FHideSelection write FHideSelection default True;
    /// <summary>
    ///   Outline style (default blsSolid). Drawn only when Standalone=True.
    ///   With blsSolid it renders pixel identical to the existing solid outline, and with blsUnderline,
    ///   blsFocusAccent and so on the shared renderer handles that style.
    /// </summary>
    property BorderLine: TBorderLineStyle read FBorderLine write SetBorderLine default blsSolid;
    /// <summary>
    ///   Delphi's <c>BorderStyle</c> - whether there is an outline (<c>bsSingle</c>, <c>bsNone</c>). It is another
    ///   face of <see cref="BorderLine"/>, so only that one is written to the form file. <c>bsNone</c> becomes
    ///   <c>blsNone</c>, and <c>bsSingle</c> returns to the line there was before.
    /// </summary>
    property BorderStyle: TBorderStyle read GetBorderStyle write SetBorderStyle stored False;
    /// <summary>Whether to show the clear (X) button. When True (default), there is text and it is not ReadOnly or
    /// Disabled, an X is rendered on the right (left of the descendant control's own button) and clicking it clears
    /// the text.</summary>
    property ShowClearButton: Boolean read FShowClearButton write SetShowClearButton default True;
    /// <summary>a search field's magnifier at the left, the text after it (default False)</summary>
    property SearchIcon: Boolean read FSearchIcon write SetSearchIcon default False;
    /// <summary>
    ///   Special keys the edit handles itself instead of passing to the form. The default is the empty set (VCL
    ///   default behavior).
    /// </summary>
    /// <remarks>
    ///   Warning: with <c>eskReturn</c>, Enter comes to <c>OnKeyDown</c> instead of going to the form's default
    ///   button (such as Order or OK). Use it where the field must use Enter itself, such as one that shows a list or
    ///   autocomplete. To take Esc only while a popup is up, add and remove <c>eskEscape</c> when opening and closing
    ///   - leaving it in all the time keeps Esc from closing the dialog.
    ///   If the form's <c>KeyEntry</c> is on and <c>OnKeyDown</c> did not use the key (did not set <c>Key</c> to 0 and
    ///   did not move focus), the form handles it as Enter or Esc of an ordinary field. If off, it ends there.
    /// </remarks>
    property SpecialKeys: TEditSpecialKeys read FSpecialKeys write FSpecialKeys default [];
    /// <summary>How far to trim leading and trailing spaces when focus is lost. Default <c>etrNone</c> (no
/// trimming).</summary>
    /// <remarks>
    ///   Warning: it is not touched while typing - the cursor would jump, and it would intercept the input of someone
    ///   who typed a space and is about to type the next character. It trims once, in <c>DoExit</c>.
    ///   <para>Warning: writes to <c>Text</c> only when the value actually changed, so that <c>OnChange</c> does not
    ///   fire for nothing every time focus moves.</para>
    ///   <para>Warning: some fields give spaces meaning (separator or format string input), so the default is
    ///   off.</para>
    /// </remarks>
    property TrimMode: TEditTrim read FTrim write FTrim default etrNone;
    /// <summary>
    ///   Whether right click shows the standard edit menu (undo, cut, copy, paste, delete, select all).
    ///   Default True.
    /// </summary>
    /// <remarks>
    ///   Warning: if <c>PopupMenu</c> is set, that one wins - the default menu must not take over a menu the app
    ///   chose. To remove the menu entirely, set this to False.
    /// </remarks>
    property AutoPopupMenu: Boolean read FAutoPopupMenu write FAutoPopupMenu default True;
    property PopupMenu;

    /// <summary>When to show the virtual keyboard. Default <c>ekmNone</c> (not used).</summary>
    /// <remarks>
    ///   <para>For touch terminals, kiosks and POS without a physical keyboard. When on, it shows
    ///   <see cref="TVirtualKeyboard"/> modally and applies to <c>Text</c> only a value confirmed with Enter
    ///   (closing with ESC keeps the original value).</para>
    ///
    ///   <para>Warning: it does not open when <c>ReadOnly</c> or disabled - to avoid the contradiction of editing
    ///   being possible with the keyboard while direct input is blocked.</para>
    /// </remarks>
    property KeyboardMode: TEditKeyboardMode read FKeyboardMode write SetKeyboardMode default ekmNone;
    /// <summary>Width of the virtual keyboard window (logical). 0 means the keyboard's default.</summary>
    property KeyboardWidth: Integer read FKeyboardWidth write FKeyboardWidth default 0;
    /// <summary>Height of the virtual keyboard window (logical). 0 means the keyboard's default.</summary>
    property KeyboardHeight: Integer read FKeyboardHeight write FKeyboardHeight default 0;
    /// <summary>
    ///   Background color. If not set it is the theme's and is not written to the form file.
    /// </summary>
    /// <remarks>The order relative to <c>Style</c> and CSS is in <see cref="TCustomControl.ChosenBackground"/>.</remarks>
    property Color;
    /// <summary>Text font. Applied by <c>SetFont</c> of <c>BeginD2DPaint</c>.</summary>
    property Font;
    /// <summary>
    ///   Raised when the text changes. It comes from both user input and code assignment.
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>Raised when the selection range changes.</summary>
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
    property OnKeyDown;
    property OnKeyPress;
    property OnEnter;
    property OnExit;
  end;

  /// <summary>One line of text: <c>Text</c>, <c>OnChange</c>, <c>Placeholder</c>, <c>PasswordChar</c>, <c>Required</c>. For numbers use <c>TNumberEdit</c>, not this with <c>StrToInt</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TEdit = class(TCustomEdit)
  end;

/// <summary>Reads a number typed by a person in the locale's notation. Thousands separators must be at every three
/// digits.</summary>
/// <param name="APlaces">Number of decimal places accepted. Trailing zeros are not counted.</param>
/// <param name="AError">Why it cannot be accepted.</param>
/// <returns>True if the number fits these decimal places as is. It does not round.</returns>
function ReadTypedNumber(const AText: string; APlaces: Integer; out AValue: TDecimal; out AError: string): Boolean;
/// <summary>Reason shown when there are more decimals than the decimal places.</summary>
function TooManyDecimals(APlaces: Integer): string;
/// <summary>Reason shown when the number is out of range. A side that is not set is an empty string.</summary>
function OutsideRange(const AMin, AMax: string): string;
/// <summary>Reason shown when more digits are typed than the field holds.</summary>
function TooManyDigits(ADigits: Integer): string;

implementation

{$REGION 'uses'}
uses
  Vcl.Canvas,
  System.SysUtils,
  System.Math,
  System.RegularExpressions,
  Vcl.Clipbrd,
  Vcl.StyleBridge,
  System.Lang,
  Vcl.Svg,
  Vcl.Labels,         { TLabel.CaptionFor — 검증 문구의 항목 이름 }
  System.ValidationRules,
  Vcl.UIAutomation;   { UIA_ValueValuePropertyId — 값 변경 통지 }
{$ENDREGION}

var
  { 등록된 가상 키보드 구현. 상위 패키지가 링크되면 채워지고, 아니면 nil 로 남는다. }
  GVirtualKeyboardShow: TVirtualKeyboardShowProc = nil;

procedure RegisterVirtualKeyboard(AProc: TVirtualKeyboardShowProc);
begin
  GVirtualKeyboardShow := AProc;
end;

const
  CClearBtnW = 18;   // ShowClearButton 우측 X 버튼 폭(px)
  { the search icon's size (96 DPI pixels) }
  CSearchIconSize = 14;
  { 에디트가 태어나는 글자 크기(pt) — .dfm 으로 읽은 에디트가 쓰는 크기이기도 하다(ApplyDensity 참조). }
  CEditFontSize = 10;
  { 까닭을 말풍선으로 보이는 시간(ms) }
  CReasonTime = 4000;

{$REGION 'TCustomEdit'}
function TCustomEdit.ColorGoesOverStyle: Boolean;
begin
  Result := True;
end;

function TCustomEdit.SetDisplayText(const AValue: string): Boolean;
begin
  Text := AValue;
  Result := True;
end;

constructor TCustomEdit.Create(AOwner: TComponent);
begin
  FAlive := TAsync.NewAliveToken;
  inherited Create(AOwner);

  ControlStyle := ControlStyle + [csOpaque];
  TabStop := True;
  Width := 200;
  Height := ControlHeightFor(csMedium, ControlPPI);
  FCaret := 0;
  FSelAnchor := -1;
  FScrollX := 0;
  FCaretOn := True;
  GiveFontSize(CEditFontSize);
  BaseFontSize := Font.Size;   // 조상이 씨앗한 9 를 10 으로 갱신
  FStandalone := True;
  FBorderLine := blsSolid;
  FLineBefore := blsSolid;
  FMaxLength := 0;
  FPasswordChar := #0;
  FUndoStack := TList<TEditUndoRec>.Create;
  FRedoStack := TList<TEditUndoRec>.Create;
  FLastUndoCaretAfter := -1;
  FHideSelection := True;
  FShowClearButton := True;
  FImeMode := imDontCare;
  FAutoPopupMenu := True;
  FAutoSelect := True;

  { 가상 키보드 — 기본은 쓰지 않는다(기존 동작 유지). }
  FKeyboardMode := ekmNone;
  FKeyboardWidth := 0;
  FKeyboardHeight := 0;
end;

destructor TCustomEdit.Destroy;
begin
  FAlive.Alive := False;

  // 소유 객체를 inherited Destroy 이전에 해제: inherited 중 메시지 디스패치나 TAsync
  // 콜백이 이미 해제된 스택에 접근하는 use-after-free 방지
  FreeAndNil(FUndoStack);
  FreeAndNil(FRedoStack);
  FreeAndNil(FBalloon);

  { 포커스를 쥔 채 파괴되는 경우가 있다 — 그때도 컨텍스트는 돌려준다. }
  ImeRestore(WindowHandle, FImeSavedContext);

  inherited Destroy;
end;

procedure TCustomEdit.CreateParams(var AParams: TCreateParams);
begin
  inherited CreateParams(AParams);

  AParams.Style := AParams.Style or WS_TABSTOP;
end;

procedure TCustomEdit.CreateWnd;
begin
  inherited CreateWnd;

  SetTimer(Handle, 1, 500, nil);
end;

procedure TCustomEdit.DestroyWnd;
begin
  KillTimer(Handle, 1);
  HideRequiredWarning;

  { 창이 재생성될 수 있다(부모 변경 등) — 옛 핸들에 붙은 컨텍스트를 먼저 돌려준다. }
  ImeRestore(WindowHandle, FImeSavedContext);

  inherited DestroyWnd;
end;

procedure TCustomEdit.ApplyDensity(ADensity: TDensity);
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

  { 주의: <b>디자인 중 전역 기본 밀도로는 글자를 바꾸지 않는다.</b> .dfm 으로 읽은 에디트는 전역 밀도를
    적용받지 않아(UpdateDensity) 생성자 크기로 뜬다 — 놓을 때만 줄이면 디자이너에서 9pt 로 보이던 것이
    다시 열면 10pt 가 되고, 그때부터 저장할 때마다 글꼴이 .dfm 에 박힌다. 밀도를 지정했으면 읽을 때도
    같은 길(Loaded)로 재현되므로 따른다. 지정을 거둘 때도 이 길로 와서 생성자 크기로 돌아간다. }
  if (csDesigning in ComponentState) and not DensityExplicit then
  begin
    LPt := Round(CEditFontSize * ZoomFactor);
  end;

  if Font.Size <> LPt then
  begin
    GiveFontSize(LPt);
    AdoptFontSizeAsDefault;
  end;
end;

function TCustomEdit.IsTextStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, Text = '');
end;

procedure TCustomEdit.AfterConstruction;
begin
  inherited;

  FDefaultPlaceholder := FPlaceholder;
end;

function TCustomEdit.IsPlaceholderStored: Boolean;
begin
  if FLangKey <> '' then
  begin
    Exit(csAncestor in ComponentState);
  end;

  Result := StoredUnlessDefault(Self, FPlaceholder = FDefaultPlaceholder);
end;

procedure TCustomEdit.ApplyLanguage;
begin
  inherited;
  if FLangKey <> '' then
  begin
    SetPlaceholder(SLang(FLangKey));
  end;
end;

procedure TCustomEdit.DoEnter;
begin
  KeepEdit;

  inherited;

  FCaretOn := True;
  Invalidate;
  { 주의: 미루지 않고 <b>여기서</b> 고른다 — SetFocus 뒤에 캐럿을 옮기거나 글자를 넣는 코드가 이긴다.
    마우스로 들어온 경우는 이어지는 MouseDown 이 선택을 풀고 누른 자리에 캐럿을 세운다(델파이와 같다). }
  if FAutoSelect then
  begin
    SelectAll;
  end;

  { 주의: 모달을 <b>지금</b> 띄우면 안 된다. 여기는 아직 포커스 전환 처리 중이라, 그 안에서
    다른 창을 모달로 띄우면 포커스가 어디로 갈지 VCL 이 보증하지 못한다.
    전환이 끝난 뒤로 미룬다. FKeyboardShowing 가드가 재진입(닫으면 포커스가 돌아와
    다시 열리는 것)을 막는다. }
  if (FKeyboardMode = ekmFocus) and (not IsReadOnly) and Enabled and (not FKeyboardShowing) then
  begin
    { 주의: 같은 유닛의 바로 위(761)는 PostAlive 를 쓰는데 여기만 Post 였다 — 가드를
      마련해 두고 <b>한 호출부에서 빠뜨린</b> 모양이다. 여기는 <b>포커스가 떠나는 길</b>이라
      예약과 실행 사이에 편집기가 사라지는 일이 실제로 일어난다(탭으로 옮기다 대화상자가
      닫히면 해제된 뒤에 이 코드가 돈다). 그때 Focused 를 읽는 순간 AV 다. }
    TAsync.PostAlive(FAlive,
      procedure
      begin
        if Focused and (FKeyboardMode = ekmFocus) then
        begin
          ShowKeyboard;
        end;
      end);
  end;
end;

procedure TCustomEdit.DoExit;
begin
  inherited;

  // Logical focus has already moved. Keep the visible composition in this edit before releasing the IME.
  CommitVisibleComposition;

  { 주의: 떼어낸 입력 컨텍스트를 반드시 돌려준다 — 안 그러면 이 창이 다시 쓰일 때
    입력기가 영영 죽어 있다(Vcl.Ime 의 remarks 참조). }
  ImeRestore(WindowHandle, FImeSavedContext);

  FMouseSel := False;
  FRefused := False;

  { 주의: <b>떠날 때 앞으로 되돌린다</b> — 윈도 표준 <c>TEdit</c> 이 그렇게 한다.
    긴 경로를 편집하다 다른 칸으로 옮기면 <b>끝만 보이는 칸</b>이 남아,
    목록을 훑을 때 어느 것이 무엇인지 알 수 없다. }
  FScrollX := 0;

  { 주의: <b>앞뒤 공백은 <u>여기서</u> 다듬는다</b> — 치는 도중에 손대면 커서가 튀고, 공백을
    넣고 다음 글자를 치려던 입력을 가로챈다. 떠날 때 한 번이면 충분하다.
    주의: <b>바뀐 때만 쓴다</b>: 무조건 <c>Text :=</c> 하면 포커스를 옮길 때마다 <c>OnChange</c> 가
      헛되이 울고, 그 핸들러가 「고쳐졌다」 표시를 켜는 앱에서는 <b>건드리지도 않은 문서가
      수정됨이 된다</b>. }
  TrimText;

  Invalidate;
  { 필수 입력 검증은 포커스 이탈에서 하지 않는다 — 취소/X/ESC 로 닫을 때도 오발동하기 때문.
    검증은 제출(확인) 시점에 ShowRequiredWarning 을 명시 호출해 수행한다. 빈 필수 표시는 테두리색으로. }
end;

function TCustomEdit.FinishEdit: Boolean;
begin
  { 조합 중인 글자는 아직 Text 에 없다. 두면 이름의 마지막 글자가 빠진 값이 들어간다 }
  CommitVisibleComposition;

  { 손대지 않은 칸의 공백까지 다듬으면 툴바를 눌렀을 뿐인데 레코드가 편집 상태가 된다 }
  if FBeforeKept or not Vcl.Base.Controls.FinishingInPlace then
  begin
    TrimText;
  end;

  Result := inherited FinishEdit;
end;

procedure TCustomEdit.RememberBefore;
begin
  if not FBeforeKept then
  begin
    FBeforeKept := True;
    FBeforeText := FText;
    FBeforeModified := FModified;
  end;
end;

procedure TCustomEdit.KeepEdit;
begin
  FBeforeKept := False;
end;

procedure TCustomEdit.BeginUserChange;
begin
  RememberBefore;
  Inc(FUserChanges);
end;

procedure TCustomEdit.EndUserChange;
begin
  Dec(FUserChanges);
end;

function TCustomEdit.UndoEdit: Boolean;
begin
  if not FBeforeKept or IsReadOnly or (FText = FBeforeText) then
  begin
    Exit(inherited UndoEdit);
  end;

  Result := True;
  var LModified := FBeforeModified;
  ReplaceTextByUser(FBeforeText);
  FModified := LModified;
  SelectAll;
end;

function TCustomEdit.TellWayBack(const AHint: string): Boolean;
begin
  var LReason := FRuleError;
  if LReason = '' then
  begin
    InputUnread(LReason);
  end;

  Result := (LReason <> '') and HandleAllocated;
  if Result then
  begin
    ShowWarning(LReason + ' ' + AHint, CReasonTime);
  end;
end;

function TCustomEdit.ArrowsLeave: Boolean;
begin
  Result := not IsMultiLine;
end;

function TCustomEdit.GivesKeyBack(AKey: Word): Boolean;
begin
  Result := not IsMultiLine and (((AKey = VK_RETURN) and (eskReturn in FSpecialKeys)) or
    ((AKey = VK_ESCAPE) and (eskEscape in FSpecialKeys)));
end;

procedure TCustomEdit.TrimText;
begin
  if FTrim <> etrNone then
  begin
    var LText := Text;
    var LNew := LText;

    case FTrim of
      etrLeft:
        begin
          LNew := LText.TrimLeft;
        end;

      etrRight:
        begin
          LNew := LText.TrimRight;
        end;

      etrAll:
        begin
          LNew := LText.Trim;
        end;
    end;

    { 주의: Text 대입은 DoChange 를 거치지 않고 수정 표시와 실행 취소를 지운다 — 그 길로 다듬으면 바인딩된 값은
      공백이 붙은 채 남고, 「저장할까요?」 를 묻지 않으며, Ctrl+Z 도 비어 있다. 사용자의 입력을 다듬는 것이므로
      사용자 편집과 같은 길로 바꾼다. }
    if LNew <> LText then
    begin
      ReplaceTextByUser(LNew);
    end;
  end;
end;

procedure TCustomEdit.ShowRequiredWarning;
begin
  ShowWarning(SLangDef('input.required', '필수 입력 항목입니다.'), 1800);
end;

procedure TCustomEdit.ShowWarning(const AText: string; AMilliseconds: Integer);
var
  LTopLeft: TPoint;
  LScreenRect: TRect;
begin
  if FBalloon = nil then
  begin
    FBalloon := TBalloonTip.Create;
  end;

  { 컨트롤 클라이언트 영역을 스크린 좌표 사각형으로 변환 — 말풍선 꼭지점이
    컨트롤 하단 중앙을 가리키도록 앵커로 사용한다. }
  LTopLeft := ClientToScreen(Point(0, 0));
  LScreenRect := Rect(LTopLeft.X, LTopLeft.Y, LTopLeft.X + Width, LTopLeft.Y + Height);
  { 말풍선이 자체 타이머로 자동으로 사라짐 — 포커스/입력 흐름에 영향 없음 }
  FBalloon.Show(LScreenRect, AText, AMilliseconds);
end;

procedure TCustomEdit.HideRequiredWarning;
begin
  if FBalloon <> nil then
  begin
    FBalloon.Hide;
  end;
end;

function TCustomEdit.GetEditContentRect: TRect;
begin
  // 좌우 여백은 밀도를 따른다(ControlPadding 은 이미 device px 를 반환하므로 다시 스케일하지 않는다).
  // embedded(그리드 셀 등) 모드는 셀 렌더와 맞추기 위해 좁은 패딩(논리 4px) 유지.
  var LPad := ControlPadding(DensityToSize(ResolvedDensity), CurrentPPI);
  if not FStandalone then
  begin
    LPad := MulDiv(4, CurrentPPI, 96);
  end;

  var LClearW := MulDiv(CClearBtnW, CurrentPPI, 96);
  { 주의: LeftMargin·RightMargin 은 .dfm 에 저장되는 96DPI 논리값이다 — VCL 이 올려 주지 않으므로 여기서 올린다. }
  var LPadLeft := LPad;
  var LPadRight := LPad;
  if FStandalone then
  begin
    { 스타일시트의 padding 좌우 — 위아래는 글이 세로 가운데에 놓이므로 쓰지 않는다 }
    var LSheet := ResolvedStyle(ssNormal);
    if LSheet.PadLeft >= 0 then
      LPadLeft := MulDiv(LSheet.PadLeft, CurrentPPI, 96);
    if LSheet.PadRight >= 0 then
      LPadRight := MulDiv(LSheet.PadRight, CurrentPPI, 96);
  end;

  Result := Rect(LPadLeft + MulDiv(FLeftMargin, CurrentPPI, 96), 0,
    Width - LPadRight - MulDiv(FRightMargin, CurrentPPI, 96) - RightReservedWidth, Height);

  { the search icon's room at the left: the text starts after it }
  if FSearchIcon then
  begin
    Result.Left := SearchIconRect.Right + MulDiv(6, CurrentPPI, 96) + MulDiv(FLeftMargin, CurrentPPI, 96);
  end;

  // 지우기 버튼이 차지한 쪽에서 콘텐츠 영역을 줄인다(버튼 위로 텍스트가 흐르지 않도록).
  if CanShowClearButton then
  begin
    if ClearButtonOnLeft then
    begin
      Inc(Result.Left, LClearW);
    end
    else
    begin
      Dec(Result.Right, LClearW);
    end;
  end;

  { 키보드 버튼도 같은 이유로 자기 몫을 가져간다. 지우기 버튼과 <b>겹치지 않게</b>
    항상 그 왼쪽이다(KeyboardButtonRect 참조). }
  Dec(Result.Right, KeyboardButtonWidth);
end;

function TCustomEdit.FrameBorderWidth: Single;
begin
  Result := 0;
  if not FStandalone then
  begin
    Exit;
  end;

  { 상태 산정은 Paint 와 같은 순서다 — 비활성 > 포커스 > 일반. }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if Focused then
  begin
    LState := ssFocus;
  end;

  { 테마 스타일이 두께를 명시하면 그 값, 아니면 상태별 표준 두께(Vcl.InputStyle)를 쓴다.
    주의: 색은 hover 로 섞이지만 두께는 섞지 않으므로 여기서 hover 보정은 필요 없다. }
  var LVisual := ResolveInputVisual(
    InputStateOf(Enabled, Focused, FMouseInside), FRequired);

  Result := PickFloat(ResolvedStyle(LState).BorderWidth,
    LVisual.BorderWidth * CurrentPPI / 96);
end;

function TCustomEdit.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = clWindow);
end;

function TCustomEdit.PaintsChosenText: Boolean;
begin
  { ApplyOwnColors 가 한다 }
  Result := False;
end;

procedure TCustomEdit.ApplyOwnColors(AState: TControlStyleState; var AStyle: TResolvedStyle);
begin
  { 다른 컨트롤 안에 든 편집 칸(값 목록·검색 상자)의 색은 그 컨트롤의 CSS·테마가 정한다. }
  if not FStandalone then
  begin
    Exit;
  end;

  var LOwnColor: TColor;
  var LOwnBg := ChosenBackground(AState, LOwnColor);
  if LOwnBg then
  begin
    AStyle.Bg := LOwnColor;
  end;

  if ChosenTextColor(AState, LOwnColor) then
  begin
    AStyle.Fg := LOwnColor;
  end
  else
  if LOwnBg then
  begin
    KeepTextReadable(AStyle, AStyle.Bg);
  end;
end;

function TCustomEdit.FrameInset: Integer;
begin
  { 주의: 지금 그려지는 두께를 그대로 쓴다. ssNormal 의 두께(1px)로 고정하면
    포커스로 테두리가 2px 이 될 때 버튼 배경이 그 1px 을 덮는다(고DPI 에서도 같다 —
    1.5px 테두리에 인셋 1px). }
  Result := Ceil(FrameBorderWidth);
end;

function TCustomEdit.FrameRadius: Integer;
begin
  Result := 0;
  if not FStandalone then
  begin
    Exit;
  end;

  // 전역 설정(radius.md)을 따른다 — 테두리·버튼 모서리 일관 (device px)
  Result := ControlRadius(ResolvedStyle(ssNormal).Radius, CurrentPPI);
end;

function TCustomEdit.ContentRect: TRect;
begin
  Result := GetEditContentRect;
end;

function TCustomEdit.TestContentRect: TRect;
begin
  Result := GetEditContentRect;
end;

function TCustomEdit.TestTextLeft: Single;
begin
  Result := TextLeft;
end;

function TCustomEdit.ShownText: string;
begin
  if FPasswordChar <> #0 then
  begin
    Result := StringOfChar(FPasswordChar, Length(FText));
  end
  else
  begin
    Result := FText;
  end;
end;

function TCustomEdit.DisplayText: string;
begin
  var LShown := ShownText;
  { 고칠 수 없는 칸에는 조합하는 글자가 들어가지 않는다 }
  if (FImeComp = '') or IsReadOnly then
  begin
    Result := LShown;
  end
  else
  begin
    var LComposed := if FPasswordChar <> #0 then StringOfChar(FPasswordChar, Length(FImeComp)) else FImeComp;
    Result := Copy(LShown, 1, FCaret) + LComposed + Copy(LShown, FCaret + 1, MaxInt);
  end;
end;

function TCustomEdit.DisplayCaret: Integer;
begin
  Result := FCaret + (if IsReadOnly or (FImeComp = '') then 0 else FImeCursor);
end;

function TCustomEdit.MeasureUpTo(const AStr: string; ACount: Integer): Single;
begin
  if (D2D = nil) or (ACount <= 0) then
  begin
    Result := 0;
    Exit;
  end;

  { 주의: DirectWrite 에 "이 위치의 X 가 어디냐"고 묻는다 — 문자열을 잘라
    <c>TextWidth(Copy(AStr, 1, ACount))</c> 로 재면 세 가지가 틀린다.
      ① <b>커닝이 경계에서 끊긴다</b> — 부분의 합이 전체와 다르다(비례 글꼴에서 캐럿이 밀린다).
      ② <b>글자 묶음을 반으로 가른다</b> — 이모지(서로게이트 페어)·결합 문자·합자의
         중간에서 잘라 재면 실제 글리프 경계와 맞지 않는다.
      ③ 호출마다 잘린 문자열로 레이아웃을 새로 만든다(캐럿이 움직일 때마다).
    <c>HitTestTextPosition</c> 은 <b>온전한 문자열 하나</b>의 레이아웃에 묻는 것이라 셋 다 없다.
    주의: 덤으로 <c>PosAtX</c>(X→위치)와 <b>같은 레이아웃</b>을 쓰게 되어 두 방향이 서로 맞는다 —
    한쪽만 히트테스트를 쓰면 왕복이 어긋날 수 있다. }
  { 주의: 계산은 캔버스에 있다 — 메모·뷰어와 같은 구현을 쓰게 두는 것이 요점이다.
    여기서 따로 재면 같은 문자열의 캐럿이 컨트롤마다 다른 자리에 선다. }
  Result := D2D.TextPrefixWidth(AStr, ACount);
end;

procedure TCustomEdit.DrawShownText(const AText: string; AX, AY: Single; const AColor: TColorArgb);
begin
  D2D.DrawText(AText, AX, AY, AColor);
end;

function TCustomEdit.PrevCaretPos(APos: Integer): Integer;
begin
  { 판정은 Vcl.Controls 의 공용 함수에 둔다 — 같은 규칙을 Vcl.Memo 도 쓴다(두 벌 금지). }
  Result := PrevTextPos(FText, APos);
end;

function TCustomEdit.NextCaretPos(APos: Integer): Integer;
begin
  Result := NextTextPos(FText, APos);
end;

function TCustomEdit.EffectiveAlignment: TAlignment;
begin
  { text-align: 속성(Alignment)을 정하지 않았을 때(기본 왼쪽)만 스타일시트가 이긴다 }
  Result := FAlignment;
  if FAlignment <> taLeftJustify then
  begin
    Exit;
  end;

  case ResolvedStyle(ssNormal).TextAlign of
    1: Result := taCenter;
    2: Result := taRightJustify;
  end;
end;

function TCustomEdit.TextLeft: Single;
begin
  var LCR := GetEditContentRect;
  var LAlign := EffectiveAlignment;
  // 좌정렬: 기존 식 그대로(회귀 0)
  if LAlign = taLeftJustify then
  begin
    Result := LCR.Left - FScrollX;
    Exit;
  end;

  var LVisW := Single(LCR.Width);
  // 전체 텍스트 폭 측정
  var LTotalW := MeasureUpTo(ShownText, Length(ShownText));
  // 긴 텍스트(폭 초과)이면 좌정렬과 동일하게 동작(스크롤로 캐럿 추적)
  if LTotalW > LVisW then
  begin
    Result := LCR.Left - FScrollX;
    Exit;
  end;

  if LAlign = taRightJustify then
  begin
    Result := LCR.Right - LTotalW - FScrollX;
  end
  else
  begin
    // taCenter
    Result := LCR.Left + (LVisW - LTotalW) / 2 - FScrollX;
  end;
end;

function TCustomEdit.PosAtX(X: Single): Integer;
begin
  var LShown := ShownText;
  var LLen := Length(LShown);
  var LTarget := X - TextLeft;   // 텍스트 시작 기준
  Result := LLen;

  if (LLen = 0) or (LTarget <= 0) then
  begin
    Result := 0;
    Exit;
  end;

  { DirectWrite 히트테스트 한 번으로 구한다 — 문자마다 MeasureUpTo 를 두 번씩 부르면
    O(n) 레이아웃 생성 + O(n²) 문자열 복사가 난다. 반환값은 0-based 삽입 위치이고
    trailing 보정이 이미 되어 있다(호출자가 다시 더하면 안 됨) — PosAtX 규약과 동일. }
  if D2D <> nil then
  begin
    Result := EnsureRange(D2D.ColumnFromX(LShown, LTarget), 0, LLen);
    Exit;
  end;

  // D2D 미준비(첫 페인트 전 등) — 접두 측정 폴백
  for var I := 0 to LLen - 1 do
  begin
    var Lw1 := MeasureUpTo(LShown, I);
    var Lw2 := MeasureUpTo(LShown, I + 1);
    if LTarget < (Lw1 + Lw2) / 2 then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TCustomEdit.SelLo: Integer;
begin
  if FSelAnchor < 0 then
  begin
    Result := FCaret;
  end
  else
  begin
    Result := System.Math.Min(FSelAnchor, FCaret);
  end;
end;

function TCustomEdit.SelHi: Integer;
begin
  if FSelAnchor < 0 then
  begin
    Result := FCaret;
  end
  else
  begin
    Result := System.Math.Max(FSelAnchor, FCaret);
  end;
end;

function TCustomEdit.HasSel: Boolean;
begin
  Result := (FSelAnchor >= 0) and (FSelAnchor <> FCaret);
end;

procedure TCustomEdit.Deselect;
begin
  FSelAnchor := -1;
end;

{ ---- Win32 에디트의 메시지 ---- }

{ 마지막 자리다 — 자손이 선언한 message 메서드가 먼저이고, 거기서 inherited 로 넘긴 것이 여기로 온다 }
procedure TCustomEdit.DefaultHandler(var AMessage);
begin
  if not HandleEditMessage(Self, TMessage(AMessage)) then
    inherited DefaultHandler(AMessage);
end;

{ 가린 값은 다른 스레드·프로세스가 보낸 메시지에는 내주지 않는다. }
function TCustomEdit.MessageText: string;
begin
  Result := if (FPasswordChar <> #0) and InSendMessage then '' else Text;
end;

{ Win32 는 글을 바꾸면 알리고(EN_CHANGE), 바뀜 표시는 내린다. }
procedure TCustomEdit.SetMessageText(const AValue: string);
begin
  if FText = ShownTextOf(AValue) then
    Exit;
  AssignText(AValue);
  DoChange;
  FModified := False;
end;

procedure TCustomEdit.SelectRange(AStart, AEnd: Integer);
begin
  var LPrevStart := GetSelStart;
  var LPrevLen := GetSelLength;
  FCaret := EnsureRange(AEnd, 0, Length(FText));
  FSelAnchor := EnsureRange(AStart, 0, Length(FText));
  if FSelAnchor = FCaret then
    Deselect;
  FCaretOn := True;
  EnsureCaretVisible;
  Invalidate;
  if (GetSelStart <> LPrevStart) or (GetSelLength <> LPrevLen) then
    DoSelect;
end;

{ 읽기 전용은 사람의 입력만 막는다 — 프로그램은 SelText·EM_REPLACESEL 로 바꿀 수 있다(Win32 와 같다). }
procedure TCustomEdit.ReplaceSelection(const AText: string);
begin
  var LOuter := FByProgram;
  FByProgram := True;
  try
    { 앞서 친 글자와 한 단계로 합쳐지지 않게 }
    FLastUndoWasSingleChar := False;
    if AText = '' then
      EditDelete
    else
      InsertText(AText);
    FLastUndoWasSingleChar := False;
  finally
    FByProgram := LOuter;
  end;
end;

procedure TCustomEdit.SetSelText(const AValue: string);
begin
  ReplaceSelection(AValue);
end;

procedure TCustomEdit.ClearSelection;
begin
  EditDelete;
end;

function TCustomEdit.GetPasswordChar: Char;
begin
  Result := FPasswordChar;
end;

function TCustomEdit.GetModified: Boolean;
begin
  Result := FModified;
end;

procedure TCustomEdit.SetModified(AValue: Boolean);
begin
  FModified := AValue;
end;

function TCustomEdit.GetMaxLength: Integer;
begin
  Result := FMaxLength;
end;

procedure TCustomEdit.SetMaxLength(AValue: Integer);
begin
  FMaxLength := AValue;
end;

function TCustomEdit.GetTextHint: string;
begin
  Result := FPlaceholder;
end;

procedure TCustomEdit.SetTextHint(const AValue: string);
begin
  SetPlaceholder(AValue);
end;

function TCustomEdit.GetMargins: TPoint;
begin
  Result := Point(MulDiv(FLeftMargin, CurrentPPI, 96), MulDiv(FRightMargin, CurrentPPI, 96));
end;

procedure TCustomEdit.SetMargins(ALeft, ARight: Integer);
begin
  LeftMargin := MulDiv(ALeft, 96, CurrentPPI);
  RightMargin := MulDiv(ARight, 96, CurrentPPI);
end;

function TCustomEdit.GetSelTextBuf(ABuffer: PChar; ABufSize: Integer): Integer;
begin
  if ABufSize <= 0 then
    Exit(0);
  var LChosen := Copy(SelText, 1, ABufSize - 1);
  Result := Length(LChosen);
  if Result > 0 then
    Move(PChar(LChosen)^, ABuffer^, Result * SizeOf(Char));
  ABuffer[Result] := #0;
end;

procedure TCustomEdit.SetSelTextBuf(ABuffer: PChar);
begin
  ReplaceSelection(string(ABuffer));
end;

function TCustomEdit.IsMultiLine: Boolean;
begin
  Result := False;
end;

function TCustomEdit.RowCount: Integer;
begin
  Result := 1;
end;

function TCustomEdit.RowStart(ARow: Integer): Integer;
begin
  Result := 0;
end;

function TCustomEdit.RowLength(ARow: Integer): Integer;
begin
  Result := Length(FText);
end;

function TCustomEdit.RowOfOffset(AOffset: Integer): Integer;
begin
  Result := 0;
end;

function TCustomEdit.FirstVisible: Integer;
begin
  Result := if FScrollX <= 0 then 0 else PointToOffset(GetEditContentRect.TopLeft);
end;

procedure TCustomEdit.ScrollRows(AColumns, ARows: Integer);
begin
  { 한 줄이다 }
end;

function TCustomEdit.RowsInView: Integer;
begin
  Result := 1;
end;

procedure TCustomEdit.ScrollCaretIntoView;
begin
  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomEdit.PrepareMeasuring;
begin
  InitD2D;
  if D2D <> nil then
    D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
end;

function TCustomEdit.OffsetToPoint(AOffset: Integer): TPoint;
begin
  PrepareMeasuring;
  Result := Point(Round(TextLeft + MeasureUpTo(ShownText, AOffset)), (Height - TextLineHeight) div 2);
end;

function TCustomEdit.PointToOffset(const APoint: TPoint): Integer;
begin
  PrepareMeasuring;
  Result := EnsureRange(PosAtX(APoint.X), 0, Length(FText));
end;

function TCustomEdit.TextArea: TRect;
begin
  Result := GetEditContentRect;
end;

function TCustomEdit.GetTextValue: string;
begin
  Result := FText;
end;

function TCustomEdit.ShownTextOf(const AValue: string): string;
begin
  Result := AValue;
end;

function TCustomEdit.TypingEnd: Integer;
begin
  Result := Length(FText);
end;

procedure TCustomEdit.DeleteSelection;
begin
  if not HasSel then
  begin
    Exit;
  end;

  var LLo := SelLo;
  var LHi := SelHi;
  Delete(FText, LLo + 1, LHi - LLo);
  FCaret := LLo;
  Deselect;
end;

procedure TCustomEdit.InsertStr(const AStr: string);
begin
  if IsReadOnly or (AStr = '') then
  begin
    Exit;
  end;

  // 꽉 찬 칸에 선택도 없으면 들어갈 자리가 없다 — 빈 실행 취소 단계를 쌓지 않는다.
  if (FMaxLength > 0) and not HasSel and (Length(FText) >= FMaxLength) then
  begin
    Exit;
  end;

  { 선택을 바꿔 쓰는 입력은 앞의 한 글자 입력과 합치지 않는다 — 합치면 그 중간 상태로 되돌릴 수 없다. }
  if HasSel then
  begin
    PushUndo(0);
    DeleteSelection;
  end
  else
  begin
    PushUndo(Length(AStr));
  end;

  var LStr := AStr;
  // 한 줄 에디터: 개행 제거
  LStr := StringReplace(LStr, #13#10, ' ', [rfReplaceAll]);
  LStr := StringReplace(LStr, #10, ' ', [rfReplaceAll]);
  LStr := StringReplace(LStr, #13, ' ', [rfReplaceAll]);
  if FMaxLength > 0 then
  begin
    var LRoom := FMaxLength - Length(FText);
    if LRoom <= 0 then
    begin
      Exit;
    end;

    if Length(LStr) > LRoom then
    begin
      LStr := Copy(LStr, 1, LRoom);

      // 이모지 같은 두 단위 글자의 앞 반쪽에서 잘렸으면 그 반쪽도 뺀다 — 짝 없는 반쪽은 깨진 글자다.
      if (LStr <> '') and (LStr[Length(LStr)] >= #$D800) and (LStr[Length(LStr)] <= #$DBFF) then
      begin
        SetLength(LStr, Length(LStr) - 1);
      end;
    end;
  end;

  Insert(LStr, FText, FCaret + 1);
  Inc(FCaret, Length(LStr));
  Deselect;
  EnsureCaretVisible;
  DoChange;
  Invalidate;
end;

function TCustomEdit.ProcessChar(var AChar: Char; APos: Integer): Boolean;
begin
  if FNumbersOnly and not CharInSet(AChar, ['0'..'9']) then
  begin
    Exit(False);
  end;

  case FCharCase of
    ecUpperCase: AChar := UpCase(AChar);
    ecLowerCase: AChar := LowerCase(string(AChar))[1];
  end;

  Result := True;
end;

procedure TCustomEdit.InsertText(const AStr: string);
begin
  if IsReadOnly then
  begin
    Exit;
  end;

  var LBuf := '';
  for var I := 1 to Length(AStr) do
  begin
    var LCh := AStr[I];
    if ProcessChar(LCh, FCaret + Length(LBuf)) then
    begin
      LBuf := LBuf + LCh;
    end;
  end;

  if LBuf <> '' then
  begin
    InsertStr(LBuf);
  end;
end;

procedure TCustomEdit.MoveCaret(ANew: Integer; AExtend: Boolean);
begin
  var LPrevStart := GetSelStart;
  var LPrevLen := GetSelLength;
  ANew := EnsureRange(ANew, 0, Length(FText));
  if AExtend then
  begin
    if FSelAnchor < 0 then
    begin
      FSelAnchor := FCaret;
    end;
  end
  else
  begin
    Deselect;
  end;

  FCaret := ANew;
  FCaretOn := True;
  EnsureCaretVisible;
  Invalidate;
  if (GetSelStart <> LPrevStart) or (GetSelLength <> LPrevLen) then
  begin
    DoSelect;
  end;
end;

procedure TCustomEdit.EnsureCaretVisible;
begin
  if D2D = nil then
  begin
    Exit;
  end;

  var LDisp := DisplayText;
  var LCaretW := MeasureUpTo(LDisp, DisplayCaret);
  var LVisW := GetEditContentRect.Width;
  // 캐럿이 오른쪽으로 벗어나면 스크롤 증가
  if LCaretW - FScrollX > LVisW then
  begin
    FScrollX := LCaretW - LVisW;
  end;

  // 왼쪽으로 벗어나면 감소
  if LCaretW - FScrollX < 0 then
  begin
    FScrollX := LCaretW;
  end;

  // 전체가 가시폭보다 짧으면 스크롤 불필요
  var LTotal := MeasureUpTo(LDisp, Length(LDisp));
  if LTotal <= LVisW then
  begin
    FScrollX := 0;
  end;

  if FScrollX < 0 then
  begin
    FScrollX := 0;
  end;
end;

procedure TCustomEdit.DoChange;
begin
  FModified := True;
  NotifyChange;
end;

procedure TCustomEdit.NotifyChange;
begin
  { 주의: <b>값이 바뀐 것을 보조기술에 알린다.</b> 글자를 지우거나 붙여넣어도 <b>포커스는
    그대로</b>라, 이것을 보내지 않으면 스크린리더는 아무 일도 없었다고 여긴다.
    에이전트도 자기가 넣은 값이 들어갔는지 확인할 방법이 없다.
    주의: <b>여기가 텍스트 변경의 단일 관문</b>이라 에디트 패밀리 전체가 한 번에 얻는다.
    주의: <see cref="UIAValue"/> 를 쓰는 것이 요점 — <c>TPasswordEdit</c> 처럼 값을
    가려야 하는 파생이 그것을 재정의해 두었으므로 <b>가린 값이 그대로 반영된다</b>.
    Text 를 직접 보내면 비밀번호가 새어 나간다. }
  var LValue := UIAValue;
  if FUIAValueLast <> LValue then
  begin
    NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LValue);
    FUIAValueLast := LValue;
  end;

  Change;
end;

procedure TCustomEdit.Change;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TCustomEdit.DoSelect;
begin
  if Assigned(FOnSelect) then
  begin
    FOnSelect(Self);
  end;
end;

procedure TCustomEdit.SelectAll;
begin
  FSelAnchor := 0;
  FCaret := Length(FText);
  EnsureCaretVisible;
  Invalidate;
  DoSelect;
end;

procedure TCustomEdit.CopyToClipboard;
begin
  if HasSel and (FPasswordChar = #0) then
  begin
    Clipboard.AsText := ClipboardText;
  end;
end;

function TCustomEdit.ClipboardText: string;
begin
  Result := Copy(FText, SelLo + 1, SelHi - SelLo);
end;

procedure TCustomEdit.AdjustTextColor(AState: TControlStyleState; var AColor: TColor);
begin
end;

procedure TCustomEdit.CutToClipboard;
begin
  if IsReadOnly then
  begin
    Exit;
  end;

  if HasSel and (FPasswordChar = #0) then
  begin
    CopyToClipboard;
    PushUndo(0);
    DeleteSelection;
    EnsureCaretVisible;
    DoChange;
    Invalidate;
  end;
end;

procedure TCustomEdit.PasteFromClipboard;
begin
  if not IsReadOnly and Clipboard.HasFormat(CF_UNICODETEXT) then
  begin
    PasteText(Clipboard.AsText);
  end;
end;

{ 숫자만 받는 칸에 넣을 숫자. 구분 글자를 떼면 다른 수가 되는 글이면 False.
  수로 읽히면 그 수가 소수도 부호도 없을 때만 받는다: 1,234 와 1234.00 은 1234, 1234.50 과 -5 는 아니다. 수로 읽히지
  않으면 번호로 본다: 숫자 사이의 -, 점, 빗금, 괄호, 공백을 뗀다. 짧은 것(12-5, 1.2.5)은 번호인지 알 수 없어 받지 않는다. }
function DigitsOf(const AText: string; out ADigits: string): Boolean;
const
  CShortestCode = 6;    { 우편번호 135-080 }
begin
  ADigits := '';
  var LText := AText.Trim;
  var LPlain := LText <> '';
  for var LChar in LText do
  begin
    if CharInSet(LChar, ['0'..'9']) then
    begin
      ADigits := ADigits + LChar;
    end
    else
    begin
      LPlain := False;
    end;
  end;

  if LPlain then
  begin
    Exit(True);
  end;

  { 1E5 는 수로 읽히지만 여기서는 번호가 아니다 }
  for var LChar in LText do
  begin
    if CharInSet(LChar, ['A'..'Z', 'a'..'z']) then
    begin
      Exit(False);
    end;
  end;

  var LNumber: TDecimal;
  if TDecimal.TryParse(LText, LNumber, FormatSettings) then
  begin
    Result := (LNumber.Decimals = 0) and not LNumber.IsNegative;
    ADigits := LNumber.ToText(0, '.');

    Exit;
  end;

  if (Length(ADigits) < CShortestCode) or not CharInSet(LText[Length(LText)], ['0'..'9']) or
    not CharInSet(LText[1], ['0'..'9', '(']) then
  begin
    Exit(False);
  end;

  for var LChar in LText do
  begin
    if not CharInSet(LChar, ['0'..'9', '-', '.', '/', '(', ')', ' ', #$A0]) then
    begin
      Exit(False);
    end;
  end;

  { 점 하나는 소수점이다 — 다른 구분 글자와 섞여 있어도 }
  Result := LText.CountChar('.') <> 1;
end;

procedure TCustomEdit.PasteText(const AText: string);
begin
  if not FNumbersOnly or IsReadOnly or (AText.Trim = '') then
  begin
    InsertText(AText);

    Exit;
  end;

  var LDigits: string;
  if not DigitsOf(AText, LDigits) then
  begin
    TellReason(SLangDef('input.rule.digits', '숫자만 입력하십시오.'));

    Exit;
  end;

  { 넘친 숫자를 버리면 다른 번호가 된다 }
  if (FMaxLength > 0) and (Length(FText) - Abs(GetSelLength) + Length(LDigits) > FMaxLength) then
  begin
    TellReason(Format(SLangDef('input.digits', '숫자는 %d자리까지 입력하십시오.'), [FMaxLength]));

    Exit;
  end;

  InsertText(LDigits);
end;

function TCustomEdit.RefuseTyped(AChar: Char): Boolean;
begin
  Result := False;
  if IsReadOnly then
  begin
    Exit;
  end;

  if CharInSet(AChar, ['0'..'9']) then
  begin
    { 1234.50 을 1234 로도 123450 으로도 만들지 않는다 — 소수점을 친 자리에서 멈춘다 }
    Result := FRefused and (FText = FRefusedText) and (FCaret = FRefusedCaret);
    FRefused := Result;
    if Result then
    begin
      MessageBeep(MB_ICONWARNING);
    end;

    Exit;
  end;

  var LAtStart := if HasSel then GetSelStart = 0 else FCaret = 0;
  var LPoint := (AChar = '.') or (AChar = FormatSettings.DecimalSeparator);
  if (LPoint and not LAtStart) or (LAtStart and (AChar = '-')) then
  begin
    FRefused := True;
    FRefusedText := FText;
    FRefusedCaret := FCaret;
    TellReason(SLangDef('input.rule.digits', '숫자만 입력하십시오.'));

    Exit(True);
  end;
end;

function TCustomEdit.IsReadOnly: Boolean;
begin
  Result := FReadOnly and not FByProgram;
end;

function TCustomEdit.EditMenuCommands: TEditMenuCommands;
begin
  Result := [];

  if CanUndo and (not IsReadOnly) then
  begin
    Include(Result, emcUndo);
  end;

  { 주의: 암호 칸에서는 복사·잘라내기를 주지 않는다 — 화면에서 가려 놓은 값을 메뉴 한 번으로
    클립보드에 꺼낼 수 있으면 가린 의미가 없다(Win32 에디트도 같은 규칙이다). }
  if HasSel and (FPasswordChar = #0) then
  begin
    Include(Result, emcCopy);

    if not IsReadOnly then
    begin
      Include(Result, emcCut);
    end;
  end;

  { 삭제는 클립보드를 거치지 않으므로 암호 칸에서도 허용한다. }
  if HasSel and (not IsReadOnly) then
  begin
    Include(Result, emcDelete);
  end;

  if (not IsReadOnly) and Clipboard.HasFormat(CF_UNICODETEXT) then
  begin
    Include(Result, emcPaste);
  end;

  if FText <> '' then
  begin
    Include(Result, emcSelectAll);
  end;
end;

procedure TCustomEdit.ExecEditMenuCommand(ACommand: TEditMenuCommand);
begin
  { 메뉴가 떠 있는 동안 포커스를 잃었으므로 되찾는다 — 선택 영역은 포커스가 있어야
    보이고(HideSelection), 사용자는 메뉴를 고른 뒤 이어서 입력하려 한다. }
  if CanFocus and (not Focused) then
  begin
    SetFocus;
  end;

  case ACommand of
    emcUndo:
      begin
        Undo;
      end;
    emcCut:
      begin
        CutToClipboard;
      end;
    emcCopy:
      begin
        CopyToClipboard;
      end;
    emcPaste:
      begin
        PasteFromClipboard;
      end;
    emcDelete:
      begin
        { 주의: Delete 키가 선택 위에서 하는 일과 <b>똑같은 순서</b>여야 한다 — DeleteSelection
          은 모델만 건드리는 헬퍼라, 여기서 되돌리기 기록과 알림을 빠뜨리면 메뉴로 지운
          것만 되돌릴 수 없는 칸이 된다. }
        if (not IsReadOnly) and HasSel then
        begin
          PushUndo(0);
          DeleteSelection;
          EnsureCaretVisible;
          DoChange;
          Invalidate;
        end;
      end;
    emcSelectAll:
      begin
        SelectAll;
      end;
  end;
end;

procedure TCustomEdit.ShowEditMenu(const AScreenPos: TPoint);
begin
  PopupEditMenu(AScreenPos, EditMenuCommands, ExecEditMenuCommand);
end;

procedure TCustomEdit.WMContextMenu(var AMsg: TWMContextMenu);
begin
  { 앱이 지정한 PopupMenu·OnContextPopup 이 먼저다. 처리했으면 Result 가 0 이 아니다. }
  inherited;

  if AMsg.Result <> 0 then
  begin
    Exit;
  end;

  if not FAutoPopupMenu then
  begin
    Exit;
  end;

  { 주의: 키보드(메뉴 키·Shift+F10)로 부르면 좌표가 -1 로 온다. 마우스 위치가 아니라
    <b>편집 영역 왼쪽 아래</b>에 띄운다 — 커서가 있는 곳이 사용자가 보고 있는 곳이다. }
  var LPos := Point(AMsg.XPos, AMsg.YPos);
  if (AMsg.XPos = -1) and (AMsg.YPos = -1) then
  begin
    var LRect := GetEditContentRect;
    LPos := ClientToScreen(Point(LRect.Left, LRect.Bottom));
  end;

  ShowEditMenu(LPos);
  AMsg.Result := 1;
end;

procedure TCustomEdit.DeleteWord(AForward: Boolean);
begin
  if IsReadOnly then
  begin
    Exit;
  end;

  CommitVisibleComposition;
  if not HasSel then
  begin
    // 암호 상자는 낱말 경계를 드러내지 않는다 — 한 글자씩(Windows 도 그렇다)
    var LTarget: Integer;
    if FPasswordChar <> #0 then
    begin
      LTarget := if AForward then NextCaretPos(FCaret) else PrevCaretPos(FCaret);
    end
    else
    begin
      LTarget := if AForward then NextWordStart(FText, FCaret) else PrevWordStart(FText, FCaret);
    end;

    if LTarget = FCaret then
    begin
      Exit;
    end;

    MoveCaret(LTarget, True);
  end;

  PushUndo(0);
  DeleteSelection;
  EnsureCaretVisible;
  DoChange;
  Invalidate;
end;

function TCustomEdit.EditsWithKey(AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := TextEditingKey(AKey, AShift, IsReadOnly, False);
end;

procedure TCustomEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);   // OnKeyDown 발생(호스트가 Enter/Esc 등 처리)

  if FreedInEvent then
  begin
    Exit;
  end;

  // If Windows delivers a normal editing key during composition, work on the text shown at the caret.
  if (Key in [VK_LEFT, VK_RIGHT, VK_HOME, VK_END, VK_DELETE]) and not IsReadOnly then
    CommitVisibleComposition;

  var LExtend := ssShift in Shift;
  { 주의: AltGr 은 Ctrl+Alt 로 온다. Alt 를 빼지 않으면 AltGr+A(ą) 같은 글자가 단축키로도 먹혀,
    전체 선택이 돈 뒤에 그 글자가 내용을 덮는다. }
  if (ssCtrl in Shift) and not (ssAlt in Shift) then
  begin
    case Key of
      Ord('A'):
        begin
          SelectAll;
          Key := 0;
          Exit;
        end;
      Ord('C'):
        begin
          CopyToClipboard;
          Key := 0;
          Exit;
        end;
      Ord('X'):
        begin
          CutToClipboard;
          Key := 0;
          Exit;
        end;
      Ord('V'):
        begin
          PasteFromClipboard;
          Key := 0;
          Exit;
        end;
      Ord('Z'):
        begin
          if ssShift in Shift then
          begin
            Redo;   // Ctrl+Shift+Z
          end
          else
          begin
            Undo;
          end;
          Key := 0;
          Exit;
        end;
      Ord('Y'):
        begin
          Redo;
          Key := 0;
          Exit;
        end;
    end;
  end;

  case Key of
    VK_LEFT:
      begin
        { 코드 유닛이 아니라 <b>글자 묶음</b> 단위로 옮긴다 — 이모지 한가운데에 서지 않는다.
          Ctrl 이면 낱말 단위(암호 상자는 낱말 경계를 드러내지 않으니 한 글자씩). }
        if (ssCtrl in Shift) and (FPasswordChar = #0) then
        begin
          MoveCaret(PrevWordStart(FText, FCaret), LExtend);
        end
        else
        if HasSel and (not LExtend) then
        begin
          MoveCaret(SelLo, False);   // 선택이 있으면 시작으로 접는다
        end
        else
        begin
          MoveCaret(PrevCaretPos(FCaret), LExtend);
        end;
        Key := 0;
      end;
    VK_RIGHT:
      begin
        if (ssCtrl in Shift) and (FPasswordChar = #0) then
        begin
          MoveCaret(NextWordStart(FText, FCaret), LExtend);
        end
        else
        if HasSel and (not LExtend) then
        begin
          MoveCaret(SelHi, False);   // 선택이 있으면 끝으로 접는다
        end
        else
        begin
          MoveCaret(NextCaretPos(FCaret), LExtend);
        end;
        Key := 0;
      end;
    VK_HOME:
      begin
        MoveCaret(0, LExtend);
        Key := 0;
      end;
    VK_END:
      begin
        MoveCaret(Length(FText), LExtend);
        Key := 0;
      end;
    VK_INSERT:
      begin
        // 옛 클립보드 키: Ctrl+Insert 복사, Shift+Insert 붙여넣기
        if (ssCtrl in Shift) and not (ssShift in Shift) then
        begin
          CopyToClipboard;
          Key := 0;
        end
        else
        if (ssShift in Shift) and not (ssCtrl in Shift) then
        begin
          PasteFromClipboard;
          Key := 0;
        end;
      end;
    VK_DELETE:
      begin
        if IsReadOnly then
        begin
          Exit;
        end;

        if (ssShift in Shift) and not (ssCtrl in Shift) then
        begin
          CutToClipboard;   // Shift+Delete
          Key := 0;
          Exit;
        end;

        if ssCtrl in Shift then
        begin
          DeleteWord(True);   // Ctrl+Delete: 다음 낱말 시작까지
          Key := 0;
          Exit;
        end;

        if HasSel then
        begin
          PushUndo(0);
          DeleteSelection;
        end
        else
        if FCaret < Length(FText) then
        begin
          PushUndo(0);
          { 오른쪽 글자 묶음을 통째로 지운다 — 이모지를 반쪽만 남기지 않는다. }
          Delete(FText, FCaret + 1, NextCaretPos(FCaret) - FCaret);
        end
        else
        begin
          // 지울 것이 없다(맨 끝) — 값이 그대로이니 「바뀌었다」고 알리지 않는다.
          Key := 0;
          Exit;
        end;

        EnsureCaretVisible;
        DoChange;
        Invalidate;
        Key := 0;
      end;
  end;
end;

procedure TCustomEdit.KeyPress(var Key: Char);
begin
  { 주의: 조상을 먼저 부른다 — OnKeyPress 는 거기서 나간다. 빠뜨리면 앱의 처리기가 한 번도 불리지 않는다
    (태그 입력의 구분 문자, 검색 상자의 Enter/Esc 처리가 그렇게 죽어 있었다). 처리기가 글자를 삼키면 #0 이 온다. }
  inherited KeyPress(Key);
  if FreedInEvent then
  begin
    Exit;
  end;

  if Key = #0 then
  begin
    Exit;
  end;

  { Backspace·Esc 를 누르면 다시 친다는 뜻이다 }
  FRefused := FRefused and (Key >= #32);

  if Key = #8 then   // Backspace
  begin
    if not IsReadOnly then
    begin
      CommitVisibleComposition;
      if HasSel then
      begin
        PushUndo(0);
        DeleteSelection;
      end
      else
      if FCaret > 0 then
      begin
        PushUndo(0);
        { 왼쪽 글자 묶음을 통째로 지운다 — <c>Delete(FText, FCaret, 1)</c> + <c>Dec(FCaret)</c> 은
          이모지(UTF-16 2유닛)의 <b>반쪽만</b> 지워 깨진 문자를 남겼다. }
        var LNewPos := BackspaceTextPos(FText, FCaret);
        Delete(FText, LNewPos + 1, FCaret - LNewPos);
        FCaret := LNewPos;
      end
      else
      begin
        // 지울 것이 없다(맨 앞) — 값이 그대로이니 「바뀌었다」고 알리지 않는다.
        Key := #0;
        Exit;
      end;

      EnsureCaretVisible;
      DoChange;
      Invalidate;
    end;

    Key := #0;
    Exit;
  end;

  // #127 은 Ctrl+Backspace 가 보내는 제어 문자다 — 앞 낱말 시작까지 지운다.
  if Key = #127 then
  begin
    DeleteWord(False);
    Key := #0;
    Exit;
  end;

  if Key >= #32 then
  begin
    if FNumbersOnly and RefuseTyped(Key) then
    begin
      Key := #0;

      Exit;
    end;

    var LBefore := FText;
    InsertText(Key);
    Key := #0;
    if FAutoTab and (FText <> LBefore) and IsFilled then
    begin
      LeaveFull;
    end;

    Exit;
  end;

  Key := #0;   // 나머지 제어문자는 비프 방지용으로 소거
end;

procedure TCustomEdit.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  AMsg.Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

procedure TCustomEdit.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;

  { 주의: 0 이 아니면 VCL 이 <c>CM_DIALOGKEY</c> 로 넘기는 것을 그만두고 키를 그대로 흘려보낸다
    (<c>TWinControl.CNKeyDown</c>). 그래야 Enter·Esc 가 <c>KeyDown</c> 까지 내려온다. }
  case AMsg.CharCode of
    VK_RETURN:
      begin
        if eskReturn in FSpecialKeys then
        begin
          AMsg.Result := 1;
        end;
      end;

    VK_ESCAPE:
      begin
        if eskEscape in FSpecialKeys then
        begin
          AMsg.Result := 1;
        end;
      end;

    VK_TAB:
      begin
        if eskTab in FSpecialKeys then
        begin
          AMsg.Result := 1;
        end;
      end;
  end;
end;

procedure TCustomEdit.WMSetFocus(var AMsg: TWMSetFocus);
begin
  inherited;

  FCaretOn := True;
  Invalidate;
end;

procedure TCustomEdit.WMKillFocus(var AMsg: TWMKillFocus);
begin
  inherited;

  FMouseSel := False;
  Invalidate;
end;

procedure TCustomEdit.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton in [mbLeft, mbRight]) and not IsReadOnly then
    CommitVisibleComposition;

  if (AButton = mbLeft) and CanShowClearButton then
  begin
    if System.Types.PtInRect(ClearButtonRect, Point(AX, AY)) then
    begin
      Clear;
      Exit;
    end;
  end;

  { 주의: 지우기 버튼보다 <b>뒤에</b> 검사한다 — 두 버튼이 겹치지 않게 잡아 두었지만,
    겹치는 배치로 바뀌더라도 파괴적인 쪽(지우기)이 우선권을 갖는 편이 안전하다. }
  if (AButton = mbLeft) and CanShowKeyboardButton then
  begin
    if System.Types.PtInRect(KeyboardButtonRect, Point(AX, AY)) then
    begin
      ShowKeyboard;
      Exit;
    end;
  end;

  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { 오른쪽 클릭 — 메뉴는 WM_CONTEXTMENU 에서 뜬다. 여기서는 <b>메뉴가 뜨기 전에</b>
    포커스와 캐럿을 정리한다. }
  if AButton = mbRight then
  begin
    if CanFocus and (not Focused) then
    begin
      SetFocus;
    end;

    { 주의: 선택 <b>밖</b>을 눌렀을 때만 캐럿을 옮긴다. 선택해 두고 오른쪽 클릭해 "복사"를
      고르는 것이 이 메뉴의 가장 흔한 쓰임이라, 그 선택을 지우면 메뉴가 무의미해진다. }
    var LHit := PosAtX(AX);
    if (LHit < SelLo) or (LHit > SelHi) then
    begin
      Deselect;
      FSelAnchor := LHit;
      FCaret := LHit;
      FCaretOn := True;
      EnsureCaretVisible;
      Invalidate;
    end;

    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if not Focused then
  begin
    SetFocus;
  end;

  var LPos := PosAtX(AX);
  if ssShift in AShift then
  begin
    MoveCaret(LPos, True);
  end
  else
  begin
    Deselect;
    FSelAnchor := LPos;
    FCaret := LPos;
    FCaretOn := True;
    EnsureCaretVisible;
    Invalidate;
  end;

  FMouseSel := True;
  MouseCapture := True;
end;

procedure TCustomEdit.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  // 지우기(X) 버튼 hover 상태 갱신 — 변경 시에만 재그림
  var LNewHover := CanShowClearButton and System.Types.PtInRect(ClearButtonRect, Point(AX, AY));
  if LNewHover <> FClearHover then
  begin
    FClearHover := LNewHover;
    Invalidate;
  end;

  var LNewKbHover := CanShowKeyboardButton and
    System.Types.PtInRect(KeyboardButtonRect, Point(AX, AY));
  if LNewKbHover <> FKeyboardHover then
  begin
    FKeyboardHover := LNewKbHover;
    Invalidate;
  end;

  if FMouseSel then
  begin
    FCaret := PosAtX(AX);
    EnsureCaretVisible;
    Invalidate;
  end;
end;

procedure TCustomEdit.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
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

  MouseCapture := False;
  FMouseSel := False;

  // 앵커와 캐럿이 같으면 선택 해제(단순 클릭)
  if FSelAnchor = FCaret then
  begin
    Deselect;
  end;
end;

{ 창 없는 컨트롤에는 WM_LBUTTONDBLCLK 이 오지 않고 이 메서드가 불린다. }
procedure TCustomEdit.DoubleClick(X, Y: Single);
begin
  SelectWordAt(PosAtX(X));
  { 두 번째 누름(MouseDown)이 시작한 끌기 — 조금만 움직여도 고른 낱말이 풀린다 }
  FMouseSel := False;

  inherited;
end;

procedure TCustomEdit.SelectWordAt(APos: Integer);
begin
  // 단어 선택 — 같은 종류(공백·낱말·기호)가 이어지는 구간(윈도우 에디트와 같다)
  var LLen := Length(FText);
  if LLen = 0 then
  begin
    Exit;
  end;

  { 암호는 낱말의 경계를 드러내지 않는다 }
  if ShownText <> FText then
  begin
    SelectAll;

    Exit;
  end;

  var LAt := EnsureRange(APos, 0, LLen - 1);
  var LKind := WordCharClass(FText[LAt + 1]);
  var LStart := LAt;
  while (LStart > 0) and (WordCharClass(FText[LStart]) = LKind) do
  begin
    Dec(LStart);
  end;

  var LEnd := LAt + 1;
  while (LEnd < LLen) and (WordCharClass(FText[LEnd + 1]) = LKind) do
  begin
    Inc(LEnd);
  end;

  SelectRange(LStart, LEnd);
end;

procedure TCustomEdit.WMTimer(var AMsg: TWMTimer);
begin
  if Focused then
  begin
    FCaretOn := not FCaretOn;
    Invalidate;
  end;
end;

procedure TCustomEdit.WMSize(var AMsg: TWMSize);
begin
  inherited;

  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomEdit.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  // 마우스가 컨트롤에 들어오면 지우기(X) 버튼 표시 갱신
  if not FMouseInside then
  begin
    FMouseInside := True;
    ChangeVisualState(ssHover);
    Invalidate;
  end;
end;

procedure TCustomEdit.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  // 마우스가 컨트롤을 벗어나면 hover 해제 + 지우기 버튼 표시 갱신(포커스 없으면 숨김)
  if FMouseInside or FClearHover then
  begin
    FMouseInside := False;
    FClearHover := False;
    ChangeVisualState(ssNormal);
    Invalidate;
  end;
end;

procedure TCustomEdit.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // a flat look keeps its corners square, except where this edit's own style (a border-radius in a style sheet) asks for
  // round ones
  var LSquare := BeginStyledCorners(ResolvedStyle(ssNormal).Radius);
  try
    PaintEditD2D(ACanvas);
  finally
    EndStyledCorners(LSquare);
  end;
end;

procedure TCustomEdit.PaintEditD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 비활성 > 포커스 > 일반 }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if Focused then
  begin
    LState := ssFocus;
  end;

  var LStyle := ResolvedStyle(LState);
  ApplyOwnColors(LState, LStyle);

  { 외형 — 코너 반지름은 전역 설정(radius.md)을 따른다(모든 에디터 동일). device px }
  var LRadius := ControlRadius(LStyle.Radius, CurrentPPI);
  { embedded(비-standalone) 모드는 컨테이너를 사각으로 꽉 채운다 — 라운드 없음 }
  if not FStandalone then
  begin
    LRadius := 0;
  end;

  { 상태(보통·호버·포커스·비활성) + 필수 여부 → 색·두께. 규칙은 Vcl.InputStyle 이 소유한다.
    포커스를 두께로 표현하므로 필수 색이 포커스 중에도 유지된다(리뷰 62). }
  var LVisual := ResolveInputVisual(
    InputStateOf(Enabled, Focused, FMouseInside), FRequired);

  { hover 전환 — 색이 서서히 넘어가게 한다. 포커스·비활성 상태는 hover 와 무관하게
    색이 정해지므로 그때는 섞지 않는다(섞으면 포커스 색이 흐려진다). }
  var LHoverT := HoverAlpha;
  if (LHoverT > 0) and (LHoverT < 1) and Enabled and not Focused then
  begin
    var LVisualNormal := ResolveInputVisual(InputStateOf(True, False, False), FRequired);
    var LVisualHover := ResolveInputVisual(InputStateOf(True, False, True), FRequired);

    LVisual.BgColor := BlendPartColor(LVisualNormal.BgColor, LVisualHover.BgColor, LHoverT);
    LVisual.BorderColor := BlendPartColor(LVisualNormal.BorderColor, LVisualHover.BorderColor, LHoverT);
    LVisual.TextColor := BlendPartColor(LVisualNormal.TextColor, LVisualHover.TextColor, LHoverT);
  end;

  { 테두리 두께는 FrameBorderWidth 가 단일 출처다 — 오버레이 인셋(FrameInset)이 같은
    값을 보게 하려는 것이다. 여기서 따로 계산하면 둘이 조용히 어긋난다. }
  var LBorderWidth := FrameBorderWidth;

  { 배경 — 직사각형(기존)이면 FillRect, radius 지정 시에만 FillRoundRect }
  var LBg: TColor;
  if ResolveStyleColor(LStyle.Bg, LVisual.BgColor, LBg) then
  begin
    if LRadius > 0 then
    begin
      { 코너 삼각형을 부모색으로 메움 — 둥근모서리 바깥 흰 점 아티팩트 방지 }
      D2D.FillRect(ClientRect, ParentBgColor);
      D2D.FillRoundRect(ClientRect, LRadius, LBg);
    end
    else
    begin
      D2D.FillRect(ClientRect, LBg);
    end;
  end;

  { 테두리 — 상태 규칙은 Vcl.InputStyle 이 단일 출처다(호버·비활성 포함).
    필수는 색으로, 포커스는 두께로 표현해 둘이 공존한다 — 포커스가 필수 표시를 덮어쓰면
    필수 항목을 입력하는 순간 강조가 사라진다. }
  if FStandalone then
  begin
    var LBorderColor: TColor;
    if ResolveStyleColor(LStyle.BorderColor, LVisual.BorderColor, LBorderColor) then
    begin
      { 주의: 오류 상태가 <b>모든 것을 이긴다</b> — 필수·호버·포커스 색보다 우선이다.
        지금 사용자가 알아야 할 것은 "필수 항목이다"가 아니라 "값이 잘못됐다"이기 때문이다.
        (포커스는 색이 아니라 <b>두께</b>로 표현되므로 오류 색과 공존한다.)
        고르는 곳은 <c>InputMarkedBorderColor</c> 하나다 — 메모·날짜 선택기와 같은 규칙.
        필수도 다시 넘긴다: 시트가 테두리색을 정해 둔 칸에서도 필수 표시가 남는다. }
      LBorderColor := InputMarkedBorderColor(LBorderColor, Enabled, FRequired, FErrorText <> '');

      RenderBorderStyle(D2D, ClientRect, FBorderLine, LBorderColor, LBorderWidth, LRadius,
        CurrentPPI, Focused, 1.0);
    end;
  end;

  { 폰트 오버라이드 — 스타일이 폰트를 지정한 경우에만(미지정이면 기존 Font 유지) }
  if (LStyle.FontName <> '') or (LStyle.FontSize >= 0) or LStyle.FontStyleSet then
  begin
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
  end;

  { 주의: 칸 내용을 <b>직접 그리는</b> 컨트롤(색·선모양 콤보 등)은 여기서 아무 것도 쓰지 않는다.
    글자를 먼저 그린 뒤 덮는 방법도 있지만, 그러면 덮는 사각형이 조금만 어긋나도 밑글자가
    비어져 나온다. 아예 건너뛰고 PaintOverlay 에서 같은 D2D 세션으로 그린다. }
  if not PaintsText then
  begin
    { 오버레이(드롭다운 버튼 등)는 그대로 그린다 — 칸 <b>내용</b>만 대신 그리는 것이다.
      지우기·가상자판 버튼은 건너뛴다. 글자가 없는 칸에서 지울 것이 없다. }
    PaintOverlay(D2D);

    Exit;
  end;

  var LDisp := DisplayText;
  var LCR := GetEditContentRect;
  D2D.PushClip(Rect(LCR.Left - 1, 0, LCR.Right + 1, Height));

  { 포커스가 있어도 글을 치기 전까지는 보인다. 델파이는 포커스를 받으면 지워, 무엇을 넣는 칸인지 알 수 없게 된다 }
  var LShowsHint := (LDisp = '') and (FPlaceholder <> '');
  if LShowsHint then
  begin
    { placeholder 색 — 부분(part) 스타일. 미설정이면 기존과 동일한 토큰으로 폴백. }
    var LPlaceholderColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('placeholder', LState).Fg, Theme('input.placeholder'), LPlaceholderColor);
    D2D.DrawText(FPlaceholder, LCR.Left, (Height - D2D.TextHeight(FPlaceholder)) div 2, LPlaceholderColor);
  end;

  { 포커스가 있으면 안내문 위에 캐럿을 그린다 }
  if (not LShowsHint) or Focused then
  begin
    { 텍스트 높이 기준으로 세로 중앙 정렬 — 선택/IME/캐럿 모두 이 높이에 맞춘다.
      (고정 여백 방식은 작은 높이의 에디트에서 캐럿이 쪼그라드는 문제가 있었다.) }
    { 주의: 글자 높이는 <b>내용과 무관</b>해야 한다. 문자열마다 재면 입력할 때마다 세로 위치가
      흔들리고, IME 조합 위치와도 어긋난다. TextLineHeight 하나만 쓴다 — IME 쪽도 같은
      것을 부른다. }
    var LTextH := TextLineHeight;
    var LTextY := (Height - LTextH) div 2;

    { 선택/조합 강조 배경 색 — 부분(part) 스타일. 선택 영역과 IME 조합 밑줄이 같은 색을
      서로 다른 alpha 로 함께 쓴다(원래도 같은 토큰이었다). }
    var LSelectionColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('selection', LState).Bg, Theme('input.border.focus'), LSelectionColor);

    { 주의: <b>목록 전용 칸은 <u>고른 글자가 없어도</u> 칠한다.</b> 여기서 선택은 「글자 일부를
      골랐다」가 아니라 <b>「이 칸이 지금 대상이다」</b>라는 뜻인데, 그 컨트롤은 타이핑이
      없어 <c>HasSel</c> 이 거짓일 때가 많다 — <c>HasSel</c> 만 보면 <c>SelectionFillsField</c> 를
      켜도 <b>칠이 한 번도 안 걸린다</b>.
      주의: 포커스가 없으면 여전히 안 칠한다 — 창에 콤보가 여럿이면 전부 물들어 버린다. }
    var LFillWhole := SelectionFillsField and Focused;

    { 선택 영역 배경 — HideSelection=True(기본) 면 포커스 없을 때 숨김 }
    if ShowsSelectionBg and (HasSel or LFillWhole) and (FImeComp = '') and
       (Focused or not FHideSelection) then
    begin
      var LX1 := Round(TextLeft + MeasureUpTo(LDisp, SelLo));
      var LX2 := Round(TextLeft + MeasureUpTo(LDisp, SelHi));

      { 목록 전용 콤보 등 — 글자 폭이 아니라 칸 전체를 반전한다(SelectionFillsField). }
      if SelectionFillsField then
      begin
        { 주의: <b>세로도 채운다 — 글자 줄 높이가 아니라 <u>테두리 안쪽 전체</u>다.</b>
          가로만 칸 폭으로 늘리고 세로는 글자 높이 그대로면 칸 안에 <b>띠
          하나가 뜬</b> 모양이 된다. 「이 칸이 지금 대상이다」를
          뜻하려면 칸이 통째로 물들어야 한다 — 윈도우의 목록 콤보가 그렇게 한다.
          주의: <b>드롭다운 단추는 뺀다</b>(<c>RightReservedWidth</c>) — 그 자리는 <b>누를 것</b>
          이지 고른 값이 아니다. 덮으면 단추가 선택의 일부처럼 보인다.
          주의: <b>둥근 모서리를 따라간다</b> — 각진 사각형으로 칠하면 모서리에서 테두리 밖으로
          삐져나온다. 안쪽으로 물러난 만큼 반지름도 줄인다. }
        var LInset := MulDiv(2, CurrentPPI, 96);
        var LFill := Rect(LInset, LInset,
          SelectionRightEdge - LInset, Height - LInset);

        D2D.FillRoundRect(LFill, Max(FrameRadius - LInset, 0), LSelectionColor, 0.40);
      end
      else
      begin
        D2D.FillRect(Rect(LX1, LTextY, LX2, LTextY + LTextH), LSelectionColor, 0.40);
      end;
    end;

    { IME 조합 중 — 밑줄 대신 선택된 형태(배경 강조)로 표시 (텍스트 전에 그린다) }
    if FImeComp <> '' then
    begin
      var LU1 := Round(TextLeft + MeasureUpTo(LDisp, FCaret));
      var LU2 := Round(TextLeft + MeasureUpTo(LDisp, FCaret + Length(FImeComp)));
      D2D.FillRect(Rect(LU1, LTextY, LU2, LTextY + LTextH), LSelectionColor, if FImeTargetLength > 0 then 0.15 else 0.40);
      if FImeTargetLength > 0 then
      begin
        var LT1 := Round(TextLeft + MeasureUpTo(LDisp, FCaret + FImeTarget));
        var LT2 := Round(TextLeft + MeasureUpTo(LDisp, FCaret + FImeTarget + FImeTargetLength));
        D2D.FillRect(Rect(LT1, LTextY, LT2, LTextY + LTextH), LSelectionColor, 0.40);
      end;
    end;

    { 텍스트 색 — transparent 면 텍스트/캐럿 미출력 }
    var LFgColor: TColor;
    if ResolveStyleColor(LStyle.Fg, Theme('input.fg'), LFgColor) then
    begin
      AdjustTextColor(LState, LFgColor);

      // Draw the same literal text used for caret and selection positions, including ampersands.
      DrawShownText(LDisp, TextLeft, LTextY, TColorArgb.FromColor(LFgColor));

      { 캐럿 — 텍스트 높이만큼, 세로 중앙 }
      { 읽기 전용이어도 캐럿은 보인다(윈도우 에디트) — 고르기 전용 콤보처럼 칸을 고칠 수 없는 쪽만 숨긴다 }
      if Focused and FCaretOn and ((not IsReadOnly) or ReadOnly) then
      begin
        var LCx := Round(TextLeft + MeasureUpTo(LDisp, DisplayCaret));
        D2D.FillRect(Rect(LCx, LTextY, LCx + 2, LTextY + LTextH), PickColor(LStyle.CaretColor, LFgColor));
      end;
    end;
  end;

  D2D.PopClip;

  { the search icon, in the secondary text color }
  if FSearchIcon and SvgIcons.Contains('search') then
  begin
    var LIconRect := SearchIconRect;
    SvgIcons.Draw('search', D2D, LIconRect.Left, LIconRect.Top, LIconRect.Width, Theme('text.secondary'));
  end;

  { X 지우기 버튼 렌더 — 반투명 원 배경 + X 글리프. 마우스 hover 시 배경이 진해진다. }
  if CanShowClearButton then
  begin
    var LBtnRect := ClearButtonRect;

    // 반투명 원 배경 — hover 시 더 진하게
    var LCircleCX := (LBtnRect.Left + LBtnRect.Right) div 2;
    var LCircleCY := (LBtnRect.Top + LBtnRect.Bottom) div 2;
    var LCircleR := MulDiv(8, CurrentPPI, 96);   // 96DPI 논리 반지름 8(지름 16)
    var LBgAlpha: Single := 0.10;
    if FClearHover then
    begin
      LBgAlpha := 0.45;
    end;

    { 지우기 버튼 원 배경/아이콘 색 — 부분(part) 스타일. }
    var LClearPartStyle := ResolvedPartStyle('clearbutton', LState);
    var LClearBgColor: TColor;
    ResolveStyleColor(LClearPartStyle.Bg, Theme('text.secondary'), LClearBgColor);
    D2D.FillCircle(LCircleCX, LCircleCY, LCircleR, LClearBgColor, LBgAlpha);

    // X 글리프 — hover 시 더 선명
    var LXAlpha: Single := 0.7;
    if FClearHover then
    begin
      LXAlpha := 1.0;
    end;

    var LFgColor: TColor;
    if ResolveStyleColor(LClearPartStyle.Fg, Theme('input.fg'), LFgColor) then
    begin
      if SvgIcons.Contains('close') then
      begin
        // 96DPI 논리 크기 12를 현재 DPI 로 스케일
        var LIconSize := MulDiv(12, CurrentPPI, 96);
        var LIconX := (LBtnRect.Left + LBtnRect.Right - LIconSize) div 2;
        var LIconY := (LBtnRect.Top + LBtnRect.Bottom - LIconSize) div 2;
        SvgIcons.Draw('close', D2D, LIconX, LIconY, LIconSize, LFgColor, LXAlpha);
      end
      else
      begin
        { close 아이콘 미등록 시 캔버스 헬퍼로 X 대체(96DPI 기준 폭 8) }
        var LCX := (LBtnRect.Left + LBtnRect.Right) div 2;
        var LCY := (LBtnRect.Top + LBtnRect.Bottom) div 2;
        D2D.DrawClose(LCX, LCY, MulDiv(8, CurrentPPI, 96), LFgColor, LXAlpha, 1.5);
      end;
    end;
  end;

  { 가상 키보드 버튼 — 지우기 버튼과 같은 결(반투명 원 배경 + 글리프)로 그린다. }
  if CanShowKeyboardButton then
  begin
    var LKbRect := KeyboardButtonRect;
    var LKbCX := (LKbRect.Left + LKbRect.Right) div 2;
    var LKbCY := (LKbRect.Top + LKbRect.Bottom) div 2;

    var LKbBgAlpha: Single := 0.10;
    var LKbAlpha: Single := 0.7;
    if FKeyboardHover then
    begin
      LKbBgAlpha := 0.45;
      LKbAlpha := 1.0;
    end;

    var LKbPartStyle := ResolvedPartStyle('clearbutton', LState);
    var LKbBgColor: TColor;
    ResolveStyleColor(LKbPartStyle.Bg, Theme('text.secondary'), LKbBgColor);
    D2D.FillCircle(LKbCX, LKbCY, MulDiv(8, CurrentPPI, 96), LKbBgColor, LKbBgAlpha);

    var LKbFgColor: TColor;
    if ResolveStyleColor(LKbPartStyle.Fg, Theme('input.fg'), LKbFgColor) then
    begin
      if SvgIcons.Contains('keyboard') then
      begin
        var LIconSize := MulDiv(12, CurrentPPI, 96);
        SvgIcons.Draw('keyboard', D2D, (LKbRect.Left + LKbRect.Right - LIconSize) div 2,
          (LKbRect.Top + LKbRect.Bottom - LIconSize) div 2, LIconSize, LKbFgColor, LKbAlpha);
      end
      else
      begin
        { 주의: 아이콘이 등록돼 있지 않다 — 지우기 버튼도 같은 폴백을 갖고 있다.
          자판 모양(테두리 + 키 점 한 줄 + 스페이스바)을 사각형만으로 그린다.
          정수 사각형 오버로드만 쓰는 것은 의도다 — 이 크기(12px 남짓)에서는 부동소수
          좌표가 반픽셀에 걸려 흐려진다. }
        var LDot := Max(1, MulDiv(1, CurrentPPI, 96));
        var LW := MulDiv(12, CurrentPPI, 96);
        var LH := MulDiv(9, CurrentPPI, 96);
        var LBox := Rect(LKbCX - LW div 2, LKbCY - LH div 2, LKbCX + LW div 2, LKbCY + LH div 2);

        { 테두리 — 네 변을 얇은 사각형으로 }
        D2D.FillRect(Rect(LBox.Left, LBox.Top, LBox.Right, LBox.Top + LDot), LKbFgColor, LKbAlpha);
        D2D.FillRect(Rect(LBox.Left, LBox.Bottom - LDot, LBox.Right, LBox.Bottom), LKbFgColor, LKbAlpha);
        D2D.FillRect(Rect(LBox.Left, LBox.Top, LBox.Left + LDot, LBox.Bottom), LKbFgColor, LKbAlpha);
        D2D.FillRect(Rect(LBox.Right - LDot, LBox.Top, LBox.Right, LBox.Bottom), LKbFgColor, LKbAlpha);

        { 키 점 — 위쪽 한 줄 }
        var LStepX := Max(LDot * 2, (LBox.Width - LDot * 4) div 3);
        for var I := 0 to 2 do
        begin
          var LDx := LBox.Left + LDot * 2 + LStepX * I;
          D2D.FillRect(Rect(LDx, LBox.Top + LDot * 2, LDx + LDot, LBox.Top + LDot * 3),
            LKbFgColor, LKbAlpha);
        end;

        { 스페이스바 — 아래쪽 가운데 가로줄 }
        D2D.FillRect(Rect(LBox.Left + LDot * 3, LBox.Bottom - LDot * 3,
          LBox.Right - LDot * 3, LBox.Bottom - LDot * 2), LKbFgColor, LKbAlpha);
      end;
    end;
  end;

  // 서브클래스 오버레이 — 같은 D2D 세션에서 버튼/스핀을 그릴 수 있도록 EndDraw 직전에 호출
  PaintOverlay(D2D);
end;

function TCustomEdit.SelectionFillsField: Boolean;
begin
  Result := False;
end;

function TCustomEdit.PaintsText: Boolean;
begin
  Result := True;
end;

procedure TCustomEdit.PaintOverlay(AD2D: TD2DCanvas);
begin
  // 기본 구현: 아무 동작도 하지 않음. 서브클래스에서 override 해 오버레이 렌더링 구현
end;

{$REGION 'IME'}
function TCustomEdit.TakesComposedText: Boolean;
begin
  Result := (FPasswordChar = #0) and not FNumbersOnly and (FImeMode <> imDisable);
end;

procedure TCustomEdit.EndComposition(AKeeps: Boolean);
begin
  if AKeeps then
    CommitVisibleComposition;
  if FImeComp <> '' then
    CancelComposition;
end;

procedure TCustomEdit.ApplyImeMode;
begin
  var LMode := if TakesComposedText then FImeMode else imDisable;
  if not HandleAllocated or (LMode = imDontCare) then
  begin
    Exit;
  end;

  ImeApply(Handle, LMode, FImeSavedContext);
end;

procedure TCustomEdit.SetIme(AWindow: HWND);
begin
  ApplyImeMode;
end;

procedure TCustomEdit.ResetIme(AWindow: HWND);
begin
  ImeRestore(WindowHandle, FImeSavedContext);
end;

procedure TCustomEdit.SetImeMode(AValue: TImeMode);
begin
  if FImeMode = AValue then
  begin
    Exit;
  end;

  { 모드를 바꾸기 전에 이전 모드가 떼어낸 것을 되돌린다. }
  if HandleAllocated then
  begin
    ImeRestore(Handle, FImeSavedContext);
  end;

  FImeMode := AValue;

  { 지금 포커스를 쥐고 있으면 즉시 반영한다 — 다음 포커스까지 기다릴 이유가 없다. }
  if Focused then
  begin
    ApplyImeMode;
  end;
end;

procedure TCustomEdit.WMInputLangChange(var AMsg: TMessage);
begin
  inherited;

  if Focused then
  begin
    ApplyImeMode;
  end;
end;

function TCustomEdit.GetImeStr(AType: DWORD): string;
begin
  Result := ImeGetString(Handle, AType);
end;

function TCustomEdit.TextBaseline: Single;
begin
  { 주의: 재기 전용 캔버스로 잰다 — 설계 중에는 핸들·D2D 가 아직 없을 수 있다. 글꼴은 Font(스타일이 글꼴을
    따로 정하지 않은 보통 경우). }
  var LD2D := TD2DCanvas.Create;
  try
    LD2D.PPI := CurrentPPI;
    LD2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);

    var LLineHeight, LBaseline: Single;
    LD2D.MeasureTextLine(LLineHeight, LBaseline);
    if LLineHeight <= 0 then
    begin
      Exit(inherited TextBaseline);
    end;

    { Paint 와 같은 식: 줄 높이(올림)를 정수로 가운데에 놓는다. }
    Result := (Height - Ceil(LLineHeight)) div 2 + LBaseline;
  finally
    LD2D.Free;
  end;
end;

function TCustomEdit.TextLineHeight: Integer;
begin
  { 주의: D2D 는 첫 칠 전에는 없다. 그리고 IME 메시지는 칠하기 밖에서 온다 —
    즉 이 경로에서 D2D 가 nil 인 것은 예외가 아니라 <b>정상적인 상태</b>다.
    그때 0 을 쓰면 조합 위치가 (Height-0)/2 = 컨트롤 한가운데가 되어
    실제 글자가 그려지는 자리보다 아래로 내려간다. 조합이 확정되는 순간 우리 글자가
    제자리에 그려지면서 <b>글자가 위로 튀는</b> 것처럼 보인다.
    nil 검사로 AV 만 막고 0 을 흘려보내면 기능이 조용히 어긋난다 — 대체값을 줘야 한다. }

  { 먼저 캔버스를 확보한다 — 그러면 그리기와 <b>같은 엔진으로</b> 재게 되어
    아래 GDI 대체값에 기대지 않아도 된다. }
  InitD2D;

  if D2D <> nil then
  begin
    Result := D2D.TextHeight('가');
    if Result > 0 then
    begin
      Exit;
    end;
  end;

  { D2D 가 아직 없을 때의 대체값 — 같은 글꼴로 GDI 로 잰다. 0 을 돌려주지 않는 것이 요점. }
  Canvas.Font := Font;
  Result := Canvas.TextHeight('가');
  if Result <= 0 then
  begin
    Result := Abs(Font.Height);
  end;
end;

procedure TCustomEdit.UpdateImePosition;
begin
  { 주의: 그리기와 <b>같은</b> 높이를 써야 한다. 두 곳이 각자 재면 조합 중과 확정 후의
    세로 위치가 어긋나고, 그 차이가 곧 "글자가 튄다"로 보인다. }
  var LLineH := TextLineHeight;

  var LDisp := DisplayText;
  var LTop := (Height - LLineH) div 2;
  var LCx := Round(TextLeft + MeasureUpTo(LDisp, FCaret));
  var LTarget := Round(TextLeft + MeasureUpTo(LDisp, FCaret + (if FImeComp = '' then 0 else FImeTarget)));
  ImeSetCompositionPos(Handle, Point(LCx, LTop), Point(LTarget, LTop), LLineH, ClientRect);
end;

function TCustomEdit.GetImeComposing: Boolean;
begin
  Result := FImeComp <> '';
end;

function TCustomEdit.GetTextWithComposition: string;
begin
  { DisplayText 가 이미 '조합 문자열을 캐럿 위치에 끼운 표시용' 문자열을 만든다 —
    화면과 어긋나지 않도록 같은 것을 쓴다. }
  Result := DisplayText;
end;

function TCustomEdit.IsFilled: Boolean;
begin
  Result := (FMaxLength > 0) and (Length(FText) >= FMaxLength) and (FCaret = Length(FText));
end;

procedure TCustomEdit.DoCompositionChange;
begin
  if Assigned(FOnCompositionChange) then
  begin
    FOnCompositionChange(Self);
  end;
end;

procedure TCustomEdit.CommitVisibleComposition;
begin
  if FImeComp = '' then
    Exit;
  var Composition := FImeComp;
  CancelComposition;
  Composition := AskedText(Composition);
  if Composition <> '' then
    InsertText(Composition);
end;

procedure TCustomEdit.CancelComposition;
begin
  { 주의: HandleAllocated 를 먼저 묻는다 — Handle 을 읽는 것만으로 <b>창이 만들어진다</b>.
    아직 Parent 가 없으면 거기서 EInvalidOperation 으로 죽는다. }
  if HandleAllocated then
  begin
    ImeCancel(Handle);
  end;

  if FImeComp = '' then
  begin
    Exit;
  end;

  FImeComp := '';
  Invalidate;
  DoCompositionChange;
end;

procedure TCustomEdit.WMImeStartComposition(var AMsg: TMessage);
begin
  FImeComp := '';

  { 주의: 조합이 시작되면 선택한 글자를 지우고 그 자리에 쓴다. 이것은 <b>편집</b>이다 — 읽기 전용이면 하지 않고
    (목록 전용 콤보에서 한글 키 한 번에 값이 비었다), 되돌릴 수 있게 기록하고, 값이 바뀌었음을 알린다. }
  if HasSel and not IsReadOnly then
  begin
    PushUndo(0);
    DeleteSelection;   // 조합 시작 시 선택 내용 대체
    DoChange;
  end;

  UpdateImePosition;
  AMsg.Result := 0;    // 기본 조합 창 억제(인라인 직접 렌더링)
end;

procedure TCustomEdit.WMImeComposition(var AMsg: TMessage);
begin
  { 주의: 한글은 앞 글자의 확정과 다음 글자의 조합이 <b>한 메시지</b>로 온다. 둘 다 먼저 읽어 둔다 — 넣은 글자의
    OnChange 가 모달 루프(콤보의 목록)를 열면 그것이 닫힐 때까지 돌아오지 않아, 다음 글자가 보이지도 걸러지지도 않는다.
    돌아온 뒤의 조합은 그 사이 온 메시지들의 것이므로 여기서 옛것으로 되돌리지 않는다. }
  var LComposing := '';
  if (AMsg.LParam and GCS_COMPSTR) <> 0 then
  begin
    LComposing := GetImeStr(GCS_COMPSTR);
    FImeCursor := ImeCursor(Handle, Length(LComposing));
    ImeTarget(Handle, FImeTarget, FImeTargetLength);
  end;

  if (AMsg.LParam and GCS_RESULTSTR) <> 0 then   // 확정 문자열 삽입
  begin
    var LS := GetImeStr(GCS_RESULTSTR);
    FImeComp := LComposing;
    if LS <> '' then
    begin
      LS := AskedText(LS);
      if FreedInEvent then
      begin
        Exit;
      end;

      if LS <> '' then
      begin
        InsertText(LS);
      end;
    end;
  end;

  if (AMsg.LParam and GCS_COMPSTR) <> 0 then      // 조합 중 문자열 갱신
  begin
    if (AMsg.LParam and GCS_RESULTSTR) = 0 then
    begin
      FImeComp := LComposing;
    end;

    EnsureCaretVisible;
    UpdateImePosition;
  end;

  Invalidate;

  { 조합 글자가 바뀌었음을 알린다 — 검색 강조처럼 '보이는 대로' 반응해야 하는 소비자용.
    OnChange 는 여기서 발생시키지 않는다(미확정 글자에 필터·검증이 반응하면 안 된다). }
  DoCompositionChange;

  AMsg.Result := 0;
end;

procedure TCustomEdit.WMImeEndComposition(var AMsg: TMessage);
begin
  { 주의: <b>END 를 RESULTSTR 보다 먼저 보내는 입력기가 있다.</b> 그런 입력기에서
    <c>TCustomTextEditor</c> 는 여기서 미확정 임시 텍스트를 지워야 한다 — 그쪽은 조합 글자를
    <b>문서에 진짜 넣기</b> 때문에, 안 지우면 뒤따르는 RESULTSTR 이 결과를 또 넣어 중복된다.

    <b>이 컨트롤에는 그 방어가 필요 없다</b> — <c>FImeComp</c> 는 <c>DisplayText</c> 가
    표시용 문자열을 만들 때만 끼우는 <b>화면 겹침</b>이고 <c>FText</c> 에는 들어가지 않는다.
    그래서 END 가 먼저 와도 여기서 지우는 것은 겹침뿐이고, 본문은 RESULTSTR 이 InsertText 로
    <b>한 번만</b> 넣는다.

    주의: TextEditor 를 보고 여기에도 같은 가드를 옮겨 오지 말 것 — 죽은 코드가 된다. }
  FImeComp := '';
  Invalidate;

  { 조합이 끝났음도 알린다 — 구독자가 조합 잔상을 지우고 확정 텍스트로 맞출 수 있게. }
  DoCompositionChange;

  AMsg.Result := 0;
end;

procedure TCustomEdit.WMImeRequest(var AMsg: TMessage);
begin
  if (FPasswordChar <> #0) or IsReadOnly then
  begin
    AMsg.Result := 0;
    Exit;
  end;

  var LStart := SelStart;
  var LLength := SelLength;
  if ImeReconverts(AMsg, FText, LStart, LLength) then
  begin
    SelStart := LStart;
    SelLength := LLength;
  end;
end;

procedure TCustomEdit.WMImeChar(var AMsg: TMessage);
begin
  // 확정 문자는 GCS_RESULTSTR 에서 이미 삽입 → WM_CHAR 중복 생성 방지를 위해 소거
  AMsg.Result := 0;
end;
{$ENDREGION}

procedure TCustomEdit.SetText(const AValue: string);
begin
  if FText = ShownTextOf(AValue) then
  begin
    Exit;
  end;

  AssignText(AValue);
  TextAssigned;
end;

procedure TCustomEdit.TextAssigned;
begin
  { 폼을 읽는 중의 값은 바뀐 것이 아니라 처음 값이다 }
  if [csLoading, csDestroying] * ComponentState = [] then
  begin
    NotifyChange;
  end;
end;

procedure TCustomEdit.AssignText(const AValue: string);
begin
  { 프로그램이 넣은 글은 되돌릴 것이 아니라 새 출발점이다 }
  if FUserChanges = 0 then
  begin
    KeepEdit;
  end;

  FText := ShownTextOf(AValue);

  { 주의: <b>포커스가 없으면 캐럿을 <u>앞</u>에 둔다</b>.
    프로그램이 세운 값은 <b>앞부터</b> 보여야 한다 — 긴 경로가 <c>…\bin\demo-out</c> 처럼
    <b>끝만 보이면</b> 어느 폴더인지 알 수 없다.
    주의: <b><c>FScrollX := 0</c> 만으로는 안 된다</b> — 바로 다음 <c>EnsureCaretVisible</c> 가
      캐럿(끝)을 보이려고 <b>다시 끝으로 민다</b>. 캐럿 자체를 옆으로 옮겨야 한다.
    주의: <b>포커스가 있으면 끝이다</b> — 사람이 그 칸에서 일하는 중이라 이어
      써 넣는 편이 자연스럽다. }
  if Focused then
  begin
    FCaret := TypingEnd;
  end
  else
  begin
    FCaret := 0;
  end;

  Deselect;
  FScrollX := 0;
  FModified := False;
  ClearUndo;
  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomEdit.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly <> AValue then
  begin
    FReadOnly := AValue;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetPasswordChar(AValue: Char);
begin
  if FPasswordChar <> AValue then
  begin
    FPasswordChar := AValue;
    if Focused then
    begin
      ImeRestore(Handle, FImeSavedContext);
      ApplyImeMode;
    end;

    Invalidate;
  end;
end;

procedure TCustomEdit.SetPlaceholder(const AValue: string);
begin
  if FPlaceholder <> AValue then
  begin
    FPlaceholder := AValue;
    Invalidate;
  end;
end;

function TCustomEdit.GetSelStart: Integer;
begin
  Result := SelLo;
end;

procedure TCustomEdit.SetSelStart(AValue: Integer);
begin
  var LPrevStart := GetSelStart;
  FCaret := EnsureRange(AValue, 0, Length(FText));
  Deselect;
  EnsureCaretVisible;
  Invalidate;
  if GetSelStart <> LPrevStart then
  begin
    DoSelect;
  end;
end;

function TCustomEdit.GetSelLength: Integer;
begin
  Result := SelHi - SelLo;
end;

procedure TCustomEdit.SetSelLength(AValue: Integer);
begin
  var LPrevStart := GetSelStart;
  var LPrevLen := GetSelLength;
  if AValue <= 0 then
  begin
    Deselect;
  end
  else
  begin
    FSelAnchor := SelLo;
    FCaret := EnsureRange(FSelAnchor + AValue, 0, Length(FText));
  end;

  EnsureCaretVisible;
  Invalidate;
  if (GetSelStart <> LPrevStart) or (GetSelLength <> LPrevLen) then
  begin
    DoSelect;
  end;
end;

function TCustomEdit.GetSelText: string;
begin
  if HasSel then
  begin
    Result := Copy(FText, SelLo + 1, SelHi - SelLo);
  end
  else
  begin
    Result := '';
  end;
end;

procedure TCustomEdit.Clear;
begin
  { 사용자 제스처(X 버튼 등) 경로 — 실행 취소에 남긴다. SetText 로 지우면 실행 취소 기록까지 사라져, 실수로 누른 X 를
    되돌릴 길이 없다. }
  ReplaceTextByUser('');
end;

procedure TCustomEdit.UpdateEditRect;
begin
  // D2D 자체 레이아웃 — Win32 EM_SETRECT 불필요. 호환용.
  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomEdit.ReplaceTextByUser(const AValue: string);
begin
  var LShown := ShownTextOf(AValue);
  if FText = LShown then
  begin
    Exit;
  end;

  PushUndo(Length(LShown));
  FText := LShown;
  FCaret := if AValue = '' then TypingEnd else EnsureRange(FCaret, 0, Length(FText));
  Deselect;
  FModified := True;
  EnsureCaretVisible;
  Invalidate;
  DoChange;
end;

procedure TCustomEdit.PushUndo(ALenInserted: Integer);
var
  LRec: TEditUndoRec;
begin
  RememberBefore;

  // 연속 단일문자 병합: 직전이 단일문자 그룹이고 이번도 단일문자이고 캐럿이 연속이면 skip
  if (ALenInserted = 1) and FLastUndoWasSingleChar and (FCaret = FLastUndoCaretAfter) then
  begin
    // 한계: 삽입 전 FCaret 기준 추정값이며, 단일문자 삽입(캐럿 +1) 전제에서만 정확하다.
    FLastUndoCaretAfter := FCaret + 1;
    Exit;
  end;

  LRec.FBefore := FText;
  LRec.FCaretBefore := FCaret;
  LRec.FAnchorBefore := FSelAnchor;
  FUndoStack.Add(LRec);

  if FUndoStack.Count > 100 then
  begin
    FUndoStack.Delete(0);
  end;

  FRedoStack.Clear;

  if ALenInserted = 1 then
  begin
    FLastUndoWasSingleChar := True;
    FLastUndoCaretAfter := FCaret + 1;
  end
  else
  begin
    FLastUndoWasSingleChar := False;
    FLastUndoCaretAfter := -1;
  end;
end;

function TCustomEdit.CanUndo: Boolean;
begin
  Result := FUndoStack.Count > 0;
end;

function TCustomEdit.CanRedo: Boolean;
begin
  Result := FRedoStack.Count > 0;
end;

procedure TCustomEdit.ClearUndo;
begin
  FUndoStack.Clear;
  FRedoStack.Clear;
  FLastUndoWasSingleChar := False;
  FLastUndoCaretAfter := -1;
end;

procedure TCustomEdit.Undo;
var
  LCurrent: TEditUndoRec;
  LPrev: TEditUndoRec;
begin
  // 읽기 전용 칸은 값을 바꾸지 않는다 — 단축키도 메뉴와 같다.
  if FReadOnly or (FUndoStack.Count = 0) then
  begin
    Exit;
  end;

  RememberBefore;

  LCurrent.FBefore := FText;
  LCurrent.FCaretBefore := FCaret;
  LCurrent.FAnchorBefore := FSelAnchor;
  FRedoStack.Add(LCurrent);

  LPrev := FUndoStack[FUndoStack.Count - 1];
  FUndoStack.Delete(FUndoStack.Count - 1);

  FText := LPrev.FBefore;
  FCaret := EnsureRange(LPrev.FCaretBefore, 0, Length(FText));
  FLastUndoWasSingleChar := False;
  FLastUndoCaretAfter := -1;
  FSelAnchor := Min(LPrev.FAnchorBefore, Length(FText));
  EnsureCaretVisible;
  Invalidate;
  ChangeRestored;
end;

procedure TCustomEdit.EditUndo;
begin
  Undo;
end;

procedure TCustomEdit.EditRedo;
begin
  Redo;
end;

procedure TCustomEdit.Redo;
var
  LCurrent: TEditUndoRec;
  LNext: TEditUndoRec;
begin
  if FReadOnly or (FRedoStack.Count = 0) then
  begin
    Exit;
  end;

  RememberBefore;

  LCurrent.FBefore := FText;
  LCurrent.FCaretBefore := FCaret;
  LCurrent.FAnchorBefore := FSelAnchor;
  FUndoStack.Add(LCurrent);

  LNext := FRedoStack[FRedoStack.Count - 1];
  FRedoStack.Delete(FRedoStack.Count - 1);

  FText := LNext.FBefore;
  FCaret := EnsureRange(LNext.FCaretBefore, 0, Length(FText));
  FLastUndoWasSingleChar := False;
  FLastUndoCaretAfter := -1;
  FSelAnchor := Min(LNext.FAnchorBefore, Length(FText));
  EnsureCaretVisible;
  Invalidate;
  ChangeRestored;
end;

procedure TCustomEdit.SetLangKey(const AValue: string);
begin
  FLangKey := AValue;
  if FLangKey <> '' then
  begin
    SetPlaceholder(SLang(FLangKey));
  end;
end;

procedure TCustomEdit.ChangeRestored;
begin
  { OnChange 의 처리기가 이 칸을 없앨 수 있다 }
  var LAlive := FAlive;
  FRestoring := True;
  try
    DoChange;
  finally
    if LAlive.Alive then
    begin
      FRestoring := False;
    end;
  end;
end;

procedure TCustomEdit.SetRuleError(const AError: string);
begin
  var LOurs := (ErrorText = '') or (ErrorText = FRuleError);
  FRuleError := AError;
  if LOurs then
  begin
    ErrorText := AError;
  end;
end;

procedure TCustomEdit.ClearRuleError;
begin
  if FRuleError = '' then
  begin
    Exit;
  end;

  if ErrorText = FRuleError then
  begin
    ErrorText := '';
  end;

  FRuleError := '';
end;

procedure TCustomEdit.TellReason(const AText: string);
begin
  MessageBeep(MB_ICONWARNING);
  if HandleAllocated then
  begin
    ShowWarning(AText, CReasonTime);
  end;
end;

function TooManyDecimals(APlaces: Integer): string;
begin
  Result := if APlaces <= 0 then SLangDef('input.whole', '정수로 입력하십시오.')
    else Format(SLangDef('input.decimals', '소수는 %d자리까지 입력하십시오.'), [APlaces]);
end;

function OutsideRange(const AMin, AMax: string): string;
begin
  if (AMin <> '') and (AMax <> '') then
  begin
    Result := Format(SLangDef('input.range', '%s 이상 %s 이하로 입력하십시오.'), [AMin, AMax]);
  end
  else
  if AMin <> '' then
  begin
    Result := Format(SLangDef('input.range.min', '%s 이상으로 입력하십시오.'), [AMin]);
  end
  else
  begin
    Result := Format(SLangDef('input.range.max', '%s 이하로 입력하십시오.'), [AMax]);
  end;
end;

function TooManyDigits(ADigits: Integer): string;
begin
  Result := Format(SLangDef('input.digits', '숫자는 %d자리까지 입력하십시오.'), [ADigits]);
end;

function ReadTypedNumber(const AText: string; APlaces: Integer; out AValue: TDecimal; out AError: string): Boolean;
begin
  AError := '';

  { 다 치지 않은 '12.' 은 12 다 }
  var LText := AText.Trim;
  if LText.EndsWith(FormatSettings.DecimalSeparator) then
  begin
    LText := LText.Substring(0, Length(LText) - 1);
  end;

  if not TDecimal.TryParse(LText, AValue, FormatSettings) then
  begin
    AError := SLangDef('input.pattern', '형식이 맞지 않습니다.');
  end
  else
  if AValue.Decimals > APlaces then
  begin
    AError := TooManyDecimals(APlaces);
  end;

  Result := AError = '';
end;

function TCustomEdit.GetErrorText: string;
begin
  Result := FErrorText;
end;

procedure TCustomEdit.SetErrorText(const AValue: string);
begin
  if FErrorText = AValue then
  begin
    Exit;
  end;

  FErrorText := AValue;

  { 사유를 힌트로도 보여 준다 — 좁은 칸에서는 테두리 색만으로 무엇이 잘못됐는지 알 수 없다.
    주의: 앱의 힌트는 <b>보관했다가 되돌린다</b>. 덮어쓰기만 하면 한 번 검증에 걸린 칸은
    고친 뒤에도 마우스를 올리면 옛 사유가 뜬다. }
  if FErrorText <> '' then
  begin
    if not FHintSaved then
    begin
      FSavedHint := Hint;
      FSavedShowHint := ShowHint;
      FSavedParentShowHint := ParentShowHint;
      FHintSaved := True;
    end;

    Hint := FErrorText;
    ShowHint := True;
  end
  else
  if FHintSaved then
  begin
    Hint := FSavedHint;
    ShowHint := FSavedShowHint;
    ParentShowHint := FSavedParentShowHint;
    FHintSaved := False;
  end;

  Invalidate;
end;

function TCustomEdit.ValidationDisplayName: string;
begin
  { 이 칸을 가리키는 라벨이 이름의 원본이다 — 화면에 보이는 그 글자가 사용자가 아는 이름이다. }
  Result := TLabel.CaptionFor(Self);

  if Result = '' then
  begin
    Result := FPlaceholder;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomEdit.ValidateInput(out AError: string): Boolean;

  function WithName(const AMessage: string): string;
  begin
    var LName := ValidationDisplayName;
    if LName = '' then
    begin
      Result := AMessage;
    end
    else
    begin
      Result := LName + ': ' + AMessage;
    end;
  end;

begin
  AError := '';

  if FRequired and (Trim(Text) = '') then
  begin
    AError := WithName(SLangDef('input.required', '필수 입력 항목입니다.'));
  end
  else
  if (FMinLength > 0) and (Text <> '') and (Length(Text) < FMinLength) then
  begin
    AError := WithName(Format(SLangDef('input.minlength', '%d자 이상 입력하십시오.'), [FMinLength]));
  end
  else
  if (FPattern <> '') and (Text <> '') then
  begin
    try
      if not TRegEx.IsMatch(Text, FPattern) then
      begin
        if FPatternError <> '' then
        begin
          AError := WithName(FPatternError);
        end
        else
        begin
          AError := WithName(SLangDef('input.pattern', '형식이 맞지 않습니다.'));
        end;
      end;
    except
      on E: Exception do
      begin
        { 주의: 식이 틀린 것은 앱의 결함이다 — 조용히 통과시키면 규칙이 죽은 줄 모른다. }
        AError := WithName(Format(SLangDef('input.pattern.invalid', '검증 식이 잘못됐습니다 (%s)'), [E.Message]));
      end;
    end;
  end;

  if (AError = '') and (FRule <> '') then
  begin
    var LRuleError: string;
    if not TValidationRules.Check(FRule, Text, LRuleError) then
    begin
      AError := WithName(LRuleError);
    end;
  end;

  if (AError = '') and Assigned(FOnValidate) then
  begin
    FOnValidate(Self, AError);
  end;

  Result := AError = '';
end;

procedure TCustomEdit.SetRequired(AValue: Boolean);
begin
  if FRequired <> AValue then
  begin
    FRequired := AValue;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetStandalone(AValue: Boolean);
begin
  if FStandalone <> AValue then
  begin
    FStandalone := AValue;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetBorderLine(const AValue: TBorderLineStyle);
begin
  if FBorderLine <> AValue then
  begin
    if FBorderLine <> blsNone then
      FLineBefore := FBorderLine;
    FBorderLine := AValue;
    Invalidate;
  end;
end;

function TCustomEdit.GetBorderStyle: TBorderStyle;
begin
  Result := if FBorderLine = blsNone then bsNone else bsSingle;
end;

procedure TCustomEdit.SetBorderStyle(const AValue: TBorderStyle);
begin
  if AValue <> GetBorderStyle then
    BorderLine := if AValue = bsNone then blsNone else FLineBefore;
end;

procedure TCustomEdit.SetLeftMargin(AValue: Integer);
begin
  if FLeftMargin <> AValue then
  begin
    FLeftMargin := AValue;
    EnsureCaretVisible;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetRightMargin(AValue: Integer);
begin
  if FRightMargin <> AValue then
  begin
    FRightMargin := AValue;
    EnsureCaretVisible;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetAlignment(AValue: TAlignment);
begin
  if FAlignment <> AValue then
  begin
    FAlignment := AValue;
    Invalidate;
  end;
end;

procedure TCustomEdit.SetSearchIcon(AValue: Boolean);
begin
  if FSearchIcon <> AValue then
  begin
    FSearchIcon := AValue;
    Invalidate;
  end;
end;

function TCustomEdit.SearchIconRect: TRect;
begin
  Result := TRect.Empty;
  if not FSearchIcon then
  begin
    Exit;
  end;

  var LPad := ControlPadding(DensityToSize(ResolvedDensity), CurrentPPI);
  if not FStandalone then
  begin
    LPad := MulDiv(4, CurrentPPI, 96);
  end;

  var LSize := MulDiv(CSearchIconSize, CurrentPPI, 96);
  var LTop := (Height - LSize) div 2;
  Result := Rect(LPad, LTop, LPad + LSize, LTop + LSize);
end;

procedure TCustomEdit.SetShowClearButton(AValue: Boolean);
begin
  if FShowClearButton <> AValue then
  begin
    FShowClearButton := AValue;
    Invalidate;
  end;
end;

function TCustomEdit.CanShowClearButton: Boolean;
begin
  // 켜짐·텍스트 있음·읽기전용/비활성 아님 + 포커스 보유 또는 마우스 오버일 때만 표시
  Result := FShowClearButton and (Text <> '') and (not IsReadOnly) and Enabled and (Focused or FMouseInside);
end;

function TCustomEdit.ShowsSelectionBg: Boolean;
begin
  Result := True;
end;

function TCustomEdit.SelectionRightEdge: Integer;
begin
  Result := Width - RightReservedWidth;
end;

function TCustomEdit.RightReservedWidth: Integer;
begin
  Result := 0;
end;

function TCustomEdit.ClearButtonOnLeft: Boolean;
begin
  // 기본은 우측(텍스트가 좌측 정렬이므로 오른쪽 끝이 비어 있다).
  Result := False;
end;

function TCustomEdit.CanShowKeyboardButton: Boolean;
begin
  { 지우기 버튼과 달리 <b>텍스트가 없어도</b> 보여야 한다 — 빈 칸에 입력하려고 누르는
    버튼이기 때문이다. 대신 편집할 수 없는 상태에서는 감춘다. }
  Result := (FKeyboardMode = ekmButton) and (not IsReadOnly) and Enabled and
            (Focused or FMouseInside);
end;

function TCustomEdit.KeyboardButtonWidth: Integer;
begin
  Result := 0;
  if CanShowKeyboardButton then
  begin
    Result := MulDiv(CClearBtnW, CurrentPPI, 96);
  end;
end;

function TCustomEdit.KeyboardButtonRect: TRect;
begin
  var LGap := MulDiv(2, CurrentPPI, 96);
  var LW := MulDiv(CClearBtnW, CurrentPPI, 96);

  { 주의: 가장 오른쪽에 둔다. 지우기 버튼은 텍스트가 있을 때만 나타났다 사라지지만 키보드
    버튼은 계속 보이므로, <b>움직이지 않는 쪽</b>을 바깥에 두어야 눌러야 할 자리가
    고정된다. 지우기 버튼이 그 안쪽으로 들어온다(ClearButtonRect 참조). }
  var LRight := Width - LGap - MulDiv(FRightMargin, CurrentPPI, 96) - RightReservedWidth;
  Result := Rect(LRight - LW, 0, LRight, Height);
end;

function TCustomEdit.ShowKeyboard: Boolean;
begin
  Result := False;
  if IsReadOnly or (not Enabled) or FKeyboardShowing then
  begin
    Exit;
  end;

  { 주의: 키보드 유닛이 링크되지 않았으면 아무 일도 하지 않는다. FBControls.Widgets 를
    쓰지 않는 앱에서도 이 프로퍼티가 컴파일은 되지만 동작하지 않는다는 뜻이다 —
    조용히 아무 일도 안 하는 편이, 없는 패키지를 끌어와 계층을 뒤집는 것보다 낫다. }
  if not Assigned(GVirtualKeyboardShow) then
  begin
    Exit;
  end;

  var LText := FText;

  { 에디트의 제약을 그대로 옮긴다 — 키보드로는 넘겨 넣을 수 있는데 직접 입력은
    막히는 식으로 두 경로가 어긋나면 안 된다. }
  var LOpt: TVirtualKeyboardOptions;
  LOpt.MaxLength := FMaxLength;
  LOpt.PasswordChar := FPasswordChar;
  LOpt.NumbersOnly := FNumbersOnly;
  LOpt.Width := FKeyboardWidth;
  LOpt.Height := FKeyboardHeight;

  FKeyboardShowing := True;
  try
    Result := GVirtualKeyboardShow(LText, LOpt);
  finally
    FKeyboardShowing := False;
  end;

  if not Result then
  begin
    Exit;   { ESC 취소 — 원래 값을 유지한다 }
  end;

  if LText <> FText then
  begin
    Text := LText;
    FModified := True;
  end;

  { 확정 후에는 캐럿을 끝으로 두고 포커스를 돌려준다 — 이어서 타이핑하는 흐름이 자연스럽다. }
  MoveCaret(Length(FText), False);
  if CanFocus then
  begin
    SetFocus;
  end;
end;

procedure TCustomEdit.SetKeyboardMode(AValue: TEditKeyboardMode);
begin
  if FKeyboardMode <> AValue then
  begin
    FKeyboardMode := AValue;
    Invalidate;   { 버튼이 생기거나 사라지므로 콘텐츠 폭도 달라진다 }
  end;
end;

function TCustomEdit.ClearButtonRect: TRect;
begin
  var LGap := MulDiv(2, CurrentPPI, 96);   // 가장자리/버튼과의 작은 여백(96DPI 논리 2px)
  var LClearW := MulDiv(CClearBtnW, CurrentPPI, 96);

  if ClearButtonOnLeft then
  begin
    // 좌측 배치 — 값이 우측 정렬인 컨트롤(스핀에디트 등)에서 X 가 숫자를 가리지 않게 한다.
    var LLeft := LGap + MulDiv(FLeftMargin, CurrentPPI, 96);
    Exit(Rect(LLeft, 0, LLeft + LClearW, Height));
  end;

  // 우측 예약 버튼(RightReservedWidth) 또는 컨트롤 가장자리에 바짝 붙인다.
  // 키보드 버튼이 있으면 그 안쪽(왼쪽)으로 들어간다 — 키보드 버튼이 바깥이다.
  var LRight := Width - LGap - MulDiv(FRightMargin, CurrentPPI, 96) - RightReservedWidth - KeyboardButtonWidth;
  Result := Rect(LRight - LClearW, 0, LRight, Height);
end;

// IAccessibleControl — 에디트 패밀리 공통 기본 구현. 파생(TPasswordEdit 등)이 필요시 override.
function TCustomEdit.UIARole: TUIARole;
begin
  Result := urEdit;
end;

function TCustomEdit.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomEdit.UIAValue: string;
begin
  // PasswordChar 설정 시 렌더는 마스킹되므로(ShownText 참조) UIA 값도 평문을 노출하지 않는다.
  if FPasswordChar <> #0 then
  begin
    Result := StringOfChar(FPasswordChar, Length(Text));
  end
  else
  begin
    Result := Text;
  end;
end;

function TCustomEdit.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TCustomEdit.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomEdit.UIAInvoke;
begin
  // 에디트는 Invoke 패턴 미지원 — 무동작.
end;

function TCustomEdit.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomEdit.UIAToggle;
begin
  // 에디트는 Toggle 패턴 미지원 — 무동작.
end;

function TCustomEdit.UIAReadOnly: Boolean;
begin
  Result := ReadOnly;
end;

procedure TCustomEdit.UIASetValue(const AValue: string);
begin
  if ReadOnly then
  begin
    Exit;
  end;

  if Text = AValue then
  begin
    Exit;
  end;

  { 사용자 입력의 대체 경로다 — 사람이 친 것과 같이 DoChange 를 거친다(수정 표시, 콤보의 필터, DB 필드 반영). }
  AssignText(AValue);
  DoChange;
end;

function TCustomEdit.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TCustomEdit.UIAElementInvoke(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TCustomEdit.UIAElementSelect(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TCustomEdit.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TCustomEdit.UIASelected: Boolean;
begin
  // 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TCustomEdit.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomEdit.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCustomEdit.UIARange: TUIARange;
begin
  // 에디트 계열은 RangeValue 패턴 미지원(Value 패턴 사용) — 기본값(전부 0) 반환.
  // 숫자 범위를 갖는 파생(TSpinEdit 등)이 필요 시 override.
  Result := Default(TUIARange);
end;

procedure TCustomEdit.UIARangeSetValue(const AValue: Double);
begin
  // 에디트 계열은 RangeValue 패턴 미지원 — 무동작.
end;

function TCustomEdit.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op). 드롭다운을 갖는 파생(TComboEdit 등)이 필요 시 override.
  Result := False;
end;

procedure TCustomEdit.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

{$REGION 'TCustomEdit (IEditTarget)'}
function TCustomEdit.CanCut: Boolean;
begin
  Result := CanCopy and not FReadOnly;
end;

function TCustomEdit.CanCopy: Boolean;
begin
  Result := SelText <> '';
end;

function TCustomEdit.CanPaste: Boolean;
begin
  { 클립보드에 글자가 있는지까지 본다 — 없는데 단추가 켜져 있으면 눌러도 아무 일이 없다. }
  Result := not FReadOnly and Clipboard.HasFormat(CF_UNICODETEXT);
end;

function TCustomEdit.CanDelete: Boolean;
begin
  Result := (SelText <> '') and not FReadOnly;
end;

function TCustomEdit.CanSelectAll: Boolean;
begin
  Result := FText <> '';
end;

procedure TCustomEdit.EditCut;
begin
  CutToClipboard;
end;

procedure TCustomEdit.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCustomEdit.EditPaste;
begin
  PasteFromClipboard;
end;

procedure TCustomEdit.EditDelete;
begin
  { 주의: DeleteSelection 만 부르면 안 된다 — 그것은 글만 지우는 내부 단계라, 실행 취소 기록·OnChange·다시 그리기가
    모두 빠진다(툴바의 「삭제」로 지운 값을 데이터 연결 칸이 모르고, 실행 취소도 안 된다). 잘라내기와 같은 순서를 밟는다. }
  if IsReadOnly or not HasSel then
  begin
    Exit;
  end;

  PushUndo(0);
  DeleteSelection;
  EnsureCaretVisible;
  DoChange;
  Invalidate;
end;

procedure TCustomEdit.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TEdit]);

end.
