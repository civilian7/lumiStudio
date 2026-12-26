/// <summary>
///   컬렉션 항목(리본·백스테이지·툴바 하위 항목·상태 표시줄 패널·버튼 편집 단추 …)이 액션을 받게 하는 공용 링크.
/// </summary>
/// <remarks>
///   <para>항목은 컴포넌트가 아니라 액션의 파괴 알림을 직접 받을 수 없다. 그래서 VCL 의 액션 링크를 쓴다 — 링크는 액션의
///   손님 목록에 스스로 올라가, 액션이 해제되면 연결이 끊긴다. 소유 컨트롤이 알림을 받아 내려보낼 필요가 없다.</para>
///   <para>주의: <b>액션이 두 가지다.</b> <c>Vcl.ActionList</c> 의 액션(<c>TAction</c>)은 값을 <b>바꾼 뒤</b> 링크의 <c>Change</c> 를
///   부르고, <c>System.Actions</c> 의 액션은 <c>SetCaption</c>·<c>SetEnabled</c> 따위를 <b>자기 값을 바꾸기 전에</b> 부른다. 그래서 링크가
///   새 값과 무엇이 바뀌었는지를 들고, 항목은 액션이 아니라 <b>링크에서</b> 읽는다.</para>
///   <para>항목은 그 값을 <b>자기 속성으로 옮긴다</b>(VCL 컨트롤의 ActionChange 와 같은 방식). 그리는 코드는 손대지 않는다.</para>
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
  /// <summary>액션에서 바뀐 표시 값.</summary>
  TItemActionChange = (icCaption, icEnabled, icVisible, icHint, icChecked, icImage);
  TItemActionChanges = set of TItemActionChange;

  /// <summary>항목을 지금 보여 주는 컨트롤. 접힌 탭의 항목처럼 보이지 않으면 nil 이다.</summary>
  TItemShownOn = function: TControl of object;

  /// <summary>항목 하나의 액션 링크. 액션의 표시 값을 들고 있다가 바뀌면 콜백을 부른다.</summary>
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
    { Vcl.ActionList 의 액션은 값을 바꾼 뒤 이것을 부른다 }
    procedure Change; override;
    procedure SetCaption(const Value: string); override;
    procedure SetEnabled(Value: Boolean); override;
    procedure SetVisible(Value: Boolean); override;
    procedure SetHint(const Value: string); override;
    procedure SetChecked(Value: Boolean); override;
  public
    /// <summary>링크를 만든다.</summary>
    /// <param name="AClient">링크의 주인(항목).</param>
    /// <param name="AOnChange">표시 값이 바뀔 때 부를 콜백.</param>
    constructor Create(AClient: TObject; const AOnChange: TProc); reintroduce;
    destructor Destroy; override;
    /// <summary>지금 액션의 값을 모두 읽어 둔다 — 액션을 이을 때 한 번 부른다.</summary>
    procedure Snapshot;
    /// <summary>콜백을 부르게 한 변화. 항목은 이 값만 옮긴다.</summary>
    property Changes: TItemActionChanges read FChanges;
    /// <summary>캡션.</summary>
    property Caption: string read FCaption;
    /// <summary>사용 가능 여부.</summary>
    property Enabled: Boolean read FEnabled;
    /// <summary>표시 여부.</summary>
    property Visible: Boolean read FVisible;
    /// <summary>힌트.</summary>
    property Hint: string read FHint;
    /// <summary>체크 상태.</summary>
    property Checked: Boolean read FChecked;
    /// <summary>아이콘 이름(SVG 레지스트리). 액션이 VCL TCustomAction 이 아니면 빈 문자열.</summary>
    property ImageName: string read FImageName;
  end;

/// <summary>항목의 액션을 바꾼다 — 링크가 없으면 만들고, nil 이면 링크를 푼다. 바꾼 뒤 콜백을 한 번 불러 값을 옮긴다.</summary>
/// <param name="ALink">항목이 들고 있는 링크(바뀐다).</param>
/// <param name="AClient">항목.</param>
/// <param name="AValue">새 액션. nil 이면 연결을 끊는다.</param>
/// <param name="AOnChange">링크의 값을 항목으로 옮기는 콜백.</param>
/// <param name="AShownOn">항목을 지금 보여 주는 컨트롤. 비우면 유휴 때 묻지 않는다 — 여는 쪽이 <c>UpdateItemAction</c> 을 부른다.</param>
procedure SetItemAction(var ALink: TItemActionLink; AClient: TObject; AValue: TBasicAction;
  const AOnChange: TProc; AShownOn: TItemShownOn = nil);

/// <summary>액션의 OnUpdate 를 부른다. 예외는 폼의 유휴 갱신과 같은 규칙으로 알린다(같은 내용은 한 번만).</summary>
/// <remarks>주의: 처리기가 항목과 그 컨트롤을 없앨 수 있다 — 돌아온 뒤에는 다시 찾을 것.</remarks>
procedure UpdateItemAction(AAction: TBasicAction);

/// <summary>AHost 가 지금 보여 주는 항목들의 액션을 갱신한다 — 탭을 바꾸거나 판을 열 때, 첫 그리기 전에 부른다.</summary>
/// <remarks>주의: 처리기가 AHost 를 없앨 수 있다 — 부르는 쪽의 마지막 일이어야 한다.</remarks>
procedure UpdateShownItemActions(AHost: TControl);

/// <summary>항목의 액션. 링크가 없거나 액션이 이미 풀렸으면 nil.</summary>
function ItemGetAction(ALink: TItemActionLink): TBasicAction;

/// <summary>항목 클릭을 나눠 보낸다 — 처리기가 따로 있으면 그것, 아니면 액션을 실행한다(TControl.Click 과 같은 규칙).</summary>
/// <param name="ALink">항목의 링크. nil 이어도 된다.</param>
/// <param name="ASender">처리기에 넘길 보낸 쪽(항목).</param>
/// <param name="AHandler">항목의 OnClick. 비어 있어도 된다.</param>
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
