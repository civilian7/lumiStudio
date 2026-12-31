/// <summary>
///   Collection of TActions dedicated to platform controls (the multilingual LangKey is in the base action
///   Vcl.ActionList.TAction).
///   Just place an action on a form and connect it to a menu or button, and frequently used control features work
///   without writing code.
/// </summary>
/// <remarks>
///   <para>How code becomes unnecessary: it uses VCL's action target mechanism. When
///   <c>TCustomAction.HandlesTarget</c> returns True, VCL passes that object to
///   <c>ExecuteTarget</c>/<c>UpdateTarget</c>. VCL offers the control currently focused as candidate, so it
///   applies to "the grid or list you are looking at" without the user specifying a target (the same way as
///   <c>TEditCopy</c> etc. of <c>Vcl.StdActns</c>).</para>
///
///   <para>Enabled is automatic too: <c>UpdateTarget</c> looks at the target state to enable or disable.
///   Without a target or when conditions do not fit, the action dims itself, so the user need not write
///   <c>OnUpdate</c>.</para>
///
///   <para>To fix the target, set a control in <see cref="TControlAction.Control"/>. When set, it applies only
///   to that control regardless of focus.</para>
/// </remarks>
unit Vcl.StdActns;

{ merged (tools\vclport\merge_units.py): SCActions, SCStdCommands }


interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.ActionList,
  Vcl.WinControls,
  Vcl.ActionTargets,
  Vcl.ScrollControl,
  System.SysUtils,
  Vcl.CommandManager;
{$ENDREGION}

{ ---- SCActions ---- }


type
  /// <summary>
  ///   Common base of actions targeting platform controls. A descendant sets the target class with
  ///   <see cref="TargetClass"/> and only implements <see cref="ExecuteTarget"/>.
  /// </summary>
  TControlAction = class(TCustomAction)
  private
    FControl: TControl;
    procedure SetControl(AValue: TControl);
  protected
    /// <summary>Control class this action handles. Descendants must override it.</summary>
    function TargetClass: TControlClass; virtual; abstract;
    /// <summary>
    ///   Picks the actual target: <see cref="Control"/> if set, else the candidate VCL passed (the focused control).
    /// </summary>
    /// <param name="ATarget">Candidate passed by VCL.</param>
    /// <returns>Target control. nil if none.</returns>
    function ResolveTarget(ATarget: TObject): TControl;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Returns True if the fixed control belongs to the target class, or the VCL candidate belongs to it and
/// is visible.</summary>
    /// <remarks>If there is a fixed control, only it is checked. If its class does not fit, it is False without
    /// falling over to the focused one.</remarks>
    function HandlesTarget(Target: TObject): Boolean; override;
    /// <summary><see cref="Control"/>.</summary>
    function FixedTarget: TComponent; override;
    /// <summary>Enables the action if a target control is found, else disables it.</summary>
    /// <remarks>Warning: the action is enabled even if a hidden control resolves as the target.</remarks>
    procedure UpdateTarget(Target: TObject); override;
  published
    /// <summary>
    ///   Fixes the control to apply to. If empty (default), it applies to the focused control.
    /// </summary>
    property Control: TControl read FControl write SetControl;
    property Caption;
    property Enabled;
    property HelpContext;
    property Hint;
    property ImageIndex;
    property ShortCut;
    property Visible;
    property OnHint;
  end;

  /// <summary>Base of things done to the program rather than a control (open file, help, web address …). Always
/// usable while the window is in front.</summary>
  TProgramAction = class(TCustomAction)
  private
    FBeforeExecute: TNotifyEvent;
    FOnAccept: TNotifyEvent;
    FOnCancel: TNotifyEvent;
  protected
    /// <summary>Whether a command is set (not none).</summary>
    function  HasCommand: Boolean; virtual;
    /// <summary>Whether it can be done now.</summary>
    function  CanRun: Boolean; virtual;
    /// <summary>Does the job.</summary>
    /// <returns>True if done. False if the user cancelled in a dialog.</returns>
    function  Run: Boolean; virtual; abstract;
  public
    /// <summary>True if a command is set and the candidate is <c>Application</c>.</summary>
    function  HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
  published
    property Caption;
    property Enabled;
    property HelpContext;
    property Hint;
    property ImageIndex;
    property ShortCut;
    property Visible;
    /// <summary>Called before doing: put initial values to show in the dialog here.</summary>
    property BeforeExecute: TNotifyEvent read FBeforeExecute write FBeforeExecute;
    /// <summary>Called after doing. What was chosen is in the action's properties.</summary>
    property OnAccept: TNotifyEvent read FOnAccept write FOnAccept;
    /// <summary>Called when the user cancels in the dialog.</summary>
    property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
    property OnHint;
  end;

  /// <summary>Base of actions targeting scroll controls.</summary>
  TScrollAction = class(TControlAction)
  public
    /// <summary>False: only moves the screen.</summary>
    function FinishesEditFirst: Boolean; override;
  protected
    function TargetClass: TControlClass; override;
    /// <summary>Target scroll control. nil if none.</summary>
    function ScrollTarget(ATarget: TObject): TScrollControl;
  end;

  /// <summary>Scrolls to the very beginning.</summary>
  TScrollHomeAction = class(TScrollAction)
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>If there is a target scroll control, moves the vertical scroll to the top.</summary>
    procedure ExecuteTarget(Target: TObject); override;
  end;

  /// <summary>Scrolls to the very end.</summary>
  TScrollEndAction = class(TScrollAction)
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>If there is a target scroll control, moves the vertical scroll to the bottom.</summary>
    procedure ExecuteTarget(Target: TObject); override;
  end;

  /// <summary>Scrolls up one screen.</summary>
  TScrollPageUpAction = class(TScrollAction)
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>If there is a target scroll control, scrolls up by the control height.</summary>
    procedure ExecuteTarget(Target: TObject); override;
  end;

  /// <summary>Scrolls down one screen.</summary>
  TScrollPageDownAction = class(TScrollAction)
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>If there is a target scroll control, scrolls down by the control height.</summary>
    procedure ExecuteTarget(Target: TObject); override;
  end;

  /// <summary>Commands of standard edit actions.</summary>
  TEditCommand = (
    ecNone,
    ecCut,
    ecCopy,
    ecPaste,
    ecDelete,
    ecSelectAll,
    ecUndo,
    ecRedo
  );

  /// <summary>
  ///   Action choosing a standard edit (cut, copy, paste, delete, select all, undo, redo) with one
  ///   <see cref="Command"/>.
  /// </summary>
  /// <remarks>
  ///   With <see cref="TControlAction.Control"/> empty, it applies to the edit control currently focused (an
  ///   edit box, memo, grid, list, tree or viewer implementing <c>IEditTarget</c>). Even if focus is in a child
  ///   inside a control, the containing control is found.
  ///   <para>Warning: no shortcut is assigned by default: edit controls already handle Ctrl+C and Ctrl+Z in their own
  ///   <c>KeyDown</c>, so assigning them to the action too would catch the same key in two places.</para>
  /// </remarks>
  TEditAction = class(TControlAction)
  private
    FCommand: TEditCommand;
    procedure SetCommand(AValue: TEditCommand);
    function  EditControl(ATarget: TObject): TControl;
  public
    /// <summary>False: the command deals with the text being typed, so it does not commit.</summary>
    function FinishesEditFirst: Boolean; override;
    /// <summary>Cut, paste and delete are done only to a fixed or focused control.</summary>
    function NeedsChosenTarget: Boolean; override;
  protected
    function TargetClass: TControlClass; override;
  public
    /// <summary>True if the target control implements the edit contract.</summary>
    function  HandlesTarget(Target: TObject): Boolean; override;
    /// <summary>Decides availability from the target's current state (selection, read-only, undo history
/// etc.).</summary>
    procedure UpdateTarget(Target: TObject); override;
    /// <summary>Performs the command on the target.</summary>
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Creates an action and connects it to a button or menu item: a one line attachment in code.</summary>
    /// <param name="AClient">Side receiving the action (a button, menu item, toolbar item etc. with an
    /// <c>Action</c> property).</param>
    /// <param name="ACommand">Command to perform.</param>
    /// <param name="AControl">Target to fix. If <c>nil</c>, the focused edit control.</param>
    /// <returns>The created action. Owned by the owner (form) of the receiving side.</returns>
    class function Bind(AClient: TObject; ACommand: TEditCommand;
      AControl: TControl = nil): TEditAction; static;
  published
    /// <summary>Edit command to perform. Choosing it fills caption and hint from the command if they are empty or
/// default.</summary>
    property Command: TEditCommand read FCommand write SetCommand default ecNone;
  end;

  /// <summary>
  ///   Base of actions that make controls implementing a contract (interface) do something: it looks only at the
  ///   contract without knowing the control kind.
  /// </summary>
  /// <remarks>With <see cref="TControlAction.Control"/> empty, the contract is searched from the focused control up
  /// through its parents.</remarks>
  TTargetAction = class(TControlAction)
  protected
    function TargetClass: TControlClass; override;
    /// <summary>Contract the target must implement.</summary>
    function TargetIID: TGUID; virtual; abstract;
    /// <summary>Whether a command is set (not none).</summary>
    function HasCommand: Boolean; virtual; abstract;
    /// <summary>Target control implementing the contract. nil if none.</summary>
    function FindTarget(ATarget: TObject): TControl;
  public
    /// <summary>True if a command is set and there is a target implementing the contract.</summary>
    function HandlesTarget(Target: TObject): Boolean; override;
  end;

  /// <summary>View actions: zoom in, zoom out, fit, expand all, collapse all, refresh. The target is
/// <c>IViewTarget</c>.</summary>
  TViewAction = class(TTargetAction)
  private
    FCommand: TViewCommand;
    procedure SetCommand(AValue: TViewCommand);
  protected
    function TargetIID: TGUID; override;
    function HasCommand: Boolean; override;
  public
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TViewCommand): string; static;
    /// <summary>Creates an action and connects it to a button or menu item.</summary>
    /// <param name="AClient">Side receiving the action.</param>
    /// <param name="AControl">Target. If nil, the focused control.</param>
    /// <param name="ACommand">Command.</param>
    class function Bind(AClient: TObject; AControl: TControl;
      ACommand: TViewCommand): TViewAction; static;
    { only changes the view }
    function FinishesEditFirst: Boolean; override;
  published
    /// <summary>View command. Choosing it fills caption and hint if they are empty or default.</summary>
    property Command: TViewCommand read FCommand write SetCommand default vwNone;
  end;

  /// <summary>Navigation actions: first, previous, next, last, back, forward, today. The target is
/// <c>INavigateTarget</c>.</summary>
  TNavigateAction = class(TTargetAction)
  private
    FCommand: TNavigateCommand;
    procedure SetCommand(AValue: TNavigateCommand);
  protected
    function TargetIID: TGUID; override;
    function HasCommand: Boolean; override;
  public
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TNavigateCommand): string; static;
    /// <summary>Creates an action and connects it to a button or menu item.</summary>
    /// <param name="AClient">Side receiving the action.</param>
    /// <param name="AControl">Target. If nil, the focused control.</param>
    /// <param name="ACommand">Command.</param>
    class function Bind(AClient: TObject; AControl: TControl;
      ACommand: TNavigateCommand): TNavigateAction; static;
  published
    /// <summary>Navigation command. Choosing it fills caption and hint if they are empty or default.</summary>
    property Command: TNavigateCommand read FCommand write SetCommand default nvNone;
  end;

  /// <summary>Find actions: find, find next, find previous, replace. The target is <c>IFindTarget</c>.</summary>
  TFindAction = class(TTargetAction)
  private
    FCommand: TFindCommand;
    procedure SetCommand(AValue: TFindCommand);
  protected
    function TargetIID: TGUID; override;
    function HasCommand: Boolean; override;
  public
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TFindCommand): string; static;
    /// <summary>Creates an action and connects it to a button or menu item.</summary>
    /// <param name="AClient">Side receiving the action.</param>
    /// <param name="AControl">Target. If nil, the focused control.</param>
    /// <param name="ACommand">Command.</param>
    class function Bind(AClient: TObject; AControl: TControl;
      ACommand: TFindCommand): TFindAction; static;
    { searches within the text being typed }
    function FinishesEditFirst: Boolean; override;
  published
    /// <summary>Find command. Choosing it fills caption and hint if they are empty or default.</summary>
    property Command: TFindCommand read FCommand write SetCommand default fdNone;
  end;

  /// <summary>Playback actions: play, pause, toggle, stop. The target is <c>IMediaTarget</c> (video, camera,
/// whiteboard record playback).</summary>
  TMediaAction = class(TTargetAction)
  private
    FCommand: TMediaCommand;
    FPlayer: TComponent;
    procedure SetCommand(AValue: TMediaCommand);
    procedure SetPlayer(AValue: TComponent);
    function  MediaTarget(ATarget: TObject; out AMedia: IMediaTarget): Boolean;
  protected
    function TargetIID: TGUID; override;
    function HasCommand: Boolean; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    function  HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TMediaCommand): string; static;
    /// <summary>Creates an action and connects it to a button or menu item.</summary>
    /// <param name="AClient">Side receiving the action.</param>
    /// <param name="AControl">Target. If nil, the focused control.</param>
    /// <param name="ACommand">Command.</param>
    class function Bind(AClient: TObject; AControl: TControl;
      ACommand: TMediaCommand): TMediaAction; static;
    /// <summary><see cref="Player"/>, or Control if none.</summary>
    function FixedTarget: TComponent; override;
    { playback does not depend on the cell value }
    function FinishesEditFirst: Boolean; override;
  published
    /// <summary>Playback command. Choosing it fills caption and hint if they are empty or default.</summary>
    property Command: TMediaCommand read FCommand write SetCommand default mdNone;
    /// <summary>A player without a screen (audio player etc.). If set, it takes precedence over Control and
/// focus.</summary>
    /// <remarks>Control accepts only controls, so a player that is a component is connected with this.</remarks>
    property Player: TComponent read FPlayer write SetPlayer;
  end;

  /// <summary>
  ///   Export actions: CSV, Excel, HTML, PNG, SVG, JSON, Markdown. The target is <c>IExportTarget</c>.
  /// </summary>
  /// <remarks>If <see cref="FileName"/> is empty, a save dialog asks.</remarks>
  TExportAction = class(TTargetAction)
  private
    FCommand: TExportFormat;
    FFileName: string;
    procedure SetCommand(AValue: TExportFormat);
  protected
    function TargetIID: TGUID; override;
    function HasCommand: Boolean; override;
  public
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the format.</summary>
    class function CommandCaption(ACommand: TExportFormat): string; static;
    /// <summary>Creates an action and connects it to a button or menu item.</summary>
    /// <param name="AClient">Side receiving the action.</param>
    /// <param name="AControl">Target. If nil, the focused control.</param>
    /// <param name="ACommand">Format.</param>
    class function Bind(AClient: TObject; AControl: TControl;
      ACommand: TExportFormat): TExportAction; static;
  published
    /// <summary>Format to export. Choosing it fills caption, hint and icon if they are empty or default.</summary>
    property Command: TExportFormat read FCommand write SetCommand default exNone;
    /// <summary>Path to write. If empty, a save dialog asks.</summary>
    property FileName: string read FFileName write FFileName;
  end;

  /// <summary>Content actions: clear, rotate, flip. The target is <c>IContentTarget</c>.</summary>
  TContentAction = class(TTargetAction)
  private
    FCommand: TContentCommand;
    FConfirmClear: Boolean;
    procedure SetCommand(AValue: TContentCommand);
  protected
    function TargetIID: TGUID; override;
    function HasCommand: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>Clear is done only to a fixed or focused control.</summary>
    function  NeedsChosenTarget: Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TContentCommand): string; static;
    /// <summary>Creates an action and connects it to a button or menu item.</summary>
    /// <param name="AClient">Side receiving the action.</param>
    /// <param name="AControl">Target. If nil, the focused control.</param>
    /// <param name="ACommand">Command.</param>
    class function Bind(AClient: TObject; AControl: TControl;
      ACommand: TContentCommand): TContentAction; static;
  published
    /// <summary>Content command. Choosing it fills caption, hint and icon if they are empty or default.</summary>
    property Command: TContentCommand read FCommand write SetCommand default ccNone;
    /// <summary>Asks before clearing (on by default). The default button is "No".</summary>
    property ConfirmClear: Boolean read FConfirmClear write FConfirmClear default True;
  end;

  /// <summary>Commands of print actions.</summary>
  TPrintCommand = (
    prNone,
    prPrint,
    prPreview,
    prExport
  );

  /// <summary>
  ///   Print, preview and export-to-file actions. The target is a control implementing <c>IPrintable</c> (grid, list,
  ///   tree, gantt, kanban, code editor …).
  /// </summary>
  /// <remarks>Print permission and institution stamps are settled by the print job, so they are not skipped when
  /// exporting with this action.</remarks>
  TPrintAction = class(TTargetAction)
  private
    FCommand: TPrintCommand;
    FTitle: string;
    procedure SetCommand(AValue: TPrintCommand);
    function  DocumentTitle(ATarget: TControl): string;
  protected
    function TargetIID: TGUID; override;
    function HasCommand: Boolean; override;
  public
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TPrintCommand): string; static;
    /// <summary>Creates an action and connects it to a button or menu item.</summary>
    /// <param name="AClient">Side receiving the action.</param>
    /// <param name="AControl">Target. If nil, the focused control.</param>
    /// <param name="ACommand">Command.</param>
    class function Bind(AClient: TObject; AControl: TControl;
      ACommand: TPrintCommand): TPrintAction; static;
  published
    /// <summary>Print command. Choosing it fills caption and hint if they are empty or default.</summary>
    property Command: TPrintCommand read FCommand write SetCommand default prNone;
    /// <summary>Document title. If empty, the caption of the form holding the target.</summary>
    property Title: string read FTitle write FTitle;
  end;

  { Grid actions go in Vcl.GridActions: putting them here would pull in all of Vcl.Grid just for using the basic
    actions. }

/// <summary>Connects an action to something with an <c>Action</c> property, such as a button, menu item or toolbar
/// item.</summary>
/// <remarks>Controls are handled directly; others (toolbar, menu items etc.) find the <c>Action</c> property with
/// RTTI.</remarks>
/// <param name="AClient">Side receiving the action.</param>
/// <param name="AAction">Action to connect.</param>
/// <exception cref="EArgumentException">If something without an <c>Action</c> property is given.</exception>
procedure LinkAction(AClient: TObject; AAction: TBasicAction);

/// <summary>Decides the owner of an action made in code: the owner (form) of the receiving side, else the target's
/// owner.</summary>
/// <remarks>Warning: nobody frees an ownerless action. So if neither exists, it raises an exception.</remarks>
/// <param name="AClient">Side receiving the action.</param>
/// <param name="ATarget">Target of the action (control, data source etc.). May be absent.</param>
/// <returns>Component to own the action.</returns>
/// <exception cref="EArgumentException">If no owner is found from either.</exception>
function ActionOwner(AClient: TObject; ATarget: TComponent): TComponent;

/// <summary>Whether to change caption and hint to the command's defaults: user-edited values are kept, and they are
/// changed only when empty or the previous command's default.</summary>
/// <param name="AAction">Action.</param>
/// <param name="AOldDefault">Default caption of the previous command.</param>
/// <param name="ANewDefault">Default caption of the new command.</param>
procedure ApplyDefaultCaption(AAction: TCustomAction; const AOldDefault, ANewDefault: string);

/// <summary>Whether to change the icon (<c>ImageName</c>, SVG registry name) to the command's default: changed only
/// when empty or the previous command's default.</summary>
/// <remarks>Platform toolbar and menu items draw the action's <c>ImageName</c> if they have no icon of their own.</remarks>
/// <param name="AAction">Action.</param>
/// <param name="AOldDefault">Default icon of the previous command.</param>
/// <param name="ANewDefault">Default icon of the new command.</param>
procedure ApplyDefaultIcon(AAction: TCustomAction; const AOldDefault, ANewDefault: string);


{ ---- SCStdCommands ---- }


type
  /// <summary>Helper registering standard edit commands.</summary>
  TStdCommands = class
  public
    /// <summary>Registers the standard edit commands with the manager.</summary>
    /// <remarks>
    ///   Warning: safe to call twice: already registered names (including the same name the app registered first) are
    ///   left as is.
    /// </remarks>
    /// <param name="AManager">Manager to register with. The global instance if <c>nil</c>.</param>
    class procedure Install(AManager: TCommandManager = nil); static;
  end;

const
  /// <summary>Names of standard edit commands: toolbars and menus write them in <c>CommandName</c>.</summary>
  CMD_EDIT_CUT       = 'edit.cut';
  CMD_EDIT_COPY      = 'edit.copy';
  CMD_EDIT_PASTE     = 'edit.paste';
  CMD_EDIT_DELETE    = 'edit.delete';
  CMD_EDIT_SELECTALL = 'edit.selectall';


implementation

{$REGION 'uses'}
uses
  System.Rtti,
  Vcl.Base.Forms,
  Vcl.WinForms,
  Vcl.ShortCuts,
  // TextToShortCut
  Vcl.Dialogs,
  Vcl.EditTarget,
  Vcl.Printers,
  Vcl.PrintPreview,
  Vcl.TaskDialog,
  System.Lang,
  Winapi.Windows,
  Vcl.Clipbrd;
{$ENDREGION}

{ ---- SCActions ---- }


type
  { GetOwner(protected)를 읽는 접근자 — 컬렉션 항목에서 그것을 품은 컴포넌트를 찾는다. }
  TPersistentAccess = class(TPersistent);

{$REGION 'LinkAction'}
procedure LinkAction(AClient: TObject; AAction: TBasicAction);
begin
  if AClient is TControl then
  begin
    TControl(AClient).Action := AAction;
    Exit;
  end;

  var LContext := TRttiContext.Create;
  var LProp := LContext.GetType(AClient.ClassType).GetProperty('Action');
  if not Assigned(LProp) or not LProp.IsWritable then
  begin
    raise EArgumentException.CreateFmt(SLangDef('action.link.noprop', '%s 에는 Action 속성이 없습니다'),
      [AClient.ClassName]);
  end;

  LProp.SetValue(AClient, TValue.From<TBasicAction>(AAction));
end;

function ComponentOf(AObject: TObject): TComponent;
begin
  Result := nil;
  var LObject := AObject;
  while Assigned(LObject) do
  begin
    if LObject is TComponent then
    begin
      Exit(TComponent(LObject));
    end;

    if not (LObject is TPersistent) then
    begin
      Exit;
    end;

    LObject := TPersistentAccess(LObject).GetOwner;
  end;
end;

function ActionOwner(AClient: TObject; ATarget: TComponent): TComponent;
begin
  Result := nil;

  var LClient := ComponentOf(AClient);
  if Assigned(LClient) then
  begin
    Result := LClient.Owner;
  end;

  if not Assigned(Result) and Assigned(ATarget) then
  begin
    Result := ATarget.Owner;
  end;

  if not Assigned(Result) then
  begin
    raise EArgumentException.Create(SLangDef('action.link.noowner', '액션을 소유할 폼을 찾지 못했습니다'));
  end;
end;

procedure ApplyDefaultCaption(AAction: TCustomAction; const AOldDefault, ANewDefault: string);
begin
  if csLoading in AAction.ComponentState then
  begin
    Exit;
  end;

  if (AAction.Caption = '') or (AAction.Caption = AOldDefault) or (AAction.Caption = AAction.Name) then
  begin
    AAction.Caption := ANewDefault;
  end;

  if (AAction.Hint = '') or (AAction.Hint = AOldDefault) then
  begin
    AAction.Hint := ANewDefault;
  end;
end;

procedure ApplyDefaultIcon(AAction: TCustomAction; const AOldDefault, ANewDefault: string);
begin
  if csLoading in AAction.ComponentState then
  begin
    Exit;
  end;

  { 주의: 액션 목록에 VCL 이미지 목록이 걸려 있으면 손대지 않는다 — ImageName 을 쓰면 VCL 이 그 목록에서 같은 이름을
    찾아 ImageIndex 를 다시 정하므로, 사용자가 고른 그림이 -1 로 지워진다. }
  if (AAction.ActionList is TCustomActionList) and Assigned(TCustomActionList(AAction.ActionList).Images) then
  begin
    Exit;
  end;

  if (AAction.ImageName = '') or (AAction.ImageName = AOldDefault) then
  begin
    AAction.ImageName := ANewDefault;
  end;
end;
{$ENDREGION}

{$REGION 'TControlAction'}

procedure TControlAction.SetControl(AValue: TControl);
begin
  if FControl = AValue then
  begin
    Exit;
  end;

  { 지정한 컨트롤이 먼저 파괴되면 Notification 이 참조를 끊는다(dangling 방지). }
  if Assigned(FControl) then
  begin
    FControl.RemoveFreeNotification(Self);
  end;

  FControl := AValue;

  if Assigned(FControl) then
  begin
    FControl.FreeNotification(Self);
  end;
end;

procedure TControlAction.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FControl) then
  begin
    FControl := nil;
  end;
end;

function TControlAction.ResolveTarget(ATarget: TObject): TControl;
begin
  Result := nil;

  { 고정 대상이 있으면 포커스와 무관하게 그것만 쓴다. 받을 수 없는 종류면 대상이 없는 것이다 — 고른 적 없는 컨트롤에
    실행하지 않는다. }
  if Assigned(FControl) then
  begin
    Exit(if FControl is TargetClass then FControl else nil);
  end;

  if (ATarget is TargetClass) then
  begin
    Result := TControl(ATarget);
  end;
end;

function TControlAction.HandlesTarget(Target: TObject): Boolean;
begin
  { 고정 대상이 있으면 후보와 무관하게 그것으로 정한다 — 그래야 포커스가 다른 곳에 있어도
    툴바 버튼이 살아 있다. }
  if Assigned(FControl) then
  begin
    Exit(FControl is TargetClass);
  end;

  Result := (Target is TargetClass) and TControl(Target).Visible;
end;

function TControlAction.FixedTarget: TComponent;
begin
  Result := FControl;
end;

procedure TControlAction.UpdateTarget(Target: TObject);
begin
  { 대상이 없으면 스스로 흐려진다 — 사용자가 OnUpdate 를 쓸 필요가 없다. }
  Enabled := Assigned(ResolveTarget(Target));
end;

{$ENDREGION}

{$REGION 'TProgramAction'}

function TProgramAction.HasCommand: Boolean;
begin
  Result := True;
end;

function TProgramAction.CanRun: Boolean;
begin
  Result := True;
end;

function TProgramAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := HasCommand and Assigned(Target) and (Target = Vcl.Base.Forms.Application);
end;

procedure TProgramAction.UpdateTarget(Target: TObject);
begin
  Enabled := CanRun;
end;

procedure TProgramAction.ExecuteTarget(Target: TObject);
begin
  if Assigned(FBeforeExecute) then
    FBeforeExecute(Self);
  if not CanRun then
    Exit;
  if Run then
  begin
    if Assigned(FOnAccept) then
      FOnAccept(Self);
  end
  else if Assigned(FOnCancel) then
    FOnCancel(Self);
end;

{$ENDREGION}

{$REGION '명령별 기본 아이콘'}
function EditIcon(ACommand: TEditCommand): string;
begin
  case ACommand of
    ecCut:
      Result := 'edit-cut';
    ecCopy:
      Result := 'edit-copy';
    ecPaste:
      Result := 'edit-paste';
    ecDelete:
      Result := 'trash';
    ecSelectAll:
      Result := 'select-all';
    ecUndo:
      Result := 'edit-undo';
    ecRedo:
      Result := 'edit-redo';
  else
    Result := '';
  end;
end;

function ViewIcon(ACommand: TViewCommand): string;
begin
  case ACommand of
    vwZoomIn:
      Result := 'zoom-in';
    vwZoomOut:
      Result := 'zoom-out';
    vwZoomReset:
      Result := 'zoom-actual';
    vwExpandAll:
      Result := 'expand';
    vwCollapseAll:
      Result := 'collapse';
    vwRefresh:
      Result := 'refresh';
  else
    Result := '';
  end;
end;

function NavigateIcon(ACommand: TNavigateCommand): string;
begin
  case ACommand of
    nvFirst:
      Result := 'first';
    nvPrior:
      Result := 'prev';
    nvNext:
      Result := 'next';
    nvLast:
      Result := 'last';
    nvBack:
      Result := 'chevron-left';
    nvForward:
      Result := 'chevron-right';
    nvToday:
      Result := 'home';
  else
    Result := '';
  end;
end;

function FindIcon(ACommand: TFindCommand): string;
begin
  case ACommand of
    fdFind:
      Result := 'search';
    fdFindNext:
      Result := 'search';
    fdFindPrev:
      Result := 'search';
    fdReplace:
      Result := 'replace';
    fdFindFirst:
      Result := 'search';
  else
    Result := '';
  end;
end;

function PrintIcon(ACommand: TPrintCommand): string;
begin
  case ACommand of
    prPrint:
      Result := 'printer';
    prPreview:
      Result := 'report';
    prExport:
      Result := 'export';
  else
    Result := '';
  end;
end;

function MediaIcon(ACommand: TMediaCommand): string;
begin
  case ACommand of
    mdPlay:
      Result := 'play';
    mdPause:
      Result := 'pause';
    mdPlayPause:
      Result := 'play';
    mdStop:
      Result := 'stop';
  else
    Result := '';
  end;
end;

{$ENDREGION}

{$REGION 'TEditAction'}

function EditCaption(ACommand: TEditCommand): string;
begin
  case ACommand of
    ecCut: Result := SLangDef('action.edit.cut', '잘라내기');
    ecCopy: Result := SLangDef('action.edit.copy', '복사');
    ecPaste: Result := SLangDef('action.edit.paste', '붙여넣기');
    ecDelete: Result := SLangDef('action.edit.delete', '삭제');
    ecSelectAll: Result := SLangDef('action.edit.selectall', '모두 선택');
    ecUndo: Result := SLangDef('action.edit.undo', '실행 취소');
    ecRedo: Result := SLangDef('action.edit.redo', '다시 실행');
  else
    Result := '';
  end;
end;

function TEditAction.FinishesEditFirst: Boolean;
begin
  Result := False;
end;

function TEditAction.NeedsChosenTarget: Boolean;
begin
  Result := FCommand in [ecCut, ecPaste, ecDelete];
end;

function TEditAction.TargetClass: TControlClass;
begin
  Result := TWinControl;
end;

procedure TEditAction.SetCommand(AValue: TEditCommand);
begin
  if FCommand = AValue then
  begin
    Exit;
  end;

  var LOld := EditCaption(FCommand);
  var LOldIcon := EditIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, LOld, EditCaption(FCommand));
  ApplyDefaultIcon(Self, LOldIcon, EditIcon(FCommand));
end;

function TEditAction.EditControl(ATarget: TObject): TControl;
begin
  { 고정 대상이 있으면 포커스와 무관하게 그것만 본다. }
  if Assigned(Control) then
  begin
    if Control is TWinControl then
    begin
      Exit(FindEditControl(TWinControl(Control)));
    end;

    Exit(nil);
  end;

  if ATarget is TWinControl then
  begin
    Exit(FindEditControl(TWinControl(ATarget)));
  end;

  Result := nil;
end;

function TEditAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := (FCommand <> ecNone) and Assigned(EditControl(Target));
end;

procedure TEditAction.UpdateTarget(Target: TObject);
begin
  var LControl := EditControl(Target);
  var LEdit: IEditTarget;
  if not Supports(LControl, IEditTarget, LEdit) then
  begin
    Enabled := False;
    Exit;
  end;

  var LUndo: IUndoTarget;
  case FCommand of
    ecCut: Enabled := LEdit.CanCut;
    ecCopy: Enabled := LEdit.CanCopy;
    ecPaste: Enabled := LEdit.CanPaste;
    ecDelete: Enabled := LEdit.CanDelete;
    ecSelectAll: Enabled := LEdit.CanSelectAll;
    ecUndo: Enabled := Supports(LControl, IUndoTarget, LUndo) and LUndo.CanUndo;
    ecRedo: Enabled := Supports(LControl, IUndoTarget, LUndo) and LUndo.CanRedo;
  else
    Enabled := False;
  end;
end;

procedure TEditAction.ExecuteTarget(Target: TObject);
begin
  var LControl := EditControl(Target);
  var LEdit: IEditTarget;
  if not Supports(LControl, IEditTarget, LEdit) then
  begin
    Exit;
  end;

  var LUndo: IUndoTarget;
  case FCommand of
    ecCut: LEdit.EditCut;
    ecCopy: LEdit.EditCopy;
    ecPaste: LEdit.EditPaste;
    ecDelete: LEdit.EditDelete;
    ecSelectAll: LEdit.EditSelectAll;
    ecUndo:
      if Supports(LControl, IUndoTarget, LUndo) then
      begin
        LUndo.EditUndo;
      end;
    ecRedo:
      if Supports(LControl, IUndoTarget, LUndo) then
      begin
        LUndo.EditRedo;
      end;
  end;
end;

class function TEditAction.Bind(AClient: TObject; ACommand: TEditCommand;
  AControl: TControl): TEditAction;
begin
  Result := TEditAction.Create(ActionOwner(AClient, AControl));
  Result.Control := AControl;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{$ENDREGION}

{$REGION 'TTargetAction'}

function TTargetAction.TargetClass: TControlClass;
begin
  Result := TControl;
end;

function TTargetAction.FindTarget(ATarget: TObject): TControl;
begin
  { 고정 대상이 있으면 포커스와 무관하게 그것(과 그 부모)만 본다. }
  if Assigned(Control) then
  begin
    Exit(FindActionTarget(Control, TargetIID));
  end;

  Result := nil;
  if ATarget is TControl then
  begin
    Result := FindActionTarget(TControl(ATarget), TargetIID);
  end;
end;

function TTargetAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := HasCommand and Assigned(FindTarget(Target));
end;

{$ENDREGION}

{$REGION 'TViewAction'}

function TViewAction.FinishesEditFirst: Boolean;
begin
  Result := False;
end;

class function TViewAction.CommandCaption(ACommand: TViewCommand): string;
begin
  case ACommand of
    vwZoomIn: Result := SLangDef('action.view.zoomin', '확대');
    vwZoomOut: Result := SLangDef('action.view.zoomout', '축소');
    vwZoomReset: Result := SLangDef('action.view.zoomreset', '원래 크기');
    vwZoomFit: Result := SLangDef('action.view.zoomfit', '창에 맞춤');
    vwExpandAll: Result := SLangDef('action.view.expandall', '모두 펼치기');
    vwCollapseAll: Result := SLangDef('action.view.collapseall', '모두 접기');
    vwRefresh: Result := SLangDef('action.view.refresh', '새로 고침');
  else
    Result := '';
  end;
end;

function TViewAction.TargetIID: TGUID;
begin
  Result := IViewTarget;
end;

function TViewAction.HasCommand: Boolean;
begin
  Result := FCommand <> vwNone;
end;

procedure TViewAction.SetCommand(AValue: TViewCommand);
begin
  if FCommand = AValue then
  begin
    Exit;
  end;

  var LOld := CommandCaption(FCommand);
  var LOldIcon := ViewIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, LOld, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, LOldIcon, ViewIcon(FCommand));
end;

procedure TViewAction.UpdateTarget(Target: TObject);
begin
  var LTarget: IViewTarget;
  Enabled := Supports(FindTarget(Target), IViewTarget, LTarget) and LTarget.CanView(FCommand);
end;

procedure TViewAction.ExecuteTarget(Target: TObject);
begin
  var LTarget: IViewTarget;
  if Supports(FindTarget(Target), IViewTarget, LTarget) and LTarget.CanView(FCommand) then
  begin
    LTarget.ExecuteView(FCommand);
  end;
end;

class function TViewAction.Bind(AClient: TObject; AControl: TControl;
  ACommand: TViewCommand): TViewAction;
begin
  Result := TViewAction.Create(ActionOwner(AClient, AControl));
  Result.Control := AControl;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{$ENDREGION}

{$REGION 'TNavigateAction'}

class function TNavigateAction.CommandCaption(ACommand: TNavigateCommand): string;
begin
  case ACommand of
    nvFirst: Result := SLangDef('action.nav.first', '처음');
    nvPrior: Result := SLangDef('action.nav.prior', '이전');
    nvNext: Result := SLangDef('action.nav.next', '다음');
    nvLast: Result := SLangDef('action.nav.last', '마지막');
    nvBack: Result := SLangDef('action.nav.back', '뒤로');
    nvForward: Result := SLangDef('action.nav.forward', '앞으로');
    nvToday: Result := SLangDef('action.nav.today', '오늘');
  else
    Result := '';
  end;
end;

function TNavigateAction.TargetIID: TGUID;
begin
  Result := INavigateTarget;
end;

function TNavigateAction.HasCommand: Boolean;
begin
  Result := FCommand <> nvNone;
end;

procedure TNavigateAction.SetCommand(AValue: TNavigateCommand);
begin
  if FCommand = AValue then
  begin
    Exit;
  end;

  var LOld := CommandCaption(FCommand);
  var LOldIcon := NavigateIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, LOld, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, LOldIcon, NavigateIcon(FCommand));
end;

procedure TNavigateAction.UpdateTarget(Target: TObject);
begin
  var LTarget: INavigateTarget;
  Enabled := Supports(FindTarget(Target), INavigateTarget, LTarget) and LTarget.CanNavigate(FCommand);
end;

procedure TNavigateAction.ExecuteTarget(Target: TObject);
begin
  var LTarget: INavigateTarget;
  if Supports(FindTarget(Target), INavigateTarget, LTarget) and LTarget.CanNavigate(FCommand) then
  begin
    LTarget.ExecuteNavigate(FCommand);
  end;
end;

class function TNavigateAction.Bind(AClient: TObject; AControl: TControl;
  ACommand: TNavigateCommand): TNavigateAction;
begin
  Result := TNavigateAction.Create(ActionOwner(AClient, AControl));
  Result.Control := AControl;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{$ENDREGION}

{$REGION 'TFindAction'}

function TFindAction.FinishesEditFirst: Boolean;
begin
  Result := False;
end;

class function TFindAction.CommandCaption(ACommand: TFindCommand): string;
begin
  case ACommand of
    fdFind: Result := SLangDef('action.find.find', '찾기');
    fdFindNext: Result := SLangDef('action.find.next', '다음 찾기');
    fdFindPrev: Result := SLangDef('action.find.prev', '이전 찾기');
    fdReplace: Result := SLangDef('action.find.replace', '바꾸기');
    fdFindFirst: Result := SLangDef('action.find.first', '처음부터 찾기');
  else
    Result := '';
  end;
end;

function TFindAction.TargetIID: TGUID;
begin
  Result := IFindTarget;
end;

function TFindAction.HasCommand: Boolean;
begin
  Result := FCommand <> fdNone;
end;

procedure TFindAction.SetCommand(AValue: TFindCommand);
begin
  if FCommand = AValue then
  begin
    Exit;
  end;

  var LOld := CommandCaption(FCommand);
  var LOldIcon := FindIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, LOld, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, LOldIcon, FindIcon(FCommand));
end;

procedure TFindAction.UpdateTarget(Target: TObject);
begin
  var LTarget: IFindTarget;
  Enabled := Supports(FindTarget(Target), IFindTarget, LTarget) and LTarget.CanFind(FCommand);
end;

procedure TFindAction.ExecuteTarget(Target: TObject);
begin
  var LTarget: IFindTarget;
  if Supports(FindTarget(Target), IFindTarget, LTarget) and LTarget.CanFind(FCommand) then
  begin
    LTarget.ExecuteFind(FCommand);
  end;
end;

class function TFindAction.Bind(AClient: TObject; AControl: TControl;
  ACommand: TFindCommand): TFindAction;
begin
  Result := TFindAction.Create(ActionOwner(AClient, AControl));
  Result.Control := AControl;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{$ENDREGION}

{$REGION 'TMediaAction'}

function TMediaAction.FinishesEditFirst: Boolean;
begin
  Result := False;
end;

class function TMediaAction.CommandCaption(ACommand: TMediaCommand): string;
begin
  case ACommand of
    mdPlay: Result := SLangDef('action.media.play', '재생');
    mdPause: Result := SLangDef('action.media.pause', '일시 정지');
    mdPlayPause: Result := SLangDef('action.media.playpause', '재생/일시 정지');
    mdStop: Result := SLangDef('action.media.stop', '정지');
  else
    Result := '';
  end;
end;

function TMediaAction.TargetIID: TGUID;
begin
  Result := IMediaTarget;
end;

function TMediaAction.HasCommand: Boolean;
begin
  Result := FCommand <> mdNone;
end;

procedure TMediaAction.SetCommand(AValue: TMediaCommand);
begin
  if FCommand = AValue then
  begin
    Exit;
  end;

  var LOld := CommandCaption(FCommand);
  var LOldIcon := MediaIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, LOld, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, LOldIcon, MediaIcon(FCommand));
end;

procedure TMediaAction.SetPlayer(AValue: TComponent);
begin
  if FPlayer = AValue then
  begin
    Exit;
  end;

  if Assigned(FPlayer) then
  begin
    FPlayer.RemoveFreeNotification(Self);
  end;

  FPlayer := AValue;

  if Assigned(FPlayer) then
  begin
    FPlayer.FreeNotification(Self);
  end;
end;

procedure TMediaAction.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FPlayer) then
  begin
    FPlayer := nil;
  end;
end;

function TMediaAction.MediaTarget(ATarget: TObject; out AMedia: IMediaTarget): Boolean;
begin
  if Assigned(FPlayer) then
  begin
    Exit(Supports(FPlayer, IMediaTarget, AMedia));
  end;

  Result := Supports(FindTarget(ATarget), IMediaTarget, AMedia);
end;

function TMediaAction.FixedTarget: TComponent;
begin
  Result := if Assigned(FPlayer) then FPlayer else inherited FixedTarget;
end;

function TMediaAction.HandlesTarget(Target: TObject): Boolean;
begin
  var LTarget: IMediaTarget;
  Result := HasCommand and MediaTarget(Target, LTarget);
end;

procedure TMediaAction.UpdateTarget(Target: TObject);
begin
  var LTarget: IMediaTarget;
  Enabled := MediaTarget(Target, LTarget) and LTarget.CanMedia(FCommand);
end;

procedure TMediaAction.ExecuteTarget(Target: TObject);
begin
  var LTarget: IMediaTarget;
  if MediaTarget(Target, LTarget) and LTarget.CanMedia(FCommand) then
  begin
    LTarget.ExecuteMedia(FCommand);
  end;
end;

class function TMediaAction.Bind(AClient: TObject; AControl: TControl;
  ACommand: TMediaCommand): TMediaAction;
begin
  Result := TMediaAction.Create(ActionOwner(AClient, AControl));
  Result.Control := AControl;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{$ENDREGION}

{$REGION 'TExportAction'}

function ExportIcon(ACommand: TExportFormat): string;
begin
  case ACommand of
    exXlsx:
      Result := 'file-xlsx';
    exHtml:
      Result := 'globe';
    exNone:
      Result := '';
  else
    Result := 'export';
  end;
end;

{ 저장 대화상자의 필터와 기본 확장자. }
procedure ExportDialogInfo(ACommand: TExportFormat; out AFilter, AExt: string);
begin
  case ACommand of
    exCsv:
      begin
        AFilter := SLangDef('action.export.filter.csv', 'CSV 파일 (*.csv)|*.csv');
        AExt := 'csv';
      end;
    exXlsx:
      begin
        AFilter := SLangDef('action.export.filter.xlsx', 'Excel 통합 문서 (*.xlsx)|*.xlsx');
        AExt := 'xlsx';
      end;
    exHtml:
      begin
        AFilter := SLangDef('action.export.filter.html', 'HTML 문서 (*.html)|*.html');
        AExt := 'html';
      end;
    exPng:
      begin
        AFilter := SLangDef('action.export.filter.png', 'PNG 이미지 (*.png)|*.png');
        AExt := 'png';
      end;
    exSvg:
      begin
        AFilter := SLangDef('action.export.filter.svg', 'SVG 이미지 (*.svg)|*.svg');
        AExt := 'svg';
      end;
    exJson:
      begin
        AFilter := SLangDef('action.export.filter.json', 'JSON 파일 (*.json)|*.json');
        AExt := 'json';
      end;
    exMarkdown:
      begin
        AFilter := SLangDef('action.export.filter.md', '마크다운 (*.md)|*.md');
        AExt := 'md';
      end;
  else
    AFilter := '';
    AExt := '';
  end;
end;

class function TExportAction.CommandCaption(ACommand: TExportFormat): string;
begin
  case ACommand of
    exCsv: Result := SLangDef('action.export.csv', 'CSV로 내보내기');
    exXlsx: Result := SLangDef('action.export.xlsx', 'Excel로 내보내기');
    exHtml: Result := SLangDef('action.export.html', 'HTML로 내보내기');
    exPng: Result := SLangDef('action.export.png', 'PNG로 내보내기');
    exSvg: Result := SLangDef('action.export.svg', 'SVG로 내보내기');
    exJson: Result := SLangDef('action.export.json', 'JSON으로 내보내기');
    exMarkdown: Result := SLangDef('action.export.markdown', '마크다운으로 내보내기');
  else
    Result := '';
  end;
end;

function TExportAction.TargetIID: TGUID;
begin
  Result := IExportTarget;
end;

function TExportAction.HasCommand: Boolean;
begin
  Result := FCommand <> exNone;
end;

procedure TExportAction.SetCommand(AValue: TExportFormat);
begin
  if FCommand = AValue then
  begin
    Exit;
  end;

  var LOld := CommandCaption(FCommand);
  var LOldIcon := ExportIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, LOld, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, LOldIcon, ExportIcon(FCommand));
end;

procedure TExportAction.UpdateTarget(Target: TObject);
begin
  var LTarget: IExportTarget;
  Enabled := Supports(FindTarget(Target), IExportTarget, LTarget) and LTarget.CanExport(FCommand);
end;

procedure TExportAction.ExecuteTarget(Target: TObject);
begin
  var LTarget: IExportTarget;
  if not Supports(FindTarget(Target), IExportTarget, LTarget) or not LTarget.CanExport(FCommand) then
  begin
    Exit;
  end;

  var LFileName := FFileName;
  if LFileName = '' then
  begin
    var LFilter, LExt: string;
    ExportDialogInfo(FCommand, LFilter, LExt);

    var LDlg := TSaveDialog.Create(nil);
    try
      LDlg.Filter := LFilter;
      LDlg.DefaultExt := LExt;
      LDlg.Options := LDlg.Options + [ofOverwritePrompt, ofPathMustExist];
      if not LDlg.Execute then
      begin
        Exit;
      end;

      LFileName := LDlg.FileName;
    finally
      LDlg.Free;
    end;
  end;

  LTarget.ExportFile(FCommand, LFileName);
end;

class function TExportAction.Bind(AClient: TObject; AControl: TControl;
  ACommand: TExportFormat): TExportAction;
begin
  Result := TExportAction.Create(ActionOwner(AClient, AControl));
  Result.Control := AControl;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{$ENDREGION}

{$REGION 'TContentAction'}

function ContentIcon(ACommand: TContentCommand): string;
begin
  case ACommand of
    ccClear:
      Result := 'eraser';
    ccRotateLeft:
      Result := 'rotate-left';
    ccFlipVertical:
      Result := 'flip-vertical';
  else
    Result := '';
  end;
end;

class function TContentAction.CommandCaption(ACommand: TContentCommand): string;
begin
  case ACommand of
    ccClear: Result := SLangDef('action.content.clear', '지우기');
    ccRotateLeft: Result := SLangDef('action.content.rotateleft', '왼쪽으로 회전');
    ccRotateRight: Result := SLangDef('action.content.rotateright', '오른쪽으로 회전');
    ccFlipHorizontal: Result := SLangDef('action.content.fliph', '좌우 뒤집기');
    ccFlipVertical: Result := SLangDef('action.content.flipv', '상하 뒤집기');
  else
    Result := '';
  end;
end;

constructor TContentAction.Create(AOwner: TComponent);
begin
  inherited;

  FConfirmClear := True;
end;

function TContentAction.NeedsChosenTarget: Boolean;
begin
  Result := FCommand = ccClear;
end;

function TContentAction.TargetIID: TGUID;
begin
  Result := IContentTarget;
end;

function TContentAction.HasCommand: Boolean;
begin
  Result := FCommand <> ccNone;
end;

procedure TContentAction.SetCommand(AValue: TContentCommand);
begin
  if FCommand = AValue then
  begin
    Exit;
  end;

  var LOld := CommandCaption(FCommand);
  var LOldIcon := ContentIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, LOld, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, LOldIcon, ContentIcon(FCommand));
end;

procedure TContentAction.UpdateTarget(Target: TObject);
begin
  var LTarget: IContentTarget;
  Enabled := Supports(FindTarget(Target), IContentTarget, LTarget) and LTarget.CanContent(FCommand);
end;

procedure TContentAction.ExecuteTarget(Target: TObject);
begin
  var LTarget: IContentTarget;
  if not Supports(FindTarget(Target), IContentTarget, LTarget) or not LTarget.CanContent(FCommand) then
  begin
    Exit;
  end;

  { 주의: 지우기는 되돌릴 수 없는 컨트롤이 많다 — 기본 단추가 「아니오」인 위험 확인으로 묻는다. }
  if (FCommand = ccClear) and FConfirmClear and
     not ConfirmDanger(SLangDef('action.content.clear.confirm', '모두 지울까요?')) then
  begin
    Exit;
  end;

  LTarget.ExecuteContent(FCommand);
end;

class function TContentAction.Bind(AClient: TObject; AControl: TControl;
  ACommand: TContentCommand): TContentAction;
begin
  Result := TContentAction.Create(ActionOwner(AClient, AControl));
  Result.Control := AControl;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{$ENDREGION}

{$REGION 'TPrintAction'}

class function TPrintAction.CommandCaption(ACommand: TPrintCommand): string;
begin
  case ACommand of
    prPrint: Result := SLangDef('action.print.print', '인쇄');
    prPreview: Result := SLangDef('action.print.preview', '인쇄 미리보기');
    prExport: Result := SLangDef('action.print.export', '파일로 내보내기');
  else
    Result := '';
  end;
end;

function TPrintAction.TargetIID: TGUID;
begin
  Result := IPrintable;
end;

function TPrintAction.HasCommand: Boolean;
begin
  Result := FCommand <> prNone;
end;

procedure TPrintAction.SetCommand(AValue: TPrintCommand);
begin
  if FCommand = AValue then
  begin
    Exit;
  end;

  var LOld := CommandCaption(FCommand);
  var LOldIcon := PrintIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, LOld, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, LOldIcon, PrintIcon(FCommand));
end;

function TPrintAction.DocumentTitle(ATarget: TControl): string;
begin
  Result := FTitle;
  if Result <> '' then
  begin
    Exit;
  end;

  var LForm := GetParentForm(ATarget);
  if Assigned(LForm) then
  begin
    Result := LForm.Caption;
  end;
end;

procedure TPrintAction.UpdateTarget(Target: TObject);
begin
  Enabled := HasCommand and Assigned(FindTarget(Target));
end;

procedure TPrintAction.ExecuteTarget(Target: TObject);
begin
  var LControl := FindTarget(Target);
  var LDoc: IPrintable;
  if not Supports(LControl, IPrintable, LDoc) then
  begin
    Exit;
  end;

  var LOptions := TPrintOptions.Default;
  LOptions.Title := DocumentTitle(LControl);

  case FCommand of
    prPrint: TPrintJob.Print(LDoc, LOptions);
    prPreview: TPrintPreviewForm.Execute(LDoc, LOptions);
    prExport: ExportPrintable(LDoc, LOptions, Owner);
  end;
end;

class function TPrintAction.Bind(AClient: TObject; AControl: TControl;
  ACommand: TPrintCommand): TPrintAction;
begin
  Result := TPrintAction.Create(ActionOwner(AClient, AControl));
  Result.Control := AControl;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{$ENDREGION}

{$REGION 'TScrollAction'}

function TScrollAction.FinishesEditFirst: Boolean;
begin
  Result := False;
end;

function TScrollAction.TargetClass: TControlClass;
begin
  Result := TScrollControl;
end;

function TScrollAction.ScrollTarget(ATarget: TObject): TScrollControl;
begin
  Result := TScrollControl(ResolveTarget(ATarget));
end;

constructor TScrollHomeAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SLangDef('action.scroll.home', '맨 처음으로');
  Hint := SLangDef('action.scroll.home.hint', '목록의 맨 처음으로 이동합니다');
end;

procedure TScrollHomeAction.ExecuteTarget(Target: TObject);
begin
  var LCtl := ScrollTarget(Target);
  if not Assigned(LCtl) then
  begin
    Exit;
  end;

  LCtl.ScrollToHome;
end;

constructor TScrollEndAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SLangDef('action.scroll.end', '맨 끝으로');
  Hint := SLangDef('action.scroll.end.hint', '목록의 맨 끝으로 이동합니다');
end;

procedure TScrollEndAction.ExecuteTarget(Target: TObject);
begin
  var LCtl := ScrollTarget(Target);
  if not Assigned(LCtl) then
  begin
    Exit;
  end;

  LCtl.ScrollToEnd;
end;

constructor TScrollPageUpAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SLangDef('action.scroll.pageup', '이전 화면');
  Hint := SLangDef('action.scroll.pageup.hint', '한 화면 위로 이동합니다');
end;

type
  { ScrollViewportRect(protected)를 읽는 접근자. }
  TScrollViewportAccess = class(TScrollControl);

{ 한 화면 넘김 양 — 내용이 보이는 높이. 주의: Height 가 아니다 — 테두리·머리글·가로 스크롤바가 들어 있어, 머리글이 있는
  그리드에서 그만큼의 행을 한 번도 보지 못하고 지나갔다. }
function PageStep(ACtl: TScrollControl): Integer;
begin
  Result := TScrollViewportAccess(ACtl).ScrollViewportRect.Height;
  if Result <= 0 then
  begin
    Result := ACtl.ClientHeight;
  end;
end;

procedure TScrollPageUpAction.ExecuteTarget(Target: TObject);
begin
  var LCtl := ScrollTarget(Target);
  if not Assigned(LCtl) then
  begin
    Exit;
  end;

  LCtl.ScrollToPos(LCtl.ScrollTop - PageStep(LCtl));
end;

constructor TScrollPageDownAction.Create(AOwner: TComponent);
begin
  inherited;
  Caption := SLangDef('action.scroll.pagedown', '다음 화면');
  Hint := SLangDef('action.scroll.pagedown.hint', '한 화면 아래로 이동합니다');
end;

procedure TScrollPageDownAction.ExecuteTarget(Target: TObject);
begin
  var LCtl := ScrollTarget(Target);
  if not Assigned(LCtl) then
  begin
    Exit;
  end;

  LCtl.ScrollToPos(LCtl.ScrollTop + PageStep(LCtl));
end;

{$ENDREGION}


{ ---- SCStdCommands ---- }


resourcestring
  SStdCut       = '잘라내기';
  SStdCopy      = '복사';
  SStdPaste     = '붙여넣기';
  SStdDelete    = '삭제';
  SStdSelectAll = '모두 선택';
  SStdCategory  = '편집';

  SStdNoTarget  = '편집할 수 있는 곳에 커서를 두세요';
  SStdNoSel     = '먼저 텍스트를 선택하세요';
  SStdReadOnly  = '읽기 전용입니다';
  SStdNoClip    = '클립보드가 비어 있습니다';
  SStdEmpty     = '선택할 내용이 없습니다';

{$REGION 'TStdCommands'}

class procedure TStdCommands.Install(AManager: TCommandManager);
begin
  var LMgr := AManager;
  if not Assigned(LMgr) then
  begin
    LMgr := TCommandManager.Instance;
  end;

  if not Assigned(LMgr) then
  begin
    Exit;
  end;

  { 각 명령은 실행 시점에 대상을 다시 찾는다 — 포커스가 옮겨 다니기 때문이다.
    주의: 이미 있는 이름은 건드리지 않는다 — 매니저는 중복 Add 에 있던 명령을 돌려주는데, 그것의 캡션·술어·힌트를 덮으면
    앱이 제 실행기로 등록해 둔 edit.copy 가 표준 술어에 묶여, 편집 대상에 포커스가 없을 때마다 꺼졌다. }

  if LMgr.Get(CMD_EDIT_CUT) = nil then
  begin
    var LCut := LMgr.Add(CMD_EDIT_CUT, '', 'cut',
      procedure
      begin
        var LTarget := FindEditTarget;
        if Assigned(LTarget) and LTarget.CanCut then
        begin
          LTarget.EditCut;
        end;
      end, False);
    LCut.Caption := SRes(@SStdCut);
    LCut.Category := SRes(@SStdCategory);
    LCut.FinishesEdit := False;
    LCut.EnabledPredicate :=
      function: Boolean
      begin
        var LTarget := FindEditTarget;
        Result := Assigned(LTarget) and LTarget.CanCut;
      end;
    LCut.OnUpdate :=
      procedure(ACommand: TCommand)
      begin
        var LTarget := FindEditTarget;
        if not Assigned(LTarget) then
        begin
          ACommand.DisabledHint := SRes(@SStdNoTarget);
        end
        else
        if not LTarget.CanCopy then
        begin
          ACommand.DisabledHint := SRes(@SStdNoSel);
        end
        else
        begin
          ACommand.DisabledHint := SRes(@SStdReadOnly);
        end;
      end;
  end;

  if LMgr.Get(CMD_EDIT_COPY) = nil then
  begin
    var LCopy := LMgr.Add(CMD_EDIT_COPY, '', 'copy',
      procedure
      begin
        var LTarget := FindEditTarget;
        if Assigned(LTarget) and LTarget.CanCopy then
        begin
          LTarget.EditCopy;
        end;
      end, False);
    LCopy.Caption := SRes(@SStdCopy);
    LCopy.Category := SRes(@SStdCategory);
    LCopy.FinishesEdit := False;
    LCopy.EnabledPredicate :=
      function: Boolean
      begin
        var LTarget := FindEditTarget;
        Result := Assigned(LTarget) and LTarget.CanCopy;
      end;
    LCopy.OnUpdate :=
      procedure(ACommand: TCommand)
      begin
        var LTarget := FindEditTarget;
        if Assigned(LTarget) then
        begin
          ACommand.DisabledHint := SRes(@SStdNoSel);
        end
        else
        begin
          ACommand.DisabledHint := SRes(@SStdNoTarget);
        end;
      end;
  end;

  if LMgr.Get(CMD_EDIT_PASTE) = nil then
  begin
    var LPaste := LMgr.Add(CMD_EDIT_PASTE, '', 'edit-paste',
      procedure
      begin
        var LTarget := FindEditTarget;
        if Assigned(LTarget) and LTarget.CanPaste then
        begin
          LTarget.EditPaste;
        end;
      end, False);
    LPaste.Caption := SRes(@SStdPaste);
    LPaste.Category := SRes(@SStdCategory);
    LPaste.FinishesEdit := False;
    LPaste.EnabledPredicate :=
      function: Boolean
      begin
        var LTarget := FindEditTarget;
        Result := Assigned(LTarget) and LTarget.CanPaste;
      end;
    LPaste.OnUpdate :=
      procedure(ACommand: TCommand)
      begin
        var LTarget := FindEditTarget;
        if Assigned(LTarget) and not Clipboard.HasFormat(CF_UNICODETEXT) then
        begin
          ACommand.DisabledHint := SRes(@SStdNoClip);
        end
        else
        { 클립보드에 글이 있는데 붙여 넣을 수 없으면 대상이 읽기 전용이다. }
        if Assigned(LTarget) then
        begin
          ACommand.DisabledHint := SRes(@SStdReadOnly);
        end
        else
        begin
          ACommand.DisabledHint := SRes(@SStdNoTarget);
        end;
      end;
  end;

  if LMgr.Get(CMD_EDIT_DELETE) = nil then
  begin
    var LDelete := LMgr.Add(CMD_EDIT_DELETE, '', 'trash',
      procedure
      begin
        var LTarget := FindEditTarget;
        if Assigned(LTarget) and LTarget.CanDelete then
        begin
          LTarget.EditDelete;
        end;
      end, False);
    LDelete.Caption := SRes(@SStdDelete);
    LDelete.Category := SRes(@SStdCategory);
    LDelete.FinishesEdit := False;
    LDelete.EnabledPredicate :=
      function: Boolean
      begin
        var LTarget := FindEditTarget;
        Result := Assigned(LTarget) and LTarget.CanDelete;
      end;
    LDelete.DisabledHint := SRes(@SStdNoSel);
  end;

  if LMgr.Get(CMD_EDIT_SELECTALL) = nil then
  begin
    var LAll := LMgr.Add(CMD_EDIT_SELECTALL, '', 'check',
      procedure
      begin
        var LTarget := FindEditTarget;
        if Assigned(LTarget) and LTarget.CanSelectAll then
        begin
          LTarget.EditSelectAll;
        end;
      end, False);
    LAll.Caption := SRes(@SStdSelectAll);
    LAll.Category := SRes(@SStdCategory);
    LAll.FinishesEdit := False;
    LAll.EnabledPredicate :=
      function: Boolean
      begin
        var LTarget := FindEditTarget;
        Result := Assigned(LTarget) and LTarget.CanSelectAll;
      end;
    LAll.DisabledHint := SRes(@SStdEmpty);
  end;
end;

{$ENDREGION}


end.
