/// <summary>
///   <c>Before</c> unloading a BPL, finds and cleans up live VCL objects whose class is in that BPL (residue).
/// </summary>
/// <remarks>
///   Warning: why: in a run-time package (dcc64 37.0), if <c>UnloadPackage</c> is done without closing a form made by
///   a business BPL, the form stays owned by Application and is destroyed <c>at process exit</c>, using an unloaded
///   VMT (exit code <c>0xC0000005</c>). <c>TModulePackage</c> tracks only the forms it made with <c>CreateForm</c>, so
///   it misses popups, data modules and frames made directly by business code.
///
///   Where it looks: <c>Screen.Forms</c>, <c>Screen.DataModules</c>, what <c>Application</c> owns, and the ownership
///   tree (<c>Components</c>) of all of them: business frames inserted in the main form are caught too.
///   Judgment: whether the object's class (VMT) is inside that module (<c>FindHInstance</c>).
///   Cleanup: frees one at a time from <c>the topmost</c> objects whose owner is not the same module, and searches
///   again each time (what is freed first may free other residue with it, so a list taken in advance is not trusted).
///
///   Warning: call it <c>before unloading</c>. After unloading, merely reading a VMT dies: checking pointers after
///   unload is handled by <c>SCPlugin.BplCheck</c>.
///   Warning: main thread only (VCL). Given the exe itself (<c>MainInstance</c>) it does nothing: it is a module that
///   cannot be unloaded, and in a statically linked exe even VCL classes are that module, so everything would look
///   like residue.
/// </remarks>
unit Vcl.ModuleResidents;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  /// <summary>Module residue check and cleanup.</summary>
  TModuleResidents = class sealed
  public
    /// <summary>Whether the object's class is inside that module.</summary>
    class function  InModule(AObject: TObject; AModule: HMODULE): Boolean; static;
    /// <summary>
    ///   Returns all of the <c>topmost</c> residue of that module (those whose owner is not in the module).
    /// </summary>
    class function  Find(AModule: HMODULE): TArray<TComponent>; static;
    /// <summary>
    ///   Frees all residue and returns the descriptions of what was freed (<c>class name 'Name'</c>). An empty array if
    ///   none.
    /// </summary>
    /// <param name="AModule">Module about to be unloaded.</param>
    /// <param name="AMaxRounds">Upper limit of free iterations (defense against destructors that keep creating new
    /// objects). Default 1000.</param>
    class function  FreeAll(AModule: HMODULE; AMaxRounds: Integer = 1000): TArray<string>; static;
    /// <summary>Human-readable description of one residue object.</summary>
    class function  Describe(AComponent: TComponent): string; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  Vcl.WinControls,
  Vcl.WinForms,
  System.Lang;
{$ENDREGION}

resourcestring
  SModuleResidents_01 = 'Vcl.ModuleResidents: %s 를 내리기 전에 닫히지 않은 객체 %d 개를 해제했다: %s';

class function TModuleResidents.InModule(AObject: TObject; AModule: HMODULE): Boolean;
begin
  Result := (AObject <> nil) and (AModule <> 0) and
    (FindHInstance(Pointer(AObject.ClassType)) = AModule);
end;

class function TModuleResidents.Describe(AComponent: TComponent): string;
begin
  Result := AComponent.ClassName;
  if AComponent.Name <> '' then
  begin
    Result := Result + ' ''' + AComponent.Name + '''';
  end;
end;

class function TModuleResidents.Find(AModule: HMODULE): TArray<TComponent>;
var
  LFound: TList<TComponent>;
  LSeen: TDictionary<TComponent, Boolean>;

  procedure Visit(AComponent: TComponent);
  begin
    if (AComponent = nil) or LSeen.ContainsKey(AComponent) then
    begin
      Exit;
    end;
    LSeen.Add(AComponent, True);

    { Application 자체는 잔류물이 아니다(정적 링크 exe 에서는 VCL 도 같은 모듈이다). }
    if (AComponent <> Application) and InModule(AComponent, AModule) then
    begin
      { 가장 위만 모은다 — 소유자가 같은 모듈이면 소유자를 해제할 때 함께 사라진다. }
      if not InModule(AComponent.Owner, AModule) then
      begin
        LFound.Add(AComponent);
      end;
      Exit; // 그 아래는 소유자와 함께 정리된다
    end;

    for var I := 0 to AComponent.ComponentCount - 1 do
    begin
      Visit(AComponent.Components[I]);
    end;

    { 주의: 부모 트리도 내려간다 — 업무 코드가 Create(nil) 로 만든 프레임을 주 폼 패널에 끼우면 소유 트리에는 없다.
      놓치면 패키지를 내린 뒤 주 폼이 자식을 해제하며 내려간 모듈의 VMT 를 밟는다. }
    if AComponent is TWinControl then
    begin
      for var I := 0 to TWinControl(AComponent).ControlCount - 1 do
      begin
        Visit(TWinControl(AComponent).Controls[I]);
      end;
    end;
  end;

begin
  Result := nil;
  { exe 자체는 내릴 수 없다 — 정적 링크 exe 에서는 VCL 클래스까지 이 모듈이라 모두 잔류물로 보인다. }
  if (AModule = 0) or (AModule = MainInstance) then
  begin
    Exit;
  end;

  LFound := TList<TComponent>.Create;
  LSeen := TDictionary<TComponent, Boolean>.Create;
  try
    if Application <> nil then
    begin
      Visit(Application);
    end;
    if Screen <> nil then
    begin
      for var I := 0 to Screen.WinFormCount - 1 do
      begin
        Visit(Screen.WinForms[I]);
      end;
      for var I := 0 to Screen.DataModuleCount - 1 do
      begin
        Visit(Screen.DataModules[I]);
      end;
    end;
    Result := LFound.ToArray;
  finally
    LSeen.Free;
    LFound.Free;
  end;
end;

class function TModuleResidents.FreeAll(AModule: HMODULE; AMaxRounds: Integer): TArray<string>;
var
  LFreed: TList<string>;
begin
  LFreed := TList<string>.Create;
  try
    for var LRound := 1 to AMaxRounds do
    begin
      var LResidents := Find(AModule);
      if Length(LResidents) = 0 then
      begin
        Break;
      end;

      { 하나만 해제하고 다시 찾는다 — 그 소멸자가 다른 잔류물을 함께 해제했을 수 있다. }
      LFreed.Add(Describe(LResidents[0]));
      LResidents[0].Free;
    end;
    Result := LFreed.ToArray;
  finally
    LFreed.Free;
  end;

  if Length(Result) > 0 then
  begin
    OutputDebugString(PChar(Format(SRes(@SModuleResidents_01),
      [GetModuleName(AModule), Length(Result), string.Join(', ', Result)])));
  end;
end;

end.
