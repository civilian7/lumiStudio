unit Vcl.Events;

(* Events: what happened in an application, by name ('module.saved',
  'build.finished', 'debug.paused') with its data as a JSON object. The same
  names inside (a listener: a plugin, the IDE itself) and outside (the
  command server's ide/subscribe and ide/events - Vcl.CommandServer).

  PublishEvent('module.saved', '{"path":"a.pas"}') calls every listener
  whose pattern matches (on the publishing thread) and keeps the event in a
  ring of the last EventKeep, numbered (seq) so a client asks for those
  after the last one it saw. A pattern: a name, 'module.*' (a group), '*'
  (all). A listener's owner (a package) takes all of its listeners away
  with RemoveEventListeners. A listener that raises is left out of that
  event; the others still get it. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes;
{$ENDREGION}

const
  { the events kept for clients that ask after the fact }
  EventKeep = 1000;

type
  TEventListener = reference to procedure(const AName, ADataJson: string);

{ ADataJson: a JSON object (empty: an empty one). Any thread; the listeners run on it. }
procedure PublishEvent(const AName: string; const ADataJson: string = '{}');
{ APatterns: comma separated ('module.*,build.finished'); '' or '*' every event. The listener's id. }
function AddEventListener(const APatterns: string; const AListener: TEventListener; AOwner: Pointer = nil): Integer;
procedure RemoveEventListener(AId: Integer);
procedure RemoveEventListeners(AOwner: Pointer);

{ AName matches one of the comma separated patterns }
function EventMatches(const AName, APatterns: string): Boolean;

{ the last event's number (0: none yet) }
function LastEventSeq: Int64;
(* the kept events after ASeq that match APatterns, as JSON:
  {"last": n, "missed": m, "events": [{"seq", "name", "data"}]} - missed: how many after ASeq
  fell out of the ring before they were asked for. ATimeoutMs > 0: when there are none yet,
  waits that long for one (not on the UI thread: it does not pump messages). *)
function EventsSince(ASeq: Int64; const APatterns: string; ATimeoutMs: Cardinal = 0): string;

implementation

{$REGION 'uses'}
uses
  System.Math, Win32.Foundation, Win32.System.Threading, System.Json;
{$ENDREGION}

type
  TListenerEntry = record
    Id: Integer;
    Patterns: string;
    Listener: TEventListener;
    Owner: Pointer;
  end;

  TKeptEvent = record
    Seq: Int64;
    Name: string;
    Data: string;
  end;

var
  GLock: TObject;
  GListeners: TArray<TListenerEntry>;
  GNextListener: Integer;
  GKept: array[0..EventKeep - 1] of TKeptEvent;
  GLastSeq: Int64;
  { set at each event, reset by no one: waiters see it set and then compare numbers; made anew once seen (a manual
    reset event per generation) }
  GSignal: HANDLE;

function EventMatches(const AName, APatterns: string): Boolean;
begin
  if (APatterns = '') or (APatterns = '*') then
    Exit(True);

  for var Pattern in APatterns.Split([',']) do
  begin
    var Trimmed := Pattern.Trim;
    if Trimmed = '*' then
      Exit(True);
    if Trimmed.EndsWith('.*') and AName.StartsWith(Trimmed.Substring(0, Trimmed.Length - 1), True) then
      Exit(True);
    if SameText(Trimmed, AName) then
      Exit(True);
  end;
  Result := False;
end;

procedure PublishEvent(const AName, ADataJson: string);
begin
  var Data := if ADataJson.Trim = '' then '{}' else ADataJson;

  var Listeners: TArray<TListenerEntry>;
  System.TMonitor.Enter(GLock);
  try
    Inc(GLastSeq);
    var Slot := GLastSeq mod EventKeep;
    GKept[Slot].Seq := GLastSeq;
    GKept[Slot].Name := AName;
    GKept[Slot].Data := Data;
    Listeners := Copy(GListeners);

    { the waiters woken: this generation's signal set, a new one for the next }
    if GSignal <> 0 then
    begin
      SetEvent(GSignal);
      CloseHandle(GSignal);
    end;
    GSignal := CreateEventW(nil, True, False, nil);
  finally
    System.TMonitor.Exit(GLock);
  end;

  for var Entry in Listeners do
    if EventMatches(AName, Entry.Patterns) then
      try
        Entry.Listener(AName, Data);
      except
        { one listener's failure is its own }
      end;
end;

function AddEventListener(const APatterns: string; const AListener: TEventListener; AOwner: Pointer): Integer;
begin
  System.TMonitor.Enter(GLock);
  try
    Inc(GNextListener);
    var Entry: TListenerEntry;
    Entry.Id := GNextListener;
    Entry.Patterns := APatterns;
    Entry.Listener := AListener;
    Entry.Owner := AOwner;
    GListeners := GListeners + [Entry];
    Result := Entry.Id;
  finally
    System.TMonitor.Exit(GLock);
  end;
end;

procedure RemoveEventListener(AId: Integer);
begin
  System.TMonitor.Enter(GLock);
  try
    for var Index := High(GListeners) downto 0 do
      if GListeners[Index].Id = AId then
        Delete(GListeners, Index, 1);
  finally
    System.TMonitor.Exit(GLock);
  end;
end;

procedure RemoveEventListeners(AOwner: Pointer);
begin
  System.TMonitor.Enter(GLock);
  try
    for var Index := High(GListeners) downto 0 do
      if GListeners[Index].Owner = AOwner then
        Delete(GListeners, Index, 1);
  finally
    System.TMonitor.Exit(GLock);
  end;
end;

function LastEventSeq: Int64;
begin
  System.TMonitor.Enter(GLock);
  try
    Result := GLastSeq;
  finally
    System.TMonitor.Exit(GLock);
  end;
end;

{ the kept events after ASeq that match, and how many were lost }
function Collect(ASeq: Int64; const APatterns: string; out AMissed: Int64; out ALast: Int64): TArray<TKeptEvent>;
begin
  Result := nil;
  System.TMonitor.Enter(GLock);
  try
    ALast := GLastSeq;
    var First := Max(ASeq + 1, GLastSeq - EventKeep + 1);
    AMissed := Max(0, First - (ASeq + 1));
    for var Seq := First to GLastSeq do
    begin
      var Kept := GKept[Seq mod EventKeep];
      if (Kept.Seq = Seq) and EventMatches(Kept.Name, APatterns) then
        Result := Result + [Kept];
    end;
  finally
    System.TMonitor.Exit(GLock);
  end;
end;

function EventsSince(ASeq: Int64; const APatterns: string; ATimeoutMs: Cardinal): string;
begin
  var Missed, Last: Int64;
  var Found := Collect(ASeq, APatterns, Missed, Last);

  { none yet: wait for the next events (each generation's signal), until the time is up }
  var Deadline := GetTickCount64 + ATimeoutMs;
  while (Length(Found) = 0) and (ATimeoutMs > 0) and (GetTickCount64 < Deadline) do
  begin
    var Signal: HANDLE := 0;
    System.TMonitor.Enter(GLock);
    try
      if GLastSeq = Last then
        DuplicateHandle(GetCurrentProcess, GSignal, GetCurrentProcess, Signal, 0, False, DUPLICATE_SAME_ACCESS);
    finally
      System.TMonitor.Exit(GLock);
    end;

    if Signal <> 0 then
    begin
      WaitForSingleObject(Signal, Cardinal(Max(1, Deadline - GetTickCount64)));
      CloseHandle(Signal);
    end;
    Found := Collect(ASeq, APatterns, Missed, Last);
  end;

  var Items := TStringBuilder.Create;
  try
    for var Kept in Found do
    begin
      if Items.Length > 0 then
        Items.Append(',');
      Items.Append(Format('{"seq":%d,"name":%s,"data":%s}', [Kept.Seq, JsonValueText(Kept.Name), Kept.Data]));
    end;
    Result := Format('{"last":%d,"missed":%d,"events":[%s]}', [Last, Missed, Items.ToString]);
  finally
    Items.Free;
  end;
end;

initialization
  GLock := TObject.Create;
  GSignal := CreateEventW(nil, True, False, nil);

finalization
  if GSignal <> 0 then
    CloseHandle(GSignal);
  GLock.Free;

end.
