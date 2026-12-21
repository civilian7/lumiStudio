/// <summary>
///   애니메이션 <b>코드 헬퍼</b> — 한 줄로 프로퍼티를 움직입니다.
/// </summary>
/// <remarks>
///   <para>엔진(<c>Vcl.AnimEngine</c>)이 시간을 굴리고, 이 유닛이 "무엇을 어떻게 바꿀지"를 맡는다.
///   대상 프로퍼티는 이름으로 지정하며 <c>published</c> 여야 한다(RTTI 로 찾는다).</para>
///
///   <code>
///   TAnimate.Byte_(Panel1, 'Opacity', 0, 200, ekOutCubic);      // 서서히 사라짐
///   TAnimate.Color(Btn1, 'Color', clRed, 150);                  // 색 전환
///   TAnimate.Int(Panel1, 'Height', 0, 250, ekInOutCubic);       // 접기
///   TAnimate.Run(Self, 300, ekOutBack,                          // 직접 계산
///     procedure(AProgress: Single)
///     begin
///       FScale := SCLerpSingle(1.0, 1.2, AProgress);
///     end);
///   </code>
///
///   <para>주의: <b>시작값은 현재값이다.</b> 호출 시점의 프로퍼티 값에서 목표까지 간다 — 진행 중에
///   다시 부르면 <b>지금 보이는 위치에서</b> 새 목표로 이어져, 마우스를 빠르게 들락거려도
///   튀지 않는다(같은 대상·같은 프로퍼티의 이전 애니메이션은 자동으로 취소한다).</para>
///
///   <para>주의: <b>"동작 줄이기"는 엔진이 처리한다</b> — 이 유닛은 신경 쓰지 않아도 되고,
///   그 경우 목표값이 즉시 적용된다.</para>
/// </remarks>
unit Vcl.Animate;

interface

{$REGION 'uses'}
uses
  System.SysUtils,   { Exception — 예외 클래스 선언 }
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
  /// <summary>순차 묶음의 한 단계. <see cref="TAnimate.Sequence"/> 참조.</summary>
  TAnimSeqStep = record
    /// <summary>이 단계에 쓸 시간(밀리초).</summary>
    DurationMs: Integer;
    /// <summary>이 단계의 이징.</summary>
    Ease: TEaseKind;
    /// <summary>이 단계가 굴릴 것. 진행률은 <b>이 단계 안에서</b> 0..1 이다.</summary>
    OnStep: TAnimStepProc;
  end;

  /// <summary>프로퍼티 애니메이션 진입점(전부 클래스 메서드).</summary>
  TAnimate = class
  private
    /// <summary>대상·프로퍼티가 쓸 만한지 확인한다. 아니면 False.</summary>
    class function  CheckProp(ATarget: TComponent; const APropName: string): Boolean; static;
    /// <summary>같은 대상·같은 프로퍼티의 이전 애니메이션을 지운다.</summary>
    class procedure CancelSame(ATarget: TComponent; const APropName: string); static;
    /// <summary>이 대상·프로퍼티 조합을 등록해 둔다(다음 호출이 취소할 수 있도록).</summary>
    class procedure Register(ATarget: TComponent; const APropName: string;
      AHandle: TAnimHandle); static;
  public
    /// <summary>정수 프로퍼티를 목표값까지 움직입니다(Left/Top/Width/Height 등).</summary>
    /// <param name="ATarget">대상. 파괴되면 자동 취소됩니다.</param>
    /// <param name="APropName">published 정수 프로퍼티 이름.</param>
    /// <param name="ATo">목표값.</param>
    /// <param name="ADurationMs">진행 시간(밀리초).</param>
    /// <param name="AEase">이징 곡선.</param>
    /// <param name="AOnDone">끝났을 때 호출(생략 가능).</param>
    /// <returns>손잡이. 즉시 완료됐으면 0.</returns>
    /// <exception cref="EAnimatePropertyError">프로퍼티를 찾지 못하거나 종류가 맞지 않을 때.</exception>
    class function Int(ATarget: TComponent; const APropName: string; ATo: Integer;
      ADurationMs: Integer; AEase: TEaseKind = ekOutCubic;
      const AOnDone: TAnimDoneProc = nil): TAnimHandle; overload; static;

    /// <summary>현재 정수 값에서 목표값으로 보간하고 반올림해 적용하며, 반복·왕복·지연을 지정할 수 있다.</summary>
    class function Int(ATarget: TComponent; const APropName: string; ATo: Integer;
      ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc;
      const AOptions: TAnimOptions): TAnimHandle; overload; static;

    /// <summary>바이트 프로퍼티를 움직입니다(<c>Opacity</c> 등).</summary>
    /// <remarks>이름이 <c>Byte_</c> 인 것은 <c>Byte</c> 가 예약된 타입 이름이기 때문입니다.</remarks>
    class function Byte_(ATarget: TComponent; const APropName: string; ATo: System.Byte;
      ADurationMs: Integer; AEase: TEaseKind = ekOutCubic;
      const AOnDone: TAnimDoneProc = nil): TAnimHandle; overload; static;

    /// <summary>현재 바이트 값에서 목표값으로 보간해 0..255 범위로 제한하며, 반복·왕복·지연을 지정할 수 있다.</summary>
    class function Byte_(ATarget: TComponent; const APropName: string; ATo: System.Byte;
      ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc;
      const AOptions: TAnimOptions): TAnimHandle; overload; static;

    /// <summary>색 프로퍼티를 움직입니다.</summary>
    /// <remarks>시스템 색(<c>clBtnFace</c> 등)은 실제 RGB 로 풀어서 섞습니다.</remarks>
    class function Color(ATarget: TComponent; const APropName: string; ATo: TColor;
      ADurationMs: Integer; AEase: TEaseKind = ekOutCubic;
      const AOnDone: TAnimDoneProc = nil): TAnimHandle; overload; static;

    /// <summary>현재 색과 목표 색을 RGB 채널별로 보간하며, 반복·왕복·지연을 지정할 수 있다.</summary>
    class function Color(ATarget: TComponent; const APropName: string; ATo: TColor;
      ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc;
      const AOptions: TAnimOptions): TAnimHandle; overload; static;

    /// <summary>부동소수 프로퍼티를 움직입니다.</summary>
    class function Float(ATarget: TComponent; const APropName: string; ATo: Single;
      ADurationMs: Integer; AEase: TEaseKind = ekOutCubic;
      const AOnDone: TAnimDoneProc = nil): TAnimHandle; overload; static;

    /// <summary>현재 실수 값에서 목표값으로 보간하며, 반복·왕복·지연을 지정할 수 있다.</summary>
    class function Float(ATarget: TComponent; const APropName: string; ATo: Single;
      ADurationMs: Integer; AEase: TEaseKind; const AOnDone: TAnimDoneProc;
      const AOptions: TAnimOptions): TAnimHandle; overload; static;

    /// <summary>
    ///   프로퍼티 대신 <b>직접 계산</b>합니다. 진행률만 받아 무엇이든 할 수 있습니다.
    /// </summary>
    /// <param name="ATarget">대상(수명 추적·다시 그리기용). nil 도 됩니다.</param>
    /// <param name="ADurationMs">진행 시간(밀리초).</param>
    /// <param name="AEase">이징 곡선.</param>
    /// <param name="AOnStep">매 프레임 진행률(0..1).</param>
    /// <param name="AOnDone">끝났을 때 호출(생략 가능).</param>
    /// <param name="ADelayMs">시작 전 대기.</param>
    class function Run(ATarget: TComponent; ADurationMs: Integer; AEase: TEaseKind;
      const AOnStep: TAnimStepProc; const AOnDone: TAnimDoneProc = nil;
      ADelayMs: Integer = 0): TAnimHandle; overload; static;

    /// <summary>
    ///   옵션(반복·왕복·지연)을 지정해 굴립니다.
    /// </summary>
    /// <param name="AOptions"><c>TAnimOptions.Default</c> 로 만든 뒤 필요한 것만 바꿉니다.</param>
    /// <remarks>
    ///   주의: <b>반복은 스스로 끝나지 않는다</b> — <see cref="Stop"/> 으로 멈춰야 하며 완료
    ///   콜백도 불리지 않는다. 손잡이를 보관하거나 대상 단위로 멈출 수 있어야 한다.
    /// </remarks>
    class function Run(ATarget: TComponent; ADurationMs: Integer; AEase: TEaseKind;
      const AOnStep: TAnimStepProc; const AOnDone: TAnimDoneProc;
      const AOptions: TAnimOptions): TAnimHandle; overload; static;

    /// <summary>
    ///   여러 단계를 <b>차례로</b> 굴립니다 — 각 단계의 시작 시각을 누적 지연으로 계산합니다.
    /// </summary>
    /// <param name="ATarget">대상(수명 감시·무효화 기준).</param>
    /// <param name="ASteps">단계들. 앞 단계가 끝나면 다음이 이어집니다.</param>
    /// <param name="AOnDone">마지막 단계가 끝나면 한 번 호출됩니다.</param>
    /// <returns>단계별 손잡이. 개별 취소가 필요할 때 씁니다(보통은 <see cref="Stop"/> 로 충분).</returns>
    /// <remarks>
    ///   <para>주의: <b>단계들은 서로를 기다리지 않는다</b> — 시작할 때 계산한 지연으로 각자 돈다.
    ///   그래서 중간에 한 단계만 취소해도 뒤 단계는 예정대로 시작한다. 전체를 멈추려면
    ///   <see cref="Stop"/> 으로 대상 단위 취소를 쓴다.</para>
    ///
    ///   <para>동시에 굴리려면(병렬) 그냥 <see cref="Run"/> 을 여러 번 부르면 된다 —
    ///   따로 묶는 함수를 두지 않았다.</para>
    /// </remarks>
    class function Sequence(ATarget: TComponent; const ASteps: TArray<TAnimSeqStep>;
      const AOnDone: TAnimDoneProc = nil): TArray<TAnimHandle>; static;

    /// <summary>대상에 걸린 애니메이션을 모두 취소합니다(현재 모습 유지).</summary>
    class procedure Stop(ATarget: TComponent); static;

    /// <summary>대상의 애니메이션을 끝 상태로 즉시 보냅니다.</summary>
    class procedure Finish(ATarget: TComponent); static;

    /// <summary>대상에 진행 중인 애니메이션이 있는지.</summary>
    class function IsAnimating(ATarget: TComponent): Boolean; static;
  end;

  /// <summary>프로퍼티를 찾지 못했거나 종류가 맞지 않을 때.</summary>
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
      SetOrdProp(LTarget, LProp, SCLerpInt(LFrom, ATo, AProgress));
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
      SetOrdProp(LTarget, LProp, SCLerpByte(LFrom, ATo, AProgress));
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
      SetOrdProp(LTarget, LProp, SCLerpColor(LFrom, ATo, AProgress));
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
      SetFloatProp(LTarget, LProp, SCLerpSingle(LFrom, ATo, AProgress));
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
  SCRegisterResStrings('Vcl.Animate', AnimateResStrings);

finalization
  FreeAndNil(GActive);
  SCUnregisterResStrings(AnimateResStrings);

end.
