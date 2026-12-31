/// <summary>
///   Global blink manager. Broadcasts timer-based blinking to the registered IBlinkable controls.
/// </summary>
unit Vcl.Blink;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>
  ///   Interface implemented by a control that blinks.
  /// </summary>
  IBlinkable = interface
    ['{A3E7F1D2-8B4C-4E5A-9D6F-1C2A3B4D5E6F}']
    /// <summary>
    ///   Blink tick. Shows when AVisible=True and hides when False.
    /// </summary>
    procedure BlinkTick(AVisible: Boolean);
  end;

  /// <summary>
  ///   Global blink manager. Singleton.
  /// </summary>
  TBlinkManager = class
  strict private
    class var FInstance: TBlinkManager;

    class constructor Create;
    class destructor Destroy;
  private
    FBlinkOn: Boolean;
    FItems: TList<IBlinkable>;
    FInterval: Integer;
    FTimerHandle: NativeUInt;

    procedure StartTimer;
    procedure StopTimer;
    procedure DoTick;
    procedure SetInterval(AValue: Integer);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   Registers a blink target. The timer starts at the first registration.
    /// </summary>
    procedure Register(const AItem: IBlinkable);
    /// <summary>
    ///   Unregisters a blink target. The timer stops when nothing is registered.
    /// </summary>
    procedure Unregister(const AItem: IBlinkable);
    /// <summary>
    ///   Checks whether it is registered.
    /// </summary>
    function IsRegistered(const AItem: IBlinkable): Boolean;

    /// <summary>
    ///   Blink interval (milliseconds). The default is 500ms. A value shorter than 250 is set to 250.
    /// </summary>
    /// <remarks>
    ///   Warning: the lower limit is because of photosensitivity: given 0 or less, SetTimer raises it to about 10ms
    ///   and it flashed 50 times a second. It applies to a running timer at once.
    /// </remarks>
    property Interval: Integer read FInterval write SetInterval;

    /// <summary>Returns the global manager that controls the blinking of controls.</summary>
    class property Instance: TBlinkManager read FInstance;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages;
{$ENDREGION}

var
  GBlinkManager: TBlinkManager;

procedure BlinkTimerProc(AWnd: HWND; AMsg: UINT; AIdEvent: UINT_PTR; ATick: DWORD); stdcall;
begin
  if GBlinkManager <> nil then
    GBlinkManager.DoTick;
end;

{$REGION 'TBlinkManager'}

class constructor TBlinkManager.Create;
begin
  FInstance := TBlinkManager.Create;
end;

class destructor TBlinkManager.Destroy;
begin
  FreeAndNil(FInstance);
end;

constructor TBlinkManager.Create;
begin
  inherited;

  FItems := TList<IBlinkable>.Create;
  FInterval := 500;
  FBlinkOn := True;
  GBlinkManager := Self;
end;

destructor TBlinkManager.Destroy;
begin
  StopTimer;
  FItems.Free;
  GBlinkManager := nil;

  inherited;
end;

procedure TBlinkManager.Register(const AItem: IBlinkable);
begin
  if FItems.Contains(AItem) then
    Exit;

  FItems.Add(AItem);
  if FItems.Count = 1 then
    StartTimer;
end;

procedure TBlinkManager.Unregister(const AItem: IBlinkable);
begin
  FItems.Remove(AItem);
  { 해제 시 표시 상태로 복원 }
  AItem.BlinkTick(True);
  if FItems.Count = 0 then
    StopTimer;
end;

function TBlinkManager.IsRegistered(const AItem: IBlinkable): Boolean;
begin
  Result := FItems.Contains(AItem);
end;

procedure TBlinkManager.SetInterval(AValue: Integer);
begin
  if AValue < 250 then
  begin
    AValue := 250;
  end;

  if FInterval = AValue then
  begin
    Exit;
  end;

  FInterval := AValue;

  // 같은 id 로 다시 걸면 간격만 바뀐다 — 등록된 항목이 모두 빠질 때까지 옛 간격으로 돌지 않게.
  if FTimerHandle <> 0 then
  begin
    SetTimer(0, FTimerHandle, FInterval, @BlinkTimerProc);
  end;
end;

procedure TBlinkManager.StartTimer;
begin
  if FTimerHandle <> 0 then
    Exit;

  FBlinkOn := True;
  FTimerHandle := SetTimer(0, 0, FInterval, @BlinkTimerProc);
end;

procedure TBlinkManager.StopTimer;
begin
  if FTimerHandle = 0 then
  begin
    Exit;
  end;

  KillTimer(0, FTimerHandle);
  FTimerHandle := 0;
end;

procedure TBlinkManager.DoTick;
begin
  FBlinkOn := not FBlinkOn;

  { 스냅샷(인터페이스라 RC로 생존)으로 순회 — BlinkTick 중 항목이 Unregister 되어도 라이브 리스트의
    인덱스가 밀려 스킵/중복 발생하는 것을 막고, 매 항목 직전 아직 등록돼 있는지 재확인한다. }
  var LSnapshot := FItems.ToArray;
  for var LItem in LSnapshot do
  begin
    if FItems.IndexOf(LItem) < 0 then
      Continue;

    try
      LItem.BlinkTick(FBlinkOn);
    except
      on E: Exception do
        { 일시적 실패로 컨트롤을 영구 등록 해제하지 않는다 — ODS 로 진단만. }
        OutputDebugString(PChar('[Vcl.Blink] BlinkTick ERR: ' + E.Message));
    end;
  end;

  { 모든 항목이 Unregister 되어 비면 타이머를 멈춘다 — 빈 리스트 위에서
    타이머가 무한히 발화하는 것을 방지. }
  if FItems.Count = 0 then
    StopTimer;
end;

{$ENDREGION}

end.
