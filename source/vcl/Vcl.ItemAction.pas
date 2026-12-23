/// <summary>
///   컬렉션 항목(리본·백스테이지·툴바 하위 항목·상태 표시줄 패널·버튼 편집 단추 …)이 액션을 받게 하는 공용 링크.
/// </summary>
/// <remarks>
///   <para>항목은 컴포넌트가 아니라 액션의 파괴 알림을 직접 받을 수 없다. 그래서 VCL 의 액션 링크를 쓴다 — 링크는 액션의
///   손님 목록에 스스로 올라가, 액션이 해제되면 연결이 끊긴다. 소유 컨트롤이 알림을 받아 내려보낼 필요가 없다.</para>
///   <para>주의: <b>액션은 속성을 바꿀 때 링크의 <c>Change</c> 를 부르지 않는다.</b> <c>SetCaption</c>·<c>SetEnabled</c> 따위를
///   부르는데, 그것도 <b>액션 자신의 값을 바꾸기 전에</b> 부른다. 그래서 링크가 넘어온 새 값을 직접 들고, 항목은 액션이 아니라
///   <b>링크에서</b> 값을 읽는다 — 액션에서 읽으면 바뀌기 전 값을 옮긴다.</para>
///   <para>항목은 그 값을 <b>자기 속성으로 옮긴다</b>(VCL 컨트롤의 ActionChange 와 같은 방식). 그리는 코드는 손대지 않는다.</para>
/// </remarks>
unit Vcl.ItemAction;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Actions;
{$ENDREGION}

type
  /// <summary>항목 하나의 액션 링크. 액션의 표시 값을 들고 있다가 바뀌면 콜백을 부른다.</summary>
  TItemActionLink = class(TContainedActionLink)
  private
    FOnChange: TProc;
    FCaption: string;
    FEnabled: Boolean;
    FVisible: Boolean;
    FHint: string;
    FChecked: Boolean;
    FImageName: string;
    procedure Notify;
  protected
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
    /// <summary>지금 액션의 값을 모두 읽어 둔다 — 액션을 이을 때 한 번 부른다.</summary>
    procedure Snapshot;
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
procedure SetItemAction(var ALink: TItemActionLink; AClient: TObject; AValue: TBasicAction;
  const AOnChange: TProc);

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
  Vcl.ActnList;
{$ENDREGION}

{$REGION 'TItemActionLink'}
constructor TItemActionLink.Create(AClient: TObject; const AOnChange: TProc);
begin
  inherited Create(AClient);

  FOnChange := AOnChange;
  FEnabled := True;
  FVisible := True;
end;

procedure TItemActionLink.Notify;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange;
  end;
end;

procedure TItemActionLink.Snapshot;
begin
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
  Notify;
end;

procedure TItemActionLink.SetEnabled(Value: Boolean);
begin
  FEnabled := Value;
  Notify;
end;

procedure TItemActionLink.SetVisible(Value: Boolean);
begin
  FVisible := Value;
  Notify;
end;

procedure TItemActionLink.SetHint(const Value: string);
begin
  FHint := Value;
  Notify;
end;

procedure TItemActionLink.SetChecked(Value: Boolean);
begin
  FChecked := Value;
  Notify;
end;
{$ENDREGION}

procedure SetItemAction(var ALink: TItemActionLink; AClient: TObject; AValue: TBasicAction;
  const AOnChange: TProc);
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

  ALink.Action := AValue;
  ALink.Snapshot;
  if Assigned(AOnChange) then
  begin
    AOnChange;
  end;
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

end.
