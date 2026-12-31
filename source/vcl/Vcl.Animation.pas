/// <summary>
///   Animation component placed in the designer.
/// </summary>
/// <remarks>
///   <para>When calling from code, <c>Vcl.Animate</c> is simpler. Use this unit when you want to set the target and
///   property in the form designer and just call <c>Start</c>.</para>
///
///   <para>Warning: it is not attached as a child of a control like in FMX. VCL component ownership is per
///   form, so hanging components under controls is not natural. Instead it is put on the form and points at the
///   target with <see cref="TCustomAnimation.Target"/>: the same VCL idiom as <c>TActionList</c> and
///   <c>TImageList</c>.</para>
///
///   <code>
///   FloatAnimation1.Target := Panel1;
///   FloatAnimation1.PropertyName := 'Opacity';
///   FloatAnimation1.StopValue := 0;
///   FloatAnimation1.Start;
///   </code>
/// </remarks>
unit Vcl.Animation;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Vcl.Color,
  Vcl.AnimTypes,
  Vcl.AnimEngine;
{$ENDREGION}

type
  /// <summary>Common base of animation components.</summary>
  TCustomAnimation = class(TComponent)
  private
    FAutoReverse: Boolean;
    FDelay: Integer;
    FDuration: Integer;
    FEase: TEaseKind;
    FLoop: Boolean;
    FEnabled: Boolean;
    FHandle: TAnimHandle;
    { Increments on each call of Start: tells whether OnFinish restarted during the start. }
    FStartSerial: Integer;
    FPropertyName: string;
    FTarget: TComponent;

    FOnFinish: TNotifyEvent;
    FOnStart: TNotifyEvent;

    procedure SetTarget(AValue: TComponent);
  protected
    /// <summary>Sets up the actual animation. Descendants implement it for their value kind.</summary>
    /// <returns>Engine handle. 0 if completed immediately.</returns>
    function  DoStart: TAnimHandle; virtual; abstract;
    /// <summary>Drops the reference when the target goes away.</summary>
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;

    property Handle: TAnimHandle read FHandle;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Starts the animation.</summary>
    /// <remarks>
    ///   Does nothing if <see cref="Enabled"/> is False or the target or property is empty. If already running, it
    ///   starts anew from the current value.
    /// </remarks>
    procedure Start;

    /// <summary>Stops if running (keeps the current look).</summary>
    procedure Stop;

    /// <summary>Whether it is running.</summary>
    function IsRunning: Boolean;
  protected
    /// <summary>Moves this component's settings into engine options.</summary>
    function  BuildOptions: TAnimOptions;
  published
    /// <summary>When finished, goes back once in reverse. Used with Loop, it repeats the round trip.</summary>
    property AutoReverse: Boolean read FAutoReverse write FAutoReverse default False;
    /// <summary>Wait before starting (milliseconds).</summary>
    property Delay: Integer read FDelay write FDelay default 0;
    /// <summary>
    ///   Starts over when finished: does not stop by itself (must be cut with Stop, and OnFinish is not raised
    ///   either).
    /// </summary>
    property Loop: Boolean read FLoop write FLoop default False;
    /// <summary>Duration (milliseconds).</summary>
    property Duration: Integer read FDuration write FDuration default 250;
    /// <summary>Easing curve.</summary>
    property Ease: TEaseKind read FEase write FEase default ekOutCubic;
    /// <summary>If False, <see cref="Start"/> does nothing.</summary>
    property Enabled: Boolean read FEnabled write FEnabled default True;
    /// <summary>Property name to move. Must be a <c>published</c> property of the target.</summary>
    property PropertyName: string read FPropertyName write FPropertyName;
    /// <summary>Target component. When destroyed the reference is cut and the animation stops too.</summary>
    property Target: TComponent read FTarget write SetTarget;

    /// <summary>Raised when finished.</summary>
    property OnFinish: TNotifyEvent read FOnFinish write FOnFinish;
    /// <summary>Raised when starting.</summary>
    property OnStart: TNotifyEvent read FOnStart write FOnStart;
  end;

  /// <summary>Integer property animation (Left, Top, Width, Height and so on).</summary>
  [ComponentPlatforms(pfidWindows)]
  TIntAnimation = class(TCustomAnimation)
  private
    FStopValue: Integer;
  protected
    function DoStart: TAnimHandle; override;
  published
    /// <summary>Target value. The start value is the current value at start time.</summary>
    property StopValue: Integer read FStopValue write FStopValue default 0;
  end;

  /// <summary>Byte property animation (<c>Opacity</c> and so on).</summary>
  [ComponentPlatforms(pfidWindows)]
  TByteAnimation = class(TCustomAnimation)
  private
    FStopValue: Byte;
  protected
    function DoStart: TAnimHandle; override;
  published
    /// <summary>Target value (0..255). The start value is the current value at start time.</summary>
    property StopValue: Byte read FStopValue write FStopValue default 0;
  end;

  /// <summary>Color property animation.</summary>
  [ComponentPlatforms(pfidWindows)]
  TColorAnimation = class(TCustomAnimation)
  private
    FStopValue: TColor;
  protected
    function DoStart: TAnimHandle; override;
  public
    /// <summary>Creates it with the target color left at the declared default (clNone).</summary>
    /// <param name="AOwner">Owner.</param>
    /// <remarks>
    ///   Warning: the default is declared as clNone, so that value is not written to the form file: unless the constructor sets
    ///   it, a value set to clNone comes back as 0 (black) when read.
    /// </remarks>
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>Target color. The start color is the current value at start time.</summary>
    property StopValue: TColor read FStopValue write FStopValue default clNone;
  end;

  /// <summary>Floating point property animation.</summary>
  [ComponentPlatforms(pfidWindows)]
  TFloatAnimation = class(TCustomAnimation)
  private
    FStopValue: Single;
  protected
    function DoStart: TAnimHandle; override;
  published
    /// <summary>Target value. The start value is the current value at start time.</summary>
    property StopValue: Single read FStopValue write FStopValue;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Animate;
{$ENDREGION}

{$REGION 'TCustomAnimation'}

constructor TCustomAnimation.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FDuration := 250;
  FEase := ekOutCubic;
  FEnabled := True;
end;

destructor TCustomAnimation.Destroy;
begin
  Stop;

  inherited;
end;

procedure TCustomAnimation.SetTarget(AValue: TComponent);
begin
  if FTarget = AValue then
  begin
    Exit;
  end;

  { 이전 대상의 통지 구독을 끊고 새 대상을 구독한다. }
  if Assigned(FTarget) then
  begin
    FTarget.RemoveFreeNotification(Self);
  end;

  FTarget := AValue;

  if Assigned(FTarget) then
  begin
    FTarget.FreeNotification(Self);
  end;
end;

procedure TCustomAnimation.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);

  if (Operation = opRemove) and (AComponent = FTarget) then
  begin
    { 엔진도 스스로 취소하지만, 여기서 참조를 끊어 두어야 이후 Start 가 유령을 겨냥하지 않는다. }
    FTarget := nil;
    FHandle := 0;
  end;
end;

procedure TCustomAnimation.Start;
begin
  if not FEnabled or (FTarget = nil) or (FPropertyName = '') then
  begin
    Exit;
  end;

  Stop;

  if Assigned(FOnStart) then
  begin
    FOnStart(Self);
  end;

  { 주의: 애니메이션을 하지 않는 경우(길이 0·엔진 꺼짐·움직임 줄이기) 엔진은 DoStart 안에서 바로 끝을 알린다 — 그
    OnFinish 가 다시 Start 하면 안쪽이 받은 진짜 손잡이를 바깥의 0 이 덮어, Stop·해제로 멈출 수 없는 트랙이 남았다. }
  Inc(FStartSerial);
  var LSerial := FStartSerial;
  var LHandle := DoStart;
  if FStartSerial = LSerial then
  begin
    FHandle := LHandle;
  end;
end;

procedure TCustomAnimation.Stop;
begin
  if FHandle = 0 then
  begin
    Exit;
  end;

  TAnimEngine.Cancel(FHandle);
  FHandle := 0;
end;

function TCustomAnimation.IsRunning: Boolean;
begin
  { 주의: 대상 단위로 묻지 않는다 — 같은 대상·프로퍼티의 다른 애니메이션이 시작하며 이 트랙을 취소해도(콜백 없음)
    그쪽이 도는 동안 True 였다. }
  Result := TAnimEngine.IsActive(FHandle);
end;

function TCustomAnimation.BuildOptions: TAnimOptions;
begin
  Result := TAnimOptions.Default;
  Result.DelayMs := FDelay;
  Result.Loop := FLoop;
  Result.AutoReverse := FAutoReverse;
end;

{$ENDREGION}

{$REGION '값 종류별'}

function TIntAnimation.DoStart: TAnimHandle;
begin
  var LSelf := Self;
  Result := TAnimate.Int(Target, PropertyName, FStopValue, Duration, Ease,
    procedure
    begin
      LSelf.FHandle := 0;
      if Assigned(LSelf.FOnFinish) then
      begin
        LSelf.FOnFinish(LSelf);
      end;
    end,
    BuildOptions);
end;

function TByteAnimation.DoStart: TAnimHandle;
begin
  var LSelf := Self;
  Result := TAnimate.Byte_(Target, PropertyName, FStopValue, Duration, Ease,
    procedure
    begin
      LSelf.FHandle := 0;
      if Assigned(LSelf.FOnFinish) then
      begin
        LSelf.FOnFinish(LSelf);
      end;
    end,
    BuildOptions);
end;

constructor TColorAnimation.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FStopValue := clNone;
end;

function TColorAnimation.DoStart: TAnimHandle;
begin
  var LSelf := Self;
  Result := TAnimate.Color(Target, PropertyName, FStopValue, Duration, Ease,
    procedure
    begin
      LSelf.FHandle := 0;
      if Assigned(LSelf.FOnFinish) then
      begin
        LSelf.FOnFinish(LSelf);
      end;
    end,
    BuildOptions);
end;

function TFloatAnimation.DoStart: TAnimHandle;
begin
  var LSelf := Self;
  Result := TAnimate.Float(Target, PropertyName, FStopValue, Duration, Ease,
    procedure
    begin
      LSelf.FHandle := 0;
      if Assigned(LSelf.FOnFinish) then
      begin
        LSelf.FOnFinish(LSelf);
      end;
    end,
    BuildOptions);
end;

{$ENDREGION}

end.
