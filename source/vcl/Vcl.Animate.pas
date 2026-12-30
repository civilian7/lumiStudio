/// <summary>
///   Animation code helper: moves a property in one line.
/// </summary>
/// <remarks>
///   <para>The engine (<c>Vcl.AnimEngine</c>) drives the time and this unit takes "what to change and how". The
///   target property is given by name and must be <c>published</c> (found by RTTI).</para>
///
///   <code>
///   TAnimate.Byte_(Panel1, 'Opacity', 0, 200, ekOutCubic);      // fade out slowly
///   TAnimate.Color(Btn1, 'Color', clRed, 150);                  // color transition
///   TAnimate.Int(Panel1, 'Height', 0, 250, ekInOutCubic);       // collapse
///   TAnimate.Run(Self, 300, ekOutBack,                          // compute yourself
///     procedure(AProgress: Single)
///     begin
///       FScale := LerpSingle(1.0, 1.2, AProgress);
///     end);
///   </code>
///
///   <para>Warning: the start value is the current value. It goes from the property value at the time of the
///   call to the target: calling again while running continues from the visible position to the new target, so
///   moving the mouse in and out quickly does not jump (the previous animation on the same target and property is
///   cancelled automatically).</para>
///
///   <para>Warning: "reduce motion" is handled by the engine: this unit need not care, and in that case the
///   target value is applied at once.</para>
/// </remarks>
unit Vcl.Animate;

interface

{$REGION 'uses'}
uses
  System.SysUtils,   { Exception: exception class declaration }
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.AnimTypes,
  Vcl.AnimEngine;
{$ENDREGION}

resourcestring
  SAnimPropIntNotFound = 'published 정수 프로퍼티를 찾지 못했습니다: %s.%s';
  SAnimPropByteNotFound = 'published 바이트 프로퍼티를 찾지 못했습니다: %s.%s';
  SAnimPropColorNotFound = 'published 색 프로퍼티를 찾지 못했습니다: %s.%s';
  SAnimPropFloatNotFound = 'published 실수 프로퍼티를 찾지 못했습니다: %s.%s';

type
  /// <summary>One step of a sequence. See <see cref="TAnimate.Sequence"/>.</summary>
  TAnimSeqStep = record
    /// <summary>Time for this step (milliseconds).</summary>
    DurationMs: Integer;
    /// <summary>Easing of this step.</summary>
    Ease: TEaseKind;
    /// <summary>What this step drives. The progress is 0..1 within this step.</summary>
    OnStep: TAnimStepProc;
  end;

  /// <summary>Property animation entry point (all class methods).</summary>
  TAnimate = class
  private
    /// <summary>Checks that the target and property are usable. False otherwise.</summary>
    class function  CheckProp(ATarget: TComponent; const APropName: string): Boolean; static;
    /// <summary>Removes the previous animation on the same target and property.</summary>
    class procedure CancelSame(ATarget: TComponent; const APropName: string); static;
    /// <summary>Registers this target and property combination (so the next call can cancel it).</summary>
    class procedure Register(ATarget: TComponent; const APropName: string;
      AHandle: TAnimHandle); static;
  public
    /// <summary>Moves an integer property to the target value (Left/Top/Width/Height and so on).</summary>
    /// <param name="ATarget">Target. Cancelled automatically when destroyed.</param>
    /// <param name="APropName">Published integer property name.</param>
    /// <param name="ATo">Target value.</param>
    /// <param name="ADurationMs">Duration (milliseconds).</param>
    /// <param name="AEase">Easing curve.</param>
    /// <param name="AOnDone">Called when finished (optional).</param>
    /// <returns>Handle. 0 if completed immediately.</returns>
    /// <exception cref="EAnimatePropertyError">When the property is not found or its kind does not match.</exception>
    class function Int(ATarget: TComponent; const APropName: string; ATo: Integer;
      ADurationMs: Integer; AEase: TEaseKind = ekOutCubic;
      const AOnDone: TAnimDoneProc = nil): TAnimHandle; overload; static;

    /// <summary>Interpolates from the current integer value to the target and applies it rounded; loop, ping-pong and
///   delay can be specified.</summary>
    class function Int(ATarget: TComponent; const APropName: string; ATo: Integer;
      ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc;
      const AOptions: TAnimOptions): TAnimHandle; overload; static;

    /// <summary>Moves a byte property (<c>Opacity</c> and so on).</summary>
    /// <remarks>Named <c>Byte_</c> because <c>Byte</c> is a reserved type name.</remarks>
    class function Byte_(ATarget: TComponent; const APropName: string; ATo: System.Byte;
      ADurationMs: Integer; AEase: TEaseKind = ekOutCubic;
      const AOnDone: TAnimDoneProc = nil): TAnimHandle; overload; static;

    /// <summary>Interpolates from the current byte value to the target, clamped to 0..255; loop, ping-pong and delay can
///   be specified.</summary>
    class function Byte_(ATarget: TComponent; const APropName: string; ATo: System.Byte;
      ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc;
      const AOptions: TAnimOptions): TAnimHandle; overload; static;

    /// <summary>Moves a color property.</summary>
    /// <remarks>System colors (<c>clBtnFace</c> and so on) are resolved to actual RGB before mixing.</remarks>
    class function Color(ATarget: TComponent; const APropName: string; ATo: TColor;
      ADurationMs: Integer; AEase: TEaseKind = ekOutCubic;
      const AOnDone: TAnimDoneProc = nil): TAnimHandle; overload; static;

    /// <summary>Interpolates the current color and target color per RGB channel; loop, ping-pong and delay can be
///   specified.</summary>
    class function Color(ATarget: TComponent; const APropName: string; ATo: TColor;
      ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc;
      const AOptions: TAnimOptions): TAnimHandle; overload; static;

    /// <summary>Moves a floating point property.</summary>
    class function Float(ATarget: TComponent; const APropName: string; ATo: Single;
      ADurationMs: Integer; AEase: TEaseKind = ekOutCubic;
      const AOnDone: TAnimDoneProc = nil): TAnimHandle; overload; static;

    /// <summary>Interpolates from the current float value to the target; loop, ping-pong and delay can be
///   specified.</summary>
    class function Float(ATarget: TComponent; const APropName: string; ATo: Single;
      ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc;
      const AOptions: TAnimOptions): TAnimHandle; overload; static;

    /// <summary>
    ///   Computes yourself instead of a property. Receives only the progress and can do anything.
    /// </summary>
    /// <param name="ATarget">Target (for lifetime tracking and repainting). nil is allowed.</param>
    /// <param name="ADurationMs">Duration (milliseconds).</param>
    /// <param name="AEase">Easing curve.</param>
    /// <param name="AOnStep">Progress (0..1) every frame.</param>
    /// <param name="AOnDone">Called when finished (optional).</param>
    /// <param name="ADelayMs">Wait before starting.</param>
    class function Run(ATarget: TComponent; ADurationMs: Integer; AEase: TEaseKind;
      const AOnStep: TAnimStepProc; const AOnDone: TAnimDoneProc = nil;
      ADelayMs: Integer = 0): TAnimHandle; overload; static;

    /// <summary>
    ///   Runs with options (loop, ping-pong, delay).
    /// </summary>
    /// <param name="AOptions">Make with <c>TAnimOptions.Default</c> and change only what is needed.</param>
    /// <remarks>
    ///   Warning: a loop does not end by itself: it must be stopped with <see cref="Stop"/>, and the
    ///   completion callback is not called either. You must keep the handle or be able to stop per target.
    /// </remarks>
    class function Run(ATarget: TComponent; ADurationMs: Integer; AEase: TEaseKind;
      const AOnStep: TAnimStepProc; const AOnDone: TAnimDoneProc;
      const AOptions: TAnimOptions): TAnimHandle; overload; static;

    /// <summary>
    ///   Runs several steps in sequence: each step's start time is computed as an accumulated delay.
    /// </summary>
    /// <param name="ATarget">Target (for lifetime watching and invalidation).</param>
    /// <param name="ASteps">Steps. The next one follows when the previous one ends.</param>
    /// <param name="AOnDone">Called once when the last step ends.</param>
    /// <returns>Handle per step. Used when individual cancellation is needed (usually <see cref="Stop"/> is
    ///   enough).</returns>
    /// <remarks>
    ///   <para>Warning: steps do not wait for each other: each runs on its own with the delay computed at the
    ///   start. So cancelling only one step in the middle still lets later steps start on schedule. To stop all, use
    ///   per-target cancellation with <see cref="Stop"/>.</para>
    ///
    ///   <para>To run them simultaneously (in parallel), just call <see cref="Run"/> several times: no separate
    ///   bundling function was provided.</para>
    /// </remarks>
    class function Sequence(ATarget: TComponent; const ASteps: TArray<TAnimSeqStep>;
      const AOnDone: TAnimDoneProc = nil): TArray<TAnimHandle>; static;

    /// <summary>Cancels all animations on the target (keeps the current look).</summary>
    class procedure Stop(ATarget: TComponent); static;

    /// <summary>Sends the target's animations to their end state at once.</summary>
    class procedure Finish(ATarget: TComponent); static;

    /// <summary>Whether there is an animation in progress on the target.</summary>
    class function IsAnimating(ATarget: TComponent): Boolean; static;
  end;

  /// <summary>When the property is not found or its kind does not match.</summary>
  EAnimatePropertyError = class(Exception);

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.TypInfo,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>"어느 대상의 어느 프로퍼티"를 가리키는 열쇠.</summary>
  TAnimPropKey = record
    Target: TComponent;
    Prop: string;
  end;

var
  { 같은 대상·프로퍼티를 다시 애니메이션할 때 이전 것을 끊기 위한 표.
    주의: 엔진에 두지 않은 이유 — 엔진은 "프로퍼티" 개념을 모른다(콜백만 안다). }
  GActive: TDictionary<string, TAnimHandle> = nil;

/// <summary>표에 쓸 열쇠 문자열.</summary>
function MakeKey(ATarget: TComponent; const APropName: string): string;
begin
  Result := Format('%p|%s', [Pointer(ATarget), LowerCase(APropName)]);
end;

{$REGION 'TAnimate'}

class function TAnimate.CheckProp(ATarget: TComponent; const APropName: string): Boolean;
begin
  Result := False;

  if (ATarget = nil) or (APropName = '') then
  begin
    Exit;
  end;

  Result := IsPublishedProp(ATarget, APropName);
end;

class procedure TAnimate.CancelSame(ATarget: TComponent; const APropName: string);
begin
  if GActive = nil then
  begin
    Exit;
  end;

  var LKey := MakeKey(ATarget, APropName);

  var LHandle: TAnimHandle;
  if GActive.TryGetValue(LKey, LHandle) then
  begin
    TAnimEngine.Cancel(LHandle);
    GActive.Remove(LKey);
  end;
end;

class procedure TAnimate.Register(ATarget: TComponent; const APropName: string;
  AHandle: TAnimHandle);
begin
  if AHandle = 0 then
  begin
    Exit;
  end;

  if GActive = nil then
  begin
    GActive := TDictionary<string, TAnimHandle>.Create;
  end;

  { 주의: 끝난 애니메이션은 스스로 표에서 빠지지 않는다 — 그대로 두면 앱이 도는 내내 쌓인다.
    엔진에 도는 것이 방금 시작한 이것 하나뿐이면 표의 나머지는 전부 끝난 것이므로 비운다. }
  if (GActive.Count > 0) and (TAnimEngine.ActiveCount <= 1) then
  begin
    GActive.Clear;
  end;

  GActive.AddOrSetValue(MakeKey(ATarget, APropName), AHandle);
end;

class function TAnimate.Int(ATarget: TComponent; const APropName: string; ATo: Integer;
  ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc): TAnimHandle;
begin
  Result := Int(ATarget, APropName, ATo, ADurationMs, AEase, AOnDone, TAnimOptions.Default);
end;

class function TAnimate.Int(ATarget: TComponent; const APropName: string; ATo: Integer;
  ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc;
  const AOptions: TAnimOptions): TAnimHandle;
begin
  if not CheckProp(ATarget, APropName) then
  begin
    raise EAnimatePropertyError.Create(
      SRes(@SAnimPropIntNotFound, [ATarget.ClassName, APropName]));
  end;

  CancelSame(ATarget, APropName);

  { 주의: 지금 보이는 값에서 출발한다 — 진행 중에 다시 불려도 튀지 않는다. }
  var LFrom := GetOrdProp(ATarget, APropName);
  var LTarget := ATarget;
  var LProp := APropName;

  Result := TAnimEngine.Start(ATarget, ADurationMs, AEase,
    procedure(AProgress: Single)
    begin
      SetOrdProp(LTarget, LProp, LerpInt(LFrom, ATo, AProgress));
    end,
    AOnDone, AOptions);

  Register(ATarget, APropName, Result);
end;

class function TAnimate.Byte_(ATarget: TComponent; const APropName: string;
  ATo: System.Byte; ADurationMs: Integer; AEase: TEaseKind;
  const AOnDone: TAnimDoneProc): TAnimHandle;
begin
  Result := Byte_(ATarget, APropName, ATo, ADurationMs, AEase, AOnDone, TAnimOptions.Default);
end;

class function TAnimate.Byte_(ATarget: TComponent; const APropName: string;
  ATo: System.Byte; ADurationMs: Integer; AEase: TEaseKind;
  const AOnDone: TAnimDoneProc; const AOptions: TAnimOptions): TAnimHandle;
begin
  if not CheckProp(ATarget, APropName) then
  begin
    raise EAnimatePropertyError.Create(
      SRes(@SAnimPropByteNotFound, [ATarget.ClassName, APropName]));
  end;

  CancelSame(ATarget, APropName);

  var LFrom := System.Byte(GetOrdProp(ATarget, APropName));
  var LTarget := ATarget;
  var LProp := APropName;

  Result := TAnimEngine.Start(ATarget, ADurationMs, AEase,
    procedure(AProgress: Single)
    begin
      SetOrdProp(LTarget, LProp, LerpByte(LFrom, ATo, AProgress));
    end,
    AOnDone, AOptions);

  Register(ATarget, APropName, Result);
end;

class function TAnimate.Color(ATarget: TComponent; const APropName: string; ATo: TColor;
  ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc): TAnimHandle;
begin
  Result := Color(ATarget, APropName, ATo, ADurationMs, AEase, AOnDone, TAnimOptions.Default);
end;

class function TAnimate.Color(ATarget: TComponent; const APropName: string; ATo: TColor;
  ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc;
  const AOptions: TAnimOptions): TAnimHandle;
begin
  if not CheckProp(ATarget, APropName) then
  begin
    raise EAnimatePropertyError.Create(
      SRes(@SAnimPropColorNotFound, [ATarget.ClassName, APropName]));
  end;

  CancelSame(ATarget, APropName);

  var LFrom := TColor(GetOrdProp(ATarget, APropName));
  var LTarget := ATarget;
  var LProp := APropName;

  Result := TAnimEngine.Start(ATarget, ADurationMs, AEase,
    procedure(AProgress: Single)
    begin
      SetOrdProp(LTarget, LProp, LerpColor(LFrom, ATo, AProgress));
    end,
    AOnDone, AOptions);

  Register(ATarget, APropName, Result);
end;

class function TAnimate.Float(ATarget: TComponent; const APropName: string; ATo: Single;
  ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc): TAnimHandle;
begin
  Result := Float(ATarget, APropName, ATo, ADurationMs, AEase, AOnDone, TAnimOptions.Default);
end;

class function TAnimate.Float(ATarget: TComponent; const APropName: string; ATo: Single;
  ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc;
  const AOptions: TAnimOptions): TAnimHandle;
begin
  if not CheckProp(ATarget, APropName) then
  begin
    raise EAnimatePropertyError.Create(
      SRes(@SAnimPropFloatNotFound, [ATarget.ClassName, APropName]));
  end;

  CancelSame(ATarget, APropName);

  var LFrom := GetFloatProp(ATarget, APropName);
  var LTarget := ATarget;
  var LProp := APropName;

  Result := TAnimEngine.Start(ATarget, ADurationMs, AEase,
    procedure(AProgress: Single)
    begin
      SetFloatProp(LTarget, LProp, LerpSingle(LFrom, ATo, AProgress));
    end,
    AOnDone, AOptions);

  Register(ATarget, APropName, Result);
end;

class function TAnimate.Run(ATarget: TComponent; ADurationMs: Integer; AEase: TEaseKind;
  const AOnStep: TAnimStepProc; const AOnDone: TAnimDoneProc;
  ADelayMs: Integer): TAnimHandle;
begin
  Result := TAnimEngine.Start(ATarget, ADurationMs, AEase, AOnStep, AOnDone, ADelayMs);
end;

class function TAnimate.Run(ATarget: TComponent; ADurationMs: Integer; AEase: TEaseKind;
  const AOnStep: TAnimStepProc; const AOnDone: TAnimDoneProc;
  const AOptions: TAnimOptions): TAnimHandle;
begin
  Result := TAnimEngine.Start(ATarget, ADurationMs, AEase, AOnStep, AOnDone, AOptions);
end;

class function TAnimate.Sequence(ATarget: TComponent; const ASteps: TArray<TAnimSeqStep>;
  const AOnDone: TAnimDoneProc): TArray<TAnimHandle>;
var
  LDone: TAnimDoneProc;
begin
  SetLength(Result, Length(ASteps));
  if Length(ASteps) = 0 then
  begin
    { 단계가 없으면 곧바로 끝난 것으로 본다 — 호출부가 결과를 기다리다 멈추면 안 된다. }
    if Assigned(AOnDone) then
    begin
      AOnDone();
    end;

    Exit;
  end;

  var LAt := 0;
  for var I := 0 to High(ASteps) do
  begin
    LDone := nil;
    if I = High(ASteps) then
    begin
      LDone := AOnDone;
    end;

    var LOpt := TAnimOptions.Default;
    LOpt.DelayMs := LAt;

    Result[I] := TAnimEngine.Start(ATarget, ASteps[I].DurationMs, ASteps[I].Ease,
      ASteps[I].OnStep, LDone, LOpt);

    Inc(LAt, ASteps[I].DurationMs);
  end;
end;

class procedure TAnimate.Stop(ATarget: TComponent);
begin
  TAnimEngine.CancelFor(ATarget);
end;

class procedure TAnimate.Finish(ATarget: TComponent);
begin
  TAnimEngine.FinishFor(ATarget);
end;

class function TAnimate.IsAnimating(ATarget: TComponent): Boolean;
begin
  Result := TAnimEngine.IsAnimating(ATarget);
end;

{$ENDREGION}

var
  AnimateResStrings: array[0..3] of TResStringItem;

initialization
  AnimateResStrings[0].Res := @SAnimPropIntNotFound; AnimateResStrings[0].Name := 'SAnimPropIntNotFound';
  AnimateResStrings[1].Res := @SAnimPropByteNotFound; AnimateResStrings[1].Name := 'SAnimPropByteNotFound';
  AnimateResStrings[2].Res := @SAnimPropColorNotFound; AnimateResStrings[2].Name := 'SAnimPropColorNotFound';
  AnimateResStrings[3].Res := @SAnimPropFloatNotFound; AnimateResStrings[3].Name := 'SAnimPropFloatNotFound';
  RegisterLangStrings('Vcl.Animate', AnimateResStrings);

finalization
  FreeAndNil(GActive);
  UnregisterLangStrings(AnimateResStrings);

end.
