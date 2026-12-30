/// <summary>
///   General command router. TDictionary based string key → handler mapping.
/// </summary>
unit System.Router;

interface

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>
  ///   General command router
  /// </summary>
  /// <typeparam name="T">Handler type (reference to procedure/function)</typeparam>
  TRouter<T> = class
  private
    FRoutes: TDictionary<string, T>;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   Registers a command handler.
    /// </summary>
    /// <param name="ACommand">
    ///   Command name
    /// </param>
    /// <param name="AHandler">
    ///   Handler
    /// </param>
    procedure Add(const ACommand: string; const AHandler: T);
    /// <summary>
    ///   Number of registered commands
    /// </summary>
    function Count: Integer;
    /// <summary>
    ///   Looks up a command handler.
    /// </summary>
    /// <param name="ACommand">
    ///   Command name
    /// </param>
    /// <param name="AHandler">
    ///   Handler found (output)
    /// </param>
    /// <returns>
    ///   Whether the handler exists
    /// </returns>
    function TryGet(const ACommand: string; out AHandler: T): Boolean;
  end;

implementation

{$REGION 'TRouter<T>'}
constructor TRouter<T>.Create;
begin
  inherited Create;

  FRoutes := TDictionary<string, T>.Create;
end;

destructor TRouter<T>.Destroy;
begin
  FRoutes.Clear;
  FRoutes.Free;

  inherited;
end;

procedure TRouter<T>.Add(const ACommand: string; const AHandler: T);
begin
  { AddOrSetValue — 서브클래스가 같은 명령을 재등록(override)할 수 있도록 허용.
    TDictionary.Add 는 중복 키 시 예외 → 이후 Add 호출 전체가 건너뛰어지는 버그 방지. }
  FRoutes.AddOrSetValue(ACommand, AHandler);
end;

function TRouter<T>.Count: Integer;
begin
  Result := FRoutes.Count;
end;

function TRouter<T>.TryGet(const ACommand: string; out AHandler: T): Boolean;
begin
  Result := FRoutes.TryGetValue(ACommand, AHandler);
end;
{$ENDREGION}

end.
