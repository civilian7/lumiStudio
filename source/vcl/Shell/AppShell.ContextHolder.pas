unit AppShell.ContextHolder;

/// <summary>A general register/get singleton that registers one interface for the lifetime of the process and lets
/// other units take it out without circular references.</summary>
/// <remarks>
///   Warning: the storage is <c>TContextRegistry</c> (rtl). The <c>class var</c> of a generic class is created
///   <b>separately for each module (exe or BPL) that uses that specialization</b>: a business BPL does not see the
///   value the exe registered, and declaring an alias in a common package gives the same result. So it looks in the one
///   storage per process by the GUID of <c>T</c>, seeing the same value across module boundaries. <c>T</c> <b>must have
///   a GUID</b>. The registry holds a lock, so there is no thread restriction either (the thread safety of the
///   registered object is another matter).
///   New code uses <c>TContextRegistry</c> directly. This class is a thin shell for the existing call shape.
/// </remarks>

interface

type
  TContextHolder<T: IInterface> = class
  public
    // Warning: not static. Get uses Self.ClassName (a metaclass reference), and a static class
    // method has no Self, so compilation would fail. An ordinary class method has Self (the metaclass),
    // so calling it by class name also works correctly.
    /// <summary>Registers the context. Overwrites if one is already registered.</summary>
    class procedure Register(const AInstance: T);
    /// <summary>Unregisters (does nothing if there is none).</summary>
    class procedure Unregister;
    /// <summary>Returns the registered context.</summary>
    /// <exception cref="Exception">Raised if nothing has been registered yet</exception>
    class function Get: T;
    /// <summary>Checks whether registered, without exceptions.</summary>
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
