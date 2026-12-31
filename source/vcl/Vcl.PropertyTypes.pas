/// <summary>
///   TProperty: base for a component's group properties (sub-objects, e.g. Border/Title/Description).
///   Besides change notification and batching (BeginUpdate/EndUpdate, OnChanged), it provides:
///   (1) An Owner back reference + GetOwner override: the context for Object Inspector grouping and streaming,
///       and access from the sub-object to the owning control.
///   (2) Kind of change: distinguishes color/display changes (pcRepaint) from size/font changes (pcRelayout),
///       so the owning control can decide whether to only repaint or also re-lay out. No new event is added;
///       OnChanged is used as is, and the owning control's handler reads LastChange to tell the kind (no clash
///       with existing OnChange contracts such as TBorder).
///   (3) A DPI scale hook (ChangeScale) + ScaleValue: pixel properties in 96 DPI logical values can be scaled
///       all at once from the owning control's ChangeScale.
///   Theme color resolution (clNone->Theme) is a core layer concern and is not here (handled in the controls'
///   Paint).
/// </summary>
unit Vcl.PropertyTypes;

interface

{$REGION 'uses'}
uses
  System.Classes;
{$ENDREGION}

type
  /// <summary>The kind of update a sub-object change demands from the owning control.</summary>
  TPropertyChange = (
    pcRepaint,    // color, display and the like: repaint only
    pcRelayout    // size, font, visibility and the like: down to recalculating the parent layout
  );

  /// <summary>
  ///   Group property base providing change notification, Owner and the DPI hook.
  /// </summary>
  TProperty = class(TPersistent)
  strict private
    FLastChange: TPropertyChange;
    FOwner: TPersistent;
    FUpdateCount: Integer;
    { Whether Changed was called during a batch change; if not, EndUpdate does not notify. }
    FChangedPending: Boolean;
    FOnChanged: TNotifyEvent;
  protected
    /// <summary>Raises the change notification. Deferred while in BeginUpdate.</summary>
    procedure Changed; virtual;
    /// <summary>Owner for the OI/streaming context. Returns the AOwner received in the constructor.</summary>
    function  GetOwner: TPersistent; override;
    /// <summary>Scales a 96 DPI logical value to the current scale (returns the value unchanged if D=0).</summary>
    function  ScaleValue(AValue, M, D: Integer): Integer;
  public
    /// <summary>Creates with the owner (the control or parent property the sub-object belongs to).</summary>
    /// <param name="AOwner">The owner. nil allowed (can be created without a design-time context).</param>
    constructor Create(AOwner: TPersistent = nil); reintroduce;

    /// <summary>Records the kind of change and raises the notification (deferred during a batch). The owning
    /// control's handler decides between repaint and re-layout from LastChange.</summary>
    /// <param name="AKind">The kind of update this change demands.</param>
    procedure Change(AKind: TPropertyChange);
    /// <summary>Called from the owning control's ChangeScale on a DPI change. A subclass that stores pixel values
    /// overrides it and recalculates with ScaleValue. The default implementation does nothing.</summary>
    procedure ChangeScale(M, D: Integer); virtual;
    /// <summary>Starts a batch change. Changed is deferred until EndUpdate is called.</summary>
    procedure BeginUpdate; virtual;
    /// <summary>Ends a batch change and raises Changed if anything changed meanwhile.</summary>
    procedure EndUpdate; virtual;

    /// <summary>Kind of update recorded by the most recent Change. Read by the owning control's OnChanged
/// handler.</summary>
    property LastChange: TPropertyChange read FLastChange;
    /// <summary>The control or parent that owns this sub-object (the constructor's AOwner).</summary>
    property Owner: TPersistent read FOwner;
    /// <summary>Event called on change.</summary>
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;

implementation

{$REGION 'TProperty'}

constructor TProperty.Create(AOwner: TPersistent);
begin
  inherited Create;

  FOwner := AOwner;
  FLastChange := pcRepaint;
end;

procedure TProperty.Change(AKind: TPropertyChange);
begin
  FLastChange := AKind;
  Changed;   // OnChanged 발화(배치 중이면 지연)
end;

procedure TProperty.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TProperty.Changed;
begin
  if FUpdateCount > 0 then
  begin
    FChangedPending := True;
    Exit;
  end;

  if Assigned(FOnChanged) then
  begin
    FOnChanged(Self);
  end;
end;

procedure TProperty.EndUpdate;
begin
  { 균형이 깨져도 음수로 내려가지 않도록 방어 — 짝 없는 EndUpdate 는 아무것도 알리지 않는다. }
  if FUpdateCount = 0 then
  begin
    Exit;
  end;

  Dec(FUpdateCount);

  { 주의: 묶는 동안 실제로 바뀐 것이 있을 때만 알린다 — 바뀐 것 없는 Begin/End 짝에도 알리면 쓸데없는 다시 그리기·
    다시 읽기와 「수정됨」 표시가 생겼다. }
  if (FUpdateCount = 0) and FChangedPending then
  begin
    FChangedPending := False;
    Changed;
  end;
end;

procedure TProperty.ChangeScale(M, D: Integer);
begin
  // 기본 무동작 — 픽셀 값을 보관하는 서브클래스가 오버라이드한다.
end;

function TProperty.GetOwner: TPersistent;
begin
  Result := FOwner;
end;

function TProperty.ScaleValue(AValue, M, D: Integer): Integer;
begin
  if D = 0 then
  begin
    Exit(AValue);
  end;

  Result := (AValue * M) div D;
end;

{$ENDREGION}

end.
