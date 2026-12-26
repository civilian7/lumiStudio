/// <summary>
///   BPL 을 내리기 <b>전에</b>, 그 BPL 에 클래스가 있는 살아 있는 VCL 객체(잔류물)를 찾고 정리한다.
/// </summary>
/// <remarks>
///   주의: 왜 — 런타임 패키지(dcc64 37.0)에서 업무 BPL 이 만든 폼을 닫지 않고
///   <c>UnloadPackage</c> 하면, 그 폼은 Application 이 소유한 채 남아 있다가 <b>프로세스 종료 때</b>
///   소멸되며 언로드된 VMT 를 탄다(종료 코드 <c>0xC0000005</c>). <c>TModulePackage</c> 는 자기가
///   <c>CreateForm</c> 으로 만든 폼만 추적하므로, 업무 코드가 직접 만든 팝업·데이터모듈·프레임은 놓친다.
///
///   보는 곳: <c>Screen.Forms</c>, <c>Screen.DataModules</c>, <c>Application</c> 이 소유한 것, 그리고 그
///   모두의 소유 트리(<c>Components</c>) — 메인 폼에 끼운 업무 프레임도 잡는다.
///   판정: 객체의 클래스(VMT)가 그 모듈 안에 있는가(<c>FindHInstance</c>).
///   정리: 소유자가 같은 모듈이 아닌 <b>가장 위</b> 객체부터 하나씩 해제하고 매번 다시 찾는다
///   (먼저 해제한 것이 다른 잔류물을 함께 해제할 수 있으므로 미리 뜬 목록을 믿지 않는다).
///
///   주의: <b>내리기 전</b>에 부른다. 내린 뒤에는 VMT 를 읽는 것만으로도 죽는다 — 내린 뒤의 포인터 검사는
///   <c>SCPlugin.BplCheck</c> 가 맡는다.
///   주의: 메인 스레드 전용(VCL). exe 자체(<c>MainInstance</c>)를 주면 아무것도 하지 않는다 — 내릴 수 없는 모듈이고,
///   정적 링크 exe 에서는 VCL 클래스까지 그 모듈이라 전부 잔류물로 보이기 때문이다.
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
  /// <summary>모듈 잔류물 검사·정리.</summary>
  TModuleResidents = class sealed
  public
    /// <summary>객체의 클래스가 그 모듈 안에 있는가.</summary>
    class function  InModule(AObject: TObject; AModule: HMODULE): Boolean; static;
    /// <summary>
    ///   그 모듈의 잔류물 가운데 <b>가장 위</b>(소유자가 그 모듈이 아닌 것)를 모두 돌려준다.
    /// </summary>
    class function  Find(AModule: HMODULE): TArray<TComponent>; static;
    /// <summary>
    ///   잔류물을 모두 해제하고, 해제한 것의 설명(<c>클래스명 'Name'</c>)을 돌려준다. 없으면 빈 배열.
    /// </summary>
    /// <param name="AModule">곧 내릴 모듈.</param>
    /// <param name="AMaxRounds">해제 반복 상한(소멸자가 계속 새 객체를 만드는 경우의 방어). 기본 1000.</param>
    class function  FreeAll(AModule: HMODULE; AMaxRounds: Integer = 1000): TArray<string>; static;
    /// <summary>잔류물 하나의 사람용 설명.</summary>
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
