/// <summary>
///   Set of edit controls that contain buttons.
///   TButtonEdit: renders several SVG icon buttons directly inside the edit.
///   TDropdownEdit: drop-down button + popup control.
///   TFileEdit: linked to the file selection dialog.
///   TDirectoryEdit: linked to the folder selection dialog.
///   TPasswordEdit: toggles masking with an eye-shaped button.
/// </summary>
unit Vcl.ButtonEdit;

interface

{$REGION 'uses'}
uses
  Vcl.ItemAction,
  Vcl.ActnList,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Types,
  System.UITypes,
  System.IOUtils,   { TPath/TDirectory: separates the start folder of file dialogs }
  Winapi.Windows,
  Winapi.Messages,
  Winapi.ShlObj,
  Winapi.ActiveX,
  Vcl.WinControls,
  Vcl.Dialogs,
  Vcl.StdCtrls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.Direct2D,
  Vcl.Style,
  System.Lang,
  Vcl.PopupControl,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

const
  // Message that triggers the asynchronous open/close of the UIA ExpandCollapse pattern (same purpose as
  // CM_SCUIA_EXPAND of Vcl.ComboBox, but numbered differently because it belongs to another class).
  // If UIAExpandSelf called the blocking drop-down (ShowDropdown → ShowAt's own message loop) directly,
  // the UIA thread inside RunMain (TThread.Synchronize) would hang until the popup closed. It delegates to the
  // main thread with PostMessage and returns at once. WParam <> 0 = Expand, 0 = Collapse.
  // (A PostMessage disappears with the handle when the control is destroyed, so unlike TThread.Queue there is no
  // UAF.)
  CM_SCUIA_EXPAND = WM_APP + 221;

type
  TButtonEdit = class;
  /// <summary>Which side of the edit a built-in button is attached to.</summary>
  TButtonPosition = (
    /// <summary>Right end (default).</summary>
    bpRight,
    /// <summary>Left end.</summary>
    bpLeft
  );

  PAliveNode = ^TAliveNode;
  /// <summary>
  ///   Node that watches whether a blocking modal frame of ShowDropdown or of a derived class is still alive.
  ///   Re-entry (AutoFilter type-ahead) can nest several modal frames on the stack, so each frame makes its own node
  ///   and links it to the node of the previous frame through Prev.
  ///   When the object is destroyed, the destructor walks the whole chain and sets Alive to False on every node, so
  ///   that each frame's finally does not access fields of an already freed Self.
  /// </summary>
  TAliveNode = record
    Alive: Boolean;
    Prev: PAliveNode;
  end;

  /// <summary>
  ///   One button of a TButtonEdit. Shown as an SVG icon.
  /// </summary>
  TButtonEditItem = class(TCollectionItem)
  private
    FActionLink: TItemActionLink;
    FAccessibleName: string;
    FAutomationId: string;
    FBuiltIn: Boolean;
    FEnabled: Boolean;
    FHint: string;
    FIconName: string;
    FPosition: TButtonPosition;
    FShortCut: TShortCut;
    FVisible: Boolean;
    FWidth: Integer;

    FOnClick: TNotifyEvent;

    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetPosition(AValue: TButtonPosition);
    procedure SetVisible(AValue: Boolean);
    procedure SetWidth(AValue: Integer);
    function  GetAction: TBasicAction;
    procedure SetAction(AValue: TBasicAction);
    procedure ActionChanged;
    function ActionShownOn: TControl;
  protected
    /// <summary>Name shown in the collection editor: the icon name, or the default name if none.</summary>
    function  GetDisplayName: string; override;
  public
    destructor Destroy; override;
    /// <summary>Sends the click: the handler if there is a separate one, otherwise executes the linked action.</summary>
    procedure InvokeClick;
    constructor Create(ACollection: TCollection); override;

    /// <summary>Copies all values of another button item (<c>BuiltIn</c> is not copied).</summary>
    /// <param name="ASource">Item to copy.</param>
    procedure Assign(ASource: TPersistent); override;

    /// <summary>
    ///   Returns the owning TButtonEdit.
    /// </summary>
    function GetButtonEdit: TButtonEdit;

    /// <summary>
    ///   True for a button made by the constructor (drop-down, browse, eye …): not written to the form file.
    /// </summary>
    /// <remarks>
    ///   Warning: built-in buttons are made again by the constructor, so they are not saved. So changing or deleting
    ///   a built-in button's value in the designer returns to the constructor's version when the form is reopened:
    ///   only buttons added by the designer or code are saved.
    /// </remarks>
    property BuiltIn: Boolean read FBuiltIn;
  published
    /// <summary>Action to link. Caption, enabled, visible, hint, icon and check follow the action, and pressing executes
///   it.</summary>
    property Action: TBasicAction read GetAction write SetAction;
    /// <summary>
    ///   Stable identifier by which UI Automation (UIA) points at this button. A button is not a control of its own
    ///   but a logical element inside the edit and has no component <c>Name</c>, so when left empty
    ///   <see cref="IconName"/> (for example <c>'chevron-down'</c>) is used instead. Set it explicitly so that
    ///   changing the icon does not break automation.
    /// </summary>
    property AutomationId: string read FAutomationId write FAutomationId;
    /// <summary>
    ///   Accessibility name (UIA Name) that is not drawn on screen. It must be plain text.
    /// </summary>
    /// <remarks>
    ///   UIA splits the name in two: the name a person reads and the <see cref="AutomationId"/> that automation
    ///   points at. This class already had the latter, and the former is filled here.
    ///   When empty, <c>Hint</c> (tags removed) and then <c>IconName</c> are used instead.
    /// </remarks>
    property AccessibleName: string read FAccessibleName write FAccessibleName;
    /// <summary>When False it is drawn gray and cannot be pressed.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>
    ///   Tooltip. HTML tags can be used (<c>THintWindow</c> renders them).
    ///   It is a different value from the accessibility name; see <see cref="Name"/>.
    /// </summary>
    property Hint: string read FHint write FHint;
    /// <summary>SVG registry name of the button icon (for example <c>'chevron-down'</c>).</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Which side of the edit to attach to (default right).</summary>
    property Position: TButtonPosition read FPosition write SetPosition default bpRight;
    /// <summary>When False the button is not drawn and the text area widens by that much.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
    /// <summary>
    ///   Key that presses the button while this field has focus. When 0 (default) there is none; the first button is
    ///   pressed with F4 and Alt+↓ even if not set.
    /// </summary>
    property ShortCut: TShortCut read FShortCut write FShortCut default 0;
    /// <summary>Button width (96 DPI logical px). When 0 (default), it is calculated automatically as a square
    ///   proportional to the control height, to keep it in balance with the height. When greater than 0, the value
    ///   is scaled to the current DPI and used as a fixed width.</summary>
    property Width: Integer read FWidth write SetWidth default 0;

    /// <summary>Occurs when this button is pressed.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  /// <summary>
  ///   Collection of TButtonEditItem.
  /// </summary>
  TButtonEditItems = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TButtonEditItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>
    ///   Adds a button.
    /// </summary>
    /// <param name="AIconName">
    ///   Icon name registered in SvgIcons
    /// </param>
    /// <param name="APosition">
    ///   Left/right placement (default bpRight)
    /// </param>
    /// <returns>The added button.</returns>
    function Add(const AIconName: string; APosition: TButtonPosition = bpRight): TButtonEditItem;

    /// <summary>Accesses a button by index.</summary>
    property Items[AIndex: Integer]: TButtonEditItem read GetItem; default;
  end;

  /// <summary>
  ///   Edit control that contains SVG icon buttons.
  ///   It inherits from TCustomEdit; the buttons shrink the area through the GetEditContentRect override and are
  ///   rendered directly in PaintOverlay (a single use of the base D2D session).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TButtonEdit = class(TCustomEdit)
  private
    FButtons: TButtonEditItems;
    FHotIndex: Integer;
    FPressedIndex: Integer;

    /// <summary>User buttons read from the form file: attached at the end of <c>ReadState</c>.</summary>
    FPendingUser: TButtonEditItems;

    function  HitButton(AX, AY: Integer): Integer;
    function  HasUserButtons: Boolean;
    procedure ReadUserButtons(AReader: TReader);
    procedure SetButtons(AValue: TButtonEditItems);
    /// <summary>The values of the user buttons in one line: used to compare whether an inherited form is the same as
/// its ancestor.</summary>
    function  UserButtonsSignature: string;
    procedure WMSize(var AMsg: TWMSize); message WM_SIZE;
    procedure WriteUserButtons(AWriter: TWriter);
  protected
    procedure ButtonsChanged; virtual;
    /// <summary>
    ///   Writes and reads the buttons added by the designer or code as <c>UserButtons</c>; buttons made by the
    ///   constructor are not written.
    /// </summary>
    /// <remarks>
    ///   Warning: why <c>Buttons</c> is not written whole: the click handlers of built-in buttons are methods of this
    ///   control and cannot be put in the form file. Writing and reading it whole makes the VCL clear and rebuild
    ///   the collection, so the drop-down and browse buttons lose their handlers. So built-in buttons are left to the
    ///   constructor, and only user buttons are stored separately, read, and appended after the built-in ones.
    /// </remarks>
    procedure DefineProperties(AFiler: TFiler); override;
    /// <summary>
    ///   Reads the form file. If reading replaced the buttons made by the constructor, those buttons are restored,
    ///   and the buttons read as <c>UserButtons</c> are appended after them.
    /// </summary>
    /// <remarks>
    ///   Warning: old form files still hold <c>Buttons</c> as an empty <c>item end</c>. Reading it makes the
    ///   VCL clear the collection and create a new empty item, leaving the drop-down and browse buttons with neither
    ///   icon nor click handler, so the buttons made by the constructor are restored.
    ///   <para>Warning: user buttons are not appended as soon as they are read but at the end here: if the restoring
    ///   above ran after appending, they would be erased. In an inherited form the descendant's list replaces the
    ///   ancestor's (it is not appended to the ancestor's).</para>
    /// </remarks>
    procedure ReadState(AReader: TReader); override;
    /// <summary>
    ///   Returns the client-coordinate rectangle of the given button. Returns an empty rectangle
    ///   (<c>TRect.Empty</c>) if the button is hidden or the index is out of range.
    /// </summary>
    /// <remarks>
    ///   Hit testing, rendering and UIA exposure all use this one function. The running offset calculation for
    ///   left/right buttons is subtle (skipping hidden buttons + accumulating per direction), so copies drift apart
    ///   at once; in practice that becomes a bug where the hit area and the drawn position go their own ways.
    /// </remarks>
    /// <param name="AIndex">Button index.</param>
    /// <returns>Button rectangle (client coordinates). An empty rectangle if hidden or out of range.</returns>
    function  ButtonRect(AIndex: Integer): TRect;
    /// <summary>
    ///   Dispatches a click to the given button (the common path of mouse click and UIA Invoke).
    ///   Hidden and disabled buttons are ignored.
    /// </summary>
    /// <param name="AIndex">Button index.</param>
    procedure ClickButton(AIndex: Integer);
    /// <summary>Returns the actual render/layout width (device px) of a button. When the item Width is 0 it is a
    ///   square proportional to the control height; when greater than 0, the value is scaled to the current
    ///   DPI.</summary>
    function  EffectiveButtonWidth(AItem: TButtonEditItem): Integer;
    /// <summary>Paints the button background.</summary>
    /// <param name="AAlpha">Opacity (0 to 1). Passing the hover transition progress makes the background fill in
    ///   and fade out gradually.</param>
    procedure FillButtonBg(const ARect: TRect; AIsRight: Boolean; AColor: TColor; AD2D: TD2DCanvas; AAlpha: Single = 1.0);
    function  GetEditContentRect: TRect; override;
    function  GetLeftButtonsWidth: Integer;
    function  GetRightButtonsWidth: Integer;
    /// <summary>Reserved width of the right button area (device px). The base GetEditContentRect excludes this
    ///   value from the text area and places the Clear (X) button to its left.
    ///   With right buttons it returns the total button width + a 4px text-button gap (96 DPI logical).</summary>
    function  RightReservedWidth: Integer; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>
    ///   The button that F4 and Alt+↓ press. By default, among visible and pressable buttons, the one right after
    ///   the field, or the one on the left if there is none.
    /// </summary>
    /// <returns>Button index. -1 if none.</returns>
    function  KeyButton: Integer; virtual;
    function  SelectionRightEdge: Integer; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>
    ///   Called just before EndDraw of the base Paint.
    ///   Renders all buttons within a single D2D session.
    /// </summary>
    procedure PaintOverlay(AD2D: TD2DCanvas); override;
    /// <summary>
    ///   Renders one button. AD2D is the control's D2D canvas.
    /// </summary>
    procedure PaintButton(AIndex: Integer; const ARect: TRect; AD2D: TD2DCanvas); virtual;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>Tooltip: attaches the <see cref="TButtonEditItem.Hint"/> of the button under the mouse to that button
/// rectangle. If there is none, the edit's own.</summary>
    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
    procedure ThemeChanged; override;
  public
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.KeyHints"/>.</summary>
    procedure KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc); override;
    constructor Create(AOwner: TComponent); override;
    /// <summary>Marks the buttons made by the constructor chain as built-in buttons
/// (<see cref="TButtonEditItem.BuiltIn"/>).</summary>
    procedure AfterConstruction; override;
    destructor Destroy; override;

    /// <summary>
    ///   IAccessibleControl: exposes the built-in buttons as UIA logical elements (urButton + Invoke).
    ///   The buttons have no HWND of their own, so UIA cannot discover them by itself; they must be sent out as
    ///   fragments of this control so that the drop-down, browse and clear buttons can be clicked by automation.
    /// </summary>
    function  UIAElements: TUIAElements; override;
    /// <summary>IAccessibleControl: clicks the given button (the same <see cref="ClickButton"/> path as the
/// mouse).</summary>
    procedure UIAElementInvoke(const AId: Integer); override;

  published
    /// <summary>
    ///   List of buttons attached to the edit. The constructor makes the built-in buttons, and more can be added with
    ///   the designer's collection editor or by code (<c>Buttons.Add</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: it is not written to the form file under this name (<c>stored False</c>): only added buttons are
    ///   written separately as <c>UserButtons</c> (<see cref="DefineProperties"/>). It is published so that it shows
    ///   in the collection editor, and to read the empty <c>Buttons = &lt;item end&gt;</c> of old form files
    ///   (<see cref="ReadState"/>).
    /// </remarks>
    property Buttons: TButtonEditItems read FButtons write SetButtons stored False;
  end;

  /// <summary>Channel that the side opening a drop-down hands to the content.</summary>
  /// <remarks>
  ///   Warning: if the content cannot close itself and return a value, events have to be wired by hand in every host
  ///   for whatever is put in the drop-down (the combo does this with its list box).
  ///   Implementers are of the <c>TComponent</c> family, so there is no reference counting: holding this reference
  ///   does not affect lifetime, so just set it to <c>nil</c> on close.
  /// </remarks>
  IDropdownHost = interface
    ['{3E1B0A54-6C7D-4B2E-9A38-5C1F7D2A9E41}']
    /// <summary>Closes the drop-down (the value is not changed).</summary>
    procedure CloseDropdown;
    /// <summary>Commits the value and closes the drop-down.</summary>
    procedure AcceptDropdownValue(const AValue: string);
  end;

  /// <summary>Contract between the content placed inside a drop-down and its host.</summary>
  /// <remarks>
  ///   The drop-down content can be any <c>TWinControl</c>, and it works as it is without implementing this
  ///   contract. Implementing it only lets it receive the current value on opening, close itself and decide its own
  ///   height. It is opt-in.
  /// </remarks>
  IDropdownContent = interface
    ['{9D4C2F71-08A6-4E53-B7C0-2A6E5B348D19}']
    /// <summary>Receives the host. Called again with <c>nil</c> on close.</summary>
    procedure SetDropdownHost(const AHost: IDropdownHost);
    /// <summary>Receives the current value of the edit just before opening.</summary>
    procedure PrepareDropdown(const AValue: string);
    /// <summary>Height the content wants (device px). If 0, the host decides.</summary>
    function  DropdownPreferredHeight: Integer;
  end;

  /// <summary>
  ///   Edit with a drop-down button.
  /// </summary>
  TDropdownEdit = class(TButtonEdit, IDropdownHost)
  private
    { the message window an opening was posted to (DroppedDown := True) and has not come through yet; 0: none }
    FOpeningWindow: HWND;
    FAliveChain: PAliveNode;   // Chain of alive-guard frames of ShowDropdown/derived classes (head = innermost frame). nil = no guard frame
    FDropdownControl: TWinControl;
    FDropdownHeight: Integer;
    FDropdownWidth: Integer;
    FOnDropdown: TNotifyEvent;
    FOnCloseUp: TNotifyEvent;
    procedure SetDroppedDown(AValue: Boolean);

    procedure CMSCUIAExpand(var AMessage: TMessage); message CM_SCUIA_EXPAND;
    procedure DoDropdownClick(Sender: TObject);
    procedure SetDropdownControl(AValue: TWinControl);
  protected
    /// <summary>
    ///   Starts a re-entry-safe alive-guard frame. Link ANode into the alive chain around a blocking modal (for
    ///   example ShowAt of ShowDropdown), so that if Self is destroyed while the modal runs, the destructor sets
    ///   ANode.Alive to False. It must be released with a matching EndAliveGuard(ANode) in finally.
    /// </summary>
    /// <param name="ANode">Alive node declared on the caller's stack (must stay valid for the frame's lifetime)
    ///   </param>
    procedure BeginAliveGuard(var ANode: TAliveNode);
    /// <summary>
    ///   Ends the alive-guard frame. If Self is still alive (normal return), removes the node from the chain and
    ///   returns True. If Self was destroyed while the frame ran, returns False; in that case the caller must not
    ///   touch fields of Self in finally.
    /// </summary>
    /// <param name="ANode">The same node started with BeginAliveGuard</param>
    /// <returns>True on normal return (Self alive), False if destroyed</returns>
    function  EndAliveGuard(var ANode: TAliveNode): Boolean;
    /// <summary>
    ///   Whether the drop-down popup is currently open and focus has moved there.
    ///   True if FDropdownControl is hosted in a popup (TPopupControl): reuses the same criterion CloseDropdown used
    ///   (avoids duplicate logic).
    /// </summary>
    { Raises OnDropDown. A descendant that fills its list first (combo) must raise it before filling, so it chooses the
  moment itself }
    procedure DoDropDown; virtual;
    function  IsDropdownOpen: Boolean;
    /// <summary>It was decided to open with <c>DroppedDown := True</c> and it is not open yet.</summary>
    function  IsDropdownOpening: Boolean;
    /// <summary>Closes the open drop-down and hides it at once. Focus is not touched.</summary>
    procedure HideDropdown;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure PaintButton(AIndex: Integer; const ARect: TRect;
      AD2D: TD2DCanvas); override;
  public
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.KeyHints"/>.</summary>
    procedure KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc); override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>An open drop-down closes when leaving with Tab or Alt+letter.</summary>
    function LeaveByKey: Boolean; override;
    /// <summary>Up and down arrows belong to a field that has something to choose: they do not move between
/// fields.</summary>
    function ArrowsLeave: Boolean; override;
    /// <summary>
    ///   Whether the dropped-down control receives keys while open (folder tree, calculator). The default is False:
    ///   they stay in the field, as with a combo.
    /// </summary>
    function KeysGoToDropdown: Boolean; virtual;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;

    /// <summary>Closes an open drop-down. Does nothing if closed.</summary>
    procedure CloseDropdown; virtual;
    /// <summary>
    ///   Puts <see cref="DropdownControl"/> on a popup and opens it.
    /// </summary>
    /// <remarks>
    ///   Warning: it runs its own modal loop, so it does not return until closed. Calling it directly from another
    ///   thread or a UIA path hangs that side; delegate by message in such places.
    /// </remarks>
    procedure ShowDropdown; virtual;
    /// <summary>
    ///   Width (pixels) needed to show all of the drop-down content. If 0, there is no preferred width (default).
    /// </summary>
    /// <remarks>
    ///   Warning: used only when <see cref="DropdownWidth"/> is 0 (automatic): the popup width is the larger of the
    ///   edit width and this value, so items are not cut off even when the edit is narrow. A descendant that has a
    ///   list (<c>TComboBox</c>) measures it.
    /// </remarks>
    function DropdownContentWidth: Integer; virtual;
    /// <summary>IDropdownHost: receives the value the content chose, commits it and closes.</summary>
    /// <remarks>
    ///   Warning: close first. Assigning the value calls OnChange, and if that handler shows something again, frames
    ///   pile up on the modal loop that is still open.
    /// </remarks>
    procedure AcceptDropdownValue(const AValue: string); virtual;
    /// <summary>
    ///   Sets the drop-down height. If the popup is open, it takes effect there and then.
    /// </summary>
    /// <remarks>
    ///   Assigning the <c>DropdownHeight</c> property directly applies from the next opening. A path that refills the
    ///   list while open (typing filter) cannot close and reopen the popup (that would nest modal loops), so this
    ///   method resizes the live popup window directly.
    /// </remarks>
    /// <param name="AHeight">New height (device px).</param>
    procedure SetDropdownHeight(AHeight: Integer);
    /// <summary>Whether the drop-down is open. Setting False closes it, setting True opens it
/// (CB_SHOWDROPDOWN).</summary>
    /// <remarks>
    ///   Warning: it opens after the current work finishes: unlike <see cref="ShowDropdown"/> it returns at once, so
    ///   reading it right after setting it still gives False.
    /// </remarks>
    property DroppedDown: Boolean read IsDropdownOpen write SetDroppedDown;

    /// <summary>IAccessibleControl: adds the ExpandCollapse pattern to the base (edit + buttons).</summary>
    function  UIAPatterns: TUIAPatterns; override;
    /// <summary>IAccessibleControl: whether the drop-down popup is open.</summary>
    function  UIAExpanded: Boolean; override;
    /// <summary>
    ///   IAccessibleControl: opens or closes the drop-down. Expand is asynchronous: ShowDropdown runs its own modal
    ///   loop, so calling it directly here would hang the UIA thread (see <see cref="CM_SCUIA_EXPAND"/>).
    /// </summary>
    procedure UIAExpandSelf(const AExpand: Boolean); override;

  published
    /// <summary>
    ///   Control to put in the drop-down. Any <c>TWinControl</c> can be used.
    /// </summary>
    /// <remarks>
    ///   This control does not own its lifetime: the original <c>Owner</c> keeps it.
    ///   If it implements the <c>IDropdownHost</c> contract, it can receive the current value on opening and close
    ///   itself.
    /// </remarks>
    property DropdownControl: TWinControl read FDropdownControl write SetDropdownControl;
    /// <summary>
    ///   Height of the drop-down popup (default 200). To change it while open, use <see cref="SetDropdownHeight"/>.
    /// </summary>
    property DropdownHeight: Integer read FDropdownHeight write FDropdownHeight default 200;
    /// <summary>Width of the drop-down popup. If 0, it matches the edit width.</summary>
    property DropdownWidth: Integer read FDropdownWidth write FDropdownWidth default 0;

    /// <summary>Occurs just before the drop-down opens. The place to fill the list.</summary>
    property OnDropDown: TNotifyEvent read FOnDropdown write FOnDropdown;
    /// <summary>Occurs after the drop-down closes, whether something was chosen or it was just closed.</summary>
    property OnCloseUp: TNotifyEvent read FOnCloseUp write FOnCloseUp;
  end;

  /// <summary>
  ///   Edit with a file selection button.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TFileEdit = class(TButtonEdit)
  private
    FDefaultExt: string;
    FDialogTitle: string;
    FFilter: string;
    FSaveMode: Boolean;
    FOnFileSelected: TNotifyEvent;

    procedure DoButtonClick(Sender: TObject);
    function  IsFilterStored: Boolean;
  public
    constructor Create(AOwner: TComponent); override;

  published
    /// <summary>Default extension added when the user does not type one (without the dot, for example
/// <c>'txt'</c>).</summary>
    property DefaultExt: string read FDefaultExt write FDefaultExt;
    /// <summary>Title of the file dialog. If empty, the system default title is used.</summary>
    property DialogTitle: string read FDialogTitle write FDialogTitle;
    /// <summary>
    ///   File type filter, in the same format as VCL <c>TOpenDialog.Filter</c>
    ///   (<c>'Text files|*.txt|All files|*.*'</c>). The default is all files; left so, it is not written to the
    ///   form file.
    /// </summary>
    property Filter: string read FFilter write FFilter stored IsFilterStored;
    /// <summary>When True a save dialog is shown; when False (default) an open dialog.</summary>
    property SaveMode: Boolean read FSaveMode write FSaveMode default False;

    /// <summary>
    ///   Occurs when a file is chosen and confirmed. <c>Text</c> is already the new path.
    ///   It does not occur on cancel.
    /// </summary>
    property OnFileSelected: TNotifyEvent read FOnFileSelected write FOnFileSelected;
  end;

  /// <summary>
  ///   Edit with a folder selection button.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDirectoryEdit = class(TButtonEdit)
  private
    FDialogTitle: string;
    FOnDirectorySelected: TNotifyEvent;

    procedure DoButtonClick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;

  published
    /// <summary>Guidance text of the folder selection dialog. If empty, the system default text is used.</summary>
    property DialogTitle: string read FDialogTitle write FDialogTitle;

    /// <summary>
    ///   Occurs when a folder is chosen and confirmed. <c>Text</c> is already the new path.
    ///   It does not occur on cancel.
    /// </summary>
    property OnDirectorySelected: TNotifyEvent read FOnDirectorySelected write FOnDirectorySelected;
  end;

  /// <summary>
  ///   Password edit. Toggles masking with an eye-shaped button.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TPasswordEdit = class(TButtonEdit)
  private
    FMasked: Boolean;
    FPlainText: string;
    FSuppressChange: Boolean;

    procedure DoToggleMask(Sender: TObject);
    function  GetPassword: string;
    procedure SetMasked(AValue: Boolean);
    procedure SetPassword(const AValue: string);
    procedure SyncMaskedDisplay;
  protected
    function  MessageText: string; override;
    procedure SetMessageText(const AValue: string); override;
  protected
    procedure DoChange; override;
    procedure TextAssigned; override;
    /// <summary>-1: the button that reveals the password is not pressed by a mistyped key.</summary>
    function  KeyButton: Integer; override;
    /// <summary>Always False: the screen buffer holds masking characters (●), so it is not a value to write to the
/// form file.</summary>
    /// <returns>False.</returns>
    function  IsTextStored: Boolean; override;
    procedure PaintButton(AIndex: Integer; const ARect: TRect; AD2D: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Puts the text passed by <c>AddControl&lt;T&gt;</c> into the <c>Text</c> of this field (the plain-text
/// password).</summary>
    /// <param name="AValue">Password to set.</param>
    /// <returns>Always True.</returns>
    /// <remarks>
    ///   Warning: without the override the password shows unmasked.
    ///   The <c>Text := AValue</c> of the ancestor <c>TCustomEdit.SetDisplayText</c> writes to the
    ///   <c>TCustomEdit.Text</c> (the screen buffer) visible in that scope, while this field hides that property with
    ///   <see cref="Text"/> (<c>FPlainText</c>) and fills the screen with ●. So text arriving through the ancestor
    ///   path is not turned into ● and <c>FPlainText</c> stays empty: a mismatched state where the screen shows plain
    ///   text while <c>Text</c> is empty. The ancestor returns True, so <c>ApplyDisplayText</c> treats it as success
    ///   and moves on.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    // IAccessibleControl: the plain-text password (FPlainText) must not be exposed. Regardless of the mask toggle
    // state, only the masked value is ever exposed to UIA (UIA_IsPasswordPropertyId is not exposed yet).
    function  UIAValue: string; override;
    procedure UIASetValue(const AValue: string); override;

  published
    { Warning: Text (the password) is not published: a form file is a plain-text file, so a value typed in the designer would
      stay in source control. Only Masked is exposed. }
    /// <summary>
    ///   When True, typed characters are masked. The eye-shaped button toggles this value.
    /// </summary>
    property Masked: Boolean read FMasked write SetMasked default True;
  public
    /// <summary>
    ///   The plain-text password. Reads and writes the original regardless of masking.
    /// </summary>
    /// <remarks>
    ///   Warning: deliberately not published: a form file is a plain-text file, so a value entered in the designer
    ///   would stay in source control. Handle it in code only.
    /// </remarks>
    property Text: string read GetPassword write SetPassword;
  end;

resourcestring
  SButtonEditPasswordSyncAssumptionViolated = '비밀번호 평문 동기화: non-● 문자가 비연속(IME/프로그램적 설정) — 가정 위반';

implementation

{$REGION 'uses'}
uses
  Vcl.ShortCuts,
  Vcl.WinForms,
  Vcl.ButtonRender,   { DrawDropChevronAt — 드롭다운 꺾쇠 공용 글리프 }
  Vcl.HtmlText,       { HtmlTextToPlain — 힌트 태그를 걷어 접근성 이름으로 }
  Vcl.SelectDirectory;
{$ENDREGION}

const
  { 아이콘 크기 기준값 — 96DPI 논리 픽셀. 사용 시 MulDiv(ICON_SIZE_96, CurrentPPI, 96) }
  ICON_SIZE_96 = 14;

{$REGION 'TButtonEditItem'}
constructor TButtonEditItem.Create(ACollection: TCollection);
begin
  inherited;
  FEnabled := True;
  FVisible := True;
  FWidth := 0;            // 0 = 자동(높이 비례 정사각)
  FPosition := bpRight;
end;

procedure TButtonEditItem.Assign(ASource: TPersistent);
begin
  if ASource is TButtonEditItem then
  begin
    var LSrc := TButtonEditItem(ASource);
    FAccessibleName := LSrc.FAccessibleName;
    FAutomationId := LSrc.FAutomationId;
    FEnabled := LSrc.FEnabled;
    FHint := LSrc.FHint;
    FIconName := LSrc.FIconName;
    FPosition := LSrc.FPosition;
    FShortCut := LSrc.FShortCut;
    FVisible := LSrc.FVisible;
    FWidth := LSrc.FWidth;
    FOnClick := LSrc.FOnClick;
    Changed(False);
  end
  else
  begin
    inherited;
  end;
end;

function TButtonEditItem.GetDisplayName: string;
begin
  Result := FIconName;
  if Result = '' then
  begin
    Result := inherited GetDisplayName;
  end;
end;

function TButtonEditItem.GetButtonEdit: TButtonEdit;
begin
  if (Collection <> nil) and (Collection is TOwnedCollection) then
    Result := TButtonEdit(TOwnedCollection(Collection).Owner)
  else
    Result := nil;
end;

procedure TButtonEditItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TButtonEditItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TButtonEditItem.SetPosition(AValue: TButtonPosition);
begin
  if FPosition <> AValue then
  begin
    FPosition := AValue;
    Changed(False);
  end;
end;

procedure TButtonEditItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

procedure TButtonEditItem.SetWidth(AValue: Integer);
begin
  if FWidth <> AValue then
  begin
    FWidth := AValue;
    Changed(False);
  end;
end;

{ TButtonEditItems }

{$ENDREGION}

{$REGION 'TButtonEditItems'}
function TButtonEditItems.Add(const AIconName: string;
  APosition: TButtonPosition): TButtonEditItem;
begin
  Result := TButtonEditItem(inherited Add);
  Result.FIconName := AIconName;
  Result.FPosition := APosition;
end;

function TButtonEditItems.GetItem(AIndex: Integer): TButtonEditItem;
begin
  Result := TButtonEditItem(inherited Items[AIndex]);
end;

procedure TButtonEditItems.Update(AItem: TCollectionItem);
begin
  if Owner is TButtonEdit then
    TButtonEdit(Owner).ButtonsChanged;
end;

{ TButtonEdit }

{$ENDREGION}

{$REGION 'TButtonEdit'}
constructor TButtonEdit.Create(AOwner: TComponent);
begin
  inherited;

  Width := 200;
  Height := ControlHeightFor(csMedium, ControlPPI);
  FHotIndex := -1;
  FPressedIndex := -1;
  FButtons := TButtonEditItems.Create(Self, TButtonEditItem);
end;

procedure TButtonEdit.AfterConstruction;
begin
  inherited;

  for var I := 0 to FButtons.Count - 1 do
  begin
    FButtons[I].FBuiltIn := True;
  end;
end;

destructor TButtonEdit.Destroy;
begin
  FreeAndNil(FPendingUser);
  FreeAndNil(FButtons);

  inherited;
end;

{ DFM 스트리밍용 Buttons 세터 — Assign 으로 컬렉션 내용을 복사한다. }
procedure TButtonEdit.SetButtons(AValue: TButtonEditItems);
begin
  FButtons.Assign(AValue);
end;

type
  { 생성자가 만든 버튼 하나의 사본 — ReadState 가 되살릴 때 쓴다. }
  TButtonEditSnap = record
    ID: Integer;
    AccessibleName: string;
    AutomationId: string;
    Enabled: Boolean;
    Hint: string;
    IconName: string;
    Position: TButtonPosition;
    Visible: Boolean;
    Width: Integer;
    BuiltIn: Boolean;
    OnClick: TNotifyEvent;
  end;

procedure TButtonEdit.ReadState(AReader: TReader);
var
  LSnap: TArray<TButtonEditSnap>;
begin
  SetLength(LSnap, FButtons.Count);
  for var I := 0 to FButtons.Count - 1 do
  begin
    var LItem := FButtons[I];
    LSnap[I].ID := LItem.ID;
    LSnap[I].BuiltIn := LItem.FBuiltIn;
    LSnap[I].AccessibleName := LItem.FAccessibleName;
    LSnap[I].AutomationId := LItem.FAutomationId;
    LSnap[I].Enabled := LItem.FEnabled;
    LSnap[I].Hint := LItem.FHint;
    LSnap[I].IconName := LItem.FIconName;
    LSnap[I].Position := LItem.FPosition;
    LSnap[I].Visible := LItem.FVisible;
    LSnap[I].Width := LItem.FWidth;
    LSnap[I].OnClick := LItem.FOnClick;
  end;

  FreeAndNil(FPendingUser);
  inherited;

  { 항목 ID 는 컬렉션 안에서 다시 쓰이지 않는다 — 처음 항목이 그대로 있으면 읽기가 손대지 않은 것이다. }
  var LSame := FButtons.Count = Length(LSnap);
  for var I := 0 to FButtons.Count - 1 do
  begin
    if not LSame then
    begin
      Break;
    end;

    LSame := FButtons[I].ID = LSnap[I].ID;
  end;

  FButtons.BeginUpdate;
  try
    if not LSame then
    begin
      FButtons.Clear;
      for var I := 0 to High(LSnap) do
      begin
        var LItem := FButtons.Add(LSnap[I].IconName, LSnap[I].Position);
        LItem.FAccessibleName := LSnap[I].AccessibleName;
        LItem.FAutomationId := LSnap[I].AutomationId;
        LItem.FBuiltIn := LSnap[I].BuiltIn;
        LItem.FEnabled := LSnap[I].Enabled;
        LItem.FHint := LSnap[I].Hint;
        LItem.FVisible := LSnap[I].Visible;
        LItem.FWidth := LSnap[I].Width;
        LItem.FOnClick := LSnap[I].OnClick;
      end;
    end;

    if Assigned(FPendingUser) then
    begin
      for var I := FButtons.Count - 1 downto 0 do
      begin
        if not FButtons[I].FBuiltIn then
        begin
          FButtons.Delete(I);
        end;
      end;

      for var I := 0 to FPendingUser.Count - 1 do
      begin
        TCollectionItem(FButtons.Add('')).Assign(FPendingUser[I]);
      end;
    end;
  finally
    FreeAndNil(FPendingUser);
    FButtons.EndUpdate;
  end;
end;

function TButtonEdit.HasUserButtons: Boolean;
begin
  Result := False;
  for var I := 0 to FButtons.Count - 1 do
  begin
    if not FButtons[I].FBuiltIn then
    begin
      Exit(True);
    end;
  end;
end;

function TButtonEdit.UserButtonsSignature: string;
begin
  Result := '';
  for var I := 0 to FButtons.Count - 1 do
  begin
    var LItem := FButtons[I];
    if LItem.FBuiltIn then
    begin
      Continue;
    end;

    Result := Result + Format('%s|%s|%s|%s|%d|%d|%d|%d|%d|%p'#10, [LItem.FIconName, LItem.FHint, LItem.FAccessibleName,
      LItem.FAutomationId, Ord(LItem.FEnabled), Ord(LItem.FPosition), Ord(LItem.FVisible), LItem.FWidth, LItem.FShortCut,
      TMethod(LItem.FOnClick).Code]);
  end;
end;

procedure TButtonEdit.DefineProperties(AFiler: TFiler);

  function DoWrite: Boolean;
  begin
    if AFiler.Ancestor is TButtonEdit then
    begin
      Result := UserButtonsSignature <> TButtonEdit(AFiler.Ancestor).UserButtonsSignature;
    end
    else
    begin
      Result := HasUserButtons;
    end;
  end;

begin
  inherited;

  AFiler.DefineProperty('UserButtons', ReadUserButtons, WriteUserButtons, DoWrite);
end;

procedure TButtonEdit.ReadUserButtons(AReader: TReader);
begin
  FreeAndNil(FPendingUser);
  FPendingUser := TButtonEditItems.Create(Self, TButtonEditItem);
  AReader.ReadValue;
  AReader.ReadCollection(FPendingUser);

  { ReadState 밖에서 읽혔으면(컴포넌트를 통째로 읽지 않고 이 프로퍼티만 읽은 경우) 바로 붙인다. }
  if not (csReading in ComponentState) then
  begin
    for var I := 0 to FPendingUser.Count - 1 do
    begin
      TCollectionItem(FButtons.Add('')).Assign(FPendingUser[I]);
    end;

    FreeAndNil(FPendingUser);
  end;
end;

procedure TButtonEdit.WriteUserButtons(AWriter: TWriter);
begin
  var LUser := TButtonEditItems.Create(Self, TButtonEditItem);
  try
    for var I := 0 to FButtons.Count - 1 do
    begin
      if not FButtons[I].FBuiltIn then
      begin
        LUser.Add('').Assign(FButtons[I]);
      end;
    end;

    AWriter.WriteCollection(LUser);
  finally
    LUser.Free;
  end;
end;

procedure TButtonEdit.ButtonsChanged;
begin
  if HandleAllocated then
  begin
    EnsureCaretVisible;
    Invalidate;
  end;
end;

function TButtonEdit.EffectiveButtonWidth(AItem: TButtonEditItem): Integer;
begin
  if AItem.FWidth > 0 then
  begin
    // 명시 너비: 96DPI 논리값을 현재 DPI 로 스케일
    Result := MulDiv(AItem.FWidth, CurrentPPI, 96);
  end
  else
  begin
    // 자동: 컨트롤 높이에 비례한 정사각 → 높이와 균형
    Result := Height;
  end;
end;

procedure TButtonEdit.FillButtonBg(const ARect: TRect; AIsRight: Boolean;
  AColor: TColor; AD2D: TD2DCanvas; AAlpha: Single);
begin
  { 버튼 배경이 외곽 테두리 선·둥근 모서리를 덮지 않도록 프레임 두께만큼 안쪽으로 들인다 }
  var LInset := FrameInset;
  var LFill := ARect;
  Inc(LFill.Top, LInset);
  Dec(LFill.Bottom, LInset);

  { 컨트롤 가장자리에 접한 쪽 모서리만 둥글게 — 안쪽은 각져야 텍스트 영역과 이어져 보인다 }
  var LCorners: TCornerFlags := [];
  if AIsRight then
  begin
    Dec(LFill.Right, LInset);
    if ARect.Right >= Width then
    begin
      LCorners := [cfTopRight, cfBottomRight];
    end;
  end
  else
  begin
    Inc(LFill.Left, LInset);
    if ARect.Left <= 0 then
    begin
      LCorners := [cfTopLeft, cfBottomLeft];
    end;
  end;

  { 실제 칠하기는 캔버스가 한다 — 스핀·드롭다운 버튼과 같은 메서드를 거치게 해
    모서리 처리가 컨트롤마다 갈리지 않게 한다. }
  AD2D.FillRoundRectCorners(LFill, FrameRadius, LCorners, AColor, AAlpha);
end;

function TButtonEdit.GetEditContentRect: TRect;
begin
  // 베이스가 RightReservedWidth(우측 버튼)+Clear 까지 반영하므로 좌측 버튼만 추가 인셋
  Result := inherited GetEditContentRect;
  Inc(Result.Left, GetLeftButtonsWidth);
end;

{ 주의: <b>단추 폭만</b> 뺀다 — 글자-단추 사이 여백까지 빼면 그만큼 <b>흰 띠</b>가 남는다.
  「테두리 안쪽에서 단추만 뺀 전부」가 이 칠의 뜻이다. }
function TButtonEdit.SelectionRightEdge: Integer;
begin
  Result := Width - GetRightButtonsWidth;
end;

function TButtonEdit.RightReservedWidth: Integer;
begin
  Result := GetRightButtonsWidth;
  if Result > 0 then
  begin
    Inc(Result, MulDiv(4, CurrentPPI, 96));   // 96DPI 논리 4px 텍스트-버튼 간격
  end;
end;

function TButtonEdit.GetLeftButtonsWidth: Integer;
begin
  Result := 0;
  for var I := 0 to FButtons.Count - 1 do
  begin
    if FButtons[I].FVisible and (FButtons[I].FPosition = bpLeft) then
    begin
      Inc(Result, EffectiveButtonWidth(FButtons[I]));
    end;
  end;
end;

function TButtonEdit.GetRightButtonsWidth: Integer;
begin
  Result := 0;
  for var I := 0 to FButtons.Count - 1 do
  begin
    if FButtons[I].FVisible and (FButtons[I].FPosition = bpRight) then
    begin
      Inc(Result, EffectiveButtonWidth(FButtons[I]));
    end;
  end;
end;

function TButtonEdit.ButtonRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  if (AIndex < 0) or (AIndex >= FButtons.Count) then
  begin
    Exit;
  end;

  if not FButtons[AIndex].FVisible then
  begin
    Exit;
  end;

  // 좌/우 배치별로 누적 오프셋을 따로 쌓는다(숨김 버튼은 자리를 차지하지 않는다).
  var LLeftX := 0;
  var LRightX := Width - GetRightButtonsWidth;

  for var I := 0 to FButtons.Count - 1 do
  begin
    var LItem := FButtons[I];
    if not LItem.FVisible then
    begin
      Continue;
    end;

    var LW := EffectiveButtonWidth(LItem);
    if LItem.FPosition = bpLeft then
    begin
      if I = AIndex then
      begin
        Exit(Rect(LLeftX, 0, LLeftX + LW, Height));
      end;

      Inc(LLeftX, LW);
    end
    else
    begin
      if I = AIndex then
      begin
        Exit(Rect(LRightX, 0, LRightX + LW, Height));
      end;

      Inc(LRightX, LW);
    end;
  end;
end;

procedure TButtonEdit.ClickButton(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FButtons.Count) then
  begin
    Exit;
  end;

  var LItem := FButtons[AIndex];
  if not LItem.FVisible or not LItem.FEnabled then
  begin
    Exit;
  end;

  LItem.InvokeClick;
end;

function TButtonEdit.KeyButton: Integer;
begin
  for var LSide in [bpRight, bpLeft] do
    for var I := 0 to FButtons.Count - 1 do
    begin
      if (FButtons[I].FPosition = LSide) and FButtons[I].FVisible and FButtons[I].FEnabled then
      begin
        Exit(I);
      end;
    end;

  Result := -1;
end;

procedure TButtonEdit.KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc);
begin
  inherited;

  { 뜻을 적어 둔(Hint) 단추만 — 이름 없는 단추는 알릴 말이 없다 }
  var LButton := KeyButton;
  for var I := 0 to FButtons.Count - 1 do
  begin
    var LItem := FButtons[I];
    if not LItem.FVisible or not LItem.FEnabled or (LItem.Hint = '') then
    begin
      Continue;
    end;

    if LItem.FShortCut <> 0 then
    begin
      AAdd(LItem.FShortCut, LItem.Hint);
    end
    else
    if I = LButton then
    begin
      AAdd(VK_F4, LItem.Hint);
    end;
  end;
end;

procedure TButtonEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  var LKey := Key;
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  if (Key = 0) or (Key <> LKey) then
  begin
    Exit;
  end;

  var LButton := -1;
  var LPressed := Vcl.ShortCuts.ShortCut(Key, Shift * [ssShift, ssCtrl, ssAlt]);
  for var I := 0 to FButtons.Count - 1 do
  begin
    if (FButtons[I].FShortCut <> 0) and (FButtons[I].FShortCut = LPressed) and FButtons[I].FVisible and
      FButtons[I].FEnabled then
    begin
      LButton := I;
      Break;
    end;
  end;

  if (LButton < 0) and (((Key = VK_F4) and (Shift * [ssShift, ssCtrl, ssAlt] = [])) or
    ((Key = VK_DOWN) and (Shift * [ssShift, ssCtrl, ssAlt] = [ssAlt]))) then
  begin
    LButton := KeyButton;
  end;

  if LButton >= 0 then
  begin
    { 버튼의 처리기가 이 칸을 없앨 수 있다 }
    Key := 0;
    if not Vcl.Base.Controls.KeyIsRepeated then
    begin
      ClickButton(LButton);
    end;
  end;
end;

function TButtonEdit.HitButton(AX, AY: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to FButtons.Count - 1 do
  begin
    if ButtonRect(I).Contains(Point(AX, AY)) then
    begin
      Exit(I);
    end;
  end;
end;

procedure TButtonEdit.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    var LIdx := HitButton(AX, AY);
    if (LIdx >= 0) and FButtons[LIdx].FEnabled then
    begin
      FPressedIndex := LIdx;
      Invalidate;
      Exit;
    end;
  end;

  inherited;
end;

procedure TButtonEdit.CMHintShow(var AMsg: TCMHintShow);
begin
  var LIndex := HitButton(AMsg.HintInfo.CursorPos.X, AMsg.HintInfo.CursorPos.Y);

  var LHint := '';
  if LIndex >= 0 then
  begin
    LHint := GetShortHint(FButtons[LIndex].Hint);
  end;

  if LHint = '' then
  begin
    inherited;

    Exit;
  end;

  AnswerPartHint(AMsg, LHint, ButtonRect(LIndex));
end;

procedure TButtonEdit.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  var LNewHot := HitButton(AX, AY);
  if LNewHot <> FHotIndex then
  begin
    FHotIndex := LNewHot;
    ChangeHotPart(LNewHot);   { 버튼 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;

  inherited;
end;

procedure TButtonEdit.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  if (AButton = mbLeft) and (FPressedIndex >= 0) then
  begin
    var LIdx := FPressedIndex;
    FPressedIndex := -1;
    Invalidate;

    // 눌렀던 버튼 위에서 뗐을 때만 클릭 — UIA Invoke 와 동일한 디스패치 경로를 쓴다.
    if HitButton(AX, AY) = LIdx then
    begin
      ClickButton(LIdx);
    end;

    Exit;
  end;

  inherited;
end;

function TButtonEdit.UIAElements: TUIAElements;
begin
  Result := nil;

  for var I := 0 to FButtons.Count - 1 do
  begin
    var LRect := ButtonRect(I);
    if LRect.IsEmpty then
    begin
      Continue;   // 숨김 버튼은 노출하지 않는다(렌더·히트테스트와 동일 판정).
    end;

    var LItem := FButtons[I];

    var LElement := Default(TUIAElement);
    LElement.Id := I;
    LElement.Role := urButton;
    LElement.Patterns := [upInvoke];
    LElement.Enabled := LItem.FEnabled;   // 제로필 False 가 '비활성 오보고'가 되므로 반드시 명시.
    LElement.Level := -1;
    LElement.ParentId := -1;

    // 이름: AccessibleName(평문) → Hint(태그 제거) → 아이콘명 폴백.
    // 주의: Hint 는 THintWindow 가 HTML 로 렌더할 수 있어 태그가 섞일 수 있다 —
    //   그대로 넘기면 화면 리더가 '<b>' 까지 읽는다.
    LElement.Name := LItem.FAccessibleName;
    if LElement.Name = '' then
    begin
      LElement.Name := HtmlTextToPlain(LItem.FHint);
    end;

    if LElement.Name = '' then
    begin
      LElement.Name := LItem.FIconName;
    end;

    // AutomationId: 명시값 → 아이콘명 폴백(버튼은 컴포넌트 Name 이 없다).
    LElement.AutomationId := LItem.FAutomationId;
    if LElement.AutomationId = '' then
    begin
      LElement.AutomationId := LItem.FIconName;
    end;

    // 프래그먼트 Bounds 는 스크린 좌표 규약.
    var LTopLeft := ClientToScreen(LRect.TopLeft);
    var LBotRight := ClientToScreen(LRect.BottomRight);
    LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

    Result := Result + [LElement];
  end;
end;

procedure TButtonEdit.UIAElementInvoke(const AId: Integer);
begin
  ClickButton(AId);   // 마우스 클릭과 동일 경로(가시·활성 검사 포함).
end;

procedure TButtonEdit.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  if FHotIndex >= 0 then
  begin
    FHotIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TButtonEdit.PaintOverlay(AD2D: TD2DCanvas);
begin
  { 버튼이 없으면 즉시 반환 }
  if FButtons.Count = 0 then
  begin
    Exit;
  end;

  { 버튼 렌더링 — 이미 열려 있는 D2D 세션(AD2D)을 그대로 사용.
    BeginD2DPaint/EndDraw 호출 금지 }
  for var I := 0 to FButtons.Count - 1 do
  begin
    var LRect := ButtonRect(I);   // 히트테스트·UIA 와 동일한 레이아웃 소스
    if LRect.IsEmpty then
    begin
      Continue;   // 숨김 버튼
    end;

    PaintButton(I, LRect, AD2D);
  end;
end;

procedure TButtonEdit.PaintButton(AIndex: Integer; const ARect: TRect;
  AD2D: TD2DCanvas);
begin
  var LItem := FButtons[AIndex];
  var LIsPressed := (AIndex = FPressedIndex) and LItem.FEnabled;

  { 배경·아이콘 색 — 부분(part) 스타일 'button'.
    주의: hover 는 "지금 hot 인가"가 아니라 세기로 판정한다 — 마우스가 이미 빠져나간 버튼도
      빠지는 동안 계속 그려져야 전환이 끊기지 않는다. 눌림은 즉시(전환 없음). }
  var LHoverT: Single := 0;
  if LItem.FEnabled then
  begin
    LHoverT := PartHoverAlpha(AIndex);
  end;

  if LIsPressed or (LHoverT > 0.001) then
  begin
    var LPartState := ssHover;
    var LDefault := Theme('button.hover');
    var LFillAlpha := LHoverT;
    if LIsPressed then
    begin
      LPartState := ssPressed;
      LDefault := Theme('button.pressed');
      LFillAlpha := 1.0;
    end;

    var LBgColor: TColor;
    if ResolveStyleColor(ResolvedPartStyle('button', LPartState).Bg, LDefault, LBgColor) then
    begin
      FillButtonBg(ARect, LItem.FPosition = bpRight, LBgColor, AD2D, LFillAlpha);
    end;
  end;

  var LIconDefault := Theme('text');
  var LIconState := ssNormal;
  if not LItem.FEnabled then
  begin
    LIconDefault := Theme('text.disabled');
    LIconState := ssDisabled;
  end;

  var LIconColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('button', LIconState).Fg, LIconDefault, LIconColor);

  { 아이콘 크기: 96DPI 기준 14px → 현재 DPI 로 스케일 }
  var LIconSize := MulDiv(ICON_SIZE_96, CurrentPPI, 96);

  if (LItem.FIconName <> '') and SvgIcons.Contains(LItem.FIconName) then
  begin
    var LCX := (ARect.Left + ARect.Right - LIconSize) div 2;
    var LCY := (ARect.Top + ARect.Bottom - LIconSize) div 2;
    SvgIcons.DrawState(LItem.FIconName, AD2D, LCX, LCY, LIconSize, LIconColor, LItem.FEnabled);
  end
  else
  begin
    { "···" 도트 3개를 직접 그리기. 도트 간격 ±4px, 반지름 1px — DPI 스케일 적용 }
    var LCX := (ARect.Left + ARect.Right) div 2;
    var LCY := (ARect.Top + ARect.Bottom) div 2;
    var LDotGap := MulDiv(4, CurrentPPI, 96);
    AD2D.FillCircle(LCX - LDotGap, LCY, 1, LIconColor);
    AD2D.FillCircle(LCX, LCY, 1, LIconColor);
    AD2D.FillCircle(LCX + LDotGap, LCY, 1, LIconColor);
  end;
end;

procedure TButtonEdit.ThemeChanged;
begin
  inherited;
  Invalidate;
end;

procedure TButtonEdit.WMSize(var AMsg: TWMSize);
begin
  inherited;

  if HandleAllocated then
  begin
    EnsureCaretVisible;
    Invalidate;
  end;
end;

{ TDropdownEdit }

{$ENDREGION}

{$REGION 'TDropdownEdit'}
constructor TDropdownEdit.Create(AOwner: TComponent);
begin
  inherited;
  FDropdownHeight := 200;
  FDropdownWidth := 0;

  var LBtn := Buttons.Add('', bpRight);
  LBtn.FWidth := 0;       // 0 = 자동(높이 비례 정사각)
  LBtn.FOnClick := DoDropdownClick;

  { 주의: <b>이름 없는 단추는 스크린리더가 「단추」라고만 읽는다.</b> 이 단추는 아이콘을
    직접 그려(chevron) <c>IconName</c> 이 비어 있으므로 이름 폴백이 전부 빈손이다 —
    여기서 한 번 주면 <b>드롭다운을 쓰는 모든 컨트롤</b>이 덮인다. }
  LBtn.FAccessibleName := SLangDef('ui.expand', '확장');
end;

destructor TDropdownEdit.Destroy;
begin
  { ShowDropdown 모달 루프 도중 호스트 폼이 닫혀 본체가 파괴되면, 스택에 중첩된 모든
    생존 감시 프레임(재진입 type-ahead 로 다중 가능)의 노드를 순회하며 Alive 를 끈다 —
    각 프레임의 finally 가 복귀 후 이미 해제된 Self 필드를 만지지 않도록. }
  var LNode := FAliveChain;
  while LNode <> nil do
  begin
    LNode^.Alive := False;
    LNode := LNode^.Prev;
  end;

  inherited;
end;

procedure TDropdownEdit.BeginAliveGuard(var ANode: TAliveNode);
begin
  ANode.Alive := True;
  ANode.Prev := FAliveChain;
  FAliveChain := @ANode;
end;

function TDropdownEdit.EndAliveGuard(var ANode: TAliveNode): Boolean;
begin
  Result := ANode.Alive;
  if Result then
  begin
    { 정상 복귀 — 이 프레임 노드를 체인에서 제거. 파괴됐으면(Result=False) 체인/Self 는
      이미 무효이므로 FAliveChain 을 만지지 않는다. }
    FAliveChain := ANode.Prev;
  end;
end;

const
  { CM_SCUIA_EXPAND 의 LParam: DroppedDown := True 가 보냈다(0 은 UIA) }
  POSTED_BY_PROPERTY = 1;

procedure TDropdownEdit.CMSCUIAExpand(var AMessage: TMessage);
begin
  { DroppedDown := True 가 보낸 것이다 — 그 사이에 False 를 넣었으면(또는 이미 열렸으면) 열지 않는다 }
  if AMessage.LParam = POSTED_BY_PROPERTY then
  begin
    if not IsDropdownOpening then
    begin
      Exit;
    end;

    FOpeningWindow := 0;
  end;

  // 메인 스레드의 정상 메시지 처리 문맥 — 여기서는 ShowDropdown 의 모달 루프에 들어가도 안전하다.
  if AMessage.WParam <> 0 then
  begin
    if not IsDropdownOpen then
    begin
      ShowDropdown;
    end;
  end
  else
  begin
    CloseDropdown;
  end;
end;

function TDropdownEdit.UIAPatterns: TUIAPatterns;
begin
  Result := inherited UIAPatterns + [upExpandCollapse];
end;

function TDropdownEdit.UIAExpanded: Boolean;
begin
  Result := IsDropdownOpen;
end;

procedure TDropdownEdit.UIAExpandSelf(const AExpand: Boolean);
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  // 주의: 직접 호출 금지 — ShowDropdown 은 자체 모달 루프를 돈다(CM_SCUIA_EXPAND 주석 참조).
  PostMessage(Handle, CM_SCUIA_EXPAND, WPARAM(Ord(AExpand)), 0);
end;

procedure TDropdownEdit.SetDroppedDown(AValue: Boolean);
begin
  if not AValue then
  begin
    { 열기로 한 것도 거둔다 — 두면 닫으라고 한 뒤에 열린다 }
    FOpeningWindow := 0;
    CloseDropdown;

    Exit;
  end;

  if IsDropdownOpen or IsDropdownOpening then
  begin
    Exit;
  end;

  if PostMessage(Handle, CM_SCUIA_EXPAND, 1, POSTED_BY_PROPERTY) then
  begin
    FOpeningWindow := Handle;
  end;
end;

{ 창을 다시 만들면 보낸 메시지도 함께 사라진다 — 그때는 열기로 한 것이 아니다 }
function TDropdownEdit.IsDropdownOpening: Boolean;
begin
  Result := (FOpeningWindow <> 0) and HandleAllocated and (FOpeningWindow = Handle);
end;

procedure TDropdownEdit.DoDropdownClick(Sender: TObject);
begin
  ShowDropdown;
end;

procedure TDropdownEdit.SetDropdownControl(AValue: TWinControl);
begin
  if FDropdownControl = AValue then
  begin
    Exit;
  end;

  if Assigned(FDropdownControl) then
  begin
    FDropdownControl.RemoveFreeNotification(Self);
  end;

  FDropdownControl := AValue;

  if Assigned(FDropdownControl) then
  begin
    FDropdownControl.FreeNotification(Self);
  end;
end;

procedure TDropdownEdit.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  // 드롭다운 콘텐츠 컨트롤이 먼저 해제되면 dangling 참조를 끊는다
  // (ShowDropdown 의 Parent 설정 / CloseDropdown 의 Parent 접근 UAF 방지)
  if (Operation = opRemove) and (AComponent = FDropdownControl) then
  begin
    FDropdownControl := nil;
  end;
end;

procedure TDropdownEdit.PaintButton(AIndex: Integer; const ARect: TRect;
  AD2D: TD2DCanvas);
begin
  if AIndex = 0 then
  begin
    var LItem := Buttons[0];
    var LIsPressed := (AIndex = FPressedIndex) and LItem.FEnabled;

    { 배경·화살표 색 — 부분(part) 스타일 'button'(TButtonEdit 과 같은 이름·같은 토큰).
      주의: hover 는 세기로 판정한다(위 DrawButton 과 같은 이유). 눌림은 즉시. }
    var LHoverT: Single := 0;
    if LItem.FEnabled then
    begin
      LHoverT := PartHoverAlpha(AIndex);
    end;

    if LIsPressed or (LHoverT > 0.001) then
    begin
      var LPartState := ssHover;
      var LBgDefault := Theme('button.hover');
      var LFillAlpha := LHoverT;
      if LIsPressed then
      begin
        LPartState := ssPressed;
        LBgDefault := Theme('button.pressed');
        LFillAlpha := 1.0;
      end;

      var LBgColor: TColor;
      if ResolveStyleColor(ResolvedPartStyle('button', LPartState).Bg, LBgDefault, LBgColor) then
      begin
        FillButtonBg(ARect, LItem.FPosition = bpRight, LBgColor, AD2D, LFillAlpha);
      end;
    end;

    var LCX := (ARect.Left + ARect.Right) div 2;
    var LCY := (ARect.Top + ARect.Bottom) div 2;
    var LArrowDefault := Theme('text');
    var LArrowState := ssNormal;
    if not LItem.FEnabled then
    begin
      LArrowDefault := Theme('text.disabled');
      LArrowState := ssDisabled;
    end;

    var LArrowColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('button', LArrowState).Fg, LArrowDefault, LArrowColor);

    { 드롭다운 표시 — 공용 꺾쇠 글리프(Vcl.ButtonRender). 삼각형을 직접 찍지 않는다. }
    DrawDropChevronAt(AD2D, LCX, LCY, LArrowColor, CurrentPPI);
  end
  else
  begin
    inherited;
  end;
end;

procedure TDropdownEdit.DoDropDown;
begin
  if Assigned(FOnDropdown) then
  begin
    FOnDropdown(Self);
  end;
end;

{ Compares only: AControl may be freed already. }
function IsStillIn(APopup, AControl: TWinControl): Boolean;
begin
  for var I := 0 to APopup.ControlCount - 1 do
  begin
    if APopup.Controls[I] = AControl then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

procedure TDropdownEdit.ShowDropdown;
begin
  if FDropdownControl = nil then
  begin
    Exit;
  end;

  DoDropDown;

  var LPopupW := FDropdownWidth;
  if LPopupW <= 0 then
  begin
    LPopupW := Width;

    var LContentW := DropdownContentWidth;
    if LContentW > LPopupW then
    begin
      { 주의: 모니터 작업 영역보다 넓히지 않는다 — 아주 긴 항목 하나가 화면을 가로지르지 않게. }
      var LMon := Screen.MonitorFromWindow(Handle);
      if Assigned(LMon) and (LContentW > LMon.WorkareaRect.Width) then
      begin
        LContentW := LMon.WorkareaRect.Width;
      end;

      LPopupW := LContentW;
    end;
  end;

  { 주의: 드롭다운은 한 번에 하나 — 이 에디트를 담지 않은 다른 팝업을 먼저 닫는다(CloseUnrelatedPopups). }
  CloseUnrelatedPopups(Self);

  var LPt := ClientToScreen(Point(0, Height));

  { 내용이 계약을 구현하면 호스트를 건네고 현재 값을 알려 준다. 구현하지 않은 내용은
    그냥 띄우기만 한다(옵트인). }
  var LContent: IDropdownContent := nil;
  var LHeight := FDropdownHeight;
  if Supports(FDropdownControl, IDropdownContent, LContent) then
  begin
    LContent.SetDropdownHost(Self);
    LContent.PrepareDropdown(Text);

    { 주의: DropdownHeight 를 0 으로 둔 때만 내용에게 묻는다 — 앱이 명시한 높이를 내용이
      말없이 덮으면, 높이를 지정했는데 안 먹는 것처럼 보인다. }
    if LHeight <= 0 then
    begin
      LHeight := LContent.DropdownPreferredHeight;
    end;
  end;

  var LPopup := TPopupControl.CreatePopup(nil);

  { ShowAt 은 자체 모달 루프(Application.HandleMessage)를 돈다. 그 도중 호스트 폼이
    닫히면 본체(Self)가 파괴될 수 있으므로 스택 지역 생존 노드로 감지한다.
    파괴되면 Self 필드(FDropdownControl)는 이미 해제됐으니 만지지 않는다.
    재진입(AutoFilter type-ahead)으로 프레임이 중첩돼도 소멸자가 체인 전체를 끈다. }
  var LNode: TAliveNode;
  var LAlive := True;
  BeginAliveGuard(LNode);
  var LShown := FDropdownControl;
  try
    LPopup.Width := LPopupW;
    LPopup.Height := LHeight;

    FDropdownControl.Parent := LPopup;
    FDropdownControl.Align := alClient;
    { 펼치기 전까지 숨겨 둔 내용(계산기)도 보인다. 숨은 채면 빈 드롭다운이 뜨고 키도 받지 못한다 }
    FDropdownControl.Visible := True;

    LPopup.AnchorHeight := Height;

    LPopup.Opener := Self;   { 이 컨트롤의 창 안에 띄운다 }
    LPopup.FocusStays := not KeysGoToDropdown;
    if KeysGoToDropdown then
    begin
      LPopup.Content := FDropdownControl;
    end;
    LPopup.ShowAt(LPt.X, LPt.Y);
  finally
    { The content lets go of its host, or it could call an edit that is gone. Not when the content itself was freed
      meanwhile, with this edit or by the program: then it is no longer in the popup, and LContent leads to freed memory. }
    if (LContent <> nil) and IsStillIn(LPopup, LShown) then
    begin
      LContent.SetDropdownHost(nil);
    end;

    LAlive := EndAliveGuard(LNode);
    if LAlive and Assigned(FDropdownControl) then
    begin
      FDropdownControl.Parent := nil;
      FDropdownControl.Align := alNone;
    end;

    { Self 가 파괴됐어도 LPopup(Owner=nil)은 살아 있고, 콘텐츠는 Self 와 함께
      해제되며 팝업에서 분리됐으므로 LPopup.Free 는 안전하다. }
    LPopup.Free;
  end;

  if LAlive and Assigned(FOnCloseUp) then
  begin
    FOnCloseUp(Self);
  end;
end;

function TDropdownEdit.DropdownContentWidth: Integer;
begin
  Result := 0;
end;

procedure TDropdownEdit.CloseDropdown;
begin
  if IsDropdownOpen then
  begin
    TPopupControl(FDropdownControl.Parent).ClosePopup;
  end;
end;

procedure TDropdownEdit.AcceptDropdownValue(const AValue: string);
begin
  CloseDropdown;

  Text := AValue;
  SelectAll;
end;

procedure TDropdownEdit.SetDropdownHeight(AHeight: Integer);
begin
  if AHeight <= 0 then
  begin
    Exit;
  end;

  FDropdownHeight := AHeight;

  if IsDropdownOpen then
  begin
    TPopupControl(FDropdownControl.Parent).Height := AHeight;
  end;
end;

function TDropdownEdit.IsDropdownOpen: Boolean;
begin
  Result := (FDropdownControl <> nil) and (FDropdownControl.Parent <> nil)
    and (FDropdownControl.Parent is TPopupControl) and not TPopupControl(FDropdownControl.Parent).Closing;
end;

procedure TDropdownEdit.HideDropdown;
begin
  if (FDropdownControl <> nil) and (FDropdownControl.Parent is TPopupControl) then
  begin
    TPopupControl(FDropdownControl.Parent).CloseAtOnce;
  end;
end;

procedure TDropdownEdit.KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc);
begin
  AAdd(VK_F4, SLangDef('fieldkey.list', '목록'));
end;

function TDropdownEdit.KeysGoToDropdown: Boolean;
begin
  Result := False;
end;

procedure TDropdownEdit.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;

  { 키가 칸에 남은 채 펼친 것도 Esc 로 닫힌다 — 취소 단추로 가지 않는다 }
  if (AMsg.CharCode = VK_ESCAPE) and IsDropdownOpen then
  begin
    AMsg.Result := 1;
  end;
end;

procedure TDropdownEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) and IsDropdownOpen then
  begin
    Key := 0;
    CloseDropdown;

    Exit;
  end;

  inherited;
end;

function TDropdownEdit.ArrowsLeave: Boolean;
begin
  Result := False;
end;

function TDropdownEdit.LeaveByKey: Boolean;
begin
  HideDropdown;
  Result := inherited LeaveByKey;
end;

{ TFileEdit }

{$ENDREGION}

{$REGION 'TFileEdit'}
const
  { 파일 에디트의 기본 필터 — 이 값이면 .dfm 에 쓰지 않는다. }
  CFileEditDefaultFilter = 'All Files (*.*)|*.*';

constructor TFileEdit.Create(AOwner: TComponent);
begin
  inherited;
  FFilter := CFileEditDefaultFilter;

  var LBtn := Buttons.Add('folder-open', bpRight);
  LBtn.FOnClick := DoButtonClick;
end;

{ 'Text (*.txt)|*.txt|All (*.*)|*.*' 형식의 VCL Filter 문자열을 IFileDialog 의
  FileTypes 컬렉션으로 옮긴다. 홀수 인덱스=표시명, 짝수=마스크 쌍이다. }
function TFileEdit.IsFilterStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FFilter = CFileEditDefaultFilter);
end;

procedure SetFileDialogFilter(ADialog: TCustomFileDialog; const AFilter: string);
begin
  ADialog.FileTypes.Clear;
  if AFilter = '' then
  begin
    Exit;
  end;

  var LParts := AFilter.Split(['|']);
  var I := 0;
  while I + 1 < Length(LParts) do
  begin
    var LItem := ADialog.FileTypes.Add;
    LItem.DisplayName := LParts[I];
    LItem.FileMask := LParts[I + 1];
    Inc(I, 2);
  end;
end;

procedure TFileEdit.DoButtonClick(Sender: TObject);
begin
  { 주의: TOpenDialog/TSaveDialog 가 아니라 TFileOpenDialog/TFileSaveDialog 를 직접 쓴다.
    TOpenDialog 는 조건이 어긋나면 조용히 <b>구형(Windows 3.x 형태)</b> 다이얼로그로
    폴백하는데, 실제로 그렇게 떴다. 폴더 선택(Vcl.SelectDirectory)은 처음부터
    TFileOpenDialog 를 써서 문제가 없었으므로 같은 방식으로 맞춘다. }
  var LDlg: TCustomFileDialog;
  if FSaveMode then
  begin
    LDlg := TFileSaveDialog.Create(nil);
  end
  else
  begin
    LDlg := TFileOpenDialog.Create(nil);
  end;

  try
    if FDialogTitle <> '' then
    begin
      LDlg.Title := FDialogTitle;
    end;

    SetFileDialogFilter(LDlg, FFilter);
    LDlg.DefaultExtension := FDefaultExt;

    { FileName 은 파일명 칸에만 넣고, 경로는 시작 폴더로 분리해 넘긴다 —
      전체 경로를 통째로 넣으면 파일명 칸에 경로가 그대로 보인다. }
    if Text <> '' then
    begin
      LDlg.FileName := TPath.GetFileName(Text);
      var LDir := TPath.GetDirectoryName(Text);
      if (LDir <> '') and TDirectory.Exists(LDir) then
      begin
        LDlg.DefaultFolder := LDir;
      end;
    end;

    if FSaveMode then
    begin
      LDlg.Options := [fdoOverWritePrompt, fdoPathMustExist, fdoNoReadOnlyReturn];
    end
    else
    begin
      LDlg.Options := [fdoFileMustExist, fdoPathMustExist];
    end;

    if LDlg.Execute then
    begin
      Text := LDlg.FileName;
      if Assigned(FOnFileSelected) then
      begin
        FOnFileSelected(Self);
      end;
    end;
  finally
    LDlg.Free;
  end;
end;

{ TDirectoryEdit }

{$ENDREGION}

{$REGION 'TDirectoryEdit'}
constructor TDirectoryEdit.Create(AOwner: TComponent);
begin
  inherited;

  var LBtn := Buttons.Add('folder-open', bpRight);
  LBtn.FOnClick := DoButtonClick;
end;

procedure TDirectoryEdit.DoButtonClick(Sender: TObject);
var
  LDir: string;
begin
  var LTitle := FDialogTitle;
  if LTitle = '' then
  begin
    LTitle := SLangDef('dialog.select_folder', '폴더 선택');
  end;

  if SelectDir(LTitle, Text, LDir) then
  begin
    Text := LDir;
    if Assigned(FOnDirectorySelected) then
    begin
      FOnDirectorySelected(Self);
    end;
  end;
end;

{ TPasswordEdit }

{$ENDREGION}

{$REGION 'TPasswordEdit'}
constructor TPasswordEdit.Create(AOwner: TComponent);
begin
  inherited;
  FMasked := True;

  var LBtn := Buttons.Add('', bpRight);
  LBtn.FWidth := 0;       // 0 = 자동(높이 비례 정사각)
  LBtn.FOnClick := DoToggleMask;
end;

function TPasswordEdit.IsTextStored: Boolean;
begin
  Result := False;
end;

function TPasswordEdit.KeyButton: Integer;
begin
  Result := -1;
end;

procedure TPasswordEdit.TextAssigned;
begin
  { 화면 버퍼(●)를 맞추는 대입은 값이 바뀐 것이 아니다 — SetPassword 가 한 번 알린다 }
  if not FSuppressChange then
  begin
    inherited;
  end;
end;

procedure TPasswordEdit.DoChange;
begin
  { FSuppressChange 는 SyncMaskedDisplay 의 재귀 진입을 막기 위해 사용 }
  if FSuppressChange then
  begin
    Invalidate;
    Exit;
  end;

  if FMasked then
  begin
    { 마스크 모드: FText 는 ●(#$25CF)와 방금 입력된 실제 문자가 혼재한다.
      비-● 문자를 스캔해 삽입 구간을 파악하고 FPlainText 를 정확히 동기화한다.

      알고리즘:
        1. FText 에서 비-● 문자의 시작 위치(LRealStart, 0-based)와
           실제 문자열(LRealChars)을 추출한다.
        2. 비-● 문자가 없으면 순수 삭제: SelStart 위치에서 삭제분만큼 제거.
        3. 비-● 문자가 있으면 삽입(또는 교체):
           - LRealStart 이전 ●: FPlainText 의 앞부분(변경 없음)
           - LRealStart 이후 ●: FPlainText 의 뒷부분(변경 없음)
           - 가운데 FPlainText 에서 제거된 구간을 계산해 LRealChars 로 교체. }
    var LCurText := FText;
    var LCurLen := Length(LCurText);
    var LPrevLen := Length(FPlainText);

    { 비-마스크 문자(실제 입력) 탐색
      전제: FText 내 비-● 문자는 하나의 연속 구간에만 존재한다.
      일반 키보드 입력(삽입/삭제/교체)에서는 항상 성립하며,
      IME 또는 프로그램적 텍스트 설정 시에는 위반될 수 있다. }
    var LRealStart := -1;   { FText 내 비-● 문자의 첫 0-based 위치 }
    var LSB := TStringBuilder.Create;
    try
      for var I := 1 to LCurLen do
      begin
        if LCurText[I] <> #$25CF then
        begin
          LSB.Append(LCurText[I]);
          if LRealStart < 0 then
          begin
            LRealStart := I - 1;   { 0-based 변환 }
          end;
        end;
      end;
      var LRealChars := LSB.ToString;

      if LRealChars = '' then
      begin
        { 순수 삭제: SelStart(= 삭제가 끝난 커서 위치)에서 삭제분을 제거 }
        var LDeleted := LPrevLen - LCurLen;
        if LDeleted > 0 then
        begin
          Delete(FPlainText, SelStart + 1, LDeleted);
        end;
      end
      else
      begin
        { 삽입 또는 교체:
            - LRealStart ●: FPlainText 앞부분 유지 개수
            - (LCurLen - LRealStart - Length(LRealChars)) ●: FPlainText 뒷부분 유지 개수
            - 가운데 구간(LPrevLen - 앞유지 - 뒤유지)이 삭제된 원래 문자 수 }
        var LLeadingDots := LRealStart;
        var LTrailingDots := LCurLen - LRealStart - Length(LRealChars);

        { 연속성 전제 검증: 비-● 문자가 하나의 연속 구간을 형성해야 한다.
          위반 시 디버그 빌드에서 즉시 감지(릴리스 빌드에서는 Assert 제거됨) }
        Assert(LRealStart + Length(LRealChars) + LTrailingDots = LCurLen,
          SRes(@SButtonEditPasswordSyncAssumptionViolated));

        var LDeletedCount := LPrevLen - LLeadingDots - LTrailingDots;
        if LDeletedCount < 0 then
        begin
          LDeletedCount := 0;
        end;

        { 삭제 먼저: 삽입 기준점(LLeadingDots+1 번째 문자)에서 교체 원본 제거 }
        if LDeletedCount > 0 then
        begin
          Delete(FPlainText, LLeadingDots + 1, LDeletedCount);
        end;

        { 삽입: 실제 문자들을 해당 위치에 끼워 넣기 }
        Insert(LRealChars, FPlainText, LLeadingDots + 1);
      end;

    finally
      LSB.Free;
    end;

    SyncMaskedDisplay;
  end
  else
  begin
    { 비마스크 모드: 표시 텍스트가 그대로 평문 }
    FPlainText := FText;
  end;

  Invalidate;
  inherited;
end;

procedure TPasswordEdit.DoToggleMask(Sender: TObject);
begin
  SetMasked(not FMasked);

  if CanFocus then
  begin
    SetFocus;
  end;
end;

procedure TPasswordEdit.PaintButton(AIndex: Integer; const ARect: TRect;
  AD2D: TD2DCanvas);
begin
  if AIndex = 0 then
  begin
    { 텍스트 비어있거나, 포커스도 없고 호버도 아니면 아이콘 숨김 }
    if Text = '' then
    begin
      Exit;
    end;

    { 주의: 표시 조건을 같은 칸의 지우기(X) 버튼과 맞춘다 — 한 칸에 나란히 놓인 두 버튼이
      서로 다른 때에 나타나면 안 된다.
      지우기 버튼은 칸 어디든 마우스가 있거나(FMouseInside) 포커스만 있어도 보인다 —
      이 버튼만 <b>버튼 위</b> 호버(FHotIndex)로 보이게 하면 X 만 있고 눈은 없는 상태가 된다.
      주의: "버튼 위 호버"(FHotIndex)는 <b>강조</b>의 기준이지 <b>존재</b>의 기준이 아니다 —
        아래 아이콘 색은 그대로 FHotIndex 로 판정한다. }
    if not (Focused or FMouseInside) and (FPressedIndex < 0) then
    begin
      Exit;
    end;

    var LIsHot := (AIndex = FHotIndex) and Buttons[0].FEnabled;
    var LIsPressed := (AIndex = FPressedIndex) and Buttons[0].FEnabled;

    { 배경 색 — 부분(part) 스타일 'button'(TButtonEdit 과 같은 이름·같은 토큰).
      주의: hover 는 세기로 판정한다(위 두 곳과 같은 이유). 눌림은 즉시. }
    var LHoverT: Single := 0;
    if Buttons[0].FEnabled then
    begin
      LHoverT := PartHoverAlpha(AIndex);
    end;

    if LIsPressed or (LHoverT > 0.001) then
    begin
      var LPartState := ssHover;
      var LBgDefault := Theme('button.hover');
      var LFillAlpha := LHoverT;
      if LIsPressed then
      begin
        LPartState := ssPressed;
        LBgDefault := Theme('button.pressed');
        LFillAlpha := 1.0;
      end;

      var LBgColor: TColor;
      if ResolveStyleColor(ResolvedPartStyle('button', LPartState).Bg, LBgDefault, LBgColor) then
      begin
        FillButtonBg(ARect, Buttons[0].FPosition = bpRight, LBgColor, AD2D, LFillAlpha);
      end;
    end;

    var LIconName: string;
    if FMasked then
    begin
      LIconName := 'eye';
    end
    else
    begin
      LIconName := 'eye-off';
    end;

    { 아이콘 색 — 같은 부분 이름(button)이지만 이 타입 전용 규칙(눈 아이콘은 평소 흐리고
      hover 시에만 또렷해진다)이 기본 규칙을 이긴다. }
    var LIconDefault := Theme('text.secondary');
    var LIconPartState := ssNormal;
    if LIsHot then
    begin
      LIconDefault := Theme('text');
      LIconPartState := ssHover;
    end;

    var LIconColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('button', LIconPartState).Fg, LIconDefault, LIconColor);

    { 아이콘 크기: 96DPI 기준 14px → 현재 DPI 로 스케일 }
    var LIconSize := MulDiv(ICON_SIZE_96, CurrentPPI, 96);
    var LCX := (ARect.Left + ARect.Right - LIconSize) div 2;
    var LCY := (ARect.Top + ARect.Bottom - LIconSize) div 2;
    SvgIcons.Draw(LIconName, AD2D, LCX, LCY, LIconSize, LIconColor);
  end
  else
  begin
    inherited;
  end;
end;

{ 가린 값은 다른 스레드·프로세스가 보낸 메시지에는 내주지 않는다 — 점만 보인다. }
function TPasswordEdit.MessageText: string;
begin
  Result := if InSendMessage then inherited MessageText else Text;
end;

procedure TPasswordEdit.SetMessageText(const AValue: string);
begin
  Text := AValue;
end;

function TPasswordEdit.GetPassword: string;
begin
  if FMasked then
  begin
    Result := FPlainText;
  end
  else
  begin
    Result := FText;
  end;
end;

function TPasswordEdit.SetDisplayText(const AValue: string): Boolean;
begin
  // 조상 판은 가려진 TCustomEdit.Text(화면 버퍼)에 쓴다 — 여기서는 평문 Text 가 보인다.
  Text := AValue;
  Result := True;
end;

procedure TPasswordEdit.SetPassword(const AValue: string);
begin
  var Changed := GetPassword <> AValue;
  FPlainText := AValue;
  if FMasked then
  begin
    SyncMaskedDisplay;
  end
  else
  begin
    FSuppressChange := True;
    try
      inherited Text := AValue;
    finally
      FSuppressChange := False;
    end;
  end;

  if Changed then
  begin
    TextAssigned;
  end;
end;

procedure TPasswordEdit.SyncMaskedDisplay;
begin
  FSuppressChange := True;
  try
    inherited Text := StringOfChar(#$25CF, Length(FPlainText));
    SelStart := Length(FText);
  finally
    FSuppressChange := False;
  end;
end;

procedure TPasswordEdit.SetMasked(AValue: Boolean);
begin
  if FMasked <> AValue then
  begin
    FMasked := AValue;

    FSuppressChange := True;
    try
      if FMasked then
      begin
        FPlainText := FText;
        SyncMaskedDisplay;
      end
      else
      begin
        inherited Text := FPlainText;
      end;
    finally
      FSuppressChange := False;
    end;

    Invalidate;
  end;
end;

function TPasswordEdit.UIAValue: string;
begin
  // 마스크 토글(눈 아이콘) 상태와 무관하게 실제 비밀번호는 절대 반환하지 않는다.
  Result := StringOfChar(#$25CF, Length(FPlainText));
end;

procedure TPasswordEdit.UIASetValue(const AValue: string);
begin
  // 베이스 구현은 FText 를 직접 대입해 FPlainText 동기화를 우회하므로,
  // 여기서는 반드시 자체 Text(=SetPassword) 프로퍼티를 경유해야 한다.
  if not ReadOnly then
  begin
    Text := AValue;
  end;
end;

{$ENDREGION}

{$REGION 'TButtonEditItem (Action)'}
function TButtonEditItem.GetAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TButtonEditItem.SetAction(AValue: TBasicAction);
begin
  SetItemAction(FActionLink, Self, AValue, ActionChanged, ActionShownOn);
end;

{ 유휴 갱신이 묻는 자리 — 보이지 않으면 nil }
function TButtonEditItem.ActionShownOn: TControl;
begin
  Result := if (Collection <> nil) and (Collection.Owner is TControl) then TControl(Collection.Owner) else nil;
end;

procedure TButtonEditItem.ActionChanged;
begin
  if FActionLink = nil then
  begin
    Exit;
  end;

  { 주의: 액션이 아니라 링크에서 읽는다. 바뀐 값만 옮긴다 — 항목이 따로 정한 캡션이 액션이 꺼질 때 되돌아가지 않게. }
  var LAct := FActionLink;
  if icEnabled in LAct.Changes then
    Enabled := LAct.Enabled;
  if icVisible in LAct.Changes then
    Visible := LAct.Visible;
  if icHint in LAct.Changes then
    Hint := LAct.Hint;
  if (icImage in LAct.Changes) and (LAct.ImageName <> '') then
  begin
    IconName := LAct.ImageName;
  end;
end;

procedure TButtonEditItem.InvokeClick;
begin
  DispatchItemClick(FActionLink, Self, FOnClick);
end;

destructor TButtonEditItem.Destroy;
begin
  FreeAndNil(FActionLink);

  inherited;
end;
{$ENDREGION}

var
  ButtonEditResStrings: array[0..0] of TResStringItem;

initialization
  ButtonEditResStrings[0].Res := @SButtonEditPasswordSyncAssumptionViolated; ButtonEditResStrings[0].Name := 'SButtonEditPasswordSyncAssumptionViolated';
  RegisterLangStrings('Vcl.ButtonEdit', ButtonEditResStrings);

finalization
  UnregisterLangStrings(ButtonEditResStrings);

end.
