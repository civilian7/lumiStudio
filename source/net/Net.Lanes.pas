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
  /// <summary>줄에 넣는 일감 하나. 넣은 뒤에는 줄을 비우는 쪽의 것이다.</summary>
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
    /// <summary>비어 있으면 일감 없이 주인이 된다. 참이면 Take 가 nil 을 줄 때까지 비워야 한다.</summary>
    function TryEnter: Boolean;
    /// <summary>일감을 넣는다. 참이면 부른 쪽이 주인이 되었다.</summary>
    function Push(AItem: TLaneItem): Boolean;
    /// <summary>주인만 부른다. 기다리던 일감 모두(먼저 온 것부터 NextItem 으로 이어짐). nil 이면 줄을 놓았다.</summary>
    function Take: TLaneItem;
    /// <summary>주인만 부른다. 기다리는 일감이 있는가. 줄은 놓지 않는다.</summary>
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
