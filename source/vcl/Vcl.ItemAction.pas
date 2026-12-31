/// <summary>
///   Shared link that lets collection items (sub items of ribbon, backstage, toolbar, status bar panels, button edit
///   buttons …) take actions.
/// </summary>
/// <remarks>
///   <para>Items are not components and cannot receive an action's destruction notification directly. So VCL's action
///   link is used: the link adds itself to the action's client list, and the connection is broken when the action is
///   freed. The owning control need not receive notifications and pass them down.</para>
///   <para>Warning: there are two kinds of actions. Actions of <c>Vcl.ActionList</c> (<c>TAction</c>) call the
///   link's <c>Change</c> after changing the value, while actions of <c>System.Actions</c> call things like
///   <c>SetCaption</c> and <c>SetEnabled</c> before changing their own value. So the link holds the new value
///   and what changed, and items read from the link, not the action.</para>
///   <para>Items move those values into their own properties (the same way as ActionChange of VCL controls).
///   The drawing code is not touched.</para>
/// </remarks>
unit Vcl.ItemAction;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Actions,
  Vcl.Base.Controls;
{$ENDREGION}

type
  /// <summary>Display values changed by the action.</summary>
  TItemActionChange = (icCaption, icEnabled, icVisible, icHint, icChecked, icImage);
  TItemActionChanges = set of TItemActionChange;

  /// <summary>The control showing the item now. nil if not visible, as with items of a folded tab.</summary>
  TItemShownOn = function: TControl of object;

  /// <summary>Action link of one item. Holds the action's display values and calls the callback when they change.</summary>
  TItemActionLink = class(TContainedActionLink)
  private
    FOnChange: TProc;
    FShownOn: TItemShownOn;
    FCaption: string;
    FEnabled: Boolean;
    FVisible: Boolean;
    FHint: string;
    FChecked: Boolean;
    FImageName: string;
    FChanges: TItemActionChanges;
    procedure Notify(AChanges: TItemActionChanges);
  protected
    { actions of Vcl.ActionList call this after changing the value }
    procedure Change; override;
    procedure SetCaption(const Value: string); override;
    procedure SetEnabled(Value: Boolean); override;
    procedure SetVisible(Value: Boolean); override;
    procedure SetHint(const Value: string); override;
    procedure SetChecked(Value: Boolean); override;
  public
    /// <summary>Creates the link.</summary>
    /// <param name="AClient">Owner of the link (the item).</param>
    /// <param name="AOnChange">Callback to call when a display value changes.</param>
    constructor Create(AClient: TObject; const AOnChange: TProc); reintroduce;
    destructor Destroy; override;
    /// <summary>Reads all the current action values: called once when connecting an action.</summary>
    procedure Snapshot;
    /// <summary>The change that caused the callback. Items move only these values.</summary>
    property Changes: TItemActionChanges read FChanges;
    /// <summary>Caption.</summary>
    property Caption: string read FCaption;
    /// <summary>Whether enabled.</summary>
    property Enabled: Boolean read FEnabled;
    /// <summary>Whether visible.</summary>
    property Visible: Boolean read FVisible;
    /// <summary>Hint.</summary>
    property Hint: string read FHint;
    /// <summary>Check state.</summary>
    property Checked: Boolean read FChecked;
    /// <summary>Icon name (SVG registry). Empty string if the action is not a VCL TCustomAction.</summary>
    property ImageName: string read FImageName;
  end;

/// <summary>Changes the item's action: creates a link if none, releases the link if nil. After changing, calls the callback once to move the values.</summary>
/// <param name="ALink">The link the item holds (changed).</param>
/// <param name="AClient">The item.</param>
/// <param name="AValue">New action. nil breaks the connection.</param>
/// <param name="AOnChange">Callback that moves the link's values into the item.</param>
/// <param name="AShownOn">The control showing the item now. If empty, not queried at idle: the opener calls <c>UpdateItemAction</c>.</param>
procedure SetItemAction(var ALink: TItemActionLink; AClient: TObject; AValue: TBasicAction;
  const AOnChange: TProc; AShownOn: TItemShownOn = nil);

/// <summary>Calls the action's OnUpdate. Exceptions are reported by the same rule as the form's idle update (the same content only once).</summary>
/// <remarks>Warning: the handler may destroy the item and its control: look them up again after returning.</remarks>
procedure UpdateItemAction(AAction: TBasicAction);

/// <summary>Updates the actions of the items AHost shows now: call it when switching tabs or opening a panel, before the first paint.</summary>
/// <remarks>Warning: the handler may destroy AHost: this must be the caller's last step.</remarks>
procedure UpdateShownItemActions(AHost: TControl);

/// <summary>The item's action. nil if there is no link or the action is already released.</summary>
function ItemGetAction(ALink: TItemActionLink): TBasicAction;

/// <summary>Dispatches an item click: the handler if there is one, otherwise executes the action (the same rule as TControl.Click).</summary>
/// <param name="ALink">The item's link. May be nil.</param>
/// <param name="ASender">Sender to pass to the handler (the item).</param>
/// <param name="AHandler">The item's OnClick. May be empty.</param>
procedure DispatchItemClick(ALink: TItemActionLink; ASender: TObject; const AHandler: TNotifyEvent);

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  Vcl.ActnList,
  Vcl.WinForms;
{$ENDREGION}

var
  { 액션을 이은 항목의 링크 전부 — 유휴 갱신이 돈다 }
  LiveLinks: TList<TItemActionLink> = nil;

procedure UpdateItemActionsOnIdle(AForm: TCustomWinForm); forward;

{$REGION 'TItemActionLink'}
constructor TItemActionLink.Create(AClient: TObject; const AOnChange: TProc);
begin
  inherited Create(AClient);

  FOnChange := AOnChange;
  FEnabled := True;
  FVisible := True;

  UILock;
  try
    if LiveLinks = nil then
    begin
      LiveLinks := TList<TItemActionLink>.Create;
      ItemActionsHook := UpdateItemActionsOnIdle;
    end;
    LiveLinks.Add(Self);
  finally
    UIUnlock;
  end;
end;

destructor TItemActionLink.Destroy;
begin
  UILock;
  try
    if Assigned(LiveLinks) then
      LiveLinks.Remove(Self);
  finally
    UIUnlock;
  end;

  inherited;
end;

procedure TItemActionLink.Notify(AChanges: TItemActionChanges);
begin
  FChanges := AChanges;
  if Assigned(FOnChange) then
  begin
    FOnChange;
  end;
end;

procedure TItemActionLink.Change;
begin
  inherited;

  if Action = nil then
    Exit;

  var LCaption := FCaption;
  var LEnabled := FEnabled;
  var LVisible := FVisible;
  var LHint := FHint;
  var LChecked := FChecked;
  var LImageName := FImageName;
  Snapshot;

  var LChanges: TItemActionChanges := [];
  if FCaption <> LCaption then Include(LChanges, icCaption);
  if FEnabled <> LEnabled then Include(LChanges, icEnabled);
  if FVisible <> LVisible then Include(LChanges, icVisible);
  if FHint <> LHint then Include(LChanges, icHint);
  if FChecked <> LChecked then Include(LChanges, icChecked);
  if FImageName <> LImageName then Include(LChanges, icImage);
  if LChanges <> [] then
    Notify(LChanges);
end;

procedure TItemActionLink.Snapshot;
begin
  FChanges := [Low(TItemActionChange)..High(TItemActionChange)];
  if Action is TContainedAction then
  begin
    var LAct := TContainedAction(Action);
    FCaption := LAct.Caption;
    FEnabled := LAct.Enabled;
    FVisible := LAct.Visible;
    FHint := LAct.Hint;
    FChecked := LAct.Checked;
  end;

  FImageName := '';
  if Action is TCustomAction then
  begin
    FImageName := TCustomAction(Action).ImageName;
  end;
end;

procedure TItemActionLink.SetCaption(const Value: string);
begin
  FCaption := Value;
  Notify([icCaption]);
end;

procedure TItemActionLink.SetEnabled(Value: Boolean);
begin
  FEnabled := Value;
  Notify([icEnabled]);
end;

procedure TItemActionLink.SetVisible(Value: Boolean);
begin
  FVisible := Value;
  Notify([icVisible]);
end;

procedure TItemActionLink.SetHint(const Value: string);
begin
  FHint := Value;
  Notify([icHint]);
end;

procedure TItemActionLink.SetChecked(Value: Boolean);
begin
  FChecked := Value;
  Notify([icChecked]);
end;
{$ENDREGION}

procedure SetItemAction(var ALink: TItemActionLink; AClient: TObject; AValue: TBasicAction;
  const AOnChange: TProc; AShownOn: TItemShownOn);
begin
  if AValue = nil then
  begin
    FreeAndNil(ALink);
    Exit;
  end;

  if ALink = nil then
  begin
    ALink := TItemActionLink.Create(AClient, AOnChange);
  end;

  ALink.FShownOn := AShownOn;
  ALink.Action := AValue;
  ALink.Snapshot;
  if Assigned(AOnChange) then
  begin
    AOnChange;
  end;
end;

procedure UpdateItemAction(AAction: TBasicAction);
begin
  if AAction = nil then
    Exit;

  var LSource := Pointer(AAction);
  try
    AAction.Update;
    UpdateWorked(LSource);
  except
    on E: Exception do
      UpdateFailed(LSource, E);
  end;
end;

{ 처리기가 항목·컨트롤·폼을 없앨 수 있다: 목록은 매번 다시 보고, AForm 과 AHost 는 견주기만 한다. AHost 가 nil 이면 폼 전체 }
procedure UpdateLinks(AForm: TCustomWinForm; AHost: TControl);
begin
  if LiveLinks = nil then
    Exit;

  for var I := LiveLinks.Count - 1 downto 0 do
  begin
    var LLink: TItemActionLink := nil;
    UILock;
    try
      if I < LiveLinks.Count then
        LLink := LiveLinks[I];
    finally
      UIUnlock;
    end;

    if (LLink = nil) or (LLink.Action = nil) or not Assigned(LLink.FShownOn) then
      Continue;

    var LShownOn := LLink.FShownOn();
    if (LShownOn = nil) or (Assigned(AHost) and (LShownOn <> AHost)) or
       ([csDestroying, csDesigning, csLoading] * LShownOn.ComponentState <> []) or not IsShownOn(LShownOn, AForm) then
      Continue;

    UpdateItemAction(LLink.Action);
  end;
end;

procedure UpdateItemActionsOnIdle(AForm: TCustomWinForm);
begin
  UpdateLinks(AForm, nil);
end;

procedure UpdateShownItemActions(AHost: TControl);
begin
  if [csDestroying, csDesigning, csLoading] * AHost.ComponentState <> [] then
    Exit;

  var LForm := GetParentForm(AHost);
  if Assigned(LForm) and LForm.Showing then
    UpdateLinks(LForm, AHost);
end;

function ItemGetAction(ALink: TItemActionLink): TBasicAction;
begin
  Result := nil;
  if Assigned(ALink) then
  begin
    Result := ALink.Action;
  end;
end;

procedure DispatchItemClick(ALink: TItemActionLink; ASender: TObject; const AHandler: TNotifyEvent);
begin
  var LAction := ItemGetAction(ALink);

  if Assigned(AHandler) and Assigned(LAction) and
     ((TMethod(AHandler).Code <> TMethod(LAction.OnExecute).Code) or
      (TMethod(AHandler).Data <> TMethod(LAction.OnExecute).Data)) then
  begin
    AHandler(ASender);
    Exit;
  end;

  if Assigned(LAction) then
  begin
    LAction.Execute;
    Exit;
  end;

  if Assigned(AHandler) then
  begin
    AHandler(ASender);
  end;
end;

initialization

finalization
  ItemActionsHook := nil;
  FreeAndNil(LiveLinks);

end.
