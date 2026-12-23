unit AppShell.ContextHolder;

/// <summary>인터페이스 하나를 프로세스 수명 동안 등록해두고, 순환 참조 없이 다른 유닛에서
/// 꺼내 쓰는 범용 register/get 싱글턴.</summary>
/// <remarks>
///   주의: 저장소는 <c>TContextRegistry</c>(rtl)다. 제네릭 클래스의 <c>class var</c> 는
///   <b>그 특수화를 쓰는 모듈(exe·BPL)마다 따로</b> 생긴다 — exe 가 등록한 값을 업무 BPL 이 못 보고,
///   공용 패키지에 별칭을 선언해도 같다. 그래서 <c>T</c> 의 GUID 로 프로세스에 하나뿐인 저장소를
///   보아 모듈 경계를 넘어 같은 값을 본다. <c>T</c> 에는 <b>GUID 가 있어야</b> 한다.
///   레지스트리가 락을 쥐므로 스레드 제약도 없다(등록된 객체의 스레드 안전성은 별개).
///   새 코드는 <c>TContextRegistry</c> 를 직접 쓴다. 이 클래스는 기존 호출 모양을 위한 얇은 껍데기다.
/// </remarks>

interface

type
  TContextHolder<T: IInterface> = class
  public
    // 주의: static 아님. Get 이 Self.ClassName(메타클래스 참조)을 쓰는데 정적 클래스
    // 메서드에는 Self 가 없어 컴파일 실패한다. 일반 class 메서드는 Self(메타클래스)를
    // 가지므로 클래스명으로 호출해도 정상 동작한다.
    /// <summary>컨텍스트를 등록한다. 이미 등록되어 있으면 덮어쓴다.</summary>
    class procedure Register(const AInstance: T);
    /// <summary>등록을 해제한다(없으면 아무 일도 하지 않는다).</summary>
    class procedure Unregister;
    /// <summary>등록된 컨텍스트를 반환한다.</summary>
    /// <exception cref="Exception">아직 아무것도 등록되지 않았으면 발생</exception>
    class function Get: T;
    /// <summary>등록 여부를 예외 없이 확인한다.</summary>
    class function TryGet(out AInstance: T): Boolean;
  end;

resourcestring
  SContextHolder_01 = '%s: 컨텍스트가 등록되지 않았습니다.';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.ContextRegistry,
  System.Lang;
{$ENDREGION}


class procedure TContextHolder<T>.Register(const AInstance: T);
begin
  TContextRegistry.Register<T>(AInstance);
end;

class procedure TContextHolder<T>.Unregister;
begin
  TContextRegistry.Unregister<T>;
end;

class function TContextHolder<T>.Get: T;
begin
  if not TryGet(Result) then
  begin
    raise Exception.CreateFmt(SRes(@SContextHolder_01), [Self.ClassName]);
  end;
end;

class function TContextHolder<T>.TryGet(out AInstance: T): Boolean;
begin
  Result := TContextRegistry.TryGet<T>(AInstance);
end;

var
  ContextHolderResStrings: array[0..0] of TResStringItem;

initialization
  ContextHolderResStrings[0].Res := @SContextHolder_01; ContextHolderResStrings[0].Name := 'SContextHolder_01';
  RegisterLangStrings('AppShell.ContextHolder', ContextHolderResStrings);

finalization
  UnregisterLangStrings(ContextHolderResStrings);

end.
