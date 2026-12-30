unit Vcl.ActionList;

{ The platform's actions (the palette's TActionList, its TAction): Delphi's TContainedAction / TCustomAction /
  TAction and the action lists, on FPC's Classes.TBasicAction (Execute, Update, the target methods and the client
  links it already has). Vcl.ActnList names the same classes for code written against Delphi's - a compatibility
  layer only (the menus' and actions' standard is SC's).

  An action's Execute asks its list first (OnExecute of the list), then its
  own OnExecute; Update the same with OnUpdate. A property change notifies the
  linked clients (TActionLink.Change -> the control's ActionChange). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Actions;
{$ENDREGION}

type
  TShortCut = System.Classes.TShortCut;
  TShortCutList = TStringList;
  { the types of the units Delphi has them in, not others of the same name }
  TImageIndex = System.UITypes.TImageIndex;
  TImageName = System.UITypes.TImageName;
  THelpType = System.Classes.THelpType;
  THelpContext = System.Classes.THelpContext;
  TActionListState = System.Actions.TActionListState;

const
  { an alias of an enumeration does not bring its values along }
  htKeyword = System.Classes.htKeyword;
  htContext = System.Classes.htContext;
  asNormal = System.Actions.asNormal;
  asSuspended = System.Actions.asSuspended;
  asSuspendedEnabled = System.Actions.asSuspendedEnabled;

type
  TCustomActionList = class;

  THintEvent = System.Classes.THintEvent;

  TContainedAction = class(TBasicAction)
  private
    FActionList: TCustomActionList;
    FCategory: string;
    FCaption: string;
    FChecked: Boolean;
    FEnabled: Boolean;
    FVisible: Boolean;
    FHint: string;
    FHelpContext: THelpContext;
    FHelpKeyword: string;
    FHelpType: THelpType;
    FImageIndex: TImageIndex;
    FImageName: TImageName;
    FShortCut: TShortCut;
    FSecondaryShortCuts: TShortCutList;
    FAutoCheck: Boolean;
    FGroupIndex: Integer;
    FOnHint: THintEvent;
    FChecking: Boolean;
    FDisableIfNoHandler: Boolean;
    FFinishesEdit: Boolean;
    FLangKey: string;
    procedure SetLangKey(const AValue: string);
    function GetIndex: Integer;
    procedure SetIndex(AValue: Integer);
    procedure SetActionList(AValue: TCustomActionList);
    procedure SetCategory(const AValue: string);
    function GetSecondaryShortCuts: TShortCutList;
    procedure SetSecondaryShortCuts(AValue: TShortCutList);
  protected
    { the action's OnChange, then every client link's Change (Delphi's: FPC's
      TBasicAction.Change does only the first) }
    procedure Change; override;
    { the images ImageIndex counts in are others now: the list's Images, or the list itself }
    procedure ImagesChanged;
    procedure SetCaption(const AValue: string); virtual;
    procedure SetChecked(AValue: Boolean); virtual;
    procedure SetEnabled(AValue: Boolean); virtual;
    procedure SetVisible(AValue: Boolean); virtual;
    procedure SetHint(const AValue: string); virtual;
    procedure SetHelpContext(AValue: THelpContext); virtual;
    procedure SetHelpKeyword(const AValue: string); virtual;
    procedure SetHelpType(AValue: THelpType); virtual;
    procedure SetImageIndex(AValue: TImageIndex); virtual;
    procedure SetImageName(const AValue: TImageName); virtual;
    procedure SetShortCut(AValue: TShortCut); virtual;
    procedure SetAutoCheck(AValue: Boolean); virtual;
    procedure SetGroupIndex(AValue: Integer); virtual;
    procedure ReadState(Reader: TReader); override;
    procedure SetParentComponent(AParent: TComponent); override;
  public
    { public since Delphi XE3 (TCustomAction only republishes them) }
    property AutoCheck: Boolean read FAutoCheck write SetAutoCheck default False;
    property Caption: string read FCaption write SetCaption;
    property Checked: Boolean read FChecked write SetChecked default False;
    { Delphi's: an update nothing answers, of an action nothing executes, disables it. False as created; TAction sets
      it. Not disabled when the list's OnExecute executes it (Delphi would, and a click then does nothing) }
    property DisableIfNoHandler: Boolean read FDisableIfNoHandler write FDisableIfNoHandler default True;
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    property GroupIndex: Integer read FGroupIndex write SetGroupIndex default 0;
    property HelpContext: THelpContext read FHelpContext write SetHelpContext default 0;
    property HelpKeyword: string read FHelpKeyword write SetHelpKeyword;
    property HelpType: THelpType read FHelpType write SetHelpType default htKeyword;
    property Hint: string read FHint write SetHint;
    property ImageIndex: TImageIndex read FImageIndex write SetImageIndex default -1;
    property ImageName: TImageName read FImageName write SetImageName;
    property ShortCut: TShortCut read FShortCut write SetShortCut default 0;
    { A shortcut, a button or a menu item of this action makes what is being typed the value before it runs, and does not
      run it when that is no value. False for one that has nothing to do with the values (Close, Help) or gives them up
      (a Cancel of the program's own) }
    property FinishesEdit: Boolean read FFinishesEdit write FFinishesEdit default True;
    property SecondaryShortCuts: TShortCutList read GetSecondaryShortCuts write SetSecondaryShortCuts;
    property Visible: Boolean read FVisible write SetVisible default True;
    property OnHint: THintEvent read FOnHint write FOnHint;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { FinishesEdit; False too for an action on the text being typed (cut, paste, scroll) }
    function FinishesEditFirst: Boolean; virtual;
    { the one component the action is for (a standard action's Control), whatever has the focus; nil: it is looked for }
    function FixedTarget: TComponent; virtual;
    { it takes something away or writes over it: never done to a control only because the form has no other one }
    function NeedsChosenTarget: Boolean; virtual;
    { what the action works on when ATarget is its target: ATarget, or what ATarget shows (a data source). Controls of
      one subject are one target }
    function SubjectOf(ATarget: TObject): TObject; virtual;
    { the class acts on a target (it overrides HandlesTarget) }
    function TakesTargets: Boolean;
    function Execute: Boolean; override;
    function Update: Boolean; override;
    function GetParentComponent: TComponent; override;
    function HasParent: Boolean; override;
    function DoHint(var HintStr: string): Boolean; virtual;
    { the caption again from the language files (LangKey; none: as it is) - after the language changed }
    procedure ApplyLanguage;
    function Suspended: Boolean; override;
    property ActionList: TCustomActionList read FActionList write SetActionList;
    property Index: Integer read GetIndex write SetIndex stored False;
  published
    property Category: string read FCategory write SetCategory;
    { the caption's key in the language files (menu.file.open): set, the caption follows the language }
    property LangKey: string read FLangKey write SetLangKey;
  end;
  TContainedActionClass = class of TContainedAction;

  TCustomAction = class(TContainedAction)
  public
    property AutoCheck;
    property Caption;
    property Checked;
    property Enabled;
    property GroupIndex;
    property HelpContext;
    property HelpKeyword;
    property HelpType;
    property Hint;
    property ImageIndex;
    property ImageName;
    property ShortCut;
    property SecondaryShortCuts;
    property Visible;
    property OnHint;
  end;
  TCustomActionClass = class of TCustomAction;

  TAction = class(TCustomAction)
  public
    constructor Create(AOwner: TComponent); override;
  published
    property AutoCheck;
    property Caption;
    property Checked;
    property Enabled;
    property FinishesEdit;
    property GroupIndex;
    property HelpContext;
    property HelpKeyword;
    property HelpType;
    property Hint;
    property ImageIndex;
    property ImageName;
    property ShortCut;
    property SecondaryShortCuts;
    property Visible;
    property OnExecute;
    property OnHint;
    property OnUpdate;
  end;

  TCustomActionList = class(TComponent)
  private
    FActions: TList;
    FImages: TComponent;
    FState: TActionListState;
    FOnChange: TNotifyEvent;
    FOnExecute: TActionEvent;
    FOnUpdate: TActionEvent;
    function GetAction(AIndex: Integer): TContainedAction;
    function GetActionCount: Integer;
    procedure ActionImagesChanged;
    procedure SetImages(AValue: TComponent);
    procedure SetState(AValue: TActionListState);
  protected
    procedure AddAction(AAction: TContainedAction);
    procedure RemoveAction(AAction: TContainedAction);
    procedure Change; virtual;
    procedure GetChildren(Proc: TGetChildProc; Root: TComponent); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure SetChildOrder(Component: TComponent; Order: Integer); override;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnExecute: TActionEvent read FOnExecute write FOnExecute;
    property OnUpdate: TActionEvent read FOnUpdate write FOnUpdate;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function ExecuteAction(Action: TBasicAction): Boolean; override;
    function UpdateAction(Action: TBasicAction): Boolean; override;
    function IsShortCut(AShortCut: TShortCut): Boolean;
    function GetEnumerator: TListEnumerator; reintroduce;
    { every action's caption again from the language files }
    procedure ApplyLanguage;
    property Actions[Index: Integer]: TContainedAction read GetAction; default;
    property ActionCount: Integer read GetActionCount;
    property Images: TComponent read FImages write SetImages;
    property State: TActionListState read FState write SetState default asNormal;
  end;

  /// <summary>Holds the actions that menus and buttons share.</summary>
  TActionList = class(TCustomActionList)
  published
    property Images;
    property State;
    property OnChange;
    property OnExecute;
    property OnUpdate;
  end;

  { the client side: what a control or menu item listens through }
  TActionLink = class(TBasicActionLink)
  protected
    function IsCaptionLinked: Boolean; virtual;
    function IsCheckedLinked: Boolean; virtual;
    function IsEnabledLinked: Boolean; virtual;
    function IsGroupIndexLinked: Boolean; virtual;
    function IsHelpLinked: Boolean; virtual;
    function IsHintLinked: Boolean; virtual;
    function IsImageIndexLinked: Boolean; virtual;
    function IsImageNameLinked: Boolean; virtual;
    function IsShortCutLinked: Boolean; virtual;
    function IsVisibleLinked: Boolean; virtual;
    { the action list's Images are others, or the action is in another list }
    procedure ImagesChanged; virtual;
    procedure SetAutoCheck(Value: Boolean); virtual;
    procedure SetCaption(const Value: string); virtual;
    procedure SetChecked(Value: Boolean); virtual;
    procedure SetEnabled(Value: Boolean); virtual;
    procedure SetGroupIndex(Value: Integer); virtual;
    procedure SetHint(const Value: string); virtual;
    procedure SetImageIndex(Value: Integer); virtual;
    procedure SetShortCut(Value: TShortCut); virtual;
    procedure SetVisible(Value: Boolean); virtual;
  end;
  TActionLinkClass = class of TActionLink;

{ A key pressed on a form: the first action of the lists the form owns that has it as its shortcut
  (or a secondary one) runs, if it is enabled. True: the key is taken. The application asks this for the
  active form after its own OnShortCut; a menu item that has an action is not handled by the menu bar,
  so this is how its key works. }
function ActionShortCut(AForm: TComponent; AShortCut: TShortCut): Boolean;

var
  { an action goes: Vcl.WinForms forgets what its updates said (a new action may have the same address) }
  ActionFreedHook: procedure(AAction: Pointer) = nil;
  { finds the target of an action nothing has handled and has it execute or update the action (Vcl.WinForms). False:
    there is none }
  ActionTargetHook: function(AAction: TContainedAction; AExecute: Boolean): Boolean = nil;
  { the actions of AForm's commands (Vcl.CommandManager sets it): the form does not own that list, so that its
    Components are only what the application put there, as in Delphi. nil: it has none }
  CommandActionList: function(AForm: TComponent): TCustomActionList = nil;

implementation

{$REGION 'uses'}
uses
  Math,
  System.Lang,
  Vcl.Base.Controls;
{$ENDREGION}

{ ---- TContainedAction ---- }

procedure TContainedAction.SetLangKey(const AValue: string);
begin
  FLangKey := AValue;
  ApplyLanguage;
end;

procedure TContainedAction.ApplyLanguage;
begin
  if FLangKey <> '' then
    Caption := SLang(FLangKey);
end;

type
  { TBasicActionLink.Change is protected }
  TLinkAccess = class(TBasicActionLink);

procedure TContainedAction.Change;
begin
  inherited Change;
  for var Index := ClientCount - 1 downto 0 do
    if Clients[Index] is TBasicActionLink then
      TLinkAccess(Clients[Index]).Change;
end;

procedure TContainedAction.ImagesChanged;
begin
  for var Index := ClientCount - 1 downto 0 do
    if Clients[Index] is TActionLink then
      TActionLink(Clients[Index]).ImagesChanged;
end;

constructor TContainedAction.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FEnabled := True;
  FFinishesEdit := True;
  FVisible := True;
  FImageIndex := -1;
end;

constructor TAction.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DisableIfNoHandler := True;
end;

destructor TContainedAction.Destroy;
begin
  if Assigned(ActionFreedHook) then
    ActionFreedHook(Self);
  if Assigned(FActionList) then
    FActionList.RemoveAction(Self);
  FSecondaryShortCuts.Free;
  inherited Destroy;
end;

{ client links learn of a change through Change (TBasicAction calls each
  registered link's Change); a VCL link then reads the action's properties }
procedure TContainedAction.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Change;
  end;
end;

procedure TContainedAction.SetChecked(AValue: Boolean);
begin
  if (FChecked = AValue) or FChecking then
    Exit;
  FChecking := True;
  try
    FChecked := AValue;
    { a radio group: checking one clears the others of its group in the list }
    if AValue and (FGroupIndex > 0) and Assigned(FActionList) then
      for var Index := 0 to FActionList.ActionCount - 1 do
      begin
        var Other := FActionList.Actions[Index];
        if (Other <> Self) and (Other.FGroupIndex = FGroupIndex) then
          Other.Checked := False;
      end;
    Change;
  finally
    FChecking := False;
  end;
end;

procedure TContainedAction.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Change;
  end;
end;

procedure TContainedAction.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Change;
  end;
end;

procedure TContainedAction.SetHint(const AValue: string);
begin
  if FHint <> AValue then
  begin
    FHint := AValue;
    Change;
  end;
end;

procedure TContainedAction.SetHelpContext(AValue: THelpContext);
begin
  if FHelpContext <> AValue then
  begin
    FHelpContext := AValue;
    Change;
  end;
end;

procedure TContainedAction.SetHelpKeyword(const AValue: string);
begin
  if FHelpKeyword <> AValue then
  begin
    FHelpKeyword := AValue;
    Change;
  end;
end;

procedure TContainedAction.SetHelpType(AValue: THelpType);
begin
  if FHelpType <> AValue then
  begin
    FHelpType := AValue;
    Change;
  end;
end;

procedure TContainedAction.SetImageIndex(AValue: TImageIndex);
begin
  if FImageIndex <> AValue then
  begin
    { as Delphi's: a client that still has the action's index takes the new one, one with its own keeps it - so
      they are asked while the action has the old one }
    for var Index := ClientCount - 1 downto 0 do
      if Clients[Index] is TActionLink then
        TActionLink(Clients[Index]).SetImageIndex(AValue);
    FImageIndex := AValue;
    Change;
  end;
end;

procedure TContainedAction.SetImageName(const AValue: TImageName);
begin
  if FImageName <> AValue then
  begin
    FImageName := AValue;
    Change;
  end;
end;

procedure TContainedAction.SetShortCut(AValue: TShortCut);
begin
  if FShortCut <> AValue then
  begin
    FShortCut := AValue;
    Change;
  end;
end;

procedure TContainedAction.SetAutoCheck(AValue: Boolean);
begin
  if FAutoCheck <> AValue then
  begin
    FAutoCheck := AValue;
    Change;
  end;
end;

procedure TContainedAction.SetGroupIndex(AValue: Integer);
begin
  if FGroupIndex <> AValue then
  begin
    FGroupIndex := AValue;
    Change;
  end;
end;

function TContainedAction.GetSecondaryShortCuts: TShortCutList;
begin
  if not Assigned(FSecondaryShortCuts) then
    FSecondaryShortCuts := TShortCutList.Create;
  Result := FSecondaryShortCuts;
end;

procedure TContainedAction.SetSecondaryShortCuts(AValue: TShortCutList);
begin
  GetSecondaryShortCuts.Assign(AValue);
end;

procedure TContainedAction.SetCategory(const AValue: string);
begin
  if FCategory <> AValue then
  begin
    FCategory := AValue;
    if Assigned(FActionList) then
      FActionList.Change;
  end;
end;

function TContainedAction.GetIndex: Integer;
begin
  Result := if Assigned(FActionList) then FActionList.FActions.IndexOf(Self) else -1;
end;

procedure TContainedAction.SetIndex(AValue: Integer);
begin
  var Current := GetIndex;
  if (Current >= 0) and (AValue <> Current) then
  begin
    AValue := Max(0, Min(AValue, FActionList.ActionCount - 1));
    FActionList.FActions.Move(Current, AValue);
    FActionList.Change;
  end;
end;

procedure TContainedAction.SetActionList(AValue: TCustomActionList);
begin
  if FActionList <> AValue then
  begin
    if Assigned(FActionList) then
      FActionList.RemoveAction(Self);
    if Assigned(AValue) then
      AValue.AddAction(Self);
  end;
end;

procedure TContainedAction.ReadState(Reader: TReader);
begin
  inherited ReadState(Reader);
  if Reader.Parent is TCustomActionList then
    ActionList := TCustomActionList(Reader.Parent);
end;

procedure TContainedAction.SetParentComponent(AParent: TComponent);
begin
  if not (csLoading in ComponentState) and (AParent is TCustomActionList) then
    ActionList := TCustomActionList(AParent);
end;

function TContainedAction.GetParentComponent: TComponent;
begin
  if Assigned(FActionList) then
    Result := FActionList
  else
    Result := inherited GetParentComponent;
end;

function TContainedAction.HasParent: Boolean;
begin
  Result := Assigned(FActionList) or inherited HasParent;
end;

function TContainedAction.Suspended: Boolean;
begin
  Result := Assigned(FActionList) and (FActionList.State <> asNormal);
end;

function TContainedAction.FinishesEditFirst: Boolean;
begin
  Result := FFinishesEdit;
end;

function TContainedAction.FixedTarget: TComponent;
begin
  Result := nil;
end;

function TContainedAction.SubjectOf(ATarget: TObject): TObject;
begin
  Result := ATarget;
end;

function TContainedAction.NeedsChosenTarget: Boolean;
begin
  Result := False;
end;

type
  THandlesTarget = function(Target: TObject): Boolean of object;

var
  { an action whose HandlesTarget is TBasicAction's own }
  PlainAction: TBasicAction;

function TContainedAction.TakesTargets: Boolean;
begin
  var Own: THandlesTarget := HandlesTarget;
  var Plain: THandlesTarget := PlainAction.HandlesTarget;
  Result := TMethod(Own).Code <> TMethod(Plain).Code;
end;

function TContainedAction.Execute: Boolean;
begin
  if Suspended then
    Exit(False);
  if FAutoCheck and Enabled then
    Checked := not Checked;
  Result := (Assigned(FActionList) and FActionList.ExecuteAction(Self)) or inherited Execute;
  if Result or not Assigned(ActionTargetHook) or not TakesTargets then
    Exit;
  { whether the target can do it now: a shortcut or a call may come before the next idle }
  Update;
  Result := Enabled and ActionTargetHook(Self, True);
end;

function TContainedAction.Update: Boolean;
begin
  if Assigned(FActionList) and (FActionList.State = asSuspendedEnabled) then
  begin
    Enabled := True;
    Exit(False);
  end;
  if Suspended then
    Exit(False);
  Result := (Assigned(FActionList) and FActionList.UpdateAction(Self)) or inherited Update;
  { the target says whether it can be done; not asked when the program's OnExecute does it }
  if not Result and Assigned(ActionTargetHook) and not Assigned(OnExecute) and not (csDesigning in ComponentState) and
    TakesTargets then
  begin
    Result := ActionTargetHook(Self, False);
    if not Result and not (Assigned(FActionList) and Assigned(FActionList.OnExecute)) then
      Enabled := False;
    Exit;
  end;
  if not Result and FDisableIfNoHandler and Enabled and not (csDesigning in ComponentState) and
    not (Assigned(FActionList) and Assigned(FActionList.OnExecute)) then
    Enabled := Assigned(OnExecute);
end;

function TContainedAction.DoHint(var HintStr: string): Boolean;
begin
  Result := True;
  if Assigned(FOnHint) then
    FOnHint(HintStr, Result);
end;

{ "Ctrl+Shift+S", "Alt+F4", "Del": a shortcut's text (English key names, as
  Delphi writes them) to the shortcut; 0 if it does not parse }
function ParseShortCut(const AText: string): TShortCut;
const
  Named: array[0..15] of record Name: string; Key: Word; end = (
    (Name: 'BKSP'; Key: $08), (Name: 'TAB'; Key: $09), (Name: 'ENTER'; Key: $0D), (Name: 'ESC'; Key: $1B),
    (Name: 'SPACE'; Key: $20), (Name: 'PGUP'; Key: $21), (Name: 'PGDN'; Key: $22), (Name: 'END'; Key: $23),
    (Name: 'HOME'; Key: $24), (Name: 'LEFT'; Key: $25), (Name: 'UP'; Key: $26), (Name: 'RIGHT'; Key: $27),
    (Name: 'DOWN'; Key: $28), (Name: 'INS'; Key: $2D), (Name: 'DEL'; Key: $2E), (Name: 'ESCAPE'; Key: $1B));
begin
  Result := 0;
  var Modifiers: Word := 0;
  var Rest := UpperCase(Trim(AText));
  while True do
    if Rest.StartsWith('CTRL+') then begin Modifiers := Modifiers or scCtrl; Delete(Rest, 1, 5); end
    else if Rest.StartsWith('SHIFT+') then begin Modifiers := Modifiers or scShift; Delete(Rest, 1, 6); end
    else if Rest.StartsWith('ALT+') then begin Modifiers := Modifiers or scAlt; Delete(Rest, 1, 4); end
    else Break;
  var Key: Word := 0;
  if Length(Rest) = 1 then
    Key := Ord(Rest[1])
  else if (Length(Rest) >= 2) and (Rest[1] = 'F') and (StrToIntDef(Copy(Rest, 2, 2), 0) in [1..24]) then
    Key := $70 + StrToInt(Copy(Rest, 2, 2)) - 1
  else
    for var Entry in Named do
      if Entry.Name = Rest then
        Key := Entry.Key;
  if Key <> 0 then
    Result := Key or Modifiers;
end;

{ ---- TCustomActionList ---- }

constructor TCustomActionList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FActions := TList.Create;
end;

destructor TCustomActionList.Destroy;
begin
  while FActions.Count > 0 do
    TContainedAction(FActions.Last).Free;
  FActions.Free;
  inherited Destroy;
end;

function TCustomActionList.GetAction(AIndex: Integer): TContainedAction;
begin
  Result := TContainedAction(FActions[AIndex]);
end;

function TCustomActionList.GetActionCount: Integer;
begin
  Result := FActions.Count;
end;

function TCustomActionList.GetEnumerator: TListEnumerator;
begin
  Result := FActions.GetEnumerator;
end;

procedure TCustomActionList.ApplyLanguage;
begin
  for var Index := 0 to ActionCount - 1 do
    Actions[Index].ApplyLanguage;
end;

procedure TCustomActionList.AddAction(AAction: TContainedAction);
begin
  FActions.Add(AAction);
  AAction.FActionList := Self;
  AAction.FreeNotification(Self);
  AAction.ImagesChanged;
  Change;
end;

procedure TCustomActionList.RemoveAction(AAction: TContainedAction);
begin
  if FActions.Remove(AAction) >= 0 then
  begin
    AAction.FActionList := nil;
    AAction.ImagesChanged;
    Change;
  end;
end;

procedure TCustomActionList.Change;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TCustomActionList.ActionImagesChanged;
begin
  for var Index := 0 to ActionCount - 1 do
    Actions[Index].ImagesChanged;
end;

procedure TCustomActionList.SetImages(AValue: TComponent);
begin
  if FImages <> AValue then
  begin
    if Assigned(FImages) then
      FImages.RemoveFreeNotification(Self);
    FImages := AValue;
    if Assigned(FImages) then
      FImages.FreeNotification(Self);
    ActionImagesChanged;
    Change;
  end;
end;

procedure TCustomActionList.SetState(AValue: TActionListState);
begin
  if FState <> AValue then
  begin
    FState := AValue;
    { leaving a suspension: the actions recompute their state }
    if FState = asNormal then
      for var Index := 0 to ActionCount - 1 do
        Actions[Index].Update;
  end;
end;

procedure TCustomActionList.GetChildren(Proc: TGetChildProc; Root: TComponent);
begin
  for var Index := 0 to ActionCount - 1 do
    if Actions[Index].Owner = Root then
      Proc(Actions[Index]);
end;

procedure TCustomActionList.SetChildOrder(Component: TComponent; Order: Integer);
begin
  if FActions.IndexOf(Component) >= 0 then
    TContainedAction(Component).Index := Order;
end;

procedure TCustomActionList.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then
  begin
    if AComponent = FImages then
    begin
      FImages := nil;
      ActionImagesChanged;
    end
    else if AComponent is TContainedAction then
      RemoveAction(TContainedAction(AComponent));
  end;
end;

function TCustomActionList.ExecuteAction(Action: TBasicAction): Boolean;
begin
  Result := False;
  if Assigned(FOnExecute) then
    FOnExecute(Action, Result);
end;

function TCustomActionList.UpdateAction(Action: TBasicAction): Boolean;
begin
  Result := False;
  if Assigned(FOnUpdate) then
    FOnUpdate(Action, Result);
end;

function TCustomActionList.IsShortCut(AShortCut: TShortCut): Boolean;
begin
  for var Index := 0 to ActionCount - 1 do
  begin
    var Action := Actions[Index];
    var Matches := Action.ShortCut = AShortCut;
    if not Matches and Assigned(Action.FSecondaryShortCuts) then
      for var Secondary := 0 to Action.FSecondaryShortCuts.Count - 1 do
        if ParseShortCut(Action.FSecondaryShortCuts[Secondary]) = AShortCut then
          Matches := True;
    if Matches then
    begin
      Action.Update;
      if not Action.Enabled then
        Exit(False);
      { the key is used up either way: what was typed has to be put right first }
      Exit(not FinishEditBefore(Action) or Action.Execute);
    end;
  end;
  Result := False;
end;

{ ---- TActionLink ---- }

procedure TActionLink.ImagesChanged;
begin
end;

function TActionLink.IsCaptionLinked: Boolean;
begin
  Result := FAction is TContainedAction;
end;

function TActionLink.IsCheckedLinked: Boolean;
begin
  Result := FAction is TContainedAction;
end;

function TActionLink.IsEnabledLinked: Boolean;
begin
  Result := FAction is TContainedAction;
end;

function TActionLink.IsGroupIndexLinked: Boolean;
begin
  Result := FAction is TContainedAction;
end;

function TActionLink.IsHelpLinked: Boolean;
begin
  Result := FAction is TContainedAction;
end;

function TActionLink.IsHintLinked: Boolean;
begin
  Result := FAction is TContainedAction;
end;

function TActionLink.IsImageIndexLinked: Boolean;
begin
  Result := FAction is TContainedAction;
end;

function TActionLink.IsImageNameLinked: Boolean;
begin
  Result := FAction is TContainedAction;
end;

function TActionLink.IsShortCutLinked: Boolean;
begin
  Result := FAction is TContainedAction;
end;

function TActionLink.IsVisibleLinked: Boolean;
begin
  Result := FAction is TContainedAction;
end;

procedure TActionLink.SetAutoCheck(Value: Boolean);
begin
end;

procedure TActionLink.SetCaption(const Value: string);
begin
end;

procedure TActionLink.SetChecked(Value: Boolean);
begin
end;

procedure TActionLink.SetEnabled(Value: Boolean);
begin
end;

procedure TActionLink.SetGroupIndex(Value: Integer);
begin
end;

procedure TActionLink.SetHint(const Value: string);
begin
end;

procedure TActionLink.SetImageIndex(Value: Integer);
begin
end;

procedure TActionLink.SetShortCut(Value: TShortCut);
begin
end;

procedure TActionLink.SetVisible(Value: Boolean);
begin
end;

function ActionShortCut(AForm: TComponent; AShortCut: TShortCut): Boolean;
begin
  Result := False;
  if (AForm = nil) or (AShortCut = 0) then
    Exit;
  if Assigned(CommandActionList) then
  begin
    var Commands := CommandActionList(AForm);
    if Assigned(Commands) and Commands.IsShortCut(AShortCut) then
      Exit(True);
  end;
  for var I := 0 to AForm.ComponentCount - 1 do
    if (AForm.Components[I] is TCustomActionList) and (TCustomActionList(AForm.Components[I]).State = asNormal) and
      TCustomActionList(AForm.Components[I]).IsShortCut(AShortCut) then
      Exit(True);
end;

initialization
  PlainAction := TBasicAction.Create(nil);
  RegisterClasses([TActionList, TAction]);

finalization
  FreeAndNil(PlainAction);

end.
