unit System.Global;

{ Values the whole program shares by name, and word of their changes to everyone who asked.

    TGlobal.Values['CurrentUser'] := 'kim';
    var Id := TGlobal.Subscribe('CurrentUser',
      procedure(const AName: string; const AValue: Variant)
      begin
        StatusBar.Text := VarToStr(AValue);
      end, True);              // True: on the main thread, wherever it was set
    ...
    TGlobal.Unsubscribe(Id);   // before the consumer goes

  Names are compared without case; consumers are told the name as it was first set. Setting a value that equals the one there tells no one; Remove tells with Null.
  A subscription to '' hears every name. Consumers are told on the thread that set the value, after the value is in
  place and outside the lock (a consumer may read or set values), in the order they subscribed; one that raises
  does not keep the others from being told, and the first exception is raised again afterwards. Asked with
  AOnMainThread, a consumer is told on the main thread (queued when it was set on another), and not at all once it
  has unsubscribed.

  It is only this (2026-12-21): the application's name and folders are TAppInfo's (Application.Paths), its settings
  TAppConfig's (Application.Config). SC's TGlobal had them because Delphi's TApplication could not be extended. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections;
{$ENDREGION}

type
  TGlobalChangeEvent = reference to procedure(const AName: string; const AValue: Variant);

  TGlobal = class sealed
  strict private
    type
      TSubscription = record
        Id: Integer;
        { lower case; '' every name }
        Name: string;
        Handler: TGlobalChangeEvent;
        OnMainThread: Boolean;
      end;
    class var
      FLock: TCriticalSection;
      FValues: TDictionary<string, Variant>;
      FNames: TDictionary<string, string>;
      FSubscriptions: TList<TSubscription>;
      FLastId: Integer;

    class constructor Create;
    class destructor Destroy;
    class function GetValue(const AName: string): Variant; static;
    class procedure SetValue(const AName: string; const AValue: Variant); static;
    class function IsSubscribed(AId: Integer): Boolean; static;
    class procedure Notify(const AName: string; const AValue: Variant); static;
    class function QueuedCall(const ASubscription: TSubscription; const AName: string;
      const AValue: Variant): TThreadProcedure; static;
  public
    { the value of AName; Null when there is none }
    class property Values[const AName: string]: Variant read GetValue write SetValue;
    class function TryGetValue(const AName: string; out AValue: Variant): Boolean; static;
    class function Has(const AName: string): Boolean; static;
    { the value goes; its consumers are told with Null }
    class procedure Remove(const AName: string); static;
    { the names there are, as they were first set }
    class function Names: TArray<string>; static;
    { AHandler is told of every change of AName ('' every name); the result is for Unsubscribe }
    class function Subscribe(const AName: string; const AHandler: TGlobalChangeEvent;
      AOnMainThread: Boolean = False): Integer; static;
    class procedure Unsubscribe(AId: Integer); static;
  end;

implementation

{ the same value: the same kind and equal (a comparison that cannot be made is a change) }
function SameValue(const ALeft, ARight: Variant): Boolean;
begin
  if VarType(ALeft) <> VarType(ARight) then
    Exit(False);
  if VarIsNull(ALeft) or VarIsEmpty(ALeft) then
    Exit(True);
  try
    Result := ALeft = ARight;
  except
    Result := False;
  end;
end;

class constructor TGlobal.Create;
begin
  FLock := TCriticalSection.Create;
  FValues := TDictionary<string, Variant>.Create;
  FNames := TDictionary<string, string>.Create;
  FSubscriptions := TList<TSubscription>.Create;
end;

class destructor TGlobal.Destroy;
begin
  FSubscriptions.Free;
  FNames.Free;
  FValues.Free;
  FLock.Free;
end;

class function TGlobal.GetValue(const AName: string): Variant;
begin
  if not TryGetValue(AName, Result) then
    Result := Null;
end;

class function TGlobal.TryGetValue(const AName: string; out AValue: Variant): Boolean;
begin
  FLock.Enter;
  try
    Result := FValues.TryGetValue(LowerCase(AName), AValue);
  finally
    FLock.Leave;
  end;
end;

class function TGlobal.Has(const AName: string): Boolean;
begin
  Result := TryGetValue(AName, var Value);
end;

class procedure TGlobal.SetValue(const AName: string; const AValue: Variant);
begin
  var Key := LowerCase(AName);
  var Name := AName;
  FLock.Enter;
  try
    if FValues.TryGetValue(Key, var Old) and SameValue(Old, AValue) then
      Exit;
    FValues.AddOrSetValue(Key, AValue);
    if not FNames.TryGetValue(Key, Name) then
    begin
      Name := AName;
      FNames.Add(Key, AName);
    end;
  finally
    FLock.Leave;
  end;
  Notify(Name, AValue);
end;

class procedure TGlobal.Remove(const AName: string);
begin
  var Key := LowerCase(AName);
  var Name := AName;
  FLock.Enter;
  try
    if not FValues.ContainsKey(Key) then
      Exit;
    FValues.Remove(Key);
    FNames.TryGetValue(Key, Name);
    FNames.Remove(Key);
  finally
    FLock.Leave;
  end;
  Notify(Name, Null);
end;

class function TGlobal.Names: TArray<string>;
begin
  FLock.Enter;
  try
    Result := FNames.Values.ToArray;
  finally
    FLock.Leave;
  end;
end;

class function TGlobal.Subscribe(const AName: string; const AHandler: TGlobalChangeEvent;
  AOnMainThread: Boolean): Integer;
begin
  if not Assigned(AHandler) then
    raise EArgumentNilException.Create('TGlobal.Subscribe: no handler');
  var Subscription: TSubscription;
  Subscription.Name := LowerCase(AName);
  Subscription.Handler := AHandler;
  Subscription.OnMainThread := AOnMainThread;
  FLock.Enter;
  try
    Inc(FLastId);
    Subscription.Id := FLastId;
    FSubscriptions.Add(Subscription);
  finally
    FLock.Leave;
  end;
  Result := Subscription.Id;
end;

class procedure TGlobal.Unsubscribe(AId: Integer);
begin
  FLock.Enter;
  try
    for var I := FSubscriptions.Count - 1 downto 0 do
      if FSubscriptions[I].Id = AId then
        FSubscriptions.Delete(I);
  finally
    FLock.Leave;
  end;
end;

class function TGlobal.IsSubscribed(AId: Integer): Boolean;
begin
  FLock.Enter;
  try
    for var Subscription in FSubscriptions do
      if Subscription.Id = AId then
        Exit(True);
    Result := False;
  finally
    FLock.Leave;
  end;
end;

{ made here, not in Notify's loop: a closure made in a loop shares the loop's variables }
class function TGlobal.QueuedCall(const ASubscription: TSubscription; const AName: string;
  const AValue: Variant): TThreadProcedure;
begin
  var Id := ASubscription.Id;
  var Handler := ASubscription.Handler;
  var Name := AName;
  var Value := AValue;
  Result :=
    procedure
    begin
      { it may have unsubscribed while this waited }
      if TGlobal.IsSubscribed(Id) then
        Handler(Name, Value);
    end;
end;

class procedure TGlobal.Notify(const AName: string; const AValue: Variant);
begin
  var Key := LowerCase(AName);
  var Listeners: TArray<TSubscription> := nil;
  FLock.Enter;
  try
    for var Subscription in FSubscriptions do
      if (Subscription.Name = '') or (Subscription.Name = Key) then
        Listeners := Listeners + [Subscription];
  finally
    FLock.Leave;
  end;

  var First: TObject := nil;
  for var Subscription in Listeners do
    try
      if Subscription.OnMainThread and (TThread.CurrentThread.ThreadID <> MainThreadID) then
        TThread.Queue(nil, QueuedCall(Subscription, AName, AValue))
      else
        Subscription.Handler(AName, AValue);
    except
      if First = nil then
        First := AcquireExceptionObject;
    end;
  if Assigned(First) then
    raise First;
end;

end.
