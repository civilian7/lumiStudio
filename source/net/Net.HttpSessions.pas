unit Net.HttpSessions;

{ Values the server keeps for one visitor between requests, under a number only that visitor's browser knows (the
  cookie of THttpAuth.CreateSession). They are in memory: gone when the program ends, and not shared by several
  processes.

  A session ends when it was not used for IdleMinutes, or when it is removed. Whoever still holds it can go on reading
  it; it is only not found any more. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>방문자 하나의 값들. 어느 스레드에서나 읽고 쓴다.</summary>
  ISession = interface
    ['{0E3B7C52-94D1-4C0E-8E5B-7A2F61C3D918}']
    function GetSessionID: string;
    function GetValue(const AName: string): string;
    procedure SetValue(const AName, AValue: string);
    /// <summary>추측할 수 없는 번호(256비트). 쿠키로만 내보내고 기록에 남기지 않는다.</summary>
    property SessionID: string read GetSessionID;
    /// <summary>없는 이름이면 빈 글.</summary>
    property Values[const AName: string]: string read GetValue write SetValue; default;
  end;

  /// <summary>서버의 세션들.</summary>
  ISessions = interface
    ['{5D9A1F60-2B47-4E83-B6C5-10F8E4A7932D}']
    /// <summary>새 세션. 번호는 여기서 정한다.</summary>
    function AddSession: ISession;
    /// <summary>살아 있는 세션을 찾고, 쓴 때를 지금으로 고친다.</summary>
    function TryGetSession(const ASessionID: string; out ASession: ISession): Boolean;
    procedure RemoveSession(const ASessionID: string);
    function Count: Integer;
  end;

  TSessions = class(TInterfacedObject, ISessions)
  strict private
    const
      { ended sessions are looked for at most this often }
      SweepMs = 60 * 1000;
    type
      TEntry = record
        Session: ISession;
        LastUse: Int64;
      end;
    var
      FLock: TCriticalSection;
      FEntries: TDictionary<string, TEntry>;
      FIdleMs: Int64;
      FSwept: Int64;
    function IsOver(const AEntry: TEntry; ANow: Int64): Boolean;
    procedure Sweep(ANow: Int64);
  public
    /// <param name="AIdleMinutes">이만큼 쓰지 않으면 끝난다. 0 이면 지울 때까지 있다.</param>
    constructor Create(AIdleMinutes: Integer = 30);
    destructor Destroy; override;
    function AddSession: ISession;
    function TryGetSession(const ASessionID: string; out ASession: ISession): Boolean;
    procedure RemoveSession(const ASessionID: string);
    function Count: Integer;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Crypt;
{$ENDREGION}

type
  TSession = class(TInterfacedObject, ISession)
  strict private
    FLock: TCriticalSection;
    FId: string;
    FValues: TDictionary<string, string>;
    function GetSessionID: string;
    function GetValue(const AName: string): string;
    procedure SetValue(const AName, AValue: string);
  public
    constructor Create(const AId: string);
    destructor Destroy; override;
  end;

{$REGION 'TSession'}

constructor TSession.Create(const AId: string);
begin
  inherited Create;
  FId := AId;
  FLock := TCriticalSection.Create;
  FValues := TDictionary<string, string>.Create;
end;

destructor TSession.Destroy;
begin
  FValues.Free;
  FLock.Free;
  inherited;
end;

function TSession.GetSessionID: string;
begin
  Result := FId;
end;

function TSession.GetValue(const AName: string): string;
begin
  FLock.Enter;
  try
    if not FValues.TryGetValue(AName, Result) then
      Result := '';
  finally
    FLock.Leave;
  end;
end;

procedure TSession.SetValue(const AName, AValue: string);
begin
  FLock.Enter;
  try
    FValues.AddOrSetValue(AName, AValue);
  finally
    FLock.Leave;
  end;
end;

{$ENDREGION}

{$REGION 'TSessions'}

constructor TSessions.Create(AIdleMinutes: Integer);
begin
  inherited Create;
  FIdleMs := Int64(AIdleMinutes) * 60 * 1000;
  FLock := TCriticalSection.Create;
  FEntries := TDictionary<string, TEntry>.Create;
end;

destructor TSessions.Destroy;
begin
  FEntries.Free;
  FLock.Free;
  inherited;
end;

function TSessions.IsOver(const AEntry: TEntry; ANow: Int64): Boolean;
begin
  Result := (FIdleMs > 0) and (ANow - AEntry.LastUse >= FIdleMs);
end;

procedure TSessions.Sweep(ANow: Int64);
begin
  FSwept := ANow;
  for var Pair in FEntries.ToArray do
    if IsOver(Pair.Value, ANow) then
      FEntries.Remove(Pair.Key);
end;

function TSessions.AddSession: ISession;
var
  Entry: TEntry;
begin
  Result := TSession.Create(LowerCase(TCrypt.HexEncode(TCrypt.RandomBytes(32))));
  Entry.Session := Result;
  Entry.LastUse := Int64(TThread.GetTickCount64);

  FLock.Enter;
  try
    if Entry.LastUse - FSwept >= SweepMs then
      Sweep(Entry.LastUse);
    FEntries.Add(Result.SessionID, Entry);
  finally
    FLock.Leave;
  end;
end;

function TSessions.TryGetSession(const ASessionID: string; out ASession: ISession): Boolean;
var
  Entry: TEntry;
begin
  ASession := nil;
  var Time := Int64(TThread.GetTickCount64);
  FLock.Enter;
  try
    if not FEntries.TryGetValue(ASessionID, Entry) then
      Exit(False);
    if IsOver(Entry, Time) then
    begin
      FEntries.Remove(ASessionID);
      Exit(False);
    end;

    Entry.LastUse := Time;
    FEntries.AddOrSetValue(ASessionID, Entry);
    ASession := Entry.Session;
    Result := True;
  finally
    FLock.Leave;
  end;
end;

procedure TSessions.RemoveSession(const ASessionID: string);
begin
  FLock.Enter;
  try
    FEntries.Remove(ASessionID);
  finally
    FLock.Leave;
  end;
end;

function TSessions.Count: Integer;
begin
  FLock.Enter;
  try
    Sweep(Int64(TThread.GetTickCount64));
    Result := FEntries.Count;
  finally
    FLock.Leave;
  end;
end;

{$ENDREGION}

end.
