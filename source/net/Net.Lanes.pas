unit Net.Lanes;

{ A lane: work done one item at a time, in the order it came in, without a thread of its own and without a lock.
  Whoever puts the first item into an empty lane owns the lane and must empty it. Owning is a duty that can be
  handed to another thread - it is not tied to the thread that got it.

  One pointer holds everything: nil is idle; the address of a marker is owned and nothing waiting; anything else is
  the newest of the waiting items, each pointing to the one before it. The owner takes them all at once and turns
  them round. An item is never taken off singly, so the usual trap of such lists (a freed item coming back at the
  same address) cannot happen. }

interface

type
  /// <summary>One work item to put on a queue. Once put, it belongs to whoever empties the queue.</summary>
  TLaneItem = class
    NextItem: TLaneItem;
    {$IFDEF NETFAULTS}
    class function NewInstance: TObject; override;
    procedure FreeInstance; override;
    {$ENDIF}
  end;

  TLane = record
  strict private
    FTop: Pointer;
  public
    /// <summary>If empty, becomes the owner without a work item. If True, must empty it until Take gives nil.</summary>
    function TryEnter: Boolean;
    /// <summary>Puts in a work item. True means the caller became the owner.</summary>
    function Push(AItem: TLaneItem): Boolean;
    /// <summary>Only the owner calls. All waiting work items (chained by NextItem, earliest first). nil means the queue
/// has been released.</summary>
    function Take: TLaneItem;
    /// <summary>Only the owner calls. Whether there is a waiting work item. Does not release the queue.</summary>
    function HasItems: Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  {$IFDEF NETFAULTS}
  Net.Faults,
  {$ENDIF}
  System.SyncObjs;
{$ENDREGION}

var
  { only its address is used }
  OwnedMark: Byte;

{$IFDEF NETFAULTS}
class function TLaneItem.NewInstance: TObject;
begin
  Result := inherited NewInstance;
  TInterlocked.Increment(LaneItems);
end;

procedure TLaneItem.FreeInstance;
begin
  inherited;
  TInterlocked.Decrement(LaneItems);
end;
{$ENDIF}

function TLane.TryEnter: Boolean;
begin
  Result := TInterlocked.CompareExchange(FTop, Pointer(@OwnedMark), nil) = nil;
end;

function TLane.Push(AItem: TLaneItem): Boolean;
begin
  var Seen := FTop;
  while True do
  begin
    if Seen = Pointer(@OwnedMark) then
      AItem.NextItem := nil
    else
      AItem.NextItem := TLaneItem(Seen);

    var Actual := TInterlocked.CompareExchange(FTop, Pointer(AItem), Seen);
    if Actual = Seen then
      Exit(Seen = nil);
    Seen := Actual;
  end;
end;

function TLane.HasItems: Boolean;
begin
  Result := TInterlocked.CompareExchange(FTop, nil, nil) <> Pointer(@OwnedMark);
end;

function TLane.Take: TLaneItem;
begin
  Result := nil;
  if TInterlocked.CompareExchange(FTop, nil, Pointer(@OwnedMark)) = Pointer(@OwnedMark) then
    Exit;

  { only the owner puts the marker back, so there is at least one item here }
  var Newest := TLaneItem(TInterlocked.Exchange(FTop, Pointer(@OwnedMark)));
  while Newest <> nil do
  begin
    var Older := Newest.NextItem;
    Newest.NextItem := Result;
    Result := Newest;
    Newest := Older;
  end;
end;

end.
